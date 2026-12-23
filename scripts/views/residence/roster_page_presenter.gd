class_name RosterPagePresenter
extends RefCounted
## Roster grid filtering/sorting, Residence Hall partitioning, hero detail sheet, and gear growth presenter.
## Stateless collaborator operating on ResidencePage (zero RefCounted back-references).

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


static func card_state(member_id: String, data: Dictionary, owned: bool) -> String:
	if owned:
		return ""
	if member_id.is_empty() or data.is_empty():
		return "unimplemented"
	if not bool(data.get("unlocked", true)):
		return "locked"
	return ""


static func team_label_of(presentation: Dictionary, id: String) -> String:
	for row in presentation.get("teams", []):
		if Array(row.get("ids", [])).has(id):
			return str(row.get("label", ""))
	if presentation.get("party", []).has(id):
		return Glossary.team_name(0)
	return ""


static func card_status(presentation: Dictionary, state: String, data: Dictionary) -> String:
	match state:
		"unimplemented":
			return GameText.residence_ui("roster_page_presenter.card_status")
		"locked":
			return GameText.residence_ui("roster_page_presenter.card_status_2")
		_:
			if bool(data.get("owned", false)):
				var team_label := team_label_of(presentation, str(data.hero.id))
				return CopyFormat.meta(CopyFormat.level(int(data.member.level)), team_label)
			return GameText.residence_ui("roster_page_presenter.card_status_3") if not data.is_empty() else ""


static func bind_availability(button: Button, reason: Control, result: Dictionary) -> void:
	button.disabled = not result.ok
	if reason.has_method("set_value"):
		reason.set_value(str(result.reason))
	else:
		UI.set_copy(reason, str(result.reason))


static func refresh_roster(view: Control) -> void:
	var refs: Dictionary = view.refs
	if not refs.has("search"):
		return
	var presentation: Dictionary = view.presentation
	var count := 0
	var query: String = refs.search.text.strip_edges().to_lower()
	for visual_id in view.roster_cards:
		var member_id := str(view.visual_members.get(visual_id, ""))
		var data: Dictionary = presentation.members.get(member_id, {})
		var owned := bool(data.get("owned", false))
		var button: Button = view.roster_cards[visual_id]
		var title: String = view.character_library.title(visual_id)
		var group: String = view.character_library.group_title(visual_id)
		var state := card_state(member_id, data, owned)
		UI.set_copy(button.caption, title)
		button.set_status(card_status(presentation, state, data))
		button.member_id = member_id
		button.owned = owned
		button.preview.modulate = view.LOCKED_TINT if not state.is_empty() else Color.WHITE
		button.cover.modulate = button.preview.modulate
		button.set_pressed_no_signal(view.selected_visual == visual_id)
		var haystack: String = title + group + str(visual_id)
		if not member_id.is_empty():
			var hero_search: Dictionary = data.get("hero", {})
			haystack += String(hero_search.get("name", "")) + String(hero_search.get("job", "")) + String(hero_search.get("design_role", "")) + String(hero_search.get("duty", ""))
		var matches: bool = query.is_empty() or haystack.to_lower().contains(query)
		button.visible = matches and (view.roster_filter == 0 or (owned and (
			view.roster_filter == 1 or view._member_team(member_id) < 0)))
		if button.visible:
			if button.preview.visual_id.is_empty():
				# The opaque hall covers the legacy index. Keep its card identity
				# and thumbnail without loading a full animation set per entry.
				refs.roster_browser.index_view.prepare_card(view.character_library, visual_id, false, true)
			count += 1

	var buckets := [[], [], []]
	for visual_id in view.roster_cards:
		var member_id := str(view.visual_members.get(visual_id, ""))
		var data: Dictionary = presentation.members.get(member_id, {})
		var owned := bool(data.get("owned", false))
		var tier := 0 if owned else (1 if not member_id.is_empty() else 2)
		buckets[tier].append(view.roster_cards[visual_id])
	var slot_index := 0
	for bucket in buckets:
		for card in bucket:
			if card.get_index() != slot_index:
				refs.roster_grid.move_child(card, slot_index)
			slot_index += 1

	refs.roster_browser.set_has_results(count > 0)
	refs.selection_empty.visible = count == 0
	refs.roster_empty.visible = false
	UI.set_copy(refs.roster_empty, GameText.residence_ui("roster_page_presenter.refresh_roster.refs_roster_empty_text"))
	UI.set_copy(refs.roster_count, GameText.residence_ui("roster_page_presenter.refresh_roster.refs_roster_count_text") % count)
	refs.roster_count.mouse_filter = Control.MOUSE_FILTER_PASS
	refs.roster_browser.update_page_number(view.selected_visual)

	var hall_owned: Array = []
	var hall_other: Array = []
	for visual_id in view.roster_cards:
		var member_id := str(view.visual_members.get(visual_id, ""))
		var data: Dictionary = presentation.members.get(member_id, {})
		var owned := bool(data.get("owned", false))
		var title: String = view.character_library.title(visual_id)
		var group: String = view.character_library.group_title(visual_id)
		var state := card_state(member_id, data, owned)
		var haystack: String = title + group + str(visual_id)
		if not member_id.is_empty():
			var hs: Dictionary = data.get("hero", {})
			haystack += String(hs.get("name", "")) + String(hs.get("job", "")) + String(hs.get("design_role", "")) + String(hs.get("duty", ""))
		if not query.is_empty() and not haystack.to_lower().contains(query):
			continue
		var entry := {
			"visual_id": str(visual_id),
			"member_id": member_id,
			"name": String(data.get("hero", {}).get("name", title)) if not member_id.is_empty() else title,
			"owned": owned,
			"level": int(data.get("member", {}).get("level", 1)) if owned else 1,
			"state": state,
			"status": card_status(presentation, state, data),
			"sort_rank": 0 if owned else (1 if state.is_empty() else (2 if state == "locked" else 3)),
		}
		if owned:
			hall_owned.append(entry)
		else:
			hall_other.append(entry)
	hall_owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.sort_rank) < int(b.sort_rank))
	hall_other.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.sort_rank) < int(b.sort_rank))
	var unlocked_fl := int(presentation.get("residence_floors_unlocked", 1))
	var next_fl_camp := int(presentation.get("residence_next_floor_camp", -1))
	view.present_hall(view.character_library, hall_owned, hall_other, view.selected_visual, unlocked_fl, next_fl_camp)
	refs.roster_browser.adapt_layout()


