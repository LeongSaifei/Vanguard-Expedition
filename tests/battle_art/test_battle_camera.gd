extends SceneTree
const Layer=preload("res://scripts/views/expedition/battle/expedition_battle_layer.gd")
const Examples=preload("res://scripts/battle_art/board_art_examples.gd")
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
var checks:=0
var failures:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if value:print("PASS: "+message)
	else:failures+=1;push_error("FAIL: "+message)
func _initialize() -> void:run.call_deferred()
func frame() -> void:
	await process_frame;await process_frame
func button(at: Vector2,which: int,pressed: bool=true) -> void:
	var e:=InputEventMouseButton.new();e.position=at;e.global_position=at;e.button_index=which;e.pressed=pressed
	root.push_input(e,true)
func motion(at: Vector2,delta: Vector2=Vector2.ZERO,mask: int=0) -> void:
	var e:=InputEventMouseMotion.new();e.position=at;e.global_position=at;e.relative=delta;e.button_mask=mask
	root.push_input(e,true)

func check_endings(layer: Layer, state: Dictionary) -> void:
	var live := state.duplicate(true)
	var front: Dictionary = live.units[0].duplicate(true)
	front.id = "front"
	front.position += Vector2(0, .08)
	live.units.append(front)
	var victory_delay := 0.0
	for won: bool in [true, false]:
		layer.clear()
		live.units[0].team = "blue" if won else "red"
		front.team = "red" if won else "blue"
		layer.set_snapshot(live)
		var terminal := live.duplicate(true)
		terminal.finished = true
		terminal.units[0].hp = 0
		terminal.settlement = {"won": won}
		layer.set_snapshot(terminal)
		var tween := layer._ending_tween
		check(tween != null and not layer.settle_panel.visible and layer.settle_map_button.disabled, "the fatal blow has the battlefield to itself")
		if tween == null:
			continue
		tween.pause()
		var battle := layer.battle_view
		battle._process(.12)
		check(battle._sprites.front.modulate.a < .6 and battle._sprites.r.modulate.a > .9, "only the foreground occluder fades while the casualty falls")
		layer.set_snapshot(terminal)
		check(layer._ending_tween == tween and is_equal_approx(battle._snapshot_age, .12), "duplicate end snapshots preserve the reveal and hit clocks")
		var delay := 0.0
		while not layer.settle_panel.visible and delay < 5.0:
			tween.custom_step(.02)
			delay += .02
		check(delay >= battle._final_falls.r and layer.settle_map_button.disabled, "the authored fall completes before the report and controls")
		if won:
			victory_delay = delay
		else:
			check(delay > victory_delay + .22, "defeat leaves a longer beat after the same fall")
		battle._process(delay + .50)
		check(battle._final_falls.is_empty() and is_equal_approx(battle._sprites.front.modulate.a, 1.), "foreground opacity returns after the fall")
		tween.custom_step(2.)
		check(layer.settle_panel.visible and not layer.settle_map_button.disabled, "controls activate after the result appears")

	layer.clear()
	layer.set_snapshot(live)
	var timeout := live.duplicate(true)
	timeout.finished = true
	timeout.settlement = {"won": false, "defeat_reason": "timeout"}
	layer.set_snapshot(timeout)
	check(layer.battle_view._final_falls.is_empty(), "a timeout never highlights a living actor as a casualty")
	layer.hide()
	check(layer._ending_tween == null and not layer.settle_map_button.disabled, "returning from a hidden window can use the finished report immediately")
	layer.clear()

