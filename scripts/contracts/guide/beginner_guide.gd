class_name BeginnerGuide
extends RefCounted
## Stage lessons for new expeditions and compatibility evaluator for legacy saves.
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


const LESSONS := ["expedition", "equip", "formation", "level", "scroll", "enhance", "campfire", "recruit", "promote", "talent", "join_mage", "join_cleric"]
const JOIN_STAGES := {"formation": 3, "join_mage": 8, "join_cleric": 15}
const JOIN := {"formation": "knight", "join_mage": "mage", "join_cleric": "cleric"}
const ORDER := [0, 2, 4, 10, 11, 1, 3, 5, 6, 7, 8, 9]


# Each pair is a one-time gold and wood award, independent of first-clear supplies.
const TASK_REWARDS := {
	"expedition": [40, 20], "equip": [40, 20], "formation": [60, 20],
	"level": [60, 30], "scroll": [80, 30], "enhance": [80, 40],
	"campfire": [100, 40], "recruit": [100, 50], "promote": [120, 50],
	"talent": [120, 60], "join_mage": [30, 10], "join_cleric": [30, 10],
}

const FACILITY_STAGES := {"roster": 1, "achievements": 3, "idle": 1, "forge": 5, "camp": 5, "shop": 5, "pvp": 5}


static func locked_until(state: Dictionary, key: String) -> int:
	var stage := int(FACILITY_STAGES.get(key, 0))
	if not state.get("camp_hub", {}).has("guide_tasks") or "stage_%03d" % stage in state.get("cleared", []) or stage == 0:
		return 0
	return stage


static func fresh() -> Dictionary:
	return {"skip_all": false, "learning": "", "done": [], "claimed": []}


static func valid_tasks(value: Variant) -> bool:
	if not value is Dictionary or not value.get("skip_all") is bool or not value.get("done") is Array:
		return false
	if not value.get("learning") is String or (value.skip_all and value.learning != "") or (value.learning != "" and value.learning not in LESSONS):
		return false
	var seen := {}
	for entry: Variant in value.done:
		if not entry is String or entry not in LESSONS or seen.has(entry):
			return false
		seen[entry] = true
	for key in ["paused", "map_seen"]:
		if value.has(key) and not value[key] is bool: return false
	var high: Variant = value.get("break_tip", 0)
	if not (high is int or high is float) or high != int(high) or high < 0 or high > 4: return false
	var claimed: Variant = value.get("claimed", [])
	if not claimed is Array: return false
	var paid := {}
	for id: Variant in claimed:
		if not id is String or id not in LESSONS or paid.has(id): return false
		paid[id] = true
	return not seen.has(value.learning)


static func _reached(state: Dictionary, index: int) -> bool:
	if index >= 0 and index < LESSONS.size(): index = JOIN_STAGES.get(LESSONS[index], index)
	if index == LESSONS.find("talent"):
		var tasks: Dictionary = state.get("camp_hub", {}).get("guide_tasks", {})
		if "talent" in tasks.get("done", []) or "talent" in tasks.get("claimed", []): return true
		# Resolve lazily. The catalog itself builds the camp and bag models.
		var catalog: Script = load("res://scripts/contracts/game_catalog_view.gd")
		for hero: Dictionary in state.get("roster", []):
			var base := str(hero.get("archetype", hero.get("id", "")))
			if int(hero.get("level", 1)) >= 10 and catalog.career_has_talents(base): return true
		return false
	return index == 0 or "stage_%03d" % index in state.get("cleared", [])


static func allowed(state: Dictionary, feature: String) -> bool:
	var tasks: Dictionary = state.get("camp_hub", {}).get("guide_tasks", {})
	if tasks.is_empty() or feature.is_empty():
		return true
	var index := LESSONS.find(feature)
	return index >= 0 and _reached(state, index)


static func record(state: Dictionary, feature: String) -> void:
	var tasks: Dictionary = state.get("camp_hub", {}).get("guide_tasks", {})
	if tasks.is_empty() or tasks.skip_all or feature not in LESSONS or not allowed(state, feature):
		return
	if feature not in tasks.done:
		tasks.done.append(feature)
	if tasks.learning == feature:
		tasks.learning = ""


static func can_select(state: Dictionary, id: String, skip: bool) -> bool:
	var tasks: Dictionary = state.camp_hub.guide_tasks
	if not skip and id == "idle_preview": return allowed(state, "scroll") and not _finished(state, "scroll")
	if not skip and id == "map_seen": return not tasks.get("map_seen", false)
	if not skip and id in ["pause", "resume"]: return not tasks.skip_all
	if skip and id == "all":
		return not state.camp_hub.guide_tasks.skip_all
	return id in LESSONS and _reached(state, LESSONS.find(id)) and not _finished(state, id)


