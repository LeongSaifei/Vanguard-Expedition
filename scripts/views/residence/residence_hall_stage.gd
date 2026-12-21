@tool
extends "res://scripts/views/shared/rendering/interior_stage_base.gd"
const HallCanvas = preload("res://scripts/views/residence/residence_hall_canvas.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Immersive full-canvas Japanese Residence Interior Stage ("居所室内大厅"):
## - Pure-code 560x350 procedural 3-floor Machiya inn interior (2x integer pixel scale on 1120x700)
##   with shader-driven daylight/dusk/night beams, radial lantern pools & climate harmony
## - Up to 10 standing animated pixel characters per floor (5x2 staggered rows)
##   with lower floors prioritizing recruited members and upper floors showing remaining heroes
## - Idle-scale locked click reactions & body-only action selection across all 50 Human roles
## - Smooth synchronized selection transition (camera focus, tatami seal pulse, drawer slide)
## - Clickable physical wooden Box-Staircase ("箱阶梯") + smooth vertical floor transitions
## - Dedicated Level-Up ("LV UP!") & Forge celebration VFX right on the standing character

const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
signal character_clicked(visual_id: String)
signal empty_clicked
signal floor_changed(floor_index: int, floor_count: int)
signal prop_interacted(kind: String)
signal feedback_audio_requested(kind: String)

const Contract = preload("res://scripts/contracts/residence_contract.gd")
const CharacterPreview = preload("res://scripts/views/shared/characters/pixel_actor.gd")
const InteriorArt = preload("res://scripts/views/residence/residence_interior_art.gd")
const InteriorShader = preload("res://assets/residence/shaders/residence_interior.gdshader")
const ActorLitShader = preload("res://assets/residence/shaders/residence_actor_lit.gdshader")
const ActorShadowShader = preload("res://assets/residence/shaders/residence_actor_shadow.gdshader")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const PLAQUE_FONT: Font = UI.Typography.PLAQUE
const ZABUTON_OWNED: Texture2D = preload("res://assets/residence/interior/zabuton_owned.png")
const ZABUTON_GUEST: Texture2D = preload("res://assets/ui/textures/zabuton_guest.png")

const SLOTS_PER_FLOOR := Contract.SLOTS_PER_FLOOR
const UNIFORM_HERO_ZOOM := Contract.UNIFORM_HERO_ZOOM # Yields exact 2.0x integer pixel scale on front row (matching 560x350 -> 1120x700 2x room art)
static var FLOOR_NUMERALS: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/residence_ui.json").data["residence_hall_stage.floor_numerals"])
static var FLOOR_ROOMS: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/residence_ui.json").data["residence_hall_stage.floor_rooms"])
static var FLOOR_TITLES: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/residence_ui.json").data["residence_hall_stage.floor_titles"])

const REACTION_PREFERRED := [
	"attack1", "attack", "attack2", "attack3", "attack_bow", "attack4",
	"cast", "dash", "flagplant", "block", "parry", "pounce", "step_dash",
	"shield", "drink_potion", "drink", "heal", "toss", "silence_cast",
	"time_rewind", "trap_place", "fire_wave", "shurikenthrow", "shadowstep",
]
const REACTION_EXCLUDED := [
	"idle", "death", "dead", "die", "hurt", "hit", "hit_white_silhouette",
	"arrow_move", "arrow_static", "spear", "spear_move", "orb_move", "orb_explode",
	"bolt_move", "shell_move", "shell_explode", "bottle_move", "bottle_impact",
	"dart_move", "bombmove", "bombexplode", "vanish",
	"jump", "fall", "run", "run_fast", "runfast", "walk", "move",
	"going_up", "going_down", "hover", "float", "crouch", "slide", "roll", "smoke",
]

const INK := Color("241b15")
const WOOD_DEEP := Color("3b291c")
const WOOD_DARK := Color("563c29")
const WOOD_MID := Color("7a573b")
const WOOD_WARM := Color("9c704a")
const WOOD_HI := Color("bc8f63")
const VERMILION := Color("a83f2e")
const VERMILION_HI := Color("cc5640")
const GOLD := Color("d9ad52")
const GOLD_HI := Color("f7dc8d")
const LOCKED_TINT := Color(0.62, 0.67, 0.74, 0.88)
const BACK_ROW_DEPTH_TINT := Color(0.87, 0.85, 0.82, 1.0)

var motion_enabled := true
var camp_level := 1
var daylight := Vector3.ZERO
var season := 0
var moon_phase := 0.5
var rain_rate := 0.0
var snow_rate := 0.0
var wind := 0.0
var elapsed := 0.0

var library: RefCounted
var floors: Array = [] # Array of {"title": String, "is_owned_floor": bool, "entries": Array[Dictionary]}
var current_floor := 0
var show_unrecruited_guests := false
var unlocked_floors := 1
var next_floor_camp := -1
var selected_visual := ""
var hovered_visual := ""
var hovered_stairs := "" # "up" | "down" | ""
var hovered_plaque := false
var drawer_open := false
var _last_wheel_ms := 0
var drawer_width := 0.0
var _target_drawer_width := 0.0

# Synchronized selection focus & seal pulse transition state (0..1)
var _selection_t := 0.0
var _focus_nx := 0.42
var _focus_ny := 0.72
var _seal_pulse := 0.0
var _focus_tween: Tween
var _fallback_drawer_tween: Tween

# Vertical floor-climb slide transition (-1..1 normalized offset)
var _floor_slide := 0.0
var _slide_tween: Tween
var last_floor_direction := 0 # +1 up, -1 down
var last_floor_change_manual := true
var _reaction_cursor: Dictionary = {} # visual_id -> int
var _select_bounce_vid := ""
var _select_bounce := 0.0

# Scene layers: RoomBackdrop (shader) -> FloorMarkers -> ActorCastShadows -> StandingActors (6) -> HallVfxOverlay
var _backdrop: TextureRect
var _backdrop_material: ShaderMaterial
var _markers_layer: Control
var _shadows_layer: Control
var _shadow_material: ShaderMaterial
var _actors_host: Control
var _back_plates_layer: Control
var _actor_nodes: Array[Control] = []
var _actor_materials: Array[ShaderMaterial] = []
var _actor_hover_t: Dictionary = {} # visual_id -> float (0..1 smooth hover spring)
var _actor_hop_y: Dictionary = {} # visual_id -> float (ground offset during celebration jump)
var _actor_hit_rects: Dictionary = {} # visual_id -> Rect2
var _actor_foot_points: Dictionary = {} # visual_id -> Vector2
var _actor_col_pitch: Dictionary = {} # visual_id -> float (nearest same-row horizontal pitch)
var _actor_is_back: Dictionary = {} # visual_id -> bool
var _actor_entries: Dictionary = {} # visual_id -> Dictionary
var _stair_up_rect := Rect2()
var _stair_down_rect := Rect2()
var _last_mouse_pos := Vector2(-1.0, -1.0)
var _vfx_overlay: Control

# Active Level-Up / Forge celebration effects (supports overlapping & rapid clicks!)
var _celebrations: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

# Lightweight tactile room-prop easter egg state (zero popups!)
var hovered_prop := "" # "hibachi" | "katana" | "censer" | "lantern_0" | "lantern_1" | ""
var _lantern_angle: Array[float] = [0.0, 0.0]
var _lantern_vel: Array[float] = [0.0, 0.0]
var _hibachi_flare := 0.0
var _katana_gleam := 0.0
var _prop_wisps: Array[Dictionary] = []

# Circadian & weather in-place living rhythm (pure view state, zero auto audio, zero save mutations)
var _actor_life: Dictionary = {} # visual_id -> {"state": String, "flip": bool, "turn_left": float, "wake_t": float, "zzz_cd": float}
var _life_emotes: Array[Dictionary] = [] # [{"visual_id": String, "kind": String, "life": float, "max_life": float, "phase": float}]
var _life_next_tick := 4.5


func _ready() -> void:
	configure_stage()
	_rng.seed = 202611

	_backdrop = make_backdrop("RoomBackdrop", InteriorShader)
	_backdrop_material = _backdrop.material as ShaderMaterial
	add_child(_backdrop)

	_markers_layer = make_overlay("FloorMarkers", _draw_floor_markers)
	add_child(_markers_layer)

	_shadows_layer = Control.new()
	_shadows_layer.name = "ActorCastShadows"
	_shadows_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shadows_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadows_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = ActorShadowShader
	_shadows_layer.material = _shadow_material
	_shadows_layer.draw.connect(_draw_actor_cast_shadows)
	add_child(_shadows_layer)

	_actors_host = Control.new()
	_actors_host.name = "StandingActors"
	_actors_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_actors_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_actors_host)

	for i in range(SLOTS_PER_FLOOR):
		var preview: Control = CharacterPreview.new()
		preview.name = "FloorSlot%d" % i
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.clip_contents = false
		preview.preserve_relative_size = true
		preview.focus_idle_camera = true
		preview.keep_idle_scale = true
		preview.ground_ratio = 0.88
		preview.scale_step = 0.25
		preview.visible = false
		var lit_mat := ShaderMaterial.new()
		lit_mat.shader = ActorLitShader
		preview.actor.material = lit_mat
		preview.actor.animation_finished.connect(_on_slot_animation_finished.bind(preview))
		preview.actor.frame_changed.connect(_on_slot_frame_changed.bind(i))
		_actors_host.add_child(preview)
		_actor_nodes.append(preview)
		_actor_materials.append(lit_mat)

	# Mid-depth layer positioned between back-row and front-row actors so resting back-row nameplates never paste over front-row faces!
	_back_plates_layer = Control.new()
	_back_plates_layer.name = "BackRowNameplates"
	_back_plates_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back_plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_plates_layer.draw.connect(_draw_back_row_nameplates)
	_actors_host.add_child(_back_plates_layer)

	# Foreground VFX overlay drawn ON TOP of standing actors (sparkles, LV UP banner, chamfered nameplates)
	_vfx_overlay = Control.new()
	_vfx_overlay.name = "HallVfxOverlay"
	_vfx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vfx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_overlay.draw.connect(_draw_foreground_overlay)
	add_child(_vfx_overlay)

	resized.connect(_layout_floor_actors)
	mouse_exited.connect(_on_mouse_exited)
	MotionGuard.bind(self, _sync_stage_motion)


