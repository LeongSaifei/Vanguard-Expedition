@tool
extends Button
## Only interaction changes here. All art, captions and positions live in the scene.
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const TextureMotion = preload("res://scripts/views/camp/atmosphere/camp_texture_motion.gd")
const BUILDING_SHADER = preload("res://assets/camp/shaders/camp_building.gdshader")
var building_materials: Array[ShaderMaterial] = []
var motion_enabled := true
var hover_tween: Tween
var press_tween: Tween
var hover_amount := 0.0:
	set(value):
		hover_amount = value
		_sync_shader_highlight()
		_apply_plaque_lighting()
		queue_redraw()
var press_amount := 0.0:
	set(value):
		press_amount = value
		for surface in building_materials:
			surface.set_shader_parameter("press_amount", value)
		queue_redraw()
var window_active := false:
	set(value):
		if window_active == value:
			return
		window_active = value
		_sync_shader_highlight()
		_update_highlight()
		queue_redraw()
var hover_only_plaque := false:
	set(value):
		hover_only_plaque = value
		_apply_plaque_lighting()
var attention_active := false
var attention_color := Color("e66248")
var locked_preview := ""
var unlock_stage := 0
var hover_whisper := ""
var env_darkness := 0.0
var env_twilight := 0.0
var env_overcast := 0.0
var env_window_lit := 0.0
var env_plaque_lamp := 0.0
var env_hearth_lit := 1.0
var plaque_node: Panel
var plaque_glow_layer: Control
var whisper_layer: Control
var normal_style: StyleBox
var plaque_base_top := -19.0
var plaque_base_bottom := -1.0
const HIGHLIGHT = preload("res://assets/camp/styles/camp_plaque_highlight.tres")
var caption: String:
	get:
		var label: Label = Bindings.collect(self, "facility_ref").get("caption")
		return label.text if label != null else ""
	set(value):
		var label: Label = Bindings.collect(self, "facility_ref").get("caption")
		if label != null:
			UI.set_copy(label, value)
			_fit_plaque_width()
var plaque_icon: Texture2D:
	get:
		var icon_node: TextureRect = Bindings.collect(self, "facility_ref").get("icon")
		return icon_node.texture if icon_node != null else null
	set(value):
		var icon_node: TextureRect = Bindings.collect(self, "facility_ref").get("icon")
		if icon_node != null:
			icon_node.texture = value

func _ready() -> void:
	var icon_node: TextureRect=Bindings.collect(self,"facility_ref").get("icon")
	if icon_node!=null:icon_node.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	for art in art_nodes():
		var surface := ShaderMaterial.new()
		surface.shader = BUILDING_SHADER
		surface.set_shader_parameter("preserve_base_color",art.get_meta("preserve_base_color",false))
		surface.set_shader_parameter("roof_tile", art.get_meta("roof_tile", -1))
		art.material = surface
		building_materials.append(surface)
	button_down.connect(_press_flash)
	plaque_node = Bindings.collect(self, "facility_ref").get("plaque")
	if plaque_node != null:
		normal_style = plaque_node.get_theme_stylebox("panel")
		# Slimmer 16px roadside wooden slip leaves walking villagers unobstructed.
		plaque_node.offset_top = -17.0
		plaque_node.offset_bottom = -1.0
		plaque_base_top = plaque_node.offset_top
		plaque_base_bottom = plaque_node.offset_bottom
		plaque_glow_layer = Control.new()
		plaque_glow_layer.name = "NightInnerGlow"
		plaque_glow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plaque_glow_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		plaque_glow_layer.draw.connect(_draw_plaque_inner_glow)
		plaque_node.add_child(plaque_glow_layer)
		plaque_node.move_child(plaque_glow_layer, 0)
		_fit_plaque_width()
	whisper_layer = Control.new()
	whisper_layer.name = "HoverWhisperLayer"
	whisper_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	whisper_layer.z_index = 2
	whisper_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	whisper_layer.draw.connect(_draw_hover_whisper)
	add_child(whisper_layer)
	for event in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		event.connect(_update_highlight)
	toggled.connect(func(_pressed): _update_highlight())
	_update_highlight()

func set_attention(active: bool, col := Color("e66248")) -> void:
	if attention_active == active and attention_color.is_equal_approx(col):
		return
	attention_active = active
	attention_color = col
	if is_instance_valid(plaque_glow_layer):
		plaque_glow_layer.queue_redraw()


