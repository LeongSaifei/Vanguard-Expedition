extends RefCounted
## 远征编排队伍、波次和奖励。V2 以整关计时，每波重建双方队伍，沿用开战时的布阵。
## 布阵预览只读当前所选波次，实战始终从第一波开始。

const Glossary = preload("res://scripts/contracts/glossary.gd")
const Data = preload("res://scripts/models/game_data.gd")
const CharacterNames = preload("res://scripts/models/roster/character_names.gd")
const Sim = preload("res://scripts/battle_core/point_circle/sim.gd")
const Config = preload("res://scripts/battle_core/point_circle/config.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")

const STEP := 1.0 / 60.0
const Catalog = preload("res://scripts/models/gameplay_catalog.gd")
const ExpeditionCatalog = preload("res://scripts/models/expedition/expedition_catalog.gd")

static var _campaign := Catalog.tables("expedition")
static var _battle: Dictionary = _campaign.get("battle", Catalog.EMPTY_DICTIONARY)
## 内核时间与真实时间之间的倍率，HUD 与波次时限对外仍使用真实秒。
static var BATTLE_TEMPO: float = _battle.get("tempo", 0.0)
static var WAVE_SECONDS: float = _battle.get("wave_seconds", 0.0)
static var WAVE_PAUSE: float = _battle.get("wave_pause", 0.0)
static var _layouts := Catalog.tables("expedition_layouts")
static var MAPS: Dictionary = _layouts.get("maps", Catalog.EMPTY_DICTIONARY)
static var STAGE_TEMPLATES: Array = _campaign.get("stage_templates", Catalog.EMPTY_ARRAY)
static var ENEMY_VISUALS: Dictionary = _campaign.get("enemy_visuals", Catalog.EMPTY_DICTIONARY)
static var REGION_ENEMY_VISUALS: Array = _campaign.get("region_enemy_visuals", Catalog.EMPTY_ARRAY)
static var BOSS_VISUALS: Array = _campaign.get("boss_visuals", Catalog.EMPTY_ARRAY)


static func stage_record(index: int) -> Dictionary:
	return _campaign.get("stage_records", {}).get(stage_id_at(index), {})


static func layout_id_at(index: int) -> String:
	if index < 0 or index >= total_stages():
		return "camp_road"
	return ExpeditionCatalog.layout_id(_layouts, index)


## 奖励结构（和营地挂机刻意做出区别）：
## - 营地挂机：每次胜利都给全额金币/木材，并推进区域/关卡指针 → 稳定、可预期的细水长流。
## - 远征：整关 45~70 秒，首通给满额 + 秘银（一次性大额），
##   之后重复刷只给 Data.REPEAT_RATE 的金币/木材、不再给秘银 → 鼓励往前推，而不是把第一关刷到天荒地老。
## 具体数字**不在这里写**：统一由 Data.stage_reward() 算，两条线才不会各给一个数。

## 旧地图默认格，保持前五席顺序。
const SLOTS := [Vector2i(0, 2), Vector2i(1, 2), Vector2i(0, 4), Vector2i(1, 4), Vector2i(0, 3), Vector2i(1, 3)]

const ClassCombat = preload("res://scripts/battle_core/point_circle/five_class_combat.gd")
var _class_combat: ClassCombat
var _sim: RefCounted = null
var _stage := -1
var _stage_map := {}
var _wave := 0
var _elapsed := 0.0
var _wave_elapsed := 0.0
var _accum := 0.0
var _pause := 0.0
var _finished := false
var _result := ""
## 这一关是"同归于尽"打下来的：最后一波双方全灭，敌人的血条清空了，我方也躺平了。
## 它算胜利（对面没了，关就在那儿），但要在结算里说清楚代价，也是隐藏成就的判据。
var _mutual := false
var _party: Array = []
var _roster: Array = []
var _unit_mods: Dictionary = {}
var _slots: Dictionary = {}
var _custom_placements: Dictionary = {}
var _visuals: Dictionary = {}
## 这一波里哪些单位是首领（template 里带 boss: true 的那些）。
## 界面靠它把首领画得更大、血条换金色；结算和快照也用它。
var _bosses: Dictionary = {}
## 只读界面展示用单位属性缓存（攻 / 攻速 / 移速 / 范围 / 名字与职业），零侵入战斗内核。
var _unit_meta: Dictionary = {}
var _events: Array = []
var _revives: Array = []
var _supply_options: Dictionary = {}
## 最近的命中反馈（谁被谁打到了）。内核的 hit 事件是一次性的，
## 界面需要它停留几百毫秒才看得见，所以这里带一个会衰减的寿命。
## 不做"伤害数字"是刻意的：挂机游戏里数字会糊满屏幕，闪一下 + 火花足够读懂。
var _hits: Array = []
## 命中反馈在界面上停留多久（真实秒）。
const HIT_LIFE := 0.26
const SPELL_HIT_LIFE := 0.50
## 伤害跳字（克制像素数字）在界面上停留多久（真实秒）。
const DAMAGE_POPUP_LIFE := 0.58
var _damage_popups: Array = []
var _damage_serial := 0
## 出手流水号供界面定位接触帧，单个单位的轮换顺序由其波内出手次数决定。
## 流水号跨 begin() 单调递增，避免界面把旧出手误判为新出手。
var _swings: Dictionary = {}
var _swing_ticks: Dictionary = {}
var _fall_serial := 0
var _stats: Dictionary = {}
var _impact_serial := 0
var _swing_count: int = 0
## 本次战斗新遭遇/新击败的敌方造型队列，由 ExpeditionProvider 排空写入图鉴模型。
var _codex_seen: Array[String] = []
var _codex_defeated: Array[String] = []
## ── 关卡索引 ────────────────────────────────────────────────────────────────
## 线性索引 = 区域 × 每区关数 + (关号 - 1)。关卡表是算出来的，不是数组，
## 所以外部只认 (region, stage) 或 id，别再按下标猜。
static func total_stages() -> int:
	return Data.REGIONS.size() * Data.STAGES_PER_REGION


static func stage_index(region: int, stage: int) -> int:
	return clampi(region, 0, Data.REGIONS.size() - 1) * Data.STAGES_PER_REGION + clampi(stage, 1, Data.STAGES_PER_REGION) - 1


static func region_of(index: int) -> int:
	return index / Data.STAGES_PER_REGION


static func stage_of(index: int) -> int:
	return index % Data.STAGES_PER_REGION + 1


static func template_of(index: int) -> Dictionary:
	if index < 0 or index >= total_stages():
		return {}
	var template: Dictionary = ExpeditionCatalog.stage_template(_campaign, index).duplicate()
	template.map = layout_id_at(index)
	return template


static func stage_id_at(index: int) -> String:
	if index < 0 or index >= total_stages():
		return ""
	return Data.stage_id(region_of(index), stage_of(index))


