class_name BeginnerGuideCard
extends CanvasLayer
## Follow the live controls from first deployment through skills, camp production and equipment.
## The handout and its starter gift remain available from the map after the walkthrough.

const BeginnerGuide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const THEME = preload("res://assets/ui/game_theme.tres")

var _controller: RefCounted
var _host: Control
var _page: Control
var _services: AppServices
var _growth: CanvasLayer
var _browse := -1
var _confirm := ""
var _break_tip := ""
var _board := preload("res://scripts/views/shared/shell/guide_task_board.gd").new()
var _drag_active := false
var _collapse_button: Button
var _lesson := ""
var _destination := ""
var _crafted_uid := ""
var _last_scroll_target := ""
var _collapsed := true
var _journal := MarginContainer.new()
var _list := preload("res://scripts/views/shared/shell/guide_task_board.gd").new()
var _tasks := Button.new()
var _welcome := Button.new()
var _dock_first := true
var _queued := false
var _located := false
var _summary: Dictionary = {}
var _spot := Rect2()
var _anchors: Array[Control] = []
var _shade := Control.new()
var _pill_btn := Button.new()
var _card := PanelContainer.new()
var _title_lbl := Label.new()
var _progress_lbl := Label.new()
var _hint_lbl := Label.new()
var _reward_lbl := ResourceText.new()
var _primary_btn := Button.new()
var _dismiss_btn := Button.new()


func setup(controller: RefCounted, view: Control, app_services: AppServices = null, growth: CanvasLayer = null) -> void:
	_controller = controller
	_host = view
	_page = view.expedition
	_growth = growth
	_host.facility_transition.facility_gate = _locked_until
	var tab: Button = _host.nav.expedition
	_tasks.name = "StarterTasks"
	_welcome.name = "FirstMapHint"
	for button: Button in [_tasks, _welcome]:
		tab.get_parent().add_child(button)
		button.hide()
		button.focus_mode = Control.FOCUS_NONE
	CampDockChrome.style_journey(_tasks, _welcome)
	_tasks.mouse_entered.connect(_host.camp_dock._sync_overlay_redraws)
	_tasks.mouse_exited.connect(_host.camp_dock._sync_overlay_redraws)
	_tasks.pressed.connect(_show_tasks)
	_journal.visible = false
	_journal.name = "JourneyTasks"
	_host.pages.settings.get_parent().add_child(_journal)
	_host.pages["tasks"] = _journal
	_host._services().pages.register("tasks", _journal)
	_list.theme = THEME
	_list.library = _host.character_library
	_list.standalone = true
	_journal.add_child(_list)
	_list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list.closed.connect(_host._handle_back_action)
	_list.collect.connect(_claim_task)
	_list.tracked.connect(_track)
	_list.selected.connect(func(id: String):
		if id == "map" and not _summary.map_seen: _track("resume")
		_start_task(id))
	_list.skip_requested.connect(func():
		_list.confirming = false
		_controller.request_action("beginner_guide_dismiss", "all")
		refresh())
	_welcome.pressed.connect(func():
		if not _summary.map_seen: tab.pressed.emit()
		else: _start_task(_summary.current_step.get("id", "map")))
	UI.set_copy(_welcome, GameText.interface("beginner_guide.dock.first"))
	tab.item_rect_changed.connect(_position_hint)
	var teams := tab.get_parent().get_node_or_null("IdleTeams") as Control
	if teams != null:
		teams.item_rect_changed.connect(_position_hint)
		teams.visibility_changed.connect(_position_hint)
	_welcome.draw.connect(_draw_map_hint)
	_page.arena_host.child_entered_tree.connect(_overlay_changed)
	_page.arena_host.child_exiting_tree.connect(_overlay_changed)
	_sync_access()
	_services = app_services if app_services != null else AppServices.of(view)
	layer = 7
	_build_ui()
	_controller.model.changed.connect(_on_model_changed)
	_services.bus.action_executed.connect(_on_action_executed)
	_services.bus.page_navigated.connect(_on_page_navigated)
	_controller.session_reset.connect(_reset)
	if _growth != null:
		_growth.sheet.visibility_changed.connect(_schedule)
		_growth.content_rebuilt.connect(_on_growth_rebuilt)
		_host.pages.camp.room_changed.connect(_schedule)
		_host.pages.camp.lesson_requested.connect(_focus_task)
		_host.pages.camp.transition_veil.visibility_changed.connect(_schedule)
		var neighbors: Control = _host.pages.camp.neighbors_panel
		neighbors.dossier_slot.visibility_changed.connect(_schedule)
		neighbors.stage.neighbor_clicked.connect(_schedule.unbind(1))
		neighbors.stage.wing_changed.connect(_schedule.unbind(1))
	_host.management_window.visibility_changed.connect(_schedule)
	_host.modal.visibility_changed.connect(_schedule)
	_page.map_view.route_layout_changed.connect(_schedule)
	_page.map_view.locked_preview_requested.connect(_schedule.unbind(1))
	_page.stage_location_requested.connect(_schedule.unbind(1))
	_page.settlement_state_changed.connect(_on_battle_changed)
	_page.battle_layer.battle_view.pinned_unit_changed.connect(_on_pinned)
	_page.battle_layer.deploy_bench_row.child_order_changed.connect(_schedule)
	for control: Control in [_page.map_view, _page.chapter_popup, _page.dual_roster,
			_page.formation, _page.supply_slip]:
		control.visibility_changed.connect(_schedule)
	refresh()


func _overlay_changed(child: Node) -> void:
	if child.name == "CertificateOverlay": _schedule()


func _locked_until(key: String) -> int:
	return BeginnerGuide.locked_until(_controller.model.state, key)


