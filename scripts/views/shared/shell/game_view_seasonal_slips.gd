extends RefCounted
## Seasonal arrival slips, showcase window mounting, and rare-phenomenon toast triggers for GameView.

const SeasonalSlipToast = preload("res://scripts/views/shared/widgets/seasonal_slip_toast.gd")
const CampNpcOverlays = preload("res://scripts/views/camp/neighbors/camp_npc_overlays.gd")
const AlmanacArt = preload("res://scripts/views/camp/almanac/almanac_art.gd")


const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Motion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
var latest: Array = []
var marker: BaseButton
var banner: Control
var message := ""
var automatic := false
var gold := false


func bind_dock(view: Control) -> void:
	# A preview may instantiate and discard GameView without ever mounting it.
	marker = BaseButton.new()
	banner = Control.new()
	var button: Button = view.nav.almanac
	marker.name = "ReadSeasonalNotice"
	marker.focus_mode = Control.FOCUS_NONE
	marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	marker.accessibility_name = GameText.interface("seasonal.read")
	marker.draw.connect(func() -> void:
		marker.draw_circle(Vector2(12, 7), 6, Color("31231b"))
		marker.draw_circle(Vector2(12, 7), 5 if marker.is_hovered() else 4, Color("ffca52")))
	marker.pressed.connect(read_latest.bind(view))
	marker.visible = false
	button.add_child(marker)
	marker.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	marker.position += Vector2(-15, -3)
	marker.size = Vector2(18, 18)
	banner.mouse_filter = Control.MOUSE_FILTER_STOP
	banner.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	banner.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			banner.accept_event()
			read_latest(view))
	banner.z_index = 100
	banner.visible = false
	view.camp_dock.add_child(banner)
	banner.draw.connect(_paint_banner)
	view.management_window.visibility_changed.connect(_quiet.bind(view))
	view.get_window().focus_exited.connect(_quiet.bind(view))
	view.get_window().visibility_changed.connect(_quiet.bind(view))
	view.pages.settings.seasonal_mode.item_selected.connect(func(mode: int) -> void:
		_quiet(view)
		if mode == 2: latest.clear()
		marker.visible = not latest.is_empty()
		view._save_settings())


func clear_overlay(view: Control) -> void:
	_quiet(view)
	if is_instance_valid(view.seasonal_slip_mgmt) and view.seasonal_slip_mgmt.is_showing():
		view.seasonal_slip_mgmt.dismiss(false)


func _quiet(view: Control) -> void:
	banner.hide()
	if automatic and is_instance_valid(view.seasonal_slip_mgmt):
		view.seasonal_slip_mgmt.dismiss(false)
	automatic = false


func _paint_banner() -> void:
	var ink := Color("ffda85") if gold else Color("fff5dc")
	banner.draw_rect(Rect2(Vector2.ZERO, banner.size), Color("211b18f5"))
	banner.draw_rect(Rect2(0, 0, 3, banner.size.y), ink)
	UI.Typography.draw_centered_caption(banner, Vector2(banner.size.x / 2, 22), banner.size.x - 18, UI.DEFAULT_FONT, message, 14, ink)


func read_latest(view: Control) -> bool:
	if view.modal.visible or not marker.visible or latest.is_empty(): return false
	_quiet(view)
	marker.hide()
	view.show_seasonal_slip.callv(latest)
	latest = []
	return true