static func keep_selection_visible(view: Control) -> void:
	var first_visible := ""
	for child in view.refs.roster_grid.get_children():
		if not child.visible:
			continue
		for visual_id in view.roster_cards:
			if view.roster_cards[visual_id] == child:
				first_visible = str(visual_id)
				break
		if not first_visible.is_empty():
			break
	if first_visible.is_empty():
		return
	if view.roster_cards.has(view.selected_visual) and view.roster_cards[view.selected_visual].visible:
		return
	view.selected_visual = first_visible
	if view.visual_members.has(first_visible):
		view.selected_hero = str(view.visual_members[first_visible])
	for id in view.roster_cards:
		view.roster_cards[id].set_pressed_no_signal(id == view.selected_visual)
	refresh_details(view)
	view._refresh_talent()
	view._refresh_progression()
	refresh_equipment(view)


static func refresh_details(view: Control) -> void:
	if not view.character_library.entries.has(view.selected_visual):
		return
	var refs: Dictionary = view.refs
	var presentation: Dictionary = view.presentation
	refs.roster_browser.show_character(view.character_library, view.selected_visual)
	UI.set_copy(refs.training_title, GameText.residence_ui("roster_page_presenter.refresh_details.refs_training_title_text"))
	refs.hero_portrait.modulate = Color.WHITE
	if not view.visual_members.has(view.selected_visual):
		refs.upgrade.icon = null
		UI.set_copy(refs.hero_name, view.character_library.title(view.selected_visual))
		UI.set_copy(refs.hero_role, GameText.residence_ui("roster_page_presenter.refresh_details.refs_hero_role_text") % view.character_library.group_title(view.selected_visual))
		refs.roster_browser.level_badge.hide()
		for value in refs.stat_values.values():
			UI.set_copy(value, "—")
		refs.hero_move.hide()
		UI.set_copy(refs.member_status, GameText.residence_ui("roster_page_presenter.card_status"))
		refs.upgrade_preview.set_value("")
		UI.set_copy(refs.hero_reason, GameText.residence_ui("roster_page_presenter.refresh_details.refs_hero_reason_text"))
		UI.set_copy(refs.upgrade, GameText.residence_ui("roster_page_presenter.refresh_details.refs_upgrade_text"))
		refs.upgrade.disabled = true
		return
	view.selected_hero = str(view.visual_members[view.selected_visual])
	var data: Dictionary = presentation.members[view.selected_hero]
	var hero: Dictionary = data.hero
	var member: Dictionary = data.member
	var owned: bool = data.owned
	refs.upgrade.icon = null
	UI.set_copy(refs.training_title, GameText.residence_ui("roster_page_presenter.refresh_details.refs_training_title_text_2") % int(member.level) if owned else GameText.residence_ui("roster_page_presenter.refresh_details.refs_training_title_text_3"))
	var stats: Dictionary = data.stats
	UI.set_copy(refs.hero_name, str(hero.name))
	UI.set_copy(refs.hero_role, CopyFormat.meta(hero.design_role, hero.get("duty", "")) if hero.has("design_role") else Glossary.job_name(String(data.archetype)))
	refs.roster_browser.level_badge.visible = owned
	refs.roster_browser.level_badge.set_level(int(member.get("level", 1)))
	for attribute in refs.stat_values:
		UI.set_copy(refs.stat_values[attribute], GameText.residence_ui("roster_page.present_equip_tiles.val_lbl_text_2") % stats[attribute] if attribute == "interval" else str(int(stats[attribute])))
	var team_label := team_label_of(presentation, view.selected_hero)
	UI.set_copy(refs.member_status, CopyFormat.meta(GameText.residence_ui("roster_page_presenter.refresh_details.refs_member_status_text"), team_label) if not team_label.is_empty() else (GameText.residence_ui("roster_page_presenter.refresh_details.refs_member_status_text_2") if owned else GameText.residence_ui("roster_page_presenter.card_status_3")))
	UI.set_copy(refs.hero_move, str(hero.skill))
	refs.hero_move.visible = not refs.hero_move.text.is_empty()
	if not owned and not bool(data.get("unlocked", true)):
		UI.set_copy(refs.member_status, GameText.residence_ui("roster_page_presenter.card_status_2"))
		UI.set_copy(refs.upgrade, GameText.residence_ui("roster_page_presenter.card_status_2"))
		refs.upgrade.icon = null
		refs.upgrade.disabled = true
		refs.upgrade_preview.set_value("")
		UI.set_copy(refs.hero_reason, CopyFormat.meta(String(data.unlock_text), String(data.unlock_hint)))
		return
	var action := "upgrade" if owned else "recruit"
	var available: Dictionary = data.actions[action]
	UI.set_copy(refs.upgrade, GameText.residence_ui("roster_page.present_growth_feedback") % (int(member.level) + 1) if owned else GameText.residence_ui("roster_page_presenter.refresh_details.refs_upgrade_text_2"))
	if owned and data.level_at_limit:
		var wall := int(data.get("level_cap", 40))
		var ceiling := int(presentation.get("level_cap_max", 40))
		UI.set_copy(refs.upgrade, GameText.residence_ui("roster_page_presenter.refresh_details.refs_upgrade_text_3") if wall >= ceiling else (GameText.residence_ui("roster_page_presenter.refresh_details") if bool(presentation.get("camp_at_maximum", false)) else GameText.residence_ui("roster_page_presenter.refresh_details_2")))
	var price := GameText.residence_ui("roster_page_presenter.refresh_details.refs_upgrade_preview_text", true) % view._number(int(available.cost))
	refs.upgrade_preview.set_value("" if owned and data.level_at_limit else price)
	bind_availability(refs.upgrade, refs.hero_reason, available)


