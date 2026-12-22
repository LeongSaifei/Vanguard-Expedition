extends SceneTree
## Isolated editor-only launcher. The normal game never loads these test shortcuts.

const CLASS_MODEL := preload("res://scripts/models/roster/five_class_model.gd")
const Provider := preload("res://scripts/models/expedition/expedition_provider.gd")
const UI := preload("res://scripts/views/shared/widgets/ui_theme.gd")
const KEYS := {&"trial_reset": KEY_F6, &"trial_slower": KEY_F7, &"trial_faster": KEY_F8,
	&"trial_hour": KEY_F9, &"trial_eight": KEY_F10, &"trial_day": KEY_F11, &"trial_week": KEY_F12}
const DURATIONS := {&"trial_hour": 3600, &"trial_eight": 28800, &"trial_day": 86400, &"trial_week": 604800}
const RATES := [1, 2, 5, 10, 30, 60, 300, 600, 3600]
const BATTLE_RATE := 10
const TIMED_BATTLE_RATE := 60
const BATTLE_STEP := 0.05 # At 2x local playback this is six simulation frames.
var _rate := 1
var _console: Window
var _line: LineEdit
var _feedback: Label
var _shown_rate := 1
var _until := -1.0
var _active_teams := 0
var _notice: Label
var _hide_notice: Timer
var _last_notice := 0


func _initialize() -> void:
	var core := OS.get_environment("DUELIST_BATTLE_CORE")
	var directory := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var profile := OS.get_environment("R9_CASE").to_lower()
	var isolated := directory.contains("/duelist-expedition-stage51/" + core + "/")
	if core == "v2" and profile in ["fresh", "mid", "late", "limit", "astra", "r96", "r97", "r97-fresh"]:
		isolated = isolated or directory.contains("/r9-acceptance/" + profile + "/godot/app_userdata/")
	if not OS.has_feature("editor") or OS.get_environment("DUELIST_BATTLE_TEST") != "1" \
			or core not in ["v2", "legacy"] or not isolated:
		push_error("An isolated battle test profile is required.")
		quit(1)
		return
	call_deferred("_open_trial", core)


func _open_trial(core: String) -> void:
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	if current_scene.controller.saves.path != "user://battle_test_%s.json" % core:
		quit(1)
		return
	if OS.get_environment("R9_CASE").to_lower() == "r96":
		current_scene.controller.beginner_guide_requested.emit()
	for action: StringName in KEYS:
		var event := InputEventKey.new()
		event.keycode = KEYS[action]
		if not InputMap.has_action(action): InputMap.add_action(action)
		InputMap.action_add_event(action, event)
	var window: Window = current_scene.view.management_window
	# Keep the clock independent of combat notices and of the save failure toast.
	var toast: Label = current_scene.view.refs.toast
	_notice = Label.new()
	_notice.name = "TrialClock"
	_notice.theme_type_variation = toast.theme_type_variation
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.add_theme_stylebox_override(&"normal", UI.floating_slip())
	UI.set_ink(_notice, UI.INK)
	toast.get_parent().add_child(_notice)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.offset_left = -242.0
	_notice.offset_right = 242.0
	_notice.offset_top = -43.0
	_notice.offset_bottom = -9.0
	_hide_notice = Timer.new()
	_hide_notice.one_shot = true
	_notice.add_child(_hide_notice)
	_hide_notice.timeout.connect(_notice.hide)
	_build_console()
	window.visibility_changed.connect(_on_window_visibility)
	_on_window_visibility()
	window.window_input.connect(_on_input.bind(window))
	root.window_input.connect(_on_input.bind(root))
	current_scene.controller.session_reset.connect(_reset_speed)
	process_frame.connect(_advance_frame)


func _reset_speed() -> void:
	_rate = 1
	_shown_rate = 1
	_until = -1.0
	_active_teams = 0
	if is_instance_valid(_notice): _notice.hide()


func _on_window_visibility() -> void:
	if current_scene.view.management_window.visible and _rate == 1 and _until < 0.0:
		_show_notice(GameText.five_class("trial.keys"))


