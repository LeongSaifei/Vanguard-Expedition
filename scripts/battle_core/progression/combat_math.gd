extends RefCounted
## Resolve one progression hit without mutating the combat snapshot or rounding.

const ARMOR_CAP := 0.70
const REDUCTION_CAP_BP := 3000
const DEFAULT_K := 1.0


static func after_armor(base: float, armor: float, penetration: float = 0.0,
		k: float = DEFAULT_K) -> float:
	if base <= 0.0:
		return 0.0
	var effective := maxf(0.0, armor - maxf(0.0, penetration))
	var scale := k if k > 0.0 and is_finite(k) else DEFAULT_K
	return base * (1.0 - ARMOR_CAP * effective / (effective + scale * base))


static func _factor(stats: Dictionary, kind: String) -> float:
	if stats.is_empty():
		return 1.0
	return (1.0 + stats.affixes[kind] / 10000.0) * (1.0 + stats.sets[kind] / 10000.0)


## Amplified bases already include the caster bonus, but not the new recipient bonus.
static func amount(base: float, source: Dictionary, target: Dictionary,
		channel: String, effect: String, amplified: bool = false) -> float:
	if not effect in ["damage", "heal", "shield"]:
		return base
	if channel in ["shared", "environment", "lifesteal", "natural"]:
		return base
	var result := base
	if not amplified and (channel == "skill" or (channel == "normal" and effect != "shield")):
		result *= _factor(source, channel)
	if effect != "damage":
		result *= _factor(target, "received")
	return result


## Apply a transferred share directly to shields. Keep depleted layer indexes intact.
static func hit(base: float, armor: float, source: Dictionary, channel: String,
		options: Dictionary = {}) -> Dictionary:
	var armored := maxf(0.0, base)
	var damage := armored
	var shared := 0.0
	if channel != "shared":
		armored = after_armor(base, armor, options.get("penetration", 0.0), options.get("k", DEFAULT_K))
		damage = amount(armored, source, {}, channel, "damage", options.get("amplified", false))
		var reduction := clampi(options.get("reduction_bp", 0), 0, REDUCTION_CAP_BP)
		damage *= 1.0 - reduction / 10000.0
		shared = damage * (clampi(options.get("share_bp", 0), 0, 10000) / 10000.0)
	var remaining := damage - shared
	var absorbed := 0.0
	var shields: Array[float] = []
	for layer in options.get("shields", []):
		var capacity := maxf(0.0, float(layer))
		var used := minf(remaining, capacity)
		shields.append(capacity - used)
		remaining -= used
		absorbed += used
	return {
		"after_armor": armored, "damage": damage, "shared": shared,
		"absorbed": absorbed, "shields": shields, "hp_loss": remaining,
	}
