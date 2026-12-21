extends SceneTree
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const Provider=preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller=preload("res://scripts/controllers/expedition_controller.gd")
const Expedition=preload("res://scripts/models/expedition/expedition.gd")
var checks:=0
var failures:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if value:print("PASS: "+message)
	else:failures+=1;push_error("FAIL: "+message)
func _initialize() -> void:run.call_deferred()
func frame(n: int=3) -> void:
	for i in n:await process_frame
func click(window: Window,control: Control) -> void:
	if control is BaseButton and control.disabled:return
	if DisplayServer.get_name()=="headless":
		control.grab_focus()
		for down in [true,false]:
			var key:=InputEventKey.new();key.window_id=window.get_window_id();key.keycode=KEY_SPACE;key.pressed=down
			window.push_input(key)
	else:
		window.grab_focus();await create_timer(.08).timeout
		var at:=control.get_global_rect().get_center()
		window.warp_mouse(at);await create_timer(.08).timeout
		var motion:=InputEventMouseMotion.new();motion.position=at;motion.window_id=window.get_window_id();window.push_input(motion,true)
		for down in [true,false]:
			var button:=InputEventMouseButton.new();button.position=at;button.window_id=window.get_window_id();button.button_index=MOUSE_BUTTON_LEFT;button.pressed=down
			window.push_input(button,true)
	await frame()
func place_member(window: Window, source: Control, target: Control) -> void:
	if DisplayServer.get_name() == "headless":
		# Without a native mouse, exercise the keyboard path to the same slot.
		await click(window, source)
		await click(window, target)
		return
	var start := source.get_global_rect().get_center()
	var end := target.get_global_rect().get_center()
	window.grab_focus()
	window.warp_mouse(start)
	await create_timer(.1).timeout
	var event := InputEventMouseButton.new()
	event.window_id = window.get_window_id()
	event.position = start
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	window.push_input(event, true)
	var previous := start
	for at in [start + Vector2(13, 0), end, end + Vector2.ONE]:
		window.warp_mouse(at)
		await create_timer(.06).timeout
		var move := InputEventMouseMotion.new()
		move.window_id = window.get_window_id()
		move.position = at
		move.relative = at - previous
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		window.push_input(move, true)
		previous = at
		await frame(1)
	event = event.duplicate()
	event.position = previous
	event.pressed = false
	window.push_input(event, true)
	await frame()