func _sync_stage_motion() -> void:
	MotionGuard.sync(self, not Engine.is_editor_hint() and motion_enabled)
	if MotionGuard.visible(self):
		_sync_backdrop_uniforms()
		_redraw_all()


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	_sync_stage_motion()
	for node in _actor_nodes:
		node.set_motion_enabled(enabled)
	if not enabled:
		if _slide_tween != null:
			_slide_tween.kill()
			_slide_tween = null
		if _focus_tween != null:
			_focus_tween.kill()
			_focus_tween = null
		if _fallback_drawer_tween != null:
			_fallback_drawer_tween.kill()
			_fallback_drawer_tween = null
		_floor_slide = 0.0
		drawer_width = _target_drawer_width
		_selection_t = 1.0 if drawer_open else 0.0
		_seal_pulse = 1.0 if drawer_open else 0.0
		var sel_slot := _slot_norm_for_visual(selected_visual)
		if sel_slot.x > 0.0:
			_focus_nx = sel_slot.x
			_focus_ny = sel_slot.y
		_particles.clear()
		_reset_living_rhythm()
		for c in _celebrations:
			c.time = minf(float(c.time), 0.35)
		_layout_floor_actors()
		_redraw_all()
	else:
		_sync_backdrop_uniforms()


func set_environment(new_daylight: Vector3, new_season := 0, level := 1, new_moon_phase := -1.0, new_rain := -1.0, new_snow := -1.0, new_wind := 0.0) -> void:
	var was_night := day_bucket(daylight, 0.52, 0.42) == 2
	daylight = new_daylight
	season = clampi(new_season, 0, 3)
	camp_level = clampi(level, 1, 39)
	if new_moon_phase >= 0.0:
		moon_phase = fposmod(new_moon_phase, 1.0)
	if new_rain >= 0.0:
		rain_rate = clampf(new_rain, 0.0, 1.0)
	if new_snow >= 0.0:
		snow_rate = clampf(new_snow, 0.0, 1.0)
	wind = clampf(new_wind, -1.0, 1.0)
	if was_night and day_bucket(daylight, 0.52, 0.42) != 2:
		_wake_all_dozers()
	_sync_backdrop_texture()
	_sync_backdrop_uniforms()
	_sync_actor_lighting()
	_redraw_all()


func begin_drawer_transition(is_open: bool, target_width: float) -> void:
	drawer_open = is_open
	_target_drawer_width = target_width if is_open else 0.0
	if is_open:
		if not selected_visual.is_empty():
			wake_visual(selected_visual, false)
		_trigger_focus_pulse(selected_visual, true)


func set_drawer_transition(t: float, target_width: float, is_open: bool) -> void:
	drawer_open = is_open
	_target_drawer_width = target_width if is_open else 0.0
	_selection_t = clampf(t, 0.0, 1.0)
	drawer_width = target_width * _selection_t
	_layout_floor_actors()
	_redraw_all()


func set_drawer_inset(is_open: bool, target_width: float, animate := true) -> void:
	drawer_open = is_open
	_target_drawer_width = target_width if is_open else 0.0
	if _fallback_drawer_tween != null:
		_fallback_drawer_tween.kill()
		_fallback_drawer_tween = null
	var target_t := 1.0 if is_open else 0.0
	if animate and motion_enabled and is_inside_tree():
		if is_open:
			if not selected_visual.is_empty():
				wake_visual(selected_visual, false)
			_trigger_focus_pulse(selected_visual, true)
		var dur := float(Contract.MOTION.drawer_open_sec if is_open else Contract.MOTION.drawer_close_sec)
		_fallback_drawer_tween = TweenSlots.restart_tween(self, &"fallback_drawer_tween").set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_fallback_drawer_tween.tween_method(func(val: float):
			_selection_t = val
			drawer_width = target_width * val
			_layout_floor_actors()
			_redraw_all(), _selection_t, target_t, dur)
	else:
		_selection_t = target_t
		drawer_width = _target_drawer_width
		_seal_pulse = target_t
		var sel_slot := _slot_norm_for_visual(selected_visual)
		if sel_slot.x > 0.0:
			_focus_nx = sel_slot.x
			_focus_ny = sel_slot.y
		_layout_floor_actors()
		_redraw_all()


static func _floor_numeral(floor_idx: int) -> String:
	if floor_idx >= 0 and floor_idx < FLOOR_NUMERALS.size():
		return FLOOR_NUMERALS[floor_idx]
	if floor_idx >= 10 and floor_idx < 19:
		return GameText.residence_ui("residence_hall_stage.floor_numeral") + FLOOR_NUMERALS[floor_idx - 10]
	return str(floor_idx + 1)


static func _floor_title_for(floor_idx: int) -> String:
	var room: String = FLOOR_ROOMS[floor_idx] if floor_idx >= 0 and floor_idx < FLOOR_ROOMS.size() else GameText.residence_ui("residence_hall_stage.floor_title_for")
	return GameText.residence_ui("residence_hall_stage.floor_title_for_2") % [_floor_numeral(floor_idx), room]


func present_roster(source_library: RefCounted, owned_entries: Array, other_entries: Array = [], selected_id := "", unlocked_floor_count := -1, next_unlock_camp := -1) -> void:
	library = source_library
	selected_visual = selected_id
	floors.clear()
	next_floor_camp = next_unlock_camp

	# Residence defaults to displaying recruited members only, with floor count gated by camp level
	# (10 slots/floor, scaling seamlessly up to 50 heroes / 5 floors when ROSTER_LIMIT expands).
	var needed_owned_floors := maxi(1, int(ceil(float(owned_entries.size()) / float(SLOTS_PER_FLOOR))))
	unlocked_floors = unlocked_floor_count if unlocked_floor_count > 0 else needed_owned_floors
	var owned_floor_count := maxi(unlocked_floors, needed_owned_floors)
	for fi in range(owned_floor_count):
		var start_idx := fi * SLOTS_PER_FLOOR
		var slice: Array = owned_entries.slice(start_idx, mini(start_idx + SLOTS_PER_FLOOR, owned_entries.size())) if start_idx < owned_entries.size() else []
		floors.append({"title": _floor_title_for(fi), "is_owned_floor": true, "entries": slice})

	# Optional opt-in catalog guest floors remain supported via show_unrecruited_guests when explicitly enabled.
	if show_unrecruited_guests and not other_entries.is_empty():
		var idx2 := 0
		while idx2 < other_entries.size():
			var slice2 := other_entries.slice(idx2, mini(idx2 + SLOTS_PER_FLOOR, other_entries.size()))
			var f_idx2 := floors.size()
			floors.append({"title": _floor_title_for(f_idx2), "is_owned_floor": false, "entries": slice2})
			idx2 += SLOTS_PER_FLOOR

	var prev_floor := current_floor
	current_floor = clampi(current_floor, 0, maxi(0, floors.size() - 1))
	var floor_clamped := current_floor != prev_floor
	if floor_clamped:
		last_floor_direction = -1 if current_floor < prev_floor else 1
		_last_mouse_pos = Vector2(-1.0, -1.0)
		hovered_visual = ""
		hovered_stairs = ""
		hovered_prop = ""
		hovered_plaque = false
		_celebrations.clear()
		_particles.clear()
		_prop_wisps.clear()
		_reset_living_rhythm()
		_floor_slide = 0.0
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	_sync_floor_actors()
	_layout_floor_actors()
	if floor_clamped:
		floor_changed.emit(current_floor, floors.size())
	_redraw_all()


func floor_count() -> int:
	return maxi(1, floors.size())


func get_stage_state() -> Dictionary:
	var life_summary: Dictionary = {}
	for vid in _actor_foot_points:
		var vid_s := String(vid)
		life_summary[vid_s] = get_actor_life_state(vid_s)
	return {
		"current_floor": current_floor,
		"floor_count": floor_count(),
		"unlocked_floors": unlocked_floors,
		"next_floor_camp": next_floor_camp,
		"drawer_open": drawer_open,
		"motion_enabled": motion_enabled,
		"selected_visual": selected_visual,
		"hovered_visual": hovered_visual,
		"visible_visuals": ordered_floor_visuals(),
		"life_states": life_summary,
		"active_emotes": _life_emotes.size(),
	}


func get_actor_life_state(visual_id: String) -> String:
	if _actor_life.has(visual_id):
		return String(_actor_life[visual_id].get("state", Contract.LIFE_STATE_IDLE))
	return Contract.LIFE_STATE_IDLE


func active_life_emote_count() -> int:
	return _life_emotes.size()


func _reset_living_rhythm() -> void:
	_actor_life.clear()
	_life_emotes.clear()
	_life_next_tick = 4.5
	for node in _actor_nodes:
		if is_instance_valid(node) and is_instance_valid(node.actor):
			node.actor.speed_scale = 1.0
			node.actor.scale.x = absf(float(node.actor.scale.x))


