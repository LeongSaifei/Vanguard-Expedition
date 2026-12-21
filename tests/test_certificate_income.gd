extends SceneTree
## Independent teams, fixed offline drops and monotonic settlement across reloads.
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const Cert = Income.Certificates
var failures := 0
var checks := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _check_progress() -> void:
	const Schema = preload("res://scripts/services/save_schema.gd")
	for team in 2:
		var model := Model.new()
		model.five_victory(0, 1, 0, false)
		var f: Dictionary = model.state.five_class
		var index := 88 if team == 0 else 0
		var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(index)).all[0]
		var opening := Cert.freeze(f, index, {model.party_of(0)[team]: cell})
		check(Cert.record(f, team, opening, 90).ok, "valid certificate shape")
		check(Schema.validate(model.export_state()).is_empty(), "reject uncleared stage or locked squad")
		var payout := model.apply_offline(int(model.state.last_seen) + 3600)
		check(payout.gold == 0 and payout.handbooks == 0 and payout.xp == 0 and payout.drops.is_empty(), "no income without progression")
		Cert.stop(f, team)
		check(Schema.validate(model.export_state()).is_empty(), "inactive history respects progression")


func _initialize() -> void:
	_check_progress()
	var slow := Income.hourly({"gold": 1000}, 90, 18)
	var fast := Income.hourly({"gold": 1000}, 72, 18)
	check(slow.gold == 1200 and not slow.capped, "victory credit")
	check(fast.gold == 1250 and fast.capped, "victory cap")
	var model := Model.new()
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	check(model._credit_production(3600).gold == 600, "starter gold")
	for stage in range(1, 6):
		model.five_victory(0, stage, 0, false)
	check(model._credit_production(3600).gold == 0, "no income from global clear")
	for team in 2:
		var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(0)).all[0]
		var opening := Cert.freeze(f, 0, {model.party_of(team)[0]: cell})
		check(Cert.record(f, team, opening, 90).ok, "record")
	var saved_teams := JSON.parse_string(JSON.stringify(model.export_state())) as Dictionary
	check(not preload("res://scripts/services/save_schema.gd").validate(saved_teams).is_empty(), "both unlocked teams survive reload")
	var both := model._credit_production(3600)
	check(both.gold == 1440 and both.handbooks == 1200 and both.xp == 24, "full income per team")
	Cert.stop(f, 1)
	var single := model._credit_production(3600)
	check(single.gold == 720 and single.handbooks == 600 and single.xp == 12, "pause only one team")
	check(single.wood == both.wood, "camp once")
	var before := s.duplicate(true)
	var end := int(s.last_seen) + 200 * 3600
	var offline := model.apply_offline(end)
	check(offline.seconds == 168 * 3600 and offline.gold == 168 * 720, "offline cap without decay")
	check(f.inventory.size() > before.five_class.inventory.size(), "offline gear actually generated")
	var replay := Model.new()
	replay.restore_state(before)
	replay.apply_offline(end)
	check(replay.state.five_class.inventory == f.inventory, "fixed offline equipment")
	var saved := s.duplicate(true)
	replay.restore_state(saved)
	var again := replay.apply_offline(end)
	check(again.seconds == 0 and again.gold == 0 and replay.state.five_class.inventory == f.inventory, "no double claim")
	check(not Cert.active(replay.state.five_class, 0).is_empty(), "stay deployed")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
