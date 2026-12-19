extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Aptitude = preload("res://scripts/models/roster/hero_aptitude.gd")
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


func _handbooks() -> void:
	var model := Model.new()
	var f: Dictionary = model.state.five_class
	var m: Dictionary = model.state.roster[0]
	var d: Dictionary = f.members[m.id]
	for pair in [[1,0],[20,2000],[40,12500],[60,50000],[80,200000],[90,450000],[100,1000000]]:
		check(Rules.total_xp(pair[0]) == pair[1], "handbook curve %d" % pair[0])
	Rules.grant_natural_xp(m, f, 1, 1)
	Rules.credit_handbooks(f, 51)
	check(not Rules.spend_handbooks(m, f, 21, 1).ok and f.handbooks == 51, "reject crossing cap")
	check(Rules.handbook_quote(m, f, 0, 1).cost == 50 and f.handbooks == 51, "read only quote")
	check(Rules.spend_handbooks(m, f, 3, 1).target == 2 and m.level == 2 and f.handbooks == 1 and d.handbooks_spent == 50, "only actual cost recorded")
	var raw := model.export_state()
	var saved := Save.validate(JSON.parse_string(JSON.stringify(raw)))
	check(not saved.is_empty() and saved.five_class.members[m.id].handbooks_spent == 50, "ledger persists")
	for key in ["handbooks", "handbook_half", "handbook_fraction"]:
		var bad := raw.duplicate(true)
		bad.five_class[key] = -1
		check(Save.validate(bad).is_empty(), "reject invalid " + key)
	raw.five_class.version = 10
	raw.five_class.members[m.id].xp = 132
	var migrated := Save.validate(raw)
	check(not migrated.is_empty() and migrated.five_class.members[m.id].xp == 54 and migrated.five_class.handbooks == 0 and migrated.five_class.members[m.id].handbooks_spent == 0, "convert old bank without refund")
	Rules.credit_handbooks(f, 1000000)
	check(not Rules.spend_handbooks(m, f, 21, 10).ok, "no automatic breakthrough")
	Rules.grant_natural_xp(m, f, 100, 10)
	d.breaks = 4
	var balance := int(f.handbooks)
	Rules.grant_natural_xp(m, f, 1000000 - 151 + 1, 10)
	check(m.level == 100 and f.handbook_half == 1 and f.handbooks == balance, "only overflow converted")
	Rules.grant_natural_xp(m, f, 1, 10)
	check(f.handbook_half == 0 and f.handbooks == balance + 1 and d.handbooks_spent == 50, "half carry")


func _run() -> void:
	_handbooks()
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
		check(converted.five_class.version == Rules.VERSION and converted.five_class.member_serial == 0, "local schema migration")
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
	_test_all_25_templates()
	_test_same_template_independent_upgrade()
	_test_equipment_swap_and_ownership()
	_test_training_and_guard()
	_test_serial_gaps_and_corrupt_links()
	_test_real_save_store_roundtrip()
	_test_aptitude_module_bounds()
	_test_aptitude_preview_and_projection()
	_test_aptitude_migration_and_corrupt_saves()
	_test_xp_settlement_and_training_catchup()
	_benchmark_scales()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _test_all_25_templates() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var templates: Array = Rules.book.heroes.keys()
	check(templates.size() == 25, "catalog has 25 templates")
	var expected_serial := 0
	var created: Array[String] = []
	for tid: String in templates:
		check(Rules.template_id(tid) == tid and Rules.member_serial(tid) == 0, "template maps to self " + tid)
		expected_serial += 1
		var uid := Rules.add_individual(s, tid)
		check(not uid.is_empty() and Rules.template_id(uid) == tid and Rules.member_serial(uid) == expected_serial, "template allocates individual " + tid)
		check(s.slots[uid].visual == s.slots[tid].visual and s.slots[uid].archetype == Rules.job(tid), "individual inherits template visual and job " + tid)
		created.append(uid)
	model.sync_profiles()
	for uid: String in created:
		var unit := model.member_by_id(uid)
		check(unit.five.member_id == uid and unit.five.template_id == Rules.template_id(uid), "profile maps individual to template " + uid)
	check(s.roster.size() == 27 and model.class_roster_ids().size() == 25 and model.class_snapshot_ids().size() == 50, "roster vs catalog counts for 25 templates")
	var snap := model.snapshot()
	check(snap.catalog.size() == 25, "snapshot catalog stays 25")
	var all_present := true
	for uid: String in created:
		if not snap.members.has(uid):
			all_present = false
	check(all_present, "snapshot members includes all 25 new individuals")
	check(not Save.validate(model.export_state()).is_empty(), "25 templates round-trip validate")


func _test_same_template_independent_upgrade() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	s.camp = 10
	f.buildings.fire = 10
	var a := Rules.add_individual(s, "knight")
	var b := Rules.add_individual(s, "knight")
	var ma := model.member_by_id(a)
	var mb := model.member_by_id(b)
	var da: Dictionary = f.members[a]
	var db: Dictionary = f.members[b]
	da.breaks = 2
	Rules.add_xp(ma, da, Rules.total_xp(30), 10)
	da.tech = 3
	da.ult = 2
	da.paths = [1, 2]
	da.enhance.weapon = 4
	da.enhance.armor = 3
	da.enhance.trinket = 2
	s.slots[a].name = "前锋甲"
	s.slots[b].name = "前锋乙"
	ma.talent = {"hp": 1.25, "atk": 1.15, "spd": 1.0}
	mb.talent = {"hp": 0.9, "atk": 0.95, "spd": 1.2}
	model.sync_profiles()
	check(int(ma.level) == 30 and int(mb.level) == 1, "same template independent levels")
	check(int(da.tech) == 3 and int(db.tech) == 0 and int(da.ult) == 2 and int(db.ult) == 0, "same template independent skills")
	check(int(da.breaks) == 2 and int(db.breaks) == 0 and da.paths == [1, 2] and db.paths == [0, 0], "same template independent breaks and paths")
	check(int(ma.five.hp) > int(mb.five.hp) and int(ma.five.atk) > int(mb.five.atk), "same template independent stats")
	check(s.slots[a].name != s.slots[b].name and ma.talent != mb.talent, "same template independent name and talent")
	check(not Save.validate(model.export_state()).is_empty(), "independent upgrade validates")


