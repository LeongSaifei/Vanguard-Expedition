extends RefCounted
## Sky chrome drawing, outer rim rendering, and headquarters procedural facility placement helpers for CampDock.

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const TAB_WIDTH := 116.0
const ProceduralBuildings = preload("res://scripts/views/camp/dock/camp_buildings_procedural.gd")
const ProceduralFacilities = preload("res://scripts/views/camp/dock/camp_facilities_procedural.gd")
const CampForageLayer = preload("res://scripts/views/camp/dock/camp_forage_layer.gd")
const CampCompanionBadge = preload("res://scripts/views/camp/neighbors/camp_companion_badge.gd")
const GameText = preload("res://scripts/contracts/game_text.gd")


static func mount_forage_layer(host: Control) -> CampForageLayer:
	var layer := CampForageLayer.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.offset_left = host.RAIL
	layer.offset_top = 0.0
	layer.offset_right = -host.RAIL
	layer.offset_bottom = -1.0
	layer.set_meta("camp_fx_motion", true)
	host.add_child(layer)
	if is_instance_valid(host.villagers):
		host.move_child(layer, host.villagers.get_index())
	elif host.has_node("Atmosphere"):
		host.move_child(layer, host.get_node("Atmosphere").get_index())
	layer.action_triggered.connect(func(action: String, payload: String): host.forage_requested.emit(action, payload))
	layer.audio_cue_requested.connect(func(kind: String): host.scenery_audio_requested.emit(kind))
	layer.fish_caught_highlight.connect(func(fname: String, _rar: String): trigger_companion_whisper(host, "fish", fname))
	layer.fishing_state_changed.connect(func(active: bool):
		var along := false
		if is_instance_valid(host.villagers) and host.villagers.has_method("set_fishing_companion"):
			var p_in_v := Vector2(layer.pond_rect.position.x, layer.pond_rect.position.y + layer.pond_rect.size.y - 32.0)
			along = bool(host.villagers.set_fishing_companion(active, p_in_v))
		layer.spouse_along = active and along)
	return layer


static func mount_companion_badge(host: Control) -> void:
	if is_instance_valid(host.companion_badge):
		return
	var badge := CampCompanionBadge.new()
	host.add_child(badge)
	host.companion_badge = badge
	if is_instance_valid(host._topbar_ribbons):
		host._topbar_ribbons.bind_companion_badge(badge)
		host._topbar_ribbons.companion_action_requested.connect(func(verb: String):
			if is_instance_valid(host.companion_badge) and host.companion_badge.has_companion():
				host.companion_action_requested.emit(verb, String(host.companion_badge.npc_id)))


static func append_companion_top_controls(host: Control, top_controls: Array[Node]) -> void:
	if is_instance_valid(host.companion_badge):
		top_controls.append(host.companion_badge)
	if is_instance_valid(host._topbar_ribbons) and is_instance_valid(host._topbar_ribbons.companion_ribbon):
		top_controls.append(host._topbar_ribbons.companion_ribbon)


static func arrange_companion_badge(host: Control) -> void:
	if not is_instance_valid(host.companion_badge):
		return
	var badge: CampCompanionBadge = host.companion_badge
	if not badge.has_companion():
		badge.visible = false
		return
	var left_anchor: float = (host._almanac_plaque_rect.end.x if host._almanac_plaque_rect.has_area() else 180.0) + 11.0
	var center_left: float = roundf(host.size.x * 0.5 - TAB_WIDTH) - 8.0
	var avail := center_left - left_anchor
	if avail < 22.0:
		badge.visible = false
		return
	badge.compact_only = host.size.x <= 860.0 or avail < 68.0
	var bw := minf(avail, badge.preferred_width())
	badge.position = Vector2(roundf(left_anchor), 4.0)
	badge.size = Vector2(bw, 24.0)
	badge.visible = true
	badge.queue_redraw()


static func set_companion_state(host: Control, info: Dictionary) -> void:
	if not is_instance_valid(host.companion_badge):
		return
	var badge: CampCompanionBadge = host.companion_badge
	badge.apply_state(info)
	if is_instance_valid(host._topbar_ribbons):
		host._topbar_ribbons.update_companion_actions(badge.is_spouse, badge.spouse_gift_ready, badge.has_gift_fish)
	arrange_companion_badge(host)
	if is_instance_valid(host._topbar_ribbons):
		host._topbar_ribbons.arrange()


static func trigger_companion_whisper(host: Control, kind: String, extra := "") -> void:
	if not is_instance_valid(host.companion_badge):
		return
	var badge: CampCompanionBadge = host.companion_badge
	if not badge.has_companion():
		return
	var is_sp := badge.is_spouse
	var line := ""
	var heart := false
	match kind:
		"pat":
			line = GameText.camp_ui("camp_companion.whisper.spouse_pat" if is_sp else "camp_companion.whisper.friend_pat")
			heart = true
		"fish":
			line = GameText.camp_ui("camp_companion.whisper.spouse_fish" if is_sp else "camp_companion.whisper.friend_fish") % extra
			heart = true
		"victory":
			line = GameText.camp_ui("camp_companion.whisper.spouse_victory" if is_sp else "camp_companion.whisper.friend_victory")
			heart = is_sp
		"weather":
			line = GameText.camp_ui("camp_companion.whisper.spouse_weather" if is_sp else "camp_companion.whisper.friend_weather")
		"night":
			line = GameText.camp_ui("camp_companion.whisper.spouse_night" if is_sp else "camp_companion.whisper.friend_night")
			heart = is_sp
		_:
			line = extra
	if not line.is_empty():
		badge.show_whisper(line, heart)


static func present_forage(host: Control, snap: Dictionary) -> void:
	if not is_instance_valid(host.forage_layer) or snap.is_empty():
		return
	host.forage_layer.set_forage_snapshot(snap)
	var seq: int = int(snap.get("feedback_seq", 0))
	if seq > 0 and seq != int(host._last_forage_seq):
		host._last_forage_seq = seq
		var fb: Dictionary = snap.get("last_feedback", {})
		if not fb.is_empty():
			host.forage_layer.show_action_feedback(fb)


