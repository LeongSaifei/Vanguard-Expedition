extends RefCounted
## Versioned JSON saves. A validated prior save is kept as a recovery copy.
const Format = preload("res://scripts/services/save_format.gd")
const Schema = preload("res://scripts/services/save_schema.gd")
const CURRENT_VERSION := Format.CURRENT_VERSION
const DEFAULT_PATH := "user://expedition_v1.json"
const WRITE_LOCK := ".write-lock"

## 重置前保留的备份格式：`<存档名>.before-reset-<Unix 秒>-<同秒序号>.json`
const RESET_PREFIX := ".before-reset-"
const PROGRESSION_PREFIX := ".before-progression-"
var path: String
var warning := ""
var writable := true
var last_write_phase := ""
var _last_written := PackedByteArray()
var _expected_primary: Variant
var _known_backup: Variant
var _logger: GameLogger

# A background writer owns its copy of the file fingerprints until joined.
var _background := false
var _write_result: Error = FAILED
var _future_role := ""
var _future_version := 0


func _init(save_path := DEFAULT_PATH, logger: GameLogger = null, source: RefCounted = null) -> void:
	path = save_path.simplify_path()
	_logger = logger
	if source == null:
		_expected_primary = _read_bytes(path)
	else:
		_background = true
		_copy_write_state(source)


func _copy_write_state(source: RefCounted) -> void:
	_expected_primary = source._expected_primary
	_last_written = source._last_written
	_known_backup = source._known_backup
	writable = source.writable
	last_write_phase = source.last_write_phase
	warning = source.warning


func autosave_writer() -> RefCounted:
	return get_script().new(path, null, self)


func write_autosave(snapshot: Dictionary, records: Array = []) -> void:
	_write_result = write_runs(snapshot, records) if not records.is_empty() else write(snapshot)


## Called on the main thread only after the worker has finished.
func accept_autosave(writer: RefCounted) -> Error:
	# Protection may have changed while this writer was running.
	var protected := not writable
	var prior_warning := warning
	_copy_write_state(writer)
	if protected:
		writable = false
		if not prior_warning.is_empty(): warning = prior_warning
	if not writer._future_role.is_empty():
		_protect_future({"version": writer._future_version}, writer._future_role)
	elif last_write_phase == "external_change":
		warning = GameText.settings_ui("save_store.external_change")
	return writer._write_result

func replace_with_backup(previous: Dictionary, initial: Dictionary, progression := false) -> Error:
	var checked := _begin_write(initial)
	if checked != OK:
		if warning.is_empty():
			warning = GameText.settings_ui("save_store.replace_with_backup.warning_3")
		return checked
	var result := _replace_locked(previous, initial, progression)
	_release_write_lock()
	return result


func _replace_locked(previous: Dictionary, initial: Dictionary, progression: bool) -> Error:
	var now := int(Time.get_unix_time_from_system())
	var backups: Array[Dictionary] = []
	if not progression: backups = _reset_backups(now)
	var latest := backups[0] if not backups.is_empty() else {}
	var sequence := int(latest.get("sequence", -1)) + 1
	var prefix := path + (PROGRESSION_PREFIX if progression else RESET_PREFIX)
	while FileAccess.file_exists(prefix + "%d-%d.json" % [now, sequence]):
		sequence += 1
	var backup = get_script().new(prefix + "%d-%d.json" % [now, sequence])
	# A progression migration archives the existing session, including its offline clock.
	var result: Error = backup._write(previous, progression)
	if result != OK:
		last_write_phase = "reset_backup"
		warning = GameText.settings_ui("save_store.replace_with_backup.warning_2")
		return result
	result = _write_locked(initial)
	if result != OK:
		DirAccess.remove_absolute(backup.path)
		warning = GameText.settings_ui("save_store.replace_with_backup.warning_3")
	return result

