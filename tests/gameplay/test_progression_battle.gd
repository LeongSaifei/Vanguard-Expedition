extends SceneTree
## Resolve real campaign hits against a wave-local snapshot, including support and transfer.
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	_nodes()
	_opening()
	_first_region_without_gear()
	_first_fifteen()
	_wave()
	var config := Setup.Five.Career.catalog()
	var state := Setup.Five.fresh()
	for job: String in config.classes:
		for branch: String in config.classes[job].branches:
			_branch(state, job, branch, config.kits[branch].handler)
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _wave() -> void:
	var state := Setup.Five.fresh()
	var party := ["knight", "cleric"]
	var roster := []
	for id: String in party:
		var member := Setup.Five.member(id, 1)
		member.five = Setup.Five.profile(member, state.five_class)
		member.five.gear_effects = {
			"affixes": {"normal": 2500, "skill": 1000, "received": 2000},
			"sets": {"normal": 0, "skill": 0, "received": 0},
		}
		roster.append(member)
	var cells := Setup.Expedition.resolve_placements(Setup.Expedition.map_of(0), party, roster, state.slots)
	var setup := Setup.build(0, party, roster, 1, cells, state.slots, {})
	check(setup.ok, "campaign setup")
	if not setup.ok:
		return
	var sim := Sim.new()
	var errors := sim.start_wave(setup, 0)
	check(errors.is_empty(), str(errors))
	if not errors.is_empty():
		return
	var kits: RefCounted = sim.class_combat
	check(kits.progression, "formal wave activates new rules")
	var tank: Dictionary = sim._units_by_id.p0
	var priest: Dictionary = sim._units_by_id.p1
	var foe: Dictionary = sim._units_by_id.e00
	for unit: Dictionary in [tank, priest, foe]:
		unit.max_hp = 2000.0
		unit.hp = 2000.0
		unit.armor = 100.0
		unit.first_hit_guard = false
	check(not sim._unit_can_attack(priest, foe), "pure healer")
	roster[0].five.gear_effects.affixes.skill = 0
	var hit := {"source_id": tank.id, "target_id": foe.id, "amount": 300.0, "kind": "tech"}
	check(is_equal_approx(sim._damage_amount(hit, foe), 247.5 * 1.1), "frozen skill bonus after armor")
	hit.amount = 100.0
	hit.kind = "dot"
	var total := 0.0
	for index in 3:
		total += sim._damage_amount(hit, foe)
	check(is_equal_approx(total, 195.0 * 1.1), "each tick uses its own armor curve")
	check(kits.actors.p0.hits == 0, "dot skips basic triggers")
	hit.kind = "basic_splash"
	check(is_equal_approx(sim._damage_amount(hit, foe), 65.0 * 1.25), "normal splash")
	hit.amplified = true
	check(is_equal_approx(sim._damage_amount(hit, foe), 65.0), "derived base skips second bonus")
	tank.hp -= 600
	check(is_equal_approx(kits.heal(priest, tank, 100.0), 132.0), "skill and recipient")
	check(is_equal_approx(kits.heal(tank, tank, 100.0), 132.0), "self support")
	priest.position = tank.position + Vector2(0.7, 0)
	priest.damage = 100.0
	priest.heal_base = 1.0
	var before := float(tank.hp)
	sim._healers.heal_after_damage(sim, 0)
	var expected := ceilf(100.0 * priest.kit_profile.basic_heal_bp / 10000.0 * 1.25 * 1.2)
	check(is_equal_approx(tank.hp - before, expected), "attack-based ordinary healing")
	before = tank.hp
	sim._healers.heal_after_damage(sim, 90)
	check(tank.hp > before and tank.hp - before < expected, "saturation retained")
	kits.shield(priest, tank, 100.0, 3, "tech")
	check(is_equal_approx(kits.shield_total(tank), 132.0), "shield amplification")
	kits.shield(priest, priest, 10.0, 3, "tech")
	kits.tag(tank, "share", 4, {"source": priest.id, "fraction": 0.5})
	kits.tag(priest, "share", 4, {"source": tank.id, "fraction": 0.5})
	var incoming := {"source_id": foe.id, "target_id": tank.id, "amount": 100.0, "kind": "melee"}
	check(is_zero_approx(sim._damage_amount(incoming, tank)), "retained half absorbed")
	check(is_equal_approx(kits.shield_total(tank), 99.5), "share before shields")
	var shared: Dictionary = kits.hits.pop_front()
	check(is_equal_approx(sim._damage_amount(shared, priest), 19.3), "shared half bypasses armor")
	check(kits.hits.is_empty(), "no repeated transfer")
	kits.clear_tag(tank, "share")
	kits.shields.clear()
	kits.tag(tank, "stance", 3, 100.0)
	kits.tag(tank, "wall", 3)
	check(is_equal_approx(sim._damage_amount(incoming, tank), 65.0 * 0.70), "additive reduction cap")
	check(kits.hits.size() == 1, "single counter")
	kits.hits.clear()
	kits.tag(tank, "stance", 3, 100.0)
	incoming.kind = "extra"
	sim._damage_amount(incoming, tank)
	check(kits.hits.is_empty(), "counter cannot trigger counter")
	for placement: Dictionary in setup.placements:
		placement.stats.kit_profile.erase("progression_v2")
	check(sim.start_wave(setup, 0).is_empty() and not sim.class_combat.progression, "unmarked wave retains legacy rules")


