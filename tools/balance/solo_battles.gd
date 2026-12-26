extends "res://tests/test_runner.gd"

## Record real victories before pricing the same route under different economies.
var seconds := 0.0


func _initialize() -> void:
	call_deferred("_measure")


func _measure() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.local/artifacts"))
	var opening := "--opening" in OS.get_cmdline_user_args()
	var path := "opening" if opening else "solo"
	var out := FileAccess.open("res://.local/artifacts/%s.jsonl" % path, FileAccess.WRITE)
	assert(out != null)
	_opening_route(out)
	if opening or failures > 0:
		quit(int(failures > 0))
		return
	var recipes: Array = preload("res://scripts/models/expedition/stage_drops.gd").book.recipes
	var rows: Array = []
	const Drops = preload("res://scripts/models/expedition/drop_settlement.gd")
	var journey := Five.fresh()
	# Full squad cells follow warrior, priest, tank, archer, mage. Earlier stages use arrival order.
	var split := [[2, 5], [0, 3], [2, 2], [1, 6], [1, 0]]
	var center := [[2, 4], [0, 4], [2, 3], [1, 5], [1, 2]]
	var flank := [[2, 2], [1, 5], [2, 5], [0, 6], [0, 3]]
	var wide := [[2, 6], [1, 0], [2, 2], [1, 7], [1, 1]]
	var upper := [[2, 3], [0, 2], [2, 2], [1, 3], [1, 2]]
	var exposed := [[0, 5], [2, 2], [0, 4], [2, 1], [2, 6]]
	var isolated := [[0, 6], [2, 0], [0, 7], [2, 3], [1, 1]]
	var top_edge := [[2, 0], [1, 0], [2, 1], [1, 1], [1, 2]]
	var alternatives := {
		12: wide, 19: upper, 20: center, 27: flank, 31: center, 32: flank,
		37: center, 38: wide, 94: center,
		95: top_edge, 97: top_edge, 98: center, 100: wide,
	}
	for stage in Expedition.total_stages():
		var number := stage + 1
		if REFERENCE_LOADOUTS.has(number):
			rows = REFERENCE_LOADOUTS[number]
		var level: int = REFERENCE_LEVELS[stage]
		for i in recipes.size():
			if number <= int(recipes[i].stage):
				level = mini(level, 40 + i * 20)
		if stage > 0:
			journey.cleared.append(Expedition.stage_id_at(stage - 1))
			journey.party.append_array(Drops.arrivals(journey, stage))
		if number <= 15:
			continue
		var state := journey.duplicate(true)
		var crew: Array = state.party

		if number > 30:
			crew.append(Five.add_individual(state, "ranger"))
		if crew.size() >= 5:
			crew = [crew[0], crew[4], crew[2], crew[1], crew[3]] + crew.slice(5)
		check(crew.size() <= Five.party_limit(state), "party limit")
		var roster := _reference_roster(state, crew, level, rows, true, number == 100)
		var first: Array = center if number == 99 else alternatives.get(number, split)
		var won := false
		for layout: Array in [first, center, wide, flank, upper, split, top_edge, isolated, exposed]:
			var cells := layout + [[0, 3] if not layout.has([0, 3]) else [0, 0]]
			if _timed_clear(stage, crew, roster, state.slots, cells):
				won = true
				break
		check(won, "stage %d" % number)
		out.store_line(JSON.stringify({"stage": number, "size": crew.size(), "level": level,
			"gear": rows, "seconds": seconds if won else 0.0}))
		out.flush()
	quit(int(failures > 0))


## Reproduce the fresh-save regression before switching to reference budgets.
func _opening_route(out: FileAccess) -> void:
	var model := preload("res://scripts/models/roster/five_class_model.gd").new()
	var state := model.state
	var cells := {}
	for index in 15:
		cells = CampaignSetup.Expedition.resolve_placements(CampaignSetup.Expedition.map_of(index), state.party,
			state.roster, state.slots, cells)
		var setup := CampaignSetup.build(index, state.party, state.roster, 13, cells, state.slots, {})
		var battle := preload("res://scripts/battle_core/pve_v2/v2_run.gd").new()
		var errors := battle.begin(setup)
		check(errors.is_empty(), "stage %d setup" % (index + 1))
		if not errors.is_empty(): return
		while not battle.pump(60, []): pass
		var result := battle.summary()
		out.store_line(JSON.stringify({"stage": index + 1, "size": state.party.size(),
			"level": state.roster[0].level, "gear": [-1, 0, 0, 0], "seconds": result.total_time}))
		check(result.result == "victory", "no healer before stage %d reward" % (index + 1))
		if result.result != "victory": return
		var pay := model.five_victory(index / 5, index % 5 + 1, 0, false)
		for uid: String in pay.get("recruits", []):
			check(model.execute("party", uid).ok, "join " + uid)
		if index == 9:
			var plan := model.availability("five_team_study", "break")
			check(plan.ok and plan.changes.size() == 4, "first full breakthrough")
			check(model.execute("five_team_study", "break|" + JSON.stringify(plan)).ok, "break cost")
		if index in [4, 6, 8, 9, 12]:
			var study := model.availability("five_team_study", "0")
			if study.ok:
				check(model.execute("five_team_study", "0|" + JSON.stringify(study)).ok, "study cost")


func _timed_clear(stage: int, crew: Array, roster: Array, slots: Dictionary, positions: Array) -> bool:
	var preferred := {}
	for j in crew.size():
		preferred[crew[j]] = positions[j]
	var cells := Expedition.resolve_placements(Expedition.map_of(stage), crew, roster, slots, preferred)
	if stage < 5:
		cells = Expedition.smart_default_placements(Expedition.map_of(stage), crew, roster, slots)
	var setup := CampaignSetup.build(stage, crew, roster, 31, cells, slots, {})
	if not setup.ok:
		check(false, "ladder: stage %d must start before comparing outcomes" % (stage + 1))
		return false
	var budget := int(setup.rules.total_ticks)
	for wi in setup.waves.size():
		var sim := CampaignSim.new()
		if budget <= 0:
			return false
		var error := sim.start_wave(setup, wi, {"budget_ticks": budget})
		if not error.is_empty():
			check(false, "ladder: stage %d wave %d failed to start: %s" % [stage + 1, wi + 1, error])
			return false
		while sim._status == "running":
			sim.step()
		if sim.wave_outcome() != "clear":
			return false
		budget -= sim.active_ticks()
	seconds = (int(setup.rules.total_ticks) - budget) * CampaignSim.STEP
	return true
