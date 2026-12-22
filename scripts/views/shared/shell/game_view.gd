extends Control
@export var defer_secondary_pages := false
const SecondaryPages = preload("res://scripts/views/shared/shell/secondary_pages.gd")
const PagePresenter = preload("res://scripts/views/shared/shell/game_page_presenter.gd")
const GameViewSeasonalSlips = preload("res://scripts/views/shared/shell/game_view_seasonal_slips.gd")
const GameViewPreferences = preload("res://scripts/views/shared/shell/game_view_preferences.gd")
const Motion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
## View: display snapshots and emit user intentions; no gameplay or disk access.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const WindowMode = preload("res://scripts/views/shared/shell/window_mode.gd")
const CharacterLibrary = preload("res://scripts/views/shared/characters/character_library.gd")
const CharacterBrowser = preload("res://scripts/views/shared/characters/character_browser.gd")
var seasonal_notice := GameViewSeasonalSlips.new()
const Glossary = preload("res://scripts/contracts/glossary.gd")
const AlmanacContract = preload("res://scripts/contracts/almanac_contract.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
static var PAGE_NAMES: Dictionary = Glossary.PAGE_NAMES
const SCALE_OPTIONS := WindowMode.SCALE_OPTIONS
signal action_requested(action: String, id: String)
signal online_requested(action: String, args: Dictionary)
signal online_updated(data: Dictionary)
signal race_frame(snapshot: Dictionary)
signal class_member_requested(id: String)
var character_sheet_open := false
signal save_requested
signal new_game_requested
signal restore_requested
signal quit_requested
signal preferences_changed(values: Dictionary)
## 经济测试开关（测试阶段专用）：开 = 资源补满 + 收支记账。
signal economy_test_requested(enabled: bool)
## 清理"测试补给被写进存档"留下的库存（旧版本会写盘，那些档需要洗一次）。
signal economy_repair_requested
signal export_save_requested(path: String)
signal import_save_requested(path: String)
var services: AppServices
var _owns_services := false
var surface_effects: Node
var motion_feedback: Node
const AudioItemEffects := preload("res://scripts/contracts/item_effects.gd")

const CampMusic := preload("res://scripts/views/shared/audio/camp_music.gd")
var music: CampMusic
var ui_audio: Node
var _resource_values := {}
var presentation: Dictionary = {}
var interaction_refresh: Node
var facility_transition := preload("res://scripts/views/shared/rendering/facility_transition.gd").new()
var facility_warmup := preload("res://scripts/views/shared/rendering/facility_warmup.gd").new()
var _domain_rev: Dictionary = {}
var _camp_clock_text := "12:00"
var camp_progress := {"fraction": 0.0, "remaining": 0.0}
var window_mode := WindowMode.new()
var floating_status: PanelContainer
var dragging_camp_time := false
var camp_dock: Control
var expedition: VBoxContainer
var pages := {}
var nav := {}
var bookmark_buttons := {}
var refs := {}
var roster_cards := {}
var character_library := CharacterLibrary.new(true)
var visual_members: Dictionary = {}
var selected_visual: String:
	get: return pages.roster.selected_visual
	set(value): pages.roster.selected_visual = value
var events: Array[String] = []
var active_page := "expedition"
var _page_trail: Array[String] = []
var management_window: Window
var dialog_window: Window
var seasonal_showcase_window: Window
var selected_hero: String:
	get: return pages.roster.selected_hero
	set(value): pages.roster.selected_hero = value
var roster_filter: int:
	get: return pages.roster.roster_filter
	set(value): pages.roster.roster_filter = value
var _roster_drawer_pinned := false
var roster_team: int:
	get: return pages.roster.roster_team
	set(value): pages.roster.roster_team = value
var modal: Control
var modal_action: Callable
var modal_previous_focus: WeakRef
var offline_reward := {}
var save_status := GameText.interface("game_view.save_status")
var save_failed := false
var seasonal_slip_mgmt: Control
var seasonal_slip_dock: Control
var _seasonal_slip_primed := false
var _last_slip_day := -1
var _last_slip_occ := ""
var _last_slip_term := ""
var _last_slip_spell := ""
var _seen_phenom_slips: Dictionary = {}
## 组员的每个页面都是 .tscn 写死的，我们这条线多出来的面板一律运行时挂上去，
## 免得每次合并都要在场景文件里三方对撞（见 _build_extras）。
var reset_button: Button
var restore_button: Button
var restore_hint: Label
## 经济测试的三个控件：开关、账单摘要、打开日志目录。
var economy_button: Button
var economy_open_button: Button
var economy_repair_button: Button
var economy_summary: Label
var achievement_page: VBoxContainer
const CodexPage = preload("res://scripts/views/codex/codex_page.gd")
var codex_page: Control
var codex_entry: Button
var restore_available := false
var backup_info := {}
var fps_cap := 60
var master_volume := 100
var _last_nonzero_volume := 100
var _last_nonzero_bgm := 100
var start_compact_enabled := false
var villager_bubbles_enabled := true
var _last_chime_ms := 0
var ui_sfx_enabled := true
var _dragging_volume := false
var _dragging_bgm := false
var climate_chronicle := AlmanacContract.normalize_chronicle({})
var codex_favorites := {}
## 工坊的"材料栏"：合并到场景化界面时丢掉了，这里用兼容层补回来（见 _build_forge_materials）。
## 秘银也列在里面——它是货币不是材料线，只在顶栏出现的话玩家不知道去哪攒。
var forge_materials: Container
## 大厅面板：还没入队的那批人（名字/职业/天赋都是本局掷的）。
var lobby_rows: VBoxContainer
var lobby_header: Button
## 居所详情里的天赋块（见 _build_talent_block）。只读：天赋随人固定，没有刷新入口。
var talent_block: VBoxContainer:
	get: return pages.roster.talent_block
var talent_rows: BoxContainer:
	get: return pages.roster.talent_rows
var talent_attempt: Label:
	get: return pages.roster.talent_attempt
var talent_talisman_btn: Button:
	get: return pages.roster.talent_talisman_btn

const SHELL_DOMAINS := ["common", "calendar", "clock", "roster", "neighbors", "achievements", "economy", "hub"]
const FloatingReminders = preload("res://scripts/contracts/floating_reminders.gd")
const CampNpcOverlays = preload("res://scripts/views/camp/neighbors/camp_npc_overlays.gd")
var npc_overlays: CampNpcOverlays
var _project_domains := Callable()
var _settlement_pending := false
var _visual_catalog: Array = []

func bind_snapshot_source(source: Callable) -> void:
	_project_domains = source

func refresh_battle_settlement() -> bool:
	return PagePresenter.refresh_battle_settlement(self)

func refresh_model_projection() -> void:
	PagePresenter.refresh_shell(self)

func render(snapshot: Dictionary) -> void:
	render_model_snapshot(snapshot.duplicate(true), {})

## The controller hands off the already detached model snapshot.
func render_model_snapshot(snapshot: Dictionary, domain_rev: Dictionary) -> void:
	_settlement_pending = false
	_domain_rev = domain_rev
	presentation = snapshot
	if _visual_catalog != presentation.catalog:
		_visual_catalog = presentation.catalog.duplicate(true)
		visual_members.clear()
		for hero in presentation.catalog:
			var visual_id := str(hero.get("visual_id", ""))
			if visual_id.begins_with("Humans/") and character_library.entries.has(visual_id):
				visual_members[visual_id] = str(hero.id)
		character_library.prewarm_party_from_snapshot(presentation)
	if selected_visual.is_empty():
		# Prefer the first owned hero instead of an unimplemented catalog placeholder.
		for hero in presentation.catalog:
			var mid := str(hero.id)
			var vid := str(hero.get("visual_id", ""))
			if visual_members.has(vid) and bool(presentation.members.get(mid, {}).get("owned", false)):
				selected_visual = vid
				selected_hero = mid
				break
		if selected_visual.is_empty():
			for vid in visual_members:
				var mid := str(visual_members[vid])
				if bool(presentation.members.get(mid, {}).get("owned", false)):
					selected_visual = str(vid)
					selected_hero = mid
					break
		if selected_visual.is_empty():
			selected_visual = str(character_library.roles("Humans")[0].id)
	if not presentation.members.has(selected_hero):
		selected_hero = str(presentation.catalog[0].id) if not presentation.catalog.is_empty() else ""
	_refresh(true)

func update_progress(progress: Dictionary) -> void:
	PagePresenter.update_progress(self, progress)

func _sync_dock_progress() -> void:
	if camp_dock == null:
		return
	camp_dock.set_camp_progress(float(camp_progress.get("fraction", 0.0)))

func _ready() -> void:
	_bind_scene()
	interaction_refresh = preload("res://scripts/views/shared/shell/interaction_refresh.gd").new()
	management_window.add_child(interaction_refresh)
	management_window.set_meta(HoverPlacement.SURFACE, refs.management_surface)
	get_tree().node_added.connect(_on_tooltip_node_added)
	_build_extras()
	surface_effects = preload("res://scripts/views/shared/rendering/ui_surface_effects.gd").new()
	add_child(surface_effects)
	surface_effects.configure(self)
	ui_audio = preload("res://scripts/views/shared/audio/ui_audio.gd").new()
	ui_audio.name = "UIAudio"
	add_child(ui_audio)
	expedition.battle_layer.battle_view.warm_sounds.connect(ui_audio.warm_battle_cues.bind(_services().workers))
	music = CampMusic.new()
	music.battle_mix_probe = ui_audio.battle_mix_busy
	music.name = "CampMusic"
	add_child(music)
	for window in [get_window(), management_window, dialog_window]:
		window.visibility_changed.connect(_sync_audio_context)
	motion_feedback = Motion.new()
	motion_feedback.name = "InterfaceMotion"
	add_child(motion_feedback)
	pages.camp.lobby_audio = ui_audio
	pages.camp.lobby_motion = motion_feedback
	motion_feedback.audio = ui_audio
	motion_feedback.configure(self, func(): return management_window.visible or dialog_window.visible)
	if pages.has("settings") and pages.settings.has_method("bind_feedback"):
		pages.settings.bind_feedback(ui_audio, motion_feedback)
	if refs.has("roster_browser") and is_instance_valid(refs.roster_browser):
		refs.roster_browser.character_presented.connect(func(): motion_feedback.reveal(refs.roster_browser.portrait_view))
	window_mode.layout_changed.connect(_adapt_layout)
	window_mode.configure(get_window(), management_window, dialog_window, seasonal_showcase_window)
	window_mode.menu_action_requested.connect(handle_desktop_action)
	window_mode.preferences_changed.connect(_save_settings)
	pages.roster.bind_presentation(refs.roster_browser.cards, visual_members, character_library, ui_audio)
	pages.roster.action_requested.connect(action_requested.emit)
	_register_core_services()
	facility_warmup.attach(self)
	if ui_audio != null and ui_audio.has_method("warm_common_cues_async"):
		ui_audio.warm_common_cues_async(_services().workers)
	if not defer_secondary_pages:
		for key in SecondaryPages.SCENES:
			_services().pages.mount_page(key)
	_refresh()
	_return_to_camp()

func _services() -> AppServices:
	if services != null:
		return services
	services = AppServices.of(self)
	if services == null:
		services = AppServices.new()
		_owns_services = true
		AppServices.install(self, services)
	return services

func bind_services(app_services: AppServices) -> void:
	if app_services == null:
		return
	if _owns_services and services != app_services:
		services.dispose()
		_owns_services = false
	if AppServices.of(self) != app_services:
		AppServices.install(self, app_services)
	services = app_services
	_register_core_services()
	_sync_camp_page_environment()

func _on_tooltip_node_added(node: Node) -> void:
	HoverPlacement.on_node_added(node, self)

func _exit_tree() -> void:
	facility_transition.cancel()
	facility_warmup.close()
	character_library.poll_prewarm(true)
	if _owns_services:
		services.dispose()
		AppServices.uninstall(self)
		services = null
		_owns_services = false

func _register_core_services() -> void:
	var svc := _services()
	InputActions.ensure_registered()
	svc.notifications.bind_presenters(Callable(self, "_present_toast_notice"), Callable(self, "_present_seasonal_slip"))
	var camp_amb: Node = camp_dock.ambient_audio if is_instance_valid(camp_dock) and "ambient_audio" in camp_dock else null
	var exp_amb: Node = expedition.ambient_audio if is_instance_valid(expedition) and "ambient_audio" in expedition else null
	var thunder: Node = camp_dock.thunder if is_instance_valid(camp_dock) and "thunder" in camp_dock else null
	svc.audio.bind_backends(ui_audio, camp_amb, exp_amb, thunder)
	svc.pages.clear()
	if is_instance_valid(camp_dock):
		svc.pages.register("camp_dock", camp_dock, {"is_page": false})
	for nav_key in ["roster", "forge", "camp", "achievements", "pvp"]:
		if nav.has(nav_key) and is_instance_valid(nav[nav_key]):
			svc.pages.register("nav_" + nav_key, nav[nav_key], {"is_page": false})
	if is_instance_valid(surface_effects):
		svc.pages.register("surface_effects", surface_effects, {"is_page": false, "motion_method": &"set_enabled"})
	if is_instance_valid(motion_feedback):
		svc.pages.register("motion_feedback", motion_feedback, {"is_page": false, "motion_method": &"set_enabled"})
	if pages.has("camp"):
		svc.pages.register("camp", pages.camp, {"audio_domain": AudioService.DOMAIN_CAMP})
	for key in SecondaryPages.SCENES:
		var config := {"audio_domain": SecondaryPages.AUDIO_DOMAINS.get(key, &"")}
		svc.pages.register_factory(key, SecondaryPages.mount.bind(self, key), config)
		if pages.has(key):
			svc.pages.register(key, pages[key], config)
	pages.camp.shop_factory = svc.pages.mount_page.bind("shop")
	if pages.has("roster"):
		svc.pages.register("roster", pages.roster, {"audio_domain": AudioService.DOMAIN_RESIDENCE, "extra_motion_method": &"set_npc_motion_enabled"})
	if pages.has("settings"):
		svc.pages.register("settings", pages.settings)
	svc.pages.register_factory("achievements", _build_achievement_panel, {"audio_domain": AudioService.DOMAIN_ACHIEVEMENT})
	if is_instance_valid(achievement_page):
		svc.pages.register("achievements", achievement_page, {"audio_domain": AudioService.DOMAIN_ACHIEVEMENT})
	svc.pages.register_factory("codex", _build_codex_panel, {"audio_domain": AudioService.DOMAIN_CODEX})
	if is_instance_valid(codex_page):
		svc.pages.register("codex", codex_page, {"audio_domain": AudioService.DOMAIN_CODEX})
	if is_instance_valid(expedition):
		svc.pages.register("expedition", expedition)
	if is_instance_valid(floating_status):
		svc.pages.register("floating_status", floating_status, {"is_page": false, "motion_method": &"set_motion_enabled"})
	if is_instance_valid(seasonal_slip_mgmt):
		svc.pages.register("seasonal_slip_mgmt", seasonal_slip_mgmt, {"is_page": false})
	if is_instance_valid(npc_overlays):
		svc.pages.register("npc_overlays", npc_overlays, {"is_page": false, "motion_method": &"set_motion_enabled"})
	if refs.has("offline_receipt") and is_instance_valid(refs.offline_receipt):
		svc.pages.register("offline_receipt", refs.offline_receipt, {"is_page": false})
	if refs.has("roster_browser") and is_instance_valid(refs.roster_browser):
		svc.pages.register("roster_browser", refs.roster_browser, {"is_page": false})
	_register_back_handlers(svc.input)


func _register_back_handlers(router: InputRouter) -> void:
	router.clear()
	router.register_back_handler(&"modal", InputRouter.PRIORITY_MODAL, func() -> bool:
		if modal != null and modal.visible:
			_close_modal()
			return true
		return false)
	router.register_back_handler(&"npc_overlays", InputRouter.PRIORITY_OVERLAY + 50, func() -> bool:
		if modal != null and modal.visible or management_window == null or not management_window.visible:
			return false
		return npc_overlays != null and npc_overlays.is_visible_in_tree() and npc_overlays.handle_escape())
	router.register_back_handler(&"camp_ribbons", InputRouter.PRIORITY_OVERLAY, func() -> bool:
		return not management_window.visible and is_instance_valid(camp_dock) and camp_dock.is_visible_in_tree() and camp_dock.close_ribbons(), false, true)
	router.register_back_handler(&"battle_card_or_deployment", InputRouter.PRIORITY_OVERLAY, func() -> bool:
		return management_window.visible and active_page == "expedition" and expedition.battle_layer.handle_keyboard_back(), false, true)
	router.register_back_handler(&"expedition_formation", InputRouter.PRIORITY_OVERLAY, func() -> bool:
		if not management_window.visible:
			return false
		if _services().pages.dispatch_active_back(active_page, false):
			return true
		if expedition != null and expedition.formation != null and expedition.formation.is_visible_in_tree():
			expedition.close_formation()
			expedition.team_button.grab_focus()
			return true
		return false)
	router.register_back_handler(&"active_page_escape", InputRouter.PRIORITY_PAGE, func() -> bool:
		if not management_window.visible:
			return false
		if active_page == "expedition":
			return false
		if _services().pages.dispatch_escape(active_page):
			if active_page == "camp" and pages.has("camp") and String(pages.camp.active_drawer) != "shop":
				management_window.title = Glossary.window_title("camp")
			return true
		if active_page == "roster":
			if refs.roster_browser.has_method("is_drawer_open") and refs.roster_browser.is_drawer_open():
				_roster_drawer_pinned = false
				refs.roster_browser.set_drawer_open(false, true)
				_services().bus.emit_audio(AudioService.DOMAIN_RESIDENCE, "drawer_close")
				return true
		return false)
	router.register_back_handler(&"shop_return_to_camp", InputRouter.PRIORITY_PAGE_FALLBACK, func() -> bool:
		if management_window.visible and active_page == "shop" and pages.has("shop"):
			if pages.has("camp") and pages.camp.has_method("open_drawer"):
				pages.camp.open_drawer("")
			_navigate("camp")
			return true
		return false)
	router.register_back_handler(&"linked_page", InputRouter.PRIORITY_PAGE_FALLBACK, func() -> bool:
		if not management_window.visible or _page_trail.is_empty():
			return false
		facility_transition.link(self, _page_trail.pop_back(), "resume", false)
		return true)
	router.register_back_handler(&"window_close", InputRouter.PRIORITY_WINDOW, func() -> bool:
		if management_window.visible:
			_return_to_camp()
			return true
		return false, true)
	router.register_back_handler(&"dock_menu", InputRouter.PRIORITY_DOCK, func() -> bool:
		_show_menu()
		return true, true)

func _bind_scene() -> void:
	refs = Bindings.collect(self, "game_ref")
	pages = Bindings.collect(self, "game_page")
	camp_dock = $CampDock
	PagePresenter.bind_camp_signals(self)
	if pages.has("roster") and pages.roster.has_signal("npc_interact_requested"):
		pages.roster.npc_interact_requested.connect(_dispatch_npc_interact)
	if pages.has("roster") and pages.roster.has_signal("npc_codex_requested"):
		pages.roster.npc_codex_requested.connect(func(npc_id: String):
			open_codex_entry("neighbors", npc_id))
	if pages.has("roster") and pages.roster.has_signal("npc_veranda_requested"):
		pages.roster.npc_veranda_requested.connect(_open_neighbor_from_dock)
	if pages.has("roster") and pages.roster.hall_stage != null:
		pages.roster.hall_stage.character_clicked.connect(_on_hall_character_clicked)
		pages.roster.visual_shortcut_requested.connect(func(id: String): _select_visual(id, true))
		pages.roster.hall_stage.empty_clicked.connect(_on_hall_empty_clicked)
		pages.roster.hall_stage.floor_changed.connect(func(_idx: int, _total: int):
			if pages.roster.hall_stage.last_floor_change_manual and active_page == "roster" and refs.has("roster_browser") and refs.roster_browser.has_method("is_drawer_open") and refs.roster_browser.is_drawer_open():
				_roster_drawer_pinned = false
				refs.roster_browser.set_drawer_open(false, true))
	if refs.has("roster_browser"):
		refs.roster_browser.drawer_closed.connect(func():
			_roster_drawer_pinned = false
			if ui_audio != null:
				ui_audio.play_residence("drawer_close"))
	GameViewSeasonalSlips.mount_seasonal_slips(self)
	if refs.has("camp_backdrop") and pages.camp.has_method("bind_backdrop"):
		pages.camp.bind_backdrop(refs.camp_backdrop)
	if refs.has("close_window") and pages.camp.has_method("bind_window_chrome"):
		pages.camp.bind_window_chrome(refs.close_window)
	if pages.camp.has_method("set_character_library"):
		pages.camp.set_character_library(character_library)
	floating_status = $FloatingStatus
	management_window = $ManagementWindow
	dialog_window = $ConfirmationWindow
	modal = $ConfirmationWindow/ConfirmationDialog
	expedition = pages.expedition.get_node("ExpeditionPreparation")
	nav = camp_dock.nav
	refs.restore_dock.pressed.connect(_set_concealed.bind(false))
	floating_status.drag_requested.connect(func(): window_mode.drag(get_window()))
	floating_status.expand_requested.connect(_set_compact.bind(false))
	if floating_status.has_signal("hide_requested"):
		floating_status.hide_requested.connect(_set_concealed.bind(true))
	if floating_status.has_signal("camp_requested"):
		floating_status.camp_requested.connect(facility_transition.request.bind(self, "camp"))
	if floating_status.has_signal("almanac_requested"):
		floating_status.almanac_requested.connect(facility_transition.request.bind(self, "almanac"))
	if floating_status.has_signal("storehouse_requested"):
		floating_status.storehouse_requested.connect(_open_storehouse_from_dock)
	floating_status.expedition_requested.connect(facility_transition.request.bind(self, "expedition"))
	floating_status.settings_requested.connect(facility_transition.request.bind(self, "settings"))
	floating_status.quit_requested.connect(_request_quit)
	if floating_status.has_signal("page_requested"):
		floating_status.page_requested.connect(func(key: String) -> void: facility_transition.request(self, key))
	if floating_status.has_signal("team_requested"):
		floating_status.team_requested.connect(_open_expedition_team_from_dock)
	if floating_status.has_signal("reminder_requested"):
		floating_status.reminder_requested.connect(_open_floating_reminder)
	if floating_status.has_signal("sound_requested"):
		floating_status.sound_requested.connect(_play_floating_sound)
	management_window.visibility_changed.connect(_sync_portrait_playback)
	management_window.close_requested.connect(_close_management)
	refs.management_surface.input_received.connect(_handle_input)
	if refs.has("window_drag_strip"):
		refs.window_drag_strip.gui_input.connect(_drag_management_window)
	if refs.has("close_window"):
		refs.close_window.pressed.connect(_close_management)
	refs.management.gui_input.connect(_drag_management_window)
	var battle_hud: Control = expedition.battle_layer.hud
	battle_hud.mouse_default_cursor_shape = Control.CURSOR_MOVE
	battle_hud.gui_input.connect(_drag_management_window)
	refs.toast.get_node("MessageTimer").timeout.connect(func():
		expedition.battle_layer.battle_notice.hide())
	# Borderless handmade-washi semantic Toast slip (replaces legacy 1px bordered box!)
	refs.toast.add_theme_stylebox_override("normal", UI.floating_slip(18.0, 16.0, 7.0))
	UI.set_ink(refs.toast, UI.INK)
	refs.toast.draw.connect(func():
		var ts: Vector2 = refs.toast.size
		if ts.x > 16.0 and ts.y > 8.0:
			var msg := String(refs.toast.text)
			var accent: Color = UI.SEAL
			if Array(GameText.interface("game_view.toast.positive_keywords").split(",")).any(func(k: String) -> bool: return not k.is_empty() and msg.contains(k)):
				accent = UI.GREEN
			elif Array(GameText.interface("game_view.toast.warn_keywords").split(",")).any(func(k: String) -> bool: return not k.is_empty() and msg.contains(k)):
				accent = UI.GOLD
			refs.toast.draw_rect(Rect2(2.0, 0.0, ts.x - 4.0, 1.0), Color(1.0, 0.99, 0.96, 0.92))
			refs.toast.draw_rect(Rect2(0.0, 3.0, 3.0, ts.y - 6.0), accent))
	refs.home.pressed.connect(GameWindowShell.press_return.bind(self))
	GameWindowShell.sync_return(self)
	refs.camp_shortcut.pressed.connect(facility_transition.request.bind(self, "camp"))
	facility_transition.bind_navigation(self)
	if camp_dock.has_signal("storehouse_requested"):
		camp_dock.storehouse_requested.connect(_open_storehouse_from_dock)
	PagePresenter.bind_dock_signals(self)
	camp_dock.expedition_team_requested.connect(_open_expedition_team_from_dock)
	if camp_dock.has_signal("npc_clicked"):
		camp_dock.npc_clicked.connect(_open_neighbor_from_dock)
	if camp_dock.has_signal("npc_quick_greet_requested"):
		camp_dock.npc_quick_greet_requested.connect(_quick_greet_neighbor_from_dock)
	if camp_dock.has_signal("dock_snap_requested"):
		camp_dock.dock_snap_requested.connect(_snap_dock_to_bottom)
	if camp_dock.has_signal("weather_prayer_changed"):
		camp_dock.weather_prayer_changed.connect(func(_mode: String, _target_day: int):
			if ui_audio != null and ui_audio.has_method("play_almanac"):
				ui_audio.play_almanac("ink_brush")
			_save_settings()
			if pages.has("almanac") and is_instance_valid(pages.almanac) and not camp_dock.conditions.is_empty():
				_display_conditions(camp_dock.conditions))
	if camp_dock.has_signal("occasion_changed"):
		camp_dock.occasion_changed.connect(func(_fest: String, _ev: String):
			_sync_audio_context()
			if window_mode.compact and not presentation.is_empty():
				_update_floating())
	if camp_dock.has_signal("scenery_audio_requested"):
		camp_dock.scenery_audio_requested.connect(func(kind: String):
			if is_instance_valid(ui_audio) and ui_sfx_enabled and not window_mode.concealed:
				ui_audio.play_camp(kind))
	_make_dock_drag_handle(refs.dock_drag)
	camp_dock.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not event.double_click and event.position.y < camp_dock.TOP and (modal == null or not modal.visible):
			if not camp_dock.is_resource_strip_point(event.position):
				window_mode.arm_drag())
	expedition.team_status_changed.connect(camp_dock.set_expedition_team_status)
	preload("res://scripts/views/camp/dock/camp_dock_chrome.gd").bind_idle(camp_dock, expedition, self)
	expedition.team_status_changed.connect(_on_expedition_team_status_celebration)
	expedition.region_changed.connect(_sync_audio_context)
	pages.camp.room_changed.connect(_sync_audio_context)
	expedition.settlement_state_changed.connect(func(_waiting: bool):
		GameWindowShell.sync_expedition_entry(self)
		_sync_audio_context())
	refs.compact_dock.pressed.connect(_set_compact.bind(true))
	refs.hide_dock.pressed.connect(_set_concealed.bind(true))
	# 真隐藏之后窗口不在了，恢复入口只剩系统托盘 —— 托盘点一下就回到营地。
	window_mode.restore_requested.connect(_set_concealed.bind(false))
	refs.save.pressed.connect(_emit_save)
	refs.quit.pressed.connect(_request_quit)
	expedition.party_slot_requested.connect(func(id, slot):
		action_requested.emit("party_slot", "%s@%d@%d" % [id, slot, expedition.selected_team]))
	expedition.party_remove_requested.connect(func(id):
		var team := int(expedition.selected_team)
		action_requested.emit("party", id if team == 0 else "%s@%d" % [id, team]))
	if expedition.has_signal("party_assign_requested"):
		expedition.party_assign_requested.connect(func(hid: String, dst_team: int, dst_slot: int):
			action_requested.emit("party_assign", "%s@%d@%d" % [hid, dst_team, dst_slot]))
	if expedition.has_signal("party_swap_teams_requested"):
		expedition.party_swap_teams_requested.connect(func():
			action_requested.emit("party_swap_teams", ""))
	expedition.sound_requested.connect(_play_expedition_audio)
	expedition.battle_layer.positioned_sound_requested.connect(_play_expedition_audio)
	expedition.battle_layer.visibility_changed.connect(_sync_expedition_frame)
	# 战斗结算仍可跳转到完整的旅团整备页。
	expedition.team_selection_requested.connect(func(): facility_transition.scene(_open_party_management.bind(expedition.selected_team), self, "roster"))
	expedition.party_member_requested.connect(func(id): facility_transition.scene(_open_party_management.bind(expedition.selected_team, id), self, "roster"))
	expedition.codex_monster_requested.connect(func(visual_id: String): open_codex_entry("monsters", visual_id))
	if expedition.has_signal("forge_oil_requested"):
		expedition.forge_oil_requested.connect(func(oil_id: String, team_idx: int):
			action_requested.emit("forge_apply_oil", "%s@%d" % [oil_id, team_idx]))
	if expedition.has_signal("forge_workshop_requested"):
		expedition.forge_workshop_requested.connect(func(station_key: String):
			_open_forge_station(station_key))
	if expedition.has_signal("bag_item_use_requested"):
		expedition.bag_item_use_requested.connect(func(item_id: String):
			action_requested.emit("bag_use", item_id))
	if expedition.has_signal("bag_curio_requested"):
		expedition.bag_curio_requested.connect(_open_bag_item)
	if expedition.has_signal("shop_requested"):
		expedition.shop_requested.connect(func(tab: String):
			_navigate("camp", "", true)
			if pages.has("camp") and pages.camp.has_method("open_shop_station"):
				pages.camp.open_shop_station(tab, true))
	refs.filter.item_selected.connect(_filter_roster)
	refs.search.text_changed.connect(func(_text): _refresh_roster(); _keep_selection_visible())
	refs.upgrade.pressed.connect(_upgrade_selected)
	refs.forge.pressed.connect(_forge_selected)
	refs.camp_upgrade.pressed.connect(_perform.bind("camp"))
	refs.ui_scale.item_selected.connect(func(index): window_mode.set_scale(SCALE_OPTIONS[index]); _save_settings())
	refs.reset_windows.pressed.connect(window_mode.reset_layout)
	refs.pinned.toggled.connect(func(enabled): window_mode.set_pinned(management_window, enabled); _save_settings())
	refs.motion.toggled.connect(func(_enabled): _sync_portrait_playback(); _save_settings())
	dialog_window.close_requested.connect(_close_modal)
	modal.input_received.connect(_handle_input)
	if modal.has_signal("drag_requested"):
		modal.drag_requested.connect(func(): window_mode.drag(dialog_window))
	if modal.has_signal("close_requested"):
		modal.close_requested.connect(_close_modal)
	refs.modal_cancel.pressed.connect(_close_modal)
	refs.modal_ok.pressed.connect(_accept_modal)
	for blocker in [refs.dock_blocker, refs.management_blocker]:
		blocker.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed:
				dialog_window.call_deferred("grab_focus"))
	_connect_scene_actions(self)
	refs.roster_browser.character_selected.connect(_select_visual)
	refs.roster_browser.selection_requested.connect(_select_visual)
	refs.roster_browser.reset_requested.connect(func():
		refs.search.text = ""
		_refresh_roster()
		_keep_selection_visible())
	if refs.roster_browser.has_signal("camp_expand_requested"):
		refs.roster_browser.camp_expand_requested.connect(func():
			_navigate("camp", "", true)
			if pages.camp.has_method("open_drawer"):
				pages.camp.open_drawer("expansion"))
	if refs.roster_browser.has_signal("forge_workshop_requested"):
		refs.roster_browser.forge_workshop_requested.connect(func(member_id: String):
			_open_forge_station("inscriptions", member_id))
	roster_cards = refs.roster_browser.cards
	for role in character_library.roles("Humans"):
		var id := str(role.id)
		refs.roster_browser.add_character(character_library, id)