func _draw_map_hint() -> void:
	var end := Vector2(_welcome.size.x - 12, floorf(_welcome.size.y / 2))
	for i in 4:
		_welcome.draw_rect(Rect2(end + Vector2(i, i - 3), Vector2(2, 1)), Color("f8cb78"))
		_welcome.draw_rect(Rect2(end + Vector2(i, 3 - i), Vector2(2, 1)), Color("f8cb78"))
	if _summary.get("map_seen", false): return
	var tab: Button = _host.nav.expedition
	var rect := Rect2(tab.position - _welcome.position, tab.size)
	var ink := Color("ffdf97")
	_welcome.draw_rect(Rect2(rect.position.x + 8, rect.end.y, rect.size.x - 16, 1), ink)
	var tip := Vector2(rect.get_center().x, rect.end.y + 4)
	_welcome.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, 7), tip + Vector2(5, 7)]), ink)


func _position_hint() -> void:
	var tab: Button = _host.nav.expedition
	var row := tab.get_parent().get_node_or_null("IdleTeams") as Control
	var y := 42.0 if not _summary.get("map_seen", false) else 32.0
	if row != null and row.visible and row.position.y >= tab.position.y + tab.size.y:
		y = maxf(y, row.position.y + row.size.y + 3)
	_welcome.position = Vector2(roundf(tab.position.x + (tab.size.x - _welcome.size.x) * 0.5), y)
	_welcome.queue_redraw()


func _show_tasks() -> void:
	if _host.modal.visible or not _summary.get("visible", false): return
	_list.motion = _host.pages.bag.motion_enabled if _host.pages.has("bag") else true
	_list.reset_board()
	_list.confirming = false
	_list.expanded = true
	_list.full = true
	_list.present(_summary, Rect2())
	if _growth != null and _growth.sheet.visible: _growth.close()
	_host._navigate("tasks", "", true)


func _track(id: String) -> void:
	if not _controller.perform("beginner_guide_visit", id).ok: return
	_browse = -1
	_confirm = ""
	_lesson = ""
	_collapsed = id == "pause"
	refresh()


func _dock_guide() -> void:
	var available: bool = _summary.has("features") and _summary.visible
	var first: bool = available and not _summary.map_seen and not _summary.paused
	if _journal.visible:
		if available: _list.present(_summary, Rect2())
		elif _host.active_page == "tasks": _host._handle_back_action()
	var was_visible := _tasks.visible
	_tasks.visible = available
	if available:
		var reward: bool = not _summary.ready.is_empty() or (_summary.all_done and not _summary.reward_claimed)
		UI.set_copy(_tasks, GameText.interface("beginner_guide.dock.tasks"))
		_tasks.accessibility_name = GameText.interface("beginner_guide.dock.reward" if reward else "beginner_guide.dock.tasks")
		if _tasks.get_meta("reward", false) != reward:
			_tasks.set_meta("reward", reward)
			_host.camp_dock._sync_overlay_redraws()
	if was_visible != available: _host.camp_dock._arrange_center_tabs()
	var tracking: bool = available and not _summary.paused and _summary.map_seen and (_summary.current_index >= 0 or _summary.next_stage > 0)
	_welcome.visible = ((first and _dock_first) or tracking) and not _host.management_window.visible and not _host.modal.visible and not _controller.awaiting_account
	if _welcome.visible:
		var caption := GameText.interface("beginner_guide.dock.first")
		if tracking:
			var title_key := "beginner_guide.step." + str(_summary.current_step.get("id", "expedition")) + ".title"
			caption = GameText.interface(title_key) if _summary.current_index >= 0 else GameText.interface("beginner_guide.next") % _summary.next_stage
		else: _collapsed = false
		UI.set_copy(_welcome, caption)
		_welcome.reset_size()
		_position_hint()


func _sync_access() -> void:
	var all_visible := true
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		var preview_key := "beginner_guide.preview." + str(key)
		_host.nav[key].locked_preview = GameText.interface(preview_key)
		var stage := _locked_until(key)
		_host.nav[key].set_unlock_stage(stage)
		_host.nav[key].visible = stage <= 1 or "stage_%03d" % (stage - 1) in _controller.model.state.cleared
		all_visible = all_visible and _host.nav[key].visible
	if is_instance_valid(_host.camp_dock.building_fx):
		_host.camp_dock.building_fx.facades_ready = all_visible
		_host.camp_dock._sync_teru_bozu_hit()
	var available := _locked_until("idle") == 0
	var row: Control = _host.nav.expedition.get_parent().get_node("IdleTeams")
	row.visible = available
	_page.idle_available = available
	for bar: Control in [_page.preparation_row, _page.battle_layer.corner_left_row]:
		bar.get_node("CertificateEntry").visible = available
	if not available:
		var overlay: Node = _page.arena_host.get_node_or_null("CertificateOverlay")
		if overlay != null: overlay.queue_free()
	_page._sync_idle_entry()


func _reset() -> void:
	_break_tip = ""
	_sync_access()
	_journal.hide()
	_board.reset_board()
	_browse = -1
	_confirm = ""
	_lesson = ""
	_destination = ""
	_crafted_uid = ""
	_last_scroll_target = ""
	_dock_first = true
	_collapsed = true
	_located = false
	refresh()


## Called after account resolution and modal cleanup, never from a login form submission.
func open_after_login() -> void:
	var summary := BeginnerGuide.evaluate_state(_controller.model.state)
	if not summary.visible or summary.current_index != 0 or not _page.team_snaps.is_empty():
		return
	if summary.has("features"): _dock_first = true
	else: _host._navigate("expedition", "map")
	_collapsed = false
	_schedule()


func _schedule() -> void:
	if not _queued and is_inside_tree():
		_queued = true
		_present.call_deferred()


func _on_battle_changed(_waiting: bool) -> void:
	if not _page.battle_layer.is_deploying():
		_located = false
	refresh()


func _on_pinned(unit_id: String) -> void:
	if _page.battle_layer.is_deploying() and not unit_id.is_empty():
		_located = true
		_schedule()


