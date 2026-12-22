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
var _lesson := ""
var _destination := ""
var _crafted_uid := ""
var _last_scroll_target := ""
var _collapsed := true
var _pending_open := false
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


func _reset() -> void:
	_lesson = ""
	_destination = ""
	_crafted_uid = ""
	_last_scroll_target = ""
	_pending_open = false
	_collapsed = true
	_located = false
	refresh()


## Called after account resolution and modal cleanup, never from a login form submission.
func open_after_login() -> void:
	var summary := BeginnerGuide.evaluate_state(_controller.model.state)
	if not summary.visible or summary.current_index != 0 or not _page.team_snaps.is_empty():
		return
	_pending_open = true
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
	_dismiss_btn.pressed.connect(_controller.request_action.bind("beginner_guide_dismiss", ""))
	actions.add_child(_dismiss_btn)
	for button: Button in [_pill_btn, collapse, _primary_btn, _dismiss_btn]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_card.resized.connect(_place)
	_card.minimum_size_changed.connect(_card.reset_size)
	hide()


func _set_collapsed(value: bool) -> void:
	_collapsed = value
	refresh()


# Passive progress can change milestones without a UI action.
func _on_model_changed() -> void:
	var updated := BeginnerGuide.evaluate_state(_controller.model.state)
	if updated != _summary:
		_summary = updated
		_schedule()


func refresh() -> void:
	_summary = BeginnerGuide.evaluate_state(_controller.model.state)
	_schedule()


func _present() -> void:
	_queued = false
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.item_rect_changed.disconnect(_follow_target)
	_anchors.clear()
	hide()
	if not is_inside_tree() or _host.modal.visible or _controller.awaiting_account or not _summary.visible:
		return
	if _pending_open:
		_pending_open = false
		_collapsed = false
		_host._navigate("expedition", "map")
	if not _host.management_window.visible:
		return
	var on_map := _page.is_visible_in_tree()
	if on_map and _page.training_panel != null:
		return
	if not on_map and (_lesson.is_empty() or _growth == null or not _growth.routes_enabled):
		return
	for popup: Control in [_page.chapter_popup, _page.dual_roster, _page.formation, _page.supply_slip]:
		if popup.is_visible_in_tree():
			return
	var deploying: bool = _page.battle_layer.is_deploying()
	if on_map and _page.battle_running and (not deploying or _collapsed or _summary.current_index != 0):
		return
	_card.visible = not _collapsed
	_pill_btn.visible = _collapsed
	_spot = Rect2()
	_destination = ""
	var progress := [_summary.completed, _summary.total]
	if _collapsed:
		var key := "beginner_guide.pill_ready" if _summary.all_done else "beginner_guide.pill_progress"
		UI.set_copy(_pill_btn, GameText.interface(key) % progress)
		_pill_btn.reset_size()
		var surface: Rect2 = _host.refs.management_surface.get_global_rect()
		_pill_btn.position = Vector2(surface.get_center().x - _pill_btn.size.x * 0.5, surface.position.y + 14)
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
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % [number, 4])
	return true


func _highlight(target: Control, hint: String) -> bool:
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		return false
	# Containers lay out the bench and reparent the fight button after the board changes phase.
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
	if _growth.content.is_ancestor_of(target):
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
		_show_milestone([_summary.completed, _summary.total])
		return true
	UI.set_copy(_title_lbl, GameText.interface("beginner_guide.gather_title") if _lesson == "gather" else _step_title(_lesson))
	UI.set_copy(_progress_lbl, GameText.interface("beginner_guide.progress") % [_summary.completed, _summary.total])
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
	if _field("GearBasic") != null and _field("GearSlot_weapon") == null:
		return _tip(_field("GearBasic"), GameText.interface("beginner_guide.basic"))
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
	_card.position = pos.clamp(bounds.position, bounds.end - _card.size).round()
	_shade.queue_redraw()


func _draw_spotlight() -> void:
	if not _spot.has_area():
		return
	var bounds: Rect2 = _host.refs.management_surface.get_global_rect()
	var tint := Color(0.08, 0.06, 0.04, 0.32)
	_shade.draw_rect(Rect2(bounds.position, Vector2(bounds.size.x, _spot.position.y - bounds.position.y)), tint)
	_shade.draw_rect(Rect2(bounds.position.x, _spot.end.y, bounds.size.x, bounds.end.y - _spot.end.y), tint)
	_shade.draw_rect(Rect2(bounds.position.x, _spot.position.y, _spot.position.x - bounds.position.x, _spot.size.y), tint)
	_shade.draw_rect(Rect2(_spot.end.x, _spot.position.y, bounds.end.x - _spot.end.x, _spot.size.y), tint)
	var above := _card.position.y < _spot.position.y
	var base := Vector2(_spot.get_center().x, _card.position.y + _card.size.y if above else _card.position.y)
	var tip := base + Vector2(0, 14 if above else -14)
	_shade.draw_colored_polygon(PackedVector2Array([base - Vector2(11, 0), tip, base + Vector2(11, 0)]), UI.PAPER_BASE)


func _on_primary_pressed() -> void:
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
	if result.get("ok", false) and action in ["five_gift", "five_craft"]:
		_crafted_uid = str(result.get("uid", ""))
	refresh()


func _on_page_navigated(_from_page: String, to_page: String) -> void:
	_lesson = ""
	_last_scroll_target = ""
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
