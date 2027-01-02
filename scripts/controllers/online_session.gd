extends Node
## One account per window. No tokens, credentials, draft or match state go into game saves.
const Race = preload("res://scripts/models/expedition/race.gd")
const Store = preload("res://scripts/services/save_store.gd")
const Journey = preload("res://scripts/models/expedition/journey.gd")
const LoginStore = preload("res://scripts/services/login_store.gd")
const BASE := "https://62.234.96.76/api/"
const AUTH := ["register", "login", "logout"]
const FINAL := ["done", "closed", "error"]

signal presented(data: Dictionary)
signal frame_updated(snapshot: Dictionary)
## A manual sign-in has a playable new profile. A remembered session never starts onboarding.
signal fresh_login(local_only: bool)

var host: WeakRef
var workers: WorkerService
var _local_only: bool
var _store := LoginStore.new()
var _reading := false
var _cached_name := ""
var _auth_status_only := false
var _remember := false
var _owns_login := false
var _write_task := -1
var _session_id := 0
var _http := HTTPRequest.new()
var _token := ""
var _username := ""
var _revision := -1
var _stamp := 0
var _room := {}
var _plan := {}
var _catalog := {}
var _pending := ""
var _queued := {}
var _visible := false
var _account_open := false
var _welcome := false
var _poll := 0.0
var _battle: RefCounted
var _watch := -1
var _live_watch := false
var _watched_match := ""
var _room_lobby := false
var _sample := 0.0
var _message := ""
var _stats := {}
var _receipt := {}
var _auto_claim := false
var _linked := false
var _away := false
var _dirty := false
var _timer := 0.0
var _silent := false
var _leaving := false
var _handoff := false
var _exit_attempt := 0
var _generation := 0
var _sent_generation := 0
var _fresh_account := false
var _switched_auth := ""
var _logout_after_upload := false

func _init(local_only: bool = OS.has_feature("editor")) -> void:
	_local_only = local_only


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http.timeout = 35.0
	_http.max_redirects = 0
	_http.body_size_limit = 1500000
	add_child(_http)
	_http.request_completed.connect(_completed)
	set_process(false)

func _exit_tree() -> void:
	shutdown()

func shutdown() -> void:
	_http.cancel_request()
	_pending = ""
	if workers != null and _write_task >= 0:
		workers.wait(_write_task)
		_write_task = -1
	_clear_user()
	set_process(false)

func _clear_user() -> void:
	_auth_status_only = false
	_stats = {}
	detach_progress(false)
	_session_id += 1
	_reading = false
	_cached_name = ""
	_remember = false
	_fresh_account = false
	_switched_auth = ""
	_logout_after_upload = false
	_away = false
	_live_watch = false
	_watched_match = ""
	_room_lobby = false
	_stop()
	_username = ""
	_token = ""
	_stamp = 0
	_revision = -1
	_room = {}
	_plan = {}
	_queued = {}

func _restore_login() -> void:
	if workers == null or _reading or _welcome or not _login_allowed() or not _token.is_empty() \
			or not _pending.is_empty() or not _store.exists():
		return
	_receipt = _store.sync_receipt(Store.DEFAULT_PATH) if _cloud_allowed() else {}
	_reading = true
	_owns_login = true
	if workers.submit(_store.read, _login_read.bind(_session_id), "restore game login") < 0:
		_reading = false
	_publish()

func _login_read(result: Dictionary, session: int) -> void:
	if session != _session_id or not _reading or not is_inside_tree():
		result.clear()
		return
	_reading = false
	if not _login_allowed() or result.is_empty():
		result.clear()
		_feedback("login_unavailable")
		return
	_cached_name = result.user
	_token = result.token
	result.clear()
	# Only a successful server check may expose an active player or enable the race lobby.
	_request_session()
	_publish()

func _forget_login() -> void:
	_session_id += 1
	_reading = false
	if not _owns_login:
		return
	_owns_login = false
	var handle := _store.forget()
	if workers != null and not handle.is_empty():
		workers.submit(LoginStore.erase_key.bind(handle), Callable(), "remove game login")

