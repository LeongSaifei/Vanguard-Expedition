extends RefCounted
## 行囊与商铺界面回归测试：
## 34 枚 32×32 像素物品图集 + bag/shop 通用图标、CampDock 顶栏「行囊」与街景「商铺」入口、
## 零 OptionButton、行囊分类切换与二段寄售、商铺三工位/顶沿吊签互斥/铃子浮卡、Esc 逐层收回与减动效同步。

const GameScene = preload("res://scenes/ui/game_view.tscn")
const Model = preload("res://scripts/models/game_model.gd")
const Controller = preload("res://scripts/controllers/game_controller.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


class MemorySaves extends RefCounted:
	var warning := ""
	var writable := true
	var data := {}
	func read() -> Dictionary: return {}
	func write(state: Dictionary) -> Error:
		data = state.duplicate(true)
		return OK
	func latest_reset_backup() -> String: return ""


class MemoryPrefs extends RefCounted:
	func read() -> Dictionary: return {}
	func write(_v: Dictionary) -> Error: return OK


func _count_option_buttons(node: Node) -> int:
	var n := 1 if node is OptionButton else 0
	for child in node.get_children():
		n += _count_option_buttons(child)
	return n


func _count_scroll_containers(node: Node) -> int:
	var n := 1 if node is ScrollContainer else 0
	for child in node.get_children():
		n += _count_scroll_containers(child)
	return n


func _simulate_drag(target: Control, from_pos: Vector2, to_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from_pos
	target._gui_input(press)
	var mid := InputEventMouseMotion.new()
	mid.position = from_pos.lerp(to_pos, 0.5)
	target._gui_input(mid)
	var move := InputEventMouseMotion.new()
	move.position = to_pos
	target._gui_input(move)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = to_pos
	target._gui_input(rel)


func run(tree: SceneTree, check: Callable) -> void:
	# 1. 全套图标完整性校验（通用 bag/shop SVG + 42 枚 32×32 像素物品图集，含 8 件四时风物）
	check.call(UI.icon("bag") != null and UI.icon("shop") != null, "bag_shop ui: universal bag and shop SVG icons resolve")
	var all_icons_ok := true
	for icon_id: String in ItemIcons.SLOTS.keys():
		var tex := ItemIcons.texture(icon_id)
		if tex == null or tex.get_width() != 32 or tex.get_height() != 32:
			all_icons_ok = false
	check.call(all_icons_ok and ItemIcons.SLOTS.size() >= 46, "bag_shop ui: all 46 bespoke 32x32 pixel item icons (incl. 4 linkage & 8 seasonal) resolve cleanly")

	var model := Model.new()
	model.state.camp = 6
	model.state.gold = 12000
	model.state.wood = 200
	for mk: String in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 80
	BagShop.add_item(model.state, "sandglass", 2)
	BagShop.add_item(model.state, "uji_tea_box", 2)
	BagShop.add_item(model.state, "recruit_invite", 1)
	BagShop.add_item(model.state, "celadon_censer", 3)
	BagShop.add_item(model.state, "sakura_mochi", 2)
	BagShop.add_item(model.state, "sakura_branch_fan", 1)

	var ctrl := Controller.new(model, MemorySaves.new(), MemoryPrefs.new())
	var ui: Control = GameScene.instantiate()
	tree.root.add_child(ui)
	ctrl.attach_view(ui, false)
	await tree.process_frame

	# 2. CampDock 5 建筑对称格局 + 本阵庭院内「商铺」与檐廊「商铺」入口
	check.call(ui.nav.has("bag") and ui.nav.bag.visible, "bag_shop ui: CampDock top bar exposes Bag entry")
	check.call(not ui.camp_dock.has_node("Shop") and ui.camp_dock.has_node("Forge/Plaque/Content/Caption") and ui.camp_dock.get_node("Forge/Plaque/Content/Caption").text == "锻造坊",
		"bag_shop ui: CampDock keeps clean symmetrical 5-building skyline without standalone Shop shed")
	check.call(ui.pages.camp._hotspot_buttons.has("shop") and ui.pages.camp.shop_panel == ui.pages.shop,
		"bag_shop ui: CampPage courtyard mounts permanent Shop stall hotspot and embeds ShopPage as unified 5th sub-room")
	check.call(ui.pages.has("bag") and ui.pages.has("shop"), "bag_shop ui: BagPage and ShopPage are mounted")

	# 3. 行囊页面测试：分类切换、零 OptionButton、二段快捷寄售、1120×700 宽不超界 (#42)
	ui._navigate("bag")
	await tree.process_frame
	check.call(ui.active_page == "bag" and ui.pages.bag.visible, "bag_shop ui: navigates to BagPage")
	var desk_col: Control = ui.pages.bag.find_child("AppraisalDesk", true, false) as Control
	var chest_col_node: Control = ui.pages.bag.find_child("PaulowniaChest", true, false) as Control
	check.call(BagShop.CATEGORY_ORDER.size() == 10 and ui.pages.bag.cat_buttons.size() == 10
		and ui.pages.bag.get_combined_minimum_size().x <= 1120.0
		and desk_col != null and desk_col.get_global_rect().end.x <= 1120.0
		and chest_col_node != null and ui.pages.bag.chest_body.get_global_rect().end.x <= desk_col.get_global_rect().position.x + 1.0
		and ui.pages.bag.lamp_prop.get_global_rect().end.x <= 1120.0
		and ui.pages.bag.shop_bell_btn.get_global_rect().end.x <= 1120.0,
		"bag_shop ui #42: BagPage with 10 category tabs fits cleanly within 1120px canvas without clipping AppraisalDesk")
	check.call(ui.pages.bag.find_child("GoItemCodexButton", true, false) == null
		and ui.pages.bag.find_child("GoShopButton", true, false) != null,
		"bag_shop ui: header links to the shop")
	check.call(_count_option_buttons(ui.pages.bag) == 1, "bag_shop ui: only the shared unit selector is an OptionButton in BagPage")
	check.call(ui.pages.bag.grid_container.get_child_count() > 6, "bag_shop ui: BagPage renders cubby grid with items")
	ui.pages.bag.step_category(1)
	await tree.process_frame
	check.call(ui.pages.bag.active_category == "materials", "bag_shop ui: Q/E category stepping switches bag tab")
	check.call(ui.pages.bag.cat_buttons["materials"].text == BagShop.CATEGORY_LABELS["materials"],
		"bag_shop ui: category labels omit counts")
	ui.pages.bag._select_category("curios")
	await tree.process_frame
	check.call(ui.pages.bag.quick_sell_btn.visible and ui.pages.bag.quick_sell_btn.icon != null
		and ui.pages.bag.quick_sell_btn.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"bag_shop ui: quick-sell quote places the gold icon after the amount")
	ui.pages.bag.quick_sell_btn.pressed.emit()
	await tree.process_frame
	check.call(ui.pages.bag.quick_sell_btn.text.begins_with("确认寄售") and ui.pages.bag.quick_sell_btn.text.ends_with("×1")
		and ui.pages.bag.quick_sell_btn.icon == null,
		"bag_shop ui: quick-sell confirmation shows one item without a quote icon")
	check.call(ui.pages.bag.handle_escape(), "bag_shop ui: Escape disarms quick-sell confirmation first")

	# 4. 商铺页面测试：统一本阵第5子厅嵌入、实景特写案台、双轨拖拽、挂铃换货、边缘直切、铃子浮卡与减动效
	ui._navigate("shop")
	await tree.process_frame
	check.call(ui.active_page == "camp" and ui.pages.camp.active_drawer == "shop" and ui.pages.shop.visible, "bag_shop ui: navigates to ShopPage as unified 5th Camp sub-room")
	check.call(not ui.pages.shop.is_drawer_open(), "bag_shop ui: ShopPage enters panoramic interior by default")
	check.call(ui.pages.shop.get_node_or_null("VerandaDock") == null
		and ui.pages.shop.get_node_or_null("StationEaveBar") == null
		and ui.pages.shop.get_node_or_null("MerchantFolio") == null,
		"bag_shop ui: panoramic shop removes legacy bottom bar, top station tab bar and right folio box")

	var shop_stage = ui.pages.shop.stage
	for st_key: String in ["daily", "staples", "sell"]:
		var hotspot: Rect2 = shop_stage._to_screen_rect(shop_stage.HOTSPOTS[st_key].rect)
		var motion := InputEventMouseMotion.new()
		motion.position = hotspot.get_center()
		if st_key == "sell":
			motion.position.y = hotspot.end.y - 4.0
		shop_stage._gui_input(motion)
		await tree.process_frame
		var slip: Rect2 = shop_stage._hover_slip.get_rect()
		check.call(shop_stage._hover_slip.visible and shop_stage._hover_lbl.text == shop_stage.HOTSPOTS[st_key].label
			and absf(slip.end.y - (hotspot.position.y - 8.0)) <= 1.0
			and absf(slip.get_center().x - hotspot.get_center().x) <= 1.0,
			"bag_shop ui: hover slip prefers above and stays centered on " + st_key)
	shop_stage.mouse_exited.emit()
	check.call(not shop_stage._hover_slip.visible, "bag_shop ui: leaving the shop stage hides the hover slip")

	var shop_page = ui.pages.shop
	var closeup = shop_page.closeup_stage
	for st_key: String in ["daily", "staples", "sell"]:
		shop_page.open_station(st_key)
		await tree.process_frame
		check.call(shop_page.active_station == st_key and shop_page.drawer.visible and closeup.visible,
			"bag_shop ui: opens physical close-up tabletop for " + st_key)
		check.call(shop_page.get_node_or_null("StationEaveBar") == null and _count_scroll_containers(shop_page) == 0,
			"bag_shop ui: zero top text tabs and zero ScrollContainer in ShopPage " + st_key)
		check.call(_count_option_buttons(shop_page) == 1,
			"bag_shop ui: one shared quantity unit selector in ShopPage " + st_key)

	# 4a. 常备百货三层满墙陈列（零滚动条）+ 容积上限说明 + 份数调整
	BagShop.add_item(model.state, "timber_bundle", BagShop.MAX_STACK - 1)
	shop_page.present(model.snapshot())
	shop_page.open_station("staples")
	closeup.select_staple("timber_bundle")
	closeup.adjust_quantity(1)
	await tree.process_frame
	check.call(closeup.item_slot_rects().size() == 13 and not closeup.has_scrollbar(),
		"bag_shop ui: staples 3-tier cedar shelves display all 13 goods at once without scrollbar")
	var offer_description: RichTextLabel = closeup.offer_description_label()
	check.call(offer_description != null
		and str(offer_description.get("source_text")).contains("[[icon:wood]]")
		and offer_description.get_parsed_text().contains(str(BagShop.wood_bundle_amount(int(model.state.camp)))),
		"bag_shop ui: timber bundle renders the wood icon and the current camp's exact payout")
	var bulk_quote := model.availability("shop_buy_staple", "timber_bundle@5")
	check.call(not bulk_quote.ok and not String(bulk_quote.reason).is_empty()
		and closeup.primary_seal_button().disabled
		and closeup.note_reason_label().source_text.contains(String(bulk_quote.reason))
		and closeup.primary_seal_source_text().ends_with("[[icon:gold]] %d" % int(bulk_quote.gold_cost))
		and closeup.primary_seal_button().has_meta(&"_level_copy"),
		"bag_shop ui: a bulk purchase above capacity explains the block and renders its price icon natively via LevelCopy")
	check.call(closeup.note_reason_label().size.x >= 160.0
		and closeup._note_panel.get_rect().end.y <= closeup._note_rect.end.y + 1.0,
		"bag_shop ui #57: WashiAppraisalNote gives NoteReason full width without redundant spacer or vertical overflow")
	check.call(closeup.adjust_quantity(-1), "bag_shop ui: stepping quantity down updates staple count")
	await tree.process_frame
	check.call(not closeup.primary_seal_button().disabled and not closeup.note_reason_label().visible
		and closeup.primary_seal_button().get_global_rect().end.x >= closeup._note_panel.get_global_rect().end.x - 20.0
		and closeup.primary_seal_source_text().ends_with("[[icon:gold]] %d" % int(model.availability("shop_buy_staple", "timber_bundle@1").gold_cost)),
		"bag_shop ui: reducing the order to fit the remaining space enables checkout")

	var quantity_entry: LineEdit = closeup.find_child("QuantityValue", true, false)
	var unit_selector: OptionButton = closeup.find_child("QuantityUnit", true, false)
	unit_selector.select(1)
	quantity_entry.text = "1.5"
	quantity_entry.text_changed.emit(quantity_entry.text)
	check.call(closeup.staple_qty == 1500 and closeup.primary_seal_button().disabled,
		"custom 1.5k parses as 1500 and refuses an order over available stock")
	unit_selector.select(0)
	quantity_entry.text = "0.5"
	quantity_entry.text_changed.emit(quantity_entry.text)
	check.call(closeup.staple_qty == 0 and closeup.primary_seal_button().disabled,
		"fractional single units are refused")
	quantity_entry.text = "1"
	quantity_entry.text_changed.emit(quantity_entry.text)
	BagShop.remove_item(model.state, "timber_bundle", BagShop.MAX_STACK - 1)

	# 4b. 日替特惠摊：暖帘五字字形统一校验 + 实物拖入黑漆托盘成交 + 挂 5 铜钱招财福铃换货 + 边缘相邻器物直切
	var plaque_font: FontFile = load("res://assets/fonts/runtime/plaque_calligraphy.res")
	var noren_glyphs_ok := true
	for g_raw in ShopCraftChrome.NorenValance.GLYPHS:
		var gs := String(g_raw)
		if gs.is_empty() or not plaque_font.has_char(gs.unicode_at(0)):
			noren_glyphs_ok = false
	check.call(noren_glyphs_ok and ShopCraftChrome.NorenValance.GLYPHS.size() == 5,
		"bag_shop ui: all 5 Noren glyphs exist natively in plaque_calligraphy without fallback font mismatch")

	shop_page.open_station("daily")
	await tree.process_frame
	check.call(shop_page.get_active_station() == "daily" and shop_page.is_station_open()
		and closeup.get_active_station() == "daily" and not closeup.get_selected_key().is_empty(),
		"bag_shop ui: unified public station & selection query APIs report active close-up state")
	var gold_before_buy := int(model.state.gold)
	var daily_rects: Array[Rect2] = closeup.item_slot_rects()
	check.call(daily_rects.size() >= 1, "bag_shop ui: daily close-up mounts physical item pedestals")
	if not daily_rects.is_empty():
		_simulate_drag(closeup, daily_rects[0].get_center(), closeup.tray_drop_rect().get_center())
		await tree.process_frame
	check.call(int(model.state.gold) < gold_before_buy,
		"bag_shop ui: dragging a daily offer onto the lacquer tray completes purchase")
	var restock_used_before := int(model.snapshot().shop.restock.used)
	check.call(closeup.trigger_bell_restock(), "bag_shop ui: pulling hanging 5-coin brass lucky bell triggers restock")
	await tree.process_frame
	check.call(int(model.snapshot().shop.restock.used) == restock_used_before + 1,
		"bag_shop ui: hanging lucky bell restock increments daily restock usage")

	# Edge-peek station switching (right edge prop -> next station)
	var peeks: Dictionary = closeup.peek_rects()
	var right_peek: Dictionary = peeks.get("right", {})
	var expected_next := String(right_peek.get("station", ""))
	if not expected_next.is_empty():
		var peek_click := InputEventMouseButton.new()
		peek_click.button_index = MOUSE_BUTTON_LEFT
		peek_click.pressed = true
		peek_click.position = (right_peek.rect as Rect2).get_center()
		closeup._gui_input(peek_click)
		var peek_up := InputEventMouseButton.new()
		peek_up.button_index = MOUSE_BUTTON_LEFT
		peek_up.pressed = false
		peek_up.position = peek_click.position
		closeup._gui_input(peek_up)
		await tree.process_frame
	check.call(shop_page.get_active_station() == expected_next,
		"bag_shop ui: clicking edge-peeking adjacent prop switches stations seamlessly")

	# 4c. 寄售柜台：拖物上黄铜天平左盘称重估价，再点右盘金堆成交 + 8 号格不吞翻页折角 (#57) + 空寄售列表安全复位
	BagShop.add_item(model.state, "gold_leaf_fan", 1)
	BagShop.add_item(model.state, "ancient_mirror", 1)
	BagShop.add_item(model.state, "makie_inro", 1)
	BagShop.add_item(model.state, "maple_comb", 1)
	shop_page.present(model.snapshot())
	shop_page.open_station("sell")
	await tree.process_frame
	var sell_rects_paged: Array[Rect2] = closeup.item_slot_rects()
	check.call(sell_rects_paged.size() == 9 and closeup._sell_total_pages() >= 2
		and not sell_rects_paged[8].intersects(closeup._cloth_corner_rect),
		"bag_shop ui #57: sell slot 8 does not intersect folded cloth page-turn corner")
	var corner_pt: Vector2 = closeup._cloth_corner_rect.get_center()
	var corner_hov := InputEventMouseMotion.new()
	corner_hov.position = corner_pt
	closeup._gui_input(corner_hov)
	check.call(closeup._hover_zone == "cloth_corner" and closeup._hover_slot_idx == -1,
		"bag_shop ui #57: hovering folded cloth corner targets cloth_corner instead of slot 8")
	var corner_dn := InputEventMouseButton.new()
	corner_dn.button_index = MOUSE_BUTTON_LEFT
	corner_dn.pressed = true
	corner_dn.position = corner_pt
	closeup._gui_input(corner_dn)
	var corner_up := InputEventMouseButton.new()
	corner_up.button_index = MOUSE_BUTTON_LEFT
	corner_up.pressed = false
	corner_up.position = corner_pt
	closeup._gui_input(corner_up)
	await tree.process_frame
	check.call(closeup.sell_page == 1, "bag_shop ui #57: clicking folded cloth corner turns sell cloth page")
	closeup._gui_input(corner_dn)
	closeup._gui_input(corner_up)
	await tree.process_frame
	var gold_before_sell := int(model.state.gold)
	var sell_rects: Array[Rect2] = closeup.item_slot_rects()
	if sell_rects.size() >= 2:
		_simulate_drag(closeup, sell_rects[1].get_center(), closeup.scale_left_pan_rect().get_center())
		await tree.process_frame
	var sell_click := InputEventMouseButton.new()
	sell_click.button_index = MOUSE_BUTTON_LEFT
	sell_click.pressed = true
	sell_click.position = closeup.scale_right_pan_rect().get_center()
	closeup._gui_input(sell_click)
	var sell_up := InputEventMouseButton.new()
	sell_up.button_index = MOUSE_BUTTON_LEFT
	sell_up.pressed = false
	sell_up.position = sell_click.position
	closeup._gui_input(sell_up)
	await tree.process_frame
	check.call(int(model.state.gold) > gold_before_sell,
		"bag_shop ui: dragging onto the brass scale and tapping the gold pan completes sale")
	var empty_sell_snap: Dictionary = model.snapshot()
	empty_sell_snap["shop"]["sell_rows"] = []
	shop_page.present(empty_sell_snap)
	await tree.process_frame
	check.call(closeup.get_selected_key().is_empty() and closeup.primary_seal_button().disabled,
		"bag_shop ui: empty sell_rows clears selection and disables checkout cleanly")
	shop_page.present(model.snapshot())
	await tree.process_frame

	check.call(shop_page.handle_escape() and not shop_page.is_drawer_open(),
		"bag_shop ui: Escape closes active close-up tabletop")

	var market_snapshot: Dictionary = model.snapshot()
	market_snapshot["camp_hub"]["caravan_active"] = true
	shop_page.present(market_snapshot)
	var cart: Rect2 = shop_stage._to_screen_rect(shop_stage.CART_RECT)
	var merchant_point := cart.position + cart.size * Vector2(0.17, 0.55)
	var cargo_point := cart.position + cart.size * Vector2(0.72, 0.63)
	check.call(shop_page.has_caravan_station() and shop_stage._hit_test(merchant_point) == "caravan"
		and shop_stage._hit_test(cargo_point) == "caravan", "bag_shop ui: both merchant and cart open the market stall")
	var cart_click := InputEventMouseButton.new()
	cart_click.position = cargo_point
	cart_click.button_index = MOUSE_BUTTON_LEFT
	cart_click.pressed = true
	shop_stage._gui_input(cart_click)
	check.call(shop_page.active_station == "caravan" and closeup.visible,
		"bag_shop ui: cart opens caravan close-up wagon bed")
	shop_page.present(model.snapshot())
	check.call(not shop_page.is_drawer_open() and not closeup.visible
		and shop_stage._hit_test(shop_stage._to_screen_rect(shop_stage.CART_RECT).get_center()).is_empty(),
		"bag_shop ui: ending market day closes the close-up stage and removes the cart hotspot")

	shop_page._open_osuzu_card()
	await tree.process_frame
	check.call(shop_page.quick_menu.is_open and shop_page.quick_menu.current_npc_id == "innkeeper_osuzu" and shop_page.quick_menu.current_venue_id == "shop",
		"bag_shop ui: Osuzu opens unified CampNpcQuickMenu for shop venue")
	check.call(not shop_page.quick_menu.perk_badge_text.is_empty(),
		"bag_shop ui: Osuzu QuickMenu displays shop perk badge")
	check.call(shop_page.stage.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and shop_page.stage._overlay.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"bag_shop ui: ShopStage & overlay use crisp TEXTURE_FILTER_NEAREST")
	shop_page.quick_menu.interact_requested.emit("innkeeper_osuzu", "venue:shop")
	await tree.process_frame
	check.call(not shop_page.stage.current_bubble_text().is_empty(),
		"bag_shop ui: Osuzu shop interaction renders overhead speech bubble")
	check.call(shop_page.handle_escape() and not shop_page.quick_menu.is_open,
		"bag_shop ui: Escape closes Osuzu QuickMenu cleanly")

	shop_page.set_motion_enabled(false)
	check.call(not shop_page.stage.motion_enabled and not closeup.motion_enabled,
		"bag_shop ui: reduced motion disables both shop stage and close-up tabletop animation")

	# 5. 行囊「信物」分页：生效总加成摘要 + 信物丝绦点击精准聚焦 (#49) + 拜访挚友直达本阵暖廊
	var nb_k := CampNpcs.ensure_state(model.state)
	nb_k.entries["blacksmith_genzo"] = {"met": true, "bond": 300}
	nb_k.entries["innkeeper_osuzu"] = {"met": true, "bond": 300}
	model.execute("npc_interact", "blacksmith_genzo@keepsake")
	model.execute("npc_interact", "innkeeper_osuzu@keepsake")
	model.execute("bag_equip_keepsake", "ks_blacksmith_genzo")
	model.execute("bag_equip_keepsake", "ks_innkeeper_osuzu")
	ui._navigate("bag")
	await tree.process_frame
	ui.pages.bag._select_category("keepsakes")
	await tree.process_frame
	var first_ks_id := String(ui.pages.bag._find_selected().get("id", ""))
	var other_ks_id := "ks_innkeeper_osuzu" if first_ks_id == "ks_blacksmith_genzo" else "ks_blacksmith_genzo"
	ui.pages.bag.keepsake_equip_bar.keepsake_focused.emit(other_ks_id)
	await tree.process_frame
	check.call(ui.pages.bag.selected_key == "ks:" + other_ks_id
		and String(ui.pages.bag._find_selected().get("id", "")) == other_ks_id,
		"bag_shop ui #49: clicking equipped keepsake on obi rack focuses exact ks:<id> slot")
	ui.pages.bag.keepsake_equip_bar.keepsake_focused.emit("ks_blacksmith_genzo")
	await tree.process_frame
	check.call(ui.pages.bag.keepsake_bonus_lbl.visible and ui.pages.bag.keepsake_bonus_lbl.text.contains("强化省金"),
		"bag_shop ui: BagPage keepsakes bar displays live active keepsake bonus summary")
	var visit_btn := ui.pages.bag.washi_body.find_child("VisitKeepsakeFriendBtn", true, false) as Button
	check.call(visit_btn != null and visit_btn.visible,
		"bag_shop ui: BagPage keepsake appraisal slip exposes quiet Visit Friend button")
	if visit_btn != null:
		visit_btn.pressed.emit()
		await tree.process_frame
	check.call(ui.active_page == "camp" and ui.pages.camp.active_drawer == "neighbors",
		"bag_shop ui: clicking Visit Friend jumps directly from BagPage keepsake to CampPage Veranda")

	# 6. 床之间珍玩陈设条、珍藏锁、未阅点与全游 5 处静默就地联动校验
	BagShop.add_item(model.state, "brocade_tea_jar", 1)
	BagShop.add_item(model.state, "reroll_talisman", 2)
	BagShop.add_item(model.state, "recruit_invite", 2)
	BagShop.add_item(model.state, "fortune_omamori", 2)
	model.changed.emit()
	await tree.process_frame

	ui._navigate("bag")
	await tree.process_frame
	ui.pages.bag.select_item_by_id("brocade_tea_jar", "curios")
	await tree.process_frame
	check.call(ui.pages.bag.curio_display_bar.visible, "bag_shop ui: Tokonoma CurioDisplayStrip is visible in curios tab")
	check.call(not BagShop.is_item_unseen(model.state, "brocade_tea_jar"), "bag_shop ui: select_item_by_id clears unseen dot")
	ui.pages.bag.primary_seal_btn.pressed.emit()
	await tree.process_frame
	check.call(BagShop.is_curio_displayed(model.state, "brocade_tea_jar") and not ui.pages.bag.quick_sell_btn.visible,
		"bag_shop ui: PrimarySeal displays curio in Tokonoma and protects single copy from quick-sell")
	ui.pages.bag.lock_item_btn.pressed.emit()
	await tree.process_frame
	check.call(BagShop.is_item_locked(model.state, "brocade_tea_jar") and ui.pages.bag.lock_item_btn.text == "已锁",
		"bag_shop ui: lock button toggles item lock cleanly")

	# 6a-ext. 俯视旅人案几沉浸交互校验：GPU 光影联动、翻角折笺、旅灯三档彩蛋、拖拽陈设与减动效
	var bag_p = ui.pages.bag
	bag_p.apply_environment_context({
		"daylight": Vector3(0.0, 0.25, 0.85),
		"season": 2,
		"rain_rate": 0.6,
		"snow_rate": 0.0,
		"weather_category": "rain",
		"weather_label": "小雨",
	})
	check.call(bag_p.desk_mat != null and float(bag_p.desk_mat.get_shader_parameter("night_weight")) > 0.8
		and float(bag_p.desk_mat.get_shader_parameter("rain_weight")) > 0.5,
		"bag_shop ui: BagPage desk lighting shader tracks live camp night & rain atmosphere")
	var lv0: int = bag_p.lamp_prop.lamp_level
	bag_p.lamp_prop.pressed.emit()
	check.call(bag_p.lamp_prop.lamp_level == (lv0 + 1) % 3,
		"bag_shop ui: tapping traveler oil lamp cycles wick brightness cleanly")
	check.call(bag_p.flip_slip != null and not bag_p.flip_slip.is_back and bag_p.flip_slip.has_back_content,
		"bag_shop ui: appraisal slip starts on concise front face with flip-corner provenance available")
	bag_p.set_motion_enabled(false)
	bag_p.flip_slip.toggle_flip()
	check.call(bag_p.flip_slip.is_back and bag_p.washi_back.get_child_count() >= 2,
		"bag_shop ui: flipping washi slip reveals provenance & appraisal rows on back face")
	check.call(bag_p.handle_escape() and not bag_p.flip_slip.is_back,
		"bag_shop ui: Escape turns flipped washi slip cleanly back to front face")
	# Physical drag-to-Tokonoma check (dragging celadon_censer onto curio_display_bar displays it)
	bag_p.select_item_by_id("celadon_censer", "curios")
	await tree.process_frame
	var censer_slot: Dictionary = bag_p._find_selected()
	bag_p._begin_drag(censer_slot, Vector2(200, 200))
	var rack_drop: Vector2 = bag_p._to_local(bag_p.curio_display_bar.get_global_rect().get_center())
	bag_p._finish_drag(rack_drop)
	await tree.process_frame
	check.call(BagShop.is_curio_displayed(model.state, "celadon_censer"),
		"bag_shop ui: dragging a curio onto the miniature Tokonoma alcove displays it directly")
	# Curio set hierarchy check: active set seal sits on Tokonoma top beam, bonus strip stays pure numeric, partner cubby shows gold diamond
	check.call(bag_p.curio_display_bar.active_set_names.has("茶席清赏")
		and not bag_p.curio_bonus_lbl.text.contains("茶席清赏")
		and bag_p.curio_bonus_lbl.text.contains("营地产出"),
		"bag_shop ui: active curio set plaque is separated from pure numeric Tokonoma bonus strip")
	var partner_marked := false
	var self_not_partner := true
	for c in bag_p.grid_container.get_children():
		if String(c.get("item_name")) == "锦纹茶罐" and bool(c.get("is_set_partner")):
			partner_marked = true
		if String(c.get("item_name")) == "青瓷香炉" and bool(c.get("is_set_partner")):
			self_not_partner = false
	check.call(partner_marked and self_not_partner,
		"bag_shop ui: selecting a curio subtly marks its set partner cubby without marking itself")
	var back_labels := []
	for lbl in bag_p.washi_back.find_children("*", "Label", true, false):
		back_labels.append((lbl as Label).text)
	var back_joined := "\n".join(back_labels)
	check.call(back_joined.contains("茶席清赏") and back_joined.contains("锦纹茶罐") and back_joined.contains("共鸣"),
		"bag_shop ui: back-face curio set block separates set title, member tags and pure resonance effect")
	# Physical Tokonoma diorama: seasonal scroll sync + two-step click (focus -> second click removes)
	bag_p.apply_environment_context({"season": 2, "daylight": Vector3(0.0, 0.3, 0.6), "rain_rate": 0.4})
	check.call(bag_p.curio_display_bar.season == 2 and bag_p.curio_display_bar.entries.size() >= 2,
		"bag_shop ui: Tokonoma diorama syncs live season & renders placed curio pedestals")
	bag_p.select_item_by_id("brocade_tea_jar", "curios")
	await tree.process_frame
	bag_p.curio_display_bar.curio_focused.emit("celadon_censer")
	await tree.process_frame
	check.call(bag_p.selected_key == "item:celadon_censer" and BagShop.is_curio_displayed(model.state, "celadon_censer"),
		"bag_shop ui: first tap on Tokonoma curio focuses it on fukusa without removing")
	bag_p.curio_display_bar.curio_remove_requested.emit("celadon_censer")
	await tree.process_frame
	check.call(not BagShop.is_curio_displayed(model.state, "celadon_censer"),
		"bag_shop ui: second tap or drag-off removes focused curio from Tokonoma")
	# Physical Keepsake Obi diorama: reduced motion freezes pendulum sway cleanly
	bag_p._select_category("keepsakes")
	await tree.process_frame
	bag_p.set_motion_enabled(true)
	bag_p.keepsake_equip_bar.impulse_slot(0, 2.0)
	bag_p.set_motion_enabled(false)
	check.call(not bag_p.keepsake_equip_bar.motion_enabled and absf(float(bag_p.keepsake_equip_bar._angles[0])) < 0.001,
		"bag_shop ui: reduced motion freezes Keepsake Obi cord pendulum sway cleanly")
	bag_p._select_category("curios")
	bag_p.set_motion_enabled(true)
	# Unified interface, FlipCornerButton accessibility, accurate hover whisper, mid-drag tick resilience & reset_session
	check.call(bag_p.flip_slip.flip_corner_btn != null and bag_p.flip_slip.flip_corner_btn.visible and bag_p.flip_slip.flip_corner_btn.focus_mode == Control.FOCUS_ALL,
		"bag_shop ui: FlipCornerButton sits unobstructed above ScrollContainer with keyboard focus")
	bag_p.select_item_by_id("brocade_tea_jar", "curios")
	await tree.process_frame
	check.call(bag_p.appraisal_mat.hover_action_hint == bag_p.primary_seal_btn.text and bag_p.appraisal_mat.hover_action_hint != "轻放启封",
		"bag_shop ui: AppraisalMatProp hover whisper matches exact curio primary seal action")
	# Mid-drag background camp tick preserves lifted state cleanly
	var drag_slot: Dictionary = bag_p._find_selected()
	bag_p._begin_drag(drag_slot, Vector2(260, 260))
	bag_p.present(model.snapshot())
	var lifted_found := false
	for c in bag_p.grid_container.get_children():
		if bool(c.get("is_lifted")):
			lifted_found = true
	check.call(lifted_found and bag_p._dragging,
		"bag_shop ui: background snapshot refresh mid-drag preserves lifted cubby state")
	bag_p._cancel_drag()
	# Drag-out from Tokonoma alcove lifts ghost & removes when released outside alcove
	bag_p._begin_diorama_drag_out("curio", "brocade_tea_jar", UIIcons.texture_at(ItemIcons.id_for("brocade_tea_jar"), 48), bag_p.curio_display_bar.get_global_rect().get_center())
	check.call(bag_p.drag_ghost.active and bag_p.curio_display_bar.lifted_id == "brocade_tea_jar",
		"bag_shop ui: dragging curio off Tokonoma shows BagDragGhost and dims pedestal")
	bag_p._finish_diorama_drag_out(Vector2(100, 300))
	await tree.process_frame
	check.call(not BagShop.is_curio_displayed(model.state, "brocade_tea_jar") and not bag_p.drag_ghost.active,
		"bag_shop ui: dropping dragged-out curio outside Tokonoma removes it cleanly")
	# Re-display brocade_tea_jar and verify reset_session() cleans transient bag state
	bag_p.flip_slip.toggle_flip()
	bag_p.reset_session()
	check.call(bag_p.active_category == "all" and not bag_p.flip_slip.is_back and bag_p._sell_armed_key.is_empty(),
		"bag_shop ui: reset_session clears flipped slip, category & transient state cleanly")
	bag_p.finish_session_reset(model.snapshot())

	# 6a-v2.5. 闲趣小物双轨陈设、床之间自适应收展、3 组小物套组、铃子眉批、同心红线结筛选、理匣与清重校验
	BagShop.add_item(model.state, "trinket_crooked_iron_pony", 3, false)
	BagShop.add_item(model.state, "trinket_rare_windbell", 2, false)
	BagShop.add_item(model.state, "trinket_rare_miniforge", 1, false)
	BagShop.add_item(model.state, "red_string_knot", 1, false)
	model.changed.emit()
	await tree.process_frame
	bag_p.select_item_by_id("trinket_crooked_iron_pony")
	await tree.process_frame
	check.call(bag_p.active_category == "trinkets" and not bag_p.curio_display_bar.visible and bag_p.ambient_strip.visible,
		"bag_shop ui: regular non-displayable trinket auto-collapses Tokonoma to DeskStillLife")
	var tr_back_txt := ""
	for lbl in bag_p.washi_back.find_children("*", "Label", true, false):
		tr_back_txt += "\n" + (lbl as Label).text
	check.call(tr_back_txt.contains("铃子眉批") and tr_back_txt.contains("边角料"),
		"bag_shop ui: trinket back-face renders Osuzu margin quote cleanly")
	# Regifting triggers RegiftReplySlip (multiline stays above FlipCornerButton & DeskPropRow) and Esc dismisses it (#57)
	bag_p.primary_seal_btn.pressed.emit()
	await tree.process_frame
	check.call(bag_p.reply_slip != null and bag_p.reply_slip.visible,
		"bag_shop ui: regifting a trinket surfaces handwritten RegiftReplySlip reaction")
	bag_p.show_action_reply("innkeeper_osuzu", "这枚小物件收在木匣里真是越看越欢喜，明儿一早我便摆到柜台最显眼处，好让往来客商都瞧瞧这手艺！")
	await tree.process_frame
	var slip_wrap_node: Control = bag_p.flip_slip.get_parent() as Control
	var flip_btn_rect: Rect2 = bag_p.flip_slip.flip_corner_btn.get_global_rect()
	var reply_rect: Rect2 = bag_p.reply_slip.get_global_rect()
	var front_scroll_node: ScrollContainer = bag_p.flip_slip.find_child("FrontScroll", true, false) as ScrollContainer
	var back_scroll_node: ScrollContainer = bag_p.flip_slip.find_child("BackScroll", true, false) as ScrollContainer
	check.call(reply_rect.end.y <= flip_btn_rect.position.y + 0.5
		and reply_rect.end.y <= slip_wrap_node.get_global_rect().end.y + 0.5
		and reply_rect.position.y >= slip_wrap_node.get_global_rect().position.y - 0.5,
		"bag_shop ui #57: multiline RegiftReplySlip grows upward without overlapping FlipCornerButton or DeskPropRow")
	check.call(front_scroll_node != null and back_scroll_node != null
		and front_scroll_node.get_global_rect().end.y <= flip_btn_rect.position.y + 0.5,
		"bag_shop ui #57: FlipWashiSlip scroll area clears 32px FlipCornerButton cleanly")
	front_scroll_node.scroll_vertical = 32
	back_scroll_node.scroll_vertical = 48
	bag_p.flip_slip.reset_to_front()
	check.call(front_scroll_node.scroll_vertical == 0 and back_scroll_node.scroll_vertical == 0,
		"bag_shop ui #57: FlipWashiSlip.reset_to_front() resets both FrontScroll and BackScroll scroll_vertical")
	check.call(bag_p.handle_escape() and not bag_p.reply_slip.visible,
		"bag_shop ui: Escape dismisses visible RegiftReplySlip cleanly")
	# Displayable rare trinket expands Tokonoma, exposes click-accessible display pass, Tokonoma base click (#57), marks set partner & focuses accurately
	bag_p.select_item_by_id("trinket_rare_miniforge")
	await tree.process_frame
	bag_p.curio_display_bar.curio_place_requested.emit(0)
	await tree.process_frame
	check.call(BagShop.is_curio_displayed(model.state, "trinket_rare_miniforge"),
		"bag_shop ui #57: clicking empty Tokonoma pedestal places selected displayable trinket")
	bag_p.curio_display_bar.curio_remove_requested.emit("trinket_rare_miniforge")
	await tree.process_frame
	bag_p.select_item_by_id("trinket_rare_windbell")
	await tree.process_frame
	check.call(bag_p.curio_display_bar.visible and bag_p.context_pass_btn.visible,
		"bag_shop ui: displayable rare trinket expands Tokonoma and exposes click-accessible display pass")
	var rare_partner_ok := false
	for c in bag_p.grid_container.get_children():
		if String(c.get("item_name")) == "百工微缩炉" and bool(c.get("is_set_partner")):
			rare_partner_ok = true
	check.call(rare_partner_ok,
		"bag_shop ui: selecting rare displayable trinket marks its trinket curio-set partner cubby")
	bag_p.context_pass_btn.pressed.emit()
	await tree.process_frame
	check.call(BagShop.is_curio_displayed(model.state, "trinket_rare_windbell"),
		"bag_shop ui: clicking display pass displays rare trinket in Tokonoma without needing drag")
	bag_p.curio_display_bar.curio_focused.emit("trinket_rare_windbell")
	await tree.process_frame
	check.call(bag_p.active_category == "trinkets" and bag_p.selected_key == "item:trinket_rare_windbell",
		"bag_shop ui: clicking a displayed rare trinket on Tokonoma focuses it inside trinkets tab")
	# Duplicate trinket clear-all two-step confirmation
	check.call(bag_p.clear_dups_btn != null and bag_p.clear_dups_btn.visible,
		"bag_shop ui: clear_dups_btn appears on trinkets tab when unlocked duplicates exist")
	bag_p.clear_dups_btn.pressed.emit()
	check.call(bag_p._clear_dups_armed_cat == "trinkets",
		"bag_shop ui: first click on clear_dups_btn arms two-step confirmation")
	bag_p.clear_dups_btn.pressed.emit()
	await tree.process_frame
	check.call(BagShop.item_qty(model.state, "trinket_crooked_iron_pony") == 1 and BagShop.item_qty(model.state, "trinket_rare_windbell") == 1,
		"bag_shop ui: second click on clear_dups_btn sells excess trinkets while keeping 1 copy each")
	# #46: Fish bulk sell button uses camp_forage.bag.sell_bulk copy instead of 清重
	var fblock := CampForage.ensure_state(model.state, model.journey_day())
	fblock.fish_bag["crucian_carp"] = 1
	fblock["fresh_fish"] = 1
	bag_p.render(model.snapshot())
	bag_p._select_category("fish")
	await tree.process_frame
	check.call(bag_p.clear_dups_btn != null and bag_p.clear_dups_btn.visible
		and bag_p.clear_dups_btn.text.contains("一键寄售凡雅鱼") and not bag_p.clear_dups_btn.text.contains("清重"),
		"bag_shop ui #46: fish bulk sell button uses camp_forage.bag.sell_bulk copy instead of 清重 (got '%s')" % bag_p.clear_dups_btn.text)
	bag_p.clear_dups_btn.pressed.emit()
	check.call(bag_p._clear_dups_armed_cat == "fish" and not bag_p.clear_dups_btn.text.contains("清重"),
		"bag_shop ui #46: armed fish bulk sell confirmation avoids 清重 copy (got '%s')" % bag_p.clear_dups_btn.text)
	bag_p._clear_dups_armed_cat = ""
	fblock.fish_bag.erase("crucian_carp")
	fblock["fresh_fish"] = 0
	bag_p.render(model.snapshot())
	await tree.process_frame
	# Red string knot filters ineligible neighbors & shows proposal seal
	bag_p.select_item_by_id("red_string_knot")
	await tree.process_frame
	check.call(bag_p.primary_seal_btn.disabled and bag_p.primary_seal_btn.text == "系红线定情",
		"bag_shop ui: red_string_knot disables proposal seal with accurate label when no neighbor is ready")
	# Chest sort toggle cycles cleanly
	bag_p._cycle_sort_mode()
	check.call(bag_p.sort_mode == 1, "bag_shop ui: chest sort chip cycles sort mode cleanly")
	bag_p.sort_mode = 0
	# Codex -> Bag keepsake jump resolves ks_* accurately
	var nb_ref := CampNpcs.ensure_state(model.state)
	nb_ref.entries["blacksmith_genzo"] = {"met": true, "bond": 300}
	model.execute("npc_interact", "blacksmith_genzo@keepsake")
	await tree.process_frame
	bag_p.select_item_by_id("ks_blacksmith_genzo")
	await tree.process_frame
	check.call(bag_p.active_category == "keepsakes" and bag_p.selected_key == "ks:ks_blacksmith_genzo",
		"bag_shop ui: select_item_by_id supports ks_* keepsakes for Codex-to-Bag direct navigation")
	var UiAudioScript = load("res://scripts/views/shared/audio/ui_audio.gd")
	var new_cues_ok := true
	for cue in ["porcelain_tap", "silk_rustle", "sand_pour", "incense_ignite", "pouch_cinch", "lamp_wick"]:
		if not (UiAudioScript.KNOWN_KINDS as Array).has(cue) or not (UiAudioScript.SHOP_VOLUME_DB as Dictionary).has(cue):
			new_cues_ok = false
	check.call(new_cues_ok, "bag_shop ui: all 6 new material/ritual procedural foley cues are registered cleanly")

	# 6a-hub. 行囊页 snapshot_domains() 含 hub 域，岁时节庆期间正确同步 camp_hub.occasion_id (#63)
	check.call(bag_p.snapshot_domains().has("hub"), "bag_shop ui #63: BagPage.snapshot_domains() declares hub domain")
	model.state.game_seconds = 14.0 * 1200.0 + 400.0 # Year 1 Spring Day 15 = hanami
	ui._navigate("expedition")
	ui._navigate("bag")
	await tree.process_frame
	check.call(bag_p._snapshot.has("camp_hub")
		and String((bag_p._snapshot.get("camp_hub", {}) as Dictionary).get("occasion_id", "")) == "hanami"
		and String(bag_p._desk_env_dict().get("occasion_id", "")) == "hanami"
		and CampNpcs.active_festival_id({}, bag_p._snapshot) == "hanami",
		"bag_shop ui #63: BagPage receives camp_hub.occasion_id through partial domain projection during festivals")

	# 6b. 远征符令挂札
	ui._navigate("expedition")
	check.call(ui.expedition.charm_prep_button != null and ui.expedition.charm_prep_button.visible,
		"bag_shop ui: TeamCharmButton remains available for fortune_omamori")

	# 6c. 居所天赋洗练符就地入口
	ui._navigate("roster")
	await tree.process_frame
	check.call(ui.talent_talisman_btn != null and ui.talent_talisman_btn.visible,
		"bag_shop ui: Residence talent block reveals quiet TalentTalismanButton when owning reroll_talisman")

	check.call(ui.pages.forge.body_host.find_child("SprinkleTemperSandButton", true, false) == null, "no retired temper sand action")

	# 6e. 本阵招贤馆招贤帖入口
	ui._navigate("camp")
	ui.pages.camp.open_drawer("visitors", true)
	await tree.process_frame
	check.call(ui.pages.camp.invite_tea_btn != null and ui.pages.camp.invite_tea_btn.visible,
		"bag_shop ui: Camp Visitors hall reveals quiet RecruitInviteButton when owning recruit_invite")

	# 6f. 商铺铃子小茶托行囊赠盒入口
	ui._navigate("shop")
	await tree.process_frame
	ui.pages.shop._open_osuzu_card()
	await tree.process_frame
	check.call(ui.pages.shop.quick_menu._bag_gift_btn != null and ui.pages.shop.quick_menu._bag_gift_btn.visible,
		"bag_shop ui: CampNpcQuickMenu reveals quiet QuickBagGiftAction when owning neighbor gift boxes")
	var osz_b0 := int(CampNpcs.entry_row(model.state, "innkeeper_osuzu").get("bond", 0))
	ui.pages.shop.quick_menu.interact_requested.emit("innkeeper_osuzu", "bag_gift:uji_tea_box")
	await tree.process_frame
	check.call(int(CampNpcs.entry_row(model.state, "innkeeper_osuzu").get("bond", 0)) > osz_b0,
		"bag_shop ui: bag_gift dispatch from CampNpcQuickMenu gifts Uji Tea Box directly")

	ctrl.dispose()
	ui.queue_free()
	await tree.process_frame
