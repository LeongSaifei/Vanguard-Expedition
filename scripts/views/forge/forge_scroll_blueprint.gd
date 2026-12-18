class_name ForgeScrollBlueprint
extends RefCounted
## Illustrated Edo forge-master blueprint renderer & 5-stage carved hanko seal track
## for the right-hand fold of ScrollTable (工坊技艺 · 百炼秘传器谱).

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const InteriorArt = preload("res://scripts/views/forge/forge_interior_art.gd")
const WeaponForgeArt = preload("res://scripts/views/forge/weapon_forge_art.gd")
const ForgeCloseupBase = preload("res://scripts/views/forge/forge_closeup_base.gd")

static var STAGE_CHARS: PackedStringArray = GameText.forge_ui("forge_scroll.stage_chars").split(",")
const STAGE_TILTS := [-0.055, 0.042, -0.036, 0.048, 0.0]
const DOCTRINE_TITLE_KEYS := {
	"smelting": "forge_scroll.title_smelting",
}
const DOCTRINE_ACCENTS := {
	"smelting": Color("cf6c22"),
}
const SEAL_CENTERS_X := [56.0, 143.0, 230.0, 317.0, 404.0]
const SEAL_CENTER_Y := 262.0


static func seal_center(stage_idx: int) -> Vector2:
	var idx := clampi(stage_idx, 0, SEAL_CENTERS_X.size() - 1)
	return Vector2(SEAL_CENTERS_X[idx], SEAL_CENTER_Y)


static func next_seal_rect(lv: int, max_lv: int) -> Rect2:
	if lv < 0 or lv >= max_lv:
		return Rect2()
	var c := seal_center(lv)
	return Rect2(c - Vector2(28.0, 28.0), Vector2(56.0, 56.0))


