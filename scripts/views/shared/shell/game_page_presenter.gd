extends RefCounted
## Presents the persistent status surfaces shared by the management pages.

const FloatingReminders = preload("res://scripts/contracts/floating_reminders.gd")
const ForageContract = preload("res://scripts/contracts/camp_forage_contract.gd")
const GameText = preload("res://scripts/contracts/game_text.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")


## The battle layer has its own result and team signals. Keep the dock live
## without rebuilding the hidden roster, inventory and codex on the result frame.
static func page_context(view: Control) -> Dictionary:
	return {
		"camp_progress": view.camp_progress,
		"offline_reward": view.offline_reward,
		"restore_available": view.restore_available,
		"backup_info": view.backup_info,
		"save_status": view.save_status,
		"save_failed": view.save_failed,
	}


static func refresh_battle_settlement(view: Control) -> bool:
	if not view.management_window.visible or view.active_page != "expedition" or not view.expedition.battle_running:
		return false
	if view._domain_rev.is_empty() or not view._project_domains.is_valid():
		return false
	var projection: Dictionary = view._project_domains.call(["common", "achievements"])
	if projection.revisions.get("source") != view._domain_rev.get("source"):
		return false
	# Keep the old revision cursor until all shell domains have been consumed.
	view.presentation.merge(projection.snapshot, true)
	view._settlement_pending = true
	refresh_status(view)
	view._animate_resource_changes()
	return true


static func update_progress(view: Control, progress: Dictionary) -> void:
	if progress.has("smelt_progress") and view.active_page == "forge" and view.pages.has("forge"):
		var table: Control = view.pages.forge.smelt_table
		if table != null and table.is_visible_in_tree():
			table.update_smelt_progress(progress.smelt_left, progress.smelt_progress)
	view.camp_progress = progress.duplicate(true)
	view._sync_dock_progress()
	if view.window_mode.compact:
		view._update_floating()
	if view.refs.has("camp_progress") and view.management_window.visible and view.active_page == "camp":
		view.pages.camp.update_progress(view.camp_progress)


static func refresh_shell(view: Control) -> void:
	var projection := shell_projection(view)
	view.render_model_snapshot(projection.snapshot, projection.revisions)


## Follow the selected member across a change of form, even for duplicate recruits.
static func bind_character_forms(view: Control) -> void:
	var snapshot: Dictionary = view.presentation
	var mapped: Dictionary = snapshot.get("visual_members", {})
	if view._visual_catalog == snapshot.catalog and (mapped.is_empty() or mapped == view.visual_members):
		return
	view._visual_catalog = snapshot.catalog.duplicate(true)
	var current := str(view.selected_hero)
	var previous: Dictionary = view.visual_members
	var follow: bool = not current.is_empty() and previous.get(view.selected_visual, "") == current
	previous.clear()
	if not mapped.is_empty():
		previous.merge(mapped)
	else:
		for hero: Dictionary in snapshot.catalog:
			var visual := str(hero.get("visual_id", ""))
			if visual.begins_with("Humans/") and view.character_library.entries.has(visual):
				previous[visual] = str(hero.id)
	if follow:
		view.selected_visual = str(snapshot.members.get(current, {}).get("hero", {}).get("visual_id", ""))
	view.character_library.prewarm_party_from_snapshot(snapshot)


static func shell_projection(view: Control) -> Dictionary:
	var source: Callable = view._project_domains
	var since: Dictionary = view._domain_rev
	if since.is_empty() or source.get_argument_count() < 2:
		return source.call(view.SHELL_DOMAINS)
	var result: Dictionary = source.call(view.SHELL_DOMAINS, since)
	if result.revisions.get("source") == since.get("source"):
		result.snapshot = view.presentation.merged(result.snapshot, true)
	return result


