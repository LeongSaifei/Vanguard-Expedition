extends Control
## 远征舆图「和纸双营点将卷」（极简拖拽版 · 实时自动保存）：
## - 卡片零多余按钮、卷首无「完成」键（任何调整立即生效持久化，点卷外空白或 Esc/T 收起）；
## - 全角色支持跨营自由拖拽（甲 ↔ 乙 ↔ 备战），拖至另一角色席位一步原位互换，拖出营地松手即退备战；
## - 保留零视觉负担顺手捷径：双击备战角色快速入当前队、右键营内角色退回备战、卷首轻巧「甲 ↔ 乙」整队互换；
## - 严格遵循无外描边暖米和纸视觉与 MVC 只读快照规范。

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal assign_requested(hero_id: String, target_team: int, target_slot: int)
signal swap_teams_requested
signal team_focus_requested(team: int)
signal closed
signal sound_requested(kind: String, volume_db: float)

const TeamStatus = preload("res://scripts/contracts/expedition_team_status.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const UIMotion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const HudSpecs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
const BAMBOO_TEX = preload("res://assets/ui/textures/bamboo_grain.png")

const TEAM_COLORS: Array[Color] = [Color("b43726"), Color("2e5673")]
const TEAM_TINTS: Array[Color] = [Color("eae0c9"), Color("e2e8ec")]

var _library: Library
var _motion_enabled := true
var _projection: Dictionary = {}
var _selected_team := 0
var _render_sig := ""
var _drag_hero_id := ""
var _drag_src_team := -2
var _drag_card: HeroTile
var _drag_underlay: HeroTile
var _drag_grab := Vector2.ZERO
var _drag_cursor := Vector2.ZERO
var _drag_lift := 0.0
var _drag_released := false
var _open_tween: Tween
var _feedback_tween: Tween
var _feedback_timer: Timer

var veil: ColorRect
var scroll_panel: PanelContainer
var swap_button: Button
var feedback_label: Label
var camp_panels: Array[PanelContainer] = []
var camp_slots_rows: Array[HBoxContainer] = []
var camp_banners: Array[Button] = []
var camp_meta_labels: Array[Array] = []
var camp_lock_overlays: Array[Control] = []
var camp_drop_overlays: Array[Control] = []
var reserve_panel: PanelContainer
var reserve_count_label: Label
var inspect_strip_label: Label
var reserve_scroller: ScrollContainer
var reserve_row: HBoxContainer
var reserve_empty_label: Label
var reserve_drop_overlay: Control


class HeroTile extends PanelContainer:
	## 零按钮暖和纸角色棋子：等级/费用 + 像素立绘 + 名字/职业；主操作纯拖拽（跨营直调/互换/拖出离营），辅以双击入营/右键退回。
	signal quick_assign_active(hero_id: String)
	signal quick_remove(hero_id: String)
	signal hovered_member(hero_id: String, entered: bool)
	signal drag_started(grab: Vector2)
	signal dropped_on_tile(dragged_id: String, target_team: int, target_slot: int)

	var hero_id := ""
	var team_index := -1 # 0=甲, 1=乙, -1=备战
	var slot_index := -1
	var locked := false
	var motion_enabled := true
	var _drop_hovered := false
	var _can_accept_drop := false
	var _actor: PixelActor
	var _drop_overlay: Control
	var _eval_drop: Callable

	func _init(
		library: Library,
		entry: Dictionary,
		p_team: int,
		p_slot: int,
		p_locked: bool,
		p_motion: bool,
		eval_drop: Callable
	) -> void:
		hero_id = String(entry.get("id", ""))
		team_index = p_team
		slot_index = p_slot
		locked = p_locked
		motion_enabled = p_motion
		_eval_drop = eval_drop

		custom_minimum_size = Vector2(78, 108)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND

		var box := UI.flat_box({
			"bg_color": Color("f0e4cc") if not locked else Color("e5decb", 0.88),
			"corner_radius_top_left": 3, "corner_radius_top_right": 3,
			"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
			"shadow_size": 5,
			"shadow_offset": Vector2(0, 2),
			"shadow_color": Color(0.14, 0.09, 0.04, 0.22),
			"content_margin_left": 4,
			"content_margin_right": 4,
			"content_margin_top": 4,
			"content_margin_bottom": 5,
		})
		add_theme_stylebox_override("panel", box)
		draw.connect(_draw_tile_chrome)

		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.set_spacing(col, 2)
		add_child(col)

		# 顶行：左上等级 + 右上费用
		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top_row)

		var lv_lbl := preload("res://scripts/views/shared/widgets/level_badge.gd").new()
		lv_lbl.set_level(int(entry.get("level", 1)))
		lv_lbl.set_number_size(12)
		lv_lbl.set_ink(Color("5d4a35"))
		top_row.add_child(lv_lbl)

		var sp := Control.new()
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(sp)

		var cost_lbl := Label.new()
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.Typography.apply(cost_lbl, &"caption", 11)
		UI.set_ink(cost_lbl, Color("8a5d22"))
		UI.set_copy(cost_lbl, GameText.battle_ui("expedition_dual_roster.init.cost_lbl_text") % int(entry.get("cost", 1)))
		top_row.add_child(cost_lbl)

		# 中间微凹桧木立绘龛（立体槽影 + 木质踏面 + 接地落影）
		var stage := Control.new()
		stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.custom_minimum_size = Vector2(68, 54)
		stage.draw.connect(func():
			var s := stage.size
			stage.draw_rect(Rect2(Vector2.ZERO, s), Color("e3d4b4", 0.92))
			stage.draw_rect(Rect2(0.0, s.y * 0.68, s.x, s.y * 0.32), Color("d5c199", 0.88))
			stage.draw_rect(Rect2(0.0, 0.0, s.x, 1.5), Color(0.24, 0.16, 0.08, 0.22))
			stage.draw_rect(Rect2(0.0, s.y - 1.0, s.x, 1.0), Color(1.0, 0.97, 0.88, 0.54))
			stage.draw_rect(Rect2(14.0, s.y - 5.0, s.x - 28.0, 2.5), Color(0.20, 0.13, 0.06, 0.28)))
		col.add_child(stage)

		_actor = PixelActor.new()
		_actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_actor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_actor.focus_idle_camera = true
		_actor.preserve_relative_size = false
		_actor.scale_step = 0.125
		_actor.ground_ratio = 0.90
		_actor.set_visual(library, String(entry.get("visual", "")))
		_actor.set_motion_enabled(false)
		if locked:
			_actor.modulate = Color(0.84, 0.80, 0.75, 0.88)
		stage.add_child(_actor)

		# 角色名 + 职业（严守中文 >= 11px 排版规范，突出人名弱化副标）
		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UI.Typography.apply(name_lbl, &"heading", 12)
		UI.set_ink(name_lbl, UI.INK)
		UI.set_copy(name_lbl, String(entry.get("name", hero_id)))
		col.add_child(name_lbl)

		var job_lbl := Label.new()
		job_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		job_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.Typography.apply(job_lbl, &"caption", 11)
		UI.set_ink(job_lbl, UI.MUTED)
		UI.set_copy(job_lbl, String(entry.get("job", "")))
		col.add_child(job_lbl)
		if team_index < 0:
			var assign := Button.new()
			UI.style_seal_button(assign, 3, 1, true)
			UI.set_copy(assign, GameText.interface("beginner_guide.on_field"))
			assign.pressed.connect(func(): quick_assign_active.emit(hero_id))
			col.add_child(assign)
			custom_minimum_size.y += 32

		var _stats: Dictionary = entry.get("stats", {})
		var _power := int(entry.get("power", 0))

		_drop_overlay = Control.new()
		_drop_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_drop_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_drop_overlay.draw.connect(_draw_drop_overlay)
		add_child(_drop_overlay)

		mouse_entered.connect(func():
			if not locked and _actor != null:
				_actor.set_motion_enabled(motion_enabled)
			hovered_member.emit(hero_id, true))
		mouse_exited.connect(func():
			if _actor != null:
				_actor.set_motion_enabled(false)
			_clear_drop()
			hovered_member.emit(hero_id, false))

	func _draw_tile_chrome() -> void:
		var s := size
		if s.x < 10.0 or s.y < 10.0:
			return
		# 陈年桧木点将木牌肌理 + 顶部受光与底部 2.5px 立体木厚边
		draw_texture_rect(BAMBOO_TEX, Rect2(Vector2.ZERO, s), true, Color(0.94, 0.87, 0.72, 0.42))
		draw_rect(Rect2(1.0, 2.0, 1.0, s.y - 5.0), Color(1.0, 0.97, 0.90, 0.48))
		draw_rect(Rect2(1.0, s.y - 2.5, s.x - 2.0, 2.5), Color("8c6c46", 0.55 if not locked else 0.30))
		if team_index >= 0 and team_index < TEAM_COLORS.size():
			var brow: Color = TEAM_COLORS[team_index].lerp(Color("6e5d4a"), 0.20)
			draw_rect(Rect2(2.0, 0.0, s.x - 4.0, 2.0), brow if not locked else brow.lerp(Color("8a8175"), 0.5))
		else:
			draw_rect(Rect2(2.0, 0.0, s.x - 4.0, 1.5), Color("a8895c", 0.48))

	func _draw_drop_overlay() -> void:
		if not _drop_hovered or _drop_overlay == null:
			return
		var s := _drop_overlay.size
		var col := Color("e8b954") if _can_accept_drop else Color("c45440")
		_drop_overlay.draw_rect(Rect2(Vector2.ZERO, s), Color(col.r, col.g, col.b, 0.22))
		_drop_overlay.draw_rect(Rect2(0.0, 0.0, s.x, 2.5), Color(col.r, col.g, col.b, 0.95))
		_drop_overlay.draw_rect(Rect2(0.0, s.y - 2.5, s.x, 2.5), Color(col.r, col.g, col.b, 0.95))
		if _can_accept_drop and team_index < 0:
			return
		var cue := GameText.battle_ui("expedition_dual_roster.draw_drop_overlay.cue") if _can_accept_drop else GameText.battle_ui("expedition_dual_roster.draw_drop_overlay.cue_2")
		var cw := UI.Typography.text_width(UI.Typography.CAPTION, cue, 11)
		var pill := Rect2(roundf((s.x - cw - 12.0) * 0.5), roundf(s.y * 0.35), cw + 12.0, 18.0)
		_drop_overlay.draw_rect(pill, Color("261d15", 0.88))
		UI.Typography.draw_text(_drop_overlay, UI.Typography.CAPTION, Vector2(pill.position.x + 6.0, pill.position.y + 13.0), cue, 11, Color("fff3d4"))

	func _clear_drop() -> void:
		if _drop_hovered:
			_drop_hovered = false
			if _drop_overlay != null:
				_drop_overlay.queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if locked or not event is InputEventMouseButton or not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and team_index >= 0:
			quick_remove.emit(hero_id)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click and team_index == -1:
			quick_assign_active.emit(hero_id)
			accept_event()

	func _get_drag_data(at: Vector2) -> Variant:
		if locked or hero_id.is_empty():
			return null
		drag_started.emit(at)
		return {"kind": "dual_roster_hero", "id": hero_id, "src_team": team_index, "src_slot": slot_index}

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END:
			_clear_drop()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not data is Dictionary or String(data.get("kind", "")) != "dual_roster_hero":
			_clear_drop()
			return false
		var dragged_id := String(data.get("id", ""))
		if dragged_id.is_empty() or dragged_id == hero_id:
			_clear_drop()
			return false
		var target_t := team_index
		var target_s := slot_index if team_index >= 0 else -1
		var check: Dictionary = _eval_drop.call(dragged_id, target_t, target_s)
		_can_accept_drop = bool(check.get("ok", false))
		_drop_hovered = true
		if _drop_overlay != null:
			_drop_overlay.queue_redraw()
		return _can_accept_drop

	func _drop_data(_at: Vector2, data: Variant) -> void:
		var ok := _can_drop_data(_at, data)
		_clear_drop()
		if ok and data is Dictionary:
			dropped_on_tile.emit(String(data.get("id", "")), team_index, slot_index if team_index >= 0 else -1)


