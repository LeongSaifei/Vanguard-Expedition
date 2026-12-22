extends RefCounted
## Scene-backed management pages that can be mounted independently of the camp.
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const PageContract = preload("res://scripts/contracts/page_contract.gd")
const SCENES := {
	"shop": "res://scenes/ui/pages/shop_page.tscn",
	"almanac": "res://scenes/ui/pages/almanac_page.tscn",
	"forge": "res://scenes/ui/pages/forge_page.tscn",
	"bag": "res://scenes/ui/pages/bag_page.tscn",
	"pvp": "res://scenes/ui/pages/pvp_page.tscn",
}
const AUDIO_DOMAINS := {"forge": AudioService.DOMAIN_FORGE, "bag": AudioService.DOMAIN_SHOP, "shop": AudioService.DOMAIN_SHOP}


static func mount(view: Control, key: String) -> Control:
	var page := (load(SCENES[key]) as PackedScene).instantiate() as Control
	page.hide()
	view.pages.settings.get_parent().add_child(page)
	view.pages[key] = page
	view.refs.merge(Bindings.collect(page, "game_ref"), true)
	view._connect_scene_actions(page)
	match key:
		"forge": _bind_forge(view, page)
		"bag": _bind_bag(view, page)
		"pvp": _bind_pvp(view, page)
		"almanac": _bind_almanac(view, page)
		"shop": _bind_shop(view, page)
	return page


static func _bind_pvp(view: Control, page: Control) -> void:
	page.settings_requested.connect(view.facility_transition.link.bind(view, "settings", "account"))
	page.online_requested.connect(view.online_requested.emit)
	view.online_updated.connect(page.present_online)
	view.race_frame.connect(page.present_race_frame)
	if page.has_signal("npc_interact_requested"):
		page.npc_interact_requested.connect(func(npc_id: String, verb: String):
			if view.ui_audio != null:
				view.ui_audio.play("paper", -16.0)
			view._dispatch_npc_interact(npc_id, verb))
	if page.has_signal("npc_codex_requested"):
		page.npc_codex_requested.connect(func(npc_id: String):
			view.open_codex_entry("neighbors", npc_id))
	if page.has_signal("npc_veranda_requested"):
		page.npc_veranda_requested.connect(view._open_neighbor_from_dock)


static func _bind_forge(view: Control, page: Control) -> void:
	page.forge_action_requested.connect(func(act: String, payload: String):
		view.action_requested.emit(act, payload))
	if page.has_signal("bag_item_use_requested"):
		page.bag_item_use_requested.connect(func(item_id: String):
			view.action_requested.emit("bag_use", item_id))
	page.npc_interact_requested.connect(view._dispatch_npc_interact)
	page.npc_codex_requested.connect(func(npc_id: String):
		view.open_codex_entry("neighbors", npc_id))
	if page.has_signal("npc_veranda_requested"):
		page.npc_veranda_requested.connect(view._open_neighbor_from_dock)
	if page.has_signal("station_changed"):
		page.station_changed.connect(func(_st: String):
			view._sync_audio_context())
	page.camp_expand_requested.connect(func():
		view._navigate("camp", "", true)
		if view.pages.camp.has_method("open_drawer"):
			view.pages.camp.open_drawer("expansion"))
	if page.has_signal("camp_requested"):
		page.camp_requested.connect(func():
			view.facility_transition.link(view, "camp", "", false))


static func _bind_bag(view: Control, page: Control) -> void:
	page.bag_action_requested.connect(func(act: String, payload: String):
		if act == "bag_use" and payload == "weather_incense":
			var w_cat := PageContract.weather_category(view.camp_dock.conditions, view.camp_dock.weather.rates)
			view.action_requested.emit(act, "weather_incense@%s:1" % w_cat)
		else:
			view.action_requested.emit(act, payload))
	page.shop_requested.connect(func(tab: String):
		view._navigate("camp", "", true)
		if view.pages.has("camp") and view.pages.camp.has_method("open_shop_station"):
			view.pages.camp.open_shop_station(tab, true))
	page.forge_requested.connect(func(st_key: String):
		view._open_forge_station(st_key))
	if page.has_signal("expedition_requested"):
		page.expedition_requested.connect(func():
			view.facility_transition.link(view, "expedition", "map"))
	if page.has_signal("camp_lobby_requested"):
		page.camp_lobby_requested.connect(func():
			view._navigate("camp", "", true)
			if view.pages.has("camp") and view.pages.camp.has_method("open_drawer"):
				view.pages.camp.open_drawer("visitors"))
	if page.has_signal("neighbor_visit_requested"):
		page.neighbor_visit_requested.connect(view._open_neighbor_from_dock)
	if page.has_signal("item_codex_requested"):
		page.item_codex_requested.connect(view.open_codex_items)


