class_name RosterActions
extends RefCounted
## Domain ActionRegistry handlers for roster growth, recruitment, specialization, and party formation.

const Data = preload("res://scripts/models/game_data.gd")

const Recruitment = preload("res://scripts/models/roster/recruitment.gd")
const MemberGrowth = preload("res://scripts/models/roster/member_growth.gd")

const DOMAIN := &"roster"
const ACTIONS: Array[String] = [
	"upgrade",
	"forge",
	"breakthrough",
	"awaken",
	"spec",
	"recruit",
	"talent",
	"party_slot",
	"party",
	"party_assign",
	"squad_switch",
]


static func register(registry: ActionRegistry) -> void:
	registry.register_actions(ACTIONS, Callable(RosterActions, "availability"), Callable(RosterActions, "execute"), DOMAIN)


static func availability(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	return _resolve(model, action, raw_id, false)


static func execute(model: RefCounted, action: String, raw_id: String) -> Dictionary:
	var result := _resolve(model, action, raw_id, true)
	if result.ok:
		model._check_achievements()
	return result


static func _resolve(model: RefCounted, action: String, raw_id: String, apply: bool) -> Dictionary:
	var parts := raw_id.split("@")
	var id := String(parts[0])
	var option := String(parts[1]) if parts.size() > 1 else ""
	if action in MemberGrowth.ACTIONS:
		if apply:
			return MemberGrowth.execute(model, action, id, option)
		return MemberGrowth.offer(model, action, id, option, model.member_by_id(id))
	var reason := ""
	var code: StringName = &""
	var args := []
	var cost := 0
	match action:
		"recruit":
			return Recruitment.recruit_offer(model, id, apply)
		"talent":
			cost = Recruitment.refresh_price(model, Data.TALENT_REFRESH_COST)
			if model.hero_of(id).is_empty():
				code = &"roster.member_missing"
			elif not model.member_by_id(id).is_empty():
				code = &"roster.talent_locked"
				args = [String(model.hero_of(id).name)]
			elif cost > 0 and int(model.state.gold) < cost:
				code = &"resource.gold_shortfall"
				args = [(cost - int(model.state.gold))]
			elif apply and not model.refresh_talent(id):
				code = &"action.state_changed"
		"party_slot":
			var team := PartyRosterRules.team_from_parts(parts, 2)
			var slot := int(option) if option.is_valid_int() else -1
			reason = PartyRosterRules.set_party_slot(model, id, team, slot, apply)
		"party":
			var team := PartyRosterRules.team_from_parts(parts, 1)
			reason = PartyRosterRules.toggle_party(model, id, team, apply)
		"party_assign":
			var dst_team := int(option) if option.is_valid_int() else -1
			var dst_slot := int(parts[2]) if parts.size() > 2 and String(parts[2]).is_valid_int() else -1
			reason = PartyRosterRules.resolve_assignment(model, id, dst_team, dst_slot, apply)
		"squad_switch":
			reason = preload("res://scripts/models/roster/squad_presets.gd").switch_to(model, int(id) if raw_id in ["0", "1", "2"] else -1, apply)
	return {"ok": reason.is_empty() and code == &"", "reason": reason, "code": code, "args": args, "cost": cost, "gold_cost": 0}
