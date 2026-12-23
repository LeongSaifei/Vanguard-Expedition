class_name BagDeskChrome
extends RefCounted
## 行囊俯视旅人案几专属拟物器物与仪式动效组件库（1120 × 700，零外描边、近邻像素锐利、严格响应减动效）。
## 包含：
## - TravelerLampProp：右上角黄铜旅灯（呼吸灯火 + 点击挑亮/调暗灯芯三档彩蛋）
## - ChestDrawerTab：嵌入桐木百宝箱上缘的实木/染布隔层签（零顶栏感）
## - BrassLockClasp：鉴物绒垫右上角黄铜实体锁扣（机械锁钩开合动画）
## - AppraisalMatProp：案面织物鉴物绒垫（器物落座 + 接触影 + 直接点击触发仪式 + 拖拽落点呼应）
## - FlipWashiSlip：极简手抄折笺（正面 2~3 行 + 右下翘角轻点翻背看详注）
## - DrawstringPouchProp：案角拴绳钱囊（松口迎物 + 吊挂金币牌 + 二段收口确认寄售）
## - ShopBellProp：案角万屋黄铜小铃（摇晃响铃入铺）
## - BagDragGhost：物理拿起随鼠浮影（带高落差投影与微倾阻尼）
## - BagRitualFx：全屏轻量仪式粒子与光晕层（沙漏流砂、线香青烟、拆箱木屑、床之间金丝、入囊弧线）

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIMotion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const ForgeButtons = preload("res://scripts/views/forge/forge_craft_buttons.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")

const WALNUT_TEX: Texture2D = preload("res://assets/ui/textures/walnut_grain.png")


static func style_transparent_button(btn: Button) -> void:
	ShopCraftChrome.style_empty_button(btn)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_stylebox_override("focus", UI.focus_ring())
	var clear := Color(0.0, 0.0, 0.0, 0.0)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		btn.add_theme_color_override(k, clear)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_disabled_color"]:
		btn.add_theme_color_override(k, clear)


static func material_sound_for(slot: Dictionary) -> String:
	var kind := String(slot.get("kind", ""))
	var cat := String(slot.get("category", ""))
	var iid := String(slot.get("id", ""))
	if cat == "curios":
		return "porcelain_tap"
	if kind == "keepsake" or cat == "gifts":
		return "silk_rustle"
	if kind == "inscription":
		return "blade_ring"
	if kind == "oil":
		return "oil_brew"
	if iid in ["sandglass", "temper_sand", "dust", "ash", "amber"]:
		return "sand_pour"
	if iid == "weather_incense":
		return "incense_ignite"
	if iid in ["iron", "metal"]:
		return "ingot_clink"
	if iid == "hide":
		return "silk_rustle"
	return "wood"


static func make_curio_tag(text: String, bg: Color, fg: Color, pad_x := 6.0) -> Control:
	var p := PanelContainer.new()
	UI.set_panel_style(p, UI.make_box(bg, Color.TRANSPARENT, 3, 0, pad_x, 1.0))
	var l := Label.new()
	UI.set_copy(l, text)
	Typography.apply(l, &"caption", 11)
	UI.set_ink(l, fg)
	p.add_child(l)
	return p


static func append_curio_set_front_strip(target: VBoxContainer, sets: Array[Dictionary], front_label: String) -> void:
	for entry: Dictionary in sets:
		var hb := HBoxContainer.new()
		UI.set_spacing(hb, 6)
		hb.alignment = BoxContainer.ALIGNMENT_BEGIN
		var kl := Label.new()
		UI.set_copy(kl, front_label)
		Typography.apply(kl, &"caption", 11)
		UI.set_ink(kl, UI.MUTED)
		hb.add_child(kl)
		var active := bool(entry.active)
		var nl := Label.new()
		UI.set_copy(nl, String(entry.name))
		Typography.apply(nl, &"caption", 11)
		UI.set_ink(nl, Color("6e4315") if active else UI.INK)
		hb.add_child(nl)
		hb.add_child(make_curio_tag(String(entry.state), Color("e6cfa0") if active else Color("e0d5c2"), Color("5e380d") if active else UI.MUTED, 5.0))
		target.add_child(hb)


static func append_curio_set_back_blocks(target: VBoxContainer, sets: Array[Dictionary], row_label: String, effect_prefix: String) -> void:
	if sets.is_empty():
		return
	var row := HBoxContainer.new()
	UI.set_spacing(row, 8)
	var kl := Label.new()
	UI.set_copy(kl, row_label)
	kl.custom_minimum_size = Vector2(62, 0)
	kl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	Typography.apply(kl, &"caption", 11)
	UI.set_ink(kl, UI.MUTED)
	row.add_child(kl)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(col, 4)
	for entry: Dictionary in sets:
		var active := bool(entry.active)
		var hdr := HBoxContainer.new()
		UI.set_spacing(hdr, 6)
		var nl := Label.new()
		UI.set_copy(nl, String(entry.name))
		Typography.apply(nl, &"body", 12)
		UI.set_ink(nl, Color("6e4315") if active else UI.INK)
		hdr.add_child(nl)
		hdr.add_child(make_curio_tag(String(entry.state), Color("e6cfa0") if active else Color("e0d5c2"), Color("5e380d") if active else UI.MUTED, 5.0))
		col.add_child(hdr)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 3)
		for m: Dictionary in entry.members:
			var disp := bool(m.displayed)
			var owned := bool(m.owned)
			var bg := Color("ead8b3", 0.90) if disp else (Color("e3d8c4", 0.65) if owned else Color(0.0, 0.0, 0.0, 0.0))
			var fg := Color("6e4315") if disp else (UI.INK if owned else Color(UI.MUTED.r, UI.MUTED.g, UI.MUTED.b, 0.78))
			flow.add_child(make_curio_tag(String(m.name), bg, fg, 5.0 if (disp or owned) else 2.0))
		col.add_child(flow)
		var eff := Label.new()
		eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(eff, CopyFormat.meta(effect_prefix, String(entry.text)))
		eff.add_theme_constant_override("line_spacing", 4)
		Typography.apply(eff, &"caption", 11)
		UI.set_ink(eff, Color("7a4c1d") if active else UI.MUTED)
		col.add_child(eff)
	row.add_child(col)
	target.add_child(row)


static func append_osuzu_margin_note(target: VBoxContainer, label_txt: String, note: String) -> void:
	if note.is_empty():
		return
	var row := HBoxContainer.new()
	UI.set_spacing(row, 8)
	var kl := Label.new()
	UI.set_copy(kl, label_txt)
	kl.custom_minimum_size = Vector2(62, 0)
	kl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	Typography.apply(kl, &"caption", 11)
	UI.set_ink(kl, Color("8f3a2a"))
	row.add_child(kl)
	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(2, 0)
	accent.color = Color("b6543d", 0.72)
	row.add_child(accent)
	var vl := Label.new()
	vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(vl, CopyFormat.quote(note))
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.add_theme_constant_override("line_spacing", 4)
	Typography.apply(vl, &"caption", 11)
	UI.set_ink(vl, Color("5f3c24"))
	row.add_child(vl)
	target.add_child(row)


static func sort_bag_slots(slots: Array[Dictionary], mode: int) -> Array[Dictionary]:
	if mode <= 0 or slots.size() <= 1:
		return slots
	var indexed: Array[Dictionary] = []
	for i in slots.size():
		var s: Dictionary = slots[i]
		var prio := 0
		if mode == 1: # 可陈优先
			if bool(s.get("displayed", false)):
				prio = 300
			elif bool(s.get("can_display", false)):
				prio = 220 if bool(s.get("in_season", false)) else 200
			elif bool(s.get("equipped", false)):
				prio = 180
			elif bool(s.get("in_season", false)):
				prio = 120
		elif mode == 2: # 多余优先
			var qty := int(s.get("qty", 0))
			var excess := (qty - 1) if (qty > 1 and not bool(s.get("locked", false)) and bool(s.get("sellable", false))) else 0
			prio = (1000 + mini(excess, 500)) if excess > 0 else mini(qty, 500)
		indexed.append({"slot": s, "prio": prio, "idx": i})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.prio) != int(b.prio):
			return int(a.prio) > int(b.prio)
		return int(a.idx) < int(b.idx))
	var out: Array[Dictionary] = []
	for row: Dictionary in indexed:
		out.append(row.slot)
	return out


static func sort_neighbors_for_slot(unlocked: Array[Dictionary], slot: Dictionary, active_occasion: String, spouse_id: String, art_gain: int, artisan_fn: Callable) -> Array[Dictionary]:
	if unlocked.size() <= 1:
		return unlocked
	var use_kind := String(slot.get("use_kind", ""))
	var giver_id := String(slot.get("giver_npc", ""))
	var fav_id := String(slot.get("fav_recipient", ""))
	var fest_id := String(slot.get("festival_id", ""))
	var in_fest := not fest_id.is_empty() and fest_id == active_occasion
	var scored: Array[Dictionary] = []
	for i in unlocked.size():
		var n: Dictionary = unlocked[i]
		var nid := String(n.id)
		var blv := int(n.get("bond_level", 0))
		var is_bday := bool(n.get("is_birthday_today", false))
		var tier := 50
		if use_kind == "trinket":
			if not fest_id.is_empty() and (in_fest or nid == fav_id):
				tier = 0 if nid == fav_id else 5
			elif is_bday:
				tier = 8
			elif not spouse_id.is_empty() and nid == spouse_id:
				tier = 10
			elif not fav_id.is_empty() and nid == fav_id:
				tier = 15
			elif not giver_id.is_empty() and nid == giver_id:
				tier = 20
			else:
				tier = 40 - mini(blv, 10)
		else:
			if is_bday:
				tier = 0
			elif art_gain > 0 and artisan_fn.is_valid() and bool(artisan_fn.call(nid)):
				tier = 5
			elif not spouse_id.is_empty() and nid == spouse_id:
				tier = 10
			else:
				tier = 40 - mini(blv, 10)
		scored.append({"npc": n, "tier": tier, "blv": blv, "idx": i})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.tier) != int(b.tier):
			return int(a.tier) < int(b.tier)
		if int(a.blv) != int(b.blv):
			return int(a.blv) > int(b.blv)
		return int(a.idx) < int(b.idx))
	var out: Array[Dictionary] = []
	for row: Dictionary in scored:
		out.append(row.npc)
	return out


