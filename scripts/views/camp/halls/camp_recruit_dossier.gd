extends PanelContainer
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const ResourceTooltip = preload("res://scripts/views/shared/widgets/resource_tooltip.gd")

## Zero-Duplication Lacquer Folding Dossier ("漆木折帖") for the Japanese Tea House ("招贤茶寮"):
## - Deletes duplicate hero portrait (the live standing candidate in the tea house IS the sole visual star)
## - Deletes duplicate "招贤帖" title & "入帐锁定" boilerplate
## - Presents each talent once via tactile ink-scale gauge + single concise readout ("+5%" / "标准" / "-3%")
## - Bottom physical vermilion square-seal stamp action button with a separate gold price row

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal recruit_requested(hero_id: String)
signal expansion_requested
signal material_requested(resource_id: String)
signal cycle_requested(direction: int)
signal close_requested

const Glossary = preload("res://scripts/contracts/glossary.gd")
const CatalogView = preload("res://scripts/contracts/game_catalog_view.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIMotion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const CraftButtons = preload("res://scripts/views/camp/halls/camp_craft_buttons.gd")

const INK := Color("34291f")
const SAND := Color("5e4e3d")
const MUTED := Color("756552")
const GOLD := Color("8d5424")
const ALERT := Color("b03f2c")
const GREEN := Color("466b43")
const IVORY := Color("fbf1dc")
const WARM_SUB := Color("d4bfa0")
static var TALENT_NAMES: Dictionary = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/camp_ui.json").data["camp_recruit_dossier.talent_names"])

var character_library: RefCounted
var motion_enabled := true
var current_id := ""
var _full_redirect := false

var _name_label: Label
var _role_label: Label
var _close_btn: Button
var _mat_pill: PanelContainer
var _material_icon: TextureRect
var _material_label: Label
var _mat_new_badge: Label
var _current_material_id := ""
var _stat_values := {}
var _talent_rows: VBoxContainer
var _talent_controls := {}
var _recruit_btn: Button
var _recruit_price: HBoxContainer
var _recruit_price_amount: Label


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_requested.emit(-1)
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_requested.emit(1)
			accept_event()


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.padded_ornament("3b291cf7", "8c6645", 10.0, 10.0, "panel", false, "wood_drawer"))

	var root_col := VBoxContainer.new()
	root_col.name = "DrawerColumn"
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(root_col, 8)
	add_child(root_col)

	# 1. Single-Frame Walnut Header directly on the outer lacquer folder (zero nested inner plaque box!)
	var header_pad := MarginContainer.new()
	header_pad.name = "HeaderPlaque"
	header_pad.add_theme_constant_override("margin_left", 6)
	header_pad.add_theme_constant_override("margin_right", 2)
	header_pad.add_theme_constant_override("margin_top", 2)
	header_pad.add_theme_constant_override("margin_bottom", 2)
	root_col.add_child(header_pad)

	var hdr_row := HBoxContainer.new()
	UI.set_spacing(hdr_row, 8)
	header_pad.add_child(hdr_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(title_col, 2)
	hdr_row.add_child(title_col)

	_name_label = Label.new()
	_name_label.name = "HeroName"
	_name_label.theme_type_variation = "HeadingLabel"
	_name_label.add_theme_font_size_override("font_size", 19)
	UI.set_ink(_name_label, IVORY)
	title_col.add_child(_name_label)

	_role_label = Label.new()
	_role_label.name = "HeroRole"
	_role_label.theme_type_variation = "CaptionLabel"
	_role_label.add_theme_font_size_override("font_size", 12)
	UI.set_ink(_role_label, WARM_SUB)
	title_col.add_child(_role_label)

	_close_btn = Button.new()
	_close_btn.name = "CloseDrawer"
	_close_btn.theme_type_variation = "CaptionLabel"
	_close_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_close_btn.custom_minimum_size = Vector2(26, 26)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.set_meta("ui_custom_audio", true)
	UI.set_copy(_close_btn, "×")
	_close_btn.add_theme_font_size_override("font_size", 15)
	CraftButtons.style_quiet_close(_close_btn)
	_close_btn.pressed.connect(func(): close_requested.emit())
	hdr_row.add_child(_close_btn)

	# 2. Recessed Warm Washi Inlay Sheet (Material Strip + 4 Stat Cells + 3 Ink-Scale Talent Bars)
	var inlay := PanelContainer.new()
	inlay.name = "WashiSheet"
	inlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_panel_style(inlay, UI.padded_ornament("f3ebd7", "9c734b", 12.0, 11.0, "panel", false, "washi_inlay"))
	root_col.add_child(inlay)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(body, 10)
	inlay.add_child(body)

	# 2a. Interactive Material Production Strip (click to jump straight to that shelf in Storehouse!)
	_mat_pill = PanelContainer.new()
	_mat_pill.name = "MaterialStrip"
	_mat_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_mat_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_panel_style(_mat_pill, UI.padded_ornament("e7dbc3", "966e46", 10.0, 6.0, "panel", false, "bamboo_slot"))
	_mat_pill.mouse_entered.connect(func():
		UI.set_panel_style(_mat_pill, UI.padded_ornament("efe4cc", "b08354", 10.0, 6.0, "panel", false, "bamboo_slot")))
	_mat_pill.mouse_exited.connect(func():
		UI.set_panel_style(_mat_pill, UI.padded_ornament("e7dbc3", "966e46", 10.0, 6.0, "panel", false, "bamboo_slot")))
	_mat_pill.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not _current_material_id.is_empty():
			material_requested.emit(_current_material_id))
	body.add_child(_mat_pill)

	var mat_row := HBoxContainer.new()
	mat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_spacing(mat_row, 7)
	_mat_pill.add_child(mat_row)

	_material_icon = UI.icon_rect("", 18)
	mat_row.add_child(_material_icon)

	_material_label = Label.new()
	_material_label.theme_type_variation = "CaptionLabel"
	_material_label.add_theme_font_size_override("font_size", 12)
	UI.set_ink(_material_label, GOLD)
	_material_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_material_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat_row.add_child(_material_label)

	_mat_new_badge = Label.new()
	_mat_new_badge.name = "NewProductionTag"
	UI.set_copy(_mat_new_badge, GameText.camp_ui("camp_recruit_dossier.ready.mat_new_badge_text"))
	_mat_new_badge.theme_type_variation = "CaptionLabel"
	_mat_new_badge.add_theme_font_size_override("font_size", 11)
	UI.set_ink(_mat_new_badge, Color("9e4232"))
	_mat_new_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_new_badge.visible = false
	mat_row.add_child(_mat_new_badge)

	# 2b. 4 Compact Stat Cells (生命 / 攻击 / 防御 / 攻速)
	var stat_grid := GridContainer.new()
	stat_grid.columns = 2
	stat_grid.add_theme_constant_override("h_separation", 8)
	stat_grid.add_theme_constant_override("v_separation", 7)
	body.add_child(stat_grid)

	for spec in [
		{"key": "hp", "label": GameText.camp_ui("camp_recruit_dossier.ready.label"), "icon": "health"},
		{"key": "atk", "label": GameText.camp_ui("camp_recruit_dossier.ready.label_2"), "icon": "weapon"},
		{"key": "def", "label": GameText.camp_ui("camp_recruit_dossier.ready.label_3"), "icon": "defense"},
		{"key": "spd", "label": GameText.camp_ui("camp_recruit_dossier.ready.label_4"), "icon": "speed"},
	]:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_panel_style(tile, UI.padded_ornament("e7dbc3", "966e46", 9.0, 5.0, "panel", false, "bamboo_slot"))
		var row := HBoxContainer.new()
		UI.set_spacing(row, 5)
		tile.add_child(row)
		row.add_child(UI.icon_rect(String(spec.icon), 16))
		var cap := Label.new()
		UI.set_copy(cap, String(spec.label))
		cap.theme_type_variation = "CaptionLabel"
		UI.set_ink(cap, SAND)
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cap)
		var val := Label.new()
		val.theme_type_variation = "SectionLabel"
		UI.set_ink(val, INK)
		row.add_child(val)
		_stat_values[String(spec.key)] = val
		stat_grid.add_child(tile)

	# 2c. 3 Tactile Ink-Scale Talent Bars (体质 / 力量 / 敏捷) — single concise readout per stat!
	var t_lbl := Label.new()
	UI.set_copy(t_lbl, GameText.camp_ui("camp_recruit_dossier.ready.t_lbl_text"))
	t_lbl.theme_type_variation = "SectionLabel"
	UI.set_ink(t_lbl, UI.SEAL)
	body.add_child(t_lbl)

	var talent_tray := PanelContainer.new()
	UI.set_panel_style(talent_tray, UI.padded_ornament("e9dec6", "966e46", 10.0, 8.0, "panel", false, "bamboo_slot"))
	body.add_child(talent_tray)

	_talent_rows = VBoxContainer.new()
	UI.set_spacing(_talent_rows, 7)
	talent_tray.add_child(_talent_rows)
	for key: String in TALENT_NAMES:
		_build_talent_row(key)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)

	# 3. Single-Frame Bottom Seal Area directly on the walnut folder (zero nested bottom ledge box!)
	var action_pad := MarginContainer.new()
	action_pad.name = "ActionLedge"
	action_pad.add_theme_constant_override("margin_top", 5)
	action_pad.add_theme_constant_override("margin_bottom", 1)
	root_col.add_child(action_pad)

	var action_column := VBoxContainer.new()
	action_column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UI.set_spacing(action_column, 4)
	action_pad.add_child(action_column)

	var price_inset := MarginContainer.new()
	price_inset.add_theme_constant_override("margin_left", int(CraftButtons.TEAHOUSE_SEAL_INSET))
	price_inset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	action_column.add_child(price_inset)
	_recruit_price = HBoxContainer.new()
	_recruit_price.name = "RecruitPrice"
	_recruit_price.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.set_spacing(_recruit_price, 6)
	price_inset.add_child(_recruit_price)
	_recruit_price.add_child(UI.icon_rect("coin", 14, &"dark_color"))
	_recruit_price_amount = Label.new()
	_recruit_price_amount.name = "Amount"
	_recruit_price_amount.theme_type_variation = "CaptionLabel"
	_recruit_price_amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recruit_price_amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_recruit_price.add_child(_recruit_price_amount)

	_recruit_btn = Button.new()
	_recruit_btn.name = "RecruitButton"
	_recruit_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recruit_btn.custom_minimum_size = Vector2(188, 40)
	_recruit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_recruit_btn.set_meta("ui_custom_feedback", true)
	_recruit_btn.set_meta("ui_custom_audio", true)
	CraftButtons.style_teahouse_seal(_recruit_btn)
	_recruit_btn.pressed.connect(func():
		if _full_redirect:
			expansion_requested.emit()
		elif not current_id.is_empty():
			recruit_requested.emit(current_id))
	action_column.add_child(_recruit_btn)


