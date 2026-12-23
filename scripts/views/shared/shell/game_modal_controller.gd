class_name GameModalController
extends RefCounted
## Modal dialog presentation, focus trapping/restoration, archive meta summary, and import/export prompts.
## Stateless collaborator operating on GameView (zero RefCounted back-references).

const Motion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")


static func show_welcome(view: Control) -> void:
	var form := preload("res://scripts/views/shared/widgets/account_form.gd").new()
	form.name = "WelcomeAccount"
	form.welcome = true
	view.refs.modal_body.get_parent().add_child(form)
	form.action.connect(view.online_requested.emit)
	form.finished.connect(view._close_modal)
	form.entry_changed.connect(func(ready_to_enter: bool, downloading: bool):
		view.refs.modal_ok.disabled = downloading
		UI.set_copy(view.refs.modal_ok, GameText.battle_ui("race.local") if ready_to_enter or downloading else GameText.battle_ui("race.exit_local")))
	view.online_updated.connect(form.present_welcome)
	view.online_requested.emit("welcome", {})
	show_modal(view, GameText.battle_ui("race.welcome"), "", GameText.battle_ui("race.exit_local"), Callable(), false, false, true)
	form.identifier.grab_focus()


static func show_modal(view: Control, title: String, body: String, accept := "", callback := Callable(), cancel := false, receipt := false, welcome := false) -> void:
	var refs: Dictionary = view.refs
	refs.offline_receipt.visible = receipt
	refs.modal_body.visible = not receipt and not welcome
	UI.Typography.apply(refs.modal_title, &"heading" if receipt else &"display")
	if receipt:
		if is_instance_valid(view.camp_dock) and refs.offline_receipt.has_method("set_camp_context"):
			var c_lv := int(view.presentation.get("camp", {}).get("level", maxi(1, view.camp_dock.headquarters_level)))
			refs.offline_receipt.set_camp_context(
				view.camp_dock.daylight,
				int(view.camp_dock.conditions.get("season", 0)),
				c_lv,
				float(view.camp_dock.weather.snow_depth.y),
				int(view.camp_dock.conditions.get("weather", 0))
			)
		if refs.offline_receipt.has_method("set_party_context") and view.character_library != null:
			var party_visuals: Array[String] = []
			var members_dict: Dictionary = view.presentation.get("members", {})
			for pid in view.presentation.get("party", []):
				var m_entry: Dictionary = members_dict.get(str(pid), {})
				var vid := str(m_entry.get("hero", {}).get("visual_id", ""))
				if not vid.is_empty() and view.character_library.entries.has(vid) and not party_visuals.has(vid):
					party_visuals.append(vid)
				if party_visuals.size() >= 3:
					break
			if party_visuals.size() < 2:
				for m_entry in members_dict.values():
					if m_entry is Dictionary and bool(m_entry.get("owned", false)):
						var vid := str(m_entry.get("hero", {}).get("visual_id", ""))
						if not vid.is_empty() and view.character_library.entries.has(vid) and not party_visuals.has(vid):
							party_visuals.append(vid)
						if party_visuals.size() >= 3:
							break
			refs.offline_receipt.set_party_context(view.character_library, party_visuals, maxi(1, int(view.presentation.get("journey_day", 1))))
		if refs.offline_receipt.has_method("set_reunion_context"):
			var npcs_d: Dictionary = view.presentation.get("camp_npcs", {}) if view.presentation.get("camp_npcs") is Dictionary else {}
			var hub_d: Dictionary = view.presentation.get("camp_hub", {}) if view.presentation.get("camp_hub") is Dictionary else {}
			var sp_id := String(npcs_d.get("spouse_id", ""))
			var sp_name := String(npcs_d.get("spouse_name", ""))
			var bonus_tags: Array[String] = []
			if not sp_id.is_empty() and not sp_name.is_empty():
				bonus_tags.append(GameText.camp_ui("offline_receipt.bonus.spouse") % sp_name)
			var eq_ks: Array = npcs_d.get("equipped_keepsakes", [])
			if not eq_ks.is_empty():
				bonus_tags.append(GameText.camp_ui("offline_receipt.bonus.keepsakes") % eq_ks.size())
			var occ_name := String(hub_d.get("occasion_name", ""))
			if not occ_name.is_empty():
				bonus_tags.append(GameText.camp_ui("offline_receipt.bonus.occasion") % occ_name)
			var dec_name := String(hub_d.get("decree_name", ""))
			if not dec_name.is_empty():
				bonus_tags.append(GameText.camp_ui("offline_receipt.bonus.decree") % dec_name)
			refs.offline_receipt.set_reunion_context(sp_id, bonus_tags)
		refs.offline_receipt.present(view.offline_reward)
	if not view.modal.visible:
		var source_window: Window = view.management_window if view.management_window.visible else view.get_window()
		var focused := source_window.gui_get_focus_owner()
		view.modal_previous_focus = weakref(focused) if focused != null else null
	refs.modal_scroll.scroll_vertical = 0
	UI.set_copy(refs.modal_title, title)
	refs.modal_body.set_description(body)
	UI.set_copy(refs.modal_ok, GameText.interface("modal.acknowledge") if accept.is_empty() else accept)
	UI.set_copy(refs.modal_cancel, GameText.interface("game_modal_controller.show_modal.refs_modal_cancel_text"))
	refs.modal_cancel.visible = cancel
	if view.modal.has_method("configure_presentation"):
		view.modal.configure_presentation(title, body, receipt, cancel)
	view.modal_action = callback
	view.modal.visible = true
	view.dialog_window.title = title
	refs.dock_blocker.show()
	refs.management_blocker.show()
	view.window_mode.open_dialog(
		view.get_window(),
		view.management_window,
		view.dialog_window,
		refs.offline_receipt.preferred_canvas_size() if receipt else view.window_mode.Layout.DIALOG_SIZE
	)
	if receipt:
		refs.offline_receipt.play_intro.call_deferred()
	if view.motion_feedback != null:
		view.motion_feedback.reveal(view.modal.get_node("MarginContainer"), 0.14)
	for control in view.find_children("*", "Control", true, false):
		if not view.modal.is_ancestor_of(control) and control.focus_mode != Control.FOCUS_NONE and not control.has_meta("previous_focus_mode"):
			control.set_meta("previous_focus_mode", control.focus_mode)
			control.focus_mode = Control.FOCUS_NONE
	if cancel:
		refs.modal_cancel.grab_focus()
	else:
		refs.modal_ok.grab_focus()