## 恢复最近一次"重置前"的备份。恢复本身也可回退：write() 会先把当前主存档复制成 .bak，
## 所以"重置 → 恢复 → 又想回到重置后的状态"这条路没有断。
func restore_latest() -> Dictionary:
	if not writable:
		return {"ok": false, "reason": GameText.settings_ui("save_store.restore_latest.reason"), "state": {}}
	var backups := _reset_backups()
	var candidate := _recoverable_backup(backups, true)
	if candidate.is_empty():
		var key := "save_store.restore_latest.reason_2" if backups.is_empty() else "save_store.restore_latest.reason_3"
		return {"ok": false, "reason": GameText.settings_ui(key), "state": {}}
	var file: String = candidate.info.path
	var data: Dictionary = candidate.state
	var error := write(data)
	if error != OK:
		_log(GameLogger.Level.WARN, "Restore write failed", {"phase": last_write_phase, "error": int(error)})
		return {"ok": false, "reason": GameText.settings_ui("save_store.restore_latest.reason_4") % error, "state": {}}
	_log(GameLogger.Level.INFO, "Reset backup restored", {"version": CURRENT_VERSION})
	return {"ok": true, "reason": "", "state": data, "file": file}


## 返回最近一次重置/导入前备份的元信息（路径与 unix 秒级时间戳），供档案页展示。
func latest_reset_backup_info() -> Dictionary:
	return _recoverable_backup(_reset_backups()).get("info", {})


func _recoverable_backup(backups: Array[Dictionary], log_recovery := false) -> Dictionary:
	for info in backups:
		var raw: Variant = _decode(info.path)
		var state := _validate_for_read(raw, "reset_backup") if log_recovery else validate(raw)
		if not state.is_empty():
			return {"info": info, "state": state}
	return {}


func _reset_backups(only_second := -1) -> Array[Dictionary]:
	var backups: Array[Dictionary] = []
	var folder := path.get_base_dir()
	var prefix := path.get_file() + RESET_PREFIX
	var dir := DirAccess.open(folder)
	if dir == null:
		return backups
	for entry in dir.get_files():
		if not entry.begins_with(prefix) or not entry.ends_with(".json"):
			continue
		var parts := entry.trim_prefix(prefix).trim_suffix(".json").split("-")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var unix := int(parts[0])
		if only_second >= 0 and unix != only_second:
			continue
		var sequence := int(parts[1])
		backups.append({"path": folder.path_join(entry), "name": entry, "unix": unix, "sequence": sequence})
	backups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.sequence > b.sequence if a.unix == b.unix else a.unix > b.unix)
	return backups


## 导出当前有效存档到指定路径（原子写入，不改动主存档）。
func export_to_file(state: Dictionary, dest_path: String) -> Error:
	if dest_path.strip_edges().is_empty() or validate(state).is_empty():
		return ERR_INVALID_DATA
	var dest := ProjectSettings.globalize_path(dest_path)
	var folder := DirAccess.open(dest.get_base_dir())
	if folder == null:
		return ERR_FILE_BAD_PATH
	var primary := ProjectSettings.globalize_path(path)
	if folder.is_equivalent(dest.get_base_dir(), primary.get_base_dir()):
		var name := dest.get_file()
		var reserved := primary.get_file()
		if not folder.is_case_sensitive(dest.get_base_dir()):
			name = name.to_lower()
			reserved = reserved.to_lower()
		if name in [reserved, reserved + ".bak", reserved + ".tmp", reserved + ".bak.tmp", reserved + ".damaged"] or name.begins_with(reserved + RESET_PREFIX) or name.begins_with(reserved + WRITE_LOCK):
			return ERR_UNAUTHORIZED
	# Existing staging files may belong to another writer or link to a protected file.
	if folder.file_exists(dest.get_file() + ".tmp") or folder.is_link(dest.get_file() + ".tmp"):
		return ERR_ALREADY_IN_USE
	var error := _stage_file(dest_path, _encode(state, "\t"))
	if error != OK:
		return error
	return _publish_staged_file(dest_path)