func is_full_redirect() -> bool:
	return _full_redirect


func _style_wood_redirect_button(button: Button) -> void:
	CraftButtons.style_wood_redirect(button)


func _style_seal_stamp_button(button: Button) -> void:
	CraftButtons.style_teahouse_seal(button)


func set_character_library(source: RefCounted) -> void:
	character_library = source


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled


func present_candidate(snapshot: Dictionary, hero_id: String) -> void:
	var members: Dictionary = snapshot.get("members", {})
	var data: Dictionary = members.get(hero_id, {})
	if hero_id.is_empty() or data.is_empty() or bool(data.get("owned", false)):
		current_id = ""
		_full_redirect = false
		return

	var same_hero := (current_id == hero_id)
	current_id = hero_id
	var hero: Dictionary = data.get("hero", {})
	var stats: Dictionary = data.get("stats", {})
	var talent: Dictionary = data.get("talent", {})
	var recruit_cmd: Dictionary = data.get("actions", {}).get("recruit", {})

	var h_name := String(hero.get("name", "?"))
	var h_arch := String(hero.get("archetype", hero_id))
	var h_job := String(hero.get("design_role", Glossary.job_name(h_arch)))
	var same_job_owned := 0
	for mid in members:
		var m_row: Dictionary = members[mid]
		if bool(m_row.get("owned", false)) and String(m_row.get("hero", {}).get("archetype", mid)) == h_arch:
			same_job_owned += 1
	var rng_val := int(hero.get("range", stats.get("range", 1)))
	var role_pos := GameText.camp_ui("camp_recruit_dossier.role.ranged") if rng_val >= 3 else (GameText.camp_ui("camp_recruit_dossier.role.mid") if rng_val == 2 else GameText.camp_ui("camp_recruit_dossier.role.melee"))
	var role_head := h_job if h_job != h_name else role_pos
	var own_tag := (GameText.camp_ui("camp_recruit_dossier.owned.count") % same_job_owned) if same_job_owned > 0 else GameText.camp_ui("camp_recruit_dossier.owned.none")
	var vid := String(hero.get("visual_id", ""))
	var prof: Dictionary = CatalogView.character_profiles().get(vid, {}) if not vid.is_empty() else {}
	var skill_name := String(hero.skill if hero.has("design_role") and hero.has("skill") else prof.get("skill_name", ""))
	UI.set_copy(_name_label, h_name)
	if not skill_name.is_empty():
		UI.set_copy(_role_label, CopyFormat.join_meta([role_head, skill_name, own_tag]))
	else:
		UI.set_copy(_role_label, CopyFormat.meta(role_head, own_tag))
	_role_label.visible = true

	var mat_id := String(data.get("material", "wood"))
	var mat_name := String(data.get("material_name", GameText.camp_ui("camp_recruit_dossier.present_candidate.mat_name")))
	_current_material_id = mat_id
	_material_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_material_icon.texture = UIIcons.texture_at(mat_id, 18)
	UI.set_copy(_material_label, GameText.camp_ui("camp_recruit_dossier.present_candidate.material_label_text") % mat_name)
	var mat_income := 0
	for mrow in snapshot.get("material_rows", []):
		if String(mrow.get("id", "")) == mat_id:
			mat_income = int(mrow.get("income", 0))
			break
	if _mat_new_badge != null:
		_mat_new_badge.visible = mat_id != "wood" and mat_income <= 0

	UI.set_copy(_stat_values["hp"], str(int(stats.get("hp", 0))))
	UI.set_copy(_stat_values["atk"], str(int(stats.get("atk", 0))))
	UI.set_copy(_stat_values["def"], str(int(stats.get("def", 0))))
	UI.set_copy(_stat_values["spd"], GameText.camp_ui("camp_recruit_dossier.present_candidate.text") % float(stats.get("interval", 1.5)))

	_update_talent_rows(talent, same_hero)

	var can_recruit := bool(recruit_cmd.get("ok", false))
	var gold_cost := int(recruit_cmd.get("cost", snapshot.get("recruit_cost", 0)))
	var roster_full := int(snapshot.get("roster_count", 0)) >= int(snapshot.get("roster_limit", 0))
	var shortage := maxi(0, gold_cost - int(snapshot.get("gold", 0)))

	_full_redirect = (not can_recruit) and roster_full
	_recruit_price.get_parent().visible = gold_cost > 0 and not _full_redirect
	UI.set_copy(_recruit_price_amount, CopyFormat.amount_exact(gold_cost))
	UI.set_ink(_recruit_price_amount, Color("ff8a77") if shortage > 0 else IVORY)
	ResourceTooltip.set_shortages(_recruit_price, {"gold": shortage})
	_recruit_price.get_child(0).mouse_filter = Control.MOUSE_FILTER_IGNORE if shortage > 0 else Control.MOUSE_FILTER_PASS

	if _full_redirect:
		_style_wood_redirect_button(_recruit_btn)
		_recruit_btn.disabled = false
		UI.set_copy(_recruit_btn, GameText.camp_ui("camp_recruit_dossier.present_candidate.recruit_btn_text"))
	else:
		_style_seal_stamp_button(_recruit_btn)
		_recruit_btn.disabled = not can_recruit
		UI.set_copy(_recruit_btn, GameText.camp_ui("camp_recruit_dossier.present_candidate.recruit_btn_text_2"))


