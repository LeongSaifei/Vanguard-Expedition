class_name UpdateChecker
extends Node
## Non-blocking GitHub release update checker.
## Queries the static latest.json manifest hosted on GitHub Pages (with fallback to GitHub Releases)
## and compares semver against application/config/version.

const DEFAULT_DOWNLOAD_PAGE := "https://leongsaifei.github.io/Vanguard-Expedition/"
const PAGES_MANIFEST_URL := DEFAULT_DOWNLOAD_PAGE + "latest.json"
const RELEASE_MANIFEST_URL := "https://github.com/LeongSaifei/Vanguard-Expedition/releases/latest/download/latest.json"

signal status_changed(info: Dictionary)
signal update_available(info: Dictionary)

var manifest_urls: PackedStringArray = PackedStringArray([PAGES_MANIFEST_URL, RELEASE_MANIFEST_URL])
var _http: HTTPRequest
var _checking := false
var _manual := false
var _attempt_index := 0
var _last_info: Dictionary = {}
var _notified_tag := ""


func _ready() -> void:
	if OS.has_feature("editor"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http = HTTPRequest.new()
	_http.name = "UpdateHttp"
	_http.timeout = 10.0
	_http.max_redirects = 5
	_http.body_size_limit = 65536
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


func _exit_tree() -> void:
	if is_instance_valid(_http):
		_http.cancel_request()


static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.1.0")).strip_edges()


static func platform_key(os_name: String = "") -> String:
	var resolved := os_name if not os_name.is_empty() else OS.get_name()
	var lower := resolved.to_lower()
	if lower.contains("win"):
		return "windows"
	if lower.contains("mac") or lower.contains("osx"):
		return "macos"
	return ""


static func parse_version(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if text.begins_with("v") or text.begins_with("V"):
		text = text.substr(1)
	if text.is_empty():
		return {"valid": false}
	var plus_idx := text.find("+")
	if plus_idx >= 0:
		text = text.substr(0, plus_idx)
	var prerelease := ""
	var dash_idx := text.find("-")
	if dash_idx >= 0:
		prerelease = text.substr(dash_idx + 1).strip_edges()
		text = text.substr(0, dash_idx)
	var parts := text.split(".")
	if parts.size() < 2 or parts.size() > 4:
		return {"valid": false}
	var nums: Array[int] = []
	for part in parts:
		if not part.is_valid_int():
			return {"valid": false}
		var n := int(part)
		if n < 0:
			return {"valid": false}
		nums.append(n)
	while nums.size() < 3:
		nums.append(0)
	return {
		"valid": true,
		"major": nums[0],
		"minor": nums[1],
		"patch": nums[2],
		"prerelease": prerelease,
	}


static func compare_versions(a: String, b: String) -> int:
	var pa := parse_version(a)
	var pb := parse_version(b)
	if not bool(pa.get("valid", false)) or not bool(pb.get("valid", false)):
		return 0
	for field in ["major", "minor", "patch"]:
		var va := int(pa[field])
		var vb := int(pb[field])
		if va != vb:
			return 1 if va > vb else -1
	var pre_a := String(pa.get("prerelease", ""))
	var pre_b := String(pb.get("prerelease", ""))
	if pre_a == pre_b:
		return 0
	if pre_a.is_empty():
		return 1
	if pre_b.is_empty():
		return -1
	return 1 if pre_a > pre_b else -1


static func is_newer_version(remote: String, local: String) -> bool:
	return compare_versions(remote, local) > 0


static func parse_manifest(body_text: String, local_version: String, os_name: String = "") -> Dictionary:
	var parser := JSON.new()
	if parser.parse(body_text) != OK or not (parser.data is Dictionary):
		return {
			"ok": false,
			"state": "error",
			"current_version": local_version,
			"error": "invalid_json",
		}
	var data: Dictionary = parser.data
	var remote_version := String(data.get("version", "")).strip_edges()
	var tag := String(data.get("tag", "")).strip_edges()
	if remote_version.is_empty() and not tag.is_empty():
		remote_version = tag.trim_prefix("v").trim_prefix("V")
	if tag.is_empty() and not remote_version.is_empty():
		tag = "v" + remote_version
	if not bool(parse_version(remote_version).get("valid", false)):
		return {
			"ok": false,
			"state": "error",
			"current_version": local_version,
			"error": "invalid_version",
		}
	var page_url := String(data.get("download_page_url", DEFAULT_DOWNLOAD_PAGE)).strip_edges()
	if page_url.is_empty():
		page_url = DEFAULT_DOWNLOAD_PAGE
	var release_url := String(data.get("release_url", "")).strip_edges()
	var plat_key := platform_key(os_name)
	var platforms_val: Variant = data.get("platforms", {})
	var plat_info: Dictionary = {}
	if platforms_val is Dictionary and not plat_key.is_empty():
		var entry: Variant = (platforms_val as Dictionary).get(plat_key, {})
		if entry is Dictionary:
			plat_info = entry
	var download_url := page_url
	var direct_url := String(plat_info.get("url", "")).strip_edges()
	if download_url.is_empty():
		download_url = direct_url if not direct_url.is_empty() else release_url
	var newer := is_newer_version(remote_version, local_version)
	return {
		"ok": true,
		"state": "available" if newer else "up_to_date",
		"has_update": newer,
		"current_version": local_version,
		"latest_version": remote_version,
		"tag": tag,
		"notes": String(data.get("notes", "")).strip_edges(),
		"page_url": page_url,
		"release_url": release_url,
		"direct_url": direct_url,
		"download_url": download_url,
		"sha256": String(plat_info.get("sha256", "")),
		"size_bytes": int(plat_info.get("size_bytes", 0)),
		"error": "",
	}


func latest_info() -> Dictionary:
	return _last_info.duplicate(true)


func check_for_updates(manual: bool = false) -> void:
	if _checking or not is_instance_valid(_http):
		return
	if manifest_urls.is_empty():
		return
	_checking = true
	_manual = manual
	_attempt_index = 0
	_last_info = {
		"ok": false,
		"state": "checking",
		"manual": manual,
		"current_version": current_version(),
	}
	status_changed.emit(_last_info.duplicate(true))
	_request_current_url()


func open_download_page(url: String = "") -> void:
	if OS.has_feature("editor"):
		return
	var target := url.strip_edges()
	if target.is_empty():
		target = String(_last_info.get("download_url", DEFAULT_DOWNLOAD_PAGE))
	if target.is_empty():
		target = DEFAULT_DOWNLOAD_PAGE
	if not (target.begins_with("https://") or target.begins_with("http://")):
		return
	if DisplayServer.get_name() != "headless":
		OS.shell_open(target)


func _request_current_url() -> void:
	if _attempt_index >= manifest_urls.size():
		_finish_error("unreachable")
		return
	var url := manifest_urls[_attempt_index]
	var headers := PackedStringArray([
		"Accept: application/json",
		"Cache-Control: no-cache",
	])
	var err := _http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_attempt_index += 1
		if _attempt_index < manifest_urls.size():
			_request_current_url()
		else:
			_finish_error("request_failed_%d" % err)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _checking:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_attempt_index += 1
		if _attempt_index < manifest_urls.size():
			_request_current_url()
			return
		_finish_error("http_%d_%d" % [result, response_code])
		return
	var info := parse_manifest(body.get_string_from_utf8(), current_version())
	if not bool(info.get("ok", false)):
		_attempt_index += 1
		if _attempt_index < manifest_urls.size():
			_request_current_url()
			return
		_finish_error(String(info.get("error", "parse_error")))
		return
	info["manual"] = _manual
	_checking = false
	_last_info = info
	var svc := AppServices.of(self)
	if svc != null and svc.logger != null:
		svc.logger.info(&"updater", "check_complete", {
			"state": String(info.get("state", "")),
			"current": String(info.get("current_version", "")),
			"latest": String(info.get("latest_version", "")),
			"manual": _manual,
		})
	status_changed.emit(info.duplicate(true))
	if bool(info.get("has_update", false)):
		var tag := String(info.get("tag", ""))
		if _manual or tag != _notified_tag:
			_notified_tag = tag
			update_available.emit(info.duplicate(true))


func _finish_error(reason: String) -> void:
	_checking = false
	_last_info = {
		"ok": false,
		"state": "error",
		"manual": _manual,
		"current_version": current_version(),
		"error": reason,
	}
	var svc := AppServices.of(self)
	if svc != null and svc.logger != null:
		svc.logger.info(&"updater", "check_failed", {"reason": reason, "manual": _manual})
	status_changed.emit(_last_info.duplicate(true))
