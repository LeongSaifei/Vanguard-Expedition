extends RefCounted
## 在固定战斗时钟内结算角色命中、技能、护盾及控制。
const CATALOG = preload("res://data/five_class.json")
const CombatMath = preload("res://scripts/battle_core/progression/combat_math.gd")
const Rogue = preload("res://scripts/battle_core/progression/rogue_talents.gd")
const NO_GEAR := {}
const SECONDARY := ["extra", "dot", "share", "ult_follow", "basic_splash", "splash", "ult_splash"]
const HZ := 60
var units := {}
var actors := {}
var profiles := {}
var shields := {}
var effects := {}
var delayed := []
var hits := []
var now := 0
var terrain: RefCounted
var bosses := {}
var progression := false
var _gear_by_unit := {}
var external_clock := false
var report_support: Callable

func base_handler(p: Dictionary) -> String:
	return p.get("base_handler", p.id)


func bind_wave(bodies: Dictionary, party_profiles: Dictionary) -> void:
	var old:=units
	units=bodies
	profiles=party_profiles
	_gear_by_unit.clear()
	if progression:
		for id in profiles:
			_gear_by_unit[id] = profiles[id].get("gear_effects", NO_GEAR)
	effects.clear()
	shields.clear()
	delayed.clear()
	for id in units:
		var u: Dictionary=units[id]
		u.base_speed=u.move_speed
		u.base_interval=u.interval_ticks
		if not profiles.has(id): continue
		if old.has(id):
			u.hp=minf(u.max_hp,old[id].hp)
			u.dead=u.hp<=0
		var p:Dictionary=profiles[id]
		if p.has("talent_effects") and p.job == "rogue":
			u.rogue_mods = Rogue.compile_slots(p.talent_effects)
		if not actors.has(id):
			var early:=1.5 if p.job in ["mage","cleric"] and p.paths[0]==2 else 0.0
			actors[id]={"energy":float(CATALOG.data.roles[p.job].energy[0])+(p.ti if p.trinket==0 else 0),"skill_at":roundi((CATALOG.data.heroes[base_handler(p)].cd/2.0-early)*HZ),"full_at":-1,"reserve":0.0,"swings":0,"hits":0}
		if p.has("branch_passive") and not p.ult:
			actors[id].energy = 0.0
		actors[id].merge({"target":"","streak":0,"combo":0,"bonus":false},true)
		u.next_release_tick=u.interval_ticks
		if now==0 and p.job=="knight" and p.paths[0]==2:
			var other:=allies(u).filter(func(f):return f.id!=id)
			other.sort_custom(func(a,b):return a.max_hp<b.max_hp)
			if not other.is_empty(): shield(u,other[0],0.05*u.max_hp,5,"talent")

func ratio(u: Dictionary) -> float: return float(u.hp)/float(u.max_hp)
func dist(u: Dictionary,v: Dictionary) -> float: return u.position.distance_to(v.position)
func passive(u: Dictionary) -> bool:
	if not profiles.has(u.id): return false
	var p: Dictionary = profiles[u.id]
	if p.has("branch_passive"): return p.branch_passive
	return p.level >= CATALOG.data.income.time.passive

func near(u: Dictionary, friendly: bool, radius := INF) -> Array:
	var found: Array=[]
	for v in units.values():
		if v.hp>0 and not v.get("untargetable",false) and (u.team==v.team)==friendly and dist(u,v)<=radius: found.append(v)
	found.sort_custom(func(a,b):return dist(u,a)<dist(u,b) if not is_equal_approx(dist(u,a),dist(u,b)) else String(a.id)<String(b.id))
	return found

func allies(u: Dictionary) -> Array:
	var found:=near(u,true)
	found.sort_custom(func(a,b):return ratio(a)<ratio(b) if not is_equal_approx(ratio(a),ratio(b)) else (dist(u,a)<dist(u,b) if not is_equal_approx(dist(u,a),dist(u,b)) else String(a.id)<String(b.id)))
	return found

func neighbors(v: Dictionary,n: int) -> Array:
	return near(v,true,2.0).filter(func(e):return e.id!=v.id).slice(0,n)

func reach(u: Dictionary) -> Array:
	return near(u,false,float(u.range)+0.30)

func guard(u: Dictionary) -> Dictionary:
	for f in near(u,true):
		var target: Dictionary = profiles.get(f.id, {})
		if f.id != u.id and not target.is_empty() and target.get("member_id", target.id) == profiles[u.id].guard: return f
	if profiles[u.id].id in ["s8","cleric4"]:
		var friends := allies(u).filter(func(f): return f.id != u.id)
		for friend: Dictionary in friends:
			for enemy: Dictionary in units.values():
				if enemy.hp > 0 and enemy.team != u.team and enemy.target_id == friend.id: return friend
		if not friends.is_empty(): return friends[0]
	for f in near(u,true):
		if f.id!=u.id: return f
	return u

func tag(v: Dictionary,key: String,seconds: float,value: Variant=true) -> void:
	if not effects.has(v.id): effects[v.id]={}
	effects[v.id][key]={"end":now+roundi(seconds*HZ),"value":value}

func get_tag(v: Dictionary,key: String,fallback: Variant=null) -> Variant:
	var t:Dictionary=effects.get(v.id,{}).get(key,{})
	return t.value if t.get("end",0)>now else fallback

func clear_tag(v: Dictionary,key: String) -> void:
	if effects.has(v.id): effects[v.id].erase(key)

