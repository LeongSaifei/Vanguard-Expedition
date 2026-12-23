extends RefCounted
const CalendarForTest = preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
const Dock = preload("res://scenes/camp/camp_dock.tscn")

func run(tree: SceneTree, check: Callable) -> void:
	var dock := Dock.instantiate()
	tree.root.add_child(dock)
	dock.size = Vector2(1280, 160)
	dock.arrange()
	var mounted := preload("res://scripts/models/game_model.gd").new()
	var headless := preload("res://scripts/models/game_model.gd").new()
	headless.restore_state(mounted.export_state())
	var settings := {"camp_environment": {"developer": true, "season": 3, "weather": 11}}
	for model in [mounted, headless]:
		model.calendar.apply_gameplay_settings(settings)
	dock.restore_environment(settings)
	dock.set_game_clock(mounted.state.game_seconds, mounted.snapshot().camp_calendar)
	check.call(dock.conditions == headless.camp_calendar_context and dock.climate_blessing == headless.climate_blessing,
		"mounted camp renders the same winter forecast and blessing as headless gameplay")
	mounted.tick(1300.0)
	headless.tick(1300.0)
	check.call(mounted.state.gold == headless.state.gold and mounted.state.wood == headless.state.wood
		and mounted.state.metal_clock == headless.state.metal_clock, "mounting camp preserves cross-day income")
	var early_progress := headless.export_state()
	early_progress.game_seconds = 0.0
	headless.calendar.origin = -10
	check.call(int(headless.calendar.gameplay_at(0.0).day) == 1 and headless.calendar.origin == -10,
		"early calendar queries use the unshifted date without rewriting preferences")
	headless.replace_session(early_progress)
	check.call(headless.calendar.origin == 0 and int(headless.snapshot().camp_calendar.day) == 1,
		"loading an early session normalizes the calendar before presenting it")
	dock.restore_environment({})
	dock.set_game_clock(float(preload("res://scripts/models/game_data.gd").STARTING_DAY_SECONDS))

	var day: Vector3 = dock.daylight_at(0.0)
	var dusk: Vector3 = dock.daylight_at(300.0)
	var night: Vector3 = dock.daylight_at(600.0)
	var dawn: Vector3 = dock.daylight_at(900.0)
	check.call(day.is_equal_approx(Vector3.ZERO) and night.is_equal_approx(Vector3(1, 0, 0)) and dock.daylight_at(1200.0).is_equal_approx(day), "camp reaches midnight at ten minutes and returns to daytime at twenty")
	check.call(is_equal_approx(dusk.x, dawn.x) and dusk.y > 0.9 and dawn.y > 0.9 and dusk.z > 0.99 and dawn.z < -0.99, "twilight changes the direction of light between dusk and dawn")
	var now: float = dock.game_seconds
	check.call(not dock.get_node("DaylightTimer").is_stopped() and dock.conditions.day == 1 and dock.conditions.date == "1-1-01", "newly opened camp starts on Year 1 Spring Day 1 in morning daylight")
	check.call(dock.daylight_at(now + 600.0 + 7 * dock.DAY_CYCLE_SECONDS).is_equal_approx(dock.daylight_at(now + 600.0)), "earned play time advances the camp through complete cycles")
	var calendar = dock.calendar
	var winter_end: int = calendar.date_number(calendar.parse_date("1-4-30"))
	check.call(winter_end == 120 and calendar.conditions(winter_end).season == 3 and calendar.conditions(winter_end + 1).season == 0 and calendar.conditions(winter_end + 1).date == "2-1-01", "year 1 winter day 30 advances directly into year 2 spring day 1")
	check.call(calendar.parse_date("1-1-31").is_empty() and calendar.parse_date("1-5-01").is_empty(), "calendar enforces exactly 4 seasons of 30 days each")
	check.call(calendar.game_day(0.0) == 1 and calendar.game_day(1199.9) == 1 and calendar.game_day(1200.0) == 2 and calendar.game_day(1200.0 * 24) == 25, "game days advance every 20 minutes and 8h idle adds exactly 24 days")
	var first := 1
	check.call(calendar.conditions(first) == CalendarForTest.new().conditions(first), "daily weather is reproducible after restarting")
	var forecasts := CalendarForTest.WEATHERS
	var total := Vector4i.ZERO
	for forecast in forecasts:
		total += forecast.odds
	check.call(total == Vector4i(100, 100, 100, 100), "daily weather weights cover exactly one hundred percent of each season")
	var seen := {}
	for day_offset in range(365 * 12):
		seen[calendar.conditions(first + day_offset).weather] = true
	check.call(seen.size() == forecasts.size(), "every weather type can be reached through the automatic calendar")
	var reference_wind: float = calendar.wind_at(first, 130.0)
	calendar.weather_override = 6
	check.call(calendar.wind_at(first, 130.0) == reference_wind and CalendarForTest.new().wind_at(first, 130.0) == reference_wind, "wind cycles independently of the forecast and is reproducible after reopening")
	calendar.weather_override = -1
	_test_falling_leaves(dock, check)
	_test_weather_transition(check)
	_test_snow_transition(check)
	_test_temperature(check)
	var electrical_state: Vector3 = dock.weather.storm
	dock.weather.storm = Vector3(0.39, 0.0, 1.0)
	dock.set_thunder_enabled(true)
	var thunder = dock.get_node("Thunder")
	check.call(thunder.is_processing() and thunder.strength == 1.0, "storm electricity starts the shared flash and thunder clock")
	dock.set_thunder_enabled(false)
	check.call(not thunder.is_processing() and not thunder.playing and dock.weather.storm.z == 1.0, "disabling thunder cancels flash and rumble without changing the forecast")
	dock.weather.storm = electrical_state
	dock.set_thunder_enabled(true)
	var initial_conditions: Dictionary = dock.conditions.duplicate()
	dock._sync_daylight(now + 12 * calendar.CYCLE)
	check.call(dock.conditions.day == initial_conditions.day + 12, "the running camp calendar catches up twelve offline days in one update")
	dock._sync_daylight(now)
	dock.preview_clock(0)
	dock._sync_daylight(now + calendar.CYCLE)
	check.call(dock.conditions == initial_conditions and dock.daylight.x > 0.99, "holding the time slider preserves the selected date even across midnight")
	dock.resume_clock()
	check.call(dock.conditions == initial_conditions, "setting midnight edits the time without skipping a calendar date")
	dock.set_headquarters_level(1)
	var inn: ShaderMaterial = dock.get_node("Roster/Inn").material
	check.call(inn.get_shader_parameter("use_procedural_roof") == true and inn.get_shader_parameter("use_procedural_light") == true, "procedural buildings bind aligned roof and light masks instead of legacy atlases")
	var inn_roof: Image = inn.get_shader_parameter("roof_mask").get_image()
	var inn_light_img: Image = inn.get_shader_parameter("light_mask").get_image()
	check.call(inn_roof.get_size() == dock.get_node("Roster/Inn").texture.get_image().get_size() and inn_light_img.get_size() == inn_roof.get_size(), "procedural roof and light masks match the building sprite pixel dimensions exactly")
	var roof_counts := _channel_counts(inn_roof)
	var light_counts := _channel_counts(inn_light_img)
	check.call(roof_counts.r > 50 and roof_counts.b > 10, "procedural roof mask marks roof surfaces and eave icicle zones")
	check.call(light_counts.r > 40 and light_counts.g > 15, "inn light mask separates interior windows (R) from doorway plaque and entry lanterns (G)")
	var forge_light_counts := _channel_counts(dock.get_node("Forge/Forge").material.get_shader_parameter("light_mask").get_image())
	check.call(forge_light_counts.b > 30 and forge_light_counts.g > 10, "forge light mask separates roaring hearth fire (B) from doorway plaque (G)")
	check.call(dock.get_node("Pvp/PalisadeGate").material.get_shader_parameter("use_procedural_roof") == true and dock.get_node("Forge/Cart").material.get_shader_parameter("use_procedural_roof") == false, "weather masks distinguish roofs from uncovered props")
	dock.set_headquarters_level(39)
	var hq_mat: ShaderMaterial = dock.get_node("Camp/ThatchHouse").material
	check.call(hq_mat.get_shader_parameter("roof_tile") == 38 and hq_mat.get_shader_parameter("use_procedural_roof") == true and hq_mat.get_shader_parameter("use_procedural_light") == true, "upgrading the headquarters switches its procedural weather and light masks with its artwork")
	var hq_light_counts := _channel_counts(hq_mat.get_shader_parameter("light_mask").get_image())
	check.call(hq_light_counts.r > 80 and hq_light_counts.g > 12, "upgraded headquarters lights windows across tiers (R) and doorway plaque (G)")
	_test_night_schedule_and_streetlamps(dock, check)
	_test_villager_weather_and_night_ai(dock, check)
	await _test_camp_page_sync(tree, check)
	_test_calendar_climate_upgrade(dock, check)
	await _test_topbar_redesign_and_popovers(dock, check)
	dock.set_headquarters_level(1)
	dock.set_facility_attentions(false, true, true)
	var no_facility_tooltips := true
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		var building: Button = dock.nav[key]
		no_facility_tooltips = no_facility_tooltips and building.tooltip_text.is_empty()
		for child: Control in building.find_children("*", "Control", true, false):
			no_facility_tooltips = no_facility_tooltips and child.tooltip_text.is_empty()
	check.call(no_facility_tooltips and dock.nav.camp.attention_active and dock.nav.achievements.attention_active,
		"desktop facility hover has no tooltip and retains seasonal attention dots")
	dock.set_facility_attentions(true, false, false)
	check.call(dock.nav.camp.tooltip_text.is_empty() and dock.nav.camp.attention_active,
		"camp upgrades retain the attention dot without restoring a tooltip")
	dock.set_facility_attentions(false, false, false)
	# Facility lighting changes material state, never building geometry or input.
	var facility: Button = dock.nav.roster
	var art: TextureRect = facility.art_nodes()[0]
	var authored_position := art.position
	var authored_size := art.size
	facility.set_motion_enabled(false)
	facility.grab_focus()
	check.call(facility.hover_amount == 1.0 and art.material.get_shader_parameter("hover_amount") == 1.0, "keyboard focus highlights the whole building even with reduced motion")
	facility.button_down.emit()
	check.call(facility.press_amount == 0.0, "reduced motion suppresses building press animation")
	facility.release_focus()
	facility.set_motion_enabled(true)
	facility.grab_focus()
	await tree.create_timer(0.2).timeout
	check.call(facility.hover_amount > 0.99 and art.position == authored_position and art.size == authored_size, "facility hover settles without shifting art or its hit area")
	facility.button_down.emit()
	check.call(facility.press_amount == 1.0 and dock.nav.camp.press_amount == 0.0, "press feedback lights only the targeted facility")
	facility.set_motion_enabled(false)
	check.call(facility.press_amount == 0.0, "reducing motion immediately cancels an in-flight building flash")
	facility.release_focus()
	dock.set_motion_enabled(false)
	check.call(preload("res://scripts/views/shared/rendering/ui_motion.gd").global_motion_enabled() == 0.0, "reduced motion freezes clouds, foliage and drifting particles")
	check.call(dock.foreground_scenery.visible and dock.get_node("Atmosphere").mouse_filter == Control.MOUSE_FILTER_IGNORE, "foreground details remain visible while the atmosphere passes input through")
	dock.set_motion_enabled(true)
	facility.set_motion_enabled(true)
	for width in [800, 1280, 1920]:
		dock.size.x = width
		dock.arrange()
		var inn_art: TextureRect = dock.get_node("Roster/Inn")
		var path_lights: PackedVector4Array = dock.scenery.get_node("Path").material.get_shader_parameter("ground_lights")
		var inn_light := path_lights[dock.ground_light_sources.find(inn_art)]
		check.call(is_equal_approx(inn_light.x, inn_art.get_global_rect().get_center().x) and path_lights == dock.get_node("Roster/Barracks").material.get_shader_parameter("ground_lights"), "ground and nearby buildings receive the same light at the inn's resized position")
		for entry in dock.RESOURCES:
			var label: Label = dock.refs[entry.key]
			var icon: TextureRect = dock.refs[entry.key + "_icon"]
			if not label.visible:continue
			check.call(label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER and is_equal_approx(label.position.y + label.size.y / 2, icon.position.y + icon.size.y / 2), "resource value and icon share their vertical centre: " + entry.key)
	var motion := preload("res://scripts/views/shared/rendering/ui_motion.gd").new()
	dock.add_child(motion)
	motion.configure(dock, func(): return false)
	for tab in [dock.nav.codex, dock.nav.expedition]:
		tab.grab_focus()
		motion._hover(tab)
		motion._press(tab)
		check.call(not tab.has_meta("ui_motion_effect"), "shaped navigation uses its own polygon highlight without rectangular feedback")
		check.call(tab.get_meta("ui_icon_player").playing, "shaped navigation still animates its icon")
		tab.release_focus()
	var wall_now := Time.get_unix_time_from_system()
	dock.set_motion_enabled(true)
	dock.weather.settle(0)
	dock.weather.change_to(6, wall_now)
	dock._update_weather(wall_now)
	check.call(dock.is_processing(), "visible dock animates a weather transition")
	dock.hide()
	check.call(not dock.is_processing(), "hidden dock stops weather frames")
	dock.weather.settle(0)
	dock.weather.change_to(6, wall_now - 25)
	dock.show()
	check.call(dock.weather.rates.x > 0 and dock.weather._surface_tick >= floori(wall_now), "showing the dock samples rain and surface at the current wall clock")
	dock.set_motion_enabled(false)
	dock.hide()
	dock.show()
	check.call(not dock.is_processing(), "showing the dock respects reduced motion")
	dock.queue_free()
	await tree.process_frame

