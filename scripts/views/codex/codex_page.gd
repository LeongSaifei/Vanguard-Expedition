extends Control
## 图鉴 5.0：「案上摊开的和装线装《图鉴》」
## 深胡桃木书案 + 多层书页切口叠厚 + 中缝装订折影与垂落朱丝书签带 + 右缘织锦露耳分卷签 +
## 常驻对开「左目右鉴」（墨拓 / 淡彩 / 浮世绘泥金三阶工艺 + 高精 28×36 邻里精灵 + 平衡页底落款）
## + 岁时卷左右对开「御朱印折本」（委托 codex_book_chrome.gd 与 codex_almanac_spread.gd 协作渲染）。

const CharacterFoley := preload("res://scripts/views/shared/audio/character_foley.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal roster_inspect_requested(member_id: String)
signal neighbor_visit_requested(npc_id: String)
signal neighbor_divorce_requested(npc_id: String)
signal expedition_stage_requested(stage_id: String)
signal bag_requested(item_id: String)
signal shop_requested(tab: String)
signal forge_requested(station: String)
signal expedition_requested()
signal camp_neighbor_requested(npc_id: String)
signal favorites_changed(favs: Dictionary)
signal almanac_showcase_requested(entry: Dictionary)
signal sound_requested(kind: String)

const Canvas = preload("res://scripts/views/codex/codex_page_canvas.gd")
const EntryPresenter = preload("res://scripts/views/codex/codex_entry_presenter.gd")
const VolumePresenter = preload("res://scripts/views/codex/codex_volume_presenter.gd")
const Specs = preload("res://scripts/views/codex/codex_page_specs.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const OverlayScroll = preload("res://scripts/views/shared/widgets/overlay_scroll_container.gd")
const AlmanacSpread = preload("res://scripts/views/codex/codex_almanac_spread.gd")
const RegionsSpread = preload("res://scripts/views/codex/codex_regions_spread.gd")
const ItemsSpread = preload("res://scripts/views/codex/codex_items_spread.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const BookChrome = preload("res://scripts/views/codex/codex_book_chrome.gd")
const DeskArt = preload("res://scripts/views/codex/codex_desk_art.gd")
const MarginSlip = preload("res://scripts/views/codex/codex_margin_slip.gd")
const InteractiveLayer = preload("res://scripts/views/codex/codex_interactive_layer.gd")
const PixelActor = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const ProjectileDemo = preload("res://scripts/views/codex/codex_projectile_demo.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const NpcPortrait = preload("res://scripts/views/camp/neighbors/camp_npc_portrait.gd")
const CodexContract = preload("res://scripts/contracts/codex_contract.gd")
const AlmanacContract = preload("res://scripts/contracts/almanac_contract.gd")
const FIGURE_DEPTH_SHADER = preload("res://assets/ui/materials/codex_figure_depth.gdshader")

static var STAT_LABELS := Specs.STAT_LABELS
static var CLASS_NAMES := Specs.CLASS_NAMES
const VOLUME_CYCLE = Specs.VOLUME_CYCLE
static var VOLUME_TABS := Specs.VOLUME_TABS

# 1120 × 700 固定画布上的精算书册物理几何
const BOOK_LEFT = Specs.BOOK_LEFT
const BOOK_TOP = Specs.BOOK_TOP
const BOOK_RIGHT_MARGIN = Specs.BOOK_RIGHT_MARGIN
const BOOK_BOTTOM_MARGIN = Specs.BOOK_BOTTOM_MARGIN
const SPINE_RATIO = Specs.SPINE_RATIO
const PAGE_PAD_OUTER = Specs.PAGE_PAD_OUTER
const PAGE_PAD_GUTTER = Specs.PAGE_PAD_GUTTER
const PAGE_PAD_TOP = Specs.PAGE_PAD_TOP
const PAGE_PAD_BOTTOM = Specs.PAGE_PAD_BOTTOM
const CARD_GAP_H = Specs.CARD_GAP_H
const CARD_GAP_V = Specs.CARD_GAP_V
const WHEEL_FLIP_COOLDOWN_MS = Specs.WHEEL_FLIP_COOLDOWN_MS

var library := Library.new(true)
var almanac: Dictionary = {}
var presentation: Dictionary = {}
var codex_data: Dictionary = {}
var _page_conditions := {}
var _page_phenomena: Array = []
var climate_chronicle: Dictionary = AlmanacContract.normalize_chronicle({})
var visual_members: Dictionary = {}
var playable_order: Dictionary = {"monsters": [], "humans": [], "neighbors": []}
var upcoming_order: Dictionary = {"monsters": [], "humans": [], "neighbors": []}
var volume_order: Dictionary = {"monsters": [], "humans": [], "neighbors": []}

var _volume_initialized := false
var _plate_update_queued := false
var _item_jumps: Dictionary = {}
var _solar_term := ""
var active_volume := CodexContract.VOLUME_MONSTERS
var active_lineage := ""
var collection_filter := CodexContract.FILTER_ALL
var rumors_expanded := false
var active_detail_id := ""
var _back_entry: Dictionary = {}
var favorites: Dictionary = {}
var _season_idx := 0
var _fav_ribbon_cursor := 0
var motion_enabled := true
var paused := false
var daylight := Vector3.ZERO
var _active_action := "idle"
var _stage_cycle_actions: Array[String] = []
var _stage_cycle_cursor := 0
var _curl_prev_hover := false
var _curl_next_hover := false
var _curl_prev_t := 0.0
var _curl_next_t := 0.0
var _curl_prev_tween: Tween
var _curl_next_tween: Tween
var _turn_progress := 1.0
var _turn_dir := 1
var _turn_tween: Tween
var _ribbon_angle := 0.0
var _ribbon_vel := 0.0
var _brush_progress := 1.0
var _brush_tween: Tween
var _spread_tween: Tween
var _demo_one_shot := false
var _page_tween: Tween
var _tab_tweens: Dictionary = {}
var _last_wheel_flip_ms := -1000

# 书册物理容器与外露书签
var desk_backdrop: TextureRect
var _desk_mat: ShaderMaterial
var ribbon_layer: Control
var interactive_layer: InteractiveLayer
var book_overlay: Control
var tabs_rail: Control
var volume_buttons: Dictionary = {}

# Codex 9.0 案头光影与拖拽卷页状态
var lantern_lit := true
var _lantern_level := 0.72
var _desk_elapsed := 0.0
var _stamp_pulse := 0.0
var _stage_ripple_t := 0.0
var _stage_ripple_col := Color("6e563c")
var _neighbor_bond_lvl := 0
var _drag_curl_dir := 0
var _drag_curl_start := Vector2.ZERO
var _drag_curl_t := 0.0
var _drag_curl_consumed := false
var _last_drag_sound_ms := -1000

# 常驻双页区域
var spread_host: Control
var left_page_host: Control
var right_page_host: Control

# 左页目录控件
var volume_title_label: Label
var tally_label: Label
var lineage_bar: HFlowContainer
var lineage_buttons: Dictionary = {}
var collection_filter_btn: Button
var back_volume_btn: Button
var career_directory: Control
var career_forms := {}
var gallery_scroll: ScrollContainer
var gallery_grid: GridContainer
var upcoming_section: VBoxContainer
var upcoming_toggle_btn: Button
var upcoming_grid: GridContainer
var empty_box: VBoxContainer
var empty_reset: Button
var cards: Dictionary = {}

# 右页考据画页控件（沿用 detail_drawer 等公开命名以兼容跨模块调用与测试）
var detail_drawer: Control
var detail_scroll: ScrollContainer
var detail_serial: Label
var detail_prev_btn: Button
var detail_page_label: Label
var detail_next_btn: Button
var stage_frame: Control
var habitat_stage: Control
var stage_actor: Control
var stage_projectile: ProjectileDemo
var stage_npc_portrait: Control
var stage_mount_overlay: Control
var action_bar: HBoxContainer
var action_chips_box: HFlowContainer
var action_chips: Dictionary = {}
var detail_name: Label
var detail_hanko_seal: Control
var detail_summary_bar: Control
var neighbor_bond_bar: Control
var detail_margin_slip: MarginSlip
var rubbing_overlay: Control
var stage_ripple_layer: Control
var detail_roster_btn: Button
var detail_career: VBoxContainer
var detail_visit_btn: Button
var detail_divorce_btn: Button
var _divorce_armed_id := ""
var detail_stats_block: VBoxContainer
var detail_monster_notes: VBoxContainer
var detail_story: Label
var detail_drops_box: VBoxContainer
var detail_drops_row: HFlowContainer
var detail_colophon_box: VBoxContainer
var detail_colophon_row: HFlowContainer
var stage_shadow_layer: Control
var _stage_depth_mat: ShaderMaterial
var _stage_shadow_tier := "collected"
var _stage_hovered := false
var _bond_bead_rects: Array[Rect2] = []
var _rendered_detail_key := ""

# 岁时卷专属左右对开「纯净四目观天岁时图录」（Codex 8.0，委托 AlmanacSpread 管理）
var almanac_spread: AlmanacSpread
var almanac_view: Control
var almanac_left_page: Control
var almanac_right_page: Control
var almanac_phenomena_grid: GridContainer

# 地志卷专属左右对开「十大远征地域名所图会」
var regions_spread: RegionsSpread

# 器物卷专属左右对开「百物器用图录」
var items_spread: ItemsSpread

# 页角翻页热区
var curl_prev_btn: Button
var curl_next_btn: Button

func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	_load_catalogs()

func _ready() -> void:
	_build_ui()
	_layout_book(false)
	if is_visible_in_tree():
		_select_volume(active_volume)
	visibility_changed.connect(_on_visibility_changed)
	get_window().visibility_changed.connect(_sync_stage_motion)
	resized.connect(_on_resized)
	set_process(is_visible_in_tree() and motion_enabled)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dt := minf(delta, 0.05)
	if motion_enabled:
		_desk_elapsed += dt
		if absf(_ribbon_angle) >= 0.0008 or absf(_ribbon_vel) >= 0.002:
			var accel := -76.0 * _ribbon_angle - 7.4 * _ribbon_vel
			_ribbon_vel += accel * dt
			_ribbon_angle = clampf(_ribbon_angle + _ribbon_vel * dt, -0.062, 0.062)
			if ribbon_layer != null:
				ribbon_layer.queue_redraw()
		elif _ribbon_angle != 0.0 or _ribbon_vel != 0.0:
			_ribbon_angle = 0.0
			_ribbon_vel = 0.0
			if ribbon_layer != null:
				ribbon_layer.queue_redraw()
		if interactive_layer != null and interactive_layer.ribbon_pull_px > 0.05:
			if ribbon_layer != null:
				ribbon_layer.queue_redraw()
	else:
		if _ribbon_angle != 0.0 or _ribbon_vel != 0.0:
			_ribbon_angle = 0.0
			_ribbon_vel = 0.0
			if ribbon_layer != null:
				ribbon_layer.queue_redraw()

func _nudge_ribbon(impulse: float) -> void:
	if not motion_enabled or not is_visible_in_tree():
		return
	_ribbon_vel = clampf(_ribbon_vel + impulse, -0.72, 0.72)
	set_process(true)


func play_book_open() -> void:
	sound_requested.emit("book_open")
	_nudge_ribbon(0.36)
	if not motion_enabled or not is_visible_in_tree() or spread_host == null:
		return
	if _spread_tween != null:
		_spread_tween.kill()
	spread_host.modulate.a = 0.72
	_spread_tween = TweenSlots.restart_tween(self, &"spread_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_spread_tween.tween_property(spread_host, "modulate:a", 1.0, 0.18)


func _book_rect() -> Rect2:
	return Canvas._book_rect(self)


func _spine_x() -> float:
	return Canvas._spine_x(self)


func _left_page_rect() -> Rect2:
	return Canvas._left_page_rect(self)


func _draw() -> void:
	# 书斋案台与精装书本体由 2× 像素 TextureRect + codex_book.gdshader 呈现
	if desk_backdrop == null:
		BookChrome.draw_desk_and_book(self, size, _book_rect(), _spine_x(), daylight, _ribbon_angle)


func _draw_hanging_ribbon() -> void:
	var pull := interactive_layer.ribbon_pull_px if interactive_layer != null else 0.0
	BookChrome.draw_hanging_ribbon(ribbon_layer, _book_rect(), _spine_x(), _ribbon_angle, pull)


func _show_whisper(global_pos: Vector2, text: String) -> void:
	if interactive_layer != null:
		interactive_layer.show_whisper(global_pos, text)


func _hide_whisper() -> void:
	if interactive_layer != null:
		interactive_layer.hide_whisper()


func _on_lantern_toggled(lit: bool) -> void:
	lantern_lit = lit
	var target := 0.72 if lantern_lit else 0.0
	if not motion_enabled or not is_visible_in_tree():
		_lantern_level = target
		if _desk_mat != null:
			_desk_mat.set_shader_parameter("lantern_level", _lantern_level)
		return
	var tw := TweenSlots.restart_tween(self, &"lantern_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		_lantern_level = v
		if _desk_mat != null:
			_desk_mat.set_shader_parameter("lantern_level", _lantern_level),
		_lantern_level, target, 0.28)


func _on_loupe_toggled(_active: bool) -> void:
	queue_redraw()


func _on_ribbon_pulled() -> void:
	_nudge_ribbon(0.55)
	_jump_to_featured_entry()


func _active_spread() -> Control:
	match active_volume:
		CodexContract.VOLUME_ALMANAC:
			return almanac_spread
		CodexContract.VOLUME_REGIONS:
			return regions_spread
		CodexContract.VOLUME_ITEMS:
			return items_spread
	return null


func _all_spreads() -> Array[Control]:
	var out: Array[Control] = []
	for sp: Control in [almanac_spread, regions_spread, items_spread]:
		if sp != null:
			out.append(sp)
	return out


func _on_seal_box_pressed() -> void:
	# Toggle collector's cinnabar '赏' chop on the current entry + bloom bottom-right '博物' chop & HankoSeal!
	toggle_current_favorite()
	if motion_enabled and is_visible_in_tree():
		_stamp_pulse = 1.0
		var tw := TweenSlots.restart_tween(self, &"seal_chop_pulse").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(v: float):
			_stamp_pulse = v
			if book_overlay != null:
				book_overlay.queue_redraw(), 1.0, 0.0, 0.48)
	else:
		_stamp_pulse = 0.0
		if book_overlay != null:
			book_overlay.queue_redraw()
	var spread := _active_spread()
	if spread != null:
		spread.play_hanko_stamp(motion_enabled)
	elif detail_hanko_seal != null:
		detail_hanko_seal.play_stamp_in(motion_enabled)


func set_favorites(favs: Dictionary) -> void:
	favorites = {}
	for k in favs:
		if bool(favs[k]):
			favorites[String(k)] = true
	if book_overlay != null:
		book_overlay.queue_redraw()


func current_favorite_key() -> String:
	var spread := _active_spread()
	var eid := String(spread.current_entry_id()) if (spread != null and spread.has_method("current_entry_id")) else active_detail_id
	if eid.is_empty():
		return ""
	return "%s:%s" % [active_volume, eid]


func is_current_favorite() -> bool:
	var k := current_favorite_key()
	return not k.is_empty() and bool(favorites.get(k, false))


func toggle_current_favorite() -> bool:
	var k := current_favorite_key()
	if k.is_empty():
		return false
	var next_on := not bool(favorites.get(k, false))
	if next_on:
		favorites[k] = true
	else:
		favorites.erase(k)
	favorites_changed.emit(favorites.duplicate(true))
	if book_overlay != null:
		book_overlay.queue_redraw()
	return next_on


func is_volume_mastered(vid: String) -> bool:
	match vid:
		CodexContract.VOLUME_MONSTERS:
			var t := int(codex_data.get("monsters_total", 0))
			return t > 0 and int(codex_data.get("monsters_defeated", 0)) >= t
		CodexContract.VOLUME_HUMANS:
			var t := int(codex_data.get("humans_total", 0))
			return t > 0 and int(codex_data.get("humans_recruited", 0)) >= t
		CodexContract.VOLUME_NEIGHBORS:
			var t := int(codex_data.get("neighbors_total", 0))
			return t > 0 and int(codex_data.get("neighbors_met", 0)) >= t
		CodexContract.VOLUME_ITEMS:
			if items_spread != null and not items_spread._entries.is_empty():
				return items_spread.is_full_mastery()
			var ic := GameCatalogView.codex_item_summary_counts(GameCatalogView.codex_item_entries(presentation))
			return int(ic.total) > 0 and int(ic.collected) >= int(ic.total)
		CodexContract.VOLUME_REGIONS:
			if regions_spread != null and not regions_spread.codex_data.is_empty():
				return regions_spread.is_full_mastery()
			var cleared_map := {}
			for item in codex_data.get("cleared_stages", []):
				cleared_map[GameCatalogView.canonical_stage_id(String(item))] = true
			var r_n := GameCatalogView.regions().size()
			if r_n <= 0:
				return false
			for ri in r_n:
				var boss_st := ri * GameCatalogView.STAGES_PER_REGION + (GameCatalogView.STAGES_PER_REGION - 1)
				if not cleared_map.has(GameCatalogView.expedition_stage_id_at(boss_st)):
					return false
			return true
		CodexContract.VOLUME_ALMANAC:
			if almanac_spread != null and not almanac_spread._entries.is_empty():
				return almanac_spread.is_full_mastery()
			var live_ctx: Dictionary = almanac_spread.live_context if almanac_spread != null else {}
			var ac := GameCatalogView.codex_almanac_summary_counts(GameCatalogView.codex_almanac_entries(climate_chronicle, live_ctx))
			return int(ac.total) > 0 and int(ac.collected) >= int(ac.total)
	return false


func _cycle_collection_filter() -> void:
	if active_volume == CodexContract.VOLUME_HUMANS: return
	var order := CodexContract.COLLECTION_FILTERS
	var idx := order.find(collection_filter)
	collection_filter = String(order[(idx + 1) % order.size()])
	sound_requested.emit(CodexContract.SOUND_INK_BRUSH)
	_sync_collection_filter_btn()
	_apply_filters(true)


func _sync_collection_filter_btn() -> void:
	if collection_filter_btn == null:
		return
	var icon_id := "all" if collection_filter == CodexContract.FILTER_ALL else ("owned" if collection_filter == CodexContract.FILTER_COLLECTED else "unowned")
	var wkey := "codex_v10.whisper.filter_all" if collection_filter == CodexContract.FILTER_ALL else ("codex_v10.whisper.filter_collected" if collection_filter == CodexContract.FILTER_COLLECTED else "codex_v10.whisper.filter_uncollected")
	var wtext := GameText.codex_ui(wkey)
	collection_filter_btn.set_meta("seal_icon_id", icon_id)
	collection_filter_btn.set_meta("seal_whisper", wtext)
	collection_filter_btn.accessibility_name = wtext
	collection_filter_btn.set_pressed_no_signal(collection_filter != CodexContract.FILTER_ALL)
	collection_filter_btn.queue_redraw()


func _push_back_entry() -> void:
	var spread := _active_spread()
	var eid := String(spread.current_entry_id()) if (spread != null and spread.has_method("current_entry_id")) else active_detail_id
	if eid.is_empty():
		return
	_back_entry = {"volume": active_volume, "id": eid}
	_sync_back_button()


func _clear_back_entry() -> void:
	if _back_entry.is_empty():
		return
	_back_entry = {}
	_sync_back_button()


func _sync_back_button() -> void:
	if back_volume_btn != null:
		back_volume_btn.visible = not _back_entry.is_empty()


func _return_to_previous_volume() -> bool:
	if _back_entry.is_empty():
		return false
	var target_vol := String(_back_entry.get("volume", ""))
	var target_id := String(_back_entry.get("id", ""))
	_clear_back_entry()
	sound_requested.emit(CodexContract.SOUND_VOLUME_TURN)
	match target_vol:
		CodexContract.VOLUME_ITEMS:
			_select_volume(CodexContract.VOLUME_ITEMS, true)
			if items_spread != null and not target_id.is_empty():
				items_spread.focus_item(target_id, false)
		CodexContract.VOLUME_REGIONS:
			_select_volume(CodexContract.VOLUME_REGIONS, true)
			if regions_spread != null and target_id.is_valid_int():
				regions_spread.select_region(int(target_id), false)
		CodexContract.VOLUME_ALMANAC:
			_select_volume(CodexContract.VOLUME_ALMANAC, true)
			if almanac_spread != null and not target_id.is_empty():
				almanac_spread.select_entry(target_id, false)
		_:
			open_entry(target_vol, target_id, -1)
	return true


func _cross_jump_to_item(item_id: String) -> void:
	if item_id.is_empty():
		return
	_push_back_entry()
	_select_volume(CodexContract.VOLUME_ITEMS, true, false)
	if items_spread != null:
		items_spread.focus_item(item_id, true)


func _cross_jump_to_neighbor(npc_id: String) -> void:
	if npc_id.is_empty():
		return
	_push_back_entry()
	_open_entry_internal(CodexContract.VOLUME_NEIGHBORS, npc_id, 1, false)


func _cross_jump_to_monster(visual_id: String) -> void:
	if visual_id.is_empty():
		return
	_push_back_entry()
	_open_entry_internal(CodexContract.VOLUME_MONSTERS, visual_id, 1, false)


func _cross_jump_to_region(region_idx: int) -> void:
	_push_back_entry()
	_select_volume(CodexContract.VOLUME_REGIONS, true, false)
	if regions_spread != null:
		regions_spread.select_region(region_idx, true)


func _cross_jump_to_occasion(occasion_id: String) -> void:
	if occasion_id.is_empty():
		return
	_push_back_entry()
	_select_volume(CodexContract.VOLUME_ALMANAC, true, false)
	if almanac_spread != null:
		almanac_spread.focus_occasion(occasion_id, true)


func _trigger_stage_ripple(accent := Color("6e563c")) -> void:
	if stage_ripple_layer == null:
		return
	_stage_ripple_col = accent
	if not motion_enabled or not is_visible_in_tree():
		_stage_ripple_t = 0.0
		stage_ripple_layer.queue_redraw()
		return
	_stage_ripple_t = 0.01
	var tw := TweenSlots.restart_tween(stage_ripple_layer, &"stage_ripple").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		_stage_ripple_t = v
		if stage_ripple_layer != null:
			stage_ripple_layer.queue_redraw(), 0.01, 1.0, 0.42)


func _draw_stage_ink_ripple() -> void:
	if stage_ripple_layer == null or _stage_ripple_t <= 0.01 or _stage_ripple_t >= 0.99:
		return
	var s := stage_ripple_layer.size
	if s.x < 32.0 or s.y < 32.0:
		return
	var cx := roundf(s.x * 0.5)
	var fy := roundf(s.y * 0.88)
	var a := sin(PI * _stage_ripple_t) * 0.56
	var rx := lerpf(16.0, 68.0, _stage_ripple_t)
	var ry := lerpf(4.0, 14.0, _stage_ripple_t)
	var pts := PackedVector2Array()
	for i in range(25):
		var ang := float(i) * TAU / 24.0
		pts.append(Vector2(cx + cos(ang) * rx, fy + sin(ang) * ry))
	stage_ripple_layer.draw_polyline(pts, Color(_stage_ripple_col.r, _stage_ripple_col.g, _stage_ripple_col.b, a), 1.6, true)
	if _stage_ripple_t > 0.16:
		var t2 := clampf((_stage_ripple_t - 0.16) / 0.84, 0.0, 1.0)
		var pts2 := PackedVector2Array()
		for i in range(25):
			var ang := float(i) * TAU / 24.0
			pts2.append(Vector2(cx + cos(ang) * lerpf(10.0, 48.0, t2), fy + sin(ang) * lerpf(2.5, 10.0, t2)))
		stage_ripple_layer.draw_polyline(pts2, Color(_stage_ripple_col.r, _stage_ripple_col.g, _stage_ripple_col.b, sin(PI * t2) * 0.34), 1.0, true)


func _draw_neighbor_bond_beads() -> void:
	if neighbor_bond_bar == null or not neighbor_bond_bar.visible:
		return
	var s := neighbor_bond_bar.size
	if s.x < 80.0:
		return
	var y_mid := 10.0
	var start_x := 12.0
	var step := minf(74.0, (s.x - 24.0) / 5.0)
	var font := Typography.CAPTION
	for k in range(5):
		var tier := k + 1
		var reached := _neighbor_bond_lvl >= tier
		var cx := start_x + float(k) * step
		if k < 4:
			var lcol := Color("9e4232", 0.44) if _neighbor_bond_lvl > tier else Color(0.55, 0.48, 0.38, 0.24)
			neighbor_bond_bar.draw_line(Vector2(cx + 6.0, y_mid), Vector2(start_x + float(k + 1) * step - 6.0, y_mid), lcol, 1.2)
		var col := (Color("c4923e") if tier == 5 else UI.SEAL) if reached else Color(0.58, 0.51, 0.42, 0.34)
		neighbor_bond_bar.draw_circle(Vector2(cx, y_mid), 4.0 if (reached and tier == 5) else (3.4 if reached else 2.5), col, true, -1, true)
		if reached:
			neighbor_bond_bar.draw_circle(Vector2(cx - 1.0, y_mid - 1.0), 1.0, Color(1.0, 0.96, 0.88, 0.62), true, -1, true)
		var lbl := GameCatalogView.neighbor_bond_title(tier)
		var tw := Typography.text_width(font, lbl, 11)
		var tx := clampf(cx - tw * 0.5, 0.0, s.x - tw)
		Typography.draw_text(neighbor_bond_bar, font, Vector2(tx, 26.0), lbl, 11, Color("4b3c2d") if reached else Color("a1937d"))


func _jump_to_featured_entry() -> void:
	# Prioritize cycling through player's cinnabar '赏' stamped favorites in the active volume!
	var prefix := active_volume + ":"
	var vol_favs: Array[String] = []
	for k in favorites:
		var sk := String(k)
		if bool(favorites[k]) and sk.begins_with(prefix):
			vol_favs.append(sk.trim_prefix(prefix))
	vol_favs.sort()
	var cur_key := current_favorite_key().trim_prefix(prefix)
	if not vol_favs.is_empty():
		var pick_fav := vol_favs[_fav_ribbon_cursor % vol_favs.size()]
		if vol_favs.size() > 1 and pick_fav == cur_key:
			_fav_ribbon_cursor += 1
			pick_fav = vol_favs[_fav_ribbon_cursor % vol_favs.size()]
		_fav_ribbon_cursor += 1
		if pick_fav != cur_key:
			match active_volume:
				CodexContract.VOLUME_ITEMS:
					if items_spread != null:
						items_spread.focus_item(pick_fav, true)
						return
				CodexContract.VOLUME_REGIONS:
					if regions_spread != null and pick_fav.is_valid_int():
						regions_spread.select_region(int(pick_fav), true)
						return
				CodexContract.VOLUME_ALMANAC:
					if almanac_spread != null:
						almanac_spread.select_entry(pick_fav, true)
						return
				_:
					open_entry(active_volume, pick_fav, 1)
					return
	var spread := _active_spread()
	if spread != null:
		spread.focus_featured()
		return
	var order := _current_order()
	if order.is_empty():
		return
	var catalog := GameCatalogView.codex_encounter_catalog()
	var pick := ""
	# Prefer a collected Boss (monsters), highest-bond neighbor, or recruited hero different from current.
	for id in order:
		var sid := String(id)
		if sid == active_detail_id:
			continue
		var st := _entry_state(active_volume, sid)
		if active_volume == CodexContract.VOLUME_MONSTERS and bool(catalog.get(sid, {}).get("boss", false)) and st in ["defeated", "seen"]:
			pick = sid
			break
		if active_volume == CodexContract.VOLUME_NEIGHBORS and st == "recruited":
			var blv := int(codex_data.get("neighbors", {}).get(sid, {}).get("bond_level", 0))
			if blv >= 3:
				pick = sid
				break
		if active_volume == CodexContract.VOLUME_HUMANS and st == "recruited":
			pick = sid
			break
	if pick.is_empty():
		for id in order:
			var sid := String(id)
			if sid != active_detail_id and _entry_state(active_volume, sid) in ["defeated", "recruited", "seen"]:
				pick = sid
				break
	if pick.is_empty():
		pick = String(order[0])
	open_entry(active_volume, pick, 1)


func _on_curl_gui_input(event: InputEvent, is_next: bool) -> void:
	var dir := 1 if is_next else -1
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_curl_dir = dir
				_drag_curl_start = mb.global_position
				_drag_curl_t = 0.0
				_drag_curl_consumed = false
			elif _drag_curl_dir == dir:
				var dragged := _drag_curl_t
				_drag_curl_dir = 0
				_drag_curl_t = 0.0
				if _desk_mat != null:
					_desk_mat.set_shader_parameter("curl_drag", 0.0)
				if dragged >= 0.34:
					_drag_curl_consumed = true
					_kick_curl(is_next)
					_step_detail(dir)
				else:
					_animate_curl(is_next, 1.0 if (is_next and _curl_next_hover) or (not is_next and _curl_prev_hover) else 0.0)
	elif event is InputEventMouseMotion and _drag_curl_dir == dir:
		var mm := event as InputEventMouseMotion
		var delta_x := (_drag_curl_start.x - mm.global_position.x) if is_next else (mm.global_position.x - _drag_curl_start.x)
		var delta_y := _drag_curl_start.y - mm.global_position.y
		var dist := maxf(0.0, delta_x * 0.8 + delta_y * 0.45)
		_drag_curl_t = clampf(dist / 130.0, 0.0, 1.0)
		var curl_val := 1.0 + _drag_curl_t * 2.1
		if is_next:
			_curl_next_t = curl_val
		else:
			_curl_prev_t = curl_val
		if _desk_mat != null:
			_desk_mat.set_shader_parameter("curl_drag", _drag_curl_t * float(dir))
		if _drag_curl_t > 0.12:
			var now := Time.get_ticks_msec()
			if now - _last_drag_sound_ms >= 180:
				_last_drag_sound_ms = now
				sound_requested.emit(CodexContract.SOUND_PAGE_DRAG)
		if book_overlay != null:
			book_overlay.queue_redraw()


func _inspect_under_loupe(local_pos: Vector2) -> Dictionary:
	var gpos := global_position + local_pos
	var spread := _active_spread()
	if spread != null:
		return spread.loupe_inspect(gpos)
	if stage_frame != null and not active_detail_id.is_empty():
		var sr := stage_frame.get_global_rect()
		if sr.has_point(gpos):
			var local_sr := Rect2(sr.position - global_position, sr.size)
			var state := _entry_state(active_volume, active_detail_id)
			var is_neighbor := active_volume == CodexContract.VOLUME_NEIGHBORS
			var masked := (state != "recruited") if is_neighbor else (state == "unseen")
			var clue := ""
			if masked and rubbing_overlay != null:
				clue = String(rubbing_overlay.clue_text)
			if is_neighbor and stage_npc_portrait != null and stage_npc_portrait.has_method("get_loupe_texture"):
				var ntex: Texture2D = stage_npc_portrait.get_loupe_texture()
				if ntex != null:
					return {
						"texture": ntex,
						"region": Rect2(Vector2.ZERO, ntex.get_size()),
						"stage_rect": local_sr,
						"zoom": 3.5,
						"flip_h": stage_npc_portrait.flip_h,
						"modulate": stage_npc_portrait.modulate,
						"clue": clue,
						"bg_color": Color("ece2cd"),
					}
			if stage_actor != null and stage_actor.actor != null and stage_actor.actor.sprite_frames != null:
				var sf: SpriteFrames = stage_actor.actor.sprite_frames
				var anim: StringName = stage_actor.actor.animation
				if sf.has_animation(anim):
					var frame_idx := clampi(stage_actor.actor.frame, 0, maxi(0, sf.get_frame_count(anim) - 1))
					var tex := sf.get_frame_texture(anim, frame_idx)
					if tex != null:
						var b := library.bounds(active_detail_id, String(anim))
						var reg := b if b.has_area() else Rect2(Vector2.ZERO, tex.get_size())
						return {
							"texture": tex,
							"region": reg,
							"stage_rect": local_sr,
							"zoom": 4.0,
							"flip_h": stage_actor.actor.flip_h,
							"modulate": stage_actor.modulate,
							"clue": clue,
							"bg_color": Color("ebe2cf"),
						}
			return {"clue": clue, "stage_rect": local_sr}
	# Also inspect any hovered left-page specimen card!
	for cid in cards:
		var card: Control = cards[cid]
		if not is_instance_valid(card) or not card.visible:
			continue
		var cr := card.get_global_rect()
		if not cr.has_point(gpos):
			continue
		var local_cr := Rect2(cr.position - global_position, cr.size)
		var cstate := _entry_state(active_volume, String(cid))
		if active_volume == CodexContract.VOLUME_NEIGHBORS:
			var nport: Control = card.get("npc_portrait")
			if nport != null and nport.has_method("get_loupe_texture"):
				var ntex: Texture2D = nport.get_loupe_texture()
				if ntex != null:
					return {
						"texture": ntex,
						"region": Rect2(Vector2.ZERO, ntex.get_size()),
						"stage_rect": local_cr,
						"zoom": 3.0,
						"modulate": nport.modulate,
						"clue": GameCatalogView.neighbor_profile(String(cid)).get("facility_label", "") if cstate != "recruited" else "",
						"bg_color": Color("f3ead7"),
					}
		elif library.entries.has(String(cid)):
			var def_act := String(library.default_action(String(cid)))
			var pa: Control = card.get("actor")
			if pa != null and pa.actor != null and pa.actor.sprite_frames != null and pa.actor.sprite_frames.has_animation(StringName(def_act)):
				var tex: Texture2D = pa.actor.sprite_frames.get_frame_texture(StringName(def_act), 0)
				if tex != null:
					var b := library.bounds(String(cid), def_act)
					var reg := b if b.has_area() else Rect2(Vector2.ZERO, tex.get_size())
					return {
						"texture": tex,
						"region": reg,
						"stage_rect": local_cr,
						"zoom": 3.0,
						"modulate": pa.modulate,
						"clue": _concise_place(GameCatalogView.codex_encounter_catalog().get(String(cid), {})) if cstate == "unseen" else "",
						"bg_color": Color("f3ead7"),
					}
	return {}


func _tuck_all_margin_slips() -> void:
	if detail_margin_slip != null and detail_margin_slip.is_open:
		detail_margin_slip.set_open(false, false)
	for spread: Control in _all_spreads():
		spread.tuck_margin_slip(false)


func _draw_book_overlay() -> void:
	Canvas._draw_book_overlay(self)


func _load_catalogs() -> void:
	VolumePresenter._load_catalogs(self)


func _focus_ring(radius := 2) -> StyleBox:
	return Canvas._focus_ring(self, radius)


func _hairline(color := Color(0.42, 0.34, 0.24, 0.16)) -> ColorRect:
	return Canvas._hairline(self, color)


func _apply_ink_tab_skin(btn: Button, compact := false, brush_mark := false) -> void:
	Canvas._apply_ink_tab_skin(self, btn, compact, brush_mark)


func _draw_brush_mark(btn: Button) -> void:
	Canvas._draw_brush_mark(self, btn)


func _animate_brush_stroke(target_btn: Button) -> void:
	if _brush_tween != null:
		_brush_tween.kill()
	if not motion_enabled or not is_visible_in_tree():
		_brush_progress = 1.0
		if target_btn != null and is_instance_valid(target_btn):
			target_btn.queue_redraw()
		return
	_brush_progress = 0.08
	var target_ref: WeakRef = weakref(target_btn)
	_brush_tween = TweenSlots.restart_tween(self, &"brush_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_brush_tween.tween_method(func(v: float):
		_brush_progress = v
		var btn_obj: Variant = target_ref.get_ref()
		if btn_obj is Control and is_instance_valid(btn_obj):
			(btn_obj as Control).queue_redraw(), 0.08, 1.0, 0.14)


func _build_ui() -> void:
	Canvas._build_ui(self)


func _animate_curl(is_next: bool, target: float) -> void:
	if is_next:
		if _curl_next_tween != null:
			_curl_next_tween.kill()
		if not motion_enabled or not is_visible_in_tree():
			_curl_next_t = target
			if book_overlay != null:
				book_overlay.queue_redraw()
			return
		_curl_next_tween = TweenSlots.restart_tween(self, &"curl_next_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_curl_next_tween.tween_method(func(v: float):
			_curl_next_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), _curl_next_t, target, 0.16)
	else:
		if _curl_prev_tween != null:
			_curl_prev_tween.kill()
		if not motion_enabled or not is_visible_in_tree():
			_curl_prev_t = target
			if book_overlay != null:
				book_overlay.queue_redraw()
			return
		_curl_prev_tween = TweenSlots.restart_tween(self, &"curl_prev_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_curl_prev_tween.tween_method(func(v: float):
			_curl_prev_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), _curl_prev_t, target, 0.16)


func _kick_curl(is_next: bool) -> void:
	if not motion_enabled or not is_visible_in_tree():
		return
	var rest := (1.0 if _curl_next_hover else 0.0) if is_next else (1.0 if _curl_prev_hover else 0.0)
	if is_next:
		if _curl_next_tween != null:
			_curl_next_tween.kill()
		_curl_next_tween = TweenSlots.restart_tween(self, &"curl_next_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_curl_next_tween.tween_method(func(v: float):
			_curl_next_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), _curl_next_t, 1.38, 0.07)
		_curl_next_tween.tween_method(func(v: float):
			_curl_next_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), 1.38, rest, 0.16)
	else:
		if _curl_prev_tween != null:
			_curl_prev_tween.kill()
		_curl_prev_tween = TweenSlots.restart_tween(self, &"curl_prev_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_curl_prev_tween.tween_method(func(v: float):
			_curl_prev_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), _curl_prev_t, 1.38, 0.07)
		_curl_prev_tween.tween_method(func(v: float):
			_curl_prev_t = v
			if book_overlay != null:
				book_overlay.queue_redraw(), 1.38, rest, 0.16)


