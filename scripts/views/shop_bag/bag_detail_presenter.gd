class_name BagDetailPresenter
extends RefCounted
## Detail-folio, contextual controls, keepsake silk rack & quick-sell presenter for BagPage.
## Receives host BagPage by method parameter (zero reverse references, zero scripts/models/ preloads).

const TradeQuantity = preload("res://scripts/views/shared/widgets/transaction_quantity.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const ForgeButtons = preload("res://scripts/views/forge/forge_craft_buttons.gd")
const BagDeskChrome = preload("res://scripts/views/shop_bag/bag_desk_chrome.gd")


static func rebuild_detail(host: Control) -> void:
	for child in host.washi_body.get_children():
		host.washi_body.remove_child(child)
		child.queue_free()
	for child in host.washi_back.get_children():
		host.washi_back.remove_child(child)
		child.queue_free()
	for child in host.batch_bar.get_children():
		host.batch_bar.remove_child(child)
		child.queue_free()
	host.batch_bar.visible = false
	host._drag_drop_targets.clear()
	host._primary_cb = Callable()
	host.quick_sell_btn.visible = false
	host.context_pass_btn.visible = false
	if host.lock_item_btn != null:
		host.lock_item_btn.visible = false
	if host.codex_jump_btn != null:
		host.codex_jump_btn.visible = false

	var slot: Dictionary = host._find_selected()
	if slot.is_empty():
		host.appraisal_mat.set_artifact(null, "common", "", "", GameText.shop_bag_ui("bag_page.build_ui.detail_title_text"), GameText.shop_bag_ui("bag_page.rebuild_detail.detail_meta_text"), false)
		host.flip_slip.has_back_content = false
		host.flip_slip.reset_to_front()
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(l, GameText.shop_bag_ui("bag_page.rebuild_detail.l_text"))
		l.add_theme_constant_override("line_spacing", 4)
		Typography.apply(l, &"body", 12)
		UI.set_ink(l, UI.MUTED)
		host.washi_body.add_child(l)
		host._set_seal(GameText.shop_bag_ui("bag_page.desk.shop_bell_tag"), true, func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("daily"), "cedar")
		return

	var rar := String(slot.get("rarity", "common"))
	var qty := int(slot.get("qty", 0))
	var kind := String(slot.get("kind", ""))
	if host.codex_jump_btn != null:
		host.codex_jump_btn.visible = kind in ["item", "material", "oil", "inscription"]
	if host.lock_item_btn != null and kind in ["item", "fish"] and qty > 0:
		var is_lk := bool(slot.get("locked", false))
		host.lock_item_btn.visible = true
		host.lock_item_btn.is_locked = is_lk
		UI.set_copy(host.lock_item_btn, GameText.shop_bag_ui("bag_page.rebuild_detail.lock_item_btn_text") if is_lk else GameText.shop_bag_ui("bag_page.build_ui.lock_item_btn_text"))

	var cat_label := String(GameCatalogView.BAG_CATEGORY_LABELS.get(String(slot.get("category", "")), GameText.shop_bag_ui("bag_page.rebuild_detail.cat_label")))
	var stage_badge := (GameText.shop_bag_ui("bag_page.rebuild_detail.stage_badge") if bool(slot.get("equipped", false)) else GameText.shop_bag_ui("bag_page.rebuild_detail.stage_badge_2")) if kind == "keepsake" else (GameText.shop_bag_ui("bag_page.rebuild_detail_4") % ResourceText.compact_amount(qty))
	var mat_interactive := (kind == "item" and String(slot.get("use_target", "")) not in ["member", "neighbor"]) or kind == "keepsake"
	host.appraisal_mat.set_artifact(
		UIIcons.texture_at(ItemIcons.id_for(String(slot.get("icon_id", "coin"))), 68),
		rar,
		GameText.shop_bag_ui("bag_page.rebuild_detail_5") if kind == "keepsake" else ItemIcons.rarity_label(rar),
		stage_badge,
		String(slot.name),
		cat_label,
		mat_interactive,
		GameText.shop_bag_ui("bag_page.desk.mat_drop_hint") if mat_interactive else ""
	)

	var item_id := String(slot.get("id", ""))
	var desc := CopyCatalog.item_desc_for_rich_text(item_id, String(slot.get("desc", "")))
	if desc.contains("[[icon:"):
		var rich_desc := ResourceText.new()
		rich_desc.role = &"body"
		rich_desc.add_theme_color_override("default_color", UI.INK)
		host.washi_body.add_child(rich_desc)
		rich_desc.add_theme_font_size_override("normal_font_size", 12)
		rich_desc.set_description(desc)
	else:
		var desc_l := Label.new()
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(desc_l, desc)
		desc_l.add_theme_constant_override("line_spacing", 5)
		Typography.apply(desc_l, &"body", 12)
		UI.set_ink(desc_l, UI.INK)
		host.washi_body.add_child(desc_l)

	var front_status := front_status_line(host, slot)
	if not front_status.is_empty():
		host.washi_body.add_child(host._rule())
		if front_status.contains("[[icon:") or Typography.has_levels(front_status):
			host.washi_body.add_child(ResourceText.description_label(front_status, Color("7a4c1d")))
		else:
			var sl := Label.new()
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.set_copy(sl, front_status)
			sl.add_theme_constant_override("line_spacing", 4)
			Typography.apply(sl, &"caption", 11)
			UI.set_ink(sl, Color("7a4c1d"))
			host.washi_body.add_child(sl)
	if String(slot.get("category", "")) in ["curios", "trinkets"]:
		BagDeskChrome.append_curio_set_front_strip(host.washi_body, host._curio_set_entries_for(item_id), GameText.shop_bag_ui("bag_page.curio_set.front_label"))

	host._append_provenance_rows(slot)
	var effect_text := String(slot.get("effect_text", ""))
	if not effect_text.is_empty():
		host._add_ledger_kv(host.washi_back, GameText.shop_bag_ui("bag_page.ledger.effect"), effect_text)
	host.flip_slip.has_back_content = host.washi_back.get_child_count() > 0
	host.flip_slip.queue_redraw()

	if kind == "item":
		build_item_controls(host, slot)
	elif kind == "keepsake":
		build_keepsake_controls(host, slot)
	elif kind == "material":
		host._build_material_controls(slot)
	elif kind == "inscription":
		build_inscription_controls(host, slot)
	elif kind == "oil":
		build_oil_controls(host, slot)
	elif kind == "fish":
		host._build_fish_controls(slot)

	var can_direct: bool = mat_interactive and host._primary_cb.is_valid() and not host.primary_seal_btn.disabled
	host.appraisal_mat.can_activate = can_direct
	host.appraisal_mat.hover_action_hint = host.primary_seal_btn.text if can_direct else ""
	host.appraisal_mat.queue_redraw()
	update_quick_sell(host, slot)
	host._update_clear_dups_btn()


static func front_status_line(host: Control, slot: Dictionary) -> String:
	var kind := String(slot.get("kind", ""))
	var cat := String(slot.get("category", ""))
	var camp_raw: Variant = host._snapshot.get("camp", 1)
	var camp_lv := maxi(1, int((camp_raw as Dictionary).get("level", 1)) if camp_raw is Dictionary else int(camp_raw))
	var use_kind := String(slot.get("use_kind", ""))
	if kind == "keepsake":
		var is_eq := bool(slot.get("equipped", false))
		return "%s（%s）" % [String(slot.get("equip_text", "")), GameText.shop_bag_ui("bag_page.append_provenance_rows_3") if is_eq else GameText.shop_bag_ui("bag_page.append_provenance_rows_4")]
	if kind == "inscription":
		var eff := String(slot.get("effect_text", ""))
		var own_name := String(slot.get("owner_name", ""))
		return CopyFormat.meta(eff, (GameText.shop_bag_ui("bag_page.append_provenance_rows_35") % own_name) if not own_name.is_empty() else GameText.shop_bag_ui("bag_page.append_provenance_rows_36"))
	if kind == "oil":
		return String(slot.get("effect_text", ""))
	if use_kind == "camp_harvest":
		var est_g := GameCatalogView.camp_gold(camp_lv) * 30
		var est_w := GameCatalogView.camp_wood(camp_lv) * 30
		return GameText.shop_bag_ui("bag_page.append_provenance_rows_10", true) % [ResourceText.compact_amount(est_g), ResourceText.compact_amount(est_w)]
	if use_kind == "open_wood":
		return GameText.shop_bag_ui("bag_page.append_provenance_rows_12", true) % GameCatalogView.bag_wood_bundle_amount(camp_lv)
	if use_kind == "charm_fortune":
		var fw := int((host._bag.get("charms", {}) as Dictionary).get("fortune_wins", 0))
		return (GameText.shop_bag_ui("bag_page.append_provenance_rows_14") % fw) if fw > 0 else ""
	if use_kind == "charm_edict":
		var ew := int((host._bag.get("charms", {}) as Dictionary).get("edict_wins", 0))
		return (GameText.shop_bag_ui("bag_page.append_provenance_rows_17") % ew) if ew > 0 else ""
	if use_kind == "weather_pray":
		var wp: Dictionary = host._weather_pray_preview()
		return GameText.shop_bag_ui("bag_page.append_provenance_rows_25") % [String(wp.label), String(wp.yield_text)]
	if use_kind == "recruit_lobby":
		var open_n := (host._snapshot.get("lobby", []) as Array).size()
		return (GameText.shop_bag_ui("bag_page.append_provenance_rows_27") % open_n) if open_n > 0 else GameText.shop_bag_ui("bag_page.append_provenance_rows_28")
	if cat == "curios" or cat == "trinkets":
		var dfx := String(slot.get("display_effect_text", ""))
		if not dfx.is_empty():
			var d_state := GameText.shop_bag_ui("bag_page.append_provenance_rows.d_state") if bool(slot.get("displayed", false)) else GameText.shop_bag_ui("bag_page.append_provenance_rows.d_state_2")
			return "%s（%s）" % [dfx, d_state]
		if cat == "trinkets":
			var fname := String(slot.get("festival_name", ""))
			if not fname.is_empty():
				return GameText.shop_bag_ui("bag_page.trinket.front_festival_fmt") % fname
			var gname := String(slot.get("giver_name", ""))
			if not gname.is_empty():
				return GameText.shop_bag_ui("bag_page.trinket.front_giver_fmt") % gname
	return ""


static func build_item_controls(host: Control, slot: Dictionary) -> void:
	var iid := String(slot.id)
	var qty := int(slot.qty)
	var use_kind := String(slot.get("use_kind", ""))
	var target := String(slot.get("use_target", ""))
	var use_blocked := String(slot.get("use_blocked", ""))

	if target == "batch" and use_kind != "weather_pray":
		host._mount_bamboo_batch_tallies(qty)
		var eff_b := clampi(host._use_batch, 1, qty)
		host._set_seal(CopyFormat.meta(String(slot.use_label), "×%d" % eff_b) if eff_b > 1 else String(slot.use_label), true, func():
			host._play_item_ritual(use_kind)
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_2"))
			host.bag_action_requested.emit("bag_use", "%s@%d" % [iid, eff_b]))

	elif use_kind == "weather_pray":
		host._mount_bamboo_batch_tallies(qty)
		var eff_b := clampi(host._use_batch, 1, qty)
		host._set_seal(GameText.shop_bag_ui("bag_page.build_item_controls_3") % eff_b, true, func():
			host._play_item_ritual("weather_pray")
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_5"))
			host.bag_action_requested.emit("bag_use", "%s@%s:%d" % [iid, host._live_weather_cat, eff_b]))

	elif use_kind == "recruit_lobby":
		var can_r := use_blocked.is_empty()
		host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.pass_visitors"), func():
			host.sound_requested.emit("paper")
			host.camp_lobby_requested.emit())
		host._set_seal(GameText.shop_bag_ui("bag_page.build_item_controls_10") if can_r else GameText.shop_bag_ui("bag_page.build_item_controls_11"), can_r, func():
			host._play_item_ritual("recruit_lobby")
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_13"))
			host.bag_action_requested.emit("bag_use", iid))

	elif use_kind in ["camp_harvest", "charm_fortune", "charm_edict", "seasonal_brew", "seasonal_hearth", "weather_hearth", "weather_stargaze", "weather_talisman"]:
		var can_use := use_blocked.is_empty()
		var seal_lbl := String(slot.use_label) if can_use else GameText.shop_bag_ui("bag_page.desk.seal_full_short")
		host._set_seal(seal_lbl, can_use, func():
			host._play_item_ritual(use_kind)
			host.stamp_fx.trigger(GameText.shop_bag_ui("shop_page.fill_daily_stall_2"))
			host.bag_action_requested.emit("bag_use", iid))

	elif target == "member":
		var targets: Array = host._bag.get("targets", [])
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		var valid_sel := false
		for t_raw in targets:
			if String((t_raw as Dictionary).id) == host._selected_hero_id:
				valid_sel = true
		if not valid_sel and not targets.is_empty():
			host._selected_hero_id = String((targets[0] as Dictionary).id)

		var sel_locked := false
		for t_raw in targets:
			var t: Dictionary = t_raw
			var tid := String(t.id)
			var is_sel: bool = (tid == String(host._selected_hero_id))
			var t_locked := bool(t.get("locked", false))
			if is_sel:
				sel_locked = t_locked
			var slip := Button.new()
			UI.set_copy(slip, "%s%s" % [String(t.name), GameText.shop_bag_ui("bag_page.build_item_controls.slip_text") if t_locked else ""])
			slip.disabled = t_locked
			ForgeButtons.style_hero_slip(slip, is_sel, t_locked)
			slip.pressed.connect(func():
				host._selected_hero_id = tid
				host.sound_requested.emit("abacus_clack")
				host._rebuild_detail())
			if not t_locked:
				host._drag_drop_targets.append({"node": slip, "callback": func():
					host._play_item_ritual("reroll")
					host.stamp_fx.trigger(GameText.shop_bag_ui("shop_page.fill_daily_stall_2"))
					host.bag_action_requested.emit("bag_use", "%s@%s" % [iid, tid])})
			flow.add_child(slip)
		host.washi_body.add_child(flow)

		var ok: bool = (not String(host._selected_hero_id).is_empty()) and (not sel_locked)
		host._set_seal(GameText.shop_bag_ui("bag_page.build_item_controls_19"), ok, func():
			host._play_item_ritual("reroll")
			host.stamp_fx.trigger(GameText.shop_bag_ui("shop_page.fill_daily_stall_2"))
			host.bag_action_requested.emit("bag_use", "%s@%s" % [iid, host._selected_hero_id]))

	elif target == "neighbor":
		var npcs_dict: Dictionary = host._snapshot.get("camp_npcs", {})
		var unlocked: Array[Dictionary] = []
		var spouse_id := ""
		var spouse_name := ""
		var by_id := {}
		for n_raw in npcs_dict.get("items", []):
			var nd: Dictionary = n_raw
			if bool(nd.get("unlocked", false)):
				unlocked.append(nd)
				by_id[String(nd.id)] = nd
			if bool(nd.get("is_spouse", false)):
				spouse_id = String(nd.id)
				spouse_name = String(nd.name)
		var is_propose := (use_kind == "propose_npc")
		var res := BagDeskChrome.build_neighbor_slips(host.washi_body, unlocked, {
			"slot": slot,
			"active_occasion": GameCatalogView.npc_active_festival_id({}, host._snapshot),
			"spouse_id": spouse_id, "spouse_name": spouse_name,
			"selected_npc_id": host._selected_npc_id, "expanded": host._neighbors_expanded,
			"art_gain": int(slot.get("artisan_bond_gain", 0)),
			"artisan_fn": func(nid: String) -> bool: return GameCatalogView.bag_is_artisan_npc(nid),
			"romance_fn": func(nid: String) -> bool: return bool((by_id.get(nid, {}) as Dictionary).get("romanceable", false)),
			"can_marry_fn": func(nid: String) -> bool: return bool((by_id.get(nid, {}) as Dictionary).get("can_marry", false)),
			"on_select": func(nid: String):
				host._selected_npc_id = nid
				host.sound_requested.emit("silk_rustle")
				host._rebuild_detail(),
			"on_drop_npc": func(nid: String):
				host._play_item_ritual("gift_npc")
				host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.propose.stamp") if is_propose else GameText.shop_bag_ui("bag_page.build_item_controls_21"))
				host.bag_action_requested.emit("bag_use", "%s@%s" % [iid, nid]),
			"on_toggle_expand": func():
				host._neighbors_expanded = not host._neighbors_expanded
				host.sound_requested.emit("paper")
				host._rebuild_detail(),
		})
		host._selected_npc_id = String(res.selected_npc_id)
		host._drag_drop_targets.append_array(res.drag_targets)
		var sel_npc_name := String(res.selected_npc_name)
		var ok: bool = (not String(host._selected_npc_id).is_empty()) and bool(res.selected_ready)
		var seal_txt := (GameText.shop_bag_ui("bag_page.propose.seal_short") % sel_npc_name if ok else String(slot.use_label)) if is_propose else (GameText.shop_bag_ui("bag_page.build_item_controls_20") % sel_npc_name)
		host._set_seal(seal_txt, ok, func():
			host._play_item_ritual("gift_npc")
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.propose.stamp") if is_propose else GameText.shop_bag_ui("bag_page.build_item_controls_21"))
			host.bag_action_requested.emit("bag_use", "%s@%s" % [iid, host._selected_npc_id]))
		if bool(slot.get("can_display", false)):
			var is_disp := bool(slot.get("displayed", false))
			var disp_ids: Array = host._bag.get("displayed_curios", [])
			var max_disp := int(host._bag.get("curio_max_displayed", 3))
			if is_disp:
				host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.seal_remove_short"), func():
					host.sound_requested.emit("wood")
					host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_24"))
					host.bag_action_requested.emit("bag_display_curio", iid))
			elif disp_ids.size() < max_disp:
				host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.seal_display_short"), func():
					host.sound_requested.emit("porcelain_tap")
					host.ritual_fx.play_ritual("curio", host._to_local(host.appraisal_mat.artifact_center_global()))
					host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_28"))
					host.bag_action_requested.emit("bag_display_curio", iid))

	elif use_kind == "prepare_feast":
		var hint := Label.new()
		hint.theme_type_variation = &"WashiCaptionMuted"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(hint, GameText.interface("expedition_supplies.bag_supply_hint"))
		Typography.apply(hint, &"caption", 12)
		host.washi_body.add_child(hint)
		host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.pass_shop_sell"), func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("sell"))
		host._set_seal(GameText.interface("expedition_supplies.bag_go_expedition"), true, func():
			host.sound_requested.emit("wood")
			host.expedition_requested.emit(), "cedar")

	elif use_kind == "order_shop_stock":
		var hint := Label.new()
		hint.theme_type_variation = &"WashiCaptionMuted"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(hint, GameText.interface("expedition_supplies.bag_order_hint"))
		Typography.apply(hint, &"caption", 12)
		host.washi_body.add_child(hint)
		host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.pass_shop_sell"), func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("sell"))
		host._set_seal(GameText.interface("expedition_supplies.bag_go_shop"), true, func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("daily"), "gold")

	elif String(slot.get("category", "")) == "spoils":
		var src_str := String(slot.get("codex_source", "")).strip_edges()
		if not src_str.is_empty():
			var src_lbl := Label.new()
			src_lbl.theme_type_variation = &"WashiCaptionMuted"
			src_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.set_copy(src_lbl, CopyFormat.meta(GameText.shop_bag_ui("bag_page.append_provenance_rows_8"), src_str))
			Typography.apply(src_lbl, &"caption", 12)
			host.washi_body.add_child(src_lbl)
		host._set_seal(GameText.shop_bag_ui("bag_page.desk.pass_shop_sell"), true, func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("sell"), "gold")

	else:
		var is_disp := bool(slot.get("displayed", false))
		var disp_ids: Array = host._bag.get("displayed_curios", [])
		var max_disp := int(host._bag.get("curio_max_displayed", 3))
		host._set_context_pass(GameText.shop_bag_ui("bag_page.desk.pass_shop_sell"), func():
			host.shop_bell_btn.ring()
			host.sound_requested.emit("lucky_bell")
			host.shop_requested.emit("sell"))
		if is_disp:
			host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_remove_short"), true, func():
				host.sound_requested.emit("wood")
				host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_24"))
				host.bag_action_requested.emit("bag_display_curio", iid), "cedar")
		elif disp_ids.size() < max_disp:
			host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_display_short"), true, func():
				host.sound_requested.emit("porcelain_tap")
				host.ritual_fx.play_ritual("curio", host._to_local(host.appraisal_mat.artifact_center_global()))
				host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_28"))
				host.bag_action_requested.emit("bag_display_curio", iid), "gold")
		else:
			host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_full_short"), false, Callable(), "cedar")


