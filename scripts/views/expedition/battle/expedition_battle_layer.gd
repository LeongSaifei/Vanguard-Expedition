extends Control
## 远征战场层：极限纯净战势拉锯条 + 静默悬停控条 + 无缝干刷水墨波次带 + 五拍电影感双轴凯旋捷报绘卷。
##
## 五拍结算分镜与极致零重复：
## 1) 战场升起金色凯旋光柱与暖金光屑；
## 2) 左右双胡桃木卷轴由中央向两侧真实推开和纸卷面（clip_contents 真实展卷，绝不拉伸文字）；
## 3) 唯一实体朱泥/墨泥大印（「胜」「惨」「败」）1.85× 砸落盖印，触发卷轴微震、飞墨微粒与木印清音（去掉重复大字「胜利」）；
## 4) 活体像素队员在木台依次挥刃致意，MVP 头顶垂落金穗「殊勋」签并呈现输出数字滚数；
## 5) 战利品木盘随落印轻弹浮现。

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal abort_requested
signal pause_toggled
signal speed_requested(speed: float)
signal battle_view_requested(index: int)
signal settle_action(action: String)
signal sound_requested(kind: String, volume_db: float)
signal positioned_sound_requested(kind: String, volume_db: float, side: int)
## 结算面板点击新收录魔物直达图鉴。
signal codex_requested(visual_id: String)
## 结算面板点击拾得的风雅珍玩直达行囊。
signal bag_curio_requested(curio_id: String)
## 战前排兵布阵与暂停/结算一键调阵信号。
signal deployment_move_requested(hero_id: String, cell: Vector2i)
signal deployment_bench_drop_requested(hero_id: String, cell: Vector2i)
signal deployment_bench_quick_requested(hero_id: String)
signal deployment_wave_requested(offset: int)
signal deployment_fixed_requested(hero_id: String)
signal deployment_recall_requested(hero_id: String)
signal deployment_reset_requested
signal deployment_confirm_requested
signal deployment_cancel_requested
signal redeploy_requested

