extends RefCounted

const Facts = preload("res://scripts/views/codex/codex_fact_table.gd")
## Builds and draws the folio, card frames and book chrome.


const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const Specs = preload("res://scripts/views/codex/codex_page_specs.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const OverlayScroll = preload("res://scripts/views/shared/widgets/overlay_scroll_container.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const BookChrome = preload("res://scripts/views/codex/codex_book_chrome.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const NpcPortrait = preload("res://scripts/views/camp/neighbors/camp_npc_portrait.gd")
const CodexContract = preload("res://scripts/contracts/codex_contract.gd")
const DeskArt = preload("res://scripts/views/codex/codex_desk_art.gd")
const CodexIcons = preload("res://scripts/views/codex/codex_icons.gd")
const MarginSlip = preload("res://scripts/views/codex/codex_margin_slip.gd")
const InteractiveLayer = preload("res://scripts/views/codex/codex_interactive_layer.gd")
const FIGURE_DEPTH_SHADER = preload("res://assets/ui/materials/codex_figure_depth.gdshader")
const BOOK_DESK_SHADER = preload("res://assets/ui/materials/codex_book.gdshader")
static var VOLUME_TABS := Specs.VOLUME_TABS
const BOOK_LEFT = Specs.BOOK_LEFT
const BOOK_TOP = Specs.BOOK_TOP
const BOOK_RIGHT_MARGIN = Specs.BOOK_RIGHT_MARGIN
const BOOK_BOTTOM_MARGIN = Specs.BOOK_BOTTOM_MARGIN
const SPINE_RATIO = Specs.SPINE_RATIO
const PAGE_PAD_OUTER = Specs.PAGE_PAD_OUTER
const PAGE_PAD_GUTTER = Specs.PAGE_PAD_GUTTER
const PAGE_PAD_TOP = Specs.PAGE_PAD_TOP
const PAGE_PAD_BOTTOM = Specs.PAGE_PAD_BOTTOM
const CARD_GAP_H = Specs.CARD_GAP_H
const CARD_GAP_V = Specs.CARD_GAP_V


static func _book_rect(host: Control) -> Rect2:
	var w  := maxf(640.0, host.size.x)
	var h  := maxf(440.0, host.size.y)
	return Rect2(BOOK_LEFT, BOOK_TOP, w - BOOK_LEFT - BOOK_RIGHT_MARGIN, h - BOOK_TOP - BOOK_BOTTOM_MARGIN)


static func _spine_x(host: Control) -> float:
	var b  = _book_rect(host)
	return floorf(b.position.x + b.size.x * SPINE_RATIO)


static func _left_page_rect(host: Control) -> Rect2:
	var b  = _book_rect(host)
	var sx  = _spine_x(host)
	return Rect2(
		b.position.x + PAGE_PAD_OUTER,
		b.position.y + PAGE_PAD_TOP,
		sx - b.position.x - PAGE_PAD_OUTER - PAGE_PAD_GUTTER,
		b.size.y - PAGE_PAD_TOP - PAGE_PAD_BOTTOM
	)


static func _right_page_rect(host: Control) -> Rect2:
	var b  = _book_rect(host)
	var sx  = _spine_x(host)
	return Rect2(
		sx + PAGE_PAD_GUTTER,
		b.position.y + PAGE_PAD_TOP,
		b.end.x - sx - PAGE_PAD_GUTTER - PAGE_PAD_OUTER,
		b.size.y - PAGE_PAD_TOP - PAGE_PAD_BOTTOM
	)


static func _draw_book_overlay(host: Control) -> void:
	if host.book_overlay == null or host.size.x < 120.0:
		return
	var show_chop  = host.active_volume != CodexContract.VOLUME_ALMANAC
	var show_curls  = (host.active_volume == CodexContract.VOLUME_ALMANAC) or (host.active_volume == CodexContract.VOLUME_REGIONS) or (host.active_volume == CodexContract.VOLUME_ITEMS) or (show_chop and host._current_order().size() > 1)
	BookChrome.draw_book_overlay(
		host.book_overlay, _book_rect(host), _spine_x(host),
		show_chop, show_curls, host._turn_progress, host._turn_dir, host._curl_prev_t, host._curl_next_t, host._stamp_pulse)
	var b := _book_rect(host)
	# Codex 10.0：满卷鎏金「满」小印（左页卷名右侧空旷和纸，≥11px 红线，绝不与计数撞车）
	if host.is_volume_mastered(host.active_volume):
		var mr := Rect2(roundf(b.position.x + PAGE_PAD_OUTER + 94.0), roundf(b.position.y + PAGE_PAD_TOP + 2.0), 18.0, 18.0)
		host.book_overlay.draw_rect(mr, Color("a63a2a", 0.90))
		host.book_overlay.draw_rect(mr.grow(-1.0), Color("e6c470", 0.78), false, 1.0)
		var full_glyph := GameText.codex_ui("codex_v10.stamp.full")
		var fw := Typography.text_width(Typography.SECTION, full_glyph, 11)
		Typography.draw_text(host.book_overlay, Typography.SECTION, Vector2(roundf(mr.position.x + (mr.size.x - fw) * 0.5), mr.position.y + 13.0), full_glyph, 11, Color("fbf3df"))
	# Codex 10.0：藏书「赏」朱砂印（与右下「博物」章精确垂直对齐，落于右页右下留白处）
	if host.is_current_favorite():
		var fr := Rect2(roundf(b.end.x - 50.0), roundf(b.end.y - 74.0), 22.0, 22.0)
		var bloom: float = 1.0 + float(host._stamp_pulse) * 0.25
		host.book_overlay.draw_rect(fr, Color("a83929", 0.14 * bloom))
		host.book_overlay.draw_rect(fr, Color("a83929", 0.80), false, 1.4)
		host.book_overlay.draw_rect(fr.grow(-2.0), Color("a83929", 0.34), false, 1.0)
		var fav_glyph := GameText.codex_ui("codex_v10.stamp.appreciated")
		var gw := Typography.text_width(Typography.SECTION, fav_glyph, 11)
		Typography.draw_text(host.book_overlay, Typography.SECTION, Vector2(roundf(fr.position.x + (fr.size.x - gw) * 0.5), fr.position.y + 15.5), fav_glyph, 11, Color("a83929", 0.88))


static func _focus_ring(_host: Control, _radius := 2) -> StyleBox:
	return UI.focus_ring()


static func _hairline(host: Control, color := Color(0.42, 0.34, 0.24, 0.16)) -> ColorRect:
	var line  := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func _apply_ink_tab_skin(host: Control, btn: Button, compact := false, brush_mark := false) -> void:
	var pad_x  := 6.0 if compact else 8.0
	var pad_y  := 3.0 if compact else 4.0
	var normal := UI.flat_box({
		"bg_color": Color(0.0, 0.0, 0.0, 0.0),
		"corner_radius_top_left": 2, "corner_radius_top_right": 2,
		"corner_radius_bottom_left": 2, "corner_radius_bottom_right": 2,
		"content_margin_left": pad_x,
		"content_margin_right": pad_x,
		"content_margin_top": pad_y,
		"content_margin_bottom": pad_y + (3.0 if brush_mark else 1.0),
	})

	var hover  := normal.duplicate()
	hover.bg_color = Color(0.46, 0.36, 0.24, 0.13)
	hover.border_width_bottom = 1
	hover.border_color = Color(0.56, 0.40, 0.24, 0.36)

	var pressed  := normal.duplicate()
	pressed.bg_color = Color(0.0, 0.0, 0.0, 0.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_stylebox_override("focus", _focus_ring(host, 2))
	UI.set_ink(btn, UI.MUTED)
	btn.add_theme_color_override("font_disabled_color", UI.FAINT)
	btn.add_theme_color_override("font_hover_color", UI.INK)
	btn.add_theme_color_override("font_pressed_color", UI.SEAL)
	btn.add_theme_color_override("font_hover_pressed_color", UI.SEAL)
	if brush_mark:
		btn.draw.connect(host._draw_brush_mark.bind(btn))


static func _draw_brush_mark(host: Control, btn: Button) -> void:
	if not btn.button_pressed:
		return
	var s  := btn.size
	if s.x < 12.0 or s.y < 10.0:
		return
	# 手绘朱笔晕染与自左向右「一笔撇出」起收锋细笔
	var p  := clampf(host._brush_progress, 0.15, 1.0)
	var cx  := s.x * 0.5
	var y_base  := s.y - 2.5
	var hw  := minf(15.0, s.x * 0.32)
	var x0  := cx - hw
	var x1  := lerpf(x0 + 4.0, cx + hw, p)
	var span  := x1 - x0
	btn.draw_circle(Vector2(cx, s.y * 0.46), minf(s.x, s.y) * 0.42, Color("9e4232", 0.055 * p))
	var brush  := PackedVector2Array([
		Vector2(x0, y_base + 0.3),
		Vector2(x0 + span * 0.32, y_base - 1.1),
		Vector2(x0 + span * 0.72, y_base - 0.9),
		Vector2(x1, y_base - 0.1),
		Vector2(x0 + span * 0.70, y_base + 1.1),
		Vector2(x0 + span * 0.30, y_base + 1.0),
	])
	btn.draw_colored_polygon(brush, Color("9e4232", 0.82))


static func _apply_bookmark_tab_skin(host: Control, btn: Button, base_bg: Color) -> void:
	# 右缘织锦露耳书签：常态为织锦色阶，选中态为连体和纸白签（四边均零外描边，通过绘制呈现右沿朱丝织边）
	var normal := UI.flat_box({
		"bg_color": base_bg,
		"corner_radius_top_right": 5,
		"corner_radius_bottom_right": 5,
		"shadow_color": Color(0.05, 0.03, 0.01, 0.28),
		"shadow_size": 4,
		"shadow_offset": Vector2(2, 2),
		"content_margin_left": 8.0,
		"content_margin_right": 10.0,
		"content_margin_top": 10.0,
		"content_margin_bottom": 10.0,
	})

	var hover  := normal.duplicate()
	hover.bg_color = base_bg.lightened(0.10)

	var active := UI.flat_box({
		"bg_color": Color("f4eddc"),
		"corner_radius_top_right": 5,
		"corner_radius_bottom_right": 5,
		"shadow_color": Color(0.05, 0.03, 0.01, 0.22),
		"shadow_size": 3,
		"shadow_offset": Vector2(3, 2),
		"content_margin_left": 10.0,
		"content_margin_right": 12.0,
		"content_margin_top": 10.0,
		"content_margin_bottom": 10.0,
	})

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", active)
	btn.add_theme_stylebox_override("hover_pressed", active)
	btn.add_theme_stylebox_override("focus", _focus_ring(host, 3))
	UI.set_ink(btn, Color("e7dac3"))
	btn.add_theme_color_override("font_hover_color", Color("fbf3df"))
	btn.add_theme_color_override("font_pressed_color", UI.INK)
	btn.add_theme_color_override("font_hover_pressed_color", UI.INK)


static func _build_ui(host: Control) -> void:
	# ── 0. 全像素书斋案台 + 精装手绘书本体底画（560×350 2× NEAREST + 曲面宣纸烛光着色器） ──
	host.desk_backdrop = TextureRect.new()
	host.desk_backdrop.name = "CodexDeskBackdrop"
	host.desk_backdrop.texture = DeskArt.get_base_texture()
	host.desk_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	host.desk_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	host.desk_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	host.desk_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.desk_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._desk_mat = ShaderMaterial.new()
	host._desk_mat.shader = BOOK_DESK_SHADER
	host._desk_mat.set_shader_parameter("lantern_level", host._lantern_level)
	host._desk_mat.set_shader_parameter("spine_u", SPINE_RATIO)
	host.desk_backdrop.material = host._desk_mat
	host.add_child(host.desk_backdrop)

	# 动态垂坠朱丝书签带绘制层（位于案台之上、书页内容之下，支持轻拉伸缩与阻尼摇摆）
	host.ribbon_layer = Control.new()
	host.ribbon_layer.name = "HangingRibbonLayer"
	host.ribbon_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.ribbon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.ribbon_layer.draw.connect(host._draw_hanging_ribbon)
	host.add_child(host.ribbon_layer)

	# ── 1. 右缘织锦露耳书签栏（彻底替代顶栏浏览器标签！） ──
	host.tabs_rail = Control.new()
	host.tabs_rail.name = "BookmarkTabsRail"
	host.tabs_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(host.tabs_rail)

	for spec in VOLUME_TABS:
		var vid  := String(spec.id)
		var btn  := Button.new()
		btn.name = "VolumeTab_" + vid
		UI.set_copy(btn, String(spec.label))
		btn.toggle_mode = true
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(btn, &"section", 14)
		btn.add_theme_constant_override("line_spacing", 2)
		_apply_bookmark_tab_skin(host, btn, spec.bg)
		btn.draw.connect(host._draw_bookmark_craft.bind(btn, vid))
		btn.mouse_entered.connect(host._animate_bookmark_hover.bind(vid, true))
		btn.mouse_exited.connect(host._animate_bookmark_hover.bind(vid, false))
		btn.pressed.connect(func():
			if vid != host.active_volume:
				host.sound_requested.emit("volume_turn")
				host._select_volume(vid, true))
		host.tabs_rail.add_child(btn)
		host.volume_buttons[vid] = btn

	# ── 2. 摊开书页内容承载层（左页 + 右页） ──
	host.spread_host = Control.new()
	host.spread_host.name = "CodexSpreadHost"
	host.spread_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.spread_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(host.spread_host)

	host.left_page_host = Control.new()
	host.left_page_host.name = "LeftDirectoryPage"
	host.left_page_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.spread_host.add_child(host.left_page_host)

	host.right_page_host = Control.new()
	host.right_page_host.name = "RightMonographPage"
	host.right_page_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.spread_host.add_child(host.right_page_host)

	_build_left_directory(host)
	_build_right_monograph(host)
	host.gallery_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float): host._queue_visible_plates())
	host.gallery_scroll.resized.connect(host._queue_visible_plates)
	host.gallery_grid.sort_children.connect(host._queue_visible_plates)
	host.upcoming_grid.sort_children.connect(host._queue_visible_plates)

	# ── 3. 顶层物理光影叠加层（中缝书脊折影、线装丝痕、博物小印、页角折痕） ──
	host.book_overlay = Control.new()
	host.book_overlay.name = "BookPhysicalOverlay"
	host.book_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.book_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.book_overlay.draw.connect(host._draw_book_overlay)
	host.add_child(host.book_overlay)

	# ── 4. 左右页底可拖拽卷曲翻页折角热区 ──
	host.curl_prev_btn = Button.new()
	host.curl_prev_btn.name = "PrevPageCurl"
	host.curl_prev_btn.flat = true
	host.curl_prev_btn.set_meta("ui_custom_feedback", true)
	host.curl_prev_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		host.curl_prev_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	host.curl_prev_btn.mouse_entered.connect(func():
		host._curl_prev_hover = true
		host._animate_curl(false, 1.0)
		host._show_whisper(host.curl_prev_btn.get_global_rect().get_center() + Vector2(18, -22), GameText.codex_ui("codex_v9.whisper.prev_page")))
	host.curl_prev_btn.mouse_exited.connect(func():
		host._curl_prev_hover = false
		if host._drag_curl_dir != -1:
			host._animate_curl(false, 0.0)
		host._hide_whisper())
	host.curl_prev_btn.gui_input.connect(host._on_curl_gui_input.bind(false))
	host.curl_prev_btn.pressed.connect(func():
		if not host._drag_curl_consumed:
			host._kick_curl(false)
			host._step_detail(-1)
		host._drag_curl_consumed = false)
	host.add_child(host.curl_prev_btn)

	host.curl_next_btn = Button.new()
	host.curl_next_btn.name = "NextPageCurl"
	host.curl_next_btn.flat = true
	host.curl_next_btn.set_meta("ui_custom_feedback", true)
	host.curl_next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		host.curl_next_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	host.curl_next_btn.mouse_entered.connect(func():
		host._curl_next_hover = true
		host._animate_curl(true, 1.0)
		host._show_whisper(host.curl_next_btn.get_global_rect().get_center() + Vector2(-18, -22), GameText.codex_ui("codex_v9.whisper.next_page")))
	host.curl_next_btn.mouse_exited.connect(func():
		host._curl_next_hover = false
		if host._drag_curl_dir != 1:
			host._animate_curl(true, 0.0)
		host._hide_whisper())
	host.curl_next_btn.gui_input.connect(host._on_curl_gui_input.bind(true))
	host.curl_next_btn.pressed.connect(func():
		if not host._drag_curl_consumed:
			host._kick_curl(true)
			host._step_detail(1)
		host._drag_curl_consumed = false)
	host.add_child(host.curl_next_btn)

	# ── 4b. 全六卷共用单步跨卷回溯微印（跨卷跳转后浮现于左页左上书缘，点击或 Backspace 返原卷原页） ──
	host.back_volume_btn = Button.new()
	host.back_volume_btn.name = "BackVolumeStamp"
	host.back_volume_btn.visible = false
	CodexIcons.configure_seal_filter_button(
		host.back_volume_btn,
		"back",
		GameText.codex_ui("codex_v10.whisper.back"),
		host._show_whisper,
		host._hide_whisper,
		UI.SEAL
	)
	host.back_volume_btn.toggle_mode = false
	host.back_volume_btn.custom_minimum_size = Vector2(22, 22)
	host.back_volume_btn.pressed.connect(host._return_to_previous_volume)
	host.add_child(host.back_volume_btn)

	# ── 5. 案头拟物交互总层（行灯烛火、黄铜放大镜、朱丝书签带拉动与淡墨悬停低语） ──
	host.interactive_layer = InteractiveLayer.new()
	host.interactive_layer.set_motion_enabled(host.motion_enabled)
	host.interactive_layer.loupe_inspect_fn = host._inspect_under_loupe
	host.interactive_layer.lantern_toggled.connect(host._on_lantern_toggled)
	host.interactive_layer.loupe_toggled.connect(host._on_loupe_toggled)
	host.interactive_layer.ribbon_pulled.connect(host._on_ribbon_pulled)
	host.interactive_layer.seal_box_pressed.connect(host._on_seal_box_pressed)
	host.interactive_layer.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.add_child(host.interactive_layer)


