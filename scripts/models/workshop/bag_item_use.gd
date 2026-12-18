extends RefCounted
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Inventory item effects. The model is borrowed for one command, never retained.
const ItemEffects = preload("res://scripts/contracts/item_effects.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const Recruitment = preload("res://scripts/models/roster/recruitment.gd")
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const Data = preload("res://scripts/models/game_data.gd")
const CampProduction = preload("res://scripts/models/camp/camp_production.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const NeighborInteraction = preload("res://scripts/models/neighbors/neighbor_interaction.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")


static var CHARGE_EFFECTS := {
	"charm_fortune": {
		"field": "fortune_wins", "gain": BagShop.FORTUNE_CHARM_WINS, "limit": BagShop.MAX_CHARM_WINS,
		"full": CopyCatalog.FEEDBACK["fortune_cap_fmt"], "note": CopyCatalog.FEEDBACK["fortune_omamori_fmt"],
	},
	"charm_edict": {
		"field": "edict_wins", "gain": BagShop.EDICT_CHARM_WINS, "limit": BagShop.MAX_CHARM_WINS,
		"full": GameText.interface("bag_item_use.charge_effects.charm_edict.full"), "note": CopyCatalog.FEEDBACK["swift_edict_fmt"],
	},
}


static func charge_block_reason(charms: Dictionary, rule: Dictionary) -> String:
	if int(charms.get(rule.field, 0)) >= int(rule.limit):
		return String(rule.full) % int(rule.limit)
	return ""


static func _add_charges(state: Dictionary, item_id: String, rule: Dictionary) -> Dictionary:
	var charms: Dictionary = state.inventory.charms
	var reason := charge_block_reason(charms, rule)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	BagShop.remove_item(state, item_id, 1)
	var charges := mini(int(rule.limit), int(charms.get(rule.field, 0)) + int(rule.gain))
	charms[rule.field] = charges
	return {"ok": true, "note": String(rule.note) % charges}


static var _handlers := {
	"wood": {"run": _open_wood},
	"materials": {"run": _open_materials},
	"harvest": {"run": _camp_harvest},
	"reroll": {"run": _run_reroll, "gate": _gate_reroll},
	"gift": {"run": _gift_npc, "gate": _gate_gift},
	"hearth": {"run": _seasonal_hearth},
	"weather": {"run": _run_weather},
	"weather_hearth": {"run": _weather_hearth},
	"weather_stargaze": {"run": _weather_stargaze},
	"weather_talisman": {"run": _weather_talisman},
	"recruit": {"run": _run_recruit, "gate": _gate_recruit},
	"charge": {"run": _run_charge, "gate": _gate_charge},
	"display": {"gate": _gate_display},
	"trinket": {"run": _regift_trinket, "gate": _gate_gift},
	"propose": {"run": _propose_npc, "gate": _gate_propose},
	"supply": {"run": _run_supply, "gate": _gate_supply},
}


static func validate_registry() -> Array[String]:
	var errors: Array[String] = []
	for key: String in ItemEffects.SPECS:
		var spec := ItemEffects.spec(key)
		if not _handlers.has(spec.handler) or (spec.handler == "charge" and not CHARGE_EFFECTS.has(key)):
			errors.append("item_effects/%s: unbound handler %s" % [key, spec.handler])
	return errors


static func _gate_charge(model: RefCounted, entry: Dictionary, _target: String) -> Dictionary:
	var charms: Dictionary = model.state.get("inventory", {}).get("charms", {})
	return {"reason": charge_block_reason(charms, CHARGE_EFFECTS[entry.use_kind])}


static func _gate_display(_model: RefCounted, _entry: Dictionary, _target: String) -> Dictionary:
	return {"reason": CopyCatalog.FEEDBACK["curio_use_hint"]}


static func _gate_recruit(model: RefCounted, _entry: Dictionary, _target: String) -> Dictionary:
	return {} if Recruitment.has_candidates(model) else {"code": &"bag_shop.recruit_slots_full"}


static func _gate_reroll(model: RefCounted, _entry: Dictionary, target: String) -> Dictionary:
	if model.member_by_id(target).is_empty():
		return {"code": &"bag_shop.member_required"}
	if model.member_expedition_locked(target):
		return {"reason": CopyCatalog.FEEDBACK["reroll_busy"]}
	return {}


static func _gate_gift(model: RefCounted, _entry: Dictionary, target: String) -> Dictionary:
	var npc := CampNpcs.npc_of(target)
	if npc.is_empty():
		return {"code": &"bag_shop.neighbor_required"}
	if not CampNpcs.is_unlocked(target, int(model.state.camp)):
		return {"code": &"bag_shop.neighbor_level", "args": [int(npc.unlock_camp)]}
	return {}


static func _gate_propose(model: RefCounted, _entry: Dictionary, target: String) -> Dictionary:
	var base := _gate_gift(model, _entry, target)
	if not base.is_empty():
		return base
	var gate := CampNpcs.Romance.can_marry(model.state, target)
	if not bool(gate.ok):
		return {"code": gate.get("code", &"npc.marry_romance")}
	return {}


static func _run_reroll(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	return _reroll_talent(model, String(entry.id), target)


static func _run_recruit(model: RefCounted, entry: Dictionary, _target: String) -> Dictionary:
	return Recruitment.roll_batch(model, String(entry.id))


static func _run_weather(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	return _weather_pray(model, String(entry.id), target)


static func _run_charge(model: RefCounted, entry: Dictionary, _target: String) -> Dictionary:
	return _add_charges(model.state, String(entry.id), CHARGE_EFFECTS[entry.use_kind])


static func _gate_supply(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	return Supplies.gate(model, String(entry.id), target)


static func _run_supply(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	return Supplies.apply(model, String(entry.id), target)


static func _gate_spoil(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	if target.is_empty(): return {"reason":GameText.npc_interactions("spoil.hint")}
	var gate := _gate_gift(model, entry, target)
	if not gate.is_empty(): return gate
	var s: Dictionary = model.state
	if BagShop.item_qty(s, entry.id) <= 1 or BagShop.is_item_locked(s, entry.id) or BagShop.is_curio_displayed(s, entry.id):
		return {"reason":GameText.npc_interactions("spoil.reserve")}
	var row := CampNpcs.entry_row(s, target)
	if row.bond >= CampNpcs.BOND_THRESHOLDS.back(): return {"reason":GameText.npc_interactions("spoil.max")}
	if row.spoil_day >= model.journey_day(): return {"reason":GameText.npc_interactions("spoil.daily")}
	return {}

static func _give_spoil(model: RefCounted, entry: Dictionary, target: String) -> Dictionary:
	var npc := CampNpcs.npc_of(target)
	var row := CampNpcs.entry_row(model.state, target)
	var value := CampNpcs.UiCatalog.spoil_value(entry.id, npc.group)
	var gain := mini(value.gain, int(CampNpcs.BOND_THRESHOLDS.back()) - int(row.bond))
	BagShop.remove_item(model.state, entry.id, 1)
	row.met = true
	row.bond += gain
	row.gifts += 1
	row.spoil_day = model.journey_day()
	CampNpcs.ensure_state(model.state).entries[target] = row
	Codex.sync_from_progress(model.state)
	return {"ok":true, "note":GameText.npc_interactions("spoil.sent") % [entry.name, npc.name]}

static func _handler(entry: Dictionary) -> Dictionary:
	if entry.get("category") == "spoils": return {"run":_give_spoil, "gate":_gate_spoil}
	var effect := ItemEffects.spec(String(entry.get("use_kind", "")))
	return _handlers.get(effect.get("handler", ""), {})


static func availability(model: RefCounted, item_id: String, target: String) -> Dictionary:
	if item_id == Supplies.MEDKIT:
		return {"ok": false, "reason": CopyCatalog.FEEDBACK["item_missing"], "code": &"bag_shop.item_missing",
			"args": [], "cost": 0, "gold_cost": 0}
	var entry := BagShop.item_def(item_id)
	var outcome: Dictionary
	if entry.is_empty():
		outcome = {"code": &"bag_shop.item_missing"}
	elif BagShop.item_qty(model.state, item_id) <= 0 and not (ItemEffects.spec(String(entry.get("use_kind", ""))).get("handler", "") == "supply" and (target == "cancel" or target.ends_with(":cancel"))):
		outcome = {"reason": CopyCatalog.FEEDBACK["item_missing"]}
	else:
		var handler := _handler(entry)
		if handler.is_empty():
			outcome = {"reason": CopyCatalog.FEEDBACK["item_not_usable"]}
		elif handler.has("gate"):
			outcome = handler.gate.call(model, entry, target)
		else:
			outcome = {}
	var reason := String(outcome.get("reason", ""))
	var code := StringName(outcome.get("code", &""))
	return {"ok": reason.is_empty() and code == &"", "reason": reason, "code": code,
		"args": outcome.get("args", []), "cost": 0, "gold_cost": 0}


static func apply(model: RefCounted, item_id: String, target: String) -> Dictionary:
	var gate := availability(model, item_id, target)
	if not gate.ok:
		if not gate.code.is_empty():
			gate.reason = CopyCatalog.action_reason(gate.code, gate.args)
		return gate
	var def := BagShop.item_def(item_id)
	var result: Dictionary = _handler(def).run.call(model, def, target)
	if result.ok:
		var stats: Dictionary = model.state.inventory.stats
		stats.used_total = int(stats.get("used_total", 0)) + int(result.get("used", 1))
		result.erase("used")
		if def.use_kind == "gift_npc" or def.category == "spoils":
			model._check_achievements()
		model.notify_message(result.note)
		model.notify_changed()
	return result


static func _open_wood(model: RefCounted, def: Dictionary, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var item_id := String(def.id)
	var batch := clampi(int(target) if target.is_valid_int() else 1, 1, BagShop.item_qty(state, item_id))
	var gain := BagShop.effect_amount(def, int(state.camp)) * batch
	BagShop.remove_item(state, item_id, batch)
	state.wood = int(state.wood) + gain
	model._ledger("in", "shop", 0, gain, GameText.interface("bag_item_use.open_wood") % [String(def.name), batch])
	var note := GameText.interface("bag_item_use.open_wood.note") % [String(def.name), batch, gain]
	return {"ok": true, "used": batch, "note": note}


static func _open_materials(model: RefCounted, def: Dictionary, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var item_id := String(def.id)
	var batch := clampi(int(target) if target.is_valid_int() else 1, 1, BagShop.item_qty(state, item_id))
	var each := BagShop.effect_amount(def, int(state.camp)) * batch
	BagShop.remove_item(state, item_id, batch)
	for mk: String in ["iron", "hide", "dust", "ash", "amber"]:
		model._add_material(mk, each)
	var note := GameText.interface("bag_item_use.open_materials.note") % [String(def.name), batch, each]
	return {"ok": true, "used": batch, "note": note}


static func _harvest_factors(model: RefCounted, cal_ctx: Dictionary) -> Dictionary:
	var state: Dictionary = model.state
	var keepsake_bonuses := CampNpcs.Keepsakes.total_bonuses(state)
	var curio_bonuses: Dictionary = BagShop.curio_display_bonuses(state, cal_ctx).bonuses
	var climate: Dictionary = cal_ctx.get("blessing", {}) if cal_ctx.get("blessing") is Dictionary else {}
	var factions := CampNpcs.faction_blessings(state)
	var charm := CampNpcs.active_charm(state, model.journey_day())
	var factors := CampProduction.production_factors(state, climate, factions, charm, keepsake_bonuses, cal_ctx)
	var harvest_mult := 1.0 + float(keepsake_bonuses.get("sandglass_bonus", 0.0)) + float(curio_bonuses.get("sandglass_bonus", 0.0))
	return {
		"gold": float(factors.gold) * harvest_mult,
		"wood": float(factors.wood) * harvest_mult,
		"material": float(factors.material) * harvest_mult,
	}


static func _camp_harvest(model: RefCounted, def: Dictionary, _target: String) -> Dictionary:
	var state: Dictionary = model.state
	BagShop.remove_item(state, String(def.id), 1)
	var is_brew := String(def.use_kind) == "seasonal_brew"
	var seconds := 1200.0 if is_brew else float(BagShop.SANDGLASS_SECONDS)
	var periods := int(floor(seconds / Data.CAMP_PERIOD))
	var camp := maxi(1, int(state.camp))
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	var mult := _harvest_factors(model, cal_ctx)
	var gold_gain := int(round(float(periods * Data.camp_gold(camp)) * float(mult.gold)))
	var wood_gain := int(round(float(periods * Data.camp_wood(camp)) * float(mult.wood)))
	state.gold = int(state.gold) + gold_gain
	state.wood = int(state.wood) + wood_gain
	var ledger_note := GameText.interface("bag_item_use.camp_harvest.ledger_note") if is_brew else GameText.interface("bag_item_use.camp_harvest.ledger_note_2")
	model._ledger("in", "camp", gold_gain, wood_gain, ledger_note)
	if is_brew:
		var charms: Dictionary = state.inventory.charms
		var f_before := int(charms.get("fortune_wins", 0))
		charms["fortune_wins"] = mini(BagShop.MAX_CHARM_WINS, f_before + 2)
		var f_added := int(charms.fortune_wins) - f_before
		var charm_note := (GameText.interface("bag_item_use.camp_harvest.charm_note") % f_added) if f_added > 0 else ""
		var brew_note := GameText.interface("bag_item_use.camp_harvest.brew_note") % [String(def.name), gold_gain, wood_gain, charm_note]
		return {"ok": true, "note": brew_note}

	var mat_ticks := int(floor(float(periods) / float(Data.MATERIAL_EVERY_N_CAMP_TICKS)))
	var mat_mult := float(mult.material)
	var m_parts: Array[String] = []
	var lines: Dictionary = Data.material_lines(state.roster, camp)
	for mid in lines:
		if String(mid) == "wood":
			continue
		var inc := int(lines[mid])
		if inc > 0 and mat_ticks > 0:
			var m_amt := maxi(1, int(round(float(inc * mat_ticks) * mat_mult)))
			model._add_material(String(mid), m_amt)
			m_parts.append("%s +%d" % [Data.material_name(String(mid)), m_amt])
	var tail := (CopyFormat.META_SPACE + "、".join(m_parts)) if not m_parts.is_empty() else ""
	var note := GameText.interface("bag_item_use.camp_harvest.note") % [gold_gain, wood_gain, tail]
	return {"ok": true, "note": note}


static func _reroll_talent(model: RefCounted, item_id: String, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var member: Dictionary = model.member_by_id(target)
	BagShop.remove_item(state, item_id, 1)
	var entry: Dictionary = model.talent_of(target)
	var attempt := int(entry.get("attempt", 0)) + 1
	var rolled := Recruitment.roll_talent(state, target, attempt, int(state.camp))
	entry["attempt"] = attempt
	entry["hp"] = float(rolled.hp)
	entry["atk"] = float(rolled.atk)
	entry["spd"] = float(rolled.spd)
	member["talent"] = {"hp": float(rolled.hp), "atk": float(rolled.atk), "spd": float(rolled.spd)}
	var hname := String(model.hero_of(target).get("name", target))
	var note := GameText.interface("bag_item_use.reroll_talent.note") % [hname, float(rolled.hp), float(rolled.atk), float(rolled.spd)]
	return {"ok": true, "note": note}


static func _gift_npc(model: RefCounted, def: Dictionary, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var item_id := String(def.id)
	var npc := CampNpcs.npc_of(target)
	BagShop.remove_item(state, item_id, 1)
	var row := CampNpcs.entry_row(state, target)
	row["met"] = true
	var gain := int(def.get("bond_gain", 30))
	var in_season_gift := false
	var in_weather_gift := false
	var w_bonus_key := String(def.get("weather_bonus", ""))
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	if int(def.get("artisan_bond_gain", 0)) > 0 and BagShop.is_artisan_npc(target):
		gain = int(def.artisan_bond_gain)
	elif not w_bonus_key.is_empty() and int(def.get("weather_bond_gain", 0)) > 0 and BagShop.CalendarModel.weather_resonance_matched(cal_ctx, w_bonus_key):
		gain = int(def.weather_bond_gain)
		in_weather_gift = true
	elif int(def.get("season", -1)) >= 0 and int(def.get("season", -1)) == BagShop.current_season_for_state(state) and int(def.get("season_bond_gain", 0)) > 0:
		gain = int(def.season_bond_gain)
		in_season_gift = true
	var b_mult := 1.0 + float(CampNpcs.Keepsakes.total_bonuses(state).get("bond_gain", 0.0)) + float((BagShop.curio_display_bonuses(state, cal_ctx).bonuses as Dictionary).get("bond_gain", 0.0))
	var is_bday := CampNpcs.Stories.is_birthday(target, model.journey_day())
	if is_bday:
		b_mult *= 1.5
	if b_mult > 1.001:
		gain = int(round(float(gain) * b_mult))
	var before_lv := CampNpcs.bond_level_for(int(row.get("bond", 0)))
	row["bond"] = mini(9999, int(row.get("bond", 0)) + gain)
	row["gifts"] = int(row.get("gifts", 0)) + 1
	if CampNpcs.Romance.is_romanceable(target) and before_lv >= CampNpcs.Romance.UNLOCK_BOND_LEVEL:
		var rom_add := (7 if in_season_gift else 4) + (4 if is_bday else 0)
		row["romance"] = clampi(int(row.get("romance", 0)) + rom_add, 0, CampNpcs.Romance.MAX_ROMANCE)
	CampNpcs.ensure_state(state).entries[target] = row
	var after_lv := CampNpcs.bond_level_for(int(row.bond))
	Codex.sync_from_progress(state)
	var ks_hint: String = CopyCatalog.FEEDBACK["gift_can_claim_keepsake"] if (after_lv >= CampNpcs.Keepsakes.REQUIRED_BOND_LEVEL and CampNpcs.Keepsakes.can_claim_for(state, target, after_lv)) else ""
	var extra_note := GameText.interface("bag_item_use.gift_npc.weather_rain") if in_weather_gift else ("，恰逢生辰分外欢喜" if is_bday else (GameText.interface("bag_item_use.gift_npc.lv_note_2") if in_season_gift else ""))
	var lv_note := (GameText.interface("bag_item_use.gift_npc.lv_note") % [after_lv, CampNpcs.bond_title(after_lv), ks_hint]) if after_lv > before_lv else extra_note
	var note: String = CopyCatalog.FEEDBACK["gift_sent_fmt"] % [String(def.name), String(npc.name), lv_note]
	return {"ok": true, "note": note}


static func _regift_trinket(model: RefCounted, def: Dictionary, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var item_id := String(def.id)
	var active_occ := String(model._camp_hub_context().get("occasion_id", ""))
	var eval := CampNpcs.Trinkets.evaluate_regift(state, item_id, target, active_occ)
	if not bool(eval.get("ok", false)):
		return {"ok": false}
	BagShop.remove_item(state, item_id, 1)
	var row := CampNpcs.entry_row(state, target)
	var before_lv := CampNpcs.bond_level_for(int(row.get("bond", 0)))
	var b_mult := 1.0 + float(CampNpcs.Keepsakes.total_bonuses(state).get("bond_gain", 0.0)) + float((BagShop.curio_display_bonuses(state).bonuses as Dictionary).get("bond_gain", 0.0))
	var is_bday := CampNpcs.Stories.is_birthday(target, model.journey_day())
	if is_bday:
		b_mult *= 1.5
	var gain := int(round(float(int(eval.bond_gain)) * b_mult))
	var rom_gain := int(eval.get("romance_gain", 0)) + (4 if (is_bday and CampNpcs.Romance.is_romanceable(target) and before_lv >= CampNpcs.Romance.UNLOCK_BOND_LEVEL) else 0)
	row["met"] = true
	row["bond"] = mini(9999, int(row.get("bond", 0)) + gain)
	row["gifts"] = int(row.get("gifts", 0)) + 1
	if rom_gain > 0 and CampNpcs.Romance.is_romanceable(target):
		row["romance"] = clampi(int(row.get("romance", 0)) + rom_gain, 0, CampNpcs.Romance.MAX_ROMANCE)
	CampNpcs.ensure_state(state).entries[target] = row
	Codex.sync_from_progress(state)
	var npc := CampNpcs.npc_of(target)
	var after_lv := CampNpcs.bond_level_for(int(row.bond))
	var rel := String(eval.relation)
	var warmth_tag := "礼轻情重"
	match rel:
		"festival_match":
			warmth_tag = "佳节同庆"
		"festival_regular":
			warmth_tag = "应景雅意"
		"favorite", "fav":
			warmth_tag = "正合心意"
		"self", "return":
			warmth_tag = "物归原主"
	var extras: Array[String] = [warmth_tag]
	if is_bday:
		extras.append("生辰喜礼")
	if rom_gain > 0:
		extras.append("心生欢喜")
	if after_lv > before_lv:
		extras.append("升至%s" % CopyFormat.quote(CampNpcs.bond_title(after_lv)))
	var note := "将%s转赠予%s（%s）：%s" % [CopyFormat.quote(String(def.name)), String(npc.get("name", target)), CopyFormat.join_meta(extras), String(eval.line)]
	return {
		"ok": true,
		"verb": "gift",
		"note": note,
		"npc_id": target,
		"relation": rel,
		"line": String(eval.line),
		"reaction_line": String(eval.line),
		"bond_delta": gain,
		"bond_gain": gain,
		"romance_gain": rom_gain,
		"leveled_up": after_lv > before_lv,
		"wish_hit": rel in ["favorite", "fav", "self", "return", "festival_match"],
		"play_tag": warmth_tag,
	}


static func _propose_npc(model: RefCounted, _def: Dictionary, target: String) -> Dictionary:
	var res := NeighborInteraction.apply(model, target, "marry")
	if not bool(res.get("ok", false)):
		return {"ok": false}
	var npc := CampNpcs.npc_of(target)
	var knot_name := String(Glossary.ITEMS.get("red_string_knot", "同心红线结"))
	res["note"] = "向%s献上%s，举办营地祝言结为伴侣！" % [String(npc.get("name", target)), CopyFormat.quote(knot_name)]
	return res


static func _seasonal_hearth(model: RefCounted, def: Dictionary, _target: String) -> Dictionary:
	var state: Dictionary = model.state
	var item_id := String(def.id)
	BagShop.remove_item(state, item_id, 1)
	var camp := maxi(1, int(state.camp))
	var wood_gain := maxi(24, int(round(float(BagShop.wood_bundle_amount(camp)) * 0.5)))
	state.wood = int(state.wood) + wood_gain
	var mats := ["iron", "hide", "dust", "ash", "amber"]
	var m_idx := absi(int(state.get("seed", 0)) + int(state.inventory.stats.get("used_total", 0)) * 7 + model.journey_day()) % mats.size()
	var mat_a: String = mats[m_idx]
	var mat_b: String = mats[(m_idx + 2) % mats.size()]
	model._add_material(mat_a, 3)
	model._add_material(mat_b, 3)
	model._ledger("in", "camp", 0, wood_gain, GameText.interface("bag_item_use.seasonal_hearth"))
	var charms: Dictionary = state.inventory.charms
	var e_before := int(charms.get("edict_wins", 0))
	charms["edict_wins"] = mini(BagShop.MAX_CHARM_WINS, e_before + 2)
	var e_added := int(charms.edict_wins) - e_before
	var edict_note := (GameText.interface("bag_item_use.seasonal_hearth.edict_note") % e_added) if e_added > 0 else ""
	var note := GameText.interface("bag_item_use.seasonal_hearth.note") % [String(def.name), wood_gain, Data.material_name(mat_a), Data.material_name(mat_b), edict_note]
	return {"ok": true, "note": note}


static func _grant_weather_yield(model: RefCounted, weather_tag: String, tier: int, batch: int, ledger_note: String) -> Dictionary:
	var state: Dictionary = model.state
	var spec := BagShop.weather_pray_yield(maxi(1, int(state.camp)), weather_tag, tier)
	var g_add := int(spec.gold) * batch
	var w_add := int(spec.wood) * batch
	var w_label := GameText.interface("bag_item_use.weather_pray.w_label_2") if String(spec.kind) == "rain" else (GameText.interface("bag_item_use.weather_pray.w_label_3") if String(spec.kind) == "snow" else GameText.interface("bag_item_use.weather_pray.w_label_4"))
	state.gold = int(state.gold) + g_add
	if w_add > 0:
		state.wood = int(state.wood) + w_add
	var grant_parts: Array[String] = [GameText.interface("bag_item_use.weather_pray") % g_add]
	if w_add > 0:
		grant_parts.append(GameText.interface("bag_item_use.weather_pray_2") % w_add)
	var mats: Dictionary = spec.mats
	for mk in mats:
		var ma := int(mats[mk]) * batch
		model._add_material(String(mk), ma)
		grant_parts.append("%s +%d" % [Data.material_name(String(mk)), ma])
	model._ledger("in", "camp", g_add, w_add, ledger_note % w_label if ledger_note.contains("%s") else ledger_note)
	return {"w_label": w_label, "grant_text": CopyFormat.join_meta(grant_parts)}


static func _weather_pray(model: RefCounted, item_id: String, target: String) -> Dictionary:
	var state: Dictionary = model.state
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	var weather_tag := String(cal_ctx.get("weather_category", "sunny"))
	var batch := 1
	var have_w := BagShop.item_qty(state, item_id)
	if target.is_valid_int():
		batch = clampi(int(target), 1, have_w)
	elif target.contains(":"):
		weather_tag = target.get_slice(":", 0).strip_edges().to_lower()
		var b_str := target.get_slice(":", 1).strip_edges()
		batch = clampi(int(b_str) if b_str.is_valid_int() else 1, 1, have_w)
	elif not target.is_empty():
		weather_tag = target.strip_edges().to_lower()
	BagShop.remove_item(state, item_id, batch)
	var granted := _grant_weather_yield(model, weather_tag, 1, batch, GameText.interface("bag_item_use.weather_pray_3") % [batch, "%s"])
	var w_label := String(granted.w_label)
	var note := GameText.interface("bag_item_use.weather_pray.note") % [batch, w_label, String(granted.grant_text)]
	return {"ok": true, "used": batch, "note": note, "weather_label": w_label}


static func _weather_hearth(model: RefCounted, def: Dictionary, _target: String) -> Dictionary:
	var state: Dictionary = model.state
	BagShop.remove_item(state, String(def.id), 1)
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	var boosted := BagShop.CalendarModel.weather_resonance_matched(cal_ctx, String(def.get("weather_bonus", "snow_frost")))
	var periods := int(floor(900.0 / Data.CAMP_PERIOD))
	var camp := maxi(1, int(state.camp))
	var mult := _harvest_factors(model, cal_ctx)
	var boost_mult := 1.40 if boosted else 1.0
	var gold_gain := int(round(float(periods * Data.camp_gold(camp)) * float(mult.gold) * boost_mult))
	var wood_gain := int(round(float(periods * Data.camp_wood(camp)) * float(mult.wood) * boost_mult))
	state.gold = int(state.gold) + gold_gain
	state.wood = int(state.wood) + wood_gain
	model._ledger("in", "camp", gold_gain, wood_gain, GameText.interface("bag_item_use.weather_hearth.ledger"))
	var boost_tag := GameText.interface("bag_item_use.weather_hearth.boost_tag") if boosted else ""
	var note := GameText.interface("bag_item_use.weather_hearth.note") % [String(def.name), boost_tag, gold_gain, wood_gain, ""]
	return {"ok": true, "note": note, "boosted": boosted}


static func _weather_stargaze(model: RefCounted, def: Dictionary, _target: String) -> Dictionary:
	var state: Dictionary = model.state
	BagShop.remove_item(state, String(def.id), 1)
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	var boosted := BagShop.CalendarModel.weather_resonance_matched(cal_ctx, String(def.get("weather_bonus", "night_celestial")))
	var pct := 70 if boosted else 35
	var cap := Data.METAL_CAP
	var metal_text := GameText.interface("bag_item_use.weather_stargaze.metal_full")
	var gained := 0
	if int(state.get("metals", 0)) < cap:
		var add_clock := float(Data.METAL_PERIOD) * (float(pct) / 100.0)
		var next_clock := float(state.get("metal_clock", 0.0)) + add_clock
		var space := maxi(0, cap - int(state.get("metals", 0)))
		gained = mini(space, floori(next_clock / float(Data.METAL_PERIOD)))
		state.metal_clock = 0.0 if gained >= space else (next_clock - float(gained) * float(Data.METAL_PERIOD))
		if gained > 0:
			Rewards.credit(state, model.ledger, {"metals": gained}, "metal_clock", {"day": model.journey_day()})
			model._check_achievements()
			metal_text = GameText.interface("bag_item_use.weather_stargaze.metal_done") % [pct, gained]
		else:
			metal_text = GameText.interface("bag_item_use.weather_stargaze.metal_prog") % pct
	var charms: Dictionary = state.inventory.charms
	var e_before := int(charms.get("edict_wins", 0))
	var e_gain := 2 if boosted else 1
	charms["edict_wins"] = mini(BagShop.MAX_CHARM_WINS, e_before + e_gain)
	var e_added := int(charms.edict_wins) - e_before
	var edict_note := (GameText.interface("bag_item_use.weather_stargaze.edict_note") % e_added) if e_added > 0 else ""
	var boost_tag := GameText.interface("bag_item_use.weather_stargaze.boost_tag") if boosted else ""
	var note := GameText.interface("bag_item_use.weather_stargaze.note") % [String(def.name), boost_tag, metal_text, edict_note]
	return {"ok": true, "note": note, "boosted": boosted, "metals_gained": gained}


static func _weather_talisman(model: RefCounted, def: Dictionary, _target: String) -> Dictionary:
	var state: Dictionary = model.state
	BagShop.remove_item(state, String(def.id), 1)
	var cal_ctx := BagShop.CalendarModel.context_of(model)
	var weather_tag := String(cal_ctx.get("weather_category", "sunny"))
	var granted := _grant_weather_yield(model, weather_tag, 2, 1, GameText.interface("bag_item_use.weather_talisman.ledger"))
	var w_label := String(granted.w_label)
	var next_mode := "sunny"
	if "calendar" in model and model.calendar != null:
		var today_day := int(cal_ctx.get("day", model.journey_day()))
		model.calendar.clear_expired_prayer(today_day)
		next_mode = "rainy" if String(model.calendar.prayer_mode) == "sunny" else "sunny"
		model.calendar.set_weather_prayer(next_mode, today_day)
	var pray_label := GameText.interface("bag_item_use.weather_talisman.pray_rainy" if next_mode == "rainy" else "bag_item_use.weather_talisman.pray_sunny")
	var note := GameText.interface("bag_item_use.weather_talisman.note") % [String(def.name), w_label, String(granted.grant_text), pray_label]
	return {"ok": true, "note": note, "prayer_mode": next_mode}
