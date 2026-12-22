extends Control
## Composition root: choose implementations and connect the MVC objects.
const MacOSMenu = preload("res://scripts/views/shared/shell/macos_menu.gd")
const Model = preload("res://scripts/models/game_model.gd")
const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
const ClassPanel = preload("res://scripts/views/residence/five_class_panel.gd")
const BeginnerGuideCard = preload("res://scripts/views/shared/shell/beginner_guide_card.gd")
const GameplayCatalog = preload("res://scripts/models/gameplay_catalog.gd")
const BattleCoreSwitch = preload("res://scripts/models/expedition/core_switch.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Preferences = preload("res://scripts/services/preferences_store.gd")
const CacheRegistry = preload("res://scripts/services/cache_registry.gd")
const UpdateChecker = preload("res://scripts/services/update_checker.gd")
const GameView = preload("res://scripts/views/shared/shell/game_view.gd")
const GameController = preload("res://scripts/controllers/game_controller.gd")
const ExpeditionController = preload("res://scripts/controllers/expedition_controller.gd")
const ExpeditionProvider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Data = preload("res://scripts/models/game_data.gd")
@onready var view: GameView = $GameView
var services: AppServices
var update_checker: UpdateChecker
var controller: GameController
var expedition_controller: ExpeditionController
## 每队一个 provider：它们各自跑到哪一关、打到第几波都是独立的，只有"同一关不能两队
## 一起打"这一条需要互相知道，靠 `peers` 互指解决（见 expedition_provider.gd::_stage_gate）。
var expedition_providers: Array = []
## 一队的快捷引用。旧调用点（冒烟测试、桌面菜单）还在用它判断"远征是否已接上"。
var expedition_provider: ExpeditionProvider
var _smoke_mode := false
var _bench := OS.get_environment("DUELIST_BATTLE_PROFILE") == "1"
var _samples := PackedInt64Array()
var _submits := PackedInt64Array()
var _last_runs := [0, 0]
var _initial_misses := 0

# Keep the team's existing shell entry points while relocating implementation.
var expedition: VBoxContainer:
	get: return view.expedition
var floating_status: Control:
	get: return view.floating_status
var camp_dock: Control:
	get: return view.camp_dock
var nav: Dictionary:
	get: return view.nav
var actions: RefCounted:
	get: return controller.actions

func _enter_tree() -> void:
	services = AppServices.new()
	AppServices.install(self, services)


func _ready() -> void:
	var release_smoke := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--release-smoke="):
			var expected_dir := argument.trim_prefix("--release-smoke=")
			if OS.has_feature("editor") or not expected_dir.begins_with("duelist-qa-") or OS.get_user_data_dir().get_file() != expected_dir:
				set_process(false)
				push_error("Release smoke requires an exported package with an isolated user directory.")
				get_tree().quit(1)
				return
			release_smoke = true
	var catalog_errors := GameplayCatalog.validation_errors()
	if not catalog_errors.is_empty():
		set_process(false)
		push_error("\n".join(catalog_errors))
		get_tree().quit(1)
		return
	Engine.max_fps = 60
	var smoke := OS.get_cmdline_user_args().has("--smoke-test")
	_smoke_mode = smoke
	if not smoke and not release_smoke and DisplayServer.get_name() != "headless":
		services.attach_engine_logger()
		services.enable_session_logging("user://logs")
		services.logger.auto_error_callback = func(_entry: Dictionary) -> void:
			if services != null:
				services.export_diagnostic_bundle("user://logs/last_error_bundle.json", {"source": "auto_error"})
	services.logger.info(&"lifecycle", "app_ready", {
		"smoke": smoke,
		"release_smoke": release_smoke,
		"display": DisplayServer.get_name(),
	})
	var save_path := "user://ui_smoke_%d.json" % Time.get_ticks_usec() if smoke else BattleCoreSwitch.save_path(SaveStore.DEFAULT_PATH)
	var storage := SaveStore.new(save_path, services.logger)
	var preferences := Preferences.new("user://ui_smoke_settings.cfg") if smoke else Preferences.new()
	var model: Model = Model.new(services.actions) if smoke else ClassModel.new(services.actions)
	if model is ClassModel and save_path != SaveStore.DEFAULT_PATH:
		model.use_camp_clock = true
	controller = GameController.new(model, storage, preferences, services)
	var normal_session := false
	if not smoke:
		controller.load_progress()
		normal_session = not release_smoke and save_path == SaveStore.DEFAULT_PATH \
			and storage.writable and storage.warning.is_empty() and not controller._is_economy_test_active()
		controller.awaiting_account = normal_session and not OS.has_feature("editor") and not preferences.account_initialized()
	# Restore the game clock before preferences restore weather and leaf piles.
	view.bind_snapshot_source(Callable(model, "project_domains"))
	view.refresh_model_projection()
	controller.attach_view(view, not smoke)
	if not smoke:
		var progression := ClassPanel.new()
		progression.name = "FiveClassPanel"
		view.management_window.add_child(progression)
		progression.setup(controller, view)
		if not release_smoke:
			var guide := BeginnerGuideCard.new()
			guide.name = "BeginnerGuideCard"
			view.management_window.add_child(guide)
			guide.setup(controller, view, services, progression)
			controller.beginner_guide_requested.connect(guide.open_after_login, CONNECT_DEFERRED)
	if not smoke and view.start_compact_enabled:
		view._set_compact(true)
	controller.exit_requested.connect(func(): get_tree().quit())
	expedition_controller = ExpeditionController.new(expedition, floating_status)
	controller.session_reset.connect(expedition_controller.reset_session)
	# 远征入口：provider 一绑上，地图上的三个关卡点就活了，
	# 战斗模型也由下面的 _process 按帧推进。开关见 GameData.EXPEDITION_ENABLED。
	if Data.EXPEDITION_ENABLED:
		_setup_expedition_teams()
		controller.attach_teams(expedition_providers)
	services.bus.action_executed.connect(_on_gameplay_action)
	if not smoke and not release_smoke and DisplayServer.get_name() != "headless":
		services.install_performance_monitors({
			"audio_active_voices": func() -> int: return view.ui_audio.active_voice_count() if is_instance_valid(view) and view.ui_audio != null and view.ui_audio.has_method("active_voice_count") else 0,
		})
	var desktop_menu := MacOSMenu.new()
	desktop_menu.name = "MacOSMenu"
	desktop_menu.action_requested.connect(view.handle_desktop_action)
	add_child(desktop_menu)
	if not OS.has_feature("editor"):
		_setup_update_checker(not smoke and not release_smoke and DisplayServer.get_name() != "headless")
	get_tree().auto_accept_quit = false
	if release_smoke:
		_run_release_smoke.call_deferred()
	elif smoke:
		_run_smoke.call_deferred()
	elif controller.awaiting_account:
		GameModalController.show_welcome(view)
	elif normal_session:
		controller.restore_login()

func _setup_update_checker(auto_check: bool) -> void:
	update_checker = UpdateChecker.new()
	update_checker.name = "UpdateChecker"
	add_child(update_checker)
	var settings_page: Variant = view.pages.get("settings") if is_instance_valid(view) and "pages" in view else null
	if settings_page is Node and is_instance_valid(settings_page):
		if settings_page.has_signal("update_check_requested"):
			settings_page.update_check_requested.connect(update_checker.check_for_updates.bind(true))
		if settings_page.has_signal("update_download_requested"):
			settings_page.update_download_requested.connect(update_checker.open_download_page)
		if settings_page.has_method("present_update_state"):
			update_checker.status_changed.connect(settings_page.present_update_state)
	update_checker.update_available.connect(func(info: Dictionary) -> void:
		if services != null and services.notifications != null:
			var tag := String(info.get("tag", ""))
			services.notifications.notify(
				GameText.settings_ui("settings_page.update.toast_available") % tag,
				NotificationService.LEVEL_INFO,
				"update_available:%s" % tag,
				60000
			))
	if auto_check:
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			if is_instance_valid(update_checker):
				update_checker.check_for_updates(false))


