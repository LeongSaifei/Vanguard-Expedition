extends RefCounted
## Coordinates injected gameplay, view and storage; owns no gameplay formulas.
const Actions = preload("res://scripts/controllers/game_actions.gd")
const OnlineSession = preload("res://scripts/controllers/online_session.gd")
const Journey = preload("res://scripts/models/expedition/journey.gd")
var online: OnlineSession
var teams: Array = []
var _pending_runs := []
var _checkpoint_clock := 0.0
var closing := false
var awaiting_account := false
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
signal exit_requested
signal session_reset
signal beginner_guide_requested
var model: RefCounted
var saves: RefCounted
var preferences: RefCounted
var actions: RefCounted
var services: AppServices
var _injected_services: AppServices
var view: Control
var offline_reward := {}
const SAVE_DELAY := 1.5
const SAVE_MAX_WAIT := 10.0
var _save_task := -1
var _save_writer: RefCounted
var _save_dirty := false
var _save_delay := 0.0
var _save_deadline := 0.0
var restoring_preferences := false
var _action_depth := 0
var _refresh_pending := false
## 读档时洗过脏档的话，留一句话给界面（attach_view 时播出去）。
var pollution_notice := ""

func _init(gameplay: RefCounted, storage: RefCounted, display_storage: RefCounted, app_services: AppServices = null) -> void:
	model = gameplay
	saves = storage
	preferences = display_storage
	_injected_services = app_services
	services = app_services
	actions = Actions.new(model)

## Convert once on a playable load, leaving archive reads and read-only sessions untouched.
func _playable_state(saved: Dictionary) -> Dictionary:
	if saved.has("five_class") or not model.has_method("upgrade_legacy"): return saved
	if not saves.has_method("replace_with_backup") or not saves.writable: return saved
	var upgraded: Dictionary = model.upgrade_legacy(saved)
	if saves.replace_with_backup(saved, upgraded, true) != OK: return saved
	return upgraded

func load_progress() -> void:
	_finish_autosave()
	var restored: Dictionary = saves.read()
	if not restored.is_empty():
		model.restore_state(_playable_state(restored))
		# 旧版本在测试期间照常写盘，存档里可能躺着 9.99 亿金币。
		# 那种档不洗回来，玩家会一直卡在"钱花不完、关掉测试也没变化"的状态里 ——
		# 因为关闭测试是把这份脏档还原成它自己。
		# 读档时顺手修，并且立刻落盘，免得下次打开又是一遍。
		var fixed: Dictionary = model.ledger.repair_pollution(model) if "ledger" in model and model.ledger != null else {}
		if not fixed.is_empty():
			saves.write(model.export_state())
			pollution_notice = (GameText.interface("game_controller.load_progress.pollution_notice") % [
				_grouped(int(fixed.get("gold", 0))), _grouped(int(fixed.get("wood", 0))),
				_grouped(int(model.state.gold)), _grouped(int(model.state.wood))])
		if saves.has_method("read_runs") and saves.path == OnlineSession.Store.DEFAULT_PATH:
			var records: Array = saves.read_runs()
			if Journey.valid(model.state, records):
				_pending_runs = records
		offline_reward = model.apply_offline(int(Time.get_unix_time_from_system()))
		if int(offline_reward.get("seconds", 0)) > 0:
			_queue_save()

	if "calendar" in model:
		_apply_gameplay_preferences(preferences.read())


func attach_teams(providers: Array) -> void:
	teams = providers
	_resume_runs(_pending_runs)
	_pending_runs = []


func _resume_runs(records: Array) -> void:
	if records.is_empty() or not model.state.has("five_class"):
		return
	if not Journey.restore(model, teams, records):
		view.show_message(GameText.battle_ui("race.resume_failed"))


func _apply_gameplay_preferences(values: Dictionary, festival := "", event := "") -> void:
	model.calendar.apply_gameplay_settings(values, festival, event)
	model.calendar.normalize_gameplay_origin(float(model.state.game_seconds))


## 千分位。统一委托 CopyFormat，只在给玩家看的文案里用，数值本身不经过它。
func _grouped(value: int) -> String:
	return CopyFormat.amount_exact(value, true)

