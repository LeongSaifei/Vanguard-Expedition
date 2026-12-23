extends RefCounted
## Handles battle-board input, deployment targets and tactical overlays.


const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ArtRenderer = preload("res://scripts/battle_art/board_art_renderer.gd")
const ArtLayout = preload("res://scripts/battle_art/board_art_layout.gd")
const ArtConfig = preload("res://scripts/battle_art/board_art_config.gd")
const NavTerrain = preload("res://scripts/battle_core/point_circle/terrain.gd")
const Priest = preload("res://scripts/battle_core/pve_v2/priest.gd")
const HurtGeo = preload("res://scripts/battle_core/point_circle/hurt_geometry.gd")


static func _cancel_deploy_drag(host: Control) -> void:
	var dirty  = not host._dragging_unit_id.is_empty() or not host._bench_drag.is_empty()
	if host._sprites.has(host._dragging_unit_id):
		host._sprites[host._dragging_unit_id].previous_board_position = Vector2.INF
	host._dragging_unit_id = ""
	host._dragging_hero_id = ""
	host._dragging_class_id = ""
	host._dragging_can_fixed = false
	host._dragging_origin_cell = Vector2i(-1, -1)
	host._drag_hover_cell = Vector2i(-1, -1)
	host._bench_drag = {}
	if not dirty:
		return
	host.mouse_default_cursor_shape = Control.CURSOR_ARROW
	host._sync_sprites()
	host.queue_redraw()
	if is_instance_valid(host._overlay):
		host._overlay.queue_redraw()


static func _unit_at(host: Control, at: Vector2, red_only := false) -> Dictionary:
	# A deployed unit owns the tile at its feet even when the next row's sprite covers it.
	if host.is_deploying():
		var tile := ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), at)
		for ally: Dictionary in host.snapshot.get("units", []):
			if ally.get("team") == "red" and ally.get("hp", 0) > 0 and Vector2i(ally.position.floor()) == tile:
				return ally
	if host.snapshot.is_empty():
		return {}
	var best: Dictionary = {}
	var best_dist  := 1e9
	for unit in host.snapshot.get("units", []):
		if not unit is Dictionary or float(unit.get("hp", 0.0)) <= 0.0:
			continue
		if red_only and String(unit.get("team", "")) != "red":
			continue
		var id  = host._unit_key(unit)
		var sprite: AnimatedSprite2D = host._sprites.get(id)
		var foot  = sprite.position if sprite != null else host._board_rect().position + (unit.get("position", Vector2.ZERO) as Vector2) * host._cell_size()
		var h  := maxf(26.0, host._head_height(id))
		var w  := clampf(h * 0.72, 22.0, 64.0)
		var hit_rect  := Rect2(foot - Vector2(w * 0.5, h), Vector2(w, h + 6.0))
		if hit_rect.has_point(at):
			var d  := at.distance_squared_to(hit_rect.get_center())
			if d < best_dist:
				best_dist = d
				best = unit
	# 若未直接点中立绘矩形，按所在格宽容命中任意存活单位（含敌方小体型魔物），令战前与战中悬停预览路径更跟手
	if best.is_empty():
		var hit_cell  := ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), at)
		var cell_best_dist  := 1e9
		for unit in host.snapshot.get("units", []):
			if not unit is Dictionary or float(unit.get("hp", 0.0)) <= 0.0:
				continue
			if red_only and String(unit.get("team", "")) != "red":
				continue
			var pos: Vector2 = unit.get("position", Vector2.ZERO)
			if Vector2i(floori(pos.x), floori(pos.y)) == hit_cell:
				var center_px  = host._board_rect().position + pos * host._cell_size()
				var d  := at.distance_squared_to(center_px)
				if d < cell_best_dist:
					cell_best_dist = d
					best = unit
	return best


static func _deploy_hover_state(host: Control, cell: Vector2i) -> Dictionary:
	if host.snapshot.is_empty():
		return {"valid": false, "swap": false, "recall": false, "reason": ""}
	var map_data: Dictionary = host.snapshot.get("map", {})
	var width  := int(map_data.get("width", 0))
	var height  := int(map_data.get("height", 0))
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return {"valid": false, "swap": false, "recall": true, "reason": ""}
	var t  := ArtConfig.terrain(map_data, cell)
	if ArtRenderer.deployment(map_data, cell) != "1":
		return {"valid": false, "swap": false, "recall": true, "reason": ""}
	if t == "#":
		return {"valid": false, "swap": false, "recall": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_2")}
	if t == "F" and not host._dragging_can_fixed:
		return {"valid": false, "swap": false, "recall": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_4")}
	var swap  := false
	for unit in host.snapshot.get("units", []):
		if not unit is Dictionary or String(unit.get("team", "")) != "red":
			continue
		if host._unit_key(unit) == host._dragging_unit_id:
			continue
		var pos: Vector2 = unit.get("position", Vector2.ZERO)
		var ucell  := Vector2i(floori(pos.x), floori(pos.y))
		if ucell == cell:
			var origin_t  := ArtConfig.terrain(map_data, host._dragging_origin_cell)
			if origin_t == "F" and not bool(unit.get("can_fixed", false)):
				return {"valid": false, "swap": false, "recall": false, "reason": GameText.battle_ui("expedition.is_cell_deployable.reason_4")}
			swap = true
			break
	return {"valid": true, "swap": swap, "recall": false, "reason": ""}


static func _bench_hover_state(host: Control, cell: Vector2i, data: Dictionary) -> Dictionary:
	var hero_id := String(data.get("hero_id", ""))
	var eligible := false
	for entry in host.snapshot.get("bench_members", []):
		if entry is Dictionary and String(entry.get("id", "")) == hero_id:
			eligible = cell in entry.get("deploy_targets", [])
			break
	if not eligible:
		return {"valid": false, "swap": false}
	var swap  := false
	for unit in host.snapshot.get("units", []):
		if not unit is Dictionary or String(unit.get("team", "")) != "red":
			continue
		var pos: Vector2 = unit.get("position", Vector2.ZERO)
		if Vector2i(floori(pos.x), floori(pos.y)) == cell:
			swap = true
			break
	return {"valid": true, "swap": swap}


static func _can_drop_data(host: Control, at: Vector2, data: Variant) -> bool:
	if not host.is_deploying() or not data is Dictionary or String(data.get("kind", "")) != "bench_hero":
		if not host._bench_drag.is_empty():
			host._bench_drag = {}
			host.queue_redraw()
			if is_instance_valid(host._overlay):
				host._overlay.queue_redraw()
		return false
	host._bench_drag = data
	host._drag_screen_pos = at
	host._drag_hover_cell = ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), at)
	host.queue_redraw()
	if is_instance_valid(host._overlay):
		host._overlay.queue_redraw()
	return true


