## Personal career and talent editor. Only the host can commit a quoted request.
extends VBoxContainer

signal confirmed(request: Dictionary)

signal navigate(section: String)
signal preview_changed
signal form_preview(ranks: Dictionary)

const FormCard := preload("res://scripts/views/codex/codex_card.gd")
const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const INK := Color("#37483e")
const MUTED := Color("#685944")
const RUST := Color("#923e27")

const Growth = preload("res://scripts/views/residence/career/growth_path.gd")
const NODE_ICONS := {
	"power":"weapon", "pierce":"armor", "execute":"skill", "echo":"speed", "sweep":"combat/range",
	"crowd":"party", "bleed":"health", "expose":"armor", "drain":"health", "guard":"armor",
	"slow":"speed", "haste":"speed", "desperate":"weapon", "flurry":"inscription", "nova":"inscription"
}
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
	var previous: Dictionary = ui.get("career_editor", {})
	if previous.get("uid") != uid or previous.revision != data.revision:
		var keep: bool = previous.get("uid") == uid and previous.get("branch", "") == ""
		var slot := str(previous.get("tree", "basic")) if keep else "basic"
		var inspect := str(previous.get("inspect", "")) if keep else ""
		ui["career_editor"] = {"uid": uid, "revision": data.revision, "tree": slot, "inspect": inspect, "branch": "", "request": {}, "plan": {}}
	_draft = ui.career_editor
	if ui.has("suggest_slot") and _draft.request.is_empty():
		_draft.tree = ui.suggest_slot
		_draft.inspect = ""
	ui.erase("suggest_slot")
	if ui.has("lesson_slot"):
		if _draft.branch != "":
			_draft.branch = ""
			_draft.request = {}
			_draft.plan = {}
		_draft.tree = ui.lesson_slot
		_draft.inspect = ""
		ui.erase("lesson_slot")
	UI.set_spacing(self, 8)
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
	if _data.get("mode", "") == "career":
		Notice.render(self, _draft)
		_form_cards(mode)
		return
	form_preview.emit(talent.ranks)
	_branches(mode)
	Notice.render(self, _draft)
	var slot: String = _draft.tree
	var pool: Dictionary = talent.pools[slot]
	var branch: String = _draft.branch if _draft.branch != "" else _career.branch_id
	var future: Dictionary = _data.previews[branch]
	var previewing: bool = not _draft.branch.is_empty()
	var read_only: bool = previewing or not pool.unlocked
	var tabs := _row(self)
	for key: String in SLOTS:
		var p: Dictionary = talent.pools[key]
		var caption := _t(key)
		if not p.unlocked:
			caption = CopyFormat.meta(caption, _t("locked_tab"))
		elif p.available > 0 and not previewing and _has_nodes(talent, key):
			caption = CopyFormat.meta(caption, _t("node_points") % p.available)
		var tab := Sheet.tab(tabs, caption, key == slot, _select.bind(key))
		tab.name = "Skill_" + key
		tab.accessibility_description = _t("point_usage") % [p.spent, p.available] if p.unlocked else _t("open_" + key)
		Sheet.tab_icon(tab, Growth.ICONS[key], 16, key == slot)
	if branch.is_empty() and slot in ["passive", "ult"]:
		_branch_comparison(slot, mode)
		if mode == "talents": _draft_actions(_row(self), talent)
		return
	var source: Dictionary = future if read_only else _data
	var profile: Dictionary = source.profile
	var title := Growth.skill_title(profile, slot)
	if title.is_empty(): title = str(source.kit.get(slot, _t(slot)))
	var state := _t("open_" + slot) if read_only else _t("learned")
	title = CopyFormat.meta(title, state)
	if slot == "ult": title = CopyFormat.meta(title, GameText.five_class("skill.energy"))
	var sheet := Sheet.paper(self, Sheet.CREAM, 12, 7)
	var lines := Sheet.column(sheet, 4)
	var head := _row(lines)
	var skill_title := Sheet.label(head, title, &"heading", 18, Sheet.PINE)
	skill_title.name = "SkillHeader"
	Sheet.space(head)
	var usable := _has_nodes(source.talents, slot)
	if not usable:
		Sheet.label(head, _t("no_talents"), &"caption", 14, MUTED)
	elif not read_only and pool.total == 0:
		Sheet.label(head, _t("first"), &"caption", 14, RUST)
	elif not read_only:
		Sheet.label(head, _t("point_usage") % [pool.spent, pool.available], &"section", 15, INK).name = "PointBalance"
	if usable:
		var limit := _t("point_cap") % future.talents.pools[slot].total
		UI.set_spacing(head, 12)
		var cap := Sheet.label(head, limit, &"caption", 13, MUTED)
		cap.accessibility_description = _t("pool_hint") % _t(slot)
	_label(lines, Growth.skill_effect(profile, slot), MUTED, 15).name = "SkillDescription"
	if usable:
		_tree(future.talents if read_only else talent, read_only)
	else:
		_branch_comparison(slot, mode)
	var actions := _row(self)
	if not read_only and (usable or pool.spent > 0):
		var reset := _button(actions, "ResetTree", _t("reset"), _edit.bind({"reset": slot}), pool.spent == 0)
		reset.accessibility_description = _t("node_reset")
	if mode == "talents":
		_draft_actions(actions, talent)
	elif usable and not read_only:
		Sheet.space(actions)
		Sheet.label(actions, _t("tip"), &"caption", 13, MUTED)


