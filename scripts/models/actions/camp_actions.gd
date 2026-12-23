class_name CampActions
extends RefCounted
## Domain ActionRegistry handlers for camp headquarters expansion and visitor lobby refresh.

const Data = preload("res://scripts/models/game_data.gd")

const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Recruitment = preload("res://scripts/models/roster/recruitment.gd")
const BeginnerGuide = preload("res://scripts/contracts/guide/beginner_guide.gd")

const DOMAIN := &"camp"
const ACTIONS: Array[String] = [
	"camp",
	"lobby",
	"camp_decree",
	"forage_chop",
	"forage_fish",
	"forage_feed_cat",
	"forage_leaf",
	"forage_wish",
	"forage_sell_fish",
	"forage_sell_fish_all",
	"forage_toggle_lock_fish",
	"forage_release_fish",
	"forage_open_coffer",
	"forage_gift_fish",
	"beginner_guide_claim",
	"beginner_guide_dismiss",
	"beginner_guide_visit",
]


static func register(registry: ActionRegistry) -> void:
	registry.register_actions(ACTIONS, Callable(CampActions, "availability"), Callable(CampActions, "execute"), DOMAIN)


static func availability(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var state: Dictionary = model.state
	var code: StringName = &""
	var args := []
	var cost := 0
	match action:
		"lobby":
			cost = Data.LOBBY_REFRESH_COST
			if not Recruitment.has_candidates(model):
				code = &"camp.lobby_empty"
			else:
				var price := Recruitment.refresh_price(model, cost)
				if price > 0 and int(state.gold) < price:
					code = &"resource.gold_shortfall"
					args = [price - int(state.gold)]
		"camp":
			return _expansion_offer(model, Data.camp_upgrade_cost(int(state.camp)))
		"camp_decree":
			if not CampHub.is_valid_decree(raw_id):
				code = &"action.state_changed"
		"beginner_guide_claim":
			var summary := BeginnerGuide.evaluate_state(state)
			if BeginnerGuide.payout(summary, raw_id).is_empty():
				code = &"action.state_changed"
		"beginner_guide_dismiss", "beginner_guide_visit":
			if state.get("camp_hub", {}).has("guide_tasks") and not BeginnerGuide.can_select(state, raw_id, action == "beginner_guide_dismiss"):
				code = &"action.state_changed"
		"forage_chop":
			return CampForage.chop_offer(state, model.journey_day())
		"forage_fish", "forage_leaf", "forage_wish", "forage_sell_fish", "forage_sell_fish_all", "forage_toggle_lock_fish", "forage_release_fish", "forage_open_coffer":
			return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0}
		"forage_gift_fish":
			return CampForage.gift_fish_availability(state, model.journey_day(), raw_id)
		"forage_feed_cat":
			return CampForage.gift_fish_availability(state, model.journey_day(), CampForage.CAT_NPC_ID)
	return {"ok": code == &"", "code": code, "args": args, "cost": cost, "gold_cost": 0}


static func execute(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	match action:
		"forage_chop":
			return CampForage.execute_chop(model, raw_id)
		"forage_fish":
			return CampForage.execute_fish(model, raw_id)
		"forage_feed_cat":
			return CampForage.execute_feed_cat(model)
		"forage_leaf":
			return CampForage.execute_leaf_sweep(model)
		"forage_wish":
			return CampForage.execute_star_wish(model)
		"forage_sell_fish":
			return CampForage.sell_fish(model, raw_id, float(BagShop.sell_bonus_pct(model.state)) / 100.0)
		"forage_sell_fish_all":
			return CampForage.sell_fish_bulk(model, float(BagShop.sell_bonus_pct(model.state)) / 100.0)
		"forage_toggle_lock_fish":
			return CampForage.toggle_lock_fish(model, raw_id)
		"forage_release_fish":
			return CampForage.release_king_fish(model, raw_id)
		"forage_open_coffer":
			return CampForage.open_coffer(model)
		"forage_gift_fish":
			return CampForage.gift_fish_to_npc(model, raw_id)
	if action == "camp":
		var expansion := expand(model)
		if expansion.ok:
			model._check_achievements()
		return expansion
	if action == "camp_decree":
		return CampHub.set_decree(model, raw_id)
	if action == "beginner_guide_claim":
		return _claim_beginner_guide(model, raw_id)
	if action in ["beginner_guide_dismiss", "beginner_guide_visit"] and model.state.get("camp_hub", {}).has("guide_tasks"):
		var offer := availability(model, action, raw_id)
		if offer.ok:
			BeginnerGuide.select_task(model.state, raw_id, action == "beginner_guide_dismiss")
			offer.changed = true
			model.notify_changed()
		return offer
	if action == "beginner_guide_dismiss":
		var hub := CampHub.ensure_state(model.state)
		if bool(hub.get("guide_dismissed", false)):
			return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0, "changed": false}
		hub["guide_dismissed"] = true
		model.notify_changed()
		return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0, "changed": true}
	if action == "beginner_guide_visit":
		var hub := CampHub.ensure_state(model.state)
		var flag := "guide_skills_seen" if raw_id == "roster" else "guide_social_visited"
		if bool(hub.get(flag, false)):
			return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0, "changed": false}
		hub[flag] = true
		model.notify_changed()
		return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0, "changed": true}
	var result := availability(model, action, raw_id)
	if not result.ok:
		return result
	if action == "lobby":
		result.ok = model.refresh_lobby(raw_id)
	if not result.ok:
		result.code = &"action.state_changed"
	else:
		model._check_achievements()
	return result


