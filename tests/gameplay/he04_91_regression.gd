extends SceneTree
## He04 9.1 independent regression test for cleanup targets and retained features.
## Default mode asserts post-cleanup expectations (expected to fail on baseline HEAD 52d814d2a).
## Pass `-- --baseline` to verify the baseline still exposes the deprecated behaviors cleanly.

const Model = preload("res://scripts/models/game_model.gd")
const FiveModel = preload("res://scripts/models/roster/five_class_model.gd")
const FiveRules = preload("res://scripts/models/roster/five_class_rules.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const Feast = preload("res://scripts/models/expedition/expedition_feast.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const V2Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const V2Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")

var _baseline_mode := false
var _checks := 0
var _cleanup_failures: Array[String] = []
var _retained_failures: Array[String] = []
var _notes: Array[String] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--baseline":
			_baseline_mode = true
	print("HE04_91_START mode=%s" % ("baseline" if _baseline_mode else "post_cleanup"))
	_run_forge_scenarios()
	_run_expedition_and_supplies_scenarios()
	_run_five_class_tent_and_oil_scenarios()
	_run_priest_healing_positive_control()
	_finish()


func _check_retained(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_retained_failures.append(label)
		push_error("[RETAINED_FAIL] " + label)


func _check_cleanup(actually_removed: bool, label: String, baseline_detail: String) -> void:
	_checks += 1
	if _baseline_mode:
		# In baseline mode, we verify the deprecated behavior is genuinely present (not removed yet).
		if actually_removed:
			_cleanup_failures.append(label + " (unexpectedly absent on baseline)")
			push_error("[BASELINE_DRIFT] " + label)
		else:
			_notes.append("BASELINE_EXPOSED: %s -> %s" % [label, baseline_detail])
	else:
		if not actually_removed:
			_cleanup_failures.append(label + " :: " + baseline_detail)
			print("[EXPECTED_CLEANUP_GAP] %s :: %s" % [label, baseline_detail])


func _run_forge_scenarios() -> void:
	var model := Model.new()
	model.state.camp = 3
	model.state.gold = 5000
	model.state.wood = 200
	for mat_id: String in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mat_id] = 200

	# Deprecated: inscriptions
	var gold_before := int(model.state.gold)
	var craft_res := model.execute("forge_craft_inscription", "ironwall")
	_check_cleanup(
		not bool(craft_res.get("ok", false)) and int(model.state.gold) == gold_before,
		"forge: forge_craft_inscription must be rejected without charging",
		"ok=%s gold_delta=%d" % [str(craft_res.get("ok", false)), int(model.state.gold) - gold_before]
	)

	# Deprecated: three forge doctrines (tempering / engraving / provisions)
	for did: String in ["tempering", "engraving", "provisions"]:
		var g0 := int(model.state.gold)
		var r := model.execute("forge_research", did)
		_check_cleanup(
			not bool(r.get("ok", false)) and int(model.state.gold) == g0,
			"forge: doctrine '%s' research must be rejected without charging" % did,
			"ok=%s gold_delta=%d" % [str(r.get("ok", false)), int(model.state.gold) - g0]
		)

	# Deprecated: forge oils
	var g_oil := int(model.state.gold)
	var brew_res := model.execute("forge_brew_oil", "whetstone")
	var apply_res := model.execute("forge_apply_oil", "whetstone@0")
	_check_cleanup(
		not bool(brew_res.get("ok", false)) and not bool(apply_res.get("ok", false)) and int(model.state.gold) == g_oil,
		"forge: brew/apply forge oil must be rejected without charging",
		"brew_ok=%s apply_ok=%s gold_delta=%d" % [str(brew_res.get("ok", false)), str(apply_res.get("ok", false)), int(model.state.gold) - g_oil]
	)

	# Retained positive control 1: smelting + cancel refund
	var smelt_model := Model.new()
	smelt_model.state.camp = 1
	smelt_model.state.gold = 500
	smelt_model.state.wood = 40
	smelt_model.state.materials["iron"] = 0
	var smelt_res := smelt_model.execute("forge_smelt", "wood@iron@2")
	_check_retained(bool(smelt_res.get("ok", false)), "retained: forge_smelt starts a smelt job")
	smelt_model.tick(12.0)
	_check_retained(smelt_model.material_amount("iron") == 1, "retained: forge_smelt outputs 1 iron after 12s")
	var cancel_res := smelt_model.execute("forge_cancel_smelt", "")
	_check_retained(bool(cancel_res.get("ok", false)) and int(smelt_model.state.wood) == 36, "retained: forge_cancel_smelt refunds remaining wood")

	# Retained positive control 2: personal gear enhancement on legacy GameModel
	var gear_model := Model.new()
	gear_model.state.gold = 5000
	for mat_id: String in ["iron", "hide", "dust", "ash", "amber"]:
		gear_model.state.materials[mat_id] = 200
	if not gear_model.state.roster.is_empty():
		var member_id := String(gear_model.state.roster[0].id)
		var gear_before := int(gear_model.state.roster[0].get("gear", 0))
		var gear_res := gear_model.execute("forge", member_id)
		var gear_after := int(gear_model.state.roster[0].get("gear", 0))
		_check_retained(bool(gear_res.get("ok", false)) and gear_after == gear_before + 1, "retained: personal gear enhancement ('forge') increments gear")
	else:
		_check_retained(false, "retained: default roster should not be empty for personal gear check")


func _run_expedition_and_supplies_scenarios() -> void:
	var model := Model.new()
	var stage_id := Expedition.stage_id_at(0)
	BagShop.add_item(model.state, Supplies.MEDKIT, 1)

	# Deprecated: field_medkit preparation via bag_use
	var medkit_res := model.execute("bag_use", Supplies.MEDKIT + "@0:" + stage_id)
	var prep_snap := Supplies.preparation_snapshot(model, 0, stage_id)
	_check_cleanup(
		not bool(medkit_res.get("ok", false)) and not bool(prep_snap.get("medkit", false)),
		"expedition: field_medkit preparation must be rejected",
		"ok=%s prepared=%s" % [str(medkit_res.get("ok", false)), str(prep_snap.get("medkit", false))]
	)

	# Verify actual runtime behavior on current V2 core: medkit is NOT wired in V2Sim.
	var v2_model := FiveModel.new()
	BagShop.add_item(v2_model.state, Supplies.MEDKIT, 1)
	v2_model.execute("bag_use", Supplies.MEDKIT + "@0:" + stage_id)
	var provider := Provider.new(v2_model)
	provider.request_stage(stage_id)
	provider.request_start()
	_check_retained(provider.run._play != null, "diagnostic: default expedition core is V2 when testing medkit")
	_notes.append("DIAG_V2_MEDKIT: V2 core ignores supply_options; drain_revives=%d" % provider.run.drain_revives().size())
	provider.abort_run()

	# Deprecated: temporary power charm (drum_wins / fortune_wins / edict_wins / temper_ready)
	var charm_model := Model.new()
	BagShop.add_item(charm_model.state, "war_drum_order", 1)
	var drum_res := charm_model.execute("bag_use", "war_drum_order")
	var drum_after := int(charm_model.state.inventory.charms.get("drum_wins", 0))
	_check_cleanup(
		not bool(drum_res.get("ok", false)) and drum_after == 0,
		"supplies: war_drum_order (temporary combat power) must be rejected",
		"ok=%s drum_wins=%d" % [str(drum_res.get("ok", false)), drum_after]
	)

	# Retained positive control 3: non-combat hanami_bento feast (no combat stat mutation)
	var feast_model := Model.new()
	var festival_day := _find_festival_day(feast_model)
	if festival_day > 0:
		feast_model.state.game_seconds = float(festival_day - 1) * float(Model.CAMP_DAY_SECONDS) + 1.0
		var ctx := feast_model._camp_hub_context()
		var occ_id := String(ctx.get("occasion_id", ""))
		BagShop.add_item(feast_model.state, Supplies.BENTO, 1)
		var mods_before := feast_model.combat_mods_for(String(feast_model.state.roster[0].id), 0)
		var bento_res := feast_model.execute("bag_use", Supplies.BENTO + "@0:" + stage_id)
		var mods_after := feast_model.combat_mods_for(String(feast_model.state.roster[0].id), 0)
		var feast_out := Feast.settle(feast_model, 0, stage_id)
		_check_retained(bool(bento_res.get("ok", false)), "retained: hanami_bento prepares on festival day")
		_check_retained(mods_before == mods_after, "retained: hanami_bento does not modify combat stats")
		_check_retained(bool(feast_out.get("ok", false)) and String(feast_out.get("occasion_id", "")) == occ_id, "retained: Feast.settle triggers non-combat feast on victory")
	else:
		_check_retained(false, "retained: expected at least one festival day within first 400 camp days")

	# Retained positive control 4: merchant_order_tag still works on shared supplies path
	var order_model := Model.new()
	BagShop.add_item(order_model.state, Supplies.ORDER, 1)
	var order_res := order_model.execute("bag_use", Supplies.ORDER + "@gifts")
	_check_retained(bool(order_res.get("ok", false)) and String(Supplies.order_for(order_model.state).get("category", "")) == "gifts", "retained: merchant_order_tag reserves gifts shelf")


func _run_five_class_tent_and_oil_scenarios() -> void:
	var model := FiveModel.new()
	model.state.camp = 5
	model.state.gold = 50000
	model.state.wood = 50000
	model.state.five_class.buildings.fire = 5
	model.state.five_class.buildings.tent = 0
	model.state.five_class.oil = 0

	# Deprecated: five-class tent upgrade
	var w_tent := int(model.state.wood)
	var tent_res := model.execute("five_build", "tent")
	var tent_lv := int(model.state.five_class.buildings.get("tent", 0))
	_check_cleanup(
		not bool(tent_res.get("ok", false)) and tent_lv == 0 and int(model.state.wood) == w_tent,
		"five_class: five_build 'tent' must be rejected without charging",
		"ok=%s tent_lv=%d wood_delta=%d" % [str(tent_res.get("ok", false)), tent_lv, int(model.state.wood) - w_tent]
	)

	# Deprecated: five-class oil purchase and apply
	var g_oil := int(model.state.gold)
	var oil_buy := model.execute("five_oil", "gold")
	var oil_stock := int(model.state.five_class.get("oil", 0))
	var oil_apply := model.execute("five_apply", "0") if oil_stock > 0 else {"ok": false}
	_check_cleanup(
		not bool(oil_buy.get("ok", false)) and not bool(oil_apply.get("ok", false)) and int(model.state.gold) == g_oil,
		"five_class: five_oil / five_apply must be rejected without charging",
		"buy_ok=%s oil_stock=%d apply_ok=%s gold_delta=%d" % [str(oil_buy.get("ok", false)), oil_stock, str(oil_apply.get("ok", false)), int(model.state.gold) - g_oil]
	)

	# Check V2Setup unit stats do not expose active tent/oil buffs post-cleanup
	var state := FiveRules.fresh()
	state.five_class.buildings.tent = 2
	var m := FiveRules.member("mage", 1)
	m.five = FiveRules.profile(m, state.five_class)
	var setup := V2Setup.build(0, ["mage"], [m], 1, {"mage": Vector2i.ZERO}, state.slots, {"mage": {"five_oil": true}})
	if bool(setup.get("ok", false)):
		var unit_stats: Dictionary = setup.placements[0].stats
		var has_tent := int(unit_stats.get("tent_level", 0)) > 0
		var has_oil := bool(unit_stats.get("oil", false))
		_check_cleanup(
			not has_tent and not has_oil,
			"v2_setup: unit stats must not inject tent_level > 0 or oil == true",
			"tent_level=%d oil=%s" % [int(unit_stats.get("tent_level", 0)), str(has_oil)]
		)
	else:
		_retained_failures.append("diagnostic: V2Setup.build failed unexpectedly: " + str(setup.get("errors", [])))


func _run_priest_healing_positive_control() -> void:
	var state := FiveRules.fresh()
	var party := ["knight", "cleric"]
	var roster := []
	for id: String in party:
		var m := FiveRules.member(id, 1)
		m.five = FiveRules.profile(m, state.five_class)
		roster.append(m)
	var map := Expedition.map_of(0)
	var cells := Expedition.resolve_placements(map, party, roster, state.slots)
	var setup := V2Setup.build(0, party, roster, 7, cells, state.slots, {})
	_check_retained(bool(setup.get("ok", false)), "retained: V2Setup builds knight + priest formation")
	if not bool(setup.get("ok", false)):
		return
	var sim := V2Sim.new()
	var errors := sim.start_wave(setup, 0)
	_check_retained(errors.is_empty(), "retained: V2Sim starts wave for priest healing check")
	if not errors.is_empty():
		return
	var knight_unit: Dictionary = {}
	for u: Dictionary in sim._units:
		if u.id == setup.placements[0].id:
			knight_unit = u
			break
	_check_retained(not knight_unit.is_empty(), "retained: knight unit present in V2Sim")
	if knight_unit.is_empty():
		return
	var damaged_hp := maxf(1.0, float(knight_unit.max_hp) * 0.5)
	knight_unit["hp"] = damaged_hp
	var healed := false
	for _i in 180:
		sim.step()
		if float(knight_unit.hp) > damaged_hp + 0.01:
			healed = true
			break
	_check_retained(healed, "retained: priest heals injured knight during V2Sim combat (no tent/medkit needed)")


func _find_festival_day(model: RefCounted) -> int:
	for day in range(1, 400):
		model.state.game_seconds = float(day - 1) * float(Model.CAMP_DAY_SECONDS) + 1.0
		var ctx: Dictionary = model._camp_hub_context()
		if String(ctx.get("occasion_kind", "")) == "festival" and not String(ctx.get("occasion_id", "")).is_empty():
			return day
	return -1


func _finish() -> void:
	for note: String in _notes:
		print(note)
	print("HE04_91_SUMMARY mode=%s checks=%d cleanup_failures=%d retained_failures=%d" % [
		"baseline" if _baseline_mode else "post_cleanup",
		_checks,
		_cleanup_failures.size(),
		_retained_failures.size(),
	])
	if _cleanup_failures.is_empty() and _retained_failures.is_empty():
		print("HE04_91_COMPLETE status=PASS")
		quit(0)
	else:
		print("HE04_91_COMPLETE status=FAIL")
		quit(1)