func control(v: Dictionary,key: String,t: float,value: Variant=true) -> void:
	if bosses.has(v.id):
		if key=="taunt": return
		t*=0.5
	if get_tag(v,"immune",false) and key in ["stun","taunt"]:
		clear_tag(v,"immune")
		return
	tag(v,key,t,value)
	if key in ["stun","silence"]:
		delayed=delayed.filter(func(ev):return not (ev.u==v.id and ev.kind in ["snipe","heavy"]))
		if key=="stun": v.phase="cooldown"

func constrained(u: Dictionary) -> bool: return get_tag(u,"stun",false)

func shield_total(v: Dictionary) -> float:
	var amount:=0.0
	for s in shields.get(v.id,[]): amount+=float(s.amount)
	return amount

func shield(u: Dictionary,v: Dictionary,amount: float,t: float,kind: String) -> void:
	if v.hp<=0: return
	var p: Dictionary=profiles.get(u.id,{})
	if p.get("id","")=="knight5" and passive(u) and ratio(v)<0.5: amount+=0.02*u.max_hp
	amount = amplify(u, v, amount, "skill", "shield") * aid_mult(u,v)
	if not shields.has(v.id): shields[v.id]=[]
	var key:=String(u.id)+kind
	for s in shields[v.id].duplicate():
		if s.key==key:
			amount=maxf(amount,s.amount)
			shields[v.id].erase(s)
	amount=minf(amount,maxf(0,0.35*v.max_hp-shield_total(v)))
	if amount>0: shields[v.id].append({"key":key,"amount":amount,"until":now+roundi(t*HZ),"u":u.id,"kind":kind})
	shields[v.id].sort_custom(func(a,b):return a.until<b.until)

func amplify(u: Dictionary, v: Dictionary, amount: float, channel: String, effect: String,
		amplified := false) -> float:
	if not progression:
		return amount
	return CombatMath.amount(amount, _gear_by_unit.get(u.id, NO_GEAR), _gear_by_unit.get(v.id, NO_GEAR),
		channel, effect, amplified)


func aid_mult(u: Dictionary,v: Dictionary) -> float:
	var p:Dictionary=profiles.get(u.id,{})
	var out:=1.0+float(p.get("ti",0))/100.0 if p.get("trinket",-1)==2 else 1.0
	return out*(1.1 if u.id!=v.id and profiles.get(v.id,{}).get("armor",-1)==2 else 1.0)

func heal(u: Dictionary,v: Dictionary,amount: float,store := false, channel := "skill", amplified := false) -> float:
	if v.hp<=0: return 0
	amount = amplify(u, v, amount, channel, "heal", amplified) * aid_mult(u,v)
	var actual:=minf(amount,v.max_hp-v.hp)
	v.hp+=actual
	if store and passive(u) and profiles[u.id].id=="cleric":
		actors[u.id].reserve=minf(u.damage*0.8,actors[u.id].reserve+(amount-actual)*0.5)
	return actual

func strip(v: Dictionary,amount: float) -> float:
	for s in shields.get(v.id,[]).duplicate():
		var spent:=minf(amount,s.amount)
		if spent > 0 and report_support.is_valid(): report_support.call("absorb", s.u, v.id, "shield", spent)
		s.amount-=spent
		amount-=spent
		if s.amount<=0:
			shields[v.id].erase(s)
			var caster:Dictionary=units[s.u]
			if passive(caster) and caster.hp>0 and s.kind=="tech":
				if profiles[s.u].id=="cleric4": heal(caster,v,caster.damage*0.35)
				if profiles[s.u].id=="knight" and cooldown(caster,"shield_heal",7): heal(caster,caster,caster.max_hp*0.03)
		if amount<=0: break
	return amount

func cooldown(u: Dictionary,key: String,t: float) -> bool:
	if actors[u.id].get(key,0)>now: return false
	actors[u.id][key]=now+roundi(t*HZ)
	return true

func rate(u: Dictionary,slot: String,index := 0) -> float:
	var p:Dictionary=profiles[u.id]
	var key := base_handler(p) if slot == "tech" else str(p.id)
	var ends:Array=CATALOG.data.heroes[key].rates[slot][index]
	return lerpf(float(ends[0]),float(ends[1]),(int(p[slot])-1)/4.0)

func strike(u: Dictionary,v: Dictionary,pct: float,kind := "extra") -> void:
	if v.is_empty() or v.hp<=0: return
	hits.append({"source_id":u.id,"target_id":v.id,"amount":u.damage*pct/100.0,"position":v.position,"kind":kind})

func later(u: Dictionary,v: Dictionary,t: float,kind: String,amount: float,extra := "") -> void:
	delayed.append({"u":u.id,"v":v.id,"at":now+roundi(t*HZ),"kind":kind,"amount":amount,"extra":extra})

func targets(u: Dictionary, options: Array) -> Dictionary:
	if options.is_empty(): return {}
	var forced:=String(get_tag(u,"taunt",get_tag(u,"lock","")))
	for v in options:
		if v.id==forced: return v
	var key := base_handler(profiles[u.id]) if profiles.has(u.id) else ""
	match key:
		"s11": return options.back()
		"ranger4": options.sort_custom(func(a,b):return shield_total(a)>shield_total(b))
		"ranger5": options.sort_custom(func(a,b):return a.hp<b.hp)
	return options[0]

func preferred(u: Dictionary, fallback: String) -> String:
	var forced:=String(get_tag(u,"taunt",get_tag(u,"lock","")))
	if units.has(forced) and units[forced].hp>0: return forced
	if not profiles.has(u.id) or base_handler(profiles[u.id]) not in ["s11","ranger4","ranger5"]: return fallback
	var e:=targets(u,reach(u))
	return e.get("id",fallback)

