extends RefCounted
## Inventory, displayed curios, consumables and shop offers.
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Format = preload("res://scripts/services/save_format.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")


const RETIRED_ITEMS := [Supplies.MEDKIT, "temper_sand", "war_drum_order"]


static func register(registry: Dictionary) -> void:
	registry[&"bag_shop"] = {"validate": validate_slice, "after": []}


static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	# 行囊与商铺（v14）：旧档缺省时初始化为空行囊/空商铺；存在时按白名单校验。
	if source.has("inventory"):
		var inv_data := _inventory_block(source.get("inventory", null))
		if inv_data.is_empty():
			return false
		result["inventory"] = inv_data
	else:
		result["inventory"] = BagShop.default_inventory()
	if source.has("shop"):
		var shop_data := _shop_block(source.get("shop", null))
		if shop_data.is_empty():
			return false
		result["shop"] = shop_data
	else:
		result["shop"] = BagShop.default_shop()
	return true


static func _inventory_block(source: Variant) -> Dictionary:
	if not source is Dictionary:
		return {}
	var raw_items: Variant = source.get("items", {})
	if not raw_items is Dictionary:
		return {}
	var items := {}
	for k in raw_items:
		if not k is String:
			return {}
		if String(k) in RETIRED_ITEMS:
			continue
		if not BagShop.is_known_item(String(k)):
			return {}
		if not Format.whole(raw_items[k], 0, BagShop.MAX_STACK):
			return {}
		var amt := int(raw_items[k])
		if amt > 0:
			items[String(k)] = amt
	var raw_disc: Variant = source.get("discovered", [])
	if not raw_disc is Array:
		return {}
	var discovered: Array = []
	for d in raw_disc:
		if not d is String:
			return {}
		if String(d) in RETIRED_ITEMS:
			continue
		if not BagShop.is_known_item(String(d)):
			return {}
		if not discovered.has(String(d)):
			discovered.append(String(d))
	var raw_disp: Variant = source.get("displayed_curios", [])
	if not raw_disp is Array or (raw_disp as Array).size() > BagShop.MAX_DISPLAYED_CURIOS:
		return {}
	var displayed_curios: Array = []
	for dc in raw_disp:
		if not dc is String or not BagShop.is_curio_id(String(dc)):
			return {}
		var sdc := String(dc)
		if int(items.get(sdc, 0)) > 0 and not displayed_curios.has(sdc):
			displayed_curios.append(sdc)
	var raw_locked: Variant = source.get("locked_items", [])
	if not raw_locked is Array:
		return {}
	var locked_items: Array = []
	for li in raw_locked:
		if not li is String:
			return {}
		if String(li) in RETIRED_ITEMS:
			continue
		if not BagShop.is_known_item(String(li)):
			return {}
		var sli := String(li)
		if not locked_items.has(sli):
			locked_items.append(sli)
	var raw_unseen: Variant = source.get("unseen", [])
	if not raw_unseen is Array:
		return {}
	var unseen: Array = []
	for ui_id in raw_unseen:
		if not ui_id is String:
			return {}
		if String(ui_id) in RETIRED_ITEMS:
			continue
		if not BagShop.is_known_item(String(ui_id)):
			return {}
		var sui := String(ui_id)
		if int(items.get(sui, 0)) > 0 and not unseen.has(sui):
			unseen.append(sui)
	var raw_charms: Variant = source.get("charms", {})
	if not raw_charms is Dictionary:
		return {}
	if not Format.whole(raw_charms.get("fortune_wins", 0), 0, BagShop.MAX_CHARM_WINS):
		return {}
	if not Format.whole(raw_charms.get("edict_wins", 0), 0, BagShop.MAX_CHARM_WINS):
		return {}
	if not Format.whole(raw_charms.get("drum_wins", 0), 0, BagShop.MAX_CHARM_WINS):
		return {}
	if not Format.whole(raw_charms.get("temper_ready", 0), 0, BagShop.MAX_TEMPER_STACK):
		return {}
	var raw_stats: Variant = source.get("stats", {})
	if not raw_stats is Dictionary:
		return {}
	if not Format.whole(raw_stats.get("used_total", 0), 0, 1000000000):
		return {}
	if not Format.whole(raw_stats.get("curios_found", 0), 0, 1000000000):
		return {}
	var raw_prep: Variant = source.get("expedition_prep", Supplies.default_preparations())
	if not raw_prep is Array or (raw_prep as Array).size() > 2:
		return {}
	var expedition_prep := Supplies.default_preparations()
	for i in (raw_prep as Array).size():
		var row: Variant = raw_prep[i]
		if not row is Dictionary:
			return {}
		var stage: Variant = row.get("stage", "")
		var bento: Variant = row.get("bento", "")
		if row.has("medkit") and not row.get("medkit") is bool:
			return {}
		if row.has("scout") and not row.get("scout") is bool:
			return {}
		if not stage is String or not bento is String:
			return {}
		if not String(stage).is_empty() and Expedition.index_of_id(String(stage)) < 0:
			return {}
		if String(stage).is_empty() and not String(bento).is_empty():
			return {}
		expedition_prep[i] = {"stage": stage, "bento": bento}
	return {
		"items": items,
		"discovered": discovered,
		"displayed_curios": displayed_curios,
		"locked_items": locked_items,
		"unseen": unseen,
		"charms": {
			"fortune_wins": int(raw_charms.get("fortune_wins", 0)),
			"edict_wins": int(raw_charms.get("edict_wins", 0)),
			"drum_wins": int(raw_charms.get("drum_wins", 0)),
			"temper_ready": int(raw_charms.get("temper_ready", 0)),
		},
		"stats": {
			"used_total": int(raw_stats.get("used_total", 0)),
			"curios_found": int(raw_stats.get("curios_found", 0)),
		},
		"expedition_prep": expedition_prep,
	}


