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
	_wave()
	var config := Setup.Five.Career.catalog()
	var state := Setup.Five.fresh()
	for job: String in config.classes:
		for branch: String in config.classes[job].branches:
			for choice: String in ["", "swift", "steady"]:
				_branch(state, job, branch, choice, config.kits[branch].handler)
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


func _branch(state: Dictionary, job: String, branch: String, choice: String, handler: String) -> void:
	var member := Setup.Five.member(job, 20)
	var progress := Setup.Five.development(20)
	progress.merge(Setup.Five.Career.initial(progress, job, job))
	state.five_class.members[job] = progress
	progress.quality = 0
	var white := Setup.Five.profile(member, state.five_class)
	check(white.tech == 0 and white.ult == 0 and not white.branch_passive, branch + " white")
	progress.quality = 1
	var base := Setup.Five.profile(member, state.five_class)
	check(base.tech > 0 and base.ult == 0 and not base.branch_passive, branch + " green")
	progress.quality = 2
	progress.branch_id = branch
	progress.has_specialized = true
	var blue := Setup.Five.profile(member, state.five_class)
	check(blue.id == handler and blue.branch_passive and blue.ult == 0, branch + " blue")
	progress.quality = 3
	var purple := Setup.Five.profile(member, state.five_class)
	check(purple.ult > 0 and purple.tech > blue.tech, branch + " purple")
	progress.quality = 4
	if not choice.is_empty():
		var prefix := branch + "."
		progress.talent_ranks[prefix + "force0"] = 3
		progress.talent_ranks[prefix + "guard0"] = 2
		progress.talent_ranks[prefix + choice] = 1
		progress.talent_ranks[prefix + ("sun" if choice == "swift" else "moon")] = 1
	member.five = Setup.Five.profile(member, state.five_class)
	check(member.five.ult > purple.ult and member.five.tech > purple.tech, branch + " gold")
	var cells := Setup.Expedition.resolve_placements(Setup.Expedition.map_of(0), [job], [member], state.slots)
	var setup := Setup.build(0, [job], [member], 1, cells, state.slots, {})
	var sim := Sim.new()
	check(setup.ok and sim.start_wave(setup, 0).is_empty(), branch + " setup")
	if sim.class_combat == null:
		return
	var kits: RefCounted = sim.class_combat
	var hero: Dictionary = sim._units_by_id.p0
	var foe: Dictionary = sim._units_by_id.e00
	hero.hp *= 0.4
	foe.position = hero.position + Vector2(0.8, 0)
	foe.target_id = hero.id
	kits.actors.p0.skill_at = 0
	var before := float(hero.hp)
	var energy := float(hero.energy)
	kits.tick_skills()
	check(kits.passive(hero) and hero.cooldowns.tech > 0, branch + " tech " + choice)
	if not choice.is_empty():
		var recipient := hero if job in ["cleric", "knight"] else foe
		var followup: Dictionary = member.five.tech_followup
		check(kits.get_tag(recipient, followup.tag) == followup.amount, branch + " special effect")
		if job == "cleric":
			check(hero.hp > before and kits.hits.is_empty(), branch + " pure healing")
		elif job == "knight":
			check(kits.shield_total(hero) > 0, branch + " protection")
		else:
			check(kits.hits.size() == 2 if choice == "swift" else kits.hits.size() in [1, 2, 3], branch + " strikes")
	if choice == "swift":
		check(hero.energy == energy + 10, branch + " core energy")
	elif choice == "steady":
		check(hero.cooldowns.tech == roundi(Setup.Five.book.heroes[handler].cd * 48), branch + " core cooldown")
	kits.actors.p0.energy = 100
	kits.actors.p0.full_at = 0
	kits.now = 181
	hero.hp = hero.max_hp * 0.3
	kits.tick_ults()
	check(kits.actors.p0.energy < 100, branch + " ultimate " + choice)
	for tick in 60:
		sim.step()
	check(foe.hp < foe.max_hp or job in ["cleric", "knight"] or not kits.delayed.is_empty(), branch + " combat")