static func _draw_bookmark_craft(host: Control, btn: Button, vid: String) -> void:
	var s  := btn.size
	if s.x < 10.0 or s.y < 10.0:
		return
	var is_active  = (vid == host.active_volume)
	if is_active:
		# 激活态：与右页无缝连体 + 右沿 3px 雅致朱砂织带边 + 顶部受光
		btn.draw_rect(Rect2(0.0, 0.0, s.x - 4.0, 1.0), Color(1.0, 0.99, 0.95, 0.85))
		btn.draw_rect(Rect2(s.x - 4.0, 4.0, 3.0, s.y - 8.0), UI.SEAL)
		btn.draw_rect(Rect2(0.0, s.y - 1.5, s.x - 4.0, 1.5), Color(0.24, 0.18, 0.12, 0.12))
	else:
		# 非激活态：左缘书页切口暗影 + 极轻金线织边
		btn.draw_rect(Rect2(0.0, 0.0, 5.0, s.y), Color(0.08, 0.05, 0.02, 0.26))
		btn.draw_rect(Rect2(s.x - 5.0, 8.0, 1.0, s.y - 16.0), Color("e2c996", 0.28))
	if host.is_volume_mastered(vid):
		# 满卷鎏金顶丝与角结
		btn.draw_rect(Rect2(6.0, 2.0, maxf(4.0, s.x - 12.0), 1.5), Color("e2be69", 0.85))
		btn.draw_rect(Rect2(s.x - 9.0, 5.0, 3.0, 3.0), Color("e2be69", 0.90))