func threatened(v: Dictionary) -> bool:
	for enemy in units.values():
		if enemy.hp>0 and enemy.team!=v.team and enemy.target_id==v.id and enemy.phase=="windup" and (bosses.has(enemy.id) or enemy.damage>=v.max_hp*0.15): return true
	for ev in delayed:
		if ev.v==v.id and ev.kind in ["heavy","snipe"] and ev.extra=="ult": return true
	return false

func cleanse(u: Dictionary,v: Dictionary) -> void:
	for key in ["stun","taunt","silence","breach","slow","chill"]:
		if get_tag(v,key)!=null:
			clear_tag(v,key)
			if key in ["stun","taunt"] and passive(u) and cooldown(u,"immunity_"+String(v.id),10): tag(v,"immune",2)
			return
	for ev in delayed:
		if ev.kind=="burn" and ev.v==v.id:
			var source:String=ev.u
			delayed=delayed.filter(func(e):return not(e.kind=="burn" and e.v==v.id and e.u==source))
			return

func afflicted(v: Dictionary) -> bool:
	for key in ["stun","taunt","silence","breach","slow","chill"]:
		if get_tag(v,key)!=null: return true
	return delayed.any(func(ev):return ev.kind=="burn" and ev.v==v.id)

func reposition(u: Dictionary,towards: Vector2) -> bool:
	if u.fixed or (terrain!=null and (not terrain.position_clear(towards) or terrain.is_fixed(towards))): return false
	for other in units.values():
		if other.id!=u.id and other.hp>0 and towards.distance_to(other.position)<0.6: return false
	u.position=towards
	return true

func before_skills() -> void:
	now+=1
	for id in shields: shields[id]=shields[id].filter(func(s):return s.until>now)
	for u in units.values():
		if u.hp<=0: continue
		var speed: float = u.base_speed
		if external_clock and not u.effects.is_empty(): speed = u.get("effect_speed", speed)
		u.move_speed=speed*(1.0-float(get_tag(u,"chill",0.0)))
		u.interval_ticks=roundi(u.base_interval/clampf(1.0+float(get_tag(u,"haste",0.0))-float(get_tag(u,"slow",0.0)),0.65,1.40))
	for ev in delayed.duplicate():
		if ev.at>now or ev not in delayed: continue
		delayed.erase(ev)
		var u:Dictionary=units[ev.u]
		var v:Dictionary=units[ev.v]
		if ev.kind in ["arrow_ult","snipe","heavy","stance"] and (u.hp<=0 or constrained(u)): continue
		if v.hp<=0:
			var opts:=reach(u)
			if ev.kind=="snipe" and not opts.is_empty(): v=opts.back()
			elif ev.kind=="arrow_ult" and not opts.is_empty():
				opts.sort_custom(func(a,b):return a.hp<b.hp)
				v=opts[0]
			else: continue
		match ev.kind:
			"heal","hot":
				if heal(u,v,ev.amount)>0 and ev.kind=="hot" and passive(u): heal(u,v,0.25*u.damage)
			"bleed": strike(u,v,ev.amount,"dot")
			"burn": strike(u,v,ev.amount+(25 if ev.extra=="last" and passive(u) else 0),"dot")
			"snipe": strike(u,v,ev.amount*(1.1 if passive(u) and dist(u,v)>=4 else 1.0),ev.extra)
			"heavy":
				strike(u,v,ev.amount,"ult")
				control(v,"stun",1)
			"stance":
				if actors[u.id].get("pending_block",false):
					actors[u.id].pending_block=false
					strike(u,v,ev.amount,"tech")
			"arrow_ult":
				var same:bool=actors[u.id].get("arrow_target","")==v.id
				strike(u,v,ev.amount+(55 if same and ev.extra=="last" and passive(u) else 0),"ult_follow")
				if not same: actors[u.id].arrow_target=""
			"thaw": tag(v,"chill",2,0.35)

func tick_skills() -> void:
	for id in profiles:
		var u:Dictionary=units[id]
		if u.hp<=0: continue
		var p:Dictionary=profiles[id]
		var a:Dictionary=actors[id]
		if not external_clock and (p.ult or not p.has("branch_passive")): a.energy=minf(100,a.energy+2.0/HZ)
		if not p.tech or a.skill_at>now or constrained(u) or get_tag(u,"silence",false): continue
		var opts:=reach(u)
		var v:=targets(u,opts)
		if base_handler(p)=="rogue4":
			var leaps:=near(u,false,3)
			if not leaps.is_empty(): v=leaps.back()
		if v.is_empty() and not (external_clock and p.job=="cleric") and base_handler(p) not in ["knight","s8","knight4","knight5","cleric","s10","cleric3","cleric4"]: continue
		var friends:=allies(u)
		a.skill_at=now+int(CATALOG.data.heroes[base_handler(p)].cd)*HZ
		cast_tech(u,v,friends)
		if p.weapon==0 and p.job=="knight": shield(u,u,0.03*u.max_hp,3,"weapon")


