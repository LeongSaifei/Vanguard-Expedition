@tool
class_name CampDockChrome
extends RefCounted
## Topbar chrome styling, sky-layer ordering, streetlamp/ground-light placement,
## and occasion badge mounting helpers extracted from CampDock.

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Calendar = preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
const AlmanacArt = preload("res://scripts/views/camp/almanac/almanac_art.gd")
const ProceduralBuildings = preload("res://scripts/views/camp/dock/camp_buildings_procedural.gd")
const DockLayout = preload("res://scripts/views/camp/dock/camp_dock_layout.gd")
const SkyRibbon = preload("res://scripts/views/shared/widgets/sky_hover_ribbon.gd")
const TopbarRibbons = preload("res://scripts/views/camp/dock/camp_topbar_ribbons.gd")
const ExpeditionCaption = preload("res://scripts/views/camp/dock/camp_expedition_caption.gd")


static func mount_sky_layers(host: Control) -> void:
	if not is_instance_valid(host.sky_chrome_layer):
		host.sky_chrome_layer = Control.new()
		host.sky_chrome_layer.name = "SkyChrome"
		host.sky_chrome_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.sky_chrome_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.sky_chrome_layer.draw.connect(host._draw_sky_chrome)
		host.add_child(host.sky_chrome_layer)
	host.move_child(host.sky_chrome_layer, host.get_child_count() - 1)
	var top_controls: Array[Node] = []
	for node_name in ["Bag", "Codex", "Expedition", "CampShortcut", "CampBadge", "Almanac", "CompactDock", "Save", "HideDock", "DockDrag", "Settings", "Quit"]:
		if host.has_node(node_name):
			top_controls.append(host.get_node(node_name))
	for entry in host.RESOURCES:
		var k := String(entry.key)
		if host.refs.has(k + "_icon") and is_instance_valid(host.refs[k + "_icon"]):
			top_controls.append(host.refs[k + "_icon"])
		if host.refs.has(k) and is_instance_valid(host.refs[k]):
			top_controls.append(host.refs[k])
	if is_instance_valid(host._system_menu_btn):
		top_controls.append(host._system_menu_btn)
	if is_instance_valid(host._materials_popup):
		top_controls.append(host._materials_popup)
	if is_instance_valid(host._system_popup):
		top_controls.append(host._system_popup)
	DockLayout.append_companion_top_controls(host, top_controls)
	if is_instance_valid(host._topbar_ribbons):
		top_controls.append(host._topbar_ribbons.expedition_ribbon)
	for ctrl in top_controls:
		host.move_child(ctrl, host.get_child_count() - 1)
	if not is_instance_valid(host.outer_rim_layer):
		host.outer_rim_layer = Control.new()
		host.outer_rim_layer.name = "OuterRim"
		host.outer_rim_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.outer_rim_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.outer_rim_layer.draw.connect(host._draw_outer_rim)
		host.add_child(host.outer_rim_layer)
	host.move_child(host.outer_rim_layer, host.get_child_count() - 1)


static func mount_streetlamps(host: Control) -> void:
	if host.foreground_scenery == null:
		return
	if host.foreground_scenery.has_node("TownLantern"):
		host.foreground_scenery.get_node("TownLantern").hide()
	if not is_instance_valid(host.streetlamps_layer):
		host.streetlamps_layer = Control.new()
		host.streetlamps_layer.name = "StreetLamps"
		host.streetlamps_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		host.streetlamps_layer.offset_left = host.RAIL
		host.streetlamps_layer.offset_top = 32.0
		host.streetlamps_layer.offset_right = -host.RAIL
		host.streetlamps_layer.offset_bottom = -1.0
		host.streetlamps_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.streetlamps_layer.clip_contents = true
		host.add_child(host.streetlamps_layer)
		if host.has_node("Atmosphere"):
			host.move_child(host.streetlamps_layer, host.get_node("Atmosphere").get_index())
	host.streetlamps.clear()
	host.streetlamp_pack = ProceduralBuildings.streetlamp_pack(maxi(1, host.headquarters_level))
	for i in host.STREETLAMP_SLOTS.size():
		var lamp := TextureRect.new()
		lamp.name = "StreetLamp%d" % i
		lamp.texture = host.streetlamp_pack.texture
		lamp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lamp.stretch_mode = TextureRect.STRETCH_SCALE
		lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lamp.set_meta("ground_light", Vector4(0.5, 0.94, 3.6, 1.15))
		lamp.set_meta("camp_streetlamp", true)
		lamp.set_meta("camp_shader_motion", true)
		var mat := ShaderMaterial.new()
		mat.shader = host.BUILDING_SHADER
		mat.set_shader_parameter("preserve_base_color", true)
		mat.set_shader_parameter("is_streetlamp", 1.0)
		mat.set_shader_parameter("use_procedural_roof", bool(host.streetlamp_pack.get("has_roof", false)))
		if host.streetlamp_pack.get("roof_mask") != null:
			mat.set_shader_parameter("roof_mask", host.streetlamp_pack.roof_mask)
		mat.set_shader_parameter("use_procedural_light", bool(host.streetlamp_pack.get("has_light", false)))
		if host.streetlamp_pack.get("light_mask") != null:
			mat.set_shader_parameter("light_mask", host.streetlamp_pack.light_mask)
		lamp.material = mat
		var shadow := ColorRect.new()
		shadow.name = "ContactShadow"
		shadow.show_behind_parent = true
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shadow.color = Color(0.14, 0.12, 0.10, 0.28)
		shadow.material = host.contact_shadow_material
		lamp.add_child(shadow)
		host.streetlamps_layer.add_child(lamp)
		host.streetlamps.append(lamp)


