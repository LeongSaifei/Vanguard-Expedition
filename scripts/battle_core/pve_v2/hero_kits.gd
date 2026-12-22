extends "res://scripts/battle_core/point_circle/five_class_combat.gd"
## One instance per campaign wave. The v2 clock owns releases, energy and gear.
var owner_ref: WeakRef


func setup(sim: RefCounted, party: Dictionary) -> void:
	owner_ref = weakref(sim)
	external_clock = true
	for profile: Dictionary in party.values():
		if profile.get("progression_v2", false):
			progression = true
			break
	report_support = _report_support
	terrain = sim._terrain
	for unit: Dictionary in sim._units:
		if unit.get("is_boss", false) or unit.has("boss"):
			bosses[unit.id] = true
	bind_wave(sim._units_by_id, party)
	for id in party:
		units[id].next_release_tick = 0
		actors[id].energy = units[id].energy
		if profiles[id].tech: units[id].cooldowns.tech = actors[id].skill_at


func _report_support(kind: String, source: String, target: String, tag_name: String, amount: float) -> void:
	var sim: RefCounted = owner_ref.get_ref()
	sim.effects._notify(sim, kind, source, target, tag_name, amount)


func advance() -> void:
	terrain = owner_ref.get_ref()._terrain
	before_skills()
	var sim: RefCounted = owner_ref.get_ref()
	sim._flush_skills(sim._tick)
	for id in profiles:
		actors[id].energy = units[id].energy
	tick_skills()


func finish_actions() -> void:
	for id in profiles:
		actors[id].energy = units[id].energy
	tick_ults()
	for id in profiles:
		units[id].energy = actors[id].energy


func gain(_unit: Dictionary) -> void:
	# V2 credits confirmed basic hits in the damage resolver.
	pass


func constrained(unit: Dictionary) -> bool:
	return unit.stunned or super.constrained(unit)


func get_tag(unit: Dictionary, key: String, fallback: Variant = null) -> Variant:
	if key == "silence" and unit.silenced:
		return true
	return super.get_tag(unit, key, fallback)


func reposition(unit: Dictionary, destination: Vector2) -> bool:
	if unit.move_speed <= 0 or not terrain.segment_clear(unit.position, destination):
		return false
	return super.reposition(unit, destination)


func reach(unit: Dictionary) -> Array:
	if profiles[unit.id].job == "cleric":
		return []
	var sim: RefCounted = owner_ref.get_ref()
	return near(unit, false).filter(func(enemy): return sim._unit_can_attack(unit, enemy))


func afflicted(unit: Dictionary) -> bool:
	return super.afflicted(unit) or unit.effects.any(func(e): return e.negative and e.removable)


func cleanse(unit: Dictionary, patient: Dictionary) -> void:
	var sim: RefCounted = owner_ref.get_ref()
	for effect: Dictionary in patient.effects:
		if effect.negative and effect.removable:
			sim.effects._remove(sim, patient, effect, "cleanse")
			if effect.kind == "stun" and passive(unit) and cooldown(unit, "immunity_" + patient.id, 10):
				tag(patient, "immune", 2)
			return
	super.cleanse(unit, patient)


func heal(unit: Dictionary, patient: Dictionary, amount: float, store := false, channel := "skill", amplified := false) -> float:
	var actual := super.heal(unit, patient, amount, store, channel, amplified)
	if actual > 0:
		var sim: RefCounted = owner_ref.get_ref()
		sim._emit(sim._tick, "heal", {"source_id":unit.id, "target_id":patient.id,
			"from":unit.position, "position":patient.position, "amount":actual, "kind":"skill"})
	return actual


func support_basic(unit: Dictionary, patient: Dictionary, potential: float) -> float:
	var actor: Dictionary = actors[unit.id]
	actor.swings += 1
	match base_handler(profiles[unit.id]):
		"cleric":
			if passive(unit) and profiles[unit.id].id == "cleric":
				var excess := maxf(0, potential - (patient.max_hp - patient.hp))
				actor.reserve = minf(unit.damage * 0.8, actor.reserve + excess * 0.5)
		"s10": potential = ceilf(potential * 55.0 / 75.0)
		"cleric3":
			if afflicted(patient): potential = ceilf(potential * 1.2)
		"cleric4":
			if int(actor.swings) % 3 == 0: shield(unit, patient, unit.damage * 0.6, 3, "basic")
		"cleric5": potential = ceilf(potential * 0.95 * 0.35 * _focus_bonus(unit, patient))
	return potential


func _focus_bonus(unit: Dictionary, patient: Dictionary) -> float:
	if passive(unit) and not patient.target_id.is_empty() and units.has(patient.target_id):
		var enemy: Dictionary = units[patient.target_id]
		if enemy.team != patient.team and enemy.hp > 0 and enemy.target_id == patient.id:
			return 1.15
	return 1.0


func _announce(unit: Dictionary, target: Dictionary, friends: Array, slot: String) -> void:
	var sim: RefCounted = owner_ref.get_ref()
	var patient: Dictionary = target if not target.is_empty() else friends[0]
	var key: String = base_handler(profiles[unit.id]) if slot == "tech" else profiles[unit.id].id
	if key in ["s8", "cleric4"] and slot == "tech": patient = guard(unit)
	if key == "knight" or key == "knight4": patient = unit
	if slot == "tech": unit.cooldowns.tech = actors[unit.id].skill_at
	sim.effects._notify(sim, "cast", unit.id, patient.id, slot, 100 if slot == "ult" else 0)


func cast_tech(unit: Dictionary, target: Dictionary, friends: Array) -> void:
	_announce(unit, target, friends, "tech")
	if profiles[unit.id].id == "cleric5":
		var amount: float = unit.damage * rate(unit, "tech") * 0.005 * _focus_bonus(unit, friends[0])
		if profiles[unit.id].paths[0] == 1: amount *= 1.12
		if heal(unit, friends[0], amount) > 0 and profiles[unit.id].weapon == 0:
			shield(unit, friends[0], unit.damage * 0.3, 3, "weapon")
		return
	super.cast_tech(unit, target, friends)
	unit.cooldowns.tech = actors[unit.id].skill_at


func cast_ult(unit: Dictionary, target: Dictionary, friends: Array, options: Array) -> void:
	_announce(unit, target, friends, "ult")
	if profiles[unit.id].id == "cleric5":
		for patient in friends.slice(0, 2):
			heal(unit, patient, unit.damage * rate(unit, "ult") * 0.0065 * _focus_bonus(unit, patient))
		return
	super.cast_ult(unit, target, friends, options)


func project(out: Dictionary) -> void:
	if out.hp <= 0: return
	var unit: Dictionary = units[out.id]
	var amount := shield_total(unit)
	if amount > 0:
		var generic := 0.0
		for effect in unit.effects:
			if effect.kind == "shield": generic += effect.amount
		out.shield = amount + generic
	for key in effects.get(out.id, {}):
		var row: Dictionary = effects[out.id][key]
		if row.end <= now: continue
		if not out.has("statuses"): out.statuses = []
		out.statuses.append({"kind":key, "remaining":row.end - now, "source":out.id, "stacks":1,
			"amount":float(row.value) if row.value is float or row.value is int else 0.0})