func _test_weather_transition(check: Callable) -> void:
	var blend := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	blend.settle(0)
	blend.change_to(6, 100.0)
	blend.sample(104.0)
	check.call(blend.sky.x > 0.3 and blend.sky.y == 0 and blend.wetness == 0, "a dry camp clouds over before the first rain")
	blend.sample(108.0)
	var drizzle := blend.sky.y
	blend.change_to(6, 110.0)
	blend.sample(115.0)
	check.call(drizzle > 0 and drizzle < 1 and blend.sky.y > drizzle and blend.sky.y < 2.65 and blend.wetness > 0, "rain builds from drizzle and starts filling puddles without resetting the same forecast")
	var before := blend.sky
	var wet_before := blend.wetness
	blend.change_to(8, 115.0)
	blend.sample(115.0)
	check.call(blend.sky.is_equal_approx(before) and is_equal_approx(blend.wetness, wet_before), "an interrupted shower starts turning to hail from the visible conditions")
	blend.sample(120.0)
	check.call(blend.storm.y > 0 and blend.storm.y < 1 and blend.sky.y < before.y, "hail fades in while rain fades out")
	blend.settle(6)
	blend.change_to(0, 200.0)
	blend.sample(210.0)
	check.call(blend.sky.y == 0 and blend.sky.x > 0 and blend.wetness > 0.95, "rain stops while clouds and standing water still remain")
	var saved := blend.snapshot(100)
	blend.sample(235.0)
	var reopened := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	check.call(reopened.restore(saved, 100, 0, 235.0) and is_equal_approx(reopened.wetness, blend.wetness) and reopened.wetness > 0 and reopened.wetness < 0.5, "reopening during drying preserves the elapsed wall-clock time")
	blend.sample(260.0)
	check.call(not blend.active and blend.wetness == 0 and blend.sky == Vector3.ZERO, "the path eventually dries completely")

func _test_snow_transition(check: Callable) -> void:
	var mixed := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	mixed.settle(0)
	var amounts := Vector2(1.1, 1.6)
	mixed.change_to(0, 100.0, amounts)
	mixed.sample(124.0)
	check.call(mixed.rates == amounts and mixed.wetness > 0 and mixed.snow_depth.y > 0, "rain and snow accumulate water and snow simultaneously even on a clear forecast")
	var restored := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	check.call(restored.restore(mixed.snapshot(1), 1, 0, 124.0, amounts) and restored.rates == amounts and restored.snow_depth == mixed.snow_depth, "mixed precipitation resumes with both rates and surface accumulation intact")
	var blend := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	blend.settle(0)
	blend.change_to(11, 100.0)
	blend.sample(108.0)
	check.call(blend.sky.y < 0.0 and blend.sky.y > -1.0 and blend.snow_depth == Vector2.ZERO, "the first flakes precede accumulation on both surfaces")
	blend.sample(122.0)
	var dusting := blend.snow_depth
	check.call(dusting.x > dusting.y and dusting.y > 0.0 and dusting.x < 0.5, "roofs collect snow sooner than the path")
	blend.sample(160.0)
	var packed := blend.snow_depth
	check.call(packed.is_equal_approx(Vector2.ONE) and packed.y > dusting.y, "heavy snowfall builds a deep layer after airborne snow reaches full strength")
	blend.change_to(0, 200.0)
	blend.sample(210.0)
	check.call(blend.sky.y == 0.0 and blend.snow_depth == packed, "snow remains on both surfaces when the last flakes stop")
	check.call(blend.roof_drip == 0.0 and blend.wetness == 0.0, "freshly settled snow has no runoff before thaw")
	blend.sample(240.0)
	check.call(blend.roof_drip > 0.9 and blend.wetness > 0.1 and blend.sky.y == 0.0, "melting snow feeds eave drops and standing water in dry weather")
	var saved := blend.snapshot(17)
	blend.sample(275.0)
	var reopened := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	check.call(reopened.restore(saved, 17, 0, 275.0) and reopened.snow_depth == blend.snow_depth and blend.snow_depth.x == 0.0 and blend.snow_depth.y > 0.0, "offline melting clears roofs before the remaining ground snow")
	check.call(reopened.roof_drip == 0.0 and reopened.wetness == blend.wetness, "the eaves stop dripping while meltwater remains on the ground after reopening")
	var remnant := blend.snow_depth
	blend.change_to(4, 275.0)
	blend.sample(275.0)
	check.call(blend.snow_depth == remnant, "a second snowfall keeps the remaining ground snow")
	blend.sample(345.0)
	check.call(blend.snow_depth.y > remnant.y and blend.snow_depth.y < packed.y, "steady light snow produces a thinner cover than heavy snow")
	reopened.sample(305.0)
	var puddle := reopened.wetness
	check.call(reopened.snow_depth == Vector2.ZERO and puddle > 0.5 and reopened.active, "exposed puddles outlast the last ground snow")
	reopened.sample(335.0)
	check.call(reopened.wetness > 0.0 and reopened.wetness < puddle, "meltwater puddles gradually shrink after the thaw")
	reopened.sample(365.0)
	check.call(reopened.wetness == 0.0 and not reopened.active, "the ground dries completely after melting")
	var interrupted := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	interrupted.restore(saved, 17, 0, 240.0)
	var flow := interrupted.roof_drip
	var water := interrupted.wetness
	interrupted.change_to(6, 240.0)
	var rain_save := interrupted.snapshot(17)
	reopened.restore(rain_save, 17, 6, 240.0)
	check.call(is_equal_approx(reopened.roof_drip, flow) and is_equal_approx(reopened.wetness, water), "switching to rain and reopening mid-thaw preserves the visible runoff")
	# Legacy saves stored the surfaces at the start of the transition.
	saved.erase("surface_tick")
	saved.erase("ice")
	saved.erase("crust")
	saved.erase("drip")
	saved.erase("snow")
	saved.wet = 0.0
	check.call(reopened.restore(saved, 17, 0, 275.0) and reopened.snow_depth == remnant, "old in-progress preferences reconstruct snow from their starting precipitation")

func _test_temperature(check: Callable) -> void:
	var winter_night := CalendarForTest.temperature_at(3, 240)
	var winter_day := CalendarForTest.temperature_at(3, 960)
	check.call(winter_night < 0 and winter_day > 0 and CalendarForTest.temperature_at(1, 240) > winter_day, "the winter day crosses freezing and even summer nights are warmer")
	var weather := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	weather.season = 3
	weather.held_minute = 240
	weather.settle(11, Vector2(1.5, 2.6))
	weather.change_to(0, 100)
	weather.sample(400)
	check.call(weather.snow_depth == Vector2.ONE and weather.crust == 1.0 and weather.ice > 0.6 and weather.wetness == 0 and weather.roof_drip == 0, "snow holds and develops a crust in frost, puddles freeze and the eaves stay dry")
	var frozen := weather.snapshot(20)
	weather.held_minute = 960
	weather.sample(435)
	var cool_snow := weather.snow_depth
	check.call(weather.ice < frozen.ice and weather.wetness > 0 and weather.roof_drip > 0, "a winter afternoon thaws ice into puddles and restarts eave runoff in the same forecast")
	var warm := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	warm.season = 1
	warm.held_minute = 960
	warm.restore(frozen, 20, 0, 435)
	check.call(warm.snow_depth.y < cool_snow.y and warm.ice == 0, "equal time in summer warmth melts more snow and ice")
	warm.sample(475)
	var reopened := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	reopened.season = warm.season
	reopened.held_minute = warm.held_minute
	reopened.restore(frozen, 20, 0, 475)
	check.call(warm.snow_depth == reopened.snow_depth and warm.wetness == reopened.wetness and warm.ice == reopened.ice, "offline and incremental thermal updates agree")
	warm.change_to(11, 500)
	warm.sample(570)
	check.call(warm.snow_depth == Vector2.ZERO and warm.wetness > 0 and warm.roof_drip > 0, "snow falling onto hot surfaces turns directly into runoff")
	warm.change_to(0, 580)
	warm.sample(800)
	warm.season = 3
	warm.held_minute = 240
	warm.sample(1000)
	check.call(warm.ice == 0 and warm.wetness == 0 and warm.crust == 0, "a cold dry camp cannot produce ice without water or snow")

