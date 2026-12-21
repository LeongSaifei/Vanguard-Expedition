class_name ForgeAnvilTable
extends ForgeCloseupBase
## 2. 刀铭铁砧特写台（悬绳刀铭架最高 50 枚 + 钢砧二段挥锤 + 左炭口二段熔毁 + 右水槽淬火砂 + 50 人点将木槽与悬纸点将簿）。

signal inscription_selected(uid: int)
signal recipe_selected(recipe_id: String)
signal craft_mode_toggled(to_craft: bool)
signal anvil_struck
signal equip_toggled(uid: int, member_id: String)
signal salvage_pressed

const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")
const RosterWall = preload("res://scripts/views/forge/forge_roster_wall.gd")

const RAIL_PAGE_SIZE := 6

var _craft_mode := false
var _rack: Array = []
var _last_structure: Array = []
var _rack_cap := 50
var _rack_filter := "all" # "all" | "idle"
var _recipes: Array = []
var _equip_targets: Array = []
var _selected_uid := -1
var _selected_recipe_id := "ironwall"
var _selected_item := {}
var _selected_recipe := {}
var _can_strike := false
var _can_salvage := false
var _salvage_armed := false
var _strike_label := ""
var _quench_weather := false
var _selected_peg_ref: Control

var _rack_bar: HBoxContainer
var _rack_count_lbl: Label
var _rack_filter_btn: Button
var _rack_scroll: ScrollContainer
var _rack_row: HBoxContainer
var _rack_left_btn: Button
var _rack_right_btn: Button
var _anvil_btn: Button
var _hearth_btn: Button
var _quench_badge: Control
var _crest_header: HBoxContainer
var _crest_filter_btns := {}
var _crest_prev_btn: Button
var _crest_page_lbl: Label
var _crest_next_btn: Button
var _roster_book_btn: Button
var _crest_row: HBoxContainer
var _craft_preview_header: Label
var _craft_preview_row: HBoxContainer
var _focus_slip: PanelContainer
var _slip_title: Label
var _slip_eff: Label
var _cost_row: HBoxContainer
var _reason_lbl: Label

# 50-Hero Rail & Expandable Washi Point-Roster Folio ("悬纸点将簿") state
var _rail_filter := "all" # "all" | "active" | "free"
var _rail_page := 0
var _book_backdrop: Control
var _book_panel: PanelContainer
var _book_signboard: Control
var _book_match_count := 0
var _book_search: LineEdit
var _book_squad_btns := {}
var _book_job_btns := {}
var _book_grid: GridContainer
var _book_squad := "all" # "all" | "active" | "team0" | "team1" | "free"
var _book_job := ""
var _book_query := ""

# Animated hammer, hover spring & drag swing state
var _hammer_t := 0.0
var _hover_t := {}
var _dragging_uid := -1
var _dragging_icon: Texture2D
var _drag_origin := Vector2.ZERO
var _drag_pos := Vector2.ZERO
var _drag_prev_x := 0.0
var _drag_tilt := 0.0
var _drag_active := false


func _init() -> void:
	_setup_stage("inscriptions", 1)
	_build_table()


## ── 统一公共接口 ───────────────────────────────────────────────────────────────
func get_primary_control() -> Button:
	return _anvil_btn


func get_cost_row() -> HBoxContainer:
	return _cost_row


func get_salvage_control() -> Button:
	return _hearth_btn


func is_salvage_armed() -> bool:
	return _salvage_armed


func is_roster_book_open() -> bool:
	return _book_backdrop != null and _book_backdrop.visible


func has_blocking_overlay() -> bool:
	return is_roster_book_open()


func open_roster_book() -> void:
	if _craft_mode or _selected_item.is_empty():
		return
	_book_backdrop.visible = true
	sound_requested.emit("paper")
	_rebuild_roster_book_grid()


func close_roster_book() -> void:
	if _book_backdrop != null and _book_backdrop.visible:
		if _book_search != null and _book_search.has_focus():
			_book_search.release_focus()
		_book_backdrop.visible = false
		sound_requested.emit("wood")


func handle_escape() -> bool:
	if is_roster_book_open():
		close_roster_book()
		return true
	return false


func reset_transient_state() -> void:
	_dragging_uid = -1
	_drag_active = false
	_drag_tilt = 0.0
	_danger_flare = 0.90 if _salvage_armed else 0.0
	if _book_backdrop != null and _book_backdrop.visible:
		if _book_search != null and _book_search.has_focus():
			_book_search.release_focus()
		_book_backdrop.visible = false
	if _fx_layer != null:
		_fx_layer.queue_redraw()


func set_equip_targets_preview(targets: Array) -> void:
	_equip_targets = targets
	_rail_filter = "all"
	_rail_page = 0
	_rebuild_crest_rail()


func set_roster_book_filter(squad: String, job := "", query := "") -> void:
	_book_squad = squad
	_book_job = job
	_book_query = query.strip_edges().to_lower()
	if _book_search != null and _book_search.text.strip_edges().to_lower() != _book_query:
		UI.set_copy(_book_search, query.strip_edges())
	_rebuild_roster_book_grid()


func is_quench_weather_active() -> bool:
	return _quench_weather


func get_crest_rail_state() -> Dictionary:
	var filtered := _filtered_targets(_rail_filter, "", "")
	var page_count := maxi(1, ceili(float(filtered.size()) / float(RAIL_PAGE_SIZE)))
	return {
		"visible_count": _crest_row.get_child_count() if _crest_row != null else 0,
		"filtered_total": filtered.size(),
		"page": _rail_page,
		"page_count": page_count,
		"page_text": _crest_page_lbl.text if _crest_page_lbl != null else "",
		"roster_book_visible": _roster_book_btn != null and _roster_book_btn.visible,
		"roster_book_open": is_roster_book_open(),
		"book_grid_count": _book_grid.get_child_count() if _book_grid != null else 0,
	}


func fire_hammer_fx(seal_glyph := "", callout := "") -> void:
	_hammer_t = 1.0 if motion_enabled else 0.0
	trigger_impact(5.0, 1.0)
	spawn_ring(Vector2(560, 354), 86.0, Color("fff2c4", 0.92), 0.36)
	spawn_burst(Vector2(560, 344), 28, [Color("fffbe0"), Color("ffd46e"), Color("f0762e")], 290.0, 90.0, 275.0)
	if not seal_glyph.is_empty():
		spawn_seal_bloom(Vector2(492, 346), seal_glyph, Color("c43b28"))
	if not callout.is_empty():
		spawn_callout(Vector2(560, 312), callout, Color("fff2c4"))
	sound_requested.emit("forge_anvil")
	if motion_enabled and is_inside_tree():
		get_tree().create_timer(0.18).timeout.connect(func():
			if is_inside_tree():
				sound_requested.emit("quench_hiss"))


func fire_equip_fx(member_id: String, equipped: bool) -> void:
	var target_pos := Vector2(560, 616)
	if not member_id.is_empty() and _crest_row != null:
		for c in _crest_row.get_children():
			var btn := c as Button
			if btn != null and btn.name == "Crest_" + member_id:
				target_pos = btn.global_position - global_position + btn.size * 0.5
				break
	if equipped:
		spawn_ring(target_pos, 58.0, Color("d45038", 0.88), 0.38)
		spawn_seal_bloom(target_pos + Vector2(44.0, -18.0), GameText.forge_ui("forge_page.fill_inscription_rack_mode_3"), Color("b83826"))
	else:
		spawn_ring(target_pos, 46.0, Color("e6c278", 0.72), 0.34)


func fire_salvage_fx() -> void:
	trigger_impact(3.0, 0.7)
	spawn_ring(Vector2(156, 412), 72.0, Color("ff7a45", 0.85), 0.40)
	spawn_burst(Vector2(156, 412), 20, [Color("ffad42"), Color("e85624"), Color("ffea99")], -75.0, 40.0, 130.0)
	spawn_seal_bloom(Vector2(156, 412), GameText.forge_ui("forge_page.on_salvage_pressed"), Color("a83223"))