func _draw_bookmark_craft(btn: Button, vid: String) -> void:
	Canvas._draw_bookmark_craft(self, btn, vid)


func _animate_bookmark_hover(vid: String, hovered: bool) -> void:
	if not volume_buttons.has(vid):
		return
	var btn: Button = volume_buttons[vid]
	var b := _book_rect()
	var is_active := (vid == active_volume)
	var base_x := b.end.x - 6.0 if is_active else b.end.x + 6.0
	var target_x := base_x + (4.0 if (hovered and not is_active) else 0.0)
	if _tab_tweens.has(vid) and _tab_tweens[vid] != null:
		(_tab_tweens[vid] as Tween).kill()
	if motion_enabled and is_visible_in_tree():
		var tw := TweenSlots.restart_tween(btn, &"tab_hover").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "position:x", target_x, 0.14)
		_tab_tweens[vid] = tw
	else:
		btn.position.x = target_x


func _draw_stage_mount_corners() -> void:
	Canvas._draw_stage_mount_corners(self)


func _build_almanac_goshuincho() -> void:
	Canvas._build_almanac_goshuincho(self)


func _build_regions_spread() -> void:
	Canvas._build_regions_spread(self)


func _build_items_spread() -> void:
	Canvas._build_items_spread(self)


func _layout_book(animated := false) -> void:
	Canvas._layout_book(self, animated)


