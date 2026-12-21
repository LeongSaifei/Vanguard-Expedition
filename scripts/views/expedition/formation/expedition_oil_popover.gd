extends PanelContainer
## 远征页「极简竖排和纸油笺浮层」：
## 彻底取代原生灰框下拉菜单，贴右下药油钮正上方轻盈浮现：
## - 无外描边暖米和纸 + 队色 3px 顶眉 + 柔和 AO 投影；
## - 竖排 4 款专属像素药瓶行（32×32 像素药瓶 + 药名 + 一句增益 + 库存/生效余场）；
## - 右上可直达锻造坊药油工位，点空白或 Esc 收起。

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal oil_apply_requested(oil_id: String, team: int)
signal forge_requested(station_key: String)
signal sound_requested(kind: String, volume_db: float)
signal closed

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const ItemIcons = preload("res://scripts/views/shared/icons/item_icons.gd")
const HudSpecs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
const WALNUT_TEX = preload("res://assets/ui/textures/walnut_grain.png")

const TEAM_COLORS: Array[Color] = [Color("b43726"), Color("2e5673")]
const SLIP_WIDTH := 364.0
const OIL_NAME_FONT_SIZE := 12
const OIL_DETAIL_FONT_SIZE := 11

var _selected_team := 0
var _motion_enabled := true
var _open_tween: Tween

var team_icon: TextureRect
var title_label: Label
var rows_box: VBoxContainer
var forge_link_button: Button


func _init() -> void:
	name = "ExpeditionOilSlip"
	visible = false
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SLIP_WIDTH, 0)
	var sheet_pad := StyleBoxEmpty.new()
	sheet_pad.content_margin_left = 14.0
	sheet_pad.content_margin_right = 14.0
	sheet_pad.content_margin_top = 18.0
	sheet_pad.content_margin_bottom = 16.0
	add_theme_stylebox_override("panel", sheet_pad)
	draw.connect(_draw_slip_chrome)
	_build()


func _draw_slip_chrome() -> void:
	var s := size
	if s.x < 24.0 or s.y < 36.0:
		return
	var paper_rect := Rect2(2.0, 6.0, s.x - 4.0, s.y - 11.0)
	# 1. 柔和双层接地投影
	draw_rect(Rect2(paper_rect.position + Vector2(2.0, 5.0), paper_rect.size), Color(0.08, 0.05, 0.02, 0.28))
	draw_rect(Rect2(paper_rect.position + Vector2(1.0, 2.0), paper_rect.size), Color(0.10, 0.07, 0.04, 0.16))
	# 2. 手抄古纸药帖主体 + 和纸纤维 + 顶轴投影 + 暗金乌丝细线
	draw_rect(paper_rect, Color("f3ead5", 0.98))
	draw_texture_rect(WASHI_TEX, paper_rect, true, Color(0.95, 0.89, 0.74, 0.48))
	draw_rect(Rect2(paper_rect.position.x, paper_rect.position.y, paper_rect.size.x, 3.0), Color(0.10, 0.06, 0.03, 0.20))
	draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.position.y + 5.0, paper_rect.size.x - 16.0, 1.0), Color("b89254", 0.44))
	draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.end.y - 4.0, paper_rect.size.x - 16.0, 1.0), Color("b89254", 0.44))
	# 3. 顶部竹木卷轴杆 + 鎏金铜头 + 队色丝绳系结（甲朱红 / 乙靛蓝）
	HudSpecs.draw_wood_roller_h(self, -5.0, 0.0, s.x + 10.0, 7.0, 6.0, true)
	var knot_col: Color = TEAM_COLORS[clampi(_selected_team, 0, TEAM_COLORS.size() - 1)]
	var mid_x := roundf(s.x * 0.5)
	draw_rect(Rect2(mid_x - 4.0, -1.0, 8.0, 8.5), knot_col)
	draw_rect(Rect2(mid_x - 2.0, 0.0, 4.0, 2.0), knot_col.lightened(0.32))
	# 4. 底部压纸竹条 + 右下角火漆小印
	HudSpecs.draw_wood_roller_h(self, -1.0, s.y - 5.5, s.x + 2.0, 5.0, 4.0, true)
	HudSpecs.draw_wax_seal(self, Vector2(s.x - 14.0, s.y - 12.0), 4.2)