class EmptySlotTile extends PanelContainer:
	## 营地空席位（支持拖拽直接落位入营；超过当前营火人数上限的槽位优雅呈现「待扩建」暗纹）。
	signal dropped_on_slot(dragged_id: String, target_team: int, target_slot: int)

	var team_index := 0
	var slot_index := 0
	var unlocked := true
	var team_locked := false
	var _eval_drop: Callable
	var _drop_hovered := false
	var _can_accept := false
	var _overlay: Control

	func _init(p_team: int, p_slot: int, p_unlocked: bool, p_locked: bool, eval_drop: Callable) -> void:
		team_index = p_team
		slot_index = p_slot
		unlocked = p_unlocked
		team_locked = p_locked
		_eval_drop = eval_drop
		custom_minimum_size = Vector2(78, 108)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var box := UI.make_box(Color("e2d6bc", 0.78) if unlocked else Color("dad1be", 0.44), Color.TRANSPARENT, 3)
		add_theme_stylebox_override("panel", box)
		_overlay = Control.new()
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay.draw.connect(_draw_slot)
		add_child(_overlay)
		mouse_exited.connect(_clear_drop)

	func _draw_slot() -> void:
		var s := _overlay.size
		var cx := roundf(s.x * 0.5)
		var cy := roundf(s.y * 0.5)
		var num: String = preload("res://scripts/views/expedition/expedition_page_specs.gd").SLOT_NUMERALS[slot_index] if slot_index < preload("res://scripts/views/expedition/expedition_page_specs.gd").SLOT_NUMERALS.size() else str(slot_index + 1)
		# 微凹木槽内影与底沿受光
		_overlay.draw_rect(Rect2(1.0, 0.0, s.x - 2.0, 2.0), Color(0.24, 0.16, 0.08, 0.18 if unlocked else 0.10))
		_overlay.draw_rect(Rect2(1.0, s.y - 1.5, s.x - 2.0, 1.5), Color(1.0, 0.97, 0.90, 0.48 if unlocked else 0.24))
		if unlocked:
			_overlay.draw_rect(Rect2(10.0, 9.0, s.x - 20.0, 1.0), Color(0.38, 0.28, 0.16, 0.16))
			_overlay.draw_rect(Rect2(10.0, s.y - 10.0, s.x - 20.0, 1.0), Color(0.38, 0.28, 0.16, 0.16))
			var nw := UI.Typography.text_width(UI.Typography.DISPLAY, num, 17)
			UI.Typography.draw_text(_overlay, UI.Typography.DISPLAY, Vector2(roundf(cx - nw * 0.5), cy + 6.0), num, 17, Color("8d7a60", 0.56))
		else:
			var lock_txt := GameText.battle_ui("expedition_dual_roster.draw_slot.lock_txt")
			var lw := UI.Typography.text_width(UI.Typography.CAPTION, lock_txt, 11)
			UI.Typography.draw_text(_overlay, UI.Typography.CAPTION, Vector2(roundf(cx - lw * 0.5), cy + 4.0), lock_txt, 11, Color("988c7b", 0.58))
		if _drop_hovered:
			var col: Color = TEAM_COLORS[team_index] if _can_accept else Color("c45440")
			_overlay.draw_rect(Rect2(Vector2.ZERO, s), Color(col.r, col.g, col.b, 0.20))
			_overlay.draw_rect(Rect2(0.0, 0.0, s.x, 2.5), Color(col.r, col.g, col.b, 0.92))
			_overlay.draw_rect(Rect2(0.0, s.y - 2.5, s.x, 2.5), Color(col.r, col.g, col.b, 0.92))

	func _clear_drop() -> void:
		if _drop_hovered:
			_drop_hovered = false
			_overlay.queue_redraw()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not unlocked or team_locked or not data is Dictionary or String(data.get("kind", "")) != "dual_roster_hero":
			_clear_drop()
			return false
		var check: Dictionary = _eval_drop.call(String(data.get("id", "")), team_index, -1)
		_can_accept = bool(check.get("ok", false))
		_drop_hovered = true
		_overlay.queue_redraw()
		return _can_accept

	func _drop_data(_at: Vector2, data: Variant) -> void:
		var ok := _can_drop_data(_at, data)
		_clear_drop()
		if ok and data is Dictionary:
			dropped_on_slot.emit(String(data.get("id", "")), team_index, -1)


