## Personal career and talent editor. Only the host can commit a quoted request.
extends VBoxContainer

signal confirmed(request: Dictionary)

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const INK := Color("#37483e")
const MUTED := Color("#685944")
const RUST := Color("#923e27")

const Skills = preload("res://scripts/battle_core/skill_description.gd")
const SLOTS := ["basic", "tech", "passive", "ult"]

var _uid: String
var _data: Dictionary
var _career: Dictionary
var _draft: Dictionary
var _quote: Callable
const Notice = preload("res://scripts/views/residence/progression_notice.gd")


func setup(uid: String, data: Dictionary, quote: Callable) -> void:
	_uid = uid
	_data = data
	_career = data.career
	_quote = quote
	var ui: Dictionary = data.ui
	if ui.get("career_editor", {}).get("uid") != uid or ui.career_editor.revision != data.revision:
		ui["career_editor"] = {"uid": uid, "revision": data.revision, "tree": "basic", "inspect": "", "branch": "", "request": {}, "plan": {}}
	_draft = ui.career_editor
	if ui.has("lesson_slot"):
		if _draft.branch != "":
			_draft.branch = ""
			_draft.request = {}
			_draft.plan = {}
		_draft.tree = ui.lesson_slot
		_draft.inspect = ""
		ui.erase("lesson_slot")
	UI.set_spacing(self, 4)
	_render()


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _career.branches.is_empty():
		_label(self, _t("none"))
		return
	var mode: String = _draft.request.get("action", "")
	var talent: Dictionary = _draft.plan.preview if mode == "talents" else _data.talents
	_branches(mode)
	Notice.render(self, _draft)
	var slot: String = _draft.tree
	var pool: Dictionary = talent.pools[slot]
	var branch: String = _draft.branch if _draft.branch != "" else _career.branch_id
	var future: Dictionary = _data.previews[branch]
	var tabs := _row(self)
	for key: String in SLOTS:
		var p: Dictionary = talent.pools[key]
		var status := _t("points") % [p.available, p.total] if p.unlocked else _t("locked_tab")
		var tab := _button(tabs, "Skill_" + key, _t(key) + "  " + status, _select.bind(key))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.set_pressed_no_signal(slot == key)
	if branch.is_empty() and slot in ["passive", "ult"]:
		_label(self, CopyFormat.meta(_t("open_" + slot), _t("draft") if mode == "talents" else _t("select")))
		if mode == "talents":
			_draft_actions(_row(self), talent)
		return
	var previewing: bool = not _draft.branch.is_empty()
	var read_only: bool = previewing or not pool.unlocked
	var source: Dictionary = future if read_only else _data
	var root_name: String = source.kit[slot]
	var title := _t("preview") % root_name if read_only else root_name
	var info := [title, _t("open_" + slot) if read_only else _t("auto"), _t("cap") % future.talents.pools[slot].total]
	if slot == "ult":
		info.append(GameText.five_class("skill.energy"))
	if slot == "basic" and pool.total == 0:
		info.append(_t("first"))
	_label(self, CopyFormat.join_meta(info), INK, 16).name = "SkillHeader"
	var profile: Dictionary = source.profile.duplicate(true)
	if mode == "talents" and not read_only:
		profile["talent_effects"] = talent.effects
	var description := Skills.describe(profile, slot)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 60 if description.contains("\n") else 42
	add_child(scroll)
	_label(scroll, description, MUTED).name = "SkillDescription"
	var actions := _row(self)
	if not read_only:
		_button(actions, "ResetTree", _t("reset"), _edit.bind({"reset": slot}), pool.spent == 0)
	if mode == "talents":
		_draft_actions(actions, talent)
	elif not read_only:
		_label(actions, _t("tip"), MUTED, 13)
	_tree(future.talents if previewing or not pool.unlocked else talent, read_only)


func _browse(id: String) -> void:
	_draft.branch = id
	_draft.tree = "passive"
	_draft.inspect = ""
	_draft.request = {}
	_draft.plan = {}
	_draft.erase("notice")
	if _career.can_specialize:
		_preview({"action": "career", "target_uid": _uid, "choice_id": id})
	else:
		_render()


func _branches(mode: String) -> void:
	var row := _row(self)
	var current: String = _career.branch_id
	var target: String = _draft.branch
	var title := _t("base") if current.is_empty() else _branch_name(current)
	_label(row, CopyFormat.meta(Glossary.job_name(_career.base_class_id), title), INK, 15)
	for i in _career.branches.size():
		var id: String = _career.branches[i]
		if id != current:
			_button(row, "Branch%d" % i, _t("choose") % _branch_name(id), _browse.bind(id), mode == "talents" or target == id)
	if not _career.can_specialize:
		_label(self, _t("locked_branch"), MUTED)
	elif current.is_empty():
		_label(self, _t("reselect" if _career.needs_reselection else "free"), MUTED)
	elif not _career.free_respec_used:
		_label(self, _t("again"), MUTED)
	else:
		var cost := CopyFormat.resource_bundle(_data.respec_cost, CopyFormat.META_SPACE, false, false, "", true)
		add_child(ResourceText.description_label(CopyFormat.meta(_t("paid"), cost), MUTED, 14))
	if not target.is_empty():
		var check := _row(self)
		var pools: Dictionary = _data.talents.pools
		var refund := int(_draft.plan.get("refund_points", pools.passive.spent + pools.ult.spent))
		_label(check, CopyFormat.meta(_branch_name(target), _t("retain") % refund))
		_button(check, "CancelDraft", _t("back"), _clear)
		_button(check, "ConfirmBranch", _t("specialize" if current.is_empty() else "switch"), _confirm, mode != "career")


