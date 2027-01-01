extends RefCounted

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Projects volume entries into directory cards, counts and navigation.


const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const Growth = preload("res://scripts/views/residence/career/growth_path.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const CodexIcons = preload("res://scripts/views/codex/codex_icons.gd")
const CodexContract = preload("res://scripts/contracts/codex_contract.gd")


static func bind_members(host: Control, presentation: Dictionary) -> void:
	if presentation.has("visual_members"):
		host.visual_members = presentation.visual_members.duplicate()
		return
	var members: Dictionary = presentation.get("members", {})
	if members.is_empty(): return
	host.visual_members.clear()
	for id: String in members:
		var visual := str(members[id].get("hero", {}).get("visual_id", ""))
		if not visual.is_empty(): host.visual_members[visual] = id


static func _load_catalogs(host: Control) -> void:
	host.almanac = GameCatalogView.character_profiles()
	for hero in GameCatalogView.heroes():
		host.visual_members[String(hero.visual_id)] = String(hero.id)

	var m_play  := GameCatalogView.codex_playable_monster_ids()
	var m_up: Array[String] = []
	for role in host.library.roles("Monsters"):
		var id  := String(role.id)
		if not m_play.has(id):
			m_up.append(id)
	m_up.sort()
	host.playable_order["monsters"] = m_play.duplicate()
	host.upcoming_order["monsters"] = m_up
	host.volume_order["monsters"] = m_play + m_up

	var roots := GameCatalogView.codex_playable_human_ids()
	var routes: Array[String] = []
	for visual: String in roots:
		var base := GameCatalogView.career_key_for_visual(visual)
		var forms := GameCatalogView.career_routes(base)
		host.career_forms[base] = forms
		for form: Dictionary in forms.values(): routes.append(form.visual)
	host.playable_order["humans"] = roots
	host.upcoming_order["humans"] = []
	host.volume_order["humans"] = routes

	var n_play  := GameCatalogView.neighbor_ids()
	host.playable_order["neighbors"] = n_play.duplicate()
	host.upcoming_order["neighbors"] = []
	host.volume_order["neighbors"] = n_play.duplicate()


static func _available_lineages(host: Control, volume: String, include_upcoming: bool) -> Array[String]:
	var out: Array[String] = []
	for id in host.playable_order.get(volume, []):
		var g  := GameCatalogView.character_group_id(String(id))
		if not g.is_empty() and not out.has(g):
			out.append(g)
	if include_upcoming:
		for id in host.upcoming_order.get(volume, []):
			var g  := GameCatalogView.character_group_id(String(id))
			if not g.is_empty() and not out.has(g):
				out.append(g)
	return out


static func _rebuild_lineage_bar(host: Control) -> void:
	if host._brush_tween != null:
		host._brush_tween.kill()
	host._brush_progress = 1.0
	for child in host.lineage_bar.get_children():
		host.lineage_bar.remove_child(child)
		child.queue_free()
	host.lineage_buttons.clear()
	var is_book: bool = host.active_volume == CodexContract.VOLUME_HUMANS
	host.lineage_bar.get_parent().visible = not is_book
	host.tally_label.visible = not is_book
	if is_book: return
	_add_lineage_button(host, "", GameText.codex_ui("achievement_page.ready"))
	if host.active_volume == "neighbors":
		for g in GameCatalogView.NPC_GROUPS:
			_add_lineage_button(host, String(g), GameCatalogView.neighbor_group_label(String(g)))
		_sync_lineage_pressed(host)
		return
	var groups  = _available_lineages(host, host.active_volume, host.rumors_expanded)
	if not host.active_lineage.is_empty() and not groups.has(host.active_lineage):
		host.active_lineage = ""
	for group in groups:
		var title := GameCatalogView.character_group_label(group)
		_add_lineage_button(host, group, title)
	_sync_lineage_pressed(host)


static func _seal_icon_for_group(group: String) -> String:
	match group:
		"": return "all"
		"resident": return "camp"
		"artisan": return "craft"
		"elder": return "guest"
		"pet": return "pets"
		_: return group


static func _add_lineage_button(host: Control, group: String, title: String) -> void:
	var btn  := Button.new()
	btn.name = "Lineage_" + ("All" if group.is_empty() else group)
	CodexIcons.configure_seal_filter_button(
		btn,
		_seal_icon_for_group(group),
		title,
		host._show_whisper,
		host._hide_whisper
	)
	btn.pressed.connect(func():
		host.sound_requested.emit("ink_brush")
		host.active_lineage = group
		_sync_lineage_pressed(host)
		host._animate_brush_stroke(btn)
		_apply_filters(host, true))
	host.lineage_bar.add_child(btn)
	host.lineage_buttons[group] = btn


static func _sync_lineage_pressed(host: Control) -> void:
	for key in host.lineage_buttons:
		host.lineage_buttons[key].set_pressed_no_signal(key == host.active_lineage)
		host.lineage_buttons[key].queue_redraw()


static func _rebuild_cards(host: Control) -> void:
	host.cards.clear()
	var human: bool = host.active_volume == CodexContract.VOLUME_HUMANS
	host.gallery_scroll.visible = not human
	if host.career_directory != null:
		var folio: Control = host.career_directory.get_parent()
		folio.get_parent().remove_child(folio)
		folio.queue_free()
		host.career_directory = null
	if human:
		_bind_grid(host, host.gallery_grid, [])
		_bind_grid(host, host.upcoming_grid, [])
		host.upcoming_section.hide()
		host.empty_box.hide()
		var tree := Control.new()
		tree.name = "CareerDirectory"
		tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tree.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.career_directory = tree
		var folio := VBoxContainer.new()
		folio.name = "CareerFolio"
		host.gallery_scroll.get_parent().add_child(folio)
		folio.size_flags_vertical = Control.SIZE_EXPAND_FILL
		UI.set_spacing(folio, 11)
		folio.add_child(tree)
		var comparisons := HBoxContainer.new()
		comparisons.name = "BranchSkills"
		folio.add_child(comparisons)
		UI.set_spacing(comparisons, 0)
		folio.add_child(HSeparator.new())
		_caption(folio, GameText.career_tree("track_title"), Growth.PINE, 16)
		tree.resized.connect(_layout_career.bind(tree))
		tree.draw.connect(_draw_career.bind(host, tree))
		return
	_bind_grid(host, host.gallery_grid, host.playable_order.get(host.active_volume, []))
	_bind_grid(host, host.upcoming_grid, host.upcoming_order.get(host.active_volume, []))
	host._update_grid_columns()


## Keep the five roots fixed. Reuse cards when switching professions.
static func _show_career(host: Control) -> void:
	var tree: Control = host.career_directory
	if tree == null: return
	var key := GameCatalogView.career_key_for_visual(host.active_detail_id)
	var base := key.get_slice(".", 0)
	if not host.career_forms.has(base): return
	var forms: Dictionary = host.career_forms[base]
	var folio := tree.get_parent()
	if tree.get_meta("milestone_job", "") != base:
		tree.set_meta("milestone_job", base)
		var previous := folio.get_node_or_null("BreakthroughPath")
		if previous != null:
			folio.remove_child(previous)
			previous.queue_free()
		Growth.milestones(folio, -1, 0, false, base)
	var signature := [key]
	var records: Dictionary = host.codex_data.get("humans", {})
	var nodes: Array[Dictionary] = []
	for job: String in host.career_forms:
		nodes.append(host.career_forms[job][job])
	for branch: String in forms[base].children:
		nodes.append(forms[branch])
	for form in nodes: signature.append(bool(records.get(form.visual, {}).get("recruited", false)))
	if tree.get_meta("forms", []) == signature: return
	tree.set_meta("forms", signature)
	host.cards.clear()
	var root_count: int = host.career_forms.size()
	for i in nodes.size():
		var form := nodes[i]
		var col := 0 if i < root_count else 1
		var card: CodexCard
		if tree.get_child_count() > i:
			card = tree.get_child(i)
		else:
			card = CodexCard.new()
			card.name = "CareerCard%d" % i
			card.mouse_entered.connect(_form_hint.bind(host, card))
			card.mouse_exited.connect(host._hide_whisper)
			card.set_motion_enabled(host.motion_enabled)
			card.pressed.connect(host._on_plate_pressed.bind(card))
			card.set_meta("column", col)
			card.set_meta("row", i if col == 0 else i - root_count)
			tree.add_child(card)
		var title := GameCatalogView.character_group_label(form.key) if col == 0 else GameCatalogView.character_title(form.visual)
		var focus: bool = form.key == key or form.key == base
		if card.entry_id == form.visual and card.get_meta("locked", false) == (not signature[i + 1]):
			card.set_selected(focus)
		else:
			card.configure_form(host.library, form, title, signature[i + 1], focus, false, i + 1)
		card.set_meta("whisper", card.accessibility_description)

		host.cards[form.visual] = card
	tree.set_meta("roots", root_count)
	_compare_branches(tree, forms, base, key)
	_layout_career(tree)


static func _form_hint(host: Control, card: CodexCard) -> void:
	if card.is_visible_in_tree():
		host._show_whisper(card.get_global_rect().get_center(), card.get_meta("whisper", ""))


static func _layout_career(tree: Control) -> void:
	if tree.size.x < 1 or tree.size.y < 1: return
	var roots := int(tree.get_meta("roots", 5))
	var gap := 8.0
	var unit := floorf((tree.size.x - (roots - 1) * gap) / roots)
	var top := minf(unit * 1.48, floorf(tree.size.y * 0.36))
	var offset := top + 40
	var width := floorf(tree.size.x * 0.419)
	var height := minf(tree.size.y - offset - 4, width * 1.04)
	for card: CodexCard in tree.get_children():
		var i := int(card.get_meta("row"))
		if card.get_meta("column") == 0:
			card.position = Vector2(roundf(i * (tree.size.x - unit) / (roots - 1)), 3)
			card.size = Vector2(unit, top)
		else:
			card.position = Vector2(roundf(tree.size.x * (0.25 + 0.5 * i) - width * 0.5), offset)
			card.size = Vector2(width, height)
	tree.queue_redraw()


static func _draw_career(host: Control, tree: Control) -> void:
	if host.career_directory != tree or host.active_volume != CodexContract.VOLUME_HUMANS: return
	var key := GameCatalogView.career_key_for_visual(host.active_detail_id)
	var base := key.get_slice(".", 0)
	var forms: Dictionary = host.career_forms.get(base, {})
	if forms.is_empty() or not host.cards.has(forms[base].visual): return
	var parent: Control = host.cards[forms[base].visual]
	var start := (parent.position + parent.size * Vector2(0.5, 1)).round()
	for highlight: bool in [false, true]:
		for child: String in forms[base].children:
			if highlight != (key == child) or not host.cards.has(forms[child].visual): continue
			var node: Control = host.cards[forms[child].visual]
			var end := (node.position + node.size * Vector2(0.5, 0)).round()
			var mid := roundf((start.y + end.y) * 0.5)
			var ink := Color("ac6e22") if highlight else Color("988363")
			tree.draw_polyline(PackedVector2Array([start, Vector2(start.x, mid), Vector2(end.x, mid), end]), ink, 2.6 if highlight else 1.7, true)
			tree.draw_circle(Vector2(start.x, mid), 3.8, ink, true, -1, true)


static func _compare_branches(tree: Control, forms: Dictionary, base: String, key: String) -> void:
	var row := tree.get_parent().get_node("BranchSkills") as HBoxContainer
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	for id: String in forms[base].children:
		var kit := GameCatalogView.career_skill_names(forms[id].handler)
		var side := VBoxContainer.new()
		row.add_child(side)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_spacing(side, 4)
		for slot: String in ["passive", "ult"]:
			var line := HBoxContainer.new()
			side.add_child(line)
			line.alignment = BoxContainer.ALIGNMENT_CENTER
			UI.set_spacing(line, 6)
			line.add_child(UI.icon_rect(Growth.ICONS[slot], 16))
			_caption(line, GameText.career_tree(slot), Growth.DIM, 13)
			_caption(line, kit[slot], UI.SEAL if key == id else Growth.PINE, 15)


static func _caption(parent: Control, title: String, ink: Color, px: int) -> void:
	var text := Label.new()
	parent.add_child(text)
	Typography.apply(text, &"section", px)
	UI.set_ink(text, ink)
	UI.set_copy(text, title)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


static func _bind_grid(host: Control, grid: GridContainer, ids: Array) -> void:
	while grid.get_child_count() > ids.size():
		var extra := grid.get_child(-1)
		grid.remove_child(extra)
		extra.queue_free()
	for i in ids.size():
		var card: CodexCard
		if i < grid.get_child_count():
			card = grid.get_child(i)
		else:
			card = CodexCard.new()
			card.set_motion_enabled(host.motion_enabled)
			card.pressed.connect(host._on_plate_pressed.bind(card))
			grid.add_child(card)
		var id := String(ids[i])
		card.name = "CodexCard_" + id.replace("/", "_")
		host.cards[id] = card


static func _refresh_header(host: Control) -> void:
	if host.active_volume == CodexContract.VOLUME_HUMANS:
		UI.set_copy(host.tally_label, "")
		return
	var cur  := 0
	var total  := 1
	if host.active_volume == CodexContract.VOLUME_ALMANAC:
		if host.almanac_spread != null and host.tally_label != null:
			UI.set_copy(host.tally_label, host.almanac_spread.tally_label.text)
	elif host.active_volume == CodexContract.VOLUME_REGIONS:
		var r_done  := 0
		var cleared_map  := {}
		for item in host.codex_data.get("cleared_stages", []):
			cleared_map[GameCatalogView.canonical_stage_id(String(item))] = true
		for ri in GameCatalogView.regions().size():
			var boss_stage  := ri * GameCatalogView.STAGES_PER_REGION + (GameCatalogView.STAGES_PER_REGION - 1)
			if cleared_map.has(GameCatalogView.expedition_stage_id_at(boss_stage)):
				r_done += 1
		if host.tally_label != null:
			UI.set_copy(host.tally_label, "%d / %d" % [r_done, GameCatalogView.regions().size()])
	elif host.active_volume == CodexContract.VOLUME_ITEMS:
		if host.items_spread != null and host.tally_label != null:
			UI.set_copy(host.tally_label, host.items_spread.tally_label.text)
	else:
		var m_done  := int(host.codex_data.get("monsters_defeated", 0))
		var m_total  := int(host.codex_data.get("monsters_total", GameCatalogView.codex_playable_monster_ids().size()))
		var n_done  := int(host.codex_data.get("neighbors_met", 0))
		var n_total  := int(host.codex_data.get("neighbors_total", GameCatalogView.neighbor_list().size()))
		cur = m_done if host.active_volume == "monsters" else n_done
		total = m_total if host.active_volume == "monsters" else n_total
		if host.tally_label != null:
			UI.set_copy(host.tally_label, "%d / %d" % [cur, total])

static func _entry_state(host: Control, volume: String, id: String) -> String:
	if volume == "neighbors":
		var ninfo: Dictionary = host.codex_data.get("neighbors", {}).get(id, {})
		if bool(ninfo.get("met", false)):
			return "recruited"
		var camp_lvl  := int(host.presentation.get("camp", {}).get("level", 1))
		if not GameCatalogView.is_neighbor_unlocked(id, camp_lvl):
			return "upcoming"
		return "unseen"
	if volume == "monsters":
		var info: Dictionary = host.codex_data.get("monsters", {}).get(id, {})
		if info.is_empty():
			if GameCatalogView.codex_encounter_catalog().has(id):
				return "unseen"
			return "upcoming"
		if bool(info.get("defeated", false)):
			return "defeated"
		if bool(info.get("seen", false)):
			return "seen"
		return "unseen"
	var hinfo: Dictionary = host.codex_data.get("humans", {}).get(id, {})
	if not hinfo.is_empty():
		if bool(hinfo.get("recruited", false)):
			return "recruited"
		if "." in str(hinfo.get("form_key", "")): return "locked"
		var member_id  := String(host.visual_members.get(id, ""))
		var mdata: Dictionary = host.presentation.get("members", {}).get(member_id, {})
		if not mdata.is_empty() and not bool(mdata.get("unlocked", true)):
			return "locked"
		return "unrecruited"
	if host.visual_members.has(id):
		var member_id  := String(host.visual_members[id])
		var mdata: Dictionary = host.presentation.get("members", {}).get(member_id, {})
		if bool(mdata.get("owned", false)):
			return "recruited"
		return "locked" if not bool(mdata.get("unlocked", true)) else "unrecruited"
	return "upcoming"


static func _plate_serial_of(host: Control, volume: String, id: String) -> int:
	var order: Array = host.volume_order.get(volume, [])
	var idx  := order.find(id)
	return idx + 1 if idx >= 0 else 1


static func _concise_place(host: Control, enc_meta: Dictionary) -> String:
	var raw  := String(enc_meta.get("clue", "")).strip_edges()
	if raw.is_empty():
		return ""
	for token in GameText.codex_ui("codex_v10.place.strip_tokens").split("|"):
		raw = raw.replace(token, "")
	raw = raw.strip_edges()
	var segs  := CopyFormat.split_meta(raw)
	if segs.size() == 2 and segs[1].begins_with(GameText.codex_ui("codex_v10.place.stage_prefix")):
		return "%s%s" % [segs[1].strip_edges(), segs[0].strip_edges()]
	return raw


static func _refresh_cards(host: Control) -> void:
	if host.active_volume == CodexContract.VOLUME_HUMANS: return
	var catalog  := GameCatalogView.codex_encounter_catalog()
	for id in host.cards:
		var card: Button = host.cards[id]
		var state  = _entry_state(host, host.active_volume, id)
		var serial  = _plate_serial_of(host, host.active_volume, id)
		if host.active_volume == "neighbors":
			var npc  := GameCatalogView.neighbor_profile(id)
			var ninfo: Dictionary = host.codex_data.get("neighbors", {}).get(id, {})
			var met  = state == "recruited"
			var blv  := int(ninfo.get("bond_level", 0))
			var btag := GameText.codex_ui("codex_v10.romance.spouse") if (met and bool(ninfo.get("is_spouse", false))) else (GameCatalogView.neighbor_bond_title(blv) if met and blv >= 3 else "")
			card.configure(host.library, id, host.active_volume, String(npc.get("name", "")), state, false, serial, btag)
			card.set_selected(host.is_detail_open() and host.active_detail_id == id)
			continue
		var is_boss  = host.active_volume == "monsters" and bool(catalog.get(id, {}).get("boss", false))
		var title  = host.library.title(id)
		card.configure(host.library, id, host.active_volume, title, state, is_boss, serial)
		card.set_selected(host.is_detail_open() and host.active_detail_id == id)
	_apply_filters(host, false)


static func _matches_entry(host: Control, id: String) -> bool:
	var cf := String(host.collection_filter)
	if cf != CodexContract.FILTER_ALL:
		var st := _entry_state(host, host.active_volume, id)
		var is_col := st in [CodexContract.STATE_DEFEATED, CodexContract.STATE_RECRUITED]
		if cf == CodexContract.FILTER_COLLECTED and not is_col:
			return false
		if cf == CodexContract.FILTER_UNCOLLECTED and is_col:
			return false
	if host.active_lineage.is_empty():
		return true
	if host.active_volume == CodexContract.VOLUME_NEIGHBORS:
		return String(GameCatalogView.neighbor_profile(id).get("group", "")) == host.active_lineage
	return GameCatalogView.character_group_id(id) == host.active_lineage


static func _apply_filters(host: Control, reset_scroll: bool) -> void:
	if host.active_volume == CodexContract.VOLUME_HUMANS: return
	if host.active_volume == CodexContract.VOLUME_ALMANAC:
		host._refresh_almanac_view(reset_scroll)
		return
	var playable_visible  := 0
	for id in host.playable_order.get(host.active_volume, []):
		var card: Button = host.cards.get(id)
		if card == null:
			continue
		var show  = _matches_entry(host, String(id))
		card.visible = show
		if show:
			playable_visible += 1

	var upcoming_ids: Array = host.upcoming_order.get(host.active_volume, [])
	var upcoming_matched  := 0
	var show_upcoming_cards  = host.rumors_expanded
	for id in upcoming_ids:
		var card: Button = host.cards.get(id)
		if card == null:
			continue
		var matched  = _matches_entry(host, String(id))
		if matched:
			upcoming_matched += 1
		card.visible = show_upcoming_cards and matched

	host.upcoming_section.visible = upcoming_matched > 0
	host.upcoming_grid.visible = show_upcoming_cards and upcoming_matched > 0
	if host.upcoming_toggle_btn != null:
		var prefix  := GameText.codex_ui("codex_volume_presenter.apply_filters.prefix") if host.active_volume == CodexContract.VOLUME_MONSTERS else GameText.codex_ui("codex_volume_presenter.apply_filters")
		UI.set_copy(host.upcoming_toggle_btn, CopyFormat.meta(prefix, "%d %s" % [upcoming_matched, "▲" if host.upcoming_grid.visible else "▼"]))

	var total_visible  := playable_visible + (upcoming_matched if host.upcoming_grid.visible else 0)
	host.empty_box.visible = total_visible == 0
	if reset_scroll and host.gallery_scroll != null:
		host.gallery_scroll.scroll_vertical = 0
	host._queue_visible_plates()
	_refresh_page_counter(host)


static func _current_order(host: Control) -> Array[String]:
	if host.active_volume == CodexContract.VOLUME_HUMANS:
		return host.volume_order.humans
	var order: Array[String] = []
	for id in host.playable_order.get(host.active_volume, []):
		var card: Button = host.cards.get(id)
		if card != null and card.visible:
			order.append(String(id))
	if host.upcoming_grid != null and host.upcoming_grid.visible:
		for id in host.upcoming_order.get(host.active_volume, []):
			var card: Button = host.cards.get(id)
			if card != null and card.visible:
				order.append(String(id))
	if order.is_empty():
		for id in host.playable_order.get(host.active_volume, []):
			order.append(String(id))
	return order


static func _refresh_page_counter(host: Control) -> void:
	if host.detail_page_label == null or host.active_detail_id.is_empty():
		return
	var order  = _current_order(host)
	var idx  = order.find(host.active_detail_id)
	var total  := maxi(1, order.size())
	var cur  = idx + 1 if idx >= 0 else 1
	UI.set_copy(host.detail_page_label, "%02d / %02d" % [cur, total])
	host.detail_prev_btn.disabled = total <= 1
	host.detail_next_btn.disabled = total <= 1