func _wake_all_dozers() -> void:
	var woke_any := false
	for vid in _actor_life.keys():
		if String(_actor_life[vid].get("state", "")) == Contract.LIFE_STATE_DOZE:
			wake_visual(String(vid), false)
			woke_any = true
	if woke_any:
		_layout_floor_actors()


func wake_visual(visual_id: String, playful := true) -> bool:
	if visual_id.is_empty():
		return false
	var st: Dictionary = _actor_life.get(visual_id, {})
	var was_dozing := String(st.get("state", Contract.LIFE_STATE_IDLE)) == Contract.LIFE_STATE_DOZE
	var had_pose := was_dozing or bool(st.get("flip", false)) or float(st.get("turn_left", 0.0)) > 0.0
	if not had_pose:
		return false
	st["state"] = Contract.LIFE_STATE_IDLE
	st["flip"] = false
	st["turn_left"] = 0.0
	st["zzz_cd"] = 0.0
	if playful and was_dozing and motion_enabled:
		st["wake_t"] = float(Contract.MOTION.life_wake_sec)
	_actor_life[visual_id] = st
	for i in range(_life_emotes.size() - 1, -1, -1):
		if String(_life_emotes[i].visual_id) == visual_id and String(_life_emotes[i].kind) == Contract.EMOTE_ZZZ:
			_life_emotes.remove_at(i)
	if playful and was_dozing and motion_enabled:
		_spawn_life_emote(visual_id, Contract.EMOTE_SPARK, 1.15, true)
	var node := _actor_for_visual(visual_id)
	if node != null:
		_sync_actor_life_pose(node, visual_id)
	_sync_actor_lighting()
	_redraw_all()
	return was_dozing


func _spawn_life_emote(visual_id: String, kind: String, duration := -1.0, force := false) -> void:
	if not motion_enabled or visual_id.is_empty() or not Contract.is_valid_emote(kind):
		return
	for i in range(_life_emotes.size() - 1, -1, -1):
		if String(_life_emotes[i].visual_id) == visual_id:
			_life_emotes.remove_at(i)
	var max_n := int(Contract.MOTION.life_max_emotes)
	if _life_emotes.size() >= max_n:
		if force:
			_life_emotes.remove_at(0)
		else:
			return
	var dur := duration if duration > 0.0 else float(Contract.MOTION.life_emote_sec)
	_life_emotes.append({
		"visual_id": visual_id,
		"kind": kind,
		"life": 0.0,
		"max_life": dur,
		"phase": _rng.randf_range(0.0, TAU),
	})


func _has_celebration_for(visual_id: String) -> bool:
	for c in _celebrations:
		if String(c.visual_id) == visual_id:
			return true
	return false


func _sync_actor_life_pose(node: Control, visual_id: String) -> void:
	if node == null or not is_instance_valid(node) or not is_instance_valid(node.actor):
		return
	var st: Dictionary = _actor_life.get(visual_id, {})
	var want_flip := motion_enabled and bool(st.get("flip", false)) and not (drawer_open and visual_id == selected_visual)
	var sx_abs: float = absf(float(node.actor.scale.x))
	node.actor.scale.x = -sx_abs if want_flip else sx_abs
	var is_dozing := motion_enabled and String(st.get("state", "")) == Contract.LIFE_STATE_DOZE and not (drawer_open and visual_id == selected_visual)
	var on_default := library == null or String(node.action) == String(library.default_action(visual_id))
	node.actor.speed_scale = float(Contract.MOTION.life_doze_speed_scale) if (is_dozing and on_default) else 1.0


func trigger_life_beat(target_vid := "") -> String:
	if not motion_enabled or current_floor < 0 or current_floor >= floors.size():
		return ""
	var entries: Array = floors[current_floor].entries
	if entries.is_empty():
		return ""
	var candidates: Array[String] = []
	for e in entries:
		var vid := String(e.get("visual_id", ""))
		if vid.is_empty() or not bool(e.get("owned", false)) or not String(e.get("state", "")).is_empty():
			continue
		if drawer_open and vid == selected_visual:
			continue
		if _has_celebration_for(vid):
			continue
		if not target_vid.is_empty() and vid != target_vid:
			continue
		candidates.append(vid)
	if candidates.is_empty():
		return ""
	var chosen := candidates[_rng.randi_range(0, candidates.size() - 1)]
	var hall_w := _active_hall_width()
	var fp: Vector2 = _actor_foot_points.get(chosen, Vector2(hall_w * 0.5, size.y * 0.8))
	var nx := fp.x / maxf(1.0, hall_w)
	var db := day_bucket(daylight, 0.52, 0.42)
	var is_snowing := snow_rate >= 0.15
	var is_raining := rain_rate >= 0.15
	var near_hibachi := current_floor == 0 and nx >= 0.56
	var st: Dictionary = _actor_life.get(chosen, {
		"state": Contract.LIFE_STATE_IDLE,
		"flip": false,
		"turn_left": 0.0,
		"wake_t": 0.0,
		"zzz_cd": 0.0,
	})
	var hold_t := float(Contract.MOTION.life_turn_hold_sec)

	if db == 2:
		if is_snowing and near_hibachi and _rng.randf() < 0.55:
			st["state"] = Contract.LIFE_STATE_GAZE
			st["flip"] = false
			st["turn_left"] = hold_t
			_actor_life[chosen] = st
			_spawn_life_emote(chosen, Contract.EMOTE_EMBER)
		else:
			var doze_count := 0
			for k in _actor_life:
				if String(_actor_life[k].get("state", "")) == Contract.LIFE_STATE_DOZE:
					doze_count += 1
			var max_dozers := maxi(1, int(ceil(float(candidates.size()) * 0.5)))
			if String(st.get("state", "")) == Contract.LIFE_STATE_DOZE or doze_count < max_dozers or not target_vid.is_empty():
				st["state"] = Contract.LIFE_STATE_DOZE
				st["flip"] = false
				st["turn_left"] = 0.0
				st["zzz_cd"] = _rng.randf_range(5.5, 9.0)
				_actor_life[chosen] = st
				_spawn_life_emote(chosen, Contract.EMOTE_ZZZ, 3.8)
			else:
				st["state"] = Contract.LIFE_STATE_GAZE
				st["flip"] = nx > 0.48
				st["turn_left"] = hold_t
				_actor_life[chosen] = st
				if is_snowing:
					_spawn_life_emote(chosen, Contract.EMOTE_SNOW)
				elif is_raining:
					_spawn_life_emote(chosen, Contract.EMOTE_RAIN)
	elif is_snowing or is_raining:
		st["state"] = Contract.LIFE_STATE_GAZE
		if near_hibachi and (is_snowing or _rng.randf() < 0.45):
			st["flip"] = false
			st["turn_left"] = hold_t
			_actor_life[chosen] = st
			_spawn_life_emote(chosen, Contract.EMOTE_EMBER)
		else:
			st["flip"] = nx > 0.48
			st["turn_left"] = hold_t
			_actor_life[chosen] = st
			_spawn_life_emote(chosen, Contract.EMOTE_SNOW if is_snowing else Contract.EMOTE_RAIN)
	elif db == 1:
		st["state"] = Contract.LIFE_STATE_TEA
		st["flip"] = nx > 0.50
		st["turn_left"] = hold_t
		_actor_life[chosen] = st
		_spawn_life_emote(chosen, Contract.EMOTE_TEA)
	else:
		var acts := choose_reaction_actions(chosen)
		if not acts.is_empty() and (_rng.randf() < 0.65 or not target_vid.is_empty()):
			st["state"] = Contract.LIFE_STATE_DRILL
			st["flip"] = false
			st["turn_left"] = 0.0
			_actor_life[chosen] = st
			play_reaction(chosen, true)
			_spawn_life_emote(chosen, Contract.EMOTE_SPARK, 2.2)
		else:
			st["state"] = Contract.LIFE_STATE_GAZE
			st["flip"] = nx > 0.48
			st["turn_left"] = hold_t
			_actor_life[chosen] = st
			_spawn_life_emote(chosen, Contract.EMOTE_SPARK, 2.0)

	var node := _actor_for_visual(chosen)
	if node != null:
		if String(st.get("state", "")) == Contract.LIFE_STATE_DOZE and library != null:
			var def_act := String(library.default_action(chosen))
			if String(node.action) != def_act:
				node.play_action(def_act)
		_sync_actor_life_pose(node, chosen)
	_sync_actor_lighting()
	_redraw_all()
	return chosen


func _celebration_hop_y(ct: float) -> float:
	var dip_t := float(Contract.MOTION.hop_dip_sec)
	var arc_t := float(Contract.MOTION.hop_arc_sec)
	var settle_t := float(Contract.MOTION.hop_settle_sec)
	var peak := float(Contract.MOTION.hop_height_px)
	if ct < dip_t:
		return sin((ct / dip_t) * PI) * 2.0
	if ct < arc_t:
		var u := (ct - dip_t) / maxf(0.01, arc_t - dip_t)
		return -sin(u * PI) * peak
	if ct < settle_t:
		var s := (ct - arc_t) / maxf(0.01, settle_t - arc_t)
		return sin(s * PI) * 1.5
	return 0.0


func floor_info(index: int) -> Dictionary:
	if index >= 0 and index < floors.size():
		return floors[index]
	return {"title": _floor_title_for(0), "is_owned_floor": true, "entries": []}


func floor_plaque_text(index := -1) -> String:
	var idx := current_floor if index < 0 else index
	var info := floor_info(idx)
	var title := String(info.get("title", _floor_title_for(idx)))
	return title if bool(info.get("is_owned_floor", false)) else GameText.residence_ui("residence_hall_stage.floor_plaque_text") % title


