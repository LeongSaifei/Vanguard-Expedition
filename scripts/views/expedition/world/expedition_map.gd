extends Control

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
## A pannable, virtualized route. Providers own all stages, gates and rewards.
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const Scenery = preload("res://scripts/views/expedition/world/expedition_scenery.gd")
const Marker=preload("res://scripts/views/expedition/world/expedition_route_marker.gd")
const LANDSCAPE=preload("res://assets/expedition/shaders/expedition_landscape.gdshader")
const MIST=preload("res://assets/expedition/shaders/expedition_mist.gdshader")
const LightRig=preload("res://scripts/views/expedition/world/expedition_light_rig.gd")
const World=preload("res://scripts/views/expedition/world/expedition_world.gd")
const Aprons=preload("res://scripts/views/expedition/world/expedition_ground_aprons.gd")
const Leaves=preload("res://scripts/views/expedition/world/expedition_leaves.gd")
const LivingFx=preload("res://scripts/views/expedition/world/expedition_living_fx.gd")
const Biomes=preload("res://scripts/views/expedition/world/expedition_biomes.gd")
const STEP:=196.0
const MARGIN:=86.0
const DRAG_THRESHOLD:=7.0
const ROUTE_SETTLE_MS := 350
const FOLDS:=[.64,.52,.36,.47,.60,.38,.20,.30,.51,.43,.31,.50,.64,.49,.36]
signal location_requested(id: String)
signal quick_launch_requested(id: String)
signal locked_preview_requested(entry: Dictionary)
signal chapter_changed(chapter: String)
signal frontier_centered_changed(centered: bool)
signal blank_clicked
signal route_layout_changed
var background: Texture2D
var locations: Array=[]
var selected_id:=""
var _outline_selection := ""
var _hover_position := Vector2.INF
var available:=false
## Only the visible segment has controls; locations contains the entire catalogue.
var markers: Array[Button]=[]
var map_rect:=Rect2()
var motion_enabled:=true
var scrolling_route:=false
var scroll_offset:=0.0
var world_width:=0.0
var _clock:=0.0
var _sky: ColorRect
var _backdrop: TextureRect
var _landscape:=ShaderMaterial.new()
var chapter_name := ""
var _frontier_id := ""
var _foreground: ColorRect
var _mist:=ShaderMaterial.new()
var _ground_scenery: Node2D
var _air_scenery: Node2D
var light_rig:=LightRig.new()
var biomes:=Biomes.new()
var world: Node2D
var ground_aprons: Node2D
var foundation_fringe: Node2D
var living_fx: Node2D
var leaves: Node2D
var _spares: Array[Button]=[]
var _indices: Dictionary={}
var _route_ids: Array[String]=[]
var _pointer_down:=false
var _dragged:=false
var _pointer_button:=MOUSE_BUTTON_NONE
var _pointer_origin:=Vector2.ZERO
var _origin_scroll:=0.0
var _focus_id:=""
var _center_focus:=false
var _scroll_velocity := 0.0
var _last_drag_x := 0.0
var _last_drag_msec := 0
var _smooth_scroll_tween: Tween
var _route_moved_at := -ROUTE_SETTLE_MS
var _last_click_id := ""
var _last_click_msec := 0
var _last_frontier_centered := false
@onready var empty: Label=$EmptyState