func _has_nodes(talent: Dictionary, slot: String) -> bool:
	for node: Dictionary in talent.nodes.values():
		if node.slot == slot and node.effect.kind != "noop": return true
	return false


func _branch_comparison(slot: String, mode: String) -> void:
	var heading := _t("open_" + slot) if slot in ["passive", "ult"] else _t("one_of_two")
	var heading_row := _row(self)
	Sheet.label(heading_row, heading, &"section", 16, Sheet.PINE).name = "BranchHeading"
	Sheet.space(heading_row)
	Sheet.label(heading_row, _t("teach"), &"caption", 14, MUTED)
	var cards := _row(self)
	UI.set_spacing(cards, 14)
	cards.size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	for i in _career.branches.size():
		var id: String = _career.branches[i]
		var profile: Dictionary = _data.previews[id].profile
		var active: bool = id == _career.branch_id
		var selected: bool = id == _draft.branch
		var tile := Sheet.paper(cards, Sheet.SAGE if active or selected else Sheet.CREAM, 11, 10)
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		var body := Sheet.column(tile, 8)
		var form: Dictionary = _data.routes[id]
		var portrait := FormCard.new()
		body.add_child(portrait)
		portrait.name = "Branch%d" % i
		portrait.configure_form(_data.get("library"), form, _branch_name(id), active, selected, active, i + 1)
		portrait.custom_minimum_size.y = 112
		portrait.size_flags_vertical = SIZE_EXPAND_FILL
		portrait.disabled = mode == "talents" or active or selected
		if not portrait.disabled:
			portrait.pressed.connect(_browse.bind(id))
			portrait.accessibility_description = _t("preview") % _branch_name(id)
		for ability: String in ["passive", "ult"]:
			var title := _row(body)
			title.add_child(UI.icon_rect(Growth.ICONS[ability], 16))
			Sheet.label(title, _t(ability), &"caption", 14, MUTED)
			Sheet.label(title, Growth.skill_title(profile, ability), &"section", 15, INK)
			if ability == "ult":
				Sheet.space(title)
				Sheet.label(title, GameText.five_class("skill.energy"), &"caption", 13, MUTED)
			var effect := _label(body, Growth.skill_effect(profile, ability), MUTED, 14)
			effect.name = "SkillDescription"
			effect.custom_minimum_size.y = 42
			effect.mouse_filter = MOUSE_FILTER_IGNORE


