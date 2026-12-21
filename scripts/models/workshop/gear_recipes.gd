extends RefCounted
## Pure single-operation quotes. The transaction owns UID resolution, balances and capacity.
const Rules = preload("res://scripts/models/roster/equipment_rules.gd")
const Plans = preload("res://scripts/models/workshop/gear_blueprints.gd")


static func plan_recipe(request: Dictionary, context: Dictionary) -> Dictionary:
	var revision: int = context.get("revision", 0)
	var result := _plan(request, context, revision)
	result.revision = revision
	return result


static func _plan(request: Dictionary, context: Dictionary, revision: int) -> Dictionary:
	if request.get("expected_revision", revision) != revision:
		return _fail("stale")
	var action: Variant = request.get("action")
	if action not in ["learn", "craft", "change", "enhance", "refund", "exchange"]:
		return _fail("action")
	var equipment: Dictionary = context.get("equipment", {})
	if action in ["enhance", "refund"]:
		return _existing(action, context.get("item", {}))
	if not context.get("unlocked", false):
		return _fail("locked")
	if not Plans.valid_state(equipment):
		return _fail("blueprints")
	if action == "exchange":
		return _exchange(request, equipment)
	var series: Variant = request.get("choice_id")
	if not series is String or series not in context.get("series", Plans.book.series):
		return _fail("series")
	if action == "learn":
		return _learn(request, equipment, series)
	if action == "craft":
		return _craft(request, context, series)
	var item: Dictionary = context.get("item", {})
	if not _valid_item(item):
		return _fail("item")
	if not equipment.blueprints.has(Plans.key(series, Plans.tier(item.q))):
		return _fail("permission")
	if item.get("series") == series:
		return _fail("unchanged")
	var cost := {"purple": int(Rules.prices.change_purple[item.q])}
	return _ok(cost, {}, {"patch": {"series": series}})


static func _learn(request: Dictionary, equipment: Dictionary, series: String) -> Dictionary:
	var grade: Variant = request.get("tier")
	if not grade is String or Plans.key(series, grade).is_empty():
		return _fail("tier")
	var id := Plans.key(series, grade)
	if equipment.blueprints.has(id):
		return _fail("known")
	var free: bool = grade == "normal" and not equipment.free_used
	return _ok({} if free else Plans.price(grade), {}, {"blueprint": id, "free": free})


static func _craft(request: Dictionary, context: Dictionary, series: String) -> Dictionary:
	var q: Variant = request.get("q")
	var slot: Variant = request.get("slot")
	var job: Variant = request.get("job", "")
	if not q is int or slot not in Rules.SLOTS or not job is String:
		return _fail("template")
	var price := Rules.craft_cost(slot, q)
	if price.is_empty():
		return _fail("quality")
	if not context.equipment.blueprints.has(Plans.key(series, Plans.tier(q))):
		return _fail("permission")
	if slot == "weapon" and job not in context.get("jobs", []):
		return _fail("job")
	var item := {"slot": slot, "q": q, "enhance": 0, "style": 0, "locked": false,
		"gift": false, "job": job if slot == "weapon" else "", "series": series, "affix": {}}
	return _ok(_resources(slot, price), {}, {"item": item})


static func _valid_item(item: Dictionary) -> bool:
	return item.get("slot") in Rules.SLOTS and item.get("q") is int and item.get("enhance") is int \
		and Rules.valid(item.slot, item.q, item.enhance)


static func _existing(action: String, item: Dictionary) -> Dictionary:
	if not _valid_item(item):
		return _fail("item")
	if action == "refund":
		if item.get("locked", false):
			return _fail("locked")
		return _ok({}, _resources(item.slot, Rules.refund(item.slot, item.q, item.enhance)), {})
	var price := Rules.enhance_cost(item.slot, item.q, item.enhance)
	if price.is_empty():
		return _fail("max_rank")
	return _ok(_resources(item.slot, price), {}, {"patch": {"enhance": int(item.enhance) + 1}})


static func _exchange(request: Dictionary, equipment: Dictionary) -> Dictionary:
	var balance: int = equipment.wallet.gold_mat
	var reserve := Plans.reserve(equipment)
	var quick: Variant = request.get("quick", false)
	if not quick is bool:
		return _fail("quick")
	var count: Variant = balance - reserve if quick else request.get("count")
	if not count is int or count <= 0 or count > balance:
		return _fail("count")
	var rate := int(Rules.prices.purple_per_gold_mat)
	@warning_ignore("integer_division")
	if rate <= 0 or count > 9223372036854775807 / rate:
		return _fail("overflow")
	return _ok({"gold_mat": count}, {"purple": count * rate},
		{"reserve": reserve, "warn": balance - count < reserve})


static func _resources(slot: String, price: Dictionary) -> Dictionary:
	var result := {}
	for key: String in price:
		if price[key] > 0:
			result[Rules.RAW[slot] if key == "material" else key] = price[key]
	return result


static func _ok(cost: Dictionary, gain: Dictionary, changes: Dictionary) -> Dictionary:
	return {"ok": true, "reason": "", "cost": cost, "gain": gain, "changes": changes}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "cost": {}, "gain": {}, "changes": {}}
