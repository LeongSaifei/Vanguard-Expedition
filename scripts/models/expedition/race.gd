extends RefCounted
## The client preview, playback and authoritative runner all use this tournament roster.
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition
const Five = Setup.Five
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
const RULES = preload("res://data/expedition/race.json")

static func catalog() -> Dictionary:
	var heroes := {}
	var jobs := {}
	for job: String in Five.book.roles:
		var ids: Array = Five.book.roles[job].ids
		jobs[job] = ids.duplicate()
		for id: String in ids:
			var h: Dictionary = Five.book.heroes[id]
			heroes[id] = {"name": Five.Data.visual_name(h.character_id, id), "visual": h.character_id,
				"job": job, "role": h.role, "duty": h.duty, "intro": h.intro,
				"weapons": Five.book.roles[job].weapons.duplicate()}
	var maps := {}
	for n: float in RULES.data.stages:
		maps[str(int(n))] = Expedition.map_of(int(n) - 1).name
	return {"heroes": heroes, "jobs": jobs, "maps": maps, "rules": RULES.data.duplicate(true)}

static func make_team(ids: Array, gear: Dictionary) -> Dictionary:
	var r: Dictionary = RULES.data
	if ids.size() != 5 or gear.size() != 3:
		return {}
	for slot: String in Five.SLOTS:
		if not gear.get(slot) is Array or gear[slot].size() != 5:
			return {}
		var indices := []
		for idx: Variant in gear[slot]:
			if not (idx is float or idx is int) or int(idx) != idx or idx < 0 or idx >= 5 or indices.has(int(idx)):
				return {}
			indices.append(int(idx))
	var f := {"members": {}, "inventory": {}, "buildings": {"fire": 10}}
	var slots := {}
	var roster := []
	for i in ids.size():
		var id: String = ids[i]
		var role := Five.job(id)
		if not Five.book.heroes.has(id) or role.is_empty() or slots.has(id):
			return {}
		var m := Five.member(id, int(r.level))
		var d := Five.development(int(r.level))
		d.copies = int(r.copies)
		d.tech = int(r.tech)
		d.ult = int(r.ult)
		d.paths = [int(r.paths[0]), int(r.paths[1])]
		for slot: String in Five.SLOTS:
			var item := slot + str(int(gear[slot][i]))
			var style := int(r.gear[slot][int(gear[slot][i])])
			if role == "cleric" and slot == "trinket" and style == 1:
				return {}
			var entry := {"slot": slot, "q": int(r.quality), "style": style,
				"job": role if slot == "weapon" else "", "gift": false, "locked": false, "enhance": int(r.enhance)}
			f.inventory[item] = entry
			d.items[slot] = item
		f.members[id] = d
		var base_d := d.duplicate(true)
		base_d.items = {"weapon": "", "armor": "", "trinket": ""}
		var base_f := {"members": {id: base_d}, "inventory": {}, "buildings": {"fire": 10}}
		m.five = _apply_race_star(m, f, Five.profile(m, base_f, false))
		m.five["race_rules"] = true
		roster.append(m)
		slots[id] = {"visual": Five.book.heroes[id].character_id, "archetype": role}
	return {"slots": slots, "roster": roster}

static func _growth_factor(n: int, coefficients: Array) -> float:
	return 1.0 + float(coefficients[0]) * n + float(coefficients[1]) * n * n