static func draw_blueprint_fold(canvas: Control, doc: Dictionary, can_research: bool, clock: float, motion_enabled: bool, seal_hovered: bool) -> void:
	if doc.is_empty():
		return
	var w := canvas.size.x
	var did := String(doc.get("id", "smelting"))
	var nm := String(doc.get("name", ""))
	var subtitle := String(doc.get("subtitle", ""))
	var lv := int(doc.get("level", 0))
	var max_lv := int(doc.get("max_level", 5))
	var sum_t := String(doc.get("summary", ""))
	var next_t := String(doc.get("next_summary", ""))
	var accent: Color = DOCTRINE_ACCENTS.get(did, Color("b83a24"))
	var title_key: String = String(DOCTRINE_TITLE_KEYS.get(did, ""))
	var scroll_title: String = GameText.forge_ui(title_key) if not title_key.is_empty() else nm

	var fh := Typography.HEADING
	var fc := Typography.CAPTION
	var t_anim := clock if motion_enabled else 0.0

	# 1. Header Cartouche (y=0..44)
	canvas.draw_rect(Rect2(6.0, 6.0, 4.0, 28.0), accent)
	if fh != null:
		var tw := Typography.draw_text(canvas, fh, Vector2(18.0, 26.0), scroll_title, 17, UI.INK)
		if fc != null and not subtitle.is_empty():
			var sub_x := 18.0 + tw + 12.0
			var sub_clamped := ForgeCloseupBase.clamp_text_width(fc, subtitle, 11, maxf(60.0, w - sub_x - 86.0))
			Typography.draw_text(canvas, fc, Vector2(sub_x, 25.0), sub_clamped, 11, Color("6e563f"))
	# Right-aligned traditional grade seal badge (borderless raised seal slip)
	var grade_txt := GameText.forge_ui("forge_scroll.grade_unopened") if lv <= 0 else (GameText.forge_ui("forge_scroll.grade_max") if lv >= max_lv else (GameText.forge_ui("forge_scroll.grade_stage") % STAGE_CHARS[clampi(lv - 1, 0, 4)]))
	var badge_r := Rect2(w - 74.0, 7.0, 66.0, 24.0)
	canvas.draw_rect(Rect2(badge_r.position + Vector2(0.0, 2.0), badge_r.size), Color(0.18, 0.08, 0.04, 0.16))
	canvas.draw_rect(badge_r, accent if lv > 0 else Color("5c4a38", 0.22))
	canvas.draw_rect(Rect2(badge_r.position.x + 2.0, badge_r.position.y, badge_r.size.x - 4.0, 1.5), Color(1.0, 0.96, 0.86, 0.34 if lv > 0 else 0.18))
	if fc != null:
		var gsz := Typography.text_size(fc, grade_txt, 11)
		Typography.draw_text(canvas, fc, Vector2(roundf(badge_r.get_center().x - gsz.x * 0.5), badge_r.get_center().y + 4.0), grade_txt, 11, Color("faf0d8") if lv > 0 else Color("5e4b38"))
	canvas.draw_rect(Rect2(6.0, 40.0, w - 12.0, 1.5), Color(0.56, 0.34, 0.20, 0.32))

	# 2. Illustrated Woodblock Blueprint Frame (Rect2(6, 48, w - 12, 168))
	var bp := Rect2(6.0, 48.0, w - 12.0, 168.0)
	canvas.draw_rect(bp, Color("eadec4", 0.94))
	# Subtle antique drafting grid lines
	for gx in range(int(bp.position.x) + 28, int(bp.end.x), 28):
		canvas.draw_line(Vector2(float(gx), bp.position.y + 4.0), Vector2(float(gx), bp.end.y - 4.0), Color(0.38, 0.28, 0.18, 0.08), 1.0)
	for gy in range(int(bp.position.y) + 28, int(bp.end.y), 28):
		canvas.draw_line(Vector2(bp.position.x + 4.0, float(gy)), Vector2(bp.end.x - 4.0, float(gy)), Color(0.38, 0.28, 0.18, 0.08), 1.0)
	# Double woodblock corner brackets
	_draw_corner_brackets(canvas, bp, Color(accent.r, accent.g, accent.b, 0.55), 11.0)
	# Warm focal halo intensifying with level
	var center := bp.get_center()
	var halo_a := 0.12 + float(lv) * 0.055 + (sin(t_anim * 2.2) * 0.03 if motion_enabled else 0.0)
	ShopCraftChrome.draw_soft_glow(canvas, center, 92.0 + float(lv) * 10.0, Color(accent.r, accent.g, accent.b, halo_a))

	match did:
		"smelting":
			_draw_smelting_diagram(canvas, bp, lv, max_lv, t_anim)

	# Quiet traditional seal watermark in blueprint corner
	if fc != null:
		var wm := GameText.forge_ui("forge_scroll.watermark")
		var wmsz := Typography.text_size(fc, wm, 11)
		var wm_r := Rect2(bp.end.x - wmsz.x - 16.0, bp.end.y - 22.0, wmsz.x + 10.0, 16.0)
		canvas.draw_rect(wm_r, Color("a83223", 0.14))
		Typography.draw_text(canvas, fc, Vector2(wm_r.position.x + 5.0, wm_r.end.y - 4.0), wm, 11, Color("9c2e20", 0.72))

	# 3. Five-Stage Carved Hanko Seal Track (y=224..298)
	var track_y := SEAL_CENTER_Y
	canvas.draw_line(Vector2(SEAL_CENTERS_X[0], track_y), Vector2(SEAL_CENTERS_X[4], track_y), Color(0.32, 0.22, 0.15, 0.28), 2.0)
	if lv > 1:
		var prog_end: float = float(SEAL_CENTERS_X[mini(lv - 1, 4)])
		canvas.draw_line(Vector2(SEAL_CENTERS_X[0], track_y), Vector2(prog_end, track_y), Color("b83422", 0.78), 2.5)
	for i in range(5):
		var sc := Vector2(SEAL_CENTERS_X[i], track_y)
		var ch: String = STAGE_CHARS[i]
		var stamped := i < lv
		var is_next := (i == lv) and (lv < max_lv)
		if stamped:
			_draw_hanko_seal(canvas, sc, ch, STAGE_TILTS[i], 21.0, Color("b53122"))
		elif is_next:
			var pulse := 0.5 + 0.5 * sin(t_anim * 3.8)
			var box_r := Rect2(sc - Vector2(21.0, 21.0), Vector2(42.0, 42.0))
			if can_research:
				ShopCraftChrome.draw_soft_glow(canvas, sc, 34.0, Color(0.88, 0.28, 0.18, lerpf(0.16, 0.36, pulse) + (0.14 if seal_hovered else 0.0)))
			var fill_c := Color("f7e4c8", 0.85 if seal_hovered else 0.55) if can_research else Color("dfd2b8", 0.45)
			canvas.draw_rect(box_r, fill_c)
			var edge_c := Color("b83422", lerpf(0.55, 0.96, pulse) if can_research else 0.38)
			_draw_dashed_rect(canvas, box_r, edge_c, 6.0, 1.8)
			if fh != null:
				var csz := Typography.text_size(fh, ch, 15)
				var tc := Color("a83223", 0.88 if can_research else 0.48)
				Typography.draw_text(canvas, fh, Vector2(roundf(sc.x - csz.x * 0.5), sc.y + 6.0), ch, 15, tc)
			if fc != null and can_research:
				var cue := GameText.forge_ui("forge_scroll.seal_click") if seal_hovered else GameText.forge_ui("forge_scroll.seal_ready")
				var cuesz := Typography.text_size(fc, cue, 11)
				Typography.draw_text(canvas, fc, Vector2(roundf(sc.x - cuesz.x * 0.5), sc.y + 34.0), cue, 11, Color("a83223") if seal_hovered else Color("7d4932"))
		else:
			# Recessed future seal slot (borderless inner shadow + subtle bottom paper rim)
			var box_r := Rect2(sc - Vector2(18.0, 18.0), Vector2(36.0, 36.0))
			canvas.draw_rect(box_r, Color("dfd2b6", 0.72))
			canvas.draw_rect(Rect2(box_r.position.x, box_r.position.y, box_r.size.x, 1.5), Color(0.28, 0.20, 0.12, 0.18))
			canvas.draw_rect(Rect2(box_r.position.x, box_r.end.y - 1.0, box_r.size.x, 1.0), Color(1.0, 0.98, 0.92, 0.45))
			if fc != null:
				var csz := Typography.text_size(fc, ch, 13)
				Typography.draw_text(canvas, fc, Vector2(roundf(sc.x - csz.x * 0.5), sc.y + 5.0), ch, 13, Color("8a765e", 0.65))

	# 4. Current -> Next Effect Comparison Ledger (y=306..378)
	var lr := Rect2(6.0, 306.0, w - 12.0, 72.0)
	canvas.draw_rect(lr, Color("f6eedc", 0.90))
	canvas.draw_rect(Rect2(lr.position.x, lr.position.y, lr.size.x, 2.0), Color(accent.r, accent.g, accent.b, 0.45))
	canvas.draw_rect(Rect2(lr.position.x, lr.end.y - 1.5, lr.size.x, 1.5), Color(0.45, 0.32, 0.20, 0.22))
	if lv >= max_lv:
		if fc != null:
			var top_t := CopyFormat.join_meta([GameText.forge_ui("forge_scroll.mastered_left"), GameText.forge_ui("forge_scroll.mastered_right")])
			var tsz := Typography.text_size(fc, top_t, 12)
			Typography.draw_text(canvas, fc, Vector2(roundf(lr.get_center().x - tsz.x * 0.5), lr.position.y + 24.0), top_t, 12, Color("a83223"))
			var ssz := Typography.text_size(fc, sum_t, 12)
			Typography.draw_text(canvas, fc, Vector2(roundf(lr.get_center().x - ssz.x * 0.5), lr.position.y + 50.0), sum_t, 12, UI.INK)
	else:
		var mid_x := roundf(lr.get_center().x)
		# Left: Current stage
		if fc != null:
			Typography.draw_text(canvas, fc, Vector2(lr.position.x + 14.0, lr.position.y + 22.0), CopyFormat.join_meta([GameText.forge_ui("forge_scroll.stage_current"), CopyFormat.level(lv)]), 11, Color("735b43"))
			var s_disp := ForgeCloseupBase.clamp_text_width(fc, sum_t, 12, lr.size.x * 0.45 - 14.0)
			Typography.draw_text(canvas, fc, Vector2(lr.position.x + 14.0, lr.position.y + 49.0), s_disp, 12, UI.INK)
		# Center arrow
		canvas.draw_line(Vector2(mid_x - 10.0, lr.get_center().y), Vector2(mid_x + 8.0, lr.get_center().y), Color("b83a24", 0.80), 2.0)
		canvas.draw_line(Vector2(mid_x + 2.0, lr.get_center().y - 5.0), Vector2(mid_x + 8.0, lr.get_center().y), Color("b83a24", 0.80), 2.0)
		canvas.draw_line(Vector2(mid_x + 2.0, lr.get_center().y + 5.0), Vector2(mid_x + 8.0, lr.get_center().y), Color("b83a24", 0.80), 2.0)
		# Right: Next stage
		var rx := mid_x + 22.0
		if fc != null:
			Typography.draw_text(canvas, fc, Vector2(rx, lr.position.y + 22.0), CopyFormat.join_meta([GameText.forge_ui("forge_scroll.stage_next"), CopyFormat.level(lv + 1)]), 11, UI.GREEN)
			var n_disp := ForgeCloseupBase.clamp_text_width(fc, next_t, 12, lr.end.x - rx - 10.0)
			Typography.draw_text(canvas, fc, Vector2(rx, lr.position.y + 49.0), n_disp, 12, UI.GREEN)