func _test_equipment_swap_and_ownership() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var a := Rules.add_individual(s, "ranger")
	var b := Rules.add_individual(s, "ranger")
	var c := Rules.add_individual(s, "mage")
	var w1 := Rules.new_item(f, "weapon", 0, 1, "ranger")
	var w2 := Rules.new_item(f, "weapon", 1, 2, "ranger")
	var arm1 := Rules.new_item(f, "armor", 0, 0, "")
	var tri1 := Rules.new_item(f, "trinket", 1, 1, "")
	var mw1 := Rules.new_item(f, "weapon", 0, 0, "mage")
	f.members[a].items.weapon = w1
	f.members[a].items.armor = arm1
	f.members[b].items.weapon = w2
	f.members[b].items.trinket = tri1
	f.members[c].items.weapon = mw1
	check(Rules.owner(f, w1) == a and Rules.owner(f, w2) == b and Rules.bag_size(f) == 0, "initial equipment ownership")
	# Swap weapons between two individuals of the same template.
	f.members[a].items.weapon = w2
	f.members[b].items.weapon = w1
	check(Rules.owner(f, w1) == b and Rules.owner(f, w2) == a and Rules.bag_size(f) == 0, "swapped equipment ownership")
	model.sync_profiles()
	var raw := model.export_state()
	check(not Save.validate(raw).is_empty(), "valid equipment swap persists")
	# Duplicate equipped uid across two individuals.
	var dup_item := raw.duplicate(true)
	dup_item.five_class.members[b].items.weapon = w2
	check(Save.validate(dup_item).is_empty(), "reject duplicate equipped uid")
	# Wrong job weapon on ranger.
	var wrong_job := raw.duplicate(true)
	wrong_job.five_class.members[c].items.weapon = ""
	wrong_job.five_class.members[a].items.weapon = mw1
	check(Save.validate(wrong_job).is_empty(), "reject wrong job weapon")
	# Missing item uid in inventory.
	var missing_item := raw.duplicate(true)
	missing_item.five_class.members[a].items.armor = "999"
	check(Save.validate(missing_item).is_empty(), "reject missing equipped uid")
	# Slot mismatch (armor equipped into trinket slot).
	var wrong_slot := raw.duplicate(true)
	wrong_slot.five_class.members[a].items.armor = ""
	wrong_slot.five_class.members[a].items.trinket = arm1
	check(Save.validate(wrong_slot).is_empty(), "reject wrong slot item")


func _test_training_and_guard() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var train_slots: Array = Rules.book.camp_progression.training_slots
	var train_lvl := 0
	for i: int in train_slots.size():
		if int(train_slots[i]) >= 2:
			train_lvl = i
			break
	f.buildings.training = train_lvl
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "cleric")
	var c := Rules.add_individual(s, "cleric")
	s.party = ["rogue", a]
	f.training[b] = 0
	f.training[c] = 1
	f.clock.bench[b] = 42
	f.clock.bench[c] = 15
	f.members[b].guard = a
	f.members[c].guard = b
	model.sync_profiles()
	var raw := model.export_state()
	check(not Save.validate(raw).is_empty(), "valid training bench and cross-individual guard")
	var self_guard := raw.duplicate(true)
	self_guard.five_class.members[a].guard = a
	check(Save.validate(self_guard).is_empty(), "reject self guard")
	var bad_guard := raw.duplicate(true)
	bad_guard.five_class.members[a].guard = "u99_cleric"
	check(Save.validate(bad_guard).is_empty(), "reject unknown guard")
	var bad_train := raw.duplicate(true)
	bad_train.five_class.training["u99_cleric"] = 0
	check(Save.validate(bad_train).is_empty(), "reject unknown training member")
	var bad_bench := raw.duplicate(true)
	bad_bench.five_class.clock.bench["u99_cleric"] = 10
	check(Save.validate(bad_bench).is_empty(), "reject unknown bench member")
	var over_cap := raw.duplicate(true)
	over_cap.five_class.buildings.training = 0
	check(Save.validate(over_cap).is_empty(), "reject training over slot cap")


func _test_serial_gaps_and_corrupt_links() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "cleric")
	var c := Rules.add_individual(s, "cleric")
	# Leave a hole at serial 2 (remove u2_cleric), keep serial ceiling at 3.
	s.roster = s.roster.filter(func(row: Dictionary) -> bool: return row.id != b)
	s.slots.erase(b)
	s.five_class.members.erase(b)
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty(), "serial gap save validates")
	if not saved.is_empty():
		var restored := Model.new()
		restored.restore_state(saved)
		var d := Rules.add_individual(restored.state, "cleric")
		check(Rules.member_serial(d) == 4 and d != b, "gap never reuses removed serial")
		# Force a larger ceiling gap without touching existing records.
		restored.state.five_class.member_serial = 10
		var gap_saved := Save.validate(JSON.parse_string(JSON.stringify(restored.export_state())))
		check(not gap_saved.is_empty(), "large serial gap validates")
		if not gap_saved.is_empty():
			var resumed := Model.new()
			resumed.restore_state(gap_saved)
			var e := Rules.add_individual(resumed.state, "cleric")
			check(Rules.member_serial(e) == 11, "large gap advances past ceiling")
	var raw := model.export_state()
	var cases := [
		["unknown_party", func(d: Dictionary) -> void: d.party = ["u99_cleric"]],
		["unknown_party_b", func(d: Dictionary) -> void: d.party_b = ["u99_cleric"]],
		["cross_origin_collision", func(d: Dictionary) -> void:
			var col := "u3_rogue"
			d.roster.append(Rules.member(col, 1))
			d.slots[col] = s.slots.rogue.duplicate(true)
			d.five_class.members[col] = Rules.development(1)],
		["serial_below_member", func(d: Dictionary) -> void: d.five_class.member_serial = 2],
		["bad_slot_visual", func(d: Dictionary) -> void: d.slots[a].visual = d.slots.rogue.visual],
		["missing_slot_visual", func(d: Dictionary) -> void: d.slots[a].erase("visual")],
		["bad_slot_archetype", func(d: Dictionary) -> void: d.slots[a].archetype = "rogue"],
		["bad_member_archetype", func(d: Dictionary) -> void:
			for row: Dictionary in d.roster:
				if row.id == c:
					row.archetype = "rogue"],
		["orphan_five_member", func(d: Dictionary) -> void: d.five_class.members["u77_cleric"] = Rules.development(1)],
		["missing_five_member", func(d: Dictionary) -> void: d.five_class.members.erase(a)],
	]
	for entry: Array in cases:
		var dirty := raw.duplicate(true)
		(entry[1] as Callable).call(dirty)
		check(Save.validate(dirty).is_empty(), "reject corrupt " + String(entry[0]))


