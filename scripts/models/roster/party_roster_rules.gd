class_name PartyRosterRules
extends RefCounted
## Party capacity, budget, cross-team assignment/swap, lock, and per-map formation persistence rules.
## Pure static operations on GameModel + state (zero RefCounted back-references).

const Data = preload("res://scripts/models/game_data.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


static func team_from_parts(parts: PackedStringArray, index: int) -> int:
	if parts.size() <= index:
		return 0
	var raw := String(parts[index])
	if not raw.is_valid_int():
		return 0
	return 0 if raw == "0" else -2


static func party_key(team := 0) -> String:
	return String(Data.PARTY_KEYS[clampi(team, 0, Data.EXPEDITION_TEAMS - 1)])


static func party_of(state: Dictionary, team := 0) -> Array:
	if team != 0: return []
	var ids: Array = state.get(party_key(team), [])
	return ids


static func team_label(team: int) -> String:
	return Glossary.team_name(team)


static func lock_reason(team: int) -> String:
	return CopyCatalog.FEEDBACK["team_locked_fmt"] % team_label(team)


static func available_members(state: Dictionary, team := 0) -> Array:
	var other := party_of(state, 1 - team) if Data.EXPEDITION_TEAMS > 1 else []
	var rows: Array = []
	for member in state.roster:
		var mid := String(member.get("id", ""))
		if other.has(mid):
			continue
		rows.append(mid)
	return rows


static func team_of_member(state: Dictionary, id: String) -> int:
	for team in Data.EXPEDITION_TEAMS:
		if party_of(state, team).has(id):
			return team
	return -1


static func ids_cost(model: RefCounted, ids: Array) -> int:
	var total := 0
	for id in ids:
		var member: Dictionary = model.member_by_id(String(id))
		if not member.is_empty():
			total += Data.member_cost(member)
	return total


## 五职业读档保留已招募的超编成员，由开战校验提示手动调整。旧模式仍按容量和预算恢复。
static func restore_parties(model: RefCounted) -> void:
	var state: Dictionary = model.state
	var roster: Array = state.get("roster", [])
	var claimed := {}
	var capacity: int = model.party_cap()
	var budget: int = model.party_budget()
	for team in Data.EXPEDITION_TEAMS:
		var key := party_key(team)
		var kept: Array = []
		var cost := 0
		for raw_id in state.get(key, []):
			var id := String(raw_id)
			if claimed.has(id):
				continue
			var member: Dictionary = model.member_by_id(id)
			if member.is_empty():
				continue
			claimed[id] = true
			cost += Data.member_cost(member)
			if kept.size() < capacity and (state.has("five_class") or cost <= budget or kept.is_empty()):
				kept.append(id)
		if team == 0 and kept.is_empty() and not roster.is_empty():
			var first_id := String(roster[0].get("id", ""))
			claimed[first_id] = true
			kept.append(first_id)
		state[key] = kept


static func party_cost_of(model: RefCounted, team := 0) -> int:
	return ids_cost(model, party_of(model.state, team))


static func party_cost_delta(model: RefCounted, team: int, id: String) -> int:
	if party_of(model.state, team).has(id):
		return 0
	var member: Dictionary = model.member_by_id(id)
	return 0 if member.is_empty() else Data.member_cost(member)


static func party_cost(model: RefCounted, extra := "") -> int:
	var total := party_cost_of(model, 0)
	if not extra.is_empty() and not party_of(model.state, 0).has(extra):
		var candidate: Dictionary = model.member_by_id(extra)
		if not candidate.is_empty():
			total += Data.member_cost(candidate)
	return total


static func teams_snapshot(model: RefCounted) -> Array:
	var rows: Array = []
	for team in Data.EXPEDITION_TEAMS:
		var ids := party_of(model.state, team)
		rows.append({
			"team": team,
			"label": team_label(team),
			"ids": ids,
			"count": ids.size(),
			"cap": model.party_cap(),
			"locked": model.expedition_party_locked(team),
			"cost": party_cost_of(model, team),
			"budget": model.party_budget(),
		})
	return rows


static func formation_for_map(state: Dictionary, map_id: String) -> Dictionary:
	var key := map_id.strip_edges()
	if key.is_empty():
		return {}
	var formations: Variant = state.get("formations", {})
	if not formations is Dictionary:
		return {}
	var raw: Variant = (formations as Dictionary).get(key, {})
	if not raw is Dictionary:
		return {}
	var out := {}
	for hero_id in raw:
		var pair: Variant = raw[hero_id]
		if hero_id is String and (Data.SLOTS.has(String(hero_id)) or state.get("five_class",{}).get("members",{}).has(hero_id)) and pair is Array and (pair as Array).size() == 2:
			out[String(hero_id)] = Vector2i(int(pair[0]), int(pair[1]))
	return out


static func set_formation_for_map(model: RefCounted, map_id: String, cells: Dictionary) -> void:
	var state: Dictionary = model.state
	var key := map_id.strip_edges()
	if key.is_empty():
		return
	if not state.get("formations") is Dictionary:
		state["formations"] = {}
	var cleaned := {}
	for hero_id in cells:
		var hid := String(hero_id)
		if not Data.SLOTS.has(hid) and not state.get("five_class",{}).get("members",{}).has(hid):
			continue
		var val: Variant = cells[hero_id]
		var col := -1
		var row := -1
		if val is Vector2i:
			col = (val as Vector2i).x
			row = (val as Vector2i).y
		elif val is Array and (val as Array).size() == 2:
			col = int(val[0])
			row = int(val[1])
		if col >= 0 and col <= 31 and row >= 0 and row <= 31:
			cleaned[hid] = [col, row]
	var formations: Dictionary = state["formations"]
	if cleaned.is_empty():
		if not formations.has(key):
			return
		formations.erase(key)
	else:
		if formations.get(key) == cleaned:
			return
		if not formations.has(key) and formations.size() >= Data.MAX_FORMATIONS:
			var first_key := String(formations.keys()[0])
			formations.erase(first_key)
		formations[key] = cleaned
	model.notify_changed()


static func clear_formation_for_map(model: RefCounted, map_id: String) -> void:
	var state: Dictionary = model.state
	var key := map_id.strip_edges()
	if key.is_empty() or not state.get("formations") is Dictionary:
		return
	var formations: Dictionary = state["formations"]
	if not formations.has(key):
		return
	formations.erase(key)
	model.notify_changed()


static func can_join(model: RefCounted, team: int, id: String, slot := -1) -> Dictionary:
	if team != 0: return {"ok":false, "reason":GameText.interface("party_roster_rules.can_join.reason")}
	if model.expedition_party_locked(team):
		return {"ok": false, "reason": lock_reason(team)}
	var member: Dictionary = model.member_by_id(id)
	if member.is_empty():
		return {"ok": false, "reason": GameText.interface("party_roster_rules.can_join.reason")}
	return _check_join_capacity(model, team, id, slot, member)


static func _check_join_capacity(model: RefCounted, team: int, id: String, slot: int, _member: Dictionary) -> Dictionary:
	var mine := party_of(model.state, team)
	if mine.has(id):
		return {"ok": true, "reason": ""}
	for other in Data.EXPEDITION_TEAMS:
		if other == team:
			continue
		if party_of(model.state, other).has(id):
			return {"ok": false, "reason": GameText.interface("party_roster_rules.check_join_capacity.reason") % team_label(other)}
	var replacing := slot >= 0 and slot < mine.size()
	var cap: int = model.party_cap()
	if not replacing and mine.size() >= cap:
		return {"ok": false, "reason": GameText.interface("party_roster_rules.check_join_capacity.reason_2") % [team_label(team), cap]}
	return {"ok": true, "reason": ""}


## 切换只操作指定队伍。跨队调遣由 assign_member 单独处理。
static func toggle_party(model: RefCounted, id: String, team: int, apply: bool) -> String:
	var check := can_join(model, team, id)
	if not check.ok:
		return String(check.reason)
	var mine := party_of(model.state, team)
	var removing := mine.has(id)
	if removing and team == 0 and mine.size() == 1:
		return GameText.interface("party_roster_rules.toggle_party")
	if apply:
		if removing:
			mine.erase(id)
		else:
			mine.append(id)
		model.state[party_key(team)] = mine
		model._notify_party_changed(team)
	return ""


static func can_assign_member(model: RefCounted, id: String, target_team: int, target_slot := -1) -> Dictionary:
	var member: Dictionary = model.member_by_id(id)
	if member.is_empty():
		return {"ok": false, "reason": GameText.interface("party_roster_rules.can_join.reason"), "mode": ""}
	if target_team < -1 or target_team >= Data.EXPEDITION_TEAMS:
		return {"ok": false, "reason": GameText.interface("party_roster_rules.can_assign_member.reason"), "mode": ""}
	var state: Dictionary = model.state
	var src_team := team_of_member(state, id)
	if target_team == -1:
		if src_team < 0:
			return {"ok": true, "reason": "", "mode": "noop"}
		if model.expedition_party_locked(src_team):
			return {"ok": false, "reason": lock_reason(src_team), "mode": ""}
		if src_team == 0 and party_of(state, 0).size() <= 1:
			return {"ok": false, "reason": GameText.interface("party_roster_rules.can_assign_member.reason_2") % team_label(0), "mode": ""}
		return {"ok": true, "reason": "", "mode": "remove"}
	var cap: int = model.party_cap()
	if target_slot >= cap:
		return {"ok": false, "reason": GameText.interface("party_roster_rules.can_assign_member.reason_3"), "mode": ""}
	if target_team == src_team:
		if model.expedition_party_locked(target_team):
			return {"ok": false, "reason": lock_reason(target_team), "mode": ""}
		return {"ok": true, "reason": "", "mode": "reorder" if target_slot >= 0 else "noop"}
	if model.expedition_party_locked(target_team):
		return {"ok": false, "reason": lock_reason(target_team), "mode": ""}
	var dst := party_of(state, target_team)
	if src_team < 0:
		var replacing := target_slot >= 0 and target_slot < dst.size()
		if not replacing and dst.size() >= cap:
			return {"ok": false, "reason": GameText.interface("party_roster_rules.check_join_capacity.reason_2") % [team_label(target_team), cap], "mode": ""}
		return {"ok": true, "reason": "", "mode": "replace" if replacing else "add"}
	return {"ok": false, "reason": GameText.interface("party_roster_rules.can_join.reason"), "mode": ""}


static func can_swap_teams(model: RefCounted) -> Dictionary:
	if model.expedition_party_locked(0):
		return {"ok": false, "reason": lock_reason(0)}
	if model.expedition_party_locked(1):
		return {"ok": false, "reason": lock_reason(1)}
	if party_of(model.state, 1).is_empty():
		return {"ok": false, "reason": GameText.interface("party_roster_rules.can_swap_teams.reason") % [team_label(1), team_label(0)]}
	return {"ok": true, "reason": ""}


static func party_at_slot(state: Dictionary, id: String, slot: int, team := 0) -> Array:
	var next: Array = party_of(state, team).duplicate()
	var origin := next.find(id)
	if slot >= next.size():
		if origin >= 0:
			next.remove_at(origin)
		next.append(id)
	elif origin >= 0:
		next[origin] = next[slot]
		next[slot] = id
	else:
		next[slot] = id
	return next


static func set_party_slot(model: RefCounted, id: String, team: int, slot: int, apply: bool) -> String:
	if team != 0: return GameText.interface("party_roster_rules.can_join.reason")
	if model.expedition_party_locked(team):
		return lock_reason(team)
	var member: Dictionary = model.member_by_id(id)
	if member.is_empty():
		return GameText.interface("party_roster_rules.can_join.reason")
	if slot < 0 or slot >= model.party_cap():
		return GameText.interface("party_roster_rules.can_assign_member.reason_3")
	var check := _check_join_capacity(model, team, id, slot, member)
	if not check.ok:
		return String(check.reason)
	if apply:
		var next := party_at_slot(model.state, id, slot, team)
		if next != party_of(model.state, team):
			model.state[party_key(team)] = next
			model._notify_party_changed(team)
	return ""


static func assign_member(model: RefCounted, id: String, target_team: int, target_slot := -1) -> bool:
	return resolve_assignment(model, id, target_team, target_slot, true).is_empty()


static func resolve_assignment(model: RefCounted, id: String, target_team: int, target_slot: int, apply: bool) -> String:
	var check := can_assign_member(model, id, target_team, target_slot)
	if not apply or not check.ok:
		return String(check.reason)
	var mode := String(check.get("mode", ""))
	if mode == "noop":
		return ""
	var state: Dictionary = model.state
	var src_team := team_of_member(state, id)
	var touched_primary := (src_team == 0 or target_team == 0)
	match mode:
		"remove":
			var arr: Array = party_of(state, src_team).duplicate()
			arr.erase(id)
			state[party_key(src_team)] = arr
		"reorder":
			var arr := party_at_slot(state, id, target_slot, target_team)
			if arr == party_of(state, target_team):
				return ""
			state[party_key(target_team)] = arr
		"add":
			var arr: Array = party_of(state, target_team).duplicate()
			arr.append(id)
			state[party_key(target_team)] = arr
		"replace":
			var arr: Array = party_of(state, target_team).duplicate()
			arr[target_slot] = id
			state[party_key(target_team)] = arr
		"transfer":
			var src_arr: Array = party_of(state, src_team).duplicate()
			var dst_arr: Array = party_of(state, target_team).duplicate()
			src_arr.erase(id)
			dst_arr.append(id)
			state[party_key(src_team)] = src_arr
			state[party_key(target_team)] = dst_arr
		"swap":
			var src_arr: Array = party_of(state, src_team).duplicate()
			var dst_arr: Array = party_of(state, target_team).duplicate()
			var src_idx := src_arr.find(id)
			if src_idx < 0:
				return GameText.interface("party_roster_rules.resolve_assignment")
			var other_id := String(dst_arr[target_slot])
			src_arr[src_idx] = other_id
			dst_arr[target_slot] = id
			state[party_key(src_team)] = src_arr
			state[party_key(target_team)] = dst_arr
		_:
			return GameText.interface("party_roster_rules.resolve_assignment")
	model._notify_party_changed(0 if touched_primary else maxi(0, target_team))
	return ""


static func swap_teams(model: RefCounted) -> bool:
	return resolve_team_swap(model, true).is_empty()


static func resolve_team_swap(model: RefCounted, apply: bool) -> String:
	var check := can_swap_teams(model)
	if not apply or not check.ok:
		return String(check.reason)
	var state: Dictionary = model.state
	var a: Array = party_of(state, 0).duplicate()
	var b: Array = party_of(state, 1).duplicate()
	state[party_key(0)] = b
	state[party_key(1)] = a
	model._notify_party_changed(0)
	return ""
