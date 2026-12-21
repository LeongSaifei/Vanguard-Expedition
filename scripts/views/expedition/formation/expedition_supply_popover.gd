extends PanelContainer
## 远征页「和纸行装签浮层」：
## 取代原生灰框 PopupMenu，贴右下行军布囊正上方轻盈浮现：
## - 与药油签同源的竹木卷轴杆、暖米和纸纤维、队色丝绳结与火漆小印；
## - 竖排 2 件行军物资（救伤药包 / 花见食盒），显示可用余量与预备/撤下钮。

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const HudSpecs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WASHI_TEX = preload("res://assets/ui/textures/washi_paper.png")
const WALNUT_TEX = preload("res://assets/ui/textures/walnut_grain.png")

signal supply_use_requested(payload: String)
signal sound_requested(kind: String, volume_db: float)
signal closed

const TEAM_COLORS: Array[Color] = [Color("b43726"), Color("2e5673")]
const SLIP_WIDTH := 364.0
const ITEM_DEFS := [
	{"id": "hanami_bento", "field": "bento"},
]

var _selected_team := 0
var _motion_enabled := true
var _open_tween: Tween
var _last_anchor: Control

var team_icon: TextureRect
var title_label: Label
var sub_label: Label
var rows_box: VBoxContainer


func _init() -> void:
	name = "ExpeditionSupplySlip"
	visible = false
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SLIP_WIDTH, 0)
	var sheet_pad := StyleBoxEmpty.new()
	sheet_pad.content_margin_left = 14.0
	sheet_pad.content_margin_right = 14.0
	sheet_pad.content_margin_top = 18.0
	sheet_pad.content_margin_bottom = 16.0
	UI.set_panel_style(self, sheet_pad)
	draw.connect(_draw_slip_chrome)
	_build()


func _draw_slip_chrome() -> void:
	var s := size
	if s.x < 24.0 or s.y < 36.0:
		return
	var paper_rect := Rect2(2.0, 6.0, s.x - 4.0, s.y - 11.0)
	draw_rect(Rect2(paper_rect.position + Vector2(2.0, 5.0), paper_rect.size), Color(0.08, 0.05, 0.02, 0.28))
	draw_rect(Rect2(paper_rect.position + Vector2(1.0, 2.0), paper_rect.size), Color(0.10, 0.07, 0.04, 0.16))
	draw_rect(paper_rect, Color("f3ead5", 0.98))
	draw_texture_rect(WASHI_TEX, paper_rect, true, Color(0.95, 0.89, 0.74, 0.48))
	draw_rect(Rect2(paper_rect.position.x, paper_rect.position.y, paper_rect.size.x, 3.0), Color(0.10, 0.06, 0.03, 0.20))
	draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.position.y + 5.0, paper_rect.size.x - 16.0, 1.0), Color("b89254", 0.44))
	draw_rect(Rect2(paper_rect.position.x + 8.0, paper_rect.end.y - 4.0, paper_rect.size.x - 16.0, 1.0), Color("b89254", 0.44))
	HudSpecs.draw_wood_roller_h(self, -5.0, 0.0, s.x + 10.0, 7.0, 6.0, true)
	var knot_col: Color = TEAM_COLORS[clampi(_selected_team, 0, TEAM_COLORS.size() - 1)]
	var mid_x := roundf(s.x * 0.5)
	draw_rect(Rect2(mid_x - 4.0, -1.0, 8.0, 8.5), knot_col)
	draw_rect(Rect2(mid_x - 2.0, 0.0, 4.0, 2.0), knot_col.lightened(0.32))
	HudSpecs.draw_wood_roller_h(self, -1.0, s.y - 5.5, s.x + 2.0, 5.0, 4.0, true)
	HudSpecs.draw_wax_seal(self, Vector2(s.x - 14.0, s.y - 12.0), 4.2)


func _build() -> void:
	var col := VBoxContainer.new()
	UI.set_spacing(col, 6)
	add_child(col)

	var head := HBoxContainer.new()
	head.set_meta("ui_text_icon_row", false)
	UI.set_spacing(head, 7)
	col.add_child(head)

	team_icon = UI.texture_rect(UIIcons.team_banner(0, 20), 20)
	team_icon.custom_minimum_size = Vector2(20, 20)
	head.add_child(team_icon)

	title_label = Label.new()
	title_label.theme_type_variation = &"InkSectionTitle"
	UI.Typography.apply(title_label, &"heading", 13)
	UI.set_copy(title_label, GameText.interface("expedition_supplies.slip_title"))
	head.add_child(title_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	sub_label = Label.new()
	sub_label.theme_type_variation = &"WashiCaptionMuted"
	UI.Typography.apply(sub_label, &"caption", 11)
	UI.set_copy(sub_label, GameText.interface("expedition_supplies.slip_sub"))
	head.add_child(sub_label)

	var rule_top := ColorRect.new()
	rule_top.color = Color("9c8668", 0.22)
	rule_top.custom_minimum_size = Vector2(0, 1)
	rule_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule_top)

	rows_box = VBoxContainer.new()
	rows_box.name = "SupplySlipRows"
	UI.set_spacing(rows_box, 5)
	col.add_child(rows_box)


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled


