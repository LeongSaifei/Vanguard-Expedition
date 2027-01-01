extends RefCounted
## 四种功能物品的入口、真实消耗点、战斗救援、节庆记录与存档兼容回归。

const Model = preload("res://scripts/models/game_model.gd")
const Data = preload("res://scripts/models/game_data.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const Feast = preload("res://scripts/models/expedition/expedition_feast.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const ItemEffects = preload("res://scripts/contracts/item_effects.gd")
const ItemIcons = preload("res://scripts/views/shared/icons/item_icons.gd")


func run(check: Callable) -> void:
	_test_registration(check)
	# Directly mutates the synchronous simulator to trigger the legacy rescue.
	var prior_core := OS.get_environment("DUELIST_BATTLE_CORE")
	OS.set_environment("DUELIST_BATTLE_CORE", "legacy")
	_test_medkit(check)
	OS.set_environment("DUELIST_BATTLE_CORE", prior_core)
	_test_order(check)
	_test_feast(check)
	_test_saves(check)


func _test_registration(check: Callable) -> void:
	var valid := Supplies.SUPPLY_IDS.size() == 2
	for item_id: String in Supplies.SUPPLY_IDS:
		var item := BagShop.item_def(item_id)
		var spec := ItemEffects.spec(String(item.get("use_kind", "")))
		valid = valid and String(item.get("category", "")) == "supplies"
		valid = valid and not bool(item.get("staple", true))
		valid = valid and int(item.get("buy_base", 0)) > 0 and int(item.get("sell_base", 0)) > 0
		valid = valid and String(spec.get("handler", "")) == "supply"
		valid = valid and ItemIcons.has_icon("items/expedition_supplies/" + item_id)
	check.call(valid and BagShop.item_def(Supplies.MEDKIT).is_empty(),
		"expedition supplies: order tag and bento remain registered while field_medkit is removed")


func _test_medkit(check: Callable) -> void:
	var model := Model.new()
	var stage_id := Expedition.stage_id_at(0)
	check.call(BagShop.add_item(model.state, Supplies.MEDKIT, 1) == 0,
		"expedition supplies: field_medkit can no longer be acquired into inventory")
	model.state.inventory.items[Supplies.MEDKIT] = 1
	var prep_res: Dictionary = model.execute("bag_use", Supplies.MEDKIT + "@0:" + stage_id)
	check.call(not bool(prep_res.get("ok", true))
		and int(model.state.inventory.items.get(Supplies.MEDKIT, 0)) == 1
		and Supplies.medkit_options(model.state, 0, stage_id).is_empty()
		and Supplies.consume_medkit(model.state, 0, stage_id, [{"unit_id": "p0", "wave": 0}]).is_empty(),
		"expedition supplies: legacy field_medkit entry is rejected without consuming or reviving")
	var cancel_res: Dictionary = model.execute("bag_use", Supplies.MEDKIT + "@0:" + stage_id + ":cancel")
	check.call(not bool(cancel_res.get("ok", true))
		and Supplies.reserved_qty(model.state, Supplies.MEDKIT) == 0,
		"expedition supplies: legacy field_medkit cancel is rejected and never reserves slots")
	model.state.inventory.items.erase(Supplies.MEDKIT)
	# Generic sim rescue_red capability remains intact for historical simulation callers.
	var provider := Provider.new(model)
	provider.request_stage(stage_id)
	provider.request_start()
	check.call(provider.run._supply_options.is_empty(),
		"expedition supplies: expedition provider never passes medkit rescue options into battle")
	provider.abort_run()


func _test_order(check: Callable) -> void:
	var model := Model.new()
	model.state.gold = 100000
	BagShop.add_item(model.state, Supplies.ORDER, 3)
	var ordered: Dictionary = model.execute("bag_use", Supplies.ORDER + "@supplies")
	check.call(bool(ordered.get("ok", false)) and BagShop.item_qty(model.state, Supplies.ORDER) == 3
		and String(Supplies.order_for(model.state).get("category", "")) == "supplies",
		"expedition supplies: ordering supplies does not consume the tag")
	var before := model.state.duplicate(true)
	BagShop.snapshot_shop(model)
	BagShop.purchase_quote(model.state, model.journey_day(), "shop_restock")
	check.call(model.state == before, "expedition supplies: shop snapshots and quotes never consume the live order")
	var offers := BagShop.ensure_daily_offers(model.state, model.journey_day())
	check.call(BagShop.item_qty(model.state, Supplies.ORDER) == 2 and Supplies.order_for(model.state).is_empty()
		and _ordered_offers(offers, "supplies"),
		"expedition supplies: actual shelf generation consumes one tag and orders two supply slots")
	model.execute("bag_use", Supplies.ORDER + "@gifts")
	model.execute("shop_restock", "")
	offers = model.state.shop.offers
	check.call(BagShop.item_qty(model.state, Supplies.ORDER) == 1 and _ordered_offers(offers, "gifts"),
		"expedition supplies: paid restock generates two gift slots and preserves material and curio slots")
	model.execute("bag_use", Supplies.ORDER + "@supplies")
	var cancel: Dictionary = model.execute("bag_use", Supplies.ORDER + "@cancel")
	check.call(bool(cancel.get("ok", false)) and BagShop.item_qty(model.state, Supplies.ORDER) == 1
		and Supplies.order_for(model.state).is_empty(),
		"expedition supplies: cancelling an ungenerated order does not consume the tag")

	# Issue #40: reserving merchant_order_tag on a fresh/new day before any purchase and clicking restock must honor the order.
	var fresh := Model.new()
	fresh.state.gold = 100000
	BagShop.add_item(fresh.state, Supplies.ORDER, 2)
	BagShop.snapshot_shop(fresh)
	check.call(bool(fresh.execute("bag_use", Supplies.ORDER + "@gifts").ok),
		"expedition supplies #40: fresh-day order reservation succeeds after read-only snapshot")
	check.call(bool(fresh.execute("shop_restock", "").ok)
		and BagShop.item_qty(fresh.state, Supplies.ORDER) == 1
		and Supplies.order_for(fresh.state).is_empty()
		and int(fresh.state.shop.get("restock_count", 0)) == 1
		and _ordered_offers(fresh.state.shop.offers, "gifts"),
		"expedition supplies #40: fresh-day paid restock consumes order once and produces ordered gift slots")
	fresh.state.game_seconds += Data.Calendar.CYCLE
	BagShop.snapshot_shop(fresh)
	fresh.execute("bag_use", Supplies.ORDER + "@supplies")
	check.call(bool(fresh.execute("shop_restock", "").ok)
		and BagShop.item_qty(fresh.state, Supplies.ORDER) == 0
		and int(fresh.state.shop.get("restock_count", 0)) == 1
		and _ordered_offers(fresh.state.shop.offers, "supplies"),
		"expedition supplies #40: next-day first paid restock preserves order tag and resets daily restock counter to 1")


func _test_feast(check: Callable) -> void:
	var stage_id := Expedition.stage_id_at(0)
	var ordinary := Model.new()
	# The host date may grant a real-world festival on an ordinary camp day.
	ordinary.calendar.real_world_festivals_enabled = false
	ordinary.state.game_seconds = Data.Calendar.CYCLE + Data.STARTING_DAY_SECONDS
	check.call(ordinary._camp_hub_context().occasion_kind != "festival", "bento: ordinary camp day")
	BagShop.add_item(ordinary.state, Supplies.BENTO, 1)
	var denied: Dictionary = ordinary.execute("bag_use", Supplies.BENTO + "@0:" + stage_id)
	check.call(not bool(denied.get("ok", true)) and BagShop.item_qty(ordinary.state, Supplies.BENTO) == 1,
		"expedition supplies: bento cannot be prepared outside a festival")

	var model := Model.new()
	model.state.game_seconds = 14.0 * 1200.0 + 400.0
	BagShop.add_item(model.state, Supplies.BENTO, 2)
	var prepared: Dictionary = model.execute("bag_use", Supplies.BENTO + "@0:" + stage_id)
	var bonds_before: Dictionary = model.state.npc_bonds.duplicate(true)
	var ritual_before: Variant = model.state.camp_hub.get("ritual_day", 0)
	var provider := Provider.new(model)
	provider.request_stage(stage_id)
	provider._settle({"result": "defeat", "defeat_reason": "wipe", "elapsed": 10.0, "wave": 0, "waves": 2})
	provider._settle({"result": "defeat", "defeat_reason": "timeout", "elapsed": 20.0, "wave": 0, "waves": 2})
	provider.request_start()
	provider.abort_run()
	check.call(bool(prepared.get("ok", false)) and BagShop.item_qty(model.state, Supplies.BENTO) == 2
		and String(Supplies.bento_occasion(model.state, 0, stage_id)) == "hanami",
		"expedition supplies: defeat, timeout and retreat do not consume the prepared bento")
	provider._settle({"result": "victory", "elapsed": 20.0, "wave": 1, "waves": 2})
	var feast: Dictionary = model.state.camp_hub.get("last_feast", {})
	var seq := int(model.state.camp_hub.get("feast_seq", 0))
	# 正常胜利会写远征邻里见闻；这两个字段不属于共宴，其余互动与情谊状态必须原样保留。
	var bonds_after: Dictionary = model.state.npc_bonds.duplicate(true)
	bonds_before.erase("news_day")
	bonds_before.erase("news_kind")
	bonds_after.erase("news_day")
	bonds_after.erase("news_kind")
	check.call(BagShop.item_qty(model.state, Supplies.BENTO) == 1 and seq == 1
		and String(feast.get("occasion_id", "")) == "hanami"
		and bonds_after == bonds_before and model.state.camp_hub.get("ritual_day", 0) == ritual_before,
		"expedition supplies: festival victory holds one feast without bond or interaction rewards")
	model.execute("bag_use", Supplies.BENTO + "@0:" + stage_id)
	var repeated := Feast.settle(model, 0, stage_id)
	check.call(repeated.is_empty() and BagShop.item_qty(model.state, Supplies.BENTO) == 1
		and int(model.state.camp_hub.get("feast_seq", 0)) == seq,
		"expedition supplies: the same festival day cannot hold a second feast")
	model.state.game_seconds = 15.0 * 1200.0 + 400.0
	check.call(Feast.settle(model, 0, stage_id).is_empty()
		and BagShop.item_qty(model.state, Supplies.BENTO) == 1,
		"expedition supplies: changed or ended festivities leave the bento unconsumed")


func _test_saves(check: Callable) -> void:
	var model := Model.new()
	var stage_id := Expedition.stage_id_at(0)
	model.state.game_seconds = 14.0 * 1200.0 + 400.0
	BagShop.add_item(model.state, Supplies.BENTO, 1)
	BagShop.add_item(model.state, Supplies.ORDER, 1)
	model.execute("bag_use", Supplies.BENTO + "@0:" + stage_id)
	model.execute("bag_use", Supplies.ORDER + "@gifts")
	var exported := model.export_state()
	var validated := SaveStore.validate(exported)
	check.call(not validated.is_empty()
		and validated.inventory.expedition_prep == exported.inventory.expedition_prep
		and validated.shop.order == exported.shop.order,
		"expedition supplies: preparation and shop order survive save validation round-trip")
	var legacy_medkit := exported.duplicate(true)
	legacy_medkit.inventory.items[Supplies.MEDKIT] = 2
	legacy_medkit.inventory.discovered.append(Supplies.MEDKIT)
	legacy_medkit.inventory.locked_items.append(Supplies.MEDKIT)
	legacy_medkit.inventory.unseen.append(Supplies.MEDKIT)
	legacy_medkit.inventory.expedition_prep[0]["medkit"] = true
	var cleaned := SaveStore.validate(legacy_medkit)
	check.call(not cleaned.is_empty()
		and not cleaned.inventory.items.has(Supplies.MEDKIT)
		and not cleaned.inventory.discovered.has(Supplies.MEDKIT)
		and not cleaned.inventory.locked_items.has(Supplies.MEDKIT)
		and not cleaned.inventory.unseen.has(Supplies.MEDKIT)
		and not cleaned.inventory.expedition_prep[0].has("medkit"),
		"expedition supplies: legacy saves with field_medkit validate and strip medkit state")
	var legacy := Data.starting_state(17)
	legacy.version = 12
	legacy.erase("inventory")
	legacy.erase("shop")
	legacy.erase("camp_hub")
	var migrated := SaveStore.validate(legacy)
	check.call(not migrated.is_empty() and migrated.inventory.expedition_prep == Supplies.default_preparations()
		and migrated.shop.order.is_empty() and (migrated.camp_hub.get("last_feast", {}) as Dictionary).is_empty(),
		"expedition supplies: legacy saves receive empty preparation, order and feast defaults")
	var bad_stage := exported.duplicate(true)
	bad_stage.inventory.expedition_prep[0].stage = "not_a_stage"
	var bad_order := exported.duplicate(true)
	bad_order.shop.order = {"category": "weapons"}
	var bad_feast := exported.duplicate(true)
	bad_feast.camp_hub.feast_seq = -1
	check.call(SaveStore.validate(bad_stage).is_empty() and SaveStore.validate(bad_order).is_empty()
		and SaveStore.validate(bad_feast).is_empty(),
		"expedition supplies: save validation rejects invalid stage, order category and feast fields")


func _first_red(sim: RefCounted) -> Dictionary:
	for unit: Dictionary in sim._units:
		if String(unit.get("team", "")) == "red":
			return unit
	return {}


func _lethal(unit_id: String, hp: float) -> Dictionary:
	return {"source_id": "test", "target_id": unit_id, "amount": hp + 1.0,
		"position": Vector2.ZERO, "kind": "normal"}


func _ordered_offers(offers: Array, category: String) -> bool:
	if offers.size() != BagShop.DAILY_OFFER_COUNT:
		return false
	if String(offers[0].get("kind", "")) != "material" or String(BagShop.item_def(String(offers[3].get("target_id", ""))).get("category", "")) != "curios":
		return false
	for index in [1, 2]:
		if String(offers[index].get("kind", "")) != "item":
			return false
		if String(BagShop.item_def(String(offers[index].get("target_id", ""))).get("category", "")) != category:
			return false
	return true