func tick_ults() -> void:
	for id in profiles:
		var u:Dictionary=units[id]
		var p:Dictionary=profiles[id]
		var a:Dictionary=actors[id]
		if u.hp<=0 or not p.ult or a.energy<99.99999 or constrained(u) or get_tag(u,"silence",false): continue
		if a.full_at<0: a.full_at=now
		var opts:=reach(u)
		var friends:=allies(u)
		var v:=targets(u,opts)
		var defensive:bool=p.job in ["knight","cleric"]
		if v.is_empty() and (not defensive or (p.id=="cleric5" and not external_clock) or p.id=="knight3"): continue
		var ready:=true
		var low:Dictionary=friends[0]
		match p.id:
			"rogue": ready=get_tag(v,"breach",0)>0
			"s7","s9","ranger3": ready=not neighbors(v,1).is_empty()
			"rogue3": ready=ratio(u)<=0.5
			"rogue5": ready=threatened(u)
			"knight": ready=ratio(u)<=0.65 or near(u,false).filter(func(e):return e.target_id==id).size()>=2
			"s8": ready=ratio(guard(u))<=(0.50 if guard(u)==u else 0.65) or threatened(guard(u))
			"knight3": ready=near(u,false,2).size()>=2 or (ratio(u)<=0.6 and not near(u,false,2).is_empty())
			"knight4": ready=near(u,false).any(func(e):return e.target_id==id)
			"knight5": ready=ratio(low)<=0.45 or (friends.size()>1 and ratio(friends[1])<=0.8)
			"mage":
				opts.sort_custom(func(x,y):return int(get_tag(x,"mark"+id,0))>int(get_tag(y,"mark"+id,0)))
				v=opts[0]
				ready=get_tag(v,"mark"+id,0)==3
			"mage4": ready=burning(u,v)
			"mage5": ready=not opts.any(func(e):return actors.has(e.id)) or opts.any(func(e):return actors.get(e.id,{}).get("energy",0)>=75)
			"cleric": ready=ratio(low)<=0.55
			"s10": ready=ratio(low)<=0.4 or (friends.size()>1 and ratio(friends[1])<=0.75)
			"cleric3": ready=ratio(low)<=0.5 or friends.any(func(f):return constrained(f) or get_tag(f,"taunt")!=null)
			"cleric4": ready=ratio(low)<=0.55 or friends.any(func(f):return threatened(f))
			"cleric5": ready=ratio(low)<=0.7
			"ranger": ready=a.combo==3 or ratio(v)<=0.35
			"s11": ready=dist(u,v)>=4
			"ranger4": ready=shield_total(v)>0
			"ranger5": ready=ratio(v)<=0.35
		if not ready and (defensive or now-a.full_at<3*HZ): continue
		a.energy=0.0
		a.full_at=-1
		var start_hit:=hits.size()
		cast_ult(u,v,friends,opts)
		if p.job=="mage" and p.paths[1]==2:
			var targets_hit:Dictionary={}
			for entry in hits.slice(start_hit):
				if entry.kind in ["ult","ult_splash"]: targets_hit[entry.target_id]=true
			if targets_hit.size()>=2:
				for entry in hits.slice(start_hit): entry.multi=true
		var others:=friends.filter(func(f):return f.id!=id)
		if p.weapon==1 and p.job=="knight" and not others.is_empty(): shield(u,guard(u),0.06*u.max_hp,4,"weapon")
		if p.weapon==1 and p.job=="cleric": heal(u,u if others.is_empty() else others[0],0.65*u.damage)
		if p.weapon==1 and p.job=="mage" and not v.is_empty():
			for e in neighbors(v,1): strike(u,e,60)
		if p.job=="knight" and p.paths[1]==1: tag(u,"wall",4)
		if p.job=="knight" and p.paths[1]==2 and not others.is_empty(): shield(u,others[0],0.07*u.max_hp,4,"talent")
		if p.job=="cleric" and p.paths[1]==1: heal(u,friends[0],0.55*u.damage)
		if p.job=="cleric" and p.paths[1]==2:
			for f in friends: shield(u,f,0.22*u.damage,3,"talent")
		if p.job=="ranger" and p.paths[1]==2: tag(u,"haste",4,0.20)

func burning(u: Dictionary,v: Dictionary) -> bool:
	return delayed.any(func(e):return e.kind=="burn" and e.u==u.id and e.v==v.id)

func burn(u: Dictionary,v: Dictionary) -> void:
	delayed=delayed.filter(func(e):return not(e.kind=="burn" and e.u==u.id and e.v==v.id))
	var pct := 30.0 if profiles[u.id].has("base_handler") else rate(u,"tech",1)
	for i in [1,2,3]: later(u,v,i,"burn",pct,"last" if i==3 else "")

func mark(u: Dictionary,v: Dictionary) -> void:
	tag(v,"mark"+String(u.id),8,mini(3,1+int(get_tag(v,"mark"+String(u.id),0))))

