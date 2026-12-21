## 职业身份只读投影。模板只标记来源，分支引用由职业表声明。
extends RefCounted

const TalentTree := preload("res://scripts/models/roster/career/talent_tree.gd")
const DATA := preload("res://data/progression/careers.json")


static func catalog() -> Dictionary:
	var config: Dictionary = DATA.data.duplicate(true)
	for kit: Dictionary in config.kits.values():
		var hero: Dictionary = preload("res://data/five_class.json").data.heroes[kit.handler]
		kit.merge(hero.skill_cues)
		kit.name = hero.duty
	for base: String in config.classes:
		var nodes := TalentTree.templates(base, "common")
		for id: String in nodes:
			config.classes[base].common_nodes[id] = int(nodes[id].max_rank)
	return config


static func branches(base_class_id: String, config: Dictionary) -> Array:
	return config.get("classes", {}).get(base_class_id, {}).get("branches", []).duplicate()


## 仅用于职业明确的新成员，旧档由 CareerMigration 提案。
static func initial(member: Dictionary, template_id: String, base_class_id: String) -> Dictionary:
	if template_id.is_empty() or branches(base_class_id, DATA.data).is_empty():
		return {}
	if member.get("base_class_id", base_class_id) != base_class_id:
		return {}
	return {
		"template_id": template_id, "base_class_id": base_class_id, "branch_id": "",
		"has_specialized": false, "free_respec_used": false,
		"career_revision": 0, "talent_ranks": {},
	}


static func project(member: Dictionary, config: Dictionary) -> Dictionary:
	var base := str(member.get("base_class_id", ""))
	var options := branches(base, config)
	var branch := str(member.get("branch_id", ""))
	var available := int(member.get("quality", 0)) in [2, 3, 4]
	var invalid := not branch.is_empty() and not options.has(branch)
	return {
		"base_class_id": base, "template_id": str(member.get("template_id", "")),
		"branch_id": branch if available and not invalid else "",
		"branches": options, "can_specialize": available and not options.is_empty(),
		"needs_reselection": invalid or (branch.is_empty() and member.get("has_specialized", false)),
		"career_revision": int(member.get("career_revision", 0)),
		"has_specialized": bool(member.get("has_specialized", false)),
		"free_respec_used": bool(member.get("free_respec_used", false)),
	}


## 只解析显式技能引用，尚未配置的槽为空。
static func resolve_kit(member: Dictionary, config: Dictionary) -> Dictionary:
	var identity := project(member, config)
	var quality := int(member.get("quality", 0))
	var kits: Dictionary = config.get("kits", {})
	var result := {"basic": "", "tech": "", "ult": "", "passive": "", "sources": {}, "options": {}}
	for branch: String in identity.branches:
		if kits.has(branch):
			result.options[branch] = kits[branch].duplicate(true)
	for source: String in [identity.base_class_id, identity.branch_id]:
		if source.is_empty():
			continue
		var kit: Dictionary = kits.get(source, {})
		for slot: String in ["basic", "tech", "ult", "passive"]:
			if slot == "tech" and quality < 1:
				continue
			if slot in ["ult", "passive"] and source != identity.branch_id:
				continue
			if slot == "ult" and quality < 3:
				continue
			if not str(kit.get(slot, "")).is_empty():
				result[slot] = kit[slot]
				result.sources[slot] = source
	return result