static func build_neighbor_slips(target_box: VBoxContainer, unlocked: Array[Dictionary], opts: Dictionary) -> Dictionary:
	var slot: Dictionary = opts.get("slot", {})
	var use_kind := String(slot.get("use_kind", ""))
	var is_propose := (use_kind == "propose_npc")
	var active_occ := String(opts.get("active_occasion", ""))
	var spouse_id := String(opts.get("spouse_id", ""))
	var spouse_name := String(opts.get("spouse_name", ""))
	var selected_id := String(opts.get("selected_npc_id", ""))
	var expanded := bool(opts.get("expanded", false))
	var art_gain := int(opts.get("art_gain", 0))
	var artisan_fn: Callable = opts.get("artisan_fn", Callable())
	var romance_fn: Callable = opts.get("romance_fn", Callable())
	var can_marry_fn: Callable = opts.get("can_marry_fn", Callable())
	var on_select: Callable = opts.get("on_select", Callable())
	var on_drop_npc: Callable = opts.get("on_drop_npc", Callable())
	var on_toggle_expand: Callable = opts.get("on_toggle_expand", Callable())

	var candidates: Array[Dictionary] = []
	var ready_map := {}
	if is_propose:
		if not spouse_id.is_empty():
			var ml := Label.new()
			ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.set_copy(ml, GameText.shop_bag_ui("bag_page.propose.already_married_fmt") % spouse_name)
			ml.add_theme_constant_override("line_spacing", 4)
			Typography.apply(ml, &"caption", 11)
			UI.set_ink(ml, Color("7a4c1d"))
			target_box.add_child(ml)
			return {"selected_npc_id": "", "selected_npc_name": "", "selected_ready": false, "drag_targets": []}
		var ready_list: Array[Dictionary] = []
		var pending_list: Array[Dictionary] = []
		for n: Dictionary in unlocked:
			var nid := String(n.id)
			if romance_fn.is_valid() and not bool(romance_fn.call(nid)):
				continue
			var ok_m := can_marry_fn.is_valid() and bool(can_marry_fn.call(nid))
			ready_map[nid] = ok_m
			if ok_m:
				ready_list.append(n)
			else:
				pending_list.append(n)
		candidates.append_array(ready_list)
		candidates.append_array(pending_list)
		if ready_list.is_empty():
			var nl := Label.new()
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.set_copy(nl, GameText.shop_bag_ui("bag_page.propose.none_ready"))
			nl.add_theme_constant_override("line_spacing", 4)
			Typography.apply(nl, &"caption", 11)
			UI.set_ink(nl, UI.MUTED)
			target_box.add_child(nl)
	else:
		candidates = sort_neighbors_for_slot(unlocked, slot, active_occ, spouse_id, art_gain, artisan_fn)

	var valid_sel := false
	for n: Dictionary in candidates:
		if String(n.id) == selected_id and (not is_propose or bool(ready_map.get(selected_id, false))):
			valid_sel = true
			break
	if not valid_sel:
		selected_id = ""
		for n: Dictionary in candidates:
			var cid := String(n.id)
			if not is_propose or bool(ready_map.get(cid, false)):
				selected_id = cid
				break

	var limit := candidates.size() if (expanded or is_propose or candidates.size() <= 10) else 8
	var shown: Array[Dictionary] = []
	for i in range(mini(limit, candidates.size())):
		shown.append(candidates[i])
	if not selected_id.is_empty() and limit < candidates.size():
		var in_shown := false
		for n: Dictionary in shown:
			if String(n.id) == selected_id:
				in_shown = true
				break
		if not in_shown:
			for n: Dictionary in candidates:
				if String(n.id) == selected_id:
					shown.append(n)
					break

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	var giver_id := String(slot.get("giver_npc", ""))
	var fest_id := String(slot.get("festival_id", ""))
	var in_fest := not fest_id.is_empty() and fest_id == active_occ
	var sel_name := ""
	var sel_ready := false
	var drag_targets: Array[Dictionary] = []

	for n: Dictionary in shown:
		var nid := String(n.id)
		var is_sel := (nid == selected_id)
		var locked_p := is_propose and not bool(ready_map.get(nid, false))
		if is_sel:
			sel_name = String(n.name)
			sel_ready = not locked_p
		var suffix := ""
		if is_propose:
			suffix = CopyFormat.level(int(n.get("bond_level", 0)))
		else:
			var is_art := art_gain > 0 and artisan_fn.is_valid() and bool(artisan_fn.call(nid))
			if bool(n.get("is_birthday_today", false)):
				suffix = GameText.shop_bag_ui("bag_page.neighbor.tag_birthday")
			elif not spouse_id.is_empty() and nid == spouse_id:
				suffix = GameText.shop_bag_ui("bag_page.neighbor.tag_spouse")
			elif use_kind == "trinket" and not giver_id.is_empty() and nid == giver_id:
				suffix = GameText.shop_bag_ui("bag_page.neighbor.tag_origin")
			elif use_kind == "trinket" and in_fest:
				suffix = GameText.shop_bag_ui("bag_page.neighbor.tag_festival")
			else:
				suffix = CopyFormat.level(int(n.get("bond_level", 0))) + ("★" if is_art else "")
		var slip := Button.new()
		UI.set_copy(slip, CopyFormat.meta(String(n.name), suffix))
		slip.disabled = locked_p
		ForgeButtons.style_hero_slip(slip, is_sel, locked_p)
		if not locked_p:
			var cap_id := nid
			slip.pressed.connect(func():
				if on_select.is_valid():
					on_select.call(cap_id))
			if on_drop_npc.is_valid():
				drag_targets.append({"node": slip, "callback": func(): on_drop_npc.call(cap_id)})
		flow.add_child(slip)
	target_box.add_child(flow)

	if not is_propose and candidates.size() > 10:
		var tog := Button.new()
		var hidden_n := maxi(0, candidates.size() - shown.size())
		UI.set_copy(tog, GameText.shop_bag_ui("bag_page.neighbor.collapse_more") if expanded else (GameText.shop_bag_ui("bag_page.neighbor.expand_more_fmt") % hidden_n))
		style_parchment_pass(tog)
		tog.custom_minimum_size = Vector2(0, 24)
		tog.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tog.pressed.connect(func():
			if on_toggle_expand.is_valid():
				on_toggle_expand.call())
		target_box.add_child(tog)

	return {"selected_npc_id": selected_id, "selected_npc_name": sel_name, "selected_ready": sel_ready, "drag_targets": drag_targets}


static func add_ledger_kv(target_box: VBoxContainer, k: String, v: String) -> void:
	var hb := HBoxContainer.new()
	UI.set_spacing(hb, 8)
	var kl := Label.new()
	UI.set_copy(kl, k)
	kl.custom_minimum_size = Vector2(62, 0)
	kl.theme_type_variation = &"WashiCaptionMuted"
	hb.add_child(kl)
	if v.contains("[[icon:") or Typography.has_levels(v):
		hb.add_child(ResourceText.description_label(v, UI.INK))
	else:
		var vl := Label.new()
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.set_copy(vl, v)
		vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vl.add_theme_constant_override("line_spacing", 4)
		vl.theme_type_variation = &"WashiInkBodyLabel"
		hb.add_child(vl)
	target_box.add_child(hb)


static func curio_partner_ids_for(sel: Dictionary) -> Dictionary:
	var out := {}
	if sel.is_empty() or not (String(sel.get("category", "")) in ["curios", "trinkets"]):
		return out
	var sid := String(sel.get("id", ""))
	for sdef: Dictionary in GameCatalogView.shop_curio_sets():
		var members: Array = sdef.members
		if members.has(sid):
			for mid in members:
				var ms := String(mid)
				if ms != sid:
					out[ms] = true
	return out


static func curio_set_entries_for(bag: Dictionary, curio_id: String) -> Array[Dictionary]:
	var disp_ids: Array = bag.get("displayed_curios", [])
	var owned_ids := {}
	for s_raw in bag.get("slots", []):
		var sd: Dictionary = s_raw
		if String(sd.get("category", "")) in ["curios", "trinkets"] and int(sd.get("qty", 0)) > 0:
			owned_ids[String(sd.get("id", ""))] = true
	var out: Array[Dictionary] = []
	for sdef: Dictionary in GameCatalogView.shop_curio_sets():
		var members: Array = sdef.members
		if not members.has(curio_id):
			continue
		var matched := 0
		var m_rows: Array[Dictionary] = []
		for mid in members:
			var ms := String(mid)
			var is_disp := disp_ids.has(ms)
			if is_disp:
				matched += 1
			var idef := GameCatalogView.shop_item_def(ms)
			m_rows.append({"id": ms, "name": String(idef.get("name", ms)), "displayed": is_disp, "owned": owned_ids.has(ms)})
		var req := int(sdef.min_count)
		out.append({
			"id": String(sdef.id), "name": String(sdef.name), "text": String(sdef.text),
			"matched": matched, "required": req, "active": matched >= req,
			"state": GameText.shop_bag_ui("bag_page.curio_set_hints_for.state_s") if matched >= req else ("%d/%d" % [matched, req]),
			"members": m_rows,
		})
	return out


static func dup_batch_summary(bag: Dictionary, active_category: String) -> Dictionary:
	if active_category == "fish":
		return {"count": int(bag.get("bulk_fish_count", 0)), "gold": int(bag.get("bulk_fish_gold", 0))}
	if active_category != "curios" and active_category != "trinkets":
		return {"count": 0, "gold": 0}
	var cnt := 0
	var gold := 0
	for s_raw in bag.get("slots", []):
		var sd: Dictionary = s_raw
		if String(sd.get("category", "")) != active_category or bool(sd.get("locked", false)):
			continue
		var q := int(sd.get("qty", 0))
		if q > 1:
			cnt += (q - 1)
			gold += (q - 1) * int(sd.get("sell_unit", 0))
	return {"count": cnt, "gold": gold}


static func weather_pray_preview(camp_lv: int, weather_cat: String, weather_title: String) -> Dictionary:
	var spec := GameCatalogView.weather_pray_yield(camp_lv, weather_cat, 1)
	var mats: Dictionary = spec.mats
	if String(spec.kind) == "rain":
		return {
			"label": GameText.shop_bag_ui("bag_page.weather_pray_preview.label") % weather_title,
			"yield_text": GameText.shop_bag_ui("bag_page.weather_pray_preview.yield_text", true) % [int(spec.gold), int(mats.get("iron", 2)), int(mats.get("ash", 2))],
		}
	if String(spec.kind) == "snow":
		return {
			"label": GameText.shop_bag_ui("bag_page.weather_pray_preview.label_2") % weather_title,
			"yield_text": GameText.shop_bag_ui("bag_page.weather_pray_preview.yield_text_2", true) % [int(spec.gold), int(mats.get("dust", 2)), int(mats.get("amber", 2))],
		}
	return {
		"label": GameText.shop_bag_ui("bag_page.weather_pray_preview.label_3") % weather_title,
		"yield_text": GameText.shop_bag_ui("bag_page.weather_pray_preview.yield_text_3", true) % [int(spec.gold), int(spec.wood), int(mats.get("hide", 2))],
	}


static func append_provenance_rows(washi_back: VBoxContainer, bag: Dictionary, slot: Dictionary) -> void:
	var kind := String(slot.get("kind", ""))
	var cat := String(slot.get("category", ""))
	if kind == "keepsake":
		var is_eq := bool(slot.get("equipped", false))
		add_ledger_kv(washi_back, CopyCatalog.BAG["keepsake_giver_label"], CopyCatalog.BAG["keepsake_giver_fmt"] % [String(slot.get("npc_name", "")), String(slot.get("npc_title", ""))])
		add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.append_provenance_rows"), GameText.shop_bag_ui("bag_page.append_provenance_rows_2") % String(slot.get("passive_text", "")))
		add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.build_ui.ksb_h_text"), "%s（%s）" % [String(slot.get("equip_text", "")), GameText.shop_bag_ui("bag_page.append_provenance_rows_3") if is_eq else GameText.shop_bag_ui("bag_page.append_provenance_rows_4")])
		add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.append_provenance_rows_5"), GameText.shop_bag_ui("bag_page.append_provenance_rows_6"))
		return
	var prop: Dictionary = bag.get("proprietor", {})
	var sell_bonus := int(prop.get("sell_bonus_pct", 0))
	var unit_sell := int(slot.get("sell_unit", 0))
	var source_txt := CopyFormat.meta(GameText.shop_bag_ui("bag_page.sources.shop_staples"), GameText.shop_bag_ui("bag_page.sources.shop_daily"))
	if kind == "material":
		if String(slot.id) == "metal":
			source_txt = CopyFormat.meta(GameText.shop_bag_ui("bag_page.sources.mithril_production"), GameText.shop_bag_ui("bag_page.sources.duel_rewards"))
		else:
			source_txt = CopyFormat.join_meta([GameText.shop_bag_ui("bag_page.sources.camp_production"), GameText.shop_bag_ui("bag_page.sources.expedition"), GameText.shop_bag_ui("bag_page.sources.smelting")])
	elif kind == "inscription":
		source_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.source_txt_3")
	elif kind == "oil":
		source_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.source_txt_4")
	elif kind == "fish":
		source_txt = GameText.camp_ui("camp_forage.bag.fish_short")
	elif cat == "curios":
		source_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.source_txt_5")
	elif cat == "spoils":
		var csrc := String(slot.get("codex_source", "")).strip_edges()
		source_txt = csrc if not csrc.is_empty() else GameText.interface("expedition_supplies.spoil_source")
	elif cat == "trinkets":
		var fname := String(slot.get("festival_name", ""))
		var gname := String(slot.get("giver_name", ""))
		if not fname.is_empty():
			source_txt = GameText.shop_bag_ui("bag_page.trinket.source_festival_fmt") % fname
		elif not gname.is_empty():
			source_txt = GameText.shop_bag_ui("bag_page.trinket.source_giver_fmt") % gname
		else:
			source_txt = GameText.shop_bag_ui("bag_page.trinket.source_surprise")
	elif cat == "gifts":
		source_txt = CopyCatalog.BAG["gift_source_label"]

	var val_txt := GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt")
	if bool(slot.get("locked", false)):
		val_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt_2")
	elif kind == "item" and bool(slot.get("displayed", false)) and int(slot.get("qty", 0)) <= 1:
		val_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt_3")
	elif kind == "inscription" and String(slot.get("owner", "")) != "":
		val_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt_4")
	elif bool(slot.get("sellable", false)) and unit_sell > 0:
		var bonus_s := (GameText.shop_bag_ui("shop_page.fill_sell_counter_4") % sell_bonus) if sell_bonus > 0 else ""
		val_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt_5", true) % [unit_sell, bonus_s]
	elif kind == "oil":
		val_txt = GameText.shop_bag_ui("bag_page.append_provenance_rows.val_txt_6")

	add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.append_provenance_rows_8"), source_txt)
	add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.append_provenance_rows_5"), val_txt)
	if cat == "curios" or cat == "trinkets":
		append_curio_set_back_blocks(washi_back, curio_set_entries_for(bag, String(slot.get("id", ""))), GameText.shop_bag_ui("bag_page.append_provenance_rows_30"), GameText.shop_bag_ui("bag_page.curio_set.effect_prefix"))
		if cat == "trinkets":
			append_osuzu_margin_note(washi_back, GameText.shop_bag_ui("bag_page.trinket.osuzu_note_label"), String(slot.get("osuzu_note", "")))
			add_ledger_kv(washi_back, CopyCatalog.BAG["collection_progress_label"], GameText.shop_bag_ui("bag_page.trinket.collection_fmt") % [int(bag.get("trinket_discovered", 0)), int(bag.get("trinket_total", 54))])
		elif int(slot.get("season", -1)) >= 0:
			add_ledger_kv(washi_back, GameText.shop_bag_ui("bag_page.append_provenance_rows_31"), GameText.shop_bag_ui("bag_page.append_provenance_rows_32") % [int(bag.get("seasonal_discovered", 0)), int(bag.get("seasonal_total", 8))])
		else:
			add_ledger_kv(washi_back, CopyCatalog.BAG["collection_progress_label"], GameText.shop_bag_ui("bag_page.append_provenance_rows_33") % [int(bag.get("curio_discovered", 0)), int(bag.get("curio_total", 10))])