static func _draw_tempering_diagram(canvas: Control, bp: Rect2, lv: int, max_lv: int, t: float) -> void:
	var c := bp.get_center()
	# Caliper measurement rule lines above & below the katana stand
	canvas.draw_line(Vector2(bp.position.x + 36.0, bp.position.y + 26.0), Vector2(bp.end.x - 36.0, bp.position.y + 26.0), Color(0.32, 0.23, 0.16, 0.35), 1.0)
	for tick_i in range(9):
		var tx := lerpf(bp.position.x + 48.0, bp.end.x - 48.0, float(tick_i) / 8.0)
		var th := 8.0 if tick_i % 2 == 0 else 4.0
		canvas.draw_line(Vector2(tx, bp.position.y + 26.0), Vector2(tx, bp.position.y + 26.0 + th), Color(0.32, 0.23, 0.16, 0.40), 1.0)
	# Actual pixel-art forged samurai blade from WEAPONS_ATLAS evolving by level tier (0..3) at exact 2x integer scale!
	var atlas: Texture2D = WeaponForgeArt.WEAPONS_ATLAS
	if atlas != null:
		var tier_row := clampi(lv - 1 if lv > 0 else 0, 0, 3)
		var src := Rect2(7.0 * 96.0, float(tier_row) * 56.0, 96.0, 56.0)
		var dst := Rect2(roundf(c.x - 96.0), roundf(bp.position.y + 24.0), 192.0, 112.0)
		canvas.draw_texture_rect_region(atlas, dst, src)
	# Subtle sumi-ink craft callout ticks flanking the katana
	var fc := Typography.CAPTION
	if fc != null:
		Typography.draw_text(canvas, fc, Vector2(bp.position.x + 22.0, c.y - 8.0), GameText.forge_ui("forge_scroll.temper_note_left"), 11, Color("6e563f", 0.78))
		Typography.draw_text(canvas, fc, Vector2(bp.end.x - 74.0, c.y - 8.0), GameText.forge_ui("forge_scroll.temper_note_right"), 11, Color("6e563f", 0.78))
	# Sumi-and-gold hamon (刃纹) temper wave running cleanly below the stand, extending brighter per level
	var wave_y := bp.end.y - 16.0
	var active_frac := clampf(float(lv) / float(maxi(1, max_lv)), 0.12, 1.0)
	var prev_pt := Vector2(bp.position.x + 42.0, wave_y)
	var steps := 36
	for s in range(1, steps + 1):
		var f := float(s) / float(steps)
		var wx := lerpf(bp.position.x + 42.0, bp.end.x - 42.0, f)
		var wy := wave_y - absf(sin(f * PI * 6.0 + t * 1.4)) * (6.0 + float(lv) * 1.1)
		var pt := Vector2(wx, wy)
		var col := Color("c94426", 0.85) if f <= active_frac else Color(0.42, 0.32, 0.24, 0.28)
		canvas.draw_line(prev_pt, pt, col, 2.0 if f <= active_frac else 1.2)
		prev_pt = pt
	# Subtle drifting quench sparks scaled by level
	for sp_i in range(lv + 2):
		var ph := fmod(t * 0.55 + float(sp_i) * 0.31, 1.0)
		var sx := c.x + sin(float(sp_i) * 2.1 + t * 0.9) * 95.0
		var sy := c.y + 18.0 - ph * 64.0
		var a := (1.0 - ph) * 0.72
		canvas.draw_rect(Rect2(roundf(sx), roundf(sy), 3.0, 3.0), Color(0.95, 0.48, 0.18, a))


