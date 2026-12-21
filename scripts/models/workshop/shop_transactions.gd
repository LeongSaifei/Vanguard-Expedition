extends RefCounted
## Executes Yorozuya purchases, restocks and consignments against the current model.
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Data = preload("res://scripts/models/game_data.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")


static func buy_daily(model: RefCounted, slot_idx: int, count := 1) -> bool:
	var state: Dictionary = model.state
	var day: int = model.journey_day()
	var cal_ctx := Data.Calendar.context_of(model)
	var quote := BagShop.purchase_quote(state, day, "shop_buy_daily", str(slot_idx), count, cal_ctx)
	if not quote.ok:
		return false
	var row: Dictionary = BagShop.ensure_daily_offers(state, day, cal_ctx)[slot_idx]
	var price := int(quote.gold_cost)
	var kind := String(row.kind)
	var target_id := String(row.target_id)
	var qty := int(row.qty) * count
	var label := target_id
	if kind == "material":
		Rewards.grant(model, {"materials": {target_id: qty}}, "shop", {"record_daily": false, "record_ledger": false, "check_achievements": false})
		label = "%s ×%d" % [Data.material_name(target_id), qty]
	elif kind == "oil":
		return false
	else:
		Rewards.grant(model, {"items": {target_id: qty}}, "shop", {"record_daily": false, "record_ledger": false, "check_achievements": false})
		label = String(BagShop.item_def(target_id).get("name", target_id))
	state.gold = int(state.gold) - price
	row["bought"] = int(row.bought) + count
	if kind == "item":
		BagShop.record_limited_purchase(state, target_id, qty)
	_record_purchase(model, count, price, GameText.interface("shop_transactions.buy_daily") % label)
	model._check_achievements()
	model.notify_message(GameText.interface("shop_transactions.buy_daily_2") % [label, price])
	model.notify_changed()
	return true


static func buy_staple(model: RefCounted, item_id: String, qty := 1) -> bool:
	var state: Dictionary = model.state
	var quote := BagShop.purchase_quote(state, model.journey_day(), "shop_buy_staple", item_id, qty, Data.Calendar.context_of(model))
	if not quote.ok:
		return false
	BagShop.ensure_daily_offers(state, model.journey_day(), Data.Calendar.context_of(model))
	var def := BagShop.item_def(item_id)
	var total := int(quote.gold_cost)
	var count := int(quote.qty)
	state.gold = int(state.gold) - total
	Rewards.grant(model, {"items": {item_id: count}}, "shop", {"record_daily": false, "record_ledger": false, "check_achievements": false})
	BagShop.record_limited_purchase(state, item_id, count)
	_record_purchase(model, count, total, GameText.interface("shop_transactions.buy_staple") % [String(def.name), count])
	model.notify_message(GameText.interface("shop_transactions.buy_staple_2") % [String(def.name), count, total])
	model.notify_changed()
	return true


static func restock(model: RefCounted) -> bool:
	var state: Dictionary = model.state
	var day: int = model.journey_day()
	var cal_ctx := Data.Calendar.context_of(model)
	var quote := BagShop.purchase_quote(state, day, "shop_restock", "", 1, cal_ctx)
	if not quote.ok:
		return false
	var cost := int(quote.gold_cost)
	state.gold = int(state.gold) - cost
	BagShop.reroll_daily_offers(state, day, cal_ctx)
	model._ledger("out", "shop", cost, 0, GameText.interface("shop_transactions.restock"))
	model.notify_message(GameText.interface("shop_transactions.restock_2") % cost)
	model.notify_changed()
	return true


static func sell_item(model: RefCounted, item_id: String, qty := 1) -> bool:
	var state: Dictionary = model.state
	var def := BagShop.item_def(item_id)
	if def.is_empty():
		return false
	var offer := BagShop.can_sell_item_qty(state, item_id, qty)
	var count := qty
	if not bool(offer.ok) or count <= 0:
		return false
	var payout := BagShop.item_sell_price(state, item_id) * count
	if not BagShop.can_credit_sale(state, payout):
		return false
	BagShop.remove_item(state, item_id, count)
	var osuzu_note := String(def.get("osuzu_note", ""))
	var fb: String = CopyCatalog.FEEDBACK["sell_item_fmt"] % [String(def.name), count, payout]
	if not osuzu_note.is_empty():
		fb = "%s（铃子：%s）" % [fb, CopyFormat.quote(osuzu_note)]
	return _settle_sale(model, count, payout,
		GameText.interface("shop_transactions.sell_item") % [String(def.name), count], fb)


