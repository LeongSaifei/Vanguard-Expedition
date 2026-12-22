class_name CampTopbarRibbons
extends Node
## Coordinator for CampDock's mutually-exclusive 2nd-row hover-unfurl sky ribbons
## (MaterialsRibbon, ExpeditionRibbon, SystemRibbon), diagonal hover-bridge grace timer, and sky canopy animation.

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ExpeditionProgressPie = preload("res://scripts/views/shared/widgets/expedition_progress_pie.gd")
const Ribbon = preload("res://scripts/views/shared/widgets/sky_hover_ribbon.gd")

signal canopy_changed(value: float)
signal storehouse_requested
signal storehouse_focus_requested(mat_id: String)
signal mute_toggle_requested
signal ambient_only_toggle_requested
signal zen_mode_toggle_requested
signal companion_action_requested(verb: String)
signal expedition_team_requested(team: int)
signal utility_visibility_changed(active: bool)
signal chrome_dirty

var host: Control
var materials_ribbon: SkyHoverRibbon
var material_name: Label
var system_ribbon: SkyHoverRibbon
var expedition_ribbon: SkyHoverRibbon
var companion_ribbon: SkyHoverRibbon
var _companion_badge: Control
var _companion_gift_fish_btn: Button
var _companion_spouse_gift_btn: Button
var _team_rows: Array[Dictionary] = []
var system_menu_btn: Button
var system_mute_btn: Button
var system_ambient_btn: Button
var system_zen_btn: Button
var system_settings_btn: Button
var system_save_row: Button
var materials_rows: Dictionary = {}
var canopy_expand := 0.0
var _master_muted := false
var _ambient_only := false
var _zen_mode := false

var _close_timer: Timer
var _ribbon_tween: Tween
var _canopy_tween: Tween
var _ribbon_y := 28.0
var _ribbon_h := 26.0
var _utility_margin_r := 8.0
var _expedition_right_fn: Callable
var _resource_rect_fn: Callable = Callable()
var _utility_rect_fn: Callable = Callable()
var _is_res_point_fn: Callable = Callable()
var _active_page_fn: Callable = Callable()
var _nav_refs: Dictionary = {}
var _dock_refs: Dictionary = {}


func setup(
	p_host: Control,
	p_resources: Array[Dictionary],
	p_base_keys: Dictionary,
	p_nav: Dictionary,
	p_refs: Dictionary,
	p_ribbon_y: float,
	p_ribbon_h: float,
	p_utility_margin_r: float,
	p_resource_rect_fn: Callable,
	p_utility_rect_fn: Callable,
	p_is_res_point_fn: Callable,
	p_active_page_fn: Callable,
	p_expedition_right_fn: Callable
) -> void:
	host = p_host
	_nav_refs = p_nav
	_dock_refs = p_refs
	_ribbon_y = p_ribbon_y
	_ribbon_h = p_ribbon_h
	_utility_margin_r = p_utility_margin_r
	_resource_rect_fn = p_resource_rect_fn
	_utility_rect_fn = p_utility_rect_fn
	_is_res_point_fn = p_is_res_point_fn
	_active_page_fn = p_active_page_fn
	_expedition_right_fn = p_expedition_right_fn
	_ensure_close_timer()
	_build_materials_ribbon(p_resources, p_base_keys)
	_build_system_ribbon()
	_build_expedition_ribbon()
	_build_companion_ribbon()


func _ensure_close_timer() -> void:
	if is_instance_valid(_close_timer):
		return
	_close_timer = Timer.new()
	_close_timer.one_shot = true
	_close_timer.wait_time = 0.18
	_close_timer.timeout.connect(_check_hover_close)
	add_child(_close_timer)


func _create_ribbon(ribbon_name: String) -> SkyHoverRibbon:
	var r := Ribbon.new()
	r.configure(ribbon_name, _ribbon_y, _ribbon_h, 0.0, Ribbon.ACTION_GAP)
	r.mouse_entered.connect(cancel_close_check)
	r.mouse_exited.connect(schedule_close_check)
	r.minimum_size_changed.connect(arrange)
	host.add_child(r)
	return r


