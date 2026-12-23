class_name ForgeRosterWall
extends RefCounted
## Samurai Armory Lacquered Wooden Nameplate Wall ("兵阁悬札名牌墙") renderer
## & lightweight 16-bit hero sprite portrait cache for ForgeAnvilTable.

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const CharacterLibrary = preload("res://scripts/views/shared/characters/character_library.gd")
const ForgeCloseupBase = preload("res://scripts/views/forge/forge_closeup_base.gd")

const JOB_FALLBACK_VISUALS := {
	"knight": "Humans/Knight/Bulwark",
	"warden": "Humans/Knight/Commander",
	"ranger": "Humans/Ranger/Marksman",
	"cleric": "Humans/Knight/Paladin",
	"mage": "Humans/Warlock/Sorcerer",
	"rogue": "Humans/Assassin/Assassin",
	"spear": "Humans/Knight/Cavalry",
	"blade": "Humans/Samurai/Blademaster",
	"shadow": "Humans/Assassin/Rogue",
	"mystic": "Humans/Warlock/Evoker",
}
const JOB_ACCENTS := {
	"knight": Color("c97b3e"),
	"ranger": Color("6da352"),
	"cleric": Color("d9b252"),
	"mage": Color("8a6cc9"),
	"rogue": Color("c4545e"),
	"warden": Color("5486b5"),
}

static var _lib: RefCounted = null
static var _portrait_cache := {}
static var _cache_registered := false


static func clear_cache() -> void:
	_portrait_cache.clear()
	_lib = null


static func _ensure_lib() -> RefCounted:
	if not _cache_registered:
		_cache_registered = true
		preload("res://scripts/services/cache_registry.gd").register(clear_cache)
	if _lib == null:
		_lib = CharacterLibrary.new(true)
	return _lib


static func hero_portrait(visual_id: String, job_id: String) -> Dictionary:
	var vid := visual_id
	if vid.is_empty():
		var pool: Array = GameCatalogView.CHARACTERS_BY_JOB.get(job_id, [])
		if not pool.is_empty():
			vid = String(pool[0])
		else:
			vid = String(JOB_FALLBACK_VISUALS.get(job_id, "Humans/Knight/Bulwark"))
	if _portrait_cache.has(vid):
		return _portrait_cache[vid]
	var lib := _ensure_lib()
	if not lib.entries.has(vid):
		vid = String(JOB_FALLBACK_VISUALS.get(job_id, "Humans/Knight/Bulwark"))
		if _portrait_cache.has(vid):
			return _portrait_cache[vid]
	var frames: SpriteFrames = lib.idle_frames(vid, true)
	if frames == null:
		_portrait_cache[vid] = {}
		return {}
	var act: StringName = lib.default_action(vid)
	if act == &"" or not frames.has_animation(act) or frames.get_frame_count(act) <= 0:
		_portrait_cache[vid] = {}
		return {}
	var tex: Texture2D = frames.get_frame_texture(act, 0)
	var b: Rect2 = lib.bounds(vid, act)
	if not b.has_area() and tex != null:
		b = Rect2(Vector2.ZERO, tex.get_size())
	var entry := {"tex": tex, "region": b}
	_portrait_cache[vid] = entry
	return entry


static func _draw_sprite_in_alcove(canvas: Control, alcove: Rect2, visual_id: String, job_id: String, is_mine: bool, locked: bool) -> void:
	# Recessed dark-lacquer warrior portrait alcove with tatami ground shadow
	var bg := Color("e8dbc2") if (is_mine and not locked) else (Color("241811") if locked else Color("1c120b"))
	canvas.draw_rect(alcove, bg)
	canvas.draw_rect(Rect2(alcove.position.x, alcove.position.y, alcove.size.x, 2.0), Color(0.05, 0.03, 0.01, 0.55))
	canvas.draw_rect(Rect2(alcove.position.x, alcove.end.y - 1.5, alcove.size.x, 1.5), Color("d6b272", 0.25))
	var jc: Color = JOB_ACCENTS.get(job_id, Color("c9a252"))
	if not locked:
		ShopCraftChrome.draw_soft_glow(canvas, alcove.get_center() + Vector2(0.0, 2.0), alcove.size.x * 0.52, Color(jc.r, jc.g, jc.b, 0.24 if is_mine else 0.18))
	# Ground shadow ellipse
	var gy := alcove.end.y - 7.0
	canvas.draw_rect(Rect2(alcove.position.x + 10.0, gy, alcove.size.x - 20.0, 4.0), Color(0.06, 0.04, 0.02, 0.35 if is_mine else 0.55))
	var p := hero_portrait(visual_id, job_id)
	if p.is_empty():
		return
	var tex: Texture2D = p.tex
	var reg: Rect2 = p.region
	if tex == null or not reg.has_area():
		return
	var pad := 5.0
	var avail_w := maxf(8.0, alcove.size.x - pad * 2.0)
	var avail_h := maxf(8.0, alcove.size.y - 12.0)
	var raw_sc := minf(avail_w / reg.size.x, avail_h / reg.size.y)
	var sc := maxf(0.5, floorf(minf(raw_sc, 2.5) * 4.0) * 0.25)
	var dw := roundf(reg.size.x * sc)
	var dh := roundf(reg.size.y * sc)
	var dx := roundf(alcove.get_center().x - dw * 0.5)
	var dy := roundf(alcove.end.y - 6.0 - dh)
	var mod := Color(0.58, 0.54, 0.50, 0.72) if locked else Color.WHITE
	canvas.draw_texture_rect_region(tex, Rect2(dx, dy, dw, dh), reg, mod)


