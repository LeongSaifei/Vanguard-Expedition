class_name CampManagementPresenter
extends RefCounted
## Snapshot presentation logic for CampManagement: expansion costs/capacity/results, storehouse cargo bays, bay plaques, courtyard tooltips, and ledger popover.
## Stateless static presenter operating on host: Control (zero RefCounted back-references).

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const ResourceTooltip = preload("res://scripts/views/shared/widgets/resource_tooltip.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const CampContract = preload("res://scripts/contracts/camp_contract.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const LevelBadge = preload("res://scripts/views/shared/widgets/level_badge.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const ProceduralBuildings = preload("res://scripts/views/camp/dock/camp_buildings_procedural.gd")
const StorehouseStage = preload("res://scripts/views/camp/halls/camp_storehouse_stage.gd")
const StorehouseBayContainer = preload("res://scripts/views/camp/halls/storehouse_bay_container.gd")
const TeahouseStage = preload("res://scripts/views/camp/halls/recruit_teahouse_stage.gd")
const RecruitDossier = preload("res://scripts/views/camp/halls/camp_recruit_dossier.gd")
const CourtyardHeroes = preload("res://scripts/views/camp/courtyard/camp_courtyard_heroes.gd")
const CraftButtons = preload("res://scripts/views/camp/halls/camp_craft_buttons.gd")
const CampNpcPanel = preload("res://scripts/views/camp/neighbors/camp_npc_panel.gd")
const CourtyardNeighbors = preload("res://scripts/views/camp/courtyard/camp_courtyard_neighbors.gd")
const VenueNeighbors = preload("res://scripts/views/camp/neighbors/camp_venue_neighbors.gd")
const WelcomeCeremony = preload("res://scripts/views/camp/halls/camp_welcome_ceremony.gd")
const ROOM_ORDER := CampContract.ROOM_ORDER
const MAIN_HALL_DRAWER_W := 396.0
const RECRUIT_DRAWER_W := 332.0
const SKY_IVORY := Color("fbf3e1")
const SKY_SAND := Color("e6dac0")
const SKY_GOLD := Color("f0d596")
const SKY_SHADOW := Color("16110cc8")
const ESTATE_IVORY := Color("34291f")
const ESTATE_SAND := Color("5e4e3d")
const ESTATE_MUTED := Color("756552")
const ESTATE_GOLD := Color("8d5424")
const ESTATE_ALERT := Color("b03f2c")
const ESTATE_SHADOW := Color("16110cc8")
const WOOD_WARM := Color("d6c19e")

static func _upgrade_benefits(host: Control, snapshot: Dictionary) -> PackedStringArray:
	var camp: Dictionary = snapshot.camp
	var parts := PackedStringArray()
	if int(camp.get("next_level_cap", snapshot.level_cap)) > int(snapshot.level_cap):
		parts.append(GameText.camp_ui("camp_management_presenter.upgrade_benefits") % [snapshot.level_cap, camp.next_level_cap])
	for entry in [[GameText.camp_ui("camp_management_presenter.upgrade_benefits_2"), "party_limit", GameCatalogView.party_cap(int(camp.level) + 1)], [GameText.camp_ui("camp_management_presenter.upgrade_benefits_3"), "roster_limit", GameCatalogView.roster_cap(int(camp.level) + 1)], [GameText.camp_ui("camp_management_presenter.upgrade_benefits_4"), "job_limit", GameCatalogView.job_cap(int(camp.level) + 1)]]:
		if entry[1] == "party_limit" and snapshot.get("camp_hub", {}).get("guide_summary", {}).has("features"):
			continue
		if int(entry[2]) > int(snapshot.get(entry[1], entry[2])):
			parts.append("%s %d→%d" % [entry[0], snapshot[entry[1]], entry[2]])
	for entry in [[GameText.camp_ui("almanac_chrome.blessing_text"), "gold_per_tick", "next_gold_per_tick"], [GameText.camp_ui("camp_recruit_dossier.present_candidate.mat_name"), "wood_per_tick", "next_wood_per_tick"]]:
		var current := int(camp.get(entry[1], 0))
		var after := int(camp.get(entry[2], current))
		if after > current:
			parts.append(GameText.camp_ui("camp_management_presenter.upgrade_benefits_5") % [entry[0], roundi(current * 3600.0 / float(camp.period)), roundi(after * 3600.0 / float(camp.period))])
	return parts


static func _present_costs(host: Control, snapshot: Dictionary, capped: bool) -> void:
	var camp: Dictionary = snapshot.camp
	var costs: HFlowContainer = host.expansion.get_node("Costs")
	costs.visible = not capped
	var signature := JSON.stringify([camp.upgrade, snapshot.get("gold", 0), snapshot.get("wood", 0), snapshot.get("iron", 0)])
	if signature != host.cost_signature:
		host.cost_signature = signature
		for key in ["gold", "wood", "iron"]:
			var amount := int(camp.upgrade.get(key, 0))
			var stock := int(snapshot.get(key, 0))
			var chip: HBoxContainer = costs.get_node_or_null(key)
			if amount <= 0:
				if chip != null:
					chip.hide()
				continue
			if chip == null:
				chip = host._resource("coin" if key == "gold" else key, "", "", true)
				chip.name = key
				chip.mouse_filter = Control.MOUSE_FILTER_STOP
				chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				for ch in chip.get_children():
					if ch is Control:
						ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var target_key := String(key)
				chip.set_meta("hovered", false)
				chip.mouse_entered.connect(func():
					chip.set_meta("hovered", true)
					chip.queue_redraw())
				chip.mouse_exited.connect(func():
					chip.set_meta("hovered", false)
					chip.queue_redraw())
				chip.draw.connect(func():
					if bool(chip.get_meta("hovered", false)):
						var cr := Rect2(Vector2(-5.0, -2.0), chip.size + Vector2(10.0, 4.0))
						chip.draw_rect(cr, Color(0.76, 0.58, 0.32, 0.16))
						chip.draw_rect(Rect2(cr.position.x + 2.0, cr.end.y - 1.5, maxf(0.0, cr.size.x - 4.0), 1.5), Color(0.72, 0.52, 0.28, 0.72)))
				chip.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
						host._jump_to_storehouse_bay(target_key))
				host._focusable(chip, ESTATE_GOLD)
				costs.add_child(chip)
			chip.show()
			var label: Label = chip.get_child(1)
			UI.set_copy(label, host._number(amount))
			var gap := maxi(0, amount - stock)
			UI.set_ink(label, ESTATE_ALERT if gap > 0 else ESTATE_IVORY)
			ResourceTooltip.set_shortages(chip, {key: gap})
			var icon: Control = chip.get_child(0)
			ResourceTooltip.identify(icon, key)
			if gap > 0:
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var reason: RichTextLabel = host.expansion.get_node("CampReason")
	var action: Dictionary = camp.action
	var has_shortage := false
	for key in ["gold", "wood", "iron"]:
		if int(camp.upgrade.get(key, 0)) > int(snapshot.get(key, 0)):
			has_shortage = true
			break
	reason.visible = not capped and not bool(action.get("ok", false)) and not has_shortage
	var reason_text := str(action.get("reason", "")) if reason.visible else ""
	reason.set_description(reason_text)


