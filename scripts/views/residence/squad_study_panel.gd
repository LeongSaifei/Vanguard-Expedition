extends RefCounted

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const GROUP_PREFIX := "group."


static func _t(key: String) -> String:
	return GameText.five_class(GROUP_PREFIX + key)


static func render(panel: CanvasLayer, parent: Control, uid: String) -> void:
	var row: Control = panel._row(parent)
	var expanded := bool(panel.get_meta("group_open", false))
	var current := str(panel.model.state.get("auto_study", ""))
	var label := _t("off") if current.is_empty() else _t("team") if current == "party" else str(panel._member_caption(current, false))
	var state: Dictionary = panel.model.state
	var party: Array = state.party
	var first := str(state.get("study_priority", ""))
	if current == "party" and first in party: label = _t("priority") % panel._member_caption(first, false)
	panel._button(row, _t("close" if expanded else "open"), _toggle.bind(panel, not expanded)).name = "TeamStudy"
	if not expanded: panel._text(row, _t("current") % label).accessibility_description = _t("hint")
	if not expanded: return
	if party != panel.get_meta("study_party", []):
		panel.set_meta("study_party", party.duplicate())
		panel.set_meta("study_selected", party.duplicate())
		panel.remove_meta("study_plan")
	var selected: Array = panel.get_meta("study_selected", [])
	var preview: Dictionary = panel.get_meta("study_plan", {})
	var members: Control = panel._row(parent)
	for id: String in party:
		var name := str(panel._member_caption(id))
		var diff: Dictionary = preview.get("changes", {})
		if diff.has(id):
			name += " → " + (str(diff[id][1]) if diff[id] is Array else GameText.stage_drop(diff[id]))
		Dossier.choice(members, name, id in selected, _mark.bind(panel, id))
	var controls: Control = panel._row(parent)
	var picker := OptionButton.new()
	controls.add_child(picker)
	for level in range(2, 101): picker.add_item(CopyFormat.level(level), level)
	picker.select(clampi(int(panel.get_meta("study_goal", 10)), 2, 100) - 2)
	picker.item_selected.connect(func(i: int) -> void:
		panel.set_meta("study_goal", i + 2)
		panel.remove_meta("study_plan")
		panel._dirty())
	Dossier.style_button(picker, false, true)
	panel._button(controls, _t("to"), func() -> void: _preview(panel, str(picker.get_selected_id())))
	panel._button(controls, _t("balance"), _preview.bind(panel, "0"))
	panel._button(controls, _t("break"), _preview.bind(panel, "break"))
	if not preview.is_empty():
		var line: Control = panel._row(parent)
		panel._text(line, preview.text)
		if preview.has("command"):
			panel._button(line, _t("confirm"), _apply.bind(panel, preview.command)).name = "ConfirmTeamStudy"
	_auto_controls(panel, parent, uid, current, first)


static func _mark(panel: CanvasLayer, uid: String) -> void:
	var selected: Array = panel.get_meta("study_selected")
	if uid in selected: selected.erase(uid)
	else: selected.append(uid)
	panel.remove_meta("study_plan")
	panel._dirty()


static func _auto_controls(panel: CanvasLayer, parent: Control, uid: String, current: String, first: String) -> void:
	var state: Dictionary = panel.model.state
	var row: Control = panel._row(parent)
	panel._text(row, _t("auto_mode")).accessibility_description = _t("hint")
	var mode := OptionButton.new()
	row.add_child(mode)
	mode.accessibility_description = _t("hint")
	var options := {"|":_t("off"), "party|":_t("team")}
	for member: String in state.party:
		options["party|" + member] = _t("priority") % panel._member_caption(member, false)
	for member: String in [uid, current]:
		if member not in ["", "party"]: options[member + "|"] = _t("only") % panel._member_caption(member, false)
	for key: String in options: mode.add_item(options[key])
	var previous := current + "|" + (first if first in state.party else "")
	var intended := str(panel.get_meta("auto_draft", previous))
	mode.select(options.keys().find(intended if intended in options else previous))
	mode.item_selected.connect(func(i: int) -> void: panel.set_meta("auto_draft", options.keys()[i]))
	Dossier.style_button(mode, false, true)
	panel._text(row, _t("reserve")).accessibility_description = _t("hint")
	var reserve := SpinBox.new()
	reserve.max_value = 1000000000
	reserve.value = float(panel.get_meta("reserve_draft", state.get("study_reserve", 0)))
	reserve.value_changed.connect(func(amount: float) -> void: panel.set_meta("reserve_draft", int(amount)))
	reserve.custom_minimum_size.x = 90
	reserve.custom_arrow_step = 100.0
	Dossier.apply_style(reserve, {}, {"up_icon_modulate":Dossier.PINE, "down_icon_modulate":Dossier.PINE})
	row.add_child(reserve)
	panel._button(row, _t("save"), func() -> void:
		reserve.apply()
		var picked: String = options.keys()[mode.selected]
		_auto(panel, picked.get_slice("|", 0) + "@%d@" % int(reserve.value) + picked.get_slice("|", 1)))


static func _toggle(panel: CanvasLayer, enabled: bool) -> void:
	panel.set_meta("group_open", enabled)
	panel.remove_meta("auto_draft")
	panel.remove_meta("reserve_draft")
	panel.remove_meta("study_plan")
	panel._dirty()


static func _preview(panel: CanvasLayer, mode: String) -> void:
	var selected: Array = panel.get_meta("study_selected", [])
	if selected.is_empty():
		panel.set_meta("study_plan", {"text":_t("no_selection")})
		panel._dirty()
		return
	var ids := PackedStringArray()
	for uid: String in panel.model.state.party:
		if uid in selected: ids.append(uid)
	var request := mode + "@" + ",".join(ids)
	var result: Dictionary = panel.model.availability("five_team_study", request)
	var info := {"text":result.reason}
	if result.ok:
		info.changes = result.changes
		var cost := _t("books") % result.get("books", 0)
		if mode == "break":
			cost = _t("gold") % result.cost
			for key: String in result.stones: cost += "  %s ×%d" % [GameText.stage_drop(key), result.stones[key]]
		info["text"] = cost
		info.command = request + "|" + JSON.stringify(result)
	panel.set_meta("study_plan", info)
	panel._dirty()


static func _apply(panel: CanvasLayer, raw: String) -> void:
	panel.remove_meta("study_plan")
	panel._use("five_team_study", raw, _t("done"))


static func _auto(panel: CanvasLayer, target: String) -> void:
	panel.remove_meta("study_plan")
	panel.remove_meta("auto_draft")
	panel.remove_meta("reserve_draft")
	panel._use("five_auto_study", target, _t("auto"))
