extends RefCounted

const Hurt := preload("res://scripts/battle_core/point_circle/hurt_geometry.gd")

const ID := "priest"
const HEAL_KIND := "priest_heal"
const HEAL := 12
const INTERVAL := 1.5
const SATURATION_DECAY := 8.0
const SATURATION_FACTOR := 0.05

var _priests: Array[Dictionary] = []
var _ready_ticks: Dictionary = {}
var _saturation: Dictionary = {}


static func definition() -> Dictionary:
	return {
		"hp": 90.0, "damage": 0.0, "attack_interval": INTERVAL, "range": 2.6,
		"windup": 0.0, "backswing": 0.0, "move_speed": 1.5, "radius": 0.3,
		"projectile_speed": 0.0, "aoe_radius": 0.0,
	}


func _init(priests: Array[Dictionary]) -> void:
	_priests = priests


static func _is_ally(unit: Dictionary, other: Dictionary) -> bool:
	return other["team"] == unit["team"] and float(other["hp"]) > 0.0 and not other.get("untargetable", false)


static func _injured(unit: Dictionary) -> bool:
	return float(unit["hp"]) < float(unit["max_hp"]) - 0.000001


static func _in_range_patient(sim: RefCounted, unit: Dictionary) -> Dictionary:
	var chosen: Dictionary = {}
	var best_ratio := INF
	var best_edge := INF
	for other in sim._units:
		if not _is_ally(unit, other) or not _injured(other) or not Hurt.can_attack(unit, other):
			continue
		var ratio := float(other["hp"]) / float(other["max_hp"])
		var edge: float = sim._edge_distance(unit, other)
		if ratio < best_ratio or (ratio == best_ratio and edge < best_edge):
			chosen = other
			best_ratio = ratio
			best_edge = edge
	return chosen


static func select_target(sim: RefCounted, unit: Dictionary) -> String:
	var patient := _in_range_patient(sim, unit)
	sim._stage_selected_attackable = not patient.is_empty()
	if not patient.is_empty():
		return patient["id"]
	if sim._unit_is_fixed(unit):
		return ""

	var injured: Array[Dictionary] = []
	var healthy: Array[Dictionary] = []
	var ally_in_range := false
	for other in sim._units:
		if other["id"] == unit["id"] or not _is_ally(unit, other):
			continue
		if Hurt.can_attack(unit, other):
			ally_in_range = true
		elif _injured(other):
			injured.append(other)
		else:
			healthy.append(other)
	var target_id := _nearest_reachable(sim, unit, injured)
	if not target_id.is_empty() or ally_in_range:
		return target_id
	return _nearest_reachable(sim, unit, healthy)


static func _nearest_reachable(sim: RefCounted, unit: Dictionary, candidates: Array[Dictionary]) -> String:
	var best_distance := INF
	var target_id := ""
	for other in candidates:
		var distance: float = sim._distance_to_attack(unit, other)
		if distance < best_distance:
			best_distance = distance
			target_id = other["id"]
	return target_id


# Shared outgoing/incoming modifiers for direct healing and future shields.
static func aid_multiplier(source: Dictionary, target: Dictionary) -> float:
	var given := float(source.get("aid_given_pct", 0))
	var received := int(target.get("aid_received_pct", 0)) if source.id != target.id else 0
	return float((100 + given) * (100 + received)) / 10000.0


func heal_after_damage(sim: RefCounted, tick: int) -> void:
	for priest in _priests:
		var id: String = priest["id"]
		if float(priest["hp"]) <= 0.0 or priest.get("stunned", false) or tick < int(_ready_ticks.get(id, 0)):
			continue
		if sim.class_combat != null and sim.class_combat.constrained(priest):
			continue
		var target := _in_range_patient(sim, priest)
		if target.is_empty():
			continue
		var target_id: String = target["id"]
		var state: Dictionary = _saturation.get(target_id, {})
		var elapsed_seconds: float = float(tick - int(state.get("tick", tick))) * sim.STEP
		var saturation := maxf(0.0, float(state.get("load", 0.0)) - SATURATION_DECAY * elapsed_seconds)
		var base := float(priest.get("heal_base", HEAL))
		if sim.class_combat != null and sim.class_combat.progression and sim.class_combat.profiles.has(id):
			var profile: Dictionary = sim.class_combat.profiles[id]
			base = priest.damage * float(profile.basic_heal_bp) / 10000.0
			base = sim.class_combat.amplify(priest, target, base, "normal", "heal")
		base *= aid_multiplier(priest, target)
		var potential := ceilf(base / (1.0 + SATURATION_FACTOR * saturation))
		if sim.class_combat != null and sim.class_combat.profiles.has(id):
			potential = sim.class_combat.support_basic(priest, target, potential)
		var amount := minf(float(target["max_hp"]) - float(target["hp"]), potential)
		_saturation[target_id] = {"tick": tick, "load": saturation + amount}
		_ready_ticks[id] = tick + sim._ticks_for_seconds(INTERVAL)
		target["hp"] = float(target["hp"]) + amount
		priest["target_id"] = target_id
		sim._emit(tick, "heal", {
			"source_id": id, "target_id": target_id, "position": target["position"],
			"from": priest["position"], "amount": amount, "kind": HEAL_KIND,
		})
