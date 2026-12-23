extends RefCounted
## Adapter for the existing UI signals. No stage, reward or battle rules live here.
##
## 多队之后这一层多了一件事：把"第几队"这个维度从 provider 的通道里带上带下。
## 每个队伍一个独立 provider 实例（信号签名保持单队时的样子），这里负责按队伍
## 分发到页面的 `set_*` 与底部的选中队伍。
const Module = preload("res://scripts/contracts/expedition_module.gd")
const Training := preload("res://scripts/models/expedition/training_battle.gd")
var _lessons := {}
var _practice: Training
var _generation := 0
var _practice_elapsed := 0.0
var _connections: Array[Dictionary] = []
var _shared_map_inputs := {}
var providers: Array = []
var page: VBoxContainer
var status: Control

func _init(preparation_page: VBoxContainer, floating_status: Control) -> void:
	page = preparation_page
	status = floating_status
	if page.has_signal("training_requested"):
		page.training_requested.connect(_on_training)


func training_active() -> bool:
	return _practice != null and _practice.active()


func training_buffered(seconds: float) -> bool:
	return not training_active() or _practice.paused or _practice.has_playback_time(seconds * _practice.speed)


func advance_training(seconds: float) -> void:
	if training_active() and not _practice.paused: _on_training("tick", {"delta": seconds})


func _stop_training() -> void:
	if _practice == null: return
	_practice.close()
	_practice = null
	_practice_elapsed = 0.0
	if is_instance_valid(page): page.present_training({})


func _choose_lesson(index: int, keep := false) -> void:
	if _lessons.is_empty(): _lessons = Training.catalogue()
	if index < 0 or index >= _lessons.get("lessons", []).size(): return
	var previous := _practice
	if previous != null: previous.close()
	_generation += 1
	_practice_elapsed = 0.0
	_practice = Training.new()
	_practice.prepare(_lessons, index, _generation)
	if keep and previous != null and previous.lesson == index:
		for cell: Vector2i in previous.cells:
			var row: Dictionary = previous.cells[cell]
			_practice.edit(cell, row.class_id, row.fixed)


## Teaching commands never enter the campaign providers or the player's action queue.
func _on_training(command: String, args: Dictionary) -> void:
	var feedback := ""
	if command == "exit":
		_stop_training()
		return
	if command == "open":
		if _practice != null or page.battle_running: return
		_choose_lesson(0)
	if _practice == null: return
	match command:
		"open": pass
		"lesson":
			if not _practice.active(): _choose_lesson(int(args.index))
		"preview":
			if not _practice.active() and not _practice._finished:
				_practice.preview_wave = clampi(int(args.wave), 0, _practice._setup.waves.size() - 1)
		"place":
			feedback = _practice.edit(args.cell, args.role, args.fixed)
		"clear":
			if not _practice.active(): _choose_lesson(_practice.lesson)
		"retry":
			_choose_lesson(_practice.lesson, true)
		"begin":
			if not _practice.launch(): feedback = "empty" if _practice.cells.is_empty() else "error"
		"pause":
			if not _practice.active(): return
			_practice.paused = not _practice.paused
		"speed":
			_practice.speed = 2 if _practice.speed == 1 else 1
		"tick":
			if not _practice.active() or _practice.paused: return
			var delta := float(args.delta)
			_practice.tick(delta * _practice.speed)
			_practice_elapsed += delta
			if _practice.runtime_error != "":
				_choose_lesson(_practice.lesson, true)
				feedback = "error"
			elif _practice_elapsed < 1.0 / 30.0 and _practice.active(): return
			_practice_elapsed = 0.0
		_: return
	var frame := _practice.presentation()
	if command == "open": frame.locations = Training.locations(_lessons)
	page.present_training(frame, feedback)


## 单队入口：保留给只接一队的旧调用点（测试、别的模块）。
func bind_provider(value: Module) -> void:
	bind_providers([value])


