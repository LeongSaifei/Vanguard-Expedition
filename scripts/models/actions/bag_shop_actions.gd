class_name BagShopActions
extends RefCounted
## Domain ActionRegistry handlers for Bag inventory, Yorozuya Shop, and Caravan trading actions.

const BagArrangement = preload("res://scripts/models/workshop/bag_arrangement.gd")
const BagItemUse = preload("res://scripts/models/workshop/bag_item_use.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampOccasions = preload("res://scripts/models/camp/camp_occasion_transactions.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const ShopTransactions = preload("res://scripts/models/workshop/shop_transactions.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


const DOMAIN := &"bag_shop"
const ACTIONS: Array[String] = [
	"camp_caravan_buy",
	"bag_equip_keepsake",
	"bag_display_curio",
	"bag_toggle_lock",
	"bag_mark_seen",
	"bag_use",
	"shop_buy_daily",
	"shop_buy_staple",
	"shop_restock",
	"shop_sell_item",
	"shop_sell_material",
	"shop_sell_inscription",
	"shop_sell_curios_all",
	"shop_sell_trinkets_all",
]


static func register(registry: ActionRegistry) -> void:
	registry.register_actions(ACTIONS, Callable(BagShopActions, "availability"), Callable(BagShopActions, "execute"), DOMAIN)


static func availability(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var parts := raw_id.split("@")
	var id := String(parts[0])
	var option := String(parts[1]) if parts.size() > 1 else ""
	var state: Dictionary = model.state
	var reason := ""
	var code: StringName = &""
	var args := []
	match action:
		"camp_caravan_buy":
			return CampOccasions.caravan(model, id, false)
		"bag_equip_keepsake":
			reason = String(BagArrangement.equip_keepsake(model, id, false).get("reason", ""))
		"bag_display_curio":
			reason = String(BagArrangement.display_curio(model, id, false).get("reason", ""))
		"bag_toggle_lock":
			reason = String(BagArrangement.toggle_lock(model, id, false).get("reason", ""))
		"bag_mark_seen":
			pass
		"bag_use":
			return BagItemUse.availability(model, id, option)
		"shop_buy_daily", "shop_buy_staple", "shop_restock":
			var qty := 1 if option.is_empty() else (int(option) if option.is_valid_int() else 0)
			return BagShop.purchase_quote(state, model.journey_day(), action, id, qty, model.camp_calendar_context)
		"shop_sell_item":
			var qty := 1 if option.is_empty() else (int(option) if option.is_valid_int() else 0)
			var sell_chk := BagShop.can_sell_item_qty(state, id, qty)
			if qty <= 0:
				code = &"bag_shop.stock_shortfall"
			if not bool(sell_chk.ok):
				reason = String(sell_chk.reason)
			elif qty > 0 and not BagShop.can_credit_sale(state, qty * BagShop.item_sell_price(state, id)):
				reason = GameText.interface("trade.quantity_unavailable")
		"shop_sell_material":
			if not BagShop.MATERIAL_SELL_BASE.has(id):
				reason = CopyCatalog.FEEDBACK["material_unsellable"]
			else:
				var have: int = int(state.wood) if id == "wood" else model.material_amount(id)
				var qty := 1 if option.is_empty() else (int(option) if option.is_valid_int() else 0)
				if qty <= 0 or qty > have:
					code = &"bag_shop.stock_shortfall"
				elif not BagShop.can_credit_sale(state, qty * BagShop.material_sell_price(state, id)):
					reason = GameText.interface("trade.quantity_unavailable")
		"shop_sell_inscription":
			code = &"bag_shop.inscription_missing"
		"shop_sell_curios_all":
			var has_dup := false
			for entry: Dictionary in BagShop.curio_defs():
				var cid := String(entry.id)
				if not BagShop.is_item_locked(state, cid) and BagShop.item_qty(state, cid) > 1:
					has_dup = true
					break
			if not has_dup:
				code = &"bag_shop.no_spare_curios"
		"shop_sell_trinkets_all":
			var has_tdup := false
			for entry: Dictionary in BagShop.trinket_defs():
				var tid := String(entry.id)
				if not BagShop.is_item_locked(state, tid) and BagShop.item_qty(state, tid) > 1:
					has_tdup = true
					break
			if not has_tdup:
				code = &"bag_shop.no_spare_trinkets"
	return {"ok": reason.is_empty() and code == &"", "reason": reason, "code": code, "args": args, "cost": 0, "gold_cost": 0}


static func execute(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var parts := raw_id.split("@")
	var id := String(parts[0])
	if action == "camp_caravan_buy":
		var settled := CampOccasions.caravan(model, id, true)
		if settled.ok:
			model._check_achievements()
		return settled
	var result := availability(model, action, raw_id)
	if not result.ok:
		return result
	var option := String(parts[1]) if parts.size() > 1 else ""
	match action:
		"bag_equip_keepsake":
			var ks_out: Dictionary = model.bag_equip_keepsake(id)
			result.merge(ks_out, true)
		"bag_display_curio":
			var disp_out: Dictionary = model.bag_display_curio(id)
			result.merge(disp_out, true)
		"bag_toggle_lock":
			var lock_out: Dictionary = model.bag_toggle_lock(id)
			result.merge(lock_out, true)
		"bag_mark_seen":
			var seen_out: Dictionary = model.bag_mark_seen(id)
			result.merge(seen_out, true)
		"bag_use":
			var bag_out: Dictionary = model.bag_use(id, option)
			result.merge(bag_out, true)
		"shop_buy_daily":
			result.ok = model.shop_buy_daily(int(id), 1 if option.is_empty() else int(option))
		"shop_buy_staple":
			var qty := int(option) if option.is_valid_int() else 1
			result.ok = model.shop_buy_staple(id, qty)
		"shop_restock":
			result.ok = model.shop_restock()
		"shop_sell_item":
			var sqty := int(option) if option.is_valid_int() else 1
			result.ok = model.shop_sell_item(id, sqty)
		"shop_sell_material":
			var mqty := int(option) if option.is_valid_int() else 1
			result.ok = model.shop_sell_material(id, mqty)
		"shop_sell_inscription":
			result.ok = model.shop_sell_inscription(int(id))
		"shop_sell_curios_all":
			result.ok = model.shop_sell_curios_all()
		"shop_sell_trinkets_all":
			result.ok = ShopTransactions.sell_trinkets_all(model)
	if not result.ok:
		result["code"] = &"action.state_changed"
		result["args"] = []
	else:
		model._check_achievements()
	return result
