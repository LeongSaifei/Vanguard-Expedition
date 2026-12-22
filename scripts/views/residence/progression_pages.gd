extends RefCounted
## Route requests from the current member and bind confirmations to the displayed revision.
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


# The purse is independent of these pages. Keep the live controls only when
# their data stayed unchanged. Legacy recipes and level offers display balances.
static func can_reuse(panel: Variant, next: Dictionary) -> bool:
	if panel.tab != 0 or panel.section not in ["skills", "squad", "talents", "gear"]:
		return false
	if panel.section == "gear":
		for balance: String in ["materials", "gold", "payments"]:
			if panel.state.get(balance) != next.get(balance): return false
	var prev: Dictionary = panel.state
	if not prev.has("five_class") or not next.roster.has(panel.selected):
		return false
	for key: String in ["roster", "party", "party_b", "party_cap", "core_enabled", "unlocked", "cleared"]:
		if prev.get(key) != next.get(key):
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
	if bar == null or bar.has_node("BagWarehouse"): return
	var button := preload("res://scripts/views/shop_bag/bag_desk_chrome.gd").ChestDrawerTab.new()
	button.name = "BagWarehouse"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_copy(button, GameText.five_class("nav.warehouse"))
	button.motion_enabled = bag.motion_enabled
	button.pressed.connect(open_warehouse)
	bar.add_child(button)


static func gear(panel: Variant, parent: Control) -> void:
	var info: Dictionary = panel.model.class_workshop_data(panel.selected)
	if not panel._gear_ui.has(panel.selected):
		panel._gear_ui[panel.selected] = {}
	var snap: Dictionary = panel.state.duplicate()
	snap.merge(info, true)
	snap.ui = panel._gear_ui[panel.selected]
	if not panel._gear_entry.is_empty() or not snap.ui.has("tab"):
		var target: String = panel._gear_entry if panel._gear_entry != "" else "Equip"
		if target == "Craft": target = "Forge" if info.guided else "Basic"
		if snap.ui.get("tab") != target:
			snap.ui.merge({"tab":target, "item":"", "marked":{}, "page":0}, true)
			for key in ["notice", "editing", "changing", "resume", "basic_mode", "recent"]:
				snap.ui.erase(key)
		panel._gear_entry = ""
	var workshop := preload("res://scripts/views/residence/gear/gear_workshop.gd").new()
	workshop.name = "GearWorkshop"
	workshop.member_panel = panel
	parent.add_child(workshop)
	workshop.setup(snap, command.bind(panel, panel.selected, int(info.revision), false),
		command.bind(panel, panel.selected, int(info.revision), true))


static func show_stats(panel: Variant, page: Dossier, id: String, profile: Dictionary) -> void:
	var projected: Dictionary = panel.model.class_recruit_profile(id, true)
	if int(profile.level) >= int(profile.get("level_cap", 0)) and not projected.is_empty():
		var offer: Dictionary = panel.model.availability("five_break", id)
		var target := int(offer.get("after_level", profile.level))
		projected = panel.model.class_level_preview(id, target) if target > int(profile.level) else {}
	page.stats(profile, projected)