class CampDropZone extends PanelContainer:
	## 整座营地或备战席的宽容落区，拖到任意空白处也能丝滑落位。
	signal dropped_on_zone(dragged_id: String, target_team: int)
	var target_team := 0
	var eval_drop: Callable

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not data is Dictionary or String(data.get("kind", "")) != "dual_roster_hero":
			return false
		var check: Dictionary = eval_drop.call(String(data.get("id", "")), target_team, -1)
		return bool(check.get("ok", false))

	func _drop_data(_at: Vector2, data: Variant) -> void:
		if _can_drop_data(_at, data) and data is Dictionary:
			dropped_on_zone.emit(String(data.get("id", "")), target_team)


func _init(library: Library = null) -> void:
	_library = library if library != null else Library.new(true)
	name = "ExpeditionDualRoster"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	veil = ColorRect.new()
	veil.name = "DualRosterVeil"
	veil.color = Color(0.11, 0.08, 0.05, 0.30)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(veil)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	scroll_panel = PanelContainer.new()
	scroll_panel.name = "DualRosterScroll"
	scroll_panel.clip_contents = false
	scroll_panel.custom_minimum_size = Vector2(928, 368)
	scroll_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sheet_pad := StyleBoxEmpty.new()
	sheet_pad.content_margin_left = 28.0
	sheet_pad.content_margin_right = 28.0
	sheet_pad.content_margin_top = 18.0
	sheet_pad.content_margin_bottom = 18.0
	UI.set_panel_style(scroll_panel, sheet_pad)
	scroll_panel.draw.connect(func():
		var s := scroll_panel.size
		if s.x < 40.0 or s.y < 40.0:
			return
		# 双胡桃实木卷轴横展「点将绘卷」：柔和投影 + 泛黄手抄和纸 + 左右卷入木轴弧影 + 双金丝绫边 + 鎏金实木双轴与垂穗
		scroll_panel.draw_rect(Rect2(6.0, 10.0, s.x - 12.0, s.y - 2.0), Color(0.08, 0.05, 0.02, 0.30))
		scroll_panel.draw_rect(Rect2(2.0, 5.0, s.x - 4.0, s.y), Color(0.10, 0.07, 0.04, 0.18))
		scroll_panel.draw_rect(Rect2(Vector2.ZERO, s), Color("f3ead5"))
		scroll_panel.draw_texture_rect(WASHI_TEX, Rect2(Vector2.ZERO, s), true, Color(0.95, 0.89, 0.74, 0.48))
		scroll_panel.draw_rect(Rect2(0.0, 0.0, 12.0, s.y), Color(0.26, 0.18, 0.10, 0.14))
		scroll_panel.draw_rect(Rect2(0.0, 0.0, 5.0, s.y), Color(0.18, 0.12, 0.06, 0.16))
		scroll_panel.draw_rect(Rect2(s.x - 12.0, 0.0, 12.0, s.y), Color(0.26, 0.18, 0.10, 0.14))
		scroll_panel.draw_rect(Rect2(s.x - 5.0, 0.0, 5.0, s.y), Color(0.18, 0.12, 0.06, 0.16))
		scroll_panel.draw_rect(Rect2(6.0, 0.0, s.x - 12.0, 5.0), Color("e7dac0"))
		scroll_panel.draw_rect(Rect2(6.0, s.y - 5.0, s.x - 12.0, 5.0), Color("e2d3b5"))
		scroll_panel.draw_rect(Rect2(8.0, 5.0, s.x - 16.0, 1.5), Color("5b442c", 0.72))
		scroll_panel.draw_rect(Rect2(8.0, 8.0, s.x - 16.0, 1.0), Color("c69c52", 0.62))
		scroll_panel.draw_rect(Rect2(8.0, s.y - 6.5, s.x - 16.0, 1.5), Color("5b442c", 0.72))
		scroll_panel.draw_rect(Rect2(8.0, s.y - 9.0, s.x - 16.0, 1.0), Color("c69c52", 0.62))
		HudSpecs.draw_wood_roller_v(scroll_panel, -11.0, -4.0, s.y + 8.0, 14.0, 1.0)
		HudSpecs.draw_wood_roller_v(scroll_panel, s.x - 3.0, -4.0, s.y + 8.0, 14.0, -1.0)
		HudSpecs.draw_silk_tassel(scroll_panel, Vector2(s.x + 3.0, s.y + 11.0), 8.0, 12.0))
	center.add_child(scroll_panel)

	var root_col := VBoxContainer.new()
	UI.set_spacing(root_col, 12)
	scroll_panel.add_child(root_col)

	# 1. 极简卷首：标题 + 拖拽提示 + 反馈轻字 + 唯一轻巧「甲↔乙」互换 + 静默自动保存提示（无「完成」键）
	var head_row := HBoxContainer.new()
	UI.set_spacing(head_row, 10)
	root_col.add_child(head_row)

	var title_lbl := Label.new()
	UI.set_copy(title_lbl, GameText.battle_ui("expedition_formation_presenter.build_team_picker.roster_pack"))
	UI.Typography.apply(title_lbl, &"display", 19)
	UI.set_ink(title_lbl, UI.INK)
	head_row.add_child(title_lbl)

	var head_sp := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_child(head_sp)

	feedback_label = Label.new()
	feedback_label.visible = false
	feedback_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.Typography.apply(feedback_label, &"caption", 11)
	UI.set_ink(feedback_label, UI.SEAL)
	head_row.add_child(feedback_label)

	_feedback_timer = Timer.new()
	_feedback_timer.one_shot = true
	_feedback_timer.wait_time = 2.1
	_feedback_timer.timeout.connect(_hide_feedback)
	add_child(_feedback_timer)

	swap_button = Button.new()
	swap_button.name = "DualRosterSwapButton"
	UI.set_copy(swap_button, GameText.battle_ui("expedition_dual_roster.build.swap_button_text"))
	swap_button.custom_minimum_size = Vector2(82, 26)
	swap_button.focus_mode = Control.FOCUS_NONE
	swap_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.Typography.apply(swap_button, &"caption", 11)
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		swap_button.add_theme_color_override(st, Color("f6ebd2"))
	var sw_norm := UI.flat_box({
		"bg_color": Color("35261b", 0.96),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"shadow_size": 3, "shadow_offset": Vector2(0, 1),
		"shadow_color": Color(0.08, 0.05, 0.02, 0.24),
		"content_margin_left": 12.0, "content_margin_right": 12.0,
		"content_margin_top": 3.0, "content_margin_bottom": 4.0,
	})
	var sw_hov := UI.flat_box({
		"bg_color": Color("473324", 0.98),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"shadow_size": 4, "shadow_offset": Vector2(0, 1),
		"shadow_color": Color(0.08, 0.05, 0.02, 0.28),
		"content_margin_left": 12.0, "content_margin_right": 12.0,
		"content_margin_top": 3.0, "content_margin_bottom": 4.0,
	})
	swap_button.add_theme_stylebox_override("normal", sw_norm)
	swap_button.add_theme_stylebox_override("hover", sw_hov)
	swap_button.add_theme_stylebox_override("pressed", sw_hov)
	swap_button.add_theme_stylebox_override("focus", sw_hov)
	swap_button.add_theme_stylebox_override("disabled", UI.flat_box({
		"bg_color": Color("8b7d6b", 0.42),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 12.0, "content_margin_right": 12.0,
		"content_margin_top": 3.0, "content_margin_bottom": 4.0,
	}))
	swap_button.pressed.connect(func():
		sound_requested.emit("plaque_tap", -15.0)
		swap_teams_requested.emit())
	head_row.add_child(swap_button)

	var rule1 := ColorRect.new()
	rule1.color = Color("9c8668", 0.20)
	rule1.custom_minimum_size = Vector2(0, 1)
	rule1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(rule1)

	# 2. 中部：左「朱红甲队营」 | 右「靛蓝乙队营」并行并列
	var camps_row := HBoxContainer.new()
	UI.set_spacing(camps_row, 14)
	camps_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.add_child(camps_row)

	camp_panels.clear()
	camp_slots_rows.clear()
	camp_meta_labels.clear()
	camp_banners.clear()
	camp_lock_overlays.clear()
	camp_drop_overlays.clear()
	var banner_group := ButtonGroup.new()
	for t_idx in GameCatalogView.EXPEDITION_TEAMS:
		var camp := CampDropZone.new()
		camp.name = "DualCamp_%d" % t_idx
		camp.target_team = t_idx
		camp.eval_drop = Callable(self, "_eval_local_assign")
		camp.dropped_on_zone.connect(func(hid: String, dst_t: int): _emit_assign(hid, dst_t, -1))
		camp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cbox := UI.flat_box({
			"bg_color": TEAM_TINTS[t_idx],
			"corner_radius_top_left": 4, "corner_radius_top_right": 4,
			"corner_radius_bottom_left": 4, "corner_radius_bottom_right": 4,
			"content_margin_left": 12,
			"content_margin_right": 12,
			"content_margin_top": 10,
			"content_margin_bottom": 16,
		})
		UI.set_panel_style(camp, cbox)
		var team_i := t_idx
		camp.draw.connect(func():
			var cs := camp.size
			if cs.x < 20.0 or cs.y < 20.0:
				return
			camp.draw_texture_rect(WASHI_TEX, Rect2(Vector2.ZERO, cs), true, Color(0.95, 0.90, 0.78, 0.34))
			camp.draw_rect(Rect2(0.0, 0.0, cs.x, 2.5), TEAM_COLORS[team_i])
			camp.draw_rect(Rect2(0.0, 2.5, cs.x, 2.0), Color(0.20, 0.14, 0.08, 0.10))
			camp.draw_rect(Rect2(0.0, cs.y - 2.0, cs.x, 2.0), Color("9a7c56", 0.36)))
		camps_row.add_child(camp)
		camp_panels.append(camp)

		var ccol := VBoxContainer.new()
		UI.set_spacing(ccol, 10)
		camp.add_child(ccol)

		var chead := HBoxContainer.new()
		UI.set_spacing(chead, 6)
		ccol.add_child(chead)

		var banner := Button.new()
		banner.focus_mode = Control.FOCUS_NONE
		banner.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		banner.toggle_mode = true
		banner.button_group = banner_group
		banner.accessibility_name = Glossary.team_name(t_idx)
		UI.Typography.apply(banner, &"heading", 14)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			banner.add_theme_color_override(state, TEAM_COLORS[t_idx])
		var normal := UI.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 3, 0, 3.0, 2.0)
		var highlight := UI.make_box(Color(TEAM_COLORS[t_idx], 0.10), Color.TRANSPARENT, 3, 0, 3.0, 2.0)
		banner.add_theme_stylebox_override("normal", normal)
		for state in ["hover", "pressed", "hover_pressed"]:
			banner.add_theme_stylebox_override(state, highlight)
		banner.custom_minimum_size = Vector2(30.0, 26.0)
		banner.icon = UIIcons.team_banner(t_idx, 22)
		banner.add_theme_constant_override("icon_max_width", 22)
		banner.add_theme_constant_override("h_separation", UI.Typography.inline_gap(14))
		banner.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		banner.pressed.connect(func():
			sound_requested.emit("paper", -17.0)
			team_focus_requested.emit(team_i))
		chead.add_child(banner)
		camp_banners.append(banner)

		var meta := HBoxContainer.new()
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta.alignment = BoxContainer.ALIGNMENT_END
		UI.set_spacing(meta, 10)
		chead.add_child(meta)
		var labels: Array[Label] = []
		for i in 3:
			var label := Label.new()
			label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			UI.Typography.apply(label, &"caption", 11)
			UI.set_ink(label, Color("5c4d3b"))
			meta.add_child(label)
			labels.append(label)
		camp_meta_labels.append(labels)

		var slots_row := HBoxContainer.new()
		slots_row.name = "CampSlots_%d" % t_idx
		slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(slots_row, 7)
		ccol.add_child(slots_row)
		camp_slots_rows.append(slots_row)

		var drop_ov := Control.new()
		drop_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drop_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		drop_ov.draw.connect(func(): _draw_camp_drag_guide(drop_ov, team_i))
		camp.add_child(drop_ov)
		camp_drop_overlays.append(drop_ov)

		var lock_ov := Control.new()
		lock_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lock_ov.visible = false
		lock_ov.draw.connect(func():
			var ls := lock_ov.size
			lock_ov.draw_rect(Rect2(-12.0, -10.0, ls.x + 24.0, ls.y + 26.0), Color("ede6d8", 0.28)))
		camp.add_child(lock_ov)
		camp_lock_overlays.append(lock_ov)

	# 3. 底部：旅团备战席（无边框暖沙内凹展台 + 悬停实时属性条）
	var res_zone := CampDropZone.new()
	res_zone.name = "DualReserveZone"
	res_zone.target_team = -1
	res_zone.eval_drop = Callable(self, "_eval_local_assign")
	res_zone.dropped_on_zone.connect(func(hid: String, _dst: int): _emit_assign(hid, -1, -1))
	res_zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_zone.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var rbox := UI.flat_box({
		"bg_color": Color("ede4cf", 0.90),
		"corner_radius_top_left": 4, "corner_radius_top_right": 4,
		"corner_radius_bottom_left": 4, "corner_radius_bottom_right": 4,
		"content_margin_left": 14,
		"content_margin_right": 14,
		"content_margin_top": 10,
		"content_margin_bottom": 10,
	})
	UI.set_panel_style(res_zone, rbox)
	res_zone.draw.connect(func():
		var rs := res_zone.size
		if rs.x > 16.0 and rs.y > 16.0:
			res_zone.draw_rect(Rect2(0.0, 0.0, rs.x, 1.5), Color(0.24, 0.18, 0.12, 0.08)))
	root_col.add_child(res_zone)
	reserve_panel = res_zone

	var rcol := VBoxContainer.new()
	UI.set_spacing(rcol, 8)
	res_zone.add_child(rcol)

	var rhead := HBoxContainer.new()
	UI.set_spacing(rhead, 10)
	rcol.add_child(rhead)

	var rtitle := Label.new()
	UI.set_copy(rtitle, Glossary.RESERVE_SEAT)
	UI.Typography.apply(rtitle, &"heading", 13)
	UI.set_ink(rtitle, UI.INK)
	rhead.add_child(rtitle)

	reserve_count_label = Label.new()
	UI.Typography.apply(reserve_count_label, &"caption", 11)
	UI.set_ink(reserve_count_label, UI.MUTED)
	rhead.add_child(reserve_count_label)

	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)

	inspect_strip_label = Label.new()
	UI.set_copy(inspect_strip_label, "")
	UI.Typography.apply(inspect_strip_label, &"caption", 11)
	UI.set_ink(inspect_strip_label, Color("66543f"))
	rhead.add_child(inspect_strip_label)

	reserve_scroller = ScrollContainer.new()
	reserve_scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reserve_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	reserve_scroller.custom_minimum_size.y = 146.0
	rcol.add_child(reserve_scroller)

	reserve_row = HBoxContainer.new()
	reserve_row.name = "DualReserveRow"
	UI.set_spacing(reserve_row, 8)
	reserve_scroller.add_child(reserve_row)

	reserve_empty_label = Label.new()
	UI.set_copy(reserve_empty_label, GameText.battle_ui("expedition_dual_roster.build.reserve_empty_label_text"))
	reserve_empty_label.custom_minimum_size.y = reserve_scroller.custom_minimum_size.y
	reserve_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reserve_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.Typography.apply(reserve_empty_label, &"caption")
	UI.set_ink(reserve_empty_label, UI.MUTED)
	reserve_empty_label.visible = false
	rcol.add_child(reserve_empty_label)

	reserve_drop_overlay = Control.new()
	reserve_drop_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reserve_drop_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reserve_drop_overlay.draw.connect(_draw_reserve_drag_guide)
	res_zone.add_child(reserve_drop_overlay)


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled
	if not enabled and _feedback_tween != null:
		_feedback_tween.kill()
		_feedback_tween = null
		if is_instance_valid(feedback_label) and feedback_label.visible:
			feedback_label.modulate.a = 1.0
			if _feedback_timer != null and is_inside_tree():
				_feedback_timer.start()
	if not enabled and is_instance_valid(_drag_card):
		if _drag_hero_id.is_empty():
			_clear_drag_card()
		else:
			UIMotion.kill_tween(_drag_card)
			_drag_card.scale = Vector2.ONE
			_set_drag_lift(0.0)


