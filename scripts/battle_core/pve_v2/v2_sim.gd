extends "res://scripts/battle_core/pve_v2/v2_wave_input.gd"

## PvE v2 单波确定性模拟（worker B）。
##
## 只负责一波：v2_run 每波新建一个实例，"每波满血 / 原位 / 冷却全新 / 无残留"由实例
## 生命周期天然成立，不需要也不允许跨波复用状态。
##
## 父类 scripts/battle_core/point_circle/sim.gd（只读）提供相位推进、索敌骨架
## （attackable 带 + bounded 路线带）、移动、前摇承诺、释放、弹体与同刻伤害结算。
## 在子类内保留 PvE 的前摇锁定、移动裁剪和特殊职业行为。
## 不使用父类 start()：PvE 地图没有 id/name，也不接受 schema1 的职业/部署校验，
## 更不要求蓝方部署格；单位构造逐字段对齐 tools/battle_lab/pve/pve_sim.gd::_make_unit。
##
## 确定性：相同 setup + wave_index + options 逐 tick 完全一致；索敌/路线零随机。



## terrain_solver 的重复下界分支调用子类排序，等距时按顶点编号决胜。
## 移动时对路径逐段裁剪，避免沿缓存路径跨过攻击边界。
class V2StableTerrain extends "res://scripts/battle_core/point_circle/terrain.gd":
	func _sort_candidate_indices(indices: Array[int], lower_by_vertex: PackedFloat64Array) -> void:
		indices.sort_custom(
			func(a: int, b: int) -> bool:
				var lower_a := float(lower_by_vertex[a])
				var lower_b := float(lower_by_vertex[b])
				if lower_a < lower_b:
					return true
				if lower_b < lower_a:
					return false
				# 完全相等的 lower，或 NaN/INF 等不可比键：稳定编号兜底。
				return a < b
		)

	func advance(
		position: Vector2, path: Array, distance: float, attack_target: Variant = null, reach: float = 0.0
	) -> Vector2:
		if path.is_empty() or not TerrainGraph._finite_vec(position):
			return position
		if not is_finite(distance) or distance <= 0.0:
			return position
		var start := 0
		for index in range(path.size() - 1):
			if typeof(path[index]) != TYPE_VECTOR2 or typeof(path[index + 1]) != TYPE_VECTOR2:
				continue
			var segment_start: Vector2 = path[index]
			var segment_end: Vector2 = path[index + 1]
			if _point_on_segment(position, segment_start, segment_end):
				start = index + 1
				break
		var current := position
		var remaining := distance
		for index in range(start, path.size()):
			var raw = path[index]
			if typeof(raw) != TYPE_VECTOR2:
				continue
			var point: Vector2 = raw
			if not TerrainGraph._finite_vec(point):
				continue
			var delta := point - current
			var segment_length := delta.length()
			if segment_length == 0.0:
				continue
			var step_length := minf(remaining, segment_length)
			var next := point if step_length == segment_length else current + delta * (step_length / segment_length)
			if attack_target != null:
				var contact := attack_entry_fraction(current, next, attack_target, reach)
				if is_finite(contact):
					return current.lerp(next, contact)
			remaining -= step_length
			current = next
			if remaining <= 0.0:
				return current
		return current


	## First contact with the nominal attack range, including rounded rectangle corners.
	static func attack_entry_fraction(first: Vector2, second: Vector2, target: Dictionary, reach: float) -> float:
		var center: Vector2 = target["position"]
		if HurtGeometry.shape_of(target) == "circle":
			return _swept_circle_fraction(first, second, center, reach)
		var half := HurtGeometry.half_of(target)
		var hit := minf(
			_swept_box_fraction(first, second, center, half + Vector2(reach, 0.0)),
			_swept_box_fraction(first, second, center, half + Vector2(0.0, reach))
		)
		for x in [-half.x, half.x]:
			for y in [-half.y, half.y]:
				hit = minf(hit, _swept_circle_fraction(first, second, center + Vector2(x, y), reach))
		return hit


	static func _swept_circle_fraction(first: Vector2, second: Vector2, center: Vector2, radius: float) -> float:
		# Scalar float arithmetic retains double precision between operations;
		# Vector2.dot/length_squared would round their intermediates to real_t.
		var ox := float(first.x)-float(center.x)
		var oy := float(first.y)-float(center.y)
		var dx := float(second.x)-float(first.x)
		var dy := float(second.y)-float(first.y)
		var c := ox*ox+oy*oy-radius*radius
		if c<=0.0:return 0.0
		var a := dx*dx+dy*dy
		if a<=1e-18:return INF
		var b := ox*dx+oy*dy
		if b>=0.0:return INF
		var disc := b*b-a*c
		var disc_slack := 1e-12*maxf(1.0,maxf(b*b,absf(a*c)))
		if disc < -disc_slack:return INF
		# Rationalized smaller root avoids cancellation just outside the circle.
		var denominator := -b+sqrt(maxf(0.0,disc))
		var root := c/denominator if denominator>0.0 else (-b)/a
		if root < -1e-9 or root > 1.0+1e-9:return INF
		return clampf(root,0.0,1.0)


	static func _swept_box_fraction(first: Vector2, second: Vector2, center: Vector2, half: Vector2) -> float:
		var delta := second - first
		var lo := 0.0
		var hi := 1.0
		for axis in range(2):
			var offset: float = first[axis]-center[axis]
			var movement: float = delta[axis]
			if absf(movement)<=1e-12:
				if absf(offset)>half[axis]:return INF
			else:
				var a: float = (-half[axis]-offset)/movement
				var b: float = (half[axis]-offset)/movement
				lo=maxf(lo,minf(a,b))
				hi=minf(hi,maxf(a,b))
				if lo>hi:return INF
		return clampf(lo,0.0,1.0)


	## 诊断标记：sim 的 _terrain 真的是本子类（测试/调试用，不影响模拟）。
	func v2_stable_sort() -> bool:
		return true


var _navigation_cache: RefCounted = null

## 仅在 start_wave 前注入，缓存归调用方线程所有。
func set_navigation_cache(cache: RefCounted) -> void:
	_navigation_cache = cache


var _wave_index := 0
var _wave_count := 0
var _wave_id := ""
var _wave_name := ""
const CampaignSkills = preload("res://scripts/battle_core/pve_v2/campaign_skills.gd")
var _monster_skills: CampaignSkills
var _wave_outcome := ""
var _reason := ""
var _phase := "combat"
var _active_ticks := 0
var _budget_ticks := 0
var _enemy_count := 0
var _artillery: Array[Dictionary] = []
var _mage_bosses: Dictionary = {}
var _warrior_bosses: Dictionary = {}
var _tank_bosses: Dictionary = {}
var _priest_bosses: Dictionary = {}
var _healers: Priest
var _base_map: Dictionary = {}
const HeroKits = preload("res://scripts/battle_core/pve_v2/hero_kits.gd")
const Effects = preload("res://scripts/battle_core/pve_v2/v2_effects.gd")
var effects: Effects
var _expedition := false
var _tent_tick := -1
var _tent_level := 0
var _regen_units: Array[Dictionary] = []
var _blocking_bosses := 0


