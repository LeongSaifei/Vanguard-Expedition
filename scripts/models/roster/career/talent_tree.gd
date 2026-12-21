## 按职业和分支展开模板。通过从空树重放可达节点，避免循环前置和高层互相解锁。
extends RefCounted

const DATA := preload("res://data/progression/talents.json")


static func total(member: Dictionary) -> int:
	var rules: Dictionary = DATA.data
	var level := clampi(int(member.get("level", 1)), 1, 100)
	var breaks := clampi(int(member.get("breaks", int(member.get("broken", false)))), 0, 4)
	return floori(level / float(rules.level_step)) + breaks * int(rules.per_break) + clampi(
		int(member.get("quality", 0)), 0, 4) * int(rules.per_quality)


static func templates(owner: String, tree: String) -> Dictionary:
	var nodes := {}
	if owner.is_empty():
		return nodes
	var definitions: Dictionary = DATA.data[tree]
	for key: String in definitions:
		var node: Dictionary = definitions[key].duplicate(true)
		var variant: Dictionary = DATA.data.variants.get(owner, {})
		node.name = variant.get(key, node.name)
		if node.get("replace_slot") == "tech" and variant.has("followup"):
			node.effect.followup = variant.followup.duplicate()
		node["tree"] = tree
		node["id"] = owner + "." + key
		if not node.requires.is_empty():
			node.requires = owner + "." + node.requires
		node["quality"] = 1 if tree == "common" else (3 if node.get("group") == "core" else 2)
		nodes[node.id] = node
	return nodes


static func conflicts(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["group", "replace_slot"]:
		if a.has(key) and a[key] == b.get(key):
			return true
	return false


static func spent(ranks: Dictionary) -> int:
	var points := 0
	for rank: Variant in ranks.values():
		points += int(rank)
	return points


static func reachable(nodes: Dictionary, requested: Dictionary, quality: int) -> Dictionary:
	var kept := {}
	var points := {"common": 0, "branch": 0}
	var progress := true
	while progress:
		progress = false
		for id: String in nodes:
			if kept.has(id) or not requested.has(id):
				continue
			var node: Dictionary = nodes[id]
			if quality < node.quality or points[node.tree] < node.threshold:
				continue
			if not node.requires.is_empty() and not kept.has(node.requires):
				continue
			kept[id] = int(requested[id])
			points[node.tree] += kept[id]
			progress = true
	return kept