func _save_login() -> void:
	if not _login_allowed():
		return
	_owns_login = true
	_forget_login()
	if not _remember:
		return
	_owns_login = true
	if workers != null:
		_write_task = workers.submit(_store.write_task(_username, _token), _login_saved.bind(_session_id), "remember game login")
	if _write_task < 0:
		_login_saved(false, _session_id)

func _login_saved(saved: bool, session: int) -> void:
	if session != _session_id or not is_inside_tree():
		return
	_write_task = -1
	if not saved:
		var client: RefCounted = host.get_ref() if host != null else null
		if client != null and is_instance_valid(client.view):
			client.view.show_message(GameText.battle_ui("race.remember_failed"))
		if _pending.is_empty():
			_feedback("remember_failed")
	elif _account_open:
		_publish()

func _match_key(room: Dictionary) -> String:
	if room.is_empty() or not room.has("plans"):
		return ""
	return "%s:%d:%d" % [room.get("code", ""), int(room.get("round", 1)), int(room.get("seed", 0))]

func _should_poll() -> bool:
	return not _room.is_empty() and _room.get("phase", "") not in ["closed", "error"]

func _sync_clock() -> void:
	set_process(_visible and not _welcome and (_battle != null or _should_poll()))

func signed_in() -> bool:
	return not _token.is_empty() and not _username.is_empty() and (_local_only or _revision >= 0) and _pending.is_empty()

func finish_welcome(unstarted_campaign := false) -> void:
	var new_profile := _welcome and (_revision == 0 or (_revision > 0 and unstarted_campaign))
	_welcome = false
	_visible = false
	_http.cancel_request()
	_pending = ""
	_queued = {}
	_message = ""
	_sync_clock()
	if new_profile:
		fresh_login.emit(false)

func _process(delta: float) -> void:
	if _battle != null:
		_battle.tick(minf(delta, 0.20))
		_sample += delta
		if _battle.finished() or not _battle.active():
			if _live_watch:
				_watched_match = _match_key(_room)
				_live_watch = false
			_stop()
			_publish()
		elif _sample >= 1.0 / 30.0:
			_sample = 0.0
			frame_updated.emit(_battle.snapshot())
	if _should_poll():
		_poll -= delta
		if _poll <= 0.0 and _pending.is_empty():
			_send("status", {})

