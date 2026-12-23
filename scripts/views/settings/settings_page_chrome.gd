extends RefCounted
## Stateless visual chrome, bespoke StyleBoxes, and cached pixel icons for SettingsPage.
## Receives `page` by method argument only (zero cyclic strong references).

const Sheet = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const HANDBOOK := {
	"battle":"expedition", "idle":"camp", "level":"roster", "career":"roster",
	"camp":"camp", "gear":"forge", "race":"pvp", "controls":""
}
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CacheRegistry = preload("res://scripts/services/cache_registry.gd")

const INK_RULE := Color(0.35, 0.26, 0.17, 0.11)
const VERMILION := Color("9e4232")
const QUIET_DOT := Color(0.56, 0.44, 0.30, 0.62)
const NOTE_INK := Color("685b4a")
const LINK_INK := Color("735b42")

static var _icon_cache: Dictionary = {}
static var _cache_registered := false


static func _static_init() -> void:
	if not _cache_registered:
		_cache_registered = true
		CacheRegistry.register(clear_cache)


static func clear_cache() -> void:
	_icon_cache.clear()


## Woven washi/silk bookmark strip sitting directly on the left folio page.
class FolioTabStyle extends StyleBox:
	var active := false
	var hovered := false

	func _draw(canvas: RID, rect: Rect2) -> void:
		if rect.size.x < 16.0 or rect.size.y < 14.0:
			return
		var x := rect.position.x
		var y := rect.position.y
		var r := rect.end.x
		var b := rect.end.y
		if active:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 1.0, y + 2.0, rect.size.x - 1.0, rect.size.y), Color(0.16, 0.10, 0.05, 0.14))
			var pts := PackedVector2Array([
				Vector2(x + 2.0, y), Vector2(r - 3.0, y),
				Vector2(r, y + 3.0), Vector2(r, b - 3.0),
				Vector2(r - 3.0, b), Vector2(x + 2.0, b),
				Vector2(x, b - 2.0), Vector2(x, y + 2.0),
			])
			RenderingServer.canvas_item_add_polygon(canvas, pts, PackedColorArray([
				Color("fbf6e8"), Color("f8f1df"),
				Color("f5edd9"), Color("efe4cc"),
				Color("ece0c6"), Color("f3ead6"),
				Color("f3ead6"), Color("fbf6e8"),
			]))
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 2.0, y, rect.size.x - 5.0, 1.0), Color(1.0, 0.99, 0.95, 0.85))
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x, y + 4.0, 3.5, maxf(4.0, rect.size.y - 8.0)), Color("9e4232"))
			var eye := Vector2(r - 11.0, rect.get_center().y)
			RenderingServer.canvas_item_add_circle(canvas, eye, 2.2, Color(0.32, 0.22, 0.12, 0.25))
			RenderingServer.canvas_item_add_circle(canvas, eye, 1.3, Color("d4a44a"))
		elif hovered:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 2.0, y + 1.0, rect.size.x - 4.0, rect.size.y - 2.0), Color(0.38, 0.28, 0.18, 0.08))
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 2.0, y + 6.0, 2.0, maxf(4.0, rect.size.y - 12.0)), Color(0.62, 0.26, 0.20, 0.42))


## Carved ivory-and-cedar plaque StyleBox for OptionButton dropdowns (zero wireframe border).
class CarvedOptionStyle extends StyleBox:
	var hovered := false
	var pressed := false

	func _draw(canvas: RID, rect: Rect2) -> void:
		if rect.size.x < 12.0 or rect.size.y < 12.0:
			return
		var x := rect.position.x
		var y := rect.position.y
		var r := rect.end.x
		var b := rect.end.y
		var c := 2.5
		if not pressed:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 1.0, y + 2.0, rect.size.x - 2.0, rect.size.y), Color(0.18, 0.12, 0.06, 0.14))
		var pts := PackedVector2Array([
			Vector2(x + c, y), Vector2(r - c, y),
			Vector2(r, y + c), Vector2(r, b - c),
			Vector2(r - c, b), Vector2(x + c, b),
			Vector2(x, b - c), Vector2(x, y + c),
		])
		var top_col := Color("ece1c9") if pressed else (Color("fdf9ee") if hovered else Color("f8f1df"))
		var bot_col := Color("e2d5b8") if pressed else (Color("efe4cb") if hovered else Color("eadec3"))
		RenderingServer.canvas_item_add_polygon(canvas, pts, PackedColorArray([
			top_col, top_col, top_col, bot_col, bot_col, bot_col, bot_col, top_col
		]))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + c, y, rect.size.x - c * 2.0, 1.0), Color(1.0, 0.99, 0.95, 0.85))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + c, b - 2.0, rect.size.x - c * 2.0, 2.0), Color("c9b898"))