func bind_providers(list: Array) -> void:
	unbind_provider()
	if list.is_empty():
		return
	providers = list.duplicate()
	for i in providers.size():
		var provider: Module = providers[i]
		if provider == null:
			continue
		_listen(provider.preparation_changed, _on_preparation.bind(i))
		_listen(provider.availability_changed, _on_availability.bind(i))
		_listen(provider.map_changed, _on_map.bind(i))
		_listen(provider.battle_changed, _on_battle.bind(i))
		if provider.has_signal("idle_visuals") and DisplayServer.get_name() != "headless" and page.has_signal("idle_requested"):
			_listen(provider.idle_visuals, page.battle_layer.warm_idle)
		if provider.has_method("set_board_observer"):
			provider.set_board_observer(_watching_board.bind(i))
	_listen(page.team_status_changed, status.set_expedition_team_status)
	if page.has_signal("certificates_requested"):
		_listen(page.certificates_requested, _on_certificates)
	if page.has_signal("idle_requested"): _listen(page.idle_requested, _open_idle)
	_listen(page.stage_selection_requested, _on_stage_selection)
	_listen(page.stage_location_requested, _on_stage_location)
	_listen(page.team_selection_requested, _on_team_selection)
	_listen(page.start_requested, _on_start)
	_listen(page.abort_requested, _on_abort)
	_listen(page.settle_action_requested, _on_settle_action)
	_listen(page.battle_pause_toggled, _on_battle_pause_toggled)
	_listen(page.battle_speed_requested, _on_battle_speed_requested)
	_listen(page.deployment_move_requested, _on_deployment_move)
	_listen(page.deployment_bench_drop_requested, _on_deployment_bench_drop)
	_listen(page.deployment_bench_quick_requested, _on_deployment_bench_quick)
	_listen(page.deployment_wave_requested, _on_deployment_wave)
	_listen(page.deployment_fixed_requested, _on_deployment_fixed)
	_listen(page.deployment_recall_requested, _on_deployment_recall)
	_listen(page.deployment_reset_requested, _on_deployment_reset)
	_listen(page.deployment_confirm_requested, _on_deployment_confirm)
	_listen(page.deployment_cancel_requested, _on_deployment_cancel)
	_listen(page.battle_redeploy_requested, _on_battle_redeploy)
	_listen(page.team_selected, _on_team_selected)
	_refresh_each()
	var first: Module = providers[0]
	_on_availability(first.is_available(), 0)


func provider_at(index: int) -> Module:
	if index < 0 or index >= providers.size():
		return null
	return providers[index]


## 当前操作的那一队（底部选中的）。页面不持有 provider，只能问这一层。
func _active() -> Module:
	return provider_at(int(page.selected_team))


## 正在看的那一队；在地图上时退回选中队伍，避免"看地图时按撤退"没有对象。
func _viewing() -> Module:
	var index := int(page.viewing_team)
	if index < 0:
		index = int(page.selected_team)
	return provider_at(index)


func _refresh_each() -> void:
	for i in providers.size():
		var provider: Module = providers[i]
		if provider == null:
			continue
		_shared_map_inputs[i] = provider.shared_map_inputs().duplicate(true)
		_on_availability(provider.is_available(), i)
		if provider.is_available():
			var data: Dictionary = provider.preparation()
			page.set_preparation(str(data.stage), str(data.team), bool(data.valid), str(data.reason), i, data.get("supplies", {}))
			var map_data: Dictionary = provider.map_presentation()
			page.set_map(map_data.get("texture"), map_data.get("locations", []), str(map_data.get("selected_id", "")), i)
		_sync_idle(i)


func _on_preparation(stage_text: String, team_text: String, valid: bool, reason: String, team_index: int) -> void:
	var provider := provider_at(team_index)
	var supplies: Dictionary = {}
	if provider != null:
		supplies = provider.preparation().get("supplies", {})
	page.set_preparation(stage_text, team_text, valid, reason, team_index, supplies)


func _on_availability(available: bool, team_index: int) -> void:
	page.set_provider_available(available, team_index)
	if not available:
		page.set_battle({}, team_index)


func _on_map(texture: Texture2D, locations: Array, selected_id: String, team_index: int) -> void:
	page.set_map(texture, locations, selected_id, team_index)
	_sync_idle(team_index)
	var inputs := provider_at(team_index).shared_map_inputs()
	var refresh_maps: bool = inputs.is_empty() or inputs != _shared_map_inputs.get(team_index)
	if refresh_maps:
		_shared_map_inputs[team_index] = inputs.duplicate(true)
	_sync_peer_maps(team_index, refresh_maps)