func open(projection: Dictionary, selected_team: int) -> void:
	_selected_team = clampi(selected_team, 0, GameCatalogView.EXPEDITION_TEAMS - 1)
	_render_sig = ""
	present(projection, _selected_team)
	visible = true
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	if _motion_enabled and is_inside_tree():
		sound_requested.emit("scroll_unfurl", -17.0)
		modulate.a = 0.0
		_open_tween = TweenSlots.restart_tween(self, &"open_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	else:
		modulate.a = 1.0


func close() -> void:
	if not visible:
		return
	_cancel_drag_card()
	_hide_feedback()
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	visible = false
	closed.emit()


func _hide_feedback() -> void:
	if _feedback_timer != null:
		_feedback_timer.stop()
	if _feedback_tween != null:
		_feedback_tween.kill()
		_feedback_tween = null
	if is_instance_valid(feedback_label):
		feedback_label.visible = false
		feedback_label.modulate.a = 1.0


func show_feedback(text: String) -> void:
	if feedback_label == null or text.is_empty():
		return
	if _feedback_timer != null:
		_feedback_timer.stop()
	if _feedback_tween != null:
		_feedback_tween.kill()
		_feedback_tween = null
	UI.set_copy(feedback_label, text)
	feedback_label.visible = true
	feedback_label.modulate.a = 1.0
	if _motion_enabled and is_inside_tree():
		_feedback_tween = TweenSlots.restart_tween(self, &"feedback_tween")
		_feedback_tween.tween_interval(1.8)
		_feedback_tween.tween_property(feedback_label, "modulate:a", 0.0, 0.30)
		_feedback_tween.tween_callback(_hide_feedback)
	elif _feedback_timer != null and is_inside_tree():
		_feedback_timer.start()


func present(projection: Dictionary, selected_team: int) -> void:
	_projection = projection
	_selected_team = clampi(selected_team, 0, GameCatalogView.EXPEDITION_TEAMS - 1)
	if projection.is_empty():
		return
	var teams: Array = projection.get("teams", [])
	var members: Dictionary = projection.get("members", {})
	var cap := maxi(1, int(projection.get("party_limit", 5)))
	var budget := maxi(1, int(projection.get("party_budget", 20)))

	camp_banners[_selected_team].set_pressed_no_signal(true)
	var sig := JSON.stringify([teams, cap, budget, _motion_enabled, members.keys().size()])
	var owned_sig: Array = []
	for id in members:
		var m: Dictionary = members[id]
		if bool(m.get("owned", false)):
			owned_sig.append([id, int((m.get("member", {}) as Dictionary).get("level", 1)), int(m.get("cost", 1)), int(m.get("power", 0))])
	sig += JSON.stringify(owned_sig)
	if sig == _render_sig:
		return
	_render_sig = sig

	var team_ids: Array = [[], []]
	var team_locked: Array[bool] = [false, false]
	var team_costs: Array[int] = [0, 0]
	for t in GameCatalogView.EXPEDITION_TEAMS:
		if t < teams.size() and teams[t] is Dictionary:
			var row: Dictionary = teams[t]
			team_ids[t] = (row.get("ids", []) as Array).duplicate()
			team_locked[t] = bool(row.get("locked", false))
			team_costs[t] = int(row.get("cost", 0))
		elif t == 0:
			team_ids[0] = (projection.get("party", []) as Array).duplicate()
			team_costs[0] = int(projection.get("party_cost", 0))

	var swap_ok := (not team_locked[0]) and (not team_locked[1]) and (not (team_ids[1] as Array).is_empty())
	swap_button.disabled = not swap_ok
	var in_any_team := {}
	for t in GameCatalogView.EXPEDITION_TEAMS:
		var ids: Array = team_ids[t]
		var total_power := 0
		for raw_id in ids:
			var sid := String(raw_id)
			in_any_team[sid] = t
			if members.has(sid):
				total_power += int((members[sid] as Dictionary).get("power", 0))
		camp_lock_overlays[t].visible = team_locked[t]
		var labels := camp_meta_labels[t]
		UI.set_copy(labels[0], "%d/%d" % [ids.size(), cap])
		UI.set_copy(labels[1], GameText.battle_ui("expedition_dual_roster.present.cost") % [team_costs[t], budget])
		UI.set_copy(labels[2], GameText.battle_ui("expedition_dual_roster.present.power") % total_power)

		var srow := camp_slots_rows[t]
		for child in srow.get_children():
			srow.remove_child(child)
			child.queue_free()
		for slot_i in GameCatalogView.PARTY_LIMIT:
			if slot_i < ids.size():
				var hid := String(ids[slot_i])
				var entry := _member_entry(hid)
				if not entry.is_empty():
					var tile := HeroTile.new(
						_library,
						entry,
						t,
						slot_i,
						team_locked[t],
						_motion_enabled,
						Callable(self, "_eval_local_assign")
					)
					_wire_tile(tile)
					srow.add_child(tile)
					continue
			var empty_slot := EmptySlotTile.new(t, slot_i, slot_i < cap, team_locked[t], Callable(self, "_eval_local_assign"))
			empty_slot.dropped_on_slot.connect(func(drag_id: String, dst_t: int, dst_s: int): _emit_assign(drag_id, dst_t, dst_s))
			srow.add_child(empty_slot)

	var reserve_entries: Array[Dictionary] = []
	for id in members:
		var sid := String(id)
		var m: Dictionary = members[id]
		if not bool(m.get("owned", false)) or in_any_team.has(sid):
			continue
		reserve_entries.append(_member_entry(sid))
	reserve_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.level) != int(b.level):
			return int(a.level) > int(b.level)
		return int(a.power) > int(b.power))

	for child in reserve_row.get_children():
		reserve_row.remove_child(child)
		child.queue_free()
	for entry in reserve_entries:
		var tile := HeroTile.new(
			_library,
			entry,
			-1,
			-1,
			false,
			_motion_enabled,
			Callable(self, "_eval_local_assign")
		)
		_wire_tile(tile)
		reserve_row.add_child(tile)
	reserve_empty_label.visible = reserve_entries.is_empty()
	reserve_scroller.visible = not reserve_empty_label.visible
	UI.set_copy(reserve_count_label, (GameText.battle_ui("expedition_dual_roster.present.reserve_count_label_text") % reserve_entries.size()) if not reserve_entries.is_empty() else "")