func _on_resized() -> void:
	_layout_book(false)


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	preload("res://scripts/views/shared/rendering/ui_motion.gd").set_global_motion(enabled)
	if interactive_layer != null:
		interactive_layer.set_motion_enabled(enabled)
	if detail_margin_slip != null:
		detail_margin_slip.set_motion_enabled(enabled)
	if rubbing_overlay != null:
		rubbing_overlay.motion_enabled = enabled
	set_process(is_visible_in_tree() and enabled)
	for spread: Control in _all_spreads():
		spread.set_motion_enabled(enabled and is_visible_in_tree() and spread == _active_spread())
	if not enabled:
		for tw in [_page_tween, _turn_tween, _curl_prev_tween, _curl_next_tween, _brush_tween, _spread_tween]:
			if tw != null:
				tw.kill()
		for tw in _tab_tweens.values():
			if tw != null:
				(tw as Tween).kill()
		_ribbon_angle = 0.0
		_ribbon_vel = 0.0
		_turn_progress = 1.0
		_brush_progress = 1.0
		_curl_prev_t = 1.0 if _curl_prev_hover else 0.0
		_curl_next_t = 1.0 if _curl_next_hover else 0.0
		set_process(false)
		if detail_drawer != null:
			detail_drawer.modulate.a = 1.0
			detail_drawer.position.x = 0.0
		if spread_host != null:
			spread_host.modulate.a = 1.0
		if book_overlay != null:
			book_overlay.queue_redraw()
		queue_redraw()
	for card in cards.values():
		card.set_motion_enabled(enabled)
	_sync_stage_motion()