static func _apply_race_star(m: Dictionary, f: Dictionary, p: Dictionary) -> Dictionary:
	var id: String = m.id
	var origin := Five.template_id(id)
	var h: Dictionary = Five.book.heroes[origin]
	var role := Five.job(id)
	var d: Dictionary = f.members[id]
	var n := int(m.level) - 1
	var growth: Dictionary = Five.book.growth
	var tier := Five.star(int(d.copies)) - 1
	var star_bonus := 1.0 + float(growth.star[tier])
	var hp_pct := 0.0
	var attack_pct := 0.0
	var armor_add := 0
	var ti := 0.0
	var wl := 0
	var al := 0
	var items: Dictionary = d.get("items", {})
	var inventory: Dictionary = f.get("inventory", {})
	for slot: String in Five.SLOTS:
		var uid := String(items.get(slot, ""))
		var item: Dictionary = inventory.get(uid, {})
		p[slot] = int(item.get("style", -1)) if not item.is_empty() else -1
		if item.is_empty():
			continue
		var q := int(item.get("q", -1))
		var rank := int(item.get("enhance", 0))
		var st := EquipmentRules.stats(slot, q, rank)
		if st.is_empty():
			continue
		match slot:
			"weapon":
				attack_pct = float(st.attack_pct)
				wl = rank
			"armor":
				hp_pct = float(st.hp_pct)
				armor_add = int(st.armor_add)
				al = rank
			"trinket":
				ti = float(st.ti)
	p.items = items.duplicate()
	p.wl = wl
	p.al = al
	p.ti = ti
	var base_def := int(h.armor) + floori(n / 10.0) * int(Five.book.roles[role].armor_step)
	p.def = base_def + armor_add
	var interval := float(h.interval)
	if int(p.get("trinket", -1)) == 1 and (role != "cleric" or not preload("res://scripts/models/expedition/core_switch.gd").enabled()):
		interval /= 1.0 + ti / 100.0
	p.interval = interval
	p.hp = roundi(float(h.hp) * _growth_factor(n, growth.hp) * star_bonus * (1.0 + hp_pct))
	p.atk = roundi(float(h.atk) * _growth_factor(n, growth.atk) * star_bonus * (1.0 + attack_pct))
	return p

static func default_plan(room: Dictionary) -> Dictionary:
	var gear := {"weapon": [0,1,2,3,4], "armor": [0,1,2,3,4], "trinket": [0,1,2,3,4]}
	for i in 5:
		if Five.job(room.heroes[i]) != "cleric" or int(RULES.data.gear.trinket[gear.trinket[i]]) != 1:
			continue
		for j in 5:
			if Five.job(room.heroes[j]) != "cleric" and int(RULES.data.gear.trinket[gear.trinket[j]]) != 1:
				var temp: int = gear.trinket[j]
				gear.trinket[j] = gear.trinket[i]
				gear.trinket[i] = temp
				break
	var team := make_team(room.heroes, gear)
	var initial := Expedition.smart_default_placements(Expedition.map_of(int(room.stage)-1), room.heroes, team.roster, team.slots)
	var cells := []
	for id: String in room.heroes:
		var c: Vector2i = initial[id]
		cells.append([c.x, c.y])
	return {"gear": gear, "cells": cells}

static func formation(room: Dictionary, plan: Dictionary) -> Dictionary:
	var team := make_team(room.heroes, plan.gear)
	if team.is_empty() or plan.cells.size() != 5 or not RULES.data.stages.has(float(room.stage)):
		return {}
	var index := int(room.stage)-1
	var board := Expedition.map_of(index)
	var cells := {}
	for i in 5:
		var c := Vector2i(int(plan.cells[i][0]), int(plan.cells[i][1]))
		var id: String = room.heroes[i]
		var kind := Expedition.hero_class_id(id, team.roster, team.slots)
		if c in cells.values() or not Expedition.is_cell_deployable(board, c, kind).ok:
			return {}
		cells[id] = c
	team.cells = cells
	team.stage = index
	# Only the room rules select a skill. A submitted plan cannot change it.
	var current := int(room.get("race_version", RULES.data.race_version)) == int(RULES.data.race_version)
	team.race_ability = RULES.data.tactics[str(index + 1)].ability if current else "legacy"
	return team

static func preview(room: Dictionary, plan: Dictionary) -> Dictionary:
	var team := formation(room, plan)
	if team.is_empty():
		return {}
	return Expedition.preview_deployment_snapshot(team.stage, room.heroes, team.roster, team.cells, team.slots)

static func run(room: Dictionary, plan: Dictionary) -> Dictionary:
	var team := formation(room, plan)
	if team.is_empty():
		return {}
	var setup := Setup.build(team.stage, room.heroes, team.roster, int(room.seed), team.cells, team.slots, {}, {}, team.race_ability)
	if not setup.ok:
		return {}
	var times := []
	var ticks := 0
	for i in setup.waves.size():
		var remaining := int(setup.rules.total_ticks) - ticks
		if remaining <= 0:
			break
		var sim := Sim.new()
		if not sim.start_wave(setup, i, {"budget_ticks": remaining}).is_empty():
			return {}
		while sim._status == "running":
			sim.step()
		ticks += sim.active_ticks()
		if sim.wave_outcome() != "clear":
			break
		times.append(sim.active_ticks())
	return {"clear": times.size() == setup.waves.size(), "ticks": ticks, "splits": times}