func _build_ui() -> void:
	set_process(false)
	_shade.name = "GuideSpotlight"
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.draw.connect(_draw_spotlight)

	_pill_btn.name = "BeginnerGuidePill"
	_pill_btn.theme = THEME
	UI.style_tablet_button(_pill_btn, 12.0, 5.0)
	_pill_btn.pressed.connect(_set_collapsed.bind(false))
	add_child(_pill_btn)

	_card.name = "BeginnerGuideCard"
	_card.theme = THEME
	_card.custom_minimum_size.x = 304
	_card.size.x = 304
	UI.set_panel_style(_card, UI.floating_slip(14, 14, 10))
	add_child(_card)
	var body := VBoxContainer.new()
	UI.set_spacing(body, 7)
	_card.add_child(body)
	var header := HBoxContainer.new()
	UI.set_spacing(header, 6)
	body.add_child(header)
	_title_lbl.theme_type_variation = &"InkSectionTitle"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_lbl)
	_progress_lbl.theme_type_variation = &"CaptionLabel"
	UI.set_ink(_progress_lbl, UI.SEAL)
	header.add_child(_progress_lbl)

	var collapse := Button.new()
	_collapse_button = collapse
	collapse.name = "CollapseButton"
	collapse.theme_type_variation = &"CaptionButton"
	UI.set_copy(collapse, GameText.interface("beginner_guide.collapse"))
	UI.style_tablet_button(collapse, 8.0, 2.0)
	collapse.pressed.connect(_set_collapsed.bind(true))
	header.add_child(collapse)

	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.custom_minimum_size.x = 270
	UI.set_ink(_hint_lbl, UI.INK)
	body.add_child(_hint_lbl)
	_reward_lbl.role = &"caption"
	body.add_child(_reward_lbl)

	var actions := HBoxContainer.new()
	UI.set_spacing(actions, 8)
	body.add_child(actions)
	_primary_btn.name = "PrimaryActionButton"
	_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.style_seal_button(_primary_btn, 12.0, 5.0, false)
	_primary_btn.pressed.connect(_on_primary_pressed)
	actions.add_child(_primary_btn)
	_dismiss_btn.name = "DismissButton"
	_dismiss_btn.theme_type_variation = &"CaptionButton"
	UI.set_copy(_dismiss_btn, GameText.interface("beginner_guide.dismiss"))
	UI.style_tablet_button(_dismiss_btn, 8.0, 2.0)
	_dismiss_btn.pressed.connect(_ask_skip.bind(false))
	actions.add_child(_dismiss_btn)
	_board.theme = THEME
	add_child(_board)
	_board.selected.connect(_start_task)
	_board.collect.connect(_claim_task)
	_board.skip_requested.connect(_ask_skip.bind(true))
	for button: Button in [_pill_btn, collapse, _primary_btn, _dismiss_btn]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_card.resized.connect(_place)
	_card.minimum_size_changed.connect(_card.reset_size)
	hide()


func _set_collapsed(value: bool) -> void:
	_break_tip = ""
	_confirm = ""
	_browse = -1
	_collapsed = value
	if value and _summary.has("features"): _lesson = ""
	refresh()


# Passive progress can change milestones without a UI action.
func _on_model_changed() -> void:
	var updated := BeginnerGuide.evaluate_state(_controller.model.state)
	if updated != _summary:
		if updated.has("features") and _summary.has("features") and not updated.dismissed:
			for id: String in updated.ready:
				if id not in _summary.ready and not _done(id):
					var title_key := "beginner_guide.step." + id + ".title"
					_services.notifications.notify(GameText.interface("beginner_guide.notice") % GameText.interface(title_key), &"", "", 0)
					break
		_sync_access()
		_summary = updated
		_schedule()


func refresh() -> void:
	_summary = BeginnerGuide.evaluate_state(_controller.model.state)
	_schedule()


func _task_progress() -> Array:
	if not _summary.has("map_seen"):
		return [int(_summary.completed), int(_summary.total)]
	return [int(_summary.completed) + int(_summary.map_seen), int(_summary.total) + 1]


