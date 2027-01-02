extends SceneTree
## Headless unit tests for BeginnerGuide evaluation, veteran auto-hide, dismiss, reward claim, and save round-trip.

const BeginnerGuide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const GameModel = preload("res://scripts/models/game_model.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Preferences = preload("res://scripts/services/preferences_store.gd")
const Controller = preload("res://scripts/controllers/game_controller.gd")
const ExpeditionController = preload("res://scripts/controllers/expedition_controller.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
const GuideCard = preload("res://scripts/views/shared/shell/beginner_guide_card.gd")
const View = preload("res://scenes/ui/game_view.tscn")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + label)


func _immediate_join() -> void:
	var model := ClassModel.new()
	var provider := Provider.new(model)
	for number in range(1, 16):
		var payout := model.five_victory((number - 1) / 5, (number - 1) % 5 + 1, 0, false)
		if number not in [3, 8, 15]: continue
		var uid: String = payout.recruits[0]
		provider.stage_index = number - 1
		provider._last_snap = {"settlement":{"arrival_uid":uid}}
		_check(uid not in model.state.party and provider._team_text().contains(GameText.five_class("drop.vacancy") % 1), "reserve reminder")
		provider.settle_join()
		provider.settle_join()
		_check(model.state.party.count(uid) == 1 and provider.stage_index == number and provider._deploying, "join once before next deployment")
		provider.return_to_map()
	provider.run.close()


func _run() -> void:
	_immediate_join()
	_test_class_progression()
	_test_fresh_progression_and_reward()
	_test_veteran_auto_hide()
	_test_dismiss_and_save_roundtrip()
	await _test_first_login()
	print("BEGINNER_GUIDE_TEST_COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_target(guide: GuideCard, target: Control, label: String) -> void:
	var box := target.get_global_rect()
	var card := guide._card.get_global_rect()
	_check(guide.visible and guide._card.visible and guide._spot.encloses(box)
		and not card.intersects(box) and guide._host.refs.management_surface.get_global_rect().encloses(card)
		and guide._shade.mouse_filter == Control.MOUSE_FILTER_IGNORE, label)


func _test_first_login() -> void:
	var path := "user://guide-login-%d" % Time.get_ticks_usec()
	var view := View.instantiate()
	root.add_child(view)
	var model := ClassModel.new(view.services.actions)
	var game := Controller.new(model, SaveStore.new(path + ".json"), Preferences.new(path + ".cfg"), view.services)
	game.awaiting_account = true
	game.attach_view(view, false)
	var page: Control = view.expedition
	var provider := Provider.new(model, 0)
	var expedition := ExpeditionController.new(page, view.floating_status)
	expedition.bind_providers([provider])
	var growth := preload("res://scripts/views/residence/five_class_panel.gd").new()
	view.management_window.add_child(growth)
	growth.setup(game, view)
	var guide := GuideCard.new()
	view.management_window.add_child(guide)
	guide.setup(game, view, view.services, growth)
	game.beginner_guide_requested.connect(guide.open_after_login, CONNECT_DEFERRED)
	GameModalController.show_welcome(view)
	view.online_requested.emit("finish_welcome", {})
	await process_frame
	_check(not guide.visible and game.awaiting_account, "a form or an invalid login never opens the guide")
	# Supply a successful first login directly to the welcome form without using the network.
	game.online._local_only = false
	game.online._token = "test-only"
	game.online._username = "new-player"
	game.online._pending = "info"
	game.online._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"revision":0,"stamp":0}'.to_utf8_buffer())
	for i in 6: await process_frame
	if game.model.state.get("camp_hub", {}).has("guide_tasks"):
		_check(guide._welcome.visible and guide._tasks.visible, "new player sees map hint and tasks")
		_check(guide._tasks.icon != null and guide._welcome.icon != null, "camp tasks and journey hint have icons")
		_check(not guide._tasks.get_rect().intersects(view.nav.expedition.get_rect()), "tasks leave map clickable")
		guide._tasks.pressed.emit()
		for i in 3: await process_frame
		_check(guide._journal.visible and view.management_window.visible and view.active_page == "tasks" and not guide._summary.map_seen, "journal opens independently")
		_check(guide._task_progress() == [0, BeginnerGuide.LESSONS.size() + 1], "unseen map only adds to the staged total")
		guide._track("pause")
		_check(guide._summary.paused and BeginnerGuide.valid_tasks(model.export_state().camp_hub.guide_tasks), "pause persists")
		var reloaded := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
		_check(not reloaded.is_empty() and BeginnerGuide.evaluate_state(reloaded).paused, "paused after save roundtrip")
		guide._track("resume")
		view.nav.expedition.pressed.emit()
		for i in 6: await process_frame
	_check(not view.modal.visible and view.management_window.visible and view.active_page == "expedition"
		and not provider.run.active(), "welcome closes before the first map opens without starting combat")
	_check(guide._summary.map_seen and guide._summary.current_step.status == "learning", "map entry tracks expedition")
	_check(guide._task_progress() == [1, BeginnerGuide.LESSONS.size() + 1], "entering the map counts once")
	var first := str(page.map_view.locations[0].id)
	var marker: Button = page.map_view.marker_for(first)
	_check_target(guide, marker, "first tip points at the real first landmark")
	for key in ["roster", "camp", "achievements", "forge", "pvp"]:
		view.nav[key].pressed.emit()
		_check(view.active_page == "expedition", "locked dock keeps map visible: " + key)
	_check(not view.camp_dock.building_fx.facades_ready and not view.camp_dock.building_fx.teru_hit_rect.has_area(), "no floating festival decor or roof hit targets")
	_check(not view.nav.forge.visible and view.nav.forge.unlock_stage == 5 and view.nav.roster.unlock_stage == 1, "facility badges show unlock stages")
	_check(view.nav.forge.building_materials[0].get_shader_parameter("facility_locked") == true, "forge has grey locked highlight")
	_check(view.refs.toast.get_parent() is CanvasLayer and view.refs.toast.get_parent().layer > guide.layer, "notice above tutorial")
	view.camp_dock.expedition_team_requested.emit(1)
	_check(page.team_cards.size() == 1, "no secondary team entry")
	await _settle_ui()
	_check(page.selected_team == 0 and page.team_cards[0].button_pressed, "obsolete team request keeps first team selected")
	_check_target(guide, marker, "locked team entry keeps the first lesson actionable")
	var idle_row: Control = view.nav.expedition.get_parent().get_node("IdleTeams")
	page.certificates_requested.emit()
	_check(not idle_row.visible and not page.preparation_row.get_node("CertificateEntry").visible and not page.arena_host.has_node("CertificateOverlay"), "no idle overlay before first win")
	_check(BeginnerGuide.locked_until({}, "forge") == 0, "legacy facilities stay open")
	guide._set_collapsed(true)
	var legacy := GameModel.new()
	legacy.state.cleared.append("stage_001")
	guide._summary = BeginnerGuide.evaluate_state(legacy.state)
	guide._present()
	_check(guide._pill_btn.visible and guide._pill_btn.text.ends_with("1/5"), "collapsed five-step guide excludes map entry")
	guide._set_collapsed(false)
	guide._summary = BeginnerGuide.evaluate_state(legacy.state)
	guide._present()
	_check(guide._card.visible and guide._progress_lbl.text == "1/5", "expanded five-step guide shows the same progress")
	guide._set_collapsed(true)
	game._on_fresh_login(true)
	await process_frame
	_check(guide._board.visible and not guide._shade.visible, "a repeat local login respects collapse")
	guide._board.find_child("Start_expedition", true, false).pressed.emit()
	await _settle_ui()
	marker.pressed.emit()
	for i in 3: await process_frame
	_check_target(guide, page.start_button, "selecting a stage points at departure")
	page.start_requested.emit()
	for i in 5: await process_frame
	var layer_view: Control = page.battle_layer
	_check(layer_view.is_deploying() and not provider.run.active(), "deployment is editable before confirmation")
	var member: Button = layer_view.deploy_bench_row.get_child(0)
	_check_target(guide, member, "a deployed starter can be located from their portrait")
	member.locate_requested.emit(member.hero_id)
	for i in 4: await process_frame
	_check_target(guide, layer_view.deploy_action_button, "the tip follows the relocated fight button")
	_check(guide._deployment_zone().has_area() and not guide._deployment_zone().intersects(guide._spot), "deployment zone and fight button have independent highlights")
	layer_view.battle_view._dragging_unit_id = member.hero_id
	guide._process(0)
	_check(guide._shade.visible and guide._card.visible, "drag preserves spotlight and instructions")
	layer_view.battle_view._dragging_unit_id = ""
	guide._process(0)
	_check(guide._shade.visible and guide._card.visible, "drop restores tutorial")
	layer_view.deploy_action_button.pressed.emit()
	for i in 3: await process_frame
	_check(provider.run.active() and not guide.visible, "only the player's confirmation starts battle and clears the overlay")
	expedition.unbind_provider()
	provider.run.close()
	game.online.shutdown()
	await _test_management(guide, game, growth)
	game.dispose()
	view.queue_free()
	await process_frame
	for suffix in [".cfg", ".json", ".json.bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _settle_ui() -> void:
	for i in 4:
		await process_frame


func _follow(guide: GuideCard, button: Button) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		_check(false, "guide should lead to a usable button")
		return
	if button != guide._primary_btn:
		_check_target(guide, button, "the tip leaves %s clickable" % button.name)
	button.pressed.emit()
	await _settle_ui()


func _test_management(guide: GuideCard, game: Controller, growth: CanvasLayer) -> void:
	var view := game.view
	var model: ClassModel = game.model
	game._switch_session(model.initial_state(), "")
	model.five_victory(0, 1, 0, false)
	await _settle_ui()
	_check(guide._page.idle_available and view.nav.expedition.get_parent().get_node("IdleTeams").visible, "first clear shows idle management and dock status")
	_check(not BeginnerGuide.allowed(model.state, "scroll"), "first clear does not unlock advanced settings")
	view._navigate("expedition")
	guide._set_collapsed(false)
	await _settle_ui()
	guide._show_tasks()
	await _settle_ui()
	_check(guide._list.find_child("Claim_expedition", true, false) != null and guide._list.find_child("Task_equip", true, false) != null, "journal permits natural claim and next objective")
	var journal = guide._list
	var last: Dictionary = guide._summary.duplicate(true)
	last.completed = last.total - 1
	last.current_index = -1
	last.current_step = {}
	last.next_stage = 0
	last.ready.clear()
	for step: Dictionary in last.steps:
		step.done = step.id != "join_cleric"
		step.status = "claimed" if step.done else "locked"
	journal.reset_board()
	journal.present(last, Rect2())
	_check(journal.find_children("Task_*", "Button", true, false).size() == last.total + 1, "all counted tasks remain visible")
	var remaining: Button = journal.find_child("Task_join_cleric", true, false)
	var unlock_hint := GameText.interface("beginner_guide.board.lock") % 15
	var shows_unlock := false
	if remaining != null:
		for label: Label in remaining.find_children("*", "Label", true, false):
			if label.is_visible_in_tree() and label.text == unlock_hint:
				shows_unlock = true
				break
	_check(shows_unlock and journal._picked == "join_cleric", "last remaining task is selected and shows stage 15 on its card")
	_check(journal.find_child("Start_join_cleric", true, false) == null, "locked task cannot be started")
	guide._show_tasks()
	guide._list._pick("equip")
	_check(guide._list.find_child("Start_equip", true, false) != null, "detail contains action")
	view._navigate("expedition", "map")
	await _settle_ui()
	_check(guide._summary.completed == 1 and guide._board.visible and guide._summary.current_index == -1 and guide._board.find_child("Start_equip", true, false) == null, "first clear leaves manual equipment optional")
	guide._board.find_child("Expand", true, false).pressed.emit()
	await _settle_ui()
	guide._board.find_child("Claim_expedition", true, false).pressed.emit()
	await _settle_ui()
	_check("expedition" in model.state.camp_hub.guide_tasks.claimed and not model.execute("beginner_guide_claim", "expedition").ok, "manual claim through board only once")
	guide._board.find_child("ShowMore", true, false).pressed.emit()
	await _settle_ui()
	_check(guide._board.full and guide._board.find_child("Claim_expedition", true, false) == null, "paid rows offer no repeat action")
	guide._board.find_child("Start_equip", true, false).pressed.emit()
	for i in 24: await process_frame
	_check(growth.section == "gear" and growth.sheet.visible, "open character equipment without spending")
	_check(not guide._primary_btn.visible and guide._card.visible, "gear tutorial does not offer to reopen gear")
	_check(guide._card.get_global_rect().end.x <= guide._field("Section_level").get_global_rect().position.x, "gear tutorial clears equipment controls")
	var before := model.export_state().duplicate(true)
	guide._dismiss_btn.pressed.emit()
	await _settle_ui()
	_check(not guide._confirm.is_empty() and model.export_state().camp_hub.guide_tasks == before.camp_hub.guide_tasks, "skip waits for confirmation")
	guide._dismiss_btn.pressed.emit()
	await _settle_ui()
	_check(guide._confirm.is_empty(), "cancel skip")
	guide._dismiss_btn.pressed.emit()
	await _settle_ui()
	await _follow(guide, guide._primary_btn)
	_check(guide._done("equip") and model.state.gold == before.gold, "skip opens equipment without paying")
	_check(not BeginnerGuide.allowed(model.state, "enhance"), "skipping cannot open future content")
	var restored := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	_check(not restored.is_empty() and restored.camp_hub.get("guide_tasks", {}) == model.state.camp_hub.guide_tasks, "skipped lesson survives save validation")
	growth.close()
	_check(not view.facility_transition.locked(view, "roster") and view.facility_transition.locked(view, "camp"), "first win enables residence only")
	model.five_victory(0, 2, 0, false)
	_check(BeginnerGuide.evaluate_state(model.state).next_stage == 3 and view.nav.achievements.visible, "stage two previews expansion")
	_check(not BeginnerGuide.allowed(model.state, "formation"), "no third member before stage three")
	model.five_victory(0, 3, 0, false)
	var provider := Provider.new(model, 0)
	var expedition := ExpeditionController.new(guide._page, view.floating_status)
	expedition.bind_providers([provider])
	guide._focus_task("formation")
	await _settle_ui()
	await _follow(guide, guide._primary_btn)
	_check(view.active_page == "expedition" and not guide._page.battle_running, "formation route returns to map without starting")
	_check(guide._page.dual_roster.visible, "formation goes directly to roster")
	_check(guide._page.dual_roster.visible and not guide.visible, "roster remains unobstructed")
	guide._page.close_dual_roster()
	await _settle_ui()
	guide._set_collapsed(true)
	await _settle_ui()
	if not guide._board.expanded: guide._board.find_child("Expand", true, false).pressed.emit()
	guide._board.find_child("SkipAll", true, false).pressed.emit()
	await _settle_ui()
	_check(guide._confirm == "all" and not model.state.camp_hub.guide_tasks.skip_all, "global skip waits for confirmation")
	await _follow(guide, guide._primary_btn)
	_check(guide._board.visible and not guide._summary.all_done and not BeginnerGuide.allowed(model.state, "scroll"), "skipped lessons retain reward without opening future stages")
	_check(view.facility_transition.locked(view, "forge"), "skip does not unlock forge")
	guide._board.find_child("ClaimAll", true, false).pressed.emit()
	await _settle_ui()
	_check(guide._summary.ready.is_empty() and guide._summary.completed == 4, "batch does not change completed count")
	var resumed := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	_check(not resumed.is_empty() and BeginnerGuide.evaluate_state(resumed).ready.is_empty(), "paid list survives save")
	var legacy := model.export_state().duplicate(true)
	legacy.camp_hub.guide_tasks.erase("claimed")
	legacy.camp_hub.guide_reward_claimed = true
	var older := SaveStore.validate(JSON.parse_string(JSON.stringify(legacy)))
	_check(not older.is_empty() and BeginnerGuide.evaluate_state(older).ready.size() == 4 and BeginnerGuide.evaluate_state(older).reward_claimed, "old handout flag is independent of new awards")
	_check(not view.facility_transition.locked(view, "achievements") and guide._page.idle_available, "third win keeps idle available")
	model.five_victory(0, 4, 0, false)
	await _settle_ui()
	_check(view.nav.forge.visible and guide._page.idle_available and view.facility_transition.locked(view, "camp"), "fourth win keeps idle open")
	guide._page.certificates_requested.emit()
	await _settle_ui()
	var overlay: Control = guide._page.arena_host.get_node_or_null("CertificateOverlay")
	_check(overlay != null and not guide.visible, "idle management hides map spotlight")
	if overlay != null: overlay.queue_free()
	await _settle_ui()
	_check(guide.visible, "closing idle restores guide")
	expedition.unbind_provider()
	provider.run.close()
	game._switch_session(model.initial_state(), "")
	_check(not guide._page.idle_available, "a new session resets idle access")
	for number in range(1, 6): model.five_victory(0, number, 0, false)
	_check(not view.facility_transition.locked(view, "forge") and not view.facility_transition.locked(view, "pvp"), "fifth win opens remaining facilities")
	_check(view.camp_dock.building_fx.facades_ready, "restore building decor")
	_check(view.nav.forge.unlock_stage == 0 and view.nav.forge.building_materials[0].get_shader_parameter("facility_locked") == false, "fifth win clears badge and restores normal highlight")
	_check(model.execute("five_wear", "rogue@weapon@1").ok, "wear starter weapon for enhancement")
	guide._start_task("enhance")
	for i in 24: await process_frame
	var action := guide._field("GearAction_enhance")
	_check(action != null and guide._card.visible and not guide._primary_btn.visible, "enhancement has no repeated navigation")
	if action != null:
		_check(not guide._card.get_global_rect().intersects(action.get_global_rect()) and not guide._card.get_global_rect().intersects(guide._field("GearImprove").get_global_rect()), "enhancement leaves the forge controls clear")
		(action as Button).pressed.emit()
		await _settle_ui()
		_check(guide._field("GearConfirm") != null and not guide.visible, "confirmation is unobstructed")
	growth.close()
	view._navigate("camp")
	await _settle_ui()
	var camp: Control = view.pages.camp
	camp.open_drawer("expansion", true)
	await _settle_ui()
	camp.growth_build_button.pressed.emit()
	await _settle_ui()
	_check(guide._browse == 6 and guide._destination == "map" and not growth.sheet.visible, "locked building previews stage six")



func _test_fresh_progression_and_reward() -> void:
	var model := GameModel.new()
	var s0 := BeginnerGuide.evaluate_state(model.state)
	_check(bool(s0.visible) and int(s0.completed) == 0 and int(s0.total) == 5, "fresh save shows 0/5 beginner guide")
	_check(String(s0.current_step.id) == "expedition", "first step is expedition")

	# Premature claim rejected
	var early_claim: Dictionary = model.execute("beginner_guide_claim", "")
	_check(not bool(early_claim.get("ok", true)), "cannot claim starter gift before all 5 steps are done")

	# Step 1: clear stage 1
	model.state.cleared.append("stage_001")
	var s1 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s1.completed) == 1 and String(s1.current_step.id) == "roster", "clearing stage 1 advances to roster step")

	# Step 2: level up a hero
	model.state.roster[0].level = 2
	var s2 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s2.completed) == 2 and String(s2.current_step.id) == "camp", "leveling a hero advances to camp step")

	# Step 3: upgrade camp to Lv 2
	model.state.camp = 2
	var s3 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s3.completed) == 3 and String(s3.current_step.id) == "workshop", "camp Lv 2 advances to workshop step")

	# Step 4: workshop activity
	model.state.forge.stats.smelts = 1
	var s4 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s4.completed) == 4 and String(s4.current_step.id) == "social", "forge activity advances to social step")

	# Step 5: visit social/pvp
	var visit_res: Dictionary = model.execute("beginner_guide_visit", "")
	_check(bool(visit_res.get("ok", false)), "beginner_guide_visit action succeeds")
	var s5 := BeginnerGuide.evaluate_state(model.state)
	_check(bool(s5.all_done) and int(s5.completed) == 5 and bool(s5.visible), "all 5 steps done and reward ready to claim")

	# Claim reward once
	var gold_before := int(model.state.gold)
	var wood_before := int(model.state.wood)
	var claim_res: Dictionary = model.execute("beginner_guide_claim", "")
	_check(bool(claim_res.get("ok", false)), "claiming starter gift succeeds after all 5 steps")
	_check(int(model.state.gold) == gold_before + BeginnerGuide.REWARD_GOLD, "grants exact starter gold")
	_check(int(model.state.wood) == wood_before + BeginnerGuide.REWARD_WOOD, "grants exact starter wood")
	var after_claim := BeginnerGuide.evaluate_state(model.state)
	_check(bool(after_claim.reward_claimed) and not bool(after_claim.visible), "guide hides after claiming starter gift")

	# Double claim rejected
	var second_claim: Dictionary = model.execute("beginner_guide_claim", "")
	_check(not bool(second_claim.get("ok", true)), "cannot claim starter gift twice")