func arrive(view: Control, title: String, subtitle: String, stamp: Texture2D, accent: Color, duration: float, context: Dictionary) -> void:
	var mode: int = view.pages.settings.seasonal_mode.selected
	if mode == 2: return
	latest = [title, subtitle, stamp, accent, duration, context]
	marker.accessibility_name = GameText.interface("seasonal.read") + "  " + title
	marker.show()
	var root: Window = view.get_window()
	if view.management_window.visible or view.modal.visible or view.window_mode.is_hidden_to_tray() or not root.visible or root.mode == Window.MODE_MINIMIZED or not view.camp_dock.is_visible_in_tree():
		return
	if mode == 1 and root.has_focus() and not view.seasonal_slip_mgmt.is_showing():
		automatic = true
		view.show_seasonal_slip.callv(latest)
		return
	var pid := str(context.get("phenomenon", ""))
	gold = not pid.is_empty() or context.get("category") != GameText.interface("seasonal_slip_toast.category.term")
	message = title + "  " + str(context.get("blessing", ""))
	if not pid.is_empty() and pid not in view.climate_chronicle.get("phenomena", []):
		message = GameText.interface("seasonal.first") % title
	banner.position = Vector2(8, 34)
	banner.size = Vector2(minf(365, view.camp_dock.size.x - 16), 32)
	banner.show()
	banner.queue_redraw()
	var tween := Motion.restart_tween(banner)
	banner.modulate.a = 1.0
	if view.motion_feedback.enabled and not pid.is_empty():
		banner.modulate.a = 0.4
		tween.tween_property(banner, "modulate:a", 1.0, 0.18)
	tween.tween_interval(4.0)
	tween.tween_callback(banner.hide)


static func mount_seasonal_slips(view: Control) -> void:
	if view.seasonal_showcase_window == null:
		view.seasonal_showcase_window = Window.new()
		view.seasonal_showcase_window.name = "SeasonalShowcaseWindow"
		view.seasonal_showcase_window.visible = false
		view.seasonal_showcase_window.borderless = true
		view.seasonal_showcase_window.transparent = true
		view.seasonal_showcase_window.transparent_bg = true
		view.seasonal_showcase_window.always_on_top = true
		view.seasonal_showcase_window.unresizable = true
		view.seasonal_showcase_window.unfocusable = true
		view.seasonal_showcase_window.gui_embed_subwindows = true
		view.seasonal_showcase_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		view.seasonal_showcase_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		view.add_child(view.seasonal_showcase_window)
	if view.seasonal_slip_mgmt == null:
		view.seasonal_slip_mgmt = SeasonalSlipToast.new()
		view.seasonal_slip_mgmt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.seasonal_slip_mgmt.almanac_requested.connect(view.facility_transition.link.bind(view, "almanac", "", false))
		view.seasonal_slip_mgmt.dismissed.connect(func():
			if is_instance_valid(view.seasonal_showcase_window) and not view.seasonal_slip_mgmt.is_showing():
				view.seasonal_showcase_window.visible = false)
		view.seasonal_showcase_window.add_child(view.seasonal_slip_mgmt)
	if view.npc_overlays == null and view.refs.has("management_surface"):
		view.npc_overlays = CampNpcOverlays.new()
		view.npc_overlays.interact_requested.connect(view._dispatch_npc_interact)
		view.npc_overlays.sound_requested.connect(func(kind: String):
			if view.ui_audio != null:
				view.ui_audio.play_camp(kind))
		view.refs.management_surface.add_child(view.npc_overlays)
		if view.refs.has("motion"):
			view.npc_overlays.set_motion_enabled(not view.refs.motion.button_pressed)
	view.seasonal_slip_dock = null


static func present_seasonal_slip(view: Control, title: String, subtitle: String, stamp_tex: Texture2D, accent := Color("9c3e2e"), duration := 5.5, context: Dictionary = {}) -> void:
	if view.window_mode.is_hidden_to_tray():
		return
	mount_seasonal_slips(view)
	if view.seasonal_slip_mgmt == null or view.seasonal_showcase_window == null:
		return
	var ctx := context.duplicate(true)
	if not ctx.has("scene_state"):
		ctx["scene_state"] = live_showcase_scene_state(view)
	view.seasonal_slip_mgmt.set_daylight(view.camp_dock.daylight if is_instance_valid(view.camp_dock) else Vector3.ZERO)
	view.window_mode.sync_showcase()
	view.seasonal_showcase_window.unfocusable = true
	view.seasonal_showcase_window.visible = true
	view.seasonal_slip_mgmt.present_slip(title, subtitle, stamp_tex, accent, duration, ctx)
	view.call_deferred("_sync_window_shape")
	if view.ui_audio != null and view.ui_audio.has_method("play_almanac"):
		view.ui_audio.play_almanac("ink_brush")