static func refresh_keepsake_equip_bar(host: Control) -> void:
	if host.keepsake_equip_bar == null:
		return
	var show_bar: bool = (String(host.active_category) == "keepsakes") or (bool(host._dragging) and String(host._drag_slot.get("kind", "")) == "keepsake")
	host.keepsake_equip_bar.visible = show_bar
	if not show_bar:
		return
	var eq_ids: Array = host._bag.get("equipped_keepsakes", [])
	var max_eq := int(host._bag.get("keepsake_max_equipped", 3))
	var ks_cnt := int(host._bag.get("keepsake_count", 0))
	var ks_tot := int(host._bag.get("keepsake_total", 36))
	host.keepsake_equip_bar.max_slots = max_eq
	host.keepsake_equip_bar.count_text = GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar.keepsake_count_lbl_text") % [eq_ids.size(), max_eq, ks_cnt, ks_tot]
	var stage_entries: Array[Dictionary] = []
	for kid_raw in eq_ids:
		var kid := String(kid_raw)
		var ks := GameCatalogView.keepsake_of_id(kid)
		stage_entries.append({
			"id": kid,
			"name": String(ks.get("name", kid)),
			"icon_tex": UIIcons.texture_at(ItemIcons.id_for(kid), 48),
		})
	host.keepsake_equip_bar.entries = stage_entries
	var cur_sel: Dictionary = host._find_selected()
	host.keepsake_equip_bar.selected_keepsake_id = String(cur_sel.get("id", "")) if (not cur_sel.is_empty() and String(cur_sel.get("kind", "")) == "keepsake") else ""
	host.keepsake_equip_bar.can_equip_selected = (not cur_sel.is_empty()) and String(cur_sel.get("kind", "")) == "keepsake" and not bool(cur_sel.get("equipped", false)) and eq_ids.size() < max_eq
	host.keepsake_equip_bar.set_drop_highlight(host._dragging and String(host._drag_slot.get("kind", "")) == "keepsake")
	host.keepsake_equip_bar.apply_desk_env(host._desk_env_dict())
	if host.keepsake_bonus_lbl != null:
		var bonus_tags: Array = host._bag.get("keepsake_bonus_summary", [])
		if bonus_tags.is_empty():
			host.keepsake_bonus_lbl.visible = false
			UI.set_copy(host.keepsake_bonus_lbl, "")
		else:
			host.keepsake_bonus_lbl.visible = true
			var preview_tags: Array[String] = []
			for idx in range(mini(3, bonus_tags.size())):
				preview_tags.append(String(bonus_tags[idx]))
			var suffix := (GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar.suffix") % bonus_tags.size()) if bonus_tags.size() > 3 else ""
			UI.set_copy(host.keepsake_bonus_lbl, GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar.keepsake_bonus_lbl_text") % [CopyFormat.join_meta(preview_tags), suffix])
	host.keepsake_equip_bar.queue_redraw()


static func build_keepsake_controls(host: Control, slot: Dictionary) -> void:
	var kid := String(slot.id)
	var nid := String(slot.get("npc_id", ""))
	var npc_name := String(slot.get("npc_name", GameText.shop_bag_ui("bag_page.build_keepsake_controls.npc_name")))
	var is_eq := bool(slot.get("equipped", false))
	var eq_ids: Array = host._bag.get("equipped_keepsakes", [])
	var max_eq := int(host._bag.get("keepsake_max_equipped", 3))

	if not nid.is_empty():
		var visit_row := HBoxContainer.new()
		UI.set_spacing(visit_row, 8)
		var visit_btn := Button.new()
		visit_btn.name = "VisitKeepsakeFriendBtn"
		UI.set_copy(visit_btn, GameText.shop_bag_ui("bag_page.build_keepsake_controls.visit_btn_text") % npc_name)
		visit_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		BagDeskChrome.style_parchment_pass(visit_btn)
		visit_btn.pressed.connect(func():
			host.sound_requested.emit("paper")
			host.neighbor_visit_requested.emit(nid))
		visit_row.add_child(visit_btn)
		host.washi_body.add_child(visit_row)

	if is_eq:
		host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_unequip_short"), true, func():
			host.sound_requested.emit("silk_rustle")
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar"))
			host.bag_action_requested.emit("bag_equip_keepsake", kid), "cedar")
	elif eq_ids.size() < max_eq:
		host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_equip_short"), true, func():
			host.sound_requested.emit("silk_rustle")
			host.ritual_fx.play_ritual("keepsake", host._to_local(host.appraisal_mat.artifact_center_global()))
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_keepsake_controls_3"))
			host.bag_action_requested.emit("bag_equip_keepsake", kid), "vermilion")
	else:
		host._set_seal(GameText.shop_bag_ui("bag_page.desk.seal_full_short"), false, Callable(), "cedar")