func open_above(anchor: Control, supplies: Dictionary, team_index: int, locked := false) -> void:
	_last_anchor = anchor
	_selected_team = team_index
	refresh(supplies, team_index, locked)
	visible = true
	reset_size()
	call_deferred("_position_above", anchor)
	if _motion_enabled:
		modulate.a = 0.0
		_open_tween = TweenSlots.restart_tween(self, &"open_tween")
		_open_tween.tween_property(self, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0
	queue_redraw()


func _position_above(anchor: Control) -> void:
	if not visible or anchor == null or not is_instance_valid(anchor):
		return
	reset_size()
	var sz := get_combined_minimum_size()
	sz.x = maxf(SLIP_WIDTH, sz.x)
	size = sz
	var parent_ctrl := get_parent() as Control
	var bounds := Rect2(Vector2.ZERO, parent_ctrl.size if parent_ctrl != null and parent_ctrl.size.x > 100.0 else Vector2(1120.0, 700.0))
	var anchor_local := Rect2(anchor.global_position - (parent_ctrl.global_position if parent_ctrl != null else Vector2.ZERO), anchor.size)
	position = HoverPlacement.place(anchor_local, sz, bounds.grow(-HoverPlacement.MARGIN), 8.0)


func refresh(supplies: Dictionary, team_index: int, locked := false) -> void:
	_selected_team = team_index
	team_icon.texture = UIIcons.team_banner(team_index, 20)
	UI.set_copy(title_label, "%s%s" % [Glossary.team_name(team_index), GameText.interface("expedition_supplies.slip_title")])
	for c in rows_box.get_children():
		rows_box.remove_child(c)
		c.queue_free()
	var stage_id := String(supplies.get("stage_id", ""))
	var owned: Dictionary = supplies.get("owned", {})
	var available: Dictionary = supplies.get("available", owned)
	for def in ITEM_DEFS:
		var item_id := String(def.id)
		var active := bool(supplies.get(String(def.field), false))
		var avail_qty := int(available.get(item_id, int(owned.get(item_id, 0))))
		var festival_blocked := item_id == "hanami_bento" and not active and not bool(supplies.get("festival", false))
		rows_box.add_child(_build_row(item_id, stage_id, active, avail_qty, festival_blocked, locked))
	if visible and _last_anchor != null:
		call_deferred("_position_above", _last_anchor)
	queue_redraw()


func _build_row(item_id: String, stage_id: String, active: bool, avail_qty: int, festival_blocked: bool, locked: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "SupplyRow_" + item_id
	var bg := Color("3b291d", 0.94) if active else Color("eadec6", 0.62)
	UI.set_panel_style(card, UI.make_box(bg, Color.TRANSPARENT, 3, 0, 8.0, 6.0))
	if active:
		card.draw.connect(func():
			var s := card.size
			if s.x > 8.0 and s.y > 8.0:
				card.draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, s), true, Color(1.0, 0.94, 0.84, 0.16))
				card.draw_rect(Rect2(0.0, 0.0, 3.0, s.y), Color("d99842")))
	var hb := HBoxContainer.new()
	hb.set_meta("ui_text_icon_row", false)
	UI.set_spacing(hb, 8)
	card.add_child(hb)

	var icon := UIIcons.make_texture_rect(UIIcons.item_at(item_id, 24, &"dark" if active else &"light"), 24)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(info, 1)
	hb.add_child(info)

	var name_l := Label.new()
	UI.Typography.apply(name_l, &"heading", 12)
	UI.set_ink(name_l, Color("f7ebd2") if active else UI.INK)
	var item_name := String(Glossary.ITEMS.get(item_id, item_id))
	UI.set_copy(name_l, "%s ×%d" % [item_name, avail_qty] if not active else item_name)
	info.add_child(name_l)

	var sub := Label.new()
	UI.Typography.apply(sub, &"caption", 11)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_ink(sub, Color("e4caa0") if active else UI.MUTED)
	var prep_note := GameText.interface("expedition_supplies.prepared_hanami_bento")
	UI.set_copy(sub, GameText.interface("expedition_supplies.festival_required") if (festival_blocked and not active) else prep_note)
	info.add_child(sub)

	var btn := Button.new()
	btn.name = "SupplyToggle_" + item_id
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(56, 26)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("ui_custom_audio", true)
	UI.style_cedar_slip_button(btn, 8.0, 3.0)
	UI.Typography.apply(btn, &"caption", 11)
	var btn_text := GameText.interface("expedition_supplies.slip_cancel") if active else (GameText.interface("expedition_supplies.slip_festival_only") if festival_blocked else GameText.interface("expedition_supplies.slip_prepare"))
	UI.set_copy(btn, btn_text)
	btn.disabled = locked or stage_id.is_empty() or (not active and (avail_qty <= 0 or festival_blocked))
	var target := "%s@%d:%s%s" % [item_id, _selected_team, stage_id, ":cancel" if active else ""]
	btn.pressed.connect(func():
		sound_requested.emit("wood" if active else "seal", -14.0)
		supply_use_requested.emit(target))
	hb.add_child(btn)
	return card


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()