func cast_tech(u: Dictionary,v: Dictionary,friends: Array) -> void:
	var p:Dictionary=profiles[u.id]
	var a:Dictionary=actors[u.id]
	var x:=rate(u,"tech")
	var aided:Dictionary={}
	var key := base_handler(p)
	var branch := str(p.id) if p.has("base_handler") and passive(u) else ""
	match key:
		"rogue":
			if a.combo >= 3:
				if branch == "s7": x += 30
				if branch == "rogue5": a.skill_at -= 2 * HZ
			strike(u,v,x,"tech")
			if a.combo>=3:
				a.combo=0
				tag(v,"breach",6 if p.id == "rogue" and passive(u) and not a.get("used_breach",false) else 4,12)
				a.used_breach=true
		"s7":
			strike(u,v,x+(30 if a.bonus else 0),"tech")
			a.bonus=false
			for e in neighbors(v,2): strike(u,e,x,"splash")
		"rogue3":
			u.hp*=0.92
			strike(u,v,x,"tech")
		"rogue4":
			var old:=targets(u,reach(u))
			var moved:=false
			for i in 8:
				var offset:Vector2=u.position-v.position
				if offset.is_zero_approx(): offset=Vector2.RIGHT
				if reposition(u,v.position+offset.normalized().rotated(i*PI/4)*0.65):
					moved=true
					tag(u,"lock",3,v.id)
					if passive(u): tag(u,"leapguard",2)
					break
			if moved or not old.is_empty(): strike(u,v if moved else old,x,"tech")
		"rogue5":
			tag(u,"stance",2,x)
			a.pending_block=true
			later(u,v,2,"stance",x)
		"knight":
			shield(u,u,u.max_hp*x/100,4,"tech")
			if branch == "s8": guard(u).next_release_tick -= 24
		"s8": shield(u,guard(u),u.max_hp*x/100,4,"tech")
		"knight3":
			var group:=near(u,false,2).slice(0,2)
			for e in group:
				if not bosses.has(e.id): reposition(e,e.position.move_toward(u.position,minf(1,maxf(0,dist(u,e)-0.65))))
				strike(u,e,x,"tech" if e==group[0] else "splash")
			if not group.is_empty(): shield(u,u,0.075*u.max_hp,3,"tech")
			if group.size()==2 and passive(u): shield(u,u,0.05*u.max_hp,3,"unique")
		"knight4":
			tag(u,"blocks",3,x)
			a.blocks=2
		"knight5":
			for f in friends.slice(0,2): shield(u,f,u.max_hp*x/100,4,"tech")
		"mage":
			strike(u,v,x,"tech")
			mark(u,v)
			if branch == "mage4": burn(u, v)
			if branch == "s9" and get_tag(v, "mark" + str(u.id), 0) == 3:
				for e in neighbors(v, 2): strike(u, e, 35, "splash")
		"s9":
			var others:=neighbors(v,2)
			strike(u,v,x,"tech")
			for e in others: strike(u,e,rate(u,"tech",1),"splash")
			a.bonus=others.size()==2 and passive(u)
		"mage3":
			strike(u,v,x,"tech")
			tag(v,"slow",3,0.18)
		"mage4":
			strike(u,v,x,"tech")
			burn(u,v)
		"mage5":
			var opts:=reach(u)
			opts.sort_custom(func(i,j):return actors.get(i.id,{}).get("energy",0)>actors.get(j.id,{}).get("energy",0))
			v=opts[0]
			strike(u,v,x,"tech")
			if actors.has(v.id): actors[v.id].energy=maxf(0,actors[v.id].energy-8)
		"cleric","s10","cleric3","cleric4":
			var list:=friends.slice(0,2 if key=="s10" else 1)
			if key=="cleric3":
				var sick:=friends.filter(func(f):return afflicted(f))
				if not sick.is_empty(): list=[sick[0]]
			if key=="cleric4": list=[guard(u)]
			for f in list:
				var val:float=u.damage*x/100.0*(1.12 if f==list[0] and p.paths[0]==1 else 1.0)
				if key=="cleric4":
					shield(u,f,val,4,"tech")
					aided=f
				else:
					if key=="cleric3": cleanse(u,f)
					if heal(u,f,val,true)>0 and aided.is_empty(): aided=f
					if branch == "s10": later(u, f, 2, "heal", u.damage * 0.25)
					if branch == "cleric4": shield(u, f, u.damage * 0.30, 4, "tech")
		"cleric5","ranger5": strike(u,v,x,"tech")
		"ranger":
			var stacks := int(a.combo) if a.target == v.id else 0
			x += stacks * rate(u,"tech",1)
			if branch == "s11" and dist(u,v) >= 4: x *= 1.1
			strike(u,v,x,"tech")
			if branch == "ranger3" and stacks == 3:
				for e in neighbors(v, 1): strike(u, e, 65, "splash")
			a.combo=0
		"s11": later(u,v,0.8,"snipe",x,"tech")
		"ranger3":
			strike(u,v,x,"tech")
			var trail:=[v.id]
			for i in [1,2]:
				var opts:=neighbors(v,20).filter(func(e):return not e.id in trail)
				if opts.is_empty(): break
				v=opts[0]
				trail.append(v.id)
				strike(u,v,rate(u,"tech",i),"splash")
			a.bonus=trail.size()==3 and passive(u)
		"ranger4": shield_attack(u,v,"tech")
	if p.job=="cleric" and p.weapon==0 and not aided.is_empty(): shield(u,aided,0.30*u.damage,3,"weapon")

func shield_attack(u: Dictionary,v: Dictionary,slot: String) -> void:
	var had:=shield_total(v)>0
	strip(v,rate(u,slot)*u.damage/100.0)
	strike(u,v,rate(u,slot,1),slot)
	if had: hits.back().shield_check=true

