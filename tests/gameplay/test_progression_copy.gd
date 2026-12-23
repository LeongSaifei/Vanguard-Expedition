extends SceneTree
const Converter = preload("res://scripts/services/save_migrations/progression_copy.gd")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	var official: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/v17.json"))
	var legacy := Converter.plan(official, {"knight": "knight", "knight3": "knight"})
	check(legacy.ok, str(legacy.get("reason")) + str(legacy.get("uid")))
	if legacy.ok:
		check(legacy.report.source_version == 17 and legacy.state.party_b.is_empty()
			and legacy.state.squad_presets[1].party == [legacy.report.legacy_slots.cleric],
			"legacy conversion keeps original report version and remaps the reserve preset")
	var retired: Dictionary = official.duplicate(true)
	retired.materials["retired"] = 1000
	var rejected := Converter.plan(retired, {"knight": "knight", "knight3": "knight"})
	check(rejected.get("reason") == "unresolved_material" and rejected.uid == "retired", "reject unknown nonzero materials before normalization: %s" % rejected.get("reason", ""))
	retired.materials["retired"] = 0
	check(Converter.plan(retired, {"knight": "knight", "knight3": "knight"}).ok, "empty retired balance")
	var model := Model.new()
	var raw := model.export_state()
	raw.version = 17
	var f: Dictionary = raw.five_class
	f.version = 13
	f.erase("equipment")
	var uid := Model.Rules.new_item(f, "weapon", 1, 1, "rogue")
	f.inventory[uid].merge({"enhance": 4, "paid_gold": 3600, "paid_material": 384}, true)
	f.members.rogue.items.weapon = uid
	var gift := Model.Rules.new_item(f, "trinket", 0, 0, "")
	f.inventory[gift].merge({"enhance": 0, "paid_gold": 0, "paid_material": 0, "gift": true}, true)
	var original := raw.duplicate(true)
	var result := Converter.plan(raw)
	check(result.ok, str(result.get("reason")))
	if result.ok:
		var target: Dictionary = result.state
		var tf: Dictionary = target.five_class
		check(tf.version == 15, "copy migrates to independent skill pools")
		var cost := Converter.Gear.standard_cost("weapon", 2, 4)
		check(tf.inventory[uid].q == 2 and tf.members.rogue.items.weapon == uid, "identity, slot and colour")
		check(target.gold == raw.gold + maxi(0, 3600 - cost.gold), "gold delta")
		check(target.materials.iron == raw.materials.iron + maxi(0, 384 - cost.material), "iron delta")
		check(not result.report.equipment.has(gift), "no free gift credit")
		check(not Converter.plan(target).ok and tf.equipment.legacy_paid.is_empty(), "no second payout")
		var old := Converter.Schema.validate(raw)
		var restored := target.duplicate(true)
		restored.five_class.equipment.legacy_paid = old.five_class.equipment.legacy_paid
		check(Converter.Schema.validate(restored).is_empty(), "receipt excludes renewed payments")
		restored = target.duplicate(true)
		restored.five_class.conversion_receipt = false
		check(Converter.Schema.validate(restored).is_empty(), "unknown conversion receipt")
		old.five_class.inventory[uid].enhance = 8
		var later := Converter.plan(old)
		check(later.ok and later.report.credited == result.report.credited, "use recorded enhancement")
		old.five_class.erase("legacy_equipment_origin")
		check(Converter.plan(old).reason == "missing_original_item_state", "reject missing receipt")
		var full := raw.duplicate(true)
		full.gold = Converter.Resources.MAX_SAVED_BALANCE
		full.materials.iron = full.gold
		check(not Converter.plan(full).ok, "overflow blocks entire plan")
	check(raw == original, "immutable input")
	var old_slots := raw.duplicate(true)
	old_slots.five_class.version = 12
	for member: Dictionary in old_slots.five_class.members.values():
		member.enhance = {"weapon": 1, "armor": 0, "trinket": 0}
	for item: Dictionary in old_slots.five_class.inventory.values():
		for field: String in ["enhance", "paid_gold", "paid_material"]:
			item.erase(field)
	var slots := Converter.plan(old_slots)
	check(slots.ok and slots.report.slot_refund.gold > 0 and slots.report.credited.gold == 0, "slot rebate once")
	var pending := raw.duplicate(true)
	var hero: Dictionary = pending.five_class.members.rogue
	for key: String in ["base_class_id", "template_id", "branch_id", "has_specialized", "free_respec_used", "career_revision", "talent_ranks"]:
		hero.erase(key)
	check(Converter.plan(pending).get("reason") == "pending_class", "ambiguous legacy class")
	var mapped := Converter.plan(pending, {"rogue": "rogue"})
	check(mapped.ok and not mapped.state.five_class.members.rogue.free_respec_used, "confirmed mapping preserves free respec")
	pending.pending_offline = {"hours": 2}
	check(Converter.plan(pending).reason == "unsettled_offline", "reject unresolved offline claim")
	var broken := raw.duplicate(true)
	broken.five_class.inventory[uid].paid_gold = -1
	check(not Converter.plan(broken).ok, "bad payment")
	var base := "user://copy-%s" % Time.get_unix_time_from_system()
	var source := base + ".json"
	check(Converter._store(source, JSON.stringify(raw).to_utf8_buffer()), "write synthetic source")
	var digest := FileAccess.get_sha256(source)
	var outcome := Converter.write_verified_copy(source, base)
	check(outcome.ok, str(outcome.get("reason")))
	check(digest == FileAccess.get_sha256(source) and digest == FileAccess.get_sha256(base + "/original.bak"), "exact backup")
	check(not Converter.write_verified_copy(source, base).ok, "never replace destination")
	check(not Converter.write_verified_copy(source, base + "-bad", {"unknown": "mage"}).ok and not FileAccess.file_exists(base + "-bad/converted.json"), "reject without publishing")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