func _build_materials_ribbon(resources: Array[Dictionary], base_keys: Dictionary) -> void:
	if is_instance_valid(materials_ribbon):
		return
	materials_ribbon = _create_ribbon("MaterialsRibbon")
	# Keep a fixed name column so the hovered item and its click target never move.
	material_name = Label.new()
	material_name.name = "ResourceName"
	material_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	material_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	material_name.custom_minimum_size.x = 36
	Ribbon.style_caption(material_name, UI.SKY_INK_HOVER)
	materials_ribbon.row.add_child(material_name)
	materials_ribbon.hidden.connect(_clear_material_name)
	for entry in resources:
		var key := String(entry.key)
		if base_keys.has(key):
			UI.ResourceHint.identify(_dock_refs[key + "_icon"], key)
			for control: Control in [_dock_refs[key], _dock_refs[key + "_icon"]]:
				control.mouse_entered.connect(_show_material_name.bind(key))
				control.mouse_exited.connect(_clear_material_name)
			continue
		var content := HBoxContainer.new()
		var ico := UI.icon_rect(String(entry.icon), 16, &"dark_color", true)
		content.add_child(ico)
		var amount := Label.new()
		UI.set_copy(amount, "0")
		amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
		amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		Ribbon.style_caption(amount)
		content.add_child(amount)
		var button := Ribbon.make_action_button("", false, func():
			close_all()
			storehouse_focus_requested.emit(key), cancel_close_check, schedule_close_check, content)
		button.name = key.capitalize() + "Item"
		button.mouse_entered.connect(_show_material_name.bind(key))
		button.mouse_exited.connect(_clear_material_name)
		materials_ribbon.add_action(button)
		materials_rows[key] = {"button": button, "icon": ico, "amount": amount}


func _show_material_name(key: String) -> void:
	UI.set_copy(material_name, UI.Resources.display_name(key))


func _clear_material_name() -> void:
	UI.set_copy(material_name, "")


func _build_expedition_ribbon() -> void:
	var trigger: Button = _nav_refs.expedition
	expedition_ribbon = _create_ribbon("ExpeditionRibbon")
	trigger.mouse_entered.connect(open_expedition)
	trigger.mouse_exited.connect(schedule_close_check)
	trigger.pressed.connect(close_all)
	for team in 2:
		var group := HBoxContainer.new()
		group.add_child(UI.texture_rect(UIIcons.team_banner(team, 16, true, &"dark"), 16))
		var caption := Label.new()
		Ribbon.style_caption(caption)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		group.add_child(caption)
		var pie := ExpeditionProgressPie.new()
		pie.ink = UI.SKY_INK
		group.add_child(pie)
		var button := Ribbon.make_action_button("", false, func():
			close_all()
			expedition_team_requested.emit(team), cancel_close_check, schedule_close_check, group)
		button.name = "Team%d" % team
		expedition_ribbon.add_action(button)
		_team_rows.append({"button": button, "caption": caption, "pie": pie})
		set_team_status(team, {})


func set_second_team_visible(enabled: bool) -> void:
	if _team_rows.size() == 2:
		_team_rows[1].button.visible = enabled
		if expedition_ribbon.visible: arrange()


func set_team_status(team: int, snapshot: Dictionary) -> void:
	if team < 0 or team >= _team_rows.size():
		return
	var entry := _team_rows[team]
	var caption: Label = entry.caption
	var pie: ExpeditionProgressPie = entry.pie
	var kind := TeamStatus.kind(snapshot)
	var show_pie := kind == TeamStatus.Kind.STAGE
	var label := TeamStatus.label(snapshot)
	var layout_changed := caption.text != label or pie.visible != show_pie
	if caption.text != label:
		UI.set_copy(caption, label)
		entry.button.accessibility_name = "%s，%s" % [Glossary.team_name(team), label]
		UI.set_ink(caption, Color("ffae96") if kind == TeamStatus.Kind.FAILED else UI.SKY_INK)
	pie.present(snapshot, show_pie)
	if expedition_ribbon.visible and layout_changed:
		arrange()


func _expedition_trigger_rect() -> Rect2:
	var trigger: Button = _nav_refs.expedition
	return Rect2(trigger.position, trigger.size)


func open_expedition() -> void:
	_open_exclusive(expedition_ribbon)
	for entry in _team_rows:
		entry.pie.queue_redraw()


