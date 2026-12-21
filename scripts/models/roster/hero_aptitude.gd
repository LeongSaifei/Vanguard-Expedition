extends RefCounted
## 个体资质数值上限、独立等概率抽取与严格校验。

const KEYS := ["hp", "atk", "def"]
const CAPS := [8, 11, 14, 17, 20]
const MAX_QUALITY := 4
const MIN_VALUE := 1


static func cap(quality: int) -> int:
	if quality < 0 or quality >= CAPS.size():
		return 0
	return CAPS[quality]


static func roll(quality: int, rng: RandomNumberGenerator) -> Dictionary:
	var upper := cap(quality)
	if upper < MIN_VALUE or rng == null:
		return {}
	return {
		"hp": rng.randi_range(MIN_VALUE, upper),
		"atk": rng.randi_range(MIN_VALUE, upper),
		"def": rng.randi_range(MIN_VALUE, upper),
	}


static func valid(quality: int, values: Dictionary) -> bool:
	var upper := cap(quality)
	if upper < MIN_VALUE or values.size() != KEYS.size():
		return false
	for key: String in KEYS:
		if not values.has(key) or not _whole(values[key], MIN_VALUE, upper):
			return false
	return true


static func _whole(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number == floor(number) and number >= low and number <= high
