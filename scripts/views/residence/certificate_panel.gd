extends VBoxContainer
## A record can be activated without disturbing the live party used for a challenge.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
var model: RefCounted
var team: int
var submit: Callable
var pending := ""
var feedback := ""
var selection: Dictionary
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")


func setup(source: RefCounted, which: int, send: Callable, remembered: Dictionary = {}) -> void:
	selection = remembered
	model = source
	team = which
	submit = send
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(self, 7)
	_render()


func _t(key: String) -> String:
	var entry := "cert." + key
	return GameText.five_class(entry)


func _team(index: int) -> String:
	return GameText.five_class("drop.team0") if index == 0 else GameText.five_class("drop.team1")


func _label(text: String) -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	UI.set_copy(label, text)


func _button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	parent.add_child(button)
	UI.set_copy(button, text)
	button.pressed.connect(callback)


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var book: Dictionary = model.class_certificates(team)
	_label(_t("title") % _team(team))
	if not feedback.is_empty(): _label(feedback)
	if book.selected.is_empty():
		_label(_t("none"))
		return
	var ids: Array = book.selected.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return book.selected[a].index > book.selected[b].index)
	var id: String = selection.get(team, book.active)
	if not book.selected.has(id): id = ids.front()
	var active: Dictionary = book.selected.get(book.active, {})
	if not active.is_empty():
		_label(_t("active") % (int(active.index) + 1))
	else:
		_label(_t("inactive"))
	var picker := OptionButton.new()
	picker.name = "IdleStage"
	add_child(picker)
	for key: String in ids:
		var caption := _t("stage") % [int(book.selected[key].index) + 1, book.best[key].seconds]
		if key == book.active: caption += "　" + _t("current")
		if book.pending.has(key): caption += "　" + _t("pending")
		picker.add_item(caption)
	picker.select(ids.find(id))
	picker.item_selected.connect(func(index: int) -> void:
		selection[team] = ids[index]
		_ask(""))
	var chosen: Dictionary = book.selected[id]
	_record(chosen, book, "selected", {} if book.active == id else active)
	if book.pending.has(id):
		_record(book.pending[id], book, "pending", chosen if active.is_empty() else active)
	_label(_t("tip") % [book.idle_pct, book.full_hours, book.slow_pct])


func _hero(uid: String) -> String:
	if not model.state.five_class.members.has(uid): return _t("lost_hero")
	return CopyFormat.meta(model.class_label(uid), CopyFormat.level(model.member_by_id(uid).get("level", 1)))


func _gear(uid: String) -> String:
	var item: Dictionary = model.state.five_class.inventory.get(uid, {})
	if item.is_empty(): return _t("lost_item")
	return "%s%s +%d" % [Dossier.gear_quality_name(item.q), GameText.gear_workshop(item.slot), item.get("enhance", 0)]


func _rate(income: Dictionary, key: String) -> float:
	return float(income.base[key]) + float(income.bonus[key])


func _record(cert: Dictionary, book: Dictionary, field: String, previous: Dictionary) -> void:
	var id: String = cert.stage_id
	var current: bool = field == "selected" and book.active == id
	var income: Dictionary = cert.income
	var status := "current" if current else field
	_label(_t("rate") % [_t(status), cert.seconds, income.multiplier, _t("cap") if income.capped else ""])
	_label(_t("income") % [_rate(income,"gold"), _rate(income,"handbooks"), _rate(income,"xp")])
	if not previous.is_empty():
		var delta := []
		for key: String in ["gold","handbooks","xp"]:
			delta.append(_rate(income,key) - _rate(previous.income,key))
		_label(_t("delta" if not book.active.is_empty() else "vs_saved") % delta)
	var units := PackedStringArray()
	for uid: String in cert.cells:
		units.append("%s [%d,%d]" % [_hero(uid),cert.cells[uid][0],cert.cells[uid][1]])
	_label(_t("holders") % ["、".join(units), _items(cert.equipment.map(_gear))])
	if not previous.is_empty():
		_label(_t("change") % [_diff(previous,cert), _diff(cert,previous)])
	var conflict: Dictionary = book.conflicts[field].get(id,{})
	if not conflict.is_empty():
		var who := _hero(conflict.uid) if conflict.field == "cells" else _gear(str(conflict.uid))
		if conflict.reason == "missing":
			_label(_t("missing") + " " + who)
		else:
			var peer: Dictionary = book.peer
			_label(_t("busy") % [_team(1-team), int(peer.index)+1, who])
		return
	var op := "stop" if current else "replace" if field == "pending" else "start"
	var raw: String = cert.command
	var row := HFlowContainer.new()
	add_child(row)
	if pending == raw:
		_button(row,_t("confirm"),_apply.bind(raw))
		_button(row,_t("cancel"),_ask.bind(""))
	else:
		_button(row,_t(op),_ask.bind(raw))


func _items(items: Array) -> String:
	return _t("empty") if items.is_empty() else "、".join(items)


func _diff(a: Dictionary,b: Dictionary) -> String:
	var items := []
	for uid: String in a.cells:
		if not b.cells.has(uid): items.append(_hero(uid))
	for uid: String in a.equipment:
		if uid not in b.equipment: items.append(_gear(uid))
	return _items(items)


func _ask(raw: String) -> void:
	pending = raw
	feedback = ""
	_render()


func _apply(raw: String) -> void:
	pending = ""
	var result: Dictionary = submit.call("five_certificate",raw)
	feedback = result.get("reason","")
	if is_inside_tree(): _render()