static func _drop_data(host: Control, at: Vector2, data: Variant) -> void:
	if not host.is_deploying() or not data is Dictionary or String(data.get("kind", "")) != "bench_hero":
		host._bench_drag = {}
		return
	var target_cell  := ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), at)
	var state  = _bench_hover_state(host, target_cell, data)
	var hero_id  := String(data.get("hero_id", ""))
	host._bench_drag = {}
	host._drag_hover_cell = Vector2i(-1, -1)
	host.queue_redraw()
	if is_instance_valid(host._overlay):
		host._overlay.queue_redraw()
	if bool(state.valid) and not hero_id.is_empty():
		host.sfx_requested.emit("wood", -15.0, 0)
		host.bench_drop_requested.emit(hero_id, target_cell)


static func _gui_input(host: Control, event: InputEvent) -> void:
	if not host.camera_enabled or host.snapshot.is_empty():return
	if event is InputEventMouseButton:
		if host.is_deploying() and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var ally  = _unit_at(host, event.position, true)
				if not ally.is_empty():
					host._dragging_unit_id = host._unit_key(ally)
					host._dragging_hero_id = str(ally.get("hero_id", host._dragging_unit_id))
					host._dragging_class_id = str(ally.get("class_id", "warrior"))
					host._dragging_can_fixed = bool(ally.get("can_fixed", host._dragging_class_id in ["archer", "mage"]))
					host._dragging_range = float(ally.get("range", 1.2))
					var upos: Vector2 = ally.get("position", Vector2.ZERO)
					host._dragging_origin_cell = Vector2i(floori(upos.x), floori(upos.y))
					host._drag_screen_pos = event.position
					host._drag_hover_cell = ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), event.position)
					host.mouse_default_cursor_shape = Control.CURSOR_DRAG
					host.sfx_requested.emit("paper", -18.0, 0)
					host.queue_redraw()
					if is_instance_valid(host._overlay):
						host._overlay.queue_redraw()
					host.accept_event()
					return
				var clicked_any  = _unit_at(host, event.position, false)
				if not clicked_any.is_empty():
					var cid  = host._unit_key(clicked_any)
					host.sfx_requested.emit("paper", -18.0, 0)
					host.set_pinned_unit("" if host._pinned_unit_id == cid else cid)
					host.accept_event()
					return
				elif not host._pinned_unit_id.is_empty():
					host.set_pinned_unit("")
					host.accept_event()
					return
			else:
				if not host._dragging_unit_id.is_empty():
					_finish_deploy_drag(host, event.position)
					host.accept_event()
					return
		elif not host.is_deploying() and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var clicked  = _unit_at(host, event.position, false)
			if not clicked.is_empty():
				var uid  = host._unit_key(clicked)
				host.sfx_requested.emit("paper", -18.0, 0)
				host.set_pinned_unit("" if host._pinned_unit_id == uid else uid)
				host.accept_event()
				return
			elif not host._pinned_unit_id.is_empty():
				host.set_pinned_unit("")
				host.accept_event()
				return
		if host.is_deploying() and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var ally_rc  = _unit_at(host, event.position, true)
			if not ally_rc.is_empty():
				var recall_id  := str(ally_rc.get("hero_id", ""))
				if not recall_id.is_empty():
					host.sfx_requested.emit("wood", -16.0, 0)
					host.deployment_recall_requested.emit(recall_id)
					host.accept_event()
					return
		if event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			host._panning=event.pressed
			host._pan_button = event.button_index if event.pressed else MOUSE_BUTTON_NONE
			host.mouse_default_cursor_shape=Control.CURSOR_DRAG if host._panning else Control.CURSOR_ARROW
			if host._panning:
				host._shake_amp = 0.0
				host._apply_world_shake()
			host.accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction :=1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0
			var amount :=absf(event.factor) if not is_zero_approx(event.factor) else 1.0
			host.zoom_at(pow(1.12,direction*minf(amount,4.0)),event.position)
			host.accept_event()
	elif event is InputEventPanGesture:
		host.pan_by(-event.delta * 24.0)
		host.accept_event()
	elif event is InputEventMouseMotion:
		if not host._dragging_unit_id.is_empty():
			host._drag_screen_pos = event.position
			host._drag_hover_cell = ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), event.position)
			if host._sprites.has(host._dragging_unit_id):
				var sp: AnimatedSprite2D = host._sprites[host._dragging_unit_id]
				sp.position = host._drag_screen_pos - Vector2(0.0, 8.0)
			host.queue_redraw()
			if is_instance_valid(host._overlay):
				host._overlay.queue_redraw()
			host.accept_event()
			return
		if not host._panning:
			var u  = _unit_at(host, event.position)
			var next_id  = host._unit_key(u) if not u.is_empty() else ""
			host.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not next_id.is_empty() else Control.CURSOR_ARROW
			host._set_hovered_unit(next_id)