func _test_veteran_auto_hide() -> void:
	var model := GameModel.new()
	for i in range(1, 6):
		model.state.cleared.append("stage_%03d" % i)
	var summary := BeginnerGuide.evaluate_state(model.state)
	_check(not bool(summary.visible), "veteran saves with >= 5 cleared stages auto-hide beginner guide")


func _test_dismiss_and_save_roundtrip() -> void:
	var model := GameModel.new()
	var dismiss_res: Dictionary = model.execute("beginner_guide_dismiss", "")
	_check(bool(dismiss_res.get("ok", false)), "beginner_guide_dismiss succeeds")
	_check(not bool(BeginnerGuide.evaluate_state(model.state).visible), "dismissed guide stays hidden")

	var path := "user://beginner-guide-test-%d.json" % Time.get_ticks_usec()
	var store := SaveStore.new(path)
	var ok := store.write(model.export_state()) == OK
	var reloaded := SaveStore.new(path).read()
	_check(ok and not reloaded.is_empty(), "save with beginner guide flags writes and reloads cleanly")
	_check(bool(reloaded.get("camp_hub", {}).get("guide_dismissed", false)), "guide_dismissed persists across save/load")
	for suffix in ["", ".bak", ".tmp", ".damaged"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _parity(model: RefCounted, step: int, expected: bool, label: String) -> void:
	var summary := BeginnerGuide.evaluate_state(model.state)
	_check(summary.steps[step].done == expected, label)
	_check(BeginnerGuide.evaluate_snapshot(model.snapshot()) == summary, label + " snapshot parity")


func _test_class_progression() -> void:
	const Classes = preload("res://scripts/models/roster/five_class_model.gd")
	var model := Classes.new()
	var state: Dictionary = model.state
	_check(state.camp_hub.has("guide_tasks"), "fresh five-class save has lessons")
	_check(not model.execute("beginner_guide_visit", "level").ok, "cannot learn before reaching stage")
	_check(not model.execute("beginner_guide_dismiss", "equip").ok, "cannot skip unreached stage")
	_check(not model.execute("beginner_guide_claim", "").ok, "no early reward")
	_check(not model.availability("camp", "").ok and not model.execute("camp", "").ok, "legacy camp route respects lesson")
	_check(BeginnerGuide.prerequisite(state, "enhance") == "equip", "enhancement needs wear")
	_check(BeginnerGuide.prerequisite(state, "talent") == "", "talent requires no promotion")
	_check(not BeginnerGuide.allowed(state, "talent"), "no point before level ten")
	for n in range(1, 4):
		state.cleared.append("stage_%03d" % n)
	_check(BeginnerGuide.allowed(state, "equip") and BeginnerGuide.allowed(state, "formation"), "formation independent of gear")
	_check(model.execute("beginner_guide_visit", "level").ok and BeginnerGuide.allowed(state, "level"), "learn out of order")
	BeginnerGuide.record(state, "level")
	BeginnerGuide.record(state, "level")
	_check(state.camp_hub.guide_tasks.done == ["level"], "idempotent event")
	_check(not BeginnerGuide.valid_tasks({"skip_all": false, "learning": "", "done": ["level", "level"]}), "reject duplicate tasks")
	_check(model.execute("beginner_guide_dismiss", "all").ok, "skip all lessons")
	_check(BeginnerGuide.allowed(state, "equip") and not BeginnerGuide.allowed(state, "scroll"), "skip preserves threshold")
	_check(not model.execute("beginner_guide_claim", "").ok and not model.execute("beginner_guide_claim", "scroll").ok, "skip cannot pay future tasks or grand prize")
	var balance := int(state.gold)
	_check(model.execute("beginner_guide_claim", "all").ok and state.gold == balance + 200, "batch pays four available rewards before mage")
	_check(not model.execute("beginner_guide_claim", "level").ok, "batch and individual claims cannot overlap")
	state.roster[1].level = 10
	if not GameCatalogView.career_has_talents(state.roster[1].archetype):
		_check(not BeginnerGuide.allowed(state, "talent"), "placeholder points cannot start the talent lesson")
	state.roster[0].level = 10
	_check(BeginnerGuide.allowed(state, "talent"), "white level ten opens talent lesson")
	for n in range(4, 16): state.cleared.append("stage_%03d" % n)
	_check(model.execute("beginner_guide_claim", "").ok and not model.execute("beginner_guide_claim", "").ok, "grand prize once")
	_check(BeginnerGuide.evaluate_state(state).visible, "board stays until outstanding claims paid")
	_check(model.execute("beginner_guide_claim", "all").ok and not BeginnerGuide.evaluate_state(state).visible, "final batch retires board")
	_check(not model.execute("beginner_guide_claim", "all").ok, "no duplicate payout")
	_check(not BeginnerGuide.valid_tasks({"skip_all":true,"learning":"","done":[],"claimed":["level","level"]}), "reject repeated claim keys")
	model = Classes.new()
	state = model.state
	state.camp_hub.erase("guide_tasks")
	_check(BeginnerGuide.allowed(state, "talent"), "legacy access preserved")
	_parity(model, 3, false, "empty smelt job is not workshop activity")
	_check(not BeginnerGuide.evaluate_snapshot({"forge":{"smelt_job":{}},"inventory":{"items":{"loot":1}}}).steps[3].done, "loot alone is not a purchase")
	state.gold = 50000
	state.materials.iron = 500
	var uid := Classes.Rules.add_individual(state, "rogue")
	model.sync_profiles()
	var request := uid + "@weapon@0"
	_check(model.availability("five_craft", request).ok, "craft quote")
	_parity(model, 3, false, "craft quote does not count")
	var crafted := model.execute("five_craft", request)
	_check(crafted.ok, "real craft")
	_parity(model, 3, true, "successful craft counts")
	if not crafted.ok: return
	_check(model.execute("five_wear", uid + "@weapon@" + str(crafted.uid)).ok, "equip individual")
	_parity(model, 1, false, "wear without enhancement")
	var enhance_req := uid + "@weapon@" + str(crafted.uid)
	_check(not model.execute("five_enhance", uid + "@weapon").ok, "enhancement without uid rejected")
	var saved_gold := int(state.gold)
	state.gold = 0
	_check(not model.execute("five_enhance", enhance_req).ok, "enhancement without gold rejected")
	_parity(model, 1, false, "rejected action grants no progress")
	state.gold = saved_gold
	_check(model.execute("five_enhance", enhance_req).ok, "enhance individual at Lv 1 without level gate")
	_parity(model, 1, true, "enhanced individual")
	# Formal roster step checks enhanced items in five_class.inventory (equipped or unequipped), not old member slots.
	var inv_only_state := {"five_class": {"inventory": {str(crafted.uid): {"enhance": 1}}}}
	_check(BeginnerGuide.evaluate_state(inv_only_state).steps[1].done, "equipped or bagged enhanced item satisfies state path")
	_check(BeginnerGuide.evaluate_snapshot(inv_only_state).steps[1].done, "enhanced item in inventory satisfies snapshot path")
	var old_slot_only := {"five_class": {"members": {uid: {"enhance": {"weapon": 4}}}}}
	_check(not BeginnerGuide.evaluate_state(old_slot_only).steps[1].done, "legacy member slot enhance alone does not satisfy state path")
	_check(not BeginnerGuide.evaluate_snapshot(old_slot_only).steps[1].done, "legacy member slot enhance alone does not satisfy snapshot path")
	var old_snap_member := {"members": {uid: {"member": {"level": 1, "gear": 0, "five": {"enhance": {"weapon": 4}}}}}}
	_check(not BeginnerGuide.evaluate_snapshot(old_snap_member).steps[1].done, "snapshot member.five.enhance alone does not satisfy roster step")
	# Unequipping an enhanced item into inventory keeps roster progression satisfied on both paths.
	var bagged_model := Classes.new()
	bagged_model.state.camp_hub.erase("guide_tasks")
	var bagged_uid := Classes.Rules.add_individual(bagged_model.state, "rogue")
	bagged_model.state.five_class.inventory["bag_enh"] = {"slot": "weapon", "job": "rogue", "q": 0, "style": 0, "enhance": 1}
	_check(BeginnerGuide.evaluate_state(bagged_model.state).steps[1].done, "unequipped enhanced item in bag satisfies state path")
	_check(BeginnerGuide.evaluate_snapshot({"five_class": {"inventory": bagged_model.state.five_class.inventory}}).steps[1].done, "unequipped enhanced item in bag satisfies snapshot path")
	bagged_model.state.five_class.members[bagged_uid].enhance = {"weapon":4,"armor":0,"trinket":0}
	bagged_model.state.five_class.inventory.erase("bag_enh")
	_check(not BeginnerGuide.evaluate_state(bagged_model.state).steps[1].done, "removing enhanced item and leaving legacy member slot keeps step incomplete")
	var raw := model.export_state()
	var restored := SaveStore.validate(JSON.parse_string(JSON.stringify(raw)))
	_check(not restored.is_empty() and restored.camp_hub.guide_workshop_done, "workshop completion survives save")
	raw.camp_hub.erase("guide_workshop_done")
	var older := SaveStore.validate(raw)
	_check(not older.is_empty() and not older.camp_hub.guide_workshop_done, "old save defaults missing flag")
	raw.camp_hub.guide_workshop_done = 1
	_check(SaveStore.validate(raw).is_empty(), "reject invalid guide flag")
	var next := Classes.new()
	next.state.camp_hub.erase("guide_tasks")
	_parity(next, 1, false, "no stale roster step")
	next.grant_team_xp(0, 85)
	next.sync_profiles()
	_parity(next, 1, false, "automatic level up does not teach skills")
	next.state.materials.iron = 24
	_check(next.execute("five_exchange", "iron@dust").ok, "enqueue exchange")
	_parity(next, 3, false, "queued conversion is not a delivery")
	next.tick(Classes.Rules.exchange_seconds(1) + 1.0)
	_parity(next, 3, true, "conversion delivered")
	var shop := Classes.new()
	shop.state.camp_hub.erase("guide_tasks")
	_parity(shop, 3, false, "fresh shop")
	shop.state.shop.stats.bought_total = 1
	_parity(shop, 3, true, "shop purchase invalidates cached guide")
	shop.state.cleared.append(Classes.Rules.Data.stage_id(0, 1))
	_parity(shop, 0, true, "first clear invalidates cached guide")
	shop.state.cleared.append(Classes.Rules.Data.stage_id(0, 2))
	_parity(shop, 1, false, "second clear does not skip skills")
	_check(shop.execute("beginner_guide_visit", "roster").ok, "visit skills")
	_parity(shop, 1, true, "viewing skills advances both paths")
	shop.state.camp = 2
	shop.state.five_class.buildings.fire = 2
	_parity(shop, 2, true, "camp upgrade")
	_check(shop.execute("beginner_guide_visit", "").ok, "visit social")
	_parity(shop, 4, true, "social visit")
	_check(shop.execute("beginner_guide_claim", "").ok, "class model claims gift")
	_check(not shop.execute("beginner_guide_claim", "").ok, "class model cannot reclaim")
