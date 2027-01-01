extends VBoxContainer
## Opening receipt ("全画幅围炉夜话 · 悬绳桧木收成牌").
## The model has already paid every reward; this view never pays.
## Floats a quiet travelogue & keeper whisper strip plus catenary hemp-rope hanging hinoki wood plaques
## directly over the hearth-lit dark-walnut veranda of the full-bleed living Edo campfire courtyard.

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CampVignette = preload("res://scripts/views/camp/halls/offline_camp_vignette.gd")
const ORDER := UI.Resources.ORDER
const MINERAL_HALO := UI.Resources.HALO_COLORS
const MINERAL_INK := UI.Resources.EMPHASIS_INK

@onready var duration: Label = $Summary/Duration
@onready var status: Label = $Summary/Status
@onready var rewards: GridContainer = $Rewards
@onready var gold: Label = rewards.get_node("Gold/Content/Amount")
@onready var wood: Label = rewards.get_node("Wood/Content/Amount")
@onready var note: Label = $Note

var vignette: Control
var entries: Array[Dictionary] = []
var cards := {}
var _hovered_card := ""
var _card_sway_vel := {}
var _card_sway_ang := {}
var _sway_time := 0.0
var _season := 0
var _weather_id := 0
var _snow_depth := 0.0
var _bountiful := false
var motion_enabled := true
var intro_playing := false
var _intro: Tween
var _receipt_key := ""
var _last_animated_key := ""
var _spouse_id := ""
var _bonus_tags: Array[String] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_theme_constant_override("separation", 6)

	# Create the full-bleed living courtyard diorama (ConfirmationDialog mounts it behind the entire frame)
	vignette = CampVignette.new()
	vignette.name = "CampVignette"
	vignette.custom_minimum_size = Vector2(0, 176)
	vignette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(vignette)
	move_child(vignette, 0)

	$Welcome.visible = false
	$Empty/Icon.visible = false
	$Empty.custom_minimum_size = Vector2(0, 74)
	$Empty.alignment = BoxContainer.ALIGNMENT_CENTER
	$Empty.draw.connect(_draw_empty_ema_banner)
	$Empty/Message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.Typography.apply($Empty/Message, &"heading")
	$Empty/Message.add_theme_color_override("font_color", Color("4a3826"))
	$Empty/Message.add_theme_font_size_override("font_size", 13)

	# Minimalist duration caption centered quietly above the hemp rope (no verbose whisper, no status badge!)
	var summary_row: HBoxContainer = $Summary
	summary_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(summary_row, 0)

	UI.Typography.apply(duration, &"heading")
	duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	duration.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duration.add_theme_font_size_override("font_size", 13)
	UI.set_ink(duration, Color("f5e9cf"))
	duration.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.01, 0.85))
	duration.add_theme_constant_override("shadow_offset_x", 0)
	duration.add_theme_constant_override("shadow_offset_y", 1)

	# Keep status node populated for test/accessibility contracts, hidden visually per minimalist design
	status.visible = false
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE

	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.Typography.apply(note, &"caption", 11)
	UI.set_ink(note, Color("ebd9b5"))
	note.add_theme_color_override("font_shadow_color", Color(0.06, 0.04, 0.02, 0.76))
	note.add_theme_constant_override("shadow_offset_x", 0)
	note.add_theme_constant_override("shadow_offset_y", 1)

	rewards.add_theme_constant_override("h_separation", 10)
	rewards.add_theme_constant_override("v_separation", 8)
	rewards.draw.connect(_draw_hemp_ropes)

	cards = {"gold": $Rewards/Gold, "wood": $Rewards/Wood}
	for key in cards:
		_style_card(cards[key], key)
	rewards.resized.connect(_arrange_cards)
	visibility_changed.connect(_sync_visibility)
	get_window().visibility_changed.connect(_sync_visibility)
	_sync_sway_process()


func _draw_empty_ema_banner() -> void:
	var box: Control = $Empty
	var s := box.size
	if s.x < 80.0 or s.y < 36.0:
		return
	var rope_y := 10.0
	_draw_single_hemp_rope(box, 0.0, s.x, rope_y, [s.x * 0.5])
	var pw := minf(240.0, s.x - 40.0)
	var ph := 48.0
	var px := floorf((s.x - pw) * 0.5)
	var py := 16.0
	_draw_hinoki_ema_shape(box, Rect2(px, py, pw, ph), Color("b89660"), false)