func run() -> void:
	root.size=Vector2i(1200,960);root.content_scale_size=root.size
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var host:=Control.new();host.size=Vector2(1200,960);root.add_child(host)
	var layer:=Layer.new();host.add_child(layer)
	var state: Dictionary={"map":Examples.expedition_map("pass").map,"units":[{"id":"r","visual":"Humans/Knight/Bulwark","team":"red","position":Vector2(3,3),"hp":80,"max_hp":100}],"wave":0,"waves":3,"elapsed":12.0,"wave_seconds":250.0,"wave_elapsed":12.0}
	var before_state:=state.duplicate(true)
	layer.set_snapshot(state);await frame()
	check(not layer.controls_bar.visible, "battle commands are hidden before hovering the stage area")
	check(not layer.reset_cam_button.visible and layer.reset_cam_button.disabled, "reset camera peg stays hidden at default camera framing to keep top-right clean")
	var battle=layer.battle_view
	battle.set_process(false)
	var rect: Rect2=battle._board_rect()
	var mouse:=rect.position+rect.size*Vector2(.53,.40)
	var point: Vector2=(mouse-rect.position)/(rect.size.x/10)
	var height: float=battle.unit_height("r")
	var builds: int=battle._art.build_count
	motion(mouse);button(mouse,MOUSE_BUTTON_WHEEL_UP);await frame()
	var next: Rect2=battle._board_rect()
	var anchor: Vector2=(mouse-next.position)/(next.size.x/10)
	check(battle.view_zoom>battle.HOME_ZOOM,"native GUI wheel input zooms the battlefield")
	check(point.distance_to(anchor)<.0001,"zoom preserves the exact world point beneath the mouse")
	check(is_equal_approx(battle.unit_height("r")/height,next.size.x/rect.size.x),"actors scale with terrain and architecture")
	var camera_bars:=layer.find_children("*","HBoxContainer",false,false)
	check(camera_bars.size() == 1 and camera_bars[0] == layer._retreat_controls and not layer._retreat_controls.visible,
		"only the hidden retreat actions exist, no permanent bottom camera toolbar")
	check(battle._effects.board_rect==next and battle._effects.materials.water.get_shader_parameter("board_origin")==next.position,"river and all shader layers share the camera transform")
	check(is_equal_approx(battle._effects.life.leaves.scale.x,next.size.x/10),"GPU leaves scale in world units alongside the arena")
	check(battle._art.build_count==builds,"camera movement does not rebuild terrain or navigation data")
	var pan_start:=Vector2(900,650)
	var actor: AnimatedSprite2D = battle._sprites.r
	var pose_before_pan := actor.position
	motion(pan_start);button(pan_start,MOUSE_BUTTON_MIDDLE)
	motion(pan_start+Vector2(37,-24),Vector2(37,-24),MOUSE_BUTTON_MASK_MIDDLE)
	var board_delta: Vector2 = battle._board_rect().position - next.position
	check(not board_delta.is_zero_approx() and (actor.position - pose_before_pan).is_equal_approx(board_delta),
		"actor feet move with the board in the input frame before any animation interpolation")
	var moving_state := state.duplicate(true)
	moving_state.units[0].position += Vector2(0.1, 0.1)
	layer.set_snapshot(moving_state)
	battle.set_process(false)
	var movement_remaining: Vector2 = battle._sprite_targets.r - actor.position
	motion(pan_start+Vector2(31,-19),Vector2(-6,5),MOUSE_BUTTON_MASK_MIDDLE)
	check(not movement_remaining.is_zero_approx() and movement_remaining.is_equal_approx(battle._sprite_targets.r - actor.position),
		"panning preserves a moving unit's interpolation without introducing camera lag")
	motion(pan_start+Vector2(37,-24),Vector2(6,-5),MOUSE_BUTTON_MASK_MIDDLE)
	battle._shake_offset = Vector2(2, 3)
	battle._apply_world_shake()
	check(battle._shake_offset.is_zero_approx() and battle._actors.position.is_zero_approx() and battle._overlay.position.is_zero_approx(),
		"combat shake cannot offset the actor layers from the board during a drag")
	battle._shake_offset = Vector2.ZERO
	button(pan_start+Vector2(37,-24),MOUSE_BUTTON_MIDDLE,false);await frame()
	check((battle._board_rect().position-next.position).distance_to(Vector2(37,-24))<.001,"middle-button drag moves the whole battlefield in viewport pixels")
	check(not battle._panning,"releasing middle mouse ends the drag")
	layer.set_snapshot(state)
	battle.set_process(false)
	var fixed: Rect2=battle._board_rect()
	motion(pan_start);button(pan_start,MOUSE_BUTTON_LEFT)
	motion(pan_start+Vector2(15,0),Vector2(15,0),MOUSE_BUTTON_MASK_LEFT);button(pan_start,MOUSE_BUTTON_LEFT,false)
	check(battle._board_rect()==fixed,"ordinary clicks cannot accidentally pan the battlefield")
	var ui_before: float=battle.view_zoom
	var hud_at: Vector2=layer.hud.get_global_rect().get_center()
	motion(hud_at);button(hud_at,MOUSE_BUTTON_WHEEL_UP);await frame()
	check(battle.view_zoom==ui_before,"HUD consumes pointer input without leaking wheel events to the map")
	battle.zoom_at(100,Vector2(600,500));check(battle.view_zoom==battle.MAX_ZOOM,"zoom upper limit remains enforced without a toolbar")
	battle.zoom_at(.0001,Vector2(600,500));check(battle.view_zoom==battle.MIN_ZOOM,"zoom lower limit remains recoverable")
	battle.pan_by(Vector2(99999,-99999))
	check(battle._board_rect().intersects(Rect2(Vector2.ZERO,battle.size)),"panning keeps part of the battlefield within reach")
	var reset:=InputEventKey.new();reset.keycode=KEY_F;reset.pressed=true
	root.push_input(reset,true)
	check(not battle.is_camera_offset(), "F restores automatic combat framing")
	for step in 120:
		battle._process(1.0 / 60.0)
	var restored: Rect2 = battle._board_rect()
	var restored_cell := restored.size.x / float(battle._cols)
	var hull: Rect2 = battle._camera_hull(restored)
	check(absf(battle.view_zoom - battle.HOME_ZOOM) < .02 and Rect2(Vector2.ZERO,battle.size).encloses(
		Rect2(restored.position+hull.position*restored_cell,hull.size*restored_cell)),
		"automatic framing settles with the actor and its overhead silhouette in the viewport")
	battle.zoom_at(1.5,battle.size*.5)
	layer.set_snapshot(state)
	check(battle.view_zoom>battle.HOME_ZOOM,"incoming combat snapshots preserve the player's camera")
	check(state==before_state,"camera and HUD never mutate a combat snapshot")
	await frame()
	check(layer.hud.size.y < 90 and layer.hud_status_face.visible and not layer.controls_bar.visible
		and layer.map_button.is_visible_in_tree() and layer.find_child("BattleGunbaiFan", true, false) == null
		and layer.command_drawer_row.visible and not layer.team_drawer_row.visible,
		"live combat at rest surfaces map and persistent commands")
	await frame()
	var corner_artifacts: Array[Button] = [layer.map_button, layer.reset_cam_button, layer.speed_button, layer.pause_button, layer.abort_button]
	var corners_ok := corner_artifacts.all(func(control: Button) -> bool: return control.is_visible_in_tree() and control.get("artifact_kind") != null)
	check(not layer.reset_cam_button.disabled and layer.reset_cam_button.visible and layer.command_drawer_row.visible and corners_ok,
		"persistent commands include offset camera reset peg and combat instruments cleanly")
	await frame()
	var advancing := state.duplicate(true)
	advancing.stage_name = "第四关"
	advancing.wave = 1
	advancing.units.append({"id":"enemy","team":"blue","hp":15,"position":Vector2(7,5)})
	layer.set_snapshot(advancing)
	await frame()
	var top_cluster: Rect2 = layer.team_flag.get_global_rect().merge(layer.stage_label.get_global_rect())
	var hud_cx: float = layer.hud.get_global_rect().get_center().x
	check(absf(top_cluster.get_center().x - hud_cx) <= 2.0, "stage title and team flag cluster stays centered on the top HUD axis")
	check(layer.stage_label.text == "第四关" and layer.abort_button.text == "撤退", "battle HUD uses the campaign stage and labels the abort action")
	check(battle._arrival_marks == [Vector2(7,5)] and battle._arrival_remaining > 0, "wave marks start at the incoming enemies' actual locations")
	battle._process(.1)
	var life: float = battle._arrival_remaining
	layer.set_snapshot(advancing)
	check(is_equal_approx(battle._arrival_remaining, life), "repeated wave snapshots do not replay the arrival")
	layer.set_motion_enabled(false)
	check(battle._arrival_remaining == 0 and layer._wave_tween == null, "reducing motion stops both arrival and HUD accent")
	advancing.wave = 2
	layer.set_snapshot(advancing)
	check(battle._arrival_remaining == 0, "advancing waves with reduced motion keeps the display still")
	var changed:=state.duplicate(true);changed.settlement={"won":false}
	layer.set_snapshot(changed)
	var stopped: float=battle.view_zoom
	battle.zoom_at(2,Vector2(600,500))
	check(battle.view_zoom==stopped and layer.settle_panel.visible,"settlement disables camera input behind its buttons")
	layer.clear();check(battle.view_pan==Vector2.ZERO and battle.view_zoom==battle.HOME_ZOOM,"leaving combat resets transient camera state")
	layer.set_motion_enabled(true)
	check_endings(layer, state)
	host.queue_free();await frame()
	var game:=Game.instantiate();root.add_child(game);game.render(Model.new().snapshot());game._navigate("expedition")
	game.management_window.size=Vector2i(1200,800);game.management_window.content_scale_size=Vector2i(1200,800)
	await frame()
	game.expedition.set_battle(state);game.expedition.focus_team(0);await frame()
	check(not game.refs.has("close_window"),"live combat keeps management corner free of close chrome")
	check(not game.refs.has("window_title"),"management window stays headerless without a redundant title bar")
	check(game.expedition.battle_layer.wave_countdown.is_visible_in_tree()
		and game.expedition.battle_layer.wave_countdown.text == "剩余 238 秒",
		"live combat shows remaining wave time even outside the warning window")
	check(not game.expedition.status.visible and not game.expedition.team_button.is_visible_in_tree() and not game.expedition.preparation_row.is_visible_in_tree(),"combat hides preparation and duplicate status chrome")
	var actual=game.expedition.battle_layer.battle_view
	check(actual.get_global_rect().is_equal_approx(game.refs.management_surface.get_global_rect()),
		"the live battlefield reaches every edge of the usable management canvas")
	game.show_message("旅团进度已保存。")
	var notice: Label = game.expedition.battle_layer.battle_notice
	check(not notice.visible and not game.refs.toast.visible, "routine notices stay hidden during combat")
	game.show_message("保存失败")
	check(game.refs.toast.visible and not notice.visible, "a critical save failure stays in the management toast")
	game.refs.toast.get_node("MessageTimer").timeout.emit()
	# The timer starts a 240 ms fade when motion is enabled.
	await create_timer(0.35).timeout
	check(not game.refs.toast.visible, "the existing timer clears the critical notice")
	var dragged: Array = []
	game.window_mode.drag_handler = func(window): dragged.append(window)
	var flag: Vector2 = game.expedition.battle_layer.hud.global_position + Vector2(8, 12)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = flag
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		game.management_window.push_input(click, true)
	check(dragged == [game.management_window], "the campaign flag takes over window dragging during combat")
	var live_layer: Layer = game.expedition.battle_layer
	var stage_strip := live_layer.hud.get_global_rect()
	var menu_motion := InputEventMouseMotion.new()
	menu_motion.position = live_layer.hud.get_global_rect().get_center()
	game.management_window.push_input(menu_motion, true)
	await create_timer(0.18).timeout
	var map_strip := live_layer.map_button.get_global_rect()
	check(live_layer.corner_left_dock.visible and live_layer.corner_right_dock.visible
		and live_layer.map_button.is_visible_in_tree() and live_layer.find_child("BattleGunbaiFan", true, false) == null
		and live_layer.command_drawer_row.visible
		and map_strip.position.x < live_layer.hud.global_position.x
		and live_layer.hud.get_global_rect() == stage_strip
		and live_layer.hud_status_face.visible and not live_layer.controls_bar.visible,
		"top center remains pure status bar while corner artifacts collapse to 2 resting edge pieces")
	await frame()
	var retreat_rect := live_layer.abort_button.get_global_rect()
	var retreats: Array[bool] = []
	game.expedition.abort_requested.connect(func() -> void: retreats.append(true))
	live_layer.abort_button.pressed.emit()
	await frame()
	live_layer._process(3.0)
	check(live_layer.abort_button.text == "确认撤退" and live_layer.abort_button.get_global_rect() == retreat_rect
		and live_layer.command_drawer_row.visible and retreats.is_empty()
		and live_layer._retreat_controls.is_visible_in_tree()
		and live_layer._retreat_controls.get_child(0).text == "确认撤退"
		and live_layer._retreat_controls.get_child(1).text == "取消",
		"arming the retreat gong shows the full confirmation past the old deadline without leaving combat")
	live_layer.disarm_retreat_if_armed()
	await frame()
	# Verify dimmed shogi squad strip wakes immediately to 100% alpha when an ally takes damage.
	live_layer.ally_strip.modulate.a = 0.55
	var hit_state := state.duplicate(true)
	hit_state.units[0].hp = 55
	game.expedition.set_battle(hit_state)
	await frame()
	check(is_equal_approx(live_layer.ally_strip.modulate.a, 1.0),
		"ally damage immediately wakes dimmed shogi squad tokens to full opacity")
	live_layer.set_motion_enabled(false)
	var first_tok = live_layer._ally_tokens.values()[0]
	check(not first_tok._motion_on and not first_tok.is_processing(),
		"reducing motion propagates cleanly to active shogi squad tokens")
	live_layer.set_motion_enabled(true)
	check(live_layer.command_team_buttons[0].text == "当前" and live_layer.command_team_buttons[1].text == "闲置"
		and live_layer.command_team_buttons[1].disabled,
		"combat team flags identify the current team and disable the idle team")
	var next_wave := state.duplicate(true)
	next_wave.wave = 1
	game.expedition.set_battle(next_wave)
	await create_timer(0.18).timeout
	check(not live_layer.controls_bar.visible and not live_layer.hud_status_face.visible
		and live_layer.wave_title.visible and live_layer.wave_title.text == "第 2 波"
		and live_layer.hud.get_global_rect() == stage_strip,
		"the wave announcement takes priority inside the top center status panel")
	await create_timer(0.7).timeout
	check(live_layer.hud_status_face.visible and not live_layer.wave_title.visible,
		"status face restores cleanly after the wave announcement")
	var final_wave := next_wave.duplicate(true)
	final_wave.wave = 2
	game.expedition.set_battle(final_wave)
	menu_motion = InputEventMouseMotion.new()
	menu_motion.position = live_layer.get_global_rect().get_center()
	game.management_window.push_input(menu_motion, true)
	await create_timer(0.18).timeout
	check(not live_layer.controls_bar.visible and not live_layer.hud_status_face.visible
		and live_layer.wave_title.visible and live_layer.wave_title.text == "第 3 波"
		and live_layer.hud.get_global_rect() == stage_strip,
		"moving out leaves the current wave announcement visible")
	await create_timer(0.7).timeout
	check(live_layer.hud_status_face.visible and not live_layer.wave_title.visible
		and live_layer.wave_label.text == "3/3 波" and live_layer.hud.get_global_rect() == stage_strip,
		"the same panel restores current wave progress after the announcement")
	var flag_rect: Rect2 = live_layer.team_flag.get_global_rect()
	var title_rect: Rect2 = live_layer.stage_label.get_global_rect()
	check(live_layer.team_flag.texture == UIIcons.team_banner(0, 24)
		and flag_rect.end.x < title_rect.position.x
		and (title_rect.position.x - flag_rect.end.x) <= 14.0
		and title_rect.end.x < live_layer.wave_label.global_position.x
		and live_layer.wave_label.get_global_rect().end.x < live_layer.wave_countdown.global_position.x,
		"the enlarged team flag sits tightly beside the stage title while wave progress stays on the right")
	live_layer.abort_button.pressed.emit()
	check(live_layer._retreat_armed, "the active team can arm retreat before switching views")
	var resting := state.duplicate(true)
	resting.team = 1
	resting.waves = 4
	resting.wave_pause = true
	resting.wave_pause_remaining = 0.8
	game.expedition.set_battle(resting, 1)
	game.expedition.focus_team(1)
	await frame()
	check(live_layer.team_flag.texture == UIIcons.team_banner(1, 24)
		and live_layer.wave_label.text == "下波 0.8 秒" and not live_layer.wave_countdown.visible
		and live_layer.hud.get_global_rect() == stage_strip,
		"switching teams to an intermission replaces wave progress with its countdown in the same panel")
	check(not live_layer._retreat_armed and live_layer.abort_button.text == "撤退",
		"retreat confirmation does not carry over to another team")
	var ticking := resting.duplicate(true)
	ticking.wave_pause_remaining = 0.3
	game.expedition.set_battle(ticking, 1)
	await frame()
	check(live_layer.wave_label.text == "下波 0.3 秒", "each intermission snapshot updates the remaining seconds")
	var resumed := ticking.duplicate(true)
	resumed.wave = 1
	resumed.wave_pause = false
	resumed.wave_elapsed = 0.0
	game.expedition.set_battle(resumed, 1)
	await frame()
	check(live_layer.wave_label.text == "2/4 波" and live_layer.wave_countdown.text == "剩余 250 秒",
		"the next wave restores the wave fraction and resets the countdown")
	var campaign := resumed.duplicate(true)
	campaign.core_v2 = true
	campaign.active = true
	campaign.wave_seconds = 600.0
	campaign.wave_elapsed = 60.5
	game.expedition.set_battle(campaign, 1)
	await frame()
	var later := campaign.duplicate(true)
	later.wave_elapsed = 61.5
	game.expedition.set_battle(later, 1)
	await frame()
	check(live_layer.wave_countdown.text == "剩余 539 秒", "v2 countdown advances even with unchanged unit health")
	game.expedition.focus_team(0)
	game.expedition.set_battle({}, 1)
	var duel_state := state.duplicate(true)
	duel_state.waves = 1
	duel_state.duel = true
	duel_state.boss_title = "苍苔菌王"
	duel_state.units.append({"id":"boss","visual":"Monsters/Swamp/FungalGiant","team":"blue","boss":true,"position":Vector2(7,4),"hp":120.0,"max_hp":200.0})
	duel_state.damage_popups = [{"serial": 901, "target_id": "boss", "source_id": "r", "position": Vector2(7, 4), "amount": 42.0, "kind": "melee", "life": 0.5, "duration": 0.58}]
	duel_state.wave_seconds = 10.0
	duel_state.wave_elapsed = 7.2
	duel_state.playback_speed = 2.0
	duel_state.paused = true
	game.expedition.set_battle(duel_state);await frame()
	check(live_layer.tug_of_war_bar != null and is_equal_approx(live_layer.tug_of_war_bar.ally_share, 80.0 / 200.0), "tug-of-war momentum bar reflects live ally vs enemy HP balance")
	check(live_layer.wave_label.text == "1/1 波" and not live_layer.wave_bar.visible,
		"single-wave duels show their wave count above the boss health bar")
	check(live_layer.wave_countdown.visible and live_layer.wave_countdown.text == "剩余 3 秒"
		and Layer.UI.copy_ink(live_layer.wave_countdown) == Layer.Hud._alert_ink(live_layer),
		"the paused duel preserves the urgent countdown and its warning color")
	check(live_layer.speed_button.text == "2×" and live_layer.pause_button.text == "继续" and live_layer.battle_view._popups.size() == 1, "playback controls and restrained pixel damage popups reflect live combat state")
	check(not live_layer.roster_label.visible and live_layer.pause_scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE and live_layer.pause_redeploy_button.visible, "top HUD omits redundant roster_label and interactive pause leaves battlefield inspectable with a redeploy button")
	check(live_layer.abort_button.is_visible_in_tree() and live_layer.pause_redeploy_button.is_visible_in_tree(),
		"paused combat offers both retreat and redeployment")
	live_layer.abort_button.pressed.emit()
	await frame()
	var accept := live_layer._retreat_controls.get_child(0) as Button
	var confirm_point := accept.get_global_transform_with_canvas() * (accept.size / 2)
	check(accept.is_visible_in_tree() and accept.get_global_rect().has_area()
		and game.management_window.get_visible_rect().encloses(accept.get_global_rect())
		and not live_layer.abort_button.get_global_rect().intersects(accept.get_global_rect()),
		"retreat confirmation has a visible, independent hit area")
	# Headless child windows dispatch motion to the hit control without a native
	# hover notification. Only supply that notification if hit testing succeeded.
	var hits: Array[bool] = []
	var on_motion := func(event: InputEvent) -> void:
		if event is InputEventMouseMotion: hits.append(true)
	accept.gui_input.connect(on_motion)
	game.management_window.notify_mouse_entered()
	var pointer := InputEventMouseMotion.new()
	pointer.window_id = game.management_window.get_window_id()
	pointer.position = confirm_point
	pointer.global_position = confirm_point
	game.management_window.push_input(pointer, true)
	accept.gui_input.disconnect(on_motion)
	check(not hits.is_empty(), "pointer reaches the actual confirmation control")
	if DisplayServer.get_name() == "headless" and not hits.is_empty() and not accept.is_hovered():
		accept.notification(Control.NOTIFICATION_MOUSE_ENTER)
	for down in [true, false]:
		var confirm_click := InputEventMouseButton.new()
		confirm_click.window_id = game.management_window.get_window_id()
		confirm_click.position = confirm_point
		confirm_click.global_position = confirm_point
		confirm_click.button_index = MOUSE_BUTTON_LEFT
		confirm_click.pressed = down
		confirm_click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		game.management_window.push_input(confirm_click, true)
	check(retreats == [true] and not live_layer._retreat_armed,
		"clicking the confirmation button while paused sends exactly one retreat for the viewed battle")
	# 战前布阵态交互：顶部共用菜单，拖拽落格仍触发 deployment_drop_requested。
	var deploy_state := state.duplicate(true)
	deploy_state.phase = "deploy"
	deploy_state.units[0]["hero_id"] = "knight"
	deploy_state.units[0]["position"] = Vector2(1.5, 2.5)
	deploy_state.units[0]["can_fixed"] = false
	deploy_state.units[0]["range"] = 1.2
	deploy_state.deploy_cells = [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]
	deploy_state.fixed_cells = []
	game.expedition.set_battle(deploy_state);await frame()
	var drops: Array = []
	live_layer.deployment_move_requested.connect(func(hid, cell): drops.append([hid, cell]))
	var cluster_rect: Rect2 = live_layer.team_flag.get_global_rect().merge(live_layer.stage_label.get_global_rect())
	var deploy_hud_cx: float = live_layer.hud.get_global_rect().get_center().x
	check(absf(cluster_rect.get_center().x - deploy_hud_cx) <= 2.0 and not live_layer.wave_label.visible
		and not live_layer.wave_countdown.visible,
		"deployment phase keeps the title centered and hides wave captions")
	check(live_layer.deploy_dock.visible and live_layer.deploy_action_dock.visible and live_layer.hud_status_face.visible
		and String(live_layer.abort_button.get("artifact_kind")) == "wakizashi_stand"
		and live_layer.pause_button.disabled and live_layer.pause_button.text == "暂停"
		and live_layer.abort_button.text == "开战" and not live_layer.abort_button.disabled
		and live_layer.reset_cam_button.text == "重置" and not live_layer.reset_cam_button.disabled
		and live_layer.deploy_reset_button != null and live_layer.deploy_reset_button.visible
		and not game.expedition.team_tabs.visible and live_layer.hud.get_global_rect() == stage_strip,
		"deployment morphs start into bottom-right Wakizashi blade stand with dark-walnut bench reset peg and borderless top header")
	var reset_requests: Array = []
	live_layer.deployment_reset_requested.connect(func(): reset_requests.append(true))
	live_layer.reset_cam_button.pressed.emit()
	check(reset_requests.size() == 1, "the shared reset slot sends a deployment reset")
	var bview = live_layer.battle_view
	var brect: Rect2 = bview._board_rect()
	var bcell: float = brect.size.x / 10.0
	# The board rect is local to the battle view. Window input includes the return tab and shadow.
	var to_window: Transform2D = bview.get_global_transform_with_canvas()
	var from_pt := to_window * (brect.position + Vector2(1.5, 2.5) * bcell)
	var to_pt := to_window * (brect.position + Vector2(2.5, 2.5) * bcell)
	var win: Window = game.management_window
	var ev_m1 := InputEventMouseMotion.new(); ev_m1.position = from_pt; ev_m1.global_position = from_pt
	var ev_b1 := InputEventMouseButton.new(); ev_b1.position = from_pt; ev_b1.global_position = from_pt; ev_b1.button_index = MOUSE_BUTTON_LEFT; ev_b1.pressed = true
	var ev_m2 := InputEventMouseMotion.new(); ev_m2.position = to_pt; ev_m2.global_position = to_pt; ev_m2.relative = to_pt - from_pt; ev_m2.button_mask = MOUSE_BUTTON_MASK_LEFT
	var ev_b2 := InputEventMouseButton.new(); ev_b2.position = to_pt; ev_b2.global_position = to_pt; ev_b2.button_index = MOUSE_BUTTON_LEFT; ev_b2.pressed = false
	for ev in [ev_m1, ev_b1, ev_m2, ev_b2]:
		win.push_input(ev, true)
	await frame()
	check(drops.size() == 1 and drops[0][0] == "knight" and drops[0][1] == Vector2i(2, 2), "dragging a hero in deployment phase emits the target grid cell")
	var settled_state := state.duplicate(true)
	settled_state.finished = true
	settled_state.settlement = {"won": true, "gold": 12, "wood": 8, "metals": 1, "first_clear": true, "unlock_notice": "已解锁新章节「风啸高地」", "unit_stats": [{"name": "莱恩", "damage_dealt": 240.0, "damage_taken": 90.0, "fallen_wave": -1}]}
	game.expedition.set_battle(settled_state);await frame()
	live_layer._finish_ending();await frame()
	check(live_layer.settle_seal != null and live_layer.settle_seal.glyph == "胜" and live_layer.settle_unlock.visible and live_layer.settle_stats_row.visible and live_layer.settle_stats_row.get_child_count() == 1, "folded settlement shows cinnabar seal, unlock banner and per-hero telemetry summary")
	var stats: Array = settled_state.settlement.unit_stats
	for index in 3:
		stats.append(stats[0].duplicate())
	game.expedition.set_battle(settled_state);await frame()
	live_layer._finish_ending();await frame()
	var report: Rect2 = live_layer.settle_scroll_paper.get_global_rect()
	check(report.get_center().distance_to(live_layer.get_global_rect().get_center()) < 1.5,
		"battle report stays centered when the squad and rewards expand the paper")
	game.expedition.set_battle({});await frame()
	check(not game.refs.has("close_window") and game.active_page=="expedition" and game.expedition.dashboard.visible and game.expedition.preparation_row.is_visible_in_tree(),"returning to the map restores the preparation controls cleanly without close chrome")
	game.free();await process_frame
	print("RESULT: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