func attach_view(value: Control, load_preferences := true) -> void:
	if is_instance_valid(view):
		dispose()
	view = value
	services = _injected_services if _injected_services != null else AppServices.of(view)
	if services != null and view.has_method("bind_services"):
		view.bind_services(services)
	if model.has_method("project_domains") and view.has_method("bind_snapshot_source"):
		view.bind_snapshot_source(Callable(model, "project_domains"))
	view.action_requested.connect(request_action)
	if view.has_signal("online_requested"):
		view.online_requested.connect(_online_command)
	view.save_requested.connect(save.bind(true))
	view.new_game_requested.connect(new_game)
	view.restore_requested.connect(restore_backup)
	view.quit_requested.connect(request_quit)
	view.preferences_changed.connect(save_preferences)
	view.economy_test_requested.connect(set_economy_test)
	view.economy_repair_requested.connect(repair_test_pollution)
	if view.has_signal("export_save_requested"):
		view.export_save_requested.connect(export_save_to_path)
	if view.has_signal("import_save_requested"):
		view.import_save_requested.connect(import_save_from_path)
	model.changed.connect(_on_model_changed)
	model.message.connect(view.show_message)
	view.offline_reward = offline_reward.duplicate(true)
	# 只有真的存在重置备份时才让"恢复"按钮亮起来，免得玩家点了才被告知没有备份。
	_refresh_backup_info()
	if load_preferences:
		restoring_preferences = true
		var stored: Dictionary = preferences.read()
		if "calendar" in model:
			_apply_gameplay_preferences(stored)
		view.apply_preferences(stored)
		restoring_preferences = false
		# Anchor the first camp date even if the player never edits a setting.
		if not stored.has("camp_environment"):
			save_preferences(view.get_preferences())
	refresh()
	view.show_message(GameText.interface("game_controller.attach_view"))
	if not saves.warning.is_empty():
		view.show_message(saves.warning)
	elif not awaiting_account and int(offline_reward.get("seconds", 0)) >= 60:
		view.show_offline()
	# 洗过脏档要说出来：玩家刚看到过 9.99 亿，突然变成几十，必须知道发生了什么。
	if not pollution_notice.is_empty():
		view.show_message(pollution_notice)
		pollution_notice = ""

func restore_login() -> void:
	if FileAccess.file_exists(OnlineSession.LoginStore.PATH):
		_online_command("auto_login", {})


func _online_command(action: String, args: Dictionary) -> void:
	if action == "finish_welcome":
		if not awaiting_account or not is_instance_valid(online) or not online.signed_in():
			return
		awaiting_account = false
		if preferences.mark_account_initialized() != OK:
			view.show_message(GameText.interface("game_controller.save_preferences"))
		if not FileAccess.file_exists(saves.path):
			save(false)
		if int(offline_reward.get("seconds", 0)) >= 60:
			view.show_offline.call_deferred()
		# A first install can restore a cloud save written before its first battle.
		var guide := BeginnerGuide.evaluate_state(model.state)
		online.finish_welcome(guide.visible and guide.completed == 0)
		return
	if not is_instance_valid(online):
		online = OnlineSession.new()
		online.host = weakref(self)
		online.workers = services.workers if services != null else null
		view.add_child(online)
		online.presented.connect(view.online_updated.emit)
		online.frame_updated.connect(view.race_frame.emit)
		online.fresh_login.connect(_on_fresh_login)
	online.command(action, args)


func _on_fresh_login(local_only: bool) -> void:
	# Source builds share one local campaign across PvP accounts.
	if local_only:
		if preferences.account_initialized():
			return
		if preferences.mark_account_initialized() != OK:
			view.show_message(GameText.interface("game_controller.save_preferences"))
	beginner_guide_requested.emit()


func _on_model_changed() -> void:
	if _action_depth == 0:
		_queue_save()
		if is_instance_valid(view) and view.has_method("refresh_battle_settlement"):
			for provider in teams:
				if provider.publishing_settlement and view.refresh_battle_settlement():
					view.update_progress(model.progress())
					return
	refresh()


func refresh() -> void:
	if _action_depth > 0:
		_refresh_pending = true
		return
	_refresh_pending = false
	if is_instance_valid(view):
		if model.has_method("project_domains") and view.has_method("refresh_model_projection"):
			view.refresh_model_projection()
		else:
			view.render(model.snapshot())
		view.update_progress(model.progress())


func _is_economy_test_active() -> bool:
	return "ledger" in model and model.ledger != null and bool(model.ledger.test_mode)


