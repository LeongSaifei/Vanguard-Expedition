## 职业规则回归。所有成员与配置均使用内存副本。
extends SceneTree

const Rules := preload("res://scripts/models/roster/career/career_rules.gd")
const Quote := preload("res://scripts/models/roster/career/career_quote.gd")
const Migration := preload("res://scripts/models/roster/career/career_migration.gd")


var checks := 0
var failures := 0


func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var check := Callable(self, "_check")
	var catalog := Rules.catalog()
	var ids: Dictionary = {}
	for base: String in catalog.classes:
		var branches := Rules.branches(base, catalog)
		check.call(branches.size() == 2, "two choices per class")
		for branch: String in branches:
			ids[branch] = true
	check.call(ids.size() == 10, "globally unique branch IDs")
	var ctx := {"target_uid": "u42_s9", "expected_revision": 0, "template_id": "s9"}
	var hero := {"quality": 2, "paths": [1, 2], "candidate": [4], "breaks": 2}
	var proposal := Migration.propose(hero, catalog, ctx)
	check.call(proposal.ok and proposal.changes.base_class_id == "mage", "explicit legacy mapping")
	check.call(proposal.changes.paths == [] and hero.paths == [1, 2], "legacy preview isolated")
	hero.merge(proposal.changes, true)
	var twin := hero.duplicate(true)
	check.call(not hero.has_specialized and not hero.free_respec_used, "defer first choice")
	check.call(not Quote.propose_change(hero, "cleric.a", catalog, ctx).ok, "class fixed")
	var first := Quote.propose_change(hero, "mage.a", catalog, ctx)
	check.call(first.ok and first.cost.is_empty() and not first.changes.free_respec_used, "first choice")
	hero.merge(first.changes, true)
	check.call(twin.branch_id == "" and hero.candidate == [4], "independent twin and candidate")
	check.call(not Quote.propose_change(hero, "mage.b", catalog, ctx).ok, "stale revision")
	ctx.expected_revision = 1
	check.call(not Quote.propose_change(hero, "mage.a", catalog, ctx).ok, "same branch")
	catalog.classes.mage.common_nodes = {"focus": 3}
	hero.talent_ranks = {"focus": 2, "special": 3}
	var second := Quote.propose_change(hero, "mage.b", catalog, ctx)
	check.call(second.cost.is_empty() and second.changes.free_respec_used, "one free swap")
	check.call(second.changes.talent_ranks == {"focus": 2} and second.refund_points == 3, "refund")
	hero.merge(second.changes, true)
	ctx.expected_revision = 2
	var before := hero.duplicate(true)
	check.call(not Quote.propose_change(hero, "mage.a", catalog, ctx).ok and hero == before, "poor")
	ctx["balances"] = {"gold": 100, "iron": 1}
	var paid := Quote.propose_change(hero, "mage.a", catalog, ctx)
	check.call(paid.ok and paid.cost == ctx.balances and hero == before, "paid preview")
	catalog.respec_cost = {}
	check.call(not Quote.propose_change(hero, "mage.a", catalog, ctx).ok, "missing price")
	hero.branch_id = "retired"
	var forced := Quote.propose_change(hero, "mage.a", catalog, ctx)
	check.call(forced.ok and forced.cost.is_empty() and forced.changes.free_respec_used, "retired")
	_test_legacy_and_kit(check, catalog)
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _test_legacy_and_kit(check: Callable, catalog: Dictionary) -> void:
	var ctx := {"target_uid": "s9", "template_id": "s7"}
	check.call(Migration.propose({}, catalog, ctx).reason == "pending_class", "ambiguous class")
	ctx.template_id = "missing"
	check.call(not Migration.propose({}, catalog, ctx).ok, "unknown legacy template")
	ctx.template_id = "s9"
	catalog["legacy_branches"] = {"s9": "mage.b"}
	var assigned := Migration.propose({"quality": 2}, catalog, ctx)
	check.call(assigned.changes.branch_id == "mage.b" and not assigned.changes.free_respec_used, "assigned")
	catalog["kits"] = {"mage": {"basic": "hit", "tech": "cast"}, "mage.b": {"passive": "ice", "ult": "storm"}}
	var hero: Dictionary = assigned.changes
	hero["quality"] = 4
	check.call(Rules.resolve_kit(hero, catalog).tech == "", "gold basic only before break")
	hero["breaks"] = 1
	check.call(Rules.project(hero, catalog).branch_id == "" and hero.branch_id == "mage.b", "dormant")
	hero.quality = 0
	check.call(Rules.resolve_kit(hero, catalog).tech == "cast", "white base tech")
	hero.breaks = 2
	var active := Rules.resolve_kit(hero, catalog)
	check.call(active.tech == "cast" and active.ult == "" and active.passive == "ice", "base tech retained")
	hero.breaks = 3
	check.call(Rules.resolve_kit(hero, catalog).ult == "storm", "white ultimate")