func _build() -> void:
	var col := VBoxContainer.new()
	UI.set_spacing(col, 7)
	add_child(col)

	var head := HBoxContainer.new()
	head.set_meta("ui_text_icon_row", false)
	UI.set_spacing(head, 7)
	col.add_child(head)

	team_icon = UI.texture_rect(UIIcons.team_banner(0, 20), 20)
	team_icon.custom_minimum_size = Vector2(20, 20)
	head.add_child(team_icon)

	title_label = Label.new()
	UI.Typography.apply(title_label, &"heading", 13)
	UI.set_ink(title_label, UI.INK)
	head.add_child(title_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	forge_link_button = Button.new()
	forge_link_button.name = "OilSlipForgeButton"
	forge_link_button.set_meta("ui_custom_feedback", true)
	UI.set_copy(forge_link_button, GameText.battle_ui("expedition_oil_popover.build.forge_link_button_text"))
	forge_link_button.focus_mode = Control.FOCUS_NONE
	forge_link_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	forge_link_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	forge_link_button.custom_minimum_size = Vector2(0, 24)
	UI.Typography.apply(forge_link_button, &"caption", 11)
	var ink := Color("6b563c")
	UI.set_ink(forge_link_button, ink)
	forge_link_button.add_theme_color_override("font_hover_color", ink)
	forge_link_button.add_theme_color_override("font_pressed_color", UI.SEAL)
	var transparent := UI.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 0, 6)
	var hover_paper := UI.make_box(Color("e5d8bc", 0.56), Color.TRANSPARENT, 2, 0, 6)
	forge_link_button.add_theme_stylebox_override("normal", transparent)
	forge_link_button.add_theme_stylebox_override("pressed", transparent)
	forge_link_button.add_theme_stylebox_override("hover", hover_paper)
	forge_link_button.add_theme_stylebox_override("hover_pressed", hover_paper)
	forge_link_button.pressed.connect(func():
		close()
		forge_requested.emit("oils"))
	head.add_child(forge_link_button)

	var rule_top := ColorRect.new()
	rule_top.color = Color("9c8668", 0.20)
	rule_top.custom_minimum_size = Vector2(0, 1)
	rule_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule_top)

	rows_box = VBoxContainer.new()
	rows_box.name = "OilSlipRows"
	UI.set_spacing(rows_box, 5)
	col.add_child(rows_box)


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled


func present(_forge_snap: Dictionary, selected_team: int) -> void:
	## 9.1 已切断远征侧药油入口：保留节点与兼容签名，不展示油剂行也不读取 team_oils。
	_selected_team = clampi(selected_team, 0, TEAM_COLORS.size() - 1)
	team_icon.texture = UIIcons.team_banner(_selected_team, 20)
	var tname := Glossary.team_name(_selected_team)
	UI.set_copy(title_label, GameText.battle_ui("expedition_oil_popover.present.title_label_text") % tname)
	UI.set_ink(title_label, TEAM_COLORS[_selected_team])
	for child in rows_box.get_children():
		rows_box.remove_child(child)
		child.queue_free()
	visible = false
	queue_redraw()