## Bespoke physical instrument gauge track for Almanac calibration sliders.
class GaugeTrackStyle extends StyleBox:
	var mode := "wind"

	func _draw(canvas: RID, rect: Rect2) -> void:
		if rect.size.x < 16.0:
			return
		var x := rect.position.x
		var cy := floorf(rect.get_center().y)
		var w := rect.size.x
		var h := 7.0
		var ty := cy - 3.5
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, ty - 1.0, w, 1.0), Color(0.20, 0.14, 0.08, 0.24))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, ty + h, w, 1.0), Color(1.0, 0.98, 0.92, 0.55))
		if mode == "temperature":
			var stops := [Color("598db6"), Color("9ab8c2"), Color("e3d8ba"), Color("d9985a"), Color("b54932")]
			_draw_gradient_bar(canvas, Rect2(x, ty, w, h), stops)
			var zero_x := floorf(x + w * (20.0 / 60.0))
			RenderingServer.canvas_item_add_rect(canvas, Rect2(zero_x, ty - 2.0, 1.5, h + 4.0), Color("3c2f24"))
		elif mode == "time":
			var stops := [Color("273552"), Color("475d82"), Color("d98c5c"), Color("8ebad6"), Color("78a9cc"), Color("cc7249"), Color("344668"), Color("273552")]
			_draw_gradient_bar(canvas, Rect2(x, ty, w, h), stops)
			for frac in [0.25, 0.50, 0.75]:
				var tx := floorf(x + w * float(frac))
				RenderingServer.canvas_item_add_rect(canvas, Rect2(tx, ty - 2.0, 1.2, h + 4.0), Color(0.24, 0.18, 0.12, 0.55))
		else:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x, ty, w, h), Color("d7cab0"))
			for frac in [0.25, 0.50, 0.75]:
				var tx := floorf(x + w * float(frac))
				RenderingServer.canvas_item_add_rect(canvas, Rect2(tx, ty + 1.0, 1.0, h - 2.0), Color(0.32, 0.24, 0.16, 0.24))

	func _draw_gradient_bar(canvas: RID, r: Rect2, stops: Array) -> void:
		var segs := stops.size() - 1
		if segs <= 0:
			return
		var seg_w := r.size.x / float(segs)
		for i in segs:
			var sx := r.position.x + float(i) * seg_w
			var ex := r.end.x if i == segs - 1 else sx + seg_w
			var c0: Color = stops[i]
			var c1: Color = stops[i + 1]
			RenderingServer.canvas_item_add_polygon(canvas, PackedVector2Array([
				Vector2(sx, r.position.y), Vector2(ex, r.position.y),
				Vector2(ex, r.end.y), Vector2(sx, r.end.y),
			]), PackedColorArray([c0, c1, c1, c0]))


## Tear-off Japanese desk calendar sheet with vermilion top band, brass corner rivets & perforations.
class CalendarCardStyle extends StyleBox:
	func _draw(canvas: RID, rect: Rect2) -> void:
		if rect.size.x < 12.0 or rect.size.y < 28.0:
			return
		var x := rect.position.x
		var y := rect.position.y
		var r := rect.end.x
		var b := rect.end.y
		var cut := 2.5
		var oct := func(rc: Rect2) -> PackedVector2Array:
			return PackedVector2Array([
				Vector2(rc.position.x + cut, rc.position.y), Vector2(rc.end.x - cut, rc.position.y),
				Vector2(rc.end.x, rc.position.y + cut), Vector2(rc.end.x, rc.end.y - cut),
				Vector2(rc.end.x - cut, rc.end.y), Vector2(rc.position.x + cut, rc.end.y),
				Vector2(rc.position.x, rc.end.y - cut), Vector2(rc.position.x, rc.position.y + cut),
			])
		RenderingServer.canvas_item_add_polygon(canvas, oct.call(Rect2(x + 2.0, y + 4.0, rect.size.x - 4.0, rect.size.y)), PackedColorArray([Color(0.22, 0.16, 0.10, 0.14)]))
		RenderingServer.canvas_item_add_polygon(canvas, oct.call(Rect2(x + 1.0, y + 2.0, rect.size.x - 2.0, rect.size.y)), PackedColorArray([Color("e6dcc5")]))
		RenderingServer.canvas_item_add_polygon(canvas, oct.call(rect), PackedColorArray([Color("fbf6e9")]))
		var band_h := 24.0
		var band := PackedVector2Array([
			Vector2(x + cut, y), Vector2(r - cut, y),
			Vector2(r, y + cut), Vector2(r, y + band_h),
			Vector2(x, y + band_h), Vector2(x, y + cut),
		])
		RenderingServer.canvas_item_add_polygon(canvas, band, PackedColorArray([Color("9c4031")]))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 3.0, y, rect.size.x - 6.0, 1.0), Color(1.0, 0.95, 0.85, 0.34))
		for hx in [x + 7.5, r - 7.5]:
			RenderingServer.canvas_item_add_circle(canvas, Vector2(hx, y + 6.0), 2.0, Color(0.14, 0.07, 0.04, 0.42))
			RenderingServer.canvas_item_add_circle(canvas, Vector2(hx, y + 6.0), 1.3, Color("d4b678"))
		var px := x + 7.0
		while px < r - 7.0:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(px, y + band_h + 1.5, 3.0, 1.0), Color(0.45, 0.36, 0.25, 0.26))
			px += 6.5
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + cut, b - 1.0, rect.size.x - cut * 2.0, 1.0), Color(0.32, 0.24, 0.16, 0.16))