static func stage_name_at(index: int) -> String:
	var number := index + 1
	if number < 1:return GameText.battle_ui("expedition_provider.stage_name")
	var digits := [GameText.battle_ui("expedition.stage_name_at.digits"), GameText.battle_ui("expedition.stage_name_at.digits_2"), GameText.battle_ui("expedition.stage_name_at.digits_3"), GameText.battle_ui("expedition.stage_name_at.digits_4"), GameText.battle_ui("expedition.stage_name_at.digits_5"), GameText.battle_ui("expedition.stage_name_at.digits_6"), GameText.battle_ui("expedition.stage_name_at.digits_7"), GameText.battle_ui("expedition.stage_name_at.digits_8"), GameText.battle_ui("expedition.stage_name_at.digits_9"), GameText.battle_ui("expedition.stage_name_at.digits_10")]
	var numeral := str(number)
	if number < 10:
		numeral = digits[number]
	elif number < 100:
		numeral = (digits[number / 10] if number >= 20 else "") + GameText.battle_ui("expedition.stage_name_at") + (digits[number % 10] if number % 10 > 0 else "")
	elif number == 100:
		numeral = GameText.battle_ui("expedition.stage_name_at.hundred")
	return Glossary.team_status("stage") % numeral


static func is_duel(index: int) -> bool:
	return stage_of(index) == Data.DUEL_STAGE


static func index_of_id(id: String) -> int:
	id=Data.canonical_stage_id(id)
	for i in total_stages():
		if stage_id_at(i) == id:
			return i
	return -1


const LANDMARK_KINDS := ["outpost", "pass", "supply", "camp"]
static var _map_rows: Array[Dictionary] = []


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_map_rows.clear()


## Both teams use the same campaign. Keep only fixed data here and give callers detached rows.
static func _prepare_map_rows() -> void:
	if not _map_rows.is_empty():
		return
	for index in total_stages():
		var region := region_of(index)
		var stage := stage_of(index)
		var template := template_of(index)
		var visuals: Array[String] = []
		var monsters: Array = []
		for wave in template.waves:
			for enemy in wave.enemies:
				var boss := bool(enemy.get("boss", false))
				var visual := enemy_visual(index, String(enemy.class_id), boss)
				if visual.is_empty() or visuals.has(visual):
					continue
				var entry := {"visual": visual, "boss": boss, "name": boss_title(index) if boss else CharacterNames.title(visual)}
				if boss:
					visuals.push_front(visual)
					monsters.push_front(entry)
				else:
					visuals.append(visual)
					monsters.append(entry)
		var location := {
			"id": stage_id_at(index), "label": stage_name_at(index), "route_index": index,
			"landmark_id": stage_record(index).landmark,
			"landmark_kind": "duel" if is_duel(index) else LANDMARK_KINDS[(stage - 1) % LANDMARK_KINDS.size()],
			"duel": is_duel(index), "stage": stage, "region_index": region,
			"region_name": String(Data.REGIONS[region].name), "region_color": Color(Data.REGIONS[region].color),
			"waves": template.waves.size(), "description": String(template.get("desc", "")),
			"terrain_name": String(MAPS[layout_id_at(index)].get("name", "")),
			"enemy_visuals": visuals, "enemy_entries": monsters,
		}
		_map_rows.append({"location": location, "first": reward_for(index, true), "repeat": reward_for(index, false)})


static func map_location(index: int, cleared: bool) -> Dictionary:
	if index < 0 or index >= total_stages():
		return {}
	_prepare_map_rows()
	var row := _map_rows[index]
	var location: Dictionary = row.location.duplicate(true)
	location.reward = row["repeat" if cleared else "first"].duplicate()
	return location


static func stage_monsters(index: int) -> Array:
	if index < 0 or index >= total_stages():
		return []
	_prepare_map_rows()
	return _map_rows[index].location.enemy_entries.duplicate(true)


static func stage_list() -> Array:
	var rows: Array = []
	for i in total_stages():
		var template := template_of(i)
		var enemies := 0
		for wave in template.waves:
			enemies += wave.enemies.size()
		var region := region_of(i)
		var stage := stage_of(i)
		rows.append({"index": i, "id": stage_id_at(i), "name": stage_name_at(i),
			"desc": String(template.desc), "region": region, "stage": stage,
			"region_name": String(Data.REGIONS[region].name),
			"duel": is_duel(i), "reward": Data.stage_reward(region, stage),
			"repeat": reward_for(i, false),
			"waves": template.waves.size(), "enemies": enemies})
	return rows


## 结算用的实际到手奖励。first_clear 由存档里的「已通关」列表决定。
## 口径统一走 Data.stage_payout —— 自动战斗和远征拿的是同一份数字。
static func reward_for(stage_index: int, first_clear: bool) -> Dictionary:
	if stage_index < 0 or stage_index >= total_stages():
		return {"gold": 0, "wood": 0, "metals": 0, "first_clear": false}
	var payout := Data.stage_payout(region_of(stage_index), stage_of(stage_index), first_clear)
	payout["first_clear"] = first_clear
	return payout


static func wave_count(stage_index: int) -> int:
	var template := template_of(stage_index)
	if template.is_empty():
		return 0
	return template.waves.size()


## 某一关用的地图（内核格式：deployment + 可选 terrain）。
static func map_of(stage_index: int) -> Dictionary:
	var id := layout_id_at(stage_index)
	if not MAPS.has(id):
		push_error("远征关卡 %s 引用了未知地图布局 %s" % [stage_id_at(stage_index),id])
		return {}
	var source: Dictionary = MAPS[id]
	return preload("res://scripts/battle_art/board_art_library.gd").apply_selection(source, stage_record(stage_index).get("art", {}))


## 这一关的单波时限。模板可覆盖默认值，战斗判定和界面倒计时共用此口径。
static func wave_limit(stage_index: int) -> float:
	if stage_index < 0 or stage_index >= total_stages():
		return WAVE_SECONDS
	return float(template_of(stage_index).get("seconds", WAVE_SECONDS))


## 这一关的首领造型（按区域取）。非决斗关返回空串。
static func boss_visual(stage_index: int) -> String:
	if stage_index < 0 or stage_index >= total_stages():
		return ""
	var region := clampi(region_of(stage_index), 0, BOSS_VISUALS.size() - 1)
	return String(BOSS_VISUALS[region])


## 统一解析任意关卡任意敌兵的视觉造型（首领走 BOSS_VISUALS，常规敌兵按地域走 REGION_ENEMY_VISUALS）。
static func enemy_visual(stage_index: int, class_id: String, is_boss := false) -> String:
	return ExpeditionCatalog.enemy_visual(_campaign, stage_index, class_id, is_boss)


## 结算、关卡和图鉴共用魔物名。
static func boss_title(stage_index: int) -> String:
	if stage_index == 4:
		return GameText.battle_ui("expedition_provider.ruin_turret")
	if stage_index < 0 or stage_index >= total_stages():
		return ""
	return CharacterNames.title(enemy_visual(stage_index, "tank", true))



static func is_ranged_class(class_id: String) -> bool:
	return class_id == "archer" or class_id == "mage"


static func enemy_class_id(stage_index: int, enemy: Dictionary) -> String:
	return ExpeditionCatalog.enemy_class_id(_campaign, stage_index, enemy)


