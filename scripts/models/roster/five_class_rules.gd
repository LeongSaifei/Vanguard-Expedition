extends RefCounted
## 计算职业养成面板、招募池与旧档迁移。

const Data = preload("res://scripts/models/game_data.gd")
const Attributes = preload("res://scripts/models/roster/hero_attributes.gd")
const Aptitude = preload("res://scripts/models/roster/hero_aptitude.gd")
const Ledger = preload("res://scripts/models/roster/equipment_ledger.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
const FIRE_REBALANCE_VERSION := 7
const Career = preload("res://scripts/models/roster/career/career_rules.gd")
const VERSION := 15
const MEMBER_LIMIT := 200
const MAX_MEMBER_SERIAL := 2000000000
const BALANCE_CAP := preload("res://scripts/models/camp/camp_resources.gd").MAX_SAVED_BALANCE
const RAW := ["iron", "hide", "dust"]
const SLOTS := ["weapon","armor","trinket"]
static var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/five_class.json"))

const QUEUE_LIMIT := 99

static func exchange_seconds(fire: int) -> int:
	return 12 - clampi(fire, 1, 10)

static func gear_refund(item: Dictionary) -> Dictionary:
	var slot := String(item.get("slot", ""))
	var q := int(item.get("q", -1))
	var rank := int(item.get("enhance", -1))
	var result := EquipmentRules.refund(slot, q, rank)
	if not result.is_empty() and item.has("forge_saving"):
		var basis := int(EquipmentRules.standard_cost(slot, q, rank).gold) - int(item.forge_saving)
		result.gold = ceili(0.9 * maxi(0, basis))
	return result


static func forge_gold(f: Dictionary, gold: int) -> int:
	if gold <= 0: return 0
	var discounts: Array = book.camp_progression.get("forge_discount_pct", [0])
	var level := clampi(int(f.buildings.get("forge", 0)), 0, discounts.size() - 1)
	return maxi(1, roundi(float(gold) * (100.0 - float(discounts[level])) / 100.0))

## Existing template keys are permanent legacy identities. Only this codec knows
## the new key format. A future profession change must not rewrite an identity.
static func template_id(id: String) -> String:
	if book.heroes.has(id): return id
	var split := id.find("_")
	if split < 2 or split > 11 or not id.begins_with("u"): return ""
	var digits := id.substr(1, split - 1)
	var number := digits.to_int()
	if number < 1 or number > MAX_MEMBER_SERIAL or str(number) != digits: return ""
	var origin := id.substr(split + 1)
	return origin if book.heroes.has(origin) else ""


static func member_serial(id: String) -> int:
	if book.heroes.has(id) or template_id(id).is_empty(): return 0
	return id.substr(1, id.find("_") - 1).to_int()


## Pure quote. Only a committed insertion consumes the serial.
static func next_member_id(s: Dictionary, origin: String) -> String:
	if not book.heroes.has(origin) or s.roster.size() >= MEMBER_LIMIT: return ""
	var f: Dictionary = s.five_class
	var number := int(f.get("member_serial", -1)) + 1
	if number < 1 or number > MAX_MEMBER_SERIAL or not s.slots.has(origin): return ""
	var uid := "u%d_%s" % [number, origin]
	if s.slots.has(uid) or f.members.has(uid): return ""
	return uid


## Project a fresh recruit without reading an existing member's equipment or XP.
static func recruit_draft(_s: Dictionary, origin: String) -> Dictionary:
	if not book.heroes.has(origin): return {}
	var recruit := member(origin, 1)
	var progress := development(1)
	return {"member":recruit, "progress":progress}


## Called by a validated action. No price, event, shop or RNG side effects.
static func add_individual(s: Dictionary, origin: String) -> String:
	var uid := next_member_id(s, origin)
	if uid.is_empty(): return ""
	var f: Dictionary = s.five_class
	var draft := recruit_draft(s, origin)
	var recruit: Dictionary = draft.member
	recruit.id = uid
	var progress: Dictionary = draft.progress
	_init_aptitude(progress)
	s.slots[uid] = s.slots[origin].duplicate(true)
	progress.merge(Career.initial(progress, origin, job(origin)))
	f.members[uid] = progress
	s.roster.append(recruit)
	f.member_serial = member_serial(uid)
	s.codex.humans[Career.form_visual(recruit.archetype, progress)] = {"recruited":true}
	return uid


static func job(id: String) -> String:
	id = template_id(id)
	for key in book.roles:
		if id in book.roles[key].ids: return key
	return ""

## The live roster already records a profession. Verify it against the authored
## template list, never infer it from an old portrait, name or skill.
static func bind_roster_career(row: Dictionary, progress: Dictionary) -> bool:
	if progress.has("career_revision"): return true
	var origin := template_id(row.get("id", ""))
	var role := job(origin)
	if role.is_empty() or row.get("archetype") != role: return false
	if progress.get("template_id", origin) != origin or progress.get("base_class_id", role) != role: return false
	var mapping: Dictionary = Career.DATA.data.legacy_templates
	if not mapping.has(origin) or mapping[origin] not in ["", role]: return false
	if not str(progress.get("branch_id", "")).is_empty() or progress.get("has_specialized", false): return false
	if not progress.get("talent_ranks", {}).is_empty() or progress.get("free_respec_used", false): return false
	progress.merge(Career.initial(progress, origin, role))
	return progress.has("career_revision")


static func member(id: String, level: int) -> Dictionary:
	return {"id":id,"archetype":job(id),"level":level,"gear":0,"broken":false,"awakened":false,"spec":""}

static func recruit_level(_roster: Array) -> int:
	return 1

static func development(level: int) -> Dictionary:
	return {"copies":1,"promotion_spent":0,"aptitude_revision":0,"handbooks_spent":0,"xp":0,"tech":0,"ult":0,"breaks":floori((level - 1) / 20.0),
		"spent":{"tech":0,"ult":0},"spent_dust":{"tech":0,"ult":0},"paths":[0,0],
		"items":{"weapon":"","armor":"","trinket":""},"guard":""}

static func next_style(slot: String, style: int, role: String) -> int:
	var next := (style + 1) % (2 if slot == "weapon" else 3)
	if slot == "trinket" and role == "cleric" and next == 1 and preload("res://scripts/models/expedition/core_switch.gd").enabled():
		return 2
	return next

static func star(copies: int) -> int:
	return 3 if copies>=9 else (2 if copies>=3 else 1)

static func talent_count(level: int) -> int:
	return int(level>=book.talent_levels[0])+int(level>=book.talent_levels[1])

## Recruitment, roster and combat all resolve the active kit from the same career record.
static func career_key(base: String, progress: Dictionary) -> String:
	return Career.active_key(base, progress)


static func technique_node(progress: Dictionary) -> Dictionary:
	var ranks: Dictionary = progress.get("talent_ranks", {})
	if ranks.is_empty(): return {}
	var branch: String = Career.project(progress, Career.DATA.data).branch_id
	for node: Dictionary in Career.TalentTree.templates(branch, "branch").values():
		if node.get("replace_slot") == "tech" and int(ranks.get(node.id, 0)) > 0:
			return node
	return {}


static func profile(m: Dictionary, f: Dictionary, fixed_skills := true) -> Dictionary:
	var id: String = m.id
	var origin := template_id(id)
	var key := job(id)
	var d: Dictionary = f.members.get(id, {})
	if d.is_empty():
		d = development(int(m.level))
		d.merge(Career.initial(d, origin, key))
	var n := int(m.level)-1
	var growth: Dictionary = book.growth
	var p := d.duplicate(true)
	var handler := origin
	if fixed_skills and d.has("base_class_id"):
		var active := career_key(key, d)
		var branch := "" if active == key else active
		var kit: Dictionary = Career.DATA.data.kits[active]
		handler = kit.handler
		p.tech = int(d.breaks >= 1)
		p.ult = int(d.breaks >= 3 and not branch.is_empty())
		p.branch_passive = not branch.is_empty()
		p.branch_id = branch
		p.active_branch_id = branch
		p.talent_effects = []
		p.paths = [0, 0]
		p.base_handler = key
		if key == "cleric":
			p.basic_heal_bp = int(Career.DATA.data.kits[key].heal_bp)
	elif fixed_skills:
		p.tech = int(d.breaks >= 1)
		p.ult = 0
		p.branch_passive = false
	var h: Dictionary = book.heroes[p.get("base_handler", handler)]
	p.merge({"id":handler,"member_id":id,"template_id":origin,"job":key,"variant":book.roles[key].ids.find(handler),"level":m.level,"interval":h.interval,"range":h.reach,"ti":0,"wl":0,"al":0})
	if p.has("basic_heal_bp") and preload("res://scripts/models/expedition/core_switch.gd").enabled():
		p.interval = preload("res://scripts/battle_core/pve_v2/priest.gd").INTERVAL
	var series_items := []
	var attack_pct := 0.0
	var hp_pct := 0.0
	var armor_add := 0
	for slot in SLOTS:
		var item: Dictionary = f.inventory.get(d.items[slot],{})
		if item.has("series"):
			series_items.append(item)
			p[slot] = -1
			continue
		p[slot] = item.get("style",-1)
		if item.is_empty(): continue
		var q := int(item.q)
		var e := int(item.get("enhance", 0))
		var stats_part := EquipmentRules.stats(slot, q, e)
		if stats_part.is_empty(): continue
		match slot:
			"weapon":
				attack_pct = float(stats_part.attack_pct)
				p.wl = e
			"armor":
				hp_pct = float(stats_part.hp_pct)
				armor_add = int(stats_part.armor_add)
				p.al = e
			"trinket":
				p.ti = float(stats_part.ti)
	var base_hp := float(h.hp) * _growth(n, growth.hp)
	var base_atk := float(h.atk) * _growth(n, growth.atk)
	var base_def := int(h.armor) + floori(n / 10.0) * int(book.roles[key].armor_step)
	var effects := {}
	var invested: Dictionary = d.get("talent_ranks", {})
	if not series_items.is_empty():
		effects = preload("res://scripts/models/roster/gear_attributes.gd").aggregate(series_items, key)
	if not invested.is_empty() and fixed_skills:
		p.talent_effects = preload("res://scripts/models/roster/career/talent_rules.gd").project(p).effects
	var stats: Dictionary
	if effects.is_empty():
		stats = Attributes.panel(base_hp, base_atk, base_def, hp_pct, attack_pct, armor_add, d.get("aptitude", {}))
	else:
		stats = Attributes.series_panel([base_hp, base_atk, base_def], [hp_pct, attack_pct, 0.0],
			armor_add, d.get("aptitude", {}), effects)
		p.gear_effects = effects
	p.merge(stats, true)
	if p.trinket == 1 and (key != "cleric" or not preload("res://scripts/models/expedition/core_switch.gd").enabled()): p.interval /= 1.0 + float(p.ti)/100.0
	p.level_cap = level_cap(int(f.buildings.fire), int(d.breaks))
	var quality := int(d.get("quality", 0))
	p.quality = quality
	p.aptitude_cap = Aptitude.cap(quality)
	p.erase("aptitude_pending")
	p.erase("promotion_spent")
	p.erase("aptitude_revision")
	return p

static func _growth(n: int, coefficients: Array) -> float:
	var late := maxi(0, n + 1 - int(book.growth.late_start))
	return 1.0 + float(coefficients[0])*n + float(coefficients[1])*n*n + float(book.growth.late_cubic) * late * late * late

static func total_xp(level: int) -> int:
	var value := 0
	for i in range(level - 1): value += int(book.xp[i])
	return value

static func clocks() -> Dictionary:
	return {"day":0, "seconds":0.0, "wins":[0,0], "xp":[0.0,0.0], "bench":{}, "drops":{"iron":0,"hide":0,"dust":0}}

static func fill_slots(s: Dictionary) -> void:
	var taken := []
	for slot in s.slots.values(): taken.append(slot.get("visual",""))
	for id in book.heroes:
		var key := job(id)
		if String(s.slots.get(id, {}).get("visual", "")).is_empty():
			var visual := String(book.heroes[id].character_id)
			if visual in taken:
				visual = Data._first_free_visual(key, taken)
			s.slots[id] = {"visual":visual}
			taken.append(visual)
		s.slots[id].archetype = key
		var slot: Dictionary = s.slots[id]
		var old_label := "%s　%s" % [book.heroes[id].label, book.heroes[id].duty]
		if String(slot.get("name", "")) in ["", old_label, String(book.heroes[id].label)]:
			slot.name = Data.visual_name(slot.visual)

static func empty_equipment() -> Dictionary:
	return {"wallet": {"purple": 0, "gold_mat": 0, "stone": 0}, "legacy_paid": {}}

static func _progression() -> Dictionary:
	var f := {"version":VERSION,"aptitude_tickets":0,"promotion_stones":0,"handbooks":0,"handbook_fraction":0.0,"handbook_half":0,"member_serial":0,"gather":"dust","gather_fraction":{"iron":0.0,"hide":0.0,"dust":0.0},"members":{},"buildings":{"fire":1,"tavern":1,"forge":1,"training":0},
		"shop":[],"refresh_at":0,"first_used":false,"oil":0,"uses":[0,0],"training":{},
		"assignments":[-1,-1],"fraction":[0.0,0.0],"repeats":0,"inventory":{},"serial":0,"claimed":[],
		"repeat_wood_day":0,"repeat_wood_wins":0,"equipment":empty_equipment()}
	f.clock = clocks()
	return f


static func fresh() -> Dictionary:
	var s := Data.starting_state()
	var f := _progression()
	s.five_class=f
	s.roster=[]
	s.party=["rogue","ranger"]
	f.idle_scrolls = 0
	s.camp_hub.guide_tasks = preload("res://scripts/contracts/guide/beginner_guide.gd").fresh()
	s.gold=0
	s.wood=0
	s.codex.humans={}
	var used: Array=[]
	for key in book.roles:
		for id in book.roles[key].ids.slice(0,2):
			var visual := String(book.heroes[id].character_id)
			used.append(visual)
			s.slots[id]={"visual":visual,"archetype":key,"name":Data.visual_name(visual)}
	for id in ["warden","s12"]:
		var visual:=Data._first_free_visual("warden",used)
		used.append(visual)
		s.slots[id]={"visual":visual,"archetype":"warden","name":Data.visual_name(visual,id)}
	fill_slots(s)
	for id in s.party:
		s.roster.append(member(id,1))
		var progress := development(1)
		_init_aptitude(progress)
		progress.aptitude = {"hp":6,"atk":6,"def":6}
		progress.merge(Career.initial(progress, id, job(id)))
		f.members[id]=progress
		s.codex.humans[Career.form_visual(job(id), progress)]={"recruited":true}
	roll_shop(s)
	return s


## Allocate each old slot once. Match the actual portrait before falling back to its profession.
static func _legacy_ids(slots: Dictionary) -> Dictionary:
	var ids := {}
	var free: Array = book.heroes.keys()
	for old: String in Data.SLOTS:
		for id: String in free:
			if book.heroes[id].character_id == slots[old].visual:
				ids[old] = id
				free.erase(id)
				break
	for old: String in Data.SLOTS:
		if ids.has(old): continue
		var key := String(slots[old].archetype)
		if not book.roles.has(key): key = "knight"
		var target := old if free.has(old) and job(old) == key else ""
		if target.is_empty():
			for candidate: String in book.roles[key].ids:
				if free.has(candidate):
					target = candidate
					break
		if target.is_empty(): target = free.front()
		ids[old] = target
		free.erase(target)
	return ids


static func _rekey(source: Dictionary, ids: Dictionary) -> Dictionary:
	var result := {}
	for old: String in source:
		result[ids.get(old, old)] = source[old]
	return result


## Only called for a validated pre-progression save. Keep the original available for backup.
static func upgrade_legacy(value: Dictionary) -> Dictionary:
	var s := value.duplicate(true)
	if s.has("five_class"): return s
	Data.restore_character_jobs(s)
	var ids := _legacy_ids(s.slots)
	var f := _progression()
	s.five_class = f
	s.slots = _rekey(s.slots, ids)
	fill_slots(s)
	var used := []
	for slot: Dictionary in s.slots.values(): used.append(slot.visual)
	for old: String in Data.SLOTS:
		if s.slots.has(old): continue
		var visual := Data._first_free_visual("warden", used)
		s.slots[old] = {"visual":visual, "archetype":"warden", "name":Data.visual_name(visual,old)}
		used.append(visual)
	s.talents = _rekey(s.talents, ids)
	for map_id: String in s.formations:
		s.formations[map_id] = _rekey(s.formations[map_id], ids)
	for item: Dictionary in s.get("forge", {}).get("inscriptions", []):
		item.owner = ids.get(item.owner, item.owner)
	s.camp = clampi(int(s.camp), 1, building_max("fire"))
	for field: String in Data.PARTY_KEYS:
		for i: int in s[field].size(): s[field][i] = ids[s[field][i]]
	for preset: Dictionary in s.get("squad_presets", []):
		if preset.is_empty(): continue
		for i in preset.party.size(): preset.party[i] = ids[preset.party[i]]
		if preset.has("gear"): preset.gear = _rekey(preset.gear, ids)
		for map_id in preset.formations:
			preset.formations[map_id] = _rekey(preset.formations[map_id], ids)
	f.buildings.fire = s.camp
	f.first_used = s.roster.size() > 2
	for m: Dictionary in s.roster:
		m.id = ids[m.id]
		m.archetype = job(m.id)
		if not m.spec.is_empty() and Data.spec_of(m.archetype, m.spec).is_empty(): m.spec = ""
		var d := development(m.level)
		if m.gear > 0:
			var rank := ceili(6.0 * m.gear / Data.MAX_GEAR)
			var old_q := ceili(rank / 2.0) - 1
			var q := EquipmentRules.legacy_q(old_q)
			var weapon_uid := new_item(f, "weapon", 0, q, m.archetype)
			f.inventory[weapon_uid].enhance = mini(rank, 2 + 2 * old_q)
			d.items.weapon = weapon_uid
		_init_aptitude(d, 0, _migration_rng(s, m.id))
		f.members[m.id] = d
	roll_shop(s)
	return s


const SQUAD_STAGES := [3, 8, 15, 30]


static func party_limit(s: Dictionary) -> int:
	var limit := 2
	for threshold: int in SQUAD_STAGES:
		if not cleared_stage(s, threshold): break
		limit += 1
	return limit


static func next_squad_stage(s: Dictionary) -> int:
	var offset := party_limit(s) - 2
	return SQUAD_STAGES[offset] if offset < SQUAD_STAGES.size() else 0


static func cleared_stage(s: Dictionary, number: int) -> bool:
	if number <= 0: return true
	var region := floori(float(number - 1) / Data.STAGES_PER_REGION)
	var slot := (number - 1) % Data.STAGES_PER_REGION + 1
	return Data.stage_id(region, slot) in s.cleared

static func building_max(key: String) -> int:
	return book.buildings[key].size() - 1

static func fire_cap(s: Dictionary) -> int:
	var cap := int(s.camp)
	var clears: Array = book.camp_progression.clear_stage
	while cap < clears.size() and cleared_stage(s, int(clears[cap])):
		cap += 1
	return cap

static func level_cap(fire: int, breaks: int) -> int:
	return mini(20 + 20 * breaks, int(book.camp_progression.hero_level_cap[fire - 1]))

static func gate(id: String) -> int:
	var variant: int = book.roles[job(id)].ids.find(template_id(id))
	return int(book.camp_progression.recruit_clear[variant])

static func _owns_template(f: Dictionary, origin: String) -> bool:
	if f.members.has(origin):
		return true
	for member_id: Variant in f.members:
		if template_id(String(member_id)) == origin:
			return true
	return false

static func unlocked(s: Dictionary, id: String) -> bool:
	var origin := template_id(id)
	if origin.is_empty():
		return false
	var f: Dictionary = s.five_class
	return f.members.has(id) or _owns_template(f, origin) or cleared_stage(s, gate(origin))

static func candidates(s: Dictionary) -> Array:
	var pool := []
	for id: String in book.heroes:
		if unlocked(s, id):
			pool.append(id)
	return pool

static func roll_shop(s: Dictionary) -> void:
	var pool := candidates(s)
	pool.shuffle()
	s.five_class.shop=pool.slice(0,2+int(s.five_class.buildings.tavern))

static func add_xp(m: Dictionary, d: Dictionary, amount: int, fire: int) -> void:
	var remaining := 0
	for i in range(int(m.level)-1,book.xp.size()): remaining+=int(book.xp[i])
	d.xp=mini(remaining,int(d.xp)+amount)
	var cap := level_cap(fire, int(d.breaks))
	while int(m.level) < cap:
		var need := int(book.xp[int(m.level)-1])
		if int(d.xp)<need: break
		d.xp-=need
		m.level+=1

static func credit_handbooks(f: Dictionary, amount: int) -> int:
	var accepted := clampi(amount, 0, BALANCE_CAP - int(f.handbooks))
	f.handbooks += accepted
	return accepted


# 只有已经到达 100 级才回流，突破门槛处保持储存。
static func grant_natural_xp(m: Dictionary, f: Dictionary, amount: int, fire: int) -> int:
	if amount <= 0: return 0
	var d: Dictionary = f.members[m.id]
	var room := total_xp(100) - total_xp(int(m.level)) - int(d.xp)
	add_xp(m, d, amount, fire)
	if int(m.level) < 100 or amount <= room: return 0
	var halves := int(f.handbook_half) + amount - room
	f.handbook_half = halves % 2
	return credit_handbooks(f, halves >> 1)


# target 为绝对等级，0 表示本阶段可负担的最高整级。
static func handbook_quote(m: Dictionary, f: Dictionary, target: int, fire: int) -> Dictionary:
	var d: Dictionary = f.members.get(m.get("id", ""), {})
	if d.is_empty(): return {"ok":false, "code":"member"}
	var level := int(m.level)
	var cap := level_cap(fire, int(d.breaks))
	var goal := cap if target == 0 else target
	if goal <= level or goal > cap: return {"ok":false, "code":"level", "cap":cap}
	var cost := -int(d.xp)
	var reached := level
	while reached < goal:
		var next_cost := cost + int(book.xp[reached - 1])
		if next_cost > int(f.handbooks): break
		cost = next_cost
		reached += 1
	if reached == level:
		return {"ok":false, "code":"balance", "cap":cap}
	if cost <= 0: return {"ok":false, "code":"stored", "cap":cap}
	return {"ok":true, "code":"ok", "level":level, "requested":goal, "target":reached, "cost":cost, "cap":cap}


static func spend_handbooks(m: Dictionary, f: Dictionary, target: int, fire: int) -> Dictionary:
	var quote := handbook_quote(m, f, target, fire)
	if not quote.ok: return quote
	var d: Dictionary = f.members[m.id]
	f.handbooks -= int(quote.cost)
	d.handbooks_spent += int(quote.cost)
	add_xp(m, d, int(quote.cost), fire)
	return quote


static func band(region: int) -> int:
	return 0 if region<2 else (1 if region<6 else 2)

static func first_clear_xp(region: int, stage: int) -> int:
	if region >= Data.ExpeditionCatalog.REGIONS_PER_ACT:
		return int(book.income.return_clear_xp[stage - 1])
	return int(book.income.xp[band(region)])

static func all_built(f: Dictionary) -> bool:
	for key: String in book.buildings:
		if int(f.buildings[key]) < building_max(key): return false
	return true

static func _max_forge_gold(gold: int) -> int:
	var discounts: Array = book.camp_progression.get("forge_discount_pct", [0])
	var best := 0
	for i in discounts.size():
		var price := maxi(1, roundi(float(gold) * (100.0 - float(discounts[i])) / 100.0))
		best = maxi(best, price)
	return best


## 可达配方投入上界。材料含部位系数，赠装免制作费，金币按锻造折扣中的最高价计。
static func item_cost_cap(item: Dictionary) -> Dictionary:
	var slot := String(item.get("slot", ""))
	var q := int(item.get("q", 0))
	var e := Ledger.level(item)
	var gift := bool(item.get("gift", false))
	var recipe: Dictionary = book.gear_recipe
	var enhance_cfg: Dictionary = book.enhance
	var raw: String = book.materials.slots[slot]
	var factor := int(book.materials.recipe_factor[raw])
	var max_gold := 0
	var max_units := 0
	if not gift:
		max_gold += int(recipe.gold[0])
		max_units += int(recipe.material[0])
	for tier in range(1, q + 1):
		max_gold += _max_forge_gold(int(recipe.gold[tier]))
		max_units += int(recipe.material[tier])
	for step in range(e):
		max_gold += _max_forge_gold(int(enhance_cfg.gold[step]))
		max_units += int(enhance_cfg.material[step])
	return {"gold": max_gold, "material": max_units * factor}


static func new_item(f: Dictionary,slot: String,style: int,q: int,key: String) -> String:
	f.serial+=1
	var uid := str(int(f.serial))
	var item := {"slot":slot,"style":style,"q":q,"job":key if slot=="weapon" else "","enhance":0}
	f.inventory[uid]=item
	return uid

static func owner(f: Dictionary,uid: String) -> String:
	for id in f.members:
		if uid in f.members[id].items.values(): return id
	return ""

static func bag_size(f: Dictionary) -> int:
	var worn := 0
	for d in f.members.values():
		for uid in d.items.values(): worn+=int(uid!="")
	return f.inventory.size()-worn

static func stage_materials(region: int, stage: int, first: bool, wins := 0, carry: Dictionary = {}) -> Dictionary:
	var rates: Dictionary = book.materials
	var bracket := band(region)
	var weight := 1.0 if first else float(rates.weights[int(wins >= rates.cut[0]) + int(wins >= rates.cut[1])])
	var portion := float(rates.first[bracket] if first else rates.repeat[bracket])
	if stage == 5: portion = float(rates.boss_first[bracket] if first else rates.boss_repeat[bracket])
	var index := region % RAW.size() if stage == 4 else stage - 1
	var bundle := {}
	for raw: String in RAW:
		if stage != 5 and raw != RAW[index]: continue
		# A boss drop at the lowest rate is exactly 1/32 of a unit.
		var units := roundi(portion * int(rates.yield_factor[raw]) * weight * 32) + int(carry.get(raw,0))
		if units >= 32: bundle[raw] = floori(units / 32.0)
		carry[raw] = units % 32
	return bundle

static func first_clear_wood(region: int, stage: int) -> int:
	var number := region * Data.STAGES_PER_REGION + stage
	var wood: Dictionary = book.income.expedition_wood
	return int(wood.first) if number >= int(wood.first_from) and number <= int(wood.first_through) else 0

static func migrate(s: Dictionary) -> void:
	migrate_checked(s)


static func migrate_checked(s: Dictionary) -> bool:
	var f: Dictionary = s.five_class
	if int(f.version) >= VERSION: return true
	if int(f.version) < 5:
		_migrate_currency(s)
	if int(f.version) < 6:
		_migrate_first_clear_wood(s)
	if int(f.version) < FIRE_REBALANCE_VERSION:
		f.buildings.fire = [1, 3, 5][int(f.buildings.fire) - 1]
		s.camp = f.buildings.fire
	if int(f.version) < 8:
		f.clock = clocks()
	if int(f.version) < 9:
		f.member_serial = 0
	if int(f.version) < 10:
		_migrate_aptitude(s)
	if int(f.version) < 11:
		_migrate_handbooks(s)
	if int(f.version) < 12:
		f.aptitude_tickets = 0
		f.promotion_stones = 0
		for d: Dictionary in f.members.values():
			d.promotion_spent = 0
			d.aptitude_revision = 0
	if int(f.version) < 13 and not _migrate_equipment_ledger(s):
		return false
	if int(f.version) < 14 and not _migrate_equipment_v14(s):
		return false
	# v15 replaces the shared multi-rank tree. Keep the specialization even
	# if the member must still break through twice to reactivate it.
	if int(f.version) < 15:
		for member: Dictionary in f.members.values():
			if member.has("talent_ranks"):
				if not member.talent_ranks is Dictionary: return false
				member.talent_ranks = {}
	f.version = VERSION
	return true


static func _migrate_equipment_v14(s: Dictionary) -> bool:
	var f: Dictionary = s.five_class
	var equipment := empty_equipment()
	var legacy_paid: Dictionary = equipment.legacy_paid
	var converted := {}
	for uid_raw: Variant in f.inventory:
		var uid := String(uid_raw)
		var item: Dictionary = f.inventory[uid_raw]
		var new_q := EquipmentRules.legacy_q(int(item.get("q", -1)))
		var rank := int(item.get("enhance", 0))
		var slot := String(item.get("slot", ""))
		if new_q < 0 or not EquipmentRules.valid(slot, new_q, rank):
			return false
		var pg := int(item.get("paid_gold", 0))
		var pm := int(item.get("paid_material", 0))
		if pg < 0 or pm < 0 or pg > BALANCE_CAP or pm > BALANCE_CAP:
			return false
		converted[uid] = {"q": new_q, "enhance": rank, "pg": pg, "pm": pm, "slot": slot}
	for uid: String in converted:
		var entry: Dictionary = converted[uid]
		var item: Dictionary = f.inventory[uid]
		item.q = int(entry.q)
		item.enhance = int(entry.enhance)
		item.erase("paid_gold")
		item.erase("paid_material")
		if int(entry.pg) > 0 or int(entry.pm) > 0:
			legacy_paid[uid] = {"gold": int(entry.pg), "material": int(entry.pm), "slot": String(entry.slot)}
			if not f.has("legacy_equipment_origin"):
				f.legacy_equipment_origin = {}
			f.legacy_equipment_origin[uid] = {"q": int(entry.q), "enhance": int(entry.enhance)}
	f.equipment = equipment
	return true


static func _migrate_equipment_ledger(s: Dictionary) -> bool:
	var f: Dictionary = s.five_class
	var gold_add := 0
	var mat_add := {"iron": 0, "hide": 0, "dust": 0}
	for d: Dictionary in f.members.values():
		var slots_enh: Dictionary = d.get("enhance", {})
		for slot: String in SLOTS:
			var rank := int(slots_enh.get(slot, 0))
			var part := Ledger.legacy_slot(slot, rank)
			var raw: String = book.materials.slots[slot]
			var cur_gold := int(s.gold) + gold_add
			var cur_mat := int(s.materials.get(raw, 0)) + int(mat_add[raw])
			if not Ledger.fits({"gold": cur_gold, "material": cur_mat}, int(part.gold), int(part.material)):
				return false
			gold_add += int(part.gold)
			mat_add[raw] = int(mat_add[raw]) + int(part.material)
	for item: Dictionary in f.inventory.values():
		Ledger.initialize(item)
	for d: Dictionary in f.members.values():
		d.erase("enhance")
	s.gold = int(s.gold) + gold_add
	for raw: String in RAW:
		if int(mat_add[raw]) > 0:
			s.materials[raw] = int(s.materials.get(raw, 0)) + int(mat_add[raw])
	return true


static func _migrate_handbooks(s: Dictionary) -> void:
	var f: Dictionary = s.five_class
	# v10 的储存经验按旧表逐级还原，末级进度向下取整。
	f.handbook_fraction = 0.0
	f.handbooks = 0
	f.handbook_half = 0
	for member in s.roster:
		var d: Dictionary = f.members[member.id]
		d.handbooks_spent = 0
		var left := int(d.xp)
		d.xp = 0
		for index in range(int(member.level) - 1, book.xp.size()):
			if left <= 0: break
			var old_cost := 85 + 46 * index
			d.xp += floori(float(mini(left, old_cost) * int(book.xp[index])) / old_cost)
			left -= old_cost

static func _init_aptitude(progress: Dictionary, quality := 0, rng: RandomNumberGenerator = null) -> void:
	var roller := rng
	if roller == null:
		roller = RandomNumberGenerator.new()
		roller.randomize()
	progress.quality = quality
	progress.aptitude = Aptitude.roll(quality, roller)
	progress.aptitude_pending = {}

static func _migration_rng(s: Dictionary, uid: String) -> RandomNumberGenerator:
	var raw_seed: Variant = s.get("seed", 0)
	var base := int(raw_seed) if (raw_seed is int or raw_seed is float) and is_finite(float(raw_seed)) else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(("aptitude:%d:%s" % [base, uid]).hash())
	return rng

static func _migrate_aptitude(s: Dictionary) -> void:
	var f: Dictionary = s.five_class
	for uid: String in f.members:
		var d: Dictionary = f.members[uid]
		# Pre-v10 saves have no authoritative aptitude or pending choice.
		_init_aptitude(d, 0, _migration_rng(s, uid))

static func _migrate_first_clear_wood(s: Dictionary) -> void:
	var f: Dictionary = s.five_class
	var wood := int(s.wood)
	for region in 10:
		for stage in range(1, Data.STAGES_PER_REGION + 1):
			if Data.stage_id(region, stage) in s.cleared:
				wood += first_clear_wood(region, stage)
	s.wood = mini(BALANCE_CAP, wood)
	f.repeat_wood_day = 0
	f.repeat_wood_wins = 0
	f.version = 6

static func _migrate_currency(s: Dictionary) -> void:
	_migrate_materials(s)
	var f: Dictionary = s.five_class
	# Preserve old balances, partial production, and actual skill payments in the new units.
	for i in 2:
		var key := "gold" if i == 0 else "wood"
		var scale := 50 if i == 0 else 30
		var fraction := float(f.fraction[i]) * scale
		s[key] = mini(BALANCE_CAP, int(s[key]) * scale + floori(fraction))
		f.fraction[i] = (fraction - floorf(fraction)) / float(book.income.payout[key])
	for member_data: Dictionary in f.members.values():
		for skill in ["tech", "ult"]:
			member_data.spent[skill] = int(member_data.spent[skill]) * 50
	f.version = 5

static func _migrate_materials(s: Dictionary) -> void:
	if int(s.five_class.version) == 1:
		_migrate_roster(s)
	var f: Dictionary = s.five_class
	if int(f.version) >= 4: return
	# Historical conversion for v1–v3 balances; independent of future drop tuning.
	var scale := {"iron":6,"hide":3,"dust":1}
	var cap := preload("res://scripts/models/camp/camp_resources.gd").MAX_SAVED_BALANCE
	for raw: String in RAW:
		var fraction := float(f.get("gather_fraction",{}).get(raw,0.0)) * int(scale[raw])
		s.materials[raw] = mini(cap, int(s.materials.get(raw,0)) * int(scale[raw]) + floori(fraction))
		if int(f.version) == 3: f.gather_fraction[raw] = fposmod(fraction,1.0)
	var previous := int(f.version)
	f.version = 4
	if previous == 3: return
	f.gather = "dust"
	f.gather_fraction = {"iron":0.0,"hide":0.0,"dust":0.0}
	for member_data: Dictionary in f.members.values():
		member_data.spent_dust = {"tech":0,"ult":0}
	for region in 10:
		for stage in range(1, 6):
			if Data.stage_id(region, stage) not in s.cleared: continue
			var drops := stage_materials(region, stage, true)
			for key: String in drops:
				s.materials[key] = mini(cap, int(s.materials.get(key, 0)) + int(drops[key]))

static func _migrate_roster(s: Dictionary) -> void:
	var f: Dictionary=s.five_class
	if int(f.version)!=1: return
	f.version=2
	f.first_used=s.roster.size()>2
	f.merge({"inventory":{},"serial":0,"repeats":0,"claimed":[]})
	for m in s.roster:
		var old: Dictionary=f.members[m.id]
		var d:=development(m.level)
		d.enhance={"weapon":0,"armor":0,"trinket":0}
		for field in ["copies","xp","tech","ult"]: d[field]=int(old[field])
		for skill in ["tech","ult"]:
			var paid: Array=[0,12,36] if skill=="tech" else [0,18,48]
			for i in int(d[skill]): d.spent[skill]+=int(paid[i])
		var key:=job(m.id)
		for slot in ["weapon","armor"]:
			var e:=int(f.gear[key][slot])
			d.enhance[slot]=e
			d.items[slot]=new_item(f,slot,int(old[slot]),clampi(ceili(e/2.0)-1,0,2),key)
		if int(old.trinket)>0: d.items.trinket=new_item(f,"trinket",mini(2,int(old.trinket)-1),0,key)
		f.members[m.id]=d
	f.erase("gear")
	f.erase("direct")
	fill_slots(s)