static func ensure_occasion_badge(host: Control) -> void:
	if is_instance_valid(host._occasion_pill) or not host.has_node("Almanac/Summary"):
		return
	var summary_row: HBoxContainer = host.get_node("Almanac/Summary")
	UI.set_spacing(summary_row, 6)
	if summary_row.has_node("WeatherIcon"):
		var wi: Control = summary_row.get_node("WeatherIcon")
		wi.custom_minimum_size = Vector2(16, 16)
		wi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		summary_row.move_child(wi, 0)
	if summary_row.has_node("Temperature"):
		var tl: Label = summary_row.get_node("Temperature")
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if summary_row.has_node("SeasonIcon"):
		summary_row.get_node("SeasonIcon").visible = false
	if summary_row.has_node("Forecast"):
		summary_row.get_node("Forecast").visible = false

	host._occasion_pill = PanelContainer.new()
	host._occasion_pill.name = "OccasionPill"
	host._occasion_pill.visible = false
	host._occasion_pill.mouse_filter = Control.MOUSE_FILTER_STOP if host._ritual_ready else Control.MOUSE_FILTER_IGNORE
	host._occasion_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host._occasion_pill_style = UI.sky_slip(Color(0.66, 0.24, 0.18, 0.24), Color.TRANSPARENT, 4)
	host._occasion_pill_style.set_border_width_all(0)
	host._occasion_pill_style.corner_detail = 4
	host._occasion_pill_style.content_margin_left = 5.0
	host._occasion_pill_style.content_margin_right = 6.0
	host._occasion_pill_style.content_margin_top = 1.0
	host._occasion_pill_style.content_margin_bottom = 1.0
	UI.set_panel_style(host._occasion_pill, host._occasion_pill_style)
	host._occasion_pill.gui_input.connect(func(event: InputEvent):
		if host._ritual_ready and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			host.close_ribbons()
			host.festival_ritual_jump_requested.emit()
			host._occasion_pill.accept_event())
	summary_row.add_child(host._occasion_pill)

	var pill_row := HBoxContainer.new()
	pill_row.name = "Row"
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(pill_row, 4)
	host._occasion_pill.add_child(pill_row)

	host._occasion_badge_icon = UI.icon_rect("", 14, &"light", true)
	host._occasion_badge_icon.name = "OccasionIcon"
	pill_row.add_child(host._occasion_badge_icon)

	host._occasion_badge_label = Label.new()
	host._occasion_badge_label.name = "OccasionName"
	host._occasion_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._occasion_badge_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host._occasion_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._occasion_badge_label.theme_type_variation = "CaptionLabel"
	UI.apply_sky_ink(host._occasion_badge_label, UI.SKY_INK, 11, 0.36, 0.72)
	pill_row.add_child(host._occasion_badge_label)


static func sync_occasion_badge(host: Control) -> void:
	ensure_occasion_badge(host)
	if not is_instance_valid(host._occasion_pill):
		return
	var occ_name := String(host.conditions.get("occasion_name", ""))
	var is_fest: bool = not String(host.active_festival_id).is_empty()
	var is_ev: bool = not String(host.active_event_id).is_empty()
	var show_badge: bool = (is_fest or is_ev) and not occ_name.is_empty()
	host._occasion_pill.visible = show_badge
	host._occasion_badge_icon.visible = show_badge
	host._occasion_badge_label.visible = show_badge
	if not show_badge:
		UI.set_copy(host._occasion_badge_label, "")
		return
	UI.set_copy(host._occasion_badge_label, occ_name)
	var occ_id: String = host.active_festival_id if is_fest else host.active_event_id
	host._occasion_badge_icon.texture = AlmanacArt.calendar_icon_texture(occ_id, 14)
	var spec: Dictionary = Calendar.festival_by_id(host.active_festival_id) if is_fest else Calendar.special_event_by_id(host.active_event_id)
	var tint := Color(String(spec.get("color", "b53a2a" if is_fest else "45648a")))
	var veil := tint.darkened(0.28 if is_fest else 0.32)
	veil.a = 0.24 if is_fest else 0.22
	host._occasion_pill_style.bg_color = veil
	UI.set_ink(host._occasion_badge_label, Color("f6efe0"))


