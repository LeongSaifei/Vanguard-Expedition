extends RefCounted
## 锻造坊核心玩法、战斗映射、双队油膏消耗、源藏折扣、成就与 SaveStore v12 迁移测试。

const Data = preload("res://scripts/models/game_data.gd")
const CampResources = preload("res://scripts/models/camp/camp_resources.gd")
const Model = preload("res://scripts/models/game_model.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")


func run(_tree: SceneTree, check: Callable) -> void:
	_test_r9_rates(check)
	_test_unlocks_and_smelt(check)
	_test_bulk_smelt(check)
	_test_append(check)
	_test_smelt_timing_and_cancel(check)
	_test_temper_payment(check)
	_test_inscriptions_and_combat_mapping(check)
	_test_doctrines_and_genzo_discount(check)
	_test_oils_and_expedition_consumption(check)
	_test_spouse_decree_and_override_combat(check)
	_test_achievements_and_save_v12(check)
	_test_he01_contract_and_power_parity(check)


func _test_r9_rates(check: Callable) -> void:
	const Shop = preload("res://scripts/models/workshop/bag_shop.gd")
	var s := {"five_class":{}, "forge":ForgeWorkshop.default_state()}
	var values := {}
	for mat: String in ForgeWorkshop.SMELT_MATERIALS:
		values[mat] = Shop.highest_material_sale(mat, true)
		check.call(values[mat] >= Shop.highest_material_sale(mat), "forge: covers direct sale " + mat)
	for level in range(6):
		s.forge.doctrines.smelting = level
		for a: String in values:
			for b: String in values:
				if a == b: continue
				var rate := ForgeWorkshop.pair_rate(s, a, b)
				check.call(rate.unit_in * values[a] >= rate.unit_out * values[b],
					"forge: no value creation %s -> %s at %d" % [a,b,level])
	var row := {"kind":"material","target_id":"dust","qty":4,"base_price":84}
	check.call(Shop.offer_unit_price(s,row,30) > 12 * Shop.highest_material_sale("iron"), "forge: dust resale floor")
	s.forge.smelt_job = {"from":"iron","target":"dust","cost_in":2,"paid":1,"unit":1,"left":1}
	check.call(ForgeWorkshop.smelt_quote(s,"iron","dust").busy, "forge: no legacy rate extension")
	s.forge.smelt_job.cost_in = 12
	check.call(not ForgeWorkshop.smelt_quote(s,"iron","dust").busy, "forge: matching extension")


func _test_unlocks_and_smelt(check: Callable) -> void:
	var model := Model.new()
	model.state.gold = 500
	model.state.wood = 40
	model.state.materials["iron"] = 10

	# He01: 仅保留熔炉转料与 smelting 技艺；刀铭、三项废弃技艺、四种共用战备油全部拒止
	check.call(model.availability("forge_smelt", "wood@iron@1").ok, "forge: smelter is available at camp Lv.1")
	check.call(not model.availability("forge_craft_inscription", "ironwall").ok, "forge: inscriptions are retired")
	check.call(not model.availability("forge_research", "tempering").ok, "forge: tempering doctrine is retired")
	check.call(not model.availability("forge_research", "engraving").ok, "forge: engraving doctrine is retired")
	check.call(not model.availability("forge_research", "provisions").ok, "forge: provisions doctrine is retired")
	check.call(not model.availability("forge_brew_oil", "whetstone").ok, "forge: basic battle oil is retired")
	check.call(not model.availability("forge_brew_oil", "windbalm").ok, "forge: advanced battle oil is retired")

	# 秘银严禁参与熔炉转料
	check.call(not model.availability("forge_smelt", "wood@metals@1").ok, "forge: smelter forbids transmuting into mithril")
	check.call(not model.availability("forge_smelt", "metals@iron@1").ok, "forge: smelter forbids transmuting from mithril")

	# 木材 → 尚未招募职业的专属料（如 dust），4:1 + 10 金币
	var dust_before := model.material_amount("dust")
	var wood_before := int(model.state.wood)
	var gold_before := int(model.state.gold)
	var res := model.execute("forge_smelt", "wood@dust@2")
	check.call(model.material_amount("dust") == dust_before and not model.execute("forge_smelt","wood@iron@1").ok, "forge bulk: busy and no instant payout")
	model.tick(12)
	check.call(model.material_amount("dust") == dust_before + 1, "forge bulk: sequential output")
	model.tick(12)
	check.call(res.ok, "forge: smelter converts wood into unrecruited specialty material")
	check.call(int(model.state.wood) == wood_before - 8 and model.material_amount("dust") == dust_before + 2,
		"forge: Lv.0 wood->specialty ratio is 4:1")
	check.call(int(model.state.gold) == gold_before - 20, "forge: smelter charges base 10 gold per batch")

	# 专属料 → 专属料 2:1
	var iron_before := model.material_amount("iron")
	var hide_before := model.material_amount("hide")
	var res2 := model.execute("forge_smelt", "iron@hide@2")
	model.tick(24)
	check.call(res2.ok and model.material_amount("iron") == iron_before - 4 and model.material_amount("hide") == hide_before + 2,
		"forge: Lv.0 specialty->specialty ratio is 2:1")


