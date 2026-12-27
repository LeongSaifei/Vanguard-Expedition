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
	check(not Drops.resolve(model, "preference:1:", true).ok and d.seconds[1] == 123, "same")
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
	check(total_books == 32000 and Drops.Rules.first_clear_xp(10, 1) == 100 and Drops.Rules.first_clear_xp(19, 5) == 200,
		"main stage handbook budget before specialty gifts")
	var original_book := Drops.book
	Drops.book = original_book.duplicate(true)
	var old_iron := int(Drops.materials(8).get("iron", 0))
	Drops.book.refining = {"bog_ore": {"stage": 8, "target": "iron", "units": 2}}
	check(Drops.materials(8).iron == old_iron + 2 and Drops.materials(7).get("iron", 0) == 0, "stage-specific refining")
	Drops.book = original_book
	var gift := Drops.first_clear(1)
	check(gift.purple == 20 and gift.iron >= 24 and gift.hide == 12 and gift.dust == 4, "plans")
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
	_orders()
	_distribution()
	_integration()
	_lessons()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _orders() -> void:
	const Store = preload("res://scripts/services/save_store.gd")
	const Tx = preload("res://scripts/models/actions/progression_transactions.gd")
	var live := preload("res://scripts/models/roster/five_class_model.gd").new()
	var s: Dictionary = live.state
	var f: Dictionary = s.five_class
	check(not f.has("gold_order") and Drops.order_status(s).remaining == 0, "old saves have no debt")
	for index in 75:
		if index == 74:
			check(not live.execute("five_drop", "order:armor::0").ok, "75 required")
		live.five_victory(index / 5, index % 5 + 1, 0, false)
	s.gold = 17999
	check(not live.execute("five_drop", "order:armor::0").ok and s.gold == 17999, "no partial prepayment")
	s.gold = 80000
	check(not live.execute("five_drop", "order:weapon::0").ok, "choose profession first")
	check(live.availability("five_drop", "order:armor::0").cost == 18000 and s.gold == 80000, "pure quote")
	check(live.execute("five_drop", "order:armor::0").ok and s.gold == 62000, "prepaid")
	check(not live.execute("five_drop", "order:armor::0").ok and s.gold == 62000, "only one pending")
	s.gold = Drops.Rules.BALANCE_CAP
	check(not live.execute("five_drop", "order:cancel:armor:0").ok and f.gold_order.slot == "armor", "refund overflow")
	s.gold = 62000
	check(live.execute("five_drop", "order:cancel:armor:0").ok and s.gold == 80000, "full refund")
	check(not live.execute("five_drop", "order:cancel:armor:0").ok and s.gold == 80000, "no duplicate refund")
	check(live.execute("five_drop", "preference:0:mage").ok and live.execute("five_drop", "order:weapon:mage:0").ok, "weapon order")
	check(live.execute("five_drop", "preference:0:ranger").ok, "can change ordinary drops")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(live.export_state()))
	var saved: Dictionary = Store.validate(raw)
	check(not saved.is_empty() and saved.five_class.gold_order.job == "mage", "pending order persists")
	raw.five_class.gold_order.used = 1
	check(Store.validate(raw).is_empty(), "reject overdrawn order")
	raw.five_class.gold_order.used = -1
	check(Store.validate(raw).is_empty(), "reject negative usage")
	if saved.is_empty(): return
	live.restore_state(saved)
	s = live.state
	f = s.five_class
	var gold := {"slot":"armor", "job":"", "series":"atk", "q":4, "affix":Drops.Affixes.roll_options(4)[0]}
	var white := {"slot":"armor", "job":"", "series":"atk", "q":0}
	check(Tx.receive_loot(live, [white], "online").ok and f.gold_order.used == 0, "white does not consume")
	f.progression.warehouse.auto[4] = "all"
	var full := f.duplicate(true)
	full.serial = Warehouse.SERIAL_LIMIT
	var held := Warehouse.receive(full, [gold], "online", {})
	check(held.receipt.held == 1 and Warehouse.commit(full, held.changes) and full.gold_order.used == 1, "pending storage counts")
	full.gold_order = f.gold_order.duplicate()
	full.progression.warehouse.batches.values()[0].count = Warehouse.PENDING_LIMIT
	var paused := Warehouse.receive(full, [gold], "online", {})
	check(paused.receipt.paused == 1 and Warehouse.commit(full, paused.changes) and full.gold_order.used == 0, "full warehouse preserves order")
	var before := int(f.serial)
	var result := Tx.receive_loot(live, [gold, gold], "offline")
	check(result.ok and result.plan.receipt.salvaged == 1 and result.plan.receipt.stored == 1, "only first gold protected")
	var item: Dictionary = f.inventory.get(str(before + 1), {})
	check(item.get("job") == "mage" and item.slot == "weapon" and item.affix == gold.affix and item.series == gold.series, "fixed job, same affix and series")
	check(f.gold_order.used == 1 and not live.execute("five_drop", "order:armor::1").ok, "first quota spent")
	for index in range(75, 81): live.five_victory(index / 5, index % 5 + 1, 0, false)
	check(Drops.order_status(s).remaining == 2, "81 adds two")
	check(live.execute("five_drop", "order:trinket::1").ok and Tx.receive_loot(live, [gold], "online").ok, "deliver online")
	check(live.execute("five_drop", "order:armor::2").ok, "last order")
	var cert := live.Income.Certificates
	var cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(80)).all[0]
	var opening := cert.freeze(f, 80, {live.party_of(0)[0]: cell})
	check(cert.record(f, 0, opening, 90).ok and cert.switch(f, 0, opening.stage_id, opening.cells).ok, "late certificate")
	live.dispatch(0, 80)
	f.idle_scrolls = 1
	check(live.availability("five_scroll", "0:1").ok and f.gold_order.used == 2, "preview preserves order")
	# Force only the regular rolls to gold in this isolated fixture, keeping basic rolls intact.
	var original: Dictionary = Drops.book
	Drops.book = original.duplicate(true)
	Drops.book.bands.back().weights = [1, 1, 0, 0, 9998]
	var scroll := live.execute("five_scroll", "0:1")
	Drops.book = original
	check(scroll.ok and scroll.receipt.get("fulfilled") == "armor" and f.idle_scrolls == 0, "scroll honors exactly one order")
	check(f.gold_order.used == 3 and not live.execute("five_drop", "order:armor::3").ok, "lifetime cap")
	check(not Store.validate(JSON.parse_string(JSON.stringify(live.export_state()))).is_empty(), "completed orders persist")
	check(is_equal_approx(Drops.salvage_hourly(81, [true,true,true,false,false])*24, 10833.264), "plain blue preview")
	check(is_equal_approx(Drops.salvage_hourly(81, [false,false,false,false,"below_max"])*24, 139.968), "affix filter preview")


