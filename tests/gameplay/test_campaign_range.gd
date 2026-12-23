extends SceneTree
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")

func _initialize() -> void:
	var state := Setup.Five.fresh()
	var party := ["knight", "cleric", "mage", "s11", "ranger"]
	var roster := []
	for id in party:
		var m := Setup.Five.member(id, 1)
		m.five = Setup.Five.profile(m, state.five_class)
		roster.append(m)
	var cells := Expedition.resolve_placements(Expedition.map_of(8), party, roster, state.slots)
	var tmp = cells.s11
	cells.s11 = cells.cleric
	cells.cleric = tmp
	var errors := 0
	var setup := Setup.build(8, party, roster, 1, cells, state.slots, {})
	for w in setup.waves.size():
		var sim := Sim.new()
		if not sim.start_wave(setup,w).is_empty():
			quit(1)
			return
		for tick in 217:
			sim.step()
		for e in sim._events:
			if e.get("target_id") == "p1" and e.get("type") == "damage" and e.get("kind") == "enemy_skill":
				push_error("Stage 9 wave %d hit the rear priest during opening" % (w+1))
				errors += 1
		if w == 0:
			errors += _boundaries(sim)
	print("Stage 9 range failures: ", errors)
	quit(int(errors > 0))


func _boundaries(sim: Sim) -> int:
	var bomber: Dictionary
	for u in sim._units:
		if u.get("ability") == "bomber":
			bomber = u
		if u.team == "red":
			u.position = Vector2(12, 0)
	var front: Dictionary = sim._units_by_id.p0
	var priest: Dictionary = sim._units_by_id.p1
	var skills = sim._monster_skills
	var hits := []
	bomber.position = Vector2.ZERO
	bomber.skill_due = 300
	skills.step([bomber], 300, hits)
	if bomber.has("skill_start"): return 1
	front.position = Vector2(4, 0)
	skills.step([bomber], 301, hits)
	if not bomber.has("skill_start"): return 1
	front.position = Vector2(6, 0)
	skills.step([bomber], 337, hits)
	if not hits.is_empty(): return 1
	front.position = Vector2(4, 0)
	priest.position = Vector2(5, 0)
	skills.step([bomber], 800, hits)
	skills.step([bomber], 836, hits)
	if hits.size() != 2 or hits[0].target_id != front.id or hits[1].target_id != priest.id: return 1
	return int(not is_equal_approx(hits[1].amount, bomber.damage * 0.85))
