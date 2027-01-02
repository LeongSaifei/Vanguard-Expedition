extends VBoxContainer
## Browse a saved formation without changing the active team or its drop timer.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const Actor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const Format = preload("res://scripts/contracts/copy_format.gd")
const DROP_SECONDS := 300
const EQUIPMENT_HOURLY := 3600 / DROP_SECONDS
const MATERIAL_HOURLY := 3600 / (DROP_SECONDS * 2)
var model: RefCounted
var team: int
var submit: Callable
var pending := ""
var feedback := ""
var focus_id := ""
var settings := false
var update := {}
var clock_label: Label
var space_warning: Label
var progress: ProgressBar
var last_tick := -1
var scroll_count := 0
var manage := false
var library: RefCounted
var motion := true
var records_scroll := 0
var material_filter := ""
var drop_info := {}
var waiting_slot := ""
var reset_warning: Label

signal record_selected(id: String)


func setup(source: RefCounted, which: int, send: Callable) -> void:
	model = source
	team = which
	submit = send
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(self, 12)
	_render()


func _t(key: String) -> String:
	var entry := "cert." + key
	return GameText.five_class(entry)


func _team(_index: int) -> String:
	return GameText.five_class("drop.team0")


func _line(parent: Control, text: String, px := 15, ink := UI.INK, wrap := false) -> Label:
	var label := Sheet.label(parent, text, &"heading" if px >= 19 else &"body", px, ink, wrap)
	if wrap: label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button(parent: Control, text: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	parent.add_child(button)
	UI.set_copy(button, text)
	Sheet.style_button(button, false, true)
	button.custom_minimum_size = Vector2(86, 36)
	button.pressed.connect(callback)
	if primary: UI.style_seal_button(button)
	return button


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	reset_warning = null
	clock_label = null
	progress = null
	last_tick = -1
	var book: Dictionary = model.class_certificates(team)
	var state: Dictionary = model.idle_status(team, focus_id)
	if not state.unlocked:
		_empty(self, GameText.five_class("drop.squad_locked"))
		return
	manage = not model.state.camp_hub.has("guide_tasks") or "stage_004" in model.state.cleared
	if manage and settings:
		_settings()
		return
	if focus_id.is_empty():
		focus_id = book.active if book.selected.has(book.active) else ""
		if focus_id.is_empty() and not book.selected.is_empty(): focus_id = book.selected.keys().back()
	var row := Sheet.line(self, 16)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var rail := Sheet.paper(row, Sheet.CREAM, 14, 14)
	rail.custom_minimum_size.x = 285
	var left := Sheet.column(rail, 10)
	var right := Sheet.column(row, 11)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	var header := Sheet.line(left)
	header.add_child(UI.icon_rect("inscription", 20))
	_line(header, _t("log"), 19, Sheet.PINE)
	Sheet.space(header)
	if manage: _button(header, _t("settings"), _toggle_settings)
	if not manage: _line(left, _t("locked_short"), 14, Sheet.MUTED_INK)
	if manage and state.number >= 61 and model.state.five_class.drops.preferences[team] == "":
		_line(left, _t("gold_reminder"), 14, UI.SEAL, true)
	if state.number > 0:
		var banner := Sheet.paper(left, Sheet.PINE, 13, 10)
		Sheet._waves(banner, Color(0.98, 0.86, 0.63, 0.17), 100, 12)
		var status := Sheet.column(banner, 5)
		var run := Sheet.line(status)
		_line(run, _t("next") if focus_id == book.active else _t("active_other") % state.number, 16, UI.IVORY)
		Sheet.space(run)
		clock_label = _line(run, "", 18, Sheet.BRASS)
		clock_label.name = "DropClock"
		progress = ProgressBar.new()
		progress.max_value = DROP_SECONDS
		progress.custom_minimum_size.y = 6
		progress.show_percentage = false
		Sheet.apply_style(progress, {"background":Sheet.surface(Color("#173831"), 0, 0, false), "fill":Sheet.surface(Sheet.BRASS, 0, 0, false)})
		status.add_child(progress)
		space_warning = _line(status, "", 14, UI.IVORY, true)
		last_tick = -1
		_process(0)
		if focus_id != book.active: Sheet.clickable(banner, _select.bind(str(book.active)))
	elif not book.selected.is_empty():
		_line(left, _t("inactive"), 16, Sheet.MUTED_INK)
	_selectors(left, book)
	if manage and state.number > 0: _scrolls(left)
	if not feedback.is_empty(): _line(right, feedback, 15, Sheet.PINE, true)
	var info := _preview(focus_id)
	if not info.is_empty() and manage and model.state.get("camp_hub", {}).has("guide_tasks") and not has_meta("previewed"):
		set_meta("previewed", true)
		_record_preview.call_deferred()
	if not book.selected.has(focus_id):
		if info.is_empty():
			_empty(right, _t("none"))
		else:
			_line(right, _t("focus_number") % info.stage, 20, Sheet.PINE)
			_empty(right, _t("unrecorded"))
			_drops(right, info)
	else:
		_detail(right, book, info)


func _empty(parent: Control, text: String) -> void:
	var stage := Control.new()
	stage.clip_contents = true
	stage.custom_minimum_size.y = 162
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(stage)
	var scene := Habitat.new()
	stage.add_child(scene)
	stage.resized.connect(_crop_scene.bind(stage, scene))
	scene.configure("Ranger", true, false, false, "collected", 2)
	scene.set_motion_enabled(motion)
	var copy := _line(parent, text, 16, Sheet.MUTED_INK, true)
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _preview(id: String) -> Dictionary:
	if id.is_empty(): return {}
	if not drop_info.has(id): drop_info[id] = model.idle_preview(team, id)
	return drop_info[id]


func _select(id: String) -> void:
	if material_filter != "" and not _preview(id).get("materials", {}).has(material_filter): material_filter = ""
	focus_id = id
	scroll_count = 0
	pending = ""
	feedback = ""
	record_selected.emit(id)
	_render()


func _matching(ids: Array) -> Array:
	var result := ids.filter(func(id: String) -> bool: return _preview(id).materials.has(material_filter))
	result.sort_custom(func(a: String, b: String) -> bool:
		return float(_preview(a).materials[material_filter]) > float(_preview(b).materials[material_filter]))
	return result


func _selectors(parent: Control, book: Dictionary) -> void:
	if book.selected.is_empty(): return
	var ids: Array = book.selected.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return book.selected[a].index > book.selected[b].index)
	if book.active in ids:
		ids.erase(book.active)
		ids.push_front(book.active)
	var materials := {"":_t("all_materials")}
	for id: String in ids:
		for key: String in _preview(id).get("materials", {}):
			materials[key] = _t("stone_short") if key == "stone" else GameText.stage_drop(key)
	if not materials.has(material_filter): material_filter = ""
	if not manage: material_filter = ""
	if manage and materials.size() > 2:
		var picker := OptionButton.new()
		picker.name = "IdleMaterial"
		parent.add_child(picker)
		for name: String in materials.values(): picker.add_item(name)
		picker.select(materials.keys().find(material_filter))
		Sheet.style_button(picker, false, true)
		picker.item_selected.connect(func(index: int) -> void:
			material_filter = materials.keys()[index]
			records_scroll = 0
			if material_filter.is_empty(): _select(focus_id)
			else:
				var matches := _matching(ids)
				if not matches.is_empty(): _select(matches.front()))
	if material_filter != "": ids = _matching(ids)
	var list := ScrollContainer.new()
	list.name = "StageList"
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.custom_minimum_size.y = 182
	list.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(list)
	var choices := Sheet.column(list, 7)
	choices.size_flags_horizontal = SIZE_EXPAND_FILL
	var selected: Button
	for id: String in ids:
		var cert: Dictionary = book.selected[id]
		var active := id == focus_id
		var label := _t("focus_number") % (int(cert.index) + 1)
		var record := Sheet.tab(choices, "", active, _select.bind(id))
		record.name = "Record%d" % int(cert.index)
		record.size_flags_horizontal = SIZE_FILL
		record.custom_minimum_size.y = 62
		record.accessibility_name = label
		if active: selected = record
		var box := VBoxContainer.new()
		record.add_child(box)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_left = 11
		box.offset_right = -10
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(box, 3)
		var row := Sheet.line(box)
		_line(row, label, 17, UI.IVORY if active else Sheet.PINE)
		Sheet.space(row)
		var mark := _t("record_time") % cert.seconds
		if id == book.active: mark = _t("current")
		_line(row, mark, 14, Sheet.BRASS if active else Sheet.LEAF)
		var earnings := _specialty(_preview(id).materials, true)
		if material_filter not in ["", "stone"]:
			earnings = _materials({material_filter:_preview(id).materials[material_filter]}, MATERIAL_HOURLY)
		var drops := _line(box, _t("list_hourly") % earnings, 14, UI.IVORY if active else Sheet.MUTED_INK)
		drops.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for child: Control in record.find_children("*", "Control", true, false):
			child.mouse_filter = MOUSE_FILTER_IGNORE
	list.get_v_scroll_bar().value_changed.connect(func(value: float) -> void: records_scroll = int(value))
	list.set_deferred("scroll_vertical", records_scroll)
	if selected: _reveal_record(list, selected)