func floor_of_visual(visual_id: String) -> int:
	for fi in range(floors.size()):
		for entry in floors[fi].entries:
			if String(entry.visual_id) == visual_id:
				return fi
	return -1


func focus_visual(visual_id: String, animate := true) -> void:
	selected_visual = visual_id
	var target := floor_of_visual(visual_id)
	if target >= 0 and target != current_floor:
		go_to_floor(target, animate, false)
	if not visual_id.is_empty():
		wake_visual(visual_id, false)
	_trigger_focus_pulse(visual_id, animate)
	_redraw_all()


func _trigger_focus_pulse(visual_id: String, animate: bool) -> void:
	var target_norm := _slot_norm_for_visual(visual_id)
	if target_norm.x <= 0.0:
		target_norm = Vector2(0.42, 0.72)
	if _focus_tween != null:
		_focus_tween.kill()
		_focus_tween = null
	if animate and motion_enabled and is_inside_tree():
		_seal_pulse = 0.0
		if not visual_id.is_empty():
			_select_bounce_vid = visual_id
			_select_bounce = 1.0
		_focus_tween = TweenSlots.restart_tween(self, &"focus_tween").set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_focus_tween.tween_property(self, "_focus_nx", target_norm.x, float(Contract.MOTION.focus_pan_sec))
		_focus_tween.parallel().tween_property(self, "_focus_ny", target_norm.y, float(Contract.MOTION.focus_pan_sec))
		_focus_tween.parallel().tween_property(self, "_seal_pulse", 1.0, float(Contract.MOTION.seal_pulse_sec))
		_focus_tween.parallel().tween_method(_on_focus_tween_step, 0.0, 1.0, float(Contract.MOTION.seal_pulse_sec))
	else:
		_focus_nx = target_norm.x
		_focus_ny = target_norm.y
		_seal_pulse = 1.0 if drawer_open else 0.0
		_layout_floor_actors()
		_redraw_all()


func _on_focus_tween_step(_step: float) -> void:
	_layout_floor_actors()
	_redraw_all()


func _entry_norm_height(entry: Dictionary) -> float:
	if library == null:
		return 0.0
	var vid := String(entry.get("visual_id", ""))
	if vid.is_empty():
		return 0.0
	var b: Rect2 = library.bounds(vid, library.default_action(vid))
	if not b.has_area():
		return 0.0
	return b.size.y / maxf(0.1, library.pixel_density(vid))


func _ordered_entry_indices(entries: Array, formation: Array[Dictionary]) -> Array[int]:
	var entry_count := entries.size()
	var ordered: Array[int] = []
	var back_count := 0
	for slot in formation:
		if bool(slot.is_back):
			back_count += 1
	if back_count <= 0 or entry_count <= back_count:
		for i in range(entry_count):
			ordered.append(i)
		return ordered
	# Natural group-photo ordering: place the tallest sprites in the back row and shorter sprites in front,
	# preserving original relative order within each row so heroes never obscure back-row companions or nameplates.
	var scored: Array[Dictionary] = []
	for i in range(entry_count):
		scored.append({"idx": i, "h": _entry_norm_height(entries[i])})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.h), float(b.h)):
			return float(a.h) > float(b.h)
		return int(a.idx) < int(b.idx))
	var back_set := {}
	for k in range(mini(back_count, scored.size())):
		back_set[int(scored[k].idx)] = true
	var back_indices: Array[int] = []
	var front_indices: Array[int] = []
	for i in range(entry_count):
		if back_set.has(i):
			back_indices.append(i)
		else:
			front_indices.append(i)
	ordered.append_array(back_indices)
	ordered.append_array(front_indices)
	return ordered


func _slot_norm_for_visual(visual_id: String) -> Vector2:
	if visual_id.is_empty() or current_floor < 0 or current_floor >= floors.size():
		return Vector2.ZERO
	var entries: Array = floors[current_floor].entries
	var formation := _slot_formation(entries.size())
	var ordered_indices := _ordered_entry_indices(entries, formation)
	for draw_idx in range(mini(entries.size(), formation.size())):
		var entry_idx: int = ordered_indices[draw_idx]
		if entry_idx >= 0 and entry_idx < entries.size() and String(entries[entry_idx].visual_id) == visual_id:
			var slot: Dictionary = formation[draw_idx]
			return Vector2(float(slot.nx), float(slot.ny))
	return Vector2.ZERO


func go_to_floor(target_index: int, animate := true, user_initiated := true) -> void:
	if floors.is_empty():
		return
	var clamped := clampi(target_index, 0, floors.size() - 1)
	if clamped == current_floor:
		return
	var going_up := clamped > current_floor
	last_floor_direction = 1 if going_up else -1
	last_floor_change_manual = user_initiated
	current_floor = clamped
	_last_mouse_pos = Vector2(-1.0, -1.0)
	hovered_visual = ""
	hovered_stairs = ""
	hovered_prop = ""
	hovered_plaque = false
	_actor_hover_t.clear()
	_reset_living_rhythm()
	_celebrations.clear()
	_particles.clear()
	_prop_wisps.clear()
	_hibachi_flare = 0.0
	_katana_gleam = 0.0
	_lantern_angle = [0.0, 0.0]
	_lantern_vel = [0.0, 0.0]
	_select_bounce = 0.0
	_select_bounce_vid = ""
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_sync_floor_actors()
	if animate and motion_enabled and is_inside_tree():
		if _slide_tween != null:
			_slide_tween.kill()
		# Climbing UP makes the new upper room slide down into view from above!
		_floor_slide = -1.0 if going_up else 1.0
		_layout_floor_actors()
		_slide_tween = TweenSlots.restart_tween(self, &"slide_tween").set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_slide_tween.tween_method(_set_floor_slide, _floor_slide, 0.0, float(Contract.MOTION.floor_slide_sec))
	else:
		_floor_slide = 0.0
		_layout_floor_actors()
	floor_changed.emit(current_floor, floors.size())
	_redraw_all()


func _set_floor_slide(val: float) -> void:
	_floor_slide = val
	_layout_floor_actors()
	_redraw_all()


func choose_reaction_actions(visual_id: String) -> Array[String]:
	var out: Array[String] = []
	if library == null:
		return out
	var frames: SpriteFrames = library.frames(visual_id)
	var default_act := String(library.default_action(visual_id))
	if frames != null:
		for cand in REACTION_PREFERRED:
			var cname := String(cand)
			if cname != default_act and frames.has_animation(cname) and not frames.get_animation_loop(cname) and not out.has(cname):
				out.append(cname)
	var entries: Array = library.entries.get(visual_id, {}).get("animations", [])
	for e in entries:
		var aname := String(e.name)
		if aname != default_act and aname not in REACTION_EXCLUDED and not out.has(aname):
			if frames == null or not frames.has_animation(aname) or not frames.get_animation_loop(aname):
				out.append(aname)
	return out


func choose_reaction_action(visual_id: String) -> String:
	var actions := choose_reaction_actions(visual_id)
	return actions[0] if not actions.is_empty() else ""


func play_reaction(visual_id: String, cycle := true) -> void:
	if not motion_enabled or library == null:
		return
	var node := _actor_for_visual(visual_id)
	if node == null:
		return
	var actions := choose_reaction_actions(visual_id)
	if actions.is_empty():
		return
	var idx := int(_reaction_cursor.get(visual_id, 0)) % actions.size() if cycle else 0
	if cycle and actions.size() > 1:
		_reaction_cursor[visual_id] = idx + 1
	node.set_visual(library, visual_id, CharacterPreview.VisualMode.ALL_ACTIONS)
	node.play_action(actions[idx])
	var slot_i := _actor_nodes.find(node)
	if slot_i >= 0:
		_sync_slot_frame_uv(slot_i)
	if is_instance_valid(_shadows_layer):
		_shadows_layer.queue_redraw()


func _on_slot_animation_finished(node: Control) -> void:
	if not is_instance_valid(node) or library == null or node.visual_id.is_empty():
		return
	var vid := String(node.visual_id)
	if _actor_life.has(vid) and String(_actor_life[vid].get("state", "")) == Contract.LIFE_STATE_DRILL:
		_actor_life[vid]["state"] = Contract.LIFE_STATE_IDLE
	var default_act := String(library.default_action(vid))
	if String(node.action) != default_act:
		node.play_action(default_act)
		_sync_actor_life_pose(node, vid)
		var slot_i := _actor_nodes.find(node)
		if slot_i >= 0:
			_sync_slot_frame_uv(slot_i)
		if is_instance_valid(_shadows_layer):
			_shadows_layer.queue_redraw()


func play_level_up_effect(visual_id: String, new_level: int, stat_summary := "") -> void:
	_trigger_celebration(visual_id, "level_up", GameText.residence_ui("residence_hall_stage.play_level_up_effect") % new_level, stat_summary)


func play_forge_effect(visual_id: String, new_gear: int, stat_summary := "") -> void:
	_trigger_celebration(visual_id, "forge", GameText.residence_ui("residence_hall_stage.play_forge_effect") % new_gear, stat_summary)


func play_recruit_effect(visual_id: String, hero_name := "") -> void:
	_trigger_celebration(visual_id, "level_up", GameText.residence_ui("residence_hall_stage.play_recruit_effect"), hero_name)


