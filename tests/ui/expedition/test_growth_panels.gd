extends RefCounted
## 养成面板的挂载点。
##
## 这两块是组员的新 UI 里没有的（他们删了工坊页、也没有天赋概念），
## 是我们这边"嫁接"上去的：天赋块插在旅团档案的属性行之后，材料栏挂在营地页顶部。
## 它们的挂载逻辑按"元数据/属性值"定位而不是按节点名，所以每次同步 main 之后
## 都可能悄悄挂空 —— 一旦挂空，玩家看到的就是"养成不见了"，而逻辑测试全绿。
## 所以这里按真实场景把它们钉住。

const Game = preload("res://scenes/ui/game_view.tscn")


const LobbyFixture = preload("res://tests/gameplay/test_lobby.gd")


func run(tree: SceneTree, check: Callable) -> void:
	check_class_growth(check)
	var game := Game.instantiate()
	tree.root.add_child(game)
	await tree.process_frame

	var block: Node = game.talent_block
	check.call(block != null, "growth: the talent block is mounted at all")
	if block != null:
		check.call(game.pages.roster.is_ancestor_of(block),
			"growth: the talent block lives inside the roster page")
		var _interval: Node = game.refs.stat_values.interval
		var rows: Node = game.refs.roster_browser.journal_view.content.get_node("Attributes")
		check.call(block.get_parent() == rows.get_parent(),
			"growth: the talent block shares the archive column with the attribute rows")
		check.call(block.get_index() == rows.get_index() + 1,
			"growth: the talent block follows the attribute rows and precedes the skill block")

	var strip: Node = game.forge_materials
	check.call(strip != null, "growth: the material strip is mounted at all")
	if strip != null:
		check.call(game.pages.camp.is_ancestor_of(strip),
			"growth: the material strip lives inside the camp page")

	# 个人 +0→+10 强化仍在居所成员档案中管理，锻造坊作为独立工坊页承载刀铭、熔炉、研造与油膏。
	check.call(game.pages.has("forge") and game.nav.has("achievements") and not game.pages.has("achievements"),
		"growth: the forge workshop is ready and achievements have a lazy entrance")
	var model = preload("res://scripts/models/game_model.gd").new()
	game.render(model.snapshot())
	game._navigate("roster")
	var hall = game.pages.roster.hall_stage
	check.call(hall != null and not game.refs.roster_browser.is_drawer_open(),
		"residence opens in panoramic Scheme A hall mode with right drawer closed until a hero is clicked")
	check.call(hall.floor_count() == 1 and hall.floor_info(0).is_owned_floor and hall.floor_info(0).entries.size() == model.state.roster.size() and not hall._stair_up_rect.has_area(),
		"residence defaults to showing only recruited members on Floor 1 while Camp Lv.1-14 locks upper floors")
	var high_camp_snap := model.snapshot()
	high_camp_snap["camp"]["level"] = 15
	high_camp_snap["residence_floors_unlocked"] = 2
	high_camp_snap["residence_next_floor_camp"] = -1
	game.render(high_camp_snap)
	check.call(hall.floor_count() == 2 and hall.floor_info(1).is_owned_floor,
		"expanding camp to Lv.15 unlocks Floor 2 in Residence Hall")
	hall.go_to_floor(1, false)
	check.call(hall.current_floor == 1, "residence supports climbing upstairs once Floor 2 is unlocked by camp level")
	hall.go_to_floor(0, false)
	game.render(model.snapshot())
	game._select_hero("knight")
	check.call(game.active_page == "roster" and game.refs.roster_browser.is_drawer_open() and game.refs.gear_panel.visible,
		"residence owns member management and opens the right attribute/upgrade drawer when a hero is selected")
	var lvl_before: int = model.member_by_id("knight").level
	model.state.gold = 99999
	model.upgrade("knight")
	game.render(model.snapshot())
	check.call(model.member_by_id("knight").level == lvl_before + 1 and hall.has_active_celebration(),
		"residence triggers dedicated on-character level-up celebration VFX when upgrading a hero")

	# #55: Residence classic progression UI (breakthrough -> spec -> awaken) & five-class non-duplication
	var prog_actions: Array = []
	var prog_cb := func(act: String, pid: String) -> void:
		prog_actions.append([act, pid])
		model.execute(act, pid)
		game.render(model.snapshot())
	game.action_requested.connect(prog_cb)
	model.state.camp = 12
	model.state.metals = 2
	model.member_by_id("knight").level = 10
	game.render(model.snapshot())
	game._select_hero("knight")
	await tree.process_frame
	var prog_block: Node = game.pages.roster.progression_block
	var br_btn: Button = game.pages.roster.breakthrough_btn
	check.call(prog_block != null and prog_block.visible and br_btn != null and br_btn.visible and not br_btn.disabled,
		"residence #55: breakthrough button is visible and enabled at Lv 5+ with mithril")
	br_btn.pressed.emit()
	await tree.process_frame
	check.call(bool(model.member_by_id("knight").broken) and model.state.achievements.has("break_first"),
		"residence #55: clicking breakthrough executes model breakthrough and unlocks break_first")
	var spec_btn := game.pages.roster.spec_choices_box.get_node_or_null("SpecChoice_bulwark") as Button
	check.call(spec_btn != null and spec_btn.visible and not spec_btn.disabled,
		"residence #55: spec choice buttons appear after breakthrough")
	if spec_btn != null:
		spec_btn.pressed.emit()
		await tree.process_frame
	check.call(String(model.member_by_id("knight").spec) == "bulwark" and model.state.achievements.has("spec_first"),
		"residence #55: clicking spec choice commits specialization and unlocks spec_first")
	var aw_btn: Button = game.pages.roster.awaken_btn
	check.call(aw_btn != null and aw_btn.visible and not aw_btn.disabled,
		"residence #55: awaken button is visible and enabled at Lv 10+ with mithril")
	aw_btn.pressed.emit()
	await tree.process_frame
	check.call(bool(model.member_by_id("knight").awakened) and model.state.achievements.has("awakened") and not game.pages.roster.awaken_row.visible and not aw_btn.is_visible_in_tree(),
		"residence #55: clicking awaken completes awakening, unlocks awakened achievement, and hides button")
	game.action_requested.disconnect(prog_cb)
	var fc_snap := model.snapshot()
	fc_snap.members["knight"].hero["design_role"] = "guard"
	game.render(fc_snap)
	check.call(not prog_block.visible,
		"residence #55: ProgressionBlock stays hidden when hero uses five-class progression")
	model.state.camp = 1
	model.state.metals = 0
	model.member_by_id("knight").level = lvl_before + 1
	model.member_by_id("knight").broken = false
	model.member_by_id("knight").spec = ""
	model.member_by_id("knight").awakened = false
	game.render(model.snapshot())

	check.call(not game.nav.forge.disabled and game.nav.forge.visible and game.nav.forge.get_node("Plaque").visible,
		"smith building is enabled on camp dock with its visible plaque")
	var selected: String = game.selected_hero
	var filter_index: int = game.roster_filter
	game._navigate("camp")
	game._navigate("forge")
	check.call(game.active_page == "forge" and game.selected_hero == selected and game.roster_filter == filter_index,
		"navigating to forge workshop opens the smithy without disturbing residence selection")
	game._return_to_camp()
	game.nav.forge.pressed.emit()
	check.call(game.management_window.visible and game.active_page == "forge",
		"smith entrance opens the forge workshop when pressed")
	game.nav.forge.pressed.emit()
	check.call(not game.management_window.visible,
		"re-clicking the smith building while in forge workshop returns cleanly to camp")
	model.state.camp = 8
	model.state.gold = 0
	model.state.wood = 0
	model.state.materials["iron"] = 0
	game.render(model.snapshot())
	game._navigate("camp")
	await tree.process_frame
	var page = game.pages.camp
	check.call(page.overview.get_node("Income/Gold/Amount").text == "240" and game.refs.camp_upgrade.disabled, "camp overview: hourly income and expansion availability come from the model")
	var costs: HFlowContainer = page.expansion.get_node("Costs")
	var first_cost := costs.get_child(0)
	var snapshot: Dictionary = model.snapshot()
	page.present(snapshot)
	var gold_gap: int = snapshot.camp.upgrade.gold - snapshot.gold
	check.call(costs.get_child_count() == 3 and costs.get_child(0) == first_cost and first_cost.tooltip_text == "还差 %s 金币" % page._number(gold_gap), "camp overview: unchanged costs keep stable controls and disclose exact shortages")
	check.call(not game.refs.has("history") and not page.has_node("Scroll/Content/JournalToggle"), "camp overview: retired journal is absent from saved and runtime UI")
	game.show_message("营地设计验证")
	check.call(game.events.back()=="营地设计验证", "camp overview: deleting the journal preserves ordinary notification delivery")
	var header: HBoxContainer = game.camp_dock.get_node("CampBadge")
	var badge = header.get_node("Level")
	game.set_save_status("保存失败", true)
	await tree.process_frame
	check.call(header.is_visible_in_tree() and badge.number.text == "8" and badge.stamp.text == "Lv" and not header.is_ancestor_of(game.refs.toast), "camp level stays visible through activity and save feedback")
	var content: Rect2 = header.get_node("Caption").get_global_rect().merge(badge.get_global_rect())
	var left_inset: float = content.position.x - game.camp_dock.get_global_rect().position.x
	check.call(is_equal_approx(left_inset, 8.0) and absf(content.get_center().y - header.get_global_rect().get_center().y) <= 1, "camp caption has a small left margin and the level group stays vertically centered")
	model.state.camp = 12
	game.render(model.snapshot())
	check.call(badge.number.text == "12", "camp level stamp follows the model across a change to two digits")
	check.call(not costs.visible and game.refs.camp_upgrade.disabled and page.expansion.get_node("NextLevel").text == "当前上限已满", "camp overview: the region ceiling replaces costs with the actual progression gate")
	page.set_motion_enabled(false)
	var art = page.art
	check.call(not art.is_processing() and art.elapsed == 0 and preload("res://scripts/views/shared/rendering/ui_motion.gd").global_motion_enabled() == 0.0 and not page.storehouse_stage.is_processing(), "camp overview: reduced motion freezes building light, smoke, wind and storehouse transport")
	var matching_windows := true
	var matching_textures := true
	var tiers := {}
	var facility_textures := {
		"Roster/Inn": {},
		"Forge/Forge": {},
		"Camp/ThatchHouse": {},
		"Achievements/GoldenPavilion": {},
		"Pvp/PalisadeGate": {},
		"Pvp/Watchtower": {},
	}
	for level in range(1, 40):
		art.set_level(level)
		game.camp_dock.set_headquarters_level(level)
		var overview_mask = art.get_node("House").material.get_shader_parameter("light_mask")
		var dock_mask = game.camp_dock.get_node("Camp/ThatchHouse").material.get_shader_parameter("light_mask")
		matching_windows = matching_windows and overview_mask != null and overview_mask == dock_mask
		var overview_tex: Texture2D = art.get_node("House").texture
		var dock_tex: Texture2D = game.camp_dock.get_node("Camp/ThatchHouse").texture
		matching_textures = matching_textures and overview_tex != null and overview_tex == dock_tex
		tiers[art.stage_name()] = true
		if level in [1, 6, 12, 21, 30]:
			for path in facility_textures:
				var tex: Texture2D = game.camp_dock.get_node(path).texture
				if tex is ImageTexture:
					facility_textures[path][tex] = true
	check.call(tiers.size() == 5 and matching_textures, "camp overview: procedural headquarters generates all 5 architectural tiers and shares identical textures with CampDock across Lv.1..39")
	var all_five_evolve := true
	for path in facility_textures:
		all_five_evolve = all_five_evolve and facility_textures[path].size() == 5
	check.call(all_five_evolve, "camp dock: all 5 facilities render procedural pixel art and upgrade across all 5 tiers with headquarters level")
	var v_layer = game.camp_dock.villagers
	check.call(v_layer != null and v_layer.residents.size() >= 8 and v_layer.commuters.size() >= 8 and v_layer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "camp dock: living miniature villagers dwell, work at facilities and commute between doorways without blocking input")
	var start_x: float = float(v_layer.commuters[0].x)
	for _step in range(30):
		v_layer._process(0.05)
	check.call(not is_equal_approx(float(v_layer.commuters[0].x), start_x) or String(v_layer.commuters[0].state) != "walk", "camp dock: commuting villagers actively walk and enter/exit facility doors over time")
	game.camp_dock.set_motion_enabled(false)
	check.call(not v_layer.is_processing(), "camp dock: reduced motion freezes villager simulation")
	game.camp_dock.set_motion_enabled(true)
	check.call(matching_windows, "dock and overview select the matching window mask at every headquarters level")
	check.call(art.get_node("House").texture.get_size() == Vector2(160, 140), "camp overview: procedural headquarters uses a fixed crisp pixel canvas and grounded baseline")
	check.call(art.storehouse_sprite != null and art.recruit_sprite != null, "camp courtyard mounts all three procedural buildings (main hall, storehouse, recruitment pavilion)")
	var store_tiers := {}
	var recruit_tiers := {}
	for lvl in [1, 6, 12, 21, 30]:
		art.set_level(lvl)
		store_tiers[art.storehouse_sprite.texture] = true
		recruit_tiers[art.recruit_sprite.texture] = true
	check.call(store_tiers.size() == 5 and recruit_tiers.size() == 5, "camp courtyard: left storehouse and right tea pavilion evolve across all 5 tiers synced to headquarters level")
	# Unified lighting & late-night lights-out across all 3 courtyard buildings
	art.set_environment(Vector3(0.85, 0.0, 0.0), 0, 0.0, 20.0 * 60.0)
	var eve_hq_w: float = art.get_node("House").material.get_shader_parameter("window_lit")
	var eve_st_w: float = art.storehouse_sprite.material.get_shader_parameter("window_lit")
	var eve_rc_w: float = art.recruit_sprite.material.get_shader_parameter("window_lit")
	check.call(eve_hq_w > 0.8 and eve_st_w > 0.8 and eve_rc_w > 0.8, "camp courtyard: evening lights illuminate windows across all three buildings")
	art.set_environment(Vector3(0.95, 0.0, 0.0), 0, 0.0, 1.5 * 60.0)
	var late_hq_w: float = art.get_node("House").material.get_shader_parameter("window_lit")
	var late_st_w: float = art.storehouse_sprite.material.get_shader_parameter("window_lit")
	var late_rc_w: float = art.recruit_sprite.material.get_shader_parameter("window_lit")
	var late_st_p: float = art.storehouse_sprite.material.get_shader_parameter("plaque_lit")
	var late_rc_p: float = art.recruit_sprite.material.get_shader_parameter("plaque_lit")
	check.call(late_hq_w <= 0.01 and late_st_w <= 0.01 and late_rc_w <= 0.01 and late_st_p > 0.8 and late_rc_p > 0.8, "camp courtyard: late-night lights-out extinguishes windows while keeping doorway plaques and lanterns warmly lit")
	page.open_drawer("store")
	check.call(page.back_to_courtyard_btn.visible and page.storehouse_stage.is_visible_in_tree() and not page.veranda_dock.visible and not game.refs.camp_backdrop.visible, "entering storehouse switches to full-bleed Kura interior and hides veranda bar and courtyard backdrop")
	page.set_ledger_open(true)
	check.call(page.ledger_popover.visible and page.handle_escape() and not page.ledger_popover.visible and page.active_drawer == "store", "nested Esc closes storehouse ledger popover before leaving the storehouse")
	page.open_drawer("visitors")
	check.call(page.teahouse_stage.is_visible_in_tree() and not page.recruit_drawer_open and page.selected_candidate_id.is_empty(), "entering recruitment tea house opens panoramically with no candidate pre-selected")
	var first_candidate: String = str(model.snapshot().lobby[0].id)
	page.select_candidate(first_candidate, false)
	check.call(page.recruit_drawer_open and page.recruit_dossier.is_visible_in_tree() and page.selected_candidate_id == first_candidate, "clicking a standing candidate slides open the dark-walnut 招贤帖 drawer")
	check.call(page.handle_escape() and not page.recruit_drawer_open and page.active_drawer == "visitors", "nested Esc closes the 招贤帖 drawer first while staying inside the tea house")
	check.call(page.handle_escape() and page.active_drawer.is_empty() and not page.back_to_courtyard_btn.visible and page.hotspots.visible and page.veranda_dock.visible, "second Esc returns to open courtyard with veranda bar and all three clickable buildings")

	var old: Dictionary = model.export_state()
	old.version = 6
	old.erase("created_at")
	old.erase("first_play_date")
	old.erase("game_seconds")
	old.erase("daily_logs")
	old.last_seen = int(Time.get_unix_time_from_system()) - 2460
	var store := preload("res://scripts/services/save_store.gd")
	var restored := store.validate(old)
	check.call(restored.created_at == old.last_seen and store.validate(restored).created_at == old.last_seen, "legacy journey age keeps its original migration anchor on reload")
	check.call(String(restored.get("first_play_date", "")).length() == 10 and restored.get("daily_logs") is Dictionary and float(restored.get("game_seconds", -1.0)) >= 0.0, "v6->v8 save migration initializes first_play_date, game_seconds and daily_logs")
	model.restore_state(restored)
	# 1) Offline 2460s (~2.05 camp days) advances game clock from Day 1 (400s) -> Day 3 (2860s)
	var offline_now := int(Time.get_unix_time_from_system())
	var offline_paid: Dictionary = model.apply_offline(offline_now)
	var logs_after_offline: Dictionary = model.state.get("daily_logs", {})
	var sum_gold := 0
	var sum_wood := 0
	for day_key in logs_after_offline:
		sum_gold += int(logs_after_offline[day_key].get("gold", 0))
		sum_wood += int(logs_after_offline[day_key].get("wood", 0))
	check.call(model.journey_day() == 3 and logs_after_offline.size() >= 2 and sum_gold == int(offline_paid.gold) and sum_wood == int(offline_paid.wood), "offline idle distributes produced resources cleanly across elapsed 20-min camp days")
	# 2) Verify 72h offline is strictly capped at 8h = exactly +24 calendar days
	var cap_model = preload("res://scripts/models/game_model.gd").new()
	var cap_start_day: int = cap_model.journey_day()
	var cap_t0 := int(cap_model.state.last_seen)
	cap_model.apply_offline(cap_t0 + 72 * 3600)
	check.call(cap_model.journey_day() == cap_start_day + 24, "offline time longer than 8 hours advances the game calendar by at most 24 days")
	var roundtrip := store.validate(model.export_state())
	check.call(not roundtrip.is_empty() and roundtrip.daily_logs.size() == logs_after_offline.size(), "daily_logs and game_seconds survive save validation round-trip")
	game.render(model.snapshot())
	# Preview a distant date while the saved progress remains on Spring Day 3.
	game.camp_dock.set_calendar_date({"year": 1, "season": 3, "day": 30})
	game.management_window.size = Vector2i(1120, 700)
	game.nav.almanac.pressed.emit()
	await tree.process_frame
	var book = game.pages.almanac
	check.call(book._format_compact(10000) == "10k" and book._format_compact(1500000) == "1.5m", "almanac uses shared compact units for thousands and millions")
	check.call(book.is_visible_in_tree() and book.colophon_label.text == "建营第3天", "weather shortcut opens a pure open-book almanac with earned journey age independent of developer date preview")
	check.call(book.sheet_badge_label.text == "今日" and book.get_node_or_null("Body/Cards/Details/VistaFrame/PreviewTag") == null, "almanac uses the same today label with or without a simulated date")
	game.show_message("点击营地设施进行管理；从远征入口准备出发。")
	check.call(not game.refs.toast.visible, "opening almanac suppresses passive onboarding welcome banners")
	game.show_message("保存失败，当前进度仍在内存中。")
	check.call(game.refs.toast.visible and game.refs.toast.offset_bottom < 0.0, "critical save/action feedback renders along the clean bottom margin")
	game.refs.toast.hide()
	check.call(not book.get_v_scroll_bar().visible and book.get_global_rect().encloses(book.colophon_label.get_global_rect()), "1120x700 pure open-book almanac fits completely without vertical scrollbars or clipping")
	check.call(book.book_material != null and book.book_hardware != null and book.bookmark_hit != null and book.vista_window != null and book.colophon_label.tooltip_text.is_empty(), "almanac mounts custom washi book shader, brass hardware, clickable silk bookmark, live ukiyo-e vista window, and hover meteorology details")
	check.call(book.sheet_resource_grid.visible and book.sheet_resource_grid.get_child_count() >= 2 and book.get_node_or_null("Body/Hero") == null and book.get_node_or_null("Body/Cards/Details/Wind") == null and book.get_node_or_null("Body/Cards/Details/Report") == null, "pure open-book almanac removes the legacy hero plaque and bordered instrument boxes while showing actual production for today when the calendar is offset")
	var season_click := InputEventMouseButton.new()
	season_click.button_index = MOUSE_BUTTON_LEFT
	season_click.pressed = true
	check.call(book.today_day_num == 3 and book.selected_day_num == 3 and book.season_index == 0
		and book.cell_meta[1].has_yield and book.cell_meta[2].has_yield
		and book.season_summary_label.visible and book.season_best_day_num in [1, 2, 3]
		and book._day_log(120).is_empty(), "formal calendar, date cells and seasonal totals stay on saved dates under a winter preview")
	book._on_season_summary_input(season_click)
	check.call(book.selected_day_num == book.season_best_day_num, "clicking the seasonal chronicle summary jumps directly to the season's highest-yield day")
	book.show_today()
	book.select_day(2, true)
	check.call(book.sheet_num_label.text == "2" and book.sheet_resource_grid.visible
		and book._day_log(2) == roundtrip.daily_logs["2"], "selecting yesterday shows the saved production for the previous journey day")
	check.call(book.page_flip.active and book.page_flip.mode == "day_flip", "clicking another day triggers the day-leaf page-flip animation")
	book.set_view_mode("forecast", false)
	check.call(book._forecast_day() == 120 and book.forecast_rows[0].data.day_num == 121 and book.forecast_view.week_title.text.begins_with("天气预览"), "weather preview uses the developer date and labels it explicitly")
	book.set_view_mode("calendar", false)
	game.camp_dock.set_calendar_date({"year": 2, "season": 0, "day": 2})
	check.call(book.selected_day_num == 2 and book.sheet_resource_grid.visible
		and book._day_log(2) == roundtrip.daily_logs["2"] and book._day_log(122).is_empty(),
		"changing the preview across a year preserves the selection and saved production")
	book.show_today()
	model.state.game_seconds = 119.0 * 1200.0
	game.render(model.snapshot())
	game.camp_dock.set_calendar_date({"year": 1, "season": 3, "day": 30})
	var winter_bounds: Vector2 = game.camp_dock.calendar.daily_temperature_bounds(120, true)
	var expected_range_text := "%d° ~ %d°C" % [roundi(winter_bounds.x), roundi(winter_bounds.y)]
	check.call(book.sheet_header_label.text.contains("大寒") and book.sheet_weather_sub.text.contains(expected_range_text), "day sheet displays the unified solar term and real daily temperature range")
	check.call(book.dates.size() == 30 and book.dates[28].text == "29" and book.dates[29].text == "除夜" and book.dates[29].get_theme_stylebox("normal") == book.highlight, "each season has exactly 30 days with no weekday row and today's festival day 30 replaces its numeral cleanly")
	var previous_weather: int = game.camp_dock.calendar.weather_override
	game.camp_dock.calendar.weather_override = 5
	game.camp_dock.refresh_environment()
	check.call(book.weather_icons[29].weather == 5 and book.vista_weather_icon.weather == 5 and game.camp_dock.get_node("Almanac/Summary/WeatherIcon").weather == 5, "same-day thunderstorm updates the dock, live vista readout and today's tile")
	var natural_yesterday: Dictionary = game.camp_dock.calendar.conditions(game.camp_dock.conditions.day - 1, false)
	check.call(book.weather_icons[28].weather == natural_yesterday.weather, "other dates use the natural daily forecast")
	var rain = book.rain
	check.call(rain.size == game.refs.management_surface.size and rain.mouse_filter == Control.MOUSE_FILTER_IGNORE and rain.visible, "rain covers book spread without intercepting clicks")
	check.call(rain.cards.has(book.dates[29]) and rain.cards.has(book.season_tabs[3]) and rain.cards.has(book.get_node("Body/Cards/Details/VistaFrame")), "rain lands on actual date, tab and vista frame controls")
	book.set_motion_enabled(false)
	check.call(preload("res://scripts/views/shared/rendering/ui_motion.gd").global_motion_enabled() == 0.0 and not book.rain.is_processing() and not book.page_flip.active and not book.vista_window.is_processing(), "reduced motion freezes sky precipitation, card splashes, vista animation, and page-flip overlays")
	book.set_motion_enabled(true)
	book.get_node("Body/Cards/Month/Content/Nav/Next").pressed.emit()
	check.call(book.get_node("Body/Cards/Month/Content/Nav/Title").text == "第 2 年" and game.camp_dock.conditions.date == "1-4-30", "year stepper advances cleanly by one year without touching camp clock")
	check.call(book.page_flip.active and book.page_flip.mode == "month_next", "browsing to next year triggers the book page-turn animation")
	# Switch to Year 2 Spring via the spring tab: Day 1..7 (indices 0..6) are +1..+7 forecast; Day 8 (index 7) is > +7 and veiled!
	book._on_season_tab_input(season_click, 0)
	check.call(book.weather_icons[0].visible and book.weather_icons[6].visible and not book.weather_icons[7].visible, "calendar predicts weather strictly for the next 7 days and veils distant dates beyond +7")
	check.call(book.season_tabs[0].modulate.a == 1.0 and book.season_tabs[3].modulate.a < 1.0 and book.vista_season == 3, "browsing Year 2 Spring highlights spring while the live Winter vista stays in winter")
	game.camp_dock.calendar.weather_override = previous_weather
	game.camp_dock.refresh_environment()
	book.get_node("Body/Cards/Month/Content/Nav/Today").pressed.emit()
	check.call(book.get_node("Body/Cards/Month/Content/Nav/Title").text == "第 1 年" and book.season_tabs[3].modulate.a == 1.0 and book.selected_day_num == game.camp_dock.conditions.day, "today returns to the current camp year/season and re-selects today")
	book._step_selected_day(1)
	check.call(book.selected_day_num == 121 and book.get_node("Body/Cards/Month/Content/Nav/Title").text == "第 2 年" and book.season_tabs[0].modulate.a == 1.0, "keyboard arrow stepping crosses season boundaries cleanly")
	book._on_bookmark_input(season_click)
	check.call(book.selected_day_num == 120 and book.get_node("Body/Cards/Month/Content/Nav/Title").text == "第 1 年" and book.season_tabs[3].modulate.a == 1.0, "clicking the crimson silk bookmark returns immediately to today")
	# Lunar phase system verification (30-day synodic cycle aligned with seasons + global sync to 本阵/居所/历书/桌面条)
	var Cal := preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
	var m1 := Cal.moon_phase_at(1)
	var m8 := Cal.moon_phase_at(8)
	var m15 := Cal.moon_phase_at(15)
	var m23 := Cal.moon_phase_at(23)
	check.call(is_equal_approx(float(m1.phase), 0.0) and is_equal_approx(float(m1.illumination), 0.0) and String(m1.name) == "新月" and bool(m1.is_key), "lunar cycle day 1 is exact New Moon (朔)")
	check.call(is_equal_approx(float(m8.phase), 0.25) and is_equal_approx(float(m8.illumination), 0.5) and String(m8.name) == "上弦月" and bool(m8.is_key), "lunar cycle day 8 is exact First Quarter (上弦月)")
	check.call(is_equal_approx(float(m15.phase), 0.5) and is_equal_approx(float(m15.illumination), 1.0) and String(m15.name) == "满月" and bool(m15.is_key), "lunar cycle day 15 is exact Full Moon (望)")
	check.call(is_equal_approx(float(m23.phase), 0.75) and is_equal_approx(float(m23.illumination), 0.5) and String(m23.name) == "下弦月" and bool(m23.is_key), "lunar cycle day 23 is exact Last Quarter (下弦月)")
	check.call(Cal.moon_lit_at(0.6, 0.0, 0.0) <= 0.0 and Cal.moon_lit_at(-0.6, 0.0, 0.0) <= 0.0 and Cal.moon_lit_at(0.6, 0.0, 0.25) > 0.0 and Cal.moon_lit_at(-0.6, 0.0, 0.25) < 0.0 and Cal.moon_lit_at(0.6, 0.0, 0.5) > 0.0 and Cal.moon_lit_at(-0.6, 0.0, 0.5) > 0.0 and Cal.moon_lit_at(-0.6, 0.0, 0.75) > 0.0 and Cal.moon_lit_at(0.6, 0.0, 0.75) < 0.0, "3D spherical lunar terminator illuminates the exact Northern Hemisphere limbs across all four cardinal phases")
	var key_moon_cells := 0
	for meta in book.cell_meta:
		if bool(meta.get("is_key_moon", false)):
			key_moon_cells += 1
	check.call(key_moon_cells == 4, "right almanac grid marks lunar phase glyphs discreetly on exactly the 4 key syzygy/quarter days")
	model.state.game_seconds = 14.0 * Cal.CYCLE
	game.render(model.snapshot())
	game.camp_dock.set_calendar_date({"year": 1, "season": 0, "day": 15})
	await tree.process_frame
	check.call(is_equal_approx(float(game.refs.camp_backdrop.moon_phase), 0.5) and is_equal_approx(float(game.pages.roster.hall_stage.moon_phase), 0.5) and is_equal_approx(float(book.vista_window.moon_phase), 0.5) and book.sheet_moon_label.text == "满月" and book.sheet_moon_icon.texture != null, "Full Moon on day 15 synchronizes identically across 本阵 courtyard backdrop, 居所 skylight, 历书 vista, and DaySheet")
	model.state.game_seconds = 7.0 * Cal.CYCLE
	game.render(model.snapshot())
	game.camp_dock.set_calendar_date({"year": 1, "season": 0, "day": 8})
	await tree.process_frame
	check.call(is_equal_approx(float(game.refs.camp_backdrop.moon_phase), 0.25) and is_equal_approx(float(game.pages.roster.hall_stage.moon_phase), 0.25) and is_equal_approx(float(book.vista_window.moon_phase), 0.25) and book.sheet_moon_label.text == "上弦月", "changing date to day 8 updates moon shape across 本阵, 居所, and 历书 vista to First Quarter")
	# Climate v3: intraday microclimate, 4 phenomena (rainbow / fireflies / meteors / blood moon), pure-positive blessings, chronicle & ambient audio
	var ph_rb := Cal.phenomena_at(4, 0, 2, 16 * 60 + 40, 0.14, 14.0, 0.22)
	var ph_ff := Cal.phenomena_at(45, 1, 0, 22 * 60, 0.12, 22.0, 0.90)
	var ph_mt := Cal.phenomena_at(1, 0, 0, 22 * 60 + 30, 0.10, 8.0, 0.92)
	check.call(float(ph_rb.rainbow) > 0.3 and ph_rb.active_ids.has("rainbow"), "post-shower afternoon window triggers Rainbow phenomenon")
	check.call(float(ph_ff.fireflies) > 0.3 and float(ph_ff.blood_moon) > 0.3 and ph_ff.active_ids.has("blood_moon") and ph_ff.active_ids.has("fireflies"), "Year 1 Summer Day 15 clear night triggers both Blood Moon eclipse and Summer Fireflies")
	check.call(float(ph_mt.meteors) > 0.3 and ph_mt.active_ids.has("meteors"), "clear New Moon night triggers pixel Meteor Shower")
	var all_non_negative := true
	for check_day in range(1, 121):
		var c_d: Dictionary = game.camp_dock.calendar.conditions(check_day, false)
		var bl := Cal.climate_blessing_at(check_day, int(c_d.season), int(c_d.weather))
		if float(bl.gold_mult) < 1.0 or float(bl.wood_mult) < 1.0 or float(bl.metal_mult) < 1.0 or float(bl.material_mult) < 1.0:
			all_non_negative = false
			break
	var bm_bl := Cal.climate_blessing_at(45, 1, 0)
	var rw_bl := Cal.climate_blessing_at(4, 0, 2)
	check.call(all_non_negative and is_equal_approx(float(bm_bl.metal_mult), 1.25) and is_equal_approx(float(rw_bl.wood_mult), 1.12), "climate blessings are strictly pure-positive (>= 1.0x) with Blood Moon +25% mithril and Rain +12% wood")
	var bless_model = preload("res://tests/test_framework.gd").CalendarFixtureModel.new()
	bless_model.set_climate_blessing(bm_bl)
	bless_model.tick(100.0)
	check.call(is_equal_approx(float(bless_model.state.metal_clock), 125.0), "GameModel applies pure-positive lunar mithril condensation acceleration cleanly when climate blessing is active")
	check.call(game.refs.has("ambient_audio") and game.camp_dock.ambient_audio != null and game.get_preferences().get("ambient_audio_enabled", false) == true, "natural ambient white-noise soundscape mounts with a persisted settings switch")
	check.call(book.get_node("Body/Cards/Month/Content/Footer").get_child_count() == 1 and book.get_global_rect().encloses(book.colophon_label.get_global_rect()), "calendar footer contains only the harvest summary without vertical overflow at 1120x700")
	# Climate v4: 4 new special weathers (浓雾/寒霜/太阳雨/雨夹雪), strict astronomical solar & lunar geometry, and streamlined Almanac UX
	var sleet_rates := Cal.default_rates(16)
	var sunshower_ph := Cal.phenomena_at(40, 1, 15, 14 * 60, 0.12, 24.0, 0.12)
	var v4_all_positive := true
	for w_i in range(13, Cal.WEATHERS.size()):
		var b_v4 := Cal.climate_blessing_at(10, 2, w_i)
		if String(b_v4.title).is_empty() or float(b_v4.gold_mult) < 1.0 or float(b_v4.wood_mult) < 1.0 or float(b_v4.metal_mult) < 1.0 or float(b_v4.material_mult) < 1.0:
			v4_all_positive = false
	check.call(Cal.WEATHERS.size() >= 28 and String(Cal.WEATHERS[13].name) == "浓雾" and String(Cal.WEATHERS[14].name) == "寒霜" and String(Cal.WEATHERS[15].name) == "太阳雨" and String(Cal.WEATHERS[16].name) == "雨夹雪" and String(Cal.WEATHERS[17].name) == "雾凇" and String(Cal.WEATHERS[18].name) == "晴风" and String(Cal.WEATHERS[19].name) == "酷暑" and String(Cal.WEATHERS[20].name) == "冻雨" and String(Cal.WEATHERS[21].name) == "浮尘" and String(Cal.WEATHERS[22].name) == "暴风雪" and String(Cal.WEATHERS[23].name) == "烟雨" and String(Cal.WEATHERS[24].name) == "霰雪" and String(Cal.WEATHERS[25].name) == "晴岚" and String(Cal.WEATHERS[26].name) == "雷雪" and String(Cal.WEATHERS[27].name) == "暑闷", "weather catalog cleanly registers all 28 weathers through 暴风雪..暑闷 at indices 13..27")
	check.call(sleet_rates.x > 0.5 and sleet_rates.y > 0.5 and float(sunshower_ph.rainbow) > 0.7 and float(sunshower_ph.double_rainbow) > 0.45 and v4_all_positive, "new weathers deliver mixed rain+snow sleet, sunshower double-rainbow, and pure-positive blessings")
	var aurora_ph := Cal.phenomena_at(111, 3, 0, 23.0 * 60.0, 0.08, -6.0, 0.92)
	var afterglow_ph := Cal.phenomena_at(44, 1, 15, 19.0 * 60.0, 0.12, 24.0, 0.48)
	check.call(Cal.is_aurora_day(111) and float(aurora_ph.aurora) > 0.6 and aurora_ph.active_ids.has("aurora") and float(afterglow_ph.afterglow) > 0.45 and Cal.season_progress_at(1, 0.0) < 0.05 and Cal.season_progress_at(30, 1400.0) > 0.96, "extended sky phenomena (aurora, afterglow, double rainbow) and continuous intra-season phenology evaluate deterministically")
	var sun_am := Cal.celestial_at(47, 1, 7 * 60 + 30)
	var sun_summer_noon := Cal.celestial_at(47, 1, 12 * 60)
	var sun_pm := Cal.celestial_at(47, 1, 16 * 60 + 30)
	var sun_winter_noon := Cal.celestial_at(107, 3, 12 * 60)
	check.call(float(sun_am.sun_x) < 0.30 and is_equal_approx(float(sun_summer_noon.sun_x), 0.5) and float(sun_pm.sun_x) > 0.70 and float(sun_summer_noon.sun_alt) > float(sun_winter_noon.sun_alt) + 0.30, "sun moves East->South->West across the day with summer noon strictly higher than winter noon")
	var moon_full_mid := Cal.celestial_at(15, 0, 0)
	var moon_q1_day := Cal.celestial_at(8, 0, 15 * 60)
	var moon_q1_late := Cal.celestial_at(8, 0, 3 * 60)
	var moon_q3_eve := Cal.celestial_at(23, 0, 21 * 60)
	var moon_q3_dawn := Cal.celestial_at(23, 0, 6 * 60)
	check.call(float(moon_full_mid.moon_alt) > 0.55 and float(moon_q1_day.moon_alt) > 0.30 and float(moon_q1_day.moon_day_vis) > 0.35 and float(moon_q1_late.moon_alt) < 0.0 and float(moon_q3_eve.moon_alt) < 0.0 and float(moon_q3_dawn.moon_alt) > 0.55, "moon obeys astronomical phase-lag rise/transit/set including clear-sky daytime quarter moon")
	book.show_today()
	var nav_today_btn: Button = book.get_node("Body/Cards/Month/Content/Nav/Today")
	check.call(not nav_today_btn.visible, "redundant Today button stays hidden when already viewing today")
	book.get_node("Body/Cards/Month/Content/Nav/Next").pressed.emit()
	check.call(nav_today_btn.visible and nav_today_btn.text == "回今日", "contextual 回今日 button appears automatically when browsing away from today")
	book.show_today()
	book.set_chronicle_open(true)
	await tree.process_frame
	check.call(book.chronicle_open and book.chronicle_overlay.visible and book.chronicle_grid.get_child_count() == Cal.PHENOMENA_CATALOG.size() and book.handle_escape() and not book.chronicle_open, "in-place 12-seal 天象风物志 stamp sheet unfolds inside the right folio and dismisses via Esc")
	# Festivals, 24 Solar Terms & Special Events full-stack checks
	var terms_complete := Cal.SOLAR_TERMS.size() == 24
	for ts: Dictionary in Cal.SOLAR_TERMS:
		if String(ts.get("phenology", "")).is_empty() or String(ts.get("custom", "")).is_empty() or String(ts.get("decor", "")).is_empty():
			terms_complete = false
			break
	var rw_xmas := Cal.real_world_festival_for_date({"month": 12, "day": 25})
	var rw_hw := Cal.real_world_festival_for_date({"month": 10, "day": 31})
	var cal_xmas := Cal.camp_festival_at(115) # Year 1 Winter Day 25
	check.call(Cal.FESTIVALS.size() == 8 and Cal.SPECIAL_EVENTS.size() == 4 and terms_complete, "calendar defines 8 seasonal festivals, 4 special events, and 24 solar terms with phenology, custom, and micro-decor")
	check.call(String(rw_xmas.get("id", "")) == "christmas" and String(rw_hw.get("id", "")) == "halloween" and String(cal_xmas.get("id", "")) == "christmas", "dual-track festival resolution matches both real-world Dec 25/Oct 31 and camp calendar Winter Day 25")
	var no_event_collision := true
	var seen_event_ids := {}
	for yd in range(1, 121):
		var f_y := Cal.camp_festival_at(yd)
		var e_y := Cal.camp_special_event_at(yd, -1, 0)
		if not f_y.is_empty() and not e_y.is_empty():
			no_event_collision = false
		if not e_y.is_empty():
			seen_event_ids[String(e_y.id)] = true
	check.call(no_event_collision and seen_event_ids.size() == 4, "special events cover all 4 event types across the camp year without ever colliding with major festival days")
	var xmas_bl := Cal.climate_blessing_at(115, 3, 4, 720.0, "christmas", "")
	var occ_positive := float(xmas_bl.gold_mult) >= 1.15 and float(xmas_bl.material_mult) >= 1.12
	for o_spec: Dictionary in Cal.OCCASIONS_CATALOG:
		var oid := String(o_spec.id)
		var is_f := String(o_spec.kind) == "festival"
		var obl := Cal.climate_blessing_at(10, 0, 0, 720.0, oid if is_f else "", "" if is_f else oid)
		if float(obl.gold_mult) < 1.0 or float(obl.wood_mult) < 1.0 or float(obl.metal_mult) < 1.0 or float(obl.material_mult) < 1.0:
			occ_positive = false
	check.call(occ_positive, "all 12 festival and special-event blessings stay strictly pure-positive (>= 1.0x) with Christmas bonuses")
	game.camp_dock.set_occasion_override("christmas", "")
	await tree.process_frame
	check.call(game.camp_dock.active_festival_id == "christmas" and game.camp_dock.building_fx.active_occasion() == "christmas" and game.camp_dock.villagers.active_occasion() == "christmas" and game.refs.camp_backdrop.festival_id == "christmas" and game.climate_chronicle.get("occasions", []).has("christmas"), "Christmas occasion synchronizes across CampDock, BuildingFx, Villagers, Courtyard backdrop, and chronicle")
	check.call(game.camp_dock.conditions.occasion_name == "圣诞"
		and game.camp_dock._occasion_badge_label.text == "圣诞",
		"the active festival and its camp badge share the canonical name")
	book.chronicle_tab = "occasions"
	book.set_chronicle_open(true)
	await tree.process_frame
	check.call(book.chronicle_grid.get_child_count() == Cal.OCCASIONS_CATALOG.size() and book.handle_escape(), "岁时御朱印帖 occasions tab displays all 12 handcrafted festival and event woodblock stamps and dismisses via Esc")
	# Prominent 8-Festival mini-emblems, tactile craft buttons, anchored bar, & streamlined Almanac UX
	var AlmContract := preload("res://scripts/contracts/almanac_contract.gd")
	var cond_errs := AlmContract.validate_conditions(game.camp_dock.conditions)
	var chron_errs := AlmContract.validate_chronicle(game.climate_chronicle)
	var bl_errs := AlmContract.validate_blessing(xmas_bl)
	var all_almanac_sounds_valid := true
	for sk: String in ["book_open", "month", "day", "seal", "ink_brush", "focus_tick", "curve_tick", "boundary"]:
		if not AlmContract.is_valid_sound(sk) or not game.ui_audio.ALMANAC_VOLUME_DB.has(sk):
			all_almanac_sounds_valid = false
	check.call(cond_errs.is_empty() and chron_errs.is_empty() and bl_errs.is_empty() and AlmContract.is_valid_view_mode(book.view_mode) and all_almanac_sounds_valid, "AlmanacContract validates live conditions, climate_chronicle schema, pure-positive blessings, view modes, and all 8 Almanac Foley sound keys")
	# Almanac Foley audio & micro-animation polish regressions
	check.call(bool(book.forecast_toggle_btn.get_meta("ui_custom_audio", false)) and bool(book.forecast_back_btn.get_meta("ui_custom_audio", false)) and bool(book.chronicle_tab_phenomena.get_meta("ui_custom_audio", false)) and bool(book.chronicle_tab_occasions.get_meta("ui_custom_audio", false)), "all custom-audio Almanac buttons declare ui_custom_audio to prevent double-layered click sounds")
	game.ui_audio.clear_requested_log()
	book.play_book_open()
	check.call(game.ui_audio.recent_requested_kinds.has("book_open"), "opening the Almanac triggers dedicated book_open Foley audio and spread settle")
	book._browse(1)
	game.ui_audio.clear_requested_log()
	book.show_today(true)
	check.call(game.ui_audio.recent_requested_kinds.has("seal") and book.page_flip.active, "returning to today from another season plays vermilion hanko seal audio and page flip")
	book.set_view_mode("forecast", false)
	game.ui_audio.clear_requested_log()
	var key_down_aud := InputEventKey.new()
	key_down_aud.keycode = KEY_DOWN
	key_down_aud.pressed = true
	book.handle_shortcut(key_down_aud)
	var motion_hr := InputEventMouseMotion.new()
	motion_hr.position = Vector2(book.forecast_thermal_curve.size.x * 0.55, 40.0)
	book.forecast_thermal_curve._gui_input(motion_hr)
	check.call(game.ui_audio.recent_requested_kinds.has("focus_tick") and game.ui_audio.recent_requested_kinds.has("vernier_tick"), "forecast keyboard stepping plays focus_tick and real mouse scrubbing across hours plays vernier_tick")
	game.ui_audio.clear_requested_log()
	game.ui_audio._last_play_by_kind.clear()
	book.show_today(true)
	check.call(book.view_mode == "calendar" and game.ui_audio.recent_requested_kinds.has("seal") and book.page_flip.active, "returning to today from forecast triggers flip animation and seal audio even when already on today's date")
	book.season_index = 0
	book.selected_day_num = 1
	game.ui_audio.clear_requested_log()
	book._browse(-1)
	check.call(game.ui_audio.recent_requested_kinds.has("locked_thud"), "browsing past Year 1 Spring lower bound triggers soft boundary locked_thud")
	book.show_today(false)
	book.set_motion_enabled(false)
	check.call(is_equal_approx(book.get_node("Body/Cards").modulate.a, 1.0) and is_equal_approx(book.get_node("Body/Cards/Details/DaySheet").modulate.a, 1.0), "disabling motion immediately cancels micro-tweens and leaves all folios at full opacity")
	book.set_motion_enabled(true)
	# Regression checks for calendar/weather edge-case bug fixes
	var fog_intra := Cal.intraday_profile(10, 13, 3, 720.0)
	var ovr_event_bl := Cal.climate_blessing_at(115, 3, 0, 720.0, "", "caravan_market")
	var bliz_full_ph := Cal.phenomena_at(15, 3, 11, 1320.0, 0.5, -10.0, 0.9)
	check.call(float(fog_intra.humidity) >= 0.85 and String(ovr_event_bl.id) == "occasion_caravan_market" and String(bliz_full_ph.highlight_tag) != "今夜满月" and Cal.feels_like_at(2.0, 0.4, 16) < Cal.feels_like_at(2.0, 0.4, 0), "weather/calendar edge cases keep dense fog humid, honor explicit event overrides on festival days, suppress full-moon tagline in blizzards, and apply sleet chill")
	var sig_bl_id := [""]
	var sig_conn := func(_c): sig_bl_id[0] = String(game.camp_dock.climate_blessing.get("id", ""))
	game.camp_dock.environment_changed.connect(sig_conn)
	game.camp_dock.set_occasion_override("", "caravan_market")
	await tree.process_frame
	game.camp_dock.environment_changed.disconnect(sig_conn)
	check.call(sig_bl_id[0] == "occasion_caravan_market" and game.pages.settings.almanac.get_node("BlessingLine").text.contains("商队惠市"), "CampDock emits environment_changed after updating climate_blessing and Settings reflects active occasion override")
	game.camp_dock.set_occasion_override("christmas", "")
	await tree.process_frame
	var Art := preload("res://scripts/views/camp/almanac/almanac_art.gd")
	var icon_ids: Array[String] = []
	for term_index in Cal.SOLAR_TERMS.size():
		icon_ids.append("solar_%02d" % term_index)
	for occasions in [Cal.FESTIVALS, Cal.SPECIAL_EVENTS]:
		for entry: Dictionary in occasions:
			icon_ids.append(String(entry.id))
	var all_calendar_icons_ok := icon_ids.size() == 36
	for icon_id in icon_ids:
		var icon: Texture2D = Art.calendar_icon_texture(icon_id)
		if icon == null or icon.get_size() != Vector2(14, 14) or not icon.resource_path.ends_with("/%s.png" % icon_id):
			all_calendar_icons_ok = false
			break
	check.call(all_calendar_icons_ok, "all 36 calendar marks use packaged 14x14 PNGs")
	var cloud_wm: Texture2D = Art.distant_cloud_watermark_texture()
	var nav_prev: Button = book.get_node("Body/Cards/Month/Content/Nav/Prev")
	var nav_next: Button = book.get_node("Body/Cards/Month/Content/Nav/Next")
	var nav_today: Button = book.get_node("Body/Cards/Month/Content/Nav/Today")
	var fc_style: StyleBox = book.forecast_toggle_btn.get_theme_stylebox("normal")
	var back_style: StyleBox = book.forecast_back_btn.get_theme_stylebox("normal")
	var today_style: StyleBox = nav_today.get_theme_stylebox("normal")
	check.call(cloud_wm != null and cloud_wm.get_size() == Vector2(16, 8) and is_instance_of(fc_style, Art.AlmanacCraftButtonBox) and is_instance_of(back_style, Art.AlmanacCraftButtonBox) and is_instance_of(today_style, Art.AlmanacCraftButtonBox) and not String(book.cell_meta[0].get("temp_text", "")).is_empty(), "calendar cells carry daily temperature composition, distant cloud watermark, and skeuomorphic craft buttons")
	var nav_title: Label = book.get_node("Body/Cards/Month/Content/Nav/Title")
	check.call(nav_prev.get_index() == 0 and nav_title.get_index() == 1 and nav_next.get_index() == 2 and nav_today.get_index() > nav_next.get_index() and book.season_summary_label.get_parent() == book.get_node("Body/Cards/Month/Content/Footer") and not book.vista_corner_scrim.visible, "top nav groups year stepper [‹ 第N年 ›] on the left, keeps Vista painting unobstructed, and balances seasonal summary in the bottom-left footer")
	# Smart season-flip sync & right-click quick back
	book.show_today()
	var orig_today: int = book.today_day_num
	book._browse(1)
	var synced_season_first: int = int(book.season_index) * Cal.DAYS_PER_SEASON + 1
	check.call(book.selected_day_num >= synced_season_first and book.selected_day_num < synced_season_first + Cal.DAYS_PER_SEASON, "browsing to another season smartly syncs Left Folio selection to that season's anchor day")
	var rclick := InputEventMouseButton.new()
	rclick.button_index = MOUSE_BUTTON_RIGHT
	rclick.pressed = true
	book._on_quick_back_input(rclick)
	check.call(book.selected_day_num == orig_today and book.season_index == book._today_season_index(), "right-clicking while away from today returns cleanly to today")
	# Full-spread Forecast mode, 24h curve scrub, clickable festival countdown, double-click & keyboard navigation
	check.call(book.view_mode == "calendar" and book.forecast_toggle_btn != null and book.forecast_toggle_btn.visible, "almanac opens in calendar mode by default with a restrained 观天预报 toggle")
	var dbl_today := InputEventMouseButton.new()
	dbl_today.button_index = MOUSE_BUTTON_LEFT
	dbl_today.pressed = true
	dbl_today.double_click = true
	var today_cell_idx: int = posmod(orig_today - 1, Cal.DAYS_PER_SEASON)
	book._on_day_input(dbl_today, today_cell_idx)
	await tree.process_frame
	check.call(book.view_mode == "forecast" and book.forecast_selected_row == -1 and book.forecast_locked_row == -1 and book.forecast_today_box.visible and book.forecast_week_box.visible and book.forecast_thermal_curve.temp_curve.size() == 25 and book.forecast_rows.size() == 7 and not book.forecast_countdown_label.text.is_empty(), "double-clicking today opens full-spread forecast focusing Live Today on the left with 25-point 24h curve, 7 future rows on the right, and festival countdown")
	check.call(not book.get_v_scroll_bar().visible and book.get_global_rect().encloses(book.colophon_label.get_global_rect()) and book.get_global_rect().encloses(book.forecast_countdown_label.get_global_rect()), "1120x700 full-spread forecast view fits completely without scrollbars or clipping")
	book.forecast_thermal_curve.set_scrub_minute(870.0)
	check.call(book.forecast_thermal_curve.scrub_active and is_finite(book.forecast_thermal_curve.sample_temp_at_minute(870.0)), "24h thermal curve supports tactile hover scrubbing to read any hour's temperature")
	var key_down := InputEventKey.new()
	key_down.keycode = KEY_DOWN
	key_down.pressed = true
	var key_enter := InputEventKey.new()
	key_enter.keycode = KEY_ENTER
	key_enter.pressed = true
	check.call(book.handle_shortcut(key_down) and book.forecast_selected_row == 0, "Down arrow advances keyboard focus onto Tomorrow (row 0) across the 7 future forecast rows")
	var row0_day: int = int(book.forecast_rows[0].data.get("day_num", -1))
	check.call(book.handle_shortcut(key_enter) and book.view_mode == "calendar" and book.selected_day_num == row0_day and not book.forecast_thermal_curve.scrub_active, "Enter in forecast jumps back to that exact calendar day and clears curve scrub")
	var key_f := InputEventKey.new()
	key_f.keycode = KEY_F
	key_f.pressed = true
	check.call(book.handle_shortcut(key_f) and book.view_mode == "forecast" and book.next_festival_day_num >= 1, "shortcut F enters forecast spread and resolves upcoming festival target day")
	var expected_fest_day: int = book.next_festival_day_num
	book._on_countdown_input(season_click)
	check.call(book.view_mode == "calendar" and book.selected_day_num == expected_fest_day, "clicking the upcoming festival countdown jumps directly to that festival day on the calendar")
	book.set_view_mode("forecast", false)
	book._on_quick_back_input(rclick)
	check.call(book.view_mode == "calendar", "right-clicking in forecast returns smoothly to the calendar spread")
	# Interactive Forecast Instrument: daily_phenomenon_windows, daylight_at_minute, curve scrub+pin vista linkage, row lock & stepped Esc unwind
	var dl_noon := Cal.daylight_at_minute(720.0, 310.0, 1130.0)
	var dl_mid := Cal.daylight_at_minute(0.0, 310.0, 1130.0)
	var wins_bm := Cal.daily_phenomenon_windows(45, 1, 0) # Summer Day 15 clear -> Blood Moon + Fireflies
	var wins_rb := Cal.daily_phenomenon_windows(44, 1, 15) # Sunshower -> Rainbow window
	check.call(dl_noon.x < 0.02 and dl_mid.x > 0.98 and wins_bm.any(func(w): return String(w.id) == "blood_moon") and wins_bm.any(func(w): return String(w.id) == "fireflies") and wins_rb.any(func(w): return String(w.id) == "rainbow"),
		"CampCalendarModel computes exact diurnal daylight_at_minute and daily_phenomenon_windows for Blood Moon, Fireflies, and Rainbow")
	var clock_before_scrub: float = game.camp_dock.game_seconds
	game.camp_dock.set_calendar_date({"year": 1, "season": 1, "day": 10})
	await tree.process_frame
	book.set_view_mode("forecast", false)
	await tree.process_frame
	book._lock_forecast_row(4, false) # Row 4 = +5 days = Summer Day 15 (Blood Moon & Fireflies) onto Left Folio
	await tree.process_frame
	book.forecast_thermal_curve.pin_minute(21.5 * 60.0) # Pin at 21:30 night
	await tree.process_frame
	check.call(book.forecast_locked_row == 4 and book.forecast_thermal_curve.pinned and not book.vista_scrub_badge.visible
		and book.forecast_curve_head_label.text.contains("已固定")
		and book.vista_window.daylight.x > 0.75 and float(book.vista_window.phenomena.get("blood_moon", 0.0)) > 0.25
		and is_equal_approx(game.camp_dock.game_seconds, clock_before_scrub),
		"locking a future forecast row and pinning 24h curve updates Vista Window sky/phenomena and curve header live without covering the painting or touching camp clock")
	check.call(book.handle_escape() and not book.forecast_thermal_curve.pinned and book.view_mode == "forecast" and book.forecast_locked_row == 4,
		"first Esc in pinned forecast unpins the 24h curve while keeping the locked day in view")
	check.call(book.handle_escape() and book.forecast_locked_row == -1 and book.view_mode == "forecast",
		"second Esc returns locked future forecast row cleanly to live Today")
	check.call(book.handle_escape() and book.view_mode == "calendar" and not book.vista_scrub_badge.visible,
		"third Esc returns from live Today forecast back to the calendar spread")
	book.show_today()
	# Integrated Codex 岁时卷 (Almanac Goshuincho inside Codex 2.0)
	book.codex_chronicle_requested.emit("")
	await tree.process_frame
	var codex = game.codex_page
	check.call(game.active_page == "codex" and codex.active_volume == "almanac" and codex.almanac_view.visible and codex.almanac_phenomena_grid.get_child_count() == 16 and codex.almanac_spread.category_buttons.size() == 5, "clicking the Almanac chronicle jumps into Codex 岁时卷 displaying 5 pure climate categories")
	codex.open_almanac_chronicle("terms")
	await tree.process_frame
	check.call(codex.almanac_spread.terms_rows_box.visible and codex.almanac_spread.terms_rows_box.get_child_count() == 4 and codex.almanac_spread._tile_buttons.size() == 24, "Codex 岁时卷 二十四节气 sub-tab renders all 24 solar terms across 4 seasonal rows with phenology and customs")
	check.call(not codex.handle_escape() and game.active_page == "codex", "Codex leaves Escape handling to the window shell")
	game._navigate("almanac")
	await tree.process_frame
	var occ_opt: OptionButton = game.pages.settings.occasion_options
	check.call(occ_opt != null and occ_opt.item_count == 1 + Cal.FESTIVALS.size() + Cal.SPECIAL_EVENTS.size(), "Settings developer mode mounts the 节庆/事件 preview dropdown covering Auto + 8 festivals + 4 events")
	# Weather / Climate / Season / Festival deep polish regressions:
	# 1) Real seasonal day-length daylight curve & seasonal dusk/dawn lighting schedule
	var summer_sun := Cal.sun_window_at(47, 1) # 夏至 (~05:05..19:15)
	var winter_sun := Cal.sun_window_at(107, 3) # 冬至 (~07:05..16:55)
	var phase_1800: float = game.camp_dock._phase_for_minute(18 * 60)
	var dl_sum_18: Vector3 = game.camp_dock.daylight_at(phase_1800, float(summer_sun.sunrise), float(summer_sun.sunset))
	var dl_win_18: Vector3 = game.camp_dock.daylight_at(phase_1800, float(winter_sun.sunrise), float(winter_sun.sunset))
	var ns_sum_1730 := Cal.night_schedule(17 * 60 + 30, 0.5, float(summer_sun.sunrise), float(summer_sun.sunset))
	var ns_win_1730 := Cal.night_schedule(17 * 60 + 30, 0.5, float(winter_sun.sunrise), float(winter_sun.sunset))
	check.call(dl_sum_18.x < 0.42 and dl_win_18.x > 0.60 and dl_win_18.x > dl_sum_18.x + 0.20 and float(ns_win_1730.street_lamp) > 0.90 and float(ns_sum_1730.street_lamp) < 0.05, "seasonal daylight & streetlamp schedules reflect long summer days and early winter dusk")
	# 2) Pure-positive blessings cover dramatic storms (thunderstorm, hurricane, hail) & recruit_discount closes gameplay loop
	var th_bl := Cal.climate_blessing_at(10, 1, 5)
	var hur_bl := Cal.climate_blessing_at(10, 1, 9)
	var hail_bl := Cal.climate_blessing_at(10, 2, 8)
	check.call(AlmContract.validate_blessing(th_bl).is_empty() and AlmContract.validate_blessing(hur_bl).is_empty() and AlmContract.validate_blessing(hail_bl).is_empty() and float(th_bl.material_mult) > 1.0 and float(hur_bl.wood_mult) > 1.0 and float(hail_bl.material_mult) > 1.0, "dramatic storms carry pure-positive climate blessings validated by AlmanacContract")
	var disc_model = preload("res://tests/test_framework.gd").CalendarFixtureModel.new()
	var base_rec_cost: int = disc_model.effective_recruit_cost()
	disc_model.set_climate_blessing(Cal.climate_blessing_at(15, 0, 0, 720.0, "hanami", ""))
	var hanami_rec_cost: int = disc_model.effective_recruit_cost()
	var disc_snap: Dictionary = disc_model.snapshot()
	var first_lobby_id: String = String(disc_snap.lobby[0].id)
	disc_model.state.gold = hanami_rec_cost
	var rec_ok: bool = disc_model.recruit(first_lobby_id)
	check.call(hanami_rec_cost < base_rec_cost and int(disc_snap.recruit_cost) == hanami_rec_cost and int(disc_snap.recruit_base_cost) == base_rec_cost and float(disc_snap.recruit_discount) >= 0.09 and rec_ok and int(disc_model.state.gold) == 0, "hanami & caravan_market recruit_discount lowers snapshot price and deducts discounted gold on recruit")
	# 3) 7-layer procedural seasonal ambient soundscape targets (spring birds, summer cicada/chime, winter hearth, matsuri fireworks)
	var amb = game.camp_dock.ambient_audio
	amb.set_conditions(0.0, 0.15, 0, 0.10, 0.0, 0.0, "", "", "plum", 16.0)
	var lv_spr: Dictionary = amb.target_levels()
	amb.set_conditions(0.0, 0.24, 1, 0.10, 0.0, 0.0, "", "", "wind_chime", 29.0)
	var lv_sum: Dictionary = amb.target_levels()
	amb.set_conditions(0.0, 0.20, 3, 0.80, 0.4, 0.0, "", "", "yuzu_hearth", -4.0)
	var lv_win: Dictionary = amb.target_levels()
	amb.set_conditions(0.0, 0.12, 1, 0.80, 0.0, 0.0, "summer_matsuri", "", "", 25.0)
	var lv_fest: Dictionary = amb.target_levels()
	check.call(float(lv_spr.bird) > 0.5 and float(lv_sum.cicada) > 0.5 and float(lv_win.hearth) > 0.4 and float(lv_fest.festival) > 0.5, "procedural CampAmbientAudio drives spring birds, summer cicada/chime, winter hearth, and festive night beds cleanly")
	# 3b) All 12 calendar occasions have bespoke ambient soundscapes, BGM routing, ceremonial SFX cues, and celebration bursts
	var FoleyLib := preload("res://scripts/views/shared/audio/procedural_foley.gd")
	var ScoresLib := preload("res://scripts/views/shared/audio/music_scores.gd")
	var UIAudioLib := preload("res://scripts/views/shared/audio/ui_audio.gd")
	var all_occ_audio_ok := true
	for occ_id: String in ["new_year", "hanami", "tanabata", "summer_matsuri", "mid_autumn", "halloween", "christmas", "new_years_eve", "caravan_market", "lantern_night", "bonfire_feast", "starlight_watch"]:
		var is_ev: bool = occ_id in ["caravan_market", "lantern_night", "bonfire_feast", "starlight_watch"]
		var sample_dark: float = 0.15 if occ_id in ["new_year", "hanami", "caravan_market"] else 0.78
		amb.set_conditions(0.0, 0.14, 1, sample_dark, 0.0, 0.0, "" if is_ev else occ_id, occ_id if is_ev else "", "", 18.0)
		var track_name: String = ScoresLib.occasion_track(occ_id)
		var ritual_cue: String = UIAudioLib.ritual_cue_for(occ_id)
		var wav := FoleyLib.contacts(ritual_cue, 0)
		if float(amb.target_levels().festival) <= 0.25 or amb._festival_points.is_empty() or not ScoresLib.TRACKS.has(track_name) or wav == null or wav.data.is_empty():
			all_occ_audio_ok = false
	check.call(all_occ_audio_ok, "all 12 calendar festivals & special events map to valid festival BGM scores, ambient point banks, and synthesized ceremonial SFX")
	game.camp_dock.set_occasion_override("summer_matsuri", "")
	game.camp_dock.trigger_festival_celebration("summer_matsuri")
	check.call(game.camp_dock.building_fx.is_celebrating(), "triggering a festival ritual activates the camp-wide celebration burst")
	# 3c) Living camp FX: 4-tier growth ornaments, dusk West->East lamp stagger, desk-toy interactions, courtyard celebration sync & reduced motion
	var LivingFxCls := preload("res://scripts/views/camp/atmosphere/camp_living_fx.gd")
	check.call(LivingFxCls.growth_tier(1, 0) == 0 and LivingFxCls.growth_tier(5, 0) == 1 and LivingFxCls.growth_tier(1, 8) == 2 and LivingFxCls.growth_tier(16, 0) == 3 and LivingFxCls.growth_tier(22, 0) == 4 and LivingFxCls.growth_tier(1, 24) == 4, "4-tier camp growth/achievement ornament thresholds resolve deterministically")
	game.camp_dock.set_growth_progress(22, 24)
	game.pages.camp.set_growth_progress(22, 24)
	check.call(game.camp_dock.building_fx.growth_tier == 4 and game.pages.camp.backdrop.growth_tier == 4, "4-tier growth ornaments synchronize across both desktop CampDock and Camp Management Courtyard")
	game.pages.camp.trigger_festival_celebration("summer_matsuri")
	check.call(game.pages.camp.backdrop.is_celebrating(), "Camp Management Courtyard synchronizes festival celebration bursts cleanly")
	var dusk_lamps := LivingFxCls.sync_streetlamp_stagger(game.camp_dock.streetlamps, PackedFloat32Array(), 1102.0, 360.0, 1110.0, Cal)
	var lit_arr: PackedFloat32Array = dusk_lamps.lit
	check.call(lit_arr.size() >= 2 and lit_arr[0] >= lit_arr[lit_arr.size() - 1], "dusk streetlamps stagger smoothly West-to-East")
	var lfx = game.camp_dock.living_fx
	var toy_ctx := {"lamps": [Vector2(100, 120)], "forge_anchor": Vector2(260, 125), "facilities": {"camp": {"rect": Rect2(400, 60, 120, 90)}}, "occ": "summer_matsuri"}
	check.call(lfx.try_interact_at(Vector2(102, 120), toy_ctx) == "stone_lantern" and lfx.try_interact_at(Vector2(262, 124), toy_ctx) == "hearth_crackle" and lfx.try_interact_at(Vector2(620, 56), toy_ctx) == "festival_firework_crackle" and lfx.try_interact_at(Vector2(450, 90), toy_ctx) == "", "desk-toy interactions respond to streetlamps, forge hearth, and open festival sky without hijacking facility rects")
	lfx.set_motion_enabled(false)
	check.call(lfx.active_count() == 0 and not lfx.is_processing(), "reduced motion clears and halts CampLivingFx cleanly")
	lfx.set_motion_enabled(true)
	game.camp_dock.set_occasion_override("", "")
	# 4) CampDock top-left Almanac plaque festival mini-badge, Residence window rain sync & SeasonalSlipToast literary slip
	game.camp_dock.set_occasion_override("hanami", "")
	await tree.process_frame
	check.call(game.camp_dock._occasion_badge_label != null and game.camp_dock._occasion_badge_label.visible and game.camp_dock._occasion_badge_label.text == "花见" and game.camp_dock._occasion_badge_icon.visible, "CampDock top-left Almanac plaque displays festival mini-emblem and short name on active occasion days")
	game.camp_dock.set_occasion_override("", "")
	await tree.process_frame
	check.call(not game.camp_dock._occasion_badge_label.visible, "CampDock occasion mini-badge hides cleanly on ordinary non-festival days")
	game.camp_dock.calendar.weather_override = 6
	game.camp_dock.refresh_environment()
	await tree.process_frame
	check.call(game.pages.roster.hall_stage.rain_rate >= 0.0 and game.camp_dock.weather.target_rates.x > 2.0, "Residence hall window synchronizes live precipitation state with CampDock")
	game.camp_dock.calendar.weather_override = -1
	game.camp_dock.refresh_environment()
	await tree.process_frame
	game.show_seasonal_slip("花见", "春樱盛放满蹊，营地飘满花瓣", Art.occasion_stamp_texture("hanami", true, 26), Color("c96c82"), 5.5, {
		"category": "营地节庆",
		"blessing": "金币 +10% 招贤微折",
		"fx_theme": "blossom",
		"scene_state": {"season": 0, "weather": 0, "day_num": 15, "minute": 630.0, "festival_id": "hanami"},
	})
	check.call(game.seasonal_showcase_window != null and game.seasonal_showcase_window.visible and (DisplayServer.get_name() == "headless" or game.seasonal_showcase_window.unfocusable) and game.seasonal_slip_dock == null and game.seasonal_slip_mgmt != null and game.seasonal_slip_mgmt.is_showing() and game.seasonal_slip_mgmt.current_title().contains("花见") and game.seasonal_slip_mgmt.vista_window().festival_id == "hanami", "Seasonal showcase presents inside an independent centered unfocusable Window with live animated Ukiyo-e Vista and zero camp dock overlap")
	var slip_rclick := InputEventMouseButton.new()
	slip_rclick.button_index = MOUSE_BUTTON_RIGHT
	slip_rclick.pressed = true
	game.seasonal_slip_mgmt.set_motion_enabled(false)
	game.seasonal_slip_mgmt._gui_input(slip_rclick)
	check.call(not game.seasonal_slip_mgmt.is_showing() and not game.seasonal_showcase_window.visible, "right-clicking the seasonal showcase dismisses it cleanly, hides the independent window, and honors reduced motion")
	game.seasonal_slip_mgmt.set_motion_enabled(true)
	check.call(Art.solar_term_stamp_texture(0, 26).get_size() == Vector2(26, 26) and Art.solar_term_stamp_texture(3, 22).get_size() == Vector2(22, 22), "AlmanacArt loads fitted management and compact seasonal woodblock stamps")
	# Weather 2.0 regressions: 5 multi-day synoptic spells, Teru Teru Bozu tomorrow prayer & 100%-silent CampTactileFx
	var spells_ok: bool = Cal.SYNOPTIC_SPELLS.size() == AlmContract.SYNOPTIC_SPELLS_COUNT
	var spell_fest_collision := false
	for sp: Dictionary in Cal.SYNOPTIC_SPELLS:
		var sp_s: int = int(sp.season)
		var sp_st: int = int(sp.start_day)
		var sp_ws: Array = sp.weathers
		for idx in sp_ws.size():
			var dn: int = sp_s * Cal.DAYS_PER_SEASON + sp_st + idx
			var q: Dictionary = Cal.synoptic_spell_at(dn)
			var c_sp: Dictionary = game.camp_dock.calendar.conditions(dn, false)
			var b_sp: Dictionary = Cal.climate_blessing_at(dn, sp_s, int(sp_ws[idx]))
			if String(q.get("id", "")) != String(sp.id) or int(q.get("day_index", 0)) != idx + 1 or int(c_sp.weather) != int(sp_ws[idx]) or not AlmContract.validate_blessing(b_sp).is_empty():
				spells_ok = false
			if not Cal.camp_festival_at(dn).is_empty():
				spell_fest_collision = true
	check.call(spells_ok and not spell_fest_collision, "all 5 multi-day synoptic weather spells match deterministic sequences, pure-positive blessings, and avoid major festivals")
	# Teru Teru Bozu prayer cycle, immediate tomorrow forecast update, persistence round-trip & expiry
	check.call(AlmContract.is_valid_prayer_mode("") and AlmContract.is_valid_prayer_mode("sunny") and AlmContract.is_valid_prayer_mode("rainy") and not AlmContract.is_valid_prayer_mode("storm") and UIIcons.teru_bozu("sunny", 14).get_size() == Vector2(14, 14), "AlmanacContract validates Teru Teru Bozu prayer modes and AlmanacArt renders 14x14 pixel charms")
	game.camp_dock.set_calendar_date({"year": 1, "season": 1, "day": 10}) # Day before Plum Rain (Summer 11-14)
	await tree.process_frame
	var cur_d: int = int(game.camp_dock.conditions.day)
	var nat_tom_w: int = int(game.camp_dock.calendar.conditions(cur_d + 1, false).weather)
	book.set_view_mode("forecast", false)
	await tree.process_frame
	check.call(book.teru_bozu_btn != null and book.teru_bozu_btn.text == "晴天娃娃" and String(book.forecast_rows[0].data.get("spell_id", "")) == "plum_rain", "Forecast spread displays tomorrow's Plum Rain synoptic spell ribbon in row 0 and resting Teru Teru Bozu control")
	var term_marks: Array = book.forecast_rows[0].data.date_marks
	var next_day_marks: Array = book.forecast_rows[1].data.date_marks
	check.call(term_marks.any(func(mark): return mark.id == "solar_08" and mark.color == book.SEASON_INKS[1])
		and not next_day_marks.any(func(mark): return mark.id == "solar_08"),
		"forecast marks a solar term with its seasonal icon and color only on the first day")
	book.teru_bozu_btn.pressed.emit()
	await tree.process_frame
	var prayed_tom: Dictionary = game.camp_dock.calendar.conditions(cur_d + 1, false)
	check.call(game.camp_dock.calendar.prayer_mode == "sunny" and game.camp_dock.calendar.prayer_target_day == cur_d + 1 and bool(prayed_tom.prayer_active) and int(prayed_tom.weather) != nat_tom_w and book.teru_bozu_btn.text == "祈晴中" and game.camp_dock.building_fx.prayer_mode == "sunny", "clicking Teru Teru Bozu prays sunny for tomorrow, updates Forecast + HQ eave immediately, and nudges tomorrow's rain")
	var saved_prefs: Dictionary = game.get_preferences()
	game.camp_dock.set_weather_prayer("")
	game.camp_dock.restore_environment(saved_prefs)
	check.call(game.camp_dock.calendar.prayer_mode == "sunny" and game.camp_dock.calendar.prayer_target_day == cur_d + 1, "Teru Teru Bozu prayer persists cleanly inside camp_environment preferences without changing SaveStore v12")
	game.camp_dock.cycle_weather_prayer() # sunny -> rainy
	check.call(game.camp_dock.calendar.prayer_mode == "rainy" and game.camp_dock.building_fx.prayer_mode == "rainy", "cycling Teru Teru Bozu switches from upright sunny prayer to upside-down rainy prayer")
	var expired: bool = game.camp_dock.calendar.clear_expired_prayer(cur_d + 2)
	check.call(expired and game.camp_dock.calendar.prayer_mode.is_empty() and game.camp_dock.calendar.prayer_target_day == 0, "Teru Teru Bozu prayer automatically clears once the prayed day passes")
	game.camp_dock.set_weather_prayer("")
	book.set_view_mode("calendar", false)
	game.camp_dock.calendar.origin = 0
	game.camp_dock.refresh_environment()
	await tree.process_frame
	# 100%-silent CampTactileFx canopy brush, wet puddle ripples & reduced-motion freeze
	var tfx = game.camp_dock.tactile_fx
	check.call(tfx != null and tfx.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CampDock mounts non-blocking 100%-silent CampTactileFx overlay")
	var test_canopies: Array[Rect2] = [Rect2(40.0, 44.0, 80.0, 60.0)]
	tfx.set_motion_enabled(true)
	var brushed_tree: bool = tfx.brush_at(Vector2(70.0, 66.0), 0, 0.2, 0.0, 0.0, test_canopies, true)
	var brushed_puddle: bool = tfx.brush_at(Vector2(220.0, tfx.size.y * 0.85), 0, 0.2, 0.55, 0.0, test_canopies, true)
	check.call(brushed_tree and tfx.particle_count() > 0 and brushed_puddle and tfx.ripple_count() > 0, "CampTactileFx spawns seasonal canopy petals and wet-ground pixel ripples silently on brush")
	tfx.set_motion_enabled(false)
	check.call(tfx.particle_count() == 0 and tfx.ripple_count() == 0, "CampTactileFx clears active particles and ripples immediately under reduced motion")
	tfx.set_motion_enabled(true)
	game.camp_dock.set_occasion_override("", "")
	await tree.process_frame
	game.refs.camp_shortcut.pressed.emit()
	check.call(game.active_page == "camp" and game.pages.camp.is_visible_in_tree(), "camp level shortcut opens headquarters")
	check.call(not book.rain.visible and not book.sky.visible and not book.page_flip.visible, "full-window weather and top-level page-flip overlay hide cleanly when the almanac closes")
	# Restrained interaction polish: click resource -> storehouse; click active dock entry -> close drawer then collapse window
	game.camp_dock.storehouse_requested.emit()
	check.call(game.active_page == "camp" and game.pages.camp.active_drawer == "store", "clicking a CampDock resource indicator jumps directly into the 本阵 storehouse")
	game.nav.camp.pressed.emit()
	check.call(game.management_window.visible and game.pages.camp.active_drawer.is_empty(), "clicking the already-open CampDock entry closes an open inner drawer first")
	game.nav.camp.pressed.emit()
	check.call(not game.management_window.visible, "clicking the already-open CampDock entry again collapses the management window back to camp")
	# FloatingStatus blank-area drag & double-click expand
	var status_dragged := [false]
	var status_expanded := [false]
	game.floating_status.drag_requested.connect(func(): status_dragged[0] = true)
	game.floating_status.expand_requested.connect(func(): status_expanded[0] = true)
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	game.floating_status.gui_input.emit(click_ev)
	var dbl_ev := InputEventMouseButton.new()
	dbl_ev.button_index = MOUSE_BUTTON_LEFT
	dbl_ev.pressed = true
	dbl_ev.double_click = true
	game.floating_status.gui_input.emit(dbl_ev)
	check.call(status_dragged[0] and status_expanded[0], "FloatingStatus card body supports blank-area dragging and double-click expand")
	# ResidenceHallStage wheel debounce prevents double-skipping floors on rapid wheel ticks
	hall.present_roster(game.character_library, hall.floor_info(0).entries, [], "", 3, -1)
	hall.go_to_floor(0, false)
	hall._last_wheel_ms = 0
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	hall._gui_input(wheel_up)
	hall._gui_input(wheel_up)
	check.call(hall.current_floor == 1, "ResidenceHallStage debounces rapid mouse-wheel ticks so one flick moves exactly one floor")
	await check_management_sheet(tree, game, check)
	game.queue_free()
	await tree.process_frame

func check_legacy_roles(check: Callable) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var state := model.export_state()
	var ids := {}
	state.camp_hub.erase("guide_tasks")
	for origin: String in Rules.book.heroes:
		var uid: String = origin if state.five_class.members.has(origin) else Rules.add_individual(state, origin)
		var member: Dictionary = state.five_class.members[uid]
		ids[uid] = origin
		for key in ["base_class_id","template_id","branch_id","has_specialized","free_respec_used","career_revision","talent_ranks"]:
			member.erase(key)
		member.quality = 2
		member.breaks = 2
	for row: Dictionary in state.roster: row.level = 41
	var before := state.duplicate(true)
	model.restore_state(state)
	check.call(before == state, "loading a legacy roster never rewrites its input")
	for uid: String in ids:
		var data := model.class_career_data(uid)
		var base := Rules.job(ids[uid])
		var request := {"action":"career","choice_id":base+".a","target_uid":uid,"expected_revision":0}
		var q := model.availability("five_progression", JSON.stringify(request))
		check.call(data.get("career", {}).get("base_class_id") == base and q.ok, "legacy role and career quote " + uid)
	var invalid := {}
	check.call(not Rules.bind_roster_career({"id":"s7", "archetype":"knight"}, invalid) and invalid.is_empty(), "conflicting legacy role is not guessed")
	var hero: Dictionary = model.state.five_class.members.rogue
	hero.merge({"career_revision":2, "branch_id":"rogue.a", "has_specialized":true,
		"free_respec_used":true, "talent_ranks":{"rogue.basic.a1":1}}, true)
	var invested := hero.duplicate(true)
	model.restore_state(model.export_state())
	check.call(model.state.five_class.members.rogue == invested, "existing branch, free switch and points survive reload")


func check_management_sheet(tree: SceneTree, game: Control, check: Callable) -> void:
	var classes := preload("res://scripts/models/roster/five_class_model.gd").new()
	LobbyFixture.prepare_legacy_roster(classes)
	var controller := preload("res://scripts/controllers/game_controller.gd").new(classes, preload("res://scripts/services/save_store.gd").new("user://management-sheet-test.json"), null)
	var panel := preload("res://scripts/views/residence/five_class_panel.gd").new()
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame
	var page: Rect2 = game.refs.management_surface.get_global_rect()
	check.call(page.encloses(panel.entry.get_global_rect()), "growth: character entry clears the tab gutter")
	for area: String in ["member", "market", "stock", "camp", "gear"]:
		if area == "member":
			panel._open_member("rogue")
		else:
			panel._open_facility(area)
		await tree.process_frame
		await tree.process_frame
		check.call(panel.sheet.get_global_rect().is_equal_approx(page) and page.encloses(panel.page_heading.get_global_rect())
			and page.encloses(panel.purse.get_global_rect()) and not page.intersects(game.refs.home.get_global_rect()),
			"growth: full title, wallet and return tab fit the window mask for " + area)
		game.refs.home.pressed.emit()
		check.call(not panel.sheet.visible and game.management_window.visible, "growth: one tab click closes only " + area)
	panel._open_member("rogue")
	panel._section("talents")
	await tree.process_frame
	check.call(panel.content.find_child("Node17", true, false) != null
		and panel.content.find_child("Add0", true, false).disabled, "first skill shows the complete tree without spendable points")
	(panel.content.find_child("Skill_passive", true, false) as Button).pressed.emit()
	check.call(panel.content.find_child("Add0", true, false) == null, "passive remains a preview before specialization")
	classes.state.five_class.promotion_stones = 7  # White to green costs 1, green to blue costs 6.
	panel._open_member("rogue")
	var overview := panel.content.find_child("FormTree", true, false)
	check.call(overview != null and overview.get_child_count() == 3 and panel.content.find_child("OverviewStats", true, false) != null,
		"overview opens with the three career cards alongside the member stats")
	var leaf := overview.get_node("Branch0") as Button
	check.call(leaf.get_meta("locked") and leaf.get("actor").modulate.a < 0.6, "locked card is a silhouette")
	leaf.pressed.emit()
	check.call(panel.section == "skills" and panel.content.find_child("FormPreview", true, false).visible
		and panel.content.find_child("ConfirmBranch", true, false) == null, "click a locked card to inspect its skills")
	panel._back()
	check.call(panel.section == "level" and classes.state.five_class.promotion_stones == 7, "back returns to overview without spending")
	(panel.content.find_child("NextGrowth", true, false) as Button).pressed.emit()
	check.call(panel.section == "quality" and panel.content.find_child("AptitudeConfirmYes", true, false) != null
		and classes.state.five_class.promotion_stones == 7, "upgrade shortcut goes directly to the quote without spending")
	(panel.content.find_child("AptitudeConfirmYes", true, false) as Button).pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeKeepButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(panel.section == "level" and classes.state.five_class.members.rogue.quality == 1
		and classes.state.five_class.promotion_stones == 6, "choosing an aptitude returns to the initiating tab")
	panel._section("quality")
	(panel.content.find_child("AptitudePromoteButton", true, false) as Button).pressed.emit()
	var confirm := panel.content.find_child("AptitudeConfirmYes", true, false) as Button
	check.call(confirm != null and not confirm.disabled, "green to blue promotion is available with six stones")
	if confirm == null or confirm.disabled:
		return
	confirm.pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeAcceptButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(classes.state.five_class.members.rogue.quality == 2 and classes.state.five_class.promotion_stones == 0,
		"second promotion consumes six stones")
	panel._section("talents")
	(panel.content.find_child("Branch0", true, false) as Button).pressed.emit()
	check.call(panel.content.find_child("ConfirmBranch", true, false).disabled
		and classes.state.five_class.members.rogue.branch_id == "", "quality does not bypass breakthrough")
	classes.member_by_id("rogue").level = 41
	classes.state.five_class.members.rogue.breaks = 2
	classes.sync_profiles()
	panel._open_member("rogue")
	panel._section("talents")
	(panel.content.find_child("Branch1", true, false) as Button).pressed.emit()
	var commit := panel.content.find_child("ConfirmBranch", true, false) as Button
	check.call(commit != null and not commit.disabled and classes.state.five_class.members.rogue.branch_id.is_empty(),
		"second breakthrough permits a free specialization preview")
	commit.pressed.emit()
	await tree.process_frame
	check.call(classes.state.five_class.members.rogue.branch_id == "rogue.b", "confirmed branch persists")
	(panel.content.find_child("Skill_basic", true, false) as Button).pressed.emit()
	(panel.content.find_child("Add0", true, false) as Button).pressed.emit()
	check.call(classes.state.five_class.members.rogue.talent_ranks.is_empty(), "point assignment remains a draft")
	(panel.content.find_child("ConfirmTalents", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(classes.state.five_class.members.rogue.talent_ranks.size() == 1, "confirm spends one skill point")
	panel.close()
	panel.queue_free()
	await tree.process_frame
	check_legacy_roles(check)
	await check_individual_roster_ui(tree, game, check)
	await check_aptitude_projection_ui(tree, game, check)
	await check_growth_guidance_and_skill_cleanup(tree, game, check)
	await check_handbook_study_and_training_ui(tree, game, check)
	await check_aptitude_reroll_and_promotion_ui(tree, game, check)
	await check_equipment_ledger_ui(tree, game, check)
	await check_equipment_v14_ui(tree, game, check)


class AptitudeFixtureModel extends "res://scripts/models/roster/five_class_model.gd":
	var injected_profiles := {}
	var injected_candidates := {}

	func class_recruit_profile(id: String, next := false) -> Dictionary:
		var base := super.class_recruit_profile(id, next)
		if not next and injected_profiles.has(id):
			var extra: Dictionary = injected_profiles[id]
			for field: String in ["quality","aptitude_cap","aptitude"]:
				base.erase(field)
			for k: Variant in extra:
				base[k] = extra[k]
		return base

	func class_candidate_profile(id: String) -> Dictionary:
		var base := super.class_candidate_profile(id)
		if injected_candidates.has(id):
			var extra: Dictionary = injected_candidates[id]
			for k: Variant in extra:
				base[k] = extra[k]
		return base


func check_aptitude_projection_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
	# 1) All global tier boundaries (1-3 白, 4-7 绿, 8-11 蓝, 12-15 紫, 16-20 金)
	var expected_tiers := {
		1: 0, 3: 0,
		4: 1, 7: 1,
		8: 2, 11: 2,
		12: 3, 15: 3,
		16: 4, 20: 4,
	}
	var all_boundaries_ok := true
	for val: int in expected_tiers:
		if Sheet._aptitude_tier(val) != int(expected_tiers[val]):
			all_boundaries_ok = false
	check.call(all_boundaries_ok, "he04: aptitude tier boundaries match 白1-3 绿4-7 蓝8-11 紫12-15 金16-20")

	var classes := AptitudeFixtureModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "cleric"
	var uid_b := Rules.add_individual(s, "cleric")
	classes.sync_profiles()
	# White quality (0, cap 8) with hp=8 (蓝), atk=1 (白, +0.5%), def=3 (白, +1.5%), plus pending candidate that must NOT render
	classes.injected_profiles[uid_a] = {
		"quality": 0,
		"aptitude_cap": 8,
		"aptitude": {"hp": 8, "atk": 1, "def": 3},
		"aptitude_pending": {"kind": "manual", "candidate": {"hp": 19, "atk": 18, "def": 17}, "locks": []},
	}
	# Gold quality (4, cap 20) with hp=4 (绿, +2.0%), atk=12 (紫, +6.0%), def=20 (金, +10.0%)
	classes.injected_profiles[uid_b] = {
		"quality": 4,
		"aptitude_cap": 20,
		"aptitude": {"hp": 4, "atk": 12, "def": 20},
	}
	# Recruit candidate with injected keys — must NEVER display aptitude
	classes.injected_candidates["cleric"] = {
		"quality": 3,
		"aptitude_cap": 17,
		"aptitude": {"hp": 15, "atk": 14, "def": 13},
	}

	var controller := preload("res://scripts/controllers/game_controller.gd").new(classes, preload("res://scripts/services/save_store.gd").new("user://aptitude-ui.json"), null)
	var panel := preload("res://scripts/views/residence/five_class_panel.gd").new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# 2) Open uid_a: white quality 8 displays blue tier, decimals, no pending candidate values
	panel._open_member(uid_a)
	panel._section("quality")
	await tree.process_frame
	await tree.process_frame
	var block := panel.content.find_child("AptitudeBlock", true, false) as Control
	check.call(block != null, "he04: owned hero with full projection mounts AptitudeBlock")
	var q_lbl := panel.content.find_child("QualityValue", true, false) as Label
	var hp_lbl := panel.content.find_child("AptitudeLabel_hp", true, false) as Label
	var atk_lbl := panel.content.find_child("AptitudeLabel_atk", true, false) as Label
	var def_lbl := panel.content.find_child("AptitudeLabel_def", true, false) as Label
	var hp_val := panel.content.find_child("AptitudeValue_hp", true, false) as Label
	var atk_val := panel.content.find_child("AptitudeValue_atk", true, false) as Label
	var def_val := panel.content.find_child("AptitudeValue_def", true, false) as Label
	var hp_bonus := panel.content.find_child("AptitudeBonus_hp", true, false) as Label
	var atk_bonus := panel.content.find_child("AptitudeBonus_atk", true, false) as Label
	var def_bonus := panel.content.find_child("AptitudeBonus_def", true, false) as Label
	var hp_tier := panel.content.find_child("AptitudeTier_hp", true, false) as Label
	var atk_tier := panel.content.find_child("AptitudeTier_atk", true, false) as Label
	var def_tier := panel.content.find_child("AptitudeTier_def", true, false) as Label
	check.call(q_lbl != null and q_lbl.text == "白", "he04: white quality label displays 白")
	check.call(hp_lbl != null and hp_lbl.text == "体质" and atk_lbl != null and atk_lbl.text == "力量" and def_lbl != null and def_lbl.text == "坚韧",
		"he04: three aptitude stat labels display 体质 / 力量 / 坚韧")
	check.call(hp_val != null and hp_val.text == "8/8" and atk_val != null and atk_val.text == "1/8" and def_val != null and def_val.text == "3/8",
		"he04: aptitude values display value/cap")
	check.call(hp_bonus != null and hp_bonus.text == "+4.0%" and atk_bonus != null and atk_bonus.text == "+0.5%" and def_bonus != null and def_bonus.text == "+1.5%",
		"he04: aptitude bonus percentages include .5 decimals")
	check.call(hp_tier != null and hp_tier.text == "蓝" and atk_tier != null and atk_tier.text == "白" and def_tier != null and def_tier.text == "白",
		"he04: white quality value 8 displays 蓝 tier while 1 and 3 display 白")
	check.call(hp_tier != null and atk_tier != null and hp_tier.get_theme_color("font_color") != atk_tier.get_theme_color("font_color"),
		"he04: blue and white tiers use distinct ink colors as well as distinct text")
	var leaks_candidate := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains("19/8") or lbl.text.contains("18/8") or lbl.text.contains("17/8"):
			leaks_candidate = true
	check.call(not leaks_candidate, "he04: aptitude_pending candidate values never render in dossier")

	# Measure 1120x700 geometry: no clipping, existing controls intact
	var sheet_rect := panel.sheet.get_global_rect()
	var block_rect := block.get_global_rect() if block != null else Rect2()
	var goal_node := panel.content.find_child("QualityPath", true, false) as Control
	var goal_rect := goal_node.get_global_rect() if goal_node != null else Rect2()
	var vbar := panel.scroll.get_v_scroll_bar()
	var scroll_max := float(vbar.max_value - vbar.page)
	check.call(sheet_rect.encloses(block_rect) and block_rect.size.y > 0 and goal_node != null and sheet_rect.encloses(goal_rect),
		"he04: AptitudeBlock and QualityPath fit inside management sheet at 1120x700 (sheet=%s, block=%s, goal=%s, vscroll=%.1f)" % [sheet_rect, block_rect, goal_rect, scroll_max])

	# 3) Switch to same-template uid_b: updates to gold quality 4 / 12 / 20 with no residual state
	panel._open_member(uid_b)
	panel._section("quality")
	await tree.process_frame
	var q_b := panel.content.find_child("QualityValue", true, false) as Label
	var hp_b_val := panel.content.find_child("AptitudeValue_hp", true, false) as Label
	var atk_b_tier := panel.content.find_child("AptitudeTier_atk", true, false) as Label
	var def_b_bonus := panel.content.find_child("AptitudeBonus_def", true, false) as Label
	var def_b_tier := panel.content.find_child("AptitudeTier_def", true, false) as Label
	check.call(q_b != null and q_b.text == "金" and hp_b_val != null and hp_b_val.text == "4/20"
		and atk_b_tier != null and atk_b_tier.text == "紫"
		and def_b_bonus != null and def_b_bonus.text == "+10.0%"
		and def_b_tier != null and def_b_tier.text == "金",
		"he04: switching same-template member updates quality, cap, bonus and tier without stale values")

	# 4) Missing / partial projection leaves legacy view with no residual AptitudeBlock
	var legacy_cases := [
		{},
		{"quality": 0, "aptitude": {"hp": 4, "atk": 5, "def": 6}}, # missing aptitude_cap
		{"quality": 0, "aptitude_cap": 8}, # missing aptitude
		{"aptitude_cap": 8, "aptitude": {"hp": 4, "atk": 5, "def": 6}}, # missing quality
		{"quality": 0, "aptitude_cap": 8, "aptitude": {"hp": 4, "atk": 5}}, # missing def
	]
	var missing_clean := true
	for idx in legacy_cases.size():
		classes.injected_profiles[uid_b] = legacy_cases[idx]
		panel._open_member(uid_b)
		panel._section("quality")
		await tree.process_frame
		if panel.content.find_child("AptitudeBlock", true, false) != null:
			missing_clean = false
	check.call(missing_clean, "he04: missing or partial aptitude projection hides AptitudeBlock with no stale nodes")

	# 5) Recruit preview must NEVER display AptitudeBlock
	panel._open_candidate("cleric")
	await tree.process_frame
	check.call(panel.tab == 2 and panel.content.find_child("AptitudeBlock", true, false) == null,
		"he04: recruit preview never renders AptitudeBlock even when candidate has injected fields")

	panel.close()
	panel.queue_free()
	await tree.process_frame

func check_individual_roster_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	var classes := ClassModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "cleric"
	var uid_b := Rules.add_individual(s, "cleric")
	check.call(not uid_b.is_empty(), "he03: created second cleric individual")
	classes.member_by_id(uid_a).level = 5
	classes.member_by_id(uid_b).level = 18
	s.five_class.buildings.tavern = 2
	s.five_class.buildings.training = 1
	classes.sync_profiles()
	var controller := preload("res://scripts/controllers/game_controller.gd").new(classes, preload("res://scripts/services/save_store.gd").new("user://identity-ui.json"), null)
	var panel := preload("res://scripts/views/residence/five_class_panel.gd").new()
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# 1) Verify stable disambiguation across roster reordering and no internal key leak
	panel._open_member(uid_a)
	await tree.process_frame
	var name_a_before: String = panel._member_name(uid_a)
	var name_b_before: String = panel._member_name(uid_b)
	var tag_a_node := panel.content.find_child("MemberIndexTag", true, false) as Label
	check.call(panel.selected == uid_a and tag_a_node != null and tag_a_node.text == "#1",
		"he03: first same-template member opens with #1 index tag")
	check.call(name_a_before != name_b_before and not name_a_before.contains(uid_b) and not name_b_before.contains(uid_b),
		"he03: same-template labels are distinct without exposing internal keys")
	var gear_section := panel.content.find_child("Section_gear", true, false) as Button
	if gear_section:
		gear_section.button_down.emit()
		panel._dirty()
		await tree.process_frame
		await tree.process_frame
		check.call(is_instance_valid(gear_section) and gear_section.is_inside_tree(), "section survives model refresh during press")
		if is_instance_valid(gear_section):
			gear_section.button_up.emit()
			gear_section.pressed.emit()
		await tree.process_frame
		var current := panel.content.find_child("Section_gear", true, false) as Button
		check.call(current != null and current.disabled and current.button_pressed and current.get_theme_stylebox("disabled") == current.get_theme_stylebox("normal"), "current section stays selected without press effects")
		panel._section("gear")
		check.call(is_instance_valid(current) and current.is_inside_tree(), "same section does not rebuild content")
	check.call(panel.content.find_child("GearWear_weapon",true,false).button_pressed and panel.content.find_child("GearBasic",true,false) == null, "member equipment begins on wear only")
	_press_gear(panel, "GoCraft")
	check.call(game.active_page == "forge" and panel.selected == uid_a, "forge targets the selected member")
	var craft_a_btn: Button = null
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_craft":
			craft_a_btn = btn
			break
	check.call(craft_a_btn != null and String(craft_a_btn.get_meta("growth_target", "")).begins_with(uid_a + "@"),
		"he03: gear craft action targets first individual uid")
	check.call(panel._back() and panel.section == "gear" and game.active_page == "roster", "back restores the member")
	# A footer button, a drag and a lost release must all use the same gate.
	var probe := Button.new()
	panel.content.add_child(probe)
	probe.button_down.emit()
	for i in 20:
		panel._dirty(true)
	await tree.process_frame
	await tree.process_frame
	check.call(is_instance_valid(probe) and panel.pending, "background bursts retain non-tab buttons")
	if is_instance_valid(probe):
		probe.button_up.emit()
	for i in 3:
		await tree.process_frame
	check.call(not panel.pending and not is_instance_valid(probe), "cancelled click flushes the latest update")
	var gate: Node = game.interaction_refresh
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	gate._window_event(mouse)
	var calls := [0]
	var callback := func() -> void: calls[0] += 1
	for i in 20:
		gate.postpone(callback)
	await tree.process_frame
	check.call(calls[0] == 0, "drag defers presentation")
	gate._cancel_press()
	for i in 3:
		await tree.process_frame
	check.call(calls[0] == 1, "lost focus releases one coalesced update")
	var squad_section := panel.content.find_child("Section_squad", true, false) as Button
	if squad_section:
		squad_section.pressed.emit()
		await tree.process_frame
	var party_a_ok := false
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "party" and String(btn.get_meta("growth_target", "")).begins_with(uid_a + "@"):
			party_a_ok = true
			break
	check.call(party_a_ok, "he03: squad action targets first individual uid")

	# Reorder roster and open second member via picker
	s.roster.reverse()
	panel._open_member(uid_b)
	await tree.process_frame
	var tag_b_node := panel.content.find_child("MemberIndexTag", true, false) as Label
	check.call(panel.selected == uid_b and tag_b_node != null and tag_b_node.text == "#2"
		and panel._member_name(uid_a) == name_a_before and panel._member_name(uid_b) == name_b_before,
		"he03: index tags stay stable after roster reorder")
	var skills_section := panel.content.find_child("Section_talents", true, false) as Button
	check.call(skills_section != null and panel.content.find_child("Section_skills", true, false) == null,
		"R97: unified skills and talents section")
	if skills_section:
		skills_section.pressed.emit()
		await tree.process_frame
	var skill_desc := panel.content.find_child("SkillDescription", true, false) as Label
	check.call(skill_desc != null and not skill_desc.text.is_empty(),
		"he03: individual dossier resolves skill description from template")
	# Check picker switches back to uid_a
	var pickers := panel.content.find_children("*", "OptionButton", true, false)
	check.call(pickers.size() >= 1, "he03: character sheet has member picker")
	if pickers.size() >= 1:
		var picker := pickers[0] as OptionButton
		var idx_a := -1
		for i in picker.item_count:
			if picker.get_item_text(i).contains("#1"):
				idx_a = i
				break
		check.call(idx_a >= 0, "he03: picker lists #1 same-template member")
		if idx_a >= 0:
			picker.item_selected.emit(idx_a)
			await tree.process_frame
			check.call(panel.selected == uid_a, "he03: picker switches back to first individual uid")
	# Check no star/copies text anywhere in character dossier
	var has_star_copy := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		var t := lbl.text
		if t.contains("星　") or t.contains("/9 份") or t.contains("升星"):
			has_star_copy = true
			break
	check.call(not has_star_copy, "he03: character dossier hides star progress, copies and star gates")
	# Verify return closes sheet
	check.call(panel._back() and not panel.sheet.visible, "he03: back closes character sheet cleanly")

	# 2) Test market: count peers by job and preview another recruit without spending
	panel._open_facility("market")
	await tree.process_frame
	var market_has_star := false
	var market_owned_text := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains("升二星") or lbl.text.contains("升三星") or lbl.text.contains("/9 份"):
			market_has_star = true
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if btn.text.contains("已有 2 人"):
			market_owned_text = true
	var offers := {}
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if btn.get_meta("growth_action", "") == "five_hire":
			offers[btn.get_meta("growth_target")] = true
	check.call(not market_has_star and offers.size() == 5 and offers.has_all(s.five_class.tavern.offers.keys()),
		"he03: tavern exposes each of five stable offers once without star wording")
	var offer_id: String = offers.keys()[0]
	var offered: Dictionary = s.five_class.tavern.offers[offer_id]
	var inspect := panel.content.find_child("TavernOffer_" + offer_id, true, false) as Button
	var before_inspect := classes.export_state()
	inspect.pressed.emit()
	await tree.process_frame
	var preview := classes.class_offer_profile(offered.origin, offer_id)
	check.call(preview.quality == offered.quality and preview.aptitude == offered.aptitude
		and panel.content.find_child("AptitudeBlock", true, false) != null and classes.export_state() == before_inspect,
		"tavern preview uses the selected offer without spending or rolling")
	check.call(panel._back() and panel.tab == 4 and panel.market_area == "hire", "candidate returns to offers")
	panel._open_candidate("cleric")
	await tree.process_frame
	check.call(panel.tab == 2 and panel.section == "acquire" and panel.recruit_id == "cleric",
		"he03: opening an already-owned template in market opens acquire preview")
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains("已有 2 人"):
			market_owned_text = true
	check.call(market_owned_text, "he03: owned count is aggregated by base profession")

	# Exercise the controller transaction against a template also held as a legacy key.
	s.gold = 50000
	var before := classes.export_state()
	var draft := classes.class_candidate_profile("cleric")
	var quote := classes.availability("five_direct", "cleric")
	check.call(before == classes.export_state() and draft.level == 1, "recruit preview starts at level 1, not the existing cleric")
	panel.tab = 4
	panel._use("five_direct", "cleric", "ok")
	var uid_c := String(s.roster.back().id)
	check.call(uid_c != uid_b and panel.selected == uid_c and panel.tab == 0 and panel.from_market,
		"real recruit action focuses new individual")
	var actual: Dictionary = classes.member_by_id(uid_c).five
	var no_roll: Dictionary = s.five_class.duplicate(true)
	no_roll.members[uid_c].erase("aptitude")
	var neutral := Rules.profile(classes.member_by_id(uid_c), no_roll)
	check.call(not draft.has("aptitude") and Rules.Aptitude.valid(0, actual.aptitude) and actual.hp > neutral.hp and actual.atk >= neutral.atk, "review94: preview is neutral and real aptitude is applied")
	check.call(s.gold == 50000 - quote.cost and actual.level == draft.level and neutral.atk == draft.atk and neutral.hp == draft.hp and neutral.def == draft.def and actual.xp == draft.xp,
		"recruit preview and price match the issued individual")

	# 4) Test 200-member cap: single dossier build, scrollable training tail, full-roster market hint
	var last_uid := uid_c
	while s.roster.size() < Rules.MEMBER_LIMIT:
		var added := Rules.add_individual(s, "rogue")
		if added.is_empty(): break
		last_uid = added
	classes.sync_profiles()
	panel._open_member(last_uid)
	await tree.process_frame
	var portraits := panel.content.find_children("CharacterPortrait", "TextureRect", true, false)
	check.call(panel.selected == last_uid and portraits.size() == 1,
		"he03: 200-member roster builds only a single dossier for the last member")
	panel._open_facility("market")
	await tree.process_frame
	var full_hint := false
	var direct_disabled := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains("200 / 200") or lbl.text.contains("名册已满"):
			full_hint = true
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_hire" and btn.disabled:
			direct_disabled = true
	check.call(full_hint and direct_disabled, "he03: full 200-member roster shows count/full hint and disables recruit")
	panel.tab = 3
	panel.camp_area = "training"
	panel._render()
	await tree.process_frame
	check.call(panel.camp_area == "build" and panel.content.find_child("Activity_training", true, false) == null,
		"he04: retired reserve training tab is removed and falls back to build")
	panel.close()
	panel.queue_free()
	await tree.process_frame


func check_class_growth(check: Callable) -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var model := ClassModel.new()
	LobbyFixture.prepare_legacy_roster(model)
	model.state.gold = 10000
	model.state.materials.dust = 1000
	model.state.materials.iron = 1000
	model.state.materials.hide = 1000
	var f: Dictionary = model.state.five_class
	var d: Dictionary = f.members.rogue
	model.grant_team_xp(0, 100000)
	var free := model.class_recruit_profile("rogue")
	check.call(free.tech == 0 and free.ult == 0, "growth: XP alone cannot unlock skills")
	d.breaks = 1
	free = model.class_recruit_profile("rogue")
	check.call(free.tech == 1 and free.ult == 0 and d.spent.tech == 0, "growth: free breakthrough skill")
	d.breaks = 0
	d.tech = 2
	d.spent.tech = 100
	d.paths = [1, 0]
	var uid := ClassModel.Rules.new_item(f, "trinket", 0, 0, "rogue")
	d.items.trinket = uid
	f.buildings.forge = 2
	f.inventory[uid].enhance = 1
	model.restore_state(model.state.duplicate(true))
	d = model.state.five_class.members.rogue
	check.call(d.tech == 2 and d.spent.tech == 100 and d.paths == [1, 0] and model.state.five_class.inventory[uid].enhance == 1,
		"growth: retain paid skills, paths and enhancement on restore")
	var before: Dictionary = model.state.duplicate(true)
	for pair: Array in [["five_gift","rogue@trinket@0@5"],["five_upgrade","rogue@trinket@"+uid]]:
		check.call(not model.availability(pair[0],pair[1]).ok and not model.execute(pair[0],pair[1]).ok, "growth: earned gates " + pair[0])
	check.call(model.state == before, "growth: no side effects on refused purchases")
	check.call(model.availability("five_craft","rogue@trinket@2").ok and model.execute("five_craft","rogue@trinket@2").ok, "growth: enabled five_craft")
	for slot: String in ["weapon", "armor", "trinket"]:
		var target := "rogue@" + slot
		var made: Dictionary = model.execute("five_craft", target + "@1")
		check.call(made.ok, "growth: craft " + slot)
		if made.ok:
			check.call(model.execute("five_wear", target + "@" + made.uid).ok, "growth: wear " + slot)
			check.call(model.execute("five_enhance", target + "@" + made.uid).ok, "growth: enhance " + slot)

	var base: Dictionary = before.roster[0].five
	var current: Dictionary = model.state.roster[0].five
	check.call(current.atk > base.atk and current.hp > base.hp and current.def > base.def and current.interval < base.interval,
		"growth: retain attack, health, armor and speed bonuses")
	if model.class_snapshot().core_enabled:
		check.call(not model.availability("five_craft","cleric@trinket@1").ok, "growth: fixed healing rate")
	var aid: Dictionary = model.execute("five_craft", "cleric@trinket@2")
	check.call(aid.ok, "growth: priest can craft healing trinket")
	if aid.ok:
		check.call(model.execute("five_wear", "cleric@trinket@" + aid.uid).ok, "growth: equip healing trinket")
		check.call(model.execute("five_enhance", "cleric@trinket@" + aid.uid).ok, "growth: enhance healing trinket")

	const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
	var library := preload("res://scripts/views/shared/characters/character_library.gd").new()
	for level: int in [30, 100]:
		var root := VBoxContainer.new()
		var page := Sheet.new()
		var member := model.member_by_id("rogue")
		member.level = level
		d.breaks = 1 if level == 30 else 4
		model.sync_profiles()
		page.build(root, "rogue", member.five, model.class_catalog(), model, library, true)
		var bars := root.find_children("*", "ProgressBar", true, false)
		check.call(bars.size() == 1 and bars[0].max_value == (int(model.class_catalog().xp[level - 1]) if level == 30 else 1), "growth: XP bar " + str(level))
		root.free()


class GrowthGuidanceFixtureModel extends "res://scripts/models/roster/five_class_model.gd":
	var custom_catalog := {}
	var injected_profiles := {}

	func class_catalog() -> Dictionary:
		if not custom_catalog.is_empty():
			return custom_catalog
		return super.class_catalog()

	func class_recruit_profile(id: String, next := false) -> Dictionary:
		var base := super.class_recruit_profile(id, next)
		if not next and injected_profiles.has(id):
			var extra: Dictionary = injected_profiles[id]
			for k: Variant in extra:
				base[k] = extra[k]
		return base


func check_growth_guidance_and_skill_cleanup(tree: SceneTree, game: Control, check: Callable) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
	var classes := GrowthGuidanceFixtureModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "cleric"
	var uid_b := Rules.add_individual(s, "cleric")
	var uid_c := Rules.add_individual(s, "rogue")
	classes.member_by_id(uid_a).level = 1
	classes.member_by_id(uid_b).level = 20
	s.five_class.members[uid_b].breaks = 0
	s.five_class.members[uid_b].xp = 350
	classes.member_by_id(uid_c).level = 100
	s.five_class.members[uid_c].breaks = 4
	s.five_class.buildings.training = 1
	s.party = [uid_a]
	s.party_b = []
	s.five_class.training = {}
	classes.sync_profiles()

	var controller := preload("res://scripts/controllers/game_controller.gd").new(classes, preload("res://scripts/services/save_store.gd").new("user://he04-guidance-ui.json"), null)
	var panel := preload("res://scripts/views/residence/five_class_panel.gd").new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# 1) Party membership alone does not grant idle income.
	panel._open_member(uid_a)
	await tree.process_frame
	var goal_a := panel.content.find_child("LevelGoal", true, false) as Label
	var hint_a := panel.content.find_child("LevelHint", true, false) as Label
	var depart_a := panel.content.find_child("ExperienceExpedition", true, false) as Button
	check.call(goal_a != null and String(goal_a.get_meta("growth_state", "")) == "gaining"
		and hint_a != null and hint_a.text.contains("未挂机") and not hint_a.text.contains("自动升级") and hint_a.text.contains("甲队")
		and depart_a != null and not depart_a.disabled,
		"he04: in-party hero distinguishes inactive idle income and shows the expedition action")

	# 2) Legacy training map entry no longer grants follow-team wording
	s.party = []
	s.five_class.training = {uid_a: 1}
	classes.sync_profiles()
	panel._open_member(uid_a)
	await tree.process_frame
	var hint_train := panel.content.find_child("LevelHint", true, false) as Label
	var depart_train := panel.content.find_child("ExperienceExpedition", true, false) as Button
	check.call(hint_train != null and not hint_train.text.contains("跟随") and hint_train.text.contains("未挂机")
		and panel.content.find_child("StudyPanel",true,false) != null and depart_train == null,
		"he04: legacy training entry is ignored in favor of reserve + handbook wording")

	# 3) Reserve hero: states no expedition XP while allowing handbook study
	s.five_class.training = {}
	classes.sync_profiles()
	panel._open_member(uid_a)
	await tree.process_frame
	var hint_res := panel.content.find_child("LevelHint", true, false) as Label
	check.call(hint_res != null and hint_res.text.contains("未挂机")
		and panel.content.find_child("ExperienceExpedition", true, false) == null,
		"he04: idle reserve hero explicitly states it does not gain expedition XP")

	# 4) Pending personal breakthrough: unavailable (short resources) vs available (enough resources)
	s.gold = 0
	s.metals = 0
	panel._open_member(uid_b)
	await tree.process_frame
	var goal_b := panel.content.find_child("LevelGoal", true, false) as Label
	var stored_b := panel.content.find_child("StoredXp", true, false) as Label
	var break_btn_off: Button = null
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_break":
			break_btn_off = btn
	check.call(goal_b != null and String(goal_b.get_meta("growth_state", "")) == "break"
		and stored_b != null and stored_b.text.contains("350")
		and break_btn_off != null and break_btn_off.disabled,
		"he04: breakthrough state shows stored XP and disables five_break when resources are insufficient")

	s.gold = 50000
	s.metals = 5
	s.five_class.drops.stones.break_1 = 1
	panel._open_member(uid_b)
	await tree.process_frame
	var break_btn_on: Button = null
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_break":
			break_btn_on = btn
	check.call(break_btn_on != null and not break_btn_on.disabled,
		"he04: breakthrough state enables five_break when resources are sufficient")
	var sheet_rect := panel.sheet.get_global_rect()
	var hint_b := panel.content.find_child("LevelHint", true, false) as Control
	var stored_b_ctrl := panel.content.find_child("StoredXp", true, false) as Control
	check.call(hint_b != null and stored_b_ctrl != null and sheet_rect.encloses(hint_b.get_global_rect())
		and sheet_rect.encloses(stored_b_ctrl.get_global_rect()) and sheet_rect.encloses(break_btn_on.get_global_rect()),
		"he04: breakthrough hint, stored XP and action button fit inside 1120x700 sheet")

	# 5) Camp-fire limited state (via fixture catalog cap)
	var gated_catalog := classes.class_catalog().duplicate(true)
	gated_catalog.camp_progression.hero_level_cap[0] = 20
	classes.custom_catalog = gated_catalog
	panel.catalog = gated_catalog
	s.camp = 1
	panel._open_member(uid_b)
	await tree.process_frame
	var goal_camp := panel.content.find_child("LevelGoal", true, false) as Label
	var open_camp := panel.content.find_child("OpenCampButton", true, false) as Button
	check.call(goal_camp != null and String(goal_camp.get_meta("growth_state", "")) == "camp_gate"
		and open_camp != null and open_camp.visible,
		"he04: camp-fire capped hero distinguishes camp_gate state and shows camp jump button")
	classes.custom_catalog = {}
	panel.catalog = classes.class_catalog()

	# 6) Max level state (Lv 100)
	panel._open_member(uid_c)
	await tree.process_frame
	var goal_max := panel.content.find_child("LevelGoal", true, false) as Label
	var max_has_break := false
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_break":
			max_has_break = true
	check.call(goal_max != null and String(goal_max.get_meta("growth_state", "")) == "max" and not max_has_break,
		"he04: Lv 100 hero displays max state without breakthrough action")

	# 7) Skill details cleanup: 0/1 projection, no paid actions, no tier numerals, actual multiplier, unlock & energy preserved
	var sample_source := "造成 100→160%A 伤害"
	check.call(Sheet.skill_value(sample_source, 0) == Sheet.skill_value(sample_source, 1)
		and Sheet.skill_value(sample_source, 1) == Sheet.skill_value(sample_source, 5)
		and Sheet.skill_value(sample_source, 1).contains("100%"),
		"he04: skill_value displays fixed first-tier multiplier without rank interpolation")

	# Inspect the branch before it can be chosen.
	panel._open_member(uid_a)
	panel._section("talents")
	await tree.process_frame
	var locked_checks_ok := true
	var expected_unlocks := {"tech": "突破一次", "ult": "突破三次", "passive": "突破两次"}
	var browse := panel.content.find_child("Branch0", true, false) as Button
	if browse:
		browse.pressed.emit()
		await tree.process_frame
	var confirm := panel.content.find_child("ConfirmBranch", true, false) as Button
	check.call(confirm != null and confirm.disabled, "R97: early branch previews cannot commit")
	for skill_key: String in ["basic", "tech", "ult", "passive"]:
		var tab := panel.content.find_child("Skill_" + skill_key, true, false) as Button
		if tab == null:
			locked_checks_ok = false
			continue
		tab.pressed.emit()
		await tree.process_frame
		var hdr := panel.content.find_child("SkillHeader", true, false) as Label
		var desc := panel.content.find_child("SkillDescription", true, false) as Label
		if hdr == null or desc == null or not sheet_rect.encloses(desc.get_global_rect()):
			locked_checks_ok = false
		if expected_unlocks.has(skill_key) and (hdr == null or not hdr.text.contains("开放") or not hdr.text.contains(expected_unlocks[skill_key])):
			locked_checks_ok = false
		if skill_key == "ult" and (hdr == null or not hdr.text.contains("100 能量")):
			locked_checks_ok = false
		if skill_key in ["ult", "passive"] and hdr != null:
			var preview: Dictionary = panel.catalog.branch_options.cleric[0]
			if not hdr.text.contains(preview.skill_cues[skill_key]):
				locked_checks_ok = false
		for btn: Button in panel.content.find_children("*", "Button", true, false):
			if String(btn.get_meta("growth_action", "")) in ["five_tech", "five_ult", "five_refund"]:
				locked_checks_ok = false
	check.call(locked_checks_ok, "he04: locked skill projection shows breakthrough and career unlocks, energy, no paid buttons, and fits 1120x700")

	# Switch to a specialized individual of the same class.
	classes.member_by_id(uid_b).level = 60
	s.five_class.members[uid_b].merge({"breaks": 3, "branch_id": "cleric.a", "has_specialized": true}, true)
	classes.sync_profiles()
	panel._open_member(uid_b)
	panel._section("talents")
	await tree.process_frame
	var unlocked_checks_ok := true
	for skill_key: String in ["basic", "tech", "passive", "ult"]:
		var tab := panel.content.find_child("Skill_" + skill_key, true, false) as Button
		if tab == null:
			unlocked_checks_ok = false
			continue
		tab.pressed.emit()
		await tree.process_frame
		var hdr := panel.content.find_child("SkillHeader", true, false) as Label
		if hdr == null or not hdr.text.contains("自动习得"):
			unlocked_checks_ok = false
		if hdr != null and (hdr.text.ends_with(" I") or hdr.text.contains(" II") or hdr.text.contains(" III") or hdr.text.contains(" IV") or hdr.text.contains(" V")):
			unlocked_checks_ok = false
		if skill_key == "ult" and (hdr == null or not hdr.text.contains("100 能量")):
			unlocked_checks_ok = false
		for btn: Button in panel.content.find_children("*", "Button", true, false):
			if String(btn.get_meta("growth_action", "")) in ["five_tech", "five_ult", "five_refund"]:
				unlocked_checks_ok = false
	check.call(unlocked_checks_ok, "he04: unlocked skill projection hides tier numerals and removes all paid/refund buttons")

	panel.close()
	panel.queue_free()
	await tree.process_frame


class BreakPreviewFixtureModel extends "res://scripts/models/roster/five_class_model.gd":
	var injected_after_level := -1

	func availability(action: String, id := "") -> Dictionary:
		var base := super.availability(action, id)
		if action == "five_break" and injected_after_level > 0:
			base["after_level"] = injected_after_level
		return base


func check_handbook_study_and_training_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	var classes := BreakPreviewFixtureModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "cleric"
	var uid_b := Rules.add_individual(s, "cleric")
	var uid_break := Rules.add_individual(s, "rogue")
	var uid_max := Rules.add_individual(s, "mage")
	classes.member_by_id(uid_a).level = 1
	s.five_class.members[uid_a].xp = 10
	s.five_class.members[uid_a].handbooks_spent = 0
	classes.member_by_id(uid_b).level = 3
	s.five_class.members[uid_b].xp = 0
	s.five_class.members[uid_b].handbooks_spent = 95
	classes.member_by_id(uid_break).level = 20
	s.five_class.members[uid_break].breaks = 0
	s.five_class.members[uid_break].xp = 350
	classes.member_by_id(uid_max).level = 100
	s.five_class.members[uid_max].breaks = 4
	s.camp = 3
	s.five_class.buildings.fire = 3
	s.five_class.buildings.training = 4
	# Lv1 -> Lv2 needs 51 - 10 = 41, Lv2 -> Lv3 needs 54 (total 95), Lv3 -> Lv4 needs 57 (total 152)
	s.five_class.handbooks = 100
	classes.sync_profiles()

	var controller := preload("res://scripts/controllers/game_controller.gd").new(classes, preload("res://scripts/services/save_store.gd").new("user://he04-study-ui.json"), null)
	controller.view = game
	game.bind_snapshot_source(Callable(classes, "project_domains"))
	var panel := preload("res://scripts/views/residence/five_class_panel.gd").new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# 1) Study controls visible, invested/refundable, caps, partial quote & target input
	panel._open_member(uid_a)
	await tree.process_frame
	var handbooks_lbl := panel.content.find_child("StudyHandbooks", true, false) as Label
	var invested_lbl := panel.content.find_child("StudyInvested", true, false) as Label
	var caps_lbl := panel.content.find_child("StudyCaps", true, false) as Label
	var quote_lbl := panel.content.find_child("StudyQuote", true, false) as Label
	var target_input := panel.content.find_child("StudyTargetInput", true, false) as SpinBox
	var target_btn := panel.content.find_child("StudyTargetButton", true, false) as Button
	var max_btn := panel.content.find_child("StudyMaxButton", true, false) as Button
	check.call(handbooks_lbl != null and handbooks_lbl.text.contains("100")
		and invested_lbl != null and invested_lbl.text.contains("0")
		and caps_lbl != null and caps_lbl.text.contains("20")
		and target_btn != null and not target_btn.disabled
		and target_input != null and max_btn != null and panel.content.find_child("StudyOneButton", true, false) == null,
		"he04: study panel shows handbooks, invested/refundable, caps and one spend button")
	check.call(quote_lbl != null and quote_lbl.text.contains("41") and String(target_btn.get_meta("growth_target", "")) == uid_a + "@2",
		"he04: Lv1 quote deducts stored XP (51-10=41) and targets individual uid")

	# Raise target to 5 -> only Lv3 affordable with 100 handbooks (cost 95), partial notice + reachable target
	target_input.value = 5
	await tree.process_frame
	quote_lbl = panel.content.find_child("StudyQuote", true, false) as Label
	target_btn = panel.content.find_child("StudyTargetButton", true, false) as Button
	check.call(quote_lbl != null and quote_lbl.text.contains("仅够") and quote_lbl.text.contains("95")
		and target_btn != null and String(target_btn.get_meta("growth_target", "")) == uid_a + "@3",
		"he04: partial reachability warns player and sends actual reachable target @3")

	max_btn.pressed.emit()
	check.call(int(target_input.value) == 3 and int(s.five_class.handbooks) == 100 and classes.member_by_id(uid_a).level == 1,
		"maximum only selects the affordable target")
	panel._push_facility("camp")
	panel._back()
	var restored := panel.content.find_child("StudyTargetInput", true, false) as SpinBox
	check.call(panel.selected == uid_a and restored != null and int(restored.value) == 3, "return restores member and target")

	# 2) Same-template switch resets target and updates invested amount without leakage
	panel._open_member(uid_b)
	await tree.process_frame
	invested_lbl = panel.content.find_child("StudyInvested", true, false) as Label
	target_input = panel.content.find_child("StudyTargetInput", true, false) as SpinBox
	check.call(panel.selected == uid_b and invested_lbl != null and invested_lbl.text.contains("95")
		and target_input != null and int(target_input.value) == 4,
		"he04: switching same-template UID resets study target and displays member's own invested handbooks")

	# 3) Stale preview guard: balance change or wrong UID never mutates model
	var handbooks_before := int(s.five_class.handbooks)
	var level_before := int(classes.member_by_id(uid_b).level)
	panel._perform_study(uid_a, 2, 2, "stale", {"uid": uid_a, "handbooks": 100, "level": 1, "xp": 10, "breaks": 0, "fire": 3})
	check.call(int(s.five_class.handbooks) == handbooks_before and int(classes.member_by_id(uid_b).level) == level_before
		and panel.status.text.contains("重新确认"),
		"he04: stale preview guard blocks study after switching same-template member")

	s.five_class.handbooks = 0
	panel._perform_study(uid_b, 4, 4, "stale_bal", {"uid": uid_b, "handbooks": 100, "level": 3, "xp": 0, "breaks": 0, "fire": 3})
	await tree.process_frame
	target_btn = panel.content.find_child("StudyTargetButton", true, false) as Button
	quote_lbl = panel.content.find_child("StudyQuote", true, false) as Label
	check.call(int(classes.member_by_id(uid_b).level) == level_before
		and target_btn != null and target_btn.disabled
		and quote_lbl != null and quote_lbl.text.contains("手札不足"),
		"he04: zero balance disables study buttons and explains insufficient handbooks")

	# 4) Recheck the actual cost and target when passive production changes the balance.
	s.five_class.handbooks = 500
	panel._open_member(uid_a)
	await tree.process_frame
	target_btn = panel.content.find_child("StudyTargetButton", true, false) as Button
	(panel.content.find_child("StudyMaxButton", true, false) as Button).pressed.emit()
	var max_label := panel.content.find_child("StudyQuote", true, false) as Label
	check.call(max_label != null and max_label.text.contains("425") and s.five_class.handbooks == 500
		and int(target_btn.get_meta("study_quote").cost) == 425, "max uses the selected quote without spending handbooks")
	var old_quote := classes.availability("five_study", uid_a + "@2").study as Dictionary
	s.five_class.members[uid_a].xp = 11
	panel._perform_study(uid_a, 2, 2, "stale", old_quote)
	check.call(s.five_class.handbooks == 500 and classes.member_by_id(uid_a).level == 1, "changed cost requires fresh confirmation")
	s.five_class.members[uid_a].xp = 10
	game.render(classes.snapshot())
	panel._open_member(uid_a)
	await tree.process_frame
	target_btn = panel.content.find_child("StudyTargetButton", true, false) as Button
	s.five_class.handbooks += 1
	target_btn.pressed.emit()
	await tree.process_frame
	check.call(int(classes.member_by_id(uid_a).level) == 2 and int(s.five_class.handbooks) == 460
		and s.five_class.members[uid_a].handbooks_spent == 41, "passive income does not invalidate an unchanged quote")

	# 5) Breakthrough shows default safe after_level and injected after_level
	classes.injected_after_level = -1
	panel._open_member(uid_break)
	await tree.process_frame
	var after_default := panel.content.find_child("BreakAfterLevel", true, false) as Label
	check.call(after_default != null and after_default.text.contains("21"),
		"he04: breakthrough shows safe preview after_level from stored XP")
	classes.injected_after_level = 23
	panel._open_member(uid_break)
	await tree.process_frame
	var after_injected := panel.content.find_child("BreakAfterLevel", true, false) as Label
	check.call(after_injected != null and after_injected.text.contains("23"),
		"he04: breakthrough reads authoritative after_level when provided")

	# 6) Max level hides interactive study buttons
	panel._open_member(uid_max)
	await tree.process_frame
	check.call(panel.content.find_child("StudyTargetButton", true, false) == null
		and panel.content.find_child("StudyTargetInput", true, false) == null
		and panel.content.find_child("StudyPanel", true, false) == null
		and panel.content.find_child("NextGrowth", true, false) != null
		and (panel.content.find_child("LevelGoal", true, false) as Label).text.contains("最高等级"),
		"he04: max-level hero hides study controls and displays max reason")

	# 7) Squad has no reserve training actions
	panel._open_member(uid_a)
	panel._section("squad")
	await tree.process_frame
	var has_train_btn := false
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) in ["five_train", "five_untrain"]:
			has_train_btn = true
	check.call(not has_train_btn, "he04: squad section removes reserve train and untrain buttons")

	# 8) Camp build & stock show permanent training production (+5% per level), no training tab
	panel._open_facility("camp")
	await tree.process_frame
	const Format = preload("res://scripts/contracts/copy_format.gd")
	var bonus := GameText.five_class("camp.stats.training") % [Format.level(4), 20]
	var has_20_pct := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains(bonus) and lbl.text.contains("+20%"):
			has_20_pct = true
	check.call(panel.content.find_child("Activity_training", true, false) == null and has_20_pct,
		"he04: camp build removes training tab and displays permanent +5% per level bonus")
	panel._camp_area("stock")
	await tree.process_frame
	var stock_has_20_pct := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains(bonus) and lbl.text.contains("+20%"):
			stock_has_20_pct = true
	check.call(stock_has_20_pct, "he04: camp stock displays training ground permanent production bonus")

	# 9) Narrow window scrollability check (900x560)
	game.management_window.size = Vector2i(900, 560)
	panel._open_member(uid_a)
	await tree.process_frame
	await tree.process_frame
	var vbar := panel.scroll.get_v_scroll_bar()
	var study_panel := panel.content.find_child("StudyPanel", true, false) as Control
	check.call(study_panel != null and (vbar.max_value > vbar.page or panel.sheet.get_global_rect().encloses(study_panel.get_global_rect())),
		"he04: narrow window keeps StudyPanel accessible via vertical scroll")
	game.management_window.size = Vector2i(1120, 700)

	panel.close()
	panel.queue_free()
	await tree.process_frame


class AptitudeReceiverController extends "res://scripts/controllers/game_controller.gd":
	var captured: Array = []

	func perform(action: String, id := "") -> Dictionary:
		if action == "five_aptitude":
			captured.append([action, id])
			var op := id.get_slice("@", 1)
			return {"ok": true, "aptitude": {"ok": true, "code": "ok", "operation": op}}
		return super.perform(action, id)


func check_aptitude_reroll_and_promotion_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	const Reroll = preload("res://scripts/models/roster/aptitude_reroll.gd")
	const PanelScript = preload("res://scripts/views/residence/five_class_panel.gd")
	var classes := ClassModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "cleric"
	var uid_b := Rules.add_individual(s, "cleric")
	var uid_gold := Rules.add_individual(s, "rogue")
	var uid_break := Rules.add_individual(s, "mage")
	classes.member_by_id(uid_a).level = 5
	classes.member_by_id(uid_b).level = 8
	classes.member_by_id(uid_gold).level = 10
	classes.member_by_id(uid_break).level = 20
	var f: Dictionary = s.five_class
	f.aptitude_tickets = 10
	f.promotion_stones = 10
	f.handbooks = 500
	s.gold = 50000
	s.metals = 5
	s.five_class.drops.stones.break_1 = 1
	f.members[uid_a].quality = 0
	f.members[uid_a].aptitude = {"hp": 4, "atk": 6, "def": 2}
	f.members[uid_a].aptitude_revision = 0
	f.members[uid_a].aptitude_pending = {}
	f.members[uid_b].quality = 2
	f.members[uid_b].aptitude = {"hp": 10, "atk": 12, "def": 7}
	f.members[uid_b].aptitude_revision = 3
	f.members[uid_b].aptitude_pending = {}
	f.members[uid_gold].quality = 4
	f.members[uid_gold].aptitude = {"hp": 18, "atk": 15, "def": 20}
	f.members[uid_gold].aptitude_revision = 1
	f.members[uid_gold].aptitude_pending = {}
	f.members[uid_break].breaks = 0
	f.members[uid_break].xp = 200
	classes.sync_profiles()

	var controller := AptitudeReceiverController.new(classes, preload("res://scripts/services/save_store.gd").new("user://he02-aptitude-ui.json"), null)
	controller.view = game
	game.bind_snapshot_source(Callable(classes, "project_domains"))
	var panel := PanelScript.new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	# 1) Cross-check UI quote helper against Reroll.quote across operations, locks & qualities
	var parity_ok := true
	for case_item: Array in [
		[uid_a, "manual", [], 0],
		[uid_a, "manual", ["hp"], 0],
		[uid_a, "manual", ["hp", "def"], 0],
		[uid_a, "promotion", [], 0],
		[uid_gold, "promotion", [], 1],
		[uid_a, "keep", [], 0],
		[uid_a, "manual", [], 99],
		[uid_b, "manual", ["atk", "def"], 3],
	]:
		var rq: Dictionary = Reroll.quote(f, String(case_item[0]), String(case_item[1]), case_item[2], int(case_item[3]))
		var uq: Dictionary = panel._apt_quote(String(case_item[0]), String(case_item[1]), case_item[2], int(case_item[3]))
		if rq != uq:
			parity_ok = false
	check.call(parity_ok, "he02: UI aptitude quote matches Reroll.quote across manual, locks, promotion, gold and stale cases")

	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# 2) Toggle entry visible alongside 9.5 StudyPanel
	panel._open_member(uid_a)
	await tree.process_frame
	var toggle := panel.content.find_child("Section_quality", true, false) as Button
	var study_panel := panel.content.find_child("StudyPanel", true, false) as Control
	check.call(toggle != null and toggle.visible and study_panel != null and study_panel.visible,
		"he02: aptitude manage entry is visible alongside 9.5 StudyPanel on character dossier")
	toggle.pressed.emit()
	await tree.process_frame
	var manage := panel.content.find_child("AptitudeManagePanel", true, false) as Control
	var balance_lbl := panel.content.find_child("AptitudeBalance", true, false) as Label
	var cost_lbl := panel.content.find_child("AptitudeManualCost", true, false) as Label
	check.call(manage != null and manage.visible and balance_lbl != null and balance_lbl.text.contains("10")
		and cost_lbl != null and cost_lbl.text.contains("1"),
		"he02: manage panel shows shared balances and 0-lock ticket cost 1")

	# 3) Lock up to 2 stats (disabling the 3rd), costs 1 -> 2 -> 4, mask hp=1, def=4 -> 5
	var lock_hp := panel.content.find_child("AptitudeLock_hp", true, false) as Button
	var lock_atk := panel.content.find_child("AptitudeLock_atk", true, false) as Button
	var lock_def := panel.content.find_child("AptitudeLock_def", true, false) as Button
	lock_hp.pressed.emit()
	await tree.process_frame
	cost_lbl = panel.content.find_child("AptitudeManualCost", true, false) as Label
	check.call(cost_lbl != null and cost_lbl.text.contains("2") and panel._apt_locks == ["hp"],
		"he02: locking 1 stat updates manual reroll cost to 2 tickets")
	lock_def = panel.content.find_child("AptitudeLock_def", true, false) as Button
	lock_def.pressed.emit()
	await tree.process_frame
	lock_atk = panel.content.find_child("AptitudeLock_atk", true, false) as Button
	cost_lbl = panel.content.find_child("AptitudeManualCost", true, false) as Label
	check.call(cost_lbl != null and cost_lbl.text.contains("4") and lock_atk != null and lock_atk.disabled,
		"he02: locking 2 stats updates cost to 4 tickets and disables the 3rd lock button")

	# 4) Manual confirmation & cancel never calls perform
	var manual_btn := panel.content.find_child("AptitudeManualButton", true, false) as Button
	manual_btn.pressed.emit()
	await tree.process_frame
	var confirm_panel := panel.content.find_child("AptitudeConfirmPanel", true, false) as Control
	var confirm_body := panel.content.find_child("AptitudeConfirmBody", true, false) as Label
	check.call(confirm_panel != null and confirm_body != null and confirm_body.text.contains("4")
		and controller.captured.is_empty(),
		"he02: manual reroll requires confirmation before calling perform")
	var cancel_btn := panel.content.find_child("AptitudeConfirmCancel", true, false) as Button
	cancel_btn.pressed.emit()
	await tree.process_frame
	check.call(panel.content.find_child("AptitudeConfirmPanel", true, false) == null and controller.captured.is_empty(),
		"he02: cancelling manual confirmation never invokes five_aptitude")

	# 5) Unrelated balance increase does NOT block confirmed manual reroll; sends exact uid@manual@rev@mask
	manual_btn = panel.content.find_child("AptitudeManualButton", true, false) as Button
	manual_btn.pressed.emit()
	await tree.process_frame
	f.aptitude_tickets = 15
	var yes_btn := panel.content.find_child("AptitudeConfirmYes", true, false) as Button
	yes_btn.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_aptitude", uid_a + "@manual@0@5"],
		"he02: manual confirm survives unrelated balance increase and sends uid@manual@0@5")

	# 6) Promotion confirmation explains new cap, free reroll, no refund & keep doesn't downgrade; cancel safe
	controller.captured.clear()
	var promo_btn := panel.content.find_child("AptitudePromoteButton", true, false) as Button
	promo_btn.pressed.emit()
	await tree.process_frame
	var promo_body := panel.content.find_child("AptitudeConfirmBody", true, false) as Label
	check.call(promo_body != null and promo_body.text.contains("11") and promo_body.text.contains("免费")
		and promo_body.text.contains("升品石不退") and promo_body.text.contains("保留新品质"),
		"he02: promotion confirmation states new cap, free reroll, no refund and no downgrade")
	(panel.content.find_child("AptitudeConfirmCancel", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty(), "he02: cancelling promotion never invokes five_aptitude")
	(panel.content.find_child("AptitudePromoteButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeConfirmYes", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_aptitude", uid_a + "@promotion@0@0"],
		"he02: promotion confirm sends uid@promotion@0@0")

	# 7) Same-template switch isolates locks & confirmation; stale submit blocked
	controller.captured.clear()
	panel._open_member(uid_a)
	await tree.process_frame
	(panel.content.find_child("Section_quality", true, false) as Button).pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeLock_atk", true, false) as Button).pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeManualButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	panel._open_member(uid_b)
	await tree.process_frame
	check.call(panel.selected == uid_b and panel._apt_locks.is_empty() and panel._apt_confirm.is_empty(),
		"he02: switching same-template UID resets locks and confirmation without cross-leak")
	panel._submit_aptitude(uid_a, "manual", 0, 2, {"ok": true, "tickets": 2, "stones": 0, "quality": 0, "cap": 8, "revision": 0})
	check.call(controller.captured.is_empty() and panel.status.text.contains("刷新"),
		"he02: stale cross-UID submission is blocked before calling perform")

	# 8) Gold quality disables promotion button and shows max quality reason
	panel._open_member(uid_gold)
	await tree.process_frame
	(panel.content.find_child("Section_quality", true, false) as Button).pressed.emit()
	await tree.process_frame
	var gold_promo := panel.content.find_child("AptitudePromoteButton", true, false) as Button
	var gold_cost := panel.content.find_child("AptitudePromoteCost", true, false) as Label
	check.call(gold_promo != null and gold_promo.disabled and gold_cost != null and gold_cost.text.contains("最高品质"),
		"he02: gold hero disables promotion button with max quality explanation")

	# 9) Insufficient balances disable manual & promotion with reasons
	f.aptitude_tickets = 0
	f.promotion_stones = 0
	panel._open_member(uid_b)
	await tree.process_frame
	(panel.content.find_child("Section_quality", true, false) as Button).pressed.emit()
	await tree.process_frame
	var m_off := panel.content.find_child("AptitudeManualButton", true, false) as Button
	var p_off := panel.content.find_child("AptitudePromoteButton", true, false) as Button
	var m_rsn := panel.content.find_child("AptitudeManualReason", true, false) as Label
	var p_rsn := panel.content.find_child("AptitudePromoteReason", true, false) as Label
	check.call(m_off != null and m_off.disabled and p_off != null and p_off.disabled
		and m_rsn != null and m_rsn.text.contains("不足") and p_rsn != null and p_rsn.text.contains("不足"),
		"he02: zero ticket/stone balances disable manual and promotion with clear reasons")
	await tree.process_frame
	check.call(m_rsn.get_parent().get_parent() == m_off.get_parent().get_parent() and p_rsn.get_parent().get_parent() == p_off.get_parent().get_parent()
		and m_rsn.size.x > 100 and p_rsn.size.x > 100 and m_off.size.y < 60 and p_off.size.y < 60,
		"insufficient materials use separate full-width lines without stretching buttons")

	# 10) Pending comparison recovery across close, switch and reopen; never defaults on close
	controller.captured.clear()
	f.aptitude_tickets = 5
	f.promotion_stones = 5
	f.members[uid_a].aptitude_pending = {"kind": "manual", "candidate": {"hp": 4, "atk": 8, "def": 1}, "locks": ["hp"]}
	f.members[uid_a].aptitude_revision = 1
	panel._open_member(uid_a)
	await tree.process_frame
	var retry := panel.content.find_child("AptitudeRetryButton", true, false) as Button
	check.call(retry != null and retry.disabled, "new white cap blocks retry even with a downgrade")
	var sample: Dictionary = f.duplicate(true)
	var member: Dictionary = sample.members[uid_a]
	var before: Dictionary = sample.duplicate(true)
	check.call(Reroll.transact(sample, uid_a, "retry", ["hp"], 1).code == "new_perfect" and sample == before, "protected retry preserves pending and tickets")
	member.aptitude_pending.candidate = {"hp":4, "atk":7, "def":2}
	check.call(Reroll.transact(sample, uid_a, "retry", ["hp"], 1).code == "strict_upgrade", "strict improvement blocks retry")
	member.aptitude.hp = 8
	member.aptitude_pending.candidate = {"hp":8, "atk":7, "def":1}
	sample.aptitude_tickets = 1
	before = sample.duplicate(true)
	check.call(Reroll.transact(sample, uid_a, "retry", ["hp"], 1).code == "tickets" and sample == before, "unaffordable retry is atomic")
	sample.aptitude_tickets = 5
	check.call(Reroll.transact(sample, uid_a, "retry", ["hp"], 1).ok and sample.aptitude_tickets == 3
		and member.aptitude.atk == 6 and member.aptitude_pending.candidate.hp == 8 and member.aptitude_revision == 2,
		"existing locked cap permits paid retry from original values")
	check.call(Reroll.transact(sample, uid_a, "retry", ["hp"], 1).code == "stale", "old retry cannot charge twice")
	var pend_panel := panel.content.find_child("AptitudePendingPanel", true, false) as Control
	var lock_tag := panel.content.find_child("AptitudePendingLock_hp", true, false) as Label
	var delta_atk := panel.content.find_child("AptitudePendingDelta_atk", true, false) as Label
	var delta_def := panel.content.find_child("AptitudePendingDelta_def", true, false) as Label
	var old_hp := panel.content.find_child("AptitudePendingOld_hp", true, false) as Label
	var new_hp := panel.content.find_child("AptitudePendingNew_hp", true, false) as Label
	var old_atk := panel.content.find_child("AptitudePendingOld_atk", true, false) as Label
	var new_atk := panel.content.find_child("AptitudePendingNew_atk", true, false) as Label
	const Ink = preload("res://scripts/views/shared/widgets/ui_theme.gd")
	check.call(Ink.copy_ink(old_hp) == Ink.copy_ink(new_hp)
		and Ink.copy_ink(old_atk) == Ink.copy_ink(old_hp)
		and Ink.copy_ink(new_atk) != Ink.copy_ink(old_atk),
		"current and candidate use the same tier colors, including locked stats")
	check.call(panel.section == "quality" and panel.content.find_child("Section_quality", true, false).disabled, "pending choice is on the quality tab")
	check.call(pend_panel != null and lock_tag != null and delta_atk != null and delta_atk.text.contains("+2")
		and delta_def != null and delta_def.text.contains("-1")
		and panel.content.find_child("AptitudeManagePanel", true, false) == null,
		"he02: pending manual choice displays old/new/lock/delta and hides generation controls")
	panel.close()
	panel._open_member(uid_b)
	await tree.process_frame
	check.call(panel.content.find_child("AptitudePendingPanel", true, false) == null,
		"he02: switching to hero without pending hides pending panel")
	panel._open_member(uid_a)
	await tree.process_frame
	check.call(panel.content.find_child("AptitudePendingPanel", true, false) != null and controller.captured.is_empty(),
		"he02: closing and reopening restores pending choice without defaulting")
	(panel.content.find_child("AptitudeKeepButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	(panel.content.find_child("AptitudeAcceptButton", true, false) as Button).pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 2
		and controller.captured[0] == ["five_aptitude", uid_a + "@keep@1@0"]
		and controller.captured[1] == ["five_aptitude", uid_a + "@accept@1@0"],
		"he02: keep and accept emit exact uid@keep/accept@revision@0 commands")

	# 11) Narrow window scrollability (900x560) & 9.5 breakthrough still reachable
	game.management_window.size = Vector2i(900, 560)
	panel._open_member(uid_a)
	await tree.process_frame
	await tree.process_frame
	var vbar := panel.scroll.get_v_scroll_bar()
	var pending_ctrl := panel.content.find_child("AptitudePendingPanel", true, false) as Control
	check.call(pending_ctrl != null and (vbar.max_value > vbar.page or panel.sheet.get_global_rect().encloses(pending_ctrl.get_global_rect())),
		"he02: narrow 900x560 window keeps AptitudePendingPanel reachable via vertical scroll")
	game.management_window.size = Vector2i(1120, 700)
	panel._open_member(uid_break)
	await tree.process_frame
	var break_reachable := false
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_break" and not btn.disabled:
			break_reachable = true
	check.call(break_reachable and panel.content.find_child("Section_quality", true, false) != null,
		"he02: 9.5 breakthrough button remains reachable alongside aptitude entry")

	panel.close()
	panel.queue_free()
	await tree.process_frame

	# Use the real controller to cover dispatch changes after opening a confirmation.
	var live := ClassModel.new()
	LobbyFixture.prepare_legacy_roster(live)
	var wallet: Dictionary = live.state.five_class
	wallet.aptitude_tickets = 4
	wallet.promotion_stones = 1
	var hero: Dictionary = wallet.members.rogue
	var original: Dictionary = hero.aptitude.duplicate()
	var real := preload("res://scripts/controllers/game_controller.gd").new(live, preload("res://scripts/services/save_store.gd").new("user://qa-aptitude-live.json"), null)
	real.view = game
	game.bind_snapshot_source(Callable(live, "project_domains"))
	var detail := PanelScript.new()
	game.management_window.add_child(detail)
	detail.setup(real, game)
	game.render(live.snapshot())
	game._navigate("roster")
	await tree.process_frame
	detail._open_member("rogue")
	await tree.process_frame
	var button := func(key: String) -> Button:
		return detail.content.find_child("Aptitude" + key, true, false) as Button
	detail._section("quality")
	for key in ["Lock_hp", "Lock_def", "ManualButton"]:
		button.call(key).pressed.emit()
		await tree.process_frame
	live.set_expedition_party_locked(0, true)
	await tree.process_frame
	check.call(button.call("ManualButton") == null and button.call("PromoteButton").disabled
		and button.call("ConfirmYes").disabled and button.call("Lock_hp").disabled, "dispatch disables open aptitude confirmation and controls")
	check.call(wallet.aptitude_tickets == 4 and hero.aptitude_pending.is_empty(), "locking party charges nothing")
	live.set_expedition_party_locked(0, false)
	await tree.process_frame
	check.call(not button.call("ConfirmYes").disabled, "unchanged confirmation available after return")
	button.call("ConfirmSkip").pressed.emit()
	await tree.process_frame
	check.call(not game.get_preferences().confirm_aptitude_reroll, "successful manual roll saves skip preference")
	check.call(wallet.aptitude_tickets == 0 and hero.aptitude_revision == 1 and hero.aptitude == original
		and hero.aptitude_pending.locks == ["hp","def"], "real action charges two-lock price once")
	live.set_expedition_party_locked(0, true)
	await tree.process_frame
	check.call(button.call("KeepButton").disabled and button.call("AcceptButton").disabled, "pending choices blocked on expedition")
	live.set_expedition_party_locked(0, false)
	await tree.process_frame
	detail.close()
	detail._open_member("rogue")
	await tree.process_frame
	check.call(detail.section == "quality" and not button.call("AcceptButton").disabled, "reopened pending choice needs no toggle")
	detail._back()
	check.call(detail.content.find_child("StudyPanel", true, false) != null and not hero.aptitude_pending.is_empty(),
		"return from a pending choice preserves the roll without blocking the level page")
	detail._section("quality")
	await tree.process_frame
	wallet.aptitude_tickets = 4
	hero.aptitude_pending.candidate = original.duplicate()
	detail._render()
	await tree.process_frame
	check.call(not button.call("RetryButton").disabled, "identical candidate can be retried")
	button.call("RetryButton").pressed.emit()
	await tree.process_frame
	check.call(wallet.aptitude_tickets == 0 and hero.aptitude_revision == 2 and hero.aptitude == original
		and hero.aptitude_pending.locks == ["hp","def"] and button.call("RetryButton").disabled,
		"retry through real controller keeps locks, charges once and respects skip preference")
	var next: Dictionary = hero.aptitude_pending.candidate.duplicate()
	button.call("AcceptButton").pressed.emit()
	await tree.process_frame
	check.call(hero.aptitude_pending.is_empty() and hero.aptitude == next and wallet.aptitude_tickets == 0, "returned party accepts pending without new cost")
	check.call(detail.section == "quality" and button.call("PromoteButton") != null, "promotion visible immediately after choice")
	check.call(detail._apt_locks == ["hp","def"], "keep locks after selection")
	detail._open_member("cleric")
	await tree.process_frame
	check.call(detail._apt_locks.is_empty(), "no lock leakage between heroes")
	detail._open_member("rogue")
	await tree.process_frame
	check.call(detail._apt_locks == ["hp","def"], "locks restored on return")
	detail._section("quality")
	wallet.aptitude_tickets = 8
	detail._render()
	button.call("ManualButton").pressed.emit()
	await tree.process_frame
	check.call(wallet.aptitude_tickets == 4 and hero.aptitude_pending.locks == ["hp","def"] and button.call("ConfirmYes") == null, "skip only the cost prompt, never the pending choice")
	button.call("KeepButton").pressed.emit()
	await tree.process_frame
	button.call("PromoteButton").pressed.emit()
	await tree.process_frame
	check.call(button.call("ConfirmYes") != null and button.call("ConfirmSkip") == null and hero.quality == 0, "promotion always confirms")
	for key in ["ConfirmYes", "KeepButton"]:
		button.call(key).pressed.emit()
		await tree.process_frame
	check.call(hero.quality == 1 and hero.aptitude == next and wallet.promotion_stones == 0
		and hero.promotion_spent == 1 and hero.aptitude_pending.is_empty(), "keep after promotion does not refund or downgrade")
	game.pages.settings.confirm_aptitude_reroll.button_pressed = true
	button.call("ManualButton").pressed.emit()
	await tree.process_frame
	check.call(button.call("ConfirmYes") != null and wallet.aptitude_tickets == 4, "settings restore confirmation before payment")
	real.session_reset.emit()
	detail._open_member("rogue")
	await tree.process_frame
	check.call(detail._apt_locks.is_empty() and detail._session_locks.is_empty(), "new session clears all lock selections")
	detail.close()
	detail.queue_free()
	await tree.process_frame


class GearLedgerFixtureModel extends "res://scripts/models/roster/five_class_model.gd":
	var forced_offers := {}

	func availability(action: String, id := "") -> Dictionary:
		var key := action + "|" + id
		if forced_offers.has(key):
			return (forced_offers[key] as Dictionary).duplicate(true)
		return super.availability(action, id)


class GearLedgerReceiverController extends "res://scripts/controllers/game_controller.gd":
	var captured: Array = []

	func perform(action: String, id := "") -> Dictionary:
		if action in ["five_progression", "five_enhance", "five_salvage", "five_remove", "five_lock"]:
			captured.append([action, id])
			return {"ok": true}
		return super.perform(action, id)


func _press_gear(panel: Variant, key: String) -> void:
	var button := panel.content.find_child("Gear" + key, true, false) as Button
	if button != null and not button.disabled and button.is_visible_in_tree(): button.pressed.emit()


func _bag_control(panel: Variant, uid: String, key := "SalvageButton_") -> Control:
	_press_gear(panel, "Item" + uid)
	return panel.content.find_child(key + uid, true, false)


func check_equipment_ledger_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	const PanelScript = preload("res://scripts/views/residence/five_class_panel.gd")
	var classes := GearLedgerFixtureModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "rogue"
	var uid_b := Rules.add_individual(s, "rogue")
	var f: Dictionary = s.five_class
	s.gold = 50000
	s.materials.iron = 500
	f.buildings.forge = 5
	classes.member_by_id(uid_a).level = 30
	classes.member_by_id(uid_b).level = 30

	# Create two weapons with DIFFERENT item-level enhance/quality and set stale slot enhance=6
	var w_worn := Rules.new_item(f, "weapon", 0, 0, "rogue")
	f.inventory[w_worn].enhance = 1
	var w_spare := Rules.new_item(f, "weapon", 1, 1, "rogue")
	f.inventory[w_spare].enhance = 4
	var w_gift := Rules.new_item(f, "weapon", 0, 0, "rogue")
	f.inventory[w_gift].gift = true
	var w_locked_gift := Rules.new_item(f, "weapon", 0, 0, "rogue")
	f.inventory[w_locked_gift].gift = true
	f.inventory[w_locked_gift].locked = true
	var w_worn_b := Rules.new_item(f, "weapon", 1, 2, "rogue")
	f.inventory[w_worn_b].enhance = 5

	f.members[uid_a].items.weapon = w_worn
	f.members[uid_a].enhance = {"weapon":6,"armor":0,"trinket":0} # Must NOT be used by UI!
	f.members[uid_b].items.weapon = w_worn_b
	f.members[uid_b].enhance = {"weapon":0,"armor":0,"trinket":0} # Must NOT be used by UI!
	classes.sync_profiles()

	# 1) Snapshot contract: gear_refunds[uid] from v14 standard prices, no legacy salvage key, independent copy
	var snap := classes.class_snapshot()
	check.call(not snap.has("salvage") and snap.has("gear_refunds"),
		"he03-gear: class_snapshot replaces legacy salvage with gear_refunds")
	var r_worn: Dictionary = snap.gear_refunds[w_worn]
	var r_gift: Dictionary = snap.gear_refunds[w_gift]
	var r_spare: Dictionary = snap.gear_refunds[w_spare]
	r_worn.gold = -1
	check.call(classes.class_snapshot().gear_refunds[w_worn] == {"gold":34,"material":11,"purple":0,"gold_mat":0}
		and r_gift == {"gold":27,"material":6,"purple":0,"gold_mat":0}
		and r_spare == {"gold":189,"material":27,"purple":0,"gold_mat":0},
		"he03-gear: independent v14 quotes for white +1, white gift and green +4")
	const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
	var gift_text := Sheet.refund_text("iron", r_gift)
	var spare_text := Sheet.refund_text("iron", r_spare)

	# 2) Copy contract: gear.refund_overflow, gear.gift, gear.locked
	var overflow_text := GameText.five_class("gear.refund_overflow")
	var locked_text := GameText.five_class("gear.locked")
	check.call(overflow_text.contains("余额") and overflow_text.contains("保留")
		and not GameText.five_class("gear.gift").contains("不可分解")
		and not locked_text.contains("赠装"),
		"he03-gear: copy defines gear.refund_overflow and keeps gift/lock messaging distinct")

	# Mount panel with receiver controller
	var controller := GearLedgerReceiverController.new(classes, preload("res://scripts/services/save_store.gd").new("user://he03-gear-ui.json"), null)
	controller.view = game
	game.bind_snapshot_source(Callable(classes, "project_domains"))
	var panel := PanelScript.new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	# Allow salvage/enhance quotes in fixture tree before He02 merges
	classes.forced_offers["five_enhance|%s@weapon@%s" % [uid_a, w_worn]] = {"ok": true, "cost": 100, "wood": 0, "materials": {"iron": 6}}
	classes.forced_offers["five_enhance|%s@weapon@%s" % [uid_b, w_worn_b]] = {"ok": true, "cost": 500, "wood": 0, "materials": {"iron": 30}}
	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_a, w_spare]] = {"ok": true, "cost": 0, "wood": 0, "materials": {}}
	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_a, w_gift]] = {"ok": true, "cost": 0, "wood": 0, "materials": {}}
	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_a, w_locked_gift]] = {"ok": false, "reason": GameText.five_class("gear.locked"), "code": "five.locked", "cost": 0, "wood": 0, "materials": {}}
	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_b, w_spare]] = {"ok": false, "reason": overflow_text, "code": "five.overflow", "cost": 0, "wood": 0, "materials": {}}

	# Open the actual facility, keeping both the member and equipment instance.
	var state_before := classes.export_state()
	panel._open_member(uid_a)
	panel._section("gear")
	await tree.process_frame
	var worn_lbl := panel.content.find_child("EquippedItemSummary", true, false) as Label
	check.call(worn_lbl != null and worn_lbl.text.contains("白 +1") and not worn_lbl.text.contains("+6"),
		"he03-gear: worn item renders its own enhance level (+1) instead of slot enhance (+6)")
	check.call(panel.content.find_child("GearAction_five_remove", true, false).get_meta("growth_target") == uid_a + "@weapon"
		and panel.content.find_child("GearAction_enhance", true, false) == null,
		"he03-gear: remove keeps id@slot and enhancement is only offered as a link")
	_press_gear(panel, "GoImprove")
	await tree.process_frame
	check.call(classes.export_state() == state_before and game.active_page == "forge" and panel._gear_ui[uid_a].item == w_worn,
		"he03-gear: inspecting exact weapon in forge does not mutate state")
	check.call(panel.content.find_child("GearUpgradeButton", true, false) == null and panel.content.find_child("GearAction_five_remove", true, false) == null,
		"he04-gear: no legacy upgrades or removal at forge")
	_press_gear(panel, "Action_enhance")
	check.call(panel._back() and game.active_page == "forge" and controller.captured.is_empty(), "first back cancels cost review")
	_press_gear(panel, "Action_enhance")
	_press_gear(panel, "Confirm")
	await tree.process_frame
	var operation: Dictionary = JSON.parse_string(controller.captured[0][1]) if controller.captured.size() == 1 else {}
	check.call(operation.get("action") == "enhance" and operation.get("target_uid") == w_worn,
		"he03-gear: confirming enhancement submits exactly the worn item to controller")
	check.call(panel._back() and game.active_page == "roster" and panel.selected == uid_a and panel._gear_ui[uid_a].item == w_worn,
		"he03-gear: return to original member and weapon after upgrading")
	_press_gear(panel, "GoBag")
	check.call(panel._gear_ui[uid_a].item == w_worn and panel.content.find_child("LockButton_" + w_worn, true, false) != null,
		"bag opens the exact worn weapon without allowing salvage")
	_press_gear(panel, "Inventory")
	await tree.process_frame
	check.call(game.active_page == "bag" and panel.content.find_child("GearAction_enhance", true, false) == null,
		"bag owns storage without inline upgrade controls")
	var spare_lbl := _bag_control(panel, w_spare, "InventoryItemLabel_") as Label
	var gift_lbl := _bag_control(panel, w_gift, "InventoryItemLabel_") as Label
	var locked_gift_lbl := _bag_control(panel, w_locked_gift, "InventoryItemLabel_") as Label
	check.call(spare_lbl != null and spare_lbl.text.contains("绿 +4")
		and gift_lbl != null and gift_lbl.text.contains("白 +0") and gift_lbl.text.contains("赠装") and not gift_lbl.text.contains("已锁定")
		and locked_gift_lbl != null and locked_gift_lbl.text.contains("赠装") and locked_gift_lbl.text.contains("已锁定"),
		"he03-gear: inventory shows per-item quality/enhance and distinguishes gift origin from lock status")
	var spare_salvage := _bag_control(panel, w_spare) as Button
	var locked_salvage := _bag_control(panel, w_locked_gift) as Button
	var gift_salvage := _bag_control(panel, w_gift) as Button
	check.call(spare_salvage != null and not spare_salvage.disabled
		and spare_salvage.text.contains(spare_text) and spare_salvage.text.contains("金币") and spare_salvage.text.contains("铁"),
		"he03-gear: enhanced item salvage button shows exact gold/material refund")
	check.call(gift_salvage != null and not gift_salvage.disabled and gift_salvage.text.contains(gift_text),
		"he03-gear: standard-refund gift item salvage button is clickable and labelled the standard refund")
	check.call(locked_salvage != null and locked_salvage.disabled and locked_salvage.text.contains("已锁定"),
		"he03-gear: locked item salvage button is disabled and shows lock reason")

	# 6) Two-step confirmation: standard-refund gift
	controller.captured.clear()
	gift_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel.status.visible and panel.status.text.contains(gift_text) and panel.status.text.contains("不可撤销"),
		"he03-gear: first click on standard-refund gift arms confirmation showing the standard refund without performing")
	gift_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_salvage", "%s@weapon@%s" % [uid_a, w_gift]],
		"he03-gear: second click on confirmed standard-refund gift emits five_salvage id@slot@uid")

	# 7) Confirmation binds hero, item and refund quote (cross-item & hero switch & stale quote)
	controller.captured.clear()
	spare_salvage = _bag_control(panel, w_spare) as Button
	spare_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel.status.text.contains(spare_text) and panel.status.text.contains("金币") and panel.status.text.contains("铁"),
		"he03-gear: first click on enhanced item arms confirmation with exact refund amount")
	# Switching to different item re-arms instead of salvaging w_spare
	gift_salvage = _bag_control(panel, w_gift) as Button
	gift_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel._confirm_salvage_uid == w_gift,
		"he03-gear: clicking another item re-arms confirmation instead of salvaging previous item")
	# Switching hero clears confirmation and displays uid_b's own worn weapon (+5, not slot 0)
	panel._select(uid_b)
	await tree.process_frame
	var spare_b_salvage := _bag_control(panel, w_spare) as Button
	check.call(panel.confirm_action.is_empty() and panel.selected == uid_b, "he03-gear: switching hero clears salvage confirmation")
	check.call(spare_b_salvage != null and spare_b_salvage.disabled and spare_b_salvage.text.contains("余额"),
		"he03-gear: refund overflow quote disables salvage button and shows overflow reason")

	# Stale refund quote invalidates confirmation on second click
	panel._select(uid_a)
	await tree.process_frame
	spare_salvage = _bag_control(panel, w_spare) as Button
	spare_salvage.pressed.emit()
	await tree.process_frame
	f.inventory[w_spare].enhance = 5
	spare_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel.status.text.contains("已变化") and panel.status.text.contains("342") and panel._confirm_salvage_refund.material == 44,
		"he03-gear: changed refund quote blocks salvage and refreshes confirmation with live amount")
	spare_salvage = _bag_control(panel, w_spare) as Button
	spare_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_salvage", "%s@weapon@%s" % [uid_a, w_spare]],
		"he03-gear: confirming refreshed quote submits five_salvage id@slot@uid")

	# 8) Lock toggle + close & reopen preserves state
	controller.captured.clear()
	var lock_btn := _bag_control(panel, w_gift, "LockButton_") as Button
	lock_btn.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_lock", "%s@weapon@%s" % [uid_a, w_gift]],
		"he03-gear: lock button submits five_lock id@slot@uid")
	panel.close()
	panel._open_facility("warehouse")
	await tree.process_frame
	check.call(panel.confirm_action.is_empty() and _bag_control(panel, w_gift) != null,
		"he03-gear: closing and reopening clears pending confirm and renders inventory intact")

	# 9) Narrow window (900x560) keeps long-number salvage controls accessible via scroll
	game.management_window.size = Vector2i(900, 560)
	panel._open_facility("warehouse")
	await tree.process_frame
	await tree.process_frame
	var vbar := panel.scroll.get_v_scroll_bar()
	var inv_card := panel.content.find_child("EquipmentInventory", true, false) as Control
	check.call(inv_card != null and (vbar.max_value > vbar.page or panel.sheet.get_global_rect().encloses(inv_card.get_global_rect())),
		"he03-gear: narrow 900x560 window keeps EquipmentInventory reachable via vertical scroll")
	game.management_window.size = Vector2i(1120, 700)

	panel.close()
	panel.queue_free()
	await tree.process_frame


