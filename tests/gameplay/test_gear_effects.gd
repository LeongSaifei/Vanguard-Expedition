extends SceneTree
## Equipment projection and deterministic affix plans.

const Gear = preload("res://scripts/models/roster/gear_attributes.gd")
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")
const Sets = preload("res://scripts/models/roster/gear_sets.gd")
const RaceRules = preload("res://scripts/models/roster/equipment_rules.gd")


var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_templates()
	_options()
	_selection()
	_bonuses()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _templates() -> void:
	check(Gear.flat({}) == {"atk": 0, "hp": 0, "armor": 0}, "empty slot")
	for key in ["rogue", "knight", "mage", "cleric", "ranger", "armor", "trinket"]:
		var slot: String = key if key in ["armor", "trinket"] else "weapon"
		var stat: String = {"armor": "hp", "trinket": "armor", "weapon": "atk"}[slot]
		for q in range(5):
			var previous := 0
			for rank in range(11):
				var item := {"slot": slot, "job": key, "q": q, "enhance": rank, "style": 1}
				var parts := Gear.flat(item, key)
				var expected := Gear.flat({})
				expected[stat] = parts[stat]
				check(parts == expected and parts[stat] > previous, str(item))
				previous = parts[stat]
				if slot == "weapon":
					check(Gear.flat(item, "other").is_empty(), "weapon job mismatch")
	check(is_equal_approx(RaceRules.stats("weapon", 0, 0).attack_pct, 0.04), "race weapon")


func _options() -> void:
	check(Affixes.roll_options(1).is_empty(), "green cannot enchant")
	for q in range(2, 5):
		check(Affixes.roll_options(q).size() == 60, "shared pool")
	for kind in Sets.KINDS:
		var previous := []
		for q in range(2, 5):
			var options := Affixes.roll_options(q, kind)
			check(options.size() == 10, "ten equal slots per kind")
			if not previous.is_empty():
				check(options[0] in previous, "adjacent overlap")
			var last := 0
			for option in options:
				check(Affixes.valid(q, option) and option.bp > last, "distinct legal values")
				last = option.bp
			previous = options
		check(previous[0].bp > Affixes.roll_options(2, kind)[-1].bp, "gold above blue")


func _selection() -> void:
	var item := {"q": 4, "affix": {}, "locked": true}
	check(Affixes.plan(item, true, 0).is_empty(), "refine requires type")
	var initial := Affixes.plan(item, false, 0)
	var equipped := Affixes.choose(item, initial, true)
	check(item.affix.is_empty() and equipped.locked, "choose returns independent copy")
	var plan := Affixes.plan(equipped, true, 9)
	var restored: Dictionary = JSON.parse_string(JSON.stringify(plan))
	for field in ["old", "new"]:
		restored[field].bp = int(restored[field].bp)
	check(Affixes.choose(equipped, restored, false) == equipped, "keep old after reload")
	var changed := Affixes.choose(equipped, restored, true)
	check(changed.affix.kind == equipped.affix.kind and changed != equipped, "refine")
	check(Affixes.choose(changed, restored, true).is_empty(), "reject stale old")
	var reroll := Affixes.plan(changed, false, 59)
	check(reroll.new.kind != changed.affix.kind, "normal rerolls type")
	reroll.refine = true
	check(Affixes.choose(changed, reroll, true).is_empty(), "reject forged refinement")
	check(Affixes.plan(changed, true, 10).is_empty(), "reject overflow")
	check(not Affixes.valid(4, {"kind": "atk", "bp": 411}), "reject off-grid bp")


func _bonuses() -> void:
	for low in range(3):
		var items := []
		for i in range(3):
			var q := 2 if i == low else 4
			items.append({"slot": ["weapon", "armor", "trinket"][i], "q": q, "enhance": 0,
				"job": "mage", "series": "atk", "affix": Affixes.roll_options(q, "atk")[0]})
		var stats := Gear.aggregate(items, "mage")
		check(stats.sets.atk == 440 and stats.affixes.atk == 1110, "mixed set + stacking")
		items[low].series = "hp"
		check(Sets.aggregate(items).atk == 350 and Sets.aggregate(items).hp == 0, "split")
	var source := Gear.aggregate([])
	var target := Gear.aggregate([])
	source.affixes.normal = 500
	source.affixes.skill = 1000
	target.affixes.received = 2000
	check(is_equal_approx(Gear.amount(100, source, target, "normal", "heal"), 126), "heal")
	check(is_equal_approx(Gear.amount(100, source, target, "skill", "shield"), 132), "shield")
	check(is_equal_approx(Gear.amount(100, source, target, "skill", "damage"), 110), "hit")
	check(Gear.amount(100, source, target, "skill", "energy") == 100, "energy unchanged")
