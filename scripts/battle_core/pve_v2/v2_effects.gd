extends RefCounted
## Wave-local skill runtime. Durations, periods and cooldowns are integer simulation ticks.
const Priest = preload("res://scripts/battle_core/pve_v2/priest.gd")
const TIMED := ["stun", "silence", "root", "slow", "haste", "power", "weakness", "dot", "hot", "guard", "shield"]
const HOSTILE := ["stun", "silence", "root", "slow", "weakness", "dot", "push", "pull", "damage", "interrupt", "dispel"]
const INSTANT := ["cleanse", "dispel", "interrupt", "push", "pull", "dash", "heal", "damage", "energy"]
var actors: Array[Dictionary] = []
var active: Array[Dictionary] = []


func bind(units: Array) -> void:
	for unit: Dictionary in units:
		unit["effects"] = []
		unit["cooldowns"] = {}
		unit["base_speed"] = unit.move_speed
		unit["power_factor"] = 1.0
		unit["stunned"] = false
		unit["silenced"] = false
		if unit.has("initial_energy") or unit.has("abilities"):
			unit["energy"] = clampf(float(unit.get("initial_energy", 0)), 0, 100)
			actors.append(unit)
			for skill: Dictionary in unit.get("abilities", []):
				unit.cooldowns[skill.id] = maxi(0, int(skill.get("initial_cd", 0)))


func gain(unit: Dictionary, amount: float) -> void:
	var kit: Dictionary = unit.get("kit_profile", {})
	if kit.has("branch_passive") and not kit.ult:
		return
	if unit.has("energy") and unit.hp > 0:
		unit.energy = clampf(unit.energy + amount, 0, 100)


func _notify(sim: RefCounted, kind: String, src: String, dst: String, tag: String, amount := 0.0) -> void:
	sim._emit(sim._tick, kind, {"source_id":src, "target_id":dst, "kind":tag, "amount":amount})


func _interrupt(sim: RefCounted, source: Dictionary, unit: Dictionary) -> void:
	if unit.phase != "windup":
		return
	unit.phase = "cooldown"
	unit.attack_target_locked = false
	unit.target_id = ""
	unit.release_tick = -1
	unit.retarget_tick = sim._tick
	unit.next_release_tick = maxi(unit.next_release_tick, sim._tick + unit.windup_ticks + 1)
	_notify(sim, "interrupt", source.id, unit.id, "windup")


func _refresh(unit: Dictionary) -> void:
	var speed := 1.0
	var power := 1.0
	var rooted := false
	unit.stunned = false
	unit.silenced = false
	for e: Dictionary in unit.effects:
		var value := float(e.amount) * int(e.stacks)
		match e.kind:
			"stun": unit.stunned = true
			"root": rooted = true
			"silence": unit.silenced = true
			"slow": speed -= value
			"haste": speed += value
			"power": power += value
			"weakness": power -= value
	unit.move_speed = 0.0 if rooted or unit.stunned else unit.base_speed * maxf(0, speed)
	unit["effect_speed"] = unit.move_speed
	unit.power_factor = maxf(0, power)


func _remove(sim: RefCounted, unit: Dictionary, effect: Dictionary, reason: String) -> void:
	unit.effects.erase(effect)
	_notify(sim, reason, effect.source, unit.id, effect.kind)
	_refresh(unit)


func _timed(sim: RefCounted, source: Dictionary, target: Dictionary, spec: Dictionary) -> void:
	var kind := String(spec.kind)
	var key := String(spec.get("key", kind))
	var end := int(sim._tick) + int(spec.duration)
	var amount := float(spec.get("amount", 0))
	var period := maxi(1, int(spec.get("period", 60)))
	var limit := maxi(1, int(spec.get("limit", 1)))
	if kind == "shield":
		amount *= Priest.aid_multiplier(source, target)
		if sim.class_combat != null and sim.class_combat.progression:
			amount = sim.class_combat.amplify(source, target, amount, "skill", "shield")
		else:
			amount = ceilf(amount)
		if spec.get("stack", false):
			var layers := []
			for layer: Dictionary in target.effects:
				if layer.kind == kind and layer.key == key and layer.source == source.id:
					layers.append(layer)
			while layers.size() >= limit:
				_remove(sim, target, layers.pop_front(), "effect_end")
	if kind == "stun":
		_interrupt(sim, source, target)
	for old: Dictionary in target.effects.duplicate():
		if old.kind != kind:
			continue
		if kind == "guard":
			_remove(sim, target, old, "effect_end")
		elif old.key == key and old.source == source.id:
			if kind == "shield":
				if spec.get("stack", false):
					continue
				_remove(sim, target, old, "effect_end")
				continue
			old.stacks = mini(limit, old.stacks + 1)
			old.until = end
			old.amount = amount
			_refresh(target)
			_notify(sim, "effect_refresh", source.id, target.id, kind, old.stacks)
			return
	var effect := {"kind":kind, "key":key, "source":source.id, "until":end, "amount":amount,
		"negative":kind in HOSTILE, "removable":spec.get("removable", true), "stacks":1,
		"period":period, "next":sim._tick + period}
	target.effects.append(effect)
	if target.effects.size() == 1 and not active.has(target):
		active.append(target)
	_refresh(target)
	_notify(sim, "effect_start", source.id, target.id, kind, amount)


