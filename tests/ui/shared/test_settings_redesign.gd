extends SceneTree
## Actual Godot input against an isolated view/model. Never reads player saves.
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
var checks:=0
var failures:=0
var native:=DisplayServer.get_name()!="headless"
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
 checks+=1
 if value:print("PASS: "+message)
 else:failures+=1;push_error("FAIL: "+message)
func frame() -> void:
 for i in 8:await process_frame
func key(viewport: Viewport,code: int) -> void:
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=code;event.pressed=pressed
  if viewport is Window:event.window_id=viewport.get_window_id()
  viewport.push_input(event,true);await process_frame
 await frame()
func click(button: Control) -> void:
 check(button.is_visible_in_tree(),"input target is in the visible settings category")
 var ancestor:=button.get_parent()
 while ancestor!=null:
  if ancestor is ScrollContainer:ancestor.ensure_control_visible(button)
  ancestor=ancestor.get_parent()
 await frame()
 var at:=button.get_global_rect().get_center()
 if not native:
  button.grab_focus();await frame();await key(button.get_viewport(),KEY_SPACE);return
 if native:
  button.get_window().grab_focus();button.get_viewport().warp_mouse(at);await frame()
 for pressed in [true,false]:
  var event:=InputEventMouseButton.new();event.position=at;event.global_position=at
  event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed
  button.get_viewport().push_input(event,true);await process_frame
 await frame()
func click_folio_three_times(page: Control) -> void:
 var plate: Control = page.folio_plate
 var viewport := plate.get_viewport()
 var at: Vector2 = plate.get_global_transform() * plate._illustration_rect().get_center()
 if native:
  plate.get_window().grab_focus()
  viewport.warp_mouse(at)
  await frame()
 var was_open: bool = page.advanced_open
 for click_index in 3:
  for pressed in [true, false]:
   var event := InputEventMouseButton.new()
   event.position = at
   event.global_position = at
   event.button_index = MOUSE_BUTTON_LEFT
   event.pressed = pressed
   if viewport is Window:
    event.window_id = viewport.get_window_id()
   viewport.push_input(event, true)
   await process_frame
  if click_index < 2:
   check(page.advanced_open == was_open, "the illustration requires three clicks")
 await frame()
 check(page.advanced_open != was_open, "the third illustration click toggles developer mode")

func check_camp_time(game: Control, prefs: Array) -> void:
 var slider: HSlider=game.refs.camp_time
 var viewport:=slider.get_viewport()
 var start:=slider.get_global_rect().get_center()
 var end:=Vector2(slider.get_global_rect().end.x-1,start.y)
 if native:
  slider.get_window().grab_focus()
  viewport.warp_mouse(start)
  await frame()
 var initial:=prefs.size()
 var press:=InputEventMouseButton.new()
 press.position=start;press.button_index=MOUSE_BUTTON_LEFT;press.pressed=true
 viewport.push_input(press,true)
 if native:
  viewport.warp_mouse(end)
  await process_frame
 var drag:=InputEventMouseMotion.new()
 drag.position=end;drag.relative=end-start;drag.button_mask=MOUSE_BUTTON_MASK_LEFT
 viewport.push_input(drag,true)
 await frame()
 check(slider.value==1439 and game.refs.camp_time_label.text=="23:59" and game.camp_dock.daylight.x>.99 and prefs.size()==initial,"drag previews midnight lighting and time without writing preferences")
 var expected: float = preload("res://scripts/views/camp/atmosphere/camp_calendar.gd").temperature_at(game.camp_dock.conditions.season, 1439, game.camp_dock.conditions.day, game.camp_dock.conditions.weather, game.camp_dock.wind)
 check(is_equal_approx(game.camp_dock.temperature, expected) and game.pages.settings.almanac.get_node("Summary/Report/DateTime").text.contains("%.1f °C" % expected), "time preview updates the seasonal temperature displayed in the almanac")
 var release:=InputEventMouseButton.new()
 release.position=end;release.button_index=MOUSE_BUTTON_LEFT
 viewport.push_input(release,true)
 await frame()
 check(prefs.size()==initial+1 and game.camp_dock.preview_minute==-1,"releasing the slider resumes the clock and saves one preference change")
 slider.grab_focus()
 await key(viewport,KEY_HOME)
 await key(viewport,KEY_RIGHT)
 check(slider.value>=1 and slider.value<=3 and game.camp_dock.daylight.x>.98,"arrow key advances the selected minute after midnight")
 var store:=preload("res://scripts/services/preferences_store.gd").new("user://camp-clock-test-%d.cfg"%OS.get_process_id())
 check(store.write(game.get_preferences())==OK,"camp clock offset writes to the isolated preferences file")
 var restored:=store.read()
 DirAccess.remove_absolute(ProjectSettings.globalize_path(store.path))
 game.apply_preferences(restored)
 check(restored.has("camp_clock_offset") and game.camp_dock.daylight.x>.98,"reloading preferences preserves the chosen night phase")
 # Advancing the epoch offset by half a cycle simulates ten minutes away.
 restored.camp_clock_offset+=600
 game.apply_preferences(restored)
 check(game.camp_dock.daylight.x<.02,"ten real minutes after the selected night phase the camp reaches daylight")