const ReportPresenter = preload("res://scripts/views/expedition/formation/expedition_report_presenter.gd")
const Hud = preload("res://scripts/views/expedition/battle/expedition_battle_hud.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const DeployBenchCard = preload("res://scripts/views/expedition/formation/expedition_deploy_bench_card.gd")
const Battle = preload("res://scripts/views/expedition/battle/expedition_battle.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const Specs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WALNUT_TEX = Specs.WALNUT_TEX
const WASHI_TEX = Specs.WASHI_TEX
const BAMBOO_TEX = Specs.BAMBOO_TEX
const PLAQUE_FONT = Specs.PLAQUE_FONT

const HUD_IVORY = Specs.HUD_IVORY
const HUD_INK = Specs.HUD_INK
const TRACK_INK = Specs.TRACK_INK
const RETREAT_CONFIRM_SECONDS := 6.0

var battle_view: Control
var hud: PanelContainer
var _hud_visual: Dictionary = {}
var _hud_palette: Dictionary = {}
var stage_label: Label
var battle_notice: Label
var team_flag: TextureRect
## 参战名单（名字 · 职业），悬浮与小窗时可退化为人数提示。
var roster_label: Label
var wave_label: Label
var wave_back: Button
var wave_forward: Button
var wave_countdown: Label
var wave_bar: ProgressBar
var tug_of_war_bar: Control
var _wave_track: StyleBoxFlat
var _wave_fill: StyleBoxFlat
var _wave_tween: Tween
var hud_status_face: VBoxContainer
var controls_bar: HBoxContainer
var corner_left_dock: Control
var corner_right_dock: Control
var corner_left_row: HBoxContainer
var corner_right_row: HBoxContainer
var team_drawer_row: HBoxContainer
var command_drawer_row: HBoxContainer
var gunbai_button: Button
var _command_drawer_open := false
var _command_drawer_pinned := false
var _team_drawer_open := false
var _dual_teams_active := false
var _drawer_close_timer: Timer
var deploy_action_dock: Control
var deploy_action_button: Button
var deploy_reset_button: Button
var wave_title: Label
var _wave_notice_timer: Timer
var _hud_face: Control
var _hud_hovered := false
var command_menu_available := false
var map_button: Button
var command_team_buttons: Array[Button] = []
var reset_cam_button: Button
var speed_button: Button
var pause_button: Button
var abort_button: Button
var ally_strip: HBoxContainer
var _ally_tokens: Dictionary = {}
var inspect_dock: Control
var _hud_idle_timer: Timer
var unit_inspect_card: PanelContainer
var _inspect_tween: Tween
var _inspect_visible := false
var _last_snapshot: Dictionary = {}
var view_us := 0
var hud_us := 0
var pause_scrim: ColorRect
var pause_banner: PanelContainer
var pause_resume_button: Button
var pause_redeploy_button: Button
var deploy_dock: MarginContainer
var deploy_hint_label: Label
var deploy_bench_panel: PanelContainer
var deploy_bench_row: HBoxContainer
var deploy_bench_empty: Label
var deploy_budget_label: Label
var _bench_sig := ""
var deploy_feedback_pill: PanelContainer
var deploy_feedback_label: Label
var _deploy_feedback_tween: Tween
var _deploy_feedback_timer: Timer
var _is_deploying := false
var settle_scrim: TextureRect
var settle_sparks: Control
var settle_scroll_clip: Control
var settle_scroll_paper: PanelContainer
var settle_columns: BoxContainer
var settle_panel: PanelContainer
var settle_seal: Control
var settle_title: Label
var settle_stage: Label
var settle_wave: Label
var settle_time: Label
var settle_no_loot: Label
var settle_unlock: Label
var settle_loot_tray: PanelContainer
var settle_loot_row: HBoxContainer
var settle_loot_row_extra: HBoxContainer
var settle_bonus_lbl: RichTextLabel
var settle_loot_name: Label
var _settle_dais_stage: PanelContainer
var settle_stats_row: HBoxContainer
var settle_note: Label
var settle_hint: Label
var settle_actions: HBoxContainer
var settle_map_button: Button
var settle_team_button: Button
var settle_retry_button: Button
var settle_redeploy_button: Button
var settle_next_button: Button
var settle_codex_button: Button
var _settle_codex_id := ""
var _library := Library.new(true)
var _settling := false
var _saw_combat := false
var _last_won := false
var _ending_tween: Tween
var _stamp_tween: Tween
var _unroll_tween: Tween
var _shake_tween: Tween
var _motion_enabled := true
var _current_speed := 1.0
var _is_paused := false
var _retreat_armed := false
var _retreat_label_pressed := false
var _retreat_arm_timer := 0.0
var _primary_settle_button: Button

const TugOfWarBar = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").TugOfWarBar
const AllyToken = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").AllyToken
const UnitInspectCard = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").UnitInspectCard

const ScrollRoller = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").ScrollRoller
const TriumphBanner = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").TriumphBanner
const TriumphBackdrop = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").TriumphBackdrop
const SquadPlinth = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").SquadPlinth

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	battle_view = Battle.new()
	battle_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	battle_view.visible = false
	battle_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(battle_view)
	battle_view.sfx_requested.connect(func(kind: String, vol: float, side: int):
		if kind in ["wood", "paper"]:
			sound_requested.emit(kind, vol)
		else:
			positioned_sound_requested.emit(kind, vol, side))
	battle_view.deployment_drop_requested.connect(func(hero_id: String, cell: Vector2i): deployment_move_requested.emit(hero_id, cell))
	battle_view.bench_drop_requested.connect(func(hero_id: String, cell: Vector2i): deployment_bench_drop_requested.emit(hero_id, cell))
	battle_view.deployment_recall_requested.connect(func(hero_id: String): deployment_recall_requested.emit(hero_id))
	battle_view.deployment_feedback.connect(show_deployment_feedback)
	battle_view.follow_unit_changed.connect(_on_follow_unit_changed)
	battle_view.pinned_unit_changed.connect(func(_id: String): _refresh_inspect_card())
	_build_hud()
	_hud_idle_timer = Timer.new()
	_hud_idle_timer.one_shot = true
	_hud_idle_timer.wait_time = 1.50
	_hud_idle_timer.timeout.connect(_dim_side_hud)
	add_child(_hud_idle_timer)
	_drawer_close_timer = Timer.new()
	_drawer_close_timer.one_shot = true
	_drawer_close_timer.wait_time = 0.24
	_drawer_close_timer.timeout.connect(_collapse_hovered_drawers)
	add_child(_drawer_close_timer)
	_deploy_feedback_timer = Timer.new()
	_deploy_feedback_timer.one_shot = true
	_deploy_feedback_timer.wait_time = 1.63
	_deploy_feedback_timer.timeout.connect(_hide_deployment_feedback)
	add_child(_deploy_feedback_timer)
	battle_view.wave_arrived.connect(_on_wave_arrived)
	battle_view.camera_changed.connect(func(_z): _sync_camera_reset_state())
	_build_settlement()
	visibility_changed.connect(_check_ending_visibility)
	get_window().visibility_changed.connect(_check_ending_visibility)
	get_window().mouse_exited.connect(_set_command_menu_visible.bind(false))
	get_window().mouse_exited.connect(_collapse_hovered_drawers)
	get_window().visibility_changed.connect(_reset_hidden_hud)
	visibility_changed.connect(_reset_hidden_hud)
	set_process(false)


func is_deploying() -> bool:
	return _is_deploying


func _on_follow_unit_changed(unit_id: String) -> void:
	for uid in _ally_tokens:
		var tok: AllyToken = _ally_tokens[uid]
		if is_instance_valid(tok):
			tok.set_following(String(uid) == unit_id)
	_sync_camera_reset_state()


func _hide_deployment_feedback() -> void:
	if _deploy_feedback_timer != null:
		_deploy_feedback_timer.stop()
	TweenSlots.kill_tween(self, &"deploy_feedback_tween")
	_deploy_feedback_tween = null
	if is_instance_valid(deploy_feedback_pill):
		deploy_feedback_pill.visible = false
		deploy_feedback_pill.modulate.a = 1.0


func show_deployment_feedback(reason: String) -> void:
	if deploy_feedback_pill == null or deploy_feedback_label == null or reason.is_empty():
		return
	if _deploy_feedback_timer != null:
		_deploy_feedback_timer.stop()
	TweenSlots.kill_tween(self, &"deploy_feedback_tween")
	_deploy_feedback_tween = null
	UI.set_copy(deploy_feedback_label, reason)
	deploy_feedback_pill.visible = true
	deploy_feedback_pill.modulate.a = 1.0
	if not is_inside_tree():
		return
	if _motion_enabled:
		_deploy_feedback_tween = TweenSlots.restart_tween(self, &"deploy_feedback_tween")
		_deploy_feedback_tween.tween_interval(1.35)
		_deploy_feedback_tween.tween_property(deploy_feedback_pill, "modulate:a", 0.0, 0.28)
		_deploy_feedback_tween.tween_callback(_hide_deployment_feedback)
	elif _deploy_feedback_timer != null:
		_deploy_feedback_timer.start()


func _process(delta: float) -> void:
	_retreat_arm_timer -= delta
	if _retreat_arm_timer <= 0.0:
		_disarm_retreat()


func _disarm_retreat() -> void:
	set_process(false)
	_retreat_armed = false
	_retreat_label_pressed = false
	_retreat_arm_timer = 0.0
	if abort_button != null:
		UI.set_copy(abort_button, GameText.battle_ui("expedition_provider.request_stage_4"))
		if abort_button is ArtifactBtn:
			var art := abort_button as ArtifactBtn
			art.set_armed(false)
			if not _is_deploying:
				art.whisper_text = GameText.battle_ui("expedition_provider.request_stage_4")
		Hud._set_battle_control_ink(self, abort_button)
	_sync_command_drawer()
	_wake_side_hud()


func disarm_retreat_if_armed() -> bool:
	if not _retreat_armed:
		return false
	_disarm_retreat()
	sound_requested.emit("paper", -18.0)
	return true


func _on_primary_command_pressed() -> void:
	if abort_button.disabled:
		return
	if _is_deploying:
		if abort_button is ArtifactBtn:
			(abort_button as ArtifactBtn).trigger_impact(Color("f5d282"))
		sound_requested.emit("blade_unsheathe", -14.0)
		deployment_confirm_requested.emit()
	else:
		_on_abort_pressed()


func _on_abort_pressed() -> void:
	if not _retreat_armed:
		_retreat_armed = true
		_retreat_arm_timer = RETREAT_CONFIRM_SECONDS
		set_process(true)
		if abort_button != null:
			UI.set_copy(abort_button, GameText.battle_ui("expedition_battle_layer.on_abort_pressed.abort_button_text"))
			if abort_button is ArtifactBtn:
				var art := abort_button as ArtifactBtn
				art.whisper_text = abort_button.text
				art.set_armed(true)
				art.trigger_impact(Color("e6563c"))
			Hud._set_battle_control_ink(self, abort_button, true)
		sound_requested.emit("gong_warn", -15.5)
		_sync_command_drawer()
		_wake_side_hud()
		return
	if abort_button is ArtifactBtn:
		(abort_button as ArtifactBtn).trigger_impact(Color("e6563c"))
	sound_requested.emit("gong_retreat", -14.0)
	_disarm_retreat()
	abort_requested.emit()


func toggle_command_drawer() -> void:
	_command_drawer_pinned = not _command_drawer_pinned
	if gunbai_button is ArtifactBtn:
		(gunbai_button as ArtifactBtn).trigger_impact(Color("f2cb72"))
	sound_requested.emit("paper", -17.0)
	_set_command_drawer_open(_command_drawer_pinned or _is_paused or _retreat_armed)
	_wake_side_hud()


func _sync_command_drawer(immediate := false) -> void:
	var must_open := _is_paused or _retreat_armed or _command_drawer_pinned
	if must_open:
		_set_command_drawer_open(true, immediate)
	else:
		var hovering_right := false
		if corner_right_dock != null and corner_right_dock.visible and is_inside_tree():
			var ptr := get_global_mouse_position()
			var zone := corner_right_dock.get_global_rect().grow(14.0)
			if gunbai_button != null and gunbai_button.visible:
				zone = zone.merge(gunbai_button.get_global_rect().grow(16.0))
			hovering_right = zone.has_point(ptr)
		_set_command_drawer_open(hovering_right, immediate)


func _set_command_drawer_open(opened: bool, immediate := false) -> void:
	if command_drawer_row == null:
		return
	if _command_drawer_open == opened and not immediate and command_drawer_row.visible == opened:
		_sync_gunbai_visual()
		return
	_command_drawer_open = opened
	TweenSlots.kill_tween(self, &"command_drawer_tween")
	if immediate or not _motion_enabled or not is_inside_tree() or not get_window().visible:
		command_drawer_row.visible = opened
		command_drawer_row.modulate.a = 1.0 if opened else 0.0
		_sync_gunbai_visual()
		return
	if opened:
		command_drawer_row.visible = true
		command_drawer_row.modulate.a = 0.0
		var tw := TweenSlots.restart_tween(self, &"command_drawer_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(command_drawer_row, "modulate:a", 1.0, 0.14)
	else:
		var tw := TweenSlots.restart_tween(self, &"command_drawer_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(command_drawer_row, "modulate:a", 0.0, 0.12)
		tw.tween_callback(func():
			if is_instance_valid(command_drawer_row) and not _command_drawer_open:
				command_drawer_row.visible = false)
	_sync_gunbai_visual()


func _set_team_drawer_open(opened: bool, immediate := false) -> void:
	if team_drawer_row == null:
		return
	var target := opened and _dual_teams_active
	if _team_drawer_open == target and not immediate and team_drawer_row.visible == target:
		return
	_team_drawer_open = target
	TweenSlots.kill_tween(self, &"team_drawer_tween")
	if immediate or not _motion_enabled or not is_inside_tree() or not get_window().visible:
		team_drawer_row.visible = target
		team_drawer_row.modulate.a = 1.0 if target else 0.0
		return
	if target:
		team_drawer_row.visible = true
		team_drawer_row.modulate.a = 0.0
		var tw := TweenSlots.restart_tween(self, &"team_drawer_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(team_drawer_row, "modulate:a", 1.0, 0.14)
	else:
		var tw := TweenSlots.restart_tween(self, &"team_drawer_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(team_drawer_row, "modulate:a", 0.0, 0.12)
		tw.tween_callback(func():
			if is_instance_valid(team_drawer_row) and not _team_drawer_open:
				team_drawer_row.visible = false)


func _collapse_hovered_drawers() -> void:
	if not _is_paused and not _retreat_armed and not _command_drawer_pinned:
		_set_command_drawer_open(false)
	_set_team_drawer_open(false)


func _sync_gunbai_visual() -> void:
	if gunbai_button == null or not gunbai_button is ArtifactBtn:
		return
	var art := gunbai_button as ArtifactBtn
	var fast := _current_speed >= 1.5
	var v := ("fast|open" if _command_drawer_open else "fast") if fast else ("open" if _command_drawer_open else "calm")
	art.set_variant(v)
	art.whisper_text = GameText.battle_ui("expedition_artifacts.gunbai_close") if _command_drawer_pinned else ("2×" if fast else GameText.battle_ui("expedition_artifacts.gunbai_open"))


func _wake_ally_strip() -> void:
	if ally_strip == null:
		return
	TweenSlots.kill_tween(self, &"ally_dim_tween")
	ally_strip.modulate.a = 1.0
	if inspect_dock != null:
		inspect_dock.modulate.a = 1.0
	if _hud_idle_timer != null and _can_dim_side_hud():
		_hud_idle_timer.start()


func handle_keyboard_back() -> bool:
	if not is_visible_in_tree():
		return false
	if dismiss_inspection():
		return true
	if _is_deploying:
		deployment_cancel_requested.emit()
		return true
	return false


func dismiss_inspection() -> bool:
	if not _settling and battle_view != null and battle_view.has_method("get_pinned_unit") and not String(battle_view.get_pinned_unit()).is_empty():
		battle_view.set_pinned_unit("")
		sound_requested.emit("paper", -18.0)
		return true
	if disarm_retreat_if_armed():
		return true
	if _command_drawer_pinned:
		toggle_command_drawer()
		return true
	return false


func _can_dim_side_hud() -> bool:
	return _motion_enabled and not _last_snapshot.is_empty() and not _is_deploying \
		and not _is_paused and not _retreat_armed and not _command_drawer_open and not _settling and not _last_snapshot.get("finished", false) \
		and is_visible_in_tree() and get_window().visible


func _wake_side_hud(include_corners := true) -> void:
	if _hud_idle_timer == null:
		return
	TweenSlots.kill_tween(self, &"ally_dim_tween")
	ally_strip.modulate.a = 1.0
	inspect_dock.modulate.a = 1.0
	if include_corners:
		TweenSlots.kill_tween(self, &"corner_dim_tween")
		if corner_left_dock != null:
			corner_left_dock.modulate.a = 1.0
		if corner_right_dock != null:
			corner_right_dock.modulate.a = 1.0
	if _can_dim_side_hud():
		_hud_idle_timer.start()
	else:
		_hud_idle_timer.stop()


func _dim_side_hud() -> void:
	if not _can_dim_side_hud():
		return
	var pointer := get_global_mouse_position()
	var focused := get_viewport().gui_get_focus_owner()
	var kb_focus := UI.is_keyboard_focus_visible() and focused != null and is_ancestor_of(focused)
	if kb_focus:
		return
	var keep_ally := (ally_strip.visible and ally_strip.get_global_rect().has_point(pointer)) \
		or (unit_inspect_card.visible and unit_inspect_card.get_global_rect().has_point(pointer))
	var keep_corners := (corner_left_dock != null and corner_left_dock.visible and corner_left_dock.get_global_rect().grow(18.0).has_point(pointer)) \
		or (corner_right_dock != null and corner_right_dock.visible and corner_right_dock.get_global_rect().grow(18.0).has_point(pointer))
	if not keep_ally:
		var ally_tw := TweenSlots.restart_tween(self, &"ally_dim_tween").set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		ally_tw.tween_property(ally_strip, "modulate:a", 0.55, 0.32)
		ally_tw.tween_property(inspect_dock, "modulate:a", 0.55, 0.32)
	if not keep_corners:
		var corner_tw := TweenSlots.restart_tween(self, &"corner_dim_tween").set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if corner_left_dock != null:
			corner_tw.tween_property(corner_left_dock, "modulate:a", 0.84, 0.32)
		if corner_right_dock != null:
			corner_tw.tween_property(corner_right_dock, "modulate:a", 0.46, 0.32)


func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	# The confirmation is drawn outside the button's layout rectangle.
	if _retreat_armed and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var gong := abort_button as ArtifactBtn
		if gong != null and gong.is_visible_in_tree() and not gong.disabled and not _settling:
			var point: Vector2 = gong.get_global_transform_with_canvas().affine_inverse() * event.position
			var over_label := gong._whisper_rect(UI.Typography.CAPTION).has_point(point)
			if event.pressed:
				_retreat_label_pressed = over_label
				if over_label:
					get_viewport().set_input_as_handled()
					return
			elif _retreat_label_pressed:
				_retreat_label_pressed = false
				get_viewport().set_input_as_handled()
				if over_label:
					_on_primary_command_pressed()
				return
	if event is InputEventMouseMotion:
		var at: Vector2 = (event as InputEventMouseMotion).position
		_wake_side_hud(at.y <= 120.0 or _command_drawer_open or _team_drawer_open)
		if command_menu_available and not _is_deploying and not _settling:
			var in_right := false
			if corner_right_dock != null and corner_right_dock.visible:
				var r_zone := gunbai_button.get_global_rect().grow(18.0) if (gunbai_button != null and gunbai_button.visible) else corner_right_dock.get_global_rect()
				if _command_drawer_open:
					r_zone = r_zone.merge(corner_right_dock.get_global_rect().grow(14.0))
				in_right = r_zone.has_point(at)
			var in_left := false
			if corner_left_dock != null and corner_left_dock.visible and _dual_teams_active:
				var l_zone := map_button.get_global_rect().grow(16.0) if map_button != null else corner_left_dock.get_global_rect()
				if _team_drawer_open:
					l_zone = l_zone.merge(corner_left_dock.get_global_rect().grow(14.0))
				in_left = l_zone.has_point(at)
			if in_right:
				if _drawer_close_timer != null:
					_drawer_close_timer.stop()
				_set_command_drawer_open(true)
			if in_left:
				if _drawer_close_timer != null:
					_drawer_close_timer.stop()
				_set_team_drawer_open(true)
			if not in_right and not in_left and (_command_drawer_open or _team_drawer_open):
				if _drawer_close_timer != null and _drawer_close_timer.is_stopped():
					_drawer_close_timer.start()
	elif (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and not event.echo):
		_wake_side_hud()
	# Tap-to-skip settlement unroll animation cleanly!
	if _settling and _ending_tween != null:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (
				event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]):
			_finish_ending()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if settle_panel != null and settle_panel.visible and settle_map_button != null and not settle_map_button.disabled:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			var focus := get_viewport().gui_get_focus_owner()
			if focus is Button and settle_actions.is_ancestor_of(focus) and focus != settle_map_button:
				return
			if _primary_settle_button != null and _primary_settle_button.visible and not _primary_settle_button.disabled:
				_primary_settle_button.pressed.emit()
				get_viewport().set_input_as_handled()
				return
		elif event.keycode == KEY_R and settle_retry_button != null and settle_retry_button.visible and not settle_retry_button.disabled:
			settle_retry_button.pressed.emit()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_M and settle_map_button != null and settle_map_button.visible and not settle_map_button.disabled:
			settle_map_button.pressed.emit()
			get_viewport().set_input_as_handled()
			return
		return
	if _is_deploying:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			var focus := get_viewport().gui_get_focus_owner()
			if focus is Button and focus != abort_button and (
					(corner_left_dock != null and corner_left_dock.is_ancestor_of(focus))
					or (corner_right_dock != null and corner_right_dock.is_ancestor_of(focus))
					or (deploy_dock != null and deploy_dock.is_ancestor_of(focus))):
				return
			_on_primary_command_pressed()
			get_viewport().set_input_as_handled()
			return
		return
	if hud != null and hud.visible and not _settling:
		if event.keycode == KEY_SPACE:
			pause_toggled.emit()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_X:
			speed_requested.emit(1.0 if _current_speed >= 1.5 else 2.0)
			get_viewport().set_input_as_handled()


func set_snapshot(snapshot: Dictionary) -> void:
	var previous := _last_snapshot
	_last_snapshot = snapshot
	visible = not snapshot.is_empty()
	if snapshot.is_empty():
		Hud._set_deploy_commands(self, false)
		_bench_sig = ""
		_hide_inspect_card(true)
		_wake_side_hud()
		_reset_ending()
		_disarm_retreat()
		_command_drawer_pinned = false
		_set_command_drawer_open(false, true)
		_set_team_drawer_open(false, true)
		_saw_combat = false
		battle_view.visible = false
		battle_view.clear()
		battle_notice.hide()
		_reset_wave_highlight()
		hud.visible = false
		command_menu_available = false
		_set_command_menu_visible(false, true)
		_clear_wave_notice()
		if deploy_dock != null:
			deploy_dock.visible = false
		if deploy_feedback_pill != null:
			_hide_deployment_feedback()
		if corner_left_dock != null:
			corner_left_dock.visible = false
		if corner_right_dock != null:
			corner_right_dock.visible = false
		if deploy_action_dock != null:
			deploy_action_dock.visible = false
		abort_button.visible = false
		_clear_ally_strip()
		if pause_scrim != null:
			pause_scrim.visible = false
		if pause_banner != null:
			pause_banner.visible = false
		settle_scrim.visible = false
		settle_panel.visible = false
		if settle_sparks is TriumphBackdrop:
			(settle_sparks as TriumphBackdrop).set_active(false)
		return
	if _retreat_armed and (snapshot.get("finished", false)
			or snapshot.get("team", 0) != previous.get("team", 0)
			or snapshot.get("encounter_id", 0) != previous.get("encounter_id", 0)
			or snapshot.get("stage", -1) != previous.get("stage", -1)):
		_disarm_retreat()
	battle_view.visible = true
	var start_us := Time.get_ticks_usec()
	battle_view.set_snapshot(snapshot)
	var after_view := Time.get_ticks_usec()
	view_us = after_view - start_us
	Hud._update_hud(self, snapshot, previous)
	hud_us = Time.get_ticks_usec() - after_view
	if previous.is_empty() or previous.get("phase") != snapshot.get("phase") 			or previous.get("paused", false) != snapshot.get("paused", false) 			or previous.get("finished", false) != snapshot.get("finished", false):
		_wake_side_hud()


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled
	_wake_side_hud()
	if not enabled and _ending_tween != null:
		_finish_ending()
	battle_view.set_motion_enabled(enabled)
	tug_of_war_bar.set_motion_enabled(enabled)
	settle_sparks.set_active(enabled and settle_panel.visible and _last_won)
	if settle_seal is TriumphBanner:
		(settle_seal as TriumphBanner).set_motion_enabled(enabled)
	for ctrl in [map_button, gunbai_button, reset_cam_button, speed_button, pause_button, abort_button, pause_redeploy_button, deploy_reset_button,
			settle_codex_button, settle_map_button, settle_redeploy_button, settle_team_button, settle_retry_button, settle_next_button]:
		if ctrl is ArtifactBtn:
			(ctrl as ArtifactBtn).set_motion_enabled(enabled)
	for tbtn in command_team_buttons:
		if tbtn is ArtifactBtn:
			(tbtn as ArtifactBtn).set_motion_enabled(enabled)
	for uid in _ally_tokens:
		var tok: AllyToken = _ally_tokens[uid]
		if is_instance_valid(tok):
			tok.set_motion_enabled(enabled)
	if not enabled:
		_reset_wave_highlight()
		_clear_wave_notice()
		if _deploy_feedback_tween != null:
			TweenSlots.kill_tween(self, &"deploy_feedback_tween")
			_deploy_feedback_tween = null
			if is_instance_valid(deploy_feedback_pill) and deploy_feedback_pill.visible:
				deploy_feedback_pill.modulate.a = 1.0
				if _deploy_feedback_timer != null and is_inside_tree():
					_deploy_feedback_timer.start()


func clear() -> void:
	set_snapshot({})


func _build_hud() -> void:
	Hud._build_hud(self)


func _sync_camera_reset_state() -> void:
	Hud._sync_camera_reset_state(self)


func _clear_ally_strip() -> void:
	Hud._clear_ally_strip(self)


func _hide_inspect_card(immediate := false) -> void:
	Hud._hide_inspect_card(self, immediate)


func _refresh_inspect_card() -> void:
	Hud._refresh_inspect_card(self)


func present_team_navigation(current_team: int, snapshots: Dictionary) -> void:
	Hud.present_team_navigation(self, current_team, snapshots)


func _set_command_menu_visible(hovered: bool, immediate := false) -> void:
	if controls_bar == null or (hovered == _hud_hovered and not immediate):
		return
	_hud_hovered = hovered
	if not hovered and _retreat_armed:
		_disarm_retreat()
	Hud._present_hud_face(self, immediate)


func _reset_hidden_hud() -> void:
	if not is_visible_in_tree() or not get_window().visible:
		_set_command_menu_visible(false, true)
		_set_command_drawer_open(_is_paused or _retreat_armed or _command_drawer_pinned, true)
		_set_team_drawer_open(false, true)
		_clear_wave_notice()
	_wake_side_hud()


func _reset_wave_highlight() -> void:
	Hud._reset_wave_highlight(self)


func _on_wave_arrived() -> void:
	Hud._on_wave_arrived(self)


func _clear_wave_notice() -> void:
	Hud._clear_wave_notice(self, true)


## 日本和风「手抄和纸战报笺」（与 confirmation_dialog.gd / 历书 / 图鉴 100% 同源）：
## 唯一整洁暖米和纸笺面 + 顶沿 3px 语义色眉 + 明朝体题名与方朱印 + 内嵌浅砂桧木床之间小队展台 + 紧凑收尾操作栏，
## 彻底告别零散漂浮碎片、武侠毛笔字与云雾特效。
func _build_settlement() -> void:
	ReportPresenter._build_settlement(self)


func _arrange_settlement() -> void:
	ReportPresenter._arrange_settlement(self)


func _size_settlement_shade() -> void:
	ReportPresenter._size_settlement_shade(self)


func _set_actions_enabled(enabled: bool) -> void:
	ReportPresenter._set_actions_enabled(self, enabled)


func _reveal_report() -> void:
	ReportPresenter._reveal_report(self)


func _finish_ending() -> void:
	ReportPresenter._finish_ending(self)


func _reset_ending() -> void:
	ReportPresenter._reset_ending(self)


func _check_ending_visibility() -> void:
	ReportPresenter._check_ending_visibility(self)


## 玩家主动点开这一队的标签时，战报是"刚被打开"的：焦点应该落在它的主操作上。
## `_focus_settlement` 里那道 `is_ancestor_of` 守卫是给"战报自己冒出来"的场景用的
## （结算完成时玩家可能正在搜人名，不许被拽走），主动切换标签则要相反。
func focus_settlement() -> void:
	if not settle_panel.is_visible_in_tree() or not get_window().visible:
		return
	settle_map_button.grab_focus()


func _focus_settlement() -> void:
	ReportPresenter._focus_settlement(self)


func _show_settlement(data: Dictionary) -> void:
	ReportPresenter._show_settlement(self, data)


func _paper_label(text: String, font_size: int, color: Color) -> Label:
	return ReportPresenter._paper_label(self, text, font_size, color)


func _label(text: String, font_size: int) -> Label:
	return ReportPresenter._label(self, text, font_size)


func _button(text: String, callback: Callable) -> Button:
	return ReportPresenter._button(self, text, callback)
