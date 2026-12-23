extends PanelContainer
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const ExpeditionProgressPie = preload("res://scripts/views/shared/widgets/expedition_progress_pie.gd")
const LevelBadge = preload("res://scripts/views/shared/widgets/level_badge.gd")
const DioramaArt = preload("res://scripts/views/shared/shell/floating_diorama_art.gd")
const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const GameText = preload("res://scripts/contracts/game_text.gd")
const FloatingReminders = preload("res://scripts/contracts/floating_reminders.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
## Desktop companion mini-widget ("案头微景漆木匣", 360x176).
## Living pixel diorama window, handmade washi ledger with pixel bamboo water-clock,
## dark-cedar hover-reveal craft drawer giving 1-click access to all 10 major panels,
## direct clickable teams/reminders/balances, and zero native tooltips.
## Never adds dynamic child Controls in _ready().

signal drag_requested
signal expand_requested
signal hide_requested
signal camp_requested
signal almanac_requested
signal storehouse_requested
signal expedition_requested
signal settings_requested
signal quit_requested
signal page_requested(page_key: String)
signal team_requested(team_idx: int)
signal reminder_requested(reminder_id: String)
signal sound_requested(kind: String)

const CHARM_KEYS: Array[String] = [
	"expedition", "roster", "camp", "forge", "bag",
	"shop", "achievements", "codex", "pvp", "settings",
]
const CHARM_REFS: Dictionary = {
	"expedition": "expedition_button",
	"roster": "roster_button",
	"camp": "camp_nav_button",
	"forge": "forge_button",
	"bag": "bag_button",
	"shop": "shop_button",
	"achievements": "achievements_button",
	"codex": "codex_button",
	"pvp": "pvp_button",
	"settings": "settings_button",
}
const ANIM_INTERVAL := 1.0 / 24.0

var banner: MarginContainer
var drag_handle: Button
var camp_button: Button
var almanac_button: Button
var utility_strip: PanelContainer
var hide_button: Button
var expand_button: Button
var quit_button: Button
var heading: Label
var reminder_label: Label
var team_a_caption: Label
var team_a_pie: ExpeditionProgressPie
var level_label: LevelBadge
var season_icon: Control
var weather_icon: Control
var term_label: Label
var progress: ProgressBar
var progress_label: Label
var yield_amounts: RichTextLabel
var resources: RichTextLabel
var metals_readout: RichTextLabel
var craft_tray: MarginContainer
var expedition_button: Button
var roster_button: Button
var camp_nav_button: Button
var forge_button: Button
var bag_button: Button
var shop_button: Button
var achievements_button: Button
var codex_button: Button
var pvp_button: Button
var settings_button: Button

var _team_captions: Array[Label] = []
var _team_pies: Array[ExpeditionProgressPie] = []
var _team_kinds: Array[int] = [TeamStatus.Kind.IDLE]
var _reminder_snapshot: Dictionary = {}
var _reminders: Dictionary[String, String] = {}
var _charm_buttons: Dictionary = {}
var _attention_map: Dictionary = {}

# Live camp environment mirrored into the top pixel diorama window
var env_daylight := Vector3.ZERO
var env_season := 0
var env_weather := 0
var env_snow_depth := 0.0
var env_camp_level := 1
var env_term_name := ""
var env_festival_id := ""
var env_event_id := ""
var env_phenomena := Vector4.ZERO
var env_phenomena_ext := Vector4.ZERO
var env_wind := 0.0
var env_frost := 0.0

var _motion_enabled := true
var _anim_t := 0.0
var _anim_accum := 0.0
var _progress_fraction := 0.0
var _pulse_glow := 0.0
var _metals_full := false
var _card_hovered := false
var _tray_reveal := 0.0
var _hovered_charm_key := ""
var _resources_hovered := false
var _metals_hovered := false
var _reminder_hovered := false
var _team_hovered := -1


func _ready() -> void:
	var nodes := Bindings.collect(self, "floating_ref")
	for key in nodes:
		set(key, nodes[key])

	for page_key: String in CHARM_KEYS:
		var ref_name := String(CHARM_REFS[page_key])
		var btn: Button = get(ref_name)
		if is_instance_valid(btn):
			_charm_buttons[page_key] = btn

	level_label.set_sky_mode(true)
	weather_icon.bright = true
	_team_captions.assign([team_a_caption])
	_team_pies.assign([team_a_pie])
	var status_size := team_a_caption.get_theme_font_size("font_size")
	for pie: ExpeditionProgressPie in _team_pies:
		pie.custom_minimum_size = Vector2.ONE * status_size
	var status_row := team_a_caption.get_parent().get_parent() as HBoxContainer
	status_row.add_theme_constant_override("separation", UI.Typography.field_gap(status_size))
	for team_caption: Label in _team_captions:
		var team_row := team_caption.get_parent() as HBoxContainer
		team_row.add_theme_constant_override("separation", UI.Typography.inline_gap(status_size))
	heading.mouse_filter = Control.MOUSE_FILTER_PASS
	reminder_label.resized.connect(_update_reminder_label)
	visibility_changed.connect(_sync_animation_loop)
	_update_reminder_label()
	_style_controls()
	_wire_interactions()
	_sync_env_badges()
	_sync_hover_chrome(true)
	_sync_animation_loop()


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled
	_sync_animation_loop()
	queue_redraw()


func _sync_animation_loop() -> void:
	var active := visible and _motion_enabled and DisplayServer.get_name() != "headless"
	set_process(active)


func _process(delta: float) -> void:
	_anim_t += delta
	if _pulse_glow > 0.0:
		_pulse_glow = maxf(0.0, _pulse_glow - delta * 1.65)
	_anim_accum += delta
	if _anim_accum >= ANIM_INTERVAL:
		_anim_accum = fposmod(_anim_accum, ANIM_INTERVAL)
		queue_redraw()


func _style_controls() -> void:
	# Translucent smoked-lacquer pill behind top-right hover utility trio (harmonizes with sky badges!)
	if is_instance_valid(utility_strip):
		var glass := UI.make_box(Color(0.09, 0.07, 0.055, 0.78), Color.TRANSPARENT, 2, 0, 3.0, 1.0)
		glass.border_width_top = 1
		glass.border_color = Color(0.95, 0.85, 0.62, 0.28)
		UI.set_panel_style(utility_strip, glass)

	var empty := StyleBoxEmpty.new()
	var hover_pill := UI.make_box(Color(0.96, 0.88, 0.70, 0.20), Color.TRANSPARENT, 2, 0, 0.0, 0.0)
	var press_pill := UI.make_box(Color(0.96, 0.84, 0.56, 0.30), Color.TRANSPARENT, 2, 0, 0.0, 0.0)
	var quit_hover := UI.make_box(Color(0.76, 0.28, 0.22, 0.55), Color.TRANSPARENT, 2, 0, 0.0, 0.0)
	var quit_press := UI.make_box(Color(0.65, 0.22, 0.16, 0.78), Color.TRANSPARENT, 2, 0, 0.0, 0.0)
	for btn in [hide_button, expand_button, quit_button, drag_handle]:
		if not is_instance_valid(btn):
			continue
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.set_meta("ui_custom_audio", true)
		btn.add_theme_stylebox_override("normal", empty)
		btn.add_theme_stylebox_override("disabled", empty)
		btn.add_theme_stylebox_override("hover", hover_pill)
		btn.add_theme_stylebox_override("pressed", press_pill)
		btn.add_theme_stylebox_override("focus", UI.ornament("00000000", "d9b26a", 2, "focus"))
		btn.add_theme_color_override("icon_normal_color", Color("efe3cc"))
		btn.add_theme_color_override("icon_hover_color", Color("fff8e8"))
		btn.add_theme_color_override("icon_pressed_color", Color("f2cf84"))
		btn.add_theme_color_override("icon_focus_color", Color("fff8e8"))
	if is_instance_valid(quit_button):
		quit_button.add_theme_stylebox_override("hover", quit_hover)
		quit_button.add_theme_stylebox_override("pressed", quit_press)

	for btn in [camp_button, almanac_button]:
		if is_instance_valid(btn):
			btn.set_meta("ui_custom_audio", true)

	# 10 inlaid pixel charms inside the dark-cedar craft drawer (zero borders, zero native tooltips)
	for page_key: String in _charm_buttons:
		var charm: Button = _charm_buttons[page_key]
		charm.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		charm.set_meta("ui_custom_audio", true)
		charm.accessibility_name = Glossary.page_name(page_key)
		charm.add_theme_stylebox_override("normal", empty)
		charm.add_theme_stylebox_override("hover", empty)
		charm.add_theme_stylebox_override("pressed", empty)
		charm.add_theme_stylebox_override("disabled", empty)
		charm.add_theme_stylebox_override("focus", empty)
		charm.add_theme_color_override("icon_normal_color", Color("e4d6bc"))
		charm.add_theme_color_override("icon_hover_color", Color("fff9ea"))
		charm.add_theme_color_override("icon_pressed_color", Color("f4d286"))
		charm.add_theme_color_override("icon_focus_color", Color("fff9ea"))


func _wire_interactions() -> void:
	# Whole-card drag + double-click unfold back to full camp
	gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if event.double_click:
				sound_requested.emit("shoji_slide")
				expand_requested.emit()
			else:
				drag_requested.emit())
	if is_instance_valid(drag_handle):
		drag_handle.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				drag_requested.emit())

	# Watch hover across the card, header shortcuts, utility trio, balances, and all 10 craft charms
	var watch_hover := func(ctrl: Control):
		if not is_instance_valid(ctrl):
			return
		ctrl.mouse_entered.connect(_on_card_hover_changed)
		ctrl.mouse_exited.connect(_on_card_hover_changed)
		ctrl.focus_entered.connect(_on_card_hover_changed)
		ctrl.focus_exited.connect(_on_card_hover_changed)

	for ctrl in [self, camp_button, almanac_button, hide_button, expand_button, quit_button, resources, metals_readout, reminder_label, craft_tray]:
		watch_hover.call(ctrl)
	for team_caption: Label in _team_captions:
		watch_hover.call(team_caption.get_parent() as Control)
	for page_key: String in _charm_buttons:
		watch_hover.call(_charm_buttons[page_key])

	for redraw_btn in [camp_button, almanac_button]:
		if is_instance_valid(redraw_btn):
			redraw_btn.mouse_entered.connect(queue_redraw)
			redraw_btn.mouse_exited.connect(queue_redraw)
			redraw_btn.focus_entered.connect(queue_redraw)
			redraw_btn.focus_exited.connect(queue_redraw)

	if is_instance_valid(camp_button):
		camp_button.pressed.connect(func():
			sound_requested.emit("wood")
			camp_requested.emit())
	if is_instance_valid(almanac_button):
		almanac_button.pressed.connect(func():
			sound_requested.emit("paper")
			almanac_requested.emit())
	if is_instance_valid(hide_button):
		hide_button.pressed.connect(func():
			sound_requested.emit("shoji_slide")
			hide_requested.emit())
	if is_instance_valid(expand_button):
		expand_button.pressed.connect(func():
			sound_requested.emit("shoji_slide")
			expand_requested.emit())
	if is_instance_valid(quit_button):
		quit_button.pressed.connect(func():
			sound_requested.emit("wood")
			quit_requested.emit())

	# 10 Craft Drawer Charms -> direct panel jump + in-place page-name echo (zero native tooltips)
	for page_key: String in _charm_buttons:
		var charm: Button = _charm_buttons[page_key]
		charm.mouse_entered.connect(_on_charm_hovered.bind(page_key))
		charm.mouse_exited.connect(_on_charm_unhovered.bind(page_key))
		charm.focus_entered.connect(_on_charm_hovered.bind(page_key))
		charm.focus_exited.connect(_on_charm_unhovered.bind(page_key))
		charm.pressed.connect(_on_charm_pressed.bind(page_key))

	# Direct clickable team rows -> Expedition focused on that team
	for team_idx in _team_captions.size():
		var team_row := _team_captions[team_idx].get_parent() as Control
		team_row.mouse_entered.connect(func():
			_team_hovered = team_idx
			queue_redraw())
		team_row.mouse_exited.connect(func():
			if _team_hovered == team_idx:
				_team_hovered = -1
				queue_redraw())
		team_row.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				sound_requested.emit("wood")
				team_requested.emit(team_idx)
				team_row.accept_event())

	# Clickable active reminder line -> opens the highest-priority reminder panel directly
	if is_instance_valid(reminder_label):
		reminder_label.mouse_entered.connect(func():
			_reminder_hovered = not _reminders.is_empty()
			queue_redraw())
		reminder_label.mouse_exited.connect(func():
			_reminder_hovered = false
			queue_redraw())
		reminder_label.gui_input.connect(func(event: InputEvent):
			if _reminders.is_empty():
				return
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				var top_id := String(_reminders.keys()[0])
				sound_requested.emit("paper")
				reminder_requested.emit(top_id)
				reminder_label.accept_event())

	# Direct clickable balances (Gold/Wood & Metals) -> Camp Storehouse
	if is_instance_valid(resources):
		resources.mouse_filter = Control.MOUSE_FILTER_STOP
		resources.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		resources.mouse_entered.connect(func():
			_resources_hovered = true
			queue_redraw())
		resources.mouse_exited.connect(func():
			_resources_hovered = false
			queue_redraw())
		resources.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				sound_requested.emit("wood")
				storehouse_requested.emit()
				resources.accept_event())

	if is_instance_valid(metals_readout):
		metals_readout.mouse_filter = Control.MOUSE_FILTER_STOP
		metals_readout.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		metals_readout.mouse_entered.connect(func():
			_metals_hovered = true
			queue_redraw())
		metals_readout.mouse_exited.connect(func():
			_metals_hovered = false
			queue_redraw())
		metals_readout.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				sound_requested.emit("wood")
				storehouse_requested.emit()
				metals_readout.accept_event())


