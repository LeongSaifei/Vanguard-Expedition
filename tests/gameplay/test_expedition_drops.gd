extends RefCounted
## 远征战利品配置、确定性、实际入账与物品流转回归。

const Drops = preload("res://scripts/models/expedition/expedition_drops.gd")
const DropData = preload("res://data/expedition/drops.json")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Model = preload("res://scripts/models/game_model.gd")
const ItemIcons = preload("res://scripts/views/shared/icons/item_icons.gd")
const CodexItemCatalog = preload("res://scripts/models/codex/codex_item_catalog.gd")


func run(check: Callable) -> void:
	_test_registration(check)
	_test_repeat_value(check)
	_test_active_budget(check)
	_test_quantity_and_rarity(check)
	_test_regional_pool(check)
	_test_stage_coverage(check)
	_test_determinism(check)
	_test_multi_drop_independence(check)
	_test_settlement(check)
	_test_gates_and_invalid_stages(check)
	_test_item_flow(check)


func _test_active_budget(check: Callable) -> void:
	var state := {"seed": 42, "wins": 0, "camp": 10}
	var full := Drops.roll(state, 4, true)
	check.call(full == Drops.roll(state, 4, true, 0.0), "first clear ignores duration")
	var raw := {"items": {}, "rows": []}
	for kind in ["trace", "treasure", "relic"]:
		Drops._add(raw, {"kind":kind,"item_id":kind,"enemy_visual":"test"}, 2)
	var count := 0
	for i in 1000:
		state.wins = i
		var half := Drops._budget(raw, state, 4, 48.0)
		if half.items.has("trace"): count += 1
	check.call(count > 430 and count < 570, "half budget retains half of ordinary stacks")
	var empty := Drops._budget(raw, state, 4, 0.0)
	check.call(empty.items == {"relic":2,"treasure":2} and empty.rows.size() == 2, "trophies retained")
	check.call(Drops.roll(state, 4, false, 600.0) == Drops.roll(state, 4, false), "repeat cap")
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	model.state.seed = 42
	var first := model.five_victory(0, 5, 0, false, 1.0)
	check.call(first.drop_items.has("souvenir_fungal_hat"), "first boss trophy")
	for i in 10:
		var reward := model.five_victory(0, 5, 0, false, 0.0)
		for id: String in reward.drop_items:
			check.call(id.begins_with("relic_") or id.begins_with("treasure_"), "zero-time repeat budget")


func _test_repeat_value(check: Callable) -> void:
	const Rewards = preload("res://scripts/models/expedition/expedition_rewards.gd")
	var kept := 0
	for win in 4096:
		if Rewards.keep_duplicate({"seed":321,"wins":win}, 9, 5, "ancient_mirror"): kept += 1
	check.call(kept > 400 and kept < 624, "duplicate curio retention near one eighth")
	# Expected gold from the drop table alone, with all pools open and no sale bonus.
	var high := 0.0
	var low := INF
	var peak := 0
	for stage in Expedition.total_stages():
		var entries := Drops.entries_for_stage(stage, false)
		var weights := {}
		for e in entries:
			if e.has("weight"): weights[e.kind] = int(weights.get(e.kind, 0)) + int(e.weight)
		var income := 0.0
		for e in entries:
			var chance := float(e.chance_bp) / 10000.0
			if e.has("weight"): chance *= float(e.weight) / int(weights[e.kind])
			var unit := Model.Data.price(int(BagShop.item_def(e.item_id).sell_base))
			income += chance * (int(e.qty_min) + int(e.qty_max)) * 0.5 * unit
		low = minf(low, income)
		if income > high:
			high = income
			peak = stage + 1
	print("ECON: repeat drop table %.2f to %.2f, peak stage %d" % [low, high, peak])
	check.call(low > 0 and high < 150, "repeat loot expected value stays below half the first stage clear bonus")