func _cleanup_save_files(base_path: String) -> void:
	for suffix: String in ["", ".bak", ".runs", ".damaged", ".tmp", ".bak.tmp"]:
		var candidate: String = base_path + suffix
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


func _test_real_save_store_roundtrip() -> void:
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var v8_path := "user://he05_v8_%s.json" % tag
	var v9_path := "user://he05_v9_%s.json" % tag
	# A: v8 migration over a real isolated SaveStore file.
	var base := Model.new()
	var legacy := base.export_state()
	legacy.five_class.version = 8
	legacy.five_class.erase("member_serial")
	legacy.five_class.members.rogue.copies = 9
	legacy.five_class.clock = {"day": 214, "seconds": 1234.5, "wins": [3, 5], "xp": [0.25, 0.75], "bench": {}, "drops": {"iron": 7, "hide": 3, "dust": 11}}
	var f_out := FileAccess.open(v8_path, FileAccess.WRITE)
	check(f_out != null, "open isolated v8 save for write")
	if f_out != null:
		f_out.store_string(JSON.stringify(legacy))
		f_out.close()
		var store_v8 := Save.new(v8_path)
		var loaded_v8 := store_v8.read()
		check(not loaded_v8.is_empty(), "SaveStore reads and migrates v8")
		if not loaded_v8.is_empty():
			check(loaded_v8.five_class.version == Rules.VERSION and loaded_v8.five_class.member_serial == 0, "disk v8 migrated to current")
			check(loaded_v8.roster.size() == 2 and loaded_v8.five_class.members.rogue.copies == 9, "disk v8 copies do not multiply")
			var clk: Dictionary = loaded_v8.five_class.clock
			check(int(clk.day) == 214 and is_equal_approx(float(clk.seconds), 1234.5) and int(clk.wins[0]) == 3 and int(clk.wins[1]) == 5 and int(clk.drops.iron) == 7 and int(clk.drops.hide) == 3 and int(clk.drops.dust) == 11, "disk v8 clock preserved")
			var second_v8 := Save.validate(loaded_v8)
			check(not second_v8.is_empty() and JSON.stringify(second_v8, "", true) == JSON.stringify(loaded_v8, "", true), "disk v8 second validate idempotent")
	# B: v9 write + read back via real isolated SaveStore.
	var model := Model.new()
	var s: Dictionary = model.state
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "knight")
	s.party_b = [b]
	s.formations = {"test": {a: [1, 2], b: [3, 4]}}
	model.sync_profiles()
	var store_v9 := Save.new(v9_path)
	check(store_v9.write(model.export_state()) == OK, "SaveStore writes isolated v9")
	var loaded_v9 := Save.new(v9_path).read()
	check(not loaded_v9.is_empty(), "SaveStore reads isolated v9")
	if not loaded_v9.is_empty():
		check(int(loaded_v9.five_class.member_serial) == 2 and loaded_v9.party_b == [b] and loaded_v9.formations.test.has(a), "disk v9 preserves identity and formation")
		var second_v9 := Save.validate(loaded_v9)
		check(not second_v9.is_empty() and JSON.stringify(second_v9, "", true) == JSON.stringify(loaded_v9, "", true), "disk v9 second validate idempotent")
		var restored := Model.new()
		restored.restore_state(loaded_v9)
		check(Rules.member_serial(Rules.add_individual(restored.state, "cleric")) == 3, "disk v9 allocator resumes at 3")
	_cleanup_save_files(v8_path)
	_cleanup_save_files(v9_path)


func _benchmark_scales() -> void:
	print("HW: os=%s cpu=%s cores=%d mem=%s" % [OS.get_name(), OS.get_processor_name(), OS.get_processor_count(), JSON.stringify(OS.get_memory_info())])
	var templates: Array = Rules.book.heroes.keys()
	for target: int in [2, 25, 100, 200]:
		var model := Model.new()
		var s: Dictionary = model.state
		var idx := 0
		while s.roster.size() < target:
			var tid: String = templates[idx % templates.size()]
			if Rules.add_individual(s, tid).is_empty():
				break
			idx += 1
		model.sync_profiles()
		var t0 := Time.get_ticks_usec()
		var cold := model.snapshot()
		var cold_us := Time.get_ticks_usec() - t0
		var t1 := Time.get_ticks_usec()
		for _i in 20:
			model.snapshot()
		var hot_us := Time.get_ticks_usec() - t1
		var raw := model.export_state()
		var t2 := Time.get_ticks_usec()
		var validated := Save.validate(raw)
		var val_us := Time.get_ticks_usec() - t2
		check(s.roster.size() == target and not validated.is_empty(), "scale %d sanity" % target)
		print("BENCH scale=%d members=%d cold_ms=%.3f hot20_ms=%.3f hot_avg_ms=%.3f validate_ms=%.3f" % [
			target,
			cold.members.size(),
			cold_us / 1000.0,
			hot_us / 1000.0,
			(hot_us / 20.0) / 1000.0,
			val_us / 1000.0,
		])