func _on_charm_hovered(page_key: String) -> void:
	if _hovered_charm_key != page_key:
		_hovered_charm_key = page_key
		sound_requested.emit("ema_hover")
		_update_reminder_label()
		queue_redraw()


func _on_charm_unhovered(page_key: String) -> void:
	if _hovered_charm_key == page_key:
		_hovered_charm_key = ""
		_update_reminder_label()
		queue_redraw()


func _on_charm_pressed(page_key: String) -> void:
	sound_requested.emit("wood")
	if page_key == "expedition":
		expedition_requested.emit()
	elif page_key == "settings":
		settings_requested.emit()
	else:
		page_requested.emit(page_key)


func _on_card_hover_changed() -> void:
	var over := false
	var det := get_global_transform_with_canvas().determinant()
	if not is_zero_approx(det):
		over = Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	for btn in [hide_button, expand_button, quit_button]:
		if is_instance_valid(btn) and (btn.is_hovered() or (btn.has_focus() and UI.is_keyboard_focus_visible())):
			over = true
			break
	if not over:
		for page_key: String in _charm_buttons:
			var charm: Button = _charm_buttons[page_key]
			if charm.is_hovered() or (charm.has_focus() and UI.is_keyboard_focus_visible()):
				over = true
				break
	if over != _card_hovered:
		_card_hovered = over
		if not over and not _hovered_charm_key.is_empty():
			_hovered_charm_key = ""
			_update_reminder_label()
		if over:
			sound_requested.emit("drawer_peek")
		_sync_hover_chrome(false)
		queue_redraw()


