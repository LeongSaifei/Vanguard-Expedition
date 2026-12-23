extends SceneTree

const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")

const Layer = preload("res://scripts/views/expedition/battle/expedition_battle_layer.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
	await process_frame
	var layer := Layer.new()
	root.add_child(layer)
	layer.set_motion_enabled(false)
	for speed in [1, 2, 1]:
		Layer.Hud._sync_playback_speed(layer, {"playback_speed": speed})
		var badge: Label = layer.speed_button.get_node("SpeedBadge")
		check(badge.text == str(speed) + "×", "speed remains visible")
	layer._show_settlement({"won": true, "first_clear": true, "has_next": true})
	check(not layer.settle_actions.has_node("DirectNext") and layer.settle_next_button.visible, "only deployment")
	var boss := {"wave":1, "units":[{"team":"blue", "boss":true, "hp":25, "max_hp":100}]}
	var end := {"wave":1, "units":[{"team":"red", "hp":100}]}
	Layer.Hud._sync_team_health(layer, boss)
	check(layer.tug_of_war_bar.boss_ratio == 0.25, "boss alive")
	Layer.Hud._sync_team_health(layer, end, boss)
	check(layer.tug_of_war_bar.boss_mode and layer.tug_of_war_bar.boss_ratio == 0, "boss removed")
	Layer.Hud._sync_team_health(layer, {"wave":2, "units":[]}, end)
	check(not layer.tug_of_war_bar.boss_mode, "normal wave resets")
	layer.queue_free()
	for mode in ["manual", "missing", "overlap", "outside"]:
		var model := Model.new()
		model.state = Setup.Five.fresh()
		var provider := Provider.new(model)
		provider.stage_index = 0
		model.state.cleared.append(Expedition.stage_id_at(0))
		var party := provider._party_ids()
		var cells := Expedition.smart_default_placements(Expedition.map_of(1), party, model.state.roster, model.state.slots)
		var first: Vector2i = cells[party[0]]
		cells[party[0]] = cells[party[1]]
		cells[party[1]] = first
		match mode:
			"missing": cells.erase(party[0])
			"overlap": cells[party[0]] = cells[party[1]]
			"outside": cells[party[0]] = Vector2i(-1, -1)
		provider._opening = Provider.Certificates.freeze(model.state.five_class, 0, cells)
		provider.settle_next()
		check(provider.stage_index == 1 and provider._deploying and not provider.run.active(), mode)
		check(provider._formation_gate(provider._deploy_cells).ok, "repaired " + mode)
		check(provider._deploy_cells[party[1]] == cells[party[1]] or mode == "overlap", "preserve valid cell")
		if mode == "manual": check(provider._deploy_cells == cells, mode)
		provider.return_to_map()
	var fresh := Model.new()
	var advance := Provider.new(fresh)
	for n in [1, 2]: fresh.five_victory(0, n, 0, false)
	advance.stage_index = 2
	var custom := {"rogue":Vector2i(2, 1), "ranger":Vector2i(0, 5)}
	advance._opening = Provider.Certificates.freeze(fresh.state.five_class, 2, custom)
	advance._settle({"result":"victory", "elapsed":42.0})
	var stored := PartyRosterRules.formation_for_map(fresh.state, advance._current_map_id(3))
	check(Expedition.resolve_placements(Expedition.map_of(3), fresh.state.party, fresh.state.roster, fresh.state.slots, stored) == custom, "map route remembers clear")
	advance.settle_join()
	check(advance._deploying and advance._deploy_cells.size() == 3, "join fills vacancy")
	for uid: String in custom:
		check(advance._deploy_cells.get(uid) == custom[uid], "preserve " + uid)
	advance.reset_session()
	print("Next stage ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