func _test_falling_leaves(dock: Control, check: Callable) -> void:
	var emitter = dock.get_node("Scenery/FallingLeaves")
	emitter.random.seed = 713
	var calendar = dock.calendar
	calendar.season_override = 2
	calendar.overrides = {"wind": 0, "direction": 1}
	dock.refresh_environment()
	for frame in 180:
		emitter._process(1.0 / 60.0)
	var calm_count: int = emitter.leaves.size()
	calendar.overrides.wind = 100
	dock.refresh_environment()
	for frame in 180:
		emitter._process(1.0 / 60.0)
	check.call(calm_count <= 2 and emitter.leaves.size() > 20, "autumn gusts release more leaves than still air")
	emitter._release_leaf()
	var leaf = emitter.leaves.back()
	var before: float = leaf.offset.x
	for frame in 20:
		emitter._process(1.0 / 60.0)
	check.call(leaf.offset.x > before, "a rightward wind carries a falling leaf to the right")
	calendar.overrides.direction = 0
	dock.refresh_environment()
	for frame in 70:
		emitter._process(1.0 / 60.0)
	check.call(leaf.velocity.x < 0, "reversing the wind redirects leaves already in flight")
	dock.set_motion_enabled(false)
	check.call(not emitter.visible and not emitter.is_processing(), "reduced motion stops airborne leaves")
	dock.set_motion_enabled(true)
	_test_leaf_piles(emitter, check)
	calendar.season_override = 3
	dock.refresh_environment()
	emitter.set_conditions(3, 0.0)
	emitter._process(3.0)
	check.call(emitter.leaves.is_empty() and emitter.piles.count(0) < emitter.CELLS, "winter trees stop shedding leaves while autumn piles remain on the ground")
	_test_leaf_pile_weather(dock, emitter, check)
	calendar.season_override = -1
	calendar.overrides.clear()
	dock.refresh_environment()

func _test_leaf_piles(emitter: Node2D, check: Callable) -> void:
	emitter.restore({}, 100, false)
	emitter.set_surface(0.0, 0.0)
	emitter.set_conditions(2, 0.0)
	var width: float = emitter.get_parent().size.x
	for frame in 900:
		emitter._process(1.0 / 60.0)
	var stock := 0
	for count in emitter.piles:
		stock += count
	check.call(stock >= 3, "leaves settle and accumulate in calm air")
	emitter.leaves.clear()
	var settled: PackedByteArray = emitter.piles.duplicate()
	for frame in 360:
		emitter._advance_leaves(1.0 / 60.0, width)
	check.call(emitter.piles == settled, "settled leaves stay on the ground past their former fade time")
	var checkpoint: Dictionary = emitter.snapshot(100)
	emitter.restore(checkpoint, 101, false)
	check.call(emitter.piles == settled, "ground piles survive an in-season camp reload")
	for direction in [-1, 1]:
		emitter.piles.fill(0)
		var origin := 60
		emitter._deposit(origin, 2)
		emitter.set_conditions(2, direction)
		emitter._lift_leaf()
		var leaf = emitter.leaves[0]
		var start := float(leaf.offset.y)
		emitter._advance_leaves(0.05, width)
		check.call(emitter.piles[origin] == 0 and leaf.offset.y < start, "wind lifts an existing surface leaf out of the pile")
		for frame in 180:
			emitter._advance_leaves(1.0 / 60.0, width)
		var destination: int = emitter.piles.find(1)
		check.call(emitter.leaves.is_empty() and emitter.piles.count(1) == 1 and (destination - origin) * int(direction) > 0, "a lifted leaf lands in a new pile downwind")
	emitter.restore(checkpoint, 101, false)
	emitter.set_motion_enabled(false)
	check.call(emitter.ground.is_visible_in_tree() and emitter.piles == settled, "reduced motion leaves settled piles in place")
	emitter.set_motion_enabled(true)

func _test_leaf_pile_weather(dock: Control, emitter: Node2D, check: Callable) -> void:
	var previous = dock.weather
	var weather := preload("res://scripts/views/camp/atmosphere/camp_weather_transition.gd").new()
	dock.weather = weather
	weather.held_temperature = 8.0
	weather.settle(0, Vector2.ZERO, 100.0)
	weather.change_to(6, 100.0)
	dock._update_weather(145.0)
	var wet_rate: float = emitter.lift_rate(1.0)
	weather.change_to(0, 145.0)
	dock._update_weather(156.0)
	check.call(wet_rate < 2.0 and emitter.lift_rate(0.65) == 0.0 and weather.rates.x == 0.0, "rain-soaked piles resist wind even after rain stops")
	dock._update_weather(176.0)
	var drying_rate: float = emitter.lift_rate(1.0)
	dock._update_weather(230.0)
	check.call(wet_rate < drying_rate and drying_rate < emitter.lift_rate(1.0) and is_equal_approx(emitter.lift_rate(1.0), 9.0), "wind pickup gradually returns as the ground dries")
	var original: PackedByteArray = emitter.piles.duplicate()
	emitter.set_conditions(3, 1.0)
	weather.held_temperature = -8.0
	weather.change_to(11, 230.0)
	dock._update_weather(259.0)
	var thin_snow: float = emitter.surface.y
	dock._update_weather(300.0)
	for attempt in 90:
		emitter._lift_leaf()
	check.call(thin_snow > 0 and thin_snow < emitter.surface.y and emitter.leaves.is_empty() and emitter.piles == original, "growing ground snow buries piles and prevents even strong wind from excavating them")
	var saved: Dictionary = emitter.snapshot(100)
	saved.erase("pigments")
	saved.season = 2
	emitter.restore(saved, 120, false)
	emitter.set_conditions(0, 1.0)
	weather.change_to(0, 300.0)
	weather.held_temperature = 16.0
	dock._update_weather(332.0)
	var melting: Vector2 = emitter.surface
	dock._update_weather(390.0)
	check.call(melting.y > emitter.surface.y and melting.y < 1 and melting.x > 0 and emitter.piles == original, "snowmelt gradually uncovers the same piles and leaves them damp")
	emitter._lift_leaf()
	check.call(emitter.leaves.size() == 1 and emitter.leaves[0].pigment == 2, "a thawed autumn leaf retains its colour in spring, including in an older save")
	dock.weather = previous

func _channel_counts(img: Image) -> Dictionary:
	var r := 0
	var g := 0
	var b := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.5:
				r += 1
			if c.g > 0.5:
				g += 1
			if c.b > 0.5:
				b += 1
	return {"r": r, "g": g, "b": b}


func _test_night_schedule_and_streetlamps(dock: Control, check: Callable) -> void:
	check.call(dock.streetlamps.size() == 5 and not dock.foreground_scenery.get_node("TownLantern").visible, "five procedural nearest-neighbor streetlamps replace the single legacy TownLantern")
	check.call(dock.streetlamps_layer.get_index() < dock.get_node("Atmosphere").get_index(), "streetlamps layer sits behind Atmosphere so rain and snow fall naturally in front of them")
	check.call(dock.ground_light_receivers.has(dock.scenery.get_node("LeafPiles")), "fallen leaf piles receive warm night ground light pools")
	check.call(dock.ground_light_receivers.has(dock.foreground_scenery.get_node("MossRock01")), "foreground moss rock receives warm night ground light pools")
	for lamp in dock.streetlamps:
		check.call(lamp.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and dock.ground_light_sources.has(lamp), "each streetlamp uses nearest filtering and projects a ground light pool")
		break
	# Verify StreetLamp0 never overlaps Roster/Inn facade at 1280px!
	var inn_global: Rect2 = dock.get_node("Roster/Inn").get_global_rect()
	var inn_vis: Rect2 = dock.get_node("Roster/Inn").get_meta("camp_visible_rect", Rect2(Vector2.ZERO, inn_global.size))
	var inn_left := inn_global.position.x + inn_vis.position.x
	var lamp0_right: float = dock.streetlamps[0].get_global_rect().end.x
	check.call(lamp0_right <= inn_left + 4.0, "leftmost streetlamp clears the Roster Inn facade without overlapping it (lamp0_end=%.1f inn_left=%.1f)" % [lamp0_right, inn_left])
	# Verify Roster/Inn indigo noren clears light_mask.r so it never glows solid yellow at night, and HQ plaques clear roof_mask.r across tiers!
	var inn_pack: Dictionary = dock.facility_packs["Roster/Inn"]
	var inn_lm: Image = inn_pack.light_mask.get_image()
	var noren_px := inn_lm.get_pixel(int(inn_pack.canvas_size.x / 2), int(inn_pack.ground_y) - 29)
	check.call(noren_px.r < 0.05, "Roster Inn cloth noren clears light_mask.r so it stays crisp over the lit doorway at night")
	var plaques_snow_free := true
	for lvl in [1, 6, 9, 12, 21, 30]:
		var hp: Dictionary = preload("res://scripts/views/camp/dock/camp_buildings_procedural.gd").headquarters_pack(lvl)
		var rm: Image = hp.roof_mask.get_image()
		var pp: Vector2i = hp.plaque_pos
		if rm.get_pixel(pp.x, pp.y + 2).r > 0.5:
			plaques_snow_free = false
	check.call(plaques_snow_free, "HQ doorway plaques clear roof_mask across all 5 tiers so winter snow never obscures them")

	# Evening 20:30 (minute 1230): all building windows, plaques, streetlamps & forge lit.
	dock.preview_clock(20 * 60 + 30)
	var all_evening_lit := true
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fac: Button = dock.nav[key]
		all_evening_lit = all_evening_lit and fac.env_window_lit > 0.95 and fac.env_plaque_lamp > 0.95
	check.call(all_evening_lit and dock.nav.forge.env_hearth_lit > 0.95 and float(dock.streetlamps[0].material.get_shader_parameter("plaque_lit")) > 0.95, "at 20:30 evening all building windows, plaques, streetlamps and forge fire are warmly lit")

	# Staggered lights-out 22:55 (minute 1375): earlier buildings dark, later buildings still lit!
	dock.preview_clock(22 * 60 + 55)
	check.call(dock.nav.pvp.env_window_lit < 0.05 and dock.nav.camp.env_window_lit > 0.90, "between 22:30 and 23:30 buildings extinguish their windows in a staggered sequence")

	# Late Night 01:30 (minute 90): ALL building windows completely dark; doorway plaques & streetlamps STAY LIT; forge banked!
	dock.preview_clock(1 * 60 + 30)
	var all_windows_dark := true
	var all_plaques_lit := true
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fac: Button = dock.nav[key]
		all_windows_dark = all_windows_dark and fac.env_window_lit < 0.01
		all_plaques_lit = all_plaques_lit and fac.env_plaque_lamp > 0.85
	var street_lit := float(dock.streetlamps[0].material.get_shader_parameter("plaque_lit"))
	check.call(all_windows_dark and all_plaques_lit and street_lit > 0.95, "at 01:30 late night all building windows are dark while doorway plaques and streetlamps remain lit")
	check.call(dock.nav.forge.env_hearth_lit > 0.05 and dock.nav.forge.env_hearth_lit <= 0.20, "at 01:30 late night the forge hearth dies down to faint banked crimson embers")

	# Dawn wake-up 05:45 (minute 345): buildings gently stir/relight.
	dock.preview_clock(5 * 60 + 45)
	check.call(dock.nav.camp.env_window_lit > 0.25 and dock.nav.roster.env_window_lit > 0.20, "after 05:30 dawn buildings gently stir and relight before sunrise")

	# Morning daytime 09:00 (minute 540): lamps and windows off.
	dock.preview_clock(9 * 60)
	check.call(dock.nav.camp.env_window_lit < 0.01 and dock.nav.camp.env_plaque_lamp < 0.01 and dock.nav.forge.env_hearth_lit > 0.95, "in morning daylight windows and lamps are off while forge stays active")
	dock.resume_clock()


