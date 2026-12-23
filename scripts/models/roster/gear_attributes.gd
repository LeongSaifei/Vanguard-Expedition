extends RefCounted
## Project validated equipped copies. Campaign and race loadouts share this projection.

const Sets = preload("res://scripts/models/roster/gear_sets.gd")
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")
const STATS := {"weapon": "atk", "armor": "hp", "trinket": "armor"}
static var book: Dictionary = JSON.parse_string(
	FileAccess.get_file_as_string("res://data/progression/gear_attributes.json")
)


static func flat(item: Dictionary, job: String = "") -> Dictionary:
	var result := {"atk": 0, "hp": 0, "armor": 0}
	if item.is_empty():
		return result
	var slot := str(item.get("slot", ""))
	var q := int(item.get("q", -1))
	var rank := int(item.get("enhance", -1))
	if not slot in STATS or q < 0 or q > 4 or rank < 0 or rank > 10:
		return {}
	var key := slot
	if slot == "weapon":
		key = str(item.get("job", ""))
		if key in STATS or (not job.is_empty() and job != key):
			return {}
	if not book.has(key):
		return {}
	result[STATS[slot]] = int(book[key].base[q]) + rank * int(book[key].growth[q])
	return result


static func aggregate(items: Array, job: String = "") -> Dictionary:
	var total := flat({})
	var used := {}
	for item in items:
		if item.is_empty():
			continue
		var values := flat(item, job)
		if values.is_empty() or used.has(item.slot):
			return {}
		if not Affixes.valid(int(item.q), item.get("affix", {})):
			return {}
		if item.has("series") and not item.series in Sets.KINDS:
			return {}
		used[item.slot] = true
		for stat in total:
			total[stat] += values[stat]
	return {"flat": total, "affixes": Affixes.aggregate(items), "sets": Sets.aggregate(items)}


static func amount(base: float, source: Dictionary, target: Dictionary,
		channel: String, effect: String) -> float:
	return preload("res://scripts/battle_core/progression/combat_math.gd").amount(base, source, target, channel, effect)