func _trigger_celebration(visual_id: String, kind: String, headline: String, subline: String) -> void:
	var target_floor := floor_of_visual(visual_id)
	if target_floor >= 0 and target_floor != current_floor:
		go_to_floor(target_floor, false, false)
	for i in range(_celebrations.size() - 1, -1, -1):
		if String(_celebrations[i].visual_id) == visual_id:
			_celebrations.remove_at(i)
	_celebrations.append({
		"visual_id": visual_id,
		"kind": kind,
		"headline": headline,
		"subline": subline,
		"time": 0.0,
		"duration": float(Contract.MOTION.celebration_sec),
	})
	play_reaction(visual_id)
	if motion_enabled and _actor_foot_points.has(visual_id):
		var foot: Vector2 = _actor_foot_points[visual_id]
		var count := 24 if kind == "level_up" else 18
		for i in range(count):
			var angle := _rng.randf_range(0.0, TAU)
			var speed_x := cos(angle) * _rng.randf_range(16.0, 56.0)
			var speed_y := -_rng.randf_range(44.0, 128.0)
			var col := GOLD_HI if i % 3 == 0 else (VERMILION_HI if (kind == "level_up" and i % 3 == 1) else Color("ff9e42"))
			if kind == "forge" and i % 3 == 2:
				col = Color("dbe8f0")
			_particles.append({
				"pos": foot + Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-12.0, 2.0)),
				"vel": Vector2(speed_x, speed_y),
				"life": 0.0,
				"max_life": _rng.randf_range(0.45, 0.88),
				"size": _rng.randf_range(2.5, 4.5),
				"color": col,
				"swirl": _rng.randf_range(-3.0, 3.0),
			})
	_redraw_all()


func has_active_celebration() -> bool:
	return not _celebrations.is_empty()


func _actor_for_visual(visual_id: String) -> Control:
	for node in _actor_nodes:
		if node.visible and node.visual_id == visual_id:
			return node
	return null


func _sync_floor_actors() -> void:
	_actor_entries.clear()
	if library == null or floors.is_empty():
		for node in _actor_nodes:
			node.visible = false
		return
	var entries: Array = floors[current_floor].entries
	var formation := _slot_formation(entries.size())
	var ordered_indices := _ordered_entry_indices(entries, formation)
	for draw_idx in range(SLOTS_PER_FLOOR):
		var node := _actor_nodes[draw_idx]
		if draw_idx < entries.size():
			var entry: Dictionary = entries[ordered_indices[draw_idx]]
			var vid := String(entry.visual_id)
			_actor_entries[vid] = entry
			if node.visual_id != vid:
				node.set_visual(library, vid, CharacterPreview.VisualMode.IDLE)
				node.play_action(String(library.default_action(vid)))
			node.set_motion_enabled(motion_enabled)
			var state := String(entry.get("state", ""))
			node.modulate = LOCKED_TINT if not state.is_empty() else Color.WHITE
			node.visible = true
		else:
			node.visible = false
	if not hovered_visual.is_empty() and not _actor_entries.has(hovered_visual):
		hovered_visual = ""


func _slot_formation(count: int) -> Array[Dictionary]:
	# Returns [{nx, ny, depth_scale, is_back}] for 1..6 characters in a compact, 3D-layered troupe formation:
	# - Up to 4 front-row heroes grouped cleanly across the center tatami mat;
	# - At most 2 back-row heroes stepped forward onto the mid-tatami (Contract.BACK_ROW_NY=0.680) between front-row gaps,
	#   dropping heads below shoji lattices, courtyard vista, Fuji round window, katana rack & staircase.
	var out: Array[Dictionary] = []
	var front_xs: Array[float] = []
	var back_xs: Array[float] = []
	var spread := _selection_t
	match clampi(count, 0, SLOTS_PER_FLOOR):
		1:
			front_xs = [lerpf(0.460, 0.500, spread)]
		2:
			front_xs = [lerpf(0.340, 0.340, spread), lerpf(0.580, 0.660, spread)]
		3:
			front_xs = [lerpf(0.265, 0.220, spread), lerpf(0.460, 0.500, spread), lerpf(0.655, 0.780, spread)]
		4:
			front_xs = [
				lerpf(0.210, 0.145, spread),
				lerpf(0.376, 0.382, spread),
				lerpf(0.542, 0.618, spread),
				lerpf(0.708, 0.855, spread),
			]
		5:
			front_xs = [lerpf(0.265, 0.220, spread), lerpf(0.460, 0.500, spread), lerpf(0.655, 0.780, spread)]
			back_xs = [lerpf(0.355, 0.340, spread), lerpf(0.565, 0.660, spread)]
		6:
			front_xs = [
				lerpf(0.210, 0.145, spread),
				lerpf(0.376, 0.382, spread),
				lerpf(0.542, 0.618, spread),
				lerpf(0.708, 0.855, spread),
			]
			back_xs = [lerpf(0.306, 0.275, spread), lerpf(0.614, 0.725, spread)]
	# Order back row FIRST so front-row actors naturally Z-sort in front of back-row actors!
	# Two-row troupe depth (Contract.BACK_ROW_NY / FRONT_ROW_NY) keeps front-row nameplates cleanly above 1F strolling visiting neighbors.
	var front_ny := Contract.FRONT_ROW_NY if not back_xs.is_empty() else Contract.SINGLE_ROW_NY
	for bx in back_xs:
		out.append({"nx": bx, "ny": Contract.BACK_ROW_NY, "depth_scale": 0.86, "is_back": true})
	for fx in front_xs:
		out.append({"nx": fx, "ny": front_ny, "depth_scale": 1.02, "is_back": false})
	return out


func _active_hall_width() -> float:
	return maxf(320.0, size.x - drawer_width)


func _room_camera_rect() -> Rect2:
	# Preserve 1.6:1 square pixel aspect ratio (560x350) with gentle studio focus zoom & pan when selected!
	var zoom := 1.0 + 0.045 * _selection_t
	var room_h := maxf(350.0, size.y * zoom)
	var room_w := maxf(size.x * zoom, room_h * (560.0 / 350.0))
	var hall_w := _active_hall_width()
	var max_pan_x := maxf(0.0, room_w - hall_w)
	var max_pan_y := maxf(0.0, room_h - size.y)
	# Base left shift for drawer + gentle focus toward selected character's horizontal zone
	var target_pan_x := -(drawer_width * 0.26 + (_focus_nx - 0.42) * 110.0 * _selection_t)
	var pan_x := clampf(target_pan_x, -max_pan_x, 0.0)
	var focus_pan_y := clampf(-((_focus_ny - 0.72) * 28.0 * _selection_t + max_pan_y * 0.5 * _selection_t), -max_pan_y, 0.0)
	var pan_y := focus_pan_y + _floor_slide * size.y * 0.45
	return Rect2(roundf(pan_x), roundf(pan_y), roundf(room_w), roundf(room_h))


func _sync_backdrop_texture() -> void:
	if not is_instance_valid(_backdrop):
		return
	var tier := _tier()
	var db := day_bucket(daylight, 0.52, 0.42)
	var has_up := current_floor < floors.size() - 1
	var room_tex: ImageTexture = InteriorArt.get_room_texture(current_floor, tier, db, season, has_up, moon_phase)
	if _backdrop.texture != room_tex:
		_backdrop.texture = room_tex