func _sync_hover_chrome(instant := false) -> void:
	var util_target := 1.0 if _card_hovered else 0.22
	var tray_alpha := 1.0 if _card_hovered else 0.46
	var reveal_target := 1.0 if _card_hovered else 0.0
	if instant or not is_inside_tree() or not _motion_enabled:
		TweenSlots.kill_tween(self, &"hover_chrome")
		_tray_reveal = reveal_target
		if is_instance_valid(utility_strip):
			utility_strip.modulate.a = util_target
		if is_instance_valid(craft_tray):
			craft_tray.modulate.a = tray_alpha
		queue_redraw()
		return
	var tw := TweenSlots.restart_tween(self, &"hover_chrome")
	var dur := 0.14 if _card_hovered else 0.22
	tw.set_parallel(true)
	if is_instance_valid(utility_strip):
		tw.tween_property(utility_strip, "modulate:a", util_target, dur).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(craft_tray):
		tw.tween_property(craft_tray, "modulate:a", tray_alpha, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(v: float):
		_tray_reveal = v
		queue_redraw(), _tray_reveal, reveal_target, dur).set_trans(Tween.TRANS_SINE)


func apply_environment_context(env: Dictionary) -> void:
	set_environment(
		env.daylight,
		int(env.season),
		int(env.weather),
		float(env.snow_depth),
		int(env.camp_level),
		String(env.get("term_name", "")),
		String(env.get("festival_id", "")),
		String(env.get("event_id", "")),
		Vector4(env.get("phenomena_vec", Vector4.ZERO)),
		Vector4(env.get("phenomena_ext", Vector4.ZERO)),
		float(env.get("wind", 0.0)),
		float(env.get("frost", 0.0))
	)


