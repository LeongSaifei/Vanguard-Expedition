extends SceneTree
## He03 regression checks for removed medical tent and five-class whetstone oil.
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Actions = preload("res://scripts/models/actions/five_class_actions.gd")
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Race = preload("res://scripts/models/expedition/race.gd")
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
const LegacyCombat = preload("res://scripts/battle_core/point_circle/five_class_combat.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
	_check_buildings_and_festival()
	_check_save_validation()
	_check_oil_actions_and_model()
	_check_combat_no_tent_no_oil()
	_check_race_and_preserved_progression()
	print("HE03 RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _check_buildings_and_festival() -> void:
	var expected_buildings: Array[String] = ["fire", "tavern", "forge", "training"]
	check(Rules.book.buildings.size() == 4, "exactly four camp buildings remain")
	for key: String in expected_buildings:
		check(Rules.book.buildings.has(key), "building retained: " + key)
	check(not Rules.book.buildings.has("tent"), "tent removed from buildings catalog")
	check(not Rules.book.camp_progression.facility_fire.has("tent"), "tent removed from facility_fire")
	check(not Rules.book.camp_progression.has("tent_pct"), "tent_pct removed from camp_progression")
	check(not Rules.book.market.has("oil"), "oil removed from five_class market")

	var model := Model.new()
	var f: Dictionary = model.state.five_class
	check(not f.buildings.has("tent"), "fresh save buildings exclude tent")
	check(not Rules.profile(model.member_by_id("rogue"), f).has("tent"), "hero profile excludes tent")

	model.state.wood = 20000
	for key: String in expected_buildings:
		f.buildings[key] = Rules.building_max(key)
	model.state.camp = int(f.buildings.fire)
	check(Rules.all_built(f), "all_built is true when four remaining buildings are maxed")
	check(model.availability("five_decor", "festival").ok, "festival available with four maxed buildings")

	for missing: String in expected_buildings:
		var saved := int(f.buildings[missing])
		f.buildings[missing] = saved - 1
		model.state.camp = int(f.buildings.fire)
		check(not Rules.all_built(f), "all_built is false when %s is below max" % missing)
		check(not model.availability("five_decor", "festival").ok, "festival blocked when %s is below max" % missing)
		f.buildings[missing] = saved

	model.state.camp = int(f.buildings.fire)
	var before_wood := int(model.state.wood)
	var fest := model.execute("five_decor", "festival")
	check(fest.ok and int(model.state.wood) == before_wood - int(Rules.book.market.festival.wood), "festival executes and charges wood")


func _check_save_validation() -> void:
	var model := Model.new()
	var clean_save := model.export_state()
	check(not SaveStore.validate(clean_save).is_empty(), "new save without buildings.tent validates")

	var legacy_save := clean_save.duplicate(true)
	legacy_save.five_class.buildings.tent = 5
	check(not SaveStore.validate(legacy_save).is_empty(), "legacy save with valid buildings.tent=5 validates")

	var bad_tent := clean_save.duplicate(true)
	bad_tent.five_class.buildings.tent = 11
	check(SaveStore.validate(bad_tent).is_empty(), "save with out-of-range buildings.tent=11 is rejected")

	var bad_tent_type := clean_save.duplicate(true)
	bad_tent_type.five_class.buildings.tent = "bad"
	check(SaveStore.validate(bad_tent_type).is_empty(), "save with non-numeric buildings.tent is rejected")


func _check_oil_actions_and_model() -> void:
	check("five_oil" not in Actions.ACTIONS and "five_apply" not in Actions.ACTIONS, "five_oil and five_apply removed from ACTIONS")
	var model := Model.new()
	model.state.gold = 5000
	model.state.wood = 5000
	model.state.five_class.oil = 3
	model.state.five_class.uses = [2, 1]
	model.state.five_class.repeats = 5
	var before := model.export_state().duplicate(true)

	for pair: Array in [["five_oil", "gold"], ["five_oil", "wood"], ["five_apply", "0"], ["five_apply", "1"]]:
		var offer := model.availability(pair[0], pair[1])
		var exec := model.execute(pair[0], pair[1])
		check(not offer.ok and not exec.ok, "removed action rejected: %s %s" % [pair[0], pair[1]])
	check(model.export_state() == before, "rejected oil actions change no state or currency")

	var mods := model.combat_mods_for("rogue", 0)
	check(not mods.has("five_oil"), "combat_mods_for omits five_oil even with legacy uses")

	var receipt := model.consume_team_oil(0)
	check(not receipt.has("class_remaining") and int(model.state.five_class.uses[0]) == 2, "consume_team_oil does not deduct legacy five_class.uses")

	model.five_victory(0, 1, 0, false)
	var repeat_payout := model.five_victory(0, 1, 0, false)
	check(not repeat_payout.get("oil_drop", false) and int(model.state.five_class.oil) == 3 and int(model.state.five_class.repeats) == 5,
		"repeat victory never drops five_class oil or increments repeats")


func _check_combat_no_tent_no_oil() -> void:
	# V2 setup ignores legacy oil/tent fields
	var state := Rules.fresh()
	var member := Rules.member("rogue", 10)
	var profile := Rules.profile(member, state.five_class)
	profile["tent"] = 10
	member.five = profile
	var setup := Setup.build(0, ["rogue"], [member], 7, {"rogue": Vector2i.ZERO}, state.slots, {"rogue": {"five_oil": true}})
	check(setup.ok, "v2 setup builds with legacy mods")
	var pstats: Dictionary = setup.placements[0].stats
	check(not pstats.has("oil") and not pstats.has("tent_level"), "v2_setup strips oil and tent_level")

	# V2 sim with class_combat == null ignores legacy oil flag on basic attack
	var gear_only := setup.duplicate(true)
	gear_only.placements[0].stats.erase("kit_profile")
	gear_only.placements[0].stats["oil"] = true
	gear_only.placements[0].stats["tent_level"] = 10
	var sim := Sim.new()
	check(sim.start_wave(gear_only, 0).is_empty(), "v2 sim gear_only starts")
	var hero: Dictionary = sim._units_by_id.p0
	var foe: Dictionary = sim._units_by_id.e00
	foe.armor = 0.0
	# Keep actual damage above the probe threshold even for low-HP stage-one enemies.
	foe.max_hp = 1000.0
	foe.hp = foe.max_hp
	var dmg_no_oil := sim._damage_amount({"source_id": hero.id, "target_id": foe.id, "amount": 100.0, "kind": "melee"}, foe)
	check(is_equal_approx(dmg_no_oil, 100.0), "v2 sim ignores legacy oil flag on melee basic attack")

	# Legacy point_circle combat ignores oil bonus and 8s tent heal
	var lc := LegacyCombat.new()
	var a := {"id": "p0", "team": "red", "hp": 50.0, "max_hp": 100.0, "damage": 100.0, "armor": 0.0,
		"move_speed": 1.0, "interval_ticks": 60, "range": 1.0, "position": Vector2.ZERO, "fixed": false,
		"target_id": "", "effects": [], "dead": false, "phase": "idle", "next_release_tick": 0}
	var b := {"id": "e0", "team": "blue", "hp": 1000.0, "max_hp": 1000.0, "damage": 10.0, "armor": 0.0,
		"move_speed": 1.0, "interval_ticks": 60, "range": 1.0, "position": Vector2.RIGHT, "fixed": false,
		"target_id": "", "effects": [], "dead": false, "phase": "idle", "next_release_tick": 0}
	var lc_profile := profile.duplicate(true)
	lc_profile["oil"] = true
	lc_profile["tent"] = 10
	lc_profile["paths"] = [0, 0]
	lc_profile["weapon"] = -1
	lc_profile["armor"] = -1
	lc_profile["trinket"] = -1
	lc_profile["tech"] = 0
	lc_profile["ult"] = 0
	lc.bind_wave({"p0": a, "e0": b}, {"p0": lc_profile})
	var expected_basic := float(Rules.book.heroes[lc_profile.id].basic_pct)
	var dealt := lc.mitigate({"source_id": "p0", "target_id": "e0", "amount": 100.0, "kind": "melee"}, b)
	check(is_equal_approx(dealt, expected_basic), "legacy five_class_combat ignores oil bonus")
	lc.now = 8 * LegacyCombat.HZ - 1
	lc.before_skills()
	check(is_equal_approx(a.hp, 50.0), "legacy five_class_combat does not tent-heal at 8 seconds")


func _check_race_and_preserved_progression() -> void:
	var room := {"heroes": ["rogue", "knight", "mage", "ranger", "cleric"], "seed": 31, "stage": 17}
	var team := Race.formation(room, Race.default_plan(room))
	check(not team.is_empty(), "race formation builds without tent")
	for hero: Dictionary in team.roster:
		check(not hero.five.has("tent"), "race hero profile excludes tent")

	check(Rules.building_max("fire") == 30, "fire max level remains 30")
	check(Rules.book.camp_progression.forge_discount_pct.size() == 11, "forge_discount_pct retained")
	check(Rules.book.camp_progression.free_refreshes.size() == 11, "free_refreshes retained")
	check(Rules.book.camp_progression.direct_discount_pct.size() == 11, "direct_discount_pct retained")
	check(Rules.book.camp_progression.training_slots.size() == 11, "training_slots retained")
	check(Rules.book.camp_progression.training_pct.size() == 11, "training_pct retained")
	check(Rules.book.camp_progression.gather_bonus_pct.size() == 30, "gather_bonus_pct retained")
	check(Rules.book.camp_progression.wood_bonus_pct.size() == 30, "wood_bonus_pct retained")