static func _finish_deploy_drag(host: Control, release_pos: Vector2) -> void:
	var dragged_id  = host._dragging_unit_id
	var hero_id  = host._dragging_hero_id
	var origin_cell  = host._dragging_origin_cell
	var target_cell  := ArtLayout.cell_at(host._board_rect(), Vector2i(host._cols, host._rows), release_pos)
	var state  = _deploy_hover_state(host, target_cell)
	_cancel_deploy_drag(host)
	if target_cell == origin_cell:
		if not dragged_id.is_empty():
			host.set_pinned_unit("" if host._pinned_unit_id == dragged_id else dragged_id)
		return
	if bool(state.valid):
		host.sfx_requested.emit("wood", -15.0, 0)
		host.deployment_drop_requested.emit(hero_id, target_cell)
	elif bool(state.get("recall", false)):
		host.sfx_requested.emit("wood", -16.0, 0)
		host.deployment_recall_requested.emit(hero_id)
	else:
		var reason  := String(state.reason)
		if not reason.is_empty():
			host.deployment_feedback.emit(reason)


static func _input(host: Control, event: InputEvent) -> void:
	if not host._dragging_unit_id.is_empty():
		if not host.is_visible_in_tree() or not host.is_deploying():
			_cancel_deploy_drag(host)
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			var local_ev  := host.make_input_local(event)
			var local_pos: Vector2 = local_ev.position if local_ev is InputEventMouse else host._drag_screen_pos
			_finish_deploy_drag(host, local_pos)
			host.get_viewport().set_input_as_handled()
			return
	if not host._panning:
		return
	if not host.is_visible_in_tree() or not host.camera_enabled:
		host._cancel_pan()
		return
	if event is InputEventMouseMotion:
		var mask  := MOUSE_BUTTON_MASK_MIDDLE if host._pan_button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_RIGHT
		if event.button_mask & mask:
			host.pan_by(event.relative);host.get_viewport().set_input_as_handled()
		else:host._cancel_pan()
	elif event is InputEventMouseButton and event.button_index == host._pan_button and not event.pressed:
		host._cancel_pan();host.get_viewport().set_input_as_handled()


