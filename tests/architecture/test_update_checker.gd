extends SceneTree
## Headless unit tests for UpdateChecker semver parsing, comparison, and manifest resolution.

const UpdateChecker = preload("res://scripts/services/update_checker.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	_test_version_parsing()
	_test_version_comparison()
	_test_manifest_parsing()
	if OS.has_feature("editor"):
		_check(ProjectSettings.get_setting_with_override("application/config/name") != ProjectSettings.get_setting("application/config/name"), "source profile has a separate user directory name")
		var checker := UpdateChecker.new()
		checker.manifest_urls = PackedStringArray()
		root.add_child(checker)
		checker.check_for_updates()
		checker.check_for_updates(true)
		_check(not checker.has_node("UpdateHttp") and checker.latest_info().is_empty(), "source builds never mount an update client")
		checker.free()
	print("UPDATE_CHECKER_TEST_COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_version_parsing() -> void:
	var p1 := UpdateChecker.parse_version("0.1.0")
	_check(bool(p1.get("valid", false)) and int(p1.major) == 0 and int(p1.minor) == 1 and int(p1.patch) == 0, "parses 0.1.0")

	var p2 := UpdateChecker.parse_version("v1.2.3")
	_check(bool(p2.get("valid", false)) and int(p2.major) == 1 and int(p2.minor) == 2 and int(p2.patch) == 3, "parses v-prefixed semver")

	var p3 := UpdateChecker.parse_version("0.2")
	_check(bool(p3.get("valid", false)) and int(p3.major) == 0 and int(p3.minor) == 2 and int(p3.patch) == 0, "pads 2-part version to patch 0")

	var p4 := UpdateChecker.parse_version("v0.2.0-beta.1")
	_check(bool(p4.get("valid", false)) and String(p4.prerelease) == "beta.1", "parses prerelease suffix")

	var p5 := UpdateChecker.parse_version("not-a-version")
	_check(not bool(p5.get("valid", false)), "rejects invalid version string")

	var p6 := UpdateChecker.parse_version("")
	_check(not bool(p6.get("valid", false)), "rejects empty version string")


func _test_version_comparison() -> void:
	_check(UpdateChecker.compare_versions("0.1.0", "0.1") == 0, "0.1.0 equals 0.1")
	_check(UpdateChecker.compare_versions("v0.1.0", "0.1.0") == 0, "v0.1.0 equals 0.1.0")
	_check(UpdateChecker.is_newer_version("0.1.1", "0.1.0"), "patch bump is newer")
	_check(UpdateChecker.is_newer_version("0.2.0", "0.1.9"), "minor bump is newer")
	_check(UpdateChecker.is_newer_version("0.10.0", "0.2.0"), "numeric minor 10 > 2")
	_check(UpdateChecker.is_newer_version("1.0.0", "0.9.9"), "major bump is newer")
	_check(not UpdateChecker.is_newer_version("0.1.0", "0.2.0"), "older version is not newer")
	_check(not UpdateChecker.is_newer_version("0.1.0", "0.1.0"), "same version is not newer")
	_check(UpdateChecker.is_newer_version("0.2.0", "0.2.0-beta.1"), "stable release is newer than prerelease")
	_check(not UpdateChecker.is_newer_version("0.2.0-beta.1", "0.2.0"), "prerelease is not newer than stable")


func _test_manifest_parsing() -> void:
	var payload := JSON.stringify({
		"schema_version": 1,
		"version": "0.2.0",
		"tag": "v0.2.0",
		"notes": "新增联机更新日志",
		"download_page_url": "https://leongsaifei.github.io/Vanguard-Expedition/",
		"release_url": "https://github.com/LeongSaifei/Vanguard-Expedition/releases/tag/v0.2.0",
		"platforms": {
			"windows": {
				"filename": "ExpeditionGuild-v0.2.0-windows-x86_64.zip",
				"url": "https://example.com/win.zip",
				"size_bytes": 42000000,
				"sha256": "abc123",
			},
			"macos": {
				"filename": "ExpeditionGuild-v0.2.0-macos-universal.zip",
				"url": "https://example.com/mac.zip",
				"size_bytes": 45000000,
				"sha256": "def456",
			},
		},
	})
	var win_res := UpdateChecker.parse_manifest(payload, "0.1.0", "Windows")
	_check(bool(win_res.get("ok", false)), "valid manifest parses ok")
	_check(String(win_res.get("state", "")) == "available", "0.2.0 > 0.1.0 reports available")
	_check(bool(win_res.get("has_update", false)), "has_update is true")
	_check(String(win_res.get("tag", "")) == "v0.2.0", "extracts tag")
	_check(String(win_res.get("direct_url", "")) == "https://example.com/win.zip", "resolves windows direct URL")
	_check(String(win_res.get("sha256", "")) == "abc123", "resolves windows sha256")
	_check(String(win_res.get("download_url", "")) == UpdateChecker.DEFAULT_DOWNLOAD_PAGE, "resolves current download page")
	_check(UpdateChecker.PAGES_MANIFEST_URL == "https://leongsaifei.github.io/Vanguard-Expedition/latest.json", "Pages manifest URL")
	_check(UpdateChecker.RELEASE_MANIFEST_URL == "https://github.com/LeongSaifei/Vanguard-Expedition/releases/latest/download/latest.json", "Release fallback URL")

	var mac_res := UpdateChecker.parse_manifest(payload, "0.2.0", "macOS")
	_check(bool(mac_res.get("ok", false)) and String(mac_res.get("state", "")) == "up_to_date", "0.2.0 == 0.2.0 reports up_to_date")
	_check(not bool(mac_res.get("has_update", true)), "has_update is false when up to date")
	_check(String(mac_res.get("direct_url", "")) == "https://example.com/mac.zip", "resolves macos direct URL")

	var bad_json := UpdateChecker.parse_manifest("{broken", "0.1.0", "Windows")
	_check(not bool(bad_json.get("ok", true)) and String(bad_json.get("error", "")) == "invalid_json", "rejects malformed JSON")

	var bad_ver := UpdateChecker.parse_manifest('{"version":"invalid"}', "0.1.0", "Windows")
	_check(not bool(bad_ver.get("ok", true)) and String(bad_ver.get("error", "")) == "invalid_version", "rejects invalid manifest version")
