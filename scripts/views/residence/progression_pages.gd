extends RefCounted
## Route requests from the current member and bind confirmations to the displayed revision.
const Workshop = preload("res://scripts/views/residence/gear/gear_workshop.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CareerTree = preload("res://scripts/views/residence/career/career_tree.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


# The purse is independent of these pages. Keep the live controls only when
# their data stayed unchanged. Legacy recipes and level offers display balances.
static func can_reuse(panel: Variant, next: Dictionary) -> bool:
	if panel.tab == 3 and panel.camp_area == "idle" and panel.state.has("five_class"):
		for key: String in ["certificates", "idle_scrolls", "assignments", "inventory", "equipment", "members"]:
			if panel.state.five_class.get(key) != next.five_class.get(key): return false
		return panel.state.get("cleared") == next.get("cleared") and panel.state.get("guide_tasks") == next.get("guide_tasks")
	if panel.tab != 0 or panel.section not in ["skills", "squad", "talents", "gear"]:
		return false
	if panel.section == "gear":
		for balance: String in ["materials", "gold", "payments"]:
			if panel.state.get(balance) != next.get(balance): return false
	var prev: Dictionary = panel.state
	if not prev.has("five_class") or not next.roster.has(panel.selected):
		return false
	for key: String in ["roster", "party", "squad_index", "party_next_stage", "party_cap", "core_enabled", "unlocked", "cleared", "guide_tasks"]:
		if prev.get(key) != next.get(key):
			return false
	if panel.section == "gear" and (prev.get("gold") != next.get("gold") or prev.get("materials") != next.get("materials")):
		return false
	var old: Dictionary = prev.five_class
	var fresh: Dictionary = next.five_class
	for key: String in ["members", "inventory", "equipment", "progression", "buildings", "certificates", "assignments", "claimed"]:
		if old.get(key) != fresh.get(key):
			return false
	return true


static func command(request: Dictionary, panel: Variant, uid: String, revision: int, apply: bool) -> Dictionary:
	var op := str(request.get("action", ""))
	if uid != panel.selected:
		return {"ok": false, "reason": "stale"}
	if not apply and op == "page":
		return panel.model.class_warehouse_page(request.get("filters", {}), int(request.get("page", 0)))
	if not apply and op in ["compare", "compare_enhance"]:
		return panel.model.class_gear_comparison(request.get("id", ""), op == "compare_enhance")
	var action := "five_progression"
	var payload := request.duplicate(true)
	payload.expected_revision = revision
	if op in ["career", "talents"]:
		payload.target_uid = uid
	var raw := JSON.stringify(payload)
	if op in ["five_wear", "five_remove", "five_lock"]:
		action = op
		raw = request.get("id", "")
		if raw.get_slice("@", 0) != uid:
			return {"ok": false, "reason": "member"}
		if revision != int(panel.model.state.five_class.get("progression", {}).get("revision", 0)):
			return {"ok": false, "reason": "stale"}
	if not apply:
		return panel.model.availability(action, raw)
	var result: Dictionary = panel.game.perform(action, raw)
	if result.ok and op in ["career", "talents"]:
		var editor: Dictionary = panel._career_ui.get(uid, {}).get("career_editor", {})
		if op == "career":
			panel.skill = editor.get("slot", "tech")
		editor.request = {}
		editor.plan = {}
		if op == "career" and panel.section == "skills" and not panel.section_trail.is_empty():
			panel._section(panel.section_trail.pop_back(), true)
			return result
	panel.status.show()
	var feedback := GameText.five_class("progression.updated")
	if op in ["five_wear", "five_lock", "five_remove", "enhance", "enchant", "refine", "craft", "learn", "refund", "salvage"]:
		feedback = GameText.five_class("progression.done") % GameText.gear_workshop(op)
	elif op in ["career", "talents"]:
		feedback = GameText.five_class("progression.career_done" if op == "career" else "progression.talents_done")
	UI.set_copy(panel.status, feedback if result.ok else GameText.five_class("progression.stale"))
	panel._dirty(true)
	return result


static func install_warehouse_route(bag: Control, open_warehouse: Callable) -> void:
	var bar := bag.find_child("CategoryBar", true, false)
	if bar == null: return
	if bar.has_node("BagWarehouse"):
		bar.get_node("BagWarehouse").visible = open_warehouse.is_valid()
		return
	if not open_warehouse.is_valid(): return
	var button := preload("res://scripts/views/shop_bag/bag_desk_chrome.gd").ChestDrawerTab.new()
	button.name = "BagWarehouse"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_copy(button, GameText.five_class("nav.warehouse"))
	button.motion_enabled = bag.motion_enabled
	button.pressed.connect(open_warehouse)
	bar.add_child(button)


static func gear_place(panel: Variant) -> String:
	var mode: String = panel._gear_entry
	if mode.is_empty(): mode = panel._gear_ui.get(panel.selected, {}).get("tab", "Basic")
	if mode == "Equip": return "roster"
	return "bag" if mode in ["Warehouse", "Held", "Auto", "Worn"] else "forge"


# The sheet owns its return path. Preserve the underlying dock history across a round trip.
static func visit_place(panel: Variant, place: String) -> bool:
	if panel.host.active_page == place: return true
	panel._gear_travel = true
	panel.host._navigate(place, "resume")
	panel._gear_travel = false
	return panel.host.active_page == place


static func travel_gear(panel: Variant, target: String, part: String, item: String) -> void:
	var current: Dictionary = panel._gear_ui[panel.selected]
	var place := "roster" if target == "Equip" else "bag" if target in Workshop.STORAGE else "forge"
	var frame: Dictionary = panel._location()
	frame.gear = current.duplicate(true)
	frame.gear.erase("notice")
	frame.gear.marked = {}
	frame.place = panel.host.active_page
	frame.caption = Glossary.page_name(gear_place(panel))
	# A link to a previous destination should not add a second copy of it to Back.
	var prior := -1
	for index in range(panel.trail.size() - 1, -1, -1):
		var previous: Dictionary = panel.trail[index]
		if not previous.has("gear"): break
		if previous.selected == panel.selected and previous.gear.tab == target:
			prior = index
			break
	if not visit_place(panel, place): return
	panel._reset_detail()
	panel.from_market = false
	if prior >= 0:
		var saved: Dictionary = panel.trail[prior]
		panel.trail.resize(prior)
		panel.from_market = saved.source
		panel.section_trail.assign(saved.sections)
		if saved.gear.item == item and (saved.gear.slot == part or target in Workshop.STORAGE):
			panel._gear_ui[panel.selected] = saved.gear
			panel.tab = saved.tab
			panel.section = saved.section
			panel.slot = part
			panel.open()
			panel.scroll.set_deferred("scroll_vertical", saved.scroll)
			return
	else:
		panel.trail.append(frame)
	panel.tab = 0 if target == "Equip" else 1
	if target == "Equip": panel.section = "gear"
	panel.slot = part
	panel._gear_entry = ""
	var dest := {"tab":target, "slot":part, "template":part, "item":item}
	if item != "":
		dest.recent = item
		dest.linked_item = item
	panel._gear_ui[panel.selected] = dest
	panel.open()


static func _gear_option(panel: Variant, row: Control, field: String, choices: Dictionary) -> void:
	var picker := OptionButton.new()
	row.add_child(picker)
	for caption: String in choices.values(): picker.add_item(caption)
	picker.select(maxi(0, choices.keys().find(panel.get_meta(field, choices.keys()[0]))))
	Dossier.style_button(picker, false, true)
	picker.item_selected.connect(func(i: int) -> void:
		panel.set_meta(field, choices.keys()[i])
		panel._dirty())


static func _review_gear(panel: Variant, request: String) -> void:
	panel.set_meta("gear_review", request)
	panel._dirty()


static func _confirm_gear(panel: Variant, request: String) -> void:
	panel.remove_meta("gear_review")
	panel._use("five_team_gear", request, GameText.five_class("group.upgrade"))


static func _team_gears(panel: Variant, parent: Control) -> void:
	var bar: Control = panel._row(parent)
	for mode: String in ["equip", "upgrade"]:
		var quote: Dictionary = panel.model.availability("five_team_gear", mode)
		if mode == "upgrade" and not quote.ok: continue
		var title := GameText.five_class("group.equip" if mode == "equip" else "group.upgrade")
		if quote.ok: title += GameText.five_class("group.count") % quote.count
		var request := str(quote.get("token", mode))
		var review: bool = mode == "upgrade" and request == panel.get_meta("gear_review", "")
		var callback: Callable = panel._use.bind("five_team_gear", request, title)
		if mode == "upgrade":
			callback = _review_gear.bind(panel, "" if review else request)
		var button: Button = panel._button(bar, title, callback)
		button.disabled = not quote.ok
		button.set_meta("growth_action", "five_team_gear")
		var lines := PackedStringArray()
		if not quote.ok: lines.append(quote.reason)
		if mode == "upgrade": lines.append(GameText.five_class("group.upgrade_hint"))
		for change: Array in quote.get("edits", []):
			var name := str(panel._member_caption(change[0], false)) + " " + GameText.gear_workshop(change[1])
			if mode == "upgrade":
				name += "  %s +%d → %s +%d" % [Dossier.gear_quality_name(change[4]), change[5], Dossier.gear_quality_name(change[6]), change[7]]
			lines.append(name)
		button.accessibility_description = "\n".join(lines)
		if review:
			var card := Dossier.column(Dossier.paper(parent, Dossier.SAGE, 12, 10), 5)
			for detail in lines: Dossier.label(card, detail, &"caption", 14, Dossier.PINE, true)
			panel._button(panel._row(card), GameText.five_class("group.swap_confirm"), _confirm_gear.bind(panel, request))
	if not BeginnerGuide.allowed(panel.model.state, "enhance"): return
	var expanded := bool(panel.get_meta("team_forge", false))
	Dossier.choice(bar, GameText.five_class("group.batch"), expanded, func() -> void:
		panel.set_meta("team_forge", not expanded)
		panel._dirty())
	if not expanded: return
	var row: Control = panel._row(parent)
	var members := {"":GameText.five_class("group.all_members")}
	for uid: String in panel.model.state.party: members[uid] = panel._member_caption(uid, false)
	if not members.has(panel.get_meta("forge_member", "")): panel.remove_meta("forge_member")
	_gear_option(panel, row, "forge_member", members)
	var slots := {"":GameText.five_class("group.all_slots")}
	for slot: String in ["weapon", "armor", "trinket"]: slots[slot] = GameText.gear_workshop(slot)
	_gear_option(panel, row, "forge_slot", slots)
	var ranks := {0:GameText.five_class("group.enhance")}
	for rank in range(1, 11): ranks[rank] = GameText.five_class("group.rank") % rank
	_gear_option(panel, row, "forge_rank", ranks)
	var mode := "enhance:%d:%s:%s" % [panel.get_meta("forge_rank", 0), panel.get_meta("forge_slot", ""), panel.get_meta("forge_member", "")]
	var plan: Dictionary = panel.model.availability("five_team_gear", mode)
	if not plan.has("token"):
		panel._text(row, plan.reason)
		return
	var label := GameText.five_class("group.apply_gear") + GameText.five_class("group.count") % plan.count
	panel._act(row, label, "five_team_gear", plan.token)


static func gear(panel: Variant, parent: Control) -> void:
	if not BeginnerGuide.allowed(panel.model.state, "equip"):
		panel._text(parent, GameText.five_class("guide.locked"))
		return
	var info: Dictionary = panel.model.class_workshop_data(panel.selected)
	if panel.state.get("guide_tasks", {}).get("learning", "") not in ["equip", "enhance"]:
		_team_gears(panel, parent)
	var snap: Dictionary = panel.state.duplicate()
	snap.merge(info, true)
	if not panel._gear_entry.is_empty() or not panel._gear_ui.has(panel.selected):
		var target: String = panel._gear_entry if panel._gear_entry != "" else "Equip"
		var part: String = panel._gear_ui.get(panel.selected, {}).get("slot", "weapon") if target == "Equip" else "weapon"
		panel._gear_ui[panel.selected] = {"tab":target, "slot":part, "template":part}
		panel._gear_entry = ""
	snap.ui = panel._gear_ui[panel.selected]
	snap.enhance_open = BeginnerGuide.allowed(panel.model.state, "enhance")
	panel.slot = snap.ui.get("slot", "weapon")
	var workshop := Workshop.new()
	workshop.name = "GearWorkshop"
	workshop.member_panel = panel
	workshop.return_caption = panel._page_return
	parent.add_child(workshop)
	workshop.setup(snap, command.bind(panel, panel.selected, int(info.revision), false),
		command.bind(panel, panel.selected, int(info.revision), true))


static func show_stats(panel: Variant, page: Dossier, id: String, profile: Dictionary) -> void:
	var projected: Dictionary = panel.model.class_recruit_profile(id, true)
	if int(profile.level) >= int(profile.get("level_cap", 0)) and not projected.is_empty():
		var offer: Dictionary = panel.model.availability("five_break", id)
		var target := int(offer.get("after_level", profile.level))
		projected = panel.model.class_level_preview(id, target) if target > int(profile.level) else {}
	page.overview_stats(profile, projected)


static func next_action(panel: Variant, page: Dossier, profile: Dictionary) -> void:
	var member: Dictionary = panel.state.five_class.members[panel.selected]
	var quality := int(profile.get("quality", 0))
	var route := "quality"
	var caption := ""
	var reward := ""
	var icon := "combat/skill"
	var ready := true
	var skill_slot := ""
	if not member.get("aptitude_pending", {}).is_empty():
		reward = GameText.five_class("quality.pending")
		caption = GameText.five_class("quality.resolve")
	elif int(member.get("breaks", 0)) >= 2 and not profile.get("branch_passive", false):
		route = "skills"
		reward = GameText.five_class("quality.no_branch")
		caption = GameText.five_class("quality.action_career")
	else:
		var tree: Dictionary = panel.model.class_talent_tree(panel.selected)
		var points := CareerTree.available_points(tree)
		if points > 0:
			for slot: String in CareerTree.SLOTS:
				if CareerTree.available_points(tree, slot) > 0:
					skill_slot = slot
					break
			route = "talents"
			icon = "combat/inscription"
			reward = GameText.five_class("quality.assign") % points
			caption = GameText.five_class("quality.next_points")
		elif quality < Dossier.TIER_KEYS.size() - 1:
			var quote: Dictionary = panel._apt_quote(panel.selected, "promotion", [], int(member.get("aptitude_revision", 0)))
			ready = quote.ok
			var next := GameText.five_class(Dossier.TIER_KEYS[quality + 1])
			if GameCatalogView.career_has_talents(panel.state.roster[panel.selected].archetype):
				reward = GameText.career_tree("max_talent") % int(GameCatalogView.career_point_caps()[quality + 1])
			if quote.has("stones"):
				reward = CopyFormat.meta(reward, GameText.five_class("quality.price") % [panel.state.five_class.promotion_stones, quote.stones])
			caption = GameText.five_class("quality.promote") % next
		else:
			return
	var tile := Dossier.paper(page.right, Dossier.SAGE if ready else UI.PAPER_WARM, 14, 8)
	var line := HBoxContainer.new()
	tile.add_child(line)
	UI.set_spacing(line, 10)
	line.add_child(UI.icon_rect(icon, 20))
	var detail := Dossier.label(line, reward, &"section", 16, UI.INK)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button: Button = panel._button(line, caption, _follow_growth.bind(panel, route, skill_slot))
	button.name = "NextGrowth"
	button.custom_minimum_size = Vector2(148, 38)
	if ready:
		Dossier.style_button(button)
		Dossier.apply_style(button, {
			"normal": Dossier.surface(Dossier.PINE, 14, 7), "hover": Dossier.surface(Dossier.LEAF, 14, 7),
		}, {"font_color": UI.IVORY, "font_hover_color": UI.IVORY, "font_focus_color": UI.IVORY})
	else:
		Dossier.style_button(button)


static func _follow_growth(panel: Variant, route: String, slot: String) -> void:
	if route == "talents" and not slot.is_empty():
		panel._career_ui[panel.selected]["suggest_slot"] = slot
	panel._go_to(route)


static func shortfall(panel: Variant, stack: Control, key: String, code: String, reason: String, missing: int) -> void:
	var line := HBoxContainer.new()
	stack.add_child(line)
	var detail := Dossier.label(line, reason, &"caption", 13, UI.SEAL, true)
	detail.name = "AptitudePromoteReason" if key == "promotion_stones" else "AptitudeManualReason"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if code not in ["stones", "tickets"]: return
	var source: Dictionary = panel.model.class_drop_source(key)
	if source.is_empty(): return
	var material := GameText.stage_drop(key)
	var message := GameText.five_class("quality.source") % source.stage if source.has("id") else GameText.five_class("quality.first_source")
	if source.get("active", false):
		var team := GameText.five_class("drop.team0")
		message = GameText.five_class("quality.active_source") % [team, source.stage]
	if missing > 0: reason = GameText.five_class("quality.short") % [material, missing]
	UI.set_copy(detail, CopyFormat.meta(reason, message))
	if source.has("id"):
		panel._button(line, GameText.five_class("quality.idle"), func() -> void:
			panel.idle_selection[0] = source.id
			panel._push_facility("idle"))
	else:
		panel._button(line, GameText.five_class("quality.go") % source.stage, panel._travel_to_expedition.bind(source.stage_id))


static func squad(panel: Variant, parent: Control, uid: String, profile: Dictionary) -> void:
	var team: Array = panel.state.party
	var active: bool = uid in team
	var card := Dossier.paper(parent, Dossier.CREAM if not active else Dossier.SAGE, 16, 14)
	var stack := VBoxContainer.new()
	card.add_child(stack)
	UI.set_spacing(stack, 10)
	var top := HBoxContainer.new()
	UI.set_spacing(top, 8)
	stack.add_child(top)
	top.add_child(UI.texture_rect(UI.Icons.team_banner(0, 22, active), 22))
	var title := GameText.five_class("drop.team0")
	var heading := Dossier.label(top, title, &"heading", 19, UI.INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var action := GameText.five_class("panel.member.5" if active else "panel.member.6")
	var change: Button = panel._act(top, action + title, "party", uid)
	if not active and not change.disabled: UI.style_seal_button(change)
	else: Dossier.secondary(change)
	if change.disabled:
		change.accessibility_description = change.text
		UI.set_copy(change, action + title)
		change.custom_minimum_size.x = 0
	var capacity := maxi(team.size(), int(panel.state.party_cap))
	var slots := HBoxContainer.new()
	slots.name = "TeamSlots0"
	stack.add_child(slots)
	UI.set_spacing(slots, 10)
	var bench := GridContainer.new()
	bench.name = "Reserve0"
	bench.columns = 3
	UI.set_spacing(bench, 8, 8)
	stack.add_child(bench)
	bench.hide()
	for index in capacity:
		var member := String(team[index]) if index < team.size() else ""
		var tile := Dossier.paper(slots, Dossier.PINE if member == uid else UI.PAPER_WARM if member.is_empty() else Dossier.CREAM, 5, 6)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size.y = 92
		if member.is_empty():
			var empty := Dossier.label(tile, "+", &"heading", 28, Dossier.PINE)
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var hint := GameText.five_class("panel.member.6") + title
			tile.name = "EmptySlot0_%d" % index
			tile.accessibility_name = hint
			Dossier.clickable(tile, toggle_bench.bind(panel, bench, hint), hint)
			continue
		var unit := VBoxContainer.new()
		tile.add_child(unit)
		UI.set_spacing(unit, 3)
		var art := TextureRect.new()
		unit.add_child(art)
		art.texture = Dossier.character_texture(panel.host.character_library, panel.model.class_visual(member))
		art.custom_minimum_size.y = 62
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var name_label := Dossier.label(unit, panel._member_name(member), &"section", 15, UI.IVORY if member == uid else UI.INK)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if member != uid:
			Dossier.clickable(tile, panel._select.bind(member), panel._member_caption(member))
	if active:
		Dossier.label(stack, GameText.five_class("squad.ready"), &"caption", 14, UI.GREEN, true)
	var next := int(panel.state.get("party_next_stage", 0))
	if next > 0:
		panel._text(stack, GameText.battle_ui("squad.next_stage") % next)
	var presets: Control = panel._row(stack)
	for preset in 3:
		var button: Button = panel._act(presets, GameText.battle_ui("squad.preset") % (preset + 1), "squad_switch", str(preset))
		var saved: Dictionary = panel.model.state.squad_presets[preset]
		button.disabled = button.disabled or preset == int(panel.state.get("squad_index", 0))
		var ids: Array = panel.model.state.party if preset == int(panel.state.squad_index) else saved.get("party", [])
		var names := PackedStringArray()
		for member: String in ids: names.append(panel._member_caption(member))
		button.accessibility_description = GameText.battle_ui("squad.copy") if ids.is_empty() else GameText.battle_ui("squad.contents") % [ids.size(), " ".join(names)]
		button.accessibility_description += "\n" + GameText.battle_ui("squad.gear_hint")
		if not ids.is_empty(): UI.set_copy(button, CopyFormat.meta(button.text, "%d/%d" % [ids.size(), int(panel.state.party_cap)]))
	if profile.get("id", "") in ["s8", "cleric4"]:
		guard_picker(panel, parent, uid, profile.get("guard", ""))
	var recruit: Button = panel._button(panel._row(parent), GameText.five_class("squad.hire"), panel._push_facility.bind("market"))
	Dossier.style_button(recruit)
	UI.button_icon(recruit, "recruit", 18)


static func toggle_bench(panel: Variant, bench: GridContainer, action: String) -> void:
	if bench.visible:
		bench.hide()
		return
	for other: Control in panel.content.find_children("Reserve*", "GridContainer", true, false):
		other.hide()
	bench.show()
	if bench.get_child_count() > 0: return
	var unavailable := ""
	for id: String in panel.state.roster:
		if id in panel.state.party: continue
		var target := id
		var offer: Dictionary = panel.model.availability("party", target)
		if not offer.ok:
			unavailable = offer.get("reason", "")
			continue
		var choice := Dossier.choice(bench, panel._member_caption(id), false, join_squad.bind(panel, bench, id, target, action))
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.accessibility_description = action
		var portrait := Dossier.character_texture(panel.host.character_library, panel.model.class_visual(id))
		if portrait:
			choice.icon = portrait
			choice.add_theme_constant_override("icon_max_width", 30)
	if bench.get_child_count() == 0:
		Dossier.label(bench, unavailable if not unavailable.is_empty() else GameText.five_class("squad.no_reserve"), &"caption", 15, UI.MUTED)


static func join_squad(panel: Variant, bench: Control, id: String, target: String, action: String) -> void:
	if not bench.is_visible_in_tree() or id in panel.state.party: return
	if panel.model.availability("party", target).ok:
		panel._use("party", target, CopyFormat.meta(panel._member_name(id), action))


static func guard_picker(panel: Variant, parent: Control, uid: String, current: String) -> void:
	var row: Control = panel._row(parent)
	panel._text(row, GameText.five_class("panel.member.13"))
	var picker := OptionButton.new()
	picker.name = "GuardTarget"
	row.add_child(picker)
	var ids := [""]
	picker.add_item(GameText.five_class("panel.member.14"))
	for target: String in panel.state.roster:
		if target == uid: continue
		picker.add_item(panel._member_caption(target))
		ids.append(target)
	picker.select(maxi(0, ids.find(current)))
	picker.item_selected.connect(func(index: int) -> void:
		if panel.selected == uid and picker.is_inside_tree():
			panel._use("five_guard", uid + "@" + ids[index], picker.get_item_text(index)))


static func skills(panel: Variant, page: Dossier, profile: Dictionary, id: String, template_key: String, owned: bool) -> void:
	var catalog: Dictionary = panel.catalog
	UI.set_spacing(page.right, 9)
	var editor := career_editor(panel, page, id, true, profile if not owned else {})
	var route: Dictionary = editor.preview_route() if editor != null else {}
	var previewing := not route.is_empty()
	if previewing:
		var draft: Dictionary = panel._career_ui.get(id, {}).get("career_editor", {}) if owned else {}
		if draft.get("request", {}).get("action") == "career":
			var projection: Dictionary = panel.model.class_branch_preview(id, draft.plan.changes)
			if not projection.is_empty(): profile = projection
		# Locked routes and tavern offers are browse-only. Never send a talent edit to inspect a leaf.
		profile = profile.duplicate()
		profile.id = route.handler
		profile.base_handler = profile.job
		profile.branch_passive = not route.branch.is_empty()
		profile.ult = int(profile.branch_passive and int(profile.get("breaks", 0)) >= 3)
		var kit: Dictionary = catalog.heroes[route.handler]
		var form := {"visual":route.visual, "name":GameCatalogView.character_title(route.visual)}
		page.preview_form(form, panel.host.character_library, CopyFormat.meta(kit.role, kit.duty))
	var handler := str(profile.get("id", template_key))
	var hero: Dictionary = catalog.heroes.get(handler, catalog.heroes[template_key])
	if panel.state.core_enabled and hero.role == catalog.heroes.cleric.role:
		hero = hero.duplicate(true)
		var basic_key := "support." + handler
		hero.kit.basic = GameText.five_class(basic_key)
		hero.skill_cues.basic = GameText.five_class("support.basic")
		if profile.has("basic_heal_bp"):
			hero.kit.basic = GameText.five_class("support.rate") % String.num(float(profile.basic_heal_bp) / 100.0, 2)
		if handler == "cleric5":
			for key in ["tech", "ult", "passive"]:
				var copy_key := "support." + String(key)
				hero.kit[key] = GameText.five_class(copy_key)
				hero.skill_cues[key] = GameText.five_class(copy_key + "_title")
	if profile.has("base_class_id") and profile.base_class_id != handler:
		hero = hero.duplicate(true)
		var base: Dictionary = catalog.heroes[profile.base_class_id]
		for slot in ["basic", "tech"]:
			if slot == "basic" and profile.has("basic_heal_bp"): continue
			hero.skill_cues[slot] = base.skill_cues[slot]
			hero.kit[slot] = base.kit[slot]
	var options: Array = catalog.branch_options.get(profile.get("base_class_id", ""), [])
	if route.has("effect"):
		hero = hero.duplicate(true)
		hero.skill_cues.tech = route.tech
		hero.kit.tech = CareerTree.technique(profile.job, route.effect)
	elif not previewing:
		hero = with_talent(panel, id, profile, hero)
	var selected: String = editor.preview_slot() if previewing else panel.skill
	var callback: Callable = editor.select_slot if previewing else panel._skill
	page.skills(hero, profile, selected, callback, options)
	if owned and not previewing:
		var header := page.right.find_child("SkillHeader", true, false) as Label
		if header.visible and profile.has("base_class_id") and selected in ["tech", "ult"] and int(profile.get(selected, 0)) == 0:
			UI.set_copy(header, header.text + "  ›")
			header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			Dossier.clickable(header, panel._go_to.bind("level"), GameText.five_class("nav.level"))


static func with_talent(panel: Variant, uid: String, profile: Dictionary, hero: Dictionary) -> Dictionary:
	if not (profile.has("area_cast") or profile.has("double_cast")): return hero
	var tree: Dictionary = panel.model.class_talent_tree(uid)
	for effect: Dictionary in tree.get("effects", []):
		if effect.kind not in ["area_cast", "double_cast"]: continue
		var updated := hero.duplicate(true)
		updated.skill_cues.tech = tree.nodes[effect.source].name
		updated.kit.tech = CareerTree.technique(profile.job, effect)
		return updated
	return hero


static func _preview_talent_form(ranks: Dictionary, panel: Variant, page: Dossier, id: String) -> void:
	if panel.selected != id or not panel.state.five_class.members.has(id): return
	var progress: Dictionary = panel.state.five_class.members[id].merged({"talent_ranks": ranks}, true)
	var branch := str(panel._career_ui.get(id, {}).get("career_editor", {}).get("branch", ""))
	if branch != "":
		var visual: String = panel.catalog.form_trees[branch.get_slice(".", 0)][branch].visual
		page.preview_form({"visual":visual, "name":GameCatalogView.character_title(visual)}, panel.host.character_library)
	else:
		page.preview_form(panel.model.class_appearance(id, progress), panel.host.character_library)


static func career_editor(panel: Variant, page: Dossier, id: String, compare := false, offer: Dictionary = {}) -> CareerTree:
	var data: Dictionary
	if not offer.is_empty():
		var base: String = offer.job
		var root: Dictionary = panel.catalog.form_trees[base][base]
		data = {"revision": 0, "quality": offer.quality, "offer": true, "ui":panel._candidate_career,
			"career":{"base_class_id":base, "branch_id":"", "branches":root.children, "can_specialize":false},
			"talents":{"ranks":{}}}
	else:
		data = panel.model.class_career_data(id, not compare)
		if data.get("pending_class", false):
			panel._text(page.right, GameText.five_class("progression.pending_class"))
			return null
		if data.is_empty(): return null
		if not panel._career_ui.has(id): panel._career_ui[id] = {}
		data.ui = panel._career_ui[id]
	data.mode = "career" if compare else "talents"
	data.overview = panel.section == "level"
	data.library = panel.host.character_library
	data.routes = panel.catalog.form_trees[data.career.base_class_id]
	var career := CareerTree.new()
	career.name = "CareerTree"
	page.right.add_child(career)
	if data.overview:
		career.preview_changed.connect(panel._inspect_form)
	else:
		career.preview_changed.connect(panel._render)
	if offer.is_empty():
		career.navigate.connect(panel._go_to)
		if not compare: career.form_preview.connect(_preview_talent_form.bind(panel, page, id))
		career.confirmed.connect(command.bind(panel, id, int(data.revision), true))
	career.setup(id, data, command.bind(panel, id, int(data.revision), false))
	return career


static func update_balances(purse: HBoxContainer, keys: Array, snap: Dictionary) -> void:
	if purse.get_meta("keys", []) != keys:
		for child in purse.get_children():
			purse.remove_child(child)
			child.queue_free()
		purse.set_meta("keys", keys.duplicate())
		for key: String in keys:
			var amount := Dossier.resource(purse, key, "", Dossier.PINE, 16)
			amount.name = "Balance_" + key
	for i in keys.size():
		var key: String = keys[i]
		var amount := purse.get_child(i).get_child(1) as Label
		var value := CopyFormat.amount_exact(int(snap.get(key, snap.materials.get(key, 0))))
		if amount.text != value: UI.set_copy(amount, value)


static func _amount(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")


static func _camp_income(panel: Variant, parent: Control) -> void:
	var snap: Dictionary = panel.state
	var strip := Dossier.paper(parent, Dossier.PINE, 21, 14)
	Dossier._waves(strip, Color(0.98, 0.86, 0.63, 0.16), 200, 19)
	var stack := Dossier.column(strip, 6)
	var row := Dossier.line(stack, 19)
	Dossier.label(row, GameText.five_class("camp.yield"), &"section", 16, Dossier.BRASS)
	for key: String in ["gold", "wood"]:
		Dossier.resource(row, key, "+" + _amount(snap.rates[key]), Dossier.CREAM, 21, true)
	Dossier.space(row)
	Dossier.label(row, GameText.five_class("camp.offline"), &"caption", 15, Dossier.CREAM)
	var boosts := PackedStringArray()
	var training := int(snap.five_class.buildings.training)
	if training > 0: boosts.append(CopyFormat.meta(panel.catalog.buildings.training[0], panel._building_effect("training", training)))
	for perk: String in ["resident", "pet", "artisan", "elder"]:
		var key := "camp.perk_" + perk
		var bonus := int(snap.production_perks.get(perk, 0))
		if bonus != 0: boosts.append(GameText.five_class(key) % bonus)
	if not boosts.is_empty():
		Dossier.label(stack, "　　 ".join(boosts), &"caption", 14, Dossier.SAGE, true)


static func _gather_choice(panel: Variant, parent: Control, raw: String) -> void:
	var active: bool = panel.state.five_class.gather == raw
	var rate := GameText.five_class("camp.output") % _amount(panel.state.gather_rates[raw])
	var action := GameText.five_class("material.selected" if active else "camp.gather")
	var title := Glossary.resource_name(raw)
	var tile: Button = panel._act(parent, title, "five_gather", raw)
	tile.name = "Gather_" + raw
	tile.accessibility_name = CopyFormat.meta(title, CopyFormat.meta(action, rate))
	UI.set_copy(tile, "")
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(185, 164)
	Dossier.style_button(tile, active)
	var normal := Dossier.surface(Dossier.SAGE if active else Dossier.CREAM, 0, 0)
	Dossier.apply_style(tile, {
		"disabled": normal, "normal": normal,
		"hover": Dossier.surface(Color("#fffdf7"), 0, 0),
		"pressed": Dossier.surface(Dossier.OCHRE, 0, 0, false)
	})
	if active:
		tile.mouse_default_cursor_shape = Control.CURSOR_ARROW
	Dossier._waves(tile, Color(Dossier.LEAF, 0.20 if active else 0.09), 180, 18)
	var art := UI.Icons.texture_at(UI.resource_symbol(raw), 24)
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile.draw.connect(func() -> void:
		var center := Vector2(tile.size.x - 63, tile.size.y - 64)
		tile.draw_circle(center, 43, Color(Dossier.LEAF if active else Dossier.BRASS, 0.10 if active else 0.23), true, -1.0, true)
		tile.draw_texture_rect(art, Rect2(center - Vector2(36, 36), Vector2(72, 72)), false))
	var inset := MarginContainer.new()
	tile.add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.set_margins(inset, 17, 14, 17, 14)
	var stack := Dossier.column(inset, 6)
	var heading := Dossier.line(stack, 10)
	Dossier.label(heading, title, &"heading", 21, Dossier.PINE)
	Dossier.space(heading)
	var badge := Dossier.paper(heading, Dossier.PINE if active else Dossier.OCHRE, 10, 3)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Dossier.label(badge, action, &"section", 14, Dossier.CREAM if active else UI.INK)
	Dossier.space(stack)
	Dossier.label(stack, rate, &"heading", 23, Dossier.LEAF if active else UI.INK)
	var stock := CopyFormat.amount_exact(int(panel.state.materials.get(raw, 0)))
	var stock_row := Dossier.line(stack, 14)
	Dossier.label(stock_row, GameText.five_class("camp.owned") % stock, &"caption", 15, Dossier.MUTED_INK)
	if active:
		panel.gather_label = Dossier.label(stock_row, "", &"caption", 15, Dossier.PINE)
		panel.gather_seconds = -1
		panel._refresh_gather()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in inset.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _exchange_line(panel: Variant, parent: Control, raw: String, target: String, queued: bool) -> void:
	var formula: Array = panel.catalog.materials.exchange[raw][target]
	var have: int = panel.state.materials.get(raw, 0)
	var enough := have >= int(formula[0])
	var slip := Dossier.paper(parent, Dossier.CREAM, 18, 11)
	var row := Dossier.line(slip, 14)
	var input := Dossier.resource(row, raw, CopyFormat.resource_item(raw, int(formula[0])), UI.INK if enough else UI.SEAL, 17)
	input.get_parent().custom_minimum_size.x = 138
	row.add_child(UI.icon_rect("next", 18))
	Dossier.resource(row, target, CopyFormat.resource_item(target, int(formula[1])), Dossier.PINE, 17)
	Dossier.space(row)
	var action := GameText.five_class("camp.more" if queued else "camp.start")
	var button: Button = panel._short_action(row, action, "five_exchange", raw + "@" + target)
	var quote: Dictionary = button.get_meta("growth_offer")
	if button.disabled:
		var reason := str(quote.get("reason", ""))
		if quote.get("code") == "five.resources":
			reason = GameText.five_class("camp.lacking") % CopyFormat.resource_item(raw, int(formula[0]) - have)
		var why := Dossier.label(row, reason, &"caption", 14, UI.SEAL)
		row.move_child(why, -2)
	button.custom_minimum_size.x = 112


static func camp_stock(panel: Variant, parent: Control) -> void:
	var f: Dictionary = panel.state.five_class
	_camp_income(panel, parent)
	var options := Dossier.line(parent, 12)
	options.custom_minimum_size.y = 164
	for raw: String in panel.catalog.materials.slots.values():
		_gather_choice(panel, options, raw)
	var heading := Dossier.line(parent, 15)
	heading.custom_minimum_size.y = 39
	Dossier.label(heading, GameText.five_class("camp.exchange"), &"heading", 20, UI.INK)
	Dossier.space(heading)
	Dossier.label(heading, GameText.five_class("camp.exchange_time") % int(panel.state.exchange_seconds), &"caption", 15, Dossier.MUTED_INK)
	var queue: Array = f.get("exchange_queue", [])
	if not queue.is_empty():
		var receipt := Dossier.paper(parent, Dossier.SAGE, 18, 10)
		var line := Dossier.line(receipt, 16)
		var track := Dossier.column(line, 7)
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.exchange_caption = ""
		panel.exchange_label = Dossier.label(track, "", &"section", 15, Dossier.PINE, true)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.step = 0.1
		bar.custom_minimum_size.y = 7
		Dossier.apply_style(bar, {"background":Dossier.surface(Color(0.13, 0.26, 0.2, 0.12), 0, 0, false), "fill":Dossier.surface(Dossier.LEAF, 0, 0, false)})
		track.add_child(bar)
		panel.exchange_bar = bar
		panel._act(line, GameText.five_class("material.cancel"), "five_cancel_exchange", "")
		panel._process(0.0)
	for raw: String in panel.catalog.materials.slots.values():
		if raw != f.gather:
			_exchange_line(panel, parent, raw, f.gather, not queue.is_empty())
	parent.draw.connect(Dossier._horizon.bind(parent))


static func material_link(panel: Variant, control: Control, raw: String) -> void:
	if panel == null or raw not in ["gold","wood","iron","hide","dust"]: return
	var hint := GameText.five_class("material.camp") if raw in ["gold", "wood"] else GameText.five_class("material.get") % Glossary.resource_name(raw)
	Dossier.clickable(control, panel._push_facility.bind("stock"), hint)


static func _cost(panel: Variant, row: Control, button: Button) -> void:
	var quote: Dictionary = button.get_meta("growth_offer")
	if not quote.ok and quote.get("code") != "five.resources":
		var why := Dossier.label(row, str(quote.get("reason", "")), &"caption", 15, Dossier.MUTED_INK, true)
		why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.move_child(why, 0)
		return
	for key: String in ["gold", "wood"]:
		var price := int(quote.get("cost" if key == "gold" else "wood", 0))
		if price <= 0: continue
		var have := int(panel.state.get(key, 0))
		var text := CopyFormat.amount_exact(price)
		if have < price: text = CopyFormat.amount_exact(have) + " / " + text
		var amount := Dossier.resource(row, key, text, UI.SEAL if have < price else Dossier.PINE, 16)
		var resource := amount.get_parent() as Control
		row.move_child(resource, -2)
		if have < price:
			resource.mouse_filter = Control.MOUSE_FILTER_STOP
			for child: Control in resource.get_children():
				child.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.ResourceHint.set_shortages(resource, {key: price - have})
			material_link(panel, resource, key)
	Dossier.space(row)
	row.move_child(button, -1)


static func camp_build(panel: Variant, parent: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	parent.add_child(grid)
	UI.set_spacing(grid, 14, 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var symbols := {"fire":"camp", "tavern":"recruit", "training":"training", "forge":"forge"}
	for key: String in panel.catalog.buildings:
		var level: int = panel.state.five_class.buildings[key]
		var limit: int = panel.catalog.buildings[key].size() - 1
		var card := Dossier.paper(grid, Dossier.CREAM, 19, 16)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var stack := Dossier.column(card, 10)
		var heading := Dossier.line(stack, 14)
		var stamp := Dossier.paper(heading, Dossier.SAGE if level > 0 else Dossier.OCHRE, 5, 5)
		var art := UI.icon_rect(symbols[key], 24)
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		stamp.add_child(art)
		var title := Dossier.column(heading, 8)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var line := Dossier.line(title)
		Dossier.label(line, panel.catalog.buildings[key][0], &"heading", 21, Dossier.PINE)
		Dossier.space(line)
		Dossier.label(line, "%d / %d" % [level, limit], &"section", 16, Dossier.MUTED_INK)
		var track := Control.new()
		title.add_child(track)
		track.custom_minimum_size.y = 7
		track.draw.connect(_draw_levels.bind(track, level, limit))
		var effect: String = panel._building_effect(key, level)
		if key == "fire" and level < limit: effect = GameText.five_class("camp.party_slots") % int(panel.state.party_cap)
		Dossier.label(stack, effect, &"body", 16, UI.INK, true)
		if level < limit:
			var next: String = panel._building_effect(key, level + 1)
			if key == "fire":
				var now: Dictionary = panel.state.rates
				var future: Dictionary = panel.model.class_hourly_income(level + 1)
				var raw: String = panel.state.five_class.gather
				var gains := PackedStringArray()
				for resource: String in ["wood", raw]:
					if is_equal_approx(float(now[resource]), float(future[resource])): continue
					gains.append(Glossary.resource_name(resource) + " " + CopyFormat.arrow_step(_amount(now[resource]), _amount(future[resource])))
				if not gains.is_empty():
					Dossier.label(stack, GameText.five_class("camp.yields") % "　".join(gains), &"section", 15, Dossier.LEAF, true)
			elif next != panel._building_effect(key, level):
				Dossier.label(stack, GameText.five_class("camp.stats.next") % next, &"section", 15, Dossier.LEAF, true)
			if key == "fire":
				var next_effect := "camp.fire_step.%d" % (level + 1)
				Dossier.label(stack, GameText.five_class(next_effect), &"caption", 15, Dossier.MUTED_INK, true)
		Dossier.space(stack)
		var footer := Dossier.line(stack, 12)
		if level >= limit:
			Dossier.label(footer, GameText.five_class("camp.done"), &"section", 16, Dossier.LEAF)
		else:
			var button: Button = panel._short_action(footer, GameText.five_class("panel.member.10"), "five_build", key)
			button.custom_minimum_size.x = 96
			_cost(panel, footer, button)


static func _draw_levels(track: Control, level: int, limit: int) -> void:
	var step := track.size.x / limit
	for i in limit:
		track.draw_rect(Rect2(floorf(i * step), 0, maxf(1, floorf(step) - 2), 6), Dossier.LEAF if i < level else Color("#e6ddca"))


static func camp_decor(panel: Variant, parent: Control) -> void:
	var gallery := Dossier.column(parent)
	gallery.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gallery.draw.connect(Dossier._horizon.bind(gallery))
	var line := Dossier.line(gallery, 14)
	var decor: Dictionary = panel.state.five_class.get("decor", {})
	var art := {
		"color":UI.Icons.texture_at("achievements/festival_2", 64, &"dark"),
		"chime":preload("res://assets/shop/closeup/prop_suzu_bell.png"),
		"festival":UI.Icons.texture_at("achievements/npc_festival_spirit", 64, &"dark")
	}
	for id: String in ["color", "chime", "festival"]:
		var card := Dossier.paper(line, Dossier.CREAM, 15, 15)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var column := Dossier.column(card, 15)
		var picture := Dossier.paper(column, Dossier.PINE, 0, 23)
		Dossier._waves(picture, Color(0.98, 0.86, 0.63, 0.19), 240, 22)
		var icon := UI.texture_rect(art[id], 139 if id == "chime" else 64)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		picture.add_child(icon)
		var name_key := "camp.item_" + id
		var head := Dossier.line(column)
		Dossier.label(head, GameText.five_class(name_key), &"heading", 21, Dossier.PINE)
		Dossier.space(head)
		var action := GameText.five_class("camp.install")
		if id == "festival":
			Dossier.label(head, GameText.five_class("camp.duration"), &"caption", 14, Dossier.MUTED_INK)
			action = GameText.five_class("camp.light")
		elif decor.has(id):
			Dossier.label(head, GameText.five_class("camp.enabled" if decor[id] else "camp.stored"), &"caption", 14, Dossier.LEAF)
			action = GameText.five_class("camp.hide" if decor[id] else "camp.open")
		var row := Dossier.line(column)
		var button: Button = panel._short_action(row, action, "five_decor", id)
		if decor.has(id) and id != "festival":
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if decor[id]: Dossier.secondary(button)
		else:
			_cost(panel, row, button)


static func drop_panel(panel: Variant, parent: Control) -> void:
	var bar := Dossier.line(parent, 10)
	panel._text(bar, GameText.five_class("drop.instructions")).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go: Button = panel._button(bar, GameText.five_class("drop.travel"), panel._travel_to_expedition)
	go.name = "DropExpedition"
	UI.style_seal_button(go)
	var records := preload("res://scripts/views/residence/certificate_panel.gd").new()
	records.name = "IdleRecords"
	records.library = panel.host.character_library
	records.motion = panel.host.pages.bag.motion_enabled if panel.host.pages.has("bag") else true
	records.record_selected.connect(func(id: String) -> void: panel.idle_selection[0] = id)
	parent.add_child(records)
	records.focus_id = panel.idle_selection.get(0, "")
	records.setup(panel.model, 0, panel.game.perform)


## Target controls only update the quote and attribute deltas. Spending has a single entry point.
static func study(panel: Variant, stack: Control, page: Dossier, uid: String, profile: Dictionary, cap: int) -> void:
	var next := int(profile.level) + 1
	var best: Dictionary = panel._study_quote(uid, 0)
	var controls := HBoxContainer.new()
	UI.set_spacing(controls, 7)
	stack.add_child(controls)
	var picker := SpinBox.new()
	picker.name = "StudyTargetInput"
	picker.min_value = next
	picker.max_value = cap
	picker.value = panel._study_target
	# Step with the adjacent buttons and keep the number directly editable.
	picker.custom_minimum_size.x = 64
	Dossier.apply_style(picker, {}, {}, {
		"set_min_buttons_width_from_icons": 0, "buttons_width": 0, "field_and_buttons_separation": 0,
	})
	picker.self_modulate = Color.TRANSPARENT  # Hide arrow pixels drawn outside the zero-width stepper.
	var amount := picker.get_line_edit()
	amount.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.virtual_keyboard_enabled = false
	Dossier.apply_style(amount, {"normal": Dossier.surface(Dossier.SAGE, 6, 5, false)}, {"font_color": Dossier.PINE})
	UI.Typography.apply(amount, &"heading", 21)
	picker.accessibility_name = GameText.five_class("study.target_label")
	var less: Button = panel._button(controls, "−", func() -> void: picker.value -= 1)
	controls.add_child(picker)
	var more: Button = panel._button(controls, "+", func() -> void: picker.value += 1)
	for step: Button in [less, more]:
		Dossier.secondary(step)
		step.custom_minimum_size = Vector2(40, 40)
		UI.Typography.apply(step, &"heading", 21)
	var maximum: Button = panel._button(controls, GameText.five_class("study.max"), func() -> void: picker.value = best.get("target", next))
	maximum.name = "StudyMaxButton"
	Dossier.secondary(maximum)
	if next == cap:
		for step: Control in [less, picker, more, maximum]:
			step.hide()
		Dossier.label(controls, CopyFormat.level_step(int(profile.level), next), &"heading", 18, Dossier.PINE)
	var quote := Dossier.label(controls, "", &"section", 15, UI.INK, true)
	quote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quote.name = "StudyQuote"
	var action := Button.new()
	action.name = "StudyTargetButton"
	action.custom_minimum_size = Vector2(148, 46)
	controls.add_child(action)
	UI.style_seal_button(action)
	UI.Typography.apply(action, &"heading", 18)
	action.set_meta("growth_action", "five_study")
	action.pressed.connect(func() -> void:
		if action.disabled or panel.selected != uid or not action.is_inside_tree(): return
		var live: Dictionary = action.get_meta("study_quote")
		panel._perform_study(uid, int(action.get_meta("study_requested")), int(live.target), action.text, live))
	var refresh := func(value: float) -> void:
		var requested := clampi(roundi(value), next, cap)
		panel._study_target = requested
		var offer: Dictionary = panel._study_quote(uid, requested)
		var ok := bool(offer.get("ok", false))
		var target := int(offer.get("target", next))
		less.disabled = requested <= next
		more.disabled = not best.get("ok", false) or requested >= int(best.get("target", cap))
		maximum.disabled = not best.get("ok", false) or requested == int(best.get("target", next))
		action.disabled = not ok
		action.set_meta("growth_target", "%s@%d" % [uid, target])
		action.set_meta("study_quote", offer)
		action.set_meta("study_requested", requested)
		var caption := GameText.five_class("study.to_target") % CopyFormat.level(target) if ok else GameText.five_class("study.one")
		UI.set_copy(action, caption)
		var text: String
		if not ok:
			text = panel._study_reason(offer.code)
		elif target < requested:
			text = GameText.five_class("study.quote_partial") % [CopyFormat.level(target), int(offer.cost)]
		else:
			text = GameText.five_class("study.quote") % int(offer.cost)
		UI.set_copy(quote, text)
		UI.set_ink(quote, UI.GREEN if ok and target == requested else UI.SEAL)
		page.preview_stats(profile, panel.model.class_level_preview(uid, target if ok else next))
	picker.value_changed.connect(refresh)
	refresh.call(picker.value)


static func prepare_skill_lesson(panel: Variant, slot: String, first_point: bool) -> void:
	var highest := -1
	for uid: String in panel.model.state.five_class.members:
		if first_point:
			var hero: Dictionary = panel.model.member_by_id(uid)
			if int(hero.get("level", 1)) < 10 or not GameCatalogView.career_has_talents(str(hero.get("archetype", ""))): continue
			if highest < 0:
				panel.selected = uid
				highest = 0
			var tree: Dictionary = panel.model.class_talent_tree(uid)
			if CareerTree.available_points(tree, "basic") > 0:
				panel.selected = uid
				break
		else:
			var stage := int(panel.model.state.five_class.members[uid].get("breaks", 0))
			if stage > highest:
				highest = stage
				panel.selected = uid
	var session: Dictionary = panel._career_ui.get(panel.selected, {})
	session["lesson_slot"] = slot
	panel._career_ui[panel.selected] = session


static func prepare_gear_lesson(panel: Variant, feature: String) -> void:
	panel._gear_entry = ""
	var f: Dictionary = panel.model.state.five_class
	var slot := "weapon"
	if feature == "enhance":
		for uid: String in f.members:
			var items: Dictionary = f.members[uid].items
			for key: String in items:
				if not str(items[key]).is_empty():
					panel.selected = uid
					slot = key
					panel.tab = 1
					panel._gear_ui[uid] = {"tab":"Improve", "slot":slot, "item":items[key]}
					return
	panel._gear_ui[panel.selected] = {"tab":"Equip", "slot":slot}