func _connect_scene_actions(node: Node) -> void:
	if node.has_meta("game_action"):
		var action: Dictionary = node.get_meta("game_action")
		node.pressed.connect(Callable(self, action.method).bindv(action.get("arguments", [])))
	for child in node.get_children():
		_connect_scene_actions(child)


func _build_extras() -> void:
	lobby_rows = pages.camp.visitors
	lobby_header = pages.camp.swap
	forge_materials = pages.camp.materials
	_bind_settings_controls()
	codex_entry = nav.codex


func _inspect_lobby_candidate(id: String) -> void:
	if class_member_requested.has_connections() and active_page == "camp":
		class_member_requested.emit(id)
		return
	# Inspect the exact slot offered here, including its current talents.
	refs.search.text = ""
	_filter_roster(0)
	_navigate("roster")
	_select_hero(id)
	refs.roster_browser.journal_tabs.current_tab = 0


func _bind_settings_controls() -> void:
	pages.settings.account.action.connect(online_requested.emit)
	online_updated.connect(pages.settings.account.present_account)
	var slider: HSlider = refs.camp_time
	slider.drag_started.connect(func():
		dragging_camp_time = true
		camp_dock.preview_clock(int(slider.value)))
	slider.value_changed.connect(_preview_camp_time)
	slider.drag_ended.connect(func(_changed): _finish_camp_time_drag())
	slider.visibility_changed.connect(func():
		if not slider.is_visible_in_tree(): _finish_camp_time_drag())
	management_window.focus_exited.connect(_finish_camp_time_drag)
	camp_dock.clock_updated.connect(_display_camp_time)
	camp_dock.environment_changed.connect(_display_conditions)
	pages.settings.date_chosen.connect(func(date):
		camp_dock.set_calendar_date(date)
		_save_settings())
	pages.settings.climate_chosen.connect(_set_climate)
	refs.thunder.toggled.connect(func(enabled: bool):
		camp_dock.set_thunder_enabled(enabled)
		_save_settings())
	if refs.has("precipitation"):
		refs.precipitation.toggled.connect(func(enabled: bool):
			camp_dock.set_precipitation_enabled(enabled)
			_save_settings())
	if refs.has("seasonal_particles"):
		refs.seasonal_particles.toggled.connect(func(enabled: bool):
			camp_dock.set_seasonal_particles_enabled(enabled)
			_save_settings())
	if refs.has("festival_decor"):
		refs.festival_decor.toggled.connect(func(enabled: bool):
			camp_dock.set_festival_decor_enabled(enabled)
			if pages.has("camp") and pages.camp.has_method("set_festival_decor_enabled"):
				pages.camp.set_festival_decor_enabled(enabled)
			_save_settings())
	if pages.settings.has_signal("daylight_mode_chosen"):
		pages.settings.daylight_mode_chosen.connect(func(mode: String):
			camp_dock.set_daylight_mode(mode)
			pages.settings.show_daylight_mode(camp_dock.daylight_mode)
			_save_settings())
	if refs.has("villager_bubbles"):
		refs.villager_bubbles.toggled.connect(func(enabled: bool):
			villager_bubbles_enabled = enabled
			camp_dock.set_villager_bubbles_enabled(enabled)
			_save_settings())
	if refs.has("start_compact"):
		refs.start_compact.toggled.connect(func(enabled: bool):
			start_compact_enabled = enabled
			_save_settings())
	if refs.has("ambient_audio"):
		refs.ambient_audio.toggled.connect(func(enabled: bool):
			_apply_ambient_audio(enabled)
			_save_settings())
	pages.settings.temperature_previewed.connect(func(degrees: int):
		camp_dock.calendar.overrides.temperature = degrees
		camp_dock.refresh_environment())
	pages.settings.atmosphere_chosen.connect(func(channel: String, value: Variant):
		if value == null:
			camp_dock.calendar.overrides.erase(channel)
		else:
			camp_dock.calendar.overrides[channel] = value
		camp_dock.refresh_environment()
		_save_settings())
	pages.settings.developer_changed.connect(func(enabled):
		if not enabled:
			camp_dock.calendar.origin = 0
			camp_dock.calendar.overrides.clear()
			camp_dock.calendar.festival_override = ""
			camp_dock.calendar.event_override = ""
			_set_climate(-1, -1)
		else:
			_save_settings())
	if pages.settings.has_signal("occasion_chosen"):
		pages.settings.occasion_chosen.connect(func(fest_id: String, ev_id: String):
			camp_dock.set_occasion_override(fest_id, ev_id)
			_save_settings())
	pages.settings.climate_reset_requested.connect(_reset_climate_auto)
	seasonal_notice.bind_dock(self)
	pages.settings.confirm_aptitude_reroll.toggled.connect(func(_enabled: bool) -> void: _save_settings())
	pages.settings.defaults_reset_requested.connect(_reset_default_preferences)
	pages.settings.fps_chosen.connect(func(target_fps: int):
		fps_cap = 30 if target_fps <= 30 else 60
		pages.settings.show_fps(fps_cap)
		_apply_fps_cap()
		_save_settings())
	if refs.has("dock_pinned"):
		refs.dock_pinned.toggled.connect(func(enabled: bool):
			window_mode.set_dock_pinned(enabled)
			_save_settings())
	refs.battle_audio.toggled.connect(func(on: bool):
		_services().audio.set_bus_muted(AudioService.BUS_SFX, not on)
		_save_settings())
	if refs.has("bgm_mute"):
		refs.bgm_mute.pressed.connect(_toggle_bgm_mute)
	var music_slider: HSlider = refs.bgm_volume
	music_slider.drag_started.connect(func(): _dragging_bgm = true)
	music_slider.value_changed.connect(func(level: float):
		var bgm := clampi(roundi(level), 0, 100)
		if bgm > 0:
			_last_nonzero_bgm = bgm
		_services().audio.set_bus_volume(AudioService.BUS_BGM, bgm)
		pages.settings.show_bgm_volume(bgm)
		_sync_audio_context()
		if not _dragging_bgm: _save_settings())
	music_slider.drag_ended.connect(func(changed: bool):
		_dragging_bgm = false
		if changed: _save_settings())
	if refs.has("volume_mute"):
		refs.volume_mute.pressed.connect(_toggle_master_mute)
	if refs.has("master_volume"):
		var vol_slider: HSlider = refs.master_volume
		vol_slider.drag_started.connect(func(): _dragging_volume = true)
		vol_slider.value_changed.connect(func(val: float):
			master_volume = clampi(roundi(val), 0, 100)
			if master_volume > 0:
				_last_nonzero_volume = master_volume
			_apply_master_volume()
			pages.settings.show_volume(master_volume)
			if not _dragging_volume:
				_save_settings()
				_play_volume_chime())
		vol_slider.drag_ended.connect(func(changed: bool):
			_dragging_volume = false
			if changed:
				_save_settings()
				_play_volume_chime())
	if refs.has("ui_sfx"):
		refs.ui_sfx.toggled.connect(func(enabled: bool):
			ui_sfx_enabled = enabled
			_services().audio.set_ui_sfx_enabled(enabled)
			if enabled and ui_audio != null and ui_audio.has_method("play_settings"):
				ui_audio.play_settings("bolt_on")
			_save_settings())
	_services().pages.register("settings", pages.settings)
	camp_dock.refresh_environment()
	pages.settings.show_volume(master_volume)
	pages.settings.show_fps(fps_cap)
	reset_button=refs.reset_progress
	restore_button=refs.restore_progress
	restore_hint=refs.restore_hint
	economy_button=refs.economy_toggle
	economy_open_button=refs.economy_log
	economy_repair_button=refs.economy_repair
	economy_summary=refs.economy_summary