func cast_ult(u: Dictionary,v: Dictionary,friends: Array,opts: Array) -> void:
	var p:Dictionary=profiles[u.id]
	var a:Dictionary=actors[u.id]
	var x:=rate(u,"ult")
	var low:Dictionary=friends[0]
	match p.id:
		"rogue":
			strike(u,v,x,"ult")
			for e in neighbors(v,1): strike(u,e,80,"ult_splash")
		"s7","knight3":
			var group:=near(u,false,2).slice(0,3)
			if group.size()==1 and p.id=="s7": x=rate(u,"ult",1)
			for e in group:
				strike(u,e,x,"ult" if e==group[0] else "ult_splash")
				if p.id=="knight3": control(e,"stun",1.25)
		"rogue3": strike(u,v,x+12*mini(8,floori((1-ratio(u))*10)),"ult")
		"rogue4":
			for e in opts:
				if e.range>=3:
					v=e
					break
			strike(u,v,x,"ult")
		"rogue5": later(u,v,0.8,"heavy",x,"ult")
		"knight":
			shield(u,u,u.max_hp*x/100,5,"ult")
			for e in near(u,false,2).slice(0,2): control(e,"taunt",1.5,u.id)
		"s8":
			var f:=guard(u)
			if f==u: shield(u,u,0.16*u.max_hp,4,"ult")
			else: tag(f,"share",4,{"source":u.id,"fraction":x/100.0})
		"knight4":
			tag(u,"thorns",4,x)
			a.thorns=4
		"knight5":
			for f in friends: shield(u,f,u.max_hp*x/100,5,"ult")
		"mage":
			var k:="mark"+String(u.id)
			var n:=int(get_tag(v,k,0))
			strike(u,v,x+n*rate(u,"ult",1),"ult")
			clear_tag(v,k)
			if n==3 and passive(u): mark(u,v)
		"s9","ranger3":
			if p.id=="s9":
				opts.sort_custom(func(i,j):return neighbors(i,2).size()>neighbors(j,2).size())
				v=opts[0]
			strike(u,v,x,"ult")
			for e in neighbors(v,2): strike(u,e,rate(u,"ult",1),"ult_splash")
		"mage3":
			for e in opts:
				if e.target_id==low.id:
					v=e
					break
			for e in [v]+neighbors(v,1):
				strike(u,e,x,"ult" if e==v else "ult_splash")
				control(e,"stun",1.2)
				if passive(u): later(u,e,0.6 if bosses.has(e.id) else 1.2,"thaw",0)
		"mage4":
			for e in opts:
				if burning(u,e):
					v=e
					break
			strike(u,v,x,"ult")
			for ev in delayed.duplicate():
				if ev.kind=="burn" and ev.u==u.id and ev.v==v.id:
					strike(u,v,ev.amount,"dot")
					delayed.erase(ev)
			for e in neighbors(v,1): burn(u,e)
		"mage5":
			opts.sort_custom(func(i,j):return actors.get(i.id,{}).get("energy",0)>actors.get(j.id,{}).get("energy",0))
			v=opts[0]
			strike(u,v,x if actors.has(v.id) else rate(u,"ult",1),"ult")
			control(v,"silence",1.5)
		"cleric":
			heal(u,low,u.damage*x/100)
			later(u,low,2,"heal",u.damage*0.5)
		"s10":
			for f in friends.slice(0,3):
				heal(u,f,u.damage*x/100)
				later(u,f,2,"heal",u.damage*x/100)
				later(u,f,4,"hot",u.damage*x/100)
		"cleric3":
			var list:=friends.filter(func(f):return afflicted(f))
			for f in friends:
				if f not in list: list.append(f)
			for f in list.slice(0,2):
				cleanse(u,f)
				heal(u,f,u.damage*x/100)
		"cleric4":
			for f in friends:
				if threatened(f):
					low=f
					break
			shield(u,low,u.damage*x/100,5,"ult")
			for f in friends:
				if f!=low:
					shield(u,f,u.damage*0.9,5,"ult")
					break
		"cleric5": strike(u,v,x,"ult")
		"ranger":
			a.arrow_target=v.id
			strike(u,v,x,"ult")
			later(u,v,0.4,"arrow_ult",x)
			later(u,v,0.8,"arrow_ult",x,"last")
		"s11": later(u,v,1,"snipe",x,"ult")
		"ranger4": shield_attack(u,v,"ult")
		"ranger5": strike(u,v,x+(70 if ratio(v)<=0.35 else 0),"ult")

func basic_release(u: Dictionary) -> bool:
	if not profiles.has(u.id): return false
	var p:Dictionary=profiles[u.id]
	var a:Dictionary=actors[u.id]
	a.swings+=1
	if p.job!="cleric": return false
	var friends:=allies(u)
	var low:Dictionary=friends[0]
	var pct:=0.0
	match base_handler(p):
		"cleric": pct=75 if ratio(low)<0.8 else 0
		"s10": pct=55 if ratio(low)<0.85 else 0
		"cleric3":
			for f in friends:
				if constrained(f) or get_tag(f,"taunt")!=null or get_tag(f,"silence")!=null:
					low=f
					pct=60
					break
		"cleric4":
			if int(a.swings)%3==0:
				shield(u,low,0.60*u.damage,3,"basic")
				gain(u)
				return true
	if pct<=0: return false
	heal(u,low,u.damage*pct/100,true)
	gain(u)
	return true

func gain(u: Dictionary) -> void:
	if profiles[u.id].has("branch_passive") and not profiles[u.id].ult: return
	actors[u.id].energy=minf(100,actors[u.id].energy+CATALOG.data.roles[profiles[u.id].job].energy[1])