static func ensure_extra_resources(host: Control) -> void:
	for entry in host.RESOURCES:
		var key := String(entry.key)
		var icon_key := String(key) + "_icon"
		if not (host.refs.has(key) and host.refs.has(icon_key)):
			var label := Label.new()
			label.name = key.capitalize()
			label.theme_type_variation = "CaptionLabel"
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			UI.apply_sky_ink(label, UI.SKY_INK, 12)
			label.set_meta("dock_ref", key)
			label.set_meta("game_ref", key)
			label.visible = host.BASE_RESOURCES.has(key)
			host.add_child(label)
			host.refs[key] = label
			var rect := UI.icon_rect(String(entry.icon), 16, &"light", false)
			rect.name = key.capitalize() + "Icon"
			rect.set_meta("dock_ref", icon_key)
			rect.set_meta("game_ref", icon_key)
			rect.visible = host.BASE_RESOURCES.has(key)
			host.add_child(rect)
			host.refs[icon_key] = rect
		for ctrl in [host.refs[key], host.refs[icon_key]]:
			if not ctrl.has_meta("_storehouse_wired"):
				ctrl.set_meta("_storehouse_wired", true)
				ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
				SkyRibbon.set_cursor_safe(ctrl, Control.CURSOR_POINTING_HAND)
				ctrl.mouse_entered.connect(func():
					host._resources_hovered = true
					host._sync_resource_colors()
					host._on_dock_hover_changed()
					host._open_materials_ribbon()
					host.queue_redraw())
				ctrl.mouse_exited.connect(func():
					var det := host.get_global_transform_with_canvas().determinant()
					if is_zero_approx(det) or not host.is_resource_strip_point(host.get_local_mouse_position()):
						host._resources_hovered = false
						host._sync_resource_colors()
						host.queue_redraw()
					host._schedule_ribbon_close_check()
					host._on_dock_hover_changed())
				ctrl.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
						host.close_ribbons()
						host.storehouse_requested.emit()
						ctrl.accept_event())
	ensure_topbar_ribbons(host)


static func ensure_topbar_ribbons(host: Control) -> void:
	if is_instance_valid(host._topbar_ribbons):
		return
	host._topbar_ribbons = TopbarRibbons.new()
	host._topbar_ribbons.name = "TopbarRibbons"
	host.add_child(host._topbar_ribbons)
	host._topbar_ribbons.setup(
		host,
		host.RESOURCES,
		host.BASE_RESOURCES,
		host.nav,
		host.refs,
		host.RIBBON_Y,
		host.RIBBON_HEIGHT,
		host.UTILITY_MARGIN_R,
		func() -> Rect2: return host._resource_strip_rect,
		func() -> Rect2: return host._utility_strip_rect,
		host.is_resource_strip_point,
		func() -> String: return host.active_page,
		func() -> float: return host._expedition_caption.right_edge()
	)
	host._topbar_ribbons.canopy_changed.connect(func(v: float):
		host._canopy_expand = v
		if is_instance_valid(host.sky_chrome_layer):
			host.sky_chrome_layer.queue_redraw())
	host._topbar_ribbons.storehouse_requested.connect(func(): host.storehouse_requested.emit())
	host._topbar_ribbons.storehouse_focus_requested.connect(func(mat_id: String): host.storehouse_focus_requested.emit(mat_id))
	host._topbar_ribbons.mute_toggle_requested.connect(func(): host.mute_toggle_requested.emit())
	host._topbar_ribbons.ambient_only_toggle_requested.connect(func(): host.ambient_only_toggle_requested.emit())
	host._topbar_ribbons.zen_mode_toggle_requested.connect(func(): host.zen_mode_toggle_requested.emit())
	host._topbar_ribbons.set_master_muted(host._master_muted)
	host._topbar_ribbons.set_ambient_only(host._ambient_only)
	host._topbar_ribbons.set_zen_mode(host.zen_mode)
	host._topbar_ribbons.expedition_team_requested.connect(host.expedition_team_requested.emit)
	host._topbar_ribbons.utility_visibility_changed.connect(func(active: bool): host._sync_utility_visibility(active))
	host._topbar_ribbons.chrome_dirty.connect(func():
		if host.zen_mode:
			DockLayout.sync_zen_chrome(host)
		elif is_instance_valid(host.sky_chrome_layer):
			host.sky_chrome_layer.queue_redraw())
	host._materials_popup = host._topbar_ribbons.materials_ribbon
	host._materials_rows = host._topbar_ribbons.materials_rows
	host._system_menu_btn = host._topbar_ribbons.system_menu_btn
	host._system_popup = host._topbar_ribbons.system_ribbon
	DockLayout.mount_companion_badge(host)


