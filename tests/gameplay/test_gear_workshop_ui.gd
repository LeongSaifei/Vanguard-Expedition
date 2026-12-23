extends SceneTree
## Exercise the real workshop controls against a deterministic snapshot, without player storage.
const Workshop = preload("res://scripts/views/residence/gear/gear_workshop.gd")
var view := Workshop.new()
var checks := 0
var failures := 0
var sent := {}
var missing_plan := false
var item := {"slot": "weapon", "q": 2, "job": "a", "series": "atk", "uid": "9",
	"locked": false, "enhance": 0, "eligible": true, "affix": {}}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _query(request: Dictionary) -> Dictionary:
	if missing_plan and request.action == "craft":
		return {"ok": false, "reason": "permission"}
	match request.action:
		"page":
			var held := item.duplicate()
			held.count = 3
			return {"items": [item], "page": request.page, "pages": 2, "used": 31, "capacity": 600,
				"pending_count": 3, "warehouse": {"auto": [false, false, false, false, false], "batches": {"b": held}}}
		"compare":
			return {"before": "100", "after": "110"}
	return {"ok": true, "plan": {"cost": {"stone": 1}, "gain": {}, "changes": {"warn": request.action == "exchange"}}}


func _send(request: Dictionary) -> Dictionary:
	sent = request.duplicate(true)
	return {"ok": true}


func _click(key: String) -> void:
	var button := view.find_child("Gear" + key, true, false) as Button
	_check(button != null and not button.disabled, key)
	if button != null and not button.disabled:
		button.pressed.emit()


func _run() -> void:
	root.add_child(view)
	view.size = Vector2(920, 500)
	var snapshot := {"uid": "hero", "job": "a", "roles": {"a": "A"}, "ui": {}, "reserve": 3,
		"series_names": {"atk": "X"}, "affix_names": {"atk": "Y"},
		"five_class": {"inventory": {"9": item}, "members": {"hero": {"items": {"weapon": "", "armor": "", "trinket": ""}}},
			"equipment": {"wallet": {"gold_mat": 4, "purple": 2, "stone": 1}}}}
	view.setup(snapshot, _query, _send)
	await process_frame
	_click("Item9")
	_click("Action_five_wear")
	_check(sent.get("id") == "hero@weapon@9" and sent.action == "five_wear", "wear directly")
	sent.clear()
	_check(view.find_child("GearNavigation", true, false) == null, "residence has no forge tabs")
	_check(view.find_child("GearGoImprove", true, false) != null and view.find_child("GearAction_enhance", true, false) == null, "residence links to forge")
	snapshot.ui.tab = "Improve"
	view.setup(snapshot, _query, _send)
	_check(view.get_node("GearNavigation").get_child_count() == 3 and view.find_child("GearAction_five_wear", true, false) == null, "forge only shows forge operations")
	_check(view.find_child("GearAction_enhance", true, false) != null, "spare gear can still be enhanced")
	_click("Modify")
	_click("Action_enchant")
	var banner := view.find_child("ItemBanner", true, false) as Control
	var confirm := view.find_child("GearConfirm", true, false) as Button
	_check(banner != null and banner.is_visible_in_tree() and confirm != null and confirm.is_visible_in_tree(),
		"review stays beside the chosen item")
	_check(view.back_step() and view.find_child("GearConfirm", true, false) == null, "back cancels the review")
	_check(view.back_step() and view.find_child("GearModify", true, false) != null, "back returns to item")
	_check(sent.is_empty(), "cancel must leave inventory untouched")
	_click("Modify")
	_click("Action_enchant")
	_click("Confirm")
	_check(sent.get("target_uid") == "9", "enchant the chosen UID")
	snapshot.five_class.progression = {"blueprints": {}, "pending": {"9": {"id": 12, "new": {"kind": "atk", "bp": 310}}}}
	view.setup(snapshot, _query, _send)
	_click("Action_accept")
	_click("Confirm")
	_check(sent.get("candidate_id") == 12, "candidate identity")
	snapshot.five_class.progression.pending.clear()
	snapshot.ui = {"tab":"Warehouse"}
	view.setup(snapshot, _query, _send)
	_check(view.find_child("GearModify", true, false) == null and view.find_child("GearGoImprove", true, false) != null, "bag sends upgrades to forge")
	_check(view.find_child("GearAction_five_wear", true, false) == null and view.find_child("GearGoWear", true, false) != null, "bag sends wear to residence")
	_check(view.find_child("LockButton_9", true, false) != null, "bag has lock control")
	view._select_all()
	_click("Action_salvage")
	_click("Confirm")
	_check(sent.get("uids") == ["9"], "selected batch")
	snapshot.ui = {"tab":"Improve"}
	view.setup(snapshot, _query, _send)
	_click("Forge")
	missing_plan = true
	_click("Action_craft")
	view.setup(snapshot, _query, _send)
	_check(view.find_child("ProgressionError", true, false) != null, "missing blueprint survives refresh")
	snapshot.ui.notice.until = Time.get_ticks_msec() - 1
	view.setup(snapshot, _query, _send)
	_check(view.find_child("ProgressionError", true, false) == null, "expired blueprint error removed")
	var make := view.find_child("GearAction_craft", true, false) as Button
	_check(make != null and make.disabled, "craft unavailable while the blueprint is missing")
	missing_plan = false
	view.setup(snapshot, _query, _send)
	_click("Action_craft")
	_click("Cancel")
	_click("Action_exchange")
	_click("Confirm")
	_check(sent.get("confirm_reserve") == true and sent.get("count") == 1, "reserve confirmation")
	snapshot.ui = {"tab":"Warehouse"}
	view.setup(snapshot, _query, _send)
	_click("Held")
	_click("Action_claim_batch")
	_click("Confirm")
	_check(sent.get("batch_id") == "b" and sent.get("count") == 1, "partial claim")
	view.setup(snapshot, _query, _send)
	_click("Auto")
	var previous := sent.duplicate()
	var filters := view.find_children("*", "OptionButton", true, false)
	var gold: OptionButton = filters.back()
	gold.item_selected.emit(2)
	_check(sent == previous, "gold toggle requires explicit confirmation")
	_click("Confirm")
	_check(sent.get("confirm_gold") == true and sent.get("q") == 4 and sent.get("mode") == "below_max", "gold confirmation")
	view.queue_free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