static func build_inscription_controls(host: Control, slot: Dictionary) -> void:
	var uid := int(slot.uid)
	var cur_owner := String(slot.get("owner", ""))
	var owner_locked := bool(slot.get("owner_locked", false))

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for t_raw in host._bag.get("targets", []):
		var t: Dictionary = t_raw
		var tid := String(t.id)
		var is_mine := (tid == cur_owner)
		var t_locked := bool(t.get("locked", false))
		var slip := Button.new()
		UI.set_copy(slip, "%s%s" % [String(t.name), GameText.shop_bag_ui("bag_page.build_inscription_controls.slip_text") if is_mine else (GameText.shop_bag_ui("bag_page.build_item_controls.slip_text") if t_locked else "")])
		slip.disabled = t_locked or (owner_locked and not is_mine)
		ForgeButtons.style_hero_slip(slip, is_mine, slip.disabled)
		var eq_cb := func():
			if is_mine:
				host.sound_requested.emit("wood")
				host.bag_action_requested.emit("forge_equip_inscription", "%d@" % uid)
			else:
				host.sound_requested.emit("blade_ring")
				host.ritual_fx.play_ritual("temper", host._to_local(host.appraisal_mat.artifact_center_global()))
				host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_keepsake_controls_3"))
				host.bag_action_requested.emit("forge_equip_inscription", "%d@%s" % [uid, tid])
		slip.pressed.connect(eq_cb)
		if not slip.disabled:
			host._drag_drop_targets.append({"node": slip, "callback": eq_cb})
		flow.add_child(slip)
	if flow.get_child_count() > 0:
		host.washi_body.add_child(flow)
	else:
		flow.free()

	host._set_seal(GameText.shop_bag_ui("bag_page.desk.pass_forge"), true, func():
		host.sound_requested.emit("paper")
		host.forge_requested.emit("inscriptions"), "cedar")


