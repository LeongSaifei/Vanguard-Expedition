@tool
extends Control

## Lightweight dynamic building & night-atmosphere overlay for CampDock:
## - Restores HQ's wind-swaying hanging lanterns, fluttering clan banners & entrance noren
## - Renders soft layered warm night-air halos around roadside streetlamps & doorway lanterns
## - Drifting summer-night pixel fireflies in calm, dry summer evenings/nights

const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const Calendar = preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
const FestivalDecor = preload("res://scripts/views/camp/atmosphere/camp_festival_decor.gd")
const LivingFx = preload("res://scripts/views/camp/atmosphere/camp_living_fx.gd")

const INK := Color("1f1713")
const WOOD_DEEP := Color("3e2b1d")
const GOLD := Color("d9af57")
const GOLD_HI := Color("f4d88c")
const VERMILION := Color("a84030")
const SHOJI_WARM := Color("e5d5b3")
const LANTERN_LIT := Color("fad06c")

var motion_enabled := true
var elapsed := 0.0
var daylight := Vector3.ZERO
var wind := 0.0
var season := 0
var minute := 480.0
var rain_rate := 0.0
var storm := Vector3.ZERO
var phenomena := Vector4.ZERO
var frost := 0.0
var weather_id := 0
var temperature := 15.0
var sunrise_min := -1.0
var sunset_min := -1.0
var festival_id := ""
var event_id := ""
var term_decor := ""
var prayer_mode := "" # "" | "sunny" | "rainy"
var prayer_hovered := false
var teru_hit_rect := Rect2()
var wind_chime_rect := Rect2()
var _chime_swing := 0.0
var _chime_vel := 0.0
var _teru_swing := 0.0
var _teru_vel := 0.0
var _celebration_elapsed := 0.0
var _celebration_duration := 0.0
var _celebration_occ := ""

var hq_pack := {}
var hq_rect := Rect2() # Local to this overlay
var facades_ready := true:
	set(value):
		if facades_ready == value: return
		facades_ready = value
		_update_teru_hit_rect()
		_update_wind_chime_rect()
		queue_redraw()

var facility_layouts: Dictionary = {} # key -> {"rect": Rect2, "ground_y": float, "eave_y": float}
var streetlamp_anchors: Array[Vector2] = [] # Fire-box centers in overlay local space
var streetlamp_lit := PackedFloat32Array() # West-to-East dusk stagger per lamp
var growth_tier := 0 # 0..4 camp level / achievement courtyard ornaments
var decor_enabled := true: # user weather/festival decor preference
	set(value):
		decor_enabled = value
		_update_wind_chime_rect()
var plaque_anchors: Array[Vector2] = [] # Building doorway plaque centers in overlay local space
var forge_anchor := Vector2(-1.0, -1.0) # Active forge hearth mouth in overlay local space

var _fireflies: Array[Dictionary] = []


var _redraw_clock := MotionGuard.RedrawClock.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_init_fireflies()
	MotionGuard.bind(self, _sync_playback)


func _init_fireflies() -> void:
	_fireflies.clear()
	for i in range(14):
		var u := fposmod(sin(float(i) * 31.7 + 1.1) * 43758.5453, 1.0)
		var v := fposmod(sin(float(i) * 67.3 + 2.9) * 19381.4, 1.0)
		_fireflies.append({
			"u": 0.04 + u * 0.92,
			"v": 0.36 + v * 0.44,
			"phase": float(i) * 1.37,
			"speed": 0.7 + fposmod(float(i) * 0.43, 0.9),
		})


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	_sync_playback()
	queue_redraw()


func _sync_playback() -> void:
	set_process(not Engine.is_editor_hint() and motion_enabled and MotionGuard.visible(self))


func set_hq_layout(pack: Dictionary, local_rect: Rect2) -> void:
	hq_pack = pack
	hq_rect = local_rect
	_update_teru_hit_rect()
	_update_wind_chime_rect()
	queue_redraw()


func set_facility_layouts(layouts: Dictionary) -> void:
	facility_layouts = layouts.duplicate(true)
	_update_teru_hit_rect()
	queue_redraw()


func _teru_anchor() -> Vector2:
	if not facades_ready: return Vector2(-1, -1)
	var camp_l: Dictionary = facility_layouts.get("camp", {})
	var cr: Rect2 = camp_l.get("rect", Rect2())
	if cr.size.x > 16.0:
		var hx := roundf(cr.end.x - 9.0)
		var hy := roundf(float(camp_l.get("eave_y", cr.position.y + cr.size.y * 0.56)) + 1.0)
		return Vector2(hx, hy)
	if not hq_pack.is_empty() and hq_rect.size.x > 12.0:
		return Vector2(roundf(hq_rect.end.x - 16.0), roundf(hq_rect.position.y + hq_rect.size.y * 0.58))
	return Vector2(-1.0, -1.0)


