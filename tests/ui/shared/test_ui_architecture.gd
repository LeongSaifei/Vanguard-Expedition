extends RefCounted
## Architectural contracts for unified low-level UI foundations:
## UIIcons (single icon registry, dual-surface adapter & widget factory),
## UIResources (Glossary-backed presentation metadata), and UI sky/washi primitives.

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIIconsRef = preload("res://scripts/views/shared/icons/ui_icons.gd")
const UIResourcesRef = preload("res://scripts/views/shared/widgets/ui_resources.gd")
const IconPlayer = preload("res://scripts/views/shared/icons/icon_animation_player.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const AchievementContract = preload("res://scripts/contracts/achievement_contract.gd")
const GameModel = preload("res://scripts/models/game_model.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const GameViewScene = preload("res://scenes/ui/game_view.tscn")
const Dock = preload("res://scenes/camp/camp_dock.tscn")
const SkyRibbon = preload("res://scripts/views/shared/widgets/sky_hover_ribbon.gd")
const CampTopbarRibbonsRef = preload("res://scripts/views/camp/dock/camp_topbar_ribbons.gd")
const AlmanacPageRef = preload("res://scripts/views/camp/almanac/almanac_page.gd")
const AlmanacChromeRef = preload("res://scripts/views/camp/almanac/almanac_chrome.gd")
const AlmanacChronicleRef = preload("res://scripts/views/camp/almanac/almanac_chronicle_overlay.gd")
const AlmanacForecastRef = preload("res://scripts/views/camp/almanac/almanac_forecast_view.gd")
const Calendar = preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
const FloatingReminders = preload("res://scripts/contracts/floating_reminders.gd")
const PagePresenter = preload("res://scripts/views/shared/shell/game_page_presenter.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const SeasonalSlips = preload("res://scripts/views/shared/shell/game_view_seasonal_slips.gd")


func run(tree: SceneTree, check: Callable) -> void:
	# 1. Single source of truth for UI icon registry (UI.ICONS aliases UIIcons.SYMBOLS)
	check.call(UI.ICONS == UIIconsRef.SYMBOLS and UI.Icons == UIIconsRef, "arch: UI.ICONS aliases canonical UIIcons.SYMBOLS registry")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons/_generated/source/catalog.json")).icons
	var svg_keys := catalog.keys().filter(func(k): return str(catalog[k].source).get_file() in ["icon.svg", "icon.png"])
	check.call(UIIconsRef.SYMBOLS.size() == svg_keys.size() and svg_keys.all(func(k): return UIIconsRef.has_symbol(str(k))), "arch: UIIcons.SYMBOLS covers 100%% of registered SVG catalog symbols (%d)" % svg_keys.size())

	# 2. Unified resolver handles SVG symbols, resource key aliases, 32x32 ItemIcons, and neighbor keepsakes
	check.call(UIIconsRef.resource_symbol("gold") == "coin" and UIIconsRef.resource_symbol("metals") == "metal", "arch: UIIcons maps canonical resource keys to icon symbols")
	check.call(UIIconsRef.resolve("gold") == UIIconsRef.get_texture("coin") and UIIconsRef.resolve("metals") == UIIconsRef.get_texture("metal"), "arch: UIIcons.resolve aliases resource keys cleanly")
	var item_light := UIIconsRef.resolve("uji_tea_box", &"light")
	var item_dark := UIIconsRef.resolve("uji_tea_box", &"dark")
	check.call(item_light != null and item_dark != null and item_dark != item_light, "arch: UIIcons.resolve supports ItemIcons with cached dark-surface adaptation")
	check.call(UIIconsRef.has_any("uji_tea_box") and UIIconsRef.has_any("gold") and UIIconsRef.has_any("settings"), "arch: UIIcons.has_any spans symbols, resource aliases, and item icons")
	for stage in [AchievementContract.STAGE_ALL, AchievementContract.STAGE_CAMP, AchievementContract.STAGE_TRAINING, AchievementContract.STAGE_JOURNEY, AchievementContract.STAGE_SEASONS, AchievementContract.STAGE_SECRET]:
		var category := UIIconsRef.achievement_category(stage, 24)
		check.call(category != null and category.get_size() == Vector2(24, 24), "arch: UIIcons centralizes the native-size achievement category icon: %d" % stage)

	check.call(UIIconsRef.texture("resources/gold") == UIIconsRef.resolve("gold"), "canonical gold ID resolves its existing symbol")
	check.call(UIIconsRef.texture("resources/gold", &"light", &"inventory") == UIIconsRef.item("coin"), "inventory gold uses the item atlas")
	check.call(UIIconsRef.supports_size("resources/gold", 36, &"inventory")
		and UIIconsRef.texture_at("resources/gold", 36, &"light", &"inventory").get_size() == Vector2(36, 36)
		and not UIIconsRef.supports_size("resources/reward", 36, &"inventory")
		and not UIIconsRef.supports_size("resources/reward", 18, &"inventory"),
		"sized inventory variants require a real tile and reject the ordinary symbol's sizes")
	check.call(UIIconsRef.texture("almanac/weather_16").get_size() == Vector2(16, 16), "procedural sleet resolves by ID")
	check.call(UIIconsRef.texture("achievements/first_party").get_width() == 96, "badge resolves by ID")
	check.call(UIIconsRef.texture("expedition/expedition_outpost") is AtlasTexture, "landmark resolves its packed region")

	var binding := RegisteredIcon.new()
	binding.size_px = 32
	binding.variant = &"inventory"
	binding.icon_id = "resources/gold"
	var bound_rect := TextureRect.new()
	bound_rect.texture = binding
	UIIconsRef.set_surface(bound_rect, &"dark")
	check.call(bound_rect.texture == UIIconsRef.texture_at("resources/gold", 32, &"dark", &"inventory"), "scene texture binding preserves the inventory variant on dark surfaces")
	UIIconsRef.set_surface(bound_rect, &"light")
	check.call(bound_rect.texture == UIIconsRef.texture_at("resources/gold", 32, &"light", &"inventory"), "scene texture binding restores inventory rendition on light surfaces")
	bound_rect.free()
	check.call(UIIconsRef.texture("almanac/season_0").get_width() == 16 and UIIconsRef.texture("almanac/season:0").get_width() == 24, "camp season emblem and collected seasons stamp keep distinct identities")

	# 3. Canonical reverse symbol lookup parity (raw SVG + dark-surface ImageTexture + IconAnimationPlayer)
	var coin_light := UIIconsRef.get_texture("coin", &"light")
	var coin_dark := UIIconsRef.get_texture("coin", &"dark_color")
	check.call(UIIconsRef.symbol_of(coin_light) == "coin" and UIIconsRef.symbol_of(coin_dark) == "coin", "arch: UIIcons.symbol_of resolves both light SVG and dark cached textures")
	check.call(IconPlayer.symbol_for(coin_light) == "coin" and IconPlayer.symbol_for(coin_dark) == "coin", "arch: IconAnimationPlayer.symbol_for delegates cleanly to UIIcons.symbol_of")

	# 4. One-line crisp icon widget factory & button binder (including custom procedural textures)
	var rect := UI.icon_rect("gold", 16, &"dark_color", true)
	check.call(rect.custom_minimum_size == Vector2(16, 16) and rect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and rect.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and rect.stretch_mode == TextureRect.STRETCH_KEEP_CENTERED and rect.mouse_filter == Control.MOUSE_FILTER_PASS and rect.tooltip_text == "金币" and rect.texture == UIIconsRef.texture_at("gold", 16, &"dark_color"), "arch: UI.icon_rect creates crisp pixel-aligned dark-surface TextureRect in one call")
	rect.free()
	var custom_rect := UI.texture_rect(coin_light, 28, true)
	check.call(custom_rect.custom_minimum_size == Vector2(28, 28) and custom_rect.texture == coin_light and custom_rect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and custom_rect.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and custom_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and custom_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "arch: UI.texture_rect wraps arbitrary pixel textures with uniform nearest-neighbor layout")
	custom_rect.free()
	var btn := Button.new()
	UI.button_icon(btn, "settings", 16, &"dark_color")
	check.call(btn.icon == UIIconsRef.texture_at("settings", 16, &"dark_color") and btn.get_theme_constant("icon_max_width") == 16 and btn.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "arch: UI.button_icon applies dual-surface crisp pixel icon cleanly")
	btn.free()

	# 5. Unified UIResources synced 100% with Glossary (zero terminology drift!)
	check.call(UI.Resources == UIResourcesRef and UIResourcesRef.ORDER == Glossary.RESOURCE_ORDER, "arch: UI.Resources matches canonical Glossary.RESOURCE_ORDER")
	var res_entries := UIResourcesRef.entries()
	check.call(res_entries.size() == Glossary.RESOURCE_ORDER.size(), "arch: UIResources.entries covers every resource in Glossary")
	for entry in res_entries:
		var key := String(entry.key)
		check.call(String(entry.name) == Glossary.resource_name(key) and String(entry.tip) == String(Glossary.RESOURCE_SHORT_TIPS[key]), "arch: UIResources entry stays synced with Glossary for " + key)
		check.call(UIResourcesRef.icon(key) == UIIconsRef.resource(key), "arch: UIResources.icon delegates to UIIcons.resource for " + key)
	check.call(UIResourcesRef.compact(12500) == "12.5K" and UIResourcesRef.exact(12500) == "12,500", "arch: UIResources delegates number formatting to CopyFormat")

	# 6. Shared sky-ink & washi primitives
	var lbl := Label.new()
	UI.apply_sky_ink(lbl, UI.SKY_INK, 12)
	check.call(lbl.get_theme_color("font_color").is_equal_approx(UI.SKY_INK) and lbl.get_theme_constant("outline_size") == 1 and lbl.get_theme_constant("shadow_offset_y") == 1 and lbl.get_theme_font_size("font_size") == 12, "arch: UI.apply_sky_ink configures unified floating sky-ink readability")
	lbl.free()
	var slip := UI.sky_slip()
	check.call(slip.border_width_top == 1 and slip.border_width_left == 0 and slip.border_width_bottom == 0, "arch: UI.sky_slip returns canonical borderless smoked-ink veil")
	var hairline := UI.sky_hairline()
	check.call(hairline.custom_minimum_size == Vector2(1, 24) and hairline.get_child_count() == 1, "arch: UI.sky_hairline builds centered whisper sky divider")
	hairline.free()
	check.call(UI.WASHI_TEX != null and UI.WASHI_TEX.get_width() > 0, "arch: UI.WASHI_TEX provides single shared handmade washi grain texture")

	# 7. CampDock consumes canonical Glossary terms via UI.Resources (no stale 晶尘/圣灰/琥珀脂 drift!)
	var dock := Dock.instantiate()
	tree.root.add_child(dock)
	await tree.process_frame
	var dust_tip: String = dock.refs.dust.tooltip_text
	var ash_tip: String = dock.refs.ash.tooltip_text
	var amber_tip: String = dock.refs.amber.tooltip_text
	check.call(dust_tip.is_empty() and ash_tip.is_empty() and amber_tip.is_empty(), "arch: CampDock stock balances show no tooltips")
	dock.queue_free()
	await tree.process_frame

	# 8. Migrated core pages stay free of duplicated WASHI_TEX preloads & hardcoded RESOURCE_SPECS tables
	for migrated in [
		"res://scripts/views/shop_bag/bag_page.gd",
		"res://scripts/views/shop_bag/shop_page.gd",
		"res://scripts/views/shop_bag/shop_craft_chrome.gd",
		"res://scripts/views/codex/codex_items_spread.gd",
		"res://scripts/views/codex/codex_book_chrome.gd",
		"res://scripts/views/camp/almanac/almanac_page.gd",
		"res://scripts/views/camp/camp_management.gd",
		"res://scripts/views/residence/roster_page.gd",
		"res://scripts/views/camp/halls/offline_receipt.gd",
		"res://scripts/views/camp/halls/camp_recruit_dossier.gd",
	]:
		var src := FileAccess.get_file_as_string(migrated)
		check.call(not src.contains("const WASHI_TEX") and not src.contains("const RESOURCE_SPECS") and not src.contains("UI.ICONS.get("), "arch: migrated view uses unified UI.Icons/UI.Resources/UI.draw_washi_grain: " + migrated.get_file())

	# 9. Modular extraction contracts: SkyHoverRibbon + CampTopbarRibbons
	var ribbon := SkyRibbon.new()
	ribbon.configure("TestRibbon", 26.0, 24.0, 160.0, 4)
	ribbon.arrange_in(400.0, 390.0)
	ribbon.visible = true
	var trig := Rect2(310.0, 4.0, 80.0, 22.0)
	check.call(ribbon.get_theme_stylebox("panel") is StyleBoxEmpty and ribbon.position == Vector2(230.0, 26.0) and ribbon.size == Vector2(160.0, 24.0), "arch: SkyHoverRibbon arranges right-aligned boxless Row 2 cleanly inside bounds")
	check.call(ribbon.contains_hover_bridge(Vector2(290.0, 24.0), trig) and not ribbon.contains_hover_bridge(Vector2(10.0, 10.0), trig), "arch: SkyHoverRibbon supports diagonal hover-bridge grace without false positives")
	var action_btn := SkyRibbon.make_action_button("设置", false, Callable())
	check.call(action_btn.text == "设置" and action_btn.get_theme_stylebox("normal") is StyleBoxEmpty and action_btn.get_theme_stylebox("hover") is StyleBoxFlat, "arch: SkyHoverRibbon.make_action_button produces canonical boxless sky-ink button")
	action_btn.free()
	ribbon.free()

	var services := AppServices.new()
	AppServices.push_test_scope(services)
	var preview := GameViewScene.instantiate()
	var notices = preview.seasonal_notice
	preview.free()
	check.call(not is_instance_valid(notices.marker) and not is_instance_valid(notices.banner),
		"unmounted game previews leave no orphan seasonal controls")
	var game := GameViewScene.instantiate()
	tree.root.add_child(game)
	AppServices.pop_test_scope()
	var dock_ribbons: Control = game.camp_dock
	await tree.process_frame
	check.call(dock_ribbons._topbar_ribbons is CampTopbarRibbonsRef and dock_ribbons._materials_popup is SkyRibbon and dock_ribbons._system_popup is SkyRibbon, "arch: CampDock delegates top-bar ribbons to CampTopbarRibbons + SkyHoverRibbon")
	dock_ribbons._open_materials_ribbon()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	tree.root.push_input(esc, true)
	check.call(not dock_ribbons._materials_popup.visible and not game.management_window.visible, "arch: InputRouter closes the open dock ribbon on Escape")
	game.render(GameModel.new().snapshot())
	game._navigate("expedition")
	var snapshot := {"map": Expedition.map_of(0), "waves": 3, "wave": 0, "units": [], "elapsed": 5.0}
	game.expedition.set_battle(snapshot)
	check.call(game.music.track_id.begins_with("region_"), "audio: background combat leaves map music audible")
	game.expedition.team_tabs.view_requested.emit(0)
	var music := game.get_node("CampMusic")
	for key in music.Scores.TRACKS:
		var score: Dictionary = music.Scores.TRACKS[key]
		if key == "battle":
			check.call(score.piano.size() == 16 and score.piano.size() == score.bass.size() and score.piano.size() == score.organ.size() and score.piano.size() == score.answer.size() and score.piano.size() == score.drums.size(), "audio: battle score has four written phrases")
			for bar in score.piano.size():
				check.call(score.piano[bar].size() == 8 and score.bass[bar].size() == 8 and score.answer[bar].size() == 8 and score.organ[bar].size() == 3 and score.drums[bar].length() == 8, "audio: battle parts fit bar %d" % bar)
				for hit in score.drums[bar]:
					check.call(hit == "." or music.Ensemble.BATTLE_DRUMS.has(hit), "audio: playable battle percussion")
			continue
		var pulses: int = score.bass.size()
		check.call(score.arpeggio.size() == pulses and score.rhythm.length() == pulses and score.thirds.size() == score.roots.size(), "audio: accompaniment fits the metre and harmony of " + key)
		for answer in score.answers:
			check.call(answer.size() == pulses, "audio: counter-melody fits the metre of " + key)
		for hit in score.rhythm:
			check.call(hit == "." or music.Ensemble.DRUMS.has(hit), "audio: playable percussion in " + key)
	check.call(music.fighting and music.track_id == "battle", "audio: actual combat selects its own score")
	game.expedition.team_snaps[0] = snapshot.merged({"wave_seconds": 40.0, "wave_elapsed": 30.0, "playback_speed": 2.0})
	check.call(game.expedition.battle_music_context().get("climax", false), "audio: double-speed combat triggers the climax before its real-time deadline")
	var near_finish := {"wave_seconds": 25.0, "wave_elapsed": 8.0, "units": [
		{"team": "red", "hp": 90, "max_hp": 100}, {"team": "blue", "hp": 30, "max_hp": 100}]}
	game.expedition.team_snaps[0] = snapshot.merged(near_finish, true)
	check.call(game.expedition.battle_music_context().get("climax", false), "audio: a wounded last enemy triggers the climax before the timer")
	game.expedition.team_snaps[0] = snapshot
	music.step = 5
	game._navigate("settings")
	check.call(game.music == music and music.track_id == "settings" and not music.fighting, "audio: settings has its own score")
	game._navigate("camp")
	game.pages.camp.open_drawer("", true)
	check.call(music.track_id == "camp", "audio: courtyard uses its own theme")
	game.pages.camp.open_drawer("shop", true)
	check.call(music.track_id == "shop", "audio: shop inside the courtyard selects the shop theme")
	game._navigate("almanac")
	check.call(music.track_id == "almanac", "audio: almanac selects its bell waltz")
	game._navigate("expedition")
	check.call(music.track_id == "battle" and music.step == 5, "audio: return to combat resumes its own place")
	game.expedition.set_battle(snapshot.merged({"finished": true}, true))
	check.call(not music.fighting and music.track_id.begins_with("region_"), "audio: settlement returns to its expedition region")
	game.expedition.set_battle(snapshot)
	var layer: Control = game.expedition.battle_layer
	layer.battle_view.set_pinned_unit("routing-test")
	layer._on_abort_pressed()
	var combat_esc := esc.duplicate() as InputEventKey
	combat_esc.window_id = game.management_window.get_window_id()
	game.management_window.push_input(combat_esc, true)
	check.call(layer.battle_view.get_pinned_unit().is_empty() and layer._retreat_armed, "arch: Escape clears a pinned battle card before retreat confirmation")
	game.management_window.push_input(combat_esc, true)
	check.call(not layer._retreat_armed and game.management_window.visible, "arch: Escape disarms retreat without closing management")

	var cancels := []
	game.expedition.deployment_cancel_requested.connect(func(): cancels.append(true))
	var deployment := snapshot.duplicate()
	deployment.phase = "deploy"
	game.expedition.set_battle(deployment)
	check.call(not music.fighting, "audio: pre-battle deployment stays in preparation music")
	game.management_window.push_input(combat_esc, true)
	check.call(cancels.size() == 1 and game.management_window.visible, "arch: Escape cancels deployment once without closing management")
	await _test_batch_g_shell_regressions(tree, game, services, check)
	game.queue_free()
	await tree.process_frame
	services.dispose()

	# 10. Modular extraction contracts: AlmanacChrome + AlmanacChronicleOverlay + AlmanacForecastView
	check.call(AlmanacPageRef.FolioStyleBox == AlmanacChromeRef.FolioStyleBox and AlmanacPageRef.ForecastDayRow == AlmanacChromeRef.ForecastDayRow and AlmanacPageRef.PageFlipOverlay == AlmanacChromeRef.PageFlipOverlay, "arch: AlmanacPage preserves compatibility aliases to AlmanacChrome classes")
	var overlay := AlmanacChronicleRef.new()
	overlay.refresh({"phenomena": ["rainbow"], "occasions": ["new_year"], "terms": ["立春"]}, "phenomena")
	check.call(overlay.grid.get_child_count() == Calendar.PHENOMENA_CATALOG.size() and overlay.count_label.text.begins_with("1 / "), "arch: AlmanacChronicleOverlay renders phenomena stamp grid standalone")
	overlay.refresh({"phenomena": ["rainbow"], "occasions": ["new_year"], "terms": ["立春"]}, "occasions")
	check.call(overlay.grid.get_child_count() == Calendar.OCCASIONS_CATALOG.size(), "arch: AlmanacChronicleOverlay switches to occasions stamp grid cleanly")
	overlay.free()
	check.call(AlmanacForecastRef.format_clock_min(510.0) == "08:30" and AlmanacForecastRef.format_clock_min(1440.0) == "00:00", "arch: AlmanacForecastView formats 24h clock minutes cleanly")
	var almanac_lines := FileAccess.get_file_as_string("res://scripts/views/camp/almanac/almanac_page.gd").split("\n").size()
	var dock_lines := FileAccess.get_file_as_string("res://scripts/views/camp/dock/camp_dock.gd").split("\n").size()
	check.call(almanac_lines < 2500 and dock_lines < 2300, "arch: almanac_page (%dL) and camp_dock (%dL) stay slimmed after modular extraction" % [almanac_lines, dock_lines])

	# 11. Global :focus-visible gate, refined TooltipPanel & tactile hover styles
	var theme := UI.create()
	var tip_box := theme.get_stylebox("panel", "TooltipPanel")
	var tip_col := theme.get_color("font_color", "TooltipLabel")
	check.call(tip_box != null and String(tip_box.get("style_variant")) == "tooltip" and tip_col.get_luminance() > 0.80, "arch: TooltipPanel uses refined Edo dark-lacquer slip with crisp ivory TooltipLabel")
	var btn_hov := theme.get_stylebox("hover", "Button")
	var quiet_hov := theme.get_stylebox("hover", "QuietButton")
	var tab_hov := theme.get_stylebox("hover", "TabButton")
	var chk_hov := theme.get_stylebox("hover", "CheckButton")
	check.call(String(btn_hov.get("style_variant")) == "button_hover" and String(quiet_hov.get("style_variant")) == "quiet_hover" and String(tab_hov.get("style_variant")) == "tab_hover" and String(chk_hov.get("style_variant")) == "check_hover", "arch: Button/QuietButton/TabButton/CheckButton expose dedicated hover StyleBox variants")
	var prev_kb := UI.is_keyboard_focus_visible()
	UI.set_keyboard_focus_visible(false)
	var ring := UI.focus_ring()
	check.call(not UI.is_keyboard_focus_visible() and String(ring.get("kind")) == "focus", "arch: UI.focus_ring uses SamuraiStyleBox gated by global keyboard_focus_visible")
	UI.set_keyboard_focus_visible(true)
	check.call(UI.is_keyboard_focus_visible(), "arch: UI.set_keyboard_focus_visible toggles keyboard focus visibility cleanly")
	UI.set_keyboard_focus_visible(prev_kb)


func _test_batch_g_shell_regressions(tree: SceneTree, game: Control, services: AppServices, check: Callable) -> void:
	# #44: All 10 festival/wind_chime cues pass UiAudio.play() gate, and camp expansion action ("camp") triggers celebration
	var festival_cues: Array[String] = [
		"festival_taiko_far", "festival_kagura_bell", "festival_sleigh_bell",
		"festival_night_owl", "festival_lantern_whoosh", "festival_market_chime",
		"festival_star_chime", "festival_firework_crackle", "festival_new_year_bell",
		"wind_chime",
	]
	var all_cues_played := true
	for cue: String in festival_cues:
		if not game.ui_audio.play(cue):
			all_cues_played = false
			break
	check.call(all_cues_played, "batch G #44: all 10 camp festival and wind_chime cues pass UiAudio.play() gate")
	game.ui_audio.clear_requested_log()
	game.ui_audio._last_play_by_kind.clear()
	game.play_action_success("camp", "")
	check.call(game.ui_audio.last_requested_kind == "festival_kagura_bell",
		"batch G #44: camp expansion action 'camp' triggers festival_kagura_bell celebration cue")

	# #52.1 & #52.2: Floating shop & codex buttons toggle closed on second click; shop sets window title
	game.expedition.set_battle({})
	game._return_to_camp()
	game._toggle_navigate("shop")
	await tree.process_frame
	var shop_opened: bool = game.management_window.visible and game.active_page == "camp" and String(game.pages.camp.active_drawer) == "shop" and game.management_window.title == Glossary.window_title("shop")
	game._toggle_navigate("shop")
	var shop_closed: bool = not game.management_window.visible
	check.call(shop_opened and shop_closed, "batch G #52: shop toggle sets shop window title and closes management window on second click")
	game._toggle_navigate("codex")
	await tree.process_frame
	var codex_opened: bool = game.management_window.visible and game.active_page == "codex" and game.codex_page != null and game.codex_page.is_detail_open()
	game._toggle_navigate("codex")
	var codex_closed: bool = not game.management_window.visible
	check.call(codex_opened and codex_closed, "batch G #52: codex toggle closes management window on second click even on two-page spreads")

	# #59.2: Non-combat action notices (export blocked / diagnostics) surface in toast while onboarding stays suppressed
	game._navigate("settings")
	game.show_message(CopyCatalog.HELP["export_blocked_test"])
	var blocked_shown: bool = game.refs.toast.visible and game.refs.toast.text == CopyCatalog.HELP["export_blocked_test"]
	services.notifications.notify("已导出诊断包至 user://diagnostics/test.json", &"diagnostics", "", 0)
	var diag_shown: bool = game.refs.toast.visible and game.refs.toast.text.contains("诊断包")
	game.show_message("点击营地设施进行管理；从远征入口准备出发。")
	var onboarding_hidden: bool = not game.refs.toast.visible
	check.call(blocked_shown and diag_shown and onboarding_hidden, "batch G #59: user-triggered notices render in toast while passive onboarding remains suppressed")

	# #59.3: FloatingStatus lights camp badge for festival_ritual and clicking reminder closes old camp drawer
	var ritual_snap := GameModel.new().snapshot()
	ritual_snap.camp.action.ok = false
	ritual_snap.camp_npcs.has_attention = false
	ritual_snap.metals = 0
	ritual_snap.camp_hub.ritual_active = true
	ritual_snap.camp_hub.ritual_claimed = false
	game.floating_status.present_reminders(ritual_snap)
	var has_ritual_dot: bool = int(game.floating_status._attention_map.get("camp", 0)) == 1
	game._navigate("camp")
	game.pages.camp.open_drawer("store", true)
	game._open_floating_reminder("festival_ritual")
	var closing_from_camp: bool = game.active_page == "camp" and String(game.pages.camp._effective_room()).is_empty()
	game.pages.camp.open_drawer("store", true)
	game._navigate("settings")
	game._open_floating_reminder("festival_ritual")
	check.call(has_ritual_dot and closing_from_camp and game.active_page == "camp" and String(game.pages.camp.active_drawer).is_empty(),
		"batch G #59: festival_ritual lights FloatingStatus camp badge and reminder click closes open camp drawer")

	# #62: FloatingReminders reads camp.action.ok and GamePagePresenter reads members[id].actions.forge.ok
	var rich_model := GameModel.new()
	rich_model.state.gold = 99999
	rich_model.state.wood = 99999
	rich_model.state.materials["iron"] = 999
	var rich_snap := rich_model.snapshot()
	var rem62 := FloatingReminders.collect(rich_snap, 0)
	var sig62 := FloatingReminders.dock_signals(rich_snap, 0)
	var whisp62 := PagePresenter._facility_whispers(rich_snap, sig62, game.camp_dock)
	check.call(rem62.has("expansion") and bool(sig62.upgrade_ready) and String(whisp62.forge) != GameText.camp_ui("camp_dock.whisper.forge_idle"),
		"batch G #62: reminders, dock upgrade badge, and forge whispers read live snapshot keys (camp.action.ok / members.actions.forge.ok)")

	# #65: climate_chronicle.spells survives apply_preferences round-trip into view and codex_page
	game.apply_preferences({
		"climate_chronicle": {
			"phenomena": ["aurora"],
			"terms": ["立春"],
			"occasions": ["new_year"],
			"spells": ["sakura_blizzard", "plum_rain"],
		},
	})
	var spells_view: Array = game.climate_chronicle.get("spells", [])
	var spells_codex: Array = game.codex_page.climate_chronicle.get("spells", []) if game.codex_page != null else []
	check.call(spells_view == ["sakura_blizzard", "plum_rain"] and spells_codex == ["sakura_blizzard", "plum_rain"],
		"batch G #65: apply_preferences preserves climate_chronicle.spells across view and codex")

	# #67: Management window size stays identical between full dock and compact FloatingStatus mode
	game.window_mode.screen_metrics = func(_s: int) -> Dictionary: return {"usable": Rect2i(0, 0, 1440, 860), "scale": 1.0}
	game.window_mode.dock_anchored = true
	game._set_compact(false)
	game._navigate("settings")
	var full_mgmt_size: Vector2i = game.management_window.size
	game._set_compact(true)
	game._navigate("settings")
	var compact_mgmt_size: Vector2i = game.management_window.size
	game.window_mode.screen_metrics = Callable()
	game._set_compact(false)
	check.call(full_mgmt_size == compact_mgmt_size,
		"batch G #67: management window keeps identical size in compact FloatingStatus mode (%s == %s)" % [compact_mgmt_size, full_mgmt_size])

	# #79: Coinciding occasion + major solar term Day 1 does not swallow the solar term slip
	var saved_cond: Dictionary = game.camp_dock.conditions.duplicate(true)
	game.pages.settings.seasonal_mode.select(0)
	game._seasonal_slip_primed = true
	game._last_slip_day = 1
	game._last_slip_occ = ""
	game._last_slip_term = "大寒"
	game.camp_dock.conditions = saved_cond.merged({
		"day": 1, "season": 0, "weather": 0,
		"occasion_id": "caravan_market", "occasion_name": "行商集市", "occasion_kind": "event",
		"solar_term_major": true, "solar_term_day": 1, "solar_term_name": "立春",
		"solar_term_hint": "春回", "solar_term_phenology": "东风解冻", "solar_term_custom": "迎春",
	}, true)
	SeasonalSlips.check_seasonal_arrival_slips(game)
	var caravan_allows_term: bool = game.seasonal_slip_mgmt != null and game.seasonal_notice.latest[0] == "立春"
	game._last_slip_occ = ""
	game._last_slip_term = "大寒"
	game.camp_dock.conditions["occasion_id"] = "new_year"
	game.camp_dock.conditions["occasion_name"] = "元旦"
	game.camp_dock.conditions["occasion_kind"] = "festival"
	SeasonalSlips.check_seasonal_arrival_slips(game)
	var fest_kept_term_unseen: bool = game.seasonal_notice.latest[0] == "元旦" and game._last_slip_term == "大寒"
	SeasonalSlips.check_seasonal_arrival_slips(game)
	var term_after_fest: bool = game.seasonal_notice.latest[0] == "立春"
	check.call(game.seasonal_notice.marker.visible and not game.seasonal_showcase_window.visible, "Natural arrivals mark the almanac without a topmost window")
	check.call(game.seasonal_notice.read_latest(game) and game.seasonal_slip_mgmt.current_title() == "立春", "Explicit almanac click reopens the latest event")
	game.seasonal_slip_mgmt.dismiss(false)
	game.pages.settings.seasonal_mode.select(2)
	game._last_slip_term = ""
	SeasonalSlips.check_seasonal_arrival_slips(game)
	check.call(not game.seasonal_notice.marker.visible and not game.seasonal_notice.banner.visible, "Silent arrivals skip notices")
	game.pages.settings.seasonal_mode.select(0)
	game.camp_dock.conditions = saved_cond
	if is_instance_valid(game.seasonal_showcase_window):
		game.seasonal_showcase_window.visible = false
	check.call(caravan_allows_term and fest_kept_term_unseen and term_after_fest,
		"batch G #79: coinciding caravan_market or festival does not swallow major solar term Day-1 slip")

	# #87 & #90: npc_overlays respects PRIORITY_MODAL, closes on navigate/return_to_camp, and receives reduced-motion broadcast
	game._navigate("camp")
	game.npc_overlays.date_tray.open_for("innkeeper_osuzu")
	game.show_modal("确认提示", "测试模态框优先级")
	var esc_handled_modal: bool = game._handle_back_action(true, true)
	var modal_first_ok: bool = esc_handled_modal and not game.modal.visible and game.npc_overlays.date_tray.is_open
	var esc_handled_tray: bool = game._handle_back_action(true, true)
	var tray_second_ok: bool = esc_handled_tray and not game.npc_overlays.date_tray.is_open
	game.npc_overlays.date_tray.open_for("innkeeper_osuzu")
	game._navigate("settings")
	var closed_on_nav: bool = not game.npc_overlays.date_tray.is_open
	game.npc_overlays.date_tray.open_for("innkeeper_osuzu")
	game._return_to_camp()
	var closed_on_return: bool = not game.npc_overlays.date_tray.is_open
	check.call(modal_first_ok and tray_second_ok and closed_on_nav and closed_on_return,
		"batch G #87: npc_overlays yields to PRIORITY_MODAL and closes on page switch or return to camp")

	game._navigate("camp")
	game.refs.motion.set_pressed_no_signal(false)
	game._sync_portrait_playback()
	game.npc_overlays.wedding_ceremony.begin_wedding("innkeeper_osuzu", "测试同心")
	var petals_before: int = game.npc_overlays.wedding_ceremony._petals.size()
	game.refs.motion.set_pressed_no_signal(true)
	game._sync_portrait_playback()
	var motion_broadcast_ok: bool = (
		petals_before > 0
		and not game.npc_overlays.motion_enabled
		and not game.npc_overlays.wedding_ceremony.motion_enabled
		and game.npc_overlays.wedding_ceremony._petals.is_empty()
	)
	game.npc_overlays.close_all(true)
	game.refs.motion.set_pressed_no_signal(false)
	game._sync_portrait_playback()
	check.call(motion_broadcast_ok, "batch G #90: PageRegistry motion broadcast disables CampNpcOverlays animations under reduced motion")

	# #88: M key toggles master mute globally except during expedition battle settlement
	game._navigate("settings")
	game.master_volume = 80
	game._apply_master_volume()
	var m_ev := InputEventKey.new()
	m_ev.keycode = KEY_M
	m_ev.pressed = true
	game._handle_input(m_ev, game.management_window)
	var muted_by_m: bool = game.master_volume == 0
	game._handle_input(m_ev, game.management_window)
	var unmuted_by_m: bool = game.master_volume == 80
	game._navigate("expedition")
	game.expedition.battle_layer.settle_panel.visible = true
	game.expedition.battle_layer.settle_map_button.visible = true
	game.expedition.battle_layer.settle_map_button.disabled = false
	game._handle_input(m_ev, game.management_window)
	var skipped_in_settle: bool = game.master_volume == 80
	game.expedition.battle_layer.settle_panel.visible = false
	check.call(muted_by_m and unmuted_by_m and skipped_in_settle,
		"batch G #88: InputActions.TOGGLE_MUTE (M) toggles master mute and yields to expedition settlement M hotkey")

	# #89: Expedition pre-battle formation uses F (no dead KEY_B conflict with global nav_bag)
	game._navigate("expedition")
	game.expedition.set_battle({})
	var f_ev := InputEventKey.new()
	f_ev.keycode = KEY_F
	f_ev.pressed = true
	var b_ev := InputEventKey.new()
	b_ev.keycode = KEY_B
	b_ev.pressed = true
	var exp_b_ignored: bool = not game.expedition.handle_shortcut(b_ev, game.management_window)
	var roster_before: bool = game.expedition.dual_roster.visible
	var exp_f_handled: bool = game.expedition.handle_shortcut(f_ev, game.management_window)
	var roster_toggled: bool = game.expedition.dual_roster.visible != roster_before
	if game.expedition.dual_roster.visible:
		game.expedition.close_dual_roster()
	game._handle_input(b_ev, game.management_window)
	var b_opens_bag: bool = game.active_page == "bag"
	check.call(exp_b_ignored and exp_f_handled and roster_toggled and b_opens_bag,
		"batch G #89: expedition formation uses F cleanly while B routes to global nav_bag")
