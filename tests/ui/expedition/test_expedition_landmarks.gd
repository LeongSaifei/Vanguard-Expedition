extends SceneTree
## Native pointer coverage for the actual preparation flow, without a save file.
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const Provider=preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller=preload("res://scripts/controllers/expedition_controller.gd")
const Expedition=preload("res://scripts/models/expedition/expedition.gd")
var checks:=0
var failures:=0
var input_name:="keyboard" if DisplayServer.get_name()=="headless" else "native_mouse"
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if value:print("PASS: "+message)
	else:failures+=1;push_error("FAIL: "+message)
func frames(n: int=4) -> void:
	for i in n:await process_frame
func prepare_pointer(control: Control,activate:=true) -> Vector2:
	var parent:=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer:parent.ensure_control_visible(control)
		parent=parent.get_parent()
	if activate:
		control.get_window().grab_focus()
		await frames(5)
		if input_name=="native_mouse":await create_timer(.12).timeout
	# Read position after scrolling, focus and native resize have settled.
	var at:=control.get_global_rect().get_center()
	if input_name=="native_mouse":
		control.get_window().warp_mouse(at)
		if activate:await create_timer(.08).timeout
		var motion:=InputEventMouseMotion.new();motion.window_id=control.get_window().get_window_id();motion.position=at
		control.get_window().push_input(motion,true)
	return at
func press(control: Control,at: Vector2,down: bool) -> void:
	if input_name=="keyboard":
		control.grab_focus()
		var key:=InputEventKey.new();key.keycode=KEY_SPACE;key.pressed=down
		control.get_window().push_input(key)
	else:
		var event:=InputEventMouseButton.new();event.position=at;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down
		event.window_id=control.get_window().get_window_id();control.get_window().push_input(event,true)
func click(control: Control,activate:=true) -> void:
	var at:=await prepare_pointer(control,activate)
	press(control,at,true);press(control,at,false);await frames(1)
func destination(map: Control,index: int) -> Button:
	var id:=Expedition.stage_id_at(index)
	map.ensure_location_visible(id,true)
	return map.marker_for(id)