func _ready() -> void:
	clip_contents=true
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter=Control.MOUSE_FILTER_PASS
	focus_mode=Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_sky=ColorRect.new();_sky.name="Landscape";_sky.material=_landscape
	_sky.mouse_filter=Control.MOUSE_FILTER_IGNORE;_sky.show_behind_parent=true
	add_child(_sky)
	_backdrop=TextureRect.new();_backdrop.name="CustomBackground"
	_backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_backdrop.stretch_mode=TextureRect.STRETCH_SCALE;_backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_landscape.shader=LANDSCAPE;_backdrop.show_behind_parent=true
	add_child(_backdrop)
	light_rig.register(_landscape)
	world=World.new();world.view=self;world.name="LivingValley";world.show_behind_parent=true;add_child(world)
	ground_aprons=Aprons.new();ground_aprons.view=self;ground_aprons.name="GroundAprons";add_child(ground_aprons)
	foundation_fringe=Aprons.new();foundation_fringe.view=self;foundation_fringe.front=true;foundation_fringe.name="FoundationFringe";foundation_fringe.z_index=2;add_child(foundation_fringe)
	_ground_scenery = Scenery.new()
	_ground_scenery.name = "TrailScenery"
	_ground_scenery.view = self
	_ground_scenery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ground_scenery)
	_foreground=ColorRect.new();_foreground.name="ForegroundMist";_foreground.z_index=2
	_foreground.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_mist.shader=MIST;_foreground.material=_mist;add_child(_foreground)
	light_rig.register(_mist)
	_air_scenery = Scenery.new()
	_air_scenery.name = "NearSceneryAndAir"
	_air_scenery.view = self
	_air_scenery.foreground = true
	_air_scenery.z_index = 3
	_air_scenery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_air_scenery)
	living_fx=LivingFx.new();living_fx.view=self;living_fx.name="LivingEcosystemFx";living_fx.z_index=4;add_child(living_fx)
	leaves=Leaves.new();leaves.view=self;leaves.name="WindborneLeaves";leaves.z_index=5;add_child(leaves)
	empty.mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(_arrange);MotionGuard.bind(self, _visibility_changed, false)
	get_window().focus_exited.connect(_finish_gesture)
	get_window().mouse_exited.connect(_clear_marker_hover)
	_rebuild()
	_sync_process()

func _sync_process() -> void:
	MotionGuard.sync(self, motion_enabled)

func set_motion_enabled(value: bool) -> void:
	motion_enabled=value
	if not value:
		_scroll_velocity = 0.0
		_cancel_smooth_scroll()
	for marker in markers:marker.set_motion_enabled(value)
	for marker in _spares:marker.set_motion_enabled(value)
	_sync_process()
func _process(delta: float) -> void:
	if not is_visible_in_tree() or not motion_enabled:
		set_process(false)
		return
	var dt := minf(delta, 0.1)
	if not _pointer_down and absf(_scroll_velocity) > 6.0:
		var prev := scroll_offset
		set_scroll_offset(scroll_offset + _scroll_velocity * dt)
		if is_equal_approx(prev, scroll_offset):
			_scroll_velocity = 0.0
		else:
			_scroll_velocity *= exp(-7.5 * dt)
			if absf(_scroll_velocity) <= 6.0:
				_scroll_velocity = 0.0
	set_environment_time(_clock + dt)

func _cancel_smooth_scroll() -> void:
	if _smooth_scroll_tween != null:
		_smooth_scroll_tween.kill()
		_smooth_scroll_tween = null

func glide_scroll_to(target: float, duration: float = 0.34) -> void:
	_scroll_velocity = 0.0
	_cancel_smooth_scroll()
	var clamped := clampf(target, 0.0, max_scroll())
	if not motion_enabled or not is_visible_in_tree() or absf(clamped - scroll_offset) < 2.0:
		set_scroll_offset(clamped)
		return
	_smooth_scroll_tween = TweenSlots.restart_tween(self, &"smooth_scroll_tween").set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_smooth_scroll_tween.tween_method(set_scroll_offset, scroll_offset, clamped, duration)

func set_environment_time(value: float) -> void:
	_clock=value
	_landscape.set_shader_parameter("clock_seconds",_clock)
	_mist.set_shader_parameter("clock_seconds",_clock)
	for marker in markers:marker.set_environment_time(_clock)
	_ground_scenery.queue_redraw()
	_air_scenery.queue_redraw()
	if living_fx != null: living_fx.queue_redraw()
	leaves.queue_redraw();ground_aprons.queue_redraw();foundation_fringe.queue_redraw()
	light_rig.update(_clock,scroll_offset,markers,global_position)
	world.update_animation(_clock)
	queue_redraw()

