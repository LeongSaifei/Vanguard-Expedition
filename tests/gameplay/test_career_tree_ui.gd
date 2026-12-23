## Exercise real editor buttons and quotes against an in-memory hero.
extends SceneTree

const Editor = preload("res://scripts/views/residence/career/career_tree.gd")
const Talents = preload("res://scripts/models/roster/career/talent_rules.gd")
const Rules = preload("res://scripts/models/roster/career/career_rules.gd")
const Quote = preload("res://scripts/models/roster/career/career_quote.gd")

var checks := 0
var failures := 0
var hero := {"uid": "one", "quality": 2, "level": 1, "breaks": 0}
var ui := {}
var sent := []
var editor := Editor.new()


func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _quote(request: Dictionary) -> Dictionary:
	var context := {"target_uid": request.target_uid, "expected_revision": hero.career_revision, "balances": {}}
	var plan: Dictionary
	if request.action == "career":
		plan = Quote.propose_change(hero, request.choice_id, Rules.catalog(), context)
	else:
		plan = Talents.propose(hero, request.edits, context)
	return {"ok": plan.ok, "reason": plan.reason, "plan": plan}


func _refresh(mode := "") -> void:
	var catalog := Rules.catalog()
	var previews := {}
	var options: Array = Rules.branches(hero.base_class_id, catalog)
	options.append("")
	for branch: String in options:
		var sample := hero.merged({"branch_id":branch, "breaks":4, "level":100, "talent_ranks":{}}, true)
		previews[branch] = {"kit":Rules.resolve_kit(sample, catalog), "talents":Talents.project(sample), "profile":{}}
	editor.setup(hero.uid, {"previews":previews, "profile":{}, "breaks":hero.breaks,"ui": ui, "quality": hero.quality, "revision": hero.career_revision,
		"career": Rules.project(hero, catalog), "talents": Talents.project(hero),
		"mode": mode, "routes": Rules.form_tree(hero.base_class_id),
		"kit": Rules.resolve_kit(hero, catalog), "respec_cost": catalog.respec_cost}, _quote)


