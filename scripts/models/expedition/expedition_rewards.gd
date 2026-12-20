extends RefCounted
## 远征胜场结算。战报取实际入账数，库房送货展示取基础金币和木材。
const Modifiers = preload("res://scripts/models/modifier_pipeline.gd")
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const RegionProgression = preload("res://scripts/models/expedition/region_progression.gd")
const Data = preload("res://scripts/models/game_data.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const ExpeditionDrops = preload("res://scripts/models/expedition/expedition_drops.gd")


## 营地战斗发放关卡基础奖励，秘银只在首通时入账。
static func grant_stage(state: Dictionary, ledger: EconomyLedger, day: int, region: int, stage: int) -> String:
	var payout: Dictionary = Data.stage_reward(region, stage)
	# 首通要在记进度之前判断：记完之后这一关就不算"新"了。
	var first: bool = not (state.get("cleared", []) as Array).has(Data.stage_id(region, stage))
	var gold := int(payout.gold)
	var wood := int(payout.wood)
	Rewards.credit(state, ledger, {"gold": gold, "wood": wood, "metals": int(payout.metals) if first else 0},
		"stage", {"day": day, "extra_daily": {"battles": 1}, "record_empty": true,
			"note": "%s %d-%d%s" % [String(Data.REGIONS[region].name), region + 1, stage, GameText.battle_ui("expedition_rewards.grant_stage") if first else GameText.battle_ui("expedition_rewards.grant_stage_2")]})
	state.wins += 1
	RegionProgression.record_clear(state, region, stage)
	return GameText.battle_ui("expedition_rewards.grant_stage_3") % [gold, wood]


## Repeated discoveries retain one in eight rolls, deterministic across reloads.
static func keep_duplicate(state: Dictionary, region: int, stage: int, item_id: String) -> bool:
	var token := "%d/%d/%d/%d/%s" % [state.seed, state.wins, region, stage, item_id]
	return token.sha256_text().substr(0, 2).hex_to_int() < 32

static func grant(state: Dictionary, ledger: EconomyLedger, day: int, region: int, stage: int,
		base: Dictionary, mutual: bool, calendar_ctx: Dictionary = {}) -> Dictionary:
	var gold := int(base.gold)
	var wood := int(base.wood)
	var metals := int(base.metals)
	var repeat_clear := (state.get("cleared", []) as Array).has(Data.stage_id(region, stage))
	var first_duel: bool = stage == Data.DUEL_STAGE and not repeat_clear
	RegionProgression.record_clear(state, region, stage)
	CampNpcs.record_news(state, "duel" if first_duel else "expedition", day)
	RegionProgression.unlock_next_region(state, region, stage)
	# 4-Faction Elder & Pet warmth + active daily Send-off Omamori charm bonuses (zero effect when no Lv.3 friends/charm)
	var factions := CampNpcs.faction_blessings(state)
	var charm := CampNpcs.active_charm(state, day)
	var inv := BagShop.ensure_inventory(state)
	var bag_charms: Dictionary = inv.charms
	var fortune_used := false
	var fortune_mult := 1.0
	if int(bag_charms.get("fortune_wins", 0)) > 0 and (gold > 0 or wood > 0):
		fortune_used = true
		bag_charms["fortune_wins"] = maxi(0, int(bag_charms.fortune_wins) - 1)
		fortune_mult = 1.0 + BagShop.FORTUNE_CHARM_BONUS
	var edict_used := false
	var bonus_mat := ""
	if int(bag_charms.get("edict_wins", 0)) > 0:
		edict_used = true
		bag_charms["edict_wins"] = maxi(0, int(bag_charms.edict_wins) - 1)
		bonus_mat = BagShop.roll_edict_bonus_material(state, region, stage)
	var keepsakes := CampNpcs.Keepsakes.total_bonuses(state)
	var spouse := CampNpcs.Romance.spouse_bonuses(state)
	var disp_bon: Dictionary = BagShop.curio_display_bonuses(state, calendar_ctx).bonuses
	var drop_bonuses := keepsakes.duplicate()
	drop_bonuses["curio_drop"] = float(drop_bonuses.get("curio_drop", 0.0)) + float(spouse.get("curio_drop", 0.0))
	var curio_id := BagShop.roll_expedition_curio(state, region, stage, edict_used, -1, drop_bonuses, calendar_ctx)
	var curio_known := (inv.discovered as Array).has(curio_id)
	# Only thin previously discovered curios on repeat wins. Preserve first discoveries.
	if repeat_clear and curio_known and not curio_id.is_empty():
		if not keep_duplicate(state, region, stage, curio_id):
			curio_id = ""
			curio_known = false
	# 所有随机规则共用结算前的胜场序号；入账后再推进，自动连战才会换种子。
	var elapsed := float(base.get("active_seconds", -1.0)) if repeat_clear and state.has("five_class") else -1.0
	var drops := ExpeditionDrops.roll(state, Expedition.stage_index(region, stage), first_duel, elapsed)
	var reward_items: Dictionary = (drops.items as Dictionary).duplicate()
	if not curio_id.is_empty():
		reward_items[curio_id] = int(reward_items.get(curio_id, 0)) + 1
	var keepsake_pct := float(keepsakes.get("expedition_loot", 0.0)) + float(disp_bon.get("expedition_loot", 0.0)) + float(spouse.get("expedition_loot", 0.0))
	var clim_bonus := Data.Calendar.expedition_weather_bonus(calendar_ctx)
	var clim_gold_pct := float(clim_bonus.gold_pct)
	var clim_wood_pct := float(clim_bonus.wood_pct)
	var decree_loot := 0.10 if String((state.get("camp_hub", {}) if state.get("camp_hub") is Dictionary else {}).get("decree", "harvest")) == "martial" else 0.0
	var factors := Modifiers.evaluate({"gold": 1.0, "wood": 1.0}, [
		Modifiers.entry(&"elder_bonds", &"gold", &"pct", float(factions.get("expedition_gold_bonus", 0.0))),
		Modifiers.entry(&"sendoff_charm", &"gold", &"mul", float(charm.get("expedition_gold_mult", 1.0))),
		Modifiers.entry(&"sendoff_charm", &"wood", &"mul", float(charm.get("expedition_wood_mult", 1.0))),
		Modifiers.entry(&"fortune_charm", &"gold", &"mul", fortune_mult),
		Modifiers.entry(&"fortune_charm", &"wood", &"mul", fortune_mult),
		Modifiers.entry(&"keepsakes", &"gold", &"pct", keepsake_pct + decree_loot),
		Modifiers.entry(&"keepsakes", &"wood", &"pct", keepsake_pct + decree_loot),
		Modifiers.entry(&"climate_blessing", &"gold", &"pct", clim_gold_pct),
		Modifiers.entry(&"climate_blessing", &"wood", &"pct", clim_wood_pct),
	])
	var g_mult: float = factors.gold
	var w_mult: float = factors.wood
	var final_gold := int(round(float(maxi(0, gold)) * g_mult)) if g_mult > 1.001 else maxi(0, gold)
	var final_wood := int(round(float(maxi(0, wood)) * w_mult)) if w_mult > 1.001 else maxi(0, wood)
	var scavenged_mat := ""
	var bonus_mat_n := int(charm.get("expedition_bonus_mat", 0))
	var pet_chance := minf(0.80, float(factions.get("scavenge_chance", 0.0)) + float(keepsakes.get("scavenge_chance", 0.0)))
	if bonus_mat_n > 0 or (pet_chance > 0.001 and posmod(int(state.wins) * 17 + region * 7 + stage * 3, 100) < int(round(pet_chance * 100.0))):
		var mat_pool := ["iron", "hide", "dust", "ash", "amber"]
		scavenged_mat = String(mat_pool[posmod(int(state.wins) + region * 3 + stage, mat_pool.size())])
	var materials: Dictionary = base.get("materials", {}).duplicate()
	var extra_daily := {"battles": 1}
	if not bonus_mat.is_empty():
		materials[bonus_mat] = int(materials.get(bonus_mat, 0)) + BagShop.EDICT_EXTRA_MATS
		extra_daily[bonus_mat] = BagShop.EDICT_EXTRA_MATS
	if not scavenged_mat.is_empty():
		materials[scavenged_mat] = int(materials.get(scavenged_mat, 0)) + maxi(1, bonus_mat_n)
	# 珍玩和战利品只发一次，receipt.items 是堆叠上限后的实际到账真相。
	var receipt := Rewards.credit(state, ledger, {
		"gold": final_gold, "wood": final_wood, "metals": metals, "materials": materials,
		"items": reward_items,
	}, "expedition", {"day": day, "record_empty": true, "record_materials": false,
		"extra_daily": extra_daily, "note": GameText.battle_ui("expedition_rewards.grant.note") % [region + 1, stage]})
	var received_metals: int = receipt.metals
	var overflow: int = receipt.metals_overflow
	var curio := {"id": curio_id, "name": "", "is_new": false}
	if receipt.items.has(curio_id):
		curio.is_new = not curio_known
		curio.name = String(BagShop.item_def(curio_id).get("name", curio_id))
		inv.stats["curios_found"] = int(inv.stats.get("curios_found", 0)) + 1
	var drop_items := {}
	var drop_names: Array[String] = []
	var drop_count := 0
	for item_id: String in drops.items:
		var amount := int(receipt.items.get(item_id, 0))
		if amount <= 0:
			continue
		drop_items[item_id] = amount
		drop_count += amount
		drop_names.append("%s ×%d" % [String(BagShop.item_def(item_id).get("name", item_id)), amount])
	var drop_text := "、".join(drop_names)
	if mutual:
		state["mutual_wins"] = int(state.get("mutual_wins", 0)) + 1
	Codex.sync_from_progress(state)
	state.wins = int(state.get("wins", 0)) + 1
	var credited := {
		"gold": final_gold,
		"wood": final_wood,
		"metals": received_metals,
		"metals_overflow": overflow,
		"materials": receipt.materials,
		"items": receipt.items,
		"scavenged_mat": scavenged_mat,
		"curio_id": curio.id,
		"curio_name": curio.name,
		"curio_is_new": curio.is_new,
		"bonus_mat": bonus_mat,
		"fortune_used": fortune_used,
		"edict_used": edict_used,
		"drop_items": drop_items,
		"drop_count": drop_count,
		"drop_text": drop_text,
	}
	var spoils := {
		"gold": maxi(0, gold),
		"wood": maxi(0, wood),
		"metals": received_metals,
		"region": region,
		"stage": stage,
		"curio_id": curio.id,
		"curio_name": curio.name,
		"curio_is_new": curio.is_new,
		"drop_items": drop_items.duplicate(),
		"drop_count": drop_count,
		"drop_text": drop_text,
	}
	return {"credited": credited, "message": _loot_message(credited, mutual, maxi(1, bonus_mat_n)), "spoils": spoils}


static func _loot_message(credited: Dictionary, mutual: bool, scavenged_count: int) -> String:
	var parts: Array[String] = [GameText.battle_ui("expedition_rewards.loot_message") % credited.gold, GameText.battle_ui("expedition_rewards.loot_message_2") % credited.wood]
	if credited.metals > 0:
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_3") % credited.metals)
	if not credited.scavenged_mat.is_empty():
		parts.append("+%d %s" % [scavenged_count, Data.material_name(credited.scavenged_mat)])
	if credited.metals_overflow > 0:
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_4") % credited.metals_overflow)
	if credited.fortune_used:
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_5"))
	if not credited.bonus_mat.is_empty():
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_6") % [BagShop.EDICT_EXTRA_MATS, Data.material_name(credited.bonus_mat)])
	if not credited.curio_name.is_empty():
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_7") % credited.curio_name)
	if not String(credited.get("drop_text", "")).is_empty():
		parts.append(GameText.battle_ui("expedition_rewards.loot_message_10") % String(credited.drop_text))
	return (GameText.battle_ui("expedition_rewards.loot_message_8") if mutual else GameText.battle_ui("expedition_rewards.loot_message_9")) + "  ".join(parts)