func _branch(state: Dictionary, job: String, branch: String, handler: String) -> void:
	var member := Setup.Five.member(job, 20)
	var progress := Setup.Five.development(20)
	progress.merge(Setup.Five.Career.initial(progress, job, job))
	state.five_class.members[job] = progress
	progress.breaks = 0
	progress.quality = 4
	var base := Setup.Five.profile(member, state.five_class)
	check(base.tech == 0 and base.ult == 0 and not base.branch_passive, branch + " basic only")
	progress.breaks = 1
	progress.quality = 0
	base = Setup.Five.profile(member, state.five_class)
	check(base.tech == 1 and base.ult == 0 and not base.branch_passive, branch + " tech")
	progress.breaks = 2
	progress.branch_id = branch
	progress.has_specialized = true
	var spec := Setup.Five.profile(member, state.five_class)
	check(spec.id == handler and spec.branch_passive and spec.ult == 0, branch + " passive")
	progress.breaks = 3
	if job == "rogue":
		progress.talent_ranks["rogue.basic.a1"] = 1
	member.five = Setup.Five.profile(member, state.five_class)
	check(member.five.ult == 1 and member.five.tech == 1, branch + " ultimate")
	var description := preload("res://scripts/battle_core/skill_description.gd")
	for slot: String in ["basic", "tech", "passive", "ult"]:
		check(not description.describe(member.five, slot).is_empty(), branch + slot)
	var cells := Setup.Expedition.resolve_placements(Setup.Expedition.map_of(0), [job], [member], state.slots)
	var setup := Setup.build(0, [job], [member], 1, cells, state.slots, {})
	var sim := Sim.new()
	check(setup.ok and sim.start_wave(setup, 0).is_empty(), branch + " setup")
	if sim.class_combat == null:
		return
	var kits: RefCounted = sim.class_combat
	var hero: Dictionary = sim._units_by_id.p0
	var foe: Dictionary = sim._units_by_id.e00
	var base_kit: Dictionary = Setup.Five.book.heroes[job]
	check(kits.rate(hero, "tech") == base_kit.rates.tech[0][0], branch + " base technique")
	check(kits.actors.p0.skill_at == roundi(base_kit.cd * 30.0), branch + " base cooldown")
	check(description.describe(member.five, "tech") == description.describe(base, "tech"), branch + " tech description")
	if job == "cleric":
		check(kits.support_basic(hero, hero, 75) == 75, branch + " common heal")
	else:
		check(kits.basic_pct(hero, foe) == base_kit.basic_pct and kits.hits.is_empty(), branch + " common attack")
	hero.hp *= 0.4
	foe.position = hero.position + Vector2(0.8, 0)
	foe.target_id = hero.id
	kits.actors.p0.skill_at = 0
	if job == "rogue":
		check(hero.get("rogue_mods", {}).get("basic", {}).get("power") == 3, branch + " shared basic")
		var hit := {"source_id": hero.id, "target_id": foe.id, "kind": "melee", "amount":100.0}
		foe.armor = 0
		foe.max_hp = 1000
		foe.hp = 1000
		check(is_equal_approx(sim._damage_amount(hit, foe), base_kit.basic_pct * 1.03), "bonus")
	if job == "rogue": kits.actors.p0.combo = 3
	kits.tick_skills()
	if job == "rogue":
		check(kits.get_tag(foe, "breach") == 12, branch + " keeps combo breach")
		check(hero.cooldowns.tech == (180 if handler == "rogue5" else 300), branch + " passive cooldown")
		var extra := 30 if handler == "s7" else 0
		check(is_equal_approx(kits.hits[0].amount, hero.damage * (135 + extra) / 100.0), branch + " passive damage")
	check(kits.passive(hero) and hero.cooldowns.tech > 0, branch + " tech")
	kits.actors.p0.energy = 100
	kits.actors.p0.full_at = 0
	kits.now = 181
	hero.hp = hero.max_hp * 0.3
	kits.tick_ults()
	check(kits.actors.p0.energy < 100, branch + " ultimate ")
	for tick in 60:
		sim.step()
	check(foe.hp < foe.max_hp or job in ["cleric", "knight"] or not kits.delayed.is_empty(), branch + " combat")


