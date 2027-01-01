class_name GameCatalogView
extends RefCounted
## Read-only contract facade for view scripts that need static catalog metadata
## (job caps, economy constants, character titles/groups, neighbor profiles,
## shop/forge/codex/expedition read-only metadata) without importing mutable model modules directly.

const _GameData = preload("res://scripts/models/game_data.gd")
const _CharacterNames = preload("res://scripts/models/roster/character_names.gd")
const _CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const _CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const _CampNpcFestivals = preload("res://scripts/models/neighbors/camp_npc_festivals.gd")
const _CampNpcTrinkets = preload("res://scripts/models/neighbors/camp_npc_trinkets.gd")
const _Expedition = preload("res://scripts/models/expedition/expedition.gd")
const _ExpeditionDrops = preload("res://scripts/models/expedition/expedition_drops.gd")
const _Occasions = preload("res://scripts/models/camp/occasion_catalog.gd")
const _GameplayCatalog = preload("res://scripts/models/gameplay_catalog.gd")
const _BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const _ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const _Codex = preload("res://scripts/models/codex/codex.gd")
const _CodexItems = preload("res://scripts/models/codex/codex_item_catalog.gd")
const _CodexAlmanac = preload("res://scripts/models/codex/codex_almanac_catalog.gd")
const _CalendarModel = preload("res://scripts/models/camp/camp_calendar_model.gd")

const CHARACTER_CATEGORIES := _CharacterNames.CATEGORIES
static var CHARACTERS_BY_JOB: Dictionary = _GameData.CHARACTERS_BY_JOB
static var CAMP_PERIOD: float = _GameData.CAMP_PERIOD
static var MATERIAL_EVERY_N_CAMP_TICKS: int = _GameData.MATERIAL_EVERY_N_CAMP_TICKS
static var METAL_PERIOD: int = _GameData.METAL_PERIOD
const PARTY_LIMIT: int = _GameData.PARTY_LIMIT
const EXPEDITION_TEAMS: int = _GameData.EXPEDITION_TEAMS
const MAX_GEAR: int = _GameData.MAX_GEAR
const STAGES_PER_REGION: int = _GameData.STAGES_PER_REGION
const SHOP_PROPRIETOR_NPC_ID: String = _BagShop.PROPRIETOR_NPC_ID
const MAX_CHARM_WINS: int = _BagShop.MAX_CHARM_WINS
static var BAG_CATEGORY_LABELS: Dictionary = _BagShop.CATEGORY_LABELS
const BAG_CATEGORY_ORDER := _BagShop.CATEGORY_ORDER
static var BAG_CURIO_SETS: Array = _BagShop.CURIO_SETS
const FORGE_GENZO_NPC_ID: String = _ForgeWorkshop.GENZO_NPC_ID
const FORGE_OIL_STOCK_CAP: int = _ForgeWorkshop.OIL_STOCK_CAP
const FORGE_MAX_INSCRIPTIONS: int = _ForgeWorkshop.MAX_INSCRIPTIONS
const FORGE_MAX_INSCRIPTION_TIER: int = _ForgeWorkshop.MAX_INSCRIPTION_TIER
static var FORGE_SMELT_BATCH_OPTIONS: Array = _ForgeWorkshop.SMELT_BATCH_OPTIONS
static var FORGE_SMELT_MATERIALS: Array = _ForgeWorkshop.SMELT_MATERIALS
const NPC_GROUPS := _CampNpcs.GROUPS
const ALMANAC_CAT_PHENOMENA: String = _CodexAlmanac.CAT_PHENOMENA
const ALMANAC_CAT_RARE: String = _CodexAlmanac.CAT_RARE
const ALMANAC_CAT_SPELLS: String = _CodexAlmanac.CAT_SPELLS
const ALMANAC_CAT_TERMS: String = _CodexAlmanac.CAT_TERMS
const ALMANAC_CAT_OCCASIONS: String = _CodexAlmanac.CAT_OCCASIONS
const ALMANAC_CATEGORY_ORDER := _CodexAlmanac.CATEGORY_ORDER
const ITEM_CATEGORY_ORDER := _CodexItems.CATEGORY_ORDER
const ITEM_RARITY_COLORS := _CodexItems.RARITY_COLORS