func _test_registration(check: Callable) -> void:
	var errors: Array[String] = Drops.validate()
	check.call(errors.is_empty(), "expedition drops: complete configuration passes validation (%s)" % [", ".join(errors)])
	var normal: Dictionary = DropData.data.get("normal_enemies", {})
	var bosses: Dictionary = DropData.data.get("bosses", {})
	var item_ids := {}
	var registered := normal.size() == 40 and bosses.size() == 10
	for visual: String in normal:
		for kind: String in ["exclusive", "trace", "relic"]:
			var item_id := String(normal[visual].get(kind, {}).get("item_id", ""))
			registered = registered and not item_ids.has(item_id) and _is_spoil(item_id)
			item_ids[item_id] = true
	for visual: String in bosses:
		for kind: String in ["souvenir", "rumor", "treasure"]:
			var item_id := String(bosses[visual].get(kind, {}).get("item_id", ""))
			registered = registered and not item_ids.has(item_id) and _is_spoil(item_id)
			item_ids[item_id] = true
	for region_row: Dictionary in DropData.data.get("regional", {}).get("regions", []):
		for spec: Dictionary in region_row.get("entries", []):
			var item_id := String(spec.get("item_id", ""))
			registered = registered and not item_ids.has(item_id) and _is_spoil(item_id)
			item_ids[item_id] = true
	var spoil_count := 0
	var icons_ok := true
	for item: Dictionary in BagShop.ITEMS:
		if String(item.get("category", "")) != "spoils":
			continue
		spoil_count += 1
		icons_ok = icons_ok and item_ids.has(String(item.id)) and ItemIcons.has_icon("items/" + String(item.id))
		icons_ok = icons_ok and int(item.get("sell_base", 0)) > 0 and not bool(item.get("staple", true))
	check.call(registered and item_ids.size() == 180 and spoil_count == 180,
		"expedition drops: 120 normal, 30 boss and 30 regional drops have unique registered IDs")
	check.call(icons_ok, "expedition drops: all 180 spoils have icons, positive sale prices and no shop shelf listing")


func _test_quantity_and_rarity(check: Callable) -> void:
	var rules_ok := true
	for visual: String in DropData.data.normal_enemies:
		var enemy: Dictionary = DropData.data.normal_enemies[visual]
		var trace: Dictionary = enemy.trace
		var relic: Dictionary = enemy.relic
		rules_ok = rules_ok and int(trace.qty_min) == 1 and int(trace.qty_max) == 3
		rules_ok = rules_ok and int(relic.chance_bp) == 100
		var anchor := BagShop.item_def(String(enemy.exclusive.item_id))
		var trace_item := BagShop.item_def(String(trace.item_id))
		var expected_price := 1
		rules_ok = rules_ok and int(anchor.sell_base) <= 24
		rules_ok = rules_ok and int(trace_item.sell_base) == expected_price
		rules_ok = rules_ok and int(trace_item.buy_base) == ceili(expected_price * 2.5)
	for visual: String in DropData.data.bosses:
		var treasure: Dictionary = DropData.data.bosses[visual].treasure
		rules_ok = rules_ok and int(treasure.first_clear_chance_bp) == 100
		rules_ok = rules_ok and int(treasure.repeat_chance_bp) == 100
	check.call(rules_ok,
		"expedition drops: trace stacks contain 1–3, relics remain at 1 percent and common prices are capped")
	var model := Model.new()
	model.state.seed = 7321
	var saw_bulk := false
	var quantities_ok := true
	for win in range(256):
		model.state.wins = win
		var result: Dictionary = Drops.roll(model.state, 0, false)
		for row: Dictionary in result.rows:
			if String(row.get("kind", "")) != "trace":
				continue
			saw_bulk = true
			quantities_ok = quantities_ok and int(row.get("qty", 0)) >= 1 and int(row.get("qty", 0)) <= 3
	check.call(saw_bulk and quantities_ok,
		"expedition drops: actual trace rolls credit stacks between 1 and 3")