func _draw_hemp_ropes() -> void:
	if entries.is_empty() or not rewards.visible:
		return
	var s := rewards.size
	if s.x < 40.0:
		return
	# Group visible hanging plaques by row so each row gets its own sagging catenary twisted hemp rope!
	var row_groups: Array[Dictionary] = []
	for entry in entries:
		var key := str(entry.id)
		if not cards.has(key):
			continue
		var card: Control = cards[key]
		if not card.visible:
			continue
		var placed := false
		for g in row_groups:
			if absf(card.position.y - float(g.y)) < 14.0:
				(g.xs as Array).append(card.position.x + card.size.x * 0.5)
				placed = true
				break
		if not placed:
			row_groups.append({"y": card.position.y, "xs": [card.position.x + card.size.x * 0.5]})

	for g in row_groups:
		var rope_y := float(g.y) + 2.0
		_draw_single_hemp_rope(rewards, -8.0, s.x + 8.0, rope_y, g.xs)


func _draw_single_hemp_rope(canvas: Control, x0: float, x1: float, y_base: float, knot_xs: Array) -> void:
	var span := x1 - x0
	if span < 30.0:
		return
	var sag := 4.5
	var segs := 28
	var rope_hi := Color("cfb482")
	var rope_lo := Color("7d603d")
	var rope_sh := Color(0.05, 0.03, 0.02, 0.42)

	# Carved dark-walnut anchor pegs at both ends of the hemp rope
	for peg_x in [x0, x1 - 4.0]:
		canvas.draw_rect(Rect2(peg_x, y_base - 4.0, 5.0, 9.0), Color("3c2a1d"))
		canvas.draw_rect(Rect2(peg_x + 1.0, y_base - 3.0, 3.0, 2.0), Color("8f6e4a"))

	# Gentle catenary twisted hemp rope + subtle shadow onto the dark timber veranda below
	for k in segs:
		var u0 := float(k) / float(segs)
		var u1 := float(k + 1) / float(segs)
		var p0 := Vector2(x0 + span * u0, y_base + 4.0 * sag * u0 * (1.0 - u0))
		var p1 := Vector2(x0 + span * u1, y_base + 4.0 * sag * u1 * (1.0 - u1))
		canvas.draw_line(p0 + Vector2(0, 2.0), p1 + Vector2(0, 2.0), rope_sh, 2.0)
		canvas.draw_line(p0, p1, rope_lo if (k % 2) == 0 else rope_hi, 2.0)
		canvas.draw_line(p0 + Vector2(0, -0.5), p1 + Vector2(0, -0.5), rope_hi if (k % 2) == 0 else rope_lo, 1.0)

	# Tiny vermilion silk binding knot above each hanging plaque
	for kx_v in knot_xs:
		var kx := float(kx_v)
		var u := clampf((kx - x0) / span, 0.0, 1.0)
		var ky := y_base + 4.0 * sag * u * (1.0 - u)
		canvas.draw_rect(Rect2(kx - 2.5, ky - 2.0, 5.0, 4.0), Color("a83a2a"))
		canvas.draw_rect(Rect2(kx - 1.5, ky - 1.5, 3.0, 1.5), Color("df6d56"))


func set_camp_context(new_daylight: Vector3, new_season: int, new_level: int, new_snow := 0.0, new_weather := 0) -> void:
	_season = clampi(new_season, 0, 3)
	_weather_id = new_weather
	_snow_depth = clampf(new_snow, 0.0, 1.0)
	if is_instance_valid(vignette):
		vignette.set_camp_context(new_daylight, new_season, new_level, new_snow, new_weather)


func set_party_context(library: RefCounted, visuals: Array[String], journey_day := 1) -> void:
	if is_instance_valid(vignette) and vignette.has_method("set_party_context"):
		vignette.set_party_context(library, visuals, journey_day)


func set_reunion_context(new_spouse_id: String, tags: Array) -> void:
	_spouse_id = new_spouse_id
	_bonus_tags.clear()
	for t in tags:
		var s := str(t).strip_edges()
		if not s.is_empty():
			_bonus_tags.append(s)
	if is_instance_valid(vignette) and vignette.has_method("set_spouse_context"):
		vignette.set_spouse_context(_spouse_id)


