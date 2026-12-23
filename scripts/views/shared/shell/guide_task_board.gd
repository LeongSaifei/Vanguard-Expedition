extends PanelContainer
## The board tracks objectives. Only the action router can award resources.
const Guide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
signal tracked(id: String)
signal closed
var standalone := false
var _picked := ""
var confirming := false
signal selected(id: String)
signal collect(id: String)
signal skip_requested
var expanded := false
var full := false
var _data := {}
var _body := VBoxContainer.new()
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")


func _ready() -> void:
	name = "GuideTaskBoard"
	UI.set_panel_style(self, UI.floating_slip(10, 10, 8))
	add_child(_body)
	UI.set_spacing(_body, 4)
	hide()


func _text(key: String) -> String:
	var path := "beginner_guide.board." + key
	return GameText.interface(path)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, 6)
	return row


func _label(parent: Control, caption: String, ink: Color) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"CaptionLabel"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_ink(label, ink)
	UI.set_copy(label, caption)
	parent.add_child(label)
	return label


func _button(parent: Control, caption: String, callback: Callable, primary := false) -> Button:
	var btn := Button.new()
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.theme_type_variation = &"CaptionButton"
	if primary: UI.style_seal_button(btn, 7, 3, false)
	else: UI.style_tablet_button(btn, 7, 3)
	UI.set_copy(btn, caption)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _toggle_confirm() -> void:
	confirming = not confirming
	_build()


func _toggle() -> void:
	expanded = not expanded
	full = false
	_build()


func _more() -> void:
	full = not full
	_build()


func reset_board() -> void:
	expanded = false
	full = false
	_data = {}
	_picked = ""
	hide()


func present(data: Dictionary, surface: Rect2) -> void:
	position = Vector2.ZERO if standalone else surface.position + Vector2(14, 85)
	if _data != data:
		var changed: bool = not _data.is_empty() and _data.features != data.features
		_data = data
		_build()
		if changed:
			var pulse := TweenSlots.restart_tween(self)
			pulse.tween_property(self, "modulate", Color(1.0, 0.84, 0.55), 0.18)
			pulse.tween_property(self, "modulate", Color.WHITE, 0.5)
	show()


func _build() -> void:
	for node in _body.get_children():
		_body.remove_child(node)
		node.queue_free()
	var header := _row(_body)
	var progress := [int(_data.completed) + int(_data.map_seen), int(_data.total) + 1]
	_label(header, GameText.interface("beginner_guide.tasks") % progress, UI.SEAL)
	if standalone:
		_button(header, GameText.interface("beginner_guide.close"), closed.emit)
		if confirming:
			var confirm := _row(_body)
			_label(confirm, GameText.interface("beginner_guide.confirm_all"), UI.SEAL).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_button(confirm, GameText.interface("beginner_guide.cancel"), _toggle_confirm)
			_button(confirm, GameText.interface("beginner_guide.accept"), skip_requested.emit, true)
	var bonus: bool = _data.all_done and not _data.reward_claimed
	var count: int = _data.ready.size()
	if bonus: count += 1
	if count > 0 and not expanded:
		_button(header, _text("pending") % count, _toggle, true).name = "Pending"
	if not standalone: _button(header, GameText.interface("beginner_guide.collapse") if expanded else _text("open"), _toggle).name = "Expand"
	if not standalone and not expanded and _data.current_index < 0:
		if _data.next_stage > 0 and not _data.paused:
			_button(_body, GameText.interface("beginner_guide.next") % _data.next_stage, selected.emit.bind("map"))
		custom_minimum_size.x = 224
		reset_size()
		return
	if standalone:
		_journal_page(bonus, count)
		return
	var rows := []
	for status in ["pending", "learning", "ready", "locked", "claimed"]:
		for step: Dictionary in _data.steps:
			if step.status == status and (full or status != "locked" or step.stage == _data.next_stage): rows.append(step)
	if _data.current_index >= 0:
		var active: Dictionary = _data.steps[_data.current_index]
		rows.erase(active)
		rows.push_front(active)
	var list: Control = _body
	if expanded and full:
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(510, 320) if standalone else Vector2(293, 242)
		if standalone: scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(scroll)
		var margin := MarginContainer.new()
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_margins(margin, 0, 0, 14, 0)
		scroll.add_child(margin)
		list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		margin.add_child(list)
	if expanded and not _data.paused and _data.current_index < 0 and _data.next_stage > 0:
		_button(list, GameText.interface("beginner_guide.next") % _data.next_stage, selected.emit.bind("map"))
	if bonus:
		_line(list, "", _text("bonus"), "ready", 0, [Guide.REWARD_GOLD, Guide.REWARD_WOOD])
	for i in rows.size():
		var step: Dictionary = rows[i]
		if not expanded and (i > 0 or bonus): break
		if not full and (i >= 5 or step.status == "claimed"): break
		var title_key := "beginner_guide.step." + str(step.id) + ".title"
		_line(list, step.id, GameText.interface(title_key), step.status, step.stage, Guide.TASK_REWARDS[step.id])
	if expanded:
		var footer := _row(_body)
		if standalone and not _data.dismissed and not _data.all_done:
			_button(footer, GameText.interface("beginner_guide.resume" if _data.paused else "beginner_guide.pause"), tracked.emit.bind("resume" if _data.paused else "pause"))
		if not standalone: _button(footer, _text("less" if full else "more"), _more).name = "ShowMore"
		if not _data.dismissed and not _data.all_done:
			_button(footer, GameText.interface("beginner_guide.skip_all"), _toggle_confirm if standalone else skip_requested.emit).name = "SkipAll"
		if count > 0:
			_button(footer, _text("batch"), collect.emit.bind("all"), true).name = "ClaimAll"
	custom_minimum_size.x = 300 if expanded else 224
	if not standalone: reset_size()