func set_environment(
	daylight: Vector3,
	season: int,
	weather: int,
	snow_depth := 0.0,
	camp_level := 0,
	term_name := "",
	festival_id := "",
	event_id := "",
	phenomena_vec := Vector4.ZERO,
	phenomena_ext := Vector4.ZERO,
	wind := 0.0,
	frost := 0.0
) -> void:
	var s := clampi(season, 0, 3)
	var w := maxi(0, weather)
	var sn := clampf(snow_depth, 0.0, 1.0)
	var lvl := camp_level if camp_level > 0 else env_camp_level
	var tn := term_name if not term_name.is_empty() else env_term_name
	var fr := clampf(frost, 0.0, 1.0)
	if (
		not env_daylight.is_equal_approx(daylight)
		or env_season != s
		or env_weather != w
		or not is_equal_approx(env_snow_depth, sn)
		or env_camp_level != lvl
		or env_term_name != tn
		or env_festival_id != festival_id
		or env_event_id != event_id
		or not env_phenomena.is_equal_approx(phenomena_vec)
		or not env_phenomena_ext.is_equal_approx(phenomena_ext)
		or not is_equal_approx(env_wind, wind)
		or not is_equal_approx(env_frost, fr)
	):
		env_daylight = daylight
		env_season = s
		env_weather = w
		env_snow_depth = sn
		env_camp_level = lvl
		env_term_name = tn
		env_festival_id = festival_id
		env_event_id = event_id
		env_phenomena = phenomena_vec
		env_phenomena_ext = phenomena_ext
		env_wind = wind
		env_frost = fr
		_sync_env_badges()
		queue_redraw()


