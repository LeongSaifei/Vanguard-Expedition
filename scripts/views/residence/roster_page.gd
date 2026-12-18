extends "res://scripts/views/shared/characters/character_browser.gd"
## Interactive roster specialization. Shared components own presentation;
## GameView/GameController own recruitment, growth, equipment and party commands.

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const COST_SHORTAGE_COLOR := Color("ff8a77")

var compact_search_row: HBoxContainer
var upper_display: VBoxContainer
var info_rail: VBoxContainer
@onready var level_badge := preload("res://scripts/views/shared/widgets/level_badge.gd").new()
var level_pill: PanelContainer
var sizing_info := false
var stat_rows: Array[HBoxContainer] = []
var stat_delta_labels := {}
var journal_cap_label: Label
var journal_tabs: TabBar
var growth_scroll: ScrollContainer
var equipment_scroll: ScrollContainer
var training_footer: VBoxContainer
var equipment_footer: VBoxContainer
var growth_readout: Label
var equipment_readout: Label
var weapon_forge: Control
var equip_tile_rows := {}
var training_cost: ResourceText
var equipment_cost: ResourceText
var camp_expand_link: Button
var camp_cap_bar: HBoxContainer
var camp_cap_note: Label
var _camp_at_maximum := false
var feedback_label: Label
var feedback_timer: Timer
var feedback_tween: Tween
var compact_stack: VBoxContainer
var identity_header: HBoxContainer
var growth_stats: GridContainer
var equipment_stats: GridContainer
const OverlayScroll = preload("res://scripts/views/shared/widgets/overlay_scroll_container.gd")
const WeaponForgeArt = preload("res://scripts/views/forge/weapon_forge_art.gd")
const ResourceText=preload("res://scripts/views/shared/widgets/resource_text.gd")
var balance: ResourceText
var growth_data: Dictionary={}
var gold_stock:=0
const CopyFormat=preload("res://scripts/contracts/copy_format.gd")
const Contract=preload("res://scripts/contracts/residence_contract.gd")
signal camp_expand_requested
signal forge_workshop_requested(member_id: String)
signal drawer_closed
signal tab_audio_requested(kind: String)
signal drawer_toggled(open: bool)
signal drawer_progress_changed(avail_width: float)

var hall_stage: Control
var hall_top_bar: HBoxContainer
var hall_spacer: Control
var drawer_slot: Control
var drawer_panel: PanelContainer
var drawer_column: VBoxContainer
var drawer_close_btn: Button
var tab_ledger_group: VBoxContainer
var ledger_sheet: PanelContainer
var ledger_stack: VBoxContainer
var action_ledge: PanelContainer
var drawer_open := false
var _drawer_t := 0.0
var _drawer_tween: Tween
var _has_results := true
var _hold_btn: Button = null
var _hold_wait := 0.0
var _hold_interval := 0.15
var _hold_elapsed := 0.0
var _hovered_action_tab := -1
var _suppress_tab_audio := false
var _page_flip_tween: Tween
var _blocked_tween: Tween

func _ready() -> void:
	super._ready()
	_build_display()
	_style_journal()
	journal_view.resized.connect(_fit_dossier)
	journal_view.content.minimum_size_changed.connect(func(): call_deferred("_sync_adaptive_drawer_box"))
	_build_growth_tabs()
	character_presented.connect(_reset_dossier_scroll)
	filter = index_view.filters.get_node("Filter")
	compact_search_row = HBoxContainer.new()
	compact_search_row.name = "SearchRow"
	compact_search_row.add_theme_constant_override("separation",6)
	index_view.get_node("Content").add_child(compact_search_row)
	index_view.get_node("Content").move_child(compact_search_row,2)
	search.reparent(compact_search_row)
	filter.reparent(compact_search_row)
	search.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	filter.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.custom_minimum_size.x = 160
	search.placeholder_text = GameText.residence_ui("roster_page.ready.search_placeholder_text")
	index_view.get_node("Content/Filters").hide()
	var reset: Button = $EmptySelection/Message/Reset
	UI.set_copy(reset, GameText.residence_ui("roster_page.ready.reset_text"))
	UI.set_copy($EmptySelection/Message/Title, GameText.residence_ui("roster_page.ready.title_text"))
	UI.set_copy($EmptySelection/Message/Hint, "")
	$EmptySelection/Message/Hint.visible = false
	compact_stack = VBoxContainer.new()
	compact_stack.name = "CompactMembers"
	compact_stack.add_theme_constant_override("separation",6)
	add_child(compact_stack)
	compact_stack.hide()
	_build_feedback()
	_build_residence_drawer()
	set_process(false)


func _process(delta: float) -> void:
	var win := get_window()
	if _hold_btn == null or not is_instance_valid(_hold_btn) or not _hold_btn.is_visible_in_tree() or (win != null and not win.visible) or _hold_btn.disabled or not _hold_btn.button_pressed or not drawer_open or not bool(growth_data.get("owned", false)):
		_stop_hold_repeat()
		return
	_hold_elapsed += delta
	_hold_wait -= delta
	_hold_btn.queue_redraw()
	if _hold_wait <= 0.0:
		_trigger_button_visual_click(_hold_btn)
		_hold_btn.pressed.emit()
		if _hold_btn == null or not is_instance_valid(_hold_btn) or _hold_btn.disabled:
			_stop_hold_repeat()
			return
		_hold_interval = maxf(float(Contract.MOTION.hold_min_interval_sec), _hold_interval * float(Contract.MOTION.hold_decel_factor))
		_hold_wait = _hold_interval


func _trigger_button_visual_click(btn: Button) -> void:
	if btn == null or not is_instance_valid(btn) or not motion_enabled:
		return
	if btn.has_meta("ui_motion_effect"):
		var eff = btn.get_meta("ui_motion_effect")
		if is_instance_valid(eff) and eff.has_method("click"):
			eff.click()


func pulse_action_button(tab_index: int) -> void:
	var active_footer: VBoxContainer = training_footer if tab_index == 0 else equipment_footer
	if active_footer == null or active_footer.get_child_count() == 0:
		return
	var btn: Button = active_footer.get_child(0).get_node_or_null("Action")
	_trigger_button_visual_click(btn)