static func style_sort_wood_chip(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var base := UI.make_box(Color("2b1d13", 0.92), Color.TRANSPARENT, 3, 0, 8.0, 2.0)
	var hov := UI.make_box(Color("3c281a", 0.96), Color.TRANSPARENT, 3, 0, 8.0, 2.0)
	btn.add_theme_stylebox_override("normal", base)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", UI.focus_ring())
	Typography.apply(btn, &"caption", 11)
	UI.set_ink(btn, Color("d8c098"))
	btn.add_theme_color_override("font_hover_color", Color("fae4ad"))
	btn.add_theme_color_override("font_pressed_color", Color("fae4ad"))


static func style_clear_dups_tag(btn: Button, armed: bool) -> void:
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg := Color("762d22", 0.96) if armed else Color("2b384a", 0.92)
	var bg_h := Color("8a3629", 0.98) if armed else Color("384960", 0.96)
	btn.add_theme_stylebox_override("normal", UI.make_box(bg, Color.TRANSPARENT, 3, 0, 8.0, 2.0))
	btn.add_theme_stylebox_override("hover", UI.make_box(bg_h, Color.TRANSPARENT, 3, 0, 8.0, 2.0))
	btn.add_theme_stylebox_override("pressed", UI.make_box(bg_h, Color.TRANSPARENT, 3, 0, 8.0, 2.0))
	btn.add_theme_stylebox_override("focus", UI.focus_ring())
	Typography.apply(btn, &"caption", 11)
	var fg := Color("fff1d8") if armed else Color("e6cfa0")
	UI.set_ink(btn, fg)
	btn.add_theme_color_override("font_hover_color", Color("fff4dc"))
	btn.add_theme_color_override("font_pressed_color", Color("fff4dc"))


class RegiftReplySlip extends PanelContainer:
	var motion_enabled := true
	var _title_lbl: Label
	var _body_lbl: Label
	var _timer: Timer

	func _init() -> void:
		name = "RegiftReplySlip"
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_stylebox_override("panel", UI.flat_box({
			"bg_color": Color("f6ecda", 0.96),
			"shadow_color": Color(0.08, 0.04, 0.02, 0.30),
			"shadow_size": 6,
			"shadow_offset": Vector2(0, 2),
			"content_margin_left": 10,
			"content_margin_right": 10,
			"content_margin_top": 6,
			"content_margin_bottom": 6,
		}))
		var hb := HBoxContainer.new()
		UI.set_spacing(hb, 8)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(2.5, 0)
		bar.color = Color("b64430", 0.85)
		hb.add_child(bar)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_spacing(vb, 2)
		_title_lbl = Label.new()
		Typography.apply(_title_lbl, &"caption", 11)
		UI.set_ink(_title_lbl, Color("8f3a2a"))
		vb.add_child(_title_lbl)
		_body_lbl = Label.new()
		_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_lbl.add_theme_constant_override("line_spacing", 4)
		Typography.apply(_body_lbl, &"caption", 11)
		UI.set_ink(_body_lbl, UI.INK)
		vb.add_child(_body_lbl)
		hb.add_child(vb)
		add_child(hb)

		_timer = Timer.new()
		_timer.one_shot = true
		_timer.wait_time = 4.6
		_timer.timeout.connect(dismiss)
		add_child(_timer)

	func show_reply(title_txt: String, line: String) -> void:
		if line.is_empty():
			return
		UI.set_copy(_title_lbl, title_txt)
		UI.set_copy(_body_lbl, CopyFormat.quote(line))
		if grow_vertical == Control.GROW_DIRECTION_BEGIN:
			offset_top = offset_bottom
		visible = true
		UIMotion.kill_tween(self, &"reply")
		if motion_enabled:
			modulate.a = 0.0
			var tw := UIMotion.restart_tween(self, &"reply")
			tw.tween_property(self, "modulate:a", 1.0, 0.16)
		else:
			modulate.a = 1.0
		if is_inside_tree():
			_timer.start()

	func dismiss(immediate := false) -> void:
		if not visible:
			return
		_timer.stop()
		UIMotion.kill_tween(self, &"reply")
		if not immediate and motion_enabled and is_inside_tree():
			var tw := UIMotion.restart_tween(self, &"reply")
			tw.tween_property(self, "modulate:a", 0.0, 0.14)
			tw.tween_callback(func(): visible = false)
		else:
			visible = false


static func style_parchment_pass(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var vb_n := UI.flat_box({
		"bg_color": Color("e9dbbe"),
		"shadow_color": Color(0.18, 0.12, 0.06, 0.22),
		"shadow_size": 3,
		"shadow_offset": Vector2(0, 1),
		"content_margin_left": 12,
		"content_margin_right": 12,
		"content_margin_top": 4,
		"content_margin_bottom": 4,
	})
	var vb_h := vb_n.duplicate() as StyleBoxFlat
	vb_h.bg_color = Color("f3e6ca")
	btn.add_theme_stylebox_override("normal", vb_n)
	btn.add_theme_stylebox_override("hover", vb_h)
	btn.add_theme_stylebox_override("pressed", vb_n)
	btn.add_theme_stylebox_override("focus", UI.focus_ring())
	Typography.apply(btn, &"caption", 11)
	UI.set_ink(btn, Color("5c3222"))
	btn.add_theme_color_override("font_hover_color", Color("7a2c1f"))
	btn.draw.connect(func():
		btn.draw_rect(Rect2(0.0, 4.0, 2.5, maxf(0.0, btn.size.y - 8.0)), UI.SEAL))


static func draw_chest_rim(canvas: Control, show_empty_lattice: bool) -> void:
	var s := canvas.size
	if s.x < 24.0 or s.y < 24.0:
		return
	canvas.draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, s), true, Color(0.76, 0.58, 0.42, 0.16))
	if show_empty_lattice:
		var inner_x := 14.0
		var inner_y := 14.0
		var cell_w := (s.x - 28.0 - 40.0) / 6.0
		var cell_h := 102.0
		if cell_w > 48.0:
			var rows := mini(6, int(ceil((s.y - 28.0) / (cell_h + 8.0))))
			for row in range(rows):
				var cy := inner_y + float(row) * (cell_h + 8.0)
				if cy + 20.0 > s.y - 12.0:
					break
				var ch := minf(cell_h, s.y - 14.0 - cy)
				for col in range(6):
					var cr := Rect2(inner_x + float(col) * (cell_w + 8.0), cy, cell_w, ch)
					canvas.draw_rect(cr, Color(0.08, 0.05, 0.03, 0.42))
					canvas.draw_rect(Rect2(cr.position.x, cr.position.y, cr.size.x, 2.0), Color(0.03, 0.015, 0.01, 0.55))
					canvas.draw_rect(Rect2(cr.position.x, cr.end.y - 1.2, cr.size.x, 1.2), Color("705236", 0.20))
					if ch > 56.0:
						var mc := cr.get_center()
						canvas.draw_circle(mc, 10.0, Color(0.16, 0.11, 0.07, 0.24))
						canvas.draw_circle(mc, 2.0, Color("8d6a42", 0.22))
	canvas.draw_rect(Rect2(0.0, 0.0, s.x, 5.0), Color(0.05, 0.03, 0.015, 0.62))
	canvas.draw_rect(Rect2(0.0, 0.0, 4.0, s.y), Color(0.05, 0.03, 0.015, 0.48))
	canvas.draw_rect(Rect2(8.0, 0.0, s.x - 16.0, 1.5), Color("d6b272", 0.42))
	canvas.draw_rect(Rect2(6.0, s.y - 2.0, s.x - 12.0, 2.0), Color("9d774b", 0.38))
	var bc := Color("c49a4e", 0.72)
	for corner in [
		Rect2(3, 3, 12, 2.2), Rect2(3, 3, 2.2, 12),
		Rect2(s.x - 15, 3, 12, 2.2), Rect2(s.x - 5.2, 3, 2.2, 12),
		Rect2(3, s.y - 5.2, 12, 2.2), Rect2(3, s.y - 15, 2.2, 12),
		Rect2(s.x - 15, s.y - 5.2, 12, 2.2), Rect2(s.x - 5.2, s.y - 15, 2.2, 12),
	]:
		canvas.draw_rect(corner, bc)
	var cx := s.x * 0.5
	canvas.draw_rect(Rect2(cx - 22.0, s.y - 6.0, 44.0, 6.0), Color("8d682d", 0.85))
	canvas.draw_rect(Rect2(cx - 18.0, s.y - 5.0, 36.0, 2.0), Color("e0ba6c", 0.65))
	canvas.draw_circle(Vector2(cx, s.y - 3.0), 1.6, Color("291a10"))


static func draw_light_veil(veil: Control, daylight: Vector3, rain_rate: float, snow_rate: float, lamp_p: float, t: float, motion_on: bool) -> void:
	if veil == null:
		return
	var s := veil.size
	if s.x < 64.0 or s.y < 64.0:
		return
	var dusk := clampf(daylight.y, 0.0, 1.0)
	var night := clampf(daylight.z, 0.0, 1.0)
	var rain := clampf(rain_rate, 0.0, 1.0)
	var snow := clampf(snow_rate, 0.0, 1.0)
	var day := maxf(0.0, 1.0 - dusk * 0.55 - night * 0.92)
	var lamp_c := Vector2(s.x - 56.0, 52.0)
	if night > 0.08:
		veil.draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0.09, 0.20, night * 0.16))
	if dusk > 0.08:
		veil.draw_rect(Rect2(Vector2.ZERO, s), Color(0.45, 0.22, 0.10, dusk * 0.07))
	if rain > 0.08:
		veil.draw_rect(Rect2(Vector2.ZERO, s), Color(0.14, 0.22, 0.34, rain * 0.10))
		var drift := fmod(t * 38.0, 48.0) if motion_on else 0.0
		for i in range(9):
			var rx := 40.0 + float(i) * 124.0 + drift * 0.4
			var ry := fmod(float(i) * 89.0 + drift * 2.2, s.y)
			veil.draw_line(Vector2(rx, ry), Vector2(rx - 14.0, ry + 34.0), Color(0.76, 0.86, 0.96, rain * 0.11), 1.0, true)
	if snow > 0.08:
		veil.draw_rect(Rect2(Vector2.ZERO, s), Color(0.76, 0.84, 0.95, snow * 0.06))
	if day * (1.0 - rain * 0.7) > 0.12:
		var beam_a := day * (1.0 - rain * 0.7) * 0.068
		var beam_poly := PackedVector2Array([
			Vector2(s.x * 0.08, 0.0), Vector2(s.x * 0.44, 0.0),
			Vector2(s.x * 0.68, s.y), Vector2(s.x * 0.28, s.y),
		])
		veil.draw_colored_polygon(beam_poly, Color(1.0, 0.94, 0.78, beam_a))
		if motion_on:
			for i in range(6):
				var fi := float(i)
				var mx := s.x * (0.20 + fi * 0.065) + sin(t * 0.45 + fi * 1.9) * 14.0
				var my := fmod(90.0 + fi * 95.0 + t * (5.0 + fi * 0.8), s.y - 40.0)
				veil.draw_circle(Vector2(mx, my), 1.5, Color(1.0, 0.96, 0.82, beam_a * 2.2))
	var lamp_a := clampf((0.06 + night * 0.13 + dusk * 0.06 + rain * 0.05) * lamp_p, 0.04, 0.24)
	ShopCraftChrome.draw_soft_glow(veil, lamp_c + Vector2(-48.0, 96.0), 330.0 * clampf(lamp_p, 0.75, 1.35), Color(1.0, 0.78, 0.36, lamp_a))