static func draw_armory_wall_frame(panel: Control) -> void:
	var s := panel.size
	# Warm overhead lantern wash inside the dark cedar armory frame
	ShopCraftChrome.draw_soft_glow(panel, Vector2(s.x * 0.5, 24.0), 340.0, Color(0.95, 0.68, 0.32, 0.09))
	# Subtle vertical timber wall planks
	for px in range(44, int(s.x) - 20, 68):
		panel.draw_line(Vector2(float(px), 6.0), Vector2(float(px), s.y - 6.0), Color(0.05, 0.03, 0.01, 0.28), 1.5)
	# Top & bottom lacquered cedar rails with inlaid gold trim
	panel.draw_rect(Rect2(4.0, 0.0, s.x - 8.0, 3.0), Color("d6b268", 0.72))
	panel.draw_rect(Rect2(4.0, s.y - 3.0, s.x - 8.0, 3.0), Color("8a6638", 0.50))
	# Header divider cedar crossbar
	panel.draw_rect(Rect2(14.0, 56.0, s.x - 28.0, 2.0), Color("d6b268", 0.32))
	panel.draw_rect(Rect2(14.0, 96.0, s.x - 28.0, 2.5), Color(0.05, 0.03, 0.01, 0.55))
	panel.draw_rect(Rect2(14.0, 98.5, s.x - 28.0, 1.5), Color("b8904e", 0.28))
	# 4 hammered brass corner L-brackets & rivets
	var bc := Color("c99c4a", 0.85)
	var seg := 18.0
	for corner in [
		[Vector2(2, 2), Vector2(1, 0), Vector2(0, 1)],
		[Vector2(s.x - 2, 2), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(2, s.y - 2), Vector2(1, 0), Vector2(0, -1)],
		[Vector2(s.x - 2, s.y - 2), Vector2(-1, 0), Vector2(0, -1)],
	]:
		var o: Vector2 = corner[0]
		var dx: Vector2 = corner[1]
		var dy: Vector2 = corner[2]
		panel.draw_line(o, o + dx * seg, bc, 3.0)
		panel.draw_line(o, o + dy * seg, bc, 3.0)
		panel.draw_circle(o + (dx + dy) * 7.5, 2.2, Color("f0cf7d"))


