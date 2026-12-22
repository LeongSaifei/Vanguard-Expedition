extends VBoxContainer
## Snapshot-driven equipment browser. The host keeps navigation across transaction refreshes.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const F = preload("res://scripts/contracts/copy_format.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const SLOTS := ["weapon", "armor", "trinket"]
const TABS := ["Equip", "Warehouse", "Forge", "Held", "Auto"]

var snap: Dictionary
var ui: Dictionary
var ledger: Dictionary
var stock: Dictionary
var query: Callable
var submit: Callable
var scroll_y := 0
const Notice = preload("res://scripts/views/residence/progression_notice.gd")


func setup(snapshot: Dictionary, read: Callable, send: Callable) -> void:
	name = "GearWorkshop"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snap = snapshot
	query = read
	submit = send
	ui = snap.ui
	ledger = snap.five_class.get("progression", {"pending": {}, "blueprints": {}})
	ui.merge({"tab": "Equip", "page": 0, "filters": {}, "slot": "weapon", "item": "",
		"series": "atk", "quality": 0, "template": "weapon", "job": snap.job,
		"marked": {}, "count": 1, "batch": "", "amount": 1})
	if ui.get("revision") != snap.get("revision"):
		ui.marked.clear()
		ui.erase("notice")
	ui.revision = snap.get("revision")
	UI.set_spacing(self, 8)
	_render()


func _t(key: String) -> String:
	return GameText.gear_workshop(key)


func _quality(q: int) -> String:
	return Dossier.gear_quality_name(q)


func _row(parent: Control) -> HFlowContainer:
	var box := HFlowContainer.new()
	UI.set_spacing(box, 6, 4)
	parent.add_child(box)
	return box