static func build_oil_controls(host: Control, slot: Dictionary) -> void:
	var oid := String(slot.id)
	var team_row := HBoxContainer.new()
	UI.set_spacing(team_row, 8)
	var team_oils: Array = host._bag.get("team_oils", [])
	for t in GameCatalogView.EXPEDITION_TEAMS:
		var to: Dictionary = team_oils[t] if t < team_oils.size() else {}
		var active_name := String(to.get("name", ""))
		var charges := int(to.get("charges", 0))
		var has_oil := (not active_name.is_empty()) and charges > 0

		var tbtn := Button.new()
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.custom_minimum_size = Vector2(0, 44)
		tbtn.disabled = true
		ForgeButtons.style_team_banner_tile(tbtn, t, has_oil)
		var tidx := t
		var apply_cb := func():
			host.sound_requested.emit("oil_brew")
			host.ritual_fx.play_ritual("sparkle", host._to_local(host.appraisal_mat.artifact_center_global()))
			host.stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_oil_controls"))
			host.bag_action_requested.emit("forge_apply_oil", "%s@%d" % [oid, tidx])
		tbtn.pressed.connect(apply_cb)
		if not tbtn.disabled:
			host._drag_drop_targets.append({"node": tbtn, "callback": apply_cb})

		var tr := HBoxContainer.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 8
		tr.offset_right = -8
		tr.offset_top = 4
		tr.offset_bottom = -4
		UI.set_spacing(tr, 6)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tbtn.add_child(tr)
		tr.add_child(UI.texture_rect(UIIcons.team_banner(t, 20), 20))

		var tc := VBoxContainer.new()
		UI.set_spacing(tc, 1)
		tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var th := Label.new()
		UI.set_copy(th, String(to.get("label", Glossary.team_name(t))))
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Typography.apply(th, &"heading", 11)
		UI.set_ink(th, UI.INK)
		tc.add_child(th)
		var ts := Label.new()
		UI.set_copy(ts, (GameText.shop_bag_ui("bag_page.build_oil_controls.ts_text") % [active_name.left(2), charges]) if has_oil else GameText.shop_bag_ui("bag_page.build_oil_controls.ts_text_2"))
		ts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Typography.apply(ts, &"caption", 11)
		UI.set_ink(ts, UI.GREEN if has_oil else UI.MUTED)
		tc.add_child(ts)
		tr.add_child(tc)
		team_row.add_child(tbtn)
	host.washi_body.add_child(team_row)

	host._set_seal(GameText.shop_bag_ui("bag_page.desk.pass_forge"), true, func():
		host.sound_requested.emit("paper")
		host.forge_requested.emit("oils"), "cedar")