static func sell_material(model: RefCounted, mat_id: String, qty := 1) -> bool:
	var state: Dictionary = model.state
	if not BagShop.MATERIAL_SELL_BASE.has(mat_id):
		return false
	var have: int = model.material_amount(mat_id)
	var count := qty
	if count > have or count <= 0:
		return false
	var payout := BagShop.material_sell_price(state, mat_id) * count
	if not BagShop.can_credit_sale(state, payout) or not model._spend_material(mat_id, count):
		return false
	return _settle_sale(model, count, payout,
		GameText.interface("shop_transactions.sell_material") % [Data.material_name(mat_id), count],
		GameText.interface("shop_transactions.sell_material_2") % [Data.material_name(mat_id), count, payout])


static func sell_inscription(_model: RefCounted, _uid: int) -> bool:
	return false


static func sell_curios_all(model: RefCounted) -> bool:
	var state: Dictionary = model.state
	var total_sold := 0
	var total_gold := 0
	for entry: Dictionary in BagShop.curio_defs():
		var item_id := String(entry.id)
		if BagShop.is_item_locked(state, item_id):
			continue
		var have := BagShop.item_qty(state, item_id)
		if have > 1:
			var excess := have - 1
			var payout := BagShop.item_sell_price(state, item_id) * excess
			BagShop.remove_item(state, item_id, excess)
			total_sold += excess
			total_gold += payout
	if total_sold <= 0:
		return false
	return _settle_sale(model, total_sold, total_gold,
		CopyCatalog.FEEDBACK["sell_batch_short_fmt"] % total_sold,
		CopyCatalog.FEEDBACK["shop_batch_sold_fmt"] % [total_sold, total_gold])


static func sell_trinkets_all(model: RefCounted) -> bool:
	var state: Dictionary = model.state
	var total_sold := 0
	var total_gold := 0
	var sample_note := ""
	for entry: Dictionary in BagShop.trinket_defs():
		var item_id := String(entry.id)
		if BagShop.is_item_locked(state, item_id):
			continue
		var have := BagShop.item_qty(state, item_id)
		if have > 1:
			var excess := have - 1
			var payout := BagShop.item_sell_price(state, item_id) * excess
			BagShop.remove_item(state, item_id, excess)
			total_sold += excess
			total_gold += payout
			if sample_note.is_empty():
				sample_note = String(entry.get("osuzu_note", ""))
	if total_sold <= 0:
		return false
	var fb := "一键寄售 %d 件多余小物（各保留 1 件收藏），入账 %d %s。" % [total_sold, total_gold, String(Glossary.RESOURCES.get("gold", "金币"))]
	if not sample_note.is_empty():
		fb += "铃子：%s" % CopyFormat.quote(sample_note)
	return _settle_sale(model, total_sold, total_gold, "批量寄售 %d 件多余小物" % total_sold, fb)


static func _record_purchase(model: RefCounted, count: int, total: int, note: String) -> void:
	var stats: Dictionary = BagShop.ensure_shop(model.state).stats
	stats.bought_total = int(stats.get("bought_total", 0)) + count
	stats.gold_spent = int(stats.get("gold_spent", 0)) + total
	model._ledger("out", "shop", total, 0, note)


static func _settle_sale(model: RefCounted, count: int, payout: int, note: String, feedback: String) -> bool:
	Rewards.grant(model, {"gold": payout}, "shop",
		{"note": note, "record_empty": true, "record_daily": false, "check_achievements": false})
	var stats: Dictionary = BagShop.ensure_shop(model.state).stats
	stats.sold_total = int(stats.get("sold_total", 0)) + count
	stats.gold_earned = int(stats.get("gold_earned", 0)) + payout
	model.notify_message(feedback)
	model.notify_changed()
	return true
