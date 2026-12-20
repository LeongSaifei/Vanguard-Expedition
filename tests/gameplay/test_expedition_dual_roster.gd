extends SceneTree
## 回归测试：远征页极简拖拽「和纸双营点将卷」（无卡片按钮/无完成键/自动保存）、图上字下底栏与极简竖排和纸药油浮笺。
const ExpeditionPage = preload("res://scenes/ui/components/expedition_preparation.tscn")
const FloatingStatus = preload("res://scenes/ui/windows/floating_status.tscn")
const Model = preload("res://scripts/models/game_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const MainShell = preload("res://scripts/main.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const FiveModel = preload("res://scripts/models/roster/five_class_model.gd")
const FiveRules = preload("res://scripts/models/roster/five_class_rules.gd")
const EquipmentLedger = preload("res://scripts/models/roster/equipment_ledger.gd")
const PartyRules = preload("res://scripts/models/roster/party_roster_rules.gd")
const V2Setup = preload("res://scripts/models/expedition/v2_setup.gd")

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

var observed_maps := 0

func _on_map_observer(_texture: Texture2D, _locations: Array, _selected: String) -> void:
	observed_maps += 1

func _check_training_route(page: Control) -> void:
	var selected: String = page.map_view.selected_id
	page.training_button.pressed.emit()
	await _frames()
	var panel: Control = page.training_panel
	check(panel.route.get_script() == page.map_view.get_script() and panel.route.locations.size() == 21,
		"teaching map uses expedition landmarks and scrolling")
	check(not page.map_view.is_visible_in_tree() and panel.route.size == page.arena_host.size
		and not panel._paper.visible and not panel.board.visible, "only the full-size teaching map is active")
	var target: String = panel.route.locations.back().id
	panel.route.ensure_location_visible(target, true)
	var marker: Button = panel.route.marker_for(target)
	marker.pressed.emit()
	panel._tips.pressed.emit()
	await _frames()
	check(panel._paper.visible and panel._lesson == 20 and not panel.board.visible, "a marker selects without starting")
	page.handle_back()
	check(not panel._paper.visible and panel.route.visible, "back dismisses the optional hint first")
	marker.double_clicked.emit()
	await _frames()
	check(not panel.route.visible and panel.board.size == page.arena_host.size and panel._start.disabled
		and panel._frame.phase == "deploy", "double click opens full-size deployment without combat")
	page.handle_back()
	check(panel.route.visible and panel.route.selected_id == target, "return to the selected lesson")
	page.handle_back()
	await _frames()
	check(page.training_panel == null and page.map_view.is_visible_in_tree() and page.map_view.selected_id == selected,
		"exit restores campaign selection")

func _run() -> void:
	_check_paladin_contact()
	var model := Model.new()
	var saved := model.export_state()
	saved.party = ["knight", "ranger", "cleric"]
	saved.party_b = ["cleric"]
	model.restore_state(saved)
	check(model.party_of(0) == ["knight", "ranger"] and model.party_of(1).is_empty(),
		"restore: trimming Team A at capacity keeps its discarded member in reserve")
	saved.party = ["unknown"]
	saved.party_b = ["knight", "cleric"]
	model.restore_state(saved)
	check(model.party_of(0) == ["knight"] and model.party_of(1) == ["cleric"] and not model.has_method("begin_battle"),
		"restore: an empty Team A takes the first roster member before Team B is restored")
	model.state.camp = 12
	model.state.unlocked = 3
	model.state.gold = 99999
	for mat in ["wood", "iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mat] = 50
	for sid in ["ranger", "cleric", "mage", "rogue", "warden"]:
		model.recruit(sid)
	model.state.party = ["knight", "ranger", "cleric"]
	model.state.party_b = ["mage"]
	# 给仓库备上两瓶药油用于校验油笺浮层
	model.execute("forge_brew_oil", "whetstone")
	model.state.forge.oils["ironwax"] = 2

	# 1. 模型层原子跨营直调 / 原位互换 / 整队互换 / 约束校验
	var r1 := model.execute("party_assign", "rogue@1@-1")
	check(bool(r1.ok) and model.party_of(1) == ["mage", "rogue"], "model: assign reserve hero directly into Team B")

	var r2 := model.execute("party_assign", "cleric@1@-1")
	check(bool(r2.ok) and model.party_of(0) == ["knight", "ranger"] and model.party_of(1) == ["mage", "rogue", "cleric"], "model: atomic cross-team transfer from Team A to Team B in one step")

	var r3 := model.execute("party_assign", "knight@1@0")
	check(bool(r3.ok) and model.party_of(0) == ["mage", "ranger"] and model.party_of(1) == ["knight", "rogue", "cleric"], "model: atomic cross-team swap exchanges occupants in one step")

	var r_swap := model.execute("party_swap_teams", "")
	check(bool(r_swap.ok) and model.party_of(0) == ["knight", "rogue", "cleric"] and model.party_of(1) == ["mage", "ranger"], "model: party_swap_teams swaps Team A and Team B rosters atomically")

	model.execute("party_assign", "mage@-1@-1")
	model.execute("party_assign", "ranger@-1@-1")
	check(model.party_of(1).is_empty(), "model: Team B can be emptied back to reserve")
	var r_swap_empty := model.execute("party_swap_teams", "")
	check(not bool(r_swap_empty.ok) and String(r_swap_empty.reason).contains("暂无成员"), "model: party_swap_teams rejects when Team B is empty")

	model.execute("party_assign", "rogue@-1@-1")
	model.execute("party_assign", "cleric@-1@-1")
	var r_last := model.execute("party_assign", "knight@-1@-1")
	check(not bool(r_last.ok) and String(r_last.reason).contains("至少保留 1 名"), "model: Team A cannot remove its last remaining member")

	model.set_expedition_party_locked(0, true)
	check(not bool(model.execute("party_assign", "ranger@0@-1").ok), "model: locked Team A rejects additions")
	check(bool(model.execute("party_assign", "ranger@1@-1").ok), "model: idle Team B remains editable while Team A is locked")
	check(not bool(model.execute("party_swap_teams", "").ok), "model: party_swap_teams rejects when Team A is locked")
	model.set_expedition_party_locked(0, false)

	# 2. UI 层集成：图上字下托盘 + 零按钮拖拽双营点将卷 + 极简竖排药油浮笺
	model.state.party = ["knight", "ranger", "cleric"]
	model.state.party_b = ["mage", "rogue"]
	var page = ExpeditionPage.instantiate()
	page.theme = load("res://assets/ui/game_theme.tres")
	page.size = Vector2(1120, 700)
	root.add_child(page)
	var status = FloatingStatus.instantiate()
	root.add_child(status)
	var prov_a := Provider.new(model, 0)
	var prov_b := Provider.new(model, 1)
	var controller := Controller.new(page, status)
	controller.bind_providers([prov_a, prov_b])

	var peer_locations: Array = page.team_maps[1].locations
	prov_a.request_stage(Expedition.stage_id_at(1))
	check(is_same(page.team_maps[1].locations, peer_locations), "idle browsing keeps the peer's published route")
	var duel := Expedition.map_location(4, false)
	var monster: Dictionary = duel.enemy_entries[0]
	check(monster.boss and duel.reward.first_clear, "cached duel row keeps boss first and first-clear rewards")
	monster.name = "mutated"
	duel.reward.gold = -1
	var repeat := Expedition.map_location(4, true)
	check(repeat.enemy_entries[0].name != "mutated" and repeat.reward == Expedition.reward_for(4, false)
		and Expedition.map_location(4, false).reward == Expedition.reward_for(4, true),
		"callers cannot mutate shared monster data or either payout")

	page.party_assign_requested.connect(func(hid: String, dst_team: int, dst_slot: int):
		model.execute("party_assign", "%s@%d@%d" % [hid, dst_team, dst_slot])
		page.present_party(model.snapshot()))
	page.party_swap_teams_requested.connect(func():
		model.execute("party_swap_teams", "")
		page.present_party(model.snapshot()))
	page.forge_oil_requested.connect(func(oid: String, team_idx: int):
		model.execute("forge_apply_oil", "%s@%d" % [oid, team_idx])
		page.present_party(model.snapshot()))
	page.present_party(model.snapshot())
	await _frames(4)
	await _check_training_route(page)

	# 独立拟物案台器物校验（双队风动军旗座 · 雕刻虎符 · 釉彩陶瓷药瓶 · 木柄朱泥方印，无机械底盒与冗余文字）
	check(page.team_picker_pill.get_theme_stylebox("panel") is StyleBoxEmpty, "ui: team picker pill dismantles rectangular toolbar chrome into transparent artifact tray")
	check(page._roster_pill_icon != null and page._roster_pill_icon.texture != null and page._roster_pill_label.text == "编队", "ui: tiger tally artifact preserves roster semantic caption and icon metadata")
	check(page._oil_pill_icon != null and page._oil_pill_icon.texture != null and page._oil_pill_label.text == "药油", "ui: ceramic oil flask preserves oil semantic caption and icon metadata")
	check(is_equal_approx(page.roster_pill_button.custom_minimum_size.y, 62.0) and is_equal_approx(page.oil_button.custom_minimum_size.y, 62.0) and is_equal_approx(page.start_button.custom_minimum_size.y, 62.0), "ui: independent war-table artifacts align cleanly at 62px tabletop height")

	var pill_buttons: Array[Button] = [page.team_cards[0], page.team_cards[1], page.roster_pill_button, page.oil_button]
	for i in pill_buttons.size():
		check(is_equal_approx(pill_buttons[i].size.y, 62.0) and pill_buttons[i].get("artifact_kind") != null, "ui: map control %d renders as sculpted non-rectangular pixel artifact" % i)
	check(String(page.start_button.get("artifact_kind")) == "war_hanko_seal" and not String(page.start_button.get("seal_glyph")).is_empty(), "ui: departure action renders as carved biome-colored war hanko seal")

	# 极简拖拽点将卷校验（无完成键、卡片零按钮）
	page.roster_pill_button.pressed.emit()
	await _frames(3)
	check(page.dual_roster.visible, "ui: clicking '编队' opens drag-first dual-team scroll")
	check(page.dual_roster.find_child("DualRosterCloseButton", true, false) == null,
		"ui: header omits the close button")
	var banners: Array[Button] = page.dual_roster.camp_banners
	check(banners[0].text.is_empty() and banners[1].text.is_empty()
		and banners[0].icon != null and banners[1].icon != null,
		"ui: idle teams show flags without status text")
	var first_slot: Control = page.dual_roster.camp_slots_rows[0].get_child(0)
	page.set_battle({"stage_name": "第九关"}, 0)
	page.set_battle({"finished": true, "settlement": {"won": false}}, 1)
	check(banners[0].text == "第九关" and banners[1].text == "战败"
		and first_slot == page.dual_roster.camp_slots_rows[0].get_child(0),
		"ui: the open roster updates both status captions without rebuilding the tiles")
	page.set_battle({}, 0)
	page.set_battle({}, 1)
	check(banners[0].text.is_empty() and banners[1].text.is_empty(),
		"ui: returning to idle clears both status captions")
	var readouts: Array = page.dual_roster.camp_meta_labels[0]
	check(readouts.size() == 3 and readouts[1].position.x > readouts[0].position.x + readouts[0].size.x
		and readouts[2].position.x > readouts[1].position.x + readouts[1].size.x,
		"ui: headcount, cost and combat power have separate spacing")
	var res_tile = page.dual_roster.reserve_row.get_child(0)
	# 双击备战角色快速入当前队
	res_tile.quick_assign_active.emit("warden")
	await _frames(2)
	check(model.party_of(0).has("warden") and page.dual_roster.reserve_row.get_child_count() == 0, "ui: double-click/quick-assign moves reserve hero into active team with auto-save")
	var empty_reserve: Label = page.dual_roster.reserve_empty_label
	check(empty_reserve.visible and not page.dual_roster.reserve_scroller.visible
		and empty_reserve.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and empty_reserve.vertical_alignment == VERTICAL_ALIGNMENT_CENTER
		and empty_reserve.size.y >= 114.0,
		"ui: an empty reserve centers the caption within the full card area")

	# 拖拽原位互换（拖 mage 到 knight 所在槽位）
	var camp0_first = page.dual_roster.camp_slots_rows[0].get_child(0)
	camp0_first.dropped_on_tile.emit("mage", 0, 0)
	await _frames(2)
	check(model.party_of(0)[0] == "mage" and model.party_of(1).has("knight"), "ui: dropping hero onto another camp's tile swaps them atomically")

	var roster = page.dual_roster
	var card: Control = roster.camp_slots_rows[0].get_child(0)
	card._get_drag_data(card.size * 0.5)
	check(is_instance_valid(roster._drag_card) and card.modulate.a < 1.0,
		"ui: pickup shows a full card and dims its source")
	await create_timer(0.15).timeout
	check(roster._drag_card.scale.x > 1.0 and roster._drag_card.size.is_equal_approx(card.size),
		"ui: the lifted card scales up from its original dimensions")
	roster._finish_drag_card()
	await create_timer(0.24).timeout
	check(roster._drag_card == null and card.modulate.a == 1.0 and model.party_of(0)[0] == "mage",
		"ui: an unsuccessful drop lands back at its source")
	roster.set_motion_enabled(false)
	card._get_drag_data(card.size * 0.5)
	check(roster._drag_card.scale == Vector2.ONE, "ui: reduced motion keeps the follow card at its natural size")
	roster._finish_drag_card()
	check(roster._drag_card == null and card.modulate.a == 1.0, "ui: reduced motion settles the card immediately")
	roster.set_motion_enabled(true)

	# 悬停属性预览条
	page.dual_roster._on_member_hovered("mage", true)
	check(page.dual_roster.inspect_strip_label.text.contains("生命") and page.dual_roster.inspect_strip_label.text.contains("战力"), "ui: hovering hero updates live stat strip")

	# Esc 收起点将卷
	check(page.handle_back() and not page.dual_roster.visible, "ui: Esc / handle_back cleanly closes dual roster scroll")

	# 极简竖排和纸药油浮笺已在 9.1 切断远征侧入口：钮隐藏禁用、点击不弹浮层
	check(not page.oil_button.visible and page.oil_button.disabled, "ui: 9.1 hides and disables expedition oil button")
	page.oil_button.pressed.emit()
	await _frames(2)
	check(page.oil_slip != null and not page.oil_slip.visible, "ui: 9.1 oil button press never opens oil slip on expedition")

	page._apply_region_ui_theme(2, true)
	var dark_ink: Color = page._active_ui_theme().ink
	check(page._active_ui_theme().dark and page._team_captions[0].get_theme_color("font_color") == dark_ink and page._team_captions[1].get_theme_color("font_color") == dark_ink,
		"ui: idle team captions follow the map palette even without a new battle snapshot")
	page._apply_region_ui_theme(0, true)

	# 点击地图空白折收右上素笺密函，重选地标再次展开
	page.map_view.blank_clicked.emit()
	await create_timer(0.18).timeout
	check(not page.war_letter.visible, "ui: clicking blank map space folds WarLetter away to let the scroll breathe")
	page.map_view.location_requested.emit(Expedition.stage_id_at(0))
	await _frames(2)
	check(page.war_letter.visible, "ui: selecting a landmark smoothly unfolds WarLetter again")

	# 选中空乙队点出征自动打开点将卷
	model.state.party_b = []
	prov_b.request_stage(Expedition.stage_id_at(0))
	page.present_party(model.snapshot())
	page._set_selected_team(1, true)
	await _frames(2)
	page.start_button.pressed.emit()
	await _frames(2)
	check(page.dual_roster.visible and page.dual_roster.feedback_label.visible, "ui: pressing start on empty Team B opens dual roster with guidance")

	# 回归校验：「第X关」战报卡连续切换多关/多章后右缘始终钉死在距右沿 18px，绝不向左漂移
	page.close_dual_roster()
	page._set_selected_team(0, true)
	model.state.unlocked = 9
	var pinned_ok := true
	for st_idx in [0, 2, 4, 12, 17, 37, 42, 49, 1]:
		prov_a.request_stage(Expedition.stage_id_at(st_idx))
		await _frames(3)
		var right_gap: float = absf((page.map_view.size.x - (page.war_letter.position.x + page.war_letter.size.x)) - 18.0)
		if right_gap > 1.5 or absf(page.war_letter.offset_right + 18.0) > 1.0:
			pinned_ok = false
	check(pinned_ok, "ui: WarLetter stage card stays pinned 18px from right edge across repeated stage switches (no leftward drift)")

	prov_b.peers = [prov_a]
	prov_a.request_stage(Expedition.stage_id_at(0))
	prov_b.request_stage(Expedition.stage_id_at(0))
	check(prov_a.team_phase() == Provider.TeamPhase.IDLE and prov_a.can_select_stage(1).ok and prov_a.can_start(0).ok and not prov_a.occupies_stage(0).ok, "idle team can browse or start without reserving a stage")
	check(not prov_a.can_select_stage(-1).ok and not prov_a.can_start(0, true).ok, "invalid stage and confirmation outside deployment are rejected")
	check(prov_b.can_deploy(0).ok and not prov_b.can_start(0).ok, "empty team can enter deployment but cannot start combat")
	prov_a.request_deploy()
	check(prov_a.team_phase() == Provider.TeamPhase.DEPLOYMENT and not prov_a.can_start(0).ok and prov_a.can_start(0, true).ok, "deployment requires formation confirmation to start combat")
	check(prov_b.can_select_stage(0).ok and prov_b.can_deploy(0).reason == prov_a.occupies_stage(0).reason and not prov_a.occupies_stage(1).ok, "peer may inspect the reserved stage and sees its deployment reason")
	prov_a.confirm_deployment()
	check(prov_a.team_phase() == Provider.TeamPhase.BATTLE and not prov_a.can_select_stage(1).ok and prov_a.occupies_stage(0).ok, "battle holds its stage and blocks stage changes")
	page._on_tab_viewed(-1)
	var browse: Dictionary = prov_a.map_presentation().locations[Expedition.stage_index(1, 1)]
	check(browse.unlocked and not browse.available, "a busy team does not relock previously unlocked destinations")
	page.map_view.locked_preview_requested.emit(browse)
	check(page.start_button.text == "回到战场" and not page.start_button.disabled and page.start_button.icon == UIIcons.team_banner(0, 22),
		"the selected team can be viewed while previewing another destination")
	page.start_button.pressed.emit()
	check(page.viewing_team == 0 and prov_a.stage_index == 0 and prov_a.run.active(), "returning never changes the running stage")
	page._on_tab_viewed(-1)
	page._set_selected_team(1, true)
	var first: Dictionary = prov_b.map_presentation().locations[0]
	page.map_view.locked_preview_requested.emit(first)
	check(page.start_button.text == "回到战场" and not page.start_button.disabled and page.start_button.icon == UIIcons.team_banner(0, 22), "occupied preview offers the fighting team's battle")
	var marker = page.map_view.marker_for(first.id)
	check(marker != null and marker.battle_team == 0 and not page.team_tabs.visible, "occupied landmark identifies Team A without a map header")
	var team_a_caption: Label = page._team_captions[0]
	var team_b_caption: Label = page._team_captions[1]
	check(team_a_caption.text == first.label and team_b_caption.text == "闲置", "each team flag shows its live stage or idle state")
	check(marker.ink_material.get_shader_parameter("outlined") == true, "occupied preview outlines the selected landmark")
	var other_marker = page.map_view.marker_for(Expedition.stage_id_at(1))
	var motion := InputEventMouseMotion.new()
	motion.position = other_marker.get_global_transform_with_canvas() * (other_marker.size * 0.5)
	page.map_view._input(motion)
	check(other_marker.ink_material.get_shader_parameter("outlined") == true, "hover outlines a second landmark")
	motion.position = Vector2(-10, -10)
	page.map_view._input(motion)
	check(other_marker.ink_material.get_shader_parameter("outlined") == false and marker.outline_selected, "hover exit restores that landmark while the preview stays outlined")
	page.team_cards[0].pressed.emit()
	check(page.viewing_team == 0, "bottom team banner opens its active battlefield")
	page._on_tab_viewed(-1)
	page._set_selected_team(1, true)
	page.map_view.locked_preview_requested.emit(first)
	for step in 12000:
		if prov_a.team_phase() != Provider.TeamPhase.BATTLE:
			break
		prov_a.tick(1.0 / 30.0)
	check(prov_a.team_phase() == Provider.TeamPhase.COUNTDOWN and prov_b.can_deploy(0).reason == prov_a.occupies_stage(0).reason, "real settlement transitions to countdown and updates the peer's reason")
	check(page.start_button.text == "查看战报" and not page.start_button.disabled and marker.battle_team == -1, "open preview offers the report and the combat flag clears")
	page.start_button.pressed.emit()
	check(page.viewing_team == 0 and prov_a.team_phase() == Provider.TeamPhase.COUNTDOWN and not prov_b.run.active(), "report action opens the occupying team without deploying the other team")
	page._on_tab_viewed(-1)
	check(team_a_caption.text == first.label, "automatic victory countdown retains the stage caption")
	var prep := prov_a.preparation()
	var location: Dictionary = prov_a.map_presentation().locations[0]
	check(not prep.valid and not location.available and prep.reason == location.reason, "countdown disables both preparation and map before any request")
	prov_a.request_stage(Expedition.stage_id_at(1))
	prov_a.request_deploy()
	prov_a.request_start()
	check(prov_a.stage_index == 0 and not prov_a._deploying and not prov_a.run.active(), "countdown rejects stage changes, deployment and start")
	check(not prov_b.preparation().valid and prov_b.occupied_by(0) == 0, "countdown reserves the stage against the other team")
	prov_a.return_to_map()
	check(prov_a.preparation().valid and prov_b.preparation().valid and prov_b.occupied_by(0) < 0, "returning to the map releases both teams")
	var gold_before_controls := int(model.state.gold)
	prov_a.request_start()
	page.focus_team(0)
	prov_a.set_paused(true)
	page.battle_layer.pause_redeploy_button.pressed.emit()
	check(prov_a.team_phase() == Provider.TeamPhase.DEPLOYMENT and page.viewing_team == 0,
		"paused redeployment returns to the current team's deployment")
	prov_a.confirm_deployment()
	prov_a.set_paused(true)
	page.battle_layer.abort_button.pressed.emit()
	check(prov_a.run.active() and prov_a.paused, "a single retreat press preserves the paused battle")
	page.battle_layer.abort_button.pressed.emit()
	check(prov_a.team_phase() == Provider.TeamPhase.IDLE and page.viewing_team == -1
		and not model.expedition_party_locked(0) and int(model.state.gold) == gold_before_controls,
		"confirming retreat from pause returns to the map and unlocks the team without battle rewards")
	await _check_deployment_bench(model, page, prov_a)
	await _check_batch_b_regressions(model, page, prov_a, prov_b, controller)
	await _check_individual_identity_chain(page.dual_roster)
	page.battle_layer.set_snapshot({"phase": "deploy", "team": 1, "stage_name": Expedition.stage_name_at(0)})
	check(page.battle_layer.team_flag.texture == UIIcons.team_banner(1, 24),
		"ui: Team B deployment shows the Team B flag before combat")
	prov_b.peers.clear()
	prov_a.map_changed.connect(_on_map_observer)
	controller.bind_providers([prov_a, prov_b])
	controller.unbind_provider()
	controller.unbind_provider()
	var before := observed_maps
	prov_a.map_changed.emit(null, [], "")
	check(observed_maps == before + 1 and prov_a.map_changed.get_connections().size() == 1, "rebind and repeated unbind preserve the independent map observer")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_deployment_bench(model: Model, page: Control, provider: Provider) -> void:
	model.state.camp = 1
	model.state.party = ["knight", "mage"]
	model.state.party_b = ["ranger"]
	for id in ["knight", "ranger", "cleric", "mage"]:
		model.member_by_id(id).talent = {}
	model.member_by_id("rogue").talent = {"hp": 2.0}
	model.set_expedition_party_locked(1, true)
	provider.request_deploy()
	page.focus_team(0)
	await _frames(3)
	var bench_by_id := {}
	for card in page.battle_layer.deploy_bench_row.get_children():
		bench_by_id[card.hero_id] = card
	check(bench_by_id.size() == 2 and bench_by_id.has("knight") and bench_by_id.has("mage")
		and not bench_by_id.has("ranger") and not bench_by_id.has("cleric") and not bench_by_id.has("rogue"),
		"ui: deployment bench lists ONLY current-team members, excluding Team B and unassigned heroes")
	check(bool(bench_by_id.knight.is_deployed) and bool(bench_by_id.mage.is_deployed),
		"ui: active current-team members show as deployed on the walnut bench")
	check(not provider.deploy_bench_hero("cleric", provider._deploy_cells.mage).ok and model.party_of(0) == ["knight", "mage"],
		"model: unassigned heroes cannot be injected through the deployment bench")
	check(provider.recall_deployed_hero("mage").ok and model.party_of(0) == ["knight", "mage"] and not provider._deploy_cells.has("mage"),
		"model: recalling a current-team member stages them off-board while preserving their team membership")
	await _frames(3)
	var mage_card: Button = null
	for card in page.battle_layer.deploy_bench_row.get_children():
		if card.hero_id == "mage":
			mage_card = card
	check(mage_card != null and not mage_card.is_deployed and mage_card._can_quick_deploy,
		"ui: recalled current-team member waits on the bench ready for quick redeploy")
	check(provider.quick_deploy_bench_hero("mage").ok and provider._deploy_cells.has("mage"),
		"model: quick redeploy returns the staged current-team member onto the battlefield")
	provider.cancel_deployment()
	model.set_expedition_party_locked(1, false)
	model.state.camp = 12


func _check_batch_b_regressions(model: Model, page: Control, prov_a: Provider, prov_b: Provider, controller: Controller) -> void:
	var layer: Control = page.battle_layer
	var bv: Control = layer.battle_view

	# #68: ExpeditionClimatePill must be removed from the expedition map overlay
	check(page.arena_host.find_child("ExpeditionClimatePill", true, false) == null,
		"#68: ExpeditionClimatePill is removed from expedition map overlay")

	# #36: Clicking a deployed bench card emits locate_requested and pins unit without crashing on host._latest
	model.state.party = ["knight", "mage"]
	model.state.party_b = ["ranger"]
	prov_a.request_stage(Expedition.stage_id_at(0))
	prov_a.request_deploy()
	page.focus_team(0)
	await _frames(3)
	var knight_card: Button = null
	for card in layer.deploy_bench_row.get_children():
		if card.hero_id == "knight":
			knight_card = card
			break
	bv.set_pinned_unit("")
	check(knight_card != null and bool(knight_card.is_deployed), "#36: deployed bench card exists for knight")
	if knight_card != null:
		knight_card.locate_requested.emit("knight")
		await _frames(2)
	check(not String(bv.get_pinned_unit()).is_empty(), "#36: locate_requested pins deployed unit via _last_snapshot without crashing")

	# #49 (reduced motion): deployment feedback pill schedules auto-hide timer when motion is disabled
	layer.set_motion_enabled(false)
	layer.show_deployment_feedback("blocked_cell_test")
	await _frames(1)
	check(layer.deploy_feedback_pill.visible and layer._deploy_feedback_timer != null and not layer._deploy_feedback_timer.is_stopped(),
		"#49: reduced-motion deployment feedback schedules auto-hide timer")
	layer._deploy_feedback_timer.timeout.emit()
	await _frames(1)
	check(not layer.deploy_feedback_pill.visible, "#49: reduced-motion deployment feedback hides on timer timeout")
	layer.set_motion_enabled(true)

	# #81: external party change during deployment prunes removed hero, surfaces new bench member, and guards move_deployment
	model.state.party = ["knight", "cleric"]
	prov_a.sync_deployment_party()
	await _frames(2)
	var bench_ids: Array[String] = []
	for card in layer.deploy_bench_row.get_children():
		bench_ids.append(String(card.hero_id))
	check(not prov_a._deploy_cells.has("mage") and bench_ids.has("cleric") and not bench_ids.has("mage"),
		"#81: sync_deployment_party prunes departed hero and adds new party member to bench")
	var ghost_cell := Vector2i(0, 0)
	for cand: Vector2i in Expedition.deployable_cells(Expedition.map_of(prov_a.stage_index)).all:
		if not prov_a._deploy_cells.values().has(cand):
			ghost_cell = cand
			break
	prov_a._deploy_cells["rogue"] = ghost_cell
	var move_res := prov_a.move_deployment("knight", ghost_cell)
	check(bool(move_res.get("ok", false)) and not prov_a._deploy_cells.has("rogue"),
		"#81: move_deployment ignores and prunes ghost non-party occupants")

	# #69: transitioning deploy -> combat resets abort_button anchors and width from 96px back to 44px
	prov_a.quick_deploy_bench_hero("cleric")
	await _frames(2)
	var confirm_ok := prov_a.confirm_deployment()
	await _frames(2)
	layer._set_command_drawer_open(true, true)
	await _frames(3)
	check(bool(confirm_ok.get("ok", false)) and layer.abort_button.custom_minimum_size == Vector2(44, 42)
		and is_equal_approx(layer.abort_button.size.x, 44.0)
		and is_equal_approx(layer.abort_button.anchor_right, 0.0),
		"#69: deploy->combat resets abort_button anchors and width from 96px back to 44px in open command drawer")
	layer._set_command_drawer_open(false, true)

	# #48 (music): battle_music_context reads real 'waves' key instead of non-existent wave_count
	var music_w0: Dictionary = page.battle_music_context()
	check(not bool(music_w0.get("final_wave", true)),
		"#48: battle_music_context reports final_wave=false on wave 0 of multi-wave stage")
	var snap_w2: Dictionary = page.team_snaps[0].duplicate(true)
	snap_w2["wave"] = int(snap_w2.get("waves", 3)) - 1
	page.team_snaps[0] = snap_w2
	var music_w2: Dictionary = page.battle_music_context()
	check(bool(music_w2.get("final_wave", false)) and float(music_w2.get("intensity", 0.0)) > float(music_w0.get("intensity", 0.0)),
		"#48: battle_music_context ramps intensity and marks final_wave=true on last wave")

	# #48 (finisher slowmo): interrupting slowmo after hitstop ended restores sprite speed_scale to 1.0
	bv._hitstop_active = false
	bv._finisher_slowmo = 0.14
	for sp: AnimatedSprite2D in bv._sprites.values():
		sp.speed_scale = 0.30
	bv.set_motion_enabled(false)
	var all_restored_motion := true
	for sp: AnimatedSprite2D in bv._sprites.values():
		if not is_equal_approx(sp.speed_scale, 1.0):
			all_restored_motion = false
	check(all_restored_motion and not bv._sprites.is_empty(),
		"#48: disabling motion during finisher slowmo restores surviving sprite speed_scale to 1.0")
	bv.set_motion_enabled(true)
	bv._hitstop_active = false
	bv._finisher_slowmo = 0.14
	for sp: AnimatedSprite2D in bv._sprites.values():
		sp.speed_scale = 0.30
	var next_enc: Dictionary = bv.snapshot.duplicate(true)
	next_enc["core_v2"] = false
	next_enc["encounter_id"] = int(next_enc.get("encounter_id", 1)) + 1
	next_enc["wave"] = 0
	bv._hit_marks["stale_hit"] = {"age": 0.0, "life": 0.2}
	bv._shake_amp = 3.0
	bv.set_snapshot(next_enc)
	var all_restored_wave := true
	for sp: AnimatedSprite2D in bv._sprites.values():
		if not is_equal_approx(sp.speed_scale, 1.0):
			all_restored_wave = false
	check(all_restored_wave, "#48: wave/encounter change during finisher slowmo restores sprite speed_scale to 1.0")
	# #82: legacy-mode same wave with new encounter_id triggers full cleanup
	check(not bv._hit_marks.has("stale_hit") and is_zero_approx(bv._shake_amp),
		"#82: encounter_id change clears battle state even in legacy mode (core_v2=false)")

	# #82 (HUD): new encounter_id does not emit false battle_pause SFX, while deploy->combat still emits battle_start
	var hud_sounds: Array[String] = []
	var sound_cb := func(kind: String, _vol: float) -> void:
		hud_sounds.append(kind)
	layer.sound_requested.connect(sound_cb)
	var base_hud_snap: Dictionary = next_enc.duplicate(true)
	base_hud_snap["phase"] = "combat"
	base_hud_snap["paused"] = true
	base_hud_snap["finished"] = false
	base_hud_snap["encounter_id"] = 101
	layer.set_snapshot(base_hud_snap)
	hud_sounds.clear()
	var retry_hud_snap: Dictionary = base_hud_snap.duplicate(true)
	retry_hud_snap["paused"] = false
	retry_hud_snap["encounter_id"] = 102
	layer.set_snapshot(retry_hud_snap)
	check(not hud_sounds.has("battle_resume") and not hud_sounds.has("battle_pause"),
		"#82: HUD ignores pause-diff SFX across different encounter_id on same single-wave stage")
	var deploy_hud_snap: Dictionary = base_hud_snap.duplicate(true)
	deploy_hud_snap["phase"] = "deploy"
	deploy_hud_snap.erase("encounter_id")
	layer.set_snapshot(deploy_hud_snap)
	hud_sounds.clear()
	var start_hud_snap: Dictionary = base_hud_snap.duplicate(true)
	start_hud_snap["phase"] = "combat"
	start_hud_snap["paused"] = false
	start_hud_snap["wave"] = 0
	start_hud_snap["encounter_id"] = 103
	layer.set_snapshot(start_hud_snap)
	check(hud_sounds.has("battle_start"), "#82: deploy->combat transition still emits battle_start sound")
	layer.sound_requested.disconnect(sound_cb)

	# #83: switching between settled victory and settled defeat teams updates TriumphBackdrop active state
	var win_snap: Dictionary = base_hud_snap.duplicate(true)
	win_snap["finished"] = true
	win_snap["team"] = 0
	win_snap["settlement"] = {"won": true, "mutual": false, "first_clear": false, "wave": 1, "waves": 1, "seconds": 10, "stage": "风林 第一关", "unit_stats": []}
	var lose_snap: Dictionary = win_snap.duplicate(true)
	lose_snap["team"] = 1
	lose_snap["settlement"] = {"won": false, "mutual": false, "first_clear": false, "defeat_reason": "wipe", "wave": 1, "waves": 1, "seconds": 10, "stage": "风林 第二关", "unit_stats": []}
	layer._reset_ending()
	layer._saw_combat = false
	layer.set_motion_enabled(true)
	layer.set_snapshot(win_snap)
	await _frames(2)
	check(layer.settle_panel.visible and bool(layer.settle_sparks.active),
		"#83: victory settlement activates TriumphBackdrop sparks")
	layer.set_snapshot(lose_snap)
	await _frames(2)
	check(layer.settle_panel.visible and not bool(layer.settle_sparks.active),
		"#83: switching to settled defeat team disables TriumphBackdrop sparks")
	layer.set_snapshot(win_snap)
	await _frames(2)
	check(bool(layer.settle_sparks.active),
		"#83: switching back to settled victory team re-enables TriumphBackdrop sparks")
	prov_a.abort_run()
	await _frames(2)

	# #66: Team B recalling all deployed heroes emits party_count=0, disables abort_button, and confirm_deployment returns error + feedback
	prov_b.request_stage(Expedition.stage_id_at(1))
	prov_b.request_deploy()
	page.focus_team(1)
	await _frames(3)
	var b_captured: Array[Dictionary] = []
	var b_cap := func(s: Dictionary) -> void:
		b_captured.append(s)
	prov_b.battle_changed.connect(b_cap)
	prov_b.recall_deployed_hero("ranger")
	await _frames(2)
	prov_b.battle_changed.disconnect(b_cap)
	var b_snap: Dictionary = b_captured[-1] if not b_captured.is_empty() else {}
	check(int(b_snap.get("party_count", -1)) == 0 and layer.abort_button.disabled,
		"#66: recalling all Team B heroes emits party_count=0 and disables start blade")
	controller._on_deployment_confirm()
	await _frames(2)
	check(prov_b._deploying and layer.deploy_feedback_pill.visible and not layer.deploy_feedback_label.text.is_empty(),
		"#66: confirm_deployment failure returns validation reason and shows deployment feedback")
	prov_b.cancel_deployment()
	await _frames(2)

	# #49 (map inertia) & #84 (wheel factor == 0.0)
	var map_view: Control = page.map_view
	map_view.set_motion_enabled(true)
	map_view.set_scroll_offset(600.0)
	await _frames(2)
	var map_center := map_view.get_global_rect().get_center()
	var wheel_zero := InputEventMouseButton.new()
	wheel_zero.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_zero.pressed = true
	wheel_zero.factor = 0.0
	wheel_zero.position = map_center
	var before_wheel: float = map_view.scroll_offset
	map_view._input(wheel_zero)
	check(map_view.scroll_offset > before_wheel + 1.0,
		"#84: map mouse wheel with factor=0.0 falls back to 1.0 and scrolls map")

	map_view.set_scroll_offset(600.0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = map_center
	map_view._input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = map_center - Vector2(60.0, 0.0)
	map_view._input(drag)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = drag.position
	map_view._input(up)
	var release_vel: float = map_view._scroll_velocity
	var offset_at_release: float = map_view.scroll_offset
	map_view._process(0.05)
	check(absf(release_vel) > 6.0 and map_view.scroll_offset > offset_at_release,
		"#49: expedition map drag release preserves scroll velocity for inertial glide")
	map_view._scroll_velocity = 0.0

	# #85: Main._on_gameplay_action refreshes expedition preparation on shop/caravan/party actions
	var shell := MainShell.new()
	shell.expedition_providers = [prov_a, prov_b]
	prov_a.request_stage(Expedition.stage_id_at(0))
	await _frames(2)
	BagShop.add_item(model.state, Supplies.BENTO, 1)
	shell._on_gameplay_action("shop_buy_daily", "0", &"bag_shop", {"ok": true})
	await _frames(2)
	var sup_owned: int = int(page.team_prep.get(0, {}).get("supplies", {}).get("owned", {}).get(Supplies.BENTO, 0))
	check(sup_owned >= 1 and page.supply_prep_button.visible,
		"#85: Main._on_gameplay_action refreshes expedition supplies after shop_buy_daily")

	# #58: ExpeditionDualRoster.show_feedback auto-hides under reduced motion via _feedback_timer
	var dual: Control = page.dual_roster
	dual.set_motion_enabled(false)
	dual.show_feedback("test feedback")
	check(dual.feedback_label.visible and dual._feedback_timer != null and not dual._feedback_timer.is_stopped(),
		"#58: ExpeditionDualRoster schedules auto-hide timer in reduced-motion mode")
	dual._feedback_timer.timeout.emit()
	check(not dual.feedback_label.visible,
		"#58: ExpeditionDualRoster hides feedback when reduced-motion timer fires")
	dual.set_motion_enabled(true)

	# #91: 9.1 远征侧已切断药油浮层，present 不再生成药油行且保持隐藏
	var oil_snap: Dictionary = model.snapshot().forge
	page.oil_slip.present(oil_snap, 0)
	check(page.oil_slip.rows_box.get_child_count() == 0 and not page.oil_slip.visible,
		"#91: 9.1 ExpeditionOilPopover renders no oil rows and stays hidden")
	model.state.party = ["knight", "ranger", "mage"]
	shell._on_gameplay_action("party_assign", "mage@0@2", &"roster", {"ok": true})
	await _frames(2)
	check(String(page.team_prep.get(0, {}).get("team", "")).contains("3"),
		"#85: Main._on_gameplay_action refreshes expedition team summary after party_assign")
	shell.free()


func _check_paladin_contact() -> void:
	const PALADIN := "Humans/Knight/Paladin"
	const ARCHON := "Humans/Warlock/Archon"
	var old_save := Expedition.Data.starting_state()
	old_save.slots.cleric = {"archetype": "cleric", "name": "祈师", "visual": PALADIN}
	old_save.roster = [{"id": "cleric", "archetype": "cleric", "level": 7, "gear": 2, "spec": "zeal"}]
	old_save.party = ["cleric"]
	var restored := SaveStore.validate(old_save)
	check(not restored.is_empty() and restored.slots.cleric.visual == PALADIN
		and restored.slots.cleric.archetype == "knight" and restored.roster[0].archetype == "knight"
		and restored.roster[0].level == 7 and restored.roster[0].gear == 2
		and restored.roster[0].spec == "bulwark" and restored.party == ["cleric"]
		and Expedition.Data.slot_hero(restored.slots, "cleric").name == "誓卫",
		"saved Paladin keeps his appearance, level, gear and team while moving to the matching knight branch")
	if restored.is_empty():
		return
	var slots: Dictionary = restored.slots
	var roster := [{"id": "cleric", "archetype": "knight", "level": 1, "gear": 0, "spec": "bulwark"}]
	check(Expedition.Data.visual_of("cleric") == ARCHON
		and Expedition.hero_class_id("cleric", [{"id": "cleric"}]) == "mage",
		"the default cleric appearance is ranged")
	check(Expedition.hero_class_id("cleric", roster, slots) == "tank", "the restored Paladin uses the melee class")
	var attack := Expedition.StatMapper.expedition_definition("knight", roster[0], PALADIN, {"range_add": 1.0})
	check(is_equal_approx(attack.range, 1.45) and attack.aoe_radius == 0.0 and attack.projectile_speed == 0.0, "reach modifiers extend melee reach without turning the sword thrust into a projectile")
	for index in Expedition.total_stages():
		var map := Expedition.map_of(index)
		var fixed: Array = Expedition.deployable_cells(map).fixed
		if fixed.is_empty():
			continue
		var saved := {"cleric":fixed[0]}
		var spawn := Expedition.preview_deployment_snapshot(index, ["cleric"], roster, saved, slots)
		check(spawn.units[0].cell != fixed[0] and not spawn.units[0].can_fixed and spawn.units[0].class_id == "tank", "old saved high-ground spot falls back to legal melee deployment")
		break
	var run := Expedition.new()
	var start_errors := run.begin(0, ["cleric"], roster, 7, {}, slots)
	check(start_errors.is_empty(), "official expedition accepts the close-combat definition")
	if not start_errors.is_empty():
		return
	var start: Vector2 = _actor_in(run.snapshot().units, "p0").position
	var approached := false
	var melee := false
	var projectile := false
	for tick in 900:
		var before := run.underflows()
		run.tick(1.0/60.0)
		if run.underflows() > before:
			OS.delay_msec(2)
		var snapshot := run.snapshot()
		if snapshot.units.is_empty():
			break
		var actor := _actor_in(snapshot.units, "p0")
		if actor.is_empty():
			break
		approached = approached or actor.position.distance_to(start) > 1.0
		for shot: Dictionary in snapshot.projectiles:
			projectile = projectile or shot.get("source_id","") == "p0"
		for hit: Dictionary in snapshot.hits:
			if hit.source_id == "p0":
				melee = hit.kind == "melee" and actor.position.distance_to(hit.position) < .90
		if melee:
			break
	check(approached and melee and not projectile, "Paladin walks to contact and lands a real melee hit")
	run.close()

	var model := Model.new()
	model.state.slots = slots
	model.state.roster = roster
	model.state.party = ["cleric"]
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	provider.set_playback_speed(2.0)
	var published := {"preparing": false, "release": false}
	provider.battle_changed.connect(func(snapshot: Dictionary):
		var actor := _actor_in(snapshot.get("units", []), "p0")
		if actor.has("windup_progress") and not snapshot.swings.has("p0"):
			published.preparing = true
		if snapshot.get("swings", {}).has("p0"):
			published.release = true)
	# A tight headless loop can consume the prefill before the worker is scheduled.
	for tick in 450:
		var misses := provider.run.underflows()
		provider.tick(1.0 / 60.0)
		if provider.run.underflows() > misses:
			OS.delay_msec(2)
		if published.release or not provider.run.active():
			break
	check(published.preparing and published.release, "double speed publishes windup and release separately")
	provider.reset_session()


func _check_individual_identity_chain(dual_roster: Control) -> void:
	var five := FiveModel.new()
	var s: Dictionary = five.state
	var f: Dictionary = s.five_class
	s.camp = 10
	f.buildings.fire = 10
	var a := FiveRules.add_individual(s, "cleric")
	var b := FiveRules.add_individual(s, "cleric")
	var c := FiveRules.add_individual(s, "cleric")
	check(not a.is_empty() and not b.is_empty() and not c.is_empty()
		and a != b and b != c and a != c
		and FiveRules.template_id(a) == "cleric"
		and FiveRules.template_id(b) == "cleric"
		and FiveRules.template_id(c) == "cleric",
		"9.2: three same-template individuals get distinct stable uids")
	var member_a: Dictionary = five.member_by_id(a)
	var member_b: Dictionary = five.member_by_id(b)
	member_a.level = 5
	member_b.level = 3
	var w_uid := FiveRules.new_item(f, "weapon", 0, 1, "cleric")
	EquipmentLedger.initialize(f.inventory[w_uid])
	f.inventory[w_uid].enhance = 2
	f.members[a].items.weapon = w_uid
	f.members[a].guard = b
	s.party = [a, b]
	s.party_b = [c]
	five.sync_profiles()

	check(five.party_of(0) == [a, b] and five.party_of(1) == [c],
		"9.2: Team A accepts two same-template individuals while Team B holds a third")
	check(not PartyRules.can_join(five, 1, a).ok and not PartyRules.can_join(five, 0, c).ok,
		"9.2: same individual cannot belong to both teams simultaneously")

	# Team lock preserves individual checks
	five.set_expedition_party_locked(0, true)
	check(not bool(five.execute("party_assign", "%s@1@-1" % a).ok)
		and not bool(five.execute("party_assign", "%s@-1@-1" % a).ok),
		"9.2: locked Team A blocks moving or removing individual A")
	five.set_expedition_party_locked(0, false)

	# Cross-team transfer and swap keep distinct individuals
	var move_res := five.execute("party_assign", "%s@1@0" % a)
	check(bool(move_res.ok) and five.party_of(0) == [c, b] and five.party_of(1) == [a],
		"9.2: cross-team swap exchanges same-template individuals by uid")
	var swap_back := five.execute("party_assign", "%s@0@0" % a)
	check(bool(swap_back.ok) and five.party_of(0) == [a, b] and five.party_of(1) == [c],
		"9.2: cross-team swap restores Team A [a, b] and Team B [c]")

	# Distinct cells and formation save/restore roundtrip (dynamic uids not dropped by Data.SLOTS)
	var map_data := Expedition.map_of(0)
	var map_id := String(map_data.get("id", "camp_road"))
	var defaults := Expedition.smart_default_placements(map_data, [a, b], s.roster, s.slots)
	check(defaults.size() == 2 and defaults.has(a) and defaults.has(b) and defaults[a] != defaults[b],
		"9.2: same-template individuals get distinct default deployment cells")
	var all_cells: Array = Expedition.deployable_cells(map_data).all
	var cell_a: Vector2i = defaults[a]
	var cell_b: Vector2i = defaults[b]
	var cell_c: Vector2i = all_cells[all_cells.size() - 1]
	PartyRules.set_formation_for_map(five, map_id, {a: cell_a, b: cell_b, c: cell_c})
	var loaded_form := PartyRules.formation_for_map(five.state, map_id)
	check(loaded_form.get(a) == cell_a and loaded_form.get(b) == cell_b and loaded_form.get(c) == cell_c,
		"9.2: formation_for_map retains dynamic individual keys without dropping them")

	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(five.export_state())))
	check(not saved.is_empty(), "9.2: dual-roster save with same-template individuals validates")
	if not saved.is_empty():
		var restored := FiveModel.new()
		restored.restore_state(saved)
		var rform := PartyRules.formation_for_map(restored.state, map_id)
		check(restored.party_of(0) == [a, b] and restored.party_of(1) == [c]
			and rform.get(a) == cell_a and rform.get(b) == cell_b and rform.get(c) == cell_c
			and int(restored.member_by_id(a).level) == 5 and int(restored.member_by_id(b).level) == 3,
			"9.2: save/restore roundtrip preserves teams, formation cells, and distinct levels")

	# Real V2Setup.build verification: p0/p1 <-> uid, kit_profile.id == template, member_id == uid, guard_id == p1
	var setup := V2Setup.build(0, [a, b], s.roster, 7, {a: cell_a, b: cell_b}, s.slots, {})
	check(bool(setup.get("ok", false)) and setup.placements.size() == 2,
		"9.2: V2Setup.build accepts two same-template individuals on distinct cells")
	if bool(setup.get("ok", false)) and setup.placements.size() == 2:
		var p0: Dictionary = setup.placements[0]
		var p1: Dictionary = setup.placements[1]
		var kp0: Dictionary = p0.stats.get("kit_profile", {})
		var kp1: Dictionary = p1.stats.get("kit_profile", {})
		check(p0.id == "p0" and p0.hero_id == a and p1.id == "p1" and p1.hero_id == b,
			"9.2: battle unit ids p0/p1 map 1:1 to individual uids")
		check(kp0.get("id", "") == "cleric" and kp0.get("member_id", "") == a and kp0.get("template_id", "") == "cleric"
			and kp1.get("id", "") == "cleric" and kp1.get("member_id", "") == b and kp1.get("template_id", "") == "cleric",
			"9.2: kit_profile.id stays template while member_id points to target individual")
		check(String(p0.stats.get("guard_id", "")) == "p1",
			"9.2: guard target resolves by individual uid to battle unit p1")
		check(float(p0.stats.damage) > float(p1.stats.damage) and float(p0.stats.heal_base) > float(p1.stats.heal_base),
			"9.2: equipped/higher-level individual carries distinct battle stats and heal_base")
	check(not bool(V2Setup.build(0, [a, a], s.roster, 7, {a: cell_a, b: cell_b}, s.slots, {}).get("ok", false)),
		"9.2: V2Setup.build rejects deploying the same individual twice")

	# Dual roster UI: same-template tiles distinct + >25 reserve members remain accessible
	dual_roster._render_sig = ""
	dual_roster.present(five.snapshot(), 0)
	await _frames(2)
	var camp0_ids: Array[String] = []
	for child in dual_roster.camp_slots_rows[0].get_children():
		if child.get("hero_id") != null and not String(child.hero_id).is_empty():
			camp0_ids.append(String(child.hero_id))
	var camp1_ids: Array[String] = []
	for child in dual_roster.camp_slots_rows[1].get_children():
		if child.get("hero_id") != null and not String(child.hero_id).is_empty():
			camp1_ids.append(String(child.hero_id))
	check(camp0_ids == [a, b] and camp1_ids == [c],
		"9.2: dual roster UI displays both same-template Team A tiles and Team B tile without dedup")
	check(bool(dual_roster._eval_local_assign(a, 0, 1).get("ok", false))
		and bool(dual_roster._eval_local_assign(a, 1, 0).get("ok", false)),
		"9.2: dual roster UI allows reordering/swapping same-template individuals")

	var extra_ids: Array[String] = []
	for _i in 26:
		var uid := FiveRules.add_individual(s, "rogue")
		if not uid.is_empty():
			extra_ids.append(uid)
	five.sync_profiles()
	dual_roster._render_sig = ""
	dual_roster.present(five.snapshot(), 0)
	await _frames(2)
	var reserve_ids: Array[String] = []
	for child in dual_roster.reserve_row.get_children():
		if child.get("hero_id") != null:
			reserve_ids.append(String(child.hero_id))
	var all_reserve_present := true
	for uid in extra_ids:
		if not reserve_ids.has(uid):
			all_reserve_present = false
			break
	check(extra_ids.size() == 26 and reserve_ids.size() >= 26 and all_reserve_present and dual_roster.reserve_scroller.visible,
		"9.2: reserve bench exposes >25 individuals inside horizontal scroller without truncation")


func _actor_in(units: Array, id: String) -> Dictionary:
	for unit: Dictionary in units:
		if unit.id == id:
			return unit
	return {}