## Bevelled thin ivory physical keycap tile (lightweight, zero wireframe border).
class KeycapStyle extends StyleBox:
	func _draw(canvas: RID, rect: Rect2) -> void:
		if rect.size.x < 8.0 or rect.size.y < 8.0:
			return
		var x := rect.position.x
		var y := rect.position.y
		var r := rect.end.x
		var b := rect.end.y
		var c := 2.5
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 0.5, y + 1.8, rect.size.x - 1.0, rect.size.y - 0.5), Color(0.16, 0.11, 0.06, 0.09))
		var body := PackedVector2Array([
			Vector2(x + c, y), Vector2(r - c, y),
			Vector2(r, y + c), Vector2(r, b - c),
			Vector2(r - c, b), Vector2(x + c, b),
			Vector2(x, b - c), Vector2(x, y + c),
		])
		RenderingServer.canvas_item_add_polygon(canvas, body, PackedColorArray([
			Color("fdf9ee"), Color("fdf9ee"),
			Color("f7f0df"), Color("efe5ce"),
			Color("ece0c6"), Color("ece0c6"),
			Color("efe5ce"), Color("f7f0df"),
		]))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + c, y, rect.size.x - c * 2.0, 1.0), Color(1.0, 0.99, 0.96, 0.88))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + c, b - 1.5, rect.size.x - c * 2.0, 1.5), Color("d8cab0"))


## Japanese Daifukucho (大福帳) ruled merchant ledger sheet drawn BEHIND EconomySummary text.
class DaifukuchoLedgerStyle extends StyleBox:
	func _draw(canvas: RID, rect: Rect2) -> void:
		var x := rect.position.x
		var y := rect.position.y
		var w := rect.size.x
		var h := rect.size.y
		if w < 40.0 or h < 32.0:
			return
		RenderingServer.canvas_item_add_rect(canvas, rect, Color("f4ecda"))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, y, w, 1.5), Color(0.24, 0.17, 0.10, 0.10))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, y + h - 1.0, w, 1.0), Color(1.0, 0.98, 0.93, 0.60))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 10.0, y + 10.0, w - 20.0, 1.2), Color(0.62, 0.26, 0.20, 0.24))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 10.0, y + 13.0, w - 20.0, 1.0), Color(0.62, 0.26, 0.20, 0.12))
		var ly := y + 40.0
		while ly < y + h - 8.0:
			RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 14.0, floorf(ly), w - 28.0, 1.0), Color(0.36, 0.27, 0.18, 0.075))
			ly += 24.0
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x + 10.0, y + 10.0, 1.0, h - 18.0), Color(0.62, 0.26, 0.20, 0.16))


static func _cached_icon(key: String, builder: Callable) -> ImageTexture:
	if not _icon_cache.has(key):
		_icon_cache[key] = builder.call()
	return _icon_cache[key]