static func _draw_smelting_diagram(canvas: Control, bp: Rect2, lv: int, _max_lv: int, t: float) -> void:
	var c := bp.get_center()
	# Dual rotating Tatara airflow rings
	canvas.draw_arc(c, 58.0, 0.0, TAU, 36, Color(0.36, 0.24, 0.16, 0.32), 1.5, true)
	canvas.draw_arc(c, 42.0, t * 0.5, t * 0.5 + PI * 1.45, 28, Color("cf6c22", 0.55), 2.0, true)
	# Central molten crucible hearth
	ShopCraftChrome.draw_soft_glow(canvas, c, 32.0 + float(lv) * 5.0, Color(1.0, 0.56, 0.18, 0.42))
	canvas.draw_circle(c, 22.0, Color("3b2416"))
	canvas.draw_circle(c, 16.0, Color("c84b1e"))
	canvas.draw_circle(c, 9.0 + float(lv) * 0.8, Color("ffd97d"))
	# 6 canonical material icons from ForgeWorkshop.SMELT_MATERIALS feeding into the crucible
	var mats: Array = GameCatalogView.forge_smelt_materials()
	for i in range(mats.size()):
		var ang := -PI * 0.5 + float(i) * (TAU / 6.0) + t * 0.12
		var pos := c + Vector2(cos(ang) * 124.0, sin(ang) * 52.0)
		var dir := (c - pos).normalized()
		canvas.draw_line(pos + dir * 18.0, c - dir * 28.0, Color("b85a22", 0.45 if i < lv + 1 else 0.18), 1.5)
		canvas.draw_circle(pos, 15.0, Color("f6eedc", 0.90))
		canvas.draw_arc(pos, 15.0, 0.0, TAU, 18, Color("8a5d36", 0.45), 1.2, true)
		var mtex: Texture2D = UIIcons.item_at(String(mats[i]), 24)
		if mtex != null:
			canvas.draw_texture_rect(mtex, Rect2(roundf(pos.x - 12.0), roundf(pos.y - 12.0), 24.0, 24.0), false)


