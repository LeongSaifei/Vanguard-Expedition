extends RefCounted
## Cover expensive scene changes before building their first frame.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const Motion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
var _visited := {}
var _layer: CanvasLayer
var _paper: Control
var _key := ""
var _from_dock := false
var _entering := false
var _serial := 0
var _spread := 1.0
var _disabled := OS.get_environment("DUELIST_FACILITY_TRANSITION") == "0"


var facility_gate := Callable()


func locked(view: Control, key: String) -> bool:
	if not facility_gate.is_valid(): return false
	var stage := int(facility_gate.call(key))
	if stage == 0: return false
	if view.nav.has(key): view.nav[key].set_pressed_no_signal(false)
	view.show_message(GameText.interface("beginner_guide.facility_locked") % stage)
	return true


func bind_navigation(view: Control) -> void:
	view.expedition.watch_transition = watch.bind(view)
	view.expedition.depart_transition = scene.bind(view, "expedition")
	for key in view.nav:
		view.nav[key].pressed.connect(request.bind(view, key))


func defer_link(view: Control, key: String, action: Callable) -> bool:
	if view.management_window.visible and view.active_page == key: return false
	return defer_scene(view, key, action)


func defer_scene(view: Control, key: String, action: Callable) -> bool:
	if locked(view, key): return true
	if _entering or _disabled or not view.defer_secondary_pages or DisplayServer.get_name() == "headless":
		return false
	request(view, key, action)
	return true


func scene(action: Callable, view: Control, key: String) -> void:
	if not defer_scene(view, key, action): action.call()


func link(view: Control, key: String, volume := "", linked := true) -> void:
	scene(view._navigate.bind(key, volume, linked), view, key)


func watch(action: Callable, view: Control) -> void:
	if _visited.has("idle_watch") or _disabled or DisplayServer.get_name() == "headless":
		action.call()
	elif _key.is_empty() and view.management_window.visible:
		request(view, "expedition", action, true)


func request(view: Control, key: String, action := Callable(), watching := false) -> void:
	if locked(view, key): return
	if view.modal.visible:
		return
	view.seasonal_notice.clear_overlay(view)
	if action.is_null() and (_disabled or not view.defer_secondary_pages or DisplayServer.get_name() == "headless"):
		view._toggle_navigate(key)
		return
	if not _key.is_empty() and _key != key and action.is_null() and not _from_dock and view.active_page == key:
		if view.nav.has(_key): view.nav[_key].set_pressed_no_signal(false)
		cancel()
		view.management_window.title = Glossary.window_title(key)
		if view.nav.has(key): view.nav[key].set_pressed_no_signal(true)
		return
	if _key == key and action.is_null():
		return
	if _key.is_empty():
		if action.is_null() and (view.management_window.visible and view.active_page == key):
			view._toggle_navigate(key)
			return
		_from_dock = not view.management_window.visible
		_layer = CanvasLayer.new()
		_layer.name = "FacilityCurtain"
		_layer.layer = 110
		view.management_window.add_child(_layer)
		_paper = Control.new()
		_paper.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_paper.mouse_filter = Control.MOUSE_FILTER_STOP
		_layer.add_child(_paper)
		_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_paper.draw.connect(_paint.bind(view))
		if view.ui_audio != null:
			view.ui_audio.play("paper", -19.0)
	else:
		if view.nav.has(_key) and view.active_page != _key: view.nav[_key].set_pressed_no_signal(false)
		Motion.kill_tween(_paper)
		_paper.modulate.a = 1.0
	_spread = 0.0 if view.motion_feedback.enabled and not _visited.has(key) else 1.0
	_key = key
	_serial += 1
	_paper.queue_redraw()
	if action.is_null(): view.management_window.title = Glossary.window_title(key)
	if not view.management_window.visible:
		view.window_mode.set_management_layout("map" if key == "expedition" else "panel")
		# Normal navigation will refresh DPI, bounds and focus once under cover.
		if view.management_window.mode == Window.MODE_MINIMIZED:
			view.management_window.mode = Window.MODE_WINDOWED
		view.management_window.show()
	_run(view, _serial, action, watching)


func _run(view: Control, token: int, action: Callable, watching: bool) -> void:
	# The first opaque frame must reach the compositor before expensive page work.
	await RenderingServer.frame_post_draw
	if token != _serial or not is_instance_valid(view):
		return
	if _spread < 1.0:
		var start := Time.get_ticks_usec()
		while _spread < 1.0:
			var progress := minf(1.0, (Time.get_ticks_usec() - start) / 85000.0)
			_spread = 1.0 - pow(1.0 - progress, 2.0)
			_paper.queue_redraw()
			await RenderingServer.frame_post_draw
			if token != _serial or not is_instance_valid(view):
				return
	await view.get_tree().process_frame
	if token != _serial or not is_instance_valid(view):
		return
	if view.modal.visible or not view.management_window.visible:
		cancel()
		return
	_entering = true
	if not action.is_null():
		if action.is_valid():
			var result: Variant = action.call()
			if watching and result == true: _visited["idle_watch"] = true
	elif _from_dock:
		var target := ""
		if _key == "expedition":
			target = "map"
		view._navigate(_key, target)
	else:
		view._toggle_navigate(_key)
	_entering = false
	_from_dock = false
	await RenderingServer.frame_post_draw
	if token != _serial or not is_instance_valid(view):
		return
	if view.motion_feedback.enabled:
		var fade := Motion.restart_tween(_paper)
		fade.tween_property(_paper, "modulate:a", 0.0, 0.15).set_trans(Tween.TRANS_SINE)
		fade.tween_callback(_finish.bind(token))
	else:
		cancel()


func _finish(token: int) -> void:
	if token == _serial:
		cancel()


func opened(key: String) -> void:
	_visited[key] = true
	if not _entering:
		cancel()


func cancel() -> void:
	if _key.is_empty():
		return
	_serial += 1
	_key = ""
	if is_instance_valid(_paper):
		_paper.hide()
		_layer.queue_free()


func _paint(view: Control) -> void:
	if _key.is_empty():
		return
	var bounds := Rect2(Vector2.ZERO, _paper.size)
	var center := bounds.get_center().round()
	_paper.draw_rect(bounds, UI.PAPER_BASE)
	_paper.draw_texture_rect(UI.WASHI_TEX, bounds, true, Color(1, 1, 1, 0.55))
	_paper.draw_rect(bounds.grow(-20), Color(UI.GOLD, 0.48), false, 1.0)
	_paper.draw_rect(bounds.grow(-24), Color(UI.GOLD, 0.22), false, 1.0)
	var icon: Texture2D = view.nav[_key].get("plaque_icon") if view.nav.has(_key) else null
	if icon != null:
		var extent := icon.get_size()
		extent *= 48.0 / maxf(1.0, maxf(extent.x, extent.y))
		_paper.draw_texture_rect(icon, Rect2(center - Vector2(0, 32) - extent * 0.5, extent), false)
	UI.Typography.draw_centered_caption(_paper, center + Vector2(0, 35), 440.0, UI.DEFAULT_FONT, Glossary.page_name(_key), 30, UI.INK)
	for side: int in [-1, 1]:
		_paper.draw_line(center + Vector2(side * 12, 60), center + Vector2(side * (24.0 + 68.0 * _spread), 60), UI.GOLD, 1.0)
	_paper.draw_set_transform(center + Vector2(0, 60), PI / 4.0)
	_paper.draw_rect(Rect2(-4, -4, 8, 8), Color("a34131"))