func _sync_env_badges() -> void:
	if is_instance_valid(season_icon):
		season_icon.season = env_season
	if is_instance_valid(weather_icon):
		weather_icon.weather = env_weather
		weather_icon.night = env_daylight.x >= 0.5
	if is_instance_valid(level_label):
		level_label.set_level(env_camp_level)
	if is_instance_valid(term_label):
		var show_term := not env_term_name.is_empty()
		term_label.visible = show_term
		if show_term and term_label.text != env_term_name:
			UI.set_copy(term_label, env_term_name)
		if is_instance_valid(almanac_button):
			almanac_button.custom_minimum_size.x = 78.0 if show_term else 46.0


func set_camp_status(resource_text: String, fraction: float, caption: String, yield_text: String = "") -> void:
	var next_frac := clampf(fraction, 0.0, 1.0)
	# Detect water-clock cycle rollover for soft golden completion shimmer
	if _progress_fraction > 0.85 and next_frac < 0.20:
		_pulse_glow = 1.0 if _motion_enabled else 0.0
	_progress_fraction = next_frac
	if yield_amounts.source_text != yield_text:
		yield_amounts.set_value(yield_text)
	yield_amounts.visible = not yield_text.is_empty()
	if resources.source_text != resource_text:
		resources.set_value(resource_text)
		if _resources_hovered:
			queue_redraw()
	progress.value = next_frac * 100.0
	if progress_label.text != caption:
		UI.set_copy(progress_label, caption)
	queue_redraw()


func set_metals_status(metals: int, metal_cap: int) -> void:
	if not is_instance_valid(metals_readout):
		return
	var cap := maxi(1, metal_cap)
	var text := "%s %d/%d" % [Glossary.RESOURCES.metals, metals, cap]
	var full := metals >= cap
	if metals_readout.source_text != text:
		metals_readout.set_value(text)
	if _metals_full != full:
		_metals_full = full
		metals_readout.add_theme_color_override("default_color", Color("8f5c18") if full else Color("5c4e3e"))
		queue_redraw()


func present_reminders(snapshot: Dictionary) -> void:
	_reminder_snapshot = snapshot
	if snapshot.has("metals") or snapshot.has("metal_cap"):
		set_metals_status(int(snapshot.get("metals", 0)), int(snapshot.get("metal_cap", 5)))
	var entries := FloatingReminders.collect(snapshot, _team_kinds.count(TeamStatus.Kind.FAILED))
	_sync_attention_map(entries)
	if _reminders == entries:
		queue_redraw()
		return
	_reminders = entries
	_update_reminder_label()
	queue_redraw()


