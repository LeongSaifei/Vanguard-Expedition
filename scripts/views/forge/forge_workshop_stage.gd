@tool
extends "res://scripts/views/shared/rendering/interior_stage_base.gd"
## Full-bleed interactive Japanese Forge Workshop interior stage ("锻造坊室内舞台").
## Composites offline 560x350 pixel art (ForgeInteriorArt) + live GPU pixel-quantized shader
## (forge_interior.gdshader) + authentic 28x36 CampNpcSprites Blacksmith Genzo + hover-only
## quiet wooden slips (zero permanent floating text plaques!).

signal station_clicked(station_key: String)
signal genzo_clicked
signal empty_clicked
signal feedback_audio_requested(kind: String)

const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const InteriorArt = preload("res://scripts/views/forge/forge_interior_art.gd")
const NpcSprites = preload("res://scripts/views/camp/neighbors/camp_npc_sprites.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const FORGE_SHADER: Shader = preload("res://assets/forge/shaders/forge_interior.gdshader")

## Normalized hit rectangles on the 560x350 canvas (He01: smelt & doctrines only)
const STATION_RECTS := {
	"smelt": Rect2(0.035, 0.16, 0.275, 0.64),
	"doctrines": Rect2(0.675, 0.34, 0.285, 0.32),
}
const GENZO_RECT := Rect2(0.478, 0.565, 0.092, 0.225)

static var STATION_HOVER_LABEL := {
	"smelt": {"label": GameText.forge_ui("forge_workshop_stage.station_hover_label.smelt.label"), "sub": GameText.forge_ui("forge_workshop_stage.station_hover_label.smelt.sub"), "pos": Vector2(0.155, 0.32)},
	"doctrines": {"label": GameText.forge_ui("forge_workshop_stage.station_hover_label.doctrines.label"), "sub": GameText.forge_ui("forge_workshop_stage.station_hover_label.doctrines.sub"), "pos": Vector2(0.815, 0.33)},
}

var camp_level := 1
var unlocks := {"smelt": true, "inscriptions": false, "doctrines": false, "oils": false}
var rack_count := 0
var quench_weather := false
var genzo_bond_level := 0
var genzo_discount_pct := 0
var active_station := ""
var hovered_key := ""
var motion_enabled := true
var daylight := Vector3(0.0, 0.0, 0.0) # x=night, y=twilight, z=warm
var season := 0
var moon_phase := 0.5

var _backdrop: TextureRect
var _shader_mat: ShaderMaterial
var _overlay: Control
var _clock := 0.0
var _pan_x := 0.0
var _target_pan_x := 0.0
var _fx_station := ""
var _fx_timer := 0.0
var _genzo_react_timer := 0.0
var _blink_clock := 0.0
var _hover_alpha := 0.0
var _last_hover_key := ""
var _sparks: Array[Dictionary] = []
var _burst_particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _last_tex_key := ""
var _quick_menu_open := false
var _bubble := {}
var _popup := {}


func _ready() -> void:
	configure_stage()

	_backdrop = make_backdrop("SmithyBackdrop", FORGE_SHADER)
	_shader_mat = _backdrop.material as ShaderMaterial
	add_child(_backdrop)

	_overlay = make_overlay("StageOverlay", _draw_overlay)
	add_child(_overlay)

	_rng.seed = 20261127
	for i in range(16):
		_sparks.append({
			"phase": float(i) * 0.29,
			"vx": -14.0 + float((i * 19) % 29),
			"vy": -26.0 - float((i * 11) % 22),
		})
	resized.connect(_sync_backdrop_rect)
	MotionGuard.bind(self, _sync_process, false)
	mouse_exited.connect(_on_mouse_exited)
	_refresh_backdrop_texture()
	_sync_backdrop_rect()
	_sync_process()


func _on_mouse_exited() -> void:
	if not hovered_key.is_empty():
		hovered_key = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		if not motion_enabled:
			_hover_alpha = 0.0
		_sync_process()
		if _overlay != null:
			_overlay.queue_redraw()


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if not enabled:
		_pan_x = _target_pan_x
		_fx_timer = 0.0
		_genzo_react_timer = 0.0
		_burst_particles.clear()
		_hover_alpha = 1.0 if not hovered_key.is_empty() else 0.0
	_sync_backdrop_rect()
	_sync_process()
	if _overlay != null:
		_overlay.queue_redraw()


func set_environment(dl: Vector3, s_idx := -1, mp := -1.0) -> void:
	daylight = dl
	if s_idx >= 0:
		season = clampi(s_idx, 0, 3)
	if mp >= 0.0:
		moon_phase = mp
	_refresh_backdrop_texture()
	if _overlay != null:
		_overlay.queue_redraw()


func set_zoom_focus(station_key: String, t: float) -> void:
	var clamped := clampf(t, 0.0, 1.0)
	if station_key.is_empty() or clamped <= 0.001:
		visible = true
		scale = Vector2.ONE
		pivot_offset = Vector2.ZERO
		modulate = Color.WHITE
		return
	var r: Rect2 = STATION_RECTS.get(station_key, Rect2(0.4, 0.4, 0.2, 0.2))
	var vw := size.x if size.x > 100.0 else 1120.0
	var vh := size.y if size.y > 100.0 else 700.0
	pivot_offset = Vector2(r.get_center().x * vw, r.get_center().y * vh)
	var sc := lerpf(1.0, 1.28, clamped)
	scale = Vector2(sc, sc)
	modulate = Color(1.0, 1.0, 1.0, clampf(1.0 - clamped, 0.0, 1.0))
	visible = clamped < 0.999


func set_drawer_focus(station_key: String, drawer_width: float) -> void:
	active_station = station_key
	if station_key.is_empty():
		_target_pan_x = 0.0
	else:
		var desired := 0.0
		match station_key:
			"smelt":
				desired = 0.0
			"inscriptions":
				desired = -drawer_width * 0.22
			"doctrines":
				desired = -drawer_width * 0.56
			"oils":
				desired = -drawer_width * 0.58
		_target_pan_x = clampf(desired, -drawer_width * 0.72, 0.0)
	if not motion_enabled:
		_pan_x = _target_pan_x
		_sync_backdrop_rect()
	else:
		set_process(true)
	if _overlay != null:
		_overlay.queue_redraw()


func apply_snapshot(forge_snap: Dictionary) -> void:
	camp_level = maxi(1, int(forge_snap.get("camp", 1)))
	unlocks = forge_snap.get("unlocks", unlocks)
	rack_count = (forge_snap.get("rack", []) as Array).size()
	quench_weather = bool(forge_snap.get("quench_weather", false))
	var g: Dictionary = forge_snap.get("genzo", {})
	genzo_bond_level = int(g.get("bond_level", 0))
	genzo_discount_pct = int(g.get("discount_pct", 0))
	_refresh_backdrop_texture()
	if _overlay != null:
		_overlay.queue_redraw()


func set_quick_menu_open(open: bool) -> void:
	if _quick_menu_open == open:
		return
	_quick_menu_open = open
	if _overlay != null:
		_overlay.queue_redraw()


func genzo_anchor_pos() -> Vector2:
	var gr := _norm_to_screen(GENZO_RECT)
	return Vector2(roundf(gr.get_center().x), roundf(gr.position.y + 8.0))


func show_genzo_bubble(text: String, is_heart := false, popup_text := "", negative := false) -> void:
	if not text.is_empty():
		_bubble = {"text": text, "heart": is_heart, "life": 0.0, "max_life": 4.2}
	if not popup_text.is_empty():
		_popup = {"text": popup_text, "negative": negative, "life": 0.0, "max_life": 2.1}
	_genzo_react_timer = 1.25 if motion_enabled else 0.0
	if not _bubble.is_empty() or not _popup.is_empty():
		set_process(true)
	if _overlay != null:
		_overlay.queue_redraw()


func current_bubble_text() -> String:
	return String(_bubble.get("text", ""))


func trigger_fx(station_key: String) -> void:
	_fx_station = station_key
	_fx_timer = 0.90 if motion_enabled else 0.0
	if station_key == "inscriptions" or station_key == "smelt" or station_key == "genzo":
		_genzo_react_timer = 0.65 if motion_enabled else 0.0
	if motion_enabled:
		_spawn_station_burst(station_key)
	if _fx_timer > 0.0 or _genzo_react_timer > 0.0 or not _burst_particles.is_empty():
		set_process(true)
	if _overlay != null:
		_overlay.queue_redraw()


func _spawn_station_burst(station_key: String) -> void:
	var origin := Vector2(248.0, 210.0)
	var count := 14
	var gravity := 62.0
	var cols: Array[Color] = [Color("fff4c2"), Color("ffbb54"), Color("e86b2a")]
	match station_key:
		"smelt":
			origin = Vector2(86.0, 192.0)
			count = 16
			gravity = -18.0
			cols = [Color("ffe49e"), Color("f28836"), Color("cc4426")]
		"inscriptions":
			origin = Vector2(248.0, 206.0)
			count = 18
			gravity = 76.0
			cols = [Color("fff9de"), Color("f7d47c"), Color("e07b39")]
		"doctrines":
			origin = Vector2(452.0, 168.0)
			count = 12
			gravity = -14.0
			cols = [Color("f7dc8d"), Color("e5c16c"), Color("faf0d4")]
		"oils":
			origin = Vector2(414.0, 224.0)
			count = 12
			gravity = -22.0
			cols = [Color("e6f2d8"), Color("b8d99c"), Color("f5dfa8")]
		"genzo":
			origin = Vector2(280.0, 214.0)
			count = 10
			gravity = 58.0
			cols = [Color("fff2bd"), Color("f2a846"), Color("de6a31")]
	for i in range(count):
		var ang := _rng.randf_range(-PI * 0.88, -PI * 0.12)
		var spd := _rng.randf_range(24.0, 68.0) if gravity > 0.0 else _rng.randf_range(14.0, 42.0)
		_burst_particles.append({
			"x": origin.x + _rng.randf_range(-10.0, 10.0),
			"y": origin.y + _rng.randf_range(-6.0, 4.0),
			"vx": cos(ang) * spd,
			"vy": sin(ang) * spd,
			"g": gravity,
			"life": 0.0,
			"max_life": _rng.randf_range(0.45, 0.85),
			"size": _rng.randf_range(1.5, 2.8),
			"color": cols[i % cols.size()],
		})
	if _burst_particles.size() > 48:
		_burst_particles = _burst_particles.slice(_burst_particles.size() - 48)


func _sync_process() -> void:
	var hover_target := 1.0 if not hovered_key.is_empty() else 0.0
	var hover_moving := not is_equal_approx(_hover_alpha, hover_target)
	MotionGuard.sync(self, (motion_enabled or _fx_timer > 0.0 or _genzo_react_timer > 0.0 or hover_moving or not _burst_particles.is_empty() or not is_equal_approx(_pan_x, _target_pan_x)))


func _refresh_backdrop_texture() -> void:
	if _backdrop == null:
		return
	var tier := level_tier(camp_level, FORGE_UPGRADES)
	var db := day_bucket(daylight, 0.45, 0.28)
	var mp_q := (roundi(fposmod(moon_phase, 1.0) * 8.0) % 8) if db == 2 else 0
	var key := "%d_%d_%d_%d" % [tier, db, season, mp_q]
	if key != _last_tex_key:
		_last_tex_key = key
		_backdrop.texture = InteriorArt.base_texture(tier, db, season, moon_phase)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("tier", float(tier))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dt := minf(delta, 0.1)
	var dirty := false
	if motion_enabled:
		_clock += dt
		_blink_clock += dt
		dirty = true
	if _fx_timer > 0.0:
		_fx_timer = maxf(0.0, _fx_timer - dt)
		dirty = true
	if _genzo_react_timer > 0.0:
		_genzo_react_timer = maxf(0.0, _genzo_react_timer - dt)
		dirty = true
	if not _bubble.is_empty():
		_bubble["life"] = float(_bubble.get("life", 0.0)) + dt
		if float(_bubble.get("life", 0.0)) >= float(_bubble.get("max_life", 4.2)):
			_bubble = {}
		dirty = true
	if not _popup.is_empty():
		_popup["life"] = float(_popup.get("life", 0.0)) + dt
		if float(_popup.get("life", 0.0)) >= float(_popup.get("max_life", 2.1)):
			_popup = {}
		dirty = true
	if not _burst_particles.is_empty():
		var alive: Array[Dictionary] = []
		for p in _burst_particles:
			p.life = float(p.life) + dt
			if float(p.life) < float(p.max_life):
				p.vy = float(p.vy) + float(p.g) * dt
				p.x = float(p.x) + float(p.vx) * dt
				p.y = float(p.y) + float(p.vy) * dt
				alive.append(p)
		_burst_particles = alive
		dirty = true
	var hover_target := 1.0 if not hovered_key.is_empty() else 0.0
	if absf(_hover_alpha - hover_target) > 0.01:
		_hover_alpha = move_toward(_hover_alpha, hover_target, dt * (9.5 if hover_target > 0.5 else 7.5)) if motion_enabled else hover_target
		dirty = true
	elif not is_equal_approx(_hover_alpha, hover_target):
		_hover_alpha = hover_target
		dirty = true
	if absf(_pan_x - _target_pan_x) > 0.35:
		_pan_x = lerpf(_pan_x, _target_pan_x, clampf(dt * 10.0, 0.0, 1.0))
		_sync_backdrop_rect()
		dirty = true
	elif not is_equal_approx(_pan_x, _target_pan_x):
		_pan_x = _target_pan_x
		_sync_backdrop_rect()
		dirty = true
	if _shader_mat != null:
		var f_norm := clampf(_fx_timer / 0.90, 0.0, 1.0)
		_shader_mat.set_shader_parameter("furnace_flare", f_norm if _fx_station == "smelt" else 0.0)
		_shader_mat.set_shader_parameter("anvil_flare", f_norm if _fx_station == "inscriptions" else 0.0)
		_shader_mat.set_shader_parameter("cauldron_flare", f_norm if _fx_station == "oils" else 0.0)
	if dirty and _overlay != null:
		_overlay.queue_redraw()
	if not motion_enabled and _fx_timer <= 0.0 and _genzo_react_timer <= 0.0 and _burst_particles.is_empty() and _bubble.is_empty() and _popup.is_empty() and is_equal_approx(_hover_alpha, hover_target) and is_equal_approx(_pan_x, _target_pan_x):
		set_process(false)


func _stage_rect() -> Rect2:
	var sx := size.x
	var sy := size.y
	if sx <= 1.0 or sy <= 1.0:
		return Rect2(0, 0, 1120, 700)
	var scale_f := maxf(sx / float(InteriorArt.W), sy / float(InteriorArt.H))
	var draw_w := roundf(float(InteriorArt.W) * scale_f)
	var draw_h := roundf(float(InteriorArt.H) * scale_f)
	var ox := roundf((sx - draw_w) * 0.5 + _pan_x)
	var oy := roundf((sy - draw_h) * 0.5)
	return Rect2(ox, oy, draw_w, draw_h)


func _sync_backdrop_rect() -> void:
	if _backdrop == null:
		return
	var sr := _stage_rect()
	_backdrop.position = sr.position
	_backdrop.size = sr.size


func _norm_to_screen(norm_rect: Rect2) -> Rect2:
	var sr := _stage_rect()
	return Rect2(
		sr.position.x + norm_rect.position.x * sr.size.x,
		sr.position.y + norm_rect.position.y * sr.size.y,
		norm_rect.size.x * sr.size.x,
		norm_rect.size.y * sr.size.y
	)


func _pick_at(pos: Vector2) -> String:
	if _norm_to_screen(GENZO_RECT).has_point(pos):
		return "genzo"
	for key: String in ["doctrines", "smelt"]:
		if _norm_to_screen(STATION_RECTS[key]).has_point(pos):
			return key
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _pick_at(event.position)
		if hit != hovered_key:
			hovered_key = hit
			if not hit.is_empty():
				_last_hover_key = hit
				feedback_audio_requested.emit("hall_hover")
			if not motion_enabled:
				_hover_alpha = 1.0 if not hit.is_empty() else 0.0
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hit.is_empty() else Control.CURSOR_ARROW
			_sync_process()
			if _overlay != null:
				_overlay.queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			empty_clicked.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var hit := _pick_at(event.position)
			if hit == "genzo":
				genzo_clicked.emit()
				accept_event()
			elif not hit.is_empty():
				station_clicked.emit(hit)
				accept_event()
			else:
				empty_clicked.emit()
				accept_event()


func _draw() -> void:
	# Seamless smoked-cedar / clay-plaster / wainscot / flagstone continuation when stage pans left!
	var sr := _stage_rect()
	var py := sr.size.y / float(InteriorArt.H)
	var y_beam := sr.position.y + 64.0 * py
	var y_dado := sr.position.y + 186.0 * py
	var y_floor := sr.position.y + 236.0 * py
	draw_rect(Rect2(0.0, 0.0, size.x, y_beam), Color("261910"))
	draw_rect(Rect2(0.0, sr.position.y + 48.0 * py, size.x, 16.0 * py), Color("4f3522"))
	draw_rect(Rect2(0.0, y_beam, size.x, y_dado - y_beam), Color("c4b69b"))
	draw_rect(Rect2(0.0, y_dado, size.x, y_floor - y_dado), Color("3c271a"))
	draw_rect(Rect2(0.0, y_floor, size.x, size.y - y_floor), Color("524c45"))
	draw_rect(Rect2(0.0, size.y - 8.0 * py, size.x, 8.0 * py), Color("251810"))


func _draw_overlay() -> void:
	if size.x < 32.0 or size.y < 32.0:
		return
	var sr := _stage_rect()
	var px := sr.size.x / float(InteriorArt.W)
	var py := sr.size.y / float(InteriorArt.H)

	# 1. Dynamic forged inscription medallions removed in He01.

	# 2. Authentic 28x36 CampNpcSprites Blacksmith Genzo standing beside the anvil!
	_draw_genzo_sprite(sr, px, py)

	# 3. Live anvil sparks, furnace embers & simmering cauldron vapor
	_draw_particles(sr, px, py)

	# 4. Action burst warm golden-ember glow (soft circle, zero harsh boxes!)
	if _fx_timer > 0.01 and STATION_RECTS.has(_fx_station):
		var fr := _norm_to_screen(STATION_RECTS[_fx_station])
		var a := clampf(_fx_timer / 0.90, 0.0, 1.0)
		_overlay.draw_circle(fr.get_center(), minf(fr.size.x, fr.size.y) * 0.42, Color(1.0, 0.80, 0.36, a * 0.20))

	# 5. Whisper-quiet active floor brass line & hover-only cedar slip (ZERO permanent plaques!)
	if not active_station.is_empty() and STATION_RECTS.has(active_station):
		var ar := _norm_to_screen(STATION_RECTS[active_station])
		_overlay.draw_rect(Rect2(ar.position.x + 14.0, ar.end.y - 3.0, ar.size.x - 28.0, 2.5), Color("e6b85c", 0.85))
		_overlay.draw_rect(Rect2(ar.position.x + 22.0, ar.end.y - 5.0, ar.size.x - 44.0, 2.0), Color("fff0b8", 0.32))

	var slip_key := hovered_key if not hovered_key.is_empty() else (_last_hover_key if _hover_alpha > 0.02 else "")
	if not slip_key.is_empty() and _hover_alpha > 0.02:
		if slip_key == "genzo":
			var gr := _norm_to_screen(GENZO_RECT)
			var g_sub := GameText.forge_ui("forge_workshop_stage.draw_overlay.g_sub") % genzo_discount_pct if genzo_discount_pct > 0 else GameText.forge_ui("forge_workshop_stage.draw_overlay.g_sub_2")
			_draw_hover_slip(gr, GameText.forge_ui("forge_workshop_stage.draw_overlay"), g_sub, true, _hover_alpha)
		elif STATION_HOVER_LABEL.has(slip_key):
			var info: Dictionary = STATION_HOVER_LABEL[slip_key]
			var unlocked := bool(unlocks.get(slip_key, true))
			var sub := String(info.sub) if unlocked else (GameText.forge_ui("forge_workshop_stage.draw_overlay.sub") % int(unlocks.get(slip_key + "_camp", 2)))
			var pos_v: Vector2 = info.pos
			var pt := Vector2(sr.position.x + pos_v.x * sr.size.x, sr.position.y + pos_v.y * sr.size.y)
			_draw_hover_slip(Rect2(pt, Vector2.ZERO), String(info.label), sub, unlocked, _hover_alpha)

	# 6. Overhead speech bubble & rising affinity popup above Genzo
	var cfont := Typography.CAPTION
	if cfont != null and (not _bubble.is_empty() or not _popup.is_empty()):
		var gr := _norm_to_screen(GENZO_RECT)
		var g_cx := gr.get_center().x
		var bubble_anchor_y := 152.0 if _quick_menu_open else (gr.position.y - 30.0)
		var vw := size.x if size.x > 100.0 else 1120.0
		var vh := size.y if size.y > 100.0 else 700.0
		if not _bubble.is_empty():
			var life := float(_bubble.get("life", 0.0))
			var max_life := maxf(0.1, float(_bubble.get("max_life", 4.2)))
			var fade := 1.0 if not motion_enabled else (minf(1.0, (life + 0.16) * 6.0) * clampf((max_life - life) * 2.2, 0.0, 1.0))
			if fade > 0.02:
				var txt := String(_bubble.get("text", ""))
				var tw := Typography.text_width(cfont, txt, 11)
				var bw := tw + 22.0
				var bh := 24.0
				var bx := clampf(floorf(g_cx - bw * 0.5), 14.0, maxf(14.0, vw - bw - 14.0))
				var by := clampf(floorf(bubble_anchor_y), 52.0, vh - bh - 16.0)
				var paper_c := Color(0.96, 0.93, 0.85, 0.97 * fade)
				_overlay.draw_rect(Rect2(bx + 2.0, by + 3.0, bw - 2.0, bh), Color(0.08, 0.05, 0.03, 0.24 * fade))
				_overlay.draw_rect(Rect2(bx + 2.0, by, bw - 4.0, bh), paper_c)
				_overlay.draw_rect(Rect2(bx, by + 2.0, bw, bh - 4.0), paper_c)
				var tx := clampf(floorf(g_cx), bx + 10.0, bx + bw - 10.0)
				_overlay.draw_rect(Rect2(tx - 3.0, by + bh, 6.0, 2.0), paper_c)
				_overlay.draw_rect(Rect2(tx - 1.5, by + bh + 2.0, 3.0, 2.0), paper_c)
				var seal_c := Color(0.70, 0.24, 0.18, 0.94 * fade) if bool(_bubble.get("heart", false)) else Color(0.78, 0.58, 0.26, 0.90 * fade)
				_overlay.draw_rect(Rect2(bx + 6.0, by + 9.5, 4.5, 4.5), seal_c)
				Typography.draw_text(_overlay, cfont, Vector2(bx + 15.0, by + 16.0), txt, 11, Color(0.20, 0.16, 0.12, fade))
		if not _popup.is_empty():
			var plife := float(_popup.get("life", 0.0))
			var pml := maxf(0.1, float(_popup.get("max_life", 2.1)))
			var pt_f := clampf(plife / pml, 0.0, 1.0)
			var pa := 1.0 if not motion_enabled else clampf((1.0 - pt_f) * 2.0, 0.0, 1.0)
			var ptxt := String(_popup.get("text", ""))
			var ptw := Typography.text_width(cfont, ptxt, 11)
			var ppx := clampf(floorf(g_cx - ptw * 0.5), 14.0, maxf(14.0, vw - ptw - 14.0))
			var ppy := clampf(floorf(bubble_anchor_y - 12.0 - (pt_f * 20.0 if motion_enabled else 0.0)), 36.0, vh - 20.0)
			var pcol := Color(0.95, 0.44, 0.36, pa) if bool(_popup.get("negative", false)) else Color(0.98, 0.87, 0.52, pa)
			Typography.draw_text(_overlay, cfont, Vector2(ppx + 1.0, ppy + 1.0), ptxt, 11, Color(0.08, 0.04, 0.02, 0.85 * pa))
			Typography.draw_text(_overlay, cfont, Vector2(ppx, ppy), ptxt, 11, pcol)


func _draw_genzo_sprite(sr: Rect2, px: float, py: float) -> void:
	var pose := "idle_0"
	if _genzo_react_timer > 0.0:
		pose = "react"
	elif motion_enabled:
		var blink_cycle := fposmod(_blink_clock, 4.2)
		if blink_cycle > 4.02:
			pose = "blink"
		elif int(floor(_clock * 1.45)) % 2 == 1:
			pose = "idle_1"
	var tex := NpcSprites.get_texture(GameCatalogView.FORGE_GENZO_NPC_ID, pose, false)
	if tex == null:
		return
	# Exact 1:1 560x350 pixel-grid placement right beside anvil & quenching barrel (x=274..302, y=200..272)
	var bob := -1.0 if (_genzo_react_timer > 0.0 and int(_genzo_react_timer * 14.0) % 2 == 0) else 0.0
	var gx := sr.position.x + 272.0 * px
	var gy := sr.position.y + (205.0 + bob) * py
	var gw := float(tex.get_width()) * 1.65 * px
	var gh := float(tex.get_height()) * 1.65 * py
	# Soft grounded contact shadow
	_overlay.draw_rect(Rect2(gx + gw * 0.16, gy + gh - 3.0 * py, gw * 0.68, 4.0 * py), Color(0.08, 0.05, 0.03, 0.36))
	var tint := Color.WHITE if hovered_key != "genzo" else Color(1.08, 1.05, 0.98)
	_overlay.draw_texture_rect(tex, Rect2(floorf(gx), floorf(gy), floorf(gw), floorf(gh)), false, tint)


func _draw_particles(sr: Rect2, px: float, py: float) -> void:
	if not motion_enabled:
		return
	var anvil_x := sr.position.x + 248.0 * px
	var anvil_y := sr.position.y + 210.0 * py
	var furn_x := sr.position.x + 86.0 * px
	var furn_y := sr.position.y + 194.0 * py
	var burst_mult := 1.65 if (_fx_timer > 0.0 and (_fx_station == "smelt" or _fx_station == "inscriptions")) else 1.0
	for i in _sparks.size():
		var sp: Dictionary = _sparks[i]
		var life := fposmod(_clock * 1.2 * burst_mult + float(sp.phase), 1.35)
		if life > 0.80:
			continue
		var frac := life / 0.80
		var is_furn := (i % 2) == 0
		var ox := furn_x if is_furn else anvil_x
		var oy := furn_y if is_furn else anvil_y
		var x := ox + float(sp.vx) * frac * px
		var y := oy + (float(sp.vy) * frac + 24.0 * frac * frac) * py
		var col := Color("ffeb99", 1.0 - frac) if frac < 0.42 else Color("e86b2a", (1.0 - frac) * 0.9)
		var sz := 2.0 * px if frac < 0.45 else 1.5 * px
		_overlay.draw_rect(Rect2(floorf(x), floorf(y), sz, sz), col)

	# Gentle rising aromatic steam above copper cauldron (intensifies on brew!)
	var cauld_x := sr.position.x + 414.0 * px
	var cauld_y := sr.position.y + 228.0 * py
	var steam_a := 0.34 if (_fx_station == "oils" and _fx_timer > 0.0) else 0.18
	for j in 3:
		var t := fposmod(_clock * 0.42 + float(j) * 0.33, 1.0)
		var sx := cauld_x + sin(_clock * 1.7 + float(j) * 2.2) * 5.0 * px + float(j - 1) * 6.0 * px
		var sy := cauld_y - t * 24.0 * py
		_overlay.draw_rect(Rect2(floorf(sx), floorf(sy), 6.0 * px, 2.5 * py), Color("f7ecd2", sin(t * PI) * steam_a))

	# Cool cerulean quenching vapor above the wooden water barrel when Quench Weather ("淬火天时") is active
	if quench_weather:
		var qx := sr.position.x + 318.0 * px
		var qy := sr.position.y + 222.0 * py
		for j in 3:
			var t := fposmod(_clock * 0.55 + float(j) * 0.33, 1.0)
			var sx := qx + sin(_clock * 2.1 + float(j) * 1.9) * 4.5 * px + float(j - 1) * 5.0 * px
			var sy := qy - t * 22.0 * py
			_overlay.draw_rect(Rect2(floorf(sx), floorf(sy), 5.0 * px, 2.5 * py), Color("a8d8f0", sin(t * PI) * 0.36))

	# Station-specific celebratory craft burst particles (anvil sparks / furnace embers / doctrine motes / oil vapor)
	for bp in _burst_particles:
		var frac := clampf(float(bp.life) / maxf(0.01, float(bp.max_life)), 0.0, 1.0)
		var bcol: Color = bp.color
		bcol.a *= (1.0 - frac * frac)
		var bsz := float(bp.size) * px * (1.0 - frac * 0.35)
		var bx := sr.position.x + float(bp.x) * px
		var by := sr.position.y + float(bp.y) * py
		_overlay.draw_rect(Rect2(floorf(bx), floorf(by), maxf(1.5, bsz), maxf(1.5, bsz)), bcol)


func _draw_hover_slip(anchor: Rect2, title: String, sub: String, unlocked: bool, alpha := 1.0) -> void:
	# Whisper-quiet single-line cedar wood slip — appears ONLY on hover, zero wireframes!
	var font_t := Typography.HEADING
	var font_s := Typography.CAPTION
	var combined_gap := 8.0
	var tw := Typography.text_width(font_t, title, 13)
	var sw := Typography.text_width(font_s, sub, 11)
	var w := roundf(tw + combined_gap + sw + 22.0)
	var h := 26.0
	var lift := (1.0 - alpha) * 4.0
	var position := HoverPlacement.for_canvas(_overlay, anchor, Vector2(w, h + 2.5), HoverPlacement.GAP + lift)
	var rect := Rect2(position, Vector2(w, h))
	# Soft drop AO + stepped cedar wood body + 1px warm top bevel
	_overlay.draw_rect(Rect2(rect.position + Vector2(0.0, 2.5), rect.size), Color(0.08, 0.05, 0.03, 0.38 * alpha))
	var body_c := Color("3b281bf0") if unlocked else Color("2f251fe0")
	body_c.a *= alpha
	_overlay.draw_rect(rect, body_c)
	_overlay.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y, rect.size.x - 4.0, 1.5), Color(0.98, 0.88, 0.68, 0.34 * alpha))
	var accent_c := Color("c44a32") if unlocked else Color("8f816d")
	accent_c.a *= alpha
	_overlay.draw_rect(Rect2(rect.position.x + 3.0, rect.position.y + 5.0, 2.5, rect.size.y - 10.0), accent_c)
	var t_col := Color("fbf0d6") if unlocked else Color("bfb29f")
	var s_col := Color("dec494") if unlocked else Color("9e907c")
	t_col.a *= alpha
	s_col.a *= alpha
	Typography.draw_text(_overlay, font_t, Vector2(rect.position.x + 12.0, rect.position.y + 17.0), title, 13, t_col)
	Typography.draw_text(_overlay, font_s, Vector2(rect.position.x + 12.0 + tw + combined_gap, rect.position.y + 17.0), sub, 11, s_col)
