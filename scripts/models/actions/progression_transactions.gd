extends RefCounted
## One authoritative quote per action. Only the commit step touches the live state.
const Certificates = preload("res://scripts/models/expedition/certificates.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Recipes = preload("res://scripts/models/workshop/gear_recipes.gd")
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")
const Career = preload("res://scripts/models/roster/career/career_rules.gd")
const CareerQuote = preload("res://scripts/models/roster/career/career_quote.gd")
const Stock = preload("res://scripts/models/camp/camp_resources.gd")
const Warehouse = preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd")
const Talents = preload("res://scripts/models/roster/career/talent_rules.gd")
const WAREHOUSE_ACTIONS := ["auto_salvage", "claim_batch", "salvage_batch", "salvage"]
const MAX_REVISION := 2000000000
const WORKSHOP_STAGE := 1


static func initial() -> Dictionary:
	return {"revision": 0, "blueprints": {}, "free_used": false, "pending": {}}


static func fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "code": "progression." + reason, "cost": 0, "args": []}


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var request: Variant = JSON.parse_string(raw)
	if not request is Dictionary:
		return fail("request")
	for key in ["expected_revision", "q", "count", "candidate_id"]:
		if not request.has(key):
			continue
		var n: Variant = request[key]
		if not (n is float or n is int) or not is_finite(n) or n < 0 or n > Rules.BALANCE_CAP or n != int(n):
			return fail("number")
		request[key] = int(n)
	for key in ["action", "target_uid", "choice_id", "slot", "tier", "job"]:
		if not request.get(key, "") is String:
			return fail("key")
	if request.get("action") == "talents":
		if not request.get("edits") is Array or request.edits.size() > 512:
			return fail("edits")
		for edit: Variant in request.edits:
			if not edit is Dictionary:
				return fail("edit")
			if edit.has("rank"):
				var rank: Variant = edit.rank
				if not (rank is int or rank is float) or not is_finite(rank) or rank < 0 or rank > 36 or int(rank) != rank:
					return fail("rank")
				edit.rank = int(rank)
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var ledger: Dictionary = f.get("progression", initial())
	var revision := int(ledger.revision)
	if request.has("confirm_reserve") and not request.confirm_reserve is bool:
		return fail("confirm")
	if request.get("expected_revision") != revision or revision >= MAX_REVISION:
		return fail("stale")
	var uid := str(request.get("target_uid", ""))
	var balances := _balances(s)
	var plan := _quote(s, ledger, request, uid, balances)
	return _settle(model, request, plan, balances, apply)


## Internal settlement only. Never deserialize arbitrary loot from a player action.
static func receive_loot(model: RefCounted, items: Array, source: String) -> Dictionary:
	var balances := _balances(model.state)
	var plan := Warehouse.receive(model.state.five_class, items, source, balances)
	return _settle(model, {"action": "receive_loot"}, plan, balances, true)


static func _settle(model: RefCounted, request: Dictionary, plan: Dictionary, balances: Dictionary, apply: bool) -> Dictionary:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var ledger: Dictionary = f.get("progression", initial())
	var revision := int(ledger.revision)
	var uid := str(request.get("target_uid", ""))
	if revision >= MAX_REVISION:
		return fail("stale")
	if not plan.ok:
		return fail(plan.reason)
	var next := balances.duplicate()
	for key: String in plan.cost:
		if not next.has(key) or plan.cost[key] < 0 or next[key] < plan.cost[key]:
			var gap := fail("resources")
			if not apply: gap["required"] = plan.cost.duplicate()
			return gap
		next[key] -= int(plan.cost[key])
	for key: String in plan.gain:
		if not next.has(key) or plan.gain[key] < 0 or plan.gain[key] > Rules.BALANCE_CAP - next[key]:
			return fail("overflow")
		next[key] += int(plan.gain[key])
	var result := {"ok": true, "reason": "", "code": "", "args": [], "cost": plan.cost.get("gold", 0),
		"wood": plan.cost.get("wood", 0), "plan": plan.duplicate(true), "revision": revision}
	if not apply:
		return result
	if plan.changes.get("warn", false) and request.get("confirm_reserve") != true:
		return fail("reserve")
	var draft := f.duplicate(true)
	if not draft.has("progression"):
		draft.progression = initial()
	if not _commit(draft, request.action, uid, plan.changes, result):
		return fail("invalid")
	draft.progression.revision += 1
	for key: String in next:
		if balances[key] == next[key]:
			continue
		if key in ["gold", "wood"]:
			s[key] = next[key]
		elif key in Rules.RAW:
			s.materials[key] = next[key]
		else:
			draft.equipment.wallet[key] = next[key]
	if request.action == "receive_loot":
		# Income may arrive during an accelerated tick. Keep the live session reference.
		f.merge(draft, true)
	else:
		s.five_class = draft
	if request.action not in WAREHOUSE_ACTIONS and request.action != "receive_loot":
		model.sync_profiles()
	model.notify_changed()
	return result


## R5 supplies the union of active certificate equipment IDs.
static func occupied(f: Dictionary) -> Dictionary:
	var result := Certificates.occupied(f, "equipment")
	result.merge(f.get("occupied_equipment", {}))
	return result