func _test_villager_weather_and_night_ai(dock: Control, check: Callable) -> void:
	var v: Control = dock.villagers
	check.call(is_instance_valid(v), "CampDock mounts CampVillagers layer")
	# 1. Lv.1 daytime clear: all 4 demographics (men, women, elders, children) appear outdoors.
	var prev_level: int = dock.headquarters_level
	dock.set_headquarters_level(1)
	dock.arrange()
	dock.calendar.season_override = 0
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 15, "direction": 1, "temperature": 15}
	dock.preview_clock(10 * 60)
	dock.weather.settle(0, Vector2.ZERO)
	dock._sync_facility_lighting()
	v.snap_to_environment()
	var arch_lv1: Dictionary = v.archetype_counts(true)
	var count_lv1: int = v.visible_outdoor_count()
	var styles_lv1: Array[String] = v.garment_styles_in_use()
	check.call(count_lv1 >= 20 and arch_lv1.man > 0 and arch_lv1.woman > 0 and arch_lv1.elder > 0 and arch_lv1.child > 0, "camp villagers start bustling at Lv.1 (%d) with men, women, elders and children (%s)" % [count_lv1, str(arch_lv1)])
	check.call(styles_lv1.size() >= 8, "camp villagers wear rich multi-style Japanese garments from Lv.1 (%d styles: %s)" % [styles_lv1.size(), str(styles_lv1)])
	check.call(v.pet_outdoor_count() == 2 and v.active_pair_count() >= 2, "Lv.1 clear daytime features village pets (%d) and companion scenes (%d)" % [v.pet_outdoor_count(), v.active_pair_count()])
	# Restrained hover micro-response: reacts near an outdoor villager/pet and respects cooldown & reduced motion
	v.set_motion_enabled(true)
	var probe_pos: Vector2 = Vector2(v.residents[0].pos)
	var triggered_first: int = v.trigger_hover_probe(probe_pos)
	var triggered_cooldown: int = v.trigger_hover_probe(probe_pos)
	check.call(triggered_first >= 1 and v.hover_reacting_count() >= 1 and triggered_cooldown == 0, "cursor-proximity probe triggers restrained micro-reactions with cooldown without blocking clicks")
	v.set_motion_enabled(false)
	check.call(v.trigger_hover_probe(Vector2(v.pets[0].pos)) == 0, "reduced motion suppresses villager hover micro-reactions")

	# 2. Camp level scaling: higher camp level steadily brings more residents and commuters outdoors.
	var tier_counts: Array[int] = [count_lv1]
	for lvl in [6, 12, 21, 30, 39]:
		dock.set_headquarters_level(lvl)
		dock.arrange()
		v.snap_to_environment()
		tier_counts.append(v.visible_outdoor_count())
	check.call(tier_counts[0] < tier_counts[1] and tier_counts[1] < tier_counts[2] and tier_counts[2] < tier_counts[3] and tier_counts[3] < tier_counts[4] and tier_counts[4] <= tier_counts[5] and tier_counts[5] >= tier_counts[0] * 2, "upgrading camp level steadily increases outdoor villager population across tiers (%s)" % str(tier_counts))
	dock.set_headquarters_level(30)
	dock.arrange()
	v.snap_to_environment()
	var day_count: int = v.visible_outdoor_count()
	check.call(day_count >= 12, "daytime clear weather has rich outdoor villager activity (%d)" % day_count)

	# 3. Summer hot sunny day: women and elders carry pastel sun parasols (太阳伞); gusts fold them.
	dock.calendar.season_override = 1
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 12, "direction": 1, "temperature": 30}
	dock.preview_clock(13 * 60)
	dock.refresh_environment()
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.is_summer_sun() and v.parasol_bearer_count() >= 5 and v.umbrella_bearer_count() == 0 and v.garment_styles_in_use().has("jinbei"), "hot sunny summer daytime brings out sun parasols and breezy summer jinbei without rain umbrellas (%d parasols)" % v.parasol_bearer_count())
	dock.calendar.overrides = {"wind": 62, "direction": 1, "temperature": 30}
	dock._sync_daylight()
	v.snap_to_environment()
	var gusty_arch: Dictionary = v.archetype_counts(true)
	check.call(v.parasol_bearer_count() == 0 and gusty_arch.elder == 0 and gusty_arch.child == 0, "strong gusts fold summer parasols and shelter elders and children (%s)" % str(gusty_arch))

	# 4. Rain onset transition (live motion): outdoor residents hurry home!
	dock.calendar.season_override = 0
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 15, "direction": 1, "temperature": 14}
	dock.preview_clock(10 * 60)
	dock.weather.settle(0, Vector2.ZERO, 500.0)
	dock._sync_facility_lighting()
	v.set_motion_enabled(true)
	v.snap_to_environment()
	dock.calendar.weather_override = 2 # 小雨
	dock.weather.change_to(2, 500.0)
	dock.weather.sample(502.0) # cloud-gathering before first drops
	dock.conditions.weather = 2
	dock._sync_facility_lighting()
	var hurrying := 0
	for r in v.residents:
		if String(r.state) == "hurry_home":
			hurrying += 1
	check.call(hurrying >= 3, "when rain begins gathering, outdoor workers hurry home toward doorways (%d hurrying)" % hurrying)

	# 5. Light rain settled: elders/children sheltered; adult commuters carry oil-paper umbrellas
	dock.weather.settle(2)
	dock._sync_facility_lighting()
	v.snap_to_environment()
	var rain_arch: Dictionary = v.archetype_counts(true)
	check.call(v.umbrella_bearer_count() >= 2 and v.umbrella_bearer_count() <= 6 and v.active_pair_count() >= 1 and rain_arch.elder == 0 and rain_arch.child == 0 and v.pet_outdoor_count() == 0, "light rain shelters elders, children and pets while adults and a shared-umbrella couple carry oil-paper umbrellas (%d umbrellas)" % v.umbrella_bearer_count())

	# 6. Post-rain rainbow reaction: clearing with damp ground shows rainbow and admiring crowd!
	dock.calendar.weather_override = 0
	dock.preview_clock(14 * 60)
	var past := Time.get_unix_time_from_system() - 25.0
	dock.weather.settle(6, Vector2(-1, -1), past)
	dock.weather.change_to(0, past + 10.0)
	dock.weather.sample(past + 25.0)
	dock.conditions.weather = 0
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(dock.phenomena_vec.x > 0.5 and v.active_phenomenon() == "rainbow" and v.reacting_count("rainbow") >= 5, "post-rain clearing creates a rainbow that villagers stop, point and cheer at (%d reacting)" % v.reacting_count("rainbow"))

	# 7. Light snow settled: umbrella/kasa adults + playful children outdoors, elders indoors
	dock.calendar.season_override = 3
	dock.calendar.weather_override = 4 # 小雪
	dock.calendar.overrides = {"wind": 10, "direction": 1, "temperature": -1}
	dock.preview_clock(12 * 60)
	dock.refresh_environment()
	dock.weather.settle(4)
	dock._sync_facility_lighting()
	v.snap_to_environment()
	var snow_arch: Dictionary = v.archetype_counts(true)
	var snow_styles: Array[String] = v.garment_styles_in_use()
	check.call(v.umbrella_bearer_count() >= 2 and snow_arch.child >= 1 and snow_arch.elder == 0 and snow_styles.has("winter_coat") and snow_styles.has("mino"), "light snow outfits children in winter coats and uncovered porters in straw mino while elders stay warm indoors (%s)" % str(snow_arch))

	# 8. Autumn daytime: seasonal leaf-sweeper chore activates!
	dock.calendar.season_override = 2
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 12, "direction": 1, "temperature": 11}
	dock.preview_clock(14 * 60)
	dock.refresh_environment()
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v._is_resident_working("leaf_sweeper"), "autumn daytime activates the seasonal leaf-sweeping chore")

	# 9. Severe weather: 大雨(6), 大雪(11), 冰雹(8), 雷阵雨(5), 飓风(9) -> 0 villagers outdoors!
	for severe_id in [6, 11, 8, 5, 9]:
		dock.calendar.weather_override = severe_id
		dock.refresh_environment()
		dock.weather.settle(severe_id)
		dock._sync_facility_lighting()
		v.snap_to_environment()
		check.call(v.visible_outdoor_count() == 0 and v.pet_outdoor_count() == 0, "severe weather (%s) sends every villager and pet indoors leaving 0 outdoors" % CalendarForTest.WEATHERS[severe_id].name)

	# 10. Live rapid toggle: 晴天 -> 大雨 (hurry_home) -> 晴天 (resume without getting stuck!)
	dock.calendar.season_override = 0
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 12, "direction": 1, "temperature": 16}
	dock.preview_clock(11 * 60)
	dock.refresh_environment()
	dock.weather.settle(0)
	dock._sync_daylight()
	v.set_motion_enabled(true)
	v.snap_to_environment()
	dock.calendar.weather_override = 6
	dock.refresh_environment()
	dock.weather.settle(6)
	dock._sync_daylight()
	v._process(0.1)
	dock.calendar.weather_override = 0
	dock.refresh_environment()
	dock.weather.settle(0)
	dock._sync_daylight()
	for _step in 40:
		v._process(0.05)
	check.call(v.visible_outdoor_count() >= 10, "rapid storm-to-clear toggle resumes outdoor villagers smoothly without stuck hurry_home states (%d)" % v.visible_outdoor_count())

	# 11. Pre-wake dawn (05:10): still asleep (0 outdoors); Dawn stirring (05:45): small early-riser crowd!
	dock.preview_clock(5 * 60 + 10)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.visible_outdoor_count() == 0, "at 05:10 before buildings wake, villagers remain indoors (%d)" % v.visible_outdoor_count())
	dock.preview_clock(5 * 60 + 45)
	dock._sync_daylight()
	v.snap_to_environment()
	var dawn_count: int = v.visible_outdoor_count()
	check.call(dawn_count >= 3 and dawn_count <= int(ceilf(float(day_count) * 0.48)), "at 05:45 dawn only a small early-riser subset emerges before full daytime (%d/%d)" % [dawn_count, day_count])

	# 12. Extreme wind (>= 75%) even on a clear day -> 0 villagers outdoors!
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 82, "direction": 1, "temperature": 18}
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.visible_outdoor_count() == 0, "extreme wind (>=75%%) clears all villagers indoors leaving 0 outdoors")

	# 13. Summer early evening fireflies (20:10): children chase fireflies outdoors!
	dock.calendar.season_override = 1
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 8, "direction": 1, "temperature": 24}
	dock.preview_clock(20 * 60 + 10)
	dock.refresh_environment()
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	var ff_arch: Dictionary = v.archetype_counts(true)
	check.call(v.active_phenomenon() == "fireflies" and ff_arch.child >= 1 and v.reacting_count("fireflies") >= 2, "calm summer evening fireflies keep children out chasing fireflies (%d reacting)" % v.reacting_count("fireflies"))

	# 14. Evening clear (20:30): headcount drops to ~30%-40% of daytime and EVERYONE carries a glowing lantern!
	dock.preview_clock(20 * 60 + 30)
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	var eve_count: int = v.visible_outdoor_count()
	check.call(eve_count >= 3 and eve_count <= int(ceilf(float(day_count) * 0.48)) and v.lantern_bearer_count() == eve_count, "evening reduces headcount to ~30-40%% of daytime and every outdoor villager carries a lantern (%d/%d)" % [eve_count, day_count])

	# 15. Late night clear (01:30): empty street except 1 patrolling night watchman with lantern!
	dock.preview_clock(1 * 60 + 30)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.visible_outdoor_count() == 1 and v.lantern_bearer_count() == 1, "late night leaves only 1 patrolling night watchman carrying a glowing lantern (%d)" % v.visible_outdoor_count())

	# 16. Late night + severe storm: even the watchman retreats indoors (0 outdoors)!
	dock.calendar.weather_override = 6 # 大雨
	dock.weather.settle(6)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.visible_outdoor_count() == 0, "late night severe weather leaves 0 villagers outdoors including watchman")

	# 17. Festivals & Special Events NPC linkage (Christmas Santa hats/gifts, Halloween pumpkin buckets & festive evening curfew)
	dock.calendar.weather_override = 0
	dock.calendar.overrides = {"wind": 10, "direction": 1, "temperature": 14}
	dock.set_occasion_override("christmas", "")
	dock.preview_clock(14 * 60)
	dock.weather.settle(0)
	dock._sync_daylight()
	v.snap_to_environment()
	check.call(v.active_occasion() == "christmas" and v.festive_villager_count() >= 4, "Christmas occasion equips outdoor villagers with Santa hats and gifts (%d festive)" % v.festive_villager_count())
	dock.set_occasion_override("halloween", "")
	dock.preview_clock(20 * 60 + 20)
	dock._sync_daylight()
	v.snap_to_environment()
	var hw_arch: Dictionary = v.archetype_counts(true)
	check.call(v.active_occasion() == "halloween" and hw_arch.child >= 1 and v.festive_villager_count() >= 2, "Halloween evening extends child curfew with witch hats and glowing pumpkin buckets (%d festive)" % v.festive_villager_count())
	dock.set_occasion_override("", "")

	# Restore clean defaults
	dock.calendar.season_override = -1
	dock.calendar.weather_override = -1
	dock.calendar.overrides.clear()
	if prev_level > 0:
		dock.set_headquarters_level(prev_level)
	dock.resume_clock()
	dock.refresh_environment()