func present_state(data: Dictionary) -> void:
	_craft_mode = bool(data.craft_mode)
	_rack = data.rack
	_rack_cap = int(data.rack_cap)
	_recipes = data.recipes
	_equip_targets = data.equip_targets
	_selected_uid = int(data.selected_uid)
	_selected_recipe_id = String(data.selected_recipe_id)
	_selected_item = data.selected_item
	_selected_recipe = data.selected_recipe
	_can_strike = bool(data.can_strike)
	_can_salvage = bool(data.can_salvage)
	_salvage_armed = bool(data.salvage_armed)
	_strike_label = String(data.strike_label)
	_quench_weather = bool(data.get("quench_weather", false))
	_danger_flare = 0.90 if _salvage_armed else 0.0
	_heat_level = 0.50 if _can_strike else 0.15

	# Updating stock or price must not replace the active rack or roster buttons.
	var structure := [_craft_mode, _rack, _rack_cap, _recipes, _equip_targets,
		_selected_uid, _selected_recipe_id, _selected_item, _selected_recipe]
	if structure != _last_structure:
		_last_structure = structure.duplicate(true)
		_rebuild_rack_row(_rack_cap)
		_rebuild_crest_rail()
		_rebuild_craft_preview()

	if _craft_mode and not _selected_recipe.is_empty():
		UI.set_copy(_slip_title, String(_selected_recipe.name))
		UI.set_copy(_slip_eff, String(_selected_recipe.effect_text))
	elif not _selected_item.is_empty():
		UI.set_copy(_slip_title, String(_selected_item.label))
		UI.set_copy(_slip_eff, String(_selected_item.effect_text))
	else:
		UI.set_copy(_slip_title, "")
		UI.set_copy(_slip_eff, "")

	fill_cost_row(_cost_row, data.costs, data.stock, true, false)
	var reason := String(data.reason)
	UI.set_copy(_reason_lbl, reason)
	_reason_lbl.visible = not reason.is_empty()

	if _quench_badge != null:
		_quench_badge.visible = _quench_weather
		_quench_badge.queue_redraw()
	_anvil_btn.disabled = not _can_strike
	_anvil_btn.queue_redraw()
	_hearth_btn.visible = not _craft_mode and not _selected_item.is_empty()
	_hearth_btn.disabled = not _can_salvage
	UI.set_copy(_hearth_btn, GameText.forge_ui("forge_page.fill_inscription_rack_mode.salvage_btn_text") if _salvage_armed else Glossary.verb("salvage"))
	_hearth_btn.queue_redraw()


