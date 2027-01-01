extends RefCounted
## Settlement paper, seals, backdrop and squad plinth.


const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


const Library = preload("res://scripts/views/shared/characters/character_library.gd")


const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")




const Specs = preload("res://scripts/views/expedition/battle/expedition_hud_specs.gd")
const WALNUT_TEX = Specs.WALNUT_TEX


const WASHI_TEX = Specs.WASHI_TEX


const BAMBOO_TEX = Specs.BAMBOO_TEX


const PLAQUE_FONT = Specs.PLAQUE_FONT


const HUD_IVORY = Specs.HUD_IVORY


const HUD_INK = Specs.HUD_INK


const TRACK_INK = Specs.TRACK_INK




class ScrollRoller extends Control:
	## 绘卷左右胡桃实木卷轴（叠加 walnut_grain + 鎏金铜轴头）
	var is_right := false

	func _init(right_side: bool = false) -> void:
		is_right = right_side
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(18, 0)
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var h := size.y
		if h < 20.0:
			return
		var rx := 2.0 if not is_right else 4.0
		draw_rect(Rect2(rx + (11.0 if not is_right else -3.0), 6.0, 4.0, h - 12.0), Color(0.10, 0.07, 0.04, 0.26))
		draw_rect(Rect2(rx, 6.0, 12.0, h - 12.0), Color("4a3524"))
		draw_texture_rect(WALNUT_TEX, Rect2(rx, 6.0, 12.0, h - 12.0), true, Color(1.0, 0.92, 0.80, 0.30))
		draw_rect(Rect2(rx + 2.0, 6.0, 4.0, h - 12.0), Color("866444", 0.72))
		draw_rect(Rect2(rx + 3.0, 6.0, 1.0, h - 12.0), Color("ba9466", 0.72))
		draw_rect(Rect2(rx + 9.0, 6.0, 3.0, h - 12.0), Color("2b1d13", 0.75))
		for cap_y in [0.0, h - 8.0]:
			draw_rect(Rect2(rx - 1.0, cap_y, 14.0, 8.0), Color("3c2b1d"))
			draw_rect(Rect2(rx, cap_y + 1.0, 12.0, 6.0), Color("c49b56"))
			draw_rect(Rect2(rx + 2.0, cap_y + 1.0, 4.0, 6.0), Color("f2d692"))
			draw_rect(Rect2(rx + 1.0, cap_y + 2.0, 10.0, 1.0), Color("fff2c6", 0.75))