static func terrain_at(map_data: Dictionary, cell: Vector2i) -> String:
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return ""
	var rows: Variant = map_data.get("terrain", [])
	if rows is Array and cell.y < (rows as Array).size():
		var row: Variant = (rows as Array)[cell.y]
		if row is String and cell.x < (row as String).length():
			return (row as String).substr(cell.x, 1)
	return "."


static func deployment_at(map_data: Dictionary, cell: Vector2i) -> String:
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return "0"
	var rows: Variant = map_data.get("deployment", [])
	if rows is Array and cell.y < (rows as Array).size():
		var row: Variant = (rows as Array)[cell.y]
		if row is String and cell.x < (row as String).length():
			return (row as String).substr(cell.x, 1)
	return "0"


## 与 battle_core/point_circle/config.gd 完全一致的格点布阵合法性判定（单一真相源）。
static func is_cell_deployable(map_data: Dictionary, cell: Vector2i, class_id: String) -> Dictionary:
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return {"ok": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason")}
	var t := terrain_at(map_data, cell)
	if t == "#":
		return {"ok": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_2")}
	if deployment_at(map_data, cell) != "1":
		return {"ok": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_3")}
	if t == "F" and not is_ranged_class(class_id):
		return {"ok": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_4")}
	return {"ok": true, "reason": ""}


## 收集地图内所有红方合法部署格（all）与其中的远程高台格（fixed）。
static func deployable_cells(map_data: Dictionary) -> Dictionary:
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	var all_cells: Array[Vector2i] = []
	var fixed_cells: Array[Vector2i] = []
	for y in height:
		for x in width:
			var c := Vector2i(x, y)
			var t := terrain_at(map_data, c)
			if t != "#" and deployment_at(map_data, c) == "1":
				all_cells.append(c)
				if t == "F":
					fixed_cells.append(c)
	return {"all": all_cells, "fixed": fixed_cells}


static func hero_archetype(hero_id: String, roster: Array, slots: Dictionary = {}) -> String:
	var member := _member(roster, hero_id)
	if not member.is_empty():
		return Data.archetype_of_member(member)
	if not slots.is_empty():
		return Data.archetype_of_slot(slots, hero_id)
	return Data.default_archetype(hero_id)


static func hero_visual_id(hero_id: String, archetype: String, slots: Dictionary, member: Dictionary = {}) -> String:
	var progress: Dictionary = member.get("five", {})
	if progress.has("base_class_id"):
		var form := preload("res://scripts/models/roster/career/career_rules.gd").form_visual(archetype, progress)
		if not form.is_empty(): return form
	var visual := String(slots.get(hero_id, {}).get("visual", ""))
	return Data.visual_of(archetype) if visual.is_empty() else visual


const CoreSwitch = preload("res://scripts/models/expedition/core_switch.gd")

static func hero_class_id(hero_id: String, roster: Array, slots: Dictionary = {}) -> String:
	var arch := hero_archetype(hero_id, roster, slots)
	if CoreSwitch.enabled() and _member(roster, hero_id).has("five"):
		return "priest" if arch == "cleric" else StatMapper.battle_class(arch)
	return StatMapper.battle_class(arch, hero_visual_id(hero_id, arch, slots))


## 按地形智能生成默认站位：远程优先落位红区高台或后排，近战落位前排中路，100% 合法不重叠。
static func smart_default_placements(map_data: Dictionary, party: Array, roster: Array, slots: Dictionary = {}) -> Dictionary:
	var out := {}
	var taken := {}
	var info := deployable_cells(map_data)
	var all_cells: Array[Vector2i] = info.all
	var fixed_cells: Array[Vector2i] = info.fixed
	if all_cells.is_empty():
		if CoreSwitch.enabled() or party.size() > SLOTS.size():
			return out
		for i in party.size():
			out[String(party[i])] = SLOTS[i]
		return out
	var center_y := float(int(map_data.get("height", 8))) * 0.5 - 0.5
	var melee_candidates: Array[Vector2i] = []
	var ranged_candidates: Array[Vector2i] = []
	for c in fixed_cells:
		ranged_candidates.append(c)
	var normal_cells: Array[Vector2i] = []
	for c in all_cells:
		if not fixed_cells.has(c):
			normal_cells.append(c)
	var front_sorted := normal_cells.duplicate()
	front_sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x > b.x
		var da := absf(float(a.y) - center_y)
		var db := absf(float(b.y) - center_y)
		if not is_equal_approx(da, db):
			return da < db
		return a.y < b.y)
	melee_candidates.append_array(front_sorted)
	var back_sorted := normal_cells.duplicate()
	back_sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		var da := absf(float(a.y) - center_y)
		var db := absf(float(b.y) - center_y)
		if not is_equal_approx(da, db):
			return da < db
		return a.y < b.y)
	ranged_candidates.append_array(back_sorted)
	for i in party.size():
		var hid := String(party[i])
		var cid := hero_class_id(hid, roster, slots)
		var pool := ranged_candidates if is_ranged_class(cid) else melee_candidates
		var chosen := Vector2i(-1, -1)
		for cand in pool:
			if not taken.has(cand) and bool(is_cell_deployable(map_data, cand, cid).ok):
				chosen = cand
				break
		if chosen.x < 0:
			for cand in all_cells:
				if not taken.has(cand) and bool(is_cell_deployable(map_data, cand, cid).ok):
					chosen = cand
					break
		if chosen.x >= 0:
			out[hid] = chosen
			taken[chosen] = true
	return out


## 合并已保存阵型与默认阵型：保留合法且不冲突的记忆位置，为新增或失效队员自动补位。
static func resolve_placements(map_data: Dictionary, party: Array, roster: Array, slots: Dictionary = {}, saved: Dictionary = {}) -> Dictionary:
	var defaults := smart_default_placements(map_data, party, roster, slots)
	var out := {}
	var taken := {}
	var active_ids: Array[String] = []
	for i in party.size():
		active_ids.append(String(party[i]))
	for hid in active_ids:
		if not saved.has(hid):
			continue
		var raw: Variant = saved[hid]
		var cell := Vector2i(-1, -1)
		if raw is Vector2i:
			cell = raw as Vector2i
		elif raw is Array and (raw as Array).size() == 2:
			cell = Vector2i(int(raw[0]), int(raw[1]))
		var cid := hero_class_id(hid, roster, slots)
		if cell.x >= 0 and not taken.has(cell) and bool(is_cell_deployable(map_data, cell, cid).ok):
			out[hid] = cell
			taken[cell] = true
	var info := deployable_cells(map_data)
	var all_cells: Array[Vector2i] = info.all
	for hid in active_ids:
		if out.has(hid):
			continue
		var cid := hero_class_id(hid, roster, slots)
		var pref: Vector2i = defaults.get(hid, Vector2i(-1, -1))
		if pref.x >= 0 and not taken.has(pref) and bool(is_cell_deployable(map_data, pref, cid).ok):
			out[hid] = pref
			taken[pref] = true
			continue
		for cand in all_cells:
			if not taken.has(cand) and bool(is_cell_deployable(map_data, cand, cid).ok):
				out[hid] = cand
				taken[cand] = true
				break
	return out


## 构造战前布阵态快照（与战斗态完全同构，额外标注 phase="deploy" 与可部署格清单）。
static func preview_deployment_snapshot(stage_index: int, party: Array, roster: Array, placements: Dictionary, slots: Dictionary = {}, extra: Dictionary = {}, unit_mods: Dictionary = {}) -> Dictionary:
	var template := template_of(stage_index)
	if template.is_empty():
		return {}
	var map_data := map_of(stage_index).duplicate(true)
	var resolved := resolve_placements(map_data, party, roster, slots, placements)
	if party.size() > Data.PARTY_LIMIT or resolved.size() != party.size():
		return {"phase": "deploy", "units": [], "deployment_error": GameText.battle_ui("expedition_provider.incomplete")}
	var units: Array = []
	var ally_names := {}
	for i in party.size():
		var hid := String(party[i])
		var member := _member(roster, hid)
		var arch := hero_archetype(hid, roster, slots)
		var visual := hero_visual_id(hid, arch, slots, member)
		var cid := hero_class_id(hid, roster, slots)
		var def := StatMapper.expedition_definition(arch, member, hero_visual_id(hid, arch, slots), unit_mods.get(hid, {}))
		if CoreSwitch.enabled():
			def.merge(V2Setup._stats(member, arch, unit_mods.get(hid, {})), true)
		var cell: Vector2i = resolved[hid]
		var hero_name := Data.visual_name(visual, String(Data.hero(arch).get("name", hid)))
		var job_name := String(Data.hero(arch).get("job", cid))
		var uid := "p%d" % i
		ally_names[uid] = hero_name
		units.append({
			"id": uid,
			"hero_id": hid,
			"name": hero_name,
			"job": job_name,
			"level": int(member.get("level", 1)) if not member.is_empty() else 1,
			"gear_level": int(member.get("gear", 0)) if not member.is_empty() else 0,
			"team": "red",
			"class_id": cid,
			"visual": visual,
			"position": Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5),
			"cell": cell,
			"hp": float(def.get("hp", 100.0)),
			"max_hp": float(def.get("hp", 100.0)),
			"armor": float(def.get("armor", 0.0)),
			"damage": float(def.get("damage", 0.0)),
			"attack_interval": float(def.get("attack_interval", 1.0)),
			"move_speed": float(def.get("move_speed", 0.0)),
			"aoe_radius": float(def.get("aoe_radius", 0.0)),
			"range": float(def.get("range", 1.2)),
			"can_fixed": is_ranged_class(cid),
			"phase": "idle",
			"boss": false,
		})
	var waves_arr: Array = template.get("waves", [])
	var wave := clampi(int(extra.get("wave", 0)), 0, maxi(0, waves_arr.size() - 1))
	if not waves_arr.is_empty():
		var selected_wave: Dictionary = waves_arr[wave]
		var order := 0
		for enemy in selected_wave.get("enemies", []):
			var ecell: Array = enemy.cell
			var eid := "e%02d" % order
			var ecid := String(enemy.class_id)
			var edef := wave_enemy_stats(stage_index, enemy, extra.get("race", false))
			var is_boss := bool(enemy.get("boss", false))
			var evis := enemy_visual(stage_index, ecid, is_boss)
			units.append({
				"id": eid,
				"name": boss_title(stage_index) if is_boss else "",
				"team": "blue",
				"class_id": enemy_class_id(stage_index, enemy),
				"visual": evis,
				"position": Vector2(float(ecell[0]) + 0.5, float(ecell[1]) + 0.5),
				"cell": Vector2i(int(ecell[0]), int(ecell[1])),
				"hp": float(edef.get("hp", 100.0)),
				"max_hp": float(edef.get("hp", 100.0)),
				"damage": float(edef.get("damage", 0.0)),
				"armor": edef.armor,
				"attack_interval": float(edef.get("attack_interval", 1.0)),
				"move_speed": float(edef.get("move_speed", 0.0)),
				"aoe_radius": float(edef.get("aoe_radius", 0.0)),
				"range": float(edef.get("range", 1.2)),
				"phase": "idle",
				"boss": is_boss,
			})
			order += 1
	var cells_info := deployable_cells(map_data)
	var snap := {
		"phase": "deploy",
		"region": region_of(stage_index),
		"map": map_data,
		"units": units,
		"projectiles": [],
		"hits": [],
		"damage_popups": [],
		"swings": {},
		"stage_id": stage_id_at(stage_index),
		"stage_name": stage_name_at(stage_index),
		"wave": wave,
		"waves": wave_count(stage_index),
		"duel": stage_of(stage_index) == Data.DUEL_STAGE,
		"boss_title": boss_title(stage_index) if stage_of(stage_index) == Data.DUEL_STAGE else "",
		"elapsed": 0.0,
		"wave_elapsed": 0.0,
		"wave_seconds": float(V2Setup.STAGE_SECONDS) if CoreSwitch.enabled() else wave_limit(stage_index),
		"finished": false,
		"ally_names": ally_names,
		"deploy_cells": cells_info.all,
		"fixed_cells": cells_info.fixed,
		"placements": resolved,
	}
	for k in extra:
		if k != "wave": snap[k] = extra[k]
	return snap


const Session = preload("res://scripts/battle_core/pve_v2/v2_session.gd")
const V2Setup = preload("res://scripts/models/expedition/v2_setup.gd")
var _play: Session
var _setup := {}
var _frame := {}
var _heals: Array[Dictionary] = []
var _falls: Array[Dictionary] = []
var runtime_error := ""
var _underflows := 0
var _stage_labels := {}


func underflows() -> int:
	return _play.underflows() if _play != null else _underflows


func close() -> void:
	if _play != null:
		_underflows = _play.underflows()
		_play.close()
		_play = null


func _install_wave() -> void:
	_wave = int(_frame.wave_index) - 1
	_visuals.clear()
	_bosses.clear()
	_unit_meta.clear()
	_hits.clear()
	_damage_popups.clear()
	_heals.clear()
	_falls.clear()
	_swings.clear()
	_swing_ticks.clear()
	for row: Dictionary in _setup.placements + _setup.waves[_wave].enemies + _setup.waves[_wave].get("reserves", []):
		var uid := String(row.id)
		var visual := String(row.visual)
		_visuals[uid] = visual
		var meta: Dictionary = row.stats.duplicate()
		meta.erase("hp")
		meta["max_hp"] = row.stats.hp
		meta["class_id"] = row.class_id
		_unit_meta[uid] = meta
		if row.has("hero_id"):
			var hid := String(row.hero_id)
			var member := _member(_roster, hid)
			var hero := Data.hero(hero_archetype(hid, _roster, _slots))
			meta.merge({"hero_id": hid, "name": Data.visual_name(visual, String(hero.get("name", hid))),
				"job": hero.get("job", row.class_id), "level": member.level, "gear_level": member.get("gear", 0)})
			if not _stats.has(uid):
				_stats[uid] = {"unit_id": uid, "hero_id": hid, "visual": visual,
					"damage_dealt": 0.0, "damage_taken": 0.0, "fallen_wave": -1,
					"healing": 0.0, "kills": 0, "deaths": 0}
			_wave_totals(uid)
		else:
			if row.is_boss:
				_bosses[uid] = true
			meta["name"] = boss_title(_stage) if row.is_boss else Data.visual_name(visual, visual)
			_codex_seen.append(visual)


func _tick_v2(delta: float) -> void:
	var events := _play.advance(delta)
	if _play.get_status() == "error":
		runtime_error = str(_play.get_errors())
		close()
		_stage = -1
		return
	_frame = _play.playback_snapshot(true)
	if int(_frame.wave_index) != _wave + 1:
		_install_wave()
	_elapsed = float(_frame.total_time)
	_wave_elapsed = float(_frame.wave_active_time)
	_pause = float(_frame.wait_remaining) if _frame.phase == "reorganize" else 0.0
	_consume_events(events)
	if _play.get_status() == "finished":
		var victory := _play.get_result() == "victory"
		_mutual = victory
		for unit: Dictionary in _frame.units:
			if unit.team == "red" and unit.hp > 0:
				_mutual = false
		_finish("victory" if victory else "defeat")
		close()


func begin(stage_index: int, party: Array, roster: Array, random_seed := 0, custom_placements: Dictionary = {}, slots: Dictionary = {}, unit_mods: Dictionary = {}, supply_options: Dictionary = {}, fixed: Dictionary = {}, race_ability: String = "", idle_preview := false) -> Array[String]:
	close()
	_stage = -1
	_sim = null
	_frame = {}
	_setup = {}
	runtime_error = ""
	var errors: Array[String] = []
	if stage_index < 0 or stage_index >= total_stages():
		errors.append(GameText.battle_ui("expedition_provider.stage_gate.reason"))
		return errors
	if party.is_empty() or party.size() > Data.PARTY_LIMIT:
		errors.append(GameText.battle_ui("expedition.begin"))
		return errors
	var definitions := _definitions()
	errors.append_array(Config.validate_classes(definitions))
	var stage_map := map_of(stage_index)
	errors.append_array(Config.validate_map(stage_map))
	if not errors.is_empty():
		return errors
	_stage = stage_index
	_underflows = 0
	_stage_labels = {"name": stage_name_at(_stage), "id": stage_id_at(_stage),
		"reward": reward_for(_stage, true), "waves": wave_count(_stage)}
	_stage_map = stage_map
	_party = party.duplicate()
	_roster = roster.duplicate(true)
	_class_combat = ClassCombat.new() if not CoreSwitch.enabled() and _member(_roster,String(_party[0])).has("five") else null
	_unit_mods = unit_mods.duplicate(true) if unit_mods is Dictionary else {}
	_slots = slots.duplicate(true)
	_custom_placements = resolve_placements(_stage_map, _party, _roster, _slots, custom_placements)
	if _custom_placements.size() != party.size():
		_stage = -1
		errors.append(GameText.battle_ui("expedition_provider.incomplete"))
		return errors
	_wave = 0
	_elapsed = 0.0
	_wave_elapsed = 0.0
	_pause = 0.0
	_finished = false
	_result = ""
	_mutual = false
	_events.clear()
	_revives.clear()
	_supply_options = supply_options.duplicate(true)
	_visuals.clear()
	_bosses.clear()
	_unit_meta.clear()
	_hits.clear()
	_damage_popups.clear()
	# 出手流水号清空、但计数器保留：新一轮的第一刀一定比上一轮见过的号大。
	_swings.clear()
	_swing_ticks.clear()
	_stats.clear()
	_fall_serial = 0
	_codex_seen.clear()
	_codex_defeated.clear()
	if CoreSwitch.enabled():
		var cells := _custom_placements.duplicate()
		# Fill missing seats only. Explicit illegal or conflicting cells still fail setup.
		cells.merge(custom_placements, true)
		_setup = V2Setup.build(stage_index, party, roster, random_seed, cells, slots, unit_mods, fixed, race_ability)
		if not _setup.ok:
			_stage = -1
			return _setup.errors
		_play = Session.new()
		errors = _play.begin(_setup, {}, {"prefill_ticks": 1} if idle_preview else {})
		if not errors.is_empty():
			close()
			_stage = -1
			return errors
		_frame = _play.playback_snapshot(true)
		_install_wave()
		return errors
	var started := _start_wave(0, random_seed)
	if not started.is_empty():
		_stage = -1
	return started


func active() -> bool:
	return _stage >= 0 and not _finished and (_play != null or _sim != null or _pause > 0.0)


func playback_cursor() -> Dictionary:
	if _play == null:
		return {}
	return {"frames": _play.consumed_frames(), "phase": _play.get_status(), "wait": _frame.wait_remaining}


## Rebuild only the battle simulation. No model ticks, rewards or item debits during seek.
func restore_cursor(cursor: Dictionary, idle_display := false) -> bool:
	if _seek_cursor(cursor):
		return true
	# Roster changes can move the wave boundary of a certified idle display.
	# Only that display may resume at the same frame in a different phase.
	return idle_display and active() and runtime_error.is_empty() and _play != null \
		and _play.consumed_frames() == int(cursor.frames)


func _seek_cursor(cursor: Dictionary) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while _play != null and Time.get_ticks_msec() < deadline:
		var left := int(cursor.frames) - _play.consumed_frames()
		var phase := _play.get_status()
		if left == 0 and phase == cursor.phase:
			var skip := float(_frame.wait_remaining) - float(cursor.wait)
			if skip < -0.00001:
				return false
			if skip > 0.0:
				_tick_v2(skip)
			drain_revives()
			return active() and _play.get_status() == phase
		if phase in ["reorganize", "tail_wait"]:
			_tick_v2(float(_frame.wait_remaining))
		elif left <= 0:
			return false
		else:
			var span := mini(left, Session.MAX_STEPS_PER_ADVANCE) * Session.STEP
			if has_playback_time(span):
				_tick_v2(span)
			else:
				OS.delay_usec(250)
	return false


func has_playback_time(seconds: float) -> bool:
	return _play == null or _play.has_playback_time(seconds)


func finished() -> bool:
	return _finished


func drain_codex_events() -> Dictionary:
	var seen := _codex_seen.duplicate()
	var defeated := _codex_defeated.duplicate()
	_codex_seen.clear()
	_codex_defeated.clear()
	return {"seen": seen, "defeated": defeated}


func tick(delta: float) -> void:
	if _stage < 0:
		return
	var budget := minf(delta, 0.25)
	# 命中反馈按真实时间衰减：内核已经把它当瞬时事件抛出来了，
	# 界面要靠这点余晖才看得见"打到了"，否则每一帧都是一闪而过。
	#
	# 这一步必须排在 _finished 的提前返回之前：最后一击打死首领时会留下一条没走完的余晖，
	# 战斗一结束就不再 tick 的话，胜利画面上那颗火花会永远糊在那里。
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i]["life"] = float(_hits[i]["life"]) - budget
		if float(_hits[i]["life"]) <= 0.0:
			_hits.remove_at(i)
	for i in range(_damage_popups.size() - 1, -1, -1):
		_damage_popups[i]["life"] = float(_damage_popups[i]["life"]) - budget
		if float(_damage_popups[i]["life"]) <= 0.0:
			_damage_popups.remove_at(i)
	if _finished:
		return
	for effects: Array in [_heals, _falls]:
		for i in range(effects.size() - 1, -1, -1):
			effects[i].life -= budget
			if effects[i].life <= 0:
				effects.remove_at(i)
	if _play != null:
		_tick_v2(budget)
		return
	_elapsed += budget
	if _pause > 0.0:
		_pause -= budget
		if _pause <= 0.0:
			_advance_wave()
		return
	if _sim == null:
		return
	# 对外的两个秒表都按真实时间走，只有内核按倍速吃时间。
	_wave_elapsed += budget
	_accum += budget * (1.0 if _class_combat != null else BATTLE_TEMPO)
	while _accum >= STEP and not _finished:
		_accum -= STEP
		_sim.step()
		_drain()
		if _sim.get_status() != "finished":
			continue
		# 内核用 timeout 兜底单波时长，到点判和（result = "draw"）。
		# "和"其实有两种，必须分开看：
		# - 超时（draw_reason = "timeout"）：人还活着、血没打完 → 输；
		# - 双方全灭（draw_reason = "wipe"）：对面已经清空了，只是自己也躺下了 →
		#   这一波算过。玩家是拿命把这一关换下来的，判负等于否掉他唯一一次胜利。
		var outcome := wave_outcome(String(_sim.get_result()), String(_sim.get_draw_reason()))
		if outcome != "defeat":
			if _wave + 1 >= wave_count(_stage):
				# 最后一波靠同归于尽结束 → 整关记为"惨胜"，结算面板和隐藏成就都要用。
				_mutual = outcome == "mutual"
				_finish("victory")
			else:
				# 波与波之间我方**回满血**（见 _start_wave 里的说明）：
				# 一波打完就是一场独立的小战斗，只留一个补给停顿。
				_pause = WAVE_PAUSE
		else:
			_finish("defeat")
	_events = _events.slice(maxi(0, _events.size() - 8))