func _reveal_record(list: ScrollContainer, selected: Button) -> void:
	if not is_inside_tree(): return
	await get_tree().process_frame
	if is_instance_valid(list) and list.is_inside_tree() and is_instance_valid(selected):
		list.ensure_control_visible(selected)


func _scrolls(parent: Control) -> void:
	var count := int(model.state.five_class.get("idle_scrolls", 0))
	var card := Sheet.column(Sheet.paper(parent, Sheet.SAGE, 12, 10), 6)
	var title := Sheet.line(card)
	title.add_child(UI.icon_rect("doctrine", 18))
	_line(title, _t("scrolls") % count, 16, Sheet.PINE)
	if count == 0: return
	if scroll_count == 0:
		_line(card, _t("per_scroll"), 14, Sheet.MUTED_INK)
		var row := Sheet.line(card)
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = count
		amount.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(amount)
		var choose := func() -> void: _select_count(int(amount.value))
		var button := _button(row, GameText.battle_ui("idle.use") % 1, choose)
		amount.value_changed.connect(func(n: float) -> void: UI.set_copy(button, GameText.battle_ui("idle.use") % int(n)))
		return
	var raw := "%d:%d" % [team, scroll_count]
	var quote: Dictionary = model.availability("five_scroll", raw)
	_line(card, quote.reason, 14, Sheet.PINE if quote.ok else UI.SEAL, true)
	var actions := Sheet.line(card)
	if quote.ok:
		_line(card, _materials(quote.materials), 14, Sheet.PINE, true)
		_button(actions, GameText.battle_ui("idle.confirm"), _consume.bind(raw), true)
	_button(actions, _t("cancel"), _select_count.bind(0))