static func _sky_button(button: Button, size: int) -> void:
	UI.apply_sky_ink(button, Color("f4ead6"), size, 0.38, 0.78)
	button.add_theme_color_override("font_focus_color", Color("fff9ec"))
	button.add_theme_color_override("font_hover_color", Color("fff9ec"))
	button.add_theme_color_override("font_pressed_color", Color("ffe7b5"))
	button.add_theme_color_override("font_hover_pressed_color", Color("ffe7b5"))


static func bind_idle(host: Control, page: Control, shell: Control) -> void:
	var row := HBoxContainer.new()
	row.name = "IdleTeams"
	host.nav.expedition.get_parent().add_child(row)
	UI.set_spacing(row, 4)
	for team in page.idle_entries.size():
		var btn := Button.new()
		row.add_child(btn)
		btn.flat = true
		_sky_button(btn, 13)
		var enter := func() -> void:
			shell._navigate("expedition", "team", true)
			page.idle_requested.emit(team, "")
		btn.pressed.connect(func() -> void:
			if shell.modal.visible: return
			if shell.management_window.visible and shell.active_page == "expedition": enter.call()
			else: shell.facility_transition.scene(enter, shell, "expedition"))
	page.idle_changed.connect(func(team: int, caption: String) -> void:
		var btn: Button = row.get_child(team)
		if btn.text != caption:
			UI.set_copy(btn, caption)
			_place_idle.call_deferred(host))
	for team in page.idle_entries.size():
		if not page.idle_entries[team].is_empty(): page.show_idle_status(team, page.idle_entries[team])


static func _place_idle(host: Variant) -> void:
	if not is_instance_valid(host): return
	var tab: Control = host.nav.expedition
	var row := tab.get_parent().get_node_or_null("IdleTeams") as Control
	if row == null: return
	row.reset_size()
	var x := tab.position.x + tab.size.x + 6.0
	var edge := float(host._resource_strip_rect.position.x)
	row.position = Vector2(x, 3) if edge >= x + row.size.x else Vector2(roundf((host.size.x - row.size.x) * 0.5), 33)


static func arrange_center_tabs(host: Control) -> void:
	if not host.nav.has("codex") or not host.nav.has("expedition"):
		return
	var cx := roundf(host.size.x * 0.5)
	var tasks := host.nav.expedition.get_parent().get_node_or_null("StarterTasks") as Button
	var extra := 64.0 if tasks != null and tasks.visible else 0.0
	var rail_left: float = cx - host.TAB_WIDTH - extra * 0.5
	var top_tabs: Array[Button] = []
	if host.nav.has("bag") and is_instance_valid(host.nav.bag):
		top_tabs.append(host.nav.bag)
	top_tabs.append(host.nav.codex)
	top_tabs.append(host.nav.expedition)
	var seg_w: float = (host.TAB_WIDTH * 2.0 - 104.0) / float(top_tabs.size() - 1)
	for i in range(top_tabs.size()):
		var btn: Button = top_tabs[i]
		btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		var x0 := roundf(rail_left + seg_w * float(i))
		var is_map: bool = btn == host.nav.expedition
		var x1 := roundf(cx + host.TAB_WIDTH) if is_map else roundf(rail_left + seg_w * float(i + 1))
		if is_map and extra > 0:
			tasks.position = Vector2(x0, 4)
			tasks.size = Vector2(extra, 24)
			x0 += extra
			x1 += extra * 0.5
		var bw := x1 - x0
		btn.position = Vector2(x0, 4.0)
		btn.size = Vector2(bw, 24.0)
		var font := btn.get_theme_font("font")
		var px := btn.get_theme_font_size("font_size")
		var text_w := ceilf(UI.Typography.text_width(font, btn.text, px)) if font != null else 24.0
		var icon_gap := UI.Typography.inline_gap(px)
		var content_w := 14.0 + icon_gap + text_w
		var pad_x := maxf(4.0, floorf((bw - content_w) * 0.5))
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb := btn.get_theme_stylebox(st)
			if sb is StyleBoxEmpty:
				sb.content_margin_left = pad_x
				sb.content_margin_right = pad_x
				sb.content_margin_top = 0.0
				sb.content_margin_bottom = 0.0
		if is_map:
			host._expedition_caption.position.x = pad_x + 14.0 + icon_gap
			host._expedition_caption.arrange()
	_place_idle(host)


