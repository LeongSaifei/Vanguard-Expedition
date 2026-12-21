extends RefCounted
## 行囊与商铺纯模型回归测试：
## 全部物品目录、零套利边界、秘银不可买卖、日替刷新与招货上限、全消耗品/礼盒/珍玩/战利品/寄售、远征掉落与御守、v12→v13 存档迁移与白名单拒脏。

const Model = preload("res://scripts/models/game_model.gd")
const Data = preload("res://scripts/models/game_data.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const AptitudeReroll = preload("res://scripts/models/roster/aptitude_reroll.gd")


func run(check: Callable) -> void:
	_test_aptitude_reroll(check)
	_test_purchase_quotes(check)
	_test_trade_value_bounds(check)
	_test_harvest_factor_parity(check)
	_test_use_feedback(check)
	_test_sale_settlement(check)
	_test_material_sale(check)
	_test_trinket_regift_tags(check)
	_test_weather_items_and_linkages(check)
	# 1. 零套利数学守卫（满级铃子 -15% 购 / +15% 售 + 最高 25% 日替折后，购价仍严格高于售价）
	var m_arb := Model.new()
	m_arb.state.camp = 10
	m_arb.state.npc_bonds["entries"][BagShop.PROPRIETOR_NPC_ID] = {"met": true, "bond": 360}
	check.call(BagShop.proprietor_bond_level(m_arb.state) == 5, "bag_shop: max Osuzu bond reaches Lv.5")
	check.call(BagShop.buy_discount_pct(m_arb.state) == 15 and BagShop.sell_bonus_pct(m_arb.state) == 15,
		"bag_shop: Lv.5 Osuzu gives -15% buy and +15% sell bonus")

	var no_arb := true
	for entry: Dictionary in BagShop.ITEMS:
		var iid := String(entry.id)
		var min_buy := BagShop.item_buy_price(m_arb.state, iid, 25)
		var max_sell := BagShop.item_sell_price(m_arb.state, iid)
		if min_buy <= max_sell:
			no_arb = false
	for pack: Dictionary in BagShop.DAILY_MAT_PACKS:
		var mat_id := String(pack.mat)
		var pack_buy := BagShop.buy_price_of(m_arb.state, int(pack.base_price), 25)
		var pack_sell := BagShop.material_sell_price(m_arb.state, mat_id) * int(pack.qty)
		if pack_buy <= pack_sell:
			no_arb = false
	check.call(no_arb, "bag_shop: zero buy->sell arbitrage across every registered item and 6 material packs at max discount")

	# 2. 秘银神圣稀缺：不可寄售，且日替特惠永不出现秘银
	check.call(not BagShop.MATERIAL_SELL_BASE.has("metal"), "bag_shop: Mithril is excluded from shop sell table")
	var no_metal_daily := true
	for day in range(1, 30):
		var offers := BagShop._roll_daily_offers(m_arb.state, day, 0)
		for row: Dictionary in offers:
			if String(row.target_id) == "metal":
				no_metal_daily = false
	check.call(no_metal_daily, "bag_shop: daily offers never sell Mithril across 29 camp days")

	# 3. 购买常备、日替与手摇招货
	var m := Model.new()
	m.state.camp = 6
	m.state.gold = 20000
	m.state.wood = 100
	for mk: String in ["iron", "hide", "dust", "ash", "amber"]:
		m.state.materials[mk] = 40

	var snap0 := m.snapshot()
	var daily_offers: Array = snap0.shop.daily
	check.call(daily_offers.size() == BagShop.DAILY_OFFER_COUNT, "bag_shop: rolls 4 daily discounted offers")
	var g_before := int(m.state.gold)
	check.call(bool(m.execute("shop_buy_daily", "0").ok), "bag_shop: buys daily slot 0 offer")
	check.call(int(m.state.gold) < g_before, "bag_shop: daily purchase deducts gold")

	check.call(bool(m.execute("shop_restock", "").ok), "bag_shop: manual restock succeeds and increments count")
	check.call(int(m.state.shop.restock_count) == 1, "bag_shop: restock counter increments cleanly")

	# 4. 采买全部核心消耗品与礼盒并实测使用效果
	check.call(bool(m.execute("shop_buy_staple", "timber_bundle@2").ok), "bag_shop: buys 2 timber bundles")
	var w_before := int(m.state.wood)
	check.call(bool(m.execute("bag_use", "timber_bundle@2").ok), "bag_shop: opens 2 timber bundles")
	check.call(int(m.state.wood) == w_before + BagShop.wood_bundle_amount(6) * 2, "bag_shop: timber bundle yields exact wood")

	check.call(bool(m.execute("shop_buy_staple", "artisan_crate@1").ok), "bag_shop: buys artisan crate")
	var iron_before := m.material_amount("iron")
	check.call(bool(m.execute("bag_use", "artisan_crate@1").ok), "bag_shop: opens artisan crate")
	check.call(m.material_amount("iron") == iron_before + 4, "bag_shop: artisan crate adds +4 to all 5 exclusive materials")

	check.call(bool(m.execute("shop_buy_staple", "sandglass@1").ok), "bag_shop: buys sandglass")
	var g_sg := int(m.state.gold)
	var w_sg := int(m.state.wood)
	check.call(bool(m.execute("bag_use", "sandglass").ok), "bag_shop: uses sandglass for 30-min instant camp harvest")
	check.call(int(m.state.gold) > g_sg and int(m.state.wood) > w_sg, "bag_shop: sandglass adds gold and wood")

	check.call(bool(m.execute("shop_buy_staple", "reroll_talisman@1").ok), "bag_shop: buys reroll talisman")
	var attempt_before := int(m.talent_of("knight").get("attempt", 0))
	check.call(bool(m.execute("bag_use", "reroll_talisman@knight").ok), "bag_shop: uses reroll talisman on recruited knight")
	check.call(int(m.talent_of("knight").get("attempt", 0)) == attempt_before + 1, "bag_shop: reroll talisman increments attempt and updates member talent")

	check.call(bool(m.execute("shop_buy_staple", "whetstone_gift@1").ok), "bag_shop: buys whetstone neighbor gift")
	var genzo_before := int(CampNpcs.entry_row(m.state, "blacksmith_genzo").get("bond", 0))
	check.call(bool(m.execute("bag_use", "whetstone_gift@blacksmith_genzo").ok), "bag_shop: gifts whetstone box to Genzo")
	check.call(int(CampNpcs.entry_row(m.state, "blacksmith_genzo").get("bond", 0)) == genzo_before + 48,
		"bag_shop: artisan neighbor receives +48 bond bonus from whetstone gift")

	# 5. 御守 + 军令 + 远征结算联动与珍玩掉落
	check.call(bool(m.execute("shop_buy_staple", "fortune_omamori@1").ok), "bag_shop: buys fortune omamori")
	check.call(bool(m.execute("bag_use", "fortune_omamori").ok), "bag_shop: activates fortune omamori (3 wins)")
	check.call(bool(m.execute("shop_buy_staple", "swift_edict@1").ok), "bag_shop: buys swift edict")
	check.call(bool(m.execute("bag_use", "swift_edict").ok), "bag_shop: activates swift edict (3 wins)")
	var rw := m.grant_expedition_reward(100, 50, 0, 2, Data.DUEL_STAGE, false)
	check.call(int(rw.gold) == 135 and int(rw.wood) == 68, "bag_shop: fortune omamori boosts expedition gold/wood by +35%")
	var delivery: Dictionary = m.snapshot().camp_hub.last_spoils
	check.call(delivery.gold == 100 and delivery.wood == 50 and delivery.metals == rw.metals,
		"expedition: storehouse shows base gold and wood while the receipt includes the fortune bonus")
	check.call(not String(rw.bonus_mat).is_empty(), "bag_shop: swift edict grants bonus exclusive material on win")
	check.call(int(m.state.inventory.charms.fortune_wins) == 2 and int(m.state.inventory.charms.edict_wins) == 2,
		"bag_shop: charms decrement by 1 on expedition victory")

	# 6. 寄售出售：珍玩批量清仓保留各 1 件、材料回收、未装配刀铭出售、拒绝已装配刀铭与秘银
	BagShop.add_item(m.state, "celadon_censer", 3)
	BagShop.add_item(m.state, "gold_leaf_fan", 2)
	var g_sell := int(m.state.gold)
	check.call(bool(m.execute("shop_sell_curios_all", "").ok), "bag_shop: sells all duplicate curios in one click")
	check.call(BagShop.item_qty(m.state, "celadon_censer") == 1 and BagShop.item_qty(m.state, "gold_leaf_fan") == 1,
		"bag_shop: batch curio sell preserves 1 collectible copy of each")
	check.call(int(m.state.gold) > g_sell, "bag_shop: batch curio sell credits gold")

	check.call(not bool(m.execute("shop_sell_material", "metal@1").ok), "bag_shop: blocks selling Mithril")
	check.call(bool(m.execute("shop_sell_material", "wood@5").ok), "bag_shop: sells 5 wood for gold")

	check.call(not m.execute("shop_sell_inscription", "1").ok, "bag_shop: retired inscriptions cannot be sold")

	# 7. SaveStore v12 -> v13 平滑迁移与白名单拒脏
	var v12_raw := Data.starting_state(7)
	v12_raw["version"] = 12
	v12_raw.erase("inventory")
	v12_raw.erase("shop")
	var migrated := SaveStore.validate(v12_raw)
	check.call(not migrated.is_empty() and int(migrated.version) == SaveStore.CURRENT_VERSION,
		"bag_shop: v12 save migrates cleanly to v13")
	check.call(migrated.has("inventory") and migrated.has("shop"),
		"bag_shop: v12 migration populates default inventory and shop blocks")

	var bad_inv := migrated.duplicate(true)
	bad_inv["inventory"]["items"]["fake_hacked_item"] = 5
	check.call(SaveStore.validate(bad_inv).is_empty(), "bag_shop: SaveStore rejects unknown inventory item id")

	var bad_shop := migrated.duplicate(true)
	bad_shop["shop"]["offers"] = [{"slot": 0, "kind": "material", "target_id": "metal", "qty": 9, "base_price": 1, "discount_pct": 0, "stock": 9, "bought": 0}]
	check.call(SaveStore.validate(bad_shop).is_empty(), "bag_shop: SaveStore rejects illegal Mithril shop offer")

	# 8. 四时风物（8 件季节限定物品）+ 节庆仪式联动 + 季候风物成就闭环
	check.call(BagShop.seasonal_item_defs().size() == 8 and BagShop.seasonal_item_defs(0).size() == 2 and BagShop.seasonal_item_defs(3).size() == 2,
		"bag_shop: defines 8 seasonal items (2 per season) passing zero-arbitrage guard")
	var m_sea := Model.new()
	m_sea.state.camp = 6
	m_sea.state.gold = 5000
	m_sea.state.game_seconds = 100.0 # Year 1 Spring Day 1 (season 0)
	BagShop.add_item(m_sea.state, "sakura_mochi", 2)
	var b0 := int(CampNpcs.entry_row(m_sea.state, "innkeeper_osuzu").get("bond", 0))
	check.call(bool(m_sea.execute("bag_use", "sakura_mochi@innkeeper_osuzu").ok), "bag_shop: uses spring sakura_mochi in season")
	var b1 := int(CampNpcs.entry_row(m_sea.state, "innkeeper_osuzu").get("bond", 0))
	check.call(b1 == b0 + 52, "bag_shop: seasonal gift grants +52 bond when gifted in-season")
	m_sea.state.game_seconds = 65.0 * 1200.0 # Autumn (season 2, off-season for sakura_mochi)
	check.call(bool(m_sea.execute("bag_use", "sakura_mochi@innkeeper_osuzu").ok), "bag_shop: uses spring sakura_mochi off-season")
	var b2 := int(CampNpcs.entry_row(m_sea.state, "innkeeper_osuzu").get("bond", 0))
	check.call(b2 == b1 + 36, "bag_shop: seasonal gift falls back to +36 bond off-season")

	BagShop.add_item(m_sea.state, "osmanthus_sake", 1)
	var g_brew := int(m_sea.state.gold)
	var fw_before := int(m_sea.state.inventory.charms.fortune_wins)
	check.call(bool(m_sea.execute("bag_use", "osmanthus_sake").ok), "bag_shop: uses autumn osmanthus_sake (seasonal_brew)")
	check.call(int(m_sea.state.gold) > g_brew and int(m_sea.state.inventory.charms.fortune_wins) == fw_before + 2,
		"bag_shop: osmanthus_sake grants gold/wood harvest and +2 fortune charm wins")

	BagShop.add_item(m_sea.state, "yuzu_brazier_pack", 1)
	var w_hearth := int(m_sea.state.wood)
	check.call(bool(m_sea.execute("bag_use", "yuzu_brazier_pack").ok), "bag_shop: uses winter yuzu_brazier_pack (seasonal_hearth)")
	check.call(int(m_sea.state.wood) > w_hearth, "bag_shop: yuzu_brazier_pack yields warm timber and exclusive material")

	# Festival courtyard ritual awards matching seasonal keepsake & marks it discovered
	m_sea.state.game_seconds = 14.0 * 1200.0 + 400.0 # Year 1 Spring Day 15 = hanami
	var rit_res: Dictionary = m_sea.execute("camp_festival_ritual", "hanami")
	check.call(bool(rit_res.ok) and BagShop.item_qty(m_sea.state, "sakura_branch_fan") == 1
		and BagShop.seasonal_discovered_ids(m_sea.state).has("sakura_branch_fan"),
		"bag_shop: hanami festival ritual awards matching seasonal keepsake sakura_branch_fan")

	# Seasonal & Weather 2.0 achievements (synoptic_spells_all, seasonal_items_4, seasonal_items_all, spell_battle)
	var AchContract = preload("res://scripts/contracts/achievement_contract.gd")
	for s_entry: Dictionary in BagShop.seasonal_item_defs():
		BagShop.add_item(m_sea.state, String(s_entry.id), 1)
	m_sea.state.game_seconds = 16.0 * 1200.0 + 400.0 # Day 17 = Spring Day 17 (Sakura Blizzard synoptic spell)
	m_sea.grant_expedition_reward(100, 50, 0, 1, 1, false)
	m_sea.state.game_seconds = 115.0 * 1200.0 + 400.0 # Day 116 (past all 5 annual synoptic spells!)
	m_sea._check_achievements()
	var ach_snap: Dictionary = m_sea.snapshot().achievements
	check.call(AchContract.validate_snapshot(ach_snap).is_empty(), "achievements: snapshot with 4 seasonal/weather 2.0 achievements passes contract validation")
	var unlocked_ids: Array = m_sea.state.achievements
	check.call(unlocked_ids.has("synoptic_spells_all") and unlocked_ids.has("seasonal_items_4")
		and unlocked_ids.has("seasonal_items_all") and unlocked_ids.has("spell_battle"),
		"achievements: unlocks synoptic_spells_all, seasonal_items_4, seasonal_items_all, and secret spell_battle cleanly")

	# Extended artisan group check (all 11 工匠 receive artisan bonus from whetstone_gift) + Lv.5 keepsake hint
	var m_art := Model.new()
	m_art.state.camp = 30
	BagShop.add_item(m_art.state, "whetstone_gift", 2)
	var shinta_b0 := int(CampNpcs.entry_row(m_art.state, "forge_hand_shinta").get("bond", 0))
	var art_res := m_art.execute("bag_use", "whetstone_gift@forge_hand_shinta")
	var shinta_b1 := int(CampNpcs.entry_row(m_art.state, "forge_hand_shinta").get("bond", 0))
	check.call(BagShop.is_artisan_npc("forge_hand_shinta") and bool(art_res.ok) and shinta_b1 == shinta_b0 + 48,
		"bag_shop: extended 工匠 NPC (forge_hand_shinta) receives +48 artisan bond bonus from whetstone_gift")

	# 9. 全部物品与最高叠加折扣（24% 购 / 28% 售）零套利守卫
	var m_max := Model.new()
	m_max.state.camp = 12
	m_max.state.npc_bonds["entries"][BagShop.PROPRIETOR_NPC_ID] = {"met": true, "bond": 360}
	BagShop.add_item(m_max.state, "makie_inro", 1)
	BagShop.add_item(m_max.state, "gold_leaf_fan", 1)
	BagShop.add_item(m_max.state, "maple_comb", 1)
	m_max.state.game_seconds = 65.0 * 1200.0 # Autumn (maple_comb in season -> 2x sell bonus)
	m_max.execute("bag_display_curio", "makie_inro")
	m_max.execute("bag_display_curio", "gold_leaf_fan")
	m_max.execute("bag_display_curio", "maple_comb")
	var no_arb_max := true
	for entry: Dictionary in BagShop.ITEMS:
		var iid := String(entry.id)
		if BagShop.item_buy_price(m_max.state, iid, 25) <= BagShop.item_sell_price(m_max.state, iid):
			no_arb_max = false
	check.call(not BagShop.ITEMS.is_empty() and no_arb_max,
		"bag_shop: zero buy->sell arbitrage across every registered item even with maximum trade bonuses")

	# 10. 「床之间」珍玩陈设（最多 3 件 + 4 组共鸣 + 当令翻倍 + 最后 1 件禁售保护）
	var m_cur := Model.new()
	m_cur.state.camp = 6
	m_cur.state.game_seconds = 100.0 # Spring (season 0)
	BagShop.add_item(m_cur.state, "celadon_censer", 2)
	BagShop.add_item(m_cur.state, "brocade_tea_jar", 1)
	BagShop.add_item(m_cur.state, "sakura_branch_fan", 1)
	BagShop.add_item(m_cur.state, "ancient_mirror", 1)
	check.call(bool(m_cur.execute("bag_display_curio", "celadon_censer").ok), "bag_shop: displays 1st curio in Tokonoma")
	check.call(bool(m_cur.execute("bag_display_curio", "brocade_tea_jar").ok), "bag_shop: displays 2nd curio in Tokonoma")
	check.call(bool(m_cur.execute("bag_display_curio", "sakura_branch_fan").ok), "bag_shop: displays 3rd seasonal curio in Tokonoma")
	check.call(not bool(m_cur.execute("bag_display_curio", "ancient_mirror").ok), "bag_shop: rejects 4th displayed curio over 3-slot cap")
	var cur_bon := BagShop.curio_display_bonuses(m_cur.state)
	var set_ids: Array[String] = []
	for aset: Dictionary in cur_bon.active_sets:
		set_ids.append(String(aset.id))
	check.call(set_ids.has("tea_salon"), "bag_shop: celadon_censer + brocade_tea_jar activates tea_salon resonance")
	check.call((cur_bon.in_season_ids as Array).has("sakura_branch_fan"), "bag_shop: in-season curio doubles display effect in matching season")
	check.call(not bool(m_cur.execute("shop_sell_item", "brocade_tea_jar@1").ok), "bag_shop: displayed curio protects last 1 copy from sale")
	check.call(bool(m_cur.execute("shop_sell_item", "celadon_censer@1").ok) and BagShop.item_qty(m_cur.state, "celadon_censer") == 1,
		"bag_shop: displayed curio allows selling excess duplicate while keeping displayed copy")

	# 11. 珍藏锁（bag_toggle_lock）与未阅提示（unseen / bag_mark_seen）
	BagShop.add_item(m_cur.state, "gold_leaf_fan", 3)
	check.call(BagShop.is_item_unseen(m_cur.state, "gold_leaf_fan"), "bag_shop: newly acquired item is marked unseen")
	check.call(bool(m_cur.execute("bag_mark_seen", "gold_leaf_fan").ok) and not BagShop.is_item_unseen(m_cur.state, "gold_leaf_fan"),
		"bag_shop: bag_mark_seen clears unseen dot")
	check.call(bool(m_cur.execute("bag_toggle_lock", "gold_leaf_fan").ok) and BagShop.is_item_locked(m_cur.state, "gold_leaf_fan"),
		"bag_shop: bag_toggle_lock locks item")
	check.call(not bool(m_cur.execute("shop_sell_item", "gold_leaf_fan@1").ok), "bag_shop: locked item cannot be sold individually")
	m_cur.execute("shop_sell_curios_all", "")
	check.call(BagShop.item_qty(m_cur.state, "gold_leaf_fan") == 3, "bag_shop: locked curio is skipped by batch duplicate sell")
	check.call(bool(m_cur.execute("bag_toggle_lock", "gold_leaf_fan").ok) and not BagShop.is_item_locked(m_cur.state, "gold_leaf_fan"),
		"bag_shop: bag_toggle_lock unlocks item cleanly")

	# 12. 4 款新跨系统联动器物：刀铭省料砂 / 祈材线香 / 招贤帖 / 护油战鼓
	var m_new := Model.new()
	m_new.state.camp = 6
	m_new.state.gold = 20000
	m_new.state.wood = 200
	for mk: String in ["iron", "hide", "dust", "ash", "amber"]:
		m_new.state.materials[mk] = 100
	for retired in ["temper_sand", "war_drum_order", "field_medkit"]:
		check.call(BagShop.item_def(retired).is_empty() and not m_new.execute("bag_use", retired).ok, "bag_shop: no retired item " + retired)

	BagShop.add_item(m_new.state, "weather_incense", 4)
	var r_iron0 := m_new.material_amount("iron")
	var r_ash0 := m_new.material_amount("ash")
	var r_met0 := int(m_new.state.metals)
	check.call(bool(m_new.execute("bag_use", "weather_incense@rain:2").ok), "bag_shop: uses weather_incense x2 in rain")
	check.call(m_new.material_amount("iron") == r_iron0 + 4 and m_new.material_amount("ash") == r_ash0 + 4 and int(m_new.state.metals) == r_met0,
		"bag_shop: rain weather_incense yields iron+ash and zero mithril")
	var s_dust0 := m_new.material_amount("dust")
	var s_amb0 := m_new.material_amount("amber")
	check.call(bool(m_new.execute("bag_use", "weather_incense@snow:1").ok), "bag_shop: uses weather_incense in snow")
	check.call(m_new.material_amount("dust") == s_dust0 + 2 and m_new.material_amount("amber") == s_amb0 + 2,
		"bag_shop: snow weather_incense yields dust+amber")

	BagShop.add_item(m_new.state, "recruit_invite", 1)
	var gold_inv0 := int(m_new.state.gold)
	var free_at0 := int(m_new.state.get("talent_free_at", 0))
	var inv_res := m_new.execute("bag_use", "recruit_invite")
	var feat_slot := String(inv_res.get("featured_slot", ""))
	var feat_tal := m_new.talent_of(feat_slot) if not feat_slot.is_empty() else {}
	var feat_peak := maxf(float(feat_tal.get("hp", 0.0)), maxf(float(feat_tal.get("atk", 0.0)), float(feat_tal.get("spd", 0.0))))
	check.call(bool(inv_res.ok) and int(m_new.state.gold) == gold_inv0 and int(m_new.state.get("talent_free_at", 0)) == free_at0 and feat_peak >= 1.119,
		"bag_shop: recruit_invite refreshes lobby free without daily cooldown and guarantees >=1.12 talent candidate")


	# 13. SaveStore v14 -> v15 迁移与新字段白名单拒脏
	var v14_raw := Data.starting_state(9)
	v14_raw["version"] = 14
	v14_raw["inventory"].erase("displayed_curios")
	v14_raw["inventory"].erase("locked_items")
	v14_raw["inventory"].erase("unseen")
	v14_raw["inventory"]["charms"].erase("drum_wins")
	v14_raw["inventory"]["charms"].erase("temper_ready")
	var mig15 := SaveStore.validate(v14_raw)
	check.call(not mig15.is_empty() and int(mig15.version) == SaveStore.CURRENT_VERSION
		and mig15.inventory.has("displayed_curios") and mig15.inventory.charms.has("drum_wins") and mig15.inventory.charms.has("temper_ready"),
		"bag_shop: SaveStore migrates v14 inventory to the current save format")
	var bad_disp := mig15.duplicate(true)
	bad_disp["inventory"]["displayed_curios"] = ["timber_bundle"]
	check.call(SaveStore.validate(bad_disp).is_empty(), "bag_shop: SaveStore rejects non-curio id in displayed_curios")
	var bad_temper := mig15.duplicate(true)
	bad_temper["inventory"]["charms"]["temper_ready"] = 99
	check.call(SaveStore.validate(bad_temper).is_empty(), "bag_shop: SaveStore rejects out-of-range temper_ready")

func _test_use_feedback(check: Callable) -> void:
	var model := Model.new()
	var stats: Dictionary = model.state.inventory.stats
	var events: Array = []
	model.message.connect(func(note: String): events.append(note))
	model.changed.connect(func(): events.append(int(stats.used_total)))
	BagShop.add_item(model.state, "timber_bundle", 3)
	var result := model.execute("bag_use", "timber_bundle@99")
	check.call(result.ok and events == [result.note, 3], "bag_use emits one note then one completed batch count")
	model.state.inventory.charms.fortune_wins = BagShop.MAX_CHARM_WINS
	BagShop.add_item(model.state, "fortune_omamori", 1)
	var blocked := model.availability("bag_use", "fortune_omamori")
	var refused := model.bag_use("fortune_omamori")
	check.call(not blocked.ok and not refused.ok and refused.reason == blocked.reason
		and events.size() == 2 and BagShop.item_qty(model.state, "fortune_omamori") == 1
		and int(stats.used_total) == 3, "capped charge use preserves stock, counters and signals")

func _test_sale_settlement(check: Callable) -> void:
	var model := Model.new()
	var state := model.state
	var stats: Dictionary = state.shop.stats
	var events := []
	model.message.connect(func(_note): events.append([state.gold, stats.sold_total, stats.gold_earned]))
	model.changed.connect(func(): events.append("changed"))
	BagShop.add_item(state, "celadon_censer", 3)
	var price := BagShop.item_sell_price(state, "celadon_censer")
	var gold_before := int(state.gold)
	check.call(model.execute("shop_sell_curios_all").ok and BagShop.item_qty(state, "celadon_censer") == 1
		and events == [[gold_before + price * 2, 2, price * 2], "changed"],
		"batch sale publishes the settled gold and unit count once before refreshing")
	check.call(not model.execute("shop_sell_curios_all").ok and events.size() == 2
		and int(state.gold) == gold_before + price * 2,
		"repeating a completed batch sale produces no payout or refresh")

func _test_material_sale(check: Callable) -> void:
	for mat_id: String in BagShop.MATERIAL_SELL_BASE:
		var model := Model.new()
		model.state.wood = 0
		model._add_material(mat_id, 5)
		var unit_price := BagShop.material_sell_price(model.state, mat_id)
		var initial_gold := int(model.state.gold)
		var stats: Dictionary = model.state.shop.stats
		var partial := model.execute("shop_sell_material", mat_id + "@2")
		check.call(partial.ok and model.material_amount(mat_id) == 3 and model.state.gold == initial_gold + 2 * unit_price,
			"partial sale debits and pays for exactly two units of " + mat_id)
		var rejected := model.execute("shop_sell_material", mat_id + "@99")
		check.call(not rejected.ok and model.material_amount(mat_id) == 3 and model.state.gold == initial_gold + 2 * unit_price,
			"oversized sale leaves stock and balance intact for " + mat_id)
		check.call(model.execute("shop_sell_material", mat_id + "@3").ok
			and model.material_amount(mat_id) == 0 and model.state.gold == initial_gold + 5 * unit_price,
			"exact sale pays the remaining stock of " + mat_id)
		var retry := model.execute("shop_sell_material", mat_id + "@1")
		check.call(not retry.ok and model.state.gold == initial_gold + 5 * unit_price
			and stats.sold_total == 5 and stats.gold_earned == 5 * unit_price,
			"retry on empty stock leaves proceeds and sales totals unchanged for " + mat_id)

func _test_purchase_quotes(check: Callable) -> void:
	var model := Model.new()
	model.state.gold = 100000
	BagShop.ensure_daily_offers(model.state, model.journey_day())
	model.state.shop.restock_count = BagShop.MAX_DAILY_RESTOCKS
	model.state.game_seconds += Data.Calendar.CYCLE
	var before := model.export_state()
	var shelf: Dictionary = model.snapshot().shop
	var quote := model.availability("shop_restock")
	check.call(shelf.restock.used == 0 and shelf.restock.ok and quote.ok and shelf.restock.cost == quote.gold_cost,
		"new day shows an available restock at its initial price")
	check.call(model.availability("shop_restock") == quote and before == model.export_state(), "quoting leaves yesterday's shelf untouched")
	check.call(model.execute("shop_restock").ok and model.state.shop.restock_count == 1
		and before.gold - model.state.gold == quote.gold_cost, "first new-day restock charges the displayed quote")
	var target: String = model.snapshot().shop.daily[1].target_id
	BagShop.add_item(model.state, target, BagShop.MAX_STACK)
	before = model.export_state()
	quote = model.availability("shop_buy_daily", "1")
	var attempt := model.execute("shop_buy_daily", "1")
	check.call(not quote.ok and model.snapshot().shop.daily[1].action == quote and attempt.reason == quote.reason
		and before == model.export_state(), "full item stacks reject the same quote without modifying stock or gold")


func _test_trinket_regift_tags(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 6
	BagShop.add_item(model.state, "trinket_crooked_iron_pony", 2, false)
	var fav_res := model.execute("bag_use", "trinket_crooked_iron_pony@forge_hand_shinta")
	check.call(fav_res.ok and String(fav_res.get("relation", "")) == "favorite" and String(fav_res.get("note", "")).contains("正合心意"),
		"bag_shop: regifting trinket to fav_recipient produces '正合心意' tag")
	var self_res := model.execute("bag_use", "trinket_crooked_iron_pony@blacksmith_genzo")
	check.call(self_res.ok and String(self_res.get("relation", "")) == "self" and String(self_res.get("note", "")).contains("物归原主"),
		"bag_shop: returning trinket to original giver produces '物归原主' tag")


func _test_weather_items_and_linkages(check: Callable) -> void:
	var FloatingReminders = preload("res://scripts/contracts/floating_reminders.gd")
	# 1. Weather prayer sync & gameplay_at cache invalidation
	var m := Model.new()
	m.state.camp = 10
	m.state.gold = 50000
	m.state.wood = 5000
	# Day 41 = Summer Day 11 (Plum Rain day 1, weather = rain)
	m.state.game_seconds = 40.0 * Data.Calendar.CYCLE + 420.0
	var natural_ctx: Dictionary = m.camp_calendar_context
	m.sync_weather_prayer("sunny", 41)
	var prayed_ctx: Dictionary = m.camp_calendar_context
	check.call(int(natural_ctx.weather) != int(prayed_ctx.weather) and bool(prayed_ctx.prayer_active),
		"weather_sync: GameModel.sync_weather_prayer invalidates cache and updates live weather & blessing")
	m.sync_weather_prayer("", 0)

	# 2. weather_incense falls back to model weather_category and scales with camp level
	m.calendar.weather_override = 6 # heavy rain
	m.calendar._gameplay_day = -1
	BagShop.add_item(m.state, "weather_incense", 2)
	var iron0 := m.material_amount("iron")
	var inc_res := m.execute("bag_use", "weather_incense@2")
	var expected_spec := BagShop.weather_pray_yield(10, "rain", 1)
	check.call(bool(inc_res.ok) and m.material_amount("iron") == iron0 + int(expected_spec.mats.iron) * 2
		and int(expected_spec.gold) > 14,
		"weather_incense: reads real model rain weather on bare batch use and scales yield with camp level")

	# 3. Four new weather items: rain_oil_umbrella, ginger_broth, stargaze_lantern, wind_chime_talisman
	BagShop.add_item(m.state, "rain_oil_umbrella", 2)
	var u0 := int(CampNpcs.entry_row(m.state, "innkeeper_osuzu").get("bond", 0))
	check.call(bool(m.execute("bag_use", "rain_oil_umbrella@innkeeper_osuzu").ok), "weather_items: gifts rain_oil_umbrella in rain")
	var u1 := int(CampNpcs.entry_row(m.state, "innkeeper_osuzu").get("bond", 0))
	m.calendar.weather_override = 0 # clear
	m.calendar._gameplay_day = -1
	check.call(bool(m.execute("bag_use", "rain_oil_umbrella@innkeeper_osuzu").ok), "weather_items: gifts rain_oil_umbrella in clear")
	var u2 := int(CampNpcs.entry_row(m.state, "innkeeper_osuzu").get("bond", 0))
	check.call((u1 - u0) > (u2 - u1) and (u1 - u0) == 58 and (u2 - u1) == 34,
		"weather_items: rain_oil_umbrella grants higher bond in rain (+58) than clear (+34)")

	m.calendar.weather_override = 4 # light snow
	m.calendar._gameplay_day = -1
	BagShop.add_item(m.state, "ginger_broth", 1)
	var gb_gold0 := int(m.state.gold)
	var gb_res := m.execute("bag_use", "ginger_broth")
	check.call(bool(gb_res.ok) and bool(gb_res.get("boosted", false)) and int(m.state.gold) > gb_gold0
		and int(m.state.inventory.charms.drum_wins) == 0,
		"weather_items: ginger_broth keeps snow boost without oil protection")

	m.calendar.weather_override = 0
	m.state.game_seconds = 14.0 * Data.Calendar.CYCLE + 1100.0 # Day 15 Full Moon night
	m.calendar._gameplay_day = -1
	m.state.metals = 0
	m.state.metal_clock = 0.0
	BagShop.add_item(m.state, "stargaze_lantern", 2)
	var sg_res := m.execute("bag_use", "stargaze_lantern")
	check.call(bool(sg_res.ok) and bool(sg_res.get("boosted", false))
		and float(m.state.metal_clock) >= float(Data.METAL_PERIOD) * 0.65
		and int(m.state.inventory.charms.edict_wins) >= 2,
		"weather_items: stargaze_lantern doubles metal condensation (+70%) and edict wins on celestial night")
	var sg_res2 := m.execute("bag_use", "stargaze_lantern")
	check.call(bool(sg_res2.ok) and int(sg_res2.get("metals_gained", 0)) == 1 and int(m.state.metals) == 1
		and String(sg_res2.get("note", "")).contains("+1"),
		"weather_items: stargaze_lantern completing a Mithril credits ledger and reports completion")

	m.calendar.restore_weather_prayer({"mode": "sunny", "target_day": 5}) # Expired prayer before Day 15
	BagShop.add_item(m.state, "wind_chime_talisman", 1)
	var wt_res := m.execute("bag_use", "wind_chime_talisman")
	check.call(bool(wt_res.ok) and String(wt_res.get("prayer_mode", "")) == "sunny"
		and m.calendar.prayer_mode == "sunny" and m.calendar.prayer_target_day == 16,
		"weather_items: wind_chime_talisman clears expired prayer first and activates tomorrow prayer")

	var atmo_rain := Data.Calendar.vista_atmosphere(6)
	var light_d41 := Data.Calendar.daily_conditions_light(41)
	var exp_clear := Data.Calendar.expedition_weather_bonus({"weather": 0, "is_night": false, "spell_id": "", "prayer_active": false, "moon_phase_id": 0, "day": 1})
	var exp_rain := Data.Calendar.expedition_weather_bonus({"weather": 6, "is_night": false, "spell_id": "", "prayer_active": false, "moon_phase_id": 0, "day": 10, "blessing": {"gold_mult": 1.0, "wood_mult": 1.15}})
	check.call(Data.Calendar.context_of(m).has("weather_category") and float(atmo_rain.rain) > 0.5
		and String(light_d41.spell_id) == "plum_rain"
		and not bool(exp_clear.active) and bool(exp_rain.active) and float(exp_rain.wood_pct) > 0.05,
		"weather_api: unified CampCalendarModel context_of, vista_atmosphere, daily_conditions_light and expedition_weather_bonus work consistently")

	# 4. Weather-resonant curios & weather_four set bonus
	BagShop.add_item(m.state, "rain_bronze_bell", 1)
	BagShop.add_item(m.state, "blood_moon_obsidian", 1)
	m.execute("bag_display_curio", "rain_bronze_bell")
	m.execute("bag_display_curio", "blood_moon_obsidian")
	var rain_ctx := {"weather": 6, "is_night": false, "moon_phase_id": 1, "day": 10, "spell_id": "", "phenomena": {}}
	var dry_ctx := {"weather": 0, "is_night": false, "moon_phase_id": 1, "day": 10, "spell_id": "", "phenomena": {}}
	var bon_rain := BagShop.curio_display_bonuses(m.state, rain_ctx)
	var bon_dry := BagShop.curio_display_bonuses(m.state, dry_ctx)
	check.call(float(bon_rain.bonuses.mat_prod) > float(bon_dry.bonuses.mat_prod) + 0.025
		and (bon_rain.in_season_ids as Array).has("rain_bronze_bell")
		and (bon_rain.active_sets as Array).any(func(s): return String(s.id) == "weather_four"),
		"weather_curios: rain_bronze_bell doubles mat_prod in rain and pairs with blood_moon_obsidian for 观天四雅 set")

	# 5. FloatingReminders festival_ritual reminder appears when unclaimed and clears after claim
	var m_rem := Model.new()
	m_rem.state.camp = 2
	m_rem.state.game_seconds = 14.0 * Data.Calendar.CYCLE + 420.0 # Spring Day 15 = Hanami
	var rem_before := FloatingReminders.collect(m_rem.snapshot(), 0)
	check.call(rem_before.has("festival_ritual"), "floating_reminders: shows festival_ritual on unclaimed festival day")
	m_rem.execute("camp_festival_ritual", "hanami")
	var rem_after := FloatingReminders.collect(m_rem.snapshot(), 0)
	check.call(not rem_after.has("festival_ritual"), "floating_reminders: clears festival_ritual after ritual is claimed")

	check.call(not m.forge_craft_inscription("ironwall"), "retired inscriptions cannot spend material during weather events")

	# 7. Expedition weather loot applies pure-positive climate gold bonus
	var m_exp := Model.new()
	m_exp.state.game_seconds = 14.0 * Data.Calendar.CYCLE + 420.0 # Hanami (+10% gold blessing)
	var cred := m_exp.grant_expedition_reward(100, 50, 0, 0, 1, false)
	check.call(int(cred.gold) > 100 and int(cred.wood) >= 50,
		"expedition_weather: victory payout includes pure-positive climate blessing bonus")

	# 8. PageContract integer weather category + intraday shower/frost microclimate sync
	var PageContractRef = preload("res://scripts/contracts/page_contract.gd")
	check.call(PageContractRef.weather_category({"weather": 3}, Vector2.ZERO) == "snow"
		and PageContractRef.weather_category({"weather": 13}, Vector2.ZERO) == "snow"
		and PageContractRef.weather_category({"weather": 14}, Vector2.ZERO) == "snow"
		and PageContractRef.weather_category({"weather": 8}, Vector2.ZERO) == "snow"
		and PageContractRef.weather_category({"weather": 1}, Vector2(0.8, 0.0)) == "rain",
		"weather_sync: PageContract.weather_category matches CampCalendarModel for fog/frost/hail and live showers")
	var shower_ctx := {"weather": 1, "spell_id": "", "day": 10, "intraday": {"shower_strength": 0.65, "frost_now": 0.0}}
	var frost_ctx := {"weather": 0, "spell_id": "", "day": 100, "intraday": {"shower_strength": 0.0, "frost_now": 0.55}}
	check.call(Data.Calendar.weather_resonance_matched(shower_ctx, "rain")
		and Data.Calendar.is_quench_weather(shower_ctx)
		and Data.Calendar.weather_resonance_matched(frost_ctx, "snow_frost")
		and Data.Calendar.is_quench_weather(frost_ctx),
		"weather_sync: intraday afternoon shower and overnight frost trigger weather resonance and forge quenching")


func _test_trade_value_bounds(check: Callable) -> void:
	var workshop = preload("res://scripts/models/workshop/forge_workshop.gd")
	var model := Model.new()
	model.state.camp = 13
	model.state.gold = 100000
	for id: String in ["timber_bundle", "artisan_crate", "sandglass", "weather_incense", "osmanthus_sake", "yuzu_brazier_pack", "ginger_broth", "wind_chime_talisman"]:
		var def := BagShop.item_def(id)
		check.call(BagShop.item_buy_price(model.state, id, 30) > BagShop.immediate_item_value(model.state, def),
			"discounted price exceeds liquidation ceiling: " + id)
	for id: String in ["timber_bundle", "artisan_crate", "sandglass"]:
		var start_gold := int(model.state.gold)
		var start_stock := {}
		for material: String in BagShop.MATERIAL_SELL_BASE:
			start_stock[material] = model.material_amount(material)
		var paid: Dictionary = model.execute("shop_buy_staple", id + "@1")
		var opened: Dictionary = model.execute("bag_use", id)
		var sold_all := true
		for material: String in start_stock:
			var gained := model.material_amount(material) - int(start_stock[material])
			if gained > 0:
				sold_all = bool(model.execute("shop_sell_material", "%s@%d" % [material, gained]).ok) and sold_all
		check.call(paid.ok and opened.ok and sold_all and int(model.state.gold) < start_gold,
			"purchase, use and sell cannot return a cash profit: " + id)
	model.state.game_seconds += Data.Calendar.CYCLE
	var safe := true
	for level: int in range(workshop.MAX_DOCTRINE_LEVEL + 1):
		for from_id: String in BagShop.MATERIAL_SELL_BASE:
			for to_id: String in BagShop.MATERIAL_SELL_BASE:
				if from_id == to_id:
					continue
				var kind := "wood_to_spec" if from_id == "wood" else ("spec_to_wood" if to_id == "wood" else "spec_to_spec")
				var ratio: Dictionary = workshop.smelt_ratio(kind, level)
				var source := BagShop.highest_material_sale(from_id)
				var target := BagShop.highest_material_sale(to_id)
				for quantity: int in [1, 2, 5, 10, 1000, 1000000]:
					var quote: Dictionary = workshop.smelt_batch_quote(ratio, quantity, 1.0)
					safe = safe and int(quote.output) * target <= int(quote.input) * source + int(quote.gold)
	check.call(safe, "no smelting edge can increase liquidation potential even at maximum discount")
	var quote := model.availability("shop_buy_daily", "0@2")
	var old_gold := int(model.state.gold)
	check.call(quote.ok and model.execute("shop_buy_daily", "0@2").ok
		and model.state.shop.offers[0].bought == 2 and old_gold - model.state.gold == quote.gold_cost,
		"daily offers settle an exact quantity of packs")
	var state_before := model.export_state()
	check.call(not model.execute("shop_buy_daily", "0@2").ok and model.export_state() == state_before,
		"daily offers refuse quantities above the remaining stock")
	check.call(model.execute("shop_buy_staple", "sandglass@2").ok
		and not model.execute("shop_buy_staple", "sandglass@1").ok,
		"sandglass cap is enforced at the shared checkout")
	var save_store = preload("res://scripts/services/save_store.gd")
	var restored := Model.new()
	restored.restore_state(save_store.validate(model.export_state()))
	check.call(not restored.availability("shop_buy_staple", "sandglass@1").ok,
		"purchase quota survives save validation and model restore")
	state_before = model.export_state()
	check.call(model.execute("shop_restock").ok and not model.execute("shop_buy_staple", "sandglass@1").ok
		and model.state.shop.purchased_today == state_before.shop.purchased_today,
		"restocking does not refresh purchase quotas")
	model.state.game_seconds += Data.Calendar.CYCLE
	check.call(model.availability("shop_buy_staple", "sandglass@1").ok, "journey day resets the purchase quota")
	model.state.gold = 0
	state_before = model.export_state()
	check.call(not model.execute("shop_buy_staple", "timber_bundle@3").ok and model.export_state() == state_before,
		"insufficient funds rejects an exact order without settling any unit")

	# #49: BagShopActions.availability() forwards camp_calendar_context before daily shelf init (night/rare weather parity)
	var m_cli := Model.new()
	m_cli.state.camp = 6
	m_cli.state.gold = 50000
	m_cli.state.game_seconds = 1050.0 # night phase
	m_cli.calendar.weather_override = 29 # rare synoptic weather
	m_cli.state.shop.day = -1
	m_cli.state.shop.offers = []
	var cli_quote := m_cli.availability("shop_buy_daily", "0@1")
	var cli_daily: Array = m_cli.snapshot().shop.daily
	var cli_gold0 := int(m_cli.state.gold)
	var cli_exec := m_cli.execute("shop_buy_daily", "0@1")
	check.call(bool(cli_quote.ok) and bool(cli_exec.ok) and not cli_daily.is_empty()
		and int(cli_quote.gold_cost) == int(cli_daily[0].price)
		and cli_gold0 - int(m_cli.state.gold) == int(cli_quote.gold_cost),
		"bag_shop #49: shop_buy_daily availability matches snapshot price and settlement under night/climate context")


func _test_harvest_factor_parity(check: Callable) -> void:
	var CampProdScript = preload("res://scripts/models/camp/camp_production.gd")
	var base := Model.new()
	base.state.camp = 8
	base.state.camp_hub["decree"] = "martial"
	base.calendar.weather_override = 1 # cloudy (1.0x climate)
	BagShop.add_item(base.state, "sandglass", 1)
	BagShop.add_item(base.state, "osmanthus_sake", 1)
	var bg0 := int(base.state.gold)
	var bw0 := int(base.state.wood)
	var bi0 := base.material_amount("iron")
	check.call(bool(base.execute("bag_use", "sandglass").ok), "bag_shop #86: baseline sandglass executes")
	var base_sg_gold := int(base.state.gold) - bg0
	var base_sg_wood := int(base.state.wood) - bw0
	var base_sg_iron := base.material_amount("iron") - bi0

	var boosted := Model.new()
	boosted.state.camp = 8
	boosted.state.gold = 200000
	boosted.state.camp_hub["decree"] = "harvest"
	boosted.state.npc_bonds["spouse_id"] = "innkeeper_osuzu" # merchant spouse +12% camp_prod
	boosted.state.npc_bonds["charm_day"] = boosted.journey_day()
	boosted.state.npc_bonds["charm_npc_id"] = "innkeeper_osuzu" # resident charm +8% camp_prod
	for npc_id: String in ["blacksmith_genzo", "drummer_raizo", "carpenter_tatsukichi"]:
		boosted.state.npc_bonds.entries[npc_id] = {"met": true, "bond": 120} # craft bonds +9% mat_prod
	boosted.state.camp_forage["released_kings"] = ["king_sakura_koi", "king_thunder_dragonfish"] # +4% camp_prod
	boosted.calendar.weather_override = 29 # meteor_storm: gold/wood/material all 1.25x
	var cal_ctx: Dictionary = boosted.camp_calendar_context
	var climate: Dictionary = cal_ctx.get("blessing", {})
	var factors: Dictionary = CampProdScript.production_factors(
		boosted.state,
		climate,
		CampNpcs.faction_blessings(boosted.state),
		CampNpcs.active_charm(boosted.state, boosted.journey_day()),
		CampNpcs.Keepsakes.total_bonuses(boosted.state),
		cal_ctx
	)
	var sg_periods := int(floor(float(BagShop.SANDGLASS_SECONDS) / Data.CAMP_PERIOD))
	var sg_mat_ticks := int(floor(float(sg_periods) / float(Data.MATERIAL_EVERY_N_CAMP_TICKS)))
	var expected_sg_gold := int(round(float(sg_periods * Data.camp_gold(8)) * float(factors.gold)))
	var expected_sg_wood := int(round(float(sg_periods * Data.camp_wood(8)) * float(factors.wood)))
	var iron_inc := int(Data.material_lines(boosted.state.roster, 8).get("iron", 0))
	var expected_sg_iron := maxi(1, int(round(float(iron_inc * sg_mat_ticks) * float(factors.material))))

	BagShop.add_item(boosted.state, "sandglass", 1)
	var g0 := int(boosted.state.gold)
	var w0 := int(boosted.state.wood)
	var i0 := boosted.material_amount("iron")
	check.call(bool(boosted.execute("bag_use", "sandglass").ok), "bag_shop #86: boosted sandglass executes")
	var got_sg_gold := int(boosted.state.gold) - g0
	var got_sg_wood := int(boosted.state.wood) - w0
	var got_sg_iron := boosted.material_amount("iron") - i0
	check.call(got_sg_gold == expected_sg_gold and got_sg_wood == expected_sg_wood and got_sg_iron == expected_sg_iron
		and got_sg_gold > base_sg_gold and got_sg_wood > base_sg_wood and got_sg_iron > base_sg_iron,
		"bag_shop #86: sandglass yield matches CampProduction.production_factors across spouse, decree, charm, kings, craft bonds & climate")

	var brew_periods := int(floor(1200.0 / Data.CAMP_PERIOD))
	var expected_brew_gold := int(round(float(brew_periods * Data.camp_gold(8)) * float(factors.gold)))
	var expected_brew_wood := int(round(float(brew_periods * Data.camp_wood(8)) * float(factors.wood)))
	BagShop.add_item(boosted.state, "osmanthus_sake", 1)
	var bg1 := int(boosted.state.gold)
	var bw1 := int(boosted.state.wood)
	check.call(bool(boosted.execute("bag_use", "osmanthus_sake").ok), "bag_shop #86: boosted seasonal_brew executes")
	check.call(int(boosted.state.gold) - bg1 == expected_brew_gold and int(boosted.state.wood) - bw1 == expected_brew_wood,
		"bag_shop #86: seasonal_brew yield matches CampProduction.production_factors")

	# Anti-arbitrage guard still holds under stacked production bonuses.
	var start_gold := int(boosted.state.gold)
	var start_stock := {}
	for mat: String in BagShop.MATERIAL_SELL_BASE:
		start_stock[mat] = boosted.material_amount(mat)
	var bought_sg := boosted.execute("shop_buy_staple", "sandglass@1")
	var used_sg := boosted.execute("bag_use", "sandglass")
	for mat: String in start_stock:
		var gained := boosted.material_amount(mat) - int(start_stock[mat])
		if gained > 0:
			boosted.execute("shop_sell_material", "%s@%d" % [mat, gained])
	check.call(bool(bought_sg.ok) and bool(used_sg.ok) and int(boosted.state.gold) < start_gold,
		"bag_shop #86: buying, using and liquidating sandglass under stacked bonuses never turns a gold profit")


func _test_aptitude_reroll(check: Callable) -> void:
	var calls := [0]
	var last_quality := [-1]
	var next_roll := [{"hp": 7, "atk": 6, "def": 5}]
	var roller := func(target_q: int) -> Dictionary:
		calls[0] = int(calls[0]) + 1
		last_quality[0] = target_q
		return (next_roll[0] as Dictionary).duplicate(true)

	var costs := [10, 25, 60]
	var base_member := {
		"uid": "knight_001",
		"template_id": "knight",
		"level": 12,
		"quality": 0,
		"aptitude": {"hp": 2, "atk": 4, "def": 3},
		"aptitude_pending": {},
	}
	var sibling_member := base_member.duplicate(true)
	sibling_member["uid"] = "knight_002"

	# 1. 手洗 0 锁：扣除 costs[0]，旧值保持生效，调用一次 roller，选择新值/旧值均清空待选
	var r0 := AptitudeReroll.begin(base_member, "manual", [], 100, costs, roller)
	check.call(bool(r0.ok) and int(r0.spent) == 10 and String(r0.error).is_empty(),
		"aptitude_reroll: manual 0-lock succeeds and reports costs[0]")
	check.call(int(calls[0]) == 1 and int(last_quality[0]) == 0,
		"aptitude_reroll: manual 0-lock invokes roller once with current quality")
	check.call(int(base_member.aptitude.hp) == 2 and (base_member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: begin does not mutate input member")
	var m0: Dictionary = r0.member
	check.call(int(m0.aptitude.hp) == 2 and int(m0.aptitude_pending.candidate.hp) == 7
		and String(m0.aptitude_pending.kind) == "manual" and (m0.aptitude_pending.locks as Array).is_empty(),
		"aptitude_reroll: pending stores candidate while keeping old aptitude active")

	# 2. 待选期间禁止再洗和再升，不触发 roller
	var blocked_manual := AptitudeReroll.begin(m0, "manual", [], 100, costs, roller)
	var blocked_promo := AptitudeReroll.begin(m0, "promotion", [], 100, costs, roller)
	check.call(not bool(blocked_manual.ok) and int(blocked_manual.spent) == 0 and not bool(blocked_promo.ok) and int(blocked_promo.spent) == 0,
		"aptitude_reroll: rejects manual reroll and promotion while pending exists")
	check.call(int(calls[0]) == 1,
		"aptitude_reroll: blocked begin during pending never invokes roller")

	# 3. 采用新值 vs 保留旧值，及重复确认被拒
	var res_new := AptitudeReroll.resolve(m0, true)
	check.call(bool(res_new.ok) and int(res_new.spent) == 0
		and int(res_new.member.aptitude.hp) == 7 and int(res_new.member.aptitude.atk) == 6 and int(res_new.member.aptitude.def) == 5
		and (res_new.member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: resolve(true) adopts entire candidate group and clears pending")
	var res_old := AptitudeReroll.resolve(m0, false)
	check.call(bool(res_old.ok) and int(res_old.member.aptitude.hp) == 2 and int(res_old.member.aptitude.atk) == 4 and int(res_old.member.aptitude.def) == 3
		and (res_old.member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: resolve(false) keeps old aptitude group and clears pending")
	var res_dup := AptitudeReroll.resolve(res_new.member, true)
	check.call(not bool(res_dup.ok) and int(res_dup.spent) == 0 and String(res_dup.error) == "no_pending",
		"aptitude_reroll: duplicate resolve is rejected cleanly")

	# 4. 手洗 1 锁与 2 锁：价格按锁数递增，锁项覆盖为旧值
	next_roll[0] = {"hp": 8, "atk": 8, "def": 8}
	var r1 := AptitudeReroll.begin(base_member, "manual", ["hp"], 100, costs, roller)
	check.call(bool(r1.ok) and int(r1.spent) == 25 and int(r1.member.aptitude_pending.candidate.hp) == 2
		and int(r1.member.aptitude_pending.candidate.atk) == 8 and (r1.member.aptitude_pending.locks as Array) == ["hp"],
		"aptitude_reroll: manual 1-lock charges costs[1] and preserves locked stat value")
	var r2 := AptitudeReroll.begin(base_member, "manual", ["hp", "def"], 100, costs, roller)
	check.call(bool(r2.ok) and int(r2.spent) == 60
		and int(r2.member.aptitude_pending.candidate.hp) == 2 and int(r2.member.aptitude_pending.candidate.def) == 3
		and int(r2.member.aptitude_pending.candidate.atk) == 8 and (r2.member.aptitude_pending.locks as Array) == ["hp", "def"],
		"aptitude_reroll: manual 2-lock charges costs[2] and preserves both locked stat values")

	# 5. 非法锁（重复 / 非法键 / 全锁）与余额不足 / 非法 costs：不调用 roller，零消耗
	var calls_before_invalid := int(calls[0])
	var r_dup_lock := AptitudeReroll.begin(base_member, "manual", ["hp", "hp"], 100, costs, roller)
	var r_bad_key := AptitudeReroll.begin(base_member, "manual", ["spd"], 100, costs, roller)
	var r_all_lock := AptitudeReroll.begin(base_member, "manual", ["hp", "atk", "def"], 100, costs, roller)
	var r_no_funds := AptitudeReroll.begin(base_member, "manual", ["hp"], 24, costs, roller)
	var r_bad_costs := AptitudeReroll.begin(base_member, "manual", [], 100, [10, 10, 30], roller)
	check.call(not bool(r_dup_lock.ok) and not bool(r_bad_key.ok) and not bool(r_all_lock.ok)
		and not bool(r_no_funds.ok) and not bool(r_bad_costs.ok),
		"aptitude_reroll: rejects duplicate lock, invalid key, all-locked, insufficient balance, and non-strict costs")
	check.call(int(calls[0]) == calls_before_invalid and int(r_no_funds.spent) == 0 and int(r_all_lock.spent) == 0,
		"aptitude_reroll: failed validations return zero spent without invoking roller")

	# 6. 非法 roller 返回值（超出品质上限或含非整数）拒收
	var bad_roller := func(_q: int) -> Dictionary:
		return {"hp": 9, "atk": 1, "def": 1}
	var r_bad_cand := AptitudeReroll.begin(base_member, "manual", [], 100, costs, bad_roller)
	check.call(not bool(r_bad_cand.ok) and int(r_bad_cand.spent) == 0 and String(r_bad_cand.error) == "invalid_candidate",
		"aptitude_reroll: rejects candidate exceeding quality cap")

	# 7. 待选 JSON 序列化与恢复
	var json_text := JSON.stringify(r1.member)
	var restored: Dictionary = JSON.parse_string(json_text)
	var res_restored := AptitudeReroll.resolve(restored, true)
	check.call(bool(res_restored.ok) and int(res_restored.member.aptitude.hp) == 2
		and int(res_restored.member.aptitude.atk) == 8 and typeof(res_restored.member.aptitude.atk) == TYPE_INT
		and (res_restored.member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: pending state round-trips through JSON stringify/parse and resolves to ints")

	# 8. 升品：禁锁免费，立即升一档，按新上限抽；保留旧值也保留新品质；满品质拒绝
	var r_promo_lock := AptitudeReroll.begin(base_member, "promotion", ["hp"], 0, [], roller)
	check.call(not bool(r_promo_lock.ok) and String(r_promo_lock.error) == "promotion_forbids_locks",
		"aptitude_reroll: promotion forbids locks")
	next_roll[0] = {"hp": 11, "atk": 9, "def": 10}
	var r_promo := AptitudeReroll.begin(base_member, "promotion", [], 0, [], roller)
	check.call(bool(r_promo.ok) and int(r_promo.spent) == 0 and int(r_promo.member.quality) == 1
		and int(last_quality[0]) == 1 and int(r_promo.member.aptitude.hp) == 2
		and int(r_promo.member.aptitude_pending.candidate.hp) == 11
		and String(r_promo.member.aptitude_pending.kind) == "promotion",
		"aptitude_reroll: promotion is free, immediately raises quality, and rolls against new cap")
	var promo_keep_old := AptitudeReroll.resolve(r_promo.member, false)
	var promo_use_new := AptitudeReroll.resolve(r_promo.member, true)
	check.call(bool(promo_keep_old.ok) and int(promo_keep_old.member.quality) == 1
		and int(promo_keep_old.member.aptitude.hp) == 2 and (promo_keep_old.member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: promotion resolve(false) keeps old aptitude and preserves promoted quality")
	check.call(bool(promo_use_new.ok) and int(promo_use_new.member.quality) == 1
		and int(promo_use_new.member.aptitude.hp) == 11 and (promo_use_new.member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: promotion resolve(true) adopts new aptitude and preserves promoted quality")

	var max_member := {
		"uid": "knight_max",
		"quality": 4,
		"aptitude": {"hp": 20, "atk": 18, "def": 17},
		"aptitude_pending": {},
	}
	var calls_before_max := int(calls[0])
	var r_max := AptitudeReroll.begin(max_member, "promotion", [], 0, [], roller)
	check.call(not bool(r_max.ok) and String(r_max.error) == "max_quality" and int(calls[0]) == calls_before_max,
		"aptitude_reroll: promotion rejects max quality without invoking roller")

	# 9. 未指定品质暂按白品 (0)，同模板成员隔离与深拷贝
	var no_q_member := {"uid": "knight_noq", "aptitude": {"hp": 1, "atk": 2, "def": 3}}
	next_roll[0] = {"hp": 9, "atk": 5, "def": 4}
	var r_no_q := AptitudeReroll.begin(no_q_member, "promotion", [], 0, [], roller)
	check.call(bool(r_no_q.ok) and int(r_no_q.member.quality) == 1 and int(last_quality[0]) == 1,
		"aptitude_reroll: missing quality defaults to white (0) and promotes to green (1)")

	(r_promo.member.aptitude as Dictionary)["hp"] = 5
	check.call(int(base_member.aptitude.hp) == 2 and int(sibling_member.aptitude.hp) == 2
		and int(sibling_member.quality) == 0 and (sibling_member.aptitude_pending as Dictionary).is_empty(),
		"aptitude_reroll: deep copy isolates original member and same-template sibling")