## 用 setup(v2_level.engine_setup 成功返回值) 开一波。失败时不改变任何状态。
func start_wave(setup: Dictionary, wave_index: int, options: Dictionary = {}) -> Array[String]:
	var errors: Array[String] = validate_wave(setup, wave_index, options)
	if not errors.is_empty():
		return errors

	_expedition = bool(setup.get("expedition", false))
	include_impact_directions = _expedition
	include_audio_release_ticks = _expedition
	sync_attack_poses = _expedition
	impact_bosses = {}
	var new_map: Dictionary = (setup["map"] as Dictionary).duplicate(true)
	var new_classes: Dictionary = (setup["classes"] as Dictionary).duplicate(true)
	var templates: Dictionary = setup.get("templates", {}) as Dictionary
	var waves: Array = setup["waves"] as Array
	var wave: Dictionary = waves[wave_index] as Dictionary
	var budget := _default_budget(setup)
	if options.has("budget_ticks"):
		budget = int(options["budget_ticks"])
	var seed_value := int((setup.get("rules", {}) as Dictionary).get("default_seed", 0))
	if options.has("random_seed"):
		seed_value = int(options["random_seed"])

	var new_units: Array = []
	for raw_placement in (setup["placements"] as Array):
		var placement: Dictionary = raw_placement
		new_units.append(
			_make_unit(
				String(placement["id"]),
				TEAM_RED,
				String(placement["class_id"]),
				placement["position"] as Vector2,
				_runtime_stats(setup, placement.get("stats", {}), String(placement["class_id"]), new_classes, true),
				new_classes,
				bool(placement.get("fixed", false))
			)
		)
	var enemies: Array = wave.get("enemies", []) as Array
	var artillery: Array[Dictionary] = []
	var mage_bosses := {}
	var warrior_bosses := {}
	var tank_bosses := {}
	var priest_bosses := {}
	for raw_enemy in enemies:
		var enemy: Dictionary = raw_enemy
		var unit_id := _enemy_unit_id(enemy)
		var template: Dictionary = _template_entry(String(enemy.get("template_id", "")), templates)
		var class_id := _enemy_class_id(enemy, template)
		var stats := _runtime_stats(setup, _unit_stats(enemy, template), class_id, new_classes)
		if _expedition and stats.get("is_boss", false):
			impact_bosses[unit_id] = true
		var unit := _make_unit(unit_id, TEAM_BLUE, class_id, _enemy_position(enemy), stats, new_classes, bool(enemy.get("fixed", false)))
		if enemy.get("boss") == Artillery.PROFILE:
			unit["boss"] = Artillery.PROFILE
			artillery.append({
				"unit": unit, "aim": null, "target_id": "", "windup_target_id": "",
				"windup_start_tick": 0, "first_shot_tick": -1, "aura_exposure": {},
			})
		elif enemy.get("boss") == MageBoss.PROFILE:
			var anchor := _enemy_cell(enemy)
			unit["position"] = MageBoss.center(anchor)
			unit["boss"] = MageBoss.PROFILE
			unit[MageBoss.SECONDARY_BLAST_FIELD] = bool(template.get(MageBoss.SECONDARY_BLAST_FIELD, false))
			unit[MageBoss.PRIMARY_HEAL_FIELD] = int(template.get(MageBoss.PRIMARY_HEAL_FIELD, 0))
			unit[MageBoss.DEATH_HEAL_SATURATION_FIELD] = bool(template.get(MageBoss.DEATH_HEAL_SATURATION_FIELD, false))
			unit["fixed"] = true
			mage_bosses[unit_id] = MageBoss.new(unit, anchor, new_map, int(template.get(MageBoss.DEATH_DAMAGE_FIELD, 0)))
		elif enemy.get("boss") == PriestBoss.PROFILE:
			var cell := _enemy_cell(enemy)
			unit["position"] = PriestBoss.center(cell)
			unit["boss"] = PriestBoss.PROFILE
			unit["fixed"] = true
			priest_bosses[unit_id] = PriestBoss.new(unit, cell)
		elif enemy.get("boss") == TankBoss.PROFILE:
			var cell := _enemy_cell(enemy)
			unit["position"] = TankBoss.center(cell)
			unit["boss"] = TankBoss.PROFILE
			unit["fixed"] = true
			tank_bosses[unit_id] = TankBoss.new(unit, cell, new_map)
		elif enemy.get("boss") == WarriorBoss.PROFILE:
			unit["boss"] = WarriorBoss.PROFILE
			unit["fixed"] = true
			unit["move_speed"] = 0.0
			unit["untargetable"] = true
			var boss := WarriorBoss.new(unit, new_map)
			warrior_bosses[unit_id] = boss
			for cell in WarriorBoss.clone_cells(_enemy_cell(enemy)):
				var id := "%s_clone_%d" % [unit_id, boss.clones.size() + 1]
				var actor := _make_unit(id, TEAM_BLUE, class_id, Vector2(cell) + Vector2(0.5, 0.5), stats, new_classes, true)
				actor["boss"] = WarriorBoss.CLONE
				actor["fixed"] = true
				actor["move_speed"] = 0.0
				boss.clones[id] = actor
				new_units.append(actor)
		new_units.append(unit)
	# 稳定自然键顺序：p2 在 p10 前。索敌候选遍历顺序、probe_all 顺序都依赖它。
	new_units.sort_custom(func(a, b): return _natural_less(String(a["id"]), String(b["id"])))

	# ---- 提交（此后不再返回错误） ----
	_base_map = new_map
	_mage_bosses = mage_bosses
	_warrior_bosses = warrior_bosses
	_tank_bosses = tank_bosses
	_priest_bosses = priest_bosses
	_blocking_bosses = mage_bosses.size() + tank_bosses.size() + priest_bosses.size()
	_map = _map_with_boss_obstacles() if _blocking_bosses > 0 else new_map
	_classes = new_classes
	_close_stage()
	_reset_terrain()
	_units = new_units
	_monster_skills = null
	effects = Effects.new() if _expedition else null
	if effects != null:
		effects.bind(new_units)
	_regen_units.clear()
	_tent_level = 0
	var priests: Array[Dictionary] = []
	for unit in new_units:
		if _expedition and unit.team == TEAM_RED:
			_tent_level = maxi(_tent_level, int(unit.get("tent_level", 0)))
		if unit["class_id"] == Priest.ID:
			priests.append(unit)
	_tent_tick = _ticks_for_seconds(8.0) - 1 if _tent_level > 0 else -1
	_healers = Priest.new(priests) if not priests.is_empty() else null
	_artillery = artillery
	_units_by_id = {}
	for unit in _units:
		_units_by_id[String(unit["id"])] = unit
	_projectiles = []
	_events = []
	class_combat = null
	if _expedition:
		var profiles := {}
		for unit in new_units:
			if unit.has("kit_profile"):
				profiles[unit.id] = unit.kit_profile
		if not profiles.is_empty():
			class_combat = HeroKits.new()
			class_combat.setup(self, profiles)
			_monster_skills = CampaignSkills.new(class_combat, _terrain, str(setup.get("race_ability", "")))
	_next_projectile_number = 1
	_tick = 0
	_time = 0.0
	_status = "running"
	_result = ""
	_random_seed = seed_value
	_rng.seed = seed_value
	_target_epsilon = DEFAULT_TARGET_EPSILON
	if options.has("target_epsilon"):
		_target_epsilon = float(options["target_epsilon"])
	_retarget_ticks = maxi(1, _ticks_for_seconds(DEFAULT_RETARGET_INTERVAL))
	_budget_ticks = maxi(1, budget)
	_deadline_tick = _budget_ticks
	_wave_index = wave_index
	_wave_count = waves.size()
	_wave_id = String(wave.get("id", ""))
	_wave_name = String(wave.get("name", _wave_id))
	_wave_outcome = ""
	_reason = ""
	_phase = "combat"
	_active_ticks = 0
	_enemy_count = enemies.size()
	var no_errors: Array[String] = []
	return no_errors


## 当前波快照：父类字段 + API.md §2 的 v2 字段。
func snapshot() -> Dictionary:
	return _wave_snapshot(super.snapshot())


## Worker 独占模拟器。父类同步只读投影，恢复阵容后再查询 Boss、尾段与计数。
func playback_snapshot() -> Dictionary:
	var visible: Array = []
	for unit in _units:
		if float(unit["hp"]) > 0.0 or unit["team"] != TEAM_BLUE:
			visible.append(unit)
	var roster := _units
	_units = visible
	var data: Dictionary = super.snapshot()
	_units = roster
	return _wave_snapshot(data)