## 从外部 JSON 文件导入存档：严格校验并自动迁移旧版本，覆盖前先把当前进度备份为 .before-reset。
func import_from_file(src_path: String, current_state: Dictionary) -> Dictionary:
	if not writable:
		return {"ok": false, "reason": GameText.settings_ui("save_store.import_from_file.reason"), "state": {}}
	if src_path.strip_edges().is_empty() or not FileAccess.file_exists(src_path):
		return {"ok": false, "reason": GameText.settings_ui("save_store.import_from_file.reason_2"), "state": {}}
	var raw: Variant = _decode(src_path)
	if raw is Dictionary and int(raw.get("version", 0)) > CURRENT_VERSION:
		_log(GameLogger.Level.WARN, "Import version unsupported", {"version": int(raw.version), "supported_version": CURRENT_VERSION})
		return {"ok": false, "reason": GameText.settings_ui("save_store.import_from_file.reason_3"), "state": {}}
	var data := _validate_for_read(raw, "import")
	if data.is_empty():
		return {"ok": false, "reason": GameText.settings_ui("save_store.import_from_file.reason_4"), "state": {}}
	var err := replace_with_backup(current_state, data)
	if err != OK:
		_log(GameLogger.Level.WARN, "Import write failed", {"phase": last_write_phase, "error": int(err)})
		return {"ok": false, "reason": warning if not warning.is_empty() else (GameText.settings_ui("save_store.import_from_file") % err), "state": {}}
	_log(GameLogger.Level.INFO, "Save imported", {"version": CURRENT_VERSION})
	return {"ok": true, "reason": "", "state": data, "file": src_path}


func latest_reset_backup() -> String:
	return latest_reset_backup_info().get("path", "")


func read() -> Dictionary:
	if writable:
		warning = ""
	_expected_primary = _read_bytes(path)
	var raw: Variant = _parse_bytes(_expected_primary)
	var backup_bytes: Variant = _read_bytes(path + ".bak")
	var backup_raw: Variant = _parse_bytes(backup_bytes)
	if _is_future(raw):
		_protect_future(raw, "primary")
		return {}
	if _is_future(backup_raw):
		_protect_future(backup_raw, "backup")
	else:
		_known_backup = backup_bytes
	if _expected_primary == null:
		if _is_future(backup_raw):
			return {}
		if backup_raw != null:
			var backup := _validate_for_read(backup_raw, "backup")
			if not backup.is_empty():
				warning = GameText.settings_ui("save_store.read.warning")
				_log(GameLogger.Level.WARN, "Save recovered from backup", {"reason": "primary_missing"})
				return backup
		_log(GameLogger.Level.INFO, "No primary save found")
		return {}
	var data := _validate_for_read(raw, "primary")
	if not data.is_empty():
		_log(GameLogger.Level.INFO, "Save loaded", {"version": CURRENT_VERSION})
		return data
	if FileAccess.file_exists(path + ".bak"):
		data = _validate_for_read(backup_raw, "backup")
		if not data.is_empty():
			warning = GameText.settings_ui("save_store.read.warning_3")
			_log(GameLogger.Level.WARN, "Save recovered from backup", {"reason": "primary_invalid"})
			return data
	if not writable:
		return {}
	warning = GameText.settings_ui("save_store.read.warning_4")
	var copy_error := DirAccess.copy_absolute(path, path + ".damaged")
	_log(GameLogger.Level.ERROR, "Save recovery unavailable", {"damaged_copy_error": int(copy_error)})
	return {}


func _validate_for_read(raw: Variant, role: String) -> Dictionary:
	var data := validate(raw)
	if _logger == null:
		return data
	var version: Variant = raw.get("version", 0) if raw is Dictionary else 0
	var from_version := int(version) if version is int or version is float else 0
	if data.is_empty():
		_log(GameLogger.Level.WARN, "Save rejected", {"role": role, "version": from_version})
	elif from_version != CURRENT_VERSION:
		_log(GameLogger.Level.INFO, "Save migrated", {"role": role, "from_version": from_version, "to_version": CURRENT_VERSION})
	return data


func _log(level: int, message: String, context: Dictionary = {}) -> void:
	if _logger != null:
		_logger.log_event(level, &"save", message, context)


static func _read_bytes(file_path: String) -> Variant:
	return FileAccess.get_file_as_bytes(file_path) if FileAccess.file_exists(file_path) else null