static func _draw_engraving_diagram(canvas: Control, bp: Rect2, lv: int, _max_lv: int, t: float) -> void:
	var c := bp.get_center()
	# Sacred octagonal inscription mandala
	var pts := PackedVector2Array()
	for i in range(9):
		var a := float(i % 8) * (TAU / 8.0) + PI / 8.0 + t * 0.08
		pts.append(c + Vector2(cos(a) * 62.0, sin(a) * 62.0))
	canvas.draw_polyline(pts, Color("375e82", 0.48), 1.6, true)
	canvas.draw_arc(c, 46.0, 0.0, TAU, 32, Color("b83a24", 0.36 + float(lv) * 0.08), 1.5, true)
	# Level-lit engraved rune spokes
	for k in range(5):
		var ang := -PI * 0.5 + float(k) * (TAU / 5.0)
		var lit := k < lv
		var p1 := c + Vector2(cos(ang) * 20.0, sin(ang) * 20.0)
		var p2 := c + Vector2(cos(ang) * 44.0, sin(ang) * 44.0)
		canvas.draw_line(p1, p2, Color("c43b24", 0.85) if lit else Color(0.40, 0.32, 0.25, 0.25), 2.5 if lit else 1.2)
		canvas.draw_circle(p2, 4.0, Color("e6b84c") if lit else Color(0.45, 0.36, 0.28, 0.35))
	# Central carved seal medallion (exact 1:1 28px registered item icon)
	canvas.draw_circle(c, 22.0, Color("2e2018"))
	canvas.draw_arc(c, 22.0, 0.0, TAU, 24, Color("d4a44a", 0.85), 1.8, true)
	var center_ico: Texture2D = UIIcons.item_at(ForgeCloseupBase.inscription_icon_id("ironwall"), 28)
	if center_ico != null:
		canvas.draw_texture_rect(center_ico, Rect2(roundf(c.x - 14.0), roundf(c.y - 14.0), 28.0, 28.0), false)
	# 4 canonical cardinal inscription runes flanking the mandala (borderless raised parchment tiles, exact 1:1 24px icons)
	var kinds := ["gale", "farshot", "ember", "vow"]
	var offsets: Array[Vector2] = [Vector2(-132, -26), Vector2(132, -26), Vector2(-132, 26), Vector2(132, 26)]
	for i in range(4):
		var pos: Vector2 = c + offsets[i]
		canvas.draw_line(pos + Vector2(20.0 if offsets[i].x < 0 else -20.0, 0.0), c + Vector2(-64.0 if offsets[i].x < 0 else 64.0, offsets[i].y * 0.4), Color("375e82", 0.28), 1.2)
		var tr := Rect2(pos - Vector2(16.0, 16.0), Vector2(32.0, 32.0))
		canvas.draw_rect(Rect2(tr.position + Vector2(0.0, 2.0), tr.size), Color(0.18, 0.14, 0.10, 0.14))
		canvas.draw_rect(tr, Color("f7efdd", 0.94))
		canvas.draw_rect(Rect2(tr.position.x, tr.position.y, tr.size.x, 1.5), Color("375e82", 0.45))
		var itex: Texture2D = UIIcons.item_at(ForgeCloseupBase.inscription_icon_id(kinds[i]), 24)
		if itex != null:
			canvas.draw_texture_rect(itex, Rect2(roundf(pos.x - 12.0), roundf(pos.y - 12.0), 24.0, 24.0), false)


