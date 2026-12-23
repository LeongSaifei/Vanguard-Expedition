extends RefCounted
## Renders and animates units, health bars, shadows and defeat poses.


const Specs = preload("res://scripts/views/expedition/battle/expedition_battle_specs.gd")
const MovingSprite = preload("res://scripts/views/expedition/battle/expedition_moving_sprite.gd")
const ProjectileArt = preload("res://scripts/battle_art/projectile_art.gd")
const RED_TINT := Color(1.0, 0.97, 0.91)
const BLUE_TINT := Color(0.91, 0.96, 1.0)
const BAR_ALLY = Specs.BAR_ALLY
const BAR_ENEMY = Specs.BAR_ENEMY
const BAR_MID = Specs.BAR_MID
const BAR_LOW = Specs.BAR_LOW
const BAR_BACK = Specs.BAR_BACK
const ActorShader = preload("res://assets/battle/shaders/actor.gdshader")
const ATTACK_CANDIDATES = Specs.ATTACK_CANDIDATES
const FLASH_LIFE = Specs.FLASH_LIFE
const FIGURE_CELLS = Specs.FIGURE_CELLS
const AUTHORED_BODY_RULER = Specs.AUTHORED_BODY_RULER
const VISUAL_CELLS_DEFAULT = Specs.VISUAL_CELLS_DEFAULT
const BOSS_FRAME = Specs.BOSS_FRAME
const ATTACK_MIN_HOLD = Specs.ATTACK_MIN_HOLD


static func _set_actor_light(host: Control, ambient: Vector3, frost: float, key: Vector3, elevation: float) -> void:
	host._scene_ambient = ambient
	host._frost_edge = frost
	host._actor_key = key
	host._light_elevation = elevation
	for sprite: AnimatedSprite2D in host._sprites.values():
		_light_actor_material(host, sprite.material)