static func draw_inscription_signboard(ctrl: Control, item: Dictionary, match_n: int, total_n: int) -> void:
	var h := ctrl.size.y
	var kind := String(item.get("kind", "ironwall"))
	var lbl := String(item.get("label", ""))
	var tier := int(item.get("tier", 1))
	var accent := Color(String(item.get("accent", "c9963a")))
	# Left carved medallion housing active inscription pixel icon
	var mc := Vector2(20.0, h * 0.5)
	ShopCraftChrome.draw_soft_glow(ctrl, mc, 24.0, Color(accent.r, accent.g, accent.b, 0.34))
	ctrl.draw_circle(mc, 17.5, Color("1a100a"))
	ctrl.draw_arc(mc, 17.5, 0.0, TAU, 24, Color("d4a44a", 0.85), 1.6, true)
	var ico: Texture2D = UIIcons.item_at(ForgeCloseupBase.inscription_icon_id(kind), 26)
	if ico != null:
		ctrl.draw_texture_rect(ico, Rect2(roundf(mc.x - 13.0), roundf(mc.y - 13.0), 26.0, 26.0), false)
	for ti in range(3):
		ctrl.draw_rect(Rect2(mc.x - 9.0 + float(ti) * 7.0, mc.y + 11.0, 4.5, 4.5), Color("e8c062") if ti < tier else Color(0.45, 0.38, 0.30, 0.35))
	var fh := Typography.HEADING
	var fc := Typography.CAPTION
	var tx := 48.0
	if fh != null:
		var title := GameText.forge_ui("forge_wall.signboard_title") % lbl
		var tw := Typography.draw_text(ctrl, fh, Vector2(tx, h * 0.5 + 5.5), title, 16, Color("fbf0d6"))
		tx += tw + 14.0
	if fc != null:
		var tally := (GameText.forge_ui("forge_wall.tally_total") % total_n) if match_n == total_n else (GameText.forge_ui("forge_wall.tally_filtered") % [match_n, total_n])
		var tsz := Typography.text_size(fc, tally, 11)
		var pr := Rect2(tx, roundf(h * 0.5 - 10.0), tsz.x + 16.0, 20.0)
		ctrl.draw_rect(pr, Color("3c281a"))
		ctrl.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 1.5), Color("d4a44a", 0.45))
		Typography.draw_text(ctrl, fc, Vector2(pr.position.x + 8.0, pr.end.y - 5.5), tally, 11, Color("e6cb99"))


static func draw_squad_tag(btn: Button, key: String, label: String, active: bool) -> void:
	var w := btn.size.x
	var h := btn.size.y
	var hov := btn.is_hovered()
	var r := Rect2(0.0, 2.0, w, h - 4.0)
	var bg := Color("f6eedc") if active else (Color("4a3220") if hov else Color("332116"))
	btn.draw_rect(r, bg)
	var top_col := Color("d4a44a")
	if key == "team0":
		top_col = Color("c4442e")
	elif key == "team1":
		top_col = Color("4a7eb5")
	elif key == "free":
		top_col = Color("75b368")
	btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5 if active else 1.5), top_col if (active or key == "team0" or key == "team1") else Color("d6b272", 0.30))
	var tx_start := 8.0
	if key == "team0" or key == "team1":
		var btex: Texture2D = UIIcons.texture_at("expedition/team_banner_0" if key == "team0" else "expedition/team_banner_1", 16)
		if btex != null:
			btn.draw_texture_rect(btex, Rect2(5.0, roundf((h - 16.0) * 0.5), 16.0, 16.0), false)
			tx_start = 23.0
		else:
			btn.draw_rect(Rect2(7.0, roundf((h - 10.0) * 0.5), 4.0, 10.0), top_col)
			tx_start = 15.0
	var fc := Typography.CAPTION
	if fc != null:
		var tsz := Typography.text_size(fc, label, 11)
		var tx := roundf(tx_start + maxf(0.0, (w - tx_start - 6.0 - tsz.x) * 0.5)) if tx_start > 10.0 else roundf((w - tsz.x) * 0.5)
		Typography.draw_text(btn, fc, Vector2(tx, roundf(h * 0.5 + 4.0)), label, 11, UI.INK if active else (Color("fff2d4") if hov else Color("dfc79d")))


static func draw_job_tag(btn: Button, job_id: String, label: String, active: bool) -> void:
	var w := btn.size.x
	var h := btn.size.y
	var hov := btn.is_hovered()
	var r := Rect2(0.0, 2.0, w, h - 4.0)
	var bg := Color("f6eedc") if active else (Color("483020") if hov else Color("2f1f14"))
	btn.draw_rect(r, bg)
	var jc: Color = JOB_ACCENTS.get(job_id, Color("d4a44a"))
	btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5 if active else 1.5), jc if (active or not job_id.is_empty()) else Color("d4a44a", 0.35))
	var fc := Typography.CAPTION
	if not job_id.is_empty():
		# Crisp miniature color-coded job diamond crest
		var cx := 10.5
		var cy := h * 0.5
		var pts := PackedVector2Array([
			Vector2(cx, cy - 4.0), Vector2(cx + 4.0, cy), Vector2(cx, cy + 4.0), Vector2(cx - 4.0, cy)
		])
		btn.draw_colored_polygon(pts, jc)
		if fc != null:
			Typography.draw_text(btn, fc, Vector2(18.0, roundf(h * 0.5 + 4.0)), label, 11, UI.INK if active else (Color("fff2d4") if hov else Color("dfc79d")))
	elif fc != null:
		var tsz := Typography.text_size(fc, label, 11)
		Typography.draw_text(btn, fc, Vector2(roundf((w - tsz.x) * 0.5), roundf(h * 0.5 + 4.0)), label, 11, UI.INK if active else (Color("fff2d4") if hov else Color("dfc79d")))