func _first_region_without_gear() -> void:
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var state := model.state
	for index in 3:
		var cells := Setup.Expedition.smart_default_placements(
			Setup.Expedition.map_of(index), state.party, state.roster, state.slots)
		_opening_fight(state, index, cells, true)
	var bad := {"rogue":Vector2i(0, 7), "ranger":Vector2i(2, 3)}
	var run := preload("res://scripts/battle_core/pve_v2/v2_run.gd").new()
	var errors := run.begin(Setup.build(2, state.party, state.roster, 13, bad, state.slots, {}))
	check(errors.is_empty(), "valid exposed backline")
	if not errors.is_empty(): return
	while not run.pump(60, []): pass
	check(run.summary().result == "defeat", "exposed backline can lose stage three")


## Spend only first-clear rewards, no elapsed payouts, gear, scrolls or hire rolls.
func _first_fifteen() -> void:
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var state := model.state
	var cells := {}
	for index in 15:
		cells = Setup.Expedition.resolve_placements(Setup.Expedition.map_of(index), state.party,
			state.roster, state.slots, cells)
		var setup := Setup.build(index, state.party, state.roster, 13, cells, state.slots, {})
		var battle := preload("res://scripts/battle_core/pve_v2/v2_run.gd").new()
		var errors := battle.begin(setup)
		check(errors.is_empty(), "stage %d setup" % (index + 1))
		if not errors.is_empty(): return
		while not battle.pump(60, []): pass
		var result := battle.summary()
		print("Campaign ", index + 1, " ", result.result, " ", result.total_time)
		check(result.result == "victory", "no healer before stage %d reward" % (index + 1))
		if result.result != "victory": return
		var pay := model.five_victory(index / 5, index % 5 + 1, 0, false)
		for uid: String in pay.get("recruits", []):
			check(model.execute("party", uid).ok, "join " + uid)
		if index == 9:
			var plan := model.availability("five_team_study", "break")
			check(plan.ok and plan.changes.size() == 4, "first full breakthrough")
			check(model.execute("five_team_study", "break|" + JSON.stringify(plan)).ok, "break cost")
		if index in [4, 6, 8, 9, 12]:
			var study := model.availability("five_team_study", "0")
			if study.ok:
				check(model.execute("five_team_study", "0|" + JSON.stringify(study)).ok, "study cost")


func _opening() -> void:
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	model.state.camp_hub.guide_tasks.skip_all = true
	var state: Dictionary = model.state
	for stage in 5:
		for member: Dictionary in state.roster:
			if not state.party.has(member.id):
				check(model.execute("party", member.id).ok, "deploy first-clear recruit")
		var cells := Setup.Expedition.smart_default_placements(
			Setup.Expedition.map_of(stage), state.party, state.roster, state.slots)
		_opening_fight(state, stage, cells, true)
		if stage == 4:
			check(state.party.size() == 3, "stage five uses three heroes")
			var exposed := {"rogue":Vector2i(0, 7), "ranger":Vector2i(2, 3), "knight":Vector2i(0, 0)}
			for member: Dictionary in state.roster:
				cells[member.id] = exposed[member.five.job]
			_opening_fight(state, stage, cells, false)
			return
		model.five_victory(0, stage + 1, 0, false)
		if stage == 0:
			var inventory: Dictionary = state.five_class.inventory
			check(inventory.size() == 3, "three starting pieces")
			for uid: String in inventory:
				check(model.execute("five_wear", "rogue@%s@%s" % [inventory[uid].slot, uid]).ok, "wear starting gear")


