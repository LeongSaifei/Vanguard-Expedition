extends Button
## 《图鉴》左页贴裱标本片（Codex 4.0）：
## 三阶纸本工艺（墨拓未识 / 炭笔淡彩初遇 / 浮世绘泥金已录），零显性外描边，
## 以手工宣纸裱角、个体变奏木版画栖境与克制朱泥方印营造古籍贴画触感。
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const CampNpcs = preload("res://scripts/contracts/camp_npc_catalog_view.gd")
const NpcPortrait = preload("res://scripts/views/camp/neighbors/camp_npc_portrait.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const STOCK = preload("res://assets/ui/materials/floating_card_stock.gdshader")
const SHADOW = preload("res://assets/ui/materials/floating_card_shadow.gdshader")
const FIGURE_DEPTH = preload("res://assets/ui/materials/codex_figure_depth.gdshader")

const SILHOUETTE_TINT := Color(0.20, 0.16, 0.12, 0.78)
const UPCOMING_TINT := Color(0.75, 0.75, 0.74, 0.90)
const UNRECRUITED_TINT := Color(0.76, 0.76, 0.74, 0.94)
const SEEN_TINT := Color(0.92, 0.89, 0.84, 0.96)
static var CN_DIGITS: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/codex_ui.json").data["codex_card.cn_digits"])

var entry_id := ""
var volume_id := "monsters"
var entry_state := "unseen"
var plate_index := 1
var is_boss_entry := false
var selected_card := false
var _career_card := false
var _craft_tier := "unseen"

var shadow: ColorRect
var surface: Control
var paper: Panel
var habitat_rect: TextureRect
var card_shadow_layer: Control
var actor: PixelActor
var npc_portrait: NpcPortrait
var plate_craft: Control
var state_tag: PanelContainer
var state_label: Label
var caption: Label
var selected_bar: ColorRect
var focus_frame: Panel
var stock_material: ShaderMaterial
var shadow_material: ShaderMaterial
var figure_depth_material: ShaderMaterial

var motion_enabled := true
var state_tween: Tween
var last_active := -1
var _preview_library: RefCounted
var _caption_title := ""
var _tag_override := ""
var _art_ready := false
var _body_rect := Rect2()
var _stage_rect := Rect2()

var pointer := Vector2.ZERO:
	set(value):
		pointer = value
		_apply_surface()

var elevation := 0.0:
	set(value):
		elevation = value
		_apply_surface()


static func format_cn_serial(index: int) -> String:
	var n := clampi(index, 1, 99)
	if n < 10:
		return "〇" + CN_DIGITS[n]
	var tens := n / 10
	var ones := n % 10
	if tens == 1:
		return GameText.codex_ui("codex_card.format_cn_serial") + CN_DIGITS[ones]
	return CN_DIGITS[tens] + GameText.codex_ui("codex_card.format_cn_serial") + CN_DIGITS[ones]


func _init() -> void:
	custom_minimum_size = Vector2(124, 142)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_meta("ui_custom_feedback", true)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)
	resized.connect(_arrange)
	set_process(false)