## ── 1. 案头黄铜旅灯（右上角可把玩彩蛋：点击挑亮/调暗灯芯三档）───────────────────
class TravelerLampProp extends MotionGuard.HoverButton:
	signal lamp_level_changed(level: int, power: float)
	const POWERS := [0.62, 1.0, 1.48]
	var lamp_level := 1
	var _t := 0.0
	var _bloom := 0.0

	func _init() -> void:
		name = "TravelerLamp"
		custom_minimum_size = Vector2(54, 54)
		BagDeskChrome.style_transparent_button(self)
		pressed.connect(_cycle_wick)

	func _cycle_wick() -> void:
		lamp_level = (lamp_level + 1) % POWERS.size()
		_bloom = 1.0
		lamp_level_changed.emit(lamp_level, float(POWERS[lamp_level]))
		queue_redraw()

	func current_power() -> float:
		return float(POWERS[lamp_level])

	func _hover_target() -> float:
		return 1.0 if is_hovered() else 0.0

	func _sync_playback() -> void:
		set_process(motion_enabled and MotionGuard.visible(self))

	func _process(delta: float) -> void:
		if not motion_enabled:
			return
		_t += delta
		var next_h := lerpf(_hover_t, _hover_target(), minf(1.0, delta * 12.0))
		_hover_t = next_h
		if _bloom > 0.0:
			_bloom = maxf(0.0, _bloom - delta * 2.8)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var pwr := float(POWERS[lamp_level])
		var flick := 1.0 + (0.05 * sin(_t * 5.2) + 0.03 * sin(_t * 11.3)) * (1.0 if motion_enabled else 0.0)
		var glow_r := (26.0 + 10.0 * pwr + _hover_t * 4.0 + _bloom * 8.0) * flick
		ShopCraftChrome.draw_soft_glow(self, c, glow_r, Color(1.0, 0.78, 0.36, 0.34 * pwr + _bloom * 0.16))
		# Soft cast shadow on wooden desk
		draw_circle(c + Vector2(-2.0, 4.0), 17.0, Color(0.04, 0.02, 0.01, 0.52))
		# Antique hammered brass dish
		draw_circle(c, 16.0, Color("6e4d23"))
		draw_circle(c, 14.2, Color("9e7538"))
		draw_circle(c + Vector2(-1.5, -1.5), 11.5, Color("c69c52", 0.78))
		draw_circle(c, 9.8, Color("3c2614"))
		# Brass finger-ring handle on bottom-right
		draw_arc(c + Vector2(13.0, 8.0), 5.2, 0.0, TAU, 16, Color("b88f46"), 2.0, true)
		# Dark oil pool + glowing cotton wick
		draw_circle(c, 7.6, Color("29180d"))
		var f_sz := (3.2 + 1.6 * pwr + _bloom * 1.4) * flick
		var sway_x := sin(_t * 6.5) * 0.9 if motion_enabled else 0.0
		ShopCraftChrome.draw_soft_glow(self, c + Vector2(sway_x, -1.0), f_sz * 3.0, Color(1.0, 0.84, 0.42, 0.58))
		draw_circle(c + Vector2(sway_x, -1.0), f_sz, Color("f69b38"))
		draw_circle(c + Vector2(sway_x * 0.6, -0.5), f_sz * 0.58, Color("fff3c4"))
		# Tiny wick-level pips along top rim on hover
		if _hover_t > 0.15:
			for i in range(3):
				var px := c.x - 6.0 + float(i) * 6.0
				var lit := i <= lamp_level
				draw_circle(Vector2(px, 5.0), 1.6, Color("fae098", _hover_t) if lit else Color("7c6548", _hover_t * 0.5))


## ── 2. 嵌在百宝箱上缘的实木/染布隔层抽屉签（取代顶部工具栏标签按钮）─────────────
class ChestDrawerTab extends MotionGuard.HoverButton:
	var is_active := false
	var has_unseen := false

	func _init() -> void:
		custom_minimum_size = Vector2(52, 30)
		clip_text = true
		BagDeskChrome.style_transparent_button(self)

	func _hover_target() -> float:
		return 1.0 if (is_hovered() or is_active) else 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var lift := 3.0 if is_active else (_hover_t * 2.0 if motion_enabled else 0.0)
		var top_y := maxf(1.0, 5.0 - lift)
		var tab_h := h - top_y
		var r := Rect2(1.0, top_y, w - 2.0, tab_h)
		# Soft recessed shadow behind wooden tab
		draw_rect(Rect2(r.position + Vector2(0.0, 2.0), r.size), Color(0.04, 0.02, 0.01, 0.42))
		if is_active:
			# Raised warm paulownia / antique linen wood slip joining into chest interior
			draw_rect(r, Color("442e1e"))
			draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5), Color("d9b266", 0.92))
			draw_rect(Rect2(r.position.x + 1.0, r.position.y + 3.0, r.size.x - 2.0, 1.0), Color("f2dfb2", 0.35))
			# Tiny brass thumb-pull rivet
			draw_circle(Vector2(r.position.x + 6.0, r.position.y + tab_h * 0.52), 1.8, Color("d9b266"))
		else:
			var bg := Color("271a12").lerp(Color("342318"), _hover_t * 0.85)
			draw_rect(r, bg)
			draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1.2), Color("8c6848", 0.36 + _hover_t * 0.22))
			draw_rect(Rect2(r.position.x, h - 2.0, r.size.x, 2.0), Color(0.05, 0.03, 0.02, 0.55))

		var fh: Font = Typography.HEADING if is_active else Typography.CAPTION
		if fh != null:
			var col := Color("f8ebd2") if is_active else Color("bfa98c").lerp(Color("ebd8b8"), _hover_t)
			var fsz := 11 if text.length() >= 3 else 12
			var tsz := Typography.text_size(fh, text, fsz)
			var tx := (w - tsz.x) * 0.5 + (2.0 if is_active else 0.0)
			Typography.draw_text(self, fh, Vector2(tx, top_y + tab_h * 0.64), text, fsz, col)
		if has_unseen:
			var dc := Vector2(w - 7.0, top_y + 7.5)
			draw_circle(dc, 2.4, Color("d84934"))
			draw_circle(dc - Vector2(0.5, 0.5), 0.9, Color("fce2b0"))


## ── 3. 实体黄铜锁扣（嵌于鉴物绒垫右上角，替代文字「锁定」按钮）───────────────────
class BrassLockClasp extends MotionGuard.HoverButton:
	var is_locked := false:
		set(value):
			is_locked = value
			if motion_enabled and MotionGuard.visible(self):
				set_process(true)
			else:
				_lock_t = 1.0 if is_locked else 0.0
			queue_redraw()
	var _lock_t := 0.0

	func _init() -> void:
		name = "LockItemButton"
		custom_minimum_size = Vector2(38, 36)
		BagDeskChrome.style_transparent_button(self)

	func _hover_target() -> float:
		return 1.0 if is_hovered() else 0.0

	func _sync_playback() -> void:
		var lt := 1.0 if is_locked else 0.0
		var need := motion_enabled and MotionGuard.visible(self) and (absf(_hover_t - _hover_target()) > 0.002 or absf(_lock_t - lt) > 0.002)
		set_process(need)

	func _process(delta: float) -> void:
		var lt := 1.0 if is_locked else 0.0
		var nh := lerpf(_hover_t, _hover_target(), minf(1.0, delta * 14.0))
		var nl := lerpf(_lock_t, lt, minf(1.0, delta * 14.0))
		if absf(nh - _hover_t) > 0.002 or absf(nl - _lock_t) > 0.002:
			_hover_t = nh
			_lock_t = nl
			queue_redraw()
		else:
			_hover_t = _hover_target()
			_lock_t = lt
			set_process(false)
			queue_redraw()

	func _draw() -> void:
		var lt := _lock_t if motion_enabled else (1.0 if is_locked else 0.0)
		var cx := size.x * 0.5
		var by := 16.0
		if _hover_t > 0.05 or is_locked:
			var ga := 0.24 * lt + 0.16 * _hover_t
			ShopCraftChrome.draw_soft_glow(self, Vector2(cx, 19.0), 17.0, Color(0.95, 0.76, 0.36, ga))
		# Soft recessed mounting plate
		draw_circle(Vector2(cx, 20.0), 13.0, Color(0.12, 0.08, 0.05, 0.42 + _hover_t * 0.25))
		# Brass padlock shackle (lifts & opens gently when unlocked!)
		var open_lift := (1.0 - lt) * 3.8
		var shackle_col := Color("a8895c").lerp(Color("e6be6c"), lt * 0.85 + _hover_t * 0.25)
		draw_arc(Vector2(cx + (1.0 - lt) * 1.4, by - open_lift), 5.2, PI, TAU, 14, shackle_col, 2.0, true)
		draw_line(Vector2(cx - 5.2 + (1.0 - lt) * 1.4, by - open_lift), Vector2(cx - 5.2 + (1.0 - lt) * 1.4, by + 2.5), shackle_col, 2.0)
		if lt > 0.35:
			draw_line(Vector2(cx + 5.2, by - open_lift), Vector2(cx + 5.2, by + 2.5), shackle_col, 2.0)
		# Padlock body
		var body_r := Rect2(cx - 7.5, by + 1.5, 15.0, 12.5)
		draw_rect(Rect2(body_r.position + Vector2(0.0, 2.0), body_r.size), Color(0.04, 0.02, 0.01, 0.46))
		var body_c := Color("6a5338").lerp(Color("c49642"), lt * 0.85 + _hover_t * 0.20)
		draw_rect(body_r, body_c)
		draw_rect(Rect2(body_r.position.x, body_r.position.y, body_r.size.x, 2.0), body_c.lightened(0.28))
		# Keyhole notch
		draw_circle(Vector2(cx, by + 6.5), 1.7, Color("26180f"))
		draw_rect(Rect2(cx - 0.9, by + 7.2, 1.8, 3.6), Color("26180f"))