## 经济测试开关。**不写存档**：它是一场测试的旁路，不该跟着进度留下来。
## 关掉进程再打开就是关闭状态，这样"测试时把资源刷满"不会污染正式存档的读数。
func set_economy_test(enabled: bool) -> void:
	_finish_autosave()
	if "ledger" in model and model.ledger != null:
		model.ledger.set_test_mode(model, enabled)
	refresh()

func request_action(action: String, id: String) -> void:
	if awaiting_account:
		return
	if view.has_active_dialog():
		return
	perform(action, id)

func perform(action: String, id: String) -> Dictionary:
	# Revalidate every command at execution, including immediate drag/drop changes.
	_action_depth += 1
	var result: Dictionary = actions.perform(action, id)
	_action_depth -= 1
	# A changed signal used to present the state before saving. Keep that order,
	# but render the completed command only once, including nested changes.
	var refreshed := _action_depth == 0 and _refresh_pending
	if refreshed:
		refresh()
	if result.ok:
		if is_instance_valid(online):
			online.local_action()
		_queue_save(true)
	else:
		view.show_message(result.reason)
	if not refreshed:
		refresh()
	if result.ok and is_instance_valid(view) and view.has_method("play_action_success"):
		view.play_action_success(action, id)
	var has_npc_feedback := action == "npc_interact" or ((action == "bag_use" or action == "forage_gift_fish" or action == "forage_feed_cat") and not String(result.get("npc_id", "")).is_empty())
	if result.ok and has_npc_feedback:
		if services != null and services.bus != null:
			services.bus.emit_npc_feedback(result)
		if is_instance_valid(view) and view.has_method("show_npc_interaction_result"):
			view.show_npc_interaction_result(result)
	if result.ok and action == "bag_use":
		if is_instance_valid(view) and view.has_method("show_bag_use_result"):
			view.show_bag_use_result(result)
		if result.has("prayer_mode") and is_instance_valid(view) and is_instance_valid(view.camp_dock):
			if view.camp_dock.has_method("set_weather_prayer"):
				view.camp_dock.set_weather_prayer(String(result.prayer_mode))
	return result

func tick(delta: float) -> void:
	if _save_task >= 0 and not services.workers.is_running(_save_task):
		_finish_autosave()
	view.tick_display(delta)
	model.tick(delta)
	view.update_progress(model.progress())
	_checkpoint_clock += delta
	if _checkpoint_clock >= 15.0 and not teams.is_empty():
		_checkpoint_clock = 0.0
		if not Journey.capture(teams).is_empty():
			_queue_save()
	if is_instance_valid(online):
		online.sync_tick(delta)
	if not _save_dirty or _is_economy_test_active():
		return
	_save_delay -= delta
	_save_deadline -= delta
	if _save_task < 0 and (_save_delay <= 0.000001 or _save_deadline <= 0.000001):
		_start_autosave()


func _start_autosave() -> void:
	if services == null or services.workers == null or not saves.has_method("autosave_writer"):
		save(false)
		return
	_save_writer = saves.autosave_writer()
	var snapshot: Dictionary = model.export_state()
	var records: Array = []
	if not teams.is_empty() and saves.has_method("write_runs") and saves.path == OnlineSession.Store.DEFAULT_PATH:
		records = Journey.capture(teams).duplicate(true)
	_save_task = services.workers.submit(_save_writer.write_autosave.bind(snapshot, records), Callable(), "autosave")
	if _save_task < 0:
		_save_writer = null
		save(false)
		return
	# Changes after this point belong to the next save, even if this one succeeds.
	_clear_pending_save()


func _finish_autosave() -> void:
	if _save_task < 0:
		return
	services.workers.wait(_save_task)
	_save_task = -1
	var was_writable: bool = saves.writable
	var result: Error = saves.accept_autosave(_save_writer)
	_save_writer = null
	_report_save(result, false, was_writable, true)


func _queue_save(debounce := false) -> void:
	if _is_economy_test_active() or not saves.writable:
		return
	if not _save_dirty:
		_save_dirty = true
		_save_delay = SAVE_DELAY
		_save_deadline = SAVE_MAX_WAIT
	elif debounce:
		_save_delay = SAVE_DELAY


func _clear_pending_save() -> void:
	_save_dirty = false
	_save_delay = 0.0
	_save_deadline = 0.0