static func show_expedition_pulse(host: Control, text: String) -> void:
	var cleaned := text.strip_edges()
	if cleaned.is_empty():
		return
	host._expedition_pulse_text = cleaned
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless" or not host.is_inside_tree():
		host._expedition_pulse_alpha = 1.0
		if is_instance_valid(host.sky_chrome_layer):
			host.sky_chrome_layer.queue_redraw()
		return
	host._expedition_pulse_alpha = 0.0
	var tw := TweenSlots.restart_tween(host, &"expedition_pulse")
	tw.tween_method(func(v: float):
		host._expedition_pulse_alpha = v
		if is_instance_valid(host.sky_chrome_layer):
			host.sky_chrome_layer.queue_redraw(), 0.0, 1.0, 0.22)
	tw.tween_interval(1.85)
	tw.tween_method(func(v: float):
		host._expedition_pulse_alpha = v
		if is_instance_valid(host.sky_chrome_layer):
			host.sky_chrome_layer.queue_redraw(), 1.0, 0.0, 0.45)
	tw.tween_callback(func():
		host._expedition_pulse_text = ""
		host._expedition_pulse_alpha = 0.0)


static func sync_zen_chrome(host: Control) -> void:
	var zen: bool = bool(host.zen_mode)
	var ribbon_open: bool = is_instance_valid(host._topbar_ribbons) and host._topbar_ribbons.is_any_open()
	var top_hidden: bool = zen and not bool(host._zen_top_reveal) and not ribbon_open
	var top_alpha: float = 0.0 if top_hidden else 1.0
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		if host.nav.has(key) and is_instance_valid(host.nav[key]):
			host.nav[key].hover_only_plaque = zen
	var interactive_top: Array = [host.refs.get("camp_shortcut"), host.nav.get("almanac"), host.nav.get("bag"), host.nav.get("codex"), host.nav.get("expedition"), host.companion_badge]
	for ctrl in interactive_top:
		if ctrl is Control and is_instance_valid(ctrl):
			(ctrl as Control).modulate.a = top_alpha
			(ctrl as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE if top_hidden else Control.MOUSE_FILTER_STOP
	if is_instance_valid(host._occasion_pill):
		host._occasion_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE if top_hidden else (Control.MOUSE_FILTER_STOP if bool(host._ritual_ready) else Control.MOUSE_FILTER_IGNORE)
	for ctrl in [host.refs.get("gold"), host.refs.get("gold_icon"), host.refs.get("wood"), host.refs.get("wood_icon")]:
		if ctrl is Control and is_instance_valid(ctrl):
			(ctrl as Control).modulate.a = top_alpha
	if host.has_node("CampBadge"):
		(host.get_node("CampBadge") as Control).modulate.a = top_alpha
	if host.has_method("_sync_utility_visibility"):
		host._sync_utility_visibility(true)
	if is_instance_valid(host.sky_chrome_layer):
		host.sky_chrome_layer.queue_redraw()


static func is_any_topbar_control_hovered(host: Control) -> bool:
	for ctrl in [host.refs.get("camp_shortcut"), host.nav.get("almanac"), host.nav.get("bag"), host.nav.get("codex"), host.nav.get("expedition"), host.refs.get("compact_dock"), host._system_menu_btn]:
		if ctrl is Control and is_instance_valid(ctrl) and (ctrl as Control).is_hovered():
			return true
	return is_instance_valid(host.companion_badge) and bool(host.companion_badge.get("_hovered"))


static func has_foreground_hotspot_at(host: Control, local_pos: Vector2) -> bool:
	if local_pos.y < float(host.TOP):
		return false
	if is_instance_valid(host.forage_layer) and host.forage_layer.has_method("has_hotspot_at") and bool(host.forage_layer.has_hotspot_at(local_pos - host.forage_layer.position)):
		return true
	if is_instance_valid(host.villagers):
		var v_pos: Vector2 = local_pos - host.villagers.position
		if not String(host.villagers.pick_npc_at(v_pos)).is_empty():
			return true
		for c_raw: Variant in host.villagers.commuters:
			if c_raw is Dictionary:
				var c: Dictionary = c_raw
				if String(c.get("state", "inside")) == "inside" or float(c.get("alpha", 0.0)) < 0.5:
					continue
				if Vector2(float(c.x), float(c.y) - 5.0).distance_to(v_pos) < 14.0:
					return true
	return false


static func clear_zen_reveal(host: Control, respect_hover := false) -> void:
	if not bool(host._zen_top_reveal):
		return
	if respect_hover and is_any_topbar_control_hovered(host):
		return
	host._zen_top_reveal = false
	if bool(host.zen_mode):
		sync_zen_chrome(host)


static func is_zen_utility_dim(host: Control) -> bool:
	var pop_open: bool = is_instance_valid(host._system_popup) and host._system_popup.visible
	var ribbon_open: bool = is_instance_valid(host._topbar_ribbons) and host._topbar_ribbons.is_any_open()
	return bool(host.zen_mode) and not bool(host._zen_top_reveal) and not ribbon_open and not pop_open


static func sync_utility_visibility(host: Control, instant := false) -> void:
	var pop_open: bool = is_instance_valid(host._system_popup) and host._system_popup.visible
	var revealed: bool = bool(host._dock_hovered) or String(host.active_page) == "settings" or pop_open
	var target: float = 0.26 if is_zen_utility_dim(host) else (1.0 if revealed else 0.88)
	if host._utility_tween != null:
		host._utility_tween.kill()
		host._utility_tween = null
	if instant or not host.is_inside_tree() or Engine.is_editor_hint():
		set_utility_alpha(host, target)
		return
	host._utility_tween = TweenSlots.restart_tween(host, &"utility_tween")
	host._utility_tween.tween_method(host._set_utility_alpha, float(host._utility_alpha), target, 0.14 if revealed else 0.20).set_trans(Tween.TRANS_SINE)


static func set_utility_alpha(host: Control, value: float) -> void:
	host._utility_alpha = clampf(value, 0.0, 1.0)
	var pop_open: bool = is_instance_valid(host._system_popup) and host._system_popup.visible
	var base_alpha: float = 0.26 if is_zen_utility_dim(host) else float(host._utility_alpha)
	for btn in [host.refs.get("compact_dock"), host._system_menu_btn]:
		if is_instance_valid(btn):
			var bright: bool = btn.is_hovered() or (btn.has_focus() and UI.is_keyboard_focus_visible()) or (btn == host._system_menu_btn and (String(host.active_page) == "settings" or pop_open))
			btn.modulate = Color(1.0, 1.0, 1.0, 1.0 if bright else base_alpha)
	if is_instance_valid(host.sky_chrome_layer):
		host.sky_chrome_layer.queue_redraw()


static func on_facility_mouse_entered(host: Control) -> void:
	if is_instance_valid(host.villagers):
		host.villagers.set_hovered_npc("")
	if is_instance_valid(host.forage_layer) and host.forage_layer.has_method("clear_hover"):
		host.forage_layer.clear_hover()
	host._on_dock_hover_changed()


static func handle_dock_motion_input(host: Control) -> void:
	var det := host.get_global_transform_with_canvas().determinant()
	if is_zero_approx(det):
		return
	var local_pos := host.get_local_mouse_position()
	var in_dock := local_pos.x >= 0.0 and local_pos.x <= host.size.x and local_pos.y >= 0.0 and local_pos.y <= host.size.y
	if bool(host.zen_mode):
		var want_reveal := in_dock and local_pos.y < float(host.TOP) + 6.0
		if bool(host._zen_top_reveal) != want_reveal:
			host._zen_top_reveal = want_reveal
			sync_zen_chrome(host)
	if in_dock and local_pos.y >= float(host.TOP):
		host.brush_scenery_at(local_pos, false)


static func propagate_motion_enabled(host: Control, enabled: bool) -> void:
	if is_instance_valid(host.building_fx):
		host.building_fx.set_motion_enabled(enabled)
	if is_instance_valid(host.tactile_fx):
		host.tactile_fx.set_motion_enabled(enabled)
	if is_instance_valid(host.villagers):
		host.villagers.set_motion_enabled(enabled)
	if is_instance_valid(host.living_fx):
		host.living_fx.set_motion_enabled(enabled)
	if is_instance_valid(host.forage_layer):
		host.forage_layer.set_motion_enabled(enabled)
	if is_instance_valid(host.companion_badge):
		host.companion_badge.set_motion_enabled(enabled)


static func _draw_sky_hairline(host: Control, target: CanvasItem, x: float) -> void:
	target.draw_rect(Rect2(roundf(x), 11.0, 1.0, 10.0), Color(0.96, 0.92, 0.84, 0.26))


static func _draw_sky_chrome(host: Control) -> void:
	if host.refs.is_empty() or host.size.x < 1 or not is_instance_valid(host.sky_chrome_layer):
		return
	var target = host.sky_chrome_layer
	var w = host.size.x
	var dark = clampf(host.daylight.x, 0.0, 1.0)
	var ribbon_open: bool = is_instance_valid(host._topbar_ribbons) and host._topbar_ribbons.is_any_open()
	if bool(host.zen_mode) and not bool(host._zen_top_reveal) and not ribbon_open:
		_draw_expedition_pulse(host, target)
		return

	# 0. Seamless atmospheric sky canopy fade — smoothly deepens from 1 row (36px) to 2 rows (72px) on hover with zero split boxes!
	var exp_f = host._canopy_expand
	var veil_top = Color(0.04, 0.055, 0.085, lerpf(lerpf(0.46, 0.24, dark), lerpf(0.68, 0.44, dark), exp_f))
	var veil_mid = Color(0.04, 0.055, 0.085, lerpf(lerpf(0.20, 0.10, dark), lerpf(0.66, 0.42, dark), exp_f))
	var veil_row2 = Color(0.04, 0.055, 0.085, lerpf(0.0, lerpf(0.58, 0.34, dark), exp_f))
	var veil_clear := Color(0.04, 0.055, 0.085, 0.0)
	var y_mid = lerpf(20.0, 28.0, exp_f)
	var y_row2 = lerpf(36.0, 56.0, exp_f)
	var y_end = lerpf(36.0, 74.0, exp_f)
	target.draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, y_mid), Vector2(0, y_mid)]),
		PackedColorArray([veil_top, veil_top, veil_mid, veil_mid]))
	target.draw_polygon(
		PackedVector2Array([Vector2(0, y_mid), Vector2(w, y_mid), Vector2(w, y_row2), Vector2(0, y_row2)]),
		PackedColorArray([veil_mid, veil_mid, veil_row2, veil_row2]))
	if y_end > y_row2 + 0.5:
		target.draw_polygon(
			PackedVector2Array([Vector2(0, y_row2), Vector2(w, y_row2), Vector2(w, y_end), Vector2(0, y_end)]),
			PackedColorArray([veil_row2, veil_row2, veil_clear, veil_clear]))
	if ribbon_open and exp_f > 0.05 and host._topbar_ribbons.has_method("active_ribbon_rect"):
		var rrect: Rect2 = host._topbar_ribbons.active_ribbon_rect()
		if rrect.has_area():
			var cushion := UI.sky_slip(Color(0.045, 0.05, 0.07, lerpf(0.54, 0.34, dark) * exp_f), Color.TRANSPARENT, 6)
			cushion.set_border_width_all(0)
			target.draw_style_box(cushion, rrect.grow_individual(6.0, 1.0, 6.0, 1.0))

	# 1. Upper-Left Floating Sky Ink: Camp Lv | Weather & Clock [Festival Seal]
	var kb_focus := UI.is_keyboard_focus_visible()
	var camp_btn: Button = host.refs.camp_shortcut
	var camp_hov := camp_btn.is_hovered() or (camp_btn.has_focus() and kb_focus)
	var camp_act = host.active_page == "camp"
	host._draw_sky_slip(target, host._camp_plaque_rect, camp_hov, camp_btn.button_pressed, camp_act, Color(0.07, 0.065, 0.06), false)
	if host.camp_progress_fraction > 0.0 and host._camp_plaque_rect.has_area() and not camp_act:
		var bar_x = host._camp_plaque_rect.position.x + 6.0
		var bar_w = host._camp_plaque_rect.size.x - 12.0
		var bar_y = host._camp_plaque_rect.end.y - 1.5
		target.draw_rect(Rect2(bar_x, bar_y, bar_w, 1.5), Color(1.0, 0.96, 0.88, 0.16))
		var fill_w = host._camp_progress_pixels(host.camp_progress_fraction, bar_w)
		target.draw_rect(Rect2(bar_x, bar_y, fill_w, 1.5), Color("8cc07c"))
	if host.camp_upgrade_ready and host._camp_plaque_rect.has_area():
		var dot = Vector2(host._camp_plaque_rect.end.x - 2.5, host._camp_plaque_rect.position.y + 4.0)
		target.draw_circle(dot, 3.2, Color(0.92, 0.36, 0.25, 0.32))
		target.draw_circle(dot, 2.0, Color("e66248"))

	var alm_btn: Button = host.nav.almanac
	var alm_hov := alm_btn.is_hovered() or (alm_btn.has_focus() and kb_focus)
	var alm_act = host.active_page == "almanac"
	host._draw_sky_slip(target, host._almanac_plaque_rect, alm_hov, alm_btn.button_pressed, alm_act, Color(0.07, 0.065, 0.06), false)
	if host._ritual_ready and is_instance_valid(host._occasion_pill) and host._occasion_pill.visible:
		var op_pos: Vector2 = host._occasion_pill.global_position - host.global_position
		var op_sz: Vector2 = host._occasion_pill.size
		var rdot := Vector2(op_pos.x + op_sz.x - 1.5, op_pos.y + 1.5)
		target.draw_circle(rdot, 3.4, Color(0.98, 0.78, 0.36, 0.34))
		target.draw_circle(rdot, 1.9, Color("f5cf6e"))
	if host._camp_plaque_rect.has_area() and host._almanac_plaque_rect.has_area():
		var sep_x = (host._camp_plaque_rect.end.x + host._almanac_plaque_rect.position.x) * 0.5
		_draw_sky_hairline(host, target, sep_x)
	if host._almanac_plaque_rect.has_area() and is_instance_valid(host.companion_badge) and host.companion_badge.visible:
		var comp_sep_x: float = (host._almanac_plaque_rect.end.x + host.companion_badge.position.x) * 0.5
		_draw_sky_hairline(host, target, comp_sep_x)

	# Paint against the actual button bounds so the map can have a wider, stable hit target.
	var top_tabs: Array[Button] = []
	var has_bag_tab: bool = host.nav.has("bag") and is_instance_valid(host.nav.bag)
	if has_bag_tab:
		top_tabs.append(host.nav.bag)
	top_tabs.append(host.nav.codex)
	var tasks := host.nav.expedition.get_parent().get_node_or_null("StarterTasks") as Button
	if tasks != null and tasks.visible:
		top_tabs.append(tasks)
	top_tabs.append(host.nav.expedition)
	var exp_idx := top_tabs.size() - 1
	for i in range(top_tabs.size()):
		var button: Button = top_tabs[i]
		var selected: bool = host.active_page == "tasks" if button == tasks else button.button_pressed
		var hovered := button.is_hovered() or (button.has_focus() and kb_focus)
		var seg_rect := button.get_rect().grow_individual(-2, 0, -2, 0)
		if selected or hovered:
			var bg := Color(0.07, 0.065, 0.06, 0.40 if selected else 0.34)
			target.draw_style_box(host._make_sky_slip_box(bg, Color(1.0, 0.96, 0.88, 0.22), 4), seg_rect)
		if (has_bag_tab and i == 0 and host._bag_unseen) or (button == tasks and button.get_meta("reward", false)):
			var bpip = Vector2(seg_rect.end.x - 5.5, seg_rect.position.y + 5.0)
			target.draw_circle(bpip, 3.2, Color(0.95, 0.72, 0.32, 0.32))
			target.draw_circle(bpip, 1.9, Color("f0b95a"))
		if i == exp_idx and host.expedition_failed:
			var pip = Vector2(seg_rect.end.x - 5.5, seg_rect.position.y + 5.0)
			target.draw_circle(pip, 3.6, Color(0.92, 0.42, 0.28, 0.34))
			target.draw_circle(pip, 2.0, Color("e5704a"))
		if selected:
			target.draw_rect(Rect2(seg_rect.position.x + 8.0, seg_rect.end.y - 2.0, seg_rect.size.x - 16.0, 2.0), Color("e86d4c"))
		elif hovered:
			target.draw_rect(Rect2(seg_rect.position.x + 10.0, seg_rect.end.y - 1.5, seg_rect.size.x - 20.0, 1.5), Color(0.96, 0.84, 0.60, 0.62))
		elif i == exp_idx and host.expedition_active and host._expedition_progress > 0.0 and not host.expedition_failed:
			var ebar_x: float = seg_rect.position.x + 8.0
			var ebar_w: float = seg_rect.size.x - 16.0
			var ebar_y: float = seg_rect.end.y - 1.5
			target.draw_rect(Rect2(ebar_x, ebar_y, ebar_w, 1.5), Color(1.0, 0.96, 0.88, 0.16))
			target.draw_rect(Rect2(ebar_x, ebar_y, maxf(2.0, roundf(ebar_w * clampf(float(host._expedition_progress), 0.0, 1.0))), 1.5), Color("8cc07c"))
	# Consistent whisper 1x10px vertical hairlines dividing the center navigation items
	for sep_i in range(1, top_tabs.size()):
		var sep_x := top_tabs[sep_i].position.x
		_draw_sky_hairline(host, target, sep_x)

	# 3. Upper-Right Economy Zone: Gold · Wood (hover seamlessly unfurls 2nd sky row!) | [Compact] [Settings]
	# Zero cutting box or red dividing line between Row 1 and Row 2 so both rows read as one natural canopy extension!
	var div_c := Color(0.96, 0.92, 0.84, 0.26)
	for div_rect in host.resource_dividers:
		target.draw_rect(div_rect, div_c)
	if host._materials_mithril_full and host._resource_strip_rect.has_area():
		var mpip = Vector2(host._resource_strip_rect.end.x - 2.0, host._resource_strip_rect.position.y + 4.0)
		target.draw_circle(mpip, 3.4, Color(0.56, 0.84, 0.98, 0.34))
		target.draw_circle(mpip, 1.9, Color("9fd8f5"))

	# Hairline separating Gold/Wood from the 2-glyph system strip
	if host._utility_strip_rect.has_area():
		if host._resource_strip_rect.has_area():
			_draw_sky_hairline(host, target, (host._resource_strip_rect.end.x + host._utility_strip_rect.position.x) * 0.5)
		var sys_open = is_instance_valid(host._system_popup) and host._system_popup.visible
		if is_instance_valid(host._system_menu_btn) and host.active_page == "settings" and not sys_open:
			var sr = Rect2(host._system_menu_btn.position, host._system_menu_btn.size)
			target.draw_rect(Rect2(sr.position.x + 4.0, sr.end.y - 2.0, sr.size.x - 8.0, 2.0), Color("e86d4c"))
	_draw_expedition_pulse(host, target)


