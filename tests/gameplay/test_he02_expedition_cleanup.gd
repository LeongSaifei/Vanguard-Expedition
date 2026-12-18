extends SceneTree
## He02 专项回归：验证 9.1 远征侧切断急救包 field_medkit 与共用药油/五职业油传递、扣次、掉落与快照引用。

const Model = preload("res://scripts/models/game_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const Drops = preload("res://scripts/models/expedition/expedition_drops.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks := 0
var failures := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)


func _initialize() -> void:
	_run()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run() -> void:
	_test_medkit_removed()
	_test_drops_block_medkit()
	_test_oils_cut_from_expedition()
	_test_legacy_save_migration()
	_test_retained_bento_and_dual_team()


func _test_medkit_removed() -> void:
	var model := Model.new()
	var stage_id := Expedition.stage_id_at(0)
	check(BagShop.item_def(Supplies.MEDKIT).is_empty(), "he02: field_medkit removed from BagShop.ITEMS")
	check(not Supplies.SUPPLY_IDS.has(Supplies.MEDKIT), "he02: field_medkit removed from Supplies.SUPPLY_IDS")
	check(BagShop.add_item(model.state, Supplies.MEDKIT, 3) == 0, "he02: field_medkit cannot be added")
	model.state.inventory.items[Supplies.MEDKIT] = 2
	var use_res: Dictionary = model.execute("bag_use", Supplies.MEDKIT + "@0:" + stage_id)
	check(not bool(use_res.get("ok", true)) and int(model.state.inventory.items.get(Supplies.MEDKIT, 0)) == 2,
		"he02: old bag_use entry rejects field_medkit without deducting stock")
	var gate_res: Dictionary = Supplies.gate(model, Supplies.MEDKIT, "0:" + stage_id)
	var apply_res: Dictionary = Supplies.apply(model, Supplies.MEDKIT, "0:" + stage_id)
	check(not String(gate_res.get("reason", "")).is_empty() and not bool(apply_res.get("ok", true)),
		"he02: Supplies gate/apply reject field_medkit")
	check(Supplies.medkit_options(model.state, 0, stage_id).is_empty()
		and Supplies.consume_medkit(model.state, 0, stage_id, [{"unit_id": "p0", "wave": 0}]).is_empty(),
		"he02: medkit_options and consume_medkit are no-ops")
	var snap := Supplies.preparation_snapshot(model, 0, stage_id)
	check(not snap.has("medkit") and not (snap.owned as Dictionary).has(Supplies.MEDKIT),
		"he02: preparation_snapshot omits medkit fields")


func _test_drops_block_medkit() -> void:
	var errors := Drops.validate()
	check(errors.is_empty(), "he02: Drops.validate() passes while filtering removed drop IDs")
	var leaked := false
	for stage_index in range(Expedition.total_stages()):
		for entry: Dictionary in Drops.entries_for_stage(stage_index, false):
			if String(entry.get("item_id", "")) == Supplies.MEDKIT:
				leaked = true
	check(not leaked, "he02: entries_for_stage never exposes field_medkit")
	var model := Model.new()
	model.state.camp = 10
	for win in range(128):
		model.state.wins = win
		var rolled := Drops.roll(model.state, 9, false)
		if rolled.items.has(Supplies.MEDKIT):
			leaked = true
	check(not leaked, "he02: Drops.roll never drops field_medkit")


func _test_oils_cut_from_expedition() -> void:
	var model := Model.new()
	model.state.camp = 10
	model.state.gold = 99999
	for mk: String in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 50
	model.state.forge.oils["whetstone"] = 2
	model.execute("forge_apply_oil", "whetstone@0")
	var charges_before := int(ForgeWorkshop.team_oil_state(model.state, 0).get("charges", 0))
	var provider := Provider.new(model, 0)
	provider.request_stage(Expedition.stage_id_at(0))
	var mods := provider._team_combat_modifiers(model.party_of(0))
	var has_five_oil := false
	for hid in mods:
		if (mods[hid] as Dictionary).has("five_oil"):
			has_five_oil = true
	check(not has_five_oil, "he02: _team_combat_modifiers strips five_oil on expedition side")
	var reports: Array = []
	provider.battle_changed.connect(func(s: Dictionary) -> void: reports.append(s))
	provider._settle({"result": "victory", "elapsed": 12.0, "wave": 0, "waves": 1})
	var charges_after := int(ForgeWorkshop.team_oil_state(model.state, 0).get("charges", 0))
	check(charges_after == charges_before, "he02: expedition victory does not consume common oil charges")
	var final_snap: Dictionary = reports[-1] if not reports.is_empty() else {}
	var settlement: Dictionary = final_snap.get("settlement", {})
	check(not final_snap.has("active_oil") and not settlement.has("oil_used") and not settlement.has("oil_drop"),
		"he02: battle snapshot and settlement omit active_oil, oil_used and oil_drop")


func _test_legacy_save_migration() -> void:
	var model := Model.new()
	var stage_id := Expedition.stage_id_at(0)
	var raw := model.export_state()
	raw.inventory.items[Supplies.MEDKIT] = 3
	raw.inventory.discovered.append(Supplies.MEDKIT)
	raw.inventory.locked_items.append(Supplies.MEDKIT)
	raw.inventory.unseen.append(Supplies.MEDKIT)
	raw.inventory.expedition_prep[0] = {"stage": stage_id, "medkit": true, "bento": ""}
	var migrated := SaveStore.validate(raw)
	check(not migrated.is_empty()
		and not migrated.inventory.items.has(Supplies.MEDKIT)
		and not migrated.inventory.expedition_prep[0].has("medkit"),
		"he02: legacy save with medkit validates and drops legacy fields")


func _test_retained_bento_and_dual_team() -> void:
	var model := Model.new()
	model.state.game_seconds = 14.0 * 1200.0 + 400.0
	var stage_id := Expedition.stage_id_at(0)
	BagShop.add_item(model.state, Supplies.BENTO, 2)
	check(bool(model.execute("bag_use", Supplies.BENTO + "@0:" + stage_id).ok),
		"he02: hanami_bento can still be prepared for Team A during festival")
	check(bool(model.execute("bag_toggle_lock", Supplies.BENTO).ok)
		and BagShop.is_item_locked(model.state, Supplies.BENTO),
		"he02: bag item lock still works")
	var prov_a := Provider.new(model, 0)
	var prov_b := Provider.new(model, 1)
	prov_a.peers = [prov_b]
	prov_b.peers = [prov_a]
	prov_a.request_stage(stage_id)
	prov_b.request_stage(Expedition.stage_id_at(1))
	check(prov_a.stage_index == 0 and prov_b.stage_index == 1,
		"he02: dual teams maintain independent stage selection")
	prov_a._settle({"result": "defeat", "defeat_reason": "wipe", "elapsed": 8.0, "wave": 0, "waves": 1})
	check(BagShop.item_qty(model.state, Supplies.BENTO) == 2,
		"he02: defeat does not consume hanami_bento")
	prov_a._settle({"result": "victory", "elapsed": 10.0, "wave": 0, "waves": 1})
	check(BagShop.item_qty(model.state, Supplies.BENTO) == 1
		and int(model.state.camp_hub.get("feast_seq", 0)) == 1,
		"he02: festival victory settles hanami_bento feast cleanly")
	prov_a.peers.clear()
	prov_b.peers.clear()