## ── 台面构建 ───────────────────────────────────────────────────────────────────
func _build_table() -> void:
	# Quiet Upper-Right Rack Counter & Idle Filter (visible when player owns > 6 inscriptions, scales to 50!)
	_rack_bar = HBoxContainer.new()
	_rack_bar.name = "AnvilRackToolbar"
	_rack_bar.position = Vector2(848, 60)
	_rack_bar.size = Vector2(196, 24)
	_rack_bar.alignment = BoxContainer.ALIGNMENT_END
	_rack_bar.add_theme_constant_override("separation", 6)
	_rack_bar.visible = false
	add_child(_rack_bar)

	_rack_filter_btn = make_index_chip(GameText.forge_ui("forge_anvil.rack_idle_filter"))
	_rack_filter_btn.name = "RackIdleFilterButton"
	_rack_filter_btn.custom_minimum_size = Vector2(66, 22)
	_rack_filter_btn.pressed.connect(func():
		_rack_filter = "idle" if _rack_filter == "all" else "all"
		sound_requested.emit("focus_tick")
		_rebuild_rack_row(_rack_cap))
	_rack_bar.add_child(_rack_filter_btn)

	_rack_count_lbl = Label.new()
	_rack_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Typography.apply(_rack_count_lbl, &"caption", 11)
	_rack_count_lbl.add_theme_color_override("font_color", Color("d8c096"))
	_rack_bar.add_child(_rack_count_lbl)

	# Top Recessed Dark-Lacquer Hanging Rack (x=76..1044, y=88..268 — horizontal wheel scroll for up to 50!)
	_rack_scroll = ScrollContainer.new()
	_rack_scroll.name = "AnvilRackScroll"
	_rack_scroll.position = Vector2(78, 92)
	_rack_scroll.size = Vector2(964, 174)
	_rack_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rack_scroll.gui_input.connect(func(ev: InputEvent):
		_handle_rack_wheel(ev, _rack_scroll))
	add_child(_rack_scroll)

	_rack_row = HBoxContainer.new()
	_rack_row.name = "AnvilRackRow"
	_rack_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rack_row.add_theme_constant_override("separation", 10)
	_rack_scroll.add_child(_rack_row)

	# Quiet brass side-scroll clasps for 50-inscription rack (visible only when > 8 inscriptions)
	_rack_left_btn = make_index_chip("‹")
	_rack_left_btn.name = "RackScrollLeftButton"
	_rack_left_btn.position = Vector2(52, 152)
	_rack_left_btn.size = Vector2(24, 44)
	_rack_left_btn.custom_minimum_size = Vector2(24, 44)
	_rack_left_btn.visible = false
	style_index_chip(_rack_left_btn, false, true)
	_rack_left_btn.pressed.connect(func():
		_rack_scroll.scroll_horizontal = maxi(0, _rack_scroll.scroll_horizontal - 468)
		sound_requested.emit("paper")
		_sync_rack_scroll_arrows())
	add_child(_rack_left_btn)

	_rack_right_btn = make_index_chip("›")
	_rack_right_btn.name = "RackScrollRightButton"
	_rack_right_btn.position = Vector2(1044, 152)
	_rack_right_btn.size = Vector2(24, 44)
	_rack_right_btn.custom_minimum_size = Vector2(24, 44)
	_rack_right_btn.visible = false
	style_index_chip(_rack_right_btn, false, true)
	_rack_right_btn.pressed.connect(func():
		var max_scroll := _sync_rack_scroll_range()
		_rack_scroll.scroll_horizontal = mini(max_scroll, _rack_scroll.scroll_horizontal + 468)
		sound_requested.emit("paper")
		_sync_rack_scroll_arrows())
	add_child(_rack_right_btn)

	# Left Smoldering Salvage Hearth Mouth (x=48..264, y=324..504)
	_hearth_btn = Button.new()
	_hearth_btn.name = "SalvageHearth"
	_hearth_btn.position = Vector2(48, 324)
	_hearth_btn.size = Vector2(216, 180)
	prep_hit_button(_hearth_btn)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		_hearth_btn.add_theme_color_override(st, Color(0, 0, 0, 0))
	_hearth_btn.draw.connect(_draw_hearth_overlay)
	_hearth_btn.pressed.connect(func(): salvage_pressed.emit())
	_hearth_btn.mouse_entered.connect(func():
		if _can_salvage:
			_danger_flare = 0.65
		_hearth_btn.queue_redraw())
	_hearth_btn.mouse_exited.connect(func():
		_danger_flare = 0.90 if _salvage_armed else 0.0
		_hearth_btn.queue_redraw())
	add_child(_hearth_btn)

	# Center Interactive Cast-Iron Anvil Face (x=324..788, y=300..524)
	_anvil_btn = Button.new()
	_anvil_btn.name = "ForgeAnvilHit"
	_anvil_btn.position = Vector2(324, 300)
	_anvil_btn.size = Vector2(464, 224)
	prep_hit_button(_anvil_btn)
	_anvil_btn.draw.connect(_draw_anvil_overlay)
	_anvil_btn.pressed.connect(func():
		if _can_strike:
			anvil_struck.emit()
		else:
			sound_requested.emit("locked_thud"))
	_anvil_btn.mouse_entered.connect(func():
		_heat_level = 0.78 if _can_strike else 0.25
		_anvil_btn.queue_redraw())
	_anvil_btn.mouse_exited.connect(func():
		_heat_level = 0.45 if _can_strike else 0.15
		_anvil_btn.queue_redraw())
	add_child(_anvil_btn)


	_quench_badge = Control.new()
	_quench_badge.name = "QuenchWeatherBadge"
	_quench_badge.position = Vector2(852, 342)
	_quench_badge.size = Vector2(204, 46)
	_quench_badge.visible = false
	_quench_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quench_badge.draw.connect(_draw_quench_weather_badge)
	add_child(_quench_badge)

	# Minimal Floating Appraisal & Cost Slip centered cleanly right below anvil stump
	_focus_slip = make_focus_slip_panel(true)
	_focus_slip.name = "AnvilFocusSlip"
	_focus_slip.position = Vector2(360, 424)
	_focus_slip.custom_minimum_size = Vector2(400, 74)
	add_child(_focus_slip)

	var fcol := VBoxContainer.new()
	fcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fcol.alignment = BoxContainer.ALIGNMENT_CENTER
	fcol.add_theme_constant_override("separation", 4)
	_focus_slip.add_child(fcol)

	var top_r := HBoxContainer.new()
	top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_r.alignment = BoxContainer.ALIGNMENT_CENTER
	top_r.add_theme_constant_override("separation", 10)
	fcol.add_child(top_r)

	_slip_title = Label.new()
	_slip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Typography.apply(_slip_title, &"heading", 14)
	_slip_title.add_theme_color_override("font_color", Color("fbf0d6"))
	top_r.add_child(_slip_title)

	_slip_eff = Label.new()
	_slip_eff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Typography.apply(_slip_eff, &"caption", 12)
	_slip_eff.add_theme_color_override("font_color", Color("9de899"))
	top_r.add_child(_slip_eff)

	_cost_row = HBoxContainer.new()
	_cost_row.name = "AnvilCostRow"
	_cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cost_row.add_theme_constant_override("separation", 12)
	fcol.add_child(_cost_row)

	_reason_lbl = Label.new()
	_reason_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Typography.apply(_reason_lbl, &"caption", 11)
	_reason_lbl.add_theme_color_override("font_color", COST_SHORTAGE_COLOR)
	_reason_lbl.visible = false
	fcol.add_child(_reason_lbl)

	# Upper Carved Index Rim for 50-Hero Samurai Crest Trough (x=56..1064, y=533..561)
	_crest_header = HBoxContainer.new()
	_crest_header.name = "CrestRailHeader"
	_crest_header.position = Vector2(56, 533)
	_crest_header.size = Vector2(1008, 28)
	_crest_header.add_theme_constant_override("separation", 6)
	add_child(_crest_header)

	for pair in [["all", GameText.forge_ui("forge_anvil.filter_all")], ["active", GameText.forge_ui("forge_anvil.filter_active")], ["free", GameText.forge_ui("forge_anvil.filter_unequipped")]]:
		var fkey: String = pair[0]
		var flbl: String = pair[1]
		var fb := make_index_chip(flbl)
		fb.name = "CrestFilter_" + fkey
		var k_cap := fkey
		fb.pressed.connect(func():
			_rail_filter = k_cap
			_rail_page = 0
			sound_requested.emit("focus_tick")
			_rebuild_crest_rail())
		_crest_header.add_child(fb)
		_crest_filter_btns[fkey] = fb

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest_header.add_child(spacer)

	_crest_prev_btn = make_index_chip("‹")
	_crest_prev_btn.name = "CrestPrevPage"
	_crest_prev_btn.custom_minimum_size = Vector2(28, 24)
	_crest_prev_btn.pressed.connect(func():
		if _rail_page > 0:
			_rail_page -= 1
			sound_requested.emit("paper")
			_rebuild_crest_rail())
	_crest_header.add_child(_crest_prev_btn)

	_crest_page_lbl = Label.new()
	_crest_page_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crest_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crest_page_lbl.custom_minimum_size = Vector2(46, 24)
	Typography.apply(_crest_page_lbl, &"caption", 11)
	_crest_page_lbl.add_theme_color_override("font_color", Color("d8c096"))
	_crest_header.add_child(_crest_page_lbl)

	_crest_next_btn = make_index_chip("›")
	_crest_next_btn.name = "CrestNextPage"
	_crest_next_btn.custom_minimum_size = Vector2(28, 24)
	_crest_next_btn.pressed.connect(func():
		_rail_page += 1
		sound_requested.emit("paper")
		_rebuild_crest_rail())
	_crest_header.add_child(_crest_next_btn)

	_roster_book_btn = make_index_chip(GameText.forge_ui("forge_anvil.roster_btn"))
	_roster_book_btn.name = "OpenRosterBookButton"
	_roster_book_btn.custom_minimum_size = Vector2(88, 24)
	_roster_book_btn.pressed.connect(func(): open_roster_book())
	_crest_header.add_child(_roster_book_btn)

	# Bottom Samurai Crest Rail (x=56..1064, y=570..666 — 6 paged crest plaques per page)
	_crest_row = HBoxContainer.new()
	_crest_row.name = "SamuraiCrestRail"
	_crest_row.position = Vector2(56, 570)
	_crest_row.size = Vector2(1008, 96)
	_crest_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_crest_row.add_theme_constant_override("separation", 10)
	_crest_row.gui_input.connect(func(ev: InputEvent):
		_handle_crest_wheel(ev, _crest_row))
	add_child(_crest_row)

	# Craft-Mode 3-Stage Forging Progression Showcase inside the bottom walnut rail (eliminates empty void!)
	_craft_preview_header = Label.new()
	_craft_preview_header.name = "CraftTierPreviewHeader"
	_craft_preview_header.position = Vector2(68, 535)
	_craft_preview_header.size = Vector2(984, 24)
	_craft_preview_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Typography.apply(_craft_preview_header, &"caption", 11)
	_craft_preview_header.add_theme_color_override("font_color", Color("d8c096"))
	_craft_preview_header.visible = false
	add_child(_craft_preview_header)

	_craft_preview_row = HBoxContainer.new()
	_craft_preview_row.name = "CraftTierPreviewRow"
	_craft_preview_row.position = Vector2(56, 570)
	_craft_preview_row.size = Vector2(1008, 96)
	_craft_preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_craft_preview_row.add_theme_constant_override("separation", 18)
	_craft_preview_row.visible = false
	add_child(_craft_preview_row)

	_build_roster_book_overlay()