func set_map(texture: Texture2D,entries: Array,selection: String) -> void:
	if not locations.is_empty() and texture == background and selection == selected_id and entries == locations:
		return
	var previous:=selected_id
	background=texture;locations=[];_indices.clear()
	for entry in entries:
		if not entry is Dictionary:continue
		var id:=str(entry.get("id",""))
		if id.is_empty() or _indices.has(id):continue
		_indices[id]=locations.size();locations.append(entry.duplicate(true))
	selected_id=selection
	_outline_selection = selection
	var indexed:=locations.any(func(entry):return entry.has("route_index"))
	scrolling_route=indexed or locations.any(func(entry):return not entry.get("position") is Vector2)
	if indexed:
		locations.sort_custom(func(a,b):return int(a.get("route_index",0))<int(b.get("route_index",0)))
		_indices.clear()
		for i in locations.size():_indices[str(locations[i].id)]=i
	var ids: Array[String]=[]
	for entry in locations:ids.append(str(entry.id))
	biomes.configure(locations,MARGIN,STEP)
	light_rig.configure_biomes(biomes)
	var initial:=_route_ids.is_empty()
	var changed:=ids!=_route_ids
	_route_ids=ids
	_center_focus=changed or previous.is_empty()
	if changed and not _indices.has(selected_id) and (initial or not previous.is_empty()):
		_focus_id=""
		for entry in locations:
			if entry.get("route_focus",false):_focus_id=str(entry.id);break
		if _focus_id.is_empty() and not locations.is_empty():_focus_id=str(locations[0].id)
	elif not selection.is_empty() and previous!=selection:
		_focus_id=selection
	if is_node_ready():
		_rebuild()

func set_available(value: bool) -> void:
	if available==value:return
	available=value
	if is_node_ready():_sync_visible()
func _rebuild() -> void:
	_sky.visible=background==null
	_backdrop.texture=background
	_foreground.visible=background==null and not locations.is_empty()
	empty.visible=locations.is_empty() and background==null
	_arrange()

func _arrange() -> void:
	if _backdrop==null:return
	_sky.size=size
	_backdrop.position=Vector2.ZERO;_backdrop.size=size
	_foreground.size=size;_landscape.set_shader_parameter("extent",size);_mist.set_shader_parameter("extent",size)
	map_rect=Rect2(Vector2.ZERO,size.max(Vector2.ONE))
	if background!=null:
		var factor:=minf(size.x/background.get_width(),size.y/background.get_height())
		var extent:=background.get_size()*factor;map_rect=Rect2((size-extent)*.5,extent)
		_backdrop.position=map_rect.position;_backdrop.size=map_rect.size
	world_width=maxf(size.x,MARGIN*2+maxi(0,locations.size()-1)*STEP+120) if scrolling_route else size.x
	scroll_offset=clampf(scroll_offset,0,max_scroll())
	_landscape.set_shader_parameter("camera_x",scroll_offset)
	_mist.set_shader_parameter("camera_x",scroll_offset)
	_sync_visible()
	if size.x>120 and not _focus_id.is_empty():
		var target:=_focus_id;_focus_id=""
		ensure_location_visible(target,_center_focus)

func max_scroll() -> float:
	return maxf(0,world_width-size.x)
func set_scroll_offset(value: float) -> void:
	var next:=clampf(value,0,max_scroll())
	if is_equal_approx(next,scroll_offset):return
	_route_moved_at = Time.get_ticks_msec()
	scroll_offset=next;_landscape.set_shader_parameter("camera_x",scroll_offset)
	_mist.set_shader_parameter("camera_x",scroll_offset)
	_sync_visible()
func marker_size() -> Vector2:
	var width:=(66.0 if size.y<210 else 128.0) if scrolling_route else clampf(minf(size.x*.205,size.y*.43),76,128)
	return Vector2(width,width*224.0/256.0+34)
func route_point(index: int) -> Vector2:
	if not scrolling_route:
		var point: Vector2=locations[index].get("position",Vector2(.5,.5))
		return map_rect.position+point.clamp(Vector2.ZERO,Vector2.ONE)*map_rect.size
	var foot_y := Marker.NATIVE_FOOT.y * Marker.artwork_scale(marker_size().x)
	var margin:=minf(12,maxf(0,(size.y-marker_size().y)*.5))
	var top:=foot_y+margin
	var bottom:=maxf(top,size.y-(marker_size().y-foot_y)-margin)
	return Vector2(MARGIN+index*STEP,lerpf(top,bottom,lerpf(.25,.80,FOLDS[index%FOLDS.size()])))
