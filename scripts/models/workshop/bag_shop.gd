extends RefCounted
## 行囊（背包）与商铺（商铺）纯数据与规则模型（无场景树依赖）。
## 统一收纳资材、刀铭、药油和表驱动道具，提供常备、日替及寄售。
## 报价兼顾折扣、容量、营历日额度和零套利下界。

const CampResources = preload("res://scripts/models/camp/camp_resources.gd")
const ItemEffects = preload("res://scripts/contracts/item_effects.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Catalog = preload("res://scripts/models/gameplay_catalog.gd")

const Modifiers = preload("res://scripts/models/modifier_pipeline.gd")
const Data = preload("res://scripts/models/game_data.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const CalendarModel = preload("res://scripts/models/camp/camp_calendar_model.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")

static var SEASON_NAMES: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/interface.json").data["bag_shop.season_names"])

const PROPRIETOR_NPC_ID := "innkeeper_osuzu"
static var _rules: Dictionary = Catalog.table("bag_shop", "rules", Catalog.EMPTY_DICTIONARY)
static var BUY_DISCOUNT_PER_LEVEL: float = _rules.get("buy_discount_per_level", 0.0)
static var SELL_BONUS_PER_LEVEL: float = _rules.get("sell_bonus_per_level", 0.0)
const MAX_STACK := 999
const MAX_CHARM_WINS := 9
const MAX_TEMPER_STACK := 3
const MAX_DISPLAYED_CURIOS := 3
const DAILY_OFFER_COUNT := 4
const MAX_DAILY_RESTOCKS := 5
static var RESTOCK_BASE_GOLD: int = _rules.get("restock_base_gold", 0)
const FORTUNE_CHARM_WINS := 3
static var FORTUNE_CHARM_BONUS: float = _rules.get("fortune_charm_bonus", 0.0)
const EDICT_CHARM_WINS := 3
static var EDICT_EXTRA_MATS: int = _rules.get("edict_extra_mats", 0)
const DRUM_CHARM_WINS := 3
const SANDGLASS_SECONDS := 1800

## 10 款风雅珍玩的「床之间」雅室陈设加成（当季四时珍玩陈设效果翻倍）
static var CURIO_DISPLAY_EFFECTS: Dictionary:
	get:
		return Catalog.table("bag_shop", "curio_display_effects", Catalog.EMPTY_DICTIONARY)

## 4 组床之间雅集套组共鸣（同时陈设组内 ≥2 件即激活）
static var CURIO_SETS: Array:
	get:
		return Catalog.table("bag_shop", "curio_sets", Catalog.EMPTY_ARRAY)

static var RARITY_LABELS: Dictionary = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/interface.json").data["bag_shop.rarity_labels"])

const RARITY_COLORS := {
	"common": "7d6b56",
	"uncommon": "466b43",
	"rare": "486d8f",
	"epic": "a8422b",
	"legendary": "c98b1e",
}

const CATEGORY_ORDER := ["all", "materials", "supplies", "gifts", "trinkets", "curios", "spoils", "keepsakes", "fish", "gear"]
static var CATEGORY_LABELS: Dictionary = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/interface.json").data["bag_shop.category_labels"])

## 材料回收单价基数（经 Data.price() 缩放，严禁出售秘银）
static var MATERIAL_SELL_BASE: Dictionary:
	get:
		return Catalog.table("bag_shop", "material_sell_base", Catalog.EMPTY_DICTIONARY)

## 每日特惠材料包配置（单位价格远高于回收单价，零套利）
static var DAILY_MAT_PACKS: Array:
	get:
		return Catalog.table("bag_shop", "daily_mat_packs", Catalog.EMPTY_ARRAY)

const ARTISAN_NPCS := ["blacksmith_genzo", "carpenter_tatsukichi", "drummer_raizo", "watchman_tetsuzo"]


static func is_artisan_npc(npc_id: String) -> bool:
	if ARTISAN_NPCS.has(npc_id):
		return true
	return String(CampNpcs.npc_of(npc_id).get("group", "")) == "artisan"

## 212 款实体物品（全部满足 sell_base <= 0.48 * buy_base，零套利）
static var ITEMS: Array:
	get:
		return Catalog.table("bag_shop", "items", Catalog.EMPTY_ARRAY)


static func default_inventory() -> Dictionary:
	return {
		"items": {},
		"discovered": [],
		"displayed_curios": [],
		"locked_items": [],
		"unseen": [],
		"charms": {
			"fortune_wins": 0,
			"edict_wins": 0,
			"drum_wins": 0,
			"temper_ready": 0,
		},
		"stats": {
			"used_total": 0,
			"curios_found": 0,
		},
		"expedition_prep": Supplies.default_preparations(),
	}


static func default_shop() -> Dictionary:
	return {
		"day": 0,
		"restock_count": 0,
		"purchased_today": {},
		"offers": [],
		"order": {},
		"stats": {
			"bought_total": 0,
			"sold_total": 0,
			"gold_spent": 0,
			"gold_earned": 0,
		},
	}


static func ensure_inventory(state: Dictionary) -> Dictionary:
	if not state.get("inventory") is Dictionary:
		state["inventory"] = default_inventory()
	var inv: Dictionary = state["inventory"]
	if not inv.get("items") is Dictionary:
		inv["items"] = {}
	if not inv.get("discovered") is Array:
		inv["discovered"] = []
	if not inv.get("displayed_curios") is Array:
		inv["displayed_curios"] = []
	if not inv.get("locked_items") is Array:
		inv["locked_items"] = []
	if not inv.get("unseen") is Array:
		inv["unseen"] = []
	if not inv.get("charms") is Dictionary:
		inv["charms"] = {"fortune_wins": 0, "edict_wins": 0, "drum_wins": 0, "temper_ready": 0}
	var charms: Dictionary = inv["charms"]
	charms["fortune_wins"] = clampi(int(charms.get("fortune_wins", 0)), 0, MAX_CHARM_WINS)
	charms["edict_wins"] = clampi(int(charms.get("edict_wins", 0)), 0, MAX_CHARM_WINS)
	charms["drum_wins"] = clampi(int(charms.get("drum_wins", 0)), 0, MAX_CHARM_WINS)
	charms["temper_ready"] = clampi(int(charms.get("temper_ready", 0)), 0, MAX_TEMPER_STACK)
	if not inv.get("stats") is Dictionary:
		inv["stats"] = {"used_total": 0, "curios_found": 0}
	Supplies.ensure_state(state)
	return inv


static func ensure_shop(state: Dictionary) -> Dictionary:
	if not state.get("shop") is Dictionary:
		state["shop"] = default_shop()
	var sh: Dictionary = state["shop"]
	if not sh.get("purchased_today") is Dictionary:
		sh["purchased_today"] = {}
	if not sh.get("offers") is Array:
		sh["offers"] = []
	if not sh.get("stats") is Dictionary:
		sh["stats"] = {"bought_total": 0, "sold_total": 0, "gold_spent": 0, "gold_earned": 0}
	if not sh.get("order") is Dictionary:
		sh["order"] = {}
	return sh


static func item_def(item_id: String) -> Dictionary:
	for entry: Dictionary in ITEMS:
		if String(entry.id) == item_id:
			return entry
	return {}


static func is_known_item(item_id: String) -> bool:
	return not item_def(item_id).is_empty()


static func curio_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in ITEMS:
		if String(entry.category) == "curios":
			out.append(entry)
	return out


static func trinket_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in ITEMS:
		if String(entry.category) == "trinkets":
			out.append(entry)
	return out


static func seasonal_item_defs(season_filter := -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in ITEMS:
		var s := int(entry.get("season", -1))
		if s >= 0 and (season_filter < 0 or s == season_filter):
			out.append(entry)
	return out


static func seasonal_discovered_ids(state: Dictionary) -> Array[String]:
	var inv := ensure_inventory(state)
	var disc: Array = inv.discovered
	var out: Array[String] = []
	for entry: Dictionary in seasonal_item_defs():
		var iid := String(entry.id)
		if disc.has(iid) or item_qty(state, iid) > 0:
			out.append(iid)
	return out


static func seasonal_discovered_count(state: Dictionary) -> int:
	return seasonal_discovered_ids(state).size()


static func current_season_for_state(state: Dictionary) -> int:
	var day_n := CalendarModel.game_day(float(state.get("game_seconds", Data.STARTING_DAY_SECONDS)))
	return int(CalendarModel.date_dict(day_n).season)


static func season_tag_for(entry: Dictionary) -> String:
	var s := int(entry.get("season", -1))
	if s >= 0 and s < SEASON_NAMES.size():
		return GameText.interface("bag_shop.season_tag_for") % SEASON_NAMES[s]
	return ""


static func item_qty(state: Dictionary, item_id: String) -> int:
	var inv := ensure_inventory(state)
	return maxi(0, int((inv.items as Dictionary).get(item_id, 0)))


static func add_item(state: Dictionary, item_id: String, qty: int, mark_unseen := true) -> int:
	if qty <= 0 or not is_known_item(item_id):
		return 0
	var inv := ensure_inventory(state)
	var items: Dictionary = inv.items
	var cur := maxi(0, int(items.get(item_id, 0)))
	var nxt := mini(MAX_STACK, cur + qty)
	items[item_id] = nxt
	var disc: Array = inv.discovered
	if not disc.has(item_id):
		disc.append(item_id)
	if mark_unseen and nxt > cur:
		var unseen: Array = inv.unseen
		if not unseen.has(item_id):
			unseen.append(item_id)
	return nxt - cur


static func remove_item(state: Dictionary, item_id: String, qty: int) -> bool:
	if qty <= 0:
		return false
	var inv := ensure_inventory(state)
	var items: Dictionary = inv.items
	var cur := maxi(0, int(items.get(item_id, 0)))
	if cur < qty:
		return false
	var rem := cur - qty
	if rem == 0:
		items.erase(item_id)
		(inv.displayed_curios as Array).erase(item_id)
		(inv.unseen as Array).erase(item_id)
	else:
		items[item_id] = rem
	return true


static func is_curio_id(item_id: String) -> bool:
	return CURIO_DISPLAY_EFFECTS.has(item_id)


static func displayed_curio_ids(state: Dictionary) -> Array[String]:
	var inv := ensure_inventory(state)
	var out: Array[String] = []
	for cid in inv.displayed_curios:
		var s := String(cid)
		if is_curio_id(s) and item_qty(state, s) > 0 and not out.has(s) and out.size() < MAX_DISPLAYED_CURIOS:
			out.append(s)
	return out


static func is_curio_displayed(state: Dictionary, item_id: String) -> bool:
	return displayed_curio_ids(state).has(item_id)


static func is_item_locked(state: Dictionary, item_id: String) -> bool:
	var inv := ensure_inventory(state)
	return (inv.locked_items as Array).has(item_id)


static func is_item_unseen(state: Dictionary, item_id: String) -> bool:
	var inv := ensure_inventory(state)
	return (inv.unseen as Array).has(item_id)


static func mark_item_seen(state: Dictionary, item_id := "") -> bool:
	var inv := ensure_inventory(state)
	var unseen: Array = inv.unseen
	if item_id.is_empty():
		if unseen.is_empty():
			return false
		unseen.clear()
		return true
	if unseen.has(item_id):
		unseen.erase(item_id)
		return true
	return false


static func can_sell_item_qty(state: Dictionary, item_id: String, qty := 1) -> Dictionary:
	if not is_known_item(item_id):
		return {"ok": false, "reason": GameText.interface("bag_shop.can_sell_item_qty.reason"), "max_qty": 0}
	var have := item_qty(state, item_id)
	if have <= 0:
		return {"ok": false, "reason": CopyCatalog.FEEDBACK["sell_missing"], "max_qty": 0}
	if is_item_locked(state, item_id):
		return {"ok": false, "reason": CopyCatalog.FEEDBACK["sell_locked"], "max_qty": 0}
	var reserve := (1 if is_curio_displayed(state, item_id) else 0) + Supplies.reserved_qty(state, item_id)
	var max_q := maxi(0, have - reserve)
	if max_q < maxi(1, qty):
		return {"ok": false, "reason": GameText.interface("bag_shop.can_sell_item_qty.reason_2"), "max_qty": max_q}
	return {"ok": true, "reason": "", "max_qty": max_q}


static func weather_pray_yield(camp: int, weather_tag: String, tier := 1) -> Dictionary:
	var lv_bonus := clampi(maxi(1, camp) - 1, 0, 24)
	var tag := weather_tag.strip_edges().to_lower()
	var mat_each := 2 + int(lv_bonus / 6)
	var gold := 14 + lv_bonus * 4
	var wood := 0
	var mats := {}
	var kind := "sunny"
	if tag in ["rain", "storm", "drizzle", "typhoon", "shower", "plum_rain"]:
		kind = "rain"
		mats = {"iron": mat_each, "ash": mat_each}
	elif tag in ["snow", "fog", "frost", "blizzard", "sleet", "cold_snap", "mist"]:
		kind = "snow"
		gold = 16 + lv_bonus * 4
		mats = {"dust": mat_each, "amber": mat_each}
	else:
		kind = "sunny"
		wood = 16 + lv_bonus * 4
		mats = {"hide": mat_each}
	if tier >= 2:
		gold = int(round(float(gold) * 1.6))
		wood = int(round(float(wood) * 1.6))
		for mk in mats:
			mats[mk] = int(mats[mk]) + 1
	return {"kind": kind, "gold": gold, "wood": wood, "mats": mats}


static func curio_display_bonuses(state: Dictionary, calendar_ctx: Dictionary = {}) -> Dictionary:
	var disp := displayed_curio_ids(state)
	var cur_season := current_season_for_state(state)
	var resolved_ctx := calendar_ctx
	var bonuses := {
		"bond_gain": 0.0,
		"shop_sell_bonus": 0.0,
		"shop_buy_disc": 0.0,
		"camp_prod": 0.0,
		"mat_prod": 0.0,
		"curio_drop": 0.0,
		"sandglass_bonus": 0.0,
	}
	var in_season_ids: Array[String] = []
	for cid: String in disp:
		var fx: Dictionary = CURIO_DISPLAY_EFFECTS.get(cid, {})
		if fx.is_empty():
			continue
		var k := String(fx.key)
		var v := float(fx.val)
		var s := int(fx.get("season", -1))
		var res := String(fx.get("weather_resonance", ""))
		if s >= 0 and s == cur_season:
			v *= 2.0
			in_season_ids.append(cid)
		elif not res.is_empty():
			if resolved_ctx.is_empty():
				var cal := CalendarModel.new()
				resolved_ctx = cal.gameplay_at(float(state.get("game_seconds", 0.0)))
			if CalendarModel.weather_resonance_matched(resolved_ctx, res):
				v *= 2.0
				in_season_ids.append(cid)
		bonuses[k] = float(bonuses.get(k, 0.0)) + v

	var active_sets: Array[Dictionary] = []
	for sdef: Dictionary in CURIO_SETS:
		var matched := 0
		for mid in sdef.members:
			if disp.has(String(mid)):
				matched += 1
		if matched >= int(sdef.min_count):
			active_sets.append({
				"id": String(sdef.id),
				"name": String(sdef.name),
				"text": String(sdef.text),
				"matched": matched,
			})
			var s_bon: Dictionary = sdef.bonuses
			for bk in s_bon:
				bonuses[String(bk)] = float(bonuses.get(String(bk), 0.0)) + float(s_bon[bk])

	var labels := {
		"camp_prod": GameText.interface("bag_shop.curio_display_bonuses.camp_prod"),
		"mat_prod": GameText.interface("bag_shop.curio_display_bonuses.mat_prod"),
		"shop_buy_disc": GameText.interface("bag_shop.curio_display_bonuses.shop_buy_disc"),
		"shop_sell_bonus": GameText.interface("bag_shop.curio_display_bonuses.shop_sell_bonus"),
		"curio_drop": GameText.interface("bag_shop.curio_display_bonuses.curio_drop"),
		"sandglass_bonus": GameText.interface("bag_shop.curio_display_bonuses.sandglass_bonus"),
		"metal_speed": GameText.interface("bag_shop.curio_display_bonuses.metal_speed"),
		"expedition_loot": GameText.interface("bag_shop.curio_display_bonuses.expedition_loot"),
	}
	var summary: Array[String] = []
	for lk in ["camp_prod", "mat_prod", "bond_gain", "shop_buy_disc", "shop_sell_bonus", "curio_drop", "sandglass_bonus", "metal_speed", "expedition_loot"]:
		var pct := int(round(float(bonuses.get(lk, 0.0)) * 100.0))
		if pct > 0:
			summary.append(GameText.interface("bag_shop.curio_display_bonuses") if lk == "bond_gain" else String(labels[lk]) % pct)
	return {
		"bonuses": bonuses,
		"active_sets": active_sets,
		"summary": summary,
		"in_season_ids": in_season_ids,
	}


## ── 女将·铃子（innkeeper_osuzu）商铺情谊加成 ─────────────────────────────────────
static func proprietor_bond_level(state: Dictionary) -> int:
	var row := CampNpcs.entry_row(state, PROPRIETOR_NPC_ID)
	return CampNpcs.bond_level_for(int(row.get("bond", 0)))


static func buy_discount_pct(state: Dictionary) -> int:
	return _trade_bonus_pct(state, "shop_buy_disc", BUY_DISCOUNT_PER_LEVEL, int(_rules.buy_cap_pct))


static func sell_bonus_pct(state: Dictionary) -> int:
	return _trade_bonus_pct(state, "shop_sell_bonus", SELL_BONUS_PER_LEVEL, int(_rules.sell_cap_pct))


static func _trade_bonus_pct(state: Dictionary, key: String, per_level: float, cap: int) -> int:
	# Each source rounds its percentage points before the cap is applied.
	var rows := [
		Modifiers.entry(&"proprietor_bond", &"trade_pct", &"add", roundf(float(proprietor_bond_level(state)) * per_level * 100.0)),
		Modifiers.entry(&"keepsakes", &"trade_pct", &"add", roundf(float(CampNpcs.Keepsakes.total_bonuses(state).get(key, 0.0)) * 100.0)),
		Modifiers.entry(&"displayed_curios", &"trade_pct", &"add", roundf(float(curio_display_bonuses(state).bonuses.get(key, 0.0)) * 100.0)),
		Modifiers.entry(&"spouse", &"trade_pct", &"add", roundf(float(CampNpcs.Romance.spouse_bonuses(state).get(key, 0.0)) * 100.0)),
	]
	return mini(cap, int(Modifiers.evaluate({}, rows).trade_pct))


static func buy_price_of(state: Dictionary, base_price: int, extra_discount_pct := 0) -> int:
	var disc := float(buy_discount_pct(state)) / 100.0
	var deal := clampf(float(extra_discount_pct) / 100.0, 0.0, 0.30)
	var raw := float(maxi(1, base_price)) * (1.0 - deal) * (1.0 - disc)
	return maxi(1, Data.price(int(round(raw))))


static func sell_price_of(state: Dictionary, base_price: int) -> int:
	var bonus := float(sell_bonus_pct(state)) / 100.0
	var raw := float(maxi(1, base_price)) * (1.0 + bonus)
	return maxi(1, Data.price(int(round(raw))))


static func item_buy_price(state: Dictionary, item_id: String, extra_discount_pct := 0) -> int:
	var def := item_def(item_id)
	if def.is_empty():
		return 0
	var base := int(def.buy_base)
	if item_id == "fortune_omamori":
		var region := clampi(int(state.get("unlocked", 0)), 0, Data.REGIONS.size() - 1)
		var benchmark := Data.stage_payout(region, 1, false)
		base = maxi(base, Data.price(roundi(float(benchmark.gold) * 0.9)))
	var listed := buy_price_of(state, base, extra_discount_pct)
	var direct_sale := _highest_sale(int(def.sell_base))
	return maxi(listed, maxi(direct_sale, immediate_item_value(state, def)) + 1)


static func immediate_item_value(state: Dictionary, def: Dictionary) -> int:
	var camp := int(state.get("camp", 1))
	match String(def.get("use_kind", "")):
		"open_wood":
			return effect_amount(def, camp) * highest_material_sale("wood", state.has("five_class"))
		"open_mats":
			var value := 0
			for id: String in ["iron", "hide", "dust", "ash", "amber"]:
				value += highest_material_sale(id, state.has("five_class"))
			return value * effect_amount(def, camp)
		"camp_harvest":
			return harvest_liquidation_ceiling(camp, float(SANDGLASS_SECONDS), 1.0, true, state.has("five_class"))
		"seasonal_brew":
			return harvest_liquidation_ceiling(camp, 1200.0, 1.0, false, state.has("five_class"))
		"weather_hearth":
			return harvest_liquidation_ceiling(camp, 900.0, 1.40, false, state.has("five_class"))
		"seasonal_hearth":
			return maxi(24, roundi(wood_bundle_amount(camp) * 0.5)) * highest_material_sale("wood", state.has("five_class")) + 6 * highest_material_sale("iron")
		"weather_pray", "weather_talisman":
			var best := 0
			for tag: String in ["sunny", "rain", "snow"]:
				var quote := weather_pray_yield(camp, tag, 2 if String(def.use_kind) == "weather_talisman" else 1)
				var value := int(quote.gold) + int(quote.wood) * highest_material_sale("wood", state.has("five_class"))
				for id: String in quote.mats:
					value += int(quote.mats[id]) * highest_material_sale(id, state.has("five_class"))
				best = maxi(best, value)
			return best
	return 0


## Bounds are independent of the equipped curios and current roster.
static func harvest_liquidation_ceiling(camp: int, seconds: float, weather: float, includes_materials: bool, via_exchange := false) -> int:
	var curio_bonus := {"sandglass_bonus": 0.0, "camp_prod": 0.0, "mat_prod": 0.0}
	for modifier: Dictionary in CURIO_DISPLAY_EFFECTS.values():
		var key := String(modifier.key)
		if curio_bonus.has(key):
			curio_bonus[key] += 2.0 * maxf(0.0, float(modifier.val))
	for collection: Dictionary in CURIO_SETS:
		for key: String in curio_bonus:
			curio_bonus[key] += maxf(0.0, float(collection.bonuses.get(key, 0.0)))
	var periods := floori(seconds / Data.CAMP_PERIOD)
	var mat_ticks := floori(float(periods) / Data.MATERIAL_EVERY_N_CAMP_TICKS)
	var harvest := (1.0 + 0.45 + float(curio_bonus.sandglass_bonus)) * weather
	var coins_max := 1.0 + CampNpcs.BOND_BLESSING_CAP + 0.08 + 0.35 + float(curio_bonus.camp_prod) + 0.12 + 0.10 + 0.08
	var material_bonus := 1.35 * (1.0 + ForgeWorkshop.MAX_DOCTRINE_LEVEL * Data.SMELTING_MATERIAL_BONUS_PER_LEVEL) * (1.0 + 0.18 + 0.35 + float(curio_bonus.mat_prod) + 0.12 + 0.08) * harvest
	var value := ceili(periods * Data.camp_gold(camp) * 1.35 * coins_max * harvest) + ceili(periods * Data.camp_wood(camp) * 1.30 * coins_max * harvest) * highest_material_sale("wood", via_exchange)
	if includes_materials:
		for id: String in ["iron", "hide", "dust", "ash", "amber"]:
			value += ceili(mat_ticks * Data.material_income(id, camp) * material_bonus) * highest_material_sale(id, via_exchange)
	return value


static func daily_purchase_limit(id: String) -> int:
	return int(item_def(id).get("daily_purchase_limit", 0))


static func _purchase_room(state: Dictionary, id: String, stock: int) -> int:
	var limit := daily_purchase_limit(id)
	return stock if limit == 0 else mini(stock, maxi(0, limit - int(state.shop.get("purchased_today", {}).get(id, 0))))


static func record_limited_purchase(state: Dictionary, id: String, qty: int) -> void:
	if daily_purchase_limit(id) <= 0:
		return
	var purchased: Dictionary = ensure_shop(state).purchased_today
	purchased[id] = int(purchased.get(id, 0)) + qty


static func highest_material_sale(id: String, via_exchange := false) -> int:
	var sale := _highest_sale(int(MATERIAL_SELL_BASE[id]))
	if not via_exchange: return sale
	# Include fractional batches and ignore fees for a conservative price floor.
	var factor := float({"wood":0.4, "hide":1.5, "dust":3.0}.get(id, 0.0))
	return maxi(sale, ceili(_highest_sale(int(MATERIAL_SELL_BASE.iron)) * factor))


static func _highest_sale(base: int) -> int:
	return maxi(1, Data.price(roundi(float(base) * (1.0 + float(_rules.sell_cap_pct) / 100.0))))


static func _offer_capacity(state: Dictionary, row: Dictionary) -> int:
	var target := String(row.target_id)
	var room := MAX_STACK - item_qty(state, target)
	match String(row.kind):
		"material":
			room = CampResources.MAX_SAVED_BALANCE - CampResources.material_amount(state, target)
		"oil":
			return 0
	return maxi(0, int(room / int(row.qty)))


static func offer_unit_price(state: Dictionary, row: Dictionary, discount: int) -> int:
	var target := String(row.target_id)
	var listed := buy_price_of(state, int(row.base_price), discount)
	match String(row.kind):
		"material":
			return maxi(listed, int(row.qty) * highest_material_sale(target, state.has("five_class")) + 1)
		"item":
			return item_buy_price(state, target, discount)
	return listed


static func item_sell_price(state: Dictionary, item_id: String) -> int:
	var def := item_def(item_id)
	if def.is_empty():
		return 0
	return sell_price_of(state, int(def.sell_base))


static func can_credit_sale(state: Dictionary, payout: int) -> bool:
	return payout > 0 and payout <= CampResources.MAX_SAVED_BALANCE - int(state.get("gold", 0))


static func material_sell_price(state: Dictionary, mat_id: String) -> int:
	if not MATERIAL_SELL_BASE.has(mat_id):
		return 0
	return sell_price_of(state, int(MATERIAL_SELL_BASE[mat_id]))


static func inscription_sell_price(state: Dictionary, tier: int) -> int:
	var table: Array[int] = [48, 120, 240]
	var base: int = table[clampi(tier - 1, 0, 2)]
	return sell_price_of(state, base)


static func restock_cost(state: Dictionary) -> int:
	var sh := ensure_shop(state)
	var n := clampi(int(sh.get("restock_count", 0)), 0, MAX_DAILY_RESTOCKS)
	var base := buy_price_of(state, RESTOCK_BASE_GOLD * (1 + n), 0)
	var disc := clampf(float(CampNpcs.Keepsakes.total_bonuses(state).get("restock_disc", 0.0)), 0.0, float(_rules.restock_discount_cap))
	return maxi(1, int(round(float(base) * (1.0 - disc))))


static func wood_bundle_amount(camp: int) -> int:
	return ItemEffects.amount("open_wood", _rules, camp)


static func item_description(entry: Dictionary, camp: int) -> String:
	var desc := String(entry.desc)
	var kind := String(entry.use_kind)
	if desc.contains("{amount}") and "amount" in ItemEffects.spec(kind).get("variables", []):
		return CopyCatalog.item_desc_template(String(entry.id)).format({"amount": effect_amount(entry, camp)})
	return desc


static func effect_amount(entry: Dictionary, camp: int) -> int:
	return ItemEffects.amount(String(entry.use_kind), _rules, camp, entry.get("effect_args", {}))


## ── 营历日替特惠摊（确定性 4 格，绝不含秘银）─────────────────────────────────────
static func ensure_daily_offers(state: Dictionary, current_day: int, calendar_ctx: Dictionary = {}) -> Array:
	var sh := ensure_shop(state)
	var day_n := maxi(1, current_day)
	if int(sh.get("day", 0)) != day_n:
		sh["purchased_today"] = {}
	if int(sh.get("day", 0)) != day_n or (sh.get("offers", []) as Array).size() != DAILY_OFFER_COUNT:
		sh["day"] = day_n
		sh["restock_count"] = 0
		sh["offers"] = _roll_daily_offers(state, day_n, 0, calendar_ctx)
	return sh["offers"]


static func reroll_daily_offers(state: Dictionary, current_day: int, calendar_ctx: Dictionary = {}) -> Array:
	var sh := ensure_shop(state)
	var day_n := maxi(1, current_day)
	var new_day := int(sh.get("day", 0)) != day_n
	if new_day:
		sh["purchased_today"] = {}
		sh["day"] = day_n
	sh["restock_count"] = mini(MAX_DAILY_RESTOCKS, 1 if new_day else int(sh.get("restock_count", 0)) + 1)
	sh["offers"] = _roll_daily_offers(state, day_n, int(sh.restock_count), calendar_ctx)
	return sh["offers"]


static func _hash_pick(seed_val: int, day_n: int, restock_n: int, slot_i: int, modulo: int) -> int:
	if modulo <= 1:
		return 0
	var h := absi((seed_val * 73856093) ^ (day_n * 19349663) ^ ((restock_n + 1) * 83492791) ^ ((slot_i + 1) * 2654435761))
	return h % modulo


static func _roll_daily_offers(state: Dictionary, day_n: int, restock_n: int, calendar_ctx: Dictionary = {}) -> Array:
	var seed_val := int(state.get("seed", 0))
	var camp := maxi(1, int(state.get("camp", 1)))
	var offers: Array = []
	# 深副本预览只消费副本；命令校验通过后的实际生成才会扣货签。
	var order_category := Supplies.consume_order(state)

	# Slot 0: Discounted Material Pack (wood or one of 5 class materials; NEVER metal)
	var m_idx := _hash_pick(seed_val, day_n, restock_n, 0, DAILY_MAT_PACKS.size())
	var m_pack: Dictionary = DAILY_MAT_PACKS[m_idx]
	var m_disc := int(_rules.material_discount[_hash_pick(seed_val, day_n, restock_n, 10, 2)])
	offers.append({
		"slot": 0,
		"kind": "material",
		"target_id": String(m_pack.mat),
		"qty": int(m_pack.qty),
		"base_price": int(m_pack.base_price),
		"discount_pct": m_disc,
		"stock": int(m_pack.stock),
		"bought": 0,
	})

	# 预订时中间两席使用同一物品类别；普通货架仍保留补给与礼盒／药油的差异（当季与共振气象权重 ×2）。
	var cur_season := int(CalendarModel.date_dict(day_n).season)
	var day_ctx: Dictionary = calendar_ctx if (not calendar_ctx.is_empty() and int(calendar_ctx.get("day", -1)) == day_n) else CalendarModel.daily_conditions_light(day_n)
	var supply_pool: Array[Dictionary] = []
	var gift_pool: Array[Dictionary] = []
	for entry: Dictionary in ITEMS:
		var es := int(entry.get("season", -1))
		var wb := String(entry.get("weather_bonus", ""))
		if camp < int(entry.camp) or (es >= 0 and es != cur_season):
			continue
		if String(entry.category) == "supplies":
			supply_pool.append(entry)
			if es == cur_season or (not wb.is_empty() and CalendarModel.weather_resonance_matched(day_ctx, wb)):
				supply_pool.append(entry)
		elif String(entry.category) == "gifts":
			gift_pool.append(entry)
			if es == cur_season or (not wb.is_empty() and CalendarModel.weather_resonance_matched(day_ctx, wb)):
				gift_pool.append(entry)
	var slot1_pool := gift_pool if order_category == "gifts" else supply_pool
	var s_def: Dictionary = slot1_pool[_hash_pick(seed_val, day_n, restock_n, 1, slot1_pool.size())]
	var s_discount := int(_rules.gift_oil_discount) if order_category == "gifts" else int(_rules.supply_discount)
	offers.append({
		"slot": 1,
		"kind": "item",
		"target_id": String(s_def.id),
		"qty": 1,
		"base_price": int(s_def.buy_base),
		"discount_pct": s_discount,
		"stock": int(_rules.supply_stock),
		"bought": 0,
	})

	# Slot 2: 预订时复用对应物品池（保留当季与气象权重），否则为邻里礼盒或已解锁战油。
	var slot2_pool: Array[Dictionary] = []
	if not order_category.is_empty():
		var ordered_pool := gift_pool if order_category == "gifts" else supply_pool
		for entry: Dictionary in ordered_pool:
			slot2_pool.append({"kind": "item", "id": String(entry.id), "base_price": int(entry.buy_base)})
	else:
		for entry: Dictionary in gift_pool:
			slot2_pool.append({"kind": "item", "id": String(entry.id), "base_price": int(entry.buy_base)})
	var p2: Dictionary = slot2_pool[_hash_pick(seed_val, day_n, restock_n, 2, slot2_pool.size())]
	var p2_supply := order_category == "supplies"
	offers.append({
		"slot": 2,
		"kind": String(p2.kind),
		"target_id": String(p2.id),
		"qty": 1,
		"base_price": int(p2.base_price),
		"discount_pct": int(_rules.supply_discount) if p2_supply else int(_rules.gift_oil_discount),
		"stock": int(_rules.supply_stock) if p2_supply else int(_rules.gift_oil_stock),
		"bought": 0,
	})

	# Slot 3: Curio Collector Find (current-season & weather-resonant curios featured ×2 alongside general curios)
	var curio_pool: Array[Dictionary] = []
	for entry: Dictionary in ITEMS:
		var es := int(entry.get("season", -1))
		var wr := String(entry.get("weather_resonance", ""))
		if String(entry.category) == "curios" and camp >= int(entry.camp) and (es < 0 or es == cur_season):
			curio_pool.append(entry)
			if es == cur_season or (not wr.is_empty() and CalendarModel.weather_resonance_matched(day_ctx, wr)):
				curio_pool.append(entry)
	var c_def: Dictionary = curio_pool[_hash_pick(seed_val, day_n, restock_n, 3, curio_pool.size())]
	var c_disc := int(_rules.curio_discount[_hash_pick(seed_val, day_n, restock_n, 13, 2)])
	offers.append({
		"slot": 3,
		"kind": "item",
		"target_id": String(c_def.id),
		"qty": 1,
		"base_price": int(c_def.buy_base),
		"discount_pct": c_disc,
		"stock": int(_rules.curio_stock),
		"bought": 0,
	})
	return offers


## ── 远征风雅珍玩掉落（纯确定性，无 SL 漂移；当令四季与当候天气珍玩随气候加权掉落）─────────────
static func roll_expedition_curio(state: Dictionary, region: int, stage: int, edict_active: bool, season_override := -1, keepsake_bonuses := {}, calendar_ctx: Dictionary = {}) -> String:
	var wins := int(state.get("wins", 0))
	var seed_val := int(state.get("seed", 0))
	var boss: bool = (stage == Data.DUEL_STAGE)
	var chance := 65 if boss else 22
	if edict_active:
		chance = mini(95, chance * 2)
	if keepsake_bonuses.is_empty():
		keepsake_bonuses = CampNpcs.Keepsakes.total_bonuses(state)
	var ks_curio := float(keepsake_bonuses.get("curio_drop", 0.0))
	var disp_curio := float((curio_display_bonuses(state, calendar_ctx).bonuses as Dictionary).get("curio_drop", 0.0))
	var curio_bonus := ks_curio + disp_curio
	if curio_bonus > 0.001:
		chance = mini(95, int(round(float(chance) * (1.0 + curio_bonus))))
	var roll := absi((seed_val * 31337) ^ ((wins + 1) * 19937) ^ ((region + 1) * 997) ^ (stage * 131)) % 100
	if roll >= chance:
		return ""
	var cur_season := season_override if season_override >= 0 else current_season_for_state(state)
	var pool: Array[Dictionary] = []
	var weights: Array[int] = []
	var total_w := 0
	for entry: Dictionary in ITEMS:
		var es := int(entry.get("season", -1))
		if String(entry.category) == "curios" and region >= int(entry.get("min_region", 0)) and (es < 0 or es == cur_season):
			var w := int(entry.get("drop_weight", 10))
			var wr := String(entry.get("weather_resonance", ""))
			if not wr.is_empty() and not calendar_ctx.is_empty() and CalendarModel.weather_resonance_matched(calendar_ctx, wr):
				w *= 2
			pool.append(entry)
			weights.append(w)
			total_w += w
	if pool.is_empty() or total_w <= 0:
		return ""
	var pick := absi((seed_val * 7919) ^ ((wins + 3) * 4099) ^ (region * 257) ^ (stage * 53)) % total_w
	var acc := 0
	for i in pool.size():
		acc += weights[i]
		if pick < acc:
			return String(pool[i].id)
	return String(pool[0].id)


static func roll_edict_bonus_material(state: Dictionary, region: int, stage: int) -> String:
	var mats := ["iron", "hide", "dust", "ash", "amber"]
	var seed_val := int(state.get("seed", 0))
	var wins := int(state.get("wins", 0))
	var idx := absi((seed_val * 1013) ^ ((wins + 1) * 613) ^ (region * 97) ^ (stage * 29)) % mats.size()
	return mats[idx]


## ── 视图快照投影（只读副本，供 BagPage / ShopPage / ExpeditionPage 消费）────────────
static func _read_inventory(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("inventory", null)
	var probe := {"inventory": (raw as Dictionary).duplicate(true) if raw is Dictionary else default_inventory()}
	return ensure_inventory(probe)


static func _shop_for_day(state: Dictionary, day: int, calendar_ctx: Dictionary = {}) -> Dictionary:
	var read := state.duplicate(true)
	ensure_daily_offers(read, day, calendar_ctx)
	return read


## Normalize the day's shelf on a detached state. A rejected command never rolls the live shelf.
static func purchase_quote(state: Dictionary, day: int, action: String, id := "", qty := 1, calendar_ctx: Dictionary = {}) -> Dictionary:
	var read := _shop_for_day(state, day, calendar_ctx)
	return _purchase_quote(read, read.shop.offers, action, id, qty)


static func _purchase_quote(read: Dictionary, offers: Array, action: String, id := "", qty := 1) -> Dictionary:
	var price := 0
	var code: StringName = &""
	var args := []
	var remaining := 0
	var count := qty
	if qty < 1 or qty > CampResources.MAX_SAVED_BALANCE:
		return {"ok": false, "reason": CopyCatalog.action_reason(&"bag_shop.stock_shortfall"), "code": &"bag_shop.stock_shortfall", "gold_cost": 0, "qty": 0, "remaining": 0}
	var used := int(read.shop.restock_count)
	match action:
		"shop_buy_daily":
			var index := int(id) if id.is_valid_int() else -1
			if index < 0 or index >= offers.size():
				code = &"bag_shop.offer_missing"
			else:
				var row: Dictionary = offers[index]
				remaining = maxi(0, int(row.stock) - int(row.bought))
				if row.kind == "item":
					remaining = _purchase_room(read, String(row.target_id), remaining)
				price = offer_unit_price(read, row, int(row.discount_pct)) * count
				var units := int(row.qty) * count
				if count > remaining:
					code = &"bag_shop.offer_sold_out"
				elif row.kind == "oil":
					code = &"bag_shop.offer_sold_out"
				elif row.kind == "material" and CampResources.material_amount(read, String(row.target_id)) + units > CampResources.MAX_SAVED_BALANCE:
					code = &"bag_shop.stack_full"
				elif row.kind == "item" and item_qty(read, row.target_id) + units > MAX_STACK:
					code = &"bag_shop.stack_full"
		"shop_buy_staple":
			var def := item_def(id)
			if def.is_empty() or not def.get("staple", false):
				code = &"bag_shop.staple_missing"
			else:
				price = item_buy_price(read, id, 0) * count
				remaining = _purchase_room(read, id, MAX_STACK - item_qty(read, id))
				if int(read.camp) < int(def.camp):
					code = &"bag_shop.staple_level"
					args = [int(def.camp)]
				elif count > remaining:
					code = &"bag_shop.stack_full"
		"shop_restock":
			price = restock_cost(read)
			if used >= MAX_DAILY_RESTOCKS:
				code = &"bag_shop.restock_limit"
		_:
			code = &"action.unsupported"
	if code == &"" and int(read.gold) < price:
		code = &"resource.gold_shortfall"
		args = [price - int(read.gold)]
	return {"ok": code == &"", "reason": CopyCatalog.action_reason(code, args), "code": code, "args": args,
		"cost": 0, "gold_cost": price, "qty": count, "remaining": remaining, "used": used}


static func snapshot_bag(model: RefCounted, forge_snap: Dictionary = {}) -> Dictionary:
	var st: Dictionary = model.state
	var inv := _read_inventory(st)
	var camp := maxi(1, int(st.get("camp", 1)))
	if forge_snap.is_empty():
		forge_snap = ForgeWorkshop.snapshot(model)
	var slots_out: Array = []

	# 1. Materials (7 stored resources: wood, iron, hide, dust, ash, amber, metal)
	for entry: Dictionary in Data.MATERIALS:
		var mid := String(entry.id)
		var amt: int = int(st.wood) if mid == "wood" else int(model.material_amount(mid))
		slots_out.append({
			"key": "mat:" + mid,
			"kind": "material",
			"id": mid,
			"icon_id": mid,
			"name": String(entry.name),
			"category": "materials",
			"rarity": "common" if mid == "wood" else "uncommon",
			"qty": amt,
			"sellable": MATERIAL_SELL_BASE.has(mid) and amt > 0,
			"sell_unit": material_sell_price(st, mid),
			"short": String(entry.note),
			"desc": CopyCatalog.FEEDBACK["material_bag_desc_fmt"] % String(entry.note),
			"usable": false,
		})
	var metals := int(st.get("metals", 0))
	slots_out.append({
		"key": "mat:metal",
		"kind": "material",
		"id": "metal",
		"icon_id": "metal",
		"name": GameText.interface("bag_shop.snapshot_bag.name"),
		"category": "materials",
		"rarity": "epic",
		"qty": metals,
		"sellable": false,
		"sell_unit": 0,
		"short": GameText.interface("bag_shop.snapshot_bag.short") % Data.METAL_CAP,
		"desc": CopyCatalog.material_desc("metal", CopyFormat.duration_words(Data.METAL_PERIOD)),
		"usable": false,
	})

	# 2. Tangible Bag Items (supplies, gifts, curios & seasonal specialties)
	var cur_season_bag := current_season_for_state(st)
	var owned_map: Dictionary = inv.items
	var curio_disp := displayed_curio_ids(st)
	var cal_ctx := CalendarModel.context_of(model)
	var curio_bon := curio_display_bonuses(st, cal_ctx)
	var in_season_disp: Array = curio_bon.in_season_ids
	var locked_list: Array = inv.locked_items
	var unseen_list: Array = inv.unseen
	var unseen_by_cat := {"all": 0, "materials": 0, "supplies": 0, "gifts": 0, "curios": 0, "spoils": 0, "keepsakes": 0, "fish": 0, "gear": 0}
	for entry: Dictionary in ITEMS:
		var iid := String(entry.id)
		var qty := maxi(0, int(owned_map.get(iid, 0)))
		if qty <= 0:
			continue
		var use_kind := String(entry.use_kind)
		var effect := ItemEffects.spec(use_kind)
		var use_target := String(effect.get("target", ""))
		var desc_txt := item_description(entry, camp)
		if entry.category == "spoils": desc_txt += "\n" + GameText.npc_interactions("spoil.hint")
		var item_season := int(entry.get("season", -1))
		var is_disp := curio_disp.has(iid)
		var is_locked := locked_list.has(iid)
		var is_unseen := unseen_list.has(iid)
		var sell_chk := can_sell_item_qty(st, iid, 1)
		var fx: Dictionary = CURIO_DISPLAY_EFFECTS.get(iid, {})
		var disp_in_season := in_season_disp.has(iid)
		var disp_fx_text := String(fx.get("label", ""))
		if disp_in_season and not disp_fx_text.is_empty():
			disp_fx_text += GameText.interface("bag_shop.snapshot_bag")
		if is_unseen:
			unseen_by_cat["all"] = int(unseen_by_cat["all"]) + 1
			var ucat := String(entry.category)
			unseen_by_cat[ucat] = int(unseen_by_cat.get(ucat, 0)) + 1
		slots_out.append({
			"key": "item:" + iid,
			"kind": "item",
			"id": iid,
			"icon_id": String(entry.get("icon_id", iid)),
			"name": String(entry.name),
			"category": String(entry.category),
			"rarity": String(entry.rarity),
			"season": item_season,
			"season_tag": season_tag_for(entry),
			"in_season": item_season >= 0 and item_season == cur_season_bag,
			"qty": qty,
			"owner": GameText.interface("bag_shop.snapshot_bag.owner") if is_disp else "",
			"can_display": is_curio_id(iid),
			"displayed": is_disp,
			"display_effect_text": disp_fx_text,
			"display_in_season": disp_in_season,
			"locked": is_locked,
			"unseen": is_unseen,
			"sellable": bool(sell_chk.ok),
			"sell_max_qty": int(sell_chk.max_qty),
			"sell_block_reason": String(sell_chk.reason),
			"sell_unit": item_sell_price(st, iid),
			"short": String(entry.short),
			"desc": desc_txt,
			"usable": effect.get("handler", "display") != "display",
			"use_target": use_target,
			"use_blocked": "" if use_target in ["member", "neighbor"] else String(model.availability("bag_use", iid).get("reason", "")),
			"use_kind": use_kind,
			"use_label": String(entry.use_label),
			"bond_gain": int(entry.get("bond_gain", 0)),
			"artisan_bond_gain": int(entry.get("artisan_bond_gain", 0)),
			"season_bond_gain": int(entry.get("season_bond_gain", 0)),
			"giver_npc": String(entry.get("giver_npc", "")),
			"giver_name": String(CampNpcs.npc_of(String(entry.get("giver_npc", ""))).get("name", "")) if not String(entry.get("giver_npc", "")).is_empty() else "",
			"festival_id": String(entry.get("festival_id", "")),
			"festival_name": CampNpcs.Festivals.festival_name(String(entry.get("festival_id", ""))) if not String(entry.get("festival_id", "")).is_empty() else "",
			"fav_recipient": String(entry.get("fav_recipient", "")),
			"osuzu_note": String(entry.get("osuzu_note", "")),
			"codex_source": String(entry.get("codex_source", "")),
		})

	# 2b. Lv.5 Neighbor Keepsakes ("挚友信物" · strictly non-sellable, hybrid passive + max-3 equipped)
	var ks_owned := CampNpcs.Keepsakes.owned_ids(st)
	var ks_equipped := CampNpcs.Keepsakes.equipped_ids(st)
	for ks_id: String in ks_owned:
		var ks := CampNpcs.Keepsakes.keepsake_of_id(ks_id)
		if ks.is_empty():
			continue
		var giver_id := String(ks.npc_id)
		var giver := CampNpcs.npc_of(giver_id)
		var giver_name := String(giver.get("name", giver_id))
		var giver_title := String(giver.get("title", Glossary.bond_title(5)))
		var is_eq := ks_equipped.has(ks_id)
		slots_out.append({
			"key": "ks:" + ks_id,
			"kind": "keepsake",
			"id": ks_id,
			"icon_id": ks_id,
			"name": String(ks.name),
			"category": "keepsakes",
			"rarity": "epic",
			"qty": 1,
			"owner": GameText.interface("bag_shop.snapshot_bag.owner_2") if is_eq else "",
			"equipped": is_eq,
			"sellable": false,
			"sell_unit": 0,
			"npc_id": giver_id,
			"npc_name": giver_name,
			"npc_title": giver_title,
			"quote": String(ks.quote),
			"passive_text": String(ks.passive_text),
			"equip_text": String(ks.equip_text),
			"short": CopyFormat.meta(giver_name, String(ks.equip_text)),
			"desc": String(ks.quote),
			"usable": true,
			"use_kind": "equip_keepsake",
			"use_label": GameText.interface("bag_shop.snapshot_bag.use_label") if is_eq else GameText.interface("bag_shop.snapshot_bag_2"),
		})

	# 4b. Caught Pond Fish & Coffers (projected dynamically from camp_forage.fish_bag; keeps BagShop.ITEMS unchanged)
	var forage_raw: Dictionary = st.get("camp_forage", {}) if st.get("camp_forage") is Dictionary else {}
	var fish_bag: Dictionary = forage_raw.get("fish_bag", {}) if forage_raw.get("fish_bag") is Dictionary else {}
	var fish_locked: Array = forage_raw.get("locked_fish", []) if forage_raw.get("locked_fish") is Array else []
	var fish_released: Array = forage_raw.get("released_kings", []) if forage_raw.get("released_kings") is Array else []
	var sell_bonus_rate := float(sell_bonus_pct(st)) / 100.0
	var bulk_fish_count := 0
	var bulk_fish_gold := 0
	var fish_entries: Array[Dictionary] = []
	for fraw in CampForage.fish_pool():
		if not (fraw is Dictionary):
			continue
		var fid := String(fraw.get("id", ""))
		var fqty := maxi(0, int(fish_bag.get(fid, 0)))
		if fqty <= 0:
			continue
		fish_entries.append({"def": fraw, "qty": fqty})
	fish_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(CampForage.RARITY_ORDER.get(String(a.def.get("rarity", "common")), 0))
		var rb := int(CampForage.RARITY_ORDER.get(String(b.def.get("rarity", "common")), 0))
		if ra != rb:
			return ra > rb
		return float(a.def.get("gold_mult", 1.0)) > float(b.def.get("gold_mult", 1.0)))
	for fe: Dictionary in fish_entries:
		var fdef: Dictionary = fe.def
		var fid := String(fdef.id)
		var fqty := int(fe.qty)
		var frar := String(fdef.get("rarity", "common"))
		var is_lk := fish_locked.has(fid)
		var is_king := bool(fdef.get("is_king", false))
		var is_coffer := bool(fdef.get("is_coffer", false))
		var is_rel := fish_released.has(fid)
		var unit_p := CampForage.fish_sell_price(st, fid, sell_bonus_rate)
		if (not is_lk) and (not is_coffer) and frar in ["common", "uncommon"]:
			bulk_fish_count += fqty
			bulk_fish_gold += fqty * unit_p
		var short_txt := GameText.camp_ui("camp_forage.bag.coffer_short") if is_coffer else (GameText.camp_ui("camp_forage.bag.king_short") if is_king else GameText.camp_ui("camp_forage.bag.fish_short"))
		var season_list: Array = fdef.get("seasons", [])
		var s_tag := ""
		if season_list.size() == 1:
			var si := int(season_list[0])
			if si >= 0 and si < SEASON_NAMES.size():
				s_tag = GameText.interface("bag_shop.season_tag_for") % SEASON_NAMES[si]
		slots_out.append({
			"key": "fish:" + fid,
			"kind": "fish",
			"id": fid,
			"icon_id": "fish_" + fid,
			"name": String(fdef.name),
			"category": "fish",
			"rarity": frar,
			"season_tag": s_tag,
			"qty": fqty,
			"owner": GameText.camp_ui("camp_forage.bag.btn_released") if is_rel else "",
			"locked": is_lk,
			"is_king": is_king,
			"is_released": is_rel,
			"is_coffer": is_coffer,
			"sellable": (not is_lk) and unit_p > 0,
			"sell_max_qty": 0 if is_lk else fqty,
			"sell_unit": unit_p,
			"short": short_txt,
			"desc": short_txt,
			"usable": is_coffer or (is_king and not is_rel),
			"use_kind": "open_coffer" if is_coffer else ("release_king" if is_king else "fish_catch"),
			"use_label": GameText.camp_ui("camp_forage.bag.btn_open_coffer") if is_coffer else (GameText.camp_ui("camp_forage.bag.btn_release") if is_king else ""),
		})

	# Counts per category & curio/keepsake/trinket/spoil collection progress
	var counts := {"all": 0, "materials": 0, "supplies": 0, "gifts": 0, "trinkets": 0, "curios": 0, "spoils": 0, "keepsakes": 0, "fish": 0, "gear": 0}
	for s: Dictionary in slots_out:
		if int(s.qty) > 0:
			counts["all"] = int(counts["all"]) + 1
			var cat := String(s.category)
			counts[cat] = int(counts.get(cat, 0)) + 1

	var curio_total := curio_defs().size()
	var curio_disc := 0
	var disc_list: Array = inv.discovered
	for cdef: Dictionary in curio_defs():
		if disc_list.has(String(cdef.id)):
			curio_disc += 1
	var trinket_total := trinket_defs().size()
	var trinket_disc := 0
	for tdef: Dictionary in trinket_defs():
		if disc_list.has(String(tdef.id)):
			trinket_disc += 1

	var disp_curio_entries: Array = []
	for cid: String in curio_disp:
		var cdef := item_def(cid)
		var fx: Dictionary = CURIO_DISPLAY_EFFECTS.get(cid, {})
		var is_s := in_season_disp.has(cid)
		var fx_txt := String(fx.get("label", ""))
		if is_s and not fx_txt.is_empty():
			fx_txt += GameText.interface("bag_shop.snapshot_bag")
		disp_curio_entries.append({
			"id": cid,
			"name": String(cdef.get("name", cid)),
			"icon_id": cid,
			"rarity": String(cdef.get("rarity", "rare")),
			"effect_text": fx_txt,
			"in_season": is_s,
		})

	var charms: Dictionary = inv.charms
	return {
		"slots": slots_out,
		"counts": counts,
		"charms": {
			"fortune_wins": int(charms.get("fortune_wins", 0)),
			"edict_wins": int(charms.get("edict_wins", 0)),
			"drum_wins": int(charms.get("drum_wins", 0)),
			"temper_ready": int(charms.get("temper_ready", 0)),
		},
		"curio_discovered": curio_disc,
		"curio_total": curio_total,
		"bulk_fish_count": bulk_fish_count,
		"bulk_fish_gold": bulk_fish_gold,
		"released_kings": fish_released.duplicate(),
		"trinket_discovered": trinket_disc,
		"trinket_total": trinket_total,
		"displayed_curios": curio_disp,
		"displayed_curio_entries": disp_curio_entries,
		"curio_max_displayed": MAX_DISPLAYED_CURIOS,
		"curio_active_sets": curio_bon.active_sets,
		"curio_bonus_summary": curio_bon.summary,
		"unseen_count": int(unseen_by_cat["all"]),
		"unseen_by_category": unseen_by_cat,
		"keepsake_count": ks_owned.size(),
		"keepsake_total": CampNpcs.Keepsakes.KEEPSAKES.size(),
		"keepsake_max_equipped": CampNpcs.Keepsakes.MAX_EQUIPPED,
		"equipped_keepsakes": ks_equipped,
		"keepsake_bonus_summary": CampNpcs.Keepsakes.active_bonus_summary(st),
		"seasonal_discovered": seasonal_discovered_count(st),
		"seasonal_total": seasonal_item_defs().size(),
		"seasonal_discovered_ids": seasonal_discovered_ids(st),
		"discovered": (inv.discovered as Array).duplicate(),
		"proprietor": _proprietor_snapshot(st),
		"targets": forge_snap.get("equip_targets", []).duplicate(true),
		"used_total": int((inv.stats as Dictionary).get("used_total", 0)),
		"curios_found": int((inv.stats as Dictionary).get("curios_found", 0)),
	}


static func snapshot_shop(model: RefCounted, _forge_snap: Dictionary = {}) -> Dictionary:
	var day_n: int = model.journey_day()
	var st := _shop_for_day(model.state, day_n, CalendarModel.context_of(model))
	var camp := maxi(1, int(st.get("camp", 1)))
	var raw_offers: Array = st.shop.offers
	var sh: Dictionary = st.shop
	var gold := int(st.get("gold", 0))

	# 1. Daily Rotating Offers
	var daily_out: Array = []
	for i in raw_offers.size():
		var row: Dictionary = raw_offers[i]
		var kind := String(row.kind)
		var tid := String(row.target_id)
		var qty := int(row.qty)
		var stock := int(row.stock)
		var quote := _purchase_quote(st, raw_offers, "shop_buy_daily", str(i))
		var price := int(quote.gold_cost)
		var orig_price := offer_unit_price(st, row, 0)
		var disc := maxi(0, roundi(100.0 * (orig_price - price) / maxi(1, orig_price)))
		var label := tid
		var icon_id := tid
		var rarity := "common"
		var short_txt := ""
		var desc_txt := ""
		var season_tag := ""
		if kind == "material":
			label = "%s ×%d" % [Data.material_name(tid), qty]
			icon_id = tid
			rarity = "common" if tid == "wood" else "uncommon"
			short_txt = GameText.interface("bag_shop.snapshot_shop.short_txt")
			desc_txt = GameText.interface("bag_shop.snapshot_shop.desc_txt") % [qty, CopyFormat.resource_icon(tid)]
		else:
			var idef := item_def(tid)
			label = String(idef.get("name", tid))
			icon_id = tid
			rarity = String(idef.get("rarity", "common"))
			short_txt = String(idef.get("short", ""))
			desc_txt = String(idef.get("desc", ""))
			season_tag = season_tag_for(idef)
		daily_out.append({
			"slot": i,
			"kind": kind,
			"target_id": tid,
			"icon_id": icon_id,
			"name": label,
			"qty": qty,
			"rarity": rarity,
			"season_tag": season_tag,
			"discount_pct": disc,
			"price": price,
			"orig_price": orig_price,
			"stock": stock,
			"remaining": quote.remaining,
			"capacity": _offer_capacity(st, row),
			"short": short_txt,
			"desc": desc_txt,
			"action": quote,
		})

	# 2. Permanent Staples Shelf
	var staples_out: Array = []
	for entry: Dictionary in ITEMS:
		if not bool(entry.get("staple", false)):
			continue
		var iid := String(entry.id)
		var req_camp := int(entry.camp)
		var unlocked := camp >= req_camp
		var quotes := {}
		for count in [1, 5]:
			quotes[count] = _purchase_quote(st, raw_offers, "shop_buy_staple", iid, count)
		var quote: Dictionary = quotes[1]
		var price := int(quote.gold_cost)
		var owned := item_qty(st, iid)
		var desc_txt := item_description(entry, camp)
		staples_out.append({
			"id": iid,
			"icon_id": String(entry.get("icon_id", iid)),
			"name": String(entry.name),
			"category": String(entry.category),
			"rarity": String(entry.rarity),
			"camp": req_camp,
			"unlocked": unlocked,
			"price": price,
			"owned": owned,
			"day_limited": daily_purchase_limit(iid) > 0,
			"stock_room": MAX_STACK - owned,
			"quotes": quotes,
			"short": String(entry.short),
			"desc": desc_txt,
			"action": quote,
		})

	# 3. Consignment Sellable Rows (trinkets, curios & spoils first, then gifts/supplies, then materials, then unequipped inscriptions)
	var sell_out: Array = []
	var dup_curio_gold := 0
	var dup_curio_count := 0
	var dup_trinket_gold := 0
	var dup_trinket_count := 0
	for cat_filter in ["trinkets", "curios", "spoils", "gifts", "supplies"]:
		for entry: Dictionary in ITEMS:
			if String(entry.category) != cat_filter:
				continue
			var iid := String(entry.id)
			var qty := item_qty(st, iid)
			if qty <= 0:
				continue
			var sell_chk := can_sell_item_qty(st, iid, 1)
			var max_sell := int(sell_chk.max_qty)
			var unit_p := item_sell_price(st, iid)
			if cat_filter == "curios" and qty > 1 and not is_item_locked(st, iid):
				dup_curio_count += (qty - 1)
				dup_curio_gold += (qty - 1) * unit_p
			elif cat_filter == "trinkets" and qty > 1 and not is_item_locked(st, iid):
				dup_trinket_count += (qty - 1)
				dup_trinket_gold += (qty - 1) * unit_p
			if max_sell <= 0:
				continue
			var short_sell := (GameText.interface("bag_shop.snapshot_shop.short_sell") % max_sell) if is_curio_displayed(st, iid) else String(entry.short)
			sell_out.append({
				"key": "item:" + iid,
				"kind": "item",
				"id": iid,
				"icon_id": String(entry.get("icon_id", iid)),
				"name": String(entry.name),
				"category": cat_filter,
				"rarity": String(entry.rarity),
				"qty": max_sell,
				"unit_price": unit_p,
				"short": short_sell,
				"osuzu_note": String(entry.get("osuzu_note", "")),
			})
	# 3b. Unlocked Pond Fish eligible for Yorozuya consignment (inherits Osuzu + Spouse sell bonuses)
	var shop_forage: Dictionary = st.get("camp_forage", {}) if st.get("camp_forage") is Dictionary else {}
	var shop_fish_bag: Dictionary = shop_forage.get("fish_bag", {}) if shop_forage.get("fish_bag") is Dictionary else {}
	var shop_fish_locked: Array = shop_forage.get("locked_fish", []) if shop_forage.get("locked_fish") is Array else []
	var shop_sell_rate := float(sell_bonus_pct(st)) / 100.0
	var shop_bulk_fish_count := 0
	var shop_bulk_fish_gold := 0
	var shop_fish_rows: Array[Dictionary] = []
	for fraw in CampForage.fish_pool():
		if not (fraw is Dictionary):
			continue
		var fid := String(fraw.get("id", ""))
		var fqty := maxi(0, int(shop_fish_bag.get(fid, 0)))
		if fqty <= 0 or shop_fish_locked.has(fid):
			continue
		var unit_p := CampForage.fish_sell_price(st, fid, shop_sell_rate)
		var frar := String(fraw.get("rarity", "common"))
		if (not bool(fraw.get("is_coffer", false))) and frar in ["common", "uncommon"]:
			shop_bulk_fish_count += fqty
			shop_bulk_fish_gold += fqty * unit_p
		shop_fish_rows.append({
			"key": "fish:" + fid,
			"kind": "fish",
			"id": fid,
			"icon_id": "fish_" + fid,
			"name": String(fraw.name),
			"category": "fish",
			"rarity": frar,
			"qty": fqty,
			"unit_price": unit_p,
			"short": GameText.camp_ui("camp_forage.bag.fish_short"),
		})
	shop_fish_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(CampForage.RARITY_ORDER.get(String(a.rarity), 0))
		var rb := int(CampForage.RARITY_ORDER.get(String(b.rarity), 0))
		return ra > rb if ra != rb else int(a.unit_price) > int(b.unit_price))
	sell_out.append_array(shop_fish_rows)

	for mid: String in ["wood", "iron", "hide", "dust", "ash", "amber"]:
		var amt: int = int(st.wood) if mid == "wood" else int(model.material_amount(mid))
		if amt <= 0:
			continue
		sell_out.append({
			"key": "mat:" + mid,
			"kind": "material",
			"id": mid,
			"icon_id": mid,
			"name": Data.material_name(mid),
			"category": "materials",
			"rarity": "common" if mid == "wood" else "uncommon",
			"qty": amt,
			"unit_price": material_sell_price(st, mid),
			"short": GameText.interface("bag_shop.snapshot_shop.short"),
		})

	var restock := _purchase_quote(st, raw_offers, "shop_restock")
	return {
		"day": day_n,
		"camp": camp,
		"gold": gold,
		"daily": daily_out,
		"staples": staples_out,
		"sell_rows": sell_out,
		"dup_curio_count": dup_curio_count,
		"dup_curio_gold": dup_curio_gold,
		"dup_trinket_count": dup_trinket_count,
		"dup_trinket_gold": dup_trinket_gold,
		"bulk_fish_count": shop_bulk_fish_count,
		"bulk_fish_gold": shop_bulk_fish_gold,
		"restock": {
			"cost": restock.gold_cost,
			"used": restock.used,
			"max": MAX_DAILY_RESTOCKS,
			"ok": restock.ok,
			"reason": restock.reason,
		},
		"proprietor": _proprietor_snapshot(st),
		"stats": (sh.get("stats", {}) as Dictionary).duplicate(true),
		"order": Supplies.order_for(model.state),
		"order_owned": Supplies._qty(model.state, Supplies.ORDER),
	}


static func _proprietor_snapshot(state: Dictionary) -> Dictionary:
	var lv := proprietor_bond_level(state)
	return {
		"id": PROPRIETOR_NPC_ID,
		"name": Glossary.npc_name(PROPRIETOR_NPC_ID),
		"title": Glossary.npc_title(PROPRIETOR_NPC_ID),
		"bond_level": lv,
		"bond_title": CampNpcs.bond_title(lv),
		"buy_discount_pct": buy_discount_pct(state),
		"sell_bonus_pct": sell_bonus_pct(state),
	}