static func draw_wall_plaque(btn: Button, target: Dictionary, selected_item: Dictionary, is_mine: bool, locked: bool, drag_over: bool, ht: float) -> void:
	var w := btn.size.x
	var h := btn.size.y
	var hero_name := String(target.get("name", ""))
	var job_id := String(target.get("job", ""))
	var visual_id := String(target.get("visual_id", ""))
	var lv := int(target.get("level", 1))
	var team_i := int(target.get("team", -1))
	var other_lbl := String(target.get("inscription_label", ""))
	var other_kind := String(target.get("inscription_kind", ""))
	var hov := btn.is_hovered() and not locked

	# 1. Overhead cedar rail & hanging brass peg + braided cord
	btn.draw_rect(Rect2(0.0, 2.0, w, 4.0), Color("160d08", 0.72))
	var peg_x := roundf(w * 0.5)
	var cord_c := Color("807265") if locked else (Color("e8b854") if (is_mine or drag_over) else (Color("c4442e") if team_i == 0 else (Color("4a7eb5") if team_i == 1 else Color("947858"))))
	btn.draw_line(Vector2(peg_x, 4.0), Vector2(peg_x, 15.0), cord_c, 2.4)
	btn.draw_circle(Vector2(peg_x, 4.5), 3.4, Color("d4a44a"))
	btn.draw_circle(Vector2(peg_x - 0.8, 3.8), 1.2, Color("fff0be"))

	# 2. Sculpted Wooden Plaque Body ("木札")
	var lift := 3.0 * ht
	var r := Rect2(3.0, 12.0 - lift, w - 6.0, h - 14.0)
	if is_mine and not locked:
		ShopCraftChrome.draw_soft_glow(btn, r.get_center(), 64.0, Color(0.88, 0.34, 0.20, 0.22))
	btn.draw_rect(Rect2(r.position + Vector2(0.0, 3.5), r.size), Color(0.04, 0.02, 0.01, 0.52))
	var bg := Color("302016") if locked else (Color("f7efdd") if (is_mine or drag_over) else Color("3b271a").lerp(Color("523724"), ht))
	btn.draw_rect(r, bg)
	# Subtle wooden notch hole at top-center of plaque
	btn.draw_circle(Vector2(peg_x, r.position.y + 4.5), 2.5, Color("1a100a", 0.70))
	# Squad lacquer left trim
	if team_i == 0 or team_i == 1:
		var tcol := Color("c4442e") if team_i == 0 else Color("4a7eb5")
		btn.draw_rect(Rect2(r.position.x, r.position.y, 4.5, r.size.y), tcol if not locked else Color("706358"))
	# Top lacquer / brass rim
	if is_mine and locked:
		btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5), Color("8f4a3c"))
	elif is_mine or drag_over:
		btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3.0), Color("b83e2b"))
	else:
		btn.draw_rect(Rect2(r.position.x + 2.0, r.position.y, r.size.x - 4.0, 1.5), Color("d6b272", lerpf(0.18, 0.48, ht)))

	# 3. Left Recessed Pixel Warrior Portrait Alcove (56 x 68)
	var alcove := Rect2(r.position.x + 10.0, r.position.y + 8.0, 56.0, r.size.y - 16.0)
	_draw_sprite_in_alcove(btn, alcove, visual_id, job_id, is_mine or drag_over, locked)

	# 4. Right Carved Info Stack
	var rx := alcove.end.x + 10.0
	var rw := r.end.x - rx - 8.0
	var fh := Typography.HEADING
	var fc := Typography.CAPTION
	# Row 1: Squad banner tag (or job tag) + Level right-aligned
	if fc != null:
		var tag_s := Glossary.team_name(team_i) if (team_i == 0 or team_i == 1) else Glossary.job_name(job_id)
		var tag_col := Color("c4442e") if team_i == 0 else (Color("5a8ec4") if team_i == 1 else (Color("7d6850") if (is_mine or drag_over) else Color("c4ab82")))
		if locked:
			tag_col = Color("857566")
		Typography.draw_text(btn, fc, Vector2(rx, r.position.y + 20.0), tag_s, 11, tag_col)
		if team_i == 0 or team_i == 1:
			var jname := Glossary.job_name(job_id)
			var tw0 := Typography.text_size(fc, tag_s, 11).x
			Typography.draw_text(btn, fc, Vector2(rx + tw0 + 6.0, r.position.y + 20.0), jname, 11, Color("7d6850") if (is_mine and not locked) or drag_over else Color("a89270"))
		var lv_w := Typography.level_width(lv, 11)
		var lv_x := r.end.x - lv_w - 8.0
		Typography.draw_level(btn, Vector2(roundf(lv_x), r.position.y + 20.0), lv, 11, Color("7d6850") if (is_mine and not locked) or drag_over else Color("bfa67e"))

	# Row 2: Warrior Name (bold 14px, width-clamped)
	if fh != null:
		var disp_name := ForgeCloseupBase.clamp_text_width(fh, hero_name, 14, rw)
		var ncol := Color("8a7865") if locked else (UI.INK if (is_mine or drag_over) else Color("f8edd4"))
		Typography.draw_text(btn, fh, Vector2(rx, r.position.y + 44.0), disp_name, 14, ncol)

	# Row 3: Carved Bottom Inscription Slot Trough (exact 1:1 18px registered icons, zero outer border)
	var slot_r := Rect2(rx, r.end.y - 26.0, rw, 22.0)
	if is_mine and not locked:
		btn.draw_rect(slot_r, Color("b83826"))
		btn.draw_rect(Rect2(slot_r.position.x + 1.0, slot_r.position.y, slot_r.size.x - 2.0, 1.5), Color(1.0, 0.88, 0.72, 0.30))
		var my_kind := String(selected_item.get("kind", "ironwall"))
		var mtex: Texture2D = UIIcons.item_at(ForgeCloseupBase.inscription_icon_id(my_kind), 18)
		var stx := slot_r.position.x + 5.0
		if mtex != null:
			btn.draw_texture_rect(mtex, Rect2(stx, roundf(slot_r.position.y + 2.0), 18.0, 18.0), false)
			stx += 22.0
		if fc != null:
			Typography.draw_text(btn, fc, Vector2(stx, slot_r.end.y - 6.0), GameText.forge_ui("forge_wall.equipped_this"), 11, Color("fff3d4"))
	elif locked:
		btn.draw_rect(slot_r, Color("241811"))
		btn.draw_rect(Rect2(slot_r.position.x, slot_r.position.y, slot_r.size.x, 1.5), Color(0.05, 0.03, 0.01, 0.55))
		if fc != null:
			var ltxt := CopyFormat.join_meta([GameText.forge_ui("forge_wall.equipped"), GameText.forge_ui("forge_wall.on_expedition")]) if is_mine else GameText.forge_ui("forge_wall.on_expedition")
			var lsz := Typography.text_size(fc, ltxt, 11)
			Typography.draw_text(btn, fc, Vector2(roundf(slot_r.get_center().x - lsz.x * 0.5), slot_r.end.y - 6.0), ltxt, 11, Color("b57b6c") if is_mine else Color("8a7865"))
	elif not other_lbl.is_empty():
		btn.draw_rect(slot_r, Color("291b12"))
		btn.draw_rect(Rect2(slot_r.position.x, slot_r.position.y, slot_r.size.x, 1.2), Color("d4a44a", 0.45))
		var stx := slot_r.position.x + 4.0
		if not other_kind.is_empty():
			var otex: Texture2D = UIIcons.item_at(ForgeCloseupBase.inscription_icon_id(other_kind), 18)
			if otex != null:
				btn.draw_texture_rect(otex, Rect2(stx, roundf(slot_r.position.y + 2.0), 18.0, 18.0), false)
				stx += 21.0
		if fc != null:
			var ol_disp := ForgeCloseupBase.clamp_text_width(fc, other_lbl, 11, slot_r.end.x - stx - 4.0)
			Typography.draw_text(btn, fc, Vector2(stx, slot_r.end.y - 6.0), ol_disp, 11, Color("eccb8a"))
	else:
		btn.draw_rect(slot_r, Color("24170f") if not hov else Color("301e13"))
		btn.draw_rect(Rect2(slot_r.position.x, slot_r.position.y, slot_r.size.x, 1.5), Color(0.05, 0.03, 0.01, 0.60))
		btn.draw_rect(Rect2(slot_r.position.x + 2.0, slot_r.end.y - 1.2, slot_r.size.x - 4.0, 1.2), Color("d4a44a", 0.45 if hov else 0.16))
		if fc != null:
			var cue := GameText.forge_ui("forge_wall.slot_hover") if hov else GameText.forge_ui("forge_wall.slot_empty")
			var csz := Typography.text_size(fc, cue, 11)
			Typography.draw_text(btn, fc, Vector2(roundf(slot_r.get_center().x - csz.x * 0.5), slot_r.end.y - 6.0), cue, 11, Color("f4d48e") if hov else Color("9e8768"))