static func _draw_expedition_pulse(host: Control, target: CanvasItem) -> void:
	var txt: String = String(host._expedition_pulse_text)
	var a: float = clampf(float(host._expedition_pulse_alpha), 0.0, 1.0)
	if txt.is_empty() or a <= 0.02 or float(host._canopy_expand) >= 0.05:
		return
	if not host.nav.has("expedition") or not is_instance_valid(host.nav.expedition):
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var exp_btn: Control = host.nav.expedition
	var font_sz := 11
	var tw := ceilf(UI.Typography.text_width(font, txt, font_sz))
	var bw := tw + 14.0
	var bh := 17.0
	var cx: float = exp_btn.position.x + exp_btn.size.x * 0.5
	var bx := clampf(roundf(cx - bw * 0.5), 8.0, maxf(8.0, float(host.size.x) - bw - 8.0))
	var by := 29.0 + roundf((1.0 - a) * 3.0)
	target.draw_rect(Rect2(bx, by, bw, bh), Color(0.08, 0.07, 0.06, 0.80 * a))
	target.draw_rect(Rect2(bx, by + 2.0, 2.0, bh - 4.0), Color(0.95, 0.80, 0.42, 0.92 * a))
	var ascent := font.get_ascent(font_sz)
	UI.Typography.draw_text(target, font, Vector2(bx + 7.0, by + roundf((bh - font.get_height(font_sz)) * 0.5 + ascent)), txt, font_sz, Color(UI.SKY_INK.r, UI.SKY_INK.g, UI.SKY_INK.b, a))


