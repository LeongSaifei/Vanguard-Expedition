extends RefCounted
## Persistent offers, elapsed refresh credit and atomic roster transactions.
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Apt = preload("res://scripts/models/roster/hero_aptitude.gd")
const Warehouse = preload("res://scripts/models/workshop/warehouse/gear_warehouse.gd")
const Stock = preload("res://scripts/models/camp/camp_resources.gd")
const ACTIONS: Array[String] = ["five_tavern_refresh","five_tavern_lock","five_hire","five_mark","five_dismiss"]
const PERIOD := 14400
const MAX_SERIAL := 2000000000


static func ensure(s: Dictionary, now: int) -> void:
	if s.five_class.has("tavern"): return
	s.five_class.tavern = {"at":now,"free":1,"serial":0,"offers":{}}
	_roll(s, s.five_class.tavern)


static func capacity(f: Dictionary) -> int:
	return maxi(5, 2 + int(f.buildings.tavern))


static func daily_bonus(f: Dictionary, now: int) -> int:
	# The first free refresh is already included in the replenishing stock.
	var used := 0 if now >= int(f.refresh_at) else int(f.get("refresh_used", 1))
	return maxi(0, int(Rules.book.camp_progression.free_refreshes[int(f.buildings.tavern)]) - 1 - used)


static func _roll(s: Dictionary, t: Dictionary) -> void:
	var pool := Rules.candidates(s)
	if pool.is_empty(): pool = Rules.book.heroes.keys()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for key: String in t.offers.keys():
		if not t.offers[key].locked: t.offers.erase(key)
	var cap := 0
	for gate: int in [2,5,10]:
		if Rules.cleared_stage(s, gate): cap += 1
	for i in capacity(s.five_class) - t.offers.size():
		var draw := rng.randi_range(1,100)
		var q := mini(cap, 3 if draw <= 2 else 2 if draw <= 10 else 1 if draw <= 35 else 0)
		t.serial += 1
		t.offers[str(t.serial)] = {"origin":pool[rng.randi_range(0,pool.size()-1)],"quality":q,
			"aptitude":Apt.roll(q,rng),"locked":false}


static func snapshot(model: RefCounted) -> Dictionary:
	var t: Dictionary = model.state.five_class.get("tavern",{}).duplicate(true)
	if t.is_empty(): return {}
	var now := int(model.progression_time())
	var periods := floori(maxi(0,now-int(t.at))/float(PERIOD))
	t.free = mini(12, t.free + periods)
	t.at = maxi(t.at, now) if t.free == 12 else t.at + periods * PERIOD
	return t


static func _fail(key: String) -> Dictionary:
	return {"ok":false,"reason":GameText.five_class(key),"code":"five."+key,"cost":0,"wood":0,"args":[]}


static func offer(model: RefCounted, action: String, id: String) -> Dictionary:
	return _resolve(model,action,id,false)


static func perform(model: RefCounted, action: String, id: String) -> Dictionary:
	var result := _resolve(model,action,id,true)
	if result.ok:
		model.sync_profiles()
		model.notify_changed()
	return result


static func _resolve(model: RefCounted, action: String, id: String, apply: bool) -> Dictionary:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var r := {"ok":true,"reason":"","cost":0,"wood":0,"code":"","args":[],"materials":{}}
	if action == "five_dismiss": return _dismiss(model,id,apply,r)
	if action == "five_mark":
		var parts := id.split("@")
		if parts.size()!=2 or parts[1] not in ["locked","favorite"] or not f.members.has(parts[0]):
			return _fail("tavern.stale")
		var member: Dictionary = f.members[parts[0]]
		if apply: member[parts[1]] = not member.get(parts[1],false)
		return r
	var t := snapshot(model)
	if t.is_empty(): return _fail("tavern.stale")
	var row: Dictionary = t.offers.get(id,{})
	match action:
		"five_tavern_refresh":
			if id != str(t.serial) or t.serial > MAX_SERIAL-capacity(f): return _fail("tavern.stale")
			if t.free == 0 and daily_bonus(f, int(model.progression_time())) == 0: r.cost = int(Rules.book.market.refresh)
		"five_tavern_lock":
			if row.is_empty(): return _fail("tavern.stale")
			if not row.locked and t.offers.values().filter(func(v: Dictionary) -> bool: return v.locked).size() >= 2:
				return _fail("tavern.limit")
		"five_hire":
			if row.is_empty(): return _fail("tavern.stale")
			if Rules.next_member_id(s,row.origin).is_empty(): return _fail("market.roster_full")
			var discount := int(Rules.book.camp_progression.direct_discount_pct[int(f.buildings.tavern)])
			r.cost = roundi(int(Rules.book.market.recruit) * (1 << int(row.quality)) * (100 - discount) / 100.0)
		_: return _fail("tavern.stale")
	if s.gold < r.cost:
		r.ok = false
		r.code = "five.resources"
		r.reason = Stock.bundle_shortfall(s,{"gold":r.cost})
		return r
	if not apply: return r
	match action:
		"five_tavern_refresh":
			s.lobby_rolled = mini(1000000000, int(s.get("lobby_rolled", 0)) + 1)
			var now := int(model.progression_time())
			if daily_bonus(f, now) > 0:
				f.refresh_used = 1 if now >= int(f.refresh_at) else int(f.get("refresh_used", 1)) + 1
				f.refresh_at = (floori(now / 86400.0) + 1) * 86400
			elif t.free > 0:
				t.free -= 1
			_roll(s,t)
		"five_tavern_lock": row.locked = not row.locked
		"five_hire":
			var uid := Rules.add_individual(s,row.origin)
			if uid.is_empty(): return _fail("market.roster_full")
			f.members[uid].quality = row.quality
			f.members[uid].aptitude = row.aptitude.duplicate()
			r.member_id = uid
			r.template_id = row.origin
			t.offers.erase(id)
	s.gold -= r.cost
	f.tavern = t
	return r