static func close_modal(view: Control) -> void:
	var refs: Dictionary = view.refs
	var form: Control = refs.modal_body.get_parent().get_node_or_null("WelcomeAccount")
	if form != null:
		if not form.confirmed or not form.can_enter():
			view.focus_dialog()
			return
		refs.modal_ok.disabled = false
		view.online_updated.disconnect(form.present_welcome)
		form.get_parent().remove_child(form)
		form.queue_free()
		view.online_requested.emit("finish_welcome", {})
	refs.offline_receipt.finish_animation()
	view.modal.visible = false
	view.dialog_window.hide()
	refs.dock_blocker.hide()
	refs.management_blocker.hide()
	view.modal_action = Callable()
	for control in view.find_children("*", "Control", true, false):
		if control.has_meta("previous_focus_mode"):
			control.focus_mode = control.get_meta("previous_focus_mode")
			control.remove_meta("previous_focus_mode")
	if view.management_window.visible:
		view.management_window.call_deferred("grab_focus")
		refs.management_surface.grab_focus()
	else:
		view.get_window().call_deferred("grab_focus")
		GameWindowShell.focus_dock(view)
	var previous: Control = view.modal_previous_focus.get_ref() if view.modal_previous_focus != null else null
	view.modal_previous_focus = null
	if is_instance_valid(previous) and previous.is_visible_in_tree() and previous.focus_mode != Control.FOCUS_NONE:
		if not previous is BaseButton or not previous.disabled:
			previous.grab_focus()


static func accept_modal(view: Control) -> void:
	var form: Control = view.refs.modal_body.get_parent().get_node_or_null("WelcomeAccount")
	if form != null:
		if view.refs.modal_ok.disabled:
			return
		if not form.can_enter():
			view.quit_requested.emit()
			return
		form.confirmed = true
	var callback: Callable = view.modal_action
	close_modal(view)
	if callback.is_valid():
		callback.call()


static func show_menu(view: Control) -> void:
	var open_settings := func():
		view._navigate("settings")
	show_modal(view, GameText.interface("game_modal_controller.show_menu"), CopyCatalog.HELP["settings_hint"], GameText.interface("game_modal_controller.show_menu_2"), open_settings, true)
	UI.set_copy(view.refs.modal_cancel, GameText.interface("game_modal_controller.show_menu.view_refs_modal_cancel_text"))


static func show_offline(view: Control) -> void:
	show_modal(view, GameText.interface("game_modal_controller.show_offline"), "", GameText.interface("game_modal_controller.show_offline_2"), Callable(), false, true)