static func next_action(panel: Variant, page: Dossier, profile: Dictionary) -> void:
	var member: Dictionary = panel.state.five_class.members[panel.selected]
	var quality := int(profile.get("quality", 0))
	var route := "quality"
	var caption := ""
	var reward := ""
	var icon := "combat/skill"
	var ready := true
	if not member.get("aptitude_pending", {}).is_empty():
		reward = GameText.five_class("quality.pending")
		caption = GameText.five_class("quality.resolve")
	elif quality >= 2 and not profile.get("branch_passive", false):
		route = "skills"
		reward = GameText.five_class("quality.no_branch")
		caption = GameText.five_class("quality.action_career")
	else:
		var points := 0
		if quality > 0:
			var tree: Dictionary = panel.model.class_talent_tree(panel.selected)
			points = int(tree.get("available", 0))
			if not profile.get("branch_passive", false):
				var capacity := 0
				for node: Dictionary in tree.get("nodes", {}).values():
					if node.tree == "common": capacity += int(node.max_rank)
				if int(tree.get("spent", 0)) >= capacity: points = 0
		if points > 0:
			route = "talents"
			icon = "combat/inscription"
			reward = GameText.five_class("quality.assign") % points
			caption = GameText.five_class("quality.next_points")
		elif quality < Dossier.TIER_KEYS.size() - 1:
			var quote: Dictionary = panel._apt_quote(panel.selected, "promotion", [], int(member.get("aptitude_revision", 0)))
			ready = quote.ok
			var next := GameText.five_class(Dossier.TIER_KEYS[quality + 1])
			var step_key := "quality.step.%d" % (quality + 1)
			reward = GameText.five_class(step_key)
			if quote.has("stones"):
				reward = CopyFormat.meta(reward, GameText.five_class("quality.price") % [panel.state.five_class.promotion_stones, quote.stones])
			caption = GameText.five_class("quality.promote") % next
		else:
			return
	var tile := Dossier.paper(page.right, Dossier.SAGE if ready else UI.PAPER_WARM, 18, 14)
	var line := HBoxContainer.new()
	tile.add_child(line)
	UI.set_spacing(line, 10)
	line.add_child(UI.icon_rect(icon, 20))
	var detail := Dossier.label(line, reward, &"section", 16, UI.INK)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button: Button = panel._button(line, caption, panel._go_to.bind(route))
	button.name = "NextGrowth"
	button.custom_minimum_size = Vector2(148, 38)
	if ready:
		Dossier.style_button(button)
		Dossier.apply_style(button, {
			"normal": Dossier.surface(Dossier.PINE, 14, 7), "hover": Dossier.surface(Dossier.LEAF, 14, 7),
		}, {"font_color": UI.IVORY, "font_hover_color": UI.IVORY, "font_focus_color": UI.IVORY})
	else:
		Dossier.style_button(button)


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
		var team := GameText.five_class("drop.team0" if source.team == 0 else "drop.team1")
		message = GameText.five_class("quality.active_source") % [team, source.stage]
	if missing > 0: reason = GameText.five_class("quality.short") % [material, missing]
	UI.set_copy(detail, CopyFormat.meta(reason, message))
	if source.has("id"):
		panel._button(line, GameText.five_class("quality.idle"), func() -> void:
			panel.drop_team = source.team
			panel.idle_selection[source.team] = source.id
			panel._push_facility("idle"))
	else:
		panel._button(line, GameText.five_class("quality.go") % source.stage, panel._travel_to_expedition.bind(source.stage_id))


static func squad(panel: Variant, parent: Control, uid: String, profile: Dictionary) -> void:
	var idle: Dictionary = panel.model.class_idle_assignment(uid)
	for i in 2:
		var team: Array = panel.state.party if i == 0 else panel.state.party_b
		var active: bool = uid in team
		var card := Dossier.paper(parent, Dossier.CREAM if not active else Dossier.SAGE, 16, 14)
		var stack := VBoxContainer.new()
		card.add_child(stack)
		UI.set_spacing(stack, 10)
		var top := HBoxContainer.new()
		UI.set_spacing(top, 8)
		stack.add_child(top)
		top.add_child(UI.texture_rect(UI.Icons.team_banner(i, 22, active), 22))
		var title := GameText.five_class("drop.team0" if i == 0 else "drop.team1")
		var heading := Dossier.label(top, title, &"heading", 19, UI.INK)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == 1 and not panel.model.second_squad_open():
			Dossier.label(stack, GameText.five_class("drop.squad_locked"), &"body", 14, UI.MUTED)
			continue
		var action := GameText.five_class("panel.member.5" if active else "panel.member.6")
		var change: Button = panel._act(top, action + title, "party", uid + "@" + str(i))
		if not active and not change.disabled: UI.style_seal_button(change)
		else: Dossier.secondary(change)
		if change.disabled:
			change.accessibility_description = change.text
			UI.set_copy(change, action + title)
			change.custom_minimum_size.x = 0
			if not active and (uid in panel.state.party or uid in panel.state.party_b):
				change.hide()
		var capacity := maxi(team.size(), int(panel.state.party_cap))
		var slots := HBoxContainer.new()
		stack.add_child(slots)
		UI.set_spacing(slots, 10)
		var bench := GridContainer.new()
		bench.name = "Reserve%d" % i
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
				tile.name = "EmptySlot%d_%d" % [i, index]
				tile.accessibility_name = hint
				Dossier.clickable(tile, toggle_bench.bind(panel, bench, i, hint), hint)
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
		if active or idle.get("team") == i:
			var status := GameText.five_class("squad.ready")
			if idle.get("team") == i: status = GameText.five_class("squad.running") % [idle.stage, idle.xp]
			Dossier.label(stack, status, &"caption", 14, UI.GREEN, true)
	if profile.get("id", "") in ["s8", "cleric4"]:
		guard_picker(panel, parent, uid, profile.get("guard", ""))
	var recruit: Button = panel._button(panel._row(parent), GameText.five_class("squad.hire"), panel._push_facility.bind("market"))
	Dossier.style_button(recruit)
	UI.button_icon(recruit, "recruit", 18)