static func _build_left_directory(host: Control) -> void:
	var root  := VBoxContainer.new()
	root.name = "LeftDirectoryRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.set_spacing(root, 6)
	host.left_page_host.add_child(root)

	# 眉行：古籍朱砂竖引 + 卷名 + 轻墨计数 + 回程朱丝折签（按需）；彻底移除啰嗦的放大镜与「未录」开关
	var top_row  := HBoxContainer.new()
	top_row.name = "DirectoryHeader"
	UI.set_spacing(top_row, 8)
	root.add_child(top_row)

	var title_bar  := ColorRect.new()
	title_bar.color = Color(UI.SEAL.r, UI.SEAL.g, UI.SEAL.b, 0.78)
	title_bar.custom_minimum_size = Vector2(2.5, 16)
	title_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(title_bar)

	host.volume_title_label = Label.new()
	host.volume_title_label.name = "VolumeTitle"
	UI.set_copy(host.volume_title_label, GameText.codex_ui("codex_page_canvas.build_left_directory.host_volume_title_label_text"))
	Typography.apply(host.volume_title_label, &"heading")
	UI.set_ink(host.volume_title_label, UI.INK)
	top_row.add_child(host.volume_title_label)

	var sp  := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sp)

	host.tally_label = Label.new()
	host.tally_label.name = "CollectionCount"
	host.tally_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Typography.apply(host.tally_label, &"caption")
	UI.set_ink(host.tally_label, Color("8a7c68"))
	top_row.add_child(host.tally_label)

	# 系谱筛行 + 右端统一三态收录快筛印章（全部 / 已录 / 未录，与器物卷 100% 同构）
	var filter_row := HBoxContainer.new()
	filter_row.name = "DirectoryFilterRow"
	UI.set_spacing(filter_row, 4)
	root.add_child(filter_row)

	host.lineage_bar = HFlowContainer.new()
	host.lineage_bar.name = "LineageBar"
	host.lineage_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.lineage_bar.add_theme_constant_override("h_separation", 6)
	host.lineage_bar.add_theme_constant_override("v_separation", 2)
	filter_row.add_child(host.lineage_bar)

	host.collection_filter_btn = Button.new()
	host.collection_filter_btn.name = "CollectionFilterSeal"
	host.collection_filter_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CodexIcons.configure_seal_filter_button(
		host.collection_filter_btn,
		"all",
		GameText.codex_ui("codex_v10.whisper.filter_all"),
		host._show_whisper,
		host._hide_whisper,
		Color("4c6b53")
	)
	host.collection_filter_btn.pressed.connect(host._cycle_collection_filter)
	filter_row.add_child(host.collection_filter_btn)

	root.add_child(_hairline(host))

	# 左页 3 列标本贴画墙
	host.gallery_scroll = OverlayScroll.new()
	host.gallery_scroll.name = "GalleryScroll"
	host.gallery_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.gallery_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.gallery_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.gallery_scroll.follow_focus = true
	root.add_child(host.gallery_scroll)

	var margin  := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 12)
	host.gallery_scroll.add_child(margin)

	var scroll_body  := VBoxContainer.new()
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.mouse_filter = Control.MOUSE_FILTER_PASS
	UI.set_spacing(scroll_body, 14)
	margin.add_child(scroll_body)

	host.gallery_grid = GridContainer.new()
	host.gallery_grid.name = "GalleryGrid"
	host.gallery_grid.columns = 3
	host.gallery_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.gallery_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	host.gallery_grid.add_theme_constant_override("h_separation", CARD_GAP_H)
	host.gallery_grid.add_theme_constant_override("v_separation", CARD_GAP_V)
	scroll_body.add_child(host.gallery_grid)

	host.upcoming_section = VBoxContainer.new()
	host.upcoming_section.name = "UpcomingSection"
	host.upcoming_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.upcoming_section.mouse_filter = Control.MOUSE_FILTER_PASS
	UI.set_spacing(host.upcoming_section, 10)
	scroll_body.add_child(host.upcoming_section)

	var seal_row  := HBoxContainer.new()
	UI.set_spacing(seal_row, 10)
	host.upcoming_section.add_child(seal_row)
	seal_row.add_child(_hairline(host))

	host.upcoming_toggle_btn = Button.new()
	host.upcoming_toggle_btn.name = "UpcomingToggle"
	host.upcoming_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Typography.apply(host.upcoming_toggle_btn, &"caption")
	_apply_ink_tab_skin(host, host.upcoming_toggle_btn, true)
	host.upcoming_toggle_btn.pressed.connect(func():
		host.sound_requested.emit("paper")
		host.rumors_expanded = not host.rumors_expanded
		host._rebuild_lineage_bar()
		host._apply_filters(false))
	seal_row.add_child(host.upcoming_toggle_btn)
	seal_row.add_child(_hairline(host))

	host.upcoming_grid = GridContainer.new()
	host.upcoming_grid.name = "UpcomingGrid"
	host.upcoming_grid.columns = 3
	host.upcoming_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.upcoming_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	host.upcoming_grid.add_theme_constant_override("h_separation", CARD_GAP_H)
	host.upcoming_grid.add_theme_constant_override("v_separation", CARD_GAP_V)
	host.upcoming_grid.hide()
	host.upcoming_section.add_child(host.upcoming_grid)

	host.empty_box = VBoxContainer.new()
	host.empty_box.name = "EmptyState"
	host.empty_box.alignment = BoxContainer.ALIGNMENT_CENTER
	host.empty_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(host.empty_box, 8)
	var empty_label  := Label.new()
	UI.set_copy(empty_label, GameText.codex_ui("codex_page_canvas.build_left_directory.empty_label_text"))
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Typography.apply(empty_label, &"body")
	empty_label.theme_type_variation = &"WashiCaptionMuted"
	host.empty_box.add_child(empty_label)
	host.empty_reset = Button.new()
	host.empty_reset.name = "ResetFilters"
	UI.set_copy(host.empty_reset, GameText.codex_ui("codex_page_canvas.build_left_directory.host_empty_reset_text"))
	host.empty_reset.theme_type_variation = "QuietButton"
	host.empty_reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	host.empty_reset.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host.empty_reset.pressed.connect(host._reset_filters)
	host.empty_box.add_child(host.empty_reset)
	host.empty_box.hide()
	scroll_body.add_child(host.empty_box)


