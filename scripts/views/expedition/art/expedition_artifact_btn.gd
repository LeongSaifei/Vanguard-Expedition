extends Button
## Free-shaped non-rectangular Japanese war-table & battlefield artifact button.
## Zero rectangular box chrome; renders native 1x NEAREST pixel craft from ExpeditionArtifacts with
## spring-damped hover lift, press depression, impact shockwave / blade slash, artifact-specific motion,
## biome/battlefield ambient lighting, optional carved 1-char seal glyph, base status pips,
## and HoverPlacement-clamped 2-char action whispers on hover or persistent armed/paused states.
##
## Built-in Button text & icon rendering are made transparent so `UI.set_copy(btn, ...)` and
## `btn.text` / `btn.icon` remain 100% intact for accessibility & regression tests while `_draw()`
## renders the sculpted physical object cleanly.

const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const Artifacts = preload("res://scripts/views/expedition/art/expedition_artifacts.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")

signal hover_entered_audio(kind: String)

var artifact_kind := "tiger_tally"
var artifact_variant := "normal"
var pixel_scale := 1.0
var motion_enabled := true

## Small action label shown on hover or in persistent states such as the armed gong.
var whisper_text := ""
var action_caption := ""
var force_whisper := false
var whisper_above := true
var whisper_accent := Color("f7e4b2")

## Optional 1-char carved glyph drawn inside war_hanko_seal or taiko_war_drum.
var seal_glyph := ""
var seal_glyph_color := Color("fff5dc")
var seal_glyph_size := 13
var seal_glyph_offset := Vector2.ZERO

## Optional base status pips (e.g. team members or active oil charge knots).
var pip_count := 0
var pip_max := 0
var pip_color := Color("f0cc74")
var pip_empty_color := Color("3b2c20", 0.45)

## Biome/battlefield lighting adaptation.
var dark_surface := false
var ambient_accent := Color("e6b85c")
var rest_alpha := 1.0

var _hovered := false
var _pressed_down := false
var _elapsed := 0.0
var _hover_t := 0.0
var _press_t := 0.0
var _impact_t := 0.0
var _impact_color := Color("f2c868")
var _flip_t := 0.0
var _armed := false
var _fighting := false
var _wind_phase := 0.0


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	clip_contents = false
	clip_text = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_meta("ui_custom_feedback", true)
	set_meta("ui_custom_audio", true)
	set_meta(&"ui_hide_native_copy", true)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(st, empty)
	add_theme_stylebox_override("focus", UI.focus_ring())
	# Keep built-in Button text/icon visually silent so `.text` / `.icon` contracts work seamlessly.
	for col_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(col_key, Color(0, 0, 0, 0))
	for ic_key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color", "icon_disabled_color"]:
		add_theme_color_override(ic_key, Color(0, 0, 0, 0))


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	MotionGuard.bind(self, _sync_process, false)
	_sync_process()


func configure(kind: String, variant := "normal", whisper := "", glyph := "", scale_val := 1.0) -> void:
	artifact_kind = kind
	artifact_variant = variant
	whisper_text = whisper
	seal_glyph = glyph
	pixel_scale = scale_val
	_sync_process()
	queue_redraw()


static func draw_centered_copy(canvas: CanvasItem, font: Font, center: Vector2, value: String, font_size: int, col: Color) -> void:
	if canvas == null or font == null or value.is_empty():
		return
	var sz := Typography.text_size(font, value, font_size)
	var asc := font.get_ascent(font_size)
	var desc := font.get_descent(font_size)
	var bx := roundf(center.x - sz.x * 0.5)
	var by := roundf(center.y + (asc - desc) * 0.5)
	Typography.draw_text(canvas, font, Vector2(bx, by), value, font_size, col)


func set_variant(variant: String) -> void:
	if artifact_variant == variant:
		return
	artifact_variant = variant
	queue_redraw()


func set_ambient(dark: bool, accent: Color) -> void:
	dark_surface = dark
	ambient_accent = accent
	queue_redraw()


func set_pips(count: int, max_count: int, fill_col: Color) -> void:
	pip_count = count
	pip_max = max_count
	pip_color = fill_col
	queue_redraw()