func _sync_attention_map(entries: Dictionary[String, String]) -> void:
	_attention_map.clear()
	if entries.has("defeated"):
		_attention_map["expedition"] = 2
	if entries.has("achievements"):
		_attention_map["achievements"] = 1
	if entries.has("festival_ritual") or entries.has("expansion") or entries.has("neighbors") or entries.has("metals"):
		_attention_map["camp"] = 1
	if entries.has("caravan"):
		_attention_map["shop"] = 1
	if entries.has("bag"):
		_attention_map["bag"] = 1


func _update_reminder_label() -> void:
	if not is_instance_valid(reminder_label):
		return
	# In-place page-name echo while hovering a dark-cedar craft charm (zero native tooltips!)
	if not _hovered_charm_key.is_empty():
		var name := expedition_button.accessibility_name if _hovered_charm_key == "expedition" else Glossary.page_name(_hovered_charm_key)
		UI.set_copy(reminder_label, name)
		UI.set_ink(reminder_label, UI.SEAL)
		return
	UI.set_ink(reminder_label, Color(0.32, 0.27, 0.21, 1.0))
	if _reminders.is_empty():
		# Idle card center stays transparent to whole-card drag!
		reminder_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		reminder_label.mouse_default_cursor_shape = Control.CURSOR_MOVE
		UI.set_copy(reminder_label, GameText.interface("floating_status.reminders.idle"))
		return
	reminder_label.mouse_filter = Control.MOUSE_FILTER_STOP
	reminder_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var font := reminder_label.get_theme_font("font")
	var font_size := reminder_label.get_theme_font_size("font_size")
	var caption := ""
	for entry: String in _reminders.values():
		var candidate := CopyFormat.meta(caption, entry)
		if UI.Typography.text_width(font, candidate, font_size) > reminder_label.size.x:
			break
		caption = candidate
	UI.set_copy(reminder_label, caption)


func set_expedition_destination(caption: String) -> void:
	if expedition_button.accessibility_name == caption:
		return
	expedition_button.accessibility_name = caption
	if _hovered_charm_key == "expedition":
		_update_reminder_label()


func set_expedition_team_status(team: int, snapshot: Dictionary) -> void:
	if team < 0 or team >= _team_captions.size():
		return
	var kind := TeamStatus.kind(snapshot)
	_team_pies[team].present(snapshot, TeamStatus.is_fighting(snapshot))
	var label := _team_captions[team]
	var caption := "" if snapshot.is_empty() else TeamStatus.label(snapshot)
	if _team_kinds[team] == kind and label.text == caption:
		return
	var defeat_changed := (_team_kinds[team] == TeamStatus.Kind.FAILED) != (kind == TeamStatus.Kind.FAILED)
	_team_kinds[team] = kind
	UI.set_copy(label, caption)
	UI.set_ink(label, UI.SEAL if kind == TeamStatus.Kind.FAILED else UI.INK)
	label.accessibility_name = CopyFormat.meta(Glossary.team_name(team), caption) if not caption.is_empty() else ""
	label.get_parent().visible = not snapshot.is_empty()
	heading.visible = not _has_team_status()
	if defeat_changed:
		present_reminders(_reminder_snapshot)
	queue_redraw()


func clear_team_status() -> void:
	for team in _team_captions.size():
		set_expedition_team_status(team, {})


func _has_team_status() -> bool:
	return not team_a_caption.text.is_empty()