func _present() -> void:
	_queued = false
	_board.hide()
	_dock_guide()
	set_process(false)
	_drag_active = false
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.item_rect_changed.disconnect(_follow_target)
	if not _anchors.is_empty() and is_instance_valid(_anchors[0]) and _anchors[0].tree_exited.is_connected(_schedule):
		_anchors[0].tree_exited.disconnect(_schedule)
	if not _anchors.is_empty() and is_instance_valid(_anchors[0]) and _anchors[0].visibility_changed.is_connected(_schedule):
		_anchors[0].visibility_changed.disconnect(_schedule)
	_anchors.clear()
	hide()
	if not is_inside_tree() or _host.modal.visible or _controller.awaiting_account: return
	if not _break_tip.is_empty() and _host.management_window.visible and _growth != null and _growth.sheet.visible:
		_spot = Rect2()
		_destination = _break_tip
		_card.show()
		_shade.hide()
		_pill_btn.hide()
		_dismiss_btn.hide()
		_reward_lbl.hide()
		_primary_btn.show()
		UI.set_copy(_title_lbl, GameText.five_class("nav.skills"))
		UI.set_copy(_progress_lbl, "")
		var message_key := "beginner_guide." + _break_tip
		UI.set_copy(_hint_lbl, GameText.interface(message_key))
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.go"))
		UI.set_copy(_collapse_button, GameText.interface("beginner_guide.collapse"))
		show()
		_place()
		return
	if _growth == null or not _growth.sheet.visible or not _host.management_window.visible: _break_tip = ""
	if _growth != null and _growth.sheet.visible and _summary.has("features"):
		var confirmation := _field("GearConfirm")
		if confirmation != null and confirmation.is_visible_in_tree():
			return
	if not _summary.visible or _host.active_page == "tasks":
		return
	if not _host.management_window.visible:
		return
	var on_map := _page.is_visible_in_tree()
	if on_map and (_page.training_panel != null or _page.arena_host.has_node("CertificateOverlay")):
		return
	var staged := _summary.has("features")
	if staged and not on_map and _host.active_page not in ["camp", "roster", "forge"] and (_growth == null or not _growth.sheet.visible):
		return
	if not staged and not on_map and (_lesson.is_empty() or _growth == null or not _growth.routes_enabled):
		return
	for popup: Control in [_page.chapter_popup, _page.dual_roster, _page.formation, _page.supply_slip]:
		if popup.is_visible_in_tree():
			return
	var deploying: bool = _page.battle_layer.is_deploying()
	if on_map and _page.battle_running and (not deploying or _collapsed or _summary.current_index != 0):
		return
	if staged:
		if _done(_lesson):
			_lesson = ""
			_board.reset_board()
		if _browse >= 0 and _summary.steps[_browse].done: _browse = -1
		if _summary.paused and _confirm.is_empty() and _browse < 0:
			_lesson = ""
			if not _summary.dismissed: return
			_collapsed = true
		var first: bool = not _done("expedition") and _browse < 0 and _summary.current_index == 0
		var sheet_open: bool = _growth != null and _growth.sheet.visible
		if _confirm.is_empty() and _browse < 0 and _lesson.is_empty() and not deploying:
			if sheet_open and not _collapsed and not _summary.paused and _summary.current_index >= 0 and _task_target(_summary.current_step.id) != null:
				_lesson = _summary.current_step.id
			elif not first or _collapsed or not on_map:
				_card.hide()
				_pill_btn.hide()
				_spot = Rect2()
				_shade.hide()
				_destination = _summary.current_step.get("id", "")
				_board.present(_summary, _host.refs.management_surface.get_global_rect())
				if sheet_open: _board.position.y = _host.refs.management_surface.get_global_rect().end.y - _board.size.y - 16
				show()
				return
		if deploying: set_process(true)
		UI.set_copy(_collapse_button, GameText.interface("beginner_guide.board.exit"))
	_card.visible = not _collapsed
	_pill_btn.visible = _collapsed
	_spot = Rect2()
	_destination = ""
	var progress := _task_progress()
	if _collapsed:
		var key := "beginner_guide.pill_ready" if _summary.all_done else "beginner_guide.pill_progress"
		UI.set_copy(_pill_btn, GameText.interface(key) % progress)
		_pill_btn.reset_size()
		var surface: Rect2 = _host.refs.management_surface.get_global_rect()
		_pill_btn.position = Vector2(surface.get_center().x - _pill_btn.size.x * 0.5, surface.position.y + 14)
	elif staged:
		_present_task(on_map, deploying)
	elif not on_map:
		if not _present_lesson():
			return
	elif _summary.current_index == 0:
		if not _guide_first_battle(deploying):
			return
	else:
		_show_milestone(progress)
	_shade.visible = _spot.has_area()
	show()
	_place()


func _guide_first_battle(deploying: bool) -> bool:
	if deploying:
		var layer_view: Control = _page.battle_layer
		var member: Button
		for slot: Button in layer_view.deploy_bench_row.get_children():
			if slot.is_queued_for_deletion() or slot.disabled:
				continue
			if not slot.is_deployed:
				return _point(slot, GameText.interface("beginner_guide.deploy"), 3)
			if member == null:
				member = slot
		if not _located and member != null:
			return _point(member, GameText.interface("beginner_guide.locate"), 3)
		return _point(layer_view.deploy_action_button, GameText.interface("beginner_guide.fight"), 4)

	var route: Control = _page.map_view
	if not route.is_visible_in_tree() or route.locations.is_empty():
		return false
	var first := str(route.locations[0].id)
	if route.selected_id == first and not _page.start_button.disabled:
		if _page._start_button_mode == "occupied":
			var snapshot: Dictionary = _page.team_snaps.get(_page._resume_team, {})
			return snapshot.get("phase") == "deploy" and _point(_page.start_button, GameText.interface("beginner_guide.resume"), 2)
		var hint := GameText.interface("beginner_guide.party") if _page.party_entries.is_empty() else GameText.interface("beginner_guide.depart")
		return _point(_page.start_button, hint, 2)
	var marker: Button = route.marker_for(first)
	if marker == null or not route.get_global_rect().has_point(marker.get_global_rect().get_center()):
		return _point(_page.frontier_button, GameText.interface("beginner_guide.frontier"), 1)
	return _point(marker, _step_hint("expedition"), 1)


func _point(target: Button, hint: String, number: int) -> bool:
	if not is_instance_valid(target) or target.disabled or not _highlight(target, hint):
		return false
	UI.set_copy(_title_lbl, _step_title("expedition"))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.board.step") % [number, 4])
	return true


func _highlight(target: Control, hint: String) -> bool:
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		return false
	# Containers lay out the bench and reparent the fight button after the board changes phase.
	# Gear confirmation replaces its own controls without rebuilding the parent sheet.
	target.tree_exited.connect(_schedule, CONNECT_ONE_SHOT)
	target.visibility_changed.connect(_schedule, CONNECT_ONE_SHOT)
	var anchor: Control = target
	while anchor != null:
		_anchors.append(anchor)
		anchor.item_rect_changed.connect(_follow_target)
		anchor = anchor.get_parent_control()
	_follow_target()
	UI.set_copy(_hint_lbl, hint)
	_primary_btn.hide()
	_reward_lbl.hide()
	_dismiss_btn.show()
	return true


func _follow_target() -> void:
	if _anchors.is_empty() or not is_instance_valid(_anchors[0]):
		return
	_spot = _anchors[0].get_global_rect().grow(6).intersection(_host.refs.management_surface.get_global_rect())
	_shade.visible = _spot.has_area()
	_place()