func _wave_snapshot(data: Dictionary) -> Dictionary:
	var units_out: Array = data.get("units", [])
	for raw_unit in units_out:
		if not (raw_unit is Dictionary):
			continue
		var unit_out: Dictionary = raw_unit as Dictionary
		var draw_radius := float(unit_out.get("hurt_radius", 0.0))
		if String(unit_out.get("hurt_shape", "circle")) == "rect":
			var draw_body: Vector2 = unit_out.get("body_size", Vector2.ZERO) as Vector2
			draw_radius = minf(draw_body.x, draw_body.y) * 0.5
		unit_out["radius"] = draw_radius
		if _monster_skills != null and unit_out.team == TEAM_BLUE:
			_monster_skills.snapshot(_units_by_id[unit_out.id], unit_out, _tick)
		if effects != null:
			effects.project(_units_by_id[unit_out.id], unit_out, _tick)
			if class_combat != null:
				class_combat.project(unit_out)
	if not _artillery.is_empty():
		data["artillery"] = _artillery_snapshot()
	if not _mage_bosses.is_empty():
		var bosses := {}
		for id in _mage_bosses:
			bosses[id] = _mage_bosses[id].snapshot(
				_tick, _ticks_for_seconds(MageBoss.ENRAGE_START),
				_ticks_for_seconds(MageBoss.ENRAGE_INTERVAL), _budget_ticks
			)
		data["mage_bosses"] = bosses
	if not _warrior_bosses.is_empty():
		var warriors := {}
		for id in _warrior_bosses:
			warriors[id] = _warrior_bosses[id].snapshot(self)
		data["warrior_bosses"] = warriors
	if not _tank_bosses.is_empty():
		var tanks := {}
		for id in _tank_bosses:
			tanks[id] = _tank_bosses[id].snapshot(self)
		data["tank_bosses"] = tanks
	if not _priest_bosses.is_empty():
		var priests := {}
		for id in _priest_bosses:
			priests[id] = _priest_bosses[id].snapshot(self)
		data["priest_bosses"] = priests
	var dead_players := 0
	var dead_enemies := 0
	for unit in _units:
		if float(unit["hp"]) > 0.0 or unit.get("boss") == WarriorBoss.CLONE:
			continue
		if String(unit["team"]) == TEAM_BLUE:
			dead_enemies += 1
		else:
			dead_players += 1
	data.merge(
		{
			"wave_outcome": _wave_outcome,
			"wave_index": _wave_index + 1,
			"wave_count": _wave_count,
			"wave_id": _wave_id,
			"wave_name": _wave_name,
			"phase": _phase,
			"reason": _reason,
			"active_ticks": _active_ticks,
			"active_time": float(_active_ticks) * STEP,
			"budget_ticks": _budget_ticks,
			"tail_pending": tail_pending(),
			"enemy_count": _enemy_count,
			"dead_count": dead_players + dead_enemies,
			"dead_players": dead_players,
			"dead_enemies": dead_enemies,
		},
		true
	)
	return data


## "" 进行中 | "clear" | "timeout" | "party_dead"
func wave_outcome() -> String:
	return _wave_outcome


## 终止原因（"party_wiped" / "stalemate" / "timeout"），进行中为空串。
func reason() -> String:
	return _reason


## 胜利锁定时冻结；超时等于预算；其余等于已经执行完的战斗 tick 数。
func active_ticks() -> int:
	return _active_ticks


## 是否仍挂在胜利尾段等敌方有效余弹（会造成伤害的弹体）。
## 一旦冻结（status=="finished"）恒为 false：中间波在截止步清除的整关超时不再有尾段。
func tail_pending() -> bool:
	if _wave_outcome != "clear" or _status == "finished":
		return false
	return _has_pending_team_damage(TEAM_BLUE)


## 不推进 tick：用与首次索敌完全相同的实现（同一 stage 协议）计算一次预览结果。
## 预览与战斗共用 _select_enemy_id/_movement_route，不允许另写一份索敌。
func probe_unit(unit_id: String) -> Dictionary:
	var result := _empty_probe(unit_id)
	var unit_value = _units_by_id.get(unit_id, null)
	if not (unit_value is Dictionary):
		return result
	var unit: Dictionary = unit_value as Dictionary
	var position: Vector2 = unit.get("position", Vector2.ZERO) as Vector2
	result["team"] = String(unit.get("team", ""))
	result["range"] = float(unit.get("range", 0.0))
	result["hurt_radius"] = float(unit.get("hurt_radius", 0.0))
	result["position"] = position
	result["target_position"] = position
	if float(unit.get("hp", 0.0)) <= 0.0:
		# 已阵亡单位不参与索敌；预览只关心活人。
		return result
	_ensure_terrain()
	_terrain.begin_query_batch()
	var unit_index := _unit_index(unit_id)
	if unit_index < 0:
		return result
	# _movement_route 会写 _route_cache（纯缓存）。probe 不得留下任何副作用。
	var cache_backup: Dictionary = _route_cache.duplicate(true)
	_begin_stage()
	var target_id: String = _select_enemy_id(unit, unit_index)
	var attackable := _stage_selected_attackable
	var in_range := false
	var edge := INF
	var route: Dictionary = {"reachable": false, "distance": INF, "path": []}
	var target_value = _units_by_id.get(target_id, null) if not target_id.is_empty() else null
	var support: bool = unit["class_id"] == Priest.ID
	if support:
		result["support"] = true
	if target_value is Dictionary:
		var target: Dictionary = target_value as Dictionary
		in_range = Hurt.can_attack(unit, target) if support else _unit_can_attack(unit, target)
		edge = _edge_distance(unit, target)
		result["target_position"] = target.get("position", Vector2.ZERO) as Vector2
		if not in_range:
			var raw_route: Dictionary = _movement_route(unit, target)
			route = {
				"reachable": bool(raw_route.get("reachable", false)),
				"distance": float(raw_route.get("distance", INF)),
				"path": (raw_route.get("path", []) as Array).duplicate(true),
			}
	_close_stage()
	_route_cache = cache_backup
	var reason := "no_target"
	if target_value is Dictionary:
		reason = "in_range" if in_range else "route"
	elif _unit_is_fixed(unit) or float(unit.get("move_speed", 0.0)) <= 0.0:
		reason = "fixed_wait"
	result["target_id"] = target_id
	result["attackable"] = attackable
	result["in_range"] = in_range
	result["edge_distance"] = edge
	result["route"] = route
	result["reason"] = reason
	result["path"] = route["path"]
	return result


## 全体单位各做一次 probe（顺序 = _units 稳定自然键顺序）。
func probe_all() -> Array:
	var out: Array = []
	for unit in _units:
		out.append(probe_unit(String(unit["id"])))
	return out