func set_armed(active: bool) -> void:
	if _armed == active:
		return
	_armed = active
	force_whisper = active
	_sync_process()
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	if Rect2(Vector2.ZERO, size).has_point(point):
		return true
	return _armed and not disabled and _whisper_rect(Typography.CAPTION).has_point(point)


func _whisper_rect(font: Font) -> Rect2:
	if font == null or whisper_text.is_empty():
		return Rect2()
	var text_size := Typography.text_size(font, whisper_text, 11)
	var extent := Vector2(ceilf(text_size.x) + 12.0, maxf(18.0, ceilf(text_size.y) + 5.0))
	var viewport_bounds := get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1120.0, 700.0))
	var bounds := viewport_bounds.grow(-HoverPlacement.MARGIN)
	var anchor := Rect2(global_position, size)
	if not whisper_above:
		var top := minf(anchor.end.y + 3.0, bounds.end.y - extent.y)
		bounds = Rect2(Vector2(bounds.position.x, top), Vector2(bounds.size.x, maxf(extent.y, bounds.end.y - top)))
	var placed := HoverPlacement.place(anchor, extent, bounds, 3.0)
	return Rect2((placed - global_position).round(), extent)


func set_fighting(active: bool) -> void:
	if _fighting == active:
		return
	_fighting = active
	_sync_process()
	queue_redraw()


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if not enabled:
		_impact_t = 0.0
		_flip_t = 0.0
		_press_t = 1.0 if _pressed_down else 0.0
		_hover_t = 1.0 if (_hovered and not disabled) else 0.0
	_sync_process()
	queue_redraw()


func trigger_impact(color: Color = Color("f2c868")) -> void:
	_impact_color = color
	if motion_enabled:
		_impact_t = 1.0
	_sync_process()
	queue_redraw()


func trigger_flip() -> void:
	if motion_enabled:
		_flip_t = 1.0
	_sync_process()
	queue_redraw()


func _on_mouse_entered() -> void:
	_hovered = true
	if not disabled:
		hover_entered_audio.emit(artifact_kind)
	if not motion_enabled:
		_hover_t = 1.0 if not disabled else 0.0
	_sync_process()
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	_pressed_down = false
	if not motion_enabled:
		_hover_t = 0.0
		_press_t = 0.0
	_sync_process()
	queue_redraw()


func _on_button_down() -> void:
	if disabled:
		return
	_pressed_down = true
	if not motion_enabled:
		_press_t = 1.0
	_sync_process()
	queue_redraw()


func _on_button_up() -> void:
	_pressed_down = false
	if not motion_enabled:
		_press_t = 0.0
	_sync_process()
	queue_redraw()


func _needs_ambient_motion() -> bool:
	if disabled:
		return false
	if _armed or _fighting:
		return true
	if artifact_kind in ["team_banner_stand", "wakizashi_stand"]:
		return true
	return false


func _sync_process() -> void:
	var active_anim := _hovered or _hover_t > 0.01 or _press_t > 0.01 or _impact_t > 0.01 or _flip_t > 0.01 or _needs_ambient_motion()
	MotionGuard.sync(self, motion_enabled and active_anim)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_elapsed += dt
	_wind_phase += dt * (2.6 if _fighting else 1.7)
	var target_h := 1.0 if (_hovered and not disabled) else 0.0
	_hover_t = move_toward(_hover_t, target_h, dt * 10.0)
	var target_p := 1.0 if (_pressed_down and not disabled) else 0.0
	_press_t = move_toward(_press_t, target_p, dt * 18.0)
	if _impact_t > 0.0:
		_impact_t = maxf(0.0, _impact_t - dt * 2.8)
	if _flip_t > 0.0:
		_flip_t = maxf(0.0, _flip_t - dt * 3.4)
	if not _hovered and _hover_t <= 0.01 and _press_t <= 0.01 and _impact_t <= 0.01 and _flip_t <= 0.01 and not _needs_ambient_motion():
		set_process(false)
	queue_redraw()


