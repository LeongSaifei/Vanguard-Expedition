extends RefCounted
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## 锻造坊纯数据与规则模型（无场景树依赖）。
## He01 精简版：保留熔炉转料（smelt）与熔炉提纯（smelting）技艺；
## 停用刀铭（inscriptions）、其余三项技艺（tempering / engraving / provisions）与四种共用战备油（oils）。
## 旧目录数组与只读校验函数保留供未合并分支与旧档校验兼容，运行期与快照均不再激活或产出废弃内容。

const Modifiers = preload("res://scripts/models/modifier_pipeline.gd")
const COMBAT_BASE := {
	"tempering_bonus": 0.0, "hp_mult": 1.0, "atk_mult": 1.0, "def_mult": 1.0,
	"interval_mult": 1.0, "armor": 0.0, "range_add": 0.0,
	"move_speed_add": 0.0, "backswing_sub": 0.0, "aoe_radius_add": 0.0,
}
const EFFECT_STATS := {
	"hp_pct": [&"hp_mult", &"pct"], "atk_pct": [&"atk_mult", &"pct"],
	"armor": [&"armor", &"add"], "move_speed_add": [&"move_speed_add", &"add"],
	"range_add": [&"range_add", &"add"],
}

const Data = preload("res://scripts/models/game_data.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const CampResources = preload("res://scripts/models/camp/camp_resources.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")

const Catalog = preload("res://scripts/models/gameplay_catalog.gd")

const MAX_INSCRIPTIONS := 50
const MAX_INSCRIPTION_TIER := Catalog.INSCRIPTION_TIER_COUNT
const MAX_DOCTRINE_LEVEL := Catalog.DOCTRINE_LEVEL_COUNT
const OIL_STOCK_CAP := 10
const MAX_TEAM_OIL_CHARGES := Catalog.TEAM_OIL_CHARGE_LIMIT
const GENZO_NPC_ID := "blacksmith_genzo"
const TIER_NUMERALS := ["", "Ⅰ", "Ⅱ", "Ⅲ"]
const ACTIVE_DOCTRINE_IDS: Array[String] = ["smelting"]
const RETIRED_DOCTRINE_IDS: Array[String] = ["tempering", "engraving", "provisions"]

static var _config: Dictionary = Catalog.tables("forge_workshop")
static var _smelting: Dictionary = _config.get("smelting", Catalog.EMPTY_DICTIONARY)
static var _modifiers: Dictionary = _config.get("modifiers", Catalog.EMPTY_DICTIONARY)
static var UNLOCK_CAMP: Dictionary = _config.get("unlock_camp", Catalog.EMPTY_DICTIONARY)
static var SMELT_MATERIALS: Array = _smelting.get("materials", Catalog.EMPTY_ARRAY)
static var SMELT_BATCH_OPTIONS: Array = _smelting.get("batch_options", Catalog.EMPTY_ARRAY)
static var SMELT_BASE_GOLD: int = _smelting.get("base_gold", 0)
static var INSCRIPTIONS: Array = _config.get("inscriptions", Catalog.EMPTY_ARRAY)
static var INSCRIPTION_TIER_COSTS: Array = _config.get("inscription_tier_costs", Catalog.EMPTY_ARRAY)
static var DOCTRINES: Array = _config.get("doctrines", Catalog.EMPTY_ARRAY)
static var DOCTRINE_LEVEL_COSTS: Array = _config.get("doctrine_level_costs", Catalog.EMPTY_ARRAY)
static var OILS: Array = _config.get("oils", Catalog.EMPTY_ARRAY)


static func default_state() -> Dictionary:
	var team_oils: Array = []
	for _i in Data.EXPEDITION_TEAMS:
		team_oils.append({"id": "", "charges": 0})
	return {
		"next_uid": 1,
		"inscriptions": [],
		"doctrines": {"tempering": 0, "smelting": 0, "engraving": 0, "provisions": 0},
		"oils": {"whetstone": 0, "ironwax": 0, "windbalm": 0, "vermilion": 0},
		"team_oils": team_oils,
		"stats": {"smelts": 0, "inscriptions_forged": 0, "oils_brewed": 0, "oil_wins": 0},
	}


static func ensure_state(state: Dictionary) -> Dictionary:
	if not state.get("forge") is Dictionary:
		state["forge"] = default_state()
	var block: Dictionary = state["forge"]
	if not block.get("next_uid") is int or int(block.get("next_uid", 0)) < 1:
		block["next_uid"] = 1
	if not block.get("inscriptions") is Array:
		block["inscriptions"] = []
	if not block.get("doctrines") is Dictionary:
		block["doctrines"] = {"tempering": 0, "smelting": 0, "engraving": 0, "provisions": 0}
	for entry in DOCTRINES:
		var did := String(entry.id)
		if not block.doctrines.has(did):
			block.doctrines[did] = 0
	if not block.get("oils") is Dictionary:
		block["oils"] = {"whetstone": 0, "ironwax": 0, "windbalm": 0, "vermilion": 0}
	for entry in OILS:
		var oid := String(entry.id)
		if not block.oils.has(oid):
			block.oils[oid] = 0
	if not block.get("team_oils") is Array:
		block["team_oils"] = []
	var toils: Array = block["team_oils"]
	while toils.size() < Data.EXPEDITION_TEAMS:
		toils.append({"id": "", "charges": 0})
	if not block.get("stats") is Dictionary:
		block["stats"] = {"smelts": 0, "inscriptions_forged": 0, "oils_brewed": 0, "oil_wins": 0}
	for sk in ["smelts", "inscriptions_forged", "oils_brewed", "oil_wins"]:
		if not block.stats.has(sk):
			block.stats[sk] = 0
	return block


static func inscription_def(kind: String) -> Dictionary:
	for entry in INSCRIPTIONS:
		if String(entry.id) == kind:
			return entry
	return {}


static func is_known_inscription(kind: String) -> bool:
	return not inscription_def(kind).is_empty()


static func doctrine_def(id: String) -> Dictionary:
	for entry in DOCTRINES:
		if String(entry.id) == id:
			return entry
	return {}


static func is_active_doctrine(id: String) -> bool:
	return ACTIVE_DOCTRINE_IDS.has(id)


static func is_known_doctrine(id: String) -> bool:
	return not doctrine_def(id).is_empty()


static func oil_def(id: String) -> Dictionary:
	for entry in OILS:
		if String(entry.id) == id:
			return entry
	return {}


static func is_known_oil(id: String) -> bool:
	return not oil_def(id).is_empty()


static func is_smelt_material(mat_id: String) -> bool:
	return SMELT_MATERIALS.has(mat_id)


static func doctrine_level(state: Dictionary, doctrine_id: String) -> int:
	if not is_active_doctrine(doctrine_id):
		return 0
	var block := ensure_state(state)
	return clampi(int(block.doctrines.get(doctrine_id, 0)), 0, MAX_DOCTRINE_LEVEL)


static func doctrine_total(state: Dictionary) -> int:
	var total := 0
	for did: String in ACTIVE_DOCTRINE_IDS:
		total += doctrine_level(state, did)
	return total


static func genzo_bond_level(state: Dictionary) -> int:
	var row := CampNpcs.entry_row(state, GENZO_NPC_ID)
	return CampNpcs.bond_level_for(int(row.get("bond", 0)))


static func genzo_discount(state: Dictionary) -> float:
	var base := float(genzo_bond_level(state)) * float(_modifiers.genzo_discount_per_level)
	var spouse := float(CampNpcs.Romance.spouse_bonuses(state).get("forge_discount", 0.0))
	return clampf(base + spouse, 0.0, float(_modifiers.genzo_discount_cap) + spouse)


static func discounted_gold(state: Dictionary, base_gold: int) -> int:
	return _price_with_discount(base_gold, genzo_discount(state))


static func _price_with_discount(base_gold: int, discount: float) -> int:
	if base_gold <= 0:
		return 0
	return maxi(1, Data.price(roundi(float(base_gold) * (1.0 - discount))))


static func tempering_gear_bonus(_state: Dictionary) -> float:
	# He01: tempering doctrine retired; never boosts personal gear stats.
	return 0.0


static func tempering_gold_discount(_state: Dictionary) -> float:
	# He01: tempering doctrine retired; never discounts personal gear gold cost.
	return 0.0


static func gear_gold_cost_for(_state: Dictionary, member: Dictionary) -> int:
	# He01: keep personal gear upgrade cost unchanged without tempering discount.
	return Data.forge_gold_cost(member)


static func specialty_material_mult(state: Dictionary) -> float:
	return Modifiers.evaluate({"material": 1.0}, [specialty_material_modifier(state)]).material


static func specialty_material_modifier(state: Dictionary) -> Dictionary:
	return Modifiers.entry(&"smelting", &"material", &"pct",
		float(doctrine_level(state, "smelting")) * Data.SMELTING_MATERIAL_BONUS_PER_LEVEL)


static func engraving_power_mult(_state: Dictionary) -> float:
	# He01: engraving doctrine retired.
	return 1.0


static func salvage_rate(_state: Dictionary) -> float:
	# He01: inscriptions and engraving doctrine retired.
	return 0.0


static func _salvage_rate_at_level(_level: int) -> float:
	return 0.0


static func provisions_power_mult(_state: Dictionary) -> float:
	# He01: provisions doctrine retired.
	return 1.0


static func oil_charges_per_bottle(_state: Dictionary) -> int:
	# He01: shared tactical oils and provisions doctrine retired.
	return 0


static func _smelting_tier(level: int) -> int:
	var ratios: Array = _smelting.ratios
	for index in range(ratios.size() - 1, 0, -1):
		if level >= int(ratios[index].min_level):
			return index
	return 0


static func smelt_ratio(kind: String, level := 0) -> Dictionary:
	return _smelting.ratios[_smelting_tier(level)][kind]


## ── 熔炉转料汇率（确定性整比）─────────────────────────────────────────────────
static func batch_seconds(state: Dictionary) -> int:
	return maxi(2, 12 - 2 * doctrine_level(state, "smelting"))


## 每个目标物品占用一份基准时长：一份产出两个目标物品时占用两倍时间。
static func smelt_batch_duration(state: Dictionary, unit_out: int) -> int:
	return batch_seconds(state) * maxi(1, unit_out)

static var _exchange: Dictionary = preload("res://data/five_class.json").data.materials.exchange


static func pair_rate(state: Dictionary, source: String, target: String) -> Dictionary:
	var level := doctrine_level(state, "smelting")
	var kind := "wood_to_spec" if source == "wood" else ("spec_to_wood" if target == "wood" else "spec_to_spec")
	if not state.has("five_class"):
		return smelt_ratio(kind, level)
	var a := "iron" if source in ["ash","amber"] else source
	var b := "iron" if target in ["ash","amber"] else target
	if a == "wood":
		var base := smelt_ratio(kind, level)
		var cost := int(base.unit_in)
		return {"unit_in":cost * int({"iron":1,"hide":2,"dust":6}[b]), "unit_out":int(base.unit_out)}
	if b == "wood":
		return {"unit_in":1,"unit_out":2}
	if a == b: return {"unit_in":2,"unit_out":1}
	var pair: Array = _exchange[a][b]
	return {"unit_in":int(pair[0]),"unit_out":int(pair[1])}


static func _pair_rates(state: Dictionary) -> Dictionary:
	var rates := {}
	if not state.has("five_class"): return rates
	for a: String in SMELT_MATERIALS:
		for b: String in SMELT_MATERIALS:
			if a == b: continue
			var pair := pair_rate(state, a, b)
			rates[a + "@" + b] = {"input":pair.unit_in,"output":pair.unit_out,"unit_in":pair.unit_in,"unit_out":pair.unit_out}
	return rates


static func smelt_quote(state: Dictionary, from_mat: String, to_mat: String, batches := 1) -> Dictionary:
	if not is_smelt_material(from_mat) or not is_smelt_material(to_mat) or from_mat == to_mat:
		return {"ok": false}
	if batches < 1 or batches > CampResources.MAX_SAVED_BALANCE:
		return {"ok": false}
	var ratio := pair_rate(state, from_mat, to_mat)
	var job: Dictionary = state.get("forge", {}).get("smelt_job", {})
	var matches: bool = job.get("from", "") == from_mat and job.get("target", "") == to_mat
	if matches and state.has("five_class"):
		matches = int(job.cost_in) == int(job.paid) * int(ratio.unit_in) and int(job.unit) == int(ratio.unit_out)
	if matches and int(job.cost_in) < int(job.paid): return {"ok":false}
	if matches:
		ratio = {"unit_in":roundi(float(job.cost_in) / int(job.paid)), "unit_out":int(job.unit)}
	var quote := smelt_batch_quote(ratio, batches, genzo_discount(state))
	quote["busy"] = not job.is_empty() and not matches
	quote.merge({
		"ok": true,
		"from": from_mat,
		"to": to_mat,
		"batches": batches,
		"unit_in": int(ratio.unit_in),
		"unit_out": int(ratio.unit_out),
		"ratio_text": "%d %s → %d %s" % [ratio.unit_in, Data.material_name(from_mat), ratio.unit_out, Data.material_name(to_mat)],
	})
	var pending := int(job.get("left", 0)) * int(job.get("unit", 0)) - int(job.get("delivered", 0)) if matches else 0
	quote["fits_output"] = int(quote.output) + pending <= smelt_output_room(CampResources.material_amount(state, to_mat))
	return quote


static func smelt_batch_quote(ratio: Dictionary, batches: int, discount: float) -> Dictionary:
	return {
		"input": int(ratio.unit_in) * batches,
		"output": int(ratio.unit_out) * batches,
		"gold": maxi(3 * batches, _price_with_discount(SMELT_BASE_GOLD * batches, discount)),
	}


static func smelt_output_room(stock: int) -> int:
	return maxi(0, CampResources.MAX_SAVED_BALANCE - stock)


static func max_smelt_batches(ratio: Dictionary, discount: float, source: int, gold: int, target: int) -> int:
	var lower := 0
	var upper := mini(CampResources.MAX_SAVED_BALANCE,
		mini(maxi(0, source) / int(ratio.unit_in), smelt_output_room(target) / int(ratio.unit_out)))
	# The total is discounted and rounded once. Searching it preserves the exact executable quote.
	while lower < upper:
		var mid := lower + (upper - lower + 1) / 2
		if int(smelt_batch_quote(ratio, mid, discount).gold) <= gold:
			lower = mid
		else:
			upper = mid - 1
	return lower


## ── 刀铭兼容桩（He01 已停用：不计算费用、不返料、不激活装备归属）──────────────────
static func inscription_cost(_state: Dictionary, _kind: String, _target_tier: int) -> Dictionary:
	return {}


static func inscription_salvage_yield(_state: Dictionary, _item: Dictionary) -> Dictionary:
	return {}


static func restore_inscription_owners(_state: Dictionary) -> void:
	return


static func inscription_by_uid(_state: Dictionary, _uid: int) -> Dictionary:
	return {}


static func inscription_of_member(_state: Dictionary, _member_id: String) -> Dictionary:
	return {}


static func equipped_inscription_count(_state: Dictionary) -> int:
	return 0


static func inscription_label(_item: Dictionary) -> String:
	return ""


static func inscription_effect_text(_state: Dictionary, _kind: String, _tier: int, _archetype := "", _visual := "") -> String:
	return ""


## ── 工坊技艺费用与效果文案（He01 仅保留 smelting）──────────────────────────────
static func doctrine_cost(state: Dictionary, doctrine_id: String, current_level: int) -> Dictionary:
	if not is_active_doctrine(doctrine_id):
		return {}
	var def := doctrine_def(doctrine_id)
	if def.is_empty() or current_level < 0 or current_level >= MAX_DOCTRINE_LEVEL:
		return {}
	var spec: Dictionary = DOCTRINE_LEVEL_COSTS[current_level]
	var mats: Array = def.mats
	return {
		"gold": discounted_gold(state, int(spec.gold)),
		"camp": int(spec.camp),
		"mats": {
			String(mats[0]): int(spec.mat_a),
			String(mats[1]): int(spec.mat_b),
		},
	}


static func doctrine_summary_text(doctrine_id: String, level: int, _keep_icons := false) -> String:
	if doctrine_id == "smelting":
		var tier_tag: String = [GameText.forge_ui("forge_workshop.doctrine_summary_text.string"), GameText.forge_ui("forge_workshop.doctrine_summary_text.string_2"), GameText.forge_ui("forge_workshop.doctrine_summary_text.string_3")][_smelting_tier(level)]
		return GameText.forge_ui("forge_workshop.doctrine_summary_text_2") % [tier_tag, roundi(level * Data.SMELTING_MATERIAL_BONUS_PER_LEVEL * 100.0)]
	return ""


## ── 战备油膏兼容桩（He01 已停用：不计算费用/效果，安全返回空态）──────────────────
static func oil_cost(_state: Dictionary, _oil_id: String) -> Dictionary:
	return {}


static func oil_effect_text(_state: Dictionary, _oil_id: String) -> String:
	return ""


static func _combat_effect_text(rows: Array, oil: bool) -> String:
	var values := Modifiers.evaluate({}, rows)
	var parts: Array[String] = []
	var order := ["atk_mult", "hp_mult"] if oil else ["hp_mult", "atk_mult"]
	order.append_array(["armor", "interval_mult", "move_speed_add", "range_add", "aoe_radius_add", "backswing_sub"])
	for stat in order:
		if not values.has(stat):
			continue
		var value := float(values[stat])
		match stat:
			"hp_mult":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text") % _effect_percent(value - 1.0))
			"atk_mult":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_2") % _effect_percent(value - 1.0))
			"interval_mult":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_3") % _effect_percent(1.0 - value))
			"armor":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_4") % snappedf(value, 0.1))
			"move_speed_add":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_5") % snappedf(value, 0.01))
			"range_add":
				parts.append((GameText.forge_ui("forge_workshop.combat_effect_text_6") % snappedf(value, 0.02)) if oil else (GameText.forge_ui("forge_workshop.combat_effect_text_7") % snappedf(value, 0.1)))
			"aoe_radius_add":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_8") % snappedf(value, 0.01))
			"backswing_sub":
				parts.append(GameText.forge_ui("forge_workshop.combat_effect_text_9") % snappedf(value, 0.01))
	return CopyFormat.join_meta(parts)


static func _effect_percent(rate: float) -> int:
	return roundi(snappedf(rate * 100.0, 0.000001))


static func team_oil_state(_state: Dictionary, _team: int) -> Dictionary:
	# He01: temporary safe empty bridge for external callers (e.g. ExpeditionProvider).
	return {"id": "", "charges": 0, "name": "", "effect_text": ""}


static func team_has_full_oil(_state: Dictionary, _team: int, _oil_id: String) -> bool:
	return false


static func _active_oil(_state: Dictionary, _team: int) -> Dictionary:
	# He01: old team_oils inventory never activates effects.
	return {}


## ── 战斗属性汇总（零侵入战斗内核，输出给 Data.stats_precise & StatMapper）──────
static func combat_mods_for(state: Dictionary, member_id: String, archetype: String, team := -1, visual := "") -> Dictionary:
	return combat_profile(state, member_id, archetype, team, visual).totals


static func combat_profile(state: Dictionary, member_id: String, archetype: String, team := -1, visual := "") -> Dictionary:
	var entries := combat_modifier_entries(state, member_id, archetype, team, visual)
	return {"totals": Modifiers.evaluate(COMBAT_BASE, entries), "entries": entries}


static func _resolve_visual(state: Dictionary, member_id: String, archetype: String, visual := "") -> String:
	if not visual.is_empty():
		return visual
	if member_id.is_empty():
		return ""
	var slots: Variant = state.get("slots", {})
	if slots is Dictionary and (slots as Dictionary).get(member_id) is Dictionary:
		var slot_entry: Dictionary = (slots as Dictionary)[member_id]
		var slot_arch := String(slot_entry.get("archetype", ""))
		if slot_arch.is_empty() or archetype.is_empty() or slot_arch == archetype:
			return String(slot_entry.get("visual", ""))
	return ""


static func _has_aoe_splash(archetype: String, visual := "") -> bool:
	if archetype.is_empty():
		return true
	return StatMapper.battle_class(archetype, visual) == "mage"


static func combat_modifier_entries(state: Dictionary, _member_id: String, _archetype: String, _team := -1, _visual := "") -> Array:
	# He01: tempering, inscriptions, and shared team oils never contribute combat modifiers.
	# Retain neighbor romance spouse bonuses and camp martial decree.
	var rows: Array = []
	var spouse := CampNpcs.Romance.spouse_bonuses(state)
	if not spouse.is_empty():
		if float(spouse.get("combat_atk", 0.0)) > 0.0:
			rows.append(Modifiers.entry(&"spouse", &"atk_mult", &"pct", float(spouse.combat_atk)))
		if float(spouse.get("combat_def", 0.0)) > 0.0:
			rows.append(Modifiers.entry(&"spouse", &"def_mult", &"pct", float(spouse.combat_def)))
		if float(spouse.get("combat_hp", 0.0)) > 0.0:
			rows.append(Modifiers.entry(&"spouse", &"hp_mult", &"pct", float(spouse.combat_hp)))
		if float(spouse.get("combat_spd", 0.0)) > 0.0:
			rows.append(Modifiers.entry(&"spouse", &"interval_mult", &"mul", 1.0 / (1.0 + float(spouse.combat_spd))))
	var hub_block: Variant = state.get("camp_hub", {})
	if hub_block is Dictionary and String((hub_block as Dictionary).get("decree", "harvest")) == "martial":
		rows.append(Modifiers.entry(&"camp_decree", &"atk_mult", &"pct", 0.04))
		rows.append(Modifiers.entry(&"camp_decree", &"def_mult", &"pct", 0.04))
	return rows


static func _append_inscription_effects(rows: Array, kind: String, effect: Dictionary,
		power: float, archetype: String, visual := "") -> void:
	var source := StringName("inscription/" + kind)
	_append_combat_effects(rows, source, effect, power)
	if effect.has("backswing_sub"):
		rows.append(Modifiers.entry(source, &"backswing_sub", &"add", float(effect.backswing_sub) * power))
	if effect.has("aoe_radius_add"):
		if _has_aoe_splash(archetype, visual):
			rows.append(Modifiers.entry(source, &"aoe_radius_add", &"add", float(effect.aoe_radius_add) * power))
		elif effect.has("no_aoe_atk_pct"):
			rows.append(Modifiers.entry(source, &"atk_mult", &"pct", float(effect.no_aoe_atk_pct) * power))


static func _append_combat_effects(rows: Array, source: StringName, effect: Dictionary, power: float) -> void:
	for key in EFFECT_STATS:
		if effect.has(key):
			var rule: Array = EFFECT_STATS[key]
			rows.append(Modifiers.entry(source, rule[0], rule[1], float(effect[key]) * power))
	if effect.has("interval_red"):
		rows.append(Modifiers.entry(source, &"interval_mult", &"mul", maxf(0.65, 1.0 - float(effect.interval_red) * power)))


static func member_inscription_snapshot(_state: Dictionary, _member_id: String, _archetype: String, _visual := "") -> Dictionary:
	return {}


## ── 完整锻造坊视图快照投影（纯只读副本）────────────────────────────────────────
static func _read_block(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("forge", null)
	var probe := {"forge": (raw as Dictionary).duplicate(true) if raw is Dictionary else default_state()}
	return ensure_state(probe)


static func snapshot(model: RefCounted) -> Dictionary:
	var state: Dictionary = model.state
	var block := _read_block(state)
	var camp := int(state.get("camp", 1))
	var bond_lv := genzo_bond_level(state)
	var discount := genzo_discount(state)
	var disc_pct := int(round(discount * 100.0))

	# 1. 刀铭已停用（He01）：快照保持空数组，不暴露旧库存或配方
	var rack: Array = []
	var recipes: Array = []

	# 2. 工坊技艺列表（He01 仅保留 smelting）
	var doctrines: Array = []
	for def in DOCTRINES:
		var did := String(def.id)
		if not is_active_doctrine(did):
			continue
		var lv := doctrine_level(state, did)
		var cost := doctrine_cost(state, did, lv) if lv < MAX_DOCTRINE_LEVEL else {}
		var offer: Dictionary = model.availability("forge_research", did)
		doctrines.append({
			"id": did,
			"name": String(def.name),
			"subtitle": String(def.subtitle),
			"desc": String(def.desc),
			"level": lv,
			"max_level": MAX_DOCTRINE_LEVEL,
			"summary": doctrine_summary_text(did, lv, true),
			"next_summary": doctrine_summary_text(did, lv + 1, true) if lv < MAX_DOCTRINE_LEVEL else "",
			"cost": cost,
			"action": offer,
		})

	# 3. 共用战备油膏已停用（He01）：不展示配方与库存
	var oils: Array = []
	var charges_per := 0
	var team_oils: Array = []
	for t in Data.EXPEDITION_TEAMS:
		var entry := team_oil_state(state, t)
		entry["team"] = t
		entry["label"] = GameText.forge_ui("forge_workshop.snapshot") if t == 0 else GameText.forge_ui("forge_workshop.snapshot_2")
		entry["locked"] = model.expedition_party_locked(t)
		team_oils.append(entry)

	# 4. 六系材料库存速览（熔炉与檐廊条共用）
	var stock_map := {}
	var stock_list: Array = []
	for mat_id in SMELT_MATERIALS:
		var amt: int = model.material_amount(mat_id)
		stock_map[mat_id] = amt
		stock_list.append({"id": mat_id, "name": Data.material_name(mat_id), "amount": amt})

	# 5. 可操作成员清单（保留契约字段；刀铭字段清空）
	var team_of := {}
	for t_idx in Data.EXPEDITION_TEAMS:
		for pid in model.party_of(t_idx):
			team_of[String(pid)] = t_idx
	var equip_targets: Array = []
	for member in state.roster:
		var mid := String(member.id)
		var h: Dictionary = model.hero_of(mid)
		equip_targets.append({
			"id": mid,
			"name": String(h.get("name", mid)),
			"job": String(h.get("job", "")),
			"archetype": String(h.get("archetype", "")),
			"visual_id": String(h.get("visual_id", "")),
			"level": int(member.level),
			"gear": int(member.gear),
			"team": int(team_of.get(mid, -1)),
			"locked": model.member_expedition_locked(mid),
			"inscription_uid": 0,
			"inscription_kind": "",
			"inscription_label": "",
		})

	return {
		"camp": camp,
		"unlocks": {
			"smelt": camp >= int(UNLOCK_CAMP.smelt),
			"inscriptions": false,
			"doctrines": camp >= int(UNLOCK_CAMP.doctrines),
			"oils": false,
			"tier2": false,
			"tier3": false,
			"inscriptions_camp": int(UNLOCK_CAMP.inscriptions),
			"doctrines_camp": int(UNLOCK_CAMP.doctrines),
		},
		"genzo": {
			"id": GENZO_NPC_ID,
			"bond_level": bond_lv,
			"bond_title": CampNpcs.bond_title(bond_lv),
			"discount_pct": disc_pct,
			"discount": discount,
		},
		"smelt_job": state.forge.get("smelt_job", {}).duplicate(),
		"batch_seconds": batch_seconds(state),
		"smelt_level": doctrine_level(state, "smelting"),
		"smelt_gold": discounted_gold(state, SMELT_BASE_GOLD),
		"pair_rates": _pair_rates(state),
		"smelt_ratios": {
			"spec_to_spec": smelt_quote(state, "iron", "hide", 1),
			"wood_to_spec": smelt_quote(state, "wood", "iron", 1),
			"spec_to_wood": smelt_quote(state, "iron", "wood", 1),
		},
		"rack": rack,
		"rack_cap": MAX_INSCRIPTIONS,
		"recipes": recipes,
		"doctrines": doctrines,
		"doctrine_total": doctrine_total(state),
		"oils": oils,
		"team_oils": team_oils,
		"oil_charges": charges_per,
		"materials": stock_map,
		"material_list": stock_list,
		"equip_targets": equip_targets,
		"quench_weather": bool(Data.Calendar.context_of(model).get("quench_weather", false)),
		"stats": (block.stats as Dictionary).duplicate(true),
	}
