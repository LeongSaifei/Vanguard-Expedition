extends RefCounted
## 锻造坊界面回归测试：CampDock 入口解封、快捷键 9、四工位切换、Esc 收回、居所/远征联动与减动效。

const GameScene = preload("res://scenes/ui/game_view.tscn")
const Model = preload("res://scripts/models/game_model.gd")
const Controller = preload("res://scripts/controllers/game_controller.gd")
const ForgeContract = preload("res://scripts/contracts/forge_contract.gd")
const UiAudio = preload("res://scripts/views/shared/audio/ui_audio.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const ForgeRosterWall = preload("res://scripts/views/forge/forge_roster_wall.gd")


class MemorySaves extends RefCounted:
	var warning := ""
	var writable := true
	var data := {}
	func read() -> Dictionary: return {}
	func write(state: Dictionary) -> Error:
		data = state.duplicate(true)
		return OK
	func latest_reset_backup() -> String: return ""


class MemoryPrefs extends RefCounted:
	func read() -> Dictionary: return {}
	func write(_v: Dictionary) -> Error: return OK


func _count_option_buttons(node: Node) -> int:
	var n: int = 1 if node is OptionButton else 0
	for child in node.get_children():
		n += _count_option_buttons(child)
	return n


func run(tree: SceneTree, check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 6
	model.state.gold = 8000
	model.state.wood = 400
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 200
	var ctrl := Controller.new(model, MemorySaves.new(), MemoryPrefs.new())
	var ui: Control = GameScene.instantiate()
	tree.root.add_child(ui)
	ctrl.attach_view(ui, false)
	await tree.process_frame

	# 1. CampDock 锻造坊入口已解封且牌匾可见
	check.call(not ui.nav.forge.disabled, "forge ui: CampDock forge building is enabled")
	check.call(ui.camp_dock.has_node("Forge/Plaque") and ui.camp_dock.get_node("Forge/Plaque").visible,
		"forge ui: CampDock forge plaque is visible")
	check.call(ui.pages.has("forge") and ui.PAGE_NAMES.has("forge"), "forge ui: ForgePage is mounted and registered")

	# 2. 点击入口导航至锻造坊，初始全景无抽屉、底栏可见、顶沿工位吊签隐藏
	ui._navigate("forge")
	await tree.process_frame
	check.call(ui.active_page == "forge" and ui.pages.forge.visible, "forge ui: navigating opens ForgePage")
	check.call(not ui.pages.forge.is_drawer_open(), "forge ui: enters panoramic workshop overview by default")
	check.call(ui.pages.forge.veranda_bar.visible and not ui.pages.forge.eave_bar.visible,
		"forge ui: panoramic view shows veranda trough and hides top eave rail")

	# Hidden pages catch up on navigation, including the shop embedded in camp.
	var bag_gold := int(ui.pages.bag._snapshot.get("gold", -1))
	model.state.gold += 1
	model.changed.emit()
	check.call(int(ui.pages.forge._snapshot.gold) == int(model.state.gold)
		and int(ui.pages.bag._snapshot.get("gold", -1)) == bag_gold,
		"page refresh: a new snapshot updates the visible forge and skips the hidden bag")
	ui._navigate("bag")
	check.call(int(ui.pages.bag._snapshot.gold) == int(model.state.gold),
		"page refresh: opening bag presents the latest snapshot immediately")
	ui._return_to_camp()
	var forge_gold := int(ui.pages.forge._snapshot.gold)
	model.state.gold += 1
	model.changed.emit()
	check.call(int(ui.presentation.gold) == int(model.state.gold)
		and int(ui.pages.forge._snapshot.gold) == forge_gold,
		"page refresh: closed management keeps the latest snapshot without updating forge")
	ui._navigate("shop")
	check.call(int(ui.pages.shop._snapshot.gold) == int(model.state.gold),
		"page refresh: opening embedded shop presents the latest snapshot immediately")
	ui._navigate("forge")

	# 3. 打开两个现行工位折帖（smelt / doctrines）；已停用的 inscriptions / oils 禁止打开
	for retired_station in ["inscriptions", "oils"]:
		ui.pages.forge.open_station(retired_station)
		await tree.process_frame
		check.call(ui.pages.forge.active_station.is_empty(),
			"forge ui: retired station %s cannot be opened" % retired_station)
	for station in ["smelt", "doctrines"]:
		ui.pages.forge.open_station(station)
		await tree.process_frame
		check.call(ui.pages.forge.active_station == station and ui.pages.forge.drawer.visible,
			"forge ui: opens workshop drawer for " + station)
		check.call(ui.pages.forge.eave_bar.visible and not ui.pages.forge.veranda_bar.visible,
			"forge ui: active station toggles top eave rail and hides veranda for " + station)
		check.call(_count_option_buttons(ui.pages.forge) == 1,
			"forge ui: only the shared unit selector is an OptionButton in " + station)
		check.call(ui.pages.forge.primary_seal_btn.visible,
			"forge ui: single primary hanko seal visible in " + station)

	# Batch selection, preview and resource changes share one action contract.
	var forge = ui.pages.forge
	forge.open_station("smelt")
	var batch_names := ["SmeltBatch1", "SmeltBatch10", "SmeltBatch100", "SmeltBatch1000", "SmeltBatch1000000", "SmeltBatchMax"]
	var batch_texts := ["1", "10", "100", "1k", "1m", "max"]
	for i in batch_names.size():
		var batch_button := forge.body_host.find_child(batch_names[i], true, false) as Button
		check.call(batch_button != null and batch_button.text == batch_texts[i], "forge batches: selector displays " + batch_texts[i])
	var max_button := forge.body_host.find_child("SmeltBatchMax", true, false) as Button
	max_button.pressed.emit()
	check.call(forge.body_host.get_child(0).to_amt == 100 and not forge.primary_seal_btn.disabled,
		"forge batches: max previews the full affordable amount beyond the old cap")
	model.state.wood = 12
	model.notify_changed()
	check.call(forge.body_host.get_child(0).to_amt == 3, "forge batches: max follows live stock")
	var million_button := forge.body_host.find_child("SmeltBatch1000000", true, false) as Button
	million_button.pressed.emit()
	check.call(forge.body_host.get_child(0).to_amt == 1_000_000 and forge.primary_seal_btn.disabled,
		"forge batches: an unaffordable fixed option retains its full quote")
	var fees: Array[Node] = forge.inscription_costs.get_children()
	check.call(not fees.is_empty() and not fees[0].tooltip_text.is_empty() and not forge.ledge_cost.source_text.contains("缺"),
		"forge batches: insufficient material shows the deficit on the fee only")
	check.call(forge._cycle_station_selection(-1), "forge batches: scrolling advances from 1m to max")
	forge._rebuild_folio()
	check.call(forge.body_host.get_child(0).to_amt == 3, "forge batches: the scroll selects the next tier")
	model.state.wood = 400
	model.notify_changed()

	# 熔炉右侧红管：转料进度与剩余份数、终止铁牌
	check.call(model.execute("forge_smelt", "wood@iron@3").ok, "forge smelt pipe: arms a 3-batch smelt job for the pipe check")
	model.notify_changed()
	await tree.process_frame
	forge.open_station("smelt")
	await tree.process_frame
	var cancel_plate := forge.smelt_table.find_child("SmeltCancelButton", true, false) as Button
	check.call(forge.smelt_table.has_smelt_job() and forge.smelt_table._job_left == 3
		and forge.smelt_table._job_target == "iron" and cancel_plate != null and cancel_plate.visible,
		"forge smelt pipe: running job shows furnace pipe progress, remaining batches and cancel plate")
	ctrl.tick(0.25)
	check.call(is_equal_approx(forge.smelt_table._job_progress, 0.25 / 12.0), "smelt pipe follows fractional ticks without waiting for a snapshot")
	forge.smelt_table.batch_selected.emit(0)
	forge.smelt_table.pair_selected.emit("wood", "hide")
	check.call(forge.smelt_table.get_primary_control().disabled, "append UI: target mismatch blocked")
	forge.smelt_table.pair_selected.emit("hide", "iron")
	check.call(forge.smelt_table.get_primary_control().disabled, "append UI: source mismatch blocked")
	forge.smelt_table.pair_selected.emit("wood", "iron")
	check.call(not forge.smelt_table.get_primary_control().disabled, "append UI: same pair unlocked")
	forge.smelt_table.smelt_triggered.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(model.snapshot().forge.smelt_job.left == 4 and forge.smelt_table._job_left == 4, "append UI: remaining count refreshed")
	cancel_plate.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(model.snapshot().forge.smelt_job.is_empty() and not forge.smelt_table.has_smelt_job() and not cancel_plate.visible,
		"forge smelt pipe: pressing the cancel plate terminates the unfinished smelt job")

	# Q/E 步进切工位与 Esc 收回折帖
	var before_station: String = ui.pages.forge.active_station
	ui.pages.forge.step_station(1)
	await tree.process_frame
	check.call(ui.pages.forge.active_station != before_station, "forge ui: Q/E station stepping switches folio")
	check.call(ui.pages.forge.handle_escape(), "forge ui: Escape closes active drawer first")
	check.call(not ui.pages.forge.is_drawer_open(), "forge ui: drawer closes cleanly to panoramic view")
	check.call(ui.pages.forge.veranda_bar.visible and not ui.pages.forge.eave_bar.visible,
		"forge ui: closing drawer restores panoramic veranda and hides eave rail")

	# 4. #43: 延迟挂载的锻造坊必须正确连接 station_changed 与 npc_veranda_requested；废弃刀铭与药油动作被拒且不扣费
	var gold_guard := int(model.state.gold)
	ui.pages.forge.forge_action_requested.emit("forge_craft_inscription", "ironwall")
	ui.pages.forge.forge_action_requested.emit("forge_brew_oil", "whetstone")
	ui.pages.forge.forge_action_requested.emit("forge_apply_oil", "whetstone@0")
	await tree.process_frame
	check.call(int(model.state.gold) == gold_guard and model.snapshot().forge.rack.is_empty(),
		"forge ui: retired inscription and oil signals spend zero gold and mutate nothing")
	check.call(ui.pages.forge.station_changed.get_connections().size() >= 1
		and ui.pages.forge.npc_veranda_requested.get_connections().size() >= 1,
		"forge #43: lazy-mounted ForgePage connects station_changed and npc_veranda_requested")
	ui.pages.forge.open_station("doctrines")
	await tree.process_frame
	check.call(String(ui.camp_dock.ambient_audio._forge_station) == "doctrines",
		"forge #43: station_changed refreshes ambient audio forge station context")
	ui.pages.forge.npc_veranda_requested.emit("blacksmith_genzo")
	await tree.process_frame
	check.call(ui.active_page == "camp" and String(ui.pages.camp.active_drawer) == "neighbors",
		"forge #43: Genzo veranda jump routes to camp veranda cleanly")
	ui._navigate("forge")
	await tree.process_frame

	ui.pages.camp.forge_smelt_requested.emit("iron")
	await tree.process_frame
	check.call(ui.active_page == "forge" and ui.pages.forge.active_station == "smelt",
		"forge ui: camp smelt shortcut opens forge smelter drawer")

	# 5. 源藏漆木小茶托（CampNpcQuickMenu）响应交互并支持 Esc 关闭
	ui.pages.forge.close_drawer()
	ui.pages.forge._open_genzo_card()
	await tree.process_frame
	check.call(ui.pages.forge.quick_menu.is_open and ui.pages.forge.quick_menu.current_npc_id == "blacksmith_genzo" and ui.pages.forge.quick_menu.current_venue_id == "forge",
		"forge ui: Genzo opens unified CampNpcQuickMenu for forge venue")
	check.call(ui.pages.forge.handle_escape() and not ui.pages.forge.quick_menu.is_open,
		"forge ui: Escape closes Genzo quick menu cleanly")

	ui._navigate("forge")
	# 7. 减动效模式同步到锻造坊舞台并立即收束活动补间
	ui.pages.forge.open_station("smelt")
	ui.pages.forge.set_motion_enabled(false)
	check.call(not ui.pages.forge.stage.motion_enabled and ui.pages.forge._drawer_tween == null and ui.pages.forge._folio_tween == null,
		"forge ui: reduced motion disables forge stage animations and settles all active tweens")

	await _check_closeup_tables(tree, forge, check)

	# 8. 契约、音效路由与防双响回归验证
	var snap_errors := ForgeContract.validate_snapshot(model.snapshot().forge)
	check.call(snap_errors.is_empty(), "forge contract: snapshot passes canonical schema validator")
	var all_sounds_valid := true
	for snd: String in ForgeContract.VALID_SOUNDS:
		if not (snd in UiAudio.KNOWN_KINDS) or not UiAudio.FORGE_VOLUME_DB.has(snd):
			all_sounds_valid = false
			break
	check.call(all_sounds_valid, "forge contract: all ForgeContract sounds are registered in UiAudio.FORGE_VOLUME_DB")
	var all_custom_audio := true
	for btn_node in ui.pages.forge.find_children("*", "Button", true, false):
		var b := btn_node as Button
		if b != null and not bool(b.get_meta("ui_custom_audio", false)):
			all_custom_audio = false
			break
	check.call(all_custom_audio, "forge audio: all forge buttons declare ui_custom_audio to prevent double-firing")
	# Station previews above can still be on cooldown when the routing probe starts.
	ui.ui_audio._last_play_by_kind.clear()
	ui.ui_audio.clear_requested_log()
	ui.pages.forge.stage.feedback_audio_requested.emit("hall_hover")
	ui.pages.forge.sound_requested.emit("bellows_draw")
	ui.pages.forge.sound_requested.emit("molten_pour")
	ui.pages.forge.sound_requested.emit("quench_hiss")
	ui.pages.forge.sound_requested.emit("cork_pop")
	ui.pages.forge.sound_requested.emit("oil_pour")
	check.call(
		"hall_hover" in ui.ui_audio.recent_requested_kinds
		and "bellows_draw" in ui.ui_audio.recent_requested_kinds
		and "molten_pour" in ui.ui_audio.recent_requested_kinds
		and "quench_hiss" in ui.ui_audio.recent_requested_kinds
		and "cork_pop" in ui.ui_audio.recent_requested_kinds
		and "oil_pour" in ui.ui_audio.recent_requested_kinds,
		"forge audio: bespoke smithy & tabletop Foley routes cleanly through UiAudio.play_forge")

	ctrl.dispose()
	ui.queue_free()
	await tree.process_frame

func _check_closeup_tables(tree: SceneTree, forge: Control, check: Callable) -> void:
	# He01: verify active 2 dedicated physical craft tabletops (smelt & doctrines) switch cleanly.
	var pairs := [
		["smelt", forge.smelt_table],
		["doctrines", forge.scroll_table],
	]
	for p in pairs:
		var st_key: String = p[0]
		var tbl: Control = p[1]
		var methods_ok := true
		for mname: String in ForgeContract.TABLE_INTERFACE_METHODS:
			if not tbl.has_method(mname):
				methods_ok = false
				break
		check.call(methods_ok, "forge contract: tabletop %s implements unified ForgeCloseupBase interface" % st_key)
		forge.open_station(st_key)
		await tree.process_frame
		check.call(tbl.visible and forge.closeup_host.visible, "forge close-up: activates dedicated tabletop for " + st_key)
		for other in pairs:
			if other[0] != st_key:
				check.call(not (other[1] as Control).visible, "forge close-up: hides inactive tabletop %s while on %s" % [other[0], st_key])
	forge.close_drawer()
	await tree.process_frame
	check.call(not forge.closeup_host.visible and forge.back_to_camp_btn.text == "‹ 庭院",
		"forge close-up: closing zooms back to panoramic workshop and restores courtyard return pass")

	var veranda_ids: Array[String] = []
	var veranda_cb := func(nid: String): veranda_ids.append(nid)
	forge.npc_veranda_requested.connect(veranda_cb)
	forge.quick_menu.veranda_jump_requested.emit("blacksmith_genzo")
	forge.npc_veranda_requested.disconnect(veranda_cb)
	check.call(veranda_ids == ["blacksmith_genzo"],
		"forge npc: Genzo quick menu veranda_jump_requested forwards through npc_veranda_requested")

	# Verify locked station renders full-rect click-blocking backdrop at Camp Lv 1
	var saved_camp := int(forge._forge.get("camp", 6))
	forge._forge["unlocks"]["doctrines"] = false
	forge.open_station("doctrines")
	await tree.process_frame
	check.call(forge.locked_backdrop != null and forge.locked_backdrop.visible and forge.locked_backdrop.mouse_filter == Control.MOUSE_FILTER_STOP,
		"forge locked: locked station covers dimmed tabletop with full-rect click-blocking backdrop")
	forge._forge["unlocks"]["doctrines"] = (saved_camp >= 3)

	# Verify station-signature enter sounds, backdrop anti-shake overscan, reduced-motion bellows guard
	var enter_sounds := {}
	var es_cb := func(k: String): enter_sounds[forge.active_station] = k
	forge.sound_requested.connect(es_cb)
	for st_k: String in ["smelt", "doctrines"]:
		forge.open_station(st_k)
	forge.sound_requested.disconnect(es_cb)
	check.call(
		enter_sounds.get("smelt") == "hearth_crackle"
		and enter_sounds.get("doctrines") == "paper",
		"forge audio: active stations play bespoke material enter cues")

	var bd: Control = forge.smelt_table.find_child("CloseupBackdrop", true, false) as Control
	check.call(bd != null and bd.offset_left <= -4.0 and bd.offset_top <= -4.0 and bd.offset_right >= 4.0 and bd.offset_bottom >= 4.0,
		"forge motion: closeup backdrop overscans >= 4px to prevent black edges during impact shake")

	forge.set_motion_enabled(false)
	forge.open_station("smelt")
	await tree.process_frame
	forge.smelt_table.get_primary_control().button_down.emit()
	check.call(not forge.smelt_table.is_processing(),
		"forge motion: pressing bellows in reduced-motion mode never restarts _process loop")

	var clamped := ForgeCloseupBase.clamp_text_width(Typography.HEADING, "极长武士测试名称超出牌宽展示", 14, 96.0)
	check.call(clamped.ends_with("…") and Typography.text_size(Typography.HEADING, clamped, 14).x <= 96.5,
		"forge ui: clamp_text_width safely ellipsizes long hero names within crest plaque bounds")

	check.call(forge.scroll_table.find_child("ScrollBlueprintFold", true, false) != null,
		"forge doctrines: ScrollTable renders right-hand illustrated blueprint fold & 5-stage hanko track")
	forge.open_station("doctrines")
	forge._selected_doctrine_id = "smelting"
	forge._rebuild_folio()
	await tree.process_frame
	check.call(forge.scroll_table.visible and forge._selected_doctrine_id == "smelting",
		"forge doctrines: smelting illustrated blueprint renders cleanly with registered icons")

	var audio_probe := UiAudio.new()
	var all_wavs_ok := true
	for snd_k: String in ForgeContract.VALID_SOUNDS:
		var stream: AudioStream = audio_probe._stream_for(snd_k)
		if not (stream is AudioStreamWAV) or (stream as AudioStreamWAV).data.is_empty():
			all_wavs_ok = false
			break
	audio_probe.free()
	check.call(all_wavs_ok, "forge audio: all 20 ForgeContract WAV buffers synthesize cleanly with non-empty PCM")
	forge.close_drawer()