func _opening_fight(state: Dictionary, stage: int, cells: Dictionary, win: bool) -> void:
	var setup := Setup.build(stage, state.party, state.roster, 7, cells, state.slots, {})
	check(setup.ok, "valid opening deployment")
	if not setup.ok:
		return
	for player: Dictionary in setup.placements:
		var kit: Dictionary = player.stats.kit_profile
		check(kit.quality == 0 and not kit.tech and not kit.ult and not kit.branch_passive, "white basic kit")
	for wave in setup.waves.size():
		var sim := Sim.new()
		var errors := sim.start_wave(setup, wave)
		check(errors.is_empty(), str(errors))
		if not errors.is_empty():
			return
		for hero: Dictionary in sim._units:
			if not hero.has("kit_profile"): continue
			sim.effects.gain(hero, 50)
			check(is_zero_approx(hero.energy), "no energy without ultimate")
		if stage == 4:
			check(sim._units.size() == state.party.size() + 3 and sim._artillery.is_empty(), "turret, two guards and no aura")
		while sim.wave_outcome().is_empty() and sim.active_ticks() < 5400:
			sim.step()
		var seconds := sim.active_ticks() * sim.STEP
		print("opening ", stage + 1, "/", wave + 1, " ", sim.wave_outcome(), " ", seconds, " ", cells)
		check(sim.wave_outcome() == ("clear" if win else "party_dead"), "opening stage %d" % (stage + 1))
		if stage == 4 and win:
			check(seconds >= 35 and seconds <= 55, "turret duration")
			check(sim._units.size() == state.party.size() + 5, "one reinforcing pair")
			_check_volley(sim.drain_events(), state.party.size())


func _check_volley(events: Array, party_size: int) -> void:
	var aim := Vector2.ZERO
	var shots := 0
	var last := -1.0
	var melee := false
	var acted := {}
	for event: Dictionary in events:
		if event.type in ["damage", "heal"] and event.amount > 0:
			acted[event.source_id] = true
		if event.type == "boss_lock":
			aim = event.position
			melee = melee or event.target_id in ["p0", "p2"]
		if event.type == "boss_shell":
			check(event.destination == aim, "locked impact point")
			if shots > 0:
				check(is_equal_approx(event.time - last, 6.0 if shots % 4 == 0 else 0.25), "burst and reload")
			last = event.time
			shots += 1
	check(melee and shots >= 8, "nearest includes melee")
	for index in party_size:
		check(acted.has("p%d" % index), "each white hero damages or heals")


func _nodes() -> void:
	var rogue := preload("res://scripts/battle_core/progression/rogue_talents.gd")
	var core := preload("res://scripts/battle_core/point_circle/five_class_combat.gd").new()
	var hero := {"id":"hero", "team":0, "position":Vector2.ZERO, "hp":40.0, "max_hp":100.0, "damage":100.0}
	var foe := {"id":"enemy", "team":1, "position":Vector2.ONE, "hp":40.0, "max_hp":100.0, "armor":10.0}
	var other := foe.merged({"id":"neighbor"}, true)
	core.units = {"hero": hero, "enemy":foe, "neighbor":other}
	core.profiles.hero = {"id":"rogue", "job":"rogue", "paths":[0,0], "weapon":-1, "branch_passive":false, "ult":0, "tech":0}
	core.actors.hero = {"target":"", "hits":0, "streak":0, "combo":0}
	core.progression = true
	for hit in 3:
		check(core.basic_pct(hero, foe) == (124 if hit == 2 else 100), "basic alone")
	check(core.actors.hero.combo == 0, "no unusable resource")
	check(rogue.DATA.data.nodes.size() == 108, "complete rogue trees")
	for id: String in rogue.DATA.data.nodes:
		var node: Dictionary = rogue.DATA.data.nodes[id]
		var slot: String = node.effects[0].slot
		var kind := "melee" if slot == "basic" else ("tech" if slot == "passive" else slot)
		var entry := {"source_id":"hero", "target_id":"enemy", "amount":100, "kind":kind}
		core.hits.clear()
		core.delayed.clear()
		core.effects.clear()
		core.shields.clear()
		hero.hp = 40.0
		core.actors.hero.hits = 0
		hero.rogue_mods = {}
		var baseline := core.mitigate(entry, foe)
		core.actors.hero.hits = 0
		hero.rogue_mods = rogue.compile_slots(node.effects)
		var result := core.mitigate(entry, foe)
		entry.actual = minf(result, foe.hp)
		core.after_damage(entry, foe, result)
		if id == "rogue.tech.b5":
			core.tag(foe, "breach", 4, 12)
			core.after_damage(entry, foe, result)
			check(core.get_tag(foe, "breach") == 12, "talent preserves combo breach")
		check(result > baseline or not core.hits.is_empty() or not core.delayed.is_empty()
			or not core.effects.is_empty() or core.shield_total(hero) > 0 or hero.hp > 40, id)