func check_welcome(game: Control) -> void:
 var intents: Array[String]=[]
 var mounted: bool=game.pages.has("pvp")
 var remember: Array[bool]=[]
 var record:=func(k: String,args: Dictionary):
  intents.append(k)
  if k in ["login","register"]:
   remember.append(args.remember)
 game.online_requested.connect(record)
 GameModalController.show_welcome(game)
 await frame()
 var form=game.modal.find_child("WelcomeAccount",true,false)
 check(game.modal.visible and form!=null and form._password.secret,"first launch shows a masked account form")
 check(form._remember.is_visible_in_tree() and form._remember.button_pressed,"automatic login defaults on and can be turned off")
 check(form.size.y<=game.refs.modal_scroll.size.y and form.size.x<=game.refs.modal_scroll.size.x,"the welcome form fits inside the dialog")
 check(game.pages.has("pvp")==mounted and (not mounted or game.pages.pvp.race==null),"the welcome form does not create the race lobby")
 form.identifier.text="legacy_name"
 form._password.text="test-password"
 form._register.pressed.emit()
 check(intents==["welcome"] and not form._notice.text.is_empty(),"registration needs an email")
 form._login.pressed.emit()
 check(intents.back()=="login" and form._password.text.is_empty(),"old usernames can still log in")
 form._remember.button_pressed=false
 form.identifier.text="player+game@example.org"
 form._password.text="test-password"
 form._register.pressed.emit()
 check(intents.back()=="register" and form._password.text.is_empty(),"email registration clears the password")
 check(remember==[true,false],"login and registration honor the remember option")
 game.online_updated.emit({"user":"P-12345678","revision":1,"stamp":1234,"message":""})
 check(form._resume.visible and game.modal.visible and intents.back()=="register","cloud download requires an explicit choice")
 game._close_modal()
 check(game.modal.visible and intents.back()=="register","closing cannot implicitly select local progress")
 form._resume.pressed.emit()
 check(intents.back()=="restore_welcome","the selected cloud revision can be requested")
 game.online_updated.emit({"user":"P-12345678","revision":1,"stamp":1234,"message":"busy_wait"})
 check(game.refs.modal_ok.disabled,"cannot switch to local progress during download")
 game.online_updated.emit({"user":"P-12345678","revision":1,"stamp":1234,"message":"loaded"})
 check(not game.modal.visible and intents.back()=="finish_welcome","successful restore dismisses the welcome form")
 GameModalController.show_welcome(game)
 game._close_modal()
 check(game.modal.visible and intents.back()=="welcome","closing cannot bypass account setup")
 game.refs.modal_ok.pressed.emit()
 check(game.modal.visible and intents.back()=="welcome","first launch can exit but cannot enter without an account")
 game.online_updated.emit({"user":"P-12345678","revision":-1,"stamp":0,"message":""})
 check(game.modal.visible and intents.back()=="welcome","wait for the cloud lookup")
 game.online_updated.emit({"user":"P-12345678","revision":0,"stamp":0,"message":""})
 check(not game.modal.visible and intents.back()=="finish_welcome","new account enters without another confirmation")
 GameModalController.show_welcome(game)
 game.online_updated.emit({"user":"P-12345678","revision":2,"stamp":1234,"message":""})
 game.refs.modal_ok.pressed.emit()
 check(not game.modal.visible and intents.back()=="finish_welcome","existing accounts can explicitly keep local progress")
 game.online_requested.disconnect(record)