func _on_growth_rebuilt() -> void:
	if _summary.has("features"):
		_schedule()
		return
	if _lesson.is_empty() or _collapsed or not _summary.visible:
		return
	if _lesson == "roster" and _growth.tab == 0 and _growth.section == "skills" and _growth.skill == "ult" and not _done("roster"):
		_controller.request_action("beginner_guide_visit", "roster")
	refresh()


func _done(id: String) -> bool:
	for step: Dictionary in _summary.steps:
		if step.id == id:
			return step.done
	return false


func _next_lesson() -> String:
	if _summary.all_done:
		return "claim"
	var current := "workshop" if _lesson == "gather" else _lesson
	var reached := false
	for step: Dictionary in _summary.steps:
		if reached and not step.done:
			return step.id
		if step.id == current:
			reached = true
	return "expedition"


func _offer(destination: String) -> void:
	_destination = destination
	var key := "beginner_guide.return_map"
	match destination:
		"roster": key = "beginner_guide.open_roster"
		"camp": key = "beginner_guide.open_camp"
		"workshop": key = "beginner_guide.open_forge"
		"social": key = "beginner_guide.open_social"
		"race": key = "beginner_guide.open_race"
		"gather": key = "beginner_guide.open_gather"
		"claim": key = "beginner_guide.claim"
	UI.set_copy(_primary_btn, GameText.interface(key))
	_primary_btn.show()


func _tip(target: Control, hint: String, destination := "") -> bool:
	if not _highlight(target, hint):
		return false
	if not destination.is_empty():
		_offer(destination)
	if _growth != null and _growth.content.is_ancestor_of(target):
		var key := _lesson + str(target.name) if not target.has_meta("growth_action") else str(target.get_meta("growth_action")) + str(target.get_meta("growth_target"))
		if _last_scroll_target != key:
			_last_scroll_target = key
			_reveal_control.call_deferred(target)
	return true


func _reveal_control(target: Control) -> void:
	if not is_instance_valid(target) or _anchors.is_empty() or target != _anchors[0]:
		return
	if _growth.scroll.is_ancestor_of(target):
		_growth.scroll.ensure_control_visible(target)


func _action_button(action: String, target := "") -> Button:
	for button: Button in _growth.content.find_children("*", "Button", true, false):
		if button.get_meta("growth_action", "") == action and (target.is_empty() or button.get_meta("growth_target", "") == target):
			return button
	return null


func _field(key: String) -> Control:
	return _growth.content.find_child(key, true, false) as Control


func _present_lesson() -> bool:
	if _summary.all_done and _lesson != "workshop":
		_show_milestone(_task_progress())
		return true
	UI.set_copy(_title_lbl, GameText.interface("beginner_guide.gather_title") if _lesson == "gather" else _step_title(_lesson))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % _task_progress())
	match _lesson:
		"roster": return _guide_roster()
		"camp", "gather": return _guide_camp()
		"workshop": return _guide_workshop()
		"social": return _guide_neighbors()
		"race":
			UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.social_done"))
			_reward_lbl.hide()
			_dismiss_btn.hide()
			_offer("expedition")
			return true
	return false


func _guide_roster() -> bool:
	if not _growth.sheet.visible:
		return _tip(_growth.entry, GameText.interface("beginner_guide.member"))
	if _growth.tab != 0:
		return false
	if _growth.section != "skills":
		return _tip(_field("Section_skills"), GameText.interface("beginner_guide.skills"))
	if not _done("roster"):
		return _tip(_field("Skill_ult"), GameText.interface("beginner_guide.ultimate"))
	return _tip(_field("SkillDescription"), GameText.interface("beginner_guide.skill_seen"), _next_lesson())


func _room_entry(camp: Control, room: String) -> Button:
	var rooms: Dictionary = camp._hotspot_buttons if camp.active_drawer.is_empty() else camp.room_switch_buttons
	return rooms.get(room)


func _guide_neighbors() -> bool:
	var camp: Control = _host.pages.camp
	if camp.transition_active:
		return false
	if camp.active_drawer != "neighbors":
		return _tip(_room_entry(camp, "neighbors"), GameText.interface("beginner_guide.veranda"))
	var panel: Control = camp.neighbors_panel
	if _done("social"):
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.met"))
		_offer("expedition")
	elif panel.dossier_open:
		var greet := panel.dossier.find_child("GreetAction", true, false) as Button
		if greet == null:
			return false
		if greet.artifact_kind == "wake_bell":
			return _tip(greet, GameText.interface("beginner_guide.asleep"), "race")
		if not greet.disabled:
			return _tip(greet, GameText.interface("beginner_guide.greet"))
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.away"))
		_offer("race")
	else:
		for portrait: Control in panel.stage._portraits.values():
			if portrait.is_visible_in_tree() and not portrait.sleeping:
				return _tip(portrait, GameText.interface("beginner_guide.neighbor"))
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.away"))
		_offer("race")
	_reward_lbl.hide()
	_dismiss_btn.hide()
	return true