func _test_camp_page_sync(tree: SceneTree, check: Callable) -> void:
	var page: Control = preload("res://scenes/ui/pages/camp_page.tscn").instantiate()
	tree.root.add_child(page)
	page.size = Vector2(1120, 700)
	page.art.set_level(21)
	page.set_environment(Vector3(0.92, 0.0, 0.0), 3, 0.2, 0.3, 1 * 60 + 30, 4, 0.0, 1.0, 0.6, 0.1, Vector3.ZERO)
	var hq_mat: ShaderMaterial = page.art.get_node("House").material
	var rec_mat: ShaderMaterial = page.art.recruit_sprite.material
	check.call(hq_mat.get_shader_parameter("use_procedural_roof") == true and hq_mat.get_shader_parameter("use_procedural_light") == true, "CampPage HQ uses procedural roof and light masks")
	check.call(float(hq_mat.get_shader_parameter("window_lit")) < 0.01 and float(hq_mat.get_shader_parameter("plaque_lit")) > 0.85, "CampPage HQ extinguishes windows at 01:30 late night while keeping doorway plaque lit")
	check.call(float(rec_mat.get_shader_parameter("window_lit")) < 0.01 and float(rec_mat.get_shader_parameter("plaque_lit")) > 0.85, "CampPage RecruitHall syncs late-night lights-out with CampDock")
	check.call(is_instance_valid(page.art.foreground_overlay) and page.art.foreground_overlay.get_index() > page.art.recruit_sprite.get_index(), "CampPage ForegroundOverlay draws hanging lanterns and noren above the building sprites")
	page.queue_free()
	await tree.process_frame


func _test_calendar_climate_upgrade(dock: Control, check: Callable) -> void:
	# 1) All 24 solar terms appear across the 120-day year (5 days per solar term).
	var seen_terms := {}
	for step in 24:
		var term := CalendarForTest.solar_term_at(1 + step * 5)
		seen_terms[String(term.name)] = true
	check.call(seen_terms.size() == 24 and CalendarForTest.solar_term_at(1).name == "立春" and CalendarForTest.solar_term_at(120).name == "大寒", "annual calendar spans all 24 solar terms from 立春 to 大寒")
	# 2) Daylight duration varies seasonally cleanly between summer solstice and winter solstice.
	var summer_sun := CalendarForTest.sun_window_at(48)
	var winter_sun := CalendarForTest.sun_window_at(108)
	check.call(float(summer_sun.daylight_hours) > float(winter_sun.daylight_hours) + 2.0 and float(summer_sun.sunrise) < float(winter_sun.sunrise), "summer solstice provides longer daylight and earlier sunrise than winter solstice")
	# 3) Continuous annual temperature eliminates sudden cross-season cliff jumps and models rain/wind cooling.
	var spring_end := CalendarForTest.temperature_at(0, 1439, 30, 0, 0.0)
	var summer_start := CalendarForTest.temperature_at(1, 0, 31, 0, 0.0)
	check.call(absf(summer_start - spring_end) < 4.5, "annual temperature transitions smoothly across seasonal boundaries without cliff jumps")
	var sunny_peak := CalendarForTest.temperature_at(1, 960, 45, 0, 0.1)
	var storm_peak := CalendarForTest.temperature_at(1, 960, 45, 6, 0.1)
	check.call(storm_peak < sunny_peak - 2.0, "heavy rain cools afternoon temperature compared with clear sunshine on the same day")
	var cold_windy := CalendarForTest.feels_like_at(2.0, 0.85, 0)
	check.call(cold_windy < 0.0, "wind chill makes cold gusty days feel noticeably colder than still air")
	# 4) Legacy Unix-epoch negative origin (e.g. -1475082) must heal instead of pinning camp day to 1 forever.
	dock.restore_environment({"camp_environment": {"developer": true, "origin": -1475082}, "camp_clock_offset": 0.0})
	dock.set_game_clock(69.4 * CalendarForTest.CYCLE)
	check.call(dock.calendar.origin == 0 and dock.conditions.day == 70, "legacy negative epoch origin heals automatically instead of sticking on Day 1 forever")