static func bind_dock_signals(view: Control) -> void:
	if view.camp_dock.has_signal("storehouse_focus_requested"):
		view.camp_dock.storehouse_focus_requested.connect(open_storehouse_focus_from_dock.bind(view))
	if view.camp_dock.has_signal("festival_ritual_jump_requested"):
		view.camp_dock.festival_ritual_jump_requested.connect(open_festival_ritual_from_dock.bind(view))
	if view.camp_dock.has_signal("mute_toggle_requested"):
		view.camp_dock.mute_toggle_requested.connect(view._toggle_master_mute)
	if view.camp_dock.has_signal("ambient_only_toggle_requested"):
		view.camp_dock.ambient_only_toggle_requested.connect(toggle_ambient_only.bind(view))
	if view.camp_dock.has_signal("zen_mode_toggle_requested"):
		view.camp_dock.zen_mode_toggle_requested.connect(toggle_zen_mode.bind(view))
	if view.camp_dock.has_signal("forage_requested"):
		view.camp_dock.forage_requested.connect(func(action: String, payload: String):
			view.action_requested.emit(action, payload))
	if view.camp_dock.has_signal("companion_action_requested"):
		view.camp_dock.companion_action_requested.connect(handle_companion_action.bind(view))


static func toggle_ambient_only(view: Control) -> void:
	var audio = view._services().audio
	var cur_bgm: int = audio.get_bus_volume(AudioService.BUS_BGM)
	var is_amb_only: bool = view.master_volume > 0 and cur_bgm <= 0 and bool(view.camp_dock.ambient_audio_enabled)
	if is_amb_only:
		var restored: int = clampi(int(view._last_nonzero_bgm), 15, 100)
		audio.set_bus_volume(AudioService.BUS_BGM, restored)
		if view.refs.has("bgm_volume"):
			view.refs.bgm_volume.set_value_no_signal(float(restored))
		view.pages.settings.show_bgm_volume(restored)
	else:
		if cur_bgm > 0:
			view._last_nonzero_bgm = cur_bgm
		if view.master_volume <= 0:
			view.master_volume = clampi(int(view._last_nonzero_volume), 20, 100)
			if view.refs.has("master_volume"):
				view.refs.master_volume.set_value_no_signal(float(view.master_volume))
			view._apply_master_volume()
			view.pages.settings.show_volume(view.master_volume)
		if not bool(view.camp_dock.ambient_audio_enabled):
			view._apply_ambient_audio(true)
			if view.refs.has("ambient_audio"):
				view.refs.ambient_audio.set_pressed_no_signal(true)
		audio.set_bus_volume(AudioService.BUS_BGM, 0)
		if view.refs.has("bgm_volume"):
			view.refs.bgm_volume.set_value_no_signal(0.0)
		view.pages.settings.show_bgm_volume(0)
	sync_audio_ribbon_state(view)
	view._sync_audio_context()
	view._save_settings()


static func toggle_zen_mode(view: Control) -> void:
	if is_instance_valid(view.camp_dock) and view.camp_dock.has_method("set_zen_mode"):
		view.camp_dock.set_zen_mode(not bool(view.camp_dock.zen_mode))


static func sync_audio_ribbon_state(view: Control) -> void:
	if not is_instance_valid(view.camp_dock):
		return
	var audio = view._services().audio
	var amb_only: bool = view.master_volume > 0 and audio.get_bus_volume(AudioService.BUS_BGM) <= 0 and bool(view.camp_dock.ambient_audio_enabled)
	if view.camp_dock.has_method("set_ambient_only"):
		view.camp_dock.set_ambient_only(amb_only)


static func on_expedition_victory(view: Control, team: int, snapshot: Dictionary) -> void:
	if not is_instance_valid(view.camp_dock):
		return
	if view.camp_dock.has_method("trigger_milestone_celebration"):
		view.camp_dock.trigger_milestone_celebration("victory")
	if view.camp_dock.has_method("show_expedition_pulse"):
		var st_name := String(snapshot.get("stage_name", ""))
		if not st_name.is_empty():
			view.camp_dock.show_expedition_pulse(GameText.camp_ui("camp_forage.pulse.victory") % [Glossary.team_name(team), st_name])
	if view.camp_dock.has_method("trigger_companion_whisper"):
		view.camp_dock.trigger_companion_whisper("victory")


static func reminder_snapshot(view: Control) -> Dictionary:
	var snapshot: Dictionary = view.presentation
	if view._project_domains.is_valid() and not view._domain_rev.is_empty():
		var extra: Array = FloatingReminders.SNAPSHOT_DOMAINS.filter(func(domain): return domain not in view.SHELL_DOMAINS)
		if not extra.is_empty():
			var projection: Dictionary = view._project_domains.call(extra)
			snapshot = view.presentation.merged(projection.snapshot, true)
			if snapshot.has("bag_unseen_count"):
				snapshot.bag = {"unseen_count": snapshot.bag_unseen_count}
	return snapshot