func _column(parent: Control, weight: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = weight
	UI.set_spacing(box, 7)
	parent.add_child(box)
	return box


func _label(parent: Control, caption: String, title := false) -> void:
	var label := Label.new()
	label.theme_type_variation = &"InkSectionTitle" if title else &"WashiInkBodyLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	UI.set_copy(label, caption)


func _button(parent: Control, caption: String, callback: Callable, key := "", active := false) -> Button:
	var button := Button.new()
	if key != "":
		button.name = "Gear" + key
	parent.add_child(button)
	UI.set_copy(button, caption)
	button.toggle_mode = active
	button.button_pressed = active
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


func _picker(parent: Control, values: Dictionary, value: Variant, callback: Callable) -> void:
	var field := OptionButton.new()
	parent.add_child(field)
	var keys := values.keys()
	for key: Variant in keys:
		field.add_item(values[key])
	field.select(keys.find(value))
	field.item_selected.connect(func(index: int) -> void: callback.call(keys[index]))


func _number(parent: Control, key: String, limit: int) -> void:
	var spin := SpinBox.new()
	spin.min_value = 1
	spin.max_value = maxi(limit, 1)
	spin.value = ui[key]
	ui[key] = int(spin.value)
	spin.value_changed.connect(func(n: float) -> void: ui[key] = int(n))
	parent.add_child(spin)


func _choose(key: String, value: Variant) -> void:
	ui.erase("notice")
	ui[key] = value
	if key in ["tab", "slot", "filters"]:
		ui.page = 0
		ui.item = ""
		ui.marked.clear()
	if key == "batch":
		ui.amount = 1
	if key not in ["item", "batch"]:
		scroll_y = 0
	_render()


func _render() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()
	var filters: Dictionary = ui.filters if ui.tab == "Warehouse" else {"slot": ui.slot, "usable_job": snap.job}
	stock = query.call({"action": "page", "filters": filters, "page": ui.page})
	ui.page = stock.page
	var nav := _row(self)
	nav.visible = snap.get("guide_tasks", {}).get("learning", "") != "equip"
	for tab: String in TABS:
		var caption := _t(tab) % stock.pending_count if tab == "Held" else _t(tab)
		_button(nav, caption, _choose.bind("tab", tab), tab, ui.tab == tab)
	var wallet: Dictionary = snap.five_class.equipment.wallet
	_label(self, F.meta(_t("stock") % [stock.used, stock.capacity], _bundle(wallet)))
	Notice.render(self, ui)
	var body := HBoxContainer.new()
	UI.set_spacing(body, 16)
	add_child(body)
	var left := _column(body, 1.1)
	var right := _column(body, 1.0)
	match ui.tab:
		"Equip", "Warehouse": _browser(left, right)
		"Forge": _forge(left, right)
		"Held": _held(left, right)
		"Auto": _auto(left, right)


func _list(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 212
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	scroll.set_deferred("scroll_vertical", scroll_y)
	scroll.get_v_scroll_bar().value_changed.connect(func(y: float) -> void: scroll_y = int(y))
	return _column(scroll, 1.0)


func _summary(item: Dictionary) -> String:
	var parts := [_quality(item.q), snap.series_names.get(item.get("series", ""), _t("legacy")),
		snap.roles.get(item.job, "") + _t(item.slot), "+%d" % item.get("enhance", 0)]
	if item.has("count") and item.has("affix"):
		parts.append(_affix(item.affix))
	if item.get("locked", false):
		parts.append(_t("yes"))
	return F.join_meta(parts)


func _affix(affix: Dictionary) -> String:
	if affix.is_empty():
		return _t("plain")
	return F.join_meta([snap.affix_names[affix.kind], _t("effect_" + affix.kind), "+%.1f%%" % (affix.bp / 100.0)])


func _slots() -> Dictionary:
	var result := {}
	for slot: String in SLOTS:
		result[slot] = _t(slot)
	return result


func _qualities(count: int) -> Dictionary:
	var result := {}
	for q in count:
		result[q] = _quality(q)
	return result


func _filters(parent: Control) -> void:
	var row := _row(parent)
	var affixes: Dictionary = snap.affix_names.duplicate()
	affixes[""] = _t("plain")
	var options := {"q": _qualities(5), "slot": _slots(), "job": snap.roles, "series": snap.series_names,
		"locked": {true: _t("yes"), false: _t("no")}, "affix": affixes}
	for field: String in options:
		var values := {null: _t(field)}
		values.merge(options[field])
		_picker(row, values, ui.filters.get(field), _filter.bind(field))
	_button(row, _t("reset"), _choose.bind("filters", {}))


func _filter(value: Variant, field: String) -> void:
	var filters: Dictionary = ui.filters.duplicate()
	if value == null:
		filters.erase(field)
	else:
		filters[field] = value
	_choose("filters", filters)


func _browser(left: Control, right: Control) -> void:
	var warehouse: bool = ui.tab == "Warehouse"
	var worn := ""
	if warehouse:
		_filters(left)
	else:
		var slots := _row(left)
		for slot: String in SLOTS:
			_button(slots, _t(slot), _choose.bind("slot", slot), "", ui.slot == slot)
		worn = snap.five_class.members[snap.uid].items[ui.slot]
		if worn != "":
			_button(left, F.meta(_t("worn"), _summary(snap.five_class.inventory[worn])), _choose.bind("item", worn), "Worn")
		else:
			_label(left, _t("bare"))
	var list := _list(left)
	var ids: Array = [worn] if worn != "" else []
	for item: Dictionary in stock.items:
		ids.append(item.uid)
	if not ui.item in ids:
		ui.item = ids.front() if not ids.is_empty() else ""
	for item: Dictionary in stock.items:
		var line := HBoxContainer.new()
		list.add_child(line)
		if warehouse:
			var check := CheckBox.new()
			check.disabled = not item.eligible
			check.button_pressed = ui.marked.has(item.uid)
			check.toggled.connect(_mark.bind(item.uid))
			line.add_child(check)
		var caption := F.meta(_summary(item), "#" + item.uid)
		if ledger.pending.has(item.uid):
			caption = F.meta(caption, _t("pending"))
		var button := _button(line, caption, _choose.bind("item", item.uid), "Item" + item.uid, ui.item == item.uid)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
	if stock.items.is_empty():
		_label(list, _t("empty"))
	var pager := _row(left)
	_button(pager, _t("prev"), _choose.bind("page", ui.page - 1)).disabled = ui.page == 0
	_button(pager, F.ratio(ui.page + 1, maxi(stock.pages, 1)), Callable()).disabled = true
	_button(pager, _t("next"), _choose.bind("page", ui.page + 1)).disabled = ui.page + 1 >= stock.pages
	if warehouse:
		var actions := _row(left)
		_button(actions, _t("select"), _select_all)
		_button(actions, _t("clear"), _choose.bind("marked", {}))
		_action(actions, {"action": "salvage", "uids": ui.marked.keys()}, F.meta(_t("salvage"), ui.marked.size())).disabled = ui.marked.is_empty()
		_label(left, _t("eligible"))
	if ui.item != "":
		_detail(right, ui.item, ui.item == worn)
	else:
		_label(right, _t("choose"), true)


func _mark(enabled: bool, uid: String) -> void:
	if enabled:
		ui.marked[uid] = true
	else:
		ui.marked.erase(uid)
	_render()


func _select_all() -> void:
	for item: Dictionary in stock.items:
		if item.eligible:
			ui.marked[item.uid] = true
	_render()



func _detail(parent: Control, uid: String, worn: bool) -> void:
	var item: Dictionary = snap.five_class.inventory[uid]
	var base := "%s@%s" % [snap.uid, item.slot]
	var id := base + "@" + uid
	_label(parent, F.meta(_summary(item), "#" + uid), true)
	_label(parent, _affix(item.get("affix", {})))
	var row := _row(parent)
	if worn:
		_action(row, {"action": "five_remove", "id": base})
	elif item.slot != "weapon" or item.job == snap.job:
		_action(row, {"action": "five_wear", "id": id})
		var comparison: Dictionary = query.call({"action": "compare", "id": id})
		if comparison.get("before", "") != "":
			_label(parent, F.arrow_step(comparison.before, comparison.after))
	if snap.get("guide_tasks", {}).get("learning", "") == "equip": return
	_action(row, {"action": "five_lock", "id": id}, GameText.five_class("gear.unlock" if item.get("locked", false) else "gear.lock"))
	if ledger.pending.has(uid):
		var pending: Dictionary = ledger.pending[uid]
		_label(parent, _t("candidate") % _affix(pending.new), true)
		var choices := _row(parent)
		for action: String in ["keep", "accept"]:
			_action(choices, {"action": action, "target_uid": uid, "candidate_id": pending.id})
		return
	if snap.get("enhance_open", true): _action(row, {"action": "enhance", "target_uid": uid})
	if not worn and not item.get("locked", false):
		_action(row, {"action": "refund", "target_uid": uid})
	if item.q >= 2 and item.has("series"):
		var enchant := _row(parent)
		_action(enchant, {"action": "enchant", "target_uid": uid})
		if not item.affix.is_empty():
			_action(enchant, {"action": "refine", "target_uid": uid})
		_label(parent, _t("affix_hint"))
	else:
		_label(parent, _t("need"))
	var change := _row(parent)
	_picker(change, snap.series_names, ui.series, _pick.bind("series"))
	_action(change, {"action": "change", "target_uid": uid, "choice_id": ui.series})
	_label(parent, _t("change_hint"))


func _pick(value: Variant, key: String) -> void:
	_choose(key, value)


func _forge(left: Control, right: Control) -> void:
	_label(left, _t("learn"), true)
	_label(left, _t("plans"))
	var series := _row(left)
	for kind: String in snap.series_names:
		_button(series, snap.series_names[kind], _choose.bind("series", kind), "", ui.series == kind)
	_label(left, F.meta(snap.series_names[ui.series], _t("effect_" + ui.series)))
	for tier: String in ["normal", "purple", "gold"]:
		var known: bool = ledger.blueprints.has(ui.series + "_" + tier)
		var caption := F.meta(_t(tier + "_tier"), _t("known" if known else "learn"))
		_action(left, {"action": "learn", "choice_id": ui.series, "tier": tier}, caption).disabled = known
	_label(right, F.meta(_t("craft"), snap.series_names[ui.series]), true)
	var craft := _row(right)
	_picker(craft, _qualities(4), ui.quality, _pick.bind("quality"))
	_picker(craft, _slots(), ui.template, _pick.bind("template"))
	if ui.template == "weapon":
		_picker(craft, snap.roles, ui.job, _pick.bind("job"))
	_action(craft, {"action": "craft", "choice_id": ui.series, "q": ui.quality, "slot": ui.template, "job": ui.job})
	_label(right, _t("exchange"), true)
	_label(right, _t("reserve") % snap.reserve)
	var exchange := _row(right)
	_number(exchange, "count", snap.five_class.equipment.wallet.gold_mat)
	_action(exchange, {"action": "exchange"})
	_action(exchange, {"action": "exchange", "quick": true}, _t("quick"))


func _held(left: Control, right: Control) -> void:
	var batches: Dictionary = stock.warehouse.batches
	if batches.is_empty():
		_label(left, _t("held_empty"))
		return
	if not batches.has(ui.batch):
		ui.batch = batches.keys().front()
		ui.amount = 1
	var list := _list(left)
	for key: String in batches:
		var caption := F.meta(_summary(batches[key]), F.count(batches[key].count))
		_button(list, caption, _choose.bind("batch", key), "", key == ui.batch)
	_label(right, _summary(batches[ui.batch]), true)
	var row := _row(right)
	_number(row, "amount", batches[ui.batch].count)
	for action: String in ["claim_batch", "salvage_batch"]:
		_action(row, {"action": action, "batch_id": ui.batch})


func _auto(left: Control, right: Control) -> void:
	_label(left, _t("auto_hint"))
	_label(right, _t("gold_warning"), true)
	auto_controls(left, _preview)


func auto_controls(left: Control, preview: Callable) -> void:
	for q in 5:
		var saved: Variant = stock.warehouse.auto[q]
		var current := str(saved)
		if saved is bool:
			current = "plain" if saved else "off"
		var choices := {"off": _t("auto_none"), "plain": _t("auto_plain") if q >= 2 else _t("auto_all")}
		if q >= 2:
			choices["below_max"] = _t("auto_below_max")
			choices["all"] = _t("auto_all")
		var row := _row(left)
		_label(row, _quality(q))
		var caption := row.get_child(0) as Label
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.custom_minimum_size.x = 54
		UI.set_ink(caption, Dossier.gear_quality_ink(q))
		_picker(row, choices, current, _change_auto.bind(q, choices, current, preview))
		var picker := row.get_child(1) as OptionButton
		picker.fit_to_longest_item = false
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _change_auto(mode: String, q: int, choices: Dictionary, current: String, preview: Callable) -> void:
	if current == mode: return
	var req := {"action": "auto_salvage", "q": q, "enabled": mode != "off"}
	if mode in ["below_max", "all"]: req.mode = mode
	var title := F.join_meta([_t("auto_salvage"), _quality(q), choices[mode]])
	if mode == "all" and q == 3: title = F.meta(title, _t("purple_warning"))
	preview.call(req, title)


func _bundle(resources: Dictionary) -> String:
	var parts := []
	for key: String in resources:
		if key in ["purple", "gold_mat", "stone"]:
			parts.append(F.meta(GameText.five_class(Dossier.GEAR_RARE_MAT_KEYS.get(key, "gear.mat.stone")), resources[key]))
		else:
			parts.append(F.resource_item(key, resources[key]))
	return F.join_meta(parts)


func _action(parent: Control, request: Dictionary, caption := "") -> Button:
	var title := caption if caption != "" else _t(request.action)
	return _button(parent, title, _preview.bind(request, title), "Action_" + request.action)


func _reason(result: Dictionary) -> String:
	var reason := str(result.get("reason", ""))
	if reason in ["capacity", "permission", "resources", "unchanged", "overflow", "max_rank", "count"]:
		return _t(reason)
	if reason == "locked":
		return _t("locked_error")
	return reason if str(result.get("code", "")).begins_with("five.") and reason != "" else _t("blocked")


func _preview(request: Dictionary, title: String) -> void:
	ui.erase("notice")
	var action: String = request.action
	var context := ""
	var warning := ""
	if action == "exchange" and not request.get("quick", false):
		request.count = ui.count
	if action in ["claim_batch", "salvage_batch"]:
		request.count = ui.amount
		context = F.meta(_summary(stock.warehouse.batches[ui.batch]), F.count(ui.amount))
	if action == "auto_salvage" and request.q == 4 and request.enabled:
		request.confirm_gold = true
		warning = _t("gold_warning")
	if action in ["learn", "change", "craft"]:
		context = snap.series_names[ui.series]
	if action == "craft":
		context = _summary({"slot": ui.template, "q": ui.quality, "series": ui.series, "job": ui.job if ui.template == "weapon" else ""})
	if request.has("target_uid") or action.begins_with("five_"):
		var item: Dictionary = snap.five_class.inventory[ui.item]
		context = F.join_meta([_summary(item), "#" + ui.item, _affix(item.get("affix", {})), context])
		if action in ["keep", "accept"]:
			context = F.meta(context, _t("candidate") % _affix(ledger.pending[ui.item].new))
	if action in ["refund", "salvage", "salvage_batch"]:
		warning = _t("loss")
	var result: Dictionary = query.call(request)
	if not result.get("ok", false):
		Notice.show_error(ui, _reason(result))
		_render()
		return
	for node in get_children():
		remove_child(node)
		node.queue_free()
	_label(self, F.meta(title, context), true)
	if action == "salvage":
		var list := _list(self)
		for uid: String in request.uids:
			_label(list, F.meta(_summary(snap.five_class.inventory[uid]), "#" + uid))
	var plan: Dictionary = result.get("plan", {})
	if plan.get("changes", {}).get("warn", false):
		warning = _t("warn")
		request.confirm_reserve = true
	if not plan.get("cost", {}).is_empty():
		_label(self, _t("cost") % _bundle(plan.cost))
	elif action == "learn":
		_label(self, _t("free"))
	if not plan.get("gain", {}).is_empty():
		_label(self, _t("gain") % _bundle(plan.gain))
	if warning != "":
		_label(self, warning)
	var row := _row(self)
	_button(row, _t("cancel"), _render, "Cancel")
	_button(row, _t("confirm") % _t(action), _commit.bind(request), "Confirm")


func _commit(request: Dictionary) -> void:
	var result: Dictionary = submit.call(request)
	if result.get("ok", false):
		ui.marked.clear()
	else:
		Notice.show_error(ui, _reason(result))
		_render()
