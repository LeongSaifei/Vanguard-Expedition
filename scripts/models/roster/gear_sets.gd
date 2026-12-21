extends RefCounted
## Compute the two independent quality thresholds without changing equipment order.

const KINDS := ["hp", "atk", "armor", "normal", "skill", "received"]
static var book: Dictionary = JSON.parse_string(
	FileAccess.get_file_as_string("res://data/progression/gear_effects.json")
)


static func zero() -> Dictionary:
	var result := {}
	for kind in KINDS:
		result[kind] = 0
	return result


static func aggregate(items: Array) -> Dictionary:
	var result := zero()
	for kind in KINDS:
		var qualities := []
		for item in items:
			if item.get("series", "") == kind:
				qualities.append(int(item.q))
		if qualities.size() < 2:
			continue
		qualities.sort()
		var full: Array = book.effects[kind].set_bp
		result[kind] = roundi(float(full[qualities[-2]]) * 0.7)
		if qualities.size() == 3:
			result[kind] += roundi(float(full[qualities[0]]) * 0.3)
	return result
