extends SceneTree
## Automated unit tests for core architectural services:
## AppServices, AppEventBus, AudioService + 5-bus AudioBusLayout,
## InputActions + InputRouter Esc stack, PageContract + PageRegistry, and ActionRegistry.

const SaveStore = preload("res://scripts/services/save_store.gd")
const Forge = preload("res://scripts/models/workshop/forge_workshop.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const ExpeditionProvider = preload("res://scripts/models/expedition/expedition_provider.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const Modifiers = preload("res://scripts/models/modifier_pipeline.gd")
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const GameplayCatalog = preload("res://scripts/models/gameplay_catalog.gd")
const ExpeditionCatalog = preload("res://scripts/models/expedition/expedition_catalog.gd")
const Model = preload("res://scripts/models/game_model.gd")
const Framework = preload("res://tests/test_framework.gd")
const Controller = preload("res://scripts/controllers/game_controller.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const PresentationCaches = preload("res://scripts/views/shared/rendering/presentation_caches.gd")
const Preferences = preload("res://scripts/services/preferences_store.gd")
const UiAudio = preload("res://scripts/views/shared/audio/ui_audio.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const ResourceTooltip = preload("res://scripts/views/shared/widgets/resource_tooltip.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIMotion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const WindowShadow = preload("res://scripts/views/shared/shell/window_shadow.gd")
const BoardArtRenderer = preload("res://scripts/battle_art/board_art_renderer.gd")

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_app_services_scoping()
	_test_audio_service_and_buses()
	_test_input_actions_and_router()
	_test_page_registry_and_event_bus()
	_test_session_switch()
	await _test_remembered_login()
	_test_background_save()
	_test_cloud_autosave_order()
	_test_controller_environment_bus()
	_test_presentation_cache_lifetime()
	_test_action_registry_and_model_compat()
	_test_expedition_catalog()
	_test_modifier_and_reward_pipeline()
	_test_historical_save_fixtures()
	_test_corrupt_and_boundary_saves()
	_test_save_write_protection()
	_test_daily_production_retention()
	_test_production_clock_lifetime()
	_test_production_clock_disk_roundtrip()
	_test_warm_runtime_paths()
	_test_snapshot_projections()
	_test_snapshot_revisions()
	_test_resource_projections()
	_test_notification_service_and_logger()
	_test_logging_2_0()
	_test_gameplay_diagnostic_bundle()
	_test_engineering_primitives_and_hygiene()
	_test_copy_term_references()
	print("CORE_SERVICES_TEST_COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _test_copy_term_references() -> void:
	var gold := Glossary.resource_name("gold")
	check(CopyCatalog.action_reason(&"resource.gold_shortfall", [4]) == "还差 4 " + gold,
		"copy terms resolve before numeric formatting")
	check(CopyCatalog.item_desc("sandglass").contains(gold),
		"item description uses the glossary resource name")
	var template := "[[term:ITEMS/timber_bundle]] {count} [[term:RESOURCES/wood]]"
	check(Glossary.resolve_copy(template).format({"count": 2}) == "%s 2 %s" % [
		Glossary.ITEMS["timber_bundle"], Glossary.resource_name("wood")],
		"copy term IDs compose with named parameters")
	var nested: Variant = Glossary.resolve_copy_data([{"value": "[[term:TEAM_NAMES/0]]", "n": 2}])
	check(nested[0].value == Glossary.TEAM_NAMES[0] and nested[0].n == 2,
		"nested copy expands terms and preserves non-text data")

	var icon_line := "奖励 [[icon:gold]] 5 + [[icon:wood]] 2"
	check(Glossary.resolve_copy(icon_line) == "奖励 %s 5 + %s 2" % [gold, Glossary.resource_name("wood")],
		"inline resource icons fall back to names in ordinary labels")
	var rich := ResourceText.new()
	root.add_child(rich)
	rich.set_description(icon_line)
	check(rich.get_parsed_text().begins_with("奖励 ") and rich.get_parsed_text().replace(UI.Typography.KEEP_TOGETHER, "").ends_with(" 2")
		and not rich.get_parsed_text().contains("[[icon:") and rich.tooltip_text.is_empty(),
		"rich descriptions render inline resource icons without a hover popup")
	rich.free()

	var button := Button.new()
	root.add_child(button)
	ResourceTooltip.set_shortages(button, {"gold": 75, "wood": 2, "iron": 0, "unknown": 3})
	var hover = button.call("_make_custom_tooltip", button.tooltip_text)
	check(button.tooltip_text == "还差 75 %s\n还差 2 %s" % [gold, Glossary.resource_name("wood")]
		and hover != null and hover.get_parsed_text().contains("75") and hover.get_parsed_text().contains(gold) and hover.source_text.contains("[[icon:wood]]"),
		"only positive shortages for known resources are rendered")
	if hover != null:
		root.add_child(hover)
		check(is_equal_approx(hover.get_combined_minimum_size().x, hover.get_content_width()),
			"shortage tooltip fits its longest rendered line with inline icons")
		hover.free()
	ResourceTooltip.set_shortages(button, {"gold": 0, "wood": -1})
	check(button.tooltip_text.is_empty() and button.call("_make_custom_tooltip", "") == null,
		"removing resource tooltip text clears its previous icon markup")
	button.free()


func _test_app_services_scoping() -> void:
	var host := Node.new()
	var child := Node.new()
	var leaf := Node.new()
	host.add_child(child)
	child.add_child(leaf)
	root.add_child(host)

	var svc := AppServices.new()
	AppServices.install(host, svc)
	check(AppServices.of(leaf) == svc, "AppServices.of(leaf) resolves ancestor container without Autoloads")
	check(AppServices.of(host) == svc, "AppServices.of(host) resolves self")

	var isolated := Node.new()
	root.add_child(isolated)
	check(AppServices.of(isolated) == null, "isolated node without scope returns null")

	var scoped := AppServices.new()
	AppServices.push_test_scope(scoped)
	check(AppServices.of(isolated) == scoped, "push_test_scope provides isolated test fallback")
	check(AppServices.of(leaf) == svc, "ancestor-installed AppServices takes priority over test scope")
	AppServices.pop_test_scope()
	check(AppServices.of(isolated) == null, "pop_test_scope cleanly restores null")

	AppServices.uninstall(host)
	check(AppServices.of(leaf) == null, "uninstall removes metadata cleanly")
	svc.dispose()
	scoped.dispose()
	host.free()
	isolated.free()


func _test_audio_service_and_buses() -> void:
	var svc := AppServices.new()
	for bus_name in AudioService.ALL_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		check(idx >= 0, "AudioBusLayout bus exists: " + String(bus_name))
		if bus_name != AudioService.BUS_MASTER and idx >= 0:
			check(AudioServer.get_bus_send(idx) == AudioService.BUS_MASTER, "bus routes to Master: " + String(bus_name))

	var ua := UiAudio.new()
	root.add_child(ua)
	svc.audio.bind_backends(ua)

	svc.audio.apply_preferences({
		"master_volume": 80,
		"ui_volume": 65,
		"sfx_volume": 75,
		"ambient_volume": 50,
		"bgm_volume": 40,
		"ui_sfx_enabled": true,
		"ambient_audio_enabled": true,
	})
	var exported := svc.audio.export_preferences()
	check(exported.master_volume == 80 and exported.ui_volume == 65 and exported.sfx_volume == 75 and exported.ambient_volume == 50 and exported.bgm_volume == 40, "AudioService applies and exports 5-bus volumes")

	svc.audio.duck_ambient(-8.0)
	var amb_idx := AudioServer.get_bus_index(AudioService.BUS_AMBIENT)
	var expected_ducked := linear_to_db(0.5) - 8.0
	check(is_equal_approx(AudioServer.get_bus_volume_db(amb_idx), expected_ducked), "AudioService ambient duck applies exact dB offset")
	svc.audio.clear_ambient_duck()
	check(is_equal_approx(AudioServer.get_bus_volume_db(amb_idx), linear_to_db(0.5)), "AudioService clear_ambient_duck restores base dB")

	const Board = preload("res://scripts/views/expedition/battle/expedition_battle.gd")
	var unit := {"visual": "Humans/Knight/Bulwark"}
	var cues := Board.VfxCanvas.wave_sounds([unit, unit, {"visual": ""}], Board.SPECIAL_LANDINGS)
	var actor := "actor:Humans/Knight/Bulwark:attack1"
	check(cues.has(actor) and cues == Board.VfxCanvas.wave_sounds([unit], Board.SPECIAL_LANDINGS), "wave warmup deduplicates visual actions")
	var baked := UiAudio._bake_batch([actor, "arrow_hit/0"])
	var first := ua._stream_for("arrow_hit")
	ua._accept_batch(baked, svc.workers)
	check(ua._streams["arrow_hit/0"] == first and first.data == baked["arrow_hit/0"].data, "late warmup preserves the live sample and exact variant PCM")
	check(ua._actor_samples.has(actor) and ua._variant_index.arrow_hit == 1, "actor warmup leaves playback rotation untouched")
	var mono := UiAudio._build_page_flip()
	var left := UiAudio._side_sample(mono, -1)
	var right := UiAudio._side_sample(mono, 1)
	var pcm := mono.data
	var offset := 0
	while offset < pcm.size() - 2 and absi(pcm.decode_s16(offset)) < 500:
		offset += 2
	var left_peak := absi(left.data.decode_s16(2 * offset))
	var right_peak := absi(right.data.decode_s16(2 * offset + 2))
	check(left.stereo and right.stereo and left_peak == right_peak and left_peak > absi(left.data.decode_s16(2 * offset + 2)), "battle spatial samples favor opposite stereo channels")
	ua.clear_requested_log()
	ua.play_expedition("armor_hit", -20, -1)
	ua.play_expedition("armor_hit", -20, -1)
	ua.play_expedition("armor_hit", -20, 1)
	check(ua.recent_requested_kinds.count("armor_hit") == 2, "battle coalesces same-side impacts while accepting the opposite side")
	check(not ua.play_expedition("blade_sweep", -22, 0), "mixed ordinary cues share a global window")
	check(ua.play_expedition("boss_windup", -19, 0), "boss warning bypasses a saturated ordinary window")
	check(ua.play_expedition("ally_down", -17, -1), "ally fall bypasses a saturated window")
	check(ua.play_expedition("victory_stamp", -14, 0), "settlement bypasses a saturated window")
	check(ua.battle_mix_busy() == false, "ordinary cue count alone does not suppress the score")
	for i in 4:
		ua.play_expedition("heavy_hit", -19, 0)
	check(ua.battle_mix_busy(), "dense impact attempts thin the score even if the impact never takes a voice")
	ua._background_window.clear()
	ua._battle_window.clear()
	ua.clear_requested_log()
	svc.bus.emit_audio(AudioService.DOMAIN_FORGE, "forge_anvil")
	check(ua.last_requested_kind == "forge_anvil", "AppEventBus.audio_requested routes through AudioService -> UiAudio.play_domain")
	svc.audio.set_ui_sfx_enabled(false)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioService.BUS_UI)), "disabling ui_sfx mutes UI bus")
	svc.bus.emit_audio(AudioService.DOMAIN_BATTLE, "arrow_hit")
	check(ua.last_requested_kind == "arrow_hit", "combat remains audible with interface feedback disabled")
	svc.audio.apply_preferences({"ui_sfx_enabled": false, "ambient_audio_enabled": false, "bgm_volume": 100})
	check(svc.audio.is_bus_muted(AudioService.BUS_SFX) and svc.audio.get_bus_volume(AudioService.BUS_BGM) == 0, "legacy silent settings retain silence on new channels")
	svc.audio.apply_preferences({"ui_sfx_enabled": false, "ambient_audio_enabled": false, "bgm_volume": 100, "battle_audio_enabled": true})
	check(not svc.audio.is_bus_muted(AudioService.BUS_SFX) and svc.audio.get_bus_volume(AudioService.BUS_BGM) == 100, "explicit new mix survives reload")
	svc.audio.set_window_silent(true)
	check(AudioServer.is_bus_mute(0) and svc.audio.export_preferences().master_volume == 100, "hidden windows mute output without rewriting preferences")
	svc.audio.set_window_silent(false)
	svc.audio.set_ui_sfx_enabled(true)

	# PreferencesStore preserves new per-bus volume keys while still rejecting unknown keys
	var prefs_path := "user://core_services_prefs_%d.cfg" % OS.get_process_id()
	var store := Preferences.new(prefs_path)
	check(store.write({"master_volume": 70, "ui_volume": 60, "sfx_volume": 55, "ambient_volume": 45, "bgm_volume": 35, "injected_bad": 999}) == OK, "PreferencesStore writes per-bus volume keys")
	var loaded := store.read()
	check(int(loaded.get("ui_volume", -1)) == 60 and int(loaded.get("bgm_volume", -1)) == 35 and not loaded.has("injected_bad"), "PreferencesStore reloads per-bus keys and enforces whitelist")
	DirAccess.remove_absolute(prefs_path)

	# Reset buses to 100% unmuted so other tests aren't affected
	svc.audio.apply_preferences(Preferences.defaults())
	svc.dispose()
	ua.free()


func _test_input_actions_and_router() -> void:
	InputActions.reset_to_defaults()
	InputActions.ensure_registered()
	check(InputMap.has_action(InputActions.NAV_BACK) and InputMap.has_action(InputActions.NAV_BAG), "InputActions registers canonical InputMap actions")

	var esc_ev := InputEventKey.new()
	esc_ev.pressed = true
	esc_ev.keycode = KEY_ESCAPE
	check(InputActions.matches(esc_ev, InputActions.NAV_BACK), "InputActions matches default Escape -> nav_back")

	for modifier in ["ctrl_pressed", "alt_pressed", "meta_pressed", "shift_pressed"]:
		var modified := esc_ev.duplicate() as InputEventKey
		modified.set(modifier, true)
		check(not InputActions.matches(modified, InputActions.NAV_BACK), modifier + " Escape does not dispatch Back")

	var k3 := InputEventKey.new()
	k3.pressed = true
	k3.keycode = KEY_3
	var defaults := {
		KEY_1: "expedition", KEY_2: "roster", KEY_3: "camp", KEY_4: "pvp",
		KEY_5: "settings", KEY_6: "achievements", KEY_7: "almanac", KEY_8: "codex",
		KEY_9: "forge", KEY_0: "shop", KEY_B: "bag",
	}
	for page_key in defaults:
		k3.keycode = page_key
		check(InputActions.matched_page(k3) == defaults[page_key], "semantic shortcut routes to " + defaults[page_key])

	# Rebind & export/restore overrides
	check(InputActions.rebind(InputActions.NAV_BAG, [KEY_I]), "InputActions.rebind succeeds for registered action")
	var key_i := InputEventKey.new()
	key_i.pressed = true
	key_i.keycode = KEY_I
	check(InputActions.matches(key_i, InputActions.NAV_BAG), "rebound key matches nav_bag")
	var saved_overrides := InputActions.export_overrides()
	InputActions.reset_to_defaults()
	check(not InputActions.matches(key_i, InputActions.NAV_BAG), "reset_to_defaults clears rebind")
	InputActions.apply_overrides(saved_overrides)
	check(InputActions.matches(key_i, InputActions.NAV_BAG), "apply_overrides restores saved rebind")
	InputActions.reset_to_defaults()

	# Priority-ordered Esc stack
	var router := InputRouter.new()
	var trace: Array[String] = []
	var state := {"modal": true, "drawer": true, "window": true}
	router.register_back_handler(&"window", InputRouter.PRIORITY_WINDOW, func() -> bool:
		if state.window:
			state.window = false
			trace.append("window")
			return true
		return false, true)
	router.register_back_handler(&"drawer", InputRouter.PRIORITY_PAGE, func() -> bool:
		if state.drawer:
			state.drawer = false
			trace.append("drawer")
			return true
		return false)
	router.register_back_handler(&"modal", InputRouter.PRIORITY_MODAL, func() -> bool:
		if state.modal:
			state.modal = false
			trace.append("modal")
			return true
		return false)

	check(router.back_handler_order() == [&"modal", &"drawer", &"window"], "InputRouter orders back handlers strictly by priority")
	check(router.dispatch_back(true) and trace == ["modal"], "1st Esc consumes modal first")
	check(router.dispatch_back(true) and trace == ["modal", "drawer"], "2nd Esc consumes page drawer second")
	check(not router.dispatch_back(false), "right-click back (allow_close_window=false) does not close top window")
	check(router.dispatch_back(true) and trace == ["modal", "drawer", "window"], "3rd Esc closes window when allowed")
	router.register_back_handler(&"keyboard_overlay", InputRouter.PRIORITY_OVERLAY, func() -> bool:
		trace.append("keyboard_overlay")
		return true, false, true)
	check(not router.dispatch_back(false), "mouse Back skips keyboard-only overlays")
	check(router.dispatch_back(true, true) and trace.back() == "keyboard_overlay", "keyboard Back reaches the registered overlay")
	router.clear()


class DummyPage extends Node:
	signal sound_requested(kind: String)
	var motion_value := true
	var env_daylight := -1.0
	var escaped := false
	var reset_called := 0
	var finished_with := 0
	var presentation_count := 0
	func snapshot_domains() -> Array[String]:
		return ["stock"]
	func snapshot_context_keys() -> Array[String]:
		return ["backup_info"]
	func snapshot_environment_stamp() -> float:
		return env_daylight
	func present_snapshot(_snapshot: Dictionary, _context: Dictionary) -> void:
		presentation_count += 1
	func set_motion_enabled(v: bool) -> void:
		motion_value = v
	func apply_environment_context(env: Dictionary) -> void:
		env_daylight = float(env.get("daylight", -1.0))
	func handle_escape() -> bool:
		escaped = true
		return true
	func reset_session() -> void:
		reset_called += 1
	func finish_session_reset(snapshot: Dictionary) -> void:
		finished_with = int(snapshot.stock)


func _test_page_registry_and_event_bus() -> void:
	var svc := AppServices.new()
	var page := DummyPage.new()
	root.add_child(page)
	svc.pages.register("dummy", page, {"audio_domain": AudioService.DOMAIN_CAMP})

	var received_audio := []
	svc.bus.audio_requested.connect(func(d: StringName, k: String): received_audio.append([d, k]))
	page.sound_requested.emit("wood")
	check(received_audio.size() == 1 and received_audio[0][0] == AudioService.DOMAIN_CAMP and received_audio[0][1] == "wood", "PageRegistry forwards page sound_requested to AppEventBus with domain")

	var motion_hits := svc.pages.broadcast_motion(false)
	check(motion_hits == 1 and page.motion_value == false and svc.bus.last_motion_enabled == false, "PageRegistry.broadcast_motion fans out and emits AppEventBus.motion_changed")

	var env := {"daylight": 0.42, "season": 2}
	var env_hits := svc.pages.broadcast_environment(env)
	check(env_hits == 1 and is_equal_approx(page.env_daylight, 0.42) and is_equal_approx(float(svc.bus.last_environment.get("daylight", 0.0)), 0.42), "PageRegistry.broadcast_environment fans out and emits AppEventBus.environment_changed")

	check(svc.pages.dispatch_escape("dummy") and page.escaped, "PageRegistry.dispatch_escape delegates to active page")
	var other := DummyPage.new()
	root.add_child(other)
	svc.pages.register("other", other)
	var snapshot := {"stock": 12}
	var revisions := {"source": 1, "stock": 1, "unrelated": 1}
	svc.pages.present_page("dummy", snapshot, revisions, {})
	revisions.unrelated += 1
	svc.pages.present_page("dummy", snapshot, revisions, {})
	check(page.presentation_count == 1 and other.presentation_count == 0, "only the requested page consumes its declared snapshot domains")
	svc.pages.present_page("other", snapshot, revisions, {})
	revisions.stock += 1
	svc.pages.present_page("dummy", snapshot, revisions, {})
	svc.pages.apply_environment("dummy", {"daylight": 0.82})
	svc.pages.present_page("dummy", snapshot, revisions, {})
	check(page.presentation_count == 3 and other.presentation_count == 1, "model and environment changes refresh only the requested page")
	var context := {"backup_info": {"name": "first"}, "unrelated": 1}
	svc.pages.present_page("dummy", snapshot, revisions, context)
	context.backup_info.name = "second"
	svc.pages.present_page("dummy", snapshot, revisions, context)
	context.unrelated += 1
	svc.pages.present_page("dummy", snapshot, revisions, context)
	check(page.presentation_count == 5, "only declared controller context changes invalidate a page")
	svc.pages.unregister("other")
	other.free()
	check(svc.pages.reset_all_sessions() == 1 and page.reset_called == 1, "PageRegistry.reset_all_sessions invokes reset_session on registered pages")
	svc.pages.present_page("dummy", snapshot, revisions, context)
	svc.pages.finish_session_reset(snapshot)
	check(page.presentation_count == 6 and page.finished_with == 12, "session reset invalidates version stamps and delivers the restored snapshot")

	var replacement := DummyPage.new()
	svc.pages.register("dummy", replacement, {"audio_domain": AudioService.DOMAIN_FORGE})
	page.sound_requested.emit("stale")
	replacement.sound_requested.emit("current")
	svc.pages.unregister("dummy")
	replacement.sound_requested.emit("stale")
	check(received_audio.size() == 2 and received_audio[1] == [AudioService.DOMAIN_FORGE, "current"], "only the currently registered page sends audio")
	replacement.free()
	svc.pages.register("dummy", page, {"audio_domain": AudioService.DOMAIN_CAMP})
	svc.pages.clear()
	page.sound_requested.emit("wood")
	check(received_audio.size() == 2, "PageRegistry.clear disconnects sound_requested without leaking signals")

	svc.dispose()
	page.free()


class SessionView extends Framework.StubView:
	var page := "settings"
	var resets := 0

	func reset_session() -> void:
		page = "expedition"
		resets += 1


class LoginFixture extends "res://scripts/controllers/online_session.gd":
	func _login_allowed() -> bool:
		return true

	func _send(action: String, _body: Dictionary) -> void:
		_pending = action

	func reply(code: int, body: Dictionary) -> void:
		_completed(HTTPRequest.RESULT_SUCCESS, code, PackedStringArray(), JSON.stringify(body).to_utf8_buffer())


class MemoryLogin extends "res://scripts/services/login_store.gd":
	var value := {}

	func _write(_id: int, username: String, token: String) -> bool:
		value = {"user": username, "token": token}
		return true

	func read() -> Dictionary:
		return value.duplicate()

	func exists() -> bool:
		return not value.is_empty()

	func forget() -> String:
		value.clear()
		return ""


func _test_remembered_login() -> void:
	var session := LoginFixture.new(false)
	var vault := MemoryLogin.new()
	var workers := WorkerService.new()
	session.workers = workers
	session._store = vault
	root.add_child(session)
	var events := []
	session.presented.connect(func(data: Dictionary): events.append(data))
	session.command("account_open", {})
	var sample := {"username": "player@example.org", "password": "sample-only", "remember": true}
	session.command("login", sample)
	session.reply(200, {"access_token": "sample-session", "user": {"username": "P-100"}})
	session.reply(200, {"revision": 3, "stamp": 11, "room": {}})
	workers.wait(session._write_task)
	check(vault.value == {"user": "P-100", "token": "sample-session"}, "remember the public name and session only")
	session.shutdown()
	check(vault.exists() and not session.signed_in(), "closing the game drops the in-memory session only")
	session.command("auto_login", {})
	await _wait_for_login_read(session)
	check(session._pending == "info" and not session.signed_in() and session._catalog.is_empty(), "validate the saved session without starting a race")
	session.reply(503, {"detail": "busy"})
	check(vault.exists() and not session.signed_in(), "temporary connection failure preserves the session for retry")
	session.command("info", {})
	session.reply(200, {"revision": 4, "stamp": 12, "away": true, "room": {}})
	check(session.signed_in() and session._username == "P-100" and not session._linked and not session._dirty, "automatic login never overwrites a newer cloud save")
	check("sample-session" not in str(events) and "sample-only" not in str(events), "account updates contain no credentials")
	session.command("logout", {})
	check(not vault.exists() and not session.signed_in(), "sign out forgets the account before the server replies")
	session.reply(503, {})
	vault.value = {"user": "P-100", "token": "expired"}
	session.command("auto_login", {})
	await _wait_for_login_read(session)
	session.reply(401, {"detail": "auth"})
	check(not vault.exists() and session._token.is_empty() and session._username.is_empty(), "expired sessions are removed")
	sample.remember = false
	session.command("register", sample)
	session.reply(200, {"access_token": "session-only", "user": {"username": "P-101"}})
	session.reply(200, {"revision": 0, "stamp": 13, "room": {}})
	check(session.signed_in() and not vault.exists(), "remember opt-out leaves no saved session")
	session.shutdown()
	vault.value = {"user": "P-101", "token": "stale"}
	session.command("auto_login", {})
	session.command("logout", {})
	workers.dispose()
	await process_frame
	check(not vault.exists() and session._pending.is_empty() and session._token.is_empty(), "a late read cannot undo logout")
	session.free()


func _wait_for_login_read(session: LoginFixture) -> void:
	var timeout := Time.get_ticks_msec() + 3000
	while session._reading and Time.get_ticks_msec() < timeout:
		await process_frame


func _test_cloud_autosave_order() -> void:
	var path := "user://cloud-order-%d.json" % Time.get_ticks_usec()
	var store := SaveStore.new(path)
	var model := Model.new()
	var svc := AppServices.new()
	var view := SessionView.new()
	var controller := Controller.new(model, store, Preferences.new(), svc)
	controller.attach_view(view, false)
	var session := LoginFixture.new(false)
	root.add_child(session)
	session.host = weakref(controller)
	session._revision = 4
	var incoming := model.export_state()
	incoming.gold += 100
	controller._queue_save()
	controller._start_autosave()
	check(controller._save_task >= 0, "cloud fixture overlaps a submitted local save")
	model.state.gold += 7
	var latest := int(model.state.gold)
	controller._queue_save()
	var reply := {"source_revision": 4, "revision": 5, "stamp": 11, "state": incoming, "runs": []}
	session._pending = "download"
	session.reply(200, reply)
	var backup := store.latest_reset_backup()
	check(controller._save_task < 0 and not controller._save_dirty and view.resets == 1
		and model.state.gold == incoming.gold and SaveStore.new(path).read().get("gold") == incoming.gold,
		"download joins the old writer before switching the session on disk and in memory")
	check(not backup.is_empty() and SaveStore.new(backup).read().get("gold") == latest,
		"cloud replacement preserves the latest unsaved local changes in the backup")
	var primary := FileAccess.get_file_as_bytes(path)
	session._pending = "download"
	session.reply(200, reply)
	check(view.resets == 1 and FileAccess.get_file_as_bytes(path) == primary and session._message == "conflict",
		"a stale revision cannot apply the download twice")
	session.free()
	controller.dispose()
	view.free()
	svc.dispose()
	for file in [path, path + ".bak", backup]:
		if not file.is_empty() and FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _test_background_save() -> void:
	var path := "user://background-%d.json" % Time.get_ticks_usec()
	var store := SaveStore.new(path)
	var model := Model.new()
	var svc := AppServices.new()
	var view := SessionView.new()
	var controller := Controller.new(model, store, Preferences.new(), svc)
	controller.attach_view(view, false)
	controller._queue_save()
	controller.tick(Controller.SAVE_DELAY)
	var submitted := int(model.state.gold)
	check(controller._save_task >= 0, "autosave uses the managed worker")
	model.state.gold += 7
	controller._queue_save()
	svc.workers.stats()
	controller._finish_autosave()
	check(controller._save_dirty and SaveStore.new(path).read().gold == submitted,
		"the running save owns its snapshot and keeps subsequent changes dirty")
	controller.flush_pending_save()
	check(not controller._save_dirty and SaveStore.new(path).read().gold == model.state.gold
		and SaveStore.new(path + ".bak").read().gold == submitted,
		"focus flush publishes the newer balance and keeps the previous backup")
	var writer := store.autosave_writer()
	var task := svc.workers.submit(writer.write_autosave.bind(model.export_state(), [{"team": "A"}]), Callable(), "autosave")
	svc.workers.wait(task)
	check(store.accept_autosave(writer) == OK and store.read_runs() == [{"team": "A"}],
		"background saves publish resume records matching the committed snapshot")
	var protected_store := SaveStore.new(path)
	protected_store.writable = false
	protected_store.warning = "protected during write"
	protected_store.accept_autosave(writer)
	check(not protected_store.writable and protected_store.warning == "protected during write"
		and protected_store.write(model.export_state()) != OK,
		"accepting an earlier writer cannot lift newer save protection")
	if FileAccess.file_exists(path + ".runs"):
		DirAccess.remove_absolute(path + ".runs")
	var before := FileAccess.get_file_as_bytes(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	controller._queue_save()
	controller._start_autosave()
	controller._finish_autosave()
	DirAccess.remove_absolute(path + ".tmp")
	check(view.save_failed and controller._save_dirty and FileAccess.get_file_as_bytes(path) == before,
		"failed background staging preserves the primary and schedules a retry")
	model.state.gold += 3
	controller.tick(Controller.SAVE_MAX_WAIT)
	controller._finish_autosave()
	check(not view.save_failed and SaveStore.new(path).read().gold == model.state.gold,
		"the retry publishes current progress")
	controller._queue_save()
	controller._start_autosave()
	model.state.gold += 2
	check(controller.save(true) and SaveStore.new(path).read().gold == model.state.gold,
		"manual save joins older work before publishing")
	var saved_gold := int(model.state.gold)
	controller._queue_save()
	controller._start_autosave()
	controller.new_game()
	var backup := store.latest_reset_backup()
	check(controller._save_task < 0 and not backup.is_empty() and SaveStore.new(path).read().gold == model.state.gold,
		"reset joins the old autosave before replacing the session")
	controller._queue_save()
	controller._start_autosave()
	controller.restore_backup()
	check(controller._save_task < 0 and model.state.gold == saved_gold and SaveStore.new(path).read().gold == saved_gold,
		"restore joins autosave without letting an old snapshot overwrite recovered progress")
	if not backup.is_empty():
		DirAccess.remove_absolute(backup)
	var external := SaveStore.new(path)
	var other := model.export_state()
	other.gold += 100
	check(external.write(other) == OK, "an independent writer advances the save")
	controller._queue_save()
	controller._start_autosave()
	controller.dispose()
	check(not store.writable and not store.warning.is_empty() and store.last_write_phase == "external_change"
		and SaveStore.new(path).read().gold == other.gold and svc.workers.pending_count() == 0,
		"shutdown joins the pending save without overwriting external edits")
	view.free()
	svc.dispose()
	for file in [path, path + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _test_session_switch() -> void:
	var path := "user://session-switch-%d.json" % Time.get_ticks_usec()
	var store := SaveStore.new(path)
	var model := Model.new()
	var view := SessionView.new()
	var controller := Controller.new(model, store, Preferences.new())
	controller.attach_view(view, false)
	var official := model.export_state()
	check(store.write(official) == OK, "session fixture saves official progress")
	var original := FileAccess.get_file_as_bytes(path)
	var incoming := official.duplicate(true)
	incoming.gold += 19
	var source := path + ".import.json"
	check(store.export_to_file(incoming, source) == OK, "session fixture exports distinct incoming progress")
	controller.set_economy_test(true)
	model.grant_expedition_reward(40, 20)
	model.set_expedition_party_locked(0, true)
	var active := model.export_state()
	var invalid := FileAccess.open(path + ".invalid", FileAccess.WRITE)
	invalid.store_string("{}")
	invalid.close()
	check(not controller.import_save_from_path(path + ".invalid"), "invalid import is rejected")
	DirAccess.make_dir_absolute(path + ".tmp")
	check(not controller.import_save_from_path(source), "failed primary write rejects a valid import")
	DirAccess.remove_absolute(path + ".tmp")
	check(view.page == "settings" and view.resets == 0 and model.ledger.test_mode and model.export_state() == active,
		"failed imports preserve the open page, economy mode and live progress")
	check(FileAccess.get_file_as_bytes(path) == original and store.latest_reset_backup().is_empty(),
		"failed imports preserve primary bytes and the reset backup listing")
	check(controller.import_save_from_path(source) and model.state.gold == incoming.gold and not model.ledger.test_mode,
		"successful import installs the new progress and exits test mode")
	check(view.page == "expedition" and view.resets == 1 and view.restore_available,
		"successful import resets the page once and enables restore")
	var hub: Dictionary = view.received.camp_hub
	check(hub.last_spoils_seq == 0 and hub.last_spoils.is_empty() and not model.expedition_party_locked(0),
		"first imported projection has no previous delivery or team lock")
	model.grant_expedition_reward(7, 3)
	hub = view.received.camp_hub
	check(hub.last_spoils_seq == 1 and hub.last_spoils.gold == 7, "first delivery belongs to the imported session")
	var backup := store.latest_reset_backup()
	var corrupt_backup := path + SaveStore.RESET_PREFIX + "2200000000-1.json"
	var broken := FileAccess.open(corrupt_backup, FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	check(store.latest_reset_backup_info().path == backup, "backup metadata skips the corrupt newest file")
	var imported_bytes := FileAccess.get_file_as_bytes(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	controller.restore_backup()
	DirAccess.remove_absolute(path + ".tmp")
	check(view.resets == 1 and FileAccess.get_file_as_bytes(path) == imported_bytes,
		"restore write failure preserves the current session and primary bytes")
	controller.restore_backup()
	check(model.state.gold == official.gold and view.resets == 2, "restore recovers the official balance before test mode")
	DirAccess.remove_absolute(backup)
	check(store.latest_reset_backup_info().is_empty() and not store.restore_latest().ok,
		"corrupt backups alone do not offer recovery")
	DirAccess.remove_absolute(corrupt_backup)
	controller.dispose()
	view.free()
	for file in [source, path + ".invalid", backup, path + ".bak", path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _test_controller_environment_bus() -> void:
	var services := AppServices.new()
	var model := Model.new()
	var storage := Framework.StubStorage.new()
	var controller := Controller.new(model, storage, Preferences.new(), services)
	var view := Framework.StubView.new()
	root.add_child(view)
	var headless := Model.new()
	headless.restore_state(model.export_state())
	controller.attach_view(view, false)
	services.bus.emit_environment({"calendar_context": {"day": 999, "blessing": {"gold_mult": 100}}})
	check(model.camp_calendar_context == headless.camp_calendar_context and not model.climate_blessing.is_empty(),
		"calendar is available before mounting and ignores presentation events")
	for instance in [model, headless]:
		instance.tick(60.0)
	check(model.state.gold == headless.state.gold and model.state.wood == headless.state.wood,
		"identical clocks and saves yield identical production with and without a view")
	storage.writable = false
	controller.save(false)
	check(services.logger.entries(GameLogger.Level.WARN, &"save").size() == 1,
		"save failures reach the session diagnostic logger")
	controller.dispose()
	view.free()
	services.dispose()


func _test_presentation_cache_lifetime() -> void:
	var before := UI.pixel_box("d7bc92").texture
	check(UI.pixel_box("d7bc92").texture == before, "presentation texture is reused within a session")
	PresentationCaches.clear_all()
	PresentationCaches.clear_all()
	var after := UI.pixel_box("d7bc92").texture
	check(after != before and after.get_image().get_data() == before.get_image().get_data(),
		"presentation texture is rebuilt with the same pixels after cache cleanup")
	PresentationCaches.clear_all()


func _test_action_registry_and_model_compat() -> void:
	var svc := AppServices.new()
	var model := Model.new(svc.actions)
	model.bind_services(svc)

	var domains := svc.actions.registered_domains()
	for expected_domain in ["archive", "npc", "forge", "bag_shop", "roster", "camp"]:
		check(domains.has(expected_domain), "ActionRegistry registers domain: " + expected_domain)
	check(svc.actions.domain_of("forge_smelt") == &"forge" and svc.actions.domain_of("shop_restock") == &"bag_shop" and svc.actions.domain_of("npc_interact") == &"npc" and svc.actions.domain_of("claim_codex_milestone") == &"archive" and svc.actions.domain_of("upgrade") == &"roster" and svc.actions.domain_of("camp") == &"camp", "ActionRegistry maps all 6 domains cleanly")

	var emitted := []
	svc.bus.action_executed.connect(func(a: String, i: String, d: StringName, r: Dictionary):
		emitted.append({"action": a, "id": i, "domain": d, "ok": bool(r.get("ok", false))}))

	var avail := model.availability("bag_mark_seen", "")
	check(avail.ok, "ActionRegistry availability resolves bag_mark_seen")
	var res := model.execute("bag_mark_seen", "")
	check(res.ok and emitted.size() == 1 and emitted[0].action == "bag_mark_seen" and emitted[0].domain == &"bag_shop", "GameModel.execute routes domain action through ActionRegistry and emits AppEventBus.action_executed")

	var order := []
	var observe := func(): order.append(["state", int(model.state.gold)])
	model.changed.connect(observe)
	svc.bus.action_executed.connect(func(action: String, _id: String, _domain: StringName, _result: Dictionary):
		if action == "test_commit":
			order.append(["action", int(model.state.gold)]))
	svc.actions.register_action("test_commit", Callable(), func(m: RefCounted, _action: String, _id: String) -> Dictionary:
		m.state.gold = 75
		m.notify_changed()
		m.state.gold = 80
		m.notify_changed()
		return {"ok": true})
	model.begin_change_batch()
	model.execute("test_commit")
	check(order.is_empty(), "nested actions hold their state and action events until the outer commit")
	model.state.gold = 88
	model.end_change_batch()
	check(order == [["state", 88], ["action", 88]], "one state notification precedes the committed action event")
	model.changed.disconnect(observe)

	# Verify extracted camp & roster domains + unknown action rejection
	var camp_avail := model.availability("camp", "")
	check(camp_avail.has("ok") and camp_avail.has("cost"), "CampActions preserves exact availability contract")
	var unknown := model.availability("nonexistent_action_xyz", "")
	check(not unknown.ok and unknown.reason == "暂不支持此操作", "unknown action cleanly returns standard rejection")
	var rejected := model.execute("claim_codex_milestone", "missing")
	check(not rejected.ok and rejected.code == &"archive.milestone_missing" and rejected.args.is_empty()
		and rejected.reason == "找不到这项图鉴收集奖励", "stable error code is projected to the player-facing reward wording")
	var locale := TranslationServer.get_locale()
	var translation := Translation.new()
	translation.locale = "en"
	translation.add_message(&"archive.milestone_missing", &"Unknown milestone")
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale("en")
	check(model.execute("claim_codex_milestone", "missing").reason == "Unknown milestone",
		"a locale can translate the same structured rejection without changing the handler")
	TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(locale)

	var empty_handler := func(_m, _a, _id): return {}
	svc.actions.register_prefix("test_empty_", empty_handler, empty_handler, &"test")
	var event_count := emitted.size()
	check(svc.actions.execute(model, "missing", "").is_empty() and model.execute("missing") == unknown,
		"registry and model preserve their missing-action results")
	check(model.execute("test_empty_action").is_empty() and model.availability("test_empty_action").is_empty()
		and emitted.size() == event_count, "empty prefix results stay empty and emit no action event")
	unknown["reason"] = ""
	check(model.availability("missing").reason == "暂不支持此操作",
		"modifying a rejection leaves the next missing-action result intact")

	# Rebinding the same services must preserve handlers installed after initialization.
	var override_query := func(_model, _action, _id): return {"ok": true, "cost": 17}
	svc.actions.register_action("camp", override_query, override_query, &"test")
	model.bind_services(svc)
	check(model.availability("camp").cost == 17, "rebinding the same services preserves an installed handler")
	var other := AppServices.new()
	model.bind_services(other)
	check(other.actions.domain_of("camp") == &"camp", "binding a fresh registry installs default handlers")
	other.dispose()

	svc.dispose()


func _test_expedition_catalog() -> void:
	var errors := GameplayCatalog.validation_errors()
	errors.append_array(preload("res://scripts/models/workshop/bag_item_use.gd").validate_registry())
	errors.append_array(preload("res://scripts/models/achievements.gd").validate_registry())
	check(errors.is_empty(), "authored expedition catalogs pass startup validation: " + str(errors))
	if not errors.is_empty():
		return
	var campaign := GameplayCatalog.tables("expedition").duplicate(true)
	var layouts := GameplayCatalog.tables("expedition_layouts")
	var specific: Dictionary = ExpeditionCatalog.stage_template(campaign, 10).duplicate(true)
	specific.waves[0].enemies[0].hp = 7.5
	campaign.stage_overrides["stage_011"] = specific
	check(ExpeditionCatalog.stage_template(campaign, 10).waves[0].enemies[0].hp == 7.5 and ExpeditionCatalog.stage_template(campaign, 0) == campaign.stage_templates[0], "stage override changes only its canonical ID")
	ExpeditionCatalog.validate(campaign, layouts, errors)
	check(errors.is_empty(), "stage-specific wave validates against its own layout: " + str(errors))
	campaign.stage_overrides["stage_999"] = specific
	ExpeditionCatalog.validate(campaign, layouts, errors)
	check("\n".join(errors).contains("stage_999"), "unknown stage override is rejected")
	campaign.stage_overrides.erase("stage_999")
	errors.clear()
	campaign.stage_templates[0].waves[0].enemies[0].cell = [0, 2]
	campaign.stage_templates.back().waves.back().enemies[0].boss = false
	ExpeditionCatalog.validate(campaign, layouts, errors)
	var report := "\n".join(errors)
	check(report.contains("stage_templates/0/waves/0") and report.contains("stage_001") and report.contains("不允许 blue 方部署"),
		"expedition startup validation reports a wrong-side spawn with its wave and stage")
	check(report.contains("expected exactly one boss"), "expedition startup validation requires a duel boss")


func _test_daily_production_retention() -> void:
	var state := {"daily_logs": {}}
	var limit := Model.MAX_DAILY_LOGS
	for day in range(1, limit + 1):
		state.daily_logs[str(day)] = {"wood": 1}
	var midnight := float(limit * Model.CAMP_DAY_SECONDS)
	Model.DailyProductionLog.record_offline(state, midnight - 10.0, midnight + 10.0, {"gold": 3})
	var logs: Dictionary = state.daily_logs
	check(logs.size() == limit and not logs.has("1"), "cross-day production evicts only the oldest day")
	check(logs[str(limit)] == {"wood": 1, "gold": 1, "offline_s": 10}
		and logs[str(limit + 1)] == {"gold": 2, "offline_s": 10},
		"equal offline spans preserve existing gains and award the odd unit to the later day")


func _test_production_clock_lifetime() -> void:
	var a := Framework.CalendarFixtureModel.new()
	var b := Framework.CalendarFixtureModel.new()
	var gain := Model.Data.camp_gold(int(a.state.camp))
	var period := Model.Data.CAMP_PERIOD
	var blessing := {"gold_mult": 1.0 + 0.75 / float(gain)}
	for model in [a, b]:
		model.set_climate_blessing(blessing)
	var before := int(a.state.gold)
	a.tick(period)
	check(a.state.gold - before == gain, "fractional production bonus carries forward")
	a.restore_state(a.export_state())
	before = int(a.state.gold)
	a.tick(period)
	check(a.state.gold - before == gain + 1, "restore preserves in-memory blessing rounding")
	before = int(b.state.gold)
	b.tick(period)
	check(b.state.gold - before == gain, "production carries are isolated by model instance")

	b.replace_session(b.initial_state())
	b.set_climate_blessing(blessing)
	before = int(b.state.gold)
	b.tick(period)
	check(b.state.gold - before == gain, "new sessions start with no fractional production carry")

	var online := Framework.CalendarFixtureModel.new()
	online.set_climate_blessing({})
	online.state.metals = 0
	online.state.metal_clock = Model.Data.METAL_PERIOD - 1
	var offline := Model.new()
	offline.restore_state(online.export_state())
	online.tick(60)
	var paid := offline.apply_offline(int(offline.state.last_seen) + 60)
	check(online.state.metals == 1 and paid.metals == 1 and offline.state.metals == 1 and online.state.metal_clock == 59
		and offline.state.metal_clock == 59, "online and offline metal production preserve the same remainder")
	offline.state.metals = Model.Data.METAL_CAP - 1
	offline.state.metal_clock = Model.Data.METAL_PERIOD - 1
	paid = offline.apply_offline(int(offline.state.last_seen) + 86400)
	check(paid.seconds == Model.Data.OFFLINE_CAP_SECONDS and paid.metals == 1 and offline.state.metal_clock == 0,
		"offline production stops the clock at capacity and respects the offline cap")
	paid = offline.apply_offline(int(offline.state.last_seen))
	check(paid.metals == 0 and offline.state.metals == Model.Data.METAL_CAP, "replaying an offline receipt never duplicates metal")


func _test_warm_runtime_paths() -> void:
	var model := Model.new()
	const Npcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
	var elder: Dictionary = Npcs.NPCS.filter(func(npc): return npc.group == "elder")[0]
	model.tick(1.0)
	var baseline := float(model.state.metal_clock)
	var block: Dictionary = Npcs.ensure_state(model.state)
	var entry: Dictionary = Npcs.entry_row(model.state, String(elder.id))
	entry.bond = 100
	block.entries[elder.id] = entry
	model.tick(1.0)
	check(float(model.state.metal_clock) - baseline > baseline, "idle production cache invalidates on in-place bond changes")

	var provider := ExpeditionProvider.new(model, 0)
	provider.request_stage(Expedition.stage_id_at(0))
	provider.request_start()
	var published := [0]
	provider.battle_changed.connect(func(_frame: Dictionary): published[0] += 1)
	for frame in 60:
		provider.tick(1.0 / 60.0)
	check(published[0] == 20 and provider.run.active(), "sixty simulation frames publish twenty complete battle snapshots")
	var isolated := provider.run.snapshot()
	isolated.map.width = -1
	check(int(provider.run.snapshot().map.width) > 0, "battle snapshots cannot mutate the cached run map")
	provider.abort_run()


func _test_snapshot_projections() -> void:
	var model := Model.new()
	var shell := model.project_domains(["common", "clock"])
	check(shell.snapshot.has("camp") and shell.snapshot.has("game_seconds")
		and not shell.snapshot.has("codex") and not shell.revisions.has("codex"), "shell projection leaves unrelated domains unbuilt")
	var domains := ["common", "clock"]
	check(model.project_domains(domains, shell.revisions).snapshot.is_empty(), "unchanged shell sends no fields")
	model.state.game_seconds += 1.0
	var delta := model.project_domains(domains, shell.revisions)
	check(delta.snapshot.keys() == ["game_seconds"] and shell.snapshot.merged(delta.snapshot, true) == model.project_domains(domains).snapshot,
		"clock delta reconstructs the full projection")
	var other := Model.new()
	check(other.project_domains(domains, delta.revisions).snapshot == other.project_domains(domains).snapshot,
		"a different model always supplies the full projection")
	var bag := model.project_domains(["bag"])
	check(bag.snapshot.has("bag") and not bag.snapshot.has("forge") and bag.revisions.has("forge"),
		"bag builds its forge dependency without exporting it")

	var snapshot := model.snapshot()
	check(snapshot.lobby == model.lobby(), "combined and standalone candidate projections agree")
	var candidate: Dictionary = snapshot.lobby[0]
	var candidate_id := String(candidate.id)
	candidate.talent.hp = -1.0
	candidate.hero.name = ""
	check(snapshot.members[candidate_id].talent.hp > 0 and not String(snapshot.members[candidate_id].hero.name).is_empty(),
		"editing a candidate in a snapshot preserves the independent member sheet")
	check(snapshot.bag == Model.BagShop.snapshot_bag(model), "combined and standalone bag projections agree")
	check(snapshot.shop == Model.BagShop.snapshot_shop(model), "combined and standalone shop projections agree")
	snapshot.bag.targets[0].name = ""
	check(not String(snapshot.forge.equip_targets[0].name).is_empty() and not String(model.hero_of(model.state.roster[0].id).name).is_empty(),
		"bag projection edits stay isolated from forge and live state")

	for row: Dictionary in snapshot.members.values():
		var member: Dictionary = row.display_member
		var mods: Dictionary = row.forge_mods
		var upgraded := member.duplicate()
		upgraded.gear += 1
		var before := Model.Data.stats(member, mods)
		var after := Model.Data.stats(upgraded, mods)
		check(row.stats == before and row.gear_interval_growth == snappedf(before.interval - after.interval, 0.01),
			"growth preview follows displayed stat rounding for %s" % row.slot)


func _test_resource_projections() -> void:
	const Classes = preload("res://scripts/models/roster/five_class_model.gd")
	const Cache = preload("res://scripts/models/game_snapshot_cache.gd")
	var model := Classes.new()
	var domains := ["common", "roster", "achievements", "hub"]
	var required := int(Classes.Rules.book.camp_progression.clear_stage[1])
	if required > 0:
		model.state.cleared.append(Model.Data.stage_id(floori(float(required - 1) / Model.Data.STAGES_PER_REGION),
			(required - 1) % Model.Data.STAGES_PER_REGION + 1))
	var cost := int(Classes.Rules.book.buildings.fire[2])
	model.state.wood = cost
	check(not model.project_domains(domains).snapshot.camp.action.ok, "campfire locked before stage six")
	for stage in 6:
		var stage_id := Model.Data.stage_id(stage / 5, stage % 5 + 1)
		if stage_id not in model.state.cleared: model.state.cleared.append(stage_id)
	check(model.project_domains(domains).snapshot.camp.action.ok, "stage six unlocks campfire without tracking")
	check("campfire" not in model.state.camp_hub.guide_tasks.done, "unlock alone does not finish campfire")
	check(model.execute("beginner_guide_visit", "campfire").ok, "learn campfire before quoting wood")
	check(model.project_domains(domains).snapshot.camp.action.ok, "tracking preserves the camp action at unchanged resources")
	for amount in [cost - 1, cost, cost + 1, 0]:
		model.state.wood = amount
		model.state.gold = amount
		var current: Dictionary = model.project_domains(domains).snapshot
		var fresh := GameSnapshotBuilder.build(model, Cache.new(), domains)
		check(current == fresh and current.camp.action.ok == (amount >= cost),
			"resource boundary agrees with cold projection and camp upgrade at %d" % amount)
	var badge := model.project_domains(["bag_badge"])
	check(badge.snapshot.bag_unseen_count == 0 and not badge.revisions.has("forge"),
		"dock badge skips the workshop and full inventory")
	Model.BagShop.add_item(model.state, "makie_inro", 2)
	model.state.inventory.unseen.append("unknown")
	badge = model.project_domains(["bag_badge"])
	check(badge.snapshot.bag_unseen_count == 1 and badge.snapshot.bag_unseen_count == model.project_domains(["bag"]).snapshot.bag.unseen_count,
		"only owned unseen catalog entries count toward the dock badge")
	Model.BagShop.mark_item_seen(model.state, "makie_inro")
	check(model.project_domains(["bag_badge"]).snapshot.bag_unseen_count == 0, "reading the item clears its badge")
	model.action_registry.register_action("upgrade", func(m, _action, _id): return {"balance": m.state.gold}, Callable())
	model.project_domains(["roster"])
	model.state.gold += 1
	check(model.project_domains(["roster"]).snapshot.members.rogue.actions.upgrade.balance == model.state.gold,
		"custom roster offers retain stock dependencies")
	var legacy := Model.new()
	var id := String(legacy.state.roster[0].id)
	var price := int(legacy.availability("upgrade", id).cost)
	for gold in [price - 1, price, 0]:
		legacy.state.gold = gold
		var offer: Dictionary = legacy.project_domains(["roster"]).snapshot.members[id].actions.upgrade
		check(offer == legacy.availability("upgrade", id) and offer.ok == (gold >= price),
			"legacy upgrade affordability tracks exact balance %d" % gold)


func _test_snapshot_revisions() -> void:
	var model := Model.new()
	var initial := model.snapshot()
	var revisions := model.snapshot_revisions()
	initial.bag.targets[0].name = ""
	check(not String(model.snapshot().bag.targets[0].name).is_empty() and model.snapshot_revisions() == revisions,
		"cached projections stay detached and identical snapshots keep their revisions")

	model.state.game_seconds += 1.0
	model.snapshot()
	var clock_revisions := model.snapshot_revisions()
	var expected := revisions.duplicate()
	expected.clock += 1
	check(clock_revisions == expected, "sub-day clock changes leave other snapshot domains clean")

	model.set_expedition_party_locked(0, true)
	var locked := model.snapshot()
	var locked_revisions := model.snapshot_revisions()
	check(locked.forge.equip_targets[0].locked and locked_revisions.forge > clock_revisions.forge
		and locked_revisions.bag > clock_revisions.bag and locked_revisions.neighbors == clock_revisions.neighbors,
		"runtime expedition locks refresh forge and its dependent bag projection")

	var saved := model.export_state()
	saved.gold += 50
	model.restore_state(saved)
	check(model.snapshot().gold == saved.gold and model.snapshot_revisions().common > locked_revisions.common,
		"restoring a save refreshes affected cached projections")
	var member_id := String(model.state.roster[0].id)
	var gear_rev := int(model.snapshot_revisions().roster_equipment)
	var original: Dictionary = model.project_domains(["roster"]).snapshot.members[member_id].forge_mods
	model.state.wood += 1
	model.project_domains(["roster"])
	check(model.snapshot_revisions().roster_equipment == gear_rev, "wood changes preserve the equipment projection")
	model.state.camp_hub.decree = "martial"
	var updated: Dictionary = model.project_domains(["roster"]).snapshot.members[member_id].forge_mods
	check(updated != original and model.snapshot_revisions().roster_equipment > gear_rev,
		"changing the camp decree invalidates equipment and roster modifiers")

	# Issue #41: camp_forage, inventory, camp_hub & displayed_curios cache invalidation.
	var c_model := Model.new()
	c_model.state.camp = 6
	var s0 := c_model.snapshot()
	var r0 := c_model.snapshot_revisions()
	check(int(s0.bag.counts.get("fish", 0)) == 0, "cache #41: initial bag has zero fish")
	c_model.execute("forage_fish", "1@0@2@600@0")
	var s1 := c_model.snapshot()
	var r1 := c_model.snapshot_revisions()
	check(int(s1.bag.counts.get("fish", 0)) == 1 and r1.bag > r0.bag and r1.shop > r0.shop
		and (s1.shop.sell_rows as Array).any(func(row: Dictionary) -> bool: return String(row.get("kind", "")) == "fish"),
		"cache #41: fishing invalidates bag and shop caches immediately")

	var fish_id := String((s1.camp_forage.fish_bag as Dictionary).keys()[0])
	c_model.execute("forage_toggle_lock_fish", fish_id)
	var s2 := c_model.snapshot()
	var r2 := c_model.snapshot_revisions()
	check(r2.bag > r1.bag and r2.shop > r1.shop
		and not (s2.shop.sell_rows as Array).any(func(row: Dictionary) -> bool: return String(row.get("kind", "")) == "fish"),
		"cache #41: locking fish invalidates bag and shop caches immediately")

	check(not bool(s2.camp_npcs.get("has_red_knot", true)), "cache #41: neighbors initially reports no red_string_knot")
	Model.BagShop.add_item(c_model.state, "red_string_knot", 1)
	var s3 := c_model.snapshot()
	var r3 := c_model.snapshot_revisions()
	check(bool(s3.camp_npcs.get("has_red_knot", false)) and r3.neighbors > r2.neighbors,
		"cache #41: acquiring red_string_knot invalidates neighbors snapshot cache")

	var npc_id: String = s3.camp_npcs.items[0].id
	var npc_row: Dictionary = s3.camp_npcs.items[0].duplicate(true)
	check(s3.camp_npcs.by_id[npc_id] == npc_row, "neighbor index matches the detached rows")
	s3.camp_npcs.by_id[npc_id].gift_cost.clear()
	s3.camp_npcs.items.clear()
	var fresh := c_model.project_domains(["neighbors"])
	check(fresh.snapshot.camp_npcs.items[0] == npc_row and fresh.snapshot.camp_npcs.by_id[npc_id] == npc_row
		and not c_model.project_domains(["neighbors"], fresh.revisions).snapshot.has("camp_npcs"),
		"caller mutations never leak into cached neighbors or unchanged projections")
	var cost_harvest := int(s3.recruit_cost)
	var power_harvest := int(s3.members["knight"].power)
	c_model.execute("camp_decree", "talent")
	var s4 := c_model.snapshot()
	var r4 := c_model.snapshot_revisions()
	check(int(s4.recruit_cost) < cost_harvest and r4.roster > r3.roster,
		"cache #41: switching to talent decree invalidates roster cache and updates recruit_cost")
	c_model.execute("camp_decree", "martial")
	var s5 := c_model.snapshot()
	var r5 := c_model.snapshot_revisions()
	check(int(s5.members["knight"].power) > power_harvest
		and float(s5.members["knight"].forge_mods.atk_mult) > 1.039
		and r5.roster > r4.roster,
		"cache #41: switching to martial decree invalidates roster cache and updates member combat power")

	var m_model := Model.new()
	m_model.state.metals = 0
	Model.BagShop.add_item(m_model.state, "trinket_rare_moonorb", 1)
	m_model.tick(1.0)
	var mult_before: float = m_model._production_clock.metal_multiplier
	m_model.execute("bag_display_curio", "trinket_rare_moonorb")
	m_model.tick(1.0)
	var mult_after: float = m_model._production_clock.metal_multiplier
	check(mult_after > mult_before + 0.01,
		"cache #41: displaying metal_speed curio invalidates CampProduction.Clock modifier cache immediately")


func _test_notification_service_and_logger() -> void:
	var svc := AppServices.new()
	var shown_toasts: Array[Dictionary] = []
	var shown_slips: Array[String] = []
	svc.notifications.bind_presenters(
		func(text: String, level: StringName) -> void:
			shown_toasts.append({"text": text, "level": level}),
		func(title: String, _sub: String, _tex: Texture2D, _acc: Color, _dur: float) -> void:
			shown_slips.append(title)
	)

	check(svc.notifications.notify("保存失败：磁盘已满"), "NotificationService delivers critical message")
	check(shown_toasts.size() == 1 and shown_toasts[0].level == NotificationService.LEVEL_CRITICAL, "NotificationService auto-classifies critical level")
	check(not svc.notifications.notify("保存失败：磁盘已满"), "NotificationService deduplicates identical message within cooldown")
	check(svc.notifications.notify("已保存旅团进度", &"", "save_ok", 0), "dedupe_ms=0 allows immediate distinct delivery")
	check(svc.notifications.post_slip("春分", "昼夜均分"), "NotificationService posts seasonal slip")
	check(shown_slips == ["春分"] and svc.notifications.history().size() == 3, "NotificationService records toast & slip history ring")

	# GameLogger auto-traces bus notifications, navigation, and actions + exports diagnostic JSON
	svc.bus.emit_page_navigated("camp", "forge")
	svc.logger.warn(&"qa", "synthetic warning", {"step": 1})
	var nav_logs := svc.logger.entries(GameLogger.Level.INFO, &"navigation")
	check(nav_logs.size() == 1 and nav_logs[0].message == "camp -> forge", "GameLogger auto-traces page navigation events")
	var warn_logs := svc.logger.entries(GameLogger.Level.WARN, &"qa")
	check(warn_logs.size() == 1, "GameLogger filters by min_level and domain")

	var diag_path := "user://core_services_diag_%d.json" % OS.get_process_id()
	check(svc.export_diagnostic_bundle(diag_path, {"probe": "ok"}) == OK, "AppServices exports diagnostic JSON bundle")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(diag_path))
	check(parsed.has("recent_logs") and parsed.has("context") and parsed.context.active_page == "forge" and parsed.context.probe == "ok", "diagnostic bundle preserves active page, context, and structured logs")
	DirAccess.remove_absolute(diag_path)

	svc.dispose()


func _test_logging_2_0() -> void:
	# 1. PII / home-path redaction and sensitive-key scrubbing
	var masked_mac := GameLogger.sanitize_text("failed at /Users/alice/Documents/save.json")
	var masked_win := GameLogger.sanitize_text("failed at C:\\Users\\bob\\AppData\\save.json")
	check(not masked_mac.contains("alice") and masked_mac.contains("<USER_HOME>"), "GameLogger masks macOS home paths")
	check(not masked_win.contains("bob") and masked_win.contains("<USER_HOME>"), "GameLogger masks Windows home paths")
	var scrubbed: Variant = GameLogger.sanitize_value({"raw_save": "{\"gold\":999}", "note": "/home/carol/x"})
	check(scrubbed.raw_save == "<redacted>" and not String(scrubbed.note).contains("carol"),
		"GameLogger redacts sensitive keys and nested paths")

	# 2. 5-second rate-limit dedupe + auto_error_callback cooldown + recent_errors
	var svc := AppServices.new()
	for i in 5:
		svc.logger.warn(&"dedupe_qa", "repeated_warn", {"step": 1})
	var deduped := svc.logger.entries(GameLogger.Level.WARN, &"dedupe_qa")
	check(deduped.size() == 1 and int(deduped[0].get("suppressed", 0)) == 4
		and int(svc.logger.counts().get("suppressed_duplicates", 0)) >= 4,
		"GameLogger deduplicates repeated entries within 5s window and counts suppressed duplicates")

	var auto_dump_hits := [0]
	svc.logger.auto_error_callback = func(_entry: Dictionary) -> void:
		auto_dump_hits[0] += 1
	svc.logger.error(&"qa_err", "synthetic_err_1", {"code": 1})
	svc.logger.error(&"qa_err", "synthetic_err_2", {"code": 2})
	var report := svc.logger.build_diagnostic_report()
	check(auto_dump_hits[0] == 1 and not String(report.get("session_id", "")).is_empty()
		and (report.get("recent_errors", []) as Array).size() >= 2,
		"GameLogger fires auto_error_callback with cooldown and reports recent_errors + session_id")

	# 3. Godot 4.7 native EngineLoggerBridge via OS.add_logger / OS.remove_logger
	check(svc.attach_engine_logger(), "AppServices attaches EngineLoggerBridge via OS.add_logger()")
	push_warning("logging_2_0_bridge_probe")
	var eng_warns := svc.logger.entries(GameLogger.Level.WARN, &"engine")
	var found_probe := false
	var has_bt := false
	for e in eng_warns:
		if String(e.get("message", "")).contains("logging_2_0_bridge_probe"):
			found_probe = true
			var ctx_dict: Dictionary = e.get("context", {})
			has_bt = ctx_dict.get("backtrace", []) is Array and not (ctx_dict.get("backtrace", []) as Array).is_empty()
	check(found_probe and has_bt, "EngineLoggerBridge captures engine warnings with ScriptBacktrace frames")
	svc.detach_engine_logger()

	# 4. Rotating JSONL session file logging (capped at MAX_LOG_FILES)
	var log_dir := "user://test_logs_%d" % Time.get_ticks_usec()
	var last_file := ""
	for s in range(GameLogger.MAX_LOG_FILES + 2):
		var gl := GameLogger.new()
		gl.session_id = "20261201-00000%d-test" % s
		check(gl.enable_file_logging(log_dir) == OK, "GameLogger enables session JSONL file logging")
		last_file = gl.active_log_path()
		gl.info(&"lifecycle", "session_tick", {"idx": s, "path": "/Users/secret/file.json"})
		gl.dispose()
	var kept: Array[String] = []
	for fname in DirAccess.get_files_at(log_dir):
		if String(fname).begins_with("session-") and String(fname).ends_with(".jsonl"):
			kept.append(String(fname))
	check(kept.size() == GameLogger.MAX_LOG_FILES, "GameLogger rotates and caps session JSONL files at MAX_LOG_FILES")
	var last_text := FileAccess.get_file_as_string(last_file).strip_edges()
	var first_line: Variant = JSON.parse_string(last_text.split("\n")[0]) if not last_text.is_empty() else null
	check(first_line is Dictionary and first_line.has("ts") and first_line.has("session")
		and not last_text.contains("secret"),
		"session JSONL writes valid timestamped records with PII masked")
	for fname in DirAccess.get_files_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(String(fname)))
	DirAccess.remove_absolute(log_dir)

	svc.dispose()


func _test_gameplay_diagnostic_bundle() -> void:
	var svc := AppServices.new()
	var path := "user://diagnostics-save-%d.json" % OS.get_process_id()
	var report_path := path + ".report"
	var fixture := FileAccess.get_file_as_string("res://tests/fixtures/saves/v5.json")
	var store := SaveStore.new(path, svc.logger)
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "diagnostics open a test save")
	if file == null:
		svc.dispose()
		return
	file.store_string(fixture)
	file.close()
	var state := store.read()
	check(not state.is_empty() and store.write(state) == OK, "diagnostics create a valid recovery copy")
	file = FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "diagnostics can damage the test primary")
	if file != null:
		file.store_string("{invalid")
		file.close()
	check(not store.read().is_empty(), "diagnostics recover the historical backup")

	var model := Model.new()
	var blocked_path := path + ".missing/progress.json"
	var controller := Controller.new(model, SaveStore.new(blocked_path, svc.logger), Preferences.new(), svc)
	var view := Framework.StubView.new()
	controller.attach_view(view, false)
	check(not controller.save(false) and view.save_failed, "diagnostics handle a failed primary write")
	controller.dispose()
	view.free()
	# The future version uses the isolated fixture, leaving the recovery copy available.
	file = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		var future: Dictionary = JSON.parse_string(fixture)
		future["version"] = SaveStore.CURRENT_VERSION + 1
		file.store_string(JSON.stringify(future))
		file.close()
	check(store.read().is_empty() and not store.writable, "diagnostics preserve a future save")

	model.state.camp = 8
	model.state.party = ["knight", "ranger", "cleric"]
	var provider := ExpeditionProvider.new(model, 0, svc.logger)
	provider.auto_repeat = false
	provider._seed = 7
	provider.request_stage(Expedition.stage_id_at(0))
	var gold_before: int = model.state.gold
	svc.bus.emit_page_navigated("camp", "expedition")
	provider.request_start()
	for step in 60 * 400:
		if not provider.run.active():
			break
		provider.tick(1.0 / 60.0)
	check(svc.export_diagnostic_bundle(report_path) == OK, "export includes real gameplay logs")
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(report_path))
	var records := {}
	for entry: Dictionary in report.get("recent_logs", []):
		records[entry.message] = entry.get("context", {})
	check(records.get("Save migrated", {}).get("from_version") == 5
		and records.get("Save migrated", {}).get("to_version") == SaveStore.CURRENT_VERSION,
		"bundle records the migration path")
	check(records.get("Save recovered from backup", {}).get("reason") == "primary_invalid",
		"bundle explains why the backup was selected")
	check(records.get("Save write failed", {}).get("phase") == "stage_primary", "bundle records the failed write phase")
	check(records.get("Primary save version protected", {}).get("version") == SaveStore.CURRENT_VERSION + 1,
		"bundle identifies unsupported save versions")
	check(records.get("camp -> expedition", {}).get("to") == "expedition", "bundle records navigation")
	check(records.get("Battle started", {}).get("seed") == 7, "bundle records the battle seed")
	var settlement: Dictionary = records.get("Battle settled", {})
	check(settlement.get("outcome") == "victory" and settlement.get("stage_id") == Expedition.stage_id_at(0)
		and settlement.get("gold") == int(model.state.gold) - gold_before,
		"bundle records the outcome and actual reward")
	check(not JSON.stringify(report).contains(path), "bundle omits the save path")
	for suffix in ["", ".bak", ".tmp", ".damaged", ".report"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	svc.dispose()


func _test_engineering_primitives_and_hygiene() -> void:
	# CopyFormat single-source formatting
	check(CopyFormat.amount_exact(1234567, true) == "1,234,567" and CopyFormat.amount_exact(-4200, true) == "-4,200", "CopyFormat.amount_exact formats grouped ASCII integers")
	check(CopyFormat.amount_short_exact(82000) == "82k" and CopyFormat.amount_short_exact(12500) == "12.5k" and CopyFormat.amount_short_exact(3447055) == "3447055", "CopyFormat.amount_short_exact never invents rounded precision")

	# Unified Typography single source
	check(UI.Typography.PLAQUE != null and UI.Typography.NUMERAL_SERIF != null, "Typography exposes PLAQUE and NUMERAL_SERIF masters")
	var capped_level := CopyFormat.level_with_cap(10, 10)
	var level_font := UI.Typography.level_font()
	var current_width := level_font.get_string_size("10", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var fraction_width := level_font.get_string_size("10/10", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var expected_width := UI.Typography.level_width(10, 11) - current_width + fraction_width
	check(capped_level == "Lv 10/10" and is_equal_approx(UI.Typography.text_width(UI.Typography.CAPTION, capped_level, 11), expected_width), "capped level measures both numbers and the slash in the shared level font")
	var theme := UI.create()
	for variation: StringName in [&"CaptionQuietButton", &"QuietButton", &"UtilityButton", &"CheckButton"]:
		var normal := theme.get_stylebox(&"normal", variation)
		var hover := theme.get_stylebox(&"hover", variation)
		check(normal.get_margin(SIDE_LEFT) == hover.get_margin(SIDE_LEFT)
			and normal.get_margin(SIDE_RIGHT) == hover.get_margin(SIDE_RIGHT),
			"%s reserves the same text width before and during hover" % variation)

	# UI.make_box lightweight factory
	var box := UI.make_box(Color("faf4e6"), Color("927858"), 4, 1, 10.0, 6.0)
	check(box.border_width_left == 1 and box.corner_radius_top_left == 4 and is_equal_approx(box.content_margin_left, 10.0), "UI.make_box constructs configured StyleBoxFlat")
	check(box == UI.make_box(Color("faf4e6"), Color("927858"), 4, 1, 10.0, 6.0)
		and box != UI.make_box(Color("faf4e6"), Color("927858"), 4, 1, 10.0, 7.0),
		"flat styles share resources only when their visual properties match")
	var private_box := box.duplicate() as StyleBoxFlat
	private_box.bg_color = Color.RED
	check(box.bg_color == Color("faf4e6"), "dynamic tinting uses a private copy")
	PresentationCaches.clear_all()
	check(box != UI.make_box(Color("faf4e6"), Color("927858"), 4, 1, 10.0, 6.0), "registry drops interned styles between sessions")

	var popup := Window.new()
	popup.hide()
	root.add_child(popup)
	var effect := Control.new()
	popup.add_child(effect)
	MotionGuard.bind(effect, func(): MotionGuard.sync(effect, true))
	check(not effect.is_processing(), "motion guard stops a visible control inside a hidden window")
	popup.show()
	check(effect.is_processing(), "opening the window resumes the control")
	effect.hide()
	check(not effect.is_processing(), "hidden page stops the control inside the open window")
	popup.free()

	# UIMotion safe tween restart / kill
	var dummy := Control.new()
	root.add_child(dummy)
	var t1 := UIMotion.restart_tween(dummy, &"probe")
	var t2 := UIMotion.restart_tween(dummy, &"probe")
	check(t1 != t2 and not t1.is_valid() and t2.is_valid(), "UIMotion.restart_tween kills prior tween in same slot before creating next")
	UIMotion.kill_tween(dummy, &"probe")
	check(not t2.is_valid(), "UIMotion.kill_tween cleanly terminates slot tween")
	dummy.free()

	# Static caches & cleanup
	var r1 := BoardArtRenderer.new()
	var r2 := BoardArtRenderer.new()
	check(r1._assets == r2._assets and not r1._assets.is_empty(), "BoardArtRenderer shares parsed manifest cache across instances")
	WindowShadow.clear_cache()

	# Non-runtime root folders protected by .gdignore
	for ignored_dir in ["archive", "docs", "tools/sprite_cleanup/forge"]:
		check(FileAccess.file_exists("res://%s/.gdignore" % ignored_dir), "%s/.gdignore prevents Godot scanning and UID duplicates" % ignored_dir)
	for legacy_dir: String in ["outputs", "artifacts"]:
		var path := "res://" + legacy_dir
		check(not DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path.path_join(".gdignore")),
			"%s is absent or excluded from Godot scanning" % legacy_dir)


func _test_modifier_and_reward_pipeline() -> void:
	var ordered := Modifiers.evaluate({"hp": 100.0}, [
		Modifiers.entry(&"gear", &"hp", &"add", 20.0),
		Modifiers.entry(&"oil", &"hp", &"pct", 0.25),
		Modifiers.entry(&"other", &"hp", &"mul", 2.0),
	])
	check(is_equal_approx(ordered.hp, 300.0), "modifier pipeline applies stacking in input order")
	var model := Model.new()
	var id := String(model.state.party[0])
	var member: Dictionary = model.member_by_id(id)
	var forge := Forge.ensure_state(model.state)
	forge.team_oils[0] = {"id": "ironwax", "charges": 2}
	var profile := Forge.combat_profile(model.state, id, model.archetype_of(id), 0)
	var without_oil: Dictionary = model.combat_mods_for(id, -1)
	check(profile.totals == without_oil and profile.entries == model.snapshot().members[id].modifier_entries,
		"legacy oil state cannot modify stats or traceable modifiers")
	check(Forge.inscription_effect_text(model.state, "ember", 3, "knight").is_empty(),
		"retired inscriptions expose no attack bonus")
	var mods := {id: profile.totals}
	var deploy := Expedition.preview_deployment_snapshot(0, [id], model.state.roster, {}, model.state.slots, {}, mods)
	var battle := Expedition.new()
	var errors: Array[String] = battle.begin(0, [id], model.state.roster, 101, {}, model.state.slots, mods)
	check(errors.is_empty() and not deploy.is_empty(), "battle and deployment accept the same team modifiers")
	if errors.is_empty() and not deploy.is_empty():
		var preview_unit: Dictionary = deploy.units[0]
		var definition := StatMapper.definition(model.archetype_of(id), member, profile.totals)
		if Expedition.CoreSwitch.enabled() and not member.has("five"):
			# PvE v2 applies armor to damage instead of folding it into HP.
			var base := StatMapper.baseline(StatMapper.battle_class(model.archetype_of(id)))
			definition.hp = base.hp * Model.Data.growth_multipliers(member, profile.totals).hp
		var live: Array = battle.snapshot().units
		var matching := live.filter(func(unit): return unit.id == preview_unit.id)
		check(not matching.is_empty() and is_equal_approx(float(preview_unit.hp), float(definition.hp))
			and is_equal_approx(float(preview_unit.hp), float(matching[0].hp)),
			"deployment health agrees with mapped battle-entry health")
	battle.close()
	model.state.metals = Model.Data.METAL_CAP - 1
	model.BagShop.add_item(model.state, "makie_inro", model.BagShop.MAX_STACK - 1)
	var receipt := Rewards.grant(model, {"gold": 8, "materials": {"wood": 3, "iron": 4},
		"metals": 3, "items": {"makie_inro": 2}}, "stage", {"note": "fixture", "day": 2})
	var daily: Dictionary = model.state.daily_logs["2"]
	check(receipt.metals == 1 and receipt.metals_overflow == 2 and receipt.items.makie_inro == 1
		and daily.gold == 8 and daily.wood == 3 and daily.iron == 4 and daily.metals == 1,
		"reward receipt and daily log carry actual credited amounts after caps")
	var standard := Rewards.grant(model, {"gold": 2}, "fixture")
	var current_day := str(model.journey_day())
	check(standard.source == "fixture" and model.state.daily_logs[current_day].gold == 2,
		"new reward sources opt in to daily accounting by default")


func _test_historical_save_fixtures() -> void:
	var prefix := "user://schema-fixture-%d" % Time.get_ticks_usec()
	for version in range(5, SaveStore.CURRENT_VERSION + 1):
		var path := "%s-v%d.json" % [prefix, version]
		var fixture := FileAccess.get_file_as_bytes("res://tests/fixtures/saves/v%d.json" % version)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			check(false, "cannot stage migration sample")
			continue
		file.store_buffer(fixture)
		file.close()
		var store := SaveStore.new(path)
		var restored := store.read()
		var label := "v%d save fixture" % version
		check(not restored.is_empty(), label + " loads through SaveStore")
		if not restored.is_empty():
			if version <= 6:
				check(restored.slots.cleric.visual == "Humans/Knight/Paladin" and restored.slots.cleric.archetype == "knight",
					label + " preserves the implicit Paladin identity under his current job")
			check(restored.version == SaveStore.CURRENT_VERSION and restored.gold == 1234 + version
				and restored.wood == 76 and restored.metals == 2 and restored.materials.iron == 12
				and restored.roster[0].level == 5 and restored.roster[0].gear == 2
				and restored.slots.size() == 12 and restored.party_b.is_empty()
				and restored.squad_presets[1].get("party", []) == (["cleric"] if version >= 11 else [])
				and restored.forge.doctrines.tempering == int(version >= 12)
				and int(restored.inventory.items.get("makie_inro", 0)) == (2 if version >= 14 else 0)
				and restored.inventory.locked_items.has("makie_inro") == (version >= 15)
				and restored.inventory.displayed_curios.has("makie_inro") == (version >= 15),
				label + " preserves assets and applicable progression")
			var expected_production: Dictionary = {"camp": 12.5, "material_cycles": 1, "gold_bonus": 0.25,
				"wood_bonus": 0.375, "material_bonus": 0.5} if version >= 16 else SaveStore.Format.CAMP_PRODUCTION_DEFAULT
			check(restored.camp_production == expected_production, label + " restores production progress")
			var ok := store.write(restored) == OK
			var reread := SaveStore.new(path).read()
			restored.erase("last_seen")
			reread.erase("last_seen")
			check(ok and reread == restored, label + " round-trips after migration")
		for suffix in ["", ".bak", ".tmp", ".damaged"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)


func _test_corrupt_and_boundary_saves() -> void:
	var prefix := "user://corrupt-save-%d" % Time.get_ticks_usec()
	# 1) Truncated JSON and non-dictionary JSON fail closed without crashing
	for tag_and_bytes in [
		["truncated", '{"version":16,"gold":500'.to_utf8_buffer()],
		["array_root", "[1,2,3]".to_utf8_buffer()],
		["empty", PackedByteArray()],
	]:
		var tag: String = tag_and_bytes[0]
		var payload: PackedByteArray = tag_and_bytes[1]
		var path := "%s-%s.json" % [prefix, tag]
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(payload)
			f.close()
		var store := SaveStore.new(path)
		var restored := store.read()
		check(restored.is_empty(), "corrupt save (%s) fails closed to empty state without crashing" % tag)
		for suffix in ["", ".bak", ".tmp", ".damaged"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	# 2) Negative balances and unknown item IDs are rejected by SaveStore.validate()
	var base := Model.new().export_state()
	var neg_gold := base.duplicate(true)
	neg_gold.gold = -999
	check(SaveStore.validate(neg_gold).is_empty(), "boundary save rejects negative gold balance")
	var neg_wood := base.duplicate(true)
	neg_wood.wood = -10
	check(SaveStore.validate(neg_wood).is_empty(), "boundary save rejects negative wood balance")
	var bad_ver := base.duplicate(true)
	bad_ver.version = "not_a_number"
	check(SaveStore.validate(bad_ver).is_empty(), "boundary save rejects non-numeric schema version")
	var bad_item := base.duplicate(true)
	bad_item.inventory.items = {"totally_unknown_item_id_xyz": 3}
	check(SaveStore.validate(bad_item).is_empty(), "boundary save rejects unknown inventory item IDs")


func _test_save_write_protection() -> void:
	var path := "user://write-protection-%d.json" % Time.get_ticks_usec()
	var winner := SaveStore.new(path)
	var state := Model.new().initial_state()
	check(winner.write(state) == OK, "write protection fixture has a primary")
	var stale := SaveStore.new(path)
	var stale_state := stale.read()
	state.gold += 10
	check(winner.write(state) == OK, "first session commits additional progress")
	var primary := FileAccess.get_file_as_bytes(path)
	var backup := FileAccess.get_file_as_bytes(path + ".bak")
	stale_state.gold += 20
	check(stale.replace_with_backup(stale_state, state) == ERR_BUSY and not stale.writable and not stale.warning.is_empty()
		and stale.latest_reset_backup().is_empty(), "stale session cannot reset or create a misleading reset backup")
	check(stale.write(stale_state) == ERR_UNAUTHORIZED and FileAccess.get_file_as_bytes(path) == primary
		and FileAccess.get_file_as_bytes(path + ".bak") == backup, "stale session leaves both saves intact")

	var lock := path + SaveStore.WRITE_LOCK
	var marker := lock.path_join(str(OS.get_process_id()))
	check(DirAccess.make_dir_absolute(lock) == OK, "live write lock fixture is mounted")
	var file := FileAccess.open(marker, FileAccess.WRITE)
	file.close()
	check(winner.write(state) == ERR_BUSY and winner.writable and FileAccess.get_file_as_bytes(path) == primary,
		"active writer lock blocks another save temporarily")
	DirAccess.remove_absolute(marker)
	DirAccess.remove_absolute(lock)
	check(winner.write(state) == OK, "writer can retry after the lock is released")

	file = FileAccess.open(path + ".bak", FileAccess.WRITE)
	var future := JSON.stringify({"version": SaveStore.CURRENT_VERSION + 1, "gold": 999}).to_utf8_buffer()
	file.store_buffer(future)
	file.close()
	var guarded := SaveStore.new(path)
	var workers := WorkerService.new()
	var writer := guarded.autosave_writer()
	var task := workers.submit(writer.write_autosave.bind(state.duplicate(true)))
	workers.wait(task)
	check(guarded.accept_autosave(writer) == ERR_UNAUTHORIZED and not guarded.writable and not guarded.warning.is_empty()
		and FileAccess.get_file_as_bytes(path + ".bak") == future, "background save protects a future backup and reports read-only status")
	workers.dispose()
	var supported_primary := SaveStore.new(path)
	check(supported_primary.read().gold == state.gold and not supported_primary.writable,
		"supported primary is readable alongside a protected future backup")
	DirAccess.remove_absolute(path)
	var only_backup := SaveStore.new(path)
	check(only_backup.write(state) == ERR_UNAUTHORIZED and not only_backup.writable,
		"a future backup is protected even when write is called before read")
	only_backup = SaveStore.new(path)
	check(only_backup.read().is_empty() and not only_backup.writable and only_backup.write(state) == ERR_UNAUTHORIZED
		and not FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path + ".bak") == future,
		"missing primary leaves the future backup intact and the session read-only")
	DirAccess.remove_absolute(path + ".bak")


func _test_production_clock_disk_roundtrip() -> void:
	var path := "user://production-progress-%d.json" % Time.get_ticks_usec()
	var online := Model.new()
	var data := Model.Data
	var period: float = data.CAMP_PERIOD
	online.tick(period * (data.MATERIAL_EVERY_N_CAMP_TICKS - 1) + period - 10.0)
	var partial := online.export_state()
	check(partial.camp_production.camp == period - 10.0
		and partial.camp_production.material_cycles == data.MATERIAL_EVERY_N_CAMP_TICKS - 1,
		"camp export captures both the partial period and material phase")
	check(SaveStore.new(path).write(partial) == OK, "partial camp production saves to disk")
	var restored := SaveStore.new(path).read()
	var resumed := Model.new()
	resumed.restore_state(restored)
	var now := int(restored.last_seen) + 5
	check(resumed.apply_offline(now).gold == 0 and resumed.export_state().camp_production.camp == period - 5.0,
		"short offline interval is retained without paying a full period")
	var paid := resumed.apply_offline(now + 5)
	online.tick(10.0)
	check(paid.gold == data.camp_gold(int(restored.camp)) and resumed.state.wood == online.state.wood
		and resumed.state.materials == online.state.materials
		and resumed.export_state().camp_production.camp == 0.0
		and resumed.export_state().camp_production.material_cycles == 0,
		"offline settlement completes the same production and material period as continuous play")
	check(resumed.apply_offline(now + 5).gold == 0, "replaying the same offline interval pays nothing")
	partial.camp_production.camp = period - 0.00000000000001
	check(SaveStore.new(path).write(partial) == OK and SaveStore.new(path).read().camp_production.camp == partial.camp_production.camp,
		"save encoding preserves a remainder immediately below a production boundary")
	var invalid := partial.duplicate(true)
	invalid.camp_production.camp = period
	check(SaveStore.validate(invalid).is_empty(), "current saves reject a full period stored as a remainder")
	invalid.camp_production.camp = 0.0
	invalid.camp_production.material_cycles = data.MATERIAL_EVERY_N_CAMP_TICKS
	check(SaveStore.validate(invalid).is_empty(), "current saves reject a full material phase stored as a remainder")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
