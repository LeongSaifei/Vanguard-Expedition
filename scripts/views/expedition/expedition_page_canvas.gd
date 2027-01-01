extends RefCounted
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Builds expedition map controls, chapter chrome and the departure overlay.


const Specs = preload("res://scripts/views/expedition/expedition_page_specs.gd")
const HudSpecs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ArtifactBtn = preload("res://scripts/views/expedition/art/expedition_artifact_btn.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
const WALNUT_TEX = preload("res://assets/ui/textures/walnut_grain.png")
const BAMBOO_TEX = preload("res://assets/ui/textures/bamboo_grain.png")
const MAP_OVERLAY_Z = Specs.MAP_OVERLAY_Z
static var CHAPTER_NUMERALS := Specs.CHAPTER_NUMERALS
const REGION_UI_THEMES = Specs.REGION_UI_THEMES
const REGION_CTA_PALETTES = Specs.REGION_CTA_PALETTES


static func _style_cedar_action(host: Control, button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.Typography.apply(button, &"caption", 11)
	UI.set_ink(button, Color("5e4b36"))
	for st in ["font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(st, Color("291d13"))
	button.add_theme_color_override("font_pressed_color", Color("9c3828"))
	var empty  := StyleBoxEmpty.new()
	empty.content_margin_left = 6.0
	empty.content_margin_right = 6.0
	empty.content_margin_top = 2.0
	empty.content_margin_bottom = 2.0
	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("disabled", empty)
	var hover := UI.flat_box({
		"bg_color": Color("dccfb4", 0.55),
		"corner_radius_top_left": 2, "corner_radius_top_right": 2,
		"corner_radius_bottom_left": 2, "corner_radius_bottom_right": 2,
		"content_margin_left": 6.0,
		"content_margin_right": 6.0,
		"content_margin_top": 2.0,
		"content_margin_bottom": 2.0,
	}).duplicate() as StyleBoxFlat
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("hover_pressed", hover)


static func _skin(host: Control) -> void:
	for label in [host.stage_seal, host.wave_count, host.status]:
		UI.set_ink(label, Color("66533e"))
	UI.set_ink(host.party_count, Color("6e5a42"))
	UI.set_ink(host.party_empty, Color("7a654b"))
	host.reward_label.add_theme_color_override("default_color", Color("4c3b29"))
	UI.Typography.apply(host.stage_name, &"heading", 17)
	UI.set_ink(host.stage_name, Color("332418"))
	UI.Typography.apply(host.stage_seal, &"body", 14)
	host.stage_seal.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	UI.set_ink(host.stage_seal, Color("7a5f42"))

	# Full-bleed floating-island bottom overlay: zero heavy full-width dark slab!
	# Left floating light-hinoki party tray + open transparent middle river + right floating war-order tally.
	var footer: PanelContainer = host.preparation_row.get_parent()
	footer.reparent(host.map_view)
	footer.z_index = MAP_OVERLAY_Z
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = 18.0
	footer.offset_right = -18.0
	footer.offset_bottom = -14.0
	footer.offset_top = -102.0
	footer.custom_minimum_size = Vector2.ZERO
	UI.set_panel_style(footer, StyleBoxEmpty.new())
	host.preparation_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.preparation_row.size_flags_vertical = Control.SIZE_SHRINK_END

	var action_div  := host.preparation_row.find_child("ActionDivider", false, false) as Control
	if action_div != null:
		action_div.visible = false

	# 编队调整已整体移入关卡内战前布阵态：舆图页隐藏底部大编队托盘，彻底释放浮世绘河岸画幅。
	var party_island  := PanelContainer.new()
	party_island.name = "PartyIsland"
	party_island.visible = false
	party_island.mouse_filter = Control.MOUSE_FILTER_IGNORE
	party_island.size_flags_vertical = Control.SIZE_SHRINK_END
	var party_idx  = host.party_panel.get_index()
	host.preparation_row.add_child(party_island)
	host.preparation_row.move_child(party_island, party_idx)
	host.party_panel.reparent(party_island)
	host.party_panel.visible = false
	host.party_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 雕刻木柄朱泥方印（实体印章取代机械矩形按钮，保留原 `.text` / `.icon` 语义接口）
	var old_start: Button = host.start_button
	var start_idx := old_start.get_index()
	var old_text := old_start.text
	var old_disabled := old_start.disabled
	var hanko := ArtifactBtn.new()
	hanko.name = "StartButton"
	hanko.custom_minimum_size = Vector2(68, 62)
	hanko.size_flags_vertical = Control.SIZE_SHRINK_END
	hanko.focus_mode = Control.FOCUS_ALL
	hanko.disabled = old_disabled
	UI.set_copy(hanko, old_text)
	hanko.configure("war_hanko_seal", "a24231|b74e3b|833325|e8cc8c|normal", old_text, GameText.battle_ui("expedition_artifacts.seal_march"), 1.0)
	hanko.seal_glyph_size = 13
	hanko.seal_glyph_offset = Vector2(0.0, 2.0)
	hanko.pressed.connect(host._request_start)
	host.preparation_row.add_child(hanko)
	host.preparation_row.move_child(hanko, start_idx)
	host.preparation_row.remove_child(old_start)
	old_start.free()
	host.start_button = hanko

	# Light antique-hinoki & brass pull-ring chest clasp (浅桧黄铜拉环匣扣).
	host.team_button.theme_type_variation = "UtilityButton"
	host.team_button.toggle_mode = true
	host.team_button.custom_minimum_size = Vector2(64, 46)
	host.team_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.team_button.add_theme_font_size_override("font_size", 13)
	host.team_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.style_chest_clasp_button(host.team_button, 12.0, 9.0)
	# Hide redundant "3 / 5" counter — the 5 visible deployment slots communicate count directly!
	host.party_count.visible = false
	host.preparation_row.get_parent().z_index = MAP_OVERLAY_Z
	var team_col  := host.team_button.get_parent() as VBoxContainer
	if team_col != null:
		team_col.alignment = BoxContainer.ALIGNMENT_CENTER

	# Open transparent spacer between left party island and right war-order button (lets the river breathe!).
	var stage_details: VBoxContainer = host.stage_name.get_parent().get_parent()
	var spacer  := Control.new()
	spacer.name = "RailSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.preparation_row.add_child(spacer)
	host.preparation_row.move_child(spacer, party_island.get_index() + 1)

	host.war_letter = PanelContainer.new()
	host.war_letter.name = "WarLetter"
	host.war_letter.z_index = MAP_OVERLAY_Z
	host.war_letter.clip_contents = false
	host.war_letter.mouse_filter = Control.MOUSE_FILTER_STOP
	host.war_letter.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	host.war_letter.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	host.war_letter.grow_vertical = Control.GROW_DIRECTION_END
	host.war_letter.offset_right = -18.0
	host.war_letter.offset_top = 16.0
	host.war_letter.offset_left = -208.0
	var letter_pad := StyleBoxEmpty.new()
	letter_pad.content_margin_left = 14.0
	letter_pad.content_margin_right = 14.0
	letter_pad.content_margin_top = 16.0
	letter_pad.content_margin_bottom = 14.0
	UI.set_panel_style(host.war_letter, letter_pad)
	host.war_letter.draw.connect(func():
		var s: Vector2 = host.war_letter.size
		if s.x < 40.0 or s.y < 36.0:
			return
		var t: Dictionary = host._active_ui_theme()
		var dark_ui := bool(t.get("dark", false))
		var paper_col := Color("231e21", 0.94) if dark_ui else Color("f3ead4", 0.96)
		var paper_rect := Rect2(2.0, 6.0, s.x - 4.0, s.y - 11.0)
		# 1. 柔和双层投影（贴合浮世绘长卷纸面）
		host.war_letter.draw_rect(Rect2(paper_rect.position + Vector2(2.0, 4.0), paper_rect.size), Color(0.08, 0.05, 0.03, 0.24 if not dark_ui else 0.36))
		host.war_letter.draw_rect(Rect2(paper_rect.position + Vector2(1.0, 2.0), paper_rect.size), Color(0.10, 0.07, 0.04, 0.16))
		# 2. 手抄和纸卷身 + 纤维纹理 + 卷轴下方阴影与古金乌丝内衬
		host.war_letter.draw_rect(paper_rect, paper_col)
		host.war_letter.draw_texture_rect(WASHI_TEX, paper_rect, true, Color(t.washi_tint) if not dark_ui else Color(0.65, 0.58, 0.52, 0.18))
		host.war_letter.draw_rect(Rect2(paper_rect.position.x, paper_rect.position.y, paper_rect.size.x, 3.0), Color(0.10, 0.06, 0.03, 0.22))
		var rule_col := Color("c69c56", 0.42) if dark_ui else Color("9e7a48", 0.36)
		host.war_letter.draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.position.y + 5.0, paper_rect.size.x - 16.0, 1.0), rule_col)
		host.war_letter.draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.end.y - 4.0, paper_rect.size.x - 16.0, 1.0), rule_col)
		# 3. 顶部竹木卷轴杆（略宽于纸身 + 鎏金铜轴头 + 中央朱绳系结）
		HudSpecs.draw_wood_roller_h(host.war_letter, -4.0, 0.0, s.x + 8.0, 7.0, 6.0, true)
		var mid_x := roundf(s.x * 0.5)
		host.war_letter.draw_rect(Rect2(mid_x - 3.0, -1.0, 6.0, 8.5), Color("9e3226"))
		host.war_letter.draw_rect(Rect2(mid_x - 1.5, 0.0, 3.0, 2.0), Color("df6d54"))
		# 4. 底部细圆压纸竹条 + 右下角微缩朱红火漆小印
		HudSpecs.draw_wood_roller_h(host.war_letter, -1.0, s.y - 5.5, s.x + 2.0, 5.0, 4.0, true)
		HudSpecs.draw_wax_seal(host.war_letter, Vector2(s.x - 15.0, s.y - 16.0), 5.0))
	host.war_letter.visible = false
	host.map_view.add_child(host.war_letter)
	host.war_letter.minimum_size_changed.connect(host._pin_war_letter_top_right)
	host.map_view.resized.connect(host._pin_war_letter_top_right)

	# 卷起收拢态：点击舆图空白时，军情卷轴卷成一支精致小竹卷挂在右上角，悬停/点击即重新展卷
	var rolled := Button.new()
	rolled.name = "WarLetterRolled"
	rolled.z_index = MAP_OVERLAY_Z
	rolled.focus_mode = Control.FOCUS_NONE
	rolled.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rolled.set_meta("ui_custom_feedback", true)
	rolled.custom_minimum_size = Vector2(78, 22)
	rolled.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	rolled.offset_right = -18.0
	rolled.offset_left = -96.0
	rolled.offset_top = 16.0
	rolled.offset_bottom = 38.0
	var empty_roll := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		rolled.add_theme_stylebox_override(st, empty_roll)
	rolled.draw.connect(func():
		var rs := rolled.size
		var lift := -1.5 if rolled.is_hovered() else 0.0
		var body := Rect2(5.0, 5.0 + lift, rs.x - 10.0, 11.0)
		rolled.draw_rect(Rect2(body.position + Vector2(1.0, 3.0), body.size), Color(0.08, 0.05, 0.02, 0.28))
		rolled.draw_rect(body, Color("e6d8b9"))
		rolled.draw_texture_rect(WASHI_TEX, body, true, Color(0.95, 0.88, 0.72, 0.45))
		rolled.draw_rect(Rect2(body.position.x, body.position.y + 1.0, body.size.x, 3.0), Color("faf2dc", 0.75))
		rolled.draw_rect(Rect2(body.position.x, body.end.y - 3.0, body.size.x, 3.0), Color("8c7250", 0.48))
		for end_x in [0.0, rs.x - 6.0]:
			rolled.draw_rect(Rect2(end_x, 4.0 + lift, 6.0, 13.0), Color("4a3423"))
			rolled.draw_rect(Rect2(end_x + 1.0, 5.0 + lift, 4.0, 11.0), Color("c9a057"))
			rolled.draw_rect(Rect2(end_x + 1.0, 6.0 + lift, 4.0, 2.0), Color("f7e09f"))
		var cx := roundf(rs.x * 0.5)
		rolled.draw_rect(Rect2(cx - 4.0, 4.0 + lift, 8.0, 13.0), Color("a63627"))
		rolled.draw_rect(Rect2(cx - 2.0, 5.0 + lift, 4.0, 3.0), Color("e07058"))
		rolled.draw_circle(Vector2(cx, 10.5 + lift), 3.8, Color("b83e2d"))
		rolled.draw_rect(Rect2(cx - 1.0, 9.5 + lift, 2.0, 2.0), Color("f5da9d", 0.85)))
	rolled.mouse_entered.connect(func(): rolled.queue_redraw())
	rolled.mouse_exited.connect(func(): rolled.queue_redraw())
	rolled.pressed.connect(func(): host._set_war_letter_folded(false, true))
	rolled.visible = false
	host.war_letter_rolled_btn = rolled
	host.map_view.add_child(rolled)

	var letter_col  := VBoxContainer.new()
	UI.set_spacing(letter_col, 6)
	host.war_letter.add_child(letter_col)
	host.war_letter_badge = Label.new()
	UI.set_copy(host.war_letter_badge, "")
	host.war_letter_badge.visible = false
	UI.Typography.apply(host.war_letter_badge, &"heading", 11)
	host.war_letter_badge.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	UI.set_ink(host.war_letter_badge, UI.SEAL)
	host.war_letter_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Clean typographic hierarchy inside WarLetter:
	# Row 1: Stage Name (left) + compact wave/duel count (right)
	# Row 2: Codex-unified enemy specimen portraits (clean frameless recessed pockets)
	# Row 3: Pure icon+number rewards
	stage_details.reparent(letter_col)
	UI.set_spacing(stage_details, 7)
	var title_row  := host.stage_name.get_parent() as HBoxContainer
	if title_row != null:
		UI.set_spacing(title_row, 8)
		host.stage_name.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		host.stage_seal.visible = false
		host.stage_seal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host.stage_seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host.stage_seal.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		host.wave_count.reparent(title_row)
		host.wave_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host.wave_count.add_theme_font_size_override("font_size", 11)
		UI.set_ink(host.wave_count, Color("7a654b"))
		title_row.add_child(host.war_letter_badge)
	else:
		letter_col.add_child(host.war_letter_badge)
	host.status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.status.add_theme_constant_override("line_spacing", 4)
	host.status.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.enemy_strip = HBoxContainer.new()
	host.enemy_strip.name = "EnemyPreviewStrip"
	UI.set_spacing(host.enemy_strip, 6)
	host.enemy_strip.visible = false
	host.enemy_preview_row = host.enemy_strip
	stage_details.add_child(host.enemy_strip)
	stage_details.move_child(host.enemy_strip, 1)
	host.stage_tactic = Label.new()
	host.stage_tactic.name = "StageTactic"
	host.stage_tactic.visible = false
	host.stage_tactic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_tactic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.Typography.apply(host.stage_tactic, &"body", 12)
	stage_details.add_child(host.stage_tactic)
	stage_details.move_child(host.stage_tactic, 2)

	# Full-bleed ukiyo-e landscape scroll — zero heavy dark outer frame!
	_build_chapter_plaque(host)