func basic_pct(u: Dictionary,v: Dictionary) -> float:
	var p:Dictionary=profiles[u.id]
	var a:Dictionary=actors[u.id]
	gain(u)
	var changed:bool=a.target!="" and a.target!=v.id
	if a.target!=v.id:
		a.streak=0
		if base_handler(p)=="ranger": a.combo=0
	a.target=v.id
	a.streak+=1
	a.hits+=1
	var third:bool=int(a.hits)%3==0
	var x:float=CATALOG.data.heroes[base_handler(p)].basic_pct
	match base_handler(p):
		"rogue","ranger":
			if base_handler(p) == "rogue" and p.has("branch_passive") and not p.tech:
				if third: x += Rogue.DATA.data.third
			else:
				a.combo=mini(3,a.combo+1)
		"s7","knight3","s9","ranger3":
			var others:=neighbors(v,2 if a.bonus and base_handler(p)=="s9" else 1)
			for e in others: strike(u,e,{"s7":35,"knight3":25,"s9":20,"ranger3":65 if a.bonus else 35}[base_handler(p)],"basic_splash")
			if base_handler(p)=="s7" and not others.is_empty() and passive(u): a.bonus=true
			if base_handler(p) in ["s9","ranger3"]: a.bonus=false
		"rogue3": x+=20 if ratio(u)<0.5 else 0
		"rogue4": x+=25 if changed else 0
		"rogue5":
			if a.bonus: x+=50
			a.bonus=false
		"knight":
			if third: control(v,"taunt",1,u.id)
		"s8":
			if third and guard(u)!=u: shield(u,guard(u),0.02*u.max_hp,2,"basic")
		"knight4":
			if a.bonus: x+=35
			a.bonus=false
		"knight5":
			if third: shield(u,allies(u)[0],0.02*u.max_hp,2,"basic")
		"mage": mark(u,v)
		"mage3": tag(v,"chill",1.5,0.2)
		"mage4": x+=15 if burning(u,v) else 0
		"mage5":
			if third:
				v.next_release_tick+=15
				if v.phase=="windup": v.release_tick+=15
			if passive(u) and get_tag(v,"silence",false) and cooldown(u,"silenced_"+String(v.id),2): x+=25
	var follow_kind := "basic_splash" if progression else "extra"
	if p.job=="ranger":
		if p.paths[0]==1 and int(a.streak)%3==0: x+=25
		if p.paths[0]==2 and changed and cooldown(u,"turn_talent",3): x+=30
		if p.weapon==0 and int(a.streak)%3==0: strike(u,v,30,follow_kind)
		if p.weapon==1 and changed and cooldown(u,"turn_weapon",3): strike(u,v,42,follow_kind)
	if p.job=="rogue" and p.weapon==0 and third: strike(u,v,30,follow_kind)
	return x

func _reduce(multiplier: float, reduction: float) -> float:
	return multiplier - reduction if progression else multiplier * (1.0 - reduction)


func mitigate(entry: Dictionary,v: Dictionary) -> float:
	var u:Dictionary=units[entry.source_id]
	var p:Dictionary=profiles.get(u.id,{})
	var t:Dictionary=profiles.get(v.id,{})
	var amount:=float(entry.amount)
	var kind:String=entry.kind
	var basic:=kind in ["arrow","melee","fireball"]
	var direct:=kind not in ["extra","dot","share"]
	if progression and kind in SECONDARY:
		direct = false
	if kind=="share": return strip(v,amount)
	if basic and not p.is_empty(): amount=amount*basic_pct(u,v)/100.0
	if not p.is_empty():
		if kind=="tech":
			if p.paths[0]==1 and p.job in ["rogue","mage"]: amount*=1.12
			if p.job=="mage" and p.weapon==0: amount*=1.12
		if kind=="ult" and p.job=="rogue" and p.paths[1]==1: amount*=1.15
		if kind=="ult" and p.job=="ranger" and p.paths[1]==1: amount+=0.4*u.damage
		if kind in ["ult","ult_splash"] and p.job=="mage":
			if p.paths[1]==1 and near(u,false).size()==1: amount*=1.2
			if p.paths[1]==2 and entry.get("multi",false): amount*=1.1
	var armor:=float(t.get("def",v.get("armor",0)))
	if external_clock: armor=float(v.get("armor",0))
	if get_tag(v,"thorns")!=null: armor+=20
	if t.get("job","")=="rogue" and t.paths[0]==2 and now<=6*HZ: armor+=10
	var penetration := float(get_tag(v,"breach",0)) + float(u.get("armor_penetration",0))
	if u.has("rogue_mods"):
		var mods := Rogue.for_hit(u, entry)
		if not mods.is_empty():
			amount *= Rogue.factor(self, u, v, mods)
			penetration += float(mods.get("pierce", 0))
	if progression:
		var channel := "normal" if basic or kind == "basic_splash" else "skill"
		if kind in ["environment", "boss_aura"]:
			channel = "environment"
		amount = CombatMath.after_armor(amount, armor, penetration)
		amount = amplify(u, v, amount, entry.get("channel", channel), "damage", entry.get("amplified", false))
		if amount <= 0:
			return 0.0
	else:
		amount*=100.0/(100.0+maxf(0,armor-penetration))
	if not t.is_empty() and (direct or progression):
		var a:Dictionary=actors[v.id]
		var mult := 0.70 if progression and entry.get("first_hit_guard", false) else 1.0
		if not external_clock and t.armor==0 and not a.get("hit_once",false):
			mult = _reduce(mult, 0.30)
			a.hit_once=true
		if basic and t.job=="knight" and t.paths[0]==1: mult = _reduce(mult, 0.08)
		if get_tag(v,"wall",false): mult = _reduce(mult, 0.15)
		if basic and get_tag(v,"leapguard",false):
			clear_tag(v,"leapguard")
			mult = _reduce(mult, 0.30)
		if direct and get_tag(v,"stance")!=null:
			mult = _reduce(mult, 0.35)
			# Keep the counter's damage category. Only this extra is a skill hit.
			if u.hp>0:
				strike(v,u,float(get_tag(v,"stance")),"extra")
				hits.back().stance_counter=true
			clear_tag(v,"stance")
			a.pending_block=false
			a.bonus=true
			if passive(v) and (kind=="ult" or bosses.has(u.id)): a.skill_at-=2*HZ
		if basic and t.id=="knight4":
			a.taken=int(a.get("taken",0))+1
			if not t.has("base_handler") and int(a.taken)%3==0: a.bonus=true
			if passive(v) and get_tag(v,"repeat"+String(u.id),false): tag(u,"slow",2,0.12)
			tag(v,"repeat"+String(u.id),3)
			if a.get("blocks",0)>0 and get_tag(v,"blocks")!=null:
				a.blocks-=1
				mult = _reduce(mult, 0.30)
				strike(v,u,get_tag(v,"blocks"))
		if direct and get_tag(v,"thorns")!=null and a.get("thorns",0)>0:
			a.thorns-=1
			strike(v,u,get_tag(v,"thorns"))
		amount *= maxf(1.0 - CombatMath.REDUCTION_CAP_BP / 10000.0 if progression else 0.4, mult)
	var share:Variant=get_tag(v,"share")
	if (direct or progression) and share is Dictionary and units[share.source].hp>0:
		var diverted := amount * clampf(float(share.fraction), 0.0, 1.0)
		amount-=diverted
		if diverted > 0 and report_support.is_valid(): report_support.call("share", share.source, v.id, "guard", diverted)
		hits.append({"source_id":u.id,"target_id":share.source,"amount":diverted,"position":units[share.source].position,"kind":"share"})
		var protector:Dictionary=units[share.source]
		if direct and passive(protector) and not get_tag(v,"shared",false):
			v.next_release_tick-=24
			tag(v,"shared",4)
	if progression:
		# The V2 guard effect must redirect before either shield pool is stripped.
		return amount
	var vs_shield:=1.35 if basic and p.get("id","")=="ranger4" else 1.0
	var actual:=strip(v,amount*vs_shield)/vs_shield
	entry.actual=minf(actual,v.hp)
	return actual