static func make_channel_icon() -> ImageTexture:
	return _cached_icon("channel", func() -> ImageTexture:
		var pattern := [
			"..........", "......#...", "..#....#..", ".#.#.#..#.", ".#.#..#.#.",
			".#.#..#.#.", ".#.#.#..#.", "..#....#..", "......#...", "..........",
		]
		var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
		var c_ink := Color("593e18")
		var c_brass := Color("b88c3d")
		for y in 10:
			var row: String = pattern[y]
			for x in 10:
				if row[x] != "#":
					continue
				var col := c_ink if x <= 3 else c_brass
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		return ImageTexture.create_from_image(img))


static func make_music_note_icon(muted := false) -> ImageTexture:
	return _cached_icon("music_%s" % str(muted), func() -> ImageTexture:
		var pattern := [
			"..........", "....#####.", "....#BBB#.", "....#...#.", "....#...#.",
			"..###..###", ".#HB#.#HB#", ".#BD#.#BD#", "..##...##.", "..........",
		]
		var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
		var c_rim := Color("593e18") if not muted else Color("6e6252")
		var c_hi := Color("f5da89") if not muted else Color("cbbba0")
		var c_body := Color("c99a44") if not muted else Color("9e907a")
		var c_dark := Color("946c29") if not muted else Color("786b59")
		for y in 10:
			var row: String = pattern[y]
			for x in 10:
				var ch := row[x]
				if ch == ".":
					continue
				var col := c_rim
				if ch == "H": col = c_hi
				elif ch == "B": col = c_body
				elif ch == "D": col = c_dark
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		if muted:
			var slash := Color("a83b2a")
			for i in range(1, 9):
				for dy in 2:
					for dx in 2:
						img.set_pixel(i * 2 + dx, i * 2 + dy, slash)
		return ImageTexture.create_from_image(img))


static func make_vernier_grabber(highlight := false) -> ImageTexture:
	return _cached_icon("vernier_%s" % str(highlight), func() -> ImageTexture:
		var pattern := [
			"..###..", ".#HHH#.", ".#BBB#.", "#BBJBB#", "#BBJBB#",
			".#BBB#.", ".#DDD#.", "..#D#..", "...#...",
		]
		var img := Image.create(14, 18, false, Image.FORMAT_RGBA8)
		var c_rim := Color("7a5b30")
		var c_hi := Color("fff4c4") if highlight else Color("f6df98")
		var c_body := Color("e2bc64") if highlight else Color("cfa652")
		var c_dark := Color("a68038")
		var c_jewel := Color("b84c3a") if highlight else Color("984434")
		for y in 9:
			var row: String = pattern[y]
			for x in 7:
				var ch := row[x]
				if ch == ".":
					continue
				var col := c_rim
				if ch == "H": col = c_hi
				elif ch == "B": col = c_body
				elif ch == "D": col = c_dark
				elif ch == "J": col = c_jewel
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		return ImageTexture.create_from_image(img))


static func make_wood_toggle_bolt(on: bool) -> ImageTexture:
	return _cached_icon("bolt_%s" % str(on), func() -> ImageTexture:
		var pw := 19
		var ph := 10
		var img := Image.create(pw * 2, ph * 2, false, Image.FORMAT_RGBA8)
		var track_bg := Color("58745c") if on else Color("ddd2ba")
		var track_top := Color("3e5442") if on else Color("bfb296")
		var track_bot := Color("739077") if on else Color("f2ead8")
		for y in ph:
			for x in pw:
				if (x == 0 or x == pw - 1) and (y == 0 or y == ph - 1):
					continue
				var col := track_bg
				if y == 0: col = track_top
				elif y == ph - 1: col = track_bot
				elif y == 1: col = track_bg.darkened(0.12)
				elif on and x >= 3 and x <= 6 and y >= 4 and y <= 5:
					col = Color("e0c47e")
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		var peg_l := 10 if on else 1
		var peg_r := 17 if on else 8
		for y in range(1, ph - 1):
			for x in range(peg_l, peg_r + 1):
				var col := Color("f9f3e3")
				if y == 1: col = Color("fffdf7")
				elif y == ph - 2: col = Color("cfc0a3")
				elif x == peg_l or x == peg_r: col = Color("e4d9c0")
				if x >= peg_l + 3 and x <= peg_r - 3 and y >= 4 and y <= 5:
					col = Color("b59048") if on else Color("968268")
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		return ImageTexture.create_from_image(img))