func _test_append(check: Callable) -> void:
	var m := Model.new()
	m.state.gold = 100
	m.state.wood = 100
	m.state.materials.iron = 0
	m.execute("forge_smelt", "wood@iron@2")
	m.tick(18)
	check.call(not m.execute("forge_smelt","hide@iron@1").ok and not m.execute("forge_smelt","wood@hide@1").ok, "append: reject other recipes")
	check.call(m.execute("forge_smelt","wood@iron@2").ok and m.state.forge.smelt_job.left == 3 and m.state.forge.smelt_job.progress == 0.5, "append: preserve progress")
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(m.export_state())))
	check.call(saved.get("forge",{}).get("smelt_job",{}).get("left",0) == 3, "append: save")
	check.call(not m.execute("forge_smelt","wood@iron@99").ok and m.state.gold == 60 and m.state.wood == 84, "append: reject short payment")
	m.tick(6)
	m.execute("forge_cancel_smelt","")
	check.call(m.state.gold == 80 and m.state.wood == 92 and m.material_amount("iron") == 2, "append: refund only unprocessed items")

func _test_bulk_smelt(check: Callable) -> void:
	var model := Model.new()
	model.state.npc_bonds.entries[ForgeWorkshop.GENZO_NPC_ID] = {"met": true, "bond": 140}
	var discount := ForgeWorkshop.genzo_discount(model.state)
	var ratio := ForgeWorkshop.smelt_ratio("wood_to_spec")
	var quote_three := ForgeWorkshop.smelt_quote(model.state, "wood", "iron", 3)
	var limit := ForgeWorkshop.max_smelt_batches(ratio, discount, 400, int(quote_three.gold), 0)
	check.call(limit == 3 and int(quote_three.gold) < int(ForgeWorkshop.smelt_quote(model.state, "wood", "iron", 1).gold) * 3,
		"forge bulk: max uses the rounded total with the actual discount")
	check.call(ForgeWorkshop.max_smelt_batches(ratio, discount, 0, 100, 0) == 0,
		"forge bulk: max is zero when no input is available")

	var count := 1_000_000
	var quote := ForgeWorkshop.smelt_quote(model.state, "wood", "iron", count)
	model.state.wood = int(quote.input)
	model.state.gold = int(quote.gold)
	model.state.materials["iron"] = 0
	var result := model.execute("forge_smelt", "wood@iron@%d" % count)
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check.call(saved.get("forge", {}).has("smelt_job"), "forge bulk: persists active batch")
	check.call(String(saved.get("forge", {}).get("smelt_job", {}).get("from", "")) == "wood"
		and int(saved.get("forge", {}).get("smelt_job", {}).get("paid", 0)) == count,
		"forge bulk: persisted smelt job keeps its prepaid refund fields")
	preload("res://scripts/models/workshop/forge_operations.gd").advance_smelt(model, count * 12.0)
	check.call(result.ok and int(model.state.wood) == 0 and int(model.state.gold) == 0
		and model.material_amount("iron") == int(quote.output),
		"forge bulk: the 1m batch spends and credits the full quote")
	check.call(ForgeWorkshop.max_smelt_batches(ratio, discount, 12_000_000, 40_000_000, 0) == 3_000_000,
		"forge bulk: max can exceed the largest fixed option")

	model.state.wood = 12
	model.state.gold = 100
	model.state.materials["iron"] = CampResources.MAX_SAVED_BALANCE - 1
	check.call(ForgeWorkshop.max_smelt_batches(ratio, discount, 12, 100, model.material_amount("iron")) == 1,
		"forge bulk: max stops at the output inventory limit")
	check.call(not model.execute("forge_smelt", "wood@iron@2").ok and int(model.state.wood) == 12
		and int(model.state.gold) == 100,
		"forge bulk: an oversized output is rejected before spending")
	var last := model.execute("forge_smelt", "wood@iron@1")
	model.tick(12)
	check.call(last.ok and model.material_amount("iron") == CampResources.MAX_SAVED_BALANCE,
		"forge bulk: exact remaining capacity can be filled")


