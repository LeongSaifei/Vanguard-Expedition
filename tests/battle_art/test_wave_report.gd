extends SceneTree

const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Report = preload("res://scripts/views/expedition/formation/expedition_report_presenter.gd")
const Canvas = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd")

func _initialize() -> void:
	var run := Expedition.new()
	for uid in ["front", "back"]:
		run._stats[uid] = {"name": uid, "damage_taken": 0.0, "fallen_wave": -1, "deaths": 0}
	run._unit_meta["enemy"] = {"name": "Assassin"}
	for wave in [0, 2]:
		run._wave = wave
		for uid in ["back", "front"]:
			run._consume_events([
				{"type": "damage", "source_id": "enemy", "target_id": uid, "amount": 5.0, "lethal": true},
				{"type": "death", "unit_id": uid}
			])
	var back: Dictionary = run._stats.back
	var card := Canvas.SquadPlinth.new(null, back, false, false)
	var ok: bool = back.damage_taken == 10.0 and back.by_wave[3].taken == 5.0 and back.fallen_wave == 1
	ok = ok and Report._diagnose_defeat(null, "wipe", run._stats.values()).contains("back")
	ok = ok and card.wave_details.count("Assassin") == 2 and card.wave_details.contains("第 3 波")
	var report := Report._loss_tags(run._stats.values())
	var order := Report._fall_details(run._stats.values())
	ok = ok and report[0].contains("Assassin") and report[0].contains("20")
	ok = ok and order.contains("back") and order.find("back") < order.find("front")
	card._show_breakdown()
	ok = ok and card._breakdown.visible
	var back_button := card._breakdown.get_child(0).get_child(0) as Button
	back_button.pressed.emit()
	ok = ok and not card._breakdown.visible
	print(card.wave_details)
	card.free()
	if ok: print("WAVE_REPORT_COMPLETE")
	quit(0 if ok else 1)