class GearV14FixtureModel extends "res://scripts/models/roster/five_class_model.gd":
	var forced_offers := {}
	var refund_overrides := {}
	var ready_milestones: Array[int] = []

	func availability(action: String, id := "") -> Dictionary:
		var key := action + "|" + id
		if forced_offers.has(key):
			return (forced_offers[key] as Dictionary).duplicate(true)
		return super.availability(action, id)

	func milestone_ready(n: int) -> bool:
		if not ready_milestones.is_empty():
			return n in ready_milestones
		return super.milestone_ready(n)

	func equipment_stats(item_slot: String, q: int, rank: int) -> Dictionary:
		const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
		return EquipmentRules.stats(item_slot, q, rank)

	func equipment_gift_q(stage: int) -> int:
		const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
		return EquipmentRules.gift_q(stage)

	func _v14_profile(m: Dictionary, f_state: Dictionary) -> Dictionary:
		const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
		var clamped := f_state.duplicate(true)
		for uid: String in clamped.inventory:
			clamped.inventory[uid].q = mini(int(clamped.inventory[uid].get("q", 0)), 2)
			clamped.inventory[uid].enhance = mini(int(clamped.inventory[uid].get("enhance", 0)), 6)
		var p := Rules.profile(m, clamped)
		var d: Dictionary = f_state.members.get(String(m.id), {})
		if not d.is_empty():
			p.items = d.items.duplicate(true)
		return p

	func sync_profiles() -> void:
		for m: Dictionary in state.roster:
			if not m.has("talent"): talent_of(m.id)
			m.five = _v14_profile(m, state.five_class)
			if m.id in state.party or m.id in state.party_b:
				state.five_class.training.erase(m.id)

	func class_recruit_profile(id: String, next_level := false) -> Dictionary:
		var member := member_by_id(id)
		if member.is_empty(): return class_candidate_profile(id)
		if next_level:
			const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
			if int(member.level) >= Rules.book.xp.size() + 1: return {}
			member = member.duplicate()
			member.level = int(member.level) + 1
		return _v14_profile(member, state.five_class)

	func class_snapshot() -> Dictionary:
		const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
		var snap := super.class_snapshot()
		var f: Dictionary = snap.five_class
		f.version = 14
		if not f.has("equipment"):
			f.equipment = {"wallet": {"purple": 0, "gold_mat": 0, "stone": 0}, "legacy_paid": {}}
		var refunds := {}
		for uid: String in f.inventory:
			var item: Dictionary = f.inventory[uid]
			if refund_overrides.has(uid):
				refunds[uid] = (refund_overrides[uid] as Dictionary).duplicate(true)
			else:
				refunds[uid] = EquipmentRules.refund(String(item.slot), int(item.q), int(item.get("enhance", 0)))
		snap.gear_refunds = refunds
		return snap