static func _draw_outer_rim(host: Control) -> void:
	if not is_instance_valid(host.outer_rim_layer):
		return
	var w = host.size.x
	var h = host.size.y
	if w < 12.0 or h < 12.0:
		return
	# Diurnal-synchronized 1px outer separation rim & whisper hairline glow tying CampDock to the management shell above.
	var night = clampf(host.daylight.x, 0.0, 1.0)
	var twi = clampf(host.daylight.y, 0.0, 1.0)
	var is_dusk = smoothstep(-0.15, 0.15, host.daylight.z)
	var outer_rim = Color(0.14, 0.10, 0.06, 0.34).lerp(Color(0.08, 0.09, 0.13, 0.44), night * 0.65)
	host.outer_rim_layer.draw_rect(Rect2(2.0, 0.0, w - 4.0, 1.0), outer_rim)
	host.outer_rim_layer.draw_rect(Rect2(1.0, 1.0, 1.0, 1.0), outer_rim)
	host.outer_rim_layer.draw_rect(Rect2(w - 2.0, 1.0, 1.0, 1.0), outer_rim)
	host.outer_rim_layer.draw_rect(Rect2(0.0, 2.0, 1.0, h - 2.0), outer_rim)
	host.outer_rim_layer.draw_rect(Rect2(w - 1.0, 2.0, 1.0, h - 2.0), outer_rim)
	host.outer_rim_layer.draw_rect(Rect2(1.0, h - 1.0, w - 2.0, 1.0), Color(0.12, 0.08, 0.05, 0.28))
	# Inner top atmospheric catch-light (sunlit ivory in day, apricot/persimmon at dawn/dusk, moonlit silver-indigo at night).
	var top_glow := Color(1.0, 0.97, 0.89, 0.12)
	var twi_glow = Color(1.0, 0.86, 0.68, 0.22).lerp(Color(1.0, 0.72, 0.42, 0.24), is_dusk)
	top_glow = top_glow.lerp(twi_glow, twi * 0.85)
	top_glow = top_glow.lerp(Color(0.72, 0.82, 0.98, 0.18), night * 0.82)
	host.outer_rim_layer.draw_rect(Rect2(3.0, 1.0, maxf(0.0, w - 6.0), 1.0), top_glow)
	# Subtle warm lower lantern bounce at dusk/night along the bottom road verge.
	var bot_warm = maxf(night * 0.14, twi * 0.09)
	if bot_warm > 0.01:
		host.outer_rim_layer.draw_rect(Rect2(3.0, h - 2.0, maxf(0.0, w - 6.0), 1.0), Color(1.0, 0.80, 0.44, bot_warm))