static func _present_capacity(host: Control, snapshot: Dictionary, capped := false) -> void:
	var camp_lvl := int(snapshot.camp.level)
	var next_cap := int(snapshot.camp.get("next_level_cap", snapshot.level_cap))
	var staged: bool = snapshot.get("camp_hub", {}).get("guide_summary", {}).has("features")
	var next_party := int(snapshot.party_limit) if staged else GameCatalogView.party_cap(camp_lvl + 1)
	var next_roster := GameCatalogView.roster_cap(camp_lvl + 1)
	var next_job := GameCatalogView.job_cap(camp_lvl + 1)
	var rising := {
		"Training": not capped and next_cap > int(snapshot.level_cap),
		"Party": not capped and next_party > int(snapshot.party_limit),
		"Roster": not capped and next_roster > int(snapshot.roster_limit),
		"Jobs": not capped and next_job > int(snapshot.job_limit),
	}
	var capacity := {
		"Training": "%d→%d" % [snapshot.level_cap, next_cap] if rising.Training else "%d" % snapshot.level_cap,
		"Party": "%d→%d" % [snapshot.party_limit, next_party] if rising.Party else "%d" % snapshot.party_limit,
		"Roster": "%d→%d" % [snapshot.roster_limit, next_roster] if rising.Roster else "%d" % snapshot.roster_limit,
		"Jobs": "%d→%d" % [snapshot.job_limit, next_job] if rising.Jobs else "%d" % snapshot.job_limit,
	}
	if rising.Training:
		host.training_badge.set_transition(int(snapshot.level_cap), next_cap)
	else:
		host.training_badge.set_level(int(snapshot.level_cap))
	for key in capacity:
		UI.set_copy(host.capacity_grid.get_node(key + "/Body/Value"), capacity[key])
	host.capacity_grid.get_node("Training/Body/Value").add_theme_color_override("font_color", ESTATE_GOLD if rising.Training else ESTATE_IVORY)
	var limits := {
		"Party": [snapshot.party.size(), snapshot.party_limit, "party_next_camp"],
		"Roster": [snapshot.roster_count, snapshot.roster_limit, "roster_next_camp"],
		"Jobs": [snapshot.get("job_count", 0), snapshot.job_limit, "job_next_camp"],
	}
	for key in limits:
		var entry: Array = limits[key]
		var full := int(entry[0]) >= int(entry[1])
		var tile: Control = host.capacity_grid.get_node(key)
		var caption: Label = tile.get_node("Body/Caption")
		var _title := caption.text
		var val_col: Color = ESTATE_GOLD if bool(rising[key]) else ESTATE_IVORY
		tile.get_node("Body/Value").add_theme_color_override("font_color", val_col)
		if key == "Roster":
			var v_cnt: int = snapshot.get("lobby", []).size() if snapshot.has("lobby") else host._visitor_count
			host._roster_can_recruit = (not full) and v_cnt > 0
			tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if host._roster_can_recruit else Control.CURSOR_ARROW
			tile.focus_mode = Control.FOCUS_ALL if host._roster_can_recruit else Control.FOCUS_NONE
static func _present_visitors_status(host: Control, snapshot: Dictionary) -> void:
	var count := int(snapshot.get("roster_count", 0))
	var limit := int(snapshot.get("roster_limit", 4))
	var full := count >= limit
	host._roster_full = full
	var next_level := int(snapshot.get("roster_next_camp", -1))
	if host.roster_cap_plaque != null:
		UI.set_copy(host.roster_cap_plaque, str(count) + "/" + str(limit) + (" ›" if full else ""))
		host.roster_cap_plaque.disabled = not full
		host.roster_cap_plaque.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if full else Control.CURSOR_ARROW
	# Keep hidden backing label synced cleanly for any tooling/inspection
	var parts := PackedStringArray()
	if full:
		parts.append(GameText.camp_ui("camp_management_presenter.present_visitors_status_4") % [count, limit])
		parts.append(GameText.camp_ui("camp_management_presenter.present_visitors_status_2") % next_level if next_level > 0 else GameText.camp_ui("camp_management.next_2"))
	UI.set_copy(host.visitor_status, CopyFormat.join_meta(parts))


static func _present_result(host: Control, snapshot: Dictionary) -> void:
	if host._last_snapshot.is_empty():
		return
	var previous := int(host._last_snapshot.camp.level)
	var level := int(snapshot.camp.level)
	if level < previous or snapshot.get("run_seed", 0) != host._last_snapshot.get("run_seed", 0):
		host.result_label.hide()
		host.result_timer.stop()
		return
	if level != previous + 1 or not host.is_visible_in_tree():
		return
	host.sound_requested.emit("level_up")
	# Auto-exit blueprint view on expansion so the player immediately sees the live carpentry celebration on the real hall!
	if host.art != null and bool(host.art.blueprint_active):
		host.art.blueprint_active = false
		host.art.set_preview_level(0)
		if host.main_hall_stage != null:
			host.main_hall_stage.set_blueprint_active(false)
		host._sync_preview_pills()
	host.art.trigger_upgrade_celebration()
	if host.main_hall_stage != null:
		host.main_hall_stage.trigger_upgrade_flash()
	host._layout_stage_objects.call_deferred()
	if host.motion_enabled and host.is_visible_in_tree():
		host._scroll_stamp_alpha = 1.0
		if is_instance_valid(host._scroll_stamp_overlay):
			host._scroll_stamp_overlay.queue_redraw()
			var st_tw := TweenSlots.restart_tween(host, &"expansion_stamp")
			st_tw.tween_method(func(v: float):
				host._scroll_stamp_alpha = v
				if is_instance_valid(host._scroll_stamp_overlay):
					host._scroll_stamp_overlay.queue_redraw(), 1.0, 0.0, 1.45).set_delay(0.45)
		for entry in [["Training", "level_cap"], ["Party", "party_limit"], ["Roster", "roster_limit"], ["Jobs", "job_limit"]]:
			if int(snapshot.get(entry[1], 0)) <= int(host._last_snapshot.get(entry[1], 0)):
				continue
			var tile: Control = host.capacity_grid.get_node(entry[0])
			tile.self_modulate = Color("ffe4a8")
			var tween := TweenSlots.restart_tween(tile, &"capacity_flash")
			tween.tween_property(tile, "self_modulate", Color.WHITE, 0.45)
			host._capacity_tweens.append(tween)
	host._capacity_tweens = host._capacity_tweens.filter(func(tween): return tween.is_running())