func first_failed_team() -> int:
	for idx in _team_kinds.size():
		if _team_kinds[idx] == TeamStatus.Kind.FAILED:
			return idx
	return 0


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 80.0 or h < 80.0:
		return
	var banner_h := banner.size.y if is_instance_valid(banner) and banner.size.y > 0.0 else 54.0
	var tray_y := craft_tray.position.y if is_instance_valid(craft_tray) and craft_tray.size.y > 0.0 else (h - 28.0)
	var in_activity := _has_team_status()
	var has_defeat := _team_kinds.has(TeamStatus.Kind.FAILED)

	# 1. Lacquered dark-cedar outer frame, recessed handmade washi body, & carved craft drawer shelf
	DioramaArt.draw_lacquer_shell(self, size, banner_h, tray_y, _card_hovered, _tray_reveal)

	# 2. Living Pixel Diorama Window inside upper lacquer aperture
	DioramaArt.draw_diorama(
		self,
		Rect2(3.0, 3.0, w - 6.0, maxf(0.0, banner_h - 3.0)),
		{
			"daylight": env_daylight,
			"season": env_season,
			"weather": env_weather,
			"snow_depth": env_snow_depth,
			"camp_level": env_camp_level,
			"occasion": env_festival_id if not env_festival_id.is_empty() else env_event_id,
			"phenomena": env_phenomena,
			"phenomena_ext": env_phenomena_ext,
			"wind": env_wind,
			"frost": env_frost,
		},
		_anim_t,
		in_activity,
		has_defeat
	)

	# 3. Smoked-lacquer sky backing behind Camp Lv & Almanac/Term shortcuts
	for btn: Button in [camp_button, almanac_button]:
		if not is_instance_valid(btn) or not btn.visible:
			continue
		var r := Rect2(btn.get_global_rect().position - global_position, btn.size)
		var hovered := btn.is_hovered() or (btn.has_focus() and UI.is_keyboard_focus_visible())
		draw_rect(r, Color(0.09, 0.07, 0.055, 0.72 if hovered else 0.46))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1.0), Color(0.95, 0.85, 0.62, 0.28 if hovered else 0.14))

	# 4. Skeuomorphic Pixel Bamboo Water-Clock painted inside Progress rect
	if is_instance_valid(progress) and progress.visible:
		var pr := Rect2(progress.get_global_rect().position - global_position, progress.size)
		DioramaArt.draw_bamboo_clock(self, pr, _progress_fraction, _anim_t, _pulse_glow)

	# 5. Subtle hover highlights for interactive ledger rows (Team / Reminder / Resources / Metals)
	if _team_hovered >= 0 and _team_hovered < _team_captions.size():
		var trow := _team_captions[_team_hovered].get_parent() as Control
		if is_instance_valid(trow) and trow.visible:
			var tr := Rect2(trow.get_global_rect().position - global_position - Vector2(4.0, 1.0), trow.size + Vector2(8.0, 2.0))
			draw_rect(tr, Color(0.62, 0.26, 0.20, 0.08))
	if _reminder_hovered and is_instance_valid(reminder_label) and not _reminders.is_empty() and _hovered_charm_key.is_empty():
		var rr := Rect2(reminder_label.get_global_rect().position - global_position - Vector2(3.0, 0.0), Vector2(minf(reminder_label.size.x, 220.0) + 6.0, reminder_label.size.y))
		draw_rect(rr, Color(0.62, 0.26, 0.20, 0.07))
	if _resources_hovered and is_instance_valid(resources) and not resources.source_text.is_empty():
		var rpos := resources.get_global_rect().position - global_position
		var pad := 4.0
		var cw := minf(resources.get_content_width(), resources.size.x)
		var rr := Rect2(rpos.x - pad, rpos.y - 1.0, cw + 2.0 * pad, resources.size.y + 2.0)
		draw_rect(Rect2(rr.position + Vector2(0.0, 1.0), rr.size), Color(0.14, 0.10, 0.05, 0.09))
		draw_rect(rr, Color("fbf6ea"))
		draw_rect(Rect2(rr.position.x + 1.0, rr.position.y, rr.size.x - 2.0, 1.0), Color(1.0, 0.99, 0.96, 0.88))
	if is_instance_valid(metals_readout) and not metals_readout.source_text.is_empty() and (_metals_full or _metals_hovered):
		var mpos := metals_readout.get_global_rect().position - global_position
		var mcw := minf(metals_readout.get_content_width(), metals_readout.size.x)
		var mr := Rect2(mpos.x + metals_readout.size.x - mcw - 5.0, mpos.y - 1.0, mcw + 10.0, metals_readout.size.y + 2.0)
		if _metals_full:
			var glow := 0.14 + 0.08 * sin(_anim_t * 3.0)
			draw_rect(mr, Color(0.92, 0.72, 0.28, glow + (0.10 if _metals_hovered else 0.0)))
			draw_rect(Rect2(mr.position.x + 1.0, mr.position.y, mr.size.x - 2.0, 1.0), Color(0.98, 0.86, 0.50, 0.55))
		elif _metals_hovered:
			draw_rect(mr, Color("fbf6ea"))

	# 6. Craft Drawer Charm Hover Glow & Attention Dots
	DioramaArt.draw_charm_accents(
		self,
		global_position,
		_charm_buttons,
		_hovered_charm_key,
		_attention_map,
		_anim_t,
		_tray_reveal
	)


func finish_session_reset(_snapshot: Dictionary) -> void:
	clear_team_status()