static func _apply_procedural_art(host: Control, node_path: String, pack: Dictionary) -> void:
	if not host.has_node(node_path):
		return
	var art: TextureRect = host.get_node(node_path)
	art.texture = pack.texture
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if art.material is ShaderMaterial:
		art.material.set_shader_parameter("preserve_base_color", true)
		var has_roof := bool(pack.get("has_roof", false))
		art.material.set_shader_parameter("use_procedural_roof", has_roof)
		if has_roof and pack.get("roof_mask") != null:
			art.material.set_shader_parameter("roof_mask", pack.roof_mask)
		var has_light := bool(pack.get("has_light", false))
		art.material.set_shader_parameter("use_procedural_light", has_light)
		if has_light and pack.get("light_mask") != null:
			art.material.set_shader_parameter("light_mask", pack.light_mask)
	host.facility_packs[node_path] = pack


static func _refresh_streetlamp_art(host: Control, level: int) -> void:
	host.streetlamp_pack = ProceduralBuildings.streetlamp_pack(level)
	for lamp in host.streetlamps:
		lamp.texture = host.streetlamp_pack.texture
		if lamp.material is ShaderMaterial:
			lamp.material.set_shader_parameter("use_procedural_roof", bool(host.streetlamp_pack.get("has_roof", false)))
			if host.streetlamp_pack.get("roof_mask") != null:
				lamp.material.set_shader_parameter("roof_mask", host.streetlamp_pack.roof_mask)
			lamp.material.set_shader_parameter("use_procedural_light", bool(host.streetlamp_pack.get("has_light", false)))
			if host.streetlamp_pack.get("light_mask") != null:
				lamp.material.set_shader_parameter("light_mask", host.streetlamp_pack.light_mask)


