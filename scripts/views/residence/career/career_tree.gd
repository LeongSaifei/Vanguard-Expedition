## Personal career and talent editor. Only the host can commit a quoted request.
extends VBoxContainer

signal confirmed(request: Dictionary)
signal navigate(section: String)
signal preview_changed

const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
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
		var previous: Dictionary = ui.get("career_editor", {})
		var tree := str(previous.get("tree", "common")) if previous.get("uid") == uid else "common"
		ui["career_editor"] = {"uid": uid, "revision": data.revision, "tree": tree, "request": {}, "plan": {}}
	_draft = ui.career_editor
	UI.set_spacing(self, 11)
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
	var page := str(_data.get("mode", ""))
	Notice.render(self, _draft)
	if page == "career" and mode == "talents":
		_gate(_t("finish_talents"), "talents")
		return
	if page == "talents" and mode == "career":
		_gate(_t("finish_career"), "skills")
		return
	if page != "talents":
		_branches(mode)
	if page == "career" or mode == "career": return
	var tabs := _row(self)
	for tree: String in ["common", "branch"]:
		var active: bool = _draft.tree == tree
		var link := Sheet.tab(tabs, _t("common" if tree == "common" else "exclusive"), active, _select.bind(tree))
		link.name = "CommonTree" if tree == "common" else "BranchTree"
		Sheet.ink_tab(link, active)
	var unchosen: bool = _draft.tree == "branch" and _career.branch_id.is_empty()
	var locked: bool = _data.quality < 1 or unchosen
	var points := _t("saved") % talent.available if locked else _t("points") % [talent.available, talent.spent]
	var balance := Sheet.paper(tabs, UI.PAPER_WARM if locked else Sheet.SAGE, 14, 5)
	var counter := Sheet.label(balance, points, &"section", 15, MUTED if locked else Sheet.LEAF)
	counter.name = "TalentPoints"
	if locked:
		var requires_class: bool = unchosen and _career.can_specialize
		var hint := _t("choose_first" if requires_class else "branch_gate" if unchosen else "white")
		_gate(hint, "skills" if requires_class else "quality", mode == "talents")
		if unchosen:
			_branch_preview()
		else:
			_tree(talent, true)
		return
	_tree(talent)
	var actions := _row(self)
	if talent.spent > 0:
		_button(actions, "ResetTree", _t("reset"), _edit.bind({"reset": _draft.tree}), _spent(talent) == 0)
		_button(actions, "ResetAll", _t("all"), _edit.bind({"reset": "all"}))
	if mode == "talents":
		var changed := 0
		for id: String in talent.nodes:
			if int(_data.talents.ranks.get(id, 0)) != int(talent.ranks.get(id, 0)): changed += 1
		var note := _t("pending") % changed
		if _draft.plan.refund_points > 0: note = CopyFormat.meta(note, _t("refund") % _draft.plan.refund_points)
		_label(actions, note, MUTED)
		_button(actions, "CancelDraft", _t("cancel"), _clear)
		UI.style_seal_button(_button(actions, "ConfirmTalents", _t("confirm"), _confirm))


func _gate(hint: String, destination: String, has_draft := false) -> void:
	var box := Sheet.paper(self, UI.PAPER_WARM, 12, 8)
	var line := _row(box)
	_label(line, hint, INK, 15)
	if has_draft:
		_button(line, "ReturnDraft", _t("return_draft"), _select.bind("common"))
	else:
		var title := _t("to_quality" if destination == "quality" else ("return_draft" if destination == "talents" else "to_branch"))
		var button := _button(line, "UnlockRoute", title, func() -> void: navigate.emit(destination))
		UI.style_seal_button(button)


func _branch_preview() -> void:
	var previews: Dictionary = _data.get("preview_nodes", {})
	if previews.is_empty(): return
	var row := _row(self)
	var chosen: String = _draft.get("inspect", _career.branches[0])
	if not previews.has(chosen): chosen = _career.branches[0]
	for branch: String in _career.branches:
		Sheet.tab(row, _branch_name(branch), branch == chosen, _inspect.bind(branch))
	_tree({"nodes":previews[chosen], "ranks":{}}, true)


func _inspect(branch: String) -> void:
	_draft.inspect = branch
	_render()


func _spent(talent: Dictionary) -> int:
	var spent := 0
	for id: String in talent.ranks:
		if talent.nodes[id].tree == _draft.tree: spent += int(talent.ranks[id])
	return spent


