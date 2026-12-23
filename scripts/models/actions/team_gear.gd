extends RefCounted

const Tx = preload("res://scripts/models/actions/progression_transactions.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")


static func fail(reason: String) -> Dictionary:
	return {"ok":false, "reason":reason, "code":"team_gear", "args":[], "cost":0, "wood":0}


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var op := raw.get_slice("@", 0)
	var s: Dictionary = model.state
	if op not in ["equip", "enhance"] or not BeginnerGuide.allowed(s, op):
		return fail(GameText.five_class("guide.locked"))
	var f: Dictionary = s.five_class
	var ledger: Dictionary = f.get("progression", Tx.initial())
	if ledger.revision >= Tx.MAX_REVISION:
		return fail(GameText.five_class("progression.stale"))
	var reserved := Tx.occupied(f)
	reserved.merge(ledger.pending)
	var worn := {}
	for member: Dictionary in f.members.values():
		for uid: String in member.items.values():
			worn[uid] = true
	var choices := {}
	if op == "equip":
		for uid: String in f.inventory:
			var item: Dictionary = f.inventory[uid]
			if worn.has(uid) or reserved.has(uid) or item.get("locked", false):
				continue
			if not Gear.valid(item.slot, item.q, item.enhance):
				continue
			var key := str(item.job if item.slot == "weapon" else item.slot)
			if not choices.has(key):
				choices[key] = []
			choices[key].append([item.q, item.enhance, uid])
		for pool: Array in choices.values():
			pool.sort()
	var edits := []
	var materials := {}
	var gold := 0
	var seen := {}
	for id: String in s.party:
		if seen.has(id) or not f.members.has(id) or model.member_expedition_locked(id):
			continue
		seen[id] = true
		for slot: String in Gear.SLOTS:
			var uid: String = f.members[id].items[slot]
			if op == "equip":
				var pool: Array = choices.get(Rules.job(id) if slot == "weapon" else slot, [])
				if uid.is_empty() and not pool.is_empty():
					edits.append([id, slot, pool.pop_back()[2]])
			elif not uid.is_empty() and not reserved.has(uid):
				var item: Dictionary = f.inventory.get(uid, {})
				if item.get("slot") != slot:
					continue
				var price := Gear.enhance_cost(slot, item.q, item.enhance)
				if price.is_empty():
					continue
				reserved[uid] = true
				var mat: String = Gear.RAW[slot]
				gold += int(price.gold)
				materials[mat] = int(materials.get(mat, 0)) + int(price.material)
				edits.append([id, slot, uid, item.enhance])
	if edits.is_empty():
		return fail("无可补装备" if op == "equip" else "无可强化装备")
	var token := op + "@" + JSON.stringify([ledger.revision, edits, gold, materials]).sha256_text()
	if raw != token and (apply or raw != op):
		return fail(GameText.five_class("progression.stale"))
	var bundle := materials.duplicate()
	bundle.gold = gold
	var reason := Tx.Stock.bundle_shortfall(s, bundle)
	var result := {"ok":reason.is_empty(), "reason":reason, "cost":gold, "materials":materials,
		"wood":0, "code":"" if reason.is_empty() else "five.resources", "args":[], "token":token, "count":edits.size()}
	if not apply or not result.ok:
		return result
	s.gold -= gold
	for mat: String in materials:
		Tx.Stock.spend_material(s, mat, materials[mat])
	for edit: Array in edits:
		if op == "equip":
			f.members[edit[0]].items[edit[1]] = edit[2]
		else:
			f.inventory[edit[2]].enhance += 1
	ledger.revision += 1
	f.progression = ledger
	BeginnerGuide.record(s, op)
	model.sync_profiles()
	model.notify_changed()
	return result
