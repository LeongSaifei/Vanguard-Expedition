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
		ui["career_editor"] = {"uid": uid, "revision": data.revision, "tree": "common", "request": {}, "plan": {}}
	_draft = ui.career_editor
	UI.set_spacing(self, 7)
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
	_skills(talent)
	Notice.render(self, _draft)
	var tabs := _row(self)
	_button(tabs, "CommonTree", _t("common"), _select.bind("common"), _draft.tree == "common")
	_button(tabs, "BranchTree", _t("exclusive"), _select.bind("branch"), _draft.tree == "branch" or _career.branch_id.is_empty())
	_label(tabs, _t("points") % [talent.available, talent.total], INK, 15)
	if _data.quality < 1:
		_label(self, _t("white"))
		return
	if mode == "career":
		_label(self, _t("draft"))
		return
	_label(self, _t("tip"), MUTED)
	var actions := _row(self)
	_button(actions, "ResetTree", _t("reset"), _edit.bind({"reset": _draft.tree}), talent.spent == 0)
	_button(actions, "ResetAll", _t("all"), _edit.bind({"reset": "all"}), talent.spent == 0)
	if mode == "talents":
		_button(actions, "CancelDraft", _t("cancel"), _clear)
		_button(actions, "ConfirmTalents", _t("confirm"), _confirm)
		_changes(talent)
	_tree(talent)


func _branches(mode: String) -> void:
	var row := _row(self)
	var current: String = _career.branch_id
	var target: String = _draft.request.get("choice_id", "")
	var title := _t("base") if current.is_empty() else _branch_name(current)
	_label(row, CopyFormat.meta(Glossary.job_name(_career.base_class_id), _t("current") % title), INK, 16)
	for i in _career.branches.size():
		var id: String = _career.branches[i]
		if id != current:
			_button(row, "Branch%d" % i, _t("choose") % _branch_name(id), _preview.bind({
				"action": "career", "target_uid": _uid, "choice_id": id,
			}), not _career.can_specialize or mode == "talents" or target == id)
	if not _career.can_specialize:
		_label(self, _t("locked_branch"))
		return
	if current.is_empty():
		_label(self, _t("reselect" if _career.needs_reselection else "free"), MUTED)
	elif not _career.free_respec_used:
		_label(self, _t("again"), MUTED)
	else:
		var price: Dictionary = _draft.plan.get("cost", _data.respec_cost) if mode == "career" else _data.respec_cost
		var cost := CopyFormat.resource_bundle(price, CopyFormat.META_SPACE, false, false, "", true)
		add_child(ResourceText.description_label(CopyFormat.meta(_t("paid"), cost), MUTED, 14))
	if mode == "career":
		var check := _row(self)
		_label(check, CopyFormat.meta(_branch_name(target), _t("retain") % _draft.plan.refund_points))
		_button(check, "CancelDraft", _t("cancel"), _clear)
		_button(check, "ConfirmBranch", _t("specialize" if current.is_empty() else "switch"), _confirm)


func _branch_name(id: String) -> String:
	return _data.kit.options[id].name


func _skills(talent: Dictionary) -> void:
	var fields := [_t("skills")]
	var branch: String = _draft.request.get("choice_id", _career.branch_id)
	for slot: String in ["basic", "tech", "passive", "ult"]:
		var value := str(_data.kit.options.get(branch, _data.kit).get(slot, ""))
		if value.is_empty():
			value = _t("default" if slot == "tech" else "empty")
			if slot == "basic":
				value = _t("heal" if _career.base_class_id == "cleric" else "basic")
		if slot == "tech":
			if _data.quality < 1:
				value = _t("green")
			elif branch == _career.branch_id:
				for id: String in talent.ranks:
					if talent.nodes[id].get("replace_slot") == slot:
						value = talent.nodes[id].name
		if slot == "passive" and branch.is_empty():
			value = _t("blue")
		if slot == "ult" and (branch.is_empty() or _data.quality < 3):
			value = _t("purple")
		fields.append(_t(slot) + "  " + value)
	_label(self, CopyFormat.join_meta(fields), MUTED)