func screen_point(index: int) -> Vector2:
	return route_point(index)-Vector2(scroll_offset,0)

func visible_indices(padding:=1) -> Vector2i:
	if locations.is_empty():return Vector2i(0,-1)
	if not scrolling_route:return Vector2i(0,locations.size()-1)
	var first:=floori((scroll_offset-MARGIN)/STEP)-padding
	var last:=ceili((scroll_offset+size.x-MARGIN)/STEP)+padding
	return Vector2i(clampi(first,0,locations.size()-1),clampi(last,0,locations.size()-1))
func set_outline_selection(id: String) -> void:
	if _outline_selection == id:
		return
	_outline_selection = id
	for marker in markers:
		marker.outline_selected = marker.entry.get("id", "") == id

func marker_for(id: String) -> Button:
	for marker in markers:
		if str(marker.get_meta("location_id",""))==id:return marker
	return null
func ensure_location_visible(id: String,center:=false, smooth:=false) -> void:
	if not scrolling_route or not _indices.has(id):return
	var index:=int(_indices[id]);var x:=route_point(index).x
	var width:=marker_size().x
	var target := scroll_offset
	if center:target = x-size.x*.5
	elif x-width*.5<scroll_offset+12:target = x-width*.5-12
	elif x+width*.5>scroll_offset+size.x-12:target = x+width*.5-size.x+12
	else:return
	if smooth:
		glide_scroll_to(target, 0.36)
	else:
		_scroll_velocity = 0.0
		_cancel_smooth_scroll()
		set_scroll_offset(target)

func frontier_id() -> String:
	return _frontier_id

func is_location_centered(id: String) -> bool:
	if not scrolling_route or not _indices.has(id):
		return false
	var sx := screen_point(int(_indices[id])).x
	return sx >= size.x * 0.16 and sx <= size.x * 0.84

func regions_summary() -> Array[Dictionary]:
	var summary: Array[Dictionary] = []
	var by_region := {}
	for entry in locations:
		var r := int(entry.get("region_index", 0))
		if not by_region.has(r):
			var info := {
				"region_index": r,
				"region_name": str(entry.get("region_name", "")),
				"total": 0,
				"cleared": 0,
				"unlocked": false,
				"first_id": str(entry.get("id", "")),
			}
			by_region[r] = info
			summary.append(info)
		var item: Dictionary = by_region[r]
		item["total"] = int(item["total"]) + 1
		if bool(entry.get("cleared", false)):
			item["cleared"] = int(item["cleared"]) + 1
		if bool(entry.get("unlocked", entry.get("available", false))):
			item["unlocked"] = true
	return summary

func scroll_to_region(region_index: int, smooth: bool = false) -> void:
	if not scrolling_route or locations.is_empty():
		return
	for i in locations.size():
		if int(locations[i].get("region_index", -1)) == region_index:
			var target := route_point(i).x - MARGIN * 0.85
			if smooth:
				glide_scroll_to(target, 0.38)
			else:
				_scroll_velocity = 0.0
				_cancel_smooth_scroll()
				set_scroll_offset(target)
			return