func _update_teru_hit_rect() -> void:
	var pt := _teru_anchor()
	if pt.x >= 0.0:
		teru_hit_rect = Rect2(pt.x - 10.0, pt.y - 3.0, 20.0, 22.0)
	else:
		teru_hit_rect = Rect2()


func _update_wind_chime_rect() -> void:
	if not facades_ready or not decor_enabled or not active_occasion().is_empty() or term_decor != "wind_chime":
		wind_chime_rect = Rect2()
		return
	var has_hq := not hq_pack.is_empty() and hq_rect.size.x > 12.0
	var hq_l := hq_rect.position.x if has_hq else size.x * 0.44
	var hq_eave_y := hq_rect.position.y + hq_rect.size.y * 0.58 if has_hq else size.y * 0.54
	var wx := roundf(hq_l + 8.0)
	var wy := roundf(hq_eave_y + 1.0)
	wind_chime_rect = Rect2(wx - 8.0, wy - 2.0, 16.0, 16.0)


func set_light_anchors(lamps: Array[Vector2], plaques: Array[Vector2]) -> void:
	streetlamp_anchors = lamps
	plaque_anchors = plaques
	queue_redraw()


func set_streetlamp_lit(vals: PackedFloat32Array) -> void:
	streetlamp_lit = vals
	queue_redraw()


func set_growth_tier(tier: int) -> void:
	var next := clampi(tier, 0, 4)
	if growth_tier != next:
		growth_tier = next
		queue_redraw()


func set_forge_anchor(anchor: Vector2) -> void:
	forge_anchor = anchor
	queue_redraw()


func set_environment(new_daylight: Vector3, new_wind: float, new_season: int, new_minute: float, new_rain := 0.0, new_storm := Vector3.ZERO, new_phenomena := Vector4(-1, -1, -1, -1), new_frost := 0.0, new_weather_id := 0, new_sunrise := -1.0, new_sunset := -1.0, new_temp := 15.0) -> void:
	daylight = new_daylight
	wind = new_wind
	season = clampi(new_season, 0, 3)
	minute = fposmod(new_minute, 1440.0)
	rain_rate = new_rain
	storm = new_storm
	if new_phenomena.x >= 0.0:
		phenomena = new_phenomena
	frost = clampf(new_frost, 0.0, 1.0)
	weather_id = new_weather_id
	sunrise_min = new_sunrise
	sunset_min = new_sunset
	temperature = new_temp
	queue_redraw()


func set_occasion(new_fest: String, new_ev: String, new_term_decor: String) -> void:
	if festival_id == new_fest and event_id == new_ev and term_decor == new_term_decor:
		return
	festival_id = new_fest
	event_id = new_ev
	term_decor = new_term_decor
	_update_wind_chime_rect()
	queue_redraw()


func set_prayer_mode(mode: String) -> void:
	var clean := mode if mode in ["", "sunny", "rainy"] else ""
	if prayer_mode == clean:
		return
	prayer_mode = clean
	poke_teru_bozu(3.2)
	queue_redraw()


func set_prayer_hovered(hovered: bool) -> void:
	if prayer_hovered == hovered:
		return
	prayer_hovered = hovered
	if hovered:
		poke_teru_bozu(1.6)
	queue_redraw()


func poke_wind_chime(impulse := 2.6) -> void:
	if not motion_enabled:
		return
	_chime_vel = clampf(_chime_vel + impulse, -6.0, 6.0)
	queue_redraw()


func poke_teru_bozu(impulse := 2.4) -> void:
	if not motion_enabled:
		return
	_teru_vel = clampf(_teru_vel + impulse, -6.0, 6.0)
	queue_redraw()


func trigger_celebration_burst(occ_id: String, duration := 4.5) -> void:
	var occ := occ_id if not occ_id.is_empty() else active_occasion()
	if occ.is_empty():
		return
	_celebration_occ = GameCatalogView.occasion_art_id(occ)
	_celebration_duration = maxf(0.5, duration)
	_celebration_elapsed = 0.001
	queue_redraw()


func is_celebrating() -> bool:
	return _celebration_duration > 0.0 and _celebration_elapsed < _celebration_duration


func active_occasion() -> String:
	return festival_id if not festival_id.is_empty() else event_id


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	elapsed += dt
	# Damped spring settle for wind-chime & Teru Teru Bozu charm
	_chime_vel += (-28.0 * _chime_swing - 4.2 * _chime_vel) * dt
	_chime_swing = clampf(_chime_swing + _chime_vel * dt, -5.0, 5.0)
	_teru_vel += (-24.0 * _teru_swing - 3.8 * _teru_vel) * dt
	_teru_swing = clampf(_teru_swing + _teru_vel * dt, -5.0, 5.0)
	if _celebration_duration > 0.0:
		_celebration_elapsed += dt
		if _celebration_elapsed >= _celebration_duration:
			_celebration_duration = 0.0
			_celebration_elapsed = 0.0
			_celebration_occ = ""
	if _redraw_clock.step(dt):
		queue_redraw()