static func open_storehouse_focus_from_dock(mat_id: String, view: Control) -> void:
	if view.modal.visible:
		return
	var entering_camp: bool = not view.management_window.visible or view.active_page != "camp"
	view._navigate("camp")
	if view.pages.has("camp") and view.pages.camp.has_method("open_store_focus"):
		view.pages.camp.open_store_focus(mat_id, entering_camp)
	elif view.pages.has("camp") and view.pages.camp.has_method("open_drawer"):
		view.pages.camp.open_drawer("store", entering_camp)


static func open_festival_ritual_from_dock(view: Control) -> void:
	if view.modal.visible:
		return
	var entering_camp: bool = not view.management_window.visible or view.active_page != "camp"
	view._navigate("camp")
	if view.pages.has("camp") and view.pages.camp.has_method("open_drawer"):
		view.pages.camp.open_drawer("", entering_camp)


static func refresh_status(view: Control) -> void:
	if view.presentation.has("game_seconds"):
		view.camp_dock.set_game_clock(float(view.presentation.get("game_seconds", 400.0)), view.presentation.get("camp_calendar", {}))
	view.camp_dock.queue_redraw()
	view.camp_dock.present_resources(view.presentation)
	view._sync_dock_progress()
	view._update_floating()
	var snapshot: Dictionary = reminder_snapshot(view)
	var defeated_teams := 0
	if is_instance_valid(view.camp_dock):
		for failed_flag in view.camp_dock._expedition_team_failed:
			if bool(failed_flag):
				defeated_teams += 1
	var hints := FloatingReminders.dock_signals(snapshot, defeated_teams)
	var hub: Dictionary = snapshot.get("camp_hub", {}) if snapshot.get("camp_hub") is Dictionary else {}
	var hub_event_ready := bool(hub.get("caravan_active", false)) or (bool(hub.get("ritual_active", false)) and not bool(hub.get("ritual_claimed", false)))
	if is_instance_valid(view.camp_dock):
		if view.camp_dock.has_method("set_dock_status_hints"):
			hints["hub_event_ready"] = hub_event_ready
			view.camp_dock.set_dock_status_hints(hints)
		elif view.camp_dock.has_method("set_facility_attentions"):
			view.camp_dock.set_facility_attentions(bool(hints.upgrade_ready), bool(hints.neighbor_ready), bool(hints.achievement_ready), hub_event_ready)
		if view.camp_dock.has_method("set_facility_whispers"):
			view.camp_dock.set_facility_whispers(_facility_whispers(snapshot, hints, view.camp_dock))
		if view.camp_dock.has_method("present_forage"):
			view.camp_dock.present_forage(snapshot.get("camp_forage", {}))
		if view.camp_dock.has_method("set_companion_state"):
			view.camp_dock.set_companion_state(resolve_companion_state(snapshot))
		sync_audio_ribbon_state(view)
	view._refresh_floating_reminders(snapshot)
	view._sync_camp_page_environment()
	view.camp_dock.set_headquarters_level(int(view.presentation.camp.level))
	var camp_lv := int(view.presentation.camp.level)
	var unlocked_ach := int(snapshot.get("achievements", {}).get("unlocked", 0))
	if view.camp_dock.has_method("set_growth_progress"):
		view.camp_dock.set_growth_progress(camp_lv, unlocked_ach)
	if view.pages.has("camp") and is_instance_valid(view.pages.camp) and view.pages.camp.has_method("set_growth_progress"):
		view.pages.camp.set_growth_progress(camp_lv, unlocked_ach)