func _set_climate(season: int, weather: int) -> void:
	camp_dock.calendar.season_override = season
	camp_dock.calendar.weather_override = weather
	camp_dock.refresh_environment()
	_save_settings()


func _reset_climate_auto() -> void:
	camp_dock.calendar.overrides.clear()
	camp_dock.calendar.festival_override = ""
	camp_dock.calendar.event_override = ""
	_set_climate(-1, -1)
	show_message(GameText.interface("game_view.reset_climate_auto"))


func _apply_fps_cap() -> void:
	if is_instance_valid(motion_feedback):
		motion_feedback.set_fps_cap(fps_cap)
		motion_feedback.set_background_silent(window_mode != null and window_mode.concealed)


func _apply_ambient_audio(value: bool) -> void:
	_services().audio.set_ambient_enabled(value)
	camp_dock.set_ambient_audio_enabled(value)
	expedition.set_ambient_audio_enabled(value)

var _team_won_flags: Array[bool] = [false, false]

func _on_expedition_team_status_celebration(team: int, snapshot: Dictionary) -> void:
	if team < 0 or team >= _team_won_flags.size():
		return
	var won := bool(snapshot.get("settlement", {}).get("won", false))
	if won and not _team_won_flags[team]:
		_team_won_flags[team] = true
		PagePresenter.on_expedition_victory(self, team, snapshot)
	elif not won:
		_team_won_flags[team] = false