func _guide_camp() -> bool:
	var camp: Control = _host.pages.camp
	var gathering := _lesson == "gather"
	if not _growth.sheet.visible:
		if camp.transition_active:
			return false
		var room := "store" if gathering else "expansion"
		if camp.active_drawer != room:
			return _tip(_room_entry(camp, room), GameText.interface("beginner_guide.storage" if gathering else "beginner_guide.hall"))
		if gathering:
			return _tip(camp.growth_stock_button, GameText.interface("beginner_guide.production"))
		return _tip(camp.growth_build_button, GameText.interface("beginner_guide.buildings"))
	if _growth.tab != 3:
		return false
	if gathering:
		if _growth.camp_area != "stock":
			return _tip(_field("Activity_stock"), GameText.interface("beginner_guide.production"))
		var gather := _action_button("five_gather", "iron")
		if _growth.state.five_class.gather == "iron":
			return _tip(gather, GameText.interface("beginner_guide.gathering"), _next_lesson())
		return _tip(gather, GameText.interface("beginner_guide.choose_iron"), _next_lesson())
	if _growth.camp_area != "build":
		return _tip(_field("Activity_build"), GameText.interface("beginner_guide.buildings"))
	var fire := _action_button("five_build", "fire")
	if _done("camp"):
		return _tip(_field("Activity_build"), GameText.interface("beginner_guide.fire_done"), _next_lesson())
	if fire == null:
		return false
	if not fire.disabled:
		return _tip(fire, GameText.interface("beginner_guide.fire"))
	var offer: Dictionary = fire.get_meta("growth_offer")
	var missing := int(offer.wood) - int(_growth.state.wood)
	var hint := GameText.interface("beginner_guide.wood_short") % missing if missing > 0 else str(offer.reason)
	return _tip(fire, hint, _next_lesson())


func _guide_workshop() -> bool:
	var forge: Control = _host.pages.forge
	if not _growth.sheet.visible:
		if forge.active_station == "smelt" and is_instance_valid(forge.primary_seal_btn):
			var bellows: Button = forge.primary_seal_btn
			if _done("workshop"):
				return _tip(bellows, GameText.interface("beginner_guide.workshop_done"), _next_lesson())
			return _tip(bellows, GameText.interface("beginner_guide.smelt_short" if bellows.disabled else "beginner_guide.smelt"))
		if not forge.active_station.is_empty():
			return false
		return _tip(forge.veranda_bar.find_child("OpenCharacterEquipment", true, false), GameText.interface("beginner_guide.gear"))
	if _growth.tab != 1:
		return false
	if _growth.slot != "weapon":
		return _tip(_field("GearSlot_weapon"), GameText.interface("beginner_guide.weapon"))
	var enhance := _action_button("five_enhance")
	if enhance != null:
		return _tip(enhance, GameText.interface("beginner_guide.worn" if enhance.disabled else "beginner_guide.enhance"), _next_lesson())
	var wear := _action_button("five_wear", str(_growth.selected) + "@weapon@" + _crafted_uid)
	if wear == null:
		wear = _action_button("five_wear")
	if wear != null and not wear.disabled:
		return _tip(wear, GameText.interface("beginner_guide.wear"))
	var gift := _action_button("five_gift")
	if gift != null and not gift.disabled:
		return _tip(gift, GameText.interface("beginner_guide.gift"))
	var craft := _action_button("five_craft")
	if craft == null:
		return false
	if not craft.disabled:
		return _tip(craft, GameText.interface("beginner_guide.craft"))
	var offer: Dictionary = craft.get_meta("growth_offer")
	if offer.get("code") != "five.resources":
		return _tip(craft, GameText.interface("beginner_guide.busy"), _next_lesson())
	var iron := int(offer.materials.get("iron", 0)) - int(_growth.state.materials.get("iron", 0))
	var gold := int(offer.cost) - int(_growth.state.gold)
	if iron > 0:
		var picking_iron: bool = _growth.state.five_class.gather == "iron"
		var key := "beginner_guide.iron_farming" if picking_iron else "beginner_guide.iron_short"
		var hint := GameText.interface(key) % iron
		if gold > 0:
			hint = GameText.interface("beginner_guide.also_gold") % [gold, hint]
		return _tip(craft, hint, _next_lesson() if picking_iron else "gather")
	return _tip(craft, GameText.interface("beginner_guide.gold_short") % gold, _next_lesson())


func _show_milestone(progress: Array) -> void:
	var step_id := str(_summary.current_step.get("id", ""))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % progress)
	UI.set_copy(_title_lbl, GameText.interface("beginner_guide.title") if _summary.all_done else _step_title(step_id))
	UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.all_done_hint") if _summary.all_done else _step_hint(step_id))
	_offer("claim" if _summary.all_done else step_id)
	_dismiss_btn.visible = not _summary.all_done
	_reward_lbl.visible = _summary.all_done
	if _summary.all_done:
		UI.set_copy(_reward_lbl, GameText.interface("beginner_guide.reward_preview") % [_summary.reward_gold, _summary.reward_wood])


func _place() -> void:
	if not visible or not _card.visible:
		return
	var bounds: Rect2 = _host.refs.management_surface.get_global_rect().grow(-16)
	var pos := Vector2(bounds.get_center().x - _card.size.x * 0.5, bounds.position.y + 52)
	if _spot.has_area():
		pos.x = _spot.get_center().x - _card.size.x * 0.5
		pos.y = _spot.position.y - _card.size.y - 24 if _spot.get_center().y > bounds.get_center().y else _spot.end.y + 24
	# The portrait column stays clear of tabs and action rows during sheet rebuilds.
	if _summary.has("features") and _growth != null and _growth.sheet.visible and _growth.tab == 0:
		pos = bounds.position + Vector2(10, 52)
	_card.position = pos.clamp(bounds.position, bounds.end - _card.size).round()
	_shade.queue_redraw()


func _deployment_zone() -> Rect2:
	if not _page.battle_layer.is_deploying(): return Rect2()
	var battle: Control = _page.battle_layer.battle_view
	var data: Dictionary = battle.snapshot.get("map", {})
	var board: Rect2 = battle._board_rect()
	var width := int(data.get("width", 0))
	if width <= 0: return Rect2()
	var cell := board.size.x / width
	var zone := Rect2()
	for y in int(data.get("height", 0)):
		for x in width:
			if preload("res://scripts/battle_art/board_art_renderer.gd").deployment(data, Vector2i(x, y)) != "1": continue
			var tile := Rect2(board.position + Vector2(x, y) * cell, Vector2.ONE * cell)
			zone = zone.merge(tile) if zone.has_area() else tile
	if not zone.has_area(): return Rect2()
	return battle.get_global_transform_with_canvas() * zone.grow(3)


