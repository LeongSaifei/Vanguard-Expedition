class_name GameSnapshotBuilder
extends RefCounted
## Pure read-only UI snapshot projection built from GameModel.
## Never mutates model.state; always returns a detached deep copy.

const Recruitment = preload("res://scripts/models/roster/recruitment.gd")
const ClassRules = preload("res://scripts/models/roster/five_class_rules.gd")
const Data = preload("res://scripts/models/game_data.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Cache = preload("res://scripts/models/game_snapshot_cache.gd")


# Projected action offers can change when a different domain consumes their
# resources. Compare the actual inputs so ticks, locks and restores also work.
const STOCK := ["gold", "wood", "metals", "materials"]
const PARTY := ["roster", "slots", "party", "party_b"]
const ROSTER := PARTY + ["camp", "camp_hub", "seed", "talents", "lobby_rolled", "forge", "npc_bonds"]
const FORGE := PARTY + STOCK + ["camp", "forge", "npc_bonds"]
const INVENTORY := STOCK + ["camp", "inventory", "npc_bonds", "camp_forage"]
const SHOP := INVENTORY + ["shop", "forge", "seed", "wins"]
const HUB := PARTY + STOCK + ["camp", "seed", "camp_hub", "npc_bonds"]
const ACHIEVEMENTS := PARTY + STOCK + [
	"camp", "cleared", "achievements", "pending_achievement_rewards", "daily_logs",
	"lobby_rolled", "codex", "forge", "inventory", "npc_bonds", "wins", "mutual_wins",
]


const DOMAINS := ["common", "calendar", "clock", "metal_clock", "roster", "materials",
	"forge", "bag", "shop", "neighbors", "hub", "achievements", "codex", "economy"]


static func build(model: RefCounted, cache: Cache, domains: Array = DOMAINS, since: Dictionary = {}) -> Dictionary:
	var state: Dictionary = model.state
	var camp := int(state.camp)
	var day: int = model.journey_day()
	var registry: ActionRegistry = model.action_registry
	var actions := [registry.get_instance_id(), registry.registration_revision()] if registry != null else []
	var locks: Dictionary = model._expedition_party_locks
	var forge := {}
	if "forge" in domains or "bag" in domains or "shop" in domains:
		var quench_weather := bool(Data.Calendar.context_of(model).get("quench_weather", false))
		forge = cache.read("forge", _inputs(state, FORGE, [actions, locks, quench_weather]),
			func() -> Dictionary: return {"forge": ForgeWorkshop.snapshot(model)})
	var snapshot := {}
	if "common" in domains:
		snapshot.merge(cache.record("common", _build_common(model, camp)))
	if "calendar" in domains:
		snapshot.merge(cache.record("calendar", {
			"created_at": int(state.created_at),
			"first_play_date": String(state.get("first_play_date", Data.date_string_from_unix(int(state.created_at)))),
			"journey_day": day,
			"camp_calendar": model.camp_calendar_context,
			"daily_logs": state.get("daily_logs", {}),
		}))
	if "clock" in domains:
		snapshot.merge(cache.record("clock", {"game_seconds": float(state.get("game_seconds", Data.STARTING_DAY_SECONDS))}))
	if "metal_clock" in domains:
		var remaining := 0.0 if int(state.metals) >= Data.METAL_CAP else maxf(0.0, float(Data.METAL_PERIOD) - float(state.metal_clock))
		if state.has("five_class"): remaining /= 1.0 + float(CampNpcs.production_perks(state).elder) / 100.0
		snapshot.merge(cache.record("metal_clock", {"metal_remaining": remaining}))
	if "roster" in domains:
		var class_state: Dictionary = state.get("five_class", {})
		var deps := _inputs(state, ROSTER, [actions, locks, day, model.talent_free_ready(),
			model.climate_blessing, state.get("cleared", []), class_state.get("shop", []),
			class_state.get("members", {}).keys(), GameText.active_locale()])
		if model.has_method("has_fixed_roster_offers") and model.has_fixed_roster_offers():
			var base := cache.read("class_roster", deps, _build_roster.bind(model, cache))
			snapshot.merge(cache.read("roster", [cache.revision("class_roster"), state.wood, state.materials],
				_with_material_counts.bind(model, base)))
		else:
			snapshot.merge(cache.read("roster", _inputs(state, STOCK, deps), _build_roster.bind(model, cache)))
	if "materials" in domains:
		snapshot.merge(cache.read("materials", _inputs(state, ["roster", "camp", "materials", "wood","unlocked"], [state.get("five_class",{}).get("gather","")]),
			func() -> Dictionary: return {"material_rows": _material_rows(model, camp)}))
	if "forge" in domains:
		snapshot.merge(forge)
	if "bag_badge" in domains:
		snapshot.merge(cache.read("bag_badge", [state.get("inventory")],
			func() -> Dictionary: return {"bag_unseen_count": _bag_badge(state)}))
	if "bag" in domains:
		snapshot.merge(cache.read("bag", _inputs(state, INVENTORY, [day, cache.revision("forge")]),
			func() -> Dictionary: return {"bag": BagShop.snapshot_bag(model, forge.forge)}))
	if "shop" in domains:
		snapshot.merge(cache.read("shop", _inputs(state, SHOP, [day, cache.revision("forge")]),
			func() -> Dictionary: return {"shop": BagShop.snapshot_shop(model, forge.forge)}))
	if "neighbors" in domains:
		snapshot.merge(cache.read("neighbors", _inputs(state, ["npc_bonds", "inventory"], [camp, day]),
			func() -> Dictionary:
				# The index points at the same 36 rows. Copy each row only once.
				var neighbors := CampNpcs.snapshot(state, camp, day)
				neighbors.erase("by_id")
				return {"camp_npcs": neighbors}))
	if "hub" in domains:
		snapshot.merge(cache.read("hub", _inputs(state, HUB, [day, actions, locks, model.camp_calendar_context,
			state.get("cleared", []).size(), state.get("wins", 0), state.get("shop", {}).get("stats", {}).get("bought_total", 0),
			state.get("forge", {}).get("stats", {}).get("smelts", 0), not state.get("forge", {}).get("smelt_job", {}).is_empty(),
			model._last_expedition_spoils_seq, model._last_expedition_spoils]), func() -> Dictionary:
				return {"camp_hub": CampHub.snapshot(model, model.camp_calendar_context,
					model._last_expedition_spoils_seq, model._last_expedition_spoils)}))
	if "achievements" in domains:
		snapshot.merge(cache.read("achievements", _inputs(state, ACHIEVEMENTS, [day, actions]),
			func() -> Dictionary: return {"achievements": model.achievement_snapshot()}))
	if "codex" in domains:
		snapshot.merge(cache.read("codex", _inputs(state, ["codex", "cleared", "camp", "metals", "npc_bonds"], [actions]),
			func() -> Dictionary: return {"codex": model.codex_snapshot()}))
	if "economy" in domains:
		snapshot.merge(cache.record("economy", {"economy": {
			"test_mode": model.ledger.test_mode,
			"summary": model.ledger.summary(model),
			"path": model.ledger.log_path(),
			"pollution": not EconomyLedger.detect_pollution(state).is_empty(),
		}}))
	var detached := cache.detach(snapshot, domains, since)
	if detached.has("camp_npcs"):
		var index := {}
		for row: Dictionary in detached.camp_npcs.items:
			index[row.id] = row
		detached.camp_npcs.by_id = index
	return detached


## Dock reminders only need the number of owned, unseen catalog items.
static func _bag_badge(state: Dictionary) -> int:
	var inventory := BagShop._read_inventory(state)
	var unseen: Array = inventory.unseen
	var count := 0
	if not unseen.is_empty():
		for entry: Dictionary in BagShop.ITEMS:
			var id := String(entry.id)
			if unseen.has(id) and int(inventory.items.get(id, 0)) > 0:
				count += 1
	return count


static func _inputs(state: Dictionary, keys: Array, runtime: Array = []) -> Array:
	var values := runtime.duplicate()
	for key in keys:
		values.append(state.get(key))
	return values


## Material counts remain live even when legacy growth actions are disabled.
## Only copy rows that need patching. The cached base must stay untouched.
static func _with_material_counts(model: RefCounted, base: Dictionary) -> Dictionary:
	var members: Dictionary = base.members.duplicate()
	for id in members:
		var row: Dictionary = members[id]
		var amount: int = model.material_amount(row.material)
		if row.material_have != amount:
			members[id] = row.merged({"material_have": amount}, true)
	return base.merged({"members": members}, true)


static func _build_roster(model: RefCounted, cache: Cache) -> Dictionary:
	var state: Dictionary = model.state
	var members := {}
	var catalog: Array = []
	var lobby: Array = []
	var recruit_discount: float = model.recruit_discount_rate()
	var recruit_cost: int = model.effective_recruit_cost()
	var free_refresh: bool = model.talent_free_ready()
	var camp := int(state.camp)
	var cap := Data.level_cap(camp)

	var market_rows := {}
	var visual_members := {}
	var templates: Array = model.class_roster_ids() if state.has("five_class") else []
	var slot_ids: Array = model.class_snapshot_ids() if model.state.has("five_class") else Data.SLOTS
	# Currency changes affect offers, but do not change equipment or combat modifiers.
	var equipment := cache.read("roster_equipment", _inputs(state,
		["roster", "slots", "forge", "npc_bonds", "camp_hub", "camp"], [slot_ids]),
		_build_equipment.bind(model, slot_ids))
	for slot_id in slot_ids:
		var id := String(slot_id)
		var hero: Dictionary = model.hero_of(id)
		if hero.is_empty():
			continue
		var archetype := String(hero.archetype)
		var member: Dictionary = model.member_by_id(id)
		var talent := Recruitment.preview_talent(state, id)
		var gate := Data.unlock_state(archetype, state.roster, camp)
		if model.state.has("five_class"):
			var design: Dictionary = model.class_hall_entry(id)
			hero.job = design.job
			hero.design_role = design.role
			hero.duty = design.duty
			hero.skill = design.skill
			gate = design.gate
		var profile := Recruitment.slot_profile(hero, talent, gate, recruit_cost)
		if state.has("five_class"):
			if id in templates: market_rows[id] = profile
		elif member.is_empty():
			lobby.append(profile)
		var display: Dictionary = member if not member.is_empty() else {
			"id": id, "archetype": archetype, "level": 1, "gear": 0,
			"broken": false, "awakened": false, "spec": "", "talent": profile.talent,
		}
		if member.is_empty() and id in templates:
			display.five = cache.read("candidate/" + id, [], model.class_candidate_profile.bind(id))
		var member_cap := int(display.get("five", {}).get("level_cap", cap))
		var commands := {}
		for action in ["upgrade", "recruit", "party", "forge", "breakthrough", "awaken"]:
			commands[action] = model.availability(action, id)
		var party_offers: Array = [commands.party]
		for team in range(1, Data.EXPEDITION_TEAMS):
			party_offers.append(model.availability("party", "%s@%d" % [id, team]))
		var spec_choices: Array = []
		for entry in Data.specs_for(archetype):
			spec_choices.append({
				"id": String(entry.id),
				"name": String(entry.name),
				"desc": String(entry.desc),
				"ready": model.availability("spec", "%s@%s" % [id, entry.id]).ok,
			})
		var spec_id := String(display.get("spec", ""))
		var mat_id := Data.forge_material(display)
		if templates.is_empty() or id in templates: catalog.append(hero)
		# Several recruits can share a form. Prefer an owned member over a shop preview.
		var visual := str(hero.visual_id)
		var previous: Dictionary = members.get(visual_members.get(visual, ""), {})
		if previous.is_empty() or not previous.owned and (not member.is_empty() or gate.ok and not previous.unlocked):
			visual_members[visual] = id
		var combat_profile: Dictionary = equipment.get(id, {})
		var member_mods: Dictionary = combat_profile.get("totals", {})
		var stats := cache.read("stats/" + id, [archetype, display, member_mods], _build_stats.bind(archetype, display, member_mods))
		members[id] = {
			"hero": hero, "slot": id, "archetype": archetype,
			"member": member, "display_member": display,
			"owned": not member.is_empty(),
			"stats": stats.shown,
			"actions": commands, "party_offers": party_offers,
			"level_cap": member_cap, "battle_class": StatMapper.battle_class(archetype, Data.visual_of_slot(state.get("slots", {}), id)),
			"talent": profile.talent, "cost": Data.member_cost(display),
			"talent_tiers": profile.talent_tiers, "talent_attempt": profile.talent_attempt,
			"talent_locked": model.talent_locked(id),
			"talent_cost": 0 if free_refresh else Data.TALENT_REFRESH_COST,
			"talent_refresh": model.availability("talent", id),
			"power": stats.power,
			"forge_mods": member_mods, "modifier_entries": combat_profile.get("entries", []),
			"broken": bool(display.get("broken", false)),
			"awakened": bool(display.get("awakened", false)),
			"spec": spec_id,
			"spec_name": String(Data.spec_of(archetype, spec_id).get("name", "")),
			"spec_choices": spec_choices,
			"unlocked": bool(gate.ok),
			"unlock_text": String(gate.text),
			"unlock_hint": String(gate.hint),
			"material": mat_id,
			"material_name": Data.material_name(mat_id),
			"material_have": model.material_amount(mat_id),
			"level_at_limit": int(display.level) >= member_cap,
			"gear_at_limit": int(display.gear) >= Data.MAX_GEAR,
			"level_growth": stats.level_growth,
			"gear_growth": stats.gear_growth,
			"gear_interval_growth": stats.gear_interval_growth,
		}

	if state.has("five_class"):
		for id: String in state.five_class.shop:
			if market_rows.has(id): lobby.append(market_rows[id])
	return {
		"talent_free": free_refresh, "lobby": lobby, "lobby_cost": Data.LOBBY_REFRESH_COST,
		"lobby_free": free_refresh, "lobby_refresh": model.availability("lobby"),
		"recruit_cost": recruit_cost, "recruit_discount": recruit_discount,
		"recruit_discount_title": String(model.climate_blessing.get("title", "")) if recruit_discount > Data.RECRUIT_DISCOUNT_LABEL_THRESHOLD else "",
		"catalog": catalog, "members": members, "visual_members": visual_members,
	}


static func _build_equipment(model: RefCounted, slots: Array) -> Dictionary:
	var result := {}
	var state: Dictionary = model.state
	for slot in slots:
		var id := String(slot)
		if model.member_by_id(id).is_empty():
			continue
		var hero: Dictionary = Data.slot_hero(state.get("slots", {}), id)
		if hero.is_empty():
			continue
		var archetype := String(hero.archetype)
		var visual_id := String(hero.get("visual_id", ""))
		var profile := ForgeWorkshop.combat_profile(state, id, archetype, -1, visual_id)
		result[id] = profile
	return result


static func _build_stats(archetype: String, display: Dictionary, mods: Dictionary) -> Dictionary:
	var current := Data.stats_precise(display, mods)
	var shown := Data.rounded_stats(current)
	var next_gear := _next_stats(display, "gear", mods)
	return {
		"shown": shown,
		"power": StatMapper.power(archetype, display, mods),
		"level_growth": _growth(current, _next_stats(display, "level", mods)),
		"gear_growth": _growth(current, next_gear),
		"gear_interval_growth": snappedf(float(shown.interval) - Data.rounded_interval(next_gear), 0.01),
	}


static func _material_rows(model: RefCounted, camp: int) -> Array:
	var state: Dictionary = model.state
	var custom: bool = model.state.has("five_class")
	var lines: Dictionary = model.class_hourly_income() if custom else Data.material_lines(state.roster, camp)
	var material_rows: Array = []
	for entry in Data.MATERIALS:
		var mat_id := String(entry.id)
		var amount: int = model.material_amount(mat_id)
		if not lines.has(mat_id) and amount <= 0:
			continue
		material_rows.append({
			"id": mat_id, "name": String(entry.name), "note": String(entry.note),
			"amount": amount, "income": int(lines.get(mat_id, 0)),
			"cycles": 1 if custom else Data.MATERIAL_EVERY_N_CAMP_TICKS,
			"period": 3600.0 if custom else Data.CAMP_PERIOD * float(Data.MATERIAL_EVERY_N_CAMP_TICKS),
		})

	return material_rows


static func _build_common(model: RefCounted, camp: int) -> Dictionary:
	var state: Dictionary = model.state
	var common := {
		"gold": int(state.gold), "wood": int(state.wood), "metals": int(state.metals),
		"pvp_wins": int(state.get("wins", 0)),
		"camp_forage": CampForage.snapshot(state, model.journey_day()),
		"party_cost": model.party_cost(), "party_budget": model.party_budget(),
		"camp_cap": model.camp_cap(), "camp_at_cap": model.camp_at_cap(),
		"camp_at_maximum": model.camp_at_maximum(),
		"camp_frontier": model.camp_frontier(),
		"progress": model.region_progress(), "progress_full": Data.PROGRESS_FULL,
		"followers": model.followers(), "duel_followers": Data.DUEL_FOLLOWERS,
		"duel_ready": model.duel_ready(),
		"talent_gate": Data.next_talent_gate(camp),
		"recruit_base_cost": Data.recruit_cost(state.roster.size()),
		"lobby_rolled": int(state.get("lobby_rolled", 0)),
		"run_seed": int(state.get("seed", 0)),
		"metal_cap": Data.METAL_CAP,
		"party": model.party_of(0),
		"teams": model.teams_snapshot(),
		"party_limit": model.party_cap(), "party_limit_max": Data.PARTY_LIMIT,
		"party_next_camp": Data.next_tier_camp(camp, model.party_cap(), Data.PARTY_LIMIT, Data.PARTY_STEP),
		"roster_limit": model.roster_cap(), "roster_limit_max": model.roster_cap() if state.has("five_class") else Data.ROSTER_LIMIT,
		"roster_next_camp": Data.next_tier_camp(camp, model.roster_cap(), Data.ROSTER_LIMIT, Data.ROSTER_STEP),
		"residence_slots_per_floor": Data.RESIDENCE_SLOTS_PER_FLOOR,
		"residence_floors_unlocked": Data.residence_unlocked_floors(camp),
		"residence_floors_max": Data.residence_max_floors(),
		"residence_next_floor_camp": Data.residence_next_floor_camp(camp),
		"job_limit": model.job_cap(), "job_limit_max": Data.JOB_LIMIT, "job_count": model.job_count(),
		"job_next_camp": Data.next_tier_camp(camp, model.job_cap(), Data.JOB_LIMIT, Data.JOB_STEP),
		"roster_count": state.roster.size(), "level_cap": Data.level_cap(camp), "level_cap_max": Data.MAX_LEVEL,
		"expedition_enabled": Data.EXPEDITION_ENABLED,
		"camp": {
			"level": camp, "period": Data.CAMP_PERIOD,
			"gold_per_tick": Data.camp_gold(camp),
			"wood_per_tick": Data.camp_wood(camp),
			"next_gold_per_tick": Data.camp_gold(camp + 1),
			"next_wood_per_tick": Data.camp_wood(camp + 1),
			"gold_growth": Data.CAMP_GOLD_PER_LEVEL,
			"wood_growth": Data.CAMP_WOOD_PER_LEVEL,
			"upgrade_rate": Data.CAMP_UPGRADE_RATE,
			"next_level_cap": Data.level_cap(camp + 1),
			"upgrade": Data.camp_upgrade_cost(camp),
			"action": model.availability("camp"),
		},
	}
	if model.state.has("five_class"):
		var rates: Dictionary = model.class_hourly_income()
		var ranks: Dictionary = ClassRules.book.camp_progression
		var next_party_rank: int = ranks.party_slots.find(model.party_cap() + 1) + 1
		var next_camp := mini(camp + 1, ClassRules.building_max("fire"))
		var next_rates: Dictionary = model.class_hourly_income(next_camp)
		var upgrade_cost := int(ClassRules.book.buildings.fire[next_camp]) if next_camp > camp else 0
		common.class_materials = rates.keys()
		common.party_next_camp = next_party_rank
		common.level_cap = ClassRules.level_cap(camp, 4)
		common.level_cap_max = ClassRules.book.xp.size() + 1
		common.camp.merge({"period": 3600, "gold_per_tick": rates.gold, "wood_per_tick": rates.wood,
			"next_gold_per_tick": next_rates.gold, "next_wood_per_tick": next_rates.wood,
			"next_level_cap": ClassRules.level_cap(next_camp, 4),
			"upgrade": {"gold": 0, "wood": upgrade_cost, "iron": 0},
			"action": model.availability("five_build", "fire")}, true)
	# The dock stays visible on pages that do not request the full material_rows domain.
	for material in Data.MATERIALS:
		common[material.id] = model.material_amount(material.id)
	return common


static func _next_stats(member: Dictionary, field: String, mods: Dictionary) -> Dictionary:
	# Only the top-level level or gear value changes in a preview.
	var upgraded := member.duplicate()
	upgraded[field] += 1
	return Data.stats_precise(upgraded, mods)


static func _growth(before: Dictionary, after: Dictionary) -> Dictionary:
	return {
		"hp": snappedf(float(after.hp) - float(before.hp), 0.1),
		"atk": snappedf(float(after.atk) - float(before.atk), 0.1),
		"def": snappedf(float(after.def) - float(before.def), 0.1),
	}