static func _shop_block(source: Variant) -> Dictionary:
	if not source is Dictionary:
		return {}
	if not Format.whole(source.get("day", 0), 0, 1000000000):
		return {}
	if not Format.whole(source.get("restock_count", 0), 0, BagShop.MAX_DAILY_RESTOCKS):
		return {}
	var raw_purchases: Variant = source.get("purchased_today", {})
	if not raw_purchases is Dictionary:
		return {}
	var purchased_today := {}
	for key: Variant in raw_purchases:
		if not key is String or not Format.whole(raw_purchases[key], 0, BagShop.MAX_STACK):
			return {}
		if BagShop.daily_purchase_limit(key) > 0:
			purchased_today[key] = int(raw_purchases[key])
	var raw_offers: Variant = source.get("offers", [])
	if not raw_offers is Array or (raw_offers as Array).size() > BagShop.DAILY_OFFER_COUNT:
		return {}
	var offers: Array = []
	var retired_offer := false
	for row in raw_offers:
		if not row is Dictionary:
			return {}
		var kind_raw: Variant = row.get("kind", "")
		var tid_raw: Variant = row.get("target_id", "")
		if not kind_raw is String or not tid_raw is String:
			return {}
		var kind := String(kind_raw)
		var tid := String(tid_raw)
		if (kind == "oil" and not ForgeWorkshop.oil_def(tid).is_empty()) or (kind == "item" and tid in RETIRED_ITEMS):
			retired_offer = true
			continue
		if kind == "material":
			if not BagShop.MATERIAL_SELL_BASE.has(tid):
				return {}
		elif kind == "item":
			if not BagShop.is_known_item(tid):
				return {}
		else:
			return {}
		if not Format.whole(row.get("slot", 0), 0, BagShop.DAILY_OFFER_COUNT - 1):
			return {}
		if not Format.whole(row.get("qty", 1), 1, 999):
			return {}
		if not Format.whole(row.get("base_price", 1), 1, 1000000):
			return {}
		if not Format.whole(row.get("discount_pct", 0), 0, 50):
			return {}
		if not Format.whole(row.get("stock", 1), 1, 99):
			return {}
		if not Format.whole(row.get("bought", 0), 0, 99):
			return {}
		offers.append({
			"slot": int(row.get("slot", 0)),
			"kind": kind,
			"target_id": tid,
			"qty": int(row.get("qty", 1)),
			"base_price": int(row.get("base_price", 1)),
			"discount_pct": int(row.get("discount_pct", 0)),
			"stock": int(row.get("stock", 1)),
			"bought": mini(int(row.get("bought", 0)), int(row.get("stock", 1))),
		})
	if retired_offer:
		offers.clear()
	var raw_stats: Variant = source.get("stats", {})
	if not raw_stats is Dictionary:
		return {}
	for sk in ["bought_total", "sold_total", "gold_spent", "gold_earned"]:
		if not Format.whole(raw_stats.get(sk, 0), 0, 1000000000000):
			return {}
	var raw_order: Variant = source.get("order", {})
	if not raw_order is Dictionary or (raw_order as Dictionary).size() > 1:
		return {}
	var order := {}
	if not (raw_order as Dictionary).is_empty():
		var category: Variant = raw_order.get("category", "")
		if not category is String or not Supplies.ORDER_CATEGORIES.has(String(category)):
			return {}
		order = {"category": category}
	return {
		"day": int(source.get("day", 0)),
		"restock_count": int(source.get("restock_count", 0)),
		"offers": offers,
		"purchased_today": purchased_today,
		"order": order,
		"stats": {
			"bought_total": int(raw_stats.get("bought_total", 0)),
			"sold_total": int(raw_stats.get("sold_total", 0)),
			"gold_spent": int(raw_stats.get("gold_spent", 0)),
			"gold_earned": int(raw_stats.get("gold_earned", 0)),
		},
	}