static func live_showcase_scene_state(view: Control) -> Dictionary:
	if not is_instance_valid(view.camp_dock) or view.camp_dock.conditions.is_empty():
		return {"season": 0, "weather": 0, "day_num": 1, "minute": 600.0}
	var cond: Dictionary = view.camp_dock.conditions
	var day_num := maxi(1, int(cond.get("day", 1)))
	var s_idx := clampi(int(cond.get("season", 0)), 0, 3)
	var w_idx := clampi(int(cond.get("weather", 0)), 0, view.camp_dock.Calendar.WEATHERS.size() - 1)
	var minute = float(view.camp_dock.preview_minute) if view.camp_dock.preview_minute >= 0 else float(view.camp_dock.current_minute)
	var sun: Dictionary = view.camp_dock.Calendar.sun_window_at(day_num, s_idx)
	var dl: Vector3 = view.camp_dock.Calendar.daylight_at_minute(minute, float(sun.sunrise), float(sun.sunset))
	var wind = float(view.camp_dock.wind)
	var cel: Dictionary = view.camp_dock.Calendar.celestial_at(day_num, s_idx, minute)
	var phen: Dictionary = view.camp_dock.Calendar.phenomena_at(day_num, s_idx, w_idx, minute, wind, float(view.camp_dock.temperature), dl.x)
	var term: Dictionary = view.camp_dock.Calendar.solar_term_at(day_num, s_idx)
	return {
		"season": s_idx,
		"weather": w_idx,
		"day_num": day_num,
		"minute": minute,
		"daylight": dl,
		"wind": wind,
		"celestial": cel,
		"phenomena": phen,
		"festival_id": String(cond.get("festival_id", "")),
		"event_id": String(cond.get("special_event_id", "")),
		"term_decor": String(term.get("decor", "")),
	}


static func build_showcase_scene_state(view: Control, day_num: int, s_idx: int, w_idx: int, minute: float, fest_id := "", ev_id := "", term_decor := "", boost_phenom := "") -> Dictionary:
	var Cal = view.camp_dock.Calendar
	var sun: Dictionary = Cal.sun_window_at(day_num, s_idx)
	var dl: Vector3 = Cal.daylight_at_minute(minute, float(sun.sunrise), float(sun.sunset))
	var cel: Dictionary = Cal.celestial_at(day_num, s_idx, minute)
	var wind := 0.16
	var phen: Dictionary = Cal.phenomena_at(day_num, s_idx, w_idx, minute, wind, 16.0, dl.x).duplicate(true)
	if not boost_phenom.is_empty():
		phen[boost_phenom] = 1.0
	var atmo: Dictionary = Cal.vista_atmosphere(w_idx)
	var snow := maxf(float(atmo.snow), 0.85 if boost_phenom == "first_snow" else 0.0)
	var rain := maxf(float(atmo.rain), 0.45 if boost_phenom == "sunshower" else 0.0)
	return {
		"season": s_idx,
		"weather": w_idx,
		"day_num": day_num,
		"minute": minute,
		"daylight": dl,
		"wind": wind,
		"rain": rain,
		"snow": snow,
		"hail": float(atmo.hail),
		"mist": float(atmo.mist),
		"frost": float(atmo.frost),
		"celestial": cel,
		"phenomena": phen,
		"festival_id": fest_id,
		"event_id": ev_id,
		"term_decor": term_decor,
	}


