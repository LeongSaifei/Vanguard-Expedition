extends RefCounted
## Commands carry the displayed record identity. A stale confirmation never replaces a newer run.
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const Settlement = preload("res://scripts/models/expedition/drop_settlement.gd")
const Warehouse = Settlement.Transactions.Warehouse
const Guide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const Cert = preload("res://scripts/models/expedition/certificates.gd")


static func request(team: int, op: String, record: Dictionary) -> String:
	return JSON.stringify({"team":team, "op":op, "id":record.stage_id, "at":record.at,
		"seconds": record.seconds, "cells":record.cells, "equipment":record.equipment}, "", true, true)


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	if model.state.camp_hub.has("guide_tasks") and not Income.Rules.cleared_stage(model.state, 4):
		return _blocked(GameText.battle_ui("idle.manage"))
	var input: Variant = JSON.parse_string(raw) if raw.length() < 4096 else null
	if not input is Dictionary or input.get("team") not in [0.0,1.0] or input.get("op") not in ["start","stop","replace"] or not input.get("id") is String:
		return _reply("stale")
	var f: Dictionary = model.state.five_class
	var team := int(input.team)
	var op := str(input.op)
	var book := Cert.snapshot(f, team)
	var record: Dictionary = (book.pending if op == "replace" else book.selected).get(input.id, {})
	if record.is_empty() or request(team, op, record) != raw:
		return _reply("stale")
	if op == "stop":
		if book.active != input.id: return _reply("stale")
		if apply:
			Cert.stop(f, team)
			model.dispatch(team, -1)
			model.notify_changed()
		return _reply("stopped")
	if not model.expedition_cleared(input.id) or (team == 1 and not model.second_squad_open()):
		return _reply("locked")
	var dest := f if apply else f.duplicate(true)
	var status := Cert.switch(dest, team, input.id, record.cells, op == "replace")
	if not status.ok:
		var error := _reply(status.reason)
		error.detail = status
		return error
	if apply:
		model.dispatch(team, int(record.index))
		model.notify_changed()
	return _reply("started")


static func _reply(key: String) -> Dictionary:
	var entry := "cert." + key
	return {"ok":key in ["started","stopped"], "reason":GameText.five_class(entry),
		"code":"five.cert." + key, "args":[], "cost":0, "wood":0, "materials":{}}


static func _blocked(reason: String) -> Dictionary:
	var result := _reply("locked")
	result.reason = reason
	return result


## No random roll until consent. Reserve room for every possible drop before drawing.
static func scroll(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var f: Dictionary = model.state.five_class
	var parts := raw.split(":")
	if parts.size() != 2 or parts[0] not in ["0", "1"] or not parts[1].is_valid_int():
		return _reply("stale")
	var team := int(parts[0])
	var count := int(parts[1])
	if not Guide.allowed(model.state, "scroll") or count < 1 or str(count) != parts[1] or count > int(f.get("idle_scrolls", 0)):
		return _blocked(GameText.battle_ui("idle.short"))
	var starter := bool(f.get("starter_scroll", false))
	if starter and count != 1: return _blocked(GameText.battle_ui("idle.starter_first"))
	var cert := Cert.active(f, team)
	if cert.is_empty() or not Income.eligible(model.state, team, cert.stage_id) or not Cert._check(f, team, cert).ok:
		return _blocked(GameText.battle_ui("idle.inactive"))
	var blocked := _blocked(GameText.battle_ui("idle.full"))
	var stock := Warehouse._warehouse(f)
	var slots := mini(Warehouse.CAPACITY - Income.Rules.bag_size(f), Warehouse.SERIAL_LIMIT - int(f.serial))
	var rolls := count * (3600 / Settlement.INTERVAL)
	var pending := Warehouse.PENDING_LIMIT - Warehouse._held(stock)
	if int(f.get("progression", {}).get("revision", 0)) >= Settlement.Transactions.MAX_REVISION: return blocked
	if rolls > pending + slots or (stock.auto.any(func(mode: Variant) -> bool: return not mode is bool or mode) and rolls > pending):
		return blocked
	var rate := Income.rates(model, team)
	var batch := int(Income.Rules.book.income.payout.gold)
	var gold := batch * Income._units(f.team_gold.duplicate(), team, count * rate.gold / batch)
	var books := Income._units(f.team_books.duplicate(), team, count * rate.handbooks)
	var xp := Income._units(f.clock.xp.duplicate(), team, count * rate.xp)
	var halves := int(f.handbook_half)
	for uid: String in cert.cells:
		var hero: Dictionary = model.member_by_id(uid)
		if hero.is_empty(): return _blocked(GameText.battle_ui("idle.inactive"))
		var room := Income.Rules.total_xp(100) - Income.Rules.total_xp(int(hero.level)) - int(f.members[uid].xp)
		if int(hero.level) == 100 or Income.Rules.level_cap(int(model.state.camp), int(f.members[uid].breaks)) >= 100:
			halves += maxi(0, xp - room)
	books += halves >> 1
	# Introductory voucher has a fixed payout and never touches hourly fractions.
	if starter:
		gold = 720
		books = 900
		xp = 0
	var stage := 4 if starter else int(cert.index) + 1
	var materials := {} if starter else Settlement.Drops.materials(stage)
	for key: String in materials: materials[key] *= rolls
	var draft: Dictionary = model.state.duplicate(true)
	draft.gold += gold
	draft.five_class.handbooks += books
	if draft.gold > Income.Rules.BALANCE_CAP or draft.five_class.handbooks > Income.Rules.BALANCE_CAP or Settlement.Drops.grant(draft, materials) != materials:
		return blocked
	var result := _reply("started")
	result.reason = GameText.battle_ui("idle.quote") % [count, stage, gold, books, xp, rolls]
	if starter: result.reason = GameText.battle_ui("idle.starter_quote") % [gold, books, rolls]
	result.materials = materials
	result.preview = {"stage": stage, "hours": count, "team": team, "gold": gold, "handbooks": books, "xp": xp, "gear": rolls}
	if not apply: return result
	var items := []
	var rng := RandomNumberGenerator.new()
	for i in rolls:
		items.append(Settlement.Drops.roll(stage, f.drops.preferences[team], rng))
	var plan := Warehouse.receive(f, items, "online", Settlement.Transactions._balances(model.state))
	if not plan.ok or plan.receipt.paused > 0: return blocked
	var balances := Settlement.Transactions._balances(draft)
	for key: String in plan.gain:
		if plan.gain[key] + balances[key] > Income.Rules.BALANCE_CAP: return blocked
	model.begin_change_batch()
	var loot := Settlement.Transactions.receive_loot(model, items, "online")
	if not loot.ok:
		model.end_change_batch()
		return blocked
	f.idle_scrolls -= count
	Guide.record(model.state, "scroll")
	var paid: Dictionary
	if starter:
		f.erase("starter_scroll")
		paid = {"gold": gold, "handbooks": Income.Rules.credit_handbooks(f, books), "xp": 0}
	else:
		paid = Income.credit(model, count * 3600.0, team)
	model.state.gold += paid.gold
	Settlement.Drops.grant(model.state, materials)
	result.receipt = loot.plan.receipt
	result.reason = GameText.battle_ui("idle.paid") % [count, paid.gold, paid.handbooks, paid.xp, result.receipt.stored, result.receipt.held, result.receipt.salvaged]
	model.notify_changed()
	model.end_change_batch()
	return result