func _hq_point(pt: Vector2) -> Vector2:
	var canvas_sz := Vector2(hq_pack.get("canvas_size", Vector2i(160, 140)))
	if canvas_sz.x <= 0.0 or canvas_sz.y <= 0.0:
		return hq_rect.position
	return hq_rect.position + Vector2(
		pt.x * hq_rect.size.x / canvas_sz.x,
		pt.y * hq_rect.size.y / canvas_sz.y
	)


func _draw_soft_halo(center: Vector2, radius: float, col: Color, strength: float) -> void:
	if strength <= 0.01 or radius <= 1.0:
		return
	# Smooth 7-layer quadratic falloff avoids visible concentric step rings in night air.
	const STEPS := 7
	for i in range(STEPS, 0, -1):
		var frac := float(i) / float(STEPS)
		var r := radius * frac
		var falloff := (1.0 - frac * 0.85) * (1.0 - frac * 0.85)
		draw_circle(center, r, Color(col.r, col.g, col.b, strength * (0.025 + 0.085 * falloff)))


func _draw() -> void:
	if size.x < 40.0 or size.y < 20.0:
		return
	var sched := Calendar.night_schedule(minute, 0.5, sunrise_min, sunset_min)
	var plaque_lamp: float = float(sched.plaque_lamp)
	var street_lamp: float = float(sched.street_lamp)
	var night_air := smoothstep(0.28, 0.80, daylight.x)
	var t := elapsed if motion_enabled else 0.0

	# 1. HQ dynamic architectural details (swaying noren, lanterns & fluttering banners)
	if facades_ready and not hq_pack.is_empty() and hq_rect.size.x > 10.0:
		var canvas_sz := Vector2(hq_pack.get("canvas_size", Vector2i(160, 140)))
		var sc := hq_rect.size.x / maxf(canvas_sz.x, 1.0)
		var tier := int(hq_pack.get("tier", 0))

		# 1a. Wind-swaying clan noren curtain hanging cleanly beneath HQ's doorway plaque
		if hq_pack.has("door_rect"):
			var dr: Rect2i = hq_pack.door_rect
			var d_pos := _hq_point(Vector2(dr.position))
			var d_sz := Vector2(dr.size) * sc
			var plaque_bottom_y := _hq_point(Vector2(hq_pack.get("plaque_pos", Vector2i(80, dr.position.y - 4))) + Vector2(0.0, 6.0)).y
			var noren_y := maxf(d_pos.y + maxf(2.0, 2.8 * sc), plaque_bottom_y + 0.5)
			var noren_w := d_sz.x + 1.0
			var noren_h := maxf(3.2, 4.0 * sc)
			var sway_x := (sin(t * 2.8 + wind * 2.0) * (0.9 + absf(wind) * 2.2) + wind * 1.8) if motion_enabled else 0.0
			var noren_col := Color("2e3d4f") if tier < 2 else Color("8f3527")
			noren_col = noren_col.lerp(noren_col * Color(0.45, 0.52, 0.72), daylight.x * 0.68)
			var crest_col := Color("e8cf91").lerp(Color("c9b07a"), daylight.x * 0.45)
			var flaps := 3
			var fw := noren_w / float(flaps)
			for i in flaps:
				var fx := d_pos.x - 1.0 + float(i) * fw
				var tip := sway_x * (0.85 + float(i) * 0.12)
				var poly := PackedVector2Array([
					Vector2(fx + 0.5, noren_y),
					Vector2(fx + fw - 0.5, noren_y),
					Vector2(fx + fw - 0.5 + tip, noren_y + noren_h),
					Vector2(fx + 0.5 + tip, noren_y + noren_h),
				])
				draw_colored_polygon(poly, noren_col)
				draw_rect(Rect2(roundf(fx + fw * 0.5 - 1.0 + tip * 0.4), roundf(noren_y + noren_h * 0.38), 2.0, 1.5), crest_col)

		# 1b. Wind-swaying HQ hanging lanterns (stay warmly lit through evening & late night!)
		var lanterns: Array = hq_pack.get("lanterns", [])
		for idx in lanterns.size():
			var anchor := _hq_point(Vector2(lanterns[idx]))
			var swing := (sin(t * 2.4 + float(idx) * 1.5) * (1.0 + absf(wind) * 2.6) + wind * 2.0) if motion_enabled else 0.0
			var lp := anchor + Vector2(swing, maxf(2.5, 3.6 * sc))
			draw_line(anchor, lp, INK, 1.0)
			if plaque_lamp > 0.05:
				var flick := 0.92 + 0.08 * sin(t * 3.8 + float(idx) * 2.1)
				_draw_soft_halo(lp + Vector2(0.0, 2.0), 11.0 * (0.75 + 0.25 * night_air), Color(1.0, 0.78, 0.34), plaque_lamp * flick * (0.65 + 0.35 * night_air))
			var body_col := LANTERN_LIT if plaque_lamp > 0.12 else SHOJI_WARM.lerp(SHOJI_WARM * Color(0.55, 0.62, 0.80), daylight.x * 0.6)
			draw_rect(Rect2(roundf(lp.x - 2.0), roundf(lp.y), 4.0, 5.0), INK)
			draw_rect(Rect2(roundf(lp.x - 1.0), roundf(lp.y + 1.0), 2.0, 3.0), body_col)
			draw_rect(Rect2(roundf(lp.x - 1.0), roundf(lp.y + 3.0), 2.0, 1.0), VERMILION)

		# 1c. Fluttering clan battle banners flanking higher-level HQ
		var flags: Array = hq_pack.get("flags", [])
		for idx in flags.size():
			var base := _hq_point(Vector2(flags[idx]))
			var pole_h := maxf(13.0, 22.0 * sc)
			var pole_col := WOOD_DEEP.lerp(Color("1c2230"), daylight.x * 0.65)
			draw_rect(Rect2(roundf(base.x - 0.5), roundf(base.y - pole_h), 1.5, pole_h), pole_col)
			draw_rect(Rect2(roundf(base.x - 1.5), roundf(base.y - pole_h - 2.0), 3.0, 2.0), GOLD.lerp(Color("7d6b4a"), daylight.x * 0.5))
			var fdir := 1.0 if wind >= -0.05 else -1.0
			var fw_b := maxf(5.0, 8.5 * sc)
			var fh_b := maxf(8.0, 13.5 * sc)
			var wave := (sin(t * 4.6 + float(idx) * 1.7) * (1.2 + absf(wind) * 2.5)) if motion_enabled else 0.0
			var b_col := (Color("9e3d2d") if tier >= 2 else Color("3a5166"))
			b_col = b_col.lerp(b_col * Color(0.42, 0.50, 0.70), daylight.x * 0.72)
			var poly := PackedVector2Array([
				Vector2(base.x + fdir * 1.0, base.y - pole_h + 1.5),
				Vector2(base.x + fdir * (1.0 + fw_b), base.y - pole_h + 1.5 + wave * 0.25),
				Vector2(base.x + fdir * (1.0 + fw_b + wave * 0.35), base.y - pole_h + 1.5 + fh_b + wave * 0.8),
				Vector2(base.x + fdir * 1.0, base.y - pole_h + 1.5 + fh_b),
			])
			draw_colored_polygon(poly, b_col)
			draw_rect(Rect2(roundf(base.x + fdir * (fw_b * 0.42)), roundf(base.y - pole_h + fh_b * 0.40), 2.0, 2.0), GOLD_HI.lerp(Color("8a7c5d"), daylight.x * 0.55))

	# 2. Soft warm night-air halos around building doorway plaques & roadside streetlamps
	if plaque_lamp > 0.04 and night_air > 0.02:
		for i in (plaque_anchors.size() if facades_ready else 0):
			var flick := 0.94 + 0.06 * sin(t * 3.1 + float(i) * 1.9)
			_draw_soft_halo(plaque_anchors[i], 13.0, Color(1.0, 0.77, 0.35), plaque_lamp * night_air * flick * 0.62)

	if street_lamp > 0.04 and night_air > 0.02:
		for i in streetlamp_anchors.size():
			var lamp_val := streetlamp_lit[i] if i < streetlamp_lit.size() else street_lamp
			if lamp_val <= 0.02:
				continue
			var flick := 0.93 + 0.07 * sin(t * 3.6 + float(i) * 2.3)
			_draw_soft_halo(streetlamp_anchors[i], 20.0, Color(1.0, 0.80, 0.38), lamp_val * night_air * flick * 0.92)

	# 2b. Subtle rising 1px forge hearth sparks + wind-bent chimney smoke plume (crisper pale steam in freezing cold!)
	var hearth_on := float(sched.forge_hearth)
	if forge_anchor.x > 0.0 and hearth_on > 0.35 and rain_rate < 1.5:
		var cold_steam := clampf((6.0 - temperature) / 10.0, 0.0, 1.0)
		var smoke_alpha_base := (0.20 + 0.16 * cold_steam) * (1.0 - clampf(rain_rate * 0.45, 0.0, 0.65))
		var smoke_col := Color(0.84, 0.86, 0.88).lerp(Color(0.95, 0.98, 1.0), cold_steam * 0.72)
		if night_air > 0.15:
			smoke_col = smoke_col.lerp(Color(0.46, 0.52, 0.62), night_air * 0.55)
		var puff_n := 5 if cold_steam > 0.35 else 4
		for pi in range(puff_n):
			var cyc := fposmod((t if motion_enabled else 0.45) * 0.22 + float(pi) / float(puff_n), 1.0)
			var drift_x := wind * cyc * cyc * 34.0 + sin(cyc * 5.2 + float(pi) * 1.6) * 2.2
			var px := roundf(forge_anchor.x + drift_x - 1.0)
			var py := roundf(forge_anchor.y - 8.0 - cyc * (18.0 + cold_steam * 6.0))
			var pa := sin(cyc * PI) * smoke_alpha_base
			var pw := 3.0 if cyc < 0.45 else 4.0
			var ph := 2.0 if cyc < 0.55 else 3.0
			if pa > 0.03:
				draw_rect(Rect2(px, py, pw, ph), Color(smoke_col.r, smoke_col.g, smoke_col.b, pa))
	if forge_anchor.x > 0.0 and hearth_on > 0.35 and rain_rate < 1.2:
		var spark_vis := smoothstep(0.35, 0.85, hearth_on) * (0.65 + 0.35 * night_air)
		for i in range(4):
			var cyc := fposmod(t * (0.55 + float(i) * 0.13) + float(i) * 0.27, 1.0)
			var sx := forge_anchor.x + (float(i) - 1.5) * 3.8 + sin(t * 4.5 + float(i) * 2.1) * 2.2 + wind * cyc * 9.0
			var sy := forge_anchor.y - cyc * (12.0 + float(i % 2) * 5.0)
			var sa := sin(cyc * PI) * spark_vis
			if sa > 0.08:
				var scol := Color(1.0, 0.78, 0.32, sa) if cyc < 0.55 else Color(0.95, 0.42, 0.14, sa * 0.85)
				draw_rect(Rect2(roundf(sx), roundf(sy), 1.0, 1.0), scol)

	# 3. Drifting summer-night fireflies (夏夜萤火虫) synchronized with Calendar.phenomena_at!
	var ff_vis := clampf(phenomena.w, 0.0, 1.0)
	if ff_vis <= 0.0 and season == 1 and daylight.x >= 0.45 and rain_rate < 0.06 and storm.y < 0.05 and absf(wind) < 0.55:
		ff_vis = smoothstep(0.45, 0.75, daylight.x) * (1.0 - clampf(absf(wind) * 1.5, 0.0, 0.8))
	if ff_vis > 0.04:
		for f in _fireflies:
			var ph: float = float(f.phase)
			var sp: float = float(f.speed)
			var pulse := pow(maxf(0.0, 0.5 + 0.5 * sin(t * (1.8 + sp) + ph)), 2.2)
			if pulse < 0.08:
				continue
			var fx := float(f.u) * size.x + sin(t * 0.65 * sp + ph) * 14.0 + wind * 8.0
			var fy := float(f.v) * size.y + cos(t * 0.95 * sp + ph * 1.3) * 6.0
			var pos := Vector2(roundf(fx), roundf(fy))
			var glow_a := pulse * ff_vis
			draw_circle(pos + Vector2(0.5, 0.5), 4.0, Color(0.84, 0.98, 0.44, glow_a * 0.22))
			draw_rect(Rect2(pos, Vector2(1.5, 1.5)), Color(0.95, 1.0, 0.68, glow_a * 0.92))

	# 3b. Subtle hoarfrost micro-crystal glints along facility eaves & sunlit golden rain threads in sunshower
	if facades_ready and frost > 0.25 and not facility_layouts.is_empty():
		var f_vis := smoothstep(0.25, 0.85, frost)
		var fi := 0
		for fk in facility_layouts.keys():
			var fl: Dictionary = facility_layouts[fk]
			var fr: Rect2 = fl.get("rect", Rect2())
			var ey: float = float(fl.get("eave_y", fr.position.y + fr.size.y * 0.55))
			if fr.size.x < 12.0:
				continue
			for k in 3:
				var u := 0.22 + float(k) * 0.28
				var sx := roundf(fr.position.x + fr.size.x * u)
				var sy := roundf(ey - 1.0 + float((fi + k) % 2))
				var twk := (0.45 + 0.55 * sin(t * (2.6 + float(k) * 0.7) + float(fi * 3 + k) * 1.9)) if motion_enabled else 0.72
				if twk > 0.50:
					draw_rect(Rect2(sx, sy, 1.5, 1.5), Color(0.88, 0.97, 1.0, f_vis * twk * 0.78))
			fi += 1
	if weather_id == 15 and daylight.x < 0.52 and rain_rate > 0.15:
		var gold_a := (1.0 - smoothstep(0.26, 0.52, daylight.x)) * clampf(rain_rate * 0.45, 0.14, 0.36)
		var slant := wind * 10.0 + 4.0
		for ri in 12:
			var rx := fposmod(sin(float(ri) * 53.1 + 1.9) * 43758.5, 1.0) * size.x
			var ry := 34.0 + fposmod(sin(float(ri) * 29.7 + 4.1) * 19381.4 + t * 1.35, 1.0) * maxf(10.0, size.y - 44.0)
			draw_line(Vector2(rx, ry), Vector2(rx + slant * 0.4, ry + 8.0), Color(1.0, 0.92, 0.62, gold_a), 1.0)

	# 4. Festivals, Special Events & 24-Solar-Term Micro-Decorations (桌面营地条装扮联动)
	_draw_occasion_decor(t, night_air, plaque_lamp)
	# 5. Interactive HQ eave Teru Teru Bozu (晴天娃娃) prayer charm
	_draw_teru_teru_bozu(t, night_air)


