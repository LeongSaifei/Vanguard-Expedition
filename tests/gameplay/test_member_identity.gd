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


# These migration and identity cases expect the original templated cleric UID.
func _legacy_model() -> Model:
	var model := Model.new()
	preload("res://tests/gameplay/test_lobby.gd").prepare_legacy_roster(model)
	return model


func _initialize() -> void:
	call_deferred("_run")


func _handbooks() -> void:
	var model := _legacy_model()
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
	for row: Dictionary in raw.five_class.members.values():
		row.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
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


func _aptitude_transactions() -> void:
	const Reroll = preload("res://scripts/models/roster/aptitude_reroll.gd")
	var model := _legacy_model()
	var f: Dictionary = model.state.five_class
	var uid := "rogue"
	var d: Dictionary = f.members[uid]
	var old: Dictionary = d.aptitude.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 96
	var before := rng.state
	var snapshot := model.export_state()
	check(not Reroll.transact(f, uid, "manual", [], 0, rng).ok and rng.state == before and snapshot == model.export_state(), "insufficient tickets do not roll")
	f.aptitude_tickets = 7
	f.promotion_stones = 15
	f.handbooks = 321
	d.xp = 17
	var price := Reroll.quote(f, uid, "manual", ["hp","atk"], 0)
	check(price.ok and price.tickets == 4 and f.aptitude_tickets == 7 and rng.state == before, "quote does not roll or charge")
	check(not Reroll.transact(f, uid, "manual", ["hp","hp"], 0, rng).ok and rng.state == before, "invalid locks rejected")
	var roll := Reroll.transact(f, uid, "manual", ["hp","atk"], 0, rng)
	check(roll.ok and roll.revision == 1 and f.aptitude_tickets == 3 and d.aptitude == old and d.aptitude_pending.candidate.hp == old.hp and d.aptitude_pending.candidate.atk == old.atk, "manual locked roll charged once")
	before = rng.state
	check(not Reroll.transact(f, uid, "promotion", [], 1, rng).ok and f.promotion_stones == 15 and rng.state == before, "pending prevents promotion")
	var raw := model.export_state()
	var saved := Save.validate(JSON.parse_string(JSON.stringify(raw)))
	check(not saved.is_empty() and saved.five_class.members[uid].aptitude_pending == d.aptitude_pending and saved.five_class.aptitude_tickets == 3, "v12 pending and wallet persist")
	var legacy := raw.duplicate(true)
	legacy.five_class.version = 11
	for key in ["aptitude_tickets","promotion_stones"]: legacy.five_class.erase(key)
	for row: Dictionary in legacy.five_class.members.values():
		row.erase("aptitude_revision")
		row.erase("promotion_spent")
		row.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
	var migrated := Save.validate(legacy)
	check(not migrated.is_empty() and migrated.five_class.handbooks == 321 and migrated.five_class.members[uid].xp == 17 and migrated.five_class.members[uid].aptitude_pending == d.aptitude_pending and migrated.five_class.promotion_stones == 0, "v11 preserves handbook progress and pending")
	for key in ["aptitude_tickets","promotion_stones","aptitude_revision","promotion_spent"]:
		var bad := raw.duplicate(true)
		var target: Dictionary = bad.five_class if key in bad.five_class else bad.five_class.members[uid]
		target[key] = -1
		check(Save.validate(bad).is_empty(), "reject invalid " + key)
	check(Reroll.transact(f, uid, "keep", [], 1).ok and f.aptitude_tickets == 3 and d.aptitude == old, "keeping does not refund")
	for level in range(1, 5):
		var promoted := Reroll.transact(f, uid, "promotion", [], level, rng)
		check(promoted.ok and d.quality == level and d.aptitude_pending.locks.is_empty() and d.aptitude == old and f.aptitude_tickets == 3, "promotion rolls free at new quality")
		check(not Reroll.transact(f, uid, "accept", [], level).ok, "old choice cannot resolve later roll")
		var candidate: Dictionary = d.aptitude_pending.candidate.duplicate()
		check(Reroll.transact(f, uid, "accept" if level == 4 else "keep", [], level + 1).ok and d.aptitude == (candidate if level == 4 else old) and d.quality == level, "whole choice keeps quality")
	check(f.promotion_stones == 0 and d.promotion_spent == 15 and not Reroll.quote(f, uid, "promotion", [], 5).ok and not Save.validate(model.export_state()).is_empty(), "promotion ledger and gold limit")


func _run() -> void:
	_aptitude_transactions()
	_handbooks()
	var model := _legacy_model()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var legacy := model.export_state()
	legacy.five_class.version = 8
	legacy.five_class.erase("member_serial")
	legacy.five_class.clock.day = 137
	legacy.five_class.members.rogue.copies = 3
	for row: Dictionary in legacy.five_class.members.values():
		row.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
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
	s.slots[a].name = "A"
	var w_a := Rules.new_item(f, "weapon", 0, 0, "cleric")
	f.inventory[w_a].enhance = 1
	f.members[a].items.weapon = w_a
	check(not f.members[a].has("enhance") and not f.members[b].has("enhance") and f.members[b].items.weapon == "" and s.slots[b].name != "A", "independent nested records")
	s.party = ["cleric", a]
	s.squad_presets[1] = preload("res://scripts/models/roster/squad_presets.gd").capture([b], {})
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
		var restored := _legacy_model()
		restored.restore_state(saved)
		check(restored.state.formations.test.has(b) and restored.state.party == ["cleric",a] and restored.state.squad_presets[1].party == [b], "formation and deployment")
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
	_test_independent_careers()
	_test_career_forms()
	_test_same_template_independent_upgrade()
	_test_equipment_swap_and_ownership()
	_test_training_and_guard()
	_test_serial_gaps_and_corrupt_links()
	_test_real_save_store_roundtrip()
	_test_aptitude_module_bounds()
	_test_aptitude_preview_and_projection()
	_test_aptitude_migration_and_corrupt_saves()
	_test_xp_settlement_and_training_catchup()
	_test_equipment_ledger_contract()
	_test_v12_to_v13_migration_and_validation()
	_test_v13_to_v14_migration_and_validation()
	_test_dormant_branch()
	_benchmark_scales()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _test_independent_careers() -> void:
	var model := Model.new()
	var state: Dictionary = model.state
	var catalog := Rules.Career.catalog()
	var options: Dictionary = model.class_catalog().branch_options
	const Quote = preload("res://scripts/models/roster/career/career_quote.gd")
	for job: String in catalog.classes:
		var ids: Array = Rules.book.roles[job].ids
		var first := Rules.add_individual(state, ids[0])
		var second := Rules.add_individual(state, ids[1])
		var d: Dictionary = state.five_class.members[first]
		var other: Dictionary = state.five_class.members[second].duplicate(true)
		var base: Dictionary = catalog.kits[job]
		for uid: String in [first, second]:
			var member := model.class_recruit_profile(uid)
			check(member.id == base.handler and member.tech == 0 and member.ult == 0
				and model.class_hall_entry(uid).duty == base.name, "both recruits start with the same base skills: " + job)
		d.quality = 1
		check(model.class_recruit_profile(first).tech == 0, "quality alone does not open techniques: " + job)
		d.breaks = 1
		var green := model.class_recruit_profile(first)
		check(model.class_hall_entry(first).skill == base.tech, "green roster shows the shared technique: " + job)
		check(green.tech == 1 and not green.branch_passive and green.ult == 0, "first breakthrough unlocks technique only: " + job)
		d.quality = 2
		d.breaks = 2
		var branches := Rules.Career.branches(job, catalog)
		check(options[job].size() == branches.size(), "all branch previews: " + job)
		for target: String in branches:
			var preview: Dictionary = options[job][branches.find(target)]
			check(preview.duty == catalog.kits[target].name and preview.skill_cues.ult == catalog.kits[target].ult
				and preview.skill_cues.passive == catalog.kits[target].passive, "branch preview matches combat kit: " + target)
			var plan := Quote.propose_change(d, target, catalog, {"target_uid": first, "expected_revision": d.career_revision})
			check(plan.ok, "legal career choice: " + target)
			if not plan.ok: continue
			d.merge(plan.changes, true)
			var projected := model.class_recruit_profile(first)
			check(projected.id == catalog.kits[target].handler and projected.branch_passive and projected.ult == 0
				and model.class_hall_entry(first).duty == catalog.kits[target].name, "roster matches career: " + target)
			check(model.class_hall_entry(first).skill == base.tech, "specialization retains the base technique: " + target)
			d.breaks = 3
			check(model.class_recruit_profile(first).ult == 1, "third breakthrough unlocks the selected ultimate: " + target)
			d.breaks = 2
			check(state.five_class.members[second] == other and model.class_recruit_profile(second).id == base.handler,
				"another member keeps their own career: " + job)


