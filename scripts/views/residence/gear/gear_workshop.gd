extends VBoxContainer
## Snapshot-driven equipment browser. The host keeps navigation across transaction refreshes.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const F = preload("res://scripts/contracts/copy_format.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const SLOTS := ["weapon", "armor", "trinket"]
const SLOT_ICONS := {"weapon":"weapon", "armor":"armor", "trinket":"amber"}
const TABS := ["Basic", "Forge", "Improve"]
const STORAGE := ["Warehouse", "Worn", "Held", "Auto"]

var snap: Dictionary
var ui: Dictionary
var ledger: Dictionary
var stock: Dictionary
var query: Callable
var submit: Callable
var member_panel: Variant
var return_caption := ""
const Notice = preload("res://scripts/views/residence/progression_notice.gd")


static func show_product(ui: Dictionary, part: String, uid: String) -> void:
	ui.erase("resume")
	ui.merge({"slot":part, "template":part, "tab":"Improve", "item":uid, "page":0,
		"recent":uid, "product":uid, "list_scroll":0}, true)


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
	Dossier.style_button(button, active, true)
	button.custom_minimum_size.y = 34
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


func _picker(parent: Control, values: Dictionary, value: Variant, callback: Callable) -> void:
	var field := OptionButton.new()
	parent.add_child(field)
	var keys := values.keys()
	for key: Variant in keys:
		field.add_item(values[key])
	Dossier.style_button(field, false, true)
	field.custom_minimum_size.y = 34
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
	if key == "item" and ui.item == value:
		var selected := find_child("GearItem" + str(value), true, false) as Button
		if selected != null: selected.set_pressed_no_signal(true)
		return
	if key in ["item", "page", "filters", "tab", "slot"]:
		if member_panel != null:
			member_panel._clear_salvage_confirm()
			member_panel.status.hide()
		for field in ["recent", "product", "linked_item", "editing", "basic_mode", "changing"]: ui.erase(field)
	if key in ["tab", "slot"]:
		if member_panel != null:
			member_panel.scroll.scroll_vertical = 0
		ui.erase("resume")
		ui.erase("open_filters")
	ui[key] = value
	if key == "slot":
		ui.template = value
		if member_panel != null: member_panel.slot = value
	if key == "template":
		ui.slot = value
		if member_panel != null: member_panel.slot = value
	if key == "quality": ui.plan_tier = "purple" if value == 3 else "normal"
	if key == "tab" and value == "Forge":
		ui.template = ui.slot
	if key in ["tab", "slot", "filters"]:
		ui.page = 0
		ui.item = ""
		ui.marked.clear()
	if key == "batch":
		ui.amount = 1
	if key in ["tab", "slot", "page", "filters"]: ui.list_scroll = 0
	_render()
	if member_panel != null: member_panel.content_rebuilt.emit()


func _render() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()
	var filters: Dictionary = ui.filters if ui.tab == "Warehouse" else {"slot": ui.slot, "usable_job": snap.job}
	stock = query.call({"action": "page", "filters": filters, "page": ui.page})
	if ui.tab == "Worn":
		stock.items = []
		for uid: String in snap.five_class.members[snap.uid].items.values():
			if uid.is_empty(): continue
			var worn: Dictionary = snap.five_class.inventory[uid].duplicate()
			worn.uid = uid
			stock.items.append(worn)
		stock.pages = 1
		stock.page = 0
	elif ui.tab in ["Equip", "Improve", "Warehouse"] and ui.has("recent") and ui.item == ui.recent:
		var worn_elsewhere := false
		for member: Dictionary in snap.five_class.members.values():
			if ui.item in member.items.values():
				worn_elsewhere = true
				break
		if not worn_elsewhere and not stock.items.any(func(entry: Dictionary) -> bool: return entry.uid == ui.item) and snap.five_class.inventory.has(ui.item):
			var fresh: Dictionary = snap.five_class.inventory[ui.item].duplicate()
			fresh.merge({"uid":ui.item, "eligible":false}, true)
			stock.items.push_front(fresh)
	ui.page = stock.page
	if ui.tab in TABS:
		var nav := _line(self, 5)
		nav.name = "GearNavigation"
		nav.visible = snap.get("guide_tasks", {}).get("learning", "") != "equip"
		for tab: String in TABS:
			var link := Dossier.tab(nav, _t(tab), ui.tab == tab, _choose.bind("tab", tab))
			link.name = "Gear" + tab
			Dossier.ink_tab(link, ui.tab == tab)
		if ui.has("resume"):
			Dossier.secondary(_button(nav, _t("back_plan"), _return_to_piece, "ReturnPlan"))
	Notice.render(self, ui)
	match ui.tab:
		"Basic": build_basic(member_panel)
		"Equip", "Improve": _equipment()
		"Forge": _forge()
		_:
			_storage_nav()
			if ui.tab == "Auto": _auto()
			elif ui.tab == "Held": _held()
			else: _warehouse()
	_sync_return()


func _back_label() -> String:
	if find_child("GearConfirm", true, false) != null: return "back_review"
	if member_panel != null and member_panel.confirm_action == "five_salvage": return "back_review"
	if ui.get("changing", false) or ui.get("editing", false): return "back_details"
	if ui.has("resume"): return "back_plan"
	if ui.get("basic_mode", "") == "swap": return "back_details"
	if ui.tab == "Equip" and ui.item != ui.get("linked_item", ""):
		var worn: String = snap.five_class.members[snap.uid].items[ui.slot]
		if not worn.is_empty() and ui.item != worn: return "switch_back"
	if ui.tab == "Worn" and not ui.has("linked_item"): return "Warehouse"
	if ui.tab in ["Auto", "Held"] or (ui.tab == "Warehouse" and ui.get("open_filters", false)): return "Warehouse"
	return ""


func _sync_return() -> void:
	if member_panel == null or return_caption.is_empty(): return
	var destination := _back_label()
	var caption := _t(destination) if not destination.is_empty() else return_caption
	if destination == "Warehouse": caption = GameText.five_class("nav.return") % caption
	GameWindowShell.set_return_caption(member_panel.host, caption)


func _return_to_piece() -> void:
	var origin: Dictionary = ui.resume.location
	ui.erase("resume")
	ui.merge(origin, true)
	_render()


func back_step() -> bool:
	if _back_label().is_empty(): return false
	if find_child("GearConfirm", true, false) != null:
		_render()
	elif member_panel != null and member_panel.confirm_action == "five_salvage":
		member_panel._clear_salvage_confirm()
		member_panel.status.hide()
		_sync_return()
	elif ui.get("changing", false): _choose("changing", false)
	elif ui.get("basic_mode", "") == "swap": _choose("basic_mode", "make")
	elif ui.get("editing", false): _choose("editing", false)
	elif ui.has("resume"): _return_to_piece()
	elif ui.tab == "Equip": _choose("item", snap.five_class.members[snap.uid].items[ui.slot])
	elif ui.tab == "Warehouse": _choose("open_filters", false)
	else: _choose("tab", "Warehouse")
	return true


