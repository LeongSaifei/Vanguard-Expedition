extends "res://scripts/models/game_model.gd"
## 管理职业养成存档、远征奖励与小队经验。
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Tavern = preload("res://scripts/models/roster/tavern.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const DropSettlement = preload("res://scripts/models/expedition/drop_settlement.gd")
const StageDrops = preload("res://scripts/models/expedition/stage_drops.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const StockForExchange = preload("res://scripts/models/camp/camp_resources.gd")
const SquadStudy = preload("res://scripts/models/roster/squad_study.gd")
const Operations = preload("res://scripts/models/actions/five_class_actions.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
var use_camp_clock := false
var _builtin_registry_id: int
var _builtin_revision: int

func _init(registry: ActionRegistry = null) -> void:
	super(registry)
	action_registry.register_actions(Operations.ACTIONS, Operations.offer, Operations.perform, &"roster")
	action_registry.register_actions(SquadStudy.ACTIONS, SquadStudy.offer, SquadStudy.perform, &"roster")
	_builtin_registry_id = action_registry.get_instance_id()
	_builtin_revision = action_registry.registration_revision()
	state = initial_state()
	sync_profiles()

func initial_state() -> Dictionary:
	var fresh: Dictionary = Rules.fresh()
	fresh.five_class.drops = StageDrops.initial()
	fresh.five_class.team_gold = [0.0, 0.0]
	fresh.five_class.team_books = [0.0, 0.0]
	fresh.five_class.certificates = {}
	Tavern.ensure(fresh, int(Time.get_unix_time_from_system()))
	return fresh

func upgrade_legacy(value: Dictionary) -> Dictionary:
	return Rules.upgrade_legacy(value)

func restore_state(value: Dictionary) -> void:
	if not value.has("five_class"):
		super(value)
		return
	begin_change_batch()
	var restored:=value.duplicate(true)
	Rules.migrate(restored)
	Rules.fill_slots(restored)
	if not restored.five_class.has("drops"): restored.five_class.drops = StageDrops.initial()
	var f: Dictionary = restored.five_class
	for row: Dictionary in restored.roster:
		if f.members.has(row.id):
			Rules.bind_roster_career(row, f.members[row.id])
	if not f.has("idle_scrolls"): f.idle_scrolls = 0
	if not f.has("team_gold"):
		f.team_gold = [float(f.fraction[0]), 0.0]
		f.fraction[0] = 0.0
	if not f.has("team_books"):
		f.team_books = [float(f.get("handbook_fraction", 0)), 0.0]
		f.handbook_fraction = 0.0
	if not f.has("certificates"):
		f.certificates = {}
		f.assignments = [-1, -1]
	super(restored)
	Tavern.ensure(state, int(progression_time()))
	sync_profiles()
	end_change_batch()

func sync_profiles() -> void:
	for m in state.roster:
		if not m.has("talent"): talent_of(m.id)
		m.five = Rules.profile(m, state.five_class)
		var visual := Rules.Career.form_visual(m.five.job, m.five)
		if not visual.is_empty() and not state.codex.humans.get(visual, {}).get("recruited", false):
			Codex.record_human_recruited(state, visual)
		if m.id in state.party:
			state.five_class.training.erase(m.id)

func roster_cap() -> int:
	return Rules.MEMBER_LIMIT if state.has("five_class") else super()

func _notify_party_changed(team := 0) -> void:
	for uid: String in state.party:
		for task: String in BeginnerGuide.JOIN:
			if Rules.job(uid) == BeginnerGuide.JOIN[task]: BeginnerGuide.record(state, task)
	super(team)


func second_squad_open() -> bool:
	return false


func party_cap() -> int:
	return Rules.party_limit(state) if state.has("five_class") else super()


func camp_cap() -> int:
	return Rules.fire_cap(state) if state.has("five_class") else super()

func camp_at_maximum() -> bool:
	return int(state.camp) == Rules.building_max("fire") if state.has("five_class") else super()

func party_budget() -> int:
	return 99 if state.has("five_class") else super()

## The built-in legacy offers below are blocked. Their retained gold_cost
## describes the price, not the balance. Custom handlers can add other fields.
func has_fixed_roster_offers() -> bool:
	return state.has("five_class") and action_registry != null \
		and action_registry.get_instance_id() == _builtin_registry_id \
		and action_registry.registration_revision() == _builtin_revision


func availability(action: String, id := "") -> Dictionary:
	if _allowed(action):
		return super(action, id)
	var offer := Operations.fail(GameText.five_class("model.availability.1"))
	if not action.begins_with("five_"):
		var original := super(action, id)
		for key: Variant in original:
			if not offer.has(key): offer[key] = original[key]
	return offer

func execute(action: String, id := "") -> Dictionary:
	if not _allowed(action): return Operations.fail(GameText.five_class("model.availability.1"))
	var track := state.has("five_class") and (action.begins_with("five_") or action.begins_with("career_") or action == "squad_switch")
	if track: begin_change_batch()
	var result := super(action, id)
	if result.get("ok", false):
		if state.has("five_class") and action.begins_with("party"): sync_profiles()
		if track: _check_achievements()
	if track: end_change_batch()
	return result

func _allowed(action: String) -> bool:
	if not state.has("five_class"):
		return not action.begins_with("five_")
	return action not in ["upgrade", "forge", "breakthrough", "awaken", "spec", "recruit", "talent", "camp", "lobby"]

## The isolated trial derives its calendar from persisted play time. Save timestamps stay real.
func progression_time() -> float:
	if use_camp_clock:
		return float(state.created_at) + float(state.game_seconds) - Data.STARTING_DAY_SECONDS
	return Time.get_unix_time_from_system()

func _utc_day() -> int:
	return floori(progression_time() / 86400.0)

static func _advance_day(clock: Dictionary, day: int) -> void:
	if day <= int(clock.day): return
	clock.day = day
	clock.seconds = 0.0
	clock.wins = [0,0]

static func _repeat_xp(wins: int) -> int:
	var rule: Dictionary = Rules.book.income.time
	return floori(float(rule.repeatCeil) * wins / (wins + int(rule.halfWins)))

func five_reward(region: int, stage: int, first: bool, day := -1, team := 0) -> Dictionary:
	var clock: Dictionary = state.five_class.clock.duplicate(true)
	_advance_day(clock, _utc_day() if day < 0 else day)
	return _settlement(region, stage, first, clock, team)

func challenge_preview(region: int, stage: int, first: bool, day := -1, team := 0) -> Dictionary:
	if first: return five_reward(region, stage, true, day, team)
	var clock: Dictionary = state.five_class.clock.duplicate(true)
	_advance_day(clock, _utc_day() if day < 0 else day)
	var payout := _aptitude_reward(region, stage, false, int(clock.wins[0]) + int(clock.wins[1]))
	payout.merge({"gold": 0, "wood": 0, "metals": 0, "xp": 0, "handbooks": 0, "materials": {}})
	return payout


static func _aptitude_reward(region: int, stage: int, first: bool, total_wins_before: int) -> Dictionary:
	var cfg: Dictionary = Rules.book.income.get("aptitude", {})
	if cfg.is_empty():
		return {"aptitude_tickets": 0, "promotion_stones": 0}
	if first:
		var number := region * Data.STAGES_PER_REGION + stage
		var interval := int(cfg.get("first_clear_interval", 5))
		if number == 1 or (interval > 0 and number % interval == 0):
			return {
				"aptitude_tickets": maxi(0, int(cfg.get("first_clear_tickets", 0))),
				"promotion_stones": maxi(0, int(cfg.get("first_clear_stones", 0))),
			}
		return {"aptitude_tickets": 0, "promotion_stones": 0}
	if total_wins_before == 0:
		return {
			"aptitude_tickets": maxi(0, int(cfg.get("daily_first_repeat_tickets", 0))),
			"promotion_stones": maxi(0, int(cfg.get("daily_first_repeat_stones", 0))),
		}
	return {"aptitude_tickets": 0, "promotion_stones": 0}

static func _credit_capped_counter(f: Dictionary, key: String, amount: int) -> int:
	var current := maxi(0, int(f.get(key, 0)))
	var accepted := clampi(amount, 0, maxi(0, Rules.BALANCE_CAP - current))
	f[key] = current + accepted
	return accepted

func _settlement(region: int, stage: int, first: bool, clock: Dictionary, team: int) -> Dictionary:
	var wins := int(clock.wins[team])
	var total := int(clock.wins[0]) + int(clock.wins[1])
	var band := Rules.band(region)
	var cut: Array = Rules.book.materials.cut
	var aptitude := _aptitude_reward(region, stage, first, total)
	if not first: clock.wins[team] = wins + 1
	return {
		"stage_bonus": StageDrops.first_clear(region * Data.STAGES_PER_REGION + stage) if first else {},
		"gold": int(Rules.book.income["clear"][band]) if first else 0,
		"wood": 0 if first or total >= int(cut[1]) else (2 + int(state.camp)) * (2 if total < int(cut[0]) else 1),
		"metals": Data.DUEL_METALS if first and stage == Data.DUEL_STAGE else 0,
		"xp": 0,
		"handbooks": Rules.first_clear_xp(region, stage) if first else 0,
		"aptitude_tickets": int(aptitude.aptitude_tickets),
		"promotion_stones": int(aptitude.promotion_stones),
		"materials": Rules.stage_materials(region, stage, first, total, clock.drops),
	}

func record_challenge(opening: Dictionary, won: bool, first: bool, duel: bool) -> void:
	Achievements.record_expedition(state, opening, won, duel)
	if won and not first: _check_achievements()


## A manual repeat may claim the daily account reward, never a second stream of idle drops.
func claim_daily_challenge(team: int) -> Dictionary:
	if team != 0: return {}
	var f: Dictionary = state.five_class
	_advance_day(f.clock, _utc_day())
	var bonus := _aptitude_reward(0, 1, false, int(f.clock.wins[0]) + int(f.clock.wins[1]))
	if int(bonus.aptitude_tickets) + int(bonus.promotion_stones) > 0:
		f.clock.wins[team] += 1
		for key: String in bonus: bonus[key] = _credit_capped_counter(f, key, int(bonus[key]))
		notify_changed()
	return bonus


func five_victory(region: int, stage: int, team: int, mutual: bool) -> Dictionary:
	if team != 0: return {}
	var first := not expedition_cleared(Data.stage_id(region, stage))
	var clock: Dictionary = state.five_class.clock
	_advance_day(clock, _utc_day())
	var payout := _settlement(region, stage, first, clock, team)
	# Use the shared settlement once so news, supplies, loot and achievement progress still apply.
	var credited := grant_expedition_reward(int(payout.gold), int(payout.wood), int(payout.metals), region, stage, mutual, payout.materials)
	payout.merge(credited, true)
	if first:
		var number := region * Data.STAGES_PER_REGION + stage
		payout.stage_bonus = StageDrops.grant(state, payout.stage_bonus)
		payout.recruits = DropSettlement.arrivals(state, number)
		payout.squad = number == 30 and not state.get("squad_reward_claimed", false)
		if number == 1:
			BeginnerGuide.record(state, "expedition")
			var kit := []
			for slot: String in Rules.SLOTS:
				kit.append({"q":0, "slot":slot, "job":"rogue" if slot == "weapon" else "", "series":"atk"})
			payout.kit = DropSettlement.Transactions.receive_loot(self, kit, "starter").ok
	if int(payout.handbooks) > 0:
		payout.handbooks = Rules.credit_handbooks(state.five_class, int(payout.handbooks))
	if int(payout.get("aptitude_tickets", 0)) > 0:
		payout.aptitude_tickets = _credit_capped_counter(state.five_class, "aptitude_tickets", int(payout.aptitude_tickets))
	if int(payout.get("promotion_stones", 0)) > 0:
		payout.promotion_stones = _credit_capped_counter(state.five_class, "promotion_stones", int(payout.promotion_stones))
	sync_profiles()
	recent_loot = five_reward_text(payout)
	notify_message(recent_loot)
	_check_achievements()
	notify_changed()
	return payout

func five_reward_text(payout: Dictionary) -> String:
	var bundle: Dictionary = payout.get("materials", {}).duplicate()
	bundle.gold = int(payout.gold)
	bundle.wood = int(payout.wood)
	bundle.metals = int(payout.get("metals", 0))
	var text := CopyFormat.resource_bundle(bundle)
	if int(payout.get("xp", 0)) > 0:
		text = CopyFormat.meta(GameText.five_class("reward.xp") % int(payout.xp), text)
	if int(payout.get("handbooks", 0)) > 0:
		text = CopyFormat.meta(GameText.five_class("reward.handbooks") % int(payout.handbooks), text)
	if int(payout.get("aptitude_tickets", 0)) > 0:
		text = CopyFormat.meta(GameText.five_class("reward.aptitude_tickets") % int(payout.aptitude_tickets), text)
	if int(payout.get("promotion_stones", 0)) > 0:
		text = CopyFormat.meta(GameText.five_class("reward.promotion_stones") % int(payout.promotion_stones), text)
	if payout.get("kit", false):
		text = CopyFormat.meta(text, GameText.five_class("drop.starter"))
	for key: String in payout.get("stage_bonus", {}):
		text = CopyFormat.meta(text, "%s ×%d" % [GameText.stage_drop(key), payout.stage_bonus[key]])
	if payout.get("squad", false):
		text = CopyFormat.meta(text, GameText.five_class("drop.squad"))
	elif not payout.get("recruits", []).is_empty():
		text = CopyFormat.meta(text, GameText.five_class("drop.arrival") % class_label(payout.recruits[0]))
	return text

## 追赶机制已退场，保留兼容签名并返回 0。
static func catchup_target_xp(_roster: Array, _camp: int, _training_level: int) -> int:
	return 0

## 跟队训练分成已退场，保留兼容签名且不产出经验，仅原样保留非负余数。
static func training_xp_share(remainder_units: int, _amount: int, _training_pct: int) -> Dictionary:
	return {"xp": 0, "remainder": maxi(0, remainder_units)}

## 追赶加成已退场，保留兼容签名，直接返回基础自然经验。
static func resolve_xp_grant(_level: int, _stored_xp: int, base_amount: int, _target_xp: int) -> Dictionary:
	if base_amount <= 0:
		return {"base": 0, "extra": 0, "total": 0}
	return {"base": base_amount, "extra": 0, "total": base_amount}

## 判断关卡槽位（1..5）是否为手札特产关，配置集中于 data/five_class.json。
static func is_specialty_stage(stage: int) -> bool:
	var cfg: Dictionary = Rules.book.income.handbooks
	for entry: Variant in cfg.get("specialty_stages", [5]):
		if int(entry) == stage:
			return true
	return false

## Full per-team handbook rates before victory bonuses.
static func handbook_rates(_unlocked_region: int, training_level: int, assignments: Array, party_sizes: Array) -> Dictionary:
	var cfg: Dictionary = Rules.book.income.handbooks
	var factor := 1.0 + float(cfg.training_bonus_pct) * maxi(0, training_level) / 100.0
	var teams: Array[float] = [0.0, 0.0]
	for team in Data.EXPEDITION_TEAMS:
		if team >= party_sizes.size() or int(party_sizes[team]) <= 0:
			continue
		if team >= assignments.size() or int(assignments[team]) < 0:
			continue
		var index := int(assignments[team])
		var region := floori(float(index) / Data.STAGES_PER_REGION)
		var specialty := is_specialty_stage(index % Data.STAGES_PER_REGION + 1)
		var hourly := float(cfg.hourly[clampi(region, 0, cfg.hourly.size() - 1)])
		teams[team] = hourly * factor * (float(cfg.specialty_factor) if specialty else 1.0)
	return {"teams": teams, "total": teams[0] + teams[1], "training_factor": factor}

func handbook_hourly_income(training_level := -1) -> Dictionary:
	var teams := [Income.rates(self, 0, training_level).handbooks, 0.0]
	return {"teams": teams, "total": teams[0] + teams[1]}

static func _personal_hourly_rate(band: int) -> int:
	var cfg: Dictionary = Rules.book.income.handbooks
	var rates: Array = cfg.get("personal_hourly", [])
	if band >= 0 and band < rates.size():
		return int(rates[band])
	return int(Rules.book.income.time.rate)

func grant_team_xp(team: int, amount: int) -> void:
	_grant_team_natural_xp(team, amount)

func _grant_team_natural_xp(team: int, amount: int, deployed: Array = []) -> int:
	if team not in [0, 1] or amount <= 0:
		return 0
	var f: Dictionary = state.five_class
	var fire := int(state.camp)
	var overflow := 0
	# 仅向本队实际出战成员发放自然经验；旧 training / bench 字段可读但不再生产。
	for id: String in (party_of(team) if deployed.is_empty() else deployed):
		var member := member_by_id(id)
		if member.is_empty() or not f.members.has(id):
			continue
		overflow += Rules.grant_natural_xp(member, f, amount, fire)
	return overflow

func combat_mods_for(member_id: String, team := -1) -> Dictionary:
	return super(member_id, team)

func consume_team_oil(team: int) -> Dictionary:
	return super(team)

func dispatch(team: int, index: int) -> void:
	if team != 0: return
	if int(state.five_class.assignments[team]) != index:
		state.five_class.drops.seconds[team] = 0.0
		state.five_class.assignments[team] = index
		notify_changed()

func tick(delta: float) -> void:
	if not state.has("five_class"):
		super(delta)
		return
	if delta <= 0: return
	var f:Dictionary=state.five_class
	var day := int(f.clock.day)
	var totals := _produce(delta)
	var expired: bool = f.get("festival_until",0)>0 and progression_time()>=f.festival_until
	if expired:
		f.festival_until=0
	if not totals.exchanged.is_empty() or expired or (use_camp_clock and day != f.clock.day) or int(totals.gold) + int(totals.wood) + int(totals.gathered) + int(totals.xp) + int(totals.handbooks) + int(totals.metals) > 0:
		notify_changed()

func _advance_exchange(seconds: float) -> Dictionary:
	var f: Dictionary = state.five_class
	var queue: Array = f.get("exchange_queue", [])
	var output := {}
	if queue.is_empty(): return output
	var work := float(f.get("exchange_progress", 0)) + seconds / Rules.exchange_seconds(state.camp)
	while work >= 1.0 - 1e-9 and not queue.is_empty():
		var pair: Array = queue[0]
		var key := String(pair[1])
		var amount := int(Rules.book.materials.exchange[pair[0]][key][1])
		if int(state.materials.get(key, 0)) + amount > Rules.BALANCE_CAP:
			work = 1.0
			break
		StockForExchange.add_material(state, key, amount)
		state.camp_hub.guide_workshop_done = true
		output[key] = int(output.get(key, 0)) + amount
		queue.pop_front()
		work -= 1.0
	f.exchange_progress = 0.0 if queue.is_empty() else maxf(0.0, work)
	return output

func _effective_seconds(seconds: float, until: float) -> float:
	var clock: Dictionary = state.five_class.clock
	_advance_day(clock, floori(until / 86400.0))
	var day_seconds := fposmod(until, 86400.0)
	clock.seconds = minf(float(Rules.book.income.time.fullHours) * 3600.0, float(clock.seconds) + minf(seconds, day_seconds))
	return seconds

func _produce(seconds: float, until := -1.0) -> Dictionary:
	state.game_seconds += seconds
	var totals := _credit_production(_effective_seconds(seconds, progression_time() if until < 0.0 or use_camp_clock else until))
	if seconds > 0 and not state.cleared.is_empty():
		totals.drops = DropSettlement.advance(self, seconds, "offline" if until >= 0 else "online")
	# Prepaid forge jobs use elapsed time, once per camp.
	ForgeOperations.advance_smelt(self, seconds)
	return totals

## Apply shared handbook and resource batches at the same rate online and offline.
func _credit_production(seconds: float) -> Dictionary:
	var f: Dictionary = state.five_class
	var band := Rules.band(state.unlocked)
	var totals := Income.credit(self, seconds)
	var perks := CampNpcs.production_perks(state)
	var wood_rate := roundi(_wood_hourly_income(band, int(state.camp)) * (1.0 + perks.pet / 100.0))
	var batch := int(Rules.book.income.payout.wood)
	var wood_balance := float(f.fraction[1]) + seconds * wood_rate / (3600.0 * batch)
	var produced := floori(wood_balance + 1e-10)
	totals.wood = mini(produced * batch, Rules.BALANCE_CAP - int(state.wood))
	f.fraction[1] = maxf(0.0, wood_balance - produced)
	var focus: String = f.gather
	var balance: float = float(f.gather_fraction[focus]) + seconds * int(Rules.book.materials.gather[band]) * int(Rules.book.materials.yield_factor[focus]) * _gather_factor(int(state.camp), perks.artisan) / 3600.0
	# Keep sub-unit progress per material; switching targets never transfers or discards it.
	var gathered := floori(balance + 1e-10)
	f.gather_fraction[focus] = maxf(0.0, balance - gathered)
	totals.metals = CampProduction._advance_metal_clock(state, seconds * (1.0 + perks.elder / 100.0))
	if int(totals.gold) + int(totals.wood) + gathered + int(totals.metals) > 0:
		var receipt := Rewards.grant(self, {"gold": totals.gold, "wood": totals.wood, "metals": totals.metals, "materials": {focus: gathered}}, "camp")
		totals.gold = receipt.gold
		totals.wood = receipt.wood
		gathered = int(receipt.materials.get(focus, 0))
	if int(totals.get("auto_spent", 0)) > 0: _check_achievements()
	totals.exchanged = _advance_exchange(seconds)
	totals.gathered = gathered
	return totals

func advance_offline(start: int, end: int) -> void:
	var previous := maxi(start, int(state.last_seen))
	if end > previous:
		state.last_seen = end
		_produce(mini(end - previous, Income.OFFLINE_CAP), float(end))
		sync_profiles()

func apply_offline(now: int) -> Dictionary:
	if not state.has("five_class"):
		return super(now)
	var seconds := clampi(now-int(state.last_seen),0,Income.OFFLINE_CAP)
	state.last_seen = maxi(int(state.last_seen), now)
	var before := {}
	if not state.get("auto_study", "").is_empty():
		for row: Dictionary in state.roster:
			before[row.id] = row.level
	var result := _produce(seconds, float(now))
	if int(result.get("auto_spent", 0)) > 0:
		var changes := []
		for row: Dictionary in state.roster:
			var previous := int(before.get(row.id, row.level))
			if previous < int(row.level):
				changes.append([class_label(row.id), previous, int(row.level)])
		result.trained = changes
		result.books_left = int(state.five_class.handbooks)
	var lines: Array = []
	if result.gathered > 0:
		lines.append(CopyFormat.resource_item(state.five_class.gather, result.gathered, true))
	for key: String in result.exchanged:
		lines.append(CopyFormat.resource_item(key, result.exchanged[key], true))
	result.merge({"seconds":seconds,"materials":lines,"cap_seconds":Income.OFFLINE_CAP})
	sync_profiles()
	return result

func _gather_factor(fire: int, artisan: float) -> float:
	return (1.0 + artisan / 100.0) * (1.0 + float(Rules.book.camp_progression.gather_bonus_pct[fire - 1]) / 100.0)

func _wood_hourly_income(band: int, fire: int) -> int:
	var bonus := float(Rules.book.camp_progression.wood_bonus_pct[fire - 1])
	return roundi(float(Rules.book.income.wood[band]) * (100 + bonus) / 100.0)

func class_hourly_income(fire := -1) -> Dictionary:
	return _production_rates(fire, {})


func _production_rates(fire: int, preview: Dictionary) -> Dictionary:
	var bracket := Rules.band(state.unlocked)
	var camp := int(state.camp) if fire < 1 else fire
	var perks := CampNpcs.production_perks(state)
	var rates := {"gold": Income.gold_rate(self), "wood": roundi(_wood_hourly_income(bracket, camp) * (1.0 + perks.pet / 100.0))}
	var gather := _gather_factor(camp, perks.artisan)
	for raw: String in Rules.RAW:
		preview[raw] = float(Rules.book.materials.gather[bracket]) * int(Rules.book.materials.yield_factor[raw]) * gather
		rates[raw] = preview[raw] if raw == state.five_class.gather else 0
	return rates

func class_catalog() -> Dictionary:
	var catalog := Rules.book.duplicate(true)
	var careers: Dictionary = Rules.Career.DATA.data
	catalog.branch_options = {}
	catalog.form_trees = {}
	for job: String in careers.classes:
		var options: Array = []
		for branch: String in Rules.Career.branches(job, careers):
			var entry: Dictionary = catalog.heroes[careers.kits[branch].handler]
			options.append({"name": Data.visual_name(careers.forms[branch]), "duty":entry.duty, "skill_cues":entry.skill_cues, "kit":entry.kit})
		catalog.branch_options[job] = options
		catalog.form_trees[job] = Rules.Career.form_tree(job)
	catalog.aptitude_caps = Rules.Aptitude.CAPS.duplicate()
	catalog.aptitude_max_locks = Operations.Reroll.MAX_LOCKS
	return catalog

func class_next_style(slot: String, style: int, role: String) -> int:
	return Rules.next_style(slot, style, role)

## Page and tree requests stay outside the global snapshot hot path.
func drop_space() -> int:
	const Storage = Operations.Transactions.Warehouse
	var f: Dictionary = state.five_class
	var used := Storage._held(Storage._warehouse(f)) + Rules.bag_size(f)
	return maxi(0, Storage.CAPACITY + Storage.PENDING_LIMIT - used)


func class_warehouse_page(filters: Dictionary = {}, page_index: int = 0) -> Dictionary:
	var f: Dictionary = state.five_class
	var page := Operations.Transactions.Warehouse.page(f, filters, page_index, Operations.Transactions.occupied(f))
	page.remaining = drop_space()
	page.revision = int(f.get("progression", {}).get("revision", 0))
	return page


func class_talent_tree(uid: String) -> Dictionary:
	var f: Dictionary = state.five_class
	var row: Dictionary = member_by_id(uid)
	if row.is_empty() or not f.members.has(uid):
		return {}
	var member: Dictionary = f.members[uid].duplicate(true)
	if not Rules.bind_roster_career(row, member):
		return {"pending_class": true}
	member.level = int(row.level)
	var tree := Operations.Transactions.Talents.project(member)
	tree.revision = int(f.get("progression", {}).get("revision", 0))
	return tree


func class_career_data(uid: String, _with_previews := false) -> Dictionary:
	var tree := class_talent_tree(uid)
	if tree.is_empty() or tree.get("pending_class", false):
		return tree
	var config := Rules.Career.catalog()
	var member: Dictionary = state.five_class.members[uid].duplicate(true)
	Rules.bind_roster_career(member_by_id(uid), member)
	var row := member_by_id(uid)
	member.level = int(row.level)
	var previews := {}
	var future_row := row.duplicate()
	future_row.level = 100
	var future: Dictionary = state.five_class.duplicate()
	future.members = future.members.duplicate()
	for branch: String in [""] + Rules.Career.branches(member.base_class_id, config):
		var draft := member.duplicate(true)
		draft.level = 100
		draft.breaks = 4
		draft.branch_id = branch
		draft.has_specialized = not branch.is_empty()
		draft.talent_ranks = {}
		future.members[uid] = draft
		previews[branch] = {"talents": Operations.Transactions.Talents.project(draft),
			"career": Rules.Career.project(draft, config), "kit": Rules.Career.resolve_kit(draft, config),
			"profile": Rules.profile(future_row, future)}
	return {"uid": uid, "quality": member.quality, "revision": tree.revision,
		"level": member.level, "breaks": member.breaks, "previews": previews, "profile": Rules.profile(row, state.five_class),
		"career": Rules.Career.project(member, config), "talents": tree,
		"kit": Rules.Career.resolve_kit(member, config), "respec_cost": config.respec_cost}


## Resolve a quoted specialization through the same skill projection as a deployed member.
func class_branch_preview(uid: String, changes: Dictionary) -> Dictionary:
	var row: Dictionary = member_by_id(uid)
	var f: Dictionary = state.five_class
	if row.is_empty() or not f.members.has(uid) or not changes.has("branch_id"): return {}
	var member: Dictionary = f.members[uid].duplicate(true)
	if not Rules.bind_roster_career(row, member): return {}
	member.merge(changes, true)
	var preview := f.duplicate()
	preview.members = f.members.duplicate()
	preview.members[uid] = member
	return Rules.profile(row, preview)


func equipment_stats(item_slot: String, q: int, rank: int) -> Dictionary:
	return EquipmentRules.stats(item_slot, q, rank)


# Preview only the item in this slot. Set bonuses depend on the other two equipped pieces.
func class_series_preview(uid: String, item: Dictionary) -> Dictionary:
	const Gear = preload("res://scripts/models/roster/gear_attributes.gd")
	var flat := Gear.flat(item)
	if flat.is_empty() or not item.has("series"): return {}
	var pieces := [item]
	var member: Dictionary = state.five_class.members.get(uid, {})
	for key: String in member.get("items", {}):
		if key == item.slot: continue
		var gear: Dictionary = state.five_class.inventory.get(member.items[key], {})
		if gear.get("series", "") == item.series: pieces.append(gear)
	var stat: String = Gear.STATS[item.slot]
	return {"stat":stat, "amount":flat[stat], "count":pieces.size(), "bp":Gear.Sets.aggregate(pieces).get(item.series, 0)}


func class_gear_comparison(target: String, enhance := false) -> Dictionary:
	var parts := target.split("@")
	if parts.size() != 3 or parts[1] not in Rules.SLOTS:
		return {}
	var f: Dictionary = state.five_class
	var member := member_by_id(parts[0])
	var item: Dictionary = f.inventory.get(parts[2], {})
	if member.is_empty() or item.get("slot") != parts[1]:
		return {}
	if parts[1] == "weapon" and item.job != Rules.job(parts[0]):
		return {}
	var trial := f.duplicate()
	trial.members = f.members.duplicate()
	trial.members[parts[0]] = f.members[parts[0]].duplicate(true)
	trial.members[parts[0]].items[parts[1]] = parts[2]
	if enhance:
		if int(item.get("enhance", 0)) >= EquipmentRules.MAX_RANK: return {}
		trial.inventory = f.inventory.duplicate()
		trial.inventory[parts[2]] = item.duplicate()
		trial.inventory[parts[2]].enhance = int(item.get("enhance", 0)) + 1
	var result := {"stats":{}}
	for key: String in ["before", "after"]:
		var p := Rules.profile(member, f if key == "before" else trial)
		result.stats[key] = {"hp":p.hp, "atk":p.atk, "def":p.def}
		result[key] = GameText.five_class("progression.comparison") % [p.hp, p.atk, p.def]
		var fields := PackedStringArray([result[key]])
		var names: Dictionary = preload("res://data/progression/gear_effects.json").data.effects
		for kind: String in p.get("gear_effects", {}).get("sets", {}):
			var bp := int(p.gear_effects.sets[kind])
			if bp > 0:
				fields.append(GameText.five_class("progression.set_bonus") % [names[kind].series_name, bp / 100.0])
		var candidate: Dictionary = f if key == "before" else trial
		var worn: String = candidate.members[parts[0]].items[parts[1]]
		var affix: Dictionary = f.inventory.get(worn, {}).get("affix", {})
		if not affix.is_empty():
			fields.append(GameText.five_class("progression.affix_bonus") % [names[affix.kind].name, affix.bp / 100.0])
		result[key + "_bonuses"] = CopyFormat.join_meta(fields.slice(1))
		result[key] = CopyFormat.join_meta(fields)
	return result


func class_workshop_data(uid: String) -> Dictionary:
	var ledger: Dictionary = state.five_class.get("progression", Operations.Transactions.initial())
	var definitions: Dictionary = preload("res://data/progression/gear_effects.json").data.effects
	var result := {"series_names": {}, "affix_names": {}, "roles": {}, "uid": uid, "job": Rules.job(uid),
		"reserve": preload("res://scripts/models/workshop/gear_blueprints.gd").reserve(ledger),
		"revision": ledger.revision, "guided": state.camp_hub.has("guide_tasks") or state.camp_hub.get("guide_workshop_done", false)}
	for key: String in definitions:
		result.series_names[key] = definitions[key].series_name
		result.affix_names[key] = definitions[key].name
	for key: String in Rules.book.roles:
		result.roles[key] = Rules.book.roles[key].name
	return result


func class_certificates(team: int) -> Dictionary:
	var f: Dictionary = state.five_class
	var book := Income.Certificates.snapshot(f, team)
	book.peer = {}
	for field in ["selected", "pending"]:
		for record: Dictionary in book[field].values():
			var action := "replace" if field == "pending" else "stop" if book.active == record.stage_id else "start"
			record.command = Operations.CertActions.request(team, action, record)
			record.income = Income.preview(self, int(record.index) + 1, record.seconds)
	return book


## Prefer an existing usable record. Looking up a source never starts a run.
func class_drop_source(key: String) -> Dictionary:
	var best := {}
	for team in Data.EXPEDITION_TEAMS:
		var book := Income.Certificates.snapshot(state.five_class, team)
		for id: String in book.selected:
			var stage := int(book.selected[id].index) + 1
			if not StageDrops.materials(stage).has(key): continue
			var score := 2 if id == book.active else 0 if book.conflicts.selected.has(id) else 1
			if score > int(best.get("score", -1)) or (score == best.get("score") and stage > best.stage):
				best = {"stage":stage, "id":id, "team":team, "score":score, "active":id == book.active}
	if not best.is_empty(): return best
	for stage in range(1, StageDrops.book.specialties.size() + 1):
		if StageDrops.materials(stage).has(key):
			return {"stage":stage, "stage_id":Income.Certificates.Expedition.stage_id_at(stage - 1)}
	return {}


func idle_status(team: int, stage_id := "") -> Dictionary:
	var f: Dictionary = state.five_class
	var cert := Income.Certificates.active(f, team)
	var unlocked := team == 0
	var running := not cert.is_empty() and Income.eligible(state, team, cert.stage_id)
	var records: Dictionary = f.get("certificates", {}).get(str(team), {}).get("selected", {})
	return {"unlocked": unlocked, "number": int(cert.index) + 1 if running else 0,
		"active": str(cert.stage_id) if running else "", "known": records.has(stage_id)}


func idle_preview(team: int, id: String) -> Dictionary:
	var number := Income.Certificates.Expedition.index_of_id(id) + 1
	if number < 1: return {}
	var data := StageDrops.snapshot(self, team, number)
	data.weights = StageDrops._weights(number).duplicate()
	return data


func class_drop_data(team: int) -> Dictionary:
	var active := int(idle_status(team).number)
	var data := StageDrops.snapshot(self, team, maxi(1, active))
	var f: Dictionary = state.five_class
	var modes: Array = f.get("progression", {}).get("warehouse", {}).get("auto", [false, false, false, false, false])
	data.running = active
	data.direct = Income.rates(self, team).gold
	data.salvage = StageDrops.salvage_hourly(active, modes) if active > 0 else 0.0
	data.gaps = StageDrops.gold_gaps(state)
	data.order = StageDrops.order_status(state)
	return data


func class_snapshot() -> Dictionary:
	var rows:Dictionary={}
	for m in state.roster: rows[m.id]=m.duplicate(true)
	var payments := {}
	for id: String in state.get("inventory", {}).get("items", {}):
		if id in state.inventory.get("locked_items", []): continue
		for slot: String in Rules.SLOTS:
			var qty := Operations.style_quantity(slot, id)
			if qty > 0 and int(state.inventory.items[id]) >= qty:
				if not payments.has(slot): payments[slot] = []
				payments[slot].append({"id":id, "name":Operations.Bag.item_def(id).name, "qty":qty})
	var gear_refunds := {}
	for uid: String in state.five_class.inventory:
		var item: Dictionary = state.five_class.inventory[uid]
		var refund := EquipmentRules.refund(String(item.get("slot", "")), int(item.get("q", -1)), int(item.get("enhance", -1)))
		if not refund.is_empty():
			gear_refunds[uid] = refund.duplicate()
	var gather_rates := {}
	var rates := _production_rates(-1, gather_rates)
	return {"tavern_bonus": Tavern.daily_bonus(state.five_class, int(progression_time())), "tavern": Tavern.snapshot(self), "core_enabled":preload("res://scripts/models/expedition/core_switch.gd").enabled(), "payments":payments, "gear_refunds":gear_refunds,
		"gold":state.gold,"wood":state.wood,"metals":state.metals,"materials":state.materials.duplicate(),"unlocked":state.unlocked,"band":Rules.band(state.unlocked),"roster":rows,
		"squad_gift_available":Rules.cleared_stage(state, 30) and not state.get("squad_reward_claimed", false),
		"squad_index":state.squad_index,"party_next_stage":Rules.next_squad_stage(state),
		"party":state.party.duplicate(),"party_b":state.party_b.duplicate(),"cleared":state.cleared.duplicate(),
		"guide_tasks":state.camp_hub.get("guide_tasks", {}).duplicate(true),
		"production_perks":CampNpcs.production_perks(state),"rates":rates,"gather_rates":gather_rates,"party_cap":party_cap(),
		"exchange_seconds":Rules.exchange_seconds(state.camp),
		"five_class":state.five_class.duplicate(true),"candidates":Rules.candidates(state)}

func class_roster_ids() -> Array:
	return Rules.book.heroes.keys()

func class_snapshot_ids() -> Array:
	var ids := class_roster_ids()
	for row: Dictionary in state.roster:
		if not Rules.book.heroes.has(row.id): ids.append(row.id)
	return ids

func class_hall_entry(id: String) -> Dictionary:
	var origin := Rules.template_id(id)
	var job := Rules.job(origin)
	var progress: Dictionary = state.five_class.members.get(id, {})
	var kit: Dictionary = Rules.Career.DATA.data.kits[Rules.career_key(job, progress)]
	var hero: Dictionary = Rules.book.heroes[kit.handler]
	var cues: Dictionary = Rules.book.heroes[job].skill_cues
	var skill: String = GameText.five_class("support.basic") if job == "cleric" else cues.basic
	if int(progress.get("breaks", 0)) >= 1:
		skill = cues.tech
	var unlocked := Rules.unlocked(state, origin)
	var hint := "" if unlocked else GameText.five_class("action.resolve.2") % Rules.gate(origin)
	return {"job":Rules.book.roles[job].name, "role":hero.role, "duty":hero.duty, "skill":skill, "gate":{"ok":unlocked, "text":hint, "hint":hint}}


func class_candidate_profile(origin: String) -> Dictionary:
	return class_offer_profile(origin, "")


func class_offer_profile(origin: String, offer_id: String) -> Dictionary:
	var draft := Rules.recruit_draft(state, origin)
	if draft.is_empty(): return {}
	var projected: Dictionary = state.five_class.duplicate()
	draft.progress.merge(Rules.Career.initial(draft.progress, origin, Rules.job(origin)))
	if not offer_id.is_empty():
		var offer: Dictionary = Tavern.snapshot(self).offers.get(offer_id, {})
		if offer.get("origin") != origin: return {}
		draft.progress.quality = offer.quality
		draft.progress.aptitude = offer.aptitude.duplicate()
	projected.members = {origin: draft.progress}
	return Rules.profile(draft.member, projected)


func class_recruit_profile(id: String, next_level := false) -> Dictionary:
	var member := member_by_id(id)
	if member.is_empty(): return class_candidate_profile(id)
	if next_level:
		if int(member.level) >= Rules.book.xp.size() + 1: return {}
		member = member.duplicate()
		member.level = int(member.level) + 1
	return Rules.profile(member, state.five_class)


## Target-level preview uses the same career, equipment and rounding as battle.
func class_level_preview(uid: String, level: int) -> Dictionary:
	var member := member_by_id(uid).duplicate()
	if member.is_empty() or level < int(member.level) or level > Rules.book.xp.size() + 1:
		return {}
	member.level = level
	return Rules.profile(member, state.five_class)


func class_appearance(id: String, progress: Dictionary) -> Dictionary:
	var visual := Rules.Career.form_visual(Rules.job(id), progress)
	if visual.is_empty(): visual = Data.visual_of_slot(state.slots, id)
	return {"visual": visual, "name": Data.visual_name(visual)}


func class_visual(id: String) -> String:
	return class_appearance(id, state.five_class.members.get(id, {})).visual


func hero_of(id: String) -> Dictionary:
	var hero := super(id)
	if hero.is_empty() or not state.has("five_class"): return hero
	var job := Rules.job(id)
	if job.is_empty(): return hero
	var form := class_appearance(id, state.five_class.members.get(id, {}))
	hero.visual_id = form.visual
	hero.name = form.name
	hero.nickname = form.name
	hero.job = Rules.book.roles[job].name
	return hero

func class_label(id: String) -> String:
	return Data.visual_name(class_visual(id))

func milestone_ready(n: int) -> bool:
	return Data.stage_id(floori((n-1)/5.0),(n-1)%5+1) in state.cleared and not n in state.five_class.claimed

func camp_decor() -> Array:
	var f:Dictionary=state.five_class
	var decor:Dictionary=f.get("decor",{})
	return [decor.get("color",false),decor.get("chime",false),progression_time()<f.get("festival_until",0)]
