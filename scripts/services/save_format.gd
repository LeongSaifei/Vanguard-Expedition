extends RefCounted
## Current save version and numeric shape checks for decoded JSON.
const CURRENT_VERSION := 19
const CAMP_PRODUCTION_DEFAULT := {"camp": 0.0, "material_cycles": 0, "gold_bonus": 0.0, "wood_bonus": 0.0, "material_bonus": 0.0}


static func whole(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and float(value) == floor(float(value)) and value >= low and value <= high
