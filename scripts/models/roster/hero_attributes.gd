extends RefCounted
## 统一计算角色属性与战斗面板的纯静态公式模块。

const PCT_PER_POINT := 0.005


static func value(base: float, base_pct: float, base_flat: float, extra_pct: float, extra_flat: float) -> float:
	return (base * (1.0 + base_pct) + base_flat) * (1.0 + extra_pct) + extra_flat


static func panel(base_hp: float, base_atk: float, base_def: float, hp_pct: float, attack_pct: float, armor_add: int, aptitude: Dictionary) -> Dictionary:
	return {
		"hp": _nearest(value(base_hp, _aptitude_pct(aptitude, "hp"), 0.0, hp_pct, 0.0)),
		"atk": _nearest(value(base_atk, _aptitude_pct(aptitude, "atk"), 0.0, attack_pct, 0.0)),
		"def": _nearest(value(base_def, _aptitude_pct(aptitude, "def"), 0.0, 0.0, float(armor_add))),
	}


# Allow a few double-precision ulps at exact half points, e.g. 100 * 1.005.
static func _nearest(amount: float) -> int:
	const FOUR_ULPS := 4.0 * 2.220446049250313e-16
	return roundi(amount + absf(amount) * FOUR_ULPS)


static func series_panel(bases: Array, legacy: Array, armor_add: int, aptitude: Dictionary, effects: Dictionary) -> Dictionary:
	var result := {}
	for i in 3:
		var stat: String = ["hp", "atk", "armor"][i]
		var key := "def" if i == 2 else stat
		var extra := float(legacy[i]) + float(effects.affixes[stat]) / 10000.0
		var raw := value(bases[i], _aptitude_pct(aptitude, key), effects.flat[stat], extra, armor_add if i == 2 else 0)
		result[key] = _nearest(raw * (1.0 + float(effects.sets[stat]) / 10000.0))
	return result


static func _aptitude_pct(aptitude: Dictionary, key: String) -> float:
	if aptitude.is_empty():
		return 0.0
	return float(int(aptitude.get(key, 0))) * PCT_PER_POINT