func _distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	var slots := {}
	var jobs := {}
	var series := {}
	var items := []
	var valid := true
	var totals := [0, 0, 0, 0, 0]
	var enchanted := [0, 0, 0, 0, 0]
	for i: int in 30000:
		if i < 1000: valid = valid and Drops.roll(100, "mage", rng, true).q < 2
		var item := Drops.roll(100, "mage" if i < 15000 else "", rng)
		totals[item.q] += 1
		if item.has("affix"):
			enchanted[item.q] += 1
			valid = valid and Drops.Affixes.valid(item.q, item.affix)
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
	for q in 5:
		var expected := float(Drops.book.affix_percent[q]) / 100.0
		var tolerance := 0.0 if expected in [0.0, 1.0] else 0.04
		check(totals[q] > 0 and absf(float(enchanted[q]) / totals[q] - expected) <= tolerance, "drop affix %d" % q)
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
	var cap := 2
	for index in 30:
		var stage := index + 1
		check(live.party_cap() == cap, "before %d" % stage)
		var camp: int = s.camp
		live.five_victory(index / 5, index % 5 + 1, 0, false)
		if stage in [3, 8, 15, 30]:
			cap += 1
			var count: int = s.roster.size()
			live.five_victory(index / 5, index % 5 + 1, 0, false)
			check(s.roster.size() == count and s.camp == camp, "no repeat award or camp change %d" % stage)
			var saved: Dictionary = store.validate(JSON.parse_string(JSON.stringify(live.export_state())))
			check(not saved.is_empty() and live.Rules.party_limit(saved) == cap, "persist cap %d" % stage)
		check(live.party_cap() == cap and s.party_b.is_empty(), "after %d" % stage)
		if stage == 9: check(f.drops.stones.break_1 == 1, "initial stone")
		if stage == 10:
			check(f.drops.stones.break_1 == 4, "enough to break all four members")
			live.five_victory(1, 5, 0, false)
			check(f.drops.stones.break_1 == 4, "no repeat stones")
		if stage == 29: check(not live.execute("five_squad_gift", "mage").ok, "gift locked")
	check(s.roster.size() == 5 and live.execute("five_squad_gift", "mage").ok, "choose sixth recruit")
	check(not live.execute("five_squad_gift", "mage").ok and s.roster.size() == 6, "gift once")
	var cert := live.Income.Certificates
	var cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(0)).all[0]
	cert.record(f, 0, cert.freeze(f, 0, {live.party_of(0)[0]: cell}), 90)
	live.dispatch(0, 0)
	var stock := int(f.inventory.size())
	live.tick(299.5)
	check(f.inventory.size() == stock, "not yet due")
	var raw_before: Dictionary = s.materials.duplicate()
	live.tick(300.0)
	check(f.inventory.size() == stock + 1 and raw_before == s.materials, "basic gear only at five minutes")
	live.dispatch(0, 0)
	live.tick(0.5)
	check(f.inventory.size() == stock + 2 and f.drops.seconds == [0.0, 0.0], "two payouts")
	live.tick(4.125)
	var next_cell: Vector2i = cert.Expedition.deployable_cells(cert.Expedition.map_of(2)).all[0]
	var opening := cert.freeze(f, 2, {live.party_of(0)[0]: next_cell})
	cert.record(f, 0, opening, 90)
	cert.switch(f, 0, opening.stage_id, opening.cells)
	live.dispatch(0, 2)
	check(f.drops.seconds == [0.0, 0.0], "change resets one team")
	var raw: Dictionary = store.validate(JSON.parse_string(JSON.stringify(live.export_state())))
	check(not raw.is_empty(), "single squad save")
	if not raw.is_empty():
		live.restore_state(raw)
		check(live.state.five_class.drops.seconds == [0.0, 0.0], "persisted remainder")
		live.advance_offline(live.state.last_seen, live.state.last_seen + 600)
		check(live.state.five_class.inventory.size() == stock + 4, "offline through same receiver")
	var waiting := preload("res://scripts/models/roster/five_class_model.gd").new()
	var w: Dictionary = waiting.state
	var spare := ""
	while w.roster.size() < waiting.Rules.MEMBER_LIMIT:
		spare = waiting.Rules.add_individual(w, "mage")
		if spare.is_empty(): break
	waiting.five_victory(0, 3, 0, false)
	check(w.five_class.get("waiting_recruits", []) == ["knight"], "full roster queues reward")
	w.camp_hub.guide_tasks.skip_all = true
	w.cleared.append("stage_007")
	var quote := waiting.availability("five_dismiss", spare)
	check(quote.ok and waiting.execute("five_dismiss", quote.confirm).ok and w.roster.size() == 200
		and w.roster.back().archetype == "knight" and w.five_class.waiting_recruits.is_empty(), "free slot delivers queued recruit")