func _build_system_ribbon() -> void:
	if is_instance_valid(system_menu_btn):
		return
	system_menu_btn = Button.new()
	system_menu_btn.name = "SystemMenuButton"
	system_menu_btn.accessibility_name = GameText.camp_ui("camp_topbar_ribbons.build_system_ribbon.system_menu_btn_accessibility_name")
	system_menu_btn.focus_mode = Control.FOCUS_ALL
	system_menu_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	system_menu_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	system_menu_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button_icon(system_menu_btn, "settings", 16, &"dark_color")
	system_menu_btn.mouse_entered.connect(open_system)
	system_menu_btn.mouse_exited.connect(schedule_close_check)
	system_menu_btn.pressed.connect(toggle_system)
	host.add_child(system_menu_btn)

	system_ribbon = _create_ribbon("SystemRibbon")

	system_mute_btn = Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.system_mute"), false, func():
		close_all()
		mute_toggle_requested.emit(),
		cancel_close_check, schedule_close_check)
	system_mute_btn.name = "MuteToggle"
	system_ribbon.add_action(system_mute_btn)

	system_ambient_btn = Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.system_ambient_only"), false, func():
		close_all()
		ambient_only_toggle_requested.emit(),
		cancel_close_check, schedule_close_check)
	system_ambient_btn.name = "AmbientOnlyToggle"
	system_ribbon.add_action(system_ambient_btn)

	system_zen_btn = Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.system_zen_on"), false, func():
		close_all()
		zen_mode_toggle_requested.emit(),
		cancel_close_check, schedule_close_check)
	system_zen_btn.name = "ZenModeToggle"
	system_ribbon.add_action(system_zen_btn)

	system_settings_btn = Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.build_system_ribbon.system_settings_btn"), false, func():
		close_all()
		if _nav_refs.has("settings") and is_instance_valid(_nav_refs.settings):
			_nav_refs.settings.pressed.emit(),
		cancel_close_check, schedule_close_check)
	system_ribbon.add_action(system_settings_btn)

	system_save_row = Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.build_system_ribbon.system_save_row"), false, func():
		close_all()
		if _dock_refs.has("save") and is_instance_valid(_dock_refs.save):
			_dock_refs.save.pressed.emit(),
		cancel_close_check, schedule_close_check)
	system_ribbon.add_action(system_save_row)

	var hide_btn := Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.build_system_ribbon.hide_btn"), false, func():
		close_all()
		if _dock_refs.has("hide_dock") and is_instance_valid(_dock_refs.hide_dock):
			_dock_refs.hide_dock.pressed.emit(),
		cancel_close_check, schedule_close_check)
	hide_btn.name = "HideDock"
	system_ribbon.add_action(hide_btn)

	var quit_btn := Ribbon.make_action_button(GameText.camp_ui("camp_topbar_ribbons.build_system_ribbon.quit_btn"), true, func():
		close_all()
		if _dock_refs.has("quit") and is_instance_valid(_dock_refs.quit):
			_dock_refs.quit.pressed.emit(),
		cancel_close_check, schedule_close_check)
	quit_btn.name = "Quit"
	system_ribbon.add_action(quit_btn)


func is_materials_open() -> bool:
	return is_instance_valid(materials_ribbon) and materials_ribbon.visible


func _build_companion_ribbon() -> void:
	if is_instance_valid(companion_ribbon):
		return
	companion_ribbon = _create_ribbon("CompanionRibbon")
	var pat_btn := Ribbon.make_action_button(GameText.camp_ui("camp_companion.ribbon.pat"), false, func():
		close_all()
		companion_action_requested.emit("pat"), cancel_close_check, schedule_close_check)
	pat_btn.name = "CompanionPat"
	companion_ribbon.add_action(pat_btn)

	_companion_gift_fish_btn = Ribbon.make_action_button(GameText.camp_ui("camp_companion.ribbon.gift_fish"), false, func():
		close_all()
		companion_action_requested.emit("gift_fish"), cancel_close_check, schedule_close_check)
	_companion_gift_fish_btn.name = "CompanionGiftFish"
	_companion_gift_fish_btn.visible = false
	companion_ribbon.add_action(_companion_gift_fish_btn)

	_companion_spouse_gift_btn = Ribbon.make_action_button(GameText.camp_ui("camp_companion.ribbon.spouse_gift"), false, func():
		close_all()
		companion_action_requested.emit("spouse_gift"), cancel_close_check, schedule_close_check)
	_companion_spouse_gift_btn.name = "CompanionSpouseGift"
	_companion_spouse_gift_btn.self_modulate = Color("ffe382")
	_companion_spouse_gift_btn.visible = false
	companion_ribbon.add_action(_companion_spouse_gift_btn)

	var visit_btn := Ribbon.make_action_button(GameText.camp_ui("camp_companion.ribbon.visit"), false, func():
		close_all()
		companion_action_requested.emit("visit"), cancel_close_check, schedule_close_check)
	visit_btn.name = "CompanionVisit"
	companion_ribbon.add_action(visit_btn)