func _build_roster_book_overlay() -> void:
	_book_backdrop = Control.new()
	_book_backdrop.name = "RosterBookOverlay"
	_book_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_book_backdrop.visible = false
	_book_backdrop.z_index = 30
	_book_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_book_backdrop.draw.connect(func():
		_book_backdrop.draw_rect(Rect2(Vector2.ZERO, _book_backdrop.size), Color(0.05, 0.03, 0.02, 0.72)))
	_book_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				if not Rect2(_book_panel.position, _book_panel.size).has_point(mb.position):
					close_roster_book()
					accept_event())
	add_child(_book_backdrop)

	_book_panel = PanelContainer.new()
	_book_panel.name = "RosterBookPanel"
	_book_panel.position = Vector2(66, 68)
	_book_panel.size = Vector2(988, 596)
	_book_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pstyle := UI.flat_box({
		"bg_color": Color("22150dfc"),
		"corner_radius": 3,
		"shadow_size": 18,
		"shadow_offset": Vector2(0, 8),
		"shadow_color": Color(0.03, 0.02, 0.01, 0.72),
		"content_margin_left": 18.0,
		"content_margin_right": 18.0,
		"content_margin_top": 12.0,
		"content_margin_bottom": 16.0,
	})
	_book_panel.add_theme_stylebox_override("panel", pstyle)
	_book_panel.draw.connect(func(): RosterWall.draw_armory_wall_frame(_book_panel))
	_book_backdrop.add_child(_book_panel)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 10)
	_book_panel.add_child(root_col)

	var hdr := HBoxContainer.new()
	hdr.custom_minimum_size = Vector2(0, 38)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	root_col.add_child(hdr)

	_book_signboard = Control.new()
	_book_signboard.name = "RosterWallSignboard"
	_book_signboard.custom_minimum_size = Vector2(360, 38)
	_book_signboard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book_signboard.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_book_signboard.draw.connect(func():
		RosterWall.draw_inscription_signboard(_book_signboard, _selected_item, _book_match_count, _equip_targets.size()))
	hdr.add_child(_book_signboard)

	_book_search = LineEdit.new()
	_book_search.name = "RosterBookSearch"
	_book_search.placeholder_text = GameText.forge_ui("forge_anvil.search_placeholder")
	_book_search.custom_minimum_size = Vector2(186, 28)
	_book_search.clear_button_enabled = true
	Typography.apply(_book_search, &"caption", 12)
	_book_search.add_theme_color_override("font_color", Color("fbf0d6"))
	_book_search.add_theme_color_override("font_placeholder_color", Color("968068"))
	var sbox := UI.flat_box({
		"bg_color": Color("150d08"),
		"corner_radius": 2,
		"content_margin_left": 10.0,
		"content_margin_right": 8.0,
		"content_margin_top": 3.0,
		"content_margin_bottom": 3.0,
	})
	_book_search.add_theme_stylebox_override("normal", sbox)
	_book_search.add_theme_stylebox_override("focus", sbox)
	_book_search.draw.connect(func():
		var ss := _book_search.size
		_book_search.draw_rect(Rect2(2.0, 0.0, ss.x - 4.0, 1.5), Color("c99c4a", 0.42 if _book_search.has_focus() else 0.24))
		_book_search.draw_rect(Rect2(2.0, ss.y - 1.5, ss.x - 4.0, 1.5), Color("c99c4a", 0.30 if _book_search.has_focus() else 0.16)))
	_book_search.text_changed.connect(func(txt: String):
		_book_query = txt.strip_edges().to_lower()
		_rebuild_roster_book_grid())
	_book_search.text_submitted.connect(func(_txt: String):
		if _selected_item.is_empty():
			return
		var owner_id := String(_selected_item.get("owner", ""))
		var owner_locked := bool(_selected_item.get("owner_locked", false))
		var matches := _filtered_targets(_book_squad, _book_job, _book_query)
		if matches.size() == 1:
			var t: Dictionary = matches[0]
			var tid := String(t.id)
			var is_mine := (tid == owner_id)
			var locked := bool(t.locked) or (owner_locked and not is_mine)
			if not locked:
				equip_toggled.emit(int(_selected_item.uid), "" if is_mine else tid)
				close_roster_book())
	hdr.add_child(_book_search)

	var close_b := Button.new()
	close_b.name = "CloseRosterBookButton"
	close_b.custom_minimum_size = Vector2(30, 30)
	prep_hit_button(close_b)
	close_b.draw.connect(func():
		var c := close_b.size * 0.5
		var hov := close_b.is_hovered()
		close_b.draw_circle(c, 13.0, Color("4a2e1d") if hov else Color("301e14"))
		close_b.draw_arc(c, 12.5, 0.0, TAU, 20, Color("d4a44a", 0.85 if hov else 0.48), 1.5, true)
		var xc := Color("fff2d4") if hov else Color("d6b888")
		close_b.draw_line(c + Vector2(-4.5, -4.5), c + Vector2(4.5, 4.5), xc, 1.8)
		close_b.draw_line(c + Vector2(4.5, -4.5), c + Vector2(-4.5, 4.5), xc, 1.8))
	close_b.pressed.connect(func(): close_roster_book())
	hdr.add_child(close_b)

	var fbar := HBoxContainer.new()
	fbar.custom_minimum_size = Vector2(0, 30)
	fbar.alignment = BoxContainer.ALIGNMENT_CENTER
	fbar.add_theme_constant_override("separation", 6)
	root_col.add_child(fbar)

	for sp in [["all", GameText.forge_ui("forge_anvil.filter_all"), 48], ["active", GameText.forge_ui("forge_anvil.filter_active"), 48], ["team0", Glossary.team_name(0), 62], ["team1", Glossary.team_name(1), 62], ["free", GameText.forge_ui("forge_anvil.filter_unequipped"), 48]]:
		var sk: String = sp[0]
		var slbl: String = String(sp[1])
		var sb := Button.new()
		sb.name = "BookSquad_" + sk
		sb.custom_minimum_size = Vector2(float(sp[2]), 26)
		prep_hit_button(sb)
		var cap_s := sk
		var cap_l := slbl
		sb.draw.connect(func(): RosterWall.draw_squad_tag(sb, cap_s, cap_l, _book_squad == cap_s))
		sb.pressed.connect(func():
			_book_squad = cap_s
			sound_requested.emit("focus_tick")
			_rebuild_roster_book_grid())
		fbar.add_child(sb)
		_book_squad_btns[sk] = sb

	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fbar.add_child(fsp)

	var all_job_b := Button.new()
	all_job_b.name = "BookJob_all"
	all_job_b.custom_minimum_size = Vector2(48, 26)
	prep_hit_button(all_job_b)
	all_job_b.draw.connect(func(): RosterWall.draw_job_tag(all_job_b, "", GameText.forge_ui("forge_anvil.filter_all_jobs"), _book_job == ""))
	all_job_b.pressed.connect(func():
		_book_job = ""
		sound_requested.emit("focus_tick")
		_rebuild_roster_book_grid())
	fbar.add_child(all_job_b)
	_book_job_btns[""] = all_job_b

	for jid: String in Glossary.JOB_ORDER:
		var jlbl := Glossary.job_name(jid)
		var jb := Button.new()
		jb.name = "BookJob_" + jid
		jb.custom_minimum_size = Vector2(56, 26)
		prep_hit_button(jb)
		var cap_j := jid
		var cap_jl := jlbl
		jb.draw.connect(func(): RosterWall.draw_job_tag(jb, cap_j, cap_jl, _book_job == cap_j))
		jb.pressed.connect(func():
			_book_job = "" if _book_job == cap_j else cap_j
			sound_requested.emit("focus_tick")
			_rebuild_roster_book_grid())
		fbar.add_child(jb)
		_book_job_btns[jid] = jb

	var sc := ScrollContainer.new()
	sc.name = "RosterBookScroll"
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_col.add_child(sc)

	_book_grid = GridContainer.new()
	_book_grid.name = "RosterBookGrid"
	_book_grid.columns = 4
	_book_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book_grid.add_theme_constant_override("h_separation", 12)
	_book_grid.add_theme_constant_override("v_separation", 10)
	sc.add_child(_book_grid)


## ── 50 人智能排序与筛选 ────────────────────────────────────────────────────────
func _sorted_targets() -> Array:
	var owner_id := String(_selected_item.get("owner", ""))
	var list := _equip_targets.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_own := (String(a.id) == owner_id)
		var b_own := (String(b.id) == owner_id)
		if a_own != b_own:
			return a_own
		var ta := int(a.get("team", -1))
		var tb := int(b.get("team", -1))
		var ra := ta if ta >= 0 else 99
		var rb := tb if tb >= 0 else 99
		if ra != rb:
			return ra < rb
		var la := int(a.get("level", 1))
		var lb := int(b.get("level", 1))
		if la != lb:
			return la > lb
		return String(a.id) < String(b.id))
	return list


func _filtered_targets(squad_mode: String, job_filter: String, query: String) -> Array:
	var owner_id := String(_selected_item.get("owner", ""))
	var out: Array = []
	for t: Dictionary in _sorted_targets():
		var tid := String(t.id)
		var is_own := (tid == owner_id)
		var team_i := int(t.get("team", -1))
		var has_ins := int(t.get("inscription_uid", 0)) > 0
		match squad_mode:
			"active":
				if team_i < 0 and not is_own:
					continue
			"team0":
				if team_i != 0:
					continue
			"team1":
				if team_i != 1:
					continue
			"free":
				if has_ins and not is_own:
					continue
		if not job_filter.is_empty() and String(t.get("job", "")) != job_filter:
			continue
		if not query.is_empty():
			var hay := (String(t.get("name", "")) + " " + Glossary.job_name(String(t.get("job", ""))) + " " + String(t.get("inscription_label", ""))).to_lower()
			if not hay.contains(query):
				continue
		out.append(t)
	return out


