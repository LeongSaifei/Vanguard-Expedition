extends SceneTree
## Exercise the campaign and compare the exported teaching maps with their laboratory sources.
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Expedition = Setup.Expedition
const Sim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
const Bridges = preload("res://scripts/contracts/map_crossings.gd")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const EquipmentLedger = preload("res://scripts/models/roster/equipment_ledger.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")

const WAVE_SCALE := {
	1: 1.0, 2: 1.08, 3: 1.15, 4: 1.2, 5: 1.0,
	6: 1.34, 7: 1.38, 8: 1.4, 9: 1.0, 10: 1.0,
	11: 1.48, 12: 1.54, 13: 1.49, 14: 1.52, 15: 1.6,
	16: 1.53, 17: 1.56, 18: 1.56, 19: 1.54, 20: 1.6,
	21: 1.61, 22: 1.65, 23: 1.67, 24: 1.58, 25: 1.66,
	26: 1.65, 27: 1.66, 28: 1.69, 29: 1.565, 30: 1.62,
	31: 1.496, 32: 1.433, 33: 1.51, 34: 1.539, 35: 1.489,
	36: 1.586, 37: 1.554, 38: 1.558, 39: 1.575, 40: 1.605,
	41: 1.517, 42: 1.428, 43: 1.499, 44: 1.526, 45: 1.546,
	46: 1.389, 47: 1.472, 48: 1.487, 49: 1.429, 50: 1.321,
	51: 1.45, 52: 1.465, 53: 1.474, 54: 1.449, 55: 1.193,
	56: 1.22, 57: 1.226, 58: 1.193, 59: 1.177, 60: 1.085,
	61: 1.022, 62: 1.092, 63: 1.002, 64: 1.071, 65: 1.092,
	66: 1.071, 67: 1.055, 68: 1.082, 69: 1.124, 70: 1.134,
	71: 0.997, 72: 1.086, 73: 1.056, 74: 1.113, 75: 1.321,
	76: 1.087, 77: 1.034, 78: 1.003, 79: 1.04, 80: 1.298,
	81: 1.066, 82: 0.983, 83: 1.066, 84: 1.03, 85: 1.357,
	86: 2.16, 87: 1.009, 88: 1.066, 89: 1.118, 90: 1.371,
	91: 1.035, 92: 1.009, 93: 1.04, 94: 1.107, 95: 1.53,
	96: 2.4, 97: 1.276, 98: 1.379, 99: 1.106, 100: 1.58,
}

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
	_journey()
	_race()
	_equipment_b1_projection()
	_teaching_maps()
	_legacy_progression()
	_campaign_saves()
	_trial_income()
	_timed_fast_forward()
	_monster_interactions()
	var state := Setup.Five.fresh()
	var party := ["knight", "cleric", "mage", "s11", "ranger"]
	var roster := []
	for id in party:
		var m := Setup.Five.member(id, 10 if id == "s11" else 1)
		m.five = Setup.Five.profile(m, state.five_class)
		roster.append(m)
	for id in Setup.Five.book.heroes:
		var member := Setup.Five.member(id, 1)
		member.five = Setup.Five.profile(member, state.five_class)
		var solo := Setup.build(0, [id], [member], 1, {id: Vector2i.ZERO}, state.slots, {})
		check(solo.ok and solo.placements[0].hero_id == id, "individual identity")
		var stats: Dictionary = solo.placements[0].stats
		# 招募来源保留个人身份，未转职成员共用本职业的技能。
		check(stats.kit_profile.id == member.archetype and stats.kit_profile.job == member.archetype,
			"base kit follows the job for " + id)
		if member.archetype == "cleric":
			check(stats.attack_interval == 1.5 and stats.kit_profile.basic_heal_bp == 7500
				and is_equal_approx(stats.heal_base, stats.damage * 0.75), "individual healing for " + id)
	var layouts := {}
	var duel_layouts := {}
	var skills := {}
	var second_duels := {}
	var waves := 0
	var enemies := 0
	var bridges := 0
	var fixed := 0
	for stage in Expedition.total_stages():
		if stage == 50:
			check([layouts.size(), waves, enemies, bridges, fixed] == [13, 215, 711, 38, 17], "first act coverage")
			check(duel_layouts.size() == 10 and skills.size() == 50, "first act bosses and monster kits")
		var raw: Dictionary = Expedition.template_of(stage).waves[0].enemies[0]
		var scale := float(WAVE_SCALE.get(stage + 1, 1.0))
		if stage == 64:
			var boss_wave: Array = Expedition.template_of(stage).waves.back().enemies
			check(boss_wave[0].boss and boss_wave[0].hp == 14444 and boss_wave[0].dmg == 457, "65 boss has the authored final-wave budget")
		if stage == 65:
			var flank: Array = Expedition.template_of(stage).waves[1].enemies
			check(flank[1].hp == 2007 and flank[1].dmg == 486 and flank[2].dmg == 486, "66 second wave has two equal archer flanks")
		check(Expedition.template_of(stage).scale == scale, "campaign wave scale %d" % (stage + 1))
		var expected := Expedition.encounter_stats(stage, 0, raw, 1.0)
		check(Expedition.encounter_stats(stage, 0, raw, 100.0, true) == expected, "party growth leaves the stage unchanged")
		var map := Expedition.map_of(stage)
		var cells := Expedition.resolve_placements(map, party, roster, state.slots)
		var setup := Setup.build(stage, party, roster, 1, cells, state.slots, {"mage": {"five_oil": true}})
		check(setup.ok, str(stage, setup.errors))
		if not setup.ok:
			break
		check(setup.rules.total_ticks == 36000 and setup.rules.timeout == 600, "whole-stage timer")
		var preview := Expedition.preview_deployment_snapshot(stage, party, roster, cells, state.slots)
		check(preview.wave_seconds == 600.0, "v2 deployment uses whole-stage timer")
		for j in setup.waves[0].enemies.size():
			var foe: Dictionary = setup.waves[0].enemies[j]
			var shown: Dictionary = preview.units[party.size() + j]
			check(shown.armor == foe.stats.armor and shown.damage == foe.stats.damage and shown.hp == foe.stats.hp and shown.class_id == foe.class_id and shown.visual == foe.visual, "enemy preview matches opening wave")
		layouts[map.id] = true
		if Expedition.is_duel(stage):
			duel_layouts[map.id] = true
			if stage >= 50:
				second_duels[map.id] = true
				check(Expedition.layout_id_at(stage - 50) != map.id and Expedition.boss_visual(stage - 50) == Expedition.boss_visual(stage), "new battlefield for returning boss")
			var leader: Dictionary = Expedition.stage_monsters(stage)[0]
			var location := Expedition.map_location(stage, false)
			check(location.enemy_visuals.front() == leader.visual, "boss portrait stays first after adding vanguards")
			check(leader.boss and leader.name == Expedition.boss_title(stage), "the map uses the campaign boss title")
		var rails := Bridges.bridge_guardrail_rects(map)
		check(rails == Bridges.bridge_guardrail_rects(setup.map), "guardrails")
		bridges += int(not rails.is_empty())
		check(setup.map.terrain.size() == int(map.height) and setup.map.deployment == map.deployment, "map")
		var players: Array = setup.placements
		check(players[1].class_id == "priest" and players[1].stats.kit_profile.job == "cleric" and players[1].stats.has("heal_base"), "priest")
		check(not players[2].stats.has("oil") and not players[2].stats.has("tent_level") and players[3].stats.damage != players[4].stats.damage, "independent stats without tent or five_oil")
		for i in party.size():
			var p: Dictionary = roster[i].five
			var s: Dictionary = players[i].stats
			check(s.hp == p.hp and s.damage == p.atk and s.range == p.range and s.armor == p.def, "panel")
		var tiles: Array = Expedition.deployable_cells(map).fixed
		if not tiles.is_empty():
			fixed += 1
			check(not Expedition.is_cell_deployable(map, tiles[0], players[1].class_id).ok, "priest on F")
			check(players[2].fixed, "mage on F")
		if stage + 1 in [5, 10]:
			check(setup.waves.size() == 1 and Expedition.is_duel(stage), "tutorial boss encounter")
		else:
			check(setup.waves.size() >= (3 if Expedition.is_duel(stage) else 4), "multiple formations per stage")
		var formations := {}
		for w in setup.waves.size():
			var shown_wave := Expedition.preview_deployment_snapshot(stage, party, roster, cells, state.slots, {"wave": w})
			check(shown_wave.wave == w and shown_wave.placements == preview.placements, "preview preserves deployment")
			var formation := []
			for slot in setup.waves[w].enemies.size():
				var foe: Dictionary = setup.waves[w].enemies[slot]
				var shown: Dictionary = shown_wave.units[party.size() + slot]
				check(foe.visual == shown.visual and foe.cell == shown.cell and foe.stats.hp == shown.hp
					and foe.stats.damage == shown.damage and foe.stats.armor == shown.armor, "preview matches each wave")
				if foe.is_boss: check(w == setup.waves.size() - 1, "boss appears last")
				formation.append([foe.visual, foe.cell])
			formation.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
			check(not formations.has(formation), "distinct enemy layouts")
			formations[formation] = true
			var sim := Sim.new()
			var errors := sim.start_wave(setup, w)
			check(errors.is_empty(), str(stage, w, errors))
			if errors.is_empty() and not rails.is_empty():
				for rail in rails:
					check(not sim._terrain.segment_clear(rail.get_center(), rail.get_center() + Vector2.ONE * 0.001), "rail interior")
				var knight: Dictionary = sim._units_by_id.p0
				var route: Dictionary = sim._terrain.route_to_attack(knight, sim._units_by_id.e00)
				check(route.reachable, "bridge route")
				var origin: Vector2 = knight.position
				for point: Vector2 in route.path:
					check(sim._terrain.segment_clear(origin, point), "route through rail")
					origin = point
			waves += 1
			var authored: Array = Expedition.template_of(stage).waves[w].enemies
			for i in setup.waves[w].enemies.size():
				var enemy: Dictionary = setup.waves[w].enemies[i]
				var stats: Dictionary = enemy.stats
				enemies += 1
				var turret := stage == 4 and bool(enemy.is_boss)
				if turret:
					var actor: Dictionary = sim._units_by_id[enemy.id]
					check(actor.fixed and actor.boss == "ruin_turret" and not actor.has("ability"), "independent turret weapon")
					check(Expedition.boss_title(stage) == GameText.battle_ui("expedition_provider.ruin_turret"), "turret title")
					check(setup.waves[w].reserves.size() == 2 and sim._units.size() == party.size() + 3, "guards in reserve")
					skills[actor.boss] = Expedition.boss_title(stage)
				elif not skills.has(stats.ability):
					var profile: Dictionary = Expedition.CharacterNames.records[enemy.visual].profile
					check(not profile.trait.is_empty() and not profile.skill_name.is_empty() and not profile.effect.is_empty() and not profile.counter.is_empty(), "codex explains each cast")
					check(not skills.values().has(profile.skill_name), "unique monster skill names")
					_monster_cast(sim, enemy)
					skills[stats.ability] = profile.skill_name
				if enemy.is_boss and not turret:
					check(Expedition.boss_title(stage) == Expedition.CharacterNames.title(enemy.visual), "same boss name in battle and codex")
				check(stats.hp == authored[i].hp * scale and stats.damage == authored[i].dmg * scale, "fixed wave stats")
				var expected_armor := 3 * floori(stage / 5.0) + (4 if authored[i].get("boss", false) else 0)
				check(stats.armor == expected_armor and sim._units_by_id[enemy.id].armor == expected_armor, "regional armor reaches combat")
				check(stats.move_speed > 0 and stats.first > 0 and stats.cooldown > 0, "monster clock")
				if turret:
					check(stats.ruin_turret and not stats.has("ability"), "no inherited mushroom skill")
				else:
					check(sim._units_by_id[enemy.id].ability == stats.ability, "bound combat profile")
	print([layouts.size(), waves, enemies, bridges, fixed])
	check([layouts.size(), waves, enemies, bridges, fixed] == [23, 490, 1789, 84, 43], "campaign coverage")
	check(duel_layouts.size() == 14 and second_duels.size() == 10 and skills.size() == 51, "boss arenas and monster kits")
	_rogue_weapon_hits()
	_gear_recovery()
	_hero_kits()
	_hit_energy()
	for sample in range(1, 11):
		var trial := effect_trial(sample)
		check(trial.ok, "effect %d %s" % [sample, trial.result])
	_progression()
	_star_exit_and_pool()
	_hero_attributes()

	_trinket_costs()
	_fixed_skill_tiers()
	_progression_skills()
	_fresh_party()
	_save_compatibility()
	_settlement()
	_reward_preview_and_report()
	_aptitude_trial_income()
	_deployment()
	_playback(party, roster, state.slots)
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _race() -> void:
	const Race = preload("res://scripts/models/expedition/race.gd")
	var catalog := Race.catalog()
	check(catalog.heroes.size() == 25 and catalog.jobs.size() == 5, "race uses all five classes")
	var ids := ["rogue", "knight", "mage", "ranger", "cleric"]
	var room := {"heroes": ids, "seed": 31, "stage": 17}
	var plan := Race.default_plan(room)
	var team := Race.formation(room, plan)
	var r: Dictionary = Race.RULES.data
	check(int(r.quality) == 3, "race config uses q=3 for purple gear")
	check(r.has("enhance") and int(r.enhance) == 4, "race config retains r.enhance")
	var growth: Dictionary = Setup.Five.book.growth
	var n := int(r.level) - 1
	var active_sets := ["atk", "armor", "skill", "normal", "received"]
	var hp_growth := 1.0 + float(growth.hp[0]) * n + float(growth.hp[1]) * n * n
	var atk_growth := 1.0 + float(growth.atk[0]) * n + float(growth.atk[1]) * n * n
	# Skill points no longer grant unconditional panel multipliers.
	for i in ids.size():
		var hero: Dictionary = team.roster[i]
		var p: Dictionary = hero.five
		var h: Dictionary = Setup.Five.book.heroes[p.base_handler]
		var role := Setup.Five.job(ids[i])
		var base_def := int(h.armor) + floori(n / 10.0) * int(Setup.Five.book.roles[role].armor_step)
		check(p.template_id == ids[i] and p.branch_id == r.builds[ids[i]].branch
			and p.id == Setup.Five.Career.DATA.data.kits[p.branch_id].handler and p.branch_passive,
			"race resolves the career without replacing the member identity")
		check(hero.level == 55 and p.breaks == 2 and p.quality == 3 and p.tech == 1 and p.ult == 0
			and p.paths == [0,0] and p.level_cap >= hero.level and p.weapon == -1 and p.armor == -1 and p.trinket == -1 and not p.has("tent"),
			"second breakthrough opens specialization, ultimate remains locked")
		var effects: Dictionary = p.gear_effects
		var interval := Setup.Priest.INTERVAL if role == "cleric" else float(h.interval)
		check(effects.flat == {"atk":66,"hp":660,"armor":66} and is_zero_approx(p.ti)
			and is_equal_approx(float(p.interval), interval) and is_equal_approx(float(Setup._stats(hero, role, {}).attack_interval), interval),
			"race uses purple +4 series gear and shows the actual combat interval")
		var expected_sets := Race.Gear.Sets.zero()
		if active_sets[i] != "": expected_sets[active_sets[i]] = 280
		check(effects.sets == expected_sets, "race activates only the equipped sets")
		var attack_set := 1.028 if i == 0 else 1.0
		var armor_set := 1.028 if i == 1 else 1.0
		check(p.hp == roundi(float(h.hp) * hp_growth * 1.045 + 660)
			and p.atk == roundi((float(h.atk) * atk_growth * 1.045 + 66) * attack_set),
			"race HP/ATK include exactly one set of aptitude and +4 gear modifiers")
		check(p.def == roundi((base_def * 1.045 + 66) * armor_set), "race armor matches campaign projection")
	var swapped := plan.duplicate(true)
	swapped.gear.trinket = [0,1,3,2,4]
	var equipped := Race.formation(room, swapped)
	var info: Dictionary = Race.preview(room, swapped).equipment[2].weapon
	check(equipped.roster[2].five.gear_effects.sets.skill == 400 and info.count == 3 and info.bp == 400
		and team.roster[2].five.gear_effects.sets.skill == 280, "swapping into a three-piece set updates preview and combat only for that plan")
	check(Race.make_team(["u1_rogue", "knight", "mage", "ranger", "cleric"], plan.gear).is_empty(), "race rejects individual member keys")
	var invalid := plan.duplicate(true)
	invalid.gear.weapon[0] = invalid.gear.weapon[1]
	check(Race.formation(room, invalid).is_empty(), "race rejects duplicate gear")
	invalid = plan.duplicate(true)
	invalid.gear.trinket = [0, 1, 2, 3, 5]
	check(Race.formation(room, invalid).is_empty(), "race rejects gear outside the shared pool")
	invalid = plan.duplicate(true)
	invalid.cells[1] = invalid.cells[0]
	check(Race.formation(room, invalid).is_empty(), "race rejects two heroes on one tile")
	var forged := plan.duplicate(true)
	forged.branch_id = "rogue.b"
	check(Race.formation(room, forged).is_empty(), "a player plan cannot override the common character build")
	var probe := Setup.build(team.stage, ids, team.roster, room.seed, team.cells, team.slots, {}, {}, team.race_ability)
	var battle := Sim.new()
	check(battle.start_wave(probe, 0).is_empty() and battle.class_combat.progression, "race uses progression mitigation")
	var recipient: Dictionary = battle._units_by_id.p0
	recipient.armor = 50.0
	recipient.first_hit_guard = false
	var damage := battle._damage_amount({"source_id":"e00", "kind":"melee", "amount":100.0}, recipient)
	check(is_equal_approx(damage, 100.0 * (1.0 - 0.7 * 50 / 150)), "race applies the same per-hit armor curve")
	var score := Race.run(room, plan)
	check(score.clear and score.ticks == score.splits.reduce(func(a: int, b: int) -> int: return a+b, 0)
		and score == Race.run(room, plan.duplicate(true)), "race scores active ticks identically")
	var boards := {}
	var names := {}
	room.heroes = ["rogue", "knight", "knight3", "ranger", "cleric"]
	check(catalog.maps.keys() == ["17", "19", "20", "21", "22", "24", "12", "15", "26", "33", "86", "96"], "race pool")
	for number: float in Race.RULES.data.stages:
		room.stage = int(number)
		var formation := Race.default_plan(room)
		var preview := Race.preview(room, formation)
		boards[preview.map.id] = true
		names[preview.map.name] = true
		var tactic: Dictionary = catalog.rules.tactics[str(room.stage)]
		check(catalog.maps[str(room.stage)] == preview.map.name and not tactic.hint.is_empty(), "race preview names and skill hints")
		team = Race.formation(room, formation)
		var late := int(number) in [86, 96]
		var expected := 134 if late else 66
		check(preview.gear_quality == (4 if late else 3) and preview.gear_rank == (6 if late else 4)
			and team.roster.all(func(m: Dictionary) -> bool:
				return m.five.quality == 3 and m.five.level == 55 and m.five.tech == 1 and m.five.gear_effects.flat == {"atk":expected, "hp":10*expected, "armor":expected}),
			"map selects a shared loadout without changing the character build")
		var setup := Setup.build(team.stage, room.heroes, team.roster, room.seed, team.cells, team.slots, {}, {}, team.race_ability)
		var pve := Setup.build(team.stage, room.heroes, team.roster, room.seed, team.cells, team.slots, {})
		var expected_waves: Array = pve.waves.duplicate(true)
		var original: Array = Expedition.template_of(team.stage).waves
		for wave in expected_waves.size():
			for j in expected_waves[wave].enemies.size():
				var raw: Dictionary = original[wave].enemies[j]
				var stats: Dictionary = expected_waves[wave].enemies[j].stats
				stats.hp = float(raw.hp)
				stats.damage = float(raw.dmg)
				if wave == 0:
					var shown: Dictionary = preview.units[room.heroes.size() + j]
					check(shown.hp == stats.hp and shown.damage == stats.damage, "race preview uses tournament stats")
		check(pve.race_ability.is_empty() and expected_waves == setup.waves and pve.placements == setup.placements,
			"race preserves heroes, layout and skills without the campaign difficulty multiplier")
		check(_race_cast(setup, int(number)), "race signature targeting on stage %d" % int(number))
		check(preview.placements.size() == 5 and preview.waves == Expedition.wave_count(int(number)-1), "race deploys on production maps")
	check(boards.size() == 12 and names.size() == 12, "race has twelve distinct named boards")
	room.stage = 17
	for retired in [1, 2]:
		room.race_version = retired
		check(Race.formation(room, plan).is_empty(), "never replay an old room with the new combat rules")