func _branches(mode: String) -> void:
	var current: String = _career.branch_id
	var target: String = _draft.request.get("choice_id", "")
	var head := _row(self)
	Sheet.label(head, _t("career"), &"heading", 20, Sheet.PINE).size_flags_horizontal = SIZE_EXPAND_FILL
	if _career.can_specialize:
		if current.is_empty():
			Sheet.label(head, _t("reselect" if _career.needs_reselection else "free"), &"caption", 14, UI.GREEN)
		elif not _career.free_respec_used:
			Sheet.label(head, _t("again"), &"caption", 14, UI.GREEN)
		else:
			var price: Dictionary = _draft.plan.get("cost", _data.respec_cost) if mode == "career" else _data.respec_cost
			var cost := CopyFormat.resource_bundle(price, CopyFormat.META_SPACE, false, false, "", true)
			head.add_child(ResourceText.description_label(cost, MUTED, 14))
	var cards := _row(self)
	UI.set_spacing(cards, 10)
	for i in _career.branches.size():
		var id: String = _career.branches[i]
		var kit: Dictionary = _data.kit.options[id]
		var bg := Sheet.SAGE if id == current else (Sheet.OCHRE if target == id else UI.PAPER_RAISED)
		var tile := Sheet.paper(cards, bg, 14, 14)
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		var body := VBoxContainer.new()
		tile.add_child(body)
		UI.set_spacing(body, 12)
		var caption: String = _t("current") % kit.name if id == current else kit.name
		var branch := _button(body, "Branch%d" % i, caption, _preview.bind({
			"action": "career", "target_uid": _uid, "choice_id": id,
		}), id == current or not _career.can_specialize or mode == "talents" or target == id)
		branch.custom_minimum_size.y = 46
		UI.Typography.apply(branch, &"section", 17)
		if branch.disabled:
			var highlighted := target == id or (target.is_empty() and id == current)
			Sheet.apply_style(branch, {"disabled": Sheet.surface(Sheet.PINE if highlighted else bg, 8, 5, false)},
				{"font_disabled_color": UI.IVORY if highlighted else MUTED})
		var cues := PackedStringArray()
		for key: String in ["tech", "passive", "ult"]:
			var cue: String = kit.get(key, _t("empty"))
			if id == current and key == "tech":
				for node: String in _data.talents.ranks:
					if _data.talents.nodes[node].get("replace_slot") == key:
						cue = _data.talents.nodes[node].name
			cues.append(cue)
		var summary := Sheet.label(body, CopyFormat.join_meta(cues), &"body", 15, INK, true)
		summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if not branch.disabled:
			Sheet.clickable(tile, branch.pressed.emit, caption)
	if not _career.can_specialize:
		_gate(_t("locked_branch"), "quality", mode == "talents")
	elif mode == "career":
		var check := _row(self)
		var refund := int(_draft.plan.refund_points)
		_label(check, _t("retain") % refund if refund else "", MUTED)
		_button(check, "CancelDraft", _t("cancel"), _clear)
		UI.style_seal_button(_button(check, "ConfirmBranch", _t("confirm_choice") % _branch_name(target), _confirm))


func _branch_name(id: String) -> String:
	return _data.kit.options[id].name


static func technique(job: String, effect: Dictionary) -> String:
	var info := []
	var target := job if job in ["cleric", "knight"] else "damage"
	var scale := 200 if target == "knight" and effect.kind == "double_cast" else 100
	info.append(GameText.career_tree(effect.kind + "_" + target) % roundi(effect.value * scale))
	if effect.has("followup"):
		var extra: Dictionary = effect.followup
		var args := [int(extra.seconds)]
		if extra.tag != "wall":
			args.push_front(roundi(extra.amount * (1 if extra.tag == "breach" else 100)))
		var follow_key := "follow_" + str(extra.tag)
		info.append(GameText.career_tree(follow_key) % args)
	return CopyFormat.join_meta(info)