func _layout_floor_actors() -> void:
	_actor_hit_rects.clear()
	_actor_foot_points.clear()
	_actor_col_pitch.clear()
	_actor_is_back.clear()
	_actor_hop_y.clear()
	if size.x < 40.0 or size.y < 40.0 or floors.is_empty():
		return
	var hall_w := _active_hall_width()
	var h := size.y
	var slide_y := _floor_slide * h * 0.45
	var room_r := _room_camera_rect()

	if is_instance_valid(_backdrop):
		_sync_backdrop_texture()
		_backdrop.position = room_r.position
		_backdrop.size = room_r.size
		_sync_backdrop_uniforms(room_r)

	# Compute staircase clickable rects aligned cleanly to the 560x350 pixel interior!
	var visible_hall := Rect2(0.0, 0.0, hall_w, h)
	var sx0 := room_r.position.x + room_r.size.x * (442.0 / 560.0)
	var sx1 := room_r.position.x + room_r.size.x * (552.0 / 560.0)
	var sy0 := room_r.position.y + room_r.size.y * (46.0 / 350.0)
	var sy1 := room_r.position.y + room_r.size.y * (320.0 / 350.0)
	var can_up := current_floor < floors.size() - 1 and drawer_width < 200.0
	var raw_up := Rect2(sx0, sy0, sx1 - sx0, sy1 - sy0).intersection(visible_hall)
	_stair_up_rect = raw_up if (can_up and raw_up.size.x >= 40.0 and raw_up.size.y >= 60.0) else Rect2()

	var dx0 := room_r.position.x + room_r.size.x * (2.0 / 560.0)
	var dx1 := room_r.position.x + room_r.size.x * (52.0 / 560.0)
	var dy0 := room_r.position.y + room_r.size.y * (70.0 / 350.0)
	var dy1 := room_r.position.y + room_r.size.y * (194.0 / 350.0)
	var can_down := current_floor > 0
	var raw_down := Rect2(dx0, dy0, dx1 - dx0, dy1 - dy0).intersection(visible_hall)
	_stair_down_rect = raw_down if (can_down and raw_down.size.x >= 20.0 and raw_down.size.y >= 48.0) else Rect2()

	var entries: Array = floors[current_floor].entries
	var formation := _slot_formation(entries.size())
	var cell_w := clampf(hall_w * 0.165, 106.0, 168.0)
	var cell_h := clampf(h * 0.31, 138.0, 204.0)

	# Place back row first in child order for proper painter's algorithm overlap!
	var ordered_indices := _ordered_entry_indices(entries, formation)
	var back_count := 0
	for slot in formation:
		if bool(slot.is_back):
			back_count += 1
	if is_instance_valid(_actors_host) and is_instance_valid(_back_plates_layer):
		_actors_host.move_child(_back_plates_layer, clampi(back_count, 0, _actors_host.get_child_count() - 1))
	var front_count := entries.size() - back_count
	var two_rows := back_count > 0 and front_count > 0
	var max_row_hit_h := maxf(28.0, h * 0.136 - 8.0)

	for draw_idx in range(SLOTS_PER_FLOOR):
		var node := _actor_nodes[draw_idx]
		if draw_idx >= entries.size():
			node.visible = false
			continue
		var entry_idx := ordered_indices[draw_idx]
		var entry: Dictionary = entries[entry_idx]
		var vid := String(entry.visual_id)
		var slot: Dictionary = formation[draw_idx]
		if node.visual_id != vid:
			node.set_visual(library, vid, CharacterPreview.VisualMode.IDLE)
			node.play_action(String(library.default_action(vid)))
		var state := String(entry.get("state", ""))
		var is_back := bool(slot.is_back)
		node.modulate = LOCKED_TINT if not state.is_empty() else Color.WHITE
		node.visible = true

		var depth_s := float(slot.depth_scale)
		var box_w := cell_w * depth_s
		var box_h := cell_h * depth_s
		var foot_x := hall_w * float(slot.nx)
		var foot_y := h * float(slot.ny) + slide_y

		# Elastic anticipation + buoyant arc + cushioned landing settle during level-up / forge celebration
		var hop_y := 0.0
		for c in _celebrations:
			if String(c.visual_id) == vid and motion_enabled:
				hop_y = _celebration_hop_y(float(c.time))
		if motion_enabled and _actor_life.has(vid):
			var wt := float(_actor_life[vid].get("wake_t", 0.0))
			if wt > 0.0:
				var wake_dur := maxf(0.05, float(Contract.MOTION.life_wake_sec))
				var wu := clampf(1.0 - wt / wake_dur, 0.0, 1.0)
				hop_y += -sin(wu * PI) * float(Contract.MOTION.life_wake_bounce_px)

		# Strict uniform category-wide ruler: preserve true relative sprite proportions across all heroes.
		node.zoom_ratio = UNIFORM_HERO_ZOOM
		node.position = Vector2(roundf(foot_x - box_w * 0.5), roundf(foot_y - box_h * node.ground_ratio + hop_y))
		node.size = Vector2(roundf(box_w), roundf(box_h))
		node.max_display_size = Vector2(roundf(box_w * 0.92), roundf(box_h * 0.88))
		node.arrange()
		_sync_actor_life_pose(node, vid)

		var min_dx := hall_w * 0.24
		for other_idx in range(mini(entries.size(), formation.size())):
			if other_idx == draw_idx:
				continue
			var other_slot: Dictionary = formation[other_idx]
			if bool(other_slot.is_back) == is_back:
				min_dx = minf(min_dx, absf(foot_x - hall_w * float(other_slot.nx)))

		var hit_w := minf(clampf(box_w * 0.60, 44.0, 96.0), maxf(32.0, min_dx - 4.0))
		var hit_h := clampf(box_h * 0.72, 28.0, 130.0)
		if two_rows:
			hit_h = minf(hit_h, max_row_hit_h)
		var hit_rect := Rect2(foot_x - hit_w * 0.5, foot_y - hit_h + 6.0, hit_w, hit_h)
		if _stair_up_rect.has_area():
			var max_end_x := _stair_up_rect.position.x - 4.0
			if hit_rect.end.x > max_end_x:
				if foot_x < max_end_x - 12.0:
					var clamped_w := minf(hit_w, (max_end_x - foot_x) * 2.0)
					hit_rect = Rect2(foot_x - clamped_w * 0.5, hit_rect.position.y, clamped_w, hit_h)
				else:
					hit_rect.size.x = maxf(24.0, max_end_x - hit_rect.position.x)
		if _stair_down_rect.has_area() and hit_rect.intersects(_stair_down_rect):
			var min_x := _stair_down_rect.end.x + 4.0
			if foot_x > min_x + 12.0:
				var clamped_w := minf(hit_rect.size.x, (foot_x - min_x) * 2.0)
				hit_rect = Rect2(foot_x - clamped_w * 0.5, hit_rect.position.y, clamped_w, hit_rect.size.y)
			elif hit_rect.end.y > _stair_down_rect.end.y + 8.0:
				var cut_top := _stair_down_rect.end.y + 4.0
				hit_rect.size.y = maxf(24.0, hit_rect.end.y - cut_top)
				hit_rect.position.y = cut_top
		_actor_hit_rects[vid] = hit_rect
		_actor_foot_points[vid] = Vector2(foot_x, foot_y)
		_actor_col_pitch[vid] = min_dx
		_actor_is_back[vid] = is_back
		_actor_hop_y[vid] = hop_y
	if _last_mouse_pos.x >= 0.0 and _last_mouse_pos.y >= 0.0 and _last_mouse_pos.x < hall_w:
		hovered_visual = _hit_test_actor(_last_mouse_pos)
		hovered_stairs = _hit_test_stairs(_last_mouse_pos) if hovered_visual.is_empty() else ""
		hovered_plaque = floors.size() > 1 and hovered_visual.is_empty() and hovered_stairs.is_empty() and HallCanvas.wall_plaque_rect(self).has_point(_last_mouse_pos)
		hovered_prop = _hit_test_prop(_last_mouse_pos) if (hovered_visual.is_empty() and hovered_stairs.is_empty() and not hovered_plaque) else ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (not hovered_visual.is_empty() or not hovered_stairs.is_empty() or hovered_plaque or not hovered_prop.is_empty()) else Control.CURSOR_ARROW
	elif _last_mouse_pos.x >= hall_w:
		hovered_visual = ""
		hovered_stairs = ""
		hovered_plaque = false
		hovered_prop = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	if is_instance_valid(_actors_host):
		_actors_host.modulate.a = clampf(1.0 - absf(_floor_slide) * 0.42, 0.58, 1.0)
	if is_instance_valid(_shadows_layer):
		_shadows_layer.modulate.a = clampf(1.0 - absf(_floor_slide) * 0.65, 0.35, 1.0)
	_sync_actor_lighting()


func _sync_backdrop_uniforms(room_r := Rect2()) -> void:
	if _backdrop_material == null:
		return
	if room_r.size.x <= 0.0:
		room_r = _room_camera_rect()
	_backdrop_material.set_shader_parameter("floor_idx", float(clampi(current_floor, 0, 2)))
	_backdrop_material.set_shader_parameter("tier", float(_tier()))
	_backdrop_material.set_shader_parameter("has_up_stairs", 1.0 if current_floor < floors.size() - 1 else 0.0)
	_backdrop_material.set_shader_parameter("selection_strength", _selection_t)
	_backdrop_material.set_shader_parameter("hibachi_flare", _hibachi_flare)
	var focus_uv := Vector2(0.5, 0.70)
	if not selected_visual.is_empty() and _actor_foot_points.has(selected_visual) and room_r.size.x > 1.0 and room_r.size.y > 1.0:
		var fp: Vector2 = _actor_foot_points[selected_visual] - Vector2(0.0, 42.0)
		focus_uv = ((fp - room_r.position) / room_r.size).clamp(Vector2(0.05, 0.15), Vector2(0.95, 0.92))
	_backdrop_material.set_shader_parameter("focus_uv", focus_uv)


func _redraw_all() -> void:
	queue_redraw()
	if is_instance_valid(_markers_layer):
		_markers_layer.queue_redraw()
	if is_instance_valid(_shadows_layer):
		_shadows_layer.queue_redraw()
	if is_instance_valid(_back_plates_layer):
		_back_plates_layer.queue_redraw()
	if is_instance_valid(_vfx_overlay):
		_vfx_overlay.queue_redraw()


func _is_stage_active() -> bool:
	if not is_visible_in_tree():
		return false
	var win := get_window()
	return win == null or win.visible


