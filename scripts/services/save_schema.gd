extends RefCounted
## Validates the whole save through the ordered domain slices. Only a complete result is published.
const Format = preload("res://scripts/services/save_format.gd")
const Migrations = preload("res://scripts/services/save_migrations/chain.gd")
## Explicit script roots keep the domains available in exported projects.
const DOMAINS := [
	preload("res://scripts/services/save_validation/five_class.gd"),
	preload("res://scripts/services/save_validation/camp_economy.gd"),
	preload("res://scripts/services/save_validation/roster.gd"),
	preload("res://scripts/services/save_validation/achievements.gd"),
	preload("res://scripts/services/save_validation/expedition.gd"),
	preload("res://scripts/services/save_validation/calendar.gd"),
	preload("res://scripts/services/save_validation/neighbors.gd"),
	preload("res://scripts/services/save_validation/codex.gd"),
	preload("res://scripts/services/save_validation/forge.gd"),
	preload("res://scripts/services/save_validation/formations.gd"),
	preload("res://scripts/services/save_validation/camp_hub.gd"),
	preload("res://scripts/services/save_validation/camp_forage.gd"),
	preload("res://scripts/services/save_validation/bag_shop.gd"),
]


static var _validators: Array[Callable] = []


static func _static_init() -> void:
	var domains := {}
	for script: GDScript in DOMAINS:
		script.register(domains)
	var completed := {}
	while completed.size() < domains.size():
		var initial_size := completed.size()
		for id in domains:
			var definition: Dictionary = domains[id]
			if not completed.has(id) and definition.after.all(func(dep): return completed.has(dep)):
				completed[id] = true
				_validators.append(definition.validate)
		if completed.size() == initial_size:
			push_error("Invalid save domain dependencies")
			_validators.clear()
			return


static func validate(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not Format.whole(raw.get("version"), 1, Format.CURRENT_VERSION):
		return {}
	var source: Dictionary = Migrations.upgrade(raw) if int(raw.version) < Format.CURRENT_VERSION else raw
	if _validators.size() != DOMAINS.size():
		return {}
	var result := {"version": Format.CURRENT_VERSION}
	for validator in _validators:
		if not validator.call(source, result):
			return {}
	if not _squads(source, result): return {}
	return result


static func _squads(source: Dictionary, result: Dictionary) -> bool:
	const Presets = preload("res://scripts/models/roster/squad_presets.gd")
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	var cap := Rules.party_limit(result)
	var presets: Variant = source.get("squad_presets", [{}, {}, {}])
	if not presets is Array or presets.size() != 3: return false
	if not Format.whole(source.get("squad_index", 0), 0, 2): return false
	if not source.get("squad_reward_claimed", false) is bool: return false
	if source.has("solo_wins"):
		if not Format.whole(source.solo_wins, 0, 3): return false
		result.solo_wins = int(source.solo_wins)
	for flag: String in ["solo_streak_earned", "trio_duel", "plain_duel"]:
		if not source.has(flag): continue
		if not source[flag] is bool: return false
		result[flag] = source[flag]
	result.squad_reward_claimed = source.get("squad_reward_claimed", false)
	result.squad_index = int(source.get("squad_index", 0))
	if source.version < 20:
		if presets != [{}, {}, {}]: return false
		result.party = result.party.slice(0, cap)
		presets = [Presets.capture(result.party, result.formations), {}, {}]
		if not result.party_b.is_empty():
			presets[1] = Presets.capture(result.party_b.slice(0, cap), result.formations)
		result.party_b = []
	elif result.party.size() > cap:
		return false
	var owned := {}
	for member in result.roster:
		owned[member.id] = true
	var auto: Variant = source.get("auto_study", "")
	if not auto is String or (auto not in ["", "party"] and not owned.has(auto)): return false
	if not Format.whole(source.get("study_credit", 0), 0, 5000000000): return false
	if not Format.whole(source.get("study_reserve", 0), 0, 1000000000): return false
	var priority: Variant = source.get("study_priority", "")
	if not priority is String or (priority != "" and (auto != "party" or not owned.has(priority))): return false
	if source.has("study_priority"): result.study_priority = priority
	if source.has("study_reserve"): result.study_reserve = int(source.study_reserve)
	result.auto_study = auto
	result.study_credit = int(source.get("study_credit", 0))
	for preset in presets:
		if not Presets.valid(preset, owned, cap): return false
	result.squad_presets = presets.duplicate(true)
	return true