func nudge_blocked_action(tab_index: int) -> void:
	var active_footer: VBoxContainer = training_footer if tab_index == 0 else equipment_footer
	if active_footer == null or active_footer.get_child_count() == 0:
		return
	var group := active_footer.get_child(0) as Control
	var target: Control = group.get_node_or_null("Reason")
	if target == null or not target.visible:
		target = camp_cap_bar if (tab_index == 0 and camp_cap_bar != null and camp_cap_bar.visible) else group.get_node_or_null("Preview")
	if target == null or not target.visible or not motion_enabled or not is_inside_tree():
		return
	if _blocked_tween != null:
		_blocked_tween.kill()
	target.modulate = Color("ffd494")
	_blocked_tween = TweenSlots.restart_tween(self, &"blocked_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_blocked_tween.tween_property(target, "modulate", Color.WHITE, 0.22)


func _bind_hold_repeat(btn: Button, tab_index: int) -> void:
	if btn == null:
		return
	btn.set_meta("ui_custom_audio", true)
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	btn.gui_input.connect(func(ev: InputEvent):
		if btn.disabled and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			tab_audio_requested.emit("locked_thud")
			nudge_blocked_action(tab_index))
	btn.button_down.connect(func():
		if btn.disabled or not drawer_open or not bool(growth_data.get("owned", false)):
			return
		_hold_btn = btn
		_hold_wait = float(Contract.MOTION.hold_initial_wait_sec)
		_hold_interval = float(Contract.MOTION.hold_start_interval_sec)
		_hold_elapsed = 0.0
		set_process(true)
		btn.queue_redraw())
	btn.button_up.connect(_stop_hold_repeat)
	btn.mouse_entered.connect(func(): _set_action_hover_preview(tab_index, true))
	btn.mouse_exited.connect(func():
		_stop_hold_repeat()
		_set_action_hover_preview(tab_index, false))
	btn.focus_entered.connect(func(): _set_action_hover_preview(tab_index, true))
	btn.focus_exited.connect(func(): _set_action_hover_preview(tab_index, false))
	btn.draw.connect(func():
		if _hold_btn == btn and not btn.disabled and btn.size.x > 20.0:
			var wait_base := float(Contract.MOTION.hold_initial_wait_sec)
			var denom := maxf(float(Contract.MOTION.hold_min_interval_sec), _hold_interval if _hold_elapsed > wait_base else wait_base)
			var frac := clampf(1.0 - (_hold_wait / denom), 0.0, 1.0)
			var w := roundf((btn.size.x - 16.0) * frac)
			if w > 2.0:
				btn.draw_rect(Rect2(8.0, btn.size.y - 3.0, w, 2.0), Color("f7dc8d", 0.78)))


func _stop_hold_repeat() -> void:
	var prev := _hold_btn
	_hold_btn = null
	_hold_wait = 0.0
	_hold_elapsed = 0.0
	set_process(false)
	if prev != null and is_instance_valid(prev):
		prev.queue_redraw()


func _set_action_hover_preview(tab_index: int, active: bool) -> void:
	if active:
		var btn: Button = (training_footer.get_child(0).get_node_or_null("Action") if tab_index == 0 else equipment_footer.get_child(0).get_node_or_null("Action")) if (training_footer != null and equipment_footer != null) else null
		if btn == null or btn.disabled or not drawer_open:
			active = false
	_hovered_action_tab = tab_index if active else (-1 if _hovered_action_tab == tab_index else _hovered_action_tab)
	_apply_hover_preview_tints()


func _apply_hover_preview_tints() -> void:
	if feedback_tween != null and feedback_tween.is_running():
		return
	if _hovered_action_tab == 0 or _hovered_action_tab == 1:
		var active_footer: VBoxContainer = training_footer if _hovered_action_tab == 0 else equipment_footer
		var active_btn: Button = active_footer.get_child(0).get_node_or_null("Action") if (active_footer != null and active_footer.get_child_count() > 0) else null
		if not drawer_open or active_btn == null or active_btn.disabled or (journal_tabs != null and journal_tabs.current_tab != _hovered_action_tab):
			_hovered_action_tab = -1
	var stat_keys := ["hp", "atk", "def", "interval"]
	for i in range(mini(stat_rows.size(), 4)):
		var slot := stat_rows[i].get_parent() as Control
		if slot == null:
			continue
		var sk: String = stat_keys[i]
		var dl: Label = stat_delta_labels.get(sk)
		var lit := _hovered_action_tab == 0 and dl != null and dl.visible
		slot.self_modulate = Color("fff3d4") if lit else Color.WHITE
	for sk in equip_tile_rows:
		var bundle: Dictionary = equip_tile_rows[sk]
		var tile: Control = bundle.tile
		var dl: Label = bundle.delta
		var lit := _hovered_action_tab == 1 and dl != null and dl.visible
		tile.self_modulate = Color("eef7df") if lit else Color.WHITE


func _build_residence_drawer() -> void:
	# Left transparent spacer lets clicks, hovers & scroll reach ResidenceHallStage directly!
	hall_spacer = Control.new()
	hall_spacer.name = "HallViewportSpacer"
	hall_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hall_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hall_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hall_spacer)
	move_child(hall_spacer, 0)

	# Wrap Details (portrait_view + journal_view) into a borderless warm washi slide-out right drawer!
	details.size_flags_horizontal = Control.SIZE_SHRINK_END
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.mouse_filter = Control.MOUSE_FILTER_STOP

	drawer_slot = Control.new()
	drawer_slot.name = "DrawerSlideSlot"
	drawer_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_child(drawer_slot)

	drawer_panel = PanelContainer.new()
	drawer_panel.name = "ResidenceDrawer"
	drawer_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	drawer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drawer_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	drawer_panel.add_theme_stylebox_override("panel", _wood_drawer_style())
	drawer_slot.add_child(drawer_panel)
	drawer_panel.minimum_size_changed.connect(func(): call_deferred("_sync_adaptive_drawer_box"))
	drawer_slot.resized.connect(_sync_adaptive_drawer_box)
	drawer_panel.visibility_changed.connect(_sync_adaptive_drawer_box)

	drawer_column = VBoxContainer.new()
	drawer_column.name = "DrawerColumn"
	drawer_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	drawer_column.add_theme_constant_override("separation", 6)
	drawer_panel.add_child(drawer_column)

	portrait_view.reparent(drawer_column, false)
	journal_view.reparent(drawer_column, false)
	portrait_view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	portrait_view.add_theme_stylebox_override("panel", _wood_flush_style(4.0, 2.0, 2.0))
	journal_view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	journal_view.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	# Collapse redundant mid-screen stage box inside the right drawer (hero is already standing live in the hall!)
	portrait_view.stage.visible = false
	upper_display.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	drawer_close_btn = Button.new()
	drawer_close_btn.name = "CloseDrawer"
	drawer_close_btn.theme_type_variation = "CaptionLabel"
	drawer_close_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	drawer_close_btn.custom_minimum_size = Vector2(26, 26)
	drawer_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drawer_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	drawer_close_btn.focus_mode = Control.FOCUS_NONE
	drawer_close_btn.set_meta("ui_custom_audio", true)
	UI.set_copy(drawer_close_btn, "×")
	drawer_close_btn.add_theme_font_size_override("font_size", 15)
	drawer_close_btn.add_theme_stylebox_override("normal", UI.padded_ornament("473222d0", "7a583d", 4.0, 2.0, "plaque", false))
	drawer_close_btn.add_theme_stylebox_override("hover", UI.padded_ornament("62452ff5", "a67c52", 4.0, 2.0, "plaque", false))
	drawer_close_btn.add_theme_stylebox_override("pressed", UI.padded_ornament("2f2015fa", "5e4530", 4.0, 2.0, "panel", true, "disabled"))
	drawer_close_btn.add_theme_stylebox_override("focus", UI.padded_ornament("62452ff5", "a67c52", 4.0, 2.0, "plaque", false))
	drawer_close_btn.add_theme_color_override("font_color", Color("e8d4b0"))
	drawer_close_btn.add_theme_color_override("font_hover_color", Color("fae098"))
	drawer_close_btn.add_theme_color_override("font_pressed_color", Color("f4d482"))
	drawer_close_btn.pressed.connect(func():
		set_drawer_open(false, true)
		drawer_closed.emit())
	identity_header.add_child(drawer_close_btn)

	# Panoramic default: start with drawer closed so full Residence Hall interior shines immediately!
	drawer_open = false
	_drawer_t = 0.0
	details.visible = false


func bind_hall_stage(stage_node: Control, top_bar_node: HBoxContainer) -> void:
	hall_stage = stage_node
	hall_top_bar = top_bar_node
	_sync_drawer_layout(false)


func is_drawer_open() -> bool:
	return drawer_open