func _select_count(count: int) -> void:
	pending = ""
	feedback = ""
	scroll_count = count
	_render()


func _consume(raw: String) -> void:
	scroll_count = 0
	var result: Dictionary = submit.call("five_scroll", raw)
	feedback = result.reason
	if result.ok:
		feedback += "　" + _materials(result.materials)
		var receipt: Dictionary = result.get("receipt", {})
		if receipt.has("fulfilled"): feedback += "　" + _t("order_done") % _t("order_" + str(receipt.fulfilled))
		if receipt.get("auto_gain", {}).has("gold"): feedback += "　" + _t("cash_actual") % receipt.auto_gain.gold
	if is_inside_tree(): _render()


func _materials(bundle: Dictionary, multiplier := 1) -> String:
	var parts := PackedStringArray()
	for key: String in bundle:
		parts.append(GameText.five_class("drop.stock") % [GameText.stage_drop(key), bundle[key] * multiplier])
	return Format.join_meta(parts)


func _refresh_warning() -> void:
	var seconds := int(model.state.five_class.drops.seconds[team])
	if seconds == last_tick: return
	last_tick = seconds
	UI.set_copy(reset_warning, Format.meta(update.title, _t("timer_reset") % seconds))


func _process(_delta: float) -> void:
	if is_instance_valid(reset_warning) and not update.is_empty(): _refresh_warning()
	if settings and waiting_slot != "" and model.state.five_class.get("gold_order", {}).get("slot", "") == "":
		feedback = _t("order_done") % _t("order_" + waiting_slot)
		update = {}
		_render()
		return
	if not is_instance_valid(clock_label) or not is_visible_in_tree(): return
	var seconds := int(model.state.five_class.drops.seconds[team])
	if seconds == last_tick: return
	if is_instance_valid(space_warning) and (last_tick < 0 or seconds / DROP_SECONDS != last_tick / DROP_SECONDS or seconds == 0):
		var free: int = model.drop_space()
		space_warning.visible = free <= 24 * EQUIPMENT_HOURLY
		if space_warning.visible:
			UI.set_copy(space_warning, GameText.five_class("storage.full") if free == 0 else GameText.five_class("storage.left") % free)
	last_tick = seconds
	var left := DROP_SECONDS - seconds % DROP_SECONDS
	progress.value = seconds % DROP_SECONDS
	UI.set_copy(clock_label, _t("remain") % [floori(left / 60.0), left % 60])


