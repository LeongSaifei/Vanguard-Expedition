extends Control
## High-density samurai pixel artwork fills its display slot with crisp NEAREST sampling; source art stays untouched.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const Contract = preload("res://scripts/contracts/achievement_contract.gd")
const DESIGNS := {
	"first_party": ["party", 1, "91aaa5"], "full_roster": ["party", 3, "c5aa76"],
	"first_clear": ["camp", 1, "c5aa76"], "forge_first": ["forge", 1, "91aaa5"],
	"first_duel": ["weapon", 2, "ab5748"], "full_party": ["party", 3, "c5aa76"],
	"duels_5": ["weapon", 3, "ab5748"],
	"weather_6": ["camp", 2, "91aaa5"], "four_seasons": ["home", 3, "c5aa76"],
	"codex_half": ["book", 2, "91aaa5"], "codex_complete": ["member", 3, "ab5748"],
	"level_5": ["upgrade", 1, "91aaa5"], "level_10": ["member", 2, "ab5748"],
	"level_20": ["weapon", 3, "c5aa76"], "break_first": ["metal", 2, "91aaa5"],
	"spec_first": ["skill", 1, "ab5748"], "spec_all": ["book", 3, "91aaa5"],
	"gear_5": ["weapon", 1, "91aaa5"], "gear_10": ["forge", 3, "ab5748"],
	"camp_5": ["camp", 1, "ab5748"], "camp_10": ["home", 2, "c5aa76"],
	"camp_30": ["camp", 3, "c5aa76"], "camp_20": ["camp", 3, "c5aa76"], "gold_10000": ["coin", 2, "c5aa76"],
	"all_level_10": ["party", 2, "ab5748"],
	"lone_wolf": ["member", 2, "c5aa76"], "bare_hands": ["weapon", 2, "ab5748"],
	"even_keel": ["party", 2, "91aaa5"], "carry": ["upgrade", 3, "c5aa76"],
	"hoarder": ["coin", 2, "c5aa76"], "gambler": ["refresh", 2, "ab5748"],
	"awakened": ["skill", 3, "c5aa76"], "mutual": ["weapon", 2, "ab5748"],
	"all_clear": ["camp", 3, "c5aa76"], "peerless": ["skill", 3, "c5aa76"],
	"minimalist": ["party", 2, "ab5748"], "hearth_keeper": ["home", 2, "91aaa5"],
	"storm_battle": ["weapon", 2, "ab5748"], "moonlit_battle": ["skill", 2, "c5aa76"],
	"codex_boss_hunter": ["book", 3, "91aaa5"], "all_weathers": ["camp", 3, "91aaa5"],
	"weather_12": ["camp", 2, "91aaa5"], "solar_terms_6": ["home", 2, "c5aa76"],
	"solar_terms_24": ["home", 3, "c5aa76"], "full_year": ["book", 3, "ab5748"],
	"festival_2": ["camp", 2, "ab5748"], "festival_all": ["home", 3, "91aaa5"],
	"event_all": ["camp", 2, "c5aa76"], "festival_battle": ["weapon", 2, "ab5748"],
	"christmas_battle": ["camp", 3, "ab5748"], "solstice_battle": ["skill", 3, "c5aa76"],
	"npc_first_greet": ["home", 1, "c5aa76"], "npc_meet_all": ["home", 2, "c5aa76"],
	"npc_best_friend": ["camp", 3, "ab5748"], "npc_pet_whisperer": ["party", 3, "c5aa76"],
	"npc_trinket_collector": ["home", 2, "d4ad61"], "npc_festival_spirit": ["camp", 3, "d26947"],
	"npc_stroll_buddy": ["home", 2, "799695"], "npc_story_keeper": ["book", 3, "c5aa76"],
	"npc_peacemaker": ["party", 2, "91aaa5"], "npc_red_thread": ["camp", 3, "a94c3d"],
	"forge_smelt_first": ["forge", 1, "d26947"],
	"forge_doctrine_5": ["book", 2, "91aaa5"],
	"synoptic_spells_all": ["camp", 3, "799695"], "seasonal_items_4": ["home", 2, "d4ad61"],
	"seasonal_items_all": ["book", 3, "a94c3d"], "spell_battle": ["weapon", 3, "d26947"],
}
const ARTWORK := preload("res://assets/icons/_generated/index.gd").BADGE_PATHS
var achievement_id := "first_party"
var plaque_state: int = Contract.PlaqueState.IN_PROGRESS
## 秘闻：MASKED 状态仅画暗环「?」盲印防剧透，解锁后展示专属像素徽章。
var secret := false
var motion_enabled := true
var hovered := false
var phase := 0.0
var burst := 0.0
var _hover_lift := 0.0
var watched_window: Window
var display_size := 64.0


func is_unlocked() -> bool:
	return Contract.is_state_unlocked(plaque_state)


func is_masked() -> bool:
	return plaque_state == Contract.PlaqueState.MASKED


func apply_state(id: String, next_state: int, is_secret := false) -> void:
	if achievement_id != id:
		phase = float(DESIGNS.keys().find(id)) * 0.37
	achievement_id = id
	plaque_state = next_state
	secret = is_secret
	_sync_playback()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2.ONE * display_size
	visibility_changed.connect(_sync_playback)
	_attach_window()

