extends PanelContainer
## The board tracks objectives. Only the action router can award resources.
const Guide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const Actor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
var library: RefCounted
var motion := true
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
	UI.set_panel_style(self, Sheet.surface(UI.PAPER_BASE, 22, 16, false) if standalone else UI.floating_slip(10, 10, 8))
	add_child(_body)
	UI.set_spacing(_body, 10 if standalone else 4)
	hide()


func _text(key: String) -> String:
	var path := "beginner_guide.board." + key
	return GameText.interface(path)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, 6)
	return row


func _label(parent: Control, caption: String, ink: Color, wrap := false) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"CaptionLabel"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_ink(label, ink)
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	if standalone:
		Sheet.crest(header)
		Sheet.label(header, GameText.interface("beginner_guide.tasks") % progress, &"heading", 23, UI.INK)
		Sheet.space(header)
		for i in progress[1]:
			var segment := Sheet.paper(header, Sheet.LEAF if i < progress[0] else Color("#d8c9ab"), 0, 0)
			segment.custom_minimum_size = Vector2(24, 6)
			segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if confirming:
			var confirm := _row(_body)
			_label(confirm, GameText.interface("beginner_guide.confirm_all"), UI.SEAL, true)
			_button(confirm, GameText.interface("beginner_guide.cancel"), _toggle_confirm)
			_button(confirm, GameText.interface("beginner_guide.accept"), skip_requested.emit, true)
	else:
		_label(header, GameText.interface("beginner_guide.tasks") % progress, UI.SEAL)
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
	var columns := Sheet.line(_body, 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 350
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	var list := Sheet.column(scroll, 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var detail := Sheet.column(columns, 12)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		var active := id == _picked
		var link := Sheet.tab(list, "", active, _pick.bind(id))
		link.name = "Task_" + id
		link.accessibility_name = title + " " + state
		link.custom_minimum_size.y = 37
		var row := Sheet.line(link, 8)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		row.offset_right = -12
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var mark := "upgrade" if item.status == "ready" else ("lock" if item.status == "locked" else "inscription")
		var art := UI.icon_rect(mark, 16)
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
		var ink := Sheet.MUTED_INK if item.status == "locked" else Sheet.PINE
		Sheet.label(row, title, &"body", 16, UI.IVORY if active else ink)
		Sheet.space(row)
		Sheet.label(row, state, &"caption", 13, Sheet.BRASS if active else (UI.SEAL if item.status == "ready" else ink))
		for child: Control in link.find_children("*", "Control", true, false):
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not active: continue
		_reveal(scroll, link)
		_scene(detail, id)
		var body := Sheet.column(Sheet.paper(detail, Sheet.CREAM, 20, 16), 10)
		var heading := Sheet.line(body, 10)
		Sheet.label(heading, title, &"heading", 23, Sheet.PINE)
		Sheet.space(heading)
		Sheet.label(heading, state, &"body", 16, UI.SEAL if item.status == "ready" else Sheet.LEAF)
		if id != "bonus":
			var hint := GameText.interface("beginner_guide.intro_hint") if id == "map" else GameText.interface(key + ".hint")
			Sheet.label(body, hint, &"body", 17, UI.INK, true)
		var actions := Sheet.line(body, 12)
		if id != "map":
			var reward: Array = [Guide.REWARD_GOLD, Guide.REWARD_WOOD] if id == "bonus" else Guide.TASK_REWARDS[id]
			Sheet.resource(actions, "gold", "+%d" % reward[0], Sheet.LEAF, 19)
			Sheet.resource(actions, "wood", "+%d" % reward[1], Sheet.LEAF, 19)
		Sheet.space(actions)
		if item.status == "ready":
			_button(actions, _text("receive"), collect.emit.bind("" if id == "bonus" else id), true).name = "Claim_" + id
		elif item.status in ["pending", "learning"]:
			if item.status == "pending":
				_button(actions, GameText.interface("beginner_guide.track"), tracked.emit.bind("resume" if id == "map" else id)).name = "Track_" + id
			_button(actions, GameText.interface("beginner_guide.go"), selected.emit.bind(id), true).name = "Start_" + id
		for button: Button in actions.find_children("*", "Button", false, false):
			UI.Typography.apply(button, &"body", 17)
			button.custom_minimum_size = Vector2(136, 42)
	if not _data.paused and _data.current_index < 0 and _data.next_stage > 0:
		_button(detail, GameText.interface("beginner_guide.next") % _data.next_stage, selected.emit.bind("map"))
	var footer := _row(_body)
	if count > 0: _button(footer, _text("batch"), collect.emit.bind("all"), true).name = "ClaimAll"
	if not _data.dismissed and not _data.all_done:
		_button(footer, GameText.interface("beginner_guide.resume" if _data.paused else "beginner_guide.pause"), tracked.emit.bind("resume" if _data.paused else "pause"))
		_button(footer, GameText.interface("beginner_guide.skip_all"), _toggle_confirm).name = "SkipAll"


func _reveal(scroll: ScrollContainer, link: Button) -> void:
	if not is_inside_tree(): return
	await get_tree().process_frame
	if is_instance_valid(scroll) and scroll.is_inside_tree() and is_instance_valid(link):
		scroll.ensure_control_visible(link)


func _scene(parent: Control, id: String) -> void:
	var stage := Control.new()
	stage.clip_contents = true
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size.y = 180
	parent.add_child(stage)
	var scene := Habitat.new()
	stage.add_child(scene)
	var jobs := ["rogue", "ranger"]
	match id:
		"join_mage": jobs = ["mage"]
		"join_cleric": jobs = ["cleric"]
		"formation": jobs = ["knight"]
		"equip", "enhance", "level", "promote", "talent": jobs = ["rogue"]
		"recruit", "team_b", "bonus": jobs = ["knight", "mage", "cleric"]
	var lead: String = jobs[0]
	var visual: String = GameCatalogView.career_routes(lead)[lead].visual
	scene.configure(GameCatalogView.character_group_id(visual), true, false, false, "collected", absi(id.hash()) % 8)
	scene.set_motion_enabled(motion)
	stage.resized.connect(func() -> void:
		var aspect := float(Habitat.STAGE_W) / Habitat.STAGE_H
		var width := maxf(stage.size.x, stage.size.y * aspect)
		scene.size = Vector2(width, width / aspect)
		scene.position = ((stage.size - scene.size) * 0.5).round())
	if library == null: return
	var party := Sheet.line(stage, 0)
	party.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	party.alignment = BoxContainer.ALIGNMENT_CENTER
	for job: String in jobs:
		var actor := Actor.new()
		actor.custom_minimum_size.x = 175
		actor.max_display_size = Vector2(166, 194)
		actor.ground_ratio = 0.80
		actor.preserve_relative_size = false
		actor.scale_step = 0.5
		party.add_child(actor)
		actor.set_visual(library, GameCatalogView.career_routes(job)[job].visual, Actor.VisualMode.IDLE)
		actor.set_motion_enabled(motion)
