extends SceneTree

const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const Cert = Income.Certificates
const Expedition = Cert.Expedition

var latest := {}
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _select(model: Model, index: int) -> void:
	var s := model.state
	var stage := Expedition.stage_id_at(index)
	s.cleared.append(stage)
	var cells := Expedition.smart_default_placements(Expedition.map_of(index), s.party, s.roster, s.slots)
	check(Cert.record(s.five_class, 0, Cert.freeze(s.five_class, index, cells), 100).ok, "record stage")
	check(Cert.switch(s.five_class, 0, stage, cells).ok, "select stage")


func _wallet(model: Model) -> Array:
	var s := model.state
	return [s.gold, s.five_class.handbooks, s.five_class.drops, s.five_class.certificates, Income.rates(model, 0)].duplicate(true)


func _tick_realtime(p: Provider, frames: int) -> void:
	# Feeding 50 ms every 2 ms measures worker starvation instead of playback speed.
	for i in frames:
		OS.delay_msec(50)
		p.tick(0.05)


func _watch(p: Provider, expected: String) -> void:
	var wallet := _wallet(p.model)
	var before := float(p.run.snapshot().elapsed)
	p.set_playback_speed(2.0)
	_tick_realtime(p, 10)
	var elapsed := float(p.run.snapshot().elapsed) - before
	check(absf(elapsed - 0.5) < 0.08 and latest.get("playback_speed") == 1.0, "1x elapsed %f" % elapsed)
	for i in 5000:
		if not p.run.active(): break
		p.tick(0.2)
		OS.delay_usec(1000)
	var snap := p._last_snap
	print("Stage ", p.stage_index + 1, " ", snap.get("result"), " ", snap.get("elapsed"), "s")
	check(snap.get("result") == expected and not p.run.active(), "real combat " + expected)
	check(_wallet(p.model) == wallet, "no payout or certificate change " + expected)
	var encounter := p._encounter_id
	p.tick(Provider.REPEAT_DELAY + 0.5)
	check(p.run.active() and p._encounter_id > encounter and p._background, "restart " + expected)
	p.leave_background()


func _test_stone_ticks() -> void:
	const Settlement = preload("res://scripts/models/expedition/drop_settlement.gd")
	const Command = preload("res://scripts/models/actions/certificate_command.gd")
	var m := Model.new()
	var f: Dictionary = m.state.five_class
	var old := Settlement.Drops.initial()
	old.erase("stone_ticks")
	check(Settlement.Drops.valid(old) and Settlement.Drops.restore(old).stone_ticks == 0, "old save starts with no specialty credit")
	old.stone_ticks = 12
	check(not Settlement.Drops.valid(old), "reject invalid specialty credit")
	m.state.cleared.append(Expedition.stage_id_at(3))
	_select(m, 4)
	f.idle_scrolls = 2
	var before := int(f.equipment.wallet.stone)
	var quote := Command.scroll(m, "0:1", false)
	check(quote.ok and not quote.materials.has("stone") and f.drops.stone_ticks == 0, "preview does not spend or credit")
	check(Command.scroll(m, "0:1", true).ok and f.drops.stone_ticks == 6, "scroll adds six intervals")
	check(Command.scroll(m, "0:1", false).materials.get("stone") == 1 and f.drops.stone_ticks == 6, "preview includes carry")
	_select(m, 0)
	Settlement.advance(m, 600.0, "online")
	check(f.drops.stone_ticks == 6, "other stages do not consume specialty progress")
	_select(m, 14)
	Settlement.advance(m, 3000.0, "offline")
	check(f.drops.stone_ticks == 11 and f.equipment.wallet.stone == before, "no early stone")
	check(Settlement.Drops.restore(JSON.parse_string(JSON.stringify(f.drops))).stone_ticks == 11, "specialty survives save")
	Settlement.advance(m, 600.0, "online")
	check(f.equipment.wallet.stone == before + 1 and f.drops.stone_ticks == 0, "stone credited once after twelve ticks")


func _initialize() -> void:
	_test_stone_ticks()
	var model := Model.new()
	var p := Provider.new(model)
	p.battle_changed.connect(func(frame: Dictionary): latest = frame)
	p.set_playback_speed(2.0)
	_select(model, 0)
	_tick_realtime(p, 12)
	check(p.show_background(), "attach to real simulation")
	check(float(p.run.snapshot().elapsed) > 0.0 and float(p.run.snapshot().elapsed) <= 0.61, "hidden simulation ticks at 1x")
	_watch(p, "victory")
	_select(model, 4)
	model.state.party.pop_back()
	_tick_realtime(p, 10)
	check(p.show_background() and p.stage_index == 4, "active map changed")
	check(p.run._party == model.state.party and p.run._party.size() == 1, "current party replaces historical lineup")
	_watch(p, "defeat")
	check(p.show_background(), "reopen ongoing defeat replay")
	var hidden := p.run
	var wallet := _wallet(model)
	p.leave_background()
	for i in 5000:
		if not hidden.active(): break
		p.tick(0.2)
		OS.delay_usec(1000)
	for i in 6:
		p.tick(0.1)
		OS.delay_usec(2000)
	check(p.show_background() and p.run != hidden and float(p.run.snapshot().elapsed) > 0.0, "hidden defeat restarts without opening viewer")
	check(_wallet(model) == wallet, "unobserved defeat does not change rewards")
	p.leave_background()
	p.close_idle()
	var fresh := Model.new()
	var challenge := Provider.new(fresh)
	fresh.state.cleared.append(Expedition.stage_id_at(0))
	challenge.stage_index = 0
	var s := fresh.state
	var cells := Expedition.smart_default_placements(Expedition.map_of(0), s.party, s.roster, s.slots)
	challenge._opening = Cert.freeze(s.five_class, 0, cells)
	challenge.settle_next()
	check(challenge._deploying and not challenge.run.active(), "await deployment")
	challenge.confirm_deployment()
	check(challenge.run.active() and challenge.stage_index == 1, "confirmed stage 1 to 2")
	for i in 5000:
		if not challenge.run.active(): break
		challenge.tick(0.2)
		OS.delay_usec(1000)
	var encounter := challenge._encounter_id
	var report: Dictionary = challenge._last_snap.get("settlement", {})
	print("Confirmed stage 2 ", challenge._last_snap.get("result"), " ", challenge._last_snap.get("elapsed"), "s")
	check(report.get("first_clear", false) and not report.get("auto", true), "first clear awaits player")
	challenge.tick(Provider.REPEAT_DELAY + 1.0)
	check(not challenge.run.active() and challenge.stage_index == 1 and not challenge._deploying and encounter == challenge._encounter_id, "no automatic challenge")
	challenge.return_to_map()
	challenge.close_idle()
	print("Idle playback ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