func apply_environment_context(env: Dictionary) -> void:
	set_environment(env.daylight)
	_page_conditions = env.get("conditions", {})
	_page_phenomena = env.get("active_phenomena", [])
	_season_idx = int(_page_conditions.get("season", _season_idx))
	if interactive_layer != null:
		interactive_layer.set_season(_season_idx)
	if env.has("climate_chronicle"):
		set_climate_chronicle(env.climate_chronicle)


func on_page_focused(changed: bool) -> void:
	if not changed and is_detail_open():
		close_detail()


func snapshot_domains() -> Array[String]:
	return ["common", "calendar", "roster", "forge", "bag", "shop", "codex", "neighbors"]


func snapshot_environment_stamp() -> Array:
	return [_page_conditions.get("solar_term_name", ""), _page_conditions.get("spell_id", ""),
		_page_conditions.get("occasion_id", ""), _page_phenomena.duplicate()]


func present_snapshot(snapshot: Dictionary, _context: Dictionary) -> void:
	set_current_climate(_page_conditions, _page_phenomena)
	render(snapshot)


func has_human_entry(visual_id: String) -> bool:
	return volume_order.get("humans", []).has(visual_id)


func set_environment(value: Vector3) -> void:
	if daylight.distance_squared_to(value) <= 0.0004:
		return
	daylight = value
	if _desk_mat != null:
		_desk_mat.set_shader_parameter("page_daylight", daylight)
	if habitat_stage != null:
		habitat_stage.set_daylight(daylight)
	for spread: Control in _all_spreads():
		if spread.is_visible_in_tree():
			spread.set_daylight(daylight)
	queue_redraw()