func after_damage(entry: Dictionary,v: Dictionary,damage: float) -> void:
	var u:Dictionary=units[entry.source_id]
	var p:Dictionary=profiles.get(u.id,{})
	var dealt:=float(entry.get("actual",0))
	var basic:bool=entry.kind in ["arrow","melee","fireball"]
	# Only a marked stance counter can grant the legacy weapon's single cleave.
	# Its children have no such marker and cannot trigger another effect.
	if progression and entry.kind in SECONDARY and not entry.get("stance_counter", false):
		return
	if not p.is_empty() and u.hp>0:
		if u.has("rogue_mods"):
			Rogue.follow(self, u, v, entry, dealt)
		# Rogue skills have one primary hit. Splash and weapon extras never chain.
		if damage>0 and p.job=="rogue" and p.weapon==1 and (entry.kind=="tech" or entry.get("stance_counter",false)):
			for enemy in neighbors(v,1): strike(u,enemy,42)
		if p.id=="ranger4" and passive(u) and entry.get("shield_check",false) and shield_total(v)<=0 and cooldown(u,"shatter"+String(v.id),5): tag(v,"breach",3,10)
		if p.id=="rogue3" and entry.kind=="tech": heal(u,u,0.25*dealt,false,"lifesteal")
		if p.id=="cleric5" and (basic or entry.kind in ["tech","ult"]):
			var fraction:=0.35 if basic else (0.50 if entry.kind=="tech" else 0.65)
			var first:=true
			for f in allies(u).slice(0,2 if entry.kind=="ult" else 1):
				var amount:=dealt*fraction*(1.15 if passive(u) and f.target_id==v.id else 1.0)
				if entry.kind=="tech" and p.paths[0]==1: amount*=1.12
				if heal(u,f,amount,false,"skill",true)>0 and first and entry.kind=="tech" and p.weapon==0: shield(u,f,0.3*u.damage,3,"weapon")
				first=false
		if v.hp<=0 and p.id=="ranger5":
			if entry.kind=="tech":
				var opts:=reach(u)
				if not opts.is_empty(): strike(u,targets(u,opts),55)
			if passive(u) and entry.kind!="extra" and cooldown(u,"kill",2): u.next_release_tick-=27
	if v.hp<=0 or dealt<=0 or not profiles.has(v.id): return
	var t:Dictionary=profiles[v.id]
	if t.id=="rogue3" and passive(v) and ratio(v)<=0.35 and cooldown(v,"last_shield",99999): shield(v,v,0.08*v.max_hp,3,"unique")
	if t.job=="rogue" and t.paths[1]==2 and ratio(v)<=0.4 and cooldown(v,"last_heal",99999): heal(v,v,0.1*v.max_hp)
	if not external_clock and t.armor==1 and ratio(v)<0.5 and cooldown(v,"regen",99999):
		for sec in [2,4]: later(v,v,sec,"heal",v.max_hp*0.04)
	for id in profiles:
		var h:Dictionary=units[id]
		if h.team!=v.team or h.hp<=0 or profiles[id].id!="cleric" or actors[id].reserve<=0 or ratio(v)>0.45: continue
		if cooldown(h,"rescue",4):
			var spent:=minf(actors[id].reserve,v.max_hp-v.hp)
			actors[id].reserve-=spent
			heal(h,v,spent,false,"skill",true)
