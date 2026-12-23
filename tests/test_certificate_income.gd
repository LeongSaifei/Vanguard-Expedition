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
	check(f.get("starter_scroll", false) and f.idle_scrolls == 1, "intro scroll survives restore")
	model.five_victory(0, 4, 0, false)
	check(f.idle_scrolls == 1, "repeat cannot mint a second voucher")
	var previous_gold := int(s.gold)
	s.gold = Income.Rules.BALANCE_CAP - 719
	check(not model.execute("five_scroll", "0:1").ok and f.idle_scrolls == 1 and f.starter_scroll, "overflow preserves introductory voucher")
	s.gold = previous_gold
	var original := s.duplicate(true)
	var quote: Dictionary = model.availability("five_scroll", "0:1")
	check(quote.ok and quote.preview.stage == 4 and quote.preview.gold == 720 and quote.preview.handbooks == 900 and s == original, "fixed preview on stage one")
	var gift: Dictionary = model.execute("five_scroll", "0:1")
	check(gift.ok and gift.receipt.stored == 6 and s.gold == original.gold + 720 and f.handbooks == original.five_class.handbooks + 900, "fixed payout")
	check(f.idle_scrolls == 0 and not f.has("starter_scroll") and not model.execute("five_scroll", "0:1").ok, "voucher spent once")
	check(f.team_books == original.five_class.team_books and f.team_gold == original.five_class.team_gold, "fractions preserved")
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
	check(result.ok and f.idle_scrolls == 0 and s.gold == before.gold + 1440 and f.handbooks == before.five_class.handbooks + 1200, "two hours for A only")
	check(result.get("receipt", {}).get("stored") == 12, "six rolls per hour")
	check(f.drops.seconds == before.five_class.drops.seconds and s.game_seconds == before.game_seconds and s.last_seen == before.last_seen and s.wood == before.wood, "scroll never advances camp")
	for uid: String in Cert.active(f, 1).cells:
		check(f.members[uid] == before.five_class.members[uid], "B unaffected")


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
	for stage in range(1, 11):
		model.five_victory((stage - 1) / 5, (stage - 1) % 5 + 1, 0, false)
	check(model._credit_production(3600).gold == 0, "no income from global clear")
	for team in 2:
		var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(0)).all[0]
		var opening := Cert.freeze(f, 0, {model.party_of(team)[0]: cell})
		check(Cert.record(f, team, opening, 90).ok, "record")
	var veteran := s.duplicate(true)
	veteran.camp_hub.erase("guide_tasks")
	veteran.cleared = veteran.cleared.slice(0, 5)
	var active := Cert.active(f, 1)
	check(Income.eligible(veteran, 1, active.stage_id), "old stage-five team keeps income")
	veteran.camp_hub.guide_tasks = preload("res://scripts/contracts/guide/beginner_guide.gd").fresh()
	check(not Income.eligible(veteran, 1, active.stage_id), "fresh team waits for stage ten")
	var bonus_gold := 0
	var bonus_books := 0
	for n in range(3, 11):
		var bundle := Income.Drops.first_clear(n)
		bonus_gold += int(bundle.get("gold", 0))
		bonus_books += int(bundle.get("handbooks", 0))
		check(int(bundle.get("gold", 0)) <= 3500 and int(bundle.get("handbooks", 0)) <= 1500, "intro gift peak %d" % n)
	check(bonus_gold == 10500 and bonus_books == 6800, "onboarding gift budget")
	var saved_teams := JSON.parse_string(JSON.stringify(model.export_state())) as Dictionary
	check(not preload("res://scripts/services/save_schema.gd").validate(saved_teams).is_empty(), "both unlocked teams survive reload")
	var isolated := Model.new()
	var decoded := preload("res://scripts/services/save_schema.gd").validate(saved_teams)
	isolated.restore_state(decoded)
	_check_scroll(isolated)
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