func _sync_visible() -> void:
	if _backdrop==null:return
	_frontier_id = ""
	for loc in locations:
		if bool(loc.get("unlocked", loc.get("available", false))) and not bool(loc.get("cleared", false)):
			_frontier_id = str(loc.get("id", ""))
			break
	var focus_index := int(_indices.get(selected_id, -1))
	_landscape.set_shader_parameter("focus_active", 1.0 if focus_index >= 0 else 0.0)
	if focus_index >= 0:
		_landscape.set_shader_parameter("focus_point", screen_point(focus_index) / size.max(Vector2.ONE))
	if scrolling_route and not locations.is_empty():
		var center := clampf((scroll_offset + size.x * .5 - MARGIN) / STEP, 0, locations.size() - 1)
		var left: Color = locations[floori(center)].get("region_color", Color("829682"))
		var right: Color = locations[ceili(center)].get("region_color", left)
		_landscape.set_shader_parameter("region_tint", left.lerp(right, smoothstep(0, 1, fmod(center, 1.0))))
		var chapter := str(locations[roundi(center)].get("region_name", ""))
		if chapter != chapter_name:
			chapter_name = chapter
			chapter_changed.emit(chapter_name)
		var centered := is_location_centered(_frontier_id)
		if centered != _last_frontier_centered:
			_last_frontier_centered = centered
			frontier_centered_changed.emit(centered)
	var range_indices:=visible_indices()
	var wanted: Array[int]=[]
	for i in range(range_indices.x,range_indices.y+1):wanted.append(i)
	# Retain a pressed control through a data refresh, even at a viewport edge.
	for marker in markers:
		var id:=str(marker.get_meta("location_id",""))
		if marker.interaction_held and _indices.has(id) and not wanted.has(int(_indices[id])):wanted.append(int(_indices[id]))
	wanted.sort()
	var wanted_ids: Dictionary={}
	for i in wanted:wanted_ids[str(locations[i].id)]=true
	var existing: Dictionary={}
	for marker in markers:
		var id:=str(marker.get_meta("location_id",""))
		if wanted_ids.has(id):existing[id]=marker
		else:
			# Cancel native press state before a pooled button receives a new ID.
			marker.disabled=true;marker.interaction_held=false;marker.hide();_spares.append(marker)
	var ordered: Array[Button]=[]
	for i in wanted:
		var entry: Dictionary=locations[i];var id:=str(entry.id)
		var marker: Button=existing.get(id)
		if marker==null:
			if not _spares.is_empty():marker=_spares.pop_back()
			else:
				marker=Marker.new();marker.z_index=1
				marker.set_meta("ui_allow_caption_trim",true)
				marker.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
				marker.pressed.connect(_select_marker.bind(marker))
				marker.double_clicked.connect(_quick_launch_marker.bind(marker))
				marker.focus_entered.connect(_focus_marker.bind(marker))
				add_child(marker)
				# GUI hit testing follows tree order. Keep new pins below the map controls.
				move_child(marker, _foreground.get_index())
		marker.set_meta("location_id",id);marker.set_meta("route_index",i)
		marker.entry=entry;marker.selected=id==selected_id;marker.ordinal=i+1
		marker.outline_selected = id == _outline_selection
		marker.frontier = (id == _frontier_id and not bool(entry.get("cleared", false)))
		UI.set_copy(marker, ("▶ " if marker.selected else "")+("✓ " if entry.get("cleared",false) else "")+str(entry.get("label",id)))
		marker.disabled=not available or not bool(entry.get("available",false))
		if not marker.interaction_held:marker.set_pressed_no_signal(marker.selected)
		marker.world_x = route_point(i).x
		marker.world_y = route_point(i).y
		var reg_idx: int = biomes.dominant(marker.world_x)
		var reg_info: Dictionary = biomes.region(reg_idx)
		marker.region_index = reg_idx
		marker.region_night = float(reg_info.get("night", 0.0))
		light_rig.register(marker.ink_material)
		marker.size=marker_size()
		marker.set_motion_enabled(motion_enabled)
		marker.set_environment_time(_clock)
		marker.refresh_art()
		var at: Vector2=screen_point(i)-marker.foot()
		if not scrolling_route:at=at.clamp(Vector2(4,4),(size-marker.size-Vector2(4,4)).max(Vector2(4,4)))
		marker.position=at.round();marker.show();ordered.append(marker)
	markers.assign(ordered)
	if _hover_position.is_finite():
		_update_marker_hover(_hover_position)
	# Pool size tracks viewport capacity, never the total number of stages.
	while _spares.size()>4:_spares.pop_back().queue_free()
	for i in markers.size():
		markers[i].focus_neighbor_left=markers[i-1].get_path() if i>0 else NodePath("")
		markers[i].focus_neighbor_right=markers[i+1].get_path() if i+1<markers.size() else NodePath("")
	queue_redraw()
	_ground_scenery.queue_redraw()
	_air_scenery.queue_redraw()
	if living_fx != null: living_fx.queue_redraw()
	leaves.queue_redraw();ground_aprons.queue_redraw();foundation_fringe.queue_redraw()
	light_rig.update(_clock,scroll_offset,markers,global_position)
	world.arrange()
	route_layout_changed.emit()