static func draw_tray_plaque(btn: Button, target: Dictionary, is_mine: bool, locked: bool, drag_over: bool, ht: float) -> void:
	var w := btn.size.x
	var h := btn.size.y
	var hero_name := String(target.get("name", ""))
	var job_id := String(target.get("job", ""))
	var visual_id := String(target.get("visual_id", ""))
	var lv := int(target.get("level", 1))
	var team_i := int(target.get("team", -1))
	var other_lbl := String(target.get("inscription_label", ""))

	var lift := 3.0 * ht
	var r := Rect2(3.0, 6.0 - lift, w - 6.0, h - 10.0)
	btn.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0.04, 0.02, 0.01, 0.48))
	var bg := Color("362418") if locked else (Color("f6eedc") if (is_mine or drag_over) else Color("3e291b").lerp(Color("543925"), ht))
	btn.draw_rect(r, bg)
	if team_i == 0 or team_i == 1:
		var tcol := Color("b8432e") if team_i == 0 else Color("3c648f")
		btn.draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), tcol if not locked else Color("7d7063"))
	if is_mine and locked:
		btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.5), Color("8f4a3c"))
	elif is_mine or drag_over:
		btn.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3.0), Color("b83e2b"))
	else:
		btn.draw_rect(Rect2(r.position.x + 2.0, r.position.y, r.size.x - 4.0, 1.5), Color("d6b272", lerpf(0.16, 0.40, ht)))

	# Compact left pixel warrior alcove (38 x 54)
	var alcove := Rect2(r.position.x + 8.0, r.position.y + 9.0, 38.0, r.size.y - 18.0)
	_draw_sprite_in_alcove(btn, alcove, visual_id, job_id, is_mine or drag_over, locked)

	var rx := alcove.end.x + 7.0
	var rw := r.end.x - rx - 6.0
	var fh := Typography.HEADING
	var fc := Typography.CAPTION
	if fc != null:
		var tag_s := Glossary.team_name(team_i) if (team_i == 0 or team_i == 1) else Glossary.job_name(job_id)
		var tag_col := (Color("b8432e") if team_i == 0 else (Color("4e7eb0") if team_i == 1 else (Color("7d6850") if is_mine else Color("bba37d"))))
		if locked:
			tag_col = Color("857566")
		Typography.draw_text(btn, fc, Vector2(rx, r.position.y + 18.0), tag_s, 11, tag_col)
		var lv_w := Typography.level_width(lv, 11)
		Typography.draw_level(btn, Vector2(roundf(r.end.x - lv_w - 6.0), r.position.y + 18.0), lv, 11, Color("7d6850") if (is_mine and not locked) or drag_over else Color("b39a76"))
	if fh != null:
		var disp_name := ForgeCloseupBase.clamp_text_width(fh, hero_name, 13, rw)
		var col := Color("8a7865") if locked else (UI.INK if (is_mine or drag_over) else Color("f6ead0"))
		Typography.draw_text(btn, fh, Vector2(rx, r.position.y + 40.0), disp_name, 13, col)
	if fc != null:
		var sub := (CopyFormat.join_meta([GameText.forge_ui("forge_wall.equipped"), GameText.forge_ui("forge_wall.on_expedition")]) if is_mine else GameText.forge_ui("forge_wall.on_expedition")) if locked else (GameText.forge_ui("forge_wall.equipped") if is_mine else (other_lbl if not other_lbl.is_empty() else GameText.forge_ui("forge_wall.slot_pending")))
		var sub_disp := ForgeCloseupBase.clamp_text_width(fc, sub, 11, rw)
		var scol := (Color("b57b6c") if is_mine else Color("8a7865")) if locked else (Color("a83223") if is_mine else (Color("e8c484") if not other_lbl.is_empty() else Color("a89270")))
		Typography.draw_text(btn, fc, Vector2(rx, r.end.y - 8.0), sub_disp, 11, scol)