func _process(_delta: float) -> void:
	if not visible or not _shade.is_inside_tree(): return
	var battle: Control = _page.battle_layer.battle_view
	var dragging: bool = not battle._dragging_unit_id.is_empty() or not battle._bench_drag.is_empty()
	if dragging != _drag_active:
		_drag_active = dragging
		_shade.visible = _spot.has_area()
		_card.visible = not _collapsed
		_shade.queue_redraw()
		if not dragging: _place()


func _draw_spotlight() -> void:
	if not _spot.has_area():
		return
	var bounds: Rect2 = _host.refs.management_surface.get_global_rect()
	var tint := Color(0.08, 0.06, 0.04, 0.32)
	var pieces: Array[Rect2] = [bounds]
	for hole: Rect2 in [_spot, _deployment_zone()]:
		if not hole.has_area(): continue
		var rest: Array[Rect2] = []
		for part in pieces:
			var cut := part.intersection(hole)
			if not cut.has_area():
				rest.append(part)
				continue
			rest.append(Rect2(part.position, Vector2(part.size.x, cut.position.y - part.position.y)))
			rest.append(Rect2(part.position.x, cut.end.y, part.size.x, part.end.y - cut.end.y))
			rest.append(Rect2(part.position.x, cut.position.y, cut.position.x - part.position.x, cut.size.y))
			rest.append(Rect2(cut.end.x, cut.position.y, part.end.x - cut.end.x, cut.size.y))
		pieces = rest
	for piece in pieces:
		if piece.has_area(): _shade.draw_rect(piece, tint)
	if _spot.get_center().x < _card.position.x or _spot.get_center().x > _card.position.x + _card.size.x:
		return
	var above := _card.position.y < _spot.position.y
	var base := Vector2(_spot.get_center().x, _card.position.y + _card.size.y if above else _card.position.y)
	var tip := base + Vector2(0, 14 if above else -14)
	_shade.draw_colored_polygon(PackedVector2Array([base - Vector2(11, 0), tip, base + Vector2(11, 0)]), UI.PAPER_BASE)


func _on_primary_pressed() -> void:
	if not _break_tip.is_empty():
		var route := _break_tip
		_break_tip = ""
		_growth.open_guide(route)
		refresh()
		return
	if _summary.has("features"):
		_open_task()
		return
	if _destination == "claim":
		_controller.request_action("beginner_guide_claim", "")
		return
	var destination := _destination
	if destination == "expedition":
		_collapsed = true
		_host._navigate("expedition", "map")
		return
	var routes := {"roster": "roster", "camp": "camp", "workshop": "forge", "social": "camp", "race": "pvp", "gather": "camp"}
	if not routes.has(destination):
		return
	if _growth != null and _growth.sheet.visible:
		_growth.close()
	_host._navigate(routes[destination], "", true)
	_lesson = destination
	if destination == "roster" and not _host.presentation.members.get(_host.selected_hero, {}).get("owned", false):
		for member in _controller.model.state.roster:
			if _host.presentation.members.get(member.id, {}).get("owned", false):
				_host._select_hero(member.id)
				break
	_schedule()


func _on_action_executed(action: String, _id: String, _domain: StringName, result: Dictionary) -> void:
	if action == "five_break" and result.has("break_tip"):
		_break_tip = "break%d" % int(result.break_tip)
	if result.get("ok", false) and action in ["five_gift", "five_craft"]:
		_crafted_uid = str(result.get("uid", ""))
	refresh()


func _on_page_navigated(_from_page: String, to_page: String) -> void:
	if to_page == "expedition":
		_dock_first = false
		if _summary.has("features") and not _summary.map_seen and _page.viewing_team < 0:
			_controller.perform("beginner_guide_visit", "map_seen")
			_collapsed = _summary.get("paused", false)
	_lesson = ""
	_last_scroll_target = ""
	if _summary.has("features"):
		_confirm = ""
		_browse = -1
		refresh()
		return
	if to_page == "pvp" and _summary.get("visible", false):
		_controller.request_action("beginner_guide_visit", "")
	refresh()
	if _summary.visible and _summary.current_index > 0 and not _collapsed:
		for step: Dictionary in _summary.steps:
			if step.page == to_page and not step.done:
				_lesson = step.id
				break
	if to_page == "camp" and _summary.current_step.get("id") == "social" and not _collapsed:
		_lesson = "social"
	if to_page == "forge" and _growth != null:
		var forge: Control = _host.pages.forge
		if not forge.smelt_table.smelt_availability_changed.is_connected(_schedule):
			forge.smelt_table.smelt_availability_changed.connect(_schedule)
		for control: Control in [forge.veranda_bar, forge.smelt_table]:
			if not control.visibility_changed.is_connected(_schedule):
				control.visibility_changed.connect(_schedule)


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


func _focus_task(feature: String) -> void:
	_browse = BeginnerGuide.LESSONS.find(feature)
	_lesson = ""
	_confirm = ""
	_collapsed = false
	refresh()


func _claim_task(id: String) -> void:
	_controller.request_action("beginner_guide_claim", id)
	refresh()


func _start_task(id: String) -> void:
	_board.reset_board()
	_collapsed = false
	_confirm = ""
	_destination = id
	_browse = BeginnerGuide.LESSONS.find(id)
	_open_task()


func _ask_skip(all: bool) -> void:
	if not _summary.has("features"):
		_controller.request_action("beginner_guide_dismiss", "")
		return
	if not _confirm.is_empty():
		_confirm = ""
	else:
		_collapsed = false
		_confirm = "all" if all else _destination
		if not all:
			_browse = BeginnerGuide.LESSONS.find(_destination)
	_schedule()