func absorb(sim: RefCounted, unit: Dictionary, damage: float) -> float:
	for e: Dictionary in unit.effects.duplicate():
		if e.kind != "shield" or damage <= 0:
			continue
		var absorbed := minf(e.amount, damage)
		damage -= absorbed
		e.amount -= absorbed
		_notify(sim, "absorb", e.source, unit.id, "shield", absorbed)
		if e.amount <= 0:
			_remove(sim, unit, e, "shield_break")
	return damage


func redirect(sim: RefCounted, unit: Dictionary, entry: Dictionary, damage: float) -> float:
	if entry.kind in ["share", "dot"] or damage <= 0:
		return damage
	for e: Dictionary in unit.effects:
		if e.kind != "guard":
			continue
		var protector: Dictionary = sim._units_by_id[e.source]
		if protector.hp <= 0:
			continue
		var part := damage * clampf(e.amount, 0, 1)
		_notify(sim, "share", protector.id, unit.id, "guard", part)
		entry["_share"] = {"source_id":entry.source_id, "target_id":protector.id,
			"amount":part, "position":protector.position, "kind":"share"}
		return damage - part
	return damage


func _shift(sim: RefCounted, source: Dictionary, target: Dictionary, kind: String, distance: float) -> void:
	var mover := source if kind == "dash" else target
	if sim._unit_is_fixed(mover) or mover.move_speed <= 0:
		return
	var start: Vector2 = mover.position
	var direction: Vector2 = target.position - source.position
	if kind != "push":
		distance = minf(distance, maxf(0, direction.length() - 0.01))
	if kind == "pull":
		direction = -direction
	sim._ensure_terrain()
	var offset := direction.normalized() * distance
	var fraction := 1.0
	if not sim._terrain.segment_clear(start, start + offset):
		var low := 0.0
		var high := 1.0
		for i in 14:
			var mid := (low + high) * 0.5
			if sim._terrain.segment_clear(start, start + offset * mid):
				low = mid
			else:
				high = mid
		fraction = low
	mover.position = start + offset * fraction
	mover.retarget_tick = sim._tick
	sim._emit(sim._tick, "displace", {"kind":kind, "source_id":source.id, "target_id":mover.id,
		"from":start, "position":mover.position, "amount":start.distance_to(mover.position)})


func _heal(sim: RefCounted, source: Dictionary, target: Dictionary, amount: float, kind: String) -> void:
	amount *= Priest.aid_multiplier(source, target)
	if sim.class_combat != null and sim.class_combat.progression:
		amount = sim.class_combat.amplify(source, target, amount, "skill", "heal")
	else:
		amount = ceilf(amount)
	var value := minf(target.max_hp - target.hp, amount)
	if value > 0 and target.hp > 0:
		target.hp += value
		sim._emit(sim._tick, "heal", {"source_id":source.id, "target_id":target.id,
			"position":target.position, "from":source.position, "amount":value, "kind":kind})


func _hit(sim: RefCounted, source: Dictionary, target: Dictionary, amount: float, kind: String) -> void:
	sim._apply_damage([{"source_id":source.id, "target_id":target.id, "position":target.position,
		"kind":kind, "amount":amount}], sim._tick)


func _apply(sim: RefCounted, source: Dictionary, target: Dictionary, spec: Dictionary) -> void:
	var kind := String(spec.kind)
	var amount := float(spec.get("amount", 0))
	if kind == "stun" and sim.class_combat != null and sim.class_combat.get_tag(target, "immune", false):
		sim.class_combat.clear_tag(target, "immune")
		return
	match kind:
		"dispel", "cleanse":
			var left := maxi(1, int(spec.get("count", 1)))
			for e: Dictionary in target.effects.duplicate():
				if e.removable and e.negative == (kind == "cleanse"):
					_remove(sim, target, e, kind)
					left -= 1
					if left == 0:
						break
		"interrupt": _interrupt(sim, source, target)
		"push", "pull", "dash": _shift(sim, source, target, kind, amount)
		"energy": gain(target, amount)
		"heal": _heal(sim, source, target, amount, kind)
		"damage": _hit(sim, source, target, amount, "skill")
		_: _timed(sim, source, target, spec)