static func refresh_equipment(view: Control) -> void:
	var refs: Dictionary = view.refs
	var presentation: Dictionary = view.presentation
	refs.roster_browser._sync_identity()
	var id := str(view.visual_members.get(view.selected_visual, ""))
	var data: Dictionary = presentation.members.get(id, {})
	refs.gear_panel.visible = bool(data.get("owned", false))
	if not refs.gear_panel.visible:
		refs.forge.disabled = true
		refs.roster_browser.present_growth(data, int(presentation.get("gold", 0)), bool(presentation.get("camp_at_maximum", false)))
		return
	UI.set_copy(refs.gear_title, GameText.residence_ui("roster_page.present_growth.equipment_readout_text_2") % CopyFormat.level(int(data.member.gear)))
	var offer: Dictionary = data.actions.forge
	if not data.gear_at_limit:
		refs.forge_preview.set_value(GameText.residence_ui("roster_page_presenter.refresh_equipment.refs_forge_preview_text", true) % [
			view._number(int(offer.gold_cost)), CopyFormat.resource_icon(String(data.material)), view._number(int(offer.cost))])
	else:
		refs.forge_preview.set_value("")
	UI.set_copy(refs.forge, GameText.residence_ui("roster_page_presenter.refresh_equipment.refs_forge_text") % CopyFormat.level(int(data.member.gear) + 1) if not data.gear_at_limit else GameText.residence_ui("roster_page_presenter.refresh_equipment.refs_forge_text_2"))
	bind_availability(refs.forge, refs.forge_reason, offer)
	refs.forge_reason.visible = not data.gear_at_limit and not str(offer.reason).is_empty()
	refs.roster_browser.present_growth(data, int(presentation.get("gold", 0)), bool(presentation.get("camp_at_maximum", false)))