func _build_oil_row(entry: Dictionary, active_id: String, active_charges: int) -> Button:
	var oid := String(entry.get("id", ""))
	var oname := String(entry.get("name", oid))
	var eff := String(entry.get("effect_text", entry.get("subtitle", "")))
	var stock := int(entry.get("stock", 0))
	var _accent := Color(String(entry.get("accent", "8f6b43")))
	var apply_offers: Array = entry.get("apply_actions", [])
	var offer: Dictionary = apply_offers[_selected_team] if _selected_team < apply_offers.size() and apply_offers[_selected_team] is Dictionary else {}
	var has_active := not active_id.is_empty() and active_charges > 0
	var is_active := has_active and oid == active_id
	var same_full := is_active and active_charges >= int(entry.get("charges", 3))
	var ok := bool(offer.get("ok", false)) and not same_full
	var can_replace := has_active and not is_active and ok

	var btn := Button.new()
	btn.name = "OilRow_" + oid
	btn.custom_minimum_size = Vector2(272, 44)
	btn.focus_mode = Control.FOCUS_NONE
	btn.disabled = not ok
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ok else Control.CURSOR_ARROW

	var norm := UI.flat_box({
		"bg_color": Color("e8efe0") if is_active else (Color("f3ead7") if ok else Color("ede6d7", 0.50)),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 7,
		"content_margin_right": 9,
		"content_margin_top": 4,
		"content_margin_bottom": 4,
	})
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("faf4e6") if ok else norm.bg_color
	hov.shadow_size = 4 if ok else 0
	hov.shadow_offset = Vector2(0, 1)
	hov.shadow_color = Color(0.14, 0.10, 0.06, 0.14)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("disabled", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", hov)

	btn.draw.connect(func():
		var bs := btn.size
		if bs.y < 10.0:
			return
		# 克制重点突出：仅当前生效药油显露苔松绿竖标，未持有项安静退后不再抢眼
		if is_active:
			btn.draw_rect(Rect2(0.0, 5.0, 2.5, bs.y - 10.0), UI.GREEN))

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.offset_top = 4
	row.offset_bottom = -4
	UI.set_spacing(row, 8)
	btn.add_child(row)

	# 左侧专属药瓶木龛（生效中采用深胡桃漆木槽配鎏金底沿托起釉彩药瓶，可涂抹用暖杉木槽，未持有自然退隐）
	var flask_wrap := PanelContainer.new()
	flask_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flask_wrap.custom_minimum_size = Vector2(34, 34)
	flask_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fbox := UI.flat_box({
		"bg_color": Color("312319") if is_active else (Color("dfd0ae") if ok else Color("e5decb", 0.68)),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 4,
		"content_margin_top": 4,
		"content_margin_right": 4,
		"content_margin_bottom": 4,
	})
	UI.set_panel_style(flask_wrap, fbox)
	flask_wrap.draw.connect(func():
		var fs := flask_wrap.size
		if is_active:
			flask_wrap.draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, fs), true, Color(0.88, 0.74, 0.58, 0.30))
			flask_wrap.draw_rect(Rect2(2.0, fs.y - 1.5, fs.x - 4.0, 1.5), Color("d6a856", 0.72))
		else:
			flask_wrap.draw_rect(Rect2(1.0, 0.0, fs.x - 2.0, 1.5), Color(0.22, 0.15, 0.08, 0.16)))
	row.add_child(flask_wrap)

	var flask := TextureRect.new()
	flask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flask.texture = UIIcons.item_at("oil_" + oid, 24, &"dark" if is_active else &"light")
	flask.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	flask.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flask.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flask.custom_minimum_size = Vector2(24, 24)
	flask.modulate = Color.WHITE if (ok or is_active) else Color(0.70, 0.66, 0.60, 0.72)
	flask_wrap.add_child(flask)

	# 上行放药名和状态，下行放增益和库存。
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.set_spacing(info, 1)
	row.add_child(info)

	var name_line := HBoxContainer.new()
	name_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(name_line, 6)
	info.add_child(name_line)

	var name_lbl := Label.new()
	name_lbl.name = "OilName"
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_copy(name_lbl, oname)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.Typography.apply(name_lbl, &"heading")
	name_lbl.add_theme_font_size_override("font_size", OIL_NAME_FONT_SIZE)
	UI.set_ink(name_lbl, UI.INK if (ok or is_active) else Color("8a7e6e"))
	name_line.add_child(name_lbl)

	if is_active or can_replace:
		var mark := Label.new()
		mark.name = "OilStatus"
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.set_copy(mark,
			GameText.battle_ui("expedition_oil_popover.build_oil_row.remaining_text") % active_charges
			if is_active else GameText.battle_ui("expedition_oil_popover.build_oil_row.replace_text")
		)
		UI.Typography.apply(mark, &"caption")
		mark.add_theme_font_size_override("font_size", OIL_NAME_FONT_SIZE)
		UI.set_ink(mark, UI.GREEN if is_active else UI.SEAL)
		name_line.add_child(mark)

	var detail_line := HBoxContainer.new()
	detail_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(detail_line, 6)
	info.add_child(detail_line)

	var eff_lbl := Label.new()
	eff_lbl.name = "OilEffect"
	eff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_copy(eff_lbl, eff)
	eff_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eff_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eff_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.Typography.apply(eff_lbl, &"caption")
	eff_lbl.add_theme_font_size_override("font_size", OIL_DETAIL_FONT_SIZE)
	UI.set_ink(eff_lbl, UI.MUTED if (ok or is_active) else Color("8b7d68"))
	detail_line.add_child(eff_lbl)

	var stock_lbl := Label.new()
	stock_lbl.name = "OilStock"
	stock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stock_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.set_copy(stock_lbl, GameText.battle_ui("expedition_oil_popover.build_oil_row.stock_text") % stock)
	UI.Typography.apply(stock_lbl, &"caption")
	stock_lbl.add_theme_font_size_override("font_size", OIL_DETAIL_FONT_SIZE)
	UI.set_ink(stock_lbl, Color("756f65"))
	detail_line.add_child(stock_lbl)

	btn.pressed.connect(func():
		sound_requested.emit("oil_apply", -15.5)
		oil_apply_requested.emit(oid, _selected_team)
		close())
	return btn


func open_above(_anchor_ctrl: Control, _forge_snap: Dictionary, _selected_team: int) -> void:
	## 9.1 已切断远征侧药油入口：不弹出油笺。
	close()


func _place_above(anchor_ctrl: Control) -> void:
	if not visible or not is_instance_valid(anchor_ctrl):
		return
	var parent_ctrl := get_parent() as Control
	if parent_ctrl == null:
		return
	reset_size()
	var p_rect := parent_ctrl.get_global_rect()
	var a_rect := anchor_ctrl.get_global_rect()
	var target_x := (a_rect.get_center().x - p_rect.position.x) - size.x * 0.5
	var max_x := maxf(12.0, p_rect.size.x - size.x - 16.0)
	var x := clampf(target_x, 12.0, max_x)
	var y := maxf(12.0, (a_rect.position.y - p_rect.position.y) - size.y - 10.0)
	position = Vector2(roundf(x), roundf(y))


func close() -> void:
	if not visible:
		return
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	visible = false
	closed.emit()