func cast(sim: RefCounted, source: Dictionary, target: Dictionary, skill: Dictionary) -> bool:
	var id := String(skill.get("id", ""))
	var passive: bool = skill.get("slot", "") == "passive"
	var cost := float(skill.get("cost", 100 if skill.get("slot") == "ult" else 0))
	if not is_finite(cost) or source.is_empty() or target.is_empty() or source.hp <= 0 or target.hp <= 0 or target.get("untargetable", false):
		return false
	if id.is_empty() or cost < 0 or source.get("energy", 0) + 0.000001 < cost or sim._tick < source.cooldowns.get(id, 0):
		return false
	if not passive and (source.stunned or source.silenced or source.phase == "windup"):
		return false
	if source.position.distance_to(target.position) > float(skill.get("range", INF)):
		return false
	var specs: Array = skill.get("effects", [])
	if specs.is_empty():
		return false
	for spec: Dictionary in specs:
		var kind := String(spec.get("kind", ""))
		if kind not in TIMED and kind not in INSTANT:
			return false
		if kind in TIMED and int(spec.get("duration", 0)) <= 0:
			return false
		if (kind in HOSTILE) == (target.team == source.team) and kind != "dash":
			return false
		if source.class_id == Priest.ID and kind in ["dot", "damage"]:
			return false
		if kind == "guard" and source.id == target.id:
			return false
		if not is_finite(float(spec.get("amount", 0))) or float(spec.get("amount", 0)) < 0:
			return false
	gain(source, -cost)
	source.cooldowns[id] = sim._tick + maxi(1, int(skill.get("cooldown", 1)))
	_notify(sim, "cast", source.id, target.id, id, cost)
	for spec: Dictionary in specs:
		if target.hp <= 0:
			break
		_apply(sim, source, target, spec)
	return true


func _choose(sim: RefCounted, source: Dictionary, selector: String) -> Dictionary:
	if selector == "self":
		return source
	var chosen := {}
	var best := INF
	for other: Dictionary in sim._units:
		if other.hp <= 0 or other.get("untargetable", false):
			continue
		if (selector == "enemy") == (source.team == other.team):
			continue
		if selector == "guard":
			if source.id == other.id:
				continue
			if other.id == source.get("guard_id", ""):
				return other
		var score: float = float(other.hp) / other.max_hp if selector == "lowest" else source.position.distance_squared_to(other.position)
		if score < best:
			best = score
			chosen = other
	return chosen


func advance(sim: RefCounted, tick: int) -> void:
	if not active.is_empty():
		_advance_effects(sim, tick)
	for unit in actors:
		if unit.hp <= 0:
			continue
		gain(unit, float(unit.get("energy_rate", 2)) * sim.STEP)
		if not unit.has("abilities"):
			continue
		for skill: Dictionary in unit.abilities:
			if tick < unit.cooldowns.get(skill.id, 0) or unit.hp > unit.max_hp * float(skill.get("below", 1.0)):
				continue
			var target := _choose(sim, unit, skill.get("target", "self"))
			if cast(sim, unit, target, skill) and skill.get("slot") != "passive":
				break


func _advance_effects(sim: RefCounted, tick: int) -> void:
	for unit: Dictionary in active.duplicate():
		for e: Dictionary in unit.effects.duplicate():
			if e.kind not in ["dot", "hot"] and tick >= e.until:
				_remove(sim, unit, e, "effect_end")
	for unit: Dictionary in active.duplicate():
		for e: Dictionary in unit.effects.duplicate():
			if unit.hp <= 0:
				break
			var source: Dictionary = sim._units_by_id[e.source]
			if e.kind == "guard" and source.hp <= 0:
				_remove(sim, unit, e, "effect_end")
				continue
			if e.kind in ["hot", "dot"] and tick >= e.next and tick <= e.until:
				e.next += e.period
				if e.kind == "hot":
					_heal(sim, source, unit, e.amount * e.stacks, "hot")
				elif sim.class_combat != null and sim.class_combat.progression:
					for stack in int(e.stacks):
						if unit.hp <= 0:
							break
						_hit(sim, source, unit, e.amount, "dot")
				else:
					_hit(sim, source, unit, e.amount * e.stacks, "dot")
			if tick >= e.until:
				_remove(sim, unit, e, "effect_end")
		if unit.hp <= 0:
			unit.effects.clear()
		if unit.effects.is_empty():
			active.erase(unit)


func project(unit: Dictionary, out: Dictionary, tick: int) -> void:
	if unit.has("energy"):
		out["energy"] = snappedf(unit.energy, 0.001)
	if not unit.cooldowns.is_empty():
		var timers := {}
		for key in unit.cooldowns:
			timers[key] = maxi(0, unit.cooldowns[key] - tick)
		out["cooldowns"] = timers
	if unit.effects.is_empty() or unit.hp <= 0:
		return
	var shield := 0.0
	var statuses := []
	for e: Dictionary in unit.effects:
		if e.kind == "shield":
			shield += e.amount
		statuses.append({"kind":e.kind, "source":e.source, "stacks":e.stacks,
			"remaining":maxi(0, e.until - tick), "amount":e.amount})
	out["shield"] = shield
	out["statuses"] = statuses