static func available_points(talent: Dictionary, slot := "") -> int:
	var total := 0
	var seen := {}
	for node: Dictionary in talent.get("nodes", {}).values():
		if node.effect.kind == "noop" or seen.has(node.slot) or (slot != "" and node.slot != slot): continue
		seen[node.slot] = true
		total += int(talent.pools[node.slot].available)
	return total


func _browse(id: String) -> void:
	if _draft.branch == "": _draft.origin_slot = _draft.tree
	_draft.branch = id
	_draft.tree = "ult" if _draft.tree == "ult" else "passive"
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
	UI.set_spacing(row, 8)
	var current: String = _career.branch_id
	var target: String = _draft.branch
	var title := Glossary.job_name(_career.base_class_id) if current.is_empty() else _branch_name(current)
	var note := _t("locked_branch") if not _career.can_specialize else _t("free")
	if not current.is_empty(): note = _t("again") if not _career.free_respec_used else _t("one_of_two")
	Sheet.label(row, title, &"heading", 17, Sheet.PINE)
	if target.is_empty():
		_label(row, note, MUTED, 14)
		if not _has_nodes(_data.talents, _draft.tree): return
		for i in _career.branches.size():
			var id: String = _career.branches[i]
			if id != current:
				var button := _button(row, "Branch%d" % i, _t("preview") % _branch_name(id), _browse.bind(id), mode == "talents")
				Sheet.ink_tab(button, false)
		return
	var info := _t("preview") % _branch_name(target)
	var pools: Dictionary = _data.talents.pools
	var refund := int(_draft.plan.get("refund_points", pools.passive.spent + pools.ult.spent))
	if refund > 0: info = CopyFormat.meta(info, _t("retain") % refund)
	_label(row, info, INK, 14)
	_button(row, "CancelDraft", _t("back"), _clear)
	var confirm := _button(row, "ConfirmBranch", _t("specialize" if current.is_empty() else "switch"), _confirm, mode != "career")
	if not confirm.disabled: UI.style_seal_button(confirm)
	if current.is_empty() or not _career.free_respec_used:
		_label(self, note, MUTED, 14)
	else:
		var cost := CopyFormat.resource_bundle(_data.respec_cost, CopyFormat.META_SPACE, false, false, "", true)
		add_child(ResourceText.description_label(CopyFormat.meta(_t("paid"), cost), MUTED, 14))


func _branch_name(id: String) -> String:
	var title := GameCatalogView.career_title(id)
	return title if not title.is_empty() else _data.kit.options[id].name


func _draft_actions(actions: Control, talent: Dictionary) -> void:
	var changes := []
	for id: String in talent.nodes:
		var before := int(_data.talents.ranks.get(id, 0))
		var after := int(talent.ranks.get(id, 0))
		if before != after:
			var node: Dictionary = talent.nodes[id]
			changes.append("%s　%s %s" % [_t(node.slot), "+" if after else "−", node.name])
	Sheet.space(actions)
	var status := _t("node_change") % changes.size()
	if _draft.plan.refund_points > 0:
		status = CopyFormat.meta(status, _t("preview_cost") % _draft.plan.refund_points)
	var summary := Sheet.label(actions, status, &"section", 14, RUST)
	summary.accessibility_description = "\n".join(changes)
	_button(actions, "CancelDraft", _t("cancel"), _clear)
	var confirm := _button(actions, "ConfirmTalents", _t("confirm"), _confirm)
	confirm.accessibility_description = summary.accessibility_description
	UI.style_seal_button(confirm)


