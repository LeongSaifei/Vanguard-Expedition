extends RefCounted
## 校验职业存档的装备归属、名册及经济状态。
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
const Aptitude = preload("res://scripts/models/roster/hero_aptitude.gd")
const Format = preload("res://scripts/services/save_format.gd")

const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const StageDrops = preload("res://scripts/models/expedition/stage_drops.gd")
const Tavern = preload("res://scripts/models/roster/tavern.gd")


static func register(domains: Dictionary) -> void:
	domains[&"five_class"] = {"validate":validate_slice, "after":[&"roster",&"camp_economy",&"expedition"]}

static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	if not source.has("five_class"): return true
	var f: Variant = source.five_class
	if not f is Dictionary or not Format.whole(f.get("version"),1,Rules.VERSION): return false
	var queue: Variant = f.get("exchange_queue", [])
	if not queue is Array or queue.size() > Rules.QUEUE_LIMIT: return false
	for pair in queue:
		if not pair is Array or pair.size() != 2: return false
		if pair[0] not in Rules.RAW or pair[1] not in Rules.RAW or pair[0] == pair[1]: return false
	var work: Variant = f.get("exchange_progress", 0)
	if not (work is int or work is float) or not is_finite(work) or work < 0 or work > 1: return false
	if queue.is_empty() and work != 0: return false
	if f.version >= 12:
		for field in ["aptitude_tickets", "promotion_stones"]:
			if not Format.whole(f.get(field), 0, Rules.BALANCE_CAP): return false
	if f.version >= 11:
		var fraction: Variant = f.get("handbook_fraction")
		if typeof(fraction) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(fraction) or fraction < 0 or fraction >= 1: return false
		if not Format.whole(f.get("handbooks"), 0, Rules.BALANCE_CAP): return false
		if not Format.whole(f.get("handbook_half"), 0, 1): return false
	var old: bool = f.version==1
	for field in ["members",("gear" if old else "inventory"),"buildings","training"]:
		if not f.get(field) is Dictionary: return false
	for field in ["shop","uses","assignments","fraction"]:
		if not f.get(field) is Array: return false
	for field in ["uses","assignments","fraction"]:
		if f[field].size() != 2: return false
	if f.has("refresh_used") and not Format.whole(f.refresh_used, 1, 4): return false
	if not f.get("direct" if old else "first_used") is bool or not Format.whole(f.get("refresh_at"),0,4102444800) or not Format.whole(f.get("oil"),0,1000000000): return false
	for key in Rules.book.buildings:
		var minimum := 0 if key == "training" else 1
		var legacy_fire: bool = int(f.version) < Rules.FIRE_REBALANCE_VERSION
		var maximum := 3 if legacy_fire else Rules.building_max(key)
		if not Format.whole(f.buildings.get(key), minimum, maximum): return false
		if legacy_fire and key != "fire" and f.buildings[key] > f.buildings.fire: return false
	# Historical saves may still carry the retired tent level; validate its range if present.
	if f.buildings.has("tent"):
		var legacy_fire: bool = int(f.version) < Rules.FIRE_REBALANCE_VERSION
		var maximum := 3 if legacy_fire else 10
		if not Format.whole(f.buildings.tent, 0, maximum): return false
		if legacy_fire and f.buildings.tent > f.buildings.fire: return false
	if result.camp != f.buildings.fire or f.members.size() != result.roster.size(): return false
	for key in Rules.book.roles:
		if not old: break
		var gear: Variant = f.gear.get(key)
		if not gear is Dictionary or not gear.get("alternate") is bool: return false
		if not Format.whole(gear.get("weapon"),0,6) or not Format.whole(gear.get("armor"),0,4): return false
	for member in result.roster:
		var d: Variant = f.members.get(member.id)
		if not d is Dictionary or Rules.job(member.id) != member.archetype or member.level > (100 if f.version >= 8 else 30): return false
		if f.version >= 11 and not Format.whole(d.get("handbooks_spent"), 0, Rules.total_xp(int(member.level))): return false
		if not old and not _valid_member(d,f,int(member.level),member.id): return false
		for key in (["copies","xp","tech","ult","weapon","armor","trinket"] if old else ["copies","xp","tech","ult"]):
			var limits: Array = {"copies":[1,9],"xp":[0,639 if old else (Rules.total_xp(100) - Rules.total_xp(int(member.level)) if f.version >= 11 else (231561 if f.version >= 8 else 7000))],"tech":[0,3 if old else 5],"ult":[0,3 if old else 5],"weapon":[0,1],"armor":[0,2],"trinket":[0,4]}[key]
			if not Format.whole(d.get(key), limits[0], limits[1]): return false
		if not d.get("paths") is Array or d.paths.size()!=2: return false
		for n in d.paths:
			if not Format.whole(n,0,4 if old else 2): return false
		if not old and ((member.level<12 and d.paths[0]!=0) or (member.level<21 and d.paths[1]!=0)): return false
	if f.shop.size() > int(f.buildings.tavern)+2: return false
	var seen := {}
	for id in f.shop:
		if not id is String: return false
		if id == "": continue
		if not Rules.book.heroes.has(id) or seen.has(id): return false
		seen[id] = true
	for id in f.training:
		if not f.members.has(id) or not Format.whole(f.training[id],0,1): return false
	for i in 2:
		if not Format.whole(f.uses[i],0,3) or not Format.whole(f.assignments[i], -1, Rules.Data.REGIONS.size() * Rules.Data.STAGES_PER_REGION - 1): return false
		if not (f.fraction[i] is float or f.fraction[i] is int) or not is_finite(f.fraction[i]) or f.fraction[i]<0 or f.fraction[i]>=1: return false
	if not old and not _valid_items(f): return false
	if int(f.version) >= 14 and not _valid_equipment(f): return false
	if int(f.version) >= 6 and (not Format.whole(f.get("repeat_wood_day"), 0, 10000000)
			or not Format.whole(f.get("repeat_wood_wins"), 0, 10000000)): return false
	if int(f.version) >= 8 and not _valid_clock(f): return false
	if not Format.whole(f.get("idle_scrolls", 0), 0, Rules.BALANCE_CAP): return false
	result.five_class = f.duplicate(true)
	result.five_class.idle_scrolls = int(f.get("idle_scrolls", 0))
	if f.version >= 3:
		if f.get("gather") not in Rules.RAW or not f.get("gather_fraction") is Dictionary: return false
		for key: String in Rules.RAW:
			var part: Variant = f.gather_fraction.get(key)
			if not (part is int or part is float) or not is_finite(part) or part < 0 or part >= 1: return false
	if f.version < Rules.VERSION:
		if not Rules.migrate_checked(result): return false
	_integer_fields(result.five_class)
	if not _normalize_tavern(result.five_class): return false
	# Keep the v20 drops record closed. Unmodified v20 readers preserve optional roster fields.
	if result.five_class.has("gold_order"):
		if not StageDrops.valid_order(result.five_class.gold_order): return false
		result.five_class.gold_order.used = int(result.five_class.gold_order.used)
		if StageDrops.order_status(result).remaining < 0: return false
	const Cert = preload("res://scripts/models/expedition/certificates.gd")
	if source.version < 20:
		if not Cert.migrate(result.five_class): return false
		var active := Cert.active(result.five_class, 0)
		result.five_class.assignments = [int(active.get("index", -1)), -1]
	elif not Cert.valid(result.five_class): return false
	# Selected contains every pending and best stage, including inactive history.
	for team: String in result.five_class.get("certificates", {}):
		for stage_id: String in result.five_class.certificates[team].selected:
			if not Income.eligible(result, int(team), stage_id): return false
	if f.has("conversion_receipt"):
		if not f.conversion_receipt is String or f.conversion_receipt != "r6.1" or f.has("legacy_equipment_origin"): return false
		if f.version < 14 or not f.equipment.legacy_paid.is_empty(): return false
	for field in ["team_books","team_gold"]:
		if not f.has(field): continue
		if not f[field] is Array or f[field].size() != 2: return false
		for part: Variant in f[field]:
			if typeof(part) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(part) or part < 0 or part >= 1: return false
	return preload("res://scripts/services/save_validation/progression.gd").normalize(result.five_class, result.roster)