func play_action_success(action: String, payload: String) -> void:
	var cue := ""
	match action:
		"camp_festival_ritual":
			var occ_id: String = payload if not payload.is_empty() else (String(camp_dock.active_festival_id) if not String(camp_dock.active_festival_id).is_empty() else String(camp_dock.active_event_id))
			cue = ui_audio.ritual_cue_for(occ_id) if is_instance_valid(ui_audio) and ui_audio.has_method("ritual_cue_for") else "ritual_bells"
			if is_instance_valid(camp_dock) and camp_dock.has_method("trigger_festival_celebration"):
				camp_dock.trigger_festival_celebration(occ_id)
			if pages.has("camp") and is_instance_valid(pages.camp) and pages.camp.has_method("trigger_festival_celebration"):
				pages.camp.trigger_festival_celebration(occ_id)
			if is_instance_valid(music) and music.has_method("duck_for_cue"):
				music.duck_for_cue(-4.0, 0.55)
			if is_instance_valid(camp_dock.ambient_audio):
				camp_dock.ambient_audio.add_room_activity()
		"camp", "expand", "camp_upgrade":
			cue = "festival_kagura_bell"
			if is_instance_valid(camp_dock) and camp_dock.has_method("trigger_milestone_celebration"):
				camp_dock.trigger_milestone_celebration("upgrade")
			if pages.has("camp") and is_instance_valid(pages.camp) and pages.camp.has_method("trigger_festival_celebration"):
				pages.camp.trigger_festival_celebration("new_year")
			if is_instance_valid(camp_dock.ambient_audio):
				camp_dock.ambient_audio.add_room_activity()
		"recruit":
			if is_instance_valid(camp_dock.ambient_audio):
				camp_dock.ambient_audio.add_room_activity()
		"forge_smelt": cue = "furnace_bellows"
		"npc_interact":
			var verb := payload.get_slice("@", 1)
			if verb in ["tea_party", "marry", "festival"] and is_instance_valid(camp_dock.ambient_audio):
				camp_dock.ambient_audio.add_room_activity()
			if verb == "festival":
				cue = "festival_kagura_bell"
	if (action.begins_with("forge_") or action.begins_with("shop_")) and is_instance_valid(camp_dock.ambient_audio):
		camp_dock.ambient_audio.add_room_activity()
	if action.begins_with("shop_buy_") or action == "camp_caravan_buy":
		cue = "purchase_receipt"
	elif action.begins_with("shop_sell_"):
		cue = "sale_receipt"
	elif action == "forge_apply_oil" and active_page in ["bag", "expedition"]:
		cue = "oil_apply"
	elif action == "bag_use":
		var item := GameCatalogView.bag_item_def(payload.get_slice("@", 0))
		var effect := AudioItemEffects.spec(String(item.get("use_kind", "")))
		match effect.get("handler", ""):
			"weather": cue = "incense_chime"
			"wood", "materials", "gift", "recruit": cue = "item_unwrap"
			"charge": cue = "oil_apply" if item.get("use_kind") == "temper_forge" else "item_uncork"
			_: cue = "item_uncork"
	if not cue.is_empty() and is_instance_valid(ui_audio):
		ui_audio.play(cue, -16.0)


