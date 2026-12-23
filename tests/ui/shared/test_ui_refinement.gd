extends SceneTree
## Narrow-window access, real input and cross-surface progression; isolated model.
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const Provider=preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller=preload("res://scripts/controllers/expedition_controller.gd")
const Data=preload("res://scripts/models/game_data.gd")
const Expedition=preload("res://scripts/models/expedition/expedition.gd")
const CopyFormat=preload("res://scripts/contracts/copy_format.gd")
const Bindings=preload("res://scripts/services/input_actions.gd")
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
 checks+=1
 if value:print("PASS: "+message)
 else:failures+=1;push_error("FAIL: "+message)
func settle() -> void:
 for i in 12:await process_frame
func activate(button: Button) -> void:
 if DisplayServer.get_name()!="headless":button.get_window().grab_focus()
 button.grab_focus();await settle()
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=KEY_SPACE;event.pressed=pressed;event.window_id=button.get_window().get_window_id()
  button.get_viewport().push_input(event,true);await process_frame
 await settle()
func click_control(control: Control, button := MOUSE_BUTTON_LEFT, point := Vector2.INF) -> void:
 var at := control.get_global_transform_with_canvas() * (control.size * 0.5 if point == Vector2.INF else point)
 var viewport := control.get_viewport()
 var motion := InputEventMouseMotion.new()
 motion.window_id = control.get_window().get_window_id()
 motion.position = at
 motion.global_position = at
 viewport.push_input(motion,true)
 for down in [true,false]:
  var event := InputEventMouseButton.new()
  event.window_id = motion.window_id
  event.position = at
  event.global_position = at
  event.button_index = button
  event.pressed = down
  viewport.push_input(event,true)
 await settle()

func shows_income(label: RichTextLabel, gold: int, wood: int) -> bool:
 # Compare both amounts and their order, independent of typographic spaces.
 var words := str(label.get("source_text"))
 return label.is_visible_in_tree() and label.get_line_count()==1 and words.replace(" "," ").split(" ",false)==PackedStringArray(["金币","+%d"%gold,"木材","+%d"%wood])