static func arrange_utility_strip(host: Control) -> void:
	var visible_btns: Array[Button] = []
	for b in [host.refs.get("compact_dock"), host._system_menu_btn]:
		if is_instance_valid(b):
			b.visible = true
			visible_btns.append(b)
	if visible_btns.is_empty():
		host._utility_strip_rect = Rect2()
		return
	var btn_sz: float = host.UTILITY_BTN_SIZE
	var total_w: float = float(visible_btns.size()) * btn_sz + float(maxi(0, visible_btns.size() - 1)) * host.UTILITY_GAP + host.UTILITY_PAD * 2.0
	var strip_h := btn_sz
	var sx := roundf(host.size.x - host.UTILITY_MARGIN_R - total_w)
	var sy := 4.0
	host._utility_strip_rect = Rect2(sx, sy, total_w, strip_h)
	var x: float = sx + host.UTILITY_PAD
	for b in visible_btns:
		b.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		b.custom_minimum_size = Vector2(btn_sz, btn_sz)
		b.position = Vector2(x, sy)
		b.size = Vector2(btn_sz, btn_sz)
		x += btn_sz + host.UTILITY_GAP
	var anchor_x: float = host._system_menu_btn.position.x if is_instance_valid(host._system_menu_btn) else sx
	for hidden_b in [host.refs.get("hide_dock"), host.refs.get("save"), host.nav.get("settings"), host.refs.get("quit")]:
		if is_instance_valid(hidden_b):
			hidden_b.visible = false
			hidden_b.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			hidden_b.position = Vector2(anchor_x, sy)
			hidden_b.size = Vector2(btn_sz, btn_sz)


static func arrange_top_left(host: Control) -> void:
	if not host.has_node("CampBadge") or not host.has_node("CampShortcut") or not host.has_node("Almanac"):
		return
	var badge_box: HBoxContainer = host.get_node("CampBadge")
	var caption: Label = badge_box.get_node("Caption")
	var level_node: Control = badge_box.get_node("Level")
	caption.visible = false
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caption.position = Vector2(0.0, roundf((host.TOP - caption.size.y) * 0.5))
	level_node.custom_minimum_size.y = 24.0
	badge_box.position = Vector2(8.0, 0.0)
	badge_box.size.y = host.TOP
	var lv_w := maxf(42.0, level_node.get_combined_minimum_size().x)
	var camp_w := clampf(lv_w + 10.0, 48.0, 82.0)
	var camp_btn: Button = host.get_node("CampShortcut")
	camp_btn.position = Vector2(5.0, 4.0)
	camp_btn.size = Vector2(camp_w, 24.0)
	host._camp_plaque_rect = Rect2(camp_btn.position, camp_btn.size)

	var almanac_btn: Button = host.get_node("Almanac")
	var temp_lbl: Label = almanac_btn.get_node("Summary/Temperature")
	var ax: float = host._camp_plaque_rect.end.x + 12.0
	var max_right: float = host.size.x * 0.5 - host.TAB_WIDTH - 8.0
	var avail_w := maxf(104.0, max_right - ax)
	var t_font := temp_lbl.get_theme_font("font")
	var t_size := temp_lbl.get_theme_font_size("font_size")
	var full_temp_w := ceilf(UI.Typography.text_width(t_font, host._climate_full_text if not host._climate_full_text.is_empty() else temp_lbl.text, t_size))
	var compact_temp_w := ceilf(UI.Typography.text_width(t_font, host._climate_compact_text if not host._climate_compact_text.is_empty() else temp_lbl.text, t_size))
	var base_chrome_w := 6.0 + 16.0 + 6.0 + 10.0
	var chosen_temp: String = host._climate_full_text if not host._climate_full_text.is_empty() else temp_lbl.text
	var chosen_temp_w := full_temp_w
	var occ_extra := 0.0

	if is_instance_valid(host._occasion_pill) and host._occasion_pill.visible and is_instance_valid(host._occasion_badge_label):
		var o_font: Font = host._occasion_badge_label.get_theme_font("font")
		var o_size: int = host._occasion_badge_label.get_theme_font_size("font_size")
		var occ_width := ceilf(UI.Typography.text_width(o_font, host._occasion_badge_label.text, o_size))
		occ_extra = 6.0 + 5.0 + 14.0 + 4.0 + 6.0 + occ_width
		if base_chrome_w + full_temp_w + occ_extra > avail_w:
			chosen_temp = host._climate_compact_text if not host._climate_compact_text.is_empty() else chosen_temp
			chosen_temp_w = compact_temp_w

	if not chosen_temp.is_empty():
		UI.set_copy(temp_lbl, chosen_temp)
	var ideal_w := base_chrome_w + chosen_temp_w + occ_extra
	var aw := clampf(ideal_w, 96.0, avail_w)
	almanac_btn.position = Vector2(ax, 4.0)
	almanac_btn.size = Vector2(aw, 24.0)
	host._almanac_plaque_rect = Rect2(almanac_btn.position, almanac_btn.size)


