extends SceneTree
const Drops = preload("res://scripts/models/expedition/stage_drops.gd")
const Warehouse = preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd")
const DropPanel = preload("res://scripts/views/residence/stage_drop_panel.gd")
class Fixture extends RefCounted:
	var state: Dictionary


var model := Fixture.new()
var state := {"cleared": [], "materials": {}, "gold": 0,
	"five_class": {"drops": Drops.initial(), "equipment": {"wallet": {}}}}
var failures := 0
var checks := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	model.state = state
	var d: Dictionary = state.five_class.drops
	d.seconds = [121.5, 123.0]
	check(Drops.resolve(model, "preference:0:mage", false).ok and d.seconds[0] == 121.5, "preview")
	check(Drops.resolve(model, "preference:0:mage", true).ok and d.seconds == [0.0, 123.0], "team")
	check(not Drops.resolve(model, "preference:1:armor", true).ok, "job only")
	check(Drops.resolve(model, "preference:1:", true).ok and d.seconds[1] == 123, "same")
	check(not Drops.resolve(model, "convert:1:up:1", true).ok, "gate")
	var sources := {}
	for stage: int in range(1, 101):
		var data := Drops.Rules.Data
		state.cleared.append(data.stage_id(floori(float(stage - 1) / data.STAGES_PER_REGION),
			(stage - 1) % data.STAGES_PER_REGION + 1))
		if stage == 59:
			d.stones.break_3 = 4
			check(not Drops.resolve(model, "convert:3:up:1", true).ok, "fourth stone locked before stage 60")
		if stage == 60:
			check(Drops.resolve(model, "convert:3:up:1", true).ok and d.stones.break_4 == 1
				and d.stones.break_3 == 0, "stage 60 lets an Lv80 team break through before stage 61")
			check(Drops.first_clear(61).break_4 == 1, "stage 61 keeps its first clear stone")
		var gain := Drops.materials(stage)
		check(Drops.grant(state, gain) == gain, "source %d" % stage)
		sources.merge(gain)
		var weights := Drops._weights(stage)
		check(weights.reduce(func(a: float, b: float) -> float: return a + b, 0.0) == 10000, "weights")
		check(not gain.has("gold_mat") or weights[4] > 0, "gold region")
	for key: String in Drops.TIERS + Drops.Rules.RAW + ["handbooks", "aptitude_tickets",
		"stone", "promotion_stones", "purple", "gold_mat"]:
		check(sources.has(key), key)
	check(Drops._weights(60)[4] == 0 and Drops._weights(61)[4] == 30 and Drops._weights(80)[4] == 30
		and Drops._weights(81)[4] == 60 and Drops._weights(100)[4] == 60, "gold gear rates at both campaign boundaries")
	var total_books := 0
	for n in range(1, 101):
		total_books += Drops.Rules.first_clear_xp(floori((n - 1) / 5.0), (n - 1) % 5 + 1)
	check(total_books == 98000 and Drops.Rules.first_clear_xp(10, 1) == 1200 and Drops.Rules.first_clear_xp(19, 5) == 2400,
		"main stage handbook budget before specialty gifts")
	var original_book := Drops.book
	Drops.book = original_book.duplicate(true)
	var old_iron := int(Drops.materials(8).get("iron", 0))
	Drops.book.refining = {"bog_ore": {"stage": 8, "target": "iron", "units": 2}}
	check(Drops.materials(8).iron == old_iron + 2 and Drops.materials(7).get("iron", 0) == 0, "stage-specific refining")
	Drops.book = original_book
	var gift := Drops.first_clear(1)
	check(gift.purple == 20 and gift.iron >= 18 and gift.hide == 9 and gift.dust == 3, "plans")
	check(Drops.grant(state, gift) == gift and Drops.first_clear(2).is_empty(), "workshop")
	for i: int in range(1, 4):
		var key := "break_%d" % i
		d.stones[key] = 4
		check(Drops.resolve(model, "convert:%d:up:1" % i, true).ok and d.stones[key] == 0, "up")
		check(Drops.resolve(model, "convert:%d:down:1" % i, true).ok and d.stones[key] == 2, "loss")
	d.stones.break_1 = Drops.CAP
	check(Drops.grant(state, {"break_1": 5}).is_empty(), "cap")
	check(not Drops.resolve(model, "convert:1:down:1", true).ok, "overflow")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(d))
	check(Drops.valid(saved) and Drops.restore(saved) == d, "save")
	saved.seconds[1] = 600
	check(not Drops.valid(saved), "invalid timer")
	var panel := DropPanel.new()
	panel.setup(Drops.snapshot(model, 0, 81), func(_a: String, _b: String) -> void: pass)
	check(panel.get_child_count() >= 7, "recipes")
	panel.free()
	_distribution()
	_integration()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	var slots := {}
	var jobs := {}
	var series := {}
	var items := []
	var valid := true
	for i: int in 30000:
		var item := Drops.roll(100, "mage" if i < 15000 else "", rng)
		slots[item.slot] = slots.get(item.slot, 0) + 1
		series[item.series] = series.get(item.series, 0) + 1
		if item.slot == "weapon":
			if i < 15000:
				valid = valid and item.job == "mage"
			else:
				jobs[item.job] = jobs.get(item.job, 0) + 1
		else:
			valid = valid and item.job == ""
		if i < 288:
			items.append(item)
	check(valid and jobs.size() == 5 and slots.size() == 3 and series.size() == 6, "domains")
	for n: int in slots.values():
		check(absi(n - 10000) < 500, "slot")
	for n: int in series.values():
		check(absi(n - 5000) < 350, "series")
	for n: int in jobs.values():
		check(absi(n - 1000) < 160, "job")
	var f := {"members": {}, "serial": 0, "inventory": {}}
	var plan := Warehouse.receive(f, items, "offline", {})
	check(plan.ok and plan.receipt.stored == 288, "full day")