## 单波 tick 推进：战斗 / 胜利尾段 / 截止 / 团灭。
func _simulate_tick(tick: int) -> void:
	if _wave_outcome == "clear":
		_simulate_victory_tail(tick)
		return

	if effects != null:
		effects.advance(self, tick)
	if class_combat != null:
		class_combat.advance()
		_flush_skills(tick)
	_advance_phases(tick)
	_update_targets_and_movement(tick)
	_begin_windups(tick)
	var pending_damage: Array = []
	_resolve_releases(tick, pending_damage)
	if not _artillery.is_empty():
		_step_artillery(tick, pending_damage)
	for boss in _warrior_bosses.values():
		boss.step(self, tick, pending_damage)
	for boss in _tank_bosses.values():
		boss.step(self, tick, pending_damage)
	for boss in _priest_bosses.values():
		boss.step(self, tick, pending_damage)
	_advance_projectiles(tick, pending_damage)
	if _monster_skills != null:
		_monster_skills.step(_units, tick, pending_damage)
	_apply_damage(pending_damage, tick)
	if class_combat != null:
		_flush_skills(tick)
		class_combat.finish_actions()
		_flush_skills(tick)
	if tick == _tent_tick or not _regen_units.is_empty():
		_resolve_recovery(tick)
	if _healers != null:
		_healers.heal_after_damage(self, tick)
	for boss in _warrior_bosses.values():
		boss.after_damage(self, tick)
	# 截止步（含）内的伤害已经生效，之后再判胜负/超时。
	_active_ticks = tick + 1

	# 1) 敌人全灭 => 立刻锁定胜利（同归于尽也算），冻结计分时间。
	if _live_enemy_count() <= 0:
		_wave_outcome = "clear"
		# 己方余弹在胜利后无用：直接丢弃，尾段只播敌方有效弹体/伤害。
		var survivors: Array = []
		for projectile in _projectiles:
			if String(projectile["team"]) == TEAM_BLUE:
				survivors.append(projectile)
		_projectiles = survivors
		_emit(
			tick,
			"clear",
			{
				"wave_index": _wave_index + 1,
				"wave_count": _wave_count,
				"clear_time": float(_active_ticks) * STEP,
			}
		)
		# 尾段资格：末波永远允许（末波在截止步清除仍算 victory，可播有效尾段）；
		# 中间波必须还剩至少 1 个战斗 tick 预算才允许播尾段 —— 中间波在"刚好截止步"
		# 清除时整关已经超时，必须立刻冻结，绝不再发 victory_tail/后续帧。
		var tail_allowed := _wave_index >= _wave_count - 1 or _active_ticks < _budget_ticks
		if not tail_allowed:
			_reason = "deadline"
			_phase = "finished"
			_finish_wave(tick, "clear")
			return
		_phase = "victory_tail"
		if not _has_pending_team_damage(TEAM_BLUE):
			_finish_wave(tick, "clear")
		return

	# 2) 未 clear 且已到本波最后一步 => 超时。
	if tick + 1 >= _budget_ticks:
		_wave_outcome = "timeout"
		_phase = "finished"
		_reason = "timeout"
		_finish_wave(tick, "timeout")
		return

	# 3) 己方全灭：还有己方有效伤害就继续等反杀；否则立即失败。
	# 己方活着却再也打不到敌人这类"僵局"不单独判定：它必然走到本波截止步，
	# 由超时收尾（契约允许 timeout），这样每 tick 不必做昂贵的可达性搜索。
	if _live_count(TEAM_RED) <= 0:
		if not _has_pending_team_damage(TEAM_RED):
			_wave_outcome = "party_dead"
			_phase = "party_dead"
			_reason = "party_wiped"
			_finish_wave(tick, "party_dead")


## 胜利尾段：只推进敌方弹体与伤害；冻结 active_ticks，不判超时/团灭。
func _simulate_victory_tail(tick: int) -> void:
	var tail_damage: Array = []
	_advance_projectiles(tick, tail_damage)
	_apply_damage(tail_damage, tick)
	if not _has_pending_team_damage(TEAM_BLUE):
		_finish_wave(tick, "clear")


func _step_artillery(tick: int, pending_damage: Array) -> void:
	var windup_ticks := _ticks_for_seconds(Artillery.WINDUP)
	var after_release_ticks := _ticks_for_seconds(Artillery.VOLLEY_INTERVAL) - windup_ticks
	var shot_gap := _ticks_for_seconds(Artillery.SHOT_INTERVAL)
	var aura_ticks := _ticks_for_seconds(Artillery.AURA_INTERVAL)
	var tier_ticks := _ticks_for_seconds(Artillery.AURA_TIER_SECONDS)
	for state in _artillery:
		var boss: Dictionary = state["unit"]
		if float(boss["hp"]) <= 0.0:
			continue
		var first_shot_tick := int(state["first_shot_tick"])
		if first_shot_tick >= 0 and tick == first_shot_tick + after_release_ticks:
			state["windup_start_tick"] = tick
			state["first_shot_tick"] = -1
			first_shot_tick = -1
		var windup_elapsed := tick - int(state["windup_start_tick"])
		if windup_elapsed == 0:
			state["aim"] = null
			state["target_id"] = ""
			_emit(tick, "boss_windup", {"source_id": boss["id"]})
		var outside_ids: Array[String] = []
		var distances: Array = []
		var closest := INF
		var tracking := first_shot_tick < 0
		var exposure: Dictionary = state["aura_exposure"]
		for unit in _units:
			if unit["team"] == boss["team"]:
				continue
			var unit_id: String = unit["id"]
			if float(unit["hp"]) <= 0.0:
				exposure.erase(unit_id)
				continue
			if Hurt.edge_distance(unit["position"], boss) <= Artillery.AURA_RADIUS:
				var inside_ticks := int(exposure.get(unit_id, 0)) + 1
				exposure[unit_id] = inside_ticks
				if inside_ticks % aura_ticks == 0:
					var damage := Artillery.aura_damage(inside_ticks, tier_ticks)
					pending_damage.append({
						"source_id": boss["id"], "target_id": unit_id,
						"amount": damage, "position": unit["position"],
						"kind": "boss_aura",
					})
			else:
				exposure.erase(unit_id)
				if tracking:
					var distance := _edge_distance(boss, unit)
					outside_ids.append(unit_id)
					distances.append(distance)
					closest = minf(closest, distance)
		if tracking:
			state["windup_target_id"] = _deterministic_pick(boss, _epsilon_candidates(outside_ids, distances, closest))
		if tracking and windup_elapsed >= windup_ticks:
			var target_id: String = state["windup_target_id"]
			if not target_id.is_empty():
				state["target_id"] = target_id
				state["first_shot_tick"] = tick
				first_shot_tick = tick
				state["aim"] = _units_by_id[target_id]["position"]
				_emit(tick, "boss_lock", {"source_id": boss["id"], "target_id": target_id, "position": state["aim"]})
			elif windup_elapsed == windup_ticks:
				_emit(tick, "boss_waiting", {"source_id": boss["id"]})
		var since_release := tick - first_shot_tick
		if first_shot_tick >= 0 and since_release % shot_gap == 0:
			var shot := floori(float(since_release) / shot_gap)
			if shot < Artillery.SHOT_COUNT:
				_fire_artillery_shell(state, tick, shot)


func _fire_artillery_shell(state: Dictionary, tick: int, shot: int) -> void:
	var boss: Dictionary = state["unit"]
	var origin: Vector2 = boss["position"]
	var destination := Artillery.scatter(origin, state["aim"], _rng)
	var projectile_id := "proj_%d" % _next_projectile_number
	_next_projectile_number += 1
	_projectiles.append({
		"id": projectile_id, "team": boss["team"], "kind": "boss_shell",
		"position": origin, "destination": destination,
		"target_id": state["target_id"], "source_id": boss["id"],
		"speed": Artillery.SHELL_SPEED, "damage": Artillery.SHELL_DAMAGE,
		"aoe_radius": Artillery.BLAST_RADIUS, "spawn_tick": tick,
	})
	_emit(tick, "boss_shell", {
		"source_id": boss["id"], "position": origin, "destination": destination,
		"shot": shot + 1, "shot_count": Artillery.SHOT_COUNT,
	})


