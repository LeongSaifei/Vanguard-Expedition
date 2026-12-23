extends VBoxContainer
## Preparation sends formation and departure requests to the gameplay modules.
const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const TrainingPanel = preload("res://scripts/views/expedition/training_panel.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const MapCanvas = preload("res://scripts/views/expedition/expedition_page_canvas.gd")
const FormationPresenter = preload("res://scripts/views/expedition/formation/expedition_formation_presenter.gd")
const Specs = preload("res://scripts/views/expedition/expedition_page_specs.gd")
const DepartureLoader = preload("res://scripts/views/expedition/formation/expedition_departure_loader.gd")
const Bindings=preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const BattleLayer=preload("res://scripts/views/expedition/battle/expedition_battle_layer.gd")
const HudSpecs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const TeamTabs=preload("res://scripts/views/expedition/formation/expedition_team_tabs.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Formation = preload("res://scripts/views/expedition/formation/expedition_formation.gd")
const DualRoster = preload("res://scripts/views/expedition/formation/expedition_dual_roster.gd")
const OilPopover = preload("res://scripts/views/expedition/formation/expedition_oil_popover.gd")
const SupplyPopover = preload("res://scripts/views/expedition/formation/expedition_supply_popover.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ItemIcons = preload("res://scripts/views/shared/icons/item_icons.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const MotionGuard := preload("res://scripts/views/shared/rendering/motion_guard.gd")
const ExpeditionAmbientAudio = preload("res://scripts/views/expedition/world/expedition_ambient_audio.gd")
const ArtifactBtn = preload("res://scripts/views/camp/neighbors/camp_tea_artifact_btn.gd")
const ExpArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const WALNUT_TEX = preload("res://assets/ui/textures/walnut_grain.png")
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
static var SLOT_ROLES := Specs.SLOT_ROLES
static var SLOT_NUMERALS := Specs.SLOT_NUMERALS

const DeploymentCard = preload("res://scripts/views/expedition/formation/expedition_formation_card.gd").DeploymentCard

# Map scenery uses layers 0–5, including the foreground canopy and leaves.
const MAP_OVERLAY_Z = Specs.MAP_OVERLAY_Z
const Library=preload("res://scripts/views/shared/characters/character_library.gd")
signal stage_selection_requested
signal certificates_requested
var watch_transition: Callable
var depart_transition: Callable
signal idle_requested(team_index: int, stage: String)
signal idle_changed(team_index: int, caption: String)
var second_team_blocked := Callable()
var idle_available := true
var idle_entries := [{}, {}]
signal training_requested(command: String, args: Dictionary)
var training_panel: TrainingPanel
var training_button: Button
signal team_selection_requested
signal party_member_requested(id: String)
signal party_remove_requested(id: String)
signal party_slot_requested(id: String, slot: int)
signal party_assign_requested(hero_id: String, target_team: int, target_slot: int)
signal party_swap_teams_requested
signal start_requested
signal expand_requested
signal stage_location_requested(id: String)
signal abort_requested
signal battle_pause_toggled
signal battle_speed_requested(speed: float)
signal deployment_move_requested(hero_id: String, cell: Vector2i)
signal deployment_bench_drop_requested(hero_id: String, cell: Vector2i)
signal deployment_bench_quick_requested(hero_id: String)
signal deployment_wave_requested(offset: int)
signal deployment_fixed_requested(hero_id: String)
signal deployment_recall_requested(hero_id: String)
signal deployment_reset_requested
signal deployment_confirm_requested
signal deployment_cancel_requested
signal battle_redeploy_requested
signal settle_action_requested(action: String)
signal region_changed
signal settlement_state_changed(waiting: bool)
signal team_status_changed(team: int, snapshot: Dictionary)
signal sound_requested(kind: String, volume_db: float)
signal codex_monster_requested(visual_id: String)
signal forge_oil_requested(oil_id: String, team: int)
signal forge_workshop_requested(station_key: String)
signal bag_item_use_requested(item_id: String)
signal bag_curio_requested(curio_id: String)
signal shop_requested(tab: String)
## 底部切了队伍。控制器据此把浮窗/摘要换成那一队。
signal team_selected(team: int)
var team_button: Button
var roster_pill_button: Button
var _roster_pill_icon: TextureRect
var _roster_pill_label: Label
var _roster_sep: ColorRect
var dual_roster: Control
var _team_picker_initialized := false
var oil_button: Button
var _oil_pill_icon: TextureRect
var _oil_pill_label: Label
var _oil_active_dot: Control
var oil_slip: PanelContainer
var oil_popup: PopupMenu
var charm_prep_button: Button
var _charm_pill_icon: TextureRect
var _charm_pill_label: Label
var charm_prep_popup: PopupMenu
var _charm_sep: ColorRect
var supply_prep_button: Button
var _supply_pill_icon: TextureRect
var _supply_pill_label: Label
var supply_slip: PanelContainer
var supply_prep_popup: PopupMenu
var _supply_sep: ColorRect
var start_button: Button
var stage_summary: Label
var team_summary: Label
var status: Label
var full_view: VBoxContainer
var compact_view: VBoxContainer
var map_view: Control
var preparation_row: BoxContainer
var arena_host: Control
var dashboard: VBoxContainer
var party_panel: HBoxContainer
var stage_seal: Label
var stage_tactic: Label
var wave_count: Label
var stage_name: Label
var reward_label: RichTextLabel
var party_count: Label
var party_grid: GridContainer
var party_empty: Label
var provider_available:=false
var selection_valid:=false
@onready var formation := Formation.new()
var battle_layer: Control
## 底部选中的队伍（编队、选关、出征都作用于它）。
var selected_team:=0
## 正在看哪一队：-1 = 看地图。手动出征成功后切到对应战场。
var viewing_team:=-1
## 每一队的最后一帧战斗快照 / 地图 / 摘要。切标签时按队取，不重算。
var team_snaps:={}
var team_maps:={}
var team_prep:={}
var team_tabs: Control
var team_picker: BoxContainer
var team_cards: Array[Button]=[]
var maintenance_banner: PanelContainer
var maintenance_mode:=false
var battle_running:=false
var party_entries: Array=[]
var party_cards: Array[Button]=[]
var _party_signature:=""
## 最近一次来自模型快照的编队投影。切队伍时用它重画，不必再等一次模型推送。
var _projection: Dictionary={}
var _selected_details: Dictionary={}
var _motion_enabled:=true
var _departing:=false
var _departure_token:=0
var war_letter: PanelContainer
var war_letter_rolled_btn: Button
var war_letter_badge: Label
var _war_letter_folded := false
var _war_letter_last_id := ""
var chapter_bar: PanelContainer
var chapter_label: Label
var chapter_button: Button
var chapter_crest: TextureRect
var _chapter_crest_frame: Control
var chapter_beads: Control
var frontier_button: Button
var frontier_icon: TextureRect
var chapter_popup: PanelContainer
var chapter_list: GridContainer
var _popup_head_title: Label
var _popup_total_label: Label
var team_picker_pill: PanelContainer
var _team_sep: ColorRect
var _chapter_region_idx := 0
var _chapter_cleared := 0
var _chapter_total := 5
var _chapter_region_count := 1
var _ui_theme_region := -1
var _ui_theme: Dictionary = {}
var _ambient_audio: Node
var _ambient_audio_enabled := true
var _team_icon_rects: Array[TextureRect] = []
var _team_captions: Array[Label] = []
var _team_overlay_nodes: Array[Control] = []
var enemy_strip: HBoxContainer
var _locked_preview: Dictionary = {}
var _charm_holder: Control
var _charm_pendant: ArtifactBtn
var _charm_slip: Control
var _charm_hovered := false
var _active_charm_data: Dictionary = {}
var _active_spouse_name := ""
var _active_spouse_summary := ""
var _library:=Library.new(true)

func _ready() -> void:
	var nodes:=Bindings.collect(self,"expedition_ref")
	for key in nodes:set(key,nodes[key])
	map_view.location_requested.connect(func(id):
		_locked_preview = {}
		_war_letter_folded = false
		stage_location_requested.emit(id)
		_show_stage())
	map_view.quick_launch_requested.connect(func(id):
		_locked_preview = {}
		_war_letter_folded = false
		if str(_selected_details.get("id", "")) != id:
			stage_location_requested.emit(id)
		_request_start())
	map_view.locked_preview_requested.connect(_preview_locked_stage)
	map_view.chapter_changed.connect(func(_c): _refresh_chapter_bar())
	map_view.frontier_centered_changed.connect(func(_c): _refresh_chapter_bar())
	map_view.blank_clicked.connect(func():
		if chapter_popup != null and chapter_popup.visible:
			chapter_popup.hide()
		close_oil_slip()
		close_supply_slip()
		close_formation()
		if war_letter != null and war_letter.visible and not _war_letter_folded:
			_set_war_letter_folded(true, true))
	team_button.pressed.connect(_toggle_formation)
	start_button.pressed.connect(_request_start)
	compact_view.get_node("Button").pressed.connect(func():expand_requested.emit())
	_skin();_build_maintenance();_build_battle_layer();_build_tabs();_build_team_picker()
	formation.z_index = MAP_OVERLAY_Z + 1
	formation.quick_toggle_requested.connect(_quick_toggle_member)
	formation.reserve_hovered.connect(_on_reserve_hovered)
	formation.selection_changed.connect(_on_formation_selection_changed)
	formation.drag_active_changed.connect(_on_formation_drag_active)
	formation.quick_remove_requested.connect(func(id: String):
		if not id.is_empty():
			sound_requested.emit("wood", -16.0)
			party_remove_requested.emit(id))
	arena_host.add_child(formation)
	dual_roster = DualRoster.new(_library)
	dual_roster.z_index = MAP_OVERLAY_Z + 3
	dual_roster.assign_requested.connect(func(hid: String, dst_team: int, dst_slot: int):
		party_assign_requested.emit(hid, dst_team, dst_slot))
	dual_roster.swap_teams_requested.connect(func():
		party_swap_teams_requested.emit())
	dual_roster.team_focus_requested.connect(func(t: int):
		_set_selected_team(t, true))
	dual_roster.sound_requested.connect(func(kind: String, vol: float):
		sound_requested.emit(kind, vol))
	dual_roster.closed.connect(func():
		sound_requested.emit("paper", -18.0))
	arena_host.add_child(dual_roster)
	oil_slip = OilPopover.new()
	oil_slip.z_index = MAP_OVERLAY_Z + 3
	oil_slip.oil_apply_requested.connect(func(oid: String, t_idx: int):
		forge_oil_requested.emit(oid, t_idx))
	oil_slip.forge_requested.connect(func(station_key: String):
		forge_workshop_requested.emit(station_key))
	oil_slip.sound_requested.connect(func(kind: String, vol: float):
		sound_requested.emit(kind, vol))
	arena_host.add_child(oil_slip)
	supply_slip = SupplyPopover.new()
	supply_slip.z_index = MAP_OVERLAY_Z + 3
	supply_slip.supply_use_requested.connect(func(payload: String):
		bag_item_use_requested.emit(payload))
	supply_slip.sound_requested.connect(func(kind: String, vol: float):
		sound_requested.emit(kind, vol))
	arena_host.add_child(supply_slip)
	_build_active_charm_badge()
	training_button = Button.new()
	training_button.name = "TeachingMaps"
	UI.set_copy(training_button, GameText.battle_ui("training.title"))
	UI.style_cedar_slip_button(training_button, 16, 8)
	training_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preparation_row.add_child(training_button)
	preparation_row.move_child(training_button, start_button.get_index())
	training_button.pressed.connect(_open_training)
	for row: Control in [preparation_row, battle_layer.corner_left_row]:
		var entry := Button.new()
		entry.name = "CertificateEntry"
		UI.set_copy(entry, GameText.battle_ui("certificate.title"))
		UI.style_cedar_slip_button(entry, 16, 8)
		entry.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(entry)
		if row == preparation_row:
			row.move_child(entry, training_button.get_index())
		entry.pressed.connect(certificates_requested.emit)
	var quick := Button.new()
	quick.name = "IdleStage"
	preparation_row.add_child(quick)
	preparation_row.move_child(quick, preparation_row.get_node("CertificateEntry").get_index())
	quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.style_cedar_slip_button(quick, 12, 8)
	quick.pressed.connect(func() -> void: idle_requested.emit(selected_team, str(_selected_details.get("id", ""))))
	quick.hide()
	_ambient_audio = ExpeditionAmbientAudio.new()
	_ambient_audio.name = "ExpeditionAmbientAudio"
	add_child(_ambient_audio)
	_ambient_audio.set_enabled(_ambient_audio_enabled)
	resized.connect(_arrange);visibility_changed.connect(_on_page_visibility_changed)
	get_window().visibility_changed.connect(_on_page_visibility_changed)
	_arrange();_refresh_buttons();_sync_ambient_audio()

func show_idle_status(team: int, info: Dictionary) -> void:
	idle_entries[team] = info
	var title := Glossary.team_name(team)
	var caption := GameText.five_class("cert.idle") % title if info.unlocked else GameText.five_class("cert.team_locked")
	if info.number > 0: caption = GameText.five_class("cert.running") % [title, info.number]
	idle_changed.emit(team, caption)
	if team == selected_team: _sync_idle_entry()

func _sync_idle_entry() -> void:
	var quick := preparation_row.get_node_or_null("IdleStage") as Button
	if quick == null: return
	var data: Dictionary = idle_entries[selected_team]
	var id := str(_selected_details.get("id", ""))
	quick.visible = idle_available and not id.is_empty() and _locked_preview.is_empty() and data.get("unlocked", false)
	if quick.visible:
		var key := "cert.here_active" if data.active == id else "cert.here" if data.known else "cert.preview"
		UI.set_copy(quick, GameText.five_class(key))

func refresh_certificate_display(context: Dictionary) -> void:
	var overlay := arena_host.get_node_or_null("CertificateOverlay")
	if overlay == null:
		return
	var display: Button = overlay.find_child("WatchCertificates", true, false)
	UI.set_copy(display, GameText.battle_ui("certificate.leave" if context.showing else "certificate.watch"))
	display.disabled = not (context.available or context.showing)

func open_certificates(context: Dictionary, send: Callable, toggle: Callable) -> void:
	if not idle_available: return
	var previous := arena_host.get_node_or_null("CertificateOverlay")
	if previous != null:
		arena_host.remove_child(previous)
		previous.queue_free()
	var overlay := PanelContainer.new()
	overlay.name = "CertificateOverlay"
	overlay.z_index = MAP_OVERLAY_Z + 8
	arena_host.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	overlay.add_child(column)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	var close := Button.new()
	close.name = "CloseCertificates"
	UI.set_copy(close, GameText.battle_ui("certificate.back"))
	UI.style_cedar_slip_button(close, 16, 8)
	close.pressed.connect(overlay.queue_free)
	var display := Button.new()
	display.name = "WatchCertificates"
	UI.style_cedar_slip_button(display, 16, 8)
	controls.add_child(display)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(spacer)
	controls.add_child(close)
	refresh_certificate_display(context)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var panel := preload("res://scripts/views/residence/certificate_panel.gd").new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(panel)
	panel.bind_watch(display, overlay, toggle, Callable() if context.showing else watch_transition)
	panel.focus_id = context.get("focus", "")
	panel.setup(context.model, context.team, send)
	for team in int(context.get("teams", 1)):
		var tab := Button.new()
		controls.add_child(tab)
		UI.set_copy(tab, Glossary.team_name(team))
		if team == context.team:
			UI.style_seal_button(tab, 14, 6)
			tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tab.focus_mode = Control.FOCUS_NONE
			continue
		tab.pressed.connect(func() -> void:
			idle_requested.emit(team, ""))
	close.grab_focus()

func _open_training() -> void:
	if _departing or battle_running or training_panel != null: return
	close_formation()
	close_dual_roster()
	close_oil_slip()
	close_supply_slip()
	if chapter_popup != null: chapter_popup.hide()
	training_requested.emit("open", {})

func present_training(frame: Dictionary, feedback := "") -> void:
	if frame.is_empty():
		if training_panel == null: return
		training_panel.set_process(false)
		training_panel.hide()
		training_panel.queue_free()
		training_panel = null
		_refresh_maintenance_layout()
		if training_button.is_visible_in_tree(): training_button.grab_focus()
		return
	if training_panel == null:
		training_panel = TrainingPanel.new()
		training_panel.name = "TeachingMaps"
		training_panel.z_index = MAP_OVERLAY_Z + 4
		training_panel.action.connect(training_requested.emit)
		arena_host.add_child(training_panel)
		training_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		training_panel.set_motion_enabled(_motion_enabled)
		map_view.hide()
		dashboard.hide()
	training_panel.present(frame, feedback)

func _skin() -> void:
	MapCanvas._skin(self)

static var CHAPTER_NUMERALS := Specs.CHAPTER_NUMERALS

## 十章远征 UI 随境换肤表（昼明夜润 · 严守零外线框，通过纸面/木漆色温、高光与点缀色联动当前地域）。
const REGION_UI_THEMES = Specs.REGION_UI_THEMES

const REGION_CTA_PALETTES = Specs.REGION_CTA_PALETTES

var _start_button_mode := "start"
var _resume_team := -1

func _active_ui_theme() -> Dictionary:
	if _ui_theme.is_empty():
		return REGION_UI_THEMES[0]
	return _ui_theme

func _draw_stage_beads(canvas: Control, cleared: int, total: int, unlocked: bool, bead_px := 5.0, gap := 4.0) -> void:
	MapCanvas._draw_stage_beads(self, canvas, cleared, total, unlocked, bead_px, gap)

func _sync_chapter_trigger_size() -> void:
	MapCanvas._sync_chapter_trigger_size(self)

func _toggle_chapter_popup() -> void:
	chapter_popup.visible = not chapter_popup.visible
	sound_requested.emit("plaque_tap" if chapter_popup.visible else "scroll_unfurl", -16.5)
	if not chapter_popup.visible:
		return
	_rebuild_chapter_popup_items()

func _rebuild_chapter_popup_items() -> void:
	MapCanvas._rebuild_chapter_popup_items(self)

func _apply_region_ui_theme(region_idx: int, force := false) -> void:
	MapCanvas._apply_region_ui_theme(self, region_idx, force)

func _refresh_start_button_theme() -> void:
	MapCanvas._refresh_start_button_theme(self)

func _jump_to_frontier() -> void:
	chapter_popup.hide()
	var fid: String = map_view.frontier_id()
	if fid.is_empty():
		return
	map_view.ensure_location_visible(fid, true, true)
	for loc in map_view.locations:
		if str(loc.get("id", "")) == fid and bool(loc.get("available", false)):
			_locked_preview = {}
			stage_location_requested.emit(fid)
			return

func _refresh_chapter_bar() -> void:
	if chapter_bar == null:
		return
	if not provider_available or map_view.locations.is_empty() or not map_view.scrolling_route:
		chapter_bar.hide()
		chapter_popup.hide()
		return
	var summary: Array[Dictionary] = map_view.regions_summary()
	var current_name := str(map_view.chapter_name)
	var active_info: Dictionary = summary[0] if not summary.is_empty() else {}
	for info in summary:
		if str(info.get("region_name", "")) == current_name:
			active_info = info
			break
	if active_info.is_empty():
		chapter_bar.hide()
		return
	var region := int(active_info.get("region_index", 0))
	if region != _chapter_region_idx:
		_chapter_region_idx = region
		region_changed.emit()
	_chapter_cleared = int(active_info.get("cleared", 0))
	_chapter_total = maxi(1, int(active_info.get("total", 5)))
	_chapter_region_count = summary.size()
	var unlocked := bool(active_info.get("unlocked", true))
	UI.set_copy(chapter_label, str(active_info.get("region_name", "")))
	if chapter_crest != null:
		chapter_crest.texture = UIIcons.region_crest(_chapter_region_idx % REGION_UI_THEMES.size(), 30, unlocked)
	if chapter_beads != null:
		chapter_beads.queue_redraw()
	_sync_chapter_trigger_size()
	var fid: String = map_view.frontier_id()
	if frontier_button != null:
		frontier_button.visible = not fid.is_empty()
		if frontier_button.visible:
			var at_frontier: bool = map_view.is_location_centered(fid) and str(_selected_details.get("id", "")) == fid
			frontier_button.modulate.a = 0.52 if at_frontier else 1.0
			frontier_button.icon = UIIcons.frontier_flag(not at_frontier)
	chapter_button.disabled = summary.size() <= 1
	_apply_region_ui_theme(_chapter_region_idx)
	_sync_ambient_audio()
	chapter_bar.show()

func _preview_locked_stage(entry: Dictionary) -> void:
	if _departing:
		_cancel_departure()
	_war_letter_folded = false
	_locked_preview = entry.duplicate(true)
	_show_stage()
	_refresh_buttons()

func _build_battle_layer() -> void:
	battle_layer=BattleLayer.new();battle_layer.visible=false;arena_host.add_child(battle_layer)
	battle_layer.abort_requested.connect(func():abort_requested.emit())
	battle_layer.battle_view_requested.connect(_on_tab_viewed)
	battle_layer.pause_toggled.connect(func():battle_pause_toggled.emit())
	battle_layer.speed_requested.connect(func(speed: float):battle_speed_requested.emit(speed))
	battle_layer.deployment_move_requested.connect(func(hero_id: String, cell: Vector2i): deployment_move_requested.emit(hero_id, cell))
	battle_layer.deployment_bench_drop_requested.connect(func(hero_id: String, cell: Vector2i): deployment_bench_drop_requested.emit(hero_id, cell))
	battle_layer.deployment_bench_quick_requested.connect(func(hero_id: String): deployment_bench_quick_requested.emit(hero_id))
	battle_layer.deployment_wave_requested.connect(deployment_wave_requested.emit)
	battle_layer.deployment_fixed_requested.connect(func(hero_id: String): deployment_fixed_requested.emit(hero_id))
	battle_layer.deployment_recall_requested.connect(func(hero_id: String): deployment_recall_requested.emit(hero_id))
	battle_layer.deployment_reset_requested.connect(func(): deployment_reset_requested.emit())
	battle_layer.deployment_confirm_requested.connect(func(): deployment_confirm_requested.emit())
	battle_layer.deployment_cancel_requested.connect(func(): deployment_cancel_requested.emit())
	battle_layer.redeploy_requested.connect(func(): battle_redeploy_requested.emit())
	battle_layer.settle_action.connect(func(action):settle_action_requested.emit(action))
	battle_layer.sound_requested.connect(func(kind: String, vol: float): sound_requested.emit(kind, vol))
	battle_layer.codex_requested.connect(func(id: String): codex_monster_requested.emit(id))
	battle_layer.bag_curio_requested.connect(func(cid: String): bag_curio_requested.emit(cid))

func show_deployment_feedback(reason: String) -> void:
	if battle_layer != null and battle_layer.has_method("show_deployment_feedback"):
		battle_layer.show_deployment_feedback(reason)

## 悬浮标签行：仅在存在活跃远征时浮现，不占用顶部栏位，保持舆图与战场 100% 通铺。
func _build_tabs() -> void:
	team_tabs=TeamTabs.new();team_tabs.name="TeamTabs"
	team_tabs.z_index = MAP_OVERLAY_Z + 1
	team_tabs.visible = false
	arena_host.add_child(team_tabs)
	team_tabs.view_requested.connect(_on_tab_viewed)
	_position_team_tabs()

func _position_team_tabs() -> void:
	if team_tabs == null:
		return
	var in_battle := viewing_team >= 0 and team_snaps.has(viewing_team)
	team_tabs.set_battle_style(in_battle)
	var viewed: Dictionary = team_snaps.get(viewing_team, {})
	var has_report := not (viewed.get("settlement", {}) as Dictionary).is_empty()
	var map_tab: Button = team_tabs.buttons.get(-1)
	if map_tab != null:
		map_tab.visible = not has_report
	team_tabs.visible = in_battle and not battle_layer.command_menu_available and (not has_report or team_snaps.size() > 1)
	if in_battle:
		team_tabs.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		team_tabs.offset_left = 14.0
		team_tabs.offset_top = HudSpecs.TOP_STRIP_INSET
		team_tabs.offset_bottom = HudSpecs.TOP_STRIP_BOTTOM

## 地图右下浮托显示甲、乙队旗和战斗关名，与战令木札共用整行高度。
func _build_team_picker() -> void:
	FormationPresenter._build_team_picker(self)


## 构造托盘统一 46px 高「图标在上 · 文字在下」像素按钮（同时保留 button.text 供无障碍与测试校验）。

func _toggle_oil_slip() -> void:
	FormationPresenter._toggle_oil_slip(self)

func close_oil_slip() -> void:
	FormationPresenter.close_oil_slip(self)


func _refresh_team_oil_button() -> void:
	FormationPresenter._refresh_team_oil_button(self)


func _open_charm_menu() -> void:
	FormationPresenter._open_charm_menu(self)


func _on_charm_menu_selected(id: int) -> void:
	FormationPresenter._on_charm_menu_selected(self, id)


func _refresh_team_charm_button() -> void:
	FormationPresenter._refresh_team_charm_button(self)


func _open_supply_menu() -> void:
	FormationPresenter._open_supply_menu(self)


func close_supply_slip() -> void:
	FormationPresenter.close_supply_slip(self)


func _on_supply_menu_selected(id: int) -> void:
	FormationPresenter._on_supply_menu_selected(self, id)


func _refresh_team_supply_button() -> void:
	FormationPresenter._refresh_team_supply_button(self)


func _refresh_team_icons() -> void:
	FormationPresenter._refresh_team_icons(self)

func _on_team_card_pressed(index: int) -> void:
	FormationPresenter._on_team_card_pressed(self, index)

func _on_tab_viewed(index: int) -> void:
	# 切换前队伍可能已返回舆图。
	_show_team_view(index if team_snaps.has(index) else -1)

func _show_team_view(index: int) -> void:
	viewing_team = index
	if viewing_team >= 0:
		_set_selected_team(viewing_team, false)
	_refresh_tabs()
	_render_view()
	# 主动点开一支有战报的队伍 = 玩家就是要看那份战报，焦点直接给它主操作。
	if viewing_team >= 0:
		battle_layer.call_deferred("focus_settlement")

func focus_team(index: int) -> void:
	if not team_snaps.has(index):
		return
	_on_tab_viewed(index)

## Map navigation changes the camera only. Team snapshots remain available from their flags.
func open_map() -> void:
	if training_panel != null:
		training_requested.emit("exit", {})
	if _departing:
		_cancel_departure()
	close_formation()
	close_dual_roster()
	close_oil_slip()
	close_supply_slip()
	if chapter_popup != null:
		chapter_popup.hide()
	if viewing_team >= 0:
		_show_team_view(-1)
	if not _locked_preview.is_empty():
		_locked_preview = {}
		_show_stage()
		_refresh_buttons()

func view_team_from_camp(index: int) -> void:
	if training_panel != null:
		training_requested.emit("exit", {})
	if team_snaps.has(index):
		_show_team_view(index)
	else:
		open_map()
		_set_selected_team(index, true)

func _set_selected_team(index: int, announce: bool) -> void:
	var next_team := clampi(index, 0, GameCatalogView.EXPEDITION_TEAMS - 1)
	if next_team == 1 and second_team_blocked.is_valid() and second_team_blocked.call(): return
	if next_team != selected_team:
		if _departing:
			_cancel_departure()
		close_formation()
	selected_team = next_team
	if selected_team < team_cards.size():
		team_cards[selected_team].set_pressed_no_signal(true)
	_refresh_team_icons()
	if not _projection.is_empty():
		_party_signature=""
		present_party(_projection)
	_render_map();_render_preparation();_refresh_tabs()
	if announce: team_selected.emit(selected_team)

## 标签内容全部从"这一队有没有战场"推出来，不另存一套状态：
## 单队在战场中时精简为单一「← 舆图（挂机）」或「← 返回舆图」，双队并行时展开紧凑队签。
func _refresh_tabs() -> void:
	if team_tabs==null: return
	if viewing_team < 0:
		team_tabs.hide()
		_refresh_team_icons()
		return
	var keep: Array=[-1]
	var in_battle := viewing_team >= 0 and team_snaps.has(viewing_team)
	var single_in_battle := in_battle and team_snaps.size() == 1
	if single_in_battle:
		team_tabs.set_tab(-1, GameText.battle_ui("expedition_page.refresh_tabs"), false)
		team_tabs.drop_extra(keep)
		team_tabs.select(viewing_team)
		team_tabs.visible = true
		_position_team_tabs()
		return
	team_tabs.set_tab(-1, GameText.battle_ui("expedition_page_canvas.build_chapter_plaque.host__popup_head_title_text"), false)
	for team_index in team_snaps.keys():
		var snap: Dictionary = team_snaps[team_index]
		var settlement: Dictionary = snap.get("settlement", {})
		var label: String = Glossary.team_name(team_index)
		if String(snap.get("phase", "")) == "deploy":
			label += GameText.battle_ui("expedition_page.refresh_tabs_3")
		elif TeamStatus.kind(snap) != TeamStatus.Kind.IDLE:
			label = CopyFormat.meta(label, TeamStatus.label(snap))
		else:
			var left := int(settlement.get("countdown",0))
			label += GameText.battle_ui("expedition_page.refresh_tabs_5") + ("" if left<=0 else " %ds"%left)
		team_tabs.set_tab(team_index,label,viewing_team!=team_index and not settlement.is_empty())
		keep.append(team_index)
	team_tabs.drop_extra(keep)
	team_tabs.select(viewing_team)
	team_tabs.visible = not team_snaps.is_empty()
	_position_team_tabs()
	_refresh_team_icons()

func _arrange() -> void:
	if dashboard == null or not is_inside_tree(): return
	var portrait_size := Vector2(62, 74)
	formation.set_portrait_size(portrait_size)
	party_grid.columns = maxi(1, party_cards.size())
	party_grid.add_theme_constant_override("h_separation", 6)
	for card in party_cards:
		card.custom_minimum_size = portrait_size
	UI.set_spacing(preparation_row, 16)
	map_view.custom_minimum_size.y = 160

func set_map(texture: Texture2D,locations: Array,selected_id:="",team_index:=0) -> void:
	team_maps[team_index] = {"texture": texture, "locations": locations, "selected_id": selected_id}
	# 不是当前选中的队伍就先存着：底下切回来的时候直接渲染，不用再问一次 provider。
	if team_index != selected_team: return
	_render_map()

func _render_map() -> void:
	var data: Dictionary = team_maps.get(selected_team, {})
	var locations: Array = data.get("locations", [])
	var selected_id := str(data.get("selected_id", ""))
	var previous:=str(_selected_details.get("id",""))
	map_view.set_map(data.get("texture"),locations,selected_id)
	_selected_details={}
	var preview_id := str(_locked_preview.get("id", ""))
	_locked_preview = {}
	for entry in locations:
		if entry.id == preview_id and not entry.get("available", false):
			_locked_preview = entry
		if str(entry.get("id", "")) == selected_id:
			_selected_details = entry.duplicate(true)
	if locations.is_empty() or (not selected_id.is_empty() and selected_id != previous):
		_locked_preview = {}
	if _departing and previous != str(_selected_details.get("id", "")): _cancel_departure()
	_refresh_chapter_bar()
	_show_stage()

var _codex_monsters: Dictionary = {}
var enemy_preview_row: HBoxContainer

func present_codex(data: Dictionary) -> void:
	_codex_monsters = data.get("monsters", {}).duplicate(true)
	var entry := _locked_preview if not _locked_preview.is_empty() else _selected_details
	if not entry.is_empty():
		_refresh_enemy_strip(entry)

func _refresh_enemy_strip(entry: Dictionary) -> void:
	MapCanvas._refresh_enemy_strip(self, entry)

func _set_war_letter_folded(folded: bool, animate := true) -> void:
	_war_letter_folded = folded
	if war_letter == null:
		return
	TweenSlots.kill_tween(self, &"war_letter_fold")
	var has_entry := not _locked_preview.is_empty() or not _selected_details.is_empty()
	if folded:
		if animate and _motion_enabled and war_letter.visible and is_inside_tree():
			sound_requested.emit("scroll_unfurl", -17.5)
			war_letter.pivot_offset = Vector2(war_letter.size.x * 0.5, 4.0)
			var tw := TweenSlots.restart_tween(self, &"war_letter_fold").set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(war_letter, "modulate:a", 0.0, 0.16)
			tw.tween_property(war_letter, "scale:y", 0.16, 0.16)
			tw.chain().tween_callback(func():
				if is_instance_valid(war_letter) and _war_letter_folded:
					war_letter.visible = false
					war_letter.scale = Vector2.ONE
					if is_instance_valid(war_letter_rolled_btn):
						war_letter_rolled_btn.visible = has_entry)
		else:
			war_letter.visible = false
			war_letter.modulate.a = 1.0
			war_letter.scale = Vector2.ONE
			if war_letter_rolled_btn != null:
				war_letter_rolled_btn.visible = has_entry
	else:
		if war_letter_rolled_btn != null:
			war_letter_rolled_btn.visible = false
		war_letter.visible = true
		if animate and _motion_enabled and is_inside_tree():
			sound_requested.emit("scroll_unfurl", -18.0)
			war_letter.pivot_offset = Vector2(war_letter.size.x * 0.5, 4.0)
			war_letter.modulate.a = 0.0
			war_letter.scale = Vector2(1.0, 0.24)
			var tw := TweenSlots.restart_tween(self, &"war_letter_fold").set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(war_letter, "modulate:a", 1.0, 0.18)
			tw.tween_property(war_letter, "scale:y", 1.0, 0.18)
		else:
			war_letter.modulate.a = 1.0
			war_letter.scale = Vector2.ONE


func _show_stage() -> void:
	_sync_idle_entry()
	_resume_team = -1
	map_view.set_outline_selection(str(_locked_preview.get("id", map_view.selected_id)))
	var previewing := not _locked_preview.is_empty()
	var entry := _locked_preview if previewing else _selected_details
	var entry_id := str(entry.get("id", ""))
	if entry_id != _war_letter_last_id:
		_war_letter_folded = false
	var should_show := not entry.is_empty() and not _war_letter_folded
	if war_letter != null:
		if should_show and (not war_letter.visible or entry_id != _war_letter_last_id):
			_set_war_letter_folded(false, entry_id != _war_letter_last_id and not _war_letter_last_id.is_empty())
		elif not should_show:
			war_letter.visible = false
			if war_letter_rolled_btn != null:
				war_letter_rolled_btn.visible = not entry.is_empty() and _war_letter_folded
	_war_letter_last_id = entry_id
	if war_letter_badge != null:
		if not previewing and bool(entry.get("duel", false)):
			UI.set_copy(war_letter_badge, GameText.battle_ui("expedition_page.show_stage.war_letter_badge_text"))
			war_letter_badge.visible = true
		else:
			UI.set_copy(war_letter_badge, "")
			war_letter_badge.visible = false
	UI.set_copy(stage_name, str(entry.get("label", GameText.battle_ui("expedition_page.show_stage.stage_name_text"))))
	UI.set_copy(stage_seal, str(entry.get("terrain_name", "")))
	stage_seal.visible = not stage_seal.text.is_empty()
	var tactic := String(entry.get("description", ""))
	UI.set_copy(stage_tactic, tactic)
	stage_tactic.visible = not tactic.is_empty() and not previewing
	wave_count.visible = not entry.is_empty()
	var reward: Dictionary = entry.get("reward", {})
	reward_label.visible = not reward.is_empty()
	_refresh_enemy_strip(entry)
	if entry.is_empty():
		UI.button_icon(start_button, "start", 18)
		UI.set_copy(stage_seal, "")
		reward_label.set_value("")
		UI.set_copy(start_button, GameText.battle_ui("expedition_page.show_stage.start_button_text"))
		_start_button_mode = "start"
		_refresh_start_button_theme()
		return
	UI.set_copy(wave_count, GameText.battle_ui("expedition_page.show_stage.wave_count_text") % int(entry.get("waves", 1)))
	var cleared := bool(entry.get("cleared", false))
	if not reward.is_empty():
		var amounts := {"gold": int(reward.get("gold", 0)), "wood": int(reward.get("wood", 0))}
		if int(reward.get("metals", 0)) > 0: amounts.metals = int(reward.metals)
		amounts.merge(reward.get("materials", {}))
		reward_label.set_amounts(amounts, "")
	var assignment: Dictionary = entry.get("assignment", {})
	if assignment.is_empty() and team_snaps.has(selected_team):
		var current: Dictionary = team_snaps[selected_team]
		if is_team_fighting(selected_team):
			assignment = {"team": selected_team, "state": "battle"}
		elif current.get("phase", "") == "deploy":
			assignment = {"team": selected_team, "state": "deploy"}
	if not assignment.is_empty():
		status.hide()
		_start_button_mode = "occupied"
		_resume_team = int(assignment.get("team", -1))
		var target: Dictionary = team_snaps.get(_resume_team, {})
		var phase := str(target.get("phase", assignment.get("state", "")))
		if not target.get("settlement", {}).is_empty():
			phase = "countdown"
		match phase:
			"deploy": UI.set_copy(start_button, GameText.battle_ui("expedition_page.occupied.deploy"))
			"countdown": UI.set_copy(start_button, GameText.battle_ui("expedition_page.occupied.countdown"))
			_: UI.set_copy(start_button, GameText.battle_ui("expedition_page.occupied.battle"))
		_refresh_start_button_theme()
	elif previewing:
		status.hide()
		UI.button_icon(start_button, "start", 18)
		UI.set_copy(start_button, GameText.battle_ui("expedition_page.show_stage.start_button_text_2"))
		_start_button_mode = "retry"
		_refresh_start_button_theme()
	else:
		status.visible = not status.text.is_empty()
		UI.set_copy(start_button, GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_retry_button") if cleared else GameText.battle_ui("expedition_dual_roster.build.act_badge_text"))
		UI.button_icon(start_button, "retry" if cleared else "start", 18)
		_start_button_mode = "retry" if cleared else "start"
		_refresh_start_button_theme()
	if war_letter != null:
		_pin_war_letter_top_right()
		call_deferred("_pin_war_letter_top_right")

func _pin_war_letter_top_right() -> void:
	MapCanvas._pin_war_letter_top_right(self)

func _toggle_formation() -> void:
	toggle_dual_roster()

func open_dual_roster(hint := "") -> void:
	if dual_roster == null or battle_running or _departing:
		return
	if chapter_popup != null and chapter_popup.visible:
		chapter_popup.hide()
	close_oil_slip()
	close_supply_slip()
	close_formation()
	sound_requested.emit("paper", -16.0)
	for team in GameCatalogView.EXPEDITION_TEAMS:
		dual_roster.present_team_status(team, team_snaps.get(team, {}))
	dual_roster.open(_projection, selected_team)
	if not hint.is_empty():
		dual_roster.show_feedback(hint)

func close_dual_roster() -> void:
	if dual_roster != null and dual_roster.visible:
		dual_roster.close()

func toggle_dual_roster() -> void:
	if dual_roster == null or battle_running:
		return
	if dual_roster.visible:
		close_dual_roster()
	else:
		open_dual_roster()

func close_formation() -> void:
	if formation.visible:
		formation.close()
		team_button.set_pressed_no_signal(false)
		sound_requested.emit("paper", -18.0)

func handle_back() -> bool:
	if arena_host.has_node("CertificateOverlay"):
		arena_host.get_node("CertificateOverlay").queue_free()
		return true
	if training_panel != null:
		training_panel.handle_back()
		return true
	if _departing:
		_cancel_departure()
		return true
	if battle_running:
		if battle_layer.dismiss_inspection():
			return true
		open_map()
		return true
	if supply_slip != null and supply_slip.visible:
		close_supply_slip()
		sound_requested.emit("paper", -18.0)
		return true
	if oil_slip != null and oil_slip.visible:
		close_oil_slip()
		sound_requested.emit("paper", -18.0)
		return true
	if dual_roster != null and dual_roster.visible:
		close_dual_roster()
		return true
	if chapter_popup != null and chapter_popup.visible:
		chapter_popup.hide()
		sound_requested.emit("paper", -18.0)
		return true
	if not _locked_preview.is_empty():
		_locked_preview = {}
		_show_stage()
		_refresh_buttons()
		sound_requested.emit("paper", -18.0)
		return true
	if formation.visible:
		close_formation()
		team_button.grab_focus()
		return true
	return false

func request_start_if_ready() -> bool:
	if training_panel != null: return false
	if battle_running or formation.visible or (dual_roster != null and dual_roster.visible) or not _locked_preview.is_empty():
		return false
	if chapter_popup != null and chapter_popup.visible:
		return false
	if start_button == null or not start_button.visible or start_button.disabled:
		return false
	_request_start()
	return true

func _on_reserve_hovered(id: String, entered: bool) -> void:
	FormationPresenter._on_reserve_hovered(self, id, entered)

func _on_formation_selection_changed(id: String) -> void:
	FormationPresenter._on_formation_selection_changed(self, id)

func _on_formation_drag_active(active: bool) -> void:
	FormationPresenter._on_formation_drag_active(self, active)

func _quick_toggle_member(id: String) -> void:
	FormationPresenter._quick_toggle_member(self, id)

func _input(event: InputEvent) -> void:
	if arena_host != null and arena_host.has_node("CertificateOverlay"): return
	PageContract.route_standalone_shortcut(self, event)
	if chapter_popup != null and chapter_popup.visible and event is InputEventMouseButton and event.pressed:
		var at: Vector2 = event.position
		if not chapter_popup.get_global_rect().has_point(at) and not chapter_bar.get_global_rect().has_point(at):
			chapter_popup.hide()
	if oil_slip != null and oil_slip.visible and event is InputEventMouseButton and event.pressed:
		var at_oil: Vector2 = event.position
		if not oil_slip.get_global_rect().has_point(at_oil) and (oil_button == null or not oil_button.get_global_rect().has_point(at_oil)):
			close_oil_slip()
	if supply_slip != null and supply_slip.visible and event is InputEventMouseButton and event.pressed:
		var at_sup: Vector2 = event.position
		if not supply_slip.get_global_rect().has_point(at_sup) and (supply_prep_button == null or not supply_prep_button.get_global_rect().has_point(at_sup)):
			close_supply_slip()
	if not formation.visible or not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var at: Vector2 = event.position
		if not formation.get_global_rect().has_point(at) and not party_panel.get_global_rect().has_point(at):
			close_formation()

func _slot_pressed(slot: int) -> void:
	FormationPresenter._slot_pressed(self, slot)


func present_party(projection: Dictionary) -> void:
	FormationPresenter.present_party(self, projection)


## Map scrolling, deployment and settlement follow the displayed region.
func music_region() -> String:
	var viewed: Dictionary = team_snaps.get(viewing_team, {})
	return "region_%d" % (int(viewed.get("region", _chapter_region_idx)) % REGION_UI_THEMES.size())

func is_music_route_moving() -> bool:
	return viewing_team < 0 and map_view.is_route_moving()

func has_audible_battle() -> bool:
	return is_team_fighting(viewing_team)


func is_viewed_battle_paused() -> bool:
	var viewed: Dictionary = team_snaps.get(viewing_team, {})
	return bool(viewed.get("paused", false))


func battle_music_context() -> Dictionary:
	var viewed: Dictionary = team_snaps.get(viewing_team, {})
	if viewed.is_empty():
		return {}
	if viewed.get("phase", "") == "deploy":
		return {"deploying": true}
	if viewed.has("settlement"):
		return {"settling": true}
	if not has_audible_battle():
		return {}
	var wave := int(viewed.get("wave", 0))
	var wave_total := maxi(1, int(viewed.get("waves", viewed.get("wave_count", viewed.get("total_waves", 1)))))
	var boss := false
	var boss_low := false
	var ally_hp := 0.0
	var ally_max_hp := 0.0
	var enemy_hp := 0.0
	var enemy_max_hp := 0.0
	var engaged_units := 0
	for unit in viewed.get("units", []):
		if not unit is Dictionary:
			continue
		var hp := maxf(0.0, float(unit.get("hp", 0.0)))
		var max_hp := maxf(1.0, float(unit.get("max_hp", hp)))
		if hp > 0.0:
			engaged_units += 1
		match unit.get("team"):
			"red":
				ally_hp += hp
				ally_max_hp += max_hp
			"blue":
				enemy_hp += hp
				enemy_max_hp += max_hp
				if hp > 0.0 and unit.get("boss", false):
					boss = true
					boss_low = boss_low or hp <= max_hp * 0.32
	var speed := maxf(1.0, float(viewed.get("playback_speed", 1.0)))
	var duration := float(viewed.get("wave_seconds", 0.0)) / speed
	var elapsed := float(viewed.get("wave_elapsed", 0.0)) / speed
	var clock_close := duration > 0.0 and duration - elapsed <= clampf(duration * 0.25, 4.5, 7.0)
	var ally_ratio := ally_hp / maxf(1.0, ally_max_hp) if ally_max_hp > 0.0 else 1.0
	var enemy_ratio := enemy_hp / maxf(1.0, enemy_max_hp) if enemy_max_hp > 0.0 else 1.0
	var enemies_close := enemy_hp > 0.0 and enemy_ratio <= 0.34
	var allies_close := ally_hp > 0.0 and ally_ratio <= 0.22
	var health_close := elapsed >= 2.0 and (boss_low or enemies_close or allies_close)
	var peril := ally_hp > 0.0 and ally_ratio <= 0.42
	var advantage := enemy_hp > 0.0 and enemy_ratio <= 0.48 and ally_ratio >= 0.55
	var wave_prog := clampf(float(wave) / float(maxi(1, wave_total - 1)), 0.0, 1.0) if wave_total > 1 else 0.0
	var time_ramp := clampf(elapsed / maxf(14.0, duration * 0.72 if duration > 0.0 else 24.0), 0.0, 0.36)
	var hp_drama := clampf((1.0 - minf(ally_ratio, enemy_ratio)) * 0.42, 0.0, 0.38)
	var clash_boost := clampf(float(engaged_units) * 0.02, 0.0, 0.14)
	var intensity := clampf(0.24 + wave_prog * 0.22 + (0.26 if boss else 0.0) + time_ramp + hp_drama + clash_boost, 0.0, 1.0)
	if clock_close or health_close:
		intensity = 1.0
	return {
		"key": "%d/%s/%d/%d" % [viewing_team, viewed.get("stage_id", ""), viewed.get("encounter_id", 0), wave],
		"wave": wave, "boss": boss, "rest": bool(viewed.get("wave_pause", false)),
		"rest_left": float(viewed.get("wave_pause_remaining", 0.0)),
		"climax": clock_close or health_close,
		"intensity": intensity, "peril": peril, "advantage": advantage,
		"elapsed": elapsed, "duration": duration,
		"final_wave": wave + 1 >= wave_total,
		"region": int(viewed.get("region", _chapter_region_idx)),
	}


func is_team_fighting(team_index: int) -> bool:
	var snapshot: Dictionary = team_snaps.get(team_index, {})
	return TeamStatus.is_fighting(snapshot)


func set_battle(snapshot: Dictionary, team_index := 0) -> void:
	if battle_layer==null:return
	# 空的快照 = 这一队回地图了（撤退 / 结算后返回），标签跟着消失。
	var previously_fighting := is_team_fighting(team_index)
	var prior: Dictionary = team_snaps.get(team_index, {})
	var continuing: bool = bool(snapshot.get("core_v2", false)) and previously_fighting and TeamStatus.is_fighting(snapshot) \
		and prior.get("encounter_id") == snapshot.get("encounter_id") and prior.get("stage_id") == snapshot.get("stage_id") \
		and prior.get("wave") == snapshot.get("wave") and prior.get("paused") == snapshot.get("paused") \
		and prior.get("playback_speed") == snapshot.get("playback_speed") and prior.get("wave_pause") == snapshot.get("wave_pause")
	if snapshot.is_empty():
		team_snaps.erase(team_index)
	else:
		team_snaps[team_index] = snapshot
	if team_index in [selected_team, _resume_team] and (previously_fighting != is_team_fighting(team_index) \
			or prior.is_empty() != snapshot.is_empty() or prior.get("phase") != snapshot.get("phase") \
			or prior.has("settlement") != snapshot.has("settlement")):
		_show_stage()
		_refresh_buttons()
	team_status_changed.emit(team_index, snapshot)
	if is_instance_valid(dual_roster) and dual_roster.visible:
		dual_roster.present_team_status(team_index, snapshot)
	if continuing:
		# No phase or tab change. The board owns its own motion, effects and HUD.
		if viewing_team == team_index:
			battle_layer.set_snapshot(snapshot)
		return
	_refresh_tabs()
	if viewing_team >= 0 and not team_snaps.has(viewing_team):
		viewing_team = -1
	elif team_index != viewing_team and previously_fighting and is_team_fighting(team_index):
		# Keep the latest background frame for tab switches without replaying the visible board.
		return
	_render_view()


## 按"正在看哪一队"决定战场层显示什么。**出征不经过这里**：
## 开战只是让 team_snaps 多一条，viewing_team 不动，所以玩家仍然站在地图上。
func _render_view() -> void:
	var snapshot: Dictionary = team_snaps.get(viewing_team, {}) if viewing_team >= 0 else {}
	battle_running = not snapshot.is_empty()
	if battle_running: _cancel_departure()
	battle_layer.set_snapshot(snapshot)
	battle_layer.present_team_navigation(viewing_team, team_snaps)
	settlement_state_changed.emit(bool(snapshot.get("finished", false)))
	if battle_running:
		close_formation()
		close_dual_roster()
		close_oil_slip()
		close_supply_slip()
	_position_team_tabs()
	_refresh_maintenance_layout()
	_sync_ambient_audio()
func _build_maintenance() -> void:
	maintenance_banner=PanelContainer.new();maintenance_banner.visible=false
	UI.set_panel_style(maintenance_banner, UI.ornament("fdf3e2","c9a25e",10))
	full_view.add_child(maintenance_banner);full_view.move_child(maintenance_banner,0)
	var column:=VBoxContainer.new();maintenance_banner.add_child(column)
	var title:=Label.new();UI.set_copy(title, GameText.battle_ui("expedition_page.build_maintenance.title_text"));title.add_theme_font_size_override("font_size",17);column.add_child(title)
	var body:=Label.new();UI.set_copy(body, CopyCatalog.EXPEDITION["stage_locked_hint"]);body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_theme_constant_override("line_spacing",4);column.add_child(body)
func set_maintenance(enabled: bool) -> void:
	maintenance_mode=enabled;maintenance_banner.visible=enabled
	_refresh_maintenance_layout()
	if enabled and not provider_available:
		UI.set_copy(status, GameText.battle_ui("expedition_page.set_maintenance.status_text"))
func _refresh_maintenance_layout() -> void:
	var unavailable:=maintenance_mode and not provider_available
	map_view.visible = not battle_running and not unavailable and training_panel == null
	status.visible=not is_team_fighting(selected_team) and _locked_preview.is_empty() and not unavailable and not battle_running and not selection_valid and not _selected_details.is_empty()
	dashboard.visible=not battle_running and not unavailable and training_panel == null
	arena_host.custom_minimum_size.y=56 if unavailable else 96
	_arrange()
func set_provider_available(value: bool, _team_index := 0) -> void:
	provider_available=value
	if not value:
		close_formation()
		close_dual_roster()
		close_oil_slip()
		close_supply_slip()
		_cancel_departure()
		for team in team_snaps.keys():
			team_status_changed.emit(int(team), {})
		team_maps.clear();team_prep.clear();team_snaps.clear()
		selected_team=0;viewing_team=-1
		_render_map();_render_view();reset_preparation()
	map_view.set_available(value);_refresh_chapter_bar();_refresh_tabs();_refresh_maintenance_layout();_refresh_buttons()

func set_preparation(stage_text: String,team_text: String,valid: bool,reason: String,team_index:=0,supplies: Dictionary={}) -> void:
	team_prep[team_index]={"stage":stage_text,"team":team_text,"valid":valid,"reason":reason,"supplies":supplies.duplicate(true)}
	# 摘要只显示选中的那一队；另一队的更新先存着，切过去时立刻是对的。
	if team_index != selected_team: return
	_refresh_team_supply_button()
	_render_preparation()

func _render_preparation() -> void:
	var data: Dictionary = team_prep.get(selected_team, {
		"stage":GameText.battle_ui("expedition_module.preparation.stage"),"team":GameText.battle_ui("expedition_module.preparation.team"),"valid":false,
		"reason":GameText.battle_ui("expedition_page.render_preparation.reason") if provider_available else GameText.battle_ui("expedition_module.preparation.reason")})
	UI.set_copy(stage_summary, str(data.stage));UI.set_copy(team_summary, str(data.team))
	selection_valid=bool(data.valid)
	UI.set_copy(status, str(data.reason))
	status.visible = not is_team_fighting(selected_team) and _locked_preview.is_empty() and not selection_valid and dashboard.visible and not _selected_details.is_empty()
	if not selection_valid and _departing:_cancel_departure()
	_refresh_buttons()

func reset_preparation() -> void:
	if arena_host.has_node("CertificateOverlay"): arena_host.get_node("CertificateOverlay").queue_free()
	_locked_preview = {}
	close_formation()
	_cancel_departure()
	team_prep.clear()
	_render_preparation()
func set_compact(value: bool) -> void:
	full_view.visible=not value;compact_view.visible=value
func set_motion_enabled(value: bool) -> void:
	_motion_enabled=value
	if training_panel != null: training_panel.set_motion_enabled(value)
	if map_view!=null:map_view.set_motion_enabled(value)
	if dual_roster != null:
		dual_roster.set_motion_enabled(value)
	if oil_slip != null:
		oil_slip.set_motion_enabled(value)
	if supply_slip != null:
		supply_slip.set_motion_enabled(value)
	for card in party_cards:card.set_motion_enabled(value)
	if enemy_strip != null:
		for slot in enemy_strip.get_children():
			for child in slot.get_children():
				if child.has_method("set_motion_enabled"):
					child.set_motion_enabled(value)
	if is_instance_valid(battle_layer):battle_layer.set_motion_enabled(value)
	if is_instance_valid(_charm_pendant):_charm_pendant.set_motion_enabled(value)
	for art_node in [start_button, roster_pill_button, oil_button, charm_prep_button]:
		if art_node is ExpArtifactBtn:
			(art_node as ExpArtifactBtn).set_motion_enabled(value)
	for tb in team_cards:
		if tb is ExpArtifactBtn:
			(tb as ExpArtifactBtn).set_motion_enabled(value)


func _build_active_charm_badge() -> void:
	if arena_host == null or _charm_holder != null:
		return
	_charm_holder = Control.new()
	_charm_holder.name = "ExpeditionOmamoriHolder"
	_charm_holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_charm_holder.offset_left = -68.0
	_charm_holder.offset_top = 10.0
	_charm_holder.offset_right = -12.0
	_charm_holder.offset_bottom = 68.0
	_charm_holder.z_index = MAP_OVERLAY_Z
	_charm_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charm_holder.visible = false
	arena_host.add_child(_charm_holder)

	_charm_pendant = ArtifactBtn.new()
	_charm_pendant.name = "ActiveOmamoriPendant"
	_charm_pendant.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_charm_pendant.pixel_scale = 1.15
	_charm_pendant.grounded_plaque = false
	_charm_pendant.hover_detail_changed.connect(func(_b: Button, active: bool):
		_charm_hovered = active
		if is_instance_valid(_charm_slip):
			_charm_slip.queue_redraw())
	_charm_holder.add_child(_charm_pendant)

	_charm_slip = Control.new()
	_charm_slip.name = "OmamoriHoverSlip"
	_charm_slip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_charm_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charm_slip.z_index = 12
	_charm_slip.draw.connect(_draw_charm_slip)
	_charm_holder.add_child(_charm_slip)


func _refresh_active_charm(charm: Dictionary, npcs_snap: Dictionary = {}) -> void:
	_active_charm_data = charm if charm is Dictionary else {}
	_active_spouse_name = String(npcs_snap.get("spouse_name", ""))
	_active_spouse_summary = String(npcs_snap.get("spouse_bonus_summary", ""))
	if _charm_holder == null or _charm_pendant == null:
		return
	var charm_active := bool(_active_charm_data.get("active", false))
	var spouse_active := not _active_spouse_name.is_empty() and not _active_spouse_summary.is_empty()
	_charm_holder.visible = charm_active or spouse_active
	if not _charm_holder.visible:
		return
	var pal := "%s|%s" % [
		String(_active_charm_data.get("palette_main", "b53e2e")) if charm_active else "b63b2e",
		String(_active_charm_data.get("palette_trim", "f4d47c")) if charm_active else "f4d47c",
	]
	_charm_pendant.configure_artifact("omamori_charm", "", "", Color("f7dc8e"), "", pal, null, [])
	_charm_pendant.set_motion_enabled(_motion_enabled)
	if is_instance_valid(_charm_slip):
		_charm_slip.queue_redraw()


func _draw_charm_slip() -> void:
	var charm_active := bool(_active_charm_data.get("active", false))
	var spouse_active := not _active_spouse_name.is_empty() and not _active_spouse_summary.is_empty()
	if not _charm_hovered or (not charm_active and not spouse_active):
		return
	var font := UI.Typography.CAPTION
	if font == null:
		return
	var title := CopyFormat.meta(String(_active_charm_data.get("npc_name", "")), String(_active_charm_data.get("title", GameText.battle_ui("expedition_page.draw_charm_slip.title")))) if charm_active else CopyFormat.meta("★ " + _active_spouse_name, GameText.battle_ui("expedition_page.spouse_charm.subtitle"))
	var desc := String(_active_charm_data.get("summary", "")) if charm_active else _active_spouse_summary
	var extra := (GameText.battle_ui("expedition_page.spouse_charm.extra") % [_active_spouse_name, _active_spouse_summary]) if (charm_active and spouse_active) else ""
	var w1 := UI.Typography.text_width(font, title, 11)
	var w2 := UI.Typography.text_width(font, desc, 11)
	var w3 := UI.Typography.text_width(font, extra, 11) if not extra.is_empty() else 0.0
	var bw := maxf(maxf(w1, w2), w3) + 20.0
	var bh := 56.0 if not extra.is_empty() else 40.0
	var bx := -bw - 6.0
	var by := 12.0
	var paper := Color("f7f0df")
	_charm_slip.draw_rect(Rect2(bx + 2.0, by + 3.0, bw - 2.0, bh), Color(0.06, 0.03, 0.01, 0.30))
	_charm_slip.draw_rect(Rect2(bx + 2.0, by, bw - 4.0, bh), paper)
	_charm_slip.draw_rect(Rect2(bx, by + 2.0, bw, bh - 4.0), paper)
	_charm_slip.draw_rect(Rect2(bx + 2.0, by, bw - 4.0, 2.0), Color("c44736") if (spouse_active and not charm_active) else Color("d9ad52"))
	UI.Typography.draw_text(_charm_slip, font, Vector2(bx + 10.0, by + 16.0), title, 11, Color("34291f"))
	UI.Typography.draw_text(_charm_slip, font, Vector2(bx + 10.0, by + 32.0), desc, 11, Color("73624e"))
	if not extra.is_empty():
		UI.Typography.draw_text(_charm_slip, font, Vector2(bx + 10.0, by + 48.0), extra, 11, Color("9a3b2e"))


func _selected_team_locked() -> bool:
	var teams: Array = _projection.get("teams", [])
	return selected_team < teams.size() and bool(teams[selected_team].get("locked", false))

func _refresh_buttons() -> void:
	var team_locked := _selected_team_locked()
	team_button.disabled=not provider_available or _departing or team_locked
	if roster_pill_button != null:
		roster_pill_button.disabled = not provider_available or _departing
	var empty_team_guide := (
		provider_available and not _departing and _locked_preview.is_empty()
		and not _selected_details.is_empty() and not _projection.is_empty()
		and party_entries.is_empty() and not team_locked and dual_roster != null
	)
	if _start_button_mode == "occupied":
		start_button.disabled = not provider_available or _departing or not team_snaps.has(_resume_team)
	else:
		start_button.disabled = not empty_team_guide and (not provider_available or not selection_valid or _departing or not _locked_preview.is_empty())
	for card in party_cards:card.disabled=not provider_available or _departing

func set_ambient_audio_enabled(value: bool) -> void:
	_ambient_audio_enabled = value
	if _ambient_audio != null:
		_ambient_audio.set_enabled(value)
		_sync_ambient_audio()

func _on_page_visibility_changed() -> void:
	if training_panel != null and not is_visible_in_tree():
		training_requested.emit("exit", {})
	_cancel_if_hidden()
	_sync_ambient_audio()

var _audio_window_visible := true

func set_audio_window_visible(value: bool) -> void:
	if value != _audio_window_visible:
		_audio_window_visible = value
		_sync_ambient_audio()

func _sync_ambient_audio() -> void:
	if _ambient_audio == null:
		return
	var map_shown := is_visible_in_tree() and get_window() != null and get_window().visible and not battle_running and provider_available and map_view != null and map_view.visible
	var viewed: Dictionary = team_snaps.get(viewing_team, {})
	var battle_shown := has_audible_battle() and MotionGuard.visible(battle_layer)
	_ambient_audio.set_region(int(viewed.get("region", _chapter_region_idx)) if battle_shown else _chapter_region_idx, battle_shown)
	_ambient_audio.set_active(_audio_window_visible and (map_shown or battle_shown))

func _cancel_if_hidden() -> void:
	if not is_visible_in_tree() or not get_window().visible:
		if _departing: _cancel_departure()
func _cancel_departure() -> void:
	_departure_token+=1;_departing=false
	if is_instance_valid(start_button):_refresh_buttons()
func _show_loading_error(message: String) -> void:
	_cancel_departure()
	UI.set_copy(status, message)
	status.show()

func _request_start() -> void:
	if training_panel != null: return
	if not provider_available or _departing or battle_running:return
	if _start_button_mode == "occupied":
		focus_team(_resume_team)
		return
	# 选中队伍尚未编入任何成员时，优先展开「双营点将卷」引导快速点将入营
	if not _projection.is_empty() and party_entries.is_empty() and not _selected_team_locked() and _locked_preview.is_empty() and not _selected_details.is_empty() and dual_roster != null:
		open_dual_roster(GameText.battle_ui("expedition_page.request_start") % Glossary.team_name(selected_team))
		return
	if not selection_valid:return
	if start_button is ExpArtifactBtn:
		(start_button as ExpArtifactBtn).trigger_impact(Color("e25c46"))
	sound_requested.emit("hanko_stamp", -14.5)
	# Providers without detailed art projections retain their synchronous request contract.
	if _selected_details.is_empty() or not _selected_details.has("enemy_visuals"):
		selection_valid=false;_refresh_buttons();start_requested.emit();return
	_departing=true;_departure_token+=1
	var token:=_departure_token
	_refresh_buttons()
	var paths := DepartureLoader.paths_for(battle_layer.battle_view._art._assets, _library.entries,
		party_entries, _selected_details.get("enemy_visuals", []))
	var result := await DepartureLoader.prepare(get_tree(), paths, _is_departure_current.bind(token))
	if not _is_departure_current(token):
		return
	match result.status:
		DepartureLoader.Status.REQUEST_FAILED:
			_show_loading_error(GameText.battle_ui("expedition_page.request_start_2"))
		DepartureLoader.Status.LOAD_FAILED:
			_show_loading_error(CopyCatalog.EXPEDITION["load_failed_hint"])
		DepartureLoader.Status.READY:
			_departing = false
			_refresh_buttons()
			if depart_transition.is_valid(): depart_transition.call(DepartureLoader.enter.bind(self, token, result))
			else: DepartureLoader.enter(self, token, result)


func _is_departure_current(token: int) -> bool:
	return token == _departure_token


func on_page_focused(_changed: bool) -> void:
	if battle_layer.settle_panel.is_visible_in_tree() and not battle_layer.settle_map_button.disabled:
		battle_layer.settle_map_button.grab_focus()


func snapshot_domains() -> Array[String]:
	return ["common", "roster", "forge", "bag", "neighbors", "codex"]


func present_snapshot(snapshot: Dictionary, _context: Dictionary) -> void:
	set_maintenance(not bool(snapshot.get("expedition_enabled", true)))
	present_party(snapshot)
	present_codex(snapshot.get("codex", {}))


func finish_session_reset(_snapshot: Dictionary) -> void:
	reset_preparation()


func handle_shortcut(event: InputEventKey, viewport: Viewport) -> bool:
	if arena_host.has_node("CertificateOverlay"):
		if event.keycode == KEY_ESCAPE: handle_back()
		return true
	if training_panel != null: return training_panel.shortcut(event.keycode)
	var focus_owner := viewport.gui_get_focus_owner()
	var kc := event.keycode
	if not battle_running and event.keycode == KEY_T:
		var focus_t := get_viewport().gui_get_focus_owner()
		if not (focus_t is LineEdit or focus_t is TextEdit):
			toggle_dual_roster()
			return true
	elif not battle_running and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if not formation.visible and (dual_roster == null or not dual_roster.visible) and (chapter_popup == null or not chapter_popup.visible) and _locked_preview.is_empty():
			if not start_button.disabled:
				var focus := get_viewport().gui_get_focus_owner()
				if focus == null or focus == map_view or map_view.is_ancestor_of(focus) or focus == start_button:
					_request_start()
					return true
	if not battle_running:
		if kc == KEY_F:
			_toggle_formation()
			return true
		elif kc == KEY_C and chapter_bar != null and chapter_bar.visible:
			_toggle_chapter_popup()
			return true
		elif kc == KEY_H and frontier_button != null and frontier_button.visible:
			_jump_to_frontier()
			return true
		elif kc == KEY_SPACE and not (focus_owner is BaseButton):
			if request_start_if_ready():
				return true
	return false
