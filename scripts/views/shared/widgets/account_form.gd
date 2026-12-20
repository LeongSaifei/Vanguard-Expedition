extends VBoxContainer
## First launch and the account page share one credential form. Secrets never enter preferences.
signal action(key: String, args: Dictionary)
signal finished
signal entry_changed(ready_to_enter: bool, downloading: bool)

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
var welcome := false
var identifier: LineEdit
var _password: LineEdit
var _remember: CheckBox
var _hint: Label
var _notice: Label
var _actions: HBoxContainer
var _register: Button
var _login: Button
var _resume: Button
var _detail: Label
var _sync_hint: Label
var _upload: Button
var _download: Button
var _refresh: Button
var _logout: Button
var _user := ""
var _revision := -1
var confirmed := false

func _ready() -> void:
	UI.set_spacing(self, 6 if welcome else 10)
	if not welcome:
		var title := _label(Color("432d21"))
		UI.Typography.apply(title, &"heading", 21)
		UI.set_copy(title, _t("account"))
	_hint = _label(Color("614b39"))
	UI.set_copy(_hint, _t("welcome_hint" if welcome else "session"))
	if not welcome:
		_detail = _label(Color("432d21"))
		_sync_hint = _label(Color("614b39"))
		_detail.hide()
		_sync_hint.hide()
	identifier = _field("username", 254)
	identifier.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	_password = _field("password", 128)
	_password.secret = true
	_password.context_menu_enabled = false
	_password.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	identifier.text_submitted.connect(func(_value: String): _password.grab_focus())
	_password.text_submitted.connect(func(_value: String): _submit("login"))
	_remember = CheckBox.new()
	_remember.name = "RememberLogin"
	_remember.button_pressed = true
	_remember.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	UI.set_copy(_remember, _t("remember"))
	add_child(_remember)
	_actions = HBoxContainer.new()
	UI.set_spacing(_actions, 10)
	add_child(_actions)
	_register = _button("Register", "register", welcome, _submit.bind("register"))
	_login = _button("Login", "login", not welcome, _submit.bind("login"))
	_resume = _button("Resume", "download", true, _continue)
	_resume.hide()
	if not welcome:
		_download = _button("Download", "download", true, action.emit.bind("download", {}))
		_upload = _button("Upload", "upload", false, action.emit.bind("upload", {}))
		_refresh = _button("Refresh", "refresh", false, action.emit.bind("info", {}))
		_logout = _button("Logout", "logout", false, action.emit.bind("logout", {}))
		for control: Button in [_download, _upload, _refresh, _logout]:
			control.hide()
	_notice = _label(Color("963d28"))
	_notice.custom_minimum_size.y = 24
	visibility_changed.connect(_on_visibility_changed)

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_password.clear()
	if not welcome:
		action.emit("account_open" if is_visible_in_tree() else "account_hide", {})

func _t(key: String) -> String:
	var path := "race." + key
	return GameText.battle_ui(path)

