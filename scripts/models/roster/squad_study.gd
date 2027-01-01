extends RefCounted

const GROUP_PREFIX := "group."
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Guide = preload("res://scripts/contracts/guide/beginner_guide.gd")
const ACTIONS: Array[String] = ["five_team_study", "five_auto_study"]


static func _result(ok: bool, key: String) -> Dictionary:
	return {"ok":ok, "reason":GameText.five_class(GROUP_PREFIX + key), "cost":0, "wood":0, "args":[], "code":"five." + key}


static func offer(model: RefCounted, action: String, raw: String) -> Dictionary:
	if not Guide.allowed(model.state, "level"): return _result(false, "locked")
	if action == "five_auto_study":
		var target := raw.get_slice("@", 0)
		if target not in ["", "party"] and not model.state.five_class.members.has(target): return _result(false, "invalid")
		if raw.contains("@"):
			var reserve := raw.get_slice("@", 1)
			var first := raw.get_slice("@", 2)
			if raw.count("@") != 2 or not reserve.is_valid_int() or reserve.to_int() < 0 or reserve.to_int() > 1000000000:
				return _result(false, "invalid")
			if first != "" and (target != "party" or not model.state.party.has(first)): return _result(false, "invalid")
		return _result(true, "auto")
	var request := raw.get_slice("|", 0)
	var mode := request.get_slice("@", 0)
	var selected: Array = model.state.party
	if request.contains("@"):
		selected = []
		for uid in request.trim_prefix(mode + "@").split(","):
			if uid not in model.state.party or selected.has(uid): return _result(false, "invalid")
			selected.append(uid)
	if mode == "break": return _break_plan(model, selected)
	if not mode.is_valid_int() or str(mode.to_int()) != mode or mode.to_int() < 0 or mode.to_int() > 100:
		return _result(false, "invalid")
	var eligible := []
	for uid: String in selected:
		if not model.member_expedition_locked(uid): eligible.append(uid)
	return _plan(model, eligible, mode.to_int(), model.state.five_class.handbooks)


static func _plan(model: RefCounted, ids: Array, target: int, budget: int, priority := "") -> Dictionary:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var rows := {}
	var order := ids.duplicate()
	if priority in order:
		order.erase(priority)
		order.push_front(priority)
	for uid: String in order:
		var hero: Dictionary = model.member_by_id(uid)
		if hero.is_empty() or not f.members.has(uid): continue
		var d: Dictionary = f.members[uid]
		var cap := Rules.level_cap(int(s.camp), int(d.breaks))
		rows[uid] = {"start":int(hero.level), "level":int(hero.level), "xp":int(d.xp), "cap":mini(cap, target if target > 0 else 100)}
	var remaining := budget
	var changes := {}
	while remaining > 0:
		var lowest := 101
		var chosen := ""
		var price := 0
		for uid: String in rows:
			var row: Dictionary = rows[uid]
			if row.level >= row.cap or row.level >= lowest: continue
			var need := int(Rules.book.xp[row.level - 1]) - int(row.xp)
			if need <= 0: continue
			lowest = row.level
			chosen = uid
			price = need
			if uid == priority: break
		if chosen.is_empty() or price > remaining: break
		remaining -= price
		rows[chosen].level += 1
		rows[chosen].xp = 0
		changes[chosen] = [rows[chosen].start, rows[chosen].level]
	var result := _result(not changes.is_empty(), "empty" if changes.is_empty() else "done")
	result.changes = changes
	result.books = budget - remaining
	return result


static func _break_plan(model: RefCounted, selected: Array) -> Dictionary:
	var changes := {}
	var stones := {}
	var gold := 0
	for uid: String in selected:
		var quote: Dictionary = model.availability("five_break", uid)
		if not quote.ok: continue
		var key := str(quote.stone)
		if gold + int(quote.cost) > model.state.gold or int(stones.get(key, 0)) >= model.state.five_class.drops.stones[key]: continue
		stones[key] = int(stones.get(key, 0)) + 1
		gold += int(quote.cost)
		changes[uid] = key
	var result := _result(not changes.is_empty(), "break_empty" if changes.is_empty() else "done")
	result.changes = changes
	result.stones = stones
	result.cost = gold
	return result


static func _spend(model: RefCounted, changes: Dictionary) -> void:
	for uid: String in changes:
		Rules.spend_handbooks(model.member_by_id(uid), model.state.five_class, changes[uid][1], model.state.camp)
	model.sync_profiles()


static func perform(model: RefCounted, action: String, raw: String) -> Dictionary:
	var result := offer(model, action, raw)
	if not result.ok: return result
	var s: Dictionary = model.state
	if action == "five_auto_study":
		var target := raw.get_slice("@", 0)
		if s.get("auto_study", "") != target: s.study_credit = 0
		s.auto_study = target
		s.study_reserve = raw.get_slice("@", 1).to_int() if raw.contains("@") else 0
		s.study_priority = raw.get_slice("@", 2) if raw.contains("@") else ""
		model.notify_changed()
		return result
	if raw != raw.get_slice("|", 0) + "|" + JSON.stringify(result):
		return _result(false, "stale")
	model.begin_change_batch()
	if raw.get_slice("|", 0).get_slice("@", 0) == "break":
		for uid: String in result.changes:
			model.execute("five_break", uid)
	else:
		_spend(model, result.changes)
		s.study_credit = mini(s.get("study_credit", 0), s.five_class.handbooks * 5)
		Guide.record(s, "level")
	model.notify_changed()
	model.end_change_batch()
	return result


## Credit is denominated in fifths of a handbook, so short ticks and offline grants agree.
static func auto_spend(model: RefCounted, earned: int) -> int:
	var s: Dictionary = model.state
	var target := str(s.get("auto_study", ""))
	if earned <= 0 or target.is_empty(): return 0
	var ids: Array = s.party if target == "party" else [target]
	var credit := mini(int(s.get("study_credit", 0)) + earned * 4, int(s.five_class.handbooks) * 5)
	var available := maxi(0, int(s.five_class.handbooks) - int(s.get("study_reserve", 0)))
	var plan := _plan(model, ids, 0, mini(available, floori(credit / 5.0)), str(s.get("study_priority", "")))
	s.study_credit = credit - int(plan.books) * 5
	if plan.ok: _spend(model, plan.changes)
	return plan.books