func run() -> void:
 var preview:=preload("res://scenes/ui/pages/settings_page.tscn").instantiate()
 check(preview.seasonal_mode==null,"unmounted settings previews create no detached seasonal selector")
 check(preview.account==null,"unmounted settings previews create no detached account form")
 preview.free()
 var game:=Game.instantiate();root.add_child(game)
 var model:=Model.new();model.state.camp=8
 var before:=model.export_state()
 var prefs: Array=[];var commands: Array=[]
 game.preferences_changed.connect(func(value):prefs.append(value.duplicate(true)))
 game.save_requested.connect(func():commands.append("save"))
 game.new_game_requested.connect(func():commands.append("new"))
 game.restore_requested.connect(func():commands.append("restore"))
 game.quit_requested.connect(func():commands.append("quit"))
 game.economy_test_requested.connect(func(value):commands.append("economy:"+str(value)))
 game.economy_repair_requested.connect(func():commands.append("repair"))
 game.render(model.snapshot())
 await check_welcome(game)
 check(commands==["quit"],"exit on the welcome screen requests a clean quit")
 commands.clear()
 game._navigate("settings")
 var settings=game.pages.settings
 if OS.has_feature("editor"):
  check(not settings.nav_body.has_node("UpdateBox") and settings.nav_body.get_node("Version").text==GameText.settings_ui("settings_page.update.development"),"source settings identify local development without release controls")
 settings.nav_buttons[settings.ACCOUNT_SECTION].pressed.emit()
 await frame()
 var account=settings.account
 check(game.active_page=="settings" and account.is_visible_in_tree() and account._password.secret,"account belongs to settings")
 check(not game.pages.has("pvp") or game.pages.pvp.race==null,"opening settings does not construct the race panel")
 game.online_updated.emit({"user":"","revision":-1,"stamp":0,"message":"auto_login","cloud":true,"restoring":true})
 check(account._logout.visible and not account._logout.disabled and not account._login.visible and not account._upload.visible,"pending auto-login can be cancelled without exposing sync controls")
 game.online_updated.emit({"user":"","cached_user":"P-12345678","revision":-1,"stamp":0,"message":"network","cloud":true})
 check(account._logout.visible and account._refresh.visible and not account._download.visible,"offline login can be retried or forgotten")
 game.online_updated.emit({"user":"P-12345678","revision":2,"stamp":1234,"message":"","cloud":true,"linked":true,"away":false})
 check(account._download.is_visible_in_tree() and account._upload.visible and account._logout.visible and not account.identifier.visible,"cloud and logout controls are available here after login")
 game.online_updated.emit({"user":"","revision":-1,"stamp":0,"message":"signed_out","cloud":true,"linked":false,"away":false})
 check(account._login.visible and account._remember.visible and not account._upload.visible and not account._download.visible,"logout restores the login form")
 account._password.text="test-password"
 settings.select_section(0,true)
 check(account._password.text.is_empty(),"leaving the account page clears the password")
 await check_race_flow(game,account)
 game._navigate("settings")
 settings.select_section(0,true)
 game.management_window.size=Vector2i(1920,1080);await frame()
 var page=game.pages.settings
 check(page.selected_section==0 and page.sections[0].visible and not page.sections[4].visible,"ordinary settings open first, developer controls stay out of the initial screen")
 check(not page.nav_buttons[4].visible and not page.advanced_open,"developer navigation stays folded until advanced options are requested")
 for button: Button in [game.refs.fps_60, game.refs.fps_30]:
  check(game.refs.ui_scale.get_theme_font_size("font_size") == button.get_theme_font_size("font_size"), "camp size and frame rate use the same caption size")
 var previous_bindings := InputActions.export_overrides()
 InputActions.rebind(InputActions.NAV_TAB_NEXT, [KEY_J])
 await key(game.management_window, KEY_E)
 check(page.selected_section==0, "old tab key stops working after rebinding")
 await key(game.management_window, KEY_J)
 check(page.selected_section==1, "management window routes rebound tab key to settings")
 InputActions.apply_overrides(previous_bindings)
 var layer = game.expedition.battle_layer
 check(not layer.tug_of_war_bar.is_processing() and not layer.settle_sparks.is_processing(), "hidden expedition HUD and victory backdrop sleep on the settings page")
 await click(page.nav_buttons[1])
 check(page.almanac.is_visible_in_tree() and not page.editor.visible and page.displayed_date==game.camp_dock.conditions.date,"daily date, season and weather are available without developer mode")
 check(game.refs.thunder.is_visible_in_tree() and game.refs.thunder.button_pressed, "thunder defaults to enabled in the ordinary almanac")
 await click(game.refs.thunder)
 check(not game.camp_dock.thunder_enabled and not prefs[-1].thunder_enabled, "the ordinary thunder switch applies and saves immediately")
 await click_folio_three_times(page)
 check(page.nav_buttons[4].visible and page.advanced_open,"advanced options reveal the real developer navigation")
 check(not game.refs.has("window_title") and game.active_page=="settings","settings use the headerless management window")
 page.date_input.text="1-5-01"
 await click(page.editor.get_node("DateRow/Apply"))
 check(page.editor.get_node("Error").visible,"invalid calendar dates give inline feedback")
 page.date_input.text="1-4-30"
 await click(page.editor.get_node("DateRow/Apply"))
 check(page.displayed_date=="1-4-30" and game.camp_dock.conditions.season==3,"applying Year 1 Winter Day 30 updates the automatic season")
 page.season_options.select(2);page.season_options.item_selected.emit(2)
 page.weather_options.select(5);page.weather_options.item_selected.emit(5)
 check(game.camp_dock.conditions.season==1 and game.camp_dock.conditions.weather==4,"developers can independently override the season and weather")
 var added_weather:=["雷阵雨","大雨","中雨","冰雹","飓风","闪电","大雪","阴天"]
 for index in added_weather.size():
  var option:=index+6
  page.weather_options.select(option);page.weather_options.item_selected.emit(option)
  check(page.weather_options.get_item_text(option)==added_weather[index] and game.camp_dock.conditions.weather==option-1 and page.almanac.get_node("Summary/Report/Conditions").text.contains(added_weather[index]),"manual forecast is shown in the almanac: "+added_weather[index])
 var overrides: Dictionary = game.camp_dock.calendar.overrides
 page.direction_options.select(1)
 page.direction_options.item_selected.emit(1)
 page.amount_rows.wind.get_node("Slider").value = 85
 page.amount_rows.rain.get_node("Slider").value = 40
 page.amount_rows.snow.get_node("Slider").value = 70
 check(is_equal_approx(game.camp_dock.wind, -0.85) and game.camp_dock.weather.target_rates.is_equal_approx(Vector2(1.06, 1.82)), "three independent sliders allow mixed precipitation with a leftward wind")
 page.direction_options.select(2)
 page.direction_options.item_selected.emit(2)
 check(is_equal_approx(game.camp_dock.wind, 0.85) and overrides.rain == 40 and overrides.snow == 70, "reversing wind preserves strength and both precipitation settings")
 game.apply_preferences(game.get_preferences())
 check(overrides.size() == 4 and page.amount_rows.snow.get_node("Slider").value == 70, "independent atmosphere overrides survive reopening preferences")
 await click(page.amount_rows.rain.get_node("Auto"))
 check(not overrides.has("rain") and overrides.snow == 70 and game.camp_dock.weather.target_rates.x == 0.0, "resetting rain alone follows the selected dry forecast")
 await click(page.amount_rows.rain.get_node("Auto"))
 check(overrides.get("rain", -1) == 0, "automatic rain at zero can be pinned without moving the slider")
 var temperature_row: HBoxContainer = page.amount_rows.temperature
 var temperature_slider: HSlider = temperature_row.get_node("Slider")
 temperature_slider.value = -1
 check(game.camp_dock.temperature == -1 and overrides.get("temperature") == -1, "minus one degree is a real temperature override")
 temperature_slider.value = 0
 check(game.camp_dock.weather.temperature_at(0) == 0, "zero degrees is distinct from automatic temperature")
 temperature_slider.value = -15
 game.apply_preferences(game.get_preferences())
 check(overrides.get("temperature") == -15 and temperature_slider.value == -15 and not game.refs.thunder.button_pressed, "a subzero override and the thunder preference survive reload")
 temperature_slider.drag_started.emit()
 temperature_slider.value = 30
 check(game.camp_dock.temperature == 30 and game.camp_dock.weather.temperature_at(0) == 30, "dragging previews heat in the surface simulation")
 temperature_slider.drag_ended.emit(true)
 await click(temperature_row.get_node("Auto"))
 check(not overrides.has("temperature") and game.camp_dock.temperature > 0 and is_nan(game.camp_dock.weather.held_temperature), "automatic temperature resumes the current summer day")
 page.reveal_control(game.refs.camp_time)
 await frame()
 await check_camp_time(game,prefs)
 check(page.advanced_open and page.weather_options.selected==13 and page.season_options.selected==2,"developer mode and climate choices survive reloading preferences")
 await click_folio_three_times(page)
 check(not game.camp_dock.thunder_enabled, "exiting developer mode preserves the ordinary thunder preference")
 check(not page.editor.visible and overrides.is_empty() and game.camp_dock.calendar.weather_override==-1 and game.camp_dock.calendar.origin==0 and game.camp_dock.conditions.season==0,"leaving developer mode hides editing, clears date preview origin, and resumes the natural calendar season and daily weather")
 await click_folio_three_times(page)
 await click(page.nav_buttons[0])
 var initial:=prefs.size()
 await click(game.refs.pinned)
 check(game.window_mode.pinned and prefs.size()==initial+1 and prefs[-1].pinned,"pin toggle applies and emits one preference update")
 initial=prefs.size();await click(game.refs.motion)
 check(game.refs.motion.button_pressed and not game.refs.hero_portrait.motion_enabled and prefs.size()==initial+1,"reduced-motion toggle applies to the actual scene with one preference update")
 if native:
  await click(game.refs.ui_scale)
  var popup: PopupMenu=game.refs.ui_scale.get_popup()
  check(popup.visible,"native camp-size menu opens")
  popup.hide()
 # Use the existing OptionButton selection signal for both renderers. Native
 # popup opening is checked above; do not claim OS menu-item input coverage.
 game.refs.ui_scale.select(2);game.refs.ui_scale.item_selected.emit(2);await frame()
 check(is_equal_approx(game.window_mode.ui_scale,.7) and game.refs.ui_scale.selected==2 and is_equal_approx(game.get_preferences().dock_scale,.7),"camp-size selection applies the supported size and matches saved preferences")
 var dock: Window=game.window_mode.dock
 var showcase: Window=game.window_mode.showcase
 var showcase_was_visible:=showcase.visible
 showcase.hide()
 game.window_mode.signatures.erase(showcase)
 game.window_mode.tick(0.6)
 check(not showcase.visible and not game.window_mode.signatures.has(showcase),"hidden showcase skips periodic native layout")
 game.window_mode.sync_showcase()
 var showcase_rect:=Rect2i(showcase.position,showcase.size)
 showcase.position+=Vector2i(12,8)
 game.window_mode.sync_showcase()
 check(Rect2i(showcase.position,showcase.size)==showcase_rect,"opening showcase recenters a displaced native window")
 showcase.visible=showcase_was_visible
 var intended_dock:=Rect2i(dock.position,dock.size)
 dock.size=Vector2i(202,64)
 game.window_mode.tick(0.6)
 check(dock.size==intended_dock.size and dock.position==intended_dock.position and is_equal_approx(game.window_mode.ui_scale,.7),"delayed boot resize recovers the scaled camp at the monitor bottom")
 await click(game.refs.reset_windows)
 check(game.window_mode.dock_anchored and game.window_mode.management_layouts.is_empty(),"layout reset still reaches WindowMode")
 game.management_window.size=Vector2i(1120,700);await frame()
 for window_size in [Vector2i(1120,700)]:
  game.management_window.size=window_size;await frame()
  check(not page.compact and not page.vertical,"settings use the single standard horizontal 1120x700 layout")
  for i in range(page.sections.size()):
   await click(page.nav_buttons[i])
   check(page.selected_section==i and page.sections[i].visible and page.sections.filter(func(section):return section.visible).size()==1 and page.nav_buttons[i].button_pressed and page.nav_buttons.filter(func(button):return button.button_pressed).size()==1,"category navigation reveals exactly one settings page: %d"%i)
   var viewport: Rect2=game.management_window.get_visible_rect()
   var fit:=true
   for button in page.nav_buttons:fit=fit and viewport.encloses(button.get_global_rect()) and button.size.y>=32
   check(fit and viewport.encloses(page.sections[i].get_global_rect()) and page.sections[i].get_h_scroll_bar().max_value <= page.sections[i].get_h_scroll_bar().page,"navigation and active scroll area fit at %s / category %d"%[window_size,i])
 await click(page.nav_buttons[0]);await click(game.refs.motion)
 check(not game.refs.motion.button_pressed and game.refs.hero_portrait.motion_enabled,"standard viewport keeps the motion switch operable")
 check(game.refs.motion.text=="已关闭","motion switch includes an explicit readable off state")
 await click(page.nav_buttons[2])
 var small_save: Button=page.sections[2].get_node("Content/SaveActions/EmitSaveButton")
 await click(small_save)
 check(commands.count("save")==1 and page.sections[2].get_global_rect().encloses(small_save.get_global_rect()),"standard viewport keeps the real save operation visible and reachable")
 commands.clear()
 game.management_window.size=Vector2i(1120,700);await frame()
 await click(page.nav_buttons[2])
 var progress=page.sections[2]
 var save: Button=progress.get_node("Content/SaveActions/EmitSaveButton")
 await click(save)
 check(commands.count("save")==1,"save command fires once from the new archive page")
 game.set_save_status("保存失败：隔离验证",true)
 check(game.refs.settings_save.text.contains("保存失败") and game.refs.settings_save.get_theme_color("font_color")==UI.ORANGE,"save failure remains visible in the new status area")
 game.set_save_status("已保存 12:34",false)
 check(game.refs.settings_save.text.contains("12:34"),"archive status shows actual save feedback")
 check(game.restore_button.disabled and not game.restore_hint.text.is_empty(),"missing backup has a clear disabled state and description")
 game.restore_available=true;game._present_page("settings");await frame()
 check(not game.restore_button.disabled and page.selected_section==2,"backup availability refresh preserves the selected category")
 await click(game.restore_button)
 check(game.modal.visible and commands.count("restore")==0,"restore opens the existing confirmation without mutating progress")
 await click(game.refs.modal_cancel)
 check(commands.count("restore")==0,"cancel restore keeps progress intact")
 await click(game.restore_button);await click(game.refs.modal_ok)
 check(commands.count("restore")==1,"confirmed restore emits one original restore command")
 await click(game.reset_button)
 check(game.modal.visible and commands.count("new")==0,"the single new-journey entry still requires the existing confirmation")
 await click(game.refs.modal_cancel)
 check(commands.count("new")==0,"cancel new journey never requests a reset")
 await click(game.reset_button);await click(game.refs.modal_ok)
 check(commands.count("new")==1 and game.refs.reset_progress==game.reset_button,"one confirmed new-journey operation emits exactly one command")
 await click(page.nav_buttons[4])
 await click(game.economy_button)
 check(commands.count("economy:true")==1,"developer economic test retains its original intent signal")
 var projection:=model.snapshot();projection.economy.test_mode=true
 game.render(projection)
 check(game.economy_button.text.contains("开启") and game.economy_repair_button.disabled and page.selected_section==4 and game.refs.settings_save.text.contains("暂停保存"),"incoming economic state updates the page without changing category")
 projection.economy.test_mode=false;projection.economy.pollution=true
 game.render(projection);await frame();await click(game.economy_repair_button)
 check(commands.count("repair")==1,"cleanup command remains available only for the supplied polluted state")
 page.reveal_control(save);await frame()
 check(page.selected_section==2 and save.is_visible_in_tree(),"settings deep links reveal the correct real category")
 await click(progress.get_node("Content/SaveActions/RequestQuitButton"))
 check(commands.count("quit")==1,"save-and-exit still requests the original controller flow")
 # --- v4/v5 Functional Settings Checks (Audio, Bell Mute, Ambient Audio, Segmented FPS, Dock Pin, Climate Reset, Defaults Reset, Save Export/Import) ---
 await click(page.nav_buttons[0])
 await click(game.refs.dock_pinned)
 check(not game.window_mode.dock_pinned and not game.get_preferences().dock_pinned,"dock pin toggle independently updates WindowMode and preferences")
 await click(game.refs.fps_30)
 check(game.fps_cap==30 and Engine.max_fps==30 and int(game.get_preferences().fps_cap)==30 and game.refs.fps_30.button_pressed and not game.refs.fps_60.button_pressed,"30 FPS power-saving segment applies to Engine.max_fps and persists")
 game.refs.master_volume.value=65;await frame()
 var master_bus:=AudioServer.get_bus_index(&"Master")
 check(game.master_volume==65 and game.refs.master_volume_label.text=="65%" and (master_bus<0 or not AudioServer.is_bus_mute(master_bus)),"master volume 65% unmutes Master bus and updates readout")
 await click(game.refs.volume_mute)
 check(game.master_volume==0 and game.refs.master_volume_label.text=="静音" and (master_bus<0 or AudioServer.is_bus_mute(master_bus)),"clicking bronze bell one-click mutes Master bus and labels静音")
 await click(game.refs.volume_mute)
 check(game.master_volume==65 and game.refs.master_volume_label.text=="65%" and (master_bus<0 or not AudioServer.is_bus_mute(master_bus)),"clicking muted bronze bell restores previous non-zero volume")
 await click(game.refs.ui_sfx)
 check(not game.ui_sfx_enabled and not game.ui_audio.enabled and not game.get_preferences().ui_sfx_enabled,"UI SFX toggle disables UIAudio and persists")
 await click(game.refs.ambient_audio)
 check(not game.camp_dock.ambient_audio_enabled and not game.get_preferences().ambient_audio_enabled,"ambient audio toggle disables CampAmbientAudio and persists")
 game.refs.bgm_volume.value=42
 await click(game.refs.battle_audio)
 check(game.refs.bgm_volume_label.text=="42%" and game.get_preferences().bgm_volume==42,"music slider controls the persisted BGM mix")
 await click(game.refs.bgm_mute)
 check(game.refs.bgm_volume_label.text=="静音" and game.get_preferences().bgm_volume==0,"clicking music note one-click mutes BGM and labels 静音")
 await click(game.refs.bgm_mute)
 check(game.refs.bgm_volume_label.text=="42%" and game.get_preferences().bgm_volume==42,"clicking muted music note restores previous non-zero BGM volume")
 check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")) and not game.get_preferences().battle_audio_enabled,"battle switch controls SFX independently")
 var v4_prefs_path:="user://test_settings_v4_prefs_%d.cfg"%Time.get_ticks_usec()
 var v4_store:=preload("res://scripts/services/preferences_store.gd").new(v4_prefs_path)
 var v4_payload: Dictionary=game.get_preferences()
 v4_payload["unknown_injected_key"]="drop_me"
 check(v4_store.write(v4_payload)==OK,"PreferencesStore writes new v4/v5 audio/fps/dock_pinned keys")
 var reloaded_v4: Dictionary=v4_store.read()
 check(reloaded_v4.get("dock_pinned")==false and int(reloaded_v4.get("fps_cap",0))==30 and int(reloaded_v4.get("master_volume",-1))==65 and reloaded_v4.get("ui_sfx_enabled")==false and reloaded_v4.get("ambient_audio_enabled")==false and not reloaded_v4.has("unknown_injected_key"),"PreferencesStore reloads whitelisted keys and drops unknown keys")
 check(reloaded_v4.bgm_volume==42 and not reloaded_v4.battle_audio_enabled,"music volume and battle switch round-trip through PreferencesStore")
 var raw_cfg:=ConfigFile.new()
 check(raw_cfg.load(v4_prefs_path)==OK and not raw_cfg.has_section_key("display","unknown_injected_key") and int(v4_store.defaults().get("fps_cap",0))==60,"PreferencesStore enforces DISPLAY_KEYS whitelist on write and exposes defaults()")
 DirAccess.remove_absolute(v4_prefs_path)
 await click(page.nav_buttons[1])
 page.climate_chosen.emit(2,5)
 page.atmosphere_chosen.emit("wind",80)
 await frame()
 await click(game.refs.reset_climate_auto)
 check(game.camp_dock.calendar.season_override==-1 and game.camp_dock.calendar.weather_override==-1 and game.camp_dock.calendar.overrides.is_empty(),"climate reset-all-auto restores season, weather and atmosphere overrides")
 await click(page.nav_buttons[0])
 await click(game.refs.reset_defaults)
 check(game.fps_cap==60 and game.refs.fps_60.button_pressed and game.master_volume==100 and game.ui_sfx_enabled and game.camp_dock.ambient_audio_enabled and game.window_mode.dock_pinned and not game.window_mode.pinned and not game.refs.motion.button_pressed and is_equal_approx(game.window_mode.ui_scale,0.0),"reset defaults restores display, fps, dock pin, ambient and UI audio preferences")
 check(game.refs.bgm_volume.value==100 and game.refs.battle_audio.button_pressed,"reset restores music and battle controls")
 await click(page.nav_buttons[2])
 check(game.refs.archive_meta.text.contains("营火 Lv ") and game.refs.archive_meta.text.contains("旅团"),"archive summary strip renders live camp and party overview")
 var save_dir:="user://test_settings_v4_save_%d"%Time.get_ticks_usec()
 DirAccess.make_dir_recursive_absolute(save_dir)
 var save_store:=preload("res://scripts/services/save_store.gd").new(save_dir.path_join("main.json"))
 var export_path:=save_dir.path_join("exported.json")
 var bad_path:=save_dir.path_join("corrupt.json")
 var future_path:=save_dir.path_join("future.json")
 var base_state:=model.export_state()
 save_store.write(base_state)
 check(save_store.export_to_file(base_state,export_path)==OK and FileAccess.file_exists(export_path),"SaveStore exports validated JSON archive to chosen path")
 var bf:=FileAccess.open(bad_path,FileAccess.WRITE);bf.store_string("{not valid json");bf.close()
 var bad_res:=save_store.import_from_file(bad_path,base_state)
 check(not bool(bad_res.ok),"SaveStore rejects corrupt JSON import without touching current state")
 var ff:=FileAccess.open(future_path,FileAccess.WRITE);ff.store_string(JSON.stringify({"version":999}));ff.close()
 var fut_res:=save_store.import_from_file(future_path,base_state)
 check(not bool(fut_res.ok) and String(fut_res.reason).contains("更新版本"),"SaveStore rejects newer-version archive cleanly")
 var modified_state:=base_state.duplicate(true);modified_state.gold=int(base_state.gold)+777
 save_store.export_to_file(modified_state,export_path)
 var ok_res:=save_store.import_from_file(export_path,base_state)
 var bk_info:=save_store.latest_reset_backup_info()
 check(bool(ok_res.ok) and int(ok_res.state.gold)==int(base_state.gold)+777 and int(bk_info.get("unix",0))>0,"SaveStore imports valid JSON and preserves pre-import backup with timestamp")
 # Simulate a restart with a much smaller process uptime in the later minute.
 var old_backup := save_store.path + ".before-reset-2100000000-7200000000.json"
 var new_backup := save_store.path + ".before-reset-2100000060-1.json"
 DirAccess.copy_absolute(String(bk_info.path),old_backup)
 DirAccess.copy_absolute(export_path,new_backup)
 var restored := save_store.restore_latest()
 check(restored.get("file")==new_backup and int(restored.state.gold)==int(modified_state.gold),"restore chooses the later wall-clock second across process restarts")
 var tied_backup := save_store.path + ".before-reset-2100000060-10.json"
 DirAccess.copy_absolute(old_backup,tied_backup)
 check(save_store.latest_reset_backup()==tied_backup,"same-second backups compare numeric sequence")
 DirAccess.copy_absolute(future_path,save_store.path)
 save_store.read()
 var protected_bytes := FileAccess.get_file_as_bytes(save_store.path)
 var protected_ok := not save_store.writable
 for internal in [save_store.path, save_store.path+".bak", save_store.path+".bak.tmp", save_store.path+".tmp", save_store.path+".damaged", tied_backup]:
  var target := ProjectSettings.globalize_path(str(internal))
  protected_ok = save_store.export_to_file(base_state,target)==ERR_UNAUTHORIZED and protected_ok
 check(protected_ok and FileAccess.get_file_as_bytes(save_store.path)==protected_bytes,"export rejects primary and internal paths and preserves future-version bytes")
 check(save_store.export_to_file(base_state,export_path)==OK,"read-only mode still supports an independent export")
 for f in DirAccess.get_files_at(save_dir):
  DirAccess.remove_absolute(save_dir.path_join(f))
 DirAccess.remove_absolute(save_dir)
 # --- v6 Unification & Q/E Flipping Checks ---
 await click(page.nav_buttons[0])
 page.set_developer_mode(false);await frame()
 var q_ev:=InputEventKey.new();q_ev.keycode=KEY_Q;q_ev.pressed=true
 var e_ev:=InputEventKey.new();e_ev.keycode=KEY_E;e_ev.pressed=true
 game._handle_input(e_ev,game.management_window);await frame()
 check(page.selected_section==1,"pressing E in settings steps forward to Almanac")
 game._handle_input(q_ev,game.management_window);await frame()
 game._handle_input(q_ev,game.management_window);await frame()
 check(page.selected_section==page.ACCOUNT_SECTION,"pressing Q wraps to the account page")
 game._handle_input(q_ev,game.management_window);await frame()
 check(page.selected_section==3,"previous from account skips hidden developer controls")
 page.set_developer_mode(true);await frame()
 game._handle_input(e_ev,game.management_window);await frame()
 check(page.selected_section==4,"pressing E reaches Developer tab when developer mode is enabled")
 await click(page.nav_buttons[1])
 var month_text: String=page.almanac.get_node("Summary/Calendar/Date/Month").text
 var cond_text: String=page.almanac.get_node("Summary/Report/Conditions").text
 check(not cond_text.begins_with("春季") and month_text.contains("春季"),"almanac report omits duplicated season prefix already shown on calendar header")
 check(game.refs.archive_meta.get_parent()==game.refs.settings_save.get_parent(),"archive summary and save status share one unified horizontal status strip")
 page.show_save_status("状态契约自检",true)
 check(game.refs.settings_save.text=="状态契约自检" and page.has_method("sync_switches"),"SettingsPage exposes public show_save_status and sync_switches contracts")
 # --- Settings Foley Audio Checks ---
 game.ui_audio.set_enabled(true)
 game.ui_audio.clear_requested_log()
 page.play_book_open()
 check("book_open" in game.ui_audio.recent_requested_kinds,"entering settings triggers book_open foley")
 page.select_section(0,false)
 check("volume_turn" in game.ui_audio.recent_requested_kinds,"switching settings folio triggers volume_turn foley")
 game.ui_audio.clear_requested_log()
 await click(game.refs.pinned)
 check("bolt_on" in game.ui_audio.recent_requested_kinds,"enabling wooden bolt switch triggers bolt_on foley")
 await click(game.refs.pinned)
 check("bolt_off" in game.ui_audio.recent_requested_kinds,"disabling wooden bolt switch triggers bolt_off foley")
 game.ui_audio.clear_requested_log()
 var vol_slider: HSlider=game.refs.master_volume
 vol_slider.drag_started.emit();vol_slider.value=40;vol_slider.drag_ended.emit(false)
 check("vernier_tick" in game.ui_audio.recent_requested_kinds,"dragging vernier slider triggers quantized vernier_tick foley")
 game.ui_audio.clear_requested_log()
 await click_folio_three_times(page)
 check("brass_latch" in game.ui_audio.recent_requested_kinds,"toggling developer mode latch triggers brass_latch foley")
 await click_folio_three_times(page)
 game.ui_audio.clear_requested_log()
 await click(page.nav_buttons[1])
 page.date_input.text="bad-date"
 page._apply_date()
 check("locked_thud" in game.ui_audio.recent_requested_kinds,"invalid developer date triggers locked_thud foley")
 game.ui_audio.clear_requested_log()
 await click(game.refs.reset_climate_auto)
 check("ink_brush" in game.ui_audio.recent_requested_kinds,"quiet header link triggers ink_brush foley")
 # --- Settings Polish Checks (4 Weather Toggles, Dev seal clearance, Vol 4 dynamic InputActions) ---
 page.set_developer_mode(false);await frame()
 check(game.refs.precipitation.is_visible_in_tree() and game.refs.seasonal_particles.is_visible_in_tree() and game.refs.festival_decor.is_visible_in_tree(),"ordinary Almanac exposes simplified direct-on-washi weather toggles without stacked cards")
 await click(game.refs.precipitation)
 await click(game.refs.seasonal_particles)
 await click(game.refs.festival_decor)
 check(not game.camp_dock.precipitation_enabled and not game.camp_dock.seasonal_particles_enabled and not game.camp_dock.festival_decor_enabled,"all 3 weather toggles apply directly to CampDock")
 check(not game.get_preferences().precipitation_enabled and not game.get_preferences().seasonal_particles_enabled and not game.get_preferences().festival_decor_enabled,"all 3 weather toggles persist in PreferencesStore payload")
 game.refs.daylight_mode.select(3);game.refs.daylight_mode.item_selected.emit(3);await frame()
 check(game.camp_dock.daylight_mode == "night" and game.camp_dock.daylight.x > 0.9 and page.almanac.get_node("Summary/WeatherBadge/Box/Cadence").text == "常夜","daylight mode selector locks night lighting and updates almanac cadence badge")
 game.refs.daylight_mode.select(2);game.refs.daylight_mode.item_selected.emit(2);await frame()
 check(game.camp_dock.daylight_mode == "day" and game.camp_dock.daylight.x < 0.05 and game.get_preferences().daylight_mode == "day","daylight mode selector locks day lighting and persists")
 await click(page.nav_buttons[0])
 await click(game.refs.villager_bubbles)
 await click(game.refs.start_compact)
 var reroll_toggle: CheckButton = page.confirm_aptitude_reroll
 check(reroll_toggle.is_visible_in_tree() and reroll_toggle.button_pressed, "manual reroll confirmation starts enabled")
 await click(reroll_toggle)
 var reroll_prefs := preload("res://scripts/services/preferences_store.gd").new("user://qa-reroll-preferences.cfg")
 check(not game.get_preferences().confirm_aptitude_reroll and reroll_prefs.write(game.get_preferences()) == OK, "reroll confirmation preference can be disabled")
 var reroll_read := reroll_prefs.read()
 check(reroll_read.get("confirm_aptitude_reroll") == false, "reroll confirmation persists outside the save")
 reroll_toggle.set_pressed_no_signal(true)
 game.apply_preferences(reroll_read)
 check(not reroll_toggle.button_pressed, "reopening settings restores the saved choice")
 check(not game.camp_dock.villagers.bubbles_enabled and game.start_compact_enabled and not game.get_preferences().villager_bubbles_enabled and game.get_preferences().start_compact,"desktop companion switches (villager bubbles & start compact) apply and persist")
 await click(game.refs.reset_defaults)
 check(reroll_toggle.button_pressed, "reset restores paid reroll confirmation")
 check(game.camp_dock.daylight_mode == "cycle" and game.camp_dock.villagers.bubbles_enabled and not game.start_compact_enabled and game.camp_dock.precipitation_enabled,"reset defaults restores daylight mode, weather toggles, and desktop companion preferences")
 await click(page.nav_buttons[1])
 page.set_developer_mode(true);await frame()
 check(not game.refs.precipitation.is_visible_in_tree(),"extra weather rows fold cleanly when developer climate editor opens")
 var seal_top_y: float = page.size.y * float(preload("res://scripts/views/settings/settings_desk_art.gd").BOOK_B - 46) / float(preload("res://scripts/views/settings/settings_desk_art.gd").H)
 check(page.editor.get_global_rect().end.y <= page.get_global_rect().position.y + seal_top_y + 6.0,"developer Almanac editor clears the bottom-right folio seal")
 await click(page.nav_buttons[3])
 var prev_bind := InputActions.export_overrides()
 InputActions.rebind(&"nav_bag", [KEY_I])
 page.select_section(3, true);await frame()
 var bag_key_lbl: Label = page.sections[3].get_node("Content/NavCard/Body/Grid/10/Key")
 var mute_key_lbl: Label = page.sections[3].get_node("Content/NavCard/Body/Grid/11/Key")
 var pause_key_lbl: Label = page.sections[3].get_node("Content/ActionCards/CameraCard/Body/4/Key")
 check(bag_key_lbl.text == "I" and mute_key_lbl.text == "M" and pause_key_lbl.text == "Space","Controls folio lists 9/0/B/M/Space and reflects live InputActions rebinds")
 InputActions.apply_overrides(prev_bind)
 check(model.export_state()==before,"view redesign and validation never alter player progression or economy")
 _check_battle_settlement_projection(game)
 game.free();await process_frame
 print("RESULT: %d checks, %d failures (%s)"%[checks,failures,"native" if native else "headless"])
 quit(1 if failures else 0)

