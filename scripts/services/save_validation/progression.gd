extends RefCounted
## Validate the optional v19 progression extension on the decoded copy.
const Warehouse = preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd")
const Talents = preload("res://scripts/models/roster/career/talent_rules.gd")
const Format = preload("res://scripts/services/save_format.gd")
const Career = preload("res://scripts/models/roster/career/career_rules.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Plans = preload("res://scripts/models/workshop/gear_blueprints.gd")
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")


static func normalize(f: Dictionary, roster: Array) -> bool:
	var levels := {}
	for row: Dictionary in roster:
		levels[row.id] = int(row.level)
	var origins: Variant = f.get("legacy_equipment_origin", {})
	if not origins is Dictionary:
		return false
	for uid: Variant in origins:
		var origin: Variant = origins[uid]
		if not f.equipment.legacy_paid.has(uid) or not origin is Dictionary or origin.size() != 2:
			return false
		if not Format.whole(origin.get("q"), 0, 3) or int(origin.q) not in [0, 2, 3]:
			return false
		if not Format.whole(origin.get("enhance"), 0, 10):
			return false
		origin.q = int(origin.q)
		origin.enhance = int(origin.enhance)
	for uid: String in f.members:
		var member: Dictionary = f.members[uid]
		if member.has("base_class_id") or member.has("branch_id") or member.has("career_revision") \
				or member.has("has_specialized") or member.has("free_respec_used") or member.has("talent_ranks"):
			if not _career(uid, member, levels[uid]):
				return false
	for item: Dictionary in f.inventory.values():
		if item.has("series") or item.has("affix"):
			if item.get("series") not in Plans.book.series or not _affix(item.q, item.get("affix")):
				return false
	if not f.has("progression"):
		return true
	var ledger: Variant = f.progression
	if not ledger is Dictionary or not Plans.valid_state(ledger) or not ledger.get("pending") is Dictionary:
		return false
	if not Format.whole(ledger.get("revision"), 0, 2000000000):
		return false
	if ledger.has("warehouse"):
		if not Warehouse.valid(ledger.warehouse):
			return false
		ledger.warehouse = Warehouse.restore(ledger.warehouse)
	ledger.revision = int(ledger.revision)
	var seen := {}
	for uid: Variant in ledger.pending:
		var candidate: Variant = ledger.pending[uid]
		if not f.inventory.has(uid) or not candidate is Dictionary:
			return false
		var item: Dictionary = f.inventory[uid]
		if not Format.whole(candidate.get("id"), 1, ledger.revision) or seen.has(int(candidate.id)):
			return false
		candidate.id = int(candidate.id)
		seen[candidate.id] = true
		if not _affix(item.q, candidate.get("old")) or not _affix(item.q, candidate.get("new")):
			return false
		if Affixes.choose(item, candidate, true).is_empty():
			return false
	return true


static func _affix(q: int, value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if not value.is_empty():
		if not Format.whole(value.get("bp"), 1, 10000):
			return false
		value.bp = int(value.bp)
	return Affixes.valid(q, value)


static func _career(uid: String, member: Dictionary, level: int) -> bool:
	if member.get("base_class_id") != Rules.job(uid) or member.get("template_id") != Rules.template_id(uid):
		return false
	if not Format.whole(member.get("career_revision"), 0, 2000000000):
		return false
	if not member.get("free_respec_used") is bool or not member.get("has_specialized") is bool:
		return false
	if not member.get("branch_id") is String or not member.get("talent_ranks") is Dictionary:
		return false
	# JSON numbers arrive as floats. Normalize the representation before comparing
	# talent dictionaries so a reload alone never advances the career revision.
	for id in member.talent_ranks:
		var rank: Variant = member.talent_ranks[id]
		if Format.whole(rank, 0, 2000000000):
			member.talent_ranks[id] = int(rank)
	member.level = level
	var valid := Talents.normalize(member)
	member.erase("level")
	if not valid or member.career_revision > 2000000000:
		return false
	member.career_revision = int(member.career_revision)
	if not member.has_specialized:
		return member.get("branch_id") == "" and not member.free_respec_used
	if member.career_revision < (2 if member.free_respec_used else 1):
		return false
	return member.get("branch_id") in Career.branches(member.base_class_id, Career.DATA.data)
