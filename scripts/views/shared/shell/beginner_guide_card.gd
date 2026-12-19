class_name BeginnerGuideCard
extends CanvasLayer
## Non-blocking corner guide card ("初启手札") mounted on the management window.
## Guides new players through 5 real progression milestones and offers a one-time starter gift.

const BeginnerGuide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const THEME = preload("res://assets/ui/game_theme.tres")

var _controller: RefCounted
var _host: Control
var _services: AppServices
var _collapsed := false
var _summary: Dictionary = {}

var _pill_btn: Button
var _card: PanelContainer
var _title_lbl: Label
var _progress_lbl: Label
var _collapse_btn: Button
var _steps_box: VBoxContainer
var _hint_lbl: Label
var _reward_lbl: ResourceText
var _primary_btn: Button
var _dismiss_btn: Button


func setup(controller: RefCounted, view: Control, app_services: AppServices = null) -> void:
	_controller = controller
	_host = view
	_services = app_services if app_services != null else AppServices.of(view)
	layer = 7
	_build_ui()
	# Passive XP, victory and completed conversions do not dispatch UI actions.
	if _controller != null and _controller.model != null:
		_controller.model.changed.connect(refresh, CONNECT_DEFERRED)
	if _services != null and _services.bus != null:
		if not _services.bus.action_executed.is_connected(_on_action_executed):
			_services.bus.action_executed.connect(_on_action_executed)
		if not _services.bus.page_navigated.is_connected(_on_page_navigated):
			_services.bus.page_navigated.connect(_on_page_navigated)
	if _controller != null and _controller.has_signal("session_reset"):
		if not _controller.session_reset.is_connected(refresh):
			_controller.session_reset.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if _controller != null and _controller.model != null and _controller.model.changed.is_connected(refresh):
		_controller.model.changed.disconnect(refresh)
	if _services != null and _services.bus != null:
		if _services.bus.action_executed.is_connected(_on_action_executed):
			_services.bus.action_executed.disconnect(_on_action_executed)
		if _services.bus.page_navigated.is_connected(_on_page_navigated):
			_services.bus.page_navigated.disconnect(_on_page_navigated)
	if _controller != null and _controller.has_signal("session_reset"):
		if _controller.session_reset.is_connected(refresh):
			_controller.session_reset.disconnect(refresh)


func _build_ui() -> void:
	var surface: Control = _host.refs.management_surface if is_instance_valid(_host) and "refs" in _host and _host.refs.has("management_surface") else null
	var right_margin := 22.0
	var bottom_margin := 20.0
	if surface != null:
		right_margin = maxf(22.0, -surface.offset_right + 22.0)
		bottom_margin = maxf(20.0, -surface.offset_bottom + 20.0)

	_pill_btn = Button.new()
	_pill_btn.name = "BeginnerGuidePill"
	_pill_btn.theme = THEME
	_pill_btn.focus_mode = Control.FOCUS_ALL
	_pill_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pill_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_pill_btn.offset_right = -right_margin
	_pill_btn.offset_bottom = -bottom_margin
	_pill_btn.offset_left = _pill_btn.offset_right - 156.0
	_pill_btn.offset_top = _pill_btn.offset_bottom - 36.0
	UI.style_tablet_button(_pill_btn, 12.0, 6.0)
	_pill_btn.pressed.connect(_on_expand_pressed)
	add_child(_pill_btn)

	_card = PanelContainer.new()
	_card.name = "BeginnerGuideCard"
	_card.theme = THEME
	_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_card.offset_right = -right_margin
	_card.offset_bottom = -bottom_margin
	_card.offset_left = _card.offset_right - 296.0
	_card.offset_top = _card.offset_bottom - 266.0
	UI.set_panel_style(_card, UI.make_box(UI.PAPER_BASE, Color.TRANSPARENT, 6))
	add_child(_card)

	var root_box := VBoxContainer.new()
	root_box.name = "Body"
	UI.set_spacing(root_box, 8)
	_card.add_child(root_box)

	var header := HBoxContainer.new()
	UI.set_spacing(header, 8)
	root_box.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.theme_type_variation = &"InkSectionTitle"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_copy(_title_lbl, GameText.interface("beginner_guide.title"))
	header.add_child(_title_lbl)

	_progress_lbl = Label.new()
	_progress_lbl.theme_type_variation = &"CaptionLabel"
	UI.set_ink(_progress_lbl, UI.SEAL)
	header.add_child(_progress_lbl)

	_collapse_btn = Button.new()
	_collapse_btn.name = "CollapseButton"
	_collapse_btn.theme_type_variation = &"CaptionButton"
	_collapse_btn.focus_mode = Control.FOCUS_ALL
	_collapse_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_copy(_collapse_btn, GameText.interface("beginner_guide.collapse"))
	UI.style_tablet_button(_collapse_btn, 8.0, 2.0)
	_collapse_btn.pressed.connect(_on_collapse_pressed)
	header.add_child(_collapse_btn)

	_steps_box = VBoxContainer.new()
	_steps_box.name = "Steps"
	UI.set_spacing(_steps_box, 4)
	root_box.add_child(_steps_box)

	_hint_lbl = Label.new()
	_hint_lbl.theme_type_variation = &"CaptionLabel"
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_ink(_hint_lbl, UI.INK)
	root_box.add_child(_hint_lbl)

	_reward_lbl = ResourceText.new()
	_reward_lbl.role = &"caption"
	root_box.add_child(_reward_lbl)

	var actions := HBoxContainer.new()
	UI.set_spacing(actions, 8)
	root_box.add_child(actions)

	_primary_btn = Button.new()
	_primary_btn.name = "PrimaryActionButton"
	_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_primary_btn.focus_mode = Control.FOCUS_ALL
	_primary_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.style_seal_button(_primary_btn, 12.0, 5.0, false)
	_primary_btn.pressed.connect(_on_primary_pressed)
	actions.add_child(_primary_btn)

	_dismiss_btn = Button.new()
	_dismiss_btn.name = "DismissButton"
	_dismiss_btn.theme_type_variation = &"CaptionButton"
	_dismiss_btn.focus_mode = Control.FOCUS_ALL
	_dismiss_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_copy(_dismiss_btn, GameText.interface("beginner_guide.dismiss"))
	UI.style_tablet_button(_dismiss_btn, 10.0, 5.0)
	_dismiss_btn.pressed.connect(_on_dismiss_pressed)
	actions.add_child(_dismiss_btn)