func spouse_id() -> String:
	return _spouse_id


func bonus_tags() -> Array[String]:
	return _bonus_tags.duplicate()


func scene_crown_height() -> float:
	var note_pad := 16.0 if (note != null and note.visible) else 0.0
	if entries.is_empty():
		return 196.0 - note_pad
	if entries.size() <= 2:
		return 202.0 - note_pad
	return 160.0 - note_pad


func preferred_canvas_size() -> Vector2i:
	var extra_h := (24 + 18 * note.text.count("\n")) if (note != null and note.visible) else 0
	if entries.is_empty():
		return Vector2i(536, 404 + extra_h)
	if entries.size() <= 2:
		return Vector2i(536, 416 + extra_h)
	if entries.size() <= 4:
		return Vector2i(556, 466 + extra_h)
	return Vector2i(584, 482 + extra_h)


func present(reward: Dictionary) -> void:
	finish_animation()
	var seconds := maxi(0, int(reward.get("seconds", 0)))
	entries.clear()
	if seconds >= 5:
		entries = _read_entries(reward)
	_receipt_key = JSON.stringify([seconds, entries])
	var hours := seconds / 3600
	var minutes := (seconds % 3600) / 60
	UI.set_copy(duration, GameText.camp_ui("offline_receipt.present.duration_text") % [hours, minutes] if hours > 0 else (GameText.camp_ui("offline_receipt.present.duration_text_2") % [minutes, seconds % 60] if seconds >= 5 else GameText.camp_ui("offline_receipt.present")))
	var details := _details(reward)
	var has_rewards := not entries.is_empty() or not details.is_empty()
	var has_rare := false
	for e in entries:
		if str(e.id) == "metals":
			has_rare = true
			break
	_bountiful = has_rewards and (seconds >= 4 * 3600 or has_rare)

	# Keep status metadata updated for contracts/tests while hidden visually
	UI.set_copy(status, GameText.camp_ui("offline_receipt.present.status_text") if has_rewards else GameText.camp_ui("offline_receipt.present.status_text_2"))
	status.visible = false

	# Restrained single-line footer: active camp bonuses (spouse / keepsakes / festival / decree) and/or 8h cap notice.
	var cap_sec := int(reward.get("cap_seconds", GameCatalogView.offline_cap_seconds()))
	var capped := has_rewards and seconds >= cap_sec
	var footer_parts: Array[String] = []
	if has_rewards and not _bonus_tags.is_empty():
		footer_parts.append_array(_bonus_tags)
	if capped:
		footer_parts.append(GameText.camp_ui("offline_receipt.present.note_text") % CopyFormat.duration_words(cap_sec))
	if not footer_parts.is_empty(): details.append(CopyFormat.join_meta(footer_parts))
	UI.set_copy(note, "\n".join(details))
	note.visible = not details.is_empty()
	UI.set_copy($Empty/Message, GameText.camp_ui("offline_receipt.present.message_text"))

	if is_instance_valid(vignette):
		vignette.custom_minimum_size.y = scene_crown_height()
		if vignette.has_method("set_loot_state"):
			vignette.set_loot_state(has_rewards, has_rare, entries.size(), _bountiful)

	rewards.visible = has_rewards
	$Empty.visible = not has_rewards
	rewards.columns = 1 if entries.size() == 1 else 2 if entries.size() <= 4 else 3 if entries.size() <= 6 else 4
	for card in cards.values():
		card.hide()
		card.rotation = 0.0
	UI.set_copy(gold, "+0")
	UI.set_copy(wood, "+0")
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var key := str(entry.id)
		if not cards.has(key):
			cards[key] = _create_card(entry)
			rewards.add_child(cards[key])
		var card: PanelContainer = cards[key]
		rewards.move_child(card, index)
		card.show()
		UI.set_copy(card.get_node("Content/Caption/Name"), str(entry.name))
		var amt_lbl: Label = card.get_node("Content/Amount")
		UI.set_copy(amt_lbl, _entry_text(entry))
		UI.Typography.apply(amt_lbl, &"heading" if entries.size() > 6 else &"display")
		if entries.size() > 6:
			amt_lbl.add_theme_font_size_override("font_size", 15)
		else:
			amt_lbl.add_theme_font_size_override("font_size", 17)
		UI.set_ink(amt_lbl, MINERAL_INK.get(key, UI.INK))
	if not has_rewards:
		_last_animated_key = ""
	_arrange_cards.call_deferred()
	rewards.queue_redraw()
	$Summary.queue_redraw()
	$Empty.queue_redraw()