func _tree(talent: Dictionary, read_only: bool) -> void:
	var nodes := []
	for node: Dictionary in talent.nodes.values():
		if node.slot == _draft.tree:
			nodes.append(node)
	if nodes.is_empty(): return
	nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.depth < b.depth if a.depth != b.depth else a.lane < b.lane)
	var selected: Dictionary = talent.nodes.get(_draft.inspect, nodes[0])
	if selected.slot != _draft.tree: selected = nodes[0]
	var grid := GridContainer.new()
	grid.name = "TalentPaths"
	grid.columns = 4
	add_child(grid)
	UI.set_spacing(grid, 13, 10)
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	var tiles := {}
	var gates: Array = []
	var detail := Sheet.paper(self, Color("#faf1de"), 12, 6)
	var info := Sheet.column(detail, 3)
	var title := _row(info)
	var heading := Sheet.label(title, "", &"heading", 17, Sheet.PINE)
	var condition := _label(title, "", MUTED, 14)
	var effect := _label(info, "", INK, 15)
	effect.name = "NodeDescription"
	var show_detail := func(node: Dictionary) -> void:
		UI.set_copy(heading, node.name)
		UI.set_copy(condition, _node_state(node, talent, read_only))
		UI.set_ink(condition, RUST if node.has("group") else MUTED)
		UI.set_copy(effect, node.description)
	show_detail.call(selected)
	for i in nodes.size():
		var node: Dictionary = nodes[i]
		var gated: bool = int(_data.breaks) < node.breaks
		if i % 3 == 0:
			var caption := _t("tree_step") % node.breaks if node.breaks else _t("tree_open")
			var gate := Sheet.label(grid, caption if node.breaks not in gates else "", &"caption", 13, MUTED if gated else Sheet.LEAF)
			gate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			gate.custom_minimum_size.x = 38
			gates.append(node.breaks)
		var active: bool = talent.ranks.has(node.id)
		var needs: bool = node.requires != "" and not talent.ranks.has(node.requires)
		var locked: bool = gated or needs or read_only or node.effect.kind == "noop"
		var available: bool = not locked and talent.pools[node.slot].available > 0
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		tile.size_flags_vertical = SIZE_EXPAND_FILL
		tile.custom_minimum_size.y = 34
		grid.add_child(tile)
		tiles[node.id] = tile
		var fill := Sheet.PINE if active else (Color("#e7dfcf") if locked else Sheet.CREAM)
		if selected.id == node.id:
			fill = Color("#37705e") if active else Color("#f5dfaf")
		UI.set_panel_style(tile, Sheet.surface(fill, 3, 2, not locked))
		var row := _row(tile)
		UI.set_spacing(row, 1)
		var inspect := _button(row, "Node%d" % i, node.name, _inspect.bind(node.id))
		inspect.custom_minimum_size = Vector2(0, 28)
		inspect.size_flags_horizontal = SIZE_EXPAND_FILL
		var ink := UI.IVORY if active else (MUTED if locked else Sheet.PINE)
		var clear := Sheet.surface(Color.TRANSPARENT, 2, 0, false)
		Sheet.apply_style(inspect, {"normal":clear, "pressed":clear, "hover":Sheet.surface(Color(0.91,0.69,0.35,0.19), 2, 0, false)},
			{"font_color":ink, "font_hover_color":Sheet.BRASS if active else RUST, "font_pressed_color":ink})
		var symbol: String = NODE_ICONS.get(node.effect.kind, "skill")
		if gated: symbol = "lock"
		Sheet.tab_icon(inspect, symbol, 16, active)
		inspect.accessibility_description = _node_info(node, talent, read_only)
		inspect.mouse_entered.connect(show_detail.bind(node))
		inspect.mouse_exited.connect(show_detail.bind(selected))
		if not read_only:
			var op := _button(row, ("Reduce%d" if active else "Add%d") % i, "−" if active else "+",
				_edit.bind({"id":node.id, "rank":0 if active else 1}), not active and not available)
			op.custom_minimum_size = Vector2(30, 28)
			op.mouse_entered.connect(show_detail.bind(node))
			op.mouse_exited.connect(show_detail.bind(selected))
			op.accessibility_description = _t("node_reset") if active else (_t("node_cost") if available else inspect.accessibility_description)
			op.accessibility_name = CopyFormat.meta(node.name, op.accessibility_description)
			if not active and not available: UI.set_copy(op, "")
	grid.draw.connect(_draw_tree.bind(grid, nodes, tiles, talent.ranks))
	grid.sort_children.connect(grid.queue_redraw)


