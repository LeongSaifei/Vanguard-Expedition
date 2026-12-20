extends RefCounted
## 远征战利品：整关胜利后按实际击败的每个敌方出场单位分别建立掉落组。
## 同一单位的专属、遗留、秘藏分别判定，互不占位；实际入账统一经过 Rewards.credit()。
const DropData = preload("res://data/expedition/drops.json")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CharacterNames = preload("res://scripts/models/roster/character_names.gd")
const REGIONS_PER_ACT := Expedition.ExpeditionCatalog.REGIONS_PER_ACT
const NORMAL_KINDS: Array[String] = ["exclusive", "trace", "relic"]
const BOSS_KINDS: Array[String] = ["souvenir", "rumor", "treasure"]
const POOL_KINDS: Array[String] = ["common", "boss_usables", "regional"]
const REGIONAL_TIERS: Array[String] = ["material", "craft", "keepsake"]
const REGIONAL_WEIGHTS: Array[int] = [7500, 2000, 500]

static var _config: Dictionary = DropData.data
static var _entries_cache: Dictionary = {}


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_entries_cache.clear()


## 查询某件物品由哪些魔物或区域掉落（供图鉴器物卷与行囊来源展示）。
static func sources_for_item(item_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if item_id.is_empty():
		return out
	var normal: Dictionary = _config.get("normal_enemies", {})
	for visual: String in normal:
		var enemy: Dictionary = normal[visual]
		for kind: String in NORMAL_KINDS:
			var spec: Dictionary = enemy.get(kind, {})
			if String(spec.get("item_id", "")) == item_id:
				out.append({
					"kind": "monster",
					"visual": visual,
					"name": CharacterNames.title(visual),
					"boss": false,
					"drop_kind": kind,
				})
	var bosses: Dictionary = _config.get("bosses", {})
	for visual: String in bosses:
		var boss: Dictionary = bosses[visual]
		for kind: String in BOSS_KINDS:
			var spec: Dictionary = boss.get(kind, {})
			if String(spec.get("item_id", "")) == item_id:
				out.append({
					"kind": "monster",
					"visual": visual,
					"name": CharacterNames.title(visual),
					"boss": true,
					"drop_kind": kind,
				})
	var regional: Dictionary = _config.get("regional", {})
	for region_row: Dictionary in regional.get("regions", []):
		var reg := int(region_row.get("region", -1))
		for spec: Dictionary in region_row.get("entries", []):
			if String(spec.get("item_id", "")) == item_id:
				for index in range(reg, DataRegionCount.count(), REGIONS_PER_ACT):
					out.append({"kind": "regional", "region": index, "tier": String(spec.get("tier", ""))})
	return out


## 查询某只魔物（普通或首领）可掉落的全部战利品条目（供图鉴魔物卷展示）。
static func drops_for_monster(visual: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if visual.is_empty():
		return out
	var normal: Dictionary = _config.get("normal_enemies", {})
	if normal.has(visual):
		var enemy: Dictionary = normal[visual]
		for kind: String in NORMAL_KINDS:
			var item_id := String((enemy.get(kind, {}) as Dictionary).get("item_id", ""))
			if not item_id.is_empty():
				out.append({"item_id": item_id, "kind": kind})
	var bosses: Dictionary = _config.get("bosses", {})
	if bosses.has(visual):
		var boss: Dictionary = bosses[visual]
		for kind: String in BOSS_KINDS:
			var item_id := String((boss.get(kind, {}) as Dictionary).get("item_id", ""))
			if not item_id.is_empty():
				out.append({"item_id": item_id, "kind": kind})
	return out


## 列出整关每个击杀单位的潜在掉落。概率使用万分比；共享池每场只入池一次。
static func entries_for_stage(stage_index: int, first_clear: bool) -> Array[Dictionary]:
	var cache_key := "%d:%s" % [stage_index, str(first_clear)]
	if _entries_cache.has(cache_key):
		return (_entries_cache[cache_key] as Array).duplicate(true)
	var out: Array[Dictionary] = []
	if stage_index < 0 or stage_index >= Expedition.total_stages():
		return out
	var region := Expedition.region_of(stage_index)
	var has_boss := false
	var boss_visual := ""
	var spawn_index := 0
	for monster: Dictionary in Expedition.stage_monsters(stage_index):
		var visual := String(monster.get("visual", ""))
		if bool(monster.get("boss", false)):
			has_boss = true
			boss_visual = visual
			var boss: Dictionary = _config.get("bosses", {}).get(visual, {})
			for kind: String in BOSS_KINDS:
				var spec: Dictionary = boss.get(kind, {})
				if spec.is_empty():
					continue
				out.append(_entry(spec, visual, kind, String(monster.get("name", "")),
					int(spec.get("first_clear_chance_bp" if first_clear else "repeat_chance_bp", 0)), spawn_index))
		else:
			var normal: Dictionary = _config.get("normal_enemies", {}).get(visual, {})
			for kind: String in NORMAL_KINDS:
				var spec: Dictionary = normal.get(kind, {})
				if not spec.is_empty():
					out.append(_entry(spec, visual, kind, String(monster.get("name", "")),
						int(spec.get("chance_bp", 0)), spawn_index))
		spawn_index += 1
	for pool_kind: String in POOL_KINDS:
		if pool_kind == "boss_usables" and not has_boss:
			continue
		var pool: Dictionary = _config.get(pool_kind, {})
		var raw_entries: Array = pool.get("entries", [])
		if pool_kind == "regional":
			raw_entries = []
			for region_row: Dictionary in pool.get("regions", []):
				if int(region_row.get("region", -1)) == region % REGIONS_PER_ACT:
					raw_entries = region_row.get("entries", [])
					break
		for raw: Dictionary in raw_entries:
			if pool_kind != "regional" and region < int(raw.get("min_region", 0)):
				continue
			var row := _entry(raw, boss_visual if pool_kind == "boss_usables" else "", pool_kind, "",
				int(pool.get("any_drop_chance_bp", 0)), -2 if pool_kind == "regional" else -1)
			row["weight"] = int(raw.get("weight", 0))
			row["min_region"] = int(raw.get("min_region", 0))
			row["camp"] = int(raw.get("camp", 1))
			if pool_kind == "regional":
				row["tier"] = String(raw.get("tier", ""))
				row["region"] = region
			out.append(row)
	_entries_cache[cache_key] = out.duplicate(true)
	return out


static func _entry(spec: Dictionary, visual: String, kind: String, enemy_name: String, chance: int,
		spawn_index: int) -> Dictionary:
	return {
		"item_id": String(spec.get("item_id", "")),
		"enemy_visual": visual,
		"enemy_name": enemy_name,
		"kind": kind,
		"chance_bp": chance,
		"qty_min": int(spec.get("qty_min", 1)),
		"qty_max": int(spec.get("qty_max", 1)),
		"spawn_index": spawn_index,
	}


## Full ordinary loot budget in active seconds. Keep later regions valuable.
static func repeat_seconds(stage_index: int) -> float:
	return maxf(40.0, 100.0 - float(stage_index))


## Apply once per rolled stack, with an independent deterministic draw. Preserve rare trophies.
static func _budget(result: Dictionary, state: Dictionary, stage_index: int, seconds: float) -> Dictionary:
	var ratio := seconds / repeat_seconds(stage_index)
	if ratio >= 1.0:
		return result
	var kept := {"items": {}, "rows": []}
	for row: Dictionary in result.rows:
		if row.kind not in ["relic", "treasure"]:
			var draw := absi(hash([state.get("seed", 0), state.get("wins", 0), stage_index, row.spawn_index, row.item_id, row.kind]))
			if draw % 1000000 >= ratio * 1000000.0:
				continue
		_add(kept, row, int(row.qty))
	return kept


## A negative duration denotes an unmetered preview, first clear or legacy settlement.
static func roll(state: Dictionary, stage_index: int, first_clear: bool, active_seconds := -1.0) -> Dictionary:
	var result := {"items": {}, "rows": []}
	if stage_index < 0 or stage_index >= Expedition.total_stages():
		return result
	var camp := maxi(1, int(state.get("camp", 1)))
	var entries := entries_for_stage(stage_index, first_clear)
	for entry: Dictionary in entries:
		if String(entry.kind) in POOL_KINDS:
			continue
		var salt := "%d:%s:%s:%s" % [int(entry.spawn_index), entry.kind, entry.enemy_visual, entry.item_id]
		if _number(state, stage_index, salt, 10000) >= int(entry.chance_bp):
			continue
		var qty := _quantity(state, stage_index, salt, int(entry.qty_min), int(entry.qty_max))
		_add(result, entry, qty)
	for pool_kind: String in POOL_KINDS:
		var pool: Array[Dictionary] = []
		for entry: Dictionary in entries:
			if BagShop.ItemEffects.retired(state,entry.item_id): continue
			if String(entry.kind) == pool_kind and camp >= int(entry.get("camp", 1)):
				pool.append(entry)
		_roll_pool(result, state, stage_index, pool_kind, pool)
	if not first_clear and active_seconds >= 0.0:
		return _budget(result, state, stage_index, active_seconds)
	return result


static func _roll_pool(result: Dictionary, state: Dictionary, stage_index: int, kind: String,
		pool: Array[Dictionary]) -> void:
	if pool.is_empty():
		return
	var chance := int(pool[0].get("chance_bp", 0))
	if _number(state, stage_index, "pool:" + kind, 10000) >= chance:
		return
	var total_weight := 0
	for entry: Dictionary in pool:
		total_weight += maxi(0, int(entry.get("weight", 0)))
	if total_weight <= 0:
		return
	var pick := _number(state, stage_index, "pick:" + kind, total_weight)
	for entry: Dictionary in pool:
		pick -= maxi(0, int(entry.get("weight", 0)))
		if pick >= 0:
			continue
		var salt := "quantity:%s:%s" % [kind, entry.item_id]
		var qty := _quantity(state, stage_index, salt, int(entry.qty_min), int(entry.qty_max))
		_add(result, entry, qty)
		return


static func _number(state: Dictionary, stage_index: int, salt: String, modulo: int) -> int:
	if modulo <= 1:
		return 0
	var key := "%d|%d|%d|%s" % [int(state.get("seed", 0)), int(state.get("wins", 0)) + 1,
		stage_index, salt]
	return posmod(key.hash(), modulo)


static func _quantity(state: Dictionary, stage_index: int, salt: String, minimum: int, maximum: int) -> int:
	if maximum <= minimum:
		return minimum
	return minimum + _number(state, stage_index, "quantity:" + salt, maximum - minimum + 1)


static func _add(result: Dictionary, entry: Dictionary, qty: int) -> void:
	if qty <= 0:
		return
	var item_id := String(entry.item_id)
	result.items[item_id] = int(result.items.get(item_id, 0)) + qty
	var row := {
		"item_id": item_id,
		"enemy_visual": String(entry.get("enemy_visual", "")),
		"kind": String(entry.kind),
		"qty": qty,
		"spawn_index": int(entry.get("spawn_index", -1)),
	}
	result.rows.append(row)


static func validate() -> Array[String]:
	var errors: Array[String] = []
	if int(_config.get("schema_version", 0)) != 4:
		errors.append("drops: unsupported schema_version")
	if String(_config.get("roll_scope", "")) != "stage_victory_each_spawn":
		errors.append("drops: roll_scope must be stage_victory_each_spawn")
	var expected_normal := {}
	var expected_bosses := {}
	for index in Expedition.total_stages():
		for monster: Dictionary in Expedition.stage_monsters(index):
			var target := expected_bosses if bool(monster.get("boss", false)) else expected_normal
			target[String(monster.get("visual", ""))] = true
	var normal: Dictionary = _config.get("normal_enemies", {})
	var bosses: Dictionary = _config.get("bosses", {})
	_check_coverage(normal, expected_normal, "normal_enemies", errors)
	_check_coverage(bosses, expected_bosses, "bosses", errors)
	if normal.size() != 40 or bosses.size() != 10:
		errors.append("drops: expected 40 normal enemies and 10 bosses")
	var configured_items := {}
	for visual: String in normal:
		var enemy: Dictionary = normal[visual]
		if not enemy.has_all(NORMAL_KINDS):
			errors.append("normal_enemies/%s: exclusive, trace and relic are required" % visual)
		for kind: String in NORMAL_KINDS:
			var spec: Dictionary = enemy.get(kind, {})
			_check_spec(spec, "normal_enemies/%s/%s" % [visual, kind], ["chance_bp"], errors)
			_register_item(spec, configured_items, errors)
			if kind == "trace" and (int(spec.get("qty_min", 0)) != 1 or int(spec.get("qty_max", 0)) != 3):
				errors.append("normal_enemies/%s/trace: bulk quantity must be 1–3" % visual)
			if kind == "relic" and int(spec.get("chance_bp", 0)) != 100:
				errors.append("normal_enemies/%s/relic: chance must be 1 percent" % visual)
	for visual: String in bosses:
		var boss: Dictionary = bosses[visual]
		if not boss.has_all(BOSS_KINDS):
			errors.append("bosses/%s: souvenir, rumor and treasure are required" % visual)
		for kind: String in BOSS_KINDS:
			var spec: Dictionary = boss.get(kind, {})
			_check_spec(spec, "bosses/%s/%s" % [visual, kind],
				["first_clear_chance_bp", "repeat_chance_bp"], errors)
			_register_item(spec, configured_items, errors)
			if kind == "treasure" and (int(spec.get("first_clear_chance_bp", 0)) != 100
				or int(spec.get("repeat_chance_bp", 0)) != 100):
				errors.append("bosses/%s/treasure: first and repeat chances must be 1 percent" % visual)
	var regional: Dictionary = _config.get("regional", {})
	var regional_chance := int(regional.get("any_drop_chance_bp", -1))
	if regional_chance != 2000:
		errors.append("regional: any_drop_chance_bp must be 2000")
	var region_rows: Array = regional.get("regions", [])
	if region_rows.size() != REGIONS_PER_ACT:
		errors.append("regional: expected one pool per biome")
	var seen_regions := {}
	for region_row: Dictionary in region_rows:
		var region := int(region_row.get("region", -1))
		var path := "regional/%d" % region
		if region < 0 or region >= REGIONS_PER_ACT or seen_regions.has(region):
			errors.append(path + ": invalid or duplicate region")
		seen_regions[region] = true
		var specs: Array = region_row.get("entries", [])
		if specs.size() != REGIONAL_TIERS.size():
			errors.append(path + ": material, craft and keepsake are required")
		for tier_index in specs.size():
			var spec: Dictionary = specs[tier_index]
			var item_path := path + "/" + String(spec.get("item_id", ""))
			if tier_index >= REGIONAL_TIERS.size():
				errors.append(item_path + ": unexpected tier")
				continue
			if String(spec.get("tier", "")) != REGIONAL_TIERS[tier_index]:
				errors.append(item_path + ": incorrect tier order")
			if int(spec.get("weight", 0)) != REGIONAL_WEIGHTS[tier_index]:
				errors.append(item_path + ": incorrect weight")
			var expected_min: int = [2, 1, 1][tier_index]
			var expected_max: int = [5, 2, 1][tier_index]
			if int(spec.get("qty_min", 0)) != expected_min or int(spec.get("qty_max", 0)) != expected_max:
				errors.append(item_path + ": incorrect quantity range")
			_check_quantity(spec, item_path, errors)
			_register_item(spec, configured_items, errors)
	for pool_kind: String in ["common", "boss_usables"]:
		var pool: Dictionary = _config.get(pool_kind, {})
		var chance := int(pool.get("any_drop_chance_bp", -1))
		if chance < 0 or chance > 10000:
			errors.append(pool_kind + ": any_drop_chance_bp outside 0–10000")
		var entries: Array = pool.get("entries", [])
		if entries.is_empty():
			errors.append(pool_kind + ": empty pool")
		for spec: Dictionary in entries:
			var path := pool_kind + "/" + String(spec.get("item_id", ""))
			if int(spec.get("weight", 0)) <= 0:
				errors.append(path + ": weight must be positive")
			if int(spec.get("min_region", -1)) < 0 or int(spec.get("min_region", 0)) >= DataRegionCount.count():
				errors.append(path + ": invalid min_region")
			if int(spec.get("camp", 0)) < 1:
				errors.append(path + ": invalid camp")
			_check_quantity(spec, path, errors)
			var item_id := String(spec.get("item_id", ""))
			var item := BagShop.item_def(item_id)
			if item.is_empty() or item_id == "metal":
				errors.append(path + ": unknown or prohibited item")
	for item: Dictionary in BagShop.ITEMS:
		if String(item.get("category", "")) == "spoils" and not configured_items.has(String(item.id)):
			errors.append("bag_shop/items/%s: spoil is not connected to a drop" % item.id)
	return errors


static func _check_coverage(actual: Dictionary, expected: Dictionary, label: String, errors: Array[String]) -> void:
	for visual: String in expected:
		if not actual.has(visual):
			errors.append("drops/%s: missing %s" % [label, visual])
	for visual: String in actual:
		if not expected.has(visual):
			errors.append("drops/%s: unknown %s" % [label, visual])


static func _check_spec(spec: Dictionary, path: String, chance_fields: Array, errors: Array[String]) -> void:
	if spec.is_empty():
		errors.append(path + ": missing drop definition")
		return
	for field: String in chance_fields:
		var chance := int(spec.get(field, -1))
		if chance < 0 or chance > 10000:
			errors.append("%s: %s outside 0–10000" % [path, field])
	_check_quantity(spec, path, errors)


static func _check_quantity(spec: Dictionary, path: String, errors: Array[String]) -> void:
	var minimum := int(spec.get("qty_min", 0))
	var maximum := int(spec.get("qty_max", 0))
	if minimum < 1 or maximum < minimum:
		errors.append(path + ": invalid quantity range")


static func _register_item(spec: Dictionary, configured: Dictionary, errors: Array[String]) -> void:
	var item_id := String(spec.get("item_id", ""))
	if configured.has(item_id):
		errors.append("drops: duplicate exclusive item " + item_id)
	configured[item_id] = true
	var item := BagShop.item_def(item_id)
	if item.is_empty() or String(item.get("category", "")) != "spoils":
		errors.append("drops/%s: item is not a registered spoil" % item_id)


## Kept as a tiny adapter so validation does not expose the campaign's region table publicly.
class DataRegionCount:
	static func count() -> int:
		return Expedition.total_stages() / 5
