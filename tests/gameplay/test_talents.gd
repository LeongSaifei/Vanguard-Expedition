## 个人天赋纯模型回归。全程使用内存成员和 JSON 往返。
extends SceneTree

const Talents := preload("res://scripts/models/roster/career/talent_rules.gd")
const Rules := preload("res://scripts/models/roster/career/career_rules.gd")
const Quote := preload("res://scripts/models/roster/career/career_quote.gd")

var checks := 0
var failures := 0


func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _edit(id: String, rank: int = 1) -> Dictionary:
	return {"id": id, "rank": rank}


func _quote(hero: Dictionary, edits: Array) -> Dictionary:
	return Talents.propose(hero, edits, {"target_uid": hero.id, "expected_revision": hero.career_revision})


func _initialize() -> void:
	var hero := {"id": "one", "quality": 4, "level": 100, "breaks": 4}
	var catalog := Rules.catalog()
	for base: String in catalog.classes:
		hero.merge(Rules.initial({}, base, base), true)
		for branch: String in catalog.classes[base].branches:
			hero.branch_id = branch
			hero.has_specialized = true
			var sample := _quote(hero, [_edit(base + ".force0"), _edit(branch + ".life0")])
			_check(sample.ok and sample.preview.available == 34, branch)
	hero.merge(Rules.initial({}, "mage", "mage"), true)
	hero.quality = 0
	_check(Talents.project(hero).total == 28 and not _quote(hero, [_edit("mage.force0")]).ok, "white")
	hero.quality = 1
	_check(not _quote(hero, [_edit("mage.a.force0")]).ok, "no branch")
	hero.level = 1
	hero.breaks = 0
	_check(_quote(hero, [_edit("mage.force0", 3)]).reason == "over_budget", "shared budget")
	hero.merge({"level": 100, "breaks": 4, "quality": 2, "branch_id": "mage.a", "has_specialized": true}, true)
	var twin := hero.duplicate(true)
	twin.id = "two"
	var start := [_edit("mage.force0", 3), _edit("mage.a.force0")]
	_check(not _quote(hero, start + [_edit("mage.a.force1", 3)]).ok, "own tree excludes self")
	start.append(_edit("mage.a.guard0", 3))
	start.append(_edit("mage.a.force1"))
	start.append(_edit("mage.a.swift"))
	_check(_quote(hero, start + [_edit("mage.a.sun")]).reason == "locked", "blue core")
	hero.quality = 4
	var plan := _quote(hero, start + [_edit("mage.a.sun")])
	_check(plan.ok and plan.preview.spent == 10 and hero.talent_ranks.is_empty(), "preview")
	hero.merge(plan.changes, true)
	_check(twin.talent_ranks.is_empty() and Talents.validate(hero).is_empty(), "independent")
	var context := {"target_uid": hero.id, "expected_revision": 0}
	_check(Talents.propose(hero, start, context).reason == "stale_revision", "stale")
	context.expected_revision = 1
	var swap := _quote(hero, [_edit("mage.a.steady")])
	_check(swap.refund_points == 2 and swap.removed_ranks.has("mage.a.sun"), "exclusive cascade")
	var lower := _quote(hero, [_edit("mage.a.guard0", 0)])
	_check(lower.refund_points == 6 and not lower.preview.ranks.has("mage.a.force1"), "tier cascade")
	_check(_quote(hero, [{"reset": "common"}]).refund_points == 3, "common reset")
	_check(_quote(hero, [{"reset": "branch"}]).refund_points == 7, "branch reset")
	_check(_quote(hero, [{"reset": "all"}]).refund_points == 10, "reset")
	var change := Quote.propose_change(hero, "mage.b", catalog, context)
	_check(change.refund_points == 7 and change.changes.talent_ranks == {"mage.force0": 3}, "respec")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(hero))
	_check(Talents.normalize(loaded) and loaded.talent_ranks == hero.talent_ranks, "reload")
	loaded.talent_ranks.erase("mage.a.force0")
	loaded.talent_ranks["retired"] = 1
	_check(Talents.normalize(loaded) and Talents.project(loaded).spent == 6, "retired and orphaned")
	for bad: Variant in [0, -1, 1.5, true, "1", 4]:
		loaded.talent_ranks["mage.force0"] = bad
		_check(not Talents.normalize(loaded), "invalid rank")
	hero.talent_ranks["mage.a.steady"] = 1
	_check(not Talents.normalize(hero), "reject conflicting save")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