static func toggle_bench(panel: Variant, bench: GridContainer, team: int, action: String) -> void:
	if bench.visible:
		bench.hide()
		return
	for other: Control in panel.content.find_children("Reserve*", "GridContainer", true, false):
		other.hide()
	bench.show()
	if bench.get_child_count() > 0: return
	var unavailable := ""
	for id: String in panel.state.roster:
		if id in panel.state.party or id in panel.state.party_b: continue
		var target := id + "@" + str(team)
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
	if not bench.is_visible_in_tree() or id in panel.state.party or id in panel.state.party_b: return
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
	var draft: Dictionary = panel._career_ui.get(id, {}).get("career_editor", {}) if owned else {}
	var previewing: bool = draft.get("request", {}).get("action") == "career" and draft.get("revision") == panel.state.five_class.get("progression", {}).get("revision", 0)
	if previewing:
		var preview: Dictionary = panel.model.class_branch_preview(id, draft.plan.changes)
		if not preview.is_empty():
			profile = preview
			Dossier.label(page.right, GameText.career_tree("preview") % catalog.heroes[profile.id].duty, &"section", 15, UI.SEAL).name = "BranchPreview"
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
	page.skills(hero if previewing else with_talent(panel, id, profile, hero), profile, panel.skill, panel._skill)
	if owned:
		var header := page.right.find_child("SkillHeader", true, false) as Label
		var quality := int(profile.get("quality", 0))
		var need_grade: bool = panel.skill == "tech" and quality < 1 or panel.skill == "ult" and quality < 3
		var improving: bool = panel.skill in ["tech", "ult"] and int(profile.get(panel.skill, 0)) in [2, 3, 4]
		if not previewing and profile.has("base_class_id") and header.visible and (need_grade or improving):
			UI.set_copy(header, header.text + "  ›")
			header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			Dossier.clickable(header, panel._go_to.bind("quality"), GameText.five_class("nav.quality"))
		career_editor(panel, page.right, id, true)


static func with_talent(panel: Variant, uid: String, profile: Dictionary, hero: Dictionary) -> Dictionary:
	if not (profile.has("area_cast") or profile.has("double_cast")): return hero
	var tree: Dictionary = panel.model.class_talent_tree(uid)
	for effect: Dictionary in tree.get("effects", []):
		if effect.kind not in ["area_cast", "double_cast"]: continue
		var updated := hero.duplicate(true)
		updated.skill_cues.tech = tree.nodes[effect.source].name
		updated.kit.tech = preload("res://scripts/views/residence/career/career_tree.gd").technique(profile.job, effect)
		return updated
	return hero


static func career_editor(panel: Variant, parent: Control, id: String, compare := false) -> void:
	var data: Dictionary = panel.model.class_career_data(id, not compare)
	if data.get("pending_class", false):
		panel._text(parent, GameText.five_class("progression.pending_class"))
	elif not data.is_empty():
		if not panel._career_ui.has(id):
			panel._career_ui[id] = {}
		data.ui = panel._career_ui[id]
		data.mode = "career" if compare else "talents"
		var career := preload("res://scripts/views/residence/career/career_tree.gd").new()
		career.name = "CareerTree"
		parent.add_child(career)
		career.navigate.connect(panel._go_to)
		career.preview_changed.connect(panel._render)
		career.confirmed.connect(command.bind(panel, id, int(data.revision), true))
		career.setup(id, data, command.bind(panel, id, int(data.revision), false))

static func drop_panel(panel: Variant, parent: Control) -> void:
	var bar: Control = panel._row(parent)
	panel._button(bar, GameText.five_class("drop.travel"), panel._travel_to_expedition).name = "DropExpedition"
	for team in 2:
		var button: Button = panel._button(bar, GameText.five_class("drop.team0") if team == 0 else GameText.five_class("drop.team1"), choose_team.bind(panel, team))
		button.disabled = team == panel.drop_team
	var records := preload("res://scripts/views/residence/certificate_panel.gd").new()
	records.name = "IdleRecords"
	parent.add_child(records)
	records.setup(panel.model, panel.drop_team, panel.game.perform, panel.idle_selection)
	if int(panel.state.five_class.assignments[panel.drop_team]) < 0:
		panel._text(parent, GameText.five_class("drop.inactive"))
	var view := preload("res://scripts/views/residence/stage_drop_panel.gd").new()
	parent.add_child(view)
	view.setup(panel.model.class_drop_data(panel.drop_team), panel._use.bind(GameText.five_class("drop.updated")))


static func choose_team(panel: Variant, team: int) -> void:
	panel.drop_team = team
	panel._render()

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
