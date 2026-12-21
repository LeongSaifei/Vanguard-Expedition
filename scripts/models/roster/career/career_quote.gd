## 报价只生成成员字段补丁。调用方负责重新报价、扣款和原子写入。
extends RefCounted

const Rules := preload("res://scripts/models/roster/career/career_rules.gd")


static func plan(context: Dictionary, reason: String, patch: Dictionary = {}, cost: Dictionary = {}) -> Dictionary:
	var revision := int(context.get("expected_revision", -1))
	return {
		"ok": reason.is_empty(), "reason": reason, "uid": str(context.get("target_uid", "")),
		"revision": revision, "expected_revision": revision, "gain": {},
		"cost": cost.duplicate(), "costs": cost.duplicate(),
		"changes": patch.duplicate(true), "next_career": patch.duplicate(true),
		"removed_ranks": {}, "refund_points": 0,
	}


static func propose_change(member: Dictionary, target_id: String, catalog: Dictionary, context: Dictionary) -> Dictionary:
	var uid := str(context.get("target_uid", ""))
	if uid.is_empty() or member.get("uid", uid) != uid:
		return plan(context, "invalid_uid")
	var revision := int(member.get("career_revision", 0))
	if revision < 0 or revision != context.get("expected_revision", -1) or revision == 9223372036854775807:
		return plan(context, "stale_revision")
	var identity := Rules.project(member, catalog)
	if not identity.can_specialize:
		return plan(context, "locked")
	if target_id.is_empty() or not identity.branches.has(target_id):
		return plan(context, "invalid_branch")
	if target_id == identity.branch_id:
		return plan(context, "same_branch")
	var cost: Dictionary = {}
	var used := bool(identity.free_respec_used)
	if not identity.branch_id.is_empty():
		if used:
			cost = catalog.get("respec_cost", {}).duplicate()
			var problem := _price_error(cost, context.get("balances", {}))
			if not problem.is_empty():
				return plan(context, problem, {}, cost)
			for key: String in cost:
				cost[key] = int(cost[key])
		used = true
	var common: Dictionary = catalog.classes[identity.base_class_id].get("common_nodes", {})
	var retained: Dictionary = {}
	var removed: Dictionary = {}
	var refund := 0
	var ranks: Dictionary = member.get("talent_ranks", {})
	for node: String in ranks:
		var rank := int(ranks[node])
		if rank <= 0 or rank != ranks[node] or rank > 36:
			return plan(context, "invalid_rank")
		if rank <= int(common.get(node, 0)):
			retained[node] = rank
		else:
			removed[node] = rank
			refund += rank
	var result := plan(context, "", {
		"branch_id": target_id, "has_specialized": true, "free_respec_used": used,
		"career_revision": revision + 1, "talent_ranks": retained,
	}, cost)
	result.removed_ranks = removed
	result.refund_points = refund
	return result


static func _price_error(cost: Dictionary, balances: Dictionary) -> String:
	if not cost.has("gold") or cost.size() < 2:
		return "missing_price"
	for key: String in cost:
		if key not in ["gold", "iron", "wood", "hide", "dust"]:
			return "invalid_price"
		if typeof(cost[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return "invalid_price"
		if cost[key] <= 0 or cost[key] > 1000000000 or int(cost[key]) != cost[key]:
			return "invalid_price"
		if balances.get(key, 0) < cost[key]:
			return "insufficient_resources"
	return ""