func run() -> void:
	var previous_mouse:=DisplayServer.mouse_get_position() if input_name=="native_mouse" else Vector2i.ZERO
	var game:=Game.instantiate();root.add_child(game)
	var model:=Model.new();model.state.camp=23;model.state.region=1;model.state.unlocked=1;model.state.party=["knight","ranger","cleric"]
	for member in model.state.roster:member.level=14
	for i in range(5,9):model.state.cleared.append(Expedition.stage_id_at(i))
	game.render(model.snapshot())
	var provider:=Provider.new(model);var page=game.expedition
	var controller:=Controller.new(page,game.floating_status);controller.bind_provider(provider)
	game._navigate("expedition");var window: Window=game.management_window;window.size=Vector2i(1920,1080)
	await frames(10)
	var map=page.map_view
	var before:=model.export_state()
	await click(destination(map, 8))
	check(provider.stage_index==8 and not page._selected_details.is_empty(),"clicking a cleared landmark prepares its destination")
	check(not provider.run.active(),"automatic destination selection never starts combat")
	var kinds: Array=[];var atlas_regions: Array=[]
	for i in range(5,10):
		var marker:=destination(map,i)
		kinds.append(marker.landmark_kind());atlas_regions.append(marker.illustration.texture.region)
	check(kinds==["outpost","pass","supply","camp","duel"] and atlas_regions[0]!=atlas_regions[4],"five stage types have distinct illustrated landmarks")
	check(map._foreground.mouse_filter==Control.MOUSE_FILTER_IGNORE and map.markers.all(func(m):return m.illustration.mouse_filter==Control.MOUSE_FILTER_IGNORE),"mist and landmark illustrations cannot intercept pointer input")
	var unique_art: Dictionary = {}
	var correct_binding := true
	var pixel_sampling := true
	for index in Expedition.total_stages():
		var candidate := destination(map, index)
		var definition: Dictionary = candidate.definitions[candidate.landmark_id()]
		correct_binding = correct_binding and str(definition.stage_id) == Expedition.stage_id_at(index % 50)
		correct_binding = correct_binding and candidate.landmark_id() == Expedition.stage_record(index).landmark
		check(map.biomes.dominant(map.route_point(index).x) == Expedition.region_of(index) % 10, "correct biome at %d" % index)
		unique_art[str(candidate.atlas_region())] = true
		pixel_sampling = pixel_sampling and (
			candidate.illustration.texture.get_size() == candidate.illustration.size
			and candidate.illustration.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)
	check(unique_art.size() == 50 and Expedition.total_stages() == 100, "each act uses the fifty landmark atlas cells")
	check(correct_binding, "recycled landmark controls retain each stage's exact art identity across chapters")
	check(pixel_sampling, "every landmark draws a size-matched pixel atlas tile")
	for extent in [32, 121]:
		var tile := UIIcons.texture_at("expedition/expedition_outpost", extent) as AtlasTexture
		var normals := UIIcons.landmark_normals(extent)
		check(tile.get_size() == Vector2.ONE * extent and normals.get_size() == tile.atlas.get_size(),
			"each landmark art grid has an equally sized normal atlas")
	var terrain=map.world.layers.valley_terrain.get_node("TrailTerrain")
	var grounded:=true
	for index in Expedition.total_stages():
		var foot: Vector2=map.route_point(index)
		grounded=grounded and absf(terrain.surface_y(foot.x)-foot.y)<.1
	check(grounded,"all landmark foundations meet the continuous walking surface across twenty regions")
	var world_sample: float=map.route_point(7).x+47
	var before_pan: float=terrain.surface_y(world_sample)
	map.set_scroll_offset(map.scroll_offset+37)
	check(is_equal_approx(before_pan,terrain.surface_y(world_sample)),"scrolling changes the camera without relocating terrain underneath a world position")
	var same_ecotones:=true
	for id in ["distant_ridges","valley_terrain"]:
		same_ecotones=same_ecotones and map.world.materials[id].get_shader_parameter("biome_edges")==map.biomes.edges
		same_ecotones = same_ecotones and map.world.materials[id].get_shader_parameter("biome_repeat") == map.biomes.repeat_at
	check(same_ecotones,"panorama and terrain receive identical world-space biome boundaries")
	var gateway: Button=destination(map,6)
	check(gateway._has_point(gateway.size*.5) and not gateway._has_point(gateway.art_rect.position+Vector2(.4,.4)), "open gateways keep clickable centers and transparent outside corners")
	check(map.world.layers.has("distant_ridges") and map.world.layers.has("valley_terrain") and map.world.layers.values().all(func(layer):return layer.mouse_filter == Control.MOUSE_FILTER_IGNORE), "panorama and terrain layers preserve map input")
	check(map.ground_aprons != null and map.foundation_fringe.front and map.leaves != null, "terrain foundations, front grass overlap and windborne leaves are separate scene layers")
	var numbered: Array = provider.map_presentation().locations.map(func(entry):return str(entry.label))
	check(numbered[0] == "第一关" and numbered[9] == "第十关" and numbered[14] == "第十五关" and numbered[49] == "第五十关" and numbered[50] == "第五十一关" and numbered[99] == "第一百关" and numbered.count("第一关") == 1, "stage captions number the complete route continuously across chapters")
	var selections: Array=[];page.stage_location_requested.connect(func(id):selections.append(id))
	for i in range(4):
		await click(destination(map,5+i))
		check(provider.stage_index==5+i,"pointer selects the actual %s destination"%kinds[i])
	var count:=selections.size()
	await click(destination(map,9))
	check(selections.size()==count and provider.stage_index==8,"locked shrine cannot emit or replace the prepared destination")
	if input_name == "native_mouse":
		var dragged_marker: Button = destination(map, 6)
		var start := await prepare_pointer(dragged_marker)
		var original_scroll: float = map.scroll_offset
		var original_selections := selections.size()
		press(dragged_marker, start, true)
		for step in range(1, 6):
			var movement := InputEventMouseMotion.new()
			movement.window_id = window.get_window_id()
			movement.position = start - Vector2(step * 20, 0)
			movement.button_mask = MOUSE_BUTTON_MASK_LEFT
			window.push_input(movement, true)
			await frames(1)
		press(dragged_marker, start - Vector2(100, 0), false)
		await frames()
		check(absf(map.scroll_offset - original_scroll - 100) < 1, "dragging a pixel landmark moves the actual management-window route")
		check(selections.size() == original_selections and not map._pointer_down, "a landmark drag releases cleanly without selecting another stage")
	var held: Button=destination(map,6)
	var at:=await prepare_pointer(held)
	var hit_rect:=held.get_global_rect();var identity:=held.get_instance_id()
	press(held,at,true)
	for i in range(3):
		var presentation:=provider.map_presentation();page.set_map(presentation.texture,presentation.locations,presentation.selected_id)
		map.set_available(true);game.render(model.snapshot());await frames(1)
	var retained: bool=is_instance_valid(held) and map.marker_for(Expedition.stage_id_at(6)).get_instance_id()==identity
	check(retained,"refresh during mouse-down preserves the original button and its input capture")
	if retained:press(held,at,false)
	await frames()
	check(provider.stage_index==6 and selections.size()==count+1,"releasing after map refresh dispatches exactly one stage selection")
	check(retained and held.get_global_rect()==hit_rect,"hover and selection keep the landmark hit target fixed")
	# The paper name strip is part of the same hit target, including its edges.
	if input_name=="native_mouse":
		at=held.global_position+Vector2(8,held.size.y-12)
		window.warp_mouse(at);await frames(3);press(held,at,true);press(held,at,false);await frames()
		check(selections.size()==count+2,"the edge of a landmark's name strip remains clickable")
	var selected_id: String=map.selected_id
	await click(page.roster_pill_button);await frames(8)
	check(page.dual_roster.visible and map.selected_id==selected_id,"team picker opens the dual roster without losing the prepared destination")
	page.close_dual_roster();await frames(4)
	check(page.visible and map.selected_id==selected_id,"closing the formation shelf preserves the prepared destination")
	# The portrait strip is retained for the legacy layout. Exercise it separately.
	var strip_visible: bool = page.party_panel.visible
	var island := page.party_panel.get_parent() as Control
	var island_visible := island.visible
	island.show()
	page.party_panel.show()
	await frames()
	var member_id: String=page.party_cards[0].member_id
	await click(page.party_cards[0]);await frames(5)
	check(game.active_page=="roster" and game.selected_hero==member_id,"portrait opens that exact party member")
	page.party_panel.visible = strip_visible
	island.visible = island_visible
	game._navigate("expedition");await frames(8)
	var lit_marker: Button = destination(map, 8)
	var foot_before: Vector2 = lit_marker.foot()
	preload("res://scripts/views/shared/widgets/ui_theme.gd").set_keyboard_focus_visible(true)
	lit_marker.grab_focus()
	await create_timer(.24).timeout
	check(lit_marker.emphasis > .9 and lit_marker.foot() == foot_before, "focus lights the landmark while its ground anchor stays fixed")
	check(not lit_marker.has_node("LandmarkShadow"), "landmarks have no separate dark projection behind the art")
	page.set_motion_enabled(false)
	var clock: float=map._clock;var shader_time: Variant=map._landscape.get_shader_parameter("clock_seconds")
	await create_timer(.15).timeout
	check(map._clock==clock and map._landscape.get_shader_parameter("clock_seconds")==shader_time,"reduced motion freezes the current cloud frame without jumping to time zero")
	check(not lit_marker.motion_enabled and is_zero_approx(lit_marker.press_amount), "reduced motion settles the active landmark's interaction effect")
	var camp_source: AnimatedTexture=game.camp_dock.foreground_scenery.get_node("Grass02").texture
	var was_paused:=camp_source.pause
	var frozen_far: Texture2D=map.world.far_nodes[0].texture
	await create_timer(.3).timeout
	check(map.world.far_nodes[0].texture == frozen_far and camp_source.pause == was_paused, "freezing expedition scenery never pauses the camp's shared animation resource")
	check(lit_marker.ink_material.get_shader_parameter("sun_direction") == map.light_rig.SUN and lit_marker.ink_material.get_shader_parameter("cloud_texture") == map.world.materials.valley_terrain.get_shader_parameter("cloud_texture"), "buildings and terrain receive the identical sun direction and cloud shadow texture")
	if input_name == "native_mouse":
		# Freeze the scene and compare the empty left edge of the button. A focus
		# rectangle used to paint this edge even though it contained no artwork.
		lit_marker.release_focus();await frames(3);await RenderingServer.frame_post_draw
		var unfocused := window.get_texture().get_image()
		var factor := Vector2(unfocused.get_size()) / window.get_visible_rect().size
		var edge := Rect2i((lit_marker.global_position + Vector2(1, 1)) * factor, Vector2(2, 30) * factor)
		lit_marker.grab_focus();await frames(3);await RenderingServer.frame_post_draw
		var focused := window.get_texture().get_image()
		check(unfocused.get_region(edge).get_data() == focused.get_region(edge).get_data(), "keyboard focus never draws a rectangular frame around the landmark")
	page.set_motion_enabled(true);await create_timer(.15).timeout
	check(map._clock>clock and map._mist.get_shader_parameter("clock_seconds")==map._landscape.get_shader_parameter("clock_seconds"),"background light and foreground mist resume on one animation clock")
	var starts: Array=[];page.start_requested.connect(func():starts.append(true))
	await click(page.start_button)
	check((page._departing or provider._deploying) and not provider.run.active(),
		"real pointer departure prepares the chosen map before combat")
	# Cached art can finish loading before the first frame. Returning to the map
	# then retains the deployment until the player explicitly cancels it.
	var already_deployed: bool = provider._deploying
	page.handle_back()
	if already_deployed:
		check(provider._deploying and not page.battle_running, "map navigation retains prepared deployment")
		page.focus_team(provider.team)
		await frames()
		var cancel: Button = page.battle_layer.map_button
		check(cancel.is_visible_in_tree() and not cancel.disabled, "deployment cancel is available")
		if input_name == "native_mouse":
			await click(cancel)
		else:
			# This artifact has FOCUS_NONE, so keyboard activation cannot target it.
			cancel.pressed.emit()
			await frames()
	var starts_after_cancel := starts.size()
	await create_timer(.25).timeout
	check(not page._departing and not provider._deploying and starts.size() == starts_after_cancel and not provider.run.active(),
		"closing preparation or deployment prevents a delayed battle start")
	Provider.Supplies.bind_stage(before, provider.team, Expedition.stage_id_at(6))
	check(model.export_state()==before,"map selection only binds supplies, cancellation does not consume them")
	starts.clear()
	window.size=Vector2i(1120,700);await frames(10)
	check(window.get_visible_rect().encloses(page.start_button.get_global_rect()),"minimum window keeps the primary button inside the visible viewport")
	await click(destination(map,5));await frames()
	check(provider.stage_index==5,"minimum scrolled layout still selects a landmark with real input")
	await click(page.start_button)
	if not page.battle_running:
		await click(page.start_button,false)
	var deadline:=Time.get_ticks_msec()+6000
	while not provider._deploying and Time.get_ticks_msec()<deadline:await process_frame
	if provider._deploying:
		await click(page.battle_layer.abort_button)
	check(starts.size()==1 and provider.run.active(),"minimum primary button starts exactly one battle even with a rapid second click")
	provider.abort_run();await frames()
	check(page.dashboard.visible and map.selected_id==Expedition.stage_id_at(5),"returning from battle restores the same illustrated route")
	controller.unbind_provider();game.free();await process_frame
	if input_name=="native_mouse":DisplayServer.warp_mouse(previous_mouse)
	print("LANDMARKS_RESULT input=%s checks=%d failures=%d"%[input_name,checks,failures]);quit(1 if failures else 0)
