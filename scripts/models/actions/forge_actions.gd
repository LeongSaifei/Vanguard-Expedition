class_name ForgeActions
extends RefCounted
## Domain ActionRegistry handlers for Forge Workshop actions (smelting, inscriptions, doctrines, oils).

const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const ForgeOperations = preload("res://scripts/models/workshop/forge_operations.gd")

const DOMAIN := &"forge"
const ACTIONS: Array[String] = [
	"forge_smelt",
	"forge_cancel_smelt",
	"forge_craft_inscription",
	"forge_upgrade_inscription",
	"forge_equip_inscription",
	"forge_unequip_inscription",
	"forge_salvage_inscription",
	"forge_research",
	"forge_brew_oil",
	"forge_apply_oil",
	"forge_brew_and_apply_oil",
]


static func register(registry: ActionRegistry) -> void:
	registry.register_actions(ACTIONS, Callable(ForgeActions, "availability"), Callable(ForgeActions, "execute"), DOMAIN)


static func availability(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var parts := raw_id.split("@")
	var id := String(parts[0])
	var option := String(parts[1]) if parts.size() > 1 else ""
	var state: Dictionary = model.state
	var reason := ""
	var code: StringName = &""
	var args := []
	var cost := 0
	var gold_cost := 0
	match action:
		"forge_smelt":
			var to_mat := option
			var batches := int(parts[2]) if parts.size() > 2 and String(parts[2]).is_valid_int() else 1
			var quote := ForgeWorkshop.smelt_quote(state, id, to_mat, batches)
			if not bool(quote.ok):
				code = &"forge.invalid_smelting_pair"
			elif quote.busy:
				code = &"forge.busy"
			elif not bool(quote.fits_output):
				code = &"forge.smelt_output_full"
			else:
				cost = int(quote.input)
				gold_cost = int(quote.gold)
				reason = model._missing_workshop_resources(gold_cost, {id: cost})
		"forge_cancel_smelt":
			if not state.forge.has("smelt_job"):
				code = &"forge.no_smelt_job"
		"forge_craft_inscription", "forge_upgrade_inscription", "forge_equip_inscription", "forge_unequip_inscription", "forge_salvage_inscription", "forge_brew_oil", "forge_apply_oil", "forge_brew_and_apply_oil":
			# He01: retired actions always reject without cost or state mutation.
			code = &"action.state_changed"
		"forge_research":
			var lv := ForgeWorkshop.doctrine_level(state, id)
			var r_info := ForgeWorkshop.doctrine_cost(state, id, lv)
			if not ForgeWorkshop.is_active_doctrine(id) or ForgeWorkshop.doctrine_def(id).is_empty():
				code = &"forge.doctrine_missing"
			elif lv >= ForgeWorkshop.MAX_DOCTRINE_LEVEL:
				code = &"forge.doctrine_limit"
			elif int(state.camp) < int(r_info.camp):
				code = &"forge.doctrine_level"
				args = [int(r_info.camp)]
			else:
				gold_cost = int(r_info.gold)
				reason = model._missing_workshop_resources(gold_cost, r_info.mats)
	return {"ok": reason.is_empty() and code == &"", "reason": reason, "code": code, "args": args, "cost": cost, "gold_cost": gold_cost}


static func execute(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var result := availability(model, action, raw_id)
	if not result.ok:
		return result
	var parts := raw_id.split("@")
	var id := String(parts[0])
	var option := String(parts[1]) if parts.size() > 1 else ""
	match action:
		"forge_smelt":
			var batches := int(parts[2]) if parts.size() > 2 and String(parts[2]).is_valid_int() else 1
			result.ok = model.forge_smelt(id, option, batches)
		"forge_cancel_smelt":
			result.ok = ForgeOperations.cancel_smelt(model)
		"forge_craft_inscription":
			result.ok = model.forge_craft_inscription(id)
		"forge_upgrade_inscription":
			result.ok = model.forge_upgrade_inscription(int(id))
		"forge_equip_inscription":
			result.ok = model.forge_equip_inscription(int(id), option)
		"forge_unequip_inscription":
			result.ok = model.forge_equip_inscription(int(id), "")
		"forge_salvage_inscription":
			result.ok = model.forge_salvage_inscription(int(id))
		"forge_research":
			result.ok = model.forge_research(id)
		"forge_brew_oil":
			result.ok = model.forge_brew_oil(id)
		"forge_apply_oil":
			var team: int = PartyRosterRules.team_from_parts(parts, 1)
			result.ok = model.forge_apply_oil(id, team)
		"forge_brew_and_apply_oil":
			var team: int = PartyRosterRules.team_from_parts(parts, 1)
			result.ok = model.forge_brew_and_apply_oil(id, team)
	if not result.ok:
		result["code"] = &"action.state_changed"
		result["args"] = []
	else:
		model._check_achievements()
	return result