func _build_plate() -> void:
	shadow = ColorRect.new()
	surface = Control.new()
	paper = Panel.new()
	habitat_rect = TextureRect.new()
	card_shadow_layer = Control.new()
	actor = PixelActor.new()
	npc_portrait = NpcPortrait.new()
	plate_craft = Control.new()
	state_tag = PanelContainer.new()
	state_label = Label.new()
	caption = Label.new()
	selected_bar = ColorRect.new()
	focus_frame = Panel.new()
	stock_material = ShaderMaterial.new()
	shadow_material = ShaderMaterial.new()
	figure_depth_material = ShaderMaterial.new()


	stock_material.shader = STOCK
	shadow_material.shader = SHADOW
	figure_depth_material.shader = FIGURE_DEPTH
	figure_depth_material.set_shader_parameter("relief_alpha", 0.16)
	figure_depth_material.set_shader_parameter("strength", 0.85)

	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.material = shadow_material
	add_child(shadow)

	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)

	# 零外描边手工和纸卡托
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.material = stock_material
	UI.set_panel_style(paper, UI.make_box(UI.PAPER_BASE, Color.TRANSPARENT, 2))
	surface.add_child(paper)

	# 个体变奏木版画栖境底板（整数网格 NEAREST）
	habitat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	habitat_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	habitat_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	habitat_rect.stretch_mode = TextureRect.STRETCH_SCALE
	surface.add_child(habitat_rect)

	# 贴合角色足宽的双层接地影 + 斜投射影（位于背景之上、角色脚下）
	card_shadow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_shadow_layer.draw.connect(_draw_card_ground_shadow)
	surface.add_child(card_shadow_layer)

	# 活态像素主角（常态静帧，悬停或选中时轻柔苏醒；搭载克制立体受光材质）
	actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actor.preserve_relative_size = false
	actor.keep_idle_scale = true
	actor.focus_idle_camera = true
	actor.scale_step = 0.25
	actor.ground_ratio = 0.88
	actor.actor.material = figure_depth_material
	actor.set_motion_enabled(false)
	surface.add_child(actor)

	npc_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	npc_portrait.pixel_scale = 2.0
	npc_portrait.material = figure_depth_material
	npc_portrait.set_motion_enabled(false)
	npc_portrait.hide()
	surface.add_child(npc_portrait)

	# 手工宣纸裱角、凹压版画阴、首领泥金朱印
	plate_craft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_craft.draw.connect(_draw_plate_craft)
	surface.add_child(plate_craft)

	# 极简手书墨印小签（仅用于「遇」「待募」「未启」等轻量提示）
	state_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Typography.apply(state_label, &"caption", 10)
	state_tag.add_child(state_label)
	state_tag.hide()
	surface.add_child(state_tag)

	# 底部纯居中名称（未识仅印极淡汉字版号「〇柒」，告别满屏「未识」重复文字）
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Typography.apply(caption, &"caption")
	UI.set_ink(caption, UI.INK)
	surface.add_child(caption)

	selected_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_bar.color = UI.SEAL
	selected_bar.hide()
	surface.add_child(selected_bar)

	focus_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var focus_style := UI.make_box(Color.TRANSPARENT, UI.SEAL, 2, 2)
	UI.set_panel_style(focus_frame, focus_style)
	focus_frame.hide()
	surface.add_child(focus_frame)


func _ready() -> void:
	for event in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		event.connect(_sync_state)
	visibility_changed.connect(_sync_state)
	_arrange()
	_sync_state()


func configure(library: RefCounted, id: String, volume: String, title_text: String, state: String, is_boss: bool, serial_num := 1, tag_override := "") -> void:
	if _preview_library == library and entry_id == id and volume_id == volume and entry_state == state and is_boss_entry == is_boss and plate_index == serial_num and _tag_override == tag_override and _caption_title == title_text:
		return
	if entry_id != id and surface != null:
		surface.hide()
		shadow.hide()
	_preview_library = library
	_caption_title = title_text
	_tag_override = tag_override
	_art_ready = false
	entry_id = id
	volume_id = volume
	entry_state = state
	is_boss_entry = is_boss
	plate_index = maxi(1, serial_num)
	var masked := state == "unseen" or (volume == "neighbors" and state == "upcoming")
	accessibility_name = format_cn_serial(plate_index) if masked else title_text

## Both the folio and the management sheet use the same animated character plates.
func configure_form(library: RefCounted, form: Dictionary, title: String, known: bool, selected: bool, active: bool, serial: int) -> void:
	_career_card = true
	custom_minimum_size = Vector2.ZERO
	set_meta("form_id", form.key)
	set_meta("locked", not known)
	set_meta("current", active)
	var mark := GameText.career_tree("route_active") if active else ""
	configure(library, form.visual, "humans", title, "recruited" if known else "locked", false, serial, mark)
	accessibility_description = preload("res://scripts/contracts/copy_format.gd").meta(GameCatalogView.character_title(form.visual), form.tech)
	set_selected(selected)
	show_plate(true)


