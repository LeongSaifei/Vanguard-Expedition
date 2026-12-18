extends RefCounted
## Remembered deployment cells for each map.
const Data = preload("res://scripts/models/game_data.gd")
const Format = preload("res://scripts/services/save_format.gd")


static func register(registry: Dictionary) -> void:
	registry[&"formations"] = {"validate": validate_slice, "after": [&"roster"]}


static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	# 战前排兵布阵记忆（v12）：按地形 map_id 记录成员格点，旧档缺省视为空字典；存在时按白名单校验形状。
	if source.has("formations"):
		var formations_data: Variant = _formations_block(source.get("formations", null),source.has("five_class"), result.slots)
		if formations_data == null:
			return false
		result["formations"] = formations_data
	else:
		result["formations"] = {}
	return true


## An empty formation dictionary is valid. Null marks a corrupt slice.
static func _formations_block(source: Variant, custom: bool, slots: Dictionary) -> Variant:
	if not source is Dictionary:
		return null
	var raw: Dictionary = source
	if raw.size() > Data.MAX_FORMATIONS:
		return null
	var cleaned := {}
	for map_key in raw:
		if not map_key is String or String(map_key).strip_edges().is_empty():
			return null
		var entry: Variant = raw[map_key]
		if not entry is Dictionary or (entry as Dictionary).size() > (preload("res://scripts/models/roster/five_class_rules.gd").MEMBER_LIMIT if custom else Data.ROSTER_LIMIT):
			return null
		var cells := {}
		for hero_key in entry:
			if not hero_key is String or (not Data.SLOTS.has(String(hero_key)) and not (custom and slots.has(hero_key))):
				return null
			var pair: Variant = entry[hero_key]
			if not pair is Array or (pair as Array).size() != 2:
				return null
			if not Format.whole(pair[0], 0, 31) or not Format.whole(pair[1], 0, 31):
				return null
			cells[String(hero_key)] = [int(pair[0]), int(pair[1])]
		if not cells.is_empty():
			cleaned[String(map_key)] = cells
	return cleaned
