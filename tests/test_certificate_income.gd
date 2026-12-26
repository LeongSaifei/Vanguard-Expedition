extends SceneTree
## Single active squad, fixed offline drops and monotonic settlement across reloads.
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
	var team := 0
	var model := Model.new()
	model.five_victory(0, 1, 0, false)
	var f: Dictionary = model.state.five_class
	var index := 88
	var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(index)).all[0]
	var opening := Cert.freeze(f, index, {model.party_of(0)[0]: cell})
	check(Cert.record(f, team, opening, 90).ok, "valid certificate shape")
	check(Schema.validate(model.export_state()).is_empty(), "reject uncleared stage or locked squad")
	var payout := model.apply_offline(int(model.state.last_seen) + 3600)
	check(payout.gold == 0 and payout.handbooks == 0 and payout.xp == 0 and payout.drops.is_empty(), "no income without progression")
	Cert.stop(f, team)
	check(Schema.validate(model.export_state()).is_empty(), "inactive history respects progression")


func _check_scroll(model: RefCounted) -> void:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	f.idle_scrolls = 2
	if s.camp_hub.has("guide_tasks"): s.camp_hub.guide_tasks.skip_all = true
	f.drops.seconds = [432.5, 249.0]
	var before := s.duplicate(true)
	check(model.availability("five_scroll", "0:2").ok and before == s, "preview never rolls or credits")
	check(not model.execute("five_scroll", "0:3").ok and before == s, "overdraft rejected")
	f.idle_scrolls = 500
	var full := s.duplicate(true)
	check(not model.execute("five_scroll", "0:500").ok and full == s, "reject before rolls when storage cannot hold the batch")
	f.idle_scrolls = 2
	var result: Dictionary = model.execute("five_scroll", "0:2")
	check(result.ok and f.idle_scrolls == 0 and s.gold == before.gold + 1440 and f.handbooks == before.five_class.handbooks + 2 * (600 + 4 * 12), "two hours of income")
	check(result.get("receipt", {}).get("stored") == 24, "twelve rolls per hour")
	check(f.drops.seconds == before.five_class.drops.seconds and s.game_seconds == before.game_seconds and s.last_seen == before.last_seen and s.wood == before.wood, "scroll never advances camp")
	check(not model.execute("five_scroll", "1:1").ok, "inactive slot rejected")


func _initialize() -> void:
	_check_progress()
	_check_daily_budget()
	var slow := Income.hourly({"gold": 1000}, 90, 18)
	var fast := Income.hourly({"gold": 1000}, 72, 18)
	check(slow.gold == 1200 and not slow.capped, "victory credit")
	check(fast.gold == 1250 and fast.capped, "victory cap")
	var model := Model.new()
	var cap := Income.preview(model, 1, 72.0, 0)
	var normal := Income.preview(model, 1, 90.0, 0)
	check(cap.capped and cap.handbooks == 650 and not normal.capped and normal.handbooks == 624,
		"faster certification matters without multiplying gear drops")
	for stage in [31, 96]:
		var base := 1750 if stage == 31 else 3250
		var ordinary := Income.preview(model, stage, 90.0, 10)
		var specialty := Income.preview(model, stage + 4, 90.0, 10)
		check(is_equal_approx(ordinary.handbooks, (base * 1.5 + 2 * 220) * 1.2)
			and is_equal_approx(specialty.handbooks, (base * 1.5 * 1.5 + 2 * 220) * 1.2)
			and ordinary.xp == 0 and specialty.xp == 0, "shared handbooks at stage %d" % stage)
	check(Income.Drops.materials(34).handbooks == 50, "the specialty drop supplements the hourly rate")
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	check(model._credit_production(3600).gold == 600, "starter gold")
	for stage in range(1, 11):
		model.five_victory((stage - 1) / 5, (stage - 1) % 5 + 1, 0, false)
	check(model._credit_production(3600).gold == 0, "no income from global clear")
	var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(0)).all[0]
	var opening := Cert.freeze(f, 0, {model.party_of(0)[0]: cell})
	check(Cert.record(f, 0, opening, 90).ok, "record")
	check(not Cert.record(f, 1, opening, 45).ok and Cert.active(f, 1).is_empty(), "second producer rejected")
	var saved_teams := JSON.parse_string(JSON.stringify(model.export_state())) as Dictionary
	check(not preload("res://scripts/services/save_schema.gd").validate(saved_teams).is_empty(), "single certificate survives reload")
	var isolated := Model.new()
	isolated.restore_state(s.duplicate(true))
	_check_scroll(isolated)
	var single := model._credit_production(3600)
	check(single.gold == 720 and single.handbooks == 600 + 4 * 12 and single.xp == 0, "single income")
	s.last_seen = 20000 * 86400 - 32 * 3600
	f.clock.day = 19998
	f.clock.seconds = 0.0
	var before := s.duplicate(true)
	var end := int(s.last_seen) + 200 * 3600
	var offline := model.apply_offline(end)
	check(offline.seconds == 168 * 3600 and offline.gold == 168 * 720, "seven days at full speed")
	check(f.clock.day == 20007 and f.clock.seconds == 0, "midnight resets the daily clock")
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

func _check_daily_budget() -> void:
	var model := Model.new()
	model.use_camp_clock = true
	var f: Dictionary = model.state.five_class
	f.clock.day = 20000
	model.state.created_at = 20000 * 86400
	f.clock.seconds = 9.5 * 3600
	var earned := model._produce(3600)
	check(earned.wood == 120 and earned.gold == 600, "income stays at full rate past ten hours")
	check(is_equal_approx(Income.preview(model, 1, 72.0, 0).handbooks, 650.0)
		and model.class_hourly_income().wood == 120, "live previews show the current rate")
	f.clock.wins = [26, 3]
	var boundary := 20001 * 86400
	var effective := model._effective_seconds(7200, boundary + 3600.0)
	check(is_equal_approx(effective, 7200.0) and f.clock.wins == [0, 0] and f.clock.seconds == 3600,
		"crossing midnight resets daily wins at full speed")
	var start := boundary + 3600
	var one := model._effective_seconds(49 * 3600, start + 49 * 3600)
	f.clock.day = 20001
	f.clock.seconds = 3600.0
	var pieces := 0.0
	for i in 49:
		pieces += model._effective_seconds(3600, start + (i + 1) * 3600)
	check(is_equal_approx(one, pieces) and f.clock.seconds == 7200, "multi-day credit matches hourly settlement")