func present_team_status(team: int, snapshot: Dictionary) -> void:
	if team < 0 or team >= camp_banners.size():
		return
	var kind := TeamStatus.kind(snapshot)
	var caption := "" if kind == TeamStatus.Kind.IDLE else TeamStatus.label(snapshot)
	var banner := camp_banners[team]
	if banner.text == caption:
		return
	UI.set_copy(banner, caption)
	banner.accessibility_name = CopyFormat.meta(Glossary.team_name(team), caption) if not caption.is_empty() else Glossary.team_name(team)
	var ink := UI.SEAL if kind == TeamStatus.Kind.FAILED else TEAM_COLORS[team]
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		banner.add_theme_color_override(state, ink)


func _wire_tile(tile: HeroTile) -> void:
	tile.quick_assign_active.connect(func(hid: String): _emit_assign(hid, _selected_team, -1))
	tile.quick_remove.connect(func(hid: String): _emit_assign(hid, -1, -1))
	tile.hovered_member.connect(_on_member_hovered)
	tile.drag_started.connect(_lift_drag_card.bind(tile))
	tile.dropped_on_tile.connect(func(drag_id: String, dst_t: int, dst_s: int): _emit_assign(drag_id, dst_t, dst_s))


func _ready() -> void:
	set_process_input(false)