func command(action: String, args: Dictionary) -> void:
	if _leaving:
		return
	match action:
		"auto_login":
			_restore_login()
			return
		"welcome":
			_welcome = true
			return
		"account_open":
			_account_open = true
			_visible = false
			if _message not in ["auth", "login_unavailable", "remember_failed"]:
				_message = ""
			_publish()
			if not _token.is_empty() and _pending.is_empty():
				_request_session()
			return
		"account_hide":
			_account_open = false
			return
		"restore_welcome":
			if _welcome and _revision > 0:
				_confirm("download", str(args.user), int(args.revision))
			return
		"logout":
			if _pending in ["register", "login", "download", "logout"] or _logout_after_upload:
				return
			if not _pending.is_empty():
				_feedback("busy_wait")
				return
			if _linked and _dirty and not _token.is_empty() and _cloud_allowed():
				_logout_after_upload = true
				_upload(true, false)
				return
			_perform_logout()
			return
		"open":
			_account_open = false
			_visible = true
			if _message != "auth":
				_message = ""
			if _catalog.is_empty():
				_catalog = Race.catalog()
			if _battle == null and _room.get("phase", "") in ["running", "done"] and _room.has("plans") \
					and _watched_match != _match_key(_room):
				_play(int(_room.seat), true)
			else:
				_publish()
			if not _token.is_empty() and _pending.is_empty():
				_request_session()
			return
		"hide":
			_visible = false
			_sync_clock()
			return
		"stop":
			if _live_watch:
				return
			_stop()
			_publish()
			return
		"room_lobby":
			if _room.get("phase", "") == "done" and not _live_watch:
				_stop()
				_room_lobby = true
				_publish()
			return
		"show_results":
			if _room.get("phase", "") == "done" and not _live_watch:
				_room_lobby = false
				_publish()
			return
		"confirm_leave":
			var client: RefCounted = host.get_ref() if host != null else null
			if client != null and _room.get("phase", "") in ["wait", "ban", "plan"]:
				var title := GameText.battle_ui("race.cancel" if _room.phase == "wait" else "race.leave")
				client.view.show_modal(title, GameText.battle_ui("race.leave_warning"), title,
					_leave_if_current.bind(_room.code, _room.phase), true)
			return
		"replay":
			_play(int(args.seat), false)
			return
		"move", "swap":
			_edit(action, args)
			return
	if _reading or (not _cached_name.is_empty() and action != "info"):
		return
	if not _pending.is_empty():
		if (_pending in ["status", "info"] or _silent) and _queued.is_empty():
			_queued = {"action": action, "args": args.duplicate(true), "round": _room.get("round", 1), "code": _room.get("code", "")}
		return
	_message = ""
	var body := {"code": _room.get("code", "")}
	match action:
		"register", "login":
			if not _token.is_empty():
				return
			_remember = bool(args.get("remember", false))
			var identifier := String(args.username).strip_edges()
			body = {"password": args.password}
			if action == "register" or identifier.contains("@"):
				body.email = identifier
			else:
				body.username = identifier
		"info":
			_request_session()
			return
		"create":
			body.stage = int(args.stage)
		"join":
			body.code = String(args.code).strip_edges().to_upper()
		"ban":
			body.hero = args.hero
		"leave":
			_live_watch = false
			_room_lobby = false
			_stop()
		"rematch":
			body.round = int(_room.get("round", 1))
			body.accept = bool(args.get("accept", false))
			body.mode = str(args.get("mode", "ban"))
			body.stage = int(args.get("stage", _room.get("stage", 0)))
		"lock":
			if _plan.is_empty() or Race.formation(_room, _plan).is_empty():
				return
			body.plan = _plan
		"upload", "download":
			if not _cloud_allowed() or _revision < 0:
				_feedback("local_only" if _local_only else "disabled")
				return
			var client: RefCounted = host.get_ref()
			var text := GameText.battle_ui("race.confirm_upload") if action == "upload" else GameText.battle_ui("race.confirm_download")
			var title := GameText.battle_ui("race.upload") if action == "upload" else GameText.battle_ui("race.download")
			client.view.show_modal(title, text % [_username, _revision], title, _confirm.bind(action, _username, _revision), true)
			return
		_:
			return
	_send(action, body)

func _perform_logout() -> void:
	_logout_after_upload = false
	_forget_login()
	_http.cancel_request()
	_pending = ""
	_silent = false
	var authenticated := not _token.is_empty()
	if authenticated:
		_send("logout", {})
	_clear_user()
	_feedback("busy_wait" if _pending == "logout" else "signed_out")


func _leave_if_current(code: String, phase: String) -> void:
	if _room.get("code", "") == code and _room.get("phase", "") == phase:
		command("leave", {})

func _request_session() -> void:
	# The info endpoint also reads the account's cloud progress. Room status only validates the session.
	_send("status" if _local_only else "info", {})

func _login_allowed() -> bool:
	var owner_ref: RefCounted = host.get_ref() if host != null else null
	return owner_ref != null and owner_ref.saves.path == Store.DEFAULT_PATH and owner_ref.saves.writable \
		and not owner_ref._is_economy_test_active() and OS.get_environment("DUELIST_BATTLE_TEST") != "1"

func _cloud_allowed() -> bool:
	return not _local_only and _login_allowed()

func detach_progress(forget := true) -> void:
	if forget and not _local_only:
		_store.forget_progress()
	_receipt = {}
	_auto_claim = false
	_generation += 1
	_linked = false
	_dirty = false
	_queued = {}

func local_action() -> void:
	# Never replace player input while an automatic account restore is in flight.
	_receipt = {}
	if _auto_claim:
		detach_progress()


func local_saved() -> void:
	_dirty = _linked
	if _linked and _cloud_allowed():
		_store.bind_progress(Store.DEFAULT_PATH, _username, _revision, _stamp, false)

func sync_tick(delta: float) -> void:
	if not _linked or _leaving:
		return
	_timer -= delta
	if _timer <= 0.0 and _dirty and _pending.is_empty() and not _welcome and _cloud_allowed():
		_upload(true, false)