func _form_action(model: Model, uid: String, request: Dictionary) -> void:
	request.target_uid = uid
	request.expected_revision = model.state.five_class.get("progression", {}).get("revision", 0)
	var raw := JSON.stringify(request)
	var before := model.class_visual(uid)
	var quote := model.availability("five_progression", raw)
	check(quote.ok and before == model.class_visual(uid), "quoting a form does not equip it: " + uid)
	var result := model.execute("five_progression", raw)
	check(result.ok, "form action: " + str(request) + " " + result.reason)


func _test_career_forms() -> void:
	var model := Model.new()
	if model.state.camp_hub.has("guide_tasks"): model.state.camp_hub.guide_tasks.skip_all = true
	var config: Dictionary = Rules.Career.DATA.data
	var visuals := {}
	var names := {}
	var cast := Race.catalog()
	var selected := {}
	for job: String in config.classes:
		var origins: Array = Rules.book.roles[job].ids
		var uid := Rules.add_individual(model.state, origins.back())
		var peer := Rules.add_individual(model.state, origins.front())
		var slot: Dictionary = model.state.slots[uid].duplicate(true)
		var member: Dictionary = model.state.five_class.members[uid]
		var aptitude: Dictionary = member.aptitude.duplicate()
		var base: String = config.forms[job]
		visuals[base] = true
		names[model.class_label(uid)] = true
		check(model.class_visual(uid) == base and model.class_visual(peer) == base, "shared recruit form: " + job)
		member.quality = 3
		member.breaks = 2
		for row: Dictionary in model.state.roster:
			if row.id == uid: row.level = 41
		model.sync_profiles()
		check(model.class_visual(uid) == base, "quality alone keeps the base form")
		for branch: String in Rules.Career.branches(job, config):
			_form_action(model, uid, {"action":"career", "choice_id":branch})
			var normal: String = config.forms[branch]
			visuals[normal] = true
			names[model.class_label(uid)] = true
			check(model.class_visual(uid) == normal, "branch form: " + branch)
			var original := model.class_recruit_profile(uid)
			var hero := model.hero_of(uid)
			var row := model.member_by_id(uid)
			check(hero.visual_id == normal and hero.name == Rules.Data.visual_name(normal)
				and model.class_label(uid) == hero.name, "branch identity: " + branch)
			check(row.five.member_id == uid and row.five.id == original.id and row.five.aptitude == aptitude
				and model.state.slots[uid] == slot and model.class_visual(peer) == base, "independent member: " + branch)
			check(model.class_appearance(origins.back(), {}).visual == base, "recruit preview stays base")
			check(Setup.Expedition.hero_visual_id(uid, job, model.state.slots, row) == normal
				and model.state.codex.humans.has(normal), "deployment and codex: " + branch)
			selected[uid] = model.class_visual(uid)
		for id: String in origins:
			var preset: Dictionary = Race.RULES.data.builds[id]
			var key: String = preset.branch
			check(cast.heroes[id].visual == config.forms[key] and cast.heroes[id].name == Rules.Data.visual_name(config.forms[key]),
				"race catalog uses the preset career: " + id)
	check(visuals.size() == 15 and names.size() == 15, "15 distinct active form assets and names")
	var profiles := GameCatalogView.character_profiles()
	for job: String in config.classes:
		var routes := Rules.Career.form_tree(job)
		check(routes.size() == 3, "base and two playable branches: " + job)
		for key: String in routes:
			var visual: String = routes[key].visual
			check(GameCatalogView.career_title(key) == Rules.Data.visual_name(visual)
				and GameCatalogView.character_group_id(visual) == job and GameCatalogView.character_group_label(job) == Rules.book.roles[job].name
				and routes[key].tech == Rules.book.heroes[job].skill_cues.tech and profiles.has(visual),
				"form, job and technique agree across the roster and codex: " + key)
	var snap := model.snapshot()
	var state := Save.validate(model.export_state())
	check(not state.is_empty(), "career forms keep the member save valid")
	if state.is_empty(): return
	var restored := Model.new()
	restored.restore_state(state)
	for uid: String in selected:
		var expected: String = selected[uid]
		check(snap.members[uid].hero.visual_id == expected and snap.visual_members[expected] == uid,
			"codex and roster link the owned member")
		check(restored.class_visual(uid) == expected and restored.class_label(uid) == model.class_label(uid),
			"reload derives the same form: " + uid)


func _test_all_25_templates() -> void:
	var model := _legacy_model()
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
		var base: Dictionary = Rules.Career.DATA.data.kits[Rules.job(uid)]
		if base.has("heal_bp"):
			var stats := Setup._stats(unit, "cleric", {})
			check(stats.attack_interval == unit.five.interval and is_equal_approx(stats.heal_base, unit.five.atk * base.heal_bp / 10000.0),
				"healing and interval use the career instead of the recruit source: " + uid)
		check(unit.five.id == base.handler and model.class_hall_entry(uid).duty == Rules.book.heroes[base.handler].duty,
			"recruit source cannot assign a branch: " + uid)
	check(s.roster.size() == 27 and model.class_roster_ids().size() == 25 and model.class_snapshot_ids().size() == 50, "roster vs catalog counts for 25 templates")
	var snap := model.snapshot()
	check(snap.catalog.size() == 25, "snapshot catalog stays 25")
	var all_present := true
	for uid: String in created:
		if not snap.members.has(uid):
			all_present = false
			continue
		var entry := model.class_hall_entry(uid)
		var hero: Dictionary = snap.members[uid].hero
		check(hero.duty == entry.duty and hero.skill == entry.skill, "snapshot matches career: " + uid)
		var origin := Rules.template_id(uid)
		if not snap.members[origin].owned:
			check(snap.members[origin].display_member.five.id == model.class_recruit_profile(uid).id,
				"unowned preview matches career: " + origin)
	check(all_present, "snapshot members includes all 25 new individuals")
	check(not Save.validate(model.export_state()).is_empty(), "25 templates round-trip validate")