func _check_battle_settlement_projection(game: Control) -> void:
 var model := Model.new()
 game.bind_snapshot_source(model.project_domains)
 game.refresh_model_projection()
 check(not game.refresh_battle_settlement(), "outside battle settlement uses ordinary page refresh")
 game._navigate("expedition")
 game.expedition.battle_running = true
 var previous: Dictionary = game._domain_rev.duplicate()
 model.state.gold += 600
 model.state.roster[0].level += 1
 check(game.refresh_battle_settlement() and game.presentation.gold == model.state.gold, "settlement updates the visible balance immediately")
 check(game._settlement_pending and game._domain_rev == previous, "hidden domains keep their previous revision cursor")
 game.expedition.battle_running = false
 game.tick_display(0.0)
 check(not game._settlement_pending and game.presentation.members == model.snapshot().members, "returning to the map consumes pending roster updates")
 game.bind_snapshot_source(Callable())


class RaceSession extends "res://scripts/controllers/online_session.gd":
 var sent: Array = []
 func _send(action: String, body: Dictionary) -> void:
  sent.append([action,body.duplicate(true)])
  _poll=60.0

 func receive(room: Dictionary) -> void:
  _accept_room(room.duplicate(true))
  _publish()

func check_race_flow(game: Control, account: Control) -> void:
 var original_teams: Array=game.presentation.teams.duplicate(true)
 var original_party: Array=game.presentation.party.duplicate()
 var session:=RaceSession.new()
 game.add_child(session)
 game.online_requested.connect(session.command)
 session.presented.connect(game.online_updated.emit)
 session.frame_updated.connect(game.race_frame.emit)
 game.nav.pvp.pressed.emit()
 await frame()
 var lobby=game.pages.pvp.race
 check(lobby!=null and lobby.is_visible_in_tree() and lobby._phase=="login","dojo opens the lobby directly")
 if lobby==null or lobby._phase!="login":
  session.free()
  return
 check(lobby.find_child("Login",true,false)==null and lobby.find_child("NavigateButton",true,false)==null,"no login form or expedition party jump in race")
 lobby.find_child("GoToSettings",true,false).pressed.emit()
 check(game.active_page=="settings" and account.is_visible_in_tree(),"race login opens settings account")
 session._username="P-12345678"
 game.refs.home.pressed.emit()
 await frame()
 check(game.active_page=="pvp" and lobby.is_visible_in_tree() and lobby._phase=="lobby","return from account opens race lobby")
 check(lobby.find_child("Create",true,false)!=null and lobby.find_child("Upload",true,false)==null and lobby.find_child("Logout",true,false)==null,"signed-in lobby contains only room controls")
 var maps: Dictionary={}
 for number in lobby._cat.maps:
  lobby.find_child("Stage"+number,true,false).pressed.emit()
  var preview: Dictionary=lobby._board.snapshot
  maps[preview.map.id]=true
  check(preview.map.name==lobby._cat.maps[number] and lobby._map_hint.text==lobby._cat.rules.tactics[number].hint,"selected race map and tactic match stage "+number)
  var board_area: Rect2=lobby._board._board_rect()
  check(board_area.has_area() and Rect2(Vector2.ZERO,lobby._board.size).grow(1.0).encloses(board_area),"race preview fits its viewport on map "+number)
  check(preview.placements.is_empty() and preview.units.size()>0 and game.active_page=="pvp","map previews enemies without local party")
 check(maps.size()==lobby._cat.rules.stages.size(),"each race stage has a distinct preview")
 lobby.find_child("Stage17",true,false).pressed.emit()
 lobby.find_child("Create",true,false).pressed.emit()
 check(session.sent.back()==["create",{"code":"","stage":17}],"host sends the selected map")
 lobby._invite.text="ab23cd"
 lobby.find_child("Join",true,false).pressed.emit()
 check(session.sent.back()==["join",{"code":"AB23CD"}],"join goes directly to the other player's room")
 var room:={"race_version":int(lobby._cat.rules.race_version),"code":"AB23CD","seat":0,"stage":17,"phase":"wait","names":["host"],"heroes":[],"bans":[],"locked":[false,false]}
 session.receive(room.merged({"race_version":2},true))
 check(session._room.is_empty(),"client ignores a room from an incompatible combat version")
 session.receive(room)
 await frame()
 check(lobby.find_child("CopyCode",true,false)!=null and lobby._board.snapshot.map.id in maps,"waiting room shows the same battlefield and invitation")
 game.refs.home.pressed.emit()
 await frame()
 check(not game.management_window.visible and not session._visible and session._room.code=="AB23CD","one back folds room without leaving or opening expedition")
 game.nav.pvp.pressed.emit()
 await frame()
 check(session._visible and lobby._phase=="wait","reopen returns to the same room")
 room.names.append("guest")
 room.phase="ban"
 session.receive(room)
 await frame()
 check(lobby._buttons.size()==25 and lobby._commit.disabled,"ban grid has all 25 candidates before either ban")
 var sent_count:=session.sent.size()
 session._leave_if_current("AB23CD","wait")
 check(session.sent.size()==sent_count,"stale room cancellation cannot end a newly joined match")
 lobby._buttons["s10"].pressed.emit()
 check(lobby._detail.text.contains(lobby._cat.heroes.s10.ultimate) and lobby._buttons.rogue.accessibility_description.contains(lobby._cat.heroes.rogue.duty),"race ban shows the active career and talent skill")
 lobby._commit.pressed.emit()
 check(session.sent.back()==["ban",{"code":"AB23CD","hero":"s10"}],"selected ban sent")
 room.bans=["s10"]
 session.receive(room)
 check(lobby._buttons["s10"].disabled and lobby._commit==null,"first ban disabled during opponent turn")
 room.bans.append("s11")
 room.phase="plan"
 room.seed=31
 room.heroes=["rogue","knight","mage","ranger","cleric"]
 session.receive(room)
 await frame()
 check(not lobby._board.reserve_bench_space and game.expedition.battle_layer.battle_view.reserve_bench_space,"race layout does not change expedition bench spacing")
 check(lobby._board.snapshot.placements.size()==5 and lobby._buttons.size()==15,"same five and all fifteen equipment pieces are available")
 lobby._buttons.weapon0.pressed.emit()
 check(lobby._detail.text.contains("+66") and lobby._detail.text.contains("2.8%")
  and lobby._buttons.weapon0.accessibility_description.contains("2.8%"),"series gear shows its actual stat and two-piece bonus")
 lobby._buttons.weapon1.pressed.emit()
 check(session._plan.gear.weapon==[0,1,2,3,4] and lobby._source==-1,"equivalent equipment is not silently moved")
 lobby._buttons.weapon0.pressed.emit()
 lobby._buttons.weapon3.pressed.emit()
 check(session._plan.gear.weapon==[3,1,2,0,4],"weapons trade places without adding pieces")
 check(not lobby._buttons.weapon0.accessibility_description.contains("2.8%") and not lobby._buttons.armor3.accessibility_description.contains("2.8%"),
  "set bonuses move with the equipped pieces")
 var first: Array=session._plan.cells[0].duplicate()
 var second: Array=session._plan.cells[1].duplicate()
 lobby._board.deployment_drop_requested.emit("rogue",Vector2i(second[0],second[1]))
 check(session._plan.cells[1]==first and session._plan.cells[0]==second,"dragging onto a teammate exchanges positions")
 var plan: Dictionary=session._plan.duplicate(true)
 game.refs.home.pressed.emit()
 game.nav.pvp.pressed.emit()
 await frame()
 check(lobby._phase=="plan" and session._plan==plan,"unsent arrangement survives folding and reopening")
 lobby._commit.pressed.emit()
 check(session.sent.back()==["lock",{"code":"AB23CD","plan":plan}],"lock sends the exact arrangement")
 room.mine=plan
 room.locked[0]=true
 session.receive(room)
 check(lobby._buttons.armor1.disabled and lobby._commit==null,"locking prevents further edits")
 room.phase="done"
 room.round=1
 room.present=[true,true]
 room.locked[1]=true
 room.plans=[plan,plan]
 room.winner=0
 room.scores=[{"ticks":120,"clear":true,"splits":[120]},{"ticks":240,"clear":true,"splits":[240]}]
 session.receive(room)
 check(lobby._phase=="watch" and session._live_watch,"both locks open mandatory live race playback on the same page")
 var stop_btn := lobby.find_child("StopReplay",true,false) as Button
 check(stop_btn!=null and not stop_btn.visible,"live battle hides the skip-to-results button")
 session.command("stop",{})
 check(lobby._phase=="watch" and session._live_watch,"stop command cannot skip live battle to results")
 game.refs.home.pressed.emit()
 await frame()
 check(not game.management_window.visible and session._live_watch,"back during live battle folds window without skipping results")
 game._navigate("pvp")
 await frame()
 check(lobby._phase=="watch" and session._live_watch,"reopening dojo resumes live battle until completion")
 session._watched_match=session._match_key(room)
 session._stop()
 session._publish()
 check(lobby._phase=="done" and game.active_page=="pvp" and lobby.find_child("Replay1",true,false)!=null,"finishing live battle reveals both times")
 lobby.find_child("Replay1",true,false).pressed.emit()
 check(lobby._phase=="watch" and not session._live_watch and lobby.find_child("StopReplay",true,false).visible,"post-match replay allows returning to results")
 game.refs.home.pressed.emit()
 await frame()
 check(lobby._phase=="done" and game.active_page=="pvp","back from post-match replay returns to results")
 var sent_before := session.sent.size()
 lobby.find_child("Return",true,false).pressed.emit()
 check(lobby._phase=="room_lobby" and session.sent.size()==sent_before,"returning to lobby after a match keeps the room alive")
 lobby.find_child("Stage20",true,false).pressed.emit()
 lobby.find_child("RematchPlan",true,false).pressed.emit()
 check(session.sent.back()==["rematch",{"code":"AB23CD","mode":"plan","stage":20,"round":1,"accept":false}],"rematch plan sends selected map without recreating room")
 lobby.find_child("RematchBan",true,false).pressed.emit()
 check(session.sent.back()==["rematch",{"code":"AB23CD","mode":"ban","stage":20,"round":1,"accept":false}],"rematch ban proposes the selected map")
 room.offer={"seat":0,"mode":"ban","stage":20}
 session.receive(room)
 check(lobby.find_child("AcceptOffer",true,false)==null and lobby.find_child("Stage20",true,false).disabled,"proposer waits and keeps the score")
 room.offer.seat=1
 session.receive(room)
 lobby.find_child("AcceptOffer",true,false).pressed.emit()
 check(session.sent.back()==["rematch",{"code":"AB23CD","mode":"ban","stage":20,"round":1,"accept":true}],"only the invited player confirms the map and mode")
 lobby.find_child("LeaveRoom",true,false).pressed.emit()
 check(session.sent.back()[0]=="leave","leave room explicitly exits the room")
 session.receive({})
 game.refs.home.pressed.emit()
 check(not game.management_window.visible,"single back from lobby closes the window")
 check(original_teams.size()==1 and game.presentation.teams==original_teams and game.presentation.party==original_party,"ban, gear swaps and replay preserve the single expedition party")
 session.free()