func _test_regional_pool(check: Callable) -> void:
	var regional: Dictionary = DropData.data.get("regional", {})
	var rows: Array = regional.get("regions", [])
	var expected_weights := [7500, 2000, 500]
	var expected_min := [2, 1, 1]
	var expected_max := [5, 2, 1]
	var expected_price := [0.30, 0.90, 3.00]
	var minimum_price := [2, 8, 20]
	var tiers := ["material", "craft", "keepsake"]
	var region_items: Array = []
	var config_ok := int(regional.get("any_drop_chance_bp", 0)) == 2000 and rows.size() == 10
	var prices_ok := true
	var visuals: Array = DropData.data.normal_enemies.keys()
	for region_row: Dictionary in rows:
		var region := int(region_row.get("region", -1))
		var specs: Array = region_row.get("entries", [])
		config_ok = config_ok and region >= 0 and region < 10 and specs.size() == 3
		var ids := {}
		var average := 0.0
		for offset in range(4):
			var visual := String(visuals[region * 4 + offset])
			var anchor := BagShop.item_def(String(DropData.data.normal_enemies[visual].exclusive.item_id))
			average += float(anchor.sell_base) / 4.0
		for tier_index in specs.size():
			var spec: Dictionary = specs[tier_index]
			var item_id := String(spec.get("item_id", ""))
			ids[item_id] = tiers[tier_index]
			config_ok = config_ok and String(spec.get("tier", "")) == tiers[tier_index]
			config_ok = config_ok and int(spec.get("weight", 0)) == expected_weights[tier_index]
			config_ok = config_ok and int(spec.get("qty_min", 0)) == expected_min[tier_index]
			config_ok = config_ok and int(spec.get("qty_max", 0)) == expected_max[tier_index]
			var item := BagShop.item_def(item_id)
			var price := maxi(int(minimum_price[tier_index]), roundi(average * float(expected_price[tier_index])))
			prices_ok = prices_ok and int(item.sell_base) == price and int(item.buy_base) == maxi(7, ceili(price * 2.5))
		region_items.append(ids)
	check.call(config_ok and prices_ok,
		"expedition drops: ten regional pools use 7500/2000/500 weights, tier quantities and anchored prices")

	var potential_ok := true
	for stage_index in range(Expedition.total_stages()):
		var region := Expedition.region_of(stage_index)
		var found: Array[Dictionary] = []
		for entry: Dictionary in Drops.entries_for_stage(stage_index, false):
			if String(entry.get("kind", "")) != "regional":
				continue
			found.append(entry)
			potential_ok = potential_ok and int(entry.get("spawn_index", 0)) == -2
			potential_ok = potential_ok and String(entry.get("enemy_visual", "missing")).is_empty()
			potential_ok = potential_ok and int(entry.region) == region and region_items[region % 10].has(String(entry.get("item_id", "")))
		potential_ok = potential_ok and found.size() == 3
	check.call(potential_ok,
		"expedition drops: every stage exposes only its own three regional entries outside spawn coverage")

	var model := Model.new()
	model.state.seed = 7321
	var seen := {}
	var rolls_ok := true
	var other_region_ok := true
	var credited_ok := false
	for win in range(4096):
		model.state.wins = win
		var result: Dictionary = Drops.roll(model.state, 0, false)
		rolls_ok = rolls_ok and result == Drops.roll(model.state, 0, false)
		var regional_rows := 0
		for row: Dictionary in result.rows:
			if String(row.get("kind", "")) != "regional":
				continue
			regional_rows += 1
			var item_id := String(row.get("item_id", ""))
			var tier := String(region_items[0].get(item_id, ""))
			var tier_index := tiers.find(tier)
			rolls_ok = rolls_ok and tier_index >= 0 and int(row.get("spawn_index", 0)) == -2
			if tier_index >= 0:
				seen[tier] = true
				rolls_ok = rolls_ok and int(row.qty) >= expected_min[tier_index] and int(row.qty) <= expected_max[tier_index]
			if not credited_ok:
				var credited_model := Model.new()
				credited_model.state.seed = 7321
				credited_model.state.wins = win
				var receipt: Dictionary = credited_model.grant_expedition_reward(100, 50, 0, 0, 1)
				credited_ok = int(receipt.get("drop_items", {}).get(item_id, 0)) == int(row.qty) \
					and BagShop.item_qty(credited_model.state, item_id) == int(row.qty)
		rolls_ok = rolls_ok and regional_rows <= 1
		if win < 128:
			var other: Dictionary = Drops.roll(model.state, 5, false)
			for row: Dictionary in other.rows:
				if String(row.get("kind", "")) == "regional":
					other_region_ok = other_region_ok and region_items[1].has(String(row.get("item_id", "")))
	check.call(rolls_ok and other_region_ok and seen.size() == 3,
		"expedition drops: regional victory rolls are deterministic, region-filtered and credit at most one item")
	check.call(credited_ok,
		"expedition drops: an actual regional roll enters the receipt and inventory with the same quantity")