static func make_leaf_icon() -> ImageTexture:
	return _cached_icon("leaf", func() -> ImageTexture:
		var pattern := [
			"............", ".....##.....", "....#HH#....", "..##HBBH##..",
			".#HBBBBBBH#.", "..#BBDDDB#..", "...#BDDD#...", "....##S#..PP",
			".....#S#.PPP", ".....#S#..P.", "......#.....", "............",
		]
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		var palette := {
			"#": Color("4b3120"), "H": Color("df7b4d"), "B": Color("c25534"),
			"D": Color("8e3824"), "S": Color("6a482c"), "P": Color("e29aa8"),
		}
		for y in 12:
			var row: String = pattern[y]
			for x in 12:
				var ch := row[x]
				if not palette.has(ch):
					continue
				var col: Color = palette[ch]
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		return ImageTexture.create_from_image(img))


static func make_lantern_icon() -> ImageTexture:
	return _cached_icon("lantern", func() -> ImageTexture:
		var pattern := [
			".....##.....", "....#KK#....", "...#HHHH#...", "..#HGGGGH#..",
			"..#GLLLLG#..", "..#GRRRRG#..", "..#GLLLLG#..", "..#HGGGGH#..",
			"...#DDDD#...", "....#KK#....", ".....TT.....", ".....T......",
		]
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		var palette := {
			"#": Color("472d1d"), "K": Color("2f2018"), "H": Color("df6d4d"),
			"G": Color("c84b36"), "L": Color("f6ce74"), "R": Color("b33a2a"),
			"D": Color("8f2e22"), "T": Color("c99844"),
		}
		for y in 12:
			var row: String = pattern[y]
			for x in 12:
				var ch := row[x]
				if not palette.has(ch):
					continue
				var col: Color = palette[ch]
				for dy in 2:
					for dx in 2:
						img.set_pixel(x * 2 + dx, y * 2 + dy, col)
		return ImageTexture.create_from_image(img))


static func attach_header_bar(header: Control, heading: Label, pad: StyleBox) -> void:
	heading.theme_type_variation = &"InkSectionTitle"
	heading.add_theme_stylebox_override("normal", pad)
	heading.draw.connect(func():
		heading.draw_rect(Rect2(1.0, floorf((heading.size.y - 5.0) * 0.5) - 2.0, 4.0, 4.0), QUIET_DOT))
	header.draw.connect(func():
		if header.size.x > 24.0:
			header.draw_rect(Rect2(0.0, header.size.y - 1.5, header.size.x, 1.0), INK_RULE))


static func attach_section_heading_ornament(label: Label, accent_red := false) -> void:
	label.draw.connect(func():
		var w := label.size.x
		var h := label.size.y
		if w < 24.0:
			return
		var dot_col := Color("9e4232", 0.78) if accent_red else QUIET_DOT
		label.draw_rect(Rect2(1.0, floorf((h - 5.0) * 0.5) - 2.0, 4.0, 4.0), dot_col)
		label.draw_rect(Rect2(0.0, h - 1.5, w, 1.0), Color(0.62, 0.26, 0.20, 0.18) if accent_red else INK_RULE))


static func attach_row_hover_wash(row: Control) -> void:
	var hovered := [false]
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.mouse_entered.connect(func():
		hovered[0] = true
		row.queue_redraw())
	row.mouse_exited.connect(func():
		hovered[0] = false
		row.queue_redraw())
	row.draw.connect(func():
		if hovered[0] and row.size.x > 24.0:
			row.draw_rect(Rect2(-4.0, -1.0, row.size.x + 8.0, row.size.y + 2.0), Color(0.58, 0.42, 0.24, 0.085))
			row.draw_rect(Rect2(-4.0, 5.0, 2.0, maxf(4.0, row.size.y - 10.0)), Color(0.68, 0.46, 0.25, 0.58)))


static func attach_washi_row_rule(row: Control) -> void:
	var hovered := [false]
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.mouse_entered.connect(func():
		hovered[0] = true
		row.queue_redraw())
	row.mouse_exited.connect(func():
		hovered[0] = false
		row.queue_redraw())
	row.draw.connect(func():
		if row.size.x > 24.0:
			if hovered[0]:
				row.draw_rect(Rect2(0.0, 2.0, row.size.x, maxf(0.0, row.size.y - 4.0)), Color(0.58, 0.42, 0.24, 0.08))
				row.draw_rect(Rect2(0.0, 8.0, 2.0, maxf(4.0, row.size.y - 16.0)), Color(0.68, 0.46, 0.25, 0.55))
			row.draw_rect(Rect2(0.0, row.size.y - 1.0, row.size.x, 1.0), Color(0.35, 0.26, 0.17, 0.065)))