func _test_smelt_timing_and_cancel(check: Callable) -> void:
	# 每个目标物品占用一份基准时长：Lv.0 铁→木一份产 2 木，应占用两倍时间。
	var capped := preload("res://scripts/models/roster/five_class_model.gd").new()
	capped.state.forge.doctrines.smelting = 5
	capped.state.wood = 500
	capped.state.gold = 5000
	capped.state.five_class.clock.day = floori(capped.progression_time() / 86400.0)
	capped.state.five_class.clock.seconds = 36000
	capped.execute("forge_smelt", "wood@dust@2")
	capped.tick(1.0)
	check.call(capped.progress().smelt_progress == 0.5, "full forge speed even after daily income cap")
	capped.tick(1.0)
	check.call(capped.progress().smelt_left == 3, "one output after two seconds online")
	capped.state.last_seen = int(capped.progression_time())
	capped.apply_offline(capped.state.last_seen + 4)
	check.call(capped.progress().smelt_left == 1, "two more outputs after four seconds offline")
	var multi := Model.new()
	for level in range(ForgeWorkshop.MAX_DOCTRINE_LEVEL + 1):
		multi.state.forge.doctrines.smelting = level
		check.call(ForgeWorkshop.batch_seconds(multi.state) == 12 - 2 * level, "smelt duration level %d" % level)
	multi.state.forge.doctrines.smelting = 4
	multi.state.wood = 500
	multi.state.gold = 5000
	multi.state.materials.iron = 0
	var ops = preload("res://scripts/models/workshop/forge_operations.gd")
	check.call(multi.execute("forge_smelt", "wood@iron@100").ok and multi.progress().smelt_left == 200, "5:2 starts 200 cycles")
	ops.advance_smelt(multi, 6.0)
	check.call(multi.material_amount("iron") == 1 and multi.progress().smelt_left == 199 and multi.progress().smelt_progress == 0.5, "5:2 credits each item")
	var restored := SaveStore.validate(JSON.parse_string(JSON.stringify(multi.export_state())))
	check.call(restored.get("forge", {}).get("smelt_job", {}).get("delivered", 0) == 1, "5:2 saves partial delivery")
	multi.state.wood = 5
	check.call(multi.execute("forge_smelt","wood@iron@1").ok and multi.progress().smelt_left == 201, "5:2 appends two cycles")
	multi.execute("forge_cancel_smelt", "")
	check.call(multi.state.wood == 502 and multi.material_amount("iron") == 1, "5:2 refund rounds down after odd output")
	multi.state.wood = 500
	multi.state.materials.iron = 0
	multi.execute("forge_smelt", "wood@iron@100")
	var sequential := true
	for i in 200:
		ops.advance_smelt(multi, 4.0)
		sequential = sequential and multi.material_amount("iron") == i + 1 and multi.progress().get("smelt_left", 0) == 199 - i
	check.call(sequential and not multi.state.forge.has("smelt_job") and multi.state.wood == 0, "5:2 all 200 deliveries over 800 seconds")
	var timed := Model.new()
	timed.state.gold = 200
	timed.state.wood = 0
	timed.state.materials["iron"] = 3
	var quote := ForgeWorkshop.smelt_quote(timed.state, "iron", "wood", 1)
	check.call(int(quote.unit_in) == 1 and int(quote.unit_out) == 2, "forge timing: Lv.0 iron->wood yields 2 wood per batch")
	var started := timed.execute("forge_smelt", "iron@wood@1")
	timed.tick(12)
	check.call(started and int(timed.state.wood) == 1 and timed.material_amount("iron") == 2,
		"forge timing: first output arrives after one interval")
	timed.tick(12)
	check.call(int(timed.state.wood) == 2 and timed.snapshot().forge.smelt_job.is_empty(),
		"forge timing: the 2-output batch delivers after two base batches")

	# 终止未完成的转料：已交付的不动，剩余未完成份数按份退回原料与金币。
	var cancelling := Model.new()
	cancelling.state.gold = 500
	cancelling.state.wood = 40
	cancelling.state.materials["iron"] = 0
	var single := ForgeWorkshop.smelt_quote(cancelling.state, "wood", "iron", 1)
	var bulk := cancelling.execute("forge_smelt", "wood@iron@3")
	cancelling.tick(12)
	check.call(bulk and cancelling.material_amount("iron") == 1 and int(cancelling.snapshot().forge.smelt_job.left) == 2,
		"forge cancel: one batch completes before cancelling")
	var wood_before := int(cancelling.state.wood)
	var gold_before := int(cancelling.state.gold)
	var cancelled := cancelling.execute("forge_cancel_smelt", "")
	check.call(cancelled.ok and cancelling.material_amount("iron") == 1,
		"forge cancel: unfinished batches are cancelable without touching delivered output")
	check.call(int(cancelling.state.wood) == wood_before + int(single.input) * 2
		and int(cancelling.state.gold) == gold_before + int(single.gold) * 2,
		"forge cancel: refunds remaining input and gold")
	check.call(cancelling.snapshot().forge.smelt_job.is_empty() and not cancelling.availability("forge_cancel_smelt", "").ok,
		"forge cancel: job clears and a second cancel is rejected")

	var partial := Model.new()
	partial.state.gold = 100
	partial.state.wood = 12
	var full := ForgeWorkshop.smelt_quote(partial.state, "wood", "iron", 3)
	partial.execute("forge_smelt", "wood@iron@3")
	partial.tick(5)
	var partial_wood := int(partial.state.wood)
	var partial_gold := int(partial.state.gold)
	check.call(partial.execute("forge_cancel_smelt", "").ok
		and int(partial.state.wood) == partial_wood + int(full.input)
		and int(partial.state.gold) == partial_gold + int(full.gold),
		"forge cancel: a partially refined batch refunds its whole prepaid quote")