func upload_on_exit() -> bool:
	if not _linked or not _cloud_allowed() or _pending in ["logout", "download"]:
		return false
	_leaving = true
	_queued = {}
	get_tree().paused = true
	_exit_attempt += 1
	get_tree().create_timer(90.0, true).timeout.connect(_exit_timeout.bind(_exit_attempt))
	if _pending.is_empty():
		_upload.call_deferred(true, true)
	return true

func _exit_timeout(attempt: int) -> void:
	if _leaving and _exit_attempt == attempt:
		_http.cancel_request()
		_pending = ""
		_finish_exit(false)

func _finish_exit(success: bool) -> void:
	var client: RefCounted = host.get_ref()
	_leaving = false
	_handoff = false
	get_tree().paused = false
	if success:
		client.exit_requested.emit()
	else:
		client.closing = false
		client.view.show_modal(GameText.battle_ui("race.cloud"), GameText.battle_ui("race.handoff_failed"),
			GameText.battle_ui("race.exit_local"), func(): client.exit_requested.emit(), true)

func _upload(silent: bool, away: bool) -> void:
	_timer = 60.0
	var client: RefCounted = host.get_ref()
	var state: Dictionary = client.model.export_state()
	state.last_seen = maxi(int(state.last_seen), int(Time.get_unix_time_from_system()))
	var records := Journey.capture(client.teams)
	if not _cloud_allowed() or Store.validate(state).is_empty() or not EconomyLedger.detect_pollution(state).is_empty() or not Journey.valid(state, records):
		_feedback("save")
		if _leaving:
			_finish_exit(false)
		elif _logout_after_upload:
			_logout_after_upload = false
		return
	_dirty = false
	_silent = silent
	_handoff = away
	_send("upload", {"revision": _revision, "state": state, "runs": records, "away": away})

func _confirm(action: String, user: String, revision: int) -> void:
	if not _cloud_allowed() or _username != user or _revision != revision or not _pending.is_empty():
		_feedback("conflict")
		return
	if action == "upload":
		_upload(false, false)
	else:
		_send(action, {"revision": revision})

func _send(action: String, body: Dictionary) -> void:
	if _local_only and action in ["info", "upload", "download"]:
		_feedback("local_only")
		return
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not _token.is_empty():
		headers.append("Authorization: Bearer " + _token)
	var route := "v2/" if action not in AUTH else ("v2/auth/" if body.has("email") else "v1/auth/")
	var url := BASE + route + action
	if action not in AUTH:
		body.protocol = int(Race.RULES.data.protocol)
		body.race_version = 2 if action == "status" and _auth_status_only else int(Race.RULES.data.race_version)
	_pending = action
	_sent_generation = _generation
	_poll = 1.5
	_http.timeout = 85.0 if action in ["upload", "download"] else 35.0
	if _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body, "", true, true)) != OK:
		_auth_status_only = false
		_auto_claim = false
		_pending = ""
		_silent = false
		_dirty = _linked
		_feedback("network")
		if _leaving:
			_finish_exit(false)
		elif _logout_after_upload:
			_logout_after_upload = false
	elif action not in ["status", "info"] and not _silent:
		_feedback("busy_wait")
	elif action in ["info", "status"] and not _cached_name.is_empty():
		_feedback("")