func flush_pending_save() -> void:
	_finish_autosave()
	if not awaiting_account and _save_dirty and not _is_economy_test_active() and is_instance_valid(view):
		save(false)


func save(explicit: bool) -> bool:
	_finish_autosave()
	if _is_economy_test_active():
		if explicit:
			view.show_message(GameText.interface("game_controller.save"))
		view.set_save_status(GameText.interface("game_controller.save_2"), false)
		return false
	var was_writable: bool = saves.writable
	var result: Error
	if not teams.is_empty() and saves.has_method("write_runs") and saves.path == OnlineSession.Store.DEFAULT_PATH:
		result = saves.write_runs(model.export_state(), Journey.capture(teams))
	else:
		result = saves.write(model.export_state())
	return _report_save(result, explicit, was_writable, false)


func _report_save(result: Error, explicit: bool, was_writable: bool, background: bool) -> bool:
	if result == OK:
		_checkpoint_clock = 0.0
		if is_instance_valid(online):
			online.local_saved()
	if not saves.writable or (result == OK and not background):
		_clear_pending_save()
	elif result != OK and not (background and _save_dirty):
		_save_dirty = true
		_save_delay = SAVE_MAX_WAIT
		_save_deadline = SAVE_MAX_WAIT
	if result != OK and services != null:
		var phase := String(saves.get("last_write_phase")) if "last_write_phase" in saves else ""
		services.logger.warn(&"save", "Save write failed", {"error": int(result), "manual": explicit, "phase": phase})
	if not is_instance_valid(view):
		return result == OK
	var status := GameText.interface("game_controller.save.status") if result != OK else GameText.interface("game_controller.save_3") + Time.get_time_string_from_system()
	if explicit or (was_writable and not saves.writable):
		if result == OK:
			view.show_message(GameText.interface("game_controller.save_4"))
		else:
			var warning: String = saves.warning
			view.show_message(warning if not saves.writable and not warning.is_empty() else GameText.interface("game_controller.save_5") % result)
	view.set_save_status(status, result != OK)
	return result == OK

func repair_test_pollution() -> void:
	if not ("ledger" in model and model.ledger != null):
		view.show_message(GameText.interface("game_controller.repair_test_pollution"))
		return
	if _is_economy_test_active():
		view.show_message(GameText.interface("game_controller.repair_test_pollution_2"))
		return
	var fixed: Dictionary = model.ledger.repair_pollution(model)
	if fixed.is_empty():
		view.show_message(GameText.interface("game_controller.repair_test_pollution_3"))
		return
	var saved := save(false)
	view.show_message(GameText.interface("game_controller.repair_test_pollution_4") % [
		_grouped(int(fixed.get("gold", 0))), _grouped(int(fixed.get("wood", 0))),
		int(fixed.get("materials", 0)), int(fixed.get("dropped", 0)),
		_grouped(int(model.state.gold)), _grouped(int(model.state.wood)),
		GameText.interface("game_controller.repair_test_pollution_5") if saved else GameText.interface("game_controller.repair_test_pollution_6")])
	refresh()


func _refresh_backup_info() -> void:
	if "backup_info" in view and saves.has_method("latest_reset_backup_info"):
		view.backup_info = saves.latest_reset_backup_info()
		view.restore_available = not view.backup_info.is_empty()
	else:
		view.restore_available = not saves.latest_reset_backup().is_empty()


func _official_progress() -> Dictionary:
	var state: Dictionary = model.export_state()
	if _is_economy_test_active():
		model.ledger.restore_official_assets(state)
	return state


func _switch_session(state: Dictionary, notice: String, records: Array = [], catch_up := false) -> void:
	if is_instance_valid(online):
		online.detach_progress()
	_action_depth += 1
	model.replace_session(_playable_state(state))
	_clear_pending_save()
	offline_reward = model.apply_offline(int(Time.get_unix_time_from_system())) if catch_up else {}
	if view.has_method("prepare_session_reset"):
		view.prepare_session_reset()
	session_reset.emit()
	_action_depth -= 1
	_refresh_backup_info()
	refresh()
	view.reset_session()
	view.show_message(notice)
	_resume_runs(records)


func new_game() -> void:
	if reset_for_new_account(GameText.interface("game_controller.new_game")):
		beginner_guide_requested.emit()