static func arrange_streetlamps(host: Control) -> void:
	if host.foreground_scenery == null or host.streetlamps.is_empty():
		return
	var fg_size: Vector2 = host.foreground_scenery.size
	if fg_size.x < 120.0 or fg_size.y < 40.0:
		return
	var canvas_sz := Vector2(host.streetlamp_pack.get("canvas_size", Vector2i(20, 44)))
	var gy := float(host.streetlamp_pack.get("ground_y", 41))
	var lamp_h := clampf(fg_size.y * 0.28, 30.0, 38.0)
	var fit := lamp_h / maxf(canvas_sz.y, 1.0)
	var lamp_size := (canvas_sz * fit).round()
	var ground_y := fg_size.y - 21.0
	var layer_origin_x: float = host.streetlamps_layer.position.x if is_instance_valid(host.streetlamps_layer) else 36.0
	var spans := [
		host._facility_visual_span("Roster", layer_origin_x),
		host._facility_visual_span("Forge", layer_origin_x),
		host._facility_visual_span("Camp", layer_origin_x),
		host._facility_visual_span("Achievements", layer_origin_x),
		host._facility_visual_span("Pvp", layer_origin_x),
	]
	var v_lamps: Array[Vector2] = []
	var fx_lamps: Array[Vector2] = []
	var lamp_to_fx: Vector2 = (host.streetlamps_layer.position - host.building_fx.position) if (is_instance_valid(host.streetlamps_layer) and is_instance_valid(host.building_fx)) else Vector2(0.0, 32.0)
	for i in host.streetlamps.size():
		var lamp: TextureRect = host.streetlamps[i]
		var fallback_x := fg_size.x * float(host.STREETLAMP_SLOTS[i])
		var anchor_x := fallback_x
		if i == 0:
			if spans[0].x > 0.0:
				anchor_x = clampf(spans[0].x - lamp_size.x * 0.85, 14.0, maxf(14.0, spans[0].x - 8.0))
		elif i >= 1 and i <= 4:
			var left_span: Vector2 = spans[i - 1]
			var right_span: Vector2 = spans[i]
			if left_span.y > 0.0 and right_span.x > left_span.y + 8.0:
				anchor_x = (left_span.y + right_span.x) * 0.5
		anchor_x = roundf(clampf(anchor_x, 12.0, fg_size.x - 12.0))
		lamp.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		lamp.size = lamp_size
		lamp.position = Vector2(anchor_x - lamp_size.x * 0.5, ground_y - gy * fit).round()
		if lamp.has_node("ContactShadow"):
			var sh: ColorRect = lamp.get_node("ContactShadow")
			sh.position = Vector2(lamp_size.x * 0.16, gy * fit - 1.0)
			sh.size = Vector2(lamp_size.x * 0.68, 3.0)
		var local_head := lamp.position + Vector2(lamp_size.x * 0.5, lamp_size.y * 0.25)
		v_lamps.append(local_head)
		fx_lamps.append(local_head + lamp_to_fx)
	if is_instance_valid(host.building_fx):
		host.building_fx.set_light_anchors(fx_lamps, host._plaque_fx_anchors())
	if is_instance_valid(host.villagers):
		host.villagers.set_lamp_positions(v_lamps)


static func update_ground_lights(host: Control) -> void:
	var lights := PackedVector4Array()
	var colors := PackedVector4Array()
	var sched_global := Calendar.night_schedule(host.current_minute, 0.5)
	var rvec: Vector4 = host.rare_weather_vec
	var ec_lamp := clampf(rvec.z * 0.95 + rvec.y * 0.35, 0.0, 1.0) if (absf(rvec.x - 1.0) < 0.25 and rvec.y > 0.15) else 0.0
	var night_env := maxf(smoothstep(0.30, 0.78, host.daylight.x), ec_lamp)
	for source in host.ground_light_sources:
		if not source.visible or not source.get_rect().has_area():
			continue
		var projection: Vector4 = source.get_meta("ground_light")
		var bounds: Rect2 = source.get_global_rect()
		var center := bounds.position + bounds.size * Vector2(projection.x, projection.y)
		var is_lamp := bool(source.get_meta("camp_streetlamp", false))
		var radius := bounds.size.x * projection.z
		var intensity := projection.w
		var rgb := Vector3(1.0, 0.74, 0.34)
		var live := 0.0
		if is_lamp:
			rgb = Vector3(1.0, 0.78, 0.36)
			live = maxf(float(sched_global.street_lamp), ec_lamp) * night_env
			radius = maxf(radius, 58.0)
		else:
			var fkey: String = host._source_facility_key(source)
			var s := Calendar.night_schedule(host.current_minute, float(host.FACILITY_STAGGER.get(fkey, 0.5)))
			var w_lit := maxf(float(s.window_lit), ec_lamp * 0.90)
			var p_lit := maxf(float(s.plaque_lamp), ec_lamp)
			var h_lit := float(s.forge_hearth)
			if fkey == "forge":
				var evening_fire := clampf(w_lit * 0.75 + p_lit * 0.25, 0.0, 1.0)
				rgb = Vector3(0.75, 0.20, 0.06).lerp(Vector3(1.0, 0.52, 0.16), smoothstep(0.16, 0.6, h_lit))
				live = lerpf(0.24 * p_lit, 1.0, evening_fire) * night_env
				radius *= lerpf(0.58, 1.0, evening_fire)
			else:
				var full_mix := maxf(w_lit, 0.28 * p_lit)
				rgb = Vector3(1.0, 0.76, 0.36)
				live = full_mix * night_env
				radius *= lerpf(0.55, 1.0, w_lit)
		lights.append(Vector4(center.x, center.y + 3.0, radius, intensity))
		colors.append(Vector4(rgb.x, rgb.y, rgb.z, live))
	var count := mini(lights.size(), 16)
	lights.resize(16)
	colors.resize(16)
	for receiver in host.ground_light_receivers:
		if receiver.material is ShaderMaterial:
			receiver.material.set_shader_parameter("light_count", count)
			receiver.material.set_shader_parameter("ground_lights", lights)
			receiver.material.set_shader_parameter("ground_light_colors", colors)