func _node_info(node: Dictionary, talent: Dictionary, read_only: bool) -> String:
	var context := _node_state(node, talent, read_only)
	return CopyFormat.meta(node.name, context) + "\n" + str(node.description)


func _node_state(node: Dictionary, talent: Dictionary, read_only: bool) -> String:
	var notes := []
	if node.effect.kind == "noop": return _t("talent_wait")
	if talent.ranks.has(node.id):
		notes.append(_t("node_done" if _data.talents.ranks.has(node.id) else "node_pending"))
	else:
		if int(_data.breaks) < node.breaks: notes.append(_t("gate") % node.breaks)
		if node.requires != "" and not talent.ranks.has(node.requires):
			notes.append(_t("node_req") % talent.nodes[node.requires].name)
		if notes.is_empty() and not read_only:
			notes.append(_t("node_cost" if talent.pools[node.slot].available > 0 else "node_empty"))
	if node.has("group"):
		for other: Dictionary in talent.nodes.values():
			if other.slot == node.slot and other.id != node.id and other.get("group") == node.group:
				notes.append(_t("node_replaced" if talent.ranks.has(other.id) else "node_swap") % other.name)
	return CopyFormat.join_meta(notes)


static func _draw_tree(grid: Control, nodes: Array, tiles: Dictionary, ranks: Dictionary) -> void:
	for node: Dictionary in nodes:
		if not tiles.has(node.requires): continue
		var before: Control = tiles[node.requires]
		var after: Control = tiles[node.id]
		var start := (before.position + before.size * Vector2(0.5, 1)).round()
		var end := (after.position + after.size * Vector2(0.5, 0)).round()
		var ink := Sheet.LEAF if ranks.has(node.id) else (Color("#b78239") if ranks.has(node.requires) else Color("#af9c7c"))
		grid.draw_line(start, end, ink, 2.0, true)
		grid.draw_circle((start + end) * 0.5, 2.7, ink, true, -1, true)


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
		if request.action == "career" and _data.get("mode", "") == "career":
			preview_changed.emit()
			return
	elif result.reason == "no_change":
		_clear()
		return
	else:
		var known := ["over_budget", "prerequisite", "locked", "insufficient_resources"]
		Notice.show_error(_draft, _t(result.reason if result.reason in known else "blocked"))
		if request.action == "career" and _data.get("mode") == "career":
			preview_changed.emit()
			return
	_render()


func _clear() -> void:
	var route: bool = _draft.has("route")
	_draft.erase("route")
	_draft.erase("slot")
	if _draft.branch != "":
		_draft.tree = _draft.get("origin_slot", "basic")
		_draft.branch = ""
		_draft.inspect = ""
	_draft.request = {}
	_draft.plan = {}
	_draft.erase("notice")
	if route and _data.get("mode") == "career":
		preview_changed.emit()
		return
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


func current_form() -> String:
	var base: String = _career.base_class_id
	var branch: String = _career.branch_id
	if branch.is_empty(): return base
	for id: String in _data.routes[branch].children:
		if int(_data.talents.ranks.get(id, 0)) > 0: return id
	return branch


func preview_route() -> Dictionary:
	if _draft.request.get("action") == "talents": return {}
	var key := str(_draft.get("route", ""))
	return _data.routes.get(key, {}) if key != current_form() else {}


func preview_slot() -> String:
	return str(_draft.get("slot", "tech"))


func select_slot(slot: String) -> void:
	_draft.slot = slot
	preview_changed.emit()


