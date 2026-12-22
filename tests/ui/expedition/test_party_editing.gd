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
	model.state.camp = 12
	model.state.party = ["knight", "ranger"]
	model.state.party_b = []
	model.state.cleared = [Expedition.stage_id_at(0)]
	var a := Provider.new(model, 0)
	var b := Provider.new(model, 1)
	a.peers = [a, b]
	b.peers = [a, b]
	var page = game.expedition
	var controller := Controller.new(page, game.floating_status)
	controller.bind_providers([a, b])
	var requests: Array = []
	game.action_requested.connect(func(action, id):
		requests.append([action, id])
		model.execute(action, id)
		game.render(model.snapshot()))
	var refresh := func(): game.render(model.snapshot())
	model.changed.connect(refresh)
	game.render(model.snapshot())
	await tree.process_frame

	var map_caption: String = game.nav.expedition.text
	game.refs.camp_shortcut.pressed.emit()
	check.call(game.active_page == "camp" and game.management_window.visible and game.camp_dock.get_node("CampBadge").visible
		and game.refs.home.get_window() == game.management_window and game.refs.home.is_visible_in_tree(),
		"navigation: the level plaque stays in camp and return lives on the management window")
	var surface: Rect2 = game.refs.management_surface.get_global_rect()
	var tab: Rect2 = game.refs.home.get_global_rect()
	var polygon := GameWindowShell.management_polygon(game.management_window, surface, tab)
	var button_bounds := GameWindowShell.rect_window_polygon(game.management_window, tab)
	var center := (button_bounds[0] + button_bounds[2]) * 0.5
	check.call(surface.size == Vector2(1120, 700) and is_equal_approx(tab.end.y, surface.position.y)
		and tab.position.y >= 0 and tab.position.x < surface.position.x + 32
		and Geometry2D.is_point_in_polygon(center, polygon)
		and not Geometry2D.is_point_in_polygon(Vector2(polygon[4].x + 16, center.y), polygon),
		"navigation: tab sits above the content, accepts mouse hits and leaves the rest of the gutter transparent")
	game.refs.home.pressed.emit()
	check.call(not game.management_window.visible and game.camp_dock.get_node("CampBadge").visible,
		"navigation: returning from the root restores the camp level")
	game.nav.expedition.pressed.emit()
	page.team_cards[1].pressed.emit()
	b.request_stage(Expedition.stage_id_at(1))
	page.start_requested.emit()
	await tree.process_frame
	check.call(game.active_page == "expedition" and page.viewing_team == 1 and b._deploying and model.party_of(1).is_empty(),
		"party: empty second team enters in-stage deployment directly without map formation drawer")
	game.management_window.close_requested.emit()
	game.nav.expedition.pressed.emit()
	check.call(game.management_window.visible and page.map_view.visible and page.viewing_team == -1 and b._deploying,
		"navigation: map entry does not discard the deployment")
	game.camp_dock.expedition_team_requested.emit(1)
	check.call(game.management_window.visible and page.viewing_team == 1 and page.battle_layer.is_deploying() and b._deploying
		and game.nav.expedition.text == map_caption and game.floating_status.team_b_caption.get_parent().visible,
		"navigation: a closed deployment opens on the same team and appears on both docks")
	game.refs.home.pressed.emit()
	check.call(page.viewing_team == -1 and page.map_view.visible and b._deploying and game.nav.expedition.text == map_caption,
		"navigation: mouse back browses the map without discarding deployment")
	game.camp_dock.expedition_team_requested.emit(1)
	check.call(page.viewing_team == 1 and b._deploying and page.battle_layer.is_deploying(),
		"navigation: team shortcut resumes the deployment even before combat")
	# New bench contract: in-stage bench strictly lists only current team's members (never Team 1 or unassigned heroes).
	var bench_row: HBoxContainer = page.battle_layer.deploy_bench_row
	var has_team1_member := false
	for card in bench_row.get_children():
		if card.get("hero_id") == "ranger":
			has_team1_member = true
			break
	check.call(not has_team1_member and bench_row.get_child_count() == 0,
		"party: empty second team in-stage bench excludes Team 1 and unassigned heroes")
	var cancel_caption: String = page.battle_layer.map_button.text
	page.battle_layer.map_button.pressed.emit()
	check.call(page.selected_team == 1 and b.stage_index == 1 and page.viewing_team == -1,
		"party: cancelling deployment keeps the same team and selected destination on the map")
	page.party_member_requested.emit("knight")
	check.call(game.active_page == "roster", "navigation: member details open the residence")
	if game.refs.roster_browser.is_drawer_open():
		game.refs.home.pressed.emit()
	game.refs.home.pressed.emit()
	check.call(game.management_window.visible and game.active_page == "expedition" and page.map_view.visible
		and page.selected_team == 1 and b.stage_index == 1, "navigation: leaving member details restores the same team and map")

	# Assign cleric to Team 2 via roster action, then verify in-stage bench lists cleric and allows recall/redeploy.
	check.call(model.execute("party_assign", "cleric@1@-1").ok and model.party_of(1) == ["cleric"] and model.party_of(0) == ["knight", "ranger"],
		"party: assigning cleric into team two keeps team one intact")
	page.team_cards[1].pressed.emit()
	page.start_requested.emit()
	await tree.process_frame
	var cleric_card: Button = null
	for card in page.battle_layer.deploy_bench_row.get_children():
		if card.get("hero_id") == "cleric":
			cleric_card = card
			break
	check.call(cleric_card != null and cleric_card._name_tag.text == model.hero_of("cleric").name,
		"party: assigned team two member appears on in-stage bench card with correct name")
	page.deployment_recall_requested.emit("cleric")
	check.call(not b._deploy_cells.has("cleric") and model.party_of(1) == ["cleric"],
		"party: recalling a member from the board keeps them on team two's in-stage bench")
	page.deployment_bench_quick_requested.emit("cleric")
	check.call(b._deploy_cells.has("cleric") and model.party_of(1) == ["cleric"],
		"party: quick bench deploy places team two's recalled member back onto the board")
	page.deployment_cancel_requested.emit()

	page.team_cards[0].pressed.emit()
	a.request_stage(Expedition.stage_id_at(0))
	page.start_requested.emit()
	check.call(page.viewing_team == 0 and a._deploying and not model.expedition_party_locked(0),
		"party: starting manually enters deployment editable before combat starts")
	page.deployment_confirm_requested.emit()
	check.call(a.run.active() and not a._deploying and model.expedition_party_locked(0),
		"party: confirming deployment locks and starts combat for the first team")
	page._on_tab_viewed(-1)
	a.request_stage(Expedition.stage_id_at(1))
	check.call(a.run.active() and a.stage_index == 0, "party: clicking another stage cannot restart a busy team")
	check.call(not model.execute("party", "ranger").ok and not model.toggle_party("ranger")
		and not model.execute("party_slot", "ranger@0").ok,
		"party: all model commands reject edits to a fighting team")
	check.call(not model.execute("party", "ranger@1").ok and not model.execute("party_slot", "ranger@0@1").ok,
		"party: both join paths reject a fighter already assigned to the other team")
	check.call(page.team_button.disabled and not page.formation.visible,
		"party: expedition formation drawer is locked while that team is fighting")
	page.team_cards[1].pressed.emit()
	page.start_requested.emit()
	page.deployment_confirm_requested.emit()
	check.call(a.run.active() and b.run.active() and page.viewing_team == 1
		and a.run._party == ["knight", "ranger"] and b.run._party == ["cleric"],
		"party: two distinct lineups fight concurrently")
	check.call(not page.team_cards[0].action_caption.is_empty() and not page.roster_pill_button.action_caption.is_empty()
		and not page.start_button.action_caption.is_empty(), "navigation: the map names its existing actions without hovering")
	var team_caption: String = game.nav.expedition.text
	game.refs.home.pressed.emit()
	check.call(not game.management_window.visible and a.run.active() and b.run.active(),
		"navigation: closing the management window leaves both battles running")
	game.nav.expedition.pressed.emit()
	check.call(page.map_view.visible and a.run.active() and b.run.active(), "map entry leaves both battles running")
	game.camp_dock.expedition_team_requested.emit(1)
	check.call(team_caption == map_caption and game.nav.expedition.text == team_caption and page.viewing_team == 1
		and game.management_window.visible and page.battle_layer.is_visible_in_tree() and b.run.active(),
		"navigation: team flag restores the selected battlefield with both teams running")
	game.nav.bag.pressed.emit()
	game.nav.settings.pressed.emit()
	game.refs.home.pressed.emit()
	check.call(game.active_page == "bag", "navigation: mouse back from settings restores the bag")
	game.refs.home.pressed.emit()
	check.call(game.active_page == "expedition" and page.viewing_team == 1 and page.battle_layer.is_visible_in_tree(),
		"navigation: the next mouse back restores the battlefield without opening the map")
	game.management_window.close_requested.emit()
	game.floating_status.expedition_requested.emit()
	check.call(game.management_window.visible and page.map_view.visible, "floating map opens map")
	game.floating_status.team_requested.emit(1)
	check.call(game.management_window.visible and page.battle_layer.is_visible_in_tree() and page.viewing_team == 1,
		"navigation: floating expedition shortcut restores the same battlefield")
	page.battle_layer.map_button.pressed.emit()
	check.call(page.map_view.visible and a.run.active() and b.run.active(), "navigation: battle map button keeps both battles")
	page.start_button.pressed.emit()
	check.call(page.viewing_team == 1 and b.run.active(), "navigation: map action returns to the selected running team")
	game.floating_status.team_requested.emit(1)
	check.call(page.viewing_team == 1 and game._handle_back_action(true, true) and page.map_view.visible
		and game.management_window.visible and a.run.active() and b.run.active(),
		"navigation: Escape from a battle returns to the map without stopping either team")
	page.team_cards[0].pressed.emit()
	check.call(not cancel_caption.is_empty() and page.battle_layer.map_button.text != cancel_caption,
		"navigation: cancel deployment and return to map are visibly distinct actions")
	page.battle_layer.map_button.pressed.emit()
	check.call(page.viewing_team == -1 and page.map_view.visible and a.run.active() and b.run.active(),
		"navigation: labelled battle map control returns to the same map")
	page._on_tab_viewed(0)
	page.abort_requested.emit()
	check.call(not a.run.active() and not model.expedition_party_locked(0)
		and b.run.active() and model.expedition_party_locked(1),
		"party: retreating on one tab releases only that team")
	check.call(model.execute("party", "ranger").ok and not model.execute("party", "ranger@1").ok,
		"party: an idle team can release a member but a fighting team cannot accept one")
	game._close_management()
	check.call(b.run.active() and model.expedition_party_locked(1) and not game.management_window.visible,
		"party: closing the map keeps the remaining team in combat")
	game._open_expedition_team_from_dock(1)
	page.abort_requested.emit()
	check.call(not b.run.active() and not model.expedition_party_locked(1),
		"party: explicit retreat releases the remaining team")
	check.call(model.execute("party", "ranger@1").ok, "party: after retreat the transfer can complete")
	check.call(not model.execute("party", "knight").ok, "party: team one keeps an eligible member")
	check.call(model.execute("party_slot", "ranger@0@1").ok and model.party_of(1) == ["ranger", "cleric"],
		"party: a same-team slot drop reorders members without duplicating them")
	a.request_start()
	var saved := SaveStore.validate(model.export_state())
	check.call(saved.get("party", []) == ["knight"] and saved.get("party_b", []) == ["ranger", "cleric"]
		and not saved.has("_expedition_party_locks"), "party: save keeps both teams without transient expedition locks")
	a.abort_run()
	a._settle({"result": "victory", "elapsed": 5.0, "wave": 2, "waves": 3})
	check.call(a._repeat_clock > 0.0 and model.expedition_party_locked(0)
		and not model.execute("party_slot", "ranger@0").ok,
		"party: automatic continuation reserves the team throughout settlement")
	a.settle_map()
	check.call(not model.expedition_party_locked(0) and a._repeat_clock == 0.0,
		"party: ending the countdown releases the saved lineup")
	controller.unbind_provider()
	a.reset_session()
	b.reset_session()
	a.peers.clear()
	b.peers.clear()
	model.changed.disconnect(refresh)
	game.queue_free()
	await tree.process_frame


func _drag(id: String, source: String) -> Dictionary:
	return {"kind": "roster_member", "id": id, "source": source}