static func present_materials(host: Control, snapshot: Dictionary) -> void:
	if host.storehouse_stage != null:
		host.storehouse_stage.present(snapshot)

	# 1. Update matching Gold Coffer wooden tally plaque
	var camp: Dictionary = snapshot.get("camp", {})
	var gold_stock := int(snapshot.get("gold", 0))
	var gold_tick := int(camp.get("gold_per_tick", 0))
	var period := maxi(1, int(camp.get("period", 30)))
	if host.gold_plaque != null:
		UI.set_copy(host.gold_plaque.get_node("Body/Heading/Amount"), ResourceText.compact_amount(gold_stock))
		var g_rate: Label = host.gold_plaque.get_node("Body/Rate")
		UI.set_copy(g_rate, GameText.camp_ui("camp_management_presenter.present_materials.g_rate_text") % [gold_tick, period])
		_style_bay_plaque(host, host.gold_plaque, false)

	# 2. Update the 7 material bay wooden tally plaques inside `materials` (all 6 Data.MATERIALS + metal)
	var by_id := {}
	for row in snapshot.get("material_rows", []):
		by_id[str(row.id)] = row
	var entries: Array = []
	for spec in GameCatalogView.materials():
		var mid := String(spec.id)
		if snapshot.has("class_materials") and mid not in snapshot.class_materials and not by_id.has(mid): continue
		if by_id.has(mid):
			entries.append(by_id[mid].duplicate(true))
		else:
			entries.append({
				"id": mid,
				"name": String(spec.name),
				"amount": int(snapshot.get(mid, 0)),
				"income": 0,
				"period": GameCatalogView.CAMP_PERIOD * float(GameCatalogView.MATERIAL_EVERY_N_CAMP_TICKS),
				"note": String(spec.get("note", CopyCatalog.CAMP["material_locked_short"])),
			})
	if not snapshot.has("class_materials") or int(snapshot.get("metals", 0)) > 0:
		entries.append({"id": "metal", "name": UI.Resources.display_name("metals"), "amount": snapshot.get("metals", 0), "income": 0, "period": GameCatalogView.METAL_PERIOD, "remaining": ceili(float(snapshot.get("metal_remaining", 0)) / 60.0), "cap": snapshot.get("metal_cap", 5)})
	var signature := JSON.stringify(entries)
	if signature == host.material_signature:
		return
	host.material_signature = signature
	var ids := PackedStringArray()
	for entry in entries:
		var id := str(entry.id)
		ids.append(id)
		var tile: PanelContainer = host.materials.get_node_or_null(id)
		if tile == null:
			tile = _create_bay_plaque(host, id, str(entry.name))
			host.materials.add_child(tile)
		host.materials.move_child(tile, ids.size() - 1)
		var amount_val := int(entry.amount)
		var income_val := int(entry.income)
		var inactive := id != "metal" and id != "wood" and income_val <= 0 and amount_val <= 0
		var amount: Label = tile.get_node("Body/Heading/Amount")
		UI.set_copy(amount, ResourceText.compact_amount(amount_val) + " / %d" % int(entry.cap) if id == "metal" else ResourceText.compact_amount(amount_val))
		var rate: Label = tile.get_node("Body/Rate")
		if id == "metal":
			UI.set_copy(rate, GameText.camp_ui("camp_management_presenter.present_materials.rate_text") if amount_val >= int(entry.cap) else GameText.camp_ui("camp_management_presenter.present_materials") % (float(entry.remaining) / 60.0) if int(entry.remaining) >= 60 else GameText.camp_ui("camp_management_presenter.present_materials_2") % int(entry.remaining))
		else:
			UI.set_copy(rate, GameText.camp_ui("camp_management_presenter.present_materials.g_rate_text") % [income_val, int(entry.period)] if income_val > 0 else "—")
			rate.mouse_filter = Control.MOUSE_FILTER_PASS
		_style_bay_plaque(host, tile, inactive)
		if id == "metal" and amount_val >= int(entry.cap):
			UI.set_ink(rate, Color("9fd8f5"))
	for tile in host.materials.get_children():
		if not ids.has(str(tile.name)):
			host.materials.remove_child(tile)
			tile.queue_free()
	if host.storehouse_stage != null:
		_sync_storehouse_bay_hover(host, host.storehouse_stage.focused_id)
	host._sync_dock_buttons()
	host._layout_storehouse_overlays.call_deferred()


static func _sync_storehouse_bay_hover(host: Control, focused: String) -> void:
	if host.gold_plaque != null:
		var g_hov := focused == "gold"
		host.gold_plaque.set_meta("hovered", g_hov)
		UI.set_panel_style(host.gold_plaque, UI.padded_ornament("573e2af6" if g_hov else "463121f2", "b08354" if g_hov else "966e46", 9.0, 4.0, "panel", false, "wood_plaque"))
		host.gold_plaque.queue_redraw()
	if host.materials == null:
		return
	for tile in host.materials.get_children():
		if not (tile is PanelContainer):
			continue
		var is_hov: bool = String(tile.name) == focused
		tile.set_meta("hovered", is_hov)
		if bool(tile.get_meta("dim_inactive", false)):
			var rate: Label = tile.get_node_or_null("Body/Rate")
			if rate != null:
				UI.set_copy(rate, GameText.camp_ui("camp_management_presenter.sync_storehouse_bay_hover.rate_text") if is_hov else "—")
				UI.set_ink(rate, Color("f2ca7e") if is_hov else Color("8a7c68"))
			if is_hov:
				UI.set_panel_style(tile, UI.padded_ornament("3f2d1ee8", "8c6645", 9.0, 4.0, "panel", false, "wood_plaque"))
				tile.get_node("Body/Heading/Name").add_theme_color_override("font_color", Color("e6d4b3"))
			else:
				UI.set_panel_style(tile, UI.padded_ornament("2b2017b0", "523c2a", 9.0, 4.0, "panel", false, "wood_plaque"))
				tile.get_node("Body/Heading/Name").add_theme_color_override("font_color", Color("a89882"))
		else:
			UI.set_panel_style(tile, UI.padded_ornament("573e2af6" if is_hov else "463121f2", "b08354" if is_hov else "966e46", 9.0, 4.0, "panel", false, "wood_plaque"))
		tile.queue_redraw()