func _present_task(on_map: bool, deploying: bool) -> void:
	var index := _browse if _browse >= 0 else BeginnerGuide.LESSONS.find(_lesson)
	if index < 0: index = maxi(0, int(_summary.current_index))
	var step: Dictionary = _summary.steps[index]
	_destination = step.id
	_reward_lbl.hide()
	_dismiss_btn.visible = step.status in ["pending", "learning"]
	_primary_btn.show()
	UI.set_copy(_dismiss_btn, GameText.interface("beginner_guide.skip"))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % _task_progress())
	var prefix := "beginner_guide.step." + str(step.id)
	UI.set_copy(_title_lbl, GameText.interface(prefix + ".title"))
	var hint := GameText.interface(prefix + ".hint")
	if not _confirm.is_empty():
		if _confirm == "all":
			UI.set_copy(_title_lbl, GameText.interface("beginner_guide.skip_all"))
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.confirm_all" if _confirm == "all" else "beginner_guide.confirm"))
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.accept"))
		UI.set_copy(_dismiss_btn, GameText.interface("beginner_guide.cancel"))
		_dismiss_btn.show()
		return
	if step.status == "locked" and step.id == "talent":
		_destination = "level"
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.talent_locked"))
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.step.level.title"))
		return
	if step.status == "locked":
		_destination = "map"
		UI.set_copy(_hint_lbl, GameText.interface("beginner_guide.locked") % [step.stage, hint])
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.return_map"))
		return
	if not step.requires.is_empty():
		UI.set_copy(_hint_lbl, hint)
		UI.set_copy(_primary_btn, GameText.interface("beginner_guide.need_gear" if step.requires == "equip" else "beginner_guide.need_promotion"))
		return
	if on_map and index == 0 and not step.done and (_growth == null or not _growth.sheet.visible) and _guide_first_battle(deploying):
		return
	UI.set_copy(_hint_lbl, hint)
	UI.set_copy(_primary_btn, GameText.interface("beginner_guide.learn"))
	if _growth != null and _growth.sheet.visible and _growth.tab == 0:
		var sections := {"equip":"gear", "enhance":"gear", "level":"level", "promote":"quality", "talent":"talents"}
		if sections.get(step.id, "") == _growth.section:
			_primary_btn.hide()
			var control := _task_target(step.id)
			if control != null and not control.is_queued_for_deletion():
				_tip(control, hint)
			return
	if _lesson == step.id and not deploying:
		var target := _task_target(step.id)
		if step.id in ["recruit", "campfire", "join_mage", "join_cleric"] or target == null:
			_card.hide()
			_shade.hide()
			_board.present(_summary, _host.refs.management_surface.get_global_rect())
			_board.position.y = _host.refs.management_surface.get_global_rect().end.y - _board.size.y - 15
			return
		if _tip(target, hint):
			_dismiss_btn.visible = not step.done
		elif _growth != null and _growth.sheet.visible:
			_card.hide()
			_board.present(_summary, _host.refs.management_surface.get_global_rect())
			_board.position.y = _host.refs.management_surface.get_global_rect().end.y - _board.size.y - 15


func _open_task() -> void:
	if not _confirm.is_empty():
		_controller.request_action("beginner_guide_dismiss", _confirm)
		_confirm = ""
		_browse = -1
		_lesson = ""
		refresh()
		return
	var id := _destination
	if id in ["enhance", "talent"]:
		var requirement: String = _summary.steps[BeginnerGuide.LESSONS.find(id)].requires
		if not requirement.is_empty():
			id = requirement
			_browse = BeginnerGuide.LESSONS.find(id)
	if id != "map" and not _done(id):
		if not _controller.perform("beginner_guide_visit", id).ok:
			refresh()
			return
		_browse = -1
	if _growth != null and _growth.sheet.visible:
		_growth.close()
	if id == "expedition" and _page.selected_team != 0 and not _done(id):
		_page._set_selected_team(0, true)
	if id in BeginnerGuide.JOIN or id in ["map", "expedition", "scroll"]:
		_host._navigate("expedition", "map")
		if id in BeginnerGuide.JOIN and _page.roster_pill_button != null:
			_page._set_selected_team(0, true)
			_page.roster_pill_button.call_deferred("emit_signal", "pressed")
		_collapsed = id == "map" and (_summary.current_index != 0 or _summary.paused)
	elif _growth != null:
		if not _host.management_window.visible or _host.active_page == "tasks": _host._navigate("camp" if id in ["campfire", "recruit"] else "roster")
		_growth.open_guide(id)
	_lesson = "" if id == "map" else id
	refresh()


func _task_target(id: String) -> Control:
	if id in BeginnerGuide.JOIN:
		return _page.roster_pill_button
	if id == "scroll":
		return _page.preparation_row.get_node_or_null("CertificateEntry") as Control
	if _growth == null: return null
	if id in ["recruit", "campfire"] and _growth.content.is_visible_in_tree():
		return _action_button("five_hire" if id == "recruit" else "five_build", "" if id == "recruit" else "fire")
	if not _growth.sheet.visible: return null
	match id:
		"level": return _action_button("five_study")
		"talent":
			var confirm := _field("ConfirmTalents")
			if confirm != null: return confirm
			for add: Button in _growth.content.find_children("Add*", "Button", true, false):
				if not add.disabled and add.is_visible_in_tree(): return add
			return _field("Skill_basic")
		"promote":
			for key: String in ["AptitudeKeepButton", "AptitudeConfirmYes", "AptitudePromoteButton"]:
				var control := _field(key)
				if control != null and control.is_visible_in_tree(): return control
		"equip", "enhance":
			var legacy := _action_button("five_wear" if id == "equip" else "five_enhance")
			if legacy != null:
				return legacy
			for key: String in ["GearAction_five_wear" if id == "equip" else "GearAction_enhance", "GearItem*" if id == "equip" else "GearWorn", "GearEquip"]:
				var found := _field(key)
				if found != null:
					return found
	return null