func _lessons() -> void:
	var live := preload("res://scripts/models/roster/five_class_model.gd").new()
	var store := preload("res://scripts/services/save_store.gd")
	var s: Dictionary = live.state
	var original := {"hp":6, "atk":6, "def":6}
	check(s.party == ["rogue", "ranger"] and live.party_cap() == 2, "initial pair")
	check(not live.execute("five_build", "fire").ok and not live.execute("five_hire", "1").ok, "no early shortcut")
	for index in 9:
		var result := live.five_victory(index / 5, index % 5 + 1, 0, false)
		var task: String = BeginnerGuide.LESSONS[index + 1]
		if task == "talent":
			check(live.execute("five_study", "rogue@10").ok, "earn first basic point")
		if task != "formation": check(live.execute("beginner_guide_visit", task).ok, "learn " + task)
		match index + 1:
			1:
				check(result.get("kit", false) and s.five_class.inventory.size() == 3, "starter set")
				live.five_victory(0, 1, 0, false)
				check(s.five_class.inventory.size() == 3, "no second kit")
				check(live.execute("five_wear", "rogue@weapon@1").ok, "actual wear")
			2: check(live.party_cap() == 2, "two positions before stage three")
			3, 4:
				if index == 2:
					check(live.toggle_party(s.roster.back().id), "join knight")
					check("formation" in s.camp_hub.guide_tasks.done, "join lesson")
					check(live.execute("five_study", "rogue@3").ok, "study")
				if index == 3:
					for uid: String in s.party:
						check(s.five_class.members[uid].aptitude == original, "fixed aptitude")
					check(s.five_class.idle_scrolls == 3 and not live.execute("five_scroll", "0:1").ok, "no certificate")
					check(live.execute("beginner_guide_visit", "idle_preview").ok, "preview completes guide")
					check(not live.availability("beginner_guide_visit", "idle_preview").ok, "no duplicate preview")
					check(s.five_class.idle_scrolls == 3, "no scroll lost")
			5:
				var req := {"action":"enhance", "expected_revision":s.five_class.progression.revision, "target_uid":"1"}
				check(live.execute("five_progression", JSON.stringify(req)).ok, "enhance")
			6: check(live.execute("five_build", "fire").ok, "campfire")
			7: check(live.execute("five_hire", "1").ok, "recruit")
			8:
				check(live.execute("five_aptitude", "rogue@promotion@0@0").ok, "promote")
				check(live.execute("five_aptitude", "rogue@keep@1@0").ok, "keep original")
			9:
				var req := {"action":"talents", "target_uid":"rogue", "expected_revision":s.five_class.progression.revision,
					"edits":[{"id":"rogue.basic.a1", "rank":1}]}
				check(live.execute("five_progression", JSON.stringify(req)).ok, "talent")

		if task != "formation":
			check(task in s.camp_hub.guide_tasks.done, "record " + task)
		var restored := store.validate(JSON.parse_string(JSON.stringify(live.export_state())))
		check(not restored.is_empty() and restored.camp_hub.guide_tasks == s.camp_hub.guide_tasks, "restore " + task)
	var old := preload("res://scripts/models/roster/five_class_model.gd").new()
	preload("res://tests/gameplay/test_lobby.gd").prepare_legacy_roster(old)
	old.state.five_class.erase("idle_scrolls")
	var legacy := old.state
	for stage in 10:
		old.five_victory(stage / 5, stage % 5 + 1, 0, false)
	check(legacy.roster.size() == 4 and legacy.party_b.is_empty() and old.party_cap() == 4, "legacy single squad")
