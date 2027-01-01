extends RefCounted
## Builds the two-column character dossier from a read-only character profile.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Growth = preload("res://scripts/views/residence/career/growth_path.gd")
const DOJO = preload("res://assets/residence/interior/room_floor1.png")
const FORGE_ART = preload("res://assets/forge/interior/smithy_base.png")
const CUSHION = preload("res://assets/residence/interior/zabuton_owned.png")
const PINE := Color("#24483f")
const SAGE := Color("#dfebdc")
const OCHRE := Color("#f3dfba")
const BRASS := Color("#edc889")
const CREAM := Color("#fcf6e9")
const MUTED_INK := Color("#655c4b")
const LEAF := Color("#36684e")
const TAB_ICONS := {"level":"upgrade", "quality":"amber", "skills":"skill", "talents":"doctrine", "gear":"armor", "squad":"party", "acquire":"recruit"}
const STAT_ICONS := {"hp":"health", "atk":"weapon", "def":"armor", "interval":"speed", "range":"combat/range"}
const AREA_LABELS := {"level":"nav.level", "quality":"nav.quality", "skills":"nav.career", "talents":"sheet.talents", "gear":"panel.setup.5", "squad":"nav.squad", "acquire":"nav.acquire"}
const STAT_LABELS := {"hp":"sheet.hp", "atk":"sheet.atk", "def":"sheet.def", "interval":"sheet.interval", "range":"sheet.range"}
const SKILL_LABELS := {"basic":"panel.skills.1", "tech":"panel.skills.2", "ult":"panel.skills.3", "passive":"panel.skills.4"}
const APTITUDE_KEYS := ["hp", "atk", "def"]
const APTITUDE_LABELS := {"hp":"aptitude.hp", "atk":"aptitude.atk", "def":"aptitude.def"}
const TIER_KEYS := ["aptitude.tier.0", "aptitude.tier.1", "aptitude.tier.2", "aptitude.tier.3", "aptitude.tier.4"]
const GEAR_TIER_KEYS := ["gear.tier.0", "gear.tier.1", "gear.tier.2", "gear.tier.3", "gear.tier.4"]
const GEAR_RARE_MAT_KEYS := {"purple": "gear.mat.purple", "gold_mat": "gear.mat.gold_mat"}
const TIER_INKS := [Color("#5c5346"), Color("#2f6b47"), Color("#255c8a"), Color("#6a3d85"), Color("#9a6514")]
const TIER_BACKS := [Color("#f7f3e8"), Color("#dfeee3"), Color("#dde8f2"), Color("#ece2f2"), Color("#f5e8cc")]
var right := VBoxContainer.new()
var _portrait_image: TextureRect
var _portrait_name: Label
var _specialty: Label
var _left: VBoxContainer
var _stage: Control
var _actual_visual := ""
var _shown_visual := ""
var _preview_mark: PanelContainer
var picker_row := HBoxContainer.new()
var member_row: HBoxContainer
var aptitude_block: VBoxContainer
var aptitude_header: HBoxContainer
var aptitude_tiles := {}
var aptitude_row: HBoxContainer



static func label(parent: Control, value: String, role: StringName, size_px: int, ink: Color, wrap := false) -> Label:
	var node := Label.new()
	parent.add_child(node)
	UI.Typography.apply(node, role, size_px)
	UI.set_ink(node, ink)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	UI.set_copy(node, value)
	return node