func _enter_tree() -> void:
	call_deferred("_attach_window")

func _attach_window() -> void:
	if not is_inside_tree():
		return
	if watched_window != get_window():
		if is_instance_valid(watched_window) and watched_window.visibility_changed.is_connected(_sync_playback):
			watched_window.visibility_changed.disconnect(_sync_playback)
		watched_window = get_window()
		watched_window.visibility_changed.connect(_sync_playback)
	_sync_playback()

func _exit_tree() -> void:
	if is_instance_valid(watched_window) and watched_window.visibility_changed.is_connected(_sync_playback):
		watched_window.visibility_changed.disconnect(_sync_playback)
	watched_window = null

func set_hovered(active: bool) -> void:
	if hovered == active:
		return
	hovered = active
	if not active and not motion_enabled:
		_hover_lift = 0.0
	_sync_playback()

func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if not enabled:
		burst = 0.0
		_hover_lift = 0.0
	_sync_playback()

func celebrate() -> void:
	burst = 1.0 if motion_enabled else 0.0
	_sync_playback()

func _sync_playback() -> void:
	var target_lift := 2.0 if (hovered and motion_enabled and is_unlocked()) else 0.0
	var needs_lift := absf(_hover_lift - target_lift) > 0.04
	var active := is_inside_tree() and is_visible_in_tree() and get_window().visible and motion_enabled and (burst > 0.0 or needs_lift)
	if not active and not motion_enabled:
		_hover_lift = 0.0
	set_process(active)
	queue_redraw()

func _process(delta: float) -> void:
	phase += delta
	burst = maxf(0.0, burst - delta / 0.58)
	var target_lift := 2.0 if (hovered and motion_enabled and is_unlocked()) else 0.0
	_hover_lift = lerpf(_hover_lift, target_lift, 1.0 - exp(-delta * 26.0))
	if burst <= 0.0 and absf(_hover_lift - target_lift) <= 0.04:
		_hover_lift = target_lift
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) * 0.43
	if is_masked():
		_draw_locked_secret(center, radius)
		return
	var unlocked_now := is_unlocked()
	var design: Array = DESIGNS.get(achievement_id, DESIGNS.first_party)
	var accent := Color(str(design[2])) if unlocked_now else Color("a79d88")
	var lift := roundf(_hover_lift) if motion_enabled else 0.0
	var dish_r := minf(size.x, size.y) * 0.47
	if secret and unlocked_now:
		draw_circle(center, dish_r, Color("d4b572", 0.16))
		draw_arc(center, dish_r, 0.0, TAU, 28, Color("cfa24c", 0.50), 1.1, true)
	elif unlocked_now:
		draw_circle(center, dish_r, Color("dfd2b8", 0.36))
		draw_arc(center, dish_r, PI * 1.12, PI * 1.88, 20, Color("8a7456", 0.16), 1.0, true)
		draw_arc(center, dish_r, PI * 0.12, PI * 0.88, 20, Color(1.0, 0.98, 0.92, 0.44), 1.0, true)
	var destination := artwork_rect()
	var artwork := UIIcons.texture_at("achievements/" + (achievement_id if ARTWORK.has(achievement_id) else "first_party"), int(destination.size.x))
	destination.position.y -= lift
	draw_texture_rect(artwork, destination, false,
		Color.WHITE if unlocked_now else Color(0.78, 0.78, 0.75, 0.92))
	if not unlocked_now:
		var lock_size := Vector2(12, 12)
		draw_texture_rect(UIIcons.texture_at("lock", 12), Rect2((center + size*Vector2(0.20,0.17)).floor(), lock_size.floor()), false)
	if burst > 0.0:
		var ring_r := radius * (0.95 + (1.0 - burst) * 0.42)
		draw_arc(center, ring_r, 0.0, TAU, 28, Color("e8bf68", burst * 0.58), 1.6, true)
		for index in 8:
			var direction := Vector2.from_angle(TAU * index / 8.0 + (1.0 - burst) * 0.25)
			var distance := radius * (0.98 + (1.0 - burst) * 0.30)
			var ray_len := (4.5 if index % 2 == 0 else 2.5) * burst
			var ray_col := Color("d9593d", burst * 0.9) if index % 2 == 1 else Color(accent, burst)
			draw_line(center + direction * distance, center + direction * (distance + ray_len), ray_col, 1.4, true)


## 未发现秘闻的盲印：暗环 + 宋体问号，解锁前不暴露任何专属图案。
func _draw_locked_secret(center: Vector2, radius: float) -> void:
	var accent := Color("9e937f")
	draw_circle(center, radius, Color(accent, 0.07))
	draw_arc(center, radius, 0.0, TAU, 28, Color(accent, 0.36), 2.0, true)
	draw_arc(center, radius * 0.62, 0.0, TAU, 20, Color(accent, 0.20), 1.0, true)
	var font: Font = Typography.SECTION if Typography.SECTION != null else get_theme_default_font()
	if font == null:
		return
	var glyph := "?"
	var extent := Typography.text_size(font, glyph, 18)
	Typography.draw_text(self, font, center + Vector2(-extent.x / 2.0, extent.y * 0.34), glyph, 18, Color(accent, 0.68))


func artwork_rect() -> Rect2:
	var extent := Vector2.ONE * display_size
	return Rect2(((size-extent)/2.0).floor(),extent)
