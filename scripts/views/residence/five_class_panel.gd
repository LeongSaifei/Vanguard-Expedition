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
var _gear_mode := ""
var section := "level"
var skill := "tech"
var camp_area := "build"
var origin := "roster"
var tavern_confirm := ""
var from_market := false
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
var purse := Label.new()
var selected := "rogue"
var tab := 0
var pending := false
var _structural_refresh := false
var gift_index := 0
var decor_state := []
var routes_enabled := false
var _member_indices := {}
var _template_counts := {}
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
var _apt_open := false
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
	header.add_child(page_heading)
	UI.Typography.apply(page_heading, &"heading", 24)
	page_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(purse)
	UI.Typography.apply(purse, &"caption", 14)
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
	_sync_session()

func _sync_session() -> void:
	close()
	_gear_mode = ""
	_gear_ui.clear()
	_career_ui.clear()
	_session_locks.clear()
	_reset_apt_state("")
	_apt_open = false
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
	_sync_decor()
	_page_changed("", host.active_page)

func _window_changed() -> void:
	if not host.management_window.visible: close()

func _page_changed(_previous: String, current: String) -> void:
	close()
	entry.visible = routes_enabled and current == "roster"
	if routes_enabled and current == "forge":
		host.pages.forge.install_equipment_route(_open_facility.bind("gear"))

