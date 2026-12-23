extends RefCounted
## The client preview, playback and authoritative runner all use this tournament roster.
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition
const Five = Setup.Five
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
const CareerQuote = preload("res://scripts/models/roster/career/career_quote.gd")
const Talents = preload("res://scripts/models/roster/career/talent_rules.gd")
const Gear = preload("res://scripts/models/roster/gear_attributes.gd")
const RULES = preload("res://data/expedition/race.json")

# Room presets choose legal character builds only. All stats and skill ranks come from Five.profile.
static func _member_build(id: String) -> Dictionary:
	var rules: Dictionary = RULES.data
	var preset: Dictionary = rules.builds.get(id, {})
	if preset.is_empty() or not Five.book.heroes.has(id): return {}
	var job := Five.job(id)
	var level := int(rules.level)
	var quality := int(rules.quality)
	var d := Five.development(level)
	d.level = level
	d.quality = quality
	var midpoint := ceili(Five.Aptitude.cap(quality) * 0.5)
	d.aptitude = {"hp":midpoint, "atk":midpoint, "def":midpoint}
	d.merge(Five.Career.initial(d, id, job))
	var proposal := CareerQuote.propose_change(d, preset.branch, Five.Career.DATA.data,
		{"target_uid":id, "expected_revision":d.career_revision})
	if not proposal.ok: return {}
	d.merge(proposal.changes, true)
	d.talent_ranks = Talents.allocation(d, rules.talents.choices[preset.choice])
	if Talents.validate(d) != "" or Talents.project(d).available != 0:
		return {}
	return d


# Only name learned nodes with implemented effects. Slots with identical builds
# must stay independently bannable even if they share the same portrait.
static func _signature(member: Dictionary) -> String:
	var nodes: Dictionary = Talents.project(member).nodes
	var depth := 0
	var title := ""
	for key: String in member.talent_ranks:
		var node: Dictionary = nodes[key]
		if node.slot == "basic" and node.effect.kind != "noop" and int(node.depth) > depth:
			depth = int(node.depth)
			title = node.name
	return title


static func catalog() -> Dictionary:
	var heroes := {}
	var jobs := {}
	for job: String in Five.book.roles:
		var ids: Array = Five.book.roles[job].ids
		jobs[job] = ids.duplicate()
		for id: String in ids:
			var d := _member_build(id)
			if d.is_empty(): return {}
			var visual := Five.Career.form_visual(job, d)
			var profile := Five.profile(Five.member(id, d.level), {"members":{id:d}, "inventory":{}, "buildings":{"fire":Five.building_max("fire")}})
			var kit: Dictionary = Five.book.heroes[profile.id]
			var base: Dictionary = Five.book.heroes[job]
			var tech: String = base.skill_cues.tech
			heroes[id] = {"name": Five.Data.visual_name(visual, id), "visual": visual,
				"job": job, "role": kit.role, "duty": tech, "signature": _signature(d), "branch": kit.duty, "effect": {},
				"ultimate": kit.skill_cues.ult, "passive": kit.skill_cues.passive,
				"tech_text": base.kit.tech, "tech_rank": profile.tech, "ult_rank": profile.ult,
				"ult_text": kit.kit.ult, "passive_text": kit.kit.passive}
	var maps := {}
	for n: float in RULES.data.stages:
		maps[str(int(n))] = Expedition.map_of(int(n) - 1).name
	var rules: Dictionary = RULES.data.duplicate(true)
	rules.erase("builds")
	rules.erase("talents")
	return {"heroes": heroes, "jobs": jobs, "maps": maps, "rules": rules}

