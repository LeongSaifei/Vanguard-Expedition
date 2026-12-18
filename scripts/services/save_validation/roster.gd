extends RefCounted
## Roster identity, talents and team membership.
const Data = preload("res://scripts/models/game_data.gd")
const Classes = preload("res://scripts/models/roster/five_class_rules.gd")
const Format = preload("res://scripts/services/save_format.gd")


static func register(registry: Dictionary) -> void:
	registry[&"roster"] = {"validate": validate_slice, "after": []}


static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	var custom := source.get("five_class") is Dictionary
	var expanded: bool = custom and Format.whole(source.five_class.get("version"),2,Classes.VERSION)
	var individual: bool = expanded and int(source.five_class.version) >= 9
	var allowed: Array = Data.SLOTS.duplicate()
	if expanded:
		for id in Classes.book.heroes:
			if id not in allowed: allowed.append(id)
	if not source.get("roster") is Array or source.roster.is_empty() or source.roster.size() > (Classes.MEMBER_LIMIT if individual else (25 if expanded else Data.ROSTER_LIMIT)):
		return false
	if individual:
		var ceiling: Variant = source.five_class.get("member_serial")
		if not Format.whole(ceiling, 0, Classes.MAX_MEMBER_SERIAL): return false
		var seen := {}
		for row in source.roster:
			if not row is Dictionary or not row.get("id") is String: return false
			if Classes.book.heroes.has(row.id): continue
			var serial := Classes.member_serial(row.id)
			if serial == 0 or serial > ceiling or seen.has(serial): return false
			seen[serial] = true
			allowed.append(row.id)
	# 身份映射（槽位 → 职业 + 名字）先落位：成员里的 spec 校验要靠它才知道这人是哪一行。
	var slots := _slots_block(source.get("slots", null),allowed)
	if slots.is_empty():
		return false
	result.slots = slots
	if not Format.whole(source.get("seed", 0), 0, 2147483647):
		return false
	result.seed = int(source.get("seed", 0))
	if not Format.whole(source.get("lobby_rolled", 0), 0, 1000000000):
		return false
	result.lobby_rolled = int(source.get("lobby_rolled", 0))
	var ids: Array = []
	result.roster = []
	for member in source.roster:
		if not member is Dictionary or not member.get("id") is String:
			return false
		# id 现在是**槽位号**，不是职业；职业在 archetype 上，且必须是存在的模板。
		if not allowed.has(member.id) or ids.has(member.id):
			return false
		var archetype := String(member.get("archetype", member.id))
		if individual and Classes.member_serial(member.id) > 0:
			var slot: Dictionary = slots[member.id]
			if slot.archetype != archetype or not slot.has("visual") or slot.visual != slots[Classes.template_id(member.id)].get("visual"): return false
		if Data.hero(archetype).is_empty():
			return false
		if not Format.whole(member.get("level"), 1, Classes.book.xp.size() + 1 if expanded else Data.MAX_LEVEL) or not Format.whole(member.get("gear"), 0, Data.MAX_GEAR):
			return false
		if not member.get("broken", false) is bool or not member.get("awakened", false) is bool:
			return false
		var spec := String(member.get("spec", ""))
		if not spec.is_empty() and Data.spec_of(archetype, spec).is_empty():
			return false
		ids.append(member.id)
		var member_row := {"id": member.id, "archetype": archetype,
			"level": int(member.level), "gear": int(member.gear),
			"broken": bool(member.get("broken", false)), "awakened": bool(member.get("awakened", false)),
			"spec": spec}
		# 天赋是 v3 加的：旧存档没有就留空，读进模型后由 talent_of() 按 hero_id 补一份，
		# 这样"老档也能带天赋"而不用在迁移里发明数值。
		var talent := _talent_block(member.get("talent", null))
		if not talent.is_empty():
			member_row["talent"] = talent
		result.roster.append(member_row)
	# 两支队伍：一队沿用 `party`（必须非空），二队 `party_b` 可以为空。
	# **人员不许跨队重复** —— 这是"同一成员不能同时在两队"的存档执法点，
	# 模型里的 can_join() 是第二道；两道都挡，是因为改存档比点按钮容易得多。
	var claimed := {}
	for team in Data.EXPEDITION_TEAMS:
		var key := String(Data.PARTY_KEYS[team])
		var raw_team: Variant = source.get(key, [] if team > 0 else null)
		if not raw_team is Array or raw_team.size() > Data.PARTY_LIMIT:
			return false
		if team == 0 and raw_team.is_empty():
			return false
		var team_ids: Array = []
		for id in raw_team:
			if not id is String or not ids.has(id) or claimed.has(id):
				return false
			claimed[id] = true
			team_ids.append(id)
		result[key] = team_ids
	result.talent_free_at = 0
	# 天赋每日免费的计时（v4）：旧档没有就按"没享受过免费"处理。
	if source.has("talent_free_at"):
		if not Format.whole(source.get("talent_free_at"), 0, 4102444800):
			return false
		result.talent_free_at = int(source.talent_free_at)
	# 待招募角色的天赋表：只认已知英雄，倍率必须在合法区间内。
	# 形状不对就整份丢掉重roll（天赋是体验向的，不值得让存档因此报废）。
	var talents: Dictionary = {}
	if source.get("talents") is Dictionary:
		for slot_id in allowed:
			var key := String(slot_id)
			var entry: Variant = source.talents.get(key, null)
			if not entry is Dictionary:
				continue
			var block := _talent_block(entry)
			if block.is_empty():
				continue
			block["attempt"] = maxi(0, int(entry.get("attempt", 0)))
			talents[key] = block
	result.talents = talents
	if not custom: Data.restore_character_jobs(result)
	return true