func _show_notice(message: String, persistent := false) -> void:
	_hide_notice.stop()
	UI.set_copy(_notice, message)
	_notice.visible = not current_scene.view.refs.toast.visible
	_last_notice = Time.get_ticks_msec()
	if not persistent: _hide_notice.start(4.0)


func _stop_timed(message_key: String) -> void:
	_reset_speed()
	current_scene.controller.flush_pending_save()
	_show_notice(GameText.five_class(message_key))


func _on_input(event: InputEvent, window: Window) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.get_modifiers_mask() != 0: return
	var router: InputRouter = current_scene.services.input
	if event.keycode != KEY_F6 and (router.is_text_input_focused(window) or current_scene.view.has_active_dialog()): return
	if event.keycode in [KEY_F5, KEY_QUOTELEFT] or event.physical_keycode == KEY_QUOTELEFT:
		window.set_input_as_handled()
		_open_console(window)
		return
	for action: StringName in KEYS:
		if not router.match_action(event, action): continue
		window.set_input_as_handled()
		var controller: RefCounted = current_scene.controller
		if not controller.saves.writable or not controller.model.state.has("five_class"):
			_reset_speed()
			_show_notice(GameText.five_class("trial.unavailable"))
			return
		if DURATIONS.has(action):
			_reset_speed()
			_until = float(controller.model.state.game_seconds) + float(DURATIONS[action])
			_last_notice = -1000
			return
		if _until >= 0.0:
			_stop_timed("trial.stopped")
			if action == &"trial_reset": return
		match action:
			&"trial_reset": _reset_speed()
			&"trial_slower": _rate = RATES[maxi(0, RATES.bsearch(_rate) - 1)]
			&"trial_faster": _rate = RATES[mini(RATES.size() - 1, RATES.bsearch(_rate, false))]
		_show_speed(effective_rate(_rate, current_scene.expedition_providers, current_scene.expedition_controller))
		return


func _show_speed(rate: int) -> void:
	_shown_rate = rate
	var message := GameText.five_class("trial.speed") % rate
	if rate != _rate:
		message = GameText.five_class("trial.combat") % [rate, _rate]
	_show_notice(message)


func _advance_frame() -> void:
	if (_rate == 1 and _until < 0.0) or current_scene == null or paused or _console.visible: return
	for team: Provider in current_scene.expedition_providers:
		if team.certificate_view().get("showing", false):
			_reset_speed()
			_show_notice(GameText.five_class("trial.busy"))
			return
	var controller: RefCounted = current_scene.controller
	if not controller.saves.writable or not controller.model.state.has("five_class"):
		_reset_speed()
		_show_notice(GameText.five_class("trial.unavailable"))
		return
	var teams: Array = current_scene.expedition_providers
	var teaching: RefCounted = current_scene.expedition_controller
	var delta := root.get_process_delta_time()
	if _until >= 0.0:
		var running := _running_mask(teams)
		if (_active_teams & ~running) != 0 or _needs_input(teams, teaching) or current_scene.view.has_active_dialog():
			_stop_timed("trial.stopped")
			return
		_active_teams = running
		if running == 0:
			# Bound loot generation per frame, even when both squads are earning.
			var step := clampf(_until - float(controller.model.state.game_seconds), 0.0, 21600.0)
			advance_online(controller.model, step, current_scene.view.camp_dock.advance_game_clock)
		else:
			advance_extra(controller.model, delta, RATES[-1], teams, teaching,
				current_scene.view.camp_dock.advance_game_clock, _until)
		var remaining := _until - float(controller.model.state.game_seconds)
		if remaining <= 0.000001:
			_stop_timed("trial.done")
		elif (_active_teams & ~_running_mask(teams)) != 0:
			_stop_timed("trial.stopped")
		elif Time.get_ticks_msec() - _last_notice >= 200:
			var seconds := ceili(remaining)
			_show_notice(GameText.five_class("trial.remaining") % [floori(seconds / 3600.0),
				floori(seconds / 60.0) % 60, seconds % 60], true)
		return
	var rate := effective_rate(_rate, teams, teaching)
	if rate != _shown_rate: _show_speed(rate)
	advance_extra(controller.model, delta, rate, teams, teaching,
		current_scene.view.camp_dock.advance_game_clock)