static func check_seasonal_arrival_slips(view: Control) -> void:
	if not is_instance_valid(view.camp_dock) or view.camp_dock.conditions.is_empty():
		return
	var stamp_size := SeasonalSlipToast.stamp_size(false)
	var cond: Dictionary = view.camp_dock.conditions
	var day_num := int(cond.get("day", 1))
	var s_idx := clampi(int(cond.get("season", 0)), 0, 3)
	var w_idx := clampi(int(cond.get("weather", 0)), 0, view.camp_dock.Calendar.WEATHERS.size() - 1)
	var occ_id := String(cond.get("occasion_id", ""))
	var term_name := String(cond.get("solar_term_name", ""))
	var term_decor = String(view.camp_dock.Calendar.solar_term_at(day_num, s_idx).get("decor", ""))
	var active_ids: Array = view.camp_dock.phenomena.get("active_ids", [])
	var dev_preview: bool = (view.pages.has("settings") and bool(view.pages.settings.get("advanced_open"))) or view.camp_dock.preview_minute >= 0
	if not view._seasonal_slip_primed or dev_preview:
		view._seasonal_slip_primed = true
		view._last_slip_day = day_num
		view._last_slip_occ = occ_id
		view._last_slip_term = term_name
		view._last_slip_spell = String(cond.get("spell_id", ""))
		for pid in active_ids:
			view._seen_phenom_slips["%d:%s" % [day_num, String(pid)]] = true
		return
	if day_num != view._last_slip_day:
		view._last_slip_day = day_num
		view._seen_phenom_slips.clear()

	# Priority 0.5: Multi-Year Rare Weather Spectacle natural arrival
	if view.camp_dock.Calendar.is_rare_weather(w_idx):
		var r_spec: Dictionary = view.camp_dock.Calendar.rare_weather_spec(w_idx)
		var r_key := String(r_spec.get("key", ""))
		if not r_key.is_empty():
			var dedup_r := "%d:rare:%s" % [day_num, r_key]
			if not view._seen_phenom_slips.has(dedup_r):
				view._seen_phenom_slips[dedup_r] = true
				var r_name := String(r_spec.get("name", ""))
				var r_hint := ""
				for spec: Dictionary in view.camp_dock.Calendar.PHENOMENA_CATALOG:
					if String(spec.id) == r_key:
						r_hint = String(spec.hint)
						break
				var r_col := Color(String(r_spec.get("color", "c89438")))
				var r_min := 22.5 * 60.0 if r_key == "meteor_storm" else (13.0 * 60.0 if r_key == "solar_eclipse" else (17.2 * 60.0 if r_key == "crimson_tempest" else 11.0 * 60.0))
				var r_fx := "meteors" if r_key == "meteor_storm" else ("blossom" if r_key == "sakura_gale" else ("snow" if r_key == "diamond_dust" else ("rainbow" if r_key == "crimson_tempest" else "blood_moon")))
				var bl_short = String(view.camp_dock.climate_blessing.get("short", ""))
				var scene_st := build_showcase_scene_state(view, day_num, s_idx, w_idx, r_min, "", "", term_decor, r_key)
				view.seasonal_notice.arrive(view, r_name, r_hint, AlmanacArt.rare_stamp_texture(r_key, true, stamp_size), r_col, 6.5, {
					"phenomenon": r_key,
					"category": GameText.almanac_ui("codex_almanac_catalog.category_titles_5"),
					"blessing": bl_short,
					"fx_theme": r_fx,
					"scene_state": scene_st,
				})
				return

	# Priority 1: Festival / Special Event natural arrival
	if not occ_id.is_empty() and occ_id != view._last_slip_occ:
		view._last_slip_occ = occ_id
		if occ_id != "caravan_market":
			var occ_name := String(cond.get("occasion_name", ""))
			var occ_kind := String(cond.get("occasion_kind", "festival"))
			var fest_d: Dictionary = cond.get("festival", {})
			var ev_d: Dictionary = cond.get("special_event", {})
			var occ_col := Color(String(fest_d.get("color", ev_d.get("color", "9c3e2e"))))
			var bl_short = String(view.camp_dock.climate_blessing.get("short", ""))
			var occ_desc := String(fest_d.get("desc", ev_d.get("desc", "")))
			var night_occasions := ["summer_matsuri", "mid_autumn", "halloween", "christmas", "new_years_eve", "tanabata", "lantern_night", "bonfire_feast", "starlight_watch"]
			var show_min := 21.5 * 60.0 if occ_id in night_occasions else 10.5 * 60.0
			var fx_theme := "blossom" if occ_id == "hanami" else ("snow" if occ_id in ["christmas", "new_years_eve"] else ("meteors" if occ_id == "starlight_watch" else "default"))
			var scene_st := build_showcase_scene_state(view, day_num, s_idx, 0 if occ_id in ["hanami", "mid_autumn", "starlight_watch"] else w_idx, show_min, occ_id if occ_kind == "festival" else "", occ_id if occ_kind != "festival" else "", term_decor)
			view.seasonal_notice.arrive(view, occ_name, occ_desc, AlmanacArt.occasion_stamp_texture(occ_id, true, stamp_size), occ_col, 5.5, {
				"category": GameText.interface("seasonal_slip_toast.category.festival" if occ_kind == "festival" else "seasonal_slip_toast.category.event"),
				"blessing": bl_short,
				"fx_theme": fx_theme,
				"scene_state": scene_st,
			})
			return
	elif occ_id.is_empty():
		view._last_slip_occ = ""

	# Priority 2: Major Solar Term first day (立春/春分/立夏/夏至/立秋/秋分/立冬/冬至)
	if bool(cond.get("solar_term_major", false)) and int(cond.get("solar_term_day", 0)) == 1 and term_name != view._last_slip_term and not term_name.is_empty():
		view._last_slip_term = term_name
		var season_accents: Array[Color] = [Color("9e4d5e"), Color("43684a"), Color("a05030"), Color("3d6278")]
		var season_fx: Array[String] = ["blossom", "fireflies", "default", "snow"]
		var t_hint := String(cond.get("solar_term_hint", ""))
		var t_phen := String(cond.get("solar_term_phenology", ""))
		var t_custom := String(cond.get("solar_term_custom", ""))
		var scene_st := build_showcase_scene_state(view, day_num, s_idx, w_idx, 9.5 * 60.0, "", "", term_decor)
		view.seasonal_notice.arrive(view, term_name, t_phen if not t_phen.is_empty() else t_hint, AlmanacArt.solar_term_stamp_texture(s_idx, stamp_size), season_accents[s_idx], 5.5, {
			"category": GameText.interface("seasonal_slip_toast.category.term"),
			"tag": t_hint,
			"blessing": t_custom,
			"fx_theme": season_fx[s_idx],
			"scene_state": scene_st,
		})
		return
	view._last_slip_term = term_name

	# Priority 2b: Multi-Day Synoptic Weather Spell Day-1 natural arrival
	var spell_id := String(cond.get("spell_id", ""))
	if not spell_id.is_empty() and int(cond.get("spell_day", 0)) == 1 and spell_id != view._last_slip_spell:
		view._last_slip_spell = spell_id
		var spell_d: Dictionary = cond.get("synoptic_spell", {})
		var sp_name := String(cond.get("spell_name", ""))
		var sp_dur := int(cond.get("spell_duration", 3))
		var sp_phase := String(cond.get("spell_phase", ""))
		var sp_bl: Dictionary = spell_d.get("blessing", {})
		var sp_short := String(sp_bl.get("short", ""))
		var sp_col := Color(String(spell_d.get("color", "5c7a8a")))
		var scene_st := build_showcase_scene_state(view, day_num, s_idx, w_idx, 15.5 * 60.0, "", "", term_decor)
		view.seasonal_notice.arrive(view, sp_name, String(spell_d.get("desc", sp_phase)), AlmanacArt.spell_stamp_texture(spell_id, true, stamp_size), sp_col, 5.5, {
			"category": GameText.interface("seasonal_slip_toast.category.spell"),
			"tag": GameText.interface("seasonal_slip_toast.spell_days") % sp_dur,
			"blessing": sp_short,
			"fx_theme": "snow" if spell_id == "cold_snap" else "default",
			"scene_state": scene_st,
		})
		return
	if spell_id.is_empty():
		view._last_slip_spell = ""

	# Priority 3: Rare visual phenomenon first arrival on this day
	const RARE_PHENOMS := ["blood_moon", "aurora", "double_rainbow", "rainbow", "meteors", "first_snow", "sunshower", "afterglow", "fireflies"]
	for pid: String in RARE_PHENOMS:
		if active_ids.has(pid):
			var dedup_key := "%d:%s" % [day_num, pid]
			if not view._seen_phenom_slips.has(dedup_key):
				view._seen_phenom_slips[dedup_key] = true
				var p_name := ""
				var p_hint := ""
				for spec: Dictionary in view.camp_dock.Calendar.PHENOMENA_CATALOG:
					if String(spec.id) == pid:
						p_name = String(spec.name)
						p_hint = String(spec.hint)
						break
				if not p_name.is_empty():
					var p_col := Color("9c3e2e") if pid == "blood_moon" else (Color("2b7a68") if pid == "aurora" else (Color("b55c32") if pid == "afterglow" else (Color("43684a") if pid == "fireflies" else Color("3d6278"))))
					var p_min := 22.5 * 60.0 if pid in ["meteors", "blood_moon", "fireflies", "aurora"] else (17.8 * 60.0 if pid == "afterglow" else (15.5 * 60.0 if pid in ["rainbow", "double_rainbow", "sunshower"] else 16.5 * 60.0))
					var p_w := 0 if pid in ["meteors", "blood_moon", "fireflies", "aurora", "afterglow"] else (15 if pid in ["rainbow", "double_rainbow", "sunshower"] else 4)
					var p_fx := "aurora" if pid == "aurora" else ("meteors" if pid == "meteors" else ("blood_moon" if pid == "blood_moon" else ("fireflies" if pid == "fireflies" else ("rainbow" if pid in ["rainbow", "double_rainbow", "sunshower"] else ("default" if pid == "afterglow" else "snow")))))
					var bl_short = String(view.camp_dock.climate_blessing.get("short", ""))
					var scene_st := build_showcase_scene_state(view, day_num, 3 if pid == "aurora" else s_idx, p_w, p_min, "", "", term_decor, pid)
					var stamp_tex := AlmanacArt.phenomenon_stamp_texture(pid, true, stamp_size)
					view.seasonal_notice.arrive(view, p_name, p_hint, stamp_tex, p_col, 5.5, {
						"phenomenon": pid,
						"category": GameText.interface("seasonal_slip_toast.category.phenomenon"),
						"blessing": bl_short,
						"fx_theme": p_fx,
						"scene_state": scene_st,
					})
					return