## 身份映射的形状检查：六个槽位都必须在、职业必须是存在的模板、名字非空。
## 任何一处不对就返回空字典 —— 调用方据此判"整份存档坏了"。
## 这里不做"缺的就补恒等映射"的兜底：补出来的名字和职业是假的，
## 玩家会看到"莱恩变成了圣骑士"这种没发生过的事，不如老实报损坏走备份。
static func _slots_block(source: Variant, allowed: Array) -> Dictionary:
	if not source is Dictionary:
		return {}
	var block := {}
	for slot_id in allowed:
		var key := String(slot_id)
		var entry: Variant = source.get(key, null)
		if not entry is Dictionary:
			return {}
		var archetype := String(entry.get("archetype", ""))
		var hero_name := String(entry.get("name", ""))
		if Data.hero(archetype).is_empty() or hero_name.strip_edges().is_empty():
			return {}
		var row := {"archetype": archetype, "name": hero_name}
		# 立绘是 v7 才进档的：老档没有这一项是**合法**的（读档时 normalize_slots
		# 按职业补一张），但写下来的就必须原样还回去 —— 否则每读一次档，
		# 玩家队伍的脸都会重新分一次，同职业的两个槽位还会换位。
		var visual: Variant = entry.get("visual", null)
		if visual is String and not String(visual).strip_edges().is_empty():
			row["visual"] = String(visual)
		block[key] = row
	return block


## 天赋三项必须是 [0.5, 2.0] 内的有限数；任何一项缺失或不合法就整块作废。
static func _talent_block(source: Variant) -> Dictionary:
	if not source is Dictionary:
		return {}
	var block := {}
	for key in Data.TALENT_KEYS:
		var value: Variant = source.get(key, null)
		if not (value is int or value is float):
			return {}
		if not is_finite(float(value)) or float(value) < 0.5 or float(value) > 2.0:
			return {}
		block[key] = float(value)
	return block


## 迁移链：v1 → v2 → v3 → v4，每一段只做自己那一步，串起来交给 validate。
## 迁移的目标是"让老档能读"，不是"帮老档补齐所有新玩法内容"：
## 进度、天赋这些缺了都有合理的零值，不该由迁移去发明数值。
