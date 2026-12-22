extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Save = preload("res://scripts/services/save_store.gd")
const ACTION := "five_progression"
var checks := 0
var failures := 0
var model := Model.new()


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	call_deferred("_run")


func _step(request: Dictionary, success := true) -> Dictionary:
	request.expected_revision = model.state.five_class.get("progression", {}).get("revision", 0)
	var raw := JSON.stringify(request)
	var before := JSON.stringify(model.state)
	var quote := model.availability(ACTION, raw)
	check(JSON.stringify(model.state) == before, "read only")
	var result := model.execute(ACTION, raw)
	check(result.ok == success and quote.ok == success, str(request) + str(result))
	if success:
		check(not model.execute(ACTION, raw).ok, "cannot replay")
	else:
		check(JSON.stringify(model.state) == before, "failed transaction changed state")
	return result


func _run() -> void:
	# Pre-guide save: exercise the transaction gates independently of lesson order.
	model.state.camp_hub.erase("guide_tasks")
	var s: Dictionary = model.state
	s.gold = 100000
	s.materials.merge({"iron": 10000, "hide": 10000, "dust": 10000}, true)
	s.five_class.equipment.wallet.stone = 100
	var recipe := {"action": "learn", "choice_id": "atk", "tier": "normal"}
	_step(recipe, false)
	s.cleared = [Rules.Data.stage_id(0, 1)]
	var gold: int = s.gold
	_step(recipe)
	check(s.gold == gold and s.materials.iron == 10000, "free first normal plan")
	_step(recipe, false)
	var craft := {"action": "craft", "choice_id": "atk", "slot": "weapon", "q": 2, "job": "rogue"}
	var gear := _step(craft)
	if gear.ok:
		_gear(gear.uid)
	_workshop()
	s.five_class.members.rogue.quality = 2
	var branch := {"action": "career", "target_uid": "rogue", "choice_id": "rogue.a"}
	_step(branch, false) # Blue quality alone cannot bypass the second breakthrough.
	model.member_by_id("rogue").level = 40
	s.five_class.members.rogue.breaks = 2
	s.five_class.members.rogue.quality = 0
	model.sync_profiles()
	gold = s.gold
	_step(branch)
	branch.choice_id = "rogue.b"
	_step(branch)
	check(s.gold == gold, "first choice and one free change")
	branch.choice_id = "rogue.a"
	s.gold = 0
	_step(branch, false)
	s.gold = gold
	var iron: int = s.materials.iron
	_step(branch)
	check(s.gold < gold and s.materials.iron < iron, "paid change")
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty() and saved.five_class.members.rogue.get("branch_id") == "rogue.a", "career reload")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _workshop() -> void:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	f.equipment.wallet.purple = 20
	f.equipment.wallet.gold_mat = 2
	_step({"action": "learn", "choice_id": "hp", "tier": "purple"})
	var craft := {"action": "craft", "choice_id": "hp", "q": 3, "slot": "armor"}
	var made := _step(craft)
	check(s.five_class.equipment.wallet.purple == 0, "charge purple for both steps")
	if made.ok:
		_step({"action": "enhance", "target_uid": made.uid})
		check(s.five_class.inventory[made.uid].enhance == 1, "enhance in inventory")
	_step({"action": "learn", "choice_id": "hp", "tier": "gold"})
	craft.q = 4
	_step(craft, false)
	var uid := Rules.new_item(s.five_class, "armor", 0, 4, "")
	var item: Dictionary = s.five_class.inventory[uid]
	item.merge({"series": "atk", "affix": {}, "locked": true})
	var change := {"action": "change", "choice_id": "hp", "target_uid": uid}
	_step(change, false)
	var exchange := {"action": "exchange", "count": 1, "expected_revision": s.five_class.progression.revision}
	check(not model.execute(ACTION, JSON.stringify(exchange)).ok, "reserve requires consent")
	exchange.confirm_reserve = true
	_step(exchange)
	_step(change)
	var updated: Dictionary = s.five_class.inventory[uid]
	check(updated.series == "hp" and updated.locked and updated.q == 4, "change only the series")
	_step({"action": "refund", "target_uid": uid}, false)
	s.five_class.equipment.wallet.gold_mat = 1
	s.five_class.equipment.wallet.purple = Rules.BALANCE_CAP
	_step(exchange, false)


func _gear(uid: String) -> void:
	var s: Dictionary = model.state
	var roll := _step({"action": "enchant", "target_uid": uid})
	if not roll.ok:
		return
	var balance: int = s.five_class.equipment.wallet.stone
	_step({"action": "refund", "target_uid": uid}, false)
	_step({"action": "enchant", "target_uid": uid}, false)
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty(), "pending reload")
	if saved.is_empty():
		return
	check(saved.five_class.progression.pending[uid] == roll.candidate, "same candidate")
	var bad := saved.duplicate(true)
	bad.five_class.progression.pending[uid].new.bp = 0.5
	check(Save.validate(bad).is_empty(), "reject malformed candidate")
	s.five_class = saved.five_class
	_step({"action": "accept", "target_uid": uid, "candidate_id": 0}, false)
	_step({"action": "accept", "target_uid": uid, "candidate_id": roll.candidate.id})
	check(s.five_class.equipment.wallet.stone == balance, "no second charge")
	var refined := _step({"action": "refine", "target_uid": uid})
	if not refined.ok:
		return
	check(refined.candidate.new.kind == roll.candidate.new.kind, "type lock")
	_step({"action": "keep", "target_uid": uid, "candidate_id": refined.candidate.id})
	var atk: int = s.roster[0].five.atk
	s.five_class.members.rogue.items.weapon = uid
	model.sync_profiles()
	check(s.roster[0].five.atk > atk, "fixed attack")
	_step({"action": "refund", "target_uid": uid}, false)
	s.five_class.members.rogue.items.weapon = ""
	_step({"action": "refund", "target_uid": uid})
	check(not s.five_class.inventory.has(uid), "refund removes item")