## 建 `Data.EXPEDITION_TEAMS` 个 provider 并让它们互相认识。
## 每队一个实例（而不是一个实例跑多条 lane）是刻意的：队伍编号只在"取哪份编队"和
## "关卡占用判定"两处出现，其余逻辑（波次、奖励、结算倒计时）两边完全同源，
## 不会长成"一队走这条路、二队走那条路"的两份实现。
func _setup_expedition_teams() -> void:
	expedition_providers = []
	for index in Data.EXPEDITION_TEAMS:
		expedition_providers.append(ExpeditionProvider.new(controller.model, index, services.logger))
	for provider in expedition_providers:
		provider.peers = expedition_providers
	expedition_provider = expedition_providers[0]
	bind_expedition()


func bind_expedition() -> void:
	expedition_controller.bind_providers(expedition_providers)


func _on_gameplay_action(action: String, _id: String, domain: StringName, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var party_changed := action in ["party", "party_slot", "party_assign", "party_swap_teams"]
	var sync_deploy := party_changed or domain == &"roster"
	var sync_prep := sync_deploy or action == "bag_use" or action == "camp_caravan_buy" \
		or action.begins_with("shop_buy_") or action.begins_with("shop_sell_") \
		or domain in [&"forge", &"camp"]
	if not sync_prep:
		return
	for provider in expedition_providers:
		if sync_deploy:
			provider.sync_deployment_party()
		provider.refresh_preparation()


func _process(delta: float) -> void:
	if controller.closing or controller.awaiting_account:
		return
	controller.tick(delta)
	# 两队各自推进：不在一队身上等另一队，刷关的倒计时也各算各的。
	var timed := _bench and expedition_providers.size() == 2
	if timed:
		for provider in expedition_providers:
			timed = timed and provider.run.active() and not provider.paused
	var started := Time.get_ticks_usec() if timed else 0
	for provider in expedition_providers:
		provider.tick(delta)
	if timed:
		_record_frame(Time.get_ticks_usec() - started)


func _record_frame(elapsed: int) -> void:
	var a: ExpeditionProvider = expedition_providers[0]
	var b: ExpeditionProvider = expedition_providers[1]
	var runs := [a.run.get_instance_id(), b.run.get_instance_id(), a._seed, b._seed, a.playback_speed, b.playback_speed]
	var misses := a.run.underflows() + b.run.underflows()
	if runs != _last_runs:
		_samples.clear()
		_submits.clear()
		_initial_misses = 0
		_last_runs = runs
	_samples.append(elapsed)
	_submits.append(a.board_submit_us + b.board_submit_us)
	if _samples.size() == 600:
		print("DUAL_FRAME ", JSON.stringify({"speeds": [a.playback_speed, b.playback_speed],
			"startup_us": [a.startup_us, b.startup_us], "underflows": misses - _initial_misses,
			"total_us": _distribution(_samples), "regular_submit_us": _distribution(_submits)}))
		_samples.clear()
		_submits.clear()
		_initial_misses = misses


func _distribution(samples: PackedInt64Array) -> Dictionary:
	var total := 0
	var over := 0
	for us: int in samples:
		total += us
		if us > 5000:
			over += 1
	samples.sort()
	return {"avg": total / float(samples.size()), "p95": samples[569],
		"p99": samples[593], "max": samples[-1], "over_5ms": over}

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and controller != null:
		controller.flush_pending_save()
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_instance_valid(view) and view.window_mode.should_wake_on_app_focus():
		view._set_concealed(false)
	if what == NOTIFICATION_WM_ABOUT and is_instance_valid(view):
		view.handle_desktop_action("about")
	if what == NOTIFICATION_WM_CLOSE_REQUEST and controller != null:
		controller.request_quit()

func _exit_tree() -> void:
	if expedition_controller != null:
		expedition_controller.unbind_provider()
	# Providers share this array. Empty it to release their peer references.
	for provider in expedition_providers:
		provider.close_idle()
		provider.run.close()
	expedition_providers.clear()
	expedition_provider = null
	if controller != null:
		controller.dispose()
	AppServices.uninstall(self)
	if services != null:
		if services.logger != null:
			services.logger.info(&"lifecycle", "app_exit")
		services.dispose()
		services = null
	CacheRegistry.clear_all()
	if _smoke_mode:
		_cleanup_smoke_files()


## 冒烟测试的硬上限。测试脚本一旦在某处抛错中断（协程再也不会回来 quit），
## 进程就会带着**真实窗口**一直挂着：屏幕上留一个点了没反应、也关不掉的"游戏"，
## 还会在任务管理器里以 Godot 这个名字混在一堆进程里，根本认不出来。
## 所以到点必须自己收尾 —— 宁可测试报失败，也不能留下一个僵尸窗口。
const SMOKE_TIMEOUT := 300.0


func _run_smoke() -> void:
	const SMOKE_SCRIPT := "res://tests/ui/shared/ui_smoke.gd"
	if not ResourceLoader.exists(SMOKE_SCRIPT):
		push_error("UI smoke test requires the source project.")
		get_tree().quit(1)
		return
	var test := load(SMOKE_SCRIPT) as Script
	var watchdog := get_tree().create_timer(SMOKE_TIMEOUT, true, false, true)
	watchdog.timeout.connect(func():
		push_error("UI_SMOKE_TIMEOUT: 超过 %d 秒仍未结束，强制退出以免留下僵尸窗口" % int(SMOKE_TIMEOUT))
		get_tree().quit(1))
	await test.new().run(self)


func _run_release_smoke() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var camp_ready := is_instance_valid(camp_dock) and camp_dock.is_node_ready()
	var icon := UIIcons.texture_at("resources/gold", 16)
	var resources_ready := icon != null and icon.get_size() == Vector2(16, 16)
	var saved := controller.save(false) and FileAccess.file_exists(controller.saves.path)
	var restored: Dictionary = controller.saves.read() if saved else {}
	if not camp_ready or not resources_ready or int(restored.get("camp", 0)) != controller.model.state.camp:
		push_error("Release smoke failed: camp=%s, resources=%s, save=%s, reload=%s" % [
			camp_ready, resources_ready, saved, not restored.is_empty()])
		get_tree().quit(1)
		return
	print("RELEASE_SMOKE_COMPLETE camp=1 resources=1 save=1 reload=1")
	get_tree().quit()


## 清理这一次冒烟测试自己写出来的临时存档。
## 只删 `ui_smoke_` 前缀的**存档**：
## - 玩家的 expedition_v1.json / interface_settings.cfg 用的是另外两个名字，一个字都不碰；
## - `ui_smoke_settings.cfg` 也以 ui_smoke_ 开头，但它是**跨次复用**的窗口设置，
##   删掉会让下一次从默认几何开始，鼠标点击目标全偏 —— 必须留下。
func _cleanup_smoke_files() -> void:
	for file in DirAccess.get_files_at("user://"):
		var name := String(file)
		if name.begins_with("ui_smoke_") and not name.ends_with(".cfg"):
			DirAccess.remove_absolute("user://" + name)
