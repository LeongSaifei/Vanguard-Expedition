extends SceneTree
## Real campaign runs, resumable combat, disk persistence and offline idempotence.
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Journey = preload("res://scripts/models/expedition/journey.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const Cert = Income.Certificates
const Actions = preload("res://scripts/models/actions/certificate_command.gd")
const Store = preload("res://scripts/services/save_store.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var path := "user://progression-journey-%d.json" % Time.get_ticks_usec()
	var model := Model.new()
	preload("res://tests/gameplay/test_lobby.gd").prepare_legacy_roster(model)
	for stage in range(1, 6):
		model.five_victory(0, stage, 0, false)
	var teams := [Provider.new(model)]
	for p: Provider in teams:
		p.peers = teams
		p.auto_repeat = false
	_run(model, teams, Store.new(path))
	for p: Provider in teams:
		p.reset_session()
	teams.clear()
	for suffix in ["", ".bak", ".runs"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _win(model: Model, p: Provider, index: int) -> bool:
	# Compress combat with fixture stats while exercising actual setup, simulation and payout.
	for member: Dictionary in model.state.roster:
		member.five.hp = 100000
		member.five.atk = 5000
	p.stage_index = index
	p.set_playback_speed(2.0)
	p.request_start()
	check(p.run.active(), "real start team %d" % p.team)
	var limit := Time.get_ticks_msec() + 20000
	while p.run.active() and Time.get_ticks_msec() < limit:
		p.tick(0.05)
		OS.delay_usec(500)
	var won: bool = p._last_snap.get("settlement", {}).get("won", false)
	check(won, "real victory team %d stage %d" % [p.team, index])
	p.return_to_map()
	model.sync_profiles()
	return won


func _run(model: Model, teams: Array, store: Store) -> void:
	var a: Provider = teams[0]
	var f: Dictionary = model.state.five_class
	check(model.party_cap() == 3, "third position opened")
	model.state.party = ["rogue"]
	var second := ""
	for m: Dictionary in model.state.roster:
		if m.id not in ["rogue", "cleric"]:
			second = m.id
			break
	check(second != "", "stage recruits")
	if second == "": return
	for p: Provider in teams:
		if not _win(model, p, 0): return
		check(not Cert.active(f, p.team).is_empty(), "certified")
	check(Cert.valid(f) and f.assignments == [0, -1], "single active assignment")
	var original: Dictionary = f.certificates.duplicate(true)
	var next_id := Cert.Expedition.stage_id_at(5)
	check(not model.expedition_cleared(next_id), "next stage starts uncleared")
	if not _win(model, a, 5): return
	check(model.expedition_cleared(next_id), "new campaign clear recorded")
	check(Cert.active(f, 0).index == 0 and Cert.active(f, 1).is_empty(), "new challenge preserves active record")
	check(Cert.snapshot(f, 0).selected.size() == 2, "other stage retained")
	model.state.party = [second]
	check(Cert.active(f, 0) == original["0"].selected.values()[0], "changing heroes preserves history")
	if not _win(model, a, 0): return
	var raw := Actions.request(0, "replace", original["0"].selected.values()[0])
	check(not model.execute("five_certificate", raw).ok, "manual replacement rejected")
	model.state.party = ["rogue"]
	a.stage_index = 1
	a.request_start()
	check(a.run.active(), "manual challenge")
	for p: Provider in teams:
		p.set_paused(true)
	var records := Journey.capture(teams)
	check(records.size() == 1 and Journey.valid(model.state, records), "one checkpoint")
	var old_save := model.export_state()
	old_save.version = 19
	old_save.erase("squad_presets")
	var retired: Dictionary = records[0].duplicate(true)
	retired.team = 1
	check(not Journey.valid(model.state, [retired]), "retired checkpoint rejected")
	check(store.write_runs(old_save, [retired, records[0]]) == OK, "atomic legacy save")
	for p: Provider in teams:
		p.reset_session()
	var loaded := Store.new(store.path).read()
	check(not loaded.is_empty(), "disk read")
	if loaded.is_empty(): return
	model.restore_state(loaded)
	var before_resume := [model.state.gold, model.state.five_class.handbooks, model.state.five_class.certificates.duplicate(true)]
	var migrated := store.read_runs()
	check(migrated.size() == 1 and migrated[0].team == 0, "only main challenge survives migration")
	check(Journey.restore(model, teams, migrated), "resume checkpoint")
	check(before_resume == [model.state.gold, model.state.five_class.handbooks, model.state.five_class.certificates],
		"restoring the challenge never settles rewards or changes certificates")
	check(a.run.playback_cursor().get("frames") == records[0].cursor.frames, "challenge resumes at the saved frame")
	check(a.run.active() and a.paused and not a._background, "challenge mode retained")
	a.abort_run()
	f = model.state.five_class
	check(Cert.valid(f) and Cert.active(f, 0).index == 0 and Cert.active(f, 1).is_empty(), "aborts preserve certificates")
	var old: Dictionary = Cert.active(f, 0).duplicate(true)
	a.stage_index = 0
	var repeated := Cert.freeze(f, 0, a._saved_placements_for_stage())
	var slower := Cert.record(f, 0, repeated, old.seconds + 1.0)
	check(not slower.get("pending", false) and Cert.active(f, 0) == old, "same formation after load retains faster certificate")
	var faster := Cert.record(f, 0, repeated, old.seconds * 0.9)
	check(faster.ok and Cert.active(f, 0).seconds < old.seconds and Cert.valid(f), "faster post-load refresh remains saveable")
	# Bound the credited seven days by UTC midnights, independently of when CI starts.
	var start := (int(f.clock.day) + 2) * 86400
	model.state.last_seen = start - 32 * 3600
	var end := start + 168 * 3600
	var expected := Income.gold_rate(model)
	var before: Variant = model.state.cleared.duplicate()
	var credit := model.apply_offline(end)
	check(credit.seconds == Income.OFFLINE_CAP and absf(credit.gold - 168.0 * expected) < 2.0, "offline cap and single rate")
	check(model.state.cleared == before, "offline cannot push campaign")
	check(store.write(model.export_state()) == OK, "save credited interval")
	var reloaded := Store.new(store.path).read()
	check(not reloaded.is_empty() and int(reloaded.last_seen) == end, "credit timestamp persisted")
	if reloaded.is_empty(): return
	model.restore_state(reloaded)
	var gold := int(model.state.gold)
	var gear: Dictionary = model.state.five_class.inventory.duplicate(true)
	var duplicate := model.apply_offline(end)
	check(duplicate.seconds == 0 and model.state.gold == gold and model.state.five_class.inventory == gear, "reloading never duplicates rewards")
	check(store.read_runs().is_empty(), "stopped encounters stay stopped")
