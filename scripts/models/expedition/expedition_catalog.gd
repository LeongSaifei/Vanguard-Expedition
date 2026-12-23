extends RefCounted
## Validates campaign routes against the same deployment rules used to start a wave.
const Config = preload("res://scripts/battle_core/point_circle/config.gd")
const CampaignSkills = preload("res://scripts/battle_core/pve_v2/campaign_skills.gd")
const Names = preload("res://scripts/models/roster/character_names.gd")
const STAGES_PER_REGION := 5
const REGIONS_PER_ACT := 10
const DUEL_STAGE := 5
const MAX_ENEMIES := 5

const LAYOUTS_PATH := "res://data/expedition/layouts.json"
const CAMPAIGN_PATH := "res://data/expedition/campaign.json"


static func layout_id(layouts: Dictionary, index: int) -> String:
	var slot := index % STAGES_PER_REGION
	var by_stage: Dictionary = layouts.by_stage
	var defaults: Array = layouts.default_by_slot
	return str(by_stage.get(stage_id(index), by_stage.get(_legacy_id(index), defaults[slot])))


static func stage_id(index: int) -> String:
	return "stage_%03d" % (index + 1)


static func _legacy_id(index: int) -> String:
	return "r%d_s%d" % [index / STAGES_PER_REGION + 1, index % STAGES_PER_REGION + 1]


static func prepare_layouts(campaign: Dictionary, layouts: Dictionary, errors: Array[String]) -> Dictionary:
	if not layouts.get("maps") is Dictionary or not layouts.get("by_stage") is Dictionary or not layouts.get("default_by_slot") is Array:
		errors.append(LAYOUTS_PATH + ": expected maps, by_stage and default_by_slot")
		return {}
	var maps := {}
	for id: String in layouts.maps:
		var issues: Array[String] = []
		var map_data := Config.normalize_map(layouts.maps[id], issues)
		if map_data.get("id") != id:
			issues.append(GameText.battle_ui("expedition_catalog.prepare_layouts"))
		for issue in issues:
			errors.append("%s/maps/%s: %s" % [LAYOUTS_PATH, id, issue])
		if issues.is_empty():
			maps[id] = map_data
	_check_routes(layouts, maps, campaign.regions.size(), errors)
	return {"maps": maps, "by_stage": layouts.by_stage, "default_by_slot": layouts.default_by_slot}


static func _check_routes(layouts: Dictionary, maps: Dictionary, region_count: int, errors: Array[String]) -> void:
	if not maps.has("camp_road"):
		errors.append(LAYOUTS_PATH + "/maps: missing camp_road")
	if layouts.default_by_slot.size() != STAGES_PER_REGION:
		errors.append(LAYOUTS_PATH + "/default_by_slot: expected one layout per stage slot")
	for id in layouts.default_by_slot:
		if not (id is String) or not maps.has(id):
			errors.append("%s/default_by_slot: unknown layout %s" % [LAYOUTS_PATH, id])
	var accepted := {}
	for index in region_count * STAGES_PER_REGION:
		accepted[stage_id(index)] = true
		accepted[_legacy_id(index)] = true
	for key: String in layouts.by_stage:
		var id: Variant = layouts.by_stage[key]
		if not accepted.has(key) or not (id is String) or not maps.has(id):
			errors.append("%s/by_stage/%s: unknown stage or layout" % [LAYOUTS_PATH, key])


static func stage_template(campaign: Dictionary, index: int) -> Dictionary:
	var overrides: Dictionary = campaign.get("stage_overrides", {})
	return overrides.get(stage_id(index), campaign.stage_templates[index % STAGES_PER_REGION])


static func enemy_visual(campaign: Dictionary, index: int, class_id: String, boss: bool) -> String:
	var defaults: Dictionary = campaign.get("enemy_visuals", {})
	if index < 0 or index >= campaign.get("regions", []).size() * STAGES_PER_REGION:
		return "" if boss else String(defaults.get(class_id, ""))
	var region := index / STAGES_PER_REGION
	if boss:
		return String(campaign.boss_visuals[region]) if region < campaign.boss_visuals.size() else ""
	var lineups: Array = campaign.region_enemy_visuals
	var lineup: Dictionary = lineups[region] if region < lineups.size() else {}
	return String(lineup.get(class_id, defaults.get(class_id, "")))


static func enemy_class_id(campaign: Dictionary, index: int, enemy: Dictionary) -> String:
	var class_id := String(enemy.class_id)
	var visual := enemy_visual(campaign, index, class_id, bool(enemy.get("boss", false)))
	var override := String(Names.records.get(visual, {}).get("expedition_class", ""))
	return class_id if override.is_empty() else override