static func _valid_clock(f: Dictionary) -> bool:
	if not f.get("clock") is Dictionary: return false
	var clock: Dictionary = f.clock
	if not Format.whole(clock.get("day"),0,10000000): return false
	if typeof(clock.get("seconds")) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(clock.seconds) or clock.seconds < 0 or clock.seconds > maxf(36000.0, float(Rules.book.income.time.fullHours) * 3600.0): return false
	for key in ["wins","xp"]:
		if not clock.get(key) is Array or clock[key].size() != 2: return false
	for wins in clock.wins:
		if not Format.whole(wins,0,10000000): return false
	for xp in clock.xp:
		if typeof(xp) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(xp) or xp < 0 or xp >= 1: return false
	if not clock.get("bench") is Dictionary or not clock.get("drops") is Dictionary: return false
	for id in clock.bench:
		if not f.members.has(id) or not Format.whole(clock.bench[id],0,99): return false
	for raw in Rules.RAW:
		if not Format.whole(clock.drops.get(raw),0,31): return false
	return f.training.size() <= int(Rules.book.camp_progression.training_slots[int(f.buildings.training)])

static func _valid_member(d: Dictionary,f: Dictionary,level: int,id: String) -> bool:
	var step := 20 if f.version >= 8 else 10
	if not Format.whole(d.get("breaks"),0,4 if f.version >= 8 else 2) or level>step*(1+d.breaks): return false
	if not d.get("spent") is Dictionary or not d.get("items") is Dictionary: return false
	if int(f.version) < 13:
		if not d.get("enhance") is Dictionary: return false
	elif d.has("enhance"):
		return false
	if not d.get("guard","") is String or (d.get("guard","")!="" and (not f.members.has(d.guard) or d.guard==id)): return false
	for skill in ["tech","ult"]:
		# Historical v2-v4 saves accepted up to 500 old gold in each refund ledger.
		var paid_limit := 500
		if f.version >= 5:
			paid_limit = 25_000
			for amount: Variant in Rules.book.skill[skill].gold: paid_limit += int(amount)
		if not Format.whole(d.spent.get(skill),0,paid_limit): return false
		if f.version >= 3:
			if not d.get("spent_dust") is Dictionary: return false
			var max_paid := 0
			for i in range(int(d.get(skill, 0)) if Format.whole(d.get(skill),0,5) else 0):
				max_paid += int(Rules.book.skill[skill].dust[i])
			if not Format.whole(d.spent_dust.get(skill),0,max_paid): return false
	for slot in Rules.SLOTS:
		if int(f.version) < 13 and not Format.whole(d.enhance.get(slot),0,6): return false
		var uid: Variant=d.items.get(slot)
		if not uid is String: return false
		if uid=="": continue
		var item: Variant=f.inventory.get(uid)
		if not item is Dictionary or item.get("slot")!=slot or (slot=="weapon" and item.get("job")!=Rules.job(id)): return false
	if int(f.version) >= 12:
		for field in ["promotion_spent", "aptitude_revision"]:
			if not Format.whole(d.get(field), 0, Rules.BALANCE_CAP): return false
	if int(f.version) >= 10:
		if not Format.whole(d.get("quality"), 0, Aptitude.MAX_QUALITY): return false
		var quality := int(d.quality)
		var aptitude: Variant = d.get("aptitude")
		if not aptitude is Dictionary or not Aptitude.valid(quality, aptitude): return false
		if not _valid_aptitude_pending(quality, aptitude, d.get("aptitude_pending")): return false
	return true