func _record_preview() -> void:
	if is_visible_in_tree() and model.availability("beginner_guide_visit", "idle_preview").ok:
		submit.call("beginner_guide_visit", "idle_preview")


func _specialty(bundle: Dictionary, hourly := false) -> String:
	var regular := bundle.duplicate()
	var stone := regular.erase("stone")
	var value := _materials(regular, MATERIAL_HOURLY if hourly else 1)
	if stone:
		var hint := GameText.five_class("drop.stone_rate") if hourly else _t("stone_short")
		return Format.meta(value, hint) if not value.is_empty() else hint
	return value


func _detail(parent: Control, book: Dictionary, info: Dictionary) -> void:
	var active: bool = book.active == focus_id
	var cert: Dictionary = book.selected[focus_id]
	var income: Dictionary = cert.income
	var top := Sheet.line(parent, 10)
	_line(top, _t("focus_number") % info.stage, 24, Sheet.PINE)
	var tag := _t("current" if active else "record_tag")
	_line(Sheet.paper(top, Sheet.SAGE if active else Sheet.OCHRE, 9, 3), tag, 14, Sheet.PINE)
	Sheet.space(top)
	_party(parent, cert)
	var card := Sheet.column(Sheet.paper(parent, Sheet.CREAM, 14, 10), 8)
	var heading := Sheet.line(card)
	_line(heading, _t("rate_title"), 18, Sheet.PINE)
	Sheet.space(heading)
	_line(heading, _t("win_bonus") % ((income.multiplier - 1.0) * 100.0), 15, Sheet.LEAF)
	if income.capped: _line(heading, _t("cap"), 14, Sheet.MUTED_INK)
	var metrics := GridContainer.new()
	metrics.columns = 3
	card.add_child(metrics)
	UI.set_spacing(metrics, 7, 5)
	var base: Dictionary = book.selected[book.active].income if not book.active.is_empty() and not active else {}
	for key: String in ["gold", "handbooks", "equipment"]:
		var metric := Sheet.column(Sheet.paper(metrics, Sheet.SAGE if key == "handbooks" else UI.PAPER_WARM, 9, 6), 2)
		metric.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
		var line := Sheet.line(metric, 5)
		var icon: String = {"gold":"coin", "handbooks":"doctrine", "equipment":"armor"}[key]
		line.add_child(UI.icon_rect(icon, 18))
		var label: String = {"gold":"gold", "handbooks":"book", "equipment":"equipment"}[key]
		_line(line, _t(label), 14, Sheet.MUTED_INK)
		var value := str(EQUIPMENT_HOURLY) if key == "equipment" else "%.1f" % income[key]
		var rate := Sheet.line(metric, 5)
		_line(rate, value, 22, Sheet.PINE)
		if not base.is_empty() and key != "equipment":
			var delta := float(income[key]) - float(base[key])
			_line(rate, "%+.1f" % delta, 14, Sheet.LEAF if delta >= 0 else UI.SEAL)
	_line(card, _specialty(info.materials, true), 16, Sheet.PINE, true)
	if not base.is_empty():
		var delta: Dictionary = info.materials.duplicate()
		var other: Dictionary = _preview(book.active).materials
		for key: String in other: delta[key] = int(delta.get(key, 0)) - int(other[key])
		var differences := PackedStringArray()
		for key: String in delta:
			if key != "stone" and delta[key] != 0: differences.append(Format.meta(GameText.stage_drop(key), Format.signed_int(delta[key] * MATERIAL_HOURLY)))
		if not differences.is_empty():
			_line(card, Format.meta(_t("diff"), Format.join_meta(differences)), 14, Sheet.MUTED_INK, true)
	_drops(parent, info)
	var detail := Sheet.column(Sheet.paper(parent, Sheet.SAGE, 14, 10), 6)
	var title := _t("stop" if active else "start")
	if not pending.is_empty():
		var elapsed := int(model.state.five_class.drops.seconds[team])
		if not book.active.is_empty() and elapsed > 0:
			_line(detail, _t("timer_reset") % elapsed, 15, UI.SEAL, true)
		var ask := Sheet.line(detail)
		_line(ask, title, 16, Sheet.PINE, true)
		_button(ask, _t("cancel"), _ask.bind(""))
		_button(ask, _t("confirm"), _apply.bind(pending), true)
		return
	var actions := Sheet.line(detail)
	_line(actions, _t("record_summary") % [cert.seconds, cert.equipment.size()], 15, Sheet.PINE, true)
	_button(actions, title, _ask.bind(str(cert.command)), not active)


