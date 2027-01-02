extends RefCounted
## Stores an opaque session separately from game saves. Only the OS user can unlock it.
## Call read/write/erase_key on WorkerService. Never pass a token in command arguments.
const PATH := "user://account.session"
const KEYCHAIN := "com.expeditionguild.desktop.session"
const LIMIT := 3072
const DPAPI := """$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Security
$bytes=[Convert]::FromBase64String([Console]::ReadLine())
$purpose=[Text.Encoding]::UTF8.GetBytes('ExpeditionGuild.Session.v1')
$result=[Security.Cryptography.ProtectedData]::%s($bytes,$purpose,[Security.Cryptography.DataProtectionScope]::CurrentUser)
[Console]::WriteLine([Convert]::ToBase64String($result))"""

var _path: String
var _guard := Mutex.new()
var _serial := 0


func _init(path := PATH) -> void:
	_path = path


# The receipt never travels with exported saves. A replaced or recovered file
# must be linked explicitly, even if the last account is still signed in.
func sync_receipt(save_path: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(save_path) or cfg.load(_path + ".sync") != OK:
		return {}
	var digest := FileAccess.get_sha256(save_path)
	if digest.is_empty() or cfg.get_value("sync", "file", "") != digest:
		return {}
	var receipt: Variant = cfg.get_value("sync", "receipt", {})
	return receipt if receipt is Dictionary else {}


func bind_progress(save_path: String, user: String, revision: int, stamp: int, away: bool) -> void:
	if user.is_empty() or revision < 1 or not FileAccess.file_exists(save_path):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("sync", "file", FileAccess.get_sha256(save_path))
	cfg.set_value("sync", "receipt", {"owner": user.sha256_text(), "revision": revision, "stamp": stamp, "away": away})
	if cfg.save(_path + ".sync") != OK:
		forget_progress()


func forget_progress() -> void:
	if FileAccess.file_exists(_path + ".sync"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + ".sync"))


func exists() -> bool:
	return FileAccess.file_exists(_path)


func _record() -> String:
	if not exists():
		return ""
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null or file.get_length() > LIMIT:
		return ""
	return file.get_as_text().strip_edges()


## Invalidate in-flight writes before removing the local handle, even while offline.
func forget() -> String:
	forget_progress()
	_guard.lock()
	_serial += 1
	var old := _record()
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	_guard.unlock()
	return old if _is_handle(old) else ""


func write_task(username: String, token: String) -> Callable:
	return _write.bind(_serial, username, token)


func _write(serial: int, username: String, token: String) -> bool:
	if not _valid(username, token):
		return false
	var payload := Marshalls.utf8_to_base64(JSON.stringify([username, token]))
	var record := ""
	match OS.get_name():
		"Windows":
			record = _protect(payload, "Protect")
		"macOS":
			var handle := Crypto.new().generate_random_bytes(16).hex_encode()
			if _keychain_store(handle, payload):
				record = handle
	if record.is_empty() or record.length() > LIMIT:
		return false
	var saved := false
	_guard.lock()
	if serial == _serial:
		var file := FileAccess.open(_path, FileAccess.WRITE)
		if file != null:
			saved = file.store_string(record)
			file.close()
	_guard.unlock()
	if not saved and _is_handle(record):
		erase_key(record)
	return saved


func read() -> Dictionary:
	_guard.lock()
	var record := _record()
	_guard.unlock()
	if record.is_empty():
		return {}
	var payload := ""
	if OS.get_name() == "Windows":
		payload = _protect(record, "Unprotect")
	elif _is_handle(record):
		payload = _keychain_read(record)
	if payload.is_empty() or payload.length() > LIMIT:
		return {}
	var pair: Variant = JSON.parse_string(Marshalls.base64_to_utf8(payload))
	if pair is not Array or pair.size() != 2 or pair[0] is not String or pair[1] is not String or not _valid(pair[0], pair[1]):
		return {}
	return {"user": pair[0], "token": pair[1]}


static func _valid(username: String, token: String) -> bool:
	if username.is_empty() or username.length() > 128 or token.is_empty() or token.length() >= 193:
		return false
	for i in token.length():
		if token.unicode_at(i) < 33 or token.unicode_at(i) > 126:
			return false
	return true


static func _is_handle(value: String) -> bool:
	return OS.get_name() == "macOS" and value.length() == 32 and value.is_valid_hex_number(false)


static func erase_key(handle: String) -> void:
	if _is_handle(handle):
		var child := OS.execute_with_pipe("/usr/bin/security", ["delete-generic-password", "-s", KEYCHAIN, "-a", handle])
		if not child.is_empty():
			_completed(child.pid)


static func _keychain_read(handle: String) -> String:
	var child := OS.execute_with_pipe("/usr/bin/security", ["find-generic-password", "-s", KEYCHAIN, "-a", handle, "-w"])
	if child.is_empty() or not _completed(child.pid):
		return ""
	var pipe: FileAccess = child.stdio
	return pipe.get_line().strip_edges()


static func _keychain_store(handle: String, payload: String) -> bool:
	# Only a random hex ID and base64 go through the security tool's stdin.
	var child := OS.execute_with_pipe("/usr/bin/security", ["-i"])
	if child.is_empty():
		return false
	var pipe: FileAccess = child.stdio
	pipe.store_line("add-generic-password -s %s -a %s -w %s" % [KEYCHAIN, handle, payload])
	pipe.close()
	return _completed(child.pid) and _keychain_read(handle) == payload


static func _protect(input: String, operation: String) -> String:
	var executable := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	if not FileAccess.file_exists(executable):
		return ""
	var child := OS.execute_with_pipe(executable, ["-NoLogo", "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", DPAPI % operation])
	if child.is_empty():
		return ""
	var pipe: FileAccess = child.stdio
	pipe.store_line(input)
	if not _completed(child.pid):
		return ""
	return pipe.get_line().strip_edges()


static func _completed(pid: int) -> bool:
	var timeout := Time.get_ticks_msec() + 8000
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() >= timeout:
			OS.kill(pid)
			return false
		OS.delay_msec(20)
	return OS.get_process_exit_code(pid) == 0
