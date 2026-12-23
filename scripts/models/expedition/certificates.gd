extends RefCounted
## Historical records never reserve heroes or equipment.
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


static func occupied(_f: Dictionary, _field: String) -> Dictionary:
	return {}


static func cells_of(placements: Dictionary) -> Dictionary:
	var cells := {}
	for uid: String in placements:
		var c: Variant = placements[uid]
		cells[uid] = [c.x, c.y] if c is Vector2i else [int(c[0]), int(c[1])]
	return cells


static func opening_cells(opening: Dictionary) -> Dictionary:
	var cells := {}
	for uid in opening.get("cells", {}):
		var xy: Array = opening.cells[uid]
		cells[uid] = Vector2i(int(xy[0]), int(xy[1]))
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


static func _check(_f: Dictionary, team: int, cert: Dictionary) -> Dictionary:
	return {"ok": team == 0 and not cert.is_empty()}


static func record(f: Dictionary, team: int, opening: Dictionary, seconds: float) -> Dictionary:
	if team != 0 or opening.is_empty() or not is_finite(seconds) or seconds < 0.001 or seconds > 86400:
		return {"ok": false, "reason": "time"}
	var cert := opening.duplicate(true)
	cert.seconds = seconds
	cert.at = int(Time.get_unix_time_from_system())
	var id: String = cert.stage_id
	var book := _book(f, team)
	if not _valid_cert(id, cert):
		return {"ok": false, "reason": "deployment"}
	f.get_or_add("certificates", {})["0"] = book
	var initial: bool = book.best.is_empty() and cert.index == 0
	if not book.best.has(id) or seconds < book.best[id].seconds:
		book.best[id] = cert
		book.selected[id] = cert
		if book.active == id or initial:
			return switch(f, team, id, cert.cells)
	return {"ok": true}


static func switch(f: Dictionary, team: int, id: String, cells: Dictionary, replace := false) -> Dictionary:
	var book := _book(f, team)
	var cert: Dictionary = book.best.get(id, {})
	if team != 0 or replace or cert.is_empty() or cells_of(cells) != cells_of(cert.cells):
		return {"ok": false, "reason": "deployment"}
	book.active = id
	book.deployment = cert.cells.duplicate(true)
	return {"ok": true}


static func stop(f: Dictionary, team: int) -> void:
	var book := _book(f, team)
	book.active = ""
	book.deployment = {}


static func snapshot(f: Dictionary, team: int) -> Dictionary:
	var result := _book(f, team).duplicate(true)
	result.conflicts = {"selected": {}, "pending": {}}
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


static func valid(f: Dictionary, legacy := false) -> bool:
	if not f.get("certificates", {}) is Dictionary:
		return false
	for key in f.get("certificates", {}):
		var b: Variant = f.certificates[key]
		if key not in ["0", "1"] or not b is Dictionary or not b.get("active") is String or not b.get("deployment") is Dictionary:
			return false
		if not legacy and (key != "0" or b.get("pending") != {} or b.get("best") != b.get("selected")):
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
	return true


## Validate both books before merging. Equal times keep A, then the original best.
static func migrate(f: Dictionary) -> bool:
	if not valid(f, true):
		return false
	var merged := _book({}, 0)
	for key in ["0", "1"]:
		var old := _book(f, int(key))
		for field in ["best", "selected", "pending"]:
			for id in old[field]:
				var cert: Dictionary = old[field][id]
				if not merged.best.has(id) or cert.seconds < merged.best[id].seconds:
					merged.best[id] = cert
					merged.selected[id] = cert
		if merged.active == "":
			merged.active = old.active
	if merged.active != "":
		merged.deployment = merged.best[merged.active].cells.duplicate(true)
	f.certificates = {} if merged.best.is_empty() else {"0": merged}
	return true
