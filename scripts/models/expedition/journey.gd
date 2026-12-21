extends RefCounted
## Only active player-initiated encounters and their repeat countdowns can be resumed.
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Format = preload("res://scripts/services/save_format.gd")
const Core = preload("res://scripts/models/expedition/core_switch.gd")


static func capture(teams: Array) -> Array:
	var records := []
	if Core.enabled():
		for provider: Provider in teams:
			var row := provider.checkpoint()
			if not row.is_empty():
				records.append(row)
	return records


static func _bounded(number: Variant, high: float) -> bool:
	return (number is float or number is int) and number >= 0.0 and number <= high


static func valid(state: Dictionary, records: Variant) -> bool:
	if not records is Array or records.size() > 2:
		return false
	var occupied := {}
	for row: Variant in records:
		if not state.has("five_class") or not row is Dictionary:
			return false
		if not Format.whole(row.get("team"), 0, 1) or not Format.whole(row.get("stage"), 0, Expedition.total_stages() - 1):
			return false
		var index := int(row.stage)
		var team := int(row.team)
		if occupied.has(team) or not row.get("background", false) is bool:
			return false
		if row.has("opening") and (not row.opening is Dictionary or (not row.opening.is_empty() and not preload("res://scripts/models/expedition/certificates.gd").valid_opening(row.opening, index))):
			return false
		if not row.get("background", false) and index in occupied.values():
			return false
		occupied[team] = -1 if row.get("background", false) else index
		if row.get("id") != Expedition.stage_id_at(index) or not Format.whole(row.get("seed"), 1, 2147483646):
			return false
		if not Format.whole(row.get("speed"), 1, 2) or not _bounded(row.get("delay"), Provider.REPEAT_DELAY):
			return false
		if not row.get("auto") is bool or not row.get("paused") is bool or not row.get("next") is bool:
			return false
		if not row.get("cursor") is Dictionary:
			return false
		var cursor: Dictionary = row.cursor
		if row.delay > 0.0:
			if not cursor.is_empty() or not row.auto or row.paused or row.id not in state.cleared:
				return false
		elif row.next or not Format.whole(cursor.get("frames"), 0, 40000) or not _bounded(cursor.get("wait"), 2.0) \
				or cursor.get("phase") not in ["combat", "victory_tail", "tail_wait", "reorganize"]:
			return false
	return true


static func restore(model: RefCounted, teams: Array, records: Array) -> bool:
	if records.is_empty():
		return true
	if not Core.enabled() or teams.size() != 2 or not valid(model.state, records):
		return false
	for row: Dictionary in records:
		var provider: Provider = teams[int(row.team)]
		if not provider.resume_checkpoint(row):
			for peer: Provider in teams:
				peer.reset_session()
			return false
	return true