## ── 4. 案面染布鉴物绒垫（器物落座展示 + 接触影 + 直接点击触发仪式 + 拖放呼应）────
class AppraisalMatProp extends Control:
	signal artifact_activated()
	var icon_tex: Texture2D
	var rarity := "common"
	var rarity_label := ""
	var stock_label := ""
	var item_title := ""
	var category_label := ""
	var empty_hint := ""
	var drop_hint := ""
	var hover_action_hint := ""
	var can_activate := false
	var drop_highlight := false
	var flip_angle := 0.0
	var motion_enabled := true:
		set(value):
			motion_enabled = value
			_sync_playback()
			queue_redraw()
	var _t := 0.0
	var _hovered_item := false
	var _hover_t := 0.0
	var _press_pulse := 0.0
	var _redraw_clock := MotionGuard.RedrawClock.new()

	func _init() -> void:
		name = "AppraisalMat"
		custom_minimum_size = Vector2(0, 144)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func set_artifact(tex: Texture2D, p_rarity: String, p_rar_lbl: String, p_stock: String, p_title: String, p_cat: String, p_can_act: bool, p_hover_hint := "") -> void:
		icon_tex = tex
		rarity = p_rarity
		rarity_label = p_rar_lbl
		stock_label = p_stock
		item_title = p_title
		category_label = p_cat
		can_activate = p_can_act
		hover_action_hint = p_hover_hint
		queue_redraw()

	func set_drop_highlight(active: bool) -> void:
		if drop_highlight != active:
			drop_highlight = active
			queue_redraw()

	func pulse_ritual() -> void:
		if motion_enabled:
			_press_pulse = 1.0
			_sync_playback()
		queue_redraw()

	func artifact_center_global() -> Vector2:
		return global_position + Vector2(size.x * 0.5, size.y * 0.54)

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)
		mouse_exited.connect(func():
			_hovered_item = false
			mouse_default_cursor_shape = Control.CURSOR_ARROW)

	func _sync_playback() -> void:
		set_process(motion_enabled and MotionGuard.visible(self))

	func _process(delta: float) -> void:
		if not motion_enabled:
			return
		_t += delta
		_hover_t = lerpf(_hover_t, 1.0 if (_hovered_item or drop_highlight) else 0.0, minf(1.0, delta * 12.0))
		if _press_pulse > 0.0:
			_press_pulse = maxf(0.0, _press_pulse - delta * 3.0)
		if _redraw_clock.step(delta) or _press_pulse > 0.0 or absf(_hover_t - (1.0 if _hovered_item else 0.0)) > 0.02:
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var center := Vector2(size.x * 0.5, size.y * 0.54)
		if event is InputEventMouseMotion:
			var dist := (event as InputEventMouseMotion).position.distance_to(center)
			_hovered_item = (icon_tex != null) and can_activate and dist < 56.0
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered_item else Control.CURSOR_ARROW
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				if icon_tex != null and can_activate and mb.position.distance_to(center) < 58.0:
					pulse_ritual()
					artifact_activated.emit()
					accept_event()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 80.0:
			return
		var fuk := ShopCraftChrome.fukusa_tint(rarity)
		var rar_col := ItemIcons.rarity_color(rarity)
		var cx := w * 0.5
		var cy := h * 0.55

		# 1. Tactile unfolded woven silk fukusa cloth (展开织锦袱纱巾：自然微折角 + 四角流苏穗)
		var mat_r := Rect2(8.0, 22.0, w - 16.0, h - 26.0)
		var ch := 10.0
		var cloth_pts := PackedVector2Array([
			Vector2(mat_r.position.x + ch, mat_r.position.y),
			Vector2(mat_r.end.x - ch, mat_r.position.y),
			Vector2(mat_r.end.x, mat_r.position.y + ch),
			Vector2(mat_r.end.x, mat_r.end.y - ch),
			Vector2(mat_r.end.x - ch, mat_r.end.y),
			Vector2(mat_r.position.x + ch, mat_r.end.y),
			Vector2(mat_r.position.x, mat_r.end.y - ch),
			Vector2(mat_r.position.x, mat_r.position.y + ch),
		])
		var sh_pts := PackedVector2Array()
		for p in cloth_pts:
			sh_pts.append(p + Vector2(1.0, 4.0))
		draw_colored_polygon(sh_pts, Color(0.04, 0.02, 0.01, 0.46))
		var mat_bg := Color("242b38").lerp(fuk.darkened(0.32), 0.40)
		draw_colored_polygon(cloth_pts, mat_bg)
		# Soft diagonal silk fold sheen across the unfolded cloth
		var fold_sheen := PackedVector2Array([
			Vector2(mat_r.position.x + ch, mat_r.position.y),
			Vector2(mat_r.position.x + mat_r.size.x * 0.56, mat_r.position.y),
			Vector2(mat_r.position.x + mat_r.size.x * 0.34, mat_r.end.y),
			Vector2(mat_r.position.x + ch, mat_r.end.y),
		])
		draw_colored_polygon(fold_sheen, Color(1.0, 0.96, 0.88, 0.035))
		# Woven cloth micro-weave lines
		for wy in range(int(mat_r.position.y) + 7, int(mat_r.end.y) - 5, 8):
			draw_rect(Rect2(mat_r.position.x + 12.0, float(wy), mat_r.size.x - 24.0, 1.0), Color(1.0, 0.96, 0.88, 0.04))
		# Hand-stitched hem thread + braided silk corner tassels draping gently off the cloth!
		var hem_col := Color("e6c278", 0.65 if drop_highlight else 0.32)
		for sx in range(int(mat_r.position.x) + 16, int(mat_r.end.x) - 16, 10):
			draw_rect(Rect2(float(sx), mat_r.position.y + 4.0, 5.0, 1.2), hem_col)
			draw_rect(Rect2(float(sx), mat_r.end.y - 5.2, 5.0, 1.2), hem_col)
		var knot_c := Color("d6ad5e", 0.72)
		for tc_pair in [
			[Vector2(mat_r.position.x + 6.0, mat_r.position.y + 6.0), Vector2(-4.0, -3.0)],
			[Vector2(mat_r.end.x - 6.0, mat_r.position.y + 6.0), Vector2(4.0, -3.0)],
			[Vector2(mat_r.position.x + 6.0, mat_r.end.y - 6.0), Vector2(-5.0, 4.0)],
			[Vector2(mat_r.end.x - 6.0, mat_r.end.y - 6.0), Vector2(5.0, 4.0)],
		]:
			var kp: Vector2 = tc_pair[0]
			var td: Vector2 = tc_pair[1]
			draw_line(kp, kp + td, Color("b84434", 0.78), 1.6, true)
			draw_circle(kp, 2.2, knot_c)

		# Inner layered brocade silk fukusa cushion under the artifact
		var pad_r := Rect2(cx - 60.0, cy - 36.0, 120.0, 72.0)
		draw_rect(Rect2(pad_r.position + Vector2(0.0, 3.0), pad_r.size), Color(0.04, 0.02, 0.01, 0.42))
		draw_rect(pad_r, fuk.darkened(0.14))
		var dia := PackedVector2Array([
			Vector2(cx, cy - 33.0),
			Vector2(cx + 48.0, cy),
			Vector2(cx, cy + 33.0),
			Vector2(cx - 48.0, cy),
		])
		draw_colored_polygon(dia, fuk.lightened(0.06))
		draw_rect(Rect2(pad_r.position.x + 2.0, pad_r.position.y + 1.5, pad_r.size.x - 4.0, 1.5), fuk.lightened(0.32))
		draw_rect(Rect2(pad_r.position.x + 4.0, pad_r.end.y - 2.0, pad_r.size.x - 8.0, 1.0), Color(0.04, 0.02, 0.01, 0.28))

		# Warm lamp halo over resting item
		var halo_a := 0.28 + _hover_t * 0.20 + _press_pulse * 0.22 + (0.16 if drop_highlight else 0.0)
		ShopCraftChrome.draw_soft_glow(self, Vector2(cx, cy - 4.0), 64.0 + _hover_t * 10.0, Color(1.0, 0.88, 0.58, halo_a))

		# Top-left carved item title + subtle category whisper on desk above cloth
		var fh: Font = Typography.HEADING
		var fc: Font = Typography.CAPTION
		if fh != null and not item_title.is_empty():
			Typography.draw_text(self, fh, Vector2(10.0, 15.0), item_title, 16, Color("f6ebd4"))
			if fc != null and not category_label.is_empty():
				var tw := Typography.text_width(fh, item_title, 16)
				Typography.draw_text(self, fc, Vector2(18.0 + tw, 14.5), category_label, 11, Color("c4ad8b"))

		# Vertical antique rarity chop on mat left edge
		if fh != null and rarity_label.length() >= 2:
			var sr := Rect2(mat_r.position.x + 12.0, mat_r.position.y + 16.0, 24.0, 44.0)
			draw_rect(sr, Color(rar_col.r, rar_col.g, rar_col.b, 0.22))
			draw_rect(sr, Color(rar_col.r, rar_col.g, rar_col.b, 0.78), false, 1.2)
			Typography.draw_text(self, fh, Vector2(sr.position.x + 6.0, sr.position.y + 17.5), rarity_label.substr(0, 1), 11, Color("f7ecd6"))
			Typography.draw_text(self, fh, Vector2(sr.position.x + 6.0, sr.position.y + 35.5), rarity_label.substr(1, 1), 11, Color("f7ecd6"))

		# Compact stock wood tally on mat bottom-left (>= 11px floor)
		if fc != null and not stock_label.is_empty():
			var ssz := Typography.text_size(fc, stock_label, 11)
			var tr := Rect2(mat_r.position.x + 12.0, mat_r.end.y - 26.0, ssz.x + 12.0, 19.0)
			draw_rect(tr, Color(0.11, 0.08, 0.05, 0.74))
			draw_rect(Rect2(tr.position.x, tr.position.y, tr.size.x, 1.0), Color("c49c54", 0.45))
			Typography.draw_text(self, fc, Vector2(tr.position.x + 6.0, tr.position.y + 13.5), stock_label, 11, Color("f0d79e"))

		# Artifact icon resting physically on the cloth cushion (64x64 NEAREST)
		if icon_tex != null:
			var bob := sin(_t * 2.2) * 1.6 if motion_enabled else 0.0
			var hover_lift := _hover_t * 3.5 if motion_enabled else 0.0
			var pulse_sc := 1.0 + _press_pulse * 0.10
			var sh_w := lerpf(42.0, 32.0, _hover_t)
			draw_rect(Rect2(cx - sh_w * 0.5, cy + 24.0, sh_w, 5.0), Color(0.05, 0.02, 0.01, 0.50))
			var sz := 64.0 * pulse_sc
			var draw_pos := Vector2(roundf(cx - sz * 0.5), roundf(cy - sz * 0.5 - 4.0 + bob - hover_lift))
			if absf(flip_angle) > 0.01:
				draw_set_transform(Vector2(cx, cy - 4.0 + bob - hover_lift), flip_angle, Vector2(pulse_sc, pulse_sc))
				draw_texture_rect(icon_tex, Rect2(-32.0, -32.0, 64.0, 64.0), false)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_texture_rect(icon_tex, Rect2(draw_pos, Vector2(sz, sz)), false)
		elif fc != null and not empty_hint.is_empty():
			Typography.draw_centered_caption(self, Vector2(cx, cy + 4.0), mat_r.size.x - 40.0, fc, empty_hint, 12, Color("b8a890", 0.85))

		# Drop target glow whisper or subtle hover-only action whisper
		if drop_highlight and fc != null and not drop_hint.is_empty():
			var dsz := Typography.text_size(fc, drop_hint, 11)
			var dr := Rect2(cx - dsz.x * 0.5 - 8.0, mat_r.end.y - 26.0, dsz.x + 16.0, 18.0)
			draw_rect(dr, Color("4a2e18", 0.90))
			draw_rect(Rect2(dr.position.x, dr.position.y, dr.size.x, 1.2), Color("f0cb78", 0.90))
			Typography.draw_text(self, fc, Vector2(dr.position.x + 8.0, dr.position.y + 13.0), drop_hint, 11, Color("fae5ad"))
		elif _hovered_item and can_activate and fc != null and not hover_action_hint.is_empty():
			var hsz := Typography.text_size(fc, hover_action_hint, 11)
			var hr := Rect2(cx - hsz.x * 0.5 - 8.0, mat_r.end.y - 25.0, hsz.x + 16.0, 18.0)
			draw_rect(hr, Color("2e1d11", 0.86 * _hover_t))
			Typography.draw_text(self, fc, Vector2(hr.position.x + 8.0, hr.position.y + 13.0), hover_action_hint, 11, Color("f6e0ae", _hover_t))


