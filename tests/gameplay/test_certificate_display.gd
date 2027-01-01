extends SceneTree
## Exercise both real entry points through their controller and viewport layout.
const Page = preload("res://scenes/ui/components/expedition_preparation.tscn")
const Status = preload("res://scenes/ui/windows/floating_status.tscn")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const Cert = preload("res://scripts/models/expedition/certificates.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _press(root_node: Node, key: String) -> void:
	for button: Button in root_node.find_children("*", "Button", true, false):
		if button.text == GameText.five_class(key):
			button.pressed.emit()
			return
	check(false, key)


func _trial_commands() -> void:
	const Trial = preload("res://tools/expedition_trial.gd")
	check(Trial.parse_command(" time 1d6h30m ").value == 109800, "Compound online duration")
	check(Trial.parse_command("offline 30s").value == 30, "Offline seconds")
	check(Trial.parse_command("speed 100").value == 100, "Custom integer rate")
	for bad: String in ["time -5s", "offline 0h", "time 1d2d", "time 5m6", "speed 3601", "speed 0", "speed 1.5", "time 9999999999999d", "give 1"]:
		check(Trial.parse_command(bad).is_empty(), "Reject " + bad)
	var model := Model.new()
	var clock := [0.0]
	var camp := func(dt: float) -> void: clock[0] += dt
	var start := float(model.state.game_seconds)
	var seen := int(model.state.last_seen)
	Trial.advance_online(model, 60, camp)
	check(Trial.simulate_offline(model, 60, camp).is_empty() and model.state.game_seconds == start, "No test clock on a real save")
	model.use_camp_clock = true
	var free := int(Model.Tavern.snapshot(model).free)
	Trial.advance_online(model, 14400, camp)
	check(Model.Tavern.snapshot(model).free == free + 1, "Four hours restore one refresh")
	var report := Trial.simulate_offline(model, 9 * 86400, camp)
	check(report.seconds == 604800 and model.state.last_seen == seen, "Seven day cap without writing a future date")
	check(clock[0] == 619200 and model.state.game_seconds == start + clock[0], "Single credit and aligned clocks")


func _order_panel() -> void:
	var model := Model.new()
	for index in 75: model.five_victory(index / 5, index % 5 + 1, 0, false)
	model.state.gold = 20000
	var panel := preload("res://scripts/views/residence/certificate_panel.gd").new()
	panel.size = Vector2(720, 490)
	root.add_child(panel)
	panel.setup(model, 0, model.execute)
	_press(panel, "cert.settings")
	await process_frame
	await process_frame
	var weapon: Button = panel.find_child("Order_weapon", true, false)
	check(weapon.disabled, "no random profession for paid weapons")
	var mage: Button = panel.find_child("Prefer_mage", true, false)
	model.state.five_class.drops.seconds[0] = 127.0
	mage.pressed.emit()
	check(panel.reset_warning.text.contains("127"), "show lost progress")
	model.state.five_class.drops.seconds[0] = 128.0
	await process_frame
	await process_frame
	check(panel.reset_warning.text.contains("128"), "live timer preview")
	_press(panel, "cert.confirm")
	await process_frame
	await process_frame
	check(model.state.five_class.drops.seconds[0] == 0 and not panel.find_child("Order_weapon", true, false).disabled, "profession enables weapon order")
	var btn: Button = panel.find_child("Order_armor", true, false)
	check(btn != null and btn.is_visible_in_tree() and btn.size.x > 0, "late commission controls")
	check(panel.get_combined_minimum_size().x <= 720, "narrow settings")
	if btn:
		btn.pressed.emit()
		_press(panel, "cert.confirm")
		check(model.state.gold == 2000 and model.state.five_class.gold_order.slot == "armor", "confirm order")
		_press(panel, "cert.order_cancel")
		_press(panel, "cert.confirm")
		check(model.state.gold == 20000, "cancel order")
	panel.free()


func _run() -> void:
	await _order_panel()
	_trial_commands()
	var model := Model.new()
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	provider._settle({"result": "victory", "elapsed": 90.0})
	check(provider._last_snap.settlement.certification.enabled, "first victory starts idle")
	var early := preload("res://scripts/views/residence/certificate_panel.gd").new()
	root.add_child(early)
	early.setup(model, 0, model.execute)
	check(not early.manage and not early.settings, "early management hides advanced controls")
	_press(early, "cert.stop")
	_press(early, "cert.confirm")
	check(model.idle_status(0).number == 0, "early management can stop")
	_press(early, "cert.start")
	_press(early, "cert.confirm")
	check(model.idle_status(0).number == 1, "early management can resume")
	early.queue_free()
	var stopped: Dictionary = model.state.five_class.duplicate(true)
	Cert.stop(stopped, 0)
	Cert.record(stopped, 0, Cert.active(model.state.five_class, 0), 80)
	check(Cert.active(stopped, 0).is_empty(), "personal best respects manual stop")
	provider.abort_run()
	for stage in range(2, 5): model.five_victory(0, stage, 0, false)
	model.state.camp_hub.guide_tasks.done.append("equip")
	model.state.camp_hub.guide_tasks.learning = "scroll"
	var f: Dictionary = model.state.five_class
	var alternative := provider._saved_placements_for_stage()
	const Expedition = preload("res://scripts/models/expedition/expedition.gd")
	var uid: String = alternative.keys()[0]
	for cell: Vector2i in Expedition.deployable_cells(Expedition.map_of(0)).all:
		if cell in alternative.values():
			continue
		alternative[uid] = cell
		if provider._formation_gate(alternative).ok:
			break
	var result := Cert.record(f, 0, Cert.freeze(f, 0, alternative), 110)
	check(result.ok and not result.get("pending", false) and Cert.active(f, 0).seconds == 90,
		"slower alternative leaves the best certificate active")
	check(Cert.active(f, 0).cells != Cert.cells_of(alternative), "slower formation does not replace recorded cells")
	var page := Page.instantiate()
	page.theme = load("res://assets/ui/game_theme.tres")
	page.size = Vector2(1120, 700)
	root.add_child(page)
	var status := Status.instantiate()
	root.add_child(status)
	var controller := Controller.new(page, status)
	controller.bind_provider(provider)
	await process_frame
	await process_frame
	var entry: Button = page.preparation_row.get_node("CertificateEntry")
	check(entry.is_visible_in_tree() and entry.size.x > 0, "map entry visible")
	entry.pressed.emit()
	await process_frame
	var overlay: Control = page.arena_host.get_node("CertificateOverlay")
	check(overlay.is_visible_in_tree() and overlay.size.x >= 650, "certificate scroll viewport")
	check(overlay.find_child("StageList", true, false) != null and overlay.find_child("Formation", true, false) != null,
		"record picker and formation shown together")
	check(overlay.find_child("DropClock", true, false) != null, "live drop clock on the active team")
	var watch: Button = overlay.find_child("WatchCertificates", true, false)
	check(not watch.disabled, "certified team may display")
	check(page.idle_entries[0].number == 1, "active stage mirrored to camp")
	check(f.idle_scrolls == 3, "stage four awards three scrolls")
	for caption: String in [GameText.battle_ui("idle.use") % 1, GameText.battle_ui("idle.confirm")]:
		for button: Button in overlay.find_children("*", "Button", true, false):
			if button.text == caption:
				button.pressed.emit()
				break
	check(f.idle_scrolls == 2 and "scroll" in model.state.camp_hub.guide_tasks.done, "confirm through the panel completes the scroll lesson")
	_press(overlay, "cert.settings")
	check(overlay.find_child("GoldSources", true, false) != null, "gold breakdown for active stage")
	var filters := overlay.find_children("*", "OptionButton", true, false)
	check(filters.size() == 5, "idle management shares five salvage filters")
	if filters.size() == 5:
		filters[2].item_selected.emit(2)
		_press(overlay, "cert.confirm")
		f = model.state.five_class
		check(str(f.progression.warehouse.auto[2]) == "below_max", "apply blue salvage filter from idle")
	_press(overlay, "cert.back")
	_press(overlay, "cert.stop")
	check(Cert.active(f, 0).seconds == 90, "stop waits for confirmation")
	check(page.handle_back() and overlay.is_inside_tree() and not Cert.active(f, 0).is_empty(),
		"back cancels stop without closing the list or ending idle income")
	_press(overlay, "cert.stop")
	_press(overlay, "cert.confirm")
	check(watch.disabled and Cert.active(f, 0).is_empty(), "stop updates watch button")
	check(page.idle_entries[0].number == 0, "stopped stage clears camp")
	_press(overlay, "cert.start")
	_press(overlay, "cert.confirm")
	check(not watch.disabled and Cert.active(f, 0).get("seconds") == 90, "reactivate best time via UI")
	for i in 15:
		provider.tick(0.05)
		await process_frame
	var hidden := provider._idle_run
	check(hidden != null and hidden.active() and not provider.run.active() and provider.checkpoint().is_empty(), "idle playback is independent of manual state")
	watch.pressed.emit()
	await process_frame
	await process_frame
	check(provider.run == hidden, "watch attaches without rebuilding")
	provider.set_playback_speed(2.0)
	check(provider.playback_speed == 1.0 and not page.battle_layer.speed_button.visible, "watch hides speed and stays at 1x")
	check(provider.run.active() and page.viewing_team == 0, "display starts")
	check(page.battle_layer.speed_button.disabled, "display locked to 1x")
	page.battle_pause_toggled.emit()
	check(provider.paused and not Cert.active(model.state.five_class, 0).is_empty(), "visual pause only")
	page.battle_pause_toggled.emit()
	check(not provider.paused, "visual resume")
	var battle_entry: Button = page.battle_layer.corner_left_row.get_node("CertificateEntry")
	check(battle_entry.is_visible_in_tree(), "battle entry visible")
	battle_entry.pressed.emit()
	await process_frame
	overlay = page.arena_host.get_node("CertificateOverlay")
	watch = overlay.find_child("WatchCertificates", true, false)
	watch.pressed.emit()
	await process_frame
	check(not provider.run.active() and page.viewing_team == -1, "display returns to map")
	check(provider._idle_run == hidden and hidden.active(), "leaving keeps simulation running")
	check(not Cert.active(model.state.five_class, 0).is_empty(), "certificate remains active")
	provider.request_stage(Expedition.stage_id_at(0))
	await process_frame
	var quick: Button = page.preparation_row.get_node("IdleStage")
	check(quick.visible and quick.text == GameText.five_class("cert.here_active"), "map selected active stage shortcut")
	quick.pressed.emit()
	await process_frame
	check(page.arena_host.has_node("CertificateOverlay") and page.handle_back(), "stage management closes with back")
	await process_frame
	provider.request_start()
	provider.run.close() # The synthetic terminal frame must also end the active simulation.
	provider._settle({"result":"victory", "elapsed":85.0})
	check(Cert.active(model.state.five_class, 0).get("seconds") == 85, "faster victory updates the active record")
	page.focus_team(0)
	await process_frame
	var shortcut: Button = page.battle_layer.find_child("SettleIdle", true, false)
	check(shortcut.visible and page.viewing_team == 0, "winning report shows idle shortcut")
	check(shortcut.disabled and shortcut.text == "挂机中 ✓", "active report action disabled")
	provider.settle_map()
	provider.request_stage(Expedition.stage_id_at(1))
	provider.request_start()
	provider.run.close()
	provider._settle({"result":"victory", "elapsed":90.0})
	page.focus_team(0)
	await process_frame
	check(not shortcut.disabled and Cert.active(f, 0).index == 0, "later victory preserves idle")
	shortcut.pressed.emit()
	await process_frame
	check(not page.arena_host.has_node("CertificateOverlay") and page.viewing_team == 0
		and provider._repeat_clock <= 0.0, "switch stays on report without repeating")
	check(shortcut.disabled and shortcut.text == "挂机中 ✓" and Cert.active(f, 0).index == 1
		and page.idle_entries[0].number == 2, "switch refreshes report and camp")
	controller.unbind_provider()
	provider.reset_session()
	check(provider._idle_run == null, "session reset releases detached simulation")
	page.queue_free()
	status.queue_free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
