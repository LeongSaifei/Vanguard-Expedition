extends SceneTree
## Headless unit tests for BeginnerGuide evaluation, veteran auto-hide, dismiss, reward claim, and save round-trip.

const BeginnerGuide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const GameModel = preload("res://scripts/models/game_model.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	_test_class_progression()
	_test_fresh_progression_and_reward()
	_test_veteran_auto_hide()
	_test_dismiss_and_save_roundtrip()
	print("BEGINNER_GUIDE_TEST_COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_fresh_progression_and_reward() -> void:
	var model := GameModel.new()
	var s0 := BeginnerGuide.evaluate_state(model.state)
	_check(bool(s0.visible) and int(s0.completed) == 0 and int(s0.total) == 5, "fresh save shows 0/5 beginner guide")
	_check(String(s0.current_step.id) == "expedition", "first step is expedition")

	# Premature claim rejected
	var early_claim: Dictionary = model.execute("beginner_guide_claim", "")
	_check(not bool(early_claim.get("ok", true)), "cannot claim starter gift before all 5 steps are done")

	# Step 1: clear stage 1
	model.state.cleared.append("stage_001")
	var s1 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s1.completed) == 1 and String(s1.current_step.id) == "roster", "clearing stage 1 advances to roster step")

	# Step 2: level up a hero
	model.state.roster[0].level = 2
	var s2 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s2.completed) == 2 and String(s2.current_step.id) == "camp", "leveling a hero advances to camp step")

	# Step 3: upgrade camp to Lv 2
	model.state.camp = 2
	var s3 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s3.completed) == 3 and String(s3.current_step.id) == "workshop", "camp Lv 2 advances to workshop step")

	# Step 4: workshop activity
	model.state.forge.stats.smelts = 1
	var s4 := BeginnerGuide.evaluate_state(model.state)
	_check(int(s4.completed) == 4 and String(s4.current_step.id) == "social", "forge activity advances to social step")

	# Step 5: visit social/pvp
	var visit_res: Dictionary = model.execute("beginner_guide_visit", "")
	_check(bool(visit_res.get("ok", false)), "beginner_guide_visit action succeeds")
	var s5 := BeginnerGuide.evaluate_state(model.state)
	_check(bool(s5.all_done) and int(s5.completed) == 5 and bool(s5.visible), "all 5 steps done and reward ready to claim")

	# Claim reward once
	var gold_before := int(model.state.gold)
	var wood_before := int(model.state.wood)
	var claim_res: Dictionary = model.execute("beginner_guide_claim", "")
	_check(bool(claim_res.get("ok", false)), "claiming starter gift succeeds after all 5 steps")
	_check(int(model.state.gold) == gold_before + BeginnerGuide.REWARD_GOLD, "grants exact starter gold")
	_check(int(model.state.wood) == wood_before + BeginnerGuide.REWARD_WOOD, "grants exact starter wood")
	var after_claim := BeginnerGuide.evaluate_state(model.state)
	_check(bool(after_claim.reward_claimed) and not bool(after_claim.visible), "guide hides after claiming starter gift")

	# Double claim rejected
	var second_claim: Dictionary = model.execute("beginner_guide_claim", "")
	_check(not bool(second_claim.get("ok", true)), "cannot claim starter gift twice")


func _test_veteran_auto_hide() -> void:
	var model := GameModel.new()
	for i in range(1, 6):
		model.state.cleared.append("stage_%03d" % i)
	var summary := BeginnerGuide.evaluate_state(model.state)
	_check(not bool(summary.visible), "veteran saves with >= 5 cleared stages auto-hide beginner guide")