static func _bind_almanac(view: Control, page: Control) -> void:
	page.calendar = view.camp_dock.calendar
	page.bind_window(view.refs.management_surface.get_node("WeatherSky"), view.refs.management_surface.get_node("CardRain"), view.refs.get("close_window"))
	if page.has_signal("page_turned"):
		page.page_turned.connect(func(kind: String):
			if view.ui_audio != null:
				view.ui_audio.play_almanac(kind))
	page.weather_preview_requested.connect(func(rates: Vector2, wind: float):
		if is_instance_valid(view.camp_dock.ambient_audio):
			view.camp_dock.ambient_audio.preview_weather(rates, wind))
	if page.has_signal("weather_prayer_toggled"):
		page.weather_prayer_toggled.connect(func(mode: String):
			if is_instance_valid(view.camp_dock) and view.camp_dock.has_method("set_weather_prayer"):
				view.camp_dock.set_weather_prayer(mode))
	page.codex_chronicle_requested.connect(view.open_codex_almanac)
	if page.has_signal("camp_jump_requested"):
		page.camp_jump_requested.connect(func(target: String):
			view._navigate("camp", "", true)
			if view.pages.has("camp"):
				if target == "caravan" and view.pages.camp.has_method("open_shop_station"):
					view.pages.camp.open_shop_station("caravan", true)
				elif view.pages.camp.has_method("open_drawer"):
					view.pages.camp.open_drawer("", true))


static func _bind_shop(view: Control, page: Control) -> void:
	page.bag_requested.connect(view.facility_transition.link.bind(view, "bag"))
	if view.pages.has("camp") and view.pages.camp.has_method("bind_shop_panel"):
		view.pages.camp.bind_shop_panel(page)
	page.shop_action_requested.connect(func(act: String, payload: String):
		view.action_requested.emit(act, payload))
	if page.has_signal("camp_requested"):
		page.camp_requested.connect(func():
			if view.pages.has("camp") and view.pages.camp.has_method("open_drawer"):
				view.pages.camp.open_drawer("")
			view.facility_transition.link(view, "camp", "", false))
	page.npc_interact_requested.connect(view._dispatch_npc_interact)
	page.npc_codex_requested.connect(func(npc_id: String):
		view.open_codex_entry("neighbors", npc_id))


static func bind_codex(view: Control, page: Control) -> void:
	page.roster_inspect_requested.connect(func(member_id: String):
		if view.class_member_requested.has_connections() and page.presentation.get("members", {}).get(member_id, {}).get("hero", {}).has("design_role"):
			view.class_member_requested.emit(member_id)
			return
		view.refs.search.clear()
		view._filter_roster(0)
		view._navigate("roster", "", true)
		view._select_hero(member_id))
	if page.has_signal("neighbor_visit_requested"):
		page.neighbor_visit_requested.connect(view._open_neighbor_from_dock)
	if page.has_signal("neighbor_divorce_requested"):
		page.neighbor_divorce_requested.connect(func(npc_id: String): view._dispatch_npc_interact(npc_id, "divorce"))
	if page.has_signal("expedition_stage_requested"):
		page.expedition_stage_requested.connect(func(stage_id: String):
			view._navigate("expedition", "map", true)
			if view.expedition != null and not view.expedition.battle_running and not stage_id.is_empty():
				view.expedition.stage_location_requested.emit(stage_id))
	if page.has_signal("bag_requested"):
		page.bag_requested.connect(func(item_id: String):
			view._navigate("bag", "", true)
			if view.pages.has("bag") and view.pages.bag.has_method("select_item_by_id") and not item_id.is_empty():
				view.pages.bag.select_item_by_id(item_id))
	if page.has_signal("shop_requested"):
		page.shop_requested.connect(func(tab: String):
			if view.pages.has("camp") and view.pages.camp.has_method("open_shop_station"):
				view._navigate("camp", "", true)
				view.pages.camp.open_shop_station(tab, true))
	if page.has_signal("forge_requested"):
		page.forge_requested.connect(func(st_key: String):
			view._open_forge_station(st_key))
	if page.has_signal("expedition_requested"):
		page.expedition_requested.connect(func():
			view.facility_transition.link(view, "expedition", "map"))
	if page.has_signal("camp_neighbor_requested"):
		page.camp_neighbor_requested.connect(func(npc_id: String):
			if not npc_id.is_empty():
				view._open_neighbor_from_dock(npc_id)
			else:
				view._navigate("camp", "", true))
	if page.has_signal("favorites_changed"):
		page.favorites_changed.connect(func(favs: Dictionary):
			view.codex_favorites = favs.duplicate(true)
			view._save_settings())
	if page.has_signal("almanac_showcase_requested"):
		page.almanac_showcase_requested.connect(view._replay_codex_almanac_showcase)
	if page.has_method("set_favorites") and not view.codex_favorites.is_empty():
		page.set_favorites(view.codex_favorites)
	if page.has_method("set_item_jumps"):
		page.set_item_jumps({"bag": true, "shop": true, "forge": true, "expedition": true, "camp": true})


static func _show_residence_detail(host: Control, animate_drawer: bool) -> void:
	var designed: bool = host.visual_members.get(host.selected_visual) == host.selected_hero and host.class_member_requested.has_connections()
	host._roster_drawer_pinned = not designed
	if host.pages.has("roster") and host.pages.roster.hall_stage != null:
		host.pages.roster.hall_stage.selected_visual = host.selected_visual
	host._services().pages.invalidate_page("roster")
	host._refresh()
	if host.pages.has("roster") and host.pages.roster.hall_stage != null:
		host.pages.roster.hall_stage.focus_visual(host.selected_visual, animate_drawer)
	if host.refs.has("roster_browser") and host.refs.roster_browser.has_method("set_drawer_open"):
		host.refs.roster_browser.set_drawer_open(not designed, animate_drawer)
	if designed:
		host.class_member_requested.emit(host.selected_hero)