static func _draw_provisions_diagram(canvas: Control, bp: Rect2, lv: int, _max_lv: int, t: float) -> void:
	var c := bp.get_center() + Vector2(0.0, 14.0)
	# Hand-inked copper cauldron bowl & rim
	canvas.draw_arc(c, 36.0, 0.0, PI, 24, Color("7a3d24"), 4.0, true)
	canvas.draw_rect(Rect2(c.x - 36.0, c.y - 8.0, 72.0, 14.0), Color("8f4a2a"))
	canvas.draw_rect(Rect2(c.x - 32.0, c.y - 5.0, 64.0, 8.0), Color("4e8a4e", 0.85))
	canvas.draw_rect(Rect2(c.x - 40.0, c.y - 10.0, 80.0, 4.0), Color("c98142"))
	# Swirling herbal distillation vapor arcs above cauldron
	for v_i in range(3):
		var vx := c.x + (float(v_i) - 1.0) * 18.0
		var vy := c.y - 20.0 - float(v_i % 2) * 8.0 - (sin(t * 2.2 + float(v_i)) * 3.0)
		canvas.draw_arc(Vector2(vx, vy), 10.0 + float(lv) * 1.2, PI * 0.8, TAU * 0.85, 16, Color("4a7a4a", 0.45 + float(lv) * 0.08), 1.8, true)
	# 4 bespoke glazed ceramic oil vials from oil_bottles_atlas.png at exact 1:1 32x48 native pixel size!
	var xs := [-134.0, -76.0, 76.0, 134.0]
	var ys := [4.0, -32.0, -32.0, 4.0]
	for i in range(4):
		var pos := c + Vector2(xs[i], ys[i])
		canvas.draw_line(pos + Vector2(0.0, 22.0), c + Vector2(xs[i] * 0.22, -6.0), Color("4a7a4a", 0.30), 1.2)
		var btex: Texture2D = InteriorArt.oil_bottle_texture(i)
		if btex != null:
			canvas.draw_texture_rect(btex, Rect2(roundf(pos.x - 16.0), roundf(pos.y - 24.0), 32.0, 48.0), false)
	# Golden potency droplets beneath cauldron rim showing mastery level
	for d_i in range(5):
		var dx := c.x + (float(d_i) - 2.0) * 16.0
		var dy := c.y + 44.0
		canvas.draw_circle(Vector2(dx, dy), 4.0, Color("e6b84c") if d_i < lv else Color(0.45, 0.36, 0.28, 0.25))


static func _draw_hanko_seal(canvas: Control, center: Vector2, ch: String, angle: float, half_sz: float, col: Color) -> void:
	canvas.draw_set_transform(center, angle, Vector2.ONE)
	var r := Rect2(-half_sz, -half_sz, half_sz * 2.0, half_sz * 2.0)
	canvas.draw_rect(r, col)
	canvas.draw_rect(Rect2(r.position + Vector2(2.5, 2.5), r.size - Vector2(5.0, 5.0)), Color("faf0d8", 0.72), false, 1.4)
	var fh := Typography.HEADING
	if fh != null:
		var tsz := Typography.text_size(fh, ch, 17)
		Typography.draw_text(canvas, fh, Vector2(roundf(-tsz.x * 0.5), 6.5), ch, 17, Color("fbf2dc"))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_corner_brackets(canvas: Control, r: Rect2, col: Color, seg: float) -> void:
	canvas.draw_line(r.position, r.position + Vector2(seg, 0), col, 1.5)
	canvas.draw_line(r.position, r.position + Vector2(0, seg), col, 1.5)
	canvas.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x - seg, r.position.y), col, 1.5)
	canvas.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + seg), col, 1.5)
	canvas.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x + seg, r.end.y), col, 1.5)
	canvas.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - seg), col, 1.5)
	canvas.draw_line(r.end, r.end - Vector2(seg, 0), col, 1.5)
	canvas.draw_line(r.end, r.end - Vector2(0, seg), col, 1.5)


