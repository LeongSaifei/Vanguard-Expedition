## 旧成员迁移提案。只接受显式模板映射，不从 UID、外观、旧技能或名称猜职业。
extends RefCounted

const Rules := preload("res://scripts/models/roster/career/career_rules.gd")
const Quote := preload("res://scripts/models/roster/career/career_quote.gd")


static func propose(member: Dictionary, catalog: Dictionary, context: Dictionary) -> Dictionary:
	if member.has("career_revision"):
		return Quote.plan(context, "already_migrated")
	var template := str(context.get("template_id", member.get("archetype", "")))
	var mappings: Dictionary = catalog.get("legacy_templates", {})
	if not mappings.has(template):
		return Quote.plan(context, "unknown_template")
	var base := str(mappings[template])
	if base.is_empty():
		return Quote.plan(context, "pending_class")
	var patch := Rules.initial(member, template, base)
	if patch.is_empty() or Rules.branches(base, catalog).is_empty():
		return Quote.plan(context, "invalid_class")
	patch["paths"] = []
	patch.free_respec_used = bool(member.get("free_respec_used", false))
	patch.has_specialized = bool(member.get("has_specialized", false))
	var assigned := str(catalog.get("legacy_branches", {}).get(template, ""))
	if not assigned.is_empty() and int(member.get("quality", 0)) in [2, 3, 4]:
		if not Rules.branches(base, catalog).has(assigned):
			return Quote.plan(context, "invalid_branch")
		patch.branch_id = assigned
		patch.has_specialized = true
	return Quote.plan(context, "", patch)