# A lone vanguard, three clustered heroes (one on a post), and a distant decoy.
func _race_cast(setup: Dictionary, stage: int) -> bool:
	var wave := 1 if stage in [19, 26] else 0
	if Expedition.is_duel(stage - 1): wave = setup.waves.size() - 1
	var sim := Sim.new()
	if not sim.start_wave(setup, wave).is_empty():
		return false
	var pos := [Vector2(3.5, 3.5), Vector2(4.5, 1.5), Vector2(4.5, 0.5), Vector2(5.5, 1.5), Vector2(1.5, 6.5)]
	for i in pos.size():
		var hero: Dictionary = sim._units_by_id["p%d" % i]
		hero.position = pos[i]
		hero.fixed = i == 3
		hero.damage = 200 if i == 2 else 100
		hero.hp = hero.max_hp * (0.25 if i == 3 else 1.0)
	var actor := {}
	var stalker := {}
	for unit: Dictionary in sim._units_by_id.values():
		if unit.get("ability") == setup.race_ability:
			actor = unit
			unit.hp = 1
		if unit.get("ability") == "rift_stalker":
			stalker = unit
	if actor.is_empty():
		return false
	actor.position = Vector2(4.5, 3.5)
	actor.hp = actor.max_hp * (0.5 if stage == 15 else 1.0)
	var hits := []
	sim._monster_skills.step([actor], roundi(actor.first * 60), hits)
	sim._monster_skills.step([actor], actor.skill_due, hits)
	var targets := hits.map(func(hit: Dictionary) -> String: return hit.target_id)
	match stage:
		20: return targets.size() == 3 and targets.has("p1") and targets.has("p2") and targets.has("p3")
		24: return targets.has("p4")
		15: return targets.has("p3") and not targets.has("p4")
		26: return not stalker.is_empty() and sim.class_combat.shield_total(stalker) > 0
	var first := {17: "p0", 19: "p4", 21: "p0", 22: "p2", 12: "p1", 33: "p1", 86: "p3", 96: "p3"}
	return not targets.is_empty() and targets[0] == first[stage]


func _equipment_b1_projection() -> void:
	const E = preload("res://scripts/models/roster/equipment_rules.gd")
	const Race = preload("res://scripts/models/expedition/race.gd")
	# 1. Legacy q mapping and gift_q contract (single mapping, invalid -> -1)
	check(E.legacy_q(0) == 0 and E.legacy_q(1) == 2 and E.legacy_q(2) == 3, "B1 legacy_q maps 0/1/2 -> 0/2/3")
	check(E.legacy_q(-1) == -1 and E.legacy_q(3) == -1 and E.legacy_q(4) == -1, "B1 legacy_q rejects out-of-range")
	check(E.gift_q(5) == 0 and E.gift_q(15) == 0 and E.gift_q(25) == 2 and E.gift_q(35) == 2 and E.gift_q(45) == 3,
		"B1 gift_q maps milestone stages 5/15/25/35/45 -> 0/0/2/2/3")
	check(E.gift_q(1) == -1 and E.gift_q(10) == -1 and E.gift_q(50) == -1, "B1 gift_q rejects non-gift stages")
	# 2. Cost & refund independent arithmetic checks (no free fallbacks on invalid inputs)
	check(E.craft_cost("weapon", 4).is_empty(), "B1 gold gear cannot be crafted")
	check(E.enhance_cost("weapon", 2, 10).is_empty(), "B1 +10 has no further enhance cost")
	check(E.refund("invalid", 0, 0).is_empty() and E.refund("weapon", 5, 0).is_empty() and E.refund("weapon", 0, 11).is_empty(),
		"B1 invalid refund inputs return empty dict")
	var blue_w_cum := E.cumulative("weapon", 2, 10)
	check(int(blue_w_cum.gold) == 6000 and int(blue_w_cum.material) == 600,
		"B1 blue weapon +10 cumulative invest is 6000 gold / 600 iron")
	var blue_w_ref := E.refund("weapon", 2, 10)
	check(int(blue_w_ref.gold) == 5490 and int(blue_w_ref.material) == 557
		and int(blue_w_ref.purple) == 0 and int(blue_w_ref.gold_mat) == 0,
		"B1 blue weapon +10 refund is 5490 gold / 557 iron")
	var purple_ref := E.refund("armor", 3, 0)
	var gold_ref := E.refund("trinket", 4, 0)
	check(int(purple_ref.purple) == 9 and int(gold_ref.gold_mat) == 1,
		"B1 purple mat 10 refunds 9 and gold mat 1 refunds 1")
	# 3. Same-template equipment transfer, +0/+10, no-weapon, focus energy, cleric aid, and combat invariance
	var state := Setup.Five.fresh()
	var f := {"members": {}, "inventory": {}, "buildings": {"fire": 10}}
	var uid_a := Setup.Five.add_individual(state, "rogue")
	var uid_b := Setup.Five.add_individual(state, "rogue")
	var d_a := Setup.Five.development(55)
	var d_b := Setup.Five.development(55)
	d_a.merge(Setup.Five.Career.initial(d_a, "rogue", "rogue"))
	d_b.merge(Setup.Five.Career.initial(d_b, "rogue", "rogue"))
	f.inventory["w_plus10"] = {"slot": "weapon", "q": 3, "style": 0, "job": "rogue", "gift": false, "locked": false, "enhance": 10}
	f.inventory["a_plus0"] = {"slot": "armor", "q": 0, "style": 0, "job": "", "gift": false, "locked": false, "enhance": 0}
	f.inventory["t_focus"] = {"slot": "trinket", "q": 4, "style": 0, "job": "", "gift": false, "locked": false, "enhance": 10}
	d_a.items = {"weapon": "w_plus10", "armor": "a_plus0", "trinket": "t_focus"}
	d_b.items = {"weapon": "", "armor": "", "trinket": ""}
	f.members[uid_a] = d_a
	f.members[uid_b] = d_b
	var m_a := Setup.Five.member(uid_a, 55)
	var m_b := Setup.Five.member(uid_b, 55)
	var h: Dictionary = Setup.Five.book.heroes.rogue
	var growth: Dictionary = Setup.Five.book.growth
	var n := 54
	var hp_growth := 1.0 + float(growth.hp[0]) * n + float(growth.hp[1]) * n * n
	var atk_growth := 1.0 + float(growth.atk[0]) * n + float(growth.atk[1]) * n * n
	var base_def := int(h.armor) + floori(n / 10.0) * int(Setup.Five.book.roles.rogue.armor_step)
	var p_a := Setup.Five.profile(m_a, f)
	var p_b := Setup.Five.profile(m_b, f)
	check(p_a.atk == roundi(float(h.atk) * atk_growth * (1.0 + 0.18))
		and p_a.hp == roundi(float(h.hp) * hp_growth * (1.0 + 0.04))
		and int(p_a.def) == base_def + 2
		and is_equal_approx(float(p_a.ti), 16.0),
		"B1 +10 purple weapon, +0 white armor, +10 gold focus trinket match independent math")
	check(p_b.atk == roundi(float(h.atk) * atk_growth)
		and p_b.hp == roundi(float(h.hp) * hp_growth)
		and int(p_b.def) == base_def and p_b.weapon == -1 and p_b.armor == -1 and p_b.trinket == -1,
		"B1 bare same-template individual stays unequipped without weapon")
	# Transfer weapon & trinket from A to B
	d_a.items.weapon = ""
	d_a.items.trinket = ""
	d_b.items.weapon = "w_plus10"
	d_b.items.trinket = "t_focus"
	var p_a2 := Setup.Five.profile(m_a, f)
	var p_b2 := Setup.Five.profile(m_b, f)
	check(p_a2.atk == p_b.atk and p_b2.atk == p_a.atk and is_equal_approx(float(p_b2.ti), 16.0)
		and is_equal_approx(float(p_a2.ti), 0.0),
		"B1 transferring weapon and trinket swaps stats cleanly between same-template individuals")
	# Test energy on both sides of the third breakthrough.
	m_b.five = Setup.Five.profile(m_b, f)
	check(Setup._stats(m_b, "rogue", {}).initial_energy == 0, "focus does not unlock an ultimate")
	m_b.level = 61
	d_b.breaks = 3
	d_b.branch_id = "rogue.a"
	d_b.has_specialized = true
	m_b.five = Setup.Five.profile(m_b, f)
	var m_cleric := Setup.Five.member("cleric", 55)
	var d_c := Setup.Five.development(55)
	d_c.merge(Setup.Five.Career.initial(d_c, "cleric", "cleric"))
	f.inventory["t_aid"] = {"slot": "trinket", "q": 3, "style": 2, "job": "", "gift": false, "locked": false, "enhance": 4}
	d_c.items = {"weapon": "", "armor": "", "trinket": "t_aid"}
	f.members["cleric"] = d_c
	m_cleric.five = Setup.Five.profile(m_cleric, f)
	var cells := Expedition.resolve_placements(Expedition.map_of(19), [uid_b, "cleric"], [m_b, m_cleric], state.slots)
	var setup := Setup.build(19, [uid_b, "cleric"], [m_b, m_cleric], 7, cells, state.slots, {})
	check(setup.ok, "B1 v14 projection enters V2Setup cleanly")
	if setup.ok:
		var sim := Sim.new()
		check(sim.start_wave(setup, 0).is_empty(), "B1 sim starts wave cleanly")
		var u_rogue: Dictionary = sim._units_by_id.p0
		var u_cleric: Dictionary = sim._units_by_id.p1
		var expected_energy := int(Setup.Five.book.roles.rogue.energy[0]) + 16.0
		check(is_equal_approx(float(sim.class_combat.actors.p0.energy), expected_energy),
			"B1 focus trinket opening energy equals base + independent ti")
		check(is_equal_approx(float(u_cleric.aid_given_pct), 11.5)
			and is_equal_approx(float(u_cleric.attack_interval), 1.5),
			"B1 cleric purple +4 aid trinket yields 11.5% outgoing aid and keeps fixed 1.5s interval")
		# Armor input stays independent of quality. The campaign uses per-hit mitigation.
		u_rogue.armor = 100.0
		var test_hit := {"source_id": "e00", "amount": 100.0, "kind": "melee"}
		check(is_equal_approx(sim._damage_amount(test_hit, u_rogue), 65.0),
			"campaign: 100 raw vs 100 armor leaves 65 damage")
	# Check each career preset through the same five-member projection used for a match.
	var roles := ["rogue", "knight", "mage", "cleric", "ranger"]
	var preset_ok := true
	var unique := {}
	var catalog := Race.catalog()
	for k in 5:
		var group := []
		for role_name: String in roles:
			group.append(Setup.Five.book.roles[role_name].ids[k])
		var g_plan := Race.default_plan({"heroes": group, "seed": 11, "stage": 17})
		var g_team := Race.make_team(group, g_plan.gear)
		if g_team.is_empty() or g_team.roster.size() != 5:
			preset_ok = false
			break
		for m: Dictionary in g_team.roster:
			var p: Dictionary = m.five
			var build: Dictionary = Race.RULES.data.builds[m.id]
			var talents := Race.Talents.project(p)
			var cue: String = Setup.Five.book.heroes[p.base_handler].skill_cues.tech
			check(catalog.heroes[m.id].duty == cue and catalog.heroes[m.id].branch == Setup.Five.book.heroes[p.id].duty,
				"ban preview reflects the base technique and branch for " + m.id)
			check(Race.Talents.validate(p).is_empty() and talents.spent == talents.total and talents.available == 0
				and talents.pools.size() == 4 and talents.pools.passive.unlocked and not talents.pools.ult.unlocked,
				"valid independent talent budgets for " + m.id)
			check(p.talent_effects == talents.effects and p.talent_ranks == Race._member_build(m.id).talent_ranks,
				"career talent choices enter battle for " + m.id)
			unique[p.branch_id + "/" + build.choice] = true
			if p.gear_effects.flat != {"atk":66,"hp":660,"armor":66} or p.level_cap < p.level:
				preset_ok = false
				break
	check(unique.size() == 25, "each ban removes a distinct playable build")
	check(preset_ok, "Race.make_team syncs all 25 heroes with q=3 +4 preset")


func _monster_cast(sim: Sim, enemy: Dictionary) -> void:
	var actor: Dictionary = sim._units_by_id[enemy.id]
	var player: Dictionary = sim._units_by_id.p0
	var original: Vector2 = actor.position
	actor.position = player.position + Vector2.RIGHT * 0.8
	var hits := []
	var tick := roundi(actor.first * 60)
	var windup := 72 if enemy.is_boss else 36
	sim._monster_skills.step([actor], tick - 1, hits)
	check(not actor.has("skill_start"), "no premature windup")
	sim._monster_skills.step([actor], tick, hits)
	var preview := {}
	sim._monster_skills.snapshot(actor, preview, tick + windup / 2)
	check(is_equal_approx(preview.skill_charge, 0.5), "windup is visible in playback")
	sim._monster_skills.step([actor], tick + windup, hits)
	check(actor.get("skill_casts", 0) == 1 and actor.skill_due == tick + roundi(actor.cooldown * 60), "first release and cooldown")
	if actor.ability == "infiltrator":
		check(hits.size() == 1 and hits[0].target_id == player.id, "nearest player receives the ambush")
	if actor.ability == "pit_lord":
		var first_count := hits.size()
		actor.hp = actor.max_hp * 0.5
		hits.clear()
		sim._monster_skills.step([actor], actor.skill_due, hits)
		sim._monster_skills.step([actor], actor.skill_due, hits)
		check(hits.size() > first_count, "half-health fire rain adds a second circle")
	tick = actor.skill_due
	sim._monster_skills.step([actor], tick, hits)
	sim.class_combat.control(actor, "silence", 4)
	var casts: int = actor.skill_casts
	sim._monster_skills.step([actor], tick + windup, hits)
	check(actor.skill_casts == casts and not actor.has("skill_start"), "silence interrupts the release")
	actor.position = original


func _monster_interactions() -> void:
	var sim := Sim.new()
	var state := Setup.Five.fresh()
	var archer := Setup.Five.member("ranger", 1)
	archer.five = Setup.Five.profile(archer, state.five_class)
	var setup := Setup.build(0, ["ranger"], [archer], 1, {"ranger": Vector2i.ZERO}, state.slots, {})
	check(sim.start_wave(setup, 0).is_empty(), "mixed campaign wave starts")
	var foe: Dictionary = sim._units_by_id.e00
	var target: Dictionary = sim._units_by_id.p0
	foe.position = target.position + Vector2.RIGHT * 0.8
	var start := roundi(foe.first * 60)
	var hits := []
	sim._monster_skills.step([foe], start, hits)
	sim.class_combat.control(foe, "stun", 0.1)
	sim._monster_skills.step([foe], start + 1, hits)
	check(not foe.has("skill_start") and foe.skill_due == start + roundi(foe.cooldown * 60), "short stun cancels windup without refunding cooldown")
	sim.class_combat.clear_tag(foe, "stun")
	sim._monster_skills.step([foe], start + 36, hits)
	check(hits.is_empty() and not foe.has("skill_start") and not foe.has("skill_casts"), "interrupted cast stays cancelled")
	sim.class_combat.shield(foe, foe, 10, 4, "monster")
	var visible := false
	for unit: Dictionary in sim.snapshot().units:
		if unit.id == foe.id:
			visible = is_equal_approx(float(unit.get("shield", 0)), 10.0)
	check(visible, "monster shield projected once through v2")
	sim.class_combat.tag(foe, "deflect", 3)
	var arrow := {"source_id": target.id, "target_id": foe.id, "amount": 100.0, "kind": "arrow"}
	var strike := sim._damage_amount(arrow, foe)
	var raw := 0.55 * float(Setup.Five.book.heroes.ranger.basic_pct)
	check(is_equal_approx(strike, raw * 100.0 / (100.0 + foe.armor) - 10.0), "deflection, armor and monster shield each apply once")
	_monster_targeting()