## ── 5. 翻角手抄和纸折笺（正面仅 2~3 行，右下翘角轻点翻背看来源/套组/估价详注）─────
class FlipWashiSlip extends Control:
	signal flipped_changed(is_back: bool)
	var is_back := false
	var front_body: VBoxContainer
	var back_body: VBoxContainer
	var flip_corner_btn: Button
	var flip_label_back := ""
	var flip_label_front := ""
	var has_back_content := false:
		set(value):
			has_back_content = value
			_sync_corner_btn()
	var motion_enabled := true
	var _corner_hovered := false
	var _sheet_pivot: Control
	var _front_scroll: ScrollContainer
	var _back_scroll: ScrollContainer

	func _init() -> void:
		name = "FlipWashiSlip"
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 128)
		mouse_filter = Control.MOUSE_FILTER_PASS

		_sheet_pivot = Control.new()
		_sheet_pivot.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sheet_pivot.mouse_filter = Control.MOUSE_FILTER_PASS
		_sheet_pivot.draw.connect(_draw_sheet)
		add_child(_sheet_pivot)

		var pad := MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.add_theme_constant_override("margin_left", 15)
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_top", 22)
		pad.add_theme_constant_override("margin_bottom", 34)
		pad.mouse_filter = Control.MOUSE_FILTER_PASS
		_sheet_pivot.add_child(pad)

		front_body = _make_scroll_face(pad, "FrontScroll", "FrontBody", 7, true)
		_front_scroll = front_body.get_parent() as ScrollContainer
		back_body = _make_scroll_face(pad, "BackScroll", "BackBody", 6, false)
		_back_scroll = back_body.get_parent() as ScrollContainer

		# Dedicated corner flip trigger mounted above scrolls so mouse & keyboard never get occluded!
		flip_corner_btn = Button.new()
		flip_corner_btn.name = "FlipCornerButton"
		flip_corner_btn.visible = false
		flip_corner_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		flip_corner_btn.offset_left = -74
		flip_corner_btn.offset_right = 0
		flip_corner_btn.offset_top = -32
		flip_corner_btn.offset_bottom = 0
		BagDeskChrome.style_transparent_button(flip_corner_btn)
		flip_corner_btn.mouse_entered.connect(func():
			_corner_hovered = true
			_sheet_pivot.queue_redraw())
		flip_corner_btn.mouse_exited.connect(func():
			_corner_hovered = false
			_sheet_pivot.queue_redraw())
		flip_corner_btn.pressed.connect(toggle_flip)
		_sheet_pivot.add_child(flip_corner_btn)

		resized.connect(func():
			_sheet_pivot.pivot_offset = _sheet_pivot.size * 0.5)

	func _make_scroll_face(parent: Control, scroll_name: String, body_name: String, spacing: int, shown: bool) -> VBoxContainer:
		var sc := ScrollContainer.new()
		sc.name = scroll_name
		sc.visible = shown
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		parent.add_child(sc)
		var body := VBoxContainer.new()
		body.name = body_name
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_spacing(body, spacing)
		sc.add_child(body)
		return body

	func _sync_corner_btn() -> void:
		if flip_corner_btn != null:
			flip_corner_btn.visible = has_back_content or is_back
			UI.set_copy(flip_corner_btn, flip_label_front if is_back else flip_label_back)
		if _sheet_pivot != null:
			_sheet_pivot.queue_redraw()

	func reset_to_front() -> void:
		UIMotion.kill_tween(self, &"bag_slip_flip")
		is_back = false
		if _front_scroll != null:
			_front_scroll.scroll_vertical = 0
		if _back_scroll != null:
			_back_scroll.scroll_vertical = 0
		_sync_face_visibility()
		_sync_corner_btn()
		_sheet_pivot.scale = Vector2.ONE
		_sheet_pivot.queue_redraw()

	func toggle_flip() -> void:
		if not has_back_content and not is_back:
			return
		var next_back := not is_back
		UIMotion.kill_tween(self, &"bag_slip_flip")
		if not motion_enabled:
			is_back = next_back
			_sync_face_visibility()
			_sync_corner_btn()
			_sheet_pivot.queue_redraw()
			flipped_changed.emit(is_back)
			return
		_sheet_pivot.pivot_offset = _sheet_pivot.size * 0.5
		var tw := UIMotion.restart_tween(self, &"bag_slip_flip")
		tw.tween_property(_sheet_pivot, "scale:x", 0.04, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			is_back = next_back
			_sync_face_visibility()
			_sync_corner_btn()
			_sheet_pivot.queue_redraw())
		tw.tween_property(_sheet_pivot, "scale:x", 1.0, 0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		flipped_changed.emit(next_back)

	func _sync_face_visibility() -> void:
		if _front_scroll != null:
			_front_scroll.visible = not is_back
		if _back_scroll != null:
			_back_scroll.visible = is_back

	func _draw_sheet() -> void:
		var s := _sheet_pivot.size
		if s.x < 32.0 or s.y < 32.0:
			return
		var fold := (24.0 if _corner_hovered else 18.0) if (has_back_content or is_back) else 0.0
		# Soft shadow cast onto desk wood
		var sh_pts := PackedVector2Array([
			Vector2(2.0, 4.0), Vector2(s.x + 2.0, 4.0),
			Vector2(s.x + 2.0, s.y - fold + 4.0), Vector2(s.x - fold + 2.0, s.y + 4.0),
			Vector2(2.0, s.y + 4.0),
		])
		_sheet_pivot.draw_colored_polygon(sh_pts, Color(0.04, 0.02, 0.01, 0.42))
		# Main warm washi slip polygon (back side slightly warmer tea-aged tone)
		var paper_col := Color("ede2c8") if is_back else Color("f5ecd8")
		var pts := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(s.x, 0.0),
			Vector2(s.x, s.y - fold), Vector2(s.x - fold, s.y),
			Vector2(0.0, s.y),
		])
		_sheet_pivot.draw_colored_polygon(pts, paper_col)
		UI.draw_washi_grain(_sheet_pivot, Rect2(Vector2.ZERO, s), 0.22, Color(1.0, 0.98, 0.92))
		# Top sunlit paper thickness highlight + brushed-brass horizontal paperweight (黄铜镇纸)
		_sheet_pivot.draw_rect(Rect2(0.0, 0.0, s.x, 1.5), Color(1.0, 0.99, 0.95, 0.72))
		var pw_w := minf(124.0, s.x * 0.34)
		var pw_r := Rect2((s.x - pw_w) * 0.5, 4.0, pw_w, 7.0)
		_sheet_pivot.draw_rect(Rect2(pw_r.position + Vector2(1.5, 2.5), pw_r.size), Color(0.18, 0.12, 0.06, 0.28))
		_sheet_pivot.draw_rect(pw_r, Color("a98038"))
		_sheet_pivot.draw_rect(Rect2(pw_r.position.x + 2.0, pw_r.position.y + 1.0, pw_r.size.x - 4.0, 2.0), Color("f2d282", 0.85))
		_sheet_pivot.draw_rect(Rect2(pw_r.position.x, pw_r.end.y - 1.4, pw_r.size.x, 1.4), Color("6b4d1d", 0.78))
		_sheet_pivot.draw_circle(pw_r.get_center(), 3.0, Color("c99e48"))
		_sheet_pivot.draw_circle(pw_r.get_center() + Vector2(-0.8, -0.8), 1.2, Color("fff0c0", 0.85))
		# Delicate hand-ruled vertical ink margin line on left edge + traditional horizontal washi guide rules
		_sheet_pivot.draw_rect(Rect2(7.0, 14.0, 1.0, s.y - 26.0), Color(0.68, 0.24, 0.18, 0.24 if not is_back else 0.36))
		for ry in range(40, int(s.y) - 24, 24):
			_sheet_pivot.draw_rect(Rect2(14.0, float(ry), s.x - 28.0, 1.0), Color(0.48, 0.36, 0.24, 0.07))
		# Quiet faded vermilion antiquary mon-crest watermark at bottom-left corner so airy space feels intentional
		if s.y > 96.0:
			var seal_r := Rect2(14.0, s.y - 28.0, 18.0, 18.0)
			var seal_c := Color(0.68, 0.24, 0.18, 0.20 if not is_back else 0.26)
			_sheet_pivot.draw_rect(seal_r, seal_c, false, 1.1)
			var sc := seal_r.get_center()
			var mon := PackedVector2Array([
				sc + Vector2(0.0, -5.0), sc + Vector2(5.0, 0.0),
				sc + Vector2(0.0, 5.0), sc + Vector2(-5.0, 0.0),
			])
			_sheet_pivot.draw_colored_polygon(mon, Color(seal_c.r, seal_c.g, seal_c.b, seal_c.a * 0.72))
			_sheet_pivot.draw_circle(sc, 1.6, paper_col)

		# Curled bottom-right page flap inviting player to flip for provenance details
		if fold > 1.0:
			var curl_shadow := PackedVector2Array([
				Vector2(s.x - fold - 3.0, s.y),
				Vector2(s.x - fold, s.y - fold - 2.0),
				Vector2(s.x, s.y - fold + 2.0),
				Vector2(s.x - fold, s.y),
			])
			_sheet_pivot.draw_colored_polygon(curl_shadow, Color(0.18, 0.12, 0.07, 0.24))
			var curl_pts := PackedVector2Array([
				Vector2(s.x - fold, s.y),
				Vector2(s.x - fold, s.y - fold),
				Vector2(s.x, s.y - fold),
			])
			_sheet_pivot.draw_colored_polygon(curl_pts, Color("dfd0b0") if not _corner_hovered else Color("e9d8b5"))
			_sheet_pivot.draw_line(Vector2(s.x - fold, s.y), Vector2(s.x, s.y - fold), Color(0.45, 0.34, 0.22, 0.35), 1.0)
			var fc: Font = Typography.CAPTION
			if fc != null:
				var flbl := flip_label_front if is_back else flip_label_back
				if not flbl.is_empty():
					var tw := Typography.text_width(fc, flbl, 11)
					var tc := Color("8b3326") if _corner_hovered else Color("7d6b54")
					Typography.draw_text(_sheet_pivot, fc, Vector2(s.x - fold - tw - 7.0, s.y - 7.0), flbl, 11, tc)