static func set_headquarters_level(host: Control, level: int) -> void:
	level = clampi(level, 1, 39)
	if host.headquarters_level == level:
		return
	host.headquarters_level = level
	host.get_node("CampBadge/Level").set_level(level)
	host.get_node("CampShortcut").accessibility_name = GameText.camp_ui("camp_dock.set_headquarters_level.campshortcut_accessibility_name") % level
	host._arrange_top_left()

	# 1. 居所 (Roster): Inn + Barracks + StoneWell
	var inn_pack := ProceduralFacilities.roster_inn_pack(level)
	_apply_procedural_art(host, "Roster/Inn", inn_pack)
	_apply_procedural_art(host, "Roster/Barracks", ProceduralFacilities.roster_barracks_pack(level))
	_apply_procedural_art(host, "Roster/StoneWell", ProceduralFacilities.roster_well_pack(level))

	# 2. 装备 (Forge): Smithy + Supply Cart + BarrelPile (clean open silhouette without dark ore shed)
	var forge_pack := ProceduralFacilities.forge_smithy_pack(level)
	_apply_procedural_art(host, "Forge/Forge", forge_pack)
	_apply_procedural_art(host, "Forge/Cart", ProceduralFacilities.forge_cart_pack(level))
	_apply_procedural_art(host, "Forge/BarrelPile", ProceduralFacilities.forge_barrels_pack(level))

	# 3. 本阵 (Camp): Main Headquarters + ParasolBench
	var building: TextureRect = host.get_node("Camp/ThatchHouse")
	host.headquarters_pack = ProceduralBuildings.headquarters_pack(level)
	_apply_procedural_art(host, "Camp/ThatchHouse", host.headquarters_pack)
	if building.material is ShaderMaterial:
		building.material.set_shader_parameter("roof_tile", level - 1)
	host.headquarters_bounds = Rect2(building.texture.get_image().get_used_rect())
	_apply_procedural_art(host, "Camp/ParasolBench", ProceduralFacilities.camp_bench_pack(level))
	host.get_node("Camp/TeaHouse").hide()

	# 4. 功绩阁 (Achievements): GoldenPavilion + VotiveBoard
	var pav_pack := ProceduralFacilities.achievements_pavilion_pack(level)
	_apply_procedural_art(host, "Achievements/GoldenPavilion", pav_pack)
	_apply_procedural_art(host, "Achievements/VotiveBoard", ProceduralFacilities.achievements_board_pack(level))

	# 5. 道场 (Pvp): PalisadeGate + Watchtower + Weapons + BarrelStack
	var gate_pack := ProceduralFacilities.pvp_gate_pack(level)
	_apply_procedural_art(host, "Pvp/PalisadeGate", gate_pack)
	_apply_procedural_art(host, "Pvp/Watchtower", ProceduralFacilities.pvp_tower_pack(level))
	_apply_procedural_art(host, "Pvp/Weapons", ProceduralFacilities.pvp_weapons_pack(level))
	_apply_procedural_art(host, "Pvp/BarrelStack", ProceduralFacilities.pvp_barrels_pack(level))

	_refresh_streetlamp_art(host, level)
	_arrange_headquarters(host)
	host._arrange_streetlamps()
	host._sync_facility_lighting()


static func _place_procedural_art(host: Control, node_path: String, anchor_x: float, ground_y: float, max_box: Vector2) -> Rect2:
	if not host.facility_packs.has(node_path) or not host.has_node(node_path):
		return Rect2()
	var art: TextureRect = host.get_node(node_path)
	var pack: Dictionary = host.facility_packs[node_path]
	var img: Image = pack.texture.get_image()
	var used := Rect2(img.get_used_rect())
	if used.size.x <= 0.0 or used.size.y <= 0.0 or max_box.x <= 0.0 or max_box.y <= 0.0:
		return Rect2()
	var canvas_sz := Vector2(pack.get("canvas_size", img.get_size()))
	var gy := float(pack.get("ground_y", int(used.end.y)))
	var raw_fit := minf(max_box.x / used.size.x, max_box.y / used.size.y)
	# Snap pixel-art scale to clean 1:1 when close so horizontal/vertical line widths stay crisp (zero mixels!).
	var fit := raw_fit
	if raw_fit >= 0.88 and raw_fit <= 1.12 and used.size.y <= max_box.y + 8.0 and used.size.x <= max_box.x + 8.0:
		fit = 1.0
	elif raw_fit >= 0.68 and raw_fit < 0.88:
		fit = 0.75 if (used.size.y * 0.75 <= max_box.y + 4.0 and used.size.x * 0.75 <= max_box.x + 4.0) else raw_fit
	# Keep local adjustments relative to the calculated anchor across refreshes and resizes.
	var adjustment := art.position - Vector2(art.get_meta("camp_layout_origin", art.position))
	art.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	art.size = (canvas_sz * fit).round()
	var origin := (Vector2(anchor_x, ground_y) - Vector2(canvas_sz.x * 0.5, gy) * fit).round()
	art.set_meta("camp_layout_origin", origin)
	art.position = origin + adjustment
	var vis := Rect2((used.position * fit).round(), (used.size * fit).round())
	art.set_meta("camp_visible_rect", vis)
	for shadow_name in ["SoftShadow", "ContactShadow"]:
		var sname := String(shadow_name)
		if art.has_node(sname):
			var shadow: ColorRect = art.get_node(sname)
			var is_soft: bool = sname == "SoftShadow"
			shadow.position = Vector2(
				roundf(vis.position.x - (2.0 if is_soft else 0.0) + vis.size.x * (0.02 if is_soft else 0.04)),
				roundf(gy * fit + (0.0 if is_soft else -1.5))
			)
			shadow.size = Vector2(
				roundf(vis.size.x * (1.02 if is_soft else 0.92)),
				2.0 if is_soft else 4.0
			)
	return Rect2(art.position + vis.position, vis.size)


