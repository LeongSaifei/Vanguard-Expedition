extends VBoxContainer
## A record can be activated without disturbing the live party used for a challenge.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
var model: RefCounted
var team: int
var submit: Callable
var pending := ""
var feedback := ""


func setup(source: RefCounted, which: int, send: Callable) -> void:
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
	_label(_t("tip"))
	var ids: Array = book.selected.keys()
	if not book.active.is_empty():
		ids.erase(book.active)
		ids.push_front(book.active)
	for id: String in ids:
		var chosen: Dictionary = book.selected[id]
		_label(_t("stage") % [int(chosen.index) + 1, book.best[id].seconds])
		_record(chosen, book, "selected", {})
		if book.pending.has(id):
			_record(book.pending[id], book, "pending", chosen)


func _hero(uid: String) -> String:
	if not model.state.five_class.members.has(uid): return uid
	return "%s (%s)" % [model.class_label(uid), uid]


func _record(cert: Dictionary, book: Dictionary, field: String, previous: Dictionary) -> void:
	var id: String = cert.stage_id
	var current: bool = field == "selected" and book.active == id
	var income: Dictionary = cert.income
	var status := "current" if current else field
	_label(_t("rate") % [_t(status), cert.seconds, income.multiplier, _t("cap") if income.capped else ""])
	_label(_t("income") % [income.base.gold, income.bonus.gold, income.base.handbooks, income.bonus.handbooks, income.base.xp, income.bonus.xp])
	var units := PackedStringArray()
	for uid: String in cert.cells:
		units.append("%s [%d,%d]" % [_hero(uid),cert.cells[uid][0],cert.cells[uid][1]])
	_label(_t("holders") % [", ".join(units), _items(cert.equipment)])
	if not previous.is_empty():
		_label(_t("change") % [_diff(previous,cert), _diff(cert,previous)])
	var conflict: Dictionary = book.conflicts[field].get(id,{})
	if not conflict.is_empty():
		var who := _hero(conflict.uid) if conflict.field == "cells" else "#" + str(conflict.uid)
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
	return _t("empty") if items.is_empty() else ", ".join(items)


func _diff(a: Dictionary,b: Dictionary) -> String:
	var items := []
	for uid: String in a.cells:
		if not b.cells.has(uid): items.append(_hero(uid))
	for uid: String in a.equipment:
		if uid not in b.equipment: items.append("#"+uid)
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