func run() -> void:
 var game:=Game.instantiate();root.add_child(game)
 var model:=Model.new()
 game.render(model.snapshot());game._navigate("roster")
 game.management_window.size=Vector2i(1120,700);await settle()
 check(not game.pages.roster.top_left_pill.visible and not game.refs.search.is_visible_in_tree() and game.pages.roster.find_child("Monsters", true, false) == null and not game.refs.filter.is_visible_in_tree(),"residence hall removes legacy search, enemy tab and owned filter bar")
 var res_hall = game.pages.roster.hall_stage
 check(res_hall.floor_count() == 1 and not res_hall._stair_up_rect.has_area() and res_hall.floor_info(0).entries.size() == model.state.roster.size() and Data.residence_unlocked_floors(1) == 1 and Data.residence_next_floor_camp(1) == 15 and Data.residence_unlocked_floors(15) == 2,"residence defaults to recruited-only 1F and gates Floor 2 unlock strictly on Camp Lv.15 (6 slots/floor reserved for 50 heroes)")
 # Expand camp to Lv.15 so Floor 2 unlocks diegetically with its Box-Staircase.
 model.state.camp = 15
 game.render(model.snapshot()); await settle()
 var up_center := Rect2(res_hall._stair_up_rect).get_center()
 var hover_up := InputEventMouseMotion.new(); hover_up.position = up_center
 res_hall._gui_input(hover_up)
 check(not game.pages.roster.floor_pill.visible and res_hall.wall_plaque_rect().has_area() and res_hall.hovered_stairs == "up","residence hall removes top-right floor clutter and highlights the staircase on hover")
 var click_up := InputEventMouseButton.new(); click_up.button_index = MOUSE_BUTTON_LEFT; click_up.pressed = true; click_up.position = up_center
 res_hall._gui_input(click_up); await settle()
 check(res_hall.current_floor == 1 and res_hall._stair_down_rect.has_area(),"clicking the upstairs staircase navigates to floor 2 and exposes the downstairs landing")
 var down_center := Rect2(res_hall._stair_down_rect).get_center()
 var hover_down := InputEventMouseMotion.new(); hover_down.position = down_center
 res_hall._gui_input(hover_down)
 check(res_hall.hovered_stairs == "down","hovering the downstairs landing activates the downstairs highlight")
 var click_down := InputEventMouseButton.new(); click_down.button_index = MOUSE_BUTTON_LEFT; click_down.pressed = true; click_down.position = down_center
 res_hall._gui_input(click_down); await settle()
 check(res_hall.current_floor == 0,"clicking the downstairs landing returns to floor 1")
 # Ergonomic Residence micro-flow: A/D actor walk, Q/E tab switch, full-width primary buttons, W/S floor change auto-closing drawer, right-click close.
 var ev_d := InputEventKey.new(); ev_d.keycode = KEY_D; ev_d.pressed = true
 game._handle_input(ev_d, game.management_window); await settle()
 check(game.refs.roster_browser.is_drawer_open() and not game.selected_hero.is_empty(),"pressing D in residence opens the standing hero dossier along the floor")
 var first_walk_hero: String = game.selected_hero
 game._handle_input(ev_d, game.management_window); await settle()
 check(game.selected_hero != first_walk_hero,"pressing D again steps smoothly to the next standing hero on the floor")
 var ev_e := InputEventKey.new(); ev_e.keycode = KEY_E; ev_e.pressed = true
 game._handle_input(ev_e, game.management_window); await settle()
 check(game.refs.roster_browser.journal_tabs.current_tab == 1 and not game.refs.forge_preview.source_text.contains("费用") and game.refs.forge.size.x >= 320.0,"pressing E switches to forge tab with concise cost readout and full-width carved button")
 var ev_w := InputEventKey.new(); ev_w.keycode = KEY_W; ev_w.pressed = true
 game._handle_input(ev_w, game.management_window); await settle()
 check(res_hall.current_floor == 1 and not game.refs.roster_browser.is_drawer_open(),"climbing upstairs via W moves to floor 2 and cleanly closes the previous floor drawer")
 var ev_s := InputEventKey.new(); ev_s.keycode = KEY_S; ev_s.pressed = true
 game._handle_input(ev_s, game.management_window); await settle()
 check(res_hall.current_floor == 0,"pressing S returns smoothly to floor 1")
 game._handle_input(ev_d, game.management_window); await settle()
 var ev_rc := InputEventMouseButton.new(); ev_rc.button_index = MOUSE_BUTTON_RIGHT; ev_rc.pressed = true
 game._handle_input(ev_rc, game.management_window); await settle()
 check(not game.refs.roster_browser.is_drawer_open(),"right-clicking steps back and closes the residence drawer")
 model.state.camp = 1
 game.render(model.snapshot()); await settle()
 game._filter_roster(1)
 model.state.camp=8;model.state.gold=0;model.state.wood=0
 game.render(model.snapshot());game._navigate("camp")
 game.pages.camp.open_drawer("expansion")
 game.management_window.size=Vector2i(1120,700);await settle()
 var viewport: Rect2=game.management_window.get_visible_rect()
 check(viewport.encloses(game.refs.camp_upgrade.get_global_rect()),"standard camp viewport exposes expansion without scrolling past artwork")
 var costs: Control = game.pages.camp.expansion.get_node("Costs")
 var wood_price: int = game.presentation.camp.upgrade.wood
 var wood_chip: Control = costs.get_node("wood")
 var wood_label: Label = wood_chip.get_child(1)
 check(wood_price>0 and game.refs.camp_upgrade.disabled and wood_chip.is_visible_in_tree()
  and viewport.encloses(wood_chip.get_global_rect()) and wood_label.get_theme_color("font_color")==game.pages.camp.ESTATE_ALERT
  and wood_chip.tooltip_text=="还差 %s 木材"%CopyFormat.amount_exact(wood_price) and not game.refs.camp_reason.visible,
  "camp highlights an unaffordable cost and exposes the exact deficit on that resource")
 model.state.gold=1000000;model.state.wood=1000000;model.state.materials.iron=1000000
 game.render(model.snapshot());await settle()
 var intents: Array=[]
 game.action_requested.connect(func(action,id):intents.append([action,id]))
 await activate(game.refs.camp_upgrade)
 check(intents.size()==1 and intents[0][0]=="camp","camp action requests one expansion through the existing binding")
 for level in [11,23,24,31]:
  model.state.camp=level;game.render(model.snapshot());await settle()
  var dock=game.camp_dock.get_node("Camp/ThatchHouse")
  check(dock.texture==game.pages.camp.art.get_node("House").texture,"dock and headquarters share level %d artwork"%level)
 model.state.progress={"0":2};model.state.cleared=[Expedition.stage_id_at(0),Expedition.stage_id_at(1)]
 var provider:=Provider.new(model)
 var controller:=Controller.new(game.expedition,game.floating_status);controller.bind_provider(provider)
 game._navigate("expedition");game.management_window.size=Vector2i(1120,700);await settle()
 viewport=game.management_window.get_visible_rect()
 for index in [0,1]:
  var id: String=Expedition.stage_id_at(index);provider.request_stage(id);await settle()
  check(viewport.encloses(game.expedition.start_button.get_global_rect()) and game.expedition.stage_name.text.contains(str(game.expedition._selected_details.get("label",""))),"departure stays visible and follows the selected stage")
  check(game.expedition.stage_name.tooltip_text.is_empty(),"stage name has no terrain tooltip")
  var map=game.expedition.map_view
  var fits:=true
  for marker in map.markers:
   if marker.position.x>=0 and marker.get_rect().end.x<=map.size.x:
    if marker.position.y< -1 or marker.get_rect().end.y>map.size.y+1:print("OUTSIDE LANDMARK ",marker.get_meta("location_id")," ",marker.get_rect()," MAP ",map.size)
    fits=fits and marker.position.y>=-1 and marker.get_rect().end.y<=map.size.y+1
  check(fits,"visible route landmarks and their labels fit vertically")
 var footer: Control=game.expedition.preparation_row.get_parent()
 check(footer.is_visible_in_tree() and footer.tooltip_text.is_empty(),"standard map footer has no tooltip")
 check(game.expedition.map_view.size.y>=game.expedition.map_view.custom_minimum_size.y and viewport.encloses(game.expedition.start_button.get_global_rect()),"standard route guidance fits without clipping its text, map or departure action")
 var before:=model.state.duplicate(true)
 var roster_button: Button = game.expedition.roster_pill_button
 check(roster_button.is_visible_in_tree() and not roster_button.disabled and roster_button.mouse_filter!=Control.MOUSE_FILTER_IGNORE and viewport.encloses(roster_button.get_global_rect()),"map formation button is reachable")
 await activate(roster_button)
 check(game.expedition.dual_roster.is_visible_in_tree() and model.state==before,"activating the visible formation button opens the roster without editing the party")
 game._handle_back_action(false);await settle()
 check(not game.expedition.dual_roster.visible and game.active_page=="expedition","back from the roster returns to the same map")
 game._navigate("achievements");await settle()
 var book=game.pages.achievements
 var row:=true
 for button in book.tabs.get_children():row=row and is_equal_approx(button.position.y,0)
 check(row and viewport.encloses(book.tabs.get_global_rect()) and viewport.encloses(book.overall.get_global_rect()),"achievement categories and left progress fit one compact toolbar")
 # Selecting different members updates equipment attributes & material cost cleanly.
 game._navigate("roster");game._select_hero("knight")
 var browser=game.refs.roster_browser
 browser.journal_tabs.current_tab=1
 game._select_hero("ranger");await settle()
 check(game.selected_hero=="ranger" and browser.growth_data.hero.id=="ranger" and browser.equip_tile_rows.hp.val.text==str(int(game.presentation.members.ranger.stats.hp)),"selecting another hero updates the actual equipment attributes to the matching member")
 check(game.refs.forge_preview.source_text.contains("木材") and not game.refs.forge_preview.source_text.contains("铁锭"),"selecting another hero shows the selected job's equipment material instead of the previous member's")
 check(browser.portrait_view.title.text==str(game.presentation.members.ranger.hero.name) and browser.portrait_view.title.tooltip_text.is_empty(),"compact identity follows the selected member without a tooltip")
 game._filter_roster(0);game._select_hero("mage");await settle()
 check(browser.portrait_view.title.text==str(game.presentation.members.mage.hero.name) and browser.portrait_view.badge.text=="未招募" and browser.journal_tabs.is_tab_disabled(1),"unowned member identity and unavailable forge tab remain synchronized")
 model.state.gold=999951234;model.state.wood=999977123
 game.render(model.snapshot());game._set_compact(true);await settle()
 var floating=game.floating_status
 var tick_gold: int = game.presentation.camp.gold_per_tick
 var tick_wood: int = game.presentation.camp.wood_per_tick
 check(shows_income(floating.yield_amounts,tick_gold,tick_wood) and floating.find_child("Detail", true, false) == null,"camp shows per-round gains with timing and omits the party summary")
 check(floating.progress_label.text=="%d秒"%ceili(game.camp_progress.remaining),"camp countdown shows the remaining whole seconds")
 check(floating.resources.source_text=="金币 999M 木材 999M" and floating.resources.get_line_count()==1,"floating balances keep large holdings on one readable icon-and-amount line")
 check(floating.resources.tooltip_text.is_empty(),"floating balance has no tooltip")
 game.expedition.set_battle({"stage_name": "第九关"}, 0)
 await settle()
 var floating_rect: Rect2=game.get_window().get_visible_rect()
 check(floating.yield_amounts.is_visible_in_tree() and floating.progress.visible and floating.progress_label.text=="%d秒"%ceili(game.camp_progress.remaining) and floating.team_a_caption.text=="第九关","the live squad and camp yield remain visible together")
 game.expedition.set_battle({"finished": true, "settlement": {"won": false}}, 0);await settle()
 check(floating.team_a_caption.text=="战败" and shows_income(floating.yield_amounts,tick_gold,tick_wood),"defeat updates the squad status without hiding income")
 check(floating_rect.encloses(floating.resources.get_global_rect()) and floating_rect.encloses(floating.expedition_button.get_global_rect()) and floating.resources.tooltip_text.is_empty(),"active expedition keeps the compact balances and navigation within the floating window")
 game.expedition.set_battle({}, 0);await settle()
 check(floating.heading.is_visible_in_tree() and shows_income(floating.yield_amounts,tick_gold,tick_wood),"idle status restores the camp heading without changing yield amounts")
 # Verify all 10 dark-cedar craft drawer charms: zero native tooltips, in-place page-name echo on hover, direct panel routing, and metals readout.
 var all_charms_ok: bool = floating._charm_buttons.size() == 10
 var no_tooltips := true
 for pk: String in floating._charm_buttons:
  var charm: Button = floating._charm_buttons[pk]
  no_tooltips = no_tooltips and charm.tooltip_text.is_empty() and floating_rect.encloses(charm.get_global_rect())
 check(all_charms_ok and no_tooltips, "floating dark-cedar craft drawer exposes all 10 panel charms inside bounds with zero native tooltips")
 var prev_reminder: String = floating.reminder_label.text
 floating._on_charm_hovered("forge")
 check(floating.reminder_label.text == "锻造坊", "hovering a craft charm echoes its canonical page name in-place inside the reminder line")
 floating._on_charm_unhovered("forge")
 check(floating.reminder_label.text == prev_reminder, "exiting a craft charm restores the original reminder text immediately")
 floating._on_charm_pressed("forge");await settle()
 check(game.management_window.visible and game.active_page == "forge", "floating craft drawer opens forge directly")
 floating._on_charm_pressed("pvp");await settle()
 check(game.management_window.visible and game.active_page == "pvp", "floating craft drawer opens dojo directly")
 floating._on_charm_pressed("bag");await settle()
 check(game.management_window.visible and game.active_page == "bag", "floating craft drawer opens bag directly")
 floating._on_charm_pressed("codex");await settle()
 check(game.management_window.visible and game.active_page == "codex", "floating craft drawer opens codex directly")
 game._return_to_camp();await settle()
 check(floating.metals_readout.is_visible_in_tree() and floating.metals_readout.source_text.begins_with("秘银 "), "floating ledger surfaces metals stock alongside gold and wood balances")
 floating.set_motion_enabled(false)
 check(not floating.is_processing(), "reduced motion disables floating diorama animation loop")
 floating.set_motion_enabled(true)
 game._set_compact(false)
 game._navigate("expedition");game.management_window.size=Vector2i(1120,700);await settle()
 var layer=game.expedition.battle_layer
 for why in ["timeout","wipe"]:
  provider.stage_index=0
  game.expedition.set_battle({"map":Expedition.map_of(0),"waves":3,"wave":0,"units":[],"elapsed":5.0})
  layer.abort_button.grab_focus()
  provider._settle({"result":"defeat","defeat_reason":why,"elapsed":30,"wave":1,"waves":3})
  await settle()
  # 双队之后"出征 / 结算"都不再把玩家推进战场：战报先挂在那一队的标签上，
  # 点标签才看得到。这里模拟"玩家点了标签"，否则结算面板根本不在屏幕上。
  game.expedition.team_tabs.view_requested.emit(0);await settle()
  check(game.management_window.gui_get_focus_owner()==layer.settle_map_button,"new settlement moves lost battle focus to its map action: "+why)
  layer.settle_team_button.grab_focus()
  game.expedition.set_battle(layer.battle_view.snapshot.duplicate(true));await settle()
  check(game.management_window.gui_get_focus_owner()==layer.settle_team_button,"settlement refresh preserves the player's chosen action: "+why)
  game._navigate("settings");game._navigate("expedition");await settle()
  check(game.management_window.gui_get_focus_owner()==layer.settle_map_button,"returning from settings to an existing settlement focuses its visible map action: "+why)
  var returned_viewport: Rect2=game.refs.management_surface.get_global_rect()
  check(not game.refs.has("close_window") and layer.battle_view.get_global_rect().is_equal_approx(returned_viewport) and returned_viewport.encloses(layer.settle_panel.get_global_rect()),"returning to a compact settlement restores its edge-to-edge battlefield and complete report inside the window: "+why)
  var expected_note := GameText.battle_ui("expedition_report_presenter.diagnose_defeat" if why=="timeout" else "expedition_report_presenter.diagnose_defeat_3")
  check(layer.settle_note.is_visible_in_tree() and layer.settle_note.get_line_count()==1 and layer.settle_note.text==expected_note
   and expected_note.contains("输出" if why=="timeout" else "前排") and not layer.settle_hint.visible,
   "defeat cause and preparation advice share one visible line without a duplicate hint: "+why)
  var failed_state:=model.state.duplicate(true)
  var defeat_viewport: Rect2=game.management_window.get_visible_rect()
  check(layer.settle_team_button.visible and defeat_viewport.encloses(layer.settle_panel.get_global_rect()) and defeat_viewport.encloses(layer.settle_team_button.get_global_rect()),"defeat preparation and retry actions fit the minimum window")
  game._filter_roster(0);game.refs.search.text="hidden-owned-members";game.refs.search.text_changed.emit(game.refs.search.text)
  await activate(layer.settle_team_button)
  check(game.active_page=="roster" and game.refs.roster_browser.visible and model.state==failed_state,"defeat preparation shortcut reaches residence without changing progress or rewards")
  check(game.roster_filter==1 and game.refs.search.text.is_empty() and not game.refs.roster_browser.get_node("EmptySelection").visible,"defeat preparation reveals recruited members despite previous search and recruitment filters")
  game._navigate("expedition");await settle()
 game.expedition.set_battle({});game._navigate("roster");game._select_hero("knight")
 game.refs.upgrade.grab_focus()
 game.expedition.set_battle({"settlement":{"won":false,"defeat_reason":"wipe"}});await settle()
 check(game.management_window.gui_get_focus_owner()==game.refs.upgrade,"a background settlement never takes focus away from the active residence drawer action")
 game._navigate("expedition")
 await settle()
 # 后台战报既不抢焦点，也不把玩家从地图上拽进战场：它挂在那一队的标签上。
 check(not layer.settle_panel.is_visible_in_tree(),"a background settlement waits behind its tab instead of taking over the map")
 check(game.management_window.gui_get_focus_owner()!=layer.settle_map_button,"a background settlement never moves keyboard focus by itself")
 game.expedition.team_tabs.view_requested.emit(0)
 await settle()
 check(game.management_window.gui_get_focus_owner()==layer.settle_map_button,"opening a settlement tab restores keyboard access to its actions")
 layer.set_snapshot({"settlement":{"won":true,"gold":8,"wood":4,"metals":0,"first_clear":true,"has_next":true}})
 check(not layer.settle_team_button.visible and layer.settle_next_button.visible,"victory restores the original map, retry and next-stage actions")
 # Legacy MonsterPage is fully removed from Residence Hall (monster codex lives in CodexPage).
 game.expedition.set_battle({});game._navigate("roster")
 check(game.pages.roster.find_child("Monsters", true, false) == null and not game.refs.has("enemy_gallery"),"enemy codex stays removed from Residence Hall")
 var book_model:=Model.new()
 book_model.state.camp=5
 book_model.state.roster[0].gear=5
 book_model._check_achievements()
 game.render(book_model.snapshot())
 game.achievement_page.select_stage(2)
 game._navigate("achievements")
 game.management_window.size=Vector2i(1120,700);await settle()
 var camp_card: Dictionary=game.achievement_page.cards.camp_5
 check(game.nav.achievements.attention_active and game.achievement_page.scroll.get_global_rect().encloses(camp_card.panel.get_global_rect()) and camp_card.claim.is_visible_in_tree(),"功绩阁 opens on a pending reward even after browsing another category")
 var untouched:=book_model.export_state()
 check(book_model.state.pending_achievement_rewards.size()==3 and game.find_children("AchievementNotice","",true,false).is_empty(),"multiple unlocks show one plaque dot without spawning a popup")
 game._navigate("camp")
 check(book_model.export_state()==untouched and game.nav.achievements.attention_active,"opening and leaving the book keeps rewards pending")
 var final_model:=Model.new()
 final_model.state.unlocked=Data.REGIONS.size()-1
 final_model.state.camp=Data.camp_cap(final_model.state.unlocked)
 final_model.member_by_id("knight").level=Data.level_cap(final_model.state.camp)
 game.render(final_model.snapshot());game._navigate("camp");await settle()
 var expansion=game.pages.camp.expansion
 check(expansion.get_node("NextLevel").text.contains("最高等级") and not expansion.get_node("Benefit").text.contains("通关") and not expansion.get_node("Benefit").tooltip_text.contains("扩建后"),"final camp presentation shows completed construction and actual current benefits")
 check(expansion.get_node("Expedition").text=="查看远征" and not game.refs.camp_upgrade.visible,"final camp retains map access without offering an impossible construction action")
 game._navigate("roster");game._select_hero("knight");await settle()
 check(game.refs.upgrade.disabled and game.refs.upgrade.text=="已满级" and game.refs.hero_reason.source_text.contains("最高等级"),"final training cap gives an accurate completed-content explanation")
 final_model.state.unlocked=0;final_model.state.camp=Data.camp_cap(0)
 final_model.member_by_id("knight").level=Data.level_cap(final_model.state.camp)
 game.render(final_model.snapshot());game._navigate("camp");await settle()
 check(expansion.get_node("NextLevel").text=="当前上限已满" and expansion.get_node("Benefit").text.contains("通关") and expansion.get_node("Expedition").text=="前往远征","a regional ceiling still gives the real duel-to-expand guidance after leaving a final-cap projection")
 final_model.state.unlocked=1;final_model.state.region=0;final_model.state.camp=Data.camp_cap(1)
 final_model.state.progress={"0":Data.PROGRESS_FULL,"1":1}
 game.render(final_model.snapshot());game._navigate("camp");game.pages.camp.open_drawer("expansion");game.management_window.size=Vector2i(1120,700);await settle()
 var expected_progress: String="进度 1/%d"%Data.PROGRESS_FULL
 check(expansion.get_node("Benefit").text.contains(str(Data.REGIONS[1].name)) and expansion.get_node("Benefit").text.contains(expected_progress),"compact camp shows the correct regional gate and progress directly instead of an old region's completed bar")
 check(game.management_window.get_visible_rect().encloses(expansion.get_node("Expedition").get_global_rect()),"named regional progress keeps the expedition action inside the minimum camp window")
 controller.unbind_provider()
 var route_model:=Model.new();route_model.state.unlocked=1;route_model.state.region=0
 for cleared_stage in range(1,Data.DUEL_STAGE+1):route_model.state.cleared.append(Data.stage_id(0,cleared_stage))
 route_model.state.cleared.append(Data.stage_id(1,1))
 game.render(route_model.snapshot())
 game.expedition.set_map(null,[],"")
 var route_provider:=Provider.new(route_model);controller.bind_provider(route_provider)
 game._navigate("expedition");game.management_window.size=Vector2i(1120,700);await settle()
 var next_id: String=Expedition.stage_id_at(Expedition.stage_index(1,2))
 var next_marker=game.expedition.map_view.marker_for(next_id)
 check(next_marker!=null and game.expedition.map_view.get_global_rect().encloses(next_marker.get_global_rect()) and not route_provider.run.active() and route_provider.stage_index<0,"initial map camera brings the next playable chapter into the minimum viewport without starting a battle")
 route_provider.request_stage(Expedition.stage_id_at(0));await settle()
 var replay_marker=game.expedition.map_view.marker_for(Expedition.stage_id_at(0))
 check(replay_marker!=null and game.expedition.map_view.get_global_rect().encloses(replay_marker.get_global_rect()),"explicit replay selection moves the camera back to the requested old chapter")
 check(game.expedition.start_button.text=="再战","cleared destination labels departure as a replay")
 route_model.restore_state(route_model.initial_state());game.render(route_model.snapshot())
 controller.reset_session();await settle()
 var entrance=game.expedition.map_view.marker_for(Expedition.stage_id_at(0))
 check(entrance!=null and not entrance.disabled and game.expedition.map_view.get_global_rect().encloses(entrance.get_global_rect()),"starting a fresh session leaves the old chapter and reveals the playable entrance")
 check(game.expedition.map_view.selected_id.is_empty() and not route_provider.run.active() and game.expedition.start_button.disabled,"session camera reset clears stale selection and waits for an explicit departure")
 check(game.expedition.start_button.text=="启程" and not game.expedition.stage_name.tooltip_text.contains("再战") and not game.expedition.stage_name.tooltip_text.contains("已通关"),"resetting after a replay clears its button wording and obsolete reward tooltip")
 route_model.state.unlocked=1
 for cleared_stage in range(1,Data.DUEL_STAGE+1):route_model.state.cleared.append(Data.stage_id(0,cleared_stage))
 route_model.state.cleared.append(Data.stage_id(1,1));game.render(route_model.snapshot())
 game.expedition.map_view.set_scroll_offset(game.expedition.map_view.max_scroll())
 controller.reset_session();await settle()
 next_marker=game.expedition.map_view.marker_for(next_id)
 check(next_marker!=null and game.expedition.map_view.get_global_rect().encloses(next_marker.get_global_rect()) and game.expedition.map_view.selected_id.is_empty(),"restoring progress recenters an unselected browsing camera on its actual playable frontier")
 var browsing_offset: float=game.expedition.map_view.scroll_offset
 game._navigate("camp");game._navigate("expedition");await settle()
 check(game.expedition.map_view.scroll_offset==browsing_offset,"ordinary camp and map navigation preserves the current browsing camera")
 controller.unbind_provider()
 var pvp_model:=Model.new();game.render(pvp_model.snapshot());game._navigate("pvp")
 game.management_window.size=Vector2i(1120,700);await settle()
 var lobby=game.pages.pvp.race
 var catalog=preload("res://scripts/models/expedition/race.gd").catalog()
 var status:={"user":"test","room":{},"watch":-1,"message":"","catalog":catalog}
 game.online_updated.emit(status)
 await settle()
 var bounds: Rect2=game.pages.pvp.get_global_rect()
 var create_btn: Button=lobby.find_child("Create",true,false)
 var join_btn: Button=lobby.find_child("Join",true,false)
 check(bounds.encloses(create_btn.get_global_rect()) and bounds.encloses(join_btn.get_global_rect()),"minimum dojo viewport shows create and join directly")
 check(lobby._board.snapshot.placements.is_empty() and not lobby._board.snapshot.units.is_empty() and bounds.encloses(lobby._board.get_global_rect()),"race board previews the enemy without the local party")
 pvp_model.state.party=[];game.render(pvp_model.snapshot());await settle()
 check(create_btn.is_visible_in_tree() and not create_btn.disabled and lobby.find_child("NavigateButton",true,false)==null,"empty expedition party does not block competitive play")
 var pvp_state:=pvp_model.export_state()
 await activate(lobby.find_child("Stage21",true,false))
 check(game.active_page=="pvp" and lobby._stage==21 and not game.expedition.is_visible_in_tree() and pvp_model.export_state()==pvp_state,"map choice stays in the race and leaves local progression alone")
 var room:={"phase":"ban","code":"AB23CD","seat":0,"bans":[],"stage":21,"locked":[false,false]}
 status.room=room
 game.online_updated.emit(status);await settle()
 check(bounds.encloses(lobby._commit.get_global_rect()) and lobby._buttons.size()==25,"ban and confirmation fit in the same viewport")
 for button: Button in lobby._buttons.values():
  check(bounds.encloses(button.get_global_rect()),"ban card fully visible")
 room.phase="plan"
 room.heroes=["rogue","knight","mage","ranger","cleric"]
 const Race=preload("res://scripts/models/expedition/race.gd")
 status.plan=Race.default_plan(room)
 status.preview=Race.preview(room,status.plan)
 game.online_updated.emit(status);await settle()
 check(bounds.encloses(lobby._board.get_global_rect()) and bounds.encloses(lobby._commit.get_global_rect()),"battlefield and lock action fit together")
 for button: Button in lobby._buttons.values():
  check(bounds.encloses(button.get_global_rect()),"gear action fully visible")
 status.room={};game.online_updated.emit(status)
 game._filter_roster(0);game.refs.search.text="keep-browsing-query";game.refs.search.text_changed.emit(game.refs.search.text)
 game._navigate("pvp");game._navigate("roster");await settle()
 check(game.roster_filter==0 and game.refs.search.text=="keep-browsing-query","ordinary navigation preserves the all-members toggle and search text")
 game._navigate("expedition")
 game.expedition.party_member_requested.emit("ranger");await settle()
 check(game.active_page=="roster" and game.selected_hero=="ranger" and game.roster_filter==1 and game.refs.search.text.is_empty() and not game.refs.roster_browser.get_node("EmptySelection").visible,"expedition member shortcut reveals the requested owned dossier even after a hidden search")
 pvp_model.state.party=["knight"];game.render(pvp_model.snapshot());game._select_hero("knight");await settle()
 check(game.refs.roster_browser.find_child("PartyLineup",true,false)==null and game.refs.roster_browser.find_child("QuickPartyToggle",true,false)==null and not game.refs.member_status.visible,"residence hall stays decoupled from party formation and omits duplicate recruited badge")
 game._select_hero("knight");game.refs.roster_browser.journal_tabs.current_tab=0;await settle()
 var roster_reading: ScrollContainer=game.refs.roster_browser.journal_scroll
 roster_reading.scroll_vertical=99999;await settle()
 var reading_offset:=roster_reading.scroll_vertical
 game.render(pvp_model.snapshot());await settle()
 check(roster_reading.scroll_vertical==reading_offset,"refreshing the same residence member preserves the current dossier reading position")
 game.refs.search.text=str(pvp_model.hero_of("knight").name);game.refs.search.text_changed.emit(game.refs.search.text);await settle()
 check(game.selected_hero=="knight" and roster_reading.scroll_vertical==reading_offset,"search that retains the selected residence member also preserves its reading position")
 game.refs.search.text="";game.refs.search.text_changed.emit("");game._select_hero("ranger");await settle()
 check(roster_reading.scroll_vertical==0 and game.refs.stat_values.hp.is_visible_in_tree() and roster_reading.get_global_rect().intersects(game.refs.stat_values.hp.get_global_rect()),"selecting a different member opens its dossier from the beginning with core attributes in view")
 game._navigate("settings");game.pages.settings.select_section(0)
 game.management_window.size=Vector2i(1120,700);await settle()
 var display_scroll: ScrollContainer=game.pages.settings.get_node("Main/Body/Pages/Display")
 var compact_button: Button=display_scroll.get_node("Content/Actions/SetCompactButton")
 check(display_scroll.scroll_vertical==0 and display_scroll.get_global_rect().encloses(game.refs.reset_windows.get_global_rect()) and display_scroll.get_global_rect().encloses(compact_button.get_global_rect()),"minimum display settings keep window recovery and compact-mode actions visible without scrolling")
 var switches_fit:=true
 for control in [game.refs.ui_scale,game.refs.pinned,game.refs.motion]:switches_fit=switches_fit and display_scroll.get_global_rect().encloses(control.get_global_rect())
 check(switches_fit and display_scroll.get_v_scroll_bar().max_value <= display_scroll.get_v_scroll_bar().page,"compact display settings show all three preferences and actions on one complete page")
 game.management_window.size=Vector2i(1920,1080);await settle()
 check(display_scroll.get_node("Content/Scale/Copy/Note").is_visible_in_tree() and display_scroll.get_node("Content/Pinned/Copy/Note").is_visible_in_tree(),"expanding display settings restores the full preference descriptions")
 game._navigate("achievements");game.management_window.size=Vector2i(1120,700)
 var cap_model:=Model.new()
 cap_model.state.metals=Data.METAL_CAP
 for member in cap_model.state.roster:member.level=10
 cap_model._check_achievements()
 game.render(cap_model.snapshot());game._navigate("achievements");await settle()
 var silver_button: Button=game.achievement_page.cards.all_level_10.claim
 check(silver_button.visible and silver_button.disabled and silver_button.tooltip_text.is_empty(),"full mithril storage leaves the pending reward disabled without a tooltip")
 cap_model.state.metals-=1
 game.render(cap_model.snapshot())
 check(not silver_button.disabled and silver_button.text=="领取","freeing storage re-enables the pending reward in the book")
 # Cross-page ergonomic micro-flow & bug regressions (Settings Q/E, Almanac E/T, PvP Space, Expedition F/C/Esc/Space/Shelf right-click, Camp Space & Tea House D).
 var mk_key := func(code: Key) -> InputEventKey:
  var ev := InputEventKey.new(); ev.keycode = code; ev.pressed = true; return ev
 game.management_window.gui_release_focus()
 game._navigate("settings"); game.pages.settings.select_section(0, true); await settle()
 game._handle_input(mk_key.call(KEY_E), game.management_window); await settle()
 check(game.pages.settings.selected_section == 1,"pressing E in settings glides smoothly to the next folio section")
 game._handle_input(mk_key.call(KEY_Q), game.management_window); await settle()
 check(game.pages.settings.selected_section == 0,"pressing Q in settings glides back to the previous folio section")
 game._navigate("almanac"); await settle()
 var today_season: int = game.pages.almanac.season_index
 game._handle_input(mk_key.call(KEY_E), game.management_window); await settle()
 var flipped_season: int = game.pages.almanac.season_index
 game._handle_input(mk_key.call(KEY_T), game.management_window); await settle()
 check(flipped_season != today_season and game.pages.almanac.season_index == today_season,"pressing E flips season and T returns to today in almanac")
 game._navigate("pvp"); game.management_window.gui_release_focus(); await settle()
 game._handle_input(mk_key.call(KEY_SPACE), game.management_window); await settle()
 check(game.active_page == "pvp" and not game.expedition.dual_roster.visible and not game.expedition.formation.visible,"space in the dojo cannot open PvE formation")
 game._navigate("expedition");await settle()
 # Expedition layered Esc, F formation toggle, roster right-click unseat, and Space departure safety.
 var erg_model := Model.new()
 var erg_provider := Provider.new(erg_model)
 controller.bind_provider(erg_provider)
 game.render(erg_model.snapshot())
 erg_provider.request_stage(Expedition.stage_id_at(0)); await settle()
 game.expedition.close_dual_roster();await settle()
 game._handle_input(mk_key.call(KEY_F), game.management_window);await settle()
 var formation: Control = game.expedition.dual_roster
 check(formation.is_visible_in_tree() and not game.expedition.formation.visible,"F opens the same roster as the map button")
 var assignments := []
 game.expedition.party_assign_requested.connect(func(id: String, team: int, slot: int) -> void: assignments.append([id,team,slot]))
 var deployed_card: Control = formation.camp_slots_rows[0].get_child(0)
 var first_id: String = erg_model.state.party[0]
 await click_control(deployed_card,MOUSE_BUTTON_RIGHT)
 check(assignments==[[first_id,-1,-1]],"right-clicking the first deployed hero sends that hero to reserve exactly once")
 game._handle_input(mk_key.call(KEY_ESCAPE), game.management_window);await settle()
 check(not formation.visible and game.management_window.visible and game.active_page=="expedition","Esc closes only the roster")
 game._handle_input(mk_key.call(KEY_C), game.management_window); await settle()
 var chapter_was_open: bool = game.expedition.chapter_popup != null and game.expedition.chapter_popup.visible
 game._handle_input(mk_key.call(KEY_ESCAPE), game.management_window); await settle()
 check(chapter_was_open and not game.expedition.chapter_popup.visible and game.management_window.visible,"pressing C opens ten-chapter seal popup and Esc closes only the popup without closing the window")
 var start_emitted := []
 game.expedition.start_requested.connect(func(): start_emitted.append(true))
 game.expedition.battle_running = false
 game.management_window.gui_release_focus()
 game._handle_input(mk_key.call(KEY_SPACE), game.management_window); await settle()
 check(game.expedition._departing or not start_emitted.is_empty(),"pressing Space on ready expedition triggers departure cleanly without property errors")
 game.expedition._cancel_departure(); await settle()
 controller.unbind_provider()
 # Camp Main Hall Space expansion & Tea House A/D candidate flip through GameView (no hijack or crash).
 var camp_model := Model.new()
 camp_model.state.gold = 1000000; camp_model.state.wood = 1000000; camp_model.state.materials.iron = 1000000
 game.render(camp_model.snapshot()); game._navigate("camp"); game.pages.camp.open_drawer("expansion"); await settle()
 var camp_space_actions: Array = []
 game.action_requested.connect(func(act: String, _id: String): camp_space_actions.append(act))
 game.management_window.gui_release_focus()
 game._handle_input(mk_key.call(KEY_SPACE), game.management_window); await settle()
 check(camp_space_actions.has("camp"),"pressing Space in Camp Main Hall triggers expansion safely via refs.camp_upgrade")
 # The sliding door blocks input while moving. Exercise the room after it has opened.
 game.pages.camp.open_drawer("visitors",true);await settle()
 var tea: Control = game.pages.camp.teahouse_stage
 var candidates: Array = tea.filtered_candidates()
 check(tea.is_visible_in_tree() and candidates.size()>=2,"tea house has two selectable candidates")
 if candidates.size()>=2:
  var first_cand: String = candidates[0].id
  await click_control(tea,MOUSE_BUTTON_LEFT,tea.candidate_hit_rect(first_cand).get_center())
  check(game.pages.camp.selected_candidate_id==first_cand,"clicking the standing candidate selects the correct visitor")
  game._handle_input(mk_key.call(KEY_D),game.management_window);await settle()
  check(game.pages.camp.active_drawer=="visitors" and game.pages.camp.selected_candidate_id==candidates[1].id,
   "D advances to the next visible candidate without changing rooms")
 # Codex borderless surface + Q/E volume & media shortcuts, Battle armed-retreat Esc disarm, Modal right-click close, and Settings handbook.
 game._navigate("codex"); await settle()
 var codex_card_sample: Button = game.codex_page.cards.values()[0] if not game.codex_page.cards.is_empty() else null
 var codex_paper_box: StyleBoxFlat = codex_card_sample.paper.get_theme_stylebox("panel") if codex_card_sample != null else null
 var codex_tab_box: StyleBoxFlat = game.codex_page.volume_buttons["monsters"].get_theme_stylebox("normal")
 check(codex_paper_box != null and codex_paper_box.border_width_left == 0 and codex_tab_box.border_width_left == 0,"codex cards and volume tabs use borderless washi depth without wireframe outer borders")
 var initial_vol: String = game.codex_page.active_volume
 game._handle_input(mk_key.call(KEY_E), game.management_window); await settle()
 check(game.codex_page.active_volume != initial_vol,"pressing E in codex gallery switches volumes cleanly")
 game._handle_input(mk_key.call(KEY_Q), game.management_window); await settle()
 check(game.codex_page.active_volume == initial_vol,"pressing Q in codex gallery switches back cleanly")
 game._navigate("expedition"); game.expedition.battle_running = true
 game.expedition.battle_layer._on_abort_pressed()
 var armed_before: bool = game.expedition.battle_layer._retreat_armed
 game._handle_input(mk_key.call(KEY_ESCAPE), game.management_window); await settle()
 check(armed_before and not game.expedition.battle_layer._retreat_armed and game.management_window.visible,"pressing Esc during armed retreat disarms retreat without closing the management window")
 var retreat_layer = game.expedition.battle_layer
 check(not retreat_layer.is_processing(), "battle retreat countdown sleeps when disarmed")
 retreat_layer.show()
 retreat_layer._on_abort_pressed()
 check(retreat_layer.is_processing(), "battle retreat countdown runs while confirmation is armed")
 check(retreat_layer._retreat_controls.visible, "real retreat controls appear")
 retreat_layer._retreat_controls.get_child(1).pressed.emit()
 check(not retreat_layer._retreat_armed, "cancel retreat button")
 retreat_layer._on_abort_pressed()
 retreat_layer._process(5.0)
 check(retreat_layer._retreat_armed, "retreat waits six seconds")
 retreat_layer._process(1.1)
 check(not retreat_layer.is_processing() and retreat_layer.abort_button.text == "撤退",
  "battle retreat times out and restores the button")
 retreat_layer._on_abort_pressed()
 game._navigate("codex")
 game._navigate("expedition")
 check(not retreat_layer.is_processing() and not retreat_layer._retreat_armed,
  "reopening expedition after navigation requires a fresh retreat confirmation")
 game.expedition.battle_running = false
 game.show_modal("测试提示", "右键快捷关闭校验", "知道了", Callable(), true); await settle()
 var modal_rc := InputEventMouseButton.new(); modal_rc.button_index = MOUSE_BUTTON_RIGHT; modal_rc.pressed = true
 game._handle_input(modal_rc, game.dialog_window); await settle()
 check(not game.modal.visible,"right-clicking dismisses an open confirmation modal cleanly")
 game._navigate("settings");game.pages.settings.select_section(3,true);await settle()
 var handbook: Control = game.pages.settings.controls_content
 var topics := handbook.get_node("HandbookTopics")
 var article := handbook.get_node("HandbookArticle") as Control
 var controls_topic: Button = topics.get_node("Topic_controls")
 check(article.is_visible_in_tree() and article.has_node("HandbookRoute/HandbookOpen"),"gameplay help opens on a route with a direct action")
 check(controls_topic.is_visible_in_tree() and not controls_topic.disabled and controls_topic.mouse_filter!=Control.MOUSE_FILTER_IGNORE,"controls topic is selectable from the handbook")
 await activate(controls_topic)
 var controls_grid: GridContainer = handbook.get_node("NavCard/Body/Grid")
 var actions := Bindings.PAGE_BY_ACTION.keys()
 actions.append(Bindings.TOGGLE_MUTE)
 var keys_match := controls_grid.get_child_count()==actions.size()
 for n in actions.size():
  var key := controls_grid.get_node_or_null("%d/Key"%n) as Label
  if key==null or key.text!=Bindings.display_label(actions[n]): keys_match=false
 check(controls_grid.is_visible_in_tree() and controls_topic.button_pressed and not article.visible and keys_match
  and controls_grid.get_node("7/Action").text=="图鉴","controls topic shows all active shortcuts including the codex binding")
 await activate(topics.get_node("Topic_battle"))
 check(article.is_visible_in_tree() and not controls_grid.is_visible_in_tree(),"switching topics restores the battle guide")
 # Residence craft refinement: centered lacquer seals, copy subtraction, header book seal, plaque hover/click floor cycle, hover stat-tile preview, toggle-close, and camp-cap redirect.
 var res_craft_model := Model.new()
 res_craft_model.state.camp = 15
 res_craft_model.state.gold = 50000
 game.render(res_craft_model.snapshot()); game._navigate("roster"); await settle()
 var craft_hall = game.pages.roster.hall_stage
 var plaque_font: Font = craft_hall.PLAQUE_FONT
 var plaque_chars_ok := plaque_font != null and plaque_font.resource_path == "res://assets/fonts/profiles/plaque.tres"
 for ch in "壹贰叁肆楼大堂雅阁望星轩":
  plaque_chars_ok = plaque_chars_ok and plaque_font.has_char(ch.unicode_at(0))
 check(plaque_chars_ok,"residence wall plaque uses bundled ZiKuTang KuangShan KaiShu profile covering all floor signboard glyphs")
 var plaque_center: Vector2 = craft_hall.wall_plaque_rect().get_center()
 var plaque_hover := InputEventMouseMotion.new(); plaque_hover.position = plaque_center
 craft_hall._gui_input(plaque_hover)
 check(craft_hall.hovered_plaque and craft_hall.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND,"hovering the residence top beam plaque activates floor-switch hover highlight and hand cursor")
 var plaque_click := InputEventMouseButton.new(); plaque_click.button_index = MOUSE_BUTTON_LEFT; plaque_click.pressed = true; plaque_click.position = plaque_center
 craft_hall._gui_input(plaque_click); await settle()
 check(craft_hall.current_floor == 1,"clicking the residence top beam plaque steps smoothly to the next floor")
 check(craft_hall.floor_info(1).is_owned_floor and craft_hall.floor_plaque_text(1) == "贰楼 雅阁" and craft_hall.actor_nameplate_rects().is_empty(),"unlocked 2F at Camp Lv.15 is a clean owned floor without unrecruited guest clutter")
 craft_hall.go_to_floor(0, false); await settle()
 game._select_hero("knight"); await settle()
 var rb = game.refs.roster_browser
 check(is_equal_approx(rb.drawer_panel.custom_minimum_size.x, 396.0) and game.talent_rows is HBoxContainer and rb.journal_view.content.has_node("SkillStrip") and not game.refs.hero_move.text.is_empty(),"residence drawer compacts to 396px single-shell with 3-col horizontal talent strip and recessed skill strip")
 check(game.refs.upgrade.icon == null and game.refs.forge.icon == null,"residence primary lacquer buttons omit stranded far-left icons for pure centered typography")
 check(game.talent_attempt.text.is_empty() and game.talent_attempt.tooltip_text.is_empty() and rb.identity_header.get_node_or_null("OpenHumanCodex") == null,"residence subtracts repeated fixed-talent noise and keeps codex navigation out of the drawer header")
 rb._set_action_hover_preview(0, true)
 var hp_lit: bool = rb.stat_rows[0].get_parent().self_modulate != Color.WHITE
 rb._set_action_hover_preview(0, false)
 check(hp_lit and rb.stat_rows[0].get_parent().self_modulate == Color.WHITE,"hovering the residence upgrade button softly highlights changing stat tiles and clears on exit")
 game._on_hall_character_clicked(game.selected_visual); await settle()
 check(not rb.is_drawer_open(),"clicking the already-selected standing hero cleanly toggles the residence drawer closed")
 # Camp-cap redirect: when a 1F hero hits the camp level cap, a single concise row leads straight to Camp Main Hall without duplicate prose.
 var cap_res_model := Model.new()
 cap_res_model.state.camp = 1
 cap_res_model.state.roster[0].level = Data.level_cap(1)
 game.render(cap_res_model.snapshot()); game._navigate("roster"); game._select_hero("knight"); await settle()
 check(game.refs.upgrade.disabled and rb.camp_cap_bar.visible and rb.camp_expand_link.visible and not game.refs.hero_reason.visible,"camp-capped hero deduplicates verbose prose into a single quiet camp-cap bar with direct expansion link")
 rb.camp_expand_link.pressed.emit(); await settle()
 check(game.active_page == "camp" and game.pages.camp.active_drawer == "expansion","clicking the camp-cap redirect glides straight into Camp Main Hall expansion")
 # Deep Residence bugfix regression: silent off-page idle, plaque right-click back, hover clear, closed-drawer D starts at slot 0, focus-safe Tab switch, and crisp unimplemented preview.
 var offpage_elapsed_before: float = craft_hall.elapsed
 craft_hall._process(0.05)
 check(is_equal_approx(craft_hall.elapsed, offpage_elapsed_before),"residence hall stage stays silent and skips _process work while hidden off-page")
 game.render(res_craft_model.snapshot()); game._navigate("roster"); await settle()
 craft_hall.go_to_floor(1, false); await settle()
 check(not craft_hall.hovered_plaque and craft_hall.hovered_stairs.is_empty() and craft_hall.hovered_prop.is_empty(),"switching floors cleanly clears stale plaque, stair and prop hover states")
 var plaque_rc := InputEventMouseButton.new(); plaque_rc.button_index = MOUSE_BUTTON_RIGHT; plaque_rc.pressed = true; plaque_rc.position = craft_hall.wall_plaque_rect().get_center()
 craft_hall._gui_input(plaque_rc); await settle()
 check(craft_hall.current_floor == 0,"right-clicking the top beam plaque steps back cleanly to the previous floor")
 rb.set_drawer_open(false, false); await settle()
 var floor0_vids: Array[String] = craft_hall.ordered_floor_visuals()
 var ev_d_first := InputEventKey.new(); ev_d_first.keycode = KEY_D; ev_d_first.pressed = true
 game._handle_input(ev_d_first, game.management_window); await settle()
 check(rb.is_drawer_open() and game.selected_visual == floor0_vids[0],"pressing D with closed drawer opens floor slot 0 without skipping the first hero")
 game.render(res_craft_model.snapshot()); await settle()
 rb._set_action_hover_preview(0, true)
 game.refs.upgrade.grab_focus()
 var ev_tab_focus := InputEventKey.new(); ev_tab_focus.keycode = KEY_TAB; ev_tab_focus.pressed = true
 game._handle_input(ev_tab_focus, game.management_window); await settle()
 check(rb.journal_tabs.current_tab == 1 and rb.stat_rows[0].get_parent().self_modulate == Color.WHITE,"pressing Tab while upgrade button holds focus switches to forge tab and clears archive hover tint")
 # Unimplemented hero preview drawer keeps crisp white header, single-line subtitle, no duplicate badge and no cost gap.
 var guest_vid := ""
 for vid in game.roster_cards:
  if not game.visual_members.has(str(vid)):
   guest_vid = str(vid)
   break
 game._select_visual(guest_vid, false); await settle()
 check(not guest_vid.is_empty() and game.refs.hero_portrait.modulate == Color.WHITE and not game.refs.hero_role.text.contains("\n") and not game.refs.member_status.visible and not rb.training_cost.visible,"unimplemented preview drawer keeps crisp header contrast, single-line subtitle, and zero duplicate badge or cost gap")
 # Unified LV language, minimalist level pill, chamfered icon dossier tabs, and talent meter metadata.
 game._select_hero("knight"); await settle()
 var knight_np: String = ""
 for np in craft_hall.compute_nameplate_layouts():
  if String(np.vid) == game.selected_visual:
   knight_np = String(np.text)
 check(rb.level_pill.visible and rb.journal_cap_label.get_parent() == rb.level_badge.get_parent() and rb.level_badge.text.begins_with("Lv ") and rb.level_badge.stamp.get_theme_font("font") != rb.level_badge.number.get_theme_font("font") and knight_np.contains("Lv ") and rb.journal_tabs.get_tab_icon(0) != null and rb.journal_tabs.get_tab_icon(1) != null and game.talent_rows.get_child(0).has_meta("talent_value"),"residence uses the shared serif level badge and retains physical hall tags, equips chamfered dossier tabs with icons, and binds calibrated talent meter metadata")
 # Residence tactile responsiveness, bugfixes & bespoke Foley audio contract regression:
 # 2) Clicking a hero's wooden nameplate selects that hero instead of closing the drawer.
 rb.set_drawer_open(false, false); await settle()
 var knight_vid_np: String = game.selected_visual
 var plate_rects: Dictionary = craft_hall.actor_nameplate_rects()
 var plate_pt: Vector2 = Rect2(plate_rects[knight_vid_np]).get_center()
 var plate_click := InputEventMouseButton.new(); plate_click.button_index = MOUSE_BUTTON_LEFT; plate_click.pressed = true; plate_click.position = plate_pt
 craft_hall._gui_input(plate_click); await settle()
 check(rb.is_drawer_open() and game.selected_visual == knight_vid_np,"clicking a standing hero's wooden nameplate selects that hero instead of triggering empty-space close")
 # 3) Press-on-down for owned upgrade/forge (zero release over-spend) vs release-protect for recruit; custom audio flags prevent double-fire.
 check(game.refs.upgrade.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS and game.refs.forge.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS and bool(game.refs.upgrade.get_meta("ui_custom_audio", false)) and bool(game.refs.forge.get_meta("ui_custom_audio", false)) and bool(rb.drawer_close_btn.get_meta("ui_custom_audio", false)),"owned residence upgrade/forge buttons use instant press-on-down and custom audio gating to prevent release over-spend and double sounds")
 var recruit_vid := ""
 for vid in game.visual_members:
  var mid: String = str(game.visual_members[vid])
  if not bool(res_craft_model.snapshot().members.get(mid, {}).get("owned", false)):
   recruit_vid = str(vid)
   break
 if not recruit_vid.is_empty():
  game._select_visual(recruit_vid, false); await settle()
  check(game.refs.upgrade.action_mode == BaseButton.ACTION_MODE_BUTTON_RELEASE,"unrecruited residence recruit button keeps release-confirm mode to guard against misclicks")
 # 4) Bespoke Residence audio routing (level_up, forge_anvil, stair_up/stair_down, hall_hover, prop Foley) + mute compliance + floor VFX cleanup.
 game._select_hero("knight"); await settle()
 game.ui_audio.clear_requested_log()
 res_craft_model.state.gold = 999999
 res_craft_model.state.materials["iron"] = 999
 game.render(res_craft_model.snapshot()); await settle()
 var lv_before_aud: int = int(res_craft_model.state.roster[0].level)
 res_craft_model.execute("upgrade", "knight")
 game.render(res_craft_model.snapshot()); await settle()
 var upgraded_aud_ok: bool = int(res_craft_model.state.roster[0].level) == lv_before_aud + 1 and game.ui_audio.last_requested_kind == "level_up"
 game.ui_audio.clear_requested_log()
 res_craft_model.execute("forge", "knight")
 game.render(res_craft_model.snapshot()); await settle()
 var forged_aud_ok: bool = game.ui_audio.last_requested_kind == "forge_anvil"
 check(upgraded_aud_ok and forged_aud_ok,"confirmed upgrade and forge emit distinct level_up and forge_anvil Foley audio without duplicate clicks")
 # Floor switch clears previous-floor celebrations/props and plays directional stair audio.
 craft_hall._hibachi_flare = 0.8
 game.ui_audio.clear_requested_log()
 craft_hall.go_to_floor(1, false); await settle()
 var up_clean: bool = not craft_hall.has_active_celebration() and craft_hall._particles.is_empty() and is_zero_approx(craft_hall._hibachi_flare) and game.ui_audio.last_requested_kind == "stair_up"
 game.ui_audio.clear_requested_log()
 craft_hall.go_to_floor(0, false); await settle()
 check(up_clean and game.ui_audio.last_requested_kind == "stair_down","changing residence floors clears stale celebrations/props and plays directional stair_up / stair_down footsteps")
 # Prop bespoke sounds + mute compliance.
 game.ui_audio.clear_requested_log()
 craft_hall._trigger_prop_interaction("katana")
 var katana_aud: String = game.ui_audio.last_requested_kind
 craft_hall._trigger_prop_interaction("hibachi")
 var hearth_aud: String = game.ui_audio.last_requested_kind
 craft_hall._trigger_prop_interaction("lantern_0")
 var lantern_aud: String = game.ui_audio.last_requested_kind
 game.ui_audio.set_enabled(false)
 game.ui_audio.clear_requested_log()
 craft_hall._trigger_prop_interaction("katana")
 var muted_ok: bool = game.ui_audio.last_requested_kind.is_empty()
 game.ui_audio.set_enabled(true)
 check(katana_aud == "blade_ring" and hearth_aud == "hearth_crackle" and lantern_aud == "lantern_sway" and muted_ok,"residence props trigger distinct Foley sounds and strictly obey the UI SFX mute switch")
 # 5) Single-hero floor A/D keeps drawer open with locked_thud + disabled Space gives locked_thud.
 var solo_model := Model.new()
 solo_model.state.camp = 1
 solo_model.state.roster = [solo_model.state.roster[0]]
 solo_model.state.roster[0].level = Data.level_cap(1)
 game.render(solo_model.snapshot()); game._navigate("roster"); game._select_hero("knight"); await settle()
 game.ui_audio.clear_requested_log()
 var ev_d_solo := InputEventKey.new(); ev_d_solo.keycode = KEY_D; ev_d_solo.pressed = true
 game._handle_input(ev_d_solo, game.management_window); await settle()
 var solo_stay_open: bool = rb.is_drawer_open() and game.ui_audio.last_requested_kind == "locked_thud"
 game.ui_audio.clear_requested_log()
 var ev_sp_blk := InputEventKey.new(); ev_sp_blk.keycode = KEY_SPACE; ev_sp_blk.pressed = true
 game._handle_input(ev_sp_blk, game.management_window); await settle()
 check(solo_stay_open and game.ui_audio.last_requested_kind == "locked_thud","single-hero floor A/D keeps drawer open with locked_thud, and pressing Space on a blocked action plays locked_thud")
 # 6) Hidden ManagementWindow stops _process ticks in both ResidenceHallStage and WeaponForgeArt.
 game.render(res_craft_model.snapshot()); game._navigate("roster"); game._select_hero("knight"); rb.set_growth_tab_silent(1); await settle()
 game.management_window.visible = false
 var hidden_stage_t: float = craft_hall.elapsed
 var hidden_forge_t: float = rb.weapon_forge._clock
 craft_hall._process(0.05)
 rb.weapon_forge._process(0.05)
 game.management_window.visible = true
 check(is_equal_approx(craft_hall.elapsed, hidden_stage_t) and is_equal_approx(rb.weapon_forge._clock, hidden_forge_t),"hiding ManagementWindow halts ResidenceHallStage and WeaponForgeArt _process redraws")
 # 7) Dock Forge shortcut recovers cleanly when an unrecruited 2F guest was previously selected.
 craft_hall.go_to_floor(1, false); await settle()
 game._select_visual(guest_vid, false); await settle()
 game._return_to_camp(); await settle()
 game._open_forge_from_dock(); await settle()
 check(game.active_page == "roster" and rb.is_drawer_open() and rb.journal_tabs.current_tab == 1 and bool(game.presentation.members.get(game.selected_hero, {}).get("owned", false)) and craft_hall.current_floor == 0,"dock forge shortcut auto-selects an owned member, syncs stage floor, and opens the 装备 tab cleanly")
 # 8) Drawer-clip hit-test guard: mouse positions behind the open right drawer cannot hover/click stage actors or stairs.
 var drawer_x: float = craft_hall._active_hall_width() + 24.0
 var behind_pt := Vector2(drawer_x, craft_hall.size.y * 0.72)
 var mv_behind := InputEventMouseMotion.new(); mv_behind.position = behind_pt
 craft_hall._gui_input(mv_behind); await settle()
 check(craft_hall._hit_test_actor(behind_pt).is_empty() and craft_hall._hit_test_stairs(behind_pt).is_empty() and craft_hall.hovered_visual.is_empty() and craft_hall.hovered_stairs.is_empty(),"coordinates behind the open right drawer never trigger hover or clicks on ResidenceHallStage actors or stairs")
 # 9) Celebration hop landing recovery + roster refresh preserves live reaction animation and valid lighting UV bounds.
 craft_hall.set_motion_enabled(true)
 craft_hall.play_level_up_effect(knight_vid_np, 9, "生命 +20")
 craft_hall._process(0.05)
 craft_hall._process(0.05)
 var hopped_mid: bool = float(craft_hall._actor_hop_y.get(knight_vid_np, 0.0)) < -1.0
 var k_node: Control = craft_hall._actor_for_visual(knight_vid_np)
 var reacting_before_refresh: String = String(k_node.action) if k_node != null else ""
 game.render(res_craft_model.snapshot()); await settle()
 var reacting_after_refresh: String = String(k_node.action) if k_node != null else ""
 for _step_i in range(12):
  craft_hall._process(0.05)
 var landed_clean: bool = is_zero_approx(float(craft_hall._actor_hop_y.get(knight_vid_np, 0.0)))
 var k_idx: int = craft_hall._actor_nodes.find(k_node)
 var uv_b: Vector4 = craft_hall._actor_materials[k_idx].get_shader_parameter("uv_bounds") if (k_idx >= 0 and k_idx < craft_hall._actor_materials.size()) else Vector4.ZERO
 check(hopped_mid and landed_clean and reacting_before_refresh == reacting_after_refresh and uv_b.z > 0.0 and uv_b.w > 0.0,"celebration hop lands cleanly without mid-air freeze, roster refresh preserves live reaction animations, and 2.5D lighting UV bounds stay valid")
 # 10) Empty unlocked 2F keyboard feedback + floor clamp emits floor_changed when camp drops.
 var empty2f_model := Model.new()
 empty2f_model.state.camp = 15
 empty2f_model.state.roster = [empty2f_model.state.roster[0], empty2f_model.state.roster[1]]
 craft_hall.show_unrecruited_guests = false
 game.render(empty2f_model.snapshot()); game._navigate("roster"); await settle()
 craft_hall.go_to_floor(1, false); await settle()
 game.ui_audio.clear_requested_log()
 var ev_d_empty := InputEventKey.new(); ev_d_empty.keycode = KEY_D; ev_d_empty.pressed = true
 game._handle_input(ev_d_empty, game.management_window); await settle()
 var empty2f_thud: bool = craft_hall.current_floor == 1 and craft_hall.ordered_floor_visuals().is_empty() and game.ui_audio.last_requested_kind == "locked_thud"
 var clamped_notified := [false]
 var clamp_cb := func(fi: int, _fc: int):
  if fi == 0:
   clamped_notified[0] = true
 craft_hall.floor_changed.connect(clamp_cb)
 empty2f_model.state.camp = 1
 game.render(empty2f_model.snapshot()); await settle()
 craft_hall.floor_changed.disconnect(clamp_cb)
 check(empty2f_thud and craft_hall.current_floor == 0 and bool(clamped_notified[0]),"empty unlocked 2F handles A/D with locked_thud, and dropping camp level clamps back to 1F while notifying floor_changed")
 # 11) Max-gear hides material shortage link + hidden ManagementWindow cancels hold-repeat auto-spend.
 var maxg_model := Model.new()
 maxg_model.state.camp = 20
 maxg_model.state.gold = 999999
 maxg_model.state.materials["iron"] = 0
 maxg_model.state.roster[0].gear = Data.MAX_GEAR
 game.render(maxg_model.snapshot()); game._navigate("roster"); game._select_hero("knight"); rb.set_growth_tab_silent(1); await settle()
 var maxg_link_hidden: bool = not rb.equipment_cost.visible
 rb.set_growth_tab_silent(0); await settle()
 rb._hold_btn = game.refs.upgrade
 rb._hold_wait = 0.01
 rb.set_process(true)
 game.management_window.visible = false
 rb._process(0.05)
 game.management_window.visible = true
 check(maxg_link_hidden and rb._hold_btn == null,"max-gear hero hides equipment costs, and hiding ManagementWindow immediately halts hold-repeat")
 # 12) Leaving Residence clears _roster_drawer_pinned so returning later opens the clean panoramic hall,
 #     and loading a higher-level save with drawer closed never triggers false celebration VFX/audio.
 game._navigate("camp"); await settle()
 game._navigate("roster"); await settle()
 var closed_on_return: bool = not rb.is_drawer_open()
 craft_hall._celebrations.clear()
 game.ui_audio.clear_requested_log()
 var jump_model := Model.new()
 jump_model.state.camp = 20
 jump_model.state.roster[0].level = 12
 game.render(jump_model.snapshot()); await settle()
 check(closed_on_return and not craft_hall.has_active_celebration() and game.ui_audio.last_requested_kind.is_empty(),"leaving Residence clears drawer pin, and loading a higher-level save never fires false celebration VFX or audio")
 # 13) WeaponForgeArt resets forge gleam across hero switches (even within same archetype) and suppresses empty Context gap.
 rb.weapon_forge.set_motion_enabled(true)
 rb.weapon_forge.present("Humans/Knight/Bulwark", "重卫", 1, 10, "铁锭")
 rb.weapon_forge.present("Humans/Knight/Bulwark", "重卫", 2, 10, "铁锭")
 var flashed_same: bool = rb.weapon_forge._forge_flash > 0.5
 rb.weapon_forge.present("Humans/Knight/Cavalry", "重骑", 5, 10, "铁锭")
 var cleared_on_switch: bool = is_zero_approx(rb.weapon_forge._forge_flash)
 var eq_ctx: Label = rb.equipment_scroll.get_child(0).get_node_or_null("Context")
 check(flashed_same and cleared_on_switch and (eq_ctx == null or not eq_ctx.visible),"WeaponForgeArt flashes only on single-step forging of the same hero, clears gleam on hero switch, and hides empty equipment Context spacer")
 # 14) ResidenceContract single-source-of-truth: all 16 Residence audio cues wired in UIAudio, stage state validates cleanly,
 #     bespoke drawer_open/drawer_close/incense_chime cues fire, and smooth hover spring + elastic hop curve work accurately.
 var ResContract := preload("res://scripts/contracts/residence_contract.gd")
 var all_cues_registered := true
 for cue in ResContract.VALID_SOUNDS:
  if not (cue in game.ui_audio.KNOWN_KINDS) or not game.ui_audio.RESIDENCE_VOLUME_DB.has(cue):
   all_cues_registered = false
 var stage_errs: Array[String] = ResContract.validate_stage_state(craft_hall.get_stage_state())
 game.ui_audio.clear_requested_log()
 craft_hall._trigger_prop_interaction("censer")
 var censer_cue: String = game.ui_audio.last_requested_kind
 game.ui_audio.clear_requested_log()
 game._on_hall_character_clicked(knight_vid_np); await settle()
 var open_cue: String = game.ui_audio.last_requested_kind
 game.ui_audio.clear_requested_log()
 game._on_hall_character_clicked(knight_vid_np); await settle()
 var close_cue: String = game.ui_audio.last_requested_kind
 var hop_dip: float = craft_hall._celebration_hop_y(0.025)
 var hop_peak: float = craft_hall._celebration_hop_y(0.20)
 var hop_end: float = craft_hall._celebration_hop_y(0.60)
 craft_hall.hovered_visual = knight_vid_np
 craft_hall.set_motion_enabled(true)
 craft_hall._actor_hover_t[knight_vid_np] = 0.0
 craft_hall._process(0.05)
 var spring_mid: float = float(craft_hall._actor_hover_t.get(knight_vid_np, 0.0))
 check(all_cues_registered and stage_errs.is_empty() and censer_cue == "incense_chime" and open_cue == "drawer_open" and close_cue == "drawer_close" and hop_dip > 0.0 and hop_peak < -8.0 and is_zero_approx(hop_end) and spring_mid > 0.1 and spring_mid < 0.9,"ResidenceContract validates all 16 audio cues and stage state, bespoke drawer_open/drawer_close/incense_chime cues fire, and hover spring + elastic hop curve behave cleanly")
 # 15) Circadian & weather in-place living rhythm: zero auto audio, dusk tea, night doze (0.48x speed + zzz) -> click wake,
 #     snow/rain gaze & hibachi ember, max 2 simultaneous frameless emotes, and reduced-motion clean reset.
 rb.set_drawer_open(false, false); await settle()
 craft_hall.set_motion_enabled(true)
 craft_hall.set_environment(Vector3(0.0, 0.0, 0.0), 0, 20, 0.5, 0.0, 0.0, 0.0)
 game.ui_audio.clear_requested_log()
 var life_vids: Array[String] = craft_hall.ordered_floor_visuals()
 var v0: String = life_vids[0] if life_vids.size() > 0 else knight_vid_np
 var v1: String = life_vids[1] if life_vids.size() > 1 else v0
 var day_chosen: String = craft_hall.trigger_life_beat(v0)
 var zero_auto_aud: bool = game.ui_audio.last_requested_kind.is_empty()
 craft_hall.set_environment(Vector3(0.0, 0.85, 0.0), 1, 20, 0.5, 0.0, 0.0, 0.0)
 craft_hall.trigger_life_beat(v0)
 var dusk_tea_ok: bool = craft_hall.get_actor_life_state(v0) == ResContract.LIFE_STATE_TEA
 craft_hall.set_environment(Vector3(0.92, 0.0, 0.0), 2, 20, 0.5, 0.0, 0.0, 0.0)
 craft_hall.trigger_life_beat(v0)
 var v0_node: Control = craft_hall._actor_for_visual(v0)
 var night_doze_ok: bool = craft_hall.get_actor_life_state(v0) == ResContract.LIFE_STATE_DOZE and v0_node != null and is_equal_approx(v0_node.actor.speed_scale, float(ResContract.MOTION.life_doze_speed_scale))
 var woke_ok: bool = craft_hall.wake_visual(v0, true) and craft_hall.get_actor_life_state(v0) == ResContract.LIFE_STATE_IDLE and is_equal_approx(v0_node.actor.speed_scale, 1.0)
 craft_hall.set_environment(Vector3(0.0, 0.0, 0.0), 3, 20, 0.5, 0.0, 0.85, 0.2)
 craft_hall.trigger_life_beat(v0)
 craft_hall.trigger_life_beat(v1)
 var snow_gaze_ok: bool = craft_hall.get_actor_life_state(v0) == ResContract.LIFE_STATE_GAZE and craft_hall.active_life_emote_count() <= int(ResContract.MOTION.life_max_emotes) and craft_hall.active_life_emote_count() >= 1
 var zero_auto_aud_all: bool = zero_auto_aud and game.ui_audio.last_requested_kind.is_empty()
 craft_hall.set_motion_enabled(false)
 var rm_life_ok: bool = craft_hall.active_life_emote_count() == 0 and craft_hall.get_actor_life_state(v0) == ResContract.LIFE_STATE_IDLE and craft_hall.trigger_life_beat(v0).is_empty()
 check(not day_chosen.is_empty() and dusk_tea_ok and night_doze_ok and woke_ok and snow_gaze_ok and zero_auto_aud_all and rm_life_ok,"circadian & weather living rhythm drives dusk tea, night doze/wake, and snow gaze with zero auto audio, <=2 emotes, and reduced-motion reset")
 game.free();await process_frame
 print("RESULT: %d checks, %d failures"%[checks,failures])
 quit(1 if failures else 0)
