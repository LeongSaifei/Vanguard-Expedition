extends RefCounted
## PvE owner supplies selections, validation and combat. Defaults stay unavailable.
signal preparation_changed(stage: String, team: String, valid: bool, reason: String)
signal availability_changed(available: bool)
signal map_changed(texture: Texture2D, locations: Array, selected_id: String)
## 战斗快照：PvE 侧推送"可供渲染的一帧"，空字典表示当前没有战斗（回到地图）。
signal battle_changed(snapshot: Dictionary)

func is_available() -> bool:
	return false

func preparation() -> Dictionary:
	return {"stage": GameText.battle_ui("expedition_module.preparation.stage"), "team": GameText.battle_ui("expedition_module.preparation.team"), "valid": false, "reason": GameText.battle_ui("expedition_module.preparation.reason")}

func request_stage_selection() -> void:
	pass

## Locations: {id, label, available, reason} automatically form a horizontal
## route; optional route_index sorts it, landmark_kind chooses art and
## route_focus sets the initial chapter. Legacy position: Vector2 in 0..1 maps
## work unless route_index explicitly opts into the expandable layout.
func map_presentation() -> Dictionary:
	return {"texture": null, "locations": [], "selected_id": ""}

## Inputs that affect another team's route. Unknown providers keep unconditional refreshes.
func shared_map_inputs() -> Array:
	return []


func request_stage(id: String) -> void:
	request_stage_selection()

func request_team_selection() -> void:
	pass

func request_start() -> void:
	pass

## 战前排兵布阵契约：默认回退为直接开战，保持外部/测试 stub 完全兼容。
func request_deploy() -> void:
	request_start()

func preview_wave(_offset: int) -> void:
	pass

func toggle_deployment_fixed(_hero_id: String) -> Dictionary:
	return {"ok": false, "reason": ""}

func move_deployment(_hero_id: String, _cell: Vector2i) -> Dictionary:
	return {"ok": false, "reason": ""}

func deploy_bench_hero(_hero_id: String, _cell: Vector2i) -> Dictionary:
	return {"ok": false, "reason": ""}

func recall_deployed_hero(_hero_id: String) -> Dictionary:
	return {"ok": false, "reason": ""}

func quick_deploy_bench_hero(_hero_id: String) -> Dictionary:
	return {"ok": false, "reason": ""}

func reset_deployment() -> void:
	pass

func confirm_deployment() -> Dictionary:
	return {"ok": false, "reason": ""}

func sync_deployment_party() -> void:
	pass

func cancel_deployment() -> void:
	pass

func redeploy_current() -> void:
	pass

## 中止正在进行的远征并回到地图（不发奖励）。默认实现什么都不做，
## 返回 true 表示"确实停掉了一场正在运行的远征"。
func abort_run() -> bool:
	return false


## 结算面板上的三个出口。默认实现退回地图，免得别的模块接入时按钮点了没反应。
func settle_map() -> void:
	pass

func settle_retry() -> void:
	pass

func settle_next() -> void:
	pass

func reset_session() -> void:
	pass

func toggle_pause() -> void:
	pass

func set_playback_speed(_speed: float) -> void:
	pass