func _input(event: InputEvent) -> void:
	if _drag_hero_id.is_empty():
		return
	if event is InputEventMouseMotion:
		_drag_cursor = get_global_transform_with_canvas().affine_inverse() * event.position
		_set_drag_lift(_drag_lift)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drag_released = true
		_drag_cursor = get_global_transform_with_canvas().affine_inverse() * event.position
		_set_drag_lift(_drag_lift)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _drag_hero_id.is_empty():
		_finish_drag_card()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and not is_visible_in_tree():
		_cancel_drag_card()


func _lift_drag_card(grab: Vector2, tile: HeroTile) -> void:
	_clear_drag_card()
	_drag_hero_id = tile.hero_id
	_drag_src_team = tile.team_index
	_drag_released = false
	_drag_grab = grab
	_drag_cursor = get_local_mouse_position()
	_drag_card = HeroTile.new(_library, _member_entry(tile.hero_id), tile.team_index, tile.slot_index,
		false, false, Callable())
	_drag_card.name = "DragCard"
	_drag_card.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	add_child(_drag_card)
	_drag_card.size = tile.size
	_drag_card.pivot_offset = grab
	_drag_underlay = tile
	_drag_underlay.modulate.a = 0.28
	_set_drag_lift(0.0)
	set_process_input(true)
	_redraw_drag_guides()
	if _motion_enabled:
		var shadow := _drag_card.get_theme_stylebox("panel") as StyleBoxFlat
		shadow.shadow_size = 10
		shadow.shadow_offset = Vector2(0, 6)
		var lift := UIMotion.restart_tween(_drag_card).set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lift.tween_property(_drag_card, "scale", Vector2.ONE * 1.06, 0.12)
		lift.tween_method(_set_drag_lift, 0.0, 7.0, 0.12)


