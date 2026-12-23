extends RefCounted
## Offline-only conversion. The output directory must be new and its parent must exist.
const Schema = preload("res://scripts/services/save_schema.gd")
const Format = preload("res://scripts/services/save_format.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Gear = preload("res://scripts/models/roster/equipment_rules.gd")
const Career = preload("res://scripts/models/roster/career/career_migration.gd")
const Resources = preload("res://scripts/models/camp/camp_resources.gd")


static func _fail(reason: String, uid: String = "") -> Dictionary:
	return {"ok": false, "reason": reason, "uid": uid}


static func plan(raw: Variant, confirmed_templates: Dictionary = {}) -> Dictionary:
	if not raw is Dictionary or not raw.get("five_class", {}) is Dictionary:
		return _fail("missing_five_class")
	if not Format.whole(raw.get("version"), 17, Format.CURRENT_VERSION):
		return _fail("unsupported_version")
	if raw.has("pending_offline"):
		return _fail("unsettled_offline")
	# Legacy validation may discard unknown materials before upgrade_legacy runs.
	var original_materials: Variant = raw.get("materials", {})
	if not original_materials is Dictionary:
		return _fail("invalid_materials")
	var source_version := int(raw.version)
	var slot_map := {}
	var pre_class := not (raw as Dictionary).has("five_class")
	if pre_class:
		var validated := Schema.validate(raw.duplicate(true))
		if validated.is_empty():
			return _fail("invalid_source")
		for row: Dictionary in validated.roster:
			if row.awakened or row.broken or not row.spec.is_empty():
				return _fail("unresolved_legacy_progress", row.id)
		var upgraded := Rules.upgrade_legacy(validated)
		for i in validated.roster.size():
			var row: Dictionary = validated.roster[i]
			var mapped: Dictionary = upgraded.roster[i]
			if mapped.archetype != row.archetype:
				return _fail("unresolved_legacy_identity", row.id)
			slot_map[row.id] = mapped.id
			mapped.gear = 0
		if validated.camp != upgraded.camp:
			return _fail("unsupported_camp_level")
		# Schema.validate already migrated both parties into current squad presets.
		raw = upgraded
	var source: Dictionary = raw.five_class
	if not Format.whole(source.get("version"), 12, Rules.VERSION):
		return _fail("unsupported_ledger")
	if source.has("conversion_receipt"):
		return _fail("already_converted")
	if source.version <= 13 and (source.has("equipment") or source.has("legacy_equipment_origin")):
		return _fail("ambiguous_ledger")
	if source.has("pending_offline"):
		return _fail("unsettled_offline")
	if not source.get("inventory") is Dictionary:
		return _fail("invalid_inventory")
	for id: Variant in source.inventory:
		if not id is String or not id.is_valid_int() or str(int(id)) != id:
			return _fail("invalid_item_uid")
		var item: Variant = source.inventory[id]
		if not item is Dictionary or (source.version == 12 and (item.has("paid_gold") or item.has("paid_material") or item.has("enhance"))):
			return _fail("ambiguous_item", id)
	var state := Schema.validate(raw.duplicate(true))
	if state.is_empty():
		return _fail("invalid_source")
	var f: Dictionary = state.five_class
	if not f.get("certificates", {}).is_empty() or f.assignments != [-1, -1]:
		return _fail("unsettled_assignment")
	for key: Variant in original_materials:
		if not (key is String or key is StringName):
			return _fail("invalid_materials")
		if not state.materials.has(key) and not Format.whole(original_materials[key], 0, 0):
			return _fail("unresolved_material", key)
	var report := {"source_version": source_version, "ledger_version": 0 if pre_class else source.version,
		"legacy_slots": slot_map, "converter": "r6.1", "offline_cursor": state.last_seen,
		"slot_refund": {"gold": state.gold - raw.gold},
		"target_version": state.version, "equipment": {}, "heroes": {},
		"credited": {"gold": 0, "iron": 0, "hide": 0, "dust": 0},
		"price_sha256": FileAccess.get_sha256("res://data/progression/gear_prices.json")}
	for key: String in Rules.RAW:
		report.slot_refund[key] = state.materials[key] - raw.materials.get(key, 0)
	var catalog := Career.Rules.catalog()
	for template: String in confirmed_templates:
		if catalog.legacy_templates.get(template) != "" or confirmed_templates[template] != Rules.job(template):
			return _fail("invalid_template_confirmation", template)
		catalog.legacy_templates[template] = confirmed_templates[template]
	for row: Dictionary in state.roster:
		var uid: String = row.id
		var member: Dictionary = f.members[uid]
		for skill: String in ["tech", "ult"]:
			if member.spent[skill] or member.spent_dust[skill]:
				return _fail("unresolved_skill_payment", uid)
		if not member.has("career_revision"):
			var proposal := Career.propose(member, catalog, {"template_id": Rules.template_id(uid), "target_uid": uid})
			if not proposal.ok:
				return _fail(proposal.reason, uid)
			member.merge(proposal.changes, true)
		elif member.career_revision or not member.talent_ranks.is_empty() or member.has_specialized:
			return _fail("existing_career_progress", uid)
		row.erase("talent")
		member.paths = [0, 0]
		member.tech = 0
		member.ult = 0
		report.heroes[uid] = {"template": member.template_id, "class": member.base_class_id,
			"branch": member.branch_id, "level": row.level, "items": member.items.duplicate()}
	var origins: Dictionary = f.get("legacy_equipment_origin", {})
	for uid: String in f.equipment.get("legacy_paid", {}):
		if not origins.has(uid):
			return _fail("missing_original_item_state", uid)
		var paid: Dictionary = f.equipment.legacy_paid[uid]
		var original: Dictionary = origins[uid]
		var item: Dictionary = f.inventory.get(uid, {})
		if item.get("slot", paid.slot) != paid.slot:
			return _fail("slot_mismatch", uid)
		var old_q := Gear.LEGACY.find(int(original.q))
		if original.enhance > 2 + 2 * old_q:
			return _fail("invalid_original_enhancement", uid)
		var cap := Rules.item_cost_cap({"slot": paid.slot, "q": old_q, "enhance": original.enhance, "gift": item.get("gift", false)})
		if paid.gold > cap.gold or paid.material > cap.material:
			return _fail("payment_exceeds_legacy_cap", uid)
		var cost := Gear.standard_cost(paid.slot, original.q, original.enhance)
		var material: String = Gear.RAW[paid.slot]
		var credit := {"gold": maxi(0, paid.gold - cost.gold), material: maxi(0, paid.material - cost.material)}
		for key: String in credit:
			report.credited[key] += credit[key]
		report.equipment[uid] = {"old_q": old_q, "original": original, "paid": paid, "standard": cost, "credit": credit}
	for key: String in report.credited:
		var account: Dictionary = state if key == "gold" else state.materials
		if account[key] > Resources.MAX_SAVED_BALANCE - report.credited[key]:
			return _fail("balance_overflow", key)
		account[key] += report.credited[key]
	if f.equipment.has("legacy_paid"):
		f.equipment.legacy_paid = {}
	f.erase("legacy_equipment_origin")
	f.conversion_receipt = "r6.1"
	f.certificates = {}
	state.talents = {}
	for key: String in ["battle", "battle_cache", "win_rate"]:
		f.erase(key)
	# JSON has a single number type. Normalize fields generated in memory before the disk check.
	var normalized := Schema.validate(JSON.parse_string(JSON.stringify(state, "", true, true)))
	if normalized.is_empty():
		return _fail("invalid_target")
	return {"ok": true, "state": normalized, "report": report}


static func _store(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes


static func write_verified_copy(source: String, destination: String, confirmed_templates: Dictionary = {}) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty():
		return _fail("source_unreadable")
	var folder := ProjectSettings.globalize_path(destination).simplify_path()
	if DirAccess.make_dir_absolute(folder) != OK:
		return _fail("destination_must_be_new")
	var backup := folder.path_join("original.bak")
	if not _store(backup, bytes):
		return _fail("backup_failed")
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK:
		return _fail("invalid_json", str(json.get_error_line()))
	var result := plan(json.data, confirmed_templates)
	if not result.ok:
		return result
	var staged := folder.path_join("converted.pending")
	var payload := JSON.stringify(result.state, "", true, true)
	if not _store(staged, payload.to_utf8_buffer()):
		return _fail("stage_failed")
	var restored := Schema.validate(JSON.parse_string(FileAccess.get_file_as_string(staged)))
	if restored.is_empty() or JSON.stringify(restored, "", true, true) != payload:
		return _fail("readback_mismatch")
	result.report.source_sha256 = FileAccess.get_sha256(backup)
	result.report.output_sha256 = FileAccess.get_sha256(staged)
	if FileAccess.get_sha256(source) != result.report.source_sha256:
		return _fail("source_changed")
	if not _store(folder.path_join("report.json"), JSON.stringify(result.report, "\t").to_utf8_buffer()):
		return _fail("report_failed")
	if DirAccess.rename_absolute(staged, folder.path_join("converted.json")) != OK:
		return _fail("publish_failed")
	return {"ok": true, "report": result.report}