func _test_same_template_independent_upgrade() -> void:
	var model := _legacy_model()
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
	var wa := Rules.new_item(f, "weapon", 0, 1, "knight")
	var aa := Rules.new_item(f, "armor", 0, 1, "")
	var ta := Rules.new_item(f, "trinket", 0, 0, "")
	f.inventory[wa].enhance = 4
	f.inventory[aa].enhance = 3
	f.inventory[ta].enhance = 2
	da.items.weapon = wa
	da.items.armor = aa
	da.items.trinket = ta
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
	var model := _legacy_model()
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
	var model := _legacy_model()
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
	var model := _legacy_model()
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
		var restored := _legacy_model()
		restored.restore_state(saved)
		var d := Rules.add_individual(restored.state, "cleric")
		check(Rules.member_serial(d) == 4 and d != b, "gap never reuses removed serial")
		# Force a larger ceiling gap without touching existing records.
		restored.state.five_class.member_serial = 10
		var gap_saved := Save.validate(JSON.parse_string(JSON.stringify(restored.export_state())))
		check(not gap_saved.is_empty(), "large serial gap validates")
		if not gap_saved.is_empty():
			var resumed := _legacy_model()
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
	var base := _legacy_model()
	var legacy := base.export_state()
	legacy.five_class.version = 8
	legacy.five_class.erase("member_serial")
	legacy.five_class.members.rogue.copies = 9
	for row: Dictionary in legacy.five_class.members.values():
		row.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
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
	var model := _legacy_model()
	var s: Dictionary = model.state
	var a := Rules.add_individual(s, "cleric")
	var b := Rules.add_individual(s, "knight")
	s.squad_presets[1] = preload("res://scripts/models/roster/squad_presets.gd").capture([b], {})
	s.formations = {"test": {a: [1, 2], b: [3, 4]}}
	model.sync_profiles()
	var store_v9 := Save.new(v9_path)
	check(store_v9.write(model.export_state()) == OK, "SaveStore writes isolated v9")
	var loaded_v9 := Save.new(v9_path).read()
	check(not loaded_v9.is_empty(), "SaveStore reads isolated v9")
	if not loaded_v9.is_empty():
		check(int(loaded_v9.five_class.member_serial) == 2 and loaded_v9.squad_presets[1].party == [b] and loaded_v9.formations.test.has(a), "disk v9 preserves identity and formation")
		var second_v9 := Save.validate(loaded_v9)
		check(not second_v9.is_empty() and JSON.stringify(second_v9, "", true) == JSON.stringify(loaded_v9, "", true), "disk v9 second validate idempotent")
		var restored := _legacy_model()
		restored.restore_state(loaded_v9)
		check(Rules.member_serial(Rules.add_individual(restored.state, "cleric")) == 3, "disk v9 allocator resumes at 3")
	_cleanup_save_files(v8_path)
	_cleanup_save_files(v9_path)


func _benchmark_scales() -> void:
	print("HW: os=%s cpu=%s cores=%d mem=%s" % [OS.get_name(), OS.get_processor_name(), OS.get_processor_count(), JSON.stringify(OS.get_memory_info())])
	var templates: Array = Rules.book.heroes.keys()
	for target: int in [2, 25, 100, 200]:
		var model := _legacy_model()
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
	var model := _legacy_model()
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
	check(not race_team.is_empty() and race_team.roster.all(func(m: Dictionary) -> bool:
		return m.five.aptitude == {"hp":9,"atk":9,"def":9} and Aptitude.valid(m.five.quality, m.five.aptitude)),
		"race uses identical legal midpoint aptitude without rolling")