func _set_drag_lift(height: float) -> void:
	_drag_lift = height
	_drag_card.position = _drag_cursor - _drag_grab - Vector2(0.0, height)


func _finish_drag_card() -> void:
	var hero_id := _drag_hero_id
	var source_team := _drag_src_team
	_drag_hero_id = ""
	_drag_src_team = -2
	set_process_input(false)
	_redraw_drag_guides()
	if _drag_released and source_team >= 0 and not get_viewport().gui_is_drag_successful():
		var mouse := get_global_transform() * _drag_cursor
		if not camp_panels.any(func(camp: Control): return camp.get_global_rect().grow(8.0).has_point(mouse)):
			_emit_assign(hero_id, -1, -1)
	if not _motion_enabled or not is_visible_in_tree():
		_clear_drag_card()
		return
	if is_instance_valid(_drag_card):
		UIMotion.kill_tween(_drag_card)
		_land_drag_card.call_deferred(hero_id, _drag_card)


func _land_drag_card(hero_id: String, card: HeroTile) -> void:
	# The controller may replace the original tile during the drop. Wait for the new layout.
	await get_tree().process_frame
	if not is_instance_valid(card) or card != _drag_card or not _drag_hero_id.is_empty():
		return
	var destination: HeroTile
	for row in camp_slots_rows + [reserve_row]:
		for tile in row.get_children():
			if tile is HeroTile and tile.hero_id == hero_id:
				destination = tile
				break
		if destination != null:
			break
	if destination == null:
		_clear_drag_card()
		return
	if is_instance_valid(_drag_underlay):
		_drag_underlay.modulate.a = 1.0
	_drag_underlay = destination
	destination.modulate.a = 0.0
	var target := get_global_transform().affine_inverse() * destination.get_global_rect().position
	var landing := UIMotion.restart_tween(card).set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	landing.tween_property(card, "position", target, 0.18)
	landing.tween_property(card, "scale", Vector2.ONE, 0.18)
	landing.finished.connect(_clear_drag_card)


func _clear_drag_card() -> void:
	if is_instance_valid(_drag_underlay):
		_drag_underlay.modulate.a = 1.0
	_drag_underlay = null
	if is_instance_valid(_drag_card):
		UIMotion.kill_tween(_drag_card)
		_drag_card.hide()
		_drag_card.queue_free()
	_drag_card = null


func _cancel_drag_card() -> void:
	var was_dragging := not _drag_hero_id.is_empty()
	_drag_hero_id = ""
	_drag_src_team = -2
	set_process_input(false)
	_clear_drag_card()
	if was_dragging:
		_redraw_drag_guides()
		get_viewport().gui_cancel_drag()


func _emit_assign(hero_id: String, target_team: int, target_slot: int) -> void:
	var check := _eval_local_assign(hero_id, target_team, target_slot)
	if not bool(check.get("ok", false)):
		show_feedback(String(check.get("reason", GameText.battle_ui("expedition_dual_roster.emit_assign"))))
		sound_requested.emit("paper", -18.0)
		return
	sound_requested.emit("piece_set", -15.0)
	assign_requested.emit(hero_id, target_team, target_slot)


func _on_member_hovered(hero_id: String, entered: bool) -> void:
	if not entered or hero_id.is_empty():
		UI.set_copy(inspect_strip_label, "")
		return
	var e := _member_entry(hero_id)
	if e.is_empty():
		return
	var stats: Dictionary = e.get("stats", {})
	UI.set_copy(inspect_strip_label, GameText.battle_ui("expedition_dual_roster.on_member_hovered.inspect_strip_label_text") % [
		String(e.name), int(e.level),
		roundi(float(stats.get("hp", 0.0))),
		roundi(float(stats.get("atk", 0.0))),
		roundi(float(stats.get("def", 0.0))),
		int(e.power),
	])