func _test_topbar_redesign_and_popovers(dock: Control, check: Callable) -> void:
	dock.size = Vector2(1280, 160)
	dock.set_headquarters_level(2)
	dock.present_resources({"gold": 160, "wood": 25, "iron": 63, "hide": 0, "dust": 1, "ash": 68, "amber": 0, "metals": 0, "metal_cap": 3})
	dock.arrange()

	# 1. Pure frameless sky-ink at rest (zero grey/brown boxes on Lv crest and center tabs; no extra 资材 button)
	var lv_node: Control = dock.get_node("CampBadge/Level")
	check.call(lv_node._sky_crest.get_theme_stylebox("panel") is StyleBoxEmpty, "topbar: sky Lv crest uses frameless sky-ink without brown box at rest")
	check.call(dock.get_node_or_null("MaterialsMenuButton") == null, "topbar: extra 资材 button is eliminated in favor of clicking Gold/Wood directly")
	for tab in [dock.nav.bag, dock.nav.codex, dock.nav.expedition]:
		check.call(tab.alignment == HORIZONTAL_ALIGNMENT_LEFT and tab.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT, "topbar: center tab aligns icon and text together tightly (%s)" % tab.name)
		var sb: StyleBox = tab.get_theme_stylebox("normal")
		check.call(sb is StyleBoxEmpty and sb.content_margin_left >= 6.0 and is_equal_approx(tab.position.y, 4.0) and is_equal_approx(tab.size.y, 24.0), "topbar: center tab centers tightly on cy=16 optical baseline (%s)" % tab.name)

	var tab_font_size: int = dock.nav.codex.get_theme_font_size("font_size")
	var caption_text := ""
	var caption_width := 0.0
	for glyph: Label in dock._expedition_caption._letters:
		check.call(glyph.get_theme_font_size("font_size") == tab_font_size, "topbar: expedition glyphs use the same size as the other tabs")
		caption_text += glyph.text
		caption_width += glyph.get_minimum_size().x
	check.call(dock.nav.expedition.size.x >= 100 and not caption_text.is_empty() and caption_text == dock.nav.expedition.text
		and is_equal_approx(dock._expedition_caption.size.x, caption_width)
		and dock.nav.expedition.get_global_rect().encloses(dock._expedition_caption.get_global_rect()),
		"topbar: the expedition map has a stable full caption inside the original button")

	# 2. Right system zone pruned cleanly to 2 legible full-color 16x16 glyphs (compact + settings menu)
	check.call(dock.refs.compact_dock.visible and is_instance_valid(dock._system_menu_btn) and dock._system_menu_btn.visible, "topbar: right system strip displays exactly 2 primary utility glyphs")
	check.call(not dock.refs.hide_dock.visible and not dock.nav.settings.visible and not dock.refs.quit.visible and not dock.refs.save.visible, "topbar: secondary system actions fold cleanly inside the system menu")
	check.call(dock.refs.hide_dock.position.y < 32.0 and dock.refs.hide_dock.position.x > dock.refs.gold.position.x, "topbar: legacy hidden utility actions remain anchored in top-right header for smoke contract")
	check.call(dock.refs.compact_dock.modulate.a >= 0.85 and dock._system_menu_btn.modulate.a >= 0.85, "topbar: pruned right utility glyphs remain clearly legible at rest (alpha >= 0.85)")

	# 3. Seamless boxless 2-row sky canopy extension (zero detached dark boxes, unified warm-white sky ink & translucent festival veil)
	for ribbon in [dock._materials_popup, dock._system_popup]:
		check.call(ribbon is PanelContainer and ribbon.get_theme_stylebox("panel") is StyleBoxEmpty, "topbar: second-row extension uses pure boxless sky-ink directly over the deepening sky canopy")
	check.call(dock.refs.gold.get_theme_color("font_color").is_equal_approx(Color("f6efe0")) and dock.refs.wood.get_theme_color("font_color").is_equal_approx(Color("f6efe0")), "topbar: Gold and Wood numerals share unified warm-white sky-ink color")
	check.call(dock._materials_rows.iron.amount.get_theme_color("font_color").is_equal_approx(Color("f6efe0")), "topbar: stocked materials ribbon numbers use unified warm-white sky ink")
	check.call(dock._occasion_pill_style.border_width_top == 0 and dock._occasion_pill_style.bg_color.a <= 0.30, "topbar: festival badge blends gently into sky with borderless translucent veil")

	# 4. Hover-unfurl downward extension directly beneath Row 1 (y=28, h=26) deepening the sky canopy with mutual exclusivity
	dock._open_materials_ribbon()
	check.call(dock._materials_popup.visible and not dock._system_popup.visible and dock._canopy_expand > 0.99 and is_equal_approx(dock._materials_popup.position.y, dock.RIBBON_Y) and is_equal_approx(dock._materials_popup.size.y, dock.RIBBON_HEIGHT), "topbar: hovering Gold/Wood seamlessly unfolds Row 2 materials directly beneath Row 1")
	check.call(dock._materials_popup.position.x >= 8.0 and dock._materials_popup.position.x + dock._materials_popup.size.x <= dock.size.x - 8.0, "topbar: materials row stays cleanly inside dock horizontal bounds")
	dock._open_system_ribbon()
	check.call(dock._system_popup.visible and not dock._materials_popup.visible and dock._canopy_expand > 0.99 and is_equal_approx(dock._system_popup.position.y, dock.RIBBON_Y) and is_equal_approx(dock._system_popup.size.y, dock.RIBBON_HEIGHT), "topbar: hovering settings seamlessly unfolds Row 2 system actions and replaces materials row")
	check.call(dock._system_popup.position.x >= 8.0 and dock._system_popup.position.x + dock._system_popup.size.x <= dock.size.x - 8.0, "topbar: system row stays cleanly inside dock horizontal bounds")
	dock.close_ribbons()
	check.call(not dock._materials_popup.visible and not dock._system_popup.visible and dock._canopy_expand < 0.01, "topbar: leaving hover zone folds Row 2 and restores single-row sky canopy")

	var ribbons = dock._topbar_ribbons
	var expedition_row: Control = ribbons.expedition_ribbon
	dock.set_expedition_team_status(0, {"stage_name": "第九关", "progress": 0.42})
	dock.nav.expedition.mouse_entered.emit()
	check.call(ribbons._team_rows.size() == 1, "topbar: one expedition ribbon for the active preset")
	var squad: Dictionary = ribbons._team_rows[0]
	await dock.get_tree().process_frame
	var caption_x: float = dock.global_position.x + dock._expedition_caption.right_edge()
	check.call(expedition_row.visible and expedition_row.get_theme_stylebox("panel") is StyleBoxEmpty
		and expedition_row.position.y == dock.RIBBON_Y
		and absf(squad.caption.get_global_rect().end.x - caption_x) <= 1.0,
		"topbar: expedition unfolds the shared ribbon below the button and aligns with its caption")
	check.call(dock.expedition_active and not dock.expedition_failed and squad.caption.text == "第九关"
		and squad.pie.visible and is_equal_approx(squad.pie.fraction, 0.42), "topbar: active stage and progress")
	dock.set_expedition_team_status(0, {"settlement": {"won": false}})
	check.call(dock.expedition_failed and squad.caption.text == "战败" and not squad.pie.visible,
		"topbar: defeat replaces the progress pie")
	dock.set_expedition_team_status(0, {"stage_name": "第十七关", "progress": 0.63})
	await dock.get_tree().process_frame
	check.call(not dock.expedition_failed and squad.pie.visible
		and absf(squad.caption.get_global_rect().end.x - caption_x) <= 1.0,
		"topbar: the final status text stays aligned when its progress pie appears")
	dock._open_materials_ribbon()
	check.call(dock._materials_popup.visible and not expedition_row.visible,
		"topbar: opening materials folds the expedition ribbon")
	dock.set_expedition_team_status(0, {})
	dock.close_ribbons()
	check.call(not dock.expedition_active and not dock.expedition_failed and squad.caption.text == "闲置",
		"topbar: clearing the active snapshot restores idle")

	# 5. Narrow 800px + active festival zero-overlap contract across all 3 top-bar zones
	dock.set_occasion_override("new_year", "")
	for w in [800.0, 1280.0]:
		dock.size = Vector2(w, 160.0)
		dock.arrange()
		var left_end: float = dock._almanac_plaque_rect.end.x
		var center_left: float = dock.nav.bag.position.x
		var center_right: float = dock.nav.expedition.position.x + dock.nav.expedition.size.x
		var right_start: float = dock._resource_strip_rect.position.x
		var util_left: float = dock._utility_strip_rect.position.x
		check.call(left_end <= center_left and center_right <= right_start and dock._resource_strip_rect.end.x <= util_left, "topbar: zero overlap across all 3 top-bar zones at width %d with live festival" % int(w))
	dock.set_occasion_override("", "")
	dock.size = Vector2(1280, 160)
	dock.arrange()

	# 6. Main UI Overhaul contracts: unified reminders, resting cues, material focus jump, 1-click mute, hover whispers, NPC 6.0 highlights
	var focus_hits: Array[String] = []
	dock.storehouse_focus_requested.connect(func(mat_id: String): focus_hits.append(mat_id))
	var iron_btn: Button = dock._materials_rows.iron.button
	dock._open_materials_ribbon()
	iron_btn.pressed.emit()
	check.call(focus_hits == ["iron"] and not dock._materials_popup.visible, "topbar: clicking a material in MaterialsRibbon closes ribbon and emits storehouse_focus_requested(mat_id)")

	var mute_toggles := [0]
	dock.mute_toggle_requested.connect(func(): mute_toggles[0] += 1)
	dock._open_system_ribbon()
	check.call(is_instance_valid(ribbons.system_mute_btn) and ribbons.system_mute_btn.visible, "topbar: SystemRibbon exposes one-click master mute toggle")
	var initial_mute_label: String = ribbons.system_mute_btn.text
	ribbons.system_mute_btn.pressed.emit()
	dock.set_master_muted(true)
	check.call(mute_toggles[0] == 1 and ribbons.system_mute_btn.text != initial_mute_label, "topbar: clicking SystemRibbon mute emits mute_toggle_requested and updates caption when muted")
	dock.set_master_muted(false)

	var ritual_jumps := [0]
	dock.festival_ritual_jump_requested.connect(func(): ritual_jumps[0] += 1)
	dock.set_occasion_override("new_year", "")
	dock.set_dock_status_hints({
		"upgrade_ready": false,
		"neighbor_ready": true,
		"achievement_ready": true,
		"bag_unseen": true,
		"ritual_ready": true,
		"mithril_full": true,
		"birthday_ids": ["tea_lady_oishi"],
		"story_ids": ["smith_genzo"],
		"spouse_id": "tea_lady_oishi",
	})
	check.call(dock._bag_unseen and dock._ritual_ready and dock._materials_mithril_full, "topbar: set_dock_status_hints syncs bag_unseen, ritual_ready, and mithril_full resting cues")
	check.call(dock._occasion_pill.mouse_filter == Control.MOUSE_FILTER_STOP, "topbar: active festival pill becomes clickable when ritual_ready")
	check.call(dock.villagers.birthday_npc_ids == ["tea_lady_oishi"] and dock.villagers.story_npc_ids == ["smith_genzo"] and dock.villagers.spouse_npc_id == "tea_lady_oishi", "villagers: set_dock_status_hints forwards NPC 6.0 birthday/story/spouse highlights")
	dock.set_expedition_team_status(0, {"stage_name": "第五关", "progress": 0.65})
	check.call(is_equal_approx(dock._expedition_progress, 0.65), "topbar: active expedition updates resting progress hairline fraction")
	dock.set_expedition_team_status(0, {})

	dock.set_facility_whispers({"roster": "队员 3/6", "forge": "可强化 2 件", "camp": "+240 金币/时", "achievements": "2 项功绩待领", "pvp": "道场 5 胜"})
	for fkey in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fbtn: Control = dock.nav[fkey]
		check.call(not String(fbtn.hover_whisper).is_empty() and fbtn.tooltip_text.is_empty(), "facility: %s shows custom hover_whisper without native tooltip_text" % fkey)
	dock.set_occasion_override("", "")
	dock.set_dock_status_hints({"upgrade_ready": false, "neighbor_ready": false, "achievement_ready": false, "bag_unseen": false, "ritual_ready": false, "mithril_full": false, "birthday_ids": [], "story_ids": [], "spouse_id": ""})

	# 7. Next-Phase Main UI: CampForageLayer pond & tree interactions, Zen mode, ambient-only toggle, expedition micro-pulse
	check.call(is_instance_valid(dock.forage_layer) and dock.forage_layer.pond_rect.has_area(),
		"forage ui: CampForageLayer mounts stone brook pond between Roster and Forge")
	var pond_rect: Rect2 = dock.forage_layer.pond_rect
	var forge_body: Control = dock.get_node("Forge/Forge")
	var forge_vis: Rect2 = forge_body.get_meta("camp_visible_rect", Rect2(Vector2.ZERO, forge_body.size))
	var forge_world_left: float = forge_body.global_position.x + forge_vis.position.x - dock.forage_layer.global_position.x
	check.call(pond_rect.end.x <= forge_world_left + 2.0,
		"forage ui: brook pond clears Forge architecture cleanly with zero overlap")

	var forage_events: Array[String] = []
	dock.forage_requested.connect(func(act: String, _pl: String): forage_events.append(act))
	var pond_center: Vector2 = pond_rect.get_center()
	dock.forage_layer.handle_click(pond_center, false, dock)
	check.call(dock.forage_layer.fish_state == dock.forage_layer.FishState.CASTING,
		"forage ui: clicking brook pond casts the bamboo fishing rod")
	dock.forage_layer.fish_state = dock.forage_layer.FishState.BITING
	dock.forage_layer.fish_timer = 2.0
	dock.forage_layer.handle_click(pond_center, false, dock)
	check.call(dock.forage_layer.fish_state == dock.forage_layer.FishState.REELING and forage_events.has("forage_fish"),
		"forage ui: clicking biting pond reels in catch and emits forage_fish")
	dock.forage_layer.fish_state = dock.forage_layer.FishState.IDLE
	dock.forage_layer.handle_click(pond_center, true, dock)
	check.call(dock.forage_layer.auto_casts_left == 3,
		"forage ui: right-clicking pond enables 3-cast auto chain")
	dock.forage_layer.auto_casts_left = 0
	dock.forage_layer.fish_state = dock.forage_layer.FishState.IDLE

	check.call(dock.forage_layer.tree_rects.size() == 4,
		"forage ui: all 4 seasonal pixel trees register clickable forage hit rects")
	if dock.forage_layer.tree_rects.has("CherryTree01"):
		var tree_pt: Vector2 = (dock.forage_layer.tree_rects["CherryTree01"] as Rect2).get_center()
		for click in 16:
			dock.forage_layer.handle_click(tree_pt, false, dock)
		check.call(forage_events.count("forage_chop") == 16,
			"forage ui: every rapid click on CherryTree01 emits a chop without waiting")
		# 砍树文字条整合：悬停与砍树反馈共用树旁同一条文字条，不再另起浮字条
		var prev_snap: Dictionary = dock.forage_layer._forage_snap
		dock.forage_layer.clear_hover()
		dock.forage_layer._floats.clear()
		dock.forage_layer._chop_fx_time = 0.0
		dock.forage_layer.set_forage_snapshot({"wood_count": 2, "wood_total": 5, "game_left": 8, "real_left": 119})
		dock.forage_layer.update_hover(tree_pt)
		var hint_cap: Dictionary = dock.forage_layer.tree_caption("CherryTree01")
		var hint_text := String(hint_cap.get("text", ""))
		check.call(hint_text.contains("摇林拾薪") and hint_text.contains("林珍 2/5") and hint_text.contains("游戏日余 8") and hint_text.contains("今日余 119"),
			"forage ui: tree hover caption merges 摇林拾薪, 林珍 and daily chop headroom into one bar (got '%s')" % hint_text)
		dock.forage_layer.show_action_feedback({"kind": "chop", "tree": "cherry", "wood": 3, "game_left": 8, "real_left": 119})
		var chop_cap: Dictionary = dock.forage_layer.tree_caption("CherryTree01")
		var chop_text := String(chop_cap.get("text", ""))
		check.call(dock.forage_layer._floats.is_empty() and chop_text.contains("摇林拾薪") and chop_text.contains("+3") and chop_text.contains("林珍 2/5") and chop_text.contains("游戏日余 8") and chop_text.contains("今日余 119"),
			"forage ui: chop feedback reuses the same tree caption bar instead of pushing a second float (got '%s')" % chop_text)
		dock.forage_layer.clear_hover()
		dock.forage_layer._chop_fx_time = 0.0
		dock.forage_layer._chop_fx_tree = ""
		dock.forage_layer.set_forage_snapshot(prev_snap)

	var amb_hits := [0]
	var zen_hits := [0]
	dock.ambient_only_toggle_requested.connect(func(): amb_hits[0] += 1)
	dock.zen_mode_toggle_requested.connect(func(): zen_hits[0] += 1)
	dock._open_system_ribbon()
	check.call(is_instance_valid(ribbons.system_ambient_btn) and is_instance_valid(ribbons.system_zen_btn),
		"topbar: SystemRibbon exposes ambient-only (仅雨火) and Zen mode (隐字) toggles")
	ribbons.system_ambient_btn.pressed.emit()
	ribbons.system_zen_btn.pressed.emit()
	check.call(amb_hits[0] == 1 and zen_hits[0] == 1,
		"topbar: clicking ambient-only and Zen toggles emits respective signals")
	dock.set_zen_mode(true)
	check.call(dock.zen_mode and bool(dock.nav.forge.hover_only_plaque),
		"topbar: Zen mode switches facility plaques to hover-only pure landscape view")
	dock.set_zen_mode(false)
	dock.show_expedition_pulse("甲队破第九关")
	check.call(dock._expedition_pulse_text == "甲队破第九关",
		"topbar: show_expedition_pulse sets non-intrusive expedition victory micro-pulse")
	dock._expedition_pulse_text = ""
	dock._expedition_pulse_alpha = 0.0

	# 8. Top-Bar Companion Badge, CompanionRibbon, 800px/1280px zero overlap, FishIcons & spouse pond linkage
	check.call(is_instance_valid(dock.companion_badge) and not dock.companion_badge.visible,
		"companion ui: badge stays hidden when no neighbor reaches bond_level >= 3")
	dock.set_companion_state({
		"npc_id": "innkeeper_osuzu",
		"npc_name": "铃子",
		"is_spouse": true,
		"spouse_gift_ready": true,
		"bond_level": 5,
		"has_gift_fish": true,
		"best_fish_id": "kohaku_koi",
	})
	for w in [800.0, 1280.0]:
		dock.size = Vector2(w, 160.0)
		dock.arrange()
		var alm_right: float = dock._almanac_plaque_rect.end.x
		var bag_left: float = dock.nav.bag.position.x
		var cb_rect := Rect2(dock.companion_badge.position, dock.companion_badge.size)
		check.call(dock.companion_badge.visible and cb_rect.position.x >= alm_right and cb_rect.end.x <= bag_left,
			"companion ui: top-bar badge integrates cleanly into top-left living zone with zero overlap at width %d" % int(w))
		if int(w) == 800:
			check.call(bool(dock.companion_badge.compact_only), "companion ui: collapses to frameless 16x16 pixel avatar at 800px narrow width")
		else:
			check.call(not bool(dock.companion_badge.compact_only), "companion ui: displays frameless avatar + name on 1280px desktop width")
	var comp_verbs: Array[String] = []
	dock.companion_action_requested.connect(func(verb: String, _nid: String): comp_verbs.append(verb))
	ribbons.open_companion()
	check.call(ribbons.is_companion_open() and not ribbons.is_materials_open() and not ribbons.is_system_open(),
		"companion ui: CompanionRibbon opens exclusively in topbar 2nd sky row")
	check.call(ribbons._companion_gift_fish_btn.visible and ribbons._companion_spouse_gift_btn.visible,
		"companion ui: CompanionRibbon shows gift_fish and spouse_gift when ready")
	ribbons._companion_spouse_gift_btn.pressed.emit()
	check.call(comp_verbs == ["spouse_gift"] and not ribbons.is_companion_open(),
		"companion ui: clicking CompanionRibbon action emits companion_action_requested and folds ribbon")
	dock.trigger_companion_whisper("fish", "樱花鳟")
	check.call(not String(dock.companion_badge._whisper_text).is_empty(),
		"companion ui: highlight whisper displays spouse-specific text on rare fish catch")

	# Spouse pond companionship linkage when married
	dock.villagers.set_npc_highlights([], [], "innkeeper_osuzu")
	dock.forage_layer.handle_click(dock.forage_layer.pond_rect.get_center(), false, dock)
	check.call(bool(dock.villagers.fishing_companion_active),
		"companion ui: casting at brook pond calls married spouse over to accompany fishing")
	dock.forage_layer.fish_state = dock.forage_layer.FishState.IDLE
	dock.forage_layer.fishing_state_changed.emit(false)
	dock.set_companion_state({})
	dock.villagers.set_npc_highlights([], [], "")

	# Verify all 28 fish species resolve crisp 32x32 textures through ItemIcons
	var forage_contract = preload("res://scripts/contracts/camp_forage_contract.gd")
	var all_icons_ok := true
	for frow in forage_contract.fish_pool():
		var fid := "fish_" + String((frow as Dictionary).id)
		var ftex := ItemIcons.texture(fid)
		if not ItemIcons.has_icon(fid) or ftex == null or ftex.get_width() != 32:
			all_icons_ok = false
			break
	check.call(all_icons_ok, "fish icons: all 28 species generate valid 32x32 pixel textures via ItemIcons")

	# 9. Batch E regressions: #37 facility hit-testing, #47 zen/motion/living_fx hibernation, #70 plaque restore,
	#    #74 coffer wood float amount, #75 villagers close_friend_ids, #80 wind_chime_rect clear, #94 bond privacy.
	dock.size = Vector2(1280.0, 160.0)
	dock.arrange()
	# #37: pond, trees, open sky/road must NOT be intercepted by full-height facility buttons; building art & plaque DO hit.
	var pond_in_dock: Vector2 = dock.forage_layer.position + dock.forage_layer.pond_rect.get_center()
	var pond_blocked := false
	for fkey in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fbtn: Button = dock.nav[fkey]
		if bool(fbtn._has_point(pond_in_dock - fbtn.position)):
			pond_blocked = true
	check.call(not pond_blocked, "facility hit #37: brook pond center passes through facility buttons to CampDock")
	var tree_blocked := false
	for tname in dock.forage_layer.tree_rects:
		var t_dock: Vector2 = dock.forage_layer.position + (dock.forage_layer.tree_rects[tname] as Rect2).get_center()
		for fkey in ["roster", "forge", "camp", "achievements", "pvp"]:
			var fbtn: Button = dock.nav[fkey]
			if bool(fbtn._has_point(t_dock - fbtn.position)):
				tree_blocked = true
	check.call(not tree_blocked, "facility hit #37: all 4 seasonal trees pass through facility buttons to CampDock")
	var forge_btn: Button = dock.nav.forge
	var forge_pieces: Array[Rect2] = forge_btn.piece_rects()
	var forge_art_hit: bool = not forge_pieces.is_empty() and bool(forge_btn._has_point(forge_pieces[0].get_center()))
	var forge_plaque: Control = forge_btn.get("plaque_node") as Control
	var forge_plaque_hit: bool = forge_plaque != null and bool(forge_btn._has_point(forge_plaque.get_rect().get_center()))
	check.call(forge_art_hit and forge_plaque_hit, "facility hit #37: visible building art and plaque still hit their facility button")
	# Dispatch mouse click directly via CampDock._gui_input at pond center
	dock.forage_layer.fish_state = dock.forage_layer.FishState.IDLE
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	click_ev.position = pond_in_dock
	dock._gui_input(click_ev)
	check.call(dock.forage_layer.fish_state == dock.forage_layer.FishState.CASTING,
		"facility hit #37: CampDock._gui_input at pond center casts fishing rod")
	dock.forage_layer.fish_state = dock.forage_layer.FishState.IDLE

	# #70 & #47: Zen mode plaque restore, topbar mouse_filter, mouse_exited reset, utility 0.26 dim
	dock.set_zen_mode(true)
	var zen_plaques_hidden := true
	for fkey in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fbtn: Button = dock.nav[fkey]
		if fbtn.plaque_node != null and fbtn.plaque_node.visible:
			zen_plaques_hidden = false
	check.call(zen_plaques_hidden and dock.nav.bag.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and is_equal_approx(dock._system_menu_btn.modulate.a, 0.26),
		"zen mode #47/#70: enables hover-only plaques, sets hidden topbar to MOUSE_FILTER_IGNORE, and dims utility to 0.26")
	# Hovering dock body in zen mode must keep utility alpha at 0.26
	dock._dock_hovered = true
	dock._sync_utility_visibility(true)
	check.call(is_equal_approx(dock._system_menu_btn.modulate.a, 0.26),
		"zen mode #47: dock hover does not overwrite 0.26 utility dim alpha while topbar is hidden")
	# Moving into topbar reveals chrome and restores MOUSE_FILTER_STOP
	var top_motion := InputEventMouseMotion.new()
	top_motion.position = Vector2(dock.nav.bag.position.x + 8.0, 12.0)
	dock._gui_input(top_motion)
	check.call(dock._zen_top_reveal and dock.nav.bag.mouse_filter == Control.MOUSE_FILTER_STOP
		and is_equal_approx(dock.nav.bag.modulate.a, 1.0),
		"zen mode #47: moving mouse into topbar reveals controls and restores MOUSE_FILTER_STOP")
	# Leaving dock resets _zen_top_reveal
	dock.mouse_exited.emit()
	check.call(not dock._zen_top_reveal and dock.nav.bag.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"zen mode #47: mouse_exited resets _zen_top_reveal and re-hides topbar")
	dock.set_zen_mode(false)
	var zen_plaques_restored := true
	for fkey in ["roster", "forge", "camp", "achievements", "pvp"]:
		var fbtn: Button = dock.nav[fkey]
		if fbtn.plaque_node != null and not fbtn.plaque_node.visible:
			zen_plaques_restored = false
	check.call(zen_plaques_restored and dock.nav.bag.mouse_filter == Control.MOUSE_FILTER_STOP,
		"zen mode #70: turning Zen mode off restores plaque_node.visible on all 5 facilities")

	# #47: reduced motion propagates to forage_layer & companion_badge, and living_fx hibernates when hidden
	dock.set_companion_state({"npc_id": "innkeeper_osuzu", "npc_name": "铃子", "is_spouse": true, "spouse_gift_ready": true, "bond_level": 5})
	dock.set_motion_enabled(false)
	check.call(not bool(dock.forage_layer.motion_enabled) and not dock.forage_layer.is_processing()
		and not bool(dock.companion_badge.motion_enabled) and not dock.companion_badge.is_processing(),
		"motion #47: set_motion_enabled(false) propagates to forage_layer and companion_badge and halts idle _process")
	dock.set_motion_enabled(true)
	dock.living_fx._critters.clear()
	dock.living_fx._critters.append({"kind": "butterfly", "pos": Vector2(100.0, 80.0), "dir": 1.0, "phase": 0.0, "speed": 14.0})
	dock.living_fx.set_process(true)
	dock.living_fx.visible = false
	check.call(not dock.living_fx.is_processing(),
		"living_fx #47: hiding CampLivingFx stops _process even when _critters is non-empty")
	dock.living_fx._critters.clear()
	dock.living_fx.visible = true
	dock.set_companion_state({})

	# #74 & #94: coffer float shows exact wood amount, gift_fish & feed_cat floats hide bond point numbers
	dock.forage_layer._floats.clear()
	dock.forage_layer.show_action_feedback({"kind": "coffer", "mat_id": "wood", "mat_amount": 4, "gold": 15})
	var coffer_txt := String((dock.forage_layer._floats[-1] as Dictionary).get("text", ""))
	check.call(coffer_txt.contains("木材 +4") and not coffer_txt.contains("木材 +1"),
		"forage float #74: coffer wood float displays real wood amount (+4) instead of hardcoded +1 (got '%s')" % coffer_txt)
	dock.forage_layer._floats.clear()
	dock.forage_layer.show_action_feedback({"kind": "gift_fish", "fish_name": "溪鲫", "npc_name": "源藏", "bond_gain": 8})
	var gift_txt := String((dock.forage_layer._floats[-1] as Dictionary).get("text", ""))
	dock.forage_layer.show_action_feedback({"kind": "feed_cat", "bond_gain": 5, "first_today": true})
	var cat_txt := String((dock.forage_layer._floats[-1] as Dictionary).get("text", ""))
	check.call(not gift_txt.contains("+") and not gift_txt.contains("8")
		and not cat_txt.contains("+") and not cat_txt.contains("5"),
		"bond privacy #94: gift_fish and feed_cat floats hide numeric bond points (got '%s' / '%s')" % [gift_txt, cat_txt])
	dock.forage_layer._floats.clear()

	# #75: CampVillagersSim reads info.bond_level (not info.level) to populate close_friend_ids
	dock.villagers.sync_npc_status_from_snapshot({
		"camp_npcs": {
			"wish_ids": [],
			"spouse_id": "",
			"by_id": {
				"blacksmith_genzo": {"unlocked": true, "bond_level": 4, "greeted_today": true},
				"innkeeper_osuzu": {"unlocked": true, "bond_level": 2, "greeted_today": true},
			},
		},
	})
	check.call(dock.villagers.close_friend_ids.has("blacksmith_genzo") and not dock.villagers.close_friend_ids.has("innkeeper_osuzu"),
		"villagers #75: sync_npc_status_from_snapshot populates close_friend_ids from bond_level >= 3")

	# #80: wind_chime_rect clears when season/term changes, festival overrides, or decor_enabled turns false
	var chime_cues: Array[String] = []
	dock.scenery_audio_requested.connect(func(k: String):
		if k == "wind_chime":
			chime_cues.append(k))
	dock.building_fx.decor_enabled = true
	dock.building_fx.set_occasion("", "", "wind_chime")
	var chime_rect_on: Rect2 = dock.building_fx.wind_chime_rect
	check.call(chime_rect_on.has_area(), "wind chime #80: sets wind_chime_rect when term_decor == 'wind_chime'")
	dock.building_fx.set_occasion("summer_matsuri", "", "wind_chime")
	check.call(not dock.building_fx.wind_chime_rect.has_area(), "wind chime #80: festival override clears wind_chime_rect")
	dock.building_fx.set_occasion("", "", "wind_chime")
	dock.building_fx.decor_enabled = false
	check.call(not dock.building_fx.wind_chime_rect.has_area(), "wind chime #80: disabling decor_enabled clears wind_chime_rect")
	dock.building_fx.decor_enabled = true
	dock.building_fx.set_occasion("", "", "persimmon")
	check.call(not dock.building_fx.wind_chime_rect.has_area(), "wind chime #80: changing solar term clears wind_chime_rect")
	chime_cues.clear()
	dock.brush_scenery_at(dock.building_fx.position + chime_rect_on.get_center(), true)
	check.call(chime_cues.is_empty(), "wind chime #80: brushing former chime position after clearing does not emit wind_chime audio")

	# #59.4: MaterialsRibbon zero-stock items remain clearly legible over daylight sky/roofs while keeping StyleBoxEmpty
	dock._topbar_ribbons.update_material_row("amber", "0", 0)
	var zero_row: Dictionary = dock._materials_rows.amber
	var zero_ink: Color = (zero_row.amount as Label).get_theme_color("font_color")
	var zero_icon_a: float = (zero_row.icon as TextureRect).modulate.a
	dock._open_materials_ribbon()
	var active_rib_rect: Rect2 = dock._topbar_ribbons.active_ribbon_rect()
	check.call(zero_ink.a >= 0.70 and zero_icon_a >= 0.70 and active_rib_rect.has_area() and dock._materials_popup.get_theme_stylebox("panel") is StyleBoxEmpty,
		"topbar #59: MaterialsRibbon zero-stock rows maintain legible contrast (ink_a=%.2f, icon_a=%.2f) with boxless canopy cushion" % [zero_ink.a, zero_icon_a])
	dock.close_ribbons()