static func job_cap(camp_level: int) -> int:
	return _GameData.job_cap(camp_level)


static func materials() -> Array:
	return _GameData.MATERIALS


static func material_name(mat_id: String) -> String:
	return _GameData.material_name(mat_id)


## Only structural fields are used to prepare unbound, hidden cards.
static func achievement_slots() -> Array:
	var slots := []
	for entry: Dictionary in _GameData.ACHIEVEMENTS:
		slots.append({"id": entry.id, "stage": int(entry.get("stage", 1)), "name": "", "desc": ""})
	return slots


static func achievement_stages() -> Array:
	return _GameData.ACHIEVEMENT_STAGES


static func metal_period() -> int:
	return _GameData.METAL_PERIOD


static func offline_cap_seconds() -> int:
	return _GameData.OFFLINE_CAP_SECONDS


static func lobby_refresh_cost() -> int:
	return _GameData.LOBBY_REFRESH_COST


static func camp_gold(camp_lv: int) -> int:
	return _GameData.camp_gold(camp_lv)


static func camp_wood(camp_lv: int) -> int:
	return _GameData.camp_wood(camp_lv)


static func bag_wood_bundle_amount(camp_lv: int) -> int:
	return _BagShop.wood_bundle_amount(camp_lv)


static func bag_is_artisan_npc(npc_id: String) -> bool:
	return _BagShop.is_artisan_npc(npc_id)


static func npc_active_festival_id(state: Dictionary, snapshot: Dictionary = {}) -> String:
	return _CampNpcs.active_festival_id(state, snapshot)


static func keepsake_of_id(kid: String) -> Dictionary:
	return _CampNpcs.Keepsakes.keepsake_of_id(kid)


static func member_stats(member: Dictionary, forge_mods := {}) -> Dictionary:
	return _GameData.stats(member, forge_mods)


static func regions() -> Array:
	return _GameData.REGIONS


static func heroes() -> Array:
	return _GameData.HEROES


static func canonical_stage_id(stage_id: String) -> String:
	return _GameData.canonical_stage_id(stage_id)


static func character_title(character_id: String) -> String:
	return _CharacterNames.title(character_id)


## Display a career's current form without changing the original art pool used for slot allocation.
static func career_routes(base: String) -> Dictionary:
	return preload("res://scripts/models/roster/career/career_rules.gd").form_tree(base)


## Character sheets and the folio read the same progression tables as battle.
static func career_has_talents(base: String) -> bool:
	return not preload("res://scripts/models/roster/career/talent_tree.gd").definitions(base).is_empty()


static func career_milestones() -> Array:
	var book: Dictionary = preload("res://data/five_class.json").data
	var levels: Array = book.breakthrough.levels.duplicate()
	levels.append(book.xp.size() + 1)
	return levels


static func career_skill_names(handler: String) -> Dictionary:
	return preload("res://data/five_class.json").data.heroes.get(handler, {}).get("skill_cues", {}).duplicate()


static func career_point_caps() -> Array:
	return preload("res://data/progression/talents.json").data.caps.duplicate()


static func career_title(key: String) -> String:
	var visual: String = preload("res://data/progression/careers.json").data.forms.get(key, "")
	return character_title(visual) if not visual.is_empty() else ""


static func career_key_for_visual(visual: String) -> String:
	if not visual.begins_with("Humans/"): return ""
	var forms: Dictionary = preload("res://data/progression/careers.json").data.forms
	var key: Variant = forms.find_key(visual)
	return str(key) if key != null else ""


static func character_group_id(character_id: String) -> String:
	var key := career_key_for_visual(character_id)
	return key.get_slice(".", 0) if not key.is_empty() else _CharacterNames.group_id(character_id)


static func character_group_label(group_key: String) -> String:
	return _CharacterNames.group_label(group_key)


static func character_group_title(character_id: String) -> String:
	return character_group_label(character_group_id(character_id))


static func character_profiles() -> Dictionary:
	return _CharacterNames.profiles()


static func neighbor_list() -> Array:
	return _CampNpcs.NPCS


static func neighbor_profile(npc_id: String) -> Dictionary:
	return _CampNpcs.npc_of(npc_id)