func _advance_wave() -> void:
	_wave += 1
	_wave_elapsed = 0.0
	var errors := _start_wave(_wave, 0)
	if not errors.is_empty():
		_finish("defeat")


func _finish(result: String) -> void:
	_finished = true
	_result = result


## 一波打完算赢还是算输。抽成纯函数是为了能被单测钉住 ——
## 这段判定藏在 tick 的循环里，靠模拟去撞"双方同一刻全灭"太不稳定。
##
## 返回值是 "victory" / "mutual" / "defeat"：
## - "red"：清空对面且自己活下来；
## - "draw" + "wipe"：双方全灭 —— **算过**。对面确实被清空了，
##   玩家是用最后一点血把这一关换下来的，判负等于否掉他唯一一次胜利；
## - "draw" + "timeout"：时间到、人还活着、血没打完 —— 输，和以前一致；
## - 其它（"blue" 等）：输。
static func wave_outcome(result: String, draw_reason: String) -> String:
	if result == "red":
		return "victory"
	if result == "draw" and draw_reason == "wipe":
		return "mutual"
	return "defeat"


func _start_wave(index: int, random_seed: int) -> Array[String]:
	var template := template_of(_stage)
	if template.is_empty():
		return [GameText.battle_ui("expedition_provider.stage_gate.reason")]
	var wave: Dictionary = template.waves[index]
	var definitions := _definitions()
	_unit_meta.clear()
	var placements: Array = []
	for i in _party.size():
		var hero_id := String(_party[i])
		var slot: Vector2i = _custom_placements[hero_id]
		var member := _member(_roster, hero_id)
		var arch := hero_archetype(hero_id, _roster, _slots)
		var source := hero_visual_id(hero_id, arch, _slots)
		var hero_visual := hero_visual_id(hero_id, arch, _slots, member)
		var cid := StatMapper.battle_class(arch, source)
		var unit := {"id": "p%d" % i, "team": "red",
			"class_id": cid,
			"position": Vector2(float(slot.x) + 0.5, float(slot.y) + 0.5)}
		# 同职业的两个角色（守卫/统领、法师/圣骑士）会共用 definitions 里的同一套数值，
		# 这里给每个单位单独带一份 definition，让两个人的数值各算各的。
		var udef := StatMapper.expedition_definition(arch, member, source, _unit_mods.get(hero_id, {}))
		unit["definition"] = udef
		var hero_name := Data.visual_name(hero_visual, String(Data.hero(arch).get("name", hero_id)))
		var job_name := String(Data.hero(arch).get("job", cid))
		_unit_meta["p%d" % i] = {
			"hero_id": hero_id,
			"name": hero_name,
			"job": job_name,
			"level": int(member.get("level", 1)) if not member.is_empty() else 1,
			"gear_level": int(member.get("gear", 0)) if not member.is_empty() else 0,
			"damage": float(udef.get("damage", 0.0)),
			"attack_interval": float(udef.get("attack_interval", 1.0)),
			"move_speed": float(udef.get("move_speed", 0.0)),
			"aoe_radius": float(udef.get("aoe_radius", 0.0)),
		}
		# 波与波之间我方**回满血**，阵亡的成员下一波重新上场。
		##
		# 以前（3d2dedea）是"残血带进下一波、阵亡不复活"，理由是"三波别变成同一个过程打三遍"。
		# 但那个规则是**单边**的：怪物每一波都是满血的新兵（上一波的全部阵亡），
		# 只有我方在掉血、在减员。结果一关的成败变成了"你有没有一管血连打三波"，
		# 而不是"你能不能清掉这三波"——用户口径是后者。
		##
		# 现在每一波都是独立的一场：双方满血开打，清掉这一波才进下一波。
		# "别打三遍"改由波次编排解决（每波的敌人配置/站位不同），
		# 不再靠惩罚玩家的血量来制造推进感。
		_visuals["p%d" % i] = hero_visual
		if not _stats.has("p%d" % i):
			_stats["p%d" % i] = {
				"unit_id": "p%d" % i,
				"hero_id": hero_id,
				"visual": hero_visual,
				"damage_dealt": 0.0,
				"damage_taken": 0.0,
				"fallen_wave": -1,
			}
		placements.append(unit)
	if wave.enemies.size() > ExpeditionCatalog.MAX_ENEMIES:
		return [GameText.battle_ui("battle_config.validate_deployment_18") % ExpeditionCatalog.MAX_ENEMIES]
	var order := 0
	for enemy in wave.enemies:
		var cell: Array = enemy.cell
		var unit_id := "e%02d" % order
		var edef := encounter_stats(_stage, index, enemy)
		var is_boss := bool(enemy.get("boss", false))
		placements.append({"id": unit_id, "team": "blue",
			"class_id": enemy_class_id(_stage, enemy),
			"position": Vector2(float(cell[0]) + 0.5, float(cell[1]) + 0.5),
			"definition": edef})
		_unit_meta[unit_id] = {
			"name": boss_title(_stage) if is_boss else "",
			"damage": float(edef.get("damage", 0.0)),
			"armor": edef.armor,
			"attack_interval": float(edef.get("attack_interval", 1.0)),
			"move_speed": float(edef.get("move_speed", 0.0)),
			"aoe_radius": float(edef.get("aoe_radius", 0.0)),
		}
		# 首领换一身造型：它和杂兵是同一个战斗职业，就只有造型能把"这是个大家伙"说清楚。
		if is_boss:
			_bosses[unit_id] = true
		_visuals[unit_id] = enemy_visual(_stage, String(enemy.class_id), is_boss)
		var visual_id := String(_visuals.get(unit_id, ""))
		if not visual_id.is_empty():
			_codex_seen.append(visual_id)
		order += 1
	var sim: RefCounted = Sim.new()
	sim.include_impact_directions = true
	sim.sync_attack_poses = true
	sim.impact_bosses = _bosses.duplicate()
	sim.include_audio_release_ticks = true
	var options := {"random_seed": random_seed, "max_units": Data.PARTY_LIMIT,
		"timeout": wave_limit(_stage) * (1.0 if _class_combat != null else BATTLE_TEMPO)}
	options.merge(_supply_options, true)
	var started: Array[String] = sim.start(_stage_map.duplicate(true), placements, definitions, options)
	if started.is_empty():
		_sim = sim
		if _class_combat != null:
			var profiles := {}
			for i in _party.size():
				var p: Dictionary = _member(_roster,_party[i]).five.duplicate(true)
				p.oil = false
				profiles["p%d" % i] = p
			sim.class_combat = _class_combat
			_class_combat.terrain=sim._terrain
			_class_combat.bosses=sim.impact_bosses
			for body in sim._units_by_id.values():
				if body.team == "blue": body.armor = _unit_meta[body.id].armor
			_class_combat.bind_wave(sim._units_by_id, profiles)
	return started


