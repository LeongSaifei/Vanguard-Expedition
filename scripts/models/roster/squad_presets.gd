extends RefCounted
## The selected preset is edited through state.party and state.formations.
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const Tx = preload("res://scripts/models/actions/progression_transactions.gd")
const Formations = preload("res://scripts/services/save_validation/formations.gd")


static func capture(party: Array, formations: Dictionary, loadout: Dictionary = {}) -> Dictionary:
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
	var result := {"party": party.duplicate(), "formations": maps}
	var gear := {}
	for id: String in party:
		if loadout.has(id): gear[id] = loadout[id].duplicate()
	if not gear.is_empty(): result.gear = gear
	return result


static func valid(preset: Variant, slots: Dictionary, cap: int) -> bool:
	if not preset is Dictionary:
		return false
	if preset.is_empty():
		return true
	if preset.size() != (3 if preset.has("gear") else 2) or not preset.get("party") is Array or not preset.get("formations") is Dictionary:
		return false
	var ids: Array = preset.party
	if ids.is_empty() or ids.size() > cap:
		return false
	var owned := {}
	for id in ids:
		if not id is String or not slots.has(id) or owned.has(id):
			return false
		owned[id] = true
	var loadout: Variant = preset.get("gear", {})
	if not loadout is Dictionary: return false
	var used := {}
	for id in loadout:
		if not owned.has(id) or not loadout[id] is Dictionary: return false
		for slot in loadout[id]:
			var uid: Variant = loadout[id][slot]
			if slot not in Gear.SLOTS or not uid is String or uid.length() > 16: return false
			if uid.is_empty(): continue
			if used.has(uid) or not uid.is_valid_int() or int(uid) < 1: return false
			used[uid] = true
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


# Presets store references, never copies of the equipment. A missing or busy
# piece leaves that slot untouched, including when its owner is on the bench.
static func _restore(model: RefCounted, preset: Dictionary) -> void:
	var f: Dictionary = model.state.five_class
	var busy := Tx.occupied(f)
	busy.merge(f.get("progression", {}).get("pending", {}))
	var loadout: Dictionary = preset.get("gear", {})
	for id: String in loadout:
		if not f.members.has(id): continue
		var items: Dictionary = f.members[id].items
		for slot: String in loadout[id]:
			var uid: String = loadout[id][slot]
			var old: String = items[slot]
			if uid == old or busy.has(old) or busy.has(uid): continue
			if f.inventory.get(old, {}).get("locked", false): continue
			if not uid.is_empty() and (not f.inventory.has(uid) or f.inventory[uid].get("locked", false)): continue
			var base := id + "@" + slot
			var check: Dictionary = model.availability("five_remove", base) if uid.is_empty() else model.availability("five_wear", base + "@" + uid)
			if check.ok: items[slot] = uid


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
	var loadout := {}
	var members: Dictionary = state.get("five_class", {}).get("members", {})
	for id: String in state.party:
		if members.has(id): loadout[id] = members[id].items
	var outgoing := capture(state.party, state.get("formations", {}), loadout)
	if not valid(presets[index], owned, model.party_cap()) or not valid(outgoing, owned, model.party_cap()):
		return GameText.battle_ui("expedition_dual_roster.emit_assign")
	if apply:
		var incoming: Dictionary = outgoing if presets[index].is_empty() else presets[index]
		presets[current] = outgoing
		state.party = incoming.get("party", []).duplicate()
		state.formations = incoming.get("formations", {}).duplicate(true)
		state.squad_index = index
		if state.has("five_class"):
			_restore(model, incoming)
			model.sync_profiles()
		model._notify_party_changed(0)
	return ""
