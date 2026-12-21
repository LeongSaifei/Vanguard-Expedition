class_name BagSceneDioramas
extends RefCounted
## 行囊案头三大微缩实景舞台组件库（零外框、近邻像素锐利、实时联动四季/昼夜/灯火、严格响应减动效）。
## 三大舞台统一实现同一协议（组合复用，避免同文件嵌套类继承导致 Godot 4 退出循环引用）：
## - apply_desk_env(env: Dictionary) 统一接收 {season, daylight, rain_rate, snow_rate, lamp_power}
## - set_drop_highlight(active: bool) 统一高亮可落位态
## - set_lifted_id(item_id: String) 统一在拖离期间淡化原位器物
## - motion_enabled 联动 MotionGuard 隐藏即停更
##
## 子类：
## - TokonomaAlcoveStage：和室微缩床之间壁龛（土壁 + 四季水墨挂轴 + 原木床柱 + 胡桃木床板 + 三座高低黑漆几案 + 套装金韵丝弧）
## - KeepsakeObiStage：旅人织锦角带与根付丝绦台（织锦角带 + 黄铜带留 + 三股真丝组纽与水引结 + 物理阻尼微摆挂件/空铜环）
## - DeskStillLifeStage：非珍玩/信物页的旅人案头静物小景（温茶碗升烟 + 应季折枝花瓶 + 生效符令微缩器物陈设）

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")

const WALNUT_TEX: Texture2D = preload("res://assets/ui/textures/walnut_grain.png")


static func _draw_seasonal_branch(canvas: CanvasItem, origin: Vector2, season: int, t: float, motion_on: bool, scale := 1.0) -> void:
	var sw := sin(t * 1.4) * 1.4 * scale if motion_on else 0.0
	match season % 4:
		0: # Spring: diagonal ink sakura twig + soft pink blossoms
			canvas.draw_line(origin + Vector2(-18 * scale, 16 * scale), origin + Vector2(16 * scale + sw, -14 * scale), Color("463128"), 1.8 * scale, true)
			canvas.draw_line(origin + Vector2(-2 * scale, 2 * scale), origin + Vector2(-12 * scale + sw * 0.5, -14 * scale), Color("463128"), 1.3 * scale, true)
			for bp: Vector2 in [
				Vector2(14, -12), Vector2(4, -5), Vector2(-10, -12), Vector2(-4, -16), Vector2(8, -18),
			]:
				var p: Vector2 = origin + bp * scale + Vector2(sw * 0.6, 0.0)
				canvas.draw_circle(p, 3.8 * scale, Color("f0b4c0", 0.90))
				canvas.draw_circle(p + Vector2(-0.8 * scale, -0.8 * scale), 1.8 * scale, Color("fde6ec", 0.92))
				canvas.draw_circle(p, 1.0 * scale, Color("c45468", 0.85))
			if motion_on:
				var py := fmod(t * 9.0, 26.0) * scale
				var px := sin(t * 2.2) * 6.0 * scale
				canvas.draw_circle(origin + Vector2(10 * scale + px, -8 * scale + py), 1.6 * scale, Color("f7cbd4", 0.72))
		1: # Summer: crisp sumi bamboo stalks & swaying emerald leaves
			canvas.draw_line(origin + Vector2(-8 * scale, 20 * scale), origin + Vector2(-4 * scale + sw * 0.6, -18 * scale), Color("365239"), 2.2 * scale, true)
			canvas.draw_line(origin + Vector2(6 * scale, 20 * scale), origin + Vector2(10 * scale + sw, -14 * scale), Color("456848"), 1.7 * scale, true)
			for ny in [-8.0, 4.0]:
				canvas.draw_line(origin + Vector2(-9 * scale, ny * scale), origin + Vector2(-2 * scale, ny * scale), Color("243827"), 1.2 * scale)
			for lf in [
				[Vector2(-4, -12), Vector2(-18, -18)], [Vector2(-4, -10), Vector2(10, -19)],
				[Vector2(8, -8), Vector2(20, -14)], [Vector2(7, -4), Vector2(-6, -2)],
			]:
				var a := origin + (lf[0] as Vector2) * scale + Vector2(sw * 0.6, 0.0)
				var b := origin + (lf[1] as Vector2) * scale + Vector2(sw, 0.0)
				canvas.draw_line(a, b, Color("4d754e", 0.92), 2.4 * scale, true)
		2: # Autumn: sweeping crimson & amber maple branch
			canvas.draw_line(origin + Vector2(-18 * scale, 14 * scale), origin + Vector2(16 * scale + sw, -12 * scale), Color("3e281d"), 1.7 * scale, true)
			for mp in [
				[Vector2(-10, 4), Color("c44329")], [Vector2(0, -4), Color("df792d")],
				[Vector2(12, -10), Color("b83222")], [Vector2(4, -14), Color("e6a33e")], [Vector2(-6, -10), Color("cc512a")],
			]:
				var p := origin + (mp[0] as Vector2) * scale + Vector2(sw * 0.6, 0.0)
				var col: Color = mp[1]
				canvas.draw_circle(p, 4.0 * scale, col)
				canvas.draw_circle(p + Vector2(2.2 * scale, -1.6 * scale), 2.2 * scale, col.lightened(0.18))
		_: # Winter: gnarled ink plum branch with snow & crimson buds
			canvas.draw_line(origin + Vector2(-18 * scale, 16 * scale), origin + Vector2(14 * scale + sw * 0.4, -12 * scale), Color("362822"), 2.0 * scale, true)
			canvas.draw_line(origin + Vector2(-14 * scale, 12 * scale), origin + Vector2(10 * scale + sw * 0.4, -14 * scale), Color("eef2f7", 0.72), 1.4 * scale, true)
			for wp: Vector2 in [Vector2(-8, 6), Vector2(2, -4), Vector2(12, -10), Vector2(-2, -12)]:
				var p: Vector2 = origin + wp * scale + Vector2(sw * 0.4, 0.0)
				canvas.draw_circle(p, 2.8 * scale, Color("c4342b", 0.94))
				canvas.draw_circle(p + Vector2(-0.8 * scale, -0.8 * scale), 1.1 * scale, Color("f8d6d0", 0.9))


## ── 0. 案头微缩舞台公共状态同步辅助（避免 Godot 4 同文件嵌套类继承导致脚本退出循环引用）──
static func _apply_env_to(target: Object, env: Dictionary) -> void:
	if env.has("season"):
		target.season = int(env.season)
	if env.has("daylight") and env.daylight is Vector3:
		target.daylight = env.daylight
	if env.has("rain_rate"):
		target.rain_rate = float(env.rain_rate)
	if env.has("snow_rate"):
		target.snow_rate = float(env.snow_rate)
	if env.has("lamp_power"):
		target.lamp_power = float(env.lamp_power)
	if env.has("occasion_id") and "occasion_id" in target:
		target.occasion_id = String(env.occasion_id)
	if target is CanvasItem:
		(target as CanvasItem).queue_redraw()


