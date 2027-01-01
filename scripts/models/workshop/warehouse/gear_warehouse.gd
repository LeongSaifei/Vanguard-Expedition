extends RefCounted
## Warehouse plans mutate only private copies. The caller owns revision and balance checks.
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Recipes = preload("res://scripts/models/workshop/gear_recipes.gd")
const Plans = preload("res://scripts/models/workshop/gear_blueprints.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const CAPACITY := 600
const PAGE_SIZE := 30
const PENDING_LIMIT := 4032 # Two teams, 168 hours, 12 items per hour.
const SERIAL_LIMIT := 2000000000


static func initial() -> Dictionary:
	return {"auto": [false, false, false, false, false], "batches": {}}


static func _whole(n: Variant, high: int) -> bool:
	return (n is int or n is float) and n >= 0 and n <= high and int(n) == n


static func _key(item: Dictionary) -> String:
	var base := "%s:%s:%s:%d" % [item.slot, item.job, item.series, int(item.q)]
	if item.get("affix", {}).is_empty(): return base
	return base + ":%s:%d" % [item.affix.kind, int(item.affix.bp)]


static func _valid_roll(item: Dictionary, fields: int) -> bool:
	if not _valid_type(item): return false
	if not item.has("affix"): return item.size() == fields
	if item.size() != fields + 1 or not item.affix is Dictionary: return false
	var affix: Dictionary = item.affix.duplicate()
	if not _whole(affix.get("bp"), 10000): return false
	affix.bp = int(affix.bp)
	return Affixes.valid(int(item.q), affix)


static func _auto_matches(mode: Variant, item: Dictionary) -> bool:
	# Legacy switches only authorize salvaging plain items.
	if mode is bool: return mode and item.affix.is_empty()
	if mode == "all" or item.affix.is_empty(): return true
	return mode == "below_max" and item.affix.bp < Affixes.roll_options(item.q, item.affix.kind).back().bp


static func _valid_type(item: Dictionary) -> bool:
	if not _whole(item.get("q"), 4) or item.get("slot") not in Gear.SLOTS:
		return false
	if item.get("series") not in Plans.book.series or not item.get("job") is String:
		return false
	return Rules.book.roles.has(item.job) if item.slot == "weapon" else item.job == ""


static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 2 or not data.get("batches") is Dictionary:
		return false
	if not data.get("auto") is Array or data.auto.size() != 5:
		return false
	for q in 5:
		var flag: Variant = data.auto[q]
		if not flag is bool and not (q >= 2 and flag is String and flag in ["below_max", "all"]):
			return false
	var total := 0
	for id: Variant in data.batches:
		var batch: Variant = data.batches[id]
		if not batch is Dictionary or not _valid_roll(batch, 5):
			return false
		if id != _key(batch) or not _whole(batch.get("count"), PENDING_LIMIT) or batch.count < 1:
			return false
		total += int(batch.count)
	return total <= PENDING_LIMIT


static func restore(data: Dictionary) -> Dictionary:
	if not valid(data):
		return {}
	var copy := data.duplicate(true)
	for batch: Dictionary in copy.batches.values():
		batch.q = int(batch.q)
		batch.count = int(batch.count)
		if batch.has("affix"): batch.affix.bp = int(batch.affix.bp)
	return copy


static func _warehouse(f: Dictionary) -> Dictionary:
	return f.get("progression", {}).get("warehouse", initial()).duplicate(true)


static func _held(w: Dictionary) -> int:
	var total := 0
	for batch: Dictionary in w.batches.values():
		total += int(batch.count)
	return total


static func _eligible(f: Dictionary, uid: String, item: Dictionary, occupied: Dictionary) -> bool:
	return not occupied.has(uid) and not item.get("locked", false) and item.enhance == 0 \
		and item.get("affix", {}).is_empty() and not f.get("progression", {}).get("pending", {}).has(uid)


static func _matches(item: Dictionary, filters: Dictionary) -> bool:
	for field in ["q", "slot", "series", "job", "enhance"]:
		if filters.has(field) and item.get(field) != filters[field]:
			return false
	if filters.has("usable_job") and item.slot == "weapon" and item.job != filters.usable_job:
		return false
	if filters.has("locked") and item.get("locked", false) != filters.locked:
		return false
	return not filters.has("affix") or item.get("affix", {}).get("kind", "") == filters.affix


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.q != b.q:
		return a.q > b.q
	if a.enhance != b.enhance:
		return a.enhance > b.enhance
	return int(a.uid) > int(b.uid)


static func page(f: Dictionary, filters: Dictionary = {}, page_index: int = 0, occupied: Dictionary = {}) -> Dictionary:
	var w := _warehouse(f)
	var rows := []
	var worn := {}
	for member: Dictionary in f.members.values():
		for uid: String in member.items.values():
			worn[uid] = true
	for uid: String in f.inventory:
		var item: Dictionary = f.inventory[uid]
		if worn.has(uid) or not _matches(item, filters):
			continue
		var row := item.duplicate()
		row.uid = uid
		row.eligible = _eligible(f, uid, item, occupied)
		rows.append(row)
	rows.sort_custom(_before)
	var pages := ceili(float(rows.size()) / PAGE_SIZE)
	var index := clampi(page_index, 0, maxi(0, pages - 1))
	var start := index * PAGE_SIZE
	return {"items": rows.slice(start, start + PAGE_SIZE, 1, true), "total": rows.size(),
		"page": index, "pages": pages, "used": Rules.bag_size(f), "capacity": CAPACITY,
		"warehouse": w, "pending_count": _held(w)}


static func _plan(f: Dictionary) -> Dictionary:
	return {"ok": true, "cost": {}, "gain": {},
		"changes": {"warehouse": _warehouse(f), "add": [], "remove": []}}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _item(batch: Dictionary) -> Dictionary:
	return {"slot": batch.slot, "job": batch.job, "series": batch.series, "q": int(batch.q),
		"enhance": 0, "style": 0, "affix": batch.get("affix", {}).duplicate(), "locked": false, "gift": false}


static func _gain(item: Dictionary) -> Dictionary:
	return Recipes.plan_recipe({"action": "refund"}, {"item": item}).get("gain", {})


static func _add(total: Dictionary, gain: Dictionary, count: int) -> void:
	for key: String in gain:
		total[key] = total.get(key, 0) + gain[key] * count


static func quote(f: Dictionary, req: Dictionary, occupied: Dictionary = {}) -> Dictionary:
	var result := _plan(f)
	var w: Dictionary = result.changes.warehouse
	match req.get("action"):
		"auto_salvage":
			if not _whole(req.get("q"), 4) or not req.get("enabled") is bool:
				return _fail("invalid")
			if req.q == 4 and req.enabled and req.get("confirm_gold") != true:
				return _fail("confirm_gold")
			var mode: Variant = req.get("mode", "")
			if not mode is String or mode not in ["", "below_max", "all"]: return _fail("invalid")
			if mode != "" and (req.q < 2 or not req.enabled): return _fail("invalid")
			w.auto[int(req.q)] = req.enabled
			if mode != "": w.auto[int(req.q)] = mode
		"salvage":
			var ids: Variant = req.get("uids")
			if not ids is Array or ids.is_empty() or ids.size() > CAPACITY:
				return _fail("invalid")
			var seen := {}
			for uid: Variant in ids:
				if not uid is String or seen.has(uid) or not f.inventory.has(uid):
					return _fail("item")
				seen[uid] = true
				var item: Dictionary = f.inventory[uid]
				if not _eligible(f, uid, item, occupied) or not Rules.owner(f, uid).is_empty():
					return _fail("locked")
				var gain := _gain(item)
				if gain.is_empty():
					return _fail("item")
				_add(result.gain, gain, 1)
				result.changes.remove.append(uid)
		"claim_batch", "salvage_batch":
			if not req.get("batch_id") is String or not w.batches.has(req.batch_id):
				return _fail("item")
			var batch: Dictionary = w.batches[req.batch_id]
			if not _whole(req.get("count"), batch.count) or req.count < 1:
				return _fail("invalid")
			var count := int(req.count)
			if req.action == "claim_batch":
				if Rules.bag_size(f) + count > CAPACITY or f.serial + count > SERIAL_LIMIT:
					return _fail("capacity")
				for i in range(count):
					result.changes.add.append(_item(batch))
			else:
				_add(result.gain, _gain(_item(batch)), count)
			batch.count -= count
			if batch.count == 0:
				w.batches.erase(req.batch_id)
		_:
			return _fail("invalid")
	return result


static func _fits(balances: Dictionary, total: Dictionary, gain: Dictionary) -> bool:
	for key: String in gain:
		if not balances.has(key) or balances[key] + total.get(key, 0) + gain[key] > Rules.BALANCE_CAP:
			return false
	return not gain.is_empty()


static func receive(f: Dictionary, items: Array, source: String, balances: Dictionary) -> Dictionary:
	var result := _plan(f)
	var w: Dictionary = result.changes.warehouse
	var held := _held(w)
	var space := mini(CAPACITY - Rules.bag_size(f), SERIAL_LIMIT - f.serial)
	var receipt := {"quality": [0, 0, 0, 0, 0], "stored": 0, "held": 0, "paused": 0, "salvaged": 0}
	var order: Dictionary = f.get("gold_order", {})
	var waiting: bool = source in ["online", "offline"] and order.get("slot", "") != ""
	for raw: Variant in items:
		if not raw is Dictionary or not _valid_roll(raw, 4):
			return _fail("item")
		var item := _item(raw)
		if not item.affix.is_empty(): item.affix.bp = int(item.affix.bp)
		receipt.quality[item.q] += 1
		var overflow := false
		# Quotes and commits take the same path, including scroll batches.
		if waiting and item.q == 4:
			waiting = false
			if receipt.stored < space or held + receipt.held < PENDING_LIMIT:
				item.slot = order.slot
				item.job = order.job
				result.changes.fulfilled = true
				receipt.fulfilled = order.slot
		elif source in ["online", "offline"] and _auto_matches(w.auto[item.q], item):
			var gain := _gain(item)
			if _fits(balances, result.gain, gain):
				_add(result.gain, gain, 1)
				receipt.salvaged += 1
				continue
			# Overflow of an automatic refund goes to pending storage.
			overflow = true
		if not overflow and receipt.stored < space:
			result.changes.add.append(item)
			receipt.stored += 1
			continue
		if held + receipt.held >= PENDING_LIMIT:
			receipt.paused += 1
			continue
		var id := _key(item)
		if not w.batches.has(id):
			w.batches[id] = {"slot": item.slot, "job": item.job, "series": item.series, "q": item.q, "count": 0}
		if not item.affix.is_empty(): w.batches[id].affix = item.affix.duplicate()
		w.batches[id].count += 1
		receipt.held += 1
	receipt.auto_gain = result.gain.duplicate()
	result.receipt = receipt
	return result


static func commit(f: Dictionary, changes: Dictionary) -> bool:
	var count: int = changes.add.size()
	if count > 0 and (Rules.bag_size(f) + count > CAPACITY or f.serial + count > SERIAL_LIMIT):
		return false
	for i in range(count):
		if f.inventory.has(str(f.serial + i + 1)):
			return false
	for uid: String in changes.remove:
		if not f.inventory.has(uid):
			return false
	for uid: String in changes.remove:
		f.inventory.erase(uid)
	for item: Dictionary in changes.add:
		f.serial += 1
		f.inventory[str(f.serial)] = item.duplicate(true)
	if not f.has("progression"):
		f.progression = {"revision": 0, "blueprints": {}, "free_used": false, "pending": {}}
	if changes.get("fulfilled", false):
		f.gold_order.used += 1
		f.gold_order.slot = ""
		f.gold_order.job = ""
	f.progression.warehouse = changes.warehouse.duplicate(true)
	return true