class TriumphBanner extends Control:
	## 素雅日本和风明朝体题签 + 20×20 传统方朱印（嵌于手抄和纸战报笺眉首，零毛笔字与武侠云雾）
	var glyph := GameText.battle_ui("expedition_report_presenter.show_settlement.seal_glyph_2")
	var headline := GameText.battle_ui("expedition_report_presenter.show_settlement.banner_headline_3")
	var mood := "victory" # "victory" | "mutual" | "defeat"
	var banner_reveal := 1.0
	var title_drop := 1.0
	var chop_stamp := 1.0
	var _motion := true
	var _clock := 0.0
	var _burst_age := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(138, 34)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func configure(new_glyph: String, new_headline: String, new_mood: String, motion: bool) -> void:
		glyph = new_glyph
		headline = new_headline
		mood = new_mood
		_motion = motion
		var tw := UI.Typography.text_width(UI.Typography.DISPLAY, headline, 24)
		custom_minimum_size = Vector2(roundf(tw + 36.0), 34.0)
		set_process(false)
		queue_redraw()

	func set_motion_enabled(enabled: bool) -> void:
		_motion = enabled
		queue_redraw()

	func prepare_entrance() -> void:
		banner_reveal = 1.0
		title_drop = 0.0
		chop_stamp = 0.0
		_burst_age = 1.0
		queue_redraw()

	func snap_final() -> void:
		banner_reveal = 1.0
		title_drop = 1.0
		chop_stamp = 1.0
		_burst_age = 1.0
		queue_redraw()

	func trigger_burst() -> void:
		_burst_age = 0.0
		if _motion:
			set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		if _burst_age < 1.0:
			_burst_age = minf(1.0, _burst_age + delta * 2.6)
			queue_redraw()
		else:
			set_process(false)

	func _draw() -> void:
		var is_win := mood == "victory"
		var is_mutual := mood == "mutual"
		var fsize := 24
		var font := UI.Typography.DISPLAY
		var tw := UI.Typography.text_width(font, headline, fsize)

		# 1. 日本和风明朝体题名（「首 捷」/「凯 旋」/「惨 胜」/「败 北」）
		var h_asc := font.get_ascent(fsize)
		var h_desc := font.get_descent(fsize)
		var title_cy := 17.0
		var title_base_y := roundf(title_cy + (h_asc - h_desc) * 0.5)
		var td := clampf(title_drop, 0.0, 1.0)
		if td > 0.01:
			var ink := UI.INK if (is_win or is_mutual) else Color("4a433b")
			var col := Color(ink.r, ink.g, ink.b, td)
			var y_off := lerpf(4.0, 0.0, td)
			UI.Typography.draw_text(self, font, Vector2(0.0, roundf(title_base_y + y_off)), headline, fsize, col)

		# 2. 题名右侧一枚 22×22 传统日本和风御朱印（与明朝题名光学中线严格齐平 + 字形精确居中）
		var cs := clampf(chop_stamp, 0.0, 1.0)
		if cs > 0.01:
			var chop_cx := roundf(tw + 20.0)
			var chop_cy := title_cy
			var c_scale := lerpf(1.78, 1.0, cs)
			var c_alpha := clampf(cs * 1.45, 0.0, 1.0)
			var chop_col := Color("a83b2b", 0.94 * c_alpha) if is_win else (Color("966434", 0.90 * c_alpha) if is_mutual else Color("7c7266", 0.86 * c_alpha))
			# 朱泥落章飞墨微粒与墨晕扩散环
			if _burst_age < 0.99:
				var ba := 1.0 - _burst_age
				var halo_r := lerpf(10.0, 24.0, _burst_age)
				draw_arc(Vector2(chop_cx, chop_cy), halo_r, 0.0, TAU, 20, Color(chop_col.r, chop_col.g, chop_col.b, ba * 0.42), 1.5)
				for idx in 8:
					var ang := float(idx) * (TAU / 8.0) + 0.35
					var dist := lerpf(11.0, 22.0 + float(idx % 3) * 4.0, _burst_age)
					var dot_p := Vector2(chop_cx + cos(ang) * dist, chop_cy + sin(ang) * dist)
					var dot_s := 2.5 if idx % 2 == 0 else 1.8
					draw_rect(Rect2(dot_p.x - dot_s * 0.5, dot_p.y - dot_s * 0.5, dot_s, dot_s), Color(chop_col.r, chop_col.g, chop_col.b, ba * 0.72))
			draw_set_transform(Vector2(chop_cx, chop_cy), -0.05, Vector2.ONE * c_scale)
			# 像素倒角朱印外体 + 细白留边（传统木刻落款章）
			draw_rect(Rect2(-10.0, -11.0, 20.0, 22.0), chop_col)
			draw_rect(Rect2(-11.0, -10.0, 22.0, 20.0), chop_col)
			draw_rect(Rect2(-9.0, -9.0, 18.0, 1.0), Color("f6f0e2", 0.36 * c_alpha))
			draw_rect(Rect2(-9.0, 8.0, 18.0, 1.0), Color("f6f0e2", 0.36 * c_alpha))
			draw_rect(Rect2(-9.0, -9.0, 1.0, 18.0), Color("f6f0e2", 0.36 * c_alpha))
			draw_rect(Rect2(8.0, -9.0, 1.0, 18.0), Color("f6f0e2", 0.36 * c_alpha))
			var g_font := UI.Typography.HEADING
			var gsz := UI.Typography.text_size(g_font, glyph, 12)
			var g_asc := g_font.get_ascent(12)
			var g_desc := g_font.get_descent(12)
			UI.Typography.draw_text(self, g_font, Vector2(roundf(-gsz.x * 0.5), roundf((g_asc - g_desc) * 0.5)), glyph, 12, Color("faf4e6", c_alpha))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class TriumphBackdrop extends Control:
	const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
	## 素雅日本和风凯旋背景：仅轻柔飘落的像素淡绯樱瓣与微金箔（彻底去除武侠光柱与爆炸礼花）
	var _clock := 0.0
	var active := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		visible = false
		MotionGuard.bind(self, _sync_motion)

	func _sync_motion() -> void:
		MotionGuard.sync(self, active)

	func set_active(value: bool) -> void:
		active = value
		visible = value
		_sync_motion()
		queue_redraw()

	func trigger_celebration_burst() -> void:
		pass

	func _process(delta: float) -> void:
		_clock += delta
		queue_redraw()

	func _draw() -> void:
		if not active or size.x < 100.0 or size.y < 100.0:
			return
		# 14 枚轻缓斜飘的淡绯樱瓣与素金箔（侘寂克制，衬托中央和纸捷报笺）
		for i in 14:
			var fi := float(i)
			var fall_speed := 16.0 + fmod(fi * 5.7, 14.0)
			var y := fmod(fi * 59.0 + _clock * fall_speed, size.y + 24.0) - 12.0
			var drift := sin(_clock * 1.15 + fi * 1.7) * 22.0 + _clock * 8.0
			var x := fmod(fi * 113.0 + drift + size.x * 2.0, size.x)
			var edge_fade := sin(clampf(y / maxf(1.0, size.y), 0.0, 1.0) * PI)
			var col := Color("ebb9b2", 0.62 * edge_fade) if i % 3 != 0 else Color("e5c782", 0.54 * edge_fade)
			var sz := Vector2(4, 2) if i % 2 == 0 else Vector2(3, 3)
			draw_rect(Rect2(roundf(x), roundf(y), sz.x, sz.y), col)