func refresh() -> void:
	if _controller == null or not is_instance_valid(_card) or not is_instance_valid(_pill_btn):
		return
	var state: Dictionary = _controller.model.state if "model" in _controller and _controller.model != null else {}
	var updated := BeginnerGuide.evaluate_state(state)
	if updated == _summary and _card.visible == (not _collapsed):
		return
	_summary = updated
	var show_guide := bool(_summary.get("visible", false))
	visible = show_guide
	if not show_guide:
		return
	var completed := int(_summary.get("completed", 0))
	var total := int(_summary.get("total", 5))
	var all_done := bool(_summary.get("all_done", false))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % [completed, total])
	var pill_key := "beginner_guide.pill_ready" if all_done else "beginner_guide.pill_progress"
	UI.set_copy(_pill_btn, GameText.interface(pill_key) % [completed, total])

	for child in _steps_box.get_children():
		child.queue_free()
	var steps: Array = _summary.get("steps", [])
	var cur_idx := int(_summary.get("current_index", -1))
	for i in steps.size():
		var row_data: Dictionary = steps[i]
		var step_id := String(row_data.get("id", ""))
		var done := bool(row_data.get("done", false))
		var lbl := Label.new()
		lbl.theme_type_variation = &"CaptionLabel"
		var mark := "✓ " if done else ("▸ " if i == cur_idx else "○ ")
		UI.set_copy(lbl, mark + _step_title(step_id))
		UI.set_ink(lbl, UI.MUTED if done else (UI.SEAL if i == cur_idx else UI.INK))
		_steps_box.add_child(lbl)

	if all_done:
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.all_done_hint"))
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.claim"))
		_dismiss_btn.visible = false
	else:
		var cur_step: Dictionary = _summary.get("current_step", {})
		var cur_id := String(cur_step.get("id", "expedition"))
		UI.set_copy(_hint_lbl, _step_hint(cur_id))
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.go"))
		_dismiss_btn.visible = true

	var reward_raw := GameText.interface("beginner_guide.reward_preview") % [
		int(_summary.get("reward_gold", BeginnerGuide.REWARD_GOLD)),
		int(_summary.get("reward_wood", BeginnerGuide.REWARD_WOOD)),
	]
	UI.set_copy(_reward_lbl, reward_raw)

	_card.visible = not _collapsed
	_pill_btn.visible = _collapsed


func _on_collapse_pressed() -> void:
	_collapsed = true
	refresh()


func _on_expand_pressed() -> void:
	_collapsed = false
	refresh()


func _on_primary_pressed() -> void:
	if bool(_summary.get("all_done", false)):
		if _controller != null and _controller.has_method("request_action"):
			_controller.request_action("beginner_guide_claim", "")
		refresh()
		return
	var cur_step: Dictionary = _summary.get("current_step", {})
	var target_page := String(cur_step.get("page", "expedition"))
	if is_instance_valid(_host) and _host.has_method("_navigate"):
		_host._navigate(target_page)
	if target_page == "pvp" and _controller != null and _controller.has_method("request_action"):
		_controller.request_action("beginner_guide_visit", "")
	refresh()


func _on_dismiss_pressed() -> void:
	if _controller != null and _controller.has_method("request_action"):
		_controller.request_action("beginner_guide_dismiss", "")
	refresh()


func _on_action_executed(_action: String, _id: String, _domain: StringName, _result: Dictionary) -> void:
	refresh()


func _on_page_navigated(_from_page: String, to_page: String) -> void:
	if to_page == "pvp" and bool(_summary.get("visible", false)) and _controller != null and _controller.has_method("request_action"):
		_controller.request_action("beginner_guide_visit", "")
	refresh()


static func _step_title(step_id: String) -> String:
	match step_id:
		"expedition":
			return GameText.interface("beginner_guide.step.expedition.title")
		"roster":
			return GameText.interface("beginner_guide.step.roster.title")
		"camp":
			return GameText.interface("beginner_guide.step.camp.title")
		"workshop":
			return GameText.interface("beginner_guide.step.workshop.title")
		_:
			return GameText.interface("beginner_guide.step.social.title")


static func _step_hint(step_id: String) -> String:
	match step_id:
		"expedition":
			return GameText.interface("beginner_guide.step.expedition.hint")
		"roster":
			return GameText.interface("beginner_guide.step.roster.hint")
		"camp":
			return GameText.interface("beginner_guide.step.camp.hint")
		"workshop":
			return GameText.interface("beginner_guide.step.workshop.hint")
		_:
			return GameText.interface("beginner_guide.step.social.hint")