## ── 1. 和室微缩床之间壁龛（土壁 + 四季水墨挂轴 + 床柱 + 三座高低漆木几案）──────────
class TokonomaAlcoveStage extends Control:
	signal curio_focused(curio_id: String)
	signal curio_remove_requested(curio_id: String)
	signal curio_place_requested(slot_idx: int)
	signal curio_hovered(global_pos: Vector2)
	signal curio_drag_out_started(curio_id: String, icon_tex: Texture2D, global_pos: Vector2)

	var season := 0
	var daylight := Vector3(0.05, 0.08, 0.16)
	var rain_rate := 0.0
	var snow_rate := 0.0
	var lamp_power := 1.0
	var occasion_id := ""
	var drop_highlight := false
	var lifted_id := ""
	var motion_enabled := true:
		set(value):
			motion_enabled = value
			_sync_playback()
			queue_redraw()
	var _t := 0.0
	var _redraw_clock := MotionGuard.RedrawClock.new()

	var title_text := ""
	var count_text := ""
	var drop_hint := ""
	var again_remove_hint := ""
	var season_tag := ""
	var curio_bonus_lbl: Label

	var entries: Array[Dictionary] = [] # [{id, name, icon_tex, in_season}]
	var max_slots := 3
	var selected_curio_id := ""
	var can_place_selected := false
	var resonance_pairs: Array[Vector2i] = []
	var active_set_names: Array[String] = []

	var _hover_slot := -1
	var _hover_t := [0.0, 0.0, 0.0]
	var _press_slot := -1
	var _press_pos := Vector2.ZERO
	var _drag_out_emitted := false

	func apply_desk_env(env: Dictionary) -> void:
		BagSceneDioramas._apply_env_to(self, env)

	func set_drop_highlight(active: bool) -> void:
		if drop_highlight != active:
			drop_highlight = active
			queue_redraw()

	func set_lifted_id(item_id: String) -> void:
		if lifted_id != item_id:
			lifted_id = item_id
			queue_redraw()

	func populate_from_bag(bag: Dictionary, cur_sel: Dictionary, curio_sets: Array, env: Dictionary, drop_hi: bool) -> Array[Vector2i]:
		var disp_entries: Array = bag.get("displayed_curio_entries", [])
		var max_disp := int(bag.get("curio_max_displayed", 3))
		max_slots = max_disp
		count_text = GameText.shop_bag_ui("bag_page.refresh_curio_display_bar.curio_count_lbl_text") % [disp_entries.size(), max_disp, int(bag.get("curio_discovered", 0)), int(bag.get("curio_total", 10))]
		var pairs: Array[Vector2i] = []
		var id_to_idx := {}
		var stage_entries: Array[Dictionary] = []
		for i in disp_entries.size():
			var ce: Dictionary = disp_entries[i]
			var cid := String(ce.id)
			id_to_idx[cid] = i
			stage_entries.append({
				"id": cid, "name": String(ce.name),
				"icon_tex": UIIcons.texture_at(ItemIcons.id_for(cid), 48),
				"in_season": bool(ce.get("in_season", false)),
			})
		var anames: Array[String] = []
		for aset_raw in bag.get("curio_active_sets", []):
			var aset: Dictionary = aset_raw
			anames.append(String(aset.name))
			var aset_id := String(aset.get("id", ""))
			for sdef: Dictionary in curio_sets:
				if String(sdef.id) == aset_id:
					var present_indices: Array[int] = []
					for mid in sdef.members:
						if id_to_idx.has(String(mid)):
							present_indices.append(int(id_to_idx[String(mid)]))
					if present_indices.size() >= 2:
						pairs.append(Vector2i(present_indices[0], present_indices[1]))
		entries = stage_entries
		resonance_pairs = pairs.duplicate()
		active_set_names = anames
		var sel_disp := (not cur_sel.is_empty()) and bool(cur_sel.get("can_display", false))
		selected_curio_id = String(cur_sel.get("id", "")) if sel_disp else ""
		can_place_selected = sel_disp and not bool(cur_sel.get("displayed", false)) and disp_entries.size() < max_disp
		set_drop_highlight(drop_hi)
		apply_desk_env(env)
		if curio_bonus_lbl != null:
			var line_parts: Array[String] = []
			for s_txt in bag.get("curio_bonus_summary", []):
				line_parts.append(String(s_txt))
			if line_parts.is_empty():
				UI.set_copy(curio_bonus_lbl, GameText.shop_bag_ui("bag_page.refresh_curio_display_bar.curio_bonus_lbl_text"))
				UI.set_ink(curio_bonus_lbl, Color("bda98b"))
			else:
				UI.set_copy(curio_bonus_lbl, GameText.shop_bag_ui("bag_page.refresh_curio_display_bar.curio_bonus_lbl_text_2") + CopyFormat.join_meta(line_parts))
				UI.set_ink(curio_bonus_lbl, Color("e8ca82"))
		queue_redraw()
		return pairs

	func _sync_playback() -> void:
		set_process(motion_enabled and MotionGuard.visible(self))

	func _init() -> void:
		name = "CurioDisplayStrip"
		visible = false
		custom_minimum_size = Vector2(0, 192)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

		curio_bonus_lbl = Label.new()
		curio_bonus_lbl.name = "CurioBonusSummary"
		curio_bonus_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		curio_bonus_lbl.offset_left = 12
		curio_bonus_lbl.offset_right = -12
		curio_bonus_lbl.offset_top = -22
		curio_bonus_lbl.offset_bottom = -3
		curio_bonus_lbl.clip_text = true
		curio_bonus_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		curio_bonus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Typography.apply(curio_bonus_lbl, &"caption", 11)
		UI.set_ink(curio_bonus_lbl, Color("e8ca82"))
		add_child(curio_bonus_lbl)

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)
		_sync_playback()
		mouse_exited.connect(func():
			_hover_slot = -1
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			queue_redraw())

	func _process(delta: float) -> void:
		if not motion_enabled:
			return
		_t += delta
		var dirty := false
		for i in range(3):
			var tgt := 1.0 if _hover_slot == i else 0.0
			var nv := lerpf(float(_hover_t[i]), tgt, minf(1.0, delta * 12.0))
			if absf(nv - float(_hover_t[i])) > 0.004:
				_hover_t[i] = nv
				dirty = true
		if dirty or _redraw_clock.step(delta):
			queue_redraw()

	func _slot_layout(idx: int) -> Dictionary:
		var w := maxf(240.0, size.x)
		var usable_l := 24.0
		var usable_r := w - 34.0
		var span := usable_r - usable_l
		var frac: float = [0.19, 0.50, 0.81][clampi(idx, 0, 2)]
		var cx := usable_l + span * frac
		var top_y: float = [125.0, 117.0, 126.0][clampi(idx, 0, 2)]
		var pw: float = [78.0, 88.0, 78.0][clampi(idx, 0, 2)]
		var ph: float = [14.0, 20.0, 13.0][clampi(idx, 0, 2)]
		var hit_r := Rect2(cx - pw * 0.52, top_y - 52.0, pw * 1.04, 68.0 + ph)
		return {"cx": cx, "top_y": top_y, "pw": pw, "ph": ph, "hit": hit_r}

	func slot_global_center(idx: int) -> Vector2:
		var lo := _slot_layout(idx)
		return global_position + Vector2(float(lo.cx), float(lo.top_y) - 24.0)

	func _hit_slot(local_pos: Vector2) -> int:
		for i in range(mini(3, max_slots)):
			if (_slot_layout(i).hit as Rect2).has_point(local_pos):
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var mp := (event as InputEventMouseMotion).position
			var hs := _hit_slot(mp)
			if hs != _hover_slot:
				_hover_slot = hs
				if hs >= 0 and hs < entries.size():
					curio_hovered.emit(slot_global_center(hs))
				queue_redraw()
			var interactive := (hs >= 0 and hs < entries.size()) or (hs >= entries.size() and hs >= 0 and can_place_selected)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW
			if _press_slot >= 0 and _press_slot < entries.size() and not _drag_out_emitted and mp.distance_to(_press_pos) > 10.0:
				_drag_out_emitted = true
				var ce: Dictionary = entries[_press_slot]
				curio_drag_out_started.emit(String(ce.id), ce.get("icon_tex"), get_global_transform() * mp)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press_slot = _hit_slot(mb.position)
					_press_pos = mb.position
					_drag_out_emitted = false
				else:
					if _drag_out_emitted:
						_drag_out_emitted = false
						_press_slot = -1
						return
					var released_slot := _hit_slot(mb.position)
					if _press_slot >= 0 and released_slot == _press_slot:
						if _press_slot < entries.size():
							var cid := String(entries[_press_slot].id)
							if cid == selected_curio_id:
								curio_remove_requested.emit(cid)
							else:
								curio_focused.emit(cid)
						elif can_place_selected:
							curio_place_requested.emit(_press_slot)
						accept_event()
					_press_slot = -1

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 120.0 or h < 90.0:
			return
		var dusk := clampf(daylight.y, 0.0, 1.0)
		var night := clampf(daylight.z, 0.0, 1.0)
		var rain := clampf(rain_rate, 0.0, 1.0)
		var day := maxf(0.0, 1.0 - dusk * 0.55 - night * 0.90)

		# 1. Outer recessed cedar housing
		draw_rect(Rect2(0.0, 0.0, w, h), Color("24170f"))
		draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, Vector2(w, h)), true, Color(0.82, 0.65, 0.46, 0.16))

		# 2. Warm Japanese shikkui plaster alcove wall modulated by live time-of-day & rain
		var wall_r := Rect2(8.0, 22.0, w - 16.0, 108.0)
		var wall_col := Color("cfc1a4")
		wall_col = wall_col.lerp(Color("c9a27b"), dusk * 0.45)
		wall_col = wall_col.lerp(Color("5d6172"), night * 0.68)
		wall_col = wall_col.lerp(Color("8a939c"), rain * 0.30)
		draw_rect(wall_r, wall_col)
		UI.draw_washi_grain(self, wall_r, 0.24, Color(1.0, 0.97, 0.90))
		draw_rect(Rect2(wall_r.position.x, wall_r.position.y, wall_r.size.x, 12.0), Color(0.10, 0.06, 0.03, 0.26))
		draw_rect(Rect2(wall_r.position.x, wall_r.position.y, 10.0, wall_r.size.y), Color(0.12, 0.08, 0.05, 0.16))

		# 3. Far-left shoji paper window sliver casting subtle morning sunlight onto alcove wall
		var shoji_r := Rect2(8.0, 24.0, 14.0, 102.0)
		var shoji_col := Color("efe5cc").lerp(Color("66789c"), night * 0.72).lerp(Color("c0cedb"), rain * 0.45)
		draw_rect(shoji_r, shoji_col)
		for sy in [48.0, 74.0, 100.0]:
			draw_rect(Rect2(8.0, sy, 14.0, 1.5), Color("5b3d26", 0.72))
		draw_rect(Rect2(21.0, 22.0, 2.0, 106.0), Color("4f3320", 0.85))
		if day * (1.0 - rain * 0.65) > 0.15:
			var beam_a := day * (1.0 - rain * 0.65) * 0.14
			var beam := PackedVector2Array([
				Vector2(23.0, 28.0), Vector2(96.0, 28.0),
				Vector2(158.0, 130.0), Vector2(23.0, 130.0),
			])
			draw_colored_polygon(beam, Color(1.0, 0.95, 0.78, beam_a))

		# 4. Warm golden oil-lamp bloom spilling softly from the upper-right lamp into the alcove
		ShopCraftChrome.draw_soft_glow(self, Vector2(w - 14.0, 48.0), 156.0 * clampf(lamp_power, 0.7, 1.35), Color(1.0, 0.80, 0.40, clampf((0.12 + night * 0.20 + dusk * 0.08) * lamp_power, 0.08, 0.34)))

		# 5. Live-seasonal Kakejiku hanging scroll (四季水墨挂轴) mounted high & clear behind centerpiece curio
		var sc_cx := (24.0 + (w - 34.0)) * 0.5
		var sc_sway := sin(_t * 1.15) * 1.0 if motion_enabled else 0.0
		var sc_r := Rect2(sc_cx - 42.0 + sc_sway * 0.4, 27.0, 84.0, 64.0)
		draw_circle(Vector2(sc_cx, 23.5), 1.5, Color("c8a052"))
		draw_line(Vector2(sc_cx, 23.5), Vector2(sc_r.position.x + 14.0, sc_r.position.y), Color("7d6342", 0.85), 1.0)
		draw_line(Vector2(sc_cx, 23.5), Vector2(sc_r.end.x - 14.0, sc_r.position.y), Color("7d6342", 0.85), 1.0)
		draw_rect(Rect2(sc_r.position + Vector2(2.0, 3.0), sc_r.size), Color(0.08, 0.05, 0.03, 0.24))
		var mount_col := Color("8b7657").lerp(Color("454454"), night * 0.55)
		draw_rect(sc_r, mount_col)
		draw_rect(Rect2(sc_r.position.x + 1.0, sc_r.position.y + 1.0, sc_r.size.x - 2.0, 1.2), Color("d8bf8a", 0.45))
		var art_r := Rect2(sc_r.position.x + 7.0, sc_r.position.y + 7.0, sc_r.size.x - 14.0, sc_r.size.y - 16.0)
		var art_bg := Color("f3ead6").lerp(Color("8a8a96"), night * 0.45)
		draw_rect(art_r, art_bg)
		BagSceneDioramas._draw_seasonal_branch(self, art_r.get_center() + Vector2(0.0, 1.0), season, _t, motion_enabled, 0.88)
		draw_rect(Rect2(art_r.position.x + 4.0, art_r.end.y - 9.0, 4.5, 4.5), Color("b8382c", 0.80))
		draw_rect(Rect2(sc_r.position.x - 4.0, sc_r.end.y - 2.0, sc_r.size.x + 8.0, 3.6), Color("2c1a10"))
		draw_rect(Rect2(sc_r.position.x - 5.0, sc_r.end.y - 2.0, 3.0, 3.6), Color("e6d7b8"))
		draw_rect(Rect2(sc_r.end.x + 2.0, sc_r.end.y - 2.0, 3.0, 3.6), Color("e6d7b8"))

		# 6. Natural debarked cedar Tokobashira pillar (床柱) framing the right alcove edge
		var pil_r := Rect2(w - 26.0, 22.0, 20.0, 114.0)
		draw_rect(Rect2(pil_r.position.x - 5.0, pil_r.position.y, 5.0, pil_r.size.y), Color(0.08, 0.04, 0.02, 0.30))
		draw_rect(pil_r, Color("5a3821"))
		draw_rect(Rect2(pil_r.position.x + 3.0, pil_r.position.y, 6.0, pil_r.size.y), Color("70492c", 0.65))
		draw_rect(Rect2(pil_r.end.x - 4.0, pil_r.position.y, 3.0, pil_r.size.y), Color("c49658", 0.34 * lamp_power))
		draw_rect(Rect2(pil_r.position.x, pil_r.position.y, 2.5, pil_r.size.y), Color("2e1b0f", 0.80))
		draw_circle(Vector2(pil_r.position.x + 10.0, 68.0), 3.6, Color("3c2313", 0.72))
		draw_circle(Vector2(pil_r.position.x + 10.5, 67.5), 1.4, Color("7d5334", 0.65))

		# 7. Perspective glossy dark-walnut Tokonoma floorboard (胡桃木床板)
		var flr_y := 130.0
		var flr_r := Rect2(6.0, flr_y, w - 12.0, h - flr_y - 24.0)
		draw_rect(flr_r, Color("382315"))
		draw_texture_rect(WALNUT_TEX, flr_r, true, Color(0.95, 0.76, 0.52, 0.24))
		draw_rect(Rect2(flr_r.position.x, flr_y, flr_r.size.x, 3.0), Color(0.05, 0.02, 0.01, 0.56))
		draw_rect(Rect2(flr_r.position.x + 4.0, flr_r.end.y - 2.0, flr_r.size.x - 8.0, 1.5), Color("c49a52", 0.36))
		draw_rect(Rect2(0.0, h - 24.0, w, 24.0), Color("1b110b"))
		draw_rect(Rect2(8.0, h - 24.0, w - 16.0, 1.0), Color("c49c54", 0.42))

		# 8. Top carved cedar Otoshigake beam (落挂梁) with title, active set seal & count (>= 11px floor)
		draw_rect(Rect2(0.0, 0.0, w, 22.0), Color("291a10"))
		draw_rect(Rect2(4.0, 0.0, w - 8.0, 2.0), Color("f2cf78", 0.92 if drop_highlight else 0.54))
		draw_rect(Rect2(0.0, 21.0, w, 1.5), Color("120a05", 0.85))
		var fh: Font = Typography.HEADING
		var fc: Font = Typography.CAPTION
		var title_end_x := 12.0
		if fh != null and not title_text.is_empty():
			Typography.draw_text(self, fh, Vector2(12.0, 15.5), title_text, 12, Color("f6e8cc"))
			title_end_x = 12.0 + Typography.text_width(fh, title_text, 12)
		var count_left_x := w - 12.0
		if fc != null and not count_text.is_empty():
			var cw := Typography.text_width(fc, count_text, 11)
			count_left_x = w - cw - 12.0
			Typography.draw_text(self, fc, Vector2(count_left_x, 15.0), count_text, 11, Color("c8b28e"))
		if fc != null and not active_set_names.is_empty():
			var bx := title_end_x + 10.0
			for sname: String in active_set_names:
				var sw := Typography.text_width(fc, sname, 11)
				var pw := sw + 18.0
				if bx + pw > count_left_x - 10.0:
					break
				var pr := Rect2(bx, 3.0, pw, 16.0)
				draw_rect(Rect2(pr.position + Vector2(0.0, 1.0), pr.size), Color(0.05, 0.02, 0.01, 0.46))
				draw_rect(pr, Color("462e14", 0.94))
				draw_rect(Rect2(pr.position.x + 1.0, pr.position.y, pr.size.x - 2.0, 1.0), Color("f2cf78", 0.72))
				var dc := Vector2(bx + 7.0, 11.0)
				draw_colored_polygon(PackedVector2Array([
					dc + Vector2(0.0, -2.6), dc + Vector2(2.6, 0.0),
					dc + Vector2(0.0, 2.6), dc + Vector2(-2.6, 0.0),
				]), Color("f5d27a", 0.94))
				Typography.draw_text(self, fc, Vector2(bx + 13.0, 14.5), sname, 11, Color("fbe4a2"))
				bx += pw + 6.0

		# 8b. Miniature glowing festival paper lantern on right beam corner during active camp occasions
		if not occasion_id.is_empty():
			var l_sway := sin(_t * 1.9) * 1.4 if motion_enabled else 0.0
			var l_top := Vector2(w - 30.0, 22.0)
			var l_mid := l_top + Vector2(l_sway, 16.0)
			draw_line(l_top, l_mid - Vector2(0.0, 7.0), Color("cfa056", 0.80), 1.2)
			ShopCraftChrome.draw_soft_glow(self, l_mid, 20.0, Color(1.0, 0.72, 0.34, 0.28))
			draw_rect(Rect2(l_mid.x - 5.5, l_mid.y - 6.5, 11.0, 13.0), Color("c4422c", 0.94))
			draw_rect(Rect2(l_mid.x - 3.5, l_mid.y - 4.5, 7.0, 9.0), Color("f6c878", 0.78))
			draw_rect(Rect2(l_mid.x - 4.5, l_mid.y - 7.5, 9.0, 2.0), Color("28180e"))
			draw_rect(Rect2(l_mid.x - 4.5, l_mid.y + 5.5, 9.0, 2.0), Color("28180e"))

		# 9. Active Curio Set Golden Silk Resonance Arcs (雅赏套组空中金韵弧线)
		if not resonance_pairs.is_empty():
			for pair: Vector2i in resonance_pairs:
				if pair.x < entries.size() and pair.y < entries.size():
					var la := _slot_layout(pair.x)
					var lb := _slot_layout(pair.y)
					var p0 := Vector2(float(la.cx), float(la.top_y) - 24.0)
					var p2 := Vector2(float(lb.cx), float(lb.top_y) - 24.0)
					var p1 := (p0 + p2) * 0.5 + Vector2(0.0, -24.0)
					var pts := PackedVector2Array()
					for s_i in range(17):
						var u := float(s_i) / 16.0
						var q := (1.0 - u) * (1.0 - u) * p0 + 2.0 * (1.0 - u) * u * p1 + u * u * p2
						pts.append(q)
					draw_polyline(pts, Color("ffe294", 0.24), 5.0, true)
					draw_polyline(pts, Color("f8d678", 0.86), 1.6, true)
					if motion_enabled:
						var mu := fmod(_t * 0.55, 1.0)
						var mp := (1.0 - mu) * (1.0 - mu) * p0 + 2.0 * (1.0 - mu) * mu * p1 + mu * mu * p2
						draw_circle(mp, 2.4, Color("fff6cf", 0.95))

		# 10. Three Staggered Lacquer Pedestals (高低漆座) + Large 48px Curio Sprites / Brocade Cushions
		for i in range(mini(3, max_slots)):
			var lo := _slot_layout(i)
			var cx: float = float(lo.cx)
			var top_y: float = float(lo.top_y)
			var pw: float = float(lo.pw)
			var ph: float = float(lo.ph)
			var ht: float = float(_hover_t[i]) if motion_enabled else (1.0 if _hover_slot == i else 0.0)
			var has_item := i < entries.size()
			var is_sel := has_item and String(entries[i].id) == selected_curio_id

			draw_rect(Rect2(cx - pw * 0.5 + 2.0, top_y + ph - 1.0, pw, 6.0), Color(0.04, 0.02, 0.01, 0.54))
			draw_rect(Rect2(cx - pw * 0.44, top_y + 5.0, 6.0, ph - 4.0), Color("190e09"))
			draw_rect(Rect2(cx + pw * 0.44 - 6.0, top_y + 5.0, 6.0, ph - 4.0), Color("190e09"))
			var slab_col := Color("3b2214") if i == 2 else Color("23140d")
			if is_sel or ht > 0.1:
				slab_col = slab_col.lightened(0.14 * maxf(ht, 1.0 if is_sel else 0.0))
			draw_rect(Rect2(cx - pw * 0.5, top_y, pw, 9.0), slab_col)
			var rim_a := 0.92 if (is_sel or (drop_highlight and not has_item)) else (0.52 + ht * 0.35)
			draw_rect(Rect2(cx - pw * 0.5 + 1.0, top_y, pw - 2.0, 1.6), Color("e6bd68", rim_a))
			draw_rect(Rect2(cx - pw * 0.36, top_y + 9.0, pw * 0.72, maxf(2.0, ph - 9.0)), Color("1a0f09", 0.85))

			if has_item:
				var ce: Dictionary = entries[i]
				var cid := String(ce.id)
				var is_lifted := (cid == lifted_id)
				var tex: Texture2D = ce.get("icon_tex")
				var in_s := bool(ce.get("in_season", false))
				var lift := ht * 3.0 + (2.0 if is_sel else 0.0)
				if (is_sel or in_s or ht > 0.08) and not is_lifted:
					var gc := Color(1.0, 0.84, 0.44, 0.34 if is_sel else (0.24 if in_s else 0.18 * ht))
					ShopCraftChrome.draw_soft_glow(self, Vector2(cx, top_y - 22.0 - lift), 32.0, gc)
				draw_rect(Rect2(cx - 17.0, top_y - 2.0, 34.0, 3.5), Color(0.04, 0.02, 0.01, 0.22 if is_lifted else 0.52))
				if tex != null:
					var sz := 48.0
					draw_texture_rect(tex, Rect2(roundf(cx - sz * 0.5), roundf(top_y - sz + 4.0 - lift), sz, sz), false, Color(1, 1, 1, 0.25 if is_lifted else 1.0))
				# Single-character seasonal stamp (10px micro-badge floor)
				if in_s and not is_lifted and fc != null and not season_tag.is_empty():
					var tr := Rect2(cx + pw * 0.5 - 15.0, top_y - 44.0 - lift, 15.0, 15.0)
					draw_rect(tr, Color("a63826", 0.92))
					draw_rect(Rect2(tr.position.x, tr.position.y, tr.size.x, 1.0), Color("f7d88a", 0.85))
					Typography.draw_text(self, fc, Vector2(tr.position.x + 2.5, tr.position.y + 11.5), season_tag, 10, Color("fff0c8"))
				if fc != null:
					var cap_txt := again_remove_hint if (ht > 0.35 and is_sel and not again_remove_hint.is_empty()) else String(ce.get("name", ""))
					var cap_col := Color("fae098") if (ht > 0.35 and is_sel) else (Color("f6e4bc") if is_sel else Color("d8c5a6"))
					Typography.draw_centered_caption(self, Vector2(cx, h - 32.0), pw + 18.0, fc, cap_txt, 11, cap_col)
			else:
				var cush_r := Rect2(cx - 24.0, top_y - 7.0, 48.0, 7.0)
				var glow_empty := drop_highlight or (can_place_selected and ht > 0.1)
				if glow_empty:
					ShopCraftChrome.draw_soft_glow(self, Vector2(cx, top_y - 8.0), 30.0, Color(1.0, 0.84, 0.44, 0.28 + ht * 0.18))
				draw_rect(cush_r, Color("3c485e") if not glow_empty else Color("5c4226"))
				draw_rect(Rect2(cush_r.position.x + 2.0, cush_r.position.y, cush_r.size.x - 4.0, 1.5), Color("d6b268", 0.72 if glow_empty else 0.34))
				draw_circle(Vector2(cush_r.position.x + 1.0, cush_r.end.y - 1.0), 1.6, Color("c49a4e", 0.75))
				draw_circle(Vector2(cush_r.end.x - 1.0, cush_r.end.y - 1.0), 1.6, Color("c49a4e", 0.75))
				if fc != null and glow_empty and not drop_hint.is_empty():
					Typography.draw_centered_caption(self, Vector2(cx, h - 32.0), pw + 18.0, fc, drop_hint, 11, Color("f6dc9c"))