func _process(delta: float) -> void:
	if not _is_stage_active():
		return
	var dt := minf(delta, 0.05)
	elapsed += dt
	if _select_bounce > 0.0:
		_select_bounce = maxf(0.0, _select_bounce - dt * float(Contract.MOTION.select_bounce_rate))
	# Smooth per-hero hover lantern glow & cushion spring
	var spring_step := dt * float(Contract.MOTION.hover_spring_rate)
	var hover_changed := false
	for vid in _actor_foot_points:
		var vid_s := String(vid)
		var target_h := 1.0 if vid_s == hovered_visual else 0.0
		var cur_h := float(_actor_hover_t.get(vid_s, 0.0))
		var next_h := target_h if not motion_enabled else move_toward(cur_h, target_h, spring_step)
		if not is_equal_approx(cur_h, next_h):
			_actor_hover_t[vid_s] = next_h
			hover_changed = true
	var need_layout := false
	for hy in _actor_hop_y.values():
		if not is_zero_approx(float(hy)):
			need_layout = true
			break

	var alive_celeb: Array[Dictionary] = []
	for c in _celebrations:
		c.time = float(c.time) + dt
		if float(c.time) < float(c.duration):
			alive_celeb.append(c)
			if float(c.time) < float(Contract.MOTION.hop_settle_sec) + 0.04:
				need_layout = true
	_celebrations = alive_celeb

	var alive_p: Array[Dictionary] = []
	for p in _particles:
		p.life = float(p.life) + dt
		if float(p.life) < float(p.max_life):
			var vel := Vector2(p.vel)
			vel.x += sin(elapsed * 9.0 + float(p.swirl)) * 22.0 * dt
			vel.y *= (1.0 - 0.8 * dt)
			p.vel = vel
			p.pos = Vector2(p.pos) + vel * dt
			alive_p.append(p)
	_particles = alive_p

	# Damped lantern pendulum & interactive prop decay
	if motion_enabled:
		for li in range(2):
			var acc := -28.0 * _lantern_angle[li] - 3.2 * _lantern_vel[li]
			_lantern_vel[li] += acc * dt
			_lantern_angle[li] += _lantern_vel[li] * dt
	_hibachi_flare = maxf(0.0, _hibachi_flare - dt * 1.35)
	_katana_gleam = maxf(0.0, _katana_gleam - dt * 2.1)
	var alive_w: Array[Dictionary] = []
	for w in _prop_wisps:
		w.life = float(w.life) + dt
		if float(w.life) < float(w.max_life):
			w.pos = Vector2(w.pos) + Vector2(sin(elapsed * 4.5 + float(w.phase)) * 10.0, float(w.vy)) * dt
			alive_w.append(w)
	_prop_wisps = alive_w

	# Circadian & weather in-place living rhythm (pure visual, zero auto audio)
	var life_changed := false
	if motion_enabled and absf(_floor_slide) <= 0.05:
		for vid_k in _actor_life.keys():
			var vid_s := String(vid_k)
			var st: Dictionary = _actor_life[vid_k]
			var tl := float(st.get("turn_left", 0.0))
			if tl > 0.0:
				tl = maxf(0.0, tl - dt)
				st["turn_left"] = tl
				if tl <= 0.0:
					st["flip"] = false
					if String(st.get("state", "")) in [Contract.LIFE_STATE_TEA, Contract.LIFE_STATE_GAZE]:
						st["state"] = Contract.LIFE_STATE_IDLE
					var node_t := _actor_for_visual(vid_s)
					if node_t != null:
						_sync_actor_life_pose(node_t, vid_s)
					life_changed = true
			var wt := float(st.get("wake_t", 0.0))
			if wt > 0.0:
				st["wake_t"] = maxf(0.0, wt - dt)
				need_layout = true
			if String(st.get("state", "")) == Contract.LIFE_STATE_DOZE and not (drawer_open and vid_s == selected_visual):
				var zcd := float(st.get("zzz_cd", 6.0)) - dt
				if zcd <= 0.0:
					st["zzz_cd"] = _rng.randf_range(6.5, 10.5)
					if not _has_celebration_for(vid_s):
						_spawn_life_emote(vid_s, Contract.EMOTE_ZZZ, 3.8)
				else:
					st["zzz_cd"] = zcd
			_actor_life[vid_k] = st
		_life_next_tick -= dt
		if _life_next_tick <= 0.0:
			_life_next_tick = _rng.randf_range(float(Contract.MOTION.life_tick_min_sec), float(Contract.MOTION.life_tick_max_sec))
			trigger_life_beat()
	var alive_e: Array[Dictionary] = []
	for em in _life_emotes:
		em.life = float(em.life) + dt
		if float(em.life) < float(em.max_life):
			alive_e.append(em)
	_life_emotes = alive_e

	if need_layout:
		_layout_floor_actors()
	elif hover_changed or life_changed:
		_sync_actor_lighting()
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter("hibachi_flare", _hibachi_flare)
	_redraw_all()


func ordered_floor_visuals() -> Array[String]:
	var out: Array[String] = []
	if current_floor < 0 or current_floor >= floors.size():
		return out
	var entries: Array = floors[current_floor].entries
	var items: Array[Dictionary] = []
	for i in range(entries.size()):
		var vid := String(entries[i].get("visual_id", ""))
		if vid.is_empty():
			continue
		var fp: Vector2 = _actor_foot_points.get(vid, Vector2(float(i), 0.0))
		items.append({"vid": vid, "x": fp.x, "y": fp.y})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a.x) - float(b.x)) > 16.0:
			return float(a.x) < float(b.x)
		return float(a.y) < float(b.y))
	for item in items:
		out.append(String(item.vid))
	return out


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		_last_mouse_pos = pos
		var prev_hover := hovered_visual
		var prev_stair := hovered_stairs
		var prev_plaque := hovered_plaque
		var prev_prop := hovered_prop
		hovered_visual = _hit_test_actor(pos)
		hovered_stairs = _hit_test_stairs(pos) if hovered_visual.is_empty() else ""
		hovered_plaque = floors.size() > 1 and pos.x < _active_hall_width() and hovered_visual.is_empty() and hovered_stairs.is_empty() and HallCanvas.wall_plaque_rect(self).has_point(pos)
		hovered_prop = _hit_test_prop(pos) if (hovered_visual.is_empty() and hovered_stairs.is_empty() and not hovered_plaque) else ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (not hovered_visual.is_empty() or not hovered_stairs.is_empty() or hovered_plaque or not hovered_prop.is_empty()) else Control.CURSOR_ARROW
		if hovered_visual != prev_hover or hovered_stairs != prev_stair or hovered_plaque != prev_plaque or hovered_prop != prev_prop:
			var entered_target := (
				(hovered_visual != prev_hover and not hovered_visual.is_empty())
				or (hovered_stairs != prev_stair and not hovered_stairs.is_empty())
				or (hovered_plaque and not prev_plaque)
				or (hovered_prop != prev_prop and not hovered_prop.is_empty())
			)
			if entered_target and absf(_floor_slide) <= 0.05:
				feedback_audio_requested.emit("hall_hover")
			if hovered_visual != prev_hover:
				_sync_actor_depth_tints()
			_redraw_all()
	elif event is InputEventMouseButton and event.pressed:
		var pos: Vector2 = event.position
		_last_mouse_pos = pos
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _wheel_ready():
				var next := current_floor + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				if next >= 0 and next < floors.size():
					go_to_floor(next, true)
					# Loading a floor can take longer than the debounce window.
					_last_wheel_ms = Time.get_ticks_msec()
				elif floors.size() > 1:
					feedback_audio_requested.emit("locked_thud")
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if floors.size() > 1 and pos.x < _active_hall_width() and HallCanvas.wall_plaque_rect(self).has_point(pos):
				go_to_floor(posmod(current_floor - 1, floors.size()), true)
			else:
				empty_clicked.emit()
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			var click_pos: Vector2 = event.position
			var hit := _hit_test_actor(click_pos)
			if not hit.is_empty():
				wake_visual(hit, true)
				if motion_enabled:
					_select_bounce_vid = hit
					_select_bounce = 1.0
				play_reaction(hit)
				character_clicked.emit(hit)
				accept_event()
				return
			if _stair_up_rect.has_area() and _stair_up_rect.has_point(click_pos):
				go_to_floor(current_floor + 1, true)
				accept_event()
				return
			if _stair_down_rect.has_area() and _stair_down_rect.has_point(click_pos):
				go_to_floor(current_floor - 1, true)
				accept_event()
				return
			if floors.size() > 1 and click_pos.x < _active_hall_width() and HallCanvas.wall_plaque_rect(self).has_point(click_pos):
				go_to_floor(posmod(current_floor + 1, floors.size()), true)
				accept_event()
				return
			var prop_hit := _hit_test_prop(click_pos)
			if not prop_hit.is_empty():
				_trigger_prop_interaction(prop_hit)
				accept_event()
				return
			empty_clicked.emit()


func _wheel_ready() -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_wheel_ms < int(Contract.MOTION.wheel_debounce_ms):
		return false
	_last_wheel_ms = now
	return true


func _prop_rect_screen(room_r: Rect2, px: float, py: float, pw: float, ph: float) -> Rect2:
	var sx := room_r.size.x / 560.0
	var sy := room_r.size.y / 350.0
	return Rect2(room_r.position.x + px * sx, room_r.position.y + py * sy, pw * sx, ph * sy)


func _hit_test_prop(pos: Vector2) -> String:
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= _active_hall_width():
		return ""
	var room_r := _room_camera_rect()
	var lantern_xs: Array = [112.0, 408.0] if current_floor == 0 else ([184.0, 338.0] if current_floor == 1 else [156.0, 358.0])
	for i in range(lantern_xs.size()):
		var lr := _prop_rect_screen(room_r, float(lantern_xs[i]) - 14.0, 44.0, 28.0, 40.0)
		if lr.has_point(pos):
			return "lantern_%d" % i
	if current_floor == 0:
		if _prop_rect_screen(room_r, 392.0, 134.0, 44.0, 48.0).has_point(pos):
			return "hibachi"
		if _prop_rect_screen(room_r, 50.0, 132.0, 70.0, 48.0).has_point(pos):
			return "katana"
	elif current_floor == 1:
		if _prop_rect_screen(room_r, 70.0, 142.0, 20.0, 32.0).has_point(pos):
			return "censer"
	return ""