static func _dismiss(model: RefCounted, raw: String, apply: bool, r: Dictionary) -> Dictionary:
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	var target := raw.get_slice("@",0)
	var batch := target == "batch" or target.begins_with("batch:")
	var selected := target.trim_prefix("batch:").split(",")
	var ids: Array[String] = []
	var survivor := false
	var refund := {"gold":0,"stones":{},"books":0,"gear":0}
	var worn: Array = []
	for m: Dictionary in s.roster:
		var uid: String = m.id
		var d: Dictionary = f.members[uid]
		var gear: Array = d.items.values().filter(func(v: String) -> bool: return v != "")
		var protected_member: bool = uid in s.party or uid in f.training \
			or d.get("favorite",false) or d.get("locked",false) or not d.aptitude_pending.is_empty() \
			or model.member_expedition_locked(uid) or uid in f.get("occupied_members",{})
		var invested: bool = m.level > 1 or d.xp > 0 or d.breaks > 0 or d.handbooks_spent > 0 \
			or d.promotion_spent > 0 or d.aptitude_revision > 0 or d.get("career_revision",0) > 0 \
			or not gear.is_empty() or d.quality >= 2 or not d.get("talent_ranks",{}).is_empty()
		var included := target == "batch" or uid in selected
		if protected_member or ((invested or not included) if batch else uid != target):
			if m.archetype != "cleric": survivor = true
			continue
		ids.append(uid)
		worn.append_array(gear)
		refund.books += d.handbooks_spent
		refund.gear += gear.size()
		refund.gold += roundi(int(d.get("break_gold",0))*0.9)
		for key: String in d.get("break_stones",{}):
			refund.stones[key] = refund.stones.get(key,0)+roundi(int(d.break_stones[key])*0.9)
	if ids.is_empty(): return _fail("tavern.busy")
	if not survivor: return _fail("tavern.last")
	if Rules.bag_size(f)+refund.gear > Warehouse.CAPACITY or f.handbooks+refund.books > Rules.BALANCE_CAP \
			or s.gold+refund.gold > Stock.MAX_SAVED_BALANCE:
		return _fail("tavern.space")
	for key: String in refund.stones:
		if int(f.drops.stones.get(key,0))+refund.stones[key] > 1000000000: return _fail("tavern.space")
	r.confirm = target+"@"+JSON.stringify([ids,worn,refund]).sha256_text()
	r.refund = refund
	r.ids = ids
	if not apply: return r
	if raw != r.confirm: return _fail("tavern.stale")
	if s.get("study_priority", "") in ids: s.study_priority = ""
	if s.get("auto_study", "") in ids:
		s.auto_study = ""
		s.study_credit = 0
	for uid: String in ids:
		f.members.erase(uid)
		for index in s.get("squad_presets", []).size():
			var preset: Dictionary = s.squad_presets[index]
			if uid in preset.get("party", []):
				preset.party.erase(uid)
				s.squad_presets[index] = preload("res://scripts/models/roster/squad_presets.gd").capture(preset.party, preset.formations, preset.get("gear", {}))
		s.talents.erase(uid)
		for formation: Dictionary in s.formations.values(): formation.erase(uid)
		for item: Dictionary in s.get("forge",{}).get("inscriptions",[]):
			if item.get("owner") == uid: item.owner = ""
		if Rules.member_serial(uid)>0: s.slots.erase(uid)
	for d: Dictionary in f.members.values():
		if d.guard in ids: d.guard = ""
	for i in range(s.roster.size()-1,-1,-1):
		if s.roster[i].id in ids: s.roster.remove_at(i)
	s.gold += refund.gold
	for key: String in refund.stones:
		f.drops.stones[key] = int(f.drops.stones.get(key,0))+refund.stones[key]
	f.handbooks += refund.books
	var waiting: Array = f.get("waiting_recruits", [])
	while not waiting.is_empty() and s.roster.size() < Rules.MEMBER_LIMIT:
		var uid := Rules.add_individual(s, waiting.front())
		if uid.is_empty(): break
		if s.camp_hub.has("guide_tasks"):
			f.members[uid].aptitude = {"hp":4,"atk":4,"def":4}
		waiting.pop_front()
	return r
