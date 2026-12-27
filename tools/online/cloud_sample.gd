extends SceneTree
## Offline deployment check. Writes a new account and an active battle only to the test directory.
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Journey = preload("res://scripts/models/expedition/journey.gd")
const Data = preload("res://scripts/models/game_data.gd")


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var model := Model.new()
	var teams := []
	for index in Data.EXPEDITION_TEAMS:
		teams.append(Journey.Provider.new(model, index))
	for provider: Journey.Provider in teams:
		provider.peers = teams
	var first: Journey.Provider = teams[0]
	first.stage_index = 0
	first.request_start()
	var limit := Time.get_ticks_msec() + 15000
	while not first.run.has_playback_time(0.1) and Time.get_ticks_msec() < limit:
		OS.delay_usec(500)
	first.tick(0.05)
	var records := Journey.capture(teams)
	var sample := {"state": model.export_state(), "runs": records}
	for provider: Journey.Provider in teams:
		provider.run.close()
	teams.clear()
	if records.size() != 1:
		quit(2)
		return
	var output := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	output.store_string(JSON.stringify(sample, "", true, true))
	output.close()
	quit()