func _select_marker(marker: Button) -> void:
	if _dragged:return
	location_requested.emit(str(marker.get_meta("location_id","")))

func _quick_launch_marker(marker: Button) -> void:
	if _dragged or marker.disabled:
		return
	quick_launch_requested.emit(str(marker.get_meta("location_id","")))
func _focus_marker(marker: Button) -> void:
	if not _pointer_down:ensure_location_visible(str(marker.get_meta("location_id","")))
func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_clear_marker_hover()
		_finish_gesture()
	_sync_process()

func is_route_moving() -> bool:
	return is_visible_in_tree() and (
		(_pointer_down and _dragged) or Time.get_ticks_msec() - _route_moved_at < ROUTE_SETTLE_MS
	)

func _pointer_over_map(at: Vector2) -> bool:
	if not is_inside_tree() or not get_global_rect().has_point(at):
		return false
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null or hovered == self:
		return true
	return hovered is Button and markers.has(hovered)
func _clear_marker_hover() -> void:
	_hover_position = Vector2.INF
	for marker in markers:
		marker.set_pointer_inside(false)


func _update_marker_hover(position_in_viewport: Vector2) -> void:
	_hover_position = position_in_viewport
	var over_map := _pointer_over_map(position_in_viewport)
	for marker in markers:
		var local: Vector2 = marker.get_global_transform_with_canvas().affine_inverse() * position_in_viewport
		marker.set_pointer_inside(over_map and marker.visible and marker._has_point(local))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():return
	if event is InputEventMouseMotion:
		_update_marker_hover(event.position)
	if not scrolling_route:return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				if not _pointer_over_map(event.position):return
				_scroll_velocity = 0.0
				_cancel_smooth_scroll()
				_pointer_down=true;_dragged=false;_pointer_button=event.button_index
				_pointer_origin=event.position;_origin_scroll=scroll_offset
				_last_drag_x = event.position.x
				_last_drag_msec = Time.get_ticks_msec()
			elif _pointer_down and event.button_index==_pointer_button:
				_pointer_down=false
				if not _dragged or not motion_enabled or (Time.get_ticks_msec() - _last_drag_msec) > 150:
					_scroll_velocity = 0.0
				if not _dragged and _pointer_button == MOUSE_BUTTON_LEFT:
					if not _check_locked_marker_click(event.position):
						if not _point_hits_any_marker(event.position):
							blank_clicked.emit()
				# Leave mouse-up to the original button; suppress only its click.
				# Clearing after GUI dispatch prevents a drag from choosing a stage.
				_finish_gesture.call_deferred()
		elif event.pressed and _pointer_over_map(event.position):
			var direction:=0
			if event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_UP]:direction=-1
			elif event.button_index in [MOUSE_BUTTON_WHEEL_RIGHT, MOUSE_BUTTON_WHEEL_DOWN]:direction=1
			if direction!=0:
				_scroll_velocity = 0.0
				_cancel_smooth_scroll()
				var factor := absf(event.factor) if not is_zero_approx(event.factor) else 1.0
				set_scroll_offset(scroll_offset+direction*STEP*.6*factor)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pointer_down:
		var distance: Vector2=event.position-_pointer_origin
		if absf(distance.x)>DRAG_THRESHOLD:_dragged=true
		if _dragged:
			var now := Time.get_ticks_msec()
			var dt := maxf(0.008, float(now - _last_drag_msec) / 1000.0)
			var inst_vel: float = (_last_drag_x - float(event.position.x)) / dt
			_scroll_velocity = lerpf(_scroll_velocity, clampf(inst_vel, -2200.0, 2200.0), 0.45)
			_last_drag_x = float(event.position.x)
			_last_drag_msec = now
			set_scroll_offset(_origin_scroll-distance.x)
			get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture and _pointer_over_map(event.position):
		if absf(event.delta.x)>absf(event.delta.y):
			set_scroll_offset(scroll_offset+event.delta.x*38.0)
			get_viewport().set_input_as_handled()

