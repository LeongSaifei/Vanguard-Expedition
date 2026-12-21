## 个人天赋报价与读档校验。所有编辑在副本上执行，确认时由调用方重算并合入补丁。
extends RefCounted

const TalentTree := preload("res://scripts/models/roster/career/talent_tree.gd")
const Rules := preload("res://scripts/models/roster/career/career_rules.gd")
const Quote := preload("res://scripts/models/roster/career/career_quote.gd")


static func _nodes(member: Dictionary) -> Dictionary:
	var identity := Rules.project(member, Rules.DATA.data)
	if identity.branches.is_empty():
		return {}
	var nodes := TalentTree.templates(identity.base_class_id, "common")
	nodes.merge(TalentTree.templates(identity.branch_id, "branch"))
	return nodes


static func project(member: Dictionary) -> Dictionary:
	var nodes := _nodes(member)
	var ranks: Dictionary = member.get("talent_ranks", {}).duplicate()
	var total := TalentTree.total(member)
	var spent := TalentTree.spent(ranks)
	var effects := []
	for id: String in nodes:
		if ranks.has(id):
			var effect: Dictionary = nodes[id].effect.duplicate()
			effect["source"] = id
			effect.value *= int(ranks[id])
			effects.append(effect)
	return {
		"total": total, "spent": spent, "available": total - spent,
		"nodes": nodes, "ranks": ranks, "effects": effects,
	}


static func _integer(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high and value == int(value)


static func _plan(member: Dictionary, ranks: Dictionary, context: Dictionary) -> Dictionary:
	var before: Dictionary = member.talent_ranks
	var revision := int(member.career_revision)
	if before != ranks:
		if revision == 9223372036854775807:
			return Quote.plan(context, "stale_revision")
		revision += 1
	var patch := {"talent_ranks": ranks, "career_revision": revision}
	var result := Quote.plan(context, "", patch)
	for id: String in before:
		var diff := int(before[id]) - int(ranks.get(id, 0))
		if diff > 0:
			result.removed_ranks[id] = diff
			result.refund_points += diff
	return result


static func repair(member: Dictionary) -> Dictionary:
	var context := {"target_uid": member.get("uid", member.get("id", ""))}
	if not _integer(member.get("career_revision"), 0, 9223372036854775807):
		return Quote.plan(context, "invalid_revision")
	context["expected_revision"] = int(member.career_revision)
	if not member.get("talent_ranks") is Dictionary or not _integer(member.get("quality"), 0, 4):
		return Quote.plan(context, "invalid_talents")
	var nodes := _nodes(member)
	if nodes.is_empty():
		return Quote.plan(context, "invalid_class")
	var known := {}
	for id: Variant in member.talent_ranks:
		var rank: Variant = member.talent_ranks[id]
		if not id is String or id.is_empty() or not _integer(rank, 1, 3):
			return Quote.plan(context, "invalid_rank")
		if not nodes.has(id):
			continue
		if rank > nodes[id].max_rank or member.quality < nodes[id].quality:
			return Quote.plan(context, "locked")
		for other: String in known:
			if TalentTree.conflicts(nodes[id], nodes[other]):
				return Quote.plan(context, "conflict")
		known[id] = int(rank)
	if TalentTree.spent(member.talent_ranks) > TalentTree.total(member):
		return Quote.plan(context, "over_budget")
	return _plan(member, TalentTree.reachable(nodes, known, int(member.quality)), context)


static func normalize(member: Dictionary) -> bool:
	if member.get("talent_ranks") is Dictionary and member.talent_ranks.is_empty():
		return true
	var result := repair(member)
	if result.ok:
		member.merge(result.changes, true)
	return result.ok


static func validate(member: Dictionary) -> String:
	var result := repair(member)
	if not result.ok:
		return result.reason
	return "" if result.removed_ranks.is_empty() else "invalid_node"


static func propose(member: Dictionary, edits: Array, context: Dictionary) -> Dictionary:
	var uid := str(context.get("target_uid", ""))
	if uid.is_empty() or member.get("uid", member.get("id", uid)) != uid:
		return Quote.plan(context, "invalid_uid")
	if member.get("career_revision") != context.get("expected_revision", -1):
		return Quote.plan(context, "stale_revision")
	var error := validate(member)
	if not error.is_empty():
		return Quote.plan(context, error)
	var ranks: Dictionary = member.talent_ranks.duplicate()
	var nodes := _nodes(member)
	for edit: Variant in edits:
		if not edit is Dictionary:
			return Quote.plan(context, "invalid_edit")
		error = _edit(nodes, ranks, edit, int(member.quality))
		if not error.is_empty():
			return Quote.plan(context, error)
		ranks = TalentTree.reachable(nodes, ranks, int(member.quality))
		if int(edit.get("rank", 0)) > 0 and not ranks.has(edit.id):
			return Quote.plan(context, "prerequisite")
		if TalentTree.spent(ranks) > TalentTree.total(member):
			return Quote.plan(context, "over_budget")
	if ranks == member.talent_ranks:
		return Quote.plan(context, "no_change")
	var result := _plan(member, ranks, context)
	if result.ok:
		result["preview"] = project(member.merged(result.changes, true))
	return result


static func _edit(nodes: Dictionary, ranks: Dictionary, edit: Dictionary, quality: int) -> String:
	if edit.has("reset"):
		if edit.size() != 1 or edit.reset not in ["all", "common", "branch"]:
			return "invalid_reset"
		for key: String in ranks.keys():
			if edit.reset == "all" or nodes[key].tree == edit.reset:
				ranks.erase(key)
		return ""
	if edit.size() != 2 or not nodes.has(edit.get("id")):
		return "invalid_node"
	var node: Dictionary = nodes[edit.id]
	if not _integer(edit.get("rank"), 0, int(node.max_rank)):
		return "invalid_rank"
	if quality < node.quality:
		return "locked"
	if edit.rank == 0:
		ranks.erase(edit.id)
	else:
		for key: String in ranks.keys():
			if key != edit.id and TalentTree.conflicts(node, nodes[key]):
				ranks.erase(key)
		ranks[edit.id] = int(edit.rank)
	return ""