func _test_aptitude_module_bounds() -> void:
	var expected_caps := [8, 11, 14, 17, 20]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9301
	for q: int in range(5):
		var cap := Aptitude.cap(q)
		check(cap == expected_caps[q], "aptitude cap q=%d" % q)
		check(Aptitude.valid(q, {"hp": 1, "atk": 1, "def": 1}), "aptitude lower bound valid q=%d" % q)
		check(Aptitude.valid(q, {"hp": cap, "atk": cap, "def": cap}), "aptitude upper bound valid q=%d" % q)
		check(Aptitude.valid(q, {"hp": 1.0, "atk": float(cap), "def": 2.0}), "aptitude whole float valid q=%d" % q)
		check(not Aptitude.valid(q, {"hp": 0, "atk": 1, "def": 1}), "aptitude reject 0 q=%d" % q)
		check(not Aptitude.valid(q, {"hp": cap + 1, "atk": 1, "def": 1}), "aptitude reject cap+1 q=%d" % q)
		check(not Aptitude.valid(q, {"hp": 1.5, "atk": 1, "def": 1}), "aptitude reject fractional q=%d" % q)
		check(not Aptitude.valid(q, {"hp": 1, "atk": 1}), "aptitude reject missing key q=%d" % q)
		check(not Aptitude.valid(q, {"hp": 1, "atk": 1, "def": 1, "spd": 1}), "aptitude reject extra key q=%d" % q)
		check(not Aptitude.valid(q, {"hp": "1", "atk": 1, "def": 1}), "aptitude reject string q=%d" % q)
		check(not Aptitude.valid(q, {"hp": true, "atk": 1, "def": 1}), "aptitude reject bool q=%d" % q)
		for _i in 40:
			var rolled := Aptitude.roll(q, rng)
			check(Aptitude.valid(q, rolled), "aptitude roll valid q=%d" % q)
	check(Aptitude.cap(-1) == 0 and Aptitude.cap(5) == 0, "aptitude invalid quality cap is 0")
	check(Aptitude.roll(-1, rng).is_empty() and Aptitude.roll(5, rng).is_empty(), "aptitude invalid quality roll is empty")
	check(not Aptitude.valid(-1, {"hp": 1, "atk": 1, "def": 1}) and not Aptitude.valid(5, {"hp": 1, "atk": 1, "def": 1}), "aptitude invalid quality valid is false")


func _test_aptitude_preview_and_projection() -> void:
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	for uid: String in f.members:
		var d: Dictionary = f.members[uid]
		check(int(d.get("quality", -1)) == 0 and Aptitude.valid(0, d.get("aptitude", {})) and d.get("aptitude_pending") == {}, "fresh starter aptitude initialized " + uid)
	seed(930101)
	var expected_rand := randi()
	seed(930101)
	var next_id := Rules.next_member_id(s, "cleric")
	var draft := Rules.recruit_draft(s, "cleric")
	var preview := model.class_candidate_profile("cleric")
	check(randi() == expected_rand, "preview does not perturb global RNG")
	check(not next_id.is_empty(), "preview quotes next id")
	check(not draft.progress.has("aptitude") and not draft.progress.has("quality") and not draft.progress.has("aptitude_pending"), "recruit draft does not roll aptitude")
	check(int(preview.get("quality", -1)) == 0 and int(preview.get("aptitude_cap", -1)) == 8 and not preview.has("aptitude") and not preview.has("aptitude_pending"), "candidate preview projects cap without aptitude")
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "cleric")
	var da: Dictionary = f.members[a]
	var db: Dictionary = f.members[b]
	check(int(da.quality) == 0 and Aptitude.valid(0, da.aptitude) and da.aptitude_pending == {}, "new individual a aptitude initialized")
	check(int(db.quality) == 0 and Aptitude.valid(0, db.aptitude) and db.aptitude_pending == {}, "new individual b aptitude initialized")
	da.aptitude = {"hp": 2, "atk": 3, "def": 4}
	db.aptitude = {"hp": 7, "atk": 6, "def": 5}
	da.aptitude_pending = {"kind": "manual", "candidate": {"hp": 2, "atk": 8, "def": 1}, "locks": ["hp"]}
	var pa := Rules.profile(model.member_by_id(a), f)
	var pb := Rules.profile(model.member_by_id(b), f)
	check(int(pa.quality) == 0 and int(pa.aptitude_cap) == 8 and pa.aptitude == {"hp": 2, "atk": 3, "def": 4}, "profile projects own aptitude")
	check(not pa.has("aptitude_pending"), "profile strips aptitude_pending")
	check(pa.hp < pb.hp and pa.atk <= pb.atk, "individual aptitude affects the actual profile")
	model.sync_profiles()
	var first := model.snapshot()
	var reroll := preload("res://scripts/models/roster/aptitude_reroll.gd")
	var offer := reroll.begin_with_rng(db, "promotion", [], 0, [], RandomNumberGenerator.new())
	check(offer.ok and offer.member.quality == 1 and Aptitude.valid(1, offer.member.aptitude_pending.candidate), "promotion uses shared roller")
	f.members[b] = offer.member
	var loaded := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not loaded.is_empty(), "promotion pending saves")
	if not loaded.is_empty():
		var choice := reroll.resolve(loaded.five_class.members[b], false)
		check(choice.ok and choice.member.aptitude == db.aptitude, "keep original after load")
		loaded.five_class.members[b] = choice.member
		model.restore_state(loaded)
		var second := model.snapshot()
		check(first.members[b].member.five.quality == 0 and second.members[b].member.five.quality == 1 and second.members[a].member.five.quality == 0, "restore refreshes cached profiles by uid")
		var stats := Setup._stats(model.member_by_id(b), "cleric", {})
		check(stats.hp == pb.hp and stats.damage == pb.atk and stats.armor == pb.def, "V2 consumes projected stats exactly once")
	pa.aptitude.hp = 99
	check(int(da.aptitude.hp) == 2, "profile aptitude is detached copy")
	var race_team := Race.make_team(["rogue", "cleric", "knight", "ranger", "mage"], {"weapon": range(5), "armor": range(5), "trinket": range(5)})
	check(not race_team.is_empty() and not (race_team.roster[0].five as Dictionary).has("aptitude"), "race team does not roll aptitude")


