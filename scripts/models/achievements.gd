extends RefCounted
## 计算功绩进度，维护已解锁和待领奖励列表。

const Metrics = preload("res://data/progress_metrics.json")
const Data = preload("res://scripts/models/game_data.gd")
const Contract = preload("res://scripts/contracts/achievement_contract.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampCalendar = preload("res://scripts/models/camp/camp_calendar_model.gd")
const SEVERE_WEATHERS := [5, 6, 8, 9, 11, 20, 22, 26]
const BOSS_FACTIONS := ["Swamp", "Void", "Undead", "Inferno"]
## Pure deterministic caches keyed by scan_days.
static var _weather_count_cache := {}
static var _festival_count_cache := {}
static var _event_count_cache := {}
static var _spell_count_cache := {}


static func validate_registry() -> Array[String]:
	var issues: Array[String] = []
	for key: String in Metrics.data:
		var mode: String = Metrics.data[key].mode
		if (mode == "test" and _tests.has(key)) or (mode == "count" and _counts.has(key)) \
				or (mode == "collection" and Codex.has_collection_metric(key)):
			continue
		issues.append("progress_metrics/%s: unbound %s provider" % [key, mode])
	return issues


static func catalog() -> Array:
	return Data.ACHIEVEMENTS


static func stages() -> Array:
	return Data.ACHIEVEMENT_STAGES


static func entry_of(id: String) -> Dictionary:
	for entry in Data.ACHIEVEMENTS:
		if String(entry.id) == id:
			return entry
	return {}


static func is_secret(id: String) -> bool:
	return bool(entry_of(id).get("hidden", false))


## 返回全部成就的当前规范化进度行，顺序与 Data.ACHIEVEMENTS 一致。
## 每行字段严格遵守 AchievementContract.ROW_KEYS（包含 unlocked / secret / state / claim_reason）。
static func evaluate(state: Dictionary) -> Array:
	return _evaluate_rows(state, [], Callable())


## 构建完整的功绩阁只读快照，严格符合 AchievementContract.SNAPSHOT_KEYS。
static func build_snapshot(state: Dictionary, pending_ids: Array = [], claim_reason_fn: Callable = Callable()) -> Dictionary:
	var rows := _evaluate_rows(state, pending_ids, claim_reason_fn)
	var pending_count := 0
	for row in rows:
		if bool(row.pending):
			pending_count += 1
	return Contract.make_snapshot(rows, Data.ACHIEVEMENT_STAGES, pending_count)


static func _evaluate_rows(state: Dictionary, pending_ids: Array, claim_reason_fn: Callable) -> Array:
	var rows: Array = []
	var names := {}
	var unlocked_list: Array = state.get("achievements", [])
	var ctx := {}
	for entry in Data.ACHIEVEMENTS:
		var id := String(entry.id)
		var goal := int(entry.goal)
		var recorded := unlocked_list.has(id)
		var progress := goal if recorded else _entry_progress(state, entry, ctx)
		var unlocked := recorded or progress >= goal
		if unlocked:
			progress = goal
		var secret := bool(entry.get("hidden", false))
		var pending := unlocked and pending_ids.has(id)
		var claimed := recorded and not pending
		var claim_reason := ""
		if pending and claim_reason_fn.is_valid():
			claim_reason = String(claim_reason_fn.call(id))
		var reward: Dictionary = entry.get("reward", {})
		rows.append(Contract.make_row(
			id,
			String(entry.name),
			String(entry.desc),
			int(entry.get("stage", Contract.STAGE_CAMP)),
			secret,
			unlocked,
			progress,
			goal,
			reward,
			_reward_label(reward, names),
			pending,
			claimed,
			claim_reason
		))
	return rows


## 一条成就发什么。找不到 id 时返回空字典（发奖侧据此什么都不做）。
static func reward_of(id: String) -> Dictionary:
	return entry_of(id).get("reward", {})


## 奖励的可读文案，界面和日志共用一份口径。空奖励返回空串。
static func reward_text(id: String) -> String:
	return reward_label(reward_of(id))


static func reward_label(reward: Dictionary) -> String:
	return _reward_label(reward, {})


static func _reward_label(reward: Dictionary, names: Dictionary) -> String:
	var parts: Array[String] = []
	for key in ["gold", "wood", "metals"]:
		var amount := int(reward.get(key, 0))
		if amount <= 0:
			continue
		if not names.has(key):
			names[key] = _resource_name(key)
		parts.append("%s ×%d" % [names[key], amount])
	return "、".join(parts)


static func _resource_name(key: String) -> String:
	match key:
		"gold": return GameText.interface("achievements.resource_name")
		"wood": return GameText.interface("achievements.resource_name_2")
		"metals": return GameText.interface("bag_shop.snapshot_bag.name")
		_: return key


## 阶段表（给界面分节用）。查表逻辑在 Data 那一层，这里只是同名的转发口。
static func stage_info(stage: int) -> Dictionary:
	return Data.achievement_stage(stage)


## 判定与面板共享同一套目标计算。ctx 仅在一次遍历内复用。
static func _entry_progress(state: Dictionary, entry: Dictionary, ctx: Dictionary) -> int:
	var metric := String(entry.get("test", entry.get("kind", "")))
	var spec: Dictionary = Metrics.data.get(metric, {})
	match String(spec.get("mode", "")):
		"test":
			return int(entry.goal) if _condition(state, metric, ctx) else 0
		"count":
			return _progress(state, metric, ctx)
		"collection":
			return Codex.milestone_progress(state, metric)
	return 0


## 模型结算只需要新解锁的 ID，顺序与功绩目录一致。
static func newly_unlocked(state: Dictionary, already: Array) -> Array:
	var fresh: Array = []
	var recorded: Array = state.get("achievements", [])
	var ctx := {}
	for entry in Data.ACHIEVEMENTS:
		var id := String(entry.id)
		var progress := _entry_progress(state, entry, ctx)
		if not already.has(id) and (progress >= int(entry.goal) or recorded.has(id)):
			fresh.append(id)
	return fresh


static func record_unlocks(state: Dictionary) -> void:
	var fresh := newly_unlocked(state, state.achievements)
	state.achievements.append_array(fresh)
	state.pending_achievement_rewards.append_array(fresh)


static func rebuild_unlocks(state: Dictionary) -> int:
	var previous: Array = state.get("achievements", []).duplicate()
	state["achievements"] = []
	var keep := newly_unlocked(state, [])
	state["achievements"] = keep
	state.pending_achievement_rewards = keep.filter(func(id): return not previous.has(id) or state.pending_achievement_rewards.has(id))
	var dropped := 0
	for id in previous:
		if not keep.has(id):
			dropped += 1
	return dropped


static func is_known(id: String) -> bool:
	return not entry_of(id).is_empty()


static func name_of(id: String) -> String:
	return String(entry_of(id).get("name", id))


## 秘闻的判定。每条都是"几个状态一起成立"，写成一个命名条件而不是数值阈值。
##
## 共同的约束：**只用 state 里已有的量**（party / roster / gear / level / cleared /
## materials / lobby_rolled / awakened / codex / npc_bonds / daily_logs），不新开存档字段。
static var _tests := {
	"lone_wolf": _test_lone_wolf,
	"bare_hands": _test_bare_hands,
	"even_keel": _test_even_keel,
	"carry": _test_carry,
	"hoarder": _test_hoarder,
	"gambler": _test_gambler,
	"awakened": _test_awakened,
	"mutual_wipe": _test_mutual_wipe,
	"all_clear": _test_all_clear,
	"peerless": _test_peerless,
	"minimalist": _test_minimalist,
	"hearth_keeper": _test_hearth_keeper,
	"storm_battle": _test_storm_battle,
	"moonlit_battle": _test_moonlit_battle,
	"codex_factions": _test_codex_factions,
	"all_weathers": _test_all_weathers,
	"holiday_winter_battle": _test_holiday_winter_battle,
	"solstice_battle": _test_solstice_battle,
	"spell_battle": _test_spell_battle,
	"npc_pet_whisperer": _test_npc_pet_whisperer,
	"npc_married": _test_npc_married,
}


static func _condition(state: Dictionary, name: String, ctx: Dictionary = {}) -> bool:
	var handler: Callable = _tests.get(name, Callable())
	return bool(handler.call(state, ctx)) if handler.is_valid() else false


# Only called once per manual terminal frame, before first-clear recruits join.
static func record_expedition(state: Dictionary, opening: Dictionary, won: bool, duel: bool) -> void:
	if opening.get("cells", {}).is_empty(): return
	var solo: bool = won and opening.cells.size() == 1
	state.solo_wins = mini(3, int(state.get("solo_wins", 0)) + 1) if solo else 0
	if not won: return
	if state.solo_wins == 3: state.solo_streak_earned = true
	if duel:
		if state.roster.size() == 3: state.trio_duel = true
		var plain := true
		for uid: String in opening.get("equipment", []):
			if int(state.five_class.inventory.get(uid, {}).get("enhance", -1)) != 0:
				plain = false
				break
		if plain: state.plain_duel = true


static func _test_lone_wolf(state: Dictionary, _ctx: Dictionary) -> bool:
	if state.has("five_class"): return state.get("solo_streak_earned", false)
	var deployed := (state.get("party", []) as Array).size() + (state.get("party_b", []) as Array).size()
	return deployed == 1 and (state.get("cleared", []) as Array).size() >= 3


static func _test_bare_hands(state: Dictionary, ctx: Dictionary) -> bool:
	if state.has("five_class"): return state.get("plain_duel", false)
	return _count_any_gear(state, ctx) == 0 and _cleared_duel(state, ctx)


static func _test_even_keel(state: Dictionary, _ctx: Dictionary) -> bool:
	var roster: Array = state.get("roster", [])
	if roster.size() < 4:
		return false
	return _extreme(state, "level", true) == _extreme(state, "level", false) \
		and _extreme(state, "level", false) >= 5


static func _test_carry(state: Dictionary, _ctx: Dictionary) -> bool:
	var levels: Array = []
	for member in state.get("roster", []):
		levels.append(int(member.get("level", 1)))
	if levels.size() < 2:
		return false
	var best := 0
	var second := 0
	for value in levels:
		if value > best:
			second = best
			best = value
		elif value > second:
			second = value
	return best - second >= 10


static func _test_hoarder(state: Dictionary, _ctx: Dictionary) -> bool:
	var materials: Dictionary = state.get("materials", {})
	for entry in Data.MATERIALS:
		var id := String(entry.id)
		var amount: int = int(state.get("wood", 0)) if id == "wood" else int(materials.get(id, 0))
		if amount < 60:
			return false
	return true


static func _test_gambler(state: Dictionary, _ctx: Dictionary) -> bool:
	return int(state.get("lobby_rolled", 0)) >= 25


static func _test_awakened(state: Dictionary, _ctx: Dictionary) -> bool:
	for member in state.get("roster", []):
		var progress: Dictionary = state.get("five_class", {}).get("members", {}).get(member.get("id", ""), {})
		var awakened := int(progress.get("breaks", 0)) >= 4 if state.has("five_class") else bool(member.get("awakened", false))
		if awakened:
			return true
	return false


static func _test_mutual_wipe(state: Dictionary, _ctx: Dictionary) -> bool:
	return int(state.get("mutual_wins", 0)) > 0


static func _test_all_clear(state: Dictionary, ctx: Dictionary) -> bool:
	var cleared_set := _cleared_set(state, ctx)
	for region in 3:
		for slot in range(1, Data.STAGES_PER_REGION + 1):
			if not cleared_set.has(Data.stage_id(region, slot)):
				return false
	return true


static func _test_peerless(state: Dictionary, _ctx: Dictionary) -> bool:
	for member in state.get("roster", []):
		var talent: Dictionary = member.get("talent", {})
		for key in Data.TALENT_KEYS:
			if Data.talent_tier_id(float(talent.get(key, 1.0))) == "peerless":
				return true
	return false


static func _test_minimalist(state: Dictionary, ctx: Dictionary) -> bool:
	if state.has("five_class"): return state.get("trio_duel", false)
	return (state.get("roster", []) as Array).size() == 3 and _cleared_duel(state, ctx)


static func _test_hearth_keeper(state: Dictionary, _ctx: Dictionary) -> bool:
	if state.has("five_class"):
		return int(state.get("camp", 1)) >= Data.CAMP_CAP_BASE and "stage_030" in state.get("cleared", [])
	return int(state.get("camp", 1)) >= Data.CAMP_CAP_BASE and (state.get("cleared", []) as Array).is_empty()


static func _test_storm_battle(state: Dictionary, ctx: Dictionary) -> bool:
	return _battled_on_matching_day(state, func(cal: RefCounted, day_num: int) -> bool:
		return SEVERE_WEATHERS.has(int(cal.conditions(day_num, false).weather)), ctx)


static func _test_moonlit_battle(state: Dictionary, ctx: Dictionary) -> bool:
	return _battled_on_matching_day(state, func(_cal: RefCounted, day_num: int) -> bool:
		return int(CampCalendar.moon_phase_at(day_num).id) == 4, ctx)


static func _test_codex_factions(state: Dictionary, ctx: Dictionary) -> bool:
	var cleared_set := _cleared_set(state, ctx)
	var codex_monsters: Dictionary = state.get("codex", {}).get("monsters", {})
	var factions := {}
	for region in Data.REGIONS.size():
		if region >= Expedition.BOSS_VISUALS.size():
			continue
		var boss_id := String(Expedition.BOSS_VISUALS[region])
		var beat := cleared_set.has(Data.stage_id(region, Data.DUEL_STAGE)) or bool(codex_monsters.get(boss_id, {}).get("defeated", false))
		if not beat:
			continue
		var faction := preload("res://scripts/models/roster/character_names.gd").group_id(boss_id)
		if BOSS_FACTIONS.has(faction):
			factions[faction] = true
	return factions.size() >= BOSS_FACTIONS.size()


static func _test_all_weathers(state: Dictionary, ctx: Dictionary) -> bool:
	return _experienced_weather_count(state, ctx) >= CampCalendar.REGULAR_WEATHER_COUNT


static func _test_holiday_winter_battle(state: Dictionary, ctx: Dictionary) -> bool:
	return _battled_on_matching_day(state, func(_cal: RefCounted, day_num: int) -> bool:
		return String(CampCalendar.camp_festival_at(day_num).get("id", "")) in ["christmas", "new_years_eve"], ctx)


static func _test_solstice_battle(state: Dictionary, ctx: Dictionary) -> bool:
	return _battled_on_matching_day(state, func(_cal: RefCounted, day_num: int) -> bool:
		return String(CampCalendar.solar_term_at(day_num).get("name", "")) in [GameText.interface("achievements.condition"), GameText.interface("achievements.condition_2")], ctx)


static func _test_spell_battle(state: Dictionary, ctx: Dictionary) -> bool:
	return _battled_on_matching_day(state, func(_cal: RefCounted, day_num: int) -> bool:
		return not CampCalendar.synoptic_spell_at(day_num).is_empty(), ctx)


static func _test_npc_pet_whisperer(state: Dictionary, _ctx: Dictionary) -> bool:
	return CampNpcs.pets_bond_reached(state, 3)

static func _shared_calendar(ctx: Dictionary) -> RefCounted:
	if not ctx.has("cal"):
		ctx["cal"] = CampCalendar.new()
	return ctx["cal"]


static func _battle_day_numbers(state: Dictionary, ctx: Dictionary) -> Array[int]:
	if ctx.has("battle_days"):
		return ctx["battle_days"]
	var days: Array[int] = []
	var logs: Variant = state.get("daily_logs", {})
	if logs is Dictionary and not (logs as Dictionary).is_empty():
		for key in (logs as Dictionary).keys():
			var entry: Variant = (logs as Dictionary)[key]
			if not entry is Dictionary or int((entry as Dictionary).get("battles", 0)) <= 0:
				continue
			var day_str := String(key)
			if day_str.is_valid_int():
				days.append(maxi(1, int(day_str)))
			else:
				var parsed := CampCalendar.parse_date(day_str)
				if parsed.is_empty():
					continue
				days.append(CampCalendar.date_number(parsed))
	ctx["battle_days"] = days
	return days


## 某个符合条件的营历日里是否记录了胜场（daily_logs[key].battles > 0）。
## 兼容运行期存档的整数营历日键（"15"）与日期串键（"1-1-15"）。
static func _battled_on_matching_day(state: Dictionary, predicate: Callable, ctx: Dictionary = {}) -> bool:
	var days := _battle_day_numbers(state, ctx)
	if days.is_empty():
		return false
	var cal := _shared_calendar(ctx)
	for day_num in days:
		if bool(predicate.call(cal, day_num)):
			return true
	return false


## 截至当前营历日共历经了多少种不同的自然天气（1..WEATHERS.size()）。
static func _experienced_weather_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("weather_count"):
		return int(ctx["weather_count"])
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	var scan_days := mini(maxi(1, current_day), CampCalendar.DAYS_PER_YEAR * 3)
	if _weather_count_cache.has(scan_days):
		var cached := int(_weather_count_cache[scan_days])
		ctx["weather_count"] = cached
		return cached
	var cal := _shared_calendar(ctx)
	var seen := {}
	for day_num in range(1, scan_days + 1):
		var w := int(cal.conditions(day_num, false).weather)
		if not CampCalendar.is_rare_weather(w):
			seen[w] = true
		if seen.size() >= CampCalendar.REGULAR_WEATHER_COUNT:
			break
	var count := seen.size()
	_weather_count_cache[scan_days] = count
	ctx["weather_count"] = count
	return count


## 截至当前营历日共历经了几个季节（1..4：春/夏/秋/冬）。
static func _experienced_seasons(state: Dictionary) -> int:
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	return clampi(1 + (maxi(1, current_day) - 1) / CampCalendar.DAYS_PER_SEASON, 1, CampCalendar.SEASONS_PER_YEAR)


## 截至当前营历日共历经了多少个二十四节气（每 5 营历日一节气，1..24）。
static func _experienced_solar_terms(state: Dictionary) -> int:
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	return clampi(1 + (maxi(1, current_day) - 1) / 5, 1, CampCalendar.SOLAR_TERMS.size())


## 截至当前营历日共历经了多少个营地大节假日（1..8）。
static func _experienced_festival_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("festival_count"):
		return int(ctx["festival_count"])
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	var scan_days := mini(maxi(1, current_day), CampCalendar.DAYS_PER_YEAR)
	if _festival_count_cache.has(scan_days):
		var cached := int(_festival_count_cache[scan_days])
		ctx["festival_count"] = cached
		return cached
	var seen := {}
	for day_num in range(1, scan_days + 1):
		var fid := String(CampCalendar.camp_festival_at(day_num).get("id", ""))
		if not fid.is_empty():
			seen[fid] = true
			if seen.size() >= CampCalendar.FESTIVALS.size():
				break
	var count := seen.size()
	_festival_count_cache[scan_days] = count
	ctx["festival_count"] = count
	return count


## 截至当前营历日共历经了多少类营地周期特殊事件（0..4）。
static func _experienced_event_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("event_count"):
		return int(ctx["event_count"])
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	var scan_days := mini(maxi(1, current_day), CampCalendar.DAYS_PER_YEAR)
	if _event_count_cache.has(scan_days):
		var cached := int(_event_count_cache[scan_days])
		ctx["event_count"] = cached
		return cached
	var seen := {}
	for day_num in range(1, scan_days + 1):
		var eid := String(CampCalendar.camp_special_event_at(day_num, -1, 0).get("id", ""))
		if not eid.is_empty():
			seen[eid] = true
			if seen.size() >= CampCalendar.SPECIAL_EVENTS.size():
				break
	var count := seen.size()
	_event_count_cache[scan_days] = count
	ctx["event_count"] = count
	return count


## 截至当前营历日共历经了多少段多日锋面季候期（0..5）。
static func _experienced_synoptic_spell_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("spell_count"):
		return int(ctx["spell_count"])
	var current_day := CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	var scan_days := mini(maxi(1, current_day), CampCalendar.DAYS_PER_YEAR)
	if _spell_count_cache.has(scan_days):
		var cached := int(_spell_count_cache[scan_days])
		ctx["spell_count"] = cached
		return cached
	var seen := {}
	for day_num in range(1, scan_days + 1):
		var sid := String(CampCalendar.synoptic_spell_at(day_num).get("id", ""))
		if not sid.is_empty():
			seen[sid] = true
			if seen.size() >= CampCalendar.SYNOPTIC_SPELLS.size():
				break
	var count := seen.size()
	_spell_count_cache[scan_days] = count
	ctx["spell_count"] = count
	return count


## 是否在任意节假日或特殊事件当日赢得过战斗。
static func _battled_on_occasion_day(state: Dictionary, ctx: Dictionary = {}) -> bool:
	return _battled_on_matching_day(state, func(_cal: RefCounted, day_num: int) -> bool:
		return not CampCalendar.camp_festival_at(day_num).is_empty() \
			or not CampCalendar.camp_special_event_at(day_num, -1, 0).is_empty(), ctx)


static func _cleared_set(state: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if ctx.has("cleared_set"):
		return ctx["cleared_set"]
	var out := {}
	for mark in state.get("cleared", []):
		out[Data.canonical_stage_id(String(mark))] = true
	ctx["cleared_set"] = out
	return out


## 根据已首通的远征关卡与实时图鉴记录，统计敌兵图鉴中已击败的独特敌兵种数（最多 50 种）。
static func _codex_monster_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("codex_monsters"):
		return int(ctx["codex_monsters"])
	var monsters := {}
	var cleared_set := _cleared_set(state, ctx)
	for stage_idx in Expedition.total_stages():
		if not cleared_set.has(Expedition.stage_id_at(stage_idx)):
			continue
		var waves: Array = Expedition.template_of(stage_idx).waves
		for wave in waves:
			for enemy in wave.enemies:
				var id := Expedition.enemy_visual(stage_idx, String(enemy.class_id), bool(enemy.get("boss", false)))
				if not id.is_empty():
					monsters[id] = true
	for id: String in Codex.defeated_monster_ids(state):
		monsters[id] = true
	var count := monsters.size()
	ctx["codex_monsters"] = count
	return count


## 是否打通过任意一个区域的决斗关（`stage_005` / `stage_010` 等）。
static func _cleared_duel(state: Dictionary, ctx: Dictionary = {}) -> bool:
	return _cleared_duel_count(state, ctx) > 0


## 首通了多少处区域决斗关。
static func _cleared_duel_count(state: Dictionary, ctx: Dictionary = {}) -> int:
	if ctx.has("duels"):
		return int(ctx["duels"])
	var cleared_set := _cleared_set(state, ctx)
	var count := 0
	for region in Data.REGIONS.size():
		if cleared_set.has(Data.stage_id(region, Data.DUEL_STAGE)):
			count += 1
	ctx["duels"] = count
	return count


static var _counts := {
	"roster": _count_roster,
	"party": _count_party,
	"cleared": _count_cleared,
	"duels": _count_duels,
	"weather_types": _count_weather_types,
	"seasons": _count_seasons,
	"solar_terms": _count_solar_terms,
	"camp_days": _count_camp_days,
	"festivals": _count_festivals,
	"special_events": _count_special_events,
	"festival_battles": _count_festival_battles,
	"synoptic_spells": _count_synoptic_spells,
	"seasonal_items": _count_seasonal_items,
	"codex_monsters": _count_codex_monsters,
	"npc_met": _count_npc_met,
	"npc_max_bond": _count_npc_max_bond,
	"forge_smelts": _count_forge_smelts,
	"forge_doctrine_total": _count_forge_doctrine_total,
	"npc_tea_parties": _count_npc_tea_parties,
	"npc_favors_done": _count_npc_favors_done,
	"npc_trinkets": _count_npc_trinkets,
	"npc_festivals_celebrated": _count_npc_festivals_celebrated,
	"npc_strolls": _count_npc_strolls,
	"npc_story_arcs": _count_npc_story_arcs,
	"npc_dilemmas_seen": _count_npc_dilemmas_seen,
	"any_level": _count_any_level,
	"any_gear": _count_any_gear,
	"all_level": _count_all_level,
	"camp": _count_camp,
	"gold": _count_gold,
	"broken": _count_broken,
	"spec": _count_spec,
}


static func _progress(state: Dictionary, kind: String, ctx: Dictionary = {}) -> int:
	var handler: Callable = _counts.get(kind, Callable())
	return int(handler.call(state, ctx)) if handler.is_valid() else 0


static func _count_roster(state: Dictionary, _ctx: Dictionary) -> int:
	return state.roster.size()


static func _count_party(state: Dictionary, _ctx: Dictionary) -> int:
	return maxi((state.get("party", []) as Array).size(), (state.get("party_b", []) as Array).size())


static func _count_cleared(state: Dictionary, _ctx: Dictionary) -> int:
	return (state.get("cleared", []) as Array).size()


static func _count_duels(state: Dictionary, ctx: Dictionary) -> int:
	return _cleared_duel_count(state, ctx)


static func _count_weather_types(state: Dictionary, ctx: Dictionary) -> int:
	return _experienced_weather_count(state, ctx)


static func _count_seasons(state: Dictionary, _ctx: Dictionary) -> int:
	return _experienced_seasons(state)


static func _count_solar_terms(state: Dictionary, _ctx: Dictionary) -> int:
	return _experienced_solar_terms(state)


static func _count_camp_days(state: Dictionary, _ctx: Dictionary) -> int:
	return maxi(1, CampCalendar.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS))))