func _draw_teru_teru_bozu(t: float, night_air: float) -> void:
	var anchor := _teru_anchor()
	if anchor.x < 0.0:
		teru_hit_rect = Rect2()
		return
	var hx := anchor.x
	var hy := anchor.y
	teru_hit_rect = Rect2(hx - 10.0, hy - 3.0, 20.0, 22.0)
	var sway := ((sin(t * 2.3 + 0.8) * (0.9 + absf(wind) * 1.8) + wind * 2.0 + _teru_swing) if motion_enabled else 0.0)
	var hook_c := Color("e6c278") if prayer_hovered else Color("a88648")
	draw_rect(Rect2(hx - 1.0, hy, 2.0, 2.0), hook_c)

	if prayer_mode.is_empty():
		if prayer_hovered:
			_draw_soft_halo(Vector2(hx, hy + 5.0), 8.0, Color("f5e4b8"), 0.42)
			draw_line(Vector2(hx, hy + 2.0), Vector2(hx + sway * 0.3, hy + 6.0), Color(0.95, 0.90, 0.80, 0.65), 1.0)
			draw_rect(Rect2(roundf(hx - 2.0 + sway * 0.3), hy + 6.0, 4.0, 4.0), Color(0.98, 0.95, 0.88, 0.45))
		return

	var p_col := _tint_env(Color("faf4e6"))
	var p_sh := _tint_env(Color("dcd2bc"))
	var rib_col := _tint_env(Color("c94234") if prayer_mode == "sunny" else Color("436b99"))
	var bx := roundf(hx + sway * 0.55)
	var by := hy + 4.0
	draw_line(Vector2(hx, hy + 1.5), Vector2(bx, by), Color(0.92, 0.88, 0.78, 0.78), 1.0)
	if prayer_hovered or night_air > 0.25:
		var glow_c := Color("ffdfa0") if prayer_mode == "sunny" else Color("98c4f0")
		_draw_soft_halo(Vector2(bx, by + 5.0), 9.5 if prayer_hovered else 7.0, glow_c, 0.48 if prayer_hovered else 0.24 * night_air)

	if prayer_mode == "sunny":
		# Upright Teru Teru Bozu (正挂祈晴)
		draw_rect(Rect2(bx - 2.5, by, 5.0, 4.0), INK)
		draw_rect(Rect2(bx - 2.0, by + 0.5, 4.0, 3.0), p_col)
		draw_rect(Rect2(bx - 1.0, by + 1.5, 1.0, 1.0), INK)
		draw_rect(Rect2(bx + 0.5, by + 1.5, 1.0, 1.0), INK)
		draw_rect(Rect2(bx - 2.0, by + 4.0, 4.0, 1.2), rib_col)
		var hem_x := roundf(hx + sway * 0.85)
		draw_rect(Rect2(hem_x - 3.0, by + 5.0, 6.0, 4.5), p_col)
		draw_rect(Rect2(hem_x - 3.0, by + 8.5, 2.0, 1.2), p_sh)
		draw_rect(Rect2(hem_x + 1.0, by + 8.5, 2.0, 1.2), p_sh)
	else:
		# Upside-down rain prayer doll (倒挂祈雨)
		draw_rect(Rect2(bx - 3.0, by, 6.0, 4.5), p_col)
		draw_rect(Rect2(bx - 3.0, by, 2.0, 1.2), p_sh)
		draw_rect(Rect2(bx + 1.0, by, 2.0, 1.2), p_sh)
		draw_rect(Rect2(bx - 2.0, by + 4.5, 4.0, 1.2), rib_col)
		var hd_x := roundf(hx + sway * 0.85)
		draw_rect(Rect2(hd_x - 2.5, by + 5.5, 5.0, 4.0), INK)
		draw_rect(Rect2(hd_x - 2.0, by + 6.0, 4.0, 3.0), p_col)
		draw_rect(Rect2(hd_x - 1.0, by + 7.5, 1.0, 1.0), INK)
		draw_rect(Rect2(hd_x + 0.5, by + 7.5, 1.0, 1.0), INK)