func _play_expedition_audio(kind: String, volume: float, side := 0) -> void:
	if not is_instance_valid(ui_audio):
		return
	if kind == "wave_drum" and is_instance_valid(music) and music.owns_wave_downbeat():
		return
	if not ui_audio.play_expedition(kind, volume, side):
		return
	if not is_instance_valid(music) or AudioServer.is_bus_mute(0):
		return
	var sfx_bus := AudioService.resolve_bus(AudioService.BUS_SFX)
	if AudioServer.is_bus_mute(AudioServer.get_bus_index(sfx_bus)):
		return
	match kind:
		"battle_start", "boss_windup": music.duck_for_cue(-3.0, 0.22)
		"ally_down": music.duck_for_cue(-2.5, 0.22)
		"boss_down": music.duck_for_cue(-4.5, 0.36)
		"victory_stamp", "mutual_stamp", "timeout_drum", "wipe_drum", "defeat_drum":
			music.duck_for_cue(-6.0, 0.46)


func _sync_audio_context() -> void:
	if not is_inside_tree() or not is_instance_valid(music) or not music.is_node_ready():
		return
	var dock_window := get_window()
	var management_open := management_window.visible and management_window.mode != Window.MODE_MINIMIZED
	var dialog_open := dialog_window.visible and dialog_window.mode != Window.MODE_MINIMIZED
	var full_camp_visible := not window_mode.compact and not window_mode.concealed and dock_window.visible and dock_window.mode != Window.MODE_MINIMIZED
	var compact_visible := window_mode.compact and not window_mode.concealed and dock_window.visible and dock_window.mode != Window.MODE_MINIMIZED
	var visible_window := full_camp_visible or management_open or dialog_open
	var audio := _services().audio
	# The headless backend has no native window, but still exposes user bus settings to tests.
	var headless := DisplayServer.get_name() == "headless"
	var concealed_silent := window_mode.concealed if headless else not (visible_window or compact_visible)
	var compact_only := window_mode.compact and not window_mode.concealed and not management_open and not dialog_open
	audio.set_window_silent(concealed_silent)
	audio.set_compact_quiet(compact_only)
	if is_instance_valid(motion_feedback) and motion_feedback.has_method("set_concealed"):
		motion_feedback.set_concealed(concealed_silent)
	if is_instance_valid(expedition):
		expedition.set_audio_window_visible(not concealed_silent and not compact_only and (management_open or headless))
	var battle := (management_open or headless) and _services().pages.has_audible_battle(active_page)
	var audible := visible_window and master_volume > 0 and audio.get_bus_volume(AudioService.BUS_BGM) > 0
	var location := active_page if management_open or headless else "dock"
	if location == "camp" and not pages.camp.active_drawer.is_empty():
		location = pages.camp.active_drawer
	elif location == "expedition":
		location = expedition.music_region()
	if is_instance_valid(camp_dock.ambient_audio):
		var space := location if not location.begins_with("region_") and active_page != "expedition" else ""
		if not management_open and not headless:
			space = "dock"
		camp_dock.ambient_audio.set_space(space, visible_window and master_volume > 0)
		if space == "forge" and pages.has("forge") and "active_station" in pages.forge:
			camp_dock.ambient_audio.set_forge_station(String(pages.forge.active_station))
		var indoor_space: bool = management_open and not space.is_empty() and space not in ["dock", "camp", "pvp"]
		audio.set_indoor_muffle(indoor_space, 1350.0 if space in ["codex", "almanac", "settings", "store"] else 1650.0)
		audio.set_room_reverb(space in ["achievements", "shrine", "forge", "roster"], 0.11 if space in ["achievements", "shrine"] else 0.08)
	var route_moving := Callable(expedition, &"is_music_route_moving") if location.begins_with("region_") and not battle else Callable()
	var battle_cue: Dictionary = _services().pages.active_music_context(active_page) if (management_open or headless) else {}
	var active_occ := ""
	var weather_mood := "clear"
	if is_instance_valid(camp_dock):
		active_occ = camp_dock.active_festival_id if not camp_dock.active_festival_id.is_empty() else camp_dock.active_event_id
		var w_idx := int(camp_dock.conditions.get("weather", 0))
		var p_ids: Array = camp_dock.phenomena.get("active_ids", [])
		if w_idx in [28, 29, 30, 31] or p_ids.has("aurora") or p_ids.has("blood_moon") or p_ids.has("double_rainbow") or p_ids.has("meteors"):
			weather_mood = "celestial"
		elif w_idx in [5, 7, 8, 9, 10, 11, 20, 22, 26, 32]:
			weather_mood = "storm"
		elif w_idx in [4, 6, 14, 16, 17, 24]:
			weather_mood = "snow_still"
		elif w_idx in [2, 3, 12, 13, 15, 23, 25]:
			weather_mood = "gentle_wet"
	music.set_context(audible, camp_dock.daylight.x >= 0.5, battle, refs.motion.button_pressed,
		location, route_moving, battle and expedition.is_viewed_battle_paused(), battle_cue, active_occ, weather_mood)

func _show_audio_channels() -> void:
	var audio := _services().audio
	var bgm := audio.get_bus_volume(AudioService.BUS_BGM)
	if bgm > 0:
		_last_nonzero_bgm = bgm
	refs.bgm_volume.set_value_no_signal(bgm)
	pages.settings.show_bgm_volume(bgm)
	refs.battle_audio.set_pressed_no_signal(not audio.is_bus_muted(AudioService.BUS_SFX))
	pages.settings.sync_switches()
	_sync_audio_context()

func _apply_master_volume() -> void:
	_services().audio.set_bus_volume(AudioService.BUS_MASTER, master_volume)
	if is_instance_valid(camp_dock) and camp_dock.has_method("set_master_muted"):
		camp_dock.set_master_muted(master_volume <= 0)
	PagePresenter.sync_audio_ribbon_state(self)
	_sync_audio_context()


func _play_volume_chime() -> void:
	if master_volume <= 0 or ui_audio == null or not ui_audio.has_method("play_preview"):
		return
	var now := Time.get_ticks_msec()
	if now - _last_chime_ms < 180:
		return
	_last_chime_ms = now
	ui_audio.play_preview()


func _toggle_master_mute() -> void:
	if master_volume > 0:
		_last_nonzero_volume = master_volume
		master_volume = 0
	else:
		master_volume = clampi(_last_nonzero_volume, 10, 100)
	if refs.has("master_volume"):
		refs.master_volume.set_value_no_signal(float(master_volume))
	_apply_master_volume()
	pages.settings.show_volume(master_volume)
	_save_settings()
	if master_volume > 0:
		_play_volume_chime()


func _toggle_bgm_mute() -> void:
	var audio := _services().audio
	var cur := audio.get_bus_volume(AudioService.BUS_BGM)
	var next_vol := 0 if cur > 0 else clampi(_last_nonzero_bgm, 10, 100)
	if cur > 0:
		_last_nonzero_bgm = cur
	audio.set_bus_volume(AudioService.BUS_BGM, next_vol)
	if refs.has("bgm_volume"):
		refs.bgm_volume.set_value_no_signal(float(next_vol))
	pages.settings.show_bgm_volume(next_vol)
	_sync_audio_context()
	_save_settings()
	if next_vol > 0:
		_play_volume_chime()


func _reset_default_preferences() -> void:
	fps_cap = 60
	master_volume = 100
	_last_nonzero_volume = 100
	_last_nonzero_bgm = 100
	ui_sfx_enabled = true
	if refs.has("ui_scale"):
		refs.ui_scale.select(0)
	if refs.has("dock_pinned"):
		refs.dock_pinned.set_pressed_no_signal(true)
	refs.pinned.set_pressed_no_signal(false)
	refs.motion.set_pressed_no_signal(false)
	if refs.has("master_volume"):
		refs.master_volume.set_value_no_signal(100.0)
	if refs.has("ui_sfx"):
		refs.ui_sfx.set_pressed_no_signal(true)
	if refs.has("ambient_audio"):
		refs.ambient_audio.set_pressed_no_signal(true)
	refs.thunder.set_pressed_no_signal(true)
	for weather_ref in ["precipitation", "seasonal_particles", "festival_decor", "villager_bubbles"]:
		if refs.has(weather_ref):
			refs[weather_ref].set_pressed_no_signal(true)
	start_compact_enabled = false
	pages.settings.confirm_aptitude_reroll.set_pressed_no_signal(true)
	pages.settings.seasonal_mode.select(0)
	villager_bubbles_enabled = true
	if refs.has("start_compact"):
		refs.start_compact.set_pressed_no_signal(false)
	camp_dock.set_daylight_mode("cycle")
	pages.settings.show_daylight_mode("cycle")
	camp_dock.set_villager_bubbles_enabled(true)
	camp_dock.set_thunder_enabled(true)
	camp_dock.set_precipitation_enabled(true)
	camp_dock.set_seasonal_particles_enabled(true)
	camp_dock.set_festival_decor_enabled(true)
	if pages.has("camp") and pages.camp.has_method("set_festival_decor_enabled"):
		pages.camp.set_festival_decor_enabled(true)
	pages.settings.sync_switches()
	pages.settings.show_volume(100)
	pages.settings.show_fps(60)
	window_mode.set_scale(0.0)
	window_mode.set_dock_pinned(true)
	window_mode.set_pinned(management_window, false)
	camp_dock.set_thunder_enabled(true)
	_apply_ambient_audio(true)
	_services().audio.apply_preferences({})
	_show_audio_channels()
	_apply_master_volume()
	_apply_fps_cap()
	_sync_portrait_playback()
	pages.settings.sync_display_preview(1.0, false, false, true)
	window_mode.reset_layout()
	_save_settings()
	if ui_audio != null and ui_audio.has_method("play_settings"):
		ui_audio.play_settings("chime")
	show_message(CopyCatalog.HELP["default_prefs_restored"])

