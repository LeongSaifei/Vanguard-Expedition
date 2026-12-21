extends RefCounted
## 招贤馆候选名册、招募和换批。普通换批与招贤帖共用槽位、姓名与天赋的生成规则。
const Data = preload("res://scripts/models/game_data.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


static func lobby(model: RefCounted) -> Array:
	var state: Dictionary = model.state
	var rows: Array = []
	var rec_cost: int = model.effective_recruit_cost()
	for slot_id in Data.SLOTS:
		var id := String(slot_id)
		if not model.member_by_id(id).is_empty():
			continue
		var hero: Dictionary = model.hero_of(id)
		var archetype := String(hero.get("archetype", id))
		var unlock := Data.unlock_state(archetype, state.roster, int(state.camp))
		rows.append(slot_profile(hero, model.talent_of(id), unlock, rec_cost))
	return rows


static func has_candidates(model: RefCounted) -> bool:
	for id in Data.SLOTS:
		if model.member_by_id(id).is_empty():
			return true
	return false


static func slot_profile(hero: Dictionary, talent: Dictionary, unlock: Dictionary, recruit_cost: int) -> Dictionary:
	var values := {}
	var tiers := {}
	for key in Data.TALENT_KEYS:
		var value := float(talent.get(key, 1.0))
		values[key] = value
		tiers[key] = Data.talent_tier(value)
	return {
		"id": hero.id, "hero": hero, "archetype": hero.archetype,
		"talent": values, "talent_tiers": tiers, "talent_attempt": int(talent.get("attempt", 0)),
		"cost": recruit_cost, "unlocked": bool(unlock.ok), "unlock_text": String(unlock.text),
	}


## 旧档可能缺少天赋表或成员天赋，首次访问时按原批次补齐。
static func preview_talent(state: Dictionary, id: String) -> Dictionary:
	if state.talents.has(id): return state.talents[id]
	var entry := {"attempt": 0}
	entry.merge(roll_talent(state, id, 0, int(state.camp)), true)
	return entry


static func talent_of(model: RefCounted, id: String) -> Dictionary:
	var state: Dictionary = model.state
	if not state.get("talents", null) is Dictionary:
		state["talents"] = {}
	if not state.talents.has(id):
		state.talents[id] = preview_talent(state, id)
	var entry: Dictionary = state.talents[id]
	var member: Dictionary = model.member_by_id(id)
	if not member.is_empty() and not member.has("talent"):
		member["talent"] = {"hp": float(entry.get("hp", 1.0)), "atk": float(entry.get("atk", 1.0)),
			"spd": float(entry.get("spd", 1.0))}
	return entry


static func roll_talent(state: Dictionary, id: String, attempt: int, camp: int) -> Dictionary:
	var seed_value := int(state.get("seed", 0))
	var salt := id if seed_value == 0 else Data.talent_salt(id, seed_value, int(state.get("lobby_rolled", 0)))
	return Data.roll_talent(salt, attempt, camp)


static func free_refresh_ready(state: Dictionary, now := 0) -> bool:
	var stamp := now if now > 0 else int(Time.get_unix_time_from_system())
	return stamp - int(state.get("talent_free_at", 0)) >= Data.TALENT_FREE_PERIOD


static func refresh_price(model: RefCounted, normal_price: int, now := 0) -> int:
	if model.talent_free_ready(now):
		return 0
	var hub_b: Variant = model.state.get("camp_hub", {})
	if hub_b is Dictionary and String((hub_b as Dictionary).get("decree", "harvest")) == "talent":
		return maxi(1, int(round(float(normal_price) * 0.75)))
	return normal_price


static func _pay_refresh(state: Dictionary, price: int, now: int) -> void:
	if price == 0:
		state["talent_free_at"] = now
	else:
		state.gold = int(state.gold) - price


static func refresh_talent(model: RefCounted, id: String) -> bool:
	var state: Dictionary = model.state
	if model.hero_of(id).is_empty() or model.talent_locked(id):
		return false
	var now := int(Time.get_unix_time_from_system())
	var price := refresh_price(model, Data.TALENT_REFRESH_COST, now)
	if price > 0 and int(state.gold) < price:
		return false
	var entry := talent_of(model, id)
	var attempt := int(entry.get("attempt", 0)) + 1
	_pay_refresh(state, price, now)
	# 抽的时候用当前营火：营火越高，候选池里才会出现更高的档位。
	var rolled := roll_talent(state, id, attempt, int(state.camp))
	rolled["attempt"] = attempt
	state.talents[id] = rolled
	model.notify_message(GameText.interface("recruitment.refresh_talent") % [
		model.hero_of(id).name, attempt, GameText.interface("recruitment.refresh_talent_2") if price == 0 else ""])
	model.notify_changed()
	return true


static func job_count(state: Dictionary, extra: String) -> int:
	var slots: Dictionary = state.get("slots", {})
	var jobs := {}
	for member in state.roster:
		var archetype := Data.archetype_of_slot(slots, String(member.id))
		jobs[Data.hero(archetype).job] = true
	if not extra.is_empty():
		var archetype := Data.archetype_of_slot(slots, extra)
		jobs[Data.hero(archetype).job] = true
	return jobs.size()


static func _recruit_error(model: RefCounted, id: String, hero: Dictionary, cost: int) -> Dictionary:
	if hero.is_empty():
		return {"code": &"roster.member_missing", "args": []}
	if not model.member_by_id(id).is_empty():
		return {"code": &"recruit.already_hired", "args": []}
	var state: Dictionary = model.state
	var camp := int(state.camp)
	var gate := Data.unlock_state(String(hero.archetype), state.roster, camp)
	if not gate.ok:
		return {"code": &"recruit.locked", "args": [String(gate.text), String(gate.hint)]}
	var roster_cap: int = model.roster_cap()
	if state.roster.size() >= roster_cap:
		var next_camp := Data.next_tier_camp(camp, roster_cap, Data.ROSTER_LIMIT, Data.ROSTER_STEP)
		if next_camp > 0:
			return {"code": &"recruit.roster_expand", "args": [roster_cap, next_camp]}
		return {"code": &"recruit.roster_full", "args": [roster_cap]}
	var job_cap: int = model.job_cap()
	if job_count(state, id) > job_cap:
		var next_camp := Data.next_tier_camp(camp, job_cap, Data.JOB_LIMIT, Data.JOB_STEP)
		if next_camp > 0:
			return {"code": &"recruit.jobs_expand", "args": [camp, job_cap, next_camp, job_cap + 1]}
		return {"code": &"recruit.jobs_full", "args": [camp, job_cap]}
	if int(state.gold) < cost:
		return {"code": &"resource.gold_shortfall", "args": [cost - int(state.gold)]}
	return {"code": &"", "args": []}


static func recruit_offer(model: RefCounted, id: String, apply: bool) -> Dictionary:
	var hero: Dictionary = model.hero_of(id)
	var cost: int = model.effective_recruit_cost()
	var error := _recruit_error(model, id, hero, cost)
	var ok: bool = error.code == &""
	if apply and ok:
		_hire(model, id, hero, cost)
	return {"ok": ok, "code": error.code, "args": error.args, "cost": cost, "gold_cost": 0}


static func _hire(model: RefCounted, id: String, hero: Dictionary, cost: int) -> void:
	var state: Dictionary = model.state
	state.gold -= cost
	var disc: float = model.recruit_discount_rate()
	var disc_suffix := ("（%s -%d%%）" % [String(model.climate_blessing.get("title", GameText.interface("recruitment.hire.disc_suffix"))), roundi(disc * 100.0)]) if disc > Data.RECRUIT_DISCOUNT_LABEL_THRESHOLD else ""
	model._ledger("out", "recruit", cost, 0, GameText.interface("recruitment.hire") % [String(hero.get("name", id)),
		String(hero.get("job", "")), disc_suffix])
	var talent: Dictionary = model.talent_of(id)
	var archetype := String(hero.archetype)
	# 天赋随人：把这张待招募表上的天赋焊进成员本身，之后不能再刷新。
	# archetype 必须跟着成员走：招募之后这个人就"定型"了，换大厅也不会变职业。
	state.roster.append({"id": id, "archetype": archetype, "level": 1, "gear": 0,
		"broken": false, "awakened": false, "spec": "",
		"talent": {"hp": float(talent.hp), "atk": float(talent.atk), "spd": float(talent.spd)}})
	var mat_id := Data.material_of(archetype)
	Codex.record_human_recruited(state, Data.visual_of_slot(state.get("slots", {}), id))
	CampNpcs.record_news(state, "recruit", model.journey_day())
	model._check_achievements()
	model.notify_message(CopyCatalog.FEEDBACK["member_joined_fmt"] % [hero.name, Data.material_name(mat_id)])
	model.notify_changed()


static func refresh_lobby(model: RefCounted, preference := "") -> bool:
	var state: Dictionary = model.state
	var now := int(Time.get_unix_time_from_system())
	var price := refresh_price(model, Data.LOBBY_REFRESH_COST, now)
	if price > 0 and int(state.gold) < price:
		return false
	if not roll_batch(model, "", preference).ok:
		return false
	_pay_refresh(state, price, now)
	model.notify_message(CopyCatalog.FEEDBACK["lobby_refreshed_fmt"] % (int(state["lobby_rolled"]) + 1))
	model.notify_changed()
	return true


static func _preferred_archetypes(state: Dictionary, preference: String) -> Array[String]:
	var out: Array[String] = []
	if preference.is_empty():
		return out
	var camp := int(state.camp)
	if preference == "need_mat":
		var lines := Data.material_lines(state.roster, camp)
		var zero_archs: Array[String] = []
		var lowest_count := 999
		var lowest_archs: Array[String] = []
		for hero_row in Data.HEROES:
			var arch := String(hero_row.id)
			var mat := Data.material_of(arch)
			if mat == "wood" or not bool(Data.unlock_state(arch, state.roster, camp).ok):
				continue
			var cnt := int(lines.get(mat, 0))
			if cnt <= 0:
				zero_archs.append(arch)
			elif cnt < lowest_count:
				lowest_count = cnt
				lowest_archs = [arch]
			elif cnt == lowest_count:
				lowest_archs.append(arch)
		return zero_archs if not zero_archs.is_empty() else lowest_archs
	if not Data.hero(preference).is_empty() and bool(Data.unlock_state(preference, state.roster, camp).ok):
		out.append(preference)
	return out


static func _apply_preference_bias(open_archetypes: Array, pref_archs: Array[String], locked_visuals: Array) -> void:
	if pref_archs.is_empty() or open_archetypes.is_empty():
		return
	var free_cap := {}
	for arch in pref_archs:
		var pool: Array = Data.CHARACTERS_BY_JOB.get(arch, [])
		var free_n := 0
		for v in pool:
			if not locked_visuals.has(String(v)):
				free_n += 1
		free_cap[arch] = free_n
	var cur_count := {}
	var matched_slots := 0
	for raw_a in open_archetypes:
		var a := String(raw_a)
		cur_count[a] = int(cur_count.get(a, 0)) + 1
		if pref_archs.has(a):
			matched_slots += 1
	var target_total := mini(open_archetypes.size(), maxi(2, mini(3, ceili(float(open_archetypes.size()) * 0.45))))
	if pref_archs.size() > target_total:
		target_total = mini(open_archetypes.size(), pref_archs.size())
	var pick_idx := 0
	for i in open_archetypes.size():
		if matched_slots >= target_total:
			break
		var cur_a := String(open_archetypes[i])
		if pref_archs.has(cur_a):
			continue
		var chosen := ""
		for step in pref_archs.size():
			var cand := pref_archs[(pick_idx + step) % pref_archs.size()]
			if int(cur_count.get(cand, 0)) < int(free_cap.get(cand, 0)):
				chosen = cand
				pick_idx = (pick_idx + step + 1) % pref_archs.size()
				break
		if chosen.is_empty():
			break
		cur_count[cur_a] = maxi(0, int(cur_count.get(cur_a, 0)) - 1)
		open_archetypes[i] = chosen
		cur_count[chosen] = int(cur_count.get(chosen, 0)) + 1
		matched_slots += 1


static func roll_batch(model: RefCounted, invitation := "", preference := "") -> Dictionary:
	var state: Dictionary = model.state
	var slots: Dictionary = state.get("slots", {})
	var taken: Array = []
	var open_slots: Array = []
	var open_archetypes: Array = []
	var previous_visuals: Array = []
	var locked_visuals: Array = []
	for slot_id in Data.SLOTS:
		var sid := String(slot_id)
		if model.member_by_id(sid).is_empty():
			open_slots.append(sid)
			open_archetypes.append(Data.archetype_of_slot(slots, sid))
			previous_visuals.append(Data.visual_of_slot(slots, sid))
		else:
			taken.append(Data.slot_name(slots, sid))
			locked_visuals.append(Data.visual_of_slot(slots, sid))
	if open_slots.is_empty():
		return {"ok": false, "reason": GameText.interface("recruitment.roll_batch.reason")}
	_apply_preference_bias(open_archetypes, _preferred_archetypes(state, preference), locked_visuals)
	var featured := not invitation.is_empty()
	if featured:
		BagShop.remove_item(state, invitation, 1)
	var roll_seed: int = model._next_lobby_seed()
	var names := Data.roll_names(roll_seed, open_slots.size(), taken)
	var visuals := Data.roll_open_visuals(roll_seed, open_archetypes, locked_visuals, previous_visuals)
	state["lobby_rolled"] = int(state.get("lobby_rolled", 0)) + 1
	var featured_slot := String(open_slots[0]) if featured else ""
	var featured_name := ""
	for i in open_slots.size():
		var sid := String(open_slots[i])
		var entry: Dictionary = slots.get(sid, {}).duplicate(true)
		entry["archetype"] = Data.archetype_for_visual(visuals[i])
		entry["visual"] = visuals[i]
		if i < names.size():
			entry["name"] = String(names[i])
		slots[sid] = entry
		var eff_camp := maxi(int(state.camp), 6) if sid == featured_slot else int(state.camp)
		var rolled := roll_talent(state, sid, 0, eff_camp)
		if sid == featured_slot:
			featured_name = Data.visual_name(String(entry.get("visual", "")), String(model.hero_of(sid).get("name", sid)))
			var peak := maxf(float(rolled.hp), maxf(float(rolled.atk), float(rolled.spd)))
			if peak < 1.119:
				var pick_k: String = Data.TALENT_KEYS[absi(int(state.get("lobby_rolled", 1)) + int(state.get("seed", 0))) % Data.TALENT_KEYS.size()]
				rolled[pick_k] = 1.12
		state.talents[sid] = {"attempt": 0}
		state.talents[sid].merge(rolled, true)
	state["slots"] = slots
	if not featured:
		return {"ok": true}
	var note: String = CopyCatalog.FEEDBACK["recruit_invite_used_fmt"] % featured_name
	return {"ok": true, "note": note, "featured_slot": featured_slot, "featured_name": featured_name}