static func _create_bay_plaque(host: Control, id: String, title: String) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = id
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host._focusable(tile, Color("f0c869"))
	tile.mouse_entered.connect(func():
		if host.storehouse_stage != null:
			host.storehouse_stage.set_focused_resource(id))
	tile.focus_entered.connect(func():
		if host.storehouse_stage != null:
			host.storehouse_stage.set_focused_resource(id))
	tile.mouse_exited.connect(func():
		if host.storehouse_stage != null and host.storehouse_stage.focused_id == id:
			host.storehouse_stage.set_focused_resource(""))
	tile.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			host._on_shelf_selected(id))

	var body := VBoxContainer.new()
	body.name = "Body"
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(body, 2)
	tile.add_child(body)

	# Keep exact Body/Heading/{Icon, Name, Amount} + Body/Rate hierarchy for resource contracts!
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	UI.set_spacing(heading, 6)
	body.add_child(heading)

	var icon := UI.icon_rect(id, 16, &"dark_color")
	icon.name = "Icon"
	heading.add_child(icon)

	var name_lbl := Label.new()
	name_lbl.name = "Name"
	UI.set_copy(name_lbl, title)
	name_lbl.theme_type_variation = "CaptionLabel"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_lbl)

	var amount := Label.new()
	amount.name = "Amount"
	amount.theme_type_variation = "SectionLabel"
	amount.add_theme_font_size_override("font_size", 14)
	heading.add_child(amount)

	var rate := Label.new()
	rate.name = "Rate"
	rate.theme_type_variation = "CaptionLabel"
	rate.add_theme_font_size_override("font_size", 11)
	body.add_child(rate)
	_style_bay_plaque(host, tile, false)
	return tile


static func _style_bay_plaque(host: Control, tile: PanelContainer, dim_inactive: bool) -> void:
	tile.set_meta("dim_inactive", dim_inactive)
	if dim_inactive:
		UI.set_panel_style(tile, UI.padded_ornament("2b2017b0", "523c2a", 9.0, 4.0, "panel", false, "wood_plaque"))
		tile.get_node("Body/Heading/Icon").modulate = Color(0.70, 0.65, 0.58, 0.70)
		tile.get_node("Body/Heading/Name").add_theme_color_override("font_color", Color("a89882"))
		tile.get_node("Body/Heading/Amount").add_theme_color_override("font_color", Color("968772"))
		tile.get_node("Body/Rate").add_theme_color_override("font_color", Color("8a7c68"))
	else:
		UI.set_panel_style(tile, UI.padded_ornament("463121f2", "966e46", 9.0, 4.0, "panel", false, "wood_plaque"))
		tile.get_node("Body/Heading/Icon").modulate = Color.WHITE
		tile.get_node("Body/Heading/Name").add_theme_color_override("font_color", Color("e6d4b3"))
		tile.get_node("Body/Heading/Amount").add_theme_color_override("font_color", Color("fae7b4"))
		tile.get_node("Body/Rate").add_theme_color_override("font_color", Color("b8cfa2"))
	tile.queue_redraw()


static func _refresh_ledger_popover(host: Control) -> void:
	if host.ledger_entries_box == null or host.ledger_summary_label == null:
		return
	for child in host.ledger_entries_box.get_children():
		host.ledger_entries_box.remove_child(child)
		child.queue_free()

	var camp: Dictionary = host._full_snapshot.get("camp", {})
	var period := maxi(1, int(camp.get("period", 30)))
	var gold_hr := roundi(float(camp.get("gold_per_tick", 0)) * 3600.0 / float(period))
	var wood_hr := roundi(float(camp.get("wood_per_tick", 0)) * 3600.0 / float(period))
	var secs := maxi(0, int(host._offline_reward.get("seconds", 0)))
	var items: Array = []
	if secs >= 5:
		if int(host._offline_reward.get("gold", 0)) > 0:
			items.append(["coin", GameText.camp_ui("almanac_chrome.blessing_text"), "+%s" % host._number(int(host._offline_reward.gold))])
		if int(host._offline_reward.get("wood", 0)) > 0:
			items.append(["wood", GameText.camp_ui("camp_recruit_dossier.present_candidate.mat_name"), "+%s" % host._number(int(host._offline_reward.wood))])
		for raw in host._offline_reward.get("materials", []):
			var text := str(raw).strip_edges()
			var parts := text.split("+")
			if parts.size() >= 2:
				var m_name := parts[0].strip_edges()
				var m_key: Variant = ResourceText.NAMES.find_key(m_name)
				items.append([UI.resource_symbol(str(m_key)) if m_key != null else "reward", m_name, "+" + parts[1].strip_edges()])
		if int(host._offline_reward.get("metals", 0)) > 0:
			items.append(["metal", GameText.camp_ui("almanac_chrome.blessing_text_2"), "+%d" % int(host._offline_reward.metals)])
	if secs >= 5 and not items.is_empty():
		var hrs := secs / 3600
		var mins := (secs % 3600) / 60
		var dur := GameText.camp_ui("camp_management_presenter.refresh_ledger_popover.dur") % [hrs, mins] if hrs > 0 else GameText.camp_ui("camp_management_presenter.refresh_ledger_popover.dur_2") % [mins, secs % 60]
		UI.set_copy(host.ledger_summary_label, GameText.camp_ui("camp_management_presenter.refresh_ledger_popover.host_ledger_summary_label_text") % dur)
		for it in items:
			host.ledger_entries_box.add_child(_ledger_row(host, it[0], it[1], it[2]))
	else:
		UI.set_copy(host.ledger_summary_label, GameText.camp_ui("camp_management_presenter.refresh_ledger_popover.host_ledger_summary_label_text_2"))
		host.ledger_entries_box.add_child(_ledger_row(host, "coin", GameText.camp_ui("camp_management_presenter.refresh_ledger_popover"), GameText.camp_ui("camp_management_presenter.refresh_ledger_popover_2") % host._number(gold_hr)))
		host.ledger_entries_box.add_child(_ledger_row(host, "wood", GameText.camp_ui("camp_management_presenter.refresh_ledger_popover_3"), GameText.camp_ui("camp_management_presenter.refresh_ledger_popover_2") % host._number(wood_hr)))
		for row in host._full_snapshot.get("material_rows", []):
			if int(row.get("income", 0)) > 0 and str(row.get("id", "")) != "wood":
				var m_period := maxi(1, int(row.get("period", 90)))
				var m_hr := roundi(float(int(row.income)) * 3600.0 / float(m_period))
				var raw_rate := GameText.camp_ui("camp_management_presenter.present_materials.g_rate_text") % [int(row.income), m_period]
				var hr_sub := GameText.camp_ui("camp_storehouse.ledger.hourly_sub") % host._number(m_hr)
				host.ledger_entries_box.add_child(_ledger_row(host, UI.resource_symbol(str(row.id)), str(row.name), CopyFormat.meta(raw_rate, hr_sub)))
		var npcs_snap: Dictionary = host._full_snapshot.get("camp_npcs", {}) if host._full_snapshot.get("camp_npcs") is Dictionary else {}
		var bonus_parts := PackedStringArray()
		var sp_name := String(npcs_snap.get("spouse_name", ""))
		var sp_sum := String(npcs_snap.get("spouse_bonus_summary", ""))
		if not sp_name.is_empty() and not sp_sum.is_empty():
			bonus_parts.append(GameText.camp_ui("camp_management_presenter.ledger.bonus_spouse") % sp_name)
		var equipped_ks: Array = npcs_snap.get("equipped_keepsakes", [])
		if not equipped_ks.is_empty():
			bonus_parts.append(GameText.camp_ui("camp_management_presenter.ledger.bonus_keepsakes") % equipped_ks.size())
		var factions: Dictionary = npcs_snap.get("faction_blessings", {})
		var active_bl := 0
		for fk in factions:
			if factions[fk] is Dictionary and bool(factions[fk].get("active", false)):
				active_bl += 1
		if active_bl > 0:
			bonus_parts.append(GameText.camp_ui("camp_management_presenter.ledger.bonus_blessings") % active_bl)
		if not bonus_parts.is_empty():
			var bonus_slot := _ledger_row(host, "reward", GameText.camp_ui("camp_management_presenter.ledger.bonus_title"), CopyFormat.join_meta(bonus_parts))
			var val_lbl: Label = bonus_slot.get_child(0).get_child(2)
			if val_lbl != null:
				val_lbl.add_theme_font_size_override("font_size", 12)
			host.ledger_entries_box.add_child(bonus_slot)

	var hub: Dictionary = host._full_snapshot.get("camp_hub", {})
	host.ledger_caravan_link.visible = bool(hub.get("caravan_active", false))