func _trigger_prop_interaction(prop_id: String) -> void:
	var room_r := _room_camera_rect()
	var sx := room_r.size.x / 560.0
	var sy := room_r.size.y / 350.0
	if prop_id == "lantern_0":
		_lantern_vel[0] += 6.2
		prop_interacted.emit("lantern_sway")
	elif prop_id == "lantern_1":
		_lantern_vel[1] -= 6.2
		prop_interacted.emit("lantern_sway")
	elif prop_id == "hibachi":
		_hibachi_flare = 1.0
		var origin := Vector2(room_r.position.x + 414.0 * sx, room_r.position.y + 140.0 * sy)
		for i in range(7):
			_prop_wisps.append({
				"pos": origin + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-4.0, 4.0)),
				"vy": _rng.randf_range(-34.0, -22.0),
				"life": 0.0,
				"max_life": _rng.randf_range(0.85, 1.35),
				"phase": _rng.randf_range(0.0, TAU),
				"color": Color(0.98, 0.96, 0.91, 0.55),
				"size": _rng.randf_range(3.0, 5.0),
			})
		prop_interacted.emit("hearth_crackle")
	elif prop_id == "katana":
		_katana_gleam = 1.0
		prop_interacted.emit("blade_ring")
	elif prop_id == "censer":
		var origin := Vector2(room_r.position.x + 80.0 * sx, room_r.position.y + 144.0 * sy)
		for i in range(6):
			_prop_wisps.append({
				"pos": origin + Vector2(_rng.randf_range(-5.0, 5.0), 0.0),
				"vy": _rng.randf_range(-28.0, -18.0),
				"life": 0.0,
				"max_life": _rng.randf_range(1.0, 1.55),
				"phase": _rng.randf_range(0.0, TAU),
				"color": Color(0.86, 0.92, 0.96, 0.52),
				"size": 3.0,
			})
		prop_interacted.emit(Contract.SOUND_INCENSE_CHIME)
	_redraw_all()


func _hit_test_stairs(pos: Vector2) -> String:
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= _active_hall_width():
		return ""
	if _stair_up_rect.has_area() and _stair_up_rect.has_point(pos):
		return "up"
	if _stair_down_rect.has_area() and _stair_down_rect.has_point(pos):
		return "down"
	return ""


func _on_slot_frame_changed(slot_idx: int) -> void:
	if not _is_stage_active():
		return
	_sync_slot_frame_uv(slot_idx)
	if is_instance_valid(_shadows_layer):
		_shadows_layer.queue_redraw()


func _sync_slot_frame_uv(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _actor_nodes.size() or slot_idx >= _actor_materials.size():
		return
	var node := _actor_nodes[slot_idx]
	var mat := _actor_materials[slot_idx]
	if mat == null or not node.visible or node.actor.sprite_frames == null:
		return
	var sf: SpriteFrames = node.actor.sprite_frames
	var anim: StringName = node.actor.animation
	if not sf.has_animation(anim) or sf.get_frame_count(anim) <= 0:
		return
	var fi := clampi(int(node.actor.frame), 0, sf.get_frame_count(anim) - 1)
	var tex: Texture2D = sf.get_frame_texture(anim, fi)
	if tex == null:
		return
	var vb: Rect2 = node.visible_bounds
	if not vb.has_area():
		vb = Rect2(Vector2.ZERO, tex.get_size())
	if tex is AtlasTexture and tex.atlas != null:
		var atex: AtlasTexture = tex
		var atlas_sz: Vector2 = atex.atlas.get_size().max(Vector2.ONE)
		var reg: Rect2 = atex.region
		mat.set_shader_parameter("uv_bounds", Vector4(
			(reg.position.x + vb.position.x) / atlas_sz.x,
			(reg.position.y + vb.position.y) / atlas_sz.y,
			maxf(1.0, vb.size.x) / atlas_sz.x,
			maxf(1.0, vb.size.y) / atlas_sz.y
		))
		mat.set_shader_parameter("frame_uv_clamp", Vector4(
			(reg.position.x + 0.5) / atlas_sz.x,
			(reg.position.y + 0.5) / atlas_sz.y,
			(reg.end.x - 0.5) / atlas_sz.x,
			(reg.end.y - 0.5) / atlas_sz.y
		))
	else:
		var tex_sz: Vector2 = tex.get_size().max(Vector2.ONE)
		mat.set_shader_parameter("uv_bounds", Vector4(
			vb.position.x / tex_sz.x,
			vb.position.y / tex_sz.y,
			maxf(1.0, vb.size.x) / tex_sz.x,
			maxf(1.0, vb.size.y) / tex_sz.y
		))
		mat.set_shader_parameter("frame_uv_clamp", Vector4(0.0, 0.0, 1.0, 1.0))


func _sync_actor_lighting() -> void:
	var light := HallCanvas._floor_light_slant(self)
	var slant := float(light.slant)
	var hall_w := _active_hall_width()
	for i in range(mini(_actor_nodes.size(), _actor_materials.size())):
		var node := _actor_nodes[i]
		var mat := _actor_materials[i]
		if mat == null or not node.visible:
			continue
		var vid := String(node.visual_id)
		var entry: Dictionary = _actor_entries.get(vid, {})
		var state := String(entry.get("state", ""))
		var is_back := bool(_actor_is_back.get(vid, false))
		var is_hov := vid == hovered_visual
		var is_sel := vid == selected_visual and drawer_open
		if not state.is_empty():
			node.modulate = LOCKED_TINT
		else:
			node.modulate = Color.WHITE
		var fp: Vector2 = _actor_foot_points.get(vid, Vector2(hall_w * 0.5, size.y * 0.8))
		var nx := fp.x / maxf(1.0, hall_w)
		# Unified indoor light arriving from rear-upper doorway/window + sun azimuth slant
		var flip_sign := -1.0 if (node.actor.flip_h or node.actor.scale.x < 0.0) else 1.0
		var skew_x := HallCanvas._actor_shadow_skew(self, nx, slant)
		var ldir := Vector2(-skew_x * flip_sign, -0.78).normalized()
		# Sunbeam exposure peaks near the center doorway / 2F round Fuji window
		var sun_dist := absf(nx - 0.46)
		var sun_exp := clampf(1.18 - sun_dist * 1.15, 0.62, 1.25)
		# Nearest hanging Chochin lantern / 1F right-wall Hibachi hearth provides warm side fill light
		var lan_l_x := 0.200 if current_floor == 0 else (0.328 if current_floor == 1 else 0.279)
		var lan_r_x := 0.729 if current_floor == 0 else (0.604 if current_floor == 1 else 0.639)
		var near_src_x := lan_l_x if absf(nx - lan_l_x) <= absf(nx - lan_r_x) else lan_r_x
		var fill_dx := clampf((near_src_x - nx) * 2.8, -0.92, 0.92)
		if absf(fill_dx) < 0.25:
			fill_dx = 0.55 if skew_x > 0.0 else -0.55
		var fdir := Vector2(fill_dx * flip_sign, -0.62).normalized()
		var fill_str := 0.78 if (current_floor == 0 and nx > 0.56) else 0.58
		var hov_t := (1.0 if is_hov else 0.0) if not motion_enabled else float(_actor_hover_t.get(vid, 1.0 if is_hov else 0.0))
		mat.set_shader_parameter("light_dir", ldir)
		mat.set_shader_parameter("fill_dir", fdir)
		mat.set_shader_parameter("sun_exposure", sun_exp)
		mat.set_shader_parameter("fill_strength", fill_str)
		mat.set_shader_parameter("rim_strength", 0.50 if is_back else 0.42)
		mat.set_shader_parameter("depth_dim", 0.0 if is_sel else ((1.0 - hov_t) if is_back else 0.0))
		mat.set_shader_parameter("hover_lift", maxf(0.72 if is_sel else 0.0, 0.52 * hov_t))
		_sync_slot_frame_uv(i)


func _sync_actor_depth_tints() -> void:
	_sync_actor_lighting()


func _on_mouse_exited() -> void:
	_last_mouse_pos = Vector2(-1.0, -1.0)
	if not hovered_visual.is_empty() or not hovered_stairs.is_empty() or hovered_plaque or not hovered_prop.is_empty():
		hovered_visual = ""
		hovered_stairs = ""
		hovered_plaque = false
		hovered_prop = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		_sync_actor_depth_tints()
		_redraw_all()


func _hit_test_actor(pos: Vector2) -> String:
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= _active_hall_width():
		return ""
	# Check front-row actors first (reverse order of _actor_nodes so foreground wins)
	for i in range(SLOTS_PER_FLOOR - 1, -1, -1):
		var node := _actor_nodes[i]
		if not node.visible:
			continue
		var vid := String(node.visual_id)
		if _actor_hit_rects.has(vid) and _actor_hit_rects[vid].has_point(pos):
			return vid
	# Also allow clicking/hovering the hero's wooden nameplate beneath their zabuton without altering disjoint body hitboxes
	var plates := compute_nameplate_layouts()
	for i in range(plates.size() - 1, -1, -1):
		if Rect2(plates[i].rect).has_point(pos):
			return String(plates[i].vid)
	return ""


func _tier() -> int:
	if camp_level >= 30:
		return 4
	if camp_level >= 21:
		return 3
	if camp_level >= 12:
		return 2
	if camp_level >= 6:
		return 1
	return 0


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var night := clampf(daylight.x, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color("2e2016").lerp(Color("17110d"), night * 0.6))


func _draw_floor_markers() -> void:
	HallCanvas._draw_floor_markers(self)


func _draw_actor_cast_shadows() -> void:
	HallCanvas._draw_actor_cast_shadows(self)


func _draw_back_row_nameplates() -> void:
	HallCanvas._draw_back_row_nameplates(self)


func _draw_foreground_overlay() -> void:
	HallCanvas._draw_foreground_overlay(self)


func compute_nameplate_layouts() -> Array[Dictionary]:
	return HallCanvas.compute_nameplate_layouts(self)


func actor_nameplate_rects() -> Dictionary:
	return HallCanvas.actor_nameplate_rects(self)


func _fit_nameplate(font: Font, hero_name: String, is_owned: bool, level: int, max_pill_w: float) -> Dictionary:
	return HallCanvas._fit_nameplate(self, font, hero_name, is_owned, level, max_pill_w)


func wall_plaque_rect() -> Rect2:
	return HallCanvas.wall_plaque_rect(self)