func _party(parent: Control, cert: Dictionary) -> void:
	var stage := Control.new()
	stage.name = "Formation"
	stage.clip_contents = true
	stage.custom_minimum_size.y = 154
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(stage)
	var members: Array = cert.cells.keys()
	members.sort_custom(func(a: String,b: String) -> bool: return cert.cells[a][0] < cert.cells[b][0] if cert.cells[a][0] != cert.cells[b][0] else cert.cells[a][1] < cert.cells[b][1])
	var lead := ""
	for uid: String in members:
		if model.state.five_class.members.has(uid):
			lead = GameCatalogView.character_group_id(model.class_visual(uid))
			break
	var scene := Habitat.new()
	stage.add_child(scene)
	scene.configure(lead, true, false, false, "collected", int(cert.index) % 8)
	scene.set_motion_enabled(motion)
	stage.resized.connect(_crop_scene.bind(stage, scene))
	var row := HBoxContainer.new()
	stage.add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(row, 0)
	var inset := 0.5 * (1.0 - minf(1.0, 0.23 * members.size()))
	row.anchor_left = inset
	row.anchor_right = 1.0 - inset
	for uid: String in members:
		var actor := Actor.new()
		actor.ground_ratio = 0.82
		actor.max_display_size = Vector2(158, 170)
		actor.preserve_relative_size = false
		actor.zoom_ratio = 0.80
		actor.scale_step = 0.5
		actor.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(actor)
		if model.state.five_class.members.has(uid) and library != null:
			actor.set_visual(library, model.class_visual(uid), Actor.VisualMode.IDLE)
			actor.set_motion_enabled(motion)
		var nameplate := Sheet.paper(actor, Color(0.10, 0.20, 0.17, 0.93), 6, 2)
		var caption := _line(nameplate, _hero(uid), 13, UI.IVORY)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nameplate.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 3)
		nameplate.grow_horizontal = GROW_DIRECTION_BOTH
		nameplate.grow_vertical = GROW_DIRECTION_BEGIN
		var place := _t("slot") % [int(cert.cells[uid][1])+1,int(cert.cells[uid][0])+1]
		actor.accessibility_description = Format.meta(_hero(uid), place)
		nameplate.mouse_filter = MOUSE_FILTER_STOP
		caption.mouse_filter = MOUSE_FILTER_IGNORE
		nameplate.mouse_entered.connect(UI.set_copy.bind(caption, place))
		nameplate.mouse_exited.connect(UI.set_copy.bind(caption, _hero(uid)))


func _crop_scene(stage: Control, scene: Habitat) -> void:
	var ratio := float(Habitat.STAGE_W) / Habitat.STAGE_H
	var width := maxf(stage.size.x, stage.size.y * ratio)
	scene.size = Vector2(width, width / ratio)
	scene.position = ((stage.size - scene.size) * Vector2(0.5, 0.95)).round()


func _drops(parent: Control, info: Dictionary) -> void:
	var body := Sheet.column(Sheet.paper(parent, Sheet.CREAM, 14, 9), 7)
	var half := Sheet.line(body)
	_line(half, _t("half_cycle"), 16, Sheet.PINE)
	Sheet.space(half)
	_line(half, _t("low_tier"), 15, Sheet.MUTED_INK)
	var first := Sheet.line(body)
	_line(first, _t("cycle"), 16, Sheet.PINE)
	var regular: Dictionary = info.materials.duplicate()
	var stone := regular.erase("stone")
	var batch := _t("equipment") + " ×1"
	if not regular.is_empty(): batch = Format.meta(batch, _materials(regular))
	if stone: batch = Format.meta(batch, _t("stone_count") % int(model.state.five_class.drops.stone_ticks))
	var copy := _line(first, batch, 15, Sheet.MUTED_INK, true)
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var odds := Sheet.line(body, 7)
	for q in info.weights.size():
		var pct := float(info.weights[q]) / 100.0
		if pct == 0: continue
		var cell := Sheet.paper(odds, Sheet.TIER_BACKS[q], 4, 5)
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		var chance := String.num(pct, 2).trim_suffix("0").trim_suffix("0").trim_suffix(".") if pct != floorf(pct) else str(int(pct))
		var title := Format.meta(GameText.five_class(Sheet.TIER_KEYS[q]), chance + "%")
		_line(cell, title, 14, Sheet.TIER_INKS[q]).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func reviewing() -> bool:
	return settings or not pending.is_empty() or scroll_count > 0