func _test_stage_coverage(check: Callable) -> void:
	var coverage_ok := true
	for stage_index in range(Expedition.total_stages()):
		var monsters: Array = Expedition.stage_monsters(stage_index)
		var actual := {}
		for entry: Dictionary in Drops.entries_for_stage(stage_index, false):
			var kind := String(entry.get("kind", ""))
			if kind in ["common", "boss_usables", "regional"]:
				continue
			var spawn_index := int(entry.get("spawn_index", -1))
			if spawn_index < 0 or spawn_index >= monsters.size():
				coverage_ok = false
				continue
			var monster: Dictionary = monsters[spawn_index]
			if String(entry.get("enemy_visual", "")) != String(monster.get("visual", "")):
				coverage_ok = false
			var key := "%d:%s" % [spawn_index, kind]
			if actual.has(key):
				coverage_ok = false
			actual[key] = true
		if actual.size() != monsters.size() * 3:
			coverage_ok = false
	check.call(coverage_ok,
		"expedition drops: every enemy spawn has three independent entries, including repeated visuals across waves")
	var detached := Drops.entries_for_stage(0, false)
	detached.clear()
	check.call(not Drops.entries_for_stage(0, false).is_empty(),
		"expedition drops: callers cannot mutate the cached potential-drop table")


func _test_determinism(check: Callable) -> void:
	var model := Model.new()
	var state: Dictionary = model.state
	state.seed = 7321
	state.wins = 0
	var before: Dictionary = state.duplicate(true)
	var first: Dictionary = Drops.roll(state, 4, true)
	var second: Dictionary = Drops.roll(state, 4, true)
	check.call(first == second and state == before,
		"expedition drops: identical inputs reproduce identical results without modifying state")
	check.call(first.items.get("souvenir_fungal_hat", 0) == 1
		and first.items.get("rumor_mushroom_basket", 0) == 1,
		"expedition drops: first Fungal Giant clear guarantees one souvenir and one rumor")
	var signatures := {}
	var repeat_can_omit_guaranteed_items := false
	for win in range(64):
		state.wins = win
		var result: Dictionary = Drops.roll(state, 4, false)
		signatures[str(result.items)] = true
		if not result.items.has("souvenir_fungal_hat") or not result.items.has("rumor_mushroom_basket"):
			repeat_can_omit_guaranteed_items = true
	check.call(signatures.size() > 1 and repeat_can_omit_guaranteed_items,
		"expedition drops: win sequence changes rolls and repeat boss clears use repeat probabilities")


func _test_multi_drop_independence(check: Callable) -> void:
	var model := Model.new()
	var state: Dictionary = model.state
	state.seed = 7321
	var normal_multi := false
	for win in range(256):
		state.wins = win
		var result: Dictionary = Drops.roll(state, 0, false)
		var by_visual := {}
		for row: Dictionary in result.rows:
			if String(row.get("kind", "")) not in ["exclusive", "trace", "relic"]:
				continue
			var visual := String(row.get("enemy_visual", ""))
			var items: Dictionary = by_visual.get(visual, {})
			items[String(row.get("item_id", ""))] = true
			by_visual[visual] = items
		for items: Dictionary in by_visual.values():
			if items.size() >= 2:
				normal_multi = true
	var boss_multi := false
	for win in range(2048):
		state.wins = win
		var result: Dictionary = Drops.roll(state, 4, true)
		boss_multi = result.items.has("souvenir_fungal_hat") and result.items.has("rumor_mushroom_basket") \
			and result.items.has("treasure_fungal_ancestor")
		if boss_multi:
			break
	check.call(normal_multi and boss_multi,
		"expedition drops: independent rolls can credit multiple items from the same normal enemy or boss")


