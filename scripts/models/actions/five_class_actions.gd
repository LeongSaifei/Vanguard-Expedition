extends RefCounted
## 复核报价，执行职业养成、招募、装备与营地操作。
const CertActions = preload("res://scripts/models/actions/certificate_command.gd")
const Bag = preload("res://scripts/models/workshop/bag_shop.gd")
const Tavern = preload("res://scripts/models/roster/tavern.gd")
const StageDrops = preload("res://scripts/models/expedition/stage_drops.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Reroll = preload("res://scripts/models/roster/aptitude_reroll.gd")
const Stock = preload("res://scripts/models/camp/camp_resources.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const ACTIONS: Array[String] = ["five_team_gear","five_squad_gift","five_scroll","five_certificate","five_drop","five_tavern_refresh","five_tavern_lock","five_hire","five_mark","five_dismiss","five_progression","five_gather","five_exchange","five_cancel_exchange","five_first","five_buy","five_direct","five_refresh","five_study","five_aptitude","five_break","five_guard","five_build","five_decor","five_craft","five_gift","five_upgrade","five_enhance","five_wear","five_remove","five_salvage","five_lock","five_style"]
const RETIRED := ["five_path","five_tech","five_ult","five_refund","five_train","five_untrain"]
const Transactions = preload("res://scripts/models/actions/progression_transactions.gd")
const GEAR := ["five_craft","five_gift","five_upgrade","five_enhance","five_wear","five_remove","five_salvage","five_lock","five_style"]

static func offer(model: RefCounted,action: String,id: String) -> Dictionary:
	return resolve(model,action,id,false)

static func perform(model: RefCounted,action: String,id: String) -> Dictionary:
	return resolve(model,action,id,true)

static func fail(reason: String, code := "unavailable") -> Dictionary:
	return {"ok":false,"reason":reason,"code":"five."+code,"args":[],"cost":0,"wood":0}

static func _parse_decimal(arg: String, max_value: int) -> int:
	if arg.is_empty() or max_value < 0: return -1
	if arg.length() > 1 and arg.begins_with("0"): return -1
	var max_text := str(max_value)
	if arg.length() > max_text.length(): return -1
	for i in arg.length():
		var code := arg.unicode_at(i)
		if code < 48 or code > 57: return -1
	var value := arg.to_int()
	if value < 0 or value > max_value or str(value) != arg: return -1
	return value

static func _aptitude_locks(mask: int) -> Array[String]:
	var locks: Array[String] = []
	if (mask & 1) != 0: locks.append("hp")
	if (mask & 2) != 0: locks.append("atk")
	if (mask & 4) != 0: locks.append("def")
	return locks

static func _aptitude_action(model: RefCounted, f: Dictionary, s: Dictionary, uid: String, parts: PackedStringArray, apply: bool) -> Dictionary:
	if parts.size() != 4: return fail(GameText.five_class("aptitude.error.operation"), "operation")
	var operation := String(parts[1])
	if operation not in ["manual", "promotion", "keep", "accept", "retry"]:
		return fail(GameText.five_class("aptitude.error.operation"), "operation")
	var revision := _parse_decimal(String(parts[2]), Reroll.LIMIT)
	if revision < 0: return fail(GameText.five_class("aptitude.error.operation"), "operation")
	var mask := _parse_decimal(String(parts[3]), 6)
	if mask < 0: return fail(GameText.five_class("aptitude.error.locks"), "locks")
	var locks := _aptitude_locks(mask)
	var quote := Reroll.transact(f, uid, operation, locks, revision) if apply else Reroll.quote(f, uid, operation, locks, revision)
	if not bool(quote.get("ok", false)):
		var err_code := String(quote.get("code", "operation"))
		match err_code:
			"member": return fail(GameText.five_class("aptitude.error.member"), err_code)
			"stale": return fail(GameText.five_class("aptitude.error.stale"), err_code)
			"locks": return fail(GameText.five_class("aptitude.error.locks"), err_code)
			"new_perfect": return fail(GameText.five_class("aptitude.error.new_perfect"), err_code)
			"strict_upgrade": return fail(GameText.five_class("aptitude.error.strict_upgrade"), err_code)
			"no_pending": return fail(GameText.five_class("aptitude.error.no_pending"), err_code)
			"pending_exists": return fail(GameText.five_class("aptitude.error.pending_exists"), err_code)
			"limit": return fail(GameText.five_class("aptitude.error.limit"), err_code)
			"max_quality": return fail(GameText.five_class("aptitude.error.max_quality"), err_code)
			"operation": return fail(GameText.five_class("aptitude.error.operation"), err_code)
			"tickets":
				var failed := fail(GameText.five_class("aptitude.error.tickets"), err_code)
				failed.aptitude = quote
				return failed
			"stones":
				var failed := fail(GameText.five_class("aptitude.error.stones"), err_code)
				failed.aptitude = quote
				return failed
			_:
				return fail(GameText.five_class("aptitude.error.operation"), err_code)
	var result := price(s, 0, 0, false, {})
	result.aptitude = quote
	if apply:
		model.sync_profiles()
		model.notify_changed()
	return result

static func _parse_study_target(arg: String) -> int:
	if arg.is_empty(): return -1
	for i in arg.length():
		var code := arg.unicode_at(i)
		if code < 48 or code > 57: return -1
	var target := arg.to_int()
	if target < 0 or target > 100 or str(target) != arg: return -1
	return target

static func _study_action(model: RefCounted, m: Dictionary, f: Dictionary, s: Dictionary, parts: PackedStringArray, apply: bool) -> Dictionary:
	if parts.size() != 2: return fail(GameText.five_class("action.resolve.25"), "study")
	var target := _parse_study_target(String(parts[1]))
	if target < 0: return fail(GameText.five_class("action.resolve.25"), "study")
	var fire := int(s.camp)
	var quote := Rules.spend_handbooks(m, f, target, fire) if apply else Rules.handbook_quote(m, f, target, fire)
	if not quote.get("ok", false):
		var err_code := String(quote.get("code", "unavailable"))
		match err_code:
			"member": return fail(GameText.five_class("action.resolve.14"), "member")
			"level":
				var cap := int(quote.get("cap", 0))
				if target > cap:
					return fail(GameText.five_class("action.resolve.16") % target, "level")
				return fail(GameText.five_class("nav.cap"), "level")
			"stored": return fail(GameText.five_class("nav.level_bank"), "stored")
			"balance": return fail(GameText.five_class("study.reason.balance"), "balance")
			_: return fail(GameText.five_class("action.resolve.25"), err_code)
	var result := price(s, 0, 0, false, {})
	result.study = quote
	if apply: s.study_credit = mini(int(s.get("study_credit", 0)), int(f.handbooks) * 5)
	if apply:
		model.sync_profiles()
		model.notify_changed()
	return result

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
	var feature := _lesson(action, raw) if model.state.get("camp_hub", {}).has("guide_tasks") else ""
	if not BeginnerGuide.allowed(model.state, feature):
		return fail(GameText.five_class("guide.locked"), "lesson")
	var track := apply and not feature.is_empty()
	if track: model.begin_change_batch()
	var answer := _resolve(model, action, raw, apply)
	if track:
		if answer.ok and _completes(action, raw):
			BeginnerGuide.record(model.state, feature)
			model.notify_changed()
		model.end_change_batch()
	return answer


static func _lesson(action: String, raw: String) -> String:
	match action:
		"five_scroll", "five_drop": return "scroll"
		"five_study": return "level"
		"five_aptitude": return "promote"
		"five_build": return "campfire"
		"five_tavern_refresh", "five_hire", "five_tavern_lock", "five_mark", "five_dismiss", "five_buy", "five_direct", "five_refresh", "five_first": return "recruit"
		"five_enhance", "five_upgrade": return "enhance"
		"five_progression":
			var req: Variant = JSON.parse_string(raw)
			if req is Dictionary:
				match req.get("action"):
					"talents": return "talent"
					"enhance": return "enhance"
					"career": return ""
			return "equip"
	return "equip" if action in GEAR else ""


static func _completes(action: String, raw: String) -> bool:
	match action:
		"five_aptitude": return raw.get_slice("@", 1) == "promotion"
		"five_build": return raw == "fire"
		"five_progression":
			var req: Dictionary = JSON.parse_string(raw)
			return req.action in ["wear", "equip", "enhance"] or (req.action == "talents" and not req.edits.is_empty())
	return action in ["five_wear", "five_enhance", "five_study", "five_hire"]


static func _resolve(model: RefCounted, action: String, raw: String, apply: bool) -> Dictionary:
	if action == "five_team_gear":
		return preload("res://scripts/models/actions/team_gear.gd").resolve(model, raw, apply)
	if action == "five_squad_gift":
		var party_state: Dictionary = model.state
		if not Rules.cleared_stage(party_state, 30) or party_state.get("squad_reward_claimed", false):
			return fail(GameText.five_class("drop.choice_unavailable"))
		if raw not in ["knight", "rogue", "mage", "ranger", "cleric"] or Rules.next_member_id(party_state, raw).is_empty():
			return fail(GameText.five_class("drop.choice_invalid"))
		if apply:
			var new_uid := Rules.add_individual(party_state, raw)
			preload("res://scripts/models/expedition/drop_settlement.gd").grant_level(party_state, new_uid, 30)
			party_state.squad_reward_claimed = true
			model.sync_profiles()
			model.notify_changed()
		return {"ok":true, "reason":GameText.five_class("drop.choice_received"), "cost":0, "wood":0, "code":"five.squad_gift", "args":[]}
	if action == "five_scroll":
		return CertActions.scroll(model, raw, apply)
	if action == "five_certificate":
		return CertActions.resolve(model, raw, apply)
	if action in Tavern.ACTIONS:
		return Tavern.perform(model, action, raw) if apply else Tavern.offer(model, action, raw)
	if action == "five_drop":
		var change := StageDrops.resolve(model, raw, apply)
		if apply and change.ok: model.notify_changed()
		return change
	if action == "five_progression":
		return Transactions.resolve(model, raw, apply)
	if action in RETIRED:
		return fail(GameText.five_class("action.resolve.25"), "retired")
	var s: Dictionary=model.state
	var f: Dictionary=s.five_class
	var parts:=raw.split("@")
	var id:=String(parts[0])
	var arg:=String(parts[1]) if parts.size()>1 else ""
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
			if f.has("progression"):
				f.progression.revision = mini(2000000000, int(f.progression.revision) + 1)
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
			var owned: bool = s.roster.any(func(row: Dictionary) -> bool: return Rules.template_id(String(row.id)) == id)
			if not Rules.book.heroes.has(id): return fail(GameText.five_class("action.resolve.1"),"pool")
			if s.roster.size() >= Rules.MEMBER_LIMIT: return fail(GameText.five_class("market.roster_full"),"roster_full")
			if Rules.next_member_id(s, id).is_empty(): return fail(GameText.five_class("market.identity_limit"),"identity_limit")
			if not owned and not Rules.unlocked(s, id) and not (action == "five_buy" and id in f.shop):
				return fail(GameText.five_class("action.resolve.2") % Rules.gate(id), "stage")
			if action == "five_first" and not Rules.cleared_stage(s, 2):
				return fail(GameText.five_class("action.resolve.2") % 2, "stage")
			if action=="five_first" and (f.first_used or id!=key or s.roster.any(func(row: Dictionary) -> bool: return row.archetype==key)): return fail(GameText.five_class("action.resolve.4"),"first")
			if action=="five_buy" and id not in f.shop: return fail(GameText.five_class("action.resolve.5"),"sold")
			if action=="five_direct" and f.buildings.tavern<2: return fail(GameText.five_class("action.resolve.6"),"tavern")
			gold = int(Rules.book.market.first if action == "five_first" else Rules.book.market.recruit)
			if owned:
				gold = int(Rules.book.market.repeat)
				if action == "five_direct":
					var discount := int(Rules.book.camp_progression.direct_discount_pct[int(f.buildings.tavern)])
					gold = roundi(int(Rules.book.market.direct) * (100 - discount) / 100.0)
			var quote := price(s, gold, wood, false, materials)
			if not apply or not quote.ok: return quote
			var member_id := Rules.add_individual(s, id)
			if member_id.is_empty(): return fail(GameText.five_class("market.identity_limit"), "identity_limit")
			var charged := price(s, gold, wood, true, materials)
			charged.member_id = member_id
			charged.template_id = id
			if action=="five_buy" and id in f.shop: f.shop[f.shop.find(id)]=""
			if action=="five_first": f.first_used=true
			model.sync_profiles()
			model.notify_changed()
			return charged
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
			if m.is_empty() or d.is_empty(): return fail(GameText.five_class("action.resolve.14"),"member")
			if model.member_expedition_locked(id): return fail(GameText.five_class("action.resolve.3"),"busy")
			match action:
				"five_study":
					return _study_action(model, m, f, s, parts, apply)
				"five_aptitude":
					return _aptitude_action(model, f, s, id, parts, apply)
				"five_break":
					index=int(d.breaks)
					if index>=Rules.book.breakthrough.levels.size(): return fail(GameText.five_class("action.resolve.15"),"max")
					if m.level<int(Rules.book.breakthrough.levels[index]): return fail(GameText.five_class("action.resolve.16") % (int(Rules.book.breakthrough.levels[index])),"level")
					var lock := fire_required(s, int(Rules.book.camp_progression.breakthrough_fire[index]))
					if not lock.is_empty(): return lock
					gold = int(Rules.book.breakthrough.gold[index])
					var key := "break_%d" % (index + 1)
					if int(f.drops.stones[key]) < 1:
						return fail(GameText.five_class("material.have_need") % [GameText.stage_drop(key), 0, 1], "stones")
				"five_guard":
					if arg!="" and (not f.members.has(arg) or id==arg): return fail(GameText.five_class("action.resolve.22"))
				_: return fail(GameText.five_class("action.resolve.25"))
	var result:=price(s,gold,wood,apply,materials)
	if action == "five_break": result.stone = "break_%d" % (index + 1)
	if not apply or not result.ok:
		if not apply and result.ok and action == "five_break":
			var sim_m := m.duplicate(true)
			var sim_d := d.duplicate(true)
			sim_d.breaks = int(sim_d.breaks) + 1
			Rules.add_xp(sim_m, sim_d, 0, int(s.camp))
			result.after_level = int(sim_m.level)
		return result
	match action:
		"five_gather": f.gather = id
		"five_exchange":
			if not f.has("exchange_queue"): f.exchange_queue = []
			f.exchange_queue.append([id, arg])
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
			f.drops.stones[result.stone] -= 1
			d.break_gold = int(d.get("break_gold", 0)) + gold
			if not d.has("break_stones"): d.break_stones = {}
			d.break_stones[result.stone] = 1
			d.breaks+=1
			var guide: Dictionary = s.camp_hub.get("guide_tasks", {})
			if not guide.is_empty() and int(d.breaks) > int(guide.get("break_tip", 0)):
				guide.break_tip = int(d.breaks)
				if not guide.skip_all: result.break_tip = int(d.breaks)
			Rules.add_xp(m, d, 0, int(s.camp))
		"five_guard": d.guard=arg
	model.sync_profiles()
	model.notify_changed()
	return result

static func _wallet_amount(f: Dictionary, key: String) -> int:
	var eq: Variant = f.get("equipment", {})
	if eq is Dictionary:
		var wallet: Variant = eq.get("wallet", {})
		if wallet is Dictionary:
			return int(wallet.get(key, 0))
	return 0

static func _refund_fits(s: Dictionary, f: Dictionary, raw: String, amounts: Dictionary) -> bool:
	if amounts.is_empty():
		return false
	var gold_add := int(amounts.get("gold", -1))
	var mat_add := int(amounts.get("material", -1))
	var purple_add := int(amounts.get("purple", -1))
	var gold_mat_add := int(amounts.get("gold_mat", -1))
	if gold_add < 0 or mat_add < 0 or purple_add < 0 or gold_mat_add < 0:
		return false
	var cur_gold := int(s.gold)
	var cur_mat := Stock.material_amount(s, raw)
	var cur_purple := _wallet_amount(f, "purple")
	var cur_gold_mat := _wallet_amount(f, "gold_mat")
	if cur_gold < 0 or cur_mat < 0 or cur_purple < 0 or cur_gold_mat < 0:
		return false
	if gold_add > Rules.BALANCE_CAP - cur_gold or mat_add > Rules.BALANCE_CAP - cur_mat:
		return false
	if purple_add > Rules.BALANCE_CAP - cur_purple or gold_mat_add > Rules.BALANCE_CAP - cur_gold_mat:
		return false
	if (purple_add > 0 or gold_mat_add > 0) and not (f.get("equipment") is Dictionary and f.equipment.get("wallet") is Dictionary):
		return false
	return true

static func gear_action(model: RefCounted,action: String,parts: PackedStringArray,apply: bool) -> Dictionary:
	if action in RETIRED or action == "five_upgrade":
		return fail(GameText.five_class("action.resolve.25"), "retired")
	var s: Dictionary=model.state
	var f: Dictionary=s.five_class
	var expected := 2 if action == "five_remove" else (4 if action in ["five_gift", "five_style"] else 3)
	if parts.size() != expected or parts.has(""):
		return fail(GameText.five_class("action.gear_action.1"))
	var id:=String(parts[0])
	var slot:=String(parts[1])
	if slot not in EquipmentRules.SLOTS or not f.members.has(id): return fail(GameText.five_class("action.gear_action.1"))
	if model.member_expedition_locked(id): return fail(GameText.five_class("action.resolve.3"),"busy")
	var d: Dictionary=f.members[id]
	var uid:=String(parts[2]) if parts.size()>2 else ""
	var equipped:=String(d.items[slot])
	# Craft requests carry a style in the third field, never an inventory ID.
	var item: Dictionary = {} if action in ["five_craft","five_gift"] else f.inventory.get(uid,{})
	if action == "five_salvage" and Transactions.occupied(f).has(uid):
		return fail(GameText.five_class("pending.effect"), "occupied")
	if action == "five_salvage" and f.get("progression", {}).get("pending", {}).has(uid):
		return fail(GameText.five_class("pending.effect"), "pending")
	if action == "five_style" and item.has("series"):
		return fail(GameText.five_class("pending.effect"), "series")
	var q:=int(item.get("q",0))
	var gold:=0
	var wood:=0
	var materials: Dictionary = {}
	var stage:=0
	var style:=0
	var raw: String = EquipmentRules.RAW[slot]
	var recipe: Dictionary = Rules.book.gear_recipe
	if slot == "trinket" and Rules.job(id) == "cleric" and preload("res://scripts/models/expedition/core_switch.gd").enabled():
		var speed := action in ["five_craft","five_gift"] and uid.is_valid_int() and int(uid) == 1
		if action == "five_wear": speed = item.get("style", -1) == 1
		if speed: return fail(GameText.five_class("pending.effect"), "priest_speed")
	var payment := ""
	var quantity := 0
	var refund_quote: Dictionary = {}
	match action:
		"five_craft","five_gift":
			if not uid.is_valid_int(): return fail(GameText.five_class("action.gear_action.2"))
			style=int(uid)
			if style<0 or style>(1 if slot=="weapon" else 2): return fail(GameText.five_class("action.gear_action.2"))
			if Rules.bag_size(f) >= Transactions.Warehouse.CAPACITY: return fail(GameText.five_class("action.gear_action.3"))
			if action=="five_gift":
				if not parts[3].is_valid_int(): return fail(GameText.five_class("action.gear_action.4"))
				stage=int(parts[3])
				q=EquipmentRules.gift_q(stage)
				if q < 0 or stage in f.claimed or not Rules.Data.stage_id(floori((stage-1)/5.0),(stage-1)%5+1) in s.cleared: return fail(GameText.five_class("action.gear_action.4"))
			else:
				q = 0
				var craft_quote := EquipmentRules.craft_cost(slot, q)
				if craft_quote.is_empty(): return fail(GameText.five_class("action.gear_action.1"))
				gold = int(craft_quote.gold)
				materials[raw] = int(craft_quote.material)
		"five_remove":
			if equipped=="": return fail(GameText.five_class("action.gear_action.5"))
			if Rules.bag_size(f) >= Transactions.Warehouse.CAPACITY: return fail(GameText.five_class("action.gear_action.3"))
		"five_enhance":
			if equipped=="": return fail(GameText.five_class("action.gear_action.6"))
			if item.is_empty() or item.slot!=slot or uid!=equipped: return fail(GameText.five_class("action.gear_action.8"))
			var e := int(item.get("enhance", -1))
			if e >= EquipmentRules.MAX_RANK: return fail(GameText.five_class("action.resolve.9"),"max")
			var enh_quote := EquipmentRules.enhance_cost(slot, q, e)
			if enh_quote.is_empty(): return fail(GameText.five_class("action.gear_action.8"))
			gold = int(enh_quote.gold)
			materials[raw] = int(enh_quote.material)
		_:
			if item.is_empty() or item.slot!=slot: return fail(GameText.five_class("action.gear_action.8"))
			var owner:=Rules.owner(f,uid)
			if owner!="" and owner!=id: return fail(GameText.five_class("action.gear_action.9"))
			match action:
				"five_wear":
					if equipped==uid or (slot=="weapon" and item.job!=Rules.job(id)): return fail(GameText.five_class("action.gear_action.10"))
				"five_lock": pass
				"five_salvage":
					if item.get("locked",false): return fail(GameText.five_class("gear.locked"),"locked")
					if owner!="": return fail(GameText.five_class("action.gear_action.11"))
					refund_quote = Rules.gear_refund(item)
					if refund_quote.is_empty():
						return fail(GameText.five_class("action.gear_action.8"))
					if not _refund_fits(s, f, raw, refund_quote):
						return fail(GameText.five_class("gear.refund_overflow"), "refund_overflow")
				"five_style":
					if parts.size() != 4 or uid != equipped or q not in [2, 3] or (q == 3 and int(f.buildings.forge) < 4):
						return fail(GameText.five_class("gear.style_gate"), "forge")
					payment = String(parts[3])
					if payment == "gold":
						gold = int(recipe.style[0])
					else:
						quantity = style_quantity(slot, payment)
						if quantity == 0 or payment in s.get("inventory",{}).get("locked_items",[]) or int(s.get("inventory",{}).get("items",{}).get(payment,0)) < quantity:
							return fail(GameText.five_class("gear.style_stock"), "stock")
				_: return fail(GameText.five_class("action.resolve.25"))
	var full_price := gold
	if action in ["five_craft", "five_enhance"]:
		gold = Rules.forge_gold(f, gold)
	var result:=price(s,gold,wood,apply,materials)
	if action == "five_salvage":
		result.refund = refund_quote.duplicate()
	if not apply or not result.ok: return result
	match action:
		"five_craft","five_gift":
			if action == "five_craft": s.camp_hub.guide_workshop_done = true
			result.uid=Rules.new_item(f,slot,style,q,Rules.job(id))
			var created: Dictionary = f.inventory[result.uid]
			created.enhance = 0
			if full_price > gold: created.forge_saving = full_price - gold
			created.erase("paid_gold")
			created.erase("paid_material")
			if action=="five_gift":
				f.claimed.append(stage)
				created.gift = true
		"five_remove": d.items[slot]=""
		"five_enhance":
			item.enhance = int(item.get("enhance", 0)) + 1
			if full_price > gold: item.forge_saving = int(item.get("forge_saving", 0)) + full_price - gold
		"five_wear": d.items[slot]=uid
		"five_style":
			if quantity > 0 and not Bag.remove_item(s, payment, quantity): return fail(GameText.five_class("gear.style_stock"), "stock")
			item.style = Rules.next_style(slot, int(item.style), Rules.job(id))
		"five_lock": item.locked=not item.get("locked",false)
		"five_salvage":
			s.gold = int(s.gold) + int(refund_quote.gold)
			Stock.add_material(s, raw, int(refund_quote.material))
			if int(refund_quote.purple) > 0 or int(refund_quote.gold_mat) > 0:
				var wallet: Dictionary = f.equipment.wallet
				wallet.purple = int(wallet.purple) + int(refund_quote.purple)
				wallet.gold_mat = int(wallet.gold_mat) + int(refund_quote.gold_mat)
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