func _label(ink: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.Typography.apply(label, &"body", 14)
	UI.set_ink(label, ink)
	add_child(label)
	return label

func _field(key: String, limit: int) -> LineEdit:
	var field := LineEdit.new()
	field.name = key
	field.placeholder_text = _t(key)
	field.max_length = limit
	field.custom_minimum_size.y = 42
	add_child(field)
	return field

func _button(id: String, key: String, primary: bool, callback: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 38
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	UI.set_copy(button, _t(key))
	if primary:
		UI.style_war_order_button(button, "vermilion", 12, 6)
	else:
		UI.style_cedar_slip_button(button, 10, 5)
	button.pressed.connect(callback)
	_actions.add_child(button)
	return button

func _submit(key: String) -> void:
	if _login.disabled or not _user.is_empty():
		return
	var user := identifier.text.strip_edges()
	if key == "register" or user.contains("@"):
		var parts := user.split("@")
		if parts.size() != 2 or parts[0].is_empty() or parts[1].find(".") <= 0 or user.ends_with(".") or user.contains(" "):
			UI.set_copy(_notice, _t("email"))
			identifier.grab_focus()
			return
	if user.length() < 3 or _password.text.length() < 10:
		UI.set_copy(_notice, _t("invalid_user"))
		return
	var secret := _password.text
	_password.clear()
	UI.set_copy(_notice, "")
	action.emit(key, {"username": user, "password": secret, "remember": _remember.button_pressed})

func _continue() -> void:
	if _revision < 0:
		action.emit("info", {})
	else:
		action.emit("restore_welcome", {"user": _user, "revision": _revision})

func set_busy(busy: bool) -> void:
	_login.disabled = busy
	_register.disabled = busy
	_resume.disabled = busy
	_remember.disabled = busy
	identifier.editable = not busy
	_password.editable = not busy

func _present_user(data: Dictionary) -> void:
	_user = data.user
	_revision = int(data.revision)
	var entering: bool = _user.is_empty() and not data.get("restoring", false) and str(data.get("cached_user", "")).is_empty()
	identifier.visible = entering
	_password.visible = entering
	_remember.visible = entering
	_register.visible = entering
	_login.visible = entering
	if not entering:
		identifier.clear()
		_password.clear()
	set_busy(data.message == "busy_wait" or data.get("restoring", false))
	UI.set_copy(_notice, _t(data.message) if not data.message.is_empty() and not data.get("restoring", false) else "")

func present_account(data: Dictionary) -> void:
	if welcome or not is_visible_in_tree() or data.has("catalog"):
		return
	_present_user(data)
	var logged := not _user.is_empty()
	var cached := str(data.get("cached_user", ""))
	var restoring := bool(data.get("restoring", false))
	var local_only := bool(data.get("local_only", false))
	if restoring:
		UI.set_copy(_hint, _t("auto_login"))
	elif not cached.is_empty():
		UI.set_copy(_hint, _t("resume_login") % cached)
	elif logged:
		UI.set_copy(_hint, _t("remembered" if data.get("remembered", false) else "identity") % _user)
	else:
		UI.set_copy(_hint, _t("local_only" if local_only else "session"))
	_detail.visible = logged
	_sync_hint.visible = logged and data.cloud and _revision >= 0
	_logout.visible = logged or restoring or not cached.is_empty()
	_refresh.visible = not restoring and (not cached.is_empty() or (logged and data.cloud))
	_upload.visible = _sync_hint.visible
	_download.visible = _sync_hint.visible and _revision > 0
	for control: Button in [_download, _upload, _refresh, _logout]:
		control.disabled = _login.disabled
	if restoring:
		_logout.disabled = false
	if not logged:
		return
	if not _sync_hint.visible:
		UI.set_copy(_detail, _t("local_only" if local_only else ("refresh_cloud" if data.cloud else "disabled")))
		return
	var stamp := Time.get_datetime_string_from_unix_time(int(data.stamp), true)
	UI.set_copy(_detail, _t("cloud_version") % [_revision, stamp] if _revision > 0 else _t("empty"))
	UI.set_copy(_sync_hint, _t("linked" if data.linked else ("away" if data.away else "manual")))

func can_enter() -> bool:
	return not _user.is_empty() and _revision >= 0 and not _resume.disabled

func present_welcome(data: Dictionary) -> void:
	_present_user(data)
	var message := str(data.message)
	if can_enter() and (_revision == 0 or message == "loaded"):
		confirmed = true
		finished.emit()
		return
	var logged := not _user.is_empty()
	_resume.visible = logged and (_revision > 0 or not message.is_empty())
	entry_changed.emit(can_enter(), _revision > 0 and _resume.disabled)
	if logged:
		var stamp := Time.get_datetime_string_from_unix_time(int(data.stamp), true)
		UI.set_copy(_hint, _t("resume_hint") % [_user, stamp] if _revision > 0 else _t("lookup"))
		UI.set_copy(_resume, _t("continue_cloud" if _revision > 0 else "refresh"))
	else:
		UI.set_copy(_hint, _t("welcome_hint"))