static func _ledger_row(host: Control, icon_key: String, title: String, value: String) -> PanelContainer:
	var slot := PanelContainer.new()
	UI.set_panel_style(slot, UI.padded_ornament("e7dbc3", "966e46", 9.0, 4.0, "panel", false, "bamboo_slot"))
	var row := HBoxContainer.new()
	UI.set_spacing(row, 6)
	slot.add_child(row)
	row.add_child(UI.icon_rect(icon_key, 16))
	var name_l := Label.new()
	UI.set_copy(name_l, title)
	name_l.theme_type_variation = "CaptionLabel"
	UI.set_ink(name_l, ESTATE_SAND)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var val_l := Label.new()
	UI.set_copy(val_l, value)
	val_l.theme_type_variation = "SectionLabel"
	UI.set_ink(val_l, ESTATE_IVORY)
	row.add_child(val_l)
	return slot


static func present_courtyard_visitors(host: Control, rows: Array) -> void:
	host._visitor_count = rows.size()
	host.visitors_tab.visible = true
	if host.swap != null:
		host.swap.visible = not host.growth_member_route.is_valid() and host.active_drawer == "visitors" and host._visitor_count > 0
	if host.invite_tea_btn != null:
		host.invite_tea_btn.visible = host.active_drawer == "visitors" and host._visitor_count > 0 and host._recruit_invite_qty > 0
	host._sync_dock_buttons()
	var visuals := PackedStringArray()
	for entry in rows:
		var visual := str(entry.get("hero", {}).get("visual_id", ""))
		if not visual.is_empty():
			visuals.append(visual)
		if visuals.size() >= 3:
			break
	var sig := ",".join(visuals)
	if sig == host.visitor_stage_signature:
		host._layout_stage_objects()
		return
	host.visitor_stage_signature = sig
	for child in host.courtyard_visitors.get_children():
		host.courtyard_visitors.remove_child(child)
		child.queue_free()
	if host.character_library == null:
		host._layout_stage_objects()
		return
	for visual_id in visuals:
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.draw.connect(func():
			var cx := floorf(holder.size.x * 0.5 / 2.0) * 2.0
			var by := floorf((holder.size.y - 6.0) / 2.0) * 2.0
			holder.draw_rect(Rect2(cx - 14.0, by, 28.0, 4.0), Color(0.06, 0.04, 0.03, 0.36)))
		var sprite := PixelActor.new()
		sprite.ground_ratio = 0.94
		sprite.preserve_relative_size = true
		sprite.focus_idle_camera = true
		sprite.keep_idle_scale = true
		sprite.max_display_size = Vector2(58.0, 64.0)
		sprite.scale_step = 0.5
		sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(sprite)
		host.courtyard_visitors.add_child(holder)
		sprite.set_visual(host.character_library, visual_id)
		sprite.set_motion_enabled(host.motion_enabled)
		sprite.actor.flip_h = true
	host._layout_stage_objects()