static func neighbor_record(npc_id: String) -> Dictionary:
	return _GameplayCatalog.neighbor(npc_id)


static func neighbor_ids() -> Array[String]:
	return _CampNpcs.all_ids()


static func is_known_neighbor(npc_id: String) -> bool:
	return _CampNpcs.is_known(npc_id)


static func is_neighbor_unlocked(npc_id: String, camp_level: int) -> bool:
	return _CampNpcs.is_unlocked(npc_id, camp_level)


static func neighbor_bond_title(level: int) -> String:
	return _CampNpcs.bond_title(level)


static func neighbor_group_label(group_id: String) -> String:
	return _CampNpcs.group_label(group_id)


static func neighbor_feedback_line(result: Dictionary, env := {}) -> String:
	return _CampNpcs.feedback_line(result, env)


static func role_to_npc_id(role_name: String) -> String:
	return _CampNpcs.role_to_npc_id(role_name)


static func festival_name(occasion_id: String) -> String:
	return _CampNpcFestivals.festival_name(occasion_id)


static func trinket_item_def(item_id: String) -> Dictionary:
	return _CampNpcTrinkets.item_def(item_id)


static func festival_trinket_for(occasion_id: String) -> String:
	return _CampNpcTrinkets.festival_item_for(occasion_id)


static func occasion_art_id(occasion_id: String) -> String:
	return _Occasions.art_id(occasion_id)


static func shop_curio_sets() -> Array:
	return _BagShop.CURIO_SETS


static func shop_item_def(item_id: String) -> Dictionary:
	return _BagShop.item_def(item_id)


static func weather_pray_yield(camp_level: int, weather_tag: String, tier := 1) -> Dictionary:
	return _BagShop.weather_pray_yield(camp_level, weather_tag, tier)


static func forge_smelt_materials() -> Array:
	return _ForgeWorkshop.SMELT_MATERIALS


static func forge_smelt_batch_options() -> Array:
	return _ForgeWorkshop.SMELT_BATCH_OPTIONS


static func freeze(value: Variant) -> void:
	_GameplayCatalog.freeze(value)


static func total_expedition_stages() -> int:
	return _Expedition.total_stages()


static func residence_next_floor_camp(camp_level: int) -> int:
	return _GameData.residence_next_floor_camp(camp_level)


static func residence_unlocked_floors(camp_level: int) -> int:
	return _GameData.residence_unlocked_floors(camp_level)


static func neighbor_unlock_tiers() -> Array:
	return _CampNpcs.UNLOCK_TIERS


static func neighbor_tier_unlocked_count(camp_level: int) -> int:
	return _CampNpcs.tier_unlocked_npcs(camp_level).size()


static func camp_decree_default() -> String:
	return _CampHub.DEFAULT_DECREE


static func camp_decree_short(decree_id: String) -> String:
	return _CampHub.decree_short(decree_id)


static func camp_decree_specs(active_id: String) -> Array:
	return _CampHub.decree_specs(active_id)


static func expedition_drop_sources(item_id: String) -> Array:
	return _ExpeditionDrops.sources_for_item(item_id)


static func expedition_monster_drops(visual: String) -> Array:
	return _ExpeditionDrops.drops_for_monster(visual)


static func bag_item_def(item_id: String) -> Dictionary:
	return _BagShop.item_def(item_id)


static func max_charm_wins() -> int:
	return _BagShop.MAX_CHARM_WINS


static func region_name(region_index: int) -> String:
	if region_index < 0 or region_index >= _GameData.REGIONS.size():
		return ""
	return String(_GameData.REGIONS[region_index].name)


static func expedition_stage_id_at(index: int) -> String:
	return _Expedition.stage_id_at(index)


static func expedition_stage_name_at(index: int) -> String:
	return _Expedition.stage_name_at(index)


## Enemy-only board for the race lobby. No player party, deployment or battle is created.
static func expedition_enemy_preview(index: int) -> Dictionary:
	return _Expedition.preview_deployment_snapshot(index, [], [], {})