func reset_for_new_account(notice: String) -> bool:
	_finish_autosave()
	var initial: Dictionary = model.initial_state()
	if saves.replace_with_backup(_official_progress(), initial) != OK:
		if is_instance_valid(view):
			view.show_message(saves.warning)
		return false
	_switch_session(initial, notice)
	return true


func restore_backup() -> void:
	_finish_autosave()
	var result: Dictionary = saves.restore_latest()
	if not bool(result.ok):
		_refresh_backup_info()
		refresh()
		view.show_message(String(result.reason))
		return
	_switch_session(result.state, GameText.interface("game_controller.restore_backup") % String(result.file).get_file())


## 导出当前正式进度为独立 JSON 文件（测试模式下阻止导出，避免导出污染数据）。
func export_save_to_path(dest_path: String) -> bool:
	_finish_autosave()
	if _is_economy_test_active():
		view.show_message(GameText.interface("game_controller.export_save_to_path"))
		return false
	if not saves.has_method("export_to_file"):
		view.show_message(GameText.interface("game_controller.export_save_to_path_2"))
		return false
	var err: Error = saves.export_to_file(model.export_state(), dest_path)
	if err == OK:
		view.show_message(GameText.interface("game_controller.export_save_to_path_3") % dest_path.get_file())
		return true
	view.show_message(GameText.interface("game_controller.export_save_to_path_4") % err)
	return false


## 从外部 JSON 文件导入存档：覆盖前自动将当前进度留存为重置备份，校验失败则完全不动当前进度。
func import_save_from_path(src_path: String) -> bool:
	_finish_autosave()
	if not saves.has_method("import_from_file"):
		view.show_message(GameText.interface("game_controller.import_save_from_path"))
		return false
	var result: Dictionary = saves.import_from_file(src_path, _official_progress())
	if not bool(result.ok):
		view.show_message(String(result.reason))
		return false
	_switch_session(result.state, GameText.interface("game_controller.import_save_from_path_2") % src_path.get_file())
	return true

func save_preferences(values: Dictionary) -> void:
	if restoring_preferences:
		return
	var stored := values.duplicate()
	var preview: Array = stored.get("occasion_preview", ["", ""])
	stored.erase("occasion_preview")
	if "calendar" in model:
		var previous: Dictionary = model.camp_calendar_context
		_apply_gameplay_preferences(stored, preview[0], preview[1])
		if previous != model.camp_calendar_context:
			refresh()
	if preferences.write(stored) != OK:
		view.show_message(GameText.interface("game_controller.save_preferences"))

func request_quit() -> void:
	if closing:
		return
	if awaiting_account:
		exit_requested.emit()
		return
	if view.has_active_dialog():
		view.focus_dialog()
		return
	save_preferences(view.get_preferences())
	if save(false):
		if is_instance_valid(online) and online.upload_on_exit():
			closing = true
			view.show_message(GameText.battle_ui("race.handoff"))
		else:
			exit_requested.emit()
	else:
		view.show_modal(GameText.interface("game_controller.request_quit"), GameText.interface("game_controller.request_quit_2"), GameText.interface("game_controller.request_quit_3"), func(): exit_requested.emit(), true)

func dispose() -> void:
	_finish_autosave()
	if is_instance_valid(online):
		online.shutdown()
		online.queue_free()
		online = null
	if model.changed.is_connected(_on_model_changed):
		model.changed.disconnect(_on_model_changed)
	if is_instance_valid(view):
		if view.has_signal("online_requested") and view.online_requested.is_connected(_online_command):
			view.online_requested.disconnect(_online_command)
		if view.has_method("bind_snapshot_source"):
			view.bind_snapshot_source(Callable())
		if model.message.is_connected(view.show_message):
			model.message.disconnect(view.show_message)
		for pair in [[view.action_requested, request_action], [view.save_requested, save.bind(true)],
			[view.new_game_requested, new_game], [view.restore_requested, restore_backup],
			[view.quit_requested, request_quit],
			[view.preferences_changed, save_preferences],
			[view.economy_test_requested, set_economy_test],
			[view.economy_repair_requested, repair_test_pollution]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])
		if view.has_signal("export_save_requested") and view.export_save_requested.is_connected(export_save_to_path):
			view.export_save_requested.disconnect(export_save_to_path)
		if view.has_signal("import_save_requested") and view.import_save_requested.is_connected(import_save_from_path):
			view.import_save_requested.disconnect(import_save_from_path)
	view = null