func _record_climate_chronicle() -> void:
	if camp_dock == null or camp_dock.conditions.is_empty():
		return
	var ph_list: Array = climate_chronicle.get("phenomena", [])
	var term_list: Array = climate_chronicle.get("terms", [])
	var occ_list: Array = climate_chronicle.get("occasions", [])
	var spell_list: Array = climate_chronicle.get("spells", [])
	var active_ids: Array = camp_dock.phenomena.get("active_ids", [])
	for pid in active_ids:
		var s_pid := String(pid)
		if not s_pid.is_empty() and not ph_list.has(s_pid):
			ph_list.append(s_pid)
	var term_name := String(camp_dock.conditions.get("solar_term_name", ""))
	if not term_name.is_empty() and not term_list.has(term_name):
		term_list.append(term_name)
	var occ_id := String(camp_dock.conditions.get("occasion_id", ""))
	if not occ_id.is_empty() and not occ_list.has(occ_id):
		occ_list.append(occ_id)
	var spell_id := String(camp_dock.conditions.get("spell_id", ""))
	if not spell_id.is_empty() and not spell_list.has(spell_id):
		spell_list.append(spell_id)
	climate_chronicle["phenomena"] = ph_list
	climate_chronicle["terms"] = term_list
	climate_chronicle["occasions"] = occ_list
	climate_chronicle["spells"] = spell_list


func _sync_camp_page_environment(event: StringName = &"", minute := -1) -> void:
	GameViewSeasonalSlips.check_seasonal_arrival_slips(self)
	_record_climate_chronicle()
	var env := PageContract.make_environment(camp_dock, presentation)
	if not env.is_empty():
		var page_env := PageContract.make_page_environment(camp_dock, _camp_clock_text, climate_chronicle, event, minute)
		_services().pages.broadcast_environment(env, page_env)
	if event != &"" and management_window.visible:
		_services().pages.present_environment(active_page, presentation)



func show_seasonal_slip(title: String, subtitle: String, stamp_tex: Texture2D, accent := Color("9c3e2e"), duration := 5.5, context: Dictionary = {}) -> void:
	_services().notifications.post_slip(title, subtitle, stamp_tex, accent, duration, "", 0, context)


func _present_seasonal_slip(title: String, subtitle: String, stamp_tex: Texture2D, accent := Color("9c3e2e"), duration := 5.5, context: Dictionary = {}) -> void:
	GameViewSeasonalSlips.present_seasonal_slip(self, title, subtitle, stamp_tex, accent, duration, context)


func _live_showcase_scene_state() -> Dictionary:
	return GameViewSeasonalSlips.live_showcase_scene_state(self)


func _build_showcase_scene_state(day_num: int, s_idx: int, w_idx: int, minute: float, fest_id := "", ev_id := "", term_decor := "", boost_phenom := "") -> Dictionary:
	return GameViewSeasonalSlips.build_showcase_scene_state(self, day_num, s_idx, w_idx, minute, fest_id, ev_id, term_decor, boost_phenom)


func _replay_codex_almanac_showcase(entry: Dictionary) -> void:
	GameViewSeasonalSlips.replay_codex_almanac_showcase(self, entry)


func _display_conditions(_state: Dictionary) -> void:
	_sync_camp_page_environment(&"conditions")


func _dispatch_npc_interact(npc_id: String, verb: String) -> void:
	if npc_overlays != null and npc_overlays.handle_verb(npc_id, verb, presentation):
		return
	if verb.begins_with("bag_gift:"):
		var gid := verb.substr(9)
		if not gid.is_empty():
			action_requested.emit("forage_gift_fish" if gid.begins_with("fish:") else "bag_use", "%s@%s" % [npc_id, gid.substr(5)] if gid.begins_with("fish:") else "%s@%s" % [gid, npc_id])
		return
	action_requested.emit("npc_interact", "%s@%s" % [npc_id, verb])


func _open_bag_item(item_id: String) -> void:
	if facility_transition.defer_link(self, "bag", _open_bag_item.bind(item_id)): return
	_navigate("bag", "", true)
	if pages.has("bag") and pages.bag.has_method("select_item_by_id") and not item_id.is_empty():
		pages.bag.select_item_by_id(item_id)


func show_bag_use_result(result: Dictionary) -> void:
	if bool(result.get("married_now", false)):
		_navigate("camp")
		show_npc_interaction_result(result)
		return
	if pages.has("bag") and pages.bag.has_method("show_action_reply"):
		var line := String(result.get("reaction_line", ""))
		if not line.is_empty():
			pages.bag.show_action_reply(String(result.get("npc_id", "")), line, String(result.get("relation", "")))


func _display_camp_time(minute: int) -> void:
	_sync_audio_context()
	_camp_clock_text = "%02d:%02d" % [minute / 60, minute % 60]
	_sync_camp_page_environment(&"clock", minute)


func _preview_camp_time(value: float) -> void:
	if not pages.settings.advanced_open:
		return
	camp_dock.preview_clock(int(value))
	# A track click can emit value_changed before drag_started. Keyboard edits
	# have no drag signals, so commit after the input event has finished.
	_commit_camp_time.call_deferred()

func _finish_camp_time_drag() -> void:
	dragging_camp_time = false
	_commit_camp_time()

func _commit_camp_time() -> void:
	if dragging_camp_time or camp_dock.preview_minute < 0:
		return
	camp_dock.resume_clock()
	_save_settings()

func _repair_economy() -> void:
	economy_repair_requested.emit()


func _toggle_economy_test() -> void:
	# 视图不持有模型：只发意图，改状态由控制器做，回读走快照。
	var current: Dictionary = presentation.get("economy", {})
	economy_test_requested.emit(not bool(current.get("test_mode", false)))


func _open_economy_log() -> void:
	if DisplayServer.get_name() == "headless":
		return
	OS.shell_open(ProjectSettings.globalize_path("user://"))


func _build_achievement_panel() -> Node:
	achievement_page = load("res://scripts/views/codex/achievement_page.gd").new()
	achievement_page.name = "AchievementPage"
	achievement_page.theme = refs.management.theme
	achievement_page.visible = false
	pages.settings.get_parent().add_child(achievement_page)
	pages["achievements"] = achievement_page
	achievement_page.claim_requested.connect(func(id: String):
		action_requested.emit("claim_achievement", id))
	if achievement_page.has_signal("npc_interact_requested"):
		achievement_page.npc_interact_requested.connect(_dispatch_npc_interact)
	if achievement_page.has_signal("npc_codex_requested"):
		achievement_page.npc_codex_requested.connect(func(npc_id: String):
			open_codex_entry("neighbors", npc_id))
	if achievement_page.has_signal("npc_veranda_requested"):
		achievement_page.npc_veranda_requested.connect(_open_neighbor_from_dock)
	return achievement_page

func _build_codex_panel() -> Node:
	codex_page = CodexPage.new()
	codex_page.name = "CodexPage"
	codex_page.theme = refs.management.theme
	codex_page.visible = false
	pages.settings.get_parent().add_child(codex_page)
	pages["codex"] = codex_page
	SecondaryPages.bind_codex(self, codex_page)
	return codex_page

func open_codex_entry(volume: String, visual_id: String) -> void:
	if facility_transition.defer_link(self, "codex", open_codex_entry.bind(volume, visual_id)): return
	if modal != null and modal.visible:
		return
	_navigate("codex", volume, true)
	if codex_page != null:
		codex_page.open_entry(volume, visual_id)

func open_codex_almanac(sub_filter := "") -> void:
	if facility_transition.defer_link(self, "codex", open_codex_almanac.bind(sub_filter)): return
	if modal != null and modal.visible:
		return
	_navigate("codex", "almanac", true)
	if codex_page != null:
		if codex_page.has_method("set_climate_chronicle"):
			codex_page.set_climate_chronicle(climate_chronicle)
		if codex_page.has_method("open_almanac_chronicle"):
			codex_page.open_almanac_chronicle(sub_filter)


func open_codex_items(item_id := "") -> void:
	if facility_transition.defer_link(self, "codex", open_codex_items.bind(item_id)): return
	if modal != null and modal.visible:
		return
	_navigate("codex", "items", true)
	if codex_page != null and codex_page.has_method("open_item_codex"):
		codex_page.open_item_codex(item_id)

func _emit_save() -> void:
	save_requested.emit()

func _close_management() -> void:
	_return_to_camp()


func _return_to_camp() -> void:
	if modal != null and modal.visible:
		dialog_window.grab_focus()
		return
	facility_transition.cancel()
	var was_open := management_window.visible
	_page_trail.clear()
	_roster_drawer_pinned = false
	if refs.has("roster_browser") and refs.roster_browser.has_method("set_drawer_open"):
		refs.roster_browser.set_drawer_open(false, false)
	if npc_overlays != null:
		npc_overlays.close_all(true)
	management_window.hide()
	_apply_fps_cap()
	for button in nav.values():
		button.set_pressed_no_signal(false)
	if camp_dock != null and camp_dock.has_method("set_active_page"):
		camp_dock.set_active_page("")
	if was_open and ui_audio != null:
		ui_audio.play("paper", -19.0)
	camp_dock.queue_redraw()
	_focus_dock()

