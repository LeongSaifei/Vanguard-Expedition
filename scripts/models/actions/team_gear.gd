extends RefCounted

const Tx = preload("res://scripts/models/actions/progression_transactions.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")


static func fail(reason: String) -> Dictionary:
	return {"ok":false, "reason":reason, "code":"team_gear", "args":[], "cost":0, "wood":0}


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var request := raw.get_slice("@", 0)
	var op := request.get_slice(":", 0)
	var target := 0
	var part := ""
	var member_id := ""
	var s: Dictionary = model.state
	if request.contains(":"):
		if op != "enhance" or request.count(":") != 3 or not request.get_slice(":", 1).is_valid_int():
			return fail(GameText.five_class("progression.stale"))
		target = request.get_slice(":", 1).to_int()
		part = request.get_slice(":", 2)
		member_id = request.get_slice(":", 3)
		if target < 0 or target > Gear.MAX_RANK or (part != "" and not part in Gear.SLOTS) or (member_id != "" and not member_id in s.party):
			return fail(GameText.five_class("progression.stale"))
	var action := "equip" if op == "upgrade" else op
	if action not in ["equip", "enhance"] or not BeginnerGuide.allowed(s, action):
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
	if action == "equip":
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
		if member_id != "" and member_id != id: continue
		if seen.has(id) or not f.members.has(id) or model.member_expedition_locked(id):
			continue
		seen[id] = true
		for slot: String in Gear.SLOTS:
			if not part.is_empty() and slot != part: continue
			var uid: String = f.members[id].items[slot]
			if action == "equip":
				var pool: Array = choices.get(Rules.job(id) if slot == "weapon" else slot, [])
				if op == "equip" and uid.is_empty() and not pool.is_empty():
					for i in range(pool.size() - 1, -1, -1):
						if not model.availability("five_wear", id + "@" + slot + "@" + str(pool[i][2])).ok: continue
						edits.append([id, slot, pool[i][2]])
						pool.remove_at(i)
						break
				elif op == "upgrade" and not uid.is_empty() and not reserved.has(uid):
					var old: Dictionary = f.inventory[uid]
					if old.get("locked", false) or not old.get("affix", {}).is_empty(): continue
					for i in range(pool.size() - 1, -1, -1):
						var next: Dictionary = f.inventory[pool[i][2]]
						if next.get("series", "") != old.get("series", "") or next.style != old.style: continue
						if next.q < old.q or next.enhance < old.enhance or (next.q == old.q and next.enhance == old.enhance): continue
						if not model.availability("five_wear", id + "@" + slot + "@" + str(pool[i][2])).ok: continue
						edits.append([id, slot, pool[i][2], uid, old.q, old.enhance, next.q, next.enhance])
						pool.remove_at(i)
						break
			elif not uid.is_empty() and not reserved.has(uid):
				var item: Dictionary = f.inventory.get(uid, {})
				if item.get("slot") != slot:
					continue
				var start := int(item.enhance)
				var stop := target if target > 0 else mini(Gear.MAX_RANK, start + 1)
				if start >= stop: continue
				reserved[uid] = true
				var mat: String = Gear.RAW[slot]
				var saving := 0
				for rank in range(start, stop):
					var price := Gear.enhance_cost(slot, item.q, rank)
					if price.is_empty(): return fail(GameText.five_class("progression.stale"))
					var paid := Rules.forge_gold(f, int(price.gold))
					gold += paid
					saving += int(price.gold) - paid
					materials[mat] = int(materials.get(mat, 0)) + int(price.material)
				edits.append([id, slot, uid, start, stop, saving])
	if edits.is_empty():
		var key := "group.empty_" + op
		return fail(GameText.five_class(key))
	var token := request + "@" + JSON.stringify([ledger.revision, edits, gold, materials]).sha256_text()
	if raw != token and (apply or raw != request):
		return fail(GameText.five_class("progression.stale"))
	var bundle := materials.duplicate()
	bundle.gold = gold
	var reason := Tx.Stock.bundle_shortfall(s, bundle)
	var result := {"ok":reason.is_empty(), "reason":reason, "cost":gold, "materials":materials,
		"wood":0, "code":"" if reason.is_empty() else "five.resources", "args":[], "token":token, "count":edits.size(), "edits":edits}
	if not apply or not result.ok:
		return result
	s.gold -= gold
	for mat: String in materials:
		Tx.Stock.spend_material(s, mat, materials[mat])
	for edit: Array in edits:
		if action == "equip":
			f.members[edit[0]].items[edit[1]] = edit[2]
		else:
			var target_item: Dictionary = f.inventory[edit[2]]
			target_item.enhance = edit[4]
			if edit[5] > 0: target_item.forge_saving = int(target_item.get("forge_saving", 0)) + int(edit[5])
	ledger.revision += 1
	f.progression = ledger
	BeginnerGuide.record(s, action)
	model.sync_profiles()
	model.notify_changed()
	return result
