extends RefCounted
## Only the active selection reserves resources. History may outlive its references.
const Data = preload("res://scripts/models/game_data.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")


static func _book(f: Dictionary, team: int) -> Dictionary:
	return f.get("certificates", {}).get(str(team), {
		"selected": {}, "best": {}, "pending": {}, "active": "", "deployment": {}
	})


static func active(f: Dictionary, team: int) -> Dictionary:
	var book := _book(f, team)
	return book.selected.get(book.active, {})


static func occupied(f: Dictionary, field: String) -> Dictionary:
	var result := {}
	for team in 2:
		for uid in active(f, team).get(field, []):
			result[uid] = true
	return result


static func cells_of(placements: Dictionary) -> Dictionary:
	var cells := {}
	for uid: String in placements:
		var c: Variant = placements[uid]
		cells[uid] = [c.x, c.y] if c is Vector2i else [int(c[0]), int(c[1])]
	return cells


static func freeze(f: Dictionary, index: int, placements: Dictionary) -> Dictionary:
	var gear := []
	for uid: String in placements:
		for item: String in f.members[uid].items.values():
			if item != "" and item not in gear:
				gear.append(item)
	gear.sort()
	return {"stage_id": Expedition.stage_id_at(index), "index": index,
		"cells": cells_of(placements), "equipment": gear}


static func _check(f: Dictionary, team: int, cert: Dictionary) -> Dictionary:
	var peer := active(f, 1 - team)
	for field: String in ["cells", "equipment"]:
		var source: Dictionary = f.members if field == "cells" else f.inventory
		for uid: String in cert[field]:
			if not source.has(uid):
				return {"ok": false, "reason": "missing", "field": field, "uid": uid}
			if uid in peer.get(field, []):
				return {"ok": false, "reason": "conflict", "field": field, "uid": uid,
					"team": 1 - team, "stage_id": peer.stage_id}
	return {"ok": true}


## JSON restores coordinates as floats. Compare normalized cells and an unordered gear set.
static func _same_loadout(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or cells_of(a.cells) != cells_of(b.cells) or a.equipment.size() != b.equipment.size():
		return false
	for uid: String in a.equipment:
		if uid not in b.equipment:
			return false
	return true


static func record(f: Dictionary, team: int, opening: Dictionary, seconds: float) -> Dictionary:
	if opening.is_empty() or not is_finite(seconds) or seconds < 0.001 or seconds > 86400:
		return {"ok": false, "reason": "time"}
	var cert := opening.duplicate(true)
	cert.seconds = seconds
	cert.at = int(Time.get_unix_time_from_system())
	var id: String = cert.stage_id
	var book := _book(f, team)
	f.get_or_add("certificates", {})[str(team)] = book
	if not book.best.has(id) or seconds < book.best[id].seconds:
		book.best[id] = cert
	var old: Dictionary = book.selected.get(id, {})
	if not old.is_empty() and not _same_loadout(old, cert):
		var candidate: Dictionary = book.pending.get(id, {})
		if not _same_loadout(candidate, cert) or seconds < candidate.seconds:
			book.pending[id] = cert
		return {"ok": true, "pending": true}
	if old.is_empty() or seconds < old.seconds:
		book.selected[id] = cert
		if book.active == id:
			book.deployment = cert.cells.duplicate(true)
	if book.active == "":
		return switch(f, team, id, cert.cells)
	return {"ok": true}


static func switch(f: Dictionary, team: int, id: String, cells: Dictionary, replace := false) -> Dictionary:
	var book := _book(f, team)
	var cert: Dictionary = (book.pending if replace else book.selected).get(id, {})
	if cert.is_empty() or cells_of(cells) != cells_of(cert.cells):
		return {"ok": false, "reason": "deployment"}
	var result := _check(f, team, cert)
	if not result.ok:
		return result
	if replace:
		book.pending[id] = book.selected[id]
		book.selected[id] = cert
	book.active = id
	book.deployment = cert.cells.duplicate(true)
	return result


static func stop(f: Dictionary, team: int) -> void:
	var book := _book(f, team)
	book.active = ""
	book.deployment = {}


static func snapshot(f: Dictionary, team: int) -> Dictionary:
	var result := _book(f, team).duplicate(true)
	result.conflicts = {}
	for field: String in ["selected", "pending"]:
		result.conflicts[field] = {}
		for id: String in result[field]:
			var status := _check(f, team, result[field][id])
			if not status.ok:
				result.conflicts[field][id] = status
	return result


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == floor(value)


static func _valid_cert(id: String, c: Dictionary) -> bool:
	if not _number(c.get("index")) or c.index >= Expedition.total_stages() or c.get("stage_id") != id:
		return false
	if Expedition.stage_id_at(int(c.index)) != id or not _number(c.get("at")) or c.at <= 0 or c.at > 253402300799:
		return false
	if not (c.get("seconds") is float or c.get("seconds") is int) or not is_finite(c.seconds) or c.seconds < 0.001 or c.seconds > 86400:
		return false
	if not c.get("cells") is Dictionary or c.cells.is_empty() or not c.get("equipment") is Array:
		return false
	if c.cells.size() > Data.PARTY_LIMIT or c.equipment.size() > c.cells.size() * Gear.SLOTS.size():
		return false
	var allowed: Array = Expedition.deployable_cells(Expedition.map_of(int(c.index))).all
	for uid in c.cells:
		var p: Variant = c.cells[uid]
		if not uid is String or uid == "" or not p is Array or p.size() != 2 or not _number(p[0]) or not _number(p[1]):
			return false
		var cell := Vector2i(int(p[0]), int(p[1]))
		if cell not in allowed:
			return false
		allowed.erase(cell)
	for item in c.equipment:
		if not item is String or item == "" or c.equipment.count(item) != 1:
			return false
	return true


static func valid_opening(opening: Dictionary, index: int) -> bool:
	if index < 0 or index >= Expedition.total_stages():
		return false
	var copy := opening.duplicate(true)
	copy.at = 1
	copy.seconds = 1
	return _valid_cert(Expedition.stage_id_at(index), copy)


static func valid(f: Dictionary) -> bool:
	if not f.get("certificates", {}) is Dictionary:
		return false
	for key in f.get("certificates", {}):
		var b: Variant = f.certificates[key]
		if key not in ["0", "1"] or not b is Dictionary or not b.get("active") is String or not b.get("deployment") is Dictionary:
			return false
		for field: String in ["selected", "pending", "best"]:
			if not b.get(field) is Dictionary:
				return false
			for id in b[field]:
				if not id is String or not b[field][id] is Dictionary or not _valid_cert(id, b[field][id]):
					return false
				if not b.selected.has(id):
					return false
		if b.active == "":
			if not b.deployment.is_empty():
				return false
		elif not b.selected.has(b.active) or b.deployment != b.selected[b.active].cells:
			return false
	for team in 2:
		var cert := active(f, team)
		if not cert.is_empty() and not _check(f, team, cert).ok:
			return false
	return true