func back_step() -> bool:
	if not update.is_empty(): _ask_setting("", "", "")
	elif settings: _toggle_settings()
	elif scroll_count > 0: _select_count(0)
	elif not pending.is_empty(): _ask("")
	else: return false
	return true


func _toggle_settings() -> void:
	scroll_count = 0
	settings = not settings
	pending = ""
	update = {}
	feedback = ""
	_render()


func _settings() -> void:
	var drops: Dictionary = model.class_drop_data(team)
	waiting_slot = str(drops.order.slot)
	var head := Sheet.line(self)
	_line(head, Format.meta(_team(team), _t("settings")), 20, Sheet.PINE)
	Sheet.space(head)
	_button(head, _t("back"), _toggle_settings)
	if not update.is_empty():
		var actions := Sheet.line(Sheet.paper(self, Sheet.OCHRE, 10, 7))
		var note := _line(actions, update.title, 16, UI.SEAL, true)
		if update.raw.begins_with("preference:"):
			reset_warning = note
			_refresh_warning()
		_button(actions, _t("confirm"), _save_setting)
		_button(actions, _t("cancel"), _ask_setting.bind("", "", ""))
	elif not feedback.is_empty():
		_line(self, feedback, 15, Sheet.PINE, true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var columns := Sheet.line(scroll, 14)
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	var prefs := Sheet.column(columns, 12)
	prefs.size_flags_horizontal = SIZE_EXPAND_FILL
	var block := Sheet.column(Sheet.paper(prefs, Sheet.CREAM, 16, 14), 10)
	_line(block, _t("weapon"), 18, Sheet.PINE)
	var roles := {"": GameText.five_class("drop.any")}
	roles.merge(drops.roles)
	var row := GridContainer.new()
	row.columns = 3
	block.add_child(row)
	UI.set_spacing(row, 8, 6)
	for key: String in roles:
		var choice := Sheet.tab(row, roles[key], drops.preference == key, _ask_setting.bind("five_drop", "preference:%d:%s" % [team,key], roles[key]))
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		choice.name = "Prefer_" + key
		choice.disabled = drops.preference == key
	_line(block, GameText.five_class("drop.hint"), 14, Sheet.MUTED_INK, true)
	if drops.order.visible:
		var gaps: Dictionary = drops.gaps
		_line(block, _t("gear_gaps") % [gaps.weapon, gaps.armor, gaps.trinket], 15, Sheet.PINE, true)
		var jobs := PackedStringArray()
		for key: String in gaps.jobs:
			jobs.append("%s ×%d" % [roles[key], gaps.jobs[key]])
		if not jobs.is_empty(): _line(block, "  ".join(jobs), 14, UI.SEAL, true)
		_order_card(prefs, drops, roles)
	var stones := preload("res://scripts/views/residence/stage_drop_panel.gd").new()
	Sheet.paper(prefs, Sheet.CREAM, 16, 14).add_child(stones)
	UI.set_spacing(stones, 10)
	stones.add_stones(drops, _convert)
	var right := Sheet.column(columns, 12)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	var summary := Sheet.column(Sheet.paper(right, Sheet.CREAM, 16, 12), 6)
	_line(summary, _t("income_hour") % drops.running if drops.running else _t("income_stopped"), 17, Sheet.PINE, true)
	if drops.running:
		_line(summary, _t("cash_split") % [roundi(drops.direct), roundi(drops.salvage)], 16, UI.INK, true).name = "GoldSources"
		_line(summary, _t("cash_note"), 14, Sheet.MUTED_INK, true)
	var salvage := Sheet.paper(right, Sheet.CREAM, 16, 14)
	salvage.size_flags_horizontal = SIZE_EXPAND_FILL
	var auto := Sheet.column(salvage, 10)
	_line(auto, GameText.gear_workshop("auto_salvage"), 18, Sheet.PINE)
	_line(auto, GameText.gear_workshop("auto_hint"), 14, Sheet.MUTED_INK, true)
	var stock: Dictionary = model.class_warehouse_page()
	var workshop := preload("res://scripts/views/residence/gear/gear_workshop.gd").new()
	auto.add_child(workshop)
	workshop.stock = stock
	workshop.auto_controls(workshop, _ask_auto.bind(stock.revision))


func _order_card(parent: Control, drops: Dictionary, roles: Dictionary) -> void:
	var order: Dictionary = drops.order
	var card := Sheet.column(Sheet.paper(parent, Sheet.CREAM, 16, 12), 7)
	card.name = "GoldOrder"
	var title := Sheet.line(card)
	_line(title, _t("order_title"), 17, Sheet.PINE)
	Sheet.space(title)
	_line(title, _t("order_left") % order.remaining, 14, UI.SEAL)
	var amount := Format.amount_exact(int(order.price))
	if order.slot != "":
		var name_text := _t("order_" + str(order.slot))
		if order.job != "": name_text = str(roles[order.job]) + name_text
		_line(card, _t("order_wait") % name_text, 16, Sheet.PINE, true)
		_button(card, _t("order_cancel"), _ask_setting.bind("five_drop",
			"order:cancel:%s:%d" % [order.slot, order.used], _t("order_refund") % [name_text, amount]))
	else:
		_line(card, _t("order_unlock"), 14, Sheet.MUTED_INK, true)
		if order.remaining <= 0: return
		_line(card, _t("order_rule") % amount, 14, UI.INK, true)
		var row := Sheet.line(card, 6)
		for slot: String in ["weapon", "armor", "trinket"]:
			var job: String = drops.preference if slot == "weapon" else ""
			var caption := _t("order_" + slot)
			var target: String = caption if job == "" else str(roles[job]) + caption
			var choice := _button(row, caption, _ask_setting.bind("five_drop",
				"order:%s:%s:%d" % [slot, job, order.used], _t("order_confirm") % [amount, target]))
			choice.size_flags_horizontal = SIZE_EXPAND_FILL
			choice.disabled = slot == "weapon" and job == ""
			choice.name = "Order_" + slot
		_line(card, _t("order_pick"), 14, Sheet.MUTED_INK, true)
	if drops.running < 61: _line(card, _t("order_no_gold"), 14, UI.SEAL, true)


func _convert(action: String, raw: String) -> void:
	var result: Dictionary = submit.call(action, raw)
	feedback = _t("changed") if result.ok else result.get("reason", "")
	if is_inside_tree(): _render()


func _ask_auto(req: Dictionary, title: String, revision: int) -> void:
	req.expected_revision = revision
	if req.q == 4 and req.enabled:
		req.confirm_gold = true
		title += "　" + GameText.gear_workshop("gold_warning")
	_ask_setting("five_progression", JSON.stringify(req), title)


func _ask_setting(action: String, raw: String, title: String) -> void:
	update = {} if action.is_empty() else {"action":action, "raw":raw, "title":title}
	feedback = ""
	_render()


func _save_setting() -> void:
	var result: Dictionary = submit.call(update.action, update.raw)
	feedback = _t("changed") if result.ok else GameText.gear_workshop("blocked") if update.action == "five_progression" else result.get("reason", "")
	update = {}
	if is_inside_tree(): _render()


func _hero(uid: String) -> String:
	if not model.state.five_class.members.has(uid): return GameText.battle_ui("idle.missing")
	return Format.meta(model.class_label(uid), Format.level(model.member_by_id(uid).level))


func _ask(raw: String) -> void:
	scroll_count = 0
	pending = raw
	feedback = ""
	_render()


func _apply(raw: String) -> void:
	pending = ""
	var result: Dictionary = submit.call("five_certificate",raw)
	feedback = result.get("reason","")
	if result.ok:
		if model.idle_status(team).number > 0:
			focus_id = model.class_certificates(team).active
		record_selected.emit(focus_id)
		feedback = _t("stopped" if model.idle_status(team).number == 0 else "started")
		if get_parent() is ScrollContainer: get_parent().scroll_vertical = 0
	if is_inside_tree(): _render()


func bind_watch(display: Button, overlay: Control, toggle: Callable, transition: Callable) -> void:
	var apply := func() -> bool:
		if not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): return false
		if toggle.call():
			overlay.queue_free()
			return true
		UI.set_copy(display, GameText.battle_ui("certificate.unavailable"))
		return false
	display.pressed.connect(func() -> void:
		if not transition.is_valid(): apply.call()
		else: transition.call(apply))