static func _draw_deployment_overlay(host: Control, canvas: CanvasItem, cell: Vector2) -> void:
	var map: Dictionary = host.snapshot.get("map", {})
	for x in int(map.get("width", 0)):
		for y in int(map.get("height", 0)):
			var tile := Vector2i(x, y)
			if ArtRenderer.deployment(map, tile) != "1" or ArtConfig.terrain(map, tile) == "#": continue
			if not host._bench_drag.is_empty() and not _bench_hover_state(host, tile, host._bench_drag).valid: continue
			if not host._dragging_unit_id.is_empty() and not _deploy_hover_state(host, tile).valid: continue
			var rect := Rect2(Vector2(tile) * cell, cell).grow(-1.5)
			if tile == host._drag_hover_cell and (not host._bench_drag.is_empty() or not host._dragging_unit_id.is_empty()):
				canvas.draw_rect(rect, Color("7fefcc", 0.32))
				canvas.draw_rect(rect.grow(-2), Color("89ffce"), false, 3.0)
			canvas.draw_rect(rect, Color("7fefcc", 0.12))
			canvas.draw_rect(rect, Color("ffefbd", 0.78), false, 1.5)
	for ally: Dictionary in host.snapshot.get("units", []):
		if ally.get("team") != "red" or ally.get("hp", 0) <= 0: continue
		var name := str(ally.get("name", "")).left(4)
		if name.is_empty(): name = str(host.snapshot.get("ally_names", {}).get(ally.id, ally.id)).left(4)
		var size := clampi(int(cell.x / maxi(3, name.length() + 1)), 9, 13)
		var font := UI.Typography.CAPTION
		var width := UI.Typography.text_width(font, name, size)
		var foot: Vector2 = ally.position * cell
		var tile := Vector2i(ally.position)
		var bounds := Rect2(Vector2(tile) * cell, cell).grow(-3)
		canvas.draw_rect(bounds, Color("17312e"), false, 3.0)
		canvas.draw_rect(bounds, Color("9ffad4"), false, 1.5)
		var number := str(tile.y * int(map.width) + tile.x + 1)
		var badge := Rect2(bounds.position, Vector2(UI.Typography.text_width(font, number, 11) + 6, 15))
		canvas.draw_rect(badge, Color("17312e"))
		UI.Typography.draw_text(canvas, font, badge.position + Vector2(3, 12), number, 11, Color("9ffad4"))
		var start := (foot + Vector2(-width / 2, cell.y * 0.4)).round()
		canvas.draw_rect(Rect2(start - Vector2(3, size + 2), Vector2(width + 6, size + 5)), Color("28211b", 0.9))
		UI.Typography.draw_text(canvas, font, start, name, size, Color("fff2cc"))
	var focus_unit: Dictionary = {}
	var preview_world  := Vector2.ZERO
	var valid_preview  := true
	var show_recall  := false
	var is_drag  := false
	if not host._bench_drag.is_empty():
		is_drag = true
		var bstate  = _bench_hover_state(host, host._drag_hover_cell, host._bench_drag)
		valid_preview = bool(bstate.valid)
		if valid_preview:
			focus_unit = host._bench_drag
			preview_world = Vector2(host._drag_hover_cell) + Vector2(0.5, 0.5)
	elif not host._dragging_unit_id.is_empty():
		is_drag = true
		for unit in host.snapshot.get("units", []):
			if unit is Dictionary and host._unit_key(unit) == host._dragging_unit_id:
				focus_unit = unit
				break
		var hstate  = _deploy_hover_state(host, host._drag_hover_cell)
		valid_preview = bool(hstate.valid)
		show_recall = bool(hstate.get("recall", false))
		preview_world = (Vector2(host._drag_hover_cell) + Vector2(0.5, 0.5)) if valid_preview else (focus_unit.get("position", Vector2.ZERO) as Vector2)
	elif not host._hovered_unit_id.is_empty():
		for unit in host.snapshot.get("units", []):
			if unit is Dictionary and host._unit_key(unit) == host._hovered_unit_id and float(unit.get("hp", 0.0)) > 0.0:
				focus_unit = unit
				preview_world = unit.get("position", Vector2.ZERO) as Vector2
				break
	if show_recall:
		var local_cur  = host._drag_screen_pos - host._board_rect().position
		var tag  := GameText.battle_ui("expedition_deployment_presenter.draw_deployment_overlay.tag")
		var f  := UI.Typography.CAPTION
		var tw  := UI.Typography.text_width(f, tag, 11)
		var pill  := Rect2(roundf(local_cur.x - tw * 0.5 - 10.0), roundf(local_cur.y + 8.0), roundf(tw + 20.0), 22.0)
		canvas.draw_rect(Rect2(pill.position + Vector2(1.0, 2.0), pill.size), Color(0.14, 0.10, 0.06, 0.24))
		canvas.draw_rect(pill, Color("f6efe0", 0.95))
		canvas.draw_rect(Rect2(pill.position, Vector2(pill.size.x, 1.5)), Color(1.0, 0.99, 0.95, 0.88))
		canvas.draw_rect(Rect2(pill.position.x, pill.end.y - 1.5, pill.size.x, 1.5), Color("b84432", 0.55))
		UI.Typography.draw_text(canvas, f, Vector2(pill.position.x + 10.0, pill.position.y + 15.0), tag, 11, Color("a63c2c"))
		return
	if focus_unit.is_empty():
		return
	var atk_range  := float(focus_unit.get("range", 1.2))
	var is_enemy  := String(focus_unit.get("team", "red")) == "blue"
	var is_ranged  := bool(focus_unit.get("can_fixed", false)) or atk_range >= 2.2
	var center  := (preview_world * cell).round()
	var radius  := maxf(cell.x * 0.65, atk_range * cell.x)
	# 清雅和风半透射程晕 + 细腻圆弧虚线（彻底去除厚重黑方点）
	var wash_col  := Color("4f89b0", 0.09) if is_enemy else (Color("e8c468", 0.11 if is_drag else 0.08) if is_ranged else Color("d86448", 0.10 if is_drag else 0.07))
	var arc_col  := Color("7ab3d4", 0.68) if is_enemy else (Color("f5dc96", 0.86 if is_drag else 0.64) if is_ranged else Color("eba286", 0.82 if is_drag else 0.60))
	canvas.draw_circle(center, radius, wash_col)
	var segs  := clampi(roundi(radius * 0.30), 20, 44)
	var step_a  := TAU / float(segs)
	for i in segs:
		var a0  := float(i) * step_a
		var a1  := a0 + step_a * 0.56
		canvas.draw_arc(center, radius, a0, a1, 3, arc_col, 1.5, true)


static func _ensure_nav_terrain(host: Control) -> bool:
	var map_data: Dictionary = host.snapshot.get("map", {})
	if map_data.is_empty():
		return false
	var key  := JSON.stringify([map_data.get("width", 0), map_data.get("height", 0), map_data.get("terrain", [])])
	if host._nav_terrain != null and host._nav_map_key == key:
		return true
	host._nav_terrain = NavTerrain.new()
	host._nav_terrain.configure(map_data)
	host._nav_terrain.prepare_navigation([Vector2.ZERO])
	host._nav_map_key = key
	host._path_cache_key = ""
	host._path_cache.clear()
	return true