static func _count_festivals(state: Dictionary, ctx: Dictionary) -> int:
	return _experienced_festival_count(state, ctx)


static func _count_special_events(state: Dictionary, ctx: Dictionary) -> int:
	return _experienced_event_count(state, ctx)


static func _count_festival_battles(state: Dictionary, ctx: Dictionary) -> int:
	return 1 if _battled_on_occasion_day(state, ctx) else 0


static func _count_synoptic_spells(state: Dictionary, ctx: Dictionary) -> int:
	return _experienced_synoptic_spell_count(state, ctx)


static func _count_seasonal_items(state: Dictionary, _ctx: Dictionary) -> int:
	return BagShop.seasonal_discovered_count(state)


static func _count_codex_monsters(state: Dictionary, ctx: Dictionary) -> int:
	return _codex_monster_count(state, ctx)


static func _count_npc_met(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.met_count(state)


static func _count_npc_max_bond(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.max_bond_level(state)


static func _count_forge_smelts(state: Dictionary, _ctx: Dictionary) -> int:
	return int(state.get("forge", {}).get("stats", {}).get("smelts", 0))


static func _count_forge_doctrine_total(state: Dictionary, _ctx: Dictionary) -> int:
	return ForgeWorkshop.doctrine_total(state)


static func _count_npc_tea_parties(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.tea_party_count(state)


static func _count_npc_favors_done(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.favors_completed_count(state)


static func _count_npc_trinkets(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.Trinkets.discovered_count(state)


static func _count_npc_festivals_celebrated(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.festivals_celebrated_count(state)


static func _count_npc_strolls(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.strolled_npc_count(state)


static func _count_npc_story_arcs(state: Dictionary, _ctx: Dictionary) -> int:
	return CampNpcs.story_arcs_completed_count(state)


static func _count_npc_dilemmas_seen(state: Dictionary, _ctx: Dictionary) -> int:
	var raw: Variant = state.get("npc_bonds", null)
	if not (raw is Dictionary):
		return 0
	var arr: Variant = (raw as Dictionary).get("seen_pairs", null)
	return (arr as Array).size() if arr is Array else 0


static func _test_npc_married(state: Dictionary, _ctx: Dictionary) -> bool:
	return not CampNpcs.Romance.spouse_id(state).is_empty()


static func _count_any_level(state: Dictionary, _ctx: Dictionary) -> int:
	return _extreme(state, "level", true)


static func _count_any_gear(state: Dictionary, _ctx: Dictionary) -> int:
	if not state.has("five_class"): return _extreme(state, "gear", true)
	var highest := 0
	for item: Dictionary in state.five_class.get("inventory", {}).values():
		highest = maxi(highest, int(item.get("enhance", 0)))
	return highest


static func _count_all_level(state: Dictionary, _ctx: Dictionary) -> int:
	if state.roster.is_empty():
		return 0
	return _extreme(state, "level", false)


static func _count_camp(state: Dictionary, _ctx: Dictionary) -> int:
	return int(state.camp)


static func _count_gold(state: Dictionary, _ctx: Dictionary) -> int:
	return int(state.gold)


static func _count_broken(state: Dictionary, _ctx: Dictionary) -> int:
	var count := 0
	for member in state.roster:
		var progress: Dictionary = state.get("five_class", {}).get("members", {}).get(member.get("id", ""), {})
		var broken := int(progress.get("breaks", 0)) > 0 if state.has("five_class") else bool(member.get("broken", false))
		if broken:
			count += 1
	return count


static func _count_spec(state: Dictionary, _ctx: Dictionary) -> int:
	var picked: Array = []
	for member in state.roster:
		var progress: Dictionary = state.get("five_class", {}).get("members", {}).get(member.get("id", ""), {})
		var spec := str(progress.get("branch_id", "")) if state.has("five_class") else str(member.get("spec", ""))
		if not spec.is_empty() and not picked.has(spec):
			picked.append(spec)
	return picked.size()

static func _extreme(state: Dictionary, field: String, want_max: bool) -> int:
	var best := 0 if want_max else Data.MAX_LEVEL
	var first := true
	for member in state.roster:
		var value := int(member.get(field, 0))
		if first:
			best = value
			first = false
		elif want_max:
			best = maxi(best, value)
		else:
			best = mini(best, value)
	return best


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_weather_count_cache.clear()
	_festival_count_cache.clear()
	_event_count_cache.clear()
	_spell_count_cache.clear()
