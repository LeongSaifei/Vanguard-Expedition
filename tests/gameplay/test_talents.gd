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
			var sample := _quote(hero, [_edit(base + ".basic.a1"), _edit(branch + ".passive.a1")])
			if base == "rogue":
				_check(sample.ok and sample.preview.available == 54 and sample.preview.nodes.size() == 72, branch)
			else:
				var common := base + ".basic.a1"
				var special := branch + ".passive.a1"
				_check(not sample.ok and sample.reason == "locked", branch)
				_check(_quote(hero, [_edit(special)]).reason == "locked", special)
				hero.talent_ranks = {common: 1, special: 1}
				_check(Talents.normalize(hero) and Talents.project(hero).spent == 2, "legacy placeholder")
				_check(_quote(hero, [_edit(common, 0)]).refund_points == 1, "legacy reduction")
				_check(_quote(hero, [{"reset": "all"}]).refund_points == 2, "legacy reset")
				_check(not _quote(hero, [_edit(common, 0), _edit(common)]).ok, "no reinvestment")
				hero.talent_ranks = {}
	hero.merge(Rules.initial({}, "rogue", "rogue"), true)
	hero.branch_id = "rogue.a"
	for quality: int in range(5):
		hero.quality = quality
		var cap := int([7, 8, 10, 12, 14][quality])
		for step: int in range(5):
			hero.level = 80 + step * 5
			_check(Talents.project(hero).total == (cap - 1) * 4 + step, "late milestones")
	hero.quality = 0
	hero.breaks = 0
	hero.level = 9
	_check(Talents.project(hero).total == 0, "before first point")
	hero.level = 10
	_check(_quote(hero, [_edit("rogue.basic.a1")]).ok, "first point")
	_check(_quote(hero, [_edit("rogue.tech.a1")]).reason == "locked", "skill gate")
	hero.breaks = 1
	hero.level = 20
	var start := [_edit("rogue.basic.a1"), _edit("rogue.basic.a2")]
	_check(_quote(hero, start + [_edit("rogue.basic.b1")]).reason == "over_budget", "independent")
	_check(_quote(hero, [_edit("rogue.basic.b2")]).reason == "prerequisite", "lane")
	hero.breaks = 3
	hero.level = 60
	start.append_array([_edit("rogue.tech.c1"), _edit("rogue.a.passive.a1"), _edit("rogue.a.ult.c1")])
	var plan := _quote(hero, start)
	_check(plan.ok and plan.preview.spent == 5 and hero.talent_ranks.is_empty(), "preview")
	hero.merge(plan.changes, true)
	var context := {"target_uid": hero.id, "expected_revision": 0}
	_check(Talents.propose(hero, start, context).reason == "stale_revision", "stale")
	context.expected_revision = 1
	var lower := _quote(hero, [_edit("rogue.basic.a1", 0)])
	_check(lower.refund_points == 2 and lower.preview.pools.tech.spent == 1, "cascade")
	_check(_quote(hero, [{"reset": "basic"}]).refund_points == 2, "slot reset")
	_check(_quote(hero, [{"reset": "all"}]).refund_points == 5, "all reset")
	var change := Quote.propose_change(hero, "rogue.b", catalog, context)
	_check(change.refund_points == 2 and change.changes.talent_ranks.size() == 3, "respec")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(hero))
	_check(Talents.normalize(loaded) and loaded.talent_ranks == hero.talent_ranks, "reload")
	loaded.talent_ranks.erase("rogue.basic.a1")
	loaded.talent_ranks["retired"] = 1
	_check(Talents.normalize(loaded) and Talents.project(loaded).spent == 3, "retired and orphaned")
	for bad: Variant in [0, -1, 1.5, true, "1", 2]:
		loaded.talent_ranks["rogue.basic.a1"] = bad
		_check(not Talents.normalize(loaded), "invalid rank")
	_test_progression(hero)
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _test_progression(hero: Dictionary) -> void:
	hero.merge(Rules.initial({}, "rogue", "rogue"), true)
	hero.branch_id = "rogue.a"
	for i: int in range(7):
		hero.level = 20 + 10 * i
		hero.breaks = floori(hero.level / 20.0)
		var pools: Dictionary = Talents.project(hero).pools
		_check(pools.tech.total == [1, 2, 3, 4, 5, 6, 6][i], "tech progression")
		_check(pools.passive.total == [0, 0, 1, 2, 4, 5, 6][i], "passive progression")
		_check(pools.ult.total == [0, 0, 0, 0, 1, 3, 6][i], "ultimate progression")
	hero.quality = 4
	var edits := []
	for lane: String in ["a", "b"]:
		for depth: int in range(1, 7):
			edits.append(_edit("rogue.basic.%s%d" % [lane, depth]))
	var swap := _quote(hero, edits)
	_check(swap.ok and swap.preview.spent == 11 and not swap.preview.ranks.has("rogue.basic.a6"), "form")
	hero.merge(swap.changes, true)
	hero.talent_ranks["rogue.basic.a6"] = 1
	_check(Talents.validate(hero) == "conflict", "conflicting save")