static func _build_right_monograph(host: Control) -> void:
	# 右页：直接印于和纸页上的博物单页考据（零侧栏白盒子，零关闭叉，常驻对开）
	host.detail_drawer = VBoxContainer.new()
	host.detail_drawer.name = "DetailDrawer"
	host.detail_drawer.minimum_size_changed.connect(_fit_monograph.bind(host), CONNECT_DEFERRED)
	host.detail_drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.set_spacing(host.detail_drawer, 8)
	host.detail_drawer.gui_input.connect(host._on_right_page_wheel)
	host.right_page_host.add_child(host.detail_drawer)

	# 1. 页眉隐藏（Codex 9.0 改由页底真实可拖拽宣纸折角 + 键盘翻页，保留隐藏节点供程序兼容）
	var head_bar  := HBoxContainer.new()
	UI.set_spacing(head_bar, 4)
	head_bar.hide()
	host.detail_drawer.add_child(head_bar)

	# 保留节点供内部兼容，常态隐藏消除与左页/书签的文字重复
	host.detail_serial = Label.new()
	host.detail_serial.name = "DetailSerial"
	host.detail_serial.hide()
	head_bar.add_child(host.detail_serial)

	var head_sp  := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_bar.add_child(head_sp)

	host.detail_prev_btn = Button.new()
	host.detail_prev_btn.name = "PrevEntry"
	UI.set_copy(host.detail_prev_btn, "‹")
	host.detail_prev_btn.custom_minimum_size = Vector2(24, 20)
	host.detail_prev_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Typography.apply(host.detail_prev_btn, &"heading", 16)
	_apply_ink_tab_skin(host, host.detail_prev_btn, true)
	host.detail_prev_btn.pressed.connect(func(): host._step_detail(-1))
	head_bar.add_child(host.detail_prev_btn)

	host.detail_page_label = Label.new()
	host.detail_page_label.name = "DetailPageCounter"
	host.detail_page_label.hide()
	head_bar.add_child(host.detail_page_label)

	host.detail_next_btn = Button.new()
	host.detail_next_btn.name = "NextEntry"
	UI.set_copy(host.detail_next_btn, "›")
	host.detail_next_btn.custom_minimum_size = Vector2(24, 20)
	host.detail_next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Typography.apply(host.detail_next_btn, &"heading", 16)
	_apply_ink_tab_skin(host, host.detail_next_btn, true)
	host.detail_next_btn.pressed.connect(func(): host._step_detail(1))
	head_bar.add_child(host.detail_next_btn)

	# 2. 右页滚动内容主体（正常单页高度一屏完整呈现，超长文自动顺滑容错）
	host.detail_scroll = OverlayScroll.new()
	host.detail_scroll.name = "MonographScroll"
	host.detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.detail_scroll.gui_input.connect(host._on_right_page_wheel)
	host.detail_drawer.add_child(host.detail_scroll)

	var body  := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(body, 10)
	host.detail_scroll.add_child(body)

	# 2a. 全幅木版画活态生态画窗（四隅手工宣纸裱角，点击直接演武或邻里互动，未录可擦拭拓片）
	host.stage_frame = Control.new()
	host.stage_frame.name = "StageFrame"
	host.stage_frame.custom_minimum_size = Vector2(0, 232)
	host.stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.stage_frame.clip_contents = true
	host.stage_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	host.stage_frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host.stage_frame.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			var mb  := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				host._trigger_stage_demo()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				host._flip_stage_facing()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				host._on_right_page_wheel(event))
	host.stage_frame.mouse_entered.connect(func():
		host._stage_hovered = true
		if host.stage_mount_overlay != null:
			host.stage_mount_overlay.queue_redraw())
	host.stage_frame.mouse_exited.connect(func():
		host._stage_hovered = false
		if host.stage_mount_overlay != null:
			host.stage_mount_overlay.queue_redraw())
	body.add_child(host.stage_frame)

	host.habitat_stage = Habitat.new()
	host.habitat_stage.name = "HabitatStage"
	host.habitat_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_frame.add_child(host.habitat_stage)

	# 动态贴合足宽的双层接地影 + 斜投射影（位于背景之上、前景角色之下）
	host.stage_shadow_layer = Control.new()
	host.stage_shadow_layer.name = "StageGroundShadow"
	host.stage_shadow_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_shadow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_shadow_layer.draw.connect(host._draw_stage_ground_shadow)
	host.stage_frame.add_child(host.stage_shadow_layer)

	# 演武脚下水墨 / 暖金涟漪层（点击画幅演武或邻里互动时自足底扩散）
	host.stage_ripple_layer = Control.new()
	host.stage_ripple_layer.name = "StageInkRipple"
	host.stage_ripple_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_ripple_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_ripple_layer.draw.connect(host._draw_stage_ink_ripple)
	host.stage_frame.add_child(host.stage_ripple_layer)

	host._stage_depth_mat = ShaderMaterial.new()
	host._stage_depth_mat.shader = FIGURE_DEPTH_SHADER
	host._stage_depth_mat.set_shader_parameter("strength", 1.0)
	host._stage_depth_mat.set_shader_parameter("relief_alpha", 0.22)

	host.stage_actor = PixelActor.new()
	host.stage_actor.name = "StageActor"
	host.stage_actor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_actor.preserve_relative_size = true
	host.stage_actor.keep_idle_scale = true
	host.stage_actor.focus_idle_camera = false
	host.stage_actor.scale_step = 0.5
	host.stage_actor.ground_ratio = 0.88
	host.stage_actor.actor.material = host._stage_depth_mat
	host.stage_actor.actor.animation_finished.connect(host._on_stage_demo_cycle_done)
	host.stage_actor.actor.animation_looped.connect(host._on_stage_demo_cycle_done)
	host.stage_frame.add_child(host.stage_actor)

	host.stage_projectile = host.ProjectileDemo.new()
	host.stage_projectile.name = "ProjectileDemo"
	host.stage_projectile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_projectile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_projectile.bind_figure(host.stage_actor, host.library)
	host.stage_projectile.launch_sound.connect(func(cue: String): host.sound_requested.emit(cue))
	host.stage_projectile.hit_sound.connect(func(cue: String): host.sound_requested.emit(cue))
	host.stage_frame.add_child(host.stage_projectile)

	host.stage_npc_portrait = NpcPortrait.new()
	host.stage_npc_portrait.name = "StageNpcPortrait"
	host.stage_npc_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_npc_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_npc_portrait.pixel_scale = 2.0
	host.stage_npc_portrait.material = host._stage_depth_mat
	host.stage_npc_portrait.hide()
	host.stage_frame.add_child(host.stage_npc_portrait)
	host.stage_frame.resized.connect(func():
		if host.stage_shadow_layer != null:
			host.stage_shadow_layer.queue_redraw())

	# 未录拓片擦拭粉尘层（长按轻拭未录剪影散出墨粉并浮现微弱手书线索）
	host.rubbing_overlay = InteractiveLayer.CodexRubbingOverlay.new()
	host.rubbing_overlay.motion_enabled = host.motion_enabled
	host.rubbing_overlay.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.stage_frame.add_child(host.rubbing_overlay)

	# 宣纸手工裱角（画窗四隅极克制的三角形和纸裱贴，真实古籍插画册触感）
	host.stage_mount_overlay = Control.new()
	host.stage_mount_overlay.name = "StageMountCorners"
	host.stage_mount_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.stage_mount_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_mount_overlay.draw.connect(host._draw_stage_mount_corners)
	host.stage_frame.add_child(host.stage_mount_overlay)

	# 2b. 紧贴画幅底沿的极简无字「演武墨点」（Codex 9.0：彻底隐藏冗长文字按钮，悬停淡墨提示招式）
	host.action_bar = HBoxContainer.new()
	host.action_bar.name = "ActionBar"
	host.action_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(host.action_bar, 6)
	body.add_child(host.action_bar)

	host.action_chips_box = HFlowContainer.new()
	host.action_chips_box.name = "ActionChips"
	host.action_chips_box.alignment = FlowContainer.ALIGNMENT_CENTER
	host.action_chips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.action_chips_box.add_theme_constant_override("h_separation", 8)
	host.action_chips_box.add_theme_constant_override("v_separation", 2)
	host.action_bar.add_child(host.action_chips_box)

	# 2c. 题铭区：深墨正名 + 手刻方印 + 卷角木印跳转（零机械文本按钮）
	var title_block  := VBoxContainer.new()
	UI.set_spacing(title_block, 6)
	body.add_child(title_block)

	var head_row  := HBoxContainer.new()
	UI.set_spacing(head_row, 8)
	title_block.add_child(head_row)

	host.detail_name = Label.new()
	host.detail_name.name = "DetailName"
	Typography.apply(host.detail_name, &"display")
	UI.set_ink(host.detail_name, Color("2c231b"))
	head_row.add_child(host.detail_name)

	host.detail_hanko_seal = MarginSlip.HankoSeal.new()
	host.detail_hanko_seal.name = "DetailHankoSeal"
	head_row.add_child(host.detail_hanko_seal)

	var name_sp  := Control.new()
	name_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_child(name_sp)

	host.detail_roster_btn = Button.new()
	host.detail_roster_btn.name = "InspectInRoster"
	host.detail_roster_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var action: Button = host.detail_roster_btn
	action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.style_war_order_button_custom(action, ["24483f", "396652", "173d32", "e6cb8e", "f5dfa8"], "e4d9c2", "9c8b70", UI.FAINT, 12, 6)
	Typography.apply(action, &"section", 15)
	host.detail_roster_btn.pressed.connect(func():
		var member_id := str(host.detail_roster_btn.get_meta("target", ""))
		if not member_id.is_empty():
			host.sound_requested.emit("wood")
			host.roster_inspect_requested.emit(member_id))
	host.detail_roster_btn.hide()
	head_row.add_child(host.detail_roster_btn)

	host.detail_visit_btn = Button.new()
	host.detail_visit_btn.name = "VisitNeighborButton"
	host.detail_visit_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CodexIcons.configure_wooden_stamp_button(
		host.detail_visit_btn, "neighbors",
		GameText.codex_ui("codex_page_canvas.build_right_monograph.host_detail_visit_btn_text"),
		host._show_whisper, host._hide_whisper)
	host.detail_visit_btn.pressed.connect(func():
		if host.active_volume == "neighbors" and not host.active_detail_id.is_empty():
			host.sound_requested.emit("wood")
			host.neighbor_visit_requested.emit(host.active_detail_id))
	host.detail_visit_btn.hide()
	head_row.add_child(host.detail_visit_btn)

	host.detail_divorce_btn = Button.new()
	host.detail_divorce_btn.name = "DivorceNeighborButton"
	host.detail_divorce_btn.flat = true
	host.detail_divorce_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.detail_divorce_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_copy(host.detail_divorce_btn, GameText.codex_ui("codex_v10.neighbor.divorce"))
	Typography.apply(host.detail_divorce_btn, &"caption", 11)
	UI.set_ink(host.detail_divorce_btn, Color("8f5c4e"))
	host.detail_divorce_btn.add_theme_color_override("font_hover_color", Color("b83c2c"))
	host.detail_divorce_btn.pressed.connect(func():
		if host.active_volume != "neighbors" or host.active_detail_id.is_empty():
			return
		if host._divorce_armed_id != host.active_detail_id:
			host._divorce_armed_id = host.active_detail_id
			UI.set_copy(host.detail_divorce_btn, GameText.codex_ui("codex_v10.neighbor.divorce_confirm"))
			UI.set_ink(host.detail_divorce_btn, Color("b83c2c"))
			return
		host._divorce_armed_id = ""
		UI.set_copy(host.detail_divorce_btn, GameText.codex_ui("codex_v10.neighbor.divorce"))
		UI.set_ink(host.detail_divorce_btn, Color("8f5c4e"))
		host.sound_requested.emit("paper")
		host.neighbor_divorce_requested.emit(host.active_detail_id))
	host.detail_divorce_btn.hide()
	head_row.add_child(host.detail_divorce_btn)

	# 2d. 单行像素图标摘要（彻底取代默认阅读面上的五列灰线数据表格）
	host.detail_summary_bar = MarginSlip.IconSummaryBar.new()
	host.detail_summary_bar.name = "DetailSummaryBar"
	host.detail_summary_bar.whisper_show = host._show_whisper
	host.detail_summary_bar.whisper_hide = host._hide_whisper
	title_block.add_child(host.detail_summary_bar)

	# 邻里五阶情谊丝珠轨（仅邻里卷已结识条目显现，与地志卷五关珠轨同构）
	host.neighbor_bond_bar = Control.new()
	host.neighbor_bond_bar.name = "NeighborBondBeads"
	host.neighbor_bond_bar.custom_minimum_size = Vector2(0, 30)
	host.neighbor_bond_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.neighbor_bond_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.neighbor_bond_bar.draw.connect(host._draw_neighbor_bond_beads)
	host.neighbor_bond_bar.hide()
	title_block.add_child(host.neighbor_bond_bar)

	# 2e. 博物诗意手记（右侧预留 24px 留白，彻底避开右缘半露考据折耳）
	var story_pad := MarginContainer.new()
	story_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_pad.add_theme_constant_override("margin_right", 24)
	body.add_child(story_pad)

	var description := VBoxContainer.new()
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(description, 12)
	story_pad.add_child(description)
	host.detail_monster_notes = Facts.new()
	host.detail_monster_notes.name = "MonsterCombat"
	host.detail_monster_notes.hide()
	description.add_child(host.detail_monster_notes)

	host.detail_career = VBoxContainer.new()
	host.detail_career.name = "CareerSkills"
	UI.set_spacing(host.detail_career, 8)
	description.add_child(host.detail_career)
	host.detail_career.hide()
	host.detail_story = Label.new()
	host.detail_story.name = "StoryText"
	Facts.style_story(host.detail_story)
	description.add_child(host.detail_story)

	# 2f. 魔物卷专属「掉落战利品」常驻直达行（右页正文下方直接展示 3 档战利品与图标）
	var drops_pad := MarginContainer.new()
	drops_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_margins(drops_pad, 0, 8, 24, 0)
	body.add_child(drops_pad)
	host.detail_drops_box = VBoxContainer.new()
	host.detail_drops_box.name = "MonsterDropsBox"
	host.detail_drops_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(host.detail_drops_box, 6)
	host.detail_drops_box.hide()
	drops_pad.add_child(host.detail_drops_box)
	host.detail_drops_box.add_child(_hairline(host, Color(0.42, 0.34, 0.24, 0.16)))
	host.detail_drops_row = HFlowContainer.new()
	host.detail_drops_row.name = "MonsterDropsRow"
	host.detail_drops_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(host.detail_drops_row, 8, 4)
	host.detail_drops_box.add_child(host.detail_drops_row)

	# 3. 可拉出半透明宣纸考据夹签（承载详录 CodexFactTable 与魔物出没关直达签）
	host.detail_margin_slip = MarginSlip.new()
	host.detail_margin_slip.name = "DetailMarginSlip"
	host.detail_margin_slip.set_motion_enabled(host.motion_enabled)
	host.detail_margin_slip.whisper_show = host._show_whisper
	host.detail_margin_slip.whisper_hide = host._hide_whisper
	host.detail_margin_slip.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.right_page_host.add_child(host.detail_margin_slip)

	var slip_box: VBoxContainer = host.detail_margin_slip.get_content_box()
	var slip_head := Label.new()
	UI.set_copy(slip_head, GameText.codex_ui("codex_v9.slip.codex"))
	slip_head.theme_type_variation = &"VermilionStampLabel"
	slip_box.add_child(slip_head)
	slip_box.add_child(_hairline(host, Color(0.42, 0.34, 0.24, 0.18)))

	host.detail_stats_block = Facts.new()
	host.detail_stats_block.name = "StatsBlock"
	slip_box.add_child(host.detail_stats_block)

	host.detail_colophon_box = VBoxContainer.new()
	host.detail_colophon_box.name = "MonographColophon"
	host.detail_colophon_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(host.detail_colophon_box, 6)
	host.detail_colophon_box.hide()
	slip_box.add_child(host.detail_colophon_box)

	host.detail_colophon_box.add_child(_hairline(host, Color(0.42, 0.34, 0.24, 0.16)))

	host.detail_colophon_row = HFlowContainer.new()
	host.detail_colophon_row.name = "ColophonRow"
	host.detail_colophon_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.detail_colophon_row.add_theme_constant_override("h_separation", 8)
	host.detail_colophon_row.add_theme_constant_override("v_separation", 4)
	host.detail_colophon_box.add_child(host.detail_colophon_row)



