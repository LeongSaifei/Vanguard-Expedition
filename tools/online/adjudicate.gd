extends SceneTree
## Headless worker, one validated request and one private result file per process.
const Race = preload("res://scripts/models/expedition/race.gd")
const Store = preload("res://scripts/services/save_store.gd")
const Journey = preload("res://scripts/models/expedition/journey.gd")
const Data = preload("res://scripts/models/game_data.gd")
const Model = preload("res://scripts/models/roster/five_class_model.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var request: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result := {}
	if request.has("state"):
		var checked := Store.validate(request.state)
		var records: Variant = request.get("runs", [])
		result.valid = not checked.is_empty() and EconomyLedger.detect_pollution(checked).is_empty() and Journey.valid(checked, records)
		if result.valid and request.has("start"):
			result = _advance(checked, records, int(request.start), int(request.end), int(request.get("income_end", request.end)))
	else:
		var results := []
		for plan: Dictionary in request.plans:
			var score := Race.run(request.room, plan)
			if score.is_empty():
				quit(2)
				return
			results.append(score)
		result.scores = results
	var output := FileAccess.open(args[0] + ".result", FileAccess.WRITE)
	if output == null:
		quit(2)
		return
	output.store_string(JSON.stringify(result, "", true, true))
	output.close()
	quit()


func _advance(state: Dictionary, records: Array, start: int, end: int, income_end: int) -> Dictionary:
	if income_end < end or income_end <= start or income_end - start > Model.Income.OFFLINE_CAP:
		return {"valid": false}
	if not state.has("five_class") or end < start or end - start > (28800 if records.is_empty() else 120):
		return {"valid": false}
	var model := Model.new()
	model.restore_state(state)
	var teams := []
	for index in Data.EXPEDITION_TEAMS:
		teams.append(Journey.Provider.new(model, index))
	for provider: Journey.Provider in teams:
		provider.peers = teams
	var ok := Journey.restore(model, teams, records)
	if records.is_empty():
		model.advance_offline(start, end)
	elif ok:
		for second in range(start, end):
			model.advance_offline(second, second + 1)
			for step in 15:
				for provider: Journey.Provider in teams:
					if provider.paused:
						continue
					while not provider.run.has_playback_time(provider.playback_speed / 15.0):
						OS.delay_usec(250)
					provider.tick(1.0 / 15.0)
	if ok and income_end > end:
		model.advance_offline(end, income_end)
	var progress := model.export_state()
	var next := Journey.capture(teams)
	for provider: Journey.Provider in teams:
		provider.run.close()
	teams.clear()
	if not ok or Store.validate(progress).is_empty() or not Journey.valid(progress, next) or not EconomyLedger.detect_pollution(progress).is_empty():
		return {"valid": false}
	return {"valid": true, "state": progress, "runs": next}