static func select_task(state: Dictionary, id: String, skip: bool) -> void:
	var tasks: Dictionary = state.camp_hub.guide_tasks
	if id == "idle_preview":
		record(state, "scroll")
		return
	if id == "map_seen":
		tasks.map_seen = true
		return
	if id in ["pause", "resume"]:
		tasks.paused = id == "pause"
		tasks.learning = ""
		return
	tasks.paused = false
	if skip and id == "all":
		tasks.skip_all = true
		tasks.learning = ""
	else:
		tasks.learning = id
		if skip:
			record(state, id)


static func _finished(state: Dictionary, id: String) -> bool:
	var tasks: Dictionary = state.camp_hub.guide_tasks
	if tasks.skip_all or id in tasks.done or id in tasks.get("claimed", []):
		return true
	match id:
		"expedition": return _reached(state, 1)
		"formation", "join_mage", "join_cleric":
			for uid: String in state.get("party", []):
				if state.get("five_class", {}).get("members", {}).get(uid, {}).get("base_class_id", "") == JOIN[id]: return true
			return false
		"campfire": return int(state.get("camp", 1)) >= 2
	return false


static func prerequisite(state: Dictionary, feature: String) -> String:
	if feature == "enhance" and not _finished(state, "equip"):
		return "equip"
	return ""


static func _lessons(state: Dictionary, hub: Dictionary) -> Dictionary:
	var tasks: Dictionary = hub.guide_tasks
	var steps: Array[Dictionary] = []
	var features := {}
	var completed := 0
	var current := -1
	var ready := []
	var paid: Array = tasks.get("claimed", [])
	for index in LESSONS.size():
		var id: String = LESSONS[index]
		var reached := _reached(state, index)
		var done := reached and _finished(state, id)
		var page := "roster"
		if id in JOIN or id in ["expedition", "scroll"]:
			page = "expedition"
		elif id in ["recruit", "campfire"]:
			page = "camp"
		var status := "locked"
		if done:
			completed += 1
			status = "claimed" if id in paid else "ready"
			if status == "ready": ready.append(id)
		elif reached:
			status = "learning" if tasks.learning == id else "pending"
			if current == -1 or tasks.learning == id:
				current = index
		features[id] = allowed(state, id)
		steps.append({"id": id, "page": page, "stage": JOIN_STAGES.get(id, index), "status": status, "done": done,
			"requires": prerequisite(state, id) if reached and not done else ""})
	var claimed := bool(hub.get("guide_reward_claimed", false))
	var paused: bool = tasks.skip_all or tasks.get("paused", false)
	var seen: bool = tasks.get("map_seen", false) or steps[0].done or tasks.learning != ""
	if current >= 0 and steps[current].status != "learning":
		for i: int in ORDER:
			if steps[i].status == "pending":
				current = i
				break
	# Keep manual growth available in the journal without starting a lesson.
	var early: bool = "stage_005" not in state.get("cleared", [])
	if early and current >= 0 and steps[current].id in ["equip", "level", "talent"] and steps[current].status != "learning":
		current = -1
	if not paused and seen and current >= 0: steps[current].status = "learning"
	var next_stage := 0
	for i: int in ORDER:
		var step: Dictionary = steps[i]
		if step.status == "locked" and step.id != "talent":
			if step.stage > 1 and "stage_%03d" % (step.stage - 1) not in state.get("cleared", []):
				continue
			if next_stage == 0 or step.stage < next_stage:
				next_stage = step.stage
	return {
		"map_seen": seen, "paused": paused, "next_stage": next_stage,
		"ready": ready, "features": features, "visible": not (claimed and completed == steps.size() and ready.is_empty()), "dismissed": tasks.skip_all, "reward_claimed": claimed,
		"all_done": completed == steps.size(), "completed": completed,
		"total": steps.size(), "current_index": current, "steps": steps,
		"current_step": steps[current] if current >= 0 else {},
		"reward_gold": REWARD_GOLD, "reward_wood": REWARD_WOOD,
	}


static func payout(summary: Dictionary, target: String) -> Dictionary:
	var ids := []
	var bonus: bool = bool(summary.all_done) and not summary.reward_claimed and target in ["", "all"]
	if summary.has("ready"):
		if target == "all": ids = summary.ready.duplicate()
		elif target in summary.ready: ids.append(target)
	elif target != "":
		return {}
	if not bonus and ids.is_empty(): return {}
	var gold := REWARD_GOLD if bonus else 0
	var wood := REWARD_WOOD if bonus else 0
	for id: String in ids:
		gold += int(TASK_REWARDS[id][0])
		wood += int(TASK_REWARDS[id][1])
	return {"gold":gold, "wood":wood, "ids":ids, "bonus":bonus}


static func evaluate_state(state: Dictionary) -> Dictionary:
	if state.get("camp_hub", {}).has("guide_tasks"):
		return _lessons(state, state.camp_hub)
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
	if hub.has("guide_tasks"):
		return _lessons(snapshot, hub)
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
