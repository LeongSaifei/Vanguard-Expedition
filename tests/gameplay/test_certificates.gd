extends SceneTree
## Only a strictly faster victory can replace an immutable stage record.
const C = preload("res://scripts/models/expedition/certificates.gd")
const E = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var f := {"members": {"a": {"items": {"weapon": "A", "armor": ""}},
		"b": {"items": {"weapon": "B"}}}, "inventory": {"A": {}, "B": {}, "F": {}}}
	var cells: Array = E.deployable_cells(E.map_of(0)).all
	var a := C.freeze(f, 0, {"a": cells[0]})
	var b := C.freeze(f, 0, {"b": cells[1]})
	var id: String = a.stage_id
	f.members.a.items.weapon = "F"
	check(C.record(f, 0, a, 60).ok and C.active(f, 0).equipment == ["A"], "opening frozen")
	C.record(f, 0, b, 45)
	var best := C.active(f, 0).duplicate(true)
	C.record(f, 0, a, 55)
	C.record(f, 0, a, 45)
	check(C.active(f, 0) == best and best.seconds == 45 and best.cells == b.cells, "first fastest persists")
	check(not C.record(f, 1, a, 30).ok and not C.switch(f, 0, id, a.cells, true).ok, "legacy commands rejected")
	var next := C.freeze(f, 1, {"a": E.deployable_cells(E.map_of(1)).all[0]})
	C.record(f, 0, next, 42)
	check(C.active(f, 0) == best and C.snapshot(f, 0).best[next.stage_id].seconds == 42, "independent stages")
	f.inventory.erase("B")
	f.members.erase("b")
	check(C.valid(JSON.parse_string(JSON.stringify(f))) and C.occupied(f, "cells").is_empty(), "historical roundtrip")
	C.stop(f, 0)
	check(C.switch(f, 0, id, b.cells).ok, "historical deployment")
	var old := f.duplicate(true)
	old.certificates["1"] = old.certificates["0"].duplicate(true)
	old.certificates["1"].pending[id] = a.duplicate(true)
	old.certificates["1"].pending[id].merge({"seconds": 35, "at": 1})
	check(C.migrate(old) and C.active(old, 0).seconds == 35 and C.valid(old), "faster legacy pending")
	for invalid: float in [1e-300, 1e20, INF, NAN]:
		var bad := f.duplicate(true)
		bad.certificates["0"].selected[id].seconds = invalid
		check(not C.valid(bad), "invalid time")
	var forged := f.duplicate(true)
	forged.certificates["0"].selected[id].equipment = ["A", "A"]
	check(not C.valid(forged), "duplicate equipment")
	forged = f.duplicate(true)
	forged.certificates["0"].best[id].cells.a = b.cells.b
	check(not C.valid(forged), "duplicate cells")
	_provider()
	print("RESULT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)


func _provider() -> void:
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	check(provider.run.active() and not provider._opening.is_empty(), "manual opening")
	var f: Dictionary = model.state.five_class
	provider.set_playback_speed(2.0)
	provider._settle({"result": "victory", "elapsed": 120.0})
	check(provider._repeat_clock == 0 and not provider._last_snap.settlement.auto, "first report waits for input")
	check(C.active(f, 0).get("seconds") == 120.0 and C.valid(f), "manual simulation seconds")
	var saved := preload("res://scripts/services/save_schema.gd").validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty() and C.active(saved.five_class, 0).stage_id in saved.cleared, "first victory persists with certificate")
	provider.abort_run()
	var challenge_party: Array = model.state.party
	model.state.party = []
	check(not provider.show_background() and not provider.run.active(), "empty active squad cannot simulate")
	model.state.party = [challenge_party.back()]
	check(provider.show_background(), "simulate with current squad")
	provider.set_paused(true)
	var checkpoint := provider.checkpoint()
	check(provider.paused and checkpoint.get("background", false), "pause preserves display checkpoint")
	provider.toggle_pause()
	check(not provider.paused and not provider.occupies_stage(0).ok, "display does not reserve stage")
	var before := C.active(f, 0).duplicate(true)
	var gold: int = model.state.gold
	provider._settle({"result": "victory", "elapsed": 60.0})
	check(C.active(f, 0) == before and model.state.gold == gold, "display cannot refresh or reward")
	provider.abort_run()
	check(C.active(f, 0) == before, "stopping display preserves income")
	const Commands = preload("res://scripts/models/actions/certificate_command.gd")
	var stop := Commands.request(0, "stop", before)
	check(model.execute("five_certificate", stop).ok and C.active(f, 0).is_empty(), "stop after first victory")
	check(model.execute("five_certificate", Commands.request(0, "start", before)).ok and C.active(f, 0) == before, "resume before stage four")
	check(not model.execute("five_scroll", "0:1").ok, "early management does not unlock scrolls")
	for stage in range(2, 5):
		model.five_victory(0, stage, 0, false)
	var release := model.execute("five_certificate", stop)
	check(release.ok and C.active(f, 0).is_empty(), "pause certificate: %s" % str(release))
	var resume := model.execute("five_certificate", Commands.request(0, "start", before))
	check(resume.ok and C.active(f, 0) == before, "resume certificate: %s" % str(resume))
	provider.reset_session()