static func replay_codex_almanac_showcase(view: Control, entry: Dictionary) -> void:
	if not is_instance_valid(view.camp_dock) or entry.is_empty():
		return
	var cat := String(entry.get("category", ""))
	var eid := String(entry.get("id", ""))
	var title := String(entry.get("name", ""))
	var subtitle := String(entry.get("lore", ""))
	var bl_short := String(entry.get("blessing_short", ""))
	var s_idx := clampi(int(entry.get("season_idx", 0)), 0, 3)
	var stamp_size := SeasonalSlipToast.stamp_size(false)
	var day_num := maxi(1, int(view.camp_dock.conditions.get("day", 1)))
	if cat == "phenomena":
		var p_col := Color("9c3e2e") if eid in ["blood_moon", "afterglow"] else (Color("2b7a68") if eid == "aurora" else (Color("43684a") if eid == "fireflies" else Color("3d6278")))
		var p_min := 22.5 * 60.0 if eid in ["meteors", "blood_moon", "full_moon", "fireflies", "aurora"] else (18.2 * 60.0 if eid == "afterglow" else (7.0 * 60.0 if eid in ["morning_mist", "hoarfrost"] else 15.5 * 60.0))
		var p_w := 0
		match eid:
			"first_snow": p_w = 4
			"thunderstorm": p_w = 5
			"morning_mist": p_w = 3
			"dense_fog": p_w = 13
			"hoarfrost": p_w = 14
			"sunshower", "rainbow", "double_rainbow": p_w = 15
			"sleet": p_w = 16
			"halo": p_w = 1
		var p_fx := "aurora" if eid == "aurora" else ("meteors" if eid == "meteors" else ("blood_moon" if eid == "blood_moon" else ("fireflies" if eid == "fireflies" else ("rainbow" if eid in ["rainbow", "double_rainbow", "sunshower"] else ("snow" if eid in ["first_snow", "sleet", "hoarfrost"] else "default")))))
		var scene_st := build_showcase_scene_state(view, day_num, 3 if eid == "aurora" else s_idx, p_w, p_min, "", "", "", eid)
		if eid == "double_rainbow":
			scene_st["phenomena"]["rainbow"] = 1.0
		var stamp_tex := AlmanacArt.phenomenon_stamp_texture(eid, true, stamp_size)
		view.show_seasonal_slip(title, subtitle, stamp_tex, p_col, 6.0, {
			"category": GameText.interface("seasonal_slip_toast.category.phenomenon"),
			"blessing": bl_short,
			"fx_theme": p_fx,
			"scene_state": scene_st,
		})
	elif cat == "rare":
		var r_col := Color(String(entry.get("accent_hex", "c89438")))
		var r_w := int(entry.get("weather_id", 28))
		var r_min := 22.5 * 60.0 if eid == "meteor_storm" else (13.0 * 60.0 if eid == "solar_eclipse" else (17.2 * 60.0 if eid == "crimson_tempest" else 11.0 * 60.0))
		var r_fx := "meteors" if eid == "meteor_storm" else ("blossom" if eid == "sakura_gale" else ("snow" if eid == "diamond_dust" else ("rainbow" if eid == "crimson_tempest" else "blood_moon")))
		var scene_st := build_showcase_scene_state(view, day_num, s_idx, r_w, r_min, "", "", "", eid)
		var stamp_tex := AlmanacArt.rare_stamp_texture(eid, true, stamp_size)
		view.show_seasonal_slip(title, subtitle, stamp_tex, r_col, 6.5, {
			"category": GameText.almanac_ui("codex_almanac_catalog.category_titles_5"),
			"blessing": bl_short,
			"fx_theme": r_fx,
			"scene_state": scene_st,
		})
	elif cat == "spells":
		var sp_col := Color(String(entry.get("accent_hex", "5c7a8a")))
		var sp_w := 22 if eid == "winter_blizzard" else (25 if eid == "spring_mist" else (27 if eid == "sultry_thunder" else (17 if eid == "rime_freeze" else (23 if eid == "plum_rain" else (9 if eid == "typhoon_transit" else (14 if eid == "autumn_chill" else 0))))))
		var scene_st := build_showcase_scene_state(view, day_num, s_idx, sp_w, 15.0 * 60.0, "", "", "")
		view.show_seasonal_slip(title, subtitle, AlmanacArt.spell_stamp_texture(eid, true, stamp_size), sp_col, 6.0, {
			"category": GameText.interface("seasonal_slip_toast.category.spell"),
			"tag": GameText.interface("seasonal_slip_toast.spell_days") % int(entry.get("duration", 3)),
			"blessing": bl_short,
			"fx_theme": "snow" if eid in ["winter_blizzard", "rime_freeze"] else ("blossom" if eid == "sakura_blizzard" else "default"),
			"scene_state": scene_st,
		})
	elif cat == "occasions":
		var occ_kind := String(entry.get("kind", "festival"))
		var occ_col := Color(String(entry.get("accent_hex", "9c3e2e")))
		var night_occasions := ["summer_matsuri", "mid_autumn", "halloween", "christmas", "new_years_eve", "tanabata", "lantern_night", "bonfire_feast", "starlight_watch"]
		var show_min := 21.5 * 60.0 if eid in night_occasions else 10.5 * 60.0
		var fx_theme := "blossom" if eid == "hanami" else ("snow" if eid in ["christmas", "new_years_eve"] else ("meteors" if eid == "starlight_watch" else "default"))
		var scene_st := build_showcase_scene_state(view, day_num, s_idx, 0, show_min, eid if occ_kind == "festival" else "", eid if occ_kind != "festival" else "", "")
		view.show_seasonal_slip(title, subtitle, AlmanacArt.occasion_stamp_texture(eid, true, stamp_size), occ_col, 6.0, {
			"category": GameText.interface("seasonal_slip_toast.category.festival" if occ_kind == "festival" else "seasonal_slip_toast.category.event"),
			"blessing": bl_short,
			"fx_theme": fx_theme,
			"scene_state": scene_st,
		})
