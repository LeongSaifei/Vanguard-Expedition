extends SceneTree
## 回归校验战斗界面交互升级：单位信息卡（定格/Esc取消/底边对齐）、防重叠四级飘字与终结「破」标、
## 左下我方命牌条升级与点选跟镜定格、结算按钮快速浮现与「再战收益 55%」极简双行战报、地图锁关门槛去重。
const ExpeditionPage = preload("res://scenes/ui/components/expedition_preparation.tscn")
const FloatingStatus = preload("res://scenes/ui/windows/floating_status.tscn")
const Model = preload("res://scripts/models/game_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")

var checks := 0
var failures := 0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for _i in n:
		await process_frame

func _run() -> void:
	var page = ExpeditionPage.instantiate()
	page.theme = load("res://assets/ui/game_theme.tres")
	page.size = Vector2(1120, 700)
	root.add_child(page)
	var status = FloatingStatus.instantiate()
	root.add_child(status)

	var model := Model.new()
	model.state.camp = 12
	model.state.unlocked = 3
	model.state.cleared = [
		Expedition.stage_id_at(0),
		Expedition.stage_id_at(1),
		Expedition.stage_id_at(2),
		Expedition.stage_id_at(3),
	]
	model.recruit("mage")
	model.recruit("rogue")
	model.state.party = ["knight", "ranger", "cleric"]
	for m in model.state.roster:
		m.level = 14
		m.gear = 3

	var provider := Provider.new(model)
	var controller := Controller.new(page, status)
	controller.bind_provider(provider)
	await _frames(4)

	# 1. 地图门槛提示去重校验
	provider.request_stage(Expedition.stage_id_at(4))
	provider.request_deploy()
	provider.request_deploy()
	await _frames(2)
	var reason := String(provider.preparation().get("reason", ""))
	check(reason.count("区域进度 0/4") == 1, "locked stage gate reason is never duplicated after repeated clicks")

	# 2. 布阵态单位信息卡：与备战席底边对齐，且包含真实属性读数
	provider.request_stage(Expedition.stage_id_at(3))
	provider.request_deploy()
	page.focus_team(0)
	await _frames(4)
	var layer = page.battle_layer
	var bv = layer.battle_view
	var card = layer.unit_inspect_card
	check(card != null and not card.visible, "unit inspect card stays hidden until a unit is pinned")
	var enemy_id := ""
	for u in bv.snapshot.get("units", []):
		if String(u.get("team", "")) == "blue":
			enemy_id = String(u.id)
			check(float(u.get("damage", 0.0)) > 0.0 and float(u.get("attack_interval", 0.0)) > 0.0, "deploy enemy snapshot includes read-only damage & attack_interval")
			break
	bv.set_pinned_unit(enemy_id)
	await _frames(3)
	var deploy_inset: float = card.offset_bottom
	check(card.visible and deploy_inset == layer.deploy_dock.offset_bottom, "deploy unit inspect card aligns with the reserve dock")
	var stat_icons: Array[String] = []
	for label: Label in card._stat_values:
		var icon: TextureRect = label.get_parent().get_child(0)
		if icon.texture != null and not label.text.is_empty():
			stat_icons.append(str(icon.get_meta("ui_icon_id")))
	check(stat_icons == ["weapon", "combat/range", "speed"], "inspect card pairs the three live stat values with registered icons")

	# Esc 优先取消定格而不撤出布阵
	layer.handle_keyboard_back()
	await _frames(3)
	check(String(bv.get_pinned_unit()).is_empty(), "battle back action unpins unit inspect card")
	check(layer.is_deploying(), "Esc unpin does not exit deployment phase")

	# 3. 战斗态：我方命牌条升级、点选跟镜定格、四级飘字与终结 lethal 标记
	provider.confirm_deployment()
	await _frames(3)
	var saw_lethal := false
	var saw_stats := false
	for i in 240:
		provider.tick(1.0 / 30.0)
		if i % 6 == 0:
			await process_frame
		for u in bv.snapshot.get("units", []):
			if String(u.get("team", "")) == "red" and float(u.get("damage", 0.0)) > 0.0:
				saw_stats = true
		for p in bv.snapshot.get("damage_popups", []):
			if bool(p.get("lethal", false)):
				saw_lethal = true
		if saw_lethal and saw_stats and i >= 80:
			break
	check(saw_stats, "live combat unit snapshot exposes read-only damage & interval metadata")
	check(saw_lethal, "killing blow marks lethal flag on damage popup for finisher seal")
	check(layer.ally_strip.get_child_count() == 3, "ally strip renders all 3 party tokens")
	var first_tok: Button = layer.ally_strip.get_child(0)
	check(first_tok.custom_minimum_size.x >= 60.0 and first_tok.custom_minimum_size.y >= 70.0, "ally token enlarged to readable 64x74 size")
	first_tok.pressed.emit()
	await _frames(4)
	check(bv.get_pinned_unit() == first_tok.unit_id, "clicking ally token pins unit inspect card alongside camera follow")
	check(card.visible and card.offset_bottom == deploy_inset and card.offset_bottom == layer.ally_strip.get_parent().offset_bottom
		and card.anchor_right == 1.0 and card.anchor_bottom == 1.0,
		"live inspect card keeps the deployment position and aligns with the ally dock")

	# 4. 结算态：再战收益 55% 文案清晰、底栏按钮快速显现、败北显示诊因
	for i in 4000:
		provider.tick(1.0 / 15.0)
		if not provider.run.active():
			break
		if i % 40 == 0:
			await process_frame
	await create_timer(0.85).timeout
	await _frames(3)
	var report: Dictionary = bv.snapshot.settlement
	for member: Dictionary in report.unit_stats:
		var total := Vector3.ZERO
		for row: Dictionary in member.by_wave.values():
			total += Vector3(row.dealt, row.taken, row.healed)
		check(member.by_wave.size() == report.wave and total.is_equal_approx(Vector3(member.damage_dealt, member.damage_taken, member.healing)), "live wave details reconcile for " + member.name)
	check(layer.settle_panel.visible, "settlement panel becomes visible after victory")
	check(layer.settle_note.text.contains("再战收益") and layer.settle_note.text.contains("55%"), "repeat clear displays clear '再战收益 55%' label")
	check(layer.settle_note.tooltip_text.is_empty(), "repeat clear result has no hover tooltip")
	check(layer.settle_actions.modulate.a >= 0.99 and not layer.settle_map_button.disabled, "settlement action buttons are visible and enabled without multi-second blank delay")
	check(not card.visible, "unit inspect card hides cleanly upon settlement")

	# 败北结算诊因与双行木台校验
	var def_snap: Dictionary = bv.snapshot.duplicate(true)
	def_snap["finished"] = true
	def_snap["settlement"] = {
		"won": false,
		"mutual": false,
		"first_clear": false,
		"defeat_reason": "wipe",
		"wave": 2,
		"waves": 4,
		"seconds": 38,
		"stage": "风林 第四关",
		"unit_stats": [
			{"name": "守卫", "visual": "Humans/Knight/Knight", "damage_dealt": 640.0, "damage_taken": 1420.0, "fallen_wave": 2},
			{"name": "弓手", "visual": "Humans/Ranger/Ranger", "damage_dealt": 980.0, "damage_taken": 510.0, "fallen_wave": 1, "by_wave": {1: {"dealt": 980.0, "taken": 510.0, "healed": 0.0, "killers": ["暗忍"]}}},
		],
	}
	layer._reset_ending()
	layer._saw_combat = false
	layer.set_snapshot(def_snap)
	await _frames(4)
	check(layer.settle_wave.text.contains("战败于第 2/4 波"), "final wave is separate from first death")
	check(layer.settle_stats_row.get_child(1).tooltip_text.contains("被暗忍击杀"), "wave details identify killer")
	check(layer.settle_note.text.contains("第 1 波首次阵亡") and layer.settle_note.text.contains("弓手"), "defeat settlement surfaces readable defeat diagnosis")
	check(layer.settle_stats_row.get_child_count() == 2, "defeat settlement renders squad plinths with output and damage taken")

	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
