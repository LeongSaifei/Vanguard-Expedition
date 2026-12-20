extends "res://scripts/contracts/gameplay_module.gd"
## Deterministic simulation with no scene-tree or rendering dependencies.
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const CampResources = preload("res://scripts/models/camp/camp_resources.gd")
const MemberGrowth = preload("res://scripts/models/roster/member_growth.gd")
const Recruitment = preload("res://scripts/models/roster/recruitment.gd")
const RegionProgression = preload("res://scripts/models/expedition/region_progression.gd")
const ExpeditionRewards = preload("res://scripts/models/expedition/expedition_rewards.gd")
const CampProduction = preload("res://scripts/models/camp/camp_production.gd")
const DailyProductionLog = preload("res://scripts/models/camp/daily_production_log.gd")
const CampTime = preload("res://scripts/models/camp/camp_time.gd")
const Data = preload("res://scripts/models/game_data.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const Achievements = preload("res://scripts/models/achievements.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const ForgeOperations = preload("res://scripts/models/workshop/forge_operations.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const ShopTransactions = preload("res://scripts/models/workshop/shop_transactions.gd")
const BagArrangement = preload("res://scripts/models/workshop/bag_arrangement.gd")
const BagItemUse = preload("res://scripts/models/workshop/bag_item_use.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampOccasions = preload("res://scripts/models/camp/camp_occasion_transactions.gd")
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const ArchiveActionsRef = preload("res://scripts/models/actions/archive_actions.gd")
const NpcActionsRef = preload("res://scripts/models/actions/npc_actions.gd")
const ForgeActionsRef = preload("res://scripts/models/actions/forge_actions.gd")
const BagShopActionsRef = preload("res://scripts/models/actions/bag_shop_actions.gd")
const RosterActionsRef = preload("res://scripts/models/actions/roster_actions.gd")
const CampActionsRef = preload("res://scripts/models/actions/camp_actions.gd")

var action_registry: ActionRegistry
var _snapshot_cache := GameSnapshotBuilder.Cache.new()
var state: Dictionary = Data.starting_state()
var _expedition_party_locks: Dictionary = {}
var _production_clock := CampProduction.Clock.new()
var camp_clock: float:
	get:
		return _production_clock.camp
	set(value):
		_production_clock.camp = value
var calendar := Data.Calendar.new()
var climate_blessing: Dictionary:
	get: return camp_calendar_context.get("blessing", {})
var camp_calendar_context: Dictionary:
	get: return calendar.gameplay_at(float(state.game_seconds))
var _last_expedition_spoils_seq := 0
var _last_expedition_spoils := {}
var recent_loot := GameText.interface("game_model.recent_loot")
var ledger := EconomyLedger.new()
## 营历一日 = 现实 20 分钟（与 CampCalendar.CYCLE 保持一致），用于按营历日记录每日产出。
const CAMP_DAY_SECONDS := Data.CAMP_DAY_SECONDS
const MAX_DAILY_LOGS := DailyProductionLog.RETAINED_DAYS
const DAILY_LOG_FIELDS := DailyProductionLog.FIELDS

func _init(registry: ActionRegistry = null) -> void:
	action_registry = registry if registry != null else ActionRegistry.new()
	_register_default_actions(action_registry)

func _ledger(direction: String, channel: String, gold: int, wood: int, note := "", count := true) -> void:
	ledger.record(direction, channel, gold, wood, note, count)


func member_by_id(id: String) -> Dictionary:
	for member in state.roster:
		if member.id == id:
			return member
	return {}


## 槽位 →「这局这个人是谁」。职业、数值、立绘都从这里取；
## 直接写 hero_of(slot_id) 会拿到"同名职业模板"，随机化之后就是错的。
func hero_of(id: String) -> Dictionary:
	return Data.slot_hero(state.get("slots", {}), id)


## 槽位 → 这局的职业 id。所有按职业查表的地方（解锁规则、专精、战斗职业）都用它。
func archetype_of(id: String) -> String:
	return Data.archetype_of_slot(state.get("slots", {}), id)


func recruit_discount_rate() -> float:
	return minf(0.50, Data.recruit_discount_rate(climate_blessing) + float(CampHub.decree_bonuses(state).get("recruit_discount", 0.0)))


func sync_weather_prayer(mode: String, target_day: int) -> void:
	calendar.restore_weather_prayer({"mode": mode, "target_day": target_day})
	notify_changed()


func effective_recruit_cost(roster_size := -1) -> int:
	var n: int = roster_size if roster_size >= 0 else int(state.roster.size())
	return Data.recruit_cost(n, recruit_discount_rate())


## 大厅里还没入队的人（界面用来列"这批新人"）。
func lobby() -> Array:
	return Recruitment.lobby(self)


## 材料：木材存在 state.wood（v1 起就有这个字段，不动它），
## 其余五种放在 state.materials 里，旧存档缺这个字段时按 0 处理。
func material_amount(mat_id: String) -> int:
	return CampResources.material_amount(state, mat_id)


func _add_material(mat_id: String, amount: int) -> void:
	CampResources.add_material(state, mat_id, amount)


func _spend_material(mat_id: String, amount: int) -> bool:
	return CampResources.spend_material(state, mat_id, amount)


## 职业锁：条件是单调量，所以这里是纯派生查询，不写存档。
func hero_unlocked(id: String) -> bool:
	return bool(Data.unlock_state(archetype_of(id), state.roster, int(state.camp)).ok)


func party_cap() -> int:
	return Data.party_cap(int(state.camp))


func party_key(team := 0) -> String:
	return PartyRosterRules.party_key(team)


func party_of(team := 0) -> Array:
	return PartyRosterRules.party_of(state, team)


func available_members(team := 0) -> Array:
	return PartyRosterRules.available_members(state, team)


func expedition_party_locked(team: int) -> bool:
	return _expedition_party_locks.has(team)


func set_expedition_party_locked(team: int, locked: bool) -> void:
	if locked == expedition_party_locked(team):
		return
	if locked:
		_expedition_party_locks[team] = true
	else:
		_expedition_party_locks.erase(team)
	notify_changed()


func member_expedition_locked(member_id: String) -> bool:
	if member_id.is_empty():
		return false
	for team in Data.EXPEDITION_TEAMS:
		if expedition_party_locked(team) and party_of(team).has(member_id):
			return true
	return false


func combat_mods_for(member_id: String, team := -1) -> Dictionary:
	return ForgeWorkshop.combat_mods_for(state, member_id, archetype_of(member_id), team, String(hero_of(member_id).get("visual_id", "")))


func can_join(team: int, id: String, slot := -1) -> Dictionary:
	return PartyRosterRules.can_join(self, team, id, slot)


func _team_label(team: int) -> String:
	return PartyRosterRules.team_label(team)


func party_cost_of(team := 0) -> int:
	return PartyRosterRules.party_cost_of(self, team)


func teams_snapshot() -> Array:
	return PartyRosterRules.teams_snapshot(self)


func roster_cap() -> int:
	return Data.roster_cap(int(state.camp))


func job_cap() -> int:
	return Data.job_cap(int(state.camp))


func party_cost(extra := "") -> int:
	return PartyRosterRules.party_cost(self, extra)


func party_budget() -> int:
	return Data.party_budget(int(state.camp))


## 营火天花板：由"已通关区域数"决定（state.unlocked 就是通关区域数）。
func camp_cap() -> int:
	return Data.camp_cap(int(state.unlocked))


func camp_at_cap() -> bool:
	return int(state.camp) >= camp_cap()


## The last authored region has no subsequent duel that can raise this ceiling.
func camp_at_maximum() -> bool:
	return camp_at_cap() and int(state.unlocked) >= Data.REGIONS.size() - 1


## Camp construction follows the furthest unlocked region, including during replays.
func camp_frontier() -> Dictionary:
	var index := clampi(int(state.unlocked), 0, Data.REGIONS.size() - 1)
	return {"index": index, "name": str(Data.REGIONS[index].name),
		"progress": region_progress(index), "can_raise_cap": index < Data.REGIONS.size() - 1}


func region_progress(region := -1) -> int:
	return RegionProgression.region_progress(state, region)


func followers() -> int:
	return RegionProgression.followers(state)


func duel_ready() -> bool:
	return RegionProgression.duel_gate(state) == RegionProgression.DuelGate.READY


func talent_free_ready(now := 0) -> bool:
	return Recruitment.free_refresh_ready(state, now)


func job_count(extra := "") -> int:
	return Recruitment.job_count(state, extra)



## 未拥有 + 条件没满足 = 锁定。已拥有的角色永远算解锁（防止撤下队伍后被锁回去）。
func hero_locked(id: String) -> bool:
	return member_by_id(id).is_empty() and not hero_unlocked(id)

func tick(delta: float) -> void:
	if delta <= 0.0: return
	ForgeOperations.advance_smelt(self, delta)
	CampProduction.advance_online(state, _production_clock, calendar, ledger, message, changed, delta)


func expedition_cleared(stage_id: String) -> bool:
	## 这一关是否已经通关过（决定发首通奖励还是重复刷的小额奖励）。
	return state.get("cleared", []).has(Data.canonical_stage_id(stage_id))


## 远征结算返回实际入账与秘银溢出量，保留营地自动战斗的关卡指针。
func grant_expedition_reward(gold: int, wood: int, metals := 0, region := 0, stage := 1,
		mutual := false, materials: Dictionary = {}, active_seconds := -1.0) -> Dictionary:
	var result := ExpeditionRewards.grant(state, ledger, journey_day(), region, stage,
		{"gold": gold, "wood": wood, "metals": metals, "materials": materials, "active_seconds": active_seconds}, mutual, camp_calendar_context)
	recent_loot = result.message
	_last_expedition_spoils_seq += 1
	_last_expedition_spoils = result.spoils
	notify_message(recent_loot)
	_check_achievements()
	notify_changed()
	return result.credited


func upgrade(id: String) -> bool:
	return MemberGrowth.execute(self, "upgrade", id).ok


func _effective_forge_gold_cost(member: Dictionary) -> int:
	return MemberGrowth.forge_gold_cost(self, member)


## 强化消耗该职业的专属资材。
func forge(id: String) -> bool:
	return MemberGrowth.execute(self, "forge", id).ok


## ── 锻造坊动作实现（熔炉转料 / 刀铭铭刻 / 军械研造 / 战备油膏）──────────────
func _missing_workshop_resources(gold_need: int, mats: Dictionary) -> String:
	return CampResources.workshop_shortfall(state, gold_need, mats)


func _spend_workshop_resources(gold_need: int, mats: Dictionary, note: String) -> bool:
	return CampResources.pay_workshop(state, ledger, gold_need, mats, note)


func forge_smelt(from_mat: String, to_mat: String, batches := 1) -> bool:
	return ForgeOperations.smelt(self, from_mat, to_mat, batches)


func forge_craft_inscription(kind: String) -> bool:
	return ForgeOperations.craft_inscription(self, kind)


func forge_upgrade_inscription(uid: int) -> bool:
	return ForgeOperations.upgrade_inscription(self, uid)


func forge_equip_inscription(uid: int, member_id: String) -> bool:
	return ForgeOperations.equip_inscription(self, uid, member_id)


func forge_salvage_inscription(uid: int) -> bool:
	return ForgeOperations.salvage_inscription(self, uid)


func forge_research(doctrine_id: String) -> bool:
	return ForgeOperations.research(self, doctrine_id)


func forge_brew_oil(oil_id: String) -> bool:
	return ForgeOperations.brew_oil(self, oil_id)


func _camp_hub_context() -> Dictionary:
	return CampHub.resolve_calendar_context(journey_day(), camp_calendar_context)


func camp_caravan_buy(offer_id: String) -> bool:
	return CampOccasions.caravan(self, offer_id, true).ok


func camp_festival_ritual(occasion_id: String) -> Dictionary:
	var result := CampOccasions.ritual(self, occasion_id, true)
	if not result.ok:
		return {"ok": false}
	return {"ok": true, "ritual_id": result.ritual_id, "title": result.title, "reward_text": result.reward_text}


func forge_apply_oil(oil_id: String, team: int) -> bool:
	return ForgeOperations.apply_oil(self, oil_id, team)


func forge_brew_and_apply_oil(oil_id: String, team: int) -> bool:
	return ForgeOperations.brew_and_apply_oil(self, oil_id, team)


## 仅在远征胜利结算时由 ExpeditionProvider 调用；失败、超时与中途撤退绝不扣次。
func consume_team_oil(team: int) -> Dictionary:
	return ForgeOperations.consume_team_oil(self, team)


## ── 行囊与商铺动作实现 ─────────────────────────────────────────────────
func bag_use(item_id: String, target := "") -> Dictionary:
	return BagItemUse.apply(self, item_id, target)


func bag_display_curio(item_id: String) -> Dictionary:
	return BagArrangement.display_curio(self, item_id, true)


func bag_toggle_lock(item_id: String) -> Dictionary:
	return BagArrangement.toggle_lock(self, item_id, true)


func bag_mark_seen(item_id := "") -> Dictionary:
	if BagShop.mark_item_seen(state, item_id):
		notify_changed()
	return {"ok": true}



func shop_buy_daily(slot_idx: int, qty := 1) -> bool:
	return ShopTransactions.buy_daily(self, slot_idx, qty)


func shop_buy_staple(item_id: String, qty := 1) -> bool:
	return ShopTransactions.buy_staple(self, item_id, qty)


func shop_restock() -> bool:
	return ShopTransactions.restock(self)


func shop_sell_item(item_id: String, qty := 1) -> bool:
	return ShopTransactions.sell_item(self, item_id, qty)


func shop_sell_material(mat_id: String, qty := 1) -> bool:
	return ShopTransactions.sell_material(self, mat_id, qty)


func shop_sell_inscription(uid: int) -> bool:
	return ShopTransactions.sell_inscription(self, uid)


func shop_sell_curios_all() -> bool:
	return ShopTransactions.sell_curios_all(self)


func recruit(id: String) -> bool:
	return Recruitment.recruit_offer(self, id, true).ok


func talent_of(id: String) -> Dictionary:
	return Recruitment.talent_of(self, id)


func talent_attempt(id: String) -> int:
	return int(talent_of(id).get("attempt", 0))


func talent_locked(id: String) -> bool:
	return not member_by_id(id).is_empty()


func refresh_talent(id: String) -> bool:
	return Recruitment.refresh_talent(self, id)


## 刷新大厅：**换一批人**。
##
## 只换还没入队的人——已经招募的人职业和天赋都定型了，否则"天赋跟随角色"
## 就变成"天赋跟随大厅"，玩家可以靠反复刷大厅把一个人洗成绝世。
## 一次刷新换整批（而不是一个个刷），所以价格按一次算，复用的是每日免费那套额度。
func refresh_lobby(preference := "") -> bool:
	return Recruitment.refresh_lobby(self, preference)


## 每次刷大厅都要掷出真正不同的一批：拿时间戳 + 已刷次数当种子，
## 而不是拿固定值，否则第二次刷新跟第一次一模一样。
func _next_lobby_seed() -> int:
	var stamp := int(Time.get_unix_time_from_system())
	return absi((stamp * 2654435761 + int(state.get("lobby_rolled", 0)) * 40503) & 0x7FFFFFFF) + 1


func breakthrough(id: String) -> bool:
	return MemberGrowth.execute(self, "breakthrough", id).ok


func awaken(id: String) -> bool:
	return MemberGrowth.execute(self, "awaken", id).ok


func specialize(id: String, spec_id: String) -> bool:
	return MemberGrowth.execute(self, "spec", id, spec_id).ok


func toggle_party(id: String, team := 0) -> bool:
	return PartyRosterRules.toggle_party(self, id, team, true).is_empty()

func _notify_party_changed(team := 0) -> void:
	notify_changed()
	notify_message(CopyCatalog.FEEDBACK["party_updated_fmt"] % _team_label(team))

func upgrade_camp() -> bool:
	return CampActionsRef.expand(self).ok


func select_region(index: int) -> bool:
	if index < 0 or index > int(state.unlocked) or index >= Data.REGIONS.size():
		return false
	state.region = index
	state.stage = 1
	notify_changed()
	return true

func apply_offline(now: int) -> Dictionary:
	var report := CampProduction.apply_offline(state, _production_clock, ledger, now)
	ForgeOperations.advance_smelt(self, report.seconds)
	return report

func bind_services(app_services: AppServices) -> void:
	if app_services == null or action_registry == app_services.actions:
		return
	action_registry = app_services.actions
	_register_default_actions(action_registry)


static func _register_default_actions(registry: ActionRegistry) -> void:
	if registry == null:
		return
	ArchiveActionsRef.register(registry)
	NpcActionsRef.register(registry)
	ForgeActionsRef.register(registry)
	BagShopActionsRef.register(registry)
	RosterActionsRef.register(registry)
	CampActionsRef.register(registry)


func availability(action: String, id := "") -> Dictionary:
	if action_registry == null: return ActionRegistry.UNSUPPORTED_ACTION.duplicate()
	return action_registry.availability(self, action, id, ActionRegistry.UNSUPPORTED_ACTION)


func execute(action: String, id := "") -> Dictionary:
	if action_registry == null: return ActionRegistry.UNSUPPORTED_ACTION.duplicate()
	return action_registry.execute(self, action, id, ActionRegistry.UNSUPPORTED_ACTION)


func record_codex_encounter(visual_ids: Array) -> Array[String]:
	var batch := Codex.record_monsters(state, visual_ids, false)
	if not batch.new_ids.is_empty():
		notify_changed()
	return batch.new_ids


func record_codex_defeat(visual_ids: Array) -> Array[String]:
	var batch := Codex.record_monsters(state, visual_ids, true)
	if batch.recorded:
		_check_achievements()
		notify_changed()
	return batch.new_ids


func _missing_resources_reason(cost: Dictionary) -> String:
	return CampResources.bundle_shortfall(state, cost)


func _spend_resource_bundle(cost: Dictionary, ledger_reason: String) -> void:
	CampResources.pay_neighbor(state, ledger, cost, ledger_reason)


func _grant_resource_bundle(reward: Dictionary, ledger_reason: String) -> Array[String]:
	return Rewards.grant_neighbor(self, reward, ledger_reason)


func bag_equip_keepsake(ks_id: String) -> Dictionary:
	return BagArrangement.equip_keepsake(self, ks_id, true)


func _spend_tea_spirit(amount: int) -> void:
	CampNpcs.spend_tea_spirit(state, journey_day(), amount)


func codex_snapshot() -> Dictionary:
	return Codex.snapshot(state, func(id: String) -> String: return String(availability("claim_codex_milestone", id).reason))


## Unlocks are permanent. The pending list survives until the player collects each reward.
func _check_achievements() -> void:
	Achievements.record_unlocks(state)

## 成就快照，遵循 AchievementContract（公开成就与秘闻分开计数，行字段统一规范化）。
func achievement_snapshot() -> Dictionary:
	return Achievements.build_snapshot(
		state,
		state.pending_achievement_rewards,
		func(id: String) -> String: return String(availability("claim_achievement", id).reason)
	)


## 按"当前状态真实达成的"重建成就列表，返回被剔掉的条数（供 EconomyLedger 清洗脏档调用）。
func _rebuild_achievements() -> int:
	return Achievements.rebuild_unlocks(state)


func export_state() -> Dictionary:
	var saved := state.duplicate(true)
	saved.camp_production = _production_clock.progress_data()
	return saved


func initial_state() -> Dictionary:
	return Data.starting_state(Data.new_run_seed())

func replace_session(value: Dictionary) -> void:
	_production_clock = CampProduction.Clock.new()
	_expedition_party_locks.clear()
	_last_expedition_spoils_seq = 0
	_last_expedition_spoils = {}
	recent_loot = GameText.interface("game_model.recent_loot")
	ledger = EconomyLedger.new()
	restore_state(value)


func restore_state(value: Dictionary) -> void:
	state = value.duplicate(true)
	_production_clock.restore_progress(state.get("camp_production", {}))
	Data.restore_character_jobs(state)
	PartyRosterRules.restore_parties(self)
	RegionProgression.normalize_stage(state)
	CampTime.restore(state)
	calendar.normalize_gameplay_origin(float(state.game_seconds))
	ForgeWorkshop.restore_inscription_owners(state)
	Codex.sync_from_progress(state)
	ledger.on_state_restored(state)
	notify_changed()

func progress() -> Dictionary:
	return CampProduction.progress(state, camp_clock)

func snapshot() -> Dictionary:
	return GameSnapshotBuilder.build(self, _snapshot_cache)

func project_domains(domains: Array, since: Dictionary = {}) -> Dictionary:
	var value := GameSnapshotBuilder.build(self, _snapshot_cache, domains, since)
	return {"snapshot": value, "revisions": snapshot_revisions()}

func snapshot_revisions() -> Dictionary:
	return _snapshot_cache.revisions()


## 当前营历日（1-based，由在线与有收益挂机累积的 game_seconds 决定，每 20 分钟 1 日）。
func journey_day() -> int:
	return day_at_game_seconds(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))


static func day_at_game_seconds(seconds: float) -> int:
	return Data.Calendar.game_day(seconds)


func _record_daily_gain(gains: Dictionary, day_override := -1) -> void:
	if ledger.test_mode:
		return
	var day := day_override if day_override >= 1 else journey_day()
	DailyProductionLog.record(state, day, gains)