static func line(parent: Control, gap := 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	UI.set_spacing(row, gap)
	return row


static func column(parent: Control, gap := 8) -> VBoxContainer:
	var stack := VBoxContainer.new()
	parent.add_child(stack)
	UI.set_spacing(stack, gap)
	return stack


static func space(parent: Control) -> void:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(gap)


static func resource(parent: Control, key: String, amount: String, ink := UI.INK, px := 17, dark := false) -> Label:
	var group := line(parent, 6)
	group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icon := UI.icon_rect(UI.resource_symbol(key), 24 if px >= 19 else 20, &"dark" if dark else &"light", false)
	group.add_child(icon)
	UI.ResourceHint.identify(icon, key)
	return label(group, amount, &"section", px, ink)


static func surface(color: Color, x: float, y: float, raised := true) -> StyleBoxFlat:
	return UI.flat_box({
		"bg_color":color, "content_margin_left":x, "content_margin_right":x,
		"content_margin_top":y, "content_margin_bottom":y,
		"corner_radius_top_left":5, "corner_radius_top_right":5,
		"corner_radius_bottom_left":5, "corner_radius_bottom_right":5,
		"shadow_size":3 if raised else 0, "shadow_offset":Vector2(0, 2),
		"shadow_color":Color(0.20, 0.13, 0.06, 0.12)
	})


## Apply a complete control state in one theme notification.
static func apply_style(control: Control, boxes: Dictionary, inks: Dictionary = {}, sizes: Dictionary = {}) -> void:
	control.begin_bulk_theme_override()
	for key: String in boxes:
		control.add_theme_stylebox_override(key, boxes[key])
	for key: String in inks:
		control.add_theme_color_override(key, inks[key])
	for key: String in sizes:
		control.add_theme_constant_override(key, sizes[key])
	control.end_bulk_theme_override()


static func style_button(button: Button, selected := false, compact := false) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var x := 6 if compact else 12
	var y := 3 if compact else 6
	var down := surface(PINE, x, y, false)
	apply_style(button, {
		"normal": down if selected else surface(CREAM, x, y),
		"hover": surface(Color("#fffdf3"), x, y),
		"pressed": down, "hover_pressed": down,
		"disabled": down if selected else surface(Color("#e7decc"), x, y, false),
	}, {
		"font_color": UI.IVORY if selected else UI.INK,
		"font_hover_color": UI.SEAL,
		"font_pressed_color": UI.IVORY, "font_hover_pressed_color": UI.IVORY,
		"font_disabled_color": UI.IVORY if selected else UI.MUTED,
		"icon_disabled_color": Color.WHITE if selected else Color(1, 1, 1, 0.58),
	})
	UI.Typography.apply(button, &"section", 15 if compact else 16)


static func tab_icon(button: Button, symbol: String, extent: int, selected: bool) -> void:
	UI.button_icon(button, symbol, extent, &"dark" if selected else &"light")
	if selected:
		# The deferred icon binding dims disabled controls. A selected tab should stay bright.
		button.add_theme_color_override.call_deferred("icon_disabled_color", Color.WHITE)


static func secondary(button: Button) -> void:
	style_button(button)
	apply_style(button, {"normal": surface(Color("#e6ddc6"), 12, 6, false)}, {"font_color": PINE})


static func style_lock(button: Button, active: bool) -> void:
	button.custom_minimum_size.y = 34
	apply_style(button, {"normal": surface(UI.PAPER_WARM, 8, 4, false)})
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI.button_icon(button, "lock", 16, &"dark" if active else &"light")


static func crest(header: Control) -> void:
	var seal := Control.new()
	header.add_child(seal)
	seal.custom_minimum_size = Vector2(29, 29)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.draw.connect(func() -> void:
		var center := seal.size * 0.5
		seal.draw_circle(center, 14, UI.SEAL, true, -1, true)
		for i in 5:
			var axis := Vector2.UP.rotated(i * TAU / 5.0)
			var side := axis.orthogonal()
			var petal := center + axis * 6.7
			seal.draw_circle(petal, 4.0, UI.IVORY, true, -1, true)
			seal.draw_line(petal + 1.9 * axis, petal + 4.3 * axis, UI.SEAL, 1.2, true)
			seal.draw_line(center + axis * 2, petal + side * 0.3, BRASS, 1.1, true)
		seal.draw_circle(center, 1.7, BRASS, true, -1, true))


static func _waves(panel: Control, ink: Color, reach: float, radius: float) -> void:
	panel.clip_contents = true
	panel.draw.connect(func() -> void:
		var bottom := panel.size
		var cols := ceili(reach / (2.0 * radius))
		for row in 4:
			for col in cols:
				var origin := bottom - Vector2((col * 2 + row % 2) * radius, row * radius * 0.72 - radius * 0.4)
				var opacity := (1.0 - float(col) / cols) * (1.0 - row * 0.22)
				for ring in 4:
					var r := radius * (1.0 - ring * 0.23)
					var inset := 0.0 if row == 0 else 0.73
					panel.draw_arc(origin, r, PI + inset, TAU - inset, 20, Color(ink, ink.a * opacity), 1.15, true))


# Paint only the unused foot of the sheet. Dense trees and long previews keep their full height.
static func _horizon(column: VBoxContainer) -> void:
	var bottom := column.size.y
	var width := column.size.x
	var start := 0.0
	for child: Control in column.get_children():
		if child.visible: start = maxf(start, child.position.y + child.size.y)
	var h := minf(155.0, bottom - start - 8)
	if h < 65.0 or width < 360.0: return
	var sun := Vector2(width * 0.78, bottom - 0.67 * h)
	column.draw_circle(sun, h * 0.195, Color("#c879493d"), true, -1.0, true)
	for i in 3:
		var p := sun - Vector2(0.46 + i * 0.17, 0.07 * sin(i * 2.0)) * h
		var wing := 5.0 - i
		column.draw_polyline(PackedVector2Array([p + Vector2(-wing, -2), p, p + Vector2(wing, -3)]), Color("#5a5d495a"), 1.1, true)
	var tints := [Color("#586f6526"), Color("#516b5d2b"), Color("#38544836")]
	for ridge in 3:
		var points := PackedVector2Array()
		for j in 181:
			var x := j / 180.0
			var wave := 0.53 + 0.19 * cos(x * 16 + ridge * 2.4) + 0.09 * sin(x * 37 - ridge) + 0.05 * sin(x * 82 + ridge)
			var y := (wave + 0.014 * sin(j * 7.9)) * h * (1.06 - ridge * 0.30)
			if x <= 0.06 + 0.12 * ridge: continue
			points.append(Vector2(x * width, bottom - y * smoothstep(0.06 + 0.12 * ridge, 0.86, x)))
		points.append(Vector2(width, bottom))
		column.draw_colored_polygon(points, tints[ridge])


static func paper(parent: Control, color: Color, pad_x: int, pad_y: int) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	UI.set_panel_style(panel, surface(color, pad_x, pad_y, pad_y > 3))
	return panel


static func choice(parent: Control, value: String, active: bool, callback: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.toggle_mode = true
	button.set_pressed_no_signal(active)
	style_button(button, active, true)
	UI.set_copy(button, value)
	button.pressed.connect(callback)
	return button


func build(parent: Control, id: String, profile: Dictionary, catalog: Dictionary, model: RefCounted, library: RefCounted, owned: bool, pin_portrait := false, member_tag := "") -> void:
	var split := HBoxContainer.new()
	parent.add_child(split)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(split, 20)
	var left := VBoxContainer.new()
	_left = left
	left.custom_minimum_size.x = 352
	if pin_portrait and parent.get_parent() is ScrollContainer:
		var viewport := parent.get_parent() as ScrollContainer
		left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		left.custom_minimum_size.y = viewport.size.y
		var resize_left := func() -> void: left.custom_minimum_size.y = viewport.size.y
		viewport.resized.connect(resize_left)
		left.tree_exiting.connect(viewport.disconnect.bind(&"resized", resize_left), CONNECT_ONE_SHOT)
	UI.set_spacing(left, 0)
	split.add_child(left)
	if owned:
		member_row = HBoxContainer.new()
		left.add_child(member_row)
		UI.set_spacing(member_row, 8)
	var form: Dictionary = model.class_appearance(id, profile)
	_actual_visual = form.visual
	_shown_visual = form.visual
	_portrait(left, library, form.visual, int(profile.get("quality", 0)))
	var identity := paper(left, PINE, 20, 16)
	_waves(identity, Color(0.97, 0.84, 0.52, 0.19), 210, 24)
	var bio := VBoxContainer.new()
	identity.add_child(bio)
	UI.set_spacing(bio, 8)
	var origin := String(profile.get("template_id", profile.get("id", id)))
	if not catalog.heroes.has(origin): origin = id
	var handler := str(profile.get("id", origin))
	if not catalog.heroes.has(handler): handler = origin
	var duty: String = catalog.heroes[handler].duty
	var role := HBoxContainer.new()
	bio.add_child(role)
	UI.set_spacing(role, 9)
	_specialty = label(role, CopyFormat.meta(catalog.heroes[handler].role, duty), &"section", 16, BRASS)
	_specialty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if owned or profile.has("aptitude"):
		var quality := clampi(int(profile.get("quality", 0)), 0, 4)
		var badge := paper(role, TIER_BACKS[quality], 10, 2)
		label(badge, GameText.five_class("sheet.quality") % GameText.five_class(TIER_KEYS[quality]), &"section", 14, TIER_INKS[quality]).name = "MemberQuality"
	var line := HBoxContainer.new()
	bio.add_child(line)
	UI.set_spacing(line, 8)
	_portrait_name = label(line, form.name, &"display", 32, UI.IVORY)
	_portrait_name.name = "FormName"
	if not member_tag.is_empty():
		label(line, member_tag, &"caption", 14, BRASS).name = "MemberIndexTag"
	var level := CopyFormat.level(profile.level)
	if owned and profile.has("level_cap"): level += " / %d" % int(profile.level_cap)
	var head := label(line, level if owned else GameText.five_class("preview.recruited") % level, &"heading", 20, UI.IVORY)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if owned:
		var row := HFlowContainer.new()
		bio.add_child(row)
		UI.set_spacing(row, 8, 4)
		var books := label(row, GameText.five_class("study.handbooks") % int(model.state.five_class.handbooks), &"caption", 14, Color("#efe7d3"))
		books.mouse_filter = Control.MOUSE_FILTER_STOP
		books.accessibility_description = GameText.five_class("sheet.book_source")
		var items: Dictionary = model.state.five_class.members.get(id, {}).get("items", {})
		for part: String in ["weapon", "armor", "trinket"]:
			var piece: Dictionary = model.state.five_class.inventory.get(items.get(part, ""), {})
			var glyph := UI.icon_rect({"weapon":"weapon", "armor":"armor", "trinket":"amber"}[part], 16)
			row.add_child(glyph)
			glyph.mouse_filter = Control.MOUSE_FILTER_STOP
			glyph.accessibility_name = GameText.gear_workshop(part)
			if piece.is_empty():
				glyph.modulate.a = 0.4
				glyph.accessibility_name += " " + GameText.five_class("sheet.vacant")
			else:
				glyph.accessibility_name += " %s +%d" % [gear_quality_name(piece.q), piece.enhance]
		if int(profile.level) < 100:
			var cap := int(profile.get("level_cap", 100))
			var capped := int(profile.level) >= cap
			var action := "five_break" if capped else "five_study"
			var key := id if capped else id + "@" + str(int(profile.level) + 1)
			if model.availability(action, key).get("ok", false):
				label(row, GameText.five_class("sheet.can_break" if capped else "sheet.can_level"), &"section", 14, BRASS)
	split.add_child(right)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(right, 14)
	right.draw.connect(_horizon.bind(right))
	right.sort_children.connect(right.queue_redraw)
	right.add_child(picker_row)
	UI.set_spacing(picker_row, 8)


var _stat_deltas := {}
var _level_preview: Label


func preview_stats(profile: Dictionary, target: Dictionary) -> void:
	if not is_instance_valid(_level_preview): return
	UI.set_copy(_level_preview, GameText.five_class("sheet.next") % CopyFormat.level(target.level) if not target.is_empty() else "")
	for key: String in _stat_deltas:
		var delta := int(target.get(key, profile[key])) - int(profile[key])
		_stat_deltas[key].get_parent().visible = delta > 0
		UI.set_copy(_stat_deltas[key], "+%d" % delta if delta > 0 else "")


## Keep the current and projected values under the portrait as the study target changes.
func overview_stats(profile: Dictionary, next: Dictionary) -> void:
	_stage.custom_minimum_size.y = 242
	var paper_stats := paper(_left, CREAM, 14, 8)
	paper_stats.name = "OverviewStats"
	var body := VBoxContainer.new()
	paper_stats.add_child(body)
	UI.set_spacing(body, 4)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := label(header, GameText.five_class("sheet.stats"), &"section", 15, PINE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_preview = label(header, "", &"caption", 14, LEAF)
	if not next.is_empty():
		var capped := int(profile.level) >= int(profile.get("level_cap", 0))
		UI.set_copy(_level_preview, GameText.five_class("sheet.after_break" if capped else "sheet.next") % CopyFormat.level(next.level))
	var grid := GridContainer.new()
	body.add_child(grid)
	grid.columns = 2
	for key: String in STAT_LABELS:
		var line := HBoxContainer.new()
		grid.add_child(line)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_spacing(line, 4)
		line.add_child(UI.icon_rect(STAT_ICONS[key], 16))
		label(line, GameText.five_class(STAT_LABELS[key]), &"caption", 13, MUTED_INK)
		var value := str(int(profile[key]))
		if key == "interval": value = GameText.five_class("sheet.seconds") % float(profile[key])
		if key == "range": value = GameText.five_class("sheet.tiles") % int(profile[key])
		label(line, value, &"section", 16, UI.INK).name = "Attr_" + key
		if key in APTITUDE_KEYS:
			var mark := paper(line, SAGE, 3, 0)
			var gain := int(next.get(key, profile[key])) - int(profile[key])
			var delta := label(mark, "+%d" % gain, &"caption", 13, LEAF)
			delta.name = "Delta_" + key
			mark.visible = gain > 0
			_stat_deltas[key] = delta


func stats(profile: Dictionary, next: Dictionary) -> void:
	var line := HBoxContainer.new()
	right.add_child(line)
	var title := label(line, GameText.five_class("sheet.stats"), &"heading", 20, PINE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not next.is_empty():
		var personal_cap := 20 * (1 + int(profile.get("breaks", 0)))
		var cap := mini(personal_cap, int(profile.get("level_cap", personal_cap)))
		var gated := int(profile.level) >= cap
		_level_preview = label(line, GameText.five_class("sheet.after_break" if gated else "sheet.next") % CopyFormat.level(next.level), &"section", 16, LEAF)
	_stats(profile, next)


func aptitude(profile: Dictionary) -> void:
	var quality_value: int = _whole_int(profile.get("quality", null))
	var cap_value: int = _whole_int(profile.get("aptitude_cap", null))
	var raw_apt: Variant = profile.get("aptitude", null)
	if quality_value < 0 or quality_value > 4 or cap_value <= 0 or not (raw_apt is Dictionary):
		return
	var apt: Dictionary = raw_apt
	if apt.size() != APTITUDE_KEYS.size():
		return
	var values := {}
	for key: String in APTITUDE_KEYS:
		if not apt.has(key):
			return
		var parsed := _whole_int(apt.get(key, null))
		if parsed < 1 or parsed > 20:
			return
		values[key] = parsed
	var card := VBoxContainer.new()
	card.name = "AptitudeBlock"
	aptitude_block = card
	right.add_child(card)
	UI.set_spacing(card, 14)
	var header := HBoxContainer.new()
	aptitude_header = header
	card.add_child(header)
	UI.set_spacing(header, 8)
	var heading := label(header, GameText.five_class("aptitude.title"), &"heading", 20, PINE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	aptitude_row = row
	card.add_child(row)
	UI.set_spacing(row, 8)
	for key: String in APTITUDE_KEYS:
		var value: int = int(values[key])
		var tier := _aptitude_tier(value)
		var tile := paper(row, CREAM, 14, 13)
		tile.name = "AptitudeTile_" + key
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lines := VBoxContainer.new()
		tile.add_child(lines)
		aptitude_tiles[key] = lines
		UI.set_spacing(lines, 10)
		var top := HBoxContainer.new()
		lines.add_child(top)
		UI.set_spacing(top, 6)
		top.add_child(UI.icon_rect(STAT_ICONS[key], 22))
		var stat_lbl := label(top, GameText.five_class(APTITUDE_LABELS[key]), &"section", 17, UI.INK)
		stat_lbl.name = "AptitudeLabel_" + key
		stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var chip := paper(top, TIER_BACKS[tier], 6, 1)
		var tier_lbl := label(chip, GameText.five_class(TIER_KEYS[tier]), &"caption", 12, TIER_INKS[tier])
		tier_lbl.name = "AptitudeTier_" + key
		chip.accessibility_description = GameText.career_tree("stats_rate") % [GameText.five_class(APTITUDE_LABELS[key]), GameText.five_class(STAT_LABELS[key])]
		var bottom := HBoxContainer.new()
		lines.add_child(bottom)
		UI.set_spacing(bottom, 8)
		var val_lbl := label(bottom, GameText.five_class("aptitude.value") % [value, cap_value], &"heading", 24, UI.INK)
		val_lbl.name = "AptitudeValue_" + key
		val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label(bottom, GameText.five_class(STAT_LABELS[key]), &"caption", 13, UI.MUTED)
		var bonus_lbl := label(bottom, GameText.five_class("aptitude.bonus") % (float(value) * 0.5), &"caption", 13, TIER_INKS[tier])
		bonus_lbl.name = "AptitudeBonus_" + key
		var gauge := ProgressBar.new()
		gauge.show_percentage = false
		gauge.custom_minimum_size.y = 6
		gauge.max_value = cap_value
		gauge.value = value
		apply_style(gauge, {"background": UI.make_box(UI.PAPER_RECESS), "fill": UI.make_box(TIER_INKS[tier])})
		lines.add_child(gauge)


static func _aptitude_tier(value: int) -> int:
	if value <= 3: return 0
	if value <= 7: return 1
	if value <= 11: return 2
	if value <= 15: return 3
	return 4


static func _whole_int(raw: Variant) -> int:
	if raw is int:
		return raw
	if raw is float and not is_nan(raw) and not is_inf(raw) and raw == floorf(raw):
		return int(raw)
	return -1


static func aptitude_pending_card(
	parent: Control,
	kind: String,
	old_cap: int,
	new_cap: int,
	current_apt: Dictionary,
	candidate_apt: Dictionary,
	locks: Array,
	on_keep: Callable,
	on_accept: Callable,
	keep_ok: bool,
	accept_ok: bool,
	reason_text: String,
	add_retry: Callable
) -> PanelContainer:
	var panel := paper(parent, UI.PAPER_RAISED, 14, 10)
	panel.name = "AptitudePendingPanel"
	var stack := VBoxContainer.new()
	UI.set_spacing(stack, 6)
	panel.add_child(stack)
	var is_promo := kind == "promotion"
	var title_key := "aptitude.pending_promotion" if is_promo else "aptitude.pending_manual"
	var head := HBoxContainer.new()
	stack.add_child(head)
	var title := label(head, GameText.five_class(title_key), &"section", 16, UI.SEAL if is_promo else UI.INK)
	title.name = "AptitudePendingTitle"
	var hint_key := "aptitude.pending_promotion_hint" if is_promo else "aptitude.pending_hint"
	var hint := label(head, GameText.five_class(hint_key), &"caption", 13, UI.MUTED)
	hint.name = "AptitudePendingHint"
	var col_head := HBoxContainer.new()
	stack.add_child(col_head)
	UI.set_spacing(col_head, 8)
	var head_stat := label(col_head, "", &"caption", 12, UI.MUTED)
	head_stat.custom_minimum_size.x = 92
	var head_old := label(col_head, GameText.five_class("aptitude.pending_col_old"), &"caption", 12, UI.MUTED)
	head_old.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_new := label(col_head, GameText.five_class("aptitude.pending_col_new"), &"caption", 12, UI.MUTED)
	head_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_delta := label(col_head, "", &"caption", 12, UI.MUTED)
	head_delta.custom_minimum_size.x = 96
	for key: String in APTITUDE_KEYS:
		var old_val := _whole_int(current_apt.get(key, -1))
		var new_val := _whole_int(candidate_apt.get(key, -1))
		var row := HBoxContainer.new()
		row.name = "AptitudePendingRow_" + key
		stack.add_child(row)
		UI.set_spacing(row, 8)
		var name_box := HBoxContainer.new()
		name_box.custom_minimum_size.x = 92
		UI.set_spacing(name_box, 4)
		row.add_child(name_box)
		label(name_box, GameText.five_class(APTITUDE_LABELS[key]), &"section", 14, UI.INK)
		if key in locks:
			var lock_lbl := label(name_box, GameText.five_class("aptitude.lock_tag"), &"caption", 11, UI.SEAL)
			lock_lbl.name = "AptitudePendingLock_" + key
		var old_text := "%d/%d (%s)" % [old_val, old_cap, GameText.five_class("aptitude.bonus") % (float(old_val) * 0.5)]
		var old_lbl := label(row, old_text, &"body", 14, TIER_INKS[_aptitude_tier(old_val)])
		old_lbl.name = "AptitudePendingOld_" + key
		old_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var new_tier := _aptitude_tier(new_val)
		var new_text := "%d/%d (%s)" % [new_val, new_cap, GameText.five_class("aptitude.bonus") % (float(new_val) * 0.5)]
		var new_lbl := label(row, new_text, &"body", 14, TIER_INKS[new_tier])
		new_lbl.name = "AptitudePendingNew_" + key
		new_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var delta := new_val - old_val
		var delta_text := ""
		var delta_ink := UI.MUTED
		if delta > 0:
			delta_text = "+%d (+%.1f%%)" % [delta, float(delta) * 0.5]
			delta_ink = UI.GREEN
		elif delta < 0:
			delta_text = "%d (%.1f%%)" % [delta, float(delta) * 0.5]
			delta_ink = UI.SEAL
		else:
			delta_text = GameText.five_class("aptitude.pending_delta_same")
		var delta_lbl := label(row, delta_text, &"caption", 13, delta_ink)
		delta_lbl.name = "AptitudePendingDelta_" + key
		delta_lbl.custom_minimum_size.x = 96
	if not reason_text.is_empty():
		var reason_lbl := label(stack, reason_text, &"caption", 13, UI.SEAL, true)
		reason_lbl.name = "AptitudePendingReason"
	var btn_row := HFlowContainer.new()
	UI.set_spacing(btn_row, 12, 5)
	stack.add_child(btn_row)
	var keep_btn := Button.new()
	keep_btn.name = "AptitudeKeepButton"
	btn_row.add_child(keep_btn)
	UI.set_copy(keep_btn, GameText.five_class("aptitude.keep_btn"))
	keep_btn.disabled = not keep_ok
	keep_btn.pressed.connect(on_keep)
	var accept_btn := Button.new()
	accept_btn.name = "AptitudeAcceptButton"
	btn_row.add_child(accept_btn)
	UI.set_copy(accept_btn, GameText.five_class("aptitude.accept_btn"))
	accept_btn.disabled = not accept_ok
	if accept_ok:
		UI.style_seal_button(accept_btn)
	accept_btn.pressed.connect(on_accept)
	if kind == "manual":
		add_retry.call(btn_row, stack)
	return panel


static func retry_controls(row: Control, stack: Control, owner_panel: Variant, uid: String, revision: int, locks: Array) -> void:
	var quote: Dictionary = owner_panel._apt_quote(uid, "retry", locks, revision)
	var mask: int = owner_panel._apt_locks_to_mask(locks)
	var retry: Button = owner_panel._button(row, GameText.five_class("aptitude.retry"),
		owner_panel._open_apt_confirm.bind(uid, "retry", revision, mask, quote))
	retry.name = "AptitudeRetryButton"
	retry.disabled = owner_panel._apt_busy or not quote.ok
	if quote.ok:
		label(row, GameText.five_class("aptitude.retry_cost") % int(quote.tickets), &"caption", 12, UI.INK)
	else:
		label(stack, owner_panel._apt_error_text(quote.code), &"caption", 13, UI.SEAL, true)
	if owner_panel._apt_confirm == "retry":
		owner_panel._render_apt_confirm(stack, uid, quote)


func preview_form(form: Dictionary, library: RefCounted, specialty := "") -> void:
	if not specialty.is_empty(): UI.set_copy(_specialty, specialty)
	if form.visual == _shown_visual: return
	_shown_visual = form.visual
	_portrait_image.texture = character_texture(library, _shown_visual)
	_portrait_image.set_meta("visual_id", _shown_visual)
	UI.set_copy(_portrait_name, form.name)
	_preview_mark.visible = _shown_visual != _actual_visual


static func _quality_light(light: Control, grade: int) -> void:
	var color: Color = TIER_INKS[grade]
	var center := light.size * Vector2(0.5, 0.79)
	light.draw_set_transform(center, 0.0, Vector2(1.0, 0.21))
	for i in 5:
		light.draw_arc(Vector2.ZERO, 96.0 + 3.0 * i, 0.0, TAU, 72, Color(color, 0.28 - i * 0.05), 3.0, true)
	light.draw_arc(Vector2.ZERO, 96.0, 0.0, TAU, 72, Color(color, 0.87), 2.5, true)
	light.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _portrait(parent: Control, library: RefCounted, visual: String, grade: int) -> void:
	var stage := Control.new()
	_stage = stage
	parent.add_child(stage)
	stage.custom_minimum_size.y = 345
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	var backdrop := _image(stage, DOJO)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var cushion := _image(stage, CUSHION)
	_place(cushion, 0.79, Vector2(192, 48), 21)
	if grade > 0 and grade < TIER_INKS.size():
		var light := Control.new()
		light.name = "QualityLight"
		stage.add_child(light)
		light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		light.draw.connect(_quality_light.bind(light, grade))
		light.resized.connect(light.queue_redraw)
	_portrait_image = _image(stage, character_texture(library, visual))
	_portrait_image.name = "CharacterPortrait"
	_portrait_image.set_meta("visual_id", visual)
	_place(_portrait_image, 0.79, Vector2(224, 198), 0)
	_preview_mark = paper(stage, PINE, 10, 4)
	_preview_mark.name = "FormPreview"
	_preview_mark.position = Vector2(12, 12)
	_preview_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label(_preview_mark, GameText.five_class("form.preview"), &"caption", 14, UI.IVORY)
	_preview_mark.hide()


static func character_texture(library: RefCounted, visual: String) -> Texture2D:
	var action: StringName = library.default_action(visual)
	var frames: SpriteFrames = library.idle_frames(visual, true)
	if frames == null or action == &"": return null
	var crop := AtlasTexture.new()
	crop.atlas = frames.get_frame_texture(action, 0)
	crop.region = library.bounds(visual, action)
	return crop


static func _image(parent: Control, texture: Texture2D) -> TextureRect:
	var image := TextureRect.new()
	parent.add_child(image)
	image.texture = texture
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return image


static func _place(node: Control, baseline: float, dimensions: Vector2, shift: int) -> void:
	node.anchor_left = 0.5
	node.anchor_right = 0.5
	node.anchor_top = baseline
	node.anchor_bottom = baseline
	node.offset_left = -dimensions.x / 2
	node.offset_right = dimensions.x / 2
	node.offset_top = shift - dimensions.y
	node.offset_bottom = shift


func _stats(profile: Dictionary, next: Dictionary) -> void:
	var major := HBoxContainer.new()
	right.add_child(major)
	var minor := HBoxContainer.new()
	right.add_child(minor)
	UI.set_spacing(major, 12)
	UI.set_spacing(minor, 12)
	for key: String in STAT_LABELS:
		var primary := key in ["hp", "atk"]
		var color := SAGE if key == "hp" else (OCHRE if key == "atk" else CREAM)
		var tile := paper(major if primary else minor, color, 18 if primary else 14, 14 if primary else 12)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if primary:
			var pattern := Color(0.18, 0.41, 0.32, 0.21) if key == "hp" else Color(0.69, 0.39, 0.13, 0.23)
			_waves(tile, pattern, 145, 19)
		var lines := VBoxContainer.new()
		tile.add_child(lines)
		UI.set_spacing(lines, 6 if primary else 4)
		var heading := HBoxContainer.new()
		lines.add_child(heading)
		UI.set_spacing(heading, 8)
		heading.add_child(UI.icon_rect(STAT_ICONS[key], 24 if primary else 20))
		label(heading, GameText.five_class(STAT_LABELS[key]), &"section", 17 if primary else 15, PINE if key == "hp" else UI.INK)
		var values := HBoxContainer.new()
		lines.add_child(values)
		UI.set_spacing(values, 12)
		var value := str(int(profile[key]))
		if key == "interval": value = GameText.five_class("sheet.seconds") % float(profile[key])
		if key == "range": value = GameText.five_class("sheet.tiles") % int(profile[key])
		label(values, value, &"heading", 39 if primary else 23, UI.INK).name = "Attr_" + key
		if not next.is_empty() and key in APTITUDE_KEYS:
			var delta := int(next[key]) - int(profile[key])
			var badge := paper(values, Color("#c3dfc0"), 9, 2)
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var gain := label(badge, "+%d" % delta, &"action", 17, Color("#21533a"))
			gain.name = "Delta_" + key
			badge.visible = delta > 0
			_stat_deltas[key] = gain


func sections(current: String, owned: bool, callback: Callable) -> HBoxContainer:
	var tabs := HBoxContainer.new()
	picker_row.add_child(tabs)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(tabs, 7)
	var areas := ["level", "quality", "talents", "gear", "squad"] if owned else ["acquire", "skills"]
	for area: String in areas:
		var key: String = "nav.preview" if area == "skills" and not owned else AREA_LABELS[area]
		var here := area == current
		var button := tab(tabs, GameText.five_class(key), here, callback.bind(area))
		if owned and current == "skills" and area == "level":
			apply_style(button, {"normal": surface(SAGE, 6, 3, false)}, {"font_color": PINE})
		button.name = "Section_" + area
		button.custom_minimum_size.y = 44
		if not here and not (owned and current == "skills" and area == "level"):
			apply_style(button, {"normal": surface(Color.TRANSPARENT, 6, 3, false)})
		tab_icon(button, TAB_ICONS[area], 16, area == current)
	return tabs


static func tab(parent: Control, title: String, active: bool, callback: Callable) -> Button:
	var button := choice(parent, title, active, callback)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 38
	button.toggle_mode = active
	button.disabled = active
	if active:
		_waves(button, Color(0.98, 0.86, 0.63, 0.14), 52, 11)
	return button


func quality_path(quality: int, caps: Array) -> void:
	var points := GameCatalogView.career_point_caps()
	var steps := HBoxContainer.new()
	steps.name = "QualityPath"
	right.add_child(steps)
	UI.set_spacing(steps, 8)
	for tier in 5:
		var current := tier == quality
		var tile := paper(steps, TIER_BACKS[tier], 4, 8)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if current:
			UI.set_panel_style(tile, surface(TIER_INKS[tier], 4, 8))
			_waves(tile, Color(1, 0.95, 0.82, 0.22), 85, 13)
		var column := VBoxContainer.new()
		tile.add_child(column)
		UI.set_spacing(column, 2)
		var title := GameText.five_class(TIER_KEYS[tier])
		var step := label(column, title, &"heading", 21, UI.IVORY if current else TIER_INKS[tier])
		step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if current:
			tile.name = "QualityBadge"
			step.name = "QualityValue"
		var ink := UI.IVORY if current else UI.INK
		var apt := label(column, GameText.career_tree("roll_label") % int(caps[tier]), &"caption", 13, ink)
		apt.name = "QualityAptitude%d" % tier
		apt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var limit := label(column, GameText.career_tree("points_label") % int(points[tier]), &"caption", 13, ink)
		limit.name = "QualityTalents%d" % tier
		limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.accessibility_description = GameText.career_tree("max_talent") % int(points[tier])


static func branch_skills(options: Array, slot: String, rank: int, details := false) -> String:
	var lines := PackedStringArray()
	for option: Dictionary in options:
		var caption := CopyFormat.join_meta([option.name, option.duty, option.skill_cues[slot]])
		if details:
			caption += "\n" + skill_value(option.kit[slot], rank)
		lines.append(caption)
	return "\n".join(lines)


func skills(hero: Dictionary, profile: Dictionary, selected: String, callback: Callable, options: Array = []) -> void:
	var modern := profile.has("base_class_id")
	var promoted := bool(profile.get("branch_passive", false))
	var choosing := modern and not promoted
	var preview_rank := 1
	var grid := HBoxContainer.new()
	grid.name = "SkillStrip"
	UI.set_spacing(grid, 6)
	right.add_child(grid)
	for key: String in ["basic", "tech", "passive", "ult"]:
		var branch_slot := choosing and key in ["passive", "ult"]
		var cue := String(hero.skill_cues[key])
		if branch_slot:
			cue = GameText.career_tree("need_branch" if key == "passive" else "need_ult")
		var category := GameText.five_class(SKILL_LABELS[key])
		var active := key == selected
		var button := choice(grid, "", active, callback.bind(key))
		button.accessibility_name = CopyFormat.meta(category, cue)
		if branch_slot:
			button.accessibility_description = branch_skills(options, key, preview_rank, true)
		elif not active:
			var shown_rank := int(profile.get(key, 0)) if key in ["tech", "ult"] else 0
			if modern and shown_rank == 0:
				shown_rank = 4 if key == "ult" else 2 if key == "tech" else 0
			var effect := Growth.skill_effect(profile, key) if modern else ""
			button.accessibility_description = effect if not effect.is_empty() else skill_value(str(hero.kit[key]), shown_rank)
		button.name = "Skill_" + key
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 58
		if active:
			button.disabled = true
			apply_style(button, {"disabled": surface(PINE, 6, 2, false)})
		var body := VBoxContainer.new()
		button.add_child(body)
		body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.set_spacing(body, 0)
		var line := HBoxContainer.new()
		body.add_child(line)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.set_spacing(line, 4)
		var symbol: String = {"basic":"weapon", "tech":"skill", "ult":"inscription", "passive":"doctrine"}[key]
		line.add_child(UI.icon_rect(symbol, 16, &"dark" if active else &"light"))
		label(line, category, &"caption", 13, BRASS if active else UI.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
		if modern and not branch_slot and key in ["tech", "ult"] and int(profile.get(key, 0)) == 0:
			var lock := "skill.locked_green" if key == "tech" else "skill.locked_purple"
			label(line, GameText.five_class(lock), &"caption", 12, BRASS if active else UI.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := label(body, cue, &"section", 15, UI.IVORY if active else UI.INK)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var detail := paper(right, UI.PAPER_WARM, 14, 9)
	detail.custom_minimum_size.y = 72
	var lines := VBoxContainer.new()
	detail.add_child(lines)
	UI.set_spacing(lines, 3)
	var state := ""
	var rank := int(profile.get(selected, 0)) if selected in ["tech", "ult"] else 0
	if modern:
		if selected == "tech" and rank == 0: state = _skill_gate("tech")
		if selected == "ult" and rank == 0:
			state = _skill_gate("ult")
		if selected == "passive" and not profile.get("branch_passive", false): state = GameText.five_class("skill.branch")
	else:
		var unlock: int = {"basic":1, "tech":2, "ult":4, "passive":12}[selected]
		if int(profile.level) < unlock: state = GameText.five_class("skill.unlock") % CopyFormat.level(unlock)
	if selected == "ult": state = CopyFormat.meta(state, GameText.five_class("skill.energy")) if not state.is_empty() else GameText.five_class("skill.energy")
	var header := label(lines, state, &"section", 15, UI.SEAL)
	header.name = "SkillHeader"
	header.visible = not state.is_empty()
	var current: String
	if choosing and selected in ["ult", "passive"]:
		current = branch_skills(options, selected, preview_rank)
	else:
		current = Growth.skill_effect(profile, selected) if modern else ""
		if current.is_empty(): current = skill_value(hero.kit[selected], rank)
	label(lines, current, &"body", 17, UI.INK, true).name = "SkillDescription"


static func skill_value(source: String, _rank := 0) -> String:
	var rule := RegEx.new()
	rule.compile("([0-9.]+)→([0-9.]+)%")
	var result := source
	for hit: RegExMatch in rule.search_all(source):
		result = result.replace(hit.get_string(), hit.get_string(1) + "%")
	return result.replace("%A", GameText.five_class("panel.skills.6")).replace("%H", GameText.five_class("panel.skills.7"))


func actions() -> HFlowContainer:
	var spacer := Control.new()
	right.add_child(spacer)
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shelf := paper(right, UI.PAPER_RECESS, 12, 9)
	var footer := HFlowContainer.new()
	shelf.add_child(footer)
	UI.set_spacing(footer, 8, 5)
	return footer


const GEAR_GIFT_Q_FALLBACK := {5: 0, 15: 0, 25: 2, 35: 2, 45: 3}


static func gear_quality_name(q: int) -> String:
	return GameText.five_class(GEAR_TIER_KEYS[clampi(q, 0, GEAR_TIER_KEYS.size() - 1)])


static func gear_quality_ink(q: int) -> Color:
	return TIER_INKS[clampi(q, 0, TIER_INKS.size() - 1)]


static func gear_quality_back(q: int) -> Color:
	return TIER_BACKS[clampi(q, 0, TIER_BACKS.size() - 1)]


static func gear_gift_quality(stage: int, model: RefCounted = null) -> int:
	if model != null and model.has_method("equipment_gift_q"):
		return int(model.call("equipment_gift_q", stage))
	return int(GEAR_GIFT_Q_FALLBACK.get(stage, -1))


static func gear_bonus_text(item_slot: String, item: Dictionary, snap: Dictionary = {}, uid := "", model: RefCounted = null, profile: Dictionary = {}) -> String:
	var st := {}
	if model != null and model.has_method("equipment_stats"):
		st = model.call("equipment_stats", item_slot, int(item.get("q", 0)), int(item.get("enhance", 0)))
	elif not uid.is_empty():
		var all_stats: Variant = snap.get("gear_stats", {})
		if all_stats is Dictionary:
			var entry: Variant = (all_stats as Dictionary).get(uid, {})
			if entry is Dictionary:
				st = entry as Dictionary
	if st.is_empty():
		if item_slot == "trinket" and profile.has("ti"):
			return "+" + String.num(float(profile.ti), 1) + ("" if int(item.get("style", 0)) == 0 else "%")
		return ""
	if item_slot == "weapon":
		return GameText.five_class("panel.gear.8") % String.num(100.0 * float(st.attack_pct), 1)
	if item_slot == "armor":
		return GameText.five_class("panel.gear.9") % [String.num(100.0 * float(st.hp_pct), 1), int(st.armor_add)]
	return "+" + String.num(float(st.ti), 1) + ("" if int(item.get("style", 0)) == 0 else "%")


static func gear_refund(snap: Dictionary, uid: String) -> Dictionary:
	var refunds: Variant = snap.get("gear_refunds", {})
	if refunds is Dictionary:
		var entry: Variant = (refunds as Dictionary).get(uid, {})
		if entry is Dictionary:
			var d := entry as Dictionary
			return {
				"gold": int(d.get("gold", 0)),
				"material": int(d.get("material", 0)),
				"purple": int(d.get("purple", 0)),
				"gold_mat": int(d.get("gold_mat", 0)),
			}
	return {"gold": 0, "material": 0, "purple": 0, "gold_mat": 0}


static func action_materials_text(materials: Dictionary) -> String:
	var parts := PackedStringArray()
	var base := CopyFormat.resource_bundle(materials)
	if not base.is_empty():
		parts.append(base)
	for key: String in GEAR_RARE_MAT_KEYS:
		var amount := int(materials.get(key, 0))
		if amount > 0:
			var label_key: String = GEAR_RARE_MAT_KEYS[key]
			parts.append("%s %s" % [GameText.five_class(label_key), CopyFormat.amount_exact(amount)])
	return CopyFormat.join_meta(parts)


static func refund_text(raw: String, refund: Dictionary) -> String:
	var parts := PackedStringArray()
	var bundle := {}
	var gold := int(refund.get("gold", 0))
	var material := int(refund.get("material", 0))
	if gold > 0:
		bundle.gold = gold
	if material > 0:
		bundle[raw] = material
	var base := CopyFormat.resource_bundle(bundle)
	if not base.is_empty():
		parts.append(base)
	for key: String in GEAR_RARE_MAT_KEYS:
		var amount := int(refund.get(key, 0))
		if amount > 0:
			var label_key: String = GEAR_RARE_MAT_KEYS[key]
			parts.append("%s %s" % [GameText.five_class(label_key), CopyFormat.amount_exact(amount)])
	return CopyFormat.join_meta(parts)


static func salvage_item_name(snap: Dictionary, catalog: Dictionary, uid: String, item_slot: String) -> String:
	var inv: Dictionary = snap.get("five_class", {}).get("inventory", {})
	var item: Dictionary = inv.get(uid, {})
	if item.is_empty():
		return uid
	var tier := clampi(int(item.get("q", 0)), 0, GEAR_TIER_KEYS.size() - 1)
	var enhancement := int(item.get("enhance", 0))
	var item_job := String(item.get("job", ""))
	var style_name := ""
	if item_slot == "weapon" and catalog.roles.has(item_job):
		var weapons: Array = catalog.roles[item_job].weapons
		style_name = String(weapons[clampi(int(item.get("style", 0)), 0, weapons.size() - 1)])
	elif item_slot == "armor":
		var armor_styles := [GameText.five_class("panel.styles.1"), GameText.five_class("panel.styles.2"), GameText.five_class("panel.styles.3")]
		style_name = armor_styles[clampi(int(item.get("style", 0)), 0, armor_styles.size() - 1)]
	else:
		var trinket_styles := [GameText.five_class("panel.styles.4"), GameText.five_class("panel.styles.5"), GameText.five_class("panel.styles.6")]
		style_name = trinket_styles[clampi(int(item.get("style", 0)), 0, trinket_styles.size() - 1)]
	style_name = style_name.replace("%A", GameText.five_class("panel.skills.6")).replace("%H", GameText.five_class("panel.skills.7"))
	return CopyFormat.meta("%s +%d" % [gear_quality_name(tier), enhancement], style_name)


static func ink_tab(link: Button, active: bool) -> void:
	var clean := surface(Color.TRANSPARENT, 4, 2, false)
	apply_style(link, {
		"normal": clean, "disabled": clean, "pressed": clean, "hover_pressed": clean,
		"hover": surface(Color("#fffcf078"), 4, 2, false),
	}, {"font_disabled_color": UI.SEAL, "font_pressed_color": UI.SEAL, "font_hover_pressed_color": UI.SEAL})
	link.custom_minimum_size.y = 34
	link.draw.connect(func() -> void:
		var width := link.size.x
		var y := link.size.y - 2.0
		link.draw_line(Vector2(-3, y), Vector2(width + 3, y), Color("#70522b40"), 1)
		if active:
			link.draw_line(Vector2(width * 0.2, y), Vector2(width * 0.8, y), UI.SEAL, 3))


static func gear_art(parent: Control, item: Dictionary, slot: String, job: String, visual: String) -> void:
	const ForgeArt = preload("res://scripts/views/forge/weapon_forge_art.gd")
	if slot != "weapon":
		var icon := UI.icon_rect("armor" if slot == "armor" else "amber", 24, &"dark")
		icon.custom_minimum_size = Vector2(72, 72)
		parent.add_child(icon)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return
	var art := TextureRect.new()
	parent.add_child(art)
	art.custom_minimum_size = Vector2(144, 84)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var archetype := ForgeArt._classify(visual, job)
	var col := maxi(0, ForgeArt.ARCHETYPES.find(archetype))
	var tier := clampi(int(item.get("q", 0)) - 1, 0, 3)
	var frame := AtlasTexture.new()
	frame.atlas = ForgeArt.WEAPONS_ATLAS
	frame.region = Rect2(col * ForgeArt.CELL_W, tier * ForgeArt.CELL_H, ForgeArt.CELL_W, ForgeArt.CELL_H)
	art.texture = frame

static func clickable(card: Control, callback: Callable, hint := "") -> void:
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.accessibility_description = hint
	for child: Control in card.find_children("*", "Control", true, false):
		if not child is BaseButton:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and card.is_inside_tree():
			card.accept_event()
			callback.call())


static func style_slot(button: Button, symbol: String, active: bool) -> void:
	button.custom_minimum_size = Vector2(108, 88)
	var slots := {}
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := button.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_top = 13
		box.content_margin_bottom = 8
		slots[state] = box
	apply_style(button, slots)
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.disabled = active
	button.toggle_mode = active
	UI.Typography.apply(button, &"section", 16)
	tab_icon(button, symbol, 24, active)


static func gear_changes(parent: Control, values: Dictionary) -> void:
	var row := HFlowContainer.new()
	parent.add_child(row)
	row.name = "GearComparison"
	UI.set_spacing(row, 8, 5)
	row.accessibility_description = values.before + "\n" + values.after
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var caption := label(row, GameText.gear_workshop("compare"), &"caption", 14, UI.MUTED)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var before: Dictionary = values.stats.before
	var after: Dictionary = values.stats.after
	for stat: String in before:
		if before[stat] == after[stat]: continue
		var gain: bool = after[stat] > before[stat]
		var badge := paper(row, SAGE if gain else OCHRE, 8, 4)
		var text := CopyFormat.meta(GameText.five_class(STAT_LABELS[stat]), CopyFormat.arrow_step(str(before[stat]), str(after[stat])))
		var change := label(badge, text, &"section", 15, LEAF if gain else UI.SEAL)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		change.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if values.get("before_bonuses", "") != values.get("after_bonuses", ""):
		var old := str(values.before_bonuses)
		var next := str(values.after_bonuses)
		label(parent, CopyFormat.arrow_step("—" if old.is_empty() else old, "—" if next.is_empty() else next), &"caption", 14, LEAF, true)
	elif before == after:
		label(row, GameText.gear_workshop("same_stats"), &"caption", 14, UI.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE


static func empty_workshop(parent: Control) -> HBoxContainer:
	var stack := VBoxContainer.new()
	parent.add_child(stack)
	UI.set_spacing(stack, 0)
	var workshop := TextureRect.new()
	stack.add_child(workshop)
	workshop.custom_minimum_size.y = 240
	workshop.texture = FORGE_ART
	workshop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	workshop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	workshop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	workshop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner := paper(stack, CREAM, 18, 14)
	var line := HBoxContainer.new()
	banner.add_child(line)
	return line


static func _skill_gate(slot: String) -> String:
	match slot:
		"tech": return GameText.career_tree("open_tech")
		"passive": return GameText.career_tree("open_passive")
		"ult": return GameText.career_tree("open_ult")
	return GameText.career_tree("open_basic")