func bind_companion_badge(badge: Control) -> void:
	_companion_badge = badge
	if not is_instance_valid(badge):
		return
	badge.hover_entered.connect(open_companion)
	badge.hover_exited.connect(schedule_close_check)
	badge.clicked.connect(toggle_companion)


func update_companion_actions(is_spouse: bool, spouse_gift_ready: bool, has_gift_fish: bool) -> void:
	if is_instance_valid(_companion_gift_fish_btn):
		_companion_gift_fish_btn.visible = has_gift_fish
	if is_instance_valid(_companion_spouse_gift_btn):
		_companion_spouse_gift_btn.visible = is_spouse and spouse_gift_ready
	if is_companion_open():
		arrange()


func is_companion_open() -> bool:
	return is_instance_valid(companion_ribbon) and companion_ribbon.visible


func open_companion() -> void:
	if not is_instance_valid(companion_ribbon) or not is_instance_valid(_companion_badge) or not _companion_badge.visible:
		return
	_open_exclusive(companion_ribbon)


func toggle_companion() -> void:
	if is_companion_open():
		close_all()
		return
	open_companion()


func is_system_open() -> bool:
	return is_instance_valid(system_ribbon) and system_ribbon.visible


func is_any_open() -> bool:
	return is_materials_open() or is_system_open() or expedition_ribbon.visible or is_companion_open()


func cancel_close_check() -> void:
	if is_instance_valid(_close_timer):
		_close_timer.stop()


func _exit_tree() -> void:
	cancel_close_check()


func schedule_close_check() -> void:
	# A hover exit can arrive while the dock is being detached.
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	if not is_any_open():
		return
	_ensure_close_timer()
	_close_timer.start()


func point_in_active_zone(p: Vector2) -> bool:
	if is_materials_open():
		var res_rect: Rect2 = _resource_rect_fn.call() if _resource_rect_fn.is_valid() else Rect2()
		if materials_ribbon.contains_hover_bridge(p, res_rect):
			return true
	if is_system_open() and is_instance_valid(system_menu_btn):
		var sys_rect := Rect2(system_menu_btn.position, system_menu_btn.size)
		if system_ribbon.contains_hover_bridge(p, sys_rect):
			return true
	if is_companion_open() and is_instance_valid(_companion_badge):
		var cb_rect := Rect2(_companion_badge.position, _companion_badge.size)
		if companion_ribbon.contains_hover_bridge(p, cb_rect):
			return true
	return expedition_ribbon.contains_hover_bridge(p, _expedition_trigger_rect())


func _check_hover_close() -> void:
	if not is_instance_valid(host):
		return
	var det := host.get_global_transform_with_canvas().determinant()
	if not is_zero_approx(det):
		var p := host.get_local_mouse_position()
		if Rect2(Vector2.ZERO, host.size).has_point(p) and point_in_active_zone(p):
			return
	close_all()


func _set_canopy_expand(value: float) -> void:
	canopy_expand = clampf(value, 0.0, 1.0)
	canopy_changed.emit(canopy_expand)


func _animate_canopy(expanded: bool) -> void:
	var target := 1.0 if expanded else 0.0
	if _canopy_tween != null:
		_canopy_tween.kill()
		_canopy_tween = null
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless" or not is_instance_valid(host) or not host.is_inside_tree():
		_set_canopy_expand(target)
		return
	_canopy_tween = TweenSlots.restart_tween(self, &"canopy_tween")
	_canopy_tween.tween_method(_set_canopy_expand, canopy_expand, target, 0.13 if expanded else 0.16).set_trans(Tween.TRANS_SINE)


