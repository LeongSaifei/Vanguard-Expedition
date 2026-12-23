extends RefCounted
## Settings preference application and serialization helpers for GameView.

const WindowMode = preload("res://scripts/views/shared/shell/window_mode.gd")
const AlmanacContract = preload("res://scripts/contracts/almanac_contract.gd")
const SCALE_OPTIONS := WindowMode.SCALE_OPTIONS


static func apply_preferences(view: Control, values: Dictionary) -> void:
	var environment: Variant = values.get("camp_environment", {})
	view.pages.settings.set_developer_mode(environment is Dictionary and environment.get("developer", false) == true)
	var thunder: Variant = values.get("thunder_enabled", true)
	view.refs.thunder.set_pressed_no_signal(thunder if thunder is bool else true)
	view.camp_dock.set_thunder_enabled(view.refs.thunder.button_pressed)
	var precip: Variant = values.get("precipitation_enabled", true)
	var precip_on: bool = precip if precip is bool else true
	if view.refs.has("precipitation"): view.refs.precipitation.set_pressed_no_signal(precip_on)
	view.camp_dock.set_precipitation_enabled(precip_on)
	var leaves: Variant = values.get("seasonal_particles_enabled", true)
	var leaves_on: bool = leaves if leaves is bool else true
	if view.refs.has("seasonal_particles"): view.refs.seasonal_particles.set_pressed_no_signal(leaves_on)
	view.camp_dock.set_seasonal_particles_enabled(leaves_on)
	var fdecor: Variant = values.get("festival_decor_enabled", true)
	var fdecor_on: bool = fdecor if fdecor is bool else true
	if view.refs.has("festival_decor"): view.refs.festival_decor.set_pressed_no_signal(fdecor_on)
	view.camp_dock.set_festival_decor_enabled(fdecor_on)
	if view.pages.has("camp") and view.pages.camp.has_method("set_festival_decor_enabled"):
		view.pages.camp.set_festival_decor_enabled(fdecor_on)
	var dl_mode := String(values.get("daylight_mode", "cycle"))
	view.camp_dock.set_daylight_mode(dl_mode)
	view.pages.settings.show_daylight_mode(view.camp_dock.daylight_mode)
	var bubbles_pref: Variant = values.get("villager_bubbles_enabled", true)
	view.villager_bubbles_enabled = bubbles_pref if bubbles_pref is bool else true
	if view.refs.has("villager_bubbles"): view.refs.villager_bubbles.set_pressed_no_signal(view.villager_bubbles_enabled)
	view.camp_dock.set_villager_bubbles_enabled(view.villager_bubbles_enabled)
	var notice: Variant = values.get("seasonal_mode", 0)
	view.pages.settings.seasonal_mode.select(notice if notice is int and notice in [0, 1, 2] else 0)
	var confirm: Variant = values.get("confirm_aptitude_reroll", true)
	view.pages.settings.confirm_aptitude_reroll.set_pressed_no_signal(confirm if confirm is bool else true)
	var sc_pref: Variant = values.get("start_compact", false)
	view.start_compact_enabled = sc_pref if sc_pref is bool else false
	if view.refs.has("start_compact"): view.refs.start_compact.set_pressed_no_signal(view.start_compact_enabled)
	var ambient_audio_pref: Variant = values.get("ambient_audio_enabled", true)
	var amb_on: bool = ambient_audio_pref if ambient_audio_pref is bool else true
	if view.refs.has("ambient_audio"):
		view.refs.ambient_audio.set_pressed_no_signal(amb_on)
	view._apply_ambient_audio(amb_on)
	var stored_chronicle: Variant = values.get("climate_chronicle", {})
	if stored_chronicle is Dictionary:
		view.climate_chronicle = AlmanacContract.normalize_chronicle(stored_chronicle)
		if view.codex_page != null and view.codex_page.has_method("set_climate_chronicle"):
			view.codex_page.set_climate_chronicle(view.climate_chronicle)
	var stored_favs: Variant = values.get("codex_favorites", {})
	if stored_favs is Dictionary:
		view.codex_favorites = stored_favs.duplicate(true)
		if view.codex_page != null and view.codex_page.has_method("set_favorites"):
			view.codex_page.set_favorites(view.codex_favorites)
	view.camp_dock.restore_environment(values)
	var pinned: Variant = values.get("pinned", false)
	var dock_pin: Variant = values.get("dock_pinned", true)
	var motion: Variant = values.get("reduce_motion", preload("res://scripts/services/preferences_store.gd").os_prefers_reduced_motion())
	var saved_fps: Variant = values.get("fps_cap", 60)
	var saved_vol: Variant = values.get("master_volume", 100)
	var saved_sfx: Variant = values.get("ui_sfx_enabled", true)
	view.fps_cap = 30 if (saved_fps is int or saved_fps is float) and int(saved_fps) <= 30 else 60
	view.master_volume = clampi(int(saved_vol), 0, 100) if (saved_vol is int or saved_vol is float) else 100
	if view.master_volume > 0:
		view._last_nonzero_volume = view.master_volume
	view.ui_sfx_enabled = saved_sfx if saved_sfx is bool else true
	view.pages.settings.show_fps(view.fps_cap)
	if view.refs.has("dock_pinned"):
		view.refs.dock_pinned.set_pressed_no_signal(dock_pin if dock_pin is bool else true)
	view.refs.pinned.set_pressed_no_signal(pinned if pinned is bool else false)
	view.refs.motion.set_pressed_no_signal(motion if motion is bool else false)
	if view.refs.has("master_volume"):
		view.refs.master_volume.set_value_no_signal(float(view.master_volume))
	if view.refs.has("ui_sfx"):
		view.refs.ui_sfx.set_pressed_no_signal(view.ui_sfx_enabled)
	view.pages.settings.sync_switches()
	view.pages.settings.show_volume(view.master_volume)
	var sound_preferences := {
		"master_volume": view.master_volume,
		"ui_volume": int(values.get("ui_volume", 100)),
		"sfx_volume": int(values.get("sfx_volume", 100)),
		"ambient_volume": int(values.get("ambient_volume", 100)),
		"ui_sfx_enabled": view.ui_sfx_enabled,
		"ambient_audio_enabled": amb_on,
		"thunder_enabled": view.refs.thunder.button_pressed,
	}
	for key in ["bgm_volume", "battle_audio_enabled"]:
		if values.has(key): sound_preferences[key] = values[key]
	view._services().audio.apply_preferences(sound_preferences)
	view._show_audio_channels()
	view._apply_fps_cap()
	view._sync_portrait_playback()
	view.window_mode.set_dock_pinned(view.refs.dock_pinned.button_pressed if view.refs.has("dock_pinned") else true)
	view.window_mode.set_pinned(view.management_window, view.refs.pinned.button_pressed)
	# Old DPI overrides must not become camp-size preferences.
	var scale: Variant = values.get("dock_scale", 0.0)
	var index := SCALE_OPTIONS.find(float(scale)) if scale is float or scale is int else 0
	view.refs.ui_scale.select(maxi(index, 0))
	view.window_mode.set_scale(SCALE_OPTIONS[maxi(index, 0)])
	view.pages.settings.sync_display_preview(
		SCALE_OPTIONS[maxi(index, 0)],
		view.refs.pinned.button_pressed,
		view.refs.motion.button_pressed,
		view.refs.dock_pinned.button_pressed if view.refs.has("dock_pinned") else true)
	view.window_mode.start_at_bottom()
	view._sync_dock_mode()