static func _arrange_headquarters(host: Control) -> void:
	if host.facility_packs.is_empty():
		return
	var v_origin = host.villagers.position if is_instance_valid(host.villagers) else Vector2(36.0, 32.0)
	var v_anchors := {}
	var fx_origin = host.building_fx.position if is_instance_valid(host.building_fx) else Vector2.ZERO
	var fx_layouts := {}

	# 1. 居所 (Roster)
	var roster: Button = host.get_node("Roster")
	if roster.size.x > 0.0 and roster.size.y > 24.0:
		var w := roster.size.x
		var cx := w * 0.5
		var ground := roster.size.y - 20.0
		var s := clampf(w / 241.0, 0.62, 1.08)
		var inn_rect := _place_procedural_art(host, "Roster/Inn", cx - 22.0 * s, ground, Vector2(minf(108.0, w * 0.50), minf(97.0, ground - 4.0)))
		var bar_rect := _place_procedural_art(host, "Roster/Barracks", cx + 34.0 * s, ground - 3.0, Vector2(minf(90.0, w * 0.44), minf(62.0, ground - 10.0)))
		var well_x := maxf(inn_rect.end.x, bar_rect.end.x) - 4.0
		var well_rect := _place_procedural_art(host, "Roster/StoneWell", well_x + 12.0, ground + 1.0, Vector2(28.0, 28.0))
		host.get_node("Roster/StoneWell").visible = well_rect.size.x > 0.0 and well_rect.end.x <= w - 4.0
		var to_v = roster.position - v_origin
		var r_anchor := {
			"door": Vector2(inn_rect.get_center().x, ground) + to_v,
			"steam": Vector2(inn_rect.position.x + inn_rect.size.x * 0.72, inn_rect.position.y + inn_rect.size.y * 0.24) + to_v,
			"ground_y": ground + to_v.y,
		}
		if host.get_node("Roster/StoneWell").visible:
			r_anchor["well"] = Vector2(well_rect.get_center().x, ground) + to_v
		v_anchors["roster"] = r_anchor
		var r_local = Rect2(inn_rect.position + roster.position - fx_origin, inn_rect.size)
		fx_layouts["roster"] = {
			"rect": r_local,
			"ground_y": ground + roster.position.y - fx_origin.y,
			"eave_y": r_local.position.y + r_local.size.y * 0.56,
		}

	# 2. 装备 (Forge — stepped slightly forward for natural street depth; smithy + barrel + supply cart)
	var forge: Button = host.get_node("Forge")
	if forge.size.x > 0.0 and forge.size.y > 24.0:
		var w := forge.size.x
		var cx := w * 0.5
		var ground := forge.size.y - 19.0
		var smith_rect := _place_procedural_art(host, "Forge/Forge", cx - 6.0, ground, Vector2(minf(118.0, w * 0.64), minf(97.0, ground - 4.0)))
		var barrel_rect := _place_procedural_art(host, "Forge/BarrelPile", smith_rect.position.x - 10.0, ground + 1.0, Vector2(22.0, 19.0))
		host.get_node("Forge/BarrelPile").visible = barrel_rect.size.x > 0.0 and barrel_rect.position.x >= 4.0
		var cart_rect := _place_procedural_art(host, "Forge/Cart", smith_rect.end.x + 15.0, ground + 1.0, Vector2(36.0, 24.0))
		if host.has_node("Forge/Cart"):
			host.get_node("Forge/Cart").visible = cart_rect.size.x > 0.0 and cart_rect.end.x <= w - 4.0
		var to_v = forge.position - v_origin
		var depot_pt = (Vector2(cart_rect.get_center().x, ground) if (host.has_node("Forge/Cart") and host.get_node("Forge/Cart").visible) else Vector2(smith_rect.end.x + 12.0, ground)) + to_v
		v_anchors["forge"] = {
			"door": Vector2(smith_rect.get_center().x, ground) + to_v,
			"anvil": Vector2(smith_rect.position.x + smith_rect.size.x * 0.58, ground) + to_v,
			"depot": depot_pt,
			"chimney": Vector2(smith_rect.position.x + smith_rect.size.x * 0.20, smith_rect.position.y + 3.0) + to_v,
			"ground_y": ground + to_v.y,
		}
		var f_local = Rect2(smith_rect.position + forge.position - fx_origin, smith_rect.size)
		fx_layouts["forge"] = {
			"rect": f_local,
			"ground_y": ground + forge.position.y - fx_origin.y,
			"eave_y": f_local.position.y + f_local.size.y * 0.48,
		}
		if is_instance_valid(host.building_fx) and host.building_fx.has_method("set_forge_anchor"):
			var hearth_pt = Vector2(smith_rect.position.x + smith_rect.size.x * 0.44, ground - 8.0) + forge.position - fx_origin
			host.building_fx.set_forge_anchor(hearth_pt)

	# 3. 本阵 (Camp — focal centerpiece recessed slightly back to anchor the settlement vista)
	var camp: Button = host.get_node("Camp")
	if camp.size.x > 0.0 and camp.size.y > 24.0 and host.headquarters_bounds.size.x > 0.0:
		var w := camp.size.x
		var cx := w * 0.5
		var ground := camp.size.y - 22.0
		var hq_rect := _place_procedural_art(host, "Camp/ThatchHouse", cx, ground, Vector2(minf(154.0, w - 16.0), minf(97.0, ground - 3.0)))
		var bench_rect := _place_procedural_art(host, "Camp/ParasolBench", hq_rect.end.x + 17.0, ground + 2.0, Vector2(36.0, 34.0))
		host.get_node("Camp/ParasolBench").visible = bench_rect.size.x > 0.0 and bench_rect.end.x <= w - 4.0
		var to_v = camp.position - v_origin
		var hq_node: TextureRect = host.get_node("Camp/ThatchHouse")
		var hq_canvas = Vector2(host.headquarters_pack.get("canvas_size", Vector2i(160, 140)))
		var smoke_pt = Vector2(host.headquarters_pack.get("smoke_anchor", Vector2i(92, 46)))
		var smoke_v = hq_node.position + Vector2(smoke_pt.x * hq_node.size.x / maxf(hq_canvas.x, 1.0), smoke_pt.y * hq_node.size.y / maxf(hq_canvas.y, 1.0)) + to_v
		var c_anchor := {
			"door": Vector2(hq_rect.get_center().x, ground) + to_v,
			"chimney": smoke_v,
			"ground_y": ground + to_v.y,
		}
		if host.get_node("Camp/ParasolBench").visible:
			c_anchor["bench"] = Vector2(bench_rect.get_center().x, ground) + to_v
		v_anchors["camp"] = c_anchor
		var c_local = Rect2(hq_rect.position + camp.position - fx_origin, hq_rect.size)
		fx_layouts["camp"] = {
			"rect": c_local,
			"ground_y": ground + camp.position.y - fx_origin.y,
			"eave_y": c_local.position.y + c_local.size.y * 0.58,
		}
		if is_instance_valid(host.building_fx):
			var hq_local = Rect2(hq_node.position + camp.position - fx_origin, hq_node.size)
			host.building_fx.set_hq_layout(host.headquarters_pack, hq_local)
			host._sync_teru_bozu_hit()

	# 4. 功绩阁 (Achievements — Vermilion & Gold Pagoda + Red Torii Gate)
	var ach: Button = host.get_node("Achievements")
	if ach.size.x > 0.0 and ach.size.y > 24.0:
		var w := ach.size.x
		var cx := w * 0.5
		var ground := ach.size.y - 20.0
		var s := clampf(w / 241.0, 0.62, 1.08)
		var pav_rect := _place_procedural_art(host, "Achievements/GoldenPavilion", cx - 12.0 * s, ground, Vector2(minf(138.0, w * 0.66), minf(98.0, ground - 4.0)))
		var board_rect := _place_procedural_art(host, "Achievements/VotiveBoard", pav_rect.end.x + 14.0, ground + 1.0, Vector2(34.0, 32.0))
		host.get_node("Achievements/VotiveBoard").visible = board_rect.size.x > 0.0 and board_rect.end.x <= w - 4.0
		var to_v = ach.position - v_origin
		var a_anchor := {
			"door": Vector2(pav_rect.position.x + pav_rect.size.x * 0.60, ground) + to_v,
			"ground_y": ground + to_v.y,
		}
		if host.get_node("Achievements/VotiveBoard").visible:
			a_anchor["board"] = Vector2(board_rect.get_center().x, ground) + to_v
		v_anchors["achievements"] = a_anchor
		var a_local = Rect2(pav_rect.position + ach.position - fx_origin, pav_rect.size)
		fx_layouts["achievements"] = {
			"rect": a_local,
			"ground_y": ground + ach.position.y - fx_origin.y,
			"eave_y": a_local.position.y + a_local.size.y * 0.55,
		}

	# 5. 道场 (Pvp — stepped slightly forward opposite Forge for balanced settlement depth)
	var pvp: Button = host.get_node("Pvp")
	if pvp.size.x > 0.0 and pvp.size.y > 24.0:
		var w := pvp.size.x
		var cx := w * 0.5
		var ground := pvp.size.y - 19.0
		var s := clampf(w / 241.0, 0.62, 1.08)
		var gate_rect := _place_procedural_art(host, "Pvp/PalisadeGate", cx - 18.0 * s, ground, Vector2(minf(124.0, w * 0.58), minf(88.0, ground - 5.0)))
		var tower_rect := _place_procedural_art(host, "Pvp/Watchtower", cx + 46.0 * s, ground + 1.0, Vector2(minf(52.0, w * 0.28), minf(97.0, ground - 4.0)))
		var weap_rect := _place_procedural_art(host, "Pvp/Weapons", tower_rect.end.x + 10.0, ground + 1.0, Vector2(24.0, 26.0))
		host.get_node("Pvp/Weapons").visible = weap_rect.size.x > 0.0 and weap_rect.end.x <= w - 4.0
		var bstack_rect := _place_procedural_art(host, "Pvp/BarrelStack", gate_rect.position.x - 10.0, ground + 1.0, Vector2(20.0, 20.0))
		host.get_node("Pvp/BarrelStack").visible = bstack_rect.size.x > 0.0 and bstack_rect.position.x >= 4.0
		var to_v = pvp.position - v_origin
		v_anchors["pvp"] = {
			"door": Vector2(gate_rect.position.x + gate_rect.size.x * 0.52, ground) + to_v,
			"stage_cx": gate_rect.position.x + gate_rect.size.x * 0.53 + to_v.x,
			"stage_y": ground - 11.0 + to_v.y,
			"drum": Vector2(gate_rect.position.x + gate_rect.size.x * 0.16, ground) + to_v,
			"ground_y": ground + to_v.y,
		}
		var p_local = Rect2(gate_rect.position + pvp.position - fx_origin, gate_rect.size)
		fx_layouts["pvp"] = {
			"rect": p_local,
			"ground_y": ground + pvp.position.y - fx_origin.y,
			"eave_y": p_local.position.y + p_local.size.y * 0.54,
		}

	if is_instance_valid(host.building_fx) and host.building_fx.has_method("set_facility_layouts") and not fx_layouts.is_empty():
		host.building_fx.set_facility_layouts(fx_layouts)
		host._sync_teru_bozu_hit()
	if is_instance_valid(host.villagers) and not v_anchors.is_empty():
		host.villagers.configure(maxi(1, host.headquarters_level), v_anchors)
		host._sync_villagers_env()