static func _draw_stage_beads(host: Control, canvas: Control, cleared: int, total: int, unlocked: bool, bead_px := 5.0, gap := 4.0, on_dark_wood := false) -> void:
	var t  = host._active_ui_theme()
	var count  := maxi(1, total)
	var cy  := roundf(canvas.size.y * 0.5)
	var x  := 1.0
	var acc: Color = Color("dc563c") if on_dark_wood else Color(t.accent)
	var boss_c: Color = Color("e8bd63") if on_dark_wood else Color(t.boss)
	var empty_c: Color = Color("7a644b") if on_dark_wood else Color(t.bead_empty)
	var core_c: Color = Color("2a1d13") if on_dark_wood else Color(t.bead_core)
	var hi_c  := acc.lightened(0.28)
	for i in count:
		var is_boss  := (i == count - 1 and count >= 5)
		var filled  := unlocked and i < cleared
		var fill_col  := acc if filled else (empty_c if unlocked else empty_c * Color(1, 1, 1, 0.62))
		if is_boss:
			var r  := bead_px * 0.5 + 1.0
			var cx  := roundf(x + r)
			var pts  := PackedVector2Array([
				Vector2(cx, cy - r), Vector2(cx + r, cy), Vector2(cx, cy + r), Vector2(cx - r, cy)
			])
			canvas.draw_colored_polygon(pts, boss_c if filled else fill_col)
			if filled:
				canvas.draw_rect(Rect2(cx - 1.0, cy - 1.0, 2.0, 2.0), Color("fff3d4"))
			x += r * 2.0 + gap
		else:
			var d  := bead_px
			var ry  := roundf(cy - d * 0.5)
			canvas.draw_rect(Rect2(x, ry, d, d), fill_col)
			if filled:
				canvas.draw_rect(Rect2(x + 1.0, ry + 1.0, 1.0, 1.0), hi_c)
			else:
				canvas.draw_rect(Rect2(x + 1.0, ry + 1.0, maxf(1.0, d - 2.0), maxf(1.0, d - 2.0)), core_c)
			x += d + gap