static func _balances(s: Dictionary) -> Dictionary:
	var balances: Dictionary = s.five_class.equipment.wallet.duplicate()
	balances.gold = int(s.gold)
	balances.wood = int(s.wood)
	for key: String in Rules.RAW:
		balances[key] = Stock.material_amount(s, key)
	return balances


static func _quote(s: Dictionary, ledger: Dictionary, req: Dictionary, uid: String, balances: Dictionary) -> Dictionary:
	var f: Dictionary = s.five_class
	var action := str(req.get("action", ""))
	if action in WAREHOUSE_ACTIONS:
		if req.has("confirm_gold") and not req.confirm_gold is bool:
			return fail("confirm")
		return Warehouse.quote(f, req, occupied(f))
	if action in ["career", "talents"]:
		if not f.members.has(uid):
			return fail("member")
		var member: Dictionary = f.members[uid].duplicate(true)
		for row: Dictionary in s.roster:
			if row.id == uid:
				if not Rules.bind_roster_career(row, member): return fail("pending_class")
				member.level = int(row.level)
				break
		if not member.has("level"): return fail("member")
		if action == "talents":
			return Talents.propose(member, req.edits, {"target_uid": uid, "expected_revision": member.career_revision})
		return CareerQuote.propose_change(member, req.get("choice_id", ""), Career.catalog(),
			{"target_uid": uid, "expected_revision": member.career_revision, "balances": balances})
	var item: Dictionary = f.inventory.get(uid, {})
	if action == "craft" and (Rules.bag_size(f) >= Warehouse.CAPACITY or f.serial >= MAX_REVISION):
		return fail("capacity")
	if action == "refund" and occupied(f).has(uid):
		return fail("occupied")
	if action == "refund" and not Rules.owner(f, uid).is_empty():
		return fail("worn")
	if action in ["keep", "accept", "enchant", "refine"]:
		return _affix_quote(ledger, req, uid, item)
	if ledger.pending.has(uid):
		return fail("pending")
	var equipment := ledger.duplicate()
	equipment.wallet = f.equipment.wallet
	var plan := Recipes.plan_recipe(req, {"equipment": equipment, "revision": ledger.revision,
		"jobs": Rules.book.roles.keys(), "item": item, "unlocked": Rules.cleared_stage(s, WORKSHOP_STAGE)})
	if plan.ok and action == "refund":
		plan.gain.gold = Rules.gear_refund(item).gold
	if plan.ok and action in ["enhance", "craft"] and plan.cost.has("gold"):
		var raw := int(plan.cost.gold)
		plan.cost.gold = Rules.forge_gold(f, raw)
		if raw > plan.cost.gold:
			var patch: Dictionary = plan.changes.item if action == "craft" else plan.changes.patch
			patch.forge_saving = int(item.get("forge_saving", 0)) + raw - int(plan.cost.gold)
	return plan


static func _affix_quote(ledger: Dictionary, req: Dictionary, uid: String, item: Dictionary) -> Dictionary:
	if item.is_empty() or not item.has("series") or int(item.q) < 2:
		return fail("item")
	var pending: Dictionary = ledger.pending.get(uid, {})
	var cost := {}
	var changes := {}
	if req.action in ["keep", "accept"]:
		if pending.is_empty() or pending.id != req.get("candidate_id"):
			return fail("candidate")
		changes.item = Affixes.choose(item, pending, req.action == "accept")
		if changes.item.is_empty():
			return fail("candidate")
	else:
		if not pending.is_empty() or (req.action == "refine" and item.affix.is_empty()):
			return fail("pending")
		cost.stone = Affixes.stone_cost(req.action == "refine")
	return {"ok": true, "cost": cost, "gain": {}, "changes": changes}


static func _commit(f: Dictionary, action: String, uid: String, changes: Dictionary, result: Dictionary) -> bool:
	var ledger: Dictionary = f.progression
	if action in WAREHOUSE_ACTIONS or action == "receive_loot":
		return Warehouse.commit(f, changes)
	match action:
		"career", "talents":
			var member: Dictionary = f.members[uid]
			member.merge(Career.initial(member, Rules.template_id(uid), Rules.job(uid)))
			member.merge(changes, true)
		"learn":
			ledger.blueprints[changes.blueprint] = true
			if changes.free:
				ledger.free_used = true
		"craft":
			f.serial += 1
			result.uid = str(f.serial)
			if f.inventory.has(result.uid):
				return false
			f.inventory[result.uid] = changes.item
		"change", "enhance":
			f.inventory[uid].merge(changes.patch, true)
			if action == "change" and not f.inventory[uid].has("affix"):
				f.inventory[uid].affix = {}
		"refund":
			f.inventory.erase(uid)
		"enchant", "refine":
			var item: Dictionary = f.inventory[uid]
			var refine := action == "refine"
			var options := Affixes.roll_options(item.q, item.affix.kind if refine else "")
			if options.is_empty():
				return false
			var candidate := Affixes.plan(item, refine, randi_range(0, options.size() - 1))
			if candidate.is_empty():
				return false
			candidate.id = ledger.revision + 1
			ledger.pending[uid] = candidate
			result.candidate = candidate.duplicate(true)
		"keep", "accept":
			f.inventory[uid] = changes.item
			ledger.pending.erase(uid)
		"exchange":
			pass
		_:
			return false
	return true