static func refresh_veranda_hub_chips(host: Control, snapshot: Dictionary) -> void:
	var hub: Dictionary = snapshot.get("camp_hub", {})
	var npcs_by_id: Dictionary = snapshot.get("camp_npcs", {}).get("by_id", {})
	var bday_id := ""
	var bday_name := ""
	var first_todo_id := ""
	var todo_count := 0
	for nid in npcs_by_id:
		var info: Dictionary = npcs_by_id[nid]
		if not bool(info.get("unlocked", false)):
			continue
		if bool(info.get("is_birthday_today", false)) and not bool(info.get("birthday_done_today", false)):
			if bday_id.is_empty():
				bday_id = String(nid)
				bday_name = String(info.get("name", ""))
		var has_todo := bool(info.get("story_available", false)) or bool(info.get("keepsake_claimable", false)) or bool(info.get("spouse_gift_ready", false)) or bool(info.get("wish_pending", false)) or bool(info.get("favor_pending", false))
		if has_todo:
			todo_count += 1
			if first_todo_id.is_empty():
				first_todo_id = String(nid)

	var camp: Dictionary = snapshot.get("camp", {})
	var can_expand := (not bool(camp.get("capped", false))) and bool(camp.get("can_upgrade", false))
	if host.art != null and host.art.has_method("set_ambient_lantern_hints"):
		host.art.set_ambient_lantern_hints({
			"expansion": can_expand,
			"neighbors": (not bday_id.is_empty()) or todo_count > 0,
		})

	if host.veranda_hub_chips == null:
		return
	var specs: Array[Dictionary] = []
	if bool(hub.get("ritual_active", false)) and not bool(hub.get("ritual_claimed", false)):
		var oc_id := String(hub.get("ritual_id", ""))
		var r_lbl := String(hub.get("ritual_title", ""))
		if r_lbl.is_empty():
			r_lbl = GameText.camp_ui("camp_veranda.chip.ritual")
		specs.append({"id": "ritual", "text": r_lbl, "border": "c97948", "dot": Color("f5b25b"), "arg": oc_id})
	if not bday_id.is_empty():
		specs.append({"id": "birthday", "text": GameText.camp_ui("camp_veranda.chip.birthday") % bday_name, "border": "b86c7c", "dot": Color("f58fa4"), "arg": bday_id})
	elif todo_count > 0:
		specs.append({"id": "tea_todo", "text": GameText.camp_ui("camp_veranda.chip.tea_todo") % todo_count, "border": "9e794c", "dot": Color("f5d26b"), "arg": first_todo_id})
	if specs.size() < 3 and bool(hub.get("caravan_active", false)) and int(hub.get("caravan_offers_left", 0)) > 0:
		specs.append({"id": "caravan", "text": GameText.camp_ui("camp_veranda.chip.caravan"), "border": "6c86a3", "dot": Color("9cc4e4"), "arg": "caravan"})
	if specs.size() < 3 and int(snapshot.get("metals", 0)) >= maxi(1, int(snapshot.get("metal_cap", 5))):
		specs.append({"id": "mithril_full", "text": GameText.camp_ui("camp_veranda.chip.mithril_full"), "border": "6a99b8", "dot": Color("9fd8f5"), "arg": "metal"})

	var sig := JSON.stringify(specs)
	if sig == String(host.veranda_hub_chips.get_meta("sig", "")):
		return
	host.veranda_hub_chips.set_meta("sig", sig)
	for child in host.veranda_hub_chips.get_children():
		host.veranda_hub_chips.remove_child(child)
		child.queue_free()
	host.veranda_hub_chips.visible = not specs.is_empty()
	for sp in specs:
		var btn := Button.new()
		btn.name = "HubChip_" + String(sp.id)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.set_meta("ui_custom_audio", true)
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		UI.set_copy(btn, String(sp.text))
		btn.theme_type_variation = "CaptionLabel"
		btn.add_theme_font_size_override("font_size", 11)
		UI.set_ink(btn, Color("f7ecd4"))
		btn.add_theme_color_override("font_hover_color", Color("fff7e0"))
		var bhex := String(sp.border)
		btn.add_theme_stylebox_override("normal", UI.padded_ornament("3b291ce6", bhex, 14.0, 3.0, "panel", false, "wood_plaque"))
		btn.add_theme_stylebox_override("hover", UI.padded_ornament("523a26f5", "d9ad52", 14.0, 3.0, "panel", false, "wood_plaque"))
		btn.add_theme_stylebox_override("pressed", UI.padded_ornament("2e1e14f5", "b08354", 14.0, 3.0, "panel", false, "wood_plaque"))
		var dot_col: Color = sp.dot
		btn.draw.connect(func():
			btn.draw_rect(Rect2(6.0, floorf(btn.size.y * 0.5 - 2.0), 4.0, 4.0), dot_col))
		var cid := String(sp.id)
		var carg := String(sp.arg)
		btn.pressed.connect(func():
			host.sound_requested.emit("wood")
			if cid == "ritual":
				if host.art != null and host.art.has_method("trigger_ritual_celebration"):
					host.art.trigger_ritual_celebration(carg)
				if not carg.is_empty():
					host.festival_ritual_requested.emit(carg)
			elif cid == "birthday" or cid == "tea_todo":
				host.open_neighbor(carg, false)
			elif cid == "caravan":
				host.open_shop_station("caravan")
			elif cid == "mithril_full":
				host.open_store_focus("metal"))
		host.veranda_hub_chips.add_child(btn)


static func refresh_store_focus_bar(host: Control, res_id: String) -> void:
	if host.store_focus_bar == null:
		return
	var valid: bool = String(host.active_drawer) == "store" and res_id in ["wood", "iron", "hide", "dust", "ash", "amber"]
	host.store_focus_bar.visible = valid
	if not valid:
		return
	var snap: Dictionary = host._full_snapshot
	var icon_rect: TextureRect = host.store_focus_bar.get_node("Row/Icon")
	icon_rect.texture = UIIcons.texture_at(res_id, 16, &"dark_color")
	var mat_name := UI.Resources.display_name(res_id)
	var stock := int(snap.get(res_id, 0))
	var hr := 0
	if res_id == "wood":
		var camp: Dictionary = snap.get("camp", {})
		var p := maxi(1, int(camp.get("period", 30)))
		hr = roundi(float(int(camp.get("wood_per_tick", 0))) * 3600.0 / float(p))
	else:
		for mrow in snap.get("material_rows", []):
			if String(mrow.get("id", "")) == res_id:
				mat_name = String(mrow.get("name", mat_name))
				stock = int(mrow.get("amount", stock))
				var mp := maxi(1, int(mrow.get("period", 90)))
				hr = roundi(float(int(mrow.get("income", 0))) * 3600.0 / float(mp))
				break
	var info_parts := PackedStringArray(["%s %s" % [mat_name, ResourceText.compact_amount(stock)]])
	if hr > 0:
		info_parts.append(GameText.camp_ui("camp_storehouse.focus_bar.hourly") % host._number(hr))
	UI.set_copy(host.store_focus_bar.get_node("Row/Info"), CopyFormat.join_meta(info_parts))
	var producers: PackedStringArray = []
	var members: Dictionary = snap.get("members", {})
	for mid in members:
		var md: Dictionary = members[mid]
		if bool(md.get("owned", false)) and String(md.get("material", "")) == res_id:
			var hname := String(md.get("hero", {}).get("name", ""))
			if not hname.is_empty():
				producers.append(hname)
				if producers.size() >= 3:
					break
	var src_lbl: Label = host.store_focus_bar.get_node("Row/Sources")
	if not producers.is_empty():
		UI.set_copy(src_lbl, GameText.camp_ui("camp_storehouse.focus_bar.sources") % "、".join(producers))
		src_lbl.visible = true
	elif res_id == "wood":
		src_lbl.visible = false
	else:
		UI.set_copy(src_lbl, GameText.camp_ui("camp_storehouse.focus_bar.no_source"))
		src_lbl.visible = true