func _resolve_variant() -> String:
	if artifact_kind == "war_hanko_seal":
		var parts := artifact_variant.split("|")
		if parts.size() >= 4:
			var st := "disabled" if disabled else ("pressed" if _pressed_down else ("hover" if _hovered else "normal"))
			return "%s|%s|%s|%s|%s" % [parts[0], parts[1], parts[2], parts[3], st]
		return artifact_variant
	if artifact_kind == "team_banner_stand":
		var suffix := "|dark" if dark_surface else ""
		return artifact_variant + suffix
	if artifact_kind == "ceramic_oil_flask":
		var v := artifact_variant
		if _hovered and not disabled:
			v += "|hover"
		if dark_surface:
			v += "|dark"
		return v
	if artifact_kind == "bronze_gong":
		if _armed:
			return "armed|hover" if _hovered else "armed"
		return "hover" if _hovered else "calm"
	if artifact_kind == "bronze_hourglass":
		return artifact_variant + ("|hover" if _hovered else "")
	if artifact_kind == "hyoshigi_clappers":
		if disabled:
			return "disabled"
		return artifact_variant + ("|hover" if _hovered else "")
	if artifact_kind in ["tiger_tally", "wakizashi_stand", "wooden_reset_peg"]:
		if disabled:
			return "disabled"
		var st := "pressed" if _pressed_down else ("hover" if _hovered else "normal")
		return st + ("|dark" if dark_surface else "")
	if artifact_kind == "gunbai_fan":
		return artifact_variant + ("|hover" if _hovered else "")
	if artifact_kind in ["map_scroll_corner", "shogi_redeploy", "codex_scroll_seal"]:
		return "hover" if (_hovered and not disabled) else "normal"
	return artifact_variant


