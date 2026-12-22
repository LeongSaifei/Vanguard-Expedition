extends RefCounted
## Warms the map and sprite resources needed by one departure request.

const Specs = preload("res://scripts/views/expedition/expedition_page_specs.gd")
const Terrain = preload("res://scripts/battle_core/point_circle/terrain.gd")

enum Status { CANCELLED, REQUEST_FAILED, LOAD_FAILED, READY }


## Pre-builds a point-circle Terrain navigation graph off the main thread via WorkerService.
static func prewarm_terrain_async(workers: WorkerService, map_data: Dictionary, on_ready: Callable = Callable()) -> int:
	if workers == null or map_data.is_empty():
		return -1
	var copy := map_data.duplicate(true)
	return workers.submit(func() -> Terrain:
		var terrain := Terrain.new()
		terrain.configure(copy)
		terrain.prepare_navigation([Vector2(18.0, 18.0)])
		return terrain
	, on_ready, "expedition_terrain_prewarm")

class Result:
	var status := Status.CANCELLED
	var resources: Array[Resource] = []


static func paths_for(assets: Dictionary, characters: Dictionary, party: Array, enemies: Array) -> Array[String]:
	var paths: Array[String] = []
	for id in Specs.DEPARTURE_ART_IDS:
		var path := "res://" + str(assets.get(id, {}).get("atlas", ""))
		if ResourceLoader.exists(path) and not paths.has(path):
			paths.append(path)
	var visuals: Array = []
	for entry in party:
		visuals.append(entry.visual)
	visuals.append_array(enemies)
	for visual in visuals:
		var path: String = characters.get(visual, {}).get("resource", "")
		if not path.is_empty() and not paths.has(path):
			paths.append(path)
	return paths


## Resources stay retained by the caller through the synchronous start signal.
static func prepare(tree: SceneTree, paths: Array[String], is_current: Callable) -> Result:
	var result := Result.new()
	var pending: Array[String] = []
	var status := Status.READY
	for path in paths:
		var cached := ResourceLoader.get_cached_ref(path)
		if cached != null:
			result.resources.append(cached)
			continue
		if not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path) != OK:
			status = Status.REQUEST_FAILED
			break
		pending.append(path)

	# Collect every request we submitted, even when the player has moved on.
	while not pending.is_empty():
		for i in range(pending.size() - 1, -1, -1):
			var path := pending[i]
			var state := ResourceLoader.load_threaded_get_status(path)
			if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			pending.remove_at(i)
			var resource := ResourceLoader.load_threaded_get(path) if state != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else null
			if resource != null:
				result.resources.append(resource)
			elif status == Status.READY:
				status = Status.LOAD_FAILED
		if not pending.is_empty():
			await tree.process_frame
	if status != Status.READY and tree != null and tree.root != null:
		var svc := AppServices.of(tree.root)
		if svc != null and svc.logger != null:
			svc.logger.warn(&"expedition", "departure_preload_failed", {
				"status": status,
				"path_count": paths.size(),
			})
	if is_current.is_valid() and bool(is_current.call()):
		result.status = status
	return result


# Keep the prepared textures alive until the curtain hands control to the board.
static func enter(page: Control, token: int, _loaded: Result) -> void:
	if not page._is_departure_current(token) or not page.selection_valid or page.battle_running:
		return
	page.selection_valid = false
	page._refresh_buttons()
	page.start_requested.emit()
