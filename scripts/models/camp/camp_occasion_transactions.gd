extends RefCounted
## 行商与节庆礼仪共用营历日和资源入账，按各自的限购、领奖和库存规则结算。
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const Data = preload("res://scripts/models/game_data.gd")
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


static func _result(reason := "", gold_cost := 0) -> Dictionary:
	return {"ok": reason.is_empty(), "reason": reason, "cost": 0, "gold_cost": gold_cost}


static func _exceeds_metal_cap(state: Dictionary, reward: Dictionary) -> bool:
	var amount := int(reward.get("metals", 0))
	return amount > 0 and int(state.metals) + amount > Data.METAL_CAP


static func caravan(model: RefCounted, offer_id: String, purchase: bool) -> Dictionary:
	var ctx: Dictionary = model._camp_hub_context()
	if not CampHub.is_caravan_active(ctx):
		return _result(CopyCatalog.FEEDBACK["no_caravan_today"])
	var state: Dictionary = model.state
	var day := int(ctx.day)
	var offer := CampHub.find_caravan_offer(state, day, true, offer_id)
	if offer.is_empty():
		return _result(GameText.camp_ui("camp_occasion_transactions.caravan"))
	if offer.bought:
		return _result(GameText.camp_ui("camp_occasion_transactions.caravan_2"))
	var materials: Dictionary = offer.cost.duplicate()
	var gold := int(materials.get("gold", 0))
	materials.erase("gold")
	var reward: Dictionary = offer.reward
	if _exceeds_metal_cap(state, reward):
		return _result(GameText.camp_ui("camp_occasion_transactions.caravan_3"), gold)
	var reason: String = model._missing_workshop_resources(gold, materials)
	if not purchase or not reason.is_empty():
		return _result(reason, gold)
	if not model._spend_workshop_resources(gold, materials, GameText.camp_ui("camp_occasion_transactions.caravan_5") % String(offer.title)):
		return _result(GameText.camp_ui("camp_occasion_transactions.caravan_6"), gold)
	Rewards.grant(model, _bundle(reward), "caravan", {"day": day, "record_ledger": false, "check_achievements": false})
	var hub := CampHub.ensure_state(state)
	if int(hub.caravan_day) != day:
		hub.caravan_day = day
		hub.caravan_bought = []
	hub.caravan_bought.append(offer_id)
	model.notify_message(GameText.camp_ui("camp_occasion_transactions.caravan_7") % [String(offer.title), String(offer.reward_text)])
	model.notify_changed()
	return _result("", gold)


static func ritual(model: RefCounted, occasion_id: String, claim: bool) -> Dictionary:
	var ctx: Dictionary = model._camp_hub_context()
	var day := int(ctx.day)
	var active := String(ctx.occasion_id)
	var target := occasion_id if not occasion_id.is_empty() else active
	var state: Dictionary = model.state
	var spec := CampHub.ritual_spec(target, int(state.camp))
	if spec.is_empty() or target != active:
		return _result(GameText.camp_ui("camp_occasion_transactions.ritual"))
	if CampHub.ritual_claimed_today(state, day, target):
		return _result(GameText.camp_ui("camp_occasion_transactions.ritual_2"))
	var reward: Dictionary = spec.reward
	if _exceeds_metal_cap(state, reward):
		return _result(GameText.camp_ui("camp_occasion_transactions.ritual_3"))
	var result := _result()
	if not claim:
		return result
	Rewards.grant(model, _bundle(reward), "camp",
		{"day": day, "note": GameText.camp_ui("camp_occasion_transactions.ritual.note") % String(spec.title), "check_achievements": false})
	var hub := CampHub.ensure_state(state)
	hub.ritual_day = day
	hub.ritual_id = target
	model._check_achievements()
	model.notify_message(GameText.camp_ui("camp_occasion_transactions.ritual_4") % [String(spec.title), String(spec.reward_text)])
	model.notify_changed()
	result.merge({"ritual_id": target, "title": String(spec.title), "reward_text": String(spec.reward_text)})
	return result


static func _bundle(reward: Dictionary) -> Dictionary:
	var bundle := {"gold": reward.get("gold", 0), "wood": reward.get("wood", 0),
		"metals": reward.get("metals", 0), "materials": {}, "items": {}, "oils": {}}
	for id in CampHub.SPECIALTY_MATS:
		if reward.has(id):
			bundle.materials[id] = reward[id]
	var item_id := String(reward.get("item_id", ""))
	if not item_id.is_empty():
		bundle.items[item_id] = int(reward.get("item_qty", 0))
	return bundle
