extends RefCounted
## Commands carry the displayed record identity. A stale confirmation never replaces a newer run.
const Cert = preload("res://scripts/models/expedition/certificates.gd")


static func request(team: int, op: String, record: Dictionary) -> String:
	return JSON.stringify({"team":team, "op":op, "id":record.stage_id, "at":record.at,
		"seconds": record.seconds, "cells":record.cells, "equipment":record.equipment}, "", true, true)


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var input: Variant = JSON.parse_string(raw) if raw.length() < 4096 else null
	if not input is Dictionary or input.get("team") not in [0.0,1.0] or input.get("op") not in ["start","stop","replace"] or not input.get("id") is String:
		return _reply("stale")
	var f: Dictionary = model.state.five_class
	var team := int(input.team)
	var op := str(input.op)
	var book := Cert.snapshot(f, team)
	var record: Dictionary = (book.pending if op == "replace" else book.selected).get(input.id, {})
	if record.is_empty() or request(team, op, record) != raw:
		return _reply("stale")
	if op == "stop":
		if book.active != input.id: return _reply("stale")
		if apply:
			Cert.stop(f, team)
			model.dispatch(team, -1)
			model.notify_changed()
		return _reply("stopped")
	if not model.expedition_cleared(input.id) or (team == 1 and not model.second_squad_open()):
		return _reply("locked")
	var dest := f if apply else f.duplicate(true)
	var status := Cert.switch(dest, team, input.id, record.cells, op == "replace")
	if not status.ok:
		var error := _reply(status.reason)
		error.detail = status
		return error
	if apply:
		model.dispatch(team, int(record.index))
		model.notify_changed()
	return _reply("started")


static func _reply(key: String) -> Dictionary:
	var entry := "cert." + key
	return {"ok":key in ["started","stopped"], "reason":GameText.five_class(entry),
		"code":"five.cert." + key, "args":[], "cost":0, "wood":0, "materials":{}}