static func _valid_aptitude_pending(quality: int, current: Dictionary, pending: Variant) -> bool:
	if not pending is Dictionary: return false
	if pending.is_empty(): return true
	if pending.size() != 3: return false
	var kind: Variant = pending.get("kind")
	if not kind is String or (kind != "manual" and kind != "promotion"): return false
	var candidate: Variant = pending.get("candidate")
	if not candidate is Dictionary or not Aptitude.valid(quality, candidate): return false
	var locks: Variant = pending.get("locks")
	if typeof(locks) != TYPE_ARRAY: return false
	if kind == "promotion":
		if not locks.is_empty(): return false
		return quality >= 1 and Aptitude.valid(quality - 1, current)
	if locks.size() > 2: return false
	var seen := {}
	for key: Variant in locks:
		if not key is String or key not in Aptitude.KEYS or seen.has(key): return false
		seen[key] = true
		if int(candidate[key]) != int(current[key]): return false
	return true

static func _valid_items(f: Dictionary) -> bool:
	if not f.get("decor",{}) is Dictionary or not Format.whole(f.get("festival_until",0),0,4102444800): return false
	for key in f.get("decor",{}):
		if key not in ["color","chime"] or not f.decor[key] is bool: return false
	if not Format.whole(f.get("serial"),0,2000000000) or not Format.whole(f.get("repeats"),0,5) or not f.get("claimed") is Array: return false
	var used: Dictionary={}
	for d in f.members.values():
		for uid in d.items.values():
			if uid=="": continue
			if used.has(uid): return false
			used[uid]=true
	if f.inventory.size() - used.size() > preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd").CAPACITY: return false
	for uid in f.inventory:
		if not uid is String or not uid.is_valid_int() or int(uid)<1 or int(uid)>f.serial: return false
		var item: Variant=f.inventory[uid]
		var is_v14: bool = int(f.version) >= 14
		var max_q := 4 if is_v14 else 2
		if not item is Dictionary or item.get("slot") not in Rules.SLOTS or not Format.whole(item.get("q"),0,max_q): return false
		if not item.get("gift",false) is bool or not item.get("locked",false) is bool: return false
		if not Format.whole(item.get("style"),0,1 if item.slot=="weapon" else 2): return false
		if item.slot=="weapon" and not Rules.book.roles.has(item.get("job")): return false
		if is_v14:
			if item.has("forge_saving"):
				if not Format.whole(item.forge_saving, 0, 1000000): return false
				item.forge_saving = int(item.forge_saving)
			if item.has("paid_gold") or item.has("paid_material"): return false
			if not item.has("enhance") or not Format.whole(item.get("enhance"), 0, EquipmentRules.MAX_RANK): return false
		elif int(f.version) >= 13:
			if not item.has("enhance") or not item.has("paid_gold") or not item.has("paid_material"): return false
			if not Format.whole(item.get("enhance"), 0, 2 + 2 * int(item.q)): return false
			var cap := Rules.item_cost_cap(item)
			if not Format.whole(item.get("paid_gold"), 0, int(cap.gold)): return false
			if not Format.whole(item.get("paid_material"), 0, int(cap.material)): return false
	for n in f.claimed:
		if not Format.whole(n,5,45) or int(n) not in [5,15,25,35,45] or f.claimed.count(n)!=1: return false
	return true