func _show_ribbon(ribbon: SkyHoverRibbon) -> void:
	if not is_instance_valid(ribbon):
		return
	cancel_close_check()
	arrange()
	var already_visible := ribbon.visible
	ribbon.visible = true
	_animate_canopy(true)
	if already_visible:
		return
	_ribbon_tween = ribbon.reveal(_ribbon_tween)


func arrange() -> void:
	if not is_instance_valid(host):
		return
	var w := host.size.x
	if is_instance_valid(materials_ribbon):
		var res_rect: Rect2 = _resource_rect_fn.call() if _resource_rect_fn.is_valid() else Rect2()
		var anchor_r := res_rect.end.x if res_rect.has_area() else (w - 68.0)
		materials_ribbon.arrange_in(w, anchor_r)
	if is_instance_valid(system_ribbon):
		var util_rect: Rect2 = _utility_rect_fn.call() if _utility_rect_fn.is_valid() else Rect2()
		var anchor_r := util_rect.end.x if util_rect.has_area() else (w - _utility_margin_r)
		system_ribbon.arrange_in(w, anchor_r)
	if is_instance_valid(companion_ribbon) and is_instance_valid(_companion_badge) and _companion_badge.visible:
		var rw := companion_ribbon.get_combined_minimum_size().x
		var anchor_r := clampf(_companion_badge.position.x + rw, rw + 8.0, w - 8.0)
		companion_ribbon.arrange_in(w, anchor_r)
	if is_instance_valid(expedition_ribbon) and not _team_rows.is_empty():
		# Align the status text with the button caption even when its pie sits to the right.
		var right_pie: Control = _team_rows.back().pie
		var pie_space := right_pie.custom_minimum_size.x + UI.Typography.inline_gap(Ribbon.FONT_SIZE) if right_pie.visible else 0.0
		expedition_ribbon.arrange_in(w, float(_expedition_right_fn.call()) + 2.0 + Ribbon.ACTION_PADDING + pie_space)


func active_ribbon_rect() -> Rect2:
	for ribbon in [materials_ribbon, system_ribbon, expedition_ribbon, companion_ribbon]:
		if is_instance_valid(ribbon) and ribbon.visible and ribbon.size.x > 0.0 and ribbon.size.y > 0.0:
			return Rect2(ribbon.position, ribbon.size)
	return Rect2()


func update_material_row(key: String, compact_text: String, amount: int) -> void:
	if not materials_rows.has(key):
		return
	var row: Dictionary = materials_rows[key]
	var amt_l: Label = row.amount
	var ico: TextureRect = row.icon
	if amt_l.text != compact_text:
		UI.set_copy(amt_l, compact_text)
	row.button.accessibility_name = "%s，%s" % [Glossary.resource_name(key), compact_text]
	var ink_alpha := 1.0 if amount > 0 else 0.78
	var icon_alpha := 1.0 if amount > 0 else 0.74
	var ink_c := Color(UI.SKY_INK.r, UI.SKY_INK.g, UI.SKY_INK.b, ink_alpha)
	if not amt_l.has_theme_color_override(&"font_color") or amt_l.get_theme_color(&"font_color") != ink_c:
		UI.set_ink(amt_l, ink_c)
	ico.modulate = Color(1.0, 1.0, 1.0, icon_alpha)


func open_materials() -> void:
	if not is_instance_valid(materials_ribbon):
		return
	_open_exclusive(materials_ribbon)


func toggle_materials() -> void:
	if not is_instance_valid(materials_ribbon):
		return
	if materials_ribbon.visible:
		close_all()
		return
	open_materials()


func set_master_muted(muted: bool) -> void:
	_master_muted = muted
	if is_instance_valid(system_mute_btn):
		UI.set_copy(system_mute_btn, GameText.camp_ui("camp_topbar_ribbons.system_unmute") if muted else GameText.camp_ui("camp_topbar_ribbons.system_mute"))
		UI.set_ink(system_mute_btn, Color("ffae96") if muted else UI.SKY_INK)
		if is_instance_valid(system_ribbon) and system_ribbon.visible:
			arrange()


