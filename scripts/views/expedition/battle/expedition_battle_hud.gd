extends RefCounted
const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Builds and updates the battle HUD, unit card and deployment bench.


const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const DeployBenchCard = preload("res://scripts/views/expedition/formation/expedition_deploy_bench_card.gd")
const Specs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WASHI_TEX = Specs.WASHI_TEX
const WALNUT_TEX = Specs.WALNUT_TEX
const BAMBOO_TEX = Specs.BAMBOO_TEX
const HUD_INK = Specs.HUD_INK
const TRACK_INK = Specs.TRACK_INK
const BATTLE_CONTROL_SIZE := Vector2(60, 42)
const BATTLE_CONTROL_ICON_SIZE := 20
const BOTTOM_HUD_INSET := 12.0
const INSPECT_LEFT_INSET := 282.0
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const TugOfWarBar = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").TugOfWarBar
const AllyToken = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").AllyToken
const UnitInspectCard = preload("res://scripts/views/expedition/battle/expedition_hud_widgets.gd").UnitInspectCard


const STATUS_COPY_SIZE := 14
const TEAM_FLAG_SIZE := 24
static var _mist_cache: Dictionary = {}


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_mist_cache.clear()


static func _get_mist_veil(key: String, col: Color, peak_alpha: float) -> GradientTexture2D:
	if _mist_cache.has(key):
		return _mist_cache[key] as GradientTexture2D
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.56, 0.84, 1.0])
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, peak_alpha),
		Color(col.r, col.g, col.b, peak_alpha * 0.78),
		Color(col.r, col.g, col.b, peak_alpha * 0.26),
		Color(col.r, col.g, col.b, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.44)
	tex.fill_to = Vector2(1.0, 0.44)
	tex.width = 256
	tex.height = 64
	_mist_cache[key] = tex
	return tex