func _drain() -> void:
	_consume_events(_sim.drain_events())


func _wave_totals(uid: String) -> Dictionary:
	var waves: Dictionary = _stats[uid].get_or_add("by_wave", {})
	return waves.get_or_add(_wave + 1, {"dealt": 0.0, "taken": 0.0, "healed": 0.0, "killers": []})


func _consume_events(events: Array) -> void:
	for event: Dictionary in events:
		var kind := String(event.get("type", event.get("kind", "")))
		if kind in ["cast", "absorb", "share", "interrupt", "cleanse", "dispel", "displace"] and _play != null:
			var actor_id := String(event.source_id)
			if _stats.has(actor_id):
				var totals: Dictionary = _stats[actor_id]
				var field := "absorbed" if kind == "absorb" else ("shared" if kind == "share" else kind + "_count")
				var credit := float(event.amount) if kind in ["absorb", "share"] else 1.0
				totals[field] = float(totals.get(field, 0)) + credit
		elif kind == "heal" and _play != null:
			var src := String(event.get("source_id", ""))
			var amount := float(event.get("amount", 0.0))
			if _stats.has(src):
				_stats[src].healing += amount
				_wave_totals(src).healed += amount
			if amount > 0:
				_damage_serial += 1
				var heal := event.duplicate()
				heal.merge({"serial": _damage_serial, "life": DAMAGE_POPUP_LIFE, "duration": DAMAGE_POPUP_LIFE,
					"from": event.get("source_position", event.get("position", Vector2.ZERO))})
				_heals.append(heal)
		elif kind == "damage":
			var amount := maxf(0.0, float(event.get("amount", 0.0)))
			var src := String(event.get("source_id", ""))
			var dst := String(event.get("target_id", ""))
			if _stats.has(src):
				if _play != null and event.get("lethal", false) and amount > 0:
					_stats[src].kills += 1
				_wave_totals(src).dealt += amount
				_stats[src]["damage_dealt"] = float(_stats[src]["damage_dealt"]) + amount
			if _stats.has(dst):
				var summary := _wave_totals(dst)
				summary.taken += amount
				if amount > 0 and not _stats.has(src):
					var enemy_name := str(_unit_meta.get(src, {}).get("name", ""))
					if not enemy_name.is_empty():
						var incoming: Dictionary = _stats[dst].get_or_add("incoming", {})
						incoming[enemy_name] = float(incoming.get(enemy_name, 0.0)) + amount
				if amount > 0 and (_play == null or event.get("lethal", false)):
					var visual := str(_visuals.get(src, ""))
					summary["last_hit"] = str(_unit_meta.get(src, {}).get("name", Data.visual_name(visual, src)))
				_stats[dst]["damage_taken"] = float(_stats[dst]["damage_taken"]) + amount
			if amount >= 0.5:
				_damage_serial += 1
				_damage_popups.append({
					"serial": _damage_serial,
					"target_id": dst,
					"source_id": src,
					"position": event.get("position", Vector2.ZERO),
					"amount": amount,
					"kind": String(event.get("kind", "melee")),
					"release_tick": int(event.get("release_tick", -1)),
					"lethal": false,
					"life": DAMAGE_POPUP_LIFE,
					"duration": DAMAGE_POPUP_LIFE,
				})
				if _damage_popups.size() > 20:
					_damage_popups.remove_at(0)
		elif kind in ["death", "result"]:
			_events.append(event)
			if kind == "death":
				var victim := String(event.get("unit_id", event.get("id", "")))
				if _play != null:
					if _stats.has(victim):
						_stats[victim].deaths += 1
					_damage_serial += 1
					var fall: Dictionary = _unit_meta.get(victim, {}).duplicate()
					fall.merge({"id": victim, "team": event.team, "position": event.position,
						"visual": _visuals.get(victim, ""), "boss": _bosses.has(victim),
						"hp": 0, "phase": "dead", "serial": _damage_serial, "life": 0.5}, true)
					_falls.append(fall)
				for pi in range(_damage_popups.size() - 1, -1, -1):
					if String(_damage_popups[pi].get("target_id", "")) == victim:
						_damage_popups[pi]["lethal"] = true
						break
				if _stats.has(victim):
					var summary := _wave_totals(victim)
					summary.killers.append(summary.get("last_hit", ""))
					summary.erase("last_hit")
					if int(_stats[victim]["fallen_wave"]) < 0:
						_stats[victim]["fallen_wave"] = _wave + 1
						_fall_serial += 1
						_stats[victim]["fall_order"] = _fall_serial
				if victim.begins_with("e"):
					var dead_visual := String(_visuals.get(victim, ""))
					if not dead_visual.is_empty():
						_codex_defeated.append(dead_visual)
		elif kind == "revive":
			var revived: Dictionary = event.duplicate(true)
			revived["wave"] = _wave
			_revives.append(revived)
			_events.append(revived)
			# 一次救援同时关闭后续波次的救援参数；实际库存在 Provider 消耗。
			_supply_options = {}
		elif kind == "attack":
			# 出手了。记一个递增的号，界面据此整段播放攻击动作。
			_swing_count += 1
			var source := String(event.get("source_id", ""))
			_swings[source] = _swing_count
			_swing_ticks[source] = int(event.get("tick", -1))
		elif kind == "hit":
			# 命中：位置是受击点，界面据此闪一下并画一个小火花。
			_impact_serial += 1
			var hit := {"serial":_impact_serial,"incoming":event.get("incoming",Vector2.ZERO),
				"position": event.get("position", Vector2.ZERO),
				"target_id": String(event.get("target_id", "")),
				"source_id": String(event.get("source_id", "")),
				"kind": String(event.get("kind", "melee")),
				"aoe_radius": float(event.get("aoe_radius", 0.0)),
				"life": HIT_LIFE, "heavy": bool(event.get("heavy", false))}
			if event.has("release_index"):
				hit["release_index"] = event.release_index
				hit["source_visual"] = _visuals.get(hit.source_id, "")
			if event.has("projectile_id"):
				hit["projectile_id"] = event.projectile_id
			if event.has("weight"):
				hit["weight"] = event.weight
			if event.has("release_tick"):
				hit["release_tick"] = event.release_tick
			if hit.kind == "fireball":
				hit["recipients"] = event.get("recipients", [])
				hit["heavy_recipients"] = event.get("heavy_recipients", [])
				hit["duration"] = SPELL_HIT_LIFE
				hit.life = SPELL_HIT_LIFE
			_hits.append(hit)