func _artillery_snapshot() -> Array[Dictionary]:
	var current_tick := maxi(0, _tick - 1)
	var windup_ticks := _ticks_for_seconds(Artillery.WINDUP)
	var after_release_ticks := _ticks_for_seconds(Artillery.VOLLEY_INTERVAL) - windup_ticks
	var shot_gap := _ticks_for_seconds(Artillery.SHOT_INTERVAL)
	var firing_ticks := (Artillery.SHOT_COUNT - 1) * shot_gap + 1
	var aura_ticks := _ticks_for_seconds(Artillery.AURA_INTERVAL)
	var tier_ticks := _ticks_for_seconds(Artillery.AURA_TIER_SECONDS)
	var output: Array[Dictionary] = []
	for state in _artillery:
		var boss: Dictionary = state["unit"]
		if float(boss["hp"]) <= 0.0:
			continue
		var elapsed := current_tick - int(state["windup_start_tick"])
		var first_shot_tick := int(state["first_shot_tick"])
		var since_release := current_tick - first_shot_tick
		var is_firing := first_shot_tick >= 0 and since_release < firing_ticks
		var phase := "ready"
		var phase_remaining := 0
		var phase_duration := windup_ticks
		if elapsed < windup_ticks:
			phase = "windup"
			phase_remaining = windup_ticks - elapsed
		elif is_firing:
			phase = "firing"
			phase_duration = firing_ticks
			phase_remaining = firing_ticks - since_release
		elif first_shot_tick >= 0:
			phase = "cooldown"
			phase_duration = after_release_ticks - firing_ticks
			phase_remaining = after_release_ticks - since_release
		var recoil := maxf(0.0, 1.0 - float(since_release % shot_gap) / maxf(1.0, minf(7.0, shot_gap - 1.0))) if is_firing else 0.0
		var target_id: String = state["windup_target_id"] if phase == "windup" else ""
		var target: Dictionary = _units_by_id.get(target_id, {})
		var windup_target := {}
		if not target.is_empty() and float(target["hp"]) > 0.0:
			windup_target = {"id": target_id, "position": target["position"]}
		var exposure: Dictionary = state["aura_exposure"]
		var burning := {}
		for unit_id in exposure:
			var unit: Dictionary = _units_by_id[unit_id]
			if float(unit["hp"]) <= 0.0:
				continue
			var ticks := int(exposure[unit_id])
			burning[unit_id] = {
				"damage": Artillery.aura_damage(ticks, tier_ticks),
				"pulse": maxf(0.0, 1.0 - float(ticks % aura_ticks) / 5.0) if ticks >= aura_ticks else 0.0,
			}
		output.append({
			"id": boss["id"], "position": boss["position"], "body_size": boss["body_size"],
			"aura_radius": Artillery.AURA_RADIUS,
			"burning": burning,
			"phase": phase,
			"phase_remaining": phase_remaining * STEP,
			"phase_duration": phase_duration * STEP,
			"windup_target": windup_target,
			"aim": state["aim"] if is_firing else null,
			"recoil": recoil,
		})
	return output


func _live_target(unit: Dictionary) -> Variant:
	var target = super._live_target(unit)
	return null if target != null and target.get("untargetable", false) else target


func _live_target_in_dict(projectile: Dictionary) -> Variant:
	var target = super._live_target_in_dict(projectile)
	return null if target != null and target.get("untargetable", false) else target


func _unit_can_attack(unit: Dictionary, target: Dictionary) -> bool:
	return (class_combat == null or not class_combat.constrained(unit)) and not unit.get("stunned", false) and (_healers == null or unit.get("class_id") != Priest.ID) and not bool(target.get("untargetable", false)) and super._unit_can_attack(unit, target)


func _fire_warrior_rain(source_id: String, destination: Vector2, radius: float, damage: float, tick: int) -> void:
	var id := "proj_%d" % _next_projectile_number
	_next_projectile_number += 1
	_projectiles.append({
		"id": id, "team": TEAM_BLUE, "kind": "warrior_rain", "source_id": source_id,
		"position": destination - Vector2(0.0, 2.0), "destination": destination,
		"target_id": "", "speed": 9.0, "damage": damage, "aoe_radius": radius, "spawn_tick": tick,
	})


func _attack_kind(unit: Dictionary) -> String:
	if unit.has(MageBoss.MINION_SECONDARY_DAMAGE_FIELD):
		return "fireball"
	return super._attack_kind(unit)


func _release_attack(unit: Dictionary, target: Dictionary, tick: int, pending_damage: Array) -> void:
	var projectile_count := _projectiles.size()
	super._release_attack(unit, target, tick, pending_damage)
	var is_mage_boss: bool = unit.get("boss") == MageBoss.PROFILE
	if _projectiles.size() <= projectile_count or (not is_mage_boss and not unit.has(MageBoss.MINION_SECONDARY_DAMAGE_FIELD)):
		return
	var projectile: Dictionary = _projectiles.back()
	var destination: Vector2 = projectile["destination"]
	if is_mage_boss:
		destination += Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 0.65)
	projectile["kind"] = "mage_boss_shell"
	projectile[MageBoss.SECONDARY_BLAST_FIELD] = unit[MageBoss.SECONDARY_BLAST_FIELD]
	projectile[MageBoss.PRIMARY_HEAL_FIELD] = unit[MageBoss.PRIMARY_HEAL_FIELD]
	projectile[MageBoss.MINION_SECONDARY_DAMAGE_FIELD] = unit.get(MageBoss.MINION_SECONDARY_DAMAGE_FIELD, MageBoss.SECONDARY_DAMAGE)
	projectile["destination"] = destination
	_events.back()["destination"] = destination
	_events.back()["kind"] = "mage_boss_shell"


func _explode(projectile: Dictionary, center: Vector2, tick: int, pending_damage: Array) -> void:
	if projectile.get("kind") == TankBoss.NUKE:
		_tank_bosses[projectile["source_id"]].impact(self, center, tick, pending_damage)
		return
	var first := pending_damage.size()
	var first_event := _events.size()
	super._explode(projectile, center, tick, pending_damage)
	if projectile.get("kind") == "warrior_rain" and _events.size() > first_event:
		_events[first_event]["kind"] = "warrior_rain"
	var secondary := bool(projectile.get(MageBoss.SECONDARY_BLAST_FIELD, false))
	var heal_amount := float(projectile.get(MageBoss.PRIMARY_HEAL_FIELD, 0))
	if not secondary and heal_amount <= 0.0:
		return
	var radius := maxf(0.0, float(projectile["aoe_radius"]) - MageBoss.SECONDARY_RADIUS_REDUCTION)
	var centers: Array[Vector2] = []
	var healing: Array[Dictionary] = []
	for index in range(first, pending_damage.size()):
		var hit: Dictionary = pending_damage[index]
		if heal_amount > 0.0:
			healing.append({
				"source_id": hit["source_id"], "target_id": hit["target_id"],
				"amount": heal_amount, "kind": "mage_boss_primary_heal",
			})
		if not secondary:
			continue
		centers.append(hit["position"])
		_emit(tick, "hit", {
			"source_id": projectile["source_id"], "target_id": hit["target_id"],
			"position": hit["position"], "aoe_radius": radius, "kind": "mage_boss_secondary_blast",
		})
	if float(projectile["damage"]) <= 0.0:
		pending_damage.resize(first)
	pending_damage.append_array(healing)
	if centers.is_empty():
		return
	var secondary_damage := float(projectile.get(MageBoss.MINION_SECONDARY_DAMAGE_FIELD, MageBoss.SECONDARY_DAMAGE))
	# Count overlaps from the original hits only, and show one damage number per unit.
	for target in _units:
		if target["team"] == projectile["team"] or float(target["hp"]) <= 0.0:
			continue
		var hits := 0
		for origin in centers:
			if Hurt.area_hits(origin, radius, target):
				hits += 1
		if hits > 0:
			pending_damage.append({
				"source_id": projectile["source_id"], "target_id": target["id"],
				"position": target["position"], "amount": hits * secondary_damage,
				"kind": "mage_boss_secondary_blast",
			})


func _apply_damage(pending_damage: Array, tick: int) -> void:
	for boss in _warrior_bosses.values():
		boss.filter_damage(pending_damage)
	if _mage_bosses.is_empty():
		_apply_direct_damage(pending_damage, tick)
		if not _tank_bosses.is_empty() or not _priest_bosses.is_empty():
			_settle_tank_bosses(tick)
			_refresh_boss_obstacles()
		return
	var direct: Array = []
	for entry in pending_damage:
		if entry.get("kind") == "mage_boss_primary_heal":
			var target: Dictionary = _units_by_id.get(entry["target_id"], {})
			MageBoss.heal(self, String(entry["source_id"]), target, float(entry["amount"]), tick)
			continue
		var boss = _mage_bosses.get(entry["target_id"])
		if boss == null:
			direct.append(entry)
		else:
			boss.queue_damage(float(entry["amount"]), tick)
	for boss in _mage_bosses.values():
		boss.collect_damage(self, tick, direct)
	_apply_direct_damage(direct, tick)
	for boss in _mage_bosses.values():
		boss.settle(self, tick)
	_settle_tank_bosses(tick)
	_refresh_boss_obstacles()