func _draw() -> void:
	var tex := Artifacts.get_texture(artifact_kind, _resolve_variant())
	if tex == null:
		return
	var tex_sz := Vector2(tex.get_size()) * pixel_scale
	var cx := roundf(size.x * 0.5)
	var art_cy := roundf(size.y * 0.5)
	if not action_caption.is_empty():
		art_cy -= 8.0
	if artifact_kind == "map_scroll_corner" and action_caption.is_empty():
		cx = roundf(tex_sz.x * 0.5)
		var strip := Rect2(3, art_cy - 15, size.x - 5, 30)
		draw_rect(Rect2(strip.position + Vector2(0, 2), strip.size), Color("20150e", 0.32))
		draw_rect(strip, Color("523b29", 0.94) if _hovered else Color("30251e", 0.89))
		draw_centered_copy(self, Typography.CAPTION, Vector2((size.x + tex_sz.x) * 0.5 - 3, art_cy), text, 13, Color("fff1ce"))

	# 1. Layered grounded tabletop shadow resting on unified optical baseline
	var sh_rx := minf(tex_sz.x * 0.36, size.x * 0.42)
	var is_tabletop := artifact_kind in ["team_banner_stand", "tiger_tally", "ceramic_oil_flask", "war_hanko_seal"]
	var sh_y := roundf(art_cy + tex_sz.y * (0.34 if is_tabletop else 0.40))
	var sh_alpha := (0.30 if dark_surface else 0.18) * (0.65 if disabled else 1.0)
	draw_rect(Rect2(roundf(cx - sh_rx), sh_y, roundf(sh_rx * 2.0), 4.0), Color(0.05, 0.03, 0.01, sh_alpha))
	draw_rect(Rect2(roundf(cx - sh_rx * 0.66), sh_y + 1.0, roundf(sh_rx * 1.32), 2.0), Color(0.03, 0.02, 0.01, sh_alpha * 1.25))

	# 2. Warm tabletop hover / armed ambient aura
	var glow_strength := maxf(_hover_t * 0.85, 0.90 if _armed else (0.50 if _fighting else 0.0))
	if glow_strength > 0.02 and not disabled:
		var glow_col := Color("e6563c") if _armed else (Color("f5b24c") if _fighting else ambient_accent)
		var r_base := maxf(tex_sz.x, tex_sz.y) * 0.42
		draw_circle(Vector2(cx, art_cy + 1.0), r_base, Color(glow_col.r, glow_col.g, glow_col.b, 0.14 * glow_strength))
		draw_circle(Vector2(cx, art_cy + 1.0), r_base * 0.65, Color(1.0, 0.94, 0.78, 0.10 * glow_strength))

	# 3. Acoustic / vermilion ink shockwave ripple — or forged-steel crescent slash for wakizashi!
	if _impact_t > 0.01:
		var p := 1.0 - _impact_t
		if artifact_kind == "wakizashi_stand":
			var slash_a := sin(_impact_t * PI) * 0.92
			var arc_r := lerpf(tex_sz.x * 0.24, tex_sz.x * 0.56, p)
			var a0 := -0.88 + p * 0.45
			var a1 := 0.36 + p * 0.52
			draw_arc(Vector2(cx + 8.0, art_cy - 2.0), arc_r, a0, a1, 20, Color(0.95, 0.98, 1.0, slash_a), 3.0)
			draw_arc(Vector2(cx + 8.0, art_cy - 2.0), arc_r * 0.86, a0 + 0.08, a1 - 0.05, 18, Color(_impact_color.r, _impact_color.g, _impact_color.b, slash_a * 0.72), 1.8)
		else:
			var ring_r := lerpf(tex_sz.x * 0.26, tex_sz.x * 0.72, p)
			var ring_a := sin(_impact_t * PI) * 0.78
			draw_arc(Vector2(cx, art_cy), ring_r, 0.0, TAU, 24, Color(_impact_color.r, _impact_color.g, _impact_color.b, ring_a), 2.5)
			draw_arc(Vector2(cx, art_cy), ring_r * 0.72, 0.0, TAU, 20, Color(1.0, 0.95, 0.80, ring_a * 0.65), 1.5)

	# 4. Object-specific spring-damped micro-physics
	var dx := 0.0
	var dy := -3.0 * _hover_t + 3.0 * _press_t
	var rot := 0.0
	var sc := Vector2.ONE
	if _impact_t > 0.01:
		var bounce := sin(_impact_t * PI)
		if artifact_kind == "war_hanko_seal":
			dy += bounce * 3.5
			sc = Vector2(1.0 + bounce * 0.06, 1.0 - bounce * 0.06)
		else:
			dy -= bounce * 3.0
	if motion_enabled and not disabled:
		match artifact_kind:
			"team_banner_stand", "mini_team_flag":
				var amp := (0.065 if _hovered else 0.032) if _fighting else (0.055 if _hovered else 0.020)
				rot = sin(_wind_phase) * amp
			"tiger_tally":
				if _hovered:
					rot = sin(_elapsed * 7.0) * 0.045
			"ceramic_oil_flask":
				if _hovered:
					rot = sin(_elapsed * 6.0) * 0.06
					dy -= 1.0
			"wakizashi_stand":
				dy = -1.5 * _hover_t + 1.5 * _press_t
				if _hovered:
					rot = -0.025 * _hover_t + sin(_elapsed * 4.5) * 0.008
			"bronze_gong":
				if _armed:
					rot = sin(_elapsed * 12.0) * 0.13
				elif _hovered:
					rot = sin(_elapsed * 6.5) * 0.055
			"hyoshigi_clappers":
				if _hovered:
					rot = sin(_elapsed * 10.0) * 0.05
			"bronze_hourglass":
				if _flip_t > 0.01:
					rot = (1.0 - _flip_t) * PI
				elif _hovered:
					rot = sin(_elapsed * 5.0) * 0.05
			"wooden_reset_peg":
				if _hovered:
					rot = -0.22 * _hover_t
			"gunbai_fan":
				if _hovered:
					rot = sin(_elapsed * 11.0) * 0.085

	var draw_pos := Vector2(floorf(cx - tex_sz.x * 0.5 + dx), floorf(art_cy - tex_sz.y * 0.5 + dy))
	var tint := Color(0.84, 0.80, 0.74, 0.68) if disabled else Color.WHITE
	var piv := Vector2(cx + dx, art_cy + dy)
	if artifact_kind in ["team_banner_stand", "mini_team_flag"]:
		piv = Vector2(cx + dx, draw_pos.y + tex_sz.y * 0.82)
	elif artifact_kind == "bronze_gong":
		piv = Vector2(cx + dx, draw_pos.y + tex_sz.y * 0.18)

	if absf(rot) > 0.001 or sc != Vector2.ONE:
		draw_set_transform(piv, rot, sc)
		draw_texture_rect(tex, Rect2(draw_pos - piv, tex_sz), false, tint)
		_draw_carved_glyph(Vector2(cx + dx, art_cy + dy) - piv)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect(tex, Rect2(draw_pos, tex_sz), false, tint)
		_draw_carved_glyph(Vector2(cx + dx, art_cy + dy))

	# 5. Base status pips aligned on unified tabletop baseline
	if pip_max > 0:
		var dot_sz := 4.0
		var gap := 3.0
		var total_w := float(pip_max) * dot_sz + float(maxi(0, pip_max - 1)) * gap
		var px0 := roundf(cx - total_w * 0.5)
		var py := roundf(size.y - (17.0 if not action_caption.is_empty() else 5.0))
		for i in pip_max:
			var px := px0 + float(i) * (dot_sz + gap)
			var filled := i < pip_count
			draw_rect(Rect2(px, py, dot_sz, dot_sz), Color(0.08, 0.05, 0.03, 0.55))
			draw_rect(Rect2(px + 0.5, py + 0.5, dot_sz - 1.0, dot_sz - 1.0), pip_color if filled else pip_empty_color)
			if filled:
				draw_rect(Rect2(px + 1.0, py + 1.0, 1.0, 1.0), Color("fff7dc"))

	if not action_caption.is_empty():
		var ink := Color("fff2cd") if dark_surface else Color("3e291c")
		var shade := Color("201609", 0.68) if dark_surface else Color("fff4df", 0.78)
		var baseline := Vector2(cx, size.y - 7.0)
		draw_centered_copy(self, Typography.CAPTION, baseline + Vector2.DOWN, action_caption, 12, shade)
		draw_centered_copy(self, Typography.CAPTION, baseline, action_caption, 12, ink)

	# 6. The visible confirmation label also receives clicks while the gong is armed.
	var whisper_a := 1.0 if force_whisper else _hover_t
	if whisper_a > 0.05 and not whisper_text.is_empty() and whisper_text != action_caption:
		var font := Typography.CAPTION
		var whisper_rect := _whisper_rect(font)
		if whisper_rect.has_area():
			var px := whisper_rect.position.x
			var py := whisper_rect.position.y
			var pw := whisper_rect.size.x
			var ph := whisper_rect.size.y
			var bg_col := Color("9c2e20", 0.94 * whisper_a) if _armed else Color("241a13", 0.88 * whisper_a)
			var txt_col := Color("fff5dc", whisper_a) if _armed else Color(whisper_accent.r, whisper_accent.g, whisper_accent.b, whisper_a)
			draw_rect(Rect2(px + 1.0, py + 1.0, pw, ph), Color(0.04, 0.02, 0.01, 0.24 * whisper_a))
			draw_rect(Rect2(px + 2.0, py, pw - 4.0, ph), bg_col)
			draw_rect(Rect2(px, py + 2.0, pw, ph - 4.0), bg_col)
			draw_rect(Rect2(px + 2.0, py, pw - 4.0, 1.0), Color(1.0, 0.92, 0.72, 0.35 * whisper_a))
			draw_centered_copy(self, font, Vector2(px + pw * 0.5, py + ph * 0.5), whisper_text, 11, txt_col)


func _draw_carved_glyph(center: Vector2) -> void:
	if seal_glyph.is_empty():
		return
	var font := Typography.HEADING
	if font == null:
		return
	var press_shift := 3.0 * _press_t * pixel_scale
	var g_center := center + seal_glyph_offset * pixel_scale + Vector2(0.0, press_shift)
	var col := Color(seal_glyph_color, 0.72) if disabled else seal_glyph_color
	draw_centered_copy(self, font, g_center + Vector2(0.5, 1.0), seal_glyph, seal_glyph_size, Color(0.08, 0.04, 0.02, 0.60))
	draw_centered_copy(self, font, g_center, seal_glyph, seal_glyph_size, col)