static func arrange_resources(host: Control) -> void:
	_place_idle.call_deferred(host)
	var right_anchor: float = host._utility_strip_rect.position.x - 14.0 if host._utility_strip_rect.has_area() else (host.size.x - 14.0)
	var min_left: float = host.size.x * 0.5 + host.TAB_WIDTH + 8.0
	var available := maxf(96.0, minf(360.0, right_anchor - min_left))
	var compact := available < 160.0
	var font_sz := 11 if compact else 12
	var icon_gap := UI.Typography.inline_gap(font_sz)
	var item_pad := UI.Typography.field_gap(font_sz)
	var rows: Array = [[]]
	var widths: Array[float] = [0.0]
	for entry in host.RESOURCES:
		var key := String(entry.key)
		if not host.BASE_RESOURCES.has(key):
			continue
		var label: Label = host.refs[key]
		var rect: TextureRect = host.refs[key + "_icon"]
		if not label.visible:
			continue
		label.add_theme_font_size_override("font_size", font_sz)
		UI.Typography.fit_label_icon(rect, label)
		var text_width := ceilf(UI.Typography.text_width(label.get_theme_font("font"), label.text, font_sz))
		var width := font_sz + icon_gap + text_width + item_pad
		if widths[-1] + width > available and not rows[-1].is_empty():
			rows.append([])
			widths.append(0.0)
		rows[-1].append({"label": label, "icon": rect, "width": width, "text_width": text_width})
		widths[-1] += width
	host.resource_width = float(widths.max())
	host.resource_dividers.clear()
	var strip_top := 0.0 if rows.size() > 1 else 4.0
	var strip_h: float = host.TOP if rows.size() > 1 else 24.0
	var visual_left := 1e9
	var visual_right := -1e9
	for row_index in rows.size():
		var row_items: Array = rows[row_index]
		var trimmed_w := maxf(0.0, widths[row_index] - (item_pad if not row_items.is_empty() else 0.0))
		var left: float = maxf(min_left, right_anchor - trimmed_w - 4.0)
		var height := strip_h / rows.size()
		var center_y := strip_top + height * (row_index + 0.5)
		for item in row_items:
			var label: Label = item.label
			var rect: TextureRect = item.icon
			rect.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			rect.position = Vector2(left, clampf(center_y - font_sz * 0.5, 0.0, host.TOP - font_sz))
			rect.size = Vector2.ONE * font_sz
			SkyRibbon.set_cursor_safe(rect, Control.CURSOR_POINTING_HAND)
			label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			label.mouse_filter = Control.MOUSE_FILTER_STOP
			SkyRibbon.set_cursor_safe(label, Control.CURSOR_POINTING_HAND)
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var lbl_h := maxf(height, label.get_combined_minimum_size().y)
			label.position = Vector2(left + font_sz + icon_gap, center_y - lbl_h * 0.5)
			label.size = Vector2(item.text_width, lbl_h)
			visual_left = minf(visual_left, rect.position.x)
			visual_right = maxf(visual_right, label.position.x + label.size.x)
			left += item.width
	if visual_right > visual_left:
		host._resource_strip_rect = Rect2(maxf(min_left, visual_left - 5.0), strip_top, (visual_right - maxf(min_left, visual_left - 5.0)) + 6.0, strip_h)
	else:
		host._resource_strip_rect = Rect2()
	host._sync_resource_colors()