static func _running_mask(teams: Array) -> int:
	var mask := 0
	for team: Provider in teams:
		if team.team_phase() in [Provider.TeamPhase.BATTLE, Provider.TeamPhase.COUNTDOWN]:
			mask |= 1 << team.team
	return mask


static func _needs_input(teams: Array, teaching: RefCounted) -> bool:
	if teaching != null and teaching.training_active(): return true
	for team: Provider in teams:
		if team.team_phase() == Provider.TeamPhase.DEPLOYMENT or (team.run.active() and team.paused):
			return true
	return false


static func effective_rate(requested: int, teams: Array, teaching: RefCounted = null) -> int:
	if requested < 1 or requested > RATES[-1]: return 1
	var fighting: bool = _running_mask(teams) != 0 or (teaching != null and teaching.training_active())
	return mini(requested, BATTLE_RATE) if fighting else requested


## The main scene still runs its ordinary 1x frame. Add only the extra gameplay time.
## Keep input, animations, save debounce, window layout and real offline timestamps independent.
static func advance_extra(model: CLASS_MODEL, delta: float, rate: int, teams: Array,
		teaching: RefCounted = null, camp: Callable = Callable(), until := -1.0) -> float:
	if not model.use_camp_clock or not model.state.has("five_class") or not is_finite(delta) or delta <= 0.0:
		return 0.0
	var timed := until >= 0.0
	if timed and (not is_finite(until) or _needs_input(teams, teaching)): return 0.0
	var running := _running_mask(teams)
	rate = effective_rate(rate, teams, teaching)
	if rate == 1: return 0.0
	var fighting: bool = running != 0 or (teaching != null and teaching.training_active())
	if timed and fighting: rate = TIMED_BATTLE_RATE
	var remaining := delta * (rate - 1)
	if timed:
		# The scene will also tick once at normal speed after process_frame.
		remaining = minf(remaining, until - float(model.state.game_seconds) - delta)
	var advanced := 0.0
	# Bound work per rendered frame, never settle unseen battles or replay a backlog after F6.
	var steps := (32 if timed else 10) if fighting else 240
	model.begin_change_batch()
	for _i in steps:
		if remaining <= 0.0000001: break
		var step := minf(remaining, BATTLE_STEP if fighting else 1.0)
		if fighting and not _buffered(teams, teaching, step + delta): break
		if camp.is_valid(): camp.call(step)
		model.tick(step)
		if fighting:
			for team: Provider in teams: team.tick(step)
			if teaching != null: teaching.advance_training(step)
		remaining -= step
		advanced += step
		if timed and fighting and (running & ~_running_mask(teams)) != 0: break
	model.end_change_batch()
	return advanced


static func _buffered(teams: Array, teaching: RefCounted, seconds: float) -> bool:
	for team: Provider in teams:
		if team.run.active() and not team.paused and not team.run.has_playback_time(seconds * team.playback_speed):
			return false
	return teaching == null or teaching.training_buffered(seconds)


func _build_console() -> void:
	_console = Window.new()
	_console.title = GameText.five_class("trial.console")
	_console.visible = false
	_console.size = Vector2i(540, 140)
	_console.unresizable = true
	_console.always_on_top = true
	root.add_child(_console)
	_console.close_requested.connect(_console.hide)
	_console.window_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_F5, KEY_F6]:
			if event.keycode == KEY_F6: _reset_speed()
			_console.set_input_as_handled()
			_console.hide())
	var panel := PanelContainer.new()
	_console.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	_feedback = Label.new()
	box.add_child(_feedback)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line = LineEdit.new()
	box.add_child(_line)
	_line.max_length = 48
	_line.text_submitted.connect(_submit)
	var execute := Button.new()
	box.add_child(execute)
	UI.set_copy(execute, GameText.five_class("trial.execute"))
	execute.pressed.connect(func() -> void: _submit(_line.text))