static func _valid_equipment(f: Dictionary) -> bool:
	var eq: Variant = f.get("equipment")
	if not eq is Dictionary or eq.size() != 2 or not eq.has("wallet") or not eq.has("legacy_paid"): return false
	var wallet: Variant = eq.get("wallet")
	if not wallet is Dictionary or wallet.size() != 3: return false
	for key: String in ["purple", "gold_mat", "stone"]:
		if not wallet.has(key) or not Format.whole(wallet.get(key), 0, Rules.BALANCE_CAP): return false
	var legacy_paid: Variant = eq.get("legacy_paid")
	if not legacy_paid is Dictionary: return false
	for uid_raw: Variant in legacy_paid:
		if not uid_raw is String: return false
		var uid := String(uid_raw)
		if not uid.is_valid_int() or int(uid) < 1 or int(uid) > int(f.serial) or str(int(uid)) != uid: return false
		var entry: Variant = legacy_paid[uid_raw]
		if not entry is Dictionary or entry.size() != 3: return false
		if not entry.has("gold") or not entry.has("material") or not entry.has("slot"): return false
		var slot: Variant = entry.get("slot")
		if not slot is String or slot not in Rules.SLOTS: return false
		if not Format.whole(entry.get("gold"), 0, Rules.BALANCE_CAP): return false
		if not Format.whole(entry.get("material"), 0, Rules.BALANCE_CAP): return false
		if int(entry.gold) == 0 and int(entry.material) == 0: return false
	return true

