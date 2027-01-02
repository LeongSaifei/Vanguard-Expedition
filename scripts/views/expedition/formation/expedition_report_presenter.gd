extends RefCounted
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Presents the battle report, actions and settlement animation.


const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const Specs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WASHI_TEX = Specs.WASHI_TEX
const WALNUT_TEX = Specs.WALNUT_TEX
const BAMBOO_TEX = Specs.BAMBOO_TEX
const TriumphBanner = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").TriumphBanner
const TriumphBackdrop = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").TriumphBackdrop
const SquadPlinth = preload("res://scripts/views/expedition/formation/expedition_report_canvas.gd").SquadPlinth


static var _lantern_glow_cache: GradientTexture2D


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_lantern_glow_cache = null


static func _lantern_glow_tex() -> GradientTexture2D:
	if _lantern_glow_cache != null:
		return _lantern_glow_cache
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 0.80, 1.0])
	grad.colors = PackedColorArray([
		Color("fff2c6", 0.44),
		Color("ffe9ad", 0.26),
		Color("f5db9c", 0.08),
		Color("f5db9c", 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.55)
	tex.fill_to = Vector2(1.0, 0.55)
	tex.width = 160
	tex.height = 64
	_lantern_glow_cache = tex
	return tex


static func _build_settlement(host: Control) -> void:
	host.settle_scrim = TextureRect.new()
	host.settle_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	host.settle_scrim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	host.settle_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.settle_scrim.visible = false
	host.settle_scrim.z_index = 2
	host.add_child(host.settle_scrim)
	host.settle_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_settlement_veil(host, true)

	host.settle_sparks = TriumphBackdrop.new()
	host.settle_sparks.z_index = 2
	host.add_child(host.settle_sparks)

	var margin  := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.z_index = 3
	host.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.offset_left = 18
	margin.offset_right = -18
	margin.offset_top = 12
	margin.offset_bottom = -12

	host.settle_panel = PanelContainer.new()
	host.settle_panel.visible = false
	host.settle_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	host.settle_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.settle_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.set_panel_style(host.settle_panel, StyleBoxEmpty.new())
	margin.add_child(host.settle_panel)

	host.settle_scroll_clip = Control.new()
	host.settle_scroll_clip.clip_contents = false
	host.settle_scroll_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	host.settle_panel.add_child(host.settle_scroll_clip)

	# 双胡桃实木卷轴横展「捷报绘卷」：手抄泛黄古纸 + 左右鎏金铜头木轴 + 右轴朱绳垂穗 + 双金丝绫边
	host.settle_scroll_paper = PanelContainer.new()
	host.settle_scroll_paper.clip_contents = false
	host.settle_scroll_paper.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	host.settle_scroll_clip.resized.connect(host._arrange_settlement)
	host.settle_scroll_paper.minimum_size_changed.connect(host._arrange_settlement)
	var sheet_pad := StyleBoxEmpty.new()
	sheet_pad.content_margin_left = 30.0
	sheet_pad.content_margin_right = 30.0
	sheet_pad.content_margin_top = 22.0
	sheet_pad.content_margin_bottom = 20.0
	UI.set_panel_style(host.settle_scroll_paper, sheet_pad)
	host.settle_scroll_paper.draw.connect(func():
		var s: Vector2 = host.settle_scroll_paper.size
		if s.x < 40.0 or s.y < 40.0:
			return
		var won := bool(host._last_won)
		var paper_col := Color("f3ead5") if won else Color("ebe3d4")
		# 1. 柔和双层接地影
		host.settle_scroll_paper.draw_rect(Rect2(6.0, 10.0, s.x - 12.0, s.y - 2.0), Color(0.08, 0.05, 0.03, 0.30))
		host.settle_scroll_paper.draw_rect(Rect2(2.0, 5.0, s.x - 4.0, s.y), Color(0.10, 0.07, 0.04, 0.18))
		# 2. 手抄和纸卷身 + 纤维纹理 + 左右卷入木轴的弧面阴影
		host.settle_scroll_paper.draw_rect(Rect2(Vector2.ZERO, s), paper_col)
		host.settle_scroll_paper.draw_texture_rect(WASHI_TEX, Rect2(Vector2.ZERO, s), true, Color(0.95, 0.89, 0.74, 0.48))
		host.settle_scroll_paper.draw_rect(Rect2(0.0, 0.0, 12.0, s.y), Color(0.26, 0.18, 0.10, 0.14))
		host.settle_scroll_paper.draw_rect(Rect2(0.0, 0.0, 5.0, s.y), Color(0.18, 0.12, 0.06, 0.16))
		host.settle_scroll_paper.draw_rect(Rect2(s.x - 12.0, 0.0, 12.0, s.y), Color(0.26, 0.18, 0.10, 0.14))
		host.settle_scroll_paper.draw_rect(Rect2(s.x - 5.0, 0.0, 5.0, s.y), Color(0.18, 0.12, 0.06, 0.16))
		# 3. 顶/底锦绫暗金细丝镶边（替代生硬大红框线）
		var silk_col := Color("8b3629", 0.72) if won else Color("6f665a", 0.56)
		var gold_col := Color("c69c52", 0.65) if won else Color("9e8f75", 0.48)
		host.settle_scroll_paper.draw_rect(Rect2(6.0, 0.0, s.x - 12.0, 5.0), Color("e7dac0") if won else Color("dfd6c6"))
		host.settle_scroll_paper.draw_rect(Rect2(6.0, s.y - 5.0, s.x - 12.0, 5.0), Color("e2d3b5") if won else Color("dad0bf"))
		host.settle_scroll_paper.draw_rect(Rect2(8.0, 5.0, s.x - 16.0, 1.5), silk_col)
		host.settle_scroll_paper.draw_rect(Rect2(8.0, 8.0, s.x - 16.0, 1.0), gold_col)
		host.settle_scroll_paper.draw_rect(Rect2(8.0, s.y - 6.5, s.x - 16.0, 1.5), silk_col)
		host.settle_scroll_paper.draw_rect(Rect2(8.0, s.y - 9.0, s.x - 16.0, 1.0), gold_col)
		# 4. 左右胡桃实木卷轴 + 鎏金铜轴头（共用 Specs 卷轴原语）
		Specs.draw_wood_roller_v(host.settle_scroll_paper, -11.0, -4.0, s.y + 8.0, 14.0, 1.0)
		Specs.draw_wood_roller_v(host.settle_scroll_paper, s.x - 3.0, -4.0, s.y + 8.0, 14.0, -1.0)
		# 5. 右轴下方悬垂朱红丝绳与流苏
		Specs.draw_silk_tassel(host.settle_scroll_paper, Vector2(s.x + 3.0, s.y + 11.0), 8.0, 12.0)
		# 6. 底部右侧朱泥印盒微景（呼应木柄主方印）
		var pad_c := Vector2(s.x - 102.0, s.y - 38.0)
		host.settle_scroll_paper.draw_circle(pad_c + Vector2(0.0, 1.5), 9.5, Color(0.14, 0.08, 0.04, 0.20))
		host.settle_scroll_paper.draw_circle(pad_c, 9.0, Color("463120"))
		host.settle_scroll_paper.draw_circle(pad_c, 6.8, Color("a93627") if won else Color("7d6856"))
		host.settle_scroll_paper.draw_circle(pad_c - Vector2(1.5, 1.5), 2.5, Color("d8654e", 0.65) if won else Color("a89886", 0.55)))
	host.settle_scroll_clip.add_child(host.settle_scroll_paper)

	host.settle_columns = BoxContainer.new()
	host.settle_columns.vertical = true
	UI.set_spacing(host.settle_columns, 12)
	host.settle_scroll_paper.add_child(host.settle_columns)

	# 1. 笺首单行秩序排版：左「明朝体题名 + 方朱印」 | 右「关卡 · 用时 · 解锁」
	var header_line  := HBoxContainer.new()
	header_line.alignment = BoxContainer.ALIGNMENT_BEGIN
	UI.set_spacing(header_line, 8)
	host.settle_columns.add_child(header_line)

	host.settle_seal = TriumphBanner.new()
	header_line.add_child(host.settle_seal)

	var header_spacer  := Control.new()
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_line.add_child(header_spacer)

	var meta_col  := HBoxContainer.new()
	meta_col.alignment = BoxContainer.ALIGNMENT_END
	meta_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.set_spacing(meta_col, 8)
	header_line.add_child(meta_col)

	host.settle_title = _paper_label(host, "", 12, UI.INK)
	host.settle_title.visible = false
	meta_col.add_child(host.settle_title)

	host.settle_stage = _paper_label(host, "", 14, UI.INK)
	host.settle_stage.add_theme_font_override("font", UI.Typography.HEADING)
	host.settle_stage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_col.add_child(host.settle_stage)

	host.settle_wave = _paper_label(host, "", 12, UI.MUTED)
	host.settle_wave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_col.add_child(host.settle_wave)

	host.settle_time = _paper_label(host, "", 12, UI.MUTED)
	host.settle_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_col.add_child(host.settle_time)

	host.settle_note = _paper_label(host, "", 12, UI.SEAL)
	host.settle_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.settle_note.mouse_filter = Control.MOUSE_FILTER_PASS
	meta_col.add_child(host.settle_note)

	host.settle_unlock = _paper_label(host, "", 12, Color("56734b"))
	host.settle_unlock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.settle_unlock.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	host.settle_unlock.visible = false
	meta_col.add_child(host.settle_unlock)

	host.settle_no_loot = _paper_label(host, GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_no_loot"), 12, UI.MUTED)
	host.settle_no_loot.visible = false
	meta_col.add_child(host.settle_no_loot)

	# 眉首单细分割线（纯正日本版式秩序）
	var top_rule  := ColorRect.new()
	top_rule.color = Color("9c8668", 0.22)
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.settle_columns.add_child(top_rule)

	# 2. 内嵌「暖灯木造功勋台」（微缩神社/军帐木檐影 + 暖灯底晕 + 拼接桧木地板，令英雄剪影具舞台仪式感）
	var dais_stage  := PanelContainer.new()
	host._settle_dais_stage = dais_stage
	dais_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dais_pad  := StyleBoxEmpty.new()
	dais_pad.content_margin_left = 12.0
	dais_pad.content_margin_right = 12.0
	dais_pad.content_margin_top = 4.0
	dais_pad.content_margin_bottom = 2.0
	UI.set_panel_style(dais_stage, dais_pad)
	dais_stage.draw.connect(func():
		var ds  := dais_stage.size
		if ds.x < 60.0 or ds.y < 104.0:
			return
		var wall_h  := 102.0
		var win_tone  = host._last_won
		var alcove_bg  := Color("e9dec6") if win_tone else Color("dfd8ca")
		var floor_top  := Color("d9c49e") if win_tone else Color("ccc3b3")
		var floor_edge  := Color("9b7b50", 0.72) if win_tone else Color("8f8474", 0.58)
		# 深邃木檐内凹背景 + 纸纹 + 柔和羽化暖灯晕光（严格收束于木龛之内不外溢）
		dais_stage.draw_rect(Rect2(0.0, 0.0, ds.x, wall_h), alcove_bg)
		dais_stage.draw_texture_rect(WASHI_TEX, Rect2(0.0, 0.0, ds.x, wall_h), true, Color(0.95, 0.89, 0.75, 0.36))
		if win_tone:
			var lantern_tex := _lantern_glow_tex()
			dais_stage.draw_texture_rect(lantern_tex, Rect2(ds.x * 0.08, 4.0, ds.x * 0.84, wall_h - 20.0), false)
		# 顶部 4px 深胡桃木梁与檐下阴影 + 左右微柱
		dais_stage.draw_rect(Rect2(0.0, 0.0, ds.x, 4.0), Color("5a412a", 0.85) if win_tone else Color("5c5449", 0.78))
		dais_stage.draw_rect(Rect2(0.0, 4.0, ds.x, 4.0), Color(0.18, 0.12, 0.06, 0.14))
		dais_stage.draw_rect(Rect2(0.0, 4.0, 4.0, wall_h - 4.0), Color("6a4e34", 0.36))
		dais_stage.draw_rect(Rect2(ds.x - 4.0, 4.0, 4.0, wall_h - 4.0), Color("6a4e34", 0.36))
		# 底部 16px 拼接桧木地台（木纹 + 木板缝 + 立体前沿厚边）
		dais_stage.draw_rect(Rect2(0.0, wall_h - 16.0, ds.x, 14.0), floor_top)
		dais_stage.draw_texture_rect(BAMBOO_TEX, Rect2(0.0, wall_h - 16.0, ds.x, 14.0), true, Color(1.0, 0.95, 0.85, 0.50))
		for plank_i in range(1, 6):
			var px := roundf(ds.x * float(plank_i) / 6.0)
			dais_stage.draw_rect(Rect2(px, wall_h - 15.0, 1.0, 12.0), Color("8a6a42", 0.24))
		dais_stage.draw_rect(Rect2(0.0, wall_h - 16.0, ds.x, 1.5), Color(1.0, 0.98, 0.92, 0.72))
		dais_stage.draw_rect(Rect2(0.0, wall_h - 2.5, ds.x, 2.5), floor_edge))
	host.settle_columns.add_child(dais_stage)

	host.settle_stats_row = HBoxContainer.new()
	host.settle_stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(host.settle_stats_row, 12)
	host.settle_stats_row.visible = false
	dais_stage.add_child(host.settle_stats_row)

	# 3. 战利品深胡桃漆木浅托盘（内凹漆器质感 + 暖金边沿 + 象牙字数，与浅色和纸绘卷拉开高级明暗层次）
	host.settle_loot_tray = PanelContainer.new()
	host.settle_loot_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var loot_pad := StyleBoxEmpty.new()
	loot_pad.content_margin_left = 16.0
	loot_pad.content_margin_right = 16.0
	loot_pad.content_margin_top = 8.0
	loot_pad.content_margin_bottom = 8.0
	UI.set_panel_style(host.settle_loot_tray, loot_pad)
	host.settle_loot_tray.draw.connect(func():
		var ls: Vector2 = host.settle_loot_tray.size
		if ls.x < 40.0 or ls.y < 24.0:
			return
		Specs.draw_chamfer_wood_panel(host.settle_loot_tray, Rect2(Vector2.ZERO, ls), Color("2e2218", 0.96), true, 3.0, true, Color("cfa65e", 0.42))
		host.settle_loot_tray.draw_rect(Rect2(4.0, 1.0, ls.x - 8.0, 2.0), Color(0.06, 0.03, 0.01, 0.45))
		host.settle_loot_tray.draw_rect(Rect2(4.0, ls.y - 2.0, ls.x - 8.0, 1.5), Color("cfa65e", 0.52)))
	host.settle_columns.add_child(host.settle_loot_tray)

	var loot_column := VBoxContainer.new()
	loot_column.add_theme_constant_override("separation", UI.Typography.inline_gap(12))
	host.settle_loot_tray.add_child(loot_column)
	host.settle_loot_row = HBoxContainer.new()
	host.settle_loot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	host.settle_loot_row.add_theme_constant_override("separation", UI.Typography.field_gap(12))
	loot_column.add_child(host.settle_loot_row)

	host.settle_loot_row_extra = HBoxContainer.new()
	host.settle_loot_row_extra.name = "LootRowExtra"
	host.settle_loot_row_extra.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(host.settle_loot_row_extra, UI.Typography.field_gap(12))
	host.settle_loot_row_extra.visible = false
	loot_column.add_child(host.settle_loot_row_extra)

	host.settle_loot_name = _paper_label(host, "", 12, Color("f2e4c4"))
	host.settle_loot_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.settle_loot_name.visible = false
	loot_column.add_child(host.settle_loot_name)

	host.settle_bonus_lbl = preload("res://scripts/views/shared/widgets/resource_text.gd").description_label("", Color("ebd095"), 14)
	host.settle_bonus_lbl.hide()
	host.settle_bonus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loot_column.add_child(host.settle_bonus_lbl)
	var extras := HFlowContainer.new()
	extras.name = "RewardTags"
	extras.alignment = FlowContainer.ALIGNMENT_CENTER
	UI.set_spacing(extras, 6, 5)
	loot_column.add_child(extras)
	extras.hide()


	# 底部分割细线
	var foot_rule  := ColorRect.new()
	foot_rule.color = Color("9c8668", 0.20)
	foot_rule.custom_minimum_size = Vector2(0, 1)
	foot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.settle_columns.add_child(foot_rule)

	# 4. 笺尾极简器物行：左「静默小器物（新图鉴小册 / 卷角舆图 / 调阵木驹）」 | 右「唯一醒目木柄方印（下一关 / 再战 / 整备）」
	var foot_row  := HBoxContainer.new()
	foot_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	foot_row.clip_contents = false
	UI.set_spacing(foot_row, 10)
	host.settle_columns.add_child(foot_row)

	var codex_btn := ArtifactBtn.new()
	codex_btn.name = "SettleCodexNotice"
	UI.set_copy(codex_btn, "")
	codex_btn.custom_minimum_size = Vector2(42, 42)
	codex_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	codex_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	codex_btn.configure("codex_scroll_seal", "normal", GameText.battle_ui("expedition_artifacts.codex"), "", 0.95)
	codex_btn.pressed.connect(func():
		if not host._settle_codex_id.is_empty():
			host.sound_requested.emit("paper", -16.0)
			host.codex_requested.emit(host._settle_codex_id))
	codex_btn.hide()
	host.settle_codex_button = codex_btn
	foot_row.add_child(host.settle_codex_button)
	var idle := Button.new()
	idle.name = "SettleIdle"
	UI.style_cedar_slip_button(idle, 10, 6)
	foot_row.add_child(idle)
	idle.pressed.connect(func() -> void: host.settle_action.emit("idle"))

	host.settle_hint = _paper_label(host, "", 11, UI.MUTED)
	host.settle_hint.visible = false
	foot_row.add_child(host.settle_hint)

	host.settle_actions = HBoxContainer.new()
	host.settle_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.settle_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.settle_actions.clip_contents = false
	host.settle_actions.alignment = BoxContainer.ALIGNMENT_BEGIN
	UI.set_spacing(host.settle_actions, 10)
	foot_row.add_child(host.settle_actions)

	host.resized.connect(host._arrange_settlement)
	host.settle_panel.resized.connect(host._size_settlement_shade)
	_arrange_settlement(host)

	host.settle_map_button = _artifact_button(host, "SettleMapScroll", "map_scroll_corner", GameText.battle_ui("expedition_page_canvas.build_chapter_plaque.host__popup_head_title_text"), func():
		host.sound_requested.emit("paper", -16.5)
		host.settle_action.emit("map"))
	host.settle_map_button.focus_mode = Control.FOCUS_ALL
	host.settle_actions.add_child(host.settle_map_button)

	host.settle_redeploy_button = _artifact_button(host, "SettleRedeployShogi", "shogi_redeploy", GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_redeploy_button"), func():
		host.sound_requested.emit("wood", -15.5)
		host.settle_action.emit("redeploy"))
	host.settle_redeploy_button.focus_mode = Control.FOCUS_ALL
	host.settle_actions.add_child(host.settle_redeploy_button)

	var actions_spacer := Control.new()
	actions_spacer.name = "SettleActionsSpacer"
	actions_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.settle_actions.add_child(actions_spacer)

	host.settle_team_button = _artifact_button(host, "SettleTeamSeal", "tiger_tally", GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_team_button"), func():
		if host.settle_team_button is ArtifactBtn:
			(host.settle_team_button as ArtifactBtn).trigger_impact(Color("d6a44e"))
		host.sound_requested.emit("hanko_stamp", -15.0)
		host.settle_action.emit("join" if host.settle_team_button.get_meta("join", false) else "team"))
	host.settle_team_button.focus_mode = Control.FOCUS_ALL
	host.settle_actions.add_child(host.settle_team_button)

	host.settle_retry_button = _artifact_button(host, "SettleRetrySeal", "war_hanko_seal", GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_retry_button"), func():
		if host.settle_retry_button is ArtifactBtn:
			(host.settle_retry_button as ArtifactBtn).trigger_impact(Color("d99b44"))
		host.sound_requested.emit("hanko_stamp", -14.5)
		host.settle_action.emit("retry"))
	host.settle_retry_button.focus_mode = Control.FOCUS_ALL
	host.settle_actions.add_child(host.settle_retry_button)

	host.settle_next_button = _artifact_button(host, "SettleNextSeal", "war_hanko_seal", GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_next_button"), func():
		if host.settle_next_button is ArtifactBtn:
			(host.settle_next_button as ArtifactBtn).trigger_impact(Color("e25c46"))
		host.sound_requested.emit("hanko_stamp", -14.5)
		host.settle_action.emit("next"))
	host.settle_next_button.focus_mode = Control.FOCUS_ALL
	host.settle_actions.add_child(host.settle_next_button)


static func _target_scroll_paper_width(host: Control) -> float:
	return minf(650.0, maxf(360.0, host.size.x - 96.0))


static func _arrange_settlement(host: Control) -> void:
	if host.settle_scroll_paper != null and host.settle_scroll_clip != null:
		var paper: PanelContainer = host.settle_scroll_paper
		var clip: Control = host.settle_scroll_clip
		var content := paper.get_combined_minimum_size()
		var extent := content.max(Vector2(_target_scroll_paper_width(host), 210)).ceil()
		clip.custom_minimum_size = extent
		paper.size = extent
		paper.position.x = roundf((clip.size.x - paper.size.x) * 0.5)
	_size_settlement_shade(host)


static func _apply_settlement_veil(host: Control, won: bool) -> void:
	if host.settle_scrim == null:
		return
	var gradient  := Gradient.new()
	if won:
		# 胜利：清淡和纸柔雾（令中央手抄和纸战报笺干净聚焦，四周战场透气温润）
		gradient.offsets = PackedFloat32Array([0.0, 0.50, 1.0])
		gradient.colors = PackedColorArray([Color("efe6d236"), Color("2a22193c"), Color("20191252")])
	else:
		# 败北：素雅淡墨微霭（静谧可读，不压黑战场）
		gradient.offsets = PackedFloat32Array([0.0, 0.50, 1.0])
		gradient.colors = PackedColorArray([Color("221c1756"), Color("1e181366"), Color("18130f78")])
	var shade  := GradientTexture2D.new()
	shade.gradient = gradient
	shade.width = 4
	shade.height = 128
	shade.fill_to = Vector2.DOWN
	host.settle_scrim.texture = shade


static func _size_settlement_shade(host: Control) -> void:
	if host.settle_scrim != null:
		host.settle_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func _set_actions_enabled(host: Control, enabled: bool) -> void:
	for child in host.settle_actions.get_children():
		if child is Button:
			(child as Button).disabled = not enabled


static func _trigger_scroll_shake(host: Control) -> void:
	if host.settle_panel == null or not host._motion_enabled:
		return
	if host.settle_seal is TriumphBanner:
		(host.settle_seal as TriumphBanner).trigger_burst()
	if host._shake_tween != null:
		host._shake_tween.kill()
	var paper: PanelContainer = host.settle_scroll_paper
	paper.position.y = 0.0
	host._shake_tween = TweenSlots.restart_tween(host, &"shake_tween")
	host._shake_tween.tween_property(paper, "position:y", 4.5, 0.032)
	host._shake_tween.tween_property(paper, "position:y", -2.0, 0.042)
	host._shake_tween.tween_property(paper, "position:y", 0.0, 0.05)


static func _reveal_report(host: Control) -> void:
	host.hud.hide()
	if host.corner_left_dock != null:
		host.corner_left_dock.hide()
	if host.corner_right_dock != null:
		host.corner_right_dock.hide()
	if host.deploy_action_dock != null:
		host.deploy_action_dock.hide()
	if host.ally_strip != null:
		host.ally_strip.hide()
	if host.pause_scrim != null:
		host.pause_scrim.hide()
	if host.pause_banner != null:
		host.pause_banner.hide()
	host._disarm_retreat()
	host._clear_wave_notice()
	host.settle_panel.show()
	host.settle_scrim.show()
	if host.battle_view != null and host.battle_view.has_method("set_actors_visibility_for_settlement"):
		host.battle_view.set_actors_visibility_for_settlement(true, true)
	host.settle_scroll_paper.position.y = 0.0
	_arrange_settlement(host)
	if host.settle_sparks is TriumphBackdrop:
		(host.settle_sparks as TriumphBackdrop).set_active(host._last_won and host._motion_enabled)

	if host._motion_enabled:
		# Beat 2: 双胡桃木轴自中央横展绘卷 + 卷轴滚开声 + 明朝题名淡入 + 御朱印落纸盖印
		if host._unroll_tween != null:
			host._unroll_tween.kill()
		host.sound_requested.emit("scroll_unfurl", -16.0)
		host.settle_scroll_paper.pivot_offset = host.settle_scroll_paper.size * 0.5
		host.settle_scroll_paper.scale = Vector2(0.18, 1.0)
		host.settle_scroll_paper.modulate.a = 0.0
		host._unroll_tween = TweenSlots.restart_tween(host, &"unroll_tween").set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		host._unroll_tween.tween_property(host.settle_scroll_paper, "scale:x", 1.0, 0.26)
		host._unroll_tween.tween_property(host.settle_scroll_paper, "modulate:a", 1.0, 0.20)

		if host.settle_seal is TriumphBanner:
			var banner  := host.settle_seal as TriumphBanner
			banner.prepare_entrance()
			if host._stamp_tween != null:
				host._stamp_tween.kill()
			host._stamp_tween = TweenSlots.restart_tween(host, &"stamp_tween")
			host._stamp_tween.tween_method(func(v: float):
				banner.title_drop = v
				banner.queue_redraw(), 0.0, 1.0, 0.18).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			host._stamp_tween.tween_method(func(v: float):
				banner.chop_stamp = v
				banner.queue_redraw(), 0.0, 1.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			host._stamp_tween.tween_callback(_trigger_scroll_shake.bind(host))
			if host.settle_loot_tray != null and host.settle_loot_tray.visible:
				host.settle_loot_tray.modulate.a = 0.0
				host._stamp_tween.tween_interval(0.08)
				host._stamp_tween.tween_callback(func(): host.sound_requested.emit("loot_clink", -16.0))
				host._stamp_tween.tween_property(host.settle_loot_tray, "modulate:a", 1.0, 0.16)

		# Beat 3: 小队各席依序轻步登台 + 挥刃致意 + 输出滚数
		for i in host.settle_stats_row.get_child_count():
			var child  = host.settle_stats_row.get_child(i)
			if child is SquadPlinth:
				(child as SquadPlinth).play_triumph_beat(0.14 + float(i) * 0.07, host._last_won)
	else:
		if host.settle_seal is TriumphBanner:
			(host.settle_seal as TriumphBanner).snap_final()
		if host.settle_loot_tray != null:
			host.settle_loot_tray.modulate.a = 1.0
		for child in host.settle_stats_row.get_children():
			if child is SquadPlinth:
				(child as SquadPlinth).finish_immediately()


static func _finish_ending(host: Control) -> void:
	if host._ending_tween != null:
		host._ending_tween.kill()
		host._ending_tween = null
	if host._unroll_tween != null:
		host._unroll_tween.kill()
		host._unroll_tween = null
	if host._stamp_tween != null:
		host._stamp_tween.kill()
		host._stamp_tween = null
	if host._shake_tween != null:
		host._shake_tween.kill()
		host._shake_tween = null
	host.hud.hide()
	if host.corner_left_dock != null:
		host.corner_left_dock.hide()
	if host.corner_right_dock != null:
		host.corner_right_dock.hide()
	if host.deploy_action_dock != null:
		host.deploy_action_dock.hide()
	if host.ally_strip != null:
		host.ally_strip.hide()
	if host.pause_scrim != null:
		host.pause_scrim.hide()
	if host.pause_banner != null:
		host.pause_banner.hide()
	host._disarm_retreat()
	host._clear_wave_notice()
	host.settle_panel.show()
	host.settle_scrim.show()
	if host.battle_view != null and host.battle_view.has_method("set_actors_visibility_for_settlement"):
		host.battle_view.set_actors_visibility_for_settlement(true, false)
	host.settle_scroll_paper.position.y = 0.0
	host.settle_scroll_paper.scale = Vector2.ONE
	host.settle_scroll_paper.modulate.a = 1.0
	_arrange_settlement(host)
	host.settle_panel.modulate.a = 1.0
	host.settle_scrim.modulate.a = 1.0
	host.settle_actions.modulate.a = 1.0
	if host.settle_seal is TriumphBanner:
		(host.settle_seal as TriumphBanner).snap_final()
	if host.settle_loot_tray != null:
		host.settle_loot_tray.modulate.a = 1.0
	for child in host.settle_stats_row.get_children():
		if child is SquadPlinth:
			(child as SquadPlinth).finish_immediately()
	if host.settle_sparks is TriumphBackdrop:
		(host.settle_sparks as TriumphBackdrop).set_active(host._last_won and host._motion_enabled)
	_set_actions_enabled(host, true)
	host.report_ready.emit()
	host.call_deferred("_focus_settlement")


static func _reset_ending(host: Control) -> void:
	if host._ending_tween != null:
		host._ending_tween.kill()
		host._ending_tween = null
	if host._stamp_tween != null:
		host._stamp_tween.kill()
		host._stamp_tween = null
	if host._unroll_tween != null:
		host._unroll_tween.kill()
		host._unroll_tween = null
	if host._shake_tween != null:
		host._shake_tween.kill()
		host._shake_tween = null
	host._settling = false
	host.settle_panel.hide()
	host.settle_scrim.hide()
	if host.battle_view != null and host.battle_view.has_method("set_actors_visibility_for_settlement"):
		host.battle_view.set_actors_visibility_for_settlement(false, false)
	if host.settle_sparks is TriumphBackdrop:
		(host.settle_sparks as TriumphBackdrop).set_active(false)


static func _check_ending_visibility(host: Control) -> void:
	if not host.is_visible_in_tree() or not host.get_window().visible:
		if host._retreat_armed:
			host._disarm_retreat()
		host._saw_combat = false
		if host._ending_tween != null:
			_finish_ending(host)


static func _focus_settlement(host: Control) -> void:
	if host.settle_map_button.focus_mode == Control.FOCUS_NONE or host.settle_map_button.disabled: return
	if not host.settle_panel.is_visible_in_tree() or not host.get_window().visible:
		return
	var focus  := host.get_viewport().gui_get_focus_owner()
	if focus == null or host.is_ancestor_of(focus):
		host.settle_map_button.grab_focus()


## 生成结算战报的养成奖励短签（旅团手札 / 上阵者经验 / 资质洗练符 / 升品石）；各自为 0 或缺失时不产出空项。
static func progression_reward_tags(data: Dictionary) -> Array[String]:
	var tags: Array[String] = []
	if data.get("kit", false): tags.append(GameText.five_class("drop.starter"))
	if data.get("squad", false): tags.append(GameText.five_class("drop.squad"))
	elif not str(data.get("arrival", "")).is_empty(): tags.append(GameText.five_class("drop.arrival") % data.arrival)
	for key: String in data.get("stage_bonus", {}):
		tags.append("%s ×%d" % [GameText.stage_drop(key), data.stage_bonus[key]])
	var handbooks := int(data.get("handbooks", 0))
	var tickets := int(data.get("aptitude_tickets", 0))
	var stones := int(data.get("promotion_stones", 0))
	if handbooks > 0:
		tags.append(GameText.five_class("reward.handbooks") % handbooks)
	if int(data.get("xp", 0)) > 0:
		tags.append(GameText.five_class("reward.xp") % int(data.xp))
	if tickets > 0:
		tags.append(GameText.five_class("reward.aptitude_tickets") % tickets)
	if stones > 0:
		tags.append(GameText.five_class("reward.promotion_stones") % stones)
	return tags


static func _present_tags(host: Control, tags: Array[String]) -> void:
	var line: RichTextLabel = host.settle_bonus_lbl
	if line == null: return
	var extras: HFlowContainer = line.get_parent().get_node("RewardTags")
	line.visible = tags.size() == 1
	extras.visible = tags.size() > 1
	if extras.has_meta("rewards") and extras.get_meta("rewards") == tags: return
	extras.set_meta("rewards", tags.duplicate())
	for node in extras.get_children():
		extras.remove_child(node)
		node.queue_free()
	line.set_description(tags[0] if line.visible else "")
	if not extras.visible: return
	for item: String in tags:
		var cell := PanelContainer.new()
		UI.set_panel_style(cell, UI.flat_box({"bg_color":Color("#503a26"), "content_margin_left":7,
			"content_margin_right":7, "content_margin_top":3, "content_margin_bottom":3}))
		extras.add_child(cell)
		cell.add_child(_paper_label(host, item, 14, Color("ffdf9a")))


static func _show_settlement(host: Control, data: Dictionary) -> void:
	var won  := bool(data.get("won", false))
	host._last_won = won
	_apply_settlement_veil(host, won)
	if host._settling and host.settle_panel != null and host.settle_panel.visible and host.settle_sparks is TriumphBackdrop:
		(host.settle_sparks as TriumphBackdrop).set_active(host._last_won and host._motion_enabled)
	if host._settle_dais_stage != null:
		host._settle_dais_stage.queue_redraw()
	var mutual  := won and bool(data.get("mutual", false))
	var first  := bool(data.get("first_clear", false))
	var defeat_reason  := str(data.get("defeat_reason", ""))
	var team  := str(data.get("team_label", ""))
	var show_team  = (int(data.get("team", 0)) > 0 or bool(host._last_snapshot.get("dual_active", false))) and not team.is_empty()
	UI.set_copy(host.settle_title, GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_title_text") if mutual else (GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_title_text_2") if won else GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_title_text_3")))
	var complete := won and first and bool(data.get("campaign_complete", false))
	var stage := str(data.get("stage_id", "")).trim_prefix("stage_").to_int()
	var milestone := first and won and stage in [25, 50, 75] and not mutual
	if milestone: UI.set_copy(host.settle_title, GameText.battle_ui("report.milestone") % stage)
	if complete: UI.set_copy(host.settle_title, GameText.battle_ui("report.complete"))
	if host.settle_seal is TriumphBanner:
		var seal_glyph  := GameText.battle_ui("expedition_report_presenter.show_settlement.seal_glyph") if mutual else (GameText.battle_ui("expedition_report_presenter.show_settlement.seal_glyph_2") if won else GameText.battle_ui("expedition_report_presenter.show_settlement.seal_glyph_3"))
		var banner_headline  := GameText.battle_ui("expedition_report_presenter.show_settlement.banner_headline") if mutual else ((GameText.battle_ui("expedition_report_presenter.show_settlement.banner_headline_2") if first else GameText.battle_ui("expedition_report_presenter.show_settlement.banner_headline_3")) if won else GameText.battle_ui("expedition_report_presenter.show_settlement.banner_headline_4"))
		if milestone: banner_headline = GameText.battle_ui("report.milestone") % stage
		if complete: banner_headline = GameText.battle_ui("report.complete")
		var banner_mood  := "mutual" if mutual else ("victory" if won else "defeat")
		(host.settle_seal as TriumphBanner).configure(seal_glyph, banner_headline, banner_mood, host._motion_enabled)
	if host.settle_scroll_paper != null:
		host.settle_scroll_paper.queue_redraw()

	UI.set_copy(host.settle_stage, (CopyFormat.meta(team, host.stage_label.text)) if show_team else host.stage_label.text)
	# 胜利已通关不啰嗦重复显示 3/3；仅失利未打满波次时提示进度
	host.settle_wave.visible = (not won) and int(data.get("waves", 0)) > 1
	UI.set_copy(host.settle_wave, GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_wave_text") % [int(data.get("wave", 0)), int(data.get("waves", 0))])
	UI.set_copy(host.settle_time, "%ds" % int(data.get("seconds", 0)))
	host.settle_no_loot.visible = false
	if host.settle_loot_tray != null:
		host.settle_loot_tray.visible = won
		host.settle_loot_row.visible = won
		host.settle_loot_row_extra.hide()
		host.settle_loot_name.hide()
	var notice  := str(data.get("unlock_notice", ""))
	UI.set_copy(host.settle_unlock, notice)
	host.settle_unlock.visible = won and not notice.is_empty()
	var ustats: Array = data.get("unit_stats", [])
	if won:
		_present_loot(host, data)
		var b_tags: Array[String] = []
		var casts := 0
		var absorbed := 0.0
		var shared := 0.0
		for row: Dictionary in ustats:
			casts += int(row.get("cast_count", 0))
			absorbed += float(row.get("absorbed", 0))
			shared += float(row.get("shared", 0))
		if casts > 0 or absorbed > 0 or shared > 0:
			b_tags.append(GameText.battle_ui("expedition_report_presenter.effects") % [casts, roundi(absorbed), roundi(shared)])
		var prog_tags := progression_reward_tags(data)
		b_tags.append_array(prog_tags)
		if bool(data.get("fortune_used", false)):
			b_tags.append(GameText.battle_ui("expedition_report_presenter.show_settlement_2"))
		if int(data.get("drop_count", 0)) > 0:
			b_tags.append(GameText.battle_ui("expedition_report_presenter.show_settlement_6") % int(data.drop_count))
		_present_tags(host, b_tags)
		if first:
			UI.set_copy(host.settle_note, GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_note_text") if int(data.get("metals_overflow", 0)) > 0 else GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_note_text_2"))
		elif not prog_tags.is_empty():
			UI.set_copy(host.settle_note, "")
		else:
			var pct  := int(round(float(data.get("rate", 1.0)) * 100.0))
			UI.set_copy(host.settle_note, GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_note_text_3") % pct)
	else:
		if host.settle_bonus_lbl != null:
			host.settle_bonus_lbl.visible = false
		UI.set_copy(host.settle_note, _diagnose_defeat(host, defeat_reason, ustats))
		var losses := _loss_tags(ustats)
		if host.settle_loot_tray != null: host.settle_loot_tray.visible = not losses.is_empty()
		_present_tags(host, losses)
	host.settle_note.accessibility_description = "" if won else _fall_details(ustats)
	# 首捷横批已明示首通且未溢出秘银时，不再在卷首重复露出「首通」二字（仍保留 text 供测试与悬停读取）
	var hide_dup_first  := won and first and int(data.get("metals_overflow", 0)) <= 0
	host.settle_note.visible = (not host.settle_note.text.is_empty()) and (not hide_dup_first)
	var certification: Dictionary = data.get("certification", {})
	var idle: Button = host.settle_codex_button.get_parent().get_node("SettleIdle")
	idle.visible = won and not data.get("background", false) and not certification.is_empty()
	idle.disabled = certification.get("enabled", false) or not certification.get("ok", false)
	UI.set_copy(idle, GameText.five_class("cert.report_active" if certification.get("enabled", false) else "cert.here"))
	if data.get("background", false):
		UI.set_copy(host.settle_note, GameText.battle_ui("certificate.display"))
		host.settle_note.show()
	elif not certification.is_empty():
		var key := "certificate.enabled" if certification.get("enabled", false) else "certificate.saved"
		if certification.get("pending", false):
			key = "certificate.pending"
		elif not certification.ok:
			key = "certificate.conflict"
		elif certification.get("auto_started", false):
			key = "certificate.auto_started"
		UI.set_copy(host.settle_note, certification.get("feedback", GameText.battle_ui(key)))
		host.settle_note.show()
	_populate_settlement_stats(host, ustats, won)
	var delay  := int(round(float(data.get("delay", 0.0))))
	var auto  := bool(data.get("auto", false))
	var left  := int(data.get("countdown", delay))
	# 自动倒计时直接并入主按钮，彻底取消左下角孤立小字
	UI.set_copy(host.settle_hint, "")
	host.settle_hint.visible = false
	# 底栏严格收敛至最多 3 枚极简短词按钮：
	# 失利：舆图 | 调阵 | 整备；胜利首通有下关：舆图 | 调阵 | 下一关；其余胜利：舆图 | 调阵 | 再战
	var has_next  := bool(data.get("has_next", false))
	var primary  = host.settle_team_button
	var primary_tone  := "cedar"
	var joining := won and first and has_next and not str(data.get("arrival_uid", "")).is_empty()
	host.settle_team_button.set_meta("join", joining)
	UI.set_copy(host.settle_team_button, GameText.five_class("drop.join") if joining else GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_team_button"))
	host.settle_map_button.visible = true
	if host.settle_redeploy_button != null:
		host.settle_redeploy_button.visible = not joining
	if won:
		host.settle_team_button.visible = joining
		if first and has_next:
			host.settle_next_button.visible = true
			host.settle_retry_button.visible = false
			primary = host.settle_next_button
			primary_tone = "vermilion"
		else:
			host.settle_next_button.visible = false
			host.settle_retry_button.visible = true
			primary = host.settle_retry_button
			primary_tone = "bronze"
	else:
		host.settle_team_button.visible = true
		host.settle_next_button.visible = false
		host.settle_retry_button.visible = false
		primary = host.settle_team_button
		primary_tone = "cedar"
	host._primary_settle_button = primary
	if primary.get_index() != host.settle_actions.get_child_count() - 1:
		host.settle_actions.move_child(primary, -1)
	for button: Button in [host.settle_retry_button, host.settle_redeploy_button, host.settle_next_button, host.settle_team_button, host.settle_map_button]:
		if button != null:
			_style_settlement_action(host, button, button == primary, primary_tone if button == primary else "")
	var codex_new: Array = data.get("codex_new", [])
	host._settle_codex_id = ""
	if not codex_new.is_empty():
		var names: Array[String] = []
		for entry in codex_new:
			if not entry is Dictionary:
				continue
			if host._settle_codex_id.is_empty():
				host._settle_codex_id = String(entry.get("id", ""))
			var label  := String(entry.get("name", ""))
			if not label.is_empty() and not names.has(label):
				names.append(label)
		var shown  := names[0] if names.size() == 1 else (GameText.battle_ui("expedition_report_presenter.show_settlement_5") % [names[0], names.size()]) if not names.is_empty() else ""
		UI.set_copy(host.settle_codex_button, "")
		host.settle_codex_button.accessibility_name = CopyFormat.meta(GameText.battle_ui("expedition_report_presenter.show_settlement.codex_accessibility"), shown)
		host.settle_codex_button.visible = not host._settle_codex_id.is_empty()
	else:
		host.settle_codex_button.hide()
	UI.set_copy(host.settle_next_button, (GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_next_button_text") % left) if (auto and bool(data.get("auto_next", false))) else GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_next_button"))
	UI.set_copy(host.settle_retry_button, (GameText.battle_ui("expedition_report_presenter.show_settlement.host_settle_retry_button_text") % left) if (auto and won and not bool(data.get("auto_next", false))) else GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_retry_button"))
	if host.settle_next_button is ArtifactBtn:
		var nb := host.settle_next_button as ArtifactBtn
		nb.whisper_text = host.settle_next_button.text
		nb.force_whisper = auto and bool(data.get("auto_next", false)) and left > 0
	if host.settle_retry_button is ArtifactBtn:
		var rb := host.settle_retry_button as ArtifactBtn
		rb.whisper_text = host.settle_retry_button.text
		rb.force_whisper = auto and won and not bool(data.get("auto_next", false)) and left > 0
	if host.settle_team_button is ArtifactBtn:
		var tb := host.settle_team_button as ArtifactBtn
		tb.whisper_text = host.settle_team_button.text
		tb.force_whisper = false


static func _present_loot(host: Control, data: Dictionary) -> void:
	var row: HBoxContainer = host.settle_loot_row
	var materials: Dictionary = data.get("materials", {})
	var items: Dictionary = (data.get("items", {}) as Dictionary).duplicate()
	var curio_id := String(data.get("curio_id", ""))
	if not data.has("items") and not curio_id.is_empty():
		items[curio_id] = 1
	var rewards := {}
	for id: String in UI.Glossary.RESOURCE_ORDER:
		var quantity := int(data.get(id, materials.get(id, 0)))
		if quantity > 0:
			rewards[id] = quantity
	rewards.merge(items)
	if row.get_meta("rewards", {}) == rewards:
		return
	row.set_meta("rewards", rewards)
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var extra_row: HBoxContainer = host.settle_loot_row_extra
	if extra_row != null:
		for child in extra_row.get_children():
			extra_row.remove_child(child)
			child.queue_free()
		extra_row.visible = false
	UI.set_copy(host.settle_loot_name, "")
	var reward_ids: Array = rewards.keys()
	var first_row_cap := 10
	if reward_ids.size() > 10:
		first_row_cap = int(ceil(float(reward_ids.size()) * 0.5))
	for idx in reward_ids.size():
		var id: String = String(reward_ids[idx])
		var target_row: HBoxContainer = row if (idx < first_row_cap or extra_row == null) else extra_row
		if target_row == extra_row:
			extra_row.visible = true
		var is_item := items.has(id)
		var caption := UI.Glossary.item_name(id) if is_item else UI.Glossary.resource_name(id)
		var tile := VBoxContainer.new()
		tile.name = id
		tile.add_theme_constant_override("separation", UI.Typography.inline_gap(12))
		target_row.add_child(tile)
		var icon := Button.new()
		icon.name = "Icon"
		icon.custom_minimum_size = Vector2(38, 32)
		icon.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		icon.flat = true
		icon.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.accessibility_name = caption
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.add_theme_constant_override("icon_max_width", 24)
		icon.icon = UIIcons.item_at(id, 24) if is_item else UIIcons.texture_at(UIIcons.resource_symbol(id), 24, &"dark")
		icon.focus_entered.connect(func():
			UI.set_copy(host.settle_loot_name, caption)
			host.settle_loot_name.visible = not caption.is_empty())
		icon.pressed.connect(func():
			UI.set_copy(host.settle_loot_name, caption)
			host.settle_loot_name.visible = not caption.is_empty()
			if id == curio_id:
				host.sound_requested.emit("paper", -14.0)
				host.bag_curio_requested.emit(id))
		tile.add_child(icon)
		var amount := _paper_label(host, "+" + CopyFormat.amount_exact(int(rewards[id])), 12, Color("f6ebd2"))
		amount.name = "Amount"
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(amount)


static func _paper_label(host: Control, text: String, font_size: int, color: Color) -> Label:
	var label  = _label(host, text, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.set_ink(label, color)
	return label


static func _loss_tags(stats: Array) -> Array[String]:
	var incoming := {}
	var dealt := 0.0
	var healed := 0.0
	var threat := ""
	for entry: Dictionary in stats:
		dealt += float(entry.get("damage_dealt", 0.0))
		healed += float(entry.get("healing", 0.0))
		for enemy: String in entry.get("incoming", {}):
			incoming[enemy] = float(incoming.get(enemy, 0)) + float(entry.incoming[enemy])
			if incoming[enemy] > incoming.get(threat, 0): threat = enemy
	var tags: Array[String] = []
	if not threat.is_empty(): tags.append(GameText.battle_ui("report.threat") % [threat, roundi(incoming[threat])])
	if dealt > 0 or healed > 0: tags.append(GameText.battle_ui("report.totals") % [roundi(dealt), roundi(healed)])
	return tags


static func _fall_details(stats: Array) -> String:
	var fallen := stats.filter(func(unit: Dictionary) -> bool: return int(unit.get("fallen_wave", -1)) > 0)
	fallen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.fallen_wave != b.fallen_wave: return a.fallen_wave < b.fallen_wave
		return a.get("fall_order", 0) < b.get("fall_order", 0))
	var lines := PackedStringArray()
	for unit: Dictionary in fallen:
		var wave: Dictionary = unit.get("by_wave", {}).get(unit.fallen_wave, {})
		var killers: Array = wave.get("killers", [])
		var line := GameText.battle_ui("report.fall") % [unit.fallen_wave, unit.get("name", "")]
		if not killers.is_empty() and killers[0] != "": line += "  ←  " + str(killers[0])
		lines.append(line)
	return "\n".join(lines)


static func _diagnose_defeat(host: Control, defeat_reason: String, unit_stats: Array) -> String:
	if defeat_reason == "timeout":
		return GameText.battle_ui("expedition_report_presenter.diagnose_defeat")
	var earliest_wave  := 999
	var earliest_name  := ""
	var earliest_order := 2147483647
	for entry in unit_stats:
		if not entry is Dictionary:
			continue
		var fw  := int(entry.get("fallen_wave", -1))
		var order := int(entry.get("fall_order", 2147483647))
		if fw > 0 and (fw < earliest_wave or (fw == earliest_wave and order < earliest_order)):
			earliest_order = order
			earliest_wave = fw
			earliest_name = str(entry.get("name", ""))
	if not earliest_name.is_empty():
		return GameText.battle_ui("expedition_report_presenter.diagnose_defeat_2") % [earliest_wave, earliest_name]
	return GameText.battle_ui("expedition_report_presenter.diagnose_defeat_3")


static func _populate_settlement_stats(host: Control, unit_stats: Array, won: bool) -> void:
	if host.settle_stats_row == null:
		return
	for child in host.settle_stats_row.get_children():
		child.free()
	host.settle_stats_row.visible = not unit_stats.is_empty()
	if unit_stats.is_empty():
		return
	var peak_dmg  := 0.0
	var mvp_idx  := -1
	var peak_taken  := 0.0
	var tank_idx  := -1
	for i in unit_stats.size():
		if unit_stats[i] is Dictionary:
			var d  := float(unit_stats[i].get("damage_dealt", 0.0))
			if d > peak_dmg:
				peak_dmg = d
				mvp_idx = i
			var tk  := float(unit_stats[i].get("damage_taken", 0.0))
			if tk > peak_taken:
				peak_taken = tk
				tank_idx = i
	var visuals: Array = []
	for entry in unit_stats:
		if entry is Dictionary:
			visuals.append(str(entry.get("visual", "")))
	# 结算台座全队共用同一像素密度原画倍率（基准高度 96px 对应法师等高立绘，保证颗粒粗细与高矮差完全保真且在开阔实景中足够挺拔清晰）
	var shared_scale  := PixelActor.shared_pixel_scale(host._library, visuals, Vector2(98.0, 84.0), 96.0, 1.25, 0.45, 0.05)
	for i in unit_stats.size():
		if not unit_stats[i] is Dictionary:
			continue
		var is_mvp  := won and i == mvp_idx and peak_dmg > 0.0
		var is_tank  := (not won) and i == tank_idx and peak_taken > 0.0
		var plinth  := SquadPlinth.new(host._library, unit_stats[i], is_mvp, host._motion_enabled, is_tank, shared_scale, peak_dmg, peak_taken)
		host.settle_stats_row.add_child(plinth)


static func _label(host: Control, text: String, font_size: int) -> Label:
	var label  := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(label, text)
	label.add_theme_font_size_override("font_size", font_size)
	return label


static func _artifact_button(host: Control, node_name: String, kind: String, text: String, callback: Callable) -> ArtifactBtn:
	var btn := ArtifactBtn.new()
	btn.name = node_name
	UI.set_copy(btn, text)
	btn.accessibility_name = text
	btn.action_caption = text
	btn.custom_minimum_size = Vector2(74, 54)
	btn.configure(kind, "normal", text, "", 0.95)
	btn.pressed.connect(callback)
	return btn


static func _button(host: Control, text: String, callback: Callable) -> Button:
	var button  := Button.new()
	UI.set_copy(button, text)
	button.custom_minimum_size.y = 32
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	return button


static func _style_settlement_action(host: Control, button: Button, primary: bool, tone: String = "vermilion") -> void:
	var key  := "%s:%s" % [str(primary), tone]
	if button.has_meta("primary_action_key") and str(button.get_meta("primary_action_key")) == key:
		return
	button.set_meta("primary_action_key", key)
	if button is ArtifactBtn:
		var art := button as ArtifactBtn
		if primary:
			var pal := "a24231|b74e3b|833325|e8cc8c|normal"
			var glyph := GameText.battle_ui("expedition_artifacts.seal_next")
			if tone == "bronze":
				pal = "8d5b36|a26b41|704628|e6cb8e|normal"
				glyph = GameText.battle_ui("expedition_artifacts.seal_retry")
			elif tone == "cedar":
				pal = "3c5268|4e6985|2a3a4a|d8ccb2|normal"
				glyph = GameText.battle_ui("expedition_artifacts.seal_redeploy")
			art.custom_minimum_size = Vector2(66, 58)
			art.configure("war_hanko_seal", pal, button.text, glyph, 0.94)
			art.seal_glyph_size = 13
			art.seal_glyph_offset = Vector2(0.0, 2.0)
			art.seal_glyph_color = Color("fff7df")
			art.whisper_above = true
		else:
			art.custom_minimum_size = Vector2(66, 58)
			art.pixel_scale = 0.95
			art.seal_glyph = ""
			art.whisper_above = true
		return
	if primary:
		button.custom_minimum_size = Vector2(114, 38)
		UI.style_war_order_button(button, tone if not tone.is_empty() else "vermilion", 20.0, 7.0)
		button.add_theme_font_size_override("font_size", 14)
	else:
		button.custom_minimum_size = Vector2(0, 34)
		UI.style_cedar_slip_button(button, 14.0, 6.0)
		button.add_theme_font_size_override("font_size", 13)