func _finish_gesture() -> void:
	_pointer_down=false;_dragged=false;_pointer_button=MOUSE_BUTTON_NONE
	for marker in markers:
		marker.interaction_held=false
		marker.set_pressed_no_signal(marker.selected)
	_sync_visible()

func _point_hits_any_marker(global_pos: Vector2) -> bool:
	for marker in markers:
		if not marker.visible:
			continue
		var local: Vector2 = marker.get_global_transform_with_canvas().affine_inverse() * global_pos
		if marker._has_point(local):
			return true
	return false

func _check_locked_marker_click(global_pos: Vector2) -> bool:
	if not available:
		return false
	for marker in markers:
		if not marker.visible or not marker.disabled:
			continue
		var local: Vector2 = marker.get_global_transform_with_canvas().affine_inverse() * global_pos
		if marker._has_point(local):
			locked_preview_requested.emit(marker.entry.duplicate(true))
			return true
	return false
func _unhandled_key_input(event: InputEvent) -> void:
	if not scrolling_route or not is_visible_in_tree() or not event is InputEventKey or not event.pressed:return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus!=self and (focus==null or not is_ancestor_of(focus)):return
	if event.keycode in [KEY_HOME,KEY_END]:
		var index:=0 if event.keycode==KEY_HOME else locations.size()-1
		if index<0:return
		ensure_location_visible(str(locations[index].id),true)
		var marker:=marker_for(str(locations[index].id))
		if marker!=null:marker.grab_focus()
		get_viewport().set_input_as_handled()

func route_points(index: int) -> PackedVector2Array:
	var a:=screen_point(index-1)+Vector2(0,3)
	var b:=screen_point(index)+Vector2(0,3)
	var dx:=b.x-a.x
	var first:=a+Vector2(dx*.46,0)
	var second:=b-Vector2(dx*.46,0)
	var points:=PackedVector2Array()
	for i in range(25):
		var t:=float(i)/24.0;var s:=1.0-t
		points.append(a*s*s*s+first*3*s*s*t+second*3*s*t*t+b*t*t*t)
	return points