## ── 2. 旅人织锦角带与根付丝绦台（角带 + 黄铜带留 + 三股组纽垂绳 + 阻尼微摆信物）────
class KeepsakeObiStage extends Control:
	signal keepsake_focused(keepsake_id: String)
	signal keepsake_remove_requested(keepsake_id: String)
	signal keepsake_equip_requested(slot_idx: int)
	signal keepsake_drag_out_started(keepsake_id: String, icon_tex: Texture2D, global_pos: Vector2)

	var season := 0
	var daylight := Vector3(0.05, 0.08, 0.16)
	var rain_rate := 0.0
	var snow_rate := 0.0
	var lamp_power := 1.0
	var occasion_id := ""
	var drop_highlight := false
	var lifted_id := ""
	var motion_enabled := true:
		set(value):
			motion_enabled = value
			if not motion_enabled:
				_angles = [0.0, 0.0, 0.0]
				_ang_vels = [0.0, 0.0, 0.0]
			_sync_playback()
			queue_redraw()
	var _t := 0.0
	var _redraw_clock := MotionGuard.RedrawClock.new()

	var title_text := ""
	var count_text := ""
	var drop_hint := ""
	var again_remove_hint := ""
	var keepsake_bonus_lbl: Label

	var entries: Array[Dictionary] = [] # [{id, name, icon_tex}]
	var max_slots := 3
	var selected_keepsake_id := ""
	var can_equip_selected := false

	var _hover_slot := -1
	var _angles := [0.0, 0.0, 0.0]
	var _ang_vels := [0.0, 0.0, 0.0]
	var _press_slot := -1
	var _press_pos := Vector2.ZERO
	var _drag_out_emitted := false

	const CORD_COLORS := [Color("b83e30"), Color("c99c46"), Color("4a738d")]

	func apply_desk_env(env: Dictionary) -> void:
		BagSceneDioramas._apply_env_to(self, env)

	func set_drop_highlight(active: bool) -> void:
		if drop_highlight != active:
			drop_highlight = active
			queue_redraw()

	func set_lifted_id(item_id: String) -> void:
		if lifted_id != item_id:
			lifted_id = item_id
			queue_redraw()

	func _sync_playback() -> void:
		set_process(motion_enabled and MotionGuard.visible(self))

	func _init() -> void:
		name = "KeepsakeEquipStrip"
		visible = false
		custom_minimum_size = Vector2(0, 192)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

		keepsake_bonus_lbl = Label.new()
		keepsake_bonus_lbl.name = "KeepsakeBonusSummary"
		keepsake_bonus_lbl.visible = false
		keepsake_bonus_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		keepsake_bonus_lbl.offset_left = 12
		keepsake_bonus_lbl.offset_right = -12
		keepsake_bonus_lbl.offset_top = -22
		keepsake_bonus_lbl.offset_bottom = -3
		keepsake_bonus_lbl.clip_text = true
		keepsake_bonus_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		keepsake_bonus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Typography.apply(keepsake_bonus_lbl, &"caption", 11)
		UI.set_ink(keepsake_bonus_lbl, Color("e8ca82"))
		add_child(keepsake_bonus_lbl)

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)
		_sync_playback()
		mouse_exited.connect(func():
			_hover_slot = -1
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			queue_redraw())

	func impulse_slot(idx: int, strength := 2.4) -> void:
		if not motion_enabled or idx < 0 or idx >= 3:
			return
		_ang_vels[idx] = float(_ang_vels[idx]) + strength
		set_process(true)

	func _process(delta: float) -> void:
		if not motion_enabled:
			return
		var dt := minf(delta, 0.05)
		_t += dt
		var moving := false
		for i in range(3):
			var rest := sin(_t * (1.35 + float(i) * 0.25) + float(i) * 1.6) * 0.035
			var a := float(_angles[i])
			var v := float(_ang_vels[i])
			var acc := -28.0 * (a - rest) - 5.2 * v
			v += acc * dt
			a += v * dt
			_angles[i] = clampf(a, -0.34, 0.34)
			_ang_vels[i] = v
			if absf(v) > 0.01 or absf(a - rest) > 0.008:
				moving = true
		if moving or _redraw_clock.step(dt):
			queue_redraw()

	func _cord_anchor(idx: int) -> Vector2:
		var w := maxf(240.0, size.x)
		var frac: float = [0.20, 0.50, 0.80][clampi(idx, 0, 2)]
		return Vector2(w * frac, 60.0)

	func slot_global_center(idx: int) -> Vector2:
		var anc := _cord_anchor(idx)
		return global_position + anc + Vector2(0.0, 56.0)

	func _hit_slot(local_pos: Vector2) -> int:
		for i in range(mini(3, max_slots)):
			var anc := _cord_anchor(i)
			var hr := Rect2(anc.x - 42.0, anc.y - 4.0, 84.0, 96.0)
			if hr.has_point(local_pos):
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var mp := (event as InputEventMouseMotion).position
			var hs := _hit_slot(mp)
			if hs != _hover_slot:
				_hover_slot = hs
				if hs >= 0:
					impulse_slot(hs, 1.3 if (hs % 2 == 0) else -1.3)
				queue_redraw()
			var interactive := (hs >= 0 and hs < entries.size()) or (hs >= entries.size() and hs >= 0 and can_equip_selected)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW
			if _press_slot >= 0 and _press_slot < entries.size() and not _drag_out_emitted and mp.distance_to(_press_pos) > 10.0:
				_drag_out_emitted = true
				var ke: Dictionary = entries[_press_slot]
				keepsake_drag_out_started.emit(String(ke.id), ke.get("icon_tex"), get_global_transform() * mp)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press_slot = _hit_slot(mb.position)
					_press_pos = mb.position
					_drag_out_emitted = false
				else:
					if _drag_out_emitted:
						_drag_out_emitted = false
						_press_slot = -1
						return
					var rel := _hit_slot(mb.position)
					if _press_slot >= 0 and rel == _press_slot:
						if _press_slot < entries.size():
							var kid := String(entries[_press_slot].id)
							impulse_slot(_press_slot, 2.2)
							if kid == selected_keepsake_id:
								keepsake_remove_requested.emit(kid)
							else:
								keepsake_focused.emit(kid)
						elif can_equip_selected:
							impulse_slot(_press_slot, 2.6)
							keepsake_equip_requested.emit(_press_slot)
						accept_event()
					_press_slot = -1

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 120.0 or h < 90.0:
			return
		var night := clampf(daylight.z, 0.0, 1.0)

		# 1. Deep dark-walnut frame with inset woven linen backing cloth behind hanging keepsakes
		draw_rect(Rect2(0.0, 0.0, w, h), Color("241710"))
		draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, Vector2(w, h)), true, Color(0.84, 0.64, 0.46, 0.20))
		var linen_r := Rect2(8.0, 56.0, w - 16.0, h - 82.0)
		draw_rect(linen_r, Color("2e221a"))
		UI.draw_washi_grain(self, linen_r, 0.10, Color(0.95, 0.88, 0.76))
		draw_rect(Rect2(linen_r.position.x, linen_r.position.y, linen_r.size.x, 8.0), Color(0.05, 0.02, 0.01, 0.36))
		ShopCraftChrome.draw_soft_glow(self, Vector2(w - 16.0, 56.0), 160.0 * clampf(lamp_power, 0.7, 1.35), Color(1.0, 0.78, 0.38, clampf((0.10 + night * 0.16) * lamp_power, 0.08, 0.28)))

		# Top header strip (>= 11px floor)
		draw_rect(Rect2(0.0, 0.0, w, 22.0), Color("291911"))
		draw_rect(Rect2(4.0, 0.0, w - 8.0, 2.0), Color("e86d54", 0.92 if drop_highlight else 0.56))
		var fh: Font = Typography.HEADING
		var fc: Font = Typography.CAPTION
		if fh != null and not title_text.is_empty():
			Typography.draw_text(self, fh, Vector2(12.0, 15.5), title_text, 12, Color("f6e8cc"))
		if fc != null and not count_text.is_empty():
			var cw := Typography.text_width(fc, count_text, 11)
			Typography.draw_text(self, fc, Vector2(w - cw - 12.0, 15.0), count_text, 11, Color("c8b28e"))

		# 2. Horizontal Woven Brocade Traveler's Obi Sash (和风织锦角带)
		var obi_r := Rect2(8.0, 27.0, w - 16.0, 32.0)
		draw_rect(Rect2(obi_r.position + Vector2(0.0, 4.0), obi_r.size), Color(0.04, 0.02, 0.01, 0.54))
		draw_rect(obi_r, Color("1f2d42"))
		var dia_col := Color("cfa24e", 0.24)
		for ox in range(int(obi_r.position.x) + 12, int(obi_r.end.x) - 10, 18):
			var oc := Vector2(float(ox), obi_r.position.y + 16.0)
			var pts := PackedVector2Array([
				oc + Vector2(0, -7), oc + Vector2(6, 0), oc + Vector2(0, 7), oc + Vector2(-6, 0),
			])
			draw_colored_polygon(pts, dia_col)
			draw_circle(oc, 1.3, Color("e6c278", 0.34))
		draw_rect(Rect2(obi_r.position.x, obi_r.position.y, obi_r.size.x, 2.2), Color("d6aa56", 0.72))
		draw_rect(Rect2(obi_r.position.x, obi_r.end.y - 2.2, obi_r.size.x, 2.2), Color("d6aa56", 0.65))
		var mid_y := obi_r.position.y + obi_r.size.y * 0.5
		draw_rect(Rect2(obi_r.position.x, mid_y - 2.2, obi_r.size.x, 4.4), Color("963226"))
		draw_rect(Rect2(obi_r.position.x, mid_y - 2.2, obi_r.size.x, 1.2), Color("df725c", 0.65))
		var cl_r := Rect2(w * 0.5 - 16.0, mid_y - 9.0, 32.0, 18.0)
		draw_rect(Rect2(cl_r.position + Vector2(1.0, 2.0), cl_r.size), Color(0.04, 0.02, 0.01, 0.48))
		draw_rect(cl_r, Color("9e7434"))
		draw_rect(Rect2(cl_r.position.x + 2.0, cl_r.position.y + 1.5, cl_r.size.x - 4.0, 2.0), Color("f2d07e", 0.80))
		draw_circle(cl_r.get_center(), 4.2, Color("d8ac54"))
		draw_circle(cl_r.get_center() + Vector2(-1.0, -1.0), 1.6, Color("fff0bd", 0.85))

		# Bottom plinth band hosting keepsake_bonus_lbl
		draw_rect(Rect2(0.0, h - 24.0, w, 24.0), Color("1d120c"))
		draw_rect(Rect2(8.0, h - 24.0, w - 16.0, 1.0), Color("d86b52", 0.36))

		# 3. Three Braided Silk Cords (三股组纽) + Dangling 48px Keepsakes / Empty Brass Rings
		for i in range(mini(3, max_slots)):
			var anc := _cord_anchor(i)
			var ang: float = float(_angles[i]) if motion_enabled else 0.0
			var cord_col: Color = CORD_COLORS[i % CORD_COLORS.size()]
			var has_item := i < entries.size()
			var is_sel := has_item and String(entries[i].id) == selected_keepsake_id
			var is_hov := (_hover_slot == i)

			draw_arc(anc, 4.2, 0.0, TAU, 14, Color("dfb862"), 1.8, true)

			var cord_len := 28.0
			var dir := Vector2(sin(ang), cos(ang))
			var knot_pt := anc + dir * cord_len
			var item_pt := anc + dir * (cord_len + 28.0)

			draw_line(anc + Vector2(3.0, 5.0), knot_pt + Vector2(5.0, 8.0), Color(0.04, 0.02, 0.01, 0.36), 3.0, true)
			draw_line(anc + Vector2(0.0, 3.0), knot_pt, cord_col, 2.8, true)
			for seg in range(1, 5):
				var sp := anc.lerp(knot_pt, float(seg) / 5.0)
				draw_circle(sp, 1.1, cord_col.lightened(0.32))
			draw_line(knot_pt, knot_pt + Vector2(-4.5, 9.0), cord_col.darkened(0.12), 1.3, true)
			draw_line(knot_pt, knot_pt + Vector2(4.5, 9.0), cord_col.darkened(0.12), 1.3, true)
			draw_circle(knot_pt + Vector2(-3.2, -1.0), 2.5, cord_col)
			draw_circle(knot_pt + Vector2(3.2, -1.0), 2.5, cord_col)
			draw_circle(knot_pt + Vector2(0.0, 2.2), 2.4, cord_col.lightened(0.10))
			draw_circle(knot_pt, 1.8, Color("e6bd68"))

			if has_item:
				var ke: Dictionary = entries[i]
				var kid := String(ke.id)
				var is_lifted := (kid == lifted_id)
				var tex: Texture2D = ke.get("icon_tex")
				if (is_sel or is_hov) and not is_lifted:
					ShopCraftChrome.draw_soft_glow(self, item_pt, 32.0, Color(1.0, 0.80, 0.46, 0.34 if is_sel else 0.22))
				draw_circle(item_pt + Vector2(4.0, 12.0), 17.0, Color(0.04, 0.02, 0.01, 0.18 if is_lifted else 0.42))
				if tex != null:
					draw_set_transform(item_pt, -ang * 0.85, Vector2.ONE)
					draw_texture_rect(tex, Rect2(-24.0, -24.0, 48.0, 48.0), false, Color(1, 1, 1, 0.25 if is_lifted else 1.0))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if fc != null:
					var cap_txt := again_remove_hint if (is_hov and is_sel and not again_remove_hint.is_empty()) else String(ke.get("name", ""))
					var cap_col := Color("fae098") if (is_hov and is_sel) else (Color("f6e4bc") if is_sel else Color("d8c5a6"))
					Typography.draw_centered_caption(self, Vector2(anc.x, h - 30.0), 110.0, fc, cap_txt, 11, cap_col)
			else:
				var ring_pt := anc + dir * (cord_len + 13.0)
				var glow_e := drop_highlight or (can_equip_selected and is_hov)
				if glow_e:
					ShopCraftChrome.draw_soft_glow(self, ring_pt, 24.0, Color(1.0, 0.78, 0.42, 0.34))
				draw_circle(ring_pt + Vector2(3.0, 6.0), 10.0, Color(0.04, 0.02, 0.01, 0.34))
				var rc := Color("f0cb78") if glow_e else Color("9e7d4a", 0.78)
				draw_arc(ring_pt, 10.5, 0.0, TAU, 20, rc, 2.2, true)
				draw_arc(ring_pt, 10.5, -2.4, -0.8, 8, Color("fff2c4", 0.75 if glow_e else 0.35), 1.4, true)
				if fc != null and glow_e and not drop_hint.is_empty():
					Typography.draw_centered_caption(self, Vector2(anc.x, h - 30.0), 110.0, fc, drop_hint, 11, Color("f6dc9c"))


