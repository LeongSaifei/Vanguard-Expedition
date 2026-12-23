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
	if Guide.locked_until(model.state, "idle") > 0:
		return _blocked(GameText.five_class("cert.team_locked"))
	var input: Variant = JSON.parse_string(raw) if raw.length() < 4096 else null
	if not input is Dictionary or input.get("team") != 0.0 or input.get("op") not in ["start","stop"] or not input.get("id") is String:
		return _reply("stale")
	var f: Dictionary = model.state.five_class
	var team := int(input.team)
	var op := str(input.op)
	var book := Cert.snapshot(f, team)
	var record: Dictionary = book.best.get(input.id, {})
	if record.is_empty() or request(team, op, record) != raw:
		return _reply("stale")
	if op == "stop":
		if book.active != input.id: return _reply("stale")
		if apply:
			Cert.stop(f, team)
			model.dispatch(team, -1)
			model.notify_changed()
		return _reply("stopped")
	if not model.expedition_cleared(input.id):
		return _reply("locked")
	var dest := f if apply else f.duplicate(true)
	var status := Cert.switch(dest, team, input.id, record.cells)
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
	if parts.size() != 2 or parts[0] != "0" or not parts[1].is_valid_int():
		return _reply("stale")
	var team := int(parts[0])
	var count := int(parts[1])
	if not Guide.allowed(model.state, "scroll") or count < 1 or str(count) != parts[1] or count > int(f.get("idle_scrolls", 0)):
		return _blocked(GameText.battle_ui("idle.short"))
	var cert := Cert.active(f, team)
	if cert.is_empty() or not Income.eligible(model.state, team, cert.stage_id) or not Cert._check(f, team, cert).ok:
		return _blocked(GameText.battle_ui("idle.inactive"))
	var blocked := _blocked(GameText.battle_ui("idle.full"))
	var stock := Warehouse._warehouse(f)
	var slots := mini(Warehouse.CAPACITY - Income.Rules.bag_size(f), Warehouse.SERIAL_LIMIT - int(f.serial))
	var bundles := count * (3600 / Settlement.INTERVAL)
	var rolls := count * (3600 / Settlement.BASIC_INTERVAL)
	var pending := Warehouse.PENDING_LIMIT - Warehouse._held(stock)
	if int(f.get("progression", {}).get("revision", 0)) >= Settlement.Transactions.MAX_REVISION: return blocked
	if rolls > pending + slots or (stock.auto.any(func(mode: Variant) -> bool: return not mode is bool or mode) and rolls > pending):
		return blocked
	var rate := Income.rates(model, team)
	var batch := int(Income.Rules.book.income.payout.gold)
	var gold := batch * Income._units(f.team_gold.duplicate(), team, count * rate.gold / batch)
	var books := Income._units(f.team_books.duplicate(), team, count * rate.handbooks)
	var stage := int(cert.index) + 1
	var draft: Dictionary = model.state.duplicate(true)
	var materials := Settlement.Drops.accrue(draft.five_class.drops, stage, bundles)
	draft.gold += gold
	draft.five_class.handbooks += books
	if draft.gold > Income.Rules.BALANCE_CAP or draft.five_class.handbooks > Income.Rules.BALANCE_CAP or Settlement.Drops.grant(draft, materials) != materials:
		return blocked
	var result := _reply("started")
	result.reason = GameText.battle_ui("idle.quote") % [count, stage, gold, books, rolls]
	result.materials = materials
	result.preview = {"stage": stage, "hours": count, "team": team, "gold": gold, "handbooks": books, "xp": 0, "gear": rolls}
	if not apply: return result
	var items := []
	var rng := RandomNumberGenerator.new()
	Settlement.append_gear(items, stage, f.drops.preferences[team], rng, 0.0, count * 3600.0)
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
	f.drops.stone_ticks = int(draft.five_class.drops.get("stone_ticks", 0))
	f.idle_scrolls -= count
	Guide.record(model.state, "scroll")
	var paid := Income.credit(model, count * 3600.0, team)
	model.state.gold += paid.gold
	Settlement.Drops.grant(model.state, materials)
	result.receipt = loot.plan.receipt
	result.reason = GameText.battle_ui("idle.paid") % [count, paid.gold, paid.handbooks, result.receipt.stored, result.receipt.held, result.receipt.salvaged]
	model.notify_changed()
	model.end_change_batch()
	return result


static func record_victory(model: RefCounted, team: int, opening: Dictionary, seconds: float, first: bool) -> Dictionary:
	var f: Dictionary = model.state.five_class
	var result := Cert.record(f, team, opening, seconds)
	result.enabled = Cert.active(f, team).get("stage_id") == opening.stage_id
	result.auto_started = first and opening.index == 0 and result.enabled
	if result.enabled: model.dispatch(team, int(opening.index))
	return result


static func refresh_report(model: RefCounted, team: int, report: Dictionary) -> bool:
	var cert: Dictionary = report.get("certification", {})
	if cert.is_empty(): return false
	cert.enabled = model.idle_status(team).active == report.stage_id
	cert.erase("feedback")
	cert.erase("auto_started")
	return true


static func switch_from_report(model: RefCounted, team: int, report: Dictionary) -> bool:
	var cert: Dictionary = report.get("certification", {})
	if not cert.get("ok", false) or cert.get("enabled", false): return false
	var book: Dictionary = model.class_certificates(team)
	var record: Dictionary = book.selected.get(report.stage_id, {})
	if record.is_empty() or book.active == report.stage_id: return false
	var result: Dictionary = model.execute("five_certificate", record.command)
	if not result.ok:
		cert.feedback = result.reason
		return false
	report.merge({"auto": false, "auto_next": false, "delay": 0.0, "countdown": 0}, true)
	cert.enabled = true
	cert.erase("feedback")
	return true