func _sync_peer_maps(source: int, refresh_maps: bool) -> void:
	for i in providers.size():
		if i == source:
			continue
		var peer: Module = provider_at(i)
		if peer == null:
			continue
		if refresh_maps:
			_shared_map_inputs[i] = peer.shared_map_inputs().duplicate(true)
			var data: Dictionary = peer.map_presentation()
			page.set_map(data.get("texture"), data.get("locations", []), str(data.get("selected_id", "")), i)
		var prep := peer.preparation()
		page.set_preparation(str(prep.stage), str(prep.team), bool(prep.valid), str(prep.reason), i, prep.get("supplies", {}))


func _watching_board(index: int) -> bool:
	return is_instance_valid(page) and page.viewing_team == index


func _on_battle(snapshot: Dictionary, team_index: int) -> void:
	page.set_battle(snapshot, team_index)
	if snapshot.has("settlement") or snapshot.is_empty(): _sync_idle(team_index)


func _on_stage_selection() -> void:
	var provider := _active()
	if provider != null:
		provider.request_stage_selection()


func _on_stage_location(id: String) -> void:
	var provider := _active()
	if provider != null:
		provider.request_stage(id)


func _on_team_selection() -> void:
	var provider := _active()
	if provider != null:
		provider.request_team_selection()


func _sync_idle(team: int) -> void:
	var provider := provider_at(team)
	if not page.has_method("show_idle_status") or provider == null or not provider.has_method("certificate_view"): return
	var context: Dictionary = provider.certificate_view()
	if context.is_empty() or not context.model.has_method("idle_status"): return
	var id := str(page.team_maps.get(team, {}).get("selected_id", ""))
	page.show_idle_status(team, context.model.idle_status(team, id))


func _on_certificates() -> void:
	_open_idle(page.viewing_team if page.viewing_team >= 0 else page.selected_team, "")


func _open_idle(team: int, focus: String) -> void:
	var provider := provider_at(team)
	if provider == null or not provider.has_method("certificate_view"):
		return
	var context: Dictionary = provider.certificate_view()
	if context.is_empty():
		return
	context.focus = focus
	context.teams = providers.size()
	page.open_certificates(context, _change_certificate.bind(provider), _toggle_display.bind(provider, context.team))


func _change_certificate(action: String, raw: String, provider: Module) -> Dictionary:
	var view: Dictionary = provider.certificate_view()
	var result: Dictionary = view.model.execute(action, raw)
	if result.ok:
		_sync_idle(view.team)
		if view.showing and action == "five_certificate":
			provider.abort_run()
		page.refresh_certificate_display(provider.certificate_view())
	return result


func _toggle_display(provider: Module, team: int) -> bool:
	if provider.certificate_view().showing:
		provider.leave_background()
		page.open_map()
		return true
	if not provider.show_background():
		return false
	page.focus_team(team)
	return true


func _on_start() -> void:
	var team_index := int(page.selected_team)
	var provider := _active()
	if provider == null:
		return
	provider.request_deploy()
	# 进入布阵（或测试 stub 直接开战）成功后把界面挪到这一队的战场。
	page.focus_team(team_index)


func _on_deployment_wave(offset: int) -> void:
	var provider := _viewing()
	if provider != null:
		provider.preview_wave(offset)


func _on_deployment_fixed(hero_id: String) -> void:
	var provider := _viewing()
	if provider != null:
		provider.toggle_deployment_fixed(hero_id)


func _on_deployment_move(hero_id: String, cell: Vector2i) -> void:
	var provider := _viewing()
	if provider == null:
		return
	var res: Dictionary = provider.move_deployment(hero_id, cell)
	if not bool(res.get("ok", false)) and page.has_method("show_deployment_feedback"):
		var reason := String(res.get("reason", ""))
		if not reason.is_empty():
			page.show_deployment_feedback(reason)


func _on_deployment_bench_drop(hero_id: String, cell: Vector2i) -> void:
	var provider := _viewing()
	if provider == null:
		return
	provider.deploy_bench_hero(hero_id, cell)


func _on_deployment_bench_quick(hero_id: String) -> void:
	var provider := _viewing()
	if provider == null:
		return
	provider.quick_deploy_bench_hero(hero_id)


