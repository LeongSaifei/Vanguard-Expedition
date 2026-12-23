extends SceneTree
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition


func _initialize() -> void:
	var state := Setup.Five.fresh()
	var party := ["knight", "cleric", "s7", "s11", "ranger", "mage"]
	var roster := []
	for id in party:
		var member := Setup.Five.member(id, 21 if id == "mage" else 10)
		state.five_class.members[id] = Setup.Five.development(member.level)
		member.five = Setup.Five.profile(member, state.five_class)
		roster.append(member)
	for stage in Expedition.total_stages():
		var map := Expedition.map_of(stage)
		var old := Expedition.resolve_placements(map, party.slice(0, 5), roster, state.slots)
		var cells := Expedition.resolve_placements(map, party, roster, state.slots, old)
		assert(cells.size() == 6)
		for id in old:
			assert(old[id] == cells[id])
		var setup := Setup.build(stage, party, roster, 13, cells, state.slots, {})
		assert(setup.ok and setup.placements.size() == 6, str(stage))
	var battle := Expedition.new()
	var cells := Expedition.resolve_placements(Expedition.map_of(0), party, roster, state.slots)
	var invalid := cells.duplicate()
	invalid.mage = invalid.knight
	assert(not Setup.build(0, party, roster, 13, invalid, state.slots, {}).ok)
	assert(not battle.begin(0, party, roster, 13, invalid, state.slots).is_empty())
	assert(not battle.begin(0, party + ["s9"], roster, 13, cells, state.slots).is_empty())
	assert(not battle.begin(0, party.slice(0, 5) + ["knight"], roster, 13, {}, state.slots).is_empty())
	for stage in [0, 8, 99]:
		var old := Expedition.resolve_placements(Expedition.map_of(stage), party.slice(0, 5), roster, state.slots)
		var preview := Expedition.preview_deployment_snapshot(stage, party, roster, old, state.slots)
		var errors := battle.begin(stage, party, roster, 13, old, state.slots)
		assert(errors.is_empty(), str(errors))
		var frame := battle.snapshot()
		var allies: Array = frame.units.filter(func(u): return u.team == "red")
		for i in party.size():
			assert(preview.units[i].hero_id == party[i])
			assert(allies[i].hero_id == party[i])
			assert(allies[i].position == preview.units[i].position)
		var deadline := Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < deadline:
			if not battle.has_playback_time(0.25):
				OS.delay_usec(250)
				continue
			battle.tick(0.25)
			if battle.finished():
				break

		var end := battle.snapshot()
		print(stage, end.result, end.wave, end.unit_stats.p5)
		assert(end.finished and end.unit_stats.size() == 6 and end.unit_stats.p5.hero_id == party[5])
		if stage == 0:
			assert(end.result == "victory" and end.wave > 0)
		if stage == 8:
			assert(end.unit_stats.p5.damage_dealt > 0 and end.unit_stats.p5.get("cast_count", 0) > 0)
		if stage == 99:
			assert(end.unit_stats.p5.damage_taken > 0 and end.unit_stats.p5.deaths > 0)
		battle.close()
	print("SIX_BATTLE_COMPLETE")
	quit()