# Resolve each recipient separately, including
# multiple simultaneous impacts, before the parent records the damage and death.
func _damage_amount(entry: Dictionary, target: Dictionary) -> float:
	if not _expedition:
		return super._damage_amount(entry, target)
	var source: Dictionary = _units_by_id[entry.source_id]
	var raw := float(entry.amount)
	if _monster_skills != null and entry.kind == "arrow" and target.team == TEAM_BLUE and _monster_skills.deflects_arrow(target):
		raw *= 0.55
	if class_combat == null and source.team == TEAM_RED and source.get("oil", false) and entry.kind in ["melee", "arrow", "fireball"]:
		raw *= 1.06
	var armor := maxf(0.0, float(target.get("armor", 0.0)) - float(source.get("armor_penetration", 0.0)))
	if entry.kind != "share" and raw > 0.0 and target.get("first_hit_guard", false):
		raw *= 0.70
		target.first_hit_guard = false
	var amount := raw
	if entry.kind != "share":
		amount *= float(source.get("power_factor", 1.0))
		if class_combat != null:
			if entry.kind in ["arrow", "melee", "fireball"] and source.has("energy"):
				var release := int(entry.get("release_tick", _tick))
				if source.get("last_energy_release", -2) != release:
					source["last_energy_release"] = release
					effects.gain(source, float(source.get("release_energy", 0)))
			var scaled := entry.duplicate()
			scaled.amount = amount
			amount = class_combat.mitigate(scaled, target)
		else:
			amount *= 100.0 / (100.0 + armor)
		if not target.effects.is_empty():
			amount = effects.redirect(self, target, entry, amount)
	elif class_combat != null:
		amount = class_combat.strip(target, amount)
	if not target.effects.is_empty():
		amount = effects.absorb(self, target, amount)
	amount = minf(float(target.hp), amount)
	entry.actual = amount
	var remaining := float(target.hp) - amount
	if amount > 0.0 and remaining > 0.0 and remaining < target.max_hp * 0.5 and target.get("low_hp_regen", false):
		target.low_hp_regen = false
		target["regen_tick"] = _tick + _ticks_for_seconds(2.0)
		target["regen_left"] = 2
		_regen_units.append(target)
	return amount


# Environmental and equipment recovery do not build priest saturation or revive.
func _recover(unit: Dictionary, percent: int, tick: int, kind: String) -> void:
	if unit.hp <= 0 or unit.hp >= unit.max_hp:
		return
	var amount := minf(unit.max_hp - unit.hp, ceilf(unit.max_hp * percent / 100.0))
	unit.hp += amount
	_emit(tick, "heal", {"source_id": unit.id, "target_id": unit.id, "position": unit.position,
		"from": unit.position, "amount": amount, "kind": kind})


func _resolve_recovery(tick: int) -> void:
	for index in range(_regen_units.size() - 1, -1, -1):
		var unit := _regen_units[index]
		if tick >= unit.regen_tick:
			_recover(unit, 4, tick, "armor_regen")
			unit.regen_left -= 1
			unit.regen_tick += _ticks_for_seconds(2.0)
		if unit.hp <= 0 or unit.regen_left <= 0:
			_regen_units.remove_at(index)
	if tick != _tent_tick:
		return
	_tent_tick = -1
	var patient := {}
	for unit in _units:
		if unit.team != TEAM_RED or unit.hp <= 0 or unit.hp >= unit.max_hp:
			continue
		if patient.is_empty() or unit.hp * patient.max_hp < patient.hp * unit.max_hp:
			patient = unit
	if not patient.is_empty():
		_recover(patient, int(HeroKits.CATALOG.data.camp_progression.tent_pct[_tent_level]), tick, "camp_tent")


func _apply_direct_damage(pending: Array, tick: int) -> void:
	if not _priest_bosses.is_empty() and not pending.is_empty():
		pending = PriestBoss.resolve_damage(self, pending, _priest_bosses, tick)
	if effects != null and not effects.active.is_empty() and not pending.is_empty():
		for hit: Dictionary in pending:
			super._apply_damage([hit], tick)
			if hit.has("_share"):
				super._apply_damage([hit._share], tick)
				hit.erase("_share")
		return
	super._apply_damage(pending, tick)


func _settle_tank_bosses(tick: int) -> void:
	for boss in _tank_bosses.values():
		boss.settle(self, tick)


func _refresh_boss_obstacles() -> void:
	var blocking := 0
	for boss in _mage_bosses.values() + _tank_bosses.values() + _priest_bosses.values():
		if float(boss.unit["hp"]) > 0.0:
			blocking += 1
	if blocking != _blocking_bosses:
		_blocking_bosses = blocking
		_map = _map_with_boss_obstacles() if blocking > 0 else _base_map
		_reset_terrain()


## Death blasts only hit the red team and resolve before any death healing.
func _apply_minion_death_blasts(pending_damage: Array, tick: int) -> void:
	_apply_direct_damage(pending_damage, tick)


func _map_with_boss_obstacles() -> Dictionary:
	var map := _base_map.duplicate()
	var rows: Array = _base_map.get("terrain", []).duplicate()
	if rows.is_empty():
		rows.resize(int(map["height"]))
		rows.fill(".".repeat(int(map["width"])))
	for boss in _mage_bosses.values() + _tank_bosses.values() + _priest_bosses.values():
		if float(boss.unit["hp"]) <= 0.0:
			continue
		var anchor: Vector2i = boss.anchor
		var side := int(boss.unit["body_size"].x)
		for y in range(anchor.y, anchor.y + side):
			var row: String = rows[y]
			rows[y] = row.substr(0, anchor.x) + "#".repeat(side) + row.substr(anchor.x + side)
	map["terrain"] = rows
	return map


func _emit(tick: int, event_type: String, data: Dictionary) -> Dictionary:
	if _expedition:
		if event_type == "damage":
			data["lethal"] = float(_units_by_id[data.target_id].hp) <= 0.0
		elif event_type == "heal" and data.get("kind") == Priest.HEAL_KIND and data.amount > 0:
			var actor: Dictionary = _units_by_id[data.source_id]
			effects.gain(actor, float(actor.get("release_energy", 0)))
		if event_type == "attack":
			data["attack_seq"] = _units_by_id[data.source_id].release_index
	if event_type == "damage" and not _tank_bosses.is_empty() and data.get("kind") == TankBoss.POISON:
		var boss = _tank_bosses.get(data["source_id"])
		var target: Dictionary = _units_by_id[data["target_id"]]
		# Living targets lost the full amount. A lethal tick cannot be refunded.
		if boss != null and float(target["hp"]) > 0.0:
			boss.record_poison_damage(data["target_id"], float(data["amount"]))
	if event_type == "damage" and not _warrior_bosses.is_empty() and float(data["amount"]) == 0.0:
		if _warrior_bosses.has(data["target_id"]):
			return {}
	if event_type == "damage" and data.get("kind") == "mage_boss_delayed":
		return {}
	if not _mage_bosses.is_empty() and event_type == "hit" and data.get("kind") == "fireball":
		var spell_source: Dictionary = _units_by_id.get(data.get("source_id"), {})
		if spell_source.get("boss") == MageBoss.PROFILE or spell_source.has(MageBoss.MINION_SECONDARY_DAMAGE_FIELD):
			data["kind"] = "mage_boss_shell"
	# The aura goes through ordinary damage/death resolution. Its tick damage
	# is visible in HP and the ground effect, without one popup per unit per tick.
	if event_type == "damage" and data.get("kind") == "boss_aura":
		return {}
	if not _artillery.is_empty() and event_type == "hit" and data.get("kind") == "fireball":
		var source: Dictionary = _units_by_id.get(data.get("source_id"), {})
		if source.get("boss") == Artillery.PROFILE:
			data["kind"] = "boss_shell"
	return super._emit(tick, event_type, data)