static func _draw_stage_mount_corners(host: Control) -> void:
	BookChrome.draw_stage_mount_corners(host.stage_mount_overlay)
	if host._stage_hovered and host._stage_shadow_tier != "unseen" and host.stage_mount_overlay != null:
		var s  = host.stage_mount_overlay.size
		if s.x > 40.0 and s.y > 40.0:
			# 悬停画幅时极轻盈的顶沿受光微晕，无多余文字、自然暗示可点击演武/右键转身
			host.stage_mount_overlay.draw_rect(Rect2(14.0, 0.0, s.x - 28.0, 1.5), Color(1.0, 0.97, 0.88, 0.42))


static func _fit_monograph(host: Control) -> void:
	var page: Control = host.right_page_host
	var body: Control = host.detail_drawer
	if page.size.x > 0 and body.size.x > page.size.x and body.get_combined_minimum_size().x <= page.size.x:
		body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func _layout_book(host: Control, animated := false) -> void:
	if host.left_page_host == null or host.right_page_host == null:
		return
	var b  = _book_rect(host)
	var lp  = _left_page_rect(host)
	var rp  = _right_page_rect(host)

	host.left_page_host.position = lp.position
	host.left_page_host.size = lp.size
	host.right_page_host.position = rp.position
	host.right_page_host.size = rp.size

	for spread: Control in host._all_spreads():
		if spread.visible:
			spread.layout_pages(lp, rp)

	# 右缘六枚竖排织锦露耳书签（支持切卷时 0.18s 顺滑弹性伸缩）
	var tab_y  = b.position.y + 28.0
	var tab_h  := 66.0
	var tab_gap  := 7.0
	var do_anim  = animated and host.motion_enabled and host.is_visible_in_tree()
	for i in VOLUME_TABS.size():
		var vid  := String(VOLUME_TABS[i].id)
		if not host.volume_buttons.has(vid):
			continue
		var btn: Button = host.volume_buttons[vid]
		var is_active  = (vid == host.active_volume)
		var x_pos  = b.end.x - 6.0 if is_active else b.end.x + 6.0
		var y_pos  = tab_y + float(i) * (tab_h + tab_gap)
		var w_val  := 60.0 if is_active else 46.0
		btn.z_index = 2 if is_active else 0
		if host._tab_tweens.has(vid) and host._tab_tweens[vid] != null:
			(host._tab_tweens[vid] as Tween).kill()
		if do_anim and btn.size.x > 1.0:
			btn.position.y = y_pos
			btn.size.y = tab_h
			var tw  := TweenSlots.restart_tween(btn, &"tab_layout").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(btn, "position:x", x_pos, 0.18)
			tw.parallel().tween_property(btn, "size:x", w_val, 0.18)
			host._tab_tweens[vid] = tw
		else:
			btn.position = Vector2(x_pos, y_pos)
			btn.size = Vector2(w_val, tab_h)

	# 左右底角可拖拽翻页折角点击热区
	if host.curl_prev_btn != null:
		host.curl_prev_btn.position = Vector2(b.position.x, b.end.y - 44.0)
		host.curl_prev_btn.size = Vector2(44.0, 44.0)
	if host.curl_next_btn != null:
		host.curl_next_btn.position = Vector2(b.end.x - 44.0, b.end.y - 44.0)
		host.curl_next_btn.size = Vector2(44.0, 44.0)
	if host.back_volume_btn != null:
		host.back_volume_btn.position = Vector2(roundf(_spine_x(host) - 11.0), roundf(b.position.y + 12.0))
		host.back_volume_btn.size = Vector2(22.0, 22.0)

	if host.interactive_layer != null:
		host.interactive_layer.layout_props(b, _spine_x(host))
	if host._desk_mat != null and host.size.x > 10.0 and host.size.y > 10.0:
		host._desk_mat.set_shader_parameter("book_rect", Vector4(
			b.position.x / host.size.x,
			b.position.y / host.size.y,
			b.size.x / host.size.x,
			b.size.y / host.size.y
		))
	if host.ribbon_layer != null:
		host.ribbon_layer.queue_redraw()

	host._update_grid_columns()
	if host.book_overlay != null:
		host.book_overlay.queue_redraw()
	host.queue_redraw()