# Give the core's priest selector the same geometry as the hover path.
class PriestPreview:
	var _units: Array[Dictionary] = []
	var _stage_selected_attackable := false
	var terrain: RefCounted
	var routes := {}

	func _unit_is_fixed(unit: Dictionary) -> bool:
		return unit.fixed

	func _edge_distance(unit: Dictionary, other: Dictionary) -> float:
		return HurtGeo.edge_distance(unit.position, other)

	func _distance_to_attack(unit: Dictionary, other: Dictionary) -> float:
		var route: Dictionary = terrain.route_to_attack(unit, other)
		routes[other.id] = route
		return float(route.get("distance", INF)) if route.get("reachable", false) else INF


static func movement_preview_for(host: Control, unit_id: String, override_pos: Variant = null, override_unit: Dictionary = {}) -> Dictionary:
	if host.snapshot.is_empty() or host.snapshot.get("finished", false):
		return {"valid": false}
	if not _ensure_nav_terrain(host):
		return {"valid": false}
	var subject: Dictionary = {}
	if not override_unit.is_empty():
		subject = override_unit
	else:
		for u in host.snapshot.get("units", []):
			if u is Dictionary and host._unit_key(u) == unit_id and float(u.get("hp", 0.0)) > 0.0:
				subject = u
				break
	if subject.is_empty():
		return {"valid": false}
	var team  := String(subject.get("team", "red"))
	var start_pos: Vector2 = override_pos if (override_pos is Vector2) else (subject.get("position", Vector2.ZERO) as Vector2)
	var is_fixed: bool = bool(subject.get("fixed", false)) or bool(host._nav_terrain.is_fixed(start_pos))
	var query_unit  := {
		"id": unit_id,
		"team": team,
		"position": start_pos,
		"range": float(subject.get("range", 1.2)),
		"fixed": is_fixed,
		"move_speed": float(subject.get("move_speed", 1.0)),
		"hurt_shape": String(subject.get("hurt_shape", "circle")),
		"hurt_radius": float(subject.get("hurt_radius", 0.3)),
		"body_size": subject.get("body_size", Vector2(0.6, 0.6)),
		"hp": maxf(1.0, float(subject.get("hp", 100.0))),
	}
	var support: bool = subject.get("class_id", "") == Priest.ID
	var candidates: Array[Dictionary] = []
	var by_id := {}
	for u in host.snapshot.get("units", []):
		if not u is Dictionary or float(u.get("hp", 0.0)) <= 0.0:
			continue
		if (String(u.get("team", "")) == team) != support:
			continue
		var candidate: Dictionary = u
		if support:
			if u.get("untargetable", false):
				continue
			if override_pos is Vector2:
				if u.id == unit_id:
					candidate = u.duplicate()
					candidate.position = start_pos
				elif u.position == start_pos:
					# Bench replacement removes the occupant. A board swap moves it to our old cell.
					if not override_unit.is_empty():
						continue
					candidate = u.duplicate()
					candidate.position = subject.position
		candidates.append(candidate)
		by_id[host._unit_key(candidate)] = candidate
	if candidates.is_empty():
		return {"valid": false}

	var locked_id := ""
	if not host.is_deploying() and override_pos == null:
		locked_id = String(subject.get("target_id", ""))
	var preview: PriestPreview
	if support:
		preview = PriestPreview.new()
		preview.terrain = host._nav_terrain
		preview._units = candidates
		if not by_id.has(locked_id):
			locked_id = Priest.select_target(preview, query_unit)
		if locked_id.is_empty():
			return {"valid": false}
	if not locked_id.is_empty() and by_id.has(locked_id):
		var locked: Dictionary = by_id[locked_id]
		var locked_pos: Vector2 = locked.get("position", Vector2.ZERO)
		if HurtGeo.can_attack(query_unit, locked):
			var empty_wp: Array[Vector2] = []
			return {
				"valid": true,
				"unit_id": unit_id,
				"team": team,
				"start": start_pos,
				"waypoints": empty_wp,
				"stop_pos": start_pos,
				"target_id": locked_id,
				"target_pos": locked_pos,
				"in_range": true,
				"fixed": is_fixed,
				"reachable": true,
			}
		if not is_fixed:
			var locked_route: Dictionary = preview.routes.get(locked_id, {}) if support else {}
			if locked_route.is_empty():
				locked_route = host._nav_terrain.route_to_attack(query_unit, locked)
			if bool(locked_route.get("reachable", false)):
				var wps: Array[Vector2] = _build_polyline(host, start_pos, locked_route.get("path", []))
				var stop_pt: Vector2 = wps[wps.size() - 1] if not wps.is_empty() else start_pos
				return {
					"valid": true,
					"unit_id": unit_id,
					"team": team,
					"start": start_pos,
					"waypoints": wps,
					"stop_pos": stop_pt,
					"target_id": locked_id,
					"target_pos": locked_pos,
					"in_range": false,
					"fixed": false,
					"reachable": true,
				}

	if support:
		return {"valid": false}

	# 2. 战前布阵 / 拖拽预览 / 无锁敌时：按战斗核心索敌 B（先射程内最近边缘，再最短真实可达路径）求解
	var best_in_range: Dictionary = {}
	var best_in_range_edge  := INF
	for other: Dictionary in candidates:
		if HurtGeo.can_attack(query_unit, other):
			var edge  := HurtGeo.edge_distance(start_pos, other)
			if edge < best_in_range_edge:
				best_in_range_edge = edge
				best_in_range = other
	if not best_in_range.is_empty():
		var empty_wp2: Array[Vector2] = []
		return {
			"valid": true,
			"unit_id": unit_id,
			"team": team,
			"start": start_pos,
			"waypoints": empty_wp2,
			"stop_pos": start_pos,
			"target_id": host._unit_key(best_in_range),
			"target_pos": best_in_range.get("position", Vector2.ZERO) as Vector2,
			"in_range": true,
			"fixed": is_fixed,
			"reachable": true,
		}

	if is_fixed:
		var nearest_fixed: Dictionary = {}
		var nearest_edge  := INF
		for other: Dictionary in candidates:
			var edge  := HurtGeo.edge_distance(start_pos, other)
			if edge < nearest_edge:
				nearest_edge = edge
				nearest_fixed = other
		var empty_wp3: Array[Vector2] = []
		return {
			"valid": not nearest_fixed.is_empty(),
			"unit_id": unit_id,
			"team": team,
			"start": start_pos,
			"waypoints": empty_wp3,
			"stop_pos": start_pos,
			"target_id": host._unit_key(nearest_fixed) if not nearest_fixed.is_empty() else "",
			"target_pos": (nearest_fixed.get("position", Vector2.ZERO) as Vector2) if not nearest_fixed.is_empty() else start_pos,
			"in_range": false,
			"fixed": true,
			"reachable": false,
		}

	var best_target: Dictionary = {}
	var best_route: Dictionary = {}
	var best_dist  := INF
	var best_edge  := INF
	for other: Dictionary in candidates:
		var route: Dictionary = host._nav_terrain.route_to_attack(query_unit, other)
		if not bool(route.get("reachable", false)):
			continue
		var dist  := float(route.get("distance", INF))
		var edge  := HurtGeo.edge_distance(start_pos, other)
		if dist < best_dist - 1e-4 or (absf(dist - best_dist) <= 1e-4 and edge < best_edge):
			best_dist = dist
			best_edge = edge
			best_target = other
			best_route = route
	if best_target.is_empty():
		return {"valid": false}
	var waypoints: Array[Vector2] = _build_polyline(host, start_pos, best_route.get("path", []))
	var stop_pos: Vector2 = waypoints[waypoints.size() - 1] if not waypoints.is_empty() else start_pos
	return {
		"valid": true,
		"unit_id": unit_id,
		"team": team,
		"start": start_pos,
		"waypoints": waypoints,
		"stop_pos": stop_pos,
		"target_id": host._unit_key(best_target),
		"target_pos": best_target.get("position", Vector2.ZERO) as Vector2,
		"in_range": false,
		"fixed": false,
		"reachable": true,
	}


