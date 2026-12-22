extends RefCounted
## Skill details consume the frozen campaign profile and its active node sources.
const BOOK = preload("res://data/five_class.json")
const DATA = preload("res://data/progression/rogue_skills.json")


static func describe(profile: Dictionary, slot: String) -> String:
	var key := str(profile.get("id", ""))
	if slot in ["basic", "tech"]:
		key = str(profile.get("base_handler", key))
	if not BOOK.data.heroes.has(key):
		return ""
	if slot in ["passive", "ult"] and not profile.get("branch_passive", false):
		return DATA.data.copy.locked
	var hero: Dictionary = BOOK.data.heroes[key]
	var detail := str(hero.kit.get(slot, ""))
	if slot == "passive" and profile.has("base_handler"):
		detail = DATA.data.passives.get(key, detail)
	if slot == "basic" and DATA.data.copy.has(key):
		if key != "rogue" or not profile.tech:
			detail = str(DATA.data.copy[key]).format({"base":int(hero.basic_pct), "third":int(DATA.data.third)})
	if hero.rates.has(slot):
		for ends: Array in hero.rates[slot]:
			detail = detail.replace("%d→%d" % ends, str(int(ends[0])))
	var lines := PackedStringArray([detail.replace("%A", "%攻击力").replace("%H", "%生命上限")])
	for effect: Dictionary in profile.get("talent_effects", []):
		if effect.get("slot") == slot and DATA.data.nodes.has(effect.source):
			var node: Dictionary = DATA.data.nodes[effect.source]
			lines.append("%s　%s" % [node.name, node.description])
	return "\n".join(lines)