static func _draw_stage_ground_shadow(host: Control) -> void:
	if host.stage_shadow_layer == null:
		return
	var s  = host.stage_shadow_layer.size
	if s.x < 32.0 or s.y < 32.0 or host.active_detail_id.is_empty():
		return
	var cx  := roundf(s.x * 0.5)
	var foot_y  := roundf(s.y * 0.88)
	var foot_w  := 44.0
	if host.active_volume == CodexContract.VOLUME_NEIGHBORS:
		var is_pet  = host.active_detail_id.begins_with("pet_")
		foot_w = (36.0 if is_pet else 34.0) * (host.stage_npc_portrait.pixel_scale / 2.0)
	elif host.stage_actor != null and host.library != null and host.library.entries.has(host.active_detail_id):
		var def_act  = host.library.default_action(host.active_detail_id)
		var ib  = host.library.bounds(host.active_detail_id, def_act)
		if ib.has_area():
			foot_w = clampf(ib.size.x * host.stage_actor.actor.scale.x * 0.68, 30.0, s.x * 0.52)
	var rx  := roundf(foot_w * 0.5)
	var ry  := clampf(roundf(foot_w * 0.085), 3.0, 6.0)
	var unseen_mul  := 0.42 if host._stage_shadow_tier == "unseen" else 1.0
	# 1. 右下斜向轻投影（与左上日光一致，塑造真实地面纵深）
	CodexCard._draw_pixel_oval(host.stage_shadow_layer, cx + 8.0, foot_y + 2.0, rx * 1.18, ry * 1.12, Color(0.11, 0.08, 0.06, 0.14 * unseen_mul))
	# 2. 紧贴角色双足的核心接触 AO 影（稳稳锚定在地面，彻底消除漂浮纸片感）
	CodexCard._draw_pixel_oval(host.stage_shadow_layer, cx, foot_y, rx * 0.88, ry * 0.84, Color(0.08, 0.06, 0.05, 0.34 * unseen_mul))


