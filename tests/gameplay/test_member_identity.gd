extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Save = preload("res://scripts/services/save_store.gd")
const Race = preload("res://scripts/models/expedition/race.gd")
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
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
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var legacy := model.export_state()
	legacy.five_class.version = 8
	legacy.five_class.erase("member_serial")
	legacy.five_class.clock.day = 137
	legacy.five_class.members.rogue.copies = 3
	var converted := Save.validate(legacy)
	check(not converted.is_empty(), "v8 input")
	if not converted.is_empty():
		check(converted.five_class.version == 9 and converted.five_class.member_serial == 0, "local schema migration")
		check(converted.five_class.clock.day == 137 and converted.roster.size() == 2 and converted.party == legacy.party, "preserve clock, never multiply copies")
	var before := model.export_state()
	var preview := Rules.next_member_id(s, "cleric")
	check(not preview.is_empty() and before == model.export_state(), "pure preview")
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "cleric")
	check(a == preview and a != b and Rules.template_id(b) == "cleric", "unique and stable")
	check(Rules.add_individual(s, a).is_empty() and not model.availability("five_buy", a).ok, "individual is not an offer")
	for bad in ["u0_rogue","u01_rogue","u+1_rogue","u1_fake","u3_u1_rogue","u2000000001_rogue"]:
		check(Rules.template_id(bad).is_empty(), "invalid key " + bad)
	f.members[a].enhance.weapon = 1
	s.slots[a].name = "A"
	check(f.members[b].enhance.weapon == 0 and s.slots[b].name != "A", "independent nested records")
	s.party = ["cleric", a]
	s.party_b = [b]
	s.formations = {"test":{a:[2,3],b:[3,4]}}
	model.sync_profiles()
	var unit := model.member_by_id(a)
	check(unit.five.member_id == a and unit.five.id == "cleric" and unit.five.template_id == "cleric" and unit.five.variant == 0 and Setup._stats(unit, "cleric", {}).has("heal_base"), "priest resolves template")
	var setup := Setup.build(0, s.party, s.roster, 7, {"cleric": Vector2i.ZERO, a: Vector2i(0,1)}, s.slots, {})
	check(setup.ok and setup.placements[1].hero_id == a and setup.placements[1].stats.kit_profile.id == "cleric", "duplicate templates can deploy in PvE")
	check(not Setup.build(0, [a,a], s.roster, 7, {a:Vector2i.ZERO,b:Vector2i(0,1)}, s.slots, {}).ok, "reject duplicate PvE member")
	var gear := {"weapon":range(5), "armor":range(5), "trinket":range(5)}
	check(Race.make_team([a,"rogue","knight","ranger","mage"],gear).is_empty(), "race accepts only template keys")
	var raw := model.export_state()
	var snap := model.snapshot()
	check(snap.members.has(a) and snap.members.has(b) and snap.catalog.size() == 25 and snap.roster_limit == 200, "separate catalog and individuals")
	snap.members[a].member.level = 7
	check(raw == model.export_state(), "snapshot does not mutate")
	var saved := Save.validate(JSON.parse_string(JSON.stringify(raw)))
	check(not saved.is_empty(), "round trip")
	if not saved.is_empty():
		var restored := Model.new()
		restored.restore_state(saved)
		check(restored.state.formations.test.has(b) and restored.state.party == ["cleric",a] and restored.state.party_b == [b], "formation and deployment")
		check(Rules.member_serial(Rules.add_individual(restored.state, "cleric")) == 3, "allocator resumes")
	for field in ["party_b","serial","slots","shop","formation","member"]:
		var dirty := raw.duplicate(true)
		match field:
			"party_b": dirty.party_b = [a]
			"serial": dirty.five_class.member_serial = 1
			"slots": dirty.slots.erase(a)
			"shop": dirty.five_class.shop = [a]
			"formation": dirty.formations.test["u7_rogue"] = [0,0]
			"member": dirty.five_class.members.erase(b)
		check(Save.validate(dirty).is_empty(), "reject " + field)
	var reused := raw.duplicate(true)
	var collision := "u1_rogue"
	reused.roster.append(Rules.member(collision, 1))
	reused.slots[collision] = s.slots.rogue.duplicate(true)
	reused.five_class.members[collision] = Rules.development(1)
	check(Save.validate(reused).is_empty(), "reject serial reused across origins")
	var exhausted := raw.duplicate(true)
	exhausted.five_class.member_serial = Rules.MAX_MEMBER_SERIAL
	check(Rules.add_individual(exhausted,"rogue").is_empty(), "never wrap serial")
	while s.roster.size() < 200:
		if Rules.add_individual(s,"rogue").is_empty(): break
	check(s.roster.size() == 200 and not Save.validate(model.export_state()).is_empty(), "200 members persist")
	before = model.export_state()
	check(Rules.add_individual(s,"rogue").is_empty() and model.export_state() == before, "201st rejected atomically")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