static func _build_hud(host: Control) -> void:
	host.hud = PanelContainer.new()
	host.hud.z_index = 2
	host.hud.mouse_filter = Control.MOUSE_FILTER_STOP
	host.hud.clip_contents = false
	# 无边框柔雾题眉：彻底废除生硬矩形纸盒，仅以边缘完全羽化的柔雾托底浮印关卡名与竹节战势丝线
	var hud_empty := StyleBoxEmpty.new()
	hud_empty.content_margin_left = 18.0
	hud_empty.content_margin_right = 18.0
	hud_empty.content_margin_top = 4.0
	hud_empty.content_margin_bottom = 4.0
	UI.set_panel_style(host.hud, hud_empty)
	host.hud.draw.connect(func():
		var hs: Vector2 = host.hud.size
		if hs.x < 10.0 or hs.y < 10.0:
			return
		var palette: Dictionary = host._hud_palette
		var dark_ui := bool(palette.get("dark", false))
		var mist_col: Color = palette.get("bg", Color("f4ede0"))
		var mist_key := "mist_%s_%s" % [mist_col.to_html(false), "d" if dark_ui else "l"]
		var peak := 0.78 if dark_ui else 0.66
		var mist_tex := _get_mist_veil(mist_key, mist_col, peak)
		host.hud.draw_texture_rect(mist_tex, Rect2(-68.0, -12.0, hs.x + 136.0, hs.y + 26.0), false)
		# 波次降临干刷朱金墨痕
		if host.wave_title != null and host.wave_title.visible:
			var streak_tex := _get_mist_veil("wave_streak_" + ("d" if dark_ui else "l"), Color("b83c2a") if not dark_ui else Color("d86b4e"), 0.34)
			host.hud.draw_texture_rect(streak_tex, Rect2(-24.0, 2.0, hs.x + 48.0, hs.y - 4.0), false)
		# 布阵期在关卡名下方轻缀一道两端渐隐的古金细笔丝线，替代厚重横条
		if host._is_deploying:
			var line_y := hs.y - 4.0
			var mid_x := hs.x * 0.5
			var gold_c := Color("d6b26a") if dark_ui else Color("9c7842")
			for seg in 20:
				var f := float(seg) / 20.0
				var seg_a := (1.0 - f) * (1.0 - f) * 0.55
				var dx := f * (hs.x * 0.34)
				var step_w := (hs.x * 0.34) / 20.0 + 0.5
				host.hud.draw_rect(Rect2(mid_x - dx - step_w, line_y, step_w, 1.0), Color(gold_c.r, gold_c.g, gold_c.b, seg_a))
				host.hud.draw_rect(Rect2(mid_x + dx, line_y, step_w, 1.0), Color(gold_c.r, gold_c.g, gold_c.b, seg_a))
			host.hud.draw_rect(Rect2(mid_x - 2.0, line_y - 0.5, 4.0, 2.0), Color(gold_c.r, gold_c.g, gold_c.b, 0.72)))
	host.hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	host.hud.offset_left = -Specs.BATTLE_HUD_WIDTH * 0.5
	host.hud.offset_right = Specs.BATTLE_HUD_WIDTH * 0.5
	host.hud.offset_top = Specs.TOP_STRIP_INSET
	host.hud.offset_bottom = Specs.TOP_STRIP_BOTTOM
	host.add_child(host.hud)
	var faces := Control.new()
	faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.hud.add_child(faces)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(col, 3)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	faces.add_child(col)
	host.hud_status_face = col
	host._hud_face = col

	var caption_frame := Control.new()
	caption_frame.custom_minimum_size.y = 26
	caption_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(caption_frame)

	# 顶部中央合体排版：「大号甲/乙风动军旗 + 关卡名」紧凑居中成一体，右翼从容承接波次与倒计时
	var stage_center := CenterContainer.new()
	stage_center.name = "StageTitleCenter"
	stage_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption_frame.add_child(stage_center)

	var title_cluster := HBoxContainer.new()
	title_cluster.name = "StageTitleCluster"
	title_cluster.set_meta("ui_text_icon_row", false)
	title_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_cluster.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(title_cluster, 7)
	stage_center.add_child(title_cluster)

	host.team_flag = UI.Icons.make_texture_rect(UIIcons.team_banner(0, TEAM_FLAG_SIZE), TEAM_FLAG_SIZE)
	host.team_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_cluster.add_child(host.team_flag)

	host.stage_label = host._paper_label(GameText.battle_ui("expedition_provider.stage_name"), STATUS_COPY_SIZE + 1, UI.INK)
	host.stage_label.add_theme_font_override("font", UI.Typography.HEADING)
	host.stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.stage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.stage_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.stage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_cluster.add_child(host.stage_label)

	var wave_right := HBoxContainer.new()
	wave_right.name = "WaveRightWing"
	wave_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_right.alignment = BoxContainer.ALIGNMENT_END
	UI.set_spacing(wave_right, 6)
	wave_right.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	wave_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wave_right.offset_left = -124.0
	wave_right.offset_right = 0.0
	wave_right.offset_top = -12.0
	wave_right.offset_bottom = 12.0
	caption_frame.add_child(wave_right)

	host.wave_back = _wave_arrow(host, -1)
	wave_right.add_child(host.wave_back)
	host.wave_label = host._paper_label("", 12, UI.MUTED)
	host.wave_label.add_theme_font_override("font", UI.Typography.HEADING)
	host.wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	host.wave_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.wave_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wave_right.add_child(host.wave_label)
	host.wave_forward = _wave_arrow(host, 1)
	wave_right.add_child(host.wave_forward)

	host.wave_countdown = host._paper_label("", 13, UI.INK)
	host.wave_countdown.name = "WaveCountdown"
	host.wave_countdown.custom_minimum_size.x = 76.0
	host.wave_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.wave_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	host.wave_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.wave_countdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.wave_countdown.hide()
	wave_right.add_child(host.wave_countdown)

	host.tug_of_war_bar = TugOfWarBar.new()
	host.tug_of_war_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(host.tug_of_war_bar)

	host.wave_bar = ProgressBar.new()
	host.wave_bar.custom_minimum_size = Vector2(280, 2)
	host.wave_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.wave_bar.show_percentage = false
	host.wave_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._wave_track = UI.flat_box({
		"bg_color": Color(TRACK_INK.r, TRACK_INK.g, TRACK_INK.b, 0.55),
		"corner_radius_top_left": 1, "corner_radius_top_right": 1,
		"corner_radius_bottom_left": 1, "corner_radius_bottom_right": 1,
	})
	host._wave_fill = UI.flat_box({
		"bg_color": Color("e0c28a", 0.90),
		"corner_radius_top_left": 1, "corner_radius_top_right": 1,
		"corner_radius_bottom_left": 1, "corner_radius_bottom_right": 1,
	})
	host.wave_bar.add_theme_stylebox_override("background", host._wave_track)
	host.wave_bar.add_theme_stylebox_override("fill", host._wave_fill)
	col.add_child(host.wave_bar)

	host.roster_label = _hud_label(host, "", 11, Color("e6d8bd"))
	host.roster_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.roster_label.mouse_filter = Control.MOUSE_FILTER_PASS
	host.roster_label.visible = false
	col.add_child(host.roster_label)

	host.battle_notice = host._paper_label("", 12, UI.INK)
	host.battle_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.battle_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	host.battle_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.battle_notice.add_theme_stylebox_override("normal", _whisper_pill(host))
	host.battle_notice.hide()
	host.battle_notice.z_index = 4
	host.add_child(host.battle_notice)
	host.battle_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	host.battle_notice.offset_left = 240
	host.battle_notice.offset_right = -240
	host.battle_notice.offset_top = Specs.TOP_STRIP_BOTTOM + 4
	host.battle_notice.offset_bottom = host.battle_notice.offset_top + 26

	# 保留空 controls_bar 占位供旧查询安全兼容，彻底废除顶栏悬停 6 按钮覆盖切换。
	var btn_row := HBoxContainer.new()
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_row.visible = false
	faces.add_child(btn_row)
	host.controls_bar = btn_row

	host.wave_title = host._paper_label("", 18, UI.SEAL)
	UI.Typography.apply(host.wave_title, &"heading")
	host.wave_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.wave_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.wave_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.wave_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	faces.add_child(host.wave_title)
	host.wave_title.hide()

	host._wave_notice_timer = Timer.new()
	host._wave_notice_timer.one_shot = true
	host._wave_notice_timer.wait_time = 0.68
	host._wave_notice_timer.timeout.connect(_clear_wave_notice.bind(host))
	host.add_child(host._wave_notice_timer)

	# ── 左上角极简器物：平时仅露单枚「卷角舆图」，双队并行时悬停滑出迷你风动军旗 ──
	host.corner_left_dock = Control.new()
	host.corner_left_dock.name = "BattleCornerLeft"
	host.corner_left_dock.z_index = 4
	host.corner_left_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.corner_left_dock.clip_contents = false
	host.corner_left_dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	host.corner_left_dock.offset_left = 14
	host.corner_left_dock.offset_top = 10
	host.corner_left_dock.offset_right = 214
	host.corner_left_dock.offset_bottom = 54
	host.corner_left_dock.visible = false
	host.add_child(host.corner_left_dock)

	host.corner_left_row = HBoxContainer.new()
	host.corner_left_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.corner_left_row.clip_contents = false
	UI.set_spacing(host.corner_left_row, 6)
	host.corner_left_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.corner_left_dock.add_child(host.corner_left_row)

	host.map_button = _battle_artifact("BattleMapScroll", "map_scroll_corner", "normal", GameText.battle_ui("expedition.return_map"), Vector2(108, 42))
	host.map_button.whisper_text = ""
	host.map_button.pressed.connect(func():
		host.sound_requested.emit("paper", -16.5)
		if host._is_deploying:
			host.deployment_cancel_requested.emit()
		else:
			host.battle_view_requested.emit(-1))
	host.corner_left_row.add_child(host.map_button)

	host.team_drawer_row = HBoxContainer.new()
	host.team_drawer_row.name = "TeamDrawerRow"
	host.team_drawer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.team_drawer_row.clip_contents = false
	UI.set_spacing(host.team_drawer_row, 4)
	host.team_drawer_row.visible = false
	host.corner_left_row.add_child(host.team_drawer_row)

	for index in range(2):
		var team_button := _battle_artifact("BattleTeamFlag%d" % index, "mini_team_flag", "%d|idle" % index, Glossary.team_name(index), Vector2(38, 42))
		team_button.whisper_above = false
		team_button.icon = UIIcons.team_banner(index, BATTLE_CONTROL_ICON_SIZE)
		team_button.visible = false
		team_button.pressed.connect(func():
			if team_button is ArtifactBtn:
				(team_button as ArtifactBtn).trigger_impact(Color("e66248") if index == 0 else Color("68b4e4"))
			host.sound_requested.emit("banner_flutter", -16.0)
			host.battle_view_requested.emit(index))
		host.command_team_buttons.append(team_button)
		host.team_drawer_row.add_child(team_button)

	# ── 右上角极简器物：平时仅露单枚「漆木军配团扇」，悬停/点击/暂停/鸣金时向左滑出器物排 ──
	host.corner_right_dock = Control.new()
	host.corner_right_dock.name = "BattleCornerRight"
	host.corner_right_dock.z_index = 4
	host.corner_right_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.corner_right_dock.clip_contents = false
	host.corner_right_dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	host.corner_right_dock.offset_left = -302
	host.corner_right_dock.offset_top = 10
	host.corner_right_dock.offset_right = -14
	host.corner_right_dock.offset_bottom = 54
	host.corner_right_dock.visible = false
	host.add_child(host.corner_right_dock)

	host.corner_right_row = HBoxContainer.new()
	host.corner_right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.corner_right_row.clip_contents = false
	host.corner_right_row.alignment = BoxContainer.ALIGNMENT_END
	UI.set_spacing(host.corner_right_row, 6)
	host.corner_right_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.corner_right_dock.add_child(host.corner_right_row)

	host.command_drawer_row = HBoxContainer.new()
	host.command_drawer_row.name = "CommandDrawerRow"
	host.command_drawer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.command_drawer_row.clip_contents = false
	host.command_drawer_row.alignment = BoxContainer.ALIGNMENT_END
	UI.set_spacing(host.command_drawer_row, 6)
	host.command_drawer_row.visible = false
	host.corner_right_row.add_child(host.command_drawer_row)

	host.reset_cam_button = _battle_artifact("BattleResetCam", "wooden_reset_peg", "normal", GameText.battle_ui("expedition_battle_hud.build_hud.host_reset_cam_button_text"), Vector2(40, 42))
	host.reset_cam_button.whisper_above = false
	host.reset_cam_button.disabled = true
	host.reset_cam_button.visible = false
	host.reset_cam_button.pressed.connect(func():
		host.sound_requested.emit("wood", -16.0)
		if host._is_deploying:
			host.deployment_reset_requested.emit()
		else:
			host.battle_view.reset_camera())
	host.command_drawer_row.add_child(host.reset_cam_button)

	host.speed_button = _battle_artifact("BattleHourglass", "bronze_hourglass", "1x", "1×", Vector2(42, 42))
	host.speed_button.whisper_above = false
	host.speed_button.pressed.connect(func():
		if host.speed_button is ArtifactBtn:
			(host.speed_button as ArtifactBtn).trigger_flip()
		host.sound_requested.emit("hourglass_flip", -16.0)
		host.speed_requested.emit(1.0 if host._current_speed >= 1.5 else 2.0))
	host.command_drawer_row.add_child(host.speed_button)

	host.pause_redeploy_button = _battle_artifact("BattlePauseRedeploy", "shogi_redeploy", "normal", GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_redeploy_button"), Vector2(42, 42))
	host.pause_redeploy_button.whisper_above = false
	host.pause_redeploy_button.visible = false
	host.pause_redeploy_button.pressed.connect(func():
		host.sound_requested.emit("wood", -15.5)
		host.redeploy_requested.emit())
	host.command_drawer_row.add_child(host.pause_redeploy_button)

	host.pause_button = _battle_artifact("BattleClappers", "hyoshigi_clappers", "play", GameText.battle_ui("expedition_battle_hud.build_hud.host_pause_button_text"), Vector2(44, 42))
	host.pause_button.whisper_above = false
	host.pause_button.pressed.connect(func():
		if host.pause_button is ArtifactBtn:
			(host.pause_button as ArtifactBtn).trigger_impact(Color("f0c868"))
		host.sound_requested.emit("clapper_pause", -15.5)
		host.pause_toggled.emit())
	host.command_drawer_row.add_child(host.pause_button)

	host.abort_button = _battle_artifact("BattlePrimaryArtifact", "bronze_gong", "calm", GameText.battle_ui("expedition_provider.request_stage_4"), Vector2(44, 42))
	host.abort_button.whisper_above = false
	host.abort_button.focus_mode = Control.FOCUS_ALL
	host.abort_button.pressed.connect(host._on_primary_command_pressed)
	host.abort_button.hover_entered_audio.connect(func(kind: String):
		if kind == "wakizashi_stand":
			host.sound_requested.emit("blade_hover", -21.5))
	host.command_drawer_row.add_child(host.abort_button)
	host.deploy_action_button = host.abort_button

	host.gunbai_button = _battle_artifact("BattleGunbaiFan", "gunbai_fan", "calm", GameText.battle_ui("expedition_artifacts.gunbai_open"), Vector2(44, 42))
	host.gunbai_button.whisper_above = false
	host.gunbai_button.pressed.connect(host.toggle_command_drawer)
	host.corner_right_row.add_child(host.gunbai_button)

	# ── 战前布阵右下角：深胡桃木刀架 · 漆鞘短刀（悬停微拔泛寒光，点击拔刃掠刀弧开战）──
	host.deploy_action_dock = Control.new()
	host.deploy_action_dock.name = "DeployActionDock"
	host.deploy_action_dock.z_index = 4
	host.deploy_action_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.deploy_action_dock.clip_contents = false
	host.deploy_action_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	host.deploy_action_dock.offset_left = -114
	host.deploy_action_dock.offset_right = -18
	host.deploy_action_dock.offset_top = -80
	host.deploy_action_dock.offset_bottom = -16
	host.deploy_action_dock.visible = false
	host.add_child(host.deploy_action_dock)

	# 左下我方队伍命牌条（清爽实战版：64×74 暖和纸浮牌，点击跟镜并定格右下信息卡）
	var ally_dock  := MarginContainer.new()
	ally_dock.name = "AllySquadDock"
	ally_dock.z_index = 2
	ally_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ally_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ally_dock.offset_left = 14
	ally_dock.offset_bottom = -BOTTOM_HUD_INSET
	ally_dock.offset_top = -88
	ally_dock.offset_right = 460
	host.add_child(ally_dock)
	host.ally_strip = HBoxContainer.new()
	host.ally_strip.name = "AllySquadStrip"
	host.ally_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(host.ally_strip, 8)
	host.ally_strip.visible = false
	ally_dock.add_child(host.ally_strip)

	# 单位信息卡与队伍命牌、备战席共用底边，并随侧栏淡入淡出。
	host.inspect_dock = Control.new()
	host.inspect_dock.name = "UnitInspectDock"
	host.inspect_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(host.inspect_dock)
	host.inspect_dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.unit_inspect_card = UnitInspectCard.new(host._library)
	host.inspect_dock.add_child(host.unit_inspect_card)
	host.unit_inspect_card.z_index = 3
	host.unit_inspect_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	host.unit_inspect_card.offset_left = -INSPECT_LEFT_INSET
	host.unit_inspect_card.offset_right = -14
	host.unit_inspect_card.offset_top = -BOTTOM_HUD_INSET - host.unit_inspect_card.custom_minimum_size.y
	host.unit_inspect_card.offset_bottom = -BOTTOM_HUD_INSET

	# 可观察暂歇态氛围层：仅极淡暖墨压色，绝不拦截鼠标（暂停期间可自由悬停单位、缩放与拖镜观战）
	host.pause_scrim = ColorRect.new()
	host.pause_scrim.z_index = 1
	host.pause_scrim.color = Color("1b140e", 0.10)
	host.pause_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.pause_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.pause_scrim.visible = false
	host.add_child(host.pause_scrim)

	# 保留静默 pause_banner/pause_resume_button 供外部引用兼容（视觉由右上拍子木 + 调阵木驹无缝承接）
	host.pause_banner = PanelContainer.new()
	host.pause_banner.visible = false
	host.pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(host.pause_banner)
	host.pause_resume_button = Button.new()
	UI.set_copy(host.pause_resume_button, GameText.battle_ui("expedition_battle_hud.build_hud.host_pause_resume_button_text"))
	host.pause_resume_button.visible = false
	host.pause_resume_button.pressed.connect(func(): host.pause_toggled.emit())
	host.pause_banner.add_child(host.pause_resume_button)

	# 战前布阵底部保留点将长栏与地形提示。
	host.deploy_dock = MarginContainer.new()
	host.deploy_dock.name = "DeployBarDock"
	host.deploy_dock.z_index = 3
	host.deploy_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.deploy_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	host.deploy_dock.offset_left = 18
	host.deploy_dock.offset_right = -18
	host.deploy_dock.offset_top = -110
	host.deploy_dock.offset_bottom = -BOTTOM_HUD_INSET
	host.deploy_dock.visible = false
	host.add_child(host.deploy_dock)
	var bench_center := CenterContainer.new()
	bench_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bench_center.size_flags_vertical = Control.SIZE_SHRINK_END
	host.deploy_dock.add_child(bench_center)
	host.deploy_hint_label = _hud_label(host, "", 11, Color("f0e2c4"))
	host.deploy_hint_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	host.deploy_hint_label.size_flags_vertical = Control.SIZE_SHRINK_END
	host.deploy_hint_label.add_theme_stylebox_override("normal", UI.flat_box({
		"bg_color": Color("2a1f17", 0.78),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 8, "content_margin_right": 8,
		"content_margin_top": 3, "content_margin_bottom": 3,
	}))
	host.deploy_hint_label.visible = false
	host.deploy_dock.add_child(host.deploy_hint_label)

	# 居中深胡桃木漆案点将长栏：上方完全透明让备战英雄立于实景空气中，底部为沉稳精雕深胡桃木矮案与暖光嵌槽！
	host.deploy_bench_panel = PanelContainer.new()
	host.deploy_bench_panel.name = "DeployBenchTray"
	host.deploy_bench_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	host.deploy_bench_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	var rail_margin  := StyleBoxEmpty.new()
	rail_margin.content_margin_left = 18.0
	rail_margin.content_margin_right = 18.0
	rail_margin.content_margin_top = 0.0
	rail_margin.content_margin_bottom = 4.0
	UI.set_panel_style(host.deploy_bench_panel, rail_margin)
	host.deploy_bench_panel.draw.connect(func():
		var s: Vector2 = host.deploy_bench_panel.size
		if s.x < 40.0 or s.y < 28.0:
			return
		var plank_y: float = s.y - 28.0
		var plank_h := 24.0
		# 柔和接地深木影
		host.deploy_bench_panel.draw_rect(Rect2(6.0, plank_y + plank_h, s.x - 12.0, 5.0), Color(0.06, 0.04, 0.02, 0.36))
		host.deploy_bench_panel.draw_rect(Rect2(12.0, plank_y + plank_h + 2.0, s.x - 24.0, 3.0), Color(0.04, 0.02, 0.01, 0.24))
		# 深胡桃木漆案主体（上斜受光面 + 深胡桃木立面 + 真实木纹）
		host.deploy_bench_panel.draw_rect(Rect2(4.0, plank_y, s.x - 8.0, 5.0), Color("4d3726", 0.96))
		host.deploy_bench_panel.draw_rect(Rect2(2.0, plank_y + 5.0, s.x - 4.0, plank_h - 5.0), Color("2e2017", 0.96))
		host.deploy_bench_panel.draw_texture_rect(WALNUT_TEX, Rect2(4.0, plank_y + 1.0, s.x - 8.0, plank_h - 2.0), true, Color(0.76, 0.62, 0.46, 0.44))
		# 顶沿暖琥珀日光高光线与底沿深木收边
		host.deploy_bench_panel.draw_rect(Rect2(6.0, plank_y, s.x - 12.0, 1.5), Color("b89162", 0.72))
		host.deploy_bench_panel.draw_rect(Rect2(4.0, plank_y + plank_h - 2.0, s.x - 8.0, 2.0), Color("160e09", 0.78))
		# 左右精雕深木榫端头 + 古铜小铆钉
		host.deploy_bench_panel.draw_rect(Rect2(0.0, plank_y + 2.0, 4.0, plank_h - 3.0), Color("5e442f", 0.96))
		host.deploy_bench_panel.draw_rect(Rect2(s.x - 4.0, plank_y + 2.0, 4.0, plank_h - 3.0), Color("3c2a1d", 0.96))
		host.deploy_bench_panel.draw_rect(Rect2(8.0, plank_y + 11.0, 2.0, 2.0), Color("d9b36c", 0.78))
		host.deploy_bench_panel.draw_rect(Rect2(s.x - 10.0, plank_y + 11.0, 2.0, 2.0), Color("d9b36c", 0.78)))
	bench_center.add_child(host.deploy_bench_panel)
	var bench_scroll := ScrollContainer.new()
	bench_scroll.name = "BenchScroll"
	bench_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.deploy_bench_panel.add_child(bench_scroll)
	var bench_shell  := HBoxContainer.new()
	bench_shell.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(bench_shell, 8)
	bench_scroll.add_child(bench_shell)
	# 布阵重置木旋钮自然嵌于深胡桃木漆案最左端
	host.deploy_reset_button = _battle_artifact("DeployResetPeg", "wooden_reset_peg", "normal", GameText.battle_ui("expedition_battle_hud.build_hud.host_deploy_reset_button_text"), Vector2(26, 22))
	host.deploy_reset_button.pixel_scale = 0.60
	host.deploy_reset_button.size_flags_vertical = Control.SIZE_SHRINK_END
	host.deploy_reset_button.pressed.connect(func():
		if host.deploy_reset_button is ArtifactBtn:
			(host.deploy_reset_button as ArtifactBtn).trigger_impact(Color("e6c28e"))
		host.sound_requested.emit("wood", -15.5)
		host.deployment_reset_requested.emit())
	bench_shell.add_child(host.deploy_reset_button)
	host.deploy_budget_label = host._paper_label("", 11, Color("ecdab6"))
	host.deploy_budget_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.deploy_budget_label.size_flags_vertical = Control.SIZE_SHRINK_END
	host.deploy_budget_label.custom_minimum_size = Vector2(0, 22)
	host.deploy_budget_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.deploy_budget_label.mouse_filter = Control.MOUSE_FILTER_PASS
	host.deploy_budget_label.visible = false
	bench_shell.add_child(host.deploy_budget_label)
	host.deploy_bench_row = HBoxContainer.new()
	host.deploy_bench_row.name = "DeployBenchRow"
	UI.set_spacing(host.deploy_bench_row, 8)
	bench_shell.add_child(host.deploy_bench_row)
	host.deploy_bench_empty = host._paper_label(GameText.battle_ui("expedition_battle_hud.build_hud.host_deploy_bench_empty"), 11, Color("c8b798"))
	host.deploy_bench_empty.size_flags_vertical = Control.SIZE_SHRINK_END
	host.deploy_bench_empty.custom_minimum_size = Vector2(0, 22)
	host.deploy_bench_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.deploy_bench_empty.mouse_filter = Control.MOUSE_FILTER_PASS
	host.deploy_bench_empty.visible = false
	bench_shell.add_child(host.deploy_bench_empty)

	# Keep the centered bench clear of the card (and float the Wakizashi stand smoothly above the card when pinned).
	var layout_bench := func():
		var shell_width := bench_shell.get_combined_minimum_size().x
		var rail_width := rail_margin.get_minimum_size().x
		var inspect_left := host.size.x - INSPECT_LEFT_INSET
		var centered_right := (host.size.x + shell_width + rail_width) * 0.5
		var reserve: bool = host.unit_inspect_card.visible and centered_right > inspect_left - BOTTOM_HUD_INSET
		var right_inset := INSPECT_LEFT_INSET + BOTTOM_HUD_INSET if reserve else 124.0
		host.deploy_dock.offset_right = -right_inset
		var available := maxf(0.0, host.size.x - host.deploy_dock.offset_left - right_inset - rail_width)
		bench_scroll.custom_minimum_size.x = minf(shell_width, available)
		if host.deploy_action_dock != null:
			var blade_bottom := -126.0 if host.unit_inspect_card.visible else -16.0
			host.deploy_action_dock.offset_bottom = blade_bottom
			host.deploy_action_dock.offset_top = blade_bottom - 64.0
	host.resized.connect(layout_bench)
	host.unit_inspect_card.visibility_changed.connect(layout_bench)
	bench_shell.minimum_size_changed.connect(layout_bench)
	layout_bench.call()

	# 战前非法落格轻提示条（无弹窗打断）
	host.deploy_feedback_pill = PanelContainer.new()
	host.deploy_feedback_pill.z_index = 4
	host.deploy_feedback_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_panel_style(host.deploy_feedback_pill, _whisper_pill(host))
	host.deploy_feedback_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	host.deploy_feedback_pill.offset_left = -150
	host.deploy_feedback_pill.offset_right = 150
	host.deploy_feedback_pill.offset_top = -134
	host.deploy_feedback_pill.offset_bottom = -108
	host.deploy_feedback_pill.visible = false
	host.add_child(host.deploy_feedback_pill)
	host.deploy_feedback_label = host._paper_label("", 11, UI.SEAL)
	host.deploy_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.deploy_feedback_pill.add_child(host.deploy_feedback_label)

	host.hud.visible = false
	host.controls_bar.visible = false
	host.abort_button.visible = false
	_apply_battle_palette(host, {})


static func _sync_camera_reset_state(host: Control) -> void:
	if host.reset_cam_button != null:
		var cam_offset: bool = host.battle_view.is_camera_offset()
		host.reset_cam_button.disabled = not host._is_deploying and not cam_offset
		host.reset_cam_button.visible = (not host._is_deploying) and cam_offset and host.command_menu_available


static func _clear_ally_strip(host: Control) -> void:
	host._ally_tokens.clear()
	if host.ally_strip != null:
		for child in host.ally_strip.get_children():
			child.queue_free()
		host.ally_strip.visible = false


static func _sync_ally_strip(host: Control, units: Array, live: bool) -> void:
	if host.ally_strip == null:
		return
	if not live:
		host.ally_strip.visible = false
		return
	var allies: Array[Dictionary] = []
	for u in units:
		if u is Dictionary and String(u.get("team", "")) == "red":
			allies.append(u)
	host.ally_strip.visible = not allies.is_empty()
	if allies.is_empty():
		return
	var seen_ids  := {}
	for u in allies:
		var uid  := str(u.get("id", ""))
		var vis  := str(u.get("visual", ""))
		if uid.is_empty() or vis.is_empty():
			continue
		seen_ids[uid] = true
		var tok: AllyToken = host._ally_tokens.get(uid)
		if tok == null or not is_instance_valid(tok) or tok.visual_id != vis:
			if tok != null and is_instance_valid(tok):
				tok.queue_free()
			tok = AllyToken.new(host._library, uid, vis)
			tok.hovered_changed.connect(func(id: String, entered: bool):
				if host.battle_view != null and host.battle_view.has_method("set_focused_unit"):
					host.battle_view.set_focused_unit(id if entered else ""))
			tok.focus_requested.connect(func(id: String):
				if host.battle_view != null and host.battle_view.has_method("focus_unit"):
					host.battle_view.focus_unit(id))
			tok.damaged.connect(func(_id: String): host._wake_ally_strip())
			host.ally_strip.add_child(tok)
			host._ally_tokens[uid] = tok
		var uname  = _resolve_unit_name(host, u, host._last_snapshot)
		tok.update_unit(float(u.get("hp", 0.0)), float(u.get("max_hp", 1.0)), uname, host._motion_enabled)
	for stale_id in host._ally_tokens.keys():
		if not seen_ids.has(stale_id):
			var stale: Node = host._ally_tokens[stale_id]
			if is_instance_valid(stale):
				stale.queue_free()
			host._ally_tokens.erase(stale_id)


static func _resolve_unit_name(host: Control, unit: Dictionary, snap: Dictionary) -> String:
	var uname  := str(unit.get("name", ""))
	if uname.is_empty():
		var ally_names: Dictionary = snap.get("ally_names", {})
		uname = str(ally_names.get(str(unit.get("id", "")), ""))
	if uname.is_empty() and bool(unit.get("boss", false)):
		uname = str(snap.get("boss_title", ""))
	if uname.is_empty():
		uname = host._library.title(str(unit.get("visual", "")))
	return uname


static func _hide_inspect_card(host: Control, immediate := false) -> void:
	if host.unit_inspect_card == null:
		return
	host._inspect_visible = false
	if host._inspect_tween != null:
		host._inspect_tween.kill()
		host._inspect_tween = null
	if immediate or not host._motion_enabled or not host.is_inside_tree():
		host.unit_inspect_card.visible = false
		host.unit_inspect_card.modulate.a = 0.0
		return
	host._inspect_tween = TweenSlots.restart_tween(host, &"inspect_tween")
	host._inspect_tween.tween_property(host.unit_inspect_card, "modulate:a", 0.0, 0.10)
	host._inspect_tween.tween_callback(func():
		if is_instance_valid(host.unit_inspect_card) and not host._inspect_visible:
			host.unit_inspect_card.visible = false)


static func _refresh_inspect_card(host: Control) -> void:
	if host.unit_inspect_card == null or host._last_snapshot.is_empty() or host._settling:
		_hide_inspect_card(host, true)
		return
	var settlement: Dictionary = host._last_snapshot.get("settlement", {})
	if not settlement.is_empty():
		_hide_inspect_card(host, true)
		return
	var units: Array = host._last_snapshot.get("units", [])
	if units.is_empty():
		_hide_inspect_card(host, true)
		return
	var by_id  := {}
	for u in units:
		if u is Dictionary:
			by_id[str(u.get("id", ""))] = u
	var pinned_id  := String(host.battle_view.get_pinned_unit()) if (host.battle_view != null and host.battle_view.has_method("get_pinned_unit")) else ""
	if not pinned_id.is_empty() and not by_id.has(pinned_id):
		if host.battle_view != null and host.battle_view.has_method("set_pinned_unit"):
			host.battle_view.set_pinned_unit("")
		pinned_id = ""
	if pinned_id.is_empty():
		_hide_inspect_card(host, false)
		return
	var unit: Dictionary = by_id[pinned_id]
	var unit_name := _resolve_unit_name(host, unit, host._last_snapshot)
	(host.unit_inspect_card as UnitInspectCard).update_unit(unit, unit_name)
	if not host._inspect_visible:
		host._inspect_visible = true
		if host._inspect_tween != null:
			host._inspect_tween.kill()
			host._inspect_tween = null
		host.unit_inspect_card.visible = true
		if host._motion_enabled and host.is_inside_tree():
			host._inspect_tween = TweenSlots.restart_tween(host, &"inspect_tween")
			host._inspect_tween.tween_property(host.unit_inspect_card, "modulate:a", 1.0, 0.12)
		else:
			host.unit_inspect_card.modulate.a = 1.0


static func _present_hud_face(host: Control, immediate := false) -> void:
	# 顶部中央永保纯净竹节战势条 / 首领血条（仅在波次到达瞬间短暂切换为「第 X 波」水墨宣告，绝不再翻成 6 按钮工具栏！）
	var next: Control = host.hud_status_face
	if not host._wave_notice_timer.is_stopped():
		next = host.wave_title
	if next == host._hud_face and not immediate:
		return
	host._hud_face = next

	var faces: Array[Control] = [host.hud_status_face, host.wave_title]
	host.controls_bar.visible = false
	TweenSlots.kill_tween(host, &"hud_face")
	if immediate or not host._motion_enabled or not host.hud.is_visible_in_tree() or not host.get_window().visible:
		_finish_hud_swap(faces, next)
		host.hud.queue_redraw()
		return

	var tween := TweenSlots.restart_tween(host, &"hud_face").set_parallel(true)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for face in faces:
		if face == next:
			if not face.visible:
				face.modulate.a = 0.0
				face.show()
			tween.tween_property(face, "modulate:a", 1.0, 0.14)
		elif face.visible:
			tween.tween_property(face, "modulate:a", 0.0, 0.09)
	host.hud.queue_redraw()
	tween.chain().tween_callback(func():
		_finish_hud_swap(faces, next)
		if is_instance_valid(host) and is_instance_valid(host.hud):
			host.hud.queue_redraw())


static func _finish_hud_swap(faces: Array[Control], active: Control) -> void:
	for face in faces:
		face.visible = face == active
		face.modulate.a = 1.0 if face == active else 0.0


static func _clear_wave_notice(host: Control, immediate := false) -> void:
	host._wave_notice_timer.stop()
	_present_hud_face(host, immediate)


static func _reset_wave_highlight(host: Control) -> void:
	if host._wave_tween != null:
		host._wave_tween.kill()
		host._wave_tween = null
	host._wave_track.bg_color = Color(TRACK_INK.r, TRACK_INK.g, TRACK_INK.b, 0.55)


static func _highlight_wave(host: Control) -> void:
	_reset_wave_highlight(host)
	host._wave_track.bg_color = Color("d8a95d")
	host._wave_tween = TweenSlots.restart_tween(host, &"wave_tween")
	host._wave_tween.tween_property(host._wave_track, "bg_color", Color(TRACK_INK.r, TRACK_INK.g, TRACK_INK.b, 0.55), 0.48)


static func _on_wave_arrived(host: Control) -> void:
	_highlight_wave(host)


static func _hud_label(host: Control, text: String, font_size: int, color: Color) -> Label:
	var label  = host._label(text, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.set_ink(label, color)
	label.add_theme_color_override("font_outline_color", HUD_INK)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_shadow_color", Color("1f181295"))
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_offset_x", 0)
	return label


static func _sync_deploy_bench(host: Control, snapshot: Dictionary) -> void:
	if host.deploy_bench_row == null:
		return
	var bench: Array = snapshot.get("bench_members", [])
	var cost  := int(snapshot.get("party_cost", 0))
	var budget  := int(snapshot.get("party_budget", 0))
	if host.deploy_budget_label != null:
		host.deploy_budget_label.visible = budget > 0
		UI.set_copy(host.deploy_budget_label, "%d/%d" % [cost, budget])
	var sig  := JSON.stringify([bench, host._motion_enabled])
	if sig == host._bench_sig:
		return
	host._bench_sig = sig
	for child in host.deploy_bench_row.get_children():
		child.queue_free()
	for entry in bench:
		if not entry is Dictionary:
			continue
		var card  := DeployBenchCard.new(host._library, entry, host._motion_enabled)
		card.fixed_requested.connect(func(hid: String): host.deployment_fixed_requested.emit(hid))
		card.quick_deploy_requested.connect(func(hid: String):
			host.sound_requested.emit("plaque_tap", -15.0)
			host.deployment_bench_quick_requested.emit(hid))
		card.locate_requested.connect(func(hid: String):
			host.sound_requested.emit("plaque_tap", -17.5)
			if host.battle_view != null:
				for unit in host._last_snapshot.get("units", []):
					if unit is Dictionary and String(unit.get("team", "")) == "red" and String(unit.get("hero_id", "")) == hid:
						host.battle_view.set_pinned_unit(String(unit.get("id", "")))
						break)
		host.deploy_bench_row.add_child(card)
	var has_bench  := not bench.is_empty()
	host.deploy_bench_row.visible = has_bench
	if host.deploy_bench_empty != null:
		host.deploy_bench_empty.visible = not has_bench


static func _wave_arrow(host: Control, direction: int) -> Button:
	var arrow := Button.new()
	arrow.name = "PreviousWave" if direction < 0 else "NextWave"
	arrow.flat = true
	arrow.custom_minimum_size = Vector2(26, 24)
	arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	arrow.accessibility_name = GameText.battle_ui("expedition_battle_hud.previous_wave" if direction < 0 else "expedition_battle_hud.next_wave")
	UI.set_copy(arrow, "‹" if direction < 0 else "›")
	UI.set_ink(arrow, UI.INK)
	arrow.pressed.connect(func(): host.deployment_wave_requested.emit(direction))
	arrow.hide()
	return arrow


static func _set_deploy_commands(host: Control, deploying: bool) -> void:
	if deploying == host._is_deploying:
		return
	host._disarm_retreat()
	host._is_deploying = deploying
	UI.set_copy(host.map_button, GameText.battle_ui("expedition_provider.request_stage_3" if deploying else "expedition.return_map"))
	host.map_button.accessibility_name = host.map_button.text
	UI.set_copy(host.reset_cam_button, GameText.battle_ui("expedition_battle_hud.build_hud.host_deploy_reset_button_text") if deploying else GameText.battle_ui("expedition_battle_hud.build_hud.host_reset_cam_button_text"))
	host.pause_button.disabled = deploying
	host.abort_button.disabled = false
	var art_abort := host.abort_button as ArtifactBtn
	if deploying:
		UI.set_copy(host.pause_button, GameText.battle_ui("expedition_battle_hud.build_hud.host_pause_button_text"))
		UI.set_copy(host.abort_button, GameText.battle_ui("expedition_battle_hud.build_hud.host_deploy_start_button_text"))
		if host.deploy_action_dock != null and host.abort_button.get_parent() != host.deploy_action_dock:
			host.abort_button.reparent(host.deploy_action_dock, false)
			host.abort_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if art_abort != null:
			art_abort.custom_minimum_size = Vector2(96, 64)
			art_abort.configure("wakizashi_stand", "normal", GameText.battle_ui("expedition_artifacts.blade_deploy"), "", 1.0)
			art_abort.whisper_above = true
			art_abort.set_armed(false)
	else:
		UI.set_copy(host.abort_button, GameText.battle_ui("expedition_provider.request_stage_4"))
		if host.command_drawer_row != null and host.abort_button.get_parent() != host.command_drawer_row:
			host.abort_button.reparent(host.command_drawer_row, false)
			host.command_drawer_row.move_child(host.abort_button, -1)
		host.abort_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		if art_abort != null:
			art_abort.custom_minimum_size = Vector2(44, 42)
			art_abort.configure("bronze_gong", "calm", GameText.battle_ui("expedition_provider.request_stage_4"), "", 1.0)
			art_abort.whisper_above = false
			art_abort.set_armed(false)
		host.abort_button.reset_size()
		if host.command_drawer_row != null:
			host.command_drawer_row.queue_sort()
	UI.button_icon(host.abort_button, "start" if deploying else "retreat", BATTLE_CONTROL_ICON_SIZE)
	_set_battle_control_ink(host, host.abort_button, deploying)
	if host.hud != null:
		host.hud.queue_redraw()


static func _sync_playback_speed(host: Control, snapshot: Dictionary) -> void:
	host.speed_button.disabled = bool(snapshot.get("background", false))
	host._current_speed = float(snapshot.get("playback_speed", host._current_speed))
	var fast: bool = host._current_speed >= 1.5
	var txt := "2×" if fast else "1×"
	UI.set_copy(host.speed_button, txt)
	if host.speed_button is ArtifactBtn:
		var art := host.speed_button as ArtifactBtn
		art.set_variant("2x" if fast else "1x")
		art.whisper_text = txt
	else:
		UI.set_ink(host.speed_button, _action_accent(host) if fast else host._hud_palette.ink)
	host._sync_gunbai_visual()


static func _sync_team_health(host: Control, snapshot: Dictionary) -> void:
	var ally_hp  := 0.0
	var enemy_hp  := 0.0
	var has_boss  := false
	var boss_hp  := 0.0
	var boss_max_hp  := 0.0
	for unit in snapshot.get("units", []):
		if not unit is Dictionary:
			continue
		var hp  := maxf(0.0, float(unit.get("hp", 0.0)))
		var team  := String(unit.get("team", "red"))
		if team == "red":
			ally_hp += hp
		else:
			enemy_hp += hp
			if bool(unit.get("boss", false)):
				has_boss = true
				boss_hp += hp
				boss_max_hp += maxf(1.0, float(unit.get("max_hp", 1.0)))

	var is_duel := bool(snapshot.get("duel", false)) or has_boss

	if host.tug_of_war_bar is TugOfWarBar:
		var bar  := host.tug_of_war_bar as TugOfWarBar
		bar.set_momentum(ally_hp, enemy_hp, is_duel)
		bar.set_boss_health(has_boss and boss_max_hp > 0.0, boss_hp, boss_max_hp)


static func _update_hud(host: Control, snapshot: Dictionary, previous: Dictionary) -> void:
	if _stable_combat_layout(host, snapshot, previous):
		if not _same_health(snapshot.units, previous.units):
			_sync_team_health(host, snapshot)
			_sync_ally_strip(host, snapshot.units, true)
			if not snapshot.units.is_empty():
				host._saw_combat = host.is_visible_in_tree() and host.get_window().visible
		host.wave_bar.value = clampf(float(snapshot.get("progress", 0.0)), 0.0, 1.0) * 100.0
		_sync_camera_reset_state(host)
		return
	_apply_battle_palette(host, snapshot.get("map", {}))
	var expedition_team := int(snapshot.get("team", 0))
	host.team_flag.texture = UIIcons.team_banner(expedition_team, TEAM_FLAG_SIZE)
	host.team_flag.accessibility_name = Glossary.team_name(expedition_team)
	var deploying  := String(snapshot.get("phase", "")) == "deploy"
	var phase_changed: bool = deploying != host._is_deploying
	_set_deploy_commands(host, deploying)
	_sync_playback_speed(host, snapshot)
	var waves  := maxi(1, int(snapshot.get("waves", 1)))
	var wave  := clampi(int(snapshot.get("wave", 0)) + 1, 1, waves)
	var browse: bool = deploying and waves > 1 and snapshot.has("bench_members")
	host.wave_back.visible = browse
	host.wave_forward.visible = browse
	var title  := str(snapshot.get("stage_name", ""))
	if title.is_empty():
		title = CopyFormat.split_meta(str(snapshot.get("settlement", {}).get("stage", "")))[-1]
	UI.set_copy(host.stage_label, title if not title.is_empty() else str(snapshot.get("map", {}).get("name", GameText.battle_ui("expedition_provider.stage_name"))))
	if deploying:
		if host._settling:
			host._reset_ending()
		host._saw_combat = false
		var pcount  := int(snapshot.get("party_count", 0))
		if not snapshot.has("party_count"):
			for unit in snapshot.get("units", []):
				if unit is Dictionary and String(unit.get("team", "")) == "red" and float(unit.get("hp", 0)) > 0.0:
					pcount += 1
		host.tug_of_war_bar.hide()
		host.wave_bar.hide()
		host.wave_label.visible = browse
		if browse:
			_update_status_caption(host, snapshot, wave, waves, false, false)
		host.wave_countdown.hide()
		host.hud.show()
		host.battle_view.set_camera_enabled(true)
		_sync_camera_reset_state(host)
		_sync_ally_strip(host, [], false)
		host.command_menu_available = true
		if host.corner_left_dock != null:
			host.corner_left_dock.visible = true
		if host.corner_right_dock != null:
			host.corner_right_dock.visible = false
		if host.deploy_action_dock != null:
			host.deploy_action_dock.visible = true
		host.abort_button.visible = true
		var deployment_error := String(snapshot.get("deployment_error", ""))
		host.abort_button.disabled = pcount <= 0 or not deployment_error.is_empty()
		if host.pause_redeploy_button != null:
			host.pause_redeploy_button.visible = false
		if phase_changed:
			host._command_drawer_pinned = false
			host._set_command_drawer_open(false, true)
			_clear_wave_notice(host, true)
		if host.pause_banner != null:
			host.pause_banner.visible = false
		if host.pause_scrim != null:
			host.pause_scrim.visible = false
		if host.deploy_dock != null:
			host.deploy_dock.visible = true
			var fixed_cells: Array = snapshot.get("fixed_cells", [])
			if host.deploy_hint_label != null:
				host.deploy_hint_label.visible = not fixed_cells.is_empty() or not deployment_error.is_empty()
				UI.set_copy(host.deploy_hint_label, deployment_error if not deployment_error.is_empty() else GameText.battle_ui("expedition_battle_hud.update_hud.host_deploy_hint_label_text"))
			_sync_deploy_bench(host, snapshot)
		_refresh_inspect_card(host)
		return
	if host.deploy_dock != null:
		host.deploy_dock.visible = false
	if host.deploy_action_dock != null:
		host.deploy_action_dock.visible = false
	if host.deploy_feedback_pill != null:
		host._hide_deployment_feedback()
	host.tug_of_war_bar.visible = true
	host.wave_label.visible = true

	_sync_team_health(host, snapshot)

	var wave_elapsed  := float(snapshot.get("wave_elapsed", 0.0))
	var wave_seconds  := float(snapshot.get("wave_seconds", 0.0))
	var wave_left  := maxf(0.0, wave_seconds - wave_elapsed)
	var finished := bool(snapshot.get("finished", false))
	var settlement: Dictionary = snapshot.get("settlement", {})
	var resting := bool(snapshot.get("wave_pause", false)) and not finished
	var show_countdown := wave_seconds > 0.0 and not resting and not finished and settlement.is_empty()
	var timeout_warn := show_countdown and wave_left <= 5.0
	_update_status_caption(host, snapshot, wave, waves, resting, timeout_warn)
	host.wave_countdown.visible = show_countdown
	if show_countdown:
		var countdown: Label = host.wave_countdown
		var caption := GameText.battle_ui("expedition_battle_hud.wave_countdown") % ceili(wave_left)
		if countdown.text != caption:
			UI.set_copy(countdown, caption)
		var countdown_ink: Color = _alert_ink(host) if timeout_warn else host._hud_palette.ink
		if UI.copy_ink(countdown) != countdown_ink:
			UI.set_ink(countdown, countdown_ink)
	if host._wave_fill != null:
		host._wave_fill.bg_color = Color("d8684e") if timeout_warn else Color("e0c28a", 0.90)

	var progress  := float(snapshot.get("progress", 0.0))
	if finished:
		progress = 1.0
	# Hide the thin wave progress bar on single-wave duels so only the boss bar sits cleanly at top!
	host.wave_bar.visible = waves > 1
	host.wave_bar.value = clampf(progress, 0.0, 1.0) * 100.0

	var live  := settlement.is_empty()
	host.battle_view.set_camera_enabled(live)
	_sync_ally_strip(host, snapshot.get("units", []), live)
	_sync_camera_reset_state(host)
	if host.speed_button != null and host.pause_button != null:
		host._is_paused = bool(snapshot.get("paused", false))
		var pause_lbl := GameText.battle_ui("expedition_battle_hud.build_hud.host_pause_resume_button_text") if host._is_paused else GameText.battle_ui("expedition_battle_hud.build_hud.host_pause_button_text")
		UI.set_copy(host.pause_button, pause_lbl)
		if host.pause_button is ArtifactBtn:
			var clapper := host.pause_button as ArtifactBtn
			clapper.set_variant("paused" if host._is_paused else "play")
			clapper.whisper_text = pause_lbl
			clapper.force_whisper = live and host._is_paused
		else:
			UI.set_ink(host.pause_button, _action_accent(host) if host._is_paused else host._hud_palette.ink)
		if host.pause_redeploy_button != null:
			host.pause_redeploy_button.visible = live and host._is_paused
			if host.pause_redeploy_button is ArtifactBtn:
				(host.pause_redeploy_button as ArtifactBtn).force_whisper = live and host._is_paused
		if host.pause_banner != null:
			host.pause_banner.visible = false
		if host.pause_scrim != null:
			host.pause_scrim.visible = live and host._is_paused
	var live_controls := live and not bool(snapshot.get("finished", false))
	host.command_menu_available = live_controls
	if host.corner_left_dock != null:
		host.corner_left_dock.visible = live_controls
	if host.corner_right_dock != null:
		host.corner_right_dock.visible = live_controls
	host.abort_button.visible = live_controls
	host.speed_button.visible = live_controls and not host._is_paused
	host.pause_button.visible = live_controls
	if host.gunbai_button != null:
		host.gunbai_button.visible = live_controls
	_sync_camera_reset_state(host)
	host._sync_command_drawer(phase_changed)
	if phase_changed:
		_present_hud_face(host)

	var wave_index := int(snapshot.get("wave", 0))
	var previous_wave := int(previous.get("wave", 0))
	var same_stage_team: bool = not previous.is_empty() \
		and previous.get("stage_id", previous.get("stage")) == snapshot.get("stage_id", snapshot.get("stage")) \
		and int(previous.get("team", 0)) == int(snapshot.get("team", 0))
	var same_encounter: bool = same_stage_team \
		and int(previous.get("encounter_id", -1)) == int(snapshot.get("encounter_id", -1))
	var same_battle: bool = same_encounter and previous.get("phase", "combat") != "deploy"
	if live and not snapshot.get("finished", false) and host.is_visible_in_tree() and host.get_window().visible \
		and (DisplayServer.get_name() == "headless" or host.get_window().mode != Window.MODE_MINIMIZED):
		if same_stage_team and previous.get("phase") == "deploy" and wave_index == 0:
			host.sound_requested.emit("battle_start", -15.5)
		elif same_battle and bool(snapshot.get("paused", false)) != bool(previous.get("paused", false)):
			host.sound_requested.emit("battle_pause" if snapshot.get("paused", false) else "battle_resume", -19.0)
	var previous_left := float(previous.get("wave_seconds", 0.0)) - float(previous.get("wave_elapsed", 0.0))
	if timeout_warn and previous_left > 5.0 and same_battle and wave_index == previous_wave \
		and host.command_menu_available and host.is_visible_in_tree() and host.get_window().visible \
		and (DisplayServer.get_name() == "headless" or host.get_window().mode != Window.MODE_MINIMIZED):
		host.sound_requested.emit("timeout_warning", -18.0)
	if not same_battle or not host.command_menu_available or wave_index < previous_wave:
		if not host._wave_notice_timer.is_stopped():
			_clear_wave_notice(host, true)
	elif not resting and wave_index > previous_wave \
		and host.is_visible_in_tree() and host.get_window().visible:
		UI.set_copy(host.wave_title, GameText.battle_ui("expedition_battle_hud.wave_notice") % wave)
		host.sound_requested.emit("wave_drum", -17.0)
		host._wave_notice_timer.start()
		_present_hud_face(host)

	if live:
		if host._settling:
			host._reset_ending()
			host._saw_combat = false
		host.hud.show()
		if not snapshot.get("finished", false) and not snapshot.get("units", []).is_empty():
			host._saw_combat = host.is_visible_in_tree() and host.get_window().visible
		_refresh_inspect_card(host)
		return

	_hide_inspect_card(host, true)
	host._show_settlement(settlement)
	if host._settling:
		return
	host._settling = true
	if host._saw_combat and host.is_visible_in_tree() and host.get_window().visible:
		var cue := settlement_cue(settlement, host._last_won)
		host.sound_requested.emit(cue, -14.0 if cue == "victory_stamp" else -16.0)
	if not host._saw_combat or not host._motion_enabled or not host.is_visible_in_tree() or not host.get_window().visible:
		host._finish_ending()
		return

	var fall_time: float = host.battle_view.mark_final_falls()
	var mourn: bool = not settlement.get("won", false) or settlement.get("mutual", false)
	var pause := maxf(0.22, fall_time + 0.06)
	if mourn:
		pause = maxf(0.45, fall_time + 0.30)
	if settlement.get("defeat_reason") == "timeout" and fall_time <= 0.0:
		pause = 0.18
	host._set_actions_enabled(false)
	host.settle_panel.modulate.a = 0.0
	host.settle_scrim.modulate.a = 0.0
	host.settle_actions.modulate.a = 0.0
	host._ending_tween = TweenSlots.restart_tween(host, &"ending_tween").set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	host._ending_tween.tween_interval(pause)
	host._ending_tween.tween_callback(host._reveal_report)
	var reveal  := 0.22 if mourn else 0.16
	host._ending_tween.tween_property(host.settle_scrim, "modulate:a", 1.0, reveal)
	host._ending_tween.parallel().tween_property(host.settle_panel, "modulate:a", 1.0, reveal)
	# 操作按钮随和纸战报笺同步轻快浮现，杜绝卷面已现而右下底栏空缺的错觉
	host._ending_tween.parallel().tween_property(host.settle_actions, "modulate:a", 1.0, reveal).set_delay(0.06)
	host._ending_tween.tween_callback(host._finish_ending)


static func _update_status_caption(host: Control, snapshot: Dictionary, wave: int, waves: int,
		resting: bool, timeout_warn: bool) -> void:
	var ink: Color = Color(host._hud_palette.ink).lerp(Color(host._hud_palette.muted), 0.25)
	if resting:
		var remaining := maxf(0.0, float(snapshot.get("wave_pause_remaining", 0.0)))
		UI.set_copy(host.wave_label, GameText.battle_ui("expedition_battle_hud.next_wave_countdown") % remaining)
		ink = _action_accent(host)
	else:
		UI.set_copy(host.wave_label, GameText.battle_ui("expedition_battle_hud.wave_progress") % [wave, waves])
		if timeout_warn:
			ink = _alert_ink(host)
	if UI.copy_ink(host.wave_label) != ink:
		UI.set_ink(host.wave_label, ink)


static func _whisper_pill(_host: Control) -> StyleBoxFlat:
	return UI.flat_box({
		"bg_color": Color("f6efe0", 0.90),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"shadow_size": 5,
		"shadow_offset": Vector2(0, 2),
		"shadow_color": Color(0.14, 0.10, 0.06, 0.18),
		"content_margin_left": 10, "content_margin_right": 10,
		"content_margin_top": 4, "content_margin_bottom": 4,
	})


static func present_team_navigation(host: Control, current_team: int, snapshots: Dictionary) -> void:
	var dual_active := snapshots.size() > 1
	host._dual_teams_active = dual_active
	for index in range(host.command_team_buttons.size()):
		var button: Button = host.command_team_buttons[index]
		var current := index == current_team
		var snapshot: Dictionary = snapshots.get(index, {})
		var idle := snapshot.is_empty() and not current
		var copy := CopyCatalog.EXPEDITION
		if current:
			UI.set_copy(button, copy["team_current"])
		else:
			UI.set_copy(button, TeamStatus.label(snapshot))
		button.accessibility_name = "%s，%s" % [Glossary.team_name(index), button.text]
		button.disabled = current or idle
		button.visible = dual_active and not idle
		if button is ArtifactBtn:
			var art := button as ArtifactBtn
			art.set_variant("%d|%s" % [index, "current" if current else ("idle" if idle else "live")])
			art.whisper_text = Glossary.team_name(index)
			art.set_fighting(not current and not idle)
		else:
			button.add_theme_color_override("font_disabled_color", _alert_ink(host) if current else host._hud_palette.muted)
			button.add_theme_color_override("icon_disabled_color", Color.WHITE if current else Color(1, 1, 1, 0.48))
	if not dual_active:
		host._set_team_drawer_open(false, true)


static func _battle_artifact(node_name: String, kind: String, variant: String, title: String, min_sz: Vector2) -> ArtifactBtn:
	var btn := ArtifactBtn.new()
	btn.name = node_name
	UI.set_copy(btn, title)
	btn.accessibility_name = title
	btn.custom_minimum_size = min_sz
	btn.configure(kind, variant, title, "", 1.0)
	return btn


static func _apply_battle_palette(host: Control, map_data: Dictionary) -> void:
	var visual: Variant = map_data.get("visual", {})
	var appearance: Dictionary = visual if visual is Dictionary else {}
	if not host._hud_palette.is_empty() and appearance == host._hud_visual:
		return
	host._hud_visual = appearance.duplicate(true)
	var palette := Specs.battle_palette(map_data)
	host._hud_palette = palette
	host.hud.queue_redraw()
	var dark_ui := bool(palette.dark)
	var text_shadow := Color(0.05, 0.03, 0.02, 0.76) if dark_ui else Color(1.0, 0.97, 0.90, 0.90)
	var text_halo := Color(0.06, 0.05, 0.04, 0.70) if dark_ui else Color(0.98, 0.95, 0.88, 0.78)
	UI.set_ink(host.stage_label, palette.ink)
	UI.set_ink(host.wave_title, _action_accent(host))
	for lbl in [host.stage_label, host.wave_label, host.wave_countdown, host.wave_title]:
		lbl.add_theme_color_override("font_shadow_color", text_shadow)
		lbl.add_theme_color_override("font_outline_color", text_halo)
		lbl.add_theme_constant_override("outline_size", 2)
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		lbl.add_theme_constant_override("shadow_outline_size", 3)

	if host.unit_inspect_card is UnitInspectCard:
		(host.unit_inspect_card as UnitInspectCard).set_palette(palette)
	var acc := Color(palette.accent)
	for ctrl in [host.map_button, host.gunbai_button, host.reset_cam_button, host.speed_button, host.pause_button, host.abort_button, host.pause_redeploy_button, host.deploy_reset_button]:
		if ctrl is ArtifactBtn:
			(ctrl as ArtifactBtn).set_ambient(dark_ui, acc)
	for tbtn in host.command_team_buttons:
		if tbtn is ArtifactBtn:
			(tbtn as ArtifactBtn).set_ambient(dark_ui, acc)


static func _action_accent(host: Control) -> Color:
	var palette: Dictionary = host._hud_palette
	return Color(palette.accent).lerp(palette.ink, 0.32)


static func _alert_ink(host: Control) -> Color:
	return Color("ffad9d") if host._hud_palette.dark else UI.SEAL


static func _set_battle_control_ink(host: Control, button: Button, emphasized := false) -> void:
	if button is ArtifactBtn:
		return
	var ink: Color = _alert_ink(host) if emphasized else host._hud_palette.ink
	var feedback := _alert_ink(host) if emphasized else _action_accent(host)
	UI.set_ink(button, ink)
	button.add_theme_color_override("font_hover_color", feedback)
	button.add_theme_color_override("font_hover_pressed_color", feedback)
	button.add_theme_color_override("font_pressed_color", feedback)
	button.add_theme_color_override("font_focus_color", ink)


static func settlement_cue(settlement: Dictionary, won: bool) -> String:
	if won:
		return "mutual_stamp" if settlement.get("mutual", false) else "victory_stamp"
	match settlement.get("defeat_reason", ""):
		"timeout": return "timeout_drum"
		"wipe": return "wipe_drum"
		_: return "defeat_drum"

## Health and progress can change without rebuilding the command panel.
static func _stable_combat_layout(host: Control, snap: Dictionary, prev: Dictionary) -> bool:
	if not snap.get("core_v2", false) or not prev.get("core_v2", false) or not snap.get("active", false) or snap.get("phase", "combat") != "combat":
		return false
	var remaining := float(snap.get("wave_seconds", 0.0)) - float(snap.get("wave_elapsed", 0.0))
	var prior := float(prev.get("wave_seconds", 0.0)) - float(prev.get("wave_elapsed", 0.0))
	if snap.get("paused", false) or snap.get("wave_pause", false) or remaining <= 5.0 or ceili(remaining) != ceili(prior):
		return false
	if host.unit_inspect_card != null and host.unit_inspect_card.visible:
		return false
	for key in ["stage_id", "encounter_id", "team", "paused", "playback_speed", "wave", "wave_pause", "active", "dual_active", "phase", "finished", "duel"]:
		if snap.get(key) != prev.get(key):
			return false
	return not snap.get("finished", false) and snap.get("settlement", {}).is_empty() and prev.get("settlement", {}).is_empty()


static func _same_health(units: Array, old: Array) -> bool:
	if units.size() != old.size():
		return false
	for i in units.size():
		if units[i].id != old[i].id or units[i].hp != old[i].hp or units[i].max_hp != old[i].max_hp:
			return false
	return true
