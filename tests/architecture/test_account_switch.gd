extends SceneTree
## Headless regression tests for multi-account switching and fresh registration isolation.

const OnlineSession = preload("res://scripts/controllers/online_session.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks := 0
var failures := 0


class FakeSaves extends RefCounted:
	var path: String = SaveStore.DEFAULT_PATH
	var writable: bool = true


class FakeHost extends RefCounted:
	var saves: FakeSaves = FakeSaves.new()
	var reset_calls: int = 0
	var last_notice: String = ""

	func _is_economy_test_active() -> bool:
		return false

	func reset_for_new_account(notice: String) -> bool:
		reset_calls += 1
		last_notice = notice
		return true


class TestSession extends OnlineSession:
	var sent: Array[Dictionary] = []
	var fresh_profiles: Array[bool] = []

	func _send(action: String, body: Dictionary) -> void:
		sent.append({"action": action, "body": body.duplicate(true)})
		_pending = action


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + label)


func _json_bytes(payload: Dictionary) -> PackedByteArray:
	return JSON.stringify(payload).to_utf8_buffer()


func _make_session(host_obj: FakeHost, local_only := false) -> TestSession:
	var session := TestSession.new(local_only)
	session.fresh_login.connect(session.fresh_profiles.append)
	session.host = weakref(host_obj)
	root.add_child(session)
	return session


func _run() -> void:
	_test_settings_register_resets_local_progress()
	_test_settings_login_auto_downloads_cloud()
	_test_auto_login_does_not_reset_or_force_download()
	_test_welcome_register_keeps_welcome_contract()
	_test_source_login()
	_test_sync_receipt()
	print("ACCOUNT_SWITCH_TEST_COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_source_login() -> void:
	var host_obj := FakeHost.new()
	var session := _make_session(host_obj, true)
	session.command("account_open", {})
	session._pending = "login"
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"access_token": "test-only", "user": {"username": "test-player"},
	}))
	_check(session.sent.size() == 1 and session._pending == "status", "source login requests room status only")
	_check(session.fresh_profiles.is_empty(), "guide waits for the room status reply")
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({"room": {}}))
	_check(session.signed_in() and session._login_allowed() and not session._cloud_allowed(), "local login is independent of cloud sync")
	session.command("upload", {})
	session.command("download", {})
	session.local_saved()
	session.sync_tick(65.0)
	_check(not session.upload_on_exit() and session.sent.size() == 1 and host_obj.reset_calls == 0, "no cloud transfer or reset on source builds")
	session.command("open", {})
	_check(session._pending == "status", "race lobby uses room status without cloud metadata")
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({"room": {}}))
	session.command("create", {"stage": 17})
	_check(session._pending == "create", "source login permits PvP")
	_check(session.fresh_profiles == [true], "source sign-in emits once, later room refreshes do not reopen the guide")
	session.queue_free()

	var cached := _make_session(host_obj, true)
	cached._cached_name = "test-player"
	cached._token = "test-only"
	cached.command("info", {})
	_check(cached._pending == "status", "remembered source login never requests cloud info")
	cached._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({"room": {}}))
	_check(cached.signed_in() and cached._username == "test-player" and not cached._linked, "remembered source login validates via room status")
	_check(cached.fresh_profiles.is_empty(), "restored source login leaves the guide closed")
	cached.queue_free()


func _test_settings_register_resets_local_progress() -> void:
	var host_obj := FakeHost.new()
	var session := _make_session(host_obj)
	session._welcome = false
	session._pending = "register"
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"access_token": "tok_new_user",
		"user": {"username": "new@example.com"},
	}))
	_check(session.sent.size() == 1 and String(session.sent[0].action) == "info", "register triggers info lookup")
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"revision": 0,
		"stamp": 0,
		"away": false,
	}))
	_check(host_obj.reset_calls == 1, "registering new account in settings resets local progress instead of leaking old save")
	_check(session._linked and session._dirty, "new account links and queues initial clean upload")
	_check(session._switched_auth.is_empty(), "switched_auth cleared after info")
	_check(session.fresh_profiles == [false], "fresh registration from settings starts onboarding after reset")
	session.queue_free()


func _test_settings_login_auto_downloads_cloud() -> void:
	var host_obj := FakeHost.new()
	var session := _make_session(host_obj)
	session._welcome = false
	session._pending = "login"
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"access_token": "tok_account_b",
		"user": {"username": "player_b@example.com"},
	}))
	_check(session.sent.size() == 1 and String(session.sent[0].action) == "info", "login triggers info lookup")
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"revision": 5,
		"stamp": 1700000000,
		"away": false,
	}))
	_check(host_obj.reset_calls == 0, "logging into existing account does not wipe before download")
	_check(session.sent.size() == 2 and String(session.sent[1].action) == "download", "logging into existing account in settings auto-downloads cloud save")
	_check(int(session.sent[1].body.get("revision", -1)) == 5, "auto-download requests exact server revision")
	_check(session.fresh_profiles.is_empty(), "cloud download never starts onboarding over old local progress")
	session.queue_free()


func _test_auto_login_does_not_reset_or_force_download() -> void:
	var host_obj := FakeHost.new()
	var session := _make_session(host_obj)
	session._welcome = false
	session._cached_name = "returning_player"
	session._token = "tok_cached"
	session._pending = "info"
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"revision": 4,
		"stamp": 1700000000,
		"away": false,
	}))
	_check(host_obj.reset_calls == 0, "normal startup auto_login never resets local progress")
	_check(session.sent.is_empty(), "normal startup auto_login does not force cloud download")
	_check(session._username == "returning_player", "normal startup auto_login restores username")
	_check(session.fresh_profiles.is_empty(), "automatic login does not start onboarding")
	session.queue_free()


func _test_welcome_register_keeps_welcome_contract() -> void:
	var host_obj := FakeHost.new()
	var session := _make_session(host_obj)
	session._welcome = true
	session._pending = "register"
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"access_token": "tok_first_launch",
		"user": {"username": "first@example.com"},
	}))
	session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _json_bytes({
		"revision": 0,
		"stamp": 0,
		"away": false,
	}))
	_check(host_obj.reset_calls == 0, "welcome screen registration preserves first-launch contract")
	_check(session._linked and session._dirty, "welcome screen registration links cloud sync")
	_check(session.fresh_profiles.is_empty(), "welcome must finish before the map opens")
	session.finish_welcome()
	session.finish_welcome()
	_check(session.fresh_profiles == [false], "one welcome registration starts onboarding only once")
	session.queue_free()
	for unstarted in [false, true]:
		var returning := _make_session(host_obj)
		returning._welcome = true
		returning._revision = 3
		returning.finish_welcome(unstarted)
		returning.finish_welcome(unstarted)
		_check(returning.fresh_profiles.size() == int(unstarted), "first install only offers onboarding for unstarted cloud campaigns")
		returning.queue_free()


func _test_sync_receipt() -> void:
	var host_obj := FakeHost.new()
	for away in [false, true]:
		for rev in [4, 5]:
			var session := _make_session(host_obj)
			session._cached_name = "player"
			session._token = "test"
			session._pending = "info"
			session._receipt = {"owner":"player".sha256_text(), "revision":4, "stamp":100, "away":away}
			session._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(),
				_json_bytes({"revision":rev, "stamp":100, "away":away}))
			_check(session._linked == (rev == 4 and not away), "resume only an acknowledged local file")
			_check(session.sent.size() == int(away and rev == 4), "claim only own handoff")
			if session._auto_claim:
				session.local_action()
				_check(session._generation != session._sent_generation, "ignore a delayed claim after player input")
			session.queue_free()