func _rebuild_roster_book_grid() -> void:
	if _book_grid == null:
		return
	for k in _hover_t.keys():
		if String(k).begins_with("wall_"):
			_hover_t.erase(k)
	for c in _book_grid.get_children():
		_book_grid.remove_child(c)
		c.queue_free()
	if _selected_item.is_empty():
		return
	var owner_id := String(_selected_item.get("owner", ""))
	var cur_uid := int(_selected_item.uid)
	var owner_locked := bool(_selected_item.get("owner_locked", false))
	var matches := _filtered_targets(_book_squad, _book_job, _book_query)
	_book_match_count = matches.size()
	if _book_signboard != null:
		_book_signboard.queue_redraw()
	for sk in _book_squad_btns:
		(_book_squad_btns[sk] as Button).queue_redraw()
	for jk in _book_job_btns:
		(_book_job_btns[jk] as Button).queue_redraw()
	for t: Dictionary in matches:
		var tid := String(t.id)
		var is_mine := (tid == owner_id)
		var locked := bool(t.locked) or (owner_locked and not is_mine)
		var card := Button.new()
		card.name = "BookCrest_" + tid
		card.custom_minimum_size = Vector2(226, 98)
		card.disabled = locked
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prep_hit_button(card)
		var t_copy := t
		var hkey := "wall_%d" % card.get_instance_id()
		card.draw.connect(func():
			var drag_over := _drag_active and not locked and Rect2(card.global_position, card.size).has_point(get_global_mouse_position())
			var ht := 1.0 if (is_mine or drag_over) else float(_hover_t.get(hkey, 1.0 if (card.is_hovered() and not locked) else 0.0))
			RosterWall.draw_wall_plaque(card, t_copy, _selected_item, is_mine, locked, drag_over, ht))
		card.pressed.connect(func():
			equip_toggled.emit(cur_uid, "" if is_mine else tid)
			close_roster_book())
		_book_grid.add_child(card)


## ── 悬绳刀铭架（支持最高 50 枚刀铭 + 未装速筛）──────────────────────────────────
func _rebuild_rack_row(rack_cap: int) -> void:
	_selected_peg_ref = null
	for k in _hover_t.keys():
		if String(k).begins_with("peg_"):
			_hover_t.erase(k)
	for child in _rack_row.get_children():
		_rack_row.remove_child(child)
		child.queue_free()

	if _rack.size() <= 6 and _rack_filter != "all":
		_rack_filter = "all"
	if _rack_bar != null:
		_rack_bar.visible = (not _craft_mode) and _rack.size() > 6
		UI.set_copy(_rack_count_lbl, "%d / %d" % [_rack.size(), rack_cap])
		style_index_chip(_rack_filter_btn, _rack_filter == "idle")

	if _craft_mode:
		if not _rack.is_empty():
			var back_peg := Button.new()
			back_peg.name = "BackToRackPeg"
			back_peg.custom_minimum_size = Vector2(78, 152)
			prep_hit_button(back_peg)
			back_peg.draw.connect(func():
				var hov := back_peg.is_hovered()
				back_peg.draw_rect(Rect2(6, 22, back_peg.size.x - 12, 108), Color("422b1c") if hov else Color("2c1c12"))
				var fc := Typography.CAPTION
				if fc != null:
					var t := GameText.forge_ui("forge_anvil.back_to_rack")
					var tsz := Typography.text_size(fc, t, 12)
					Typography.draw_text(back_peg, fc, Vector2(roundf((back_peg.size.x - tsz.x) * 0.5), 80.0), t, 12, Color("f5dec0")))
			back_peg.gui_input.connect(func(ev: InputEvent): _handle_rack_wheel(ev, back_peg))
			back_peg.pressed.connect(func():
				sound_requested.emit("paper")
				craft_mode_toggled.emit(false))
			_rack_row.add_child(back_peg)
		for rec in _recipes:
			var rid := String(rec.id)
			var is_sel := (rid == _selected_recipe_id)
			var peg := _make_medallion_peg(String(rec.name), UIIcons.item_at(inscription_icon_id(rid), 48), Color(String(rec.get("accent", "a83928"))), 0, false, is_sel)
			peg.gui_input.connect(func(ev: InputEvent): _handle_rack_wheel(ev, peg))
			peg.pressed.connect(func():
				sound_requested.emit("anvil_tink")
				recipe_selected.emit(rid))
			_rack_row.add_child(peg)
			if is_sel:
				_selected_peg_ref = peg
	else:
		for item in _rack:
			var uid := int(item.uid)
			var is_eq := not String(item.get("owner", "")).is_empty()
			if _rack_filter == "idle" and is_eq and uid != _selected_uid:
				continue
			var is_sel := (uid == _selected_uid)
			var icon_t: Texture2D = UIIcons.item_at(inscription_icon_id(String(item.get("kind", "ironwall"))), 48)
			var peg := _make_medallion_peg(String(item.name), icon_t, Color(String(item.get("accent", "a83928"))), int(item.tier), is_eq, is_sel)
			peg.gui_input.connect(func(ev: InputEvent): _on_peg_gui_input(ev, uid, icon_t, peg))
			_rack_row.add_child(peg)
			if is_sel:
				_selected_peg_ref = peg
		# Trailing Brass "+" Forging Stamp Peg
		var add_peg := Button.new()
		add_peg.name = "ForgeNewStampPeg"
		add_peg.custom_minimum_size = Vector2(104, 152)
		add_peg.disabled = _rack.size() >= rack_cap
		prep_hit_button(add_peg)
		add_peg.draw.connect(func():
			var w := add_peg.size.x
			var hov := add_peg.is_hovered() and not add_peg.disabled
			if hov:
				ShopCraftChrome.draw_soft_glow(add_peg, Vector2(w * 0.5, 76.0), 42.0, Color(0.96, 0.58, 0.24, 0.30))
			var cc := Color("f2ce78") if hov else (Color("c9a252", 0.85) if not add_peg.disabled else Color("6b5a49", 0.45))
			add_peg.draw_line(Vector2(w * 0.5, 0.0), Vector2(w * 0.5, 34.0), Color("8a6a3d", 0.70), 2.0)
			add_peg.draw_circle(Vector2(w * 0.5, 6.0), 3.0, Color("d4a44a"))
			var pr := Rect2(12.0, 34.0 - (3.0 if hov else 0.0), w - 24.0, 86.0)
			add_peg.draw_rect(Rect2(pr.position + Vector2(0, 4), pr.size), Color(0.04, 0.02, 0.01, 0.42))
			add_peg.draw_rect(pr, Color("382518") if hov else Color("291b12"))
			add_peg.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 2.0), Color("d4a44a", 0.65 if hov else 0.30))
			add_peg.draw_rect(Rect2(w * 0.5 - 11.0, pr.position.y + 30.0, 22.0, 3.0), cc)
			add_peg.draw_rect(Rect2(w * 0.5 - 1.5, pr.position.y + 20.5, 3.0, 22.0), cc)
			var fc := Typography.CAPTION
			if fc != null:
				var t := Glossary.verb("inscribe") if not add_peg.disabled else GameText.forge_ui("forge_craft_chrome.draw.t_2")
				var tsz := Typography.text_size(fc, t, 11)
				Typography.draw_text(add_peg, fc, Vector2(roundf((w - tsz.x) * 0.5), pr.end.y - 10.0), t, 11, cc))
		add_peg.gui_input.connect(func(ev: InputEvent): _handle_rack_wheel(ev, add_peg))
		add_peg.pressed.connect(func():
			sound_requested.emit("paper")
			craft_mode_toggled.emit(true))
		_rack_row.add_child(add_peg)
	call_deferred("_ensure_selected_peg_visible")