## Descriptive bands only. A first encounter is not a permanent stat line.
static func codex_monster_attributes(visual: String) -> Dictionary:
	var combat: Dictionary = _CharacterNames.records.get(visual, {}).get("expedition_combat", {})
	if combat.is_empty():
		return {}
	var tactic := ""
	for rule: Dictionary in preload("res://data/expedition/race.json").data.tactics.values():
		if rule.ability == combat.ability:
			tactic = rule.hint
			break
	return {
		"basic": "melee" if combat.reach < 2.0 else "ranged",
		"pace": "fast" if combat.interval <= 1.7 else ("slow" if combat.interval >= 2.3 else "normal"),
		"mobility": "fast" if combat.speed >= 1.1 else ("slow" if combat.speed < 0.9 else "normal"),
		"tactic": tactic,
	}


static func codex_encounter_catalog() -> Dictionary:
	return _Codex.encounter_catalog()


static func codex_playable_human_ids() -> Array[String]:
	return _Codex.playable_human_ids()


static func codex_playable_monster_ids() -> Array[String]:
	return _Codex.playable_monster_ids()


static func codex_stage_monster_entries(stage_index: int) -> Array:
	return _Codex.stage_monster_entries(stage_index)


static func codex_item_category_labels() -> Dictionary:
	return _CodexItems.CATEGORY_LABELS


static func codex_item_rarity_labels() -> Dictionary:
	return _CodexItems.RARITY_LABELS


static func codex_item_entries(presentation: Dictionary) -> Array[Dictionary]:
	return _CodexItems.resolve_entries(presentation)


static func codex_item_summary_counts(entries: Array[Dictionary]) -> Dictionary:
	return _CodexItems.summary_counts(entries)


static func codex_almanac_category_labels() -> Dictionary:
	return _CodexAlmanac.CATEGORY_LABELS


static func codex_almanac_season_short() -> Array:
	return _CodexAlmanac.SEASON_SHORT


static func codex_almanac_entries(chronicle: Dictionary, live_context := {}) -> Array[Dictionary]:
	return _CodexAlmanac.resolve_entries(chronicle, live_context)


static func party_cap(camp_level: int) -> int:
	return _GameData.party_cap(camp_level)


static func roster_cap(camp_level: int) -> int:
	return _GameData.roster_cap(camp_level)


static func spec_of(archetype: String, spec_id: String) -> Dictionary:
	return _GameData.spec_of(archetype, spec_id)


static func archetype_for_visual(visual_id: String) -> String:
	return _GameData.archetype_for_visual(visual_id)


static func bag_is_curio_id(item_id: String) -> bool:
	return _BagShop.is_curio_id(item_id)


static func forge_smelt_ratio(kind: String, level := 0) -> Dictionary:
	return _ForgeWorkshop.smelt_ratio(kind, level)


static func forge_smelt_batch_quote(ratio: Dictionary, batches: int, discount: float) -> Dictionary:
	return _ForgeWorkshop.smelt_batch_quote(ratio, batches, discount)


static func forge_smelt_output_room(stock: int) -> int:
	return _ForgeWorkshop.smelt_output_room(stock)


static func forge_max_smelt_batches(ratio: Dictionary, discount: float, source: int, gold: int, target: int) -> int:
	return _ForgeWorkshop.max_smelt_batches(ratio, discount, source, gold, target)


static func expedition_region_of(index: int) -> int:
	return _Expedition.region_of(index)


static func expedition_encounter_stats(stage_index: int, wave_index: int, enemy: Dictionary, average_level: float) -> Dictionary:
	return _Expedition.encounter_stats(stage_index, wave_index, enemy, average_level)


static func expedition_class_stats(archetype: String) -> Dictionary:
	return _Expedition.Config.classes().get(archetype, {})


static func expedition_class_override(visual: String) -> String:
	return _Expedition.StatMapper.expedition_class_override(visual)


static func expedition_definition(hero_id: String, member: Dictionary, visual: String, combat_mods := {}) -> Dictionary:
	return _Expedition.StatMapper.expedition_definition(hero_id, member, visual, combat_mods)


static func calendar_weathers() -> Array:
	return _CalendarModel.WEATHERS


static func expedition_weather_bonus(ctx: Dictionary) -> Dictionary:
	return _CalendarModel.expedition_weather_bonus(ctx)


static func codex_almanac_summary_counts(entries: Array[Dictionary]) -> Dictionary:
	return _CodexAlmanac.summary_counts(entries)
