extends VBoxContainer
## A record can be activated without disturbing the live party used for a challenge.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
var model: RefCounted
var team: int
var submit: Callable
var pending := ""
var feedback := ""
var focus_id := ""
var settings := false
var update := {}
var clock_label: Label
var last_tick := -1
var scroll_count := 0
var manage := false
const Format = preload("res://scripts/contracts/copy_format.gd")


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
	UI.style_cedar_slip_button(button, 12, 6)
	button.pressed.connect(callback)


func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	clock_label = null
	last_tick = -1
	var book: Dictionary = model.class_certificates(team)
	var state: Dictionary = model.idle_status(team, focus_id)
	if not state.unlocked:
		_label(GameText.five_class("drop.squad_locked"))
		return
	var bar := HFlowContainer.new()
	add_child(bar)
	manage = not model.state.camp_hub.has("guide_tasks") or "stage_004" in model.state.cleared
	if not manage: _label(GameText.battle_ui("idle.manage"))
	if manage: _button(bar, _t("back" if settings else "settings"), _toggle_settings)
	if not feedback.is_empty(): _label(feedback)
	if settings:
		_settings()
		return
	if state.number > 0:
		var rate: Dictionary = book.selected[book.active].income
		_label(_t("current_income") % [_team(team), state.number, (rate.multiplier - 1.0) * 100.0])
		clock_label = Label.new()
		add_child(clock_label)
		_process(0.0)
	else:
		_label(_t("no_run") % _team(team))
	if manage: _scrolls()
	_label(_t("rules"))
	_label(GameText.battle_ui("idle.history"))
	if not focus_id.is_empty() and not book.selected.has(focus_id):
		var info: Dictionary = model.idle_preview(team, focus_id)
		if not info.is_empty():
			_label(_t("need") % info.stage)
			_drops(info)
	if book.selected.is_empty():
		_label(_t("none"))
		return
	_label(_t("tip"))
	var ids: Array = book.selected.keys()
	if not book.active.is_empty():
		ids.erase(book.active)
		ids.push_front(book.active)
	if focus_id in ids:
		ids.erase(focus_id)
		ids.push_front(focus_id)
	var other := false
	for id: String in ids:
		if id == focus_id: _label(_t("focus"))
		elif id != book.active and not other:
			_label(_t("records"))
			other = true
		var chosen: Dictionary = book.selected[id]
		var section := HSeparator.new()
		add_child(section)
		_label(_t("stage") % [int(chosen.index) + 1, book.best[id].seconds])
		_drops(model.idle_preview(team, id))
		_record(chosen, book, "selected", {})
		if book.pending.has(id):
			_record(book.pending[id], book, "pending", chosen)


func _scrolls() -> void:
	var count := int(model.state.five_class.get("idle_scrolls", 0))
	var starter := bool(model.state.five_class.get("starter_scroll", false))
	_label(GameText.battle_ui("idle.starter_first") if starter else GameText.battle_ui("idle.count") % count)
	if starter: count = 1
	if count == 0: return
	var row := HFlowContainer.new()
	add_child(row)
	if scroll_count == 0:
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = count
		row.add_child(amount)
		var choose := func() -> void: _select_count(int(amount.value))
		_button(row, GameText.battle_ui("idle.use") % 1, choose)
		var button: Button = row.get_child(-1)
		amount.value_changed.connect(func(n: float) -> void: UI.set_copy(button, GameText.battle_ui("idle.use") % int(n)))
		return
	var raw := "%d:%d" % [team, scroll_count]
	var quote: Dictionary = model.availability("five_scroll", raw)
	_label(quote.reason)
	if quote.ok:
		if not quote.materials.is_empty(): _label(GameText.battle_ui("idle.special") % _materials(quote.materials))
		_button(row, GameText.battle_ui("idle.confirm"), _consume.bind(raw))
	_button(row, _t("cancel"), _select_count.bind(0))


func _select_count(count: int) -> void:
	pending = ""
	feedback = ""
	scroll_count = count
	_render()


func _consume(raw: String) -> void:
	scroll_count = 0
	var result: Dictionary = submit.call("five_scroll", raw)
	feedback = result.reason
	if result.ok: feedback += "　" + _materials(result.materials)
	if is_inside_tree(): _render()


func _materials(bundle: Dictionary, multiplier := 1) -> String:
	var parts := PackedStringArray()
	for key: String in bundle:
		parts.append(GameText.five_class("drop.stock") % [GameText.stage_drop(key), bundle[key] * multiplier])
	return Format.join_meta(parts)


func _process(_delta: float) -> void:
	if not is_instance_valid(clock_label) or not is_visible_in_tree(): return
	var seconds := int(model.state.five_class.drops.seconds[team])
	if seconds == last_tick: return
	last_tick = seconds
	var left := 600 - seconds
	UI.set_copy(clock_label, _t("timer") % [floori(left / 60.0), left % 60])


func _record_preview() -> void:
	if is_visible_in_tree() and model.availability("beginner_guide_visit", "idle_preview").ok:
		submit.call("beginner_guide_visit", "idle_preview")


func _drops(info: Dictionary) -> void:
	if info.is_empty(): return
	if manage and model.state.get("camp_hub", {}).has("guide_tasks") and not has_meta("previewed"):
		set_meta("previewed", true)
		_record_preview.call_deferred()
	var rewards := PackedStringArray()
	for key: String in info.materials:
		rewards.append(GameText.five_class("drop.stock") % [GameText.stage_drop(key), info.materials[key]])
	_label(_t("drops") % [info.stage, "　".join(rewards)])
	_label(GameText.battle_ui("idle.hour") % _materials(info.materials, 6))
	_label(_t("odds") % info.weights.map(func(n: Variant) -> float: return float(n) / 100.0))


