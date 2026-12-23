extends RefCounted
## Formal campaign -> immutable-by-ownership PvE input. Never imports laboratory files.
const STAGE_SECONDS := 600
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Config = preload("res://scripts/battle_core/point_circle/config.gd")
const Priest = preload("res://scripts/battle_core/pve_v2/priest.gd")
const Five = preload("res://scripts/models/roster/five_class_rules.gd")
const Mapper = preload("res://scripts/models/roster/stat_mapper.gd")
const Data = preload("res://scripts/models/game_data.gd")


static func _classes() -> Dictionary:
	var classes := Config.classes()
	var priest: Dictionary = classes.mage.duplicate(true)
	var definition := Priest.definition()
	var radius := float(definition.radius)
	definition.erase("radius")
	priest.merge(definition, true)
	priest.body_size = Vector2.ONE * radius * 2.0
	priest.hurt_radius = radius
	classes[Priest.ID] = priest
	return classes


static func _stats(member: Dictionary, arch: String, mods: Dictionary) -> Dictionary:
	if member.has("five"):
		var p: Dictionary = member.five
		var stats := {"hp": float(p.hp), "damage": float(p.atk), "armor": float(p.def),
			"range": float(p.range), "attack_interval": float(p.interval)}
		var energy: Array = Five.book.roles[arch].energy
		var bonus := float(p.ti) if p.get("trinket", -1) == 0 else 0.0
		stats["initial_energy"] = int(energy[0]) + bonus
		stats["release_energy"] = int(energy[1])
		stats["energy_rate"] = int(energy[2])
		if p.has("branch_passive") and not p.ult:
			stats.initial_energy = 0
			stats.release_energy = 0
			stats.energy_rate = 0
		match int(p.get("armor", -1)):
			0: stats["first_hit_guard"] = true
			1: stats["low_hp_regen"] = true
			2: stats["aid_received_pct"] = 10
		if arch == "cleric":
			if p.get("trinket", -1) == 2:
				stats["aid_given_pct"] = float(p.get("ti", 0))
			if p.has("basic_heal_bp"):
				stats.heal_base = float(p.atk) * float(p.basic_heal_bp) / 10000.0
			else:
				stats.heal_base = Priest.HEAL * float(p.atk) / float(Five.book.heroes[p.id].atk)
			stats.attack_interval = Priest.INTERVAL
		return stats
	# Pre-five-class saves use their original growth values, without effective-HP conversion.
	var base := Mapper.baseline(Mapper.battle_class(arch))
	var growth := Data.growth_multipliers(member, mods)
	var spec := Data.spec_of(arch, String(member.get("spec", "")))
	return {"legacy_pose": true, "hp": base.hp * growth.hp, "damage": base.damage * growth.damage,
		"attack_interval": base.attack_interval * growth.interval,
		"range": Data.attack_range(Data.hero(arch), spec, mods),
		"armor": Data.armor(int(member.level)) + float(spec.get("armor", 0)) + float(mods.get("armor", 0))}


static func enemy_armor(stage_index: int, boss: bool) -> int:
	return 3 * Expedition.region_of(stage_index) + (4 if boss else 0)


static func _invalid() -> Dictionary:
	var errors: Array[String] = [GameText.battle_ui("expedition_provider.incomplete")]
	return {"ok": false, "errors": errors}