func check_equipment_v14_ui(tree: SceneTree, game: Control, check: Callable) -> void:
	const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
	const PanelScript = preload("res://scripts/views/residence/five_class_panel.gd")
	var classes := GearV14FixtureModel.new()
	LobbyFixture.prepare_legacy_roster(classes)
	var s: Dictionary = classes.state
	var uid_a := "rogue"
	var uid_b := Rules.add_individual(s, "rogue")
	var f: Dictionary = s.five_class
	f.version = 14
	f.equipment = {"wallet": {"purple": 25, "gold_mat": 2, "stone": 0}, "legacy_paid": {}}
	s.gold = 999999
	s.materials.iron = 9999
	s.materials.hide = 9999
	s.materials.dust = 9999
	classes.ready_milestones = [5, 15, 25, 35, 45]

	# Seed all 5 qualities (0..4) without paid_gold/paid_material
	var items := {}
	for q in range(5):
		var uid := Rules.new_item(f, "weapon", 0, q, "rogue")
		f.inventory[uid].erase("paid_gold")
		f.inventory[uid].erase("paid_material")
		f.inventory[uid].enhance = EquipmentRules.MAX_RANK if q == 2 else q
		items[q] = uid
	# Legacy free gift item now gets nonzero refund from EquipmentRules.refund
	f.inventory[items[0]].gift = true
	var a_max := Rules.new_item(f, "armor", 0, 3, "rogue")
	f.inventory[a_max].erase("paid_gold")
	f.inventory[a_max].erase("paid_material")
	f.inventory[a_max].enhance = EquipmentRules.MAX_RANK
	var t_max := Rules.new_item(f, "trinket", 1, 4, "rogue")
	f.inventory[t_max].erase("paid_gold")
	f.inventory[t_max].erase("paid_material")
	f.inventory[t_max].enhance = EquipmentRules.MAX_RANK

	f.members[uid_a].items.weapon = items[2] # Blue +10
	f.members[uid_a].items.armor = a_max    # Purple +10
	f.members[uid_a].items.trinket = t_max  # Gold +10
	f.members[uid_b].items.weapon = items[4] # Gold +4
	classes.sync_profiles()

	# 1) Copy & 4-key refund contract
	var retired_msg := GameText.five_class("gear.retired_upgrade")
	var overflow_msg := GameText.five_class("gear.refund_overflow")
	check.call(not retired_msg.is_empty() and retired_msg.contains("升品"),
		"he04-v14: copy defines gear.retired_upgrade")
	check.call(overflow_msg.contains("金币") and overflow_msg.contains("原料") and overflow_msg.contains("稀有材料"),
		"he04-v14: gear.refund_overflow covers gold, raw material and rare materials")
	var blue_w_refund := EquipmentRules.refund("weapon", 2, 10)
	check.call(int(blue_w_refund.gold) == 5490 and int(blue_w_refund.material) == 557
		and int(blue_w_refund.purple) == 0 and int(blue_w_refund.gold_mat) == 0,
		"he04-v14: blue weapon +10 refund matches E.refund (5490 gold, 557 iron)")
	var blue_text := Sheet.refund_text("iron", blue_w_refund)
	check.call(blue_text.contains("5,490") and blue_text.contains("557") and not blue_text.contains("紫材") and not blue_text.contains("金材"),
		"he04-v14: refund_text hides zero rare material entries")
	var purple_text := Sheet.refund_text("hide", EquipmentRules.refund("armor", 3, 10))
	var gold_text := Sheet.refund_text("dust", EquipmentRules.refund("trinket", 4, 10))
	check.call(purple_text.contains("紫材") and purple_text.contains("9") and not purple_text.contains("金材")
		and gold_text.contains("金材") and gold_text.contains("1") and not gold_text.contains("紫材"),
		"he04-v14: refund_text displays purple (9) and gold_mat (1) when nonzero")

	# 2) All 5 quality colors, names and E.stats bonus texts
	var names := ["白", "绿", "蓝", "紫", "金"]
	var inks := {}
	for q in range(5):
		check.call(Sheet.gear_quality_name(q) == names[q], "he04-v14: quality label %d is %s" % [q, names[q]])
		inks[Sheet.gear_quality_ink(q)] = true
	check.call(inks.size() == 5, "he04-v14: all 5 equipment qualities use distinct ink colors")
	check.call(Sheet.gear_bonus_text("weapon", f.inventory[items[2]], {}, "", classes).contains("16.0%")
		and Sheet.gear_bonus_text("armor", f.inventory[a_max], {}, "", classes).contains("18.0%")
		and Sheet.gear_bonus_text("armor", f.inventory[a_max], {}, "", classes).contains("13")
		and Sheet.gear_bonus_text("trinket", f.inventory[t_max], {}, "", classes).contains("16.0%"),
		"he04-v14: gear_bonus_text matches E.stats for weapon, armor and trinket at +10")

	# 3) Mount panel and check rendered v14 gear UI
	var controller := GearLedgerReceiverController.new(classes, preload("res://scripts/services/save_store.gd").new("user://he04-v14-gear.json"), null)
	controller.view = game
	game.bind_snapshot_source(Callable(classes, "project_domains"))
	var panel := PanelScript.new()
	game.management_window.size = Vector2i(1120, 700)
	game.management_window.add_child(panel)
	panel.setup(controller, game)
	game.render(classes.snapshot())
	game._navigate("roster")
	await tree.process_frame

	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_a, items[0]]] = {"ok": true, "cost": 0, "wood": 0, "materials": {}}
	classes.forced_offers["five_salvage|%s@weapon@%s" % [uid_a, items[3]]] = {"ok": true, "cost": 0, "wood": 0, "materials": {}}
	classes.refund_overrides[items[3]] = {"gold": 999999999, "material": 999999, "purple": 9, "gold_mat": 0}
	var state_before := classes.export_state()
	panel._open_member(uid_a)
	panel._section("gear")
	_press_gear(panel, "GoImprove")
	await tree.process_frame
	check.call(classes.export_state() == state_before, "he04-v14: rendering v14 gear panel never mutates state")
	var worn_w := panel.content.find_child("EquippedItemSummary", true, false) as Label
	var bonus := panel.content.find_child("EquipmentBonus", true, false) as Label
	check.call(worn_w != null and worn_w.text.contains("蓝 +10") and bonus.text.contains("16.0%")
		and panel.content.find_child("GearUpgradeButton", true, false) == null,
		"he04-v14: worn blue +10 weapon displays exact bonus and no upgrade button")
	_press_gear(panel, "Modify")
	_press_gear(panel, "Swap")
	var style_btns := 0
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_style": style_btns += 1
	var draft := panel.content.find_child("EquipmentSwap", true, false) as Control
	check.call(style_btns >= 1 and draft != null and draft.is_visible_in_tree() and panel.content.find_child("EquipmentCraft", true, false) == null,
		"he04-v14: blue weapon offers a style preview in forge")
	_press_gear(panel, "CancelSwap")
	_press_gear(panel, "Basic")
	# Gift milestone preview matches E.gift_q: 5/15 白, 25/35 蓝, 45 紫
	var gift_picker := panel.content.find_child("EquipmentGiftMilestone", true, false) as OptionButton
	check.call(gift_picker != null and gift_picker.item_count == 5
		and gift_picker.get_item_text(0).contains("白")
		and gift_picker.get_item_text(1).contains("白")
		and gift_picker.get_item_text(2).contains("蓝")
		and gift_picker.get_item_text(3).contains("蓝")
		and gift_picker.get_item_text(4).contains("紫"),
		"he04-v14: gift milestone previews match E.gift_q (0/0/2/2/3)")

	# Previewing a pattern should target both acquisition paths without spending.
	var option := panel.content.find_child("RecipeStyle1", true, false) as Button
	if option:
		option.pressed.emit()
	var preview := panel.content.find_child("RecipeEffect", true, false) as Control
	var make := panel.content.find_child("MakeSelected", true, false) as Button
	var gift := panel.content.find_child("ClaimSelected", true, false) as Button
	check.call(make != null and gift != null and preview != null and not preview.accessibility_description.is_empty()
		and make.get_meta("growth_target") == uid_a + "@weapon@1"
		and gift.get_meta("growth_target") == uid_a + "@weapon@1@5", "basic forge: one choice updates preview, craft and gift together")
	check.call(classes.export_state() == state_before and controller.captured.is_empty(),
		"basic forge: inspection and cancellation are free")
	panel._back()
	_press_gear(panel, "GoBag")
	_press_gear(panel, "Inventory")
	check.call(panel.content.find_child("EquipmentInventory", true, false).is_visible_in_tree() and game.active_page == "bag",
		"spares are managed in bag")
	var gift_salvage := _bag_control(panel, items[0]) as Button
	var purple_salvage := _bag_control(panel, items[3]) as Button
	check.call(gift_salvage != null and not gift_salvage.text.contains("无返还") and gift_salvage.text.contains("金币"),
		"he04-v14: legacy free gift item now displays nonzero v14 salvage refund")
	check.call(purple_salvage != null and purple_salvage.text.contains("999,999,999")
		and purple_salvage.text.contains("紫材 9") and not purple_salvage.text.contains("金材"),
		"he04-v14: purple salvage button displays formatted long gold and rare material")

	# Two-step confirm binds 4-key quote; changing purple triggers stale refresh
	controller.captured.clear()
	purple_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel.status.text.contains("紫材 9"),
		"he04-v14: first salvage click arms confirmation with rare material quote")
	classes.refund_overrides[items[3]] = {"gold": 999999999, "material": 999999, "purple": 10, "gold_mat": 0}
	purple_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.is_empty() and panel.status.text.contains("已变化") and panel.status.text.contains("紫材 10"),
		"he04-v14: changed rare material refund blocks salvage and refreshes confirmation")
	purple_salvage.pressed.emit()
	await tree.process_frame
	check.call(controller.captured.size() == 1 and controller.captured[0] == ["five_salvage", "%s@weapon@%s" % [uid_a, items[3]]],
		"he04-v14: confirming refreshed 4-key quote submits five_salvage")

	# Switch to uid_b (Gold +4 weapon): legacy five_style must NOT appear on gold quality
	panel._back()
	panel._select(uid_b)
	_press_gear(panel, "GoImprove")
	await tree.process_frame
	var worn_gold := panel.content.find_child("EquippedItemSummary", true, false) as Label
	var gold_style_btns := 0
	for btn: Button in panel.content.find_children("*", "Button", true, false):
		if String(btn.get_meta("growth_action", "")) == "five_style":
			gold_style_btns += 1
	check.call(worn_gold != null and worn_gold.text.contains("金 +4") and gold_style_btns == 0,
		"he04-v14: gold weapon displays 金 +4 and hides legacy five_style switch")

	# Forge camp copy has no outdated +6 / upgrade / discount hint
	panel._open_facility("camp")
	await tree.process_frame
	var has_old_forge_hint := false
	for lbl: Label in panel.content.find_children("*", "Label", true, false):
		if lbl.text.contains("省") and lbl.text.contains("金币"):
			has_old_forge_hint = true
		if lbl.text.contains("强化至 +6"):
			has_old_forge_hint = true
	check.call(not has_old_forge_hint, "he04-v14: camp forge card removes outdated +6 cap and forge discount text")

	panel.close()
	panel.queue_free()
	await tree.process_frame