func set_item_jumps(jumps: Dictionary) -> void:
	_item_jumps = jumps.duplicate()
	if items_spread != null:
		items_spread.set_available_jumps(jumps)


func open_item_codex(item_id := "") -> void:
	_select_volume(CodexContract.VOLUME_ITEMS, false)
	if items_spread != null and not item_id.is_empty():
		items_spread.focus_item(item_id, false)


func set_climate_chronicle(chronicle: Dictionary) -> void:
	var normalized := AlmanacContract.normalize_chronicle(chronicle)
	if climate_chronicle == normalized:
		return
	climate_chronicle = normalized
	if almanac_spread != null:
		almanac_spread.climate_chronicle = climate_chronicle
		if presentation.has("camp_forage") and almanac_spread.has_method("set_forage_snapshot"):
			almanac_spread.set_forage_snapshot(presentation.get("camp_forage", {}))
	if active_volume == CodexContract.VOLUME_ALMANAC:
		_refresh_almanac_view(false)
		_refresh_header()


func set_current_solar_term(term_name: String) -> void:
	_solar_term = term_name
	if almanac_spread != null:
		almanac_spread.set_current_solar_term(term_name)


func set_current_climate(conditions: Dictionary, active_phenomena: Array = []) -> void:
	_page_conditions = conditions
	_page_phenomena = active_phenomena
	if almanac_spread != null:
		almanac_spread.set_current_climate(conditions, active_phenomena)


func open_almanac_chronicle(sub_filter := "") -> void:
	_select_volume(CodexContract.VOLUME_ALMANAC, false)
	if almanac_spread != null:
		if not sub_filter.is_empty():
			active_lineage = almanac_spread.select_chronicle_filter(sub_filter)
		_refresh_almanac_view(true)