func _tint_env(col: Color) -> Color:
	var n := clampf(daylight.x, 0.0, 1.0)
	var tw := clampf(daylight.y, 0.0, 1.0)
	var c := col.lerp(col * Color(1.06, 0.86, 0.74), tw * 0.42)
	c = c.lerp(c * Color(0.45, 0.54, 0.74), n * 0.68)
	c.a = col.a
	return c


func _draw_pixel_fireworks(t: float, night_air: float, palette: Array[Color], seed_offset: int) -> void:
	if night_air < 0.14 or rain_rate > 1.5:
		return
	var vis := smoothstep(0.14, 0.52, night_air)
	for bi in 3:
		var cyc := fposmod(t * 0.42 + float(bi) * 0.34 + float(seed_offset) * 0.11, 1.0) if motion_enabled else (0.38 + float(bi) * 0.16)
		var cx := size.x * (0.18 + float(bi) * 0.31 + sin(float(bi + seed_offset) * 5.7) * 0.05)
		var cy := size.y * (0.14 + float(bi % 2) * 0.11)
		var col: Color = palette[(bi + seed_offset) % palette.size()]
		var core_c := Color(1.0, 0.98, 0.88)
		if cyc < 0.24:
			var rise := cyc / 0.24
			var ry := lerpf(size.y * 0.52, cy, rise)
			draw_rect(Rect2(roundf(cx), roundf(ry), 1.5, 2.5), Color(1.0, 0.88, 0.52, vis * 0.85))
		else:
			var burst := (cyc - 0.24) / 0.76
			var fade := (1.0 - smoothstep(0.45, 1.0, burst)) * vis
			if fade <= 0.03:
				continue
			var rad := burst * 16.0
			_draw_soft_halo(Vector2(cx, cy), rad * 1.15, col, fade * 0.35)
			for ray in 10:
				var ang := TAU * float(ray) / 10.0 + float(bi) * 0.28
				var px := cx + cos(ang) * rad
				var py := cy + sin(ang) * rad + burst * burst * 5.0
				var dot_c := core_c.lerp(col, clampf(burst * 1.6, 0.0, 1.0))
				dot_c.a = fade
				draw_rect(Rect2(roundf(px), roundf(py), 2.0, 2.0), dot_c)
				if burst > 0.18:
					var px2 := cx + cos(ang) * (rad * 0.58)
					var py2 := cy + sin(ang) * (rad * 0.58) + burst * burst * 3.0
					draw_rect(Rect2(roundf(px2), roundf(py2), 1.0, 1.0), Color(col.r, col.g, col.b, fade * 0.65))