static func _build_polyline(host: Control, start_pos: Vector2, raw_path: Array) -> Array[Vector2]:
	var pts: Array[Vector2] = [start_pos]
	for item in raw_path:
		if item is Vector2:
			var pt: Vector2 = item
			if pts[pts.size() - 1].distance_squared_to(pt) > 1e-4:
				pts.append(pt)
	return pts if pts.size() >= 2 else ([] as Array[Vector2])


static func hover_movement_preview(host: Control) -> Dictionary:
	if host.snapshot.is_empty() or host.snapshot.get("finished", false) or host._settlement_actors_hidden:
		return {"valid": false}
	var target_id  := ""
	var override_pos: Variant = null
	var override_unit: Dictionary = {}
	if host.is_deploying() and not host._bench_drag.is_empty():
		var bstate  = _bench_hover_state(host, host._drag_hover_cell, host._bench_drag)
		if not bool(bstate.valid):
			return {"valid": false}
		target_id = "__bench_drag__"
		override_pos = Vector2(host._drag_hover_cell) + Vector2(0.5, 0.5)
		override_unit = {
			"id": target_id,
			"class_id": host._bench_drag.get("class_id", ""),
			"team": "red",
			"range": float(host._bench_drag.get("range", 1.2)),
			"hp": 100.0,
		}
	elif host.is_deploying() and not host._dragging_unit_id.is_empty():
		var hstate  = _deploy_hover_state(host, host._drag_hover_cell)
		if bool(hstate.get("recall", false)):
			return {"valid": false}
		target_id = host._dragging_unit_id
		if bool(hstate.valid):
			override_pos = Vector2(host._drag_hover_cell) + Vector2(0.5, 0.5)
	elif not host._hovered_unit_id.is_empty():
		target_id = host._hovered_unit_id
	elif not host._focused_unit_id.is_empty():
		target_id = host._focused_unit_id
	elif not host._pinned_unit_id.is_empty():
		target_id = host._pinned_unit_id
	if target_id.is_empty():
		return {"valid": false}

	var sig_parts: PackedStringArray = PackedStringArray([
		target_id, str(host.snapshot.get("stage", -1)), str(override_unit.get("hero_id", "")),
		"D" if host.is_deploying() else str(int(host.snapshot.get("tick", -1))),
		str(override_pos) if override_pos is Vector2 else "",
		str(override_unit.get("class_id", "")), str(override_unit.get("range", 0)),
	])
	for u in host.snapshot.get("units", []):
		if u is Dictionary and float(u.get("hp", 0.0)) > 0.0:
			var up: Vector2 = u.get("position", Vector2.ZERO)
			sig_parts.append("%s:%s:%s:%.2f,%.2f:%s:%s:%s:%s:%s" % [host._unit_key(u), u.get("hero_id", ""), u.get("range", 0), up.x, up.y, u.get("target_id", ""), u.get("class_id", ""), u.hp, u.get("max_hp", 0), u.get("untargetable", false)])
	var cache_key  := "|".join(sig_parts)
	if cache_key == host._path_cache_key and not host._path_cache.is_empty():
		return host._path_cache
	host._path_cache_key = cache_key
	host._path_cache = movement_preview_for(host, target_id, override_pos, override_unit)
	return host._path_cache


