extends VBoxContainer
## One match, from choosing a board to comparing both players' times.
signal action(key: String, args: Dictionary)
signal settings_requested
signal lobby_visible(show: bool)

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Battle = preload("res://scripts/views/expedition/battle/expedition_battle.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const Actor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const CareerTree = preload("res://scripts/views/residence/career/career_tree.gd")
const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const SLOTS := ["weapon", "armor", "trinket"]
const INK := Color("342820")
const MUTED := Color("725738")
const RED := Color("983c26")
const GREEN := Color("31604c")

var _data := {}
var _cat := {}
var _room := {}
var _lib := Library.new(true)
var _body: VBoxContainer
var _status: Label
var _title: Label
var _refresh: Button
var _steps: Array[Label] = []
var _screen := ""
var _phase := ""
var _stage := 0
var _picked := ""
var _source := -1
var _slot := ""
var _board: Battle
var _detail: Label
var _motion := true
var _invite: LineEdit
var _buttons := {}
var _commit: Button
var _opponent: Label
var _map_name: Label
var _map_stats: Label
var _map_hint: Label
var _watch_caption: Label
var _stop_replay: Button
var _watched_wave := -1


func _ready() -> void:
	UI.set_spacing(self, 10)
	var top := _row(self, 18)
	top.custom_minimum_size.y = 44
	_title = _label(top, _t("title"), 21, RED)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	for key in ["room", "ban", "plan", "finish"]:
		_steps.append(_label(top, _t(key), 15, MUTED))
	_refresh = _button(top, _t("refresh"), _emit.bind("info"), false, "Refresh")
	_refresh.hide()
	_body = _stack(self)
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	_status = _label(self, "", 14, RED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.custom_minimum_size.y = 22


func _t(key: String) -> String:
	var path := "race." + key
	return GameText.battle_ui(path)


func owns_board_input(point: Vector2) -> bool:
	return _phase in ["plan", "watch"] and is_instance_valid(_board) and _board.get_global_rect().has_point(point)


func handle_back() -> bool:
	if _phase == "watch":
		if bool(_data.get("live_watch", false)):
			return false
		_emit("stop")
		return true
	if _phase == "done":
		_emit("room_lobby")
		return true
	if _phase in ["closed", "error"]:
		_emit("leave")
		return true
	# Closing an active room keeps its seat and unsubmitted arrangement.
	return false


func _notice(message: String) -> void:
	UI.set_copy(_status, message)


func _row(parent: Control, gap := 10) -> HBoxContainer:
	var box := HBoxContainer.new()
	UI.set_spacing(box, gap)
	parent.add_child(box)
	return box

func _stack(parent: Control, gap := 10) -> VBoxContainer:
	var box := VBoxContainer.new()
	UI.set_spacing(box, gap)
	parent.add_child(box)
	return box

func _paper(parent: Control, ratio := 1.0, tint := "f6eedb") -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.size_flags_vertical = SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = ratio
	UI.set_panel_style(card, UI.box(tint, tint, 6, 18))
	parent.add_child(card)
	var inside := _stack(card, 12)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	return inside

func _label(parent: Control, caption: String, px := 15, color := INK, wrap := false) -> Label:
	var label := Label.new()
	UI.Typography.apply(label, &"heading" if px >= 18 else &"body", px)
	UI.set_ink(label, color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(label, caption)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, callback: Callable, primary := false, key := "") -> Button:
	var btn := Button.new()
	if not key.is_empty():
		btn.name = key
	UI.set_copy(btn, caption)
	if primary:
		UI.style_war_order_button(btn, "vermilion", 12, 6)
	else:
		UI.style_cedar_slip_button(btn, 10, 5)
	btn.custom_minimum_size.y = 35
	btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func _emit(key: String, args: Dictionary = {}) -> void:
	action.emit(key, args)

func _portrait(parent: Control, id: String, extent := 48) -> void:
	var actor := Actor.new()
	actor.custom_minimum_size = Vector2(extent, extent)
	actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actor.max_display_size = Vector2(extent - 4, extent - 4)
	actor.preserve_relative_size = false
	actor.focus_idle_camera = true
	actor.ground_ratio = 0.96
	actor.scale_step = 0.25
	actor.set_visual(_lib, _cat.heroes[id].visual, Actor.VisualMode.IDLE)
	actor.set_motion_enabled(_motion)
	parent.add_child(actor)

func set_motion_enabled(value: bool) -> void:
	_motion = value
	if is_instance_valid(_board):
		_board.set_motion_enabled(value)
	for child in find_children("*", "Control", true, false):
		if child is Actor:
			child.set_motion_enabled(value)


func present(data: Dictionary) -> void:
	_data = data
	_cat = data.catalog
	_room = data.room
	_phase = str(_room.get("phase", "login" if data.user.is_empty() else "lobby"))
	if data.get("restoring", false):
		_phase = "restoring"
	elif int(data.watch) >= 0:
		_phase = "watch"
	elif _phase == "done" and bool(data.get("room_lobby", false)):
		_phase = "room_lobby"
	var heading := _t("title")
	if not _room.is_empty():
		var parts := [_t("number") % _room.code, _cat.maps[str(int(_room.stage))]]
		if _room.get("names", []).size() == 2:
			parts.append(_t("versus") % _room.names[1 - int(_room.seat)])
		heading = CopyFormat.join_meta(parts)
	UI.set_copy(_title, heading)
	var current := 0
	if _phase == "ban":
		current = 1
	elif _phase == "plan":
		current = 2
	elif _phase in ["running", "watch", "done"]:
		current = 3
	for i in _steps.size():
		UI.set_ink(_steps[i], RED if i == current else (GREEN if i < current else MUTED))
		UI.Typography.apply(_steps[i], &"heading" if i == current else &"body", 17 if i == current else 15)
	_notice(_t(data.message) if not data.message.is_empty() and _phase != "restoring" else "")
	_refresh.visible = data.message in ["network", "missing", "already", "busy", "invalid", "turn", "closed"]
	var live_watch := bool(data.get("live_watch", false))
	var screen := str([_phase, data.user, _room.get("code", ""), _room.get("round", 1),
		_room.get("bans", []), _room.has("mine"), data.watch, live_watch, _room.get("present", []), _room.get("offer", {}), data.get("stats", {})])
	if _screen != screen:
		_screen = screen
		_rebuild()
	if _phase == "plan":
		_update_plan()
	elif _phase == "watch" and is_instance_valid(_stop_replay):
		_stop_replay.visible = not live_watch
		UI.set_copy(_stop_replay, _t("scoreboard"))
	var step3 := "fighting" if _phase == "watch" and live_watch else (_phase if _phase in ["running", "watch", "done"] else "finish")
	UI.set_copy(_steps[3], _t(step3))
	var busy := not str(data.get("pending", "")).is_empty()
	var opponent_here := _opponent_present()
	for key in ["Create", "Join", "CancelRoom", "Leave", "Return", "LeaveRoom", "ViewLast"]:
		var btn := _body.find_child(key, true, false) as Button
		if btn != null:
			btn.disabled = busy
	for key in ["RematchPlan", "RematchBan", "AcceptOffer"]:
		var btn := _body.find_child(key, true, false) as Button
		if btn != null:
			btn.disabled = busy or not opponent_here
	if _phase in ["lobby", "room_lobby"]:
		if _invite != null:
			_invite.editable = not busy
		for btn: Button in _buttons.values():
			btn.disabled = busy or _room.has("offer")
		var rand_btn := _body.find_child("Random", true, false) as Button
		if rand_btn != null:
			rand_btn.disabled = busy or _room.has("offer")
	if is_instance_valid(_commit):
		_commit.disabled = busy or (_phase == "ban" and _picked.is_empty())


func _opponent_present() -> bool:
	if _room.is_empty():
		return false
	var present: Array = _room.get("present", [])
	if present.size() != 2:
		return _room.get("names", []).size() == 2
	return bool(present[1 - int(_room.seat)])


func _rebuild() -> void:
	_buttons.clear()
	_picked = ""
	_slot = ""
	_source = -1
	_board = null
	_commit = null
	_invite = null
	_watched_wave = -1
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	lobby_visible.emit(_phase in ["login", "lobby", "wait", "room_lobby"])
	match _phase:
		"restoring":
			_label(_paper(_body), _t("auto_login"), 18, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		"login", "lobby", "wait", "room_lobby":
			_lobby()
		"ban":
			_ban()
		"plan":
			_planning()
		"watch":
			_watch()
		"done":
			_results()
		"closed", "error", "running":
			var card := _paper(_body)
			_label(card, _t(_phase + "_body"), 18, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if _phase != "running":
				_button(card, _t("return"), _emit.bind("leave"), true, "Return")


func _lobby() -> void:
	var row := _row(_body, 16)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var left := _stack(row, 8)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	var caption := _row(left)
	_map_name = _label(caption, "", 20)
	_map_name.name = "MapName"
	_map_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_map_stats = _label(caption, "", 15, GREEN)
	_new_board(left)
	_board.set_camera_enabled(false)
	_board.mouse_filter = MOUSE_FILTER_IGNORE
	_map_hint = _label(left, "", 16, GREEN, true)
	_map_hint.name = "MapHint"
	_map_hint.custom_minimum_size.y = 28
	_map_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.move_child(_map_hint, 1)
	# Dojo visitors walk across the foot of the map. Keep both text and controls clear.
	var walkway := Control.new()
	walkway.custom_minimum_size.y = 74
	walkway.mouse_filter = MOUSE_FILTER_IGNORE
	left.add_child(walkway)
	var right := _paper(row)
	right.get_parent().custom_minimum_size.x = 425
	right.get_parent().size_flags_horizontal = SIZE_FILL
	UI.set_spacing(right, 10)
	if _phase == "wait":
		_show_map(int(_room.stage))
		_wait_for_player(right)
		return
	var pick_row := _row(right)
	_label(pick_row, _t("choose"), 19).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(pick_row, _t("random"), _random_map, false, "Random")
	var grid := GridContainer.new()
	grid.columns = 3
	UI.set_spacing(grid, 7)
	right.add_child(grid)
	for key: String in _cat.maps:
		var n := int(key)
		var button := _button(grid, _cat.maps[key], _select_map.bind(n), false, "Stage%d" % n)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 36
		_buttons[n] = button
	var initial_stage := int(_room.stage) if _phase == "room_lobby" and _buttons.has(int(_room.stage)) else (_stage if _buttons.has(_stage) else int(_buttons.keys()[0]))
	_select_map(initial_stage)
	if _phase == "room_lobby":
		var other := 1 - int(_room.seat)
		var here := _opponent_present()
		var opp_name := str(_room.names[other]) if _room.get("names", []).size() == 2 else ""
		_label(right, (_t("opponent_present") % opp_name) if here else _t("opponent_left"), 16, GREEN if here else RED, true)
		if here and _room.has("offer"):
			var offer: Dictionary = _room.offer
			_select_map(int(offer.stage))
			var invited := int(offer.seat) == other
			_label(right, _t("invited" if invited else "inviting") % [_cat.maps[str(_stage)], _t("rematch_" + str(offer.mode))], 16, GREEN, true)
			if invited:
				_button(right, _t("accept_offer"), _rematch.bind(str(offer.mode), true), true, "AcceptOffer").custom_minimum_size.y = 44
		else:
			_button(right, _t("rematch_plan"), _rematch.bind("plan"), true, "RematchPlan").custom_minimum_size.y = 44
			_button(right, _t("rematch_ban"), _rematch.bind("ban"), false, "RematchBan").custom_minimum_size.y = 42
		var bottom := _row(right)
		_button(bottom, _t("view_last"), _emit.bind("show_results"), false, "ViewLast").size_flags_horizontal = SIZE_EXPAND_FILL
		_button(bottom, _t("leave_room"), _emit.bind("leave"), false, "LeaveRoom").size_flags_horizontal = SIZE_EXPAND_FILL
		return
	if _phase == "login":
		_label(right, _t("login_required"), 15, MUTED, true)
		_button(right, _t("settings_login"), settings_requested.emit, true, "GoToSettings")
	else:
		_button(right, _t("create"), _create, true, "Create").custom_minimum_size.y = 46
		_label(right, _t("join_by_code"), 17)
		var enter := _row(right)
		_invite = LineEdit.new()
		_invite.name = "invite"
		_invite.placeholder_text = _t("invite")
		_invite.max_length = 6
		_invite.custom_minimum_size.y = 42
		_invite.size_flags_horizontal = SIZE_EXPAND_FILL
		enter.add_child(_invite)
		_invite.text_submitted.connect(func(_input_text: String): _join())
		var join := _button(enter, _t("paste_join"), _join, false, "Join")
		join.custom_minimum_size.x = 119
		_invite.text_changed.connect(func(value: String):
			UI.set_copy(join, _t("paste_join" if value.strip_edges().is_empty() else "join")))
	_rules(right)


func _rules(parent: Control) -> void:
	var rules := _paper(parent, 1.0, "eae0c8")
	UI.set_spacing(rules, 6)
	for rule: Array in [["party", _t("step_2")], ["armor", _t("fair") % CopyFormat.level(int(_cat.rules.level))], ["speed", _t("step_3")]]:
		var line := _row(rules, 9)
		line.add_child(UI.icon_rect(rule[0], 18))
		_label(line, rule[1], 15, INK, true).size_flags_horizontal = SIZE_EXPAND_FILL


func _map_tactic(n: int) -> String:
	return str(_cat.rules.tactics[str(n)].hint)


func _show_map(n: int) -> void:
	var preview := GameCatalogView.expedition_enemy_preview(n - 1)
	UI.set_copy(_map_name, _cat.maps[str(n)])
	UI.set_copy(_map_hint, _map_tactic(n))
	UI.set_copy(_map_stats, _t("preview") % [int(preview.waves), preview.units.size()])
	_board.set_snapshot(preview)
	_board.reset_camera()


func _select_map(n: int) -> void:
	_stage = n
	for key: int in _buttons:
		var choice: Button = _buttons[key]
		Sheet.style_button(choice, n == key, true)
		choice.disabled = n == key
	_show_map(n)
	var stats: Dictionary = _data.get("stats", {}).get(str(n), {})
	if not stats.is_empty():
		var recent := PackedStringArray()
		for outcome: String in stats.recent:
			recent.append(_t("result_" + outcome))
		var best := _t("time") % (float(stats.best) / 60.0) if int(stats.best) > 0 else _t("failed")
		UI.set_copy(_map_stats, _t("record") % [int(stats.games), int(stats.wins), best, " ".join(recent)])


func _random_map() -> void:
	var options := _buttons.keys()
	options.erase(_stage)
	if not options.is_empty():
		_select_map(int(options.pick_random()))


func _create() -> void:
	_emit("create", {"stage": _stage})


func _rematch(mode: String, accept := false) -> void:
	_emit("rematch", {"mode": mode, "stage": _stage, "accept": accept})


func _join() -> void:
	var code := _invite.text.strip_edges().to_upper()
	if code.is_empty():
		code = DisplayServer.clipboard_get().strip_edges().to_upper()
	if code.length() != 6:
		_notice(_t("code_invalid"))
		return
	for letter in code:
		if not "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains(letter):
			_notice(_t("code_invalid"))
			return
	if _invite.text.is_empty():
		_invite.insert_text_at_caret(code)
	_emit("join", {"code": code})


func _wait_for_player(right: Control) -> void:
	_label(right, _t("wait"), 21, GREEN).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(right, _room.code, 42, RED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(right, _t("share"), 16, MUTED, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(right, _t("copy"), _copy, true, "CopyCode").custom_minimum_size.y = 48
	_button(right, _t("cancel"), _emit.bind("confirm_leave"), false, "CancelRoom")
	_label(right, _t("resume"), 14, MUTED, true)
	_rules(right)


func _copy() -> void:
	DisplayServer.clipboard_set(_room.code)
	_notice(_t("copied"))


func _build_info(hero: Dictionary) -> String:
	var technique := Sheet.skill_value(hero.tech_text, hero.tech_rank) if hero.effect.is_empty() else CareerTree.technique(hero.job, hero.effect)
	return "\n".join([CopyFormat.meta(hero.role, hero.branch), CopyFormat.meta(hero.duty, technique),
		CopyFormat.meta(hero.ultimate, Sheet.skill_value(hero.ult_text, hero.ult_rank)),
		CopyFormat.meta(hero.passive, Sheet.skill_value(hero.passive_text))])


func _show_build(hero: Dictionary) -> void:
	UI.set_copy(_detail, _t("build") % [hero.name, hero.branch, hero.duty, hero.ultimate, hero.passive])


func _restore_detail() -> void:
	if not is_instance_valid(_detail) or not _detail.is_inside_tree(): return
	if _phase == "ban":
		if _picked.is_empty(): UI.set_copy(_detail, _t("ban_help"))
		else: _show_build(_cat.heroes[_picked])
	elif _source >= 0:
		var item: Dictionary = _data.preview.equipment[_source][_slot]
		UI.set_copy(_detail, _gear_info(item) + "\n" + _t("swap_next") % _t(_slot))
	else:
		UI.set_copy(_detail, _t("resume" if _room.has("mine") else "swap_help"))


func _card_label(id: String) -> String:
	var hero: Dictionary = _cat.heroes[id]
	var signature: String = hero.get("signature", "")
	if not signature.is_empty(): return signature
	var copies: Array = []
	for other: String in _cat.jobs[hero.job]:
		var entry: Dictionary = _cat.heroes[other]
		if entry.visual == hero.visual and str(entry.get("signature", "")).is_empty():
			copies.append(other)
	if copies.size() < 2: return hero.duty
	return _t("same_build") % [copies.find(id) + 1, copies.size()]


func _ban_title(id: String) -> String:
	return CopyFormat.meta(_cat.heroes[id].name, _card_label(id))


func _ban() -> void:
	var turn: bool = int(_room.seat) == _room.bans.size()
	var row := _row(_body)
	_label(row, _t("your_ban" if turn else "their_ban"), 19, RED).size_flags_horizontal = SIZE_EXPAND_FILL
	if not _room.bans.is_empty():
		_label(row, _t("banned") % _ban_title(_room.bans[0]), 16, RED)
	_button(row, _t("leave"), _emit.bind("confirm_leave"), false, "Leave")
	var columns := _row(_body, 8)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	for key: String in _cat.jobs:
		var column := _stack(columns, 5)
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(column, _cat.heroes[_cat.jobs[key][0]].role, 16, GREEN).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for id: String in _cat.jobs[key]:
			var hero: Dictionary = _cat.heroes[id]
			var btn := _button(column, "", _pick.bind(id), false, "Ban_" + id)
			btn.size_flags_vertical = SIZE_EXPAND_FILL
			btn.custom_minimum_size.y = 62
			btn.accessibility_name = _ban_title(id)
			btn.accessibility_description = _build_info(hero)
			btn.mouse_entered.connect(_show_build.bind(hero))
			btn.mouse_exited.connect(_restore_detail)
			btn.disabled = id in _room.bans
			var tile := _row(btn, 4)
			tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tile.offset_left = 6
			tile.mouse_filter = MOUSE_FILTER_IGNORE
			_portrait(tile, id, 56)
			var text := _stack(tile, 0)
			text.alignment = BoxContainer.ALIGNMENT_CENTER
			text.mouse_filter = MOUSE_FILTER_IGNORE
			text.size_flags_horizontal = SIZE_EXPAND_FILL
			_label(text, hero.name, 16).clip_text = true
			_label(text, _t("excluded") if btn.disabled else _card_label(id), 13, RED if btn.disabled else MUTED).clip_text = true
			for child: Control in tile.find_children("*", "Control", true, false): child.mouse_filter = MOUSE_FILTER_IGNORE
			if btn.disabled:
				tile.modulate.a = 0.48
			_buttons[id] = btn
	var rail := _row(_body)
	rail.custom_minimum_size.y = 48
	_detail = _label(rail, _t("ban_help"), 15, MUTED, true)
	_detail.size_flags_horizontal = SIZE_EXPAND_FILL
	if turn:
		_commit = _button(rail, _t("confirm_ban"), _confirm_ban, true, "Ban")
		_commit.custom_minimum_size.x = 170


func _pick(id: String) -> void:
	if _data.get("pending", "") == "ban":
		return
	if not _picked.is_empty():
		UI.style_cedar_slip_button(_buttons[_picked], 10, 5)
		_tint_ban(_buttons[_picked], false)
	_picked = id
	UI.style_war_order_button(_buttons[id], "vermilion", 10, 5)
	_tint_ban(_buttons[id], true)
	var hero: Dictionary = _cat.heroes[id]
	_show_build(hero)
	if _commit != null:
		_commit.disabled = false
		UI.set_copy(_commit, _t("ban_target") % _ban_title(id))


func _tint_ban(button: Button, picked: bool) -> void:
	for label: Label in button.find_children("*", "Label", true, false):
		UI.set_ink(label, UI.IVORY if picked else (INK if label.get_index() == 0 else MUTED))


func _confirm_ban() -> void:
	if not _picked.is_empty():
		_emit("ban", {"hero": _picked})


func _new_board(parent: Control) -> void:
	_board = Battle.new()
	_board.name = "RaceBoard"
	_board.reserve_bench_space = false
	_board.size_flags_horizontal = SIZE_EXPAND_FILL
	_board.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(_board)
	_board.set_motion_enabled(_motion)


func _planning() -> void:
	var rules: Dictionary = _cat.rules
	var header := _row(_body)
	_label(header, _t("normalized") % [CopyFormat.level(int(rules.level)), Sheet.gear_quality_name(_data.preview.gear_quality), _data.preview.gear_rank], 15, GREEN).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(header, _t("leave"), _emit.bind("confirm_leave"), false, "Leave")
	var row := _row(_body, 14)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var field := _stack(row, 10)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	_new_board(field)
	_board.deployment_drop_requested.connect(_move)
	_board.deployment_recall_requested.connect(func(_hero: String): _notice(_t("keep_five")))
	_board.deployment_feedback.connect(_notice)
	var hint := _map_tactic(int(_room.stage))
	if not hint.is_empty():
		_label(field, hint, 15, GREEN, true)
	_label(field, _t("move"), 15, MUTED, true)
	var right := _stack(row, 8)
	right.custom_minimum_size.x = 464
	_label(right, _t("shared"), 17, GREEN)
	var grid := GridContainer.new()
	grid.columns = 4
	UI.set_spacing(grid, 6, 7)
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(grid)
	for k in ["hero", "weapon", "armor", "trinket"]:
		_label(grid, _t(k), 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 5:
		var id := str(_room.heroes[i])
		var hero: Dictionary = _cat.heroes[id]
		var unit := _row(grid, 4)
		unit.size_flags_vertical = SIZE_EXPAND_FILL
		unit.custom_minimum_size.x = 146
		_portrait(unit, id, 44)
		var text := _stack(unit, 0)
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		text.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(text, hero.name, 15).clip_text = true
		var talent: String = hero.get("signature", "")
		_label(text, CopyFormat.meta(hero.role, hero.duty if talent.is_empty() else talent), 13, MUTED).clip_text = true
		unit.accessibility_description = _build_info(hero)
		unit.mouse_entered.connect(_show_build.bind(hero))
		unit.mouse_exited.connect(_restore_detail)
		unit.mouse_filter = MOUSE_FILTER_STOP
		for child: Control in unit.find_children("*", "Control", true, false): child.mouse_filter = MOUSE_FILTER_IGNORE
		for key: String in SLOTS:
			var btn := _button(grid, "", _select_gear.bind(key, i), false, key + str(i))
			btn.custom_minimum_size = Vector2(96, 41)
			btn.size_flags_horizontal = SIZE_EXPAND_FILL
			btn.size_flags_vertical = SIZE_SHRINK_CENTER
			btn.mouse_entered.connect(_preview_gear.bind(btn))
			btn.mouse_exited.connect(_restore_detail)
			_buttons[key + str(i)] = btn
	_detail = _label(right, _t("swap_help"), 15, MUTED, true)
	_detail.custom_minimum_size.y = 66
	var actions := _row(right)
	_opponent = _label(actions, "", 14, MUTED)
	_opponent.size_flags_horizontal = SIZE_EXPAND_FILL
	if _room.has("mine"):
		_label(actions, _t("locked"), 16, GREEN)
		UI.set_copy(_detail, _t("resume"))
	else:
		_commit = _button(actions, _t("lock"), _emit.bind("lock"), true, "Lock")
		_commit.custom_minimum_size = Vector2(180, 46)


func _move(hero: String, cell: Vector2i) -> void:
	if not _room.has("mine"):
		_emit("move", {"hero": hero, "x": cell.x, "y": cell.y})


func _preview_gear(button: Button) -> void:
	if _source < 0: UI.set_copy(_detail, button.accessibility_description)


func _gear_info(item: Dictionary) -> String:
	var stat_key := "effect_" + str(item.stat)
	var series_key := "effect_" + str(item.series)
	var flat := GameText.gear_workshop("flat") % [GameText.gear_workshop(stat_key), item.amount]
	var progress := GameText.gear_workshop("set_progress") % [item.name, item.count]
	var kind := GameText.gear_workshop(series_key)
	var effect := GameText.gear_workshop("set_value") % [kind, String.num(item.bp / 100.0, 2).trim_suffix(".0")] if item.bp else CopyFormat.meta(kind, GameText.gear_workshop("set_next"))
	return CopyFormat.meta(flat, CopyFormat.meta(progress, effect))


func _update_plan() -> void:
	var locked: bool = _room.has("mine") or _data.get("pending", "") == "lock"
	_board.set_camera_enabled(not locked)
	_board.set_snapshot(_data.preview)
	UI.set_copy(_opponent, _t("other_ready" if _room.locked[1-int(_room.seat)] else "other_plan"))
	for i in 5:
		for key: String in SLOTS:
			var btn: Button = _buttons[key + str(i)]
			var item: Dictionary = _data.preview.equipment[i][key]
			var selected := _source == i and _slot == key
			btn.disabled = locked
			UI.set_copy(btn, _t("active_set") % [item.name, item.count] if item.bp else item.name)
			btn.accessibility_description = _gear_info(item)
			if selected:
				UI.style_war_order_button(btn, "vermilion", 8, 5)
			else:
				UI.style_cedar_slip_button(btn, 8, 5)
			btn.modulate.a = 0.55 if not _slot.is_empty() and _slot != key else 1.0


func _select_gear(key: String, i: int) -> void:
	if _slot == key and _source >= 0:
		var prior := _source
		_source = -1
		_slot = ""
		UI.set_copy(_detail, _t("swap_help"))
		var order: Array = _data.plan.gear[key]
		var series: Array = _cat.rules.gear[key]
		if prior == i:
			_update_plan()
		elif series[int(order[prior])] == series[int(order[i])]:
			UI.set_copy(_detail, _t("same_style"))
			_update_plan()
		else:
			_emit("swap", {"slot": key, "a": prior, "b": i})
		return
	_slot = key
	_source = i
	var item: Dictionary = _data.preview.equipment[i][key]
	UI.set_copy(_detail, _gear_info(item) + "\n" + _t("swap_next") % _t(key))
	_update_plan()


func _watch() -> void:
	var bar := _row(_body)
	_watch_caption = _label(bar, _room.names[int(_data.watch)], 17, RED)
	_watch_caption.size_flags_horizontal = SIZE_EXPAND_FILL
	_stop_replay = _button(bar, _t("scoreboard"), _emit.bind("stop"), true, "StopReplay")
	_stop_replay.visible = not bool(_data.get("live_watch", false))
	_new_board(_body)

func present_frame(snapshot: Dictionary) -> void:
	if _board == null or _data.get("watch", -1) < 0:
		return
	_board.set_snapshot(snapshot)
	if _watched_wave != int(snapshot.wave):
		_watched_wave = int(snapshot.wave)
		UI.set_copy(_watch_caption, _t("wave") % [_room.names[int(_data.watch)], _watched_wave + 1, int(snapshot.waves)])

func _results() -> void:
	var winner := int(_room.winner)
	var msg := _t("neither" if winner == -2 else "draw") if winner < 0 else _t("winner") % _room.names[winner]
	_label(_body, msg, 24, RED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := _row(_body, 14)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	for i in 2:
		var side := _paper(row, 1.0, "f2e5c8" if i == winner else "f6eedb")
		var score: Dictionary = _room.scores[i]
		_label(side, CopyFormat.meta(_t("self" if i == int(_room.seat) else "opponent"), _room.names[i]), 20)
		_label(side, _t("time") % (float(score.ticks) / 60.0) if score.clear else _t("failed"), 24, GREEN)
		for w in score.splits.size():
			_label(side, _t("split") % [w+1, float(score.splits[w])/60.0], 14, MUTED)
		_button(side, _t("replay"), _emit.bind("replay", {"seat": i}), false, "Replay" + str(i))
	if winner >= 0 and _room.scores[1-winner].clear:
		var lead := (float(_room.scores[1-winner].ticks) - float(_room.scores[winner].ticks)) / 60.0
		_label(_body, _t("lead") % lead, 18, GREEN).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(_body, _t("timing"), 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _room.has("offer") and int(_room.offer.seat) != int(_room.seat):
		_label(_body, _t("invited") % [_cat.maps[str(int(_room.offer.stage))], _t("rematch_" + str(_room.offer.mode))], 16, GREEN, true)
	var footer := _row(_body)
	var back_btn := _button(footer, _t("return"), _emit.bind("room_lobby"), true, "Return")
	back_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	var leave_btn := _button(footer, _t("leave_room"), _emit.bind("leave"), false, "LeaveRoom")
	leave_btn.size_flags_horizontal = SIZE_EXPAND_FILL