func _back() -> bool:
	if not sheet.visible: return false
	if from_market:
		from_market = false
		_open_facility("market")
		return true
	close()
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
	_template_counts.clear()
	var groups := {}
	var roster: Dictionary = state.get("roster", {})
	for uid: String in roster:
		var origin_id := _template_id(uid)
		if origin_id.is_empty(): continue
		_template_counts[origin_id] = int(_template_counts.get(origin_id, 0)) + 1
		if not groups.has(origin_id):
			var empty: Array[String] = []
			groups[origin_id] = empty
		groups[origin_id].append(uid)
	for origin_id: String in groups:
		var group: Array[String] = groups[origin_id]
		if group.size() <= 1: continue
		group.sort_custom(func(a: String, b: String) -> bool:
			var a_legacy := a == origin_id
			var b_legacy := b == origin_id
			if a_legacy != b_legacy:
				return a_legacy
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

func _open_candidate(id: String) -> void:
	if not catalog.heroes.has(id): return
	_reset_detail()
	from_market = sheet.visible and (tab == 4 or from_market)
	recruit_id = id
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
		section = "level"
	else:
		recruit_id = id
		tab = 2
		section = "acquire"
	open()

func _travel_to_expedition() -> void:
	close()
	host.facility_transition.link(host, "expedition", "map", false)

func _open_facility(area: String) -> void:
	_reset_detail()
	from_market = false
	match area:
		"market": tab = 4
		"gear":
			tab = 1
		"camp", "stock":
			tab = 3
			camp_area = "stock" if area == "stock" else "build"
	open()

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
	_apt_open = feature == "promote"
	section = "talents" if skill_lessons.has(feature) else ("gear" if feature in ["equip", "enhance"] else "level")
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
	var records := content.find_child("IdleRecords", true, false)
	if not force and records != null and not str(records.get("pending")).is_empty(): return
	if not force and content.find_child("GearConfirm", true, false) != null:
		return
	pending = true
	_flush_pending.call_deferred()

func _flush_pending() -> void:
	if pending and not host.interaction_refresh.postpone(_flush_pending):
		_render(true)

func _text(parent: Control, value: String) -> Label:
	var node := Label.new()
	UI.set_copy(node,_plain_rates(value))
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	if parent is HFlowContainer:
		node.custom_minimum_size.x=clampf(UI.Typography.text_width(node.get_theme_font("font"),node.text,node.get_theme_font_size("font_size"))+14,50,440)
	return node

func _button(parent: Control, caption: String, cb: Callable) -> Button:
	var b := Button.new()
	parent.add_child(b)
	UI.set_copy(b,_plain_rates(caption))
	b.pressed.connect(cb)
	return b

func _row(parent: Control = content) -> HFlowContainer:
	var row := HFlowContainer.new()
	UI.set_spacing(row, 8, 5)
	parent.add_child(row)
	return row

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
	if result.ok and action in ["five_first", "five_buy", "five_direct"]:
		var target_id := String(result.get("member_id", id))
		if not target_id.is_empty():
			if tab == 4: from_market = true
			selected = target_id
			tab = 0
			_reset_detail()
			title = GameText.five_class("nav.recruit_ok") % model.class_label(target_id)
	status.show()
	UI.set_copy(status,title if result.ok else String(result.reason))
	_dirty()

func _choose(parent: Control, identifiers: Array,current: String,callback: Callable) -> void:
	var picker:=OptionButton.new()
	parent.add_child(picker)
	picker.custom_minimum_size.x = 116
	picker.accessibility_name = GameText.five_class("sheet.entry")
	for id in identifiers: picker.add_item(_member_caption(String(id), true))
	picker.select(maxi(0,identifiers.find(current)))
	picker.item_selected.connect(func(i:int): callback.call(identifiers[i]))

func _select(id: String) -> void:
	selected=id
	_study_member = ""
	if _apt_member != id:
		_reset_apt_state(id)
	skill = "tech"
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
	var wallet := PackedStringArray()
	for key: String in ["gold","wood","iron","hide","dust"]:
		wallet.append(CopyFormat.resource_item(key, int(state.get(key,state.materials.get(key,0)))))
	UI.set_copy(purse,CopyFormat.join_meta(wallet))
	if keep: return
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	_rebuild_roster_cache()
	if tab in [0, 1] and not state.roster.has(selected): selected = state.roster.keys()[0]
	var titles := ["nav.character", "nav.gear", "nav.acquire", "nav.camp", "nav.market"]
	var heading := GameText.five_class(titles[tab])
	purse.visible = tab in [1, 3, 4] or section in ["acquire", "skills", "gear"] or (tab == 0 and section == "level")
	UI.set_copy(page_heading, heading)
	var return_name := Glossary.page_name(origin)
	if origin == "camp" and not String(host.pages.camp.active_drawer).is_empty():
		return_name = Glossary.camp_hall_name(host.pages.camp.active_drawer)
	if from_market: return_name = GameText.five_class("sheet.market")
	GameWindowShell.set_return_caption(host, GameText.five_class("nav.return") % return_name)
	match tab:
		0: _character(selected, true)
		1:
			var page := Dossier.new()
			page.build(content, selected, model.class_recruit_profile(selected), catalog, model, host.character_library, true, true, _member_tag(selected))
			var heading_label := Dossier.label(page.picker_row, GameText.five_class("nav.gear_hero"), &"heading", 20, UI.INK)
			heading_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_choose(page.picker_row, state.roster.keys(), selected, _select)
			_gear(page.right)
		2: _character(recruit_id, false)
		3: _camp()
		4: _market(content)
	content_rebuilt.emit()


func _reset_detail() -> void:
	tavern_confirm = ""
	section = "level"
	skill = "tech"
	_clear_salvage_confirm()
	status.hide()


func _section(value: String) -> void:
	if value == section:
		return
	tavern_confirm = ""
	section = value
	_clear_salvage_confirm()
	status.hide()
	_render()
	var button := content.find_child("Section_" + value, true, false) as Button
	if button: button.grab_focus()


func _skill(value: String) -> void:
	skill = value
	_clear_salvage_confirm()
	status.hide()
	_render()
	var button := content.find_child("Skill_" + value, true, false) as Button
	if button: button.grab_focus()


func _character(id: String, owned: bool) -> void:
	var page := Dossier.new()
	var profile: Dictionary = model.class_recruit_profile(id) if owned else model.class_candidate_profile(id)
	var template_key := _template_id(id, profile)
	page.build(content, id, profile, catalog, model, host.character_library, owned, section == "gear", _member_tag(id) if owned else "")
	var tabs := page.sections(section, owned, _section)
	if owned:
		for area: String in ["gear", "squad", "talents"]:
			var gate: String = {"gear":"equip", "squad":"formation", "talents":"talent"}[area]
			tabs.get_node("Section_" + area).visible = BeginnerGuide.allowed(model.state, gate)
	if owned:
		_choose(page.picker_row, state.roster.keys(), id, _select)
	var feature: String = {"gear":"equip", "squad":"formation", "talents":"talent"}.get(section, "")
	if not BeginnerGuide.allowed(model.state, feature):
		_text(page.right, GameText.five_class("guide.locked"))
		return
	match section:
		"level":
			page.stats(profile, model.class_recruit_profile(id, true))
			if owned:
				page.aptitude(profile)
				if BeginnerGuide.allowed(model.state, "promote"): _aptitude_controls(page, id)
			if BeginnerGuide.allowed(model.state, "level"): _growth(page, id, profile)
		"skills":
			page.skills(catalog.heroes[profile.id], profile, skill, _skill)
		"talents": _talents(page.right, id, profile, owned)
		"squad": _squad(page.right, id)
		"gear": _gear(page.right)
		"acquire":
			page.stats(profile, {})
			var owned_count := int(_template_counts.get(template_key, 0))
			if owned_count > 0:
				_text(page.right, GameText.five_class("market.owned_summary") % owned_count)
			if state.roster.size() >= _roster_limit():
				_text(page.right, GameText.five_class("market.roster_full"))
			var bar := page.actions()
			var f: Dictionary = state.five_class
			var first: Dictionary = model.availability("five_first", template_key)
			if not f.first_used and template_key in catalog.roles and first.get("code","") in ["", "five.resources"]:
				_act(bar, GameText.five_class("nav.eligible_first"), "five_first", template_key)
			_button(bar, GameText.five_class("sheet.market"), _open_facility.bind("market"))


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
		hint = GameText.five_class("nav.cap_body")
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
			hint = GameText.five_class("nav.break_body")
	else:
		var remaining := maxi(0, int(catalog.xp[level - 1]) - int(profile.xp))
		heading = GameText.five_class("nav.next_xp") % [remaining, CopyFormat.level(level + 1)]
		hint = GameText.five_class("nav.in_party") % Glossary.team_name(team) if team >= 0 else GameText.five_class("nav.reserve")
	var panel := Dossier.paper(page.right, UI.PAPER_RAISED, 16, 10)
	var info := VBoxContainer.new()
	UI.set_spacing(info, 3)
	panel.add_child(info)
	var goal_label := Dossier.label(info, heading, &"heading", 20, UI.INK)
	goal_label.name = "LevelGoal"
	goal_label.set_meta("growth_state", growth_state)
	var hint_label := Dossier.label(info, hint, &"body", 14, UI.MUTED, true)
	hint_label.name = "LevelHint"
	if not maxed and (needs_break or camp_gated) and int(profile.xp) > 0:
		var stored_label := Dossier.label(info, GameText.five_class("nav.xp_stored") % int(profile.xp), &"caption", 13, UI.SEAL)
		stored_label.name = "StoredXp"
		if needs_break and not break_fire_blocked:
			var break_offer: Dictionary = model.availability("five_break", id)
			var after_level := _break_after_level(level, int(profile.xp), mini(personal_cap + 20, camp_cap), break_offer)
			var after_text := GameText.five_class("study.break_after") % CopyFormat.level(after_level) if after_level > level else GameText.five_class("study.break_keep") % int(profile.xp)
			Dossier.label(info, after_text, &"caption", 13, UI.GREEN, true).name = "BreakAfterLevel"
	preload("res://scripts/views/residence/squad_study_panel.gd").render(self, page.right, id)
	_study_panel(page.right, id, profile, level, max_level, personal_cap, camp_cap, profile_cap, maxed, camp_gated, needs_break)
	var bar := page.actions()
	if maxed:
		_button(bar, GameText.five_class("nav.skills"), _section.bind("talents"))
	elif camp_gated:
		var camp_btn := _button(bar, GameText.five_class("nav.open_camp"), _open_facility.bind("camp"))
		camp_btn.name = "OpenCampButton"
		if team >= 0:
			var depart := _button(bar, GameText.five_class("nav.expedition") % Glossary.team_name(team), _view_team.bind(team))
			depart.name = "ExperienceExpedition"
		else:
			_button(bar, GameText.five_class("nav.arrange"), _section.bind("squad"))
	elif needs_break:
		_act(bar, GameText.five_class("panel.member.9"), "five_break", id)
		if break_fire_blocked:
			var camp_btn := _button(bar, GameText.five_class("nav.open_camp"), _open_facility.bind("camp"))
			camp_btn.name = "OpenCampButton"
	elif team >= 0:
		var depart := _button(bar, GameText.five_class("nav.expedition") % Glossary.team_name(team), _view_team.bind(team))
		depart.name = "ExperienceExpedition"
		UI.style_seal_button(depart)
	else:
		_button(bar, GameText.five_class("nav.arrange"), _section.bind("squad"))
	var template_key := _template_id(id, profile)
	if not template_key.is_empty():
		var recruit_row := _row(page.right)
		var owned_count := int(_template_counts.get(template_key, 0))
		_text(recruit_row, GameText.five_class("market.owned_summary") % owned_count)
		_button(recruit_row, GameText.five_class("sheet.market"), _open_facility.bind("market"))


func _experience_team(id: String) -> int:
	if id in state.party: return 0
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


func _study_panel(parent: Control, id: String, profile: Dictionary, level: int, _max_level: int, personal_cap: int, camp_cap: int, profile_cap: int, maxed: bool, camp_gated: bool, needs_break: bool) -> void:
	var f: Dictionary = state.get("five_class", {})
	var d: Dictionary = f.get("members", {}).get(id, {})
	var handbooks := int(f.get("handbooks", 0))
	var invested := int(d.get("handbooks_spent", 0))
	var panel := Dossier.paper(parent, UI.PAPER_RAISED, 14, 9)
	panel.name = "StudyPanel"
	var stack := VBoxContainer.new()
	UI.set_spacing(stack, 4)
	panel.add_child(stack)
	var meta_row := _row(stack)
	UI.set_spacing(meta_row, 10, 3)
	Dossier.label(meta_row, GameText.five_class("study.title"), &"section", 15, UI.INK).name = "StudyTitle"
	Dossier.label(meta_row, GameText.five_class("study.handbooks") % handbooks, &"caption", 13, UI.SEAL).name = "StudyHandbooks"
	Dossier.label(meta_row, GameText.five_class("study.invested") % [invested, invested], &"caption", 13, UI.MUTED).name = "StudyInvested"
	Dossier.label(meta_row, GameText.five_class("study.caps") % [CopyFormat.level(personal_cap), CopyFormat.level(camp_cap)], &"caption", 13, UI.MUTED).name = "StudyCaps"
	var can_study := not maxed and not camp_gated and not needs_break and level < profile_cap
	if not can_study:
		var blocked_text := GameText.five_class("study.reason.max" if maxed else "study.reason.cap")
		Dossier.label(stack, blocked_text, &"caption", 13, UI.MUTED, true).name = "StudyQuote"
		return
	if _study_member != id:
		_study_member = id
		_study_target = mini(level + 1, profile_cap)
	_study_target = clampi(_study_target, level + 1, profile_cap)
	var xp_need := int(catalog.xp[level - 1])
	Dossier.label(stack, GameText.five_class("study.xp_current") % [int(profile.xp), xp_need], &"caption", 13, UI.MUTED).name = "StudyXp"
	var one_quote := _study_quote(id, level + 1)
	var target_quote := _study_quote(id, _study_target)
	var max_quote := _study_quote(id, 0)
	var quote_text := ""
	if bool(target_quote.get("ok", false)):
		var req := int(target_quote.requested)
		var reached := int(target_quote.target)
		var cost := int(target_quote.cost)
		if reached < req:
			quote_text = GameText.five_class("study.quote_partial") % [CopyFormat.level(req), CopyFormat.level(reached), cost]
		else:
			quote_text = GameText.five_class("study.quote") % [CopyFormat.level(reached), cost]
	else:
		quote_text = _study_reason(String(target_quote.get("code", "unavailable")))
	Dossier.label(stack, quote_text, &"caption", 13, UI.GREEN if bool(target_quote.get("ok", false)) else UI.MUTED, true).name = "StudyQuote"
	if bool(max_quote.get("ok", false)):
		var max_text := GameText.five_class("study.max_preview") % [CopyFormat.level(int(max_quote.target)), int(max_quote.cost)]
		Dossier.label(stack, max_text, &"caption", 13, UI.MUTED, true).name = "StudyMaxQuote"
	var controls := _row(stack)
	UI.set_spacing(controls, 6, 4)
	_study_button(controls, "StudyOneButton", GameText.five_class("study.one"), id, level + 1, one_quote)
	Dossier.label(controls, GameText.five_class("study.target_label"), &"caption", 13, UI.MUTED)
	var picker := SpinBox.new()
	picker.name = "StudyTargetInput"
	picker.min_value = level + 1
	picker.max_value = profile_cap
	picker.step = 1
	picker.value = _study_target
	picker.custom_minimum_size.x = 76
	picker.accessibility_name = GameText.five_class("study.target_label")
	controls.add_child(picker)
	picker.value_changed.connect(func(value: float) -> void:
		var next_target := clampi(int(round(value)), level + 1, profile_cap)
		if next_target != _study_target:
			_study_target = next_target
			_render())
	var target_btn_level := int(target_quote.target) if bool(target_quote.get("ok", false)) else _study_target
	_study_button(controls, "StudyTargetButton", GameText.five_class("study.to_target") % CopyFormat.level(target_btn_level), id, _study_target, target_quote)
	_study_button(controls, "StudyMaxButton", GameText.five_class("study.max"), id, 0, max_quote)


func _study_button(parent: Control, node_name: String, caption: String, id: String, requested: int, quote: Dictionary) -> Button:
	var ok := bool(quote.get("ok", false))
	var preview_target := int(quote.get("target", requested))
	var button := _button(parent, caption, _perform_study.bind(id, requested, preview_target, caption, quote))
	button.name = node_name
	button.set_meta("growth_action", "five_study")
	button.set_meta("growth_target", "%s@%d" % [id, preview_target])
	button.set_meta("study_requested", requested)
	button.set_meta("study_preview_uid", id)
	button.disabled = not ok
	return button


func _perform_study(preview_uid: String, requested: int, preview_target: int, title: String, preview: Dictionary) -> void:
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
	UI.set_copy(status, title if bool(result.get("ok", false)) else String(result.get("reason", GameText.five_class("study.reason.unavailable"))))
	_dirty()


func _view_team(team: int) -> void:
	close()
	host._open_expedition_team_from_dock(team)


func _squad(parent: Control, id: String) -> void:
	var row := _row(parent)
	var action := GameText.five_class("panel.member.5" if id in state.party else "panel.member.6")
	_act(row, action + Glossary.team_name(0), "party", id)
	_text(row, "%d/%d" % [state.party.size(), state.party_cap])
	var next := int(state.get("party_next_stage", 0))
	if next > 0:
		_text(parent, GameText.battle_ui("squad.next_stage") % next)
	var presets := _row(parent)
	for i in 3:
		var button := _act(presets, GameText.battle_ui("squad.preset") % (i + 1), "squad_switch", str(i))
		if i == int(state.get("squad_index", 0)):
			button.disabled = true


func _talents(parent: Control, id: String, profile: Dictionary, editable: bool) -> void:
	if not editable:
		_text(parent, GameText.five_class("nav.acquire"))
		return
	Pages.career_editor(self, parent, id)
	# Match the resolved combat handler, independently of the portrait template.
	if profile.get("id", "") in ["s8", "cleric4"]:
		_text(parent, GameText.five_class("panel.member.13") + (_member_name(profile.guard) if profile.guard != "" else GameText.five_class("panel.member.14")))
		var row := _row(parent)
		_act(row, GameText.five_class("panel.member.15"), "five_guard", id + "@")
		for target: String in state.roster:
			if target != id: _act(row, _member_caption(target, true), "five_guard", id + "@" + target)


func _slot(value: String) -> void:
	slot = value
	_clear_salvage_confirm()
	status.hide()
	_render()
	var button := content.find_child("GearSlot_" + value, true, false) as Button
	if button: button.grab_focus()

func _styles(job: String) -> Array:
	if slot=="weapon": return catalog.roles[job].weapons
	return [GameText.five_class("panel.styles.1"),GameText.five_class("panel.styles.2"),GameText.five_class("panel.styles.3")] if slot=="armor" else [GameText.five_class("panel.styles.4"),GameText.five_class("panel.styles.5"),GameText.five_class("panel.styles.6")]

func _switch_workshop(mode: String) -> void:
	_gear_mode = mode
	_clear_salvage_confirm()
	scroll.scroll_vertical = 0
	_dirty(true)


func _gear(parent: Control) -> void:
	Pages.gear(self, parent)


func _legacy_gear(parent: Control) -> void:
	var profile: Dictionary = state.roster[selected].five
	var slots := _row(parent)
	var labels := {
		"weapon": GameText.five_class("panel.gear.1"),
		"armor": GameText.five_class("panel.gear.2"),
		"trinket": GameText.five_class("panel.gear.3"),
	}
	for key: String in labels:
		var choice := Dossier.choice(slots, labels[key], key == slot, _slot.bind(key))
		choice.name = "GearSlot_" + key
	var base := selected + "@" + slot
	var styles := _styles(profile.job)
	var current := _gear_card(parent, GameText.five_class("nav.wear"), UI.PAPER_WARM)
	current.name = "EquipmentCurrent"
	if state.core_enabled:
		var effect := "cleric" if slot == "trinket" and profile.job == "cleric" else slot
		match effect:
			"weapon": _text(current, GameText.five_class("pending.weapon"))
			"armor": _text(current, GameText.five_class("pending.armor"))
			"trinket": _text(current, GameText.five_class("pending.trinket"))
			"cleric": _text(current, GameText.five_class("pending.cleric"))
	_gear_current(current, profile, base, styles)
	var columns := _row(parent)
	UI.set_spacing(columns, 12, 12)
	var recipes := _gear_card(columns, GameText.five_class("nav.make"), UI.PAPER_RAISED, 230)
	recipes.name = "EquipmentCraft"
	_gear_recipes(recipes, base, styles)
	var inventory := _gear_card(columns, GameText.five_class("nav.inventory"), UI.PAPER_RAISED, 230)
	inventory.name = "EquipmentInventory"
	_gear_inventory(inventory, profile.job, base, styles)


func _gear_card(parent: Control, heading: String, paper: Color, minimum_width := 0) -> VBoxContainer:
	var card := Dossier.paper(parent, paper, 12, 10)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.custom_minimum_size.x = minimum_width
	var body := VBoxContainer.new()
	UI.set_spacing(body, 7)
	card.add_child(body)
	Dossier.label(body, heading, &"section", 16, UI.INK)
	return body


func _gear_current(parent: Control, profile: Dictionary, base: String, styles: Array) -> void:
	var worn: String = String(profile.items[slot])
	if worn.is_empty():
		_text(parent, GameText.five_class("nav.equipment_empty"))
		return
	var item: Dictionary = state.five_class.inventory[worn]
	var tier := int(item.q)
	var enhancement := int(item.get("enhance", 0))
	_text(parent, GameText.five_class("panel.gear.7") % enhancement)
	var bonus := Dossier.gear_bonus_text(slot, item, state, worn, model, profile)
	var tags := PackedStringArray()
	tags.append("%s +%d" % [Dossier.gear_quality_name(tier), enhancement])
	tags.append(styles[int(item.style)])
	if not bonus.is_empty():
		tags.append(bonus)
	if bool(item.get("gift", false)):
		tags.append(GameText.five_class("gear.gift"))
	if bool(item.get("locked", false)):
		tags.append(GameText.five_class("gear.item_locked_tag"))
	var summary_label := _text(parent, CopyFormat.join_meta(tags))
	summary_label.name = "EquippedItemSummary"
	UI.set_ink(summary_label, Dossier.gear_quality_ink(tier))
	var row := _row(parent)
	var item_target := base + "@" + worn
	var enhance_btn := _act(row, GameText.five_class("panel.gear.10"), "five_enhance", item_target)
	enhance_btn.name = "GearEnhanceButton"
	var remove_btn := _act(row, GameText.five_class("panel.gear.12"), "five_remove", base)
	remove_btn.name = "GearRemoveButton"
	if tier in [2, 3]:
		var next: int = model.class_next_style(slot, int(item.style), profile.job)
		_text(parent, GameText.five_class("gear.next") % _plain_rates(styles[next]))
		var target := base + "@" + worn + "@"
		_act(parent, GameText.five_class("gear.switch"), "five_style", target + "gold")
		for payment: Dictionary in state.payments.get(slot, []):
			_act(parent, GameText.five_class("gear.pay") % [payment.name, payment.qty], "five_style", target + payment.id)


func _gear_recipes(parent: Control, base: String, styles: Array) -> void:
	var raw: String = catalog.materials.slots[slot]
	var stage: int = ["iron", "hide", "dust"].find(raw) + 1
	_text(parent, GameText.five_class("material.gear_source") % [Glossary.resource_name(raw), stage])
	var rewards: Array[int] = []
	for n in [5, 15, 25, 35, 45]:
		if model.milestone_ready(n): rewards.append(n)
	if not rewards.is_empty():
		var picker := OptionButton.new()
		picker.name = "EquipmentGiftMilestone"
		picker.accessibility_name = GameText.five_class("gear.rewards")
		parent.add_child(picker)
		for n in rewards:
			var gq := Dossier.gear_gift_quality(n, model)
			if gq >= 0:
				picker.add_item(GameText.five_class("gear.gift_milestone") % [n, Dossier.gear_quality_name(gq)])
		gift_index = mini(gift_index, rewards.size() - 1)
		picker.select(gift_index)
		picker.item_selected.connect(func(index: int): gift_index = index; _render())
	for i in styles.size():
		Dossier.label(parent, _plain_rates(styles[i]), &"body", 15, UI.INK, true)
		var row := _row(parent)
		_act(row, GameText.five_class("panel.gear.15"), "five_craft", base + "@" + str(i))
		if not rewards.is_empty():
			_act(row, GameText.five_class("gear.claim"), "five_gift", "%s@%d@%d" % [base, i, rewards[gift_index]])


func _gear_inventory(parent: Control, job: String, base: String, styles: Array) -> void:
	var f: Dictionary = state.five_class
	var taken := {}
	for development: Dictionary in f.members.values():
		for uid: String in development.items.values():
			taken[uid] = true
	var raw: String = catalog.materials.slots[slot]
	var count := 0
	for uid: String in f.inventory:
		var item: Dictionary = f.inventory[uid]
		if taken.has(uid) or item.slot != slot or (slot == "weapon" and item.job != job): continue
		count += 1
		var tier := int(item.q)
		var enhancement := int(item.get("enhance", 0))
		var item_meta := PackedStringArray()
		item_meta.append("%s +%d" % [Dossier.gear_quality_name(tier), enhancement])
		item_meta.append(_plain_rates(styles[int(item.style)]))
		if bool(item.get("gift", false)):
			item_meta.append(GameText.five_class("gear.gift"))
		if bool(item.get("locked", false)):
			item_meta.append(GameText.five_class("gear.item_locked_tag"))
		var item_label := Dossier.label(parent, CopyFormat.join_meta(item_meta), &"body", 15, Dossier.gear_quality_ink(tier), true)
		item_label.name = "InventoryItemLabel_" + uid
		var target := base + "@" + uid
		var row := _row(parent)
		var wear_btn := _act(row, GameText.five_class("panel.gear.18"), "five_wear", target)
		wear_btn.name = "WearButton_" + uid
		var lock_btn := _act(row, GameText.five_class("gear.unlock" if item.get("locked", false) else "gear.lock"), "five_lock", target)
		lock_btn.name = "LockButton_" + uid
		var refund := Dossier.gear_refund(state, uid)
		var refund_str := Dossier.refund_text(raw, refund)
		var salvage_caption := GameText.five_class("gear.salvage_zero") if refund_str.is_empty() else GameText.five_class("panel.gear.19") % refund_str
		var salvage_btn := _act(row, salvage_caption, "five_salvage", target)
		salvage_btn.name = "SalvageButton_" + uid
		salvage_btn.set_meta("salvage_uid", uid)
		salvage_btn.set_meta("salvage_hero", selected)
		salvage_btn.set_meta("salvage_refund", refund.duplicate())
	if count == 0: _text(parent, GameText.five_class("nav.empty_items"))


func _operations(parent: Control, keys: Array, labels: Dictionary, current: String, callback: Callable) -> void:
	var row := _row(parent)
	for key: String in keys:
		var button := Dossier.choice(row, GameText.five_class(labels[key]), current == key, callback.bind(key))
		button.name = "Activity_" + key


func _camp_area(value: String) -> void:
	camp_area = value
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


func _candidate(parent: Control, id: String, action: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var owned_count := int(_template_counts.get(id, 0))
	var caption := CopyFormat.meta(model.class_label(id), catalog.heroes[id].duty)
	if owned_count > 0:
		caption = CopyFormat.meta(caption, GameText.five_class("market.owned_count") % owned_count)
	var inspect := _button(row, caption, _open_candidate.bind(id))
	inspect.icon = Dossier.character_texture(host.character_library, model.class_visual(id))
	inspect.expand_icon = true
	inspect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	inspect.custom_minimum_size.x = 64
	inspect.custom_minimum_size.y = 54
	inspect.name = "Inspect_" + id
	inspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_act(row, GameText.five_class("nav.buy"), action, id)


func _market(parent: Control) -> void:
	var f: Dictionary = state.five_class
	var limit := _roster_limit()
	var count_text := GameText.five_class("market.roster_count") % [state.roster.size(), limit]
	_text(parent, CopyFormat.meta(count_text, GameText.five_class("panel.recruit.2")))
	if state.roster.size() >= limit:
		_text(parent, GameText.five_class("market.roster_full"))
	var columns := HBoxContainer.new()
	parent.add_child(columns)
	UI.set_spacing(columns, 14)
	if not f.first_used:
		var first := _market_column(columns, GameText.five_class("nav.first"))
		for id: String in catalog.roles:
			if not state.roster.values().any(func(row: Dictionary) -> bool: return row.archetype == id): _candidate(first, id, "five_first")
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
	var caption := GameText.five_class("material.queue") % [trade, remaining, queue.size()] if remaining > 0 else GameText.five_class("material.blocked")
	if remaining > 0:
		caption += "    " + GameText.five_class("material.time") % [floori(progress * 100.0), ceili((queue.size() - progress) * int(state.exchange_seconds))]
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
	var f:Dictionary=state.five_class
	if camp_area == "training": camp_area = "build"
	_operations(content, ["build","stock","supplies"], {"build":"nav.build","stock":"nav.stock","supplies":"nav.supplies"}, camp_area, _camp_area)
	if camp_area == "stock":
		Pages.drop_panel(self, content)
		_text(content, GameText.five_class("panel.camp.1") % [state.rates.gold, state.rates.wood])
		_text(content, CopyFormat.meta(catalog.buildings.training[0], _building_effect("training", int(f.buildings.training))))
		_text(content,GameText.five_class("material.gather_rate") % [Glossary.resource_name(f.gather),roundi(state.rates[f.gather])])
		var perks: Dictionary = state.production_perks
		_text(content, GameText.five_class("material.perks") % [perks.resident, perks.pet, perks.artisan, perks.elder])
		_text(content,GameText.five_class("material.source"))
		var targets := _row()
		for key: String in catalog.materials.slots.values():
			_act(targets,GameText.five_class("material.gather") % [Glossary.resource_name(key),roundi(int(catalog.materials.gather[state.band])*int(catalog.materials.yield_factor[key]) * (1.0 + perks.artisan / 100.0))],"five_gather",key)
		_text(content,GameText.five_class("material.exchange_hint") % int(state.get("exchange_seconds", 1)))
		if not f.get("exchange_queue", []).is_empty():
			exchange_caption = ""
			exchange_label = _text(content, "")
			var line := HBoxContainer.new()
			content.add_child(line)
			exchange_bar = ProgressBar.new()
			exchange_bar.show_percentage = false
			exchange_bar.step = 0.1
			exchange_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			exchange_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			exchange_bar.custom_minimum_size.y = 12
			line.add_child(exchange_bar)
			_act(line, GameText.five_class("material.cancel"), "five_cancel_exchange", "")
			_process(0.0)
		var exchange := _row()
		for key: String in catalog.materials.slots.values():
			if key != f.gather:
				var trade: Array = catalog.materials.exchange[key][f.gather]
				var title := GameText.five_class("material.trade") % [CopyFormat.resource_item(key,int(trade[0])),CopyFormat.resource_item(f.gather,int(trade[1]))]
				if not f.get("exchange_queue", []).is_empty() and f.exchange_queue[0] == [key, f.gather]:
					title = GameText.five_class("material.append") % title
				_act(exchange,title,"five_exchange",key+"@"+str(f.gather))
		return
	if camp_area == "build":
		var effects:={"fire":GameText.five_class("panel.camp.2"),"tavern":GameText.five_class("panel.camp.3"),"forge":GameText.five_class("panel.camp.4"),"training":GameText.five_class("panel.camp.5")}
		var grid := GridContainer.new()
		grid.columns = 2
		content.add_child(grid)
		UI.set_spacing(grid, 12, 10)
		for key: String in catalog.buildings:
			var card := Dossier.paper(grid, UI.PAPER_RAISED, 15, 10)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var stack := VBoxContainer.new()
			card.add_child(stack)
			var line := HBoxContainer.new()
			stack.add_child(line)
			var label := Dossier.label(line, catalog.buildings[key][0], &"heading", 19, UI.INK)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var level := int(f.buildings[key])
			var limit: int = catalog.buildings[key].size() - 1
			Dossier.label(line, "%d / %d" % [level, limit], &"section", 16, UI.GREEN)
			_text(stack, effects[key])
			_text(stack, _building_effect(key, level))
			if level < limit:
				_text(stack, GameText.five_class("camp.stats.next") % _building_effect(key, level + 1))
			if key == "fire" and level < limit:
				var next_effect := "camp.fire_step.%d" % (level + 1)
				_text(stack, GameText.five_class(next_effect))
			if level < limit:
				_act(_row(stack), GameText.five_class("panel.member.10"), "five_build", key)
		return
	var decor_row:=_row()
	for id in ["color","chime","festival"]:
		var name_key:String={"color":GameText.five_class("camp.color"),"chime":GameText.five_class("camp.chime"),"festival":GameText.five_class("camp.festival")}[id]
		if f.get("decor",{}).has(id):
			name_key=GameText.five_class("camp.toggle_off" if f.decor[id] else "camp.toggle_on") % name_key
		_act(decor_row,name_key,"five_decor",id)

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
	return CopyFormat.join_meta(names)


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
	var toggle_key := "aptitude.manage_hide" if _apt_open else "aptitude.manage"
	var toggle_btn := _button(page.aptitude_header, GameText.five_class(toggle_key), func() -> void:
		_apt_open = not _apt_open
		if not _apt_open:
			_apt_confirm = ""
		_render())
	toggle_btn.name = "AptitudeManageToggle"
	if not _apt_open:
		return
	var panel := Dossier.paper(page.aptitude_block, UI.PAPER_RAISED, 14, 10)
	panel.name = "AptitudeManagePanel"
	var stack := VBoxContainer.new()
	UI.set_spacing(stack, 6)
	panel.add_child(stack)
	var top_row := _row(stack)
	UI.set_spacing(top_row, 12, 3)
	var tier_name := GameText.five_class(APT_TIER_KEYS[clampi(quality, 0, catalog.aptitude_caps.size() - 1)])
	Dossier.label(top_row, GameText.five_class("aptitude.quality_cap") % [tier_name, cap], &"section", 14, UI.INK).name = "AptitudeManageSummary"
	Dossier.label(top_row, GameText.five_class("aptitude.balance") % [tickets, stones], &"caption", 13, UI.SEAL).name = "AptitudeBalance"
	var manual_q := _apt_quote(id, "manual", _apt_locks, revision)
	var promo_q := _apt_quote(id, "promotion", [], revision)
	var deployed: bool = manual_q.code == "busy"
	var lock_row := _row(stack)
	UI.set_spacing(lock_row, 6, 4)
	Dossier.label(lock_row, GameText.five_class("aptitude.lock_hint"), &"caption", 13, UI.MUTED)
	for key: String in APT_KEYS:
		var locked := key in _apt_locks
		var lock_btn := Dossier.choice(lock_row, GameText.five_class(APT_LABELS[key]), locked, func() -> void:
			_toggle_apt_lock(id, key))
		lock_btn.name = "AptitudeLock_" + key
		lock_btn.disabled = deployed or _apt_busy or (not locked and _apt_locks.size() >= int(catalog.aptitude_max_locks))
	Dossier.label(lock_row, GameText.five_class("aptitude.lock_count") % _apt_locks.size(), &"caption", 12, UI.MUTED).name = "AptitudeLockCount"
	var mask := _apt_locks_to_mask(_apt_locks)
	var manual_row := _row(stack)
	UI.set_spacing(manual_row, 8, 4)
	if manual_q.has("tickets"):
		Dossier.label(manual_row, GameText.five_class("aptitude.manual_cost") % [int(manual_q.tickets), _apt_locks.size()], &"caption", 13, UI.MUTED).name = "AptitudeManualCost"
	var manual_btn := _button(manual_row, GameText.five_class("aptitude.manual_btn"), func() -> void:
		_open_apt_confirm(id, "manual", revision, mask, manual_q))
	manual_btn.name = "AptitudeManualButton"
	manual_btn.disabled = _apt_busy or not bool(manual_q.get("ok", false))
	if manual_btn.disabled:
		var m_code := "submitting" if _apt_busy else String(manual_q.get("code", "stale"))
		Dossier.label(stack, _apt_error_text(m_code), &"caption", 12, UI.SEAL, true).name = "AptitudeManualReason"
	var promo_row := _row(stack)
	UI.set_spacing(promo_row, 8, 4)
	if promo_q.has("stones"):
		var next_tier := GameText.five_class(APT_TIER_KEYS[int(promo_q.quality)])
		var next_cap := int(promo_q.cap)
		var s_cost := int(promo_q.stones)
		Dossier.label(promo_row, GameText.five_class("aptitude.promote_cost") % [next_tier, next_cap, s_cost], &"caption", 13, UI.MUTED).name = "AptitudePromoteCost"
	elif promo_q.code == "max_quality":
		Dossier.label(promo_row, GameText.five_class("aptitude.error.max_quality"), &"caption", 13, UI.MUTED).name = "AptitudePromoteCost"
	var promo_btn := _button(promo_row, GameText.five_class("aptitude.promote_btn"), func() -> void:
		_open_apt_confirm(id, "promotion", revision, 0, promo_q))
	promo_btn.name = "AptitudePromoteButton"
	promo_btn.disabled = _apt_busy or not bool(promo_q.get("ok", false))
	if promo_btn.disabled and promo_q.code != "max_quality":
		var p_code := "submitting" if _apt_busy else String(promo_q.get("code", "stale"))
		Dossier.label(stack, _apt_error_text(p_code), &"caption", 12, UI.SEAL, true).name = "AptitudePromoteReason"
	if not _apt_confirm.is_empty():
		_render_apt_confirm(stack, id, promo_q if _apt_confirm == "promotion" else manual_q)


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
	var title_key := "aptitude.promote_confirm_title" if is_promo else "aptitude.manual_confirm_title"
	Dossier.label(lines, GameText.five_class(title_key), &"section", 15, UI.SEAL).name = "AptitudeConfirmTitle"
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
		if operation == "keep" or operation == "accept":
			_apt_open = true
		status.show()
		UI.set_copy(status, GameText.five_class(String(APT_DONE_KEYS.get(operation, "aptitude.stale"))))
	else:
		status.show()
		var err_sub: Dictionary = result.get("aptitude", {}) if result.get("aptitude") is Dictionary else {}
		var err_code := String(err_sub.get("code", ""))
		var msg := _apt_error_text(err_code) if not err_code.is_empty() else String(result.get("reason", GameText.five_class("aptitude.stale")))
		UI.set_copy(status, msg)
	_dirty()
