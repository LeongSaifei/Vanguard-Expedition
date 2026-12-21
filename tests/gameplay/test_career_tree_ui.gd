## Exercise real editor buttons and quotes against an in-memory hero.
extends SceneTree

const Editor = preload("res://scripts/views/residence/career/career_tree.gd")
const Talents = preload("res://scripts/models/roster/career/talent_rules.gd")
const Rules = preload("res://scripts/models/roster/career/career_rules.gd")
const Quote = preload("res://scripts/models/roster/career/career_quote.gd")

var checks := 0
var failures := 0
var hero := {"uid": "one", "quality": 2, "level": 1}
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


func _refresh() -> void:
	var catalog := Rules.catalog()
	editor.setup(hero.uid, {"ui": ui, "quality": hero.quality, "revision": hero.career_revision,
		"career": Rules.project(hero, catalog), "talents": Talents.project(hero),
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
	editor.size.x = 760
	editor.confirmed.connect(func(request: Dictionary) -> void: sent.append(request))
	hero.merge(Rules.initial({}, "mage", "mage"))
	_refresh()
	_click("Branch0")
	_check(sent.is_empty() and hero.branch_id == "", "preview only")
	_click("ConfirmBranch")
	_check(sent.size() == 1 and sent[0].choice_id == "mage.a", "branch confirmation")
	if not sent.is_empty():
		hero.merge(_quote(sent.pop_back()).plan.changes, true)
	_refresh()
	editor._quote = func(_request: Dictionary) -> Dictionary: return {"ok":false, "reason":"prerequisite"}
	_click("Add0")
	_refresh()
	_check(editor.find_child("ProgressionError", true, false) != null, "prerequisite survives refresh")
	_check(int(ui.career_editor.notice.until) > Time.get_ticks_msec() + 3000, "readable lifetime")
	_click("Add0")
	_check(editor.find_child("ProgressionError", true, false) == null, "valid edit clears warning")
	_click("BranchTree")
	_click("Add0")
	_refresh()
	_check(ui.career_editor.plan.get("preview", {}).get("available") == 2, "shared budget")
	_check(hero.talent_ranks.is_empty() and sent.is_empty(), "no mutation")
	_click("ResetTree")
	_check(ui.career_editor.plan.get("preview", {}).get("available") == 3, "single tree reset")
	_click("CancelDraft")
	_check(ui.career_editor.request.is_empty() and sent.is_empty(), "cancel")
	_click("CommonTree")
	_click("Add0")
	_click("BranchTree")
	_click("Add0")
	_click("ConfirmTalents")
	_check(sent.size() == 1 and sent[0].edits.size() == 2, "single submission")
	if not sent.is_empty():
		hero.merge(_quote(sent.pop_back()).plan.changes, true)
	_refresh()
	_click("Branch1")
	_check(ui.career_editor.plan.get("refund_points") == 1, "refund exclusive points")
	_click("CancelDraft")
	_click("ResetAll")
	_check(ui.career_editor.plan.get("refund_points") == 2, "reset all")
	hero.career_revision += 1
	_refresh()
	_check(ui.career_editor.request.is_empty(), "discard stale request")
	editor.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