func _tree(talent: Dictionary, read_only := false) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	add_child(grid)
	UI.set_spacing(grid, 12, 17)
	var cards := {}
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
	var spent := _spent(talent)
	var regular := ids.size()
	ids.append_array(special)
	for i in ids.size():
		if i == regular:
			grid = GridContainer.new()
			grid.columns = 2
			add_child(grid)
			UI.set_spacing(grid, 12, 12)
		var node: Dictionary = talent.nodes[ids[i]]
		var rank := int(talent.ranks.get(node.id, 0))
		var paper := PanelContainer.new()
		paper.name = "TalentNode%d" % i
		paper.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(paper)
		var unlocked: bool = node.requires.is_empty() or talent.ranks.has(node.requires)
		unlocked = not read_only and unlocked and spent >= node.threshold and _data.quality >= node.quality
		cards[node.id] = paper
		if not node.requires.is_empty() and cards.has(node.requires) and cards[node.requires].get_parent() == grid:
			var parent: Control = cards[node.requires]
			var ink := Color("#608468") if unlocked else Color("#b5aa91")
			paper.draw.connect(func() -> void:
				var start := Vector2(parent.size.x * 0.5, parent.size.y) + parent.position - paper.position
				var end := Vector2(paper.size.x * 0.5, 0)
				paper.draw_line(start, end, ink, 1.5, true)
				var mid := start.lerp(end, 0.5)
				paper.draw_colored_polygon(PackedVector2Array([mid + Vector2.UP * 4, mid + Vector2.RIGHT * 3,
					mid + Vector2.DOWN * 4, mid + Vector2.LEFT * 3]), ink))
		var before := int(_data.talents.ranks.get(node.id, 0))
		var color := Sheet.SAGE if rank > 0 else UI.PAPER_RAISED
		if not unlocked: color = UI.PAPER_WARM
		if rank != before: color = Sheet.OCHRE
		UI.set_panel_style(paper, Sheet.surface(color, 10, 7, unlocked))
		var card := VBoxContainer.new()
		paper.add_child(card)
		UI.set_spacing(card, 3)
		var row := _row(card)
		row.custom_minimum_size.y = 30
		var effect: Dictionary = node.effect
		var icon: String = {"atk":"weapon", "armor":"armor", "hp":"health"}.get(effect.get("stat", ""), "combat/skill")
		row.add_child(UI.icon_rect(icon, 20))
		var title := Sheet.label(row, node.name, &"section", 16, INK if unlocked else MUTED)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		var level := _t("rank") % [rank, node.max_rank]
		if not read_only and rank != before: level = _t("change_points") % [before, rank]
		if unlocked and rank > 0:
			var minus := _button(row, "Reduce%d" % i, "−", _edit.bind({"id": node.id, "rank": rank - 1}))
			minus.custom_minimum_size = Vector2(30, 30)
		Sheet.label(row, level, &"section", 14, RUST if rank != before else MUTED).name = "TalentRank%d" % i
		if unlocked and rank < node.max_rank:
			var full: bool = talent.available <= 0
			var add := _button(row, "Add%d" % i, "+", _edit.bind({"id": node.id, "rank": rank + 1}), full)
			add.custom_minimum_size = Vector2(30, 30)
			if not full: Sheet.clickable(paper, add.pressed.emit)
		var info := PackedStringArray()
		if node.has("group"):
			info.append(_t("core" if node.group == "core" else "tech_group"))
		if effect.kind in ["double_cast", "area_cast"]:
			info.append(technique(_career.base_class_id, effect))
		elif effect.kind == "cast_energy":
			info.append(_t(effect.kind) % int(effect.value))
		else:
			var stat := _t(effect.get("stat", effect.kind))
			var amount := float(effect.value) * 100
			var amount_text := String.num(amount * maxi(1, rank), 2).trim_suffix(".0")
			info.append(_t("per_point" if rank == 0 and node.max_rank > 1 else "step") % [stat, amount_text])
			if unlocked and rank < node.max_rank and talent.available > 0:
				var current := _t("step") % [stat, String.num(amount * rank, 2).trim_suffix(".0")]
				var after := _t("step") % [stat, String.num(amount * (rank + 1), 2).trim_suffix(".0")]
				paper.accessibility_description = CopyFormat.arrow_step(current, after)
		var detail := _row(card)
		_label(detail, CopyFormat.join_meta(info), UI.GREEN if rank > 0 else MUTED, 13)
		if read_only or unlocked: continue
		var missing := ""
		if _data.quality < node.quality:
			missing = _t("quality")
		elif not node.requires.is_empty() and not talent.ranks.has(node.requires):
			missing = _t("need") % talent.nodes[node.requires].name
		elif node.threshold > spent:
			missing = _t("threshold") % (int(node.threshold) - spent)
		Sheet.label(detail, missing, &"caption", 12, RUST)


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
		if request.action == "career" and _data.get("mode", "") == "career":
			preview_changed.emit()
			return
	elif result.reason == "no_change":
		_clear()
		return
	else:
		var known := ["over_budget", "prerequisite", "locked", "insufficient_resources"]
		Notice.show_error(_draft, _t(result.reason if result.reason in known else "blocked"))
	_render()


func _clear() -> void:
	var branch: bool = _draft.request.get("action", "") == "career" and _data.get("mode", "") == "career"
	_draft.request = {}
	_draft.plan = {}
	_draft.erase("notice")
	if branch:
		preview_changed.emit()
	else:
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
	Sheet.style_button(button, false, true)
	if key.begins_with("Reduce") or key.begins_with("Add"):
		Sheet.secondary(button)
		var available := key.begins_with("Add") and not disabled
		Sheet.apply_style(button, {
			"normal": Sheet.surface(Sheet.PINE if available else UI.PAPER_RECESS, 5, 2, false),
			"hover": Sheet.surface(Sheet.OCHRE, 5, 2, false),
			"disabled": Sheet.surface(Color.TRANSPARENT, 5, 2, false),
		}, {"font_color": UI.IVORY} if available else {})
	else:
		button.custom_minimum_size.y = 36
	UI.set_copy(button, value)
	button.disabled = disabled
	button.pressed.connect(action)
	return button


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