func _test_aptitude_migration_and_corrupt_saves() -> void:
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var v8_path := "user://he01_v8_%s.json" % tag
	var v9_path := "user://he01_v9_%s.json" % tag
	var v10_path := "user://he01_v10_%s.json" % tag
	# A: v8 deterministic migration with and without seed.
	var base := Model.new()
	var legacy_v8 := base.export_state()
	legacy_v8.seed = 424242
	legacy_v8.five_class.version = 8
	legacy_v8.five_class.erase("member_serial")
	legacy_v8.five_class.clock.day = 88
	for d: Dictionary in legacy_v8.five_class.members.values():
		d.erase("quality")
		d.erase("aptitude")
		d.erase("aptitude_pending")
	var out_v8 := FileAccess.open(v8_path, FileAccess.WRITE)
	check(out_v8 != null, "open isolated v8 aptitude save")
	if out_v8 != null:
		out_v8.store_string(JSON.stringify(legacy_v8))
		out_v8.close()
		var loaded_a := Save.new(v8_path).read()
		var loaded_b := Save.new(v8_path).read()
		check(not loaded_a.is_empty() and loaded_a.five_class.version == Rules.VERSION, "v8 migrated to v10")
		check(loaded_a.five_class.clock.day == 88 and loaded_a.five_class.member_serial == 0, "v8 clock preserved and serial initialized")
		check(JSON.stringify(loaded_a.five_class.members, "", true) == JSON.stringify(loaded_b.five_class.members, "", true), "v8 aptitude migration deterministic")
	var no_seed := legacy_v8.duplicate(true)
	no_seed.erase("seed")
	var ns_a := Save.validate(no_seed)
	var ns_b := Save.validate(no_seed)
	check(not ns_a.is_empty() and JSON.stringify(ns_a.five_class.members, "", true) == JSON.stringify(ns_b.five_class.members, "", true), "missing seed migration has stable fallback")
	# B: v9 preserves member_serial, UID, party, and equipment while filling aptitude.
	var m9 := Model.new()
	var s9: Dictionary = m9.state
	s9.seed = 7777
	s9.five_class.member_serial = 6
	var u7 := Rules.add_individual(s9, "knight")
	var w := Rules.new_item(s9.five_class, "weapon", 0, 1, "knight")
	s9.five_class.members[u7].items.weapon = w
	s9.party = ["rogue", u7]
	var legacy_v9 := m9.export_state()
	legacy_v9.five_class.version = 9
	for d: Dictionary in legacy_v9.five_class.members.values():
		d.erase("quality")
		d.erase("aptitude")
		d.erase("aptitude_pending")
	var polluted := legacy_v9.duplicate(true)
	polluted.five_class.members.rogue.aptitude = {"hp":99,"atk":1,"def":1}
	var repaired := Save.validate(polluted)
	check(not repaired.is_empty() and repaired.five_class.members.rogue.aptitude.hp <= 8 and not Save.validate(repaired).is_empty(), "v9 ignores foreign aptitude fields and reloads")
	var out_v9 := FileAccess.open(v9_path, FileAccess.WRITE)
	check(out_v9 != null, "open isolated v9 aptitude save")
	if out_v9 != null:
		out_v9.store_string(JSON.stringify(legacy_v9))
		out_v9.close()
		var loaded_v9 := Save.new(v9_path).read()
		check(not loaded_v9.is_empty() and int(loaded_v9.five_class.version) == Rules.VERSION, "v9 migrated to v10")
		if not loaded_v9.is_empty():
			check(int(loaded_v9.five_class.member_serial) == 7, "v9 migration preserves member_serial")
			check(loaded_v9.party == ["rogue", u7] and loaded_v9.five_class.members[u7].items.weapon == w, "v9 migration preserves UID party and weapon")
			check(int(loaded_v9.five_class.members[u7].quality) == 0 and Aptitude.valid(0, loaded_v9.five_class.members[u7].aptitude) and loaded_v9.five_class.members[u7].aptitude_pending == {}, "v9 migration initializes aptitude")
			var reload_v9 := Save.validate(loaded_v9)
			check(not reload_v9.is_empty() and JSON.stringify(reload_v9, "", true) == JSON.stringify(loaded_v9, "", true), "v9 migrated repeated load idempotent")
	# C: Round-trip manual & promotion pending states through real SaveStore.
	var m10 := Model.new()
	var s10: Dictionary = m10.state
	var u1 := Rules.add_individual(s10, "cleric")
	var u2 := Rules.add_individual(s10, "mage")
	s10.five_class.members.rogue.quality = 2
	s10.five_class.members.rogue.aptitude = {"hp": 5, "atk": 9, "def": 14}
	s10.five_class.members.rogue.aptitude_pending = {"kind": "manual", "candidate": {"hp": 5, "atk": 12, "def": 14}, "locks": ["hp", "def"]}
	s10.five_class.members[u1].quality = 1
	s10.five_class.members[u1].aptitude = {"hp": 3, "atk": 8, "def": 6}
	s10.five_class.members[u1].aptitude_pending = {"kind": "promotion", "candidate": {"hp": 11, "atk": 2, "def": 10}, "locks": []}
	s10.five_class.members[u2].quality = 4.0
	s10.five_class.members[u2].aptitude = {"hp": 1.0, "atk": 20.0, "def": 15.0}
	s10.five_class.members[u2].aptitude_pending = {"kind": "manual", "candidate": {"hp": 20.0, "atk": 1.0, "def": 10.0}, "locks": []}
	var store10 := Save.new(v10_path)
	check(store10.write(m10.export_state()) == OK, "write v10 aptitude pending save")
	var loaded10 := Save.new(v10_path).read()
	check(not loaded10.is_empty(), "read v10 aptitude pending save")
	if not loaded10.is_empty():
		var r_rogue: Dictionary = loaded10.five_class.members.rogue
		var r_u1: Dictionary = loaded10.five_class.members[u1]
		var r_u2: Dictionary = loaded10.five_class.members[u2]
		check(r_rogue.aptitude_pending.kind == "manual" and r_rogue.aptitude_pending.locks == ["hp", "def"], "manual pending round-trips")
		check(r_u1.aptitude_pending.kind == "promotion" and r_u1.aptitude_pending.locks == [] and int(r_u1.aptitude_pending.candidate.hp) == 11, "promotion pending round-trips")
		check(typeof(r_u2.quality) == TYPE_INT and typeof(r_u2.aptitude.atk) == TYPE_INT and typeof(r_u2.aptitude_pending.candidate.hp) == TYPE_INT, "whole floats normalize to int")
		check(not Rules.profile(Rules.member("rogue", 1), loaded10.five_class).has("aptitude_pending"), "loaded profile strips pending")
	# D: Corrupt v10 saves must all be rejected.
	var valid_raw := m10.export_state()
	var bad_cases := [
		["missing_quality", func(d: Dictionary) -> void: d.five_class.members.rogue.erase("quality")],
		["quality_negative", func(d: Dictionary) -> void: d.five_class.members.rogue.quality = -1],
		["quality_too_high", func(d: Dictionary) -> void: d.five_class.members.rogue.quality = 5],
		["quality_float", func(d: Dictionary) -> void: d.five_class.members.rogue.quality = 1.5],
		["quality_string", func(d: Dictionary) -> void: d.five_class.members.rogue.quality = "2"],
		["quality_bool", func(d: Dictionary) -> void: d.five_class.members.rogue.quality = true],
		["missing_aptitude", func(d: Dictionary) -> void: d.five_class.members.rogue.erase("aptitude")],
		["aptitude_extra_key", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude.spd = 1],
		["aptitude_missing_key", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude.erase("def")],
		["aptitude_zero", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude.hp = 0],
		["aptitude_over_cap", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude.atk = 15],
		["aptitude_float", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude.def = 4.5],
		["missing_pending", func(d: Dictionary) -> void: d.five_class.members.rogue.erase("aptitude_pending")],
		["pending_not_dict", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude_pending = []],
		["pending_bad_kind", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude_pending.kind = "reroll"],
		["pending_extra_key", func(d: Dictionary) -> void: d.five_class.members.rogue.aptitude_pending.note = "x"],
		["manual_three_locks", func(d: Dictionary) -> void:
			var m: Dictionary = d.five_class.members.rogue
			m.aptitude_pending = {"kind": "manual", "candidate": m.aptitude.duplicate(), "locks": ["hp", "atk", "def"]}],
		["manual_dup_lock", func(d: Dictionary) -> void:
			var m: Dictionary = d.five_class.members.rogue
			m.aptitude_pending = {"kind": "manual", "candidate": m.aptitude.duplicate(), "locks": ["hp", "hp"]}],
		["manual_bad_lock_key", func(d: Dictionary) -> void:
			var m: Dictionary = d.five_class.members.rogue
			m.aptitude_pending = {"kind": "manual", "candidate": m.aptitude.duplicate(), "locks": ["spd"]}],
		["manual_packed_locks", func(d: Dictionary) -> void:
			var m: Dictionary = d.five_class.members.rogue
			m.aptitude_pending = {"kind": "manual", "candidate": m.aptitude.duplicate(), "locks": PackedStringArray(["hp"])}],
		["manual_lock_changed", func(d: Dictionary) -> void:
			d.five_class.members.rogue.aptitude_pending.candidate.hp = 6],
		["manual_cand_over_cap", func(d: Dictionary) -> void:
			d.five_class.members.rogue.aptitude_pending.candidate.atk = 15],
		["promotion_with_lock", func(d: Dictionary) -> void:
			d.five_class.members[u1].aptitude_pending.locks = ["hp"]],
		["promotion_at_quality_0", func(d: Dictionary) -> void:
			var m: Dictionary = d.five_class.members[u1]
			m.quality = 0
			m.aptitude_pending.candidate = {"hp": 4, "atk": 4, "def": 4}],
		["promotion_prev_cap_exceeded", func(d: Dictionary) -> void:
			d.five_class.members[u1].aptitude.atk = 9],
		["promotion_cand_over_cap", func(d: Dictionary) -> void:
			d.five_class.members[u1].aptitude_pending.candidate.hp = 12],
	]
	for entry: Array in bad_cases:
		var dirty := valid_raw.duplicate(true)
		(entry[1] as Callable).call(dirty)
		check(Save.validate(dirty).is_empty(), "reject bad aptitude " + String(entry[0]))
	_cleanup_save_files(v8_path)
	_cleanup_save_files(v9_path)
	_cleanup_save_files(v10_path)


