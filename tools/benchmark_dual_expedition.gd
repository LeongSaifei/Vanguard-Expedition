extends SceneTree
## Manual headless dual expedition measurement. Run --headless --path . --script tools/benchmark_dual_expedition.gd
## Measures two tick/event drains and 20 Hz paired snapshots. No provider, board submission, UI or GPU.
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const CoreSwitch = preload("res://scripts/models/expedition/core_switch.gd")
const STAGES := [24, 34]
const HZ := 60
const BUDGET_US := 5000
const WARMUP := 120
const FRAMES := 600


func _initialize() -> void:
	for speed: int in [1, 2]:
		var runs: Array[Expedition] = []
		for team in 2:
			var run := Expedition.new()
			var party := []
			var roster := []
			var f: Dictionary = Rules.fresh().five_class
			f.buildings.fire = 10
			for role: Dictionary in Rules.book.roles.values():
				var id := String(role.ids[team])
				var member := Rules.member(id, 20)
				f.members[id] = Rules.development(20)
				member.five = Rules.profile(member, f)
				# Keep both parties fighting through the full 2x sample.
				member.five.hp *= 100
				party.append(id)
				roster.append(member)
			var stage := int(STAGES[team])
			var placement := Expedition.smart_default_placements(Expedition.map_of(stage), party, roster)
			var start_us := Time.get_ticks_usec()
			var errors := run.begin(stage, party, roster, 5100 + team, placement)
			if not errors.is_empty() or not run.active():
				push_error("Team %d begin: %s" % [team, errors])
				quit(1)
				return
			print("Startup us ", Time.get_ticks_usec() - start_us)
			runs.append(run)
		if not _measure(runs, speed, WARMUP, true) or not _measure(runs, speed, FRAMES, false):
			quit(1)
			return
		for run in runs:
			run.close()
	quit(0)


func _measure(runs: Array[Expedition], speed: int, count: int, warmup: bool) -> bool:
	var samples := PackedInt64Array()
	samples.resize(count)
	var snaps := [{}, {}]
	var misses := runs[0].underflows() + runs[1].underflows()
	var attacks := [runs[0].attack_serial(), runs[1].attack_serial()]
	var step := float(speed) / HZ
	var start := Time.get_ticks_usec()
	for frame in count:
		# Wall-clock pacing outside the timed region. Fixed updates make both speeds reproducible.
		var wait := start + roundi((frame + 1) * 1000000.0 / HZ) - Time.get_ticks_usec()
		if wait > 0:
			OS.delay_usec(wait)
		var begin := Time.get_ticks_usec()
		for team in 2:
			var run := runs[team]
			run.tick(step)
			run.drain_revives()
			run.drain_codex_events()
			if frame % 3 == 2:
				snaps[team] = run.snapshot()
		samples[frame] = Time.get_ticks_usec() - begin
		if runs[0].finished() or runs[1].finished():
			push_error("Run finished early at frame %d. Refusing to time idle frames." % frame)
			return false
	var wall := (Time.get_ticks_usec() - start) / 1000000.0
	for team in 2:
		attacks[team] = runs[team].attack_serial() - attacks[team]
		if snaps[team].get("units", []).is_empty() or (not warmup and attacks[team] <= 0):
			push_error("Team %d missing units or attacks" % team)
			return false
	var total := 0
	var over := 0
	for us: int in samples:
		total += us
		if us > BUDGET_US:
			over += 1
	samples.sort()
	print(JSON.stringify({"v2": CoreSwitch.enabled(), "speed": speed, "warmup": warmup,
		"stages_zero_based": STAGES, "frames": count, "wall_s": wall, "attacks": attacks,
		"underflows": runs[0].underflows() + runs[1].underflows() - misses,
		"snapshots_per_team": count / 3, "avg_ms": total / (1000.0 * count),
		"p95_ms": samples[ceili(count * 0.95) - 1] / 1000.0,
		"p99_ms": samples[ceili(count * 0.99) - 1] / 1000.0,
		"max_ms": samples[-1] / 1000.0, "over_5ms": over}))
	return true
