extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Tx = preload("res://scripts/models/actions/progression_transactions.gd")
const Combat = preload("res://scripts/battle_core/progression/combat_math.gd")
const Save = preload("res://scripts/services/save_store.gd")
var checks := 0
var failures := 0
var model := Model.new()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	call_deferred("_run")


func _step(req: Dictionary, success := true) -> Dictionary:
	req.expected_revision = model.state.five_class.get("progression", {}).get("revision", 0)
	var before := JSON.stringify(model.state)
	var raw := JSON.stringify(req)
	var preview := model.availability("five_progression", raw)
	check(before == JSON.stringify(model.state), "read-only preview")
	var result := model.execute("five_progression", raw)
	check(preview.ok == success and result.ok == success, str(req) + " " + str(result.reason))
	if success:
		check(not model.execute("five_progression", raw).ok, "stale revision")
	else:
		check(before == JSON.stringify(model.state), "no partial commit")
	return result


func _run() -> void:
	# Pre-guide save: exercise the transaction gates independently of lesson order.
	model.state.camp_hub.erase("guide_tasks")
	_talents()
	_bag()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _talents() -> void:
	var s: Dictionary = model.state
	var other := Rules.add_individual(s, "rogue")
	model.member_by_id("rogue").level = 40
	s.five_class.members.rogue.breaks = 2
	s.five_class.members.rogue.quality = 2
	s.five_class.members[other].quality = 2
	_step({"action": "career", "target_uid": "rogue", "choice_id": "rogue.a"})
	var before := model.class_talent_tree("rogue")
	check(before.pools.basic.total == 5 and before.pools.passive.total == 1 and before.spent == 0, "independent pools")
	var req := {"action": "talents", "target_uid": "rogue", "edits": [
		{"id": "rogue.basic.a1", "rank": 1}, {"id": "rogue.a.passive.a1", "rank": 1}]}
	var result := _step(req)
	if not result.ok:
		return
	check(result.plan.preview.pools.passive.available == 0 and model.class_talent_tree(other).spent == 0, "independent identity")
	var profile: Dictionary = s.roster[0].five
	check(profile.talent_effects.size() == 2, "talent appears in panel projection")
	var slots := preload("res://scripts/battle_core/progression/rogue_talents.gd").compile_slots(profile.talent_effects)
	check(slots.get("basic", {}).get("power") == 3, "combat receives basic skill modifier")
	var damage := Combat.hit(100.0, 50.0, profile.get("gear_effects", {}), "normal")
	check(damage.hp_loss > 0.0 and damage.hp_loss < 100.0, "combat consumes projected effects")
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty() and saved.five_class.members.rogue.talent_ranks.size() == 2, "invested reload")
	req.edits = [{"id": "rogue.a.passive.b1", "rank": 1}]
	_step(req, false)
	req.edits = [{"id": "rogue.basic.a1", "rank": 1.5}]
	_step(req, false)
	_step({"action": "career", "target_uid": "rogue", "choice_id": "rogue.b"})
	check(model.class_talent_tree("rogue").ranks == {"rogue.basic.a1": 1}, "return only branch points")
	req.edits = [{"reset": "all"}]
	_step(req)
	check(model.class_talent_tree("rogue").spent == 0, "free reset")


func _bag() -> void:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var worn := Rules.new_item(f, "armor", 0, 0, "")
	f.members.rogue.items.armor = worn
	for i in 600:
		Rules.new_item(f, "armor", 0, 0, "")
	var page := model.class_warehouse_page({}, 19)
	check(page.total == 600 and page.items.size() == 30 and page.pages == 20, "full last page")
	check(not model.execute("five_remove", "rogue@armor").ok, "no extra slot for unequip")
	check(model.execute("five_wear", "rogue@armor@2").ok, "swap while full")
	var item := {"slot": "armor", "job": "", "series": "atk", "q": 2}
	var serial: int = f.serial
	var loot := Tx.receive_loot(model, [item, item], "offline")
	check(loot.ok and loot.plan.receipt.held == 2 and s.five_class.serial == serial, "fixed results without serial")
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty(), "full warehouse + overflow reload")
	if saved.is_empty():
		return
	s.five_class = saved.five_class
	var batch := "armor::atk:2"
	var claim := {"action": "claim_batch", "batch_id": batch, "count": 1}
	_step(claim, false)
	_step({"action": "salvage", "uids": [worn, worn]}, false)
	_step({"action": "salvage", "uids": [worn]})
	_step(claim)
	check(s.five_class.serial == serial + 1 and model.class_warehouse_page().pending_count == 1, "claim once")
	_step({"action": "salvage_batch", "batch_id": batch, "count": 1})
	_step({"action": "auto_salvage", "q": 4, "enabled": true}, false)
	_step({"action": "auto_salvage", "q": 4, "enabled": true, "confirm_gold": true})
	item.q = 4
	var coins: int = s.gold
	loot = Tx.receive_loot(model, [item], "online")
	check(loot.ok and loot.plan.receipt.salvaged == 1 and s.gold > coins, "automatic credit")
	_step({"action": "receive_loot", "items": [item]}, false)
	var bad := model.export_state()
	bad.five_class.progression.warehouse.auto[0] = 1
	check(Save.validate(bad).is_empty(), "reject non-boolean option")
