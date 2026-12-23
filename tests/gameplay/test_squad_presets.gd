extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)
	else:
		print("PASS ", description)


func _run() -> void:
	await preload("res://tests/ui/expedition/test_party_editing.gd").new().run(self, _check)
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var ids: Array = model.state.party.duplicate()
	var stage_list: Array = model.state.cleared
	var roster := preload("res://scripts/views/expedition/formation/expedition_dual_roster.gd").new()
	root.add_child(roster)
	roster.open(model.snapshot(), 0)
	_check(roster.camp_meta_labels[0][1].visible and "3" in roster.camp_meta_labels[0][1].text, "opening unlock hint")
	for index in 30:
		stage_list.append(preload("res://scripts/models/expedition/expedition.gd").stage_id_at(index))
	roster.present(model.snapshot(), 0)
	_check(model.party_cap() == 6 and not roster.camp_meta_labels[0][1].visible, "six-seat cap hides hint")
	_check(model.execute("squad_switch", "1").ok and model.execute("party", ids[0]).ok, "live mode preset edit")
	model.state.five_class.training[ids[0]] = 1
	_check(model.execute("squad_switch", "0").ok and model.state.party == ids and not model.state.five_class.training.has(ids[0]), "preset recall releases training seat")
	roster.free()
	print("Preset checks finished with %d failures" % failures)
	quit(int(failures > 0))