## ── 3. 旅人案头静物小景（非珍玩/信物页：温茶碗升烟 + 四季折枝花 + 生效符令微缩器物）──
class DeskStillLifeStage extends Control:
	signal charm_clicked(item_id: String)

	var season := 0
	var daylight := Vector3(0.05, 0.08, 0.16)
	var rain_rate := 0.0
	var snow_rate := 0.0
	var lamp_power := 1.0
	var occasion_id := ""
	var drop_highlight := false
	var lifted_id := ""
	var motion_enabled := true:
		set(value):
			motion_enabled = value
			_sync_playback()
			queue_redraw()
	var _t := 0.0
	var _redraw_clock := MotionGuard.RedrawClock.new()

	var title_text := ""
	var quiet_text := ""
	var charms: Dictionary = {} # {fortune_wins, edict_wins, drum_wins, temper_ready}
	var status_lbl: Label
	var _charm_hits: Array[Dictionary] = []

	func apply_desk_env(env: Dictionary) -> void:
		BagSceneDioramas._apply_env_to(self, env)

	func set_drop_highlight(active: bool) -> void:
		drop_highlight = active

	func set_lifted_id(item_id: String) -> void:
		lifted_id = item_id

	func _sync_playback() -> void:
		set_process(motion_enabled and MotionGuard.visible(self))

	func _ready() -> void:
		MotionGuard.bind(self, _sync_playback)
		_sync_playback()

	func _init() -> void:
		name = "DeskAmbientPlaque"
		visible = true
		custom_minimum_size = Vector2(0, 82)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

		status_lbl = Label.new()
		status_lbl.name = "DeskStillLifeStatus"
		status_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		status_lbl.offset_left = 92
		status_lbl.offset_right = -10
		status_lbl.offset_top = -25
		status_lbl.offset_bottom = -6
		status_lbl.clip_text = true
		status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Typography.apply(status_lbl, &"caption", 11)
		UI.set_ink(status_lbl, Color("dcc8a6"))
		add_child(status_lbl)

	func _hit_charm(pos: Vector2) -> String:
		for ch: Dictionary in _charm_hits:
			if (ch.rect as Rect2).has_point(pos):
				return String(ch.id)
		return ""

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var cid := _hit_charm((event as InputEventMouseMotion).position)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not cid.is_empty() else Control.CURSOR_ARROW
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var cid := _hit_charm(mb.position)
				if not cid.is_empty():
					charm_clicked.emit(cid)
					accept_event()

	func set_status_copy(text: String) -> void:
		UI.set_copy(status_lbl, text if not text.is_empty() else quiet_text)
		queue_redraw()

	func _process(delta: float) -> void:
		if not motion_enabled:
			return
		_t += delta
		if _redraw_clock.step(delta):
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 100.0:
			return
		draw_rect(Rect2(0.0, 2.0, w, h - 2.0), Color(0.03, 0.015, 0.01, 0.38))
		draw_rect(Rect2(0.0, 0.0, w, h - 2.0), Color("241810", 0.88))
		draw_texture_rect(WALNUT_TEX, Rect2(0.0, 0.0, w, h - 2.0), true, Color(0.84, 0.66, 0.48, 0.16))
		draw_rect(Rect2(8.0, 0.0, w - 16.0, 1.2), Color("cfa658", 0.40))
		draw_rect(Rect2(0.0, 8.0, 2.5, h - 18.0), Color("b84434", 0.78))

		# 1. Handmade Raku/Celadon Warm Tea Cup (温茶碗) on dark wood saucer at left
		var tc := Vector2(30.0, 42.0)
		draw_circle(tc + Vector2(1.0, 4.0), 15.0, Color(0.04, 0.02, 0.01, 0.44))
		draw_circle(tc, 14.0, Color("3c2415"))
		draw_circle(tc, 10.5, Color("5a7464"))
		draw_circle(tc, 8.2, Color("6c5a2c"))
		draw_arc(tc, 9.5, -2.5, -0.7, 10, Color("b4cab8", 0.65), 1.2, true)
		if motion_enabled:
			for si in range(2):
				var ph := fmod(_t * 0.75 + float(si) * 0.5, 1.0)
				var sx := tc.x - 3.0 + float(si) * 6.0 + sin(_t * 2.4 + float(si) * 2.0) * 2.5
				var sy := tc.y - 6.0 - ph * 16.0
				draw_circle(Vector2(sx, sy), 2.2 + ph * 1.8, Color(0.95, 0.92, 0.86, (1.0 - ph) * 0.24))

		# 2. Miniature Glazed Ceramic Bud Vase with Seasonal Sprig (应季折枝花瓶)
		var vc := Vector2(66.0, 44.0)
		draw_circle(vc + Vector2(2.0, 4.0), 9.0, Color(0.04, 0.02, 0.01, 0.38))
		draw_circle(vc, 8.0, Color("9ab0a4"))
		draw_circle(vc - Vector2(1.5, 1.5), 4.5, Color("d4e2d8", 0.55))
		draw_circle(vc, 3.6, Color("2e2218"))
		draw_line(vc, vc + Vector2(3.0, -14.0), Color("463128"), 1.6, true)
		BagSceneDioramas._draw_seasonal_branch(self, vc + Vector2(4.0, -14.0), season, _t, motion_enabled, 0.62)
		if rain_rate > 0.2:
			var dc := Vector2(96.0, 22.0)
			draw_line(Vector2(dc.x, 4.0), dc - Vector2(0.0, 5.0), Color("e2d8c5", 0.75), 1.0)
			draw_circle(dc, 4.2, Color("f4eee0"))
			var skirt := PackedVector2Array([dc + Vector2(-3.0, 3.0), dc + Vector2(3.0, 3.0), dc + Vector2(5.5, 12.0), dc + Vector2(-5.5, 12.0)])
			draw_colored_polygon(skirt, Color("eae2d0"))

		# 3. Physical Miniature Charm Props for Active Buffs (>= 11px counter floor, clickable to focus supply!)
		_charm_hits.clear()
		var props: Array[Dictionary] = []
		if int(charms.get("fortune_wins", 0)) > 0:
			props.append({"id": "fortune_omamori", "col": Color("b83a2c"), "accent": Color("f0cb72"), "n": int(charms.get("fortune_wins", 0)), "shape": "omamori"})
		if int(charms.get("edict_wins", 0)) > 0:
			props.append({"id": "swift_edict", "col": Color("8d5c2a"), "accent": Color("f6df98"), "n": int(charms.get("edict_wins", 0)), "shape": "scroll"})

		var fc: Font = Typography.CAPTION
		var px := 108.0 if rain_rate > 0.2 else 94.0
		for p: Dictionary in props:
			if px + 34.0 > w - 10.0:
				break
			var pc := Vector2(px + 10.0, 27.0)
			_charm_hits.append({"rect": Rect2(px - 2.0, 12.0, 38.0, 30.0), "id": String(p.id)})
			match String(p.shape):
				"omamori":
					draw_rect(Rect2(pc.x - 6.0, pc.y - 9.0, 12.0, 17.0), p.col)
					draw_rect(Rect2(pc.x - 4.0, pc.y - 4.0, 8.0, 2.0), p.accent)
				"scroll":
					draw_rect(Rect2(pc.x - 7.0, pc.y - 6.0, 14.0, 11.0), p.col)
					draw_rect(Rect2(pc.x - 8.0, pc.y - 7.0, 2.5, 13.0), p.accent)
					draw_rect(Rect2(pc.x + 5.5, pc.y - 7.0, 2.5, 13.0), p.accent)
				"drum":
					draw_circle(pc, 7.5, p.col)
					draw_circle(pc, 5.2, p.accent)
					draw_circle(pc, 2.0, p.col)
				_:
					draw_circle(pc, 7.0, p.col)
					draw_circle(pc, 4.5, p.accent)
			if fc != null:
				Typography.draw_text(self, fc, Vector2(pc.x + 9.0, pc.y + 4.5), "×%d" % int(p.n), 11, Color("f0d79e"))
			px += 42.0
