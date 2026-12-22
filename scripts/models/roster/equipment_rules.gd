extends RefCounted
## Independent B1 equipment contract. Prices are provisional economy inputs.
const SLOTS := ["weapon", "armor", "trinket"]
const RAW := {"weapon":"iron", "armor":"hide", "trinket":"dust"}

const LEGACY := [0, 2, 3]
const MAX_RANK := 10
static var prices: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/progression/gear_prices.json"))
static var FACTOR: Dictionary = prices.factor
static var GOLD_MAX: Array = prices.gold_max
static var UNITS_MAX: Array = prices.units_max
static var BASE_GOLD: Array = prices.base_gold
static var BASE_UNITS: Array = prices.base_units


static func legacy_q(old: int) -> int:
	return int(LEGACY[old]) if old >= 0 and old < LEGACY.size() else -1


static func gift_q(stage: int) -> int:
	return int({5:0, 15:0, 25:2, 35:2, 45:3}.get(stage, -1))


static func valid(slot: String, q: int, rank: int) -> bool:
	return slot in SLOTS and q >= 0 and q < GOLD_MAX.size() and rank >= 0 and rank <= MAX_RANK


static func _scale(value: int, rank: int) -> int:
	var n := rank * rank * rank * rank + 20 * rank
	return ceili(float(value * n) / 10200.0)


## Input items must already have passed the save schema. Empty dictionary means no quote.
static func cumulative(slot: String, q: int, rank: int) -> Dictionary:
	if not valid(slot, q, rank):
		return {}
	return {"gold": _scale(int(GOLD_MAX[q]), rank), "material": _scale(int(UNITS_MAX[q]), rank) * int(FACTOR[slot])}


static func _base(slot: String, q: int) -> Dictionary:
	var raw := int(BASE_UNITS[q]) * int(FACTOR[slot])
	if q < 2: raw = ceili(raw * 0.5)
	return {"gold": int(BASE_GOLD[q]), "material": raw,
		"purple": int(prices.base_purple) if q == 3 else 0, "gold_mat": int(prices.base_gold_mat) if q == 4 else 0}


static func craft_cost(slot: String, q: int) -> Dictionary:
	if not valid(slot, q, 0) or q == 4:
		return {}
	return _base(slot, q)


static func enhance_cost(slot: String, q: int, rank: int) -> Dictionary:
	if not valid(slot, q, rank) or rank == MAX_RANK:
		return {}
	var before := cumulative(slot, q, rank)
	var after := cumulative(slot, q, rank + 1)
	return {"gold": int(after.gold) - int(before.gold), "material": int(after.material) - int(before.material),
		"purple": 0, "gold_mat": 0}


static func standard_cost(slot: String, q: int, rank: int) -> Dictionary:
	if not valid(slot, q, rank):
		return {}
	var amounts := _base(slot, q)
	var invested := cumulative(slot, q, rank)
	for key: String in amounts:
		amounts[key] = int(amounts[key]) + int(invested.get(key, 0))
	return amounts


static func refund(slot: String, q: int, rank: int) -> Dictionary:
	var amounts := standard_cost(slot, q, rank)
	for key: String in amounts:
		var total := int(amounts[key])
		amounts[key] = ceili(9.0 * total / 10.0)
	return amounts


## Nominal contribution for comparison. Combat multipliers use fractions, ti uses percentage points.
static func stats(slot: String, q: int, rank: int) -> Dictionary:
	if not valid(slot, q, rank):
		return {}
	var main := (4.0 + 2.0 * q + 0.8 * rank) / 100.0
	return {"attack_pct": main if slot == "weapon" else 0.0,
		"hp_pct": main if slot == "armor" else 0.0,
		"armor_add": 2 + 2 * q + floori(rank / 2.0) if slot == "armor" else 0,
		"ti": 5.0 + 1.5 * q + 0.5 * rank if slot == "trinket" else 0.0}
