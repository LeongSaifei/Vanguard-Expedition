class_name BeginnerGuide
extends RefCounted
## Pure evaluator for the 5-step beginner guide ("初启手札").
## Reads either raw model state or projected UI snapshots with zero scene/model coupling.

const REWARD_GOLD := 200
const REWARD_WOOD := 120
const VETERAN_CLEARED_THRESHOLD := 5

const STEP_SPECS: Array[Dictionary] = [
	{"id": "expedition", "page": "expedition"},
	{"id": "roster", "page": "roster"},
	{"id": "camp", "page": "camp"},
	{"id": "workshop", "page": "forge"},
	{"id": "social", "page": "pvp"},
]


static func evaluate_state(state: Dictionary) -> Dictionary:
	var hub: Dictionary = state.get("camp_hub", {}) if state.get("camp_hub") is Dictionary else {}
	var cleared_arr: Array = state.get("cleared", []) if state.get("cleared") is Array else []
	var cleared_count := cleared_arr.size()
	var wins := int(state.get("wins", 0))
	var camp_lv := maxi(1, int(state.get("camp", 1)))

	var roster_done := _roster_progressed_state(state) or (not state.has("five_class") and cleared_count >= 2)
	var workshop_done := _workshop_progressed_state(state)
	var social_done := bool(hub.get("guide_social_visited", false)) or _neighbors_progressed_state(state)

	return _build_summary(
		hub,
		cleared_count,
		[
			cleared_count >= 1 or wins >= 1,
			roster_done,
			camp_lv >= 2,
			workshop_done,
			social_done,
		]
	)


static func evaluate_snapshot(snapshot: Dictionary) -> Dictionary:
	var hub: Dictionary = snapshot.get("camp_hub", {}) if snapshot.get("camp_hub") is Dictionary else {}
	# Full game snapshots carry the exact predicates used by the reward action.
	if hub.get("guide_summary") is Dictionary:
		return hub.guide_summary.duplicate(true)
	var cleared_arr: Array = snapshot.get("cleared", []) if snapshot.get("cleared") is Array else []
	var cleared_count := cleared_arr.size()
	var wins := int(snapshot.get("wins", 0))
	var camp_lv := maxi(1, int(snapshot.get("camp", {}).get("level", snapshot.get("camp_level", 1))) if snapshot.get("camp") is Dictionary else int(snapshot.get("camp", 1)))

	var roster_done := _roster_progressed_state(snapshot) or (not snapshot.has("five_class") and cleared_count >= 2)
	var workshop_done := _workshop_progressed_state(snapshot)
	var social_done := bool(hub.get("guide_social_visited", false)) or _neighbors_progressed_snapshot(snapshot)

	return _build_summary(
		hub,
		cleared_count,
		[
			cleared_count >= 1 or wins >= 1,
			roster_done,
			camp_lv >= 2,
			workshop_done,
			social_done,
		]
	)


static func _build_summary(hub: Dictionary, cleared_count: int, flags: Array[bool]) -> Dictionary:
	var dismissed := bool(hub.get("guide_dismissed", false))
	var claimed := bool(hub.get("guide_reward_claimed", false))
	var steps: Array[Dictionary] = []
	var completed := 0
	var current_index := -1
	for i in STEP_SPECS.size():
		var spec: Dictionary = STEP_SPECS[i]
		var done: bool = i < flags.size() and flags[i]
		if done:
			completed += 1
		elif current_index < 0:
			current_index = i
		steps.append({
			"id": String(spec.id),
			"page": String(spec.page),
			"done": done,
		})
	var all_done := completed >= steps.size()
	var veteran_skip := (not claimed) and (not all_done) and cleared_count >= VETERAN_CLEARED_THRESHOLD \
		and not bool(hub.get("guide_skills_seen", false))
	var visible := (not dismissed) and (not claimed) and (not veteran_skip)
	var current_step: Dictionary = steps[current_index] if current_index >= 0 and current_index < steps.size() else {}
	return {
		"visible": visible,
		"dismissed": dismissed,
		"reward_claimed": claimed,
		"all_done": all_done,
		"completed": completed,
		"total": steps.size(),
		"current_index": current_index,
		"current_step": current_step,
		"steps": steps,
		"reward_gold": REWARD_GOLD,
		"reward_wood": REWARD_WOOD,
	}


static func _roster_progressed_state(state: Dictionary) -> bool:
	# First-clear XP automatically raises both starters. It does not teach the skill controls.
	if state.get("camp_hub", {}).get("guide_skills_seen", false):
		return true
	if state.has("five_class"):
		for member: Dictionary in state.five_class.get("members", {}).values():
			if int(member.get("tech", 0)) > 1 or int(member.get("ult", 0)) > 1:
				return true
		# Equipment enhancement belongs to individual inventory items, including unequipped ones.
		for item: Variant in state.five_class.get("inventory", {}).values():
			if item is Dictionary and int(item.get("enhance", 0)) > 0:
				return true
		return false
	var roster: Variant = state.get("roster", [])
	if roster is Array:
		for member in roster:
			if member is Dictionary and (int(member.get("level", 1)) >= 2 or int(member.get("gear", 0)) >= 1):
				return true
	return false


static func _workshop_progressed_state(state: Dictionary) -> bool:
	if state.get("camp_hub", {}).get("guide_workshop_done", false):
		return true
	if int(state.get("shop", {}).get("stats", {}).get("bought_total", 0)) > 0:
		return true
	var forge: Variant = state.get("forge", {})
	if forge is Dictionary:
		var fdict: Dictionary = forge
		if fdict.get("smelt_job") is Dictionary and not fdict.smelt_job.is_empty():
			return true
		var stats: Variant = fdict.get("stats", {})
		if stats is Dictionary:
			for key in ["smelts", "inscriptions_forged", "oils_brewed"]:
				if int((stats as Dictionary).get(key, 0)) > 0:
					return true
		var ins: Variant = fdict.get("inscriptions", [])
		if ins is Array and not (ins as Array).is_empty():
			return true
	# Migrated and gifted equipment also consumes serials. Only committed workshop actions set the flag.
	var bought: Variant = state.get("camp_hub", {}).get("caravan_bought", [])
	return bought is Array and not bought.is_empty()


static func _neighbors_progressed_state(state: Dictionary) -> bool:
	var bonds: Variant = state.get("npc_bonds", {})
	if bonds is Dictionary:
		var entries: Variant = bonds.get("entries", bonds.get("bonds", bonds))
		if entries is Dictionary:
			for nid in entries:
				var entry: Variant = (entries as Dictionary)[nid]
				if entry is Dictionary and (int(entry.get("talks", entry.get("chats", 0))) > 0 \
						or int(entry.get("bond", 0)) > 0 or int(entry.get("gifts", 0)) > 0 or int(entry.get("points", 0)) > 0):
					return true
	return false


static func _neighbors_progressed_snapshot(snapshot: Dictionary) -> bool:
	if _neighbors_progressed_state(snapshot):
		return true
	var npcs: Variant = snapshot.get("camp_npcs", {})
	if npcs is Dictionary:
		var items: Variant = (npcs as Dictionary).get("items", [])
		if items is Array:
			for row in items:
				if row is Dictionary and int((row as Dictionary).get("tier", 0)) > 0:
					return true
	return false
