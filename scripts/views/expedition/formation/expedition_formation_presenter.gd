extends RefCounted
const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Builds team controls and projects the selected team into its formation panel.


const Specs = preload("res://scripts/views/expedition/expedition_page_specs.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const PILL_BUTTON_SIZE := Vector2(54, 62)
const PILL_ICON_SIZE := 24
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
static var SLOT_ROLES := Specs.SLOT_ROLES
const DeploymentCard = preload("res://scripts/views/expedition/formation/expedition_formation_card.gd").DeploymentCard


static func _build_team_picker(host: Control) -> void:
	# 拆掉机械长条工具盒：透明无框托架，让「双队风动军旗座 / 雕刻虎符 / 釉彩药瓶 / 朱泥方印」作为独立实体器物自然散落于地图右下角！
	host.team_picker_pill = PanelContainer.new()
	host.team_picker_pill.name = "TeamPickerPill"
	host.team_picker_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker_pill.size_flags_vertical = Control.SIZE_SHRINK_END
	host.team_picker_pill.clip_contents = false
	UI.set_panel_style(host.team_picker_pill, StyleBoxEmpty.new())
	var start_idx  = host.start_button.get_index()
	host.preparation_row.add_child(host.team_picker_pill)
	host.preparation_row.move_child(host.team_picker_pill, start_idx)
	host.team_picker = HBoxContainer.new()
	host.team_picker.name = "TeamPicker"
	host.team_picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker.clip_contents = false
	UI.set_spacing(host.team_picker, 10)
	host.team_picker_pill.add_child(host.team_picker)
	var group  := ButtonGroup.new()
	host._team_icon_rects.clear()
	host._team_overlay_nodes.clear()
	host._team_captions.clear()
	for i in GameCatalogView.EXPEDITION_TEAMS:
		var idle := TeamStatus.label({})
		var pack := _make_artifact_slot("TeamFlag%d" % i, "team_banner_stand", "%d|idle" % i, Glossary.team_name(i), idle, UIIcons.team_banner(i, PILL_ICON_SIZE))
		var button: ArtifactBtn = pack.button
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(54, 62)
		host._team_icon_rects.append(pack.icon)
		host._team_captions.append(pack.label)
		host._team_overlay_nodes.append(pack.overlay)
		button.pressed.connect(host._on_team_card_pressed.bind(i))
		host.team_picker.add_child(button)
		host.team_cards.append(button)

	host._roster_sep = ColorRect.new()
	host._roster_sep.custom_minimum_size = Vector2(0, 0)
	host._roster_sep.visible = false
	host._roster_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker.add_child(host._roster_sep)

	var roster_caption := GameText.battle_ui("expedition_formation_presenter.build_team_picker.roster_pack")
	var roster_pack := _make_artifact_slot("TeamRosterButton", "tiger_tally", "normal", roster_caption, roster_caption, UIIcons.texture_at("party", PILL_ICON_SIZE))
	host.roster_pill_button = roster_pack.button
	host.roster_pill_button.focus_mode = Control.FOCUS_ALL
	host.roster_pill_button.custom_minimum_size = Vector2(54, 62)
	host._roster_pill_icon = roster_pack.icon
	host._roster_pill_label = roster_pack.label
	host.roster_pill_button.pressed.connect(func():
		if host.roster_pill_button is ArtifactBtn:
			(host.roster_pill_button as ArtifactBtn).trigger_impact(Color("e6b85c"))
		host.toggle_dual_roster())
	host.team_picker.add_child(host.roster_pill_button)

	host._team_sep = ColorRect.new()
	host._team_sep.custom_minimum_size = Vector2(0, 0)
	host._team_sep.visible = false
	host._team_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker.add_child(host._team_sep)

	var oil_caption := GameText.battle_ui("expedition_formation_presenter.build_team_picker.oil_pack")
	var oil_pack := _make_artifact_slot("TeamOilButton", "ceramic_oil_flask", "empty", oil_caption, oil_caption, UIIcons.texture_at("oil", PILL_ICON_SIZE))
	host.oil_button = oil_pack.button
	host.oil_button.custom_minimum_size = Vector2(52, 62)
	host.oil_button.visible = false
	host.oil_button.disabled = true
	host._oil_pill_icon = oil_pack.icon
	host._oil_pill_label = oil_pack.label
	host.oil_button.pressed.connect(host._toggle_oil_slip)
	host._oil_active_dot = Control.new()
	host._oil_active_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._oil_active_dot.visible = false
	host.oil_button.add_child(host._oil_active_dot)
	host.team_picker.add_child(host.oil_button)

	host._charm_sep = ColorRect.new()
	host._charm_sep.custom_minimum_size = Vector2(0, 0)
	host._charm_sep.visible = false
	host._charm_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker.add_child(host._charm_sep)

	var charm_caption := GameText.battle_ui("expedition_formation_presenter.build_team_picker.charm_pack")
	var charm_pack := _make_artifact_slot("TeamCharmButton", "shogi_redeploy", "normal", charm_caption, charm_caption, UIIcons.texture_at("ema", PILL_ICON_SIZE))
	host.charm_prep_button = charm_pack.button
	host.charm_prep_button.custom_minimum_size = Vector2(48, 62)
	host._charm_pill_icon = charm_pack.icon
	host._charm_pill_label = charm_pack.label
	host.charm_prep_button.visible = false
	host.charm_prep_button.pressed.connect(host._open_charm_menu)
	host.team_picker.add_child(host.charm_prep_button)

	host.charm_prep_popup = PopupMenu.new()
	host.charm_prep_popup.name = "TeamCharmMenu"
	host.charm_prep_popup.id_pressed.connect(host._on_charm_menu_selected)
	host.add_child(host.charm_prep_popup)

	host._supply_sep = ColorRect.new()
	host._supply_sep.custom_minimum_size = Vector2(0, 0)
	host._supply_sep.visible = false
	host._supply_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_picker.add_child(host._supply_sep)
	var supply_caption := GameText.interface("expedition_supplies.button")
	var supply_pack := _make_artifact_slot("TeamSupplyButton", "supply_satchel", "normal", supply_caption, supply_caption, UIIcons.item_at("hanami_bento", PILL_ICON_SIZE))
	host.supply_prep_button = supply_pack.button
	host.supply_prep_button.custom_minimum_size = Vector2(52, 62)
	host._supply_pill_icon = supply_pack.icon
	host._supply_pill_label = supply_pack.label
	host.supply_prep_button.visible = false
	host.supply_prep_button.pressed.connect(host._open_supply_menu)
	host.team_picker.add_child(host.supply_prep_button)

	_on_team_card_pressed(host, 0)
	host._team_picker_initialized = true
	host._apply_region_ui_theme(0, true)


static func _supplies_for_selected_team(host: Control) -> Dictionary:
	var prep: Dictionary = host.team_prep.get(host.selected_team, {})
	var supplies: Variant = prep.get("supplies", {})
	return supplies if supplies is Dictionary else {}


static func close_supply_slip(host: Control) -> void:
	if host.supply_slip != null and host.supply_slip.visible:
		host.supply_slip.close()


static func _open_supply_menu(host: Control) -> void:
	if host.supply_slip == null or host.supply_prep_button == null:
		return
	if host.supply_slip.visible:
		close_supply_slip(host)
		host.sound_requested.emit("paper", -18.0)
		return
	var supplies := _supplies_for_selected_team(host)
	var stage_id := String(supplies.get("stage_id", ""))
	if stage_id.is_empty():
		return
	host.close_dual_roster()
	close_oil_slip(host)
	host.close_formation()
	if host.chapter_popup != null and host.chapter_popup.visible:
		host.chapter_popup.hide()
	if host.supply_prep_button is ArtifactBtn:
		(host.supply_prep_button as ArtifactBtn).trigger_impact(Color("d99842"))
	host.sound_requested.emit("paper", -16.0)
	var locked: bool = not host.provider_available or host._departing or host._selected_team_locked()
	host.supply_slip.open_above(host.supply_prep_button, supplies, host.selected_team, locked)


static func _on_supply_menu_selected(_host: Control, _id: int) -> void:
	pass


static func _refresh_team_supply_button(host: Control) -> void:
	if host.supply_prep_button == null or host._supply_sep == null:
		return
	var supplies := _supplies_for_selected_team(host)
	var owned: Dictionary = supplies.get("owned", {})
	var owned_total := int(owned.get("hanami_bento", 0))
	var active_count := int(bool(supplies.get("bento", false)))
	var show_button := not String(supplies.get("stage_id", "")).is_empty() and (owned_total > 0 or active_count > 0)
	host.supply_prep_button.visible = show_button
	host._supply_sep.visible = false
	var locked: bool = not host.provider_available or host._departing or host._selected_team_locked()
	host.supply_prep_button.disabled = locked
	if not show_button:
		close_supply_slip(host)
		return
	var t: Dictionary = host._active_ui_theme()
	var dark := bool(t.get("dark", false))
	var surf: StringName = &"dark" if dark else &"light"
	var icon_id := "hanami_bento"
	host._supply_pill_icon.texture = UIIcons.item_at(icon_id, PILL_ICON_SIZE, surf)
	UI.set_copy(host._supply_pill_label, GameText.interface("expedition_supplies.button_active") % active_count if active_count > 0 else GameText.interface("expedition_supplies.button"))
	UI.set_ink(host._supply_pill_label, Color("f4cc72") if dark else UI.SEAL if active_count > 0 else Color(t.ink))
	host.supply_prep_button.accessibility_name = host._supply_pill_label.text
	if host.supply_prep_button is ArtifactBtn:
		var ab := host.supply_prep_button as ArtifactBtn
		ab.set_variant("active" if active_count > 0 else "normal")
		ab.whisper_text = host._supply_pill_label.text
		ab.set_ambient(dark, Color(t.accent))
		ab.set_pips(active_count, 2 if active_count > 0 else 0, Color("f0cc74") if dark else UI.SEAL)
	if host.supply_slip != null and host.supply_slip.visible:
		host.supply_slip.refresh(supplies, host.selected_team, locked)


static func _make_artifact_slot(node_name: String, kind: String, variant: String, whisper: String, caption: String, icon_tex: Texture2D) -> Dictionary:
	var btn := ArtifactBtn.new()
	btn.name = node_name
	btn.accessibility_name = caption
	btn.custom_minimum_size = PILL_BUTTON_SIZE
	btn.configure(kind, variant, whisper, "", 1.0)
	btn.action_caption = whisper

	# The sprite draws the action. These nodes retain the full status and icon metadata.
	var icon_rect := UIIcons.make_texture_rect(icon_tex, PILL_ICON_SIZE)
	icon_rect.visible = false
	btn.add_child(icon_rect)

	var lbl := Label.new()
	lbl.visible = false
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_copy(lbl, caption)
	UI.Typography.apply(lbl, &"caption", 11)
	UI.set_ink(lbl, UI.INK)
	btn.add_child(lbl)

	var overlay := Control.new()
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(overlay)

	return {"button": btn, "icon": icon_rect, "label": lbl, "overlay": overlay}


static func _toggle_oil_slip(host: Control) -> void:
	## 9.1 已切断远征侧药油入口：保留节点与兼容方法签名，点击无效果且不打开油笺。
	close_oil_slip(host)


static func close_oil_slip(host: Control) -> void:
	if host.oil_slip != null and host.oil_slip.visible:
		host.oil_slip.close()


static func _refresh_team_oil_button(host: Control) -> void:
	## 9.1 已移除远征侧药油按钮展示与快照读取。
	if host.oil_button != null:
		host.oil_button.visible = false
		host.oil_button.disabled = true
	if host._oil_active_dot != null:
		host._oil_active_dot.visible = false
	close_oil_slip(host)


static func _bag_owned_qty(host: Control, item_id: String) -> int:
	var bag: Dictionary = host._projection.get("bag", {})
	for s_raw in bag.get("slots", []):
		if s_raw is Dictionary and String(s_raw.get("kind", "")) == "item" and String(s_raw.get("id", "")) == item_id:
			return int(s_raw.get("qty", 0))
	return 0


static func _open_charm_menu(host: Control) -> void:
	if host.charm_prep_popup == null or host.charm_prep_button == null:
		return
	var charms: Dictionary = (host._projection.get("bag", {}) as Dictionary).get("charms", {})
	var defs  := [
		{"id": "fortune_omamori", "name": Glossary.ITEMS["fortune_omamori"], "wins_key": "fortune_wins", "desc": GameText.battle_ui("expedition_formation_presenter.open_charm_menu.desc")},
		{"id": "swift_edict", "name": Glossary.ITEMS["swift_edict"], "wins_key": "edict_wins", "desc": GameText.battle_ui("expedition_formation_presenter.open_charm_menu.desc_2")},
	]
	host.charm_prep_popup.clear()
	for i in defs.size():
		var d: Dictionary = defs[i]
		var iid  := String(d.id)
		var qty  = _bag_owned_qty(host, iid)
		var active_w  := int(charms.get(String(d.wins_key), 0))
		var status_s  := (GameText.battle_ui("expedition_formation_presenter.open_charm_menu.status_s") % [active_w, qty]) if active_w > 0 else (GameText.battle_ui("expedition_formation_presenter.open_charm_menu.status_s_2") % qty)
		host.charm_prep_popup.add_item(UI.Typography.native_item_copy(CopyFormat.meta("%s（%s）" % [String(d.name), status_s], String(d.desc))), i)
		host.charm_prep_popup.set_item_metadata(i, iid)
		host.charm_prep_popup.set_item_disabled(i, qty <= 0 or active_w >= GameCatalogView.max_charm_wins())
	host.charm_prep_popup.add_separator()
	host.charm_prep_popup.add_item(GameText.battle_ui("expedition_formation_presenter.open_charm_menu"), 99)
	host.charm_prep_popup.set_item_metadata(host.charm_prep_popup.item_count - 1, "__shop__")
	var r  = host.charm_prep_button.get_global_rect()
	host.charm_prep_popup.position = Vector2i(int(r.position.x), int(r.position.y - 132.0))
	host.charm_prep_popup.popup()


static func _on_charm_menu_selected(host: Control, id: int) -> void:
	if host.charm_prep_popup == null:
		return
	var idx  = host.charm_prep_popup.get_item_index(id)
	if idx < 0:
		return
	var meta  := String(host.charm_prep_popup.get_item_metadata(idx))
	if meta == "__shop__":
		host.shop_requested.emit("staples")
	elif not meta.is_empty():
		host.sound_requested.emit("seal", -14.0)
		host.bag_item_use_requested.emit(meta)


static func _refresh_team_charm_button(host: Control) -> void:
	if host.charm_prep_button == null or host._charm_sep == null:
		return
	var charms: Dictionary = (host._projection.get("bag", {}) as Dictionary).get("charms", {})
	var fw  := int(charms.get("fortune_wins", 0))
	var ew  := int(charms.get("edict_wins", 0))
	var owned_total  = _bag_owned_qty(host, "fortune_omamori") + _bag_owned_qty(host, "swift_edict")
	var active_parts: Array[String] = []
	if fw > 0:
		active_parts.append(GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button") % fw)
	if ew > 0:
		active_parts.append(GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button_2") % ew)
	var show_btn  = (not active_parts.is_empty()) or (owned_total > 0)
	host.charm_prep_button.visible = show_btn
	host._charm_sep.visible = show_btn
	if not show_btn:
		return
	var t  = host._active_ui_theme()
	var dark  := bool(t.get("dark", false))
	var surf: StringName = &"dark" if dark else &"light"
	if host._charm_pill_icon != null:
		host._charm_pill_icon.texture = UIIcons.item_at("fortune_omamori", PILL_ICON_SIZE, surf) if not active_parts.is_empty() else UIIcons.texture_at("ema", PILL_ICON_SIZE, surf)
	if active_parts.size() == 1:
		host.charm_prep_button.accessibility_name = active_parts[0]
		if host._charm_pill_label != null:
			UI.set_copy(host._charm_pill_label, CopyFormat.split_meta(active_parts[0])[-1])
			UI.set_ink(host._charm_pill_label, Color("f4cc72") if dark else UI.SEAL)
	elif active_parts.size() > 1:
		host.charm_prep_button.accessibility_name = GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button.host_charm_prep_button_text") % active_parts.size()
		if host._charm_pill_label != null:
			UI.set_copy(host._charm_pill_label, GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button.host_charm_prep_button_text") % active_parts.size())
			UI.set_ink(host._charm_pill_label, Color("f4cc72") if dark else UI.SEAL)
	else:
		host.charm_prep_button.accessibility_name = GameText.battle_ui("expedition_formation_presenter.build_team_picker.charm_pack")
		if host._charm_pill_label != null:
			UI.set_copy(host._charm_pill_label, GameText.battle_ui("expedition_formation_presenter.build_team_picker.charm_pack"))
			UI.set_ink(host._charm_pill_label, Color(t.ink))
	var tip_lines: Array[String] = []
	if not active_parts.is_empty():
		tip_lines.append(GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button_4") + " / ".join(active_parts))
	if owned_total > 0:
		tip_lines.append(GameText.battle_ui("expedition_formation_presenter.refresh_team_charm_button_5") % owned_total)


static func _draw_team_icon_overlay(host: Control, overlay: Control, team_idx: int) -> void:
	var t  = host._active_ui_theme()
	var dark  := bool(t.get("dark", false))
	var active  = (team_idx == host.selected_team)
	var accent  := (Color("f0765a") if dark else Color("b43726")) if team_idx == 0 else (Color("68b8ea") if dark else Color("2e5673"))
	# 选中态底部 2px 专属色条
	if active:
		overlay.draw_rect(Rect2(6.0, overlay.size.y - 2.0, overlay.size.x - 12.0, 2.0), accent)
	# 后台作战或布阵星火（右上角 5×5 像素朱金小钻）
	if host.team_snaps.has(team_idx):
		var sx  := overlay.size.x - 7.0
		var sy  := 5.0
		var spark_col  := Color("d96b2b") if String(host.team_snaps[team_idx].get("phase", "")) != "deploy" else Color("c9a45c")
		overlay.draw_rect(Rect2(sx - 1.0, sy, 3.0, 1.0), spark_col)
		overlay.draw_rect(Rect2(sx, sy - 1.0, 1.0, 3.0), spark_col)
		overlay.draw_rect(Rect2(sx, sy, 1.0, 1.0), Color("fff4d4"))


static func _refresh_team_icons(host: Control) -> void:
	var theme: Dictionary = host._active_ui_theme()
	var dark := bool(theme.get("dark", false))
	var surface: StringName = &"dark" if dark else &"light"
	var teams: Array = host._projection.get("teams", [])
	for i in host.team_cards.size():
		var icon: TextureRect = host._team_icon_rects[i]
		icon.texture = UIIcons.team_banner(i, PILL_ICON_SIZE, true, surface)
		icon.modulate.a = 1.0 if i == host.selected_team else 0.84
		var caption: Label = host._team_captions[i]
		var snap: Dictionary = host.team_snaps.get(i, {})
		var status_txt := TeamStatus.label(snap)
		UI.set_copy(caption, status_txt)
		UI.set_ink(caption, Color(theme.ink))
		host.team_cards[i].accessibility_name = CopyFormat.meta(Glossary.team_name(i), caption.text)
		var art_btn := host.team_cards[i] as ArtifactBtn
		if art_btn != null:
			var fighting: bool = host.team_snaps.has(i)
			var active: bool = (i == host.selected_team)
			var st := "fighting" if fighting else ("active" if active else "idle")
			art_btn.set_variant("%d|%s" % [i, st])
			art_btn.set_fighting(fighting)
			art_btn.set_ambient(dark, Color("e66248") if i == 0 else Color("68b4e4"))
			art_btn.whisper_text = status_txt if fighting else Glossary.team_name(i)
			var team_name := Glossary.team_name(i)
			if not snap.get("settlement", {}).is_empty():
				art_btn.action_caption = GameText.battle_ui("expedition.team_results") % team_name
			elif snap.get("phase", "") == "deploy":
				art_btn.action_caption = GameText.battle_ui("expedition.team_edit") % team_name
			elif fighting:
				art_btn.action_caption = GameText.battle_ui("expedition.team_watch") % team_name
			else:
				art_btn.action_caption = team_name
			var row: Dictionary = teams[i] if i < teams.size() and teams[i] is Dictionary else {}
			var ids: Array = row.get("ids", [])
			var cap := mini(5, int(row.get("cap", 0)))
			var pip_col := Color("f08262") if i == 0 else Color("72bce8")
			art_btn.set_pips(ids.size(), cap, pip_col if active or fighting else pip_col.lerp(Color("a69884"), 0.45))


static func _on_team_card_pressed(host: Control, index: int) -> void:
	if host._team_picker_initialized and index < host.team_cards.size():
		var art_btn := host.team_cards[index] as ArtifactBtn
		if art_btn != null:
			art_btn.trigger_impact(Color("e66248") if index == 0 else Color("68b4e4"))
		host.sound_requested.emit("banner_flutter", -16.0)
	if host.team_snaps.has(index):
		host.focus_team(index)
		return
	if host._team_picker_initialized and index == host.selected_team:
		host.toggle_dual_roster()
		return
	host._set_selected_team(index, true)


static func _on_reserve_hovered(host: Control, id: String, entered: bool) -> void:
	if not host.formation.selected_id.is_empty():
		return
	var target_slot  := -1
	if entered and not id.is_empty():
		for i in host.party_cards.size():
			if host.party_cards[i].member_id.is_empty():
				target_slot = i
				break
	for i in host.party_cards.size():
		if host.party_cards[i] is DeploymentCard:
			(host.party_cards[i] as DeploymentCard).set_invite_glow(i == target_slot)


static func _on_formation_selection_changed(host: Control, id: String) -> void:
	var has_sel  := not id.is_empty()
	for card in host.party_cards:
		if card is DeploymentCard:
			(card as DeploymentCard).set_invite_glow(has_sel)


static func _on_formation_drag_active(host: Control, active: bool) -> void:
	for card in host.party_cards:
		if card is DeploymentCard:
			(card as DeploymentCard).set_invite_glow(active or not host.formation.selected_id.is_empty())


static func _quick_toggle_member(host: Control, id: String) -> void:
	if id.is_empty():
		return
	for entry in host.party_entries:
		if str(entry.get("id", "")) == id:
			host.party_remove_requested.emit(id)
			return
	for i in host.party_cards.size():
		if host.party_cards[i].member_id.is_empty():
			host.party_slot_requested.emit(id, i)
			return


static func _slot_pressed(host: Control, slot: int) -> void:
	if host.formation.visible:
		if not host.formation.selected_id.is_empty():
			host.party_slot_requested.emit(host.formation.selected_id, slot)
	elif slot < host.party_entries.size():
		host.party_member_requested.emit(String(host.party_entries[slot].id))
	else:
		host._toggle_formation()


static func present_party(host: Control, projection: Dictionary) -> void:
	host._projection = projection
	if host.dual_roster != null:
		host.dual_roster.present(projection, host.selected_team)
	_refresh_team_oil_button(host)
	_refresh_team_charm_button(host)
	_refresh_team_supply_button(host)
	var npcs_snap: Dictionary = projection.get("camp_npcs", {}) if projection.get("camp_npcs") is Dictionary else {}
	host._refresh_active_charm(npcs_snap.get("active_charm", {}), npcs_snap)
	# 编队网格显示的是**选中那一队**的成员，不是"全部出战成员"。
	var teams: Array = projection.get("teams", [])
	var row: Dictionary = teams[host.selected_team] if host.selected_team < teams.size() else {}
	var deployed: Array = row.get("ids", projection.get("party", []))
	var limit  := int(row.get("cap", projection.get("party_limit", deployed.size())))
	if host.roster_pill_button is ArtifactBtn:
		var roster := host.roster_pill_button as ArtifactBtn
		var caption := GameText.battle_ui("expedition_formation_presenter.build_team_picker.roster_pack")
		if deployed.size() < limit:
			caption = GameText.interface("beginner_guide.slots") % [deployed.size(), limit]
		roster.action_caption = caption
		roster.accessibility_name = caption
		roster.queue_redraw()
	var cost  := int(row.get("cost", projection.get("party_cost", 0)))
	var budget  := int(row.get("budget", projection.get("party_budget", 0)))
	var locked  := bool(row.get("locked", false))
	var other_busy  := {}
	for t in teams.size():
		if t == host.selected_team:
			continue
		var label  := str(teams[t].get("label", Glossary.team_name(t)))
		for mid in teams[t].get("ids", []):
			other_busy[str(mid)] = label
	var owned: Array = []
	for id in projection.get("members", {}):
		var data: Dictionary = projection.members[id]
		if not data.get("owned", false): continue
		var hero: Dictionary = data.hero
		owned.append({"id": id, "name": hero.name, "job": hero.job,
			"visual": str(hero.get("visual_id", "")), "level": int(data.member.get("level", 1)),
			"busy": str(other_busy.get(str(id), ""))})
	var entries: Array = []
	for id in deployed:
		var data: Dictionary = projection.get("members", {}).get(id, {})
		if data.is_empty():
			continue
		var hero: Dictionary = data.hero
		entries.append({"id": id, "name": hero.name, "job": hero.job,
			"visual": str(hero.get("visual_id", "")), "level": int(data.member.get("level", 1))})
	var signature  := JSON.stringify([owned, entries, limit, cost, budget, host.selected_team, locked])
	if signature == host._party_signature: return
	host._party_signature = signature
	if host._departing and host.party_entries != entries: host._cancel_departure()
	host.party_entries = entries
	if locked:
		host.close_formation()
	host.formation.present(owned, deployed)
	host.formation.set_budget(cost, budget)
	while host.party_cards.size() > limit:
		host.party_cards.pop_back().free()
	while host.party_cards.size() < limit:
		var card  := DeploymentCard.new()
		card.toggle_mode = false
		card.set_meta("ui_allow_caption_trim", true)
		var slot  = host.party_cards.size()
		card.slot_index = slot
		card.slot_role = SLOT_ROLES[slot] if slot < SLOT_ROLES.size() else GameText.battle_ui("expedition_formation_presenter.present_party.card_slot_role")
		card.pressed.connect(host._slot_pressed.bind(slot))
		card.right_clicked.connect(func(id): host.party_remove_requested.emit(id))
		card.drag_removed.connect(func(id):
			host.sound_requested.emit("wood", -16.0)
			host.party_remove_requested.emit(id))
		card.shelf = host.formation
		card.member_dropped.connect(func(id): host.party_slot_requested.emit(id, slot))
		host.party_grid.add_child(card)
		host.party_cards.append(card)
		card.set_motion_enabled(host._motion_enabled)
	for i in limit:
		var card = host.party_cards[i]
		var entry: Dictionary = entries[i] if i < entries.size() else {}
		card.slot_index = i
		card.slot_role = SLOT_ROLES[i] if i < SLOT_ROLES.size() else GameText.battle_ui("expedition_formation_presenter.present_party.card_slot_role")
		card.member_id = str(entry.get("id", ""))
		card.set_cover("")
		UI.set_copy(card.caption, str(entry.get("name", "＋")))
		UI.set_copy(card.status, "")
		if not entry.is_empty():
			card.set_cover(entry.visual)
			UI.set_copy(card.status, CopyFormat.level(int(entry.level)))
		card._arrange()
	UI.set_copy(host.party_count, "%d / %d%s" % [entries.size(), limit, GameText.battle_ui("expedition_formation_presenter.present_party.host_party_count_text") if locked else ""])
	host.party_empty.visible = entries.is_empty()
	host.party_grid.visible = limit > 0
	host.team_button.disabled = locked
	_refresh_team_icons(host)
	host._arrange()
	host._refresh_buttons()