func render(next_presentation: Dictionary) -> void:
	presentation = next_presentation
	codex_data = presentation.get("codex", {})
	VolumePresenter.bind_members(self, presentation)
	if presentation.has("climate_chronicle"):
		climate_chronicle = presentation.get("climate_chronicle", climate_chronicle)
		if almanac_spread != null:
			almanac_spread.climate_chronicle = climate_chronicle
	if almanac_spread != null and presentation.has("camp_forage") and almanac_spread.has_method("set_forage_snapshot"):
		almanac_spread.set_forage_snapshot(presentation.get("camp_forage", {}))
	if not _volume_initialized:
		return
	if active_volume == CodexContract.VOLUME_ALMANAC:
		_refresh_almanac_view(false)
	elif active_volume == CodexContract.VOLUME_REGIONS:
		if regions_spread != null:
			regions_spread.render(presentation, codex_data)
	elif active_volume == CodexContract.VOLUME_ITEMS:
		if items_spread != null:
			items_spread.render(presentation, false)
	else:
		_refresh_cards()
		_ensure_active_selection()
		if is_detail_open():
			_refresh_detail(true)
	_refresh_header()


func is_detail_open() -> bool:
	return active_volume != CodexContract.VOLUME_ALMANAC and active_volume != CodexContract.VOLUME_REGIONS and active_volume != CodexContract.VOLUME_ITEMS and detail_drawer != null and detail_drawer.visible and not active_detail_id.is_empty()


func handle_escape() -> bool:
	if interactive_layer != null and interactive_layer.loupe_active:
		interactive_layer.set_loupe_active(false, true)
		return true
	if detail_margin_slip != null and detail_margin_slip.is_open:
		detail_margin_slip.set_open(false, true)
		return true
	for spread: Control in _all_spreads():
		if spread.tuck_margin_slip(true):
			return true
	return false


func handle_shortcut(event: InputEventKey, viewport: Viewport) -> bool:
	if event == null or not event.pressed or event.echo or event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
		return false
	var focus_owner := viewport.gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return false
	if event.keycode == KEY_BACKSPACE and not _back_entry.is_empty():
		return _return_to_previous_volume()
	var step := InputActions.tab_step(event)
	if step != 0:
		var cur_idx := VOLUME_CYCLE.find(active_volume)
		if cur_idx < 0:
			cur_idx = 0
		sound_requested.emit(CodexContract.SOUND_VOLUME_TURN)
		_select_volume(VOLUME_CYCLE[posmod(cur_idx + step, VOLUME_CYCLE.size())], true)
		return true
	var spread := _active_spread()
	if spread != null:
		match event.keycode:
			KEY_LEFT, KEY_A:
				spread.step_entry(-1)
				return true
			KEY_RIGHT, KEY_D:
				spread.step_entry(1)
				return true
			KEY_SPACE:
				if not (focus_owner is BaseButton):
					spread.pulse_active()
					return true
		return false
	if is_detail_open():
		match event.keycode:
			KEY_LEFT, KEY_A:
				_step_detail(-1)
				return true
			KEY_RIGHT, KEY_D:
				_step_detail(1)
				return true
			KEY_SPACE:
				if not (focus_owner is BaseButton) and _entry_state(active_volume, active_detail_id) != "unseen":
					_toggle_stage_playback()
					return true
	return false


func open_entry(volume: String, visual_id: String, turn_dir := 0) -> void:
	_open_entry_internal(volume, visual_id, turn_dir, true)


func _open_entry_internal(volume: String, visual_id: String, turn_dir := 0, clear_back := true) -> void:
	var target_vol := volume if volume in ["monsters", "humans", "neighbors"] else ("neighbors" if GameCatalogView.is_known_neighbor(visual_id) else "monsters")
	if target_vol == CodexContract.VOLUME_HUMANS and not has_human_entry(visual_id): return
	if not _volume_initialized or active_volume != target_vol:
		_select_volume(target_vol, true, clear_back)
	elif clear_back:
		_clear_back_entry()
	if target_vol == "neighbors":
		if not GameCatalogView.is_known_neighbor(visual_id):
			return
	elif not library.entries.has(visual_id):
		return
	if (upcoming_order.get(target_vol, []) as Array).has(visual_id) and not rumors_expanded:
		rumors_expanded = true
		_rebuild_lineage_bar()
		_apply_filters(false)
	if cards.has(visual_id) and not (cards[visual_id] as Control).visible:
		active_lineage = ""
		collection_filter = CodexContract.FILTER_ALL
		_sync_lineage_pressed()
		_sync_collection_filter_btn()
		_apply_filters(false)

	var prev_id := active_detail_id
	var changed := (prev_id != visual_id)
	var resolved_dir := turn_dir
	if resolved_dir == 0 and changed and not prev_id.is_empty():
		var order := _current_order()
		var prev_idx := order.find(prev_id)
		var next_idx := order.find(visual_id)
		resolved_dir = -1 if (prev_idx >= 0 and next_idx >= 0 and next_idx < prev_idx) else 1
	elif resolved_dir == 0:
		resolved_dir = 1

	var state := _entry_state(target_vol, visual_id)
	var is_blind := (state == "unseen") or (target_vol == "neighbors" and state != "recruited")
	active_detail_id = visual_id
	_demo_one_shot = false
	paused = false
	detail_drawer.visible = true
	_sync_selected_cards()
	_refresh_detail()
	if target_vol != CodexContract.VOLUME_HUMANS: _reveal_card.call_deferred(visual_id)

	if changed:
		if detail_margin_slip != null and detail_margin_slip.is_open:
			detail_margin_slip.set_open(false, false)
		_animate_page_turn(resolved_dir)
		if detail_hanko_seal != null and detail_hanko_seal.visible:
			detail_hanko_seal.play_stamp_in(motion_enabled)
	if book_overlay != null:
		book_overlay.queue_redraw()
	if is_blind:
		sound_requested.emit("ema_blind_tap")
	else:
		sound_requested.emit("page_flip")



func close_detail() -> void:
	# 常驻对开「左目右鉴」下不清空右页，保持书页完整优雅
	paused = false
	_demo_one_shot = false
	_sync_stage_motion()
	if book_overlay != null:
		book_overlay.queue_redraw()