static func _build_chapter_plaque(host: Control) -> void:
	# 左上「垂穗漆木章牌」：顶部细胡桃木挂杆 + 鎏金铜轴头 + 朱绳垂穗，内嵌地域像素章印、暖象牙地名与朱漆进度珠。
	host.chapter_bar = PanelContainer.new()
	host.chapter_bar.name = "ChapterPlaque"
	host.chapter_bar.z_index = MAP_OVERLAY_Z
	host.chapter_bar.clip_contents = false
	host.chapter_bar.position = Vector2(18, 16)
	var plaque_pad := StyleBoxEmpty.new()
	plaque_pad.content_margin_left = 0.0
	plaque_pad.content_margin_right = 0.0
	plaque_pad.content_margin_top = 5.0
	plaque_pad.content_margin_bottom = 0.0
	UI.set_panel_style(host.chapter_bar, plaque_pad)
	host.chapter_bar.draw.connect(func():
		var ps: Vector2 = host.chapter_bar.size
		if ps.x < 24.0 or ps.y < 24.0:
			return
		var hovered: bool = host.chapter_button != null and host.chapter_button.is_hovered()
		var body_y := 5.0
		var body_h := ps.y - body_y
		var body := Rect2(0.0, body_y, ps.x, body_h)
		# 1. 柔和接地投影
		host.chapter_bar.draw_rect(Rect2(2.0, body_y + 4.0, ps.x - 2.0, body_h), Color(0.07, 0.04, 0.02, 0.30))
		# 2. 切角深胡桃漆木牌身 + 木纹 + 四角古铜铆钉（共用 HudSpecs 原语）
		var wood_col := Color("3b2a1d", 0.97) if hovered else Color("302218", 0.96)
		HudSpecs.draw_chamfer_wood_panel(host.chapter_bar, body, wood_col, true, 2.0, true, Color("c99c58", 0.56 if hovered else 0.38))
		host.chapter_bar.draw_rect(Rect2(3.0, body_y + 1.0, ps.x - 6.0, 1.5), Color("c99c58", 0.56 if hovered else 0.38))
		# 3. 顶部胡桃挂杆 + 鎏金铜头 + 双朱绳吊环
		HudSpecs.draw_wood_roller_h(host.chapter_bar, -4.0, 0.0, ps.x + 8.0, 5.0, 5.0, false)
		for knot_x in [14.0, ps.x - 18.0]:
			host.chapter_bar.draw_rect(Rect2(knot_x, -0.5, 4.0, 6.5), Color("a63626"))
			host.chapter_bar.draw_rect(Rect2(knot_x + 1.0, 0.5, 2.0, 2.0), Color("e07058"))
		# 4. 右端悬垂朱红丝穗（精致不拖沓，与下方展开印谱留出清晰呼吸间距）
		HudSpecs.draw_silk_tassel(host.chapter_bar, Vector2(ps.x - 7.0, ps.y - 1.0), 4.0, 7.0))
	host.chapter_bar.visible = false
	host.map_view.add_child(host.chapter_bar)

	# 唯一主触发按钮（点整枚漆木牌即可展开/收起十章印谱）
	host.chapter_button = Button.new()
	host.chapter_button.name = "ChapterTrigger"
	UI.set_copy(host.chapter_button, "")
	host.chapter_button.focus_mode = Control.FOCUS_ALL
	host.chapter_button.set_meta("ui_custom_feedback", true)
	_style_cedar_action(host, host.chapter_button)
	host.chapter_button.remove_theme_stylebox_override("focus")
	var empty_hov := StyleBoxEmpty.new()
	for st in ["hover", "pressed", "hover_pressed"]:
		host.chapter_button.add_theme_stylebox_override(st, empty_hov)
	host.chapter_button.mouse_entered.connect(func(): host.chapter_bar.queue_redraw())
	host.chapter_button.mouse_exited.connect(func(): host.chapter_bar.queue_redraw())
	host.chapter_button.pressed.connect(host._toggle_chapter_popup)
	host.chapter_bar.add_child(host.chapter_button)

	var trigger_row  := HBoxContainer.new()
	trigger_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(trigger_row, 8)
	host.chapter_button.add_child(trigger_row)

	# 左侧 34×34 木质内凹山川纹章槽
	host._chapter_crest_frame = Control.new()
	host._chapter_crest_frame.custom_minimum_size = Vector2(34, 34)
	host._chapter_crest_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host._chapter_crest_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._chapter_crest_frame.draw.connect(func():
		var fs: Vector2 = host._chapter_crest_frame.size
		host._chapter_crest_frame.draw_rect(Rect2(Vector2.ZERO, fs), Color("1a120b"))
		host._chapter_crest_frame.draw_rect(Rect2(1.0, 1.0, fs.x - 2.0, fs.y - 2.0), Color("281c13"))
		host._chapter_crest_frame.draw_rect(Rect2(1.0, fs.y - 1.0, fs.x - 2.0, 1.0), Color("cfa65e", 0.55)))
	trigger_row.add_child(host._chapter_crest_frame)

	host.chapter_crest = UI.texture_rect(null, 30)
	host.chapter_crest.position = Vector2(2, 2)
	host.chapter_crest.size = Vector2(30, 30)
	host._chapter_crest_frame.add_child(host.chapter_crest)

	# 右侧两行：暖象牙地名 + 5颗鎏金朱漆进度珠
	var text_col  := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(text_col, 4)
	trigger_row.add_child(text_col)

	host.chapter_label = Label.new()
	host.chapter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.Typography.apply(host.chapter_label, &"heading", 15)
	UI.set_ink(host.chapter_label, Color("f6ebd2"))
	host.chapter_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.01, 0.78))
	host.chapter_label.add_theme_constant_override("shadow_offset_x", 0)
	host.chapter_label.add_theme_constant_override("shadow_offset_y", 1)
	text_col.add_child(host.chapter_label)

	host.chapter_beads = Control.new()
	host.chapter_beads.custom_minimum_size = Vector2(48, 8)
	host.chapter_beads.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.chapter_beads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.chapter_beads.draw.connect(func():
		_draw_stage_beads(host, host.chapter_beads, host._chapter_cleared, host._chapter_total, true, 4.5, 3.5, true))
	text_col.add_child(host.chapter_beads)

	# 十章山川画卷印谱（双胡桃木轴 + 顶部内置「前沿」直达钮 + 2×5 简洁地域卡）
	host.chapter_popup = PanelContainer.new()
	host.chapter_popup.name = "ChapterPopup"
	host.chapter_popup.z_index = MAP_OVERLAY_Z + 1
	host.chapter_popup.clip_contents = false
	host.chapter_popup.position = Vector2(18, 82)
	var popup_box := UI.flat_box({
		"bg_color": Color("f7f0e2", 0.97),
		"corner_radius_top_left": 2, "corner_radius_top_right": 2,
		"corner_radius_bottom_left": 2, "corner_radius_bottom_right": 2,
		"shadow_size": 12,
		"shadow_offset": Vector2(0, 4),
		"shadow_color": Color(0.10, 0.07, 0.04, 0.26),
		"content_margin_left": 16.0,
		"content_margin_right": 16.0,
		"content_margin_top": 10.0,
		"content_margin_bottom": 11.0,
	}).duplicate() as StyleBoxFlat
	UI.set_panel_style(host.chapter_popup, popup_box)
	host.chapter_popup.draw.connect(func():
		var ps: Vector2 = host.chapter_popup.size
		if ps.x < 24.0 or ps.y < 24.0:
			return
		var t  = host._active_ui_theme()
		host.chapter_popup.draw_texture_rect(WASHI_TEX, Rect2(Vector2.ZERO, ps), true, Color(t.washi_tint))
		host.chapter_popup.draw_rect(Rect2(6.0, 0.0, ps.x - 12.0, 1.0), Color(t.top_hi))
		host.chapter_popup.draw_rect(Rect2(6.0, ps.y - 2.0, ps.x - 12.0, 2.0), Color(t.bottom_shade))
		HudSpecs.draw_wood_roller_v(host.chapter_popup, -4.0, -2.0, ps.y + 4.0, 8.0, 1.0)
		HudSpecs.draw_wood_roller_v(host.chapter_popup, ps.x - 4.0, -2.0, ps.y + 4.0, 8.0, -1.0))
	host.chapter_popup.visible = false
	host.map_view.add_child(host.chapter_popup)

	var popup_col  := VBoxContainer.new()
	UI.set_spacing(popup_col, 8)
	host.chapter_popup.add_child(popup_col)

	var popup_head  := HBoxContainer.new()
	UI.set_spacing(popup_head, 8)
	popup_col.add_child(popup_head)

	host._popup_head_title = Label.new()
	UI.set_copy(host._popup_head_title, GameText.battle_ui("expedition_page_canvas.build_chapter_plaque.host__popup_head_title_text"))
	UI.Typography.apply(host._popup_head_title, &"heading", 13)
	UI.set_ink(host._popup_head_title, Color("3a2b1d"))
	popup_head.add_child(host._popup_head_title)

	host._popup_total_label = Label.new()
	host._popup_total_label.name = "AtlasTotalProgress"
	host._popup_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host._popup_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI.Typography.apply(host._popup_total_label, &"caption", 11)
	UI.set_ink(host._popup_total_label, Color("826c51"))
	popup_head.add_child(host._popup_total_label)

	# 「回前沿」快捷钮收进印谱顶部，平时完全不打扰主画幅（仍保留快捷键 H）
	host.frontier_button = Button.new()
	host.frontier_button.name = "FrontierJumpButton"
	UI.set_copy(host.frontier_button, GameText.battle_ui("expedition_page_canvas.build_chapter_plaque.host_frontier_button_text"))
	host.frontier_button.focus_mode = Control.FOCUS_ALL
	host.frontier_button.custom_minimum_size = Vector2(62, 22)
	_style_cedar_action(host, host.frontier_button)
	host.frontier_button.icon = UIIcons.frontier_flag(true)
	host.frontier_button.expand_icon = false
	host.frontier_button.pressed.connect(host._jump_to_frontier)
	popup_head.add_child(host.frontier_button)

	host.chapter_list = GridContainer.new()
	host.chapter_list.columns = 4
	host.chapter_list.add_theme_constant_override("h_separation", 7)
	host.chapter_list.add_theme_constant_override("v_separation", 6)
	popup_col.add_child(host.chapter_list)