static func _parse_bytes(bytes: Variant) -> Variant:
	return _parse(bytes.get_string_from_utf8()) if bytes is PackedByteArray else null


static func _is_future(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var version: Variant = raw.get("version")
	return (version is int or version is float) and version > CURRENT_VERSION


func _protect_future(raw: Dictionary, role: String) -> void:
	writable = false
	if _background:
		_future_role = role
		_future_version = int(raw.version)
		return
	warning = GameText.settings_ui("save_store.read.warning_2")
	var notice := "Primary save version protected" if role == "primary" else "Backup save version protected"
	_log(GameLogger.Level.WARN, notice, {"version": int(raw.version), "supported_version": CURRENT_VERSION})


func _acquire_write_lock() -> Error:
	var lock_path := path + WRITE_LOCK
	var pid := OS.get_process_id()
	var candidate := lock_path + "-%d-%d-%d" % [pid, Time.get_ticks_usec(), get_instance_id()]
	var error := DirAccess.make_dir_absolute(candidate)
	if error != OK:
		return error
	var marker := FileAccess.open(candidate.path_join(str(pid)), FileAccess.WRITE)
	if marker == null:
		DirAccess.remove_absolute(candidate)
		return ERR_CANT_CREATE
	marker.close()
	# Publish the nonempty directory atomically. A second writer cannot replace it.
	if DirAccess.rename_absolute(candidate, lock_path) == OK:
		return OK
	var existing := DirAccess.open(lock_path)
	if existing != null:
		var owners := existing.get_files()
		if owners.size() == 1 and owners[0].is_valid_int():
			if _write_owner_exited(int(owners[0])):
				DirAccess.remove_absolute(lock_path.path_join(owners[0]))
		# Removing a directory only succeeds if it has no owner marker.
		DirAccess.remove_absolute(lock_path)
	if DirAccess.rename_absolute(candidate, lock_path) == OK:
		return OK
	DirAccess.remove_absolute(candidate.path_join(str(pid)))
	DirAccess.remove_absolute(candidate)
	return ERR_BUSY


static func _write_owner_exited(pid: int) -> bool:
	if pid <= 0 or pid == OS.get_process_id():
		return false
	# Godot's Unix process API only checks child processes. Query the OS on lock contention.
	var output: Array = []
	match OS.get_name():
		"macOS", "Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD":
			var status := OS.execute("/bin/ps", ["-p", str(pid), "-o", "pid="], output, true)
			return status == 1 and not output.is_empty() and String(output[0]).strip_edges().is_empty()
		"Windows":
			var status := OS.execute("tasklist.exe", ["/FI", "PID eq %d" % pid, "/FO", "CSV", "/NH"], output, true)
			if status != 0 or output.is_empty() or String(output[0]).strip_edges().is_empty():
				return false
			# The filtered CSV lists only the requested PID. An informational line means no match.
			return not String(output[0]).strip_edges().begins_with("\"")
	return false


func _release_write_lock() -> void:
	var lock_path := path + WRITE_LOCK
	DirAccess.remove_absolute(lock_path.path_join(str(OS.get_process_id())))
	DirAccess.remove_absolute(lock_path)


func _begin_write(state: Dictionary) -> Error:
	last_write_phase = "validation"
	if not writable:
		return ERR_UNAUTHORIZED
	if validate(state).is_empty():
		return ERR_INVALID_DATA
	last_write_phase = "stage_primary"
	var error := _acquire_write_lock()
	if error != OK:
		if error == ERR_BUSY:
			last_write_phase = "write_lock"
		return error
	var primary: Variant = _read_bytes(path)
	var raw: Variant = _parse_bytes(primary) if primary != _last_written else null
	if _is_future(raw):
		_protect_future(raw, "primary")
	else:
		var backup_bytes: Variant = _read_bytes(path + ".bak")
		if backup_bytes != _known_backup:
			var backup: Variant = _parse_bytes(backup_bytes)
			if _is_future(backup):
				_protect_future(backup, "backup")
			else:
				_known_backup = backup_bytes
	if not writable:
		_release_write_lock()
		return ERR_UNAUTHORIZED
	if primary != _expected_primary:
		last_write_phase = "external_change"
		writable = false
		if not _background:
			warning = GameText.settings_ui("save_store.external_change")
		_release_write_lock()
		return ERR_BUSY
	return OK


func write(state: Dictionary) -> Error:
	return _write(state, false)


## A replay cursor is disposable. A mismatched backup or imported save must never pick it up.
func read_runs() -> Array:
	if not writable or not warning.is_empty() or _expected_primary == null or not FileAccess.file_exists(path + ".runs"):
		return []
	var data: Variant = _decode(path + ".runs")
	if data is Dictionary and data.get("runs") is Array and data.get("digest") == _expected_primary.get_string_from_utf8().sha256_text():
		var primary: Variant = _parse(_expected_primary.get_string_from_utf8())
		if primary is Dictionary and Format.whole(primary.get("version"), 1, 19):
			# Retain the main challenge. Never settle or replay the retired team's run.
			return data.runs.filter(func(row): return row is Dictionary and row.get("team") == 0)
		return data.runs
	return []


func write_runs(state: Dictionary, records: Array) -> Error:
	return _write(state, false, records)


func _write(state: Dictionary, preserve_last_seen: bool, records: Array = []) -> Error:
	var checked := _begin_write(state)
	if checked != OK:
		return checked
	var result := _write_locked(state, preserve_last_seen, records)
	_release_write_lock()
	return result


func _write_locked(state: Dictionary, preserve_last_seen := false, records: Array = []) -> Error:
	var payload := _encode(state, "", preserve_last_seen)
	last_write_phase = "stage_primary"
	var error := _stage_file(path, payload)
	if error != OK:
		return error
	if FileAccess.file_exists(path):
		var previous := FileAccess.get_file_as_bytes(path)
		# A byte-for-byte match identifies the primary written by this instance.
		# Revalidate any different file before it can replace the recovery copy.
		if not previous.is_empty() and (previous == _last_written or not validate(_parse(previous.get_string_from_utf8())).is_empty()):
			last_write_phase = "stage_backup"
			error = _stage_file(path + ".bak", previous)
			if error == OK:
				last_write_phase = "publish_backup"
				error = _publish_staged_file(path + ".bak")
			if error != OK:
				DirAccess.remove_absolute(path + ".tmp")
				return error
			_known_backup = previous
	last_write_phase = "publish_primary"
	error = _publish_staged_file(path)
	if error == OK:
		_expected_primary = payload
		_last_written = payload
		if not records.is_empty():
			last_write_phase = "expedition"
			var resume := {"digest": payload.get_string_from_utf8().sha256_text(), "runs": records}
			error = _stage_file(path + ".runs", JSON.stringify(resume, "", true, true).to_utf8_buffer())
			if error == OK:
				error = _publish_staged_file(path + ".runs")
			if error != OK:
				return error
		elif FileAccess.file_exists(path + ".runs"):
			DirAccess.remove_absolute(path + ".runs")
		last_write_phase = ""
	return error


static func _encode(state: Dictionary, indent := "", preserve_last_seen := false) -> PackedByteArray:
	# Only the top-level timestamp changes. Encoding is synchronous.
	var saved := state.duplicate()
	if not preserve_last_seen:
		saved.last_seen = maxi(int(saved.last_seen), int(Time.get_unix_time_from_system()))
	return JSON.stringify(saved, indent, true, true).to_utf8_buffer()


static func _stage_file(destination: String, payload: PackedByteArray) -> Error:
	var temporary := destination + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


static func _publish_staged_file(destination: String) -> Error:
	var temporary := destination + ".tmp"
	var error := DirAccess.rename_absolute(temporary, destination)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


static func _decode(filename: String) -> Variant:
	return _parse(FileAccess.get_file_as_string(filename))


static func _parse(content: String) -> Variant:
	var json := JSON.new()
	if json.parse(content) != OK:
		return null
	return json.data


static func validate(raw: Variant) -> Dictionary:
	return Schema.validate(raw)