static func _facility_whispers(snapshot: Dictionary, hints: Dictionary, dock: Control) -> Dictionary:
	var roster_count := int(snapshot.get("roster_count", 0))
	var roster_limit := maxi(1, int(snapshot.get("roster_limit", 4)))
	var enhance_ready := 0
	var members_dict: Dictionary = snapshot.get("members", {})
	for mid in members_dict:
		var mrow: Dictionary = members_dict[mid]
		var member_actions: Variant = mrow.get("actions", mrow.get("commands", {}))
		if bool(mrow.get("owned", false)) and member_actions is Dictionary and bool((member_actions.get("forge", {}) as Dictionary).get("ok", false)):
			enhance_ready += 1
	var camp_data: Dictionary = snapshot.get("camp", {})
	var camp_lv := int(camp_data.get("level", 1))
	var camp_whisper := ""
	if bool(hints.get("upgrade_ready", false)):
		camp_whisper = GameText.camp_ui("camp_dock.whisper.camp_upgrade") % (camp_lv + 1)
	else:
		var period := maxf(1.0, float(camp_data.get("period", 60.0)))
		var gold_hr := int(round(float(camp_data.get("gold_per_tick", 0)) * 3600.0 / period))
		camp_whisper = GameText.camp_ui("camp_dock.whisper.camp_yield") % dock.compact_amount(gold_hr)
	var ach: Dictionary = snapshot.get("achievements", {})
	var pending_ach := int(ach.get("pending_count", 0))
	var ach_whisper := (
		GameText.camp_ui("camp_dock.whisper.achievements_claim") % pending_ach
		if pending_ach > 0
		else GameText.camp_ui("camp_dock.whisper.achievements_count") % [int(ach.get("unlocked", 0)), int(ach.get("total", 0))]
	)
	var wins := int(snapshot.get("pvp_wins", 0))
	return {
		"roster": GameText.camp_ui("camp_dock.whisper.roster") % [roster_count, roster_limit],
		"forge": (GameText.camp_ui("camp_dock.whisper.forge_enhance") % enhance_ready) if enhance_ready > 0 else GameText.camp_ui("camp_dock.whisper.forge_idle"),
		"camp": camp_whisper,
		"achievements": ach_whisper,
		"pvp": (GameText.camp_ui("camp_dock.whisper.pvp_wins") % wins) if wins > 0 else GameText.camp_ui("camp_dock.whisper.pvp_idle"),
	}


static func bind_camp_signals(view: Control) -> void:
	var camp = view.pages.camp
	camp.lobby_refresh_requested.connect(func():
		var pref: String = camp.recruit_preference() if camp.has_method("recruit_preference") else ""
		view.action_requested.emit("lobby", pref))
	camp.recruit_requested.connect(func(id: String): view.action_requested.emit("recruit", id))
	camp.inspect_requested.connect(view._inspect_lobby_candidate)
	if camp.has_signal("npc_interact_requested"):
		camp.npc_interact_requested.connect(view._dispatch_npc_interact)
	if camp.has_signal("bag_item_use_requested"):
		camp.bag_item_use_requested.connect(func(item_id: String): view.action_requested.emit("bag_use", item_id))
	if camp.has_signal("npc_codex_requested"):
		camp.npc_codex_requested.connect(func(npc_id: String): view.open_codex_entry("neighbors", npc_id))
	if camp.has_signal("keepsake_toggle_requested"):
		camp.keepsake_toggle_requested.connect(func(ks_id: String): view.action_requested.emit("bag_equip_keepsake", ks_id))
	if camp.has_signal("npc_welcome_acknowledged"):
		camp.npc_welcome_acknowledged.connect(func(tier: int): view.action_requested.emit("npc_welcome_ack", str(tier)))
	if camp.has_signal("festival_ritual_requested"):
		camp.festival_ritual_requested.connect(func(occasion_id: String): view.action_requested.emit("camp_festival_ritual", occasion_id))
	if camp.has_signal("camp_decree_requested"):
		camp.camp_decree_requested.connect(func(decree_id: String): view.action_requested.emit("camp_decree", decree_id))
	if camp.has_signal("forge_smelt_requested"):
		camp.forge_smelt_requested.connect(func(mat_id: String):
			if mat_id == "metal":
				view._open_forge_station("inscriptions")
			else:
				view._open_forge_station("smelt", "", mat_id))
	if camp.has_signal("frontier_expedition_requested"):
		camp.frontier_expedition_requested.connect(func(region_idx: int = -1):
			view.facility_transition.link(view, "expedition", "map", false)
			if region_idx >= 0 and view.expedition != null and view.expedition.map_view != null and view.expedition.map_view.has_method("scroll_to_region"):
				view.expedition.map_view.scroll_to_region.call_deferred(region_idx, true)
			elif view.expedition != null and view.expedition.has_method("_jump_to_frontier"):
				view.expedition._jump_to_frontier.call_deferred())
	if camp.has_signal("bag_requested"):
		camp.bag_requested.connect(func(): view.facility_transition.link(view, "bag", "", false))
	if camp.has_signal("almanac_requested"):
		camp.almanac_requested.connect(func(): view.facility_transition.link(view, "almanac", "", false))