func _test_xp_settlement_and_training_catchup() -> void:
	# 1. Pure calculation helpers: target ratios, remainder arithmetic, and catch-up bounds.
	check(Model.catchup_target_xp([{"level": 40}], 9, 0) == 0, "xp target is 0 when training not built")
	check(Model.catchup_target_xp([{"level": 40}, {"level": 12}], 9, 1) == Rules.total_xp(36), "xp target uses 90pct below camp 10")
	check(Model.catchup_target_xp([{"level": 40}, {"level": 12}], 10, 1) == Rules.total_xp(38), "xp target uses 95pct at camp 10")
	check(Model.catchup_target_xp([{"level": 1}], 9, 1) == Rules.total_xp(1), "xp target floors leader ratio to at least level 1")
	check(Model.training_xp_share(0, 1, 50) == {"xp": 0, "remainder": 50}, "tiny training share keeps 0.50 xp as remainder 50")
	check(Model.training_xp_share(50, 1, 50) == {"xp": 1, "remainder": 0}, "two 0.50 xp training shares form 1 whole xp")
	check(Model.training_xp_share(40, 3, 65) == {"xp": 2, "remainder": 35}, "training share carries remainder accurately")
	check(Model.training_xp_share(42, 0, 50) == {"xp": 0, "remainder": 42}, "zero amount preserves training remainder")
	check(Model.training_xp_share(42, -5, 50) == {"xp": 0, "remainder": 42}, "negative amount preserves training remainder")
	var target_10 := Rules.total_xp(10)
	check(Model.resolve_xp_grant(1, 0, 100, target_10) == {"base": 100, "extra": 100, "total": 200}, "catchup extra capped at base amount")
	check(Model.resolve_xp_grant(1, target_10 - 150, 100, target_10) == {"base": 100, "extra": 50, "total": 150}, "catchup extra fills exact remaining gap")
	check(Model.resolve_xp_grant(1, target_10 - 100, 100, target_10) == {"base": 100, "extra": 0, "total": 100}, "exact boundary after base gives zero extra")
	check(Model.resolve_xp_grant(1, target_10 + 50, 100, target_10) == {"base": 100, "extra": 0, "total": 100}, "above target still grants full base xp")
	check(Model.resolve_xp_grant(1, 0, 0, target_10) == {"base": 0, "extra": 0, "total": 0}, "zero base grants zero extra")
	check(Model.resolve_xp_grant(1, 0, -20, target_10) == {"base": 0, "extra": 0, "total": 0}, "negative base grants zero extra")
	print("XP_EXAMPLE target_lv40_camp9=%d target_lv40_camp10=%d share_40_3_65=%s gap_fill=%s" % [
		Model.catchup_target_xp([{"level": 40}], 9, 1),
		Model.catchup_target_xp([{"level": 40}], 10, 1),
		JSON.stringify(Model.training_xp_share(40, 3, 65)),
		JSON.stringify(Model.resolve_xp_grant(1, target_10 - 150, 100, target_10)),
	])

	# 2. Same template split between active party and training bench, with team isolation & no double-credit.
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	s.camp = 9
	f.buildings.fire = 9
	f.buildings.training = 3 # training_pct = 65%, training_slots = 3
	var active_c := Rules.add_individual(s, "cleric")
	var bench_a := Rules.add_individual(s, "cleric")
	var bench_b := Rules.add_individual(s, "cleric")
	var rogue_m := model.member_by_id("rogue")
	f.members["rogue"].breaks = 2
	Rules.add_xp(rogue_m, f.members["rogue"], Rules.total_xp(40), 9)
	s.party = ["rogue", active_c]
	s.party_b = []
	f.training[bench_a] = 0
	f.training[bench_b] = 1
	# Save original aptitude/quality to verify XP grants never mutate them.
	var apt_snapshot := {
		"rogue": f.members["rogue"].aptitude.duplicate(true),
		"active_c": f.members[active_c].aptitude.duplicate(true),
		"bench_a": f.members[bench_a].aptitude.duplicate(true),
	}
	var qual_snapshot := {
		"rogue": int(f.members["rogue"].quality),
		"active_c": int(f.members[active_c].quality),
		"bench_a": int(f.members[bench_a].quality),
	}
	var total_xp_of := func(m_ref: Model, uid: String) -> int:
		var m_row := m_ref.member_by_id(uid)
		return Rules.total_xp(int(m_row.level)) + int(m_ref.state.five_class.members[uid].xp)
	var before_active: int = total_xp_of.call(model, active_c)
	var before_bench_a: int = total_xp_of.call(model, bench_a)
	var before_bench_b: int = total_xp_of.call(model, bench_b)
	# Zero/negative grants are complete no-ops.
	model.grant_team_xp(0, 0)
	model.grant_team_xp(0, -10)
	model.grant_team_xp(2, 100)
	check(total_xp_of.call(model, active_c) == before_active and total_xp_of.call(model, bench_a) == before_bench_a and f.clock.bench.get(bench_a, 0) == 0, "zero/negative/invalid team grant is no-op")
	# Small repeated grants: 3 rounds of 1 XP at 65% => 65, 130 (1 xp + 30), 195 (1 xp + 95).
	# Active gets 1+1=2 per round (catchup extra capped at base=1).
	# Bench A gets 0, 1+1=2, 0 xp and keeps remainder 95 across save/load.
	model.grant_team_xp(0, 1)
	check(total_xp_of.call(model, bench_a) == before_bench_a and int(f.clock.bench[bench_a]) == 65, "sub-unit training xp stays in bench remainder")
	check(total_xp_of.call(model, active_c) == before_active + 2, "active same-template gets base plus catchup")
	check(total_xp_of.call(model, bench_b) == before_bench_b and not f.clock.bench.has(bench_b), "team 1 training bench unaffected by team 0 grant")
	# Save and reload mid-way through small training ticks via real isolated SaveStore.
	var xp_path := "user://he01_xp_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var xp_store := Save.new(xp_path)
	check(xp_store.write(model.export_state()) == OK, "save mid-way training remainder")
	var loaded_xp := Save.new(xp_path).read()
	check(not loaded_xp.is_empty(), "load mid-way training remainder")
	if not loaded_xp.is_empty():
		var resumed := Model.new()
		resumed.restore_state(loaded_xp)
		check(int(resumed.state.five_class.clock.bench.get(bench_a, 0)) == 65, "remainder 65 survives SaveStore round-trip")
		resumed.grant_team_xp(0, 1)
		check(total_xp_of.call(resumed, bench_a) == before_bench_a + 2 and int(resumed.state.five_class.clock.bench[bench_a]) == 30, "round 2 yields 1 base + 1 catchup and remainder 30")
		resumed.grant_team_xp(0, 1)
		check(total_xp_of.call(resumed, bench_a) == before_bench_a + 2 and int(resumed.state.five_class.clock.bench[bench_a]) == 95, "round 3 keeps remainder 95 without rounding up")
		resumed.grant_team_xp(0, 1)
		check(total_xp_of.call(resumed, bench_a) == before_bench_a + 4 and int(resumed.state.five_class.clock.bench[bench_a]) == 60, "round 4 carries 160 to 1 base + 1 catchup and remainder 60")
		check(total_xp_of.call(resumed, bench_b) == before_bench_b, "team 1 bench still untouched after reload")
		# Verify active+training stale entry never double-credits.
		resumed.state.five_class.training[active_c] = 0
		var pre_dup: int = total_xp_of.call(resumed, active_c)
		resumed.grant_team_xp(0, 10)
		check(total_xp_of.call(resumed, active_c) == pre_dup + 20 and not resumed.state.five_class.clock.bench.has(active_c), "active member never receives extra training share")
		resumed.state.five_class.training.erase(active_c)
		check(resumed.state.five_class.members["rogue"].aptitude == apt_snapshot.rogue and int(resumed.state.five_class.members["rogue"].quality) == qual_snapshot.rogue, "xp never mutates leader aptitude or quality")
		check(resumed.state.five_class.members[active_c].aptitude == apt_snapshot.active_c and int(resumed.state.five_class.members[active_c].quality) == qual_snapshot.active_c, "xp never mutates active aptitude or quality")
		check(resumed.state.five_class.members[bench_a].aptitude == apt_snapshot.bench_a and int(resumed.state.five_class.members[bench_a].quality) == qual_snapshot.bench_a, "xp never mutates bench aptitude or quality")
		print("XP_EXAMPLE same_template_bench_4ticks active_gain=8 bench_a_gain=%d bench_a_rem=%d bench_b_gain=0" % [
			total_xp_of.call(resumed, bench_a) - before_bench_a,
			int(resumed.state.five_class.clock.bench[bench_a]),
		])
	_cleanup_save_files(xp_path)

	# 3. Capped level stores excess XP; stored XP counts against catch-up gap; breakthrough releases it.
	var cap_model := Model.new()
	var cs: Dictionary = cap_model.state
	var cf: Dictionary = cs.five_class
	cs.camp = 10
	cf.buildings.fire = 10
	cf.buildings.training = 1 # training_pct = 50%
	var leader_id := "rogue"
	var capped_id := "cleric"
	var lm := cap_model.member_by_id(leader_id)
	var cm := cap_model.member_by_id(capped_id)
	cf.members[leader_id].breaks = 4
	Rules.add_xp(lm, cf.members[leader_id], Rules.total_xp(50), 10)
	# Cap cleric at Lv 20 (breaks = 0) with stored XP near catch-up target (95% of 50 = 47).
	var target_47 := Rules.total_xp(47)
	var stored_before := target_47 - Rules.total_xp(20) - 120
	Rules.add_xp(cm, cf.members[capped_id], target_47 - 120, 10)
	check(int(cm.level) == 20 and int(cf.members[capped_id].xp) == stored_before, "capped member stays Lv 20 and stores excess xp")
	cs.party = [capped_id]
	cap_model.grant_team_xp(0, 100)
	# Remaining gap after base 100 is 20, so extra = 20, total = 120 => reaches target_47 exactly.
	check(int(cm.level) == 20 and Rules.total_xp(int(cm.level)) + int(cf.members[capped_id].xp) == target_47, "stored xp counts toward catch-up gap")
	# Above target still grants full base XP.
	cap_model.grant_team_xp(0, 100)
	check(Rules.total_xp(int(cm.level)) + int(cf.members[capped_id].xp) == target_47 + 100, "above target capped member still gets base xp")
	# Release via breakthrough (simulating breaks increment + add_xp(0)).
	cf.members[capped_id].breaks = 2
	Rules.add_xp(cm, cf.members[capped_id], 0, 10)
	check(int(cm.level) == 47 and int(cf.members[capped_id].xp) == 100, "breakthrough releases stored xp to Lv 47 + 100")

	# 4. Batch leader snapshot: earlier member leveling up in the batch must not raise target for later members.
	var snap_model := Model.new()
	var ss: Dictionary = snap_model.state
	var sf: Dictionary = ss.five_class
	ss.camp = 10
	sf.buildings.fire = 10
	sf.buildings.training = 1
	var l_id := "rogue"
	var w_id := "cleric"
	var l_m := snap_model.member_by_id(l_id)
	var w_m := snap_model.member_by_id(w_id)
	sf.members[l_id].breaks = 2
	# Put leader at Lv 20 with 1 XP left to Lv 21.
	Rules.add_xp(l_m, sf.members[l_id], Rules.total_xp(21) - 1, 10)
	# Put watcher right at the Lv 20 snapshot target (floor(20 * 0.95) = 19), below Lv 21 target?
	# Use Lv 22 -> Lv 23: floor(22 * 0.95) = 20, floor(23 * 0.95) = 21.
	Rules.add_xp(l_m, sf.members[l_id], Rules.total_xp(23) - 1 - (Rules.total_xp(21) - 1), 10)
	check(int(l_m.level) == 22, "leader primed 1 xp below Lv 23")
	var snap_target_22 := Rules.total_xp(20)
	Rules.add_xp(w_m, sf.members[w_id], snap_target_22, 10)
	ss.party = [l_id, w_id]
	snap_model.grant_team_xp(0, 50)
	check(int(l_m.level) == 23, "leader leveled up to 23 inside batch")
	check(Rules.total_xp(int(w_m.level)) + int(sf.members[w_id].xp) == snap_target_22 + 50, "watcher uses pre-batch Lv 22 leader snapshot (no extra from mid-batch Lv 23)")

	# 5. Lv 100 hard cap: excess XP is clamped to 0 remaining.
	var max_model := Model.new()
	var ms: Dictionary = max_model.state
	var mf: Dictionary = ms.five_class
	ms.camp = 10
	mf.buildings.fire = 10
	mf.buildings.training = 5
	var max_m := max_model.member_by_id("rogue")
	mf.members["rogue"].breaks = 4
	Rules.add_xp(max_m, mf.members["rogue"], Rules.total_xp(100), 10)
	ms.party = ["rogue"]
	max_model.grant_team_xp(0, 5000)
	check(int(max_m.level) == 100 and int(mf.members["rogue"].xp) == 0, "Lv 100 clamps stored xp to 0")

	# 6. Read-only check of newcomer catch-up (recruit_level = 80%, does not mutate roster).
	var rec_lvl := Rules.recruit_level(ms.roster)
	check(rec_lvl == 80, "read-only recruit_level is 80pct of Lv 100 leader")
	var draft := Rules.recruit_draft(ms, "knight")
	check(int(draft.member.level) == 20 and int(draft.progress.xp) == Rules.total_xp(80) - Rules.total_xp(20), "read-only recruit draft caps displayed level at 20 and stores excess toward 80")