func drain_revives() -> Array:
	var out := _revives.duplicate(true)
	_revives.clear()
	return out


func attack_serial() -> int:
	return _swing_count


func windup_ids() -> Array[String]:
	var ids: Array[String] = []
	for unit: Dictionary in _frame.get("units", []):
		if unit.get("phase") == "windup":
			ids.append(unit.id)
	return _sim.windup_ids() if _sim != null else ids


func snapshot() -> Dictionary:
	var waves := int(_stage_labels.get("waves", 0))
	var base := {"active": active(), "stage": _stage, "wave": _wave, "waves": waves,
		"elapsed": _elapsed, "finished": _finished, "result": _result,
		# 同归于尽打下来的关：结算要显示成"惨胜"，成就系统据此判定。
		"mutual": _mutual,
		"reward": _stage_labels.reward.duplicate() if _stage >= 0 else {},
		# 地图原样交出去：界面要照 deployment 画部署带、照 terrain 画墙与固定位。
		"map": _stage_map.duplicate(true),
		"stage_id": _stage_labels.id if _stage >= 0 else "",
		"stage_name": _stage_labels.name if _stage >= 0 else "",
		"region": region_of(maxi(0, _stage)), "stage_no": stage_of(maxi(0, _stage)),
		"duel": is_duel(_stage) if _stage >= 0 else false,
		# 结算与战斗界面共用首领名。
		"boss_title": boss_title(_stage) if _stage >= 0 else "",
		# 波次进度条要的是"本波打了多少"，不是整关的总时长，所以把两个口径都放出来。
		# 倒计时和进度条使用同一份单波时限。
		"wave_elapsed": _wave_elapsed, "wave_seconds": wave_limit(_stage),
		"wave_pause": _pause > 0.0,
		"wave_pause_remaining": maxf(0.0, _pause),
		"wave_pause_total": WAVE_PAUSE,
		"unit_stats": _stats.duplicate(true),
		# 命中反馈：带剩余寿命，界面按它做闪白与火花，不需要自己算时间。
		"hits": _hits.duplicate(true), "hit_life": HIT_LIFE,
		"damage_popups": _damage_popups.duplicate(true),
		# 出手流水号：界面比较自己见过的号，变大了就播一次攻击动作。
		"swings": _swings.duplicate(), "swing_ticks": _swing_ticks.duplicate()}
	if not _frame.is_empty():
		base.merge({"core_v2": true, "wave_seconds": float(V2Setup.STAGE_SECONDS), "wave_elapsed": _elapsed,
			"wave_active_time": _wave_elapsed, "wave_pause_total": 2.0, "wave_fade": _frame.fade,
			"falls": _falls.duplicate(true), "heals": _heals.duplicate(true), "reason": _frame.reason}, true)
	elif _sim == null:
		base["units"] = []
		base["projectiles"] = []
		return base
	var snap: Dictionary = _sim.snapshot() if _frame.is_empty() else _frame
	var units: Array = snap.get("units", []).duplicate(true)
	for unit in units:
		var id := String(unit.get("id", ""))
		# 战斗核心不认识美术，交给界面渲染时补一个 visual 字段。
		unit["visual"] = String(_visuals.get(id, ""))
		# 首领标记：界面据此放大贴图、把血条换成金色。
		unit["boss"] = _bosses.has(id)
		var meta: Dictionary = _unit_meta.get(id, {})
		# Simulation owns dynamic fields. The wave metadata adds display-only keys.
		if not _frame.is_empty():
			unit.merge(meta)
		else:
			for mk in meta:
				if not unit.has(mk) or (meta[mk] is String and not String(meta[mk]).is_empty()):
					unit[mk] = meta[mk]
	if _finished and _result == "defeat":
		base["defeat_reason"] = _defeat_reason(units)
	base["units"] = units
	base["projectiles"] = snap.get("projectiles", []).duplicate(true)
	for shot: Dictionary in base.projectiles:
		shot["source_visual"] = _visuals.get(shot.get("source_id", ""), "")
	return base