static func make_team(ids: Array, gear: Dictionary, stage := 0) -> Dictionary:
	var r: Dictionary = RULES.data
	var equipment: Dictionary = r.tactics.get(str(stage), {}).get("equipment", r)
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
	var f := {"members": {}, "inventory": {}, "buildings": {"fire": Five.building_max("fire")}}
	var slots := {}
	var roster := []
	for i in ids.size():
		if not ids[i] is String: return {}
		var id: String = ids[i]
		var role := Five.job(id)
		if not Five.book.heroes.has(id) or role.is_empty() or slots.has(id):
			return {}
		var m := Five.member(id, int(r.level))
		var d := _member_build(id)
		if d.is_empty(): return {}
		for slot: String in Five.SLOTS:
			var item := slot + str(int(gear[slot][i]))
			var series: String = r.gear[slot][int(gear[slot][i])]
			if series not in Gear.Sets.KINDS: return {}
			f.inventory[item] = {"slot":slot, "q":int(equipment.quality), "series":series,
				"job":role if slot == "weapon" else "", "enhance":int(equipment.enhance)}
			d.items[slot] = item
		f.members[id] = d
		m.five = Five.profile(m, f)
		if not m.five.has("gear_effects") or m.five.level_cap < r.level: return {}
		roster.append(m)
		slots[id] = {"visual": Five.Career.form_visual(role, d), "archetype": role}
	return {"slots": slots, "roster": roster, "gear_quality": int(equipment.quality), "gear_rank": int(equipment.enhance)}

static func default_plan(room: Dictionary) -> Dictionary:
	if int(room.get("race_version", RULES.data.race_version)) != int(RULES.data.race_version): return {}
	if not room.get("heroes") is Array or room.heroes.size() != 5: return {}
	if not RULES.data.stages.has(float(room.get("stage", -1))): return {}
	var gear := {"weapon": [0,1,2,3,4], "armor": [0,1,2,3,4], "trinket": [0,1,2,3,4]}
	var team := make_team(room.heroes, gear, int(room.stage))
	if team.is_empty(): return {}
	var initial := Expedition.smart_default_placements(Expedition.map_of(int(room.stage)-1), room.heroes, team.roster, team.slots)
	var cells := []
	for id: String in room.heroes:
		var c: Vector2i = initial[id]
		cells.append([c.x, c.y])
	return {"gear": gear, "cells": cells}

static func formation(room: Dictionary, plan: Dictionary) -> Dictionary:
	if int(room.get("race_version", RULES.data.race_version)) != int(RULES.data.race_version): return {}
	if plan.size() != 2 or not plan.get("gear") is Dictionary or not plan.get("cells") is Array: return {}
	var team := make_team(room.heroes, plan.gear, int(room.stage))
	if team.is_empty() or plan.cells.size() != 5 or not RULES.data.stages.has(float(room.stage)):
		return {}
	var index := int(room.stage)-1
	var board := Expedition.map_of(index)
	var cells := {}
	for i in 5:
		if not plan.cells[i] is Array or plan.cells[i].size() != 2: return {}
		for component: Variant in plan.cells[i]:
			if typeof(component) not in [TYPE_INT, TYPE_FLOAT] or int(component) != component: return {}
		var c := Vector2i(int(plan.cells[i][0]), int(plan.cells[i][1]))
		var id: String = room.heroes[i]
		var kind := Expedition.hero_class_id(id, team.roster, team.slots)
		if c in cells.values() or not Expedition.is_cell_deployable(board, c, kind).ok:
			return {}
		cells[id] = c
	team.cells = cells
	team.stage = index
	# Only the room rules select a skill. A submitted plan cannot change it.
	team.race_ability = RULES.data.tactics[str(index + 1)].ability
	return team

static func preview(room: Dictionary, plan: Dictionary) -> Dictionary:
	var team := formation(room, plan)
	if team.is_empty():
		return {}
	var snapshot := Expedition.preview_deployment_snapshot(team.stage, room.heroes, team.roster, team.cells, team.slots, {"race": true})
	snapshot.gear_quality = team.gear_quality
	snapshot.gear_rank = team.gear_rank
	snapshot.equipment = []
	for i in team.roster.size():
		var effects: Dictionary = team.roster[i].five.gear_effects
		var row := {}
		var kinds := []
		for slot: String in Five.SLOTS:
			kinds.append(RULES.data.gear[slot][int(plan.gear[slot][i])])
		for j in Five.SLOTS.size():
			var slot: String = Five.SLOTS[j]
			var stat: String = Gear.STATS[slot]
			var kind: String = kinds[j]
			row[slot] = {"series":kind, "name":Gear.Sets.book.effects[kind].series_name,
				"stat":stat, "amount":effects.flat[stat], "count":kinds.count(kind), "bp":effects.sets[kind]}
		snapshot.equipment.append(row)
	return snapshot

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