static func quick_sell_quantity(host: Control, slot: Dictionary) -> int:
	if not bool(slot.get("sellable", false)) or int(slot.get("sell_unit", 0)) <= 0:
		return 0
	var kind := String(slot.get("kind", ""))
	var limit := int(slot.get("sell_max_qty", slot.get("qty", 0)))
	var editor := host.get_meta(&"sale_quantity") as TradeQuantity if host.has_meta(&"sale_quantity") else null
	var requested := mini(limit, 5) if kind == "material" else 1
	if editor != null and String(editor.get_meta(&"item_key", "")) == String(slot.get("key", "")):
		requested = editor.quantity()
	return requested if requested > 0 and requested <= limit else 0


static func _sale_editor(host: Control, slot: Dictionary) -> void:
	var editor := host.get_meta(&"sale_quantity") as TradeQuantity if host.has_meta(&"sale_quantity") else null
	if editor == null:
		editor = TradeQuantity.new()
		editor.name = "BagSaleQuantity"
		host.quick_sell_btn.get_parent().get_parent().add_child(editor)
		host.set_meta(&"sale_quantity", editor)
		editor.quantity_changed.connect(func(_quantity: int): update_quick_sell(host, host._find_selected()))
	var kind := String(slot.get("kind", ""))
	var key := String(slot.get("key", ""))
	if String(editor.get_meta(&"item_key", "")) != key:
		editor.set_meta(&"item_key", key)
		editor.set_quantity(mini(int(slot.get("qty", 1)), 5) if kind == "material" else 1)
	editor.visible = bool(slot.get("sellable", false)) and kind in ["item", "material", "fish"]