## 失败到底是"打不动"还是"扛不住"。
## 超时 = 输出不够（人还活着，血没打完）；全灭 = 生存不够。
## 两者在玩家眼里都是"过不了"，但该补哪一栏完全不同 ——
## 只说"提升等级"等于什么都没说。
func _defeat_reason(units: Array) -> String:
	if units.is_empty():
		return ""
	for unit in units:
		if String(unit.get("team", "")) == "red" and float(unit.get("hp", 0.0)) > 0.0:
			return "timeout"
	return "wipe"


## The authored wave is the sole source of enemy strength, independent of the active party.
## Keep historical arguments for the catalogue and saved-party preview callers.
static func encounter_stats(stage_index: int, _wave_index: int, enemy: Dictionary, _average_level := 1.0, _five_class := false) -> Dictionary:
	return wave_enemy_stats(stage_index, enemy, false)


static func wave_enemy_stats(stage_index: int, enemy: Dictionary, race: bool) -> Dictionary:
	var visual := enemy_visual(stage_index, String(enemy.class_id), bool(enemy.get("boss", false)))
	var combat: Dictionary = CharacterNames.records[visual].expedition_combat
	var result: Dictionary = Config.classes()[enemy_class_id(stage_index, enemy)].duplicate()
	# 竞速队伍固定为 55 级，沿用原始波次的生命和攻击。主线成长倍率仅用于远征。
	var scale := 1.0 if race else float(template_of(stage_index).scale)
	result.hp = float(enemy.hp) * scale
	result.damage = float(enemy.dmg) * scale
	result.armor = V2Setup.enemy_armor(stage_index, bool(enemy.get("boss", false))) if CoreSwitch.enabled() else int(enemy.armor)
	result.range = float(combat.reach)
	result.attack_interval = float(combat.interval)
	result.move_speed = float(combat.speed)
	result.ability = String(combat.ability)
	result.first = float(combat.first)
	result.cooldown = float(combat.cooldown)
	return result


func _definitions() -> Dictionary:
	return Config.classes()


static func _member(roster: Array, id: String) -> Dictionary:
	for member in roster:
		if String(member.get("id", "")) == id:
			return member
	return {}