func _sync_rack_scroll_range() -> int:
	if _rack_scroll == null or _rack_row == null:
		return 0
	var content_w: float = _rack_row.get_combined_minimum_size().x
	var view_w: float = _rack_scroll.size.x
	var hbar := _rack_scroll.get_h_scroll_bar()
	if hbar != null and view_w > 0.0:
		hbar.page = view_w
		hbar.max_value = maxf(view_w, content_w)
	return maxi(0, int(content_w - view_w))


func _handle_rack_wheel(ev: InputEvent, source: Control) -> bool:
	if _rack_scroll == null or _rack_row == null:
		return false
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var max_scroll := _sync_rack_scroll_range()
			if max_scroll <= 0:
				return false
			var delta_x := -118 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 118
			_rack_scroll.scroll_horizontal = clampi(_rack_scroll.scroll_horizontal + delta_x, 0, max_scroll)
			_sync_rack_scroll_arrows()
			source.accept_event()
			return true
	return false


func _handle_crest_wheel(ev: InputEvent, source: Control) -> bool:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and _rail_page > 0:
			_rail_page -= 1
			sound_requested.emit("focus_tick")
			_rebuild_crest_rail()
			source.accept_event()
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var total := _filtered_targets(_rail_filter, "", "").size()
			var max_p := maxi(0, (total - 1) / RAIL_PAGE_SIZE)
			if _rail_page < max_p:
				_rail_page += 1
				sound_requested.emit("focus_tick")
				_rebuild_crest_rail()
				source.accept_event()
				return true
	return false


func _ensure_selected_peg_visible() -> void:
	if _rack_scroll == null:
		return
	if _selected_peg_ref != null and is_instance_valid(_selected_peg_ref):
		var left_x := int(_selected_peg_ref.position.x)
		var right_x := left_x + int(_selected_peg_ref.size.x)
		var view_w := int(_rack_scroll.size.x)
		if view_w > 0:
			var cur := _rack_scroll.scroll_horizontal
			if left_x < cur:
				_rack_scroll.scroll_horizontal = maxi(0, left_x - 16)
			elif right_x > cur + view_w:
				_rack_scroll.scroll_horizontal = maxi(0, right_x - view_w + 16)
	_sync_rack_scroll_arrows()


func _sync_rack_scroll_arrows() -> void:
	if _rack_left_btn == null or _rack_right_btn == null or _rack_scroll == null or _rack_row == null:
		return
	var max_scroll := _sync_rack_scroll_range()
	if max_scroll <= 4:
		_rack_scroll.scroll_horizontal = 0
		_rack_left_btn.visible = false
		_rack_right_btn.visible = false
		return
	var cur := clampi(_rack_scroll.scroll_horizontal, 0, max_scroll)
	_rack_scroll.scroll_horizontal = cur
	_rack_left_btn.visible = cur > 4
	_rack_right_btn.visible = cur < max_scroll - 4


func _rebuild_craft_preview() -> void:
	if _craft_preview_row == null or _craft_preview_header == null:
		return
	for c in _craft_preview_row.get_children():
		_craft_preview_row.remove_child(c)
		c.queue_free()
	var show_prev := _craft_mode and not _selected_recipe.is_empty()
	_craft_preview_header.visible = show_prev
	_craft_preview_row.visible = show_prev
	if not show_prev:
		return
	var owned_n := int(_selected_recipe.get("owned_count", 0))
	var subtitle := String(_selected_recipe.get("subtitle", ""))
	var owned_txt := (GameText.forge_ui("forge_anvil.owned_count") % owned_n) if owned_n > 0 else GameText.forge_ui("forge_anvil.not_crafted_yet")
	UI.set_copy(_craft_preview_header, CopyFormat.join_meta([subtitle, owned_txt, GameText.forge_ui("forge_anvil.rack_total") % [_rack.size(), _rack_cap]]))
	var tiers: Array = _selected_recipe.get("tier_effects", [])
	if tiers.is_empty():
		tiers = [String(_selected_recipe.get("effect_text", ""))]
	var accent := Color(String(_selected_recipe.get("accent", "c9963a")))
	var stage_names := [
		GameText.forge_ui("forge_anvil.tier_1_stage"),
		GameText.forge_ui("forge_anvil.tier_2_stage"),
		GameText.forge_ui("forge_anvil.tier_3_stage"),
	]
	for i in mini(3, tiers.size()):
		var card := Control.new()
		card.name = "CraftTierCard_%d" % (i + 1)
		card.custom_minimum_size = Vector2(304, 82)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tier_idx := i
		var st_title: String = stage_names[i]
		var eff_txt := String(tiers[i])
		card.draw.connect(func():
			var w := card.size.x
			var h := card.size.y
			var r := Rect2(2.0, 5.0, w - 4.0, h - 8.0)
			card.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0.04, 0.02, 0.01, 0.45))
			card.draw_rect(r, Color("442d1e") if tier_idx == 0 else Color("342216"))
			card.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5 if tier_idx == 0 else 1.5), accent if tier_idx == 0 else Color("d6b272", 0.25 + float(tier_idx) * 0.14))
			for ri in range(3):
				var rc := Color("e6bd62") if ri <= tier_idx else Color(0.55, 0.45, 0.35, 0.28)
				card.draw_rect(Rect2(r.end.x - 36.0 + float(ri) * 9.0, r.position.y + 13.0, 5.5, 5.5), rc)
			var fc := Typography.CAPTION
			var fh := Typography.HEADING
			if fc != null:
				Typography.draw_text(card, fc, Vector2(r.position.x + 14.0, r.position.y + 20.0), st_title, 11, Color("f4d48e") if tier_idx == 0 else Color("cbb48e"))
			if fh != null:
				var esz := Typography.text_size(fh, eff_txt, 13)
				Typography.draw_text(card, fh, Vector2(roundf((w - esz.x) * 0.5), r.position.y + 52.0), eff_txt, 13, Color("fbf0d6") if tier_idx == 0 else Color("9de899")))
		_craft_preview_row.add_child(card)


func _make_medallion_peg(title: String, icon_t: Texture2D, accent: Color, tier: int, equipped: bool, is_sel: bool) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(108, 152)
	prep_hit_button(btn)
	var hkey := "peg_%d" % btn.get_instance_id()
	btn.draw.connect(func():
		var w := btn.size.x
		var hov := btn.is_hovered()
		var ht := 1.0 if is_sel else float(_hover_t.get(hkey, 1.0 if hov else 0.0))
		btn.draw_line(Vector2(w * 0.5, 0.0), Vector2(w * 0.5, 40.0), Color("a83928") if (is_sel or equipped) else Color("856749"), 2.2)
		btn.draw_circle(Vector2(w * 0.5, 6.0), 3.0, Color("d4a44a"))
		if ht > 0.02:
			ShopCraftChrome.draw_soft_glow(btn, Vector2(w * 0.5, 72.0), 46.0, Color(accent.r, accent.g, accent.b, lerpf(0.0, 0.42 if is_sel else 0.22, ht)))
		var lift := 4.0 * ht
		var pr := Rect2(12.0, 34.0 - lift, w - 24.0, 86.0)
		btn.draw_rect(Rect2(pr.position + Vector2(0, 4), pr.size), Color(0.04, 0.02, 0.01, 0.50))
		btn.draw_rect(pr, Color("f6eedc") if is_sel else Color("2b1d14"))
		if is_sel:
			btn.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 3.0), accent)
		else:
			btn.draw_rect(Rect2(pr.position.x, pr.end.y - 2.0, pr.size.x, 2.0), Color("8c6848", 0.35))
		if icon_t != null:
			btn.draw_texture_rect(icon_t, Rect2(roundf((w - 48.0) * 0.5), roundf(pr.position.y + 10.0), 48.0, 48.0), false)
		if tier > 0:
			for ti in range(3):
				var rc := Color("d4a44a") if ti < tier else Color(0.55, 0.45, 0.35, 0.30)
				btn.draw_rect(Rect2(pr.position.x + 7.0 + float(ti) * 7.0, pr.position.y + 7.0, 4.5, 4.5), rc)
		if equipped:
			var sc := Vector2(pr.end.x - 11.0, pr.position.y + 11.0)
			btn.draw_circle(sc, 8.5, Color("b23828"))
			var fc0 := Typography.CAPTION
			if fc0 != null:
				var eq_t := GameText.forge_ui("forge_page.fill_inscription_rack_mode_3")
				var esz := Typography.text_size(fc0, eq_t, 10)
				Typography.draw_text(btn, fc0, Vector2(roundf(sc.x - esz.x * 0.5), sc.y + 3.5), eq_t, 10, Color("fbf0da"))
		var fc := Typography.CAPTION
		if fc != null:
			var nsz := Typography.text_size(fc, title, 11)
			Typography.draw_text(btn, fc, Vector2(roundf((w - nsz.x) * 0.5), pr.end.y - 9.0), title, 11, UI.INK if is_sel else Color("efe2c9")))
	return btn