static func confirm_reset(view: Control) -> void:
	show_modal(
		view,
		GameText.interface("game_modal_controller.confirm_reset"),
		CopyCatalog.HELP["reset_confirm"],
		GameText.interface("game_modal_controller.confirm_reset_2"),
		func(): view.new_game_requested.emit(),
		true
	)


static func prompt_export_save(view: Control) -> void:
	if bool(view.presentation.get("economy", {}).get("test_mode", false)):
		view.show_message(CopyCatalog.HELP["export_blocked_test"])
		return
	if DisplayServer.get_name() == "headless":
		return
	var dt := Time.get_datetime_dict_from_system()
	var default_name := "expedition_backup_%04d%02d%02d_%02d%02d.json" % [
		int(dt.year), int(dt.month), int(dt.day), int(dt.hour), int(dt.minute)]
	DisplayServer.file_dialog_show(
		GameText.interface("game_modal_controller.prompt_export_save"),
		ProjectSettings.globalize_path("user://"),
		default_name,
		false,
		DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
		PackedStringArray([GameText.interface("game_modal_controller.prompt_export_save_2")]),
		func(status: bool, selected_paths: PackedStringArray, _filter_index: int):
			if status and not selected_paths.is_empty():
				var dest := String(selected_paths[0])
				if not dest.to_lower().ends_with(".json"):
					dest += ".json"
				view.export_save_requested.emit(dest))


static func prompt_import_save(view: Control) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.file_dialog_show(
		GameText.interface("game_modal_controller.prompt_import_save"),
		ProjectSettings.globalize_path("user://"),
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray([GameText.interface("game_modal_controller.prompt_export_save_2")]),
		func(status: bool, selected_paths: PackedStringArray, _filter_index: int):
			if status and not selected_paths.is_empty():
				var src := String(selected_paths[0])
				show_modal(
					view,
					GameText.interface("game_modal_controller.prompt_import_save_2"),
					CopyCatalog.HELP["import_confirm_fmt"] % src.get_file(),
					GameText.interface("game_modal_controller.prompt_import_save_3"),
					func(): view.import_save_requested.emit(src),
					true))


static func confirm_restore(view: Control) -> void:
	if not view.restore_available:
		show_modal(view, GameText.interface("game_modal_controller.confirm_restore"), CopyCatalog.HELP["no_backup_modal"])
		return
	show_modal(
		view,
		GameText.interface("game_modal_controller.confirm_restore_2"),
		CopyCatalog.HELP["restore_confirm"],
		GameText.interface("game_modal_controller.confirm_restore_3"),
		func(): view.restore_requested.emit(),
		true
	)


static func dismiss_notice(toast: Label) -> void:
	if not toast.visible: return
	if Motion.global_motion_enabled() <= 0.0:
		toast.hide()
		return
	var fade := Motion.restart_tween(toast, &"dismiss")
	fade.tween_property(toast, "modulate:a", 0.0, 0.24)
	fade.tween_callback(toast.hide)


static func present_toast_notice(view: Control, value: String, level: StringName = &"info") -> void:
	view.events.append(value)
	if view.events.size() > 40:
		view.events.pop_front()
	if view.expedition != null and view.expedition.battle_layer != null and is_instance_valid(view.expedition.battle_layer.battle_notice):
		view.expedition.battle_layer.battle_notice.hide()
	var refs: Dictionary = view.refs
	if not (refs.has("toast") and is_instance_valid(refs.toast)):
		return
	var trimmed := value.strip_edges()
	var in_combat: bool = view.active_page == "expedition" and view.expedition != null and view.expedition.battle_running
	var is_critical: bool = level == NotificationService.LEVEL_CRITICAL or trimmed.contains(GameText.interface("game_view.notice.save_fail_keyword"))
	var suppress: bool = trimmed.is_empty() or bool(view._is_idle_onboarding_notice(trimmed)) or (in_combat and not is_critical)
	if view.management_window != null and view.management_window.visible and not suppress:
		Motion.kill_tween(refs.toast, &"dismiss")
		refs.toast.modulate.a = 1.0
		refs.toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		refs.toast.offset_left = -280.0
		refs.toast.offset_right = 280.0
		var bottom := minf(-102.0 if view.active_page == "expedition" and not in_combat else -22.0, refs.management_surface.offset_bottom - 16.0)
		refs.toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
		refs.toast.offset_top = bottom - (58.0 if trimmed.contains("\n") else 38.0)
		refs.toast.offset_bottom = bottom
		UI.set_copy(refs.toast, trimmed)
		refs.toast.show()
		refs.toast.get_node("MessageTimer").start()
	else:
		refs.toast.hide()