func _test_dismiss_and_save_roundtrip() -> void:
	var model := GameModel.new()
	var dismiss_res: Dictionary = model.execute("beginner_guide_dismiss", "")
	_check(bool(dismiss_res.get("ok", false)), "beginner_guide_dismiss succeeds")
	_check(not bool(BeginnerGuide.evaluate_state(model.state).visible), "dismissed guide stays hidden")

	var path := "user://beginner-guide-test-%d.json" % Time.get_ticks_usec()
	var store := SaveStore.new(path)
	var ok := store.write(model.export_state()) == OK
	var reloaded := SaveStore.new(path).read()
	_check(ok and not reloaded.is_empty(), "save with beginner guide flags writes and reloads cleanly")
	_check(bool(reloaded.get("camp_hub", {}).get("guide_dismissed", false)), "guide_dismissed persists across save/load")
	for suffix in ["", ".bak", ".tmp", ".damaged"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _parity(model: RefCounted, step: int, expected: bool, label: String) -> void:
	var summary := BeginnerGuide.evaluate_state(model.state)
	_check(summary.steps[step].done == expected, label)
	_check(BeginnerGuide.evaluate_snapshot(model.snapshot()) == summary, label + " snapshot parity")


func _test_class_progression() -> void:
	const Classes = preload("res://scripts/models/roster/five_class_model.gd")
	var model := Classes.new()
	var state: Dictionary = model.state
	_parity(model, 3, false, "empty smelt job is not workshop activity")
	_check(not BeginnerGuide.evaluate_snapshot({"forge":{"smelt_job":{}},"inventory":{"items":{"loot":1}}}).steps[3].done, "loot alone is not a purchase")
	state.gold = 50000
	state.materials.iron = 500
	var uid := Classes.Rules.add_individual(state, "rogue")
	model.sync_profiles()
	var request := uid + "@weapon@0"
	_check(model.availability("five_craft", request).ok, "craft quote")
	_parity(model, 3, false, "craft quote does not count")
	var crafted := model.execute("five_craft", request)
	_check(crafted.ok, "real craft")
	_parity(model, 3, true, "successful craft counts")
	if not crafted.ok: return
	_check(model.execute("five_wear", uid + "@weapon@" + str(crafted.uid)).ok, "equip individual")
	_parity(model, 1, false, "wear without enhancement")
	var enhance_req := uid + "@weapon@" + str(crafted.uid)
	_check(not model.execute("five_enhance", uid + "@weapon").ok, "enhancement without uid rejected")
	_check(not model.execute("five_enhance", enhance_req).ok, "enhancement below gate rejected")
	_parity(model, 1, false, "rejected action grants no progress")
	var level := int(Classes.Rules.book.enhance.levels[0])
	Classes.Rules.add_xp(model.member_by_id(uid), state.five_class.members[uid], Classes.Rules.total_xp(level), 1)
	model.sync_profiles()
	_check(model.execute("five_enhance", enhance_req).ok, "enhance individual at legal level")
	_parity(model, 1, true, "enhanced individual")
	# Formal roster step checks enhanced items in five_class.inventory (equipped or unequipped), not old member slots.
	var inv_only_state := {"five_class": {"inventory": {str(crafted.uid): {"enhance": 1}}}}
	_check(BeginnerGuide.evaluate_state(inv_only_state).steps[1].done, "equipped or bagged enhanced item satisfies state path")
	_check(BeginnerGuide.evaluate_snapshot(inv_only_state).steps[1].done, "enhanced item in inventory satisfies snapshot path")
	var old_slot_only := {"five_class": {"members": {uid: {"enhance": {"weapon": 4}}}}}
	_check(not BeginnerGuide.evaluate_state(old_slot_only).steps[1].done, "legacy member slot enhance alone does not satisfy state path")
	_check(not BeginnerGuide.evaluate_snapshot(old_slot_only).steps[1].done, "legacy member slot enhance alone does not satisfy snapshot path")
	var old_snap_member := {"members": {uid: {"member": {"level": 1, "gear": 0, "five": {"enhance": {"weapon": 4}}}}}}
	_check(not BeginnerGuide.evaluate_snapshot(old_snap_member).steps[1].done, "snapshot member.five.enhance alone does not satisfy roster step")
	# Unequipping an enhanced item into inventory keeps roster progression satisfied on both paths.
	var bagged_model := Classes.new()
	var bagged_uid := Classes.Rules.add_individual(bagged_model.state, "rogue")
	bagged_model.state.five_class.inventory["bag_enh"] = {"slot": "weapon", "job": "rogue", "q": 0, "style": 0, "enhance": 1, "paid_gold": 0, "paid_material": 0}
	_check(BeginnerGuide.evaluate_state(bagged_model.state).steps[1].done, "unequipped enhanced item in bag satisfies state path")
	_check(BeginnerGuide.evaluate_snapshot({"five_class": {"inventory": bagged_model.state.five_class.inventory}}).steps[1].done, "unequipped enhanced item in bag satisfies snapshot path")
	bagged_model.state.five_class.members[bagged_uid].enhance = {"weapon":4,"armor":0,"trinket":0}
	bagged_model.state.five_class.inventory.erase("bag_enh")
	_check(not BeginnerGuide.evaluate_state(bagged_model.state).steps[1].done, "removing enhanced item and leaving legacy member slot keeps step incomplete")
	var raw := model.export_state()
	var restored := SaveStore.validate(JSON.parse_string(JSON.stringify(raw)))
	_check(not restored.is_empty() and restored.camp_hub.guide_workshop_done, "workshop completion survives save")
	raw.camp_hub.erase("guide_workshop_done")
	var older := SaveStore.validate(raw)
	_check(not older.is_empty() and not older.camp_hub.guide_workshop_done, "old save defaults missing flag")
	raw.camp_hub.guide_workshop_done = 1
	_check(SaveStore.validate(raw).is_empty(), "reject invalid guide flag")
	var next := Classes.new()
	_parity(next, 1, false, "no stale roster step")
	next.grant_team_xp(0, 85)
	next.sync_profiles()
	_parity(next, 1, true, "automatic level up")
	next.state.materials.iron = 24
	_check(next.execute("five_exchange", "iron@dust").ok, "enqueue exchange")
	_parity(next, 3, false, "queued conversion is not a delivery")
	next.tick(Classes.Rules.exchange_seconds(1) + 1.0)
	_parity(next, 3, true, "conversion delivered")
	var shop := Classes.new()
	_parity(shop, 3, false, "fresh shop")
	shop.state.shop.stats.bought_total = 1
	_parity(shop, 3, true, "shop purchase invalidates cached guide")
	shop.state.cleared.append(Classes.Rules.Data.stage_id(0, 1))
	_parity(shop, 0, true, "first clear invalidates cached guide")
	shop.state.cleared.append(Classes.Rules.Data.stage_id(0, 2))
	_parity(shop, 1, true, "second clear fallback")
	shop.state.camp = 2
	shop.state.five_class.buildings.fire = 2
	_parity(shop, 2, true, "camp upgrade")
	_check(shop.execute("beginner_guide_visit", "").ok, "visit social")
	_parity(shop, 4, true, "social visit")
	_check(shop.execute("beginner_guide_claim", "").ok, "class model claims gift")
	_check(not shop.execute("beginner_guide_claim", "").ok, "class model cannot reclaim")