func set_drawer_open(open: bool, animate := true) -> void:
	var target := open and _has_results
	if not target:
		_stop_hold_repeat()
		_hovered_action_tab = -1
		_apply_hover_preview_tints()
	var target_t := 1.0 if target else 0.0
	if drawer_open == target and details.visible == target and is_equal_approx(_drawer_t, target_t) and (_drawer_tween == null or not _drawer_tween.is_running()):
		_sync_drawer_layout(false)
		return
	drawer_open = target
	drawer_toggled.emit(drawer_open)
	if _drawer_tween != null:
		_drawer_tween.kill()
		_drawer_tween = null
	var dw := _drawer_target_width()
	if drawer_panel != null:
		drawer_panel.custom_minimum_size.x = dw
		details.custom_minimum_size.x = dw
	if drawer_slot != null:
		drawer_slot.custom_minimum_size.x = dw
	if animate and motion_enabled and is_inside_tree():
		details.visible = _has_results
		if hall_stage != null and hall_stage.has_method("begin_drawer_transition"):
			hall_stage.begin_drawer_transition(drawer_open, dw)
		_drawer_tween = TweenSlots.restart_tween(self, &"drawer_tween").set_trans(Tween.TRANS_QUINT if drawer_open else Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		var dur := float(Contract.MOTION.drawer_open_sec) if drawer_open else float(Contract.MOTION.drawer_close_sec)
		_drawer_tween.tween_method(_set_drawer_progress, _drawer_t, target_t, dur)
		_drawer_tween.finished.connect(func():
			_drawer_tween = null
			_set_drawer_progress(1.0 if drawer_open else 0.0)
			details.visible = drawer_open and _has_results)
	else:
		_set_drawer_progress(target_t)
		details.visible = drawer_open and _has_results


func _set_drawer_progress(t: float) -> void:
	_drawer_t = clampf(t, 0.0, 1.0)
	var dw := _drawer_target_width()
	if drawer_panel != null:
		var slide_x := roundf((1.0 - _drawer_t) * 28.0)
		drawer_panel.position.x = slide_x
		drawer_panel.modulate.a = clampf(_drawer_t * 1.18, 0.0, 1.0)
	if hall_top_bar != null:
		hall_top_bar.offset_right = -lerpf(12.0, dw + 10.0, _drawer_t)
		drawer_progress_changed.emit(size.x - 12.0 + hall_top_bar.offset_right)
	if hall_stage != null and hall_stage.has_method("set_drawer_transition"):
		hall_stage.set_drawer_transition(_drawer_t, dw, drawer_open)


func _drawer_target_width() -> float:
	return Contract.DRAWER_WIDTH_PX


func _sync_adaptive_drawer_box() -> void:
	if equipment_scroll == null or not details.is_visible_in_tree():
		return
	var slot_h := drawer_slot.size.y if drawer_slot.size.y > 120.0 else size.y
	var showing_archive := journal_view.scroll.visible
	var active_scroll: ScrollContainer = journal_view.scroll if showing_archive else equipment_scroll
	var content: Control = journal_view.content if showing_archive else equipment_scroll.get_child(0)
	# The rendered content may still have its old size while Godot sorts containers.
	var scroll_padding := active_scroll.get_theme_stylebox("panel").get_minimum_size().y
	var content_h := content.get_combined_minimum_size().y + scroll_padding
	var frame_h := drawer_panel.get_combined_minimum_size().y - active_scroll.get_combined_minimum_size().y
	var available_scroll_h := maxf(0.0, slot_h - frame_h - 32.0)
	active_scroll.custom_minimum_size.y = minf(content_h, available_scroll_h)
	drawer_panel.size = Vector2(_drawer_target_width(), ceilf(drawer_panel.get_combined_minimum_size().y))
	drawer_panel.position.y = roundf(maxf(16.0, (slot_h - drawer_panel.size.y) * 0.5))


func _sync_drawer_layout(_animate := false) -> void:
	var dw := _drawer_target_width()
	if drawer_panel != null:
		drawer_panel.custom_minimum_size.x = dw
		details.custom_minimum_size.x = dw
	if drawer_slot != null:
		drawer_slot.custom_minimum_size.x = dw
	_sync_adaptive_drawer_box()
	if _drawer_tween == null or not _drawer_tween.is_running():
		_set_drawer_progress(1.0 if drawer_open else 0.0)

func adapt_layout() -> void:
	super.adapt_layout()
	if is_node_ready():
		if compact_stack != null:
			compact_stack.hide()
		portrait_view.show()
		portrait_view.stage.visible = false
		_sync_drawer_layout(false)
		index_view.compact_list = false
		index_view.adapt(false)
		index_view._resize_cards()
		portrait_view.get_node("Content/ActionRow").hide()
		portrait_view.navigation.hide()
		portrait_view.animation_info.hide()
		portrait_view.subtitle.visible = true
		portrait_view.badge.visible = not bool(growth_data.get("owned", false)) and portrait_view.badge.text == GameText.residence_ui("roster_page_presenter.card_status_3")
		portrait_view.title.theme_type_variation = "SectionLabel"
		portrait_view.add_theme_stylebox_override("panel", _wood_flush_style(4.0, 2.0, 2.0))
		if drawer_panel != null:
			drawer_panel.add_theme_stylebox_override("panel", _wood_drawer_style())
		if drawer_column != null:
			drawer_column.add_theme_constant_override("separation", 6)
		if ledger_sheet != null:
			ledger_sheet.add_theme_stylebox_override("panel", _washi_inlay_style())
		if action_ledge != null:
			action_ledge.add_theme_stylebox_override("panel", _wood_flush_style(4.0, 4.0, 2.0))
		for footer in [training_footer, equipment_footer]:
			if footer != null and footer.get_child_count() > 0:
				var btn: Button = footer.get_child(0).get_node_or_null("Action")
				if btn != null:
					btn.custom_minimum_size = Vector2(0, 38)
					btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					btn.icon = null
		info_rail.custom_minimum_size.x = 0
		_sync_identity()
		for row in stat_rows:row.get_node("Caption").show()
		journal_view.content.get_node("Seal").visible = false
		_fit_dossier()
		portrait_view.preview.max_display_size = Vector2(300, 300)
		portrait_view.preview.arrange()
		journal_view.get_node("Body").add_theme_constant_override("separation", 8)
		if journal_tabs != null:
			for state in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
				var tab_style: StyleBox = journal_tabs.get_theme_stylebox(state)
				if tab_style != null:
					tab_style.content_margin_top = 7
					tab_style.content_margin_bottom = 7
					tab_style.content_margin_left = 20
					tab_style.content_margin_right = 20
			_show_growth_tab(journal_tabs.current_tab)

func set_has_results(value: bool) -> void:
	_has_results = value
	if not value and _drawer_tween != null:
		_drawer_tween.kill()
		_drawer_tween = null
		_drawer_t = 0.0
	details.visible = value and drawer_open
	$EmptySelection.visible = not value
	if is_instance_valid(hall_spacer):
		hall_spacer.visible = value

func _style_journal() -> void:
	var content := journal_view.content
	content.add_theme_constant_override("separation", 8)
	var attributes := GridContainer.new()
	attributes.name = "Attributes"
	attributes.columns = 2
	attributes.add_theme_constant_override("h_separation", 8)
	attributes.add_theme_constant_override("v_separation", 7)
	content.add_child(attributes)
	content.move_child(attributes, 2)
	for name in ["HpRow", "AtkRow", "DefRow", "IntervalRow"]:
		var row: HBoxContainer = content.get_node(name)
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", _bamboo_slot_style())
		attributes.add_child(panel)
		row.reparent(panel)
		stat_rows.append(row)
		UI.set_copy(row.get_node("Caption"), GameText.residence_ui("roster_page.style_journal.text") if name == "IntervalRow" else row.get_node("Caption").text)
		row.custom_minimum_size.y = 28
		row.add_theme_constant_override("separation", 5)
		row.get_node("Caption").theme_type_variation = "CaptionLabel"
		row.get_node("Caption").add_theme_color_override("font_color", Color("665644"))
		row.get_node("Value").theme_type_variation = "SectionLabel"
		row.get_node("Value").add_theme_color_override("font_color", Color("2c2117"))
		var delta_lbl := Label.new()
		delta_lbl.name = "Delta"
		delta_lbl.theme_type_variation = "CaptionLabel"
		delta_lbl.add_theme_color_override("font_color", UI.GREEN)
		delta_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		delta_lbl.visible = false
		row.add_child(delta_lbl)
		var attr_key: String = str({"HpRow": "hp", "AtkRow": "atk", "DefRow": "def", "IntervalRow": "interval"}.get(name, ""))
		if not attr_key.is_empty():
			stat_delta_labels[attr_key] = delta_lbl
	journal_cap_label = Label.new()
	journal_cap_label.name = "JournalCapHint"
	UI.Typography.apply(journal_cap_label, &"heading")
	journal_cap_label.add_theme_color_override("font_color", Color("a89477"))
	journal_cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	journal_cap_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	journal_cap_label.mouse_filter = Control.MOUSE_FILTER_PASS
	if level_pill != null and level_pill.get_child_count() > 0:
		level_pill.get_child(0).add_child(journal_cap_label)
	elif identity_header != null:
		identity_header.add_child(journal_cap_label)
	else:
		content.add_child(journal_cap_label)
		content.move_child(journal_cap_label, attributes.get_index() + 1)
	for name in ["Training/Preview", "Training/Reason", "Equipment/Preview", "Equipment/Reason"]:
		var text = content.get_node(name)
		text.theme_type_variation = "CaptionLabel"
		text.add_theme_constant_override("line_spacing", 4)
	for name in ["Seal", "Training/Title", "Equipment/Title"]:
		content.get_node(name).theme_type_variation = "SectionLabel"
	for heading_name in ["Seal"]:
		var heading_lbl: Label = content.get_node(heading_name)
		heading_lbl.add_theme_color_override("font_color", UI.SEAL)
		heading_lbl.draw.connect(_draw_section_stamp_rule.bind(heading_lbl))
	if content.has_node("Rule1"):
		content.get_node("Rule1").add_theme_stylebox_override("separator", StyleBoxEmpty.new())
		content.get_node("Rule1").custom_minimum_size.y = 2
	if content.has_node("MoveName"):
		var move_lbl := content.get_node("MoveName") as Label
		var move_idx := move_lbl.get_index()
		var skill_card := PanelContainer.new()
		skill_card.name = "SkillStrip"
		skill_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skill_card.add_theme_stylebox_override("panel", _bamboo_slot_style())
		var skill_row := HBoxContainer.new()
		skill_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var skill_cap := Label.new()
		skill_cap.name = "SkillCaption"
		skill_cap.theme_type_variation = "CaptionLabel"
		skill_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_copy(skill_cap, GameText.residence_ui("roster_page.style_journal.skill_caption"))
		skill_row.add_child(skill_cap)
		skill_card.add_child(skill_row)
		content.add_child(skill_card)
		content.move_child(skill_card, move_idx)
		move_lbl.reparent(skill_row, false)
		move_lbl.theme_type_variation = "BodyLabel"
		move_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		skill_card.visible = move_lbl.visible
		move_lbl.visibility_changed.connect(func():
			if is_instance_valid(skill_card):
				skill_card.visible = move_lbl.visible)
	content.child_entered_tree.connect(_on_journal_content_child_entered)
	if content.has_node("TalentBlock"):
		call_deferred("_style_talent_block", content.get_node("TalentBlock"))
	journal_view.scroll.follow_focus=true
	portrait_view.size_flags_stretch_ratio = 1.0
	journal_view.size_flags_stretch_ratio = 1.35

func _fit_dossier() -> void:
	if journal_view.content.has_node("Attributes"):
		journal_view.content.get_node("Attributes").columns=1 if journal_view.size.x<270 else 2

func _build_growth_tabs() -> void:
	var body:=journal_view.get_node("Body")
	tab_ledger_group = VBoxContainer.new()
	tab_ledger_group.name = "TabLedgerGroup"
	tab_ledger_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_ledger_group.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tab_ledger_group.add_theme_constant_override("separation", 0)
	body.add_child(tab_ledger_group)
	body.move_child(tab_ledger_group, 0)

	journal_tabs=TabBar.new();journal_tabs.name="DossierTabs"
	journal_tabs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for tab_spec in [[GameText.residence_ui("roster_page.build_growth_tabs"), "member"], [GameText.residence_ui("roster_page.build_growth_tabs_2"), "forge"]]:
		var ti := journal_tabs.tab_count
		journal_tabs.add_tab(tab_spec[0])
		journal_tabs.set_tab_icon(ti, UIIcons.texture_at(tab_spec[1], 14, &"light" if ti == 0 else &"dark_color"))
	journal_tabs.tab_alignment=TabBar.ALIGNMENT_CENTER
	journal_tabs.add_theme_constant_override("h_separation", UI.Typography.inline_gap(journal_tabs.get_theme_font_size("font_size")))
	journal_tabs.add_theme_constant_override("icon_max_width", 14)
	journal_tabs.add_theme_color_override("font_selected_color", UI.INK)
	journal_tabs.add_theme_color_override("font_hovered_color", Color("fae9c6"))
	journal_tabs.add_theme_color_override("font_unselected_color", Color("d8c5a5"))
	journal_tabs.add_theme_color_override("font_disabled_color", Color("a6947c"))
	for key in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
		var is_sel: bool = str(key) == "tab_selected"
		var is_dis: bool = str(key) == "tab_disabled"
		var bg_hex := "f3ebd7" if is_sel else ("614530" if str(key) == "tab_hovered" else ("332318c8" if is_dis else "4b3524"))
		var style = UI.padded_ornament(bg_hex, "8c6645", 20.0, 7.0, "tab", is_dis, "wood_tab")
		style.selected = is_sel
		style.accent_color = Color("a83f2e")
		journal_tabs.add_theme_stylebox_override(key, style)
	tab_ledger_group.add_child(journal_tabs)

	ledger_sheet = PanelContainer.new()
	ledger_sheet.name = "LedgerSheet"
	ledger_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger_sheet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ledger_sheet.add_theme_stylebox_override("panel", _washi_inlay_style())
	ledger_sheet.draw.connect(_draw_ledger_tab_bridge)
	journal_tabs.resized.connect(func():
		if is_instance_valid(ledger_sheet):
			ledger_sheet.queue_redraw())
	tab_ledger_group.add_child(ledger_sheet)

	ledger_stack = VBoxContainer.new()
	ledger_stack.name = "LedgerStack"
	ledger_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger_stack.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ledger_stack.add_theme_constant_override("separation", 0)
	ledger_sheet.add_child(ledger_stack)

	journal_view.scroll.reparent(ledger_stack, false)
	journal_view.scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	# Keep hidden backing growth_scroll/growth_stats structure only for clean property safety if queried externally
	growth_scroll = OverlayScroll.new(); growth_scroll.name = "GrowthDetails"; growth_scroll.hide()
	var g_col := VBoxContainer.new(); growth_scroll.add_child(g_col)
	growth_readout = Label.new(); growth_readout.hide(); g_col.add_child(growth_readout)
	growth_stats = GridContainer.new(); growth_stats.columns = 3
	for _gi in range(15):
		growth_stats.add_child(Label.new())
	growth_scroll.get_child(0).add_child(growth_stats)
	var g_ctx := Label.new(); g_ctx.name = "Context"; g_col.add_child(g_ctx)
	ledger_stack.add_child(growth_scroll)

	# Forging / Equipment Tab ("装备"): Procedural weapon anvil showcase + 2x2 bamboo forge stat tiles
	equipment_scroll = OverlayScroll.new()
	equipment_scroll.name = "EquipmentDetails"
	equipment_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	equipment_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var e_col := VBoxContainer.new()
	e_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_col.add_theme_constant_override("separation", 10)
	equipment_scroll.add_child(e_col)

	equipment_readout = Label.new()
	equipment_readout.theme_type_variation = "SectionLabel"
	equipment_readout.add_theme_color_override("font_color", Color("452d1d"))
	var equipment_heading := HBoxContainer.new()
	equipment_heading.add_theme_constant_override("separation", 6)
	equipment_heading.add_child(UI.icon_rect("armor", 18))
	equipment_heading.add_child(equipment_readout)
	e_col.add_child(equipment_heading)

	weapon_forge = WeaponForgeArt.new()
	weapon_forge.name = "WeaponForgeShowcase"
	e_col.add_child(weapon_forge)


	var eq_grid := GridContainer.new()
	eq_grid.name = "EquipmentGrid"
	eq_grid.columns = 2
	eq_grid.add_theme_constant_override("h_separation", 8)
	eq_grid.add_theme_constant_override("v_separation", 7)
	e_col.add_child(eq_grid)
	for spec in [["hp", GameText.residence_ui("roster_page.build_growth_tabs_3"), "health"], ["atk", GameText.residence_ui("roster_page.build_growth_tabs_4"), "weapon"], ["def", GameText.residence_ui("roster_page.build_growth_tabs_5"), "defense"], ["interval", GameText.residence_ui("roster_page.style_journal.text"), "speed"]]:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", _bamboo_slot_style())
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 28
		row.add_theme_constant_override("separation", 4)
		tile.add_child(row)
		row.add_child(UI.icon_rect(spec[2], 16))
		var cap := Label.new()
		UI.set_copy(cap, spec[1]); cap.theme_type_variation = &"WashiCaptionMuted"
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cap)
		var val := Label.new()
		val.theme_type_variation = &"InkSectionTitle"
		row.add_child(val)
		var d_lbl := _equipment_gain_label()
		d_lbl.visible = false
		row.add_child(d_lbl)
		eq_grid.add_child(tile)
		equip_tile_rows[spec[0]] = {"tile": tile, "val": val, "delta": d_lbl}

	equipment_stats = GridContainer.new()
	equipment_stats.columns = 3; equipment_stats.hide()
	for _ei in range(15):
		equipment_stats.add_child(Label.new())
	e_col.add_child(equipment_stats)

	var context := Label.new()
	context.name = "Context"; context.theme_type_variation = &"WashiCaptionMuted"
	context.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.mouse_filter = Control.MOUSE_FILTER_PASS
	e_col.add_child(context)
	e_col.minimum_size_changed.connect(func(): call_deferred("_sync_adaptive_drawer_box"))
	equipment_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ledger_stack.add_child(equipment_scroll)

	# Bottom flush action zone resting directly on the unified walnut drawer frame
	action_ledge = PanelContainer.new()
	action_ledge.name = "ActionLedge"
	action_ledge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_ledge.size_flags_vertical = Control.SIZE_SHRINK_END
	action_ledge.add_theme_stylebox_override("panel", _wood_flush_style(4.0, 4.0, 2.0))
	body.add_child(action_ledge)
	journal_view.actions.reparent(action_ledge, false)

	var divider:=HSeparator.new();divider.hide();journal_view.actions.add_child(divider)
	balance=ResourceText.new();balance.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	balance.set_icon_surface(&"dark_color")
	journal_view.actions.add_child(balance)
	training_footer=VBoxContainer.new();equipment_footer=VBoxContainer.new()
	journal_view.actions.add_child(training_footer);journal_view.actions.add_child(equipment_footer)
	var training:=journal_view.content.get_node("Training")
	var equipment:=journal_view.content.get_node("Equipment")
	training.reparent(training_footer);equipment.reparent(equipment_footer)
	training_cost = training.get_node("Preview")
	equipment_cost = equipment.get_node("Preview")
	for cost in [training_cost, equipment_cost]:
		cost.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		cost.autowrap_mode = TextServer.AUTOWRAP_OFF
		cost.set_icon_surface(&"dark_color")
	camp_cap_bar = HBoxContainer.new()
	camp_cap_bar.name = "CampCapBar"
	camp_cap_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camp_cap_bar.add_theme_constant_override("separation", 8)
	camp_cap_note = Label.new()
	camp_cap_note.name = "CampCapNote"
	camp_cap_note.theme_type_variation = "CaptionLabel"
	camp_cap_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camp_cap_note.add_theme_color_override("font_color", Color("d8c3a0"))
	camp_cap_bar.add_child(camp_cap_note)

	camp_expand_link = Button.new()
	camp_expand_link.name = "CampExpandLink"
	UI.set_copy(camp_expand_link, GameText.residence_ui("roster_page.build_growth_tabs.camp_expand_link_text"))
	camp_expand_link.theme_type_variation = "CaptionQuietButton"
	camp_expand_link.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	camp_expand_link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	camp_expand_link.add_theme_color_override("font_color", Color("f4d485"))
	camp_expand_link.add_theme_color_override("font_hover_color", Color("fff0be"))
	camp_expand_link.pressed.connect(func(): camp_expand_requested.emit())
	camp_cap_bar.add_child(camp_expand_link)
	training.add_child(camp_cap_bar)
	camp_cap_bar.hide()

	for idx in range(2):
		var group: Control = training if idx == 0 else equipment
		group.get_node("Rule").hide()
		var action_btn: Button = group.get_node("Action")
		action_btn.custom_minimum_size = Vector2(0, 38)
		action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		action_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		action_btn.icon = null
		_style_ledge_action_button(action_btn)
		_bind_hold_repeat(action_btn, idx)
		group.get_node("Preview").max_lines_visible=0
		var reason_rtl: RichTextLabel = group.get_node("Reason")
		reason_rtl.max_lines_visible=0
		reason_rtl.add_theme_color_override("default_color", Color("f2cb8c"))
	journal_view.actions.show()
	journal_tabs.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			var idx := journal_tabs.get_tab_idx_at_point(ev.position)
			if idx >= 0 and journal_tabs.is_tab_disabled(idx):
				tab_audio_requested.emit("locked_thud"))
	journal_tabs.tab_changed.connect(func(index: int):
		_stop_hold_repeat()
		_hovered_action_tab = -1
		_apply_hover_preview_tints()
		_show_growth_tab(index)
		if not _suppress_tab_audio and drawer_open:
			_animate_tab_reveal(index)
			tab_audio_requested.emit(Contract.SOUND_PAPER))
	_suppress_tab_audio = true
	_show_growth_tab(0)
	_suppress_tab_audio = false