func _test_aptitude_migration_and_corrupt_saves() -> void:
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var v8_path := "user://he01_v8_%s.json" % tag
	var v9_path := "user://he01_v9_%s.json" % tag
	var v10_path := "user://he01_v10_%s.json" % tag
	# A: v8 deterministic migration with and without seed.
	var base := _legacy_model()
	var legacy_v8 := base.export_state()
	legacy_v8.seed = 424242
	legacy_v8.five_class.version = 8
	legacy_v8.five_class.erase("member_serial")
	legacy_v8.five_class.clock.day = 88
	for d: Dictionary in legacy_v8.five_class.members.values():
		d.erase("quality")
		d.erase("aptitude")
		d.erase("aptitude_pending")
		d.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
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
	var m9 := _legacy_model()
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
		d.enhance = {"weapon": 0, "armor": 0, "trinket": 0}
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
	var m10 := _legacy_model()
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
	# 1. Retired catch-up helpers keep compatible signatures without extra grants or bench output.
	check(Model.catchup_target_xp([{"level": 40}], 9, 0) == 0, "retired catchup target is 0 without training")
	check(Model.catchup_target_xp([{"level": 40}, {"level": 12}], 9, 1) == 0, "retired catchup target is 0 below camp 10")
	check(Model.catchup_target_xp([{"level": 40}, {"level": 12}], 10, 1) == 0, "retired catchup target is 0 at camp 10")
	check(Model.training_xp_share(0, 1, 50) == {"xp": 0, "remainder": 0}, "retired training share outputs 0 xp")
	check(Model.training_xp_share(40, 3, 65) == {"xp": 0, "remainder": 40}, "retired training share preserves remainder without output")
	check(Model.training_xp_share(42, 0, 50) == {"xp": 0, "remainder": 42}, "zero amount preserves training remainder")
	check(Model.training_xp_share(42, -5, 50) == {"xp": 0, "remainder": 42}, "negative amount preserves training remainder")
	var target_10 := Rules.total_xp(10)
	check(Model.resolve_xp_grant(1, 0, 100, target_10) == {"base": 100, "extra": 0, "total": 100}, "retired catchup adds zero extra")
	check(Model.resolve_xp_grant(1, target_10 - 150, 100, target_10) == {"base": 100, "extra": 0, "total": 100}, "retired catchup ignores gap")
	check(Model.resolve_xp_grant(1, 0, 0, target_10) == {"base": 0, "extra": 0, "total": 0}, "zero base grants zero")
	check(Model.resolve_xp_grant(1, 0, -20, target_10) == {"base": 0, "extra": 0, "total": 0}, "negative base grants zero")

	# 2. First-clear vs repeat reward contract (both keys present, preview pure, return stages included).
	var reward_model := _legacy_model()
	var rs: Dictionary = reward_model.state
	var rf: Dictionary = rs.five_class
	var extra_hero := Rules.add_individual(rs, "cleric")
	rs.party = ["rogue", "cleric", extra_hero]
	var snap_before := reward_model.export_state()
	var preview_first := reward_model.five_reward(0, 1, true, 10, 0)
	check(preview_first.has("xp") and preview_first.has("handbooks"), "first preview has both xp and handbooks keys")
	check(int(preview_first.xp) == 0 and int(preview_first.handbooks) == Rules.first_clear_xp(0, 1), "first preview grants handbooks once without personal xp")
	check(reward_model.export_state() == snap_before, "five_reward preview does not mutate state")
	var paid_first := reward_model.five_victory(0, 1, 0, false)
	check(paid_first.has("xp") and paid_first.has("handbooks"), "first victory has both xp and handbooks keys")
	check(int(paid_first.xp) == 0 and int(paid_first.handbooks) == Rules.first_clear_xp(0, 1), "first victory gives exact table handbooks once regardless of party size")
	check(int(rf.handbooks) == Rules.first_clear_xp(0, 1), "handbooks pool received exact first-clear grant")
	check(int(reward_model.member_by_id("rogue").level) == 1 and int(rf.members["rogue"].xp) == 0, "first clear gives zero personal xp")
	# Return expedition stage first clear (region >= REGIONS_PER_ACT).
	var return_region := Rules.Data.ExpeditionCatalog.REGIONS_PER_ACT
	var paid_return := reward_model.five_victory(return_region, 5, 0, false)
	check(int(paid_return.xp) == 0 and int(paid_return.handbooks) == Rules.first_clear_xp(return_region, 5), "return stage first clear uses return_clear_xp as handbooks")
	check(int(rf.handbooks) == Rules.first_clear_xp(0, 1) + Rules.first_clear_xp(return_region, 5), "return clear handbooks added once")
	# Repeat clear: no personal XP or handbooks.
	var repeat_preview := reward_model.five_reward(0, 1, false, reward_model._utc_day(), 0)
	check(repeat_preview.has("xp") and repeat_preview.has("handbooks") and int(repeat_preview.handbooks) == 0 and int(repeat_preview.xp) == 0, "repeat preview gives neither personal XP nor handbooks")
	var repeat_before := reward_model.export_state()
	var _unused_preview := reward_model.five_reward(0, 1, false, reward_model._utc_day(), 0)
	check(reward_model.export_state() == repeat_before, "repeat preview does not mutate state")
	var paid_repeat := reward_model.five_victory(0, 1, 0, false)
	check(int(paid_repeat.handbooks) == 0 and int(paid_repeat.xp) == int(repeat_preview.xp), "repeat victory matches preview")
	check(int(rf.members["rogue"].xp) == int(paid_repeat.xp) and int(rf.members[extra_hero].xp) == int(paid_repeat.xp), "repeat victory leaves deployed members unchanged")

	var hourly := [500, 500, 2500, 2500, 2500, 2500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500, 12500]
	check(Rules.book.income.handbooks.hourly.size() == hourly.size(), "one handbook rate per region")
	for zone in hourly.size():
		var slot := zone * 5
		var rates := Model.handbook_rates(19, 0, [slot, slot + 4], [5, 5])
		check(rates.teams[0] == hourly[zone] and rates.teams[1] == 0, "assigned region %d, not highest cleared" % zone)
		var mixed_regions := Model.handbook_rates(19, 10, [slot, 0], [5, 5])
		check(mixed_regions.teams[0] == hourly[zone] * 1.5 and mixed_regions.teams[1] == 0, "independent regional rates %d" % zone)
	# 3. Handbook production rates across bands, training levels, specialty stages, empty/unassigned teams.
	check(Model.is_specialty_stage(5) and not Model.is_specialty_stage(4), "stage 5 is specialty, stage 4 is normal")
	var late_normal := Model.handbook_rates(6, 0, [30, 31], [5, 5])
	var late_mixed := Model.handbook_rates(6, 0, [30, 34], [5, 5])
	var late_spec := Model.handbook_rates(6, 0, [34, 34], [5, 5])
	var late_idle := Model.handbook_rates(6, 0, [-1, -1], [0, 0])
	var late_empty := Model.handbook_rates(6, 0, [34, 34], [0, 0])
	var late_t10_normal := Model.handbook_rates(6, 10, [30, 31], [5, 5])
	var late_t10_spec := Model.handbook_rates(6, 10, [34, 34], [5, 5])
	for training in 11:
		var ordinary := Model.handbook_rates(6, training, [30, 31], [5, 5])
		var special := Model.handbook_rates(6, training, [34, 39], [5, 5])
		var mixed := Model.handbook_rates(6, training, [30, 39], [5, 5])
		check(is_equal_approx(special.total, ordinary.total * 1.5) and is_equal_approx(mixed.total, ordinary.total), "specialty scales with training %d" % training)
	var idle := _legacy_model()
	idle.five_victory(0, 1, 0, false)
	var idle_result := idle._credit_production(3600.0)
	check(idle_result.handbooks == 0 and idle_result.xp == 0 and idle.state.five_class.members.rogue.xp == 0, "no idle handbooks")
	var cert := Model.Income.Certificates
	var cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(0)).all[0]
	cert.record(idle.state.five_class, 0, cert.freeze(idle.state.five_class, 0, {"rogue": cell}), 90)
	idle.dispatch(0, 0)
	var active_result := idle._credit_production(3600.0)
	check(active_result.handbooks == 600 + 2 * 12 and active_result.xp == 0 and idle.state.five_class.members.rogue.xp == 0, "idle converts unlocked seats to shared handbooks")
	var mid_normal := Model.handbook_rates(2, 0, [10, 11], [5, 5])
	var early_normal := Model.handbook_rates(0, 0, [0, 1], [5, 5])
	check(late_normal.total == 12500 and late_mixed.total == 12500 and late_spec.total == 18750, "only active squad produces handbooks")
	check(late_idle.total == 0 and late_empty.total == 0, "no global passive handbooks")
	check(late_t10_normal.total == 18750 and late_t10_spec.total == 28125, "training applies to active squad")
	check(mid_normal.total == 2500 and early_normal.total == 500, "regional rates")
	print("HANDBOOK_TABLE early=%d mid=%d late_t0_idle=%d late_t0_norm=%d late_t0_mix=%d late_t0_spec=%d late_t10_norm=%d late_t10_spec=%.1f" % [
		int(early_normal.total), int(mid_normal.total), int(late_idle.total),
		int(late_normal.total), int(late_mixed.total), int(late_spec.total),
		int(late_t10_normal.total), float(late_t10_spec.total),
	])

	# 4. Same template split between active party and legacy training bench: legacy bench readable but produces 0.
	var model := _legacy_model()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	s.camp = 9
	f.buildings.fire = 9
	f.buildings.training = 3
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
	f.clock.bench[bench_a] = 65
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
	model.grant_team_xp(0, 0)
	model.grant_team_xp(0, -10)
	model.grant_team_xp(2, 100)
	check(total_xp_of.call(model, active_c) == before_active and total_xp_of.call(model, bench_a) == before_bench_a and int(f.clock.bench[bench_a]) == 65, "zero/negative/invalid team grant is no-op")
	model.grant_team_xp(0, 10)
	check(total_xp_of.call(model, active_c) == before_active + 10, "active same-template gets exact natural xp without catchup")
	check(total_xp_of.call(model, bench_a) == before_bench_a and int(f.clock.bench[bench_a]) == 65, "legacy training bench does not produce or mutate remainder")
	check(total_xp_of.call(model, bench_b) == before_bench_b, "team 1 legacy bench untouched")
	check(f.members["rogue"].aptitude == apt_snapshot.rogue and int(f.members["rogue"].quality) == qual_snapshot.rogue, "xp never mutates leader aptitude or quality")
	check(f.members[active_c].aptitude == apt_snapshot.active_c and int(f.members[active_c].quality) == qual_snapshot.active_c, "xp never mutates active aptitude or quality")
	check(f.members[bench_a].aptitude == apt_snapshot.bench_a and int(f.members[bench_a].quality) == qual_snapshot.bench_a, "xp never mutates bench aptitude or quality")

	# 5. Cross-day segmentation and SaveStore reload preserve f.handbook_fraction independently.
	var seg_a := _legacy_model()
	var seg_b := _legacy_model()
	for seg_m: Model in [seg_a, seg_b]:
		seg_m.state.cleared = [Rules.Data.stage_id(0, 1)]
		seg_m.state.unlocked = 6
		seg_m.state.party = ["rogue"]
		cert.record(seg_m.state.five_class, 0, cert.freeze(seg_m.state.five_class, 0, {"rogue": cell}), 97)
		seg_m.dispatch(0, 0)
		seg_m.state.five_class.buildings.training = 2
	var start_ts := 86400.0 * 100.0 + 86400.0 - 1800.0
	var totals_whole := seg_a._produce(7200.0, start_ts + 7200.0)
	var totals_p1 := seg_b._produce(1800.0 + 1.5, start_ts + 1800.0 + 1.5)
	var frac_path := "user://he01_frac_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var frac_store := Save.new(frac_path)
	check(frac_store.write(seg_b.export_state()) == OK, "save handbook_fraction mid-chunk")
	var loaded_frac := Save.new(frac_path).read()
	check(not loaded_frac.is_empty(), "load handbook_fraction mid-chunk")
	if not loaded_frac.is_empty():
		var seg_b_reloaded := _legacy_model()
		seg_b_reloaded.restore_state(loaded_frac)
		var totals_p2 := seg_b_reloaded._produce(5400.0 - 1.5, start_ts + 7200.0)
		check(int(seg_a.state.five_class.handbooks) == int(seg_b_reloaded.state.five_class.handbooks), "cross-day segmented + reloaded handbooks match whole")
		check(is_equal_approx(float(seg_a.state.five_class.team_books[0]), float(seg_b_reloaded.state.five_class.team_books[0])), "handbook_fraction matches after reload")
		check(int(totals_whole.handbooks) == int(totals_p1.handbooks) + int(totals_p2.handbooks), "totals.handbooks sums across segments")
		check(totals_whole.xp == 0 and totals_p1.xp == 0 and totals_p2.xp == 0, "whole and segmented production grant zero personal XP")
		check(int(seg_a.state.five_class.handbook_half) == 0 and int(seg_b_reloaded.state.five_class.handbook_half) == 0, "production fraction does not touch handbook_half")
	_cleanup_save_files(frac_path)

	# 6. Capped member stores excess XP without refunding handbooks; Lv 100 overflows 50% into handbooks.
	var cap_model := _legacy_model()
	var cs: Dictionary = cap_model.state
	var cf: Dictionary = cs.five_class
	cs.camp = 10
	cf.buildings.fire = 10
	var capped_id := "cleric"
	var cm := cap_model.member_by_id(capped_id)
	Rules.add_xp(cm, cf.members[capped_id], Rules.total_xp(20), 10)
	cs.party = [capped_id]
	var books_before_cap := int(cf.handbooks)
	cap_model.grant_team_xp(0, 500)
	check(int(cm.level) == 20 and int(cf.members[capped_id].xp) == 500 and int(cf.handbooks) == books_before_cap, "capped member stores natural xp without refunding handbooks")
	cf.members[capped_id].breaks = 4
	Rules.add_xp(cm, cf.members[capped_id], Rules.total_xp(100), 10)
	var books_before_max := int(cf.handbooks)
	cap_model.grant_team_xp(0, 1001)
	check(int(cm.level) == 100 and int(cf.members[capped_id].xp) == 0, "Lv 100 clamps stored xp to 0")
	check(int(cf.handbooks) == books_before_max + 500 and int(cf.handbook_half) == 1, "Lv 100 overflow refunds 50% with half carry")

	# 7. Newcomer 80% boost removed: preview and actual recruit are always Lv 1, 0 XP; existing unaffected.
	var rec_lvl := Rules.recruit_level(cs.roster)
	check(rec_lvl == 1, "recruit_level returns 1 even with Lv 100 leader")
	var draft := Rules.recruit_draft(cs, "knight")
	check(int(draft.member.level) == 1 and int(draft.progress.xp) == 0, "recruit draft is always Lv 1 and 0 XP")
	var cand := cap_model.class_candidate_profile("knight")
	check(int(cand.level) == 1 and int(cand.xp) == 0, "candidate preview is Lv 1 and 0 XP")
	var recruited := Rules.add_individual(cs, "knight")
	var rec_m := cap_model.member_by_id(recruited)
	check(int(rec_m.level) == 1 and int(cf.members[recruited].xp) == 0, "recruited individual starts at Lv 1 and 0 XP")
	check(int(cm.level) == 100, "existing Lv 100 member unaffected by newcomer rule")