static func get_preferences(view: Control) -> Dictionary:
	var amb_enabled: bool = view.refs.ambient_audio.button_pressed if view.refs.has("ambient_audio") else view.camp_dock.ambient_audio_enabled
	var audio_prefs = view._services().audio.export_preferences()
	return {
		"pinned": view.refs.pinned.button_pressed,
		"dock_pinned": view.refs.dock_pinned.button_pressed if view.refs.has("dock_pinned") else true,
		"start_compact": view.start_compact_enabled,
		"seasonal_mode": view.pages.settings.seasonal_mode.selected,
		"confirm_aptitude_reroll": view.pages.settings.confirm_aptitude_reroll.button_pressed,
		"villager_bubbles_enabled": view.villager_bubbles_enabled,
		"daylight_mode": view.camp_dock.daylight_mode,
		"thunder_enabled": view.refs.thunder.button_pressed,
		"precipitation_enabled": view.refs.precipitation.button_pressed if view.refs.has("precipitation") else view.camp_dock.precipitation_enabled,
		"seasonal_particles_enabled": view.refs.seasonal_particles.button_pressed if view.refs.has("seasonal_particles") else view.camp_dock.seasonal_particles_enabled,
		"festival_decor_enabled": view.refs.festival_decor.button_pressed if view.refs.has("festival_decor") else view.camp_dock.festival_decor_enabled,
		"ambient_audio_enabled": amb_enabled,
		"reduce_motion": view.refs.motion.button_pressed,
		"dock_scale": view.window_mode.ui_scale,
		"fps_cap": view.fps_cap,
		"master_volume": view.master_volume,
		"ui_volume": int(audio_prefs.get("ui_volume", 100)),
		"sfx_volume": int(audio_prefs.get("sfx_volume", 100)),
		"ambient_volume": int(audio_prefs.get("ambient_volume", 100)),
		"battle_audio_enabled": audio_prefs.battle_audio_enabled,
		"bgm_volume": int(audio_prefs.get("bgm_volume", 100)),
		"ui_sfx_enabled": view.ui_sfx_enabled,
		"camp_clock_offset": view.camp_dock.clock_offset_seconds,
		"climate_chronicle": view.climate_chronicle.duplicate(true),
		"codex_favorites": view.codex_favorites.duplicate(true),
		"camp_environment": {"calendar_version": 2, "origin": view.camp_dock.calendar.origin, "developer": view.pages.settings.advanced_open,
			"season": view.camp_dock.calendar.season_override, "weather": view.camp_dock.calendar.weather_override,
			"overrides": view.camp_dock.calendar.overrides.duplicate(),
			"weather_prayer": view.camp_dock.calendar.weather_prayer_state(),
			"leaf_piles": view.camp_dock.scenery.get_node("FallingLeaves").snapshot(view.camp_dock.conditions.day),
			"transition": view.camp_dock.weather.snapshot(view.camp_dock.conditions.day)}}