func _drag_management_window(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		window_mode.drag(management_window)

func _make_dock_drag_handle(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.mouse_default_cursor_shape = Control.CURSOR_MOVE
	control.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			window_mode.arm_drag())

func _set_compact(enabled: bool) -> void:
	GameWindowShell.set_compact(self, enabled)

func _sync_dock_mode() -> void:
	GameWindowShell.sync_dock_mode(self)

func _set_concealed(enabled: bool) -> void:
	GameWindowShell.set_concealed(self, enabled)

func _sync_window_shape(panel_only := false) -> void:
	GameWindowShell.sync_window_shape(self, panel_only)

func _focus_dock() -> void:
	GameWindowShell.focus_dock(self)

func _update_floating() -> void:
	GameWindowShell.update_floating(self)

func _refresh_floating_reminders(snapshot: Dictionary = {}) -> void:
	if not floating_status.visible or presentation.is_empty():
		return
	floating_status.present_reminders(snapshot if not snapshot.is_empty() else PagePresenter.reminder_snapshot(self))

func _filter_roster(index: int) -> void:
	roster_filter = clampi(index, 0, 2)
	refs.filter.select(mini(roster_filter, 1))
	refs.search.text = ""
	_refresh_roster()
	_keep_selection_visible()

func _select_roster_team(team: int) -> void:
	roster_team = clampi(team, 0, GameCatalogView.EXPEDITION_TEAMS - 1)
	_refresh_roster()


func _open_party_management(team: int = 0, member_id: String = "") -> void:
	if facility_transition.locked(self, "roster") or modal.visible:return
	roster_team = team
	_filter_roster(1)
	_navigate("roster", "", true)
	var target := member_id
	if target.is_empty():
		var party: Array = presentation.get("party", [])
		if not party.is_empty():
			target = str(party[0])
	if not target.is_empty():
		_select_deployed(target)

## 编队条传下来的是**槽位号**（knight / cleric…），而旅团网格是"一个立绘一张卡"。
## 所以先翻译成立绘再选卡：直接拿槽位号去查 roster_cards 会拿到空值，
## 表现就是"点了没反应"（虚假按钮）。翻不到（这个人没接素材）就按槽位选，
## 至少右侧详情会切到他自己。
func _select_deployed(id: String) -> void:
	var visual := ""
	if roster_cards.has(id):
		visual = id
	else:
		for key in visual_members:
			if str(visual_members[key]) == id:
				visual = str(key)
				break
	if visual.is_empty() or not roster_cards.has(visual):
		_filter_roster(1)
		_select_hero(id)
		return
	_filter_roster(1)
	_select_visual(visual)
	refs.roster_scroll.ensure_control_visible(roster_cards[visual])

func _sync_expedition_frame() -> void:
	if active_page == "expedition":
		_apply_page_chrome("expedition", expedition.battle_running)

func _open_forge_station(station_key: String, focus_member := "", target_mat := "") -> void:
	if facility_transition.defer_link(self, "forge", _open_forge_station.bind(station_key, focus_member, target_mat)): return
	if modal.visible:
		return
	_navigate("forge", "", true)
	if pages.forge.has_method("open_station"):
		pages.forge.open_station(station_key, focus_member, target_mat)


func _toggle_navigate(key: String) -> void:
	GameWindowShell.toggle_navigate(self, key)

func _open_expedition_team_from_dock(team: int) -> void:
	if modal.visible or (team == 1 and facility_transition.locked(self, "team_b")): return
	if facility_transition.defer_link(self, "expedition", _open_expedition_team_from_dock.bind(team)): return
	expedition.view_team_from_camp(team)
	_navigate("expedition", "team", true)


func _open_floating_reminder(reminder_id: String) -> void:
	if modal != null and modal.visible:
		return
	match reminder_id:
		"defeated":
			_open_expedition_team_from_dock(floating_status.first_failed_team())
		"achievements":
			_navigate("achievements")
		"expansion":
			var entering := not management_window.visible or active_page != "camp"
			_navigate("camp")
			if pages.has("camp") and pages.camp.has_method("open_drawer"):
				pages.camp.open_drawer("expansion", entering)
		"neighbors":
			var entering := not management_window.visible or active_page != "camp"
			_navigate("camp")
			if pages.has("camp") and pages.camp.has_method("open_drawer"):
				pages.camp.open_drawer("neighbors", entering)
		"metals":
			_open_storehouse_from_dock()
		"caravan":
			_navigate("shop")
		"bag":
			_navigate("bag")
		"festival_ritual", _:
			PagePresenter.open_festival_ritual_from_dock(self)


func _play_floating_sound(kind: String) -> void:
	if not is_instance_valid(ui_audio) or not ui_sfx_enabled or window_mode.concealed:
		return
	match kind:
		"shoji_slide":
			ui_audio.play("shoji_slide", -20.0)
		"ema_hover":
			ui_audio.play("ema_hover", -23.0)
		"drawer_peek":
			ui_audio.play("page_flip", -25.0)
		"paper":
			ui_audio.play("paper", -21.0)
		_:
			ui_audio.play("wood", -21.0)

func _open_storehouse_from_dock() -> void:
	if facility_transition.locked(self, "camp") or modal.visible:
		return
	var already_in_store: bool = management_window.visible and active_page == "camp" and pages.has("camp") and (str(pages.camp.active_drawer) == "store" or str(pages.camp.get("_pending_room")) == "store")
	if already_in_store:
		_return_to_camp()
		return
	var entering_camp := not management_window.visible or active_page != "camp"
	_navigate("camp", "", true)
	if pages.has("camp") and pages.camp.has_method("open_drawer"):
		pages.camp.open_drawer("store", entering_camp)

func _open_forge_from_dock() -> void:
	if facility_transition.locked(self, "forge") or modal.visible:
		return
	var browser = refs.get("roster_browser")
	var already_in_forge: bool = management_window.visible and active_page == "roster" and is_instance_valid(browser) and browser.is_drawer_open() and browser.journal_tabs.current_tab == 1
	if already_in_forge:
		_return_to_camp()
		return
	# Ensure an owned member is selected before jumping into the Equipment ("装备") tab.
	var cur_mid := str(visual_members.get(selected_visual, ""))
	var cur_owned := bool(presentation.get("members", {}).get(cur_mid, {}).get("owned", false))
	if not cur_owned:
		for visual_id in roster_cards:
			var mid := str(visual_members.get(visual_id, ""))
			if not mid.is_empty() and bool(presentation.get("members", {}).get(mid, {}).get("owned", false)):
				selected_visual = str(visual_id)
				selected_hero = mid
				break
	_roster_drawer_pinned = true
	_navigate("roster")
	if pages.has("roster") and pages.roster.hall_stage != null:
		pages.roster.hall_stage.focus_visual(selected_visual, false)
	if is_instance_valid(browser):
		browser.set_drawer_open(true, false)
		if browser.has_method("set_growth_tab_silent"):
			browser.set_growth_tab_silent(1)
		elif browser.journal_tabs != null and browser.journal_tabs.get_tab_count() > 1 and not browser.journal_tabs.is_tab_disabled(1):
			browser.journal_tabs.current_tab = 1
	if is_instance_valid(camp_dock) and camp_dock.has_method("set_active_page"):
		camp_dock.set_active_page("forge")

func _snap_dock_to_bottom() -> void:
	if modal != null and modal.visible:
		return
	if not window_mode.dock_anchored:
		window_mode.snap_dock_to_bottom()
		if ui_audio != null:
			ui_audio.play("wood", -18.0)

func _quick_greet_neighbor_from_dock(npc_id: String) -> void:
	if npc_id.is_empty():
		return
	action_requested.emit("npc_interact", "%s@greet" % npc_id)


func _open_neighbor_from_dock(npc_id: String) -> void:
	if facility_transition.locked(self, "camp") or (modal != null and modal.visible):
		return
	var env: Dictionary = camp_dock.villagers.current_env_context() if is_instance_valid(camp_dock) and is_instance_valid(camp_dock.villagers) else {}
	if is_instance_valid(camp_dock) and is_instance_valid(camp_dock.villagers):
		var CampNpcs := preload("res://scripts/contracts/camp_npc_catalog_view.gd")
		var greet := CampNpcs.contextual_line(npc_id, env, "greet", 0)
		camp_dock.villagers.show_speech_bubble(npc_id, greet, false)
	if not management_window.visible or active_page != "camp":
		_navigate("camp", "", true)
	pages.camp.open_neighbor(npc_id)

func show_npc_interaction_result(result: Dictionary) -> void:
	if bool(result.get("married_now", false)) and npc_overlays != null:
		npc_overlays.present_wedding(String(result.get("npc_id", "")), presentation)
	var env: Dictionary = camp_dock.villagers.current_env_context() if is_instance_valid(camp_dock) and is_instance_valid(camp_dock.villagers) else {}
	if pages.has("camp") and pages.camp.neighbors_panel != null:
		pages.camp.apply_npc_feedback(result)
	if pages.has("forge") and pages.forge.has_method("show_npc_result"):
		pages.forge.show_npc_result(result)
	if pages.has("shop") and pages.shop.has_method("apply_npc_feedback"):
		pages.shop.apply_npc_feedback(result)
	if pages.has("roster") and pages.roster.has_method("apply_npc_feedback"):
		pages.roster.apply_npc_feedback(result)
	if pages.has("pvp") and pages.pvp.has_method("apply_npc_feedback"):
		pages.pvp.apply_npc_feedback(result)
	if achievement_page != null and achievement_page.has_method("apply_npc_feedback"):
		achievement_page.apply_npc_feedback(result)
	if is_instance_valid(camp_dock) and is_instance_valid(camp_dock.villagers):
		var verb := String(result.get("verb", "greet"))
		if verb == "tea_party":
			var guests: Array = result.get("guests", [])
			if not guests.is_empty():
				camp_dock.villagers.show_speech_bubble(String(guests[0]), GameText.interface("game_view.show_npc_interaction_result"), true)
			return
		var npc_id := String(result.get("npc_id", ""))
		var CampNpcs := preload("res://scripts/contracts/camp_npc_catalog_view.gd")
		var line := CampNpcs.feedback_line(result, env)
		camp_dock.villagers.show_speech_bubble(npc_id, line, verb in ["gift", "wish_gift", "favor", "moment"] or bool(result.get("leveled_up", false)) or bool(result.get("play_great", false)))

func _navigate(key: String, initial_volume := "", linked := false) -> void:
	if modal.visible or facility_transition.locked(self, key): return
	if key == "shop" and pages.has("camp") and pages.camp.has_method("open_drawer"):
		_navigate("camp", "", linked)
		pages.camp.open_drawer("shop", true)
		management_window.title = Glossary.window_title("shop")
		return
	if _services().pages.mount_page(key) == null:
		return
	facility_transition.opened(key)
	if key == "settings" and initial_volume == "account" and active_page == "pvp":
		# An explicit login link always returns to its room, even after visiting settings earlier.
		_page_trail.erase(key)
	if initial_volume != "resume":
		GameWindowShell.track_page(_page_trail, active_page, key, linked and management_window.visible)
	if key == "expedition" and initial_volume == "map":
		expedition.open_map()
	if key == "codex" and initial_volume not in ["", "resume"]:
		codex_page.prepare_initial_volume(initial_volume)
	if window_mode.concealed:
		_set_concealed(false)
	var prev_page := active_page
	var page_changed := active_page != key or not management_window.visible
	active_page = key
	if page_changed:
		if prev_page != key and npc_overlays != null:
			npc_overlays.close_all(true)
		_services().bus.emit_page_navigated(prev_page, key)
	management_window.title = GameText.interface("beginner_guide.dock.tasks") if key == "tasks" else Glossary.window_title(key)
	_apply_page_chrome(key, key == "expedition" and expedition.battle_running)
	window_mode.set_management_layout("map" if key == "expedition" else "panel")
	var dock_key := "camp" if key == "shop" else key
	for id in pages:
		if id == "shop" and pages.has("camp") and pages.camp.shop_panel == pages[id]:
			continue
		pages[id].visible = id == key
		if nav.has(id):
			nav[id].set_pressed_no_signal(id == dock_key)
	if camp_dock != null and camp_dock.has_method("set_active_page"):
		camp_dock.set_active_page(dock_key)
	if key != "roster":
		_roster_drawer_pinned = false
	if key == "roster" and page_changed and not _roster_drawer_pinned and refs.has("roster_browser") and refs.roster_browser.has_method("set_drawer_open"):
		refs.roster_browser.set_drawer_open(false, false)
	if _settlement_pending and _project_domains.is_valid():
		refresh_model_projection()
	else:
		_refresh()
	if not management_window.visible:
		_present_page(key)
	var registry := _services().pages
	registry.open_page(key, page_changed)
	_adapt_layout(true)
	window_mode.open_management(get_window(), management_window)
	if key == "settings" and initial_volume == "account":
		pages.settings.select_section(pages.settings.ACCOUNT_SECTION)
	_sync_audio_context()
	_apply_fps_cap()
	if page_changed:
		if not registry.play_page_open_sound(key) and ui_audio != null:
			ui_audio.play("paper", -17.0)
		if motion_feedback != null:
			motion_feedback.reveal(pages[key])
	refs.management_surface.grab_focus()
	registry.focus_page(key, page_changed)

func _on_hall_character_clicked(visual_id: String) -> void:
	if visual_id == selected_visual and refs.has("roster_browser") and refs.roster_browser.has_method("is_drawer_open") and refs.roster_browser.is_drawer_open():
		_roster_drawer_pinned = false
		refs.roster_browser.set_drawer_open(false, true)
		if ui_audio != null:
			ui_audio.play_residence("drawer_close")
		return
	if ui_audio != null:
		var was_open: bool = refs.has("roster_browser") and refs.roster_browser.has_method("is_drawer_open") and refs.roster_browser.is_drawer_open()
		ui_audio.play_residence("focus_tick" if was_open else "drawer_open")
	_select_visual(visual_id, true)


func _on_hall_empty_clicked() -> void:
	if refs.has("roster_browser") and refs.roster_browser.is_drawer_open():
		_roster_drawer_pinned = false
		refs.roster_browser.set_drawer_open(false, true)
		if ui_audio != null:
			ui_audio.play_residence("drawer_close")


func _select_hero(id: String, animate_drawer := false) -> void:
	for visual_id in visual_members:
		if visual_members[visual_id] == id:
			_select_visual(visual_id, animate_drawer)
			return
	selected_hero = id
	_show_residence_detail(animate_drawer)


func _select_visual(id: String, animate_drawer := false) -> void:
	selected_visual = id
	if visual_members.has(id):
		selected_hero = str(visual_members[id])
	_show_residence_detail(animate_drawer)


func _show_residence_detail(animate_drawer: bool) -> void:
	SecondaryPages._show_residence_detail(self, animate_drawer)


func _refresh(background := false) -> void:
	if presentation.is_empty() or not refs.has("gold"):
		return
	PagePresenter.refresh_status(self)
	if management_window.visible and (not background or not interaction_refresh.postpone(_present_current)):
		_present_page(active_page)
	_animate_resource_changes()

func _present_current() -> void:
	if management_window.visible:
		_present_page(active_page)


func _present_page(key: String) -> void:
	var registry := _services().pages
	var frame := presentation
	var revisions := _domain_rev
	if _project_domains.is_valid() and not _domain_rev.is_empty():
		var extra := registry.snapshot_domains(key).filter(func(domain: String) -> bool: return domain not in SHELL_DOMAINS or domain == "hub")
		if not extra.is_empty():
			var projection: Dictionary = _project_domains.call(extra)
			frame = presentation.merged(projection.snapshot, true)
			revisions = projection.revisions
	registry.present_page(key, frame, revisions, PagePresenter.page_context(self))


func _animate_resource_changes() -> void:
	var amounts: Dictionary = camp_dock.resource_amounts(presentation)
	for key in amounts:
		var amount := int(amounts[key])
		if motion_feedback != null and _resource_values.has(key) and _resource_values[key] != amount:
			if refs.has(key):
				motion_feedback.pulse(refs[key])
			if refs.has(key + "_icon"):
				motion_feedback.pulse(refs[key + "_icon"])
		_resource_values[key] = amount

func _refresh_roster() -> void:
	pages.roster.refresh_roster(presentation)


func _keep_selection_visible() -> void:
	pages.roster.keep_selection_visible()


func _forge_selected() -> void:
	if not visual_members.has(selected_visual):
		return
	if refs.has("roster_browser") and refs.roster_browser.portrait_view.stage.visible and refs.roster_browser.portrait_view.has_method("celebrate_action"):
		refs.roster_browser.portrait_view.celebrate_action()
	action_requested.emit("forge", str(visual_members[selected_visual]))

func _upgrade_selected() -> void:
	if not visual_members.has(selected_visual):
		return
	if refs.has("roster_browser") and refs.roster_browser.portrait_view.stage.visible and refs.roster_browser.portrait_view.has_method("celebrate_action"):
		refs.roster_browser.portrait_view.celebrate_action()
	_perform("upgrade" if presentation.members[selected_hero].owned else "recruit")

func _perform(action: String) -> void:
	action_requested.emit(action, selected_hero)

func _party_offer(id: String, team: int) -> Dictionary:
	var member: Dictionary = presentation.members.get(id, {})
	var offers: Array = member.get("party_offers", [])
	if team >= 0 and team < offers.size():
		return offers[team]
	return member.get("actions", {}).get("party", {}) if team == 0 else {}
func show_modal(title: String, body: String, accept := "", callback := Callable(), cancel := false, receipt := false) -> void:
	GameModalController.show_modal(self, title, body, accept, callback, cancel, receipt)

func _close_modal() -> void:
	GameModalController.close_modal(self)

func _accept_modal() -> void:
	GameModalController.accept_modal(self)

func _show_menu() -> void:
	GameModalController.show_menu(self)

func show_offline() -> void:
	GameModalController.show_offline(self)

func _confirm_new_game() -> void:
	GameModalController.confirm_reset(self)

func _confirm_reset() -> void:
	GameModalController.confirm_reset(self)

func _prompt_export_save() -> void:
	GameModalController.prompt_export_save(self)

func _prompt_import_save() -> void:
	GameModalController.prompt_import_save(self)

func _confirm_restore() -> void:
	GameModalController.confirm_restore(self)


func prepare_session_reset() -> void:
	_services().pages.reset_all_sessions()


func reset_session() -> void:
	offline_reward = {}
	_services().pages.finish_session_reset(presentation)
	events.clear()
	if active_page == "settings" and pages.settings.selected_section == pages.settings.ACCOUNT_SECTION:
		return
	_navigate("expedition")


func tick_display(delta: float) -> void:
	if _settlement_pending and _project_domains.is_valid() and (not management_window.visible or active_page != "expedition" or not expedition.battle_running):
		refresh_model_projection()
	character_library.poll_prewarm()
	facility_warmup.tick(self)
	window_mode.tick(delta)
	if camp_dock != null:
		camp_dock.advance_game_clock(delta)

static func _is_idle_onboarding_notice(text: String) -> bool:
	return Array(GameText.interface("game_view.notice.idle_prefixes").split("|")).any(func(p: String) -> bool: return not p.is_empty() and text.begins_with(p))

func show_message(value: String) -> void:
	_services().notifications.notify(value, &"", "", 0)


func _present_toast_notice(value: String, level: StringName = &"info") -> void:
	GameModalController.present_toast_notice(self, value, level)

func set_save_status(text: String, failed: bool) -> void:
	save_status = text
	save_failed = failed
	if management_window.visible and active_page == "settings":
		_present_page("settings")

func apply_preferences(values: Dictionary) -> void:
	GameViewPreferences.apply_preferences(self, values)

func _save_settings() -> void:
	var values := get_preferences()
	values["occasion_preview"] = [camp_dock.calendar.festival_override, camp_dock.calendar.event_override]
	preferences_changed.emit(values)

func _sync_portrait_playback() -> void:
	var enabled: bool = not refs.has("motion") or not refs.motion.button_pressed
	_services().pages.broadcast_motion(enabled)
	_sync_audio_context()

func get_preferences() -> Dictionary:
	return GameViewPreferences.get_preferences(self)

var _chrome_frames: Dictionary = {}
var _empty_chrome_box := StyleBoxEmpty.new()

func _apply_page_chrome(key: String, in_battle := false) -> void:
	GameWindowShell.apply_page_chrome(self, key, in_battle)

func _adapt_layout(panel_only := false) -> void:
	if not refs.has("roster_details"):
		return
	if not panel_only: camp_dock.arrange()
	call_deferred("_sync_window_shape", panel_only)
	# A page can briefly raise the panel's minimum during a layout switch.
	# Restore every edge after the visible page changes, including vertical bounds.
	refs.management.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not panel_only or active_page == "roster": refs.roster_browser.adapt_layout()

func _input(event: InputEvent) -> void:
	_handle_input(event, get_viewport())

func _handle_back_action(allow_close_window := true, from_keyboard := false) -> bool:
	return _services().input.dispatch_back(allow_close_window, from_keyboard)


func _handle_page_shortcuts(event: InputEventKey, viewport: Viewport) -> bool:
	return management_window.visible and not character_sheet_open and _services().pages.dispatch_shortcut(active_page, event, viewport)


func _handle_input(event: InputEvent, viewport: Viewport) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			window_mode.window_press(viewport)
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_XBUTTON1:
			if _handle_back_action(true):
				viewport.set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if modal.visible:
				_close_modal()
				viewport.set_input_as_handled()
				return
			if not management_window.visible or viewport.gui_get_focus_owner() is LineEdit:
				return
			# Let the board and squad editors handle camera drag and unit removal first.
			if active_page == "pvp" and pages.pvp.race != null and pages.pvp.race.owns_board_input(mb.position):
				return
			if active_page == "expedition":
				if expedition.battle_running or expedition.training_panel != null or expedition.dual_roster.is_visible_in_tree():
					return
				var click_pos: Vector2 = mb.position
				if expedition.party_panel != null and expedition.party_panel.is_visible_in_tree() and expedition.party_panel.get_global_rect().has_point(click_pos):
					return
				if expedition.formation.is_visible_in_tree() and expedition.formation.get_global_rect().has_point(click_pos):
					return
			if _handle_back_action(false):
				viewport.set_input_as_handled()
			return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var router := _services().input
	if router.match_action(event, InputActions.NAV_BACK):
		_handle_back_action(true, true)
		viewport.set_input_as_handled()
		return
	if modal.visible or router.is_text_input_focused(viewport):
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	var target := InputActions.matched_page(event)
	if not target.is_empty():
		facility_transition.link(self, target, "", false)
		viewport.set_input_as_handled()
		return
	if _handle_page_shortcuts(event, viewport):
		viewport.set_input_as_handled()
		return
	if not GameWindowShell.is_battle_settle_mute_conflict(self, event) and router.match_action(event, InputActions.TOGGLE_MUTE):
		_toggle_master_mute()
		viewport.set_input_as_handled()

func _request_quit() -> void:
	if modal != null and modal.visible: dialog_window.grab_focus(); return
	quit_requested.emit()

func _number(value: int) -> String: return CopyFormat.amount_short_exact(value)
func has_active_dialog() -> bool: return modal != null and modal.visible
func focus_dialog() -> void: dialog_window.grab_focus()

## Shared by native menus and the status indicator; use the normal save/dialog flow.
func handle_desktop_action(action: String) -> void:
	if has_active_dialog(): focus_dialog(); return
	match action:
		"show":
			_set_concealed(false); _set_compact(false); _return_to_camp()
			get_window().mode = Window.MODE_WINDOWED; get_window().grab_focus()
		"roster", "expedition", "settings", "achievements", "codex": _navigate(action)
		"save": save_requested.emit()
		"quit": _request_quit()
		"compact": _set_compact(not window_mode.compact)
		"hide": _set_concealed(true)
		"reset_windows": window_mode.reset_layout()
		"about":
			_set_concealed(false)
			var version := GameText.settings_ui("settings_page.update.development") if OS.has_feature("editor") else str(ProjectSettings.get_setting("application/config/version", "0.1"))
			show_modal(GameText.interface("game_view.handle_desktop_action"), GameText.interface("game_view.handle_desktop_action_2") % version)