func _line(parent: Control, id: String, title: String, status: String, stage: int, prize: Array) -> void:
	var row := _row(parent)
	var labels := VBoxContainer.new()
	UI.set_spacing(labels, 0)
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(labels)
	_label(labels, title, UI.INK)
	if expanded and status in ["ready", "pending", "learning"]:
		_label(labels, _text("prize") % prize, UI.SEAL)
	match status:
		"claimed": _label(row, _text("received"), UI.INK).size_flags_horizontal = Control.SIZE_SHRINK_END
		"locked":
			var condition := _text("level") if id == "talent" else _text("lock") % stage
			_label(row, condition, UI.INK).size_flags_horizontal = Control.SIZE_SHRINK_END
		"ready": _button(row, _text("receive"), collect.emit.bind(id), true).name = "Claim_" + id
		_:
			_button(row, GameText.interface("beginner_guide.go"), selected.emit.bind(id)).name = "Start_" + id


func _pick(id: String) -> void:
	_picked = id
	_build()


func _journal_page(bonus: bool, count: int) -> void:
	var columns := _row(_body)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 300
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(detail, 14)
	columns.add_child(detail)
	var entries := [{"id":"map", "status":"claimed" if _data.map_seen else ("pending" if _data.paused else "learning"), "stage":0}]
	for i: int in Guide.ORDER:
		var item: Dictionary = _data.steps[i].duplicate()
		if i == 0 and not _data.map_seen: item.status = "locked"
		entries.append(item)
	if bonus: entries.append({"id":"bonus", "status":"ready", "stage":0})
	if _picked.is_empty() or (_picked == "bonus" and not bonus):
		_picked = "map" if not _data.map_seen else str(_data.current_step.get("id", "map"))
		if not _data.ready.is_empty(): _picked = _data.ready[0]
		elif bonus: _picked = "bonus"
		elif _data.map_seen and _data.total - _data.completed == 1:
			for entry: Dictionary in entries:
				if entry.status != "claimed":
					_picked = entry.id
					break
	for item: Dictionary in entries:
		var id: String = item.id
		var key := "beginner_guide.step." + id
		var title := GameText.interface("beginner_guide.intro") if id == "map" else (_text("bonus") if id == "bonus" else GameText.interface(key + ".title"))
		var state := ""
		match item.status:
			"learning": state = GameText.interface("beginner_guide.tracking")
			"ready": state = _text("receive")
			"claimed": state = GameText.interface("beginner_guide.complete") if id == "map" else _text("received")
			"locked": state = GameText.interface("beginner_guide.after_map") if id == "expedition" else (_text("level") if id == "talent" else _text("lock") % item.stage)
		var link := _button(list, title + "    " + state, _pick.bind(id), id == _picked)
		link.name = "Task_" + id
		if id != _picked: continue
		_label(detail, title, UI.SEAL)
		if id != "bonus":
			var hint := _label(detail, GameText.interface("beginner_guide.intro_hint") if id == "map" else GameText.interface(key + ".hint"), UI.INK)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if id != "map":
			var reward: Array = [Guide.REWARD_GOLD, Guide.REWARD_WOOD] if id == "bonus" else Guide.TASK_REWARDS[id]
			_label(detail, _text("prize") % reward, UI.SEAL)
		var actions := _row(detail)
		if item.status == "ready":
			_button(actions, _text("receive"), collect.emit.bind("" if id == "bonus" else id), true).name = "Claim_" + id
		elif item.status in ["pending", "learning"]:
			if item.status == "pending":
				_button(actions, GameText.interface("beginner_guide.track"), tracked.emit.bind("resume" if id == "map" else id)).name = "Track_" + id
			else: _label(actions, state, UI.SEAL)
			_button(actions, GameText.interface("beginner_guide.go"), selected.emit.bind(id), true).name = "Start_" + id
		else: _label(actions, state, UI.INK)
	if not _data.paused and _data.current_index < 0 and _data.next_stage > 0:
		_button(detail, GameText.interface("beginner_guide.next") % _data.next_stage, selected.emit.bind("map"))
	var footer := _row(_body)
	if count > 0: _button(footer, _text("batch"), collect.emit.bind("all"), true).name = "ClaimAll"
	if not _data.dismissed and not _data.all_done:
		_button(footer, GameText.interface("beginner_guide.resume" if _data.paused else "beginner_guide.pause"), tracked.emit.bind("resume" if _data.paused else "pause"))
		_button(footer, GameText.interface("beginner_guide.skip_all"), _toggle_confirm).name = "SkipAll"