func _choose_route(key: String) -> void:
	if _data.get("overview", false):
		if _draft.request.get("action") == "talents":
			navigate.emit("talents")
			return
		if key == current_form():
			preview_changed.emit()
			return
	if _draft.request.get("action") == "talents": return
	if key == current_form():
		_clear()
		return
	_draft.request = {}
	_draft.plan = {}
	_draft.erase("notice")
	_draft.erase("slot")
	_draft.route = key
	_draft.slot = "passive" if key != _career.base_class_id else "basic"
	var node: Dictionary = _data.routes[key]
	if not _data.get("offer", false) and _career.can_specialize and key == node.branch and key != _career.branch_id:
		_preview({"action": "career", "target_uid": _uid, "choice_id": key})
	elif _data.get("mode") == "career":
		preview_changed.emit()
	else:
		_render()


func _route_actions(mode: String, preview: Dictionary) -> void:
	if _data.get("offer", false) and preview.is_empty(): return
	var bar := _row(self)
	bar.name = "RouteActions"
	bar.custom_minimum_size.y = 36
	UI.set_spacing(bar, 10)
	var offer: bool = _data.get("offer", false)
	var current: String = _career.branch_id
	var branch := str(preview.get("branch", ""))
	var leaf := preview.has("effect")
	var hint := ""
	if not preview.is_empty() and branch.is_empty():
		hint = _t("base")
	elif offer:
		hint = _t("locked_branch") if not leaf else _t("route_via") % _branch_name(branch)
	elif not _career.can_specialize:
		hint = _t("locked_branch")
		if leaf: hint = CopyFormat.meta(hint, _t("route_via") % _branch_name(branch))
	elif leaf and branch == current:
		var talent: Dictionary = _data.talents
		var spent := 0
		for key: String in talent.ranks:
			if talent.nodes[key].tree == "branch": spent += int(talent.ranks[key])
		hint = _t("route_points") % talent.available
		if not talent.ranks.has(preview.requires) or spent < preview.threshold:
			hint = _t("route_requires") % [preview.prerequisite, preview.threshold]
	elif current.is_empty():
		hint = _t("reselect" if _career.needs_reselection else "free")
	elif not _career.free_respec_used:
		hint = _t("again")
	else:
		var price: Dictionary = _draft.plan.get("cost", _data.respec_cost)
		var cost := CopyFormat.resource_bundle(price, CopyFormat.META_SPACE, false, false, "", true)
		bar.add_child(ResourceText.description_label(cost, MUTED, 14))
	var refund := int(_draft.plan.get("refund_points", 0))
	if refund > 0: hint = CopyFormat.meta(hint, _t("retain") % refund)
	var note := Sheet.label(bar, hint, &"body", 14, MUTED, true)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	if not preview.is_empty():
		note.name = "BranchPreview"
		_button(bar, "CancelDraft", _t("cancel" if mode == "career" else "route_back"), _clear)
	if offer: return
	var action: Button
	if not _career.can_specialize:
		action = _button(bar, "UnlockRoute", _t("route_open"), func() -> void: navigate.emit("level"))
	elif mode == "career":
		action = _button(bar, "ConfirmBranch", _t("confirm_choice") % _branch_name(branch), _confirm)
	elif leaf and branch != current:
		action = _button(bar, "RouteBranch", _t("route_via") % _branch_name(branch), _choose_route.bind(branch))
	elif not current.is_empty() and (branch == current or preview.is_empty()):
		action = _button(bar, "RouteTalents", _t("route_talents"), _open_technique.bind(preview.key if leaf else ""))
	if action: UI.style_seal_button(action)


static func _layout_routes(diagram: Control, nodes: Dictionary) -> void:
	var area := diagram.size
	if area.x <= 0 or area.y <= 0: return
	var step := floorf(area.y / (2 if nodes.size() == 3 else 3))
	var gap := clampf(roundf(step * 0.15), 14, 26)
	var height := floorf(step - gap)
	var width := floorf(minf(area.x * (0.38 if nodes.size() == 3 else 0.224), height * 1.54))
	for tile: FormCard in nodes.values():
		var tier := int(tile.get_meta("column"))
		var index := int(tile.get_meta("row"))
		var center := area.x * (index + 0.5) / (1 << tier)
		tile.size = Vector2(width, height)
		tile.position = Vector2(roundf(center - width * 0.5), tier * step + floorf(gap * 0.5))
	diagram.queue_redraw()