func _draw_garland(y_top: float, x0: float, x1: float, colors: Array[Color], glow: bool, t: float) -> void:
	if x1 - x0 < 16.0 or colors.is_empty():
		return
	var segs := maxi(5, int((x1 - x0) / 10.0))
	var prev := Vector2(x0, y_top)
	for i in range(1, segs + 1):
		var u := float(i) / float(segs)
		var sag := sin(u * PI) * 4.5
		var cur := Vector2(lerpf(x0, x1, u), y_top + sag)
		draw_line(prev, cur, Color(0.16, 0.12, 0.09, 0.72), 1.0)
		prev = cur
		if i < segs:
			var c: Color = colors[i % colors.size()]
			var twk := (0.72 + 0.28 * sin(t * 4.2 + float(i) * 1.7)) if motion_enabled else 0.92
			if glow:
				_draw_soft_halo(cur + Vector2(0.0, 2.0), 6.5, c, (0.45 + 0.45 * daylight.x) * twk)
			draw_rect(Rect2(roundf(cur.x - 1.5), roundf(cur.y + 0.5), 3.0, 3.5), INK)
			draw_rect(Rect2(roundf(cur.x - 1.0), roundf(cur.y + 1.0), 2.0, 2.5), Color(c.r, c.g, c.b, 0.95) if glow else _tint_env(c))


