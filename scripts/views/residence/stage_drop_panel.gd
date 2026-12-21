extends VBoxContainer
## Display only. Each edit is rechecked by the action router.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


func _t(key: String) -> String:
	return GameText.stage_drop(key)


func _label(caption: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"WashiInkBodyLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	UI.set_copy(label, caption)


func _button(row: Control, caption: String, callback: Callable, active := false) -> void:
	var button := Button.new()
	row.add_child(button)
	UI.set_copy(button, caption)
	button.disabled = active
	button.pressed.connect(callback)


func setup(snapshot: Dictionary, send: Callable) -> void:
	name = "StageDrops"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(self, 6)
	for key: String in snapshot.materials:
		_label(_t("title") % [_t("team%d" % snapshot.team), snapshot.stage, _t(key),
			snapshot.materials[key], snapshot.seconds])
	_label(_t("hint"))
	var choices := HFlowContainer.new()
	add_child(choices)
	for job: String in [""] + snapshot.roles.keys():
		var arg := "preference:%d:%s" % [snapshot.team, job]
		_button(choices, snapshot.roles.get(job, _t("any")), send.bind("five_drop", arg),
			job == snapshot.preference)
	var amounts := PackedStringArray()
	for key: String in snapshot.stones:
		amounts.append(_t("stock") % [_t(key), snapshot.stones[key]])
	_label("    ".join(amounts))
	for i: int in snapshot.recipes.size():
		var recipe: Dictionary = snapshot.recipes[i]
		if not recipe.unlocked:
			_label(_t("unlock") % [recipe.stage, i + 2])
			continue
		var row := HFlowContainer.new()
		add_child(row)
		_button(row, _t("up") % [i + 2, recipe.up, i + 1],
			send.bind("five_drop", "convert:%d:up:1" % (i + 1)))
		_button(row, _t("down") % [i + 2, recipe.down, i + 1],
			send.bind("five_drop", "convert:%d:down:1" % (i + 1)))