func _member_entry(hero_id: String) -> Dictionary:
	var members: Dictionary = _projection.get("members", {})
	if not members.has(hero_id):
		return {}
	var data: Dictionary = members[hero_id]
	var hero: Dictionary = data.get("hero", {})
	var member: Dictionary = data.get("member", {})
	return {
		"id": hero_id,
		"name": String(hero.get("name", hero_id)),
		"job": String(hero.get("job", "")),
		"visual": String(hero.get("visual_id", "")),
		"level": int(member.get("level", 1)),
		"cost": int(data.get("cost", 1)),
		"power": int(data.get("power", 0)),
		"stats": data.get("stats", {}),
		"spec_name": String(data.get("spec_name", "")),
	}


func _eval_local_assign(hero_id: String, target_team: int, target_slot := -1) -> Dictionary:
	var members: Dictionary = _projection.get("members", {})
	if not members.has(hero_id) or not bool((members[hero_id] as Dictionary).get("owned", false)):
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason")}
	var teams: Array = _projection.get("teams", [])
	var cap := maxi(1, int(_projection.get("party_limit", 5)))
	var budget := maxi(1, int(_projection.get("party_budget", 20)))
	var team_ids: Array = [[], []]
	var team_locked: Array[bool] = [false, false]
	var team_costs: Array[int] = [0, 0]
	for t in GameCatalogView.EXPEDITION_TEAMS:
		if t < teams.size() and teams[t] is Dictionary:
			team_ids[t] = (teams[t].get("ids", []) as Array).duplicate()
			team_locked[t] = bool(teams[t].get("locked", false))
			team_costs[t] = int(teams[t].get("cost", 0))
	var src_team := -1
	for t in GameCatalogView.EXPEDITION_TEAMS:
		if (team_ids[t] as Array).has(hero_id):
			src_team = t
			break
	if target_team == -1:
		if src_team < 0:
			return {"ok": true, "reason": ""}
		if team_locked[src_team]:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_2") % Glossary.team_name(src_team)}
		if src_team == 0 and (team_ids[0] as Array).size() <= 1:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_3") % Glossary.team_name(0)}
		return {"ok": true, "reason": ""}
	if target_team < 0 or target_team >= GameCatalogView.EXPEDITION_TEAMS:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_4")}
	if target_slot >= cap:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_5")}
	if target_team == src_team:
		if team_locked[target_team]:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_2") % Glossary.team_name(target_team)}
		return {"ok": true, "reason": ""}
	if team_locked[target_team]:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_2") % Glossary.team_name(target_team)}
	var dst: Array = team_ids[target_team]
	var id_cost := int((members[hero_id] as Dictionary).get("cost", 1))
	if src_team < 0:
		var replacing := target_slot >= 0 and target_slot < dst.size()
		if not replacing and dst.size() >= cap:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_6") % [Glossary.team_name(target_team), cap]}
		var next_cost := team_costs[target_team] + id_cost
		if replacing:
			var occ_id := String(dst[target_slot])
			next_cost -= int((members.get(occ_id, {}) as Dictionary).get("cost", 0))
		if next_cost > budget:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_7") % [next_cost, budget]}
		return {"ok": true, "reason": ""}
	if team_locked[src_team]:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_2") % Glossary.team_name(src_team)}
	var swapping := target_slot >= 0 and target_slot < dst.size()
	if swapping:
		var occ_id := String(dst[target_slot])
		var occ_cost := int((members.get(occ_id, {}) as Dictionary).get("cost", 0))
		var new_src := team_costs[src_team] - id_cost + occ_cost
		var new_dst := team_costs[target_team] - occ_cost + id_cost
		if new_src > budget or new_dst > budget:
			return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_8")}
		return {"ok": true, "reason": ""}
	if src_team == 0 and (team_ids[0] as Array).size() <= 1:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_3") % Glossary.team_name(0)}
	if dst.size() >= cap:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_9") % Glossary.team_name(target_team)}
	var dst_next := team_costs[target_team] + id_cost
	if dst_next > budget:
		return {"ok": false, "reason": GameText.battle_ui("expedition_dual_roster.eval_local_assign.reason_7") % [dst_next, budget]}
	return {"ok": true, "reason": ""}


func _redraw_drag_guides() -> void:
	for ov in camp_drop_overlays:
		if is_instance_valid(ov):
			ov.queue_redraw()
	if is_instance_valid(reserve_drop_overlay):
		reserve_drop_overlay.queue_redraw()


func _draw_camp_drag_guide(ov: Control, team_idx: int) -> void:
	if _drag_hero_id.is_empty() or _drag_src_team == team_idx:
		return
	var s := ov.size
	var check := _eval_local_assign(_drag_hero_id, team_idx, -1)
	if bool(check.get("ok", false)):
		var col: Color = TEAM_COLORS[team_idx]
		ov.draw_rect(Rect2(Vector2.ZERO, s), Color(col.r, col.g, col.b, 0.08))
		return
	var tag := String(check.get("reason", ""))
	if not tag.is_empty():
		var tw := UI.Typography.text_width(UI.Typography.CAPTION, tag, 11)
		var pr := Rect2(roundf((s.x - tw - 14.0) * 0.5), s.y - 23.0, tw + 14.0, 18.0)
		ov.draw_rect(pr, Color("3b3128", 0.84))
		UI.Typography.draw_text(ov, UI.Typography.CAPTION, Vector2(pr.position.x + 7.0, pr.position.y + 13.0), tag, 11, Color("fff6e0"))


func _draw_reserve_drag_guide() -> void:
	if _drag_hero_id.is_empty() or _drag_src_team < 0 or reserve_drop_overlay == null:
		return
	var s := reserve_drop_overlay.size
	var check := _eval_local_assign(_drag_hero_id, -1, -1)
	if bool(check.get("ok", false)):
		var col := Color("7d684c")
		reserve_drop_overlay.draw_rect(Rect2(Vector2.ZERO, s), Color(col.r, col.g, col.b, 0.08))
		reserve_drop_overlay.draw_rect(Rect2(0.0, 0.0, s.x, 2.0), Color(col.r, col.g, col.b, 0.72))
		return
	var tag := String(check.get("reason", ""))
	if not tag.is_empty():
		var tw := UI.Typography.text_width(UI.Typography.CAPTION, tag, 11)
		var pr := Rect2(roundf((s.x - tw - 14.0) * 0.5), s.y - 23.0, tw + 14.0, 18.0)
		reserve_drop_overlay.draw_rect(pr, Color("3c3024", 0.86))
		UI.Typography.draw_text(reserve_drop_overlay, UI.Typography.CAPTION, Vector2(pr.position.x + 7.0, pr.position.y + 13.0), tag, 11, Color("fff5dc"))