func _monster_targeting() -> void:
	var party := ["knight", "ranger", "mage"]
	var state := Setup.Five.fresh()
	var roster := []
	for id: String in party:
		var member := Setup.Five.member(id, 1)
		member.five = Setup.Five.profile(member, state.five_class)
		roster.append(member)
	var cells := Expedition.resolve_placements(Expedition.map_of(0), party, roster, state.slots)
	var setup := Setup.build(0, party, roster, 1, cells, state.slots, {})
	var sim := Sim.new()
	check(sim.start_wave(setup, 0).is_empty(), "start target selection fixture")
	var units := sim._units_by_id
	var actor: Dictionary = units.e00
	actor.position = Vector2(4.5, 3.5)
	units.p0.position = Vector2(3.5, 3.5)
	units.p1.position = Vector2(4.5, 4.8)
	units.p2.position = Vector2(0.5, 0.5)
	units.p1.hp = units.p1.max_hp * 0.3
	units.p2.hp = 1
	var cc := sim.class_combat
	cc.tag(units.p1, "breach", 3, 10)
	cc.tag(units.p1, "chill", 3, 0.35)
	cc.shield(units.p0, units.p1, 10, 3, "test")
	var hits := []
	for ability: String in ["scout", "crab_brute", "mire_fiend", "sawblade_scamp", "brimstone_demon"]:
		actor.ability = ability
		actor.skill_due = 0
		hits.clear()
		sim._monster_skills.step([actor], 0, hits)
		sim._monster_skills.step([actor], actor.skill_due, hits)
		check(not hits.is_empty() and hits[0].target_id == "p1", "prefer vulnerable targets in reach: " + ability)
	check(cc.constrained(units.p1), "breach sets up the crab stun")
	var ally: Dictionary = units.e01
	var wounded := ally.duplicate()
	wounded.id = "other"
	wounded.hp = 1
	units.p1.target_id = ally.id
	check(sim._monster_skills._shield_target(actor, [wounded, ally], [units.p1]).id == ally.id, "protect the archer target first")
	units.p1.target_id = ""
	check(sim._monster_skills._shield_target(actor, [wounded, ally], [units.p1]).id == wounded.id, "protect the wounded ally otherwise")
	check(Setup.Five.next_style("trinket", 0, "cleric") == 2 and Setup.Five.next_style("trinket", 2, "cleric") == 0, "priest skips attack-speed style")


func _progression() -> void:
	var model := Model.new()
	var state := Setup.Five.fresh()
	# Pre-guide saves keep camp-based party capacity.
	state.camp_hub.erase("guide_tasks")
	var left := ["rogue", "cleric", "knight", "ranger", "mage"]
	var right := ["s7", "s8", "s9", "s10", "s11"]
	state.roster.clear()
	for id in left + right:
		state.roster.append(Setup.Five.member(id, 1))
		state.five_class.members[id] = Setup.Five.development(1)
	model.state = state
	model.sync_profiles()
	var first := Provider.new(model, 0)
	var second := Provider.new(model, 1)
	first.stage_index = 0
	second.stage_index = 0
	var prior := {}
	for fire in range(1, 11):
		state.camp = fire
		state.five_class.buildings.fire = fire
		var cap: int = [3,3,4,4,5,5,5,5,5,5][fire - 1]
		var levels := 100
		check(model.party_cap() == cap, "fire %d seats" % fire)
		for breaks in 5:
			check(Setup.Five.level_cap(fire, breaks) == mini(levels, 20 + 20 * breaks), "fire and breakthrough limits")
		state.party = left.slice(0, cap)
		state.party_b = right.slice(0, cap)
		var cells := first._saved_placements_for_stage()
		check(first._formation_gate(cells).ok and second._formation_gate(second._saved_placements_for_stage()).ok, "independent team caps")
		for id in prior:
			check(cells[id] == prior[id], "upgrading fire preserves deployment")
		if fire == 1:
			var old: Vector2i = cells.rogue
			cells.rogue = cells.knight
			cells.knight = old
		PartyRosterRules.set_formation_for_map(model, first._current_map_id(), cells)
		prior = cells
	state.party = ["rogue"]
	check(first.can_start(0).ok and first._formation_gate(first._saved_placements_for_stage()).ok, "one hero is sufficient")
	state.party_b = ["rogue"]
	check(not first.can_start(0).ok and not second.can_start(0).ok, "overlapping parties rejected")
	first.request_start()
	check(not first.run.active(), "cross-team duplicate cannot start")
	state.party_b = []
	state.party = ["rogue", "rogue"]
	check(not first.can_start(0).ok, "same hero cannot fill two seats")
	state.party = left.duplicate()
	state.camp = 1
	state.five_class.buildings.fire = 1
	model.restore_state(model.export_state())
	check(model.state.party == left, "restore keeps an over-cap five-class formation")
	var gate := first.can_start(0)
	check(not gate.ok and gate.reason.contains("5") and gate.reason.contains("3"), "size and cap shown")
	first.request_start()
	check(not first.run.active() and model.state.party == left, "over-cap start never trims party")
	model.state.party = ["rogue","cleric"]
	var dev: Dictionary = model.state.five_class.members.rogue
	dev.copies = 3
	dev.items.weapon = "test_weapon"
	var test_weapon := {"slot":"weapon", "style":0, "q":2}
	EquipmentLedger.initialize(test_weapon)
	model.state.five_class.inventory.test_weapon = test_weapon
	model.sync_profiles()
	var profile: Dictionary = model.member_by_id("rogue").five
	var preview := Expedition.preview_deployment_snapshot(0, model.state.party, model.state.roster, {}, model.state.slots)
	first.request_start()
	check(first.run.active(), "under-cap start")
	if first.run.active():
		var unit: Dictionary = first.run._setup.placements[0].stats
		var priest: Dictionary = first.run._setup.placements[1].stats
		check(unit.hp == profile.hp and unit.armor == profile.def and unit.damage == profile.atk and unit.range == profile.range and unit.attack_interval == profile.interval, "exact panel stats")
		check(preview.units[0].armor == unit.armor and preview.units[0].damage == unit.damage, "preview matches input")
		var healer: Dictionary = model.member_by_id("cleric").five
		check(priest.attack_interval == 1.5 and priest.attack_interval == healer.interval
			and is_equal_approx(priest.heal_base, healer.atk * healer.basic_heal_bp / 10000.0), "priest uses displayed interval and career healing")
		var damage := float(unit.damage)
		test_weapon.enhance = 6
		model.sync_profiles()
		check(first.run._setup.placements[0].stats.damage == damage, "live stats frozen")
		first.abort_run()
		first.request_start()
		check(first.run.active() and first.run._setup.placements[0].stats.damage == model.member_by_id("rogue").five.atk and first.run._setup.placements[0].stats.damage > damage, "next run samples new stats")
		first.abort_run()


func _save_compatibility() -> void:
	const Store = preload("res://scripts/services/save_store.gd")
	const Switch = preload("res://scripts/models/expedition/core_switch.gd")
	for version in range(5, Store.CURRENT_VERSION + 1):
		var fixture := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version)
		var migrated := Store.validate(JSON.parse_string(fixture))
		check(not migrated.is_empty(), "migrate v%d" % version)
		if migrated.is_empty():
			continue
		var legacy := Model.new()
		legacy.restore_state(migrated)
		var old: Dictionary = legacy.state
		check(old.party == migrated.party and old.party_b == migrated.party_b and old.cleared == migrated.cleared, "v%d retains teams and clears" % version)
		var cells := Expedition.smart_default_placements(Expedition.map_of(0), old.party, old.roster, old.slots)
		var setup := Setup.build(0, old.party, old.roster, 1, cells, old.slots, {})
		check(setup.ok, "v%d can enter v2 without converting progression" % version)

	var overrides := ["DUELIST_BATTLE_TEST", "DUELIST_BATTLE_CORE"]
	var original := {}
	for key in overrides:
		if OS.has_environment(key):
			original[key] = OS.get_environment(key)
	OS.set_environment(overrides[0], "1")
	for mode in ["legacy", " Legacy ", "v2", ""]:
		OS.set_environment(overrides[1], mode)
		var path := Switch.save_path(Store.DEFAULT_PATH)
		check(path == ("user://battle_test_legacy.json" if mode in ["legacy", " Legacy "] else "user://battle_test_v2.json"), "isolated test save " + mode)
	OS.unset_environment(overrides[0])
	check(Switch.save_path(Store.DEFAULT_PATH) == Store.DEFAULT_PATH, "normal save path")
	for key in overrides:
		if original.has(key):
			OS.set_environment(key, original[key])
		else:
			OS.unset_environment(key)

	var model := Model.new()
	model.state.party = ["rogue"]
	model.state.party_b = ["ranger"]
	model.state.camp_hub.guide_tasks.skip_all = true
	model.five_victory(0, 1, 0, true)
	model.five_victory(0, 1, 1, false)
	var f: Dictionary = model.state.five_class
	f.repeats = 5
	f.uses = [1, 2]
	for index in range(1, 10): model.five_victory(Expedition.region_of(index), Expedition.stage_of(index), 0, false)
	for team in 2:
		var certs = preload("res://scripts/models/expedition/certificates.gd")
		var cell: Vector2i = Expedition.deployable_cells(Expedition.map_of(team)).all[0]
		certs.record(f, team, certs.freeze(f, team, {model.party_of(team)[0]:cell}), 90.0)
		model.dispatch(team, team)
	var saved := model.export_state()
	var store := Store.new("user://campaign-roundtrip-%d.json" % Time.get_ticks_usec())
	check(store.write(saved) == OK, "persist split teams and completed stage")
	var loaded := Store.new(store.path).read()
	check(not loaded.is_empty(), "read campaign from disk")
	if loaded.is_empty():
		return
	var restored := Model.new()
	restored.restore_state(loaded)
	var state: Dictionary = restored.state
	check(state.party == saved.party and state.party_b == saved.party_b, "two parties survive disk roundtrip")
	check(state.cleared == saved.cleared and state.gold == saved.gold and state.wins == saved.wins, "loading never replays clear")
	check(state.five_class.uses == [1, 2] and state.five_class.clock.wins.map(func(n): return int(n)) == f.clock.wins, "oil and daily quota survive")
	var idle_start := int(state.last_seen)
	var before_xp := {}
	for id in ["rogue", "ranger"]:
		before_xp[id] = Setup.Five.total_xp(restored.member_by_id(id).level) + state.five_class.members[id].xp
	check(state.five_class.assignments == [0, 1], "both assignments persist until offline settlement")
	# 两队各用 90 秒首通。每队每小时 10 个人经验、200 手札，通关加成均为 6/90。
	var before_books := int(state.five_class.handbooks)
	restored.apply_offline(idle_start + 900)
	check(state.five_class.handbooks == before_books + 106, "two certified teams each grant 53 books in 900 seconds")
	for id in before_xp:
		var current := Setup.Five.total_xp(restored.member_by_id(id).level) + int(state.five_class.members[id].xp)
		var team := 0 if id == "rogue" else 1
		check(current == before_xp[id] + 2 and is_equal_approx(state.five_class.clock.xp[team], 2.0 / 3.0), "certified XP plus remainder " + id)
		check(is_equal_approx(state.five_class.team_books[team], 1.0 / 3.0), "certified handbook remainder " + id)
	check(state.five_class.assignments == [0, 1], "offline preserves both certified runs")
	check(state.cleared == saved.cleared and state.wins == saved.wins, "offline cannot award first clear")
	var after: Dictionary = state.five_class.members.duplicate(true)
	restored.apply_offline(idle_start + 900)
	check(state.five_class.members == after, "no repeated offline XP")
	check(state.five_class.handbooks == before_books + 106, "no repeated offline handbooks")
	var gold := int(state.gold)
	var reward := restored.five_victory(0, 1, 0, false)
	check(reward.gold == 0 and state.gold == gold and not reward.get("oil_drop", false), "reloaded victory is sixth repeat, no first gold or oil drop")
	DirAccess.remove_absolute(store.path)


func _settlement() -> void:
	var model := Model.new()
	model.state = Setup.Five.fresh()
	model.state.unlocked = 2
	var f: Dictionary = model.state.five_class
	f.uses[0] = 2
	var provider := Provider.new(model)
	provider.stage_index = 10
	provider.auto_repeat = false
	var expected := model.five_reward(2, 1, true)
	var win := {"result": "victory", "mutual": true, "wave": 2, "waves": 3, "elapsed": 25.0}
	provider._settle(win.duplicate())
	var receipt: Dictionary = provider._last_snap.settlement
	check(receipt.won and receipt.mutual and receipt.first_clear, "mutual victory grants first clear")
	check(receipt.gold == expected.gold and receipt.wood == expected.wood and model.state.wood == expected.wood, "first clear credit")
	check(receipt.xp == expected.xp and receipt.xp == 0 and receipt.handbooks == expected.handbooks and receipt.handbooks > 0 and f.uses[0] == 2, "first handbooks without five_class oil deduction")
	f.repeats = 5
	var preview := provider._payout(false)
	var previous_xp := int(f.members.rogue.xp)
	var previous_iron := int(model.state.materials.get("iron", 0))
	var previous_books := int(f.handbooks)
	var inventory: Dictionary = f.inventory.duplicate(true)
	check(f.clock.wins == [0, 0] and preview.xp == 4 and preview.wood == 6 and preview.materials.iron == 6, "repeat preview reads, never spends")
	provider._settle(win.duplicate())
	receipt = provider._last_snap.settlement
	check(not receipt.first_clear and receipt.gold == 0 and receipt.metals == 0 and receipt.handbooks == 0
		and f.handbooks == previous_books and f.inventory == inventory, "manual repeat grants no first-clear currency, books or timed equipment")
	check(receipt.wood == preview.wood and model.state.wood == expected.wood + preview.wood
		and receipt.materials.iron == preview.materials.iron and model.state.materials.iron == previous_iron + preview.materials.iron, "manual reward matches wood and material preview")
	check(receipt.xp == preview.xp and f.members.rogue.xp == previous_xp + preview.xp
		and receipt.aptitude_tickets == 12 and receipt.promotion_stones == 1, "repeat grants team XP and the shared daily bonus")
	check(not receipt.has("oil_drop") and f.oil == 0 and f.uses[0] == 2 and f.clock.wins[0] == 1, "sixth repeat grants no oil drop and preserves daily quota")
	check(provider._last_snap.reward.wood == receipt.wood and not provider._last_snap.reward.first_clear, "repeat snapshot")
	f.uses[0] = 2
	var before := model.export_state().duplicate(true)
	var idle := Provider.new(model)
	idle.stage_index = provider.stage_index
	idle._background = true
	idle._settle(win.duplicate())
	var display: Dictionary = idle._last_snap.settlement
	check(display.background and not display.first_clear and display.wood == 0 and display.xp == 0
		and display.materials.is_empty() and f.clock.wins == [1, 0] and model.state.wood == before.wood
		and model.state.materials == before.materials and f.members == before.five_class.members, "watching a dispatch never counts as a manual win")
	for reason in ["timeout", "wipe"]:
		provider._settle({"result": "defeat", "defeat_reason": reason, "elapsed": 600.0})
		receipt = provider._last_snap.settlement
		check(not receipt.won and receipt.defeat_reason == reason and not receipt.auto, "defeat stops")
		check(receipt.wood == 0 and receipt.gold == 0 and receipt.xp == 0 and receipt.materials.is_empty() and provider._last_snap.reward.is_empty(), "no phantom payout")
		check(f.uses[0] == 2 and f.clock.wins[0] == 1 and model.state.wood == before.wood and model.state.gold == before.gold and f.members == before.five_class.members, "loss preserves balances")
	var second := provider._payout(false)
	check(second.aptitude_tickets == 0 and second.promotion_stones == 0 and second.xp > 0, "second manual win preview keeps only repeat rewards")
	provider._encounter_id += 1
	win.encounter_id = provider._encounter_id
	provider._settle(win.duplicate())
	provider._settle(win.duplicate())
	check(f.clock.wins == [2, 0] and model.state.wood == before.wood + second.wood
		and f.aptitude_tickets == before.five_class.aptitude_tickets and f.promotion_stones == before.five_class.promotion_stones,
		"one reward per manual encounter even with duplicate terminal frames")


class RewardStubModel extends Model:
	var scripted_reward: Dictionary = {}
	var victory_calls := 0

	func five_reward(_region: int, _stage: int, _first: bool, _day := -1, _team := 0) -> Dictionary:
		return scripted_reward.duplicate(true)

	func five_victory(_region: int, _stage: int, _team: int, _mutual: bool) -> Dictionary:
		victory_calls += 1
		return scripted_reward.duplicate(true)