func _draw_ledger_tab_bridge() -> void:
	if not is_instance_valid(ledger_sheet) or not is_instance_valid(journal_tabs) or journal_tabs.tab_count == 0:
		return
	var idx := journal_tabs.current_tab
	if idx < 0 or idx >= journal_tabs.tab_count:
		return
	var tr := journal_tabs.get_tab_rect(idx)
	if tr.size.x <= 4.0:
		return
	var x0 := tr.position.x + (journal_tabs.position.x - ledger_sheet.position.x)
	var bridge_x := clampf(x0, 1.0, maxf(1.0, ledger_sheet.size.x - 2.0))
	var bridge_w := minf(tr.size.x, ledger_sheet.size.x - bridge_x - 1.0)
	if bridge_w > 2.0:
		ledger_sheet.draw_rect(Rect2(bridge_x, 0.0, bridge_w, 6.0), Color("f3ebd7").lightened(0.02))

func _draw_stat_ledger(grid: GridContainer) -> void:
	if grid.get_child_count() < 15 or grid.size.x < 20.0:
		return
	var v_sep := float(grid.get_theme_constant("v_separation"))
	var pad_x := 6.0
	var pad_top := 4.0
	var pad_bot := 4.0
	var header_cell: Control = grid.get_child(0)
	var hdr_rect := Rect2(-pad_x, header_cell.position.y - pad_top, grid.size.x + pad_x * 2.0, header_cell.size.y + pad_top + pad_bot)
	grid.draw_rect(hdr_rect, Color("523a27"))
	grid.draw_rect(Rect2(hdr_rect.position, Vector2(hdr_rect.size.x, 1.0)), Color(0.95, 0.84, 0.65, 0.25))
	grid.draw_rect(Rect2(hdr_rect.position.x, hdr_rect.end.y - 1.5, hdr_rect.size.x, 1.5), Color(0.10, 0.06, 0.03, 0.42))
	for row in [2, 4]:
		var cell: Control = grid.get_child(row * 3)
		grid.draw_rect(Rect2(-pad_x, cell.position.y - 4.0, grid.size.x + pad_x * 2.0, cell.size.y + 8.0), Color(0.55, 0.43, 0.28, 0.10))
	for row in [1, 2, 3]:
		var cell: Control = grid.get_child(row * 3)
		var rule_y := roundf(cell.position.y + cell.size.y + v_sep * 0.5)
		grid.draw_rect(Rect2(-pad_x + 2.0, rule_y, grid.size.x + (pad_x - 2.0) * 2.0, 1.0), Color(0.56, 0.45, 0.31, 0.16))

