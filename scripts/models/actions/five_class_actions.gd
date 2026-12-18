extends RefCounted
## 复核报价，执行职业养成、招募、装备与营地操作。
const Bag = preload("res://scripts/models/workshop/bag_shop.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Stock = preload("res://scripts/models/camp/camp_resources.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const ACTIONS: Array[String] = ["five_gather","five_exchange","five_cancel_exchange","five_first","five_buy","five_direct","five_refresh","five_tech","five_ult","five_break","five_refund","five_path","five_guard","five_build","five_train","five_untrain","five_decor","five_craft","five_gift","five_upgrade","five_enhance","five_wear","five_remove","five_salvage","five_lock","five_style"]
const GEAR := ["five_craft","five_gift","five_upgrade","five_enhance","five_wear","five_remove","five_salvage","five_lock","five_style"]

static func offer(model: RefCounted,action: String,id: String) -> Dictionary:
	return resolve(model,action,id,false)

static func perform(model: RefCounted,action: String,id: String) -> Dictionary:
	return resolve(model,action,id,true)

static func fail(reason: String, code := "unavailable") -> Dictionary:
	return {"ok":false,"reason":reason,"code":"five."+code,"args":[],"cost":0,"wood":0}

static func fire_required(s: Dictionary, level: int) -> Dictionary:
	if int(s.camp) >= level: return {}
	return fail(GameText.five_class("camp.requires_fire") % CopyFormat.level(level), "fire")

static func price(s: Dictionary, gold: int, wood: int, apply: bool, materials: Dictionary) -> Dictionary:
	var bundle := materials.duplicate()
	if gold > 0: bundle.gold = gold
	if wood > 0: bundle.wood = wood
	var reason := Stock.bundle_shortfall(s, bundle)
	if apply and reason.is_empty():
		s.gold -= gold
		s.wood -= wood
		for key: String in materials:
			Stock.spend_material(s, key, int(materials[key]))
	return {"ok":reason.is_empty(),"reason":reason,"cost":gold,"wood":wood,"materials":materials,
		"code":"" if reason.is_empty() else "five.resources","args":[]}

static func resolve(model: RefCounted,action: String,raw: String,apply: bool) -> Dictionary:
	var s: Dictionary=model.state
	var f: Dictionary=s.five_class
	var parts:=raw.split("@")
	var id:=String(parts[0])
	var arg:=String(parts[1]) if parts.size()>1 else ""
	var choice:=int(arg) if arg.is_valid_int() else -1
	var m: Dictionary=model.member_by_id(id)
	var d: Dictionary=f.members.get(id,{})
	var gold:=0
	var wood:=0
	var materials: Dictionary = {}
	var index:=0
	var now:=int(model.progression_time())
	if action in GEAR:
		var result:=gear_action(model,action,parts,apply)
		if apply and result.ok:
			model.sync_profiles()
			model.notify_changed()
		return result
	match action:
		"five_gather":
			if id not in Rules.RAW: return fail(GameText.five_class("material.invalid"))
			if f.gather == id: return fail(GameText.five_class("material.selected"),"selected")
		"five_cancel_exchange":
			var queue: Array = f.get("exchange_queue", [])
			if queue.is_empty(): return fail(GameText.five_class("material.invalid"))
			var refund := {}
			for pair: Array in queue:
				refund[pair[0]] = int(refund.get(pair[0], 0)) + int(Rules.book.materials.exchange[pair[0]][pair[1]][0])
			for key: String in refund:
				if Stock.material_amount(s, key) + int(refund[key]) > Rules.BALANCE_CAP:
					return fail(GameText.five_class("material.blocked"))
			if apply:
				for key: String in refund: Stock.add_material(s, key, refund[key])
				queue.clear()
				f.exchange_progress = 0.0
				model.notify_changed()
			return price(s, 0, 0, false, {})
		"five_exchange":
			for pair in f.get("exchange_queue", []):
				if pair != [id, arg]: return fail(GameText.five_class("material.busy"), "busy")
			if id not in Rules.RAW or arg not in Rules.RAW or arg == id: return fail(GameText.five_class("material.invalid"))
			if f.get("exchange_queue", []).size() >= Rules.QUEUE_LIMIT:
				return fail(GameText.five_class("material.full"), "full")
			materials[id] = int(Rules.book.materials.exchange[id][arg][0])
		"five_first","five_buy","five_direct":
			var key:=Rules.job(id)
			if not Rules.book.heroes.has(id) or (d.is_empty() and s.roster.size() >= Rules.MEMBER_LIMIT) or int(d.get("copies",0))>=9: return fail(GameText.five_class("action.resolve.1"),"pool")
			if not Rules.unlocked(s, id) and not (action == "five_buy" and id in f.shop):
				return fail(GameText.five_class("action.resolve.2") % Rules.gate(id), "stage")
			if action == "five_first" and not Rules.cleared_stage(s, 2):
				return fail(GameText.five_class("action.resolve.2") % 2, "stage")
			var count := int(d.get("copies", 0))
			if count in [2, 8]:
				var required := int(Rules.book.market.stars[0 if count == 2 else 1])
				if int(m.level) < required: return fail(GameText.five_class("action.resolve.16") % required, "level")
			if not d.is_empty() and model.member_expedition_locked(id): return fail(GameText.five_class("action.resolve.3"),"busy")
			if action=="five_first" and (f.first_used or id!=key or s.roster.any(func(row):return row.archetype==key)): return fail(GameText.five_class("action.resolve.4"),"first")
			if action=="five_buy" and id not in f.shop: return fail(GameText.five_class("action.resolve.5"),"sold")
			if action=="five_direct" and f.buildings.tavern<2: return fail(GameText.five_class("action.resolve.6"),"tavern")
			gold = int(Rules.book.market.first if action == "five_first" else Rules.book.market.recruit)
			if count > 0:
				gold = int(Rules.book.market.repeat)
				if action == "five_direct":
					var discount := int(Rules.book.camp_progression.direct_discount_pct[int(f.buildings.tavern)])
					gold = roundi(int(Rules.book.market.direct) * (100 - discount) / 100.0)
		"five_refresh":
			if Rules.candidates(s).is_empty(): return fail(GameText.five_class("action.resolve.7"),"pool")
			var used := 0 if now >= int(f.refresh_at) else int(f.get("refresh_used", 1))
			gold = 0 if used < int(Rules.book.camp_progression.free_refreshes[int(f.buildings.tavern)]) else int(Rules.book.market.refresh)
		"five_build":
			if not Rules.book.buildings.has(id) or not f.buildings.has(id): return fail(GameText.five_class("action.resolve.8"))
			index=int(f.buildings[id])
			if index >= Rules.building_max(id): return fail(GameText.five_class("action.resolve.9"), "max")
			var progression: Dictionary = Rules.book.camp_progression
			if id == "fire":
				var required := int(progression.clear_stage[index])
				if not Rules.cleared_stage(s, required):
					return fail(GameText.five_class("camp.fire_stage") % [required, CopyFormat.level(index + 1)], "stage")
			else:
				var lock := fire_required(s, int(progression.facility_fire[id][index]))
				if not lock.is_empty(): return lock
			wood = int(Rules.book.buildings[id][index + 1])
		"five_decor":
			if id not in ["color","chime","festival"]: return fail("Invalid option","option")
			if id=="festival":
				if not Rules.all_built(f): return fail(GameText.five_class("camp.finish"),"stage")
				if now<f.get("festival_until",0): return fail(GameText.five_class("camp.festival_active"),"active")
				gold = int(Rules.book.market.festival.gold)
				wood = int(Rules.book.market.festival.wood)
			elif not f.get("decor",{}).has(id):
				gold = int(Rules.book.market[id].get("gold", 0))
				wood = int(Rules.book.market[id].get("wood", 0))
		_:
			if m.is_empty(): return fail(GameText.five_class("action.resolve.14"),"member")
			if model.member_expedition_locked(id): return fail(GameText.five_class("action.resolve.3"),"busy")
			match action:
				"five_break":
					index=int(d.breaks)
					if index>=Rules.book.breakthrough.levels.size(): return fail(GameText.five_class("action.resolve.15"),"max")
					if m.level<int(Rules.book.breakthrough.levels[index]): return fail(GameText.five_class("action.resolve.16") % (int(Rules.book.breakthrough.levels[index])),"level")
					var lock := fire_required(s, int(Rules.book.camp_progression.breakthrough_fire[index]))
					if not lock.is_empty(): return lock
					gold = int(Rules.book.breakthrough.gold[index])
					materials.metals = int(Rules.book.breakthrough.metals[index])
				"five_tech","five_ult":

					var skill:=action.trim_prefix("five_")
					index=int(d[skill])
					if index>=5: return fail(GameText.five_class("action.resolve.17"),"max")
					var rule: Dictionary=Rules.book.skill[skill]
					if m.level<rule.levels[index]: return fail(GameText.five_class("action.resolve.16") % int(rule.levels[index]),"level")
					if index == 4:
						var lock := fire_required(s, int(Rules.book.camp_progression.fifth_skill_fire))
						if not lock.is_empty(): return lock
					gold = int(rule.gold[index])
					if rule.dust[index] > 0: materials.dust = int(rule.dust[index])
				"five_refund":
					if arg not in ["tech","ult"] or d[arg]<=1: return fail(GameText.five_class("action.resolve.18"),"rank")
				"five_path":
					if parts.size()!=3 or choice not in [0,1] or parts[2] not in ["1","2"]: return fail(GameText.five_class("action.resolve.19"))
					if m.level<Rules.book.talent_levels[choice] or (choice==1 and d.paths[0]==0): return fail(GameText.five_class("action.resolve.20"),"level")
					if d.paths[choice]==int(parts[2]): return fail(GameText.five_class("action.resolve.21"),"selected")
					if int(d.paths[choice]) == 0:
						materials.metals = 1
				"five_guard":
					if arg!="" and (not f.members.has(arg) or id==arg): return fail(GameText.five_class("action.resolve.22"))
				"five_train":
					if choice not in [0,1] or id in s.party or id in s.party_b or f.training.has(id) or f.training.size()>=int(Rules.book.camp_progression.training_slots[int(f.buildings.training)]): return fail(GameText.five_class("action.resolve.23"))
					if int(f.buildings.training) >= 3 and choice == 0 and f.training.values().count(0) >= int(Rules.book.camp_progression.training_slots[int(f.buildings.training)]) - 1:
						return fail(GameText.five_class("camp.reserve_b"), "training")
				"five_untrain":
					if not f.training.has(id): return fail(GameText.five_class("action.resolve.24"))
				_: return fail(GameText.five_class("action.resolve.25"))
	var result:=price(s,gold,wood,apply,materials)
	if not apply or not result.ok: return result
	match action:
		"five_gather": f.gather = id
		"five_exchange":
			if not f.has("exchange_queue"): f.exchange_queue = []
			f.exchange_queue.append([id, arg])
		"five_first","five_buy","five_direct":
			if d.is_empty():
				var level := Rules.recruit_level(s.roster)
				var recruit := Rules.member(id, 1)
				s.roster.append(recruit)
				f.members[id] = Rules.development(1)
				Rules.add_xp(recruit, f.members[id], Rules.total_xp(level), int(s.camp))
				s.codex.humans[s.slots[id].visual]={"recruited":true}
			else: d.copies+=1
			if id in f.shop and (action=="five_buy" or f.members[id].copies==9): f.shop[f.shop.find(id)]=""
			if action=="five_first": f.first_used=true
		"five_refresh":
			Rules.roll_shop(s)
			if gold == 0:
				f.refresh_used = 1 if now >= int(f.refresh_at) else int(f.get("refresh_used", 1)) + 1
				f.refresh_at = (floori(now/86400.0)+1)*86400
		"five_build":
			f.buildings[id]+=1
			if id == "fire":
				s.camp = f.buildings.fire
				for member: Dictionary in s.roster:
					if not model.member_expedition_locked(member.id):
						Rules.add_xp(member, f.members[member.id], 0, int(s.camp))
		"five_decor":
			if id=="festival": f.festival_until=now+604800
			else:
				if not f.has("decor"): f.decor={}
				f.decor[id]=not f.decor.get(id,false)
		"five_break":
			d.breaks+=1
			Rules.add_xp(m, d, 0, int(s.camp))
		"five_tech","five_ult":
			var skill:=action.trim_prefix("five_")
			d[skill]+=1
			d.spent[skill]+=gold
			d.spent_dust[skill] += int(materials.get("dust",0))
		"five_refund":
			s.gold = mini(Rules.BALANCE_CAP, int(s.gold) + floori(int(d.spent[arg]) * 0.8))
			d[arg]=1
			d.spent[arg]=0
			Stock.add_material(s, "dust", int(d.spent_dust[arg]))
			d.spent_dust[arg] = 0
		"five_path": d.paths[choice]=int(parts[2])
		"five_guard": d.guard=arg
		"five_train": f.training[id]=choice
		"five_untrain": f.training.erase(id)
	model.sync_profiles()
	model.notify_changed()
	return result

static func gear_action(model: RefCounted,action: String,parts: PackedStringArray,apply: bool) -> Dictionary:
	var s: Dictionary=model.state
	var f: Dictionary=s.five_class
	if parts.size()<2: return fail(GameText.five_class("action.gear_action.1"))
	var id:=String(parts[0])
	var slot:=String(parts[1])
	if slot not in Rules.SLOTS or not f.members.has(id): return fail(GameText.five_class("action.gear_action.1"))
	if model.member_expedition_locked(id): return fail(GameText.five_class("action.resolve.3"),"busy")
	var d: Dictionary=f.members[id]
	var uid:=String(parts[2]) if parts.size()>2 else ""
	var equipped:=String(d.items[slot])
	# Craft requests carry a style in the third field, never an inventory ID.
	var item: Dictionary = {} if action in ["five_craft","five_gift"] else f.inventory.get(uid,{})
	var q:=int(item.get("q",0))
	var gold:=0
	var wood:=0
	var materials: Dictionary = {}
	var stage:=0
	var style:=0
	var raw: String = Rules.book.materials.slots[slot]
	var factor := int(Rules.book.materials.recipe_factor[raw])
	var recipe: Dictionary = Rules.book.gear_recipe
	var level := int(model.member_by_id(id).level)
	if slot == "trinket" and Rules.job(id) == "cleric" and preload("res://scripts/models/expedition/core_switch.gd").enabled():
		var speed := action in ["five_craft","five_gift"] and uid.is_valid_int() and int(uid) == 1
		if action == "five_wear": speed = item.get("style", -1) == 1
		if speed: return fail(GameText.five_class("pending.effect"), "priest_speed")
	var payment := ""
	var quantity := 0
	match action:
		"five_craft","five_gift":
			if not uid.is_valid_int(): return fail(GameText.five_class("action.gear_action.2"))
			style=int(uid)
			if style<0 or style>(1 if slot=="weapon" else 2): return fail(GameText.five_class("action.gear_action.2"))
			if Rules.bag_size(f)>=60: return fail(GameText.five_class("action.gear_action.3"))
			if action=="five_gift":
				stage=int(parts[3]) if parts.size()==4 else 0
				if stage not in [5,15,25,35,45] or stage in f.claimed or not Rules.Data.stage_id(floori((stage-1)/5.0),(stage-1)%5+1) in s.cleared: return fail(GameText.five_class("action.gear_action.4"))
				q=0 if stage<=15 else (1 if stage<=35 else 2)
			else:
				gold = int(recipe.gold[0])
				materials[raw] = int(recipe.material[0]) * factor
		"five_remove":
			if equipped=="": return fail(GameText.five_class("action.gear_action.5"))
			if Rules.bag_size(f)>=60: return fail(GameText.five_class("action.gear_action.3"))
		"five_enhance":
			if equipped=="": return fail(GameText.five_class("action.gear_action.6"))
			var e:=int(d.enhance[slot])
			if e>=2+2*int(f.inventory[equipped].q): return fail(GameText.five_class("action.gear_action.7"),"quality")
			var gate := int(Rules.book.enhance.levels[e])
			if level < gate: return fail(GameText.five_class("action.resolve.16") % gate, "level")
			if e == 5 and f.buildings.forge < 5: return fail(GameText.five_class("gear.forge_v"), "forge")
			gold=Rules.forge_gold(f,int(Rules.book.enhance.gold[e]))
			materials[raw] = int(Rules.book.enhance.material[e]) * factor
		_:
			if item.is_empty() or item.slot!=slot: return fail(GameText.five_class("action.gear_action.8"))
			var owner:=Rules.owner(f,uid)
			if owner!="" and owner!=id: return fail(GameText.five_class("action.gear_action.9"))
			match action:
				"five_wear":
					if equipped==uid or (slot=="weapon" and item.job!=Rules.job(id)): return fail(GameText.five_class("action.gear_action.10"))
				"five_lock": pass
				"five_salvage":
					if item.get("gift",false): return fail(GameText.five_class("gear.gift"),"gift")
					if item.get("locked",false): return fail(GameText.five_class("gear.locked"),"locked")
					if owner!="": return fail(GameText.five_class("action.gear_action.11"))
				"five_style":
					if parts.size() != 4 or uid != equipped or q == 0 or (q == 2 and f.buildings.forge < 4):
						return fail(GameText.five_class("gear.style_gate"), "forge")
					payment = String(parts[3])
					if payment == "gold":
						gold = int(recipe.style[0])
					else:
						quantity = style_quantity(slot, payment)
						if quantity == 0 or payment in s.get("inventory",{}).get("locked_items",[]) or int(s.get("inventory",{}).get("items",{}).get(payment,0)) < quantity:
							return fail(GameText.five_class("gear.style_stock"), "stock")
				"five_upgrade":
					if q>=2 or f.buildings.forge<q+2: return fail(GameText.five_class("action.gear_action.12"))
					if uid != equipped or int(d.enhance[slot]) < 2+2*q:
						return fail(GameText.five_class("gear.required") % (2+2*q), "enhance")
					if level < recipe.levels[q+1]: return fail(GameText.five_class("action.resolve.16") % int(recipe.levels[q+1]), "level")
					gold = Rules.forge_gold(f,int(recipe.gold[q+1]))
					materials[raw] = int(recipe.material[q+1]) * factor
				_: return fail(GameText.five_class("action.resolve.25"))
	var result:=price(s,gold,wood,apply,materials)
	if not apply or not result.ok: return result
	match action:
		"five_craft","five_gift":
			result.uid=Rules.new_item(f,slot,style,q,Rules.job(id))
			if action=="five_gift":
				f.claimed.append(stage)
				f.inventory[result.uid].gift = true
		"five_remove": d.items[slot]=""
		"five_enhance": d.enhance[slot]+=1
		"five_wear": d.items[slot]=uid
		"five_style":
			if quantity > 0 and not Bag.remove_item(s, payment, quantity): return fail(GameText.five_class("gear.style_stock"), "stock")
			item.style = Rules.next_style(slot, int(item.style), Rules.job(id))
		"five_upgrade": item.q+=1
		"five_lock": item.locked=not item.get("locked",false)
		"five_salvage":
			Stock.add_material(s, raw, Rules.salvage(item))
			f.inventory.erase(uid)
	return result

static func style_quantity(slot: String, payment: String) -> int:
	var recipe: Dictionary = Rules.book.gear_recipe
	for i in recipe.regions.size():
		if i % Rules.SLOTS.size() != Rules.SLOTS.find(slot): continue
		var ids: Array = recipe.regions[i]
		if payment == ids[0]: return int(recipe.style[1])
		if payment == ids[1]: return int(recipe.style[2])
	return 0
