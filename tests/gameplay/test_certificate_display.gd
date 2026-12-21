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


func _run() -> void:
	var model := Model.new()
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	provider._settle({"result": "victory", "elapsed": 90.0})
	provider.abort_run()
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
	check(result.get("pending", false), "different slower formation offered")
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
	var watch: Button = overlay.find_child("WatchCertificates", true, false)
	check(not watch.disabled, "certified team may display")
	_press(overlay, "cert.replace")
	check(Cert.active(f, 0).seconds == 90, "replace waits for confirmation")
	_press(overlay, "cert.confirm")
	check(Cert.active(f, 0).seconds == 110, "confirm slower record")
	_press(overlay, "cert.stop")
	_press(overlay, "cert.confirm")
	check(watch.disabled and Cert.active(f, 0).is_empty(), "stop updates watch button")
	_press(overlay, "cert.start")
	_press(overlay, "cert.confirm")
	check(not watch.disabled and Cert.active(f, 0).get("seconds") == 110, "reactivate via UI")
	watch.pressed.emit()
	await process_frame
	await process_frame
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
	check(not Cert.active(model.state.five_class, 0).is_empty(), "certificate remains active")
	controller.unbind_provider()
	provider.reset_session()
	page.queue_free()
	status.queue_free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
