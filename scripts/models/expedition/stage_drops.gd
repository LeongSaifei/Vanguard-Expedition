extends RefCounted
## One independent roll per completed equipment interval. The caller owns time and deduplication.
const Affixes = preload("res://scripts/models/roster/gear_affixes.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Plans = preload("res://scripts/models/workshop/gear_blueprints.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const STONE_TICKS := 12
const CAP := 1000000000
const TIERS := ["break_1", "break_2", "break_3", "break_4"]
static var book: Dictionary = preload("res://data/progression/stage_drops.json").data


static func initial() -> Dictionary:
	return {"stone_ticks": 0, "preferences": ["", ""], "seconds": [0.0, 0.0],
		"stones": {"break_1": 0, "break_2": 0, "break_3": 0, "break_4": 0}}


static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.size() != (4 if value.has("stone_ticks") else 3):
		return false
	var ticks: Variant = value.get("stone_ticks", 0)
	if typeof(ticks) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(ticks) or ticks < 0 or ticks >= STONE_TICKS or int(ticks) != ticks:
		return false
	for field: String in ["preferences", "seconds"]:
		if not value.get(field) is Array or value[field].size() != 2:
			return false
	for job: Variant in value.preferences:
		if not job is String or (job != "" and not Rules.book.roles.has(job)):
			return false
	for n: Variant in value.seconds:
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < 0 or n >= 600:
			return false
	if not value.get("stones") is Dictionary or value.stones.size() != TIERS.size():
		return false
	for key: String in TIERS:
		var n: Variant = value.stones.get(key)
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < 0 or n > CAP or int(n) != n:
			return false
	return true


static func restore(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	result.stone_ticks = int(value.get("stone_ticks", 0))
	for key: String in TIERS:
		result.stones[key] = int(value.stones[key])
	return result


static func _weights(stage: int) -> Array:
	var weights: Array = []
	for band: Dictionary in book.bands:
		if stage < band.stage:
			break
		weights = band.weights
	return weights


## Expected coins before capacity limits. Only the second roll can be blue or better.
static func salvage_hourly(stage: int, modes: Array) -> float:
	var weights := _weights(stage)
	var total := 0.0
	for q in weights.size():
		var mode: Variant = modes[q]
		if mode is bool and not mode: continue
		var chance := float(weights[q]) / 10000.0
		if q < 2: chance += float(weights[q]) / float(weights[0] + weights[1])
		var enchanted := float(book.affix_percent[q]) / 100.0
		if mode is String and mode == "below_max":
			chance *= 1.0 - enchanted / Affixes.roll_options(q, "atk").size()
		elif mode is bool:
			chance *= 1.0 - enchanted
		total += chance * int(Gear.refund("weapon", q, 0).gold)
	return total * 6.0


static func gold_gaps(state: Dictionary) -> Dictionary:
	var f: Dictionary = state.five_class
	var missing := {"weapon": 0, "armor": 0, "trinket": 0, "jobs": {}}
	for uid: String in state.party:
		for slot: String in Gear.SLOTS:
			var item: String = f.members[uid].items.get(slot, "")
			if f.inventory.get(item, {}).get("q", -1) == 4: continue
			missing[slot] += 1
			if slot == "weapon":
				var job := Rules.job(uid)
				missing.jobs[job] = int(missing.jobs.get(job, 0)) + 1
	return missing


static func _pick(pool: Array, rng: RandomNumberGenerator) -> String:
	return pool[rng.randi_range(0, pool.size() - 1)]


static func roll(stage: int, preference: String, rng: RandomNumberGenerator, basic := false) -> Dictionary:
	if stage < 1 or (preference != "" and not Rules.book.roles.has(preference)):
		return {}
	var weights := _weights(stage)
	var point := rng.randi_range(1, int(weights[0] + weights[1]) if basic else 10000)
	var slot := _pick(Gear.SLOTS, rng)
	var job := ""
	if slot == "weapon":
		job = preference if preference != "" else _pick(Rules.book.roles.keys(), rng)
	for q: int in weights.size():
		point -= int(weights[q])
		if point <= 0:
			var item := {"q": q, "slot": slot, "job": job, "series": _pick(Plans.book.series, rng)}
			if q >= 2 and rng.randi_range(1, 100) <= book.affix_percent[q]:
				var options := Affixes.roll_options(q)
				item.affix = options[rng.randi_range(0, options.size() - 1)]
			return item
	return {}


static func materials(stage: int) -> Dictionary:
	if stage < 1:
		return {}
	var result: Dictionary = book.specialties[stage % book.specialties.size()].duplicate()
	if result.has("break_tier"):
		var tier := 0
		for recipe: Dictionary in book.recipes:
			tier += int(stage >= recipe.stage)
		result[TIERS[tier]] = result.break_tier
		result.erase("break_tier")
	var weights := _weights(stage)
	if (result.has("gold_mat") and weights[4] == 0) or (result.has("purple") and weights[3] == 0):
		result = {"break_1": 1}
	# Stage-specific raw materials are refined at collection, before inventory limits.
	for material: Dictionary in book.get("refining", {}).values():
		if int(material.stage) == stage:
			result[material.target] = int(result.get(material.target, 0)) + int(material.units)
	for key: String in result:
		result[key] = int(result[key])
	return result


## Count completed specialty intervals. A quote only mutates the caller's draft.
static func accrue(drops: Dictionary, stage: int, count: int) -> Dictionary:
	var bundle := materials(stage)
	for key: String in bundle:
		bundle[key] *= count
	if bundle.has("stone"):
		var ticks := int(drops.get("stone_ticks", 0)) + int(bundle.stone)
		drops.stone_ticks = ticks % STONE_TICKS
		bundle.stone = floori(float(ticks) / STONE_TICKS)
		if bundle.stone == 0:
			bundle.erase("stone")
	return bundle


static func first_clear(stage: int) -> Dictionary:
	var result: Dictionary = book.first.get(str(stage), {}).duplicate()
	for key: String in result:
		result[key] = int(result[key])
	if stage == book.workshop_stage:
		var price := Plans.price("normal")
		for key: String in price:
			result[key] = int(price[key]) * 3
		var craft := Gear.craft_cost("weapon", 3)
		result.purple = int(Plans.price("purple").purple) + int(craft.purple)
		result.gold = int(craft.gold)
		result.iron += int(craft.material)
		# Reserve enough for a green kit after buying the introductory plans.
		for slot: String in Gear.SLOTS:
			var kit := Gear.craft_cost(slot, 1)
			result[Gear.RAW[slot]] += int(kit.material)
			result.gold += int(kit.gold)
	return result


static func grant(s: Dictionary, rewards: Dictionary) -> Dictionary:
	var f: Dictionary = s.five_class
	var accepted := {}
	for key: String in rewards:
		var target: Dictionary
		if key in TIERS:
			target = f.drops.stones
		elif key in Rules.RAW:
			target = s.materials
		elif key in ["idle_scrolls", "handbooks", "promotion_stones", "aptitude_tickets"]:
			target = f
		elif key in ["purple", "gold_mat", "stone"]:
			target = f.equipment.wallet
		elif key in ["gold", "wood"]:
			target = s
		else:
			continue
		var balance := int(target.get(key, 0))
		var amount := mini(maxi(0, CAP - balance), maxi(0, int(rewards[key])))
		if amount > 0:
			target[key] = balance + amount
			accepted[key] = amount
	return accepted


static func _reply(code: String) -> Dictionary:
	return {"ok": code == "updated", "code": "five.drop." + code, "args": [], "wood": 0,
		"cost": 0, "reason": GameText.stage_drop(code)}


static func valid_order(order: Variant) -> bool:
	if not order is Dictionary or order.size() != 3: return false
	var used: Variant = order.get("used")
	if not (used is int or used is float) or not is_finite(used) or used < 0 or used > book.gold_order.unlock.size() or int(used) != used:
		return false
	if not order.get("slot") is String or not order.get("job") is String: return false
	if order.slot != "" and order.slot not in Gear.SLOTS: return false
	if order.slot != "" and used >= book.gold_order.unlock.size(): return false
	return Rules.book.roles.has(order.job) if order.slot == "weapon" else order.job == ""


static func order_status(state: Dictionary) -> Dictionary:
	var order: Dictionary = state.five_class.get("gold_order", {"used":0, "slot":"", "job":""})
	var available := 0
	for gate in book.gold_order.unlock:
		if Rules.cleared_stage(state, int(gate)): available += 1
	return {"used":int(order.used), "slot":order.slot, "job":order.job, "price":int(book.gold_order.price),
		"remaining":available - int(order.used) - int(order.slot != ""), "visible":Rules.cleared_stage(state, 60)}


## One prepaid order. Bind the weapon profession at confirmation, not after a later preference change.
static func _order(state: Dictionary, parts: PackedStringArray, apply: bool) -> Dictionary:
	var current := order_status(state)
	if parts.size() != 4 or parts[3] != str(current.used): return _reply("invalid")
	var drops: Dictionary = state.five_class.drops
	var price := int(current.price)
	if parts[1] == "cancel":
		if current.slot == "" or parts[2] != current.slot: return _reply("invalid")
		if state.gold > Rules.BALANCE_CAP - price: return _reply("order_full")
		if apply:
			state.gold += price
			state.five_class.gold_order.slot = ""
			state.five_class.gold_order.job = ""
		return _reply("updated")
	if parts[1] not in Gear.SLOTS or current.slot != "": return _reply("invalid")
	if current.remaining <= 0: return _reply("locked")
	if parts[1] == "weapon":
		if parts[2] == "" or parts[2] != drops.preferences[0]: return _reply("order_job")
	elif parts[2] != "": return _reply("invalid")
	if state.gold < price: return _reply("order_short")
	if apply:
		state.gold -= price
		state.five_class.gold_order = {"used":current.used, "slot":parts[1], "job":parts[2]}
	var reply := _reply("updated")
	reply.cost = price
	return reply


static func resolve(model: RefCounted, raw: String, apply: bool) -> Dictionary:
	var parts := raw.split(":")
	var d: Dictionary = model.state.five_class.drops
	if not parts.is_empty() and parts[0] == "order": return _order(model.state, parts, apply)
	if parts.size() == 3 and parts[0] == "preference" and parts[1] == "0":
		var team := parts[1].to_int()
		if parts[2] != "" and not Rules.book.roles.has(parts[2]):
			return _reply("invalid")
		if apply and d.preferences[team] != parts[2]:
			d.preferences[team] = parts[2]
			d.seconds[team] = 0.0
		return _reply("updated")
	if parts.size() != 4 or parts[0] != "convert" or parts[1] not in ["1", "2", "3"]:
		return _reply("invalid")
	var index := parts[1].to_int() - 1
	var recipe: Dictionary = book.recipes[index]
	if not Rules.cleared_stage(model.state, int(recipe.stage)):
		return _reply("locked")
	var count := parts[3].to_int()
	if parts[2] not in ["up", "down"] or count < 1 or count > CAP or str(count) != parts[3]:
		return _reply("invalid")
	var up := parts[2] == "up"
	var src: String = TIERS[index if up else index + 1]
	var dst: String = TIERS[index + 1 if up else index]
	var cost := count * (int(recipe.up) if up else 1)
	var gain := count * (1 if up else int(recipe.down))
	if d.stones[src] < cost or d.stones[dst] > CAP - gain:
		return _reply("short")
	if apply:
		d.stones[src] -= cost
		d.stones[dst] += gain
	return _reply("updated")


static func snapshot(model: RefCounted, team_id: int, stage: int) -> Dictionary:
	var d: Dictionary = model.state.five_class.drops
	var roles := {}
	for job: String in Rules.book.roles:
		roles[job] = Rules.book.roles[job].name
	var recipes: Array = book.recipes.duplicate(true)
	for recipe: Dictionary in recipes:
		recipe.unlocked = Rules.cleared_stage(model.state, int(recipe.stage))
	return {"stone_ticks": int(d.get("stone_ticks", 0)), "roles": roles, "team": team_id, "stage": stage, "materials": materials(stage),
		"preference": d.preferences[team_id], "seconds": int(d.seconds[team_id]),
		"stones": d.stones.duplicate(), "recipes": recipes}
