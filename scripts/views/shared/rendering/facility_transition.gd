extends RefCounted
## Only physical dock requests wait for the curtain. Programmatic navigation stays synchronous.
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


func request(view: Control, key: String) -> void:
	if view.modal.visible:
		return
	if _disabled or not view.defer_secondary_pages or DisplayServer.get_name() == "headless":
		view._toggle_navigate(key)
		return
	if _key == key:
		return
	if _key.is_empty():
		if _visited.has(key) or (view.management_window.visible and view.active_page == key):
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
		Motion.kill_tween(_paper)
		_paper.modulate.a = 1.0
	_spread = 0.0 if view.motion_feedback.enabled else 1.0
	_key = key
	_serial += 1
	_paper.queue_redraw()
	view.management_window.title = Glossary.window_title(key)
	if not view.management_window.visible:
		view.window_mode.set_management_layout("map" if key == "expedition" else "panel")
		# Normal navigation will refresh DPI, bounds and focus once under cover.
		if view.management_window.mode == Window.MODE_MINIMIZED:
			view.management_window.mode = Window.MODE_WINDOWED
		view.management_window.show()
	_run(view, _serial)


func _run(view: Control, token: int) -> void:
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
	if _from_dock:
		var target := ""
		if _key == "expedition":
			target = "team" if view.expedition.viewing_team >= 0 else "map"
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
	var icon: Texture2D = view.nav[_key].get("plaque_icon")
	if icon != null:
		var extent := icon.get_size()
		extent *= 48.0 / maxf(1.0, maxf(extent.x, extent.y))
		_paper.draw_texture_rect(icon, Rect2(center - Vector2(0, 32) - extent * 0.5, extent), false)
	UI.Typography.draw_centered_caption(_paper, center + Vector2(0, 35), 440.0, UI.DEFAULT_FONT, Glossary.page_name(_key), 30, UI.INK)
	for side: int in [-1, 1]:
		_paper.draw_line(center + Vector2(side * 12, 60), center + Vector2(side * (24.0 + 68.0 * _spread), 60), UI.GOLD, 1.0)
	_paper.draw_set_transform(center + Vector2(0, 60), PI / 4.0)
	_paper.draw_rect(Rect2(-4, -4, 8, 8), Color("a34131"))