func _toggle_settings() -> void:
	scroll_count = 0
	settings = not settings
	pending = ""
	update = {}
	feedback = ""
	_render()


func _settings() -> void:
	var drops: Dictionary = model.class_drop_data(team)
	_label(_team(team) + " " + _t("weapon"))
	_label(GameText.five_class("drop.hint"))
	var roles := {"": GameText.five_class("drop.any")}
	roles.merge(drops.roles)
	var row := HFlowContainer.new()
	add_child(row)
	for key: String in roles:
		_button(row, roles[key], _ask_setting.bind("five_drop", "preference:%d:%s" % [team,key], roles[key]))
		row.get_child(-1).disabled = drops.preference == key
	_label(GameText.gear_workshop("auto_salvage"))
	_label(GameText.gear_workshop("auto_hint"))
	var stock: Dictionary = model.class_warehouse_page()
	var workshop := preload("res://scripts/views/residence/gear/gear_workshop.gd").new()
	add_child(workshop)
	workshop.stock = stock
	workshop.auto_controls(workshop, _ask_auto.bind(stock.revision))
	if not update.is_empty():
		_label(update.title)
		var actions := HFlowContainer.new()
		add_child(actions)
		_button(actions, _t("confirm"), _save_setting)
		_button(actions, _t("cancel"), _ask_setting.bind("", "", ""))


func _ask_auto(req: Dictionary, title: String, revision: int) -> void:
	req.expected_revision = revision
	if req.q == 4 and req.enabled:
		req.confirm_gold = true
		title += "　" + GameText.gear_workshop("gold_warning")
	_ask_setting("five_progression", JSON.stringify(req), title)


func _ask_setting(action: String, raw: String, title: String) -> void:
	update = {} if action.is_empty() else {"action":action, "raw":raw, "title":title}
	feedback = ""
	_render()


func _save_setting() -> void:
	var result: Dictionary = submit.call(update.action, update.raw)
	feedback = _t("changed") if result.ok else GameText.gear_workshop("blocked") if update.action == "five_progression" else result.get("reason", "")
	update = {}
	if is_inside_tree(): _render()


func _hero(uid: String) -> String:
	if not model.state.five_class.members.has(uid): return GameText.battle_ui("idle.missing")
	return Format.meta(model.class_label(uid), Format.level(model.member_by_id(uid).level))


func _gear(uid: String) -> String:
	var item: Dictionary = model.state.five_class.inventory.get(uid, {})
	return GameText.gear_workshop(item.slot) if not item.is_empty() else GameText.battle_ui("idle.gear") % 1


func _record(cert: Dictionary, book: Dictionary, field: String, previous: Dictionary) -> void:
	var id: String = cert.stage_id
	var current: bool = field == "selected" and book.active == id
	var income: Dictionary = cert.income
	var status := "current" if current else field
	_label(_t("rate") % [_t(status), cert.seconds, income.multiplier, _t("cap") if income.capped else ""])
	_label(_t("income") % [income.base.gold, income.bonus.gold, income.base.handbooks, income.bonus.handbooks, income.base.xp, income.bonus.xp])
	if not current and not book.active.is_empty():
		var base: Dictionary = book.selected[book.active].income
		var delta: Dictionary = model.idle_preview(team, cert.stage_id).materials.duplicate()
		var old: Dictionary = model.idle_preview(team, book.active).materials
		for key: String in old: delta[key] = int(delta.get(key, 0)) - int(old[key])
		var differences := PackedStringArray()
		for key: String in delta:
			differences.append("%s %s" % [GameText.stage_drop(key), Format.signed_int(delta[key] * 6)])
		_label(GameText.battle_ui("idle.delta") % [income.gold-base.gold, income.handbooks-base.handbooks, income.xp-base.xp, Format.join_meta(differences)])
	var units := PackedStringArray()
	for uid: String in cert.cells:
		units.append(GameText.battle_ui("idle.place") % [_hero(uid),int(cert.cells[uid][1])+1,int(cert.cells[uid][0])+1])
	_label(GameText.battle_ui("idle.members") % [Format.join_meta(units), cert.equipment.size()])
	if not manage: return
	if not previous.is_empty():
		_label(_t("change") % [_diff(previous,cert), _diff(cert,previous)])
	var conflict: Dictionary = book.conflicts[field].get(id,{})
	if not conflict.is_empty():
		var who := _hero(conflict.uid) if conflict.field == "cells" else _gear(conflict.uid)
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
		if not book.active.is_empty():
			if current or book.active != id:
				_label(GameText.battle_ui("idle.reset") % int(model.state.five_class.drops.seconds[team]))
			else:
				_label(GameText.battle_ui("idle.keep"))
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
		if uid not in b.equipment: items.append(_gear(uid))
	return _items(items)


func _ask(raw: String) -> void:
	scroll_count = 0
	pending = raw
	feedback = ""
	_render()


func _apply(raw: String) -> void:
	pending = ""
	var result: Dictionary = submit.call("five_certificate",raw)
	feedback = result.get("reason","")
	if result.ok:
		focus_id = ""
		feedback = _t("stopped" if model.idle_status(team).number == 0 else "started")
		if get_parent() is ScrollContainer: get_parent().scroll_vertical = 0
	if is_inside_tree(): _render()


func bind_watch(display: Button, overlay: Control, toggle: Callable, transition: Callable) -> void:
	var apply := func() -> bool:
		if not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): return false
		if toggle.call():
			overlay.queue_free()
			return true
		UI.set_copy(display, GameText.battle_ui("certificate.unavailable"))
		return false
	display.pressed.connect(func() -> void:
		if not transition.is_valid(): apply.call()
		else: transition.call(apply))