## ── 6. 案角拴绳钱囊（拖拽入囊或二段轻点寄售，替代机械大按钮，完整保持 icon/text 契约）──
class DrawstringPouchProp extends MotionGuard.HoverButton:
	var armed := false:
		set(value):
			if armed != value:
				armed = value
				if motion_enabled and MotionGuard.visible(self):
					set_process(true)
				queue_redraw()
	var drop_highlight := false
	var unit_total_text := ""
	var idle_label := ""
	var drop_hint := ""
	var _bounce := 0.0

	func _init() -> void:
		name = "QuickSellButton"
		custom_minimum_size = Vector2(126, 52)
		icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		BagDeskChrome.style_transparent_button(self)

	func set_drop_highlight(active: bool) -> void:
		if drop_highlight != active:
			drop_highlight = active
			if motion_enabled and MotionGuard.visible(self):
				set_process(true)
			queue_redraw()

	func trigger_bounce() -> void:
		if motion_enabled and MotionGuard.visible(self):
			_bounce = 1.0
			_sync_playback()
		queue_redraw()

	func _hover_target() -> float:
		return 1.0 if (is_hovered() or armed or drop_highlight) else 0.0

	func _sync_playback() -> void:
		var need := motion_enabled and MotionGuard.visible(self) and (absf(_hover_t - _hover_target()) > 0.002 or _bounce > 0.0)
		set_process(need)

	func _process(delta: float) -> void:
		var target := _hover_target()
		var nh := lerpf(_hover_t, target, minf(1.0, delta * 14.0))
		var dirty := absf(nh - _hover_t) > 0.002
		_hover_t = nh
		if _bounce > 0.0:
			_bounce = maxf(0.0, _bounce - delta * 4.5)
			dirty = true
		if dirty:
			queue_redraw()
		else:
			_hover_t = target
			set_process(false)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var sq := sin(_bounce * PI) * 3.0 if motion_enabled else 0.0
		var bag_cx := 28.0
		var bag_cy := h * 0.56 + sq * 0.4

		if drop_highlight or armed or _hover_t > 0.08:
			var gc := Color(0.86, 0.28, 0.20, 0.34) if armed else Color(0.95, 0.78, 0.38, 0.28 * _hover_t + (0.20 if drop_highlight else 0.0))
			ShopCraftChrome.draw_soft_glow(self, Vector2(bag_cx, bag_cy), 28.0, gc)

		# Grounded shadow on desk wood
		draw_circle(Vector2(bag_cx, bag_cy + 14.0), 15.0, Color(0.04, 0.02, 0.01, 0.46))

		# Woven cloth drawstring pouch body (deep aizome indigo, switches warm crimson when armed!)
		var pouch_c := Color("6e2b24") if armed else Color("36465c").lerp(Color("455973"), _hover_t * 0.55)
		var neck_w := 14.0 if (drop_highlight and not armed) else (8.0 if armed else 11.0)
		var body_pts := PackedVector2Array([
			Vector2(bag_cx - neck_w * 0.5, bag_cy - 10.0),
			Vector2(bag_cx + neck_w * 0.5, bag_cy - 10.0),
			Vector2(bag_cx + 16.0 + sq, bag_cy + 4.0),
			Vector2(bag_cx + 11.0 + sq * 0.5, bag_cy + 15.0),
			Vector2(bag_cx - 11.0 - sq * 0.5, bag_cy + 15.0),
			Vector2(bag_cx - 16.0 - sq, bag_cy + 4.0),
		])
		draw_colored_polygon(body_pts, pouch_c)
		# Soft fabric fold highlight
		draw_line(Vector2(bag_cx - 7.0, bag_cy - 5.0), Vector2(bag_cx - 9.0, bag_cy + 11.0), pouch_c.lightened(0.24), 1.8)
		# Flared cloth ruffled mouth
		var mouth_pts := PackedVector2Array([
			Vector2(bag_cx - neck_w * 0.72, bag_cy - 17.0),
			Vector2(bag_cx + neck_w * 0.72, bag_cy - 17.0),
			Vector2(bag_cx + neck_w * 0.5, bag_cy - 10.0),
			Vector2(bag_cx - neck_w * 0.5, bag_cy - 10.0),
		])
		draw_colored_polygon(mouth_pts, pouch_c.lightened(0.12))
		# Braided hemp drawstring cord + tiny brass bead
		draw_line(Vector2(bag_cx - neck_w * 0.6, bag_cy - 10.0), Vector2(bag_cx + neck_w * 0.6, bag_cy - 10.0), Color("dfc38b"), 2.0)
		draw_circle(Vector2(bag_cx + neck_w * 0.6 + 2.0, bag_cy - 9.0), 2.2, Color("d9ad54"))
		# Subtle stitched coin emblem on pouch belly
		draw_arc(Vector2(bag_cx, bag_cy + 4.0), 5.0, 0.0, TAU, 14, Color("e6c57a", 0.62), 1.2, true)
		draw_rect(Rect2(bag_cx - 1.6, bag_cy + 2.4, 3.2, 3.2), Color("e6c57a", 0.58))

		# Hanging wooden/washi consignment tag beside pouch (clear amount + gold icon, or confirm state!)
		var tag_r := Rect2(48.0, 9.0, w - 50.0, h - 18.0)
		draw_rect(Rect2(tag_r.position + Vector2(0.0, 2.0), tag_r.size), Color(0.04, 0.02, 0.01, 0.38))
		var tag_bg := Color("8d2b20") if armed else Color("2c1e15").lerp(Color("3b291c"), _hover_t * 0.7)
		draw_rect(tag_r, tag_bg)
		draw_rect(Rect2(tag_r.position.x, tag_r.position.y, tag_r.size.x, 1.5), Color("e6b868", 0.72 if (armed or drop_highlight) else 0.38))
		# Cord linking pouch to tag
		draw_line(Vector2(bag_cx + neck_w * 0.6, bag_cy - 9.0), Vector2(tag_r.position.x + 2.0, tag_r.get_center().y), Color("d4b375", 0.75), 1.2)

		var fc: Font = Typography.HEADING if armed else Typography.CAPTION
		if fc != null:
			if drop_highlight and not armed and not drop_hint.is_empty():
				Typography.draw_centered_caption(self, Vector2(tag_r.get_center().x, tag_r.get_center().y + 4.0), tag_r.size.x - 8.0, fc, drop_hint, 11, Color("fae5ad"))
			elif armed:
				Typography.draw_centered_caption(self, Vector2(tag_r.get_center().x, tag_r.get_center().y + 4.0), tag_r.size.x - 8.0, fc, text, 11, Color("fff3dc"))
			elif not unit_total_text.is_empty():
				# Gold amount with gold coin icon AFTER the number (matching shop_bag contract)
				var g_sz := Typography.text_size(fc, unit_total_text, 12)
				var ico := icon
				var ico_w := 13.0 if ico != null else 0.0
				var total_w := g_sz.x + (ico_w + 4.0 if ico != null else 0.0)
				var sx := tag_r.get_center().x - total_w * 0.5
				Typography.draw_text(self, fc, Vector2(sx, tag_r.get_center().y + 4.0), unit_total_text, 12, Color("f4d58d"))
				if ico != null:
					draw_texture_rect(ico, Rect2(roundf(sx + g_sz.x + 4.0), roundf(tag_r.get_center().y - 6.5), 13.0, 13.0), false)
			elif not idle_label.is_empty():
				Typography.draw_centered_caption(self, Vector2(tag_r.get_center().x, tag_r.get_center().y + 4.0), tag_r.size.x - 8.0, fc, idle_label, 11, Color("9d8a72"))


## ── 7. 案角万屋小铜铃（替代右上角「商铺 ›」文字钮，轻拨摇晃响铃入铺）─────────────
class ShopBellProp extends MotionGuard.HoverButton:
	var tag_text := ""
	var _sway := 0.0
	var _ring_t := 0.0

	func _init() -> void:
		name = "GoShopButton"
		custom_minimum_size = Vector2(54, 52)
		BagDeskChrome.style_transparent_button(self)

	func ring() -> void:
		if motion_enabled:
			_ring_t = 1.0
			_sync_playback()
		queue_redraw()

	func _hover_target() -> float:
		return 1.0 if is_hovered() else 0.0

	func _sync_playback() -> void:
		var need := motion_enabled and MotionGuard.visible(self) and (is_hovered() or absf(_hover_t - _hover_target()) > 0.002 or _ring_t > 0.0)
		set_process(need)

	func _process(delta: float) -> void:
		var target := _hover_target()
		var nh := lerpf(_hover_t, target, minf(1.0, delta * 14.0))
		var dirty := absf(nh - _hover_t) > 0.002 or is_hovered()
		_hover_t = nh
		if is_hovered() or _ring_t > 0.0:
			_sway += delta * (18.0 if _ring_t > 0.0 else 7.5)
		if _ring_t > 0.0:
			_ring_t = maxf(0.0, _ring_t - delta * 2.4)
			dirty = true
		if dirty:
			queue_redraw()
		else:
			_hover_t = target
			set_process(false)

	func _draw() -> void:
		var cx := size.x * 0.5
		var amp := (4.5 * _ring_t + 1.8 * _hover_t) if motion_enabled else 0.0
		var dx := sin(_sway) * amp
		if _hover_t > 0.05 or _ring_t > 0.05:
			ShopCraftChrome.draw_soft_glow(self, Vector2(cx, 20.0), 22.0, Color(1.0, 0.84, 0.44, 0.25 * _hover_t + 0.28 * _ring_t))
		# Soft cast shadow on desk
		draw_circle(Vector2(cx + dx * 0.5, 31.0), 11.0, Color(0.04, 0.02, 0.01, 0.42))
		# Red braided hanging knot at top
		draw_line(Vector2(cx, 4.0), Vector2(cx + dx * 0.6, 12.0), Color("c43b2c"), 2.0)
		draw_circle(Vector2(cx, 5.0), 2.5, Color("d44938"))
		# Brass suzu bell dome
		var bc := Vector2(cx + dx, 21.0)
		draw_circle(bc, 10.5, Color("a97d32"))
		draw_circle(bc - Vector2(2.0, 2.5), 6.5, Color("e5be6c", 0.72))
		draw_line(Vector2(bc.x - 9.0, bc.y + 1.0), Vector2(bc.x + 9.0, bc.y + 1.0), Color("5e4016"), 1.6)
		draw_circle(Vector2(bc.x, bc.y + 4.8), 2.2, Color("3a240e"))
		# Tiny hanging cedar plaque ("商铺")
		var fc: Font = Typography.CAPTION
		if fc != null and not tag_text.is_empty():
			var tr := Rect2(cx - 21.0, 34.0, 42.0, 16.0)
			draw_rect(Rect2(tr.position + Vector2(0.0, 1.5), tr.size), Color(0.04, 0.02, 0.01, 0.35))
			draw_rect(tr, Color("2e2016").lerp(Color("453020"), _hover_t))
			draw_rect(Rect2(tr.position.x, tr.position.y, tr.size.x, 1.2), Color("d9b266", 0.52 + _hover_t * 0.35))
			Typography.draw_centered_caption(self, Vector2(tr.get_center().x, tr.position.y + 12.5), tr.size.x - 4.0, fc, tag_text, 11, Color("f3e2c2"))


## ── 8. 实体朱砂圆印（极简手刻印章按钮，替代 188px 宽大长条主按钮）────────────────
class MiniHankoSealButton extends MotionGuard.HoverButton:
	var glyph_override := ""
	var seal_tone := "vermilion" # "vermilion" | "cedar" | "gold"

	func _init() -> void:
		name = "PrimarySeal"
		custom_minimum_size = Vector2(96, 46)
		BagDeskChrome.style_transparent_button(self)

	func _hover_target() -> float:
		return 1.0 if (is_hovered() and not disabled) else 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var press_y := 1.8 if button_pressed else 0.0
		var r := Rect2(2.0, 3.0 + press_y, w - 4.0, h - 6.0)
		if not disabled and _hover_t > 0.05:
			ShopCraftChrome.draw_soft_glow(self, r.get_center(), w * 0.58, Color(0.95, 0.45, 0.28, 0.26 * _hover_t))
		var ch := 4.0
		var poly := PackedVector2Array([
			Vector2(r.position.x + ch, r.position.y),
			Vector2(r.end.x - ch, r.position.y),
			Vector2(r.end.x, r.position.y + ch),
			Vector2(r.end.x, r.end.y - ch),
			Vector2(r.end.x - ch, r.end.y),
			Vector2(r.position.x + ch, r.end.y),
			Vector2(r.position.x, r.end.y - ch),
			Vector2(r.position.x, r.position.y + ch),
		])
		var sh_poly := PackedVector2Array()
		for p in poly:
			sh_poly.append(p + Vector2(0.0, 3.5 - press_y))
		draw_colored_polygon(sh_poly, Color(0.04, 0.02, 0.01, 0.52))
		var bg := Color("42352c")
		var rim := Color("7c6b5a", 0.45)
		var ink := Color("9f8f7d")
		if not disabled:
			if seal_tone == "cedar":
				bg = Color("4f3623").lerp(Color("62432c"), _hover_t)
				rim = Color("d9b266", 0.76)
				ink = Color("f6e8cc")
			elif seal_tone == "gold":
				bg = Color("865d24").lerp(Color("a1712d"), _hover_t)
				rim = Color("fae098", 0.88)
				ink = Color("fff6e0")
			else:
				bg = Color("942e22").lerp(Color("ae3a2c"), _hover_t)
				rim = Color("f0ba78", 0.82)
				ink = Color("fff4e2")
		draw_colored_polygon(poly, bg)
		# Carved stone-seal 3D bottom lip + top specular bevel + authentic recessed hanko engraving frame
		draw_rect(Rect2(r.position.x + ch, r.end.y - 2.5, r.size.x - ch * 2.0, 2.5), bg.darkened(0.35))
		draw_rect(Rect2(r.position.x + ch, r.position.y, r.size.x - ch * 2.0, 2.0), rim)
		var ir := Rect2(r.position.x + 5.0, r.position.y + 5.0, r.size.x - 10.0, r.size.y - 10.0)
		draw_rect(ir, Color(ink.r, ink.g, ink.b, 0.34 if not disabled else 0.16), false, 1.1)
		var fh: Font = Typography.HEADING
		if fh != null:
			var lbl := glyph_override if not glyph_override.is_empty() else text
			Typography.draw_centered_caption(self, Vector2(r.get_center().x, r.get_center().y + 5.0), r.size.x - 16.0, fh, lbl, 13, ink)


## ── 8b. 穿红绳削角木札通行令牌（替代矩形外域跳转按钮：商铺寄售 / 锻造坊 / 远征）──
class WoodPassToken extends MotionGuard.HoverButton:
	func _init() -> void:
		name = "ContextPassToken"
		custom_minimum_size = Vector2(82, 36)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		BagDeskChrome.style_transparent_button(self)

	func _hover_target() -> float:
		return 1.0 if is_hovered() else 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var press_y := 1.2 if button_pressed else 0.0
		var r := Rect2(8.0, 3.0 + press_y, w - 10.0, h - 6.0)
		var pts := PackedVector2Array([
			Vector2(r.position.x + 4.0, r.position.y),
			Vector2(r.end.x - 7.0, r.position.y),
			Vector2(r.end.x, r.get_center().y),
			Vector2(r.end.x - 7.0, r.end.y),
			Vector2(r.position.x + 4.0, r.end.y),
			Vector2(r.position.x, r.end.y - 4.0),
			Vector2(r.position.x, r.position.y + 4.0),
		])
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0.0, 2.5 - press_y))
		draw_colored_polygon(sh, Color(0.04, 0.02, 0.01, 0.44))
		var bg := Color("4a3322").lerp(Color("5d412b"), _hover_t)
		draw_colored_polygon(pts, bg)
		draw_line(pts[0], pts[1], Color("d4ac64", 0.52 + _hover_t * 0.28), 1.4, true)
		# Drilled wooden pass eyelet + crimson silk cord loop on left!
		var hole := Vector2(r.position.x + 7.0, r.get_center().y)
		draw_arc(hole + Vector2(-5.0, 0.0), 5.5, 0.4, TAU - 0.4, 14, Color("b83c2e", 0.90), 1.8, true)
		draw_circle(hole, 2.4, Color("20130c"))
		draw_arc(hole, 2.5, 0.0, TAU, 10, Color("c49a50", 0.72), 1.0, true)
		var fc: Font = Typography.CAPTION
		if fc != null:
			Typography.draw_centered_caption(self, Vector2(r.position.x + 12.0 + (r.size.x - 16.0) * 0.5, r.get_center().y + 4.0), r.size.x - 18.0, fc, text, 11, Color("f4e4c4"))


