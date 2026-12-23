extends RefCounted

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const GROUP_PREFIX := "group."


static func _t(key: String) -> String:
	return GameText.five_class(GROUP_PREFIX + key)


static func render(panel: CanvasLayer, parent: Control, uid: String) -> void:
	var row: Control = panel._row(parent)
	var expanded := bool(panel.get_meta("group_open", false))
	var current := str(panel.model.state.get("auto_study", ""))
	var label := _t("off") if current.is_empty() else _t("team") if current == "party" else str(panel._member_caption(current, false))
	panel._button(row, _t("close" if expanded else "open"), _toggle.bind(panel, not expanded)).name = "TeamStudy"
	panel._text(row, _t("current") % label)
	if not expanded: return
	var controls: Control = panel._row(parent)
	panel._button(controls, _t("balance"), _preview.bind(panel, "0"))
	var picker := OptionButton.new()
	controls.add_child(picker)
	for level in range(2, 101): picker.add_item(CopyFormat.level(level), level)
	picker.select(clampi(int(panel.get_meta("study_goal", 10)), 2, 100) - 2)
	picker.item_selected.connect(func(i: int) -> void: panel.set_meta("study_goal", i + 2))
	panel._button(controls, _t("to"), func() -> void: _preview(panel, str(picker.get_selected_id())))
	panel._button(controls, _t("break"), _preview.bind(panel, "break"))
	var preview: Dictionary = panel.get_meta("study_plan", {})
	if not preview.is_empty():
		panel._text(parent, preview.text)
		if preview.has("command"):
			panel._button(parent, _t("confirm"), _apply.bind(panel, preview.command)).name = "ConfirmTeamStudy"
	panel._text(parent, _t("hint"))
	var auto_row: Control = panel._row(parent)
	for key: String in ["", "party", uid]:
		var title := _t("off" if key == "" else "team" if key == "party" else "one")
		var btn: Button = panel._button(auto_row, title, _auto.bind(panel, key))
		btn.disabled = current == key


static func _toggle(panel: CanvasLayer, enabled: bool) -> void:
	panel.set_meta("group_open", enabled)
	panel.remove_meta("study_plan")
	panel._dirty()


static func _preview(panel: CanvasLayer, mode: String) -> void:
	var result: Dictionary = panel.model.availability("five_team_study", mode)
	var info := {"text":result.reason}
	if result.ok:
		var rows := PackedStringArray()
		for uid: String in result.changes:
			var change: Variant = result.changes[uid]
			var name := str(panel._member_caption(uid, false))
			rows.append(name + " " + (GameText.stage_drop(change) if mode == "break" else "%d → %d" % change))
		var cost := _t("books") % result.get("books", 0)
		if mode == "break":
			cost = _t("gold") % result.cost
			for key: String in result.stones: cost += "  %s ×%d" % [GameText.stage_drop(key), result.stones[key]]
		info["text"] = cost + "\n" + "\n".join(rows)
		info.command = mode + "|" + JSON.stringify(result)
	panel.set_meta("study_plan", info)
	panel._dirty()


static func _apply(panel: CanvasLayer, raw: String) -> void:
	panel.remove_meta("study_plan")
	panel._use("five_team_study", raw, _t("done"))


static func _auto(panel: CanvasLayer, target: String) -> void:
	panel.remove_meta("study_plan")
	panel._use("five_auto_study", target, _t("auto"))