static func _light_actor_material(host: Control, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("scene_ambient", host._scene_ambient)
	mat.set_shader_parameter("frost_edge", host._frost_edge)
	mat.set_shader_parameter("actor_key", host._actor_key)


static func _apply_tint(host: Control) -> void:
	var cell: Vector2 = host._cell_size()
	var origin: Vector2 = host._board_rect().position
	for id in host._sprites:
		var sprite: AnimatedSprite2D=host._sprites[id]
		var tint: Color=host._tints.get(id,Color.WHITE)
		var fade_val := clampf(float(host._fade.get(id, 1.0)), 0.0, 1.0)
		var use_dissolve: bool = bool(host._motion_enabled) and host._fade.has(id) and sprite.material is ShaderMaterial
		tint.a = fade_val * (1.0 - float(host.snapshot.get("wave_fade", 0.0)))
		if host._motion_enabled and host._fall_occluders.has(id):
			var duration: float = host._fall_occluders[id]
			var soften  := smoothstep(0., .10, host._final_age) * (1. - smoothstep(duration, duration + .32, host._final_age))
			tint.a *= 1.0 - .62 * soften
		sprite.modulate=tint
		if sprite.material is ShaderMaterial:
			var unit_data: Dictionary = host._combat_units.get(id, {})
			var is_boss_u := bool(unit_data.get("boss", false))
			if use_dissolve:
				var dprog := 1.0 - fade_val
				sprite.material.set_shader_parameter("dissolve", dprog)
				sprite.material.set_shader_parameter("dissolve_edge_color", Color("#f2c268") if is_boss_u else Color("#cf5a32"))
				var foot_w := (sprite.position - origin) / Vector2(maxf(1.0, cell.x), maxf(1.0, cell.y))
				if host._vfx_depth.emit_dissolve_motes(host, id, foot_w, is_boss_u, dprog):
					host._play_combat_sound("dissolve_ash", -18.5, foot_w)
			else:
				sprite.material.set_shader_parameter("dissolve", 0.0)
			var low_hp := 0.0
			if not host._was_dead.has(id) and not unit_data.is_empty():
				var hp_u := float(unit_data.get("hp", 1.0))
				var max_hp_u := maxf(1.0, float(unit_data.get("max_hp", 1.0)))
				if hp_u > 0.0 and (hp_u / max_hp_u) <= 0.22:
					low_hp = (0.36 + 0.44 * (0.5 + 0.5 * sin(host._art_clock * 13.8))) if host._motion_enabled else 0.30
			sprite.material.set_shader_parameter("low_hp_pulse", low_hp)
			sprite.material.set_shader_parameter("status_tint", host._vfx_depth.status_tint_for(id) if host._motion_enabled else Color(0.0, 0.0, 0.0, 0.0))
			var flash  := clampf(float(host._flash.get(id, 0.0)) / FLASH_LIFE, 0.0, 1.0)
			sprite.material.set_shader_parameter("hit_flash", flash if host._motion_enabled else flash * .35)
			if flash > 0.0:
				sprite.material.set_shader_parameter("hit_flash_color", host._impact_polish.flash_color_for(id))
			var heat  = host._spell_remaining(host._spell_targets[id]) if host._spell_targets.has(id) else 0.0
			if heat > 0.0:
				var spell: Dictionary = host._spell_targets[id]
				var art: Dictionary = host._hit_marks.get(host._hit_key(spell), {}).get("art", {})
				sprite.material.set_shader_parameter("spell_color", art.get("color", Color("#ffa652")))
			sprite.material.set_shader_parameter("ember_rim", heat * (.45 if not host._motion_enabled else 1.0))
			host._combat_light.apply_actor(host, sprite, id, cell, origin)
			var reaction: Dictionary = host._reactions.get(id, {})
			var displacement := Vector2.ZERO
			var compression := 0.0
			if host._motion_enabled and not reaction.is_empty():
				var t := float(reaction.age) / float(reaction.duration)
				var blunt: bool = reaction.blunt
				var push := lerpf(.24 if blunt else .66, 1.0, smoothstep(0.0, .22, t))
				var envelope := push * (1.0 - smoothstep(.22, .75, t))
				if reaction.heavy:
					envelope -= .15 * sin(PI * smoothstep(.63, 1.0, t))
				displacement = reaction.lean * float(reaction.force) * envelope
				compression = float(reaction.squash) * (1.0 - smoothstep(.08, .58, t))
			var pose := Vector3(displacement.x, displacement.y, compression)
			if host._motion_enabled and host._was_dead.has(id) and sprite.has_meta("sparse_fall_dir"):
				var fall_progress := smoothstep(0.0, 1.0, 1.0 - tint.a)
				var fall_dir := float(sprite.get_meta("sparse_fall_dir", 1.0))
				pose.x += fall_dir * 0.34 * fall_progress
				pose.y += 0.10 * fall_progress
				pose.z += 0.24 * fall_progress
			if pose != sprite.get_meta("reaction_pose", Vector3.ZERO):
				sprite.set_meta("reaction_pose", pose)
				sprite.material.set_shader_parameter("reaction_pose", pose)
			host._actor_motion.apply_shader_motion(host, sprite, id, host._combat_units.get(id, {}))
			var jitter: Vector2 = host._impact_polish.jitter_offset_for(host, id)
			if not jitter.is_zero_approx():
				var base_off: Vector2 = sprite.get_meta("base_offset", sprite.offset)
				var inv_sc := Vector2(1.0 / maxf(0.01, absf(sprite.scale.x)), 1.0 / maxf(0.01, absf(sprite.scale.y)))
				sprite.offset = base_off + jitter * inv_sc
				sprite.set_meta("jitter_active", true)
			elif sprite.get_meta("jitter_active", false):
				sprite.remove_meta("jitter_active")
				var base_off: Vector2 = sprite.get_meta("base_offset", sprite.offset)
				var rec: Vector2 = host._recoil.get(id, Vector2.ZERO)
				var inv_sc := Vector2(1.0 / maxf(0.01, absf(sprite.scale.x)), 1.0 / maxf(0.01, absf(sprite.scale.y)))
				sprite.offset = base_off + (rec * inv_sc if host._motion_enabled and not rec.is_zero_approx() else Vector2.ZERO)
			if not host._motion_enabled and not is_zero_approx(sprite.rotation):
				sprite.rotation = 0.0


static func reset_wave(host: Control) -> void:
	for id in host._wave_falls:
		host._fade.erase(id)
	host._wave_falls.clear()
	if not host.snapshot.get("core_v2", false):
		return
	host._swing_seen.clear()
	host._attack_hold.clear()
	host._combo.clear()
	host._popup_seen.clear()
	host._flash.clear()
	for id in host._was_dead.keys():
		var sprite: AnimatedSprite2D = host._sprites.get(id)
		if sprite != null:
			sprite.hide()
			sprite.queue_free()
			host._sprites.erase(id)
		for cache in [host._actions, host._tints, host._finished, host._fade, host._figures,
				host._sprite_targets, host._board_targets, host._display_board_positions]:
			cache.erase(id)
	host._was_dead.clear()


# A missing blue unit is presentation-only. Never append it to the simulation
# snapshot. Retain the original pose across repeated frames through dissolution.
static func render_units(host: Control) -> Array:
	var units: Array = host.snapshot.get("units", [])
	if host._wave_falls.is_empty():
		return units
	var visible_units := units.duplicate()
	for id in host._wave_falls:
		if float(host._fade.get(id, 1.0)) > 0.0:
			visible_units.append(host._wave_falls[id])
	return visible_units


static func _sync_sprites(host: Control) -> void:
	if host.snapshot.get("core_v2", false):
		for fall: Dictionary in host.snapshot.get("falls", []):
			if fall.team == "blue" and not host._wave_falls.has(fall.id):
				host._wave_falls[fall.id] = fall
	if is_instance_valid(host._overlay):
		host._overlay.self_modulate.a = 1.0 - float(host.snapshot.get("wave_fade", 0.0))
	var board: Rect2 = host._board_rect()
	var previous: Rect2 = host._sprite_board_rect
	# Keep the displayed pose on the board during translation so only unit movement is interpolated.
	var camera_delta := board.position - previous.position if previous.has_area() and previous.size.is_equal_approx(board.size) else Vector2.ZERO
	host._sprite_board_rect = board
	var cell  = host._cell_size()
	var seen  := {}
	for unit in render_units(host):
		if not unit is Dictionary:
			continue
		var id  := String(unit.get("id", ""))
		if id.is_empty():
			continue
		seen[id] = true
		var sprite: AnimatedSprite2D = host._sprites.get(id)
		if sprite!=null and String(sprite.get_meta("visual",""))!=String(unit.get("visual","")):
			sprite.queue_free();sprite=null
			for cache in [host._sprites,host._actions,host._tints,host._finished,host._combo,host._swing_seen,host._flash,host._fade,host._was_dead,host._attack_hold,host._figures,host._sprite_targets,host._board_targets,host._display_board_positions,host._health_trails]:cache.erase(id)
			host._actor_motion.erase_unit(id)
			host._impact_polish.erase_unit(id)
			host._vfx_depth.erase_unit(id)
		if sprite == null:
			sprite = _make_sprite(host, unit)
			if sprite == null:
				continue
			host._sprites[id] = sprite
			if is_instance_valid(host._actors):host._actors.add_child(sprite)
			else:host.add_child(sprite)
		elif camera_delta != Vector2.ZERO and id != host._dragging_unit_id:
			sprite.position += camera_delta
		_place(host, sprite, unit, cell, board)
		_play(host, sprite, id, unit)
	for id in host._sprites.keys():
		if seen.has(id):
			continue
		var stale: AnimatedSprite2D = host._sprites[id]
		stale.queue_free()
		host._sprites.erase(id)
		host._actions.erase(id)
		host._tints.erase(id)
		host._finished.erase(id)
		host._combo.erase(id)
		host._swing_seen.erase(id)
		host._flash.erase(id)
		if not host._wave_falls.has(id):
			host._fade.erase(id)
		host._was_dead.erase(id)
		host._attack_hold.erase(id)
		host._figures.erase(id);host._sprite_targets.erase(id);host._board_targets.erase(id);host._display_board_positions.erase(id);host._health_trails.erase(id)
		host._actor_motion.erase_unit(id)
		host._impact_polish.erase_unit(id)
		host._vfx_depth.status_residuals.erase(id)
		host._vfx_depth.danger_glint_fired.erase(id)


static func _make_sprite(host: Control, unit: Dictionary) -> AnimatedSprite2D:
	var visual  := String(unit.get("visual", ""))
	var frames  = host._library.frames(visual) if not visual.is_empty() else null
	if frames == null:
		return null
	var sprite := MovingSprite.new()
	sprite.sprite_frames = frames
	sprite.configure(visual)
	sprite.speed_scale = 0.0 if host.snapshot.get("paused", false) or host._hitstop_active else 1.0
	host._projectile_art.prepare_role(visual)
	sprite.flip_h = unit.get("team", "red") == "blue"
	sprite.set_meta("visual",visual)
	sprite.set_meta("unit_id", _unit_key(host, unit))
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shader :=ShaderMaterial.new();shader.shader=ActorShader;sprite.material=shader
	_light_actor_material(host, shader)
	shader.set_shader_parameter("source_density",host._library.pixel_density(visual))
	shader.set_shader_parameter("combat_depth", host._combat_depth)
	sprite.animation_finished.connect(host._mark_finished.bind(_unit_key(host, unit), sprite))
	sprite.light_mask=0
	# 敌方整体压一点冷色，红蓝阵营一眼分得开（不改原图资源）。
	var tint  := BLUE_TINT if String(unit.get("team", "red")) == "blue" else RED_TINT
	sprite.modulate = tint
	host._tints[String(unit.get("id", ""))] = tint
	return sprite


static func _place(host: Control, sprite: AnimatedSprite2D, unit: Dictionary, cell: Vector2, board := Rect2()) -> void:
	var id =_unit_key(host, unit)
	var position: Vector2=unit.get("position",Vector2.ZERO)
	var origin: Vector2 = board.position if board.has_area() else host._board_rect().position
	# Reproject the cached footing every snapshot so zoom and pan stay live.
	var actor := sprite as MovingSprite
	var grounded: Vector2
	if actor != null and actor.previous_board_position == position:
		grounded = actor.grounded_position
	else:
		grounded = host._grounded_position(position, position)
		if actor != null:
			actor.grounded_position = grounded
	var target := origin + grounded * cell
	var resized: bool=not is_equal_approx(float(sprite.get_meta("cell_size",0.0)),cell.y)
	var first_pose  = not host._sprite_targets.has(id)
	if id == host._dragging_unit_id:
		sprite.position = host._drag_screen_pos - Vector2(0.0, 8.0)
		host._display_board_positions[id] = position
	elif first_pose or resized or sprite.position.distance_to(target)>cell.y*2.0:
		sprite.position=target
		host._display_board_positions[id] = position
	host._sprite_targets[id]=target
	host._board_targets[id] = position
	if first_pose or resized:
		sprite.set_meta("cell_size", cell.y)
	# The idle canvas and pivot only depend on the sprite's art and cell size.
	if first_pose or resized or not sprite.has_meta("idle_offset"):
		_cache_pose(host, sprite, unit, cell, id)
	if actor:
		var alive: bool = float(unit.get("hp", 1.0)) > 0.0 and unit.get("phase") != "dead"
		var dragging: bool = id == host._dragging_unit_id
		var snap: bool = first_pose or actor.dragged or dragging or host._was_dead.has(id)
		snap = snap or actor.previous_board_position.distance_to(position) > 2.0
		snap = snap or host.size != actor.layout_size
		actor.layout_size = host.size
		actor.dragged = dragging
		var striking := int(host._swings.get(id, 0)) > int(host._swing_seen.get(id, 0))
		var locked := float(host._attack_hold.get(id, 0.0)) > 0.0
		var moving: bool = alive and unit.get("phase") == "moving" and not host.snapshot.get("finished", false)
		actor.track(position, cell, moving and not striking and not locked, snap)
		if alive and (striking or (unit.has("windup_progress") and not sprite.has_meta("preparing_attack"))):
			actor.face_attack(unit, host.snapshot.get("units", []), cell)
	# Idle art defines the grounded pivot; action canvases keep their authored motion.
	# Mirroring the anchor as well as the texture avoids horizontal foot sliding.
	var base_off: Vector2 = sprite.get_meta("idle_offset_flipped" if sprite.flip_h else "idle_offset")
	var rec: Vector2 = host._recoil.get(id, Vector2.ZERO) if host._motion_enabled else Vector2.ZERO
	var stride := Vector2.ZERO
	if host._motion_enabled and actor != null and actor.sparse_move and not host._was_dead.has(id) and float(host._attack_hold.get(id, 0.0)) <= 0.0:
		stride = actor.sparse_stride_pose()
	sprite.rotation = stride.y
	var recoil_offset := Vector2.ZERO
	if stride.x != 0.0 or not rec.is_zero_approx():
		var inv_scale := Vector2(1.0 / maxf(0.01, absf(sprite.scale.x)), 1.0 / maxf(0.01, absf(sprite.scale.y)))
		base_off.y += stride.x * inv_scale.y
		if not rec.is_zero_approx():
			recoil_offset = rec * inv_scale
	sprite.set_meta("base_offset", base_off)
	sprite.offset = base_off + recoil_offset
	sprite.z_index=0
	if float(unit.get("hp",1.0))>0.0 and host._was_dead.has(id):
		host._was_dead.erase(id);host._fade.erase(id);host._combo.erase(id);host._attack_hold.erase(id)
		host._impact_polish.erase_unit(id)
		host._vfx_depth.erase_unit(id)
		if sprite.material is ShaderMaterial:
			sprite.material.set_shader_parameter("dissolve", 0.0)
			sprite.material.set_shader_parameter("low_hp_pulse", 0.0)
			sprite.material.set_shader_parameter("status_tint", Color(0.0, 0.0, 0.0, 0.0))
		if sprite.has_meta("corpse_hold"): sprite.remove_meta("corpse_hold")
		if sprite.has_meta("sparse_fall_dir"): sprite.remove_meta("sparse_fall_dir")


static func unit_height(host: Control, id: String) -> float:
	var sprite: AnimatedSprite2D = host._sprites.get(id)
	if sprite == null:
		return 0.0
	return float(host._figures.get(id, 0.0)) * sprite.scale.y


static func _head_height(host: Control, id: String) -> float:
	var sprite: AnimatedSprite2D=host._sprites.get(id)
	return float(sprite.get_meta("head_height",unit_height(host, id))) if sprite!=null else unit_height(host, id)


static func visual_cells(host: Control, visual: String) -> float:
	var definition: Dictionary=host._library.entries.get(visual,{})
	var authored :=float(definition.get("logical_body_height",0.0))
	if authored>0.0:return authored/AUTHORED_BODY_RULER
	var density =host._library.pixel_density(visual)
	if not host._figure_bounds.has(visual):
		var act =host._library.default_action(visual)
		if act!=&"":host._figure_bounds[visual]=host._library.bounds(visual,act)
	var bounds: Rect2=host._figure_bounds.get(visual,Rect2())
	if bounds.has_area():return (bounds.size.y/density)/AUTHORED_BODY_RULER
	return VISUAL_CELLS_DEFAULT


static func bar_fill(host: Control, team: String, ratio: float) -> Color:
	if ratio <= 0.25:
		return BAR_LOW
	if ratio <= 0.5:
		return BAR_MID
	return BAR_ALLY if team == "red" else BAR_ENEMY


static func _play(host: Control, sprite: AnimatedSprite2D, id: String, unit: Dictionary) -> void:
	var phase  := String(unit.get("phase", "idle"))
	var hp  := float(unit.get("hp", 0.0))
	var dying  := hp <= 0.0 or phase == "dead"
	if dying:
		var just_fell: bool = not host._was_dead.has(id)
		if just_fell:
			host._spawn_death_burst(unit)
		host._was_dead[id] = true
		host._actor_motion.erase_unit(id)
		host._impact_polish.erase_unit(id)
		host._vfx_depth.status_residuals.erase(id)
		host._vfx_depth.danger_glint_fired.erase(id)
		_play_once(host, sprite, id, _first_animation(host, sprite, [&"death", &"fall", &"idle"]))
		# 少数怪物（比如虚空法师）只有 attack/idle 两套动作，没有死亡帧。
		# 让它原地淡出，总比死了还站着像活人强。
		var has_landing_pose  := sprite.animation == &"death" or (sprite.animation == &"fall" and not sprite.sprite_frames.get_animation_loop(&"fall"))
		if just_fell:
			if has_landing_pose:
				sprite.set_meta("corpse_hold", _animation_span(sprite, sprite.animation, 0) + 1.4)
			else:
				var fall_dir := 1.0 if sprite.flip_h else -1.0
				var react_state: Dictionary = host._reactions.get(id, {})
				if not react_state.is_empty():
					var rx := float(Vector2(react_state.get("direction", Vector2.ZERO)).x)
					if absf(rx) > 0.1:
						fall_dir = signf(rx)
				sprite.set_meta("sparse_fall_dir", fall_dir)
				host._fade[id] = 1.0
		return
	var visual: String = sprite.get_meta("visual", "")
	var frames := sprite.sprite_frames
	var swing  := int(host._swings.get(id, 0))
	if unit.has("windup_progress") and not host.snapshot.get("finished", false):
		var next := int(unit.get("release_index", 0)) + 1
		var action: StringName = host._projectile_art.attack(visual, next, frames)
		var contact := ProjectileArt.contact_frame(visual, action)
		if frames.has_animation(action):
			# Sample the committed windup using authored frame weights. The release snapshot
			# starts playback at the same contact frame used by damage or projectile spawn.
			host._actor_motion.stagger_hold.erase(id)
			host._actor_motion.dash_hold.erase(id)
			if not sprite.has_meta("preparing_attack"):
				sprite.set_meta("preparing_attack", true)
			host._attack_hold.erase(id)
			host._actions[id] = action
			host._finished.erase(id)
			if sprite.animation != action:
				sprite.animation = action
			if sprite.is_playing():
				sprite.pause()
			_pose_windup(sprite, contact, float(unit.windup_progress))
			return
	if sprite.has_meta("preparing_attack"):
		sprite.remove_meta("preparing_attack")
	if swing > int(host._swing_seen.get(id, 0)):
		host._swing_seen[id] = swing
		var combo := int(unit.get("release_index", int(host._combo.get(id, 0)) + 1))
		host._combo[id] = combo
		var swing_anim: StringName = host._projectile_art.attack(visual, combo, frames)
		var contact := ProjectileArt.contact_frame(visual, swing_anim) if unit.has("release_index") else 0
		host._actions[id] = swing_anim
		host._finished.erase(id)
		host._attack_hold[id] = _animation_span(sprite, swing_anim, contact)
		if host._motion_enabled:
			# Crisp forward attack lunge along facing direction (snaps back in _process).
			var dir_x  := -1.0 if sprite.flip_h else 1.0
			if sprite is MovingSprite and sprite.vertical_attack:
				host._recoil.erase(id)
			else:
				host._recoil[id] = Vector2(dir_x * (7.5 if bool(unit.get("boss", false)) else 5.5), -1.0)
		if sprite.material is ShaderMaterial:
			sprite.material.set_shader_parameter("ordinary_swing", 1.0 if swing_anim in ATTACK_CANDIDATES and not unit.get("boss", false) else 0.0)
		sprite.play(swing_anim)
		sprite.set_frame_and_progress(contact, 0.0)
		host._actor_motion.on_swing(host, id, sprite, unit, swing_anim)
		return
	# 这一刀还没演完就别切走：美术的攻击动作最长 1.6 秒（虚空巨像），
	# 内核的出手节奏不可能等它，但观感上必须让动作走完，否则永远是残影。
	if float(host._attack_hold.get(id, 0.0)) > 0.0:
		return
	var override_clip: StringName = host._actor_motion.resolve_override_clip(host, sprite, id, unit)
	if override_clip != &"":
		_play_once(host, sprite, id, override_clip)
		return
	var wanted  := &"idle"
	if phase == "moving" and not host.snapshot.get("finished", false):
		var actor := sprite as MovingSprite
		wanted = actor.movement_animation() if actor else _first_animation(host, sprite, MovingSprite.MOVE_ACTIONS)
		var vertical_step := actor != null and actor.ground_human and actor.vertical_sign != 0
		var monster_stride := actor != null and actor.ground_monster
		var dust := actor.landed and wanted != &"idle" if vertical_step or monster_stride else (actor != null and actor.landed if (actor != null and actor.sparse_move) else (actor != null and actor.moved))
		if dust and wanted not in [&"float", &"fly", &"hover"] and (wanted != &"idle" or (actor != null and actor.sparse_move)):
			host.VfxCanvas.spawn_step(host, id, sprite.position, actor.travel_direction)
			if host.snapshot.get("phase", "combat") == "combat" and not host.snapshot.get("paused", false):
				var cell_sz: Vector2 = host._cell_size()
				if cell_sz.x > 0.0 and cell_sz.y > 0.0:
					host._play_ground_step((sprite.position - host._board_rect().position) / cell_sz)
		if monster_stride:
			host._actions[id] = wanted
			host._finished.erase(id)
			sprite.material.set_shader_parameter("ordinary_swing", 0.0)
			actor.place_monster_stride()
			return
		if vertical_step and wanted != &"idle":
			host._actions[id] = wanted
			host._finished.erase(id)
			sprite.material.set_shader_parameter("ordinary_swing", 0.0)
			actor.place_step(wanted)
			return
	else:
		wanted = _first_animation(host, sprite, [&"idle", &"run", &"walk"])
	_play_once(host, sprite, id, wanted)
	host._actor_motion.apply_idle_desync(host, sprite, id, wanted)


## 这个动作播完要多久。0 帧或帧率标成 0 的资源直接兜到最小占位时间。
static func _animation_span(sprite: AnimatedSprite2D, name: StringName, start: int) -> float:
	var frames  := sprite.sprite_frames
	if not frames.has_animation(name):
		return ATTACK_MIN_HOLD
	var speed  := maxf(0.01, frames.get_animation_speed(name))
	var weight := 0.0
	for frame in range(start, frames.get_frame_count(name)):
		weight += frames.get_frame_duration(name, frame)
	return maxf(ATTACK_MIN_HOLD, weight / speed)


static func _pose_windup(sprite: AnimatedSprite2D, contact: int, progress: float) -> void:
	var frames := sprite.sprite_frames
	var action := sprite.animation
	var lead := 0.0
	for frame in contact:
		lead += frames.get_frame_duration(action, frame)
	var elapsed := lead * progress
	for frame in contact:
		var weight := frames.get_frame_duration(action, frame)
		if elapsed < weight:
			sprite.set_frame_and_progress(frame, elapsed / weight)
			return
		elapsed -= weight
	sprite.set_frame_and_progress(contact, 0.0)


static func _play_once(host: Control, sprite: AnimatedSprite2D, id: String, wanted: StringName) -> void:
	if String(host._actions.get(id, "")) == String(wanted):
		# 同一个动作：循环动作接着放，一次性动作已经停住了就别再重启。
		if sprite.is_playing() or host._finished.has(id):
			return
	host._actions[id] = wanted
	host._finished.erase(id)
	if sprite.material is ShaderMaterial:
		sprite.material.set_shader_parameter("ordinary_swing", 0.0)
	sprite.play(wanted)


static func _mark_finished(host: Control, id: String, sprite: AnimatedSprite2D) -> void:
	if host._sprites.get(id) == sprite and String(host._actions.get(id, "")) == String(sprite.animation):
		host._finished[id] = true


static func mark_final_falls(host: Control) -> float:
	host._final_falls.clear()
	host._final_age = 0.0
	var longest  := 0.0
	var report: Dictionary = host.snapshot.get("settlement", {})
	# 胜利后为展卷和按钮淡入留出时间。保留完整倒地帧序，败北和同归于尽仍按原速播放。
	var limit := 0.48 if report.get("won", false) and not report.get("mutual", false) else INF
	for id in host._was_dead:
		var sprite: AnimatedSprite2D = host._sprites[id]
		var seconds  := float(host._fade.get(id, 0.0)) / 1.8
		if sprite.animation in [&"death", &"fall"] and sprite.is_playing() and not sprite.sprite_frames.get_animation_loop(sprite.animation):
			var frames  := sprite.sprite_frames
			var remaining  := -sprite.frame_progress * frames.get_frame_duration(sprite.animation, sprite.frame)
			for frame in range(sprite.frame, frames.get_frame_count(sprite.animation)):
				remaining += frames.get_frame_duration(sprite.animation, frame)
			var fps  := absf(sprite.get_playing_speed()) * frames.get_animation_speed(sprite.animation)
			if fps > 0.0:
				seconds = remaining / fps
				if seconds > limit:
					# 对正在播放的同一动画调整自定义速率，不改变当前帧或全局停顿速率。
					sprite.play(sprite.animation, absf(sprite.get_playing_speed() / sprite.speed_scale) * seconds / limit)
					seconds = limit
		elif seconds > limit:
			host._fade[id] = limit * 1.8
			seconds = limit
		if seconds > .01:
			host._final_falls[id] = seconds
			longest = maxf(seconds, longest)
	host._final_emphasis_end = longest + .32
	host._fall_occluders.clear()
	for fallen_id in host._final_falls:
		var fallen: AnimatedSprite2D = host._sprites[fallen_id]
		var body  = _fall_body_rect(host, fallen_id)
		for id in host._sprites:
			if host._final_falls.has(id):
				continue
			var other: AnimatedSprite2D = host._sprites[id]
			if other.position.y < fallen.position.y or (is_equal_approx(other.position.y, fallen.position.y) and other.get_index() < fallen.get_index()):
				continue
			var overlap  = body.intersection(_fall_body_rect(host, id)).get_area()
			if overlap > body.get_area() * .10:
				host._fall_occluders[id] = maxf(host._fall_occluders.get(id, 0.0), host._final_falls[fallen_id])
	return longest


static func _fall_body_rect(host: Control, id: String) -> Rect2:
	var sprite: AnimatedSprite2D = host._sprites[id]
	var bounds: Rect2 = host._figure_bounds[sprite.get_meta("visual")]
	var height  := maxf(1., bounds.size.y * sprite.scale.y)
	var width  := clampf(bounds.size.x * sprite.scale.x, height * .33, height * 1.25)
	return Rect2(sprite.position - Vector2(width * .5, _head_height(host, id)), Vector2(width, height))


static func _draw_final_falls(host: Control, cell: Vector2) -> void:
	if not host._motion_enabled:
		return
	for id in host._final_falls:
		var phase  = host._final_age / float(host._final_falls[id])
		if phase >= 1.0 or not host._sprites.has(id):
			continue
		var sprite: AnimatedSprite2D = host._sprites[id]
		var radius  := clampf(unit_height(host, id) * .40, cell.x * .20, cell.x * .47)
		var fade  := (1.0 - smoothstep(.45, 1.0, phase)) * .85
		# Two short lit edges at the feet guide the eye without covering the body.
		host.draw_set_transform(sprite.position + host._shake_offset, 0., Vector2(1., .40))
		for angle: float in [.24, 2.14]:
			host.draw_arc(Vector2.ZERO, radius, angle, angle+.76, 6, Color("413a34", fade), 3.2, true)
			host.draw_arc(Vector2.ZERO, radius, angle, angle+.76, 6, Color("ead3a4", fade), 1.5, true)
	host.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _first_animation(host: Control, sprite: AnimatedSprite2D, candidates: Array) -> StringName:
	for name in candidates:
		if sprite.sprite_frames.has_animation(name):
			return name
	return sprite.sprite_frames.get_animation_names()[0] if sprite.sprite_frames.get_animation_names().size() > 0 else &"idle"


static func _unit_center(host: Control, unit: Dictionary, cell: Vector2) -> Vector2:
	var id =_unit_key(host, unit)
	if host._sprites.has(id):return (host._sprites[id] as AnimatedSprite2D).position-host._board_rect().position
	var raw: Vector2 = unit.get("position", Vector2.ZERO)
	return host._grounded_position(raw, raw) * cell


static var _shadow_disk: ImageTexture


static func _static_init() -> void:
	preload("res://scripts/services/cache_registry.gd").register(clear_cache)


static func clear_cache() -> void:
	_shadow_disk = null


static func _contact_disk() -> ImageTexture:
	if _shadow_disk == null:
		var image := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			var dy := y + 0.5 - 64.0
			var radius := roundi(sqrt(4096.0 - dy * dy))
			image.fill_rect(Rect2i(64 - radius, y, radius * 2, 1), Color.WHITE)
		_shadow_disk = ImageTexture.create_from_image(image)
	return _shadow_disk


static func _draw_unit_shadows(host: Control, cell: Vector2) -> void:
	var origin: Vector2 = host._board_rect().position
	var world_xform: Transform2D = host.world_draw_transform()
	var disk := _contact_disk()
	for unit in host.snapshot.get("units",[]):
		if not unit is Dictionary:continue
		var id =_unit_key(host, unit)
		var opacity := float(host._fade.get(id, 1.0)) * (1.0 - float(host.snapshot.get("wave_fade", 0.0)))
		if opacity <= 0.0:
			continue
		if float(unit.get("hp",1.0))<=0.0:opacity*=.45
		var sprite: AnimatedSprite2D = host._sprites.get(id)
		var foot: Vector2 = sprite.position if sprite!=null else origin+(unit.get("position",Vector2.ZERO) as Vector2)*cell
		var radius :=cell.x*.24
		var contact :=1.0
		if sprite != null:
			var bounds: Rect2=host._figure_bounds.get(sprite.get_meta("visual"),Rect2())
			var height: float=unit_height(host, id)
			radius=clampf(bounds.size.x*sprite.scale.x*.48,cell.x*.10,minf(height*.49,cell.x*.55))
			var hover :=maxf(0.,_head_height(host, id)-bounds.size.y*sprite.scale.y)
			contact=1.-.83*smoothstep(.015,.26,hover/cell.y)
			radius *= lerpf(1.0,1.15,1.0-contact)
			# Project the displayed frame about its grounded pivot, including recoil and facing.
			var frame :=sprite.sprite_frames.get_frame_texture(sprite.animation,sprite.frame)
			if frame!=null and host._actor_key.length_squared()>.0001:
				var cast :=clampf(.31/sqrt(host._light_elevation),.24,.50)
				var projection :=Transform2D(Vector2.RIGHT,Vector2(-cast,-cast*.51),foot)
				var pose :=Transform2D(sprite.rotation,sprite.scale,0.,Vector2.ZERO)
				host.draw_set_transform_matrix(world_xform * projection * pose)
				var extent :=frame.get_size()
				var facing :=Vector2(-1 if sprite.flip_h else 1,1)
				var frame_rect :=Rect2(sprite.offset-extent*.5,extent*facing)
				host.draw_texture_rect(frame,frame_rect,false,Color(.085,.10,.13,minf(.31,host._actor_key.length()*.87)*opacity))
		# The soft outer shadow responds to nearby light, while the contact stays planted.
		var shade_shift: Vector2 = host._combat_light.shadow_shift((foot - origin) / cell) * cell
		host.draw_set_transform_matrix(world_xform)
		var center := foot + Vector2(radius * .10, cell.y * .022)
		var axes := Vector2(radius, maxf(1., radius * .29))
		for i in 3:
			var half_size := axes * (1. - float(i) * .26)
			var at := center + (shade_shift if i == 0 else Vector2.ZERO)
			host.draw_texture_rect(disk, Rect2(at - half_size, half_size * 2.0), false,
				Color(.09, .105, .12, (.065 + i * .090) * opacity * contact))

	host.draw_set_transform_matrix(world_xform)


static func _draw_unit_focus(host: Control, cell: Vector2) -> void:
	var origin: Vector2 = host._board_rect().position
	var pixel := maxf(1.0, roundf(cell.x / 44.0))
	for unit: Dictionary in host.snapshot.get("units", []):
		var id := _unit_key(host, unit)
		var pinned: bool = id == host._pinned_unit_id
		var focused: bool = pinned or id == host._focused_unit_id
		if float(unit.get("hp", 0.0)) <= 0.0 or (not focused and id != host._hovered_unit_id):
			continue
		var sprite: AnimatedSprite2D = host._sprites.get(id)
		var foot := (sprite.position if sprite != null else origin + Vector2(unit.get("position", Vector2.ZERO)) * cell).round()
		var separation := clampf(roundf(cell.x * (.52 if unit.get("boss", false) else .38)), 13.0, 36.0)
		var tone := Color("#f5d784") if unit.get("team") == "red" else Color("#9cd2e6")
		var opacity := .94 if focused else .58
		var length := pixel * (5.0 if pinned else 4.0)
		for side: float in [-1.0, 1.0]:
			var outer := foot + Vector2(side * separation, pixel * 3.0)
			var inner := outer - Vector2(side * length, 0)
			var top := outer - Vector2(0, pixel * 2.0)
			host.draw_line(top + Vector2.DOWN * pixel, outer + Vector2.DOWN * pixel, Color("#302a21", opacity), pixel * 2.0)
			host.draw_line(outer + Vector2.DOWN * pixel, inner + Vector2.DOWN * pixel, Color("#302a21", opacity), pixel * 2.0)
			host.draw_line(top, outer, Color(tone, opacity), pixel)
			host.draw_line(outer, inner, Color(tone, opacity), pixel)


static func _draw_health_bar(host: Control, canvas: CanvasItem, unit: Dictionary, bar: Rect2) -> void:
	var trail: Dictionary = host._health_trails[_unit_key(host, unit)]
	var ratio: float = trail.current
	var boss  := bool(unit.get("boss",false))
	var stressed  := boss or ratio<=.25 or float(trail.hit_time)>0.0
	var height  := bar.size.y if stressed else 1.0
	var ink  := Rect2(bar.position+Vector2(0,bar.size.y-height),Vector2(bar.size.x,height))
	var team  := str(unit.get("team","red"))
	var color  = bar_fill(host, team,ratio)
	var filled  := clampi(roundi(ink.size.x*ratio),1,int(ink.size.x))
	var echo  := clampi(roundi(ink.size.x*float(trail.echo)),filled,int(ink.size.x))

	canvas.draw_rect(Rect2(ink.position+Vector2.DOWN,ink.size),Color(BAR_BACK,.69))
	canvas.draw_rect(ink,Color(BAR_BACK,.83 if stressed else .58))
	if echo>filled:
		canvas.draw_rect(Rect2(ink.position+Vector2(filled,0),Vector2(echo-filled,height)),Color("c9b791"))
	canvas.draw_rect(Rect2(ink.position,Vector2(filled,height)),Color(color,1.0 if stressed else .88))
	if unit.has("energy"):
		var energy := clampf(float(unit.energy)/100.0,0.0,1.0)
		canvas.draw_rect(Rect2(ink.position+Vector2(0,height+1),Vector2(ink.size.x*energy,1)), Color("c69e58"))
	elif unit.has("skill_charge"):
		var charge := clampf(float(unit.skill_charge), 0.0, 1.0)
		canvas.draw_rect(Rect2(ink.position + Vector2(0, height + 1), Vector2(ink.size.x * charge, 2)), Color("ffbb55"))
	var guard := clampf(float(unit.get("shield", 0)) / maxf(1, float(unit.max_hp)), 0.0, 1.0)
	if guard > 0:
		canvas.draw_rect(Rect2(ink.position - Vector2(0, 1), Vector2(ink.size.x * guard, 1)), Color("9cdae4"))
	if ratio<=.25:
		# A warm leading pixel keeps even the last sliver legible on dark ground.
		canvas.draw_rect(Rect2(ink.position+Vector2(filled-1,0),Vector2.ONE),Color("e19a7e"))
	if boss:
		# Gilt terminals remain legible even when only a sliver of HP survives.
		for x: float in [ink.position.x-2.0,ink.end.x+1.0]:
			canvas.draw_rect(Rect2(Vector2(x,ink.position.y-1),Vector2(1,height+2)),BOSS_FRAME)
		var cx  := roundf(ink.get_center().x)
		var cy  := ink.position.y - 4.0
		canvas.draw_rect(Rect2(Vector2(cx - 3.0, cy), Vector2(7, 3)), Color("2e231b", 0.78))
		canvas.draw_rect(Rect2(Vector2(cx - 2.0, cy + 1.0), Vector2(5, 1)), Color("f2cb72"))
		for dx in [-2.0, 0.0, 2.0]:
			canvas.draw_rect(Rect2(Vector2(cx + dx, cy), Vector2(1, 1)), Color("fff1c6"))
	if stressed or ratio<=.5:
		# The faction notch belongs to the stroke, leaving the foot silhouette clear.
		var seal :=BAR_ALLY if team=="red" else BAR_ENEMY
		var tip :=ink.position+Vector2(-2,height-1)
		canvas.draw_rect(Rect2(tip,Vector2(2,1)),seal)
		if team!="red":canvas.draw_rect(Rect2(tip+Vector2(1,-1),Vector2.ONE),seal)


static func _show_health_bar(host: Control, unit: Dictionary) -> bool:
	return (bool(unit.get("boss",false)) or unit.has("skill_charge") or float(unit.get("shield", 0)) > 0.0
		or float(unit.get("hp",0.0)) < float(unit.get("max_hp",1.0))
		or float(host._health_trails.get(_unit_key(host, unit),{}).get("hit_time",0.0)) > 0.0)


static func _draw_faction_seal(host: Control, canvas: CanvasItem, at: Vector2, team: String) -> void:
	var tint :=Color(BAR_ALLY if team=="red" else BAR_ENEMY,.78)
	var ink :=Color(BAR_BACK,.44)
	if team=="red":
		canvas.draw_rect(Rect2(at,Vector2(4,4)),ink)
		canvas.draw_rect(Rect2(at+Vector2.ONE,Vector2(2,2)),tint)
	else:
		canvas.draw_colored_polygon(PackedVector2Array([at,at+Vector2(5,2),at+Vector2(0,5)]),ink)
		canvas.draw_line(at+Vector2(1,2),at+Vector2(3,2),tint,2)


static func _unit_key(host: Control, unit: Dictionary) -> String:
	return String(unit.get("id",""))


static func _head_anchor(host: Control, unit: Dictionary,cell: Vector2) -> Vector2:
	var figure =_head_height(host, _unit_key(host, unit))
	if figure<=0.0:figure=cell.y*FIGURE_CELLS*visual_cells(host, str(unit.get("visual","")))
	return _unit_center(host, unit,cell)-Vector2(0,figure+clampf(cell.y*.075,5.0,7.0))


static func _place_bar(host: Control, unit: Dictionary,cell: Vector2,placed: Array) -> Rect2:
	var visual :=String(unit.get("visual",""))
	var small =visual_cells(host, visual)<.6
	var boss :=bool(unit.get("boss",false))
	var width :=clampf(cell.x*(.72 if boss else (.28 if small else .47)),24.0 if boss else (11.0 if small else 16.0),50.0 if boss else 35.0)
	var height :=3.0 if boss else 2.0
	var head =_head_anchor(host, unit,cell)-Vector2(width*.5,height)
	var result :=Rect2(head.round(),Vector2(width,height).round())
	for level in range(placed.size()+1):
		var next_bottom :=result.end.y
		for other: Rect2 in placed:
			# Include the faction notch, boss terminals and one pixel of clear space.
			if other.grow_individual(5,3,5,3).intersects(result):
				next_bottom=minf(next_bottom,other.position.y-3)
		if next_bottom==result.end.y:break
		result.position.y=next_bottom-result.size.y
	placed.append(result)
	return result


static func update_health_trails(host: Control, fresh_hits: Dictionary) -> void:
	var live_trails := {}
	for unit in host.snapshot.get("units",[]):
		if not unit is Dictionary:continue
		var id := _unit_key(host, unit)
		var ratio:=clampf(float(unit.get("hp",0.0))/maxf(1.0,float(unit.get("max_hp",1.0))),0.0,1.0)
		var trail: Dictionary=host._health_trails.get(id,{"current":ratio,"echo":ratio,"hold":0.0,"hit_time":0.0})
		if ratio<float(trail.current) or fresh_hits.has(id):
			trail.hit_time=host.HIT_BAR_SECONDS
		elif float(trail.current)<=0.0:
			trail.hit_time=0.0
		if ratio<float(trail.current):trail.hold=.20
		elif ratio>float(trail.current):trail.echo=ratio;trail.hold=0.0
		trail.current=ratio;live_trails[id]=trail
	host._health_trails=live_trails


static func _cache_pose(host: Control, sprite: AnimatedSprite2D, unit: Dictionary, cell: Vector2, id: String) -> void:
	var visual :=String(unit.get("visual",""))
	var frames :=sprite.sprite_frames
	var action: StringName=&"idle" if frames.has_animation(&"idle") else StringName(frames.get_animation_names()[0])
	var texture :=frames.get_frame_texture(action,0) if frames.get_frame_count(action)>0 else null
	var canvas_size :=texture.get_size() if texture!=null else Vector2.ONE
	if not host._figure_bounds.has(visual):host._figure_bounds[visual]=host._library.bounds(visual,action)
	var bounds: Rect2=host._figure_bounds[visual]
	if not bounds.has_area():bounds=Rect2(Vector2.ZERO,canvas_size)
	# 全战场统一同像素密度原画标尺：所有人类与魔物共享同一逻辑像素缩放倍率，
	# 像素颗粒粗细全局一致，真实保留原图高矮差与体型对比。
	var density =host._library.pixel_density(visual)
	var factor: float =(cell.y*FIGURE_CELLS/AUTHORED_BODY_RULER)/density
	var figure :=maxf(1.0,bounds.size.y)
	var anchor :=Vector2(bounds.get_center().x,bounds.end.y)
	var definition: Dictionary=host._library.entries.get(visual,{})
	var authored_height :=float(definition.get("logical_body_height",0.0))
	var authored_pivot: Array=definition.get("logical_pivot",[])
	if authored_pivot.size()==2:
		anchor=Vector2(float(authored_pivot[0]),float(authored_pivot[1]))*density
	if authored_height>0.0:
		figure=authored_height*density
	sprite.scale=Vector2.ONE*factor
	host._figures[id]=figure
	sprite.set_meta("head_height",maxf(0.0,anchor.y-bounds.position.y)*factor)
	sprite.set_meta("idle_offset", canvas_size * 0.5 - anchor)
	anchor.x = canvas_size.x - anchor.x
	sprite.set_meta("idle_offset_flipped", canvas_size * 0.5 - anchor)