## ── 底部点将槽与三行对齐木牌绘制 ───────────────────────────────────────────────
func _rebuild_crest_rail() -> void:
	for k in _hover_t.keys():
		if String(k).begins_with("crest_"):
			_hover_t.erase(k)
	for child in _crest_row.get_children():
		_crest_row.remove_child(child)
		child.queue_free()
	var show_rail := not _craft_mode and not _selected_item.is_empty()
	if _crest_header != null:
		_crest_header.visible = show_rail
	if not show_rail:
		if is_roster_book_open():
			close_roster_book()
		return
	var owner_id := String(_selected_item.get("owner", ""))
	var cur_uid := int(_selected_item.uid)
	var owner_locked := bool(_selected_item.get("owner_locked", false))
	var total_roster := _equip_targets.size()
	var has_active := false
	for t: Dictionary in _equip_targets:
		if int(t.get("team", -1)) >= 0:
			has_active = true
			break
	if _rail_filter == "active" and not has_active:
		_rail_filter = "all"
	var filtered := _filtered_targets(_rail_filter, "", "")
	if filtered.is_empty() and total_roster > 0 and _rail_filter != "all":
		_rail_filter = "all"
		filtered = _filtered_targets("all", "", "")
	var page_count := maxi(1, ceili(float(filtered.size()) / float(RAIL_PAGE_SIZE)))
	_rail_page = clampi(_rail_page, 0, page_count - 1)
	var start_idx := _rail_page * RAIL_PAGE_SIZE
	var end_idx := mini(filtered.size(), start_idx + RAIL_PAGE_SIZE)

	for fk in _crest_filter_btns:
		var fb: Button = _crest_filter_btns[fk]
		if fk == "active":
			fb.visible = total_roster > 4 and has_active
		else:
			fb.visible = total_roster > 4 or fk == "all"
		style_index_chip(fb, fk == _rail_filter)
	if _crest_filter_btns.has("all"):
		UI.set_copy(_crest_filter_btns["all"], GameText.forge_ui("forge_anvil.filter_all_count") % total_roster)
	var need_paging := page_count > 1
	_crest_prev_btn.visible = need_paging
	_crest_prev_btn.disabled = _rail_page <= 0
	_crest_page_lbl.visible = need_paging
	UI.set_copy(_crest_page_lbl, "%d / %d" % [_rail_page + 1, page_count])
	_crest_next_btn.visible = need_paging
	_crest_next_btn.disabled = _rail_page >= page_count - 1
	style_index_chip(_crest_prev_btn, false)
	style_index_chip(_crest_next_btn, false)
	_roster_book_btn.visible = total_roster > RAIL_PAGE_SIZE
	UI.set_copy(_roster_book_btn, GameText.forge_ui("forge_anvil.roster_btn_count") % total_roster)
	style_index_chip(_roster_book_btn, is_roster_book_open(), true)

	for idx in range(start_idx, end_idx):
		var t: Dictionary = filtered[idx]
		var tid := String(t.id)
		var is_mine := (tid == owner_id)
		var locked := bool(t.locked) or (owner_locked and not is_mine)
		var card := Button.new()
		card.name = "Crest_" + tid
		card.custom_minimum_size = Vector2(154, 84)
		card.disabled = locked
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prep_hit_button(card)
		var t_copy := t
		card.gui_input.connect(func(ev: InputEvent): _handle_crest_wheel(ev, card))
		card.draw.connect(func(): _draw_crest_plaque(card, t_copy, is_mine, locked))
		card.pressed.connect(func(): equip_toggled.emit(cur_uid, "" if is_mine else tid))
		_crest_row.add_child(card)
	if is_roster_book_open():
		_rebuild_roster_book_grid()


func _draw_crest_plaque(btn: Button, target: Dictionary, is_mine: bool, locked: bool) -> void:
	var hov := btn.is_hovered() and not locked
	var drag_over := _drag_active and not locked and Rect2(btn.global_position, btn.size).has_point(get_global_mouse_position())
	var hkey := "crest_%d" % btn.get_instance_id()
	var ht := 1.0 if (is_mine or drag_over) else float(_hover_t.get(hkey, 1.0 if hov else 0.0))
	RosterWall.draw_tray_plaque(btn, target, is_mine, locked, drag_over, ht)


## ── 悬绳拖拽与铁砧/炭炉绘制 ────────────────────────────────────────────────────
func _on_peg_gui_input(ev: InputEvent, uid: int, icon_t: Texture2D, btn: Button) -> void:
	if _handle_rack_wheel(ev, btn):
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := ev as InputEventMouseButton
		if mb.pressed:
			_dragging_uid = uid
			_dragging_icon = icon_t
			_drag_origin = btn.global_position + mb.position - global_position
			_drag_pos = _drag_origin
			_drag_prev_x = _drag_origin.x
			_drag_tilt = 0.0
			_drag_active = false
		else:
			if _drag_active and _dragging_uid == uid:
				_finish_peg_drop(uid, btn.global_position + mb.position - global_position)
			else:
				sound_requested.emit("anvil_tink")
				inscription_selected.emit(uid)
			_dragging_uid = -1
			_drag_active = false
			_drag_tilt = 0.0
			_danger_flare = 0.90 if _salvage_armed else 0.0
			if _fx_layer != null:
				_fx_layer.queue_redraw()
	elif ev is InputEventMouseMotion and _dragging_uid == uid:
		var cur := btn.global_position + (ev as InputEventMouseMotion).position - global_position
		var dx := cur.x - _drag_prev_x
		_drag_prev_x = cur.x
		_drag_pos = cur
		if motion_enabled:
			_drag_tilt = clampf(lerpf(_drag_tilt, clampf(dx * 0.024, -0.28, 0.28), 0.35), -0.28, 0.28)
		if cur.distance_to(_drag_origin) > 10.0:
			_drag_active = true
			_danger_flare = 1.0 if Rect2(_hearth_btn.position, _hearth_btn.size).has_point(cur) else (0.90 if _salvage_armed else 0.0)
			for c in _crest_row.get_children():
				(c as Control).queue_redraw()
			if _fx_layer != null:
				_fx_layer.queue_redraw()