func _integration() -> void:
	var live := preload("res://scripts/models/roster/five_class_model.gd").new()
	var store = preload("res://scripts/services/save_store.gd")
	var s: Dictionary = live.state
	var f: Dictionary = s.five_class
	var second := preload("res://scripts/models/expedition/expedition_provider.gd").new(live, 1)
	check(not second.can_deploy(0).ok, "second team locked at start")
	for slot in range(1, 6):
		live.five_victory(0, slot, 0, false)
		if slot == 4:
			check(s.roster.size() == 5 and live.party_cap() >= 5, "five slots and first squad")
	check(s.roster.size() == 10 and s.party_b.size() == 5 and second.can_deploy(0).ok, "boss recruits and unlock")
	var roles := {}
	for uid: String in s.party_b:
		roles[live.Rules.job(uid)] = true
		check(f.members[uid].quality == 0, "white recruit")
	check(roles.size() == 5, "one of each")
	live.five_victory(0, 5, 0, false)
	check(s.roster.size() == 10, "no duplicate team")
	check(f.drops.stones.break_1 == 1, "first stone")
	var cert := live.Income.Certificates
	for team in 2:
		var cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(team)).all[0]
		cert.record(f, team, cert.freeze(f, team, {live.party_of(team)[0]: cell}), 90)
		live.dispatch(team, team)
	var stock := int(f.inventory.size())
	live.tick(599.5)
	check(f.inventory.size() == stock, "not yet due")
	live.dispatch(0, 0)
	live.tick(0.5)
	check(f.inventory.size() == stock + 2 and f.drops.seconds == [0.0, 0.0], "two payouts")
	live.tick(4.125)
	var next_cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(2)).all[0]
	var opening := cert.freeze(f, 2, {live.party_of(0)[0]: next_cell})
	cert.record(f, 0, opening, 90)
	cert.switch(f, 0, opening.stage_id, opening.cells)
	live.dispatch(0, 2)
	check(f.drops.seconds == [0.0, 4.125], "change resets one team")
	var raw: Dictionary = store.validate(JSON.parse_string(JSON.stringify(live.export_state())))
	check(not raw.is_empty(), "two-team save")
	if not raw.is_empty():
		live.restore_state(raw)
		check(live.state.five_class.drops.seconds == [0.0, 4.125], "persisted remainder")
		live.advance_offline(live.state.last_seen, live.state.last_seen + 600)
		check(live.state.five_class.inventory.size() == stock + 4, "offline through same receiver")
	var waiting := preload("res://scripts/models/roster/five_class_model.gd").new()
	var w: Dictionary = waiting.state
	var spare := ""
	while w.roster.size() < waiting.Rules.MEMBER_LIMIT:
		spare = waiting.Rules.add_individual(w, "mage")
		if spare.is_empty(): break
	waiting.five_victory(0, 2, 0, false)
	check(w.five_class.get("waiting_recruits", []) == ["knight"], "full roster queues reward")
	var quote := waiting.availability("five_dismiss", spare)
	check(quote.ok and waiting.execute("five_dismiss", quote.confirm).ok and w.roster.size() == 200
		and w.roster.back().archetype == "knight" and w.five_class.waiting_recruits.is_empty(), "free slot delivers queued recruit")
