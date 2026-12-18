extends RefCounted
## Canonical contract for the Forge Workshop (锻造坊):
## station keys, gameplay action IDs, procedural smithy audio events, snapshot schema & validator.

const STATION_SMELT := "smelt"
const STATION_INSCRIPTIONS := "inscriptions"
const STATION_DOCTRINES := "doctrines"
const STATION_OILS := "oils"
const VALID_STATIONS := [
	STATION_SMELT,
	STATION_DOCTRINES,
]

## Model actions accepted by GameModel.availability() / GameModel.execute() for Forge Workshop.
const ACTION_SMELT := "forge_smelt"
const ACTION_CANCEL_SMELT := "forge_cancel_smelt"
const ACTION_CRAFT_INSCRIPTION := "forge_craft_inscription"
const ACTION_UPGRADE_INSCRIPTION := "forge_upgrade_inscription"
const ACTION_EQUIP_INSCRIPTION := "forge_equip_inscription"
const ACTION_UNEQUIP_INSCRIPTION := "forge_unequip_inscription"
const ACTION_SALVAGE_INSCRIPTION := "forge_salvage_inscription"
const ACTION_RESEARCH := "forge_research"
const ACTION_BREW_OIL := "forge_brew_oil"
const ACTION_APPLY_OIL := "forge_apply_oil"
const ACTION_BREW_AND_APPLY_OIL := "forge_brew_and_apply_oil"
const VALID_ACTIONS := [
	ACTION_SMELT,
	ACTION_CANCEL_SMELT,
	ACTION_RESEARCH,
]

## Procedural smithy audio events emitted via ForgePage.sound_requested -> UiAudio.play_forge().
const SOUND_HALL_HOVER := "hall_hover"
const SOUND_FOCUS_TICK := "focus_tick"
const SOUND_WOOD := "wood"
const SOUND_PAPER := "paper"
const SOUND_SEAL := "seal"
const SOUND_LOCKED_THUD := "locked_thud"
const SOUND_FORGE_ANVIL := "forge_anvil"
const SOUND_ANVIL_TINK := "anvil_tink"
const SOUND_BLADE_RING := "blade_ring"
const SOUND_HEARTH_CRACKLE := "hearth_crackle"
const SOUND_FURNACE_BELLOWS := "furnace_bellows"
const SOUND_OIL_BREW := "oil_brew"
const SOUND_INK_BRUSH := "ink_brush"
const SOUND_LEVEL_UP := "level_up"
const SOUND_RECRUIT_SEAL := "recruit_seal"
const SOUND_BELLOWS_DRAW := "bellows_draw"
const SOUND_MOLTEN_POUR := "molten_pour"
const SOUND_QUENCH_HISS := "quench_hiss"
const SOUND_CORK_POP := "cork_pop"
const SOUND_OIL_POUR := "oil_pour"
const VALID_SOUNDS := [
	SOUND_HALL_HOVER,
	SOUND_FOCUS_TICK,
	SOUND_WOOD,
	SOUND_PAPER,
	SOUND_SEAL,
	SOUND_LOCKED_THUD,
	SOUND_FORGE_ANVIL,
	SOUND_ANVIL_TINK,
	SOUND_BLADE_RING,
	SOUND_HEARTH_CRACKLE,
	SOUND_FURNACE_BELLOWS,
	SOUND_OIL_BREW,
	SOUND_INK_BRUSH,
	SOUND_LEVEL_UP,
	SOUND_RECRUIT_SEAL,
	SOUND_BELLOWS_DRAW,
	SOUND_MOLTEN_POUR,
	SOUND_QUENCH_HISS,
	SOUND_CORK_POP,
	SOUND_OIL_POUR,
]

## Required top-level keys returned by ForgeWorkshop.snapshot(model).
const SNAPSHOT_KEYS := [
	"camp",
	"unlocks",
	"genzo",
	"smelt_level",
	"smelt_gold",
	"smelt_ratios",
	"rack",
	"rack_cap",
	"recipes",
	"doctrines",
	"doctrine_total",
	"oils",
	"team_oils",
	"oil_charges",
	"materials",
	"material_list",
	"equip_targets",
	"quench_weather",
	"stats",
]

const UNLOCK_KEYS := [
	"smelt",
	"inscriptions",
	"doctrines",
	"oils",
	"tier2",
	"tier3",
	"inscriptions_camp",
	"doctrines_camp",
]

const GENZO_KEYS := [
	"id",
	"bond_level",
	"bond_title",
	"discount_pct",
	"discount",
]

const SMELT_RATIO_KEYS := [
	"spec_to_spec",
	"wood_to_spec",
	"spec_to_wood",
]