func set_ambient_only(active: bool) -> void:
	_ambient_only = active
	if is_instance_valid(system_ambient_btn):
		system_ambient_btn.self_modulate = Color("9cd9a8") if active else Color.WHITE


func set_zen_mode(active: bool) -> void:
	_zen_mode = active
	if is_instance_valid(system_zen_btn):
		UI.set_copy(system_zen_btn, GameText.camp_ui("camp_topbar_ribbons.system_zen_off") if active else GameText.camp_ui("camp_topbar_ribbons.system_zen_on"))
		system_zen_btn.self_modulate = Color("ffe7b5") if active else Color.WHITE
		if is_instance_valid(system_ribbon) and system_ribbon.visible:
			arrange()


func open_system() -> void:
	if not is_instance_valid(system_ribbon) or not is_instance_valid(system_menu_btn):
		return
	var cur_page: String = String(_active_page_fn.call()) if _active_page_fn.is_valid() else ""
	if is_instance_valid(system_mute_btn):
		UI.set_ink(system_mute_btn, Color("ffae96") if _master_muted else UI.SKY_INK)
	if is_instance_valid(system_ambient_btn):
		system_ambient_btn.self_modulate = Color("9cd9a8") if _ambient_only else Color.WHITE
	if is_instance_valid(system_zen_btn):
		system_zen_btn.self_modulate = Color("ffe7b5") if _zen_mode else Color.WHITE
	if is_instance_valid(system_settings_btn):
		UI.set_ink(system_settings_btn, Color("ffe7b5") if cur_page == "settings" else UI.SKY_INK)
	_open_exclusive(system_ribbon)


func toggle_system() -> void:
	if not is_instance_valid(system_ribbon) or not is_instance_valid(system_menu_btn):
		return
	if system_ribbon.visible:
		close_all()
		return
	open_system()


func _open_exclusive(active: SkyHoverRibbon) -> void:
	for ribbon in [materials_ribbon, system_ribbon, expedition_ribbon, companion_ribbon]:
		if is_instance_valid(ribbon) and ribbon != active:
			ribbon.hide()
	if is_instance_valid(_companion_badge) and _companion_badge.get("suppress_whisper") != null:
		_companion_badge.suppress_whisper = true
		_companion_badge.queue_redraw()
	_show_ribbon(active)
	utility_visibility_changed.emit(active == system_ribbon)
	chrome_dirty.emit()


func close_all() -> bool:
	cancel_close_check()
	var changed := is_any_open()
	if changed:
		for ribbon in [materials_ribbon, system_ribbon, expedition_ribbon, companion_ribbon]:
			if is_instance_valid(ribbon):
				ribbon.hide()
	if is_instance_valid(_companion_badge) and _companion_badge.get("suppress_whisper") != null:
		_companion_badge.suppress_whisper = false
		_companion_badge.queue_redraw()
	if changed or canopy_expand > 0.001:
		_animate_canopy(false)
		utility_visibility_changed.emit(false)
		chrome_dirty.emit()
	return changed


func dismiss_on_outside_click(event: InputEvent) -> void:
	if not is_any_open():
		return
	if event is InputEventMouseButton and event.pressed and is_instance_valid(host):
		var det := host.get_global_transform_with_canvas().determinant()
		if not is_zero_approx(det):
			var p := host.get_local_mouse_position()
			var in_mat := is_materials_open() and (Rect2(materials_ribbon.position, materials_ribbon.size).has_point(p) or (_is_res_point_fn.is_valid() and bool(_is_res_point_fn.call(p))))
			var sys_rect := Rect2(system_menu_btn.position, system_menu_btn.size) if is_instance_valid(system_menu_btn) else Rect2()
			var in_sys := is_system_open() and system_ribbon.contains_direct_hit(p, sys_rect)
			var in_exp := expedition_ribbon.contains_direct_hit(p, _expedition_trigger_rect())
			var cb_rect := Rect2(_companion_badge.position, _companion_badge.size) if is_instance_valid(_companion_badge) else Rect2()
			var in_comp := is_companion_open() and companion_ribbon.contains_direct_hit(p, cb_rect)
			if not in_mat and not in_sys and not in_exp and not in_comp:
				close_all()