func _test_temper_payment(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 8
	model.state.gold = 20000
	model.state.wood = 500
	for mat in model.state.materials:
		model.state.materials[mat] = 500
	model.state.inventory.charms.temper_ready = 2
	check.call(not model.forge_craft_inscription("ironwall") and model.state.inventory.charms.temper_ready == 2 and int(model.state.gold) == 20000,
		"forge: retired inscription craft rejects without spending gold or temper charges")
	check.call(not model.forge_upgrade_inscription(1) and model.state.inventory.charms.temper_ready == 2 and int(model.state.gold) == 20000,
		"forge: retired inscription upgrade rejects without spending gold or temper charges")


func _test_inscriptions_and_combat_mapping(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 8
	model.state.gold = 20000
	model.state.wood = 500
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 500

	var knight := model.member_by_id("knight")
	var ranger := model.member_by_id("ranger")
	var base_knight_def := StatMapper.definition("knight", knight, model.combat_mods_for("knight"))
	var base_ranger_def := StatMapper.definition("ranger", ranger, model.combat_mods_for("ranger"))

	check.call(not model.execute("forge_craft_inscription", "ironwall").ok, "forge: retired craft_inscription rejects")
	check.call(not model.execute("forge_equip_inscription", "1@knight").ok, "forge: retired equip_inscription rejects")
	check.call(not model.execute("forge_unequip_inscription", "1").ok, "forge: retired unequip_inscription rejects")
	check.call(not model.execute("forge_upgrade_inscription", "1").ok, "forge: retired upgrade_inscription rejects")
	check.call(not model.execute("forge_salvage_inscription", "1").ok, "forge: retired salvage_inscription rejects")
	check.call(int(model.state.gold) == 20000 and model.snapshot().forge.rack.is_empty(),
		"forge: retired inscription actions spend zero gold and keep rack empty")

	# Legacy saved inscriptions must not alter combat stats
	model.state.forge.inscriptions = [
		{"uid": 1, "kind": "ironwall", "tier": 3, "owner": "knight"},
		{"uid": 2, "kind": "farshot", "tier": 3, "owner": "ranger"},
	]
	var after_knight_def := StatMapper.definition("knight", knight, model.combat_mods_for("knight"))
	var after_ranger_def := StatMapper.definition("ranger", ranger, model.combat_mods_for("ranger"))
	check.call(is_equal_approx(float(after_knight_def.hp), float(base_knight_def.hp))
		and is_equal_approx(float(after_ranger_def.range), float(base_ranger_def.range)),
		"forge: legacy inscriptions never grant combat bonuses")


func _test_doctrines_and_genzo_discount(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 8
	model.state.gold = 30000
	model.state.wood = 800
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 800

	# 铁匠源藏情谊折扣：Lv.0 (0%) vs Lv.5 (-20%) on smelting doctrine
	var base_cost := int(ForgeWorkshop.doctrine_cost(model.state, "smelting", 0).gold)
	model.state.npc_bonds.entries[ForgeWorkshop.GENZO_NPC_ID] = {"met": true, "bond": 300, "talks": 1, "gifts": 1, "stories": 1}
	var disc_cost := int(ForgeWorkshop.doctrine_cost(model.state, "smelting", 0).gold)
	check.call(ForgeWorkshop.genzo_bond_level(model.state) == 5 and disc_cost < base_cost,
		"forge: blacksmith Genzo bond Lv.5 grants workshop gold discount")

	# 废弃技艺不可研究，且不折扣个人装备强化
	var knight := model.member_by_id("knight")
	knight.gear = 5
	var gear_gold_0 := ForgeWorkshop.gear_gold_cost_for(model.state, knight)
	check.call(not model.execute("forge_research", "tempering").ok, "forge: tempering doctrine cannot be researched")
	check.call(not model.execute("forge_research", "engraving").ok, "forge: engraving doctrine cannot be researched")
	check.call(not model.execute("forge_research", "provisions").ok, "forge: provisions doctrine cannot be researched")
	check.call(ForgeWorkshop.gear_gold_cost_for(model.state, knight) == gear_gold_0,
		"forge: personal gear gold cost unchanged without tempering doctrine")
	check.call(ForgeWorkshop.oil_charges_per_bottle(model.state) == 0,
		"forge: retired provisions doctrine yields 0 oil charges per bottle")

	var offer: Dictionary = model.snapshot().members.knight.actions.forge
	var gold_before := int(model.state.gold)
	var material := Data.forge_material(knight)
	var material_before := model.material_amount(material)
	check.call(offer.ok and model.execute("forge", "knight") == offer,
		"gear: the residence preview and upgrade action return the same quote")
	check.call(model.state.gold == gold_before - int(offer.gold_cost)
		and model.material_amount(material) == material_before - int(offer.cost),
		"gear: the upgrade debits the gold and class material shown in the residence")

	# 保留「熔炉提纯」Lv.2 → 专属料互转优化为 3 换 2，且离线专属料提速
	check.call(model.execute("forge_research", "smelting").ok and model.execute("forge_research", "smelting").ok,
		"forge: researches smelting doctrine to Lv.2")
	var quote := ForgeWorkshop.smelt_quote(model.state, "iron", "hide", 1)
	check.call(int(quote.unit_in) == 3 and int(quote.unit_out) == 2,
		"forge: smelting Lv.2 improves specialty->specialty ratio to 3:2")
	check.call(ForgeWorkshop.specialty_material_mult(model.state) > 1.15,
		"forge: smelting Lv.2 boosts camp specialty material production")


func _test_oils_and_expedition_consumption(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 4
	model.state.gold = 5000
	model.state.wood = 200
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 200

	check.call(not model.execute("forge_brew_oil", "whetstone").ok, "forge: brew_oil rejected")
	check.call(not model.execute("forge_apply_oil", "whetstone@0").ok, "forge: apply_oil rejected")
	check.call(not model.execute("forge_brew_and_apply_oil", "ironwax@1").ok, "forge: brew_and_apply_oil rejected")
	check.call(int(model.state.gold) == 5000, "forge: retired oil actions spend zero gold")
	model.state.forge.team_oils = [{"id": "whetstone", "charges": 3}, {"id": "ironwax", "charges": 3}]
	check.call(String(ForgeWorkshop.team_oil_state(model.state, 0).id) == ""
		and int(ForgeWorkshop.team_oil_state(model.state, 0).charges) == 0,
		"forge: legacy team_oils return safe empty state")
	check.call(model.consume_team_oil(0).is_empty(),
		"forge: consume_team_oil is a safe no-op bridge")
	var d0 := float(StatMapper.definition("knight", model.member_by_id("knight"), model.combat_mods_for("knight", 0)).damage)
	var d1 := float(StatMapper.definition("knight", model.member_by_id("knight"), model.combat_mods_for("knight", 1)).damage)
	check.call(is_equal_approx(d0, d1), "forge: legacy team_oils do not modify combat damage")


func _test_spouse_decree_and_override_combat(check: Callable) -> void:
	# Issue #38: Craft/Grace spouse bonuses & Martial decree must apply through real combat stats.
	var model := Model.new()
	var knight: Dictionary = model.member_by_id("knight")
	var base_mods := model.combat_mods_for("knight", 0)
	var base_precise := Data.stats_precise(knight, base_mods)
	var base_def := StatMapper.definition("knight", knight, base_mods)

	model.state.camp_hub["decree"] = "martial"
	var martial_mods := model.combat_mods_for("knight", 0)
	var martial_precise := Data.stats_precise(knight, martial_mods)
	var martial_def := StatMapper.definition("knight", knight, martial_mods)
	check.call(float(martial_precise.atk) > float(base_precise.atk) * 1.039
		and float(martial_precise.def) > float(base_precise.def) * 1.039
		and float(martial_def.damage) > float(base_def.damage) * 1.039
		and float(martial_def.hp) > float(base_def.hp) * 1.039,
		"forge #38: martial decree increases real atk/def and StatMapper damage/hp by +4%")

	model.state.camp_hub["decree"] = "harvest"
	model.state.npc_bonds["spouse_id"] = "blacksmith_genzo"
	var craft_mods := model.combat_mods_for("knight", 0)
	var craft_precise := Data.stats_precise(knight, craft_mods)
	var craft_def := StatMapper.definition("knight", knight, craft_mods)
	check.call(float(craft_precise.atk) > float(base_precise.atk) * 1.059
		and float(craft_precise.def) > float(base_precise.def) * 1.059
		and float(craft_def.damage) > float(base_def.damage) * 1.059
		and float(craft_def.hp) > float(base_def.hp) * 1.059,
		"forge #38: craft spouse increases real atk/def and StatMapper damage/hp by +6%")

	model.state.npc_bonds["spouse_id"] = "shrine_kaede"
	var grace_mods := model.combat_mods_for("knight", 0)
	var grace_precise := Data.stats_precise(knight, grace_mods)
	var grace_def := StatMapper.definition("knight", knight, grace_mods)
	check.call(float(grace_precise.hp) > float(base_precise.hp) * 1.059
		and float(grace_precise.interval) < float(base_precise.interval) * 0.96
		and float(grace_def.hp) > float(base_def.hp) * 1.059
		and float(grace_def.attack_interval) < float(base_def.attack_interval),
		"forge #38: grace spouse increases real hp by +6% and speeds up attack_interval by +5%")

	# Legacy inscriptions do not affect expedition_class overrides either.
	var ov_model := Model.new()
	ov_model.state.camp = 8
	const PALADIN := "Humans/Knight/Paladin"
	const BANNERET := "Humans/Knight/Banneret"
	const ARCHON := "Humans/Warlock/Archon"
	ov_model.state.slots["knight"] = {"archetype": "knight", "name": "誓卫", "visual": PALADIN}
	ov_model.state.slots["cleric"] = {"archetype": "cleric", "name": "执旗官", "visual": BANNERET}
	ov_model.state.roster = [
		{"id": "knight", "archetype": "knight", "level": 5, "gear": 0, "spec": "", "talent": {"hp": 1.0, "atk": 1.0, "spd": 1.0}},
		{"id": "cleric", "archetype": "cleric", "level": 5, "gear": 0, "spec": "", "talent": {"hp": 1.0, "atk": 1.0, "spd": 1.0}},
	]
	ov_model.state.forge.inscriptions = [
		{"uid": 101, "kind": "farshot", "tier": 3, "owner": "knight"},
		{"uid": 102, "kind": "ember", "tier": 3, "owner": "cleric"},
	]
	var pal_mods := ov_model.combat_mods_for("knight", -1)
	var arch_mods := ForgeWorkshop.combat_mods_for(ov_model.state, "cleric", "cleric", -1, ARCHON)
	check.call(is_equal_approx(float(pal_mods.get("range_add", 0.0)), 0.0)
		and is_equal_approx(float(arch_mods.get("aoe_radius_add", 0.0)), 0.0),
		"forge: legacy inscriptions do not alter overridden unit stats")


func _test_achievements_and_save_v12(check: Callable) -> void:
	var model := Model.new()
	model.state.camp = 8
	model.state.gold = 30000
	model.state.wood = 800
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		model.state.materials[mk] = 800

	model.execute("forge_smelt", "wood@iron@1")
	for _i in 5:
		model.execute("forge_research", "smelting")

	check.call(model.state.achievements.has("forge_smelt_first"), "forge achievement: forge_smelt_first unlocks")
	check.call(model.state.achievements.has("forge_doctrine_5"), "forge achievement: forge_doctrine_5 unlocks")

	# Legacy forge save data still validates cleanly via SaveStore
	var exported := model.export_state()
	exported.forge.inscriptions = [{"uid": 1, "kind": "ironwall", "tier": 1, "owner": "knight"}]
	var validated := SaveStore.validate(exported)
	check.call(not validated.is_empty() and int(validated.version) == SaveStore.CURRENT_VERSION and (validated.forge.inscriptions as Array).size() == 1,
		"save v12: valid forge state round-trips cleanly")

	# 篡改拦截：同一成员装配两枚刀铭必须拒绝
	var bad_dup := exported.duplicate(true)
	bad_dup.forge.inscriptions.append({"uid": 999, "kind": "vow", "tier": 1, "owner": "knight"})
	check.call(SaveStore.validate(bad_dup).is_empty(), "save v12: rejects duplicate inscription owner")

	# 篡改拦截：非法研造键或越界阶数必须拒绝
	var bad_tier := exported.duplicate(true)
	bad_tier.forge.inscriptions[0].tier = 9
	check.call(SaveStore.validate(bad_tier).is_empty(), "save v12: rejects out-of-range inscription tier")

	# v11 旧档平滑迁移到 v12
	var v11 := Data.starting_state()
	v11.version = 11
	v11.erase("forge")
	var migrated := SaveStore.validate(v11)
	check.call(not migrated.is_empty() and int(migrated.version) == SaveStore.CURRENT_VERSION and migrated.has("forge"),
		"save v12: v11 save migrates seamlessly with default forge block")


func _test_he01_contract_and_power_parity(check: Callable) -> void:
	const ForgeContract = preload("res://scripts/contracts/forge_contract.gd")
	var model := Model.new()
	model.state.camp = 10
	model.state.forge.next_uid = 2
	model.state.forge.inscriptions = [{"uid": 1, "kind": "ironwall", "tier": 3, "owner": "knight"}]
	model.state.forge.doctrines = {"tempering": 5, "smelting": 0, "engraving": 5, "provisions": 5}
	model.state.forge.oils = {"whetstone": 3, "ironwax": 2, "windbalm": 1, "vermilion": 1}
	model.state.forge.team_oils = [{"id": "whetstone", "charges": 5}, {"id": "vermilion", "charges": 5}]

	var baseline := Model.new()
	baseline.state.camp = 10
	var knight := model.member_by_id("knight")
	var b_knight := baseline.member_by_id("knight")
	var mods := ForgeWorkshop.combat_mods_for(model.state, "knight", "knight", 0)
	check.call(
		StatMapper.power("knight", knight, mods) == StatMapper.power("knight", b_knight, ForgeWorkshop.combat_mods_for(baseline.state, "knight", "knight", 0)),
		"he01: legacy inscription/doctrine/oil inventory adds zero power"
	)
	check.call(ForgeWorkshop.doctrine_total(model.state) == 0,
		"he01: doctrine_total ignores retired doctrines")
	check.call(ForgeWorkshop.equipped_inscription_count(model.state) == 0
		and ForgeWorkshop.member_inscription_snapshot(model.state, "knight", "knight").is_empty(),
		"he01: inscription queries return empty for legacy data")
	check.call(ForgeWorkshop.engraving_power_mult(model.state) == 1.0
		and ForgeWorkshop.salvage_rate(model.state) == 0.0
		and ForgeWorkshop.provisions_power_mult(model.state) == 1.0,
		"he01: retired doctrine multiplier helpers return neutral values")

	var snap := ForgeWorkshop.snapshot(model)
	var errs := ForgeContract.validate_snapshot(snap)
	check.call(errs.is_empty(), "he01: ForgeContract.validate_snapshot passes: " + ", ".join(errs))
	check.call((snap.rack as Array).is_empty() and (snap.recipes as Array).is_empty() and (snap.oils as Array).is_empty(),
		"he01: snapshot omits retired rack, recipes, and oils")
	check.call((snap.doctrines as Array).size() == 1 and String(snap.doctrines[0].id) == "smelting",
		"he01: snapshot doctrines contains only smelting")
	check.call(ForgeContract.VALID_STATIONS == ["smelt", "doctrines"],
		"he01: ForgeContract.VALID_STATIONS contains only smelt and doctrines")
	check.call(not bool(snap.unlocks.inscriptions) and not bool(snap.unlocks.oils),
		"he01: snapshot unlocks disable inscriptions and oils")