func _finish_wave(tick: int, outcome: String) -> void:
	if _status == "finished":
		return
	_status = "finished"
	_result = outcome
	if outcome == "clear" and _phase == "victory_tail":
		_phase = "finished"
	_emit(
		tick,
		"result",
		{"result": outcome, "reason": _reason, "wave_index": _wave_index + 1}
	)


func _live_count(team: String) -> int:
	var count := 0
	for unit in _units:
		if float(unit["hp"]) <= 0.0 or unit.get("boss") == WarriorBoss.CLONE:
			continue
		if String(unit["team"]) == team:
			count += 1
	return count


func _live_enemy_count() -> int:
	return _live_count(TEAM_BLUE)


## 箭需要活靶；可触发二次爆炸的炮弹即使主爆炸伤害为零，也可能造成伤害。
func _has_pending_team_damage(team: String) -> bool:
	if team == TEAM_RED:
		for boss in _mage_bosses.values():
			if boss.has_pending_damage():
				return true
	for projectile in _projectiles:
		if String(projectile.get("team", "")) != team:
			continue
		if float(projectile.get("damage", 0.0)) <= 0.0 and not bool(projectile.get(MageBoss.SECONDARY_BLAST_FIELD, false)):
			continue
		if String(projectile.get("kind", "")) == "arrow" and _live_target_in_dict(projectile) == null:
			continue
		return true
	return false


## 索敌：与父类同一骨架（attackable 带 -> bounded 路线带 -> stage 协议），
## 只把末尾的 RNG 抽样换成 _deterministic_pick()。
func _select_enemy_id(unit: Dictionary, unit_index: int = -1) -> String:
	if _healers != null and unit["class_id"] == Priest.ID:
		return Priest.select_target(self, unit)
	if unit.get("boss") in [Artillery.PROFILE, TankBoss.PROFILE, PriestBoss.PROFILE, WarriorBoss.PROFILE, WarriorBoss.CLONE, "warrior_totem"]:
		_stage_selected_attackable = false
		return ""
	if unit.get("attack_target_locked", false):
		var locked = _live_target(unit)
		if locked != null and _unit_can_attack(unit, locked):
			_stage_selected_attackable = true
			return String(locked.id)
		unit["attack_target_locked"] = false
	_ensure_terrain()
	_target_bound_stats["selections"] += 1
	var attackable_ids: Array[String] = []
	var attackable_edges: Array = []
	var best_edge := INF
	for other_index in _units.size():
		var other: Dictionary = _units[other_index]
		if float(other["hp"]) <= 0.0 or String(other["team"]) == String(unit["team"]) or bool(other.get("untargetable", false)):
			continue
		if not _stage_or_unit_can_attack(unit, unit_index, other, other_index):
			continue
		attackable_ids.append(String(other["id"]))
		var edge := _stage_or_edge_distance(unit, unit_index, other, other_index)
		attackable_edges.append(edge)
		best_edge = minf(best_edge, edge)
	if not attackable_ids.is_empty():
		_stage_selected_attackable = true
		return _deterministic_pick(unit, _epsilon_candidates(attackable_ids, attackable_edges, best_edge))
	_stage_selected_attackable = false
	if _unit_is_fixed(unit) or float(unit["move_speed"]) <= 0.0:
		return ""
	var route_ids: Array[String] = []
	var route_distances: Array = []
	var route_edges: Array = []
	var prefetched_id := ""
	var prefetched_distance := INF
	var previous = _live_target(unit)
	if previous != null:
		prefetched_id = String(previous["id"])
		prefetched_distance = _distance_to_attack(unit, previous)
		_target_bound_stats["prefetches"] += 1
	var best_route := prefetched_distance if is_finite(prefetched_distance) else INF
	for other_index in _units.size():
		var other: Dictionary = _units[other_index]
		if float(other["hp"]) <= 0.0 or String(other["team"]) == String(unit["team"]) or bool(other.get("untargetable", false)):
			continue
		var edge := _stage_or_edge_distance(unit, unit_index, other, other_index)
		var lower := maxf(0.0, edge - float(unit["range"]))
		var cutoff := best_route + _target_epsilon + 1.0e-4
		if is_finite(best_route) and lower > cutoff:
			_target_bound_stats["enemy_lower_prunes"] += 1
			continue
		var distance := INF
		if String(other["id"]) == prefetched_id:
			distance = prefetched_distance
		else:
			distance = _terrain.distance_to_attack_bounded(unit, other, cutoff)
			_target_bound_stats["bounded_queries"] += 1
		if not is_finite(distance) or distance < 0.0:
			continue
		route_ids.append(String(other["id"]))
		route_distances.append(distance)
		route_edges.append(edge)
		best_route = minf(best_route, distance)
	if best_route == INF:
		return ""
	var nearest_routes := _epsilon_candidates(route_ids, route_distances, best_route)
	if nearest_routes.size() <= 1:
		return _deterministic_pick(unit, nearest_routes)
	var best_route_edge := INF
	for index in route_ids.size():
		if nearest_routes.has(route_ids[index]):
			best_route_edge = minf(best_route_edge, float(route_edges[index]))
	var final_ids: Array[String] = []
	for index in route_ids.size():
		if nearest_routes.has(route_ids[index]) and float(route_edges[index]) - best_route_edge < _target_epsilon:
			final_ids.append(route_ids[index])
	return _deterministic_pick(unit, final_ids)


## 零随机平局决策（契约 CONTRACT.md 第 19 条 / API.md §2）：
## 1) 单候选直接返回；2) forward = red?(1,0):(-1,0)；
## 3) cos = dot/len（len==0 => 1）、sin_abs = |cross|/len、cross = fx*dy - fy*dx；
## 4) 升序键：-cos、sin_abs、cross<=0（true 劣：cross>0 = 顺时针侧，红向下/蓝向上）、
##    稳定自然 id 键。禁止 atan2、禁止 RNG。
func _begin_windups(tick: int) -> void:
	for unit in _units:
		if float(unit["hp"]) <= 0.0:
			continue
		var phase := String(unit["phase"])
		if phase == "windup" or phase == "backswing":
			continue
		var windup_ticks := int(unit["windup_ticks"])
		var start_at := int(unit["next_release_tick"]) - windup_ticks
		if int(unit["backswing_end_tick"]) > start_at:
			start_at = int(unit["backswing_end_tick"])
		if tick < start_at:
			continue
		var target = _live_target(unit)
		if target == null or not _unit_can_attack(unit, target):
			continue
		unit["target_id"] = _windup_target_id(unit, target)
		unit["phase"] = "windup"
		unit["attack_target_locked"] = true
		unit["release_tick"] = tick + windup_ticks
		if _expedition:
			_emit(tick, "windup", {
				"source_id": unit.id, "target_id": unit.target_id, "position": unit.position,
				"release_tick": unit.release_tick, "attack_seq": int(unit.get("release_index", 0)) + 1,
			})


## 候选必须比当前目标近超过 epsilon，之后才按通常的等距规则决胜。
func _windup_target_id(unit: Dictionary, target: Dictionary) -> String:
	if class_combat != null and class_combat.preferred(unit, "") == target.id:
		return target.id
	var cutoff := _edge_distance(unit, target) - _target_epsilon
	var ids: Array[String] = []
	var distances: Array = []
	var nearest := INF
	for other in _units:
		if other["team"] == unit["team"] or float(other["hp"]) <= 0.0:
			continue
		var distance := _edge_distance(unit, other)
		if distance < cutoff and _unit_can_attack(unit, other):
			ids.append(String(other["id"]))
			distances.append(distance)
			nearest = minf(nearest, distance)
	if ids.is_empty():
		return String(target["id"])
	return _pick_windup_candidate(unit, _epsilon_candidates(ids, distances, nearest))