func _test_settlement(check: Callable) -> void:
	var model := Model.new()
	model.state.seed = 7321
	var credited: Dictionary = model.grant_expedition_reward(100, 50, 0, 0, 5)
	var drop_items: Dictionary = credited.get("drop_items", {})
	var total := 0
	for item_id: String in drop_items:
		total += int(drop_items[item_id])
	check.call(model.state.wins == 1 and drop_items.get("souvenir_fungal_hat", 0) == 1
		and drop_items.get("rumor_mushroom_basket", 0) == 1
		and BagShop.item_qty(model.state, "souvenir_fungal_hat") == 1
		and BagShop.item_qty(model.state, "rumor_mushroom_basket") == 1,
		"expedition drops: boss victory credits guaranteed items and advances the win seed once")
	check.call(int(credited.get("drop_count", -1)) == total
		and String(credited.get("drop_text", "")).contains("菌人小斗笠")
		and String(model.recent_loot).contains("菌人小斗笠")
		and model.snapshot().camp_hub.last_spoils.get("drop_items", {}) == drop_items,
		"expedition drops: receipt, message and camp delivery share the same actual item counts")

	var capped := Model.new()
	capped.state.seed = 7321
	BagShop.add_item(capped.state, "souvenir_fungal_hat", BagShop.MAX_STACK)
	var capped_receipt: Dictionary = capped.grant_expedition_reward(100, 50, 0, 0, 5)
	var capped_drops: Dictionary = capped_receipt.get("drop_items", {})
	check.call(BagShop.item_qty(capped.state, "souvenir_fungal_hat") == BagShop.MAX_STACK
		and not capped_drops.has("souvenir_fungal_hat") and capped_drops.has("rumor_mushroom_basket")
		and not String(capped_receipt.get("drop_text", "")).contains("菌人小斗笠"),
		"expedition drops: a full stack never appears as credited loot or overflows past 999")

	var provider_model := Model.new()
	provider_model.state.seed = 7321
	var provider := preload("res://scripts/models/expedition/expedition_provider.gd").new(provider_model)
	provider.stage_index = Expedition.stage_index(0, 5)
	var reports: Array = []
	provider.battle_changed.connect(func(value): reports.append(value))
	provider._settle({"result": "victory", "elapsed": 20.0, "wave": 2, "waves": 3})
	var settlement: Dictionary = reports[-1].get("settlement", {}) if not reports.is_empty() else {}
	check.call(settlement.get("drop_items", {}).get("souvenir_fungal_hat", 0) == 1
		and settlement.get("drop_items", {}).get("rumor_mushroom_basket", 0) == 1
		and int(settlement.get("drop_count", 0)) >= 2
		and String(settlement.get("drop_text", "")).contains("菌人小斗笠"),
		"expedition drops: provider settlement exposes actual drop items, count and text to the report")


func _test_gates_and_invalid_stages(check: Callable) -> void:
	var model := Model.new()
	var state: Dictionary = model.state
	state.seed = 991
	state.camp = 1
	var gated_ids := ["artisan_crate", "temper_sand", "war_drum_order", "swift_edict"]
	var leaked := false
	for win in range(128):
		state.wins = win
		var result: Dictionary = Drops.roll(state, 9, false)
		for item_id: String in gated_ids:
			if result.items.has(item_id):
				leaked = true
	state.camp = 2
	var unlocked := false
	for win in range(128):
		state.wins = win
		var result: Dictionary = Drops.roll(state, 9, false)
		if result.items.has("artisan_crate") or result.items.has("temper_sand") or result.items.has("war_drum_order"):
			unlocked = true
	check.call(not leaked and unlocked,
		"expedition drops: region and camp gates filter pools before weighted selection")
	check.call(Drops.roll(state, -1, false).items.is_empty()
		and Drops.roll(state, Expedition.total_stages(), false).items.is_empty()
		and Drops.entries_for_stage(-1, false).is_empty()
		and Drops.entries_for_stage(Expedition.total_stages(), false).is_empty(),
		"expedition drops: invalid stage indices return empty results")


func _test_item_flow(check: Callable) -> void:
	var model := Model.new()
	BagShop.add_item(model.state, "spoil_mire_gill", 3)
	var price := BagShop.item_sell_price(model.state, "spoil_mire_gill")
	var gold_before := int(model.state.gold)
	var sale: Dictionary = model.execute("shop_sell_item", "spoil_mire_gill@2")
	check.call(bool(sale.get("ok", false)) and BagShop.item_qty(model.state, "spoil_mire_gill") == 1
		and int(model.state.gold) == gold_before + price * 2,
		"expedition drops: exclusive spoils use the normal consignment sale path")
	var codex_count := 0
	for entry: Dictionary in CodexItemCatalog.CATALOG:
		if String(entry.get("kind", "")) == "item" and String(entry.get("category", "")) == "spoils":
			codex_count += 1
	check.call(codex_count == 180, "expedition drops: the item codex exposes all 180 spoils in one category")


func _is_spoil(item_id: String) -> bool:
	var item := BagShop.item_def(item_id)
	return not item.is_empty() and String(item.get("category", "")) == "spoils"
