extends SceneTree
## In-memory warehouse regressions, including two teams away for 168 hours.
const W = preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd")
const DROP := {"slot": "weapon", "q": 3, "job": "knight", "series": "atk"}
const ID := "weapon:knight:atk:3"
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	_capacity()
	_auto()
	_affix_filters()
	_protection()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _filled(count: int) -> Dictionary:
	var f := {"members": {}, "serial": 0, "inventory": {}}
	var items := []
	items.resize(count)
	items.fill(DROP)
	var plan := W.receive(f, items, "online", {})
	check(not f.has("progression") and W.page(f).used == 0, "read only")
	check(W.commit(f, plan.changes), "initial fill")
	return f


func _capacity() -> void:
	var f := _filled(2617)
	var view := W.page(f, {}, 90)
	check(view.used == 600 and view.pending_count == 2016 and f.serial == 600, "capacity")
	check(view.page == 19 and view.pages == 20 and view.items[29].uid == "1", "last page")
	var w: Dictionary = view.warehouse
	check(w.batches.size() == 1 and w.batches[ID].count == 2016, "single stack")
	check(W.restore(JSON.parse_string(JSON.stringify(w))) == w, "round trip")
	w.batches[ID].count += 1
	check(not W.valid(w) and W.page(f).pending_count == 2016, "reject overfull, detached")
	w.batches[ID].count = 1.1
	check(not W.valid(w), "fraction")
	w.batches[ID].count = 1
	w.batches[ID].q = 4
	check(not W.valid(w), "key mismatch")
	var plan := W.receive(f, [DROP], "offline", {})
	check(plan.receipt.paused == 1 and plan.gain.is_empty(), "pause")
	var req := {"action": "claim_batch", "count": 2, "batch_id": ID}
	check(not W.quote(f, req).ok, "full")
	f.members.a = {"items": {"weapon": "1"}}
	check(not W.quote(f, req).ok and W.page(f).used == 599, "no partial claim")
	plan = W.quote(f, {"action": "salvage", "uids": ["2"]})
	check(W.commit(f, plan.changes), "free space")
	plan = W.quote(f, req)
	check(W.commit(f, plan.changes) and f.serial == 602 and not f.inventory.has("2"), "fresh IDs")
	req.action = "salvage_batch"
	req.count = 2014
	plan = W.quote(f, req)
	check(plan.gain.iron == 22 * 2014 and plan.gain.purple == 9 * 2014, "round per unit")
	check(W.commit(f, plan.changes) and f.serial == 602 and not W.quote(f, req).ok, "single payout")


func _auto() -> void:
	var f := _filled(600)
	var req := {"action": "auto_salvage", "q": 4, "enabled": true}
	check(not W.quote(f, req).ok, "confirm gold")
	req.confirm_gold = true
	check(W.quote(f, req).ok, "gold accepted")
	req.q = 3
	check(W.commit(f, W.quote(f, req).changes), "enable")
	var balances := {"gold": 0, "iron": 0, "purple": 0}
	for source in ["offline", "online"]:
		var plan := W.receive(f, [DROP, DROP], source, balances)
		check(plan.gain.iron == 44 and plan.receipt.salvaged == 2 and plan.receipt.quality[3] == 2, source)
	for source in ["first_clear", "gift", "craft", "migration"]:
		var plan := W.receive(f, [DROP], source, balances)
		check(plan.gain.is_empty() and plan.receipt.held == 1, source)
	balances.purple = W.Rules.BALANCE_CAP
	var overflow := W.receive(f, [DROP], "offline", balances)
	check(overflow.gain.is_empty() and overflow.receipt.held == 1, "retain on overflow")


func _affix_filters() -> void:
	var f := _filled(0)
	var balances := {"gold": 0, "iron": 0, "purple": 0, "gold_mat": 0}
	var blue := DROP.duplicate()
	blue.q = 2
	var low := blue.duplicate()
	low.affix = W.Affixes.roll_options(2, "received")[8]
	var best := blue.duplicate()
	best.affix = W.Affixes.roll_options(2, "received").back()
	var purple := DROP.duplicate()
	purple.affix = W.Affixes.roll_options(3, "atk")[0]
	var gold := DROP.duplicate()
	gold.q = 4
	gold.affix = W.Affixes.roll_options(4, "hp")[0]
	var req := {"action": "auto_salvage", "q": 2, "enabled": true, "mode": "below_max"}
	check(W.commit(f, W.quote(f, req).changes), "blue below maximum")
	req = {"action": "auto_salvage", "q": 3, "enabled": true}
	check(W.commit(f, W.quote(f, req).changes), "legacy purple plain only")
	var items := [blue, low, best, DROP, purple, gold]
	for source in ["online", "offline"]:
		var plan := W.receive(f, items, source, balances)
		check(plan.ok and plan.receipt.salvaged == 3 and plan.receipt.stored == 3
			and plan.changes.add[0].affix == best.affix and plan.changes.add[1].affix == purple.affix
			and plan.changes.add[2].affix == gold.affix, source + " independent filters")
	var full := _filled(600)
	var held := W.receive(full, [low, best, best], "offline", balances)
	var saved := W.restore(JSON.parse_string(JSON.stringify(held.changes.warehouse)))
	check(saved.batches.size() == 2 and saved.batches[W._key(best)].count == 2, "stack by exact roll")
	f.progression.warehouse = saved
	var claim := W.quote(f, {"action":"claim_batch", "batch_id":W._key(best), "count":1})
	check(claim.ok and claim.changes.add[0].affix == best.affix, "claim preserves affix")
	saved.batches[W._key(best)].affix.bp += 1
	check(not W.valid(saved), "invalid roll rejected")


func _protection() -> void:
	var f := _filled(8)
	f.inventory["1"].locked = true
	f.inventory["2"].enhance = 1
	f.inventory["3"].affix = {"kind": "atk"}
	f.progression.pending["4"] = {"id": 1}
	f.members.a = {"items": {"weapon": "5"}}
	f.inventory["7"].q = 4
	for uid in ["1", "2", "3", "4", "5", "6", "9", "8"]:
		var req := {"action": "salvage", "uids": ["8", uid]}
		check(not W.quote(f, req, {"6": true}).ok and f.inventory.size() == 8, "protected " + uid)
	var rows: Array = W.page(f).items
	check(rows[0].uid == "7" and rows[1].uid == "2" and rows[2].uid == "8", "sort")
	check(W.page(f, {"locked": true}).total == 1 and W.page(f, {"usable_job": "other"}).total == 0, "filters")
	check(W.page(f, {"series": "atk", "affix": "atk", "job": "knight", "slot": "weapon", "q": 3}).total == 1, "intersection")