func _animate_page_turn(dir := 1) -> void:
	if detail_drawer == null:
		return
	if _page_tween != null:
		_page_tween.kill()
	if _turn_tween != null:
		_turn_tween.kill()
	_turn_dir = 1 if dir >= 0 else -1
	if not motion_enabled or not is_visible_in_tree():
		detail_drawer.modulate.a = 1.0
		detail_drawer.position.x = 0.0
		_turn_progress = 1.0
		return
	detail_drawer.modulate.a = 0.30
	detail_drawer.position.x = 10.0 * float(_turn_dir)
	_page_tween = TweenSlots.restart_tween(self, &"page_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_page_tween.tween_property(detail_drawer, "modulate:a", 1.0, 0.16)
	_page_tween.parallel().tween_property(detail_drawer, "position:x", 0.0, 0.18)

	_turn_progress = 0.0
	_turn_tween = TweenSlots.restart_tween(self, &"turn_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn_tween.tween_method(func(v: float):
		_turn_progress = v
		if book_overlay != null:
			book_overlay.queue_redraw(), 0.0, 1.0, 0.21)
	if book_overlay != null:
		book_overlay.queue_redraw()
	_nudge_ribbon(-0.26 if _turn_dir >= 0 else 0.26)


func _reveal_card(id: String) -> void:
	var card: Control = cards.get(id)
	if card != null and gallery_scroll.is_ancestor_of(card) and card.is_visible_in_tree():
		gallery_scroll.ensure_control_visible(card)


func _sync_selected_cards() -> void:
	if active_volume == CodexContract.VOLUME_HUMANS:
		VolumePresenter._show_career(self)
		return
	var open := is_detail_open()
	for id in cards:
		cards[id].set_selected(open and id == active_detail_id)


func _unhandled_input(event: InputEvent) -> void:
	PageContract.route_standalone_shortcut(self, event)


func _on_visibility_changed() -> void:
	if is_visible_in_tree() and not _volume_initialized:
		_select_volume(active_volume)
	set_process(is_visible_in_tree() and motion_enabled)
	_sync_stage_motion()
	var active_sp := _active_spread()
	for spread: Control in _all_spreads():
		spread.set_motion_enabled(motion_enabled and is_visible_in_tree() and spread == active_sp)
	for card in cards.values():
		card._sync_state()
	if is_visible_in_tree():
		call_deferred("_layout_book")
		_queue_visible_plates()


func _sync_stage_motion() -> void:
	if stage_actor == null or habitat_stage == null:
		return
	var state := _entry_state(active_volume, active_detail_id)
	var is_neighbor := active_volume == "neighbors"
	var masked := (state != "recruited") if is_neighbor else (state == "unseen")
	var active := MotionGuard.visible(self) and is_detail_open() and not masked
	var live := active and motion_enabled and not paused
	stage_actor.set_motion_enabled(live and not is_neighbor)
	stage_projectile.set_playback(active and not is_neighbor, paused, not motion_enabled)
	if stage_npc_portrait != null:
		stage_npc_portrait.set_motion_enabled(active and motion_enabled and is_neighbor)
	habitat_stage.set_motion_enabled(live)


func _on_right_page_wheel(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or not is_detail_open():
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_WHEEL_DOWN and mb.button_index != MOUSE_BUTTON_WHEEL_UP:
		return
	if detail_scroll != null:
		var vb := detail_scroll.get_v_scroll_bar()
		if vb != null and vb.max_value > vb.page + 4.0:
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and vb.value < vb.max_value - vb.page - 2.0:
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and vb.value > 2.0:
				return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_wheel_flip_ms < WHEEL_FLIP_COOLDOWN_MS:
		return
	_last_wheel_flip_ms = now_ms
	_step_detail(1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	accept_event()


func prepare_initial_volume(volume: String) -> void:
	if not _volume_initialized and volume in VOLUME_CYCLE:
		active_volume = volume

func _select_volume(volume: String, animated := false, clear_back := true) -> void:
	_volume_initialized = true
	if clear_back:
		_clear_back_entry()
	_tuck_all_margin_slips()
	_hide_whisper()
	active_volume = volume
	active_lineage = ""
	collection_filter = CodexContract.FILTER_ALL
	_sync_collection_filter_btn()
	rumors_expanded = false
	active_detail_id = ""
	_demo_one_shot = false
	var is_alm := active_volume == CodexContract.VOLUME_ALMANAC
	var is_reg := active_volume == CodexContract.VOLUME_REGIONS
	var is_itm := active_volume == CodexContract.VOLUME_ITEMS
	if is_alm and almanac_spread == null:
		_build_almanac_goshuincho()
	elif is_reg and regions_spread == null:
		_build_regions_spread()
	elif is_itm and items_spread == null:
		_build_items_spread()
		items_spread.set_available_jumps(_item_jumps)

	for spec in VOLUME_TABS:
		var vid := String(spec.id)
		if volume_buttons.has(vid):
			volume_buttons[vid].set_pressed_no_signal(vid == active_volume)
			volume_buttons[vid].queue_redraw()
		if vid == active_volume and volume_title_label != null:
			UI.set_copy(volume_title_label, String(spec.title))

	left_page_host.visible = not is_alm and not is_reg and not is_itm
	right_page_host.visible = not is_alm and not is_reg and not is_itm
	if almanac_view != null:
		almanac_view.visible = is_alm
	if regions_spread != null:
		regions_spread.visible = is_reg
	if items_spread != null:
		items_spread.visible = is_itm
	if curl_prev_btn != null:
		curl_prev_btn.visible = true
	if curl_next_btn != null:
		curl_next_btn.visible = true

	_layout_book(animated)
	_rendered_detail_key = ""
	var active_sp := _active_spread()
	for spread: Control in _all_spreads():
		if spread == active_sp:
			spread.set_daylight(daylight)
			spread.set_motion_enabled(motion_enabled and is_visible_in_tree())
		else:
			spread.set_motion_enabled(false)
	if is_alm:
		_sync_stage_motion()
		_refresh_almanac_view(true)
		_refresh_header()
	elif is_reg:
		_sync_stage_motion()
		_refresh_header()
		if regions_spread != null:
			regions_spread.render(presentation, codex_data)
	elif is_itm:
		_sync_stage_motion()
		if items_spread != null:
			items_spread.render(presentation, true)
		_refresh_header()
	else:
		_rebuild_lineage_bar()
		_rebuild_cards()
		_refresh_header()
		_refresh_cards()
		_ensure_active_selection()
	if animated and motion_enabled and is_visible_in_tree():
		_nudge_ribbon(-0.42)
		if spread_host != null:
			if _spread_tween != null:
				_spread_tween.kill()
			spread_host.modulate.a = 0.65
			_spread_tween = TweenSlots.restart_tween(self, &"spread_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_spread_tween.tween_property(spread_host, "modulate:a", 1.0, 0.16)
	if book_overlay != null:
		book_overlay.queue_redraw()
	queue_redraw()


func _ensure_active_selection() -> void:
	if active_volume == CodexContract.VOLUME_ALMANAC or active_volume == CodexContract.VOLUME_REGIONS or active_volume == CodexContract.VOLUME_ITEMS:
		return
	var order := _current_order()
	if order.is_empty():
		return
	if not active_detail_id.is_empty() and order.has(active_detail_id):
		detail_drawer.visible = true
		_sync_selected_cards()
		return
	# 优先选中第一个已收集/已遇条目，让打开图鉴右页即呈现精彩活态插画
	var chosen := String(order[0])
	for id in order:
		var st := _entry_state(active_volume, String(id))
		if st in ["defeated", "recruited", "seen"]:
			chosen = String(id)
			break
	active_detail_id = chosen
	paused = false
	detail_drawer.visible = true
	_sync_selected_cards()
	_refresh_detail()


func _rebuild_lineage_bar() -> void:
	VolumePresenter._rebuild_lineage_bar(self)


func _sync_lineage_pressed() -> void:
	VolumePresenter._sync_lineage_pressed(self)


func _rebuild_cards() -> void:
	VolumePresenter._rebuild_cards(self)


func _refresh_header() -> void:
	VolumePresenter._refresh_header(self)


func _entry_state(volume: String, id: String) -> String:
	return VolumePresenter._entry_state(self, volume, id)


func _plate_serial_of(volume: String, id: String) -> int:
	return VolumePresenter._plate_serial_of(self, volume, id)


func _concise_place(enc_meta: Dictionary) -> String:
	return VolumePresenter._concise_place(self, enc_meta)


func _refresh_cards() -> void:
	VolumePresenter._refresh_cards(self)


func _apply_filters(reset_scroll: bool) -> void:
	VolumePresenter._apply_filters(self, reset_scroll)


func _reset_filters() -> void:
	active_lineage = ""
	collection_filter = CodexContract.FILTER_ALL
	_sync_collection_filter_btn()
	if active_volume == CodexContract.VOLUME_ALMANAC:
		_refresh_almanac_view(true)
	else:
		_sync_lineage_pressed()
		_apply_filters(true)


func _current_order() -> Array[String]:
	return VolumePresenter._current_order(self)


func _refresh_page_counter() -> void:
	VolumePresenter._refresh_page_counter(self)


func _step_detail(delta: int) -> void:
	var spread := _active_spread()
	if spread != null:
		spread.step_entry(delta)
		return
	var order := _current_order()
	if order.size() <= 1:
		return
	var idx := order.find(active_detail_id)
	if idx < 0:
		idx = 0
	var target := order[posmod(idx + delta, order.size())]
	open_entry(active_volume, target, 1 if delta >= 0 else -1)


func _toggle_stage_playback() -> void:
	if active_detail_id.is_empty():
		return
	if active_volume == CodexContract.VOLUME_NEIGHBORS:
		_trigger_stage_demo()
		return
	if _entry_state(active_volume, active_detail_id) == "unseen":
		return
	paused = not paused
	sound_requested.emit(CodexContract.SOUND_INK_BRUSH)
	_sync_stage_motion()


func _flip_stage_facing() -> void:
	if active_detail_id.is_empty():
		return
	if active_volume == CodexContract.VOLUME_NEIGHBORS:
		if _entry_state(active_volume, active_detail_id) != "recruited":
			sound_requested.emit(CodexContract.SOUND_BLIND_TAP)
			return
		if stage_npc_portrait != null:
			stage_npc_portrait.set_facing(1 if stage_npc_portrait.flip_h else -1)
			sound_requested.emit(CodexContract.SOUND_INK_BRUSH)
		return
	if _entry_state(active_volume, active_detail_id) == "unseen":
		sound_requested.emit(CodexContract.SOUND_BLIND_TAP)
		return
	if stage_actor != null:
		stage_actor.actor.flip_h = not stage_actor.actor.flip_h
		sound_requested.emit(CodexContract.SOUND_INK_BRUSH)


func _demo_sound_for_action(act: String, is_boss: bool) -> String:
	var a := act.to_lower()
	if not _is_one_shot_demo(a) or a in ["idle", "idle_closed", "idle_open", "idle_transformed", "walk", "run", "run_fast", "runfast", "move", "fly", "hover", "float"]:
		return "ink_brush"
	if a in ["death", "fall", "fly_to_fall"]:
		return "unit_down"
	if a in ["hit", "hurt", "hit_white_silhouette"]:
		return "blade_hit"
	var character_cue := CharacterFoley.cue(active_detail_id, a)
	if not character_cue.is_empty():
		return character_cue
	for kw in ["bow", "arrow", "dart", "shuriken", "bolt", "sniper"]:
		if a.contains(kw):
			return "arrow_hit"
	for kw in ["fire", "flame", "cast", "spore", "frost", "meteor", "rift", "smoke", "orb", "lava", "blackhole", "lightning", "magic", "poison", "acid", "water", "wave", "holy", "arcane", "time_rewind", "silence", "heal", "wish"]:
		if a.contains(kw):
			return "fireball_boom"
	if is_boss:
		return "heavy_hit"
	for kw in ["heavy", "shatter", "roll", "charge", "pounce", "howl", "transform", "tomb", "bomb", "burst", "eruption", "gear", "steam"]:
		if a.contains(kw):
			return "heavy_hit"
	return "blade_hit"


func _is_one_shot_demo(act: String) -> bool:
	var def_act := String(library.default_action(active_detail_id)) if not active_detail_id.is_empty() else "idle"
	if act == def_act or act in ["idle", "walk", "run", "run_fast", "runfast", "move", "fly", "hover", "float", "flying_idle", "float_idle"]:
		return false
	return true


func _on_stage_demo_cycle_done() -> void:
	if not _demo_one_shot or active_detail_id.is_empty() or active_volume == "neighbors":
		return
	_demo_one_shot = false
	var def_act := String(library.default_action(active_detail_id))
	if not def_act.is_empty() and _active_action != def_act:
		stage_projectile.finish_windup()
		_play_stage_action(def_act, false, true)


func _trigger_stage_demo() -> void:
	if active_detail_id.is_empty():
		return
	if active_volume == CodexContract.VOLUME_NEIGHBORS:
		if _entry_state(active_volume, active_detail_id) != "recruited":
			sound_requested.emit(CodexContract.SOUND_BLIND_TAP)
			return
		var ninfo: Dictionary = codex_data.get("neighbors", {}).get(active_detail_id, {})
		var blv := int(ninfo.get("bond_level", 0))
		if stage_npc_portrait != null and stage_npc_portrait.has_method("trigger_reaction"):
			stage_npc_portrait.trigger_reaction(blv >= 3)
		habitat_stage.pulse_signature()
		_trigger_stage_ripple(Color("c99844") if blv >= 3 else Color("8c6f52"))
		sound_requested.emit(CodexContract.SOUND_CHIME if blv >= 3 else CodexContract.SOUND_INK_BRUSH)
		return
	if _entry_state(active_volume, active_detail_id) == "unseen":
		return
	if _stage_cycle_actions.is_empty():
		return
	var next_act := _stage_cycle_actions[_stage_cycle_cursor % _stage_cycle_actions.size()]
	_stage_cycle_cursor += 1
	if next_act == _active_action and _stage_cycle_actions.size() > 1:
		next_act = _stage_cycle_actions[_stage_cycle_cursor % _stage_cycle_actions.size()]
		_stage_cycle_cursor += 1
	var is_boss := active_volume == CodexContract.VOLUME_MONSTERS and bool(GameCatalogView.codex_encounter_catalog().get(active_detail_id, {}).get("boss", false))
	var one_shot := _is_one_shot_demo(next_act)
	var demo_cue := _demo_sound_for_action(next_act, is_boss)
	var defer_cue := one_shot and stage_projectile.will_fire(active_detail_id, StringName(next_act))
	if not defer_cue:
		sound_requested.emit(demo_cue)
	habitat_stage.pulse_signature()
	_trigger_stage_ripple(Color("c99844") if is_boss else Color("5c4834"))
	_play_stage_action(next_act, one_shot, false, demo_cue if defer_cue else "")
	if action_chips.has(next_act):
		_animate_brush_stroke(action_chips[next_act])


func _play_stage_action(action_name: String, one_shot := false, keep_projectile := false, launch_cue := "") -> void:
	if active_detail_id.is_empty() or _entry_state(active_volume, active_detail_id) == "unseen":
		return
	_active_action = action_name
	_demo_one_shot = one_shot
	paused = false
	if not keep_projectile:
		stage_projectile.clear_shot()
	var mode := PixelActor.VisualMode.IDLE if action_name == String(library.default_action(active_detail_id)) else PixelActor.VisualMode.ALL_ACTIONS
	stage_actor.set_visual(library, active_detail_id, mode)
	stage_actor.play_action(StringName(action_name))
	if one_shot:
		stage_projectile.play(active_detail_id, StringName(action_name), launch_cue)
	for key in action_chips:
		action_chips[key].set_pressed_no_signal(key == action_name)
		action_chips[key].queue_redraw()
	_sync_stage_motion()


func _signature_action_name(id: String) -> String:
	if not library.entries.has(id):
		return ""
	var avail: Array[String] = []
	for entry in library.entries[id].animations:
		avail.append(String(entry.name))
	var preferred := String(almanac.get(id, {}).get("action", ""))
	for action in [preferred, String(CharacterFoley.offensive_animation(id)), "flame_breath", "time_rewind", "frost_cast", "spore_aura", "gravity_net", "rift_open", "tomb_place", "trap_place", "smoke", "cast", "howl", "attack2", "attack1", "attack", "roll_attack", "transform"]:
		if not action.is_empty() and avail.has(action):
			return action
	return ""


func _refresh_detail(preserve_stage := false) -> void:
	EntryPresenter._refresh_detail(self, preserve_stage)


func _on_plate_pressed(card: CodexCard) -> void:
	if is_detail_open() and active_detail_id == card.entry_id:
		_trigger_stage_demo()
	else:
		open_entry(active_volume, card.entry_id)

func _queue_visible_plates() -> void:
	if not _plate_update_queued and is_visible_in_tree() and left_page_host.visible:
		_plate_update_queued = true
		_update_visible_plates.call_deferred()

func _update_visible_plates() -> void:
	_plate_update_queued = false
	if not is_visible_in_tree() or not left_page_host.visible:
		return
	if active_volume == CodexContract.VOLUME_HUMANS: return
	var viewport_rect := gallery_scroll.get_global_rect()
	for card: Button in cards.values():
		card.show_plate(card.is_visible_in_tree() and viewport_rect.intersects(card.get_global_rect()))

func _update_grid_columns() -> void:
	if gallery_grid == null or active_volume == CodexContract.VOLUME_HUMANS:
		return
	var lp := _left_page_rect()
	var available := maxf(260.0, lp.size.x - 10.0)
	var cols := 3
	gallery_grid.columns = cols
	if upcoming_grid != null:
		upcoming_grid.columns = cols
	var actual_w := floorf((available - float(cols - 1) * float(CARD_GAP_H)) / float(cols))
	var card_h := 142.0
	for card in cards.values():
		card.custom_minimum_size = Vector2(maxf(108.0, actual_w), card_h)


func _sync_stage_depth_visual(tier: String) -> void:
	_stage_shadow_tier = tier
	if _stage_depth_mat != null:
		var depth_str := 0.0 if tier == "unseen" else (0.45 if tier in ["sketch", "upcoming"] else 1.0)
		_stage_depth_mat.set_shader_parameter("strength", depth_str)
		var rim := Vector3(1.0, 0.94, 0.80)
		if daylight.x >= 0.45:
			rim = Vector3(0.76, 0.84, 1.0)
		elif daylight.y >= 0.35:
			rim = Vector3(1.0, 0.82, 0.62)
		_stage_depth_mat.set_shader_parameter("rim_tint", rim)
	if stage_shadow_layer != null:
		stage_shadow_layer.queue_redraw()


func _draw_stage_ground_shadow() -> void:
	Canvas._draw_stage_ground_shadow(self)


# ── 专属对开分卷（器物 / 地志 / 岁时）统一翻页动效回调 ──

func _on_spread_page_flipped(dir: int, spread: Control) -> void:
	_turn_dir = 1 if dir >= 0 else -1
	if _turn_tween != null:
		_turn_tween.kill()
	var rp: Control = spread.get_right_page() if spread != null else null
	if not motion_enabled or not is_visible_in_tree():
		_turn_progress = 1.0
		if rp != null:
			rp.modulate.a = 1.0
		if book_overlay != null:
			book_overlay.queue_redraw()
		return
	if rp != null:
		rp.modulate.a = 0.34
		var tw := TweenSlots.restart_tween(rp, &"turn_fade").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(rp, "modulate:a", 1.0, 0.16)
	_turn_progress = 0.0
	_turn_tween = TweenSlots.restart_tween(self, &"turn_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn_tween.tween_method(func(v: float):
		_turn_progress = v
		if book_overlay != null:
			book_overlay.queue_redraw(), 0.0, 1.0, 0.21)
	if book_overlay != null:
		book_overlay.queue_redraw()
	_nudge_ribbon(-0.26 if _turn_dir >= 0 else 0.26)


func _refresh_almanac_view(reset_scroll := false) -> void:
	if almanac_spread == null:
		return
	almanac_spread.climate_chronicle = climate_chronicle
	if presentation.has("camp_forage") and almanac_spread.has_method("set_forage_snapshot"):
		almanac_spread.set_forage_snapshot(presentation.get("camp_forage", {}))
	almanac_spread.refresh(reset_scroll, _focus_ring)
