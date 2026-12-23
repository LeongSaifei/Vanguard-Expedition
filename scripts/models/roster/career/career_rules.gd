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
	var available := int(member.get("breaks", 0)) >= 2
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


## Resolve the display form only from an active career and its chosen technique.
## The source slot and combat handler never depend on this visual.
static func active_key(base: String, member: Dictionary) -> String:
	var branch := str(member.get("branch_id", ""))
	if branch.is_empty() or int(member.get("breaks", 0)) < 2: return base
	if member.get("base_class_id") != base: return base
	return branch if branch in DATA.data.classes.get(base, {}).get("branches", []) else base


static func form_visual(base: String, member: Dictionary) -> String:
	var forms: Dictionary = DATA.data.forms
	var owner := active_key(base, member)
	if owner != base:
		var ranks: Dictionary = member.get("talent_ranks", {})
		for id: String in ranks:
			if id.begins_with(owner + ".") and forms.has(id) and int(ranks[id]) > 0:
				return forms[id]
	return forms.get(owner, forms.get(base, ""))


## One display tree per profession, built from the same kit and replacement nodes as combat.
static func form_tree(base: String) -> Dictionary:
	var config: Dictionary = DATA.data
	var heroes: Dictionary = preload("res://data/five_class.json").data.heroes
	var routes := {}
	var owners := [base] + branches(base, config)
	for owner: String in owners:
		var handler: String = config.kits[owner].handler
		var hero: Dictionary = heroes[handler]
		var branch := "" if owner == base else owner
		var route := {"key": owner, "branch": branch, "handler": handler, "visual": config.forms[owner],
			"caption": hero.duty, "tech": heroes[base].skill_cues.tech, "children": []}
		routes[owner] = route
		if owner == base: continue
		routes[base].children.append(owner)
		var nodes := TalentTree.templates(owner, "branch")
		for id: String in nodes:
			var node: Dictionary = nodes[id]
			if node.get("replace_slot") != "tech": continue
			route.children.append(id)
			routes[id] = {"key": id, "branch": branch, "handler": handler, "visual": config.forms[id],
				"caption": node.name, "tech": node.name, "effect": node.effect,
				"requires": node.requires, "prerequisite": nodes[node.requires].name,
				"threshold": int(node.threshold), "children": []}
	return routes


## 只解析显式技能引用，尚未配置的槽为空。
static func resolve_kit(member: Dictionary, config: Dictionary) -> Dictionary:
	var identity := project(member, config)
	var breaks := int(member.get("breaks", 0))
	var kits: Dictionary = config.get("kits", {})
	var result := {"basic": "", "tech": "", "ult": "", "passive": "", "sources": {}, "options": {}}
	for branch: String in identity.branches:
		if kits.has(branch):
			result.options[branch] = kits[branch].duplicate(true)
	for source: String in [identity.base_class_id, identity.branch_id]:
		if source.is_empty():
			continue
		var kit: Dictionary = kits.get(source, {})
		var slots := ["basic", "tech"] if source == identity.base_class_id else ["passive", "ult"]
		for slot: String in slots:
			if breaks < int(TalentTree.DATA.data.unlock[slot]):
				continue
			if not str(kit.get(slot, "")).is_empty():
				result[slot] = kit[slot]
				result.sources[slot] = source
	return result
