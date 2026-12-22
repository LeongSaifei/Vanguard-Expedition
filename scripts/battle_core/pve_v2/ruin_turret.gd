extends RefCounted
## Campaign only. The training artillery has separate targeting, aura and scatter rules.
const PROFILE := "ruin_turret"
const SHOTS := 4
const GAP := 0.25
const RELOAD := 6.0
const RADIUS := 1.15

var unit: Dictionary
var reserves: Array
var next_shot := 0
var fired := 0
var aim := Vector2.ZERO
var target_id := ""


func _init(body: Dictionary, guards: Array) -> void:
	unit = body
	reserves = guards


func step(sim: RefCounted, tick: int) -> void:
	if unit.hp <= 0:
		return
	if not reserves.is_empty() and unit.hp <= unit.max_hp * 0.5:
		for row: Dictionary in reserves:
			var stats: Dictionary = sim._runtime_stats({"expedition": true}, row.stats, row.class_id, sim._classes)
			var guard: Dictionary = sim._make_unit(row.id, unit.team, row.class_id, row.position, stats, sim._classes)
			sim.effects.bind([guard])
			guard.base_interval = guard.interval_ticks
			guard.skill_due = tick + sim._ticks_for_seconds(guard.first)
			sim._units.append(guard)
			sim._units_by_id[row.id] = guard
		reserves = []
	if tick == 0:
		next_shot = sim._ticks_for_seconds(3.0)
	if tick < next_shot:
		return
	if fired == 0:
		var nearest := INF
		target_id = ""
		for other: Dictionary in sim._units:
			if other.team == unit.team or other.hp <= 0:
				continue
			var distance: float = sim._edge_distance(unit, other)
			if distance < nearest:
				nearest = distance
				target_id = other.id
				aim = other.position
		if target_id.is_empty():
			return
		sim._emit(tick, "boss_lock", {"source_id": unit.id, "target_id": target_id, "position": aim})
	sim._projectiles.append({
		"id": "proj_%d" % sim._next_projectile_number, "team": unit.team, "kind": "boss_shell",
		"position": unit.position, "destination": aim, "target_id": target_id, "source_id": unit.id,
		"speed": 8.0, "damage": unit.damage, "aoe_radius": RADIUS, "spawn_tick": tick,
	})
	sim._next_projectile_number += 1
	sim._emit(tick, "boss_shell", {"source_id": unit.id, "position": unit.position,
		"destination": aim, "shot": fired + 1, "shot_count": SHOTS})
	fired = (fired + 1) % SHOTS
	next_shot = tick + sim._ticks_for_seconds(RELOAD if fired == 0 else GAP)