static func _build_regions_spread(host: Control) -> void:
	# 地志卷专属：委托独立组件 CodexRegionsSpread 构建十大远征地域名所图会
	host.regions_spread = preload("res://scripts/views/codex/codex_regions_spread.gd").new()
	host.spread_host.add_child(host.regions_spread)
	host.regions_spread.bind_whisper(host._show_whisper, host._hide_whisper)
	host.regions_spread.build(host.library, host._apply_ink_tab_skin, host._focus_ring, host._hairline)
	host.regions_spread.expedition_stage_requested.connect(func(stage_id: String): host.expedition_stage_requested.emit(stage_id))
	host.regions_spread.monster_inspect_requested.connect(host._cross_jump_to_monster)
	host.regions_spread.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.regions_spread.page_flipped.connect(host._on_spread_page_flipped.bind(host.regions_spread))


static func _build_items_spread(host: Control) -> void:
	# 器物卷专属：委托独立组件 CodexItemsSpread 构建百物器用图录
	host.items_spread = preload("res://scripts/views/codex/codex_items_spread.gd").new()
	host.spread_host.add_child(host.items_spread)
	host.items_spread.bind_whisper(host._show_whisper, host._hide_whisper)
	host.items_spread.build(host._apply_ink_tab_skin, host._focus_ring, host._hairline)
	host.items_spread.bag_requested.connect(func(item_id: String): host.bag_requested.emit(item_id))
	host.items_spread.shop_requested.connect(func(tab: String): host.shop_requested.emit(tab))
	host.items_spread.forge_requested.connect(func(station: String): host.forge_requested.emit(station))
	host.items_spread.expedition_requested.connect(func(): host.expedition_requested.emit())
	host.items_spread.camp_neighbor_requested.connect(func(npc_id: String): host.camp_neighbor_requested.emit(npc_id))
	host.items_spread.neighbor_codex_requested.connect(host._cross_jump_to_neighbor)
	host.items_spread.almanac_occasion_requested.connect(host._cross_jump_to_occasion)
	host.items_spread.monster_codex_requested.connect(host._cross_jump_to_monster)
	host.items_spread.region_codex_requested.connect(host._cross_jump_to_region)
	host.items_spread.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.items_spread.page_flipped.connect(host._on_spread_page_flipped.bind(host.items_spread))