func _finish_peg_drop(uid: int, pos: Vector2) -> void:
	if Rect2(_hearth_btn.position, _hearth_btn.size).has_point(pos):
		if _selected_uid != uid:
			inscription_selected.emit(uid)
		salvage_pressed.emit()
		return
	for child in _crest_row.get_children():
		var btn := child as Button
		if btn == null or btn.disabled:
			continue
		var r := Rect2(btn.global_position - global_position, btn.size)
		if r.has_point(pos):
			var tid := btn.name.trim_prefix("Crest_")
			if _selected_uid != uid:
				inscription_selected.emit(uid)
			var cur_owner := ""
			for item in _rack:
				if int(item.get("uid", -1)) == uid:
					cur_owner = String(item.get("owner", ""))
					break
			if cur_owner != tid:
				equip_toggled.emit(uid, tid)
			return
	if _roster_book_btn != null and _roster_book_btn.visible:
		var br := Rect2(_roster_book_btn.global_position - global_position, _roster_book_btn.size)
		if br.has_point(pos):
			if _selected_uid != uid:
				inscription_selected.emit(uid)
			open_roster_book()
			return
	if Rect2(_anvil_btn.position, _anvil_btn.size).has_point(pos):
		if _selected_uid != uid:
			inscription_selected.emit(uid)
		elif _can_strike:
			anvil_struck.emit()
		return
	inscription_selected.emit(uid)


func _tick_table(dt: float) -> void:
	if _hammer_t > 0.0:
		_hammer_t = maxf(0.0, _hammer_t - dt * 4.2)
		_anvil_btn.queue_redraw()
	if absf(_drag_tilt) > 0.004:
		_drag_tilt = move_toward(_drag_tilt, 0.0, dt * 2.2)
	if _rack_row != null:
		for c in _rack_row.get_children():
			var b := c as Button
			if b != null:
				if step_hover_map(_hover_t, "peg_%d" % b.get_instance_id(), b.is_hovered(), dt):
					b.queue_redraw()
	if _crest_row != null and _crest_row.visible:
		for c in _crest_row.get_children():
			var b := c as Button
			if b != null and not b.disabled:
				if step_hover_map(_hover_t, "crest_%d" % b.get_instance_id(), b.is_hovered(), dt):
					b.queue_redraw()
	if _book_grid != null and is_roster_book_open():
		for c in _book_grid.get_children():
			var b := c as Button
			if b != null and not b.disabled:
				if step_hover_map(_hover_t, "wall_%d" % b.get_instance_id(), b.is_hovered(), dt):
					b.queue_redraw()


func _draw_anvil_overlay() -> void:
	var cx := _anvil_btn.size.x * 0.5
	var face_y := 54.0
	var hov := _anvil_btn.is_hovered()
	var icon_id := ""
	if _craft_mode and not _selected_recipe.is_empty():
		icon_id = inscription_icon_id(String(_selected_recipe.id))
	elif not _selected_item.is_empty():
		icon_id = inscription_icon_id(String(_selected_item.get("kind", "ironwall")))
	if not icon_id.is_empty():
		var glow_a := (0.48 if hov else 0.28) if _can_strike else 0.14
		ShopCraftChrome.draw_soft_glow(_anvil_btn, Vector2(cx, face_y), 58.0, Color(1.0, 0.52, 0.18, glow_a))
		var tex: Texture2D = UIIcons.item_at(icon_id, 50)
		if tex != null:
			_anvil_btn.draw_texture_rect(tex, Rect2(roundf(cx - 25.0), roundf(face_y - 33.0), 50.0, 50.0), false)
	var swing := 0.0
	if _hammer_t > 0.0:
		var p := 1.0 - _hammer_t
		if p < 0.22:
			swing = -sin((p / 0.22) * PI * 0.5) * 0.34
		else:
			swing = sin(((p - 0.22) / 0.78) * PI) * 1.18
	elif hov and _can_strike:
		swing = -0.10 + (sin(_clock * 4.0) * 0.04 if motion_enabled else 0.0)
	var pivot := Vector2(cx + 88.0, face_y + 18.0)
	var ang := -0.62 - swing * 0.92
	var handle_len := 44.0
	var head_pos := pivot + Vector2(cos(ang), sin(ang)) * handle_len
	_anvil_btn.draw_line(pivot, head_pos, Color("7a5030"), 6.0)
	_anvil_btn.draw_line(pivot, head_pos, Color("a67449"), 2.0)
	var perp := Vector2(-sin(ang), cos(ang)) * 16.0
	_anvil_btn.draw_line(head_pos - perp, head_pos + perp, Color("2e2d33"), 14.0)
	_anvil_btn.draw_line(head_pos - perp * 0.85, head_pos + perp * 0.85, Color("6c6e7a"), 5.0)
	var fh := Typography.HEADING
	if fh != null and not _strike_label.is_empty():
		var lsz := Typography.text_size(fh, _strike_label, 14)
		var col := Color("fff4cf") if (_can_strike and hov) else (Color("f2d699") if _can_strike else Color("8c847c"))
		Typography.draw_text(_anvil_btn, fh, Vector2(roundf(cx - lsz.x * 0.5), face_y + 42.0), _strike_label, 14, col)


func _draw_hearth_overlay() -> void:
	if not _hearth_btn.visible:
		return
	var w := _hearth_btn.size.x
	var h := _hearth_btn.size.y
	var hov := _hearth_btn.is_hovered()
	if _salvage_armed or (_can_salvage and hov):
		ShopCraftChrome.draw_soft_glow(_hearth_btn, Vector2(w * 0.5, h * 0.54), 68.0, Color(1.0, 0.34, 0.14, 0.42 if _salvage_armed else 0.22))
	var fh := Typography.HEADING
	if fh != null:
		var txt := GameText.forge_ui("forge_page.fill_inscription_rack_mode.salvage_btn_text") if _salvage_armed else Glossary.verb("salvage")
		var tsz := Typography.text_size(fh, txt, 13)
		var plate_w := maxf(tsz.x + 24.0, 68.0)
		var pr := Rect2(roundf((w - plate_w) * 0.5), h - 32.0, plate_w, 22.0)
		_hearth_btn.draw_rect(pr, Color(0.55, 0.14, 0.08, 0.90) if _salvage_armed else Color(0.08, 0.04, 0.02, 0.78 if _can_salvage else 0.52))
		_hearth_btn.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 1.5), Color("ff8c6b", 0.75) if _salvage_armed else Color("d4a468", 0.35 if _can_salvage else 0.15))
		var col := Color("fff2d8") if _salvage_armed else (Color("ffd8a8") if (_can_salvage and hov) else Color("e8c49c", 0.92 if _can_salvage else 0.45))
		Typography.draw_text(_hearth_btn, fh, Vector2(roundf((w - tsz.x) * 0.5), h - 17.0), txt, 13, col)


func _draw_quench_weather_badge() -> void:
	if not _quench_weather:
		return
	var w := _quench_badge.size.x
	ShopCraftChrome.draw_soft_glow(_quench_badge, Vector2(w * 0.5, 24.0), 54.0, Color(0.45, 0.76, 0.92, 0.26))
	var fc := Typography.CAPTION
	if fc != null:
		var t := CopyFormat.join_meta([GameText.forge_ui("forge_anvil.quench_weather_tag"), GameText.forge_ui("forge_anvil.quench_weather_bonus")])
		var tsz := Typography.text_size(fc, t, 11)
		var pw := maxf(tsz.x + 20.0, 148.0)
		var pr := Rect2(roundf((w - pw) * 0.5), 14.0, pw, 22.0)
		_quench_badge.draw_rect(Rect2(pr.position + Vector2(0, 2), pr.size), Color(0.04, 0.06, 0.08, 0.45))
		_quench_badge.draw_rect(pr, Color(0.08, 0.14, 0.19, 0.88))
		_quench_badge.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 1.5), Color("88c9e8", 0.72))
		Typography.draw_text(_quench_badge, fc, Vector2(roundf((w - tsz.x) * 0.5), 29.0), t, 11, Color("d4effc"))


func _draw_table_fx(canvas: Control) -> void:
	if _drag_active and _dragging_icon != null:
		ShopCraftChrome.draw_soft_glow(canvas, _drag_pos, 36.0, Color(1.0, 0.68, 0.28, 0.40))
		canvas.draw_set_transform(_drag_pos, _drag_tilt, Vector2.ONE)
		canvas.draw_texture_rect(_dragging_icon, Rect2(-24.0, -24.0, 48.0, 48.0), false)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
