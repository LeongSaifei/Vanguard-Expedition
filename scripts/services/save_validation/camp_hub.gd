extends RefCounted
## Caravan purchases and seasonal camp rituals.
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const Format = preload("res://scripts/services/save_format.gd")


static func register(registry: Dictionary) -> void:
	registry[&"camp_hub"] = {"validate": validate_slice, "after": []}


static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	# 本阵跨系统中枢（v13）：集市限购与岁时庭院礼仪每日防刷记录，旧档缺省初始化为空块。
	if source.has("camp_hub"):
		var hub_data := _camp_hub_block(source.get("camp_hub", null))
		if hub_data.is_empty():
			return false
		if source.camp_hub.has("guide_tasks"):
			if not preload("res://scripts/contracts/guide/beginner_guide.gd").valid_tasks(source.camp_hub.guide_tasks):
				return false
			hub_data.guide_tasks = source.camp_hub.guide_tasks.duplicate(true)
		result["camp_hub"] = hub_data
	else:
		result["camp_hub"] = CampHub.default_state()
	return true


static func _camp_hub_block(source: Variant) -> Dictionary:
	if not source is Dictionary:
		return {}
	if not Format.whole(source.get("caravan_day", 0), 0, 10000000):
		return {}
	if not Format.whole(source.get("ritual_day", 0), 0, 10000000):
		return {}
	var bought_raw: Variant = source.get("caravan_bought", [])
	if not bought_raw is Array or (bought_raw as Array).size() > CampHub.CARAVAN_SLOTS.size():
		return {}
	var bought: Array = []
	for item in bought_raw:
		if not item is String or not CampHub.CARAVAN_SLOTS.has(String(item)) or bought.has(String(item)):
			return {}
		bought.append(String(item))
	var rid_raw: Variant = source.get("ritual_id", "")
	if not rid_raw is String:
		return {}
	var rid := String(rid_raw)
	if not rid.is_empty() and not CampHub.RITUAL_DEFS.has(rid):
		return {}
	var dec_raw: Variant = source.get("decree", CampHub.DEFAULT_DECREE)
	if not dec_raw is String or not CampHub.is_valid_decree(String(dec_raw)):
		return {}
	if not Format.whole(source.get("feast_seq", 0), 0, 1000000000):
		return {}
	var raw_feast: Variant = source.get("last_feast", {})
	if not raw_feast is Dictionary:
		return {}
	var feast := {}
	if not (raw_feast as Dictionary).is_empty():
		var day: Variant = raw_feast.get("day", 0)
		var occasion_id: Variant = raw_feast.get("occasion_id", "")
		var occasion_name: Variant = raw_feast.get("occasion_name", "")
		var team: Variant = raw_feast.get("team", -1)
		var participants: Variant = raw_feast.get("participants", [])
		if not Format.whole(day, 1, 10000000) or not occasion_id is String or not CampHub.RITUAL_DEFS.has(String(occasion_id)):
			return {}
		if not occasion_name is String or not Format.whole(team, 0, 1) or not participants is Array or (participants as Array).size() > 4:
			return {}
		var people: Array = []
		for raw in participants:
			if not raw is Dictionary:
				return {}
			var person := {}
			for key in ["id", "name", "title", "line"]:
				var value: Variant = raw.get(key, "")
				if not value is String:
					return {}
				person[key] = String(value)
			people.append(person)
		feast = {"day": int(day), "occasion_id": occasion_id, "occasion_name": occasion_name,
			"team": int(team), "participants": people}
	for flag_key in ["guide_workshop_done", "guide_dismissed", "guide_reward_claimed", "guide_skills_seen", "guide_social_visited"]:
		var flag_val: Variant = source.get(flag_key, false)
		if not flag_val is bool:
			return {}
	return {
		"caravan_day": int(source.get("caravan_day", 0)),
		"caravan_bought": bought,
		"ritual_day": int(source.get("ritual_day", 0)),
		"ritual_id": rid,
		"decree": String(dec_raw),
		"feast_seq": int(source.get("feast_seq", 0)),
		"last_feast": feast,
		"guide_workshop_done": bool(source.get("guide_workshop_done", false)),
		"guide_dismissed": bool(source.get("guide_dismissed", false)),
		"guide_reward_claimed": bool(source.get("guide_reward_claimed", false)),
		"guide_skills_seen": bool(source.get("guide_skills_seen", false)),
		"guide_social_visited": bool(source.get("guide_social_visited", false)),
	}