static func refresh_teahouse_filter_bar(host: Control) -> void:
	if host.teahouse_filter_bar == null or host.teahouse_stage == null:
		return
	var show_bar: bool = String(host.active_drawer) == "visitors" and host.teahouse_stage.candidate_count() > 0
	host.teahouse_filter_bar.visible = show_bar
	if not show_bar:
		return
	var counts: Dictionary = host.teahouse_stage.filter_counts()
	var mode: String = String(host.teahouse_stage.filter_mode)
	var specs := [
		{"id": "all", "text": GameText.camp_ui("recruit_teahouse.filter.all")},
		{"id": "new_mat", "text": "%s %d" % [GameText.camp_ui("recruit_teahouse.filter.new_mat"), int(counts.get("new_mat", 0))]},
		{"id": "new_job", "text": "%s %d" % [GameText.camp_ui("recruit_teahouse.filter.new_job"), int(counts.get("new_job", 0))]},
	]
	var sig := "%s|%s" % [mode, JSON.stringify(specs)]
	if sig == String(host.teahouse_filter_bar.get_meta("sig", "")):
		return
	host.teahouse_filter_bar.set_meta("sig", sig)
	for child in host.teahouse_filter_bar.get_children():
		host.teahouse_filter_bar.remove_child(child)
		child.queue_free()
	for sp in specs:
		var fid := String(sp.id)
		var active := (fid == mode)
		var btn := Button.new()
		btn.name = "TeaFilter_" + fid
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.set_meta("ui_custom_audio", true)
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		UI.set_copy(btn, String(sp.text))
		btn.theme_type_variation = "CaptionLabel"
		btn.add_theme_font_size_override("font_size", 11)
		UI.set_ink(btn, Color("fff4d8") if active else Color("d6c19e"))
		btn.add_theme_color_override("font_hover_color", Color("fff8e6"))
		btn.add_theme_stylebox_override("normal", UI.padded_ornament("523824f2" if active else "2e1f14d8", "d9ad52" if active else "78593c", 10.0, 3.0, "panel", false, "wood_plaque"))
		btn.add_theme_stylebox_override("hover", UI.padded_ornament("5e4028f5", "e6c26e", 10.0, 3.0, "panel", false, "wood_plaque"))
		btn.add_theme_stylebox_override("pressed", UI.padded_ornament("3b291cf5", "b08354", 10.0, 3.0, "panel", false, "wood_plaque"))
		btn.pressed.connect(func():
			host.sound_requested.emit("wood")
			host.teahouse_stage.set_filter_mode(fid)
			refresh_teahouse_filter_bar(host))
		host.teahouse_filter_bar.add_child(btn)


static func refresh_hall_tier_bar(host: Control) -> void:
	if host.hall_tier_bar == null or host.art == null:
		return
	var show_bar: bool = String(host.active_drawer) == "expansion"
	host.hall_tier_bar.visible = show_bar
	if not show_bar:
		return
	var lvl := maxi(1, int(host.art.level))
	var cur_tier := ProceduralBuildings.stage_tier(lvl)
	var is_bp := bool(host.art.blueprint_active)
	var preview_tier := ProceduralBuildings.stage_tier(int(host.art.preview_level)) if (is_bp and int(host.art.preview_level) > 0) else -1
	var sig := "%d|%d|%s|%d" % [lvl, cur_tier, str(is_bp), preview_tier]
	if sig == String(host.hall_tier_bar.get_meta("sig", "")):
		return
	host.hall_tier_bar.set_meta("sig", sig)
	for child in host.hall_tier_bar.get_children():
		host.hall_tier_bar.remove_child(child)
		child.queue_free()
	var milestones: Array[Dictionary] = [
		{"tier": 0, "milestone": 1, "label": GameText.camp_ui("camp_hall.tier_bar.tier_1")},
		{"tier": 1, "milestone": 6, "label": GameText.camp_ui("camp_hall.tier_bar.tier_2")},
		{"tier": 2, "milestone": 12, "label": GameText.camp_ui("camp_hall.tier_bar.tier_3")},
		{"tier": 3, "milestone": 21, "label": GameText.camp_ui("camp_hall.tier_bar.tier_4")},
		{"tier": 4, "milestone": 30, "label": GameText.camp_ui("camp_hall.tier_bar.tier_5")},
	]
	for ms in milestones:
		var ti := int(ms.tier)
		var mlv := int(ms.milestone)
		var can_view := ti <= cur_tier + 1
		var is_selected := (ti == preview_tier) if is_bp else (ti == cur_tier)
		var btn := Button.new()
		btn.name = "HallTier_%d" % ti
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = not can_view
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_view else Control.CURSOR_ARROW
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.set_meta("ui_custom_audio", true)
		btn.custom_minimum_size = Vector2(68.0, 24.0)
		UI.set_copy(btn, "%s %s" % [String(ms.label), CopyFormat.level(mlv)])
		btn.theme_type_variation = "CaptionLabel"
		btn.add_theme_font_size_override("font_size", 10)
		if is_selected and is_bp:
			UI.set_ink(btn, Color("e6f4ff"))
			btn.add_theme_stylebox_override("normal", UI.padded_ornament("244163f2", "7eb6e6", 8.0, 2.0, "panel", false, "wood_plaque"))
			btn.add_theme_stylebox_override("hover", UI.padded_ornament("2c4f78f5", "9fd0f5", 8.0, 2.0, "panel", false, "wood_plaque"))
		elif is_selected:
			UI.set_ink(btn, Color("fff4d8"))
			btn.add_theme_stylebox_override("normal", UI.padded_ornament("523824f2", "d9ad52", 8.0, 2.0, "panel", false, "wood_plaque"))
			btn.add_theme_stylebox_override("hover", UI.padded_ornament("5e4028f5", "e6c26e", 8.0, 2.0, "panel", false, "wood_plaque"))
		elif can_view:
			UI.set_ink(btn, Color("d8c7a8"))
			btn.add_theme_color_override("font_hover_color", Color("fff4d8"))
			btn.add_theme_stylebox_override("normal", UI.padded_ornament("332318de", "7a5a3d", 8.0, 2.0, "panel", false, "wood_plaque"))
			btn.add_theme_stylebox_override("hover", UI.padded_ornament("473121ee", "b88c55", 8.0, 2.0, "panel", false, "wood_plaque"))
		else:
			btn.add_theme_color_override("font_disabled_color", Color("8a7c68", 0.72))
			btn.add_theme_stylebox_override("disabled", UI.padded_ornament("2218109c", "4a3726", 8.0, 2.0, "panel", false, "wood_plaque"))
		btn.add_theme_stylebox_override("pressed", UI.padded_ornament("2b1c12f5", "b08354", 8.0, 2.0, "panel", false, "wood_plaque"))
		btn.pressed.connect(func():
			host.sound_requested.emit("paper")
			if ti == cur_tier:
				host.art.blueprint_active = false
				host.art.set_preview_level(0)
			else:
				host.art.blueprint_active = true
				host.art.set_preview_level(mlv)
			if host.main_hall_stage != null:
				host.main_hall_stage.set_blueprint_active(host.art.blueprint_active)
			host._sync_preview_pills()
			host._layout_stage_objects())
		host.hall_tier_bar.add_child(btn)
	host._layout_stage_objects.call_deferred()