func _draw_terrain_road(points: PackedVector2Array, r_idx: int, night: float, active: bool, cleared: bool) -> void:
	var underside := PackedVector2Array()
	for point in points:
		underside.append(point + Vector2(0, 1.8))
	draw_polyline(underside, Color(0.08, 0.07, 0.10, 0.30 if night > 0.4 else 0.22), 4.8, false)

	match r_idx:
		3:
			# 苇泽：高脚木栈道（双侧木桁 + 横向木板 + 下探短木桩）
			draw_polyline(points, Color("5a4430cc"), 4.6, false)
			draw_polyline(points, Color("9a7954dd"), 2.4, false)
			for i in range(1, points.size() - 1, 2):
				var p := points[i]
				var dir := (points[i + 1] - points[i - 1]).normalized()
				var n := Vector2(-dir.y, dir.x)
				draw_line((p - n * 3.2).round(), (p + n * 3.2).round(), Color("4a3624dd"), 1.3)
				if i % 4 == 1:
					draw_line((p + Vector2(0, 2.0)).round(), (p + Vector2(0, 6.5)).round(), Color("3e2f20bb"), 1.2)
		4, 5:
			# 菌窟 / 晶洞：矿道枕木 + 双平行铁轨
			var rail_col := Color("6ec9bcdd") if r_idx == 4 else Color("82c4f6dd")
			var tie_col := Color("4a382bcc")
			for i in range(1, points.size() - 1, 2):
				var p := points[i]
				var dir := (points[i + 1] - points[i - 1]).normalized()
				var n := Vector2(-dir.y, dir.x)
				draw_line((p - n * 3.4).round(), (p + n * 3.4).round(), tie_col, 1.5)
			var rail_a := PackedVector2Array()
			var rail_b := PackedVector2Array()
			for i in points.size():
				var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
				var n := Vector2(-dir.y, dir.x)
				rail_a.append(points[i] - n * 1.4)
				rail_b.append(points[i] + n * 1.4)
			draw_polyline(rail_a, rail_col, 1.1, false)
			draw_polyline(rail_b, rail_col, 1.1, false)
		6, 7:
			# 霜林 / 雪岭：雪地踏径 + 朱顶木质引路桩
			draw_polyline(points, Color("c4d4e2bb"), 3.8, false)
			draw_polyline(points, Color("eef6fccc"), 1.8, false)
			for i in range(3, points.size() - 2, 5):
				var p := points[i].round()
				draw_rect(Rect2(p.x - 1.0, p.y - 6.0, 2.0, 6.0), Color("5e422ecc"))
				draw_rect(Rect2(p.x - 1.0, p.y - 7.0, 2.0, 2.0), Color("cc4434ee"))
		8, 9:
			# 岩谷 / 古垒：黑玄岩石道 + 铁柱与暖火缝光
			draw_polyline(points, Color("3c302ecc"), 4.2, false)
			draw_polyline(points, Color("7e665ecc"), 2.0, false)
			for i in range(2, points.size() - 1, 3):
				var p := points[i].round()
				draw_rect(Rect2(p.x - 1.0, p.y - 1.0, 2.0, 2.0), Color("f28b3c99"))
		1:
			# 秋原：打包黄土驿道 + 古道木桩
			draw_polyline(points, Color("d4b684aa"), 4.0, false)
			draw_polyline(points, Color("b88b5499"), 1.6, false)
			for i in range(4, points.size() - 2, 6):
				var p := points[i].round()
				draw_rect(Rect2(p.x - 1.0, p.y - 5.0, 2.0, 5.0), Color("6b492bcc"))
		_:
			# 风林 / 古迹：切石古参道（石畳）
			var base_col := Color("d6c8a8aa").lerp(Color("9aa9c4aa"), night * 0.78)
			var joint_col := Color("6a5c4688").lerp(Color("34446299"), night * 0.78)
			draw_polyline(points, base_col, 3.8, false)
			for i in range(1, points.size() - 1, 2):
				var p := points[i]
				var dir := (points[i + 1] - points[i - 1]).normalized()
				var n := Vector2(-dir.y, dir.x)
				draw_line((p - n * 2.0).round(), (p + n * 2.0).round(), joint_col, 1.0)

	# 选中关 / 已通关状态光效叠层（轻盈不遮掩地形路基）
	var active_col := Color("b84432cc").lerp(Color("f5c262dd"), night * 0.76)
	var clear_col := Color("c49c5688").lerp(Color("e2be7299"), night * 0.68)
	if active:
		for step in range(0, points.size() - 2, 2):
			draw_polyline(points.slice(step, step + 2), active_col, 2.0, false)
		for particle in range(3):
			var progress := fmod(_clock * .18 + float(particle) / 3.0, 1.0) * (points.size() - 1)
			var start := mini(int(progress), points.size() - 2)
			var at := points[start].lerp(points[start + 1], fmod(progress, 1.0)).round()
			draw_rect(Rect2(at - Vector2(1, 1), Vector2(3, 3)), Color("ffe69e"))
	elif cleared:
		draw_polyline(points, clear_col, 1.2, false)

func _draw() -> void:
	if locations.is_empty():return
	var interval:=visible_indices(2)
	for index in range(maxi(1,interval.x),interval.y+1):
		var points:=route_points(index)
		var destination: Dictionary = locations[index]
		var cleared := bool(destination.get("cleared", false))
		var active := str(destination.id) == selected_id
		var r_idx: int = biomes.dominant(route_point(index).x)
		var night := float(biomes.region(r_idx).get("night", 0.0))
		_draw_terrain_road(points, r_idx, night, active, cleared)