static func style_bell_mute_button(button: Button) -> void:
	button.set_meta("ui_custom_audio", true)
	var norm := StyleBoxEmpty.new()
	norm.content_margin_left = 2.0
	norm.content_margin_right = 2.0
	norm.content_margin_top = 2.0
	norm.content_margin_bottom = 2.0
	var hov := UI.flat_box({
		"bg_color": Color(0.58, 0.42, 0.24, 0.12),
		"corner_radius_top_left": 4, "corner_radius_top_right": 4,
		"corner_radius_bottom_left": 4, "corner_radius_bottom_right": 4,
		"content_margin_left": 2.0, "content_margin_right": 2.0,
		"content_margin_top": 2.0, "content_margin_bottom": 2.0,
	})
	var prs := UI.flat_box({
		"bg_color": Color(0.62, 0.26, 0.20, 0.16),
		"corner_radius_top_left": 4, "corner_radius_top_right": 4,
		"corner_radius_bottom_left": 4, "corner_radius_bottom_right": 4,
		"content_margin_left": 2.0, "content_margin_right": 2.0,
		"content_margin_top": 2.0, "content_margin_bottom": 2.0,
	})
	button.add_theme_stylebox_override("normal", norm)
	button.add_theme_stylebox_override("hover", hov)
	button.add_theme_stylebox_override("pressed", prs)
	button.add_theme_stylebox_override("focus", UI.ornament("00000000", "9e4232", 4, "focus"))


static func style_quiet_seal_link(page: Node, button: Button) -> void:
	button.set_meta("ui_custom_audio", true)
	if not button.has_meta("settings_link_audio"):
		button.set_meta("settings_link_audio", true)
		button.pressed.connect(func(): page._play_sound("ink_brush"))
	var norm := StyleBoxEmpty.new()
	norm.content_margin_left = 8.0
	norm.content_margin_right = 8.0
	norm.content_margin_top = 3.0
	norm.content_margin_bottom = 3.0
	var hov := UI.flat_box({
		"bg_color": Color(0.56, 0.42, 0.28, 0.13),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"border_width_bottom": 1,
		"border_color": Color(0.62, 0.26, 0.20, 0.36),
		"content_margin_left": 8.0, "content_margin_right": 8.0,
		"content_margin_top": 3.0, "content_margin_bottom": 3.0,
	})
	var prs := UI.flat_box({
		"bg_color": Color(0.56, 0.42, 0.28, 0.14),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 8.0, "content_margin_right": 8.0,
		"content_margin_top": 3.0, "content_margin_bottom": 3.0,
	})
	button.add_theme_stylebox_override("normal", norm)
	button.add_theme_stylebox_override("hover", hov)
	button.add_theme_stylebox_override("pressed", prs)
	button.add_theme_stylebox_override("focus", UI.ornament("00000000", "9e4232", 3, "focus"))
	UI.set_ink(button, LINK_INK)
	button.add_theme_color_override("font_hover_color", UI.SEAL)
	button.add_theme_color_override("font_focus_color", UI.SEAL)
	button.add_theme_color_override("font_pressed_color", UI.SEAL_PRESSED)


static func style_wood_toggle_bolts(switches: Array[CheckButton]) -> void:
	var on_tex := make_wood_toggle_bolt(true)
	var off_tex := make_wood_toggle_bolt(false)
	for sw in switches:
		sw.add_theme_icon_override("checked", on_tex)
		sw.add_theme_icon_override("unchecked", off_tex)
		sw.add_theme_icon_override("checked_disabled", on_tex)
		sw.add_theme_icon_override("unchecked_disabled", off_tex)
		var hover := sw.get_theme_stylebox("hover")
		var idle := StyleBoxEmpty.new()
		idle.content_margin_left = hover.get_margin(SIDE_LEFT)
		idle.content_margin_right = hover.get_margin(SIDE_RIGHT)
		idle.content_margin_top = hover.get_margin(SIDE_TOP)
		idle.content_margin_bottom = hover.get_margin(SIDE_BOTTOM)
		for state in ["normal", "pressed", "disabled"]:
			sw.add_theme_stylebox_override(state, idle)


static func draw_editor_tray(box: VBoxContainer) -> void:
	if not box.visible or box.size.x < 40.0 or box.size.y < 24.0:
		return
	var r := Rect2(0.0, 0.0, box.size.x, box.size.y)
	box.draw_rect(r, Color("f3ead7", 0.92))
	box.draw_rect(Rect2(0.0, 0.0, r.size.x, 1.5), Color(0.24, 0.17, 0.10, 0.10))
	box.draw_rect(Rect2(0.0, r.size.y - 1.5, r.size.x, 1.5), Color(1.0, 0.98, 0.92, 0.60))
	box.draw_rect(Rect2(14.0, 19.5, 4.0, 4.0), QUIET_DOT)
	box.draw_rect(Rect2(14.0, 35.0, r.size.x - 28.0, 1.0), INK_RULE)


