extends CanvasLayer
## 展示职业养成快照，通过控制器发送操作。
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Pages = preload("res://scripts/views/residence/progression_pages.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const THEME = preload("res://assets/ui/game_theme.tres")
signal content_rebuilt

var _gear_ui := {}
var _career_ui := {}
var _candidate_career := {}
var section := "level"
var skill := "tech"
var camp_area := "build"
var origin := "roster"
var drop_team := 0
var tavern_confirm := ""
var from_market := false
var trail: Array[Dictionary] = []
var offer_id := ""
var market_area := "hire"
var market_page := 0
var idle_selection := {}
var _gear_entry := ""
var _gear_travel := false
var _market_scroll := 0
var _map_return: Dictionary = {}
var _from_handbook := false
var _page_return := ""
var opener: Control
var page_heading := Label.new()
var catalog: Dictionary
var state: Dictionary
var slot := "weapon"
var recruit_id := "rogue"
var confirm_id := ""
var confirm_action := ""
var _confirm_salvage_hero := ""
var _confirm_salvage_uid := ""
var _confirm_salvage_refund := {}
var model: RefCounted
var game: RefCounted
var host: Control
var entry := Button.new()
var sheet := PanelContainer.new()
var content := VBoxContainer.new()
var scroll := ScrollContainer.new()
var status := Label.new()
var purse := HBoxContainer.new()
var selected := "rogue"
var tab := 0
var pending := false
var _structural_refresh := false
var decor_state := []
var routes_enabled := false
var _member_indices := {}
var _job_counts := {}
var _study_member := ""
var _study_target := 1
const APT_KEYS: Array[String] = ["hp", "atk", "def"]
const APT_LABELS := {"hp": "aptitude.hp", "atk": "aptitude.atk", "def": "aptitude.def"}
const APT_TIER_KEYS: Array[String] = ["aptitude.tier.0", "aptitude.tier.1", "aptitude.tier.2", "aptitude.tier.3", "aptitude.tier.4"]
const APT_DONE_KEYS := {
	"manual": "aptitude.done.manual",
	"retry": "aptitude.done.manual",
	"promotion": "aptitude.done.promotion",
	"keep": "aptitude.done.keep",
	"accept": "aptitude.done.accept",
}
var _apt_member := ""
var section_trail: Array[String] = []
var _apt_locks: Array[String] = []
var _session_locks: Dictionary = {}
var _apt_confirm := ""
var _apt_confirm_quote := {}
var _apt_confirm_uid := ""
var _apt_confirm_mask := 0
var _apt_confirm_rev := -1
var _apt_busy := false

func setup(controller: RefCounted, view: Control) -> void:
	game = controller
	model = game.model
	catalog=model.class_catalog()
	host = view
	layer = 6
	# CanvasLayer is relative to the native window, including its transparent tab gutter.
	var page: Control = host.refs.management_surface
	entry.theme = THEME
	add_child(entry)
	UI.set_copy(entry,GameText.five_class("nav.character"))
	entry.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	entry.offset_left = page.offset_right - 136
	entry.offset_right = page.offset_right - 24
	entry.offset_top = page.offset_top + 12
	entry.offset_bottom = entry.offset_top + 34
	entry.pressed.connect(_open_selected)
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sheet.set_offset(side, page.get_offset(side))
	sheet.focus_mode = Control.FOCUS_CLICK
	sheet.theme = THEME
	UI.set_panel_style(sheet, UI.make_box(UI.PAPER_BASE, Color.TRANSPARENT, 4))
	var margin := MarginContainer.new()
	UI.set_margins(margin, 20, 12, 20, 12)
	sheet.add_child(margin)
	var stack := VBoxContainer.new()
	margin.add_child(stack)
	UI.set_spacing(stack, 9)
	var header := HBoxContainer.new()
	stack.add_child(header)
	UI.set_spacing(header, 10)
	Dossier.crest(header)
	header.add_child(page_heading)
	UI.Typography.apply(page_heading, &"heading", 24)
	page_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(purse)
	UI.set_spacing(purse, 16)
	stack.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(content)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(content, 8)
	stack.add_child(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.hide()
	sheet.hide()
	AppServices.of(host).input.register_back_handler(&"five_class_panel",InputRouter.PRIORITY_OVERLAY+10,_back)
	model.changed.connect(_model_dirty)
	game.session_reset.connect(_sync_session)
	AppServices.of(host).bus.page_navigated.connect(_page_changed)
	host.management_window.visibility_changed.connect(_window_changed)
	host.linked_page_resumed.connect(_resume_from_map)
	host.handbook_topic_opened.connect(_open_handbook_topic)
	_sync_session()


func _sync_session() -> void:
	_map_return.clear()
	close()
	_gear_entry = ""
	idle_selection.clear()
	_gear_ui.clear()
	_career_ui.clear()
	_session_locks.clear()
	_reset_apt_state("")
	routes_enabled = model.state.has("five_class")
	if routes_enabled:
		if not host.class_member_requested.is_connected(_open_member):
			host.class_member_requested.connect(_open_member)
		host.pages.camp.install_growth_routes(_open_facility, _open_member)
	else:
		if host.class_member_requested.is_connected(_open_member):
			host.class_member_requested.disconnect(_open_member)
		host.pages.camp.clear_growth_routes()
		if host.pages.has("forge"):
			host.pages.forge.install_equipment_route(Callable())
		if host.pages.has("bag"): Pages.install_warehouse_route(host.pages.bag, Callable())
	_sync_decor()
	_page_changed("", host.active_page)


func _window_changed() -> void:
	if not host.management_window.visible:
		_map_return.clear()
		close()


func _page_changed(_previous: String, current: String) -> void:
	if not _map_return.is_empty() and current != _map_return.page and not host._page_trail.has(_map_return.page):
		_map_return.clear()
	if not _gear_travel: close()
	entry.visible = routes_enabled and current == "roster"
	if routes_enabled and current == "bag":
		Pages.install_warehouse_route(host.pages.bag, _open_facility.bind("warehouse"))
	if routes_enabled and current == "forge":
		host.pages.forge.install_equipment_route(_open_facility.bind("gear"))


func _location() -> Dictionary:
	return {"tab":tab, "sections":section_trail.duplicate(), "section":section, "selected":selected, "skill":skill, "slot":slot,
		"candidate":recruit_id, "study":_study_target, "member":_study_member, "source":from_market,
		"scroll":scroll.scroll_vertical, "camp":camp_area, "market":market_area, "caption":page_heading.text,
		"team":drop_team, "offer":offer_id, "handbook":_from_handbook}


func _push_facility(area: String) -> void:
	if sheet.visible: trail.append(_location())
	_open_facility(area)


func _gear_link(target: String, part: String, item: String) -> void:
	Pages.travel_gear(self, target, part, item)


func _back() -> bool:
	if not sheet.visible: return false
	if camp_area == "idle" and tab == 3:
		var records := content.find_child("IdleRecords", true, false)
		if records != null and records.back_step(): return true
	if tab == 1 or (tab == 0 and section == "gear"):
		var workshop := content.find_child("GearWorkshop", true, false)
		if workshop != null and workshop.back_step(): return true
	if tab == 0 and not section_trail.is_empty():
		_section(section_trail.pop_back(), true)
		return true
	if not from_market and not trail.is_empty():
		var previous: Dictionary = trail.back()
		if previous.has("gear"):
			if not Pages.visit_place(self, previous.place): return true
			_gear_ui[previous.selected] = previous.gear
			_gear_entry = ""
		trail.pop_back()
		_restore_location(previous)
		return true
	if from_market:
		from_market = false
		_open_facility("market")
		scroll.set_deferred("scroll_vertical", _market_scroll)
		return true
	var resume_help: bool = _from_handbook and not host._page_trail.is_empty() and host._page_trail.back() == "settings"
	close()
	if resume_help: return GameWindowShell.resume_link(host)
	if is_instance_valid(opener) and opener.is_visible_in_tree(): opener.grab_focus()
	return true


func _template_id(id: String, profile: Dictionary = {}) -> String:
	if catalog.heroes.has(id): return id
	if not profile.is_empty():
		var origin_from_profile := String(profile.get("template_id", profile.get("id", "")))
		if catalog.heroes.has(origin_from_profile): return origin_from_profile
	var row: Dictionary = state.get("roster", {}).get(id, {})
	if not row.is_empty():
		var five: Dictionary = row.get("five", {})
		var origin_from_row := String(five.get("template_id", five.get("id", "")))
		if catalog.heroes.has(origin_from_row): return origin_from_row
	if model != null:
		var fallback: Dictionary = model.class_recruit_profile(id)
		var origin_from_fallback := String(fallback.get("template_id", fallback.get("id", "")))
		if catalog.heroes.has(origin_from_fallback): return origin_from_fallback
	return ""


func _roster_limit() -> int:
	if state.has("roster_limit"): return int(state.roster_limit)
	if model != null and model.has_method("roster_cap"): return int(model.roster_cap())
	return 200


func _rebuild_roster_cache() -> void:
	_member_indices.clear()
	_job_counts.clear()
	var groups := {}
	var roster: Dictionary = state.get("roster", {})
	for uid: String in roster:
		var job := str(roster[uid].get("archetype", ""))
		if job.is_empty(): continue
		_job_counts[job] = int(_job_counts.get(job, 0)) + 1
		var visual: String = model.class_visual(uid)
		if not groups.has(visual):
			var empty: Array[String] = []
			groups[visual] = empty
		groups[visual].append(uid)
	for visual: String in groups:
		var group: Array[String] = groups[visual]
		if group.size() <= 1: continue
		group.sort_custom(func(a: String, b: String) -> bool:
			var a_starter: bool = catalog.heroes.has(a)
			var b_starter: bool = catalog.heroes.has(b)
			if a_starter != b_starter: return a_starter
			return a.naturalnocasecmp_to(b) < 0)
		for i in group.size():
			_member_indices[group[i]] = i + 1


func _member_index(id: String) -> int:
	return int(_member_indices.get(id, 0))


func _member_tag(id: String) -> String:
	var index := _member_index(id)
	return "" if index <= 0 else "#%d" % index


func _member_name(id: String) -> String:
	var base: String = model.class_label(id)
	var index := _member_index(id)
	return base if index <= 0 else GameText.five_class("member.indexed") % [base, index]


func _member_caption(id: String, with_level := true) -> String:
	var name_text := _member_name(id)
	if not with_level: return name_text
	var row: Dictionary = state.get("roster", {}).get(id, {})
	if row.is_empty(): return name_text
	return CopyFormat.meta(name_text, CopyFormat.level(int(row.level)))


func _open_selected() -> void:
	var id := String(host.selected_hero)
	var snap: Dictionary = model.class_snapshot()
	_open_member(id if snap.roster.has(id) or catalog.heroes.has(id) else selected)


func _open_candidate(id: String, offer := "") -> void:
	if not catalog.heroes.has(id): return
	_reset_detail()
	from_market = sheet.visible and (tab == 4 or from_market)
	recruit_id = id
	offer_id = offer
	tab = 2
	section = "acquire"
	open()


func _open_member(id: String) -> void:
	var snap: Dictionary = model.class_snapshot()
	var owned: bool = snap.roster.has(id)
	if not owned and not catalog.heroes.has(id): return
	state = snap
	_rebuild_roster_cache()
	_reset_detail()
	from_market = sheet.visible and (tab == 4 or from_market)
	if owned:
		selected = id
		_study_member = ""
		if _apt_member != id:
			_reset_apt_state(id)
		var origin_id := _template_id(id)
		if not origin_id.is_empty(): recruit_id = origin_id
		tab = 0
		if not state.five_class.members[id].get("aptitude_pending", {}).is_empty():
			section_trail.append("level")
			section = "quality"
	else:
		recruit_id = id
		tab = 2
		section = "acquire"
	open()


func _open_handbook_topic(topic: String) -> void:
	if not routes_enabled or topic not in ["gear", "camp", "idle", "level", "career"]: return
	_from_handbook = true
	match topic:
		"gear", "camp", "idle": _open_facility(topic)
		"level", "career":
			_open_selected()
			if tab == 0: _section("quality" if topic == "career" else "level")


func _restore_location(previous: Dictionary) -> void:
	_reset_detail()
	_from_handbook = previous.get("handbook", false)
	tab = previous.tab
	section = previous.section
	section_trail.assign(previous.sections)
	selected = previous.selected
	skill = previous.skill
	slot = previous.slot
	recruit_id = previous.candidate
	_study_target = previous.study
	_study_member = previous.member
	from_market = previous.source
	camp_area = previous.camp
	market_area = previous.market
	drop_team = previous.get("team", drop_team)
	offer_id = previous.get("offer", "")
	if sheet.visible: _render()
	else: open()
	scroll.set_deferred("scroll_vertical", previous.scroll)


func _resume_from_map(key: String) -> void:
	if _map_return.is_empty() or _map_return.page != key: return
	var saved := _map_return
	_map_return = {}
	if not routes_enabled or not host.management_window.visible: return
	trail.assign(saved.trail)
	_restore_location(saved.location)


func _travel_to_expedition(stage_id := "") -> void:
	if host.modal.visible: return
	if sheet.visible and host.active_page != "expedition":
		_map_return = {"page":host.active_page, "location":_location(), "trail":trail.duplicate()}
	var from_idle := tab == 3 and camp_area == "idle"
	close()
	host._navigate("expedition", "map", true)
	if host.active_page != "expedition" or host.expedition == null or host.expedition.battle_running: return
	if not stage_id.is_empty():
		host.expedition.stage_location_requested.emit(stage_id)
	elif from_idle and (drop_team == 0 or model.second_squad_open()):
		host.expedition.view_team_from_camp(drop_team)


func _open_facility(area: String) -> void:
	_reset_detail()
	from_market = false
	match area:
		"market":
			if not sheet.visible: market_area = "hire"
			tab = 4
		"gear", "warehouse":
			tab = 1
			_gear_entry = "Warehouse" if area == "warehouse" else "Basic"
		"camp", "stock", "idle":
			tab = 3
			camp_area = "build" if area == "camp" else area
	open()


func open() -> void:
	if not sheet.visible and host.management_window.visible and host.facility_transition.defer_scene(host, "roster", open):
		return
	if not sheet.visible:
		origin = host.active_page
		opener = host.management_window.gui_get_focus_owner()
	entry.hide()
	scroll.scroll_vertical = 0
	sheet.show()
	host.character_sheet_open = true
	_render()
	sheet.grab_focus()


func _clear_salvage_confirm() -> void:
	confirm_action = ""
	confirm_id = ""
	_confirm_salvage_hero = ""
	_confirm_salvage_uid = ""
	_confirm_salvage_refund = {}


func close() -> void:
	_from_handbook = false
	_drop_route()
	trail.clear()
	tavern_confirm = ""
	var was_open := sheet.visible
	sheet.hide()
	host.character_sheet_open = false
	if was_open:
		GameWindowShell.sync_return(host)
	entry.visible = routes_enabled and host.active_page == "roster"
	from_market = false
	_clear_salvage_confirm()


func _sync_decor() -> void:
	var flags: Array = model.camp_decor() if model.state.has("five_class") else [false, false, false]
	if flags!=decor_state:
		decor_state=flags
		host.camp_dock.apply_class_decor(flags)

func _dirty(force := false) -> void:
	_structural_refresh = true
	_model_dirty(force)


func _model_dirty(force := false) -> void:
	_sync_decor()
	if not model.state.has("five_class") or pending or not sheet.visible: return
	if not force and not _structural_refresh and tab == 3 and camp_area == "idle":
		var records := content.find_child("IdleRecords", true, false)
		if records != null and records.reviewing(): return
	if not force and content.find_child("GearConfirm", true, false) != null:
		return
	pending = true
	_flush_pending.call_deferred()

func _flush_pending() -> void:
	if pending and not host.interaction_refresh.postpone(_flush_pending):
		_render(true)


func _text(parent: Control, value: String) -> Label:
	var node := Label.new()
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(node,_plain_rates(value))
	parent.add_child(node)
	if parent is HFlowContainer:
		node.custom_minimum_size.x=clampf(UI.Typography.text_width(node.get_theme_font("font"),node.text,node.get_theme_font_size("font_size"))+14,50,440)
	return node

func _button(parent: Control, caption: String, cb: Callable) -> Button:
	var b := Button.new()
	parent.add_child(b)
	UI.set_copy(b,_plain_rates(caption))
	b.pressed.connect(cb)
	Dossier.style_button(b)
	return b

func _row(parent: Control = content) -> HFlowContainer:
	var row := HFlowContainer.new()
	UI.set_spacing(row, 8, 5)
	parent.add_child(row)
	return row


func _short_action(parent: Control, title: String, action: String, id: String) -> Button:
	var button := _act(parent, title, action, id)
	button.accessibility_name = button.text
	if not button.disabled and button.text != title: button.accessibility_description = button.text
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.set_copy(button, title)
	button.custom_minimum_size.x = 0
	if not button.disabled: UI.style_seal_button(button)
	return button


func _act(parent: Control,title: String,action: String,id: String) -> Button:
	var result:Dictionary=model.availability(action,id)
	var caption := title
	if result.has("stone"):
		caption = CopyFormat.meta(caption, GameText.stage_drop(str(result.stone)) + " ×1")
	if result.get("code") == "five.resources":
		if action == "five_exchange":
			caption = GameText.five_class("material.receive") % CopyFormat.resource_item(id.get_slice("@",1),int(catalog.materials.exchange[id.get_slice("@",0)][id.get_slice("@",1)][1]))
		var prices: Dictionary = result.get("materials",{}).duplicate()
		prices.gold = int(result.cost)
		prices.wood = int(result.wood)
		for key: String in Glossary.RESOURCE_ORDER:
			var need := int(prices.get(key,0))
			if need <= 0: continue
			var have := int(state.get(key,state.materials.get(key,0)))
			var amount := CopyFormat.resource_item(key,need)
			if have < need:
				amount = GameText.five_class("material.have_need") % [Glossary.resource_name(key),have,need]
			caption = CopyFormat.meta(caption,amount)
	else:
		if result.get("cost",0)>0: caption+=GameText.five_class("panel.act.1") % result.cost
		if result.get("wood",0)>0: caption+=GameText.five_class("panel.act.2") % result.wood
		var raw_price := "" if action == "five_exchange" else Dossier.action_materials_text(result.get("materials", {}))
		if not raw_price.is_empty(): caption = CopyFormat.meta(caption, raw_price)
		if not result.ok and result.get("reason","")!="" and result.get("code")!="five.selected":
			caption = CopyFormat.meta(caption,String(result.reason))
	var b:=_button(parent,caption,_use.bind(action,id,title))
	b.set_meta("growth_action", action)
	b.set_meta("growth_target", id)
	b.set_meta("growth_offer", result)
	b.disabled=not result.ok
	if b.disabled: b.accessibility_description = str(result.get("reason", ""))
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if caption.length() > 28 else TextServer.AUTOWRAP_OFF
	if caption.length() > 28: b.custom_minimum_size.x = 200
	if result.ok and action in ["five_break","five_direct"]: UI.style_seal_button(b)
	return b

func _use(action: String,id: String,title: String) -> void:
	if action == "five_salvage":
		var hero_id := id.get_slice("@", 0)
		var item_slot := id.get_slice("@", 1)
		var uid := id.get_slice("@", 2)
		var live_snap: Dictionary = model.class_snapshot()
		var live_refund := Dossier.gear_refund(live_snap, uid)
		var raw: String = catalog.materials.slots.get(item_slot, "iron")
		var live_quote: Dictionary = model.availability(action, id)
		if not bool(live_quote.get("ok", false)):
			_clear_salvage_confirm()
			status.show()
			UI.set_copy(status, String(live_quote.get("reason", "")))
			_dirty()
			return
		var inv: Dictionary = live_snap.get("five_class", {}).get("inventory", {})
		if selected != hero_id or not inv.has(uid):
			_clear_salvage_confirm()
			status.show()
			UI.set_copy(status, GameText.five_class("gear.salvage_stale"))
			_dirty()
			return
		var is_confirmed := confirm_action == action and confirm_id == id \
			and _confirm_salvage_hero == hero_id and _confirm_salvage_uid == uid \
			and _confirm_salvage_refund == live_refund
		if not is_confirmed:
			var was_stale := confirm_action == action and confirm_id == id and _confirm_salvage_refund != live_refund
			confirm_action = action
			confirm_id = id
			_confirm_salvage_hero = hero_id
			_confirm_salvage_uid = uid
			_confirm_salvage_refund = live_refund.duplicate()
			var refund_str := Dossier.refund_text(raw, live_refund)
			var item_name := Dossier.salvage_item_name(live_snap, catalog, uid, item_slot)
			status.show()
			if was_stale:
				var next_msg := GameText.five_class("gear.confirm_salvage_zero") % item_name if refund_str.is_empty() else GameText.five_class("gear.confirm_salvage") % [item_name, refund_str]
				UI.set_copy(status, CopyFormat.meta(GameText.five_class("gear.salvage_stale"), next_msg))
			elif refund_str.is_empty():
				UI.set_copy(status, GameText.five_class("gear.confirm_salvage_zero") % item_name)
			else:
				UI.set_copy(status, GameText.five_class("gear.confirm_salvage") % [item_name, refund_str])
			return
	_clear_salvage_confirm()
	var result:Dictionary=game.perform(action,id)
	if result.ok and action in ["five_craft", "five_gift", "five_style"]:
		var ui: Dictionary = _gear_ui.get(selected, {})
		ui.erase("basic_mode")
		ui.erase("editing")
		if action != "five_style" and result.has("uid"):
			Pages.Workshop.show_product(ui, id.get_slice("@", 1), str(result.uid))
	if result.ok and action in ["five_first", "five_buy", "five_direct", "five_hire"]:
		var target_id := String(result.get("member_id", id))
		if not target_id.is_empty() and model.state.five_class.members.has(target_id):
			if tab == 4: from_market = true
			selected = target_id
			tab = 0
			_reset_detail()
			title = GameText.five_class("nav.recruit_ok") % model.class_label(target_id)
	status.visible = not result.ok or action not in ["five_build", "five_decor", "five_gather", "five_exchange", "five_cancel_exchange", "five_tavern_lock", "five_mark", "five_craft", "five_gift", "five_remove", "five_wear", "five_style", "five_enhance", "five_lock"]
	UI.set_copy(status,title if result.ok else String(result.reason))
	_dirty()

func _choose(parent: Control, identifiers: Array,current: String,callback: Callable) -> void:
	var picker:=OptionButton.new()
	parent.add_child(picker)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.name = "MemberPicker"
	picker.custom_minimum_size = Vector2(116, 44)
	Dossier.style_button(picker)
	picker.accessibility_name = GameText.five_class("sheet.entry")
	for id in identifiers: picker.add_item(_member_caption(String(id), true))
	picker.select(maxi(0,identifiers.find(current)))
	UI.button_icon(picker, "member", 18)
	picker.item_selected.connect(func(i:int): callback.call(identifiers[i]))

func _select(id: String) -> void:
	_drop_route()
	if tab == 1 or section == "gear":
		var previous: Dictionary = _gear_ui.get(selected, {})
		var next := {"tab":previous.get("tab", "Equip"), "slot":previous.get("slot", "weapon")}
		if next.tab == "Warehouse":
			for key in ["item", "filters", "page", "open_filters", "list_scroll"]:
				if previous.has(key): next[key] = previous[key]
		_gear_entry = ""
		_gear_ui[id] = next
	section_trail.clear()
	selected=id
	_study_member = ""
	scroll.scroll_vertical = 0
	if _apt_member != id:
		_reset_apt_state(id)
	skill = "basic" if int(state.five_class.members[id].get("breaks", 0)) == 0 else "tech"
	status.hide()
	_clear_salvage_confirm()
	_render()

func _render(background := false) -> void:
	if pending and sheet.visible:
		var search := content.find_child("TavernSearch", true, false) as LineEdit
		if tab == 4 and search != null and search.has_focus():
			pending = false
			return
		for picker: OptionButton in content.find_children("*", "OptionButton", true, false):
			var popup := picker.get_popup()
			if popup.visible:
				pending = false
				if not popup.popup_hide.is_connected(_dirty): popup.popup_hide.connect(_dirty, CONNECT_ONE_SHOT)
				return
	var incremental := background and not _structural_refresh
	pending = false
	_structural_refresh = false
	if not sheet.visible: return
	var next: Dictionary = model.class_snapshot()
	var keep := incremental and Pages.can_reuse(self, next)
	state = next
	var balances := ["gold","wood","iron","hide","dust"]
	if tab in [2, 4] or (tab == 0 and section == "acquire"): balances = ["gold"]
	elif tab == 0 and section == "skills": balances = ["gold", "iron"]
	elif tab == 3 and camp_area in ["build", "supplies"]: balances = ["gold", "wood"]
	Pages.update_balances(purse, balances, state)
	if keep: return
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	_rebuild_roster_cache()
	if tab in [0, 1] and not state.roster.has(selected): selected = state.roster.keys()[0]
	var titles := ["nav.character", "nav.gear", "nav.acquire", "nav.camp", "nav.market"]
	var heading := GameText.five_class(titles[tab])
	purse.visible = tab in [1, 3] or (tab == 4 and market_area == "hire") or section in ["acquire", "gear", "skills"]
	if tab == 1:
		var place := Pages.gear_place(self)
		heading = GameText.five_class("nav.warehouse" if place == "bag" else "nav.gear")
		if place == "bag": purse.hide()
	if tab == 4 and market_area == "manage": heading = GameText.five_class("nav.mgmt")
	UI.set_copy(page_heading, heading)
	var return_name := Glossary.page_name(origin)
	if origin == "camp" and not String(host.pages.camp.active_drawer).is_empty():
		return_name = Glossary.camp_hall_name(host.pages.camp.active_drawer)
	if _from_handbook: return_name = GameText.settings_ui("handbook.title")
	if not trail.is_empty(): return_name = trail.back().caption
	if from_market: return_name = GameText.five_class("nav.mgmt" if market_area == "manage" else "sheet.market")
	if tab == 0 and not section_trail.is_empty(): return_name = GameText.five_class(Dossier.AREA_LABELS[section_trail.back()])
	_page_return = GameText.five_class("nav.return") % return_name
	GameWindowShell.set_return_caption(host, _page_return)
	match tab:
		0: _character(selected, true)
		1:
			if Pages.gear_place(self) == "bag":
				var bar := HBoxContainer.new()
				content.add_child(bar)
				UI.set_spacing(bar, 10)
				Dossier.label(bar, GameText.gear_workshop("preview_for"), &"caption", 16, Dossier.PINE)
				_choose(bar, state.roster.keys(), selected, _select)
				_gear(content)
			else:
				var page := Dossier.new()
				page.build(content, selected, model.class_recruit_profile(selected), catalog, model, host.character_library, true, true, _member_tag(selected))
				page.picker_row.hide()
				_choose(page.member_row, state.roster.keys(), selected, _select)
				_gear(page.right)
		2: _character(recruit_id, false)
		3: _camp()
		4: _market(content)
	content_rebuilt.emit()


func _drop_route() -> void:
	_candidate_career.clear()
	var editor: Dictionary = _career_ui.get(selected, {}).get("career_editor", {})
	if not str(editor.get("branch", "")).is_empty():
		editor.branch = ""
		editor.tree = editor.get("origin_slot", "basic")
		editor.inspect = ""
		editor.request = {}
		editor.plan = {}
		editor.erase("notice")
	if editor.has("route"):
		for key: String in ["route", "slot", "notice"]: editor.erase(key)
		if editor.get("request", {}).get("action") == "career":
			editor.request = {}
			editor.plan = {}
	if section == "talents": editor.erase("focus_talent")


func _reset_detail() -> void:
	if tab == 4 and sheet.visible: _market_scroll = scroll.scroll_vertical
	_drop_route()
	section_trail.clear()
	_apt_confirm = ""
	offer_id = ""
	tavern_confirm = ""
	section = "level"
	skill = "tech"
	_clear_salvage_confirm()
	status.hide()


func _go_to(value: String) -> void:
	if value == section: return
	if section == "skills" and value == "level" and not section_trail.is_empty() and section_trail.back() == "level":
		_back()
		return
	section_trail.append(section)
	_section(value, true, value == "quality")


func _section(value: String, following_link := false, preview_promotion := false) -> void:
	if value == section:
		return
	_drop_route()
	if not following_link: section_trail.clear()
	_apt_confirm = ""
	tavern_confirm = ""
	section = value
	if value == "gear": _gear_entry = "Equip"
	if value == "skills" and tab == 0 and skill == "tech" and int(state.five_class.members[selected].get("breaks", 0)) == 0:
		skill = "basic"
	scroll.scroll_vertical = 0
	_clear_salvage_confirm()
	status.hide()
	if preview_promotion:
		var revision := int(state.five_class.members[selected].get("aptitude_revision", 0))
		var quote := _apt_quote(selected, "promotion", [], revision)
		if quote.ok:
			_open_apt_confirm(selected, "promotion", revision, 0, quote)
			return
	_render()
	var button := content.find_child("Section_" + value, true, false) as Button
	if button and not button.disabled: button.grab_focus()


## Keep the selected card and its quote when drilling into skills from the overview.
func _inspect_form() -> void:
	if tab != 0 or section != "level": return
	section_trail.append(section)
	section = "skills"
	skill = "tech" if int(state.five_class.members[selected].get("breaks", 0)) > 0 else "basic"
	scroll.scroll_vertical = 0
	status.hide()
	_render()


func _skill(value: String) -> void:
	skill = value
	_clear_salvage_confirm()
	status.hide()
	_render()
	var button := content.find_child("Skill_" + value, true, false) as Button
	if button and not button.disabled: button.grab_focus()


func _character(id: String, owned: bool) -> void:
	var page := Dossier.new()
	var profile: Dictionary = model.class_recruit_profile(id) if owned else model.class_candidate_profile(id)
	if not owned and not offer_id.is_empty():
		profile = model.class_offer_profile(id, offer_id)
		if profile.is_empty():
			_text(content, GameText.five_class("tavern.stale"))
			return
	var template_key := _template_id(id, profile)
	page.build(content, id, profile, catalog, model, host.character_library, owned, section == "gear", _member_tag(id) if owned else "")
	page.sections(section, owned, _section)
	if owned:
		_choose(page.member_row, state.roster.keys(), id, _select)
	var feature: String = {"gear":"equip", "squad":"formation", "quality":"promote"}.get(section, "")
	if not BeginnerGuide.allowed(model.state, feature):
		_text(page.right, GameText.five_class("guide.locked"))
		return
	match section:
		"level":
			UI.set_spacing(page.right, 8)
			Pages.show_stats(self, page, id, profile)
			if BeginnerGuide.allowed(model.state,"level"): _growth(page, id, profile)
			Dossier.Growth.milestones(page.right, int(profile.breaks), int(profile.level), bool(profile.get("branch_passive", false)))
			Pages.career_editor(self, page, id, true)
			Pages.next_action(self, page, profile)
		"quality":
			page.quality_path(int(profile.get("quality", 0)), catalog.aptitude_caps)
			page.aptitude(profile)
			_aptitude_controls(page, id)
		"skills": Pages.skills(self, page, profile, id, template_key, owned)
		"talents": Pages.career_editor(self, page, id)
		"squad": Pages.squad(self, page.right, id, profile)
		"gear": _gear(page.right)
		"acquire":
			page.stats(profile, {})
			if not offer_id.is_empty(): page.aptitude(profile)
			var owned_count := int(_job_counts.get(profile.job, 0))
			if owned_count > 0:
				_text(page.right, GameText.five_class("market.owned_summary") % owned_count)
			if state.roster.size() >= _roster_limit():
				_text(page.right, GameText.five_class("market.roster_full"))
			var bar := page.actions()
			if not offer_id.is_empty():
				_act(bar, GameText.five_class("nav.buy"), "five_hire", offer_id)
				return
			var f: Dictionary = state.five_class
			var first: Dictionary = model.availability("five_first", template_key)
			if not f.first_used and template_key in catalog.roles and first.get("code","") in ["", "five.resources"]:
				_act(bar, GameText.five_class("nav.eligible_first"), "five_first", template_key)
			if not from_market: _button(bar, GameText.five_class("sheet.market"), _push_facility.bind("market"))


func _growth(page: Dossier, id: String, profile: Dictionary) -> void:
	var level := int(profile.level)
	var max_level: int = int(catalog.xp.size()) + 1
	var team := _experience_team(id)
	var breaks := int(profile.get("breaks", 0))
	var break_levels: Array = catalog.get("breakthrough", {}).get("levels", [20, 40, 60, 80])
	var personal_cap: int = max_level if breaks >= break_levels.size() else int(break_levels[breaks])
	var fire_caps: Array = catalog.get("camp_progression", {}).get("hero_level_cap", [])
	var camp_level := clampi(int(state.get("camp", 1)), 1, maxi(1, fire_caps.size()))
	var camp_cap: int = max_level if fire_caps.is_empty() else int(fire_caps[camp_level - 1])
	var profile_cap := int(profile.get("level_cap", mini(personal_cap, camp_cap)))
	var maxed: bool = level >= max_level
	var camp_gated: bool = not maxed and level >= camp_cap
	var needs_break: bool = not maxed and not camp_gated and (level >= personal_cap or level >= profile_cap)
	var heading: String
	var hint: String
	var growth_state := "gaining"
	var break_fire_blocked := false
	if maxed:
		growth_state = "max"
		heading = GameText.five_class("nav.cap")
		hint = ""
	elif camp_gated:
		growth_state = "camp_gate"
		var req_fire := camp_level + 1
		for i in range(camp_level, fire_caps.size()):
			if int(fire_caps[i]) > level:
				req_fire = i + 1
				break
		heading = GameText.five_class("nav.level_camp") % CopyFormat.level(req_fire)
		hint = GameText.five_class("nav.level_camp_body") % [CopyFormat.level(camp_cap), CopyFormat.level(req_fire)]
	elif needs_break:
		var target_cap := mini(personal_cap + 20, max_level)
		var break_offer: Dictionary = model.availability("five_break", id)
		break_fire_blocked = String(break_offer.get("code", "")) == "five.fire"
		if break_fire_blocked:
			growth_state = "camp_gate"
			heading = GameText.five_class("nav.break_camp_title") % CopyFormat.level(target_cap)
			hint = GameText.five_class("nav.break_camp_body") % String(break_offer.reason)
		else:
			growth_state = "break"
			heading = GameText.five_class("nav.break_title") % CopyFormat.level(target_cap)
			hint = ""
	else:
		var idle: Dictionary = model.class_idle_assignment(id)
		var remaining := maxi(0, int(catalog.xp[level - 1]) - int(profile.xp))
		heading = GameText.five_class("nav.next_xp") % remaining
		hint = GameText.five_class("nav.in_party") % Glossary.team_name(team) if team >= 0 else GameText.five_class("nav.reserve")
		if not idle.is_empty():
			team = idle.team
			hint = GameText.five_class("nav.active_idle") % [Glossary.team_name(team), idle.stage, idle.xp]
	var panel := Dossier.paper(page.right, UI.PAPER_RAISED, 14, 8)
	var info := VBoxContainer.new()
	UI.set_spacing(info, 6)
	panel.add_child(info)
	var source_row := HBoxContainer.new()
	info.add_child(source_row)
	UI.set_spacing(source_row, 12)
	var goal := Dossier.label(source_row, heading, &"heading", 18, UI.INK)
	goal.name = "LevelGoal"
	goal.set_meta("growth_state", growth_state)
	goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hint_label := Dossier.label(source_row, hint, &"body", 14, UI.MUTED)
	hint_label.name = "LevelHint"
	hint_label.visible = not hint.is_empty()
	if maxed: return
	if growth_state == "gaining":
		if team < 0:
			Dossier.secondary(_button(source_row, GameText.five_class("nav.arrange"), _go_to.bind("squad")))
		else:
			var depart := _button(source_row, GameText.five_class("nav.expedition") % Glossary.team_name(team), _view_team.bind(team))
			depart.name = "ExperienceExpedition"
			Dossier.secondary(depart)
		_study_panel(page, id, profile, level, profile_cap)
		return
	if int(profile.xp) > 0:
		Dossier.label(source_row, GameText.five_class("nav.xp_stored") % int(profile.xp), &"caption", 14, UI.MUTED).name = "StoredXp"
		if needs_break and not break_fire_blocked:
			var break_offer: Dictionary = model.availability("five_break", id)
			var after_level := _break_after_level(level, int(profile.xp), mini(personal_cap + 20, camp_cap), break_offer)
			var after_text := GameText.five_class("study.break_after") % CopyFormat.level(after_level) if after_level > level else GameText.five_class("study.break_keep") % int(profile.xp)
			Dossier.label(source_row, after_text, &"section", 15, UI.GREEN).name = "BreakAfterLevel"
	var bar := _row(info)
	if camp_gated or break_fire_blocked:
		_button(bar, GameText.five_class("nav.open_camp"), _push_facility.bind("camp")).name = "OpenCampButton"
	elif needs_break:
		var button := _act(bar, GameText.five_class("panel.member.9"), "five_break", id)
		if button.disabled:
			var offer: Dictionary = button.get_meta("growth_offer")
			if offer.has("stone") and state.five_class.drops.stones.get(offer.stone, 0) == 0:
				_button(bar, GameText.five_class("drop.open"), _push_facility.bind("idle"))


func _experience_team(id: String) -> int:
	if id in state.party: return 0
	if id in state.party_b: return 1
	return -1


func _study_quote(id: String, requested_target: int) -> Dictionary:
	var offer: Dictionary = model.availability("five_study", "%s@%d" % [id, requested_target])
	if offer.get("ok", false) and offer.get("study") is Dictionary:
		return offer.study
	return {"ok":false, "code":String(offer.get("code", "unavailable")).trim_prefix("five.")}


func _study_reason(code: String) -> String:
	match code:
		"balance": return GameText.five_class("study.reason.balance")
		"stored": return GameText.five_class("study.reason.stored")
		"level": return GameText.five_class("study.reason.level")
		"busy": return GameText.five_class("study.reason.busy")
		_: return GameText.five_class("study.reason.unavailable")


func _break_after_level(level: int, stored_xp: int, new_cap: int, break_offer: Dictionary) -> int:
	if break_offer.has("after_level"):
		return int(break_offer.after_level)
	var simulated := level
	var left := stored_xp
	var xp_table: Array = catalog.get("xp", [])
	while simulated < new_cap and simulated - 1 < xp_table.size():
		var need := int(xp_table[simulated - 1])
		if left < need:
			break
		left -= need
		simulated += 1
	return simulated


func _study_panel(page: Dossier, id: String, profile: Dictionary, level: int, profile_cap: int) -> void:
	var f: Dictionary = state.get("five_class", {})
	var d: Dictionary = f.get("members", {}).get(id, {})
	var handbooks := int(f.get("handbooks", 0))
	var invested := int(d.get("handbooks_spent", 0))
	var panel := Dossier.paper(page.right, Dossier.CREAM, 14, 8)
	panel.name = "StudyPanel"
	var stack := VBoxContainer.new()
	UI.set_spacing(stack, 5)
	panel.add_child(stack)
	var meta_row := HBoxContainer.new()
	stack.add_child(meta_row)
	UI.set_spacing(meta_row, 12)
	meta_row.add_child(UI.icon_rect("controls/book", 20))
	Dossier.label(meta_row, GameText.five_class("study.handbooks") % handbooks, &"section", 16, UI.INK).name = "StudyHandbooks"
	var invested_label := Dossier.label(meta_row, GameText.five_class("study.invested") % invested, &"caption", 13, UI.MUTED)
	invested_label.name = "StudyInvested"
	invested_label.visible = invested > 0
	var limit := Dossier.label(meta_row, GameText.five_class("study.caps") % CopyFormat.level(profile_cap), &"caption", 14, UI.MUTED)
	limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	limit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	limit.name = "StudyCaps"
	if _study_member != id:
		_study_member = id
		_study_target = mini(level + 1, profile_cap)
	_study_target = clampi(_study_target, level + 1, profile_cap)
	Pages.study(self, stack, page, id, profile, profile_cap)


func _perform_study(preview_uid: String, requested: int, preview_target: int, _title: String, preview: Dictionary) -> void:
	if selected != preview_uid:
		status.show()
		UI.set_copy(status, GameText.five_class("study.stale"))
		_render()
		return
	var live_quote := _study_quote(preview_uid, requested)
	if not live_quote.ok or int(live_quote.target) != preview_target \
			or live_quote.level != preview.get("level") or live_quote.cost != preview.get("cost"):
		status.show()
		UI.set_copy(status, GameText.five_class("study.stale") if bool(live_quote.get("ok", false)) else _study_reason(String(live_quote.get("code", "unavailable"))))
		_render()
		return
	var result: Dictionary = game.perform("five_study", "%s@%d" % [preview_uid, preview_target])
	status.show()
	var success := GameText.five_class("study.success") % [_member_name(preview_uid), CopyFormat.level(preview_target), int(live_quote.cost)]
	UI.set_copy(status, success if bool(result.get("ok", false)) else String(result.get("reason", GameText.five_class("study.reason.unavailable"))))
	_dirty()


func _view_team(team: int) -> void:
	close()
	host._open_expedition_team_from_dock(team)


func _slot(value: String) -> void:
	slot = value
	var ui: Dictionary = _gear_ui.get(selected, {})
	ui.merge({"slot":value, "template":value, "page":0, "item":""}, true)
	ui.erase("basic_mode")
	ui.erase("recent")
	ui.erase("list_scroll")
	_clear_salvage_confirm()
	status.hide()
	_render()
	var button := content.find_child("GearSlot_" + value, true, false) as Button
	if button: button.grab_focus()

func _styles(job: String, item_slot := "") -> Array:
	var kind := slot if item_slot.is_empty() else item_slot
	if kind=="weapon": return catalog.roles[job].weapons
	return [GameText.five_class("panel.styles.1"),GameText.five_class("panel.styles.2"),GameText.five_class("panel.styles.3")] if kind=="armor" else [GameText.five_class("panel.styles.4"),GameText.five_class("panel.styles.5"),GameText.five_class("panel.styles.6")]

func _gear(parent: Control) -> void:
	Pages.gear(self, parent)


func _operations(parent: Control, keys: Array, labels: Dictionary, current: String, callback: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, 6)
	for key: String in keys:
		var button := Dossier.tab(row, GameText.five_class(labels[key]), current == key, callback.bind(key))
		button.name = "Activity_" + key
		var symbols := {"build":"upgrade", "stock":"bag", "idle":"map", "supplies":"ema", "hire":"recruit", "manage":"party"}
		if symbols.has(key): Dossier.tab_icon(button, symbols[key], 20, key == current)


func _camp_area(value: String) -> void:
	camp_area = value
	scroll.scroll_vertical = 0
	_clear_salvage_confirm()
	status.hide()
	_render()


func _market_column(parent: Control, heading: String) -> VBoxContainer:
	var paper := Dossier.paper(parent, UI.PAPER_RAISED, 16, 13)
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	paper.add_child(column)
	UI.set_spacing(column, 8)
	Dossier.label(column, heading, &"heading", 20, UI.INK)
	return column


func _candidate(parent: Control, id: String, action: String) -> Button:
	var row := Dossier.line(parent, 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var owned_count := int(_job_counts.get(model.class_candidate_profile(id).job, 0))
	var form: Dictionary = model.class_appearance(id, {})
	var caption := CopyFormat.meta(form.name, catalog.heroes[id].role)
	if owned_count > 0:
		caption = CopyFormat.meta(caption, GameText.five_class("market.owned_count") % owned_count)
	var inspect := _button(row, caption, _open_candidate.bind(id))
	inspect.icon = Dossier.character_texture(host.character_library, form.visual)
	inspect.expand_icon = true
	inspect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	inspect.custom_minimum_size.x = 64
	inspect.custom_minimum_size.y = 54
	inspect.name = "Inspect_" + id
	inspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var claim := _short_action(row, GameText.five_class("nav.buy"), action, id)
	if claim.disabled: claim.hide()
	return claim


func _market(parent: Control) -> void:
	preload("res://scripts/views/residence/tavern_panel.gd").render(self, parent)


var exchange_bar: ProgressBar
var exchange_label: Label
var exchange_caption := ""

func _process(_delta: float) -> void:
	if not is_instance_valid(exchange_label) or not exchange_label.is_visible_in_tree(): return
	var f: Dictionary = model.state.get("five_class", {})
	var queue: Array = f.get("exchange_queue", [])
	if queue.is_empty():
		exchange_bar.hide()
		exchange_label.hide()
		return
	var progress := float(f.get("exchange_progress", 0))
	exchange_bar.value = progress * 100.0
	var pair: Array = queue[0]
	var rate: Array = catalog.materials.exchange[pair[0]][pair[1]]
	var remaining := ceili((1.0 - float(f.get("exchange_progress", 0))) * int(state.get("exchange_seconds", 1)))
	var trade := GameText.five_class("material.trade") % [CopyFormat.resource_item(pair[0], int(rate[0])), CopyFormat.resource_item(pair[1], int(rate[1]))]
	var caption := GameText.five_class("material.blocked")
	if remaining > 0:
		var total := ceili((queue.size() - progress) * int(state.exchange_seconds))
		caption = GameText.five_class("camp.order") % [trade, queue.size(), total]
		caption += "　" + GameText.five_class("camp.active_order") % floori(progress * 100.0)
	if caption != exchange_caption:
		exchange_caption = caption
		UI.set_copy(exchange_label, caption)

func _building_effect(key: String, level: int) -> String:
	var p: Dictionary = catalog.camp_progression
	var args := []
	match key:
		"fire": args = [p.wood_bonus_pct[level-1], p.gather_bonus_pct[level-1]]
		"tavern": return GameText.five_class("camp.stats.tavern")
		"training": args = [CopyFormat.level(level), level * 5]
		"forge": return GameText.five_class("camp.stats.forge")
	var effect_key := "camp.stats.%s" % key
	return GameText.five_class(effect_key) % args

func _camp() -> void:
	if camp_area == "training": camp_area = "build"
	_operations(content, ["build","stock","idle","supplies"],
		{"build":"nav.build","stock":"nav.stock","idle":"nav.idle","supplies":"nav.supplies"}, camp_area, _camp_area)
	match camp_area:
		"idle": Pages.drop_panel(self, content)
		"stock":
			var field := Dossier.column(content, 11)
			field.size_flags_vertical = Control.SIZE_EXPAND_FILL
			Pages.camp_stock(self, field)
		"build": Pages.camp_build(self, content)
		"supplies": Pages.camp_decor(self, content)


func _plain_rates(value: String) -> String:
	return value.replace("%A",GameText.five_class("panel.skills.6")).replace("%H",GameText.five_class("panel.skills.7"))


func _reset_apt_state(id: String) -> void:
	_apt_member = id
	_apt_locks.assign(_session_locks.get(id, []))
	_apt_confirm = ""
	_apt_confirm_quote = {}
	_apt_confirm_uid = ""
	_apt_confirm_mask = 0
	_apt_confirm_rev = -1


static func _apt_locks_to_mask(locks: Array) -> int:
	var mask := 0
	if "hp" in locks: mask |= 1
	if "atk" in locks: mask |= 2
	if "def" in locks: mask |= 4
	return mask


static func _apt_mask_to_locks(mask: int) -> Array[String]:
	var result: Array[String] = []
	if (mask & 1) != 0: result.append("hp")
	if (mask & 2) != 0: result.append("atk")
	if (mask & 4) != 0: result.append("def")
	return result


func _apt_quote(uid: String, operation: String, locks: Array, revision: int) -> Dictionary:
	var arg := "%s@%s@%d@%d" % [uid, operation, revision, _apt_locks_to_mask(locks)]
	var offer: Dictionary = model.availability("five_aptitude", arg)
	if offer.get("aptitude") is Dictionary:
		return offer.aptitude
	return {"ok":false, "code":String(offer.get("code", "stale")).trim_prefix("five.")}


func _apt_error_text(code: String) -> String:
	if code == "busy":
		return GameText.five_class("action.resolve.3")
	if code == "submitting":
		return GameText.five_class("aptitude.reason.busy")
	if code == "stale":
		return GameText.five_class("aptitude.stale")
	var key := "aptitude.error." + code
	var text := GameText.five_class(key)
	return text if not text.is_empty() else GameText.five_class("aptitude.stale")


func _apt_lock_names(locks: Array) -> String:
	if locks.is_empty():
		return GameText.five_class("aptitude.lock_none")
	var names := PackedStringArray()
	for key: String in APT_KEYS:
		if key in locks:
			names.append(GameText.five_class(APT_LABELS[key]))
	return GameText.five_class("aptitude.lock_names") % CopyFormat.join_meta(names)


func _aptitude_controls(page: Dossier, id: String) -> void:
	var f: Dictionary = state.get("five_class", {})
	var d: Dictionary = f.get("members", {}).get(id, {})
	if d.is_empty() or page.aptitude_block == null or page.aptitude_header == null:
		return
	if _apt_member != id:
		_reset_apt_state(id)
	var quality := int(d.get("quality", 0))
	var cap := int(catalog.aptitude_caps[quality])
	var revision := int(d.get("aptitude_revision", 0))
	var tickets := int(f.get("aptitude_tickets", 0))
	var stones := int(f.get("promotion_stones", 0))
	var pending_raw: Variant = d.get("aptitude_pending", {})
	var has_pending := pending_raw is Dictionary and not (pending_raw as Dictionary).is_empty()
	if has_pending:
		if _apt_confirm != "retry": _apt_confirm = ""
		page.aptitude_row.hide()
		page.aptitude_header.hide()
		var pend: Dictionary = pending_raw
		var kind := String(pend.get("kind", "manual"))
		var cand: Dictionary = pend.get("candidate", {})
		var cur: Dictionary = d.get("aptitude", {})
		var p_locks: Array = pend.get("locks", [])
		var old_cap := int(catalog.aptitude_caps[maxi(0, quality - 1)]) if kind == "promotion" else cap
		var keep_q := _apt_quote(id, "keep", [], revision)
		var accept_q := _apt_quote(id, "accept", [], revision)
		var keep_ok := not _apt_busy and bool(keep_q.get("ok", false))
		var accept_ok := not _apt_busy and bool(accept_q.get("ok", false))
		var p_reason := ""
		if _apt_busy:
			p_reason = _apt_error_text("submitting")
		elif not bool(keep_q.get("ok", false)):
			p_reason = _apt_error_text(String(keep_q.get("code", "stale")))
		Dossier.aptitude_pending_card(
			page.aptitude_block, kind, old_cap, cap, cur, cand, p_locks,
			_submit_aptitude.bind(id, "keep", revision, 0, keep_q),
			_submit_aptitude.bind(id, "accept", revision, 0, accept_q),
			keep_ok, accept_ok, p_reason, Dossier.retry_controls.bind(self, id, revision, p_locks))
		return
	var manual_q := _apt_quote(id, "manual", _apt_locks, revision)
	var promo_q := _apt_quote(id, "promotion", [], revision)
	var deployed: bool = manual_q.code == "busy"
	var panel := Dossier.paper(page.aptitude_block, UI.PAPER_RAISED, 18, 16)
	panel.name = "AptitudeManagePanel"
	page.aptitude_block.move_child(panel, 0)
	var stack := VBoxContainer.new()
	UI.set_spacing(stack, 6)
	panel.add_child(stack)
	if _apt_confirm == "promotion":
		_render_apt_confirm(stack, id, promo_q)
	else:
		var promo_row := HBoxContainer.new()
		stack.add_child(promo_row)
		UI.set_spacing(promo_row, 12)
		var caption := GameText.five_class("aptitude.promote_btn")
		var detail := ""
		if promo_q.has("stones"):
			var next_tier := GameText.five_class(APT_TIER_KEYS[int(promo_q.quality)])
			caption = GameText.five_class("quality.promote") % next_tier
			detail = GameText.five_class("aptitude.promote_cost") % [cap, int(promo_q.cap), stones, int(promo_q.stones)]
		elif promo_q.code == "max_quality":
			detail = GameText.five_class("aptitude.error.max_quality")
		var cost := Dossier.label(promo_row, detail, &"section", 16, UI.INK)
		cost.name = "AptitudePromoteCost"
		cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var promo_btn := _button(promo_row, caption, _open_apt_confirm.bind(id, "promotion", revision, 0, promo_q))
		promo_btn.name = "AptitudePromoteButton"
		promo_btn.custom_minimum_size = Vector2(148, 38)
		if promo_q.ok: UI.style_seal_button(promo_btn)
		promo_btn.disabled = _apt_busy or not _apt_confirm.is_empty() or not bool(promo_q.get("ok", false))
		promo_btn.visible = promo_q.code != "max_quality"
		if promo_btn.disabled and promo_btn.visible and _apt_confirm.is_empty():
			var p_code := "submitting" if _apt_busy else String(promo_q.get("code", "stale"))
			Pages.shortfall(self, stack, "promotion_stones", p_code, _apt_error_text(p_code), maxi(0, int(promo_q.get("stones", 0)) - stones))
	var header := page.aptitude_header
	UI.set_spacing(header, 10)
	Dossier.label(header, GameText.five_class("aptitude.lock_count") % _apt_locks.size(), &"caption", 13, UI.MUTED).name = "AptitudeLockCount"
	for key: String in APT_KEYS:
		var locked := key in _apt_locks
		var title := GameText.five_class("aptitude.unlock" if locked else "aptitude.lock_hint")
		var lock_btn := Dossier.choice(page.aptitude_tiles[key], title, locked, _toggle_apt_lock.bind(id, key))
		Dossier.style_lock(lock_btn, locked)
		lock_btn.name = "AptitudeLock_" + key
		lock_btn.accessibility_name = CopyFormat.meta(GameText.five_class(APT_LABELS[key]), title)
		lock_btn.disabled = deployed or _apt_busy or not _apt_confirm.is_empty() or (not locked and _apt_locks.size() >= int(catalog.aptitude_max_locks))
		var tile := (page.aptitude_tiles[key] as Control).get_parent() as PanelContainer
		if locked: UI.set_panel_style(tile, Dossier.surface(Dossier.SAGE, 14, 13))
		if not lock_btn.disabled:
			Dossier.clickable(tile, _toggle_apt_lock.bind(id, key), lock_btn.accessibility_name)
	var washing := Dossier.paper(page.aptitude_block, Dossier.CREAM, 18, 16)
	var wash := VBoxContainer.new()
	washing.add_child(wash)
	UI.set_spacing(wash, 6)
	if _apt_confirm == "manual":
		_render_apt_confirm(wash, id, manual_q)
		return
	var manual_row := HBoxContainer.new()
	wash.add_child(manual_row)
	UI.set_spacing(manual_row, 12)
	var balance := Dossier.label(manual_row, GameText.five_class("aptitude.balance") % tickets, &"section", 15, UI.INK)
	balance.name = "AptitudeBalance"
	balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if manual_q.has("tickets"):
		Dossier.label(manual_row, GameText.five_class("aptitude.manual_cost") % int(manual_q.tickets), &"section", 15, UI.MUTED).name = "AptitudeManualCost"
	var mask := _apt_locks_to_mask(_apt_locks)
	var manual_btn := _button(manual_row, GameText.five_class("aptitude.manual_btn"), _open_apt_confirm.bind(id, "manual", revision, mask, manual_q))
	manual_btn.name = "AptitudeManualButton"
	Dossier.secondary(manual_btn)
	manual_btn.custom_minimum_size = Vector2(148, 38)
	manual_btn.disabled = _apt_busy or not _apt_confirm.is_empty() or not bool(manual_q.get("ok", false))
	if manual_btn.disabled and _apt_confirm.is_empty() and not deployed:
		var m_code := "submitting" if _apt_busy else String(manual_q.get("code", "stale"))
		Pages.shortfall(self, wash, "aptitude_tickets", m_code, _apt_error_text(m_code), maxi(0, int(manual_q.get("tickets", 0)) - tickets))


func _toggle_apt_lock(id: String, key: String) -> void:
	if _apt_member != id:
		_reset_apt_state(id)
	if key in _apt_locks:
		_apt_locks.erase(key)
	elif _apt_locks.size() < int(catalog.aptitude_max_locks):
		_apt_locks.append(key)
	_session_locks[id] = _apt_locks.duplicate()
	_apt_confirm = ""
	_render()


func _open_apt_confirm(id: String, operation: String, revision: int, mask: int, quote: Dictionary) -> void:
	if _apt_busy or not bool(quote.get("ok", false)):
		return
	if operation in ["manual", "retry"] and not host.pages.settings.confirm_aptitude_reroll.button_pressed:
		_submit_aptitude(id, operation, revision, mask, quote)
		return
	_apt_member = id
	_apt_confirm = operation
	_apt_confirm_uid = id
	_apt_confirm_rev = revision
	_apt_confirm_mask = mask
	_apt_confirm_quote = quote.duplicate(true)
	_render()


func _render_apt_confirm(parent: Control, id: String, current: Dictionary) -> void:
	if _apt_confirm_uid != id:
		_apt_confirm = ""
		return
	var box := Dossier.paper(parent, UI.PAPER_WARM, 12, 8)
	box.name = "AptitudeConfirmPanel"
	var lines := VBoxContainer.new()
	UI.set_spacing(lines, 5)
	box.add_child(lines)
	var is_promo := _apt_confirm == "promotion"
	var body_text := ""
	if is_promo:
		var next_tier := GameText.five_class(APT_TIER_KEYS[int(_apt_confirm_quote.quality)])
		var next_cap := int(_apt_confirm_quote.cap)
		body_text = GameText.five_class("aptitude.promote_confirm_body") % [int(_apt_confirm_quote.get("stones", 0)), next_tier, next_cap]
	else:
		var locks := _apt_mask_to_locks(_apt_confirm_mask)
		body_text = GameText.five_class("aptitude.manual_confirm_body") % [int(_apt_confirm_quote.get("tickets", 0)), _apt_lock_names(locks)]
	Dossier.label(lines, body_text, &"caption", 13, UI.INK, true).name = "AptitudeConfirmBody"
	var btn_row := _row(lines)
	var yes_key := "aptitude.promote_confirm_yes" if is_promo else "aptitude.manual_confirm_yes"
	var yes_btn := _button(btn_row, GameText.five_class(yes_key), _submit_aptitude.bind(
		_apt_confirm_uid, _apt_confirm, _apt_confirm_rev, _apt_confirm_mask, _apt_confirm_quote))
	yes_btn.name = "AptitudeConfirmYes"
	yes_btn.disabled = _apt_busy or not current.ok or current != _apt_confirm_quote
	if not yes_btn.disabled:
		UI.style_seal_button(yes_btn)
	if not is_promo:
		var skip_btn := _button(btn_row, GameText.five_class("aptitude.manual_skip"), _submit_aptitude.bind(
			_apt_confirm_uid, _apt_confirm, _apt_confirm_rev, _apt_confirm_mask, _apt_confirm_quote, true))
		skip_btn.name = "AptitudeConfirmSkip"
		skip_btn.disabled = yes_btn.disabled
	var cancel_btn := _button(btn_row, GameText.five_class("aptitude.cancel"), func() -> void:
		_apt_confirm = ""
		_render())
	cancel_btn.name = "AptitudeConfirmCancel"


func _submit_aptitude(preview_uid: String, operation: String, preview_revision: int, preview_mask: int, preview_quote: Dictionary, skip_next := false) -> void:
	if _apt_busy:
		return
	if selected != preview_uid:
		_apt_confirm = ""
		status.show()
		UI.set_copy(status, GameText.five_class("aptitude.stale"))
		_render()
		return
	var locks := _apt_mask_to_locks(preview_mask)
	var live_q := _apt_quote(preview_uid, operation, locks, preview_revision)
	if not bool(live_q.get("ok", false)) \
			or int(live_q.get("revision", -1)) != preview_revision \
			or int(live_q.get("tickets", -1)) != int(preview_quote.get("tickets", -2)) \
			or int(live_q.get("stones", -1)) != int(preview_quote.get("stones", -2)) \
			or int(live_q.get("quality", -1)) != int(preview_quote.get("quality", -2)) \
			or int(live_q.get("cap", -1)) != int(preview_quote.get("cap", -2)):
		_apt_confirm = ""
		status.show()
		var fail_code := String(live_q.get("code", "stale"))
		UI.set_copy(status, _apt_error_text("stale" if bool(live_q.get("ok", false)) else fail_code))
		_render()
		return
	_apt_busy = true
	var param := "%s@%s@%d@%d" % [preview_uid, operation, preview_revision, preview_mask]
	var result: Dictionary = game.perform("five_aptitude", param)
	_apt_busy = false
	_apt_confirm = ""
	if bool(result.get("ok", false)):
		if operation in ["manual", "retry"] and skip_next:
			host.pages.settings.confirm_aptitude_reroll.button_pressed = false
		status.visible = operation in ["keep", "accept"]
		if status.visible:
			UI.set_copy(status, GameText.five_class(String(APT_DONE_KEYS.get(operation, "aptitude.stale"))))
			if section == "quality" and not section_trail.is_empty() and model.state.five_class.members[preview_uid].aptitude_pending.is_empty():
				_section(section_trail.pop_back(), true)
				return
	else:
		status.show()
		var err_sub: Dictionary = result.get("aptitude", {}) if result.get("aptitude") is Dictionary else {}
		var err_code := String(err_sub.get("code", ""))
		var msg := _apt_error_text(err_code) if not err_code.is_empty() else String(result.get("reason", GameText.five_class("aptitude.stale")))
		UI.set_copy(status, msg)
	_dirty()


func open_guide(feature: String) -> void:
	if feature in ["campfire", "recruit"]:
		_open_facility("camp" if feature == "campfire" else "market")
		return
	_reset_detail()
	from_market = false
	tab = 0
	selected = "rogue" if model.state.five_class.members.has("rogue") else model.state.roster[0].id
	var skill_lessons := {"talent":"basic", "break1":"tech", "break2":"passive", "break3":"ult", "break4":"basic"}
	if skill_lessons.has(feature):
		Pages.prepare_skill_lesson(self, skill_lessons[feature], feature == "talent")
	if feature in ["equip", "enhance"]: Pages.prepare_gear_lesson(self, feature)
	_reset_apt_state(selected)
	section = "talents" if skill_lessons.has(feature) else ("gear" if feature in ["equip", "enhance"] else ("quality" if feature == "promote" else "level"))
	open()