static func _draw_hover_movement_path(host: Control, cell: Vector2) -> void:
	var preview  = hover_movement_preview(host)
	if not bool(preview.get("valid", false)):
		return
	var origin  = host._board_rect().position
	var team  := String(preview.get("team", "red"))
	var is_ally  := team == "red"
	var wash_col  := Color("b83c2a", 0.26) if is_ally else Color("346a90", 0.28)
	var core_col  := Color("dc5a40", 0.86) if is_ally else Color("63a3cc", 0.88)
	var chevron_col  := Color("fff5da", 0.96) if is_ally else Color("edf7fc", 0.96)
	var shadow_col  := Color("1b120c", 0.34) if is_ally else Color("0f1820", 0.38)
	var sight_col  := Color("f5da94", 0.78) if is_ally else Color("a8d8f0", 0.78)

	var unit_id  := String(preview.get("unit_id", ""))
	var target_id  := String(preview.get("target_id", ""))
	var waypoints: Array = preview.get("waypoints", [])
	var target_world: Vector2 = preview.get("target_pos", Vector2.ZERO)
	var in_range  := bool(preview.get("in_range", false))
	var is_fixed  := bool(preview.get("fixed", false))

	# 交战态下起点/目标视觉锚点贴合当前平滑插值脚底，零抖动滞后
	var start_px  = origin + (preview.get("start", Vector2.ZERO) as Vector2) * cell
	if not host.is_deploying() and host._sprites.has(unit_id):
		start_px = (host._sprites[unit_id] as AnimatedSprite2D).position
	var target_px  = origin + target_world * cell
	if not host.is_deploying() and host._sprites.has(target_id):
		target_px = (host._sprites[target_id] as AnimatedSprite2D).position

	# 1. 平滑圆角和风丝带路径（彻底告别斑马条红白硬虚线）
	if waypoints.size() >= 2:
		var raw_pts: Array[Vector2] = [start_px]
		for i in range(1, waypoints.size()):
			var wp: Vector2 = waypoints[i]
			raw_pts.append(origin + wp * cell)
		var smooth_pts  = _smooth_path_points(host, raw_pts, clampf(cell.x * 0.28, 8.0, 16.0))
		if smooth_pts.size() >= 2:
			var poly  := PackedVector2Array(smooth_pts)
			var sh_poly  := PackedVector2Array()
			sh_poly.resize(smooth_pts.size())
			for i in smooth_pts.size():
				sh_poly[i] = smooth_pts[i] + Vector2(0.0, 1.5)
			# 层 1：柔墨落地影 + 半透宽色带（像绘卷上的一笔淡彩行军带）
			host.draw_polyline(sh_poly, shadow_col, 4.0, true)
			host.draw_polyline(poly, wash_col, 7.5, true)
			# 层 2：纯净单色朱砂/靛青细主轴线
			host.draw_polyline(poly, core_col, 2.2, true)
			# 层 3：沿平滑曲线轻缓滑行的素雅方向箭标（›）
			var total_len  := 0.0
			var seg_lens: Array[float] = []
			for i in range(smooth_pts.size() - 1):
				var sl  = smooth_pts[i].distance_to(smooth_pts[i + 1])
				seg_lens.append(sl)
				total_len += sl
			if total_len >= 24.0:
				var spacing  := 48.0
				var drift  := fmod(host._art_clock * 34.0, spacing) if host._motion_enabled else spacing * 0.5
				var cursor  := drift
				if cursor < 16.0:
					cursor += spacing * 0.5
				while cursor < total_len - 14.0:
					var sample  = _sample_polyline(host, smooth_pts, seg_lens, cursor)
					var s_pos: Vector2 = sample.pos
					var s_dir: Vector2 = sample.dir
					var edge_fade  := smoothstep(10.0, 26.0, cursor) * smoothstep(total_len - 8.0, total_len - 24.0, cursor)
					_draw_path_chevron(host, s_pos, s_dir, Color(chevron_col.r, chevron_col.g, chevron_col.b, chevron_col.a * edge_fade), Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.58 * edge_fade))
					cursor += spacing

		# 层 4：停步接敌落足环（简洁日本二重丸椭圆 + 中心菱点）
		var stop_px: Vector2 = raw_pts[raw_pts.size() - 1]
		var rx  := clampf(cell.x * 0.24, 8.0, 15.0)
		var ry  := rx * 0.46
		_draw_ground_ellipse(host, stop_px, rx, ry, Color(wash_col.r, wash_col.g, wash_col.b, 0.24), core_col, 1.6)
		var d_pts  := PackedVector2Array([
			stop_px + Vector2(0.0, -2.5),
			stop_px + Vector2(3.5, 0.0),
			stop_px + Vector2(0.0, 2.5),
			stop_px + Vector2(-3.5, 0.0),
		])
		host.draw_colored_polygon(d_pts, chevron_col)

		# 2. 停步位 → 锁定目标的细珠瞄准线（清晰区分「移动段」与「射程接敌段」）
		if stop_px.distance_to(target_px) > 14.0:
			_draw_dotted_sightline(host, stop_px, target_px, sight_col, shadow_col)
	elif (in_range or is_fixed) and not target_id.is_empty():
		if start_px.distance_to(target_px) > 10.0:
			var line_c  := sight_col if in_range else Color(core_col.r, core_col.g, core_col.b, 0.48)
			_draw_dotted_sightline(host, start_px, target_px, line_c, shadow_col)

	# 3. 锁定目标脚下清雅二重椭圆环与四角细标，一眼锁定交锋对象
	if not target_id.is_empty():
		_draw_target_reticle(host, target_px, cell, wash_col, core_col, chevron_col, shadow_col)