func _on_deployment_recall(hero_id: String) -> void:
	var provider := _viewing()
	if provider == null:
		return
	var res: Dictionary = provider.recall_deployed_hero(hero_id)
	if not bool(res.get("ok", false)) and page.has_method("show_deployment_feedback"):
		var reason := String(res.get("reason", ""))
		if not reason.is_empty():
			page.show_deployment_feedback(reason)


func _on_deployment_reset() -> void:
	var provider := _viewing()
	if provider != null:
		provider.reset_deployment()


func _on_deployment_confirm() -> void:
	var provider := _viewing()
	if provider == null:
		return
	var res: Dictionary = provider.confirm_deployment()
	if not bool(res.get("ok", false)) and page.has_method("show_deployment_feedback"):
		var reason := String(res.get("reason", ""))
		if not reason.is_empty():
			page.show_deployment_feedback(reason)


func _on_deployment_cancel() -> void:
	var provider := _viewing()
	if provider != null:
		provider.cancel_deployment()


func _on_battle_redeploy() -> void:
	var provider := _viewing()
	if provider != null:
		provider.redeploy_current()


func _on_abort() -> void:
	var provider := _viewing()
	if provider != null:
		if provider.has_method("certificate_view") and provider.certificate_view().get("showing", false):
			provider.leave_background()
		else:
			provider.abort_run()


func _on_battle_pause_toggled() -> void:
	var provider := _viewing()
	if provider != null:
		provider.toggle_pause()


func _on_battle_speed_requested(speed: float) -> void:
	var provider := _viewing()
	if provider != null:
		provider.set_playback_speed(speed)

## 结算面板的操作。页面只发一个字符串，动作怎么落地由这一层决定，
## 免得页面知道 provider 有哪几个方法。
func _on_settle_action(action: String) -> void:
	var provider := _viewing()
	if provider == null:
		return
	match action:
		"idle":
			var index := int(page.viewing_team)
			var stage := str(page.team_snaps.get(index, {}).get("settlement", {}).get("stage_id", ""))
			if index < 0 or stage.is_empty(): return
			provider.settle_map()
			page.open_map()
			page._set_selected_team(index, true)
			_open_idle(index, stage)
		"team":
			# 去整备 = 离开结算面板。不先把倒计时掐掉，几秒后会在居所页后台又开一场，
			# 玩家回来发现"战报没了、体力一样的队伍打赢了一关"。
			var team := int(page.viewing_team)
			provider.return_to_map()
			if team >= 0:
				page._set_selected_team(team, true)
			page.team_selection_requested.emit()
		"retry":
			provider.settle_retry()
		"redeploy":
			provider.redeploy_current()
		"next":
			provider.settle_next()
		_:
			provider.settle_map()


func _on_team_selected(_team_index: int) -> void:
	# 切队伍时把浮窗换成那一队的进度：否则浮窗还停在上一条，看起来像卡住了。
	var provider := _active()
	if provider == null:
		return
	var data: Dictionary = provider.preparation()
	page.set_preparation(str(data.stage), str(data.team), bool(data.valid), str(data.reason), int(page.selected_team), data.get("supplies", {}))


func reset_session() -> void:
	_stop_training()
	for i in providers.size():
		var provider: Module = providers[i]
		if provider == null:
			continue
		# The catalogue can stay identical across saves while the playable frontier moves.
		# Discard the old browsing camera before the provider publishes the new session.
		page.set_map(null, [], "", i)
		provider.reset_session()
		var map_data: Dictionary = provider.map_presentation()
		page.set_map(map_data.get("texture"), map_data.get("locations", []), str(map_data.get("selected_id", "")), i)
		_sync_idle(i)
	page.reset_preparation()
	status.clear_team_status()
	for i in providers.size():
		page.set_battle({}, i)


func _listen(source: Signal, callback: Callable) -> void:
	if source.connect(callback) == OK:
		_connections.append({"source": source, "callback": callback})


func unbind_provider() -> void:
	_stop_training()
	for provider: Module in providers:
		if provider != null and provider.has_method("set_board_observer"):
			provider.set_board_observer(Callable())
	_shared_map_inputs.clear()
	for connection in _connections:
		var source: Signal = connection.source
		if not source.is_null() and source.is_connected(connection.callback):
			source.disconnect(connection.callback)
	_connections.clear()
	providers.clear()
	page.set_provider_available(false)
	status.clear_team_status()
	page.set_battle({})