static func apply_class_decor(host: Control, flags: Array) -> void:
	host._class_ornaments=flags.duplicate()
	if not is_instance_valid(host.streetlamps_layer): return
	host.streetlamps_layer.modulate=Color("#ffd59f") if flags[0] else Color.WHITE
	if not host.streetlamps_layer.draw.is_connected(host._draw_class_ornaments):
		host.streetlamps_layer.draw.connect(host._draw_class_ornaments)
	host.streetlamps_layer.queue_redraw()


static func _draw_class_ornaments(host: Control) -> void:
	for lamp in host.streetlamps:
		if not is_instance_valid(lamp): continue
		var point: Vector2 = lamp.position+Vector2(lamp.size.x*0.5,lamp.size.y*0.22)
		if host._class_ornaments[2]:
			host.streetlamps_layer.draw_circle(point,16,Color(1,0.69,0.25,0.18))
			host.streetlamps_layer.draw_circle(point,9,Color(1,0.76,0.3,0.35))
		if host._class_ornaments[1]:
			point+=Vector2(7,0)
			host.streetlamps_layer.draw_line(point,point+Vector2(0,9),Color("#e3c298"),1.5)
			host.streetlamps_layer.draw_circle(point+Vector2(0,10),3,Color("#ddaa5d"))
			host.streetlamps_layer.draw_line(point+Vector2(0,13),point+Vector2(1,18),Color("#dc977b"),2)


static func _canopy_rects(host: Control) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not is_instance_valid(host.scenery) or not is_instance_valid(host.tactile_fx):
		return out
	var origin: Vector2 = host.tactile_fx.global_position
	for tree_name in ["CherryTree01", "MapleTree01", "Ginkgo02"]:
		if not host.scenery.has_node(tree_name):
			continue
		var node: Control = host.scenery.get_node(tree_name) as Control
		if node == null or not node.visible:
			continue
		var gr := node.get_global_rect()
		if gr.size.x > 8.0 and gr.size.y > 8.0:
			out.append(Rect2(gr.position - origin, Vector2(gr.size.x, gr.size.y * 0.78)))
	return out