func _style_ledge_action_button(button: Button) -> void:
	UI.style_ledge_seal_button(button, 18.0, 6.0)
	button.add_theme_color_override("font_disabled_color", Color("b29f87"))

func _wood_drawer_style() -> StyleBox:
	return UI.padded_ornament("3b291cf7", "8c6645", 12.0, 10.0, "panel", false, "wood_drawer")

func _wood_flush_style(pad_x := 4.0, pad_top := 2.0, pad_bottom := 2.0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_top
	sb.content_margin_bottom = pad_bottom
	return sb

func _wood_plaque_style(is_header: bool) -> StyleBox:
	return UI.padded_ornament("4a3322" if is_header else "442f1f", "8c6645", 12.0, 8.0, "panel", false, "wood_plaque")

func _washi_inlay_style() -> StyleBox:
	return UI.padded_ornament("f3ebd7", "9c734b", 12.0, 10.0, "panel", false, "washi_inlay")

static func _equipment_gain_label() -> Label:
	var label := Label.new()
	label.theme_type_variation = "CaptionLabel"
	label.add_theme_color_override("font_color", UI.GREEN)
	label.add_theme_font_size_override("font_size", 11)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _bamboo_slot_style() -> StyleBox:
	return UI.make_box(Color("ece2cd"), Color.TRANSPARENT, 3, 0, 8, 4)

func _ledger_table_style() -> StyleBox:
	return UI.padded_ornament("eae0c8", "9c734b", 8.0, 8.0, "panel", false, "estate_cubby")

func _draw_section_stamp_rule(lbl: Label) -> void:
	if not is_instance_valid(lbl) or lbl.size.x < 40.0 or lbl.text.is_empty():
		return
	var font := lbl.get_theme_font("font")
	var fs := lbl.get_theme_font_size("font_size")
	if font == null:
		return
	var tw := UI.Typography.text_width(font, lbl.text, fs)
	var rx := tw + 8.0
	if rx >= lbl.size.x - 10.0:
		return
	var cy := roundf(lbl.size.y * 0.5)
	lbl.draw_rect(Rect2(rx, cy, maxf(0.0, lbl.size.x - rx), 1.0), Color(0.62, 0.50, 0.35, 0.36))
	lbl.draw_rect(Rect2(rx, cy + 1.0, maxf(0.0, lbl.size.x - rx), 1.0), Color(1.0, 0.98, 0.92, 0.50))

func _on_journal_content_child_entered(node: Node) -> void:
	if node == null or node.name != "TalentBlock":
		return
	call_deferred("_style_talent_block", node)

func _style_talent_block(block: Node) -> void:
	if not is_instance_valid(block) or not (block is VBoxContainer):
		return
	var vb := block as VBoxContainer
	vb.add_theme_constant_override("separation", 5)
	if vb.get_child_count() >= 1 and vb.get_child(0) is HSeparator:
		var sep := vb.get_child(0) as HSeparator
		sep.add_theme_stylebox_override("separator", StyleBoxEmpty.new())
		sep.custom_minimum_size.y = 4
	if vb.get_child_count() >= 2 and vb.get_child(1) is HBoxContainer:
		var heading := vb.get_child(1) as HBoxContainer
		if not heading.draw.is_connected(_draw_talent_heading_rule):
			heading.draw.connect(_draw_talent_heading_rule.bind(heading))
			heading.sort_children.connect(heading.queue_redraw)
	if vb.get_child_count() >= 3 and vb.get_child(2) is BoxContainer and not vb.has_node("TalentLedgerCard"):
		var rows := vb.get_child(2) as BoxContainer
		rows.add_theme_constant_override("separation", 10)
		var card := PanelContainer.new()
		card.name = "TalentLedgerCard"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_sb := UI.flat_box({
			"bg_color": Color("ece2cd"),
			"corner_radius_top_left": 3, "corner_radius_top_right": 3,
			"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
			"content_margin_left": 8.0,
			"content_margin_right": 8.0,
			"content_margin_top": 5.0,
			"content_margin_bottom": 11.0,
		})
		card.add_theme_stylebox_override("panel", card_sb)
		vb.add_child(card)
		rows.reparent(card, false)
		if not rows.draw.is_connected(_draw_talent_row_rules):
			rows.draw.connect(_draw_talent_row_rules.bind(rows))
			rows.sort_children.connect(rows.queue_redraw)

func _draw_talent_heading_rule(heading: HBoxContainer) -> void:
	if not is_instance_valid(heading) or heading.get_child_count() < 2:
		return
	var left_lbl := heading.get_child(0) as Label
	if left_lbl == null:
		return
	var x0 := left_lbl.position.x + left_lbl.size.x + 8.0
	var x1 := heading.size.x
	for idx in range(1, heading.get_child_count()):
		var child := heading.get_child(idx) as Control
		if child == null or not child.visible:
			continue
		if child is Label:
			var lbl := child as Label
			if lbl.text.is_empty():
				continue
			var rfont := lbl.get_theme_font("font")
			var rfs := lbl.get_theme_font_size("font_size")
			var rw := UI.Typography.text_width(rfont, lbl.text, rfs) if rfont != null else lbl.size.x
			x1 = minf(x1, lbl.position.x + lbl.size.x - rw - 8.0)
		else:
			x1 = minf(x1, child.position.x - 8.0)
	if x1 <= x0 + 8.0:
		return
	var cy := roundf(heading.size.y * 0.5)
	heading.draw_rect(Rect2(x0, cy, x1 - x0, 1.0), Color(0.62, 0.50, 0.35, 0.36))
	heading.draw_rect(Rect2(x0, cy + 1.0, x1 - x0, 1.0), Color(1.0, 0.98, 0.92, 0.50))

func _draw_talent_row_rules(rows: BoxContainer) -> void:
	if not is_instance_valid(rows) or rows.size.x < 24.0:
		return
	if rows is HBoxContainer:
		for i in range(rows.get_child_count()):
			var child := rows.get_child(i) as Control
			if child == null:
				continue
			if i < rows.get_child_count() - 1:
				var lx := roundf(child.position.x + child.size.x + 5.0)
				rows.draw_rect(Rect2(lx, 2.0, 1.0, maxf(6.0, rows.size.y + 2.0)), Color(0.56, 0.45, 0.31, 0.18))
			# Calibrated Edo ink balance meter directly beneath each talent pair (-15%..+20%)
			var val := float(child.get_meta("talent_value", 1.0))
			var col: Color = child.get_meta("talent_color", UI.MUTED)
			var bar_w := minf(48.0, maxf(28.0, child.size.x - 16.0))
			var bx := roundf(child.position.x + (child.size.x - bar_w) * 0.5)
			var by := roundf(child.position.y + child.size.y + 4.0)
			var mid_x := roundf(bx + bar_w * 0.5)
			rows.draw_rect(Rect2(bx, by, bar_w, 2.5), Color(0.48, 0.38, 0.26, 0.16))
			rows.draw_rect(Rect2(mid_x, by - 1.0, 1.0, 4.5), Color(0.45, 0.36, 0.25, 0.32))
			var delta := clampf((val - 1.0) / 0.18, -1.0, 1.0)
			if absf(delta) < 0.04:
				rows.draw_rect(Rect2(mid_x - 1.5, by - 0.5, 4.0, 3.5), Color("8c7d6b", 0.72))
			elif delta > 0.0:
				var fw := maxf(3.0, roundf(bar_w * 0.5 * delta))
				rows.draw_rect(Rect2(mid_x, by, fw, 2.5), col)
			else:
				var fw := maxf(3.0, roundf(bar_w * 0.5 * absf(delta)))
				rows.draw_rect(Rect2(mid_x - fw + 1.0, by, fw, 2.5), col)
		return
	for i in range(rows.get_child_count() - 1):
		var child := rows.get_child(i) as Control
		if child != null:
			var ly := child.position.y + child.size.y + 2.0
			rows.draw_rect(Rect2(0.0, ly, rows.size.x, 1.0), Color(0.56, 0.45, 0.31, 0.16))

func _reset_dossier_scroll() -> void:
	_stop_hold_repeat()
	if feedback_tween != null:
		feedback_tween.kill()
		feedback_tween = null
		level_badge.modulate = Color.WHITE
		level_badge.scale = Vector2.ONE
		for row in stat_rows:
			row.modulate = Color.WHITE
			var slot := row.get_parent() as Control
			if slot != null:
				slot.self_modulate = Color.WHITE
		for bundle in equip_tile_rows.values():
			bundle.tile.modulate = Color.WHITE
			bundle.tile.self_modulate = Color.WHITE
	_hovered_action_tab = -1
	_apply_hover_preview_tints()
	for page in [journal_scroll, equipment_scroll]:
		page.scroll_vertical = 0
	if drawer_open and motion_enabled and is_instance_valid(ledger_sheet) and is_inside_tree():
		if _page_flip_tween != null:
			_page_flip_tween.kill()
		ledger_sheet.modulate.a = 0.86
		_page_flip_tween = TweenSlots.restart_tween(self, &"page_flip_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_page_flip_tween.tween_property(ledger_sheet, "modulate:a", 1.0, float(Contract.MOTION.page_flip_sec))


func _animate_tab_reveal(index: int) -> void:
	if not motion_enabled or not is_inside_tree():
		return
	var target: Control = journal_view.scroll if index == 0 else equipment_scroll
	if target == null or not is_instance_valid(target):
		return
	if _page_flip_tween != null:
		_page_flip_tween.kill()
	target.modulate.a = 0.78
	_page_flip_tween = TweenSlots.restart_tween(self, &"page_flip_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_page_flip_tween.tween_property(target, "modulate:a", 1.0, float(Contract.MOTION.tab_switch_sec))


func set_growth_tab_silent(index: int) -> void:
	if journal_tabs == null or index < 0 or index >= journal_tabs.tab_count or journal_tabs.is_tab_disabled(index):
		return
	_suppress_tab_audio = true
	journal_tabs.current_tab = index
	_show_growth_tab(index)
	_suppress_tab_audio = false

func present_growth(data: Dictionary, gold: int, camp_at_max := false) -> void:
	if journal_tabs==null:return
	var previous := growth_data
	growth_data=data
	gold_stock=gold
	_camp_at_maximum = camp_at_max
	var owned:=bool(data.get("owned",false))
	journal_tabs.set_tab_disabled(1,not owned)
	if not owned and journal_tabs.current_tab!=0:
		_suppress_tab_audio = true
		journal_tabs.current_tab=0
		_suppress_tab_audio = false
	if training_footer != null and training_footer.get_child_count() > 0:
		var t_btn: Button = training_footer.get_child(0).get_node_or_null("Action")
		if t_btn != null:
			t_btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS if owned else BaseButton.ACTION_MODE_BUTTON_RELEASE
	var amounts: Dictionary={"gold":gold}
	if owned:amounts[str(data.get("material","wood"))]=int(data.get("material_have",0))
	balance.set_amounts(amounts)
	var mat_name := str(ResourceText.NAMES.get(str(data.get("material","wood")),GameText.residence_ui("roster_page.present_growth.mat_name")))
	if data.is_empty():
		UI.set_copy(growth_readout, GameText.residence_ui("roster_page.present_growth.growth_readout_text"))
		UI.set_copy(equipment_readout, GameText.residence_ui("roster_page.present_growth.equipment_readout_text"))
	else:
		var level:=int(data.get("member",{}).get("level",1))
		UI.set_copy(growth_readout, CopyFormat.level_step(level, level + 1) if owned and not data.get("level_at_limit",false) else GameText.residence_ui("roster_page.present_growth.growth_readout_text_2")%level if owned else GameText.residence_ui("roster_page.present_growth.growth_readout_text_3"))
		UI.set_copy(equipment_readout, GameText.residence_ui("roster_page.present_growth.equipment_readout_text_2") % CopyFormat.level(int(data.get("member", {}).get("gear", 0))))
	if equipment_readout != null and equipment_readout.get_parent() is Control:
		(equipment_readout.get_parent() as Control).visible = not owned
	if level_pill != null:
		level_pill.visible = owned
	if journal_cap_label != null:
		journal_cap_label.visible = owned
		if owned:
			var _level := int(data.get("member", {}).get("level", 1))
			var cap := int(data.get("level_cap", 1))
			var at_cap := bool(data.get("level_at_limit", false))
			UI.set_copy(journal_cap_label, "/%d" % cap)
			level_badge.set_ink(Color("f7c46a") if at_cap else Color("fae3a2"))
	if equipment_scroll.get_child(0).has_node("Context"):
		var e_ctx: Label = equipment_scroll.get_child(0).get_node("Context")
		UI.set_copy(e_ctx, "")
		e_ctx.visible = false
		e_ctx.custom_minimum_size.y = 0.0
	if is_instance_valid(weapon_forge) and owned:
		var m_gear := int(data.get("member", {}).get("gear", 0))
		var m_cap := int(data.get("gear_cap", GameCatalogView.MAX_GEAR))
		weapon_forge.present(current_selection, str(data.get("hero", {}).get("job", "")), m_gear, m_cap, mat_name)
	_present_inline_stat_deltas(data)
	_present_stat_grid(growth_stats,data,"level_growth");_present_stat_grid(equipment_stats,data,"gear_growth")
	_present_equip_tiles(data)
	_show_growth_tab(journal_tabs.current_tab)
	_present_growth_feedback(previous,data)
	call_deferred("_sync_adaptive_drawer_box")

func _present_inline_stat_deltas(data: Dictionary) -> void:
	var owned := bool(data.get("owned", false))
	var capped := bool(data.get("level_at_limit", false))
	var stats: Dictionary = data.get("stats", {})
	var next_stats := stats
	var forge_mods: Dictionary = data.get("forge_mods", {})
	if owned and not capped and not data.get("display_member", {}).is_empty():
		var nxt: Dictionary = data.display_member.duplicate(true)
		nxt["level"] = int(nxt.get("level", 1)) + 1
		next_stats = GameCatalogView.member_stats(nxt, forge_mods)
	for key in ["hp", "atk", "def", "interval"]:
		var lbl: Label = stat_delta_labels.get(key)
		if lbl == null:
			continue
		if not owned or capped or data.is_empty():
			lbl.visible = false
			continue
		var gain := snappedf(float(next_stats.get(key, 0)) - float(stats.get(key, 0)), 0.01)
		if is_zero_approx(gain):
			lbl.visible = false
		elif key == "interval":
			UI.set_copy(lbl, GameText.residence_ui("roster_page.present_inline_stat_deltas.lbl_text") % absf(gain) if gain < 0.0 else "+%.2f" % gain)
			lbl.visible = true
		else:
			UI.set_copy(lbl, "%+d" % int(gain))
			lbl.visible = true


func _present_equip_tiles(data: Dictionary) -> void:
	var stats: Dictionary = data.get("stats", {})
	var capped := bool(data.get("gear_at_limit", false))
	var next_stats := stats
	var forge_mods: Dictionary = data.get("forge_mods", {})
	if not capped and not data.get("display_member", {}).is_empty():
		var nxt: Dictionary = data.display_member.duplicate(true)
		nxt["gear"] = int(nxt.get("gear", 0)) + 1
		next_stats = GameCatalogView.member_stats(nxt, forge_mods)
	for key in ["hp", "atk", "def", "interval"]:
		var bundle: Dictionary = equip_tile_rows.get(key, {})
		if bundle.is_empty():
			continue
		var val_lbl: Label = bundle.val
		var d_lbl: Label = bundle.delta
		var cur := float(stats.get(key, 0))
		if data.is_empty() or capped:
			d_lbl.visible = false
		else:
			var gain := snappedf(float(next_stats.get(key, 0)) - cur, 0.01)
			if is_zero_approx(gain):
				d_lbl.visible = false
			elif key == "interval":
				UI.set_copy(d_lbl, GameText.residence_ui("roster_page.present_inline_stat_deltas.lbl_text") % absf(gain) if gain < 0.0 else "+%.2f" % gain)
				d_lbl.visible = true
			else:
				UI.set_copy(d_lbl, "%+d" % int(gain))
				d_lbl.visible = true
		UI.set_copy(val_lbl, ((GameText.residence_ui("roster_page.present_equip_tiles.val_lbl_text") if d_lbl.visible else GameText.residence_ui("roster_page.present_equip_tiles.val_lbl_text_2")) % cur if key == "interval" else str(int(cur))) if not data.is_empty() else "—")

func _present_stat_grid(grid: GridContainer,data: Dictionary,delta_key: String) -> void:
	var stats: Dictionary=data.get("stats",{})
	var next_member: Dictionary=data.get("display_member",{}).duplicate(true)
	var capped:=bool(data.get("level_at_limit" if delta_key=="level_growth" else "gear_at_limit",false))
	var next_stats:=stats
	var forge_mods: Dictionary = data.get("forge_mods", {})
	if not next_member.is_empty() and not capped:
		var field: String="level" if delta_key=="level_growth" else "gear"
		next_member[field]=int(next_member.get(field,0))+1
		next_stats=GameCatalogView.member_stats(next_member, forge_mods)
	var values: Array = [GameText.residence_ui("roster_page.present_stat_grid.array"), GameText.residence_ui("roster_page.present_stat_grid.array_2"), GameText.residence_ui("roster_page.present_stat_grid.array_3") if delta_key=="gear_growth" else GameText.residence_ui("roster_page.present_stat_grid")]
	var changes: Array[bool] = []
	for stat in [["hp",GameText.residence_ui("roster_page.build_growth_tabs_3")],["atk",GameText.residence_ui("roster_page.build_growth_tabs_4")],["def",GameText.residence_ui("roster_page.build_growth_tabs_5")],["interval",GameText.residence_ui("roster_page.style_journal.text")]]:
		var key: String = stat[0]
		var current := float(stats.get(key,0))
		var after := float(next_stats.get(key,0))
		var gain := snappedf(after-current,0.01)
		var timed := key=="interval"
		var before_text := GameText.residence_ui("roster_page.present_equip_tiles.val_lbl_text_2")%current if timed else str(int(current))
		var after_text := "%.2f"%after if timed else str(int(after))
		var changed := not is_zero_approx(gain)
		var delta_text := ((GameText.residence_ui("roster_page.present_inline_stat_deltas.lbl_text")%absf(gain) if gain<0 else GameText.residence_ui("roster_page.present_stat_grid.delta_text")%gain) if timed else "%+d"%int(gain)) if changed else GameText.residence_ui("roster_page.present_stat_grid.delta_text_2")
		values.append_array([stat[1],before_text if not data.is_empty() else "—",CopyFormat.meta(after_text, delta_text) if not data.is_empty() and not capped else "—"])
		changes.append(changed and not capped)
	for i in values.size():UI.set_copy(grid.get_child(i), values[i])
	for row in range(1,5):
		var label: Label=grid.get_child(row*3+2)
		label.add_theme_color_override("font_color",UI.GREEN if changes[row-1] else UI.MUTED)
		label.mouse_filter=Control.MOUSE_FILTER_PASS
	grid.get_child(9).mouse_filter=Control.MOUSE_FILTER_PASS
	grid.get_child(12).mouse_filter=Control.MOUSE_FILTER_PASS

func _sync_growth_tab_icons(index: int) -> void:
	if not is_instance_valid(journal_tabs) or journal_tabs.tab_count < 2:
		return
	journal_tabs.set_tab_icon(0, UIIcons.texture_at("member", 14, &"light" if index == 0 else &"dark_color"))
	journal_tabs.set_tab_icon(1, UIIcons.texture_at("forge", 14, &"light" if index == 1 else &"dark_color"))

func _show_growth_tab(index: int) -> void:
	_sync_growth_tab_icons(index)
	journal_view.scroll.visible = index == 0
	growth_scroll.visible = false
	equipment_scroll.visible = index == 1
	training_footer.visible = index == 0
	equipment_footer.visible = index == 1 and bool(growth_data.get("owned",false))
	var training_parent: Node = training_footer.get_child(0)
	if training_cost.get_parent()!=training_parent:training_cost.reparent(training_parent)
	training_parent.move_child(training_cost,1)
	if equipment_cost.get_parent()!=equipment_footer.get_child(0):equipment_cost.reparent(equipment_footer.get_child(0))
	equipment_footer.get_child(0).move_child(equipment_cost,1)
	# Match cost text color & inline resource icons to the dark walnut action ledge consistently across both tabs.
	training_cost.set_icon_surface(&"dark_color")
	equipment_cost.set_icon_surface(&"dark_color")
	training_cost.add_theme_color_override("default_color", Color("f4e8d0"))
	equipment_cost.add_theme_color_override("default_color", Color("f4e8d0"))
	if equipment_scroll.get_child(0).has_node("Context"):
		var ctx_lbl: Label = equipment_scroll.get_child(0).get_node("Context")
		ctx_lbl.visible = not ctx_lbl.text.is_empty()
	equipment_scroll.get_child(0).add_theme_constant_override("separation", 8)
	if is_instance_valid(ledger_sheet):
		ledger_sheet.queue_redraw()
	balance.hide()
	for footer in [training_footer,equipment_footer]:
		var group: VBoxContainer=footer.get_child(0)
		group.get_node("Title").hide()
		for key in ["Reason"]:
			var label=group.get_node(key)
			if key=="Reason":
				label.max_lines_visible=0
				label.visible=not label.text.is_empty()
	var owned := bool(growth_data.get("owned", false))
	training_cost.visible = (owned and not bool(growth_data.get("level_at_limit", false))) or (not owned and not training_cost.source_text.is_empty())
	_refresh_action_costs()
	_apply_hover_preview_tints()
	call_deferred("_sync_adaptive_drawer_box")

func _refresh_action_costs() -> void:
	var owned:=bool(growth_data.get("owned",false))
	var cap_redirect_active := false
	if camp_cap_bar != null:
		var wall := int(growth_data.get("level_cap", 40))
		var capped_by_camp := owned and bool(growth_data.get("level_at_limit", false)) and not _camp_at_maximum and wall < 40
		cap_redirect_active = journal_tabs.current_tab == 0 and capped_by_camp
		camp_cap_bar.visible = cap_redirect_active
		if cap_redirect_active and training_footer != null and training_footer.get_child_count() > 0:
			var t_group := training_footer.get_child(0)
			if camp_cap_bar.get_parent() == t_group:
				t_group.move_child(camp_cap_bar, t_group.get_node("Action").get_index())
			if camp_cap_note != null:
				var offer: Dictionary = growth_data.get("actions", {}).get("upgrade", {})
				var args: Array = offer.get("args", [])
				var has_camp_level: bool = offer.get("code") == &"growth.camp_level" and not args.is_empty()
				UI.set_copy(camp_cap_note, GameText.residence_ui("roster_page.refresh_action_costs.camp_cap_note_text") % int(args[0]) if has_camp_level else GameText.residence_ui("roster_page.refresh_action_costs"))
	if not owned:return
	var stock: Dictionary={"gold":gold_stock,str(growth_data.get("material","wood")):int(growth_data.get("material_have",0))}
	for entry in [[training_footer,"upgrade","level_at_limit",training_cost],[equipment_footer,"forge","gear_at_limit",equipment_cost]]:
		var group: VBoxContainer=entry[0].get_child(0)
		var preview: ResourceText=entry[3]
		var offer: Dictionary=growth_data.get("actions",{}).get(entry[1],{})
		var capped:=bool(growth_data.get(entry[2],false))
		preview.visible=not capped
		var has_shortage := false
		if not capped:
			var costs: Dictionary={"gold":int(offer.get("cost",0))} if entry[1]=="upgrade" else {"gold":int(offer.get("gold_cost",0)),str(growth_data.get("material","wood")):int(offer.get("cost",0))}
			preview.set_costs(costs, stock, COST_SHORTAGE_COLOR)
			for cost_key in costs:
				if int(costs[cost_key]) > int(stock.get(cost_key, 0)):
					has_shortage = true
					break
		var reason: ResourceText=group.get_node("Reason")
		# The price hover shows shortages; the cap bar covers expansion; maxed gear button already states the cap.
		var offer_code := StringName(offer.get("code", &""))
		var is_shortage := has_shortage or offer_code in [&"resource.gold_shortfall", &"resource.mithril_shortfall"]
		var suppressed_by_cap: bool = (str(entry[1]) == "upgrade" and cap_redirect_active) or (str(entry[1]) == "forge" and capped)
		reason.visible = not suppressed_by_cap and not reason.source_text.is_empty() and not is_shortage

func _build_display() -> void:
	var content := portrait_view.get_node("Content")
	upper_display = VBoxContainer.new()
	upper_display.name = "CharacterDisplay"
	upper_display.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upper_display.add_theme_constant_override("separation",8)
	content.add_child(upper_display)
	content.move_child(upper_display,0)
	identity_header = HBoxContainer.new()
	identity_header.add_theme_constant_override("separation",8)
	upper_display.add_child(identity_header)
	info_rail = VBoxContainer.new()
	info_rail.name = "CharacterInformation"
	info_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_rail.add_theme_constant_override("separation",2)
	identity_header.add_child(info_rail)
	for label in [portrait_view.title,portrait_view.subtitle]:
		label.reparent(info_rail)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	info_rail.resized.connect(_sync_identity)
	portrait_view.title.add_theme_color_override("font_color", Color("fbf1dc"))
	portrait_view.subtitle.theme_type_variation = "CaptionLabel"
	portrait_view.subtitle.add_theme_color_override("font_color", Color("d4bfa0"))
	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation",6)
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badges.alignment = BoxContainer.ALIGNMENT_END
	identity_header.add_child(badges)
	level_pill = PanelContainer.new()
	level_pill.name = "LevelPill"
	level_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lp_sb := UI.flat_box({
		"bg_color": Color("2d1e14d9"),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 7.0,
		"content_margin_right": 7.0,
		"content_margin_top": 2.0,
		"content_margin_bottom": 2.0,
	})
	level_pill.add_theme_stylebox_override("panel", lp_sb)
	var lp_row := HBoxContainer.new()
	lp_row.add_theme_constant_override("separation", 1)
	level_pill.add_child(lp_row)
	level_badge.set_number_size(18)
	level_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lp_row.add_child(level_badge)
	badges.add_child(level_pill)
	portrait_view.badge.reparent(badges)
	badges.custom_minimum_size.x = 0
	portrait_view.badge.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	portrait_view.badge.theme_type_variation = "CaptionLabel"
	portrait_view.badge.add_theme_color_override("font_color", Color("b7d9a0"))
	portrait_view.stage.reparent(upper_display)
	portrait_view.stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_view.use_residence_stage()

func _sync_identity() -> void:
	if info_rail == null or sizing_info:return
	sizing_info = true
	portrait_view.badge.add_theme_color_override("font_color", Color("b7d9a0") if bool(growth_data.get("owned", false)) else Color("ccb89a"))
	for label in [portrait_view.title,portrait_view.subtitle]:
		var font: Font=label.get_theme_font("font")
		var font_size: int=label.get_theme_font_size("font_size")
		var rows:=0
		for line in label.text.split("\n"):
			rows+=maxi(1,ceili(UI.Typography.text_width(font, line, font_size)/maxf(info_rail.size.x,80)))
		label.custom_minimum_size.y=ceilf(font.get_height(font_size)*rows)+2
	sizing_info = false

func set_motion_enabled(enabled: bool) -> void:
	super.set_motion_enabled(enabled)
	if not enabled:
		if _drawer_tween != null:
			_drawer_tween.kill()
			_drawer_tween = null
		_set_drawer_progress(1.0 if drawer_open else 0.0)
		details.visible = drawer_open and _has_results
	if is_instance_valid(hall_stage):
		hall_stage.set_motion_enabled(enabled)
	if is_instance_valid(weapon_forge):
		weapon_forge.set_motion_enabled(enabled)
	if not enabled:
		if _page_flip_tween != null:
			_page_flip_tween.kill()
			_page_flip_tween = null
		if is_instance_valid(ledger_sheet):
			ledger_sheet.modulate = Color.WHITE
		if _blocked_tween != null:
			_blocked_tween.kill()
			_blocked_tween = null
	if not enabled and feedback_tween!=null:
		feedback_tween.kill()
		level_badge.modulate=Color.WHITE
		level_badge.scale=Vector2.ONE
		for row in stat_rows:
			row.modulate = Color.WHITE
			var slot := row.get_parent() as Control
			if slot != null:
				slot.self_modulate = Color.WHITE
		for bundle in equip_tile_rows.values():
			bundle.tile.modulate = Color.WHITE
			bundle.tile.self_modulate = Color.WHITE

func _build_feedback() -> void:
	feedback_label = Label.new()
	feedback_label.name = "GrowthFeedback"
	feedback_label.theme_type_variation = "CaptionLabel"
	feedback_label.add_theme_color_override("font_color", Color("ead394"))
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.hide()
	journal_view.actions.add_child(feedback_label)
	journal_view.actions.move_child(feedback_label,1)
	feedback_timer = Timer.new()
	feedback_timer.one_shot = true
	feedback_timer.wait_time = 2.2
	add_child(feedback_timer)
	feedback_timer.timeout.connect(func(): feedback_label.hide())

func _present_growth_feedback(before: Dictionary, after: Dictionary) -> void:
	if feedback_label==null:return
	if before.get("hero",{}).get("id","")!=after.get("hero",{}).get("id",""):
		feedback_label.hide()
		feedback_timer.stop()
		return
	# Never trigger celebration VFX or SFX during save loads, hidden-page syncs, or when the drawer is closed.
	if not drawer_open or not is_visible_in_tree():
		return
	var old_owned := bool(before.get("owned", false))
	var new_owned := bool(after.get("owned", false))
	var recruited := not old_owned and new_owned
	var old_member: Dictionary=before.get("member",{})
	var new_member: Dictionary=after.get("member",{})
	if recruited:
		feedback_label.hide()
		feedback_timer.stop()
		if is_instance_valid(hall_stage) and hall_stage.has_method("play_recruit_effect"):
			hall_stage.play_recruit_effect(current_selection, str(after.get("hero", {}).get("name", "")))
		tab_audio_requested.emit("recruit_seal")
		return
	if old_member.is_empty() or new_member.is_empty():return
	var lv_diff := int(new_member.get("level",1)) - int(old_member.get("level",1))
	var gear_diff := int(new_member.get("gear",0)) - int(old_member.get("gear",0))
	var upgraded := lv_diff == 1 and gear_diff == 0
	var forged := gear_diff == 1 and lv_diff == 0
	if not upgraded and not forged:return
	var parts: PackedStringArray=[]
	parts.append(GameText.residence_ui("roster_page.present_growth_feedback")%int(new_member.level) if upgraded else GameText.residence_ui("roster_page.present_growth_feedback_2") % CopyFormat.level(int(new_member.gear)))
	for stat in [["hp",GameText.residence_ui("roster_page.build_growth_tabs_3")],["atk",GameText.residence_ui("roster_page.build_growth_tabs_4")],["def",GameText.residence_ui("roster_page.build_growth_tabs_5")],["interval",GameText.residence_ui("roster_page.style_journal.text")]]:
		var delta:=snappedf(float(after.get("stats",{}).get(stat[0],0))-float(before.get("stats",{}).get(stat[0],0)),0.01)
		if is_zero_approx(delta):continue
		parts.append(GameText.residence_ui("roster_page.present_growth_feedback_3")%[stat[1],delta] if stat[0]=="interval" else "%s %+d"%[stat[1],int(delta)])
	UI.set_copy(feedback_label, parts[0])
	# Never display redundant text in ActionLedge; let calligraphy VFX + bamboo highlight tell the story cleanly.
	feedback_label.hide()
	feedback_timer.stop()
	# Trigger dedicated on-character Level-Up / Forge celebration animation right in the Residence Hall!
	if is_instance_valid(hall_stage):
		var delta_list: PackedStringArray = parts.slice(1)
		var delta_text := CopyFormat.join_meta(delta_list)
		if upgraded:
			hall_stage.play_level_up_effect(current_selection, int(new_member.level), delta_text)
		else:
			hall_stage.play_forge_effect(current_selection, int(new_member.gear), delta_text)
	if not is_visible_in_tree():return
	tab_audio_requested.emit("level_up" if upgraded else "forge_anvil")
	if feedback_tween!=null:feedback_tween.kill()
	level_badge.modulate=Color.WHITE
	level_badge.scale=Vector2.ONE
	if motion_enabled:
		level_badge.pivot_offset = level_badge.size * 0.5
		level_badge.modulate=Color("f4d88c") if upgraded else Color("d2dfbd")
		level_badge.scale = Vector2(1.22, 1.22)
		feedback_tween = TweenSlots.restart_tween(self, &"feedback_tween").set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		feedback_tween.tween_property(level_badge,"scale",Vector2.ONE,0.30)
		feedback_tween.parallel().tween_property(level_badge,"modulate",Color.WHITE,0.34)
		var stat_keys := ["hp","atk","def","interval"]
		for row_idx in range(mini(stat_rows.size(), 4)):
			var sk: String = stat_keys[row_idx]
			if is_equal_approx(float(before.get("stats",{}).get(sk,0)),float(after.get("stats",{}).get(sk,0))):continue
			if upgraded:
				var slot := stat_rows[row_idx].get_parent() as Control
				if slot != null:
					slot.self_modulate = Color("f6e09a")
					feedback_tween.parallel().tween_property(slot, "self_modulate", Color.WHITE, 0.38)
			elif equip_tile_rows.has(sk):
				var eq_slot: Control = equip_tile_rows[sk].tile
				eq_slot.self_modulate = Color("dcebc2")
				feedback_tween.parallel().tween_property(eq_slot, "self_modulate", Color.WHITE, 0.38)