func _list(parent: Control, height := 212) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	scroll.set_deferred("scroll_vertical", ui.get("list_scroll", 0))
	scroll.get_v_scroll_bar().value_changed.connect(func(y: float) -> void:
		if scroll.is_inside_tree(): ui.list_scroll = int(y))
	return _column(scroll, 1.0)


func _summary(item: Dictionary) -> String:
	var parts := [_quality(item.q), _part(item),
		snap.roles.get(item.get("job", ""), "") + _t(item.slot), "+%d" % item.get("enhance", 0)]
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
	var ranks := {}
	for rank in range(11): ranks[rank] = "+%d" % rank
	options["enhance"] = ranks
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


func _empty_slot(parent: Control) -> void:
	ui.item = ""
	var line := Dossier.empty_workshop(parent)
	var title := Dossier.label(line, _t("missing") % _t(ui.slot), &"heading", 18, Dossier.PINE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var make := _craft_link(line)
	make.custom_minimum_size = Vector2(148, 42)
	UI.style_seal_button(make)
	UI.button_icon(make, "forge", 18, &"dark")


func _craft_link(parent: Control) -> Button:
	if ui.tab == "Improve":
		return _button(parent, _t("Basic"), _choose.bind("tab", "Basic"), "MakeFirst")
	return _link(parent, "Basic", ui.slot, "", "to_craft", "GoCraft")


func _link(parent: Control, tab: String, part: String, uid: String, title: String, key: String) -> Button:
	var callback := Callable()
	if member_panel != null: callback = member_panel._gear_link.bind(tab, part, uid)
	var button := _button(parent, _t(title), callback, key)
	button.disabled = not callback.is_valid()
	return button


func _paper(parent: Control, ink := Dossier.CREAM, x := 14, y := 12) -> VBoxContainer:
	var wrap := Dossier.paper(parent, ink, x, y)
	wrap.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := _column(wrap, 1)
	UI.set_spacing(column, 10)
	return column


func _focus_action(button: Button) -> void:
	UI.style_seal_button(button)
	button.custom_minimum_size = Vector2(112, 40)


func _part(item: Dictionary) -> String:
	if item.has("series"): return snap.series_names.get(item.series, _t("legacy"))
	if item.slot == "weapon" and not item.get("job", "") in snap.roles: return _t("legacy")
	var family: String = item.job if item.slot == "weapon" else item.slot
	return _t("style.%s.%d" % [family, item.get("style", 0)])


func _stat(item: Dictionary) -> String:
	if member_panel == null: return ""
	if not item.has("series"):
		var bonus := Dossier.gear_bonus_text(item.slot, item, {}, "", member_panel.model)
		if item.slot == "trinket":
			var style_key := "panel.styles.%d" % (4 + int(item.style))
			return F.meta(GameText.five_class(style_key), bonus)
		return bonus
	var info: Dictionary = member_panel.model.class_series_preview(snap.uid, item)
	if info.is_empty(): return ""
	return _t("flat") % [_t("effect_" + info.stat), info.amount]


func _set_effect(parent: Control, item: Dictionary) -> void:
	if member_panel == null: return
	var info: Dictionary = member_panel.model.class_series_preview(snap.uid, item)
	if info.is_empty(): return
	var line := _line(parent)
	var kind := _t("effect_" + item.series)
	_caption(line, _t("set_progress") % [_part(item), info.count], 16, Dossier.PINE, true)
	var bonus := _t("set_value") % [kind, String.num(info.bp / 100.0, 2).trim_suffix(".0")]
	_caption(line, bonus if info.bp else F.meta(kind, _t("set_next")), 15, Dossier.LEAF if info.bp else UI.MUTED)


func _equipment() -> void:
	var work := _line(self, 16)
	var rail := VBoxContainer.new()
	work.add_child(rail)
	UI.set_spacing(rail, 10)
	var profile: Dictionary = snap.five_class.members[snap.uid]
	_slot_rail(member_panel, rail, profile)
	var pane := _column(work, 1)
	pane.name = "EquipmentBody"
	UI.set_spacing(pane, 12)
	var worn: String = profile.items[ui.slot]
	var ids: Array = [worn] if worn != "" else []
	for gear: Dictionary in stock.items: ids.append(gear.uid)
	if ids.is_empty():
		_empty_slot(pane)
		return
	if not ui.item in ids: ui.item = ids.front()
	var uid: String = ui.item
	var item: Dictionary = snap.five_class.inventory[uid]
	var base: String = snap.uid + "@" + ui.slot
	var active := uid == worn
	var forge: bool = ui.tab == "Improve"
	var pending: bool = ledger.pending.has(uid)
	var editing: bool = forge and (ui.get("editing", false) or pending)
	var can_swap: bool = forge and member_panel != null and active and not item.has("series") and item.q in [2, 3]
	var magic: bool = item.has("series") and item.q >= 2
	var banner := Dossier.paper(pane, Dossier.PINE, 12, 10)
	banner.name = "ItemBanner"
	Dossier._waves(banner, Color(0.97, 0.84, 0.52, 0.18), 180, 20)
	var line := _line(banner, 10)
	Dossier.gear_art(line, item, ui.slot, snap.job, member_panel.model.class_visual(snap.uid) if member_panel != null else "")
	var center := _column(line, 1.0)
	center.size_flags_vertical = SIZE_SHRINK_CENTER
	UI.set_spacing(center, 3)
	var title := _t("result") % [_part(item), _t(ui.slot)]
	var state := "worn" if active else "stored" if forge else "try_on"
	if forge and not active and ui.get("product") == uid: state = "new_product"
	var tags := F.meta(_t(state), _t("slot_short") % [_quality(item.q), item.enhance])
	if item.get("locked", false): tags = F.meta(tags, _t("yes"))
	if item.get("gift", false): tags = F.meta(tags, GameText.five_class("gear.gift"))
	_caption(center, tags, 14, Dossier.BRASS, true).name = "EquippedItemSummary"
	_caption(center, title, 21, UI.IVORY, true)
	_caption(center, _stat(item), 16, UI.IVORY, true).name = "EquipmentBonus"
	var side := VBoxContainer.new()
	line.add_child(side)
	side.size_flags_vertical = SIZE_SHRINK_CENTER
	UI.set_spacing(side, 5)
	if not editing and not ui.get("changing", false):
		side.name = "ItemActions"
		if forge:
			if not active:
				if item.slot != "weapon" or item.job == snap.job:
					_focus_action(_link(side, "Equip", ui.slot, uid, "to_wear", "GoWear"))
				else:
					_caption(side, _t("for_job") % snap.roles.get(item.job, ""), 15, Dossier.BRASS)
				_link(side, "Warehouse", ui.slot, uid, "view_bag", "GoBag")
		else:
			var action := "five_remove" if active else "five_wear"
			var id := base if active else base + "@" + uid
			var wear := _action(side, {"action":action,"id":id}, _t("switch_to" if not active and worn != "" else action))
			wear.set_meta("growth_action", action)
			wear.set_meta("growth_target", id)
			if not active: _focus_action(wear)
			var quote: Dictionary = query.call({"action":action,"id":id})
			wear.disabled = not quote.get("ok", false)
			if wear.disabled: wear.accessibility_description = _reason(quote)
			var improve := _link(side, "Improve", ui.slot, uid, "to_improve" if not pending else "resolve", "GoImprove")
			if active: _focus_action(improve)
	if forge and ui.get("changing", false) and not pending:
		_conversion(_paper(pane), item, uid)
		return
	var body := _paper(pane, Dossier.CREAM, 12, 10)
	if item.has("series"):
		_set_effect(body, item)
	elif member_panel != null:
		var effects: Array = member_panel._styles(snap.job, item.slot)
		if can_swap and ui.get("basic_mode", "") == "swap":
			body.name = "EquipmentSwap"
			_basic_swap(member_panel, body, effects, item, base + "@" + worn)
			return
		if item.slot != "trinket": _effect(body, member_panel, effects, item.style, item.q, false, item.enhance)
	if editing:
		if magic: _affixes(body, uid, item)
		if pending: return
		var links := _row(body)
		if can_swap: _button(links, _t("switch_style"), _choose.bind("basic_mode", "swap"), "Swap")
		_button(links, _t("change" if item.has("series") else "convert"), _choose.bind("changing", true), "Convert")
		Dossier.secondary(_button(links, _t("back_item"), _choose.bind("editing", false), "BackToItem"))
		return
	if not item.get("affix", {}).is_empty():
		_caption(body, _affix(item.affix), 15, Dossier.LEAF, true)
	if forge:
		_enhance(body, uid, item)
	elif not active:
		var comparison: Dictionary = query.call({"action":"compare", "id":base + "@" + uid})
		if comparison.get("before", "") != "": _comparison(body, comparison)
		if worn != "" and snap.five_class.inventory.has(worn):
			var current: Dictionary = snap.five_class.inventory[worn]
			if _part(current) != _part(item):
				_caption(body, F.arrow_step(_part(current), _part(item)), 14, Dossier.PINE, true)
	var links := _line(body, 8)
	if not active and worn != "":
		var equipped: Dictionary = snap.five_class.inventory[worn]
		var previous := F.meta(_part(equipped), _t("slot_short") % [_quality(equipped.q), equipped.enhance])
		var back := _button(links, _t("worn_header") % previous, _choose.bind("item", worn), "Worn")
		back.accessibility_description = F.meta(_t("switch_back"), _stat(equipped))
		back.size_flags_horizontal = SIZE_EXPAND_FILL
		back.clip_text = true
	elif not stock.items.is_empty():
		_caption(links, _t("item_count") % stock.get("total", stock.items.size()), 15, UI.MUTED, true)
		_pager(links)
	else:
		links.alignment = BoxContainer.ALIGNMENT_END
	if not forge:
		_craft_link(links)
		_link(links, "Worn" if active else "Warehouse", ui.slot, uid, "view_bag", "GoBag")
	elif magic or can_swap:
		_button(links, _t("tune_affix" if magic else "tune_style"), _choose.bind("editing", true), "Modify")
	else:
		_button(links, _t("change" if item.has("series") else "convert"), _choose.bind("changing", true), "Convert")
	if stock.items.is_empty(): return
	if not active and worn != "" and stock.pages > 1: _pager(_line(pane))
	var grid := GridContainer.new()
	grid.columns = 2 if stock.items.size() > 1 else 1
	UI.set_spacing(grid, 8, 6)
	if stock.items.size() > 4: _list(pane, 134).add_child(grid)
	else: pane.add_child(grid)
	for piece: Dictionary in stock.items: _spare_card(grid, piece)


func _spare_card(parent: Control, item: Dictionary) -> void:
	var selected: bool = item.uid == ui.item
	var tile := _button(parent, "", _choose.bind("item", item.uid), "Item" + item.uid, selected)
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.custom_minimum_size.y = 60
	var line := _line(tile, 8)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var mark := Dossier.paper(line, Dossier.gear_quality_back(item.q), 5, 0)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.add_child(UI.icon_rect(SLOT_ICONS[item.slot], 24))
	var text := _column(line, 1)
	text.size_flags_vertical = SIZE_SHRINK_CENTER
	UI.set_spacing(text, 0)
	var name_row := _line(text, 4)
	var ink := UI.IVORY if selected else Dossier.PINE
	var label := _caption(name_row, _part(item), 16, ink, true)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	_caption(name_row, _t("slot_short") % [_quality(item.q), item.enhance], 14, Dossier.BRASS if selected else Dossier.gear_quality_ink(item.q))
	var note := _stat(item)
	if item.get("gift", false): note = F.meta(GameText.five_class("gear.gift"), note)
	if ledger.pending.has(item.uid): note = F.meta(_t("pending"), note)
	if item.get("locked", false): note = F.meta(_t("yes"), note)
	var bonus := _caption(text, note, 13, UI.IVORY if selected else UI.MUTED)
	bonus.clip_text = true
	for child: Control in tile.find_children("*", "Control", true, false): child.mouse_filter = MOUSE_FILTER_IGNORE
	tile.accessibility_description = F.meta(_summary(item), note)
	tile.accessibility_name = tile.accessibility_description
	Dossier.apply_style(tile, {"hover": Dossier.surface(Dossier.PINE if selected else Dossier.SAGE, 6, 3, false),
		"pressed": Dossier.surface(Dossier.PINE if selected else Dossier.OCHRE, 6, 3, false)})


func _comparison(parent: Control, values: Dictionary) -> void:
	if values.has("stats"):
		Dossier.gear_changes(parent, values)
		return
	var lines := _line(parent)
	_caption(lines, values.before, 14, UI.MUTED, true)
	_caption(lines, "→", 18, UI.MUTED)
	_caption(lines, values.after, 14, Dossier.LEAF, true)


func _lock(parent: Control, uid: String, item: Dictionary) -> void:
	var id := "%s@%s@%s" % [snap.uid, item.slot, uid]
	var request := {"action":"five_lock", "id":id}
	var button := _action(parent, request, GameText.five_class("gear.unlock" if item.get("locked", false) else "gear.lock"))
	button.name = "LockButton_" + uid
	var offer: Dictionary = query.call(request)
	button.disabled = not offer.get("ok", false)
	button.accessibility_description = _reason(offer) if button.disabled else _t("locked_hint") if item.get("locked", false) else _t("lock_hint")


func _enhance(parent: Control, uid: String, item: Dictionary) -> void:
	if not snap.get("enhance_open", true): return
	var req := {"action":"enhance", "target_uid":uid}
	var quote: Dictionary = query.call(req)
	if quote.get("reason", "") == "max_rank":
		_caption(parent, _t("rank_max"), 16, UI.MUTED)
		return
	var after := item.duplicate()
	after.enhance = int(item.enhance) + 1
	var stripe := _paper(parent, Dossier.SAGE, 14, 12)
	var steps := _line(stripe)
	_caption(steps, _t("upgrade_rank") % [item.enhance, after.enhance], 20, Dossier.PINE)
	var gain := _caption(steps, _t("next_stat") % _stat(after), 17, Dossier.LEAF, true)
	gain.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var buttons := _line(stripe)
	_quote_cost(buttons, quote)
	var act := _action(buttons, req)
	_focus_action(act)
	act.disabled = not quote.get("ok", false)


func _affixes(parent: Control, uid: String, item: Dictionary) -> void:
	var previous := _affix(item.get("affix", {}))
	var line := _line(parent)
	_caption(line, previous, 15, UI.INK, true)
	if ui.tab == "Warehouse": line = _line(parent)
	if ledger.pending.has(uid):
		var offer: Dictionary = ledger.pending[uid]
		_action(line, {"action":"keep","target_uid":uid,"candidate_id":offer.id})
		var next := _line(parent)
		_caption(next, _t("candidate") % _affix(offer.new), 15, Dossier.LEAF, true)
		_focus_action(_action(next, {"action":"accept","target_uid":uid,"candidate_id":offer.id}))
		return
	for action in ["enchant", "refine"]:
		if action == "refine" and item.get("affix", {}).is_empty(): continue
		var req := {"action":action,"target_uid":uid}
		var quote: Dictionary = query.call(req)
		var price := _money(quote)
		var button := _action(line, req, F.meta(_t(action), _bundle(price)))
		button.accessibility_description = F.meta(_t("affix_hint"), _bundle(snap.five_class.equipment.wallet))
		button.disabled = not quote.ok
		if not quote.ok: button.accessibility_description += "\n" + _reason(quote)


func _conversion(parent: Control, item: Dictionary, uid: String) -> void:
	var head := _line(parent)
	var series: bool = item.has("series")
	_caption(head, _t("change" if series else "convert"), 18, Dossier.PINE, true)
	_button(head, _t("cancel"), _choose.bind("changing", false), "BackToItem")
	if not series: _caption(parent, _t("convert_loss"), 15, UI.SEAL)
	_series_picker(parent)
	if item.get("series", "") == ui.series:
		_caption(parent, _t("need_change"), 15, UI.MUTED)
		return
	var after := item.duplicate()
	after.series = ui.series
	if not series: _comparison(parent, {"before":F.meta(_part(item), _stat(item)), "after":F.meta(_part(after), _stat(after))})
	_set_effect(parent, after)
	var request := {"action":"change","target_uid":uid,"choice_id":ui.series}
	var quote: Dictionary = query.call(request)
	var buttons := _line(parent)
	if quote.get("reason", "") == "permission":
		_caption(buttons, _t("unlearned"), 15, UI.SEAL, true)
		_focus_action(_button(buttons, _t("learn_first"), _open_plans.bind(item), "PlanLink"))
	else:
		_quote_cost(buttons, quote)
		var go := _action(buttons, request, _t("change" if series else "convert"))
		go.disabled = not quote.ok
		_focus_action(go)


func _open_plans(item: Dictionary) -> void:
	ui.quality = mini(item.q, 3)
	ui.plan_tier = "gold" if item.q == 4 else ("purple" if item.q == 3 else "normal")
	ui.slot = item.slot
	var back := {"tab":ui.tab, "item":ui.item, "page":ui.page, "changing":true, "slot":item.slot, "series":ui.series}
	back.editing = ui.get("editing", false)
	ui.tab = "Forge"
	ui.template = item.slot
	ui.job = item.job if item.slot == "weapon" else snap.job
	ui.erase("changing")
	ui.erase("editing")
	ui.resume = {"location":back, "series":ui.series, "tier":ui.plan_tier}
	_render()


func _money(quote: Dictionary) -> Dictionary:
	return quote.get("plan", {}).get("cost", quote.get("required", {}))


func _quote_cost(row: Control, quote: Dictionary) -> void:
	var price := _money(quote)
	if price.is_empty() or not quote.ok:
		var detail := _t("free") if quote.ok else _reason(quote)
		var source := ""
		if quote.get("reason") == "resources" and not price.is_empty():
			var missing := {}
			for key in price:
				var have := int(snap.get(key, snap.get("materials", {}).get(key, snap.five_class.equipment.wallet.get(key, 0))))
				if have < price[key]:
					missing[key] = price[key] - have
					if key in ["iron", "hide", "dust"] or source.is_empty(): source = key
			detail = _t("shortage") % _bundle(missing)
		var hint := _caption(row, detail, 15, Dossier.LEAF if quote.ok else UI.SEAL, true)
		if not price.is_empty():
			hint.mouse_filter = MOUSE_FILTER_PASS
			hint.accessibility_description = _t("cost") % _bundle(price)
			if source != "" and member_panel != null: member_panel._material_link(hint, source)
		return
	var prices := _row(row)
	prices.size_flags_horizontal = SIZE_EXPAND_FILL
	for key: String in price:
		if key in ["stone", "purple", "gold_mat"]:
			_caption(prices, _bundle({key:price[key]}), 15, UI.INK)
		else:
			var group := _line(prices, 4)
			var icon := UI.icon_rect(UI.resource_symbol(key), 20)
			group.add_child(icon)
			group.mouse_filter = MOUSE_FILTER_STOP
			preload("res://scripts/views/shared/widgets/resource_tooltip.gd").identify(group, key)
			icon.mouse_filter = MOUSE_FILTER_IGNORE
			_caption(group, str(price[key]), 16, UI.INK).mouse_filter = MOUSE_FILTER_IGNORE


func _series_picker(parent: Control) -> void:
	var line := GridContainer.new()
	line.columns = 3 if ui.tab == "Warehouse" else snap.series_names.size()
	UI.set_spacing(line, 6, 6)
	parent.add_child(line)
	for kind: String in snap.series_names:
		var selected: bool = kind == ui.series
		var button := _button(line, snap.series_names[kind], _choose.bind("series", kind), "Series_" + kind, selected)
		button.disabled = selected
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.accessibility_description = _t("effect_" + kind)


func _forge() -> void:
	var top := _paper(self, Dossier.PINE, 16, 14)
	Dossier._waves(top.get_parent(), Color(0.97, 0.84, 0.52, 0.18), 180, 20)
	var intro := _line(top)
	_caption(intro, snap.series_names[ui.series], 24, Dossier.BRASS)
	_caption(intro, _t("effect_" + ui.series), 16, UI.IVORY, true)
	_caption(intro, _bundle(snap.five_class.equipment.wallet), 14, UI.IVORY)
	_series_picker(self)
	var work := _line(self, 12)
	var plans := _paper(work)
	_caption(plans, _t("view_blueprint"), 18, Dossier.PINE)
	for tier: String in ["normal", "purple", "gold"]:
		var known: bool = ledger.blueprints.has(ui.series + "_" + tier)
		var row := _line(plans)
		var name_text := _caption(row, _t(tier + "_tier"), 15, UI.INK, true)
		name_text.accessibility_description = _t("plans")
		name_text.mouse_filter = MOUSE_FILTER_PASS
		if known: _caption(row, _t("known_plan"), 15, Dossier.LEAF)
		else:
			var request := {"action":"learn", "choice_id":ui.series, "tier":tier}
			var quote: Dictionary = query.call(request)
			var free: bool = quote.ok and _money(quote).is_empty()
			if not free: _quote_cost(row, quote)
			var learn := _action(row, request, _t("confirm_free" if free else "learn"))
			learn.disabled = not quote.ok
			learn.accessibility_description = F.meta(_t("plans"), _bundle(_money(quote)))
			if not quote.ok: learn.accessibility_description += "\n" + _reason(quote)
			if ui.get("plan_tier","normal") == tier: UI.style_seal_button(learn)
	var craft := _paper(work)
	_caption(craft, _t("maker") % snap.series_names[ui.series], 18, Dossier.PINE)
	var choices := _row(craft)
	_picker(choices, _slots(), ui.template, _pick.bind("template"))
	if ui.template == "weapon": _picker(choices, snap.roles, ui.job, _pick.bind("job"))
	_picker(choices, _qualities(4), ui.quality, _pick.bind("quality"))
	var order := {"action":"craft", "choice_id":ui.series, "q":ui.quality, "slot":ui.template, "job":ui.job}
	var offer: Dictionary = query.call(order)
	if member_panel != null:
		var sample := {"slot":ui.template,"q":ui.quality,"job":ui.job,"enhance":0,"series":ui.series}
		_caption(craft, _stat(sample), 18, Dossier.LEAF)
	var cost := _line(craft)
	if offer.get("reason") == "permission":
		_caption(cost, _t("requires_plan") % _t("tier_short.purple" if ui.quality == 3 else "tier_short.normal"), 14, UI.SEAL, true)
	else: _quote_cost(cost, offer)
	var make := _action(craft, order)
	_focus_action(make)
	make.disabled = not offer.ok
	if snap.five_class.equipment.wallet.gold_mat <= 0: return
	var exchange := _line(_paper(self, UI.PAPER_WARM))
	_caption(exchange, _t("to_purple"), 16, UI.INK)
	_caption(exchange, _t("reserved") % snap.reserve, 14, UI.MUTED, true)
	_number(exchange, "count", snap.five_class.equipment.wallet.gold_mat)
	_action(exchange, {"action":"exchange"})
	var extra := _action(exchange, {"action":"exchange", "quick":true}, _t("quick"))
	extra.disabled = snap.five_class.equipment.wallet.gold_mat <= snap.reserve
	extra.accessibility_description = _t("reserve") % snap.reserve


func _storage_nav() -> void:
	var bar := _line(self)
	for tab: String in STORAGE:
		var text := _t("inventory") if tab == "Warehouse" else _t(tab)
		if tab == "Held": text = text % stock.pending_count
		var key := "Inventory" if tab == "Warehouse" else tab
		var active: bool = ui.tab == tab
		_button(bar, text, _choose.bind("tab", tab), key, active).disabled = active
	var tight := int(stock.get("remaining", 9999)) <= 288
	var status := _t("stock") % [stock.used, stock.capacity]
	if tight:
		status = GameText.five_class("storage.full") if int(stock.remaining) == 0 else GameText.five_class("storage.left") % int(stock.remaining)
	_caption(bar, status, 14, UI.SEAL if tight else UI.MUTED, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if ui.tab == "Warehouse":
		var open: bool = ui.get("open_filters", false)
		var title := _t("filters") if ui.filters.is_empty() else _t("filter_count") % ui.filters.size()
		_button(bar, _t("close_filters") if open else title, _choose.bind("open_filters", not open), "Filter")


func _inventory_row(parent: Control, item: Dictionary, markable: bool) -> void:
	var line := _line(parent, 6)
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	if markable:
		var check := CheckBox.new()
		check.disabled = not item.eligible
		check.button_pressed = ui.marked.has(item.uid)
		check.toggled.connect(_mark.bind(item.uid))
		check.accessibility_description = _t("eligible")
		line.add_child(check)
	var title := F.meta(_part(item), _t("q_icon") % [_quality(item.q), item.enhance])
	title = F.meta(_t(item.slot), title)
	if item.get("gift", false): title = F.meta(title, GameText.five_class("gear.gift"))
	if ledger.pending.has(item.uid): title = F.meta(title, _t("pending"))
	if item.get("locked", false): title = F.meta(title, _t("yes"))
	var chosen: bool = item.uid == ui.item
	var button := _button(line, title, _choose.bind("item", item.uid), "Item" + item.uid, chosen)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 42
	button.accessibility_description = F.meta(_summary(item), _stat(item))
	button.clip_text = true
	Dossier.tab_icon(button, SLOT_ICONS[item.slot], 18, chosen)


func _pager(parent: Control) -> void:
	if stock.pages <= 1: return
	_button(parent, _t("prev"), _choose.bind("page", ui.page - 1)).disabled = ui.page == 0
	_caption(parent, F.ratio(ui.page + 1, stock.pages), 14, UI.MUTED)
	_button(parent, _t("next"), _choose.bind("page", ui.page + 1)).disabled = ui.page + 1 >= stock.pages


func _warehouse() -> void:
	if ui.get("open_filters", false): _filters(self)
	var worn: bool = ui.tab == "Worn"
	if stock.items.is_empty():
		if not worn and not ui.filters.is_empty():
			var row := _line(_paper(self))
			_caption(row, _t("empty"), 18, UI.MUTED, true)
			_button(row, _t("reset"), _choose.bind("filters", {}))
			return
		var line := Dossier.empty_workshop(self)
		var title := Dossier.label(line, _t("not_worn" if worn else "no_spares"), &"heading", 18, Dossier.PINE)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		if member_panel != null:
			var next := _link(line, "Equip", ui.slot, "", "to_wear", "GoWear") if worn else _craft_link(line)
			_focus_action(next)
		return
	if not stock.items.any(func(item: Dictionary) -> bool: return item.uid == ui.item):
		ui.item = stock.items.front().uid
	var work := _line(self, 14)
	var left := _column(work, 0.9)
	var list := _list(left, 272)
	list.name = "EquipmentInventory"
	for item: Dictionary in stock.items: _inventory_row(list, item, not worn)
	_pager(_line(left))
	var right := _paper(work)
	var piece: Dictionary = snap.five_class.inventory[ui.item]
	var header := Dossier.paper(right, Dossier.PINE, 12, 10)
	var title := _line(header)
	var icon := UI.icon_rect(SLOT_ICONS[piece.slot], 24, &"dark")
	title.add_child(icon)
	var tags := F.join_meta([_part(piece), _t("slot_short") % [_quality(piece.q), piece.enhance], snap.roles.get(piece.get("job",""), "") + _t(piece.slot)])
	if piece.get("locked", false): tags = F.meta(tags, GameText.five_class("gear.item_locked_tag"))
	if piece.get("gift", false): tags = F.meta(tags, GameText.five_class("gear.gift"))
	_caption(title, tags, 17, UI.IVORY, true).name = "InventoryItemLabel_" + ui.item
	_item_detail(right, piece)
	if worn: return
	var bulk := _line(_paper(self, UI.PAPER_WARM, 10, 8))
	_button(bulk, _t("select_all"), _select_all).accessibility_description = _t("eligible")
	if not ui.marked.is_empty(): _button(bulk, _t("clear_all"), _choose.bind("marked", {}))
	_caption(bulk, _t("selection") % ui.marked.size() if not ui.marked.is_empty() else _t("bulk_hint"), 14, UI.MUTED, true)
	if not ui.marked.is_empty(): _action(bulk, {"action":"salvage","uids":ui.marked.keys()})


func _item_detail(right: Control, piece: Dictionary) -> void:
	var can_wear: bool = piece.slot != "weapon" or piece.job == snap.job
	var id := "%s@%s@%s" % [snap.uid, piece.slot, ui.item]
	_caption(right, _stat(piece), 18, Dossier.LEAF)
	if piece.has("series"):
		if can_wear: _set_effect(right, piece)
		if not piece.get("affix", {}).is_empty(): _caption(right, _affix(piece.affix), 15, UI.INK)
	elif member_panel != null and piece.slot != "trinket":
		var styles: Array = member_panel._styles(piece.job if piece.slot == "weapon" else snap.job, piece.slot)
		_caption(right, member_panel._plain_rates(styles[piece.style]), 15, UI.INK, true)
	if can_wear and ui.tab != "Worn":
		var comparison: Dictionary = query.call({"action":"compare", "id":id})
		if comparison.has("before"): _comparison(right, comparison)
	var actions := _row(right)
	if can_wear:
		_focus_action(_link(actions, "Equip", piece.slot, ui.item, "view_worn" if ui.tab == "Worn" else "to_wear", "GoWear"))
	else:
		_caption(actions, _t("for_job") % snap.roles.get(piece.job, ""), 15, UI.MUTED)
	_link(actions, "Improve", piece.slot, ui.item, "resolve" if ledger.pending.has(ui.item) else "to_improve", "GoImprove")
	_lock(actions, ui.item, piece)
	if ui.tab == "Worn": return
	if member_panel == null: return
	var raw: String = member_panel.catalog.materials.slots[piece.slot]
	var refund := Dossier.gear_refund(snap, ui.item)
	var returns := Dossier.refund_text(raw, refund)
	var title := GameText.five_class("gear.salvage_zero") if returns.is_empty() else GameText.five_class("panel.gear.19") % returns
	var salvage: Button = member_panel._act(right, title, "five_salvage", id)
	Dossier.style_button(salvage, false, true)
	salvage.name = "SalvageButton_" + ui.item
	salvage.pressed.connect(_sync_return)
	salvage.set_meta("salvage_uid", ui.item)
	salvage.set_meta("salvage_hero", snap.uid)
	salvage.set_meta("salvage_refund", refund.duplicate())


func _held() -> void:
	var batches: Dictionary = stock.warehouse.batches
	if batches.is_empty():
		_caption(_paper(self), _t("held_empty"), 18, UI.MUTED)
		return
	if not batches.has(ui.batch): ui.batch = batches.keys().front()
	var work := _line(self)
	var list := _list(_column(work, 1))
	for key: String in batches:
		var title := F.meta(_summary(batches[key]), F.count(batches[key].count))
		_button(list, title, _choose.bind("batch", key), "", key == ui.batch)
	var pane := _paper(work)
	_caption(pane, _summary(batches[ui.batch]), 17, Dossier.PINE, true)
	var row := _line(pane)
	_caption(row, _t("qty"), 15, UI.MUTED)
	_number(row, "amount", batches[ui.batch].count)
	_focus_action(_action(pane, {"action":"claim_batch", "batch_id":ui.batch}))
	_action(pane, {"action":"salvage_batch", "batch_id":ui.batch})


func _auto() -> void:
	var options := _paper(self)
	_caption(options, _t("auto_hint"), 16, Dossier.PINE)
	auto_controls(options, _preview)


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



func _pick(value: Variant, key: String) -> void:
	_choose(key, value)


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
	if reason in ["pending", "occupied"]: return _t("pending_short" if reason == "pending" else "in_use")
	if reason == "locked": return _t("locked_error")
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
	if action == "auto_salvage": context = F.meta(_quality(request.q), _t("on_auto" if request.enabled else "off_auto"))
	if action == "auto_salvage" and request.q == 4 and request.enabled:
		request.confirm_gold = true
		warning = _t("gold_warning")
	if action in ["learn", "change", "craft"]:
		context = snap.series_names[ui.series]
	if action == "learn": context = F.meta(context, _t(request.tier + "_tier"))
	if action == "craft":
		context = _summary({"slot": ui.template, "q": ui.quality, "series": ui.series, "job": ui.job if ui.template == "weapon" else ""})
	if request.has("target_uid") or action.begins_with("five_"):
		var item: Dictionary = snap.five_class.inventory[ui.item]
		context = F.meta(_summary(item), context)
		if not item.get("affix", {}).is_empty(): context = F.meta(context, _affix(item.affix))
		if action in ["keep", "accept"]:
			context = F.meta(context, _t("candidate") % _affix(ledger.pending[ui.item].new))
	if action in ["refund", "salvage", "salvage_batch"]:
		warning = _t("loss")
	var result: Dictionary = query.call(request)
	if not result.get("ok", false):
		Notice.show_error(ui, _reason(result))
		_render()
		return
	if member_panel != null and member_panel.confirm_action == "five_salvage":
		member_panel._clear_salvage_confirm()
		member_panel.status.hide()
	if action in ["five_wear", "five_remove", "five_lock"]:
		_commit(request)
		return
	var pane := find_child("EquipmentBody", true, false) as Control
	var parent: Control = pane if pane else self
	for child: Control in parent.get_children():
		if child.name not in ["ItemBanner", "GearNavigation"]: child.hide()
	var actions := parent.find_child("ItemActions", true, false) as Control
	if actions != null: actions.hide()
	var card := _paper(parent, Dossier.CREAM, 20, 18)
	var header := _line(card)
	header.add_child(UI.icon_rect("forge", 24))
	_caption(header, title, 21, Dossier.PINE)
	if not pane or action in ["keep", "accept"]: _caption(header, context, 16, UI.MUTED, true)
	var plan: Dictionary = result.get("plan", {})
	if action in ["enhance", "change"]:
		var piece: Dictionary = snap.five_class.inventory[request.target_uid]
		var after := piece.duplicate()
		after.merge(plan.get("changes", {}).get("patch", {}), true)
		if action == "enhance":
			after.enhance = int(piece.enhance) + 1
			_caption(card, _t("upgrade_rank") % [piece.enhance, after.enhance], 21, Dossier.PINE)
		elif not piece.has("series"): warning = _t("convert_loss")
		_comparison(card, {"before":F.meta(_part(piece), _stat(piece)), "after":F.meta(_part(after), _stat(after))})
		if action == "change" and after.has("series"): _set_effect(card, after)
	if action == "salvage":
		var list := _list(card, 130)
		for uid: String in request.uids: _label(list, F.meta(_summary(snap.five_class.inventory[uid]), "#" + uid))
	if plan.get("changes", {}).get("warn", false):
		warning = _t("warn")
		request.confirm_reserve = true
	if not plan.get("gain", {}).is_empty(): _caption(card, _t("gain") % _bundle(plan.gain), 17, Dossier.LEAF, true)
	if warning != "": _caption(card, warning, 15, UI.SEAL, true)
	var row := _line(card)
	if not _money(result).is_empty() or action == "learn": _quote_cost(row, result)
	else: row.alignment = BoxContainer.ALIGNMENT_END
	Dossier.secondary(_button(row, _t("cancel"), _render, "Cancel"))
	_focus_action(_button(row, _t("confirm") % (title if action == "change" else _t(action)), _commit.bind(request), "Confirm"))
	_sync_return()


func _commit(request: Dictionary) -> void:
	var result: Dictionary = submit.call(request)
	if result.get("ok", false):
		ui.marked.clear()
		ui.erase("changing")
		if request.action != "enhance": ui.erase("editing")
		if request.action == "five_wear": ui.erase("recent")
		if request.action == "learn" and ui.has("resume"):
			var resume: Dictionary = ui.resume
			if request.tier == resume.tier and request.choice_id == resume.series:
				ui.merge(resume.location, true)
				ui.erase("resume")
		if request.action == "craft" and result.has("uid"):
			show_product(ui, request.slot, str(result.uid))
	else:
		Notice.show_error(ui, _reason(result))
		_render()


# Basic equipment uses the same slot, ownership, prices, and action IDs as the member sheet.
func _line(parent: Control, spacing := 10) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, spacing)
	return row


func _caption(parent: Control, text: String, px: int, color: Color, expand := false) -> Label:
	var label := Dossier.label(parent, text, &"section", px, color, expand)
	if expand: label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _pattern(slot: String, index: int) -> String:
	var family: String = snap.job if slot == "weapon" else slot
	return _t("style.%s.%d" % [family, index])


# Keep the exact trigger text on hover. Read the multiplier from the same catalog text.
func _effect(parent: Control, panel: Variant, styles: Array, index: int, preview_q: int, recipe := false, rank := 0) -> Control:
	var source: String = styles[index]
	var detail: String = panel._plain_rates(source)
	var caption := detail
	var value := ""
	if ui.slot == "weapon":
		var expression := RegEx.new()
		expression.compile("[+]?[0-9.]+%[AH]?")
		var rate := expression.search(source)
		if rate:
			var token := rate.get_string()
			caption = _t("hint.%s.%d" % [snap.job, index])
			value = token
			if token.ends_with("A"): value = _t("hint.atk") % token.trim_suffix("A")
			if token.ends_with("H"): value = _t("hint.hp") % token.trim_suffix("H")
	elif ui.slot == "trinket" and not recipe:
		var preview := {"q":preview_q, "style":index, "enhance":rank}
		value = Dossier.gear_bonus_text(ui.slot, preview, {}, "", panel.model)
	var row := _line(parent)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.name = "RecipeEffect"
	row.custom_minimum_size.y = 42 if recipe else 26
	row.mouse_filter = MOUSE_FILTER_STOP
	row.accessibility_description = detail
	var trigger := _caption(row, caption, 16, UI.INK, true)
	trigger.mouse_filter = MOUSE_FILTER_IGNORE
	if not value.is_empty():
		var scale := _caption(row, value, 17, Dossier.LEAF)
		scale.mouse_filter = MOUSE_FILTER_IGNORE
	return row


func _basic_change(panel: Variant, key: String, value: Variant) -> void:
	panel._clear_salvage_confirm()
	panel.status.hide()
	ui[key] = value
	_render()
	panel.content_rebuilt.emit()


func _basic_action(panel: Variant, parent: Control, title: String, action: String, id: String) -> Button:
	var button: Button = panel._act(parent, title, action, id)
	button.accessibility_description = button.text if button.text != title else ""
	button.custom_minimum_size = Vector2(74, 36)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.set_copy(button, title)
	Dossier.secondary(button)
	return button


func _price(panel: Variant, parent: Control, title: String, action: String, target: String) -> Button:
	var costs := _line(parent, 12)
	costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	costs.alignment = BoxContainer.ALIGNMENT_END
	var button := _basic_action(panel, parent, title, action, target)
	var offer: Dictionary = button.get_meta("growth_offer")
	var prices: Dictionary = offer.get("materials", {}).duplicate()
	prices.gold = offer.get("cost", 0)
	prices.wood = offer.get("wood", 0)
	if not offer.ok and offer.get("code") != "five.resources":
		var reason := _caption(costs, str(offer.get("reason", "")), 14, UI.SEAL, true)
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		for key: String in Glossary.RESOURCE_ORDER:
			var amount := int(prices.get(key, 0))
			if not amount: continue
			var have := int(snap.get(key, snap.materials.get(key, 0)))
			var price := _line(costs, 4)
			price.mouse_filter = MOUSE_FILTER_STOP
			var stage := ["iron", "hide", "dust"].find(key) + 1
			var hint := Glossary.resource_name(key)
			if stage > 0: hint = GameText.five_class("material.gear_source") % [hint, stage]
			if have < amount: hint += "\n" + _t("left") % (amount - have)
			price.accessibility_description = hint
			const ResourceHint = preload("res://scripts/views/shared/widgets/resource_tooltip.gd")
			if have < amount:
				ResourceHint.set_shortages(price, {key:amount - have})
				if member_panel != null: member_panel._material_link(price, key)
			else: ResourceHint.identify(price, key)
			var icon := UI.icon_rect(UI.resource_symbol(key), 20)
			price.add_child(icon)
			icon.mouse_filter = MOUSE_FILTER_IGNORE
			var count := _caption(price, F.ratio(have, amount) if have < amount else str(amount), 16, UI.SEAL if have < amount else UI.INK)
			count.mouse_filter = MOUSE_FILTER_IGNORE
	button.custom_minimum_size.x = 116
	return button


func _slot_rail(panel: Variant, rail: Control, profile: Dictionary) -> void:
	for slot: String in SLOTS:
		var active: bool = slot == ui.slot
		var item: Dictionary = snap.five_class.inventory.get(profile.items[slot], {})
		var is_recipe: bool = ui.tab == "Basic"
		var route: Callable = panel._slot.bind(slot) if is_recipe else _choose.bind("slot", slot)
		var status := _t("empty_slot") if item.is_empty() else _t("slot_short") % [_quality(item.q), item.get("enhance", 0)]
		var button := Dossier.choice(rail, _t(slot) + "\n" + status, active, route)
		button.name = ("GearSlot_" if is_recipe else "GearWear_") + slot
		Dossier.style_slot(button, SLOT_ICONS[slot], active)
		button.accessibility_name = F.meta(_t(slot), status)
		if not item.is_empty():
			button.accessibility_description = F.meta(_summary(item), _stat(item))
			var edge := ColorRect.new()
			edge.color = Dossier.gear_quality_ink(item.q) if not active else Dossier.BRASS
			edge.mouse_filter = MOUSE_FILTER_IGNORE
			button.add_child(edge)
			edge.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			edge.offset_top = 10
			edge.offset_bottom = -10
			edge.offset_right = 3


static func _preview_recipe(row: Control, preview: Label, detail: String) -> void:
	for child: Control in row.get_children():
		child.visible = not detail.is_empty() if child == preview else detail.is_empty()
	UI.set_copy(preview, detail)


func _basic_recipes(panel: Variant, parent: Control, base: String, styles: Array, item: Dictionary) -> void:
	var key: String = "pattern_" + ui.slot
	var index := clampi(int(ui.get(key, item.get("style", 0))), 0, styles.size() - 1)
	_caption(parent, _t("select_style"), 18, Dossier.PINE)
	var choices := _line(parent, 8)
	for i in styles.size():
		var active := i == index
		var option := Dossier.choice(choices, _pattern(ui.slot, i), active, _basic_change.bind(panel, key, i))
		option.name = "RecipeStyle" + str(i)
		option.disabled = active
		option.toggle_mode = active
		option.size_flags_horizontal = SIZE_EXPAND_FILL
		option.custom_minimum_size.y = 40
		option.accessibility_description = panel._plain_rates(styles[i])
		UI.Typography.apply(option, &"section", 17)
	var effect := _effect(parent, panel, styles, index, 0, true)
	var preview := _caption(effect, "", 15, Dossier.PINE, true)
	preview.hide()
	for button: Button in choices.get_children():
		if button.disabled: continue
		button.mouse_entered.connect(_preview_recipe.bind(effect, preview, button.accessibility_description))
		button.mouse_exited.connect(_preview_recipe.bind(effect, preview, ""))
	var rewards: Array[int] = []
	for n in [5, 15, 25, 35, 45]:
		if panel.model.milestone_ready(n) and Dossier.gear_gift_quality(n, panel.model) >= 0:
			rewards.append(n)
	var recipe := base + "@" + str(index)
	var make := _line(parent)
	_caption(make, _t("product") % _t(ui.slot), 16, UI.INK)
	var white_bonus := Dossier.gear_bonus_text(ui.slot, {"q":0, "style":index}, {}, "", panel.model)
	_caption(make, white_bonus, 15, Dossier.LEAF, true)
	var craft := _price(panel, make, GameText.five_class("panel.gear.15"), "five_craft", recipe)
	craft.name = "MakeSelected"
	if rewards.is_empty():
		UI.style_seal_button(craft)
		return
	var line := _line(parent)
	var picker := OptionButton.new()
	line.add_child(picker)
	picker.name = "EquipmentGiftMilestone"
	picker.accessibility_name = GameText.five_class("gear.rewards")
	picker.custom_minimum_size.y = 38
	Dossier.style_button(picker)
	for n in rewards:
		var q := Dossier.gear_gift_quality(n, panel.model)
		picker.add_item(GameText.five_class("gear.gift_milestone") % [n, _quality(q)], n)
	var claim := maxi(0, rewards.find(ui.get("milestone", 0)))
	picker.select(claim)
	picker.item_selected.connect(func(i: int) -> void: _basic_change(panel, "milestone", rewards[i]))
	var reward_q := Dossier.gear_gift_quality(rewards[claim], panel.model)
	var bonus := Dossier.gear_bonus_text(ui.slot, {"q":reward_q, "style":index}, {}, "", panel.model)
	var hint := _caption(line, bonus, 15, Dossier.LEAF, true)
	var gift := _basic_action(panel, line, GameText.five_class("gear.claim"), "five_gift", recipe + "@" + str(rewards[claim]))
	gift.name = "ClaimSelected"
	gift.custom_minimum_size.x = 116
	if gift.disabled:
		UI.set_ink(hint, UI.SEAL)
		UI.set_copy(hint, gift.get_meta("growth_offer").get("reason", ""))
	else:
		UI.style_seal_button(gift)
		gift.accessibility_description = F.meta(picker.get_item_text(claim), _pattern(ui.slot, index))


func _basic_swap(panel: Variant, parent: Control, styles: Array, item: Dictionary, target: String) -> void:
	var next: int = panel.model.class_next_style(ui.slot, int(item.style), snap.job)
	var header := _line(parent)
	_caption(header, F.arrow_step(_pattern(ui.slot, item.style), _pattern(ui.slot, next)), 20, Dossier.PINE, true)
	Dossier.secondary(_button(header, _t("cancel"), _basic_change.bind(panel, "basic_mode", "make"), "CancelSwap"))
	for i: int in [item.style, next]:
		var detail := Dossier.paper(parent, Dossier.SAGE if i == next else UI.PAPER_WARM, 12, 10)
		var line := _line(detail)
		_caption(line, _pattern(ui.slot, i), 16, Dossier.PINE)
		_effect(line, panel, styles, i, int(item.q), false, int(item.get("enhance", 0)))
	var pay := _line(parent)
	var button := _price(panel, pay, _t("confirm_style"), "five_style", target + "@gold")
	UI.style_seal_button(button)
	for payment: Dictionary in snap.payments.get(ui.slot, []):
		var caption := GameText.five_class("gear.pay") % [payment.name, payment.qty]
		var alternative := _basic_action(panel, parent, caption, "five_style", target + "@" + payment.id)
		alternative.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func build_basic(panel: Variant) -> void:
	panel.slot = ui.slot
	var profile: Dictionary = snap.five_class.members[snap.uid]
	var worn: Dictionary = snap.five_class.inventory.get(profile.items[ui.slot], {})
	var work := _line(self, 16)
	var rail := VBoxContainer.new()
	work.add_child(rail)
	UI.set_spacing(rail, 10)
	_slot_rail(panel, rail, profile)
	var pane := _column(work, 1)
	var banner := Dossier.paper(pane, Dossier.PINE, 14, 10)
	Dossier._waves(banner, Color(0.97, 0.84, 0.52, 0.18), 180, 20)
	var row := _line(banner, 12)
	Dossier.gear_art(row, {"q":0}, ui.slot, snap.job, panel.model.class_visual(snap.uid))
	var preview := _column(row, 1)
	preview.size_flags_vertical = SIZE_SHRINK_CENTER
	var pattern := int(ui.get("pattern_" + ui.slot, worn.get("style", 0)))
	_caption(preview, _t("result") % [_pattern(ui.slot, pattern), _t(ui.slot)], 21, UI.IVORY)
	if not worn.is_empty():
		_caption(preview, _t("worn_header") % F.meta(_part(worn), _t("slot_short") % [_quality(worn.q), worn.enhance]), 15, Dossier.BRASS, true)
	var craft := _paper(pane, Dossier.CREAM, 16, 14)
	craft.name = "EquipmentCraft"
	UI.set_spacing(craft, 12)
	_basic_recipes(panel, craft, snap.uid + "@" + ui.slot, panel._styles(snap.job), worn)


func _change_auto(mode: String, q: int, choices: Dictionary, current: String, preview: Callable) -> void:
	if current == mode: return
	var req := {"action": "auto_salvage", "q": q, "enabled": mode != "off"}
	if mode in ["below_max", "all"]: req.mode = mode
	var title := F.join_meta([_t("auto_salvage"), _quality(q), choices[mode]])
	if mode == "all" and q == 3: title = F.meta(title, _t("purple_warning"))
	preview.call(req, title)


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