static func build(stage_index: int, party: Array, roster: Array, random_seed: int, placements: Dictionary,
		slots: Dictionary, unit_mods: Dictionary, fixed: Dictionary = {}, race_ability: String = "") -> Dictionary:
	var errors: Array[String] = []
	var map_data := Config.normalize_map(Expedition.map_of(stage_index), errors)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	if not map_data.has("terrain"):
		var rows: Array[String] = []
		for y in int(map_data.height):
			rows.append(".".repeat(int(map_data.width)))
		map_data.terrain = rows
	if party.is_empty() or party.size() > Data.PARTY_LIMIT or party.size() != placements.size():
		return _invalid()
	var players := []
	var seen := {}
	var occupied := {}
	for id: String in party:
		var member := Expedition._member(roster, id)
		if member.is_empty() or seen.has(id) or not placements.get(id) is Vector2i:
			return _invalid()
		var cell: Vector2i = placements[id]
		var arch := Expedition.hero_archetype(id, roster, slots)
		var cid := Expedition.hero_class_id(id, roster, slots)
		if occupied.has(cell) or not Expedition.is_cell_deployable(map_data, cell, cid).ok:
			return _invalid()
		seen[id] = true
		occupied[cell] = true
		var held := Expedition.terrain_at(map_data, cell) == "F" or bool(fixed.get(id, false))
		if held and not Expedition.is_ranged_class(cid):
			return _invalid()
		players.append({"id": "p%d" % players.size(), "hero_id": id, "class_id": cid,
			"visual": Expedition.hero_visual_id(id, arch, slots, member), "cell": cell, "team": "red",
			"position": Vector2(cell) + Vector2.ONE * 0.5, "fixed": held,
			"stats": _stats(member, arch, unit_mods.get(id, {}))})
	for player: Dictionary in players:
		var profile: Dictionary = Expedition._member(roster, player.hero_id).get("five", {})
		if not profile.is_empty():
			player.stats["kit_profile"] = profile.duplicate(true)
			var kit: Dictionary = player.stats.kit_profile
			kit.progression_v2 = true
			kit.gear_effects = kit.get("gear_effects", {})
			if kit.get("job") == "cleric" and not kit.has("basic_heal_bp"):
				kit.basic_heal_bp = roundi(Priest.HEAL * 10000.0 / float(Five.book.heroes[kit.id].atk))
		var ally := party.find(profile.get("guard", ""))
		if ally >= 0:
			player.stats["guard_id"] = players[ally].id
	var waves := []
	var templates := {}
	for wave: Dictionary in Expedition.template_of(stage_index).waves:
		var enemies := []
		occupied.clear()
		for raw: Dictionary in wave.enemies:
			var cell := Vector2i(int(raw.cell[0]), int(raw.cell[1]))
			if occupied.has(cell) or Expedition.deployment_at(map_data, cell) != "2" or Expedition.terrain_at(map_data, cell) == "#":
				return _invalid()
			occupied[cell] = true
			var cid := Expedition.enemy_class_id(stage_index, raw)
			var boss := bool(raw.get("boss", false))
			var def := Expedition.wave_enemy_stats(stage_index, raw, not race_ability.is_empty())
			var stats := {"hp": def.hp, "damage": def.damage, "range": def.range,
				"attack_interval": def.attack_interval, "is_boss": boss, "armor": def.armor,
				"move_speed": def.move_speed, "ability": def.ability, "first": def.first, "cooldown": def.cooldown}
			if stage_index == 4 and boss:
				stats.erase("ability")
				stats["ruin_turret"] = true
			templates[cid] = {"class_id": cid}
			enemies.append({"id": "e%02d" % enemies.size(), "class_id": cid, "template_id": cid,
				"cell": cell, "unit_id": "e%02d" % enemies.size(), "fixed": false, "position": Vector2(cell) + Vector2.ONE * 0.5,
				"visual": Expedition.enemy_visual(stage_index, String(raw.class_id), boss),
				"is_boss": boss, "stats": stats})
		var reserves := []
		if stage_index == 4:
			for enemy: Dictionary in enemies:
				if enemy.is_boss:
					enemy.fixed = true
					continue
				var guard: Dictionary = enemy.duplicate(true)
				guard.id += "_reserve"
				guard.unit_id = guard.id
				reserves.append(guard)
		waves.append({"enemies": enemies, "reserves": reserves})
	return {"ok": true, "errors": errors, "expedition": true, "map": map_data, "race_ability": race_ability,
		"placements": players, "classes": _classes(), "templates": templates, "waves": waves,
		"rules": {"default_seed": random_seed, "total_ticks": roundi(STAGE_SECONDS / Expedition.STEP), "timeout": STAGE_SECONDS}}