func _test_equipment_ledger_contract() -> void:
	const Ledger = preload("res://scripts/models/roster/equipment_ledger.gd")
	var empty_item := {}
	check(Ledger.level(empty_item) == 0, "ledger level of empty item is 0")
	var item := {"slot": "weapon", "style": 0, "q": 0, "job": "rogue"}
	Ledger.initialize(item)
	check(int(item.enhance) == 0 and int(item.paid_gold) == 0 and int(item.paid_material) == 0, "ledger initialize zeroes three fields")
	Ledger.record(item, 300, 48)
	Ledger.record(item, 255, 36)
	var snap: Dictionary = Ledger.refund(item)
	check(int(snap.gold) == 555 and int(snap.material) == 84, "ledger record accumulates actual paid cost")
	snap.gold = 1
	snap.material = 1
	check(int(item.paid_gold) == 555 and int(item.paid_material) == 84, "ledger refund returns detached snapshot")
	check(Ledger.fits({"gold": 0, "material": 0}, Ledger.LIMIT, Ledger.LIMIT), "ledger fits exact limit")
	check(not Ledger.fits({"gold": 1, "material": 0}, Ledger.LIMIT, 0), "ledger rejects gold overflow by 1")
	check(not Ledger.fits({"gold": 0, "material": 1}, 0, Ledger.LIMIT), "ledger rejects material overflow by 1")
	check(not Ledger.fits({"gold": -1, "material": 0}, 0, 0), "ledger rejects negative balance")
	check(not Ledger.fits({"gold": 0, "material": 0}, -1, 0), "ledger rejects negative gold delta")
	var expected_gold := [0, 300, 900, 2100, 4500, 8700, 21300]
	var expected_units := [0, 6, 18, 42, 90, 174, 336]
	var factors := {"weapon": 6, "armor": 3, "trinket": 1}
	for slot: String in Rules.SLOTS:
		for rank: int in 7:
			var comp: Dictionary = Ledger.legacy_slot(slot, rank)
			check(int(comp.gold) == expected_gold[rank] and int(comp.material) == expected_units[rank] * int(factors[slot]),
				"ledger legacy_slot %s rank %d" % [slot, rank])