static func update_quick_sell(host: Control, slot: Dictionary) -> void:
	_sale_editor(host, slot)
	var qty: int = host._quick_sell_quantity(slot)
	var unit := int(slot.get("sell_unit", 0))
	if host._sell_armed_key == String(slot.key) and (host._sell_armed_qty != qty or host._sell_armed_unit != unit):
		host._sell_armed_key = ""
	host.quick_sell_btn.visible = qty > 0
	if not host.quick_sell_btn.visible:
		return
	var is_armed: bool = (host._sell_armed_key == String(slot.key))
	host.quick_sell_btn.armed = is_armed
	if is_armed:
		host.quick_sell_btn.icon = null
		host.quick_sell_btn.unit_total_text = ""
		UI.set_copy(host.quick_sell_btn, GameText.shop_bag_ui("bag_page.quick_sell.confirm") % qty)
	else:
		var caption := GameText.shop_bag_ui("bag_page.quick_sell.action") % qty
		var amt_str := "+%d" % (qty * unit)
		host.quick_sell_btn.unit_total_text = amt_str
		UI.set_copy(host.quick_sell_btn, CopyFormat.meta(caption, amt_str))
		UI.button_icon(host.quick_sell_btn, UI.resource_symbol("gold"), 12, &"dark")
	host.quick_sell_btn.queue_redraw()


