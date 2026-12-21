extends RefCounted
## Per-session resources. Only the main thread creates controls.
const Secondary = preload("res://scripts/views/shared/shell/secondary_pages.gd")
const Catalog = preload("res://scripts/contracts/game_catalog_view.gd")
# Keep GDScript class initialization on the main thread. Loading these scripts
# first in a worker leaves orphan RefCounteds on Godot 4.7.2 at shutdown.
const PAGE_TYPES := [
	preload("res://scripts/views/shop_bag/shop_page.gd"),
	preload("res://scripts/views/shop_bag/bag_page.gd"),
	preload("res://scripts/views/forge/forge_page.gd"),
	preload("res://scripts/views/expedition/pvp_page.gd"),
	preload("res://scripts/views/camp/almanac/almanac_page.gd"),
	preload("res://scripts/views/codex/achievement_page.gd"),
]
const CARD_BUDGET_US := 1500
var pending: Array[String] = []
var done := {}
var _paths := {}
var _loading := ""
var _held := {}
var _slots: Array = []
var _index := 0
var _frames := 0
var _enabled := false
var _surface: SubViewport
var _sample: TextureRect
var _light: PointLight2D
var _next_draw := 0
var _sample_started := 0
var _groups: Array[String] = ["camp", "expedition", "pvp"]
var _shaders := {
	"camp": ["camp_sky", "camp_ground", "camp_overview", "camp_air", "paper_surface", "light"],
	"expedition": ["expedition_landscape", "expedition_panorama", "expedition_landmark", "expedition_mist", "expedition_camp_ground"],
	"pvp": ["actor", "atmosphere", "island_mass", "ground", "water", "surface", "foliage", "air", "glow"],
}


func attach(view: Control) -> void:
	if not view.defer_secondary_pages or DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	_enabled = true
	_paths = Secondary.SCENES.duplicate()
	done.achievements = true
	for key: String in ["forge", "shop", "bag", "pvp", "almanac"]:
		pending.append(key)
	for key: String in view.nav:
		view.nav[key].mouse_entered.connect(prioritize.bind(key))


func prioritize(key: String) -> void:
	if key in _groups:
		_groups.erase(key)
		_groups.push_front(key)
	if key in pending:
		pending.erase(key)
		pending.push_front(key)


func _collect(wait := false) -> void:
	if _loading.is_empty():
		return
	var path: String = _paths[_loading]
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not wait:
		return
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		var resource := ResourceLoader.load_threaded_get(path)
		if resource != null:
			_held[_loading] = resource
	done[_loading] = _held.has(_loading)
	_loading = ""


func _submit(view: Control) -> void:
	var key: String = pending.pop_front()
	if view.pages.has(key):
		done[key] = true
		return
	var path: String = _paths[key]
	if ResourceLoader.load_threaded_request(path) == OK:
		_loading = key
	else:
		done[key] = false


func _cards(view: Control) -> void:
	if not view.pages.has("achievements"):
		if view._services().pages.mount_page("achievements") == null:
			done.cards = false
		return
	var hall: Control = view.pages.achievements
	if not hall.latest.is_empty():
		_slots.clear()
		done.cards = true
		return
	if _slots.is_empty():
		_slots = Catalog.achievement_slots()
	var end := Time.get_ticks_usec() + CARD_BUDGET_US
	while _index < _slots.size():
		var row: Dictionary = _slots[_index]
		_index += 1
		if not hall.cards.has(row.id):
			hall._build_card(row)
		if Time.get_ticks_usec() >= end:
			return
	done.cards = true
	_slots.clear()


# Sample only shaders already resident. Never instantiate or navigate a live battle.
func _draw_sample(view: Control) -> void:
	if Time.get_ticks_msec() < _next_draw:
		return
	var group: String = _groups.front()
	var name: String = _shaders[group].pop_front()
	if _shaders[group].is_empty():
		_groups.pop_front()
	var folder := "battle" if group == "pvp" else group
	var path := "res://assets/%s/shaders/%s.gdshader" % [folder, name]
	if name == "paper_surface":
		path = "res://assets/ui/materials/paper_surface.gdshader"
	var material: ShaderMaterial
	if name != "light":
		var shader := ResourceLoader.get_cached_ref(path) as Shader
		if shader == null:
			return
		material = ShaderMaterial.new()
		material.shader = shader
	if _surface == null:
		_surface = SubViewport.new()
		_surface.size = Vector2i(8, 8)
		_surface.disable_3d = true
		view.get_tree().root.add_child(_surface)
		_sample = TextureRect.new()
		_sample.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_sample.texture = GradientTexture1D.new()
		_sample.size = Vector2(8, 8)
		_surface.add_child(_sample)
		_light = PointLight2D.new()
		_light.texture = GradientTexture2D.new()
		_light.position = Vector2(4, 4)
		_surface.add_child(_light)
	# The battle canvas uses the unlit variant. Compiling its lit counterpart
	# wastes hundreds of milliseconds on integrated graphics.
	_light.enabled = group != "pvp"
	_sample.material = material
	_surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	_sample_started = Time.get_ticks_msec()
	_next_draw = _sample_started + 550


func tick(view: Control) -> void:
	if not _enabled:
		return
	_collect()
	if _sample_started > 0:
		if Time.get_ticks_msec() - _sample_started > 180:
			_groups.clear()
		_sample_started = 0
	_frames += 1
	if _frames < 4 or view.presentation.is_empty() or view.modal.visible or view.window_mode.concealed:
		return
	if view.management_window.visible or view.expedition.battle_running:
		return
	if not done.has("actors"):
		var actors: Array[String] = []
		for visitor: Dictionary in view.presentation.get("camp_hub", {}).get("idle_heroes", []):
			actors.append(str(visitor.get("visual_id", "")))
		for member: Dictionary in view.presentation.get("members", {}).values():
			var id := str(member.get("hero", {}).get("visual_id", ""))
			if member.get("owned", false) and not id.is_empty() and not actors.has(id):
				actors.append(id)
			if actors.size() >= 10:
				break
		view.character_library.prewarm_async(actors)
		done.actors = true
		return
	if _loading.is_empty() and not pending.is_empty():
		_submit(view)
		return
	if done.get("achievements", false) and not done.has("cards"):
		_cards(view)
		return
	if pending.is_empty() and _loading.is_empty():
		if not _groups.is_empty():
			_draw_sample(view)
			return
		if is_instance_valid(_surface):
			_surface.queue_free()
		_enabled = false


func close() -> void:
	_enabled = false
	if is_instance_valid(_surface):
		_surface.queue_free()
	_collect(true)
	_held.clear()
	_slots.clear()
	pending.clear()