static func validate(campaign: Dictionary, layouts: Dictionary, errors: Array[String]) -> void:
	_check_visuals(campaign, errors)
	if campaign.stage_templates.size() != STAGES_PER_REGION:
		errors.append(CAMPAIGN_PATH + "/stage_templates: expected one template per stage slot")
		return
	if layouts.is_empty() or layouts.default_by_slot.size() != STAGES_PER_REGION:
		return
	var overrides: Dictionary = campaign.get("stage_overrides", {})
	var ids := {}
	for index: int in campaign.regions.size() * STAGES_PER_REGION:
		ids[stage_id(index)] = true
	for id in overrides:
		if not ids.has(id):
			errors.append("%s/stage_overrides/%s: unknown stage" % [CAMPAIGN_PATH, id])
	for index: int in campaign.regions.size() * STAGES_PER_REGION:
		var slot := index % STAGES_PER_REGION
		var template := stage_template(campaign, index)
		var path := "%s/stage_templates/%d" % [CAMPAIGN_PATH, slot]
		if overrides.has(stage_id(index)):
			path = "%s/stage_overrides/%s" % [CAMPAIGN_PATH, stage_id(index)]
		var duel := slot + 1 == DUEL_STAGE
		if template.waves.is_empty() or bool(template.get("duel", false)) != duel:
			errors.append(path + ": invalid duel flag or empty waves")
		var bosses := 0
		for wave_index in template.waves.size():
			var wave: Dictionary = template.waves[wave_index]
			var wave_path := "%s/waves/%d" % [path, wave_index]
			var placements: Array = []
			for enemy: Dictionary in wave.enemies:
				if bool(enemy.get("boss", false)):
					bosses += 1
					if wave_index != template.waves.size() - 1:
						errors.append(wave_path + ": boss must appear in the final wave")
				if enemy.cell.size() != 2 or not Config.CLASS_KEYS.has(enemy.class_id):
					errors.append(wave_path + ": invalid spawn cell or class " + String(enemy.class_id))
					continue
				var position := Vector2(float(enemy.cell[0]) + 0.5, float(enemy.cell[1]) + 0.5)
				placements.append({"id": "e%d" % placements.size(), "team": Config.TEAM_BLUE,
					"class_id": enemy_class_id(campaign, index, enemy), "position": position})
			var id := layout_id(layouts, index)
			var map_data: Dictionary = layouts.maps.get(id, {})
			if map_data.is_empty():
				continue
			for issue in Config.validate_deployment(map_data, placements, MAX_ENEMIES, {}, [Config.TEAM_BLUE]):
				errors.append("%s (%s / %s): %s" % [wave_path, stage_id(index), id, issue])
		if bosses != (1 if duel else 0):
			errors.append(path + ": expected exactly one boss for the duel template")


static func _check_visuals(campaign: Dictionary, errors: Array[String]) -> void:
	if campaign.regions.is_empty() or campaign.boss_visuals.size() != campaign.regions.size():
		errors.append(CAMPAIGN_PATH + "/boss_visuals: expected one boss visual per region")
	if campaign.region_enemy_visuals.size() != campaign.regions.size():
		errors.append(CAMPAIGN_PATH + "/region_enemy_visuals: expected one enemy table per region")
		return
	if campaign.boss_visuals.size() != campaign.regions.size():
		return
	# Each act uses the full roster once, with different escorts in the second act.
	for start in range(0, campaign.regions.size(), REGIONS_PER_ACT):
		var encounters := []
		for i in range(start, mini(start + REGIONS_PER_ACT, campaign.regions.size())):
			encounters.append(campaign.boss_visuals[i])
			encounters.append_array(campaign.region_enemy_visuals[i].values())
		_check_act(encounters, errors)


static func _check_act(encounters: Array, errors: Array[String]) -> void:
	var seen := {}
	for id: String in encounters:
		if not id.begins_with("Monsters/") or not Names.NAMES.has(id) or seen.has(id):
			errors.append(CAMPAIGN_PATH + "/visuals: unknown or repeated monster " + id)
		seen[id] = true
		var profile: Dictionary = Names.records.get(id, {}).get("expedition_combat", {})
		if not profile.get("ability") in CampaignSkills.ABILITIES:
			errors.append(CAMPAIGN_PATH + "/visuals: invalid enemy ability " + id)
		for key in ["interval", "reach", "speed", "first", "cooldown"]:
			var value: Variant = profile.get(key)
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) <= 0.0:
				errors.append(CAMPAIGN_PATH + "/visuals: invalid " + key + " on " + id)