func _test_v12_to_v13_migration_and_validation() -> void:
	const Ledger = preload("res://scripts/models/roster/equipment_ledger.gd")
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var v12_path := "user://he01_v12_%s.json" % tag
	var ovf_path := "user://he01_ovf_%s.json" % tag

	# 1. Fresh v14 members have no enhance slot; new_item initializes enhance=0 without paid_*.
	var model := _legacy_model()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	check(int(f.version) == 15 and Rules.VERSION == 15, "five_class VERSION is 15")
	for uid: String in f.members:
		check(not f.members[uid].has("enhance"), "fresh v14 member has no enhance slot " + uid)
	var a := Rules.add_individual(s, "rogue")
	var b := Rules.add_individual(s, "rogue")
	var wa := Rules.new_item(f, "weapon", 0, 1, "rogue")
	var gift_w := Rules.new_item(f, "weapon", 1, 0, "rogue")
	f.inventory[gift_w].gift = true
	f.inventory[gift_w].locked = true
	check(int(f.inventory[wa].enhance) == 0 and not f.inventory[wa].has("paid_gold") and not f.inventory[wa].has("paid_material"), "new_item initializes v14 fields without paid_*")
	f.inventory[wa].enhance = 4
	f.members[a].items.weapon = wa
	model.sync_profiles()
	var pa_with: Dictionary = model.member_by_id(a).five
	var pb_empty: Dictionary = model.member_by_id(b).five
	check(int(pa_with.wl) == 4 and int(pb_empty.wl) == 0 and int(pa_with.atk) >= int(pb_empty.atk), "profile reads weapon enhance from item")
	# Move the exact same weapon from a to b; bonus follows the item.
	f.members[a].items.weapon = ""
	f.members[b].items.weapon = wa
	model.sync_profiles()
	var pa_after: Dictionary = model.member_by_id(a).five
	var pb_after: Dictionary = model.member_by_id(b).five
	check(int(pa_after.wl) == 0 and int(pb_after.wl) == 4, "enhance bonus moves with equipped item across same template")

	# 2. Realistic v12 save migration via SaveStore (occupied + empty slots, gift, injected v13 fields, v12 resources).
	var v12 := model.export_state()
	v12.gold = 5000
	v12.materials.iron = 100
	v12.materials.hide = 50
	v12.materials.dust = 20
	v12.five_class.version = 12
	v12.five_class.erase("equipment")
	v12.five_class.aptitude_tickets = 13
	v12.five_class.promotion_stones = 7
	v12.five_class.handbooks = 420
	v12.five_class.handbook_half = 1
	v12.five_class.handbook_fraction = 0.5
	v12.five_class.members[a].aptitude_revision = 3
	v12.five_class.members[a].promotion_spent = 1
	v12.five_class.members[a].handbooks_spent = 50
	for r_row: Dictionary in v12.roster:
		if String(r_row.id) == a:
			r_row.level = 2
	var base_apt: Dictionary = v12.five_class.members[a].aptitude.duplicate()
	v12.five_class.members[a].aptitude_pending = {"kind": "manual", "candidate": base_apt.duplicate(), "locks": []}
	# Reconstruct authentic v12 per-member enhance slots (including empty armor/trinket slots).
	for uid: String in v12.five_class.members:
		v12.five_class.members[uid].enhance = {"weapon": 0, "armor": 0, "trinket": 0}
	v12.five_class.members[a].enhance = {"weapon": 4, "armor": 2, "trinket": 6}
	v12.five_class.members[b].enhance = {"weapon": 1, "armor": 0, "trinket": 3}
	# Inject bogus v13 fields on v12 items to ensure they cannot be cashed out.
	v12.five_class.inventory[wa].enhance = 4
	v12.five_class.inventory[wa].paid_gold = 99999
	v12.five_class.inventory[wa].paid_material = 99999
	v12.five_class.inventory[gift_w].enhance = 2
	v12.five_class.inventory[gift_w].paid_gold = 8888
	v12.five_class.inventory[gift_w].paid_material = 8888
	v12.five_class.members[a].items.weapon = wa
	v12.five_class.members[b].items.weapon = ""

	var expected_gold_add := 0
	var expected_mat_add := {"iron": 0, "hide": 0, "dust": 0}
	for uid: String in v12.five_class.members:
		for slot: String in Rules.SLOTS:
			var r := int(v12.five_class.members[uid].enhance[slot])
			var comp: Dictionary = Ledger.legacy_slot(slot, r)
			var raw_key: String = Rules.book.materials.slots[slot]
			expected_gold_add += int(comp.gold)
			expected_mat_add[raw_key] = int(expected_mat_add[raw_key]) + int(comp.material)

	var v12_out := FileAccess.open(v12_path, FileAccess.WRITE)
	check(v12_out != null, "open isolated v12 save for write")
	if v12_out != null:
		v12_out.store_string(JSON.stringify(v12))
		v12_out.close()
		var loaded := Save.new(v12_path).read()
		check(not loaded.is_empty(), "SaveStore reads and migrates v12 to v15")
		if not loaded.is_empty():
			check(int(loaded.five_class.version) == 15, "v12 migrated to version 15")
			check(int(loaded.gold) == 5000 + expected_gold_add, "v12 one-time gold compensation exact")
			check(int(loaded.materials.iron) == 100 + int(expected_mat_add.iron) and int(loaded.materials.hide) == 50 + int(expected_mat_add.hide) and int(loaded.materials.dust) == 20 + int(expected_mat_add.dust), "v12 one-time material compensation exact including empty slots")
			# Preserve all v12 resources (regression guard for <12 reset bug).
			check(int(loaded.five_class.aptitude_tickets) == 13 and int(loaded.five_class.promotion_stones) == 7, "v12 preserves tickets and promotion stones")
			check(int(loaded.five_class.handbooks) == 420 and int(loaded.five_class.handbook_half) == 1 and is_equal_approx(float(loaded.five_class.handbook_fraction), 0.5), "v12 preserves handbook pool")
			check(int(loaded.five_class.members[a].aptitude_revision) == 3 and int(loaded.five_class.members[a].promotion_spent) == 1 and int(loaded.five_class.members[a].handbooks_spent) == 50, "v12 preserves member revision and spent ledgers")
			check(not loaded.five_class.members[a].aptitude_pending.is_empty(), "v12 preserves aptitude_pending")
			# No legacy enhance slot left on any member.
			for uid: String in loaded.five_class.members:
				check(not loaded.five_class.members[uid].has("enhance"), "migrated v14 member has no enhance slot " + uid)
			# All items initialized to +0 without paid_*, injected fields discarded, quality mapped once (1->2, 0->0), metadata preserved.
			var rwa: Dictionary = loaded.five_class.inventory[wa]
			var rgw: Dictionary = loaded.five_class.inventory[gift_w]
			check(int(rwa.enhance) == 0 and not rwa.has("paid_gold") and not rwa.has("paid_material") and int(rwa.q) == 2, "v12 injected fields reset on wa and q mapped 1->2")
			check(int(rgw.enhance) == 0 and not rgw.has("paid_gold") and not rgw.has("paid_material") and bool(rgw.gift) and bool(rgw.locked) and int(rgw.style) == 1 and int(rgw.q) == 0, "v12 gift metadata preserved and injected fields reset")
			check(loaded.five_class.equipment == Rules.empty_equipment(), "v12 initializes empty v14 equipment wallet and legacy_paid")
			check(String(loaded.five_class.members[a].items.weapon) == wa, "v12 preserves equipped weapon ref")
			# Repeated read/validate never refunds twice or re-maps quality.
			var second := Save.validate(JSON.parse_string(JSON.stringify(loaded)))
			check(not second.is_empty() and int(second.five_class.inventory[wa].q) == 2 and int(second.gold) == int(loaded.gold) and int(second.materials.iron) == int(loaded.materials.iron) and int(second.materials.hide) == int(loaded.materials.hide) and int(second.materials.dust) == int(loaded.materials.dust), "v12->v14 second load is idempotent")

	# 3. Balance cap overflow rejects v12 migration and leaves disk file untouched.
	var ovf_gold := v12.duplicate(true)
	ovf_gold.gold = Rules.BALANCE_CAP - expected_gold_add + 1
	check(Save.validate(ovf_gold).is_empty(), "reject v12 migration on gold overflow")
	var ovf_iron := v12.duplicate(true)
	ovf_iron.materials.iron = Rules.BALANCE_CAP - int(expected_mat_add.iron) + 1
	check(Save.validate(ovf_iron).is_empty(), "reject v12 migration on iron overflow")
	var ovf_out := FileAccess.open(ovf_path, FileAccess.WRITE)
	check(ovf_out != null, "open isolated overflow v12 save")
	if ovf_out != null:
		var raw_text := JSON.stringify(ovf_gold)
		ovf_out.store_string(raw_text)
		ovf_out.close()
		var rejected := Save.new(ovf_path).read()
		check(rejected.is_empty(), "SaveStore rejects overflowing v12 save")
		check(FileAccess.get_file_as_string(ovf_path) == raw_text, "overflowing v12 source file untouched")

	# 4. v13 saves are strictly validated under old rules before migrating to v15.
	var valid_v13 := model.export_state()
	valid_v13.five_class.version = 13
	valid_v13.five_class.erase("equipment")
	var t_item := Rules.new_item(valid_v13.five_class, "trinket", 0, 0, "")
	valid_v13.five_class.inventory[wa].paid_gold = 300
	valid_v13.five_class.inventory[wa].paid_material = 48
	valid_v13.five_class.inventory[gift_w].enhance = 0
	valid_v13.five_class.inventory[gift_w].paid_gold = 0
	valid_v13.five_class.inventory[gift_w].paid_material = 0
	valid_v13.five_class.inventory[t_item].enhance = 2.0
	valid_v13.five_class.inventory[t_item].paid_gold = 300.0
	valid_v13.five_class.inventory[t_item].paid_material = 8.0
	var norm := Save.validate(JSON.parse_string(JSON.stringify(valid_v13)))
	if not norm.is_empty():
		var later := norm.duplicate(true)
		later.five_class.inventory[t_item].enhance = 3
		var after := Save.validate(JSON.parse_string(JSON.stringify(later)))
		check(not after.is_empty() and after.five_class.legacy_equipment_origin[t_item] == {"q": 0, "enhance": 2}, "later enhancement cannot change original basis")
	check(not norm.is_empty() and int(norm.five_class.version) == 15 and typeof(norm.five_class.inventory[t_item].enhance) == TYPE_INT and not norm.five_class.inventory[t_item].has("paid_gold") and int(norm.five_class.equipment.legacy_paid[t_item].gold) == 300 and int(norm.five_class.equipment.legacy_paid[t_item].material) == 8, "v13 accepts whole JSON floats and archives legacy_paid")

	var bad_cases := [
		["missing_enhance", func(d: Dictionary) -> void: d.five_class.inventory[wa].erase("enhance")],
		["missing_paid_gold", func(d: Dictionary) -> void: d.five_class.inventory[wa].erase("paid_gold")],
		["missing_paid_material", func(d: Dictionary) -> void: d.five_class.inventory[wa].erase("paid_material")],
		["enhance_bool", func(d: Dictionary) -> void: d.five_class.inventory[wa].enhance = true],
		["enhance_string", func(d: Dictionary) -> void: d.five_class.inventory[wa].enhance = "1"],
		["paid_gold_bool", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_gold = false],
		["paid_material_string", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_material = "0"],
		["enhance_negative", func(d: Dictionary) -> void: d.five_class.inventory[wa].enhance = -1],
		["paid_gold_negative", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_gold = -1],
		["paid_material_negative", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_material = -1],
		["enhance_fraction", func(d: Dictionary) -> void: d.five_class.inventory[wa].enhance = 1.5],
		["paid_gold_fraction", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_gold = 10.5],
		["paid_material_fraction", func(d: Dictionary) -> void: d.five_class.inventory[wa].paid_material = 2.5],
		["q_over_v13_cap", func(d: Dictionary) -> void: d.five_class.inventory[wa].q = 3],
		["enhance_over_quality_cap", func(d: Dictionary) -> void: d.five_class.inventory[wa].enhance = 5],
		["paid_gold_over_cap", func(d: Dictionary) -> void:
			var it: Dictionary = d.five_class.inventory[wa]
			it.paid_gold = int(Rules.item_cost_cap(it).gold) + 1],
		["paid_material_over_cap", func(d: Dictionary) -> void:
			var it: Dictionary = d.five_class.inventory[wa]
			it.paid_material = int(Rules.item_cost_cap(it).material) + 1],
		["trinket_uses_weapon_factor", func(d: Dictionary) -> void:
			d.five_class.inventory[t_item].paid_material = 27],
		["gift_q0_nonzero_gold", func(d: Dictionary) -> void:
			d.five_class.inventory[gift_w].paid_gold = 1],
		["gift_q0_nonzero_material", func(d: Dictionary) -> void:
			d.five_class.inventory[gift_w].paid_material = 1],
		["legacy_enhance_slot_nonzero", func(d: Dictionary) -> void:
			d.five_class.members[a].enhance = {"weapon": 1, "armor": 0, "trinket": 0}],
		["legacy_enhance_slot_zero", func(d: Dictionary) -> void:
			d.five_class.members[a].enhance = {"weapon": 0, "armor": 0, "trinket": 0}],
	]
	for entry: Array in bad_cases:
		var dirty := valid_v13.duplicate(true)
		(entry[1] as Callable).call(dirty)
		check(Save.validate(dirty).is_empty(), "reject invalid v13 " + String(entry[0]))

	# 5. Cross-version v11 save still migrates cleanly to v15.
	var v11 := v12.duplicate(true)
	v11.five_class.version = 11
	v11.five_class.erase("aptitude_tickets")
	v11.five_class.erase("promotion_stones")
	for row: Dictionary in v11.five_class.members.values():
		row.erase("aptitude_revision")
		row.erase("promotion_spent")
	var migrated_v11 := Save.validate(v11)
	check(not migrated_v11.is_empty() and int(migrated_v11.five_class.version) == 15 and int(migrated_v11.five_class.aptitude_tickets) == 0 and int(migrated_v11.five_class.handbooks) == 420, "v11 migrates cleanly to v15")

	_cleanup_save_files(v12_path)
	_cleanup_save_files(ovf_path)