func _branch_name(id: String) -> String:
	return _data.kit.options[id].name


func _draft_actions(actions: Control, talent: Dictionary) -> void:
	_button(actions, "CancelDraft", _t("cancel"), _clear)
	_button(actions, "ConfirmTalents", _t("confirm"), _confirm)
	var parts := [_t("pending"), _t("refund") % _draft.plan.refund_points]
	for id: String in talent.nodes:
		var before := int(_data.talents.ranks.get(id, 0))
		var after := int(talent.ranks.get(id, 0))
		if before != after:
			var node: Dictionary = talent.nodes[id]
			parts.append("%s %s %d → %d" % [_t(node.slot), node.lane.to_upper() + str(node.depth) + node.name, before, after])
	_label(self, CopyFormat.join_meta(parts), RUST)


func _tree(talent: Dictionary, read_only: bool) -> void:
	var nodes := []
	for node: Dictionary in talent.nodes.values():
		if node.slot == _draft.tree:
			nodes.append(node)
	if nodes.is_empty():
		return
	nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.depth < b.depth if a.depth != b.depth else a.lane < b.lane)
	var grid := GridContainer.new()
	grid.columns = 3
	add_child(grid)
	UI.set_spacing(grid, 7, 3)
	var selected: Dictionary = talent.nodes.get(_draft.inspect, nodes[0])
	for i in nodes.size():
		var node: Dictionary = nodes[i]
		var active: bool = talent.ranks.has(node.id) and not read_only
		var gated: bool = int(_data.breaks) < node.breaks
		var needs: bool = node.requires != "" and not talent.ranks.has(node.requires)
		var paper := PanelContainer.new()
		paper.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(paper)
		var color := Color("#dfe8d9") if active else Color("#f5eddc")
		UI.set_panel_style(paper, UI.make_box(color, Color.TRANSPARENT, 3, 0, 3, 1))
		var row := _row(paper)
		var code: String = node.lane.to_upper() + str(node.depth)
		var cue := "%s  %s" % [code, node.name]
		if gated:
			cue += "  " + _t("stage") % node.breaks
		var inspect := _button(row, "Node%d" % i, cue, _inspect.bind(node.id))
		inspect.size_flags_horizontal = SIZE_EXPAND_FILL
		inspect.toggle_mode = true
		inspect.set_pressed_no_signal(selected.id == node.id)
		if not read_only:
			var unavailable: bool = node.effect.kind == "noop" or gated or needs or talent.pools[node.slot].available == 0
			_button(row, ("Reduce%d" if active else "Add%d") % i, "−" if active else "+",
				_edit.bind({"id": node.id, "rank": 0 if active else 1}), not active and unavailable)
	var details := [_t("rank") % [selected.lane.to_upper(), selected.depth], selected.name]
	if selected.effect.kind == "noop":
		details.append(_t("placeholder"))
	else:
		details.append(selected.description)
	if selected.requires != "":
		details.append(_t("need") % (selected.lane.to_upper() + str(selected.depth - 1)))
	if selected.breaks > 0:
		details.append(_t("gate") % selected.breaks)
	if selected.has("group"):
		details.append(_t("group"))
	_label(self, CopyFormat.join_meta(details), INK, 14).name = "NodeDescription"


func _inspect(id: String) -> void:
	_draft.inspect = id
	_render()


func _select(tree: String) -> void:
	_draft.tree = tree
	_draft.inspect = ""
	_draft.erase("notice")
	_render()


func _edit(edit: Dictionary) -> void:
	_draft.inspect = edit.get("id", "")
	var edits: Array = _draft.request.get("edits", []).duplicate(true)
	edits.append(edit)
	_preview({"action": "talents", "target_uid": _uid, "edits": edits})


func _preview(request: Dictionary) -> void:
	var result: Dictionary = _quote.call(request.duplicate(true))
	_draft.erase("notice")
	if result.ok:
		_draft.request = request
		_draft.plan = result.plan
	elif result.reason == "no_change":
		_clear()
		return
	else:
		var known := ["over_budget", "prerequisite", "locked", "insufficient_resources"]
		Notice.show_error(_draft, _t(result.reason if result.reason in known else "blocked"))
	_render()


func _clear() -> void:
	if _draft.branch != "":
		_draft.tree = "basic"
		_draft.branch = ""
		_draft.inspect = ""
	_draft.request = {}
	_draft.plan = {}
	_draft.erase("notice")
	_render()


func _confirm() -> void:
	if not _draft.request.is_empty():
		confirmed.emit(_draft.request.duplicate(true))


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, 5)
	return row


func _button(parent: Control, key: String, value: String, action: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.name = key
	parent.add_child(button)
	UI.style_cedar_slip_button(button, 6, 2)
	UI.Typography.apply(button, &"body", 14)
	UI.set_copy(button, value)
	button.disabled = disabled
	button.pressed.connect(action)
	return button


func _label(parent: Control, value: String, color: Color = INK, size_px: int = 14) -> Label:
	var line := Label.new()
	parent.add_child(line)
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.Typography.apply(line, &"body", size_px)
	UI.set_ink(line, color)
	UI.set_copy(line, value)
	return line


func _t(key: String) -> String:
	return GameText.career_tree(key)