func _completed(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	var action := _pending
	if action.is_empty():
		return
	_pending = ""
	var silent := _silent
	_silent = false
	var raw: Variant = JSON.parse_string(bytes.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and bytes.size() > 0 else null
	var data: Dictionary = raw if raw is Dictionary else {}
	# A pre-upgrade server can still verify a developer login. Never use its match data.
	if action == "status" and _local_only:
		if _auth_status_only:
			_auth_status_only = false
			if data.has("room"): data.room = {}
		elif code == 409 and data.get("detail") == "version" and (not _cached_name.is_empty() or not _switched_auth.is_empty() or _welcome):
			_auth_status_only = true
			_send("status", {})
			return
	if action == "download":
		_auto_claim = false
	if action in ["download", "upload"] and _sent_generation != _generation:
		_revision = -1
		_feedback("conflict")
		return
	if action == "logout":
		_clear_user()
		_feedback("signed_out")
		return
	if code < 200 or code >= 300 or data.is_empty():
		_queued = {}
		var reason := str(data.get("detail", "network"))
		if code == 401:
			reason = "credentials" if action in AUTH else "auth"
			if action not in AUTH:
				_forget_login()
			_clear_user()
		elif code == 429:
			reason = "busy"
		elif action in AUTH and code > 0:
			if code == 409:
				reason = "taken"
			elif code >= 500:
				reason = "network"
			elif reason != "email":
				reason = "invalid_user"
		elif reason not in ["conflict", "save", "missing", "turn", "locked", "already", "version", "busy", "empty", "invalid", "closed"]:
			reason = "network"
		if reason == "conflict":
			_revision = -1
			detach_progress()
		_dirty = _linked
		_poll = 4.0
		_feedback(reason)
		if _leaving:
			_finish_exit(false)
		elif _logout_after_upload:
			_logout_after_upload = false
		return
	if action in ["register", "login"]:
		_fresh_account = not _local_only and action == "register"
		_switched_auth = "" if _welcome else action
		_token = data.access_token
		_username = data.user.username
		_save_login()
		_message = ""
		_request_session()
		_publish()
		return
	var restoring := not _cached_name.is_empty() and action == ("status" if _local_only else "info")
	if restoring:
		var valid_reply := data.get("room") is Dictionary if _local_only else data.has_all(["revision", "stamp"])
		if not valid_reply:
			_feedback("network")
			return
		_username = _cached_name
		_cached_name = ""
	if data.get("stats") is Dictionary:
		_stats = data.stats
	if action == "download":
		if not _cloud_allowed() or int(data.get("source_revision", data.revision)) != _revision:
			_feedback("conflict")
			return
		var progress := Store.validate(data.state)
		var client: RefCounted = host.get_ref()
		client._finish_autosave()
		var records: Variant = data.get("runs", [])
		if progress.is_empty() or not Journey.valid(progress, records) or not EconomyLedger.detect_pollution(progress).is_empty() \
			or client.saves.replace_with_backup(client._official_progress(), progress) != OK:
			_feedback("save")
			return
		client._switch_session(progress, GameText.battle_ui("race.loaded"), records, not data.has("source_revision"))
		if not client.save(false):
			_feedback("save")
			return
	var changed: bool = restoring or action != "status" or data.get("room", {}) != _room or _message == "network"
	var conflict := action == "info" and _linked and int(data.revision) != _revision
	if not _local_only and data.has("revision"):
		_revision = int(data.revision)
		_stamp = int(data.stamp)
		_away = data.get("away", false)
		var switch_mode := _switched_auth if action == "info" else ""
		if action == "info":
			_switched_auth = ""
		if conflict:
			detach_progress()
		elif action in ["upload", "download"]:
			_linked = not _away
			_timer = 60.0
			_store.bind_progress(Store.DEFAULT_PATH, _username, _revision, _stamp, _away)
		elif restoring and not _welcome and _cloud_allowed() and _revision > 0 and _receipt == {
				"owner": _username.sha256_text(), "revision": _revision, "stamp": _stamp, "away": _away}:
			_receipt = {}
			if _away:
				_auto_claim = true
				_send("download", {"revision": _revision})
				_publish()
				return
			_linked = true
			_dirty = true
			_timer = 60.0
		elif action == "info" and not _welcome and not switch_mode.is_empty() and _cloud_allowed():
			if switch_mode == "login" and _revision > 0:
				_fresh_account = false
				_send("download", {"revision": _revision})
				_publish()
				return
			elif _revision == 0:
				var client: RefCounted = host.get_ref() if host != null else null
				if client != null and client.has_method("reset_for_new_account") and client.reset_for_new_account(GameText.battle_ui("race.new_account_ready")):
					_linked = true
					_timer = 0.0
					_dirty = true
					fresh_login.emit(false)
		elif action == "info" and _revision == 0 and (_welcome or _fresh_account) and _cloud_allowed():
			_linked = true
			_timer = 0.0
			_dirty = true
		_fresh_account = false
	if _logout_after_upload and action == "upload":
		_perform_logout()
		return
	if _leaving:
		if _handoff or conflict:
			_finish_exit(not conflict and _away)
		else:
			_upload(true, true)
		return
	if data.has("room"):
		_accept_room(data.room)
		if _local_only and action == "status" and not _switched_auth.is_empty():
			_switched_auth = ""
			fresh_login.emit(true)
	if changed and (not silent or _account_open):
		_message = "saved" if action == "upload" else ("loaded" if action == "download" else "")
		if conflict:
			_message = "conflict"
		_publish()
	if not _queued.is_empty():
		var item := _queued
		_queued = {}
		if item.code == _room.get("code", "") and int(item.round) == int(_room.get("round", 1)):
			command(item.action, item.args)

func _accept_room(next: Dictionary) -> void:
	if not next.is_empty() and int(next.get("race_version", 0)) != int(Race.RULES.data.race_version):
		next = {}
	var same: bool = next.get("code", "") == _room.get("code", "")
	var same_round: bool = same and int(next.get("round", 1)) == int(_room.get("round", 1))
	if not same_round:
		_plan = {}
		_room_lobby = false
		_live_watch = false
		_stop()
	if next.get("phase", "") != "done":
		_room_lobby = false
	_room = next
	if _room.get("phase", "") == "plan" and _plan.is_empty():
		_plan = _room.mine.duplicate(true) if _room.has("mine") else Race.default_plan(_room)
	if _visible and _battle == null and _room.get("phase", "") in ["running", "done"] and _room.has("plans") \
			and _watched_match != _match_key(_room):
		_play(int(_room.seat), true)

func _edit(action: String, args: Dictionary) -> void:
	if _room.get("phase") != "plan" or _room.has("mine") or _pending == "lock":
		return
	var next := _plan.duplicate(true)
	if action == "swap":
		var order: Array = next.gear[args.slot]
		var tmp: int = order[args.a]
		order[args.a] = order[args.b]
		order[args.b] = tmp
	else:
		var i: int = _room.heroes.find(args.hero)
		if i < 0:
			return
		var to := [int(args.x), int(args.y)]
		var other: int = next.cells.find(to)
		if other >= 0:
			next.cells[other] = next.cells[i]
		next.cells[i] = to
	if Race.formation(_room, next).is_empty():
		_feedback("invalid" if action == "swap" else "bad_cell")
		return
	_plan = next
	_feedback("")

func _play(seat: int, live := false) -> void:
	if seat not in [0, 1] or not _room.has("plans"):
		return
	_stop()
	var team := Race.formation(_room, _room.plans[seat])
	if team.is_empty():
		_feedback("invalid")
		return
	_battle = Race.Expedition.new()
	var errors: Array = _battle.begin(team.stage, _room.heroes, team.roster, int(_room.seed), team.cells, team.slots, {}, {}, {}, team.race_ability)
	if not errors.is_empty():
		_stop()
		_feedback("invalid")
		return
	_watch = seat
	_live_watch = live
	_publish()
	frame_updated.emit(_battle.snapshot())

func _stop() -> void:
	if _battle != null:
		_battle.close()
		_battle = null
	_watch = -1
	_live_watch = false

func _feedback(key: String) -> void:
	_message = key
	_publish()

func _publish() -> void:
	_sync_clock()
	if not _visible and not _account_open and not _welcome:
		return
	var data := {"user": _username, "revision": _revision, "stamp": _stamp, "message": _message,
		"linked": _linked, "away": _away, "cloud": _cloud_allowed(), "local_only": _local_only}
	data.restoring = _auto_claim or _reading or (not _cached_name.is_empty() and _pending in ["info", "status"])
	if data.restoring:
		data.message = "auto_login"
	if _welcome or _account_open:
		data.cached_user = _cached_name
		data.remembered = _owns_login and not _username.is_empty() and _store.exists() and _write_task < 0
		presented.emit(data)
		return
	data.merge({"stats": _stats, "room": _room, "plan": _plan, "catalog": _catalog, "watch": _watch,
		"live_watch": _live_watch, "room_lobby": _room_lobby,
		"pending": _pending if _pending in ["create", "join", "ban", "lock", "leave", "rematch"] else ""})
	if _room.get("phase") == "plan" and not _plan.is_empty():
		data.preview = Race.preview(_room, _plan)
	presented.emit(data.duplicate(true))
