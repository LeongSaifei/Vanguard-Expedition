extends SceneTree

const Game = preload("res://scenes/ui/game_view.tscn")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	var model := Model.new()
	game.render(model.snapshot())
	var provider := Provider.new(model)
	var page: Control = game.expedition
	var controller := Controller.new(page, game.floating_status)
	controller.bind_provider(provider)
	game._navigate("expedition")
	for i in 8:
		await process_frame
	page.set_map(null, [], "", 1)
	page.set_battle({"active": true}, 1)
	page.view_team_from_camp(1)
	assert(page.selected_team == 0 and not page.team_snaps.has(1))
	assert(page.team_maps.keys() == [0] and page.idle_entries.size() == 1)
	assert(game.floating_status._team_captions.size() == 1)
	assert(game.camp_dock._topbar_ribbons._team_rows.size() == 1)
	var marker: Button = page.map_view.marker_for(Expedition.stage_id_at(0))
	marker.pressed.emit()
	await process_frame
	assert(provider.stage_index == 0 and not page._selected_details.is_empty())
	page.idle_requested.emit(0, "")
	await process_frame
	var panel: Control = page.arena_host.get_node("CertificateOverlay")
	assert(panel.visible)
	panel.find_child("CloseCertificates", true, false).pressed.emit()
	await process_frame
	assert(not page.arena_host.has_node("CertificateOverlay"))
	controller.unbind_provider()
	game.queue_free()
	await process_frame
	print("PASS single expedition map and idle panel")
	quit()