## JSON numbers decode as floats. Keep identifiers and rank counters integral after loading.
static func _integer_fields(f: Dictionary) -> void:
	for key in ["aptitude_tickets","promotion_stones","handbooks","handbook_half","version","member_serial","serial","repeats","oil","refresh_at","repeat_wood_day","repeat_wood_wins"]: f[key]=int(f[key])
	for key in ["uses","assignments","claimed"]:
		for i in f[key].size(): f[key][i]=int(f[key][i])
	for key in f.buildings: f.buildings[key]=int(f.buildings[key])
	for item in f.inventory.values():
		item.q=int(item.q)
		item.style=int(item.style)
		item.enhance=int(item.enhance)
	var wallet: Dictionary = f.equipment.wallet
	for key: String in ["purple", "gold_mat", "stone"]:
		wallet[key] = int(wallet[key])
	for entry: Dictionary in f.equipment.legacy_paid.values():
		entry.gold = int(entry.gold)
		entry.material = int(entry.material)
	for d in f.members.values():
		for key in ["promotion_spent","aptitude_revision","handbooks_spent","tech","ult","xp","breaks","copies"]: d[key]=int(d[key])
		for key in ["spent","spent_dust"]:
			for field in d[key]: d[key][field]=int(d[key][field])
		d.paths=[int(d.paths[0]),int(d.paths[1])]
		d.quality = int(d.quality)
		for stat: String in Aptitude.KEYS:
			d.aptitude[stat] = int(d.aptitude[stat])
		if not d.aptitude_pending.is_empty():
			for stat: String in Aptitude.KEYS:
				d.aptitude_pending.candidate[stat] = int(d.aptitude_pending.candidate[stat])


## A returning member may have paid the old price for a prefix of the
## breakthroughs. Keep the exact sum for dismissal, including mixed histories.
static func _valid_break_payment(member: Dictionary) -> bool:
	# Historical prices changed once on main, then reverted for single-squad play.
	# A save may span both transitions. Each era covers consecutive breakthrough tiers.
	const ORIGINAL := [1800, 4800, 10800, 21600]
	const INTERIM := [1800, 5400, 16200, 48600]
	var paid: Variant = member.get("break_stones", {})
	if not paid is Dictionary: return false
	for key: Variant in paid:
		var index := StageDrops.TIERS.find(key)
		if index < 0 or index >= member.breaks or not Format.whole(paid[key], 1, 1): return false
	var amount: Variant = member.get("break_gold", 0)
	if not Format.whole(amount, 0, Rules.BALANCE_CAP): return false
	var possible := false
	for start in range(member.breaks + 1):
		for stop in range(start, member.breaks + 1):
			var total := 0
			for index in int(member.breaks):
				if not paid.has(StageDrops.TIERS[index]): continue
				var prices: Array = ORIGINAL if index < start else (INTERIM if index < stop else Rules.book.breakthrough.gold)
				total += int(prices[index])
			if total == int(amount):
				possible = true
				break
		if possible: break
	if not possible: return false
	for key: Variant in paid: paid[key] = 1
	if member.has("break_gold"): member.break_gold = int(amount)
	return true


static func _normalize_tavern(f: Dictionary) -> bool:
	var waiting: Variant = f.get("waiting_recruits", [])
	if not waiting is Array or waiting.size() > 8: return false
	for job: Variant in waiting:
		if not job is String or not Rules.book.roles.has(job): return false
	if f.has("drops"):
		if not StageDrops.valid(f.drops): return false
		f.drops = StageDrops.restore(f.drops)
	for member: Dictionary in f.members.values():
		for flag in ["favorite","locked"]:
			if not member.get(flag,false) is bool: return false
		if not _valid_break_payment(member): return false
	if not f.has("tavern"): return true
	var t: Variant = f.tavern
	if not t is Dictionary or not t.get("offers") is Dictionary or t.offers.size() > Tavern.capacity(f): return false
	if not Format.whole(t.get("at"),0,4102444800) or not Format.whole(t.get("free"),0,12): return false
	if not Format.whole(t.get("serial"),5,Tavern.MAX_SERIAL): return false
	for field in ["at","free","serial"]: t[field] = int(t[field])
	var locks := 0
	for key: Variant in t.offers:
		if not key is String or str(key.to_int()) != key or key.to_int() < 1 or key.to_int() > t.serial: return false
		var row: Variant = t.offers[key]
		if not row is Dictionary or not row.get("locked") is bool or not Rules.book.heroes.has(row.get("origin")): return false
		if not Format.whole(row.get("quality"),0,3) or not row.get("aptitude") is Dictionary: return false
		row.quality = int(row.quality)
		if not Aptitude.valid(row.quality,row.aptitude): return false
		for stat in Aptitude.KEYS: row.aptitude[stat] = int(row.aptitude[stat])
		if row.locked: locks += 1
	return locks <= 2