static func _draw_links(canvas: Control, tiles: Dictionary, forms: Dictionary, current: String, focus: String) -> void:
	for layer in 3:
		for key: String in forms:
			var start: Vector2 = tiles[key].position + tiles[key].size * Vector2(0.5, 1)
			for id: String in forms[key].children:
				var preview := current != focus and (id == focus or focus.begins_with(id + "."))
				var learned := id == current or current.begins_with(id + ".")
				if layer != (2 if preview else (1 if learned else 0)): continue
				var end: Vector2 = tiles[id].position + tiles[id].size * Vector2(0.5, 0)
				var mid := roundf((start.y + end.y) * 0.5)
				var ink := Color("bd802d") if preview else (Sheet.LEAF if learned else Color("a89a80"))
				canvas.draw_polyline(PackedVector2Array([start, Vector2(start.x, mid), Vector2(end.x, mid), end]), ink, 2.8 if layer else 1.6, true)
				canvas.draw_circle(Vector2(start.x, mid), 3, ink, true, -1, true)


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


func _form_cards(mode: String) -> void:
	var base: String = _career.base_class_id
	var forms: Dictionary = _data.routes
	var current := current_form()
	var preview := preview_route()
	var focus := str(preview.get("key", current))
	var overview: bool = _data.get("overview", false)
	if not overview:
		var heading := _row(self)
		Sheet.label(heading, _t("route_preview" if not preview.is_empty() else "one_of_two"), &"heading", 18, Sheet.PINE)
		Sheet.space(heading)
		Sheet.label(heading, _t("teach"), &"caption", 14, MUTED)
	var diagram := Control.new()
	diagram.name = "FormTree"
	add_child(diagram)
	diagram.custom_minimum_size = Vector2(460, 224 if overview else 292)
	diagram.size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	diagram.mouse_filter = MOUSE_FILTER_IGNORE
	var nodes := {}
	for key: String in forms:
		var form: Dictionary = forms[key]
		var active := key == current
		var known: bool = active or key == base or key == _career.branch_id
		var tile := FormCard.new()
		diagram.add_child(tile)
		var column := 0 if key == base else (2 if form.has("effect") else 1)
		var index := 0 if column == 0 else int(forms[base].children.find(form.branch))
		if column == 2: index = index * 2 + forms[form.branch].children.find(key)
		tile.name = ["BaseForm", "Branch%d" % index, "Technique%d" % index][column]
		tile.set_meta("column", column)
		tile.set_meta("row", index)
		var title := GameCatalogView.character_title(form.visual)
		tile.configure_form(_data.get("library"), form, title, known, key == focus, active, nodes.size() + 1)
		if form.has("effect"):
			tile.accessibility_description = CopyFormat.meta(tile.accessibility_description, technique(base, form.effect))
		if column == 1:
			var cues := GameCatalogView.career_skill_names(form.handler)
			tile.accessibility_description = CopyFormat.join_meta([title, _t("passive") + " " + cues.passive, _t("ult") + " " + cues.ult])
		tile.disabled = not overview and (key == focus or mode == "talents")
		tile.pressed.connect(_choose_route.bind(key))
		nodes[key] = tile
	diagram.resized.connect(_layout_routes.bind(diagram, nodes))
	diagram.draw.connect(_draw_links.bind(diagram, nodes, forms, current, focus))
	_layout_routes(diagram, nodes)
	if not overview: _route_actions(mode, preview)


func _open_technique(id: String) -> void:
	_draft.tree = "passive"
	_draft.focus_talent = id
	_draft.erase("route")
	_draft.erase("slot")
	navigate.emit("talents")