static func _smooth_path_points(host: Control, pts: Array[Vector2], corner_radius: float) -> Array[Vector2]:
	if pts.size() <= 2:
		return pts
	var out: Array[Vector2] = [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var c: Vector2 = pts[i + 1]
		var ab  := a - b
		var cb  := c - b
		var len_ab  := ab.length()
		var len_cb  := cb.length()
		if len_ab < 2.0 or len_cb < 2.0:
			out.append(b)
			continue
		var r  := minf(corner_radius, minf(len_ab, len_cb) * 0.40)
		var p_in  := b + (ab / len_ab) * r
		var p_out  := b + (cb / len_cb) * r
		for k in range(0, 5):
			var t  := float(k) * 0.25
			var inv  := 1.0 - t
			var q  := inv * inv * p_in + 2.0 * inv * t * b + t * t * p_out
			if out[out.size() - 1].distance_squared_to(q) > 0.5:
				out.append(q)
	if out[out.size() - 1].distance_squared_to(pts[pts.size() - 1]) > 0.5:
		out.append(pts[pts.size() - 1])
	return out


static func _sample_polyline(host: Control, pts: Array[Vector2], seg_lens: Array[float], dist: float) -> Dictionary:
	var acc  := 0.0
	for i in seg_lens.size():
		var sl: float = seg_lens[i]
		if sl <= 0.001:
			continue
		if acc + sl >= dist or i == seg_lens.size() - 1:
			var t  := clampf((dist - acc) / sl, 0.0, 1.0)
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			return {"pos": a.lerp(b, t), "dir": (b - a) / sl}
		acc += sl
	return {"pos": pts[0], "dir": Vector2.RIGHT}


static func _draw_ground_ellipse(host: Control, center: Vector2, rx: float, ry: float, fill_col: Color, stroke_col: Color, stroke_w: float) -> void:
	var segs  := 24
	var poly  := PackedVector2Array()
	poly.resize(segs + 1)
	for i in segs + 1:
		var ang  := float(i) * (TAU / float(segs))
		poly[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	if fill_col.a > 0.01:
		host.draw_colored_polygon(poly.slice(0, segs), fill_col)
	host.draw_polyline(poly, stroke_col, stroke_w, true)


static func _draw_path_chevron(host: Control, pos: Vector2, dir: Vector2, col: Color, shadow_col: Color) -> void:
	var perp  := Vector2(-dir.y, dir.x)
	var tip  := pos + dir * 4.5
	var left_pt  := pos - dir * 2.5 + perp * 4.0
	var right_pt  := pos - dir * 2.5 - perp * 4.0
	var sh_pts  := PackedVector2Array([left_pt + Vector2(0.0, 1.0), tip + Vector2(0.0, 1.0), right_pt + Vector2(0.0, 1.0)])
	var fg_pts  := PackedVector2Array([left_pt, tip, right_pt])
	host.draw_polyline(sh_pts, shadow_col, 2.8, true)
	host.draw_polyline(fg_pts, col, 1.8, true)


static func _draw_dotted_sightline(host: Control, from_px: Vector2, to_px: Vector2, col: Color, shadow_col: Color) -> void:
	var delta  := to_px - from_px
	var dist  := delta.length()
	if dist < 12.0:
		return
	var dir  := delta / dist
	var step  := 7.5
	var count  := int(dist / step)
	for i in range(1, count):
		var pt  := from_px + dir * (float(i) * step)
		host.draw_circle(pt + Vector2(0.0, 1.0), 1.7, shadow_col)
		host.draw_circle(pt, 1.4, col)


static func _draw_target_reticle(host: Control, foot: Vector2, cell: Vector2, wash_col: Color, core_col: Color, hi_col: Color, shadow_col: Color) -> void:
	var rx  := clampf(cell.x * 0.30, 10.0, 19.0)
	var ry  := rx * 0.46
	_draw_ground_ellipse(host, foot, rx, ry, Color(wash_col.r, wash_col.g, wash_col.b, 0.16), Color(core_col.r, core_col.g, core_col.b, 0.72), 1.4)
	var arm  := clampf(cell.x * 0.08, 3.5, 5.5)
	for sx: float in [-1.0, 1.0]:
		var side_pt  := foot + Vector2(sx * (rx + 2.5), 0.0)
		var inward  := side_pt - Vector2(sx * arm, 0.0)
		host.draw_line(side_pt + Vector2(0.0, 1.0), inward + Vector2(0.0, 1.0), shadow_col, 2.4, true)
		host.draw_line(side_pt, inward, hi_col, 1.5, true)
