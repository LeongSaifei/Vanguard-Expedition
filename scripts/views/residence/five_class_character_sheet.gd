extends RefCounted
## Builds the two-column character dossier from a read-only character profile.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Skills = preload("res://scripts/battle_core/skill_description.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const DOJO = preload("res://assets/residence/interior/room_floor1.png")
const CUSHION = preload("res://assets/residence/interior/zabuton_owned.png")
const PINE := Color("#37483e")
const SAGE := Color("#e0e9d9")
const OCHRE := Color("#efe2c6")
const AREA_LABELS := {"level":"nav.level", "skills":"nav.skills", "talents":"sheet.talents", "gear":"panel.setup.5", "squad":"nav.squad", "acquire":"nav.acquire"}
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
var picker_row := HBoxContainer.new()
var aptitude_block: VBoxContainer
var aptitude_header: HBoxContainer



static func label(parent: Control, value: String, role: StringName, size_px: int, ink: Color, wrap := false) -> Label:
	var node := Label.new()
	parent.add_child(node)
	UI.Typography.apply(node, role, size_px)
	UI.set_ink(node, ink)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	UI.set_copy(node, value)
	return node


static func paper(parent: Control, color: Color, pad_x: int, pad_y: int) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	UI.set_panel_style(panel, UI.make_box(color, Color.TRANSPARENT, 3, 0, pad_x, pad_y))
	return panel


