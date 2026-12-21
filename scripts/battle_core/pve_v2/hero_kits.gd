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


func passive(unit: Dictionary) -> bool:
	if progression and profiles.has(unit.id) and profiles[unit.id].has("branch_passive"):
		return profiles[unit.id].branch_passive
	return super.passive(unit)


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
	match profiles[unit.id].id:
		"cleric":
			if passive(unit):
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
	var key: String = profiles[unit.id].id
	if key in ["s8", "cleric4"] and slot == "tech": patient = guard(unit)
	if key == "knight" or key == "knight4": patient = unit
	if slot == "tech": unit.cooldowns.tech = actors[unit.id].skill_at
	sim.effects._notify(sim, "cast", unit.id, patient.id, slot, 100 if slot == "ult" else 0)


func cast_tech(unit: Dictionary, target: Dictionary, friends: Array) -> void:
	var profile: Dictionary = profiles[unit.id]
	if profile.has("cast_haste"):
		var actor: Dictionary = actors[unit.id]
		actor.skill_at = now + roundi((actor.skill_at - now) * (1.0 - profile.cast_haste))
	if profile.has("cast_energy"):
		unit.energy = minf(100, unit.energy + profile.cast_energy)
	if profile.has("double_cast") or profile.has("area_cast"):
		_special_tech(unit, target, friends, profile)
		return
	_announce(unit, target, friends, "tech")
	if profiles[unit.id].id == "cleric5":
		var amount: float = unit.damage * rate(unit, "tech") * 0.005 * _focus_bonus(unit, friends[0])
		if profiles[unit.id].paths[0] == 1: amount *= 1.12
		if heal(unit, friends[0], amount) > 0 and profiles[unit.id].weapon == 0:
			shield(unit, friends[0], unit.damage * 0.3, 3, "weapon")
		return
	super.cast_tech(unit, target, friends)


func _special_tech(unit: Dictionary, target: Dictionary, friends: Array, profile: Dictionary) -> void:
	var dual := profile.has("double_cast")
	var factor := float(profile.get("double_cast", profile.get("area_cast", 0)))
	var recipients := friends.slice(0, 3)
	if profile.job == "knight" and dual:
		recipients = [unit]
	elif profile.job == "cleric" and dual:
		recipients = [friends[0], friends[0]]
	elif profile.job not in ["knight", "cleric"]:
		recipients = [target, target] if dual else [target] + neighbors(target, 2)
	unit.cooldowns.tech = actors[unit.id].skill_at
	var sim: RefCounted = owner_ref.get_ref()
	sim.effects._notify(sim, "cast", unit.id, recipients[0].id, "tech", 0)
	for i in recipients.size():
		var patient: Dictionary = recipients[i]
		match profile.job:
			"cleric": heal(unit, patient, unit.damage * factor)
			"knight": shield(unit, patient, unit.damage * factor * (2 if dual else 1), 4, "tech")
			_: strike(unit, patient, factor * 100, "tech" if i == 0 else "splash")
		if profile.has("tech_followup") and (not dual or i == 0):
			var effect: Dictionary = profile.tech_followup
			tag(patient, effect.tag, effect.seconds, effect.amount)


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