func _paint_entry() -> void:
	var is_neighbor := volume_id == "neighbors"
	var is_upcoming := entry_state == "upcoming"
	var masked := entry_state == "unseen" or (is_neighbor and is_upcoming)

	# 确定三阶纸本工艺层级
	if masked:
		_craft_tier = "unseen"
	elif entry_state in ["seen", "unrecruited", "locked"]:
		_craft_tier = "sketch"
	elif is_upcoming:
		_craft_tier = "upcoming"
	elif is_boss_entry:
		_craft_tier = "boss"
	else:
		_craft_tier = "collected"

	actor.visible = not is_neighbor
	npc_portrait.visible = is_neighbor

	# 未识只落极轻的汉字拓号（〇柒），彻底杜绝 8 张卡反复写「未识」的啰嗦
	UI.set_copy(caption, format_cn_serial(plate_index) if masked else _caption_title)
	var cap_col := Color("a59882") if masked else (UI.MUTED if is_upcoming else UI.INK)
	UI.set_ink(caption, cap_col)

	match entry_state:
		"unseen":
			actor.modulate = SILHOUETTE_TINT
			_clear_tag()
		"seen":
			actor.modulate = SEEN_TINT
			if is_boss_entry:
				_clear_tag()
			else:
				_set_tag(GameText.codex_ui("codex_card.configure"), "efe6d2", "7d6b52")
		"defeated":
			actor.modulate = Color.WHITE
			_clear_tag()
		"recruited":
			actor.modulate = Color.WHITE
			if not _tag_override.is_empty():
				_set_tag(_tag_override, "efe0b8", "7e4f1d")
			else:
				_clear_tag()
		"unrecruited":
			actor.modulate = UNRECRUITED_TINT
			_set_tag(GameText.codex_ui("codex_card.configure_2"), "ede4cf", "766855")
		"locked":
			actor.modulate = UNRECRUITED_TINT
			_set_tag(GameText.codex_ui("codex_card.configure_3"), "eae2cf", "7d705e")
		_:
			actor.modulate = UPCOMING_TINT
			if not _tag_override.is_empty():
				_set_tag(_tag_override, "e8dfc9", "6a5c49")
			else:
				_clear_tag()

	if _career_card:
		if entry_state == "locked":
			_clear_tag()
			actor.modulate = Color(0, 0, 0, 0.55)
			UI.set_ink(caption, Color("756f65"))
		selected_bar.color = Color("b47d30")
	_apply_paper_tone()
	var depth_str := 0.0 if _craft_tier == "unseen" else (0.35 if _craft_tier in ["sketch", "upcoming"] else 0.85)
	figure_depth_material.set_shader_parameter("strength", depth_str)
	_sync_actor_motion()
	plate_craft.queue_redraw()
	card_shadow_layer.queue_redraw()
	_arrange()


## The button stays in the grid for focus and scrolling. Only plates on screen draw and load art.
func show_plate(in_view: bool) -> void:
	if surface == null:
		if not in_view or _preview_library == null:
			return
		_build_plate()
	if surface.visible != in_view:
		surface.visible = in_view
		shadow.visible = in_view
		_sync_actor_motion()
	if not in_view or _art_ready or _preview_library == null:
		return
	_paint_entry()
	selected_bar.visible = selected_card
	var neighbor := volume_id == "neighbors"
	var group := Habitat.neighbor_habitat_key(String(CampNpcs.npc_of(entry_id).get("group", "resident"))) if neighbor else GameCatalogView.character_group_id(entry_id)
	var masked := _craft_tier == "unseen"
	habitat_rect.texture = Habitat.card_texture(group, volume_id != "monsters", masked, entry_state == "upcoming", _craft_tier, plate_index - 1)
	if neighbor:
		npc_portrait.configure(entry_id, masked)
		npc_portrait.modulate = Color(1.0, 0.94, 0.84, 0.66) if masked else Color.WHITE
	else:
		actor.set_visual(_preview_library, entry_id, PixelActor.VisualMode.STILL)
	_art_ready = true
	last_active = -1
	_sync_state()
	card_shadow_layer.queue_redraw()