static func resolve_companion_state(snapshot: Dictionary) -> Dictionary:
	var npcs_dict: Dictionary = snapshot.get("camp_npcs", {}) if snapshot.get("camp_npcs") is Dictionary else {}
	var items: Array = npcs_dict.get("items", []) if npcs_dict.get("items") is Array else []
	var picked: Dictionary = {}
	var best_bond := -1
	var best_rom := -1
	for row_raw in items:
		if not (row_raw is Dictionary):
			continue
		var row: Dictionary = row_raw
		if not bool(row.get("unlocked", false)):
			continue
		if bool(row.get("is_spouse", false)):
			picked = row
			break
		var bl := int(row.get("bond_level", 0))
		if bl < 3:
			continue
		var b := int(row.get("bond", 0))
		var r := int(row.get("romance", 0))
		if b > best_bond or (b == best_bond and r > best_rom):
			best_bond = b
			best_rom = r
			picked = row
	if picked.is_empty():
		return {}
	var forage: Dictionary = snapshot.get("camp_forage", {}) if snapshot.get("camp_forage") is Dictionary else {}
	var pid := String(picked.get("id", ""))
	var gifted_map: Dictionary = forage.get("fish_gifted_day", {}) if forage.get("fish_gifted_day") is Dictionary else {}
	var already_gifted := int(gifted_map.get(pid, 0)) == int(forage.get("day", 1))
	var best_fish := "" if already_gifted else _pick_best_gift_fish(forage)
	return {
		"npc_id": pid,
		"npc_name": String(picked.get("name", "")),
		"is_spouse": bool(picked.get("is_spouse", false)),
		"spouse_gift_ready": bool(picked.get("spouse_gift_ready", false)),
		"bond_level": int(picked.get("bond_level", 0)),
		"has_gift_fish": not best_fish.is_empty(),
		"best_fish_id": best_fish,
	}


static func _pick_best_gift_fish(forage: Dictionary) -> String:
	var bag: Dictionary = forage.get("fish_bag", {}) if forage.get("fish_bag") is Dictionary else {}
	if bag.is_empty():
		return ""
	var locked: Array = forage.get("locked_fish", []) if forage.get("locked_fish") is Array else []
	var rank := {"common": 0, "uncommon": 1, "rare": 2, "epic": 3, "legendary": 4}
	var best_id := ""
	var best_score := -1
	for k in bag:
		var fid := String(k)
		if int(bag[k]) <= 0 or locked.has(fid):
			continue
		var def := ForageContract.fish_def(fid)
		if def.is_empty() or bool(def.get("is_coffer", false)):
			continue
		var r := int(rank.get(String(def.get("rarity", "common")), 0))
		var sc := 10 if r == 4 else (20 + r * 10)
		if sc > best_score:
			best_score = sc
			best_id = fid
	return best_id


static func handle_companion_action(verb: String, npc_id: String, view: Control) -> void:
	if npc_id.is_empty() or not is_instance_valid(view.camp_dock):
		return
	match verb:
		"pat":
			view.camp_dock.trigger_companion_whisper("pat")
			view.camp_dock.scenery_audio_requested.emit("wind_chime")
		"gift_fish":
			var badge = view.camp_dock.companion_badge
			var fid := String(badge.best_fish_id) if is_instance_valid(badge) else ""
			if not fid.is_empty():
				view.action_requested.emit("forage_gift_fish", "%s@%s" % [npc_id, fid])
				view.camp_dock.trigger_companion_whisper("pat")
				view.camp_dock.scenery_audio_requested.emit("festival_kagura_bell")
		"spouse_gift":
			view.action_requested.emit("npc_interact", "%s@spouse_gift" % npc_id)
		"visit":
			view._open_neighbor_from_dock(npc_id)