func run() -> void:
	var previous_mouse:=DisplayServer.mouse_get_position() if DisplayServer.get_name()!="headless" else Vector2i.ZERO
	var game:=Game.instantiate();root.add_child(game)
	var model:=Model.new();model.state.camp=12;model.state.party=["knight","ranger","cleric"]
	for member in model.state.roster:member.level=10
	game.render(model.snapshot())
	var provider:=Provider.new(model);var controller:=Controller.new(game.expedition,game.floating_status)
	controller.bind_provider(provider);game._navigate("expedition")
	var page=game.expedition;var window: Window=game.management_window
	window.size=Vector2i(1600,1000);await frame(6)
	var before:=model.export_state()
	check(page.party_cards.size()==model.party_cap(),"preparation shows every available deployment slot")
	var identities:=true
	for i in page.party_entries.size():
		var entry: Dictionary=page.party_entries[i];var card=page.party_cards[i]
		identities=identities and card.member_id==model.state.party[i] and card.preview.actor.sprite_frames!=null and card.preview.visible and card.caption.text==entry.name and card.status.text=="Lv 10"
	check(identities,"cards use the actual member identities, portrait art and levels")
	check(page.map_view.locations.size()==Expedition.total_stages() and page.map_view.scrolling_route and page.map_view.global_position == page.dashboard.global_position,"route presents the complete catalogue as a pannable scroll")
	var selected: Array=[];page.stage_location_requested.connect(func(id):selected.append(id))
	await click(window,page.map_view.markers[1])
	check(selected.is_empty() and provider.stage_index<0,"locked destinations cannot emit a selection or start combat")
	await click(window,page.map_view.markers[0])
	check(provider.stage_index==0 and not provider.run.active() and not page.start_button.disabled,"selecting an open route only prepares the destination")
	check(page.stage_name.text==Expedition.stage_name_at(0) and page.stage_seal.is_visible_in_tree() and page.stage_seal.text.contains(str(Expedition.map_of(0).name)),"destination details show the actual stage and battlefield")
	check(page.stage_tactic.is_visible_in_tree() and page.stage_tactic.text == Expedition.template_of(0).desc, "the selected route shows its deployment advice below the enemies")
	var reward_host: Node = page.reward_label.get_parent()
	var reward: Dictionary = provider._payout(true)
	check(page.reward_label.source_text.contains(str(int(reward.gold))) and page.reward_label.source_text.contains(str(int(reward.wood))),"displayed first-clear rewards use the existing reward table")
	window.size = Vector2i(1920, 1080)
	await frame(6)
	check(page.preparation_row.visible and page.map_view.size.x >= page.dashboard.size.x - 4, "wide preparation gives the map the full content width above the existing party controls")
	window.size = Vector2i(1120, 700)
	await frame(6)
	check(page.stage_tactic.get_line_count() <= 2 and page.war_letter.get_global_rect().encloses(page.stage_tactic.get_global_rect()), "deployment advice fits the compact scroll")
	check(page.reward_label.is_visible_in_tree() and window.get_visible_rect().encloses(page.reward_label.get_global_rect()), "compact preparation keeps actual rewards beside the reachable departure action")
	window.size = Vector2i(1920, 1080)
	await frame(6)
	check(page.reward_label.get_parent() == reward_host and page.reward_label.source_text.contains(str(int(reward.gold))), "resizing keeps the live reward in the same stage details")
	page.set_motion_enabled(false)
	var clock: float=page.map_view._clock;page.map_view._process(.3)
	check(page.map_view._clock==clock and preload("res://scripts/views/shared/rendering/ui_motion.gd").global_motion_enabled()==0.0,"reduced motion freezes map mist and card motion together")
	page.set_motion_enabled(true)
	var starts: Array=[];page.start_requested.connect(func():starts.append(true))
	page.start_button.pressed.emit();page.start_button.pressed.emit()
	check((page._departing or provider._deploying) and not provider.run.active()
		and starts.size() <= 1, "departure prepares the selected stage at most once and waits for explicit battle confirmation")
	check(page.handle_back(), "Escape cancels either pending preparation or the deployment it opened")
	var starts_after_cancel := starts.size()
	await create_timer(.25).timeout
	check(starts.size() == starts_after_cancel and not page._departing and not page.battle_running
		and not page.start_button.disabled, "cancelling restores preparation without a late departure signal")
	Provider.Supplies.bind_stage(before, provider.team, Expedition.stage_id_at(0))
	check(model.export_state() == before, "selection binds supplies to the route without consuming them or changing other progress")
	starts.clear()
	page.start_button.pressed.emit()
	var starts_before_leave := starts.size()
	game._navigate("roster");await create_timer(.25).timeout
	check(starts.size() == starts_before_leave and not page._departing, "leaving preparation cancels any pending departure")
	provider.cancel_deployment()
	starts.clear()
	game._navigate("expedition");provider.request_stage(Expedition.stage_id_at(0));await frame()
	var loader := preload("res://scripts/views/expedition/formation/expedition_departure_loader.gd")
	var paths := loader.paths_for(page.battle_layer.battle_view._art._assets, page._library.entries,
		page.party_entries, page._selected_details.get("enemy_visuals", []))
	var cached: Array[Resource] = []
	for path in paths:
		cached.append(ResourceLoader.load(path))
	page.start_button.pressed.emit();page.start_button.pressed.emit()
	check(provider._deploying and starts.size() == 1 and not provider.run.active(),
		"fully cached departure enters deployment in the same frame and ignores the duplicate press")
	if provider._deploying:
		page.battle_layer.abort_button.pressed.emit()
		await frame()
	check(starts.size()==1 and provider.run.active() and page.battle_running,"restarting after cancellation loads resources and dispatches exactly one real battle")
	var rendered: Array=provider.run.snapshot().units.filter(func(unit):return str(unit.team)=="red")
	var matching: bool=rendered.size()==page.party_entries.size()
	for i in rendered.size():matching=matching and str(rendered[i].visual)==str(page.party_entries[i].visual)
	check(matching,"loaded actors keep the exact identities shown on the departure cards")
	check(not page.dashboard.visible and page.battle_layer.size.y>=page.arena_host.size.y-1,"combat replaces the entire dashboard, not just the map column")
	provider.abort_run();await frame()
	check(page.dashboard.visible and not page.battle_layer.visible and page.party_cards.size()==model.party_cap(),"returning from combat restores the selected route and party cards")
	var card_id: String=page.party_cards[0].member_id
	page.party_cards[0].pressed.emit()
	check(game.active_page=="roster" and game.selected_hero==card_id,"clicking a party card opens that member's existing roster details")
	game._navigate("expedition");window.size=Vector2i(1120,700);await frame(6)
	var start_rect: Rect2=page.start_button.get_global_rect()
	check(window.get_visible_rect().encloses(start_rect),"minimum-size preparation keeps the departure action in reach")
	check(window.get_visible_rect().encloses(page.preparation_row.get_global_rect()),"compact preparation avoids horizontal scrolling")
	var remapped:=Model.new()
	remapped.state.slots.knight={"archetype":"mage","name":"同行法师"}
	for member in remapped.state.roster:
		if member.id=="knight":member.archetype="mage"
	var probe:=Expedition.new();probe.begin(0,["knight","ranger","cleric"],remapped.state.roster,7)
	var actor: Dictionary=probe.snapshot().units.filter(func(unit):return str(unit.id)=="p0")[0]
	check(str(actor.visual)==str(remapped.hero_of("knight").visual_id),"randomized slot roles preserve the same portrait identity upon departure")
	# Map screen stays uncluttered: squad editing now lives inside the stage deployment bench.
	check(not page.party_panel.is_visible_in_tree() and page.team_picker.is_visible_in_tree(), "map preparation hides the legacy party tray and keeps compact team switching")
	var starter := Model.new()
	var deploy_prov := Provider.new(starter, 0)
	controller.bind_provider(deploy_prov)
	game.render(starter.snapshot())
	window.size = Vector2i(1120, 700)
	await frame(5)
	deploy_prov.request_stage(Expedition.stage_id_at(0))
	deploy_prov.request_deploy()
	page.focus_team(0)
	await frame(5)
	var bench_row: HBoxContainer = page.battle_layer.deploy_bench_row
	var bench_ids: Array[String] = []
	for c in bench_row.get_children():
		bench_ids.append(String(c.get("hero_id")))
	check(page.battle_layer.deploy_dock.visible and bench_ids == ["knight", "ranger"], "in-stage bench displays ONLY current-team members (no unassigned or other-team heroes)")
	var rec_res := deploy_prov.recall_deployed_hero("knight")
	await frame(3)
	check(bool(rec_res.ok) and starter.state.party == ["knight", "ranger"] and not deploy_prov._deploy_cells.has("knight"), "recalling a deployed hero stages them on the bench while preserving team membership")
	var empty_cell := Vector2i(0, 0)
	for candidate in Expedition.deployable_cells(Expedition.map_of(0)).all:
		if not deploy_prov._deploy_cells.values().has(candidate):
			empty_cell = candidate
			break
	var add_res := deploy_prov.deploy_bench_hero("knight", empty_cell)
	await frame(3)
	check(bool(add_res.ok) and deploy_prov._deploy_cells.get("knight") == empty_cell and not deploy_prov.run.active(), "dropping a staged current-team hero onto an empty red cell redeploys them without starting combat")
	check(not deploy_prov.deploy_bench_hero("cleric", empty_cell).ok, "non-team heroes are rejected by the current-team deployment bench")
	deploy_prov.cancel_deployment()
	await frame(3)
	check(page.chapter_bar.visible and not page.chapter_label.text.is_empty(), "chapter plaque displays live region name and clear progress")
	check(page.chapter_button.get_tooltip(Vector2.ZERO).is_empty(), "chapter plaque stays silent on hover after route refresh")
	await click(window, page.chapter_button)
	await frame(2)
	check(page.chapter_popup.visible and page.chapter_list.get_child_count() == 20, "all twenty chapters are selectable in the atlas")
	check(page.map_view.get_global_rect().encloses(page.chapter_popup.get_global_rect()), "chapter grid fits the route viewport")
	await click(window, page.frontier_button)
	check(not page.map_view.frontier_id().is_empty(), "frontier jump button inside atlas popup centers the active frontier destination")
	var locked_entry: Dictionary = page.map_view.locations[2]
	page.map_view.locked_preview_requested.emit(locked_entry)
	await frame(2)
	check(page.stage_name.text == str(locked_entry.label) and not page.status.visible and page.enemy_strip.visible
		and page.reward_label.visible and page.start_button.disabled and page.start_button.text == "未解锁",
		"locked preview shows the unadorned stage name, enemies and rewards while keeping departure disabled")
	var locked_button: Rect2 = page.start_button.get_global_rect()
	var team_pill: Rect2 = page.team_picker_pill.get_global_rect()
	check(is_equal_approx(locked_button.position.y, team_pill.position.y) and is_equal_approx(locked_button.end.y, team_pill.end.y),
		"locked departure button aligns with both edges of the team picker")
	var escape := InputEventKey.new()
	escape.window_id = window.get_window_id()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	window.push_input(escape)
	await frame(2)
	check(page._locked_preview.is_empty(), "Escape closes the locked preview without a return button")
	controller.unbind_provider();game.free();await process_frame
	if DisplayServer.get_name()!="headless":DisplayServer.warp_mouse(previous_mouse)
	print("RESULT: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