func _draw_occasion_decor(t: float, night_air: float, plaque_lamp: float) -> void:
	wind_chime_rect = Rect2()
	if not facades_ready: return
	var occ := active_occasion()
	var has_hq := not hq_pack.is_empty() and hq_rect.size.x > 12.0
	var ground_y := hq_rect.end.y - 3.0 if has_hq else size.y * 0.84
	var hq_l := hq_rect.position.x if has_hq else size.x * 0.44
	var hq_eave_y := hq_rect.position.y + hq_rect.size.y * 0.58 if has_hq else size.y * 0.54
	var sway := (sin(t * 2.5) * 1.4 + wind * 2.5) if motion_enabled else (wind * 1.5)

	# 0. 4-Tier Camp Growth & Achievement Courtyard Ornaments (always visible alongside daily or festival dress)
	if growth_tier > 0:
		LivingFx.draw_dock_growth_ornaments(self, {
			"facilities": facility_layouts, "daylight": daylight,
			"night_air": night_air, "season": season, "sway": sway,
		}, growth_tier)

	# A & B. All 12 Major Festivals & Special Events rendered via bespoke multi-zone FestivalDecor!
	if not decor_enabled:
		return
	if not occ.is_empty():
		var ctx := {
			"occ": GameCatalogView.occasion_art_id(occ),
			"size": size,
			"t": t,
			"motion": motion_enabled,
			"daylight": daylight,
			"night_air": night_air,
			"plaque_lamp": plaque_lamp,
			"wind": wind,
			"rain_rate": rain_rate,
			"sway": sway,
			"hq_rect": hq_rect,
			"facilities": facility_layouts,
			"lamps": streetlamp_anchors,
			"plaques": plaque_anchors,
		}
		FestivalDecor.draw_occasion(self, ctx)
		if is_celebrating():
			FestivalDecor.draw_celebration_burst(self, ctx, _celebration_occ, _celebration_elapsed / _celebration_duration)
		return
	if is_celebrating():
		var burst_ctx := {"size": size, "motion": motion_enabled, "facilities": facility_layouts}
		FestivalDecor.draw_celebration_burst(self, burst_ctx, _celebration_occ, _celebration_elapsed / _celebration_duration)

	# C. 24 Solar-Term Subtle Micro-Decorations (when no major festival/event overrides)
	match term_decor:
		"kite":
			if daylight.x < 0.48 and rain_rate < 0.15:
				for ki in 2:
					var kx := size.x * (0.28 + float(ki) * 0.42) + sin(t * 1.4 + float(ki) * 2.1) * 8.0 + wind * 10.0
					var ky := size.y * (0.16 + float(ki) * 0.08) + cos(t * 1.9 + float(ki)) * 3.0
					var kc := Color("d95342") if ki == 0 else Color("538eb8")
					draw_line(Vector2(kx, ky + 3.0), Vector2(kx - 4.0, ky + 14.0), Color(0.92, 0.88, 0.78, 0.45), 1.0)
					draw_colored_polygon(PackedVector2Array([
						Vector2(kx, ky - 3.5), Vector2(kx + 3.0, ky), Vector2(kx, ky + 3.5), Vector2(kx - 3.0, ky)
					]), _tint_env(kc))
					draw_rect(Rect2(roundf(kx - 0.5), roundf(ky - 0.5), 1.0, 1.0), _tint_env(Color("faf2de")))
		"plum":
			var px := roundf(clampf(hq_l - 6.0, 14.0, size.x - 14.0))
			draw_line(Vector2(px, ground_y), Vector2(px + 2.0, ground_y - 9.0), _tint_env(Color("523a29")), 1.0)
			draw_rect(Rect2(px, ground_y - 10.0, 2.0, 2.0), _tint_env(Color("de6f84")))
			draw_rect(Rect2(px + 2.0, ground_y - 8.0, 2.0, 2.0), _tint_env(Color("f2a8b8")))
		"wind_chime":
			var wx := roundf(hq_l + 8.0)
			var wy := roundf(hq_eave_y + 1.0)
			wind_chime_rect = Rect2(wx - 8.0, wy - 2.0, 16.0, 16.0)
			var c_sway := sway + _chime_swing
			draw_line(Vector2(wx, wy), Vector2(wx + c_sway * 0.35, wy + 3.0), INK, 1.0)
			draw_rect(Rect2(roundf(wx - 1.5 + c_sway * 0.35), wy + 3.0, 3.0, 2.5), _tint_env(Color("78c4d4")))
			draw_rect(Rect2(roundf(wx - 0.5 + c_sway * 0.7), wy + 6.0, 1.5, 4.0), _tint_env(Color("d95545")))
		"persimmon":
			for pi in 3:
				var px := roundf(hq_l + 8.0 + float(pi) * 5.0)
				var py := roundf(hq_eave_y + 1.0)
				draw_line(Vector2(px, py), Vector2(px, py + 7.0), Color(0.32, 0.24, 0.16, 0.65), 1.0)
				draw_rect(Rect2(px - 1.0, py + 2.0, 2.0, 2.0), _tint_env(Color("e0722b")))
				draw_rect(Rect2(px - 1.0, py + 5.0, 2.0, 2.0), _tint_env(Color("cf5c24")))
		"brazier", "yuzu_hearth":
			var bx := roundf(clampf(hq_l - 8.0, 16.0, size.x - 16.0))
			var by := roundf(ground_y)
			_draw_soft_halo(Vector2(bx, by - 3.0), 7.5, Color("ff8e36"), 0.35 + 0.45 * night_air)
			draw_rect(Rect2(bx - 2.5, by - 3.0, 5.0, 3.0), INK)
			draw_rect(Rect2(bx - 1.5, by - 3.5, 3.0, 1.5), Color("ff9236"))
			if term_decor == "yuzu_hearth":
				var sc := fposmod(t * 0.42, 1.0)
				draw_rect(Rect2(roundf(bx + sin(t * 2.0) * 1.5), roundf(by - 6.0 - sc * 7.0), 1.5, 1.5), Color(0.98, 0.94, 0.72, (1.0 - sc) * 0.55))