static func style_carved_option(page: Node, opt: OptionButton) -> void:
	opt.set_meta("ui_custom_audio", true)
	if not opt.has_meta("settings_opt_audio"):
		opt.set_meta("settings_opt_audio", true)
		opt.pressed.connect(func(): page._play_sound("ema_hover"))
		opt.item_selected.connect(func(_idx: int): page._play_sound("wood"))
	style_carved_selector(opt, 24.0)


static func style_carved_selector(button: Button, right_padding: float) -> void:
	var make_style := func(hovered: bool, pressed: bool) -> StyleBox:
		var style := CarvedOptionStyle.new()
		style.hovered = hovered
		style.pressed = pressed
		style.content_margin_left = 10.0
		style.content_margin_right = right_padding
		style.content_margin_top = 4.0
		style.content_margin_bottom = 5.0
		return style
	var selected_style: StyleBox = make_style.call(false, true)
	button.add_theme_stylebox_override("normal", make_style.call(false, false))
	button.add_theme_stylebox_override("hover", make_style.call(true, false))
	button.add_theme_stylebox_override("pressed", selected_style)
	button.add_theme_stylebox_override("hover_pressed", selected_style)
	button.add_theme_stylebox_override("focus", UI.focus_ring())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, UI.INK)


static func style_instrument_sliders(editor: Node) -> void:
	var grab_norm := make_vernier_grabber(false)
	var grab_hi := make_vernier_grabber(true)
	var configs := {
		"Wind": ["wind", "5d7f84"],
		"Rain": ["rain", "4e7091"],
		"Snow": ["snow", "86a0b3"],
		"Temperature": ["temperature", ""],
		"CampTime": ["time", ""],
	}
	for node_name in configs:
		var slider: HSlider = editor.get_node("%s/Slider" % node_name)
		var mode: String = configs[node_name][0]
		var fill_hex: String = configs[node_name][1]
		var track := GaugeTrackStyle.new()
		track.mode = mode
		track.content_margin_top = 4.0
		track.content_margin_bottom = 4.0
		slider.add_theme_stylebox_override("slider", track)
		slider.add_theme_icon_override("grabber", grab_norm)
		slider.add_theme_icon_override("grabber_highlight", grab_hi)
		if fill_hex.is_empty():
			var clear_fill := StyleBoxEmpty.new()
			slider.add_theme_stylebox_override("grabber_area", clear_fill)
			slider.add_theme_stylebox_override("grabber_area_highlight", clear_fill)
		else:
			var fill := UI.box(fill_hex, fill_hex, 2, 0)
			fill.content_margin_top = 3.5
			fill.content_margin_bottom = 3.5
			slider.add_theme_stylebox_override("grabber_area", fill)
			slider.add_theme_stylebox_override("grabber_area_highlight", fill)


static func style_auto_pill(button: Button) -> void:
	button.add_theme_stylebox_override("normal", UI.padded_ornament("f3ebd8", "8b6b49", 7.0, 2.0, "button", false))
	button.add_theme_stylebox_override("hover", UI.padded_ornament("faf4e6", "8b6b49", 7.0, 2.0, "button", false))
	button.add_theme_stylebox_override("pressed", UI.padded_ornament("e0d4ba", "5e4530", 7.0, 2.0, "button", true))
	button.add_theme_stylebox_override("hover_pressed", UI.padded_ornament("e6dcc4", "5e4530", 7.0, 2.0, "button", true))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, UI.INK)
	button.add_theme_color_override("font_pressed_color", UI.GREEN)
	button.add_theme_color_override("font_hover_pressed_color", UI.GREEN)


static func nav_style(active: bool, hover := false) -> StyleBox:
	var style := FolioTabStyle.new()
	style.active = active
	style.hovered = hover
	style.content_margin_left = 14.0
	style.content_margin_right = 20.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