## 只有同帧、位置尚未提交时调用方才可传已知值；调用方本轮只传 KNOWN_ATTACK_FALSE。
func _position_toward(unit: Dictionary, target: Dictionary, known_attackable: int = KNOWN_ATTACK_UNKNOWN) -> Vector2:
	var position: Vector2 = unit["position"]
	var move_speed := float(unit["move_speed"])
	if move_speed <= 0.0:
		return position
	var route := _movement_route(unit, target, known_attackable)
	if not bool(route.get("reachable", false)):
		return position
	var path: Array = route.get("path", [])
	if path.is_empty():
		return position
	var travel := move_speed * STEP
	# 受击边缘距离每移动一格最多减少一格。远离射程时跳过线段裁剪。
	var stop_target: Variant = null
	var reach := 0.0
	if Hurt.area_hits(position, float(unit["range"]) + travel, target):
		stop_target = target
		reach = Hurt.attack_reach(unit, target)
	var next_position := _advance_until_range(position, path, travel, stop_target, reach)
	if _route_end_reached(position, path) and not _known_can_attack(unit, target, known_attackable):
		# 旧路径终点已到但目标已离开可攻击范围：立即作废缓存并重算一次
		# （本帧最多两次寻路，不是每帧全图搜）。
		_route_cache.erase(String(unit["id"]))
		var fresh := _movement_route(unit, target, known_attackable)
		if bool(fresh.get("reachable", false)):
			var fresh_path: Array = fresh.get("path", [])
			if not fresh_path.is_empty():
				next_position = _advance_until_range(position, fresh_path, travel, stop_target, reach)
	return next_position


func _advance_until_range(
	position: Vector2, path: Array, distance: float, attack_target: Variant = null, reach: float = 0.0
) -> Vector2:
	if path.is_empty() or distance <= 0.0:
		return position
	var next_position: Vector2 = (_terrain as V2StableTerrain).advance(position, path, distance, attack_target, reach)
	if not is_finite(next_position.x) or not is_finite(next_position.y):
		return position
	return _clamp_position(next_position)


func _pick_windup_candidate(unit: Dictionary, ids: Array[String]) -> String:
	return _deterministic_pick(unit, ids)


func _deterministic_pick(unit: Dictionary, ids: Array) -> String:
	if ids.is_empty():
		return ""
	if ids.size() == 1:
		return String(ids[0])
	var forward := Vector2(1.0, 0.0)
	if String(unit.get("team", "")) == TEAM_BLUE:
		forward = Vector2(-1.0, 0.0)
	var origin: Vector2 = unit.get("position", Vector2.ZERO) as Vector2
	var best_id := ""
	var best_key: Array = []
	for raw_id in ids:
		var other_id := String(raw_id)
		var other_value = _units_by_id.get(other_id, null)
		if not (other_value is Dictionary):
			continue
		var other: Dictionary = other_value as Dictionary
		var other_position: Vector2 = other.get("position", Vector2.ZERO) as Vector2
		var delta := other_position - origin
		var length := delta.length()
		var cos_value := 1.0
		var sin_abs := 0.0
		var cross := 0.0
		if length > EPSILON:
			cos_value = forward.dot(delta) / length
			cross = forward.x * delta.y - forward.y * delta.x
			sin_abs = absf(cross) / length
		var parts := _natural_parts(other_id)
		var key: Array = [
			-cos_value,
			sin_abs,
			0 if cross > 0.0 else 1,
			int(parts[0]),
			String(parts[1]),
			String(parts[2]),
			other_id,
		]
		if best_id.is_empty() or _key_less(key, best_key):
			best_id = other_id
			best_key = key
	return best_id


## 兜底：v2 索敌零随机。父类此处用 RNG 抽样；正常路径不会走到（已换 _deterministic_pick）。
func _pick_candidate(ids: Array) -> String:
	var best := ""
	for raw_id in ids:
		var unit_id := String(raw_id)
		if best.is_empty() or _natural_less(unit_id, best):
			best = unit_id
	return best


## 用 v2 稳定排序地形重建查询器（复制父类 _reset_terrain 的提交顺序，只换类型）。
func _reset_terrain() -> void:
	_terrain = V2StableTerrain.new()
	_terrain.configure_source_visibility(_source_cells_enabled, _source_blocker_enabled, _source_cell_divisions)
	_terrain.configure(_map)
	_terrain_map = _map
	_terrain_ready = true
	_route_cache.clear()
	_point_route_cache.clear()
	_close_stage()
	_target_bound_stats = {"selections": 0, "prefetches": 0, "enemy_lower_prunes": 0, "bounded_queries": 0}
	_stage_builds = 0
	_stage_attack_pairs = 0
	_stage_edge_pairs = 0
	_stage_selected_results = 0
	_stage_known_skips = 0
	_stage_fallbacks = 0
	var options := [_source_cells_enabled, _source_blocker_enabled, _source_cell_divisions, true]
	if _navigation_cache != null and _navigation_cache.restore(_terrain, _map, options):
		return
	_prepare_navigation()
	if _navigation_cache != null:
		_navigation_cache.capture(_terrain, _map, options)


# ---------------------------------------------------------------------------
# 单位构造 / setup 结构辅助
# ---------------------------------------------------------------------------

## 字段与父类 start() 构造的单位完全一致；stats 缺省值由职业 point 数值补齐。
func _make_unit(
	unit_id: String,
	team: String,
	class_id: String,
	position: Vector2,
	stats: Dictionary,
	classes: Dictionary,
	fixed: bool = false
) -> Dictionary:
	var merged := _merged_stats(class_id, stats, classes)
	var body_size: Vector2 = _resolve_body_size({}, merged)
	var hurt: Dictionary = _resolve_hurt_fields({}, merged, body_size)
	var windup_ticks: int = _ticks_for_seconds(float(merged.get("windup", 0.0)))
	# Pre-five-class saves retain their original melee contact timing.
	if merged.get("legacy_pose", false) and windup_ticks == 0 and class_id in ["tank", "warrior"]:
		windup_ticks = _ticks_for_seconds(CONTACT_WINDUP)
	var backswing_ticks: int = _ticks_for_seconds(float(merged.get("backswing", 0.0)))
	var interval_ticks: int = _ticks_for_seconds(float(merged.get("attack_interval", 0.0)))
	if interval_ticks < windup_ticks + backswing_ticks:
		interval_ticks = windup_ticks + backswing_ticks
	if interval_ticks < 1:
		interval_ticks = 1
	var unit: Dictionary = merged.duplicate(true)
	unit.merge(
		{
			"id": unit_id,
			"team": team,
			"class_id": class_id,
			"position": position,
			"body_size": body_size,
			"hurt_shape": String(hurt["hurt_shape"]),
			"hurt_radius": float(hurt["hurt_radius"]),
			"hp": float(merged.get("hp", 0.0)),
			"max_hp": float(merged.get("hp", 0.0)),
			"range": float(merged.get("range", 0.0)),
			"damage": float(merged.get("damage", 0.0)),
			"attack_interval": float(merged.get("attack_interval", 0.0)),
			"windup": float(merged.get("windup", 0.0)),
			"backswing": float(merged.get("backswing", 0.0)),
			"move_speed": float(merged.get("move_speed", 0.0)),
			"projectile_speed": float(merged.get("projectile_speed", 0.0)),
			"aoe_radius": float(merged.get("aoe_radius", 0.0)),
			"windup_ticks": windup_ticks,
			"backswing_ticks": backswing_ticks,
			"interval_ticks": interval_ticks,
			"target_id": "",
			"attack_target_locked": false,
			"phase": "idle",
			"next_release_tick": 0,
			"backswing_end_tick": 0,
			"release_tick": 0,
			"retarget_tick": 0,
			"dead": false,
			"fixed": fixed,
		},
		true
	)
	return unit


func _unit_index(unit_id: String) -> int:
	for index in _units.size():
		if String(_units[index]["id"]) == unit_id:
			return index
	return -1