func _open_console(window: Window) -> void:
	if _console.visible: return
	_line.clear()
	UI.set_copy(_feedback, GameText.five_class("trial.examples"))
	_console.current_screen = window.current_screen
	var area := DisplayServer.screen_get_usable_rect(window.current_screen)
	_console.position = area.get_center() - _console.size / 2
	_console.show()
	_console.grab_focus()
	_line.grab_focus.call_deferred()


static func parse_command(raw: String) -> Dictionary:
	var parts := raw.strip_edges().to_lower().split(" ", false)
	if parts.size() != 2 or raw.length() > 48: return {}
	var value := parts[1]
	if parts[0] == "speed":
		if not value.is_valid_int() or value.length() > 4: return {}
		var rate := int(value)
		return {"op":"speed", "value":rate} if rate >= 1 and rate <= RATES[-1] else {}
	if parts[0] not in ["time", "offline"]: return {}
	var scale := {"d":86400, "h":3600, "m":60, "s":1}
	var total := 0
	var digits := ""
	var previous := 86401
	for ch: String in value:
		if ch >= "0" and ch <= "9":
			digits += ch
			if digits.length() > 10: return {}
		elif scale.has(ch) and not digits.is_empty() and scale[ch] < previous:
			previous = scale[ch]
			total += int(digits) * previous
			digits = ""
		else: return {}
	if not digits.is_empty() or total <= 0 or total > 2147483647: return {}
	return {"op":parts[0], "value":total}


static func advance_online(model: CLASS_MODEL, seconds: float, camp: Callable) -> void:
	if not model.use_camp_clock or seconds <= 0 or not model.state.has("five_class"): return
	model.begin_change_batch()
	camp.call(seconds)
	model.tick(seconds)
	model.notify_changed()
	model.end_change_batch()


static func simulate_offline(model: CLASS_MODEL, seconds: int, camp: Callable) -> Dictionary:
	if not model.use_camp_clock or seconds <= 0 or not model.state.has("five_class"): return {}
	# Apply the real offline rules, but never persist a synthetic wall-clock timestamp.
	var seen := int(model.state.last_seen)
	var now := int(Time.get_unix_time_from_system())
	model.begin_change_batch()
	model.state.last_seen = now - seconds
	var report := model.apply_offline(now)
	model.state.last_seen = seen
	camp.call(float(report.seconds))
	model.notify_changed()
	model.end_change_batch()
	return report


func _submit(raw: String) -> void:
	if not _console.visible: return
	var command := parse_command(raw)
	var ctl: RefCounted = current_scene.controller
	var view: Control = current_scene.view
	var teams: Array = current_scene.expedition_providers
	if command.is_empty():
		UI.set_copy(_feedback, GameText.five_class("trial.invalid"))
		return
	if not ctl.saves.writable or not ctl.model.state.has("five_class") or not ctl.model.use_camp_clock:
		UI.set_copy(_feedback, GameText.five_class("trial.unavailable"))
		return
	var blocked: bool = view.has_active_dialog()
	for team: Provider in teams:
		if team.certificate_view().get("showing", false): blocked = true
	if command.op != "speed" and _needs_input(teams, current_scene.expedition_controller): blocked = true
	if command.op == "offline" and _running_mask(teams) != 0: blocked = true
	if blocked and not (command.op == "speed" and command.value == 1):
		UI.set_copy(_feedback, GameText.five_class("trial.busy"))
		return
	_reset_speed()
	_console.hide()
	match command.op:
		"speed":
			_rate = command.value
			_show_speed(effective_rate(_rate, teams, current_scene.expedition_controller))
		"time":
			_until = float(ctl.model.state.game_seconds) + command.value
			_last_notice = -1000
		"offline":
			var report := simulate_offline(ctl.model, command.value, view.camp_dock.advance_game_clock)
			ctl.flush_pending_save()
			view.offline_reward = report
			view.show_offline()
