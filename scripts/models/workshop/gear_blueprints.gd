extends RefCounted
## Permanent, independent team licenses indexed by stable series and tier IDs.

static var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/progression/gear_blueprints.json"))


static func tier(q: int) -> String:
	if q < 0 or q > 4:
		return ""
	return "normal" if q < 3 else ("purple" if q == 3 else "gold")


static func key(series: String, grade: String) -> String:
	if series not in book.series or not book.cost.has(grade):
		return ""
	return series + "_" + grade


static func valid_state(equipment: Dictionary) -> bool:
	if not equipment.get("blueprints") is Dictionary or not equipment.get("free_used") is bool:
		return false
	var known: Dictionary = equipment.blueprints
	var normal := false
	var matched := 0
	for series: String in book.series:
		for grade: String in book.cost:
			var id := key(series, grade)
			if known.has(id):
				if not known[id] is bool or not known[id]:
					return false
				matched += 1
				normal = normal or grade == "normal"
	return matched == known.size() and normal == equipment.free_used


static func reserve(equipment: Dictionary) -> int:
	var required := 0
	for series: String in book.series:
		if not equipment.blueprints.has(key(series, "gold")):
			required += int(book.cost.gold.gold_mat)
	return required


static func price(grade: String) -> Dictionary:
	var result := {}
	for resource: String in book.cost[grade]:
		result[resource] = int(book.cost[grade][resource])
	return result
