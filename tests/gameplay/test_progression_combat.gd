extends SceneTree
## Regression samples for per-hit armor, attribution and transferred damage.

const Combat = preload("res://scripts/battle_core/progression/combat_math.gd")
const Gear = preload("res://scripts/models/roster/gear_attributes.gd")
var checks := 0
var failures := 0


func _expect(actual: float, expected: float, label: String) -> void:
	checks += 1
	if not is_equal_approx(actual, expected):
		failures += 1
		printerr("%s expected %s, got %s" % [label, expected, actual])


func _initialize() -> void:
	_expect(Combat.after_armor(300, 100), 247.5, "single")
	_expect(3 * Combat.after_armor(100, 100), 195, "triple")
	_expect(10 * Combat.after_armor(30, 100), 1800.0 / 13.0, "ten ticks")
	_expect(Combat.after_armor(0, 0), 0, "zero")
	_expect(Combat.after_armor(-5, 100), 0, "negative")
	_expect(Combat.after_armor(100, 0), 100, "unarmored")
	_expect(Combat.after_armor(100, 50, 60), 100, "overpenetration")
	_expect(Combat.after_armor(100, 250, 50, 2), 65, "positive k")
	_expect(Combat.after_armor(100, 100, 0, 0), 65, "invalid k fallback")
	var stats := Gear.aggregate([])
	stats.affixes.skill = 1000
	stats.affixes.received = 2000
	stats.affixes.normal = 500
	_expect(Gear.amount(100, stats, stats, "skill", "heal"), 132, "self heal")
	_expect(Combat.amount(100, stats, stats, "skill", "shield"), 132, "shield")
	_expect(Combat.amount(100, stats, stats, "normal", "heal"), 126, "ordinary heal")
	_expect(Combat.amount(100, stats, stats, "normal", "damage"), 105, "normal")
	_expect(Combat.amount(100, stats, stats, "skill", "damage", true), 100, "derived")
	_expect(Combat.amount(100, stats, stats, "skill", "heal", true), 120, "new target")
	_expect(Combat.amount(100, stats, stats, "skill", "energy"), 100, "energy")
	for channel in ["environment", "natural", "lifesteal"]:
		_expect(Combat.amount(100, stats, stats, channel, "heal"), 100, channel)
	var options := {"reduction_bp": 4500, "share_bp": 2000, "shields": [5, 10, 50]}
	var hit := Combat.hit(100, 100, stats, "skill", options)
	_expect(hit.after_armor, 65, "before bonuses")
	_expect(hit.damage, 50.05, "reduction cap")
	_expect(hit.shared, 10.01, "share before shields")
	_expect(hit.absorbed, 40.04, "absorption")
	_expect(hit.shields[2], 24.96, "third layer")
	_expect(options.shields[2], 50, "immutable")
	_expect(hit.hp_loss, 0, "protected")
	options.shields = [2]
	var transfer := Combat.hit(hit.shared, 100, stats, "shared", options)
	_expect(transfer.shared, 0, "no recursion")
	_expect(transfer.hp_loss, 8.01, "no double reduction")
	stats.sets.skill = 1000
	_expect(Combat.amount(100, stats, {}, "skill", "damage"), 121, "multiplicative set")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