func set_unlock_stage(stage: int) -> void:
	if unlock_stage == stage: return
	unlock_stage = stage
	for surface in building_materials:
		surface.set_shader_parameter("facility_locked", stage > 0)
	whisper_layer.queue_redraw()
	_update_highlight()


func set_hover_whisper(text: String) -> void:
	var cleaned := text.strip_edges()
	if hover_whisper == cleaned:
		return
	hover_whisper = cleaned
	if is_instance_valid(whisper_layer):
		whisper_layer.queue_redraw()

func _fit_plaque_width() -> void:
	if plaque_node == null:
		return
	var label: Label = Bindings.collect(self, "facility_ref").get("caption")
	if label == null:
		return
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var tw := ceilf(UI.Typography.text_width(font, label.text, font_size))
	# Snug content-hugging wooden slip: icon(14) + sep(4) + text + 10px side margins (60..84px).
	var half_w := roundf(clampf((14.0 + 4.0 + tw + 20.0) * 0.5, 30.0, 44.0))
	plaque_node.offset_left = -half_w
	plaque_node.offset_right = half_w

func _sync_shader_highlight() -> void:
	var lit := maxf(hover_amount, 0.58 if window_active else 0.0)
	for surface in building_materials:
		surface.set_shader_parameter("hover_amount", lit)

func set_environment_light(daylight: Vector3, overcast := 0.0, window_lit := -1.0, plaque_lamp := -1.0, hearth_lit := -1.0) -> void:
	env_darkness = clampf(daylight.x, 0.0, 1.0)
	env_twilight = clampf(daylight.y, 0.0, 1.0)
	env_overcast = clampf(overcast, 0.0, 1.0)
	if window_lit >= 0.0:
		env_window_lit = clampf(window_lit, 0.0, 1.0)
	else:
		env_window_lit = smoothstep(0.34, 0.83, env_darkness)
	if plaque_lamp >= 0.0:
		env_plaque_lamp = clampf(plaque_lamp, 0.0, 1.0)
	else:
		env_plaque_lamp = smoothstep(0.34, 0.83, env_darkness)
	if hearth_lit >= 0.0:
		env_hearth_lit = clampf(hearth_lit, 0.0, 1.0)
	for surface in building_materials:
		surface.set_shader_parameter("window_lit", env_window_lit)
		surface.set_shader_parameter("plaque_lit", env_plaque_lamp)
		surface.set_shader_parameter("hearth_lit", env_hearth_lit)
	_apply_plaque_lighting()
	queue_redraw()

func _apply_plaque_lighting() -> void:
	if plaque_node == null:
		return
	var focus_blend := clampf(maxf(hover_amount, 1.0 if window_active else 0.0), 0.0, 1.0)
	if hover_only_plaque:
		plaque_node.visible = focus_blend > 0.04
		if not plaque_node.visible:
			return
	else:
		plaque_node.visible = true
	var hover_lift := roundf(-1.5 * focus_blend) if not disabled else 0.0
	plaque_node.offset_top = plaque_base_top + hover_lift
	plaque_node.offset_bottom = plaque_base_bottom + hover_lift
	# Readable roadside wooden slip at rest (clearer daytime legibility over sand road); blooms cleanly on hover.
	var rest := Color(0.96, 0.94, 0.90, 0.82)
	rest = rest.lerp(Color(0.95, 0.89, 0.80, 0.84), env_twilight * 0.45)
	rest = rest.lerp(Color(0.90, 0.90, 0.88, 0.82), env_overcast * 0.35)
	var night_warm := Color(0.84, 0.76, 0.64, 0.82)
	var night_dim := Color(0.68, 0.66, 0.64, 0.72)
	var night_col := night_dim.lerp(night_warm, clampf(env_plaque_lamp, 0.0, 1.0))
	rest = rest.lerp(night_col, env_darkness)
	if disabled:
		rest = rest * Color(0.90, 0.88, 0.85, 0.60)
	var target_mod := rest.lerp(Color.WHITE, focus_blend)
	if hover_only_plaque:
		target_mod.a = focus_blend * 0.96
	plaque_node.modulate = target_mod
	if is_instance_valid(plaque_glow_layer):
		plaque_glow_layer.queue_redraw()
	if is_instance_valid(whisper_layer):
		whisper_layer.queue_redraw()