static func _draw_dashed_rect(canvas: Control, r: Rect2, col: Color, dash: float, width: float) -> void:
	var x := r.position.x
	while x < r.end.x:
		var nx := minf(r.end.x, x + dash)
		canvas.draw_line(Vector2(x, r.position.y), Vector2(nx, r.position.y), col, width)
		canvas.draw_line(Vector2(x, r.end.y), Vector2(nx, r.end.y), col, width)
		x += dash * 1.8
	var y := r.position.y
	while y < r.end.y:
		var ny := minf(r.end.y, y + dash)
		canvas.draw_line(Vector2(r.position.x, y), Vector2(r.position.x, ny), col, width)
		canvas.draw_line(Vector2(r.end.x, y), Vector2(r.end.x, ny), col, width)
		y += dash * 1.8


static func draw_wooden_hanko(btn: Button, label: String, can_research: bool, press_t: float, clock: float, motion_enabled: bool) -> void:
	var w := btn.size.x
	var h := btn.size.y
	var hov := btn.is_hovered() and can_research
	var press_dy := sin(press_t * PI) * 8.0 if press_t > 0.0 else (-3.0 if hov else 0.0)
	if hov:
		ShopCraftChrome.draw_soft_glow(btn, Vector2(w * 0.5, h * 0.52), 58.0, Color(0.95, 0.36, 0.22, 0.38))
	var bx := 14.0
	var bw := w - 28.0
	var by := 24.0 + press_dy
	var bh := 42.0
	# Drop shadow inside carved walnut seal rest
	btn.draw_rect(Rect2(bx + 2.0, by + 5.0, bw, bh), Color(0.04, 0.02, 0.01, 0.54))
	# Turned wooden handle knob ("印纽") cleanly seated inside the walnut rest
	var knob_r := Rect2(roundf(w * 0.5 - 22.0), by - 9.0, 44.0, 11.0)
	btn.draw_rect(knob_r, Color("b88844") if can_research else Color("544336"))
	btn.draw_rect(Rect2(knob_r.position + Vector2(3.0, 2.0), Vector2(knob_r.size.x - 6.0, 3.0)), Color("e8c47a") if can_research else Color("6e5a49"))
	# Braided vermilion silk tassel cord dangling from knob right side
	var sway := sin(clock * 2.6) * 2.0 if (motion_enabled and can_research) else 0.0
	var cord_start := Vector2(knob_r.end.x - 3.0, knob_r.position.y + 6.0)
	var cord_end := cord_start + Vector2(11.0 + sway, 19.0)
	btn.draw_line(cord_start, cord_end, Color("b83422") if can_research else Color("5c483c"), 2.2)
	btn.draw_circle(cord_end, 3.2, Color("d4a44a") if can_research else Color("6e5a49"))
	# Boxwood stamp body with cinnabar-dipped lower edge
	var body_r := Rect2(bx, by, bw, bh)
	var bg := Color("c4422f") if hov else (Color("a83223") if can_research else Color("4a382c"))
	btn.draw_rect(body_r, bg)
	btn.draw_rect(Rect2(body_r.position + Vector2(2.0, 2.0), Vector2(body_r.size.x - 4.0, 3.0)), Color(1.0, 0.88, 0.68, 0.36))
	btn.draw_rect(Rect2(body_r.position.x + 2.0, body_r.end.y - 5.0, body_r.size.x - 4.0, 5.0), Color(0.24, 0.05, 0.03, 0.46))
	btn.draw_rect(Rect2(body_r.position + Vector2(5.0, 5.0), body_r.size - Vector2(10.0, 12.0)), Color("f7e4c0", 0.36 if can_research else 0.14), false, 1.2)
	var fh := Typography.HEADING
	if fh != null:
		var lsz := Typography.text_size(fh, label, 14)
		Typography.draw_text(btn, fh, Vector2(roundf(body_r.get_center().x - lsz.x * 0.5), body_r.get_center().y + 4.5), label, 14, Color("fff3d4") if can_research else Color("9e8d7b"))