## ── 9. 拖拽随鼠浮影（器物拿起时高落差投影 + 弹簧微倾）────────────────────────────
class BagDragGhost extends Control:
	var icon_tex: Texture2D
	var active := false
	var _pos := Vector2.ZERO
	var _target := Vector2.ZERO
	var _tilt := 0.0

	func _init() -> void:
		name = "BagDragGhost"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_anchors_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)

	func _sync_playback() -> void:
		set_process(active and MotionGuard.visible(self))

	func start_drag(tex: Texture2D, local_pos: Vector2) -> void:
		icon_tex = tex
		_pos = local_pos
		_target = local_pos
		_tilt = 0.0
		active = true
		visible = true
		_sync_playback()
		queue_redraw()

	func update_pos(local_pos: Vector2) -> void:
		_target = local_pos
		queue_redraw()

	func end_drag() -> void:
		active = false
		visible = false
		set_process(false)

	func _process(delta: float) -> void:
		if not active:
			return
		var prev := _pos
		_pos = _pos.lerp(_target, minf(1.0, delta * 24.0))
		var vx := (_pos.x - prev.x) / maxf(0.008, delta)
		_tilt = lerpf(_tilt, clampf(vx * 0.00028, -0.22, 0.22), minf(1.0, delta * 14.0))
		queue_redraw()

	func _draw() -> void:
		if not active or icon_tex == null:
			return
		# Soft high-elevation desk shadow below lifted artifact
		ShopCraftChrome.draw_soft_glow(self, _pos + Vector2(6.0, 22.0), 26.0, Color(0.03, 0.02, 0.01, 0.48))
		draw_set_transform(_pos - Vector2(0.0, 8.0), _tilt, Vector2(1.12, 1.12))
		draw_texture_rect(icon_tex, Rect2(-26.0, -26.0, 52.0, 52.0), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## ── 10. 案头专属器物仪式动效层（流砂 / 青烟 / 木屑 / 鼓纹 / 金丝 / 入囊弧线）───────
class BagRitualFx extends Control:
	var motion_enabled := true:
		set(value):
			motion_enabled = value
			if not motion_enabled:
				_particles.clear()
				_rings.clear()
				_arcs.clear()
				set_process(false)
				queue_redraw()
	var _particles: Array[Dictionary] = []
	var _rings: Array[Dictionary] = []
	var _arcs: Array[Dictionary] = []

	func _init() -> void:
		name = "BagRitualFx"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_anchors_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)

	func _sync_playback() -> void:
		var has_fx := not (_particles.is_empty() and _rings.is_empty() and _arcs.is_empty())
		set_process(motion_enabled and MotionGuard.visible(self) and has_fx)

	func play_ritual(kind: String, origin: Vector2, dest := Vector2.ZERO, icon_tex: Texture2D = null) -> void:
		if not motion_enabled:
			return
		match kind:
			"sand":
				for i in range(18):
					var ang := randf_range(-0.5, 0.5)
					_particles.append({
						"pos": origin + Vector2(randf_range(-10.0, 10.0), randf_range(-18.0, -4.0)),
						"vel": Vector2(ang * 24.0, randf_range(38.0, 74.0)),
						"life": 0.0, "max_life": randf_range(0.55, 0.95),
						"size": randf_range(2.0, 3.6), "col": Color("f4d27c"), "grav": 40.0,
					})
				_rings.append({"pos": origin, "r0": 14.0, "r1": 56.0, "life": 0.0, "max_life": 0.52, "col": Color("f0cb72")})
			"incense":
				for i in range(14):
					_particles.append({
						"pos": origin + Vector2(randf_range(-8.0, 8.0), randf_range(-14.0, -4.0)),
						"vel": Vector2(randf_range(-10.0, 14.0), randf_range(-44.0, -24.0)),
						"life": 0.0, "max_life": randf_range(0.85, 1.35),
						"size": randf_range(4.0, 7.5), "col": Color("d9e4e8", 0.55), "grav": -8.0, "wobble": randf_range(0.0, TAU),
					})
				_rings.append({"pos": origin + Vector2(0.0, -8.0), "r0": 6.0, "r1": 42.0, "life": 0.0, "max_life": 0.65, "col": Color("f29d52")})
			"wood":
				for i in range(14):
					var a := randf_range(0.0, TAU)
					var spd := randf_range(38.0, 86.0)
					_particles.append({
						"pos": origin + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
						"vel": Vector2(cos(a), sin(a)) * spd,
						"life": 0.0, "max_life": randf_range(0.45, 0.78),
						"size": randf_range(2.5, 4.5), "col": Color("dfb97c") if i % 2 == 0 else Color("a57444"), "grav": 95.0,
					})
			"temper":
				for i in range(16):
					var a := randf_range(0.0, TAU)
					var spd := randf_range(42.0, 96.0)
					_particles.append({
						"pos": origin,
						"vel": Vector2(cos(a), sin(a)) * spd,
						"life": 0.0, "max_life": randf_range(0.42, 0.72),
						"size": randf_range(2.2, 3.8), "col": Color("ffbe63") if i % 2 == 0 else Color("e85c38"), "grav": 45.0,
					})
				_rings.append({"pos": origin, "r0": 10.0, "r1": 62.0, "life": 0.0, "max_life": 0.45, "col": Color("f49346")})
			"drum":
				_rings.append({"pos": origin, "r0": 10.0, "r1": 74.0, "life": 0.0, "max_life": 0.50, "col": Color("d94534")})
				_rings.append({"pos": origin, "r0": 6.0, "r1": 52.0, "life": 0.0, "max_life": 0.36, "col": Color("f2cb72")})
			"curio", "keepsake", "sparkle":
				var rc := Color("f2cd74") if kind == "curio" else Color("e05e4a")
				_rings.append({"pos": origin, "r0": 10.0, "r1": 48.0, "life": 0.0, "max_life": 0.48, "col": rc})
				for i in range(10):
					var a := float(i) * (TAU / 10.0)
					_particles.append({
						"pos": origin + Vector2(cos(a), sin(a)) * 12.0,
						"vel": Vector2(cos(a), sin(a)) * randf_range(18.0, 42.0),
						"life": 0.0, "max_life": randf_range(0.42, 0.68),
						"size": randf_range(2.0, 3.4), "col": Color("fae6a8"), "grav": -6.0,
					})
			"pouch_drop":
				if icon_tex != null and dest != Vector2.ZERO:
					_arcs.append({"p0": origin, "p1": dest, "tex": icon_tex, "life": 0.0, "max_life": 0.34})
				for i in range(12):
					var a := randf_range(-PI * 0.9, -PI * 0.1)
					_particles.append({
						"pos": dest if dest != Vector2.ZERO else origin,
						"vel": Vector2(cos(a), sin(a)) * randf_range(40.0, 82.0),
						"life": 0.0, "max_life": randf_range(0.45, 0.72),
						"size": randf_range(2.5, 4.0), "col": Color("fae082"), "grav": 130.0,
					})
		_sync_playback()
		queue_redraw()

	func _process(delta: float) -> void:
		for i in range(_particles.size() - 1, -1, -1):
			var p: Dictionary = _particles[i]
			p.life = float(p.life) + delta
			if float(p.life) >= float(p.max_life):
				_particles.remove_at(i)
				continue
			var v: Vector2 = p.vel
			v.y += float(p.get("grav", 0.0)) * delta
			if p.has("wobble"):
				v.x += sin(float(p.life) * 5.0 + float(p.wobble)) * 14.0 * delta
			p.vel = v
			p.pos = (p.pos as Vector2) + v * delta
		for i in range(_rings.size() - 1, -1, -1):
			var r: Dictionary = _rings[i]
			r.life = float(r.life) + delta
			if float(r.life) >= float(r.max_life):
				_rings.remove_at(i)
		for i in range(_arcs.size() - 1, -1, -1):
			var a: Dictionary = _arcs[i]
			a.life = float(a.life) + delta
			if float(a.life) >= float(a.max_life):
				_arcs.remove_at(i)
		if _particles.is_empty() and _rings.is_empty() and _arcs.is_empty():
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		for r: Dictionary in _rings:
			var u := clampf(float(r.life) / float(r.max_life), 0.0, 1.0)
			var rad := lerpf(float(r.r0), float(r.r1), 1.0 - pow(1.0 - u, 2.0))
			var col: Color = r.col
			col.a *= (1.0 - u) * 0.85
			draw_arc(r.pos, rad, 0.0, TAU, 28, col, lerpf(2.6, 0.8, u), true)
		for a: Dictionary in _arcs:
			var u := clampf(float(a.life) / float(a.max_life), 0.0, 1.0)
			var p0: Vector2 = a.p0
			var p1: Vector2 = a.p1
			var mid := p0.lerp(p1, u)
			mid.y -= sin(u * PI) * 52.0
			var sz := lerpf(48.0, 16.0, u)
			var tex: Texture2D = a.tex
			if tex != null:
				draw_texture_rect(tex, Rect2(mid - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), false, Color(1, 1, 1, 1.0 - u * 0.45))
		for p: Dictionary in _particles:
			var u := clampf(float(p.life) / float(p.max_life), 0.0, 1.0)
			var col: Color = p.col
			col.a *= (1.0 - u)
			var sz := float(p.size) * (1.0 - u * 0.35)
			var pos: Vector2 = p.pos
			draw_rect(Rect2(roundf(pos.x - sz * 0.5), roundf(pos.y - sz * 0.5), sz, sz), col)


## 鉴物台右栏顶沿空木面的官方登记 16px「查图鉴」小书印按钮。
static func build_codex_jump_button(on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.name = "BagCodexJump"
	btn.visible = false
	btn.flat = true
	btn.set_meta("ui_custom_feedback", true)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -34
	btn.offset_right = -10
	btn.offset_top = -1
	btn.offset_bottom = 21
	UI.set_copy(btn, "")
	btn.accessibility_name = GameText.codex_ui("codex_v10.whisper.codex_book")
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("focus", UI.focus_ring())
	btn.set_meta("book_hovered", false)
	btn.draw.connect(func():
		var hovered := bool(btn.get_meta("book_hovered", false))
		var s := btn.size
		if hovered:
			btn.draw_rect(Rect2(Vector2.ZERO, s), Color("e6c278", 0.16))
			btn.draw_rect(Rect2(0.0, s.y - 1.5, s.x, 1.5), Color("e6c278", 0.65))
		var tex := UIIcons.texture_at("book", 16, &"dark")
		if tex != null:
			var pos := Vector2(roundf((s.x - 16.0) * 0.5), roundf((s.y - 16.0) * 0.5))
			btn.draw_texture_rect(tex, Rect2(pos, Vector2(16.0, 16.0)), false, Color("f6e4be") if hovered else Color("d8c5a3", 0.86)))
	btn.mouse_entered.connect(func():
		btn.set_meta("book_hovered", true)
		btn.queue_redraw())
	btn.mouse_exited.connect(func():
		btn.set_meta("book_hovered", false)
		btn.queue_redraw())
	btn.pressed.connect(on_pressed)
	return btn


## 按图鉴物品 ID 解析行囊槽位 key 与目标分类（兼容资材 / 物品 / 药油 / 刀铭）。
static func resolve_slot_by_item_id(slots: Array, iid: String, category := "") -> Dictionary:
	var target_cat := category
	var resolved_key := "item:" + iid
	for sl in slots:
		var sd: Dictionary = sl
		var sid := String(sd.get("id", ""))
		var icon_id := String(sd.get("icon_id", ""))
		if sid == iid or icon_id == iid or ("oil_" + sid) == iid or ("ins_" + sid) == iid:
			resolved_key = String(sd.get("key", resolved_key))
			if target_cat.is_empty():
				target_cat = String(sd.get("category", "all"))
			break
	return {"key": resolved_key, "category": target_cat}