func _changes(talent: Dictionary) -> void:
	var parts := [_t("pending"), _t("refund") % _draft.plan.refund_points]
	for id: String in talent.nodes:
		var before := int(_data.talents.ranks.get(id, 0))
		var after := int(talent.ranks.get(id, 0))
		if before != after:
			var node: Dictionary = talent.nodes[id]
			parts.append("%s %s %d → %d" % [_t("common" if node.tree == "common" else "exclusive"), node.name, before, after])
	_label(self, CopyFormat.join_meta(parts), RUST)


func _tree(talent: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	add_child(grid)
	UI.set_spacing(grid, 6, 6)
	var ids := []
	var special := []
	for id: String in talent.nodes:
		if talent.nodes[id].tree == _draft.tree:
			if talent.nodes[id].has("group"):
				special.append(id)
			else:
				ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return talent.nodes[a].threshold < talent.nodes[b].threshold)
	var regular := ids.size()
	ids.append_array(special)
	for i in ids.size():
		if i == regular:
			grid = GridContainer.new()
			grid.columns = 2
			add_child(grid)
			UI.set_spacing(grid, 6, 6)
		var node: Dictionary = talent.nodes[ids[i]]
		var rank := int(talent.ranks.get(node.id, 0))
		var paper := PanelContainer.new()
		paper.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(paper)
		var color := Color("#dfe8d9") if rank > 0 else Color("#f5eddc")
		UI.set_panel_style(paper, UI.make_box(color, Color.TRANSPARENT, 3, 0, 7, 4))
		var card := VBoxContainer.new()
		paper.add_child(card)
		var row := _row(card)
		_label(row, "%s  %d/%d" % [node.name, rank, node.max_rank], INK, 15)
		_button(row, "Reduce%d" % i, "−", _edit.bind({"id": node.id, "rank": rank - 1}), rank == 0)
		_button(row, "Add%d" % i, "+", _edit.bind({"id": node.id, "rank": rank + 1}), rank >= node.max_rank or _data.quality < node.quality)
		var effect: Dictionary = node.effect
		var info := []
		if effect.kind in ["double_cast", "area_cast"]:
			var job: String = _career.base_class_id
			var target := job if job in ["cleric", "knight"] else "damage"
			var scale := 200 if target == "knight" and effect.kind == "double_cast" else 100
			info.append(_t(effect.kind + "_" + target) % roundi(effect.value * scale))
			if effect.has("followup"):
				var extra: Dictionary = effect.followup
				var args := [int(extra.seconds)]
				if extra.tag != "wall":
					args.push_front(roundi(extra.amount * (1 if extra.tag == "breach" else 100)))
				info.append(_t("follow_" + extra.tag) % args)
		elif effect.kind == "cast_energy":
			info.append(_t(effect.kind) % int(effect.value))
		else:
			info.append(_t("step") % [_t(effect.get("stat", effect.kind)), str(float(effect.value) * 100)])
		if node.has("group"):
			info.append(_t("core" if node.group == "core" else "tech_group"))
		if _data.quality < node.quality:
			info.append(_t("quality"))
		if not node.requires.is_empty():
			info.append(_t("need") % talent.nodes[node.requires].name)
		if node.threshold > 0:
			info.append(_t("threshold") % node.threshold)
		_label(card, CopyFormat.join_meta(info), MUTED, 12)


func _select(tree: String) -> void:
	_draft.tree = tree
	_draft.erase("notice")
	_render()


func _edit(edit: Dictionary) -> void:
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


func _button(parent: Control, key: String, value: String, action: Callable, disabled: bool = false) -> void:
	var button := Button.new()
	button.name = key
	parent.add_child(button)
	UI.style_cedar_slip_button(button, 9, 4)
	UI.set_copy(button, value)
	button.disabled = disabled
	button.pressed.connect(action)


func _label(parent: Control, value: String, color: Color = INK, size_px: int = 14) -> void:
	var line := Label.new()
	parent.add_child(line)
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.Typography.apply(line, &"body", size_px)
	UI.set_ink(line, color)
	UI.set_copy(line, value)


func _t(key: String) -> String:
	return GameText.career_tree(key)