class SquadPlinth extends Control:
	## 凯旋像素小队木台单席：活体像素队员挥刃致意 + 胜时 MVP「殊勋」金签 / 败时主承「主承」青铜签 + 滚数输出刻字
	var actor: PixelActor
	var hero_name := ""
	var dmg := 0
	var display_dmg := 0
	var taken := 0
	var healing := 0
	var kills := 0
	var deaths := 0
	var detailed := false
	var peak_dmg := 1.0
	var peak_taken := 1.0
	var fallen := -1
	var detail_hint := ""
	var wave_details := ""
	var _breakdown: PanelContainer
	var is_mvp := false
	var is_tank := false
	var _roll_tween: Tween
	var _salute_played := false
	var _hop_y := 0.0
	var _mvp_clock := 0.0
	var _motion_on := true

	func _init(library: Library, entry: Dictionary, mvp: bool, motion_enabled: bool, tank: bool = false, shared_scale: float = 0.85, max_dmg: float = 1.0, max_taken: float = 1.0) -> void:
		hero_name = str(entry.get("name", ""))
		dmg = roundi(float(entry.get("damage_dealt", 0.0)))
		display_dmg = dmg
		taken = roundi(float(entry.get("damage_taken", 0.0)))
		peak_dmg = maxf(1.0, max_dmg)
		peak_taken = maxf(1.0, max_taken)
		fallen = int(entry.get("fallen_wave", -1))
		var lines := PackedStringArray()
		if int(entry.get("fall_order", 0)) > 0:
			lines.append(GameText.battle_ui("report.order") % int(entry.fall_order))
		var waves: Dictionary = entry.get("by_wave", {})
		for wave in waves:
			var row: Dictionary = waves[wave]
			lines.append(GameText.battle_ui("expedition_report_canvas.wave") % [wave, roundi(row.dealt), roundi(row.taken), roundi(row.healed)])
			for killer in row.killers:
				lines.append(GameText.battle_ui("expedition_report_canvas.fall") if killer == "" else GameText.battle_ui("expedition_report_canvas.killer") % killer)
		if not lines.is_empty():
			wave_details = "\n".join(lines)
			detail_hint = GameText.battle_ui("expedition_report_canvas.more")
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			mouse_filter = Control.MOUSE_FILTER_PASS
		detailed = entry.has("healing") or entry.has("kills") or entry.has("deaths")
		healing = roundi(float(entry.get("healing", 0.0)))
		kills = int(entry.get("kills", 0))
		deaths = int(entry.get("deaths", 0))
		is_mvp = mvp
		is_tank = tank and not mvp
		_motion_on = motion_enabled
		custom_minimum_size = Vector2(128, 181 if not detail_hint.is_empty() else 168)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var visual := str(entry.get("visual", ""))
		if not visual.is_empty():
			var probe := PixelActor.new()
			probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
			probe.clip_contents = false
			probe.position = Vector2(11, 12)
			probe.size = Vector2(106, 86)
			probe.custom_minimum_size = Vector2(106, 86)
			probe.focus_idle_camera = true
			probe.preserve_relative_size = false
			probe.uniform_pixel_scale = shared_scale
			probe.ground_ratio = 0.96
			probe.set_visual(library, visual)
			if probe.actor.sprite_frames != null:
				actor = probe
				actor.set_motion_enabled(motion_enabled and fallen < 0)
				if fallen > 0:
					actor.modulate = Color(0.62, 0.56, 0.50, 0.72)
				add_child(actor)
				actor.arrange.call_deferred()
			else:
				probe.free()
		resized.connect(_center_actor)
		set_process(is_mvp and _motion_on)

	func _process(delta: float) -> void:
		_mvp_clock += delta
		queue_redraw()

	func prepare_entrance() -> void:
		modulate.a = 0.0
		_hop_y = 12.0
		display_dmg = 0
		_center_actor()
		queue_redraw()

	func play_triumph_beat(delay: float, celebrate: bool) -> void:
		if _roll_tween != null:
			_roll_tween.kill()
		prepare_entrance()
		_roll_tween = TweenSlots.restart_tween(self, &"roll_tween")
		if delay > 0.0:
			_roll_tween.tween_interval(delay)
		_roll_tween.tween_property(self, "modulate:a", 1.0, 0.16)
		_roll_tween.parallel().tween_method(_set_hop_y, 12.0, -4.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_roll_tween.tween_method(_set_hop_y, -4.0, 0.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if celebrate and fallen < 0 and actor != null and actor.actor.sprite_frames != null:
			_roll_tween.tween_callback(_trigger_salute)
		_roll_tween.parallel().tween_method(_set_display_dmg, 0, dmg, 0.34).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

	func finish_immediately() -> void:
		if _roll_tween != null:
			_roll_tween.kill()
			_roll_tween = null
		modulate.a = 1.0
		_hop_y = 0.0
		display_dmg = dmg
		_center_actor()
		queue_redraw()

	func _set_hop_y(val: float) -> void:
		_hop_y = val
		_center_actor()

	func _set_display_dmg(val: int) -> void:
		display_dmg = val
		queue_redraw()

	func _trigger_salute() -> void:
		if _salute_played or actor == null or actor.actor.sprite_frames == null:
			return
		_salute_played = true
		var frames := actor.actor.sprite_frames
		for cand: StringName in [&"attack1", &"attack", &"attack2"]:
			if frames.has_animation(cand):
				actor.play_action(cand)
				var span := clampf(float(frames.get_frame_count(cand)) / maxf(1.0, frames.get_animation_speed(cand)), 0.28, 0.75)
				var back := TweenSlots.restart_tween(actor, &"return_to_idle")
				back.tween_interval(span)
				back.tween_callback(func():
					if is_instance_valid(actor):
						actor.play_action(actor.library.default_action(actor.visual_id)))
				return

	func _gui_input(event: InputEvent) -> void:
		if wave_details.is_empty() or (_breakdown != null and _breakdown.visible):
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_show_breakdown()
			accept_event()

	func _show_breakdown() -> void:
		if _breakdown != null:
			_breakdown.show()
			return
		_breakdown = PanelContainer.new()
		UI.set_panel_style(_breakdown, UI.ornament("f5ecd8", "b6a17c", 4))
		add_child(_breakdown)
		_breakdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var stack := VBoxContainer.new()
		_breakdown.add_child(stack)
		var back := Button.new()
		UI.style_tablet_button(back, 4, 2)
		UI.set_copy(back, GameText.battle_ui("expedition_report_canvas.back"))
		back.pressed.connect(_breakdown.hide)
		stack.add_child(back)
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stack.add_child(scroll)
		var lines := Label.new()
		lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_copy(lines, wave_details)
		UI.set_ink(lines, UI.INK)
		scroll.add_child(lines)

	func _center_actor() -> void:
		if actor != null:
			actor.position = Vector2(roundf((size.x - actor.size.x) * 0.5), 12.0 + roundf(_hop_y))
			actor.arrange()

	func _draw() -> void:
		var cx := roundf(size.x * 0.5)
		var base_y := 95.0
		# MVP 殊勋：头顶一枚精雕朱金梅星徽，清晰优雅不张扬
		if is_mvp:
			var sy_star := 8.0
			draw_rect(Rect2(cx - 4.0, sy_star - 1.0, 8.0, 2.0), Color("c48f38"))
			draw_rect(Rect2(cx - 1.0, sy_star - 4.0, 2.0, 8.0), Color("c48f38"))
			draw_rect(Rect2(cx - 3.0, sy_star - 3.0, 6.0, 6.0), Color("b8442f"))
			draw_rect(Rect2(cx - 2.0, sy_star - 2.0, 4.0, 4.0), Color("e2b45a"))
			draw_rect(Rect2(cx - 1.0, sy_star - 1.0, 2.0, 2.0), Color("fff3cf"))
		if actor == null:
			draw_rect(Rect2(cx - 14.0, 50.0, 28.0, 38.0), Color("d9c8a6") if fallen < 0 else Color("cfc4b2"))
			draw_rect(Rect2(cx - 12.0, 52.0, 24.0, 2.0), Color("a83b2b") if is_mvp else Color("7b5e3f"))
			var initial := hero_name.left(1) if not hero_name.is_empty() else GameText.battle_ui("expedition_report_canvas.draw.initial")
			var iw := UI.Typography.text_width(UI.Typography.HEADING, initial, 13)
			UI.Typography.draw_text(self, UI.Typography.HEADING, Vector2(roundf(cx - iw * 0.5), 74.0), initial, 13, UI.INK)
		# 落在暖灯桧木地台上的柔和脚底影
		draw_rect(Rect2(cx - 19.0, base_y - 1.0, 38.0, 3.5), Color(0.20, 0.12, 0.05, 0.30 if fallen < 0 else 0.16))
		# 姓名 + 双行战报 + 极简朱金/墨青功勋比例细条
		var name_w := UI.Typography.text_width(UI.Typography.HEADING, hero_name, 12)
		UI.Typography.draw_text(self, UI.Typography.HEADING, Vector2(roundf(cx - name_w * 0.5), base_y + 20.0), hero_name, 12, UI.INK if fallen < 0 else Color("736858"))
		if detailed:
			_draw_details(cx, base_y)
			return
		var dmg_txt := (GameText.battle_ui("expedition_report_canvas.draw.dmg_txt") % display_dmg) if fallen < 0 else (GameText.battle_ui("expedition_report_canvas.draw.dmg_txt_2") % [fallen, display_dmg])
		var dmg_col := UI.SEAL if fallen > 0 else (Color("8c5e24") if is_mvp else UI.INK)
		var dmg_w := UI.Typography.text_width(UI.Typography.CAPTION, dmg_txt, 11)
		UI.Typography.draw_text(self, UI.Typography.CAPTION, Vector2(roundf(cx - dmg_w * 0.5), base_y + 36.0), dmg_txt, 11, dmg_col)
		var bar_w := 70.0
		var bx := roundf(cx - bar_w * 0.5)
		var dmg_ratio := clampf(float(display_dmg) / peak_dmg, 0.0, 1.0)
		draw_rect(Rect2(bx, base_y + 41.0, bar_w, 2.5), Color("cbbba0", 0.45))
		if dmg_ratio > 0.01:
			draw_rect(Rect2(bx, base_y + 41.0, maxf(3.0, roundf(bar_w * dmg_ratio)), 2.5), Color("c48a34") if is_mvp else Color("a84936", 0.82))
		var taken_txt := GameText.battle_ui("expedition_report_canvas.draw.taken_txt") % taken
		var taken_col := Color("4f6670") if is_tank else UI.MUTED
		var taken_w := UI.Typography.text_width(UI.Typography.CAPTION, taken_txt, 11)
		UI.Typography.draw_text(self, UI.Typography.CAPTION, Vector2(roundf(cx - taken_w * 0.5), base_y + 56.0), taken_txt, 11, taken_col)
		var taken_ratio := clampf(float(taken) / peak_taken, 0.0, 1.0)
		draw_rect(Rect2(bx, base_y + 61.0, bar_w, 2.0), Color("cbbba0", 0.36))
		if taken_ratio > 0.01:
			draw_rect(Rect2(bx, base_y + 61.0, maxf(3.0, roundf(bar_w * taken_ratio)), 2.0), Color("587482", 0.80))

	func _stat(text: String, center: float, y: float, ink: Color, available: float) -> void:
		var font := UI.Typography.CAPTION
		var points := 11
		var width := UI.Typography.text_width(font, text, points)
		while width > available and points > 9:
			points -= 1
			width = UI.Typography.text_width(font, text, points)
		UI.Typography.draw_text(self, font, Vector2(roundf(center - width * 0.5), y), text, points, ink)

	func _draw_details(cx: float, base_y: float) -> void:
		var damage := GameText.battle_ui("expedition_report_canvas.draw.dmg_txt") % display_dmg
		var received := GameText.battle_ui("expedition_report_canvas.draw.taken_txt") % taken
		var offset := minf(cx * 0.5, 38.0)
		var width := offset * 2.0 - 6.0
		_stat(damage, cx - offset, base_y + 35, Color("8c5e24") if is_mvp else UI.INK, width)
		_stat(received, cx + offset, base_y + 35, Color("4f6670") if is_tank else UI.MUTED, width)
		_bar(cx - offset, base_y + 38, width, display_dmg / peak_dmg, Color("c48a34") if is_mvp else UI.SEAL)
		_bar(cx + offset, base_y + 38, width, taken / peak_taken, Color("587482"))
		var restored := GameText.battle_ui("expedition_report_canvas.draw.healing") % healing
		_stat(restored, cx, base_y + 53, Color("37654e") if healing > 0 else UI.MUTED, size.x)
		if not detail_hint.is_empty():
			_stat(detail_hint, cx, base_y + 80, UI.MUTED, size.x)
		var counts := [GameText.battle_ui("expedition_report_canvas.draw.kills") % kills,
			GameText.battle_ui("expedition_report_canvas.draw.deaths") % deaths]
		if fallen > 0:
			counts.append(GameText.battle_ui("expedition_report_canvas.draw.first_fall") % fallen)
		_stat("  ".join(counts), cx, base_y + 67, UI.SEAL if deaths > 0 else UI.INK, size.x - 4.0)

	func _bar(center: float, y: float, width: float, fraction: float, ink: Color) -> void:
		var left := roundf(center - width * 0.5)
		draw_rect(Rect2(left, y, width, 2), Color("cbbba0", 0.45))
		if fraction > 0.0:
			draw_rect(Rect2(left, y, clampf(roundf(width * fraction), 2.0, width), 2), ink)
