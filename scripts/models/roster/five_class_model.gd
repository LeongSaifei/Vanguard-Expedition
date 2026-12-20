extends "res://scripts/models/game_model.gd"
## 管理职业养成存档、远征奖励与小队经验。
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const StockForExchange = preload("res://scripts/models/camp/camp_resources.gd")
const Operations = preload("res://scripts/models/actions/five_class_actions.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
var use_camp_clock := false
var _builtin_registry_id: int
var _builtin_revision: int

func _init(registry: ActionRegistry = null) -> void:
	super(registry)
	action_registry.register_actions(Operations.ACTIONS, Operations.offer, Operations.perform, &"roster")
	_builtin_registry_id = action_registry.get_instance_id()
	_builtin_revision = action_registry.registration_revision()
	state = initial_state()
	sync_profiles()

func initial_state() -> Dictionary:
	return Rules.fresh()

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
	super(restored)
	sync_profiles()
	end_change_batch()

func sync_profiles() -> void:
	for m in state.roster:
		if not m.has("talent"): talent_of(m.id)
		m.five = Rules.profile(m, state.five_class)
		if m.id in state.party or m.id in state.party_b:
			state.five_class.training.erase(m.id)

func roster_cap() -> int:
	return Rules.MEMBER_LIMIT if state.has("five_class") else super()

func party_cap() -> int:
	return int(Rules.book.camp_progression.party_slots[int(state.camp) - 1]) if state.has("five_class") else super()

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
	var result := super(action, id)
	if state.has("five_class") and result.get("ok", false) and action.begins_with("party"):
		sync_profiles()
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
	var band := Rules.band(region)
	var wins := int(clock.wins[team])
	var total := int(clock.wins[0]) + int(clock.wins[1])
	var aptitude := _aptitude_reward(region, stage, first, total)
	if not first: clock.wins[team] = wins + 1
	return {
		"gold": int(Rules.book.income["clear"][band]) if first else 0, "wood": 0 if first or total >= 72 else (2 + int(state.camp)) * (2 if total < 24 else 1), "metals": Data.DUEL_METALS if first and stage == Data.DUEL_STAGE else 0,
		"xp": 0 if first else _repeat_xp(wins + 1) - _repeat_xp(wins),
		"handbooks": Rules.first_clear_xp(region, stage) if first else 0,
		"aptitude_tickets": int(aptitude.aptitude_tickets),
		"promotion_stones": int(aptitude.promotion_stones),
		"materials": Rules.stage_materials(region, stage, first, total, clock.drops),
	}

func five_victory(region: int, stage: int, team: int, mutual: bool) -> Dictionary:
	var first := not expedition_cleared(Data.stage_id(region, stage))
	var clock: Dictionary = state.five_class.clock
	_advance_day(clock, _utc_day())
	var payout := _settlement(region, stage, first, clock, team)
	# Use the shared settlement once so news, supplies, loot and achievement progress still apply.
	var credited := grant_expedition_reward(int(payout.gold), int(payout.wood), int(payout.metals), region, stage, mutual, payout.materials)
	payout.merge(credited, true)
	if int(payout.handbooks) > 0:
		payout.handbooks = Rules.credit_handbooks(state.five_class, int(payout.handbooks))
	if int(payout.get("aptitude_tickets", 0)) > 0:
		payout.aptitude_tickets = _credit_capped_counter(state.five_class, "aptitude_tickets", int(payout.aptitude_tickets))
	if int(payout.get("promotion_stones", 0)) > 0:
		payout.promotion_stones = _credit_capped_counter(state.five_class, "promotion_stones", int(payout.promotion_stones))
	if int(payout.xp) > 0:
		grant_team_xp(team, int(payout.xp))
	sync_profiles()
	recent_loot = five_reward_text(payout)
	notify_message(recent_loot)
	_check_achievements()
	notify_changed()
	return payout

func five_reward_text(payout: Dictionary) -> String:
	var bundle: Dictionary = payout.materials.duplicate()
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

## 计算每小时旅团共享手札产出明细（常驻按历史进度与训练场等级计一次，特产按有效派遣队伍计）。
static func handbook_rates(unlocked_region: int, training_level: int, assignments: Array, party_sizes: Array) -> Dictionary:
	var cfg: Dictionary = Rules.book.income.handbooks
	var passive_base := float(cfg.hourly[Rules.band(unlocked_region)])
	var training_factor := 1.0 + float(cfg.training_bonus_pct) * maxi(0, training_level) / 100.0
	var passive := passive_base * float(cfg.passive_pct) / 100.0 * training_factor
	var teams: Array[float] = [0.0, 0.0]
	for team in 2:
		if team >= party_sizes.size() or int(party_sizes[team]) <= 0:
			continue
		if team >= assignments.size() or int(assignments[team]) < 0:
			continue
		var stage_index := int(assignments[team])
		var region := floori(float(stage_index) / Data.STAGES_PER_REGION)
		var stage := stage_index % Data.STAGES_PER_REGION + 1
		var team_base := float(cfg.hourly[Rules.band(region)])
		var pct := float(cfg.normal_team_pct)
		if is_specialty_stage(stage):
			# 用目标关卡同档双普通的产率计算增量，避免低档关吃到高档加成。
			var normal_pct := float(cfg.passive_pct) * training_factor + 2.0 * pct
			pct += normal_pct * (float(cfg.specialty_team_pct) - pct) / 100.0
		teams[team] = team_base * pct / 100.0
	return {
		"passive": passive,
		"teams": teams,
		"total": passive + teams[0] + teams[1],
		"base_hourly": passive_base,
		"training_factor": training_factor,
	}

func handbook_hourly_income(training_level := -1) -> Dictionary:
	var f: Dictionary = state.five_class
	var level := int(f.buildings.get("training", 0)) if training_level < 0 else training_level
	return handbook_rates(int(state.unlocked), level, f.assignments, [party_of(0).size(), party_of(1).size()])

static func _personal_hourly_rate(band: int) -> int:
	var cfg: Dictionary = Rules.book.income.handbooks
	var rates: Array = cfg.get("personal_hourly", [])
	if band >= 0 and band < rates.size():
		return int(rates[band])
	return int(Rules.book.income.time.rate)

func grant_team_xp(team: int, amount: int) -> void:
	_grant_team_natural_xp(team, amount)

func _grant_team_natural_xp(team: int, amount: int) -> int:
	if team not in [0, 1] or amount <= 0:
		return 0
	var f: Dictionary = state.five_class
	var fire := int(state.camp)
	var overflow := 0
	# 仅向本队实际出战成员发放自然经验；旧 training / bench 字段可读但不再生产。
	for id: String in party_of(team):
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
	if int(state.five_class.assignments[team]) != index:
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
	var rules: Dictionary = Rules.book.income.time
	var start := until - seconds
	var value := 0.0
	while start < until:
		var day := floori(start / 86400.0)
		_advance_day(clock, day)
		var stop := minf(until, (day+1)*86400.0)
		var span := stop - start
		var full := clampf(float(rules.fullHours)*3600 - float(clock.seconds), 0.0, span)
		value += full + (span - full) * float(rules.slow) / 100.0
		clock.seconds = minf(float(rules.fullHours)*3600, float(clock.seconds)+span)
		start = stop
	return value

func _produce(seconds: float, until := -1.0) -> Dictionary:
	state.game_seconds += seconds
	var totals := _credit_production(_effective_seconds(seconds, progression_time() if until < 0.0 or use_camp_clock else until))
	# Prepaid forge jobs use elapsed time, independent of the daily income reduction.
	ForgeOperations.advance_smelt(self, seconds)
	return totals

## Convert effective production time into the same per-team XP and resource batches for all callers.
func _credit_production(seconds: float) -> Dictionary:
	var f: Dictionary = state.five_class
	var band := Rules.band(state.unlocked)
	var totals := {"gold":0,"wood":0}
	var perks := CampNpcs.production_perks(state)
	var rates := [roundi(int(Rules.book.income.gold[band]) * (1.0 + perks.resident / 100.0)), roundi(_wood_hourly_income(band, int(state.camp)) * (1.0 + perks.pet / 100.0))]
	totals.xp = 0
	totals.handbooks = 0
	if not state.cleared.is_empty():
		var personal_rate := _personal_hourly_rate(band)
		for team in 2:
			if int(f.assignments[team]) < 0 or party_of(team).is_empty(): continue
			var balance := float(f.clock.xp[team]) + seconds * personal_rate / 3600.0
			var earned := floori(balance + 1e-7)
			f.clock.xp[team] = maxf(0.0, balance - earned)
			if earned > 0:
				totals.handbooks += _grant_team_natural_xp(team, earned)
				totals.xp += earned
		var handbook_rate := float(handbook_hourly_income().total)
		var handbook_balance := float(f.get("handbook_fraction", 0.0)) + seconds * handbook_rate / 3600.0
		var handbooks_produced := floori(handbook_balance + 1e-10)
		f.handbook_fraction = maxf(0.0, handbook_balance - handbooks_produced)
		if handbooks_produced > 0:
			totals.handbooks += Rules.credit_handbooks(f, handbooks_produced)
		if int(totals.xp) > 0: sync_profiles()
	for i in 2:
		var key := "gold" if i == 0 else "wood"
		var batch := int(Rules.book.income.payout[key])
		var balance := float(f.fraction[i]) + seconds * int(rates[i]) / (3600.0 * batch)
		var produced := floori(balance + 1e-10)
		totals[key] = mini(produced * batch, Rules.BALANCE_CAP - int(state[key]))
		f.fraction[i] = maxf(0.0, balance - produced)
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
	totals.exchanged = _advance_exchange(seconds)
	totals.gathered = gathered
	return totals

func advance_offline(start: int, end: int) -> void:
	if end > start:
		_produce(end - start, float(end))
		state.last_seen = end
		sync_profiles()

func apply_offline(now: int) -> Dictionary:
	if not state.has("five_class"):
		return super(now)
	var seconds := clampi(now-int(state.last_seen),0,28800)
	var result := _produce(seconds, float(now))
	var lines: Array = []
	if result.gathered > 0:
		lines.append(CopyFormat.resource_item(state.five_class.gather, result.gathered, true))
	for key: String in result.exchanged:
		lines.append(CopyFormat.resource_item(key, result.exchanged[key], true))
	result.merge({"seconds":seconds,"materials":lines})
	for team in 2:
		state.five_class.assignments[team] = -1
	state.last_seen = maxi(int(state.last_seen),now)
	sync_profiles()
	return result

func _gather_factor(fire: int, artisan: float) -> float:
	return (1.0 + artisan / 100.0) * (1.0 + float(Rules.book.camp_progression.gather_bonus_pct[fire - 1]) / 100.0)

func _wood_hourly_income(band: int, fire: int) -> int:
	var bonus := float(Rules.book.camp_progression.wood_bonus_pct[fire - 1])
	return roundi(float(Rules.book.income.wood[band]) * (100 + bonus) / 100.0)

func class_hourly_income(fire := -1) -> Dictionary:
	var bracket := Rules.band(state.unlocked)
	var camp := int(state.camp) if fire < 1 else fire
	var perks := CampNpcs.production_perks(state)
	var rates := {"gold": roundi(int(Rules.book.income.gold[bracket]) * (1.0 + perks.resident / 100.0)), "wood": roundi(_wood_hourly_income(bracket, camp) * (1.0 + perks.pet / 100.0))}
	for raw: String in Rules.RAW:
		rates[raw] = float(Rules.book.materials.gather[bracket]) * int(Rules.book.materials.yield_factor[raw]) * _gather_factor(camp, perks.artisan) if raw == state.five_class.gather else 0
	return rates

func class_catalog() -> Dictionary:
	var catalog := Rules.book.duplicate(true)
	catalog.aptitude_caps = Rules.Aptitude.CAPS.duplicate()
	catalog.aptitude_max_locks = Operations.Reroll.MAX_LOCKS
	return catalog

func class_next_style(slot: String, style: int, role: String) -> int:
	return Rules.next_style(slot, style, role)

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
	return {"core_enabled":preload("res://scripts/models/expedition/core_switch.gd").enabled(), "payments":payments, "gear_refunds":gear_refunds,
		"gold":state.gold,"wood":state.wood,"metals":state.metals,"materials":state.materials.duplicate(),"unlocked":state.unlocked,"band":Rules.band(state.unlocked),"roster":rows,
		"party":state.party.duplicate(),"party_b":state.party_b.duplicate(),"cleared":state.cleared.duplicate(),
		"production_perks":CampNpcs.production_perks(state),"rates":class_hourly_income(),"party_cap":party_cap(),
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
	id = Rules.template_id(id)
	var hero: Dictionary = Rules.book.heroes[id]
	var unlocked := Rules.unlocked(state, id)
	var hint := "" if unlocked else GameText.five_class("action.resolve.2") % Rules.gate(id)
	return {"job":Data.Names.group_title(class_visual(id)), "role":hero.role, "duty":hero.duty, "gate":{"ok":unlocked, "text":hint, "hint":hint}}


func class_candidate_profile(origin: String) -> Dictionary:
	var draft := Rules.recruit_draft(state, origin)
	if draft.is_empty(): return {}
	var projected: Dictionary = state.five_class.duplicate()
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


func class_visual(id: String) -> String:
	return Data.visual_of_slot(state.slots, id)

func class_label(id: String) -> String:
	return Data.visual_name(class_visual(id))

func milestone_ready(n: int) -> bool:
	return Data.stage_id(floori((n-1)/5.0),(n-1)%5+1) in state.cleared and not n in state.five_class.claimed

func camp_decor() -> Array:
	var f:Dictionary=state.five_class
	var decor:Dictionary=f.get("decor",{})
	return [decor.get("color",false),decor.get("chime",false),progression_time()<f.get("festival_until",0)]
