extends RefCounted
## The selected preset is edited through state.party and state.formations.
const Formations = preload("res://scripts/services/save_validation/formations.gd")


static func capture(party: Array, formations: Dictionary) -> Dictionary:
	if party.is_empty():
		return {}
	var maps := {}
	for key in formations:
		var cells := {}
		for id in party:
			if formations[key].has(id):
				cells[id] = formations[key][id].duplicate()
		if not cells.is_empty():
			maps[key] = cells
	return {"party": party.duplicate(), "formations": maps}


static func valid(preset: Variant, slots: Dictionary, cap: int) -> bool:
	if not preset is Dictionary:
		return false
	if preset.is_empty():
		return true
	if preset.size() != 2 or not preset.get("party") is Array or not preset.get("formations") is Dictionary:
		return false
	var ids: Array = preset.party
	if ids.is_empty() or ids.size() > cap:
		return false
	var owned := {}
	for id in ids:
		if not id is String or not slots.has(id) or owned.has(id):
			return false
		owned[id] = true
	if Formations._formations_block(preset.formations, true, owned) == null:
		return false
	for cells: Dictionary in preset.formations.values():
		var occupied := {}
		for id in cells:
			var pos := Vector2i(int(cells[id][0]), int(cells[id][1]))
			if not owned.has(id) or occupied.has(pos):
				return false
			occupied[pos] = true
	return true


static func switch_to(model: RefCounted, index: int, apply: bool) -> String:
	var state: Dictionary = model.state
	if model.expedition_party_locked(0):
		return PartyRosterRules.lock_reason(0)
	var presets: Array = state.get("squad_presets", [])
	var current := int(state.get("squad_index", 0))
	if presets.size() != 3 or index < 0 or index >= 3 or current < 0 or current >= 3:
		return GameText.battle_ui("expedition_dual_roster.emit_assign")
	if current == index:
		return ""
	var owned := {}
	for member in state.roster:
		owned[member.id] = true
	var outgoing := capture(state.party, state.get("formations", {}))
	if not valid(presets[index], owned, model.party_cap()) or not valid(outgoing, owned, model.party_cap()):
		return GameText.battle_ui("expedition_dual_roster.emit_assign")
	if apply:
		var incoming: Dictionary = outgoing if presets[index].is_empty() else presets[index]
		presets[current] = outgoing
		state.party = incoming.get("party", []).duplicate()
		state.formations = incoming.get("formations", {}).duplicate(true)
		state.squad_index = index
		if state.has("five_class"):
			model.sync_profiles()
		model._notify_party_changed(0)
	return ""