static func _style_tab(button: Button) -> void:
	_sky_button(button, 12)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.expand_icon = true
	button.add_theme_constant_override("h_separation", UI.Typography.inline_gap(12))
	button.add_theme_constant_override("icon_max_width", 14)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	UI.set_icon_surface(button, &"dark")
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 8.0
		pad.content_margin_right = 8.0
		button.add_theme_stylebox_override(st, pad)


# One source pixel per logical pixel, matching the small atlas icons on the dock.
static func _journey_icon(rows: Array[String]) -> Texture2D:
	var colors := {"#": "35272b", "w": "885232", "g": "d59748", "y": "ffda83",
		"p": "fff1c9", "s": "d9b982", "i": "74513b", "r": "ad382c", "h": "fa7550"}
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var pixel := rows[y][x]
			if colors.has(pixel): image.set_pixel(x, y, Color(colors[pixel]))
	return ImageTexture.create_from_image(image)


static func style_journey(tasks: Button, hint: Button) -> void:
	_style_tab(tasks)
	tasks.icon = _journey_icon([
		"..##########..",
		".#gyyyyyyyyg#.",
		"#w##########w#",
		"..#ppppppps#..",
		"..#piiiiips#..",
		"..#ppppppps#..",
		"..#piiiprrr#..",
		"..#ppppprhr#..",
		"..#piiiprrr#..",
		"..#ppppppps#..",
		"..#ssssssss#..",
		"#w##########w#",
		".#gyyyyyyyyg#.",
		"..##########.."])
	hint.icon = _journey_icon([
		"...#............",
		"..#y#...........",
		"..#g########....",
		"..#w#hhrrrrh##..",
		"..#w#rrryrrrr#..",
		"..#w#rrhhhrr#...",
		"..#w#####rrrh#..",
		"..#w#....#####..",
		".##########.....",
		"#gyyyyyyyyg#....",
		"#wwggggggggw#...",
		".###########....",
		"..#w#...........",
		"..#w#...........",
		".#ggw#..........",
		"######.........."])
	hint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sky_button(hint, 12)
	hint.add_theme_constant_override("h_separation", 6)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var hot: bool = state != "normal"
		var slip := UI.sky_slip(Color("382819ed") if hot else Color("191a20d9"),
			Color("fbd185") if hot else Color("c6a36c"), 4, 9, 4)
		slip.content_margin_right = 22
		hint.add_theme_stylebox_override(state, slip)


static func style_chrome(host: Control) -> void:
	var chrome_btns: Array = [host.nav.expedition, host.nav.codex]
	if host.nav.has("bag"):
		chrome_btns.append(host.nav.bag)
	for button in chrome_btns:
		_style_tab(button)
	host._expedition_caption = ExpeditionCaption.new()
	host._expedition_caption.setup(host.nav.expedition)
	for entry in host.RESOURCES:
		var icon_key := String(entry.key) + "_icon"
		if host.refs.has(icon_key) and is_instance_valid(host.refs[icon_key]):
			UI.set_icon_surface(host.refs[icon_key], &"dark_color")
	for plaque_btn in [host.refs.camp_shortcut, host.nav.almanac]:
		for state in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
			plaque_btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		plaque_btn.add_theme_stylebox_override("focus", UI.ornament("00000000", "d9a95c", 4, "focus"))
		plaque_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if host.has_node("CampBadge/Caption"):
		UI.apply_sky_ink(host.get_node("CampBadge/Caption"), Color("f2ead9"), -1, 0.36, 0.72)
	if host.has_node("CampBadge/Level") and host.get_node("CampBadge/Level").has_method("set_sky_mode"):
		host.get_node("CampBadge/Level").set_sky_mode(true)
	for lbl_path in ["Almanac/Summary/Temperature", "Almanac/Summary/Forecast"]:
		if host.has_node(lbl_path):
			UI.apply_sky_ink(host.get_node(lbl_path), UI.SKY_INK, -1, 0.36, 0.72)
	var util_hov: StyleBoxFlat = host._make_sky_slip_box(Color(0.07, 0.065, 0.06, 0.42), Color(1.0, 0.96, 0.88, 0.24), 4)
	var util_prs: StyleBoxFlat = host._make_sky_slip_box(Color(0.05, 0.045, 0.04, 0.56), Color(1.0, 0.96, 0.88, 0.28), 4)
	for button in [host.refs.compact_dock, host._system_menu_btn, host.refs.save, host.refs.hide_dock, host.refs.dock_drag, host.nav.settings, host.refs.quit]:
		if not is_instance_valid(button):
			continue
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", util_hov)
		for state in ["pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, util_prs)
		button.add_theme_stylebox_override("focus", UI.ornament("00000000", "d9a95c", 2, "focus"))
		button.add_theme_constant_override("icon_max_width", 16)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		UI.set_icon_surface(button, &"dark_color")