func _amounts(bundle: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in bundle:
		var title := str(ResourceText.NAMES[key]) if ResourceText.NAMES.has(key) else GameText.stage_drop(key)
		parts.append(GameText.five_class("drop.stock") % [title, bundle[key]])
	return CopyFormat.join_meta(parts)


func _details(reward: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var spent := int(reward.get("auto_spent", 0))
	if spent > 0:
		lines.append(GameText.battle_ui("idle.books_net") % [reward.handbooks, spent, reward.books_left])
		var trained := PackedStringArray()
		for row: Array in reward.get("trained", []):
			trained.append("%s %d → %d" % row)
			if trained.size() == 2:
				lines.append("　".join(trained))
				trained.clear()
		if not trained.is_empty(): lines.append("　".join(trained))
	elif int(reward.get("handbooks", 0)) > 0:
		lines.append(GameText.battle_ui("idle.progress") % reward.handbooks)
	var drops: Dictionary = reward.get("drops", {})
	if drops.is_empty(): return lines
	if not drops.get("ok", false):
		lines.append(GameText.battle_ui("idle.failed"))
		return lines
	var receipt: Dictionary = drops.plan.receipt
	lines.append(GameText.battle_ui("idle.items") % [receipt.stored, receipt.held, receipt.salvaged, receipt.paused])
	if not drops.materials.is_empty(): lines.append(GameText.battle_ui("idle.special") % _amounts(drops.materials))
	if receipt.has("fulfilled"):
		var key := "cert.order_" + str(receipt.fulfilled)
		lines.append(GameText.five_class("cert.order_done") % GameText.five_class(key))
	if not receipt.auto_gain.is_empty(): lines.append(GameText.battle_ui("idle.auto") % _amounts(receipt.auto_gain))
	return lines


func _read_entries(reward: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var amounts := {"gold": maxi(0, int(reward.get("gold", 0))), "wood": maxi(0, int(reward.get("wood", 0))), "metals": maxi(0, int(reward.get("metals", 0)))}
	var other: Array[Dictionary] = []
	for value in reward.get("materials", []):
		var raw := str(value).strip_edges()
		if raw.is_empty():
			continue
		var text := raw.replace("＋", "+")
		var split := text.rfind("+")
		var amount_text := text.substr(split + 1).strip_edges().replace(",", "") if split >= 0 else ""
		if split >= 0 and amount_text.is_valid_int():
			var amount := maxi(0, int(amount_text))
			var name := text.substr(0, split).strip_edges()
			var known: Variant = ResourceText.NAMES.find_key(name)
			if known != null:
				amounts[known] = int(amounts.get(known, 0)) + amount
			elif amount > 0:
				other.append({"id": "extra_%d" % other.size(), "name": name, "amount": amount, "icon": "reward"})
		else:
			other.append({"id": "extra_%d" % other.size(), "name": GameText.camp_ui("offline_receipt.read_entries.name"), "amount": 0, "icon": "reward", "raw": raw})
	for key in ORDER:
		if int(amounts.get(key, 0)) > 0:
			result.append({"id": key, "name": ResourceText.NAMES[key], "amount": int(amounts[key]), "icon": UI.resource_symbol(key)})
	result.append_array(other)
	return result


func _create_card(entry: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var key := str(entry.id)
	card.name = key.capitalize()
	card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.name = "Content"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(content, 0)
	card.add_child(content)
	var caption := VBoxContainer.new()
	caption.name = "Caption"
	caption.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(caption, 0)
	content.add_child(caption)
	var icon := UI.icon_rect(str(entry.icon), 24)
	icon.name = "Icon"
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	caption.add_child(icon)
	var title := Label.new()
	title.name = "Name"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = "CaptionLabel"
	caption.add_child(title)
	var amount := Label.new()
	amount.name = "Amount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if entry.has("raw"):
		amount.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		amount.add_theme_constant_override("line_spacing", 4)
	content.add_child(amount)
	_style_card(card, key)
	return card


func _style_card(card: PanelContainer, key: String) -> void:
	card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card.set_meta("resource_key", key)
	# Clean iconic hanging plaque: eyelet -> 24px pixel icon -> crisp amount (no redundant resource name text, not focus-selectable!)
	var open_tray := StyleBoxEmpty.new()
	open_tray.content_margin_left = 6.0
	open_tray.content_margin_right = 6.0
	open_tray.content_margin_top = 18.0
	open_tray.content_margin_bottom = 7.0
	UI.set_panel_style(card, open_tray)
	var content_node := card.get_node_or_null("Content") as VBoxContainer
	if content_node != null:
		UI.set_spacing(content_node, 3)
	var cap_node := card.get_node_or_null("Content/Caption") as VBoxContainer
	if cap_node != null:
		UI.set_spacing(cap_node, 0)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	card.mouse_entered.connect(func():
		_hovered_card = key
		if motion_enabled:
			_card_sway_vel[key] = float(_card_sway_vel.get(key, 0.0)) + (0.14 if (key.hash() % 2 == 0) else -0.14)
		card.queue_redraw())
	card.mouse_exited.connect(func():
		if _hovered_card == key:
			_hovered_card = ""
		card.queue_redraw())
	card.draw.connect(_draw_hinoki_plaque.bind(card, key))
	var icon_rect: TextureRect = card.get_node("Content/Caption/Icon")
	icon_rect.custom_minimum_size = Vector2(24, 24)
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var name_lbl: Label = card.get_node("Content/Caption/Name")
	var amt_lbl: Label = card.get_node("Content/Amount")
	name_lbl.visible = false
	amt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.set_ink(amt_lbl, MINERAL_INK.get(key, UI.INK))


func _draw_hinoki_ema_shape(canvas: Control, r: Rect2, halo_col: Color, hovered: bool) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	var w := x1 - x0
	var _h := y1 - y0
	var cx := floorf((x0 + x1) * 0.5)
	var peak_drop := 5.0

	# Soft cast drop shadow onto the dark hearth-lit timber veranda behind the hanging wood plaque
	var sh_pts := PackedVector2Array([
		Vector2(cx, y0 + 2.5),
		Vector2(x1 + 1.5, y0 + peak_drop + 2.5),
		Vector2(x1 + 1.5, y1 + 3.5),
		Vector2(x0 - 1.5, y1 + 3.5),
		Vector2(x0 - 1.5, y0 + peak_drop + 2.5),
	])
	canvas.draw_colored_polygon(sh_pts, Color(0.04, 0.02, 0.01, 0.44 if hovered else 0.36))

	# Hanging vermilion silk cord connecting cleanly from the catenary hemp rope into the brass eyelet
	canvas.draw_line(Vector2(cx, y0 - 5.0), Vector2(cx, y0 + 5.5), Color("a83a2a"), 2.0)

	# Carved pentagonal Hinoki cedar wood Ema silhouette (zero wireframe outline!)
	var wood_top := Color("fbf0d6") if hovered else Color("f4e6c6")
	var wood_bot := Color("e6cea0") if hovered else Color("dac090")
	var pts := PackedVector2Array([
		Vector2(cx, y0),
		Vector2(x1, y0 + peak_drop),
		Vector2(x1, y1),
		Vector2(x0, y1),
		Vector2(x0, y0 + peak_drop),
	])
	canvas.draw_colored_polygon(pts, wood_top)

	# Smooth 8-band sanded cedar wood vertical gradient (no harsh two-tone horizontal seam!)
	var grad_top := y0 + peak_drop
	var grad_h := maxf(4.0, y1 - grad_top)
	var grad_steps := 8
	for s_idx in grad_steps:
		var frac := float(s_idx + 1) / float(grad_steps)
		var band_y := grad_top + grad_h * (float(s_idx) / float(grad_steps))
		var band_h := ceilf(grad_h / float(grad_steps)) + 0.5
		var col := wood_top.lerp(wood_bot, frac * frac * 0.92)
		canvas.draw_rect(Rect2(x0, band_y, w, minf(band_h, y1 - band_y)), col)

	# Delicate natural horizontal hinoki cedar grain striations & subtle chamfered side warmth
	for g_idx in 5:
		var gy := floorf(grad_top + 5.0 + float(g_idx) * ((grad_h - 10.0) / 4.2))
		var inset_g := 4.0 + float((g_idx * 7) % 5)
		canvas.draw_rect(Rect2(x0 + inset_g, gy, maxf(6.0, w - inset_g * 2.0), 1.0), Color(0.56, 0.40, 0.21, 0.075))
	canvas.draw_rect(Rect2(x0, grad_top, 2.0, grad_h), Color(1.0, 0.96, 0.86, 0.24))
	canvas.draw_rect(Rect2(x1 - 2.0, grad_top, 2.0, grad_h), Color(0.46, 0.32, 0.17, 0.14))

	# Bottom beveled cedar thickness shadow & sunlit roof eave highlight
	canvas.draw_rect(Rect2(x0, y1 - 2.0, w, 2.0), Color(0.42, 0.29, 0.16, 0.36))
	canvas.draw_line(Vector2(x0 + 1.0, y0 + peak_drop), Vector2(cx, y0 + 0.5), Color(1.0, 0.98, 0.90, 0.88), 1.2)
	canvas.draw_line(Vector2(cx, y0 + 0.5), Vector2(x1 - 1.0, y0 + peak_drop), Color(1.0, 0.98, 0.90, 0.66), 1.2)

	# Tiny recessed brass hanging eyelet hole perched cleanly in the wooden gable peak (clear of icon!)
	canvas.draw_circle(Vector2(cx, y0 + 5.2), 2.1, Color("46311f"))
	canvas.draw_arc(Vector2(cx, y0 + 5.2), 2.3, 0.0, TAU, 12, Color("c99f52"), 1.0)

	# Subtle mineral pigment flourish bar at the lower center edge
	var fw := minf(w * 0.34, 30.0)
	canvas.draw_rect(Rect2(cx - fw * 0.5, y1 - 4.0, fw, 1.5), Color(halo_col.r, halo_col.g, halo_col.b, 0.55 if hovered else 0.34))


func _draw_hinoki_plaque(card: PanelContainer, key: String) -> void:
	var s := card.size
	if s.x < 30.0 or s.y < 36.0:
		return
	var hovered := _hovered_card == key
	var halo_col: Color = MINERAL_HALO.get(key, Color("b89660"))
	# Authentic Japanese Ema proportions: never stretch into an over-wide billboard in 1-2 column layouts!
	var ema_w := minf(s.x - 6.0, 152.0)
	var pad_x := floorf((s.x - ema_w) * 0.5)
	var top_y := 5.0
	var r := Rect2(pad_x, top_y, ema_w, s.y - top_y - 2.0)
	_draw_hinoki_ema_shape(card, r, halo_col, hovered)

	# Mineral watercolor wash behind the 24px pixel artifact icon (centered cleanly below the gable eyelet)
	var cx := floorf(s.x * 0.5)
	var icon_cy := 30.0
	var r_outer := 15.5 if hovered else 14.0
	card.draw_circle(Vector2(cx, icon_cy), r_outer, Color(halo_col.r, halo_col.g, halo_col.b, 0.20 if hovered else 0.14))
	card.draw_circle(Vector2(cx, icon_cy), 10.0, Color(halo_col.r, halo_col.g, halo_col.b, 0.12))

	if key == "metals":
		card.draw_rect(Rect2(cx + 13.0, icon_cy - 10.0, 2.0, 2.0), Color(0.24, 0.64, 0.64, 0.82))
		card.draw_rect(Rect2(cx - 15.0, icon_cy - 8.0, 2.0, 2.0), Color(0.24, 0.64, 0.64, 0.56))
	elif key == "gold":
		card.draw_rect(Rect2(cx + 13.0, icon_cy - 10.0, 2.0, 2.0), Color(0.84, 0.60, 0.18, 0.74))


func _arrange_cards() -> void:
	var available := minf(size.x, maxf(0.0, get_window().get_visible_rect().size.x - 64.0))
	var h_sep := 10.0
	var width := maxf(0.0, available - h_sep * float(rewards.columns - 1)) / float(rewards.columns)
	for entry in entries:
		var card: PanelContainer = cards[str(entry.id)]
		card.custom_minimum_size.x = floorf(width)
		card.pivot_offset = Vector2(floorf(width) * 0.5, 6.0)
	rewards.queue_redraw()


func _process(delta: float) -> void:
	if not motion_enabled or entries.is_empty():
		return
	var dt := minf(delta, 0.05)
	_sway_time += dt
	for idx in entries.size():
		var key := str(entries[idx].id)
		if not cards.has(key):
			continue
		var card: PanelContainer = cards[key]
		if not card.visible:
			continue
		card.pivot_offset = Vector2(card.size.x * 0.5, 6.0)
		var wind := sin(_sway_time * 1.65 + float(idx) * 1.15) * 0.020
		var ang := float(_card_sway_ang.get(key, 0.0))
		var vel := float(_card_sway_vel.get(key, 0.0))
		var accel := -24.0 * (ang - wind) - 5.2 * vel
		vel += accel * dt
		ang = clampf(ang + vel * dt, -0.065, 0.065)
		_card_sway_ang[key] = ang
		_card_sway_vel[key] = vel
		card.rotation = ang


func _sync_sway_process() -> void:
	var active := motion_enabled and is_visible_in_tree() and get_window().visible
	set_process(active)
	if not active:
		for card in cards.values():
			if is_instance_valid(card):
				card.rotation = 0.0


func play_intro() -> void:
	if entries.is_empty() or _receipt_key == _last_animated_key:
		return
	_last_animated_key = _receipt_key
	if not motion_enabled or not is_visible_in_tree() or not get_window().visible:
		return
	finish_animation()
	intro_playing = true
	_intro = TweenSlots.restart_tween(self, &"intro").set_parallel(true)
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var key := str(entry.id)
		var card: PanelContainer = cards[key]
		card.self_modulate = Color(1, 1, 1, 0)
		_card_sway_vel[key] = 0.16 if (index % 2 == 0) else -0.16
		if not entry.has("raw"):
			UI.set_copy(card.get_node("Content/Amount"), "+0")
		_intro.tween_property(card, "self_modulate", Color.WHITE, 0.24).set_delay(index * 0.045)
		if not entry.has("raw"):
			_intro.tween_method(_count_amount.bind(entry), 0.0, 1.0, 0.64).set_delay(0.08 + index * 0.04).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_intro.tween_callback(_play_icon.bind(card.get_node("Content/Caption/Icon"))).set_delay(0.05 + index * 0.045)
	_intro.finished.connect(_intro_finished)


func _play_icon(icon: TextureRect) -> void:
	if motion_enabled and icon.has_meta("ui_icon_player"):
		icon.get_meta("ui_icon_player").play()


func _count_amount(progress: float, entry: Dictionary) -> void:
	var total := int(entry.amount)
	var amount := total if progress >= 1.0 else mini(total, maxi(0, roundi(float(total) * progress)))
	UI.set_copy(cards[str(entry.id)].get_node("Content/Amount"), "+" + _display_amount(amount))


func _intro_finished() -> void:
	_intro = null
	finish_animation()


func finish_animation() -> void:
	if _intro != null:
		_intro.kill()
		_intro = null
	intro_playing = false
	for entry in entries:
		if not cards.has(str(entry.id)):
			continue
		var card: PanelContainer = cards[str(entry.id)]
		card.self_modulate = Color.WHITE
		UI.set_copy(card.get_node("Content/Amount"), _entry_text(entry))


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if is_instance_valid(vignette):
		vignette.set_motion_enabled(enabled)
	_sync_sway_process()
	if not enabled:
		finish_animation()


func _sync_visibility() -> void:
	_sync_sway_process()
	if not is_visible_in_tree() or not get_window().visible:
		finish_animation()


func _entry_text(entry: Dictionary) -> String:
	return str(entry.raw) if entry.has("raw") else "+" + _display_amount(int(entry.amount))


func _display_amount(value: int) -> String:
	return ResourceText.compact_amount(value) if value >= 1000000 else _number(value)


func _number(value: int) -> String:
	return CopyFormat.amount_exact(maxi(0, value))


func finish_session_reset(_snapshot: Dictionary) -> void:
	present({})