func _draw_card_ground_shadow() -> void:
	var s := _stage_rect
	if s.size.x < 16.0 or s.size.y < 16.0:
		return
	var cx := roundf(s.get_center().x)
	var foot_y := roundf(s.position.y + s.size.y * 0.86)
	var foot_w := 28.0
	if volume_id == "neighbors":
		foot_w = 24.0
	elif actor.visible and actor.visible_bounds.has_area():
		foot_w = clampf(actor.visible_bounds.size.x * actor.actor.scale.x * 0.62, 18.0, s.size.x * 0.72)
	var rx := roundf(foot_w * 0.5)
	var ry := 2.5
	var unseen_mul := 0.45 if _craft_tier == "unseen" else 1.0
	# 1. 斜向轻投影（顺左上日光向右下微偏）
	_draw_pixel_oval(card_shadow_layer, cx + 3.0, foot_y + 1.0, rx * 1.12, ry * 1.15, Color(0.11, 0.08, 0.06, 0.14 * unseen_mul))
	# 2. 紧贴足底核心接触 AO 影
	_draw_pixel_oval(card_shadow_layer, cx, foot_y, rx * 0.86, ry * 0.82, Color(0.09, 0.07, 0.05, 0.30 * unseen_mul))


static func _draw_pixel_oval(canvas: Control, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var iry := maxi(1, int(roundf(ry)))
	for dy in range(-iry, iry + 1):
		var t := float(dy) / maxf(1.0, ry)
		var span := sqrt(maxf(0.0, 1.0 - t * t)) * rx
		if span >= 1.0:
			canvas.draw_rect(Rect2(roundf(cx - span), roundf(cy + float(dy)), roundf(span * 2.0), 1.0), col)


func _apply_paper_tone() -> void:
	var tone: Color
	if selected_card:
		tone = Color("fcf6e8")
	elif _craft_tier == "unseen":
		# 墨拓片沉入纸面，与翻开的书页融为一体
		tone = Color("eae1ce")
	elif _craft_tier == "sketch":
		tone = Color("f4ecd9")
	elif _craft_tier == "boss":
		tone = Color("fbf3df")
	else:
		tone = Color("f8f1e0")
	UI.set_panel_style(paper, UI.make_box(tone, Color.TRANSPARENT, 2))


func set_selected(value: bool) -> void:
	if selected_card == value:
		return
	selected_card = value
	if surface == null:
		return
	selected_bar.visible = value
	_apply_paper_tone()
	last_active = -1
	plate_craft.queue_redraw()
	_sync_state()


func _draw_plate_craft() -> void:
	if _body_rect.size.x < 24.0 or _stage_rect.size.x < 16.0:
		return
	var b := _body_rect
	var s := _stage_rect
	if _career_card and selected_card:
		plate_craft.draw_rect(b.grow(1), Color("bb8539"), false, 2)
	if _craft_tier == "unseen":
		# 未识墨拓片：微凹盲压纸痕，无浮起厚纸高光
		plate_craft.draw_rect(Rect2(b.position.x + 1.0, b.position.y, b.size.x - 2.0, 1.5), Color(0.26, 0.20, 0.13, 0.10))
		plate_craft.draw_rect(Rect2(b.position.x + 1.0, b.end.y - 1.0, b.size.x - 2.0, 1.0), Color(1.0, 0.98, 0.92, 0.40))
	else:
		# 已录/草绘贴画：宣纸厚边暖高光 + 极轻底影
		plate_craft.draw_rect(Rect2(b.position.x + 2.0, b.position.y, b.size.x - 4.0, 1.0), Color(1.0, 0.99, 0.95, 0.82))
		plate_craft.draw_rect(Rect2(b.position.x + 2.0, b.end.y - 1.5, b.size.x - 4.0, 1.5), Color(0.24, 0.18, 0.12, 0.12))

		# 已录与首领：对角手工「宣纸裱角」微贴片（纯和纸色阶差，零描边，真实手贴画册感）
		if _craft_tier in ["collected", "boss"]:
			var corner_len := 8.0
			var corner_col := Color("d6b267", 0.42) if _craft_tier == "boss" else Color("dfd3b8", 0.65)
			var corner_hi := Color(1.0, 0.97, 0.88, 0.55)
			# 左上裱角
			var tl := s.position
			plate_craft.draw_colored_polygon(PackedVector2Array([tl, tl + Vector2(corner_len, 0.0), tl + Vector2(0.0, corner_len)]), corner_col)
			plate_craft.draw_line(tl + Vector2(corner_len, 0.0), tl + Vector2(0.0, corner_len), corner_hi, 1.0)
			# 右下裱角
			var br := s.end
			plate_craft.draw_colored_polygon(PackedVector2Array([br, br - Vector2(corner_len, 0.0), br - Vector2(0.0, corner_len)]), corner_col)
			plate_craft.draw_line(br - Vector2(corner_len, 0.0), br - Vector2(0.0, corner_len), corner_hi, 1.0)

	# 画窗极柔和微凹内阴
	plate_craft.draw_rect(Rect2(s.position.x, s.position.y, s.size.x, 1.5), Color(0.18, 0.13, 0.08, 0.11))
	plate_craft.draw_rect(Rect2(s.position.x, s.end.y - 1.0, s.size.x, 1.0), Color(1.0, 0.98, 0.93, 0.46))

	# 区域首领：精致朱金小方印「主」（未识为淡金墨压印，已录为朱泥古金印，克制而一眼尊贵）
	if is_boss_entry:
		var seal_rect := Rect2(s.position + Vector2(4.0, 4.0), Vector2(14.0, 14.0))
		if _craft_tier == "unseen":
			plate_craft.draw_rect(seal_rect, Color("8e7448", 0.24))
			var f := Typography.CAPTION
			Typography.draw_text(plate_craft, f, seal_rect.position + Vector2(2.5, 10.5), GameText.codex_ui("codex_card.draw_plate_craft"), 9, Color("856b40", 0.72))
		else:
			plate_craft.draw_rect(seal_rect, Color("a64232", 0.88))
			plate_craft.draw_rect(Rect2(seal_rect.position + Vector2(1.0, 1.0), seal_rect.size - Vector2(2.0, 2.0)), Color("f0cf7d", 0.22), false, 1.0)
			var f := Typography.CAPTION
			Typography.draw_text(plate_craft, f, seal_rect.position + Vector2(2.5, 10.5), GameText.codex_ui("codex_card.draw_plate_craft"), 9, Color("fbf3df"))


func _clear_tag() -> void:
	UI.set_copy(state_label, "")
	state_tag.hide()


func _set_tag(text: String, bg: String, fg: String) -> void:
	UI.set_copy(state_label, text)
	UI.set_ink(state_label, Color(fg))
	var style := UI.flat_box({
		"bg_color": Color(bg, 0.88),
		"corner_radius_top_left": 2, "corner_radius_top_right": 2,
		"corner_radius_bottom_left": 2, "corner_radius_bottom_right": 2,
		"content_margin_left": 4,
		"content_margin_right": 4,
		"content_margin_top": 0,
		"content_margin_bottom": 1,
	})
	UI.set_panel_style(state_tag, style)
	state_tag.visible = not text.is_empty()


func _sync_actor_motion() -> void:
	if surface == null:
		return
	var live := motion_enabled and surface.visible and entry_state != "unseen" and not (volume_id == "neighbors" and entry_state == "upcoming") and is_visible_in_tree() and (is_hovered() or has_focus() or selected_card)
	if live and _art_ready and volume_id != "neighbors":
		actor.set_visual(_preview_library, entry_id, PixelActor.VisualMode.IDLE)
	actor.set_motion_enabled(live and volume_id != "neighbors")
	npc_portrait.set_motion_enabled(live and volume_id == "neighbors")


func _arrange() -> void:
	if surface == null:
		return
	if size.x <= 1.0 or size.y <= 1.0:
		return
	surface.size = size
	surface.pivot_offset = size * 0.5
	var body := Rect2(Vector2(3, 3), (size - Vector2(6, 6)).max(Vector2.ONE))
	_body_rect = body
	paper.position = body.position
	paper.size = body.size
	plate_craft.position = Vector2.ZERO
	plate_craft.size = size
	selected_bar.position = Vector2(body.position.x + 18, body.end.y - 2.5)
	selected_bar.size = Vector2(maxf(1.0, body.size.x - 36.0), 2.5)
	focus_frame.position = body.position
	focus_frame.size = body.size
	shadow.position = body.position - Vector2(10, 10)
	shadow.size = body.size + Vector2(20, 20)
	stock_material.set_shader_parameter("extent", body.size)
	shadow_material.set_shader_parameter("card_size", body.size)

	var caption_height := clampf(body.size.y * 0.18, 17, 24) if _career_card else 23.0
	var pad := 3.0 if _career_card else 5.0
	var stage_rect := Rect2(
		body.position + Vector2(pad, pad),
		Vector2(maxf(1.0, body.size.x - pad * 2.0), maxf(1.0, body.size.y - pad * 2.0 - caption_height))
	)
	_stage_rect = stage_rect
	habitat_rect.position = stage_rect.position
	habitat_rect.size = stage_rect.size
	card_shadow_layer.position = Vector2.ZERO
	card_shadow_layer.size = size
	var inset := Vector2.ZERO if _career_card else Vector2(6, 4)
	actor.position = stage_rect.position + inset
	actor.size = (stage_rect.size - 2.0 * inset).max(Vector2(12, 12))
	actor.arrange()
	npc_portrait.position = stage_rect.position
	npc_portrait.size = stage_rect.size
	card_shadow_layer.queue_redraw()

	var tag_size := state_tag.get_combined_minimum_size()
	state_tag.position = stage_rect.position + Vector2(4, 4)
	state_tag.size = tag_size


	caption.position = Vector2(body.position.x + 5, body.end.y - caption_height - 1)
	caption.size = Vector2(maxf(1.0, body.size.x - 10), caption_height)
	var font: Font = caption.get_theme_font("font")
	var font_size := clampi(int(caption_height * 0.78), 13, 16) if _career_card else 12
	while font_size > 10 and Typography.text_width(font, caption.text, font_size) > caption.size.x:
		font_size -= 1
	if caption.get_theme_font_size("font_size") != font_size:
		caption.add_theme_font_size_override("font_size", font_size)
	plate_craft.queue_redraw()
	_apply_surface()


func _sync_state() -> void:
	if surface == null:
		return
	var hover := is_hovered() and is_visible_in_tree()
	var focused := has_focus() and is_visible_in_tree() and UI.is_keyboard_focus_visible()
	focus_frame.visible = focused
	var _active := not disabled and (hover or focused or selected_card)
	set_process(motion_enabled and hover and not disabled)
	_sync_actor_motion()
	var key := (1 if hover else 0) + (2 if focused else 0) + (4 if disabled else 0) + (8 if selected_card else 0) + (16 if _craft_tier == "unseen" else 0)
	if key == last_active:
		return
	last_active = key
	if state_tween != null:
		state_tween.kill()
	var base_elev := 0.0 if _craft_tier == "unseen" else 0.14
	var target := 0.72 if hover else (0.52 if selected_card else (0.35 if focused else base_elev))
	if disabled:
		target = 0.0
	if motion_enabled and is_visible_in_tree():
		state_tween = TweenSlots.restart_tween(self, &"state_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		state_tween.tween_property(self, "elevation", target, 0.16)
		if not hover or disabled:
			state_tween.parallel().tween_property(self, "pointer", Vector2.ZERO, 0.16)
	else:
		elevation = target
		if not hover or disabled:
			pointer = Vector2.ZERO


func _process(delta: float) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var local := get_local_mouse_position()
	var target := Vector2(clampf((local.x / size.x) * 2.0 - 1.0, -1.0, 1.0), clampf((local.y / size.y) * 2.0 - 1.0, -1.0, 1.0))
	pointer = pointer.lerp(target, clampf(delta * 12.0, 0.0, 1.0))


func _apply_surface() -> void:
	if surface == null:
		return
	var press := 1.0 if button_pressed and not disabled else 0.0
	var lift := maxf(0.0, elevation - press * 0.45)
	surface.position = Vector2(0.0, -lift * 2.2 + press * 1.1)
	surface.scale = Vector2.ONE * (1.0 + lift * 0.012 - press * 0.008)
	stock_material.set_shader_parameter("elevation", lift)
	stock_material.set_shader_parameter("pointer", pointer * lift)
	shadow_material.set_shader_parameter("elevation", lift)
	shadow_material.set_shader_parameter("pointer", pointer * lift)
	shadow.modulate.a = 0.12 if (_craft_tier == "unseen" and lift < 0.2) else 0.72


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if not enabled:
		set_process(false)
		pointer = Vector2.ZERO
		elevation = 0.52 if selected_card else (0.0 if _craft_tier == "unseen" else 0.14)
	_sync_actor_motion()