static func _sync_chapter_trigger_size(host: Control) -> void:
	if host.chapter_button == null or host.chapter_button.get_child_count() == 0:
		return
	var row  := host.chapter_button.get_child(0) as HBoxContainer
	if row == null:
		return
	var min_s  := row.get_combined_minimum_size()
	host.chapter_button.custom_minimum_size = Vector2(min_s.x + 22.0, maxf(46.0, min_s.y + 14.0))
	row.position = Vector2(10.0, roundf((host.chapter_button.custom_minimum_size.y - min_s.y) * 0.5))


static func _rebuild_chapter_popup_items(host: Control) -> void:
	if host.chapter_list == null or host.map_view == null:
		return
	var t  = host._active_ui_theme()
	for child in host.chapter_list.get_children():
		child.free()
	var summary: Array[Dictionary] = host.map_view.regions_summary()
	var current_name  := str(host.map_view.chapter_name)
	var total_cleared  := 0
	var total_stages  := 0
	for info in summary:
		total_cleared += int(info.get("cleared", 0))
		total_stages += int(info.get("total", 0))
	if host._popup_total_label != null:
		UI.set_copy(host._popup_total_label, "%d/%d" % [total_cleared, total_stages])

	for info in summary:
		var r  := int(info.get("region_index", 0))
		var name  := str(info.get("region_name", ""))
		var cleared  := int(info.get("cleared", 0))
		var total  := int(info.get("total", 0))
		var unlocked  := bool(info.get("unlocked", false))
		var is_current  := (name == current_name)
		var is_done  := (total > 0 and cleared >= total)

		var btn  := Button.new()
		UI.set_copy(btn, "")
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(142.0, 40.0)
		var num: String = CHAPTER_NUMERALS[r] if r < CHAPTER_NUMERALS.size() else str(r + 1)

		var normal := UI.make_box(Color(t.chip_active) if is_current else (Color(t.pocket) if unlocked else Color(t.pocket) * Color(1, 1, 1, 0.56)), Color.TRANSPARENT, 3)
		var hover  := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(t.pocket_hover) if unlocked else Color(t.hover)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("focus", hover)
		btn.add_theme_stylebox_override("pressed", hover)

		var inner  := HBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.set_spacing(inner, 7)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 7.0
		inner.offset_right = -16.0 if is_done else -7.0
		inner.offset_top = 5.0
		inner.offset_bottom = -5.0
		btn.add_child(inner)

		inner.add_child(UI.texture_rect(UIIcons.region_crest(r % REGION_UI_THEMES.size(), 28, unlocked), 28))

		var col  := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_spacing(col, 3)
		inner.add_child(col)

		var title_lbl  := Label.new()
		UI.set_copy(title_lbl, CopyFormat.meta(num, name))
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.Typography.apply(title_lbl, &"heading" if is_current else &"body")
		title_lbl.add_theme_font_size_override("font_size", 12)
		UI.set_ink(title_lbl, Color(t.ink) if unlocked else Color(t.muted) * Color(1, 1, 1, 0.72))
		col.add_child(title_lbl)

		var mini_beads  := Control.new()
		mini_beads.custom_minimum_size = Vector2(44, 7)
		mini_beads.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mini_beads.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var c_cleared  := cleared
		var c_total  := total
		var c_unlocked  := unlocked
		mini_beads.draw.connect(func():
			_draw_stage_beads(host, mini_beads, c_cleared, c_total, c_unlocked, 4.0, 3.0))
		col.add_child(mini_beads)

		if is_current or is_done:
			var acc_col  := Color(t.accent)
			var core_col  := Color(t.bg)
			btn.draw.connect(func():
				if is_current:
					btn.draw_rect(Rect2(0.0, 5.0, 3.0, btn.size.y - 10.0), acc_col)
				if is_done:
					var cx  := roundf(btn.size.x - 11.0)
					var cy  := roundf(btn.size.y * 0.5)
					btn.draw_rect(Rect2(cx - 4.0, cy - 1.0, 9.0, 3.0), acc_col)
					btn.draw_rect(Rect2(cx - 1.0, cy - 4.0, 3.0, 9.0), acc_col)
					btn.draw_rect(Rect2(cx - 3.0, cy - 3.0, 7.0, 7.0), acc_col)
					btn.draw_rect(Rect2(cx - 1.0, cy - 1.0, 3.0, 3.0), core_col)
					btn.draw_rect(Rect2(cx, cy, 1.0, 1.0), acc_col))

		var target_region  := r
		btn.pressed.connect(func():
			host.chapter_popup.hide()
			host.map_view.scroll_to_region(target_region, true))
		host.chapter_list.add_child(btn)