func _reward_preview_and_report() -> void:
	const ReportPresenter := preload("res://scripts/views/expedition/formation/expedition_report_presenter.gd")
	var handbook_fmt := GameText.five_class("reward.handbooks")
	var xp_fmt := GameText.five_class("reward.xp")
	var ticket_fmt := GameText.five_class("reward.aptitude_tickets")
	var stone_fmt := GameText.five_class("reward.promotion_stones")
	var model := RewardStubModel.new()
	model.state = Setup.Five.fresh()
	model.state.camp_hub.erase("guide_tasks")
	model.state.party = ["rogue", "cleric", "knight"]
	model.state.roster.clear()
	for id: String in model.state.party:
		var m := Setup.Five.member(id, 1)
		model.state.five_class.members[id] = Setup.Five.development(1)
		m.five = Setup.Five.profile(m, model.state.five_class)
		model.state.roster.append(m)
	var before_state := model.export_state().duplicate(true)
	var cases := [
		{"name": "handbooks_only", "reward": {"gold": 0, "wood": 6, "metals": 0, "materials": {}, "handbooks": 200}, "has_five": true, "xp": 0, "hb": 200, "tickets": 0, "stones": 0, "tags": [handbook_fmt % 200]},
		{"name": "xp_only", "reward": {"gold": 0, "wood": 6, "metals": 0, "materials": {}, "xp": 35}, "has_five": true, "xp": 35, "hb": 0, "tickets": 0, "stones": 0, "tags": [xp_fmt % 35]},
		{"name": "both", "reward": {"gold": 300, "wood": 0, "metals": 0, "materials": {}, "handbooks": 200, "xp": 40}, "has_five": true, "xp": 40, "hb": 200, "tickets": 0, "stones": 0, "tags": [handbook_fmt % 200, xp_fmt % 40]},
		{"name": "tickets_only", "reward": {"gold": 0, "wood": 6, "metals": 0, "materials": {}, "aptitude_tickets": 12, "promotion_stones": 0}, "has_five": true, "xp": 0, "hb": 0, "tickets": 12, "stones": 0, "tags": [ticket_fmt % 12]},
		{"name": "stones_only", "reward": {"gold": 0, "wood": 6, "metals": 0, "materials": {}, "aptitude_tickets": 0, "promotion_stones": 1}, "has_five": true, "xp": 0, "hb": 0, "tickets": 0, "stones": 1, "tags": [stone_fmt % 1]},
		{"name": "all_four", "reward": {"gold": 300, "wood": 6, "metals": 0, "materials": {}, "handbooks": 200, "xp": 40, "aptitude_tickets": 4, "promotion_stones": 1}, "has_five": true, "xp": 40, "hb": 200, "tickets": 4, "stones": 1, "tags": [handbook_fmt % 200, xp_fmt % 40, ticket_fmt % 4, stone_fmt % 1]},
		{"name": "all_zero", "reward": {"gold": 0, "wood": 0, "metals": 0, "materials": {}, "handbooks": 0, "xp": 0, "aptitude_tickets": 0, "promotion_stones": 0}, "has_five": true, "xp": 0, "hb": 0, "tickets": 0, "stones": 0, "tags": []},
		{"name": "legacy_missing", "reward": {"gold": 100, "wood": 50, "metals": 0, "materials": {}}, "has_five": false, "xp": 0, "hb": 0, "tickets": 0, "stones": 0, "tags": []},
	]
	for idx in cases.size():
		var c: Dictionary = cases[idx]
		var name_tag: String = c.name
		var raw: Dictionary = c.reward
		var raw_copy := raw.duplicate(true)
		check(Provider.has_five_reward_fields(raw) == bool(c.has_five), "has_five_reward_fields " + name_tag)
		check(Provider.reward_progression_fields(raw) == {"xp": int(c.xp), "handbooks": int(c.hb), "aptitude_tickets": int(c.tickets), "promotion_stones": int(c.stones)}, "reward_progression_fields " + name_tag)
		var tags_first := ReportPresenter.progression_reward_tags(raw)
		var tags_second := ReportPresenter.progression_reward_tags(raw)
		check(tags_first == c.tags and tags_second == c.tags, "progression_reward_tags stable " + name_tag)
		check(raw == raw_copy, "reward dict unchanged after tag build " + name_tag)
		var text := model.five_reward_text(raw)
		check(text.contains(handbook_fmt % int(c.hb)) == (int(c.hb) > 0), "five_reward_text handbooks " + name_tag)
		check(text.contains(xp_fmt % int(c.xp)) == (int(c.xp) > 0), "five_reward_text xp " + name_tag)
		check(text.contains(ticket_fmt % int(c.tickets)) == (int(c.tickets) > 0), "five_reward_text tickets " + name_tag)
		check(text.contains(stone_fmt % int(c.stones)) == (int(c.stones) > 0), "five_reward_text stones " + name_tag)
		model.scripted_reward = raw.duplicate(true)
		var provider := Provider.new(model)
		provider.stage_index = 0
		provider.auto_repeat = false
		var prep := provider.preparation()
		var map_entry: Dictionary = provider.map_presentation().locations[0]
		check(int(map_entry.reward.get("handbooks", 0)) == int(c.hb) and int(map_entry.reward.get("xp", 0)) == int(c.xp)
			and int(map_entry.reward.get("aptitude_tickets", 0)) == int(c.tickets) and int(map_entry.reward.get("promotion_stones", 0)) == int(c.stones),
			"map_presentation forwards " + name_tag)
		if int(c.hb) > 0:
			check(String(prep.stage).contains(handbook_fmt % int(c.hb)) and not String(prep.stage).contains(handbook_fmt % (int(c.hb) * 3)), "preparation handbooks not multiplied " + name_tag)
		else:
			check(not String(prep.stage).contains(handbook_fmt.replace("%d", "")), "preparation omits zero handbooks " + name_tag)
		if int(c.xp) > 0:
			check(String(prep.stage).contains(xp_fmt % int(c.xp)), "preparation xp " + name_tag)
		else:
			check(not String(prep.stage).contains(xp_fmt.replace("%d", "")), "preparation omits zero xp " + name_tag)
		if int(c.tickets) > 0:
			check(String(prep.stage).contains(ticket_fmt % int(c.tickets)), "preparation tickets " + name_tag)
		else:
			check(not String(prep.stage).contains(ticket_fmt.replace("%d", "")), "preparation omits zero tickets " + name_tag)
		if int(c.stones) > 0:
			check(String(prep.stage).contains(stone_fmt % int(c.stones)), "preparation stones " + name_tag)
		else:
			check(not String(prep.stage).contains(stone_fmt.replace("%d", "")), "preparation omits zero stones " + name_tag)
		check(model.victory_calls == 0 and model.export_state() == before_state, "preview never awards " + name_tag)
		# Verify normal and mutual victory settlement carry exact values without multiplying handbooks.
		for mutual: bool in [false, true]:
			provider._encounter_id += 1
			var calls_before := model.victory_calls
			var snap := {"encounter_id": provider._encounter_id, "result": "victory", "mutual": mutual, "wave": 0, "waves": 1, "elapsed": 12.0}
			provider._settle(snap)
			var receipt: Dictionary = provider._last_snap.settlement
			check(model.victory_calls == calls_before + 1, "settle credits once " + name_tag)
			check(int(receipt.handbooks) == int(c.hb) and int(receipt.xp) == int(c.xp)
				and int(receipt.aptitude_tickets) == int(c.tickets) and int(receipt.promotion_stones) == int(c.stones),
				"settlement fields exact " + name_tag)
			check(int(provider._last_snap.reward.get("handbooks", 0)) == int(c.hb) and int(provider._last_snap.reward.get("xp", 0)) == int(c.xp)
				and int(provider._last_snap.reward.get("aptitude_tickets", 0)) == int(c.tickets) and int(provider._last_snap.reward.get("promotion_stones", 0)) == int(c.stones),
				"reward snapshot exact " + name_tag)
			check(ReportPresenter.progression_reward_tags(receipt) == c.tags, "report tags match settlement " + name_tag)
			if int(c.hb) > 0:
				check(provider._result_text.contains(handbook_fmt % int(c.hb)), "result_text handbooks " + name_tag)
			if int(c.xp) > 0:
				check(provider._result_text.contains(xp_fmt % int(c.xp)), "result_text xp " + name_tag)
			if int(c.tickets) > 0:
				check(provider._result_text.contains(ticket_fmt % int(c.tickets)), "result_text tickets " + name_tag)
			if int(c.stones) > 0:
				check(provider._result_text.contains(stone_fmt % int(c.stones)), "result_text stones " + name_tag)
			# Duplicate terminal frame must never trigger a second award.
			provider._settle(snap.duplicate(true))
			check(model.victory_calls == calls_before + 1, "duplicate settle ignored " + name_tag)
		# Defeat clears reward progression fields.
		provider._encounter_id += 1
		provider._settle({"encounter_id": provider._encounter_id, "result": "defeat", "defeat_reason": "wipe", "elapsed": 30.0})
		var loss: Dictionary = provider._last_snap.settlement
		check(int(loss.xp) == 0 and int(loss.handbooks) == 0 and int(loss.aptitude_tickets) == 0 and int(loss.promotion_stones) == 0 and provider._last_snap.reward.is_empty(), "defeat zero progression " + name_tag)
		model.victory_calls = 0