const DOCTRINE_KEYS := [
	"id",
	"name",
	"subtitle",
	"desc",
	"level",
	"max_level",
	"summary",
	"next_summary",
	"cost",
	"action",
]

const EQUIP_TARGET_KEYS := [
	"id",
	"name",
	"job",
	"archetype",
	"visual_id",
	"level",
	"gear",
	"team",
	"locked",
	"inscription_uid",
	"inscription_kind",
	"inscription_label",
]

## Unified public method contract implemented by every ForgeCloseupBase tabletop.
const TABLE_INTERFACE_METHODS := [
	"present_state",
	"get_primary_control",
	"get_cost_row",
	"get_output_label",
	"get_salvage_control",
	"set_daylight",
	"set_motion_enabled",
	"has_blocking_overlay",
	"handle_escape",
	"reset_transient_state",
]


static func is_valid_station(key: String) -> bool:
	return VALID_STATIONS.has(key)


static func is_valid_action(action: String) -> bool:
	return VALID_ACTIONS.has(action)


static func is_valid_sound(kind: String) -> bool:
	return VALID_SOUNDS.has(kind)


static func validate_snapshot(snap: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for key: String in SNAPSHOT_KEYS:
		if not snap.has(key):
			errors.append("forge snapshot missing key: " + key)
	if not errors.is_empty():
		return errors
	if int(snap.get("camp", 0)) < 1:
		errors.append("forge.camp must be >= 1")
	if not (snap.get("quench_weather") is bool):
		errors.append("forge.quench_weather must be bool")
	var unlocks: Variant = snap.get("unlocks")
	if not (unlocks is Dictionary):
		errors.append("forge.unlocks must be Dictionary")
	else:
		for uk: String in UNLOCK_KEYS:
			if not (unlocks as Dictionary).has(uk):
				errors.append("forge.unlocks missing key: " + uk)
	var genzo: Variant = snap.get("genzo")
	if not (genzo is Dictionary):
		errors.append("forge.genzo must be Dictionary")
	else:
		for gk: String in GENZO_KEYS:
			if not (genzo as Dictionary).has(gk):
				errors.append("forge.genzo missing key: " + gk)
		var disc := int((genzo as Dictionary).get("discount_pct", -1))
		if disc < 0 or disc > 20:
			errors.append("forge.genzo.discount_pct out of range 0..20")
	var ratios: Variant = snap.get("smelt_ratios")
	if not (ratios is Dictionary):
		errors.append("forge.smelt_ratios must be Dictionary")
	else:
		for rk: String in SMELT_RATIO_KEYS:
			if not (ratios as Dictionary).has(rk):
				errors.append("forge.smelt_ratios missing key: " + rk)
	if not (snap.get("rack") is Array) or not (snap.get("rack") as Array).is_empty():
		errors.append("forge.rack must be empty Array after He01 subtraction")
	if not (snap.get("recipes") is Array) or not (snap.get("recipes") as Array).is_empty():
		errors.append("forge.recipes must be empty Array after He01 subtraction")
	if not (snap.get("doctrines") is Array) or (snap.get("doctrines") as Array).size() != 1:
		errors.append("forge.doctrines must contain 1 doctrine (smelting)")
	else:
		for doc_raw in (snap.get("doctrines") as Array):
			if not (doc_raw is Dictionary):
				errors.append("forge.doctrines entry must be Dictionary")
				break
			var doc := doc_raw as Dictionary
			for dk: String in DOCTRINE_KEYS:
				if not doc.has(dk):
					errors.append("forge.doctrine missing key: " + dk)
			if String(doc.get("id", "")) != "smelting":
				errors.append("forge.doctrines must only contain smelting")
	if not (snap.get("oils") is Array) or not (snap.get("oils") as Array).is_empty():
		errors.append("forge.oils must be empty Array after He01 subtraction")
	if not (snap.get("team_oils") is Array) or (snap.get("team_oils") as Array).is_empty():
		errors.append("forge.team_oils must be non-empty Array")
	var mats: Variant = snap.get("materials")
	if not (mats is Dictionary) or (mats as Dictionary).has("metals"):
		errors.append("forge.materials must be Dictionary excluding metals")
	var targets: Variant = snap.get("equip_targets")
	if not (targets is Array):
		errors.append("forge.equip_targets must be Array")
	else:
		for t_raw in (targets as Array):
			if not (t_raw is Dictionary):
				errors.append("forge.equip_targets entry must be Dictionary")
				break
			var t := t_raw as Dictionary
			for tk: String in EQUIP_TARGET_KEYS:
				if not t.has(tk):
					errors.append("forge.equip_target missing key: " + tk)
	if int(snap.get("oil_charges", -1)) != 0:
		errors.append("forge.oil_charges must be 0 after He01 subtraction")
	return errors
