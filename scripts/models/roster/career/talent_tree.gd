## 四个技能分别计点。模板按同一路线从浅到深展开，前置始终先于后继。
extends RefCounted

const DATA := preload("res://data/progression/talents.json")
# Each class supplies its own common and branch nodes. Keep unconfigured
# classes on the existing inert placeholders so saves and point pools agree.
const SOURCES := {
	"rogue": preload("res://data/progression/rogue_skills.json"),
	"knight": null, "mage": null, "cleric": null, "ranger": null,
}


static func definitions(owner: String) -> Dictionary:
	var source: JSON = SOURCES.get(owner.get_slice(".", 0))
	return source.data.nodes if source != null else {}


static func pools(member: Dictionary, branch: String) -> Dictionary:
	var result := {}
	var breaks := clampi(int(member.get("breaks", 0)), 0, 4)
	var level := clampi(int(member.get("level", 1)), 1, 100)
	var quality := clampi(int(member.get("quality", 0)), 0, 4)
	var cap := int(DATA.data.caps[quality])
	for slot: String in DATA.data.unlock:
		var start := int(DATA.data.unlock[slot])
		var unlocked := breaks >= start and (start < 2 or not branch.is_empty())
		var points := 0
		if unlocked:
			if breaks == 4:
				points = cap if level >= 85 + 5 * start else cap - 1
			elif slot == "basic":
				points = mini(2, floori(level / 10.0)) if breaks == 0 else int(DATA.data.basic_points[breaks - 1][quality])
			else:
				var curve: Array = DATA.data.catch_up[slot]
				var step := clampi(floori(level / 10.0) - 2 * start, 0, curve.size() - 1)
				var bonus := floori((cap - 7) * step / float(curve.size() - 1))
				points = int(curve[step]) + bonus
		result[slot] = {"total": points, "available": points, "spent": 0, "unlocked": unlocked}
	return result


static func templates(owner: String, tree: String) -> Dictionary:
	var nodes := {}
	if owner.is_empty():
		return nodes
	var configured := definitions(owner)
	var slots := ["basic", "tech"] if tree == "common" else ["passive", "ult"]
	for slot: String in slots:
		for lane: String in ["a", "b", "c"]:
			var previous := ""
			for depth: int in range(1, 7):
				var id := "%s.%s.%s%d" % [owner, slot, lane, depth]
				var node: Dictionary = configured.get(id, DATA.data.placeholder).duplicate(true)
				node.merge({
					"id": id, "tree": tree, "slot": slot, "lane": lane, "depth": depth,
					"requires": previous, "max_rank": 1, "effect": node.effects[0],
					"breaks": maxi(int(DATA.data.depth_breaks[depth - 1]), int(DATA.data.unlock[slot])),
				})
				nodes[id] = node
				previous = id
	return nodes


static func conflicts(a: Dictionary, b: Dictionary) -> bool:
	return a.slot == b.slot and a.has("group") and a.group == b.get("group")


static func over_budget(nodes: Dictionary, ranks: Dictionary, budgets: Dictionary) -> bool:
	var counts := {}
	for id: String in ranks:
		var slot: String = nodes[id].slot
		counts[slot] = int(counts.get(slot, 0)) + 1
		if counts[slot] > budgets[slot].total:
			return true
	return false


static func reachable(nodes: Dictionary, requested: Dictionary) -> Dictionary:
	var kept := {}
	for id: String in nodes:
		if not requested.has(id) or nodes[id].locked:
			continue
		var previous: String = nodes[id].requires
		if previous.is_empty() or kept.has(previous):
			kept[id] = 1
	return kept