func _aptitude_trial_income() -> void:
	const Storage := preload("res://scripts/services/save_store.gd")
	const ReportPresenter := preload("res://scripts/views/expedition/formation/expedition_report_presenter.gd")
	var ticket_fmt := GameText.five_class("reward.aptitude_tickets")
	var stone_fmt := GameText.five_class("reward.promotion_stones")
	var model := Model.new()
	model.use_camp_clock = true
	model.state.created_at = 20000 * 86400
	model.state.game_seconds = Setup.Data.STARTING_DAY_SECONDS
	var f: Dictionary = model.state.five_class
	var total_tickets := 0
	var total_stones := 0
	# 1. All 100 first clears: global stage 1 and every 5th stage grant 4 tickets + 1 stone; return stage 51 grants 0.
	for index in Expedition.total_stages():
		var region := Expedition.region_of(index)
		var slot := Expedition.stage_of(index)
		var global_num := index + 1
		var expected_t := 4 if (global_num == 1 or global_num % 5 == 0) else 0
		var expected_s := 1 if (global_num == 1 or global_num % 5 == 0) else 0
		var preview := model.five_reward(region, slot, true)
		check(int(preview.aptitude_tickets) == expected_t and int(preview.promotion_stones) == expected_s, "aptitude first clear preview stage %d" % global_num)
		var earned := model.five_victory(region, slot, 0, global_num == 1)
		check(int(earned.aptitude_tickets) == expected_t and int(earned.promotion_stones) == expected_s, "aptitude first clear payout stage %d" % global_num)
		check(int(earned.stage_bonus.get("promotion_stones", 0)) == (10 if global_num == 8 else 0), "promotion tutorial bonus")
		total_tickets += expected_t
		total_stones += expected_s
	check(total_tickets == 84 and total_stones == 21, "100 first clears yield 84 tickets and 21 stones")
	check(int(f.aptitude_tickets) == 84 and int(f.promotion_stones) == 31, "first clear aptitude credited to shared pool")
	check(int(f.clock.wins[0]) == 0 and int(f.clock.wins[1]) == 0, "first clears do not consume daily repeat quota")
	# 2. Same-day two-team race: both preview 12/1; team 0 claims first; team 1 gets 0 on live settle.
	var team0 := Provider.new(model, 0)
	var team1 := Provider.new(model, 1)
	team0.stage_index = 0
	team1.stage_index = 1
	team0.auto_repeat = false
	team1.auto_repeat = false
	var prev0 := model.five_reward(0, 1, false, -1, 0)
	var prev1 := model.five_reward(0, 2, false, -1, 1)
	check(int(prev0.aptitude_tickets) == 12 and int(prev0.promotion_stones) == 1, "team 0 daily repeat preview before claim")
	check(int(prev1.aptitude_tickets) == 12 and int(prev1.promotion_stones) == 1, "team 1 daily repeat preview before claim")
	var snap_win := {"result": "victory", "mutual": false, "wave": 0, "waves": 1, "elapsed": 10.0}
	team0._settle(snap_win.duplicate())
	var r0: Dictionary = team0._last_snap.settlement
	check(int(r0.aptitude_tickets) == 12 and int(r0.promotion_stones) == 1, "team 0 wins daily first repeat")
	check(int(f.aptitude_tickets) == 96 and int(f.promotion_stones) == 32, "shared pool updated after team 0 daily repeat")
	team1._settle(snap_win.duplicate())
	var r1: Dictionary = team1._last_snap.settlement
	check(int(r1.aptitude_tickets) == 0 and int(r1.promotion_stones) == 0, "team 1 live settle sees team 0 already claimed")
	check(not ReportPresenter.progression_reward_tags(r1).any(func(t: String) -> bool: return t.contains(ticket_fmt.replace("%d", "")) or t.contains(stone_fmt.replace("%d", ""))), "zero aptitude rewards omitted from report")
	# 3. Pure offline time never awards aptitude resources.
	var t_before := int(f.aptitude_tickets)
	var s_before := int(f.promotion_stones)
	model.state.last_seen = int(model.progression_time())
	model.apply_offline(int(model.state.last_seen) + 3600)
	check(int(f.aptitude_tickets) == t_before and int(f.promotion_stones) == s_before, "offline pure time grants no aptitude resources")
	# 4. Save & reload roundtrip preserves balances and daily quota.
	var path := "user://aptitude_income_%d.json" % Time.get_ticks_usec()
	var store := Storage.new(path)
	var saved := model.export_state()
	check(store.write(saved) == OK, "write aptitude income save")
	var loaded := store.read()
	check(not loaded.is_empty(), "read aptitude income save")
	if not loaded.is_empty():
		var restored := Model.new()
		restored.use_camp_clock = true
		restored.restore_state(loaded)
		var rf: Dictionary = restored.state.five_class
		check(int(rf.aptitude_tickets) == 96 and int(rf.promotion_stones) == 32, "aptitude balances survive reload")
		var same_day_repeat := restored.five_victory(0, 1, 1, false)
		check(int(same_day_repeat.aptitude_tickets) == 0 and int(same_day_repeat.promotion_stones) == 0, "same day after reload stays 0")
		# 5. Next UTC day resets quota: 7 consecutive days yield 84 tickets (21 two-lock rerolls) and 7 stones.
		var seven_t := 0
		var seven_s := 0
		for d in range(1, 8):
			restored.state.game_seconds += 86400.0
			var first_rep := restored.five_victory(0, 1, d % 2, d == 1)
			var second_rep := restored.five_victory(0, 2, (d + 1) % 2, false)
			check(int(first_rep.aptitude_tickets) == 12 and int(first_rep.promotion_stones) == 1, "day %d first repeat grants 12/1" % d)
			check(int(second_rep.aptitude_tickets) == 0 and int(second_rep.promotion_stones) == 0, "day %d second repeat grants 0/0" % d)
			seven_t += int(first_rep.aptitude_tickets)
			seven_s += int(first_rep.promotion_stones)
		check(seven_t == 84 and seven_s == 7 and int(seven_t / 4) == 21, "7 daily repeats grant 84 tickets (21 two-lock rerolls) and 7 stones")
		# 6. BALANCE_CAP clamps actual payout and report text omits zeroed stones.
		restored.state.game_seconds += 86400.0
		rf.aptitude_tickets = Setup.Five.BALANCE_CAP - 2
		rf.promotion_stones = Setup.Five.BALANCE_CAP
		var capped := restored.five_victory(0, 1, 0, false)
		check(int(capped.aptitude_tickets) == 2 and int(capped.promotion_stones) == 0, "BALANCE_CAP clamps aptitude payout")
		check(int(rf.aptitude_tickets) == Setup.Five.BALANCE_CAP and int(rf.promotion_stones) == Setup.Five.BALANCE_CAP, "balances do not exceed BALANCE_CAP")
		check(restored.recent_loot.contains(ticket_fmt % 2) and not restored.recent_loot.contains(stone_fmt.replace("%d", "")), "capped loot text shows actual 2 tickets and omits 0 stones")
	for suffix in ["", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _teaching_maps() -> void:
	const Training := preload("res://scripts/models/expedition/training_battle.gd")
	const Publisher := preload("res://tools/battle_lab/pve_v2/publish_training.gd")
	var book := Training.catalogue()
	var lab := Publisher.build()
	check(book == JSON.parse_string(JSON.stringify(lab, "", true, true)), "rebuild teaching catalogue after editing lab data")
	check(book.lessons.size() == 21 and Expedition.total_stages() == 100, "independent lesson and campaign counts")
	# Old preview IDs must never select a reward-bearing stage or published lesson.
	var reserved := ["stage_demo_001", "stage_demo_002", "stage_demo_003"]
	for lesson: Dictionary in book.lessons:
		check(not reserved.has(lesson.id), "unique lesson " + lesson.id)
		reserved.append(lesson.id)
	for index in Expedition.total_stages():
		var stage_id := Expedition.stage_id_at(index)
		check(not reserved.has(stage_id), "unique campaign stage " + stage_id)
		reserved.append(stage_id)
	var locations := Training.locations(book)
	check(locations.size() == book.lessons.size(), "one route marker per lesson")
	for i in book.lessons.size():
		var entry: Dictionary = locations[i]
		check(entry.id == book.lessons[i].id and entry.route_index == i and entry.available, "selectable route order")
		check(not entry.label.is_empty() and not entry.landmark_id.is_empty() and entry.duel == (i >= 16), "lesson landmarks")
		check(not entry.has("reward") and entry.waves == book.lessons[i].waves.size(), "practice has no campaign rewards")
		var battle := Training.new()
		battle.prepare(book, i, 1)
		var before := battle.presentation()
		check(before.phase == "deploy" and not battle.active() and not battle.launch(), "no auto-start or empty formation")
		check(before.map.visual.theme == book.lessons[i].theme and before.map.terrain == book.lessons[i].map.terrain, "art preserves terrain")
		check(battle.edit(Vector2i(-1,-1), "warrior", false) == "invalid", "reject outside cells")
		var cell: Vector2i = before.deploy_cells[0]
		check(battle.edit(cell, "archer", true) == "" and battle.presentation().units[0].fixed, "fixed archer")
		battle.edit(cell, "archer", true)
		check(battle.cells.is_empty(), "recall")
		for n in int(before.limit):
			var role: String = Training.HEROES.keys()[n % Training.HEROES.size()]
			check(battle.edit(before.deploy_cells[n], role, false) == "", "valid placement")
		if before.deploy_cells.size() > before.limit:
			check(battle.edit(before.deploy_cells[-1], "mage", false) == "full", "lesson unit limit")
		for wave in battle._setup.waves.size():
			battle.preview_wave = wave
			var sim := Sim.new()
			var errors := sim.start_wave(battle._setup, wave)
			check(errors.is_empty(), "training %d wave %d %s" % [i, wave, errors])
			if errors.is_empty():
				var actual: Array = sim.snapshot().units
				var preview: Array = battle.presentation().units
				check(actual.size() == preview.size(), "preview actor count")
				for unit: Dictionary in actual:
					var match_position := false
					for shown: Dictionary in preview:
						if shown.id == unit.id and shown.position == unit.position and shown.visual != "":
							match_position = true
					check(match_position, "lesson %d preview spawn for %s" % [i, unit.id])
		check(not battle.active() and battle.launch(), "start on explicit request")
		check(battle.presentation().reward.is_empty(), "practice has no reward")
		battle.close()
		check(not battle.active(), "release practice session")


func _journey() -> void:
	const Storage = preload("res://scripts/services/save_store.gd")
	const Journey = preload("res://scripts/models/expedition/journey.gd")
	var path := "user://journey_%d.json" % Time.get_ticks_usec()
	var store := Storage.new(path)
	var model := Model.new()
	var first := Provider.new(model)
	var teams := [first, Provider.new(model, 1)]
	for p: Provider in teams:
		p.peers = teams
	check(Journey.capture(teams).is_empty(), "idle teams have no encounter to resume")
	first.stage_index = 0
	first.request_start()
	first.set_playback_speed(2.0)
	first.auto_repeat = false
	for step in 10:
		while not first.run.has_playback_time(0.1):
			OS.delay_usec(250)
		first.tick(0.05)
	first.set_paused(true)
	var rows := Journey.capture(teams)
	check(rows.size() == 1 and rows[0].cursor.frames == 60, "record consumed frames at double speed")
	check(store.write_runs(model.export_state(), rows) == OK, "write encounter with progress")
	first.reset_session()
	model.replace_session(store.read())
	var gold := int(model.state.gold)
	check(not Journey.valid(model.state, [rows[0], rows[0]]), "duplicate team rejected")
	var bad := rows.duplicate(true)
	bad[0].cursor.frames = 5000000
	check(not Journey.valid(model.state, bad), "unbounded cursor rejected")
	check(Journey.restore(model, teams, store.read_runs()), "restore encounter from disk")
	first.tick(0.1)
	check(first.paused and not first.auto_repeat and first.playback_speed == 2.0, "restore play controls")
	check(first.run.playback_cursor().frames == 60 and int(model.state.gold) == gold, "no duplicate playback or rewards")
	first.reset_session()
	check(store.write(model.export_state()) == OK and store.read_runs().is_empty(), "new progress drops old cursor")
	teams.clear()
	for suffix in ["", ".bak", ".runs"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _campaign_saves() -> void:
	const Storage := preload("res://scripts/services/save_store.gd")
	var model := Model.new()
	var provider := Provider.new(model)
	var path := "user://route_%d.json" % Time.get_ticks_usec()
	var storage := Storage.new(path)
	var xp := 0
	var gold := 0
	for index in Expedition.total_stages():
		var region := Expedition.region_of(index)
		var slot := Expedition.stage_of(index)
		check(provider.can_start(index).ok, "unlocked stage %d" % (index + 1))
		if index < 99:
			check(not provider.can_start(index + 1).ok, "cannot skip stage %d" % (index + 1))
		var reward := model.five_reward(region, slot, true)
		var earned := model.five_victory(region, slot, 0, false)
		check(earned.xp == 0 and reward.xp == 0 and earned.handbooks == reward.handbooks and earned.gold == reward.gold, "preview matches stage %d" % (index + 1))
		xp += int(earned.handbooks)
		gold += int(earned.gold)
		if index == 49:
			check(xp == 26000 and gold == 39000, "original first clears")
			var old := model.export_state()
			old.unlocked = 9
			check(storage.write(old) == OK, "write former finale")
			var loaded := storage.read()
			check(loaded.get("unlocked") == 10 and loaded.get("cleared") == old.cleared and loaded.get("gold") == old.gold, "extend old finale without duplicate rewards")
			if not loaded.is_empty():
				model.restore_state(loaded)
	check(xp == 98000 and gold == 207000, "first clear budget for both acts")
	var saved := model.export_state()
	saved.five_class.assignments[0] = 99
	check(storage.write(saved) == OK, "write all 100 clears and final assignment")
	var final_state := storage.read()
	check(final_state.get("cleared") == saved.cleared and final_state.get("five_class", {}).get("assignments") == saved.five_class.assignments, "resume after stage 100")
	saved.five_class.assignments[0] = 100
	check(Storage.validate(saved).is_empty(), "reject assignment beyond final stage")
	for file in [path, path + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _legacy_progression() -> void:
	const Storage := preload("res://scripts/services/save_store.gd")
	const Controller := preload("res://scripts/controllers/game_controller.gd")
	const Preferences := preload("res://scripts/services/preferences_store.gd")
	var path := "user://legacy_progression_%d.json" % Time.get_ticks_usec()
	var prefs := Preferences.new(path + ".cfg")
	var storage := Storage.new(path)
	var old := Setup.Data.starting_state(413)
	old.gold = 315
	old.wood = 719
	old.roster[0].level = 24
	old.roster[0].gear = 6
	old.party_b = [old.roster[2].id]
	old.formations = {"field": {old.party[0]: [1, 2]}}
	old.forge.inscriptions = [{"uid": 1, "kind": "ironwall", "tier": 1, "owner": old.party_b[0]}]
	old.forge.next_uid = 2
	old.created_at -= 120
	old.last_seen -= 60
	check(storage._write(old, true) == OK, "write pre-progression archive with a previous last_seen")
	var original := storage.read()
	check(original.get("last_seen") == old.last_seen, "old offline clock in migration fixture")
	var model := Model.new()
	var game := Controller.new(model, storage, prefs)
	storage.writable = false
	game.load_progress()
	check(not model.state.has("five_class"), "do not convert read-only archives")
	storage.writable = true
	game.load_progress()
	var s: Dictionary = model.state
	check(s.has("five_class") and storage.read().has("five_class"), "playable load enables progression")
	if not s.has("five_class"): return
	check(s.gold == 315 and s.wood == 719 and s.roster.size() == 3, "no new-game grants on migration")
	check(s.roster[0].level == 24 and s.five_class.members[s.party[0]].breaks == 1, "retain levels and earned breaks")
	var migrated_weapon_uid: String = s.five_class.members[s.party[0]].items.get("weapon", "")
	var migrated_weapon: Dictionary = s.five_class.inventory.get(migrated_weapon_uid, {})
	var legacy_comp := EquipmentLedger.legacy_slot("weapon", 4)
	check(EquipmentLedger.level(migrated_weapon) == 4 and EquipmentLedger.refund(migrated_weapon) == {"gold": 0, "material": 0},
		"pre-five personal gear 6 becomes +4 with no new cash value")
	check(legacy_comp == {"gold": 4500, "material": 540}, "Q34: frozen v12 weapon slot+4 compensation")
	check(s.formations.field[s.party[0]] == [1, 2] and s.forge.inscriptions[0].owner == s.party_b[0], "preserve assignments")
	for i in s.roster.size():
		check(s.slots[s.roster[i].id].visual == original.slots[original.roster[i].id].visual, "retain recruited portrait")
	var files := DirAccess.get_files_at("user://")
	var backup := ""
	for file: String in files:
		if file.begins_with(path.get_file() + Storage.PROGRESSION_PREFIX): backup = "user://" + file
	check(not backup.is_empty() and Storage.new(backup).read() == original, "recoverable pre-progression save")
	check(storage.latest_reset_backup().is_empty(), "migration does not replace reset history")
	check(storage.write(model.export_state()) == OK, "save migrated model")
	game.load_progress()
	check(model.state.five_class.inventory == s.five_class.inventory and model.state.party == s.party, "idempotent reload")
	var stale := Storage.new(path)
	var changed := model.export_state()
	changed.gold += 1
	check(storage.write(changed) == OK and stale.replace_with_backup(original, s, true) == ERR_BUSY, "respect concurrent saves")
	check(storage.read().gold == 316, "preserve newer session")
	for file: String in [path, path + ".bak", backup]:
		if not file.is_empty() and FileAccess.file_exists(file): DirAccess.remove_absolute(file)


func _trial_income() -> void:
	const Trial := preload("res://tools/expedition_trial.gd")
	var model := Model.new()
	model.state.created_at = 20000 * 86400
	var f: Dictionary = model.state.five_class
	var start := model.export_state()
	check(Trial.advance_extra(model, 0.05, 60, []) == 0 and model.export_state() == start, "normal play rejects trial time")
	model.use_camp_clock = true
	check(Trial.advance_extra(model, 0.05, -1, []) == 0 and model.export_state() == start, "trial rejects invalid speed")
	check(Trial.advance_extra(model, 0.05, 1, []) == 0 and model.export_state() == start, "reset has no backlog")
	for i in 16:
		Trial.advance_extra(model, 0.0625, 3600, [])
		model.tick(0.0625)
	check(model.state.game_seconds == start.game_seconds + 3600 and f.clock.seconds == 3600, "one accelerated second follows the camp and daily clocks")
	check(model.state.gold == 440 and model.state.wood == 120 and model.state.materials.dust == start.materials.dust + 2, "trial before first clear")
	check(model.state.cleared.is_empty() and model.member_by_id("rogue").level == 1, "trial never clears stages")
	model.five_victory(0,1,0,false)
	model.execute("five_gather","iron")
	f.clock.seconds = 36000.0
	f.clock.wins = [72,2]
	var certs = preload("res://scripts/models/expedition/certificates.gd")
	var cell: Vector2i = Expedition.deployable_cells(Expedition.map_of(0)).all[0]
	certs.record(f, 0, certs.freeze(f, 0, {"rogue":cell}), 90.0)
	model.dispatch(0, 0)
	model.member_by_id("rogue").level = 20
	f.members.rogue.xp = 0
	model.sync_profiles()
	f.festival_until = int(model.progression_time()) + 90
	var reference := Model.new()
	reference.use_camp_clock = true
	reference.restore_state(model.export_state())
	for i in 3600: reference.tick(1.0)
	for i in 16:
		Trial.advance_extra(model, 0.0625, 3600, [])
		model.tick(0.0625)
	check(model.state.gold == reference.state.gold and model.state.wood == reference.state.wood
		and model.state.materials == reference.state.materials and f.members == reference.state.five_class.members
		and f.handbooks == reference.state.five_class.handbooks,
		"trial matches 3600 normal steps, including diminished returns, XP and selected material")
	check(f.clock.wins == [72, 2] and f.festival_until == 0, "expire effects without resetting same-day wins")
	check(model.member_by_id("rogue").level == 20 and f.members.rogue.breaks == 0 and f.members.rogue.xp > 0,
		"trial banks experience without buying breakthroughs")
	model.state.game_seconds = Setup.Data.STARTING_DAY_SECONDS + 86399.0
	Trial.advance_extra(model, 0.05, 60, [])
	model.tick(0.05)
	check(f.clock.day == 20001 and f.clock.wins == [0, 0] and is_equal_approx(f.clock.seconds, 2.0), "cross midnight and renew daily limits")
	check(model.state.last_seen == start.last_seen, "simulation cannot move real offline timestamps")
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	check(Trial.effective_rate(3600, [provider]) == 10, "combat bounds the selected speed")
	var elapsed := float(provider.run.snapshot().elapsed)
	provider.paused = true
	Trial.advance_extra(model, 0.05, 10, [provider])
	check(provider.run.snapshot().elapsed == elapsed, "combat pause still applies")
	provider.paused = false
	Trial.advance_extra(model, 0.05, 10, [provider])
	check(provider.run.snapshot().elapsed > elapsed, "trial advances actual combat")
	provider.run.close()
	var storage := preload("res://scripts/services/save_store.gd").new("user://trial_clock_%d.json" % Time.get_ticks_usec())
	check(storage.write(model.export_state()) == OK, "accelerated state passes production save validation")
	var saved := storage.read()
	check(saved.has("five_class") and saved.five_class.members.rogue.xp == f.members.rogue.xp
		and absf(saved.game_seconds - model.state.game_seconds) < 0.000001, "trial calendar and XP survive reload")
	DirAccess.remove_absolute(storage.path)


func _timed_fast_forward() -> void:
	const Trial := preload("res://tools/expedition_trial.gd")
	var model := Model.new()
	var start := float(model.state.game_seconds)
	var target := start + 250.375
	var dt := 0.125
	var dock := [0.0]
	var camp_tick := func(step: float) -> void: dock[0] += step
	check(Trial.advance_extra(model, dt, 3600, [], null, camp_tick, target) == 0.0,
		"timed fast forward rejects a normal save")
	model.use_camp_clock = true
	var reference := Model.new()
	reference.use_camp_clock = true
	reference.restore_state(model.export_state())
	for _frame in 2:
		Trial.advance_extra(model, dt, 3600, [], null, camp_tick, target)
		camp_tick.call(dt)
		model.tick(dt)
	for _step in 2003: reference.tick(dt)
	check(is_equal_approx(model.state.game_seconds, target) and is_equal_approx(dock[0], target - start),
		"timed target includes normal frames, even when it falls inside the last step")
	check(model.state.gold == reference.state.gold and model.state.wood == reference.state.wood
		and model.state.materials == reference.state.materials and model.state.cleared.is_empty(),
		"timed production uses the normal economy and cannot auto-start combat")
	check(Trial.advance_extra(model, dt, 3600, [], null, camp_tick, target) == 0.0,
		"completed fast forward has no pending clock debt")
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.auto_repeat = false
	provider.request_start()
	var finish := target + 3600.0
	provider.set_paused(true)
	check(Trial.advance_extra(model, dt, 3600, [provider], null, camp_tick, finish) == 0.0
		and model.state.game_seconds == target, "pause suspends the entire timed advance")
	provider.set_paused(false)
	var timeout := Time.get_ticks_msec() + 30000
	while provider.run.active() and Time.get_ticks_msec() < timeout:
		var advanced := Trial.advance_extra(model, 1.0 / 60.0, 3600, [provider], null, camp_tick, finish)
		if advanced == 0.0: OS.delay_msec(1)
	check(not provider.run.active() and provider.run.finished() and model.state.cleared.size() == 1,
		"timed fast forward completes a live encounter through the provider and settles it once")
	check(model.state.game_seconds < finish and provider.team_phase() == Provider.TeamPhase.IDLE,
		"disabled repeat returns control instead of consuming the rest of the requested hour")
	provider.run.close()


func _wallet(model: Model) -> Array:
	var state := model.state
	return [state.gold, state.wood, state.metals, state.materials.duplicate(true)]


func _star_exit_and_pool() -> void:
	var state := Setup.Five.fresh()
	var f: Dictionary = state.five_class
	var base_dev := Setup.Five.development(22)
	base_dev.items = {
		"weapon": Setup.Five.new_item(f, "weapon", 0, 1, "rogue"),
		"armor": Setup.Five.new_item(f, "armor", 0, 2, "rogue"),
		"trinket": Setup.Five.new_item(f, "trinket", 0, 1, "rogue"),
	}
	f.inventory[base_dev.items.weapon].enhance = 4
	f.inventory[base_dev.items.armor].enhance = 3
	f.inventory[base_dev.items.trinket].enhance = 2
	var uid := Setup.Five.add_individual(state, "rogue")
	check(not uid.is_empty(), "create individual for star exit check")
	var stat_keys := ["hp", "atk", "def", "interval", "range", "wl", "al", "ti", "level_cap"]
	for target_id: String in ["rogue", uid]:
		var m := Setup.Five.member(target_id, 22)
		var baseline := {}
		for copies: int in [1, 3, 9]:
			var d := base_dev.duplicate(true)
			d.copies = copies
			f.members[target_id] = d
			var p := Setup.Five.profile(m, f)
			if copies == 1:
				for k: String in stat_keys:
					baseline[k] = p[k]
				var h: Dictionary = Setup.Five.book.heroes["rogue"]
				var growth: Dictionary = Setup.Five.book.growth
				var n := 21
				var hp_pct := (4.0 + 2 * 2 + 0.8 * 3) / 100
				var atk_pct := (4.0 + 2 * 1 + 0.8 * 4) / 100
				var exp_hp := roundi(float(h.hp) * (1.0 + float(growth.hp[0]) * n + float(growth.hp[1]) * n * n) * (1.0 + hp_pct))
				var exp_atk := roundi(float(h.atk) * (1.0 + float(growth.atk[0]) * n + float(growth.atk[1]) * n * n) * (1.0 + atk_pct))
				check(p.hp == exp_hp and p.atk == exp_atk, "no star bonus in formal profile " + target_id)
			else:
				for k: String in stat_keys:
					check(p[k] == baseline[k], "copies=%d matches copies=1 for %s.%s" % [copies, target_id, k])
	var legacy_count: int = state.roster.size()
	f.members.rogue.copies = 9
	var uid2 := Setup.Five.add_individual(state, "rogue")
	var uid3 := Setup.Five.add_individual(state, "rogue")
	check(not uid2.is_empty() and not uid3.is_empty() and state.roster.size() == legacy_count + 2, "only explicit adds grow roster")
	state.camp = 1
	var pool := Setup.Five.candidates(state)
	var seen := {}
	for candidate: String in pool:
		check(Setup.Five.book.heroes.has(candidate), "candidate pool contains only template keys")
		seen[candidate] = int(seen.get(candidate, 0)) + 1
	check(pool.size() == 25 and seen.size() == 25 and int(seen.get("rogue", 0)) == 1, "max copies and duplicates never exit or duplicate pool")
	for tavern: int in [1, 3]:
		f.buildings.tavern = tavern
		Setup.Five.roll_shop(state)
		check(f.shop.size() == 2 + tavern, "roll_shop keeps tavern capacity %d" % tavern)
	# Verify ownership recognition via individual key only and stage-gate preservation.
	var original_clear: Array = Setup.Five.book.camp_progression.recruit_clear.duplicate()
	Setup.Five.book.camp_progression.recruit_clear[4] = 99
	var locked_state := Setup.Five.fresh()
	check(not Setup.Five.unlocked(locked_state, "rogue5") and not ("rogue5" in Setup.Five.candidates(locked_state)), "uncleared unowned template stays gated")
	var ind_only := Setup.Five.add_individual(locked_state, "rogue5")
	check(not ind_only.is_empty() and not locked_state.five_class.members.has("rogue5"), "only individual key stored")
	check(Setup.Five.unlocked(locked_state, "rogue5") and ("rogue5" in Setup.Five.candidates(locked_state)), "individual-only key counts as owned template")
	locked_state.cleared.append(Setup.Data.stage_id(19, 4))
	check(Setup.Five.unlocked(locked_state, "mage5") and ("mage5" in Setup.Five.candidates(locked_state)), "cleared stage unlocks template")
	Setup.Five.book.camp_progression.recruit_clear = original_clear


func _hero_attributes() -> void:
	const Attrs := preload("res://scripts/models/roster/hero_attributes.gd")
	# Exact formula check: (100 * (1 + 0.1) + 20) * (1 + 0.25) + 5 = 167.5
	check(is_equal_approx(Attrs.value(100.0, 0.1, 20.0, 0.25, 5.0), 167.5), "hero_attributes value formula exact")
	# Single rounding at the end: 100 * 1.095 * 1.25 = 136.875 -> 137 (premature roundi(109.5)=110 -> 138)
	check(is_equal_approx(Attrs.value(100.0, 0.095, 0.0, 0.25, 0.0), 136.875), "hero_attributes no intermediate rounding float")
	var no_round := Attrs.panel(100.0, 100.0, 15.0, 0.25, 0.0, 4, {"hp": 19, "atk": 0, "def": 10})
	check(no_round.hp == 137 and no_round.atk == 100 and no_round.def == 20, "hero_attributes rounds only at panel end")
	# Boundaries: 1 (+0.5%) and 20 (+10%)
	var half := Attrs.panel(100, 100, 100, 0, 0, 0, {"hp":1,"atk":1,"def":1})
	check(half == {"hp":101,"atk":101,"def":101}, "exact aptitude halves round up")
	var adjacent := Attrs.panel(100.499999, 100.500001, 0, 0, 0, 0, {})
	check(adjacent.hp == 100 and adjacent.atk == 101, "values beside half retain direction")
	var low := Attrs.panel(1000.0, 1000.0, 200.0, 0.0, 0.0, 0, {"hp": 1, "atk": 1, "def": 1})
	check(low == {"hp": 1005, "atk": 1005, "def": 201}, "hero_attributes aptitude 1 boundary")
	var high := Attrs.panel(1000.0, 1000.0, 200.0, 0.0, 0.0, 0, {"hp": 20, "atk": 20, "def": 20})
	check(high == {"hp": 1100, "atk": 1100, "def": 220}, "hero_attributes aptitude 20 boundary")
	# Three stats are independent
	var only_hp := Attrs.panel(1000.0, 1000.0, 200.0, 0.0, 0.0, 0, {"hp": 10, "atk": 0, "def": 0})
	var only_atk := Attrs.panel(1000.0, 1000.0, 200.0, 0.0, 0.0, 0, {"hp": 0, "atk": 10, "def": 0})
	var only_def := Attrs.panel(1000.0, 1000.0, 200.0, 0.0, 0.0, 0, {"hp": 0, "atk": 0, "def": 10})
	check(only_hp == {"hp": 1050, "atk": 1000, "def": 200}, "hero_attributes hp independent")
	check(only_atk == {"hp": 1000, "atk": 1050, "def": 200}, "hero_attributes atk independent")
	check(only_def == {"hp": 1000, "atk": 1000, "def": 210}, "hero_attributes def independent")
	# Input immutability and same-template individuals do not cross-contaminate
	var state := Setup.Five.fresh()
	var uid_a := Setup.Five.add_individual(state, "rogue")
	var uid_b := Setup.Five.add_individual(state, "rogue")
	check(not uid_a.is_empty() and not uid_b.is_empty() and uid_a != uid_b, "two rogue individuals created")
	var apt_a := {"hp": 1, "atk": 20, "def": 1}
	var apt_b := {"hp": 20, "atk": 1, "def": 20}
	var snap_a := apt_a.duplicate(true)
	var snap_b := apt_b.duplicate(true)
	var panel_a := Attrs.panel(1000.0, 1000.0, 200.0, 0.1, 0.2, 5, apt_a)
	var panel_b := Attrs.panel(1000.0, 1000.0, 200.0, 0.1, 0.2, 5, apt_b)
	check(panel_a.hp < panel_b.hp and panel_a.atk > panel_b.atk and panel_a.def < panel_b.def, "same template individuals stay isolated")
	panel_a.hp = -1
	check(panel_b.hp > 0 and apt_a == snap_a and apt_b == snap_b, "panel return and aptitude input remain isolated")
	# Neutral regression against existing Setup.Five.profile() across classes, gear, and level armor steps
	var growth: Dictionary = Setup.Five.book.growth
	var cases := [
		{"id": "rogue", "level": 1, "wq": -1, "we": 0, "aq": -1, "ae": 0},
		{"id": "knight", "level": 10, "wq": 0, "we": 2, "aq": 1, "ae": 3},
		{"id": "cleric", "level": 11, "wq": 1, "we": 4, "aq": 2, "ae": 5},
		{"id": "ranger", "level": 21, "wq": 2, "we": 6, "aq": 0, "ae": 2},
		{"id": "mage", "level": 55, "wq": 2, "we": 6, "aq": 2, "ae": 6},
	]
	for c: Dictionary in cases:
		var reg_state := Setup.Five.fresh()
		var f: Dictionary = reg_state.five_class
		var id: String = c.id
		var level: int = c.level
		var m := Setup.Five.member(id, level)
		var d := Setup.Five.development(level)
		var attack_pct := 0.0
		var hp_pct := 0.0
		var armor_add := 0
		if int(c.wq) >= 0:
			d.items.weapon = Setup.Five.new_item(f, "weapon", 0, int(c.wq), Setup.Five.job(id))
			f.inventory[d.items.weapon].enhance = int(c.we)
			var ew := int(c.we)
			attack_pct = (4.0 + 2 * int(c.wq) + 0.8 * ew)/100
		if int(c.aq) >= 0:
			d.items.armor = Setup.Five.new_item(f, "armor", 0, int(c.aq), Setup.Five.job(id))
			f.inventory[d.items.armor].enhance = int(c.ae)
			var ea := int(c.ae)
			hp_pct = (4.0 + 2 * int(c.aq) + 0.8 * ea)/100
			armor_add = 2 + 2 * int(c.aq) + floori(ea / 2.0)
		f.members[id] = d
		var old_p := Setup.Five.profile(m, f)
		var h: Dictionary = Setup.Five.book.heroes[id]
		var job_key := Setup.Five.job(id)
		var n := level - 1
		var base_hp := float(h.hp) * Setup.Five._growth(n, growth.hp)
		var base_atk := float(h.atk) * Setup.Five._growth(n, growth.atk)
		var base_def := float(int(h.armor) + floori(n / 10.0) * int(Setup.Five.book.roles[job_key].armor_step))
		var empty_apt := {}
		var new_p := Attrs.panel(base_hp, base_atk, base_def, hp_pct, attack_pct, armor_add, empty_apt)
		check(new_p == {"hp": old_p.hp, "atk": old_p.atk, "def": old_p.def},
			"neutral regression %s Lv%d matches v14 profile" % [id, level])
		check(empty_apt.is_empty(), "empty aptitude input unchanged")


func _trinket_costs() -> void:
	var model := Model.new()
	var state := model.state
	state.camp_hub.erase("guide_tasks")
	state.roster.append(Setup.Five.member("cleric", 1))
	state.five_class.members.cleric = Setup.Five.development(1)
	model.sync_profiles()
	var key := "rogue@trinket"
	state.materials.dust = 5000
	state.gold = 0
	check(not model.execute("five_craft", key + "@0").ok and state.materials.dust == 5000, "no partial trinket payment")
	state.gold = 5000
	for style in ["1", "01", "+1"]:
		var denied := model.execute("five_craft", "cleric@trinket@" + style)
		check(not denied.ok and denied.get("code", "") == "five.priest_speed", "priest speed restriction " + style)
	check(state.gold == 5000 and state.materials.dust == 5000, "blocked trinkets are free of charges")
	var quote := model.availability("five_craft", key + "@0")
	var made := model.execute("five_craft", key + "@0")
	check(made.ok and state.gold == 5000 - quote.cost and state.materials.dust == 5000 - quote.materials.dust, "opening energy craft charged once")
	if not made.ok: return
	check(model.execute("five_wear", key + "@" + made.uid).ok, "wear opening energy trinket")
	var gold: int = state.gold
	var dust: int = state.materials.dust
	var enhance_key := key + "@" + str(made.uid)
	check(not model.execute("five_enhance", key).ok and state.gold == gold and state.materials.dust == dust, "enhance missing uid rejected")
	check(model.availability("five_enhance", enhance_key).ok and state.gold == gold and state.materials.dust == dust, "low-level preview")
	quote = model.availability("five_enhance", enhance_key)
	check(model.execute("five_enhance", enhance_key).ok and state.gold == gold - quote.cost and state.materials.dust == dust - quote.materials.dust, "enhance charged once")
	check(model.execute("five_remove", key).ok and state.five_class.members.rogue.items.trinket == "", "remove opening energy trinket")


func _fixed_skill_tiers() -> void:
	const Race = preload("res://scripts/models/expedition/race.gd")
	var book: Dictionary = Setup.Five.book
	for level in [69, 70, 71, 80, 90, 100]:
		for coeffs: Array in [book.growth.hp, book.growth.atk]:
			var n: int = level - 1
			var base := 1.0 + float(coeffs[0]) * n + float(coeffs[1]) * n * n
			var extra := 0.00025 * pow(maxi(0, level - 70), 3)
			check(is_equal_approx(Setup.Five._growth(n, coeffs), base + extra), "late growth Lv%d" % level)
	# Unlock gating for levels 1..4, independent of attribute growth and legacy paid tiers.
	var prev_hp := 0
	var prev_atk := 0
	for level: int in [1, 2, 3, 4]:
		var state := Setup.Five.fresh()
		var f: Dictionary = state.five_class
		var d := Setup.Five.development(level)
		d.tech = 5
		d.ult = 5
		d.spent = {"tech": 1800, "ult": 2400}
		d.spent_dust = {"tech": 10, "ult": 15}
		d.aptitude = {"hp": 0, "atk": 0, "def": 0}
		f.members["rogue"] = d
		var d_before := d.duplicate(true)
		var m := Setup.Five.member("rogue", level)
		var p := Setup.Five.profile(m, f)
		check(p.tech == 0, "Lv%d no break, no tech" % level)
		check(p.ult == 0, "Lv%d no branch, no ultimate" % level)
		check(f.members["rogue"] == d_before and p.spent == d_before.spent and p.spent_dust == d_before.spent_dust,
			"Lv%d profile preserves legacy skill records and spending" % level)
		check(p.hp > prev_hp and p.atk >= prev_atk, "Lv%d attributes grow independently of skill tier" % level)
		var h: Dictionary = book.heroes["rogue"]
		var growth: Dictionary = book.growth
		var n := level - 1
		var expected_hp := roundi(float(h.hp) * Setup.Five._growth(n, growth.hp))
		var expected_atk := roundi(float(h.atk) * Setup.Five._growth(n, growth.atk))
		check(p.hp == expected_hp and p.atk == expected_atk, "Lv%d attributes follow growth formula" % level)
		prev_hp = p.hp
		prev_atk = p.atk
		var d_free := d.duplicate(true)
		d_free.tech = int(level >= 2)
		d_free.ult = int(level >= 4)
		f.members["rogue"] = d_free
		var p_free := Setup.Five.profile(m, f)
		check(p.hp == p_free.hp and p.atk == p_free.atk and p.def == p_free.def and p.tech == p_free.tech and p.ult == p_free.ult,
			"Lv%d legacy paid tier matches free tier projection" % level)
	# Same class, different qualities all project fixed skill tiers without losing quality metadata.
	for quality: int in [0, 1, 2]:
		var q_state := Setup.Five.fresh()
		var q_f: Dictionary = q_state.five_class
		var q_dev := Setup.Five.development(65)
		q_dev.merge(Setup.Five.Career.initial(q_dev, "rogue", "rogue"))
		q_dev.branch_id = "rogue.a"
		q_dev.has_specialized = true
		q_dev.quality = quality
		q_dev.tech = 5
		q_dev.ult = 5
		q_dev.aptitude = {"hp": 0, "atk": 0, "def": 0}
		q_f.members["rogue"] = q_dev
		var q_p := Setup.Five.profile(Setup.Five.member("rogue", 65), q_f)
		check(q_p.tech == 1 and q_p.ult == 1 and q_p.quality == quality,
			"quality %d keeps fixed skill tier 1" % quality)
	check(not Race.RULES.data.has("tech") and not Race.RULES.data.has("ult") and not Race.RULES.data.has("copies"),
		"competition presets cannot override skill ranks or apply legacy copies")
	check(float(book.heroes.rogue.rates.tech[0][0]) != float(book.heroes.mage.rates.tech[0][0]),
		"distinct heroes retain distinct skill rate tables")
	var opt_state := Setup.Five.fresh()
	var opt_dev := Setup.Five.development(55)
	opt_dev.tech = 4
	opt_dev.ult = 3
	opt_state.five_class.members["rogue"] = opt_dev
	var opt_p := Setup.Five.profile(Setup.Five.member("rogue", 55), opt_state.five_class, false)
	check(opt_p.tech == 4 and opt_p.ult == 3, "explicit non-fixed context preserves synthetic skill tiers")
	# Actual combat value paths: attack (rogue), healing (cleric), share (s8).
	var attack_hits := {}
	var heal_amounts := {}
	var share_fracs := {}
	for variant: String in ["free", "legacy_paid", "opt_out_paid"]:
		var state := Setup.Five.fresh()
		var f: Dictionary = state.five_class
		var party := ["rogue", "s10", "s8"]
		var roster := []
		for id: String in party:
			var m := Setup.Five.member(id, 65)
			var d := Setup.Five.development(65)
			var job := Setup.Five.job(id)
			d.merge(Setup.Five.Career.initial(d, id, job))
			if id != "rogue":
				d.branch_id = job + ".a"
				d.has_specialized = true
			d.tech = 1 if variant == "free" else 5
			d.ult = 1 if variant == "free" else 5
			d.aptitude = {"hp": 0, "atk": 0, "def": 0}
			if id == "s8":
				d.guard = "rogue"
			f.members[id] = d
			m.five = Setup.Five.profile(m, f, variant != "opt_out_paid")
			roster.append(m)
		var cells := Expedition.resolve_placements(Expedition.map_of(0), party, roster, state.slots)
		var setup := Setup.build(0, party, roster, 7, cells, state.slots, {})
		var sim := Sim.new()
		check(sim.start_wave(setup, 0).is_empty(), "fixed tier wave " + variant)
		var kits = sim.class_combat
		var units: Dictionary = sim._units_by_id
		var rogue: Dictionary = units.p0
		var cleric: Dictionary = units.p1
		var s8: Dictionary = units.p2
		var foe: Dictionary = units.e00
		foe.max_hp = 100000.0
		foe.hp = 100000.0
		foe.armor = 0.0
		# Attack path: rogue tech + breach unique mechanic
		var expected_rogue_tech := float(book.heroes.rogue.rates.tech[0][0]) if variant != "opt_out_paid" else float(book.heroes.rogue.rates.tech[0][1])
		check(is_equal_approx(kits.rate(rogue, "tech"), expected_rogue_tech), "rogue tech rate " + variant)
		kits.actors.p0.combo = 3
		kits.cast_tech(rogue, foe, [rogue, cleric, s8])
		check(kits.get_tag(foe, "breach", 0) == 12, "rogue keeps combo breach mechanic " + variant)
		attack_hits[variant] = float(kits.hits.back().amount)
		check(is_equal_approx(attack_hits[variant], rogue.damage * expected_rogue_tech / 100.0), "rogue tech hit " + variant)
		kits.hits.clear()
		# Healing path: cleric ult + delayed follow-up heal unique mechanic
		var expected_cleric_ult := float(book.heroes.s10.rates.ult[0][0]) if variant != "opt_out_paid" else float(book.heroes.s10.rates.ult[0][1])
		check(is_equal_approx(kits.rate(cleric, "ult"), expected_cleric_ult), "cleric ult rate " + variant)
		rogue.hp = rogue.max_hp * 0.2
		var hp_before := float(rogue.hp)
		kits.cast_ult(cleric, {}, [rogue, cleric, s8], [])
		heal_amounts[variant] = float(rogue.hp) - hp_before
		check(is_equal_approx(heal_amounts[variant], cleric.damage * expected_cleric_ult / 100.0), "cleric ult heal " + variant)
		check(kits.delayed.any(func(ev: Dictionary) -> bool: return ev.kind == "heal" and ev.u == "p1"), "cleric keeps delayed ult heal " + variant)
		# Share path: s8 ult fraction on guarded ally
		var expected_s8_ult := float(book.heroes.s8.rates.ult[0][0]) if variant != "opt_out_paid" else float(book.heroes.s8.rates.ult[0][1])
		check(is_equal_approx(kits.rate(s8, "ult"), expected_s8_ult), "s8 ult rate " + variant)
		kits.cast_ult(s8, {}, [s8, rogue, cleric], [])
		var share_tag: Variant = kits.get_tag(rogue, "share", null)
		check(share_tag is Dictionary, "s8 applies share tag to guarded ally " + variant)
		share_fracs[variant] = float(share_tag.fraction) if share_tag is Dictionary else 0.0
		check(is_equal_approx(share_fracs[variant], expected_s8_ult / 100.0), "s8 share fraction " + variant)
	check(is_equal_approx(attack_hits.legacy_paid, attack_hits.free) and attack_hits.opt_out_paid > attack_hits.free,
		"legacy paid rogue tech equals free tier and is below opt-out max")
	check(is_equal_approx(heal_amounts.legacy_paid, heal_amounts.free) and heal_amounts.opt_out_paid > heal_amounts.free,
		"legacy paid cleric ult equals free tier and is below opt-out max")
	check(is_equal_approx(share_fracs.legacy_paid, share_fracs.free) and share_fracs.opt_out_paid > share_fracs.free,
		"legacy paid s8 share equals free tier and is below opt-out max")
	# Lv 1 locked skills cannot fire in combat tick_skills / tick_ults.
	var lock_state := Setup.Five.fresh()
	var lock_m := Setup.Five.member("rogue", 1)
	var lock_d := Setup.Five.development(1)
	lock_d.tech = 5
	lock_d.ult = 5
	lock_state.five_class.members["rogue"] = lock_d
	lock_m.five = Setup.Five.profile(lock_m, lock_state.five_class)
	var lock_cells := Expedition.resolve_placements(Expedition.map_of(0), ["rogue"], [lock_m], lock_state.slots)
	var lock_setup := Setup.build(0, ["rogue"], [lock_m], 7, lock_cells, lock_state.slots, {})
	var lock_sim := Sim.new()
	check(lock_sim.start_wave(lock_setup, 0).is_empty(), "locked skill wave starts")
	lock_sim.class_combat.actors.p0.skill_at = 0
	lock_sim.class_combat.actors.p0.energy = 100.0
	lock_sim._units_by_id.p0.position = lock_sim._units_by_id.e00.position
	lock_sim.class_combat.tick_skills()
	lock_sim.class_combat.tick_ults()
	check(lock_sim.class_combat.hits.is_empty(), "Lv1 projected 0 blocks both tech and ult despite legacy paid 5")


func _progression_skills() -> void:
	# Durable targets let the real clock run past the energy and cooldown gates.
	for role: String in Setup.Five.book.roles:
		var state := Setup.Five.fresh()
		var party: Array = Setup.Five.book.roles[role].ids.duplicate()
		var roster := []
		for id: String in party:
			var member := Setup.Five.member(id, 85)
			var dev := Setup.Five.development(85)
			dev.tech = 5
			dev.ult = 5
			dev.paths = [1,2]
			state.five_class.members[id] = dev
			dev.items.trinket = Setup.Five.new_item(state.five_class,"trinket",0,2,role)
			if id == party.back(): state.five_class.inventory[dev.items.trinket].enhance = 3
			if role == "mage" and id == party.front():
				dev.items.weapon = Setup.Five.new_item(state.five_class, "weapon", 0, 0, role)
			member.five = Setup.Five.profile(member, state.five_class, false)
			roster.append(member)
		var cells := Expedition.resolve_placements(Expedition.map_of(0),party,roster,state.slots)
		var setup := Setup.build(0,party,roster,7,cells,state.slots,{})
		for enemy: Dictionary in setup.waves[0].enemies:
			enemy.stats.hp = 1000000.0
			enemy.stats.damage = 1.0
		var sim := Sim.new()
		check(sim.start_wave(setup,0).is_empty() and sim.class_combat != null, "v2 roster " + role)
		if sim.class_combat == null: continue
		if role in ["rogue", "mage"]:
			var foe: Dictionary = sim._units_by_id.e00
			var armor: float = foe.get("armor", 0)
			foe.armor = 0.0
			for source in ["p0", "p1"]:
				var hit := {"source_id": source, "kind": "tech", "amount": 100.0}
				var expected := 125.44 if role == "mage" and source == "p0" else 112.0
				check(is_equal_approx(sim.class_combat.mitigate(hit, foe), expected), "tech talent and weapon " + role + source)
				hit.kind = "extra"
				check(is_equal_approx(sim.class_combat.mitigate(hit, foe), 100.0), "no tech bonus on extra " + role + source)
			foe.armor = armor
		for i in party.size():
			var key := "p%d" % i
			var actor: Dictionary = sim.class_combat.actors[key]
			check(actor.energy == Setup.Five.book.roles[role].energy[0] + (9.5 if i == party.size() - 1 else 8.0), "trinket energy " + party[i])
			sim._units_by_id[key].energy = 100.0
			var unit: Dictionary = sim._units_by_id[key]
			unit.hp *= 0.35
		for tick in 900:
			if sim.get_status() != "running": break
			sim.step()
		for i in party.size():
			var key := "p%d" % i
			var actor: Dictionary = sim.class_combat.actors[key]
			check(actor.swings > 0 and actor.skill_at > 600, "basic and tech " + party[i])
			check(actor.energy < 100 or actor.full_at > 0, "ultimate used or waiting for condition " + party[i])
			check(sim.class_combat.profiles[key].id == party[i] and sim.class_combat.passive(sim._units_by_id[key]), "passive " + party[i])


func _deployment() -> void:
	var model := Model.new()
	var state := Setup.Five.fresh()
	state.party = ["mage", "knight"]
	state.roster.clear()
	for id in state.party:
		var m := Setup.Five.member(id, 1)
		state.five_class.members[id] = Setup.Five.development(1)
		m.five = Setup.Five.profile(m, state.five_class)
		state.roster.append(m)
	model.state = state
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_deploy()
	check(provider.can_start(0, true).ok, "deployment")
	var before := provider._deploy_cells.duplicate()
	var previews := []
	provider.battle_changed.connect(func(frame: Dictionary): previews.append(frame.get("wave", -1)))
	provider.preview_wave(-1)
	check(previews.back() == Expedition.wave_count(0) - 1 and provider._deploy_cells == before, "wrap preview without moving team")
	provider.preview_wave(1)
	check(previews.back() == 0, "wrap preview to first wave")
	check(provider.deploy_bench_hero("mage", before.knight).ok and provider._deploy_cells.knight == before.mage, "swap")
	check(provider.toggle_deployment_fixed("mage").ok and not provider.toggle_deployment_fixed("knight").ok, "hold")
	provider.cancel_deployment()
	model.restore_state(model.export_state())
	provider.request_deploy()
	check(provider._fixed_for_stage().has("mage") and provider._deploy_cells.mage == before.knight, "restore")
	check(provider.recall_deployed_hero("mage").ok and not provider.can_start(0, true).ok, "partial")
	provider.confirm_deployment()
	check(provider._deploying and not provider.run.active(), "confirmation cannot refill")
	check(provider.quick_deploy_bench_hero("mage").ok and provider.can_start(0, true).ok, "redeploy")
	provider.preview_wave(-1)
	provider.confirm_deployment()
	check(provider.run.active() and provider.run.snapshot().wave == 0, "preview cannot skip waves on start")
	provider.set_paused(true)
	provider.tick(0.2)
	check(provider.run.snapshot().elapsed == 0.0, "pause ignores prefetch")
	provider.set_paused(false)
	provider.set_playback_speed(2.0)
	for frame in 6:
		provider.tick(1.0 / 60.0)
	check(is_equal_approx(provider.run.snapshot().elapsed, 11.0 / 60.0), "2x consumes tick zero and 11 combat steps")
	var wallet := _wallet(model)
	check(provider.abort_run() and not model.expedition_cleared(Expedition.stage_id_at(0)), "no abort reward")
	check(_wallet(model) == wallet, "abort leaves wallet unchanged")
	for member: Dictionary in model.state.roster:
		member.five.hp = 10000
		member.five.atk = 500
	provider.request_start()
	var deadline := Time.get_ticks_msec() + 20000
	while provider.run.active() and Time.get_ticks_msec() < deadline:
		provider.tick(0.05)
		OS.delay_usec(1000)
	check(model.expedition_cleared(Expedition.stage_id_at(0)), "first clear recorded")
	var terminal := provider._last_snap.duplicate(true)
	check(terminal.settlement.first_clear and terminal.settlement.xp == 0 and terminal.reward.xp == 0 and terminal.settlement.handbooks > 0 and terminal.reward.handbooks == terminal.settlement.handbooks, "real v2 payout")
	var balances: Dictionary = model.state.five_class.duplicate(true)
	wallet = _wallet(model)
	provider._settle(terminal)
	check(_wallet(model) == wallet, "duplicate leaves wallet unchanged")
	check(model.state.five_class == balances, "duplicate terminal frame cannot pay twice")
	check(provider._repeat_clock == 0.0 and not terminal.settlement.auto, "first clear awaits manual next")
	# Older saves may still contain a first-clear auto-advance checkpoint.
	provider._repeat_clock = Provider.REPEAT_DELAY
	var saved := provider.checkpoint()
	provider._repeat_clock = 0.0
	var resumed_model := Model.new()
	resumed_model.state = model.state.duplicate(true)
	var resumed := Provider.new(resumed_model)
	check(resumed.resume_checkpoint(saved), "restore a first-clear countdown")
	resumed.tick(Provider.REPEAT_DELAY + 1.0)
	check(resumed.stage_index == 1 and resumed._deploying and not resumed.run.active(),
		"restored countdown waits for next-stage deployment")
	resumed.cancel_deployment()
	provider.settle_next()
	provider.tick(Provider.REPEAT_DELAY + 1.0)
	check(provider.stage_index == 1 and provider._deploying and not provider.run.active()
		and not model.expedition_party_locked(0) and model.state.five_class.assignments[0] == 0,
		"manual next preserves certified income during deployment")
	check(provider.recall_deployed_hero("mage").ok and provider.quick_deploy_bench_hero("mage").ok,
		"the next formation can be edited before combat")
	check(provider.confirm_deployment().ok and provider.run.active() and model.state.five_class.assignments[0] == 0,
		"next challenge keeps the previous certified assignment")
	wallet = _wallet(model)
	provider.run._play._status = "error"
	provider.run._play._append_error("injected playback fault")
	provider.tick(0.05)
	check(not provider.run.active() and not provider.run.finished() and provider._repeat_clock <= 0.0, "stop failed session")
	check(not model.expedition_cleared(Expedition.stage_id_at(1)), "no reward or legacy retry on failure")
	check(_wallet(model) == wallet, "playback fault leaves wallet unchanged")
	provider.request_deploy()
	check(provider._deploying, "team released")
	provider.cancel_deployment()

	for stage in Expedition.total_stages():
		var map := Expedition.map_of(stage)
		var tiles: Array = Expedition.deployable_cells(map).fixed
		if tiles.is_empty():
			continue
		provider.stage_index = stage
		provider._deploying = true
		provider._deploy_cells = Expedition.resolve_placements(map, state.party, state.roster, state.slots)
		var original := provider._deploy_cells.duplicate()
		check(not provider.move_deployment("mage", original.knight).ok and provider._deploy_cells == original, "atomic F swap")
		check(not provider.toggle_deployment_fixed("mage").ok, "cannot unfix F")
		provider.cancel_deployment()
		break

func _playback(party: Array, roster: Array, slots: Dictionary) -> void:
	var run := Expedition.new()
	for member: Dictionary in roster:
		member.five.hp = 10000
		member.five.atk = 500
	var stage := 0
	while Expedition.wave_count(stage) < 3:
		stage += 1
	check(run.begin(stage, party, roster, 42, {}, slots).is_empty(), "begin playback")
	var first := run.snapshot()
	check(first.get("core_v2", false) and first.wave_seconds == 600 and first.units.size() > party.size(), "initial frame")
	check(run.drain_codex_events().defeated.is_empty(), "prefill has no public kills")
	if not first.units.is_empty():
		first.units[0].hp = -1
		check(run.snapshot().units[0].hp > 0, "detached frame")
	var limit := Time.get_ticks_msec() + 20000
	var seen := {}
	var defeated := 0
	while run.active() and Time.get_ticks_msec() < limit:
		run.tick(2.0 / 60.0)
		var snap := run.snapshot()
		if not seen.has(snap.wave):
			check(snap.wave_seconds == 600.0 and snap.wave_elapsed == snap.elapsed, "wave change keeps cumulative time")
		seen[snap.wave] = true
		defeated += run.drain_codex_events().defeated.size()
		OS.delay_usec(1000)
	var final := run.snapshot()
	var kills := 0
	for stats: Dictionary in final.unit_stats.values():
		kills += stats.kills
	var count := 0
	for wave: Dictionary in Expedition.template_of(stage).waves:
		count += wave.enemies.size()
	print("Playback ", [stage, final.result, seen, final.elapsed, kills, defeated, count])
	check(run.finished() and final.result == "victory" and seen.size() == final.waves, "multi-wave finish")
	check(kills == count and defeated == count, "one kill and codex entry per enemy")
	check(run.begin(stage, party, roster, 43, {}, slots).is_empty(), "repeat playback")
	run.close()
	check(not run.active() and run.drain_codex_events().defeated.is_empty(), "abort discards future")

func _fresh_party() -> void:
	var fresh := Model.new()
	check(fresh.state.party == ["rogue", "ranger"], "new starter duo")
	_starter_playback(fresh, false)
	var legacy := Model.new()
	legacy.state.camp_hub.erase("guide_tasks")
	legacy.state.roster[1] = Setup.Five.member("cleric", 1)
	legacy.state.five_class.members.cleric = Setup.Five.development(1)
	legacy.state.party = ["rogue", "cleric"]
	legacy.sync_profiles()
	_starter_playback(legacy, true)


func _starter_playback(model: Model, healer: bool) -> void:
	var provider := Provider.new(model)
	provider.stage_index = 0
	provider.request_start()
	check(provider.run.active(), "fresh five-class save can start")
	var deadline := Time.get_ticks_msec() + 30000
	var hostile_lock := false
	var healer_seen := false
	var healed := 0.0
	var damage := 0.0
	var deaths := 0
	var feedback := false
	var charging := false
	var released := false
	while provider.run.active() and Time.get_ticks_msec() < deadline:
		provider.tick(1.0 / 30.0)
		var snap := provider.run.snapshot()
		for unit in snap.units:
			if unit.get("class_id") == "priest" and unit.team == "red":
				healer_seen = true
				var target := String(unit.get("target_id", ""))
				for candidate in snap.units:
					if candidate.id == target and candidate.team != unit.team:
						hostile_lock = true
		feedback = feedback or not snap.hits.is_empty()
		for unit: Dictionary in snap.units:
			if unit.team == "blue":
				charging = charging or float(unit.get("skill_charge", 0)) > 0.0
				released = released or int(unit.get("skill_casts", 0)) > 0
		OS.delay_usec(1500)
	var final := provider.run.snapshot()
	for stats: Dictionary in final.unit_stats.values():
		if stats.hero_id == "cleric":
			check(stats.healing > 0 and stats.damage_dealt == 0, "cleric only heals, never damages enemies")
		healed += stats.healing
		damage += stats.damage_dealt
		deaths += stats.deaths
	check(healer_seen == healer and not hostile_lock, "live priest never locks an enemy")
	print("Fresh ", [final.result, final.elapsed, healed, damage, deaths])
	check(provider.run.finished() and final.result == "victory" and damage > 0 and feedback, "fresh party wins with combat feedback")
	check(charging and released, "enemy windup and release reach the live playback snapshots")
	check((healed > 0 if healer else healed == 0) and provider.run.drain_revives().is_empty(), "priest heals without legacy revive")
	provider.run.close()


func _hit_energy() -> void:
	var state := Setup.Five.fresh()
	var team := ["ranger", "cleric", "knight"]
	var roster := []
	for id in team:
		var member := Setup.Five.member(id, 1)
		state.five_class.members[id] = Setup.Five.development(1)
		state.five_class.members[id].merge({"tech":1, "ult":1}, true)
		member.five = Setup.Five.profile(member, state.five_class, false)
		roster.append(member)
	var cells := Expedition.resolve_placements(Expedition.map_of(19), team, roster, state.slots)
	var setup := Setup.build(19, team, roster, 42, cells, state.slots, {})
	var sim := Sim.new()
	check(sim.start_wave(setup, 0).is_empty(), "energy wave")
	var u: Dictionary = sim._units_by_id
	var initial := float(u.p0.energy)
	sim._release_attack(u.p0, u.e00, 10, [])
	check(u.p0.energy == initial and sim._projectiles.size() == 1, "arrow release grants no energy")
	sim._projectiles.clear()
	check(u.p0.energy == initial, "lost projectile grants no energy")
	var entry := {"source_id":"p0", "target_id":"e00", "amount":1.0, "kind":"arrow", "position":u.e00.position, "release_tick":20}
	sim._apply_damage([entry], 30)
	check(u.p0.energy == initial + u.p0.release_energy, "hit grants one charge")
	entry.target_id = "e01"
	check(u.has("e01"), "second recipient for energy test")
	sim._apply_damage([entry], 30)
	check(u.p0.energy == initial + u.p0.release_energy, "same release grants only one charge")
	sim.drain_events()
	sim.class_combat.shield(u.p2, u.p2, 6, 4, "tech")
	sim.class_combat.tag(u.p0, "share", 4, {"source":"p2", "fraction":0.4})
	u.p0.armor = 0
	sim._apply_damage([{"source_id":"e00", "target_id":"p0", "amount":40, "position":u.p0.position, "kind":"melee"}], 40)
	sim._flush_skills(40)
	var credits := {}
	for event in sim.drain_events():
		if event.type in ["share", "absorb"] and event.source_id == "p2":
			credits[event.type] = credits.get(event.type, 0) + event.amount
	check(credits.get("share") == 16 and credits.get("absorb") == 6, "credit native guard and shield once")
	u.p0.hp = u.p0.max_hp
	u.p2.hp = u.p2.max_hp
	var healing := float(u.p1.energy)
	u.p2.position = u.p1.position
	sim._healers.heal_after_damage(sim, 0)
	check(u.p1.energy == healing, "no patient no energy")
	u.p2.hp -= 40
	sim.class_combat.control(u.p1, "stun", 1)
	sim._healers.heal_after_damage(sim, 89)
	check(u.p1.energy == healing and u.p2.hp == u.p2.max_hp - 40, "monster stun stops priest basic healing and energy")
	sim.class_combat.clear_tag(u.p1, "stun")
	sim._healers.heal_after_damage(sim, 90)
	check(u.p1.energy == healing + u.p1.release_energy, "effective basic heal grants one charge")


func _hero_kits() -> void:
	var state := Setup.Five.fresh()
	for variant in 5:
		var team := []
		var roster := []
		for job in ["knight", "rogue", "cleric", "ranger", "mage"]:
			var id: String = Setup.Five.book.roles[job].ids[variant]
			team.append(id)
			var member := Setup.Five.member(id, 22)
			state.five_class.members[id] = Setup.Five.development(22)
			state.five_class.members[id].merge({"tech":1, "ult":1}, true)
			member.five = Setup.Five.profile(member, state.five_class, false)
			roster.append(member)
		var cells := Expedition.resolve_placements(Expedition.map_of(19), team, roster, state.slots)
		var setup := Setup.build(19, team, roster, 42, cells, state.slots, {})
		var sim := Sim.new()
		check(sim.start_wave(setup, 0).is_empty(), "kit wave %d" % variant)
		var kits: RefCounted = sim.class_combat
		var units: Dictionary = sim._units_by_id
		for id in kits.profiles:
			var actor: Dictionary = units[id]
			actor.hp *= 0.3
			actor.energy = 100
			actor.position = units.e00.position
			kits.actors[id].skill_at = 0
			kits.actors[id].full_at = 0
			check(kits.passive(actor), "passive unlock " + kits.profiles[id].id)
		units.e00.target_id = "p0"
		kits.now = 240
		kits.advance()
		kits.finish_actions()
		var casts := {}
		for event in sim.drain_events():
			if event.type == "cast":
				casts[event.source_id + event.kind] = true
		for id in kits.profiles:
			check(casts.has(id + "tech"), "tech " + kits.profiles[id].id)
			check(casts.has(id + "ult") and units[id].energy == 0, "ult " + kits.profiles[id].id)
		check(not kits.hits.any(func(hit): return hit.source_id == "p2"), "support only")
		check(sim.start_wave(setup, 0).is_empty() and sim.class_combat.now == 0 and sim.class_combat.delayed.is_empty(), "kit reset")


func _rogue_weapon_hits() -> void:
	for mode in ["counter", "timeout", "blocked", "direct"]:
		var id := "rogue" if mode == "direct" else "rogue5"
		var state := Setup.Five.fresh()
		var member := Setup.Five.member(id, 85)
		var dev := Setup.Five.development(85)
		dev.tech = 5
		dev.items.weapon = Setup.Five.new_item(state.five_class, "weapon", 1, 0, "rogue")
		state.five_class.members[id] = dev
		member.five = Setup.Five.profile(member, state.five_class)
		var cells := Expedition.resolve_placements(Expedition.map_of(0), [id], [member], state.slots)
		var setup := Setup.build(0, [id], [member], 7, cells, state.slots, {})
		var sim := Sim.new()
		check(sim.start_wave(setup, 0).is_empty(), "rogue weapon wave " + mode)
		var kits = sim.class_combat
		var units := sim._units_by_id
		var hero: Dictionary = units.p0
		units.e00.position = hero.position + Vector2(0.7, 0)
		units.e01.position = hero.position + Vector2(1.6, 0)
		for enemy in [units.e00, units.e01]:
			enemy.max_hp = 10000.0
			enemy.hp = 10000.0
			enemy.armor = 0.0
		kits.actors.p0.skill_at = 0
		kits.tick_skills()
		if mode != "direct":
			check(kits.hits.is_empty(), "stance alone cannot cleave " + mode)
			if mode == "counter":
				kits.strike(units.e01, hero, 10, "melee")
				sim._flush_skills(0)
			else:
				if mode == "blocked": kits.shield(units.e00, units.e00, 5000.0, 4, "tech")
				for tick in 120: kits.before_skills()
		sim._flush_skills(120)
		var neighbor: Dictionary = units.e00 if mode == "counter" else units.e01
		var expected: float = 0.0 if mode == "blocked" else hero.damage * 0.42
		check(is_equal_approx(10000.0 - neighbor.hp, expected), "single cleave at resolved target " + mode)
		if mode == "counter":
			for tick in 120: kits.before_skills()
			check(kits.hits.is_empty(), "consumed counter cannot cleave again at timeout")


func _gear_recovery() -> void:
	var state := Setup.Five.fresh()
	var party := ["knight", "rogue", "cleric", "ranger", "mage"]
	var roster := []
	var f: Dictionary = state.five_class
	for id in party:
		var member := Setup.Five.member(id, 22)
		var d := Setup.Five.development(22)
		d.copies = 3
		f.members[id] = d
		for slot in Setup.Five.SLOTS:
			var style := 0
			if slot == "armor":
				style = int({"knight":2, "rogue":1}.get(id, 0))
			if slot == "trinket":
				style = 2 if id == "cleric" else 1
			d.items[slot] = Setup.Five.new_item(f, slot, style, 3, Setup.Five.job(id))
			f.inventory[d.items[slot]].enhance = 4
		member.five = Setup.Five.profile(member, f)
		roster.append(member)
	var cells := Expedition.resolve_placements(Expedition.map_of(19), party, roster, state.slots)
	var setup := Setup.build(19, party, roster, 42, cells, state.slots, {})
	var sim := Sim.new()
	check(sim.start_wave(setup, 0).is_empty(), "gear wave initializes")
	var units: Dictionary = sim._units_by_id
	var priest: Dictionary = units.p2
	var knight: Dictionary = units.p0
	var rogue: Dictionary = units.p1
	var guard: Dictionary = units.p3
	var foe: Dictionary = units.e00
	check(priest.aid_given_pct == 11.5 and knight.aid_received_pct == 10, "purple +4 outgoing and allied incoming")
	check(is_equal_approx(Setup.Priest.aid_multiplier(priest, knight), 1.2265), "aid modifiers multiply")
	check(Setup.Priest.aid_multiplier(knight, knight) == 1.0, "no incoming bonus for self")
	knight.position = priest.position
	knight.hp -= 100
	# Hold the base heal at 12 while exercising both equipment multipliers.
	priest.damage = 120000.0 / float(sim.class_combat.profiles[priest.id].basic_heal_bp)
	sim._healers.heal_after_damage(sim, 0)
	check(knight.hp == knight.max_hp - 85, "single rounding after both multipliers")
	sim._healers.heal_after_damage(sim, 90)
	check(knight.hp == knight.max_hp - 72, "saturation uses actual healing")
	knight.hp = knight.max_hp - 0.5
	sim._healers.heal_after_damage(sim, 180)
	check(knight.hp == knight.max_hp and sim.drain_events().back().amount == 0.5, "only effective healing logged")
	var hit := {"source_id":foe.id, "amount":100.0, "kind":"melee"}
	guard.armor = 100
	check(is_equal_approx(sim._damage_amount(hit, guard), 45.5) and is_equal_approx(sim._damage_amount(hit, guard), 65.0), "guard once after armor")
	rogue.armor = 0
	rogue.max_hp = 200.0
	rogue.hp = 200.0
	rogue.hp -= sim._damage_amount(hit, rogue)
	check(sim._regen_units.is_empty(), "exactly half is not below half")
	hit.amount = 10
	rogue.hp -= sim._damage_amount(hit, rogue)
	sim._resolve_recovery(119)
	check(rogue.hp == 90, "no early recovery")
	sim._resolve_recovery(120)
	check(rogue.hp == 98, "first recovery two seconds later")
	sim._resolve_recovery(240)
	check(rogue.hp == 106, "second recovery four seconds later")
	rogue.hp -= sim._damage_amount(hit, rogue)
	check(sim._regen_units.is_empty(), "low HP recovery only once per wave")
	knight.hp = 0
	sim._resolve_recovery(478)
	check(rogue.hp == 96, "no early recovery")
	sim._resolve_recovery(479)
	sim._resolve_recovery(480)
	check(rogue.hp == 96 and knight.hp == 0, "no tent heal at eight seconds")
	check(sim.start_wave(setup, 0).is_empty() and sim._units_by_id.p3.first_hit_guard and sim._units_by_id.p1.low_hp_regen, "new wave resets gear")
	_buffer_equivalence(setup)


func _buffer_equivalence(setup: Dictionary) -> void:
	const Run = preload("res://scripts/battle_core/pve_v2/v2_run.gd")
	const Buffer = preload("res://scripts/battle_core/pve_v2/v2_buffer.gd")
	var direct := Run.new()
	direct.compact_playback = true
	check(direct.begin(setup).is_empty(), "direct run starts")
	var frames := []
	direct.pump(1201, frames)
	var kinds := {}
	for frame in frames:
		for event in frame.get("events", []):
			if event.type == "heal":
				kinds[event.kind] = true
	check(kinds.has("skill"), "hero healing reaches playback")
	# Isolate equipment from active healing, which can prevent the half-HP trigger.
	var gear_only := setup.duplicate(true)
	for placement in gear_only.placements:
		placement.stats.erase("kit_profile")
	var control := Run.new()
	control.compact_playback = true
	check(control.begin(gear_only).is_empty(), "gear control starts")
	var control_frames := []
	control.pump(1, control_frames)
	# Force a nonlethal threshold crossing before the first exchange. Give the
	# wearer enough reserve to survive until the delayed heal, independent of DPS.
	var wearer: Dictionary = control._sim._units_by_id.p1
	wearer.max_hp = 100000.0
	wearer.hp = wearer.max_hp
	wearer.armor = 0
	wearer.hp -= control._sim._damage_amount({"source_id":"e00", "amount":60000.0, "kind":"melee"}, wearer)
	check(wearer.hp > 0 and wearer.hp < wearer.max_hp * 0.5 and not wearer.low_hp_regen, "armor threshold crossed alive")
	control.pump(1200, control_frames)
	var recovery := {}
	for frame in control_frames:
		for event in frame.get("events", []):
			if event.type == "heal":
				recovery[event.kind] = true
	check(recovery.has("priest_heal") and not recovery.has("camp_tent") and recovery.has("armor_regen"), "battle keeps priest and armor recovery without tent")
	var queue := Buffer.new()
	queue.compact_playback = true
	for delay in [0, 2000]:
		check(queue.begin(setup, {}, {"diagnostic_step_delay_usec":delay, "diagnostic_delay_every_ticks":3}).is_empty(), "buffer starts")
		queue.start()
		var cursor := 0
		var deadline := Time.get_ticks_msec() + 52000
		while cursor < frames.size() and Time.get_ticks_msec() < deadline:
			var packet := queue.try_pop()
			if packet.is_empty():
				if not queue.get_errors().is_empty():
					break
				OS.delay_usec(1000)
				continue
			if var_to_bytes(packet) != var_to_bytes(frames[cursor]):
				break
			cursor += 1
		queue.close()
		check(cursor == frames.size(), "buffer delay %d identical frames %d/%d" % [delay, cursor, frames.size()])


func _effect_setup() -> Dictionary:
	var model := Model.new()
	var state: Dictionary = model.state
	state.party = ["rogue", "knight", "cleric"]
	state.roster[1] = Setup.Five.member("cleric", 1)
	state.five_class.members.cleric = Setup.Five.development(1)
	state.roster.append(Setup.Five.member("knight", 1))
	var f: Dictionary = state.five_class
	f.members.knight = Setup.Five.development(1)
	f.members.knight.guard = "rogue"
	f.members.rogue.items.trinket = Setup.Five.new_item(f, "trinket", 0, 2, "rogue")
	model.sync_profiles()
	# Synthetic energy probe needs a caster with an active ultimate.
	var caster: Dictionary = state.roster[0].five
	caster.ult = 1
	var cells := Expedition.resolve_placements(Expedition.map_of(0), state.party, state.roster, state.slots)
	return Setup.build(0, state.party, state.roster, 62, cells, state.slots, {})


func effect_trial(number: int) -> Dictionary:
	var setup := _effect_setup()
	var sim := Sim.new()
	if number == 10:
		setup.placements[1].stats.abilities = [{"id":"cover", "target":"guard", "cooldown":120,
			"effects":[{"kind":"shield","amount":18,"duration":90}]}]
	var errors := sim.start_wave(setup, 0)
	if not errors.is_empty():
		return {"ok":false, "result":str(errors)}
	var a: Dictionary = sim._units_by_id.p0
	var b: Dictionary = sim._units_by_id.p1
	var foe: Dictionary = sim._units_by_id.e00
	var fx := sim.effects
	var ok := false
	var result := ""
	var hit := {"id":"hit", "effects":[{"kind":"damage","amount":40}]}
	a.armor = 0
	b.armor = 0
	foe.armor = 0
	match number:
		1:
			var ward := {"id":"ward","effects":[{"kind":"shield","amount":25,"duration":60}]}
			fx.cast(sim, b, a, ward)
			fx.cast(sim, foe, a, hit)
			result = "40 − 25 → HP −%d" % (a.max_hp - a.hp)
			ok = a.hp == a.max_hp - 15 and a.effects.is_empty()
		2:
			var buff := {"id":"buff","effects":[{"kind":"power","amount":0.2,"duration":5,"limit":2}]}
			for i in 3:
				sim._tick = i
				fx.cast(sim, a, a, buff)
			var peak := float(a.power_factor)
			sim._tick = 7
			fx.advance(sim, 7)
			result = "×1.00 → ×%.2f → ×%.2f" % [peak, a.power_factor]
			ok = is_equal_approx(peak, 1.4) and a.power_factor == 1
		3:
			var initial := float(a.energy)
			fx.gain(a, 500)
			var capped := float(a.energy)
			var ult := {"id":"ult","slot":"ult","effects":[{"kind":"damage","amount":1}]}
			fx.cast(sim, a, foe, ult)
			var spent := float(a.energy)
			for i in 60:
				fx.advance(sim, i)
			result = "%d → %d → %d → %.1f" % [initial, capped, spent, a.energy]
			ok = initial == 28 and capped == 100 and spent == 0 and is_equal_approx(a.energy, 2)
		4:
			hit.cooldown = 60
			var first := fx.cast(sim, a, foe, hit)
			sim._tick = 59
			var blocked := not fx.cast(sim, a, foe, hit)
			sim._tick = 60
			ok = first and blocked and fx.cast(sim, a, foe, hit)
			result = "0 / 59 / 60   %s / %s / %s" % [first, not blocked, a.cooldowns.hit == 120]
		5:
			a.phase = "windup"
			a.release_tick = 1
			fx.cast(sim, foe, a, {"id":"stop","effects":[{"kind":"stun","duration":2},{"kind":"silence","duration":4}]})
			var halted: bool = a.phase == "cooldown" and a.move_speed == 0 and not sim._unit_can_attack(a, foe)
			sim._tick = 2
			fx.advance(sim, 2)
			var muted := not fx.cast(sim, a, foe, hit)
			sim._tick = 4
			fx.advance(sim, 4)
			ok = halted and muted and a.move_speed == a.base_speed and fx.cast(sim, a, foe, hit)
			result = "Interrupt %s · Silence %s · Release %s" % [halted, muted, ok]
		6:
			var start: Vector2 = a.position
			fx.cast(sim, foe, a, {"id":"push","effects":[{"kind":"push","amount":100}]})
			var stop: Vector2 = a.position
			var distance := start.distance_to(stop)
			a.fixed = true
			fx.cast(sim, foe, a, {"id":"pull","effects":[{"kind":"pull","amount":1}]})
			ok = distance > 0 and distance < 100 and sim._terrain.segment_clear(start, stop) and a.position == stop
			result = "100 → %.3f · Fixed Δ %.1f" % [distance, stop.distance_to(a.position)]
		7:
			a.hp -= 30
			var before := float(a.hp)
			fx.cast(sim, foe, a, {"id":"burn","effects":[{"kind":"dot","amount":8,"duration":120,"period":60}]})
			fx.cast(sim, b, a, {"id":"restore","effects":[{"kind":"hot","amount":3,"duration":120,"period":60}]})
			for i in range(1, 122):
				sim._tick = i
				fx.advance(sim, i)
			result = "2 × (−8 + 3) → HP %.1f" % (a.hp - before)
			ok = a.hp == before - 10 and a.effects.is_empty()
		8:
			fx.cast(sim, foe, a, {"id":"root","effects":[{"kind":"root","duration":40}]})
			fx.cast(sim, b, a, {"id":"buff","effects":[{"kind":"power","duration":30,"amount":0.5},{"kind":"haste","duration":60,"removable":false,"amount":0.1}]})
			var count := int(a.effects.size())
			fx.cast(sim, b, a, {"id":"cleanse","effects":[{"kind":"cleanse"}]})
			var clean := int(a.effects.size())
			fx.cast(sim, foe, a, {"id":"dispel","effects":[{"kind":"dispel","count":3}]})
			result = "%d → %d → %d" % [count, clean, a.effects.size()]
			ok = count == 3 and clean == 2 and a.effects.size() == 1 and a.effects[0].kind == "haste"
		9:
			fx.cast(sim, b, b, {"id":"ward","effects":[{"kind":"shield","amount":6,"duration":60}]})
			fx.cast(sim, b, a, {"id":"guard","effects":[{"kind":"guard","amount":0.4,"duration":60}]})
			fx.cast(sim, foe, a, hit)
			result = "40 →  −%d / −%d" % [a.max_hp - a.hp, b.max_hp - b.hp]
			ok = a.hp == a.max_hp - 24 and b.hp == b.max_hp - 10
		10:
			const Run = preload("res://scripts/battle_core/pve_v2/v2_run.gd")
			const Buffer = preload("res://scripts/battle_core/pve_v2/v2_buffer.gd")
			var run := Run.new()
			run.compact_playback = true
			run.begin(setup)
			var frames := []
			run.pump(125, frames)
			var queue := Buffer.new()
			queue.compact_playback = true
			queue.begin(setup, {}, {"capacity_ticks":64,"prefill_ticks":8})
			queue.start()
			var cursor := 0
			var casts := 0
			var deadline := Time.get_ticks_msec() + 15000
			while cursor < frames.size() and Time.get_ticks_msec() < deadline:
				var packet := queue.try_pop()
				if packet.is_empty():
					if not queue.get_errors().is_empty():
						break
					OS.delay_usec(1000)
					continue
				if var_to_bytes(packet) != var_to_bytes(frames[cursor]):
					break
				for event in packet.get("events", []):
					if event.type == "cast" and event.target_id == "p0":
						casts += 1
				cursor += 1
			queue.close()
			ok = cursor == 125 and casts == 2
			result = "%d / 125 · Cast × %d" % [cursor, casts]
	return {"ok":ok, "result":result}
