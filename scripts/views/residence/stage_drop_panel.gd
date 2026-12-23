extends VBoxContainer
## Display only. Each edit is rechecked by the action router.
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


func _t(key: String) -> String:
	return GameText.stage_drop(key)


var pending := ""
var review: HFlowContainer


func _change(send: Callable, arg: String, job: String, elapsed: int) -> void:
	if elapsed <= 0:
		send.call("five_drop", arg)
		return
	pending = arg
	for node in review.get_children():
		review.remove_child(node)
		node.queue_free()
	Dossier.label(review, _t("reset") % job, &"caption", 14, UI.SEAL)
	_button(review, _t("ok"), send.bind("five_drop", arg))
	_button(review, _t("cancel"), cancel_review)
	review.show()


func cancel_review() -> void:
	pending = ""
	review.hide()


func _button(row: Control, caption: String, callback: Callable, active := false) -> void:
	var button := Button.new()
	row.add_child(button)
	UI.set_copy(button, caption)
	Dossier.style_button(button, active, true)
	button.disabled = active
	button.pressed.connect(callback)


func setup(snapshot: Dictionary, send: Callable) -> void:
	name = "StageDrops"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(self, 10)
	var income := Dossier.column(Dossier.paper(self, Dossier.SAGE, 14, 11), 8)
	var heading := Dossier.line(income)
	Dossier.label(heading, _t("progress") % [snapshot.stage, snapshot.seconds], &"section", 16, Dossier.PINE)
	var rewards := HFlowContainer.new()
	income.add_child(rewards)
	UI.set_spacing(rewards, 14, 4)
	for key: String in snapshot.materials:
		if key == "stone": continue
		Dossier.resource(rewards, key, _t("stock") % [_t(key), snapshot.materials[key]], Dossier.PINE, 15)
	Dossier.label(rewards, _t("reward"), &"caption", 15, Dossier.PINE)
	if snapshot.materials.has("stone"):
		Dossier.label(income, _t("stone_progress") % int(snapshot.stone_ticks), &"caption", 14, Dossier.PINE, true)
	var progress := ProgressBar.new()
	progress.max_value = 600
	progress.value = snapshot.seconds
	progress.custom_minimum_size.y = 6
	progress.show_percentage = false
	Dossier.apply_style(progress, {"background":Dossier.surface(Color("#c7d6c5"), 0, 0, false), "fill":Dossier.surface(Dossier.LEAF, 0, 0, false)})
	income.add_child(progress)
	Dossier.label(self, _t("weapon"), &"section", 17, UI.INK)
	var choices := HFlowContainer.new()
	add_child(choices)
	UI.set_spacing(choices, 7, 5)
	for job: String in [""] + snapshot.roles.keys():
		var arg := "preference:%d:%s" % [snapshot.team, job]
		var caption: String = snapshot.roles.get(job, _t("any"))
		_button(choices, caption, _change.bind(send, arg, caption, int(snapshot.seconds)), job == snapshot.preference)
	review = HFlowContainer.new()
	review.name = "DropReview"
	add_child(review)
	UI.set_spacing(review, 7, 5)
	review.hide()
	Dossier.label(self, _t("hint"), &"caption", 14, Dossier.MUTED_INK, true)
	add_stones(snapshot, send)


func add_stones(snapshot: Dictionary, send: Callable) -> void:
	Dossier.label(self, _t("gems"), &"section", 17, UI.INK)
	var stones := GridContainer.new()
	stones.columns = 2
	add_child(stones)
	UI.set_spacing(stones, 14, 5)
	for key: String in snapshot.stones:
		var line := Dossier.line(stones, 8)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Dossier.label(line, _t(key), &"caption", 15, Dossier.MUTED_INK)
		Dossier.space(line)
		Dossier.label(line, str(snapshot.stones[key]), &"section", 16, Dossier.PINE)
	for i: int in snapshot.recipes.size():
		var recipe: Dictionary = snapshot.recipes[i]
		if not recipe.unlocked:
			Dossier.label(self, _t("synthesis") % [recipe.stage, i + 2], &"caption", 14, Dossier.MUTED_INK)
			break
		var row := HFlowContainer.new()
		add_child(row)
		_button(row, _t("up") % [i + 2, recipe.up, i + 1],
			send.bind("five_drop", "convert:%d:up:1" % (i + 1)))
		_button(row, _t("down") % [i + 2, recipe.down, i + 1],
			send.bind("five_drop", "convert:%d:down:1" % (i + 1)))