func _build_talent_row(key: String) -> void:
	var row := HBoxContainer.new()
	row.name = "TalentRow_" + key
	UI.set_spacing(row, 8)

	var caption := Label.new()
	UI.set_copy(caption, TALENT_NAMES[key])
	caption.theme_type_variation = "CaptionLabel"
	UI.set_ink(caption, SAND)
	caption.custom_minimum_size = Vector2(36, 0)
	row.add_child(caption)

	var bar := Control.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(96, 10)
	bar.set_meta("multiplier", 1.0)
	bar.draw.connect(_draw_talent_bar.bind(bar))
	row.add_child(bar)

	var readout := Label.new()
	readout.theme_type_variation = "CaptionLabel"
	readout.custom_minimum_size = Vector2(44, 0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(readout)

	_talent_rows.add_child(row)
	_talent_controls[key] = {"row": row, "bar": bar, "readout": readout}


func _update_talent_rows(talent: Dictionary, same_hero: bool) -> void:
	for key: String in TALENT_NAMES:
		var controls: Dictionary = _talent_controls[key]
		var row: HBoxContainer = controls.row
		var bar: Control = controls.bar
		var readout: Label = controls.readout
		var multiplier := float(talent.get(key, 1.0))
		var changed := not is_equal_approx(float(bar.get_meta("multiplier")), multiplier)
		if same_hero and not changed:
			continue
		bar.set_meta("multiplier", multiplier)
		bar.queue_redraw()
		UI.set_copy(readout, GameText.camp_ui("camp_recruit_dossier.update_talent_rows.readout_text") if is_equal_approx(multiplier, 1.0) else "%+.0f%%" % ((multiplier - 1.0) * 100.0))
		UI.set_ink(readout, _talent_color(multiplier))
		if same_hero and motion_enabled and is_visible_in_tree():
			row.modulate = Color(1.32, 1.18, 0.72, 1.0)
			var tween := UIMotion.restart_tween(row).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(row, "modulate", Color.WHITE, 0.72)
		else:
			UIMotion.kill_tween(row)
			row.modulate = Color.WHITE


func _draw_talent_bar(bar: Control) -> void:
	var bar_size := bar.size
	var center_y := floorf(bar_size.y * 0.5)
	var middle_x := floorf(bar_size.x * 0.5)
	bar.draw_rect(Rect2(0.0, center_y - 2.0, bar_size.x, 4.0), Color("d5c6a8"))
	bar.draw_rect(Rect2(middle_x - 1.0, center_y - 4.0, 2.0, 8.0), Color("8a765c"))
	var multiplier := float(bar.get_meta("multiplier"))
	var delta := clampf((multiplier - 1.0) / 0.15, -1.0, 1.0)
	if absf(delta) > 0.03:
		var fill_width := maxf(4.0, absf(delta) * (bar_size.x * 0.48))
		var start_x := middle_x if delta > 0.0 else middle_x - fill_width
		bar.draw_rect(Rect2(start_x, center_y - 2.0, fill_width, 4.0), _talent_color(multiplier))


static func _talent_color(value: float) -> Color:
	if value >= 1.12:
		return GOLD
	if value > 1.005:
		return GREEN
	if value < 0.995:
		return ALERT
	return MUTED