func _draw_hover_whisper() -> void:
	if not is_instance_valid(whisper_layer) or plaque_node == null:
		return
	var caption := GameText.interface("beginner_guide.lock_badge") % unlock_stage if unlock_stage > 0 else hover_whisper
	if unlock_stage > 0 and hover_amount > 0.1 and not locked_preview.is_empty(): caption = locked_preview
	if disabled or (unlock_stage == 0 and hover_amount <= 0.08) or caption.is_empty():
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var fade := 1.0 if unlock_stage > 0 else clampf((hover_amount - 0.08) / 0.72, 0.0, 1.0)
	var font_sz := 11
	var tw := ceilf(UI.Typography.text_width(font, caption, font_sz))
	var bw := tw + 14.0
	var bh := 17.0
	var pr := plaque_node.get_rect()
	var bx := clampf(roundf(pr.get_center().x - bw * 0.5), 2.0, maxf(2.0, size.x - bw - 2.0))
	var by := maxf(4.0, roundf(pr.position.y - bh - 4.0 - fade * 1.5))
	whisper_layer.draw_rect(Rect2(bx + 1.0, by + 1.5, bw, bh), Color(0.05, 0.04, 0.03, 0.24 * fade))
	whisper_layer.draw_rect(Rect2(bx, by, bw, bh), Color(0.10, 0.085, 0.07, 0.82 * fade))
	whisper_layer.draw_rect(Rect2(bx + 1.0, by, bw - 2.0, 1.0), Color(0.97, 0.93, 0.84, 0.20 * fade))
	whisper_layer.draw_rect(Rect2(bx, by + 2.0, 2.0, bh - 4.0), Color(0.86, 0.67, 0.36, 0.85 * fade))
	var ascent := font.get_ascent(font_sz)
	var text_y := by + roundf((bh - font.get_height(font_sz)) * 0.5 + ascent)
	UI.Typography.draw_text(whisper_layer, font, Vector2(bx + 7.5, text_y), caption, font_sz, Color(UI.SKY_INK.r, UI.SKY_INK.g, UI.SKY_INK.b, fade))

func _draw_plaque_inner_glow() -> void:
	if not is_instance_valid(plaque_glow_layer):
		return
	var sz := plaque_glow_layer.size
	if sz.x < 8.0 or sz.y < 6.0:
		return
	var focus_blend := clampf(maxf(hover_amount, 1.0 if window_active else 0.0), 0.0, 1.0)
	var day_vis := 1.0 - env_darkness * 0.65
	plaque_glow_layer.draw_rect(Rect2(2.0, 1.0, sz.x - 4.0, 1.0), Color(1.0, 0.98, 0.92, (0.30 + focus_blend * 0.32) * day_vis))
	plaque_glow_layer.draw_rect(Rect2(2.0, sz.y - 2.0, sz.x - 4.0, 1.5), Color(0.22, 0.15, 0.09, 0.24))
	# Crisp vermilion bookmark accent along left edge when corresponding window is open or hovered.
	if window_active:
		plaque_glow_layer.draw_rect(Rect2(1.0, 3.0, 2.5, sz.y - 6.0), Color("9e4232"))
	elif hover_amount > 0.15:
		plaque_glow_layer.draw_rect(Rect2(1.0, 4.0, 2.0, sz.y - 8.0), Color(0.62, 0.26, 0.20, hover_amount * 0.65))
	# Restrained 2px corner attention pip (e.g. upgrade ready / neighbor wish / claimable achievement)
	if attention_active and not window_active:
		var pip := Vector2(sz.x - 4.5, 4.5)
		plaque_glow_layer.draw_circle(pip, 3.2, Color(attention_color.r, attention_color.g, attention_color.b, 0.28))
		plaque_glow_layer.draw_circle(pip, 1.9, attention_color)
	var glow := env_plaque_lamp * smoothstep(0.24, 0.75, env_darkness)
	if glow <= 0.01:
		return
	# Soft downward overhead-lamp gradient at night (bright top bevel, gentle warm center, zero neon block).
	plaque_glow_layer.draw_rect(Rect2(3.0, 1.0, sz.x - 6.0, 1.5), Color(1.0, 0.90, 0.62, glow * 0.34))
	plaque_glow_layer.draw_rect(Rect2(3.0, 2.5, sz.x - 6.0, (sz.y - 4.5) * 0.55), Color(1.0, 0.82, 0.44, glow * 0.14))
	plaque_glow_layer.draw_rect(Rect2(6.0, 2.5, sz.x - 12.0, sz.y - 5.5), Color(1.0, 0.88, 0.56, glow * 0.09))