func _click(key: String) -> void:
	var button := editor.find_child(key, true, false) as Button
	_check(button != null and not button.disabled, key)
	if button and not button.disabled:
		button.pressed.emit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(editor)
	editor.size.x = 620
	editor.confirmed.connect(func(request: Dictionary) -> void: sent.append(request))
	hero.merge(Rules.initial({}, "mage", "mage"))
	_refresh("career")
	var diagram := editor.find_child("FormTree", true, false)
	_check(diagram != null and diagram.find_children("*", "Button", false, false).size() == 3, "one base and two careers")
	for id: String in ["Branch0", "Branch1"]:
		_check(editor.find_child(id, true, false).get_meta("locked"), "grey until learned: " + id)
	_click("Branch1")
	_check(editor.preview_route().key == "mage.b" and sent.is_empty() and hero.branch_id.is_empty(), "preview locked branch without spending")
	_refresh("career")
	_click("CancelDraft")
	_refresh()
	_check(editor.find_child("Add0", true, false) == null, "no spending on unimplemented mage talents")
	_check(editor.find_child("Branch0", true, false) != null and editor.find_child("Branch1", true, false) != null, "branch comparison while talents are pending")
	hero.merge(Rules.initial({}, "rogue", "rogue"), true)
	ui.clear()
	_refresh()
	_click("Branch0")
	await process_frame
	await process_frame
	_check(editor.get_combined_minimum_size().x <= 620, "preview fits right pane")
	_check(sent.is_empty() and hero.branch_id == "", "preview only")
	_check(editor.find_child("ConfirmBranch", true, false).disabled, "locked branch")
	_check(editor.find_child("Node17", true, false) != null and not editor.find_child("Add0", true, false), "read-only future tree")
	_click("CancelDraft")
	_check(editor.find_child("Add0", true, false).disabled, "no points at start")
	ui.lesson_slot = "tech"
	_refresh()
	_check(ui.career_editor.tree == "tech", "guide slot")
	var end := editor.find_child("Node15", true, false) as Button
	_check(end != null and end.accessibility_description.contains(str(Talents.project(hero).nodes["rogue.tech.b6"].name)), "locked last node has a player hint")
	if end != null:
		end.mouse_entered.emit()
		_check(editor.find_child("NodeDescription", true, false).text == str(Talents.project(hero).nodes["rogue.tech.a6"].description), "fixed detail previews locked node")
		end.mouse_exited.emit()
	_check(not editor.find_child("Add0", true, false), "locked tech")
	hero.merge(Rules.initial({}, "mage", "mage"), true)
	hero.level = 10
	hero.quality = 0
	ui.clear()
	ui.lesson_slot = "basic"
	_refresh()
	_check(editor.find_child("Add0", true, false) == null, "no spending on placeholders with available points")
	hero.talent_ranks = {"mage.basic.a1": 1}
	_refresh()
	_click("ResetTree")
	_check(ui.career_editor.plan.refund_points == 1, "legacy placeholder refund")
	_click("CancelDraft")
	ui = {}
	hero.merge(Rules.initial({}, "rogue", "rogue"), true)
	ui.lesson_slot = "basic"
	_refresh()
	_click("Add0")
	_click("Skill_passive")
	_click("CancelDraft")
	_check(hero.talent_ranks.is_empty(), "cancel from unchosen branch")
	hero.breaks = 2
	hero.level = 41
	hero.quality = 0
	_refresh()
	_click("Branch0")
	_click("ConfirmBranch")
	_check(sent.size() == 1 and sent[0].choice_id == "rogue.a", "branch confirmation")
	if not sent.is_empty():
		hero.merge(_quote(sent.pop_back()).plan.changes, true)
	_refresh()
	editor._quote = func(_request: Dictionary) -> Dictionary: return {"ok":false, "reason":"prerequisite"}
	_click("Add0")
	_refresh()
	_check(editor.find_child("ProgressionError", true, false) != null, "prerequisite survives refresh")
	_check(int(ui.career_editor.notice.until) > Time.get_ticks_msec() + 3000, "readable lifetime")
	_click("Add0")
	await process_frame
	await process_frame
	_check(editor.get_combined_minimum_size().x <= 620, "draft fits right pane")
	_check(editor.find_child("ProgressionError", true, false) == null, "valid edit clears warning")
	_click("Skill_passive")
	_click("Add0")
	_refresh()
	var pools: Dictionary = ui.career_editor.plan.preview.pools
	_check(pools.basic.spent == 1 and pools.passive.spent == 1 and pools.tech.spent == 0, "independent pools")
	_check(editor.find_child("Add12", true, false).disabled, "depth five locked")
	_check(hero.talent_ranks.is_empty() and sent.is_empty(), "no mutation")
	_check(editor.find_child("TalentPaths", true, false) != null and editor.find_child("PointBalance", true, false) != null, "talent paths and current skill budget")
	_click("ResetTree")
	pools = ui.career_editor.plan.preview.pools
	_check(pools.basic.spent == 1 and pools.passive.spent == 0, "single tree reset")
	_click("CancelDraft")
	_check(ui.career_editor.request.is_empty() and sent.is_empty(), "cancel")
	_click("Skill_basic")
	_click("Add0")
	_click("Skill_passive")
	_click("Add0")
	_click("ConfirmTalents")
	_check(sent.size() == 1 and sent[0].edits.size() == 2, "single submission")
	if not sent.is_empty():
		hero.merge(_quote(sent.pop_back()).plan.changes, true)
	_refresh()
	_click("Branch1")
	_check(ui.career_editor.plan.get("refund_points") == 1, "refund exclusive points")
	_click("CancelDraft")
	_click("ResetTree")
	_check(ui.career_editor.plan.get("refund_points") == 1, "reset current")
	hero.career_revision += 1
	_refresh()
	_check(ui.career_editor.request.is_empty(), "discard stale request")
	editor.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