static func _apply_region_ui_theme(host: Control, region_idx: int, force := false) -> void:
	var idx  := maxi(0, region_idx) % REGION_UI_THEMES.size()
	if not force and idx == host._ui_theme_region and not host._ui_theme.is_empty():
		return
	host._ui_theme_region = idx
	var t: Dictionary = REGION_UI_THEMES[idx]
	host._ui_theme = t

	# 1) 左上垂穗漆木章牌（各章恒保深胡桃漆与暖象牙铭文高对比）
	if host.chapter_bar != null:
		host.chapter_bar.queue_redraw()
	if host._chapter_crest_frame != null:
		host._chapter_crest_frame.queue_redraw()
	if host.chapter_label != null:
		UI.set_ink(host.chapter_label, Color("f6ebd2"))
	if host.chapter_beads != null:
		host.chapter_beads.queue_redraw()
	if host.chapter_popup != null:
		host.chapter_popup.position = Vector2(18, 82)

	# 2) 十章印谱浮卷
	if host.chapter_popup != null:
		var pbox  := host.chapter_popup.get_theme_stylebox("panel") as StyleBoxFlat
		if pbox != null:
			pbox.bg_color = t.popup_bg
			pbox.shadow_color = t.shadow
		host.chapter_popup.queue_redraw()
		if host._popup_head_title != null:
			UI.set_ink(host._popup_head_title, t.ink)
		if host._popup_total_label != null:
			UI.set_ink(host._popup_total_label, t.muted)
		if host.frontier_button != null:
			UI.set_ink(host.frontier_button, t.accent)
			for st in ["font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
				host.frontier_button.add_theme_color_override(st, t.ink)
			var fhov  := host.frontier_button.get_theme_stylebox("hover") as StyleBoxFlat
			if fhov != null:
				fhov.bg_color = t.hover
		if host.chapter_popup.visible:
			_rebuild_chapter_popup_items(host)

	# 3) 右上战报关札
	if host.war_letter != null:
		var wbox  := host.war_letter.get_theme_stylebox("panel") as StyleBoxFlat
		if wbox != null:
			wbox.bg_color = t.bg
			wbox.shadow_color = t.shadow
		host.war_letter.queue_redraw()
	if host.stage_name != null:
		UI.set_ink(host.stage_name, t.ink)
	if host.wave_count != null:
		UI.set_ink(host.wave_count, t.muted)
	if host.war_letter_badge != null:
		UI.set_ink(host.war_letter_badge, t.accent)
	if host.stage_tactic != null:
		UI.set_ink(host.stage_tactic, t.ink)
	if host.status != null:
		UI.set_ink(host.status, t.muted)
	if host.reward_label != null:
		var dark_r := bool(t.get("dark", false))
		host.reward_label.add_theme_color_override("default_color", t.ink if dark_r else Color("4c3b29"))
		UIIcons.set_surface(host.reward_label, &"dark" if dark_r else &"light")
	if host.enemy_strip != null:
		var hab_tint: Color = Color(t.habitat_tint) if t.has("habitat_tint") else Color.WHITE
		if bool(t.get("dark", false)):
			hab_tint = hab_tint.lerp(Color("5c4f49"), 0.36)
		for slot in host.enemy_strip.get_children():
			if slot is Button:
				var nb  := slot.get_theme_stylebox("normal") as StyleBoxFlat
				if nb != null:
					nb.bg_color = t.pocket
					nb.shadow_color = t.shadow
				var hb  := slot.get_theme_stylebox("hover") as StyleBoxFlat
				if hb != null:
					hb.bg_color = t.pocket_hover
				var pb  := slot.get_theme_stylebox("pressed") as StyleBoxFlat
				if pb != null:
					pb.bg_color = t.chip_active
				var hab  := slot.find_child("HabitatBackdrop", false, false) as TextureRect
				if hab != null:
					hab.modulate = hab_tint

	# 4) 右下四件独立案台器物：随十章昼夜与地域氛围柔和受光
	host._refresh_team_icons()
	var dark_ui  := bool(t.get("dark", false))
	var surf: StringName = &"dark" if dark_ui else &"light"
	if host.roster_pill_button != null:
		if host._roster_pill_icon != null:
			host._roster_pill_icon.texture = UIIcons.texture_at("party", 24, surf)
		if host._roster_pill_label != null:
			UI.set_ink(host._roster_pill_label, Color(t.ink))
		if host.roster_pill_button is ArtifactBtn:
			(host.roster_pill_button as ArtifactBtn).set_ambient(dark_ui, Color(t.accent))
	if host.oil_button != null:
		host._refresh_team_oil_button()
	if host.charm_prep_button != null:
		if host.charm_prep_button is ArtifactBtn:
			(host.charm_prep_button as ArtifactBtn).set_ambient(dark_ui, Color(t.accent))
		host._refresh_team_charm_button()
	_refresh_start_button_theme(host)


static func _refresh_start_button_theme(host: Control) -> void:
	if host.start_button == null:
		return
	var idx  := clampi(maxi(0, host._ui_theme_region), 0, REGION_CTA_PALETTES.size() - 1)
	var pal: Dictionary = REGION_CTA_PALETTES[idx]
	var t  = host._active_ui_theme()
	var dark_ui  := bool(t.get("dark", false))
	var colors: Array = pal.start if host._start_button_mode == "start" else pal.retry
	var art_btn := host.start_button as ArtifactBtn
	if art_btn != null:
		var variant := "%s|%s|%s|%s|normal" % [String(colors[0]), String(colors[1]), String(colors[2]), String(colors[3])]
		art_btn.set_variant(variant)
		art_btn.set_ambient(dark_ui, Color(String(colors[3])))
		art_btn.whisper_text = host.start_button.text
		art_btn.action_caption = host.start_button.text
		art_btn.accessibility_name = host.start_button.text
		var glyph := GameText.battle_ui("expedition_artifacts.seal_march")
		if not host._locked_preview.is_empty() and host._start_button_mode != "occupied":
			glyph = GameText.battle_ui("expedition_artifacts.seal_locked")
		elif host._start_button_mode in ["retry", "occupied"]:
			glyph = GameText.battle_ui("expedition_artifacts.seal_battle")
		art_btn.seal_glyph = glyph
		art_btn.seal_glyph_color = Color("fff7df") if not host.start_button.disabled else Color("e8dfd0")
		art_btn.queue_redraw()
	if host._start_button_mode == "occupied":
		var team := int(host._resume_team)
		if team >= 0:
			if host.start_button.has_meta("ui_icon_player"):
				host.start_button.get_meta("ui_icon_player").set_symbol("", &"light")
			if host.start_button.has_meta("ui_icon_id"):
				host.start_button.remove_meta("ui_icon_id")
			host.start_button.icon = UIIcons.team_banner(team, 22)
			host.start_button.add_theme_constant_override("icon_max_width", 22)
			host.start_button.add_theme_color_override("icon_disabled_color", Color(0, 0, 0, 0))


static func _refresh_enemy_strip(host: Control, entry: Dictionary) -> void:
	if host.enemy_strip == null:
		return
	for child in host.enemy_strip.get_children():
		host.enemy_strip.remove_child(child)
		child.queue_free()
	var visuals: Array = entry.get("enemy_visuals", [])
	host.enemy_strip.visible = not visuals.is_empty()
	if visuals.is_empty():
		return
	var compact := visuals.size() > 4
	var slot_width := 38 if compact else 48
	# 同关敌阵预览共用同一像素密度倍率，保留魔物原画真实体型高矮差（如巨像与沼鼠同颗粒粗细）
	var shared_enemy_scale  := PixelActor.shared_pixel_scale(host._library, visuals, Vector2(slot_width - 10.0, 34.0), 54.0, 0.85, 0.30, 0.05)
	var is_duel  := bool(entry.get("duel", false))
	var names_by_visual  := {}
	for meta in entry.get("enemy_entries", []):
		if meta is Dictionary:
			names_by_visual[String(meta.get("visual", ""))] = String(meta.get("name", ""))
	for i in visuals.size():
		var visual  := str(visuals[i])
		var slot  := Button.new()
		slot.name = "EnemyPreview_" + visual.replace("/", "_")
		var is_boss  := is_duel and i == 0
		var m_info: Dictionary = host._codex_monsters.get(visual, {})
		var seen  := bool(m_info.get("seen", false)) or bool(m_info.get("defeated", false))
		var masked  := not seen
		var group  := GameCatalogView.character_group_id(visual)
		var is_human  := visual.begins_with("Humans/")

		# Clean frameless recessed specimen pocket adapting to current region theme.
		var t  = host._active_ui_theme()
		var box := UI.flat_box({
			"bg_color": Color(t.pocket),
			"corner_radius_top_left": 3, "corner_radius_top_right": 3,
			"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
			"shadow_size": 1,
			"shadow_offset": Vector2(0, 1),
			"shadow_color": Color(t.shadow),
			"content_margin_left": 0,
			"content_margin_top": 0,
			"content_margin_right": 0,
			"content_margin_bottom": 0,
		}).duplicate() as StyleBoxFlat
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var s  := box.duplicate()
			if st == "hover":
				s.bg_color = Color(t.pocket_hover)
				s.shadow_size = 3
				s.shadow_offset = Vector2(0, 2)
			elif st == "pressed" or st == "hover_pressed":
				s.bg_color = Color(t.chip_active)
			slot.add_theme_stylebox_override(st, s)
		slot.custom_minimum_size = Vector2(slot_width, 44)
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		# Exact CodexHabitat pixel lineage background (100% unified with CodexCard!).
		var habitat_rect  := TextureRect.new()
		habitat_rect.name = "HabitatBackdrop"
		habitat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		habitat_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		habitat_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		habitat_rect.stretch_mode = TextureRect.STRETCH_SCALE
		habitat_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		habitat_rect.offset_left = 1.0
		habitat_rect.offset_right = -1.0
		habitat_rect.offset_top = 1.0
		habitat_rect.offset_bottom = -1.0
		habitat_rect.texture = Habitat.card_texture(group, is_human, masked, false)
		var h_tint := Color(t.habitat_tint) if t.has("habitat_tint") else Color.WHITE
		if bool(t.get("dark", false)):
			h_tint = h_tint.lerp(Color("5c4f49"), 0.36)
		habitat_rect.modulate = h_tint
		slot.add_child(habitat_rect)

		# Exact CodexCard PixelActor framing (ground_ratio = 0.84, calm at rest, wakes softly on hover!).
		var actor  := PixelActor.new()
		actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		actor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		actor.offset_left = 1.0
		actor.offset_right = -1.0
		actor.offset_top = 1.0
		actor.offset_bottom = -1.0
		actor.focus_idle_camera = true
		actor.preserve_relative_size = false
		actor.uniform_pixel_scale = shared_enemy_scale
		actor.ground_ratio = 0.88
		actor.set_visual(host._library, visual)
		actor.set_motion_enabled(false)
		actor.modulate = Color.WHITE if seen else CodexCard.SILHOUETTE_TINT
		slot.add_child(actor)
		slot.mouse_entered.connect(func(): actor.set_motion_enabled(host._motion_enabled and seen))
		slot.mouse_exited.connect(func(): actor.set_motion_enabled(false))

		if is_boss:
			# Subtle gilded bottom line marking the regional boss (matches CodexCard selected bar language).
			var boss_bar  := ColorRect.new()
			boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			boss_bar.color = Color("cfa14b")
			boss_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			boss_bar.offset_left = 6.0
			boss_bar.offset_right = -6.0
			boss_bar.offset_top = -2.0
			boss_bar.offset_bottom = 0.0
			slot.add_child(boss_bar)

		if masked:
			var q  := Label.new()
			UI.set_copy(q, "?")
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			q.mouse_filter = Control.MOUSE_FILTER_IGNORE
			q.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			UI.Typography.apply(q, &"display", 14)
			UI.set_ink(q, Color("f7eed7"))
			q.add_theme_color_override("font_shadow_color", Color(0.08, 0.06, 0.04, 0.78))
			q.add_theme_constant_override("shadow_offset_x", 0)
			q.add_theme_constant_override("shadow_offset_y", 1)
			q.add_theme_constant_override("shadow_outline_size", 3)
			slot.add_child(q)
		if seen:
			var profile: Dictionary = GameCatalogView.character_profiles().get(visual, {})
			var heading := str(names_by_visual.get(visual, ""))
			if heading.is_empty(): heading = GameCatalogView.character_title(visual)
			var skill := str(profile.get("skill_name", ""))
			if not skill.is_empty(): heading += " " + skill
			var effect := str(profile.get("effect", "")) if m_info.get("defeated", false) else ""
			slot.accessibility_description = effect
			slot.accessibility_name = heading
		else:
			slot.accessibility_name = GameText.battle_ui("report.unknown_enemy")
		slot.pressed.connect(func(): host.codex_monster_requested.emit(visual))
		host.enemy_strip.add_child(slot)


static func _pin_war_letter_top_right(host: Control) -> void:
	if host.war_letter == null or host.map_view == null:
		return
	var min_sz  = host.war_letter.get_combined_minimum_size()
	var w  := maxf(184.0, ceilf(min_sz.x))
	var h  := maxf(64.0, ceilf(min_sz.y))
	host.war_letter.anchor_left = 1.0
	host.war_letter.anchor_right = 1.0
	host.war_letter.anchor_top = 0.0
	host.war_letter.anchor_bottom = 0.0
	host.war_letter.offset_right = -18.0
	host.war_letter.offset_left = -18.0 - w
	host.war_letter.offset_top = 16.0
	host.war_letter.offset_bottom = 16.0 + h
