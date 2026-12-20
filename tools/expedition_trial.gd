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
var _index := 0
var _shown_rate := 1
var _until := -1.0
var _active_teams := 0
var _notice: Label
var _hide_notice: Timer
var _last_notice := 0


func _initialize() -> void:
	var core := OS.get_environment("DUELIST_BATTLE_CORE")
	var directory := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not OS.has_feature("editor") or OS.get_environment("DUELIST_BATTLE_TEST") != "1" \
			or core not in ["v2", "legacy"] or not directory.contains("/duelist-expedition-stage51/" + core + "/"):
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
	window.visibility_changed.connect(_on_window_visibility)
	_on_window_visibility()
	window.window_input.connect(_on_input.bind(window))
	root.window_input.connect(_on_input.bind(root))
	current_scene.controller.session_reset.connect(_reset_speed)
	process_frame.connect(_advance_frame)


func _reset_speed() -> void:
	_index = 0
	_shown_rate = 1
	_until = -1.0
	_active_teams = 0
	if is_instance_valid(_notice): _notice.hide()


func _on_window_visibility() -> void:
	if current_scene.view.management_window.visible and _index == 0 and _until < 0.0:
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
			&"trial_slower": _index = maxi(0, _index - 1)
			&"trial_faster": _index = mini(RATES.size() - 1, _index + 1)
		_show_speed(effective_rate(RATES[_index], current_scene.expedition_providers, current_scene.expedition_controller))
		return


func _show_speed(rate: int) -> void:
	_shown_rate = rate
	var message := GameText.five_class("trial.speed") % rate
	if rate != RATES[_index]:
		message = GameText.five_class("trial.combat") % [rate, RATES[_index]]
	_show_notice(message)


func _advance_frame() -> void:
	if (_index == 0 and _until < 0.0) or current_scene == null or paused: return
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
	var rate := effective_rate(RATES[_index], teams, teaching)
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
	if requested not in RATES: return 1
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