static func choice(parent: Control, value: String, active: bool, callback: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.toggle_mode = true
	button.set_pressed_no_signal(active)
	UI.style_cedar_slip_button(button, 10, 5)
	UI.set_copy(button, value)
	button.pressed.connect(callback)
	return button


func build(parent: Control, id: String, profile: Dictionary, catalog: Dictionary, model: RefCounted, library: RefCounted, owned: bool, pin_portrait := false, member_tag := "") -> void:
	var split := HBoxContainer.new()
	parent.add_child(split)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(split, 22)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 352
	if pin_portrait: left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	UI.set_spacing(left, 0)
	split.add_child(left)
	var visual: String = model.class_visual(id)
	_portrait(left, library, visual)
	var identity := paper(left, PINE, 20, 17)
	var bio := VBoxContainer.new()
	identity.add_child(bio)
	UI.set_spacing(bio, 5)
	var origin := String(profile.get("template_id", profile.get("id", id)))
	if not catalog.heroes.has(origin): origin = id
	var job: String = library.group_title(visual)
	var duty: String = catalog.heroes[origin].duty
	label(bio, duty if job == model.class_label(id) else CopyFormat.meta(job, duty), &"section", 15, Color("#e7cea0"))
	label(bio, model.class_label(id), &"display", 32, UI.IVORY)
	label(bio, catalog.heroes[origin].intro, &"body", 15, UI.IVORY, true)
	var training := paper(left, UI.PAPER_WARM, 18, 11)
	var progress := VBoxContainer.new()
	training.add_child(progress)
	UI.set_spacing(progress, 3)
	var line := HBoxContainer.new()
	progress.add_child(line)
	var level := CopyFormat.level(profile.level)
	var head := label(line, level if owned else GameText.five_class("preview.recruited") % level, &"heading", 17, UI.INK)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if owned:
		if not member_tag.is_empty():
			label(line, member_tag, &"caption", 13, UI.MUTED).name = "MemberIndexTag"
		var bar := ProgressBar.new()
		progress.add_child(bar)
		bar.custom_minimum_size.y = 5
		bar.show_percentage = false


		var maxed: bool = int(profile.level) > catalog.xp.size()
		bar.max_value = 1 if maxed else int(catalog.xp[int(profile.level) - 1])
		bar.value = bar.max_value if maxed else mini(int(profile.xp), int(bar.max_value))
		label(progress, GameText.five_class("panel.member.1") if maxed else GameText.five_class("panel.member.2") % [profile.xp, int(bar.max_value)], &"caption", 13, UI.MUTED)
	split.add_child(right)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(right, 9)
	right.add_child(picker_row)
	UI.set_spacing(picker_row, 8)


func stats(profile: Dictionary, next: Dictionary) -> void:
	var line := HBoxContainer.new()
	right.add_child(line)
	var title := label(line, GameText.five_class("sheet.stats"), &"section", 16, UI.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not next.is_empty():
		var personal_cap := 20 * (1 + int(profile.get("breaks", 0)))
		var cap := mini(personal_cap, int(profile.get("level_cap", personal_cap)))
		var gated := int(profile.level) >= cap
		label(line, GameText.five_class("sheet.after_break" if gated else "sheet.next") % CopyFormat.level(next.level), &"caption", 14, UI.GREEN)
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
	UI.set_spacing(card, 5)
	var header := HBoxContainer.new()
	aptitude_header = header
	card.add_child(header)
	UI.set_spacing(header, 8)
	var heading := label(header, GameText.five_class("aptitude.title"), &"section", 16, UI.INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var q_wrap := HBoxContainer.new()
	header.add_child(q_wrap)
	UI.set_spacing(q_wrap, 5)
	label(q_wrap, GameText.five_class("aptitude.quality"), &"caption", 13, UI.MUTED)
	var q_badge := paper(q_wrap, TIER_BACKS[quality_value], 8, 2)
	q_badge.name = "QualityBadge"
	var q_lbl := label(q_badge, GameText.five_class(TIER_KEYS[quality_value]), &"caption", 13, TIER_INKS[quality_value])
	q_lbl.name = "QualityValue"
	var row := HBoxContainer.new()
	card.add_child(row)
	UI.set_spacing(row, 8)
	for key: String in APTITUDE_KEYS:
		var value: int = int(values[key])
		var tier := _aptitude_tier(value)
		var tile := paper(row, UI.PAPER_WARM, 12, 7)
		tile.name = "AptitudeTile_" + key
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lines := VBoxContainer.new()
		tile.add_child(lines)
		UI.set_spacing(lines, 2)
		var top := HBoxContainer.new()
		lines.add_child(top)
		UI.set_spacing(top, 6)
		var stat_lbl := label(top, GameText.five_class(APTITUDE_LABELS[key]), &"section", 14, UI.INK)
		stat_lbl.name = "AptitudeLabel_" + key
		stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var chip := paper(top, TIER_BACKS[tier], 6, 1)
		var tier_lbl := label(chip, GameText.five_class(TIER_KEYS[tier]), &"caption", 12, TIER_INKS[tier])
		tier_lbl.name = "AptitudeTier_" + key
		var bottom := HBoxContainer.new()
		lines.add_child(bottom)
		UI.set_spacing(bottom, 8)
		var val_lbl := label(bottom, GameText.five_class("aptitude.value") % [value, cap_value], &"heading", 18, UI.INK)
		val_lbl.name = "AptitudeValue_" + key
		val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bonus_lbl := label(bottom, GameText.five_class("aptitude.bonus") % (float(value) * 0.5), &"caption", 13, TIER_INKS[tier])
		bonus_lbl.name = "AptitudeBonus_" + key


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
	var title := label(stack, GameText.five_class(title_key), &"section", 16, UI.SEAL if is_promo else UI.INK)
	title.name = "AptitudePendingTitle"
	var hint_key := "aptitude.pending_promotion_hint" if is_promo else "aptitude.pending_hint"
	var hint := label(stack, GameText.five_class(hint_key), &"caption", 13, UI.MUTED, true)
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
	UI.set_spacing(btn_row, 8, 5)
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


func _portrait(parent: Control, library: RefCounted, visual: String) -> void:
	var stage := Control.new()
	parent.add_child(stage)
	stage.custom_minimum_size.y = 226
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	var backdrop := _image(stage, DOJO)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var cushion := _image(stage, CUSHION)
	_place(cushion, 0.79, Vector2(160, 40), 17)
	var texture := character_texture(library, visual)
	if texture != null:
		var portrait := _image(stage, texture)
		portrait.name = "CharacterPortrait"
		_place(portrait, 0.79, Vector2(168, 154), 0)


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
	for key: String in STAT_LABELS:
		var primary := key in ["hp", "atk"]
		var color := SAGE if key == "hp" else (OCHRE if key == "atk" else UI.PAPER_WARM)
		var tile := paper(major if primary else minor, color, 14, 11 if primary else 8)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lines := VBoxContainer.new()
		tile.add_child(lines)
		UI.set_spacing(lines, 0)
		var heading := HBoxContainer.new()
		lines.add_child(heading)
		UI.set_spacing(heading, 5)
		var icon_id: String = {"hp":"health", "atk":"weapon", "def":"armor", "interval":"speed", "range":"combat/range"}[key]
		heading.add_child(UI.icon_rect(icon_id, 18))
		label(heading, GameText.five_class(STAT_LABELS[key]), &"section", 14, UI.INK)
		var values := HBoxContainer.new()
		lines.add_child(values)
		var value := str(int(profile[key]))
		if key == "interval": value = GameText.five_class("sheet.seconds") % float(profile[key])
		if key == "range": value = GameText.five_class("sheet.tiles") % int(profile[key])
		label(values, value, &"heading", 31 if primary else 20, UI.INK).name = "Attr_" + key
		if not next.is_empty() and int(next[key]) > int(profile[key]):
			label(values, "+%d" % (int(next[key]) - int(profile[key])), &"action", 16, UI.GREEN).name = "Delta_" + key


func sections(current: String, owned: bool, callback: Callable) -> HBoxContainer:
	var tabs := HBoxContainer.new()
	picker_row.add_child(tabs)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(tabs, 5)
	var areas := ["level", "talents", "gear", "squad"] if owned else ["acquire", "skills"]
	for area: String in areas:
		var key: String = "nav.preview" if area == "skills" and not owned else AREA_LABELS[area]
		var button := choice(tabs, GameText.five_class(key), area == current, callback.bind(area))
		button.name = "Section_" + area
		if area == current:
			button.disabled = true
			button.add_theme_stylebox_override("disabled", button.get_theme_stylebox("normal"))
			button.add_theme_color_override("font_disabled_color", UI.SEAL)
		else:
			button.toggle_mode = false
	return tabs


func skills(hero: Dictionary, profile: Dictionary, selected: String, callback: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	UI.set_spacing(grid, grid.get_theme_constant("h_separation"), 5)
	right.add_child(grid)
	for key: String in SKILL_LABELS:
		var cue := _skill_gate(key) if key in ["passive", "ult"] else String(hero.skill_cues[key])
		var category := GameText.five_class(SKILL_LABELS[key])
		var active := key == selected
		var button := choice(grid, "", active, callback.bind(key))
		button.accessibility_name = CopyFormat.meta(category, cue)
		button.name = "Skill_" + key
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 48
		var line := HBoxContainer.new()
		button.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 14
		line.offset_right = -14
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.set_spacing(line, 10)
		label(line, category, &"caption", 13, Color("#ded5b8") if active else UI.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
		label(line, cue, &"section", 18, UI.IVORY if active else UI.INK).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var detail := paper(right, UI.PAPER_RAISED, 14, 10)
	var lines := VBoxContainer.new()
	detail.add_child(lines)
	UI.set_spacing(lines, 3)
	var state := _skill_gate(selected)
	if selected == "ult":
		state = CopyFormat.meta(state, GameText.five_class("skill.energy"))
	var title := GameText.five_class(SKILL_LABELS[selected]) if selected in ["passive", "ult"] else String(hero.skill_cues[selected])
	label(lines, CopyFormat.meta(title, state), &"section", 17, UI.SEAL).name = "SkillHeader"
	label(lines, Skills.describe(profile, selected), &"body", 16, UI.INK, true).name = "SkillDescription"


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


static func _skill_gate(slot: String) -> String:
	match slot:
		"tech": return GameText.career_tree("open_tech")
		"passive": return GameText.career_tree("open_passive")
		"ult": return GameText.career_tree("open_ult")
	return GameText.career_tree("open_basic")