func _test_v13_to_v14_migration_and_validation() -> void:
	const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
	const Ledger = preload("res://scripts/models/roster/equipment_ledger.gd")
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var v13_path := "user://he01_v13_%s.json" % tag
	var bad_v13_path := "user://he01_bad_v13_%s.json" % tag

	# 1. Pre-five_class upgrade_legacy converts quality once and keeps +4 rank progress.
	var pre_fc := Rules.Data.starting_state()
	pre_fc.roster = [Rules.member("rogue", 10)]
	pre_fc.roster[0].gear = 6
	pre_fc.party = ["rogue"]
	var upgraded := Rules.upgrade_legacy(pre_fc)
	var u_uid: String = upgraded.five_class.members[upgraded.roster[0].id].items.weapon
	var u_item: Dictionary = upgraded.five_class.inventory[u_uid]
	check(int(upgraded.five_class.version) == 15 and int(u_item.q) == 2 and int(u_item.enhance) == 4 and not u_item.has("paid_gold") and not u_item.has("paid_material"), "upgrade_legacy maps old q=1->2 once and keeps +4")
	var u_reloaded := Save.validate(JSON.parse_string(JSON.stringify(upgraded)))
	check(not u_reloaded.is_empty() and int(u_reloaded.five_class.inventory[u_uid].q) == 2 and int(u_reloaded.five_class.inventory[u_uid].enhance) == 4, "upgrade_legacy reload does not re-map quality")

	# 2. Rules.profile reads EquipmentRules.stats across q=0..4, rank=0..10 without consuming RNG.
	var model := _legacy_model()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var m_id := Rules.add_individual(s, "rogue")
	var w_gold := Rules.new_item(f, "weapon", 0, 4, "rogue")
	var a_purple := Rules.new_item(f, "armor", 0, 3, "")
	var t_green := Rules.new_item(f, "trinket", 1, 1, "")
	f.inventory[w_gold].enhance = 10
	f.inventory[a_purple].enhance = 7
	f.inventory[t_green].enhance = 5
	f.members[m_id].items = {"weapon": w_gold, "armor": a_purple, "trinket": t_green}
	seed(970101)
	var expected_rand := randi()
	seed(970101)
	var prof := Rules.profile(model.member_by_id(m_id), f)
	check(randi() == expected_rand, "v14 profile does not perturb RNG")
	var t_stats := EquipmentRules.stats("trinket", 1, 5)
	check(int(prof.wl) == 10 and int(prof.al) == 7 and is_equal_approx(float(prof.ti), float(t_stats.ti)), "v14 profile applies EquipmentRules stats for q=0..4 and +10")
	# Cleric trinket style 1 interval rule stays guarded by core_switch.
	var c_prof_base := Rules.profile(model.member_by_id("cleric"), f)
	check(int(c_prof_base.wl) == 0 and int(c_prof_base.al) == 0 and float(c_prof_base.ti) == 0.0, "empty slots yield zero stats")

	# 3. v13 -> v14 realistic SaveStore migration preserving legacy_paid and mapping q 0/1/2 -> 0/2/3.
	var m13 := _legacy_model()
	var s13: Dictionary = m13.state
	var f13: Dictionary = s13.five_class
	var w_white := Rules.new_item(f13, "weapon", 0, 0, "rogue")
	var w_blue := Rules.new_item(f13, "weapon", 1, 1, "rogue")
	var a_purp := Rules.new_item(f13, "armor", 2, 2, "")
	var t_gift := Rules.new_item(f13, "trinket", 0, 0, "")
	var v13 := m13.export_state()
	v13.five_class.version = 13
	v13.five_class.erase("equipment")
	v13.five_class.inventory[w_white].merge({"enhance": 2, "paid_gold": 900, "paid_material": 156, "locked": true}, true)
	v13.five_class.inventory[w_blue].merge({"enhance": 4, "paid_gold": 3600, "paid_material": 384}, true)
	v13.five_class.inventory[a_purp].merge({"enhance": 6, "paid_gold": 12000, "paid_material": 864}, true)
	v13.five_class.inventory[t_gift].merge({"enhance": 0, "paid_gold": 0, "paid_material": 0, "gift": true, "locked": true}, true)
	v13.five_class.members["rogue"].items.weapon = w_blue
	v13.five_class.members["cleric"].items.armor = a_purp
	var v13_source_copy := v13.duplicate(true)

	# Output three-basis comparison evidence for migrated v13 items (no online payout).
	for item_uid: String in [w_white, w_blue, a_purp]:
		var old_it: Dictionary = v13.five_class.inventory[item_uid]
		var old_q := int(old_it.q)
		var new_q := EquipmentRules.legacy_q(old_q)
		var rank := int(old_it.enhance)
		var slot := String(old_it.slot)
		var e_ref := EquipmentRules.refund(slot, new_q, rank)
		var l_slot := Ledger.legacy_slot(slot, rank)
		print("LEGACY_COMPARE uid=%s slot=%s old_q=%d new_q=%d rank=%d recorded=%d/%d e_refund=%d/%d/p%d/g%d old_slot=%d/%d" % [
			item_uid, slot, old_q, new_q, rank,
			int(old_it.paid_gold), int(old_it.paid_material),
			int(e_ref.gold), int(e_ref.material), int(e_ref.purple), int(e_ref.gold_mat),
			int(l_slot.gold), int(l_slot.material),
		])

	var v13_out := FileAccess.open(v13_path, FileAccess.WRITE)
	check(v13_out != null, "open isolated v13 save")
	if v13_out != null:
		v13_out.store_string(JSON.stringify(v13))
		v13_out.close()
		var loaded := Save.new(v13_path).read()
		check(not loaded.is_empty() and int(loaded.five_class.version) == 15, "SaveStore migrates v13 to v15")
		check(v13 == v13_source_copy, "migration never mutates source dict")
		if not loaded.is_empty():
			var lf: Dictionary = loaded.five_class
			check(int(lf.inventory[w_white].q) == 0 and int(lf.inventory[w_white].enhance) == 2 and bool(lf.inventory[w_white].locked), "v13 white stays 0 with enhance and lock")
			check(int(lf.inventory[w_blue].q) == 2 and int(lf.inventory[w_blue].enhance) == 4, "v13 blue maps 1->2 keeping +4")
			check(int(lf.inventory[a_purp].q) == 3 and int(lf.inventory[a_purp].enhance) == 6, "v13 purple maps 2->3 keeping +6")
			check(int(lf.inventory[t_gift].q) == 0 and bool(lf.inventory[t_gift].gift), "v13 gift stays q=0")
			check(lf.equipment.wallet == {"purple": 0, "gold_mat": 0, "stone": 0}, "v13->v14 initializes zero wallet")
			check(lf.equipment.legacy_paid.size() == 3 and not lf.equipment.legacy_paid.has(t_gift), "only nonzero paid items enter legacy_paid")
			check(lf.equipment.legacy_paid[w_blue] == {"gold": 3600, "material": 384, "slot": "weapon"}, "legacy_paid entry preserves gold/material/slot")
			check(not lf.inventory[w_blue].has("paid_gold") and not lf.inventory[w_blue].has("paid_material"), "v14 items drop paid_* fields")
			# Repeated validate is idempotent and does not consume RNG.
			seed(970102)
			var val_rand := randi()
			seed(970102)
			var reloaded := Save.validate(JSON.parse_string(JSON.stringify(loaded)))
			check(randi() == val_rand, "v14 validate does not perturb RNG")
			check(not reloaded.is_empty() and int(reloaded.five_class.inventory[w_blue].q) == 2 and int(reloaded.five_class.inventory[a_purp].q) == 3, "v14 reload never double-maps quality")
			# Removing an item keeps legacy_paid receipt intact and UID is never reused.
			var kept_copy := loaded.duplicate(true)
			kept_copy.five_class.members["rogue"].items.weapon = ""
			kept_copy.five_class.inventory.erase(w_blue)
			var kept_ok := Save.validate(JSON.parse_string(JSON.stringify(kept_copy)))
			check(not kept_ok.is_empty() and kept_ok.five_class.equipment.legacy_paid.has(w_blue), "legacy_paid survives item removal")
			var next_uid := Rules.new_item(kept_ok.five_class, "weapon", 0, 0, "rogue")
			check(next_uid != w_blue and int(next_uid) > int(a_purp), "removed item UID is never reused")

	# 4. Corrupt v13 disk file is rejected atomically and left untouched.
	var bad_v13 := v13.duplicate(true)
	bad_v13.five_class.inventory[w_blue].paid_gold = 999999
	var bad_text := JSON.stringify(bad_v13)
	var bad_out := FileAccess.open(bad_v13_path, FileAccess.WRITE)
	if bad_out != null:
		bad_out.store_string(bad_text)
		bad_out.close()
		check(Save.new(bad_v13_path).read().is_empty(), "SaveStore rejects invalid v13")
		check(FileAccess.get_file_as_string(bad_v13_path) == bad_text, "invalid v13 file untouched")

	# 5. v14 validation bounds and whole-float normalization.
	var base_v14 := model.export_state()
	var valid_lp := base_v14.duplicate(true)
	valid_lp.five_class.equipment.wallet = {"purple": 10.0, "gold_mat": 1.0, "stone": float(Rules.BALANCE_CAP)}
	valid_lp.five_class.equipment.legacy_paid[w_gold] = {"gold": 150.0, "material": 24.0, "slot": "weapon"}
	var lp_norm := Save.validate(JSON.parse_string(JSON.stringify(valid_lp)))
	check(not lp_norm.is_empty() and typeof(lp_norm.five_class.equipment.wallet.purple) == TYPE_INT and int(lp_norm.five_class.equipment.wallet.stone) == Rules.BALANCE_CAP and typeof(lp_norm.five_class.equipment.legacy_paid[w_gold].gold) == TYPE_INT, "v14 normalizes wallet and legacy_paid whole floats up to 1e12")

	var v14_bad_cases := [
		["item_paid_gold_present", func(d: Dictionary) -> void: d.five_class.inventory[w_gold].paid_gold = 0],
		["item_paid_material_present", func(d: Dictionary) -> void: d.five_class.inventory[w_gold].paid_material = 0],
		["item_q_negative", func(d: Dictionary) -> void: d.five_class.inventory[w_gold].q = -1],
		["item_q_5", func(d: Dictionary) -> void: d.five_class.inventory[w_gold].q = 5],
		["item_enhance_11", func(d: Dictionary) -> void: d.five_class.inventory[w_gold].enhance = 11],
		["equipment_missing", func(d: Dictionary) -> void: d.five_class.erase("equipment")],
		["equipment_extra_key", func(d: Dictionary) -> void: d.five_class.equipment.series = {}],
		["wallet_missing_key", func(d: Dictionary) -> void: d.five_class.equipment.wallet.erase("stone")],
		["wallet_extra_key", func(d: Dictionary) -> void: d.five_class.equipment.wallet.gold = 0],
		["wallet_negative", func(d: Dictionary) -> void: d.five_class.equipment.wallet.purple = -1],
		["wallet_fraction", func(d: Dictionary) -> void: d.five_class.equipment.wallet.purple = 1.5],
		["wallet_over_cap", func(d: Dictionary) -> void: d.five_class.equipment.wallet.gold_mat = Rules.BALANCE_CAP + 1],
		["wallet_bool", func(d: Dictionary) -> void: d.five_class.equipment.wallet.stone = true],
		["legacy_paid_leading_zero", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid["01"] = {"gold": 1, "material": 0, "slot": "weapon"}],
		["legacy_paid_future_uid", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid["999"] = {"gold": 1, "material": 0, "slot": "weapon"}],
		["legacy_paid_bad_slot", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid[w_gold] = {"gold": 1, "material": 0, "slot": "ring"}],
		["legacy_paid_zero_both", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid[w_gold] = {"gold": 0, "material": 0, "slot": "weapon"}],
		["legacy_paid_extra_key", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid[w_gold] = {"gold": 1, "material": 0, "slot": "weapon", "q": 1}],
		["legacy_paid_negative", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid[w_gold] = {"gold": -1, "material": 0, "slot": "weapon"}],
		["legacy_paid_over_cap", func(d: Dictionary) -> void: d.five_class.equipment.legacy_paid[w_gold] = {"gold": Rules.BALANCE_CAP + 1, "material": 0, "slot": "weapon"}],
	]
	for entry: Array in v14_bad_cases:
		var dirty := base_v14.duplicate(true)
		(entry[1] as Callable).call(dirty)
		check(Save.validate(dirty).is_empty(), "reject invalid v14 " + String(entry[0]))

	_cleanup_save_files(v13_path)
	_cleanup_save_files(bad_v13_path)


func _test_dormant_branch() -> void:
	var raw := _legacy_model().export_state()
	raw.five_class.version = 14
	var old: Dictionary = raw.five_class.members.rogue
	old.merge({"branch_id": "rogue.a", "has_specialized": true, "free_respec_used": true,
		"career_revision": 7, "quality": 2, "talent_ranks": {"rogue.force0": 3}}, true)
	var migrated := Save.validate(JSON.parse_string(JSON.stringify(raw)))
	check(not migrated.is_empty(), "v14 branch migrates")
	if migrated.is_empty():
		return
	var f: Dictionary = migrated.five_class
	var hero: Dictionary = f.members.rogue
	check(f.version == 15 and hero.talent_ranks.is_empty() and hero.branch_id == "rogue.a"
		and hero.has_specialized and hero.free_respec_used and hero.career_revision == 7, "preserve old specialization")
	var catalog := Rules.Career.catalog()
	check(Rules.Career.project(hero, catalog).branch_id == "", "old branch dormant")
	hero.breaks = 2
	check(Rules.Career.project(hero, catalog).branch_id == "rogue.a", "branch reactivates after second breakthrough")
