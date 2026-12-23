extends RefCounted

const Game = preload("res://scenes/ui/game_view.tscn")
const Model = preload("res://scripts/models/game_model.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

func run(tree: SceneTree, check: Callable) -> void:
	var game := Game.instantiate()
	tree.root.add_child(game)
	var model := Model.new()
	model.state.party = ["knight", "ranger"]
	var a := Provider.new(model, 0)
	var page = game.expedition
	var controller := Controller.new(page, game.floating_status)
	controller.bind_providers([a])
	var requests: Array = []
	game.action_requested.connect(func(action, id):
		requests.append([action, id])
		model.execute(action, id)
		game.render(model.snapshot()))
	var refresh := func(): game.render(model.snapshot())
	model.changed.connect(refresh)
	game.render(model.snapshot())
	await tree.process_frame
	game.nav.expedition.pressed.emit()
	page.open_dual_roster()
	var roster = page.dual_roster
	check.call(roster.visible and roster.camp_panels.size() == 1 and roster.preset_buttons.size() == 3, "single squad with three presets")
	check.call(roster.camp_slots_rows[0].get_child_count() == 6, "six available or locked seats")
	model.state.formations = {"map": {"knight": [1, 2]}}
	roster.preset_buttons[1].pressed.emit()
	check.call(model.state.squad_index == 1 and roster.preset_buttons[1].button_pressed, "UI selects a new preset")
	model.state.formations.map.knight[0] = 3
	roster.assign_requested.emit("ranger", 0, 0)
	check.call(model.state.party == ["ranger", "knight"], "drag reorders without duplicates")
	check.call(not model.execute("party", "cleric").ok, "click cannot exceed cap")
	check.call(model.execute("squad_switch", "2").ok and model.execute("party_slot", "cleric@1@0").ok, "third preset accepts replacement")
	check.call(model.execute("squad_switch", "0").ok and model.state.party == ["knight", "ranger"] and model.state.formations.map.knight == [1, 2], "original formation restored without aliasing")
	check.call(model.execute("squad_switch", "1").ok and model.state.formations.map.knight == [3, 2], "independent shared hero cells")
	var saved := SaveStore.validate(model.export_state())
	check.call(saved.get("squad_index") == 1 and saved.get("squad_presets") == model.state.squad_presets, "presets survive save validation")
	model.set_expedition_party_locked(0, true)
	var before: Dictionary = model.state.duplicate(true)
	check.call(not model.execute("squad_switch", "0").ok and before == model.state, "locked squad is unchanged")
	model.set_expedition_party_locked(0, false)
	for invalid in [{"party": ["missing"], "formations": {}}, {"party": ["knight"], "formations": {"map": {"knight": [-1, 3]}}}]:
		model.state.squad_presets[0] = invalid
		before = model.state.duplicate(true)
		check.call(not model.execute("squad_switch", "0").ok and before == model.state, "invalid preset is atomic")
	controller.unbind_provider()
	a.reset_session()
	model.changed.disconnect(refresh)
	game.queue_free()
	await tree.process_frame