static func _expansion_offer(model: RefCounted, cost: Dictionary) -> Dictionary:
	if not BeginnerGuide.allowed(model.state, "campfire"):
		return {"ok": false, "reason": GameText.five_class("guide.locked"), "cost": cost.gold, "gold_cost": 0}
	var reason := ""
	if model.camp_at_cap():
		var at_max: bool = model.camp_at_maximum()
		return {"ok": false, "code": &"camp.expansion_complete" if at_max else &"camp.expansion_frontier",
			"args": [int(model.state.camp)] if at_max else [model.camp_frontier().name, model.camp_cap()],
			"cost": cost.gold, "gold_cost": 0}
	reason = model._missing_workshop_resources(cost.gold, {"wood": cost.wood, "iron": cost.iron})
	return {"ok": reason.is_empty(), "reason": reason, "cost": cost.gold, "gold_cost": 0}


static func expand(model: RefCounted) -> Dictionary:
	var state: Dictionary = model.state
	var cost := Data.camp_upgrade_cost(int(state.camp))
	var offer := _expansion_offer(model, cost)
	if not offer.ok:
		return offer
	var before_party: int = model.party_cap()
	var before_roster: int = model.roster_cap()
	var before_cap := Data.level_cap(int(state.camp))
	var before_gold_tick := Data.camp_gold(int(state.camp))
	var before_wood_tick := Data.camp_wood(int(state.camp))
	state.gold -= cost.gold
	state.wood -= cost.wood
	model._spend_material("iron", cost.iron)
	model._ledger("out", "camp", cost.gold, cost.wood, GameText.camp_ui("camp_actions.expand") % (int(state.camp) + 1))
	state.camp += 1
	BeginnerGuide.record(state, "campfire")
	CampNpcs.record_news(state, "camp", model.journey_day())
	model._check_achievements()
	model.notify_changed()
	# 只报"这次真的变了"的东西，别每级都刷一遍同样的三行。
	var gains: Array[String] = []
	if Data.level_cap(int(state.camp)) > before_cap:
		gains.append(GameText.camp_ui("camp_actions.expand_2") % Data.level_cap(int(state.camp)))
	if model.party_cap() > before_party:
		gains.append(GameText.camp_ui("camp_actions.expand_3") % model.party_cap())
	if model.roster_cap() > before_roster:
		gains.append(GameText.camp_ui("camp_actions.expand_4") % model.roster_cap())
	var tail := (GameText.camp_ui("camp_actions.expand.tail") + "、".join(gains) + "。") if not gains.is_empty() else ""
	# 产出是台阶式的（ceil 到整数）：有好几级只加容量、不加产量。
	# 那种时候必须直说"产出没变"，否则玩家会以为升级没生效 —— 经济测试里
	# "升了营火净收益还是负的"就是这么被误读成 bug 的。
	var after_gold_tick := Data.camp_gold(int(state.camp))
	var after_wood_tick := Data.camp_wood(int(state.camp))
	if after_gold_tick == before_gold_tick and after_wood_tick == before_wood_tick:
		model.notify_message(GameText.camp_ui("camp_actions.expand_5") % [
			int(state.camp), int(Data.CAMP_PERIOD), after_gold_tick, after_wood_tick, tail])
	else:
		model.notify_message(GameText.camp_ui("camp_actions.expand_6") % [
			int(Data.CAMP_PERIOD), after_gold_tick, after_wood_tick, tail])
	return offer


static func _claim_beginner_guide(model: RefCounted, target: String) -> Dictionary:
	var payout := BeginnerGuide.payout(BeginnerGuide.evaluate_state(model.state), target)
	if payout.is_empty():
		return {"ok": false, "code": &"action.state_changed", "args": [], "cost": 0, "gold_cost": 0}
	var hub := CampHub.ensure_state(model.state)
	if payout.bonus: hub.guide_reward_claimed = true
	if not payout.ids.is_empty():
		var paid: Array = hub.guide_tasks.get("claimed", [])
		paid.append_array(payout.ids)
		hub.guide_tasks.claimed = paid
	model.state.gold += payout.gold
	model.state.wood += payout.wood
	model._ledger("in", "guide", payout.gold, payout.wood, GameText.interface("beginner_guide.ledger_note"))
	model.notify_message(GameText.interface("beginner_guide.reward_claimed") % [payout.gold, payout.wood])
	model.notify_changed()
	return {"ok": true, "code": &"", "args": [], "cost": 0, "gold_cost": 0, "changed": true}