static func on_quick_sell_pressed(host: Control) -> void:
	var slot: Dictionary = host._find_selected()
	var qty: int = host._quick_sell_quantity(slot)
	if qty <= 0:
		return
	var skey := String(slot.key)
	if host._sell_armed_key == skey and host._sell_armed_qty == qty and host._sell_armed_unit == int(slot.sell_unit):
		host._sell_armed_key = ""
		host._sell_timer = 0.0
		host._sync_motion_process()
		host.sound_requested.emit("coin_spill")
		host.quick_sell_btn.trigger_bounce()
		var tex := UIIcons.texture_at(ItemIcons.id_for(String(slot.get("icon_id", "coin"))), 48)
		if host.ritual_fx != null and host.appraisal_mat != null:
			host.ritual_fx.play_ritual(
				"pouch_drop",
				host._to_local(host.appraisal_mat.artifact_center_global()),
				host._to_local(host.quick_sell_btn.global_position + Vector2(28.0, 26.0)),
				tex
			)
		host.stamp_fx.trigger(GameText.shop_bag_ui("shop_page.fill_sell_counter_7"))
		var kind := String(slot.kind)
		if kind == "item":
			host.bag_action_requested.emit("shop_sell_item", "%s@%d" % [String(slot.id), qty])
		elif kind == "material":
			host.bag_action_requested.emit("shop_sell_material", "%s@%d" % [String(slot.id), qty])
		elif kind == "inscription":
			host.bag_action_requested.emit("shop_sell_inscription", str(int(slot.uid)))
		elif kind == "fish":
			host.bag_action_requested.emit("forage_sell_fish", "%s@%d" % [String(slot.id), qty])
	else:
		host._sell_armed_key = skey
		host._sell_armed_qty = qty
		host._sell_armed_unit = int(slot.sell_unit)
		host._sell_timer = 3.2
		host._sync_motion_process()
		host.quick_sell_btn.trigger_bounce()
		host.sound_requested.emit("pouch_cinch")
		host._rebuild_detail()