static func _build_almanac_goshuincho(host: Control) -> void:
	# 岁时卷专属：委托独立组件 CodexAlmanacSpread 构建左目右鉴「纯净四目观天岁时图录」（Codex 9.0）
	host.almanac_spread = preload("res://scripts/views/codex/codex_almanac_spread.gd").new()
	host.spread_host.add_child(host.almanac_spread)
	host.almanac_spread.bind_whisper(host._show_whisper, host._hide_whisper)
	host.almanac_spread.climate_chronicle = host.climate_chronicle
	host.almanac_spread.set_current_solar_term(host._solar_term)
	host.almanac_spread.set_current_climate(host._page_conditions, host._page_phenomena)
	host.almanac_spread.build(host._apply_ink_tab_skin, host._focus_ring, host._hairline)
	host.almanac_spread.sound_requested.connect(func(kind: String): host.sound_requested.emit(kind))
	host.almanac_spread.item_codex_requested.connect(host._cross_jump_to_item)
	host.almanac_spread.page_flipped.connect(host._on_spread_page_flipped.bind(host.almanac_spread))
	host.almanac_spread.showcase_requested.connect(func(entry: Dictionary): host.almanac_showcase_requested.emit(entry))
	host.almanac_view = host.almanac_spread
	host.almanac_left_page = host.almanac_spread.left_page
	host.almanac_right_page = host.almanac_spread.right_page
	host.almanac_phenomena_grid = host.almanac_spread.phenomena_grid