static func arrange(host: Control) -> void:
	if not host.is_node_ready() or host._arranging:
		return
	host._arranging = true
	host.veranda_dock.offset_left = 0.0
	host.veranda_dock.offset_right = 0.0
	host.veranda_dock.offset_top = -62.0
	host.veranda_dock.offset_bottom = 0.0
	host.overview.get_node("Identity").offset_left = 22.0
	host.overview.get_node("Identity").offset_top = 18.0
	host.overview.get_node("Income").offset_left = 24.0
	host.overview.get_node("Income").offset_top = -46.0
	host.overview.get_node("Income").offset_bottom = -16.0
	host.overview.get_node("CampProgress").offset_left = 24.0
	host.overview.get_node("CampProgress").offset_top = -18.0
	host.overview.get_node("CampProgress").offset_bottom = -12.0
	host.overview.get_node("CampTimer").anchor_left = 1.0
	host.overview.get_node("CampTimer").anchor_right = 1.0
	host.overview.get_node("CampTimer").offset_left = -416.0
	host.overview.get_node("CampTimer").offset_right = -268.0
	host.overview.get_node("CampTimer").offset_top = -41.0
	host.overview.get_node("CampTimer").offset_bottom = -21.0
	host.overview.get_node("CampTimer").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var reason_lbl: RichTextLabel = host.expansion.get_node_or_null("CampReason")
	if reason_lbl != null and reason_lbl.visible and reason_lbl.get_parsed_text().strip_edges().is_empty():
		reason_lbl.visible = false
	var avail_h := maxf(240.0, host.size.y - 64.0) if host.size.y > 100.0 else 636.0
	var hdr_h := 48.0
	if host._scroll_hdr_col != null:
		hdr_h = 0.0
		var h_vis := 0
		var h_sep := float(host._scroll_hdr_col.get_theme_constant("separation"))
		for ch in host._scroll_hdr_col.get_children():
			if ch is Control and (ch as Control).visible:
				hdr_h += (ch as Control).get_combined_minimum_size().y
				h_vis += 1
		if h_vis > 1:
			hdr_h += h_sep * float(h_vis - 1)
		hdr_h = maxf(hdr_h, host._scroll_hdr_col.get_combined_minimum_size().y)
	var exp_h := 0.0
	if host.expansion != null:
		var vis_children := 0
		var sep := float(host.expansion.get_theme_constant("separation"))
		for ch in host.expansion.get_children():
			if ch is Control and (ch as Control).visible:
				var ch_h: float = (ch as Control).get_combined_minimum_size().y
				if ch is HFlowContainer:
					var flow_rows := maxi(1, ceili(float(ch.get_child_count()) / 4.0))
					var row_h := maxf(18.0, ch.get_combined_minimum_size().y / float(flow_rows))
					ch_h = float(flow_rows) * row_h + float(maxi(0, flow_rows - 1)) * 6.0 if ch.get_child_count() > 0 else 0.0
				exp_h += ch_h
				vis_children += 1
		if vis_children > 1:
			exp_h += sep * float(vis_children - 1)
		exp_h = maxf(exp_h, 160.0)
	else:
		exp_h = 210.0
	var content_h := ceilf(30.0 + hdr_h + 8.0 + exp_h + 35.0)
	var main_h := clampf(content_h, 240.0, avail_h)
	var main_top := floorf(52.0 + (avail_h - main_h) * 0.5)
	host.drawer.anchor_left = 1.0
	host.drawer.anchor_right = 1.0
	host.drawer.anchor_top = 0.0
	host.drawer.anchor_bottom = 0.0
	host.drawer.offset_left = -host.MAIN_HALL_DRAWER_W - 14.0
	host.drawer.offset_right = -14.0
	host.drawer.offset_top = main_top
	host.drawer.offset_bottom = main_top + main_h
	if host.active_drawer == "expansion":
		host.art.center_shift_x = -host.MAIN_HALL_DRAWER_W * 0.50
	host._apply_recruit_drawer_progress(host._recruit_drawer_t)
	host._sync_backdrop_horizon()
	host._layout_stage_objects()
	host._layout_storehouse_overlays()
	host._arranging = false


static func maybe_trigger_storehouse_spoils(host: Control) -> void:
	if host.active_drawer != "store" or host.storehouse_stage == null:
		return
	var hub: Dictionary = host._full_snapshot.get("camp_hub", {})
	var seq := int(hub.get("last_spoils_seq", 0))
	if seq > host._seen_spoils_seq:
		host._seen_spoils_seq = seq
		var spoils: Dictionary = hub.get("last_spoils", {})
		if not spoils.is_empty():
			host.storehouse_stage.trigger_expedition_spoils(spoils)
			host.sound_requested.emit("chime")


static func maybe_trigger_feast(host: Control) -> void:
	if not host.active_drawer.is_empty() or not host.is_visible_in_tree():
		return
	var hub: Dictionary = host._full_snapshot.get("camp_hub", {})
	var seq := int(hub.get("last_feast_seq", 0))
	if seq <= host._seen_feast_seq:
		return
	host._seen_feast_seq = seq
	var feast: Dictionary = hub.get("last_feast", {})
	if feast.is_empty():
		return
	if host.art != null:
		host.art.trigger_ritual_celebration(String(feast.get("occasion_id", "")))
	host.show_notice(GameText.interface("expedition_supplies.feast_notice") % String(feast.get("occasion_name", "")))
	if host.courtyard_neighbors != null:
		for person_raw in feast.get("participants", []):
			var person: Dictionary = person_raw
			var line := String(person.get("line", "")).strip_edges()
			if not line.is_empty():
				host.courtyard_neighbors.show_bubble(String(person.get("id", "")), line, false)
	host.sound_requested.emit("chime")