func _update_highlight() -> void:
	var plaque: Panel = plaque_node if plaque_node != null else Bindings.collect(self, "facility_ref").get("plaque")
	var active := not disabled and (is_hovered() or has_focus() or button_pressed or window_active)
	if plaque != null:
		UI.set_panel_style(plaque, HIGHLIGHT if active and unlock_stage == 0 else normal_style)
	if hover_tween != null:
		hover_tween.kill()
	if motion_enabled and is_inside_tree() and not Engine.is_editor_hint():
		hover_tween = TweenSlots.restart_tween(self, &"hover_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "hover_amount", 1.0 if (not disabled and (is_hovered() or has_focus() or button_pressed)) else 0.0, 0.075)
	else:
		hover_amount = 1.0 if (not disabled and (is_hovered() or has_focus() or button_pressed)) else 0.0
	_apply_plaque_lighting()

func art_nodes() -> Array[TextureRect]:
	var result: Array[TextureRect] = []
	for node in find_children("*", "TextureRect", true, false):
		if node.get_meta("camp_artwork", false):
			result.append(node)
	return result

## Visible architecture bounds; transparent sprite margins are not entrance content.
func piece_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for node in art_nodes():
		if not node.visible:
			continue
		var bounds: Rect2 = node.get_meta("camp_visible_rect",Rect2(Vector2.ZERO, node.size))
		result.append(get_global_transform().affine_inverse() * node.get_global_transform() * bounds)
	return result

func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	if plaque_node != null and plaque_node.visible and plaque_node.get_rect().has_point(point):
		return true
	var parent_node := get_parent()
	if parent_node != null and parent_node.has_method("has_foreground_hotspot_at"):
		if bool(parent_node.call("has_foreground_hotspot_at", position + point)):
			return false
	var pieces := piece_rects()
	if pieces.is_empty():
		return true
	for rect: Rect2 in pieces:
		if rect.has_point(point):
			return true
	return false

func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	TextureMotion.apply(self, enabled)
	if not enabled:
		if press_tween != null:
			press_tween.kill()
		press_amount = 0.0
	_update_highlight()

func _press_flash() -> void:
	if disabled or not motion_enabled or Engine.is_editor_hint():
		return
	if press_tween != null:
		press_tween.kill()
	press_amount = 1.0
	press_tween = TweenSlots.restart_tween(self, &"press_tween").set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	press_tween.tween_property(self, "press_amount", 0.0, 0.24)

func _draw() -> void:
	# Soft warm night ambient glow behind the bottom UI plaque (stays lit evening & late night, zero border).
	var plaque_glow := env_plaque_lamp * smoothstep(0.24, 0.75, env_darkness)
	if plaque_glow > 0.01 and plaque_node != null:
		var pr := plaque_node.get_rect()
		var pc := pr.get_center()
		for ring in range(3, 0, -1):
			var points := PackedVector2Array()
			var rx := (pr.size.x * 0.56) * (0.72 + float(ring) * 0.20)
			var ry := (pr.size.y * 0.65) * (0.68 + float(ring) * 0.24)
			for step in 24:
				var angle := TAU * step / 24.0
				points.append(pc + Vector2(cos(angle) * rx, sin(angle) * ry))
			draw_colored_polygon(points, Color(1.0, 0.78, 0.34, plaque_glow * 0.055))
	var pool_strength := maxf(hover_amount, 0.82 if window_active else 0.0)
	if pool_strength < 0.01:
		return
	# Warm lantern pool on the ground behind the art, highlighting hovered or currently open building.
	var center := Vector2(size.x * 0.5, size.y - 21)
	var radius := minf(size.x * 0.44, 76.0)
	for ring in range(6, 0, -1):
		var points := PackedVector2Array()
		var r := radius * ring / 6.0
		for step in 32:
			var angle := TAU * step / 32.0
			points.append(center + Vector2(cos(angle) * r, sin(angle) * r * 0.14))
		draw_colored_polygon(points, Color(1.0, 0.82, 0.38, pool_strength * (0.044 if window_active else 0.034)))