static func mount_camp_toys_footer(page: Node, controls_content: VBoxContainer) -> PanelContainer:
	if page._camp_toys_card != null or controls_content == null:
		return page._camp_toys_card
	var panel := PanelContainer.new()
	panel.name = "CampToysNote"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UI.flat_box({
		"bg_color": Color("f4ecda"),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 12.0, "content_margin_right": 12.0,
		"content_margin_top": 7.0, "content_margin_bottom": 7.0,
	}))
	panel.draw.connect(func():
		var r := Rect2(Vector2.ZERO, panel.size)
		if r.size.x > 24.0 and r.size.y > 12.0:
			panel.draw_rect(Rect2(0.0, 5.0, 2.0, r.size.y - 10.0), Color(0.56, 0.44, 0.30, 0.42)))
	var hbox := HBoxContainer.new()
	UI.set_spacing(hbox, 10)
	panel.add_child(hbox)
	var tag := Label.new()
	tag.theme_type_variation = &"CaptionLabel"
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_copy(tag, GameText.settings_ui("settings_page.controls.camp_toys_heading"))
	hbox.add_child(tag)
	var note := Label.new()
	note.name = "Note"
	note.theme_type_variation = &"WashiCaptionMuted"
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.set_copy(note, GameText.settings_ui("settings_page.controls.camp_toys_note"))
	hbox.add_child(note)
	controls_content.add_child(panel)
	page._camp_toys_card = panel
	return panel


static func mount_handbook(page: Control, content: VBoxContainer) -> void:
	var topics := GridContainer.new()
	topics.name = "HandbookTopics"
	topics.columns = 4
	UI.set_spacing(topics, 6, 6)
	content.add_child(topics)
	content.move_child(topics, 0)
	var article := VBoxContainer.new()
	article.name = "HandbookArticle"
	UI.set_spacing(article, 9)
	content.add_child(article)
	content.move_child(article, 1)
	for key: String in HANDBOOK:
		var tab := Button.new()
		tab.name = "Topic_" + key
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 36
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.toggle_mode = true
		tab.pressed.connect(_read_topic.bind(page, content, key))
		var title := "handbook." + key
		UI.set_copy(tab, GameText.settings_ui(title))
		UI.Typography.apply(tab, &"section", 16)
		topics.add_child(tab)
	_read_topic(page, content, "battle")


static func _handbook_line(parent: Control, text: String, size_px: int, ink: Color) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.Typography.apply(label, &"section" if size_px > 15 else &"body", size_px)
	UI.set_ink(label, ink)
	UI.set_copy(label, text)
	return label


static func _read_topic(page: Control, content: VBoxContainer, key: String) -> void:
	var topics: GridContainer = content.get_node("HandbookTopics")
	var article: VBoxContainer = content.get_node("HandbookArticle")
	var destination: String = HANDBOOK[key]
	for tab: Button in topics.get_children():
		var active := tab.name == "Topic_" + key
		tab.set_pressed_no_signal(active)
		tab.disabled = active
		Sheet.style_button(tab, active, true)
	for control: Control in content.get_children():
		if control != topics and control != article: control.visible = destination.is_empty()
	article.visible = not destination.is_empty()
	var scroll := content.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	if destination.is_empty():
		page._sync_controls_keycaps()
		return
	for old in article.get_children():
		article.remove_child(old)
		old.queue_free()
	var prefix := "handbook." + key
	var route := HBoxContainer.new()
	route.name = "HandbookRoute"
	UI.set_spacing(route, 12)
	article.add_child(route)
	_handbook_line(route, GameText.settings_ui(prefix + ".path"), 16, Color("294e43"))
	var go := Button.new()
	go.name = "HandbookOpen"
	route.add_child(go)
	go.custom_minimum_size.y = 34
	go.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.style_seal_button(go, 12, 4)
	var topics_with_routes := {"idle":"nav.idle", "gear":"nav.gear", "camp":"nav.camp", "level":"nav.level", "career":"nav.quality"}
	var target := GameText.five_class(topics_with_routes[key]) if topics_with_routes.has(key) else Glossary.page_name(destination)
	UI.set_copy(go, GameText.settings_ui("handbook.open") % target)
	go.pressed.connect(page.emit_signal.bind(&"handbook_requested", destination, key))
	for index in 3:
		var sheet := PanelContainer.new()
		article.add_child(sheet)
		UI.set_panel_style(sheet, UI.make_box(Color("fff9e993"), Color.TRANSPARENT, 4, 0, 14, 9))
		var row := VBoxContainer.new()
		sheet.add_child(row)
		UI.set_spacing(row, 3)
		_handbook_line(row, GameText.settings_ui(prefix + ".q" + str(index)), 17, Color("294e43"))
		_handbook_line(row, GameText.settings_ui(prefix + ".a" + str(index)), 15, UI.INK)
