extends RefCounted
## 图鉴 3.0 专项测试：模型、三级解锁、v6→v9 迁移、功绩阁成就联动、博物标本木匣 UI 与跨页联动。
const Data = preload("res://scripts/models/game_data.gd")
const Model = preload("res://scripts/models/game_model.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const CodexContract = preload("res://scripts/contracts/codex_contract.gd")
const Achievements = preload("res://scripts/models/achievements.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const ExpeditionController = preload("res://scripts/controllers/expedition_controller.gd")
const UiAudio = preload("res://scripts/views/shared/audio/ui_audio.gd")
const Game = preload("res://scenes/ui/game_view.tscn")

func run(tree: SceneTree, check: Callable) -> void:
	_test_model_and_migration(check)
	_test_audio_synthesis(check)
	await _test_ui_and_links(tree, check)


func _test_audio_synthesis(check: Callable) -> void:
	var samples := {
		"book_open": UiAudio._build_book_open(),
		"volume_turn": UiAudio._build_volume_turn(),
		"page_flip": UiAudio._build_page_flip(),
		"ink_brush": UiAudio._build_ink_brush(),
		"lantern_flick": UiAudio._build_lantern_flick(),
		"loupe_pick": UiAudio._build_loupe_pick(),
		"loupe_put": UiAudio._build_loupe_put(),
		"page_drag": UiAudio._build_page_drag(),
		"ribbon_pull": UiAudio._build_ribbon_pull(),
		"rubbing_dust": UiAudio._build_rubbing_dust(),
		"slip_slide": UiAudio._build_slip_slide(),
		"seal_dip": UiAudio._build_seal_dip(),
	}
	var all_valid := true
	for k in samples:
		var wav: AudioStreamWAV = samples[k]
		if wav == null or wav.data.is_empty():
			all_valid = false
	check.call(all_valid, "codex audio: all 12 procedural study-room Foley WAVs synthesize cleanly")
	var roster: Dictionary = preload("res://scripts/models/roster/character_names.gd").profiles()
	for id in roster:
		check.call(CodexContract.is_valid_sound(UiAudio.CharacterFoley.cue(id, "attack")), "codex: playable attack voice for " + id)
	var first := UiAudio.CharacterFoley.render("Humans/Ranger/Windrunner", "attack1")
	var second := UiAudio.CharacterFoley.render("Humans/Ranger/Windrunner", "attack2")
	var crossbow := UiAudio.CharacterFoley.render("Humans/Ranger/Ballista", "attack")
	check.call(first.data != second.data and first.data != crossbow.data, "audio: combo variation and another archer produce distinct PCM")
	var contract_audio_ok := true
	for kind in CodexContract.VALID_SOUNDS:
		if not UiAudio.CODEX_VOLUME_DB.has(kind) or not UiAudio.KNOWN_KINDS.has(kind):
			contract_audio_ok = false
	check.call(contract_audio_ok, "codex contract: every VALID_SOUNDS event is registered in UiAudio.CODEX_VOLUME_DB and KNOWN_KINDS")


func _test_model_and_migration(check: Callable) -> void:
	var playable_monsters := Codex.playable_monster_ids()
	var bosses := Codex.boss_monster_ids()
	var playable_humans := Codex.playable_human_ids()
	check.call(playable_monsters.size() == 50 and bosses.size() == 10 and playable_humans.size() == 5,
		"codex: catalog counts all 50 playable monsters (10 bosses + 40 regional regulars) and five base careers")

	var model := Model.new()
	var legacy := Model.new()
	legacy.state.erase("codex")
	var refreshes := []
	legacy.changed.connect(func(): refreshes.append(true))
	check.call(legacy.record_codex_encounter([""]).is_empty() and legacy.record_codex_defeat(["", ""]).is_empty()
		and not legacy.state.has("codex") and refreshes.is_empty(),
		"codex: empty encounter and defeat batches leave legacy state and notifications untouched")
	var snap := model.codex_snapshot()
	check.call(CodexContract.validate_snapshot(snap).is_empty(),
		"codex contract: fresh codex_snapshot passes strict schema and count invariants")
	check.call(int(snap.monsters_seen) == 0 and int(snap.monsters_defeated) == 0 and int(snap.monsters_total) == 50,
		"codex: fresh campaign starts with 0/50 monsters seen or defeated")
	check.call(int(snap.humans_recruited) == 3 and int(snap.humans_total) == 35 and not snap.has("unread_count"),
		"codex: starter roster members are recorded as recruited without unread state")

	var target := "Monsters/Swamp/Infiltrator"
	var newly_seen := model.record_codex_encounter([target])
	check.call(newly_seen == [target] and model.record_codex_encounter([target]).is_empty(),
		"codex: first encounter marks monster seen once")
	snap = model.codex_snapshot()
	check.call(bool(snap.monsters[target].seen) and not bool(snap.monsters[target].defeated),
		"codex: encountered monster is seenwithout prematurely recording a defeat")

	var newly_defeated := model.record_codex_defeat([target, target])
	check.call(newly_defeated == [target], "codex: first kill reports one newly defeated monster")
	snap = model.codex_snapshot()
	check.call(bool(snap.monsters[target].defeated) and int(snap.monsters[target].kills) == 2 and int(snap.monsters_defeated) == 1,
		"codex: defeat accumulates kills cleanly")

	var repeat_kills := model.record_codex_defeat([target, "", target])
	snap = model.codex_snapshot()
	check.call(repeat_kills.is_empty() and int(snap.monsters[target].kills) == 4,
		"codex: repeated defeats count each kill without re-registering the monster")

	model.record_codex_defeat(playable_monsters)
	check.call(model.state.achievements.has("codex_half") and model.state.achievements.has("codex_complete") and model.state.achievements.has("codex_boss_hunter"),
		"codex: defeating all 50 monsters and 10 bosses unlocks the codex achievements in the hall")

	model.state.metals = Data.METAL_CAP
	var blocked := model.availability("claim_codex_milestone", "codex_m_14")
	var before_claim := model.export_state()
	check.call(not blocked.ok and model.execute("claim_codex_milestone", "codex_m_14") == blocked and model.export_state() == before_claim,
		"codex: a full mithril stock leaves the completed milestone available for later collection")
	model.state.metals -= 1
	check.call(model.execute("claim_codex_milestone", "codex_m_14").ok and model.state.metals == Data.METAL_CAP
		and model.state.daily_logs == before_claim.daily_logs,
		"codex: collecting after freeing a slot pays the bounty without changing daily production")
	check.call(not model.execute("claim_codex_milestone", "codex_m_14").ok,
		"codex: collecting the same bounty again is rejected")

	var previous := model.export_state()
	previous.codex.monsters[target].unread = true
	var current := SaveStore.validate(previous)
	check.call(not current.is_empty() and int(current.codex.monsters[target].kills) == int(previous.codex.monsters[target].kills)
		and not current.codex.monsters[target].has("unread"),
		"codex save compatibility: legacy unread flags are discarded while kills remain")

	var legacy_v6 := Data.starting_state()
	legacy_v6.version = 6
	legacy_v6.erase("codex")
	legacy_v6.cleared = [Expedition.stage_id_at(0), Expedition.stage_id_at(4)]
	var migrated := SaveStore.validate(legacy_v6)
	check.call(not migrated.is_empty() and int(migrated.version) == SaveStore.CURRENT_VERSION,
		"codex: v6 save migrates cleanly to current version")
	check.call(bool(migrated.codex.monsters.get("Monsters/Swamp/Infiltrator", {}).get("defeated", false))
		and bool(migrated.codex.monsters.get("Monsters/Swamp/FungalGiant", {}).get("defeated", false)),
		"codex: v6 migration backfills defeated monsters and region bosses from cleared stages")
	var corrupt := Data.starting_state()
	corrupt.codex.claimed_milestones = ["nonexistent_milestone"]
	check.call(SaveStore.validate(corrupt).is_empty(),
		"codex: SaveStore rejects unknown milestone ids in codex state")

	var almanac: Dictionary = preload("res://scripts/models/roster/character_names.gd").profiles()
	var has_internal := false
	for entry in almanac.values():
		for value in entry.values():
			if str(value).contains("策划设定"):
				has_internal = true
	check.call(almanac.size() == 100 and not has_internal,
		"codex: all 100 almanac entries are polished without internal design prefixes")


func _test_ui_and_links(tree: SceneTree, check: Callable) -> void:
	var game := Game.instantiate()
	tree.root.add_child(game)
	var model := Model.new()
	model.record_codex_encounter(["Monsters/Undead/Scout", "Monsters/Swamp/Bomber"])
	model.record_codex_defeat(["Monsters/Swamp/Infiltrator"])
	game.render(model.snapshot())
	await tree.process_frame
	await tree.process_frame

	check.call(game.camp_dock.nav.has("codex") and game.codex_entry == game.camp_dock.nav.codex and game.codex_entry.get_node_or_null("PendingDot") == null,
		"codex ui: camp top bar exposes the Codex tab without an unread dot")
	check.call(game.pages.roster.get_node_or_null("Tabs") == null,
		"codex ui: legacy tiny monster toggle inside residence is hidden")

	var page = game._services().pages.mount_page("codex")
	var heard_sounds: Array[String] = []
	page.sound_requested.connect(func(kind: String): heard_sounds.append(kind))

	game._navigate("codex")
	game.management_window.size = Vector2i(1120, 700)
	await tree.process_frame
	await tree.process_frame
	check.call(heard_sounds.has("book_open"),
		"codex audio: navigating to codex emits book_open paper settle cue")
	check.call(page.visible and page.is_detail_open() and page.cards.size() == 50
		and page.gallery_grid.get_child_count() == 50 and page.upcoming_grid.get_child_count() == 0
		and page.gallery_grid.columns == 3 and not page.upcoming_section.visible,
		"codex ui: 1120x700 open-book spread opens in 3-col left directory + right monograph with all 50 playable monsters")
	check.call(page.tally_label.text == "1 / 50" and page.get_node_or_null("MilestoneDrawer") == null
		and page.find_child("JumpUnread", true, false) == null and page.find_child("ReturnToOrigin", true, false) == null,
		"codex ui: header shows collection tally without unread or return shortcuts")
	check.call(page.lineage_buttons.has("Abyssal") and page.lineage_buttons.has("Clockwork") and page.lineage_buttons.has("Inferno"),
		"codex ui: all 6 monster lineages including Abyssal and Clockwork are active in playable gallery")

	check.call(page.almanac_spread == null and page.regions_spread == null and page.items_spread == null,
		"codex opens the selected volume without constructing unopened spreads")
	var loaded_plates: int = page.cards.values().filter(func(card: Button): return card.habitat_rect != null and card.habitat_rect.texture != null).size()
	check.call(loaded_plates > 0 and loaded_plates < page.cards.size() and page.library._frames.is_empty(),
		"first viewport binds visible plates without loading full combat animations")
	var last_plate: Button = page.gallery_grid.get_child(-1)
	page.gallery_scroll.ensure_control_visible(last_plate)
	await tree.process_frame
	await tree.process_frame
	check.call(last_plate.habitat_rect.texture != null and last_plate.actor.visual_id == last_plate.entry_id,
		"scrolling to the last row binds the matching original portrait")
	page.gallery_scroll.scroll_vertical = 0
	await tree.process_frame
	await tree.process_frame

	var unseen_card = page.cards["Monsters/Swamp/FungalGiant"]
	var defeated_card = page.cards["Monsters/Swamp/Infiltrator"]
	check.call(unseen_card.habitat_rect.texture != null and unseen_card.actor.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and unseen_card.caption.text == "〇伍" and unseen_card.is_boss_entry and not unseen_card.state_tag.visible,
		"codex ui: unseen boss rubbing plate renders clean NEAREST silhouette with quiet kanji plate serial")
	check.call(defeated_card.caption.text == "潜沼鼠" and not defeated_card.state_tag.visible
		and (defeated_card.paper.get_theme_stylebox("panel") as StyleBoxFlat).border_width_top == 0,
		"codex ui: collected regular specimen plate is borderless, omits redundant badges, and keeps centered title")

	var read_events: Array = []
	game.action_requested.connect(func(action: String, id: String): read_events.append([action, id]))
	page.open_entry("monsters", "Monsters/Swamp/FungalGiant")
	await tree.process_frame
	await tree.process_frame
	check.call(page.is_detail_open() and page.gallery_scroll.visible and page.gallery_grid.columns == 3
		and not page.action_bar.visible and page.detail_name.text == "未知首领"
		and not _fact(page.detail_stats_block, "lore").is_empty() and _fact(page.detail_stats_block, "hp").is_empty()
		and not page.detail_monster_notes.visible and page.detail_page_label.text == "05 / 50",
		"codex ui: selecting unseen monster updates right monograph page with calm rubbing silhouette and concise clue")

	page.open_entry("monsters", "Monsters/Swamp/Bomber")
	await tree.process_frame
	check.call(_fact(page.detail_stats_block, "basic") == "远程"
		and _fact(page.detail_monster_notes, "race") == preload("res://data/expedition/race.json").data.tactics["96"].hint,
		"codex ui: a race variant is shown alongside the campaign skill for the corresponding monster")

	page.open_entry("monsters", "Monsters/Undead/Scout")
	await tree.process_frame
	check.call(page.action_bar.visible
		and _fact(page.detail_stats_block, "hp") == "随关卡变化" and not page.detail_story.visible
		and page.detail_monster_notes.visible and _fact(page.detail_monster_notes, "race").is_empty()
		and _fact(page.detail_stats_block, "basic") == "近战"
		and _fact(page.detail_stats_block, "trait") == "追咬伤员"
		and not _fact(page.detail_monster_notes, "effect").is_empty()
		and not _fact(page.detail_monster_notes, "counter").is_empty(),
		"codex ui: seen-only monster reveals sketch habitat, action chips and unboxed stats while sealing lore")

	page.open_entry("monsters", "Monsters/Swamp/Infiltrator")
	page.detail_margin_slip.set_open(true, false)
	await tree.process_frame
	await tree.process_frame
	var fact_grid := page.detail_stats_block.get_node("FactGrid") as GridContainer
	var first_fact := fact_grid.get_child(0) as Control
	var next_row_fact := fact_grid.get_child(fact_grid.columns) as Control if fact_grid.get_child_count() > fact_grid.columns else null
	check.call(next_row_fact != null and next_row_fact.position.y - first_fact.get_rect().end.y >= 18.0,
		"codex ui: multi-row facts inside pullable washi slip leave space for a horizontal rule")
	var bottom_rule := page.detail_stats_block.get_node_or_null("BottomRule") as ColorRect
	check.call(bottom_rule != null and bottom_rule.get_index() == page.detail_stats_block.get_child_count() - 1
		and is_equal_approx(bottom_rule.size.x, fact_grid.size.x)
		and page.detail_margin_slip.is_open,
		"codex ui: a full-width rule frames the fact table cleanly inside the translucent margin slip")
	page.detail_margin_slip.set_open(false, false)
	await tree.process_frame
	var infiltrator: Dictionary = preload("res://data/characters.json").data["Monsters/Swamp/Infiltrator"].profile
	check.call(page.detail_story.visible and page.detail_story.text == String(infiltrator.story)
		and _fact(page.detail_stats_block, "kills") == "1" and _fact(page.detail_stats_block, "role").is_empty()
		and _fact(page.detail_stats_block, "move") == String(infiltrator.skill_name) and fact_grid.columns == 5
		and _fact(page.detail_monster_notes, "effect") == String(infiltrator.effect)
		and _fact(page.detail_monster_notes, "counter") == String(infiltrator.counter)
		and _fact(page.detail_stats_block, "effect") == String(infiltrator.effect)
		and _fact(page.detail_stats_block, "counter") == String(infiltrator.counter)
		and page.find_child("DetailSubtitle", true, false) == null and page.find_child("QuoteBar", true, false) == null
		and page.action_chips.has("idle") and page.action_chips.has("attack"),
		"codex ui: defeated monster unlocks unboxed editorial lore and action chips")
	page._trigger_stage_demo()
	check.call(page.stage_actor.action != &"idle"
		and not page.detail_serial.visible and not page.detail_page_label.visible
		and page.detail_colophon_box.visible and page.detail_colophon_row.get_child_count() >= 2,
		"codex ui: stage tap triggers combat action, omits redundant player chrome, and mounts sighting stage colophon")
	check.call(heard_sounds.has("ema_blind_tap")
		and heard_sounds.has("actor:Monsters/Swamp/Infiltrator:" + String(page.stage_actor.action)),
		"codex audio: unseen rubbing emits ema_blind_tap, and stage demo emits martial echo")
	page._on_stage_demo_cycle_done()
	check.call(page.stage_actor.action == &"idle",
		"codex ui: one-shot stage demo gracefully returns to idle after completing a full cycle")
	page._flip_stage_facing()
	check.call(page.stage_actor.actor.flip_h,
		"codex ui: right-clicking stage smoothly flips character facing profile")
	page._trigger_stage_demo()
	var demo_act_before_tick: StringName = page.stage_actor.action
	game.render(model.snapshot())
	check.call(page.stage_actor.actor.flip_h and page.stage_actor.action == demo_act_before_tick,
		"codex ui: background model render tick preserves flipped facing and in-flight stage demo without resetting")
	page._on_stage_demo_cycle_done()
	page.cards["Monsters/Swamp/Infiltrator"].pressed.emit()
	check.call(page.stage_actor.action != &"idle",
		"codex ui: clicking the already-selected card triggers live stage demo directly")
	page._on_stage_demo_cycle_done()
	var before_wheel: String = page.active_detail_id
	var wheel_ev := InputEventMouseButton.new()
	wheel_ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_ev.pressed = true
	page._last_wheel_flip_ms = -10000
	page._on_right_page_wheel(wheel_ev)
	check.call(page.active_detail_id != before_wheel,
		"codex ui: debounced mouse wheel on right monograph smoothly flips to next entry")
	var before_step: String = page.active_detail_id
	page._step_detail(1)
	check.call(page.active_detail_id != before_step and page.is_detail_open(),
		"codex ui: stepping to the next entry flips the right monograph page smoothly")
	check.call(read_events.is_empty(),
		"codex ui: opening entries leaves game state untouched")

	check.call(not page.handle_escape() and page.is_detail_open(),
		"codex ui: Escape with no active search or origin yields cleanly while keeping open-book spread intact")
	await tree.process_frame
	check.call(page.gallery_grid.columns == 3,
		"codex ui: open-book left directory remains steady in 3 columns without jarring layout shifts")

	page.lineage_buttons["Swamp"].pressed.emit()
	await tree.process_frame
	check.call(page.cards["Monsters/Swamp/Infiltrator"].visible and not page.cards["Monsters/Undead/Scout"].visible
		and heard_sounds.has("ink_brush"),
		"codex ui: lineage brush-mark filter focuses cleanly on the selected lineage with ink_brush cue")
	page.lineage_buttons[""].pressed.emit()
	await tree.process_frame
	check.call(page.cards["Monsters/Undead/Scout"].visible,
		"codex ui: selecting 全部 restores all playable entries cleanly")
	page.volume_buttons["humans"].pressed.emit()
	await tree.process_frame
	check.call(page.playable_order.humans.size() == 5 and page.cards.size() == 7 and page.gallery_grid.get_child_count() == 0
		and not page.tally_label.visible and not page.upcoming_section.visible and not page.gallery_scroll.visible
		and page.lineage_buttons.is_empty() and not page.collection_filter_btn.is_visible_in_tree() and heard_sounds.has("volume_turn"),
		"codex ui: five profession cards branch into two specializations without a second gallery")
	var career_config: Dictionary = preload("res://data/progression/careers.json").data
	for job: String in career_config.classes:
		var root_card: Button = page.cards[career_config.forms[job]]
		root_card.pressed.emit()
		for choice: String in career_config.classes[job].branches:
			check.call(page.cards.has(career_config.forms[choice]), "codex has the branch " + choice)
		check.call(page.detail_career.has_node("Ability_basic") and page.detail_career.has_node("Ability_tech"),
			"codex: base card shows the profession's basic attack and technique")
		var areas: Array[Rect2] = []
		for tile: Button in page.career_directory.get_children():
			var rect := tile.get_global_rect()
			check.call(page.career_directory.get_global_rect().grow(1).encloses(rect) and tile.get("habitat_rect").texture != null,
				"codex: each career portrait is visible and has artwork")
			for prev in areas: check.call(not rect.intersects(prev), "codex career cards do not overlap")
			areas.append(rect)
	var hidden_form: String = career_config.forms["ranger.b"]
	var locked_card: Button = page.cards[hidden_form]
	locked_card.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(page.stage_frame.size.x <= page.right_page_host.size.x + 1,
		"codex: long abilities stay inside the right page, clear of the bookmarks")
	check.call(page.detail_career.has_node("Ability_passive") and page.detail_career.has_node("Ability_ult"),
		"codex: specialization shows its passive and ultimate even before recruitment")
	check.call(locked_card.get_meta("locked") and locked_card.get("actor").modulate.a < 0.6
		and page.active_detail_id == hidden_form and page.detail_story.visible, "grey cards still open their full preview")
	page.open_entry("humans", "Humans/Assassin/Shinobi")
	check.call(page.active_detail_id == hidden_form, "unassigned appearance is not accessible as a career")
	page.open_entry("humans", "Humans/Knight/Bulwark")
	await tree.process_frame
	check.call(heard_sounds.has("page_flip") and not _fact(page.detail_stats_block, "team").is_empty()
		and _fact(page.detail_stats_block, "status") == "已入队" and not page.detail_monster_notes.visible,
		"codex audio & facts: opening a recorded hero emits page_flip and shows the team in the table")
	var bulwark: Dictionary = preload("res://data/characters.json").data["Humans/Knight/Bulwark"].profile
	check.call(_fact(page.detail_stats_block, "role").is_empty()
		and _fact(page.detail_stats_block, "move") == String(bulwark.skill_name)
		and page.detail_story.visible and page.detail_story.text == String(bulwark.story),
		"codex ui: human entry shows its imported move and story without a role row or quotes around the narration")
	var squad := model.snapshot()
	check.call(squad.teams.size() == 1 and squad.teams[0].label == "主队", "codex ui: one active squad")
	squad.teams[0].ids = ["knight"]
	page.render(squad)
	check.call(_fact(page.detail_stats_block, "team") == "主队", "codex ui: active squad member")
	squad.teams[0].ids = []
	squad.party = []
	page.render(squad)
	check.call(_fact(page.detail_stats_block, "team") == GameText.codex_ui("codex_entry_presenter.refresh_colophon_for_entry.team_label"),
		"codex ui: reserve member after a preset change")
	page.render(model.snapshot())

	# Neighbor details remain masked until the first meeting.
	page.open_entry("neighbors", "pet_mikan")
	await tree.process_frame
	check.call(_fact(page.detail_stats_block, "personality").is_empty() and not page.detail_story.visible,
		"codex ui: neighbor personality and story stay hidden before meeting")
	model.execute("npc_interact", "pet_mikan@greet")
	game.render(model.snapshot())
	await tree.process_frame
	page.open_entry("neighbors", "pet_mikan")
	await tree.process_frame
	page._trigger_stage_demo()
	check.call(page.stage_npc_portrait.pixel_scale == 2.0 and page.cards["pet_mikan"].npc_portrait.pixel_scale == 2.0
		and page.stage_npc_portrait._react_timer > 0.0 and not _fact(page.detail_stats_block, "bond").is_empty(),
		"codex ui: neighbor volume renders crisp 28x36 sprites at unified 2x world scale, stage tap triggers react pose, and facts show current bond tier")
	var pet := preload("res://scripts/models/neighbors/camp_npcs.gd").npc_of("pet_mikan")
	check.call(_fact(page.detail_stats_block, "personality") == String(pet.personality)
		and page.detail_story.text == String(pet.bio) and not page.detail_story.text.contains(String(pet.bond_note)),
		"codex ui: meeting a neighbor reveals personality and biography but keeps the friendship note locked")

	# True relative proportion on right stage + constant scale during animation playback + normalized left cards
	var rat_id := "Monsters/Swamp/Infiltrator"
	var giant_id := "Monsters/Swamp/FungalGiant"
	page.open_entry("monsters", rat_id)
	await tree.process_frame
	var rat_card: Variant = page.cards[rat_id]
	check.call(not rat_card.actor.preserve_relative_size and rat_card.actor.keep_idle_scale,
		"codex ui: left specimen cards normalize thumbnails while locking scale to idle")
	var rat_scale: Vector2 = page.stage_actor.actor.scale
	var rat_world_factor: float = rat_scale.y * page.library.pixel_density(rat_id)
	var rat_rendered_h: float = page.library.bounds(rat_id, page.library.default_action(rat_id)).size.y * rat_scale.y
	var rat_scale_locked := true
	for act_key in page.action_chips:
		page._play_stage_action(String(act_key), false)
		if not page.stage_actor.actor.scale.is_equal_approx(rat_scale):
			rat_scale_locked = false
	page.open_entry("monsters", giant_id)
	await tree.process_frame
	var giant_scale: Vector2 = page.stage_actor.actor.scale
	var giant_world_factor: float = giant_scale.y * page.library.pixel_density(giant_id)
	var giant_rendered_h: float = page.library.bounds(giant_id, page.library.default_action(giant_id)).size.y * giant_scale.y
	var giant_scale_locked := true
	for act_key in page.action_chips:
		page._play_stage_action(String(act_key), false)
		if not page.stage_actor.actor.scale.is_equal_approx(giant_scale):
			giant_scale_locked = false
	check.call(page.stage_actor.preserve_relative_size and page.stage_actor.keep_idle_scale
		and is_equal_approx(rat_world_factor, giant_world_factor) and giant_rendered_h > rat_rendered_h * 2.5,
		"codex ui: right stage renders monsters at true relative world scale (FungalGiant > 2.5x Infiltrator height)")
	check.call(rat_scale_locked and giant_scale_locked,
		"codex ui: right stage keeps actor scale 100% constant across all combat and skill animations without shrinking")
	page.open_entry("humans", "Humans/Knight/Bulwark")
	await tree.process_frame
	var hero_scale: Vector2 = page.stage_actor.actor.scale
	var hero_world_factor: float = hero_scale.y * page.library.pixel_density("Humans/Knight/Bulwark")
	var hero_scale_locked := true
	for act_key in page.action_chips:
		page._play_stage_action(String(act_key), false)
		if not page.stage_actor.actor.scale.is_equal_approx(hero_scale):
			hero_scale_locked = false
	check.call(is_equal_approx(hero_world_factor, 2.0) and hero_scale_locked,
		"codex ui: right stage renders the Bulwark hero at its 2x gallery scale and locks scale across all actions")

	# Exercise the original art in the stage without registering another career.
	page.active_detail_id = "Humans/Samurai/Executioner"
	page._refresh_detail()
	await tree.process_frame
	var all_strikes := true
	for action in ["attack1", "attack2", "attack3", "attack4"]:
		all_strikes = all_strikes and page.action_chips.has(action) and page._stage_cycle_actions.has(action)
	check.call(all_strikes, "codex ui: all four strikes are selectable and in the stage cycle")
	page.action_chips.attack4.pressed.emit()
	check.call(page.stage_actor.action == &"attack4" and page.stage_projectile._shot.is_empty(),
		"codex ui: melee previews play without launching a shot")
	page.open_entry("humans", "Humans/Ranger/Falconer")
	await tree.process_frame
	var ProjectileArt = load("res://scripts/battle_art/projectile_art.gd")
	page.action_chips.attack_bow.pressed.emit()
	var shot: Control = page.stage_projectile
	check.call(shot._shot.style == "arrow" and shot._age < 0.0, "codex ui: bow uses its battle art and waits for release")
	page.stage_actor.actor.set_frame_and_progress(ProjectileArt.contact_frame("Humans/Ranger/Falconer", &"attack_bow"), 0.0)
	check.call(shot._age == 0.0 and shot._impact.x > shot.size.x - 12.0, "codex ui: shot launches at release toward right edge")
	page._on_stage_demo_cycle_done()
	shot._process(0.31)
	check.call(page.stage_actor.action == &"idle" and not shot._shot.is_empty() and heard_sounds.has("arrow_hit"),
		"codex ui: the shot reaches the edge with its own sound after the actor returns to idle")
	page._flip_stage_facing()
	page.action_chips.attack.pressed.emit()
	page.stage_actor.actor.set_frame_and_progress(ProjectileArt.contact_frame("Humans/Ranger/Falconer", &"attack"), 0.0)
	check.call(shot._shot.style == "talon" and shot._impact.x < 12.0, "codex ui: falcon variant follows the mirrored facing")
	page.active_detail_id = "Humans/Assassin/Shinobi"
	page._refresh_detail()
	await tree.process_frame
	check.call(shot._shot.is_empty(), "codex ui: turning the page clears the previous specimen's shot")
	page.action_chips.shurikenthrow.pressed.emit()
	check.call(shot._shot.style == "shuriken" and shot._shot.has("flight"),
		"codex ui: a projectile skill excluded from basic combat still previews its own art")
	page.set_motion_enabled(false)
	check.call(shot._age >= shot.FLIGHT_SECONDS and not shot.is_processing(),
		"codex ui: reduced motion shows static edge contact without animating the shot")
	page.hide()
	check.call(shot._shot.is_empty() and not shot.is_processing(),
		"codex ui: hiding the book clears the effect and stops processing")
	page.show()
	page.set_motion_enabled(true)

	# 岁时卷（纯净五目左目右鉴：16 天象 · 5 稀世 · 8 锋面 · 24 节气 4×6 · 12 节庆 = 65 枚）
	var AlmanacCatalog = load("res://scripts/models/codex/codex_almanac_catalog.gd")
	var AlmanacArtHelper = load("res://scripts/views/codex/codex_almanac_art.gd")
	var entries: Array[Dictionary] = AlmanacCatalog.resolve_entries({})
	var all_stamps_ok := entries.size() == 65
	for entry in entries:
		for collected in [false, true]:
			entry.collected = collected
			var stamp: Texture2D = AlmanacArtHelper.entry_stamp_texture(entry)
			all_stamps_ok = all_stamps_ok and stamp != null and stamp.get_size() == Vector2(48, 48)
		if entry.category == AlmanacCatalog.CAT_TERMS:
			entry.active = true
			var current_stamp: Texture2D = AlmanacArtHelper.entry_stamp_texture(entry)
			all_stamps_ok = all_stamps_ok and current_stamp != null and current_stamp.get_size() == Vector2(48, 48)
	check.call(all_stamps_ok and AlmanacArtHelper.showcase_backdrop_texture("rainbow", 0, true).get_size() == Vector2(224, 98),
		"codex art: all 65 entries resolve the 48px stamp grid, including rare weathers and current solar terms")
	var mock_chronicle := {
		"phenomena": ["rainbow", "full_moon"],
		"spells": ["sakura_blizzard"],
		"terms": ["立春", "清明"],
		"occasions": ["new_year", "hanami"],
	}
	game.climate_chronicle = mock_chronicle.duplicate(true)
	page.set_climate_chronicle(mock_chronicle)
	page.set_current_climate({"solar_term_name": "立春", "spell_id": "sakura_blizzard", "occasion_id": ""}, ["rainbow"])
	page.open_almanac_chronicle("")
	await tree.process_frame
	check.call(page.active_volume == CodexContract.VOLUME_ALMANAC and page.almanac_spread.visible
		and page.almanac_spread.category_buttons.size() == 5
		and String(page.almanac_spread.category_buttons["spells"].get_meta("seal_whisper", "")) == "季候天气"
		and page.almanac_spread.category_active_dots.is_empty()
		and page.almanac_spread.find_child("JumpCurrentTerm", true, false) == null
		and page.almanac_spread.phenomena_grid.get_child_count() == 16
		and page.almanac_spread.tally_label.text == "7 / 65",
		"codex almanac 9.0: opens cleanly in restrained 5-seal layout with 季候天气 whisper, pure 7 / 65 tally, and no redundant red dots")
	page.almanac_spread.select_category("rare", false)
	await tree.process_frame
	check.call(page.almanac_spread.rare_list.visible and page.almanac_spread.rare_list.get_child_count() == 5,
		"codex almanac: Rare category displays all 5 multi-year rare weather plaques cleanly")
	page.almanac_spread.select_category("phenomena", false)
	await tree.process_frame
	check.call(_fact(page.almanac_spread.detail_facts, "status") == "当前"
		and not _fact(page.almanac_spread.detail_facts, "blessing").is_empty()
		and _fact(page.almanac_spread.detail_facts, "description").is_empty()
		and page.almanac_spread.lore_label.visible
		and page.almanac_spread.lore_label.text == AlmanacCatalog.ENTRY_STORIES["phenomena:rainbow"],
		"codex almanac: active weather shows its blessing in the table and the authored story below")
	page.almanac_spread.select_entry("phenomena:blood_moon", false)
	check.call(_fact(page.almanac_spread.detail_facts, "status") == "未遇见" and _fact(page.almanac_spread.detail_facts, "trigger").contains("十五")
		and _fact(page.almanac_spread.detail_facts, "blessing").is_empty() and not page.almanac_spread.lore_label.visible and not _fact(page.almanac_spread.detail_facts, "lore").is_empty(),
		"codex almanac 8.1: unseen entry reveals clear encounter trigger while keeping blessing & lore sealed until witnessed")
	page.almanac_spread.select_category("spells", false)
	await tree.process_frame
	check.call(page.almanac_spread.spells_list.visible and page.almanac_spread.spells_list.get_child_count() == 8,
		"codex almanac 8.1: Spells category displays all 8 multi-day seasonal weather fronts cleanly")
	page.almanac_spread.select_category("terms", false)
	await tree.process_frame
	check.call(page.almanac_spread.terms_rows_box.visible and page.almanac_spread.terms_rows_box.get_child_count() == 4
		and page.almanac_spread._tile_buttons.size() == 24 and page.almanac_spread.name_label.text == "立春"
		and _fact(page.almanac_spread.detail_facts, "status") == "当前",
		"codex almanac 8.1: Solar Terms renders 4 seasonal rows x 6 circular stamps (24 total, zero scroll) focusing active 立春")
	page.almanac_spread.select_category("occasions", false)
	await tree.process_frame
	check.call(page.almanac_spread.occasions_box.visible and page.almanac_spread.festivals_grid.get_child_count() == 8
		and page.almanac_spread.events_grid.get_child_count() == 4,
		"codex almanac 8.0: Occasions partitions 8 traditional festivals and 4 periodic camp events without scroll")
	page.almanac_spread.select_entry("occasions:caravan_market", false)
	check.call(page.almanac_spread.name_label.text == "集市", "codex uses the canonical camp event name")
	check.call(not page.handle_escape() and page.almanac_spread.active_category == "occasions",
		"codex almanac 8.0: Escape is left to the window from secondary climate categories")
	# Diff-guard + mouse wheel stepping + Space pulse + direct Almanac jump
	page.almanac_spread.select_category("phenomena", false)
	var first_ph_ref: Node = page.almanac_phenomena_grid.get_child(0)
	page.render(model.snapshot())
	check.call(page.almanac_phenomena_grid.get_child(0) == first_ph_ref,
		"codex almanac 8.0: unchanged background render preserves stamp nodes via diff-guard without rebuilding")
	var prev_key: String = page.almanac_spread.active_entry_key
	var alm_wheel := InputEventMouseButton.new()
	alm_wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	alm_wheel.pressed = true
	page.almanac_spread._last_wheel_ms = -10000
	page.almanac_spread._on_right_wheel(alm_wheel)
	check.call(page.almanac_spread.active_entry_key != prev_key,
		"codex almanac 8.0: debounced mouse wheel on right showcase steps smoothly to the next climate entry")
	page.almanac_spread.select_entry("phenomena:rainbow", false)
	page.almanac_spread.pulse_active_entry()
	check.call(page.almanac_spread.stage._pulse > 0.5,
		"codex almanac 8.0: clicking or pressing Space on a collected climate seal triggers showcase shimmer")
	check.call(page.almanac_spread.find_child("AlmanacDirectJump", true, false) == null, "almanac detail title has no calendar shortcut")

	# 地志卷 & 器物卷（Codex 7.0）：6 枚右缘织锦书签 + 41 件物品三阶图录 + 10 景地志版画
	check.call(page.volume_buttons.size() == 6 and page.volume_buttons.has(CodexContract.VOLUME_REGIONS)
		and page.volume_buttons.has(CodexContract.VOLUME_ITEMS),
		"codex ui: codex exposes 6 right-edge woven bookmark tabs including Items (器物) and Regions (地志)")
	page._select_volume(CodexContract.VOLUME_MONSTERS, false)
	var cycle_seq: Array[String] = [page.active_volume]
	for _ci in 6:
		var ev_e := InputEventKey.new()
		ev_e.keycode = KEY_E
		ev_e.pressed = true
		game._handle_input(ev_e, game.management_window)
		cycle_seq.append(page.active_volume)
	check.call(cycle_seq == ["monsters", "humans", "neighbors", "items", "regions", "almanac", "monsters"],
		"codex ui: pressing E cycles cleanly across all 6 volumes (monsters -> humans -> neighbors -> items -> regions -> almanac -> monsters)")
	var ev_q := InputEventKey.new()
	ev_q.keycode = KEY_Q
	ev_q.pressed = true
	game._handle_input(ev_q, game.management_window)
	check.call(page.active_volume == CodexContract.VOLUME_ALMANAC,
		"codex ui: pressing Q steps backward cleanly across all 6 volumes")

	# 器物卷（物品图鉴）全套断言：现役物品、32x32 图标、持有/曾得/未拥三阶、品类与拥有态筛选、跨页定位与防抖
	var ItemCatalog = load("res://scripts/models/codex/codex_item_catalog.gd")
	var ItemIcons = load("res://scripts/views/shared/icons/item_icons.gd")
	var all_item_icons_ok: bool = (ItemCatalog.total_count() == preload("res://scripts/models/workshop/bag_shop.gd").ITEMS.size() + 7)
	for item_spec in ItemCatalog.CATALOG:
		var itex: Texture2D = ItemIcons.texture(String(item_spec.icon_id))
		if itex == null or itex.get_size() != Vector2(32, 32):
			all_item_icons_ok = false
			break
	check.call(all_item_icons_ok,
		"codex items: all bag items and seven materials have 32x32 icons")
	var item_snap := model.snapshot()
	item_snap["wood"] = 120
	item_snap["bag"] = {
		"slots": [
			{"kind": "material", "id": "wood", "qty": 120, "sell_unit": 2},
			{"kind": "item", "id": "sandglass", "qty": 2, "sell_unit": 58},
			{"kind": "item", "id": "celadon_censer", "qty": 1, "sell_unit": 105},
			{"kind": "inscription", "id": "poise", "tier": 2, "owner_name": "铁卫"},
			{"kind": "oil", "id": "whetstone", "qty": 3},
		],
		"discovered": ["sandglass", "celadon_censer", "timber_bundle"],
		"seasonal_discovered_ids": ["sakura_mochi"],
	}
	var resolved_ids := {}
	for entry: Dictionary in ItemCatalog.resolve_entries(item_snap):
		resolved_ids[entry.id] = true
	var complete: bool = resolved_ids.size() == ItemCatalog.total_count()
	for material in ["wood", "iron", "hide", "dust", "ash", "amber", "metal"]:
		complete = complete and resolved_ids.has(material)
	for item: Dictionary in preload("res://scripts/models/workshop/bag_shop.gd").ITEMS:
		complete = complete and resolved_ids.has(item.id)
	check.call(complete and not ItemCatalog.CATEGORY_ORDER.has("gear"),
		"codex items: legacy slots cannot add obsolete items or an empty gear tab")
	page.render(item_snap)
	page.open_item_codex("item:sandglass")
	await tree.process_frame
	check.call(page.active_volume == CodexContract.VOLUME_ITEMS and page.items_spread.visible
		and page.items_spread.active_item_id == "sandglass" and page.items_spread.name_label.text == "加速沙漏"
		and _fact(page.items_spread.detail_facts, "status") == "已拥有",
		"codex items: open_item_codex focuses requested bag item with ownership in the fact table")
	page.items_spread.select_item("timber_bundle", false)
	check.call(_fact(page.items_spread.detail_facts, "status") == "曾拥有",
		"codex items: consumed item present in inventory.discovered renders as 曾拥有 instead of reverting to unowned")
	page.items_spread.select_item("gold_leaf_fan", false)
	check.call(_fact(page.items_spread.detail_facts, "status") == "未拥有" and not _fact(page.items_spread.detail_facts, "source").is_empty(),
		"codex items: unowned item renders as 未拥有 with clear acquisition source clue")
	page.items_spread._cycle_ownership_filter()
	var owned_only_count: int = page.items_spread._visible_entries.size()
	page.items_spread._cycle_ownership_filter()
	var unowned_only_count: int = page.items_spread._visible_entries.size()
	page.items_spread._cycle_ownership_filter()
	check.call(owned_only_count > 0 and unowned_only_count > 0 and owned_only_count + unowned_only_count == ItemCatalog.total_count(),
		"codex items: ownership filter cleanly partitions all catalog items into owned/collected and unowned subsets")
	page.items_spread.category_buttons["curios"].pressed.emit()
	var expected_curios: int = preload("res://scripts/models/workshop/bag_shop.gd").ITEMS.filter(func(it): return String((it as Dictionary).get("category", "")) == "curios").size()
	check.call(page.items_spread._visible_entries.size() == expected_curios and expected_curios >= 14,
		"codex items: category filter focuses cleanly on all %d curios" % expected_curios)
	page.items_spread.category_buttons["all"].pressed.emit()
	page.items_spread.select_item("sandglass", false)
	page.items_spread.pulse_active_item()
	check.call(page.items_spread._shimmer > 0.5,
		"codex items: clicking or pressing Space on an owned item triggers pedestal shimmer cleanly")
	var first_item_tile: Node = page.items_spread.items_grid.get_child(0)
	page.render(item_snap)
	check.call(page.items_spread.items_grid.get_child(0) == first_item_tile,
		"codex items: unchanged background render preserves item tiles via diff-guard without rebuilding")
	var RegionArt = load("res://scripts/views/codex/codex_region_art.gd")
	var all_regions_ok := true
	for ri in 10:
		var st_tex: Texture2D = RegionArt.stage_texture(ri, CodexContract.STATE_CLEARED, 0)
		var cd_tex: Texture2D = RegionArt.card_texture(ri, CodexContract.STATE_CLEARED)
		var un_tex: Texture2D = RegionArt.card_texture(ri, CodexContract.STATE_UNVISITED)
		if st_tex == null or cd_tex == null or un_tex == null or st_tex.get_size() != Vector2(224, 112) or cd_tex.get_size() != Vector2(120, 52):
			all_regions_ok = false
			break
	check.call(all_regions_ok,
		"codex art: all 10 bespoke 16-bit region woodblock landscapes (224x112 stage & 120x52 plate) render cleanly")
	var region_cleared: Array[String] = []
	for si in 5:
		region_cleared.append(Expedition.stage_id_at(si))
	model.state.cleared = region_cleared
	game.render(model.snapshot())
	page.volume_buttons[CodexContract.VOLUME_REGIONS].pressed.emit()
	await tree.process_frame
	check.call(page.active_volume == CodexContract.VOLUME_REGIONS and page.regions_spread.visible
		and page.regions_spread.plate_buttons.size() == 20 and page.regions_spread.tally_label.text == "1 / 20"
		and page.regions_spread.plate_buttons.filter(func(b: Button) -> bool: return b.visible).size() == 10
		and not page.habitat_stage.is_processing(),
		"codex ui: Regions volume renders 2x5 (10) region plates without scroll, derives cleared tally, and pauses hidden habitat processing")
	page.regions_spread.region_pages[1].pressed.emit()
	await tree.process_frame
	check.call(page.regions_spread.active_region == 10 and page.regions_spread.plate_buttons[10].visible
		and not page.regions_spread.plate_buttons[0].visible and page.regions_spread.region_art.region_index == 0,
		"codex ui: second act opens with the grove illustration")
	page.regions_spread.select_region(19, false)
	check.call(page.regions_spread.region_art.region_index == 9 and page.regions_spread.plate_buttons[19].visible
		and RegionArt.REGION_LORE.size() == Data.REGIONS.size(), "codex ui: last region has a plate, art and lore")
	page.regions_spread.region_pages[0].pressed.emit()
	page.regions_spread.pulse_active_region()
	check.call(page.regions_spread.region_art._pulse > 0.5,
		"codex ui: pulsing active visited/cleared region triggers breeze shimmer cleanly")
	page.regions_spread.select_region(0, false)
	await tree.process_frame
	check.call(page.regions_spread.name_label.text == String(Data.REGIONS[0].name)
		and _fact(page.regions_spread.detail_facts, "status") == "已通关" and page.regions_spread.stage_beads.visible
		and page.regions_spread.ecology_row.get_child_count() >= 3,
		"codex ui: cleared region displays full woodblock view, 已通关 seal, 5-stage bead track, and resident monster links")
	page.regions_spread.select_region(1, false)
	await tree.process_frame
	check.call(_fact(page.regions_spread.detail_facts, "status") == "探索中",
		"codex ui: region following a cleared region transitions to 探索中 visited tier automatically")
	page.regions_spread.select_region(4, false)
	await tree.process_frame
	check.call(page.regions_spread.name_label.text == "未探索地区" and not page.regions_spread.ecology_box.visible
		and not page.regions_spread.stage_beads.visible and not _fact(page.regions_spread.detail_facts, "clue").is_empty(),
		"codex ui: unvisited region hides region name and resident ecology behind cartographic ink rubbing")
	page.regions_spread.select_region(0, false)
	await tree.process_frame
	var eco_monster_btn: Button = null
	for ch in page.regions_spread.ecology_row.get_children():
		if ch is Button and String(ch.name).begins_with("RegionMonster_"):
			eco_monster_btn = ch
			break
	check.call(eco_monster_btn != null, "codex ui: region monograph exposes clickable resident monster colophon chips")
	if eco_monster_btn != null:
		eco_monster_btn.pressed.emit()
		await tree.process_frame
		check.call(page.active_volume == CodexContract.VOLUME_MONSTERS and page.is_detail_open(),
			"codex ui: clicking a region monster jumps to Monsters volume")
		check.call(not page.handle_escape() and page.active_volume == CodexContract.VOLUME_MONSTERS,
			"codex ui: jumping from a region does not add a back destination")
	page.regions_spread.expedition_btn.pressed.emit()
	await tree.process_frame
	check.call(game.active_page == "expedition" and not game.expedition.battle_running,
		"codex ui: clicking 远征 → on a region locates its expedition stage without auto-starting battle")
	game._navigate("codex")
	await tree.process_frame

	page.open_entry("monsters", "Monsters/Swamp/Infiltrator")
	await tree.process_frame
	var sighting_btn: Button = null
	for ch in page.detail_colophon_row.get_children():
		if ch is Button and String(ch.name).begins_with("SightingStage_"):
			sighting_btn = ch
			break
	check.call(sighting_btn != null and not sighting_btn.text.contains("→"), "codex ui: monster monograph exposes clickable expedition sighting stage chip")
	if sighting_btn != null:
		sighting_btn.pressed.emit()
		await tree.process_frame
		check.call(game.active_page == "expedition" and not game.expedition.battle_running,
			"codex ui: clicking sighting stage navigates to expedition map without auto-starting battle")

	game._navigate("roster")
	game._select_hero("knight")
	await tree.process_frame
	check.call(game.refs.roster_browser.identity_header.get_node_or_null("OpenHumanCodex") == null,
		"codex ui: residence header has no lore shortcut")
	game.open_codex_entry("humans", game.selected_visual)
	await tree.process_frame
	check.call(game.active_page == "codex" and page.active_volume == "humans" and page.active_detail_id == "Humans/Knight/Bulwark",
		"codex ui: codex entry navigation opens matching hero tray")
	check.call(not page.handle_escape(), "codex ui: direct entry has no source-page return")

	var provider := Provider.new(model)
	var controller := ExpeditionController.new(game.expedition, game.floating_status)
	controller.bind_provider(provider)
	game._navigate("expedition")
	game.management_window.size = Vector2i(1120, 700)
	provider.request_stage(Expedition.stage_id_at(0))
	await tree.process_frame
	await tree.process_frame
	check.call(game.expedition.enemy_preview_row.visible and game.expedition.enemy_preview_row.get_child_count() >= 2,
		"codex ui: expedition war-letter briefing displays clickable pixel enemy icons")
	var first_enemy_btn: Button = game.expedition.enemy_preview_row.get_child(1)
	first_enemy_btn.pressed.emit()
	await tree.process_frame
	check.call(game.active_page == "codex" and page.active_volume == "monsters" and page.is_detail_open(),
		"codex ui: clicking an expedition enemy icon jumps to monster tray")

	game._navigate("expedition")
	game.expedition.set_battle({"map": Expedition.map_of(0), "waves": 1, "wave": 0, "units": [], "elapsed": 10.0,
		"settlement": {"won": true, "gold": 10, "wood": 5, "metals": 0, "first_clear": true, "has_next": true,
			"codex_new": [{"id": "Monsters/Undead/Scout", "name": "骨翼蝠", "kind": "defeated"}]}})
	game.expedition.focus_team(0)
	await tree.process_frame
	var settle_btn: Button = game.expedition.battle_layer.settle_codex_button
	check.call(settle_btn.visible and (settle_btn.text.contains("骨翼蝠") or settle_btn.accessibility_name.contains("骨翼蝠")),
		"codex ui: battle settlement displays newly recorded codex monsters")
	game.expedition.battle_layer.settle_codex_button.pressed.emit()
	await tree.process_frame
	check.call(game.active_page == "codex" and page.active_detail_id == "Monsters/Undead/Scout",
		"codex ui: clicking the settlement codex notice opens that monster's inspection tray")
	controller.unbind_provider()

	page.close_detail()
	await tree.process_frame
	check.call(page.gallery_scroll.get_h_scroll_bar().max_value <= page.gallery_scroll.get_h_scroll_bar().page,
		"codex ui: 1120x700 specimen case stays cleanly within viewport width without horizontal overflow")

	# ── Codex 9.0「书斋博物志」案台材质、隐式拟物交互与零系统 Tooltip 全套核验 ──
	page.open_entry("monsters", "Monsters/Swamp/Infiltrator")
	await tree.process_frame
	check.call(page.desk_backdrop != null and page.desk_backdrop.texture != null
		and page.desk_backdrop.texture.get_size() == Vector2(560, 350)
		and page.desk_backdrop.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and page._desk_mat != null and page.detail_hanko_seal.visible and page.detail_summary_bar.visible,
		"codex v9: 560x350 NEAREST study desk shader, carved hanko seal, and iconic summary bar render cleanly")

	# 1) Desk Andon Lantern toggle + shader transition + lantern_flick audio
	var lit_before: bool = page.lantern_lit
	page.interactive_layer.toggle_lantern(true)
	check.call(page.lantern_lit != lit_before and heard_sounds.has("lantern_flick"),
		"codex v9: clicking upper-left desk andon lantern toggles candlelight mode with lantern_flick cue")
	page.interactive_layer.toggle_lantern(false)

	# 2) Brass Magnifying Loupe pickup, 4x specimen inspection (stage + left card + neighbor), and Escape put-down priority
	page.interactive_layer.set_loupe_active(true, true)
	var stage_center: Vector2 = page.stage_frame.get_global_rect().get_center() - page.global_position
	var loupe_info: Dictionary = page._inspect_under_loupe(stage_center)
	var card_center: Vector2 = page.cards["Monsters/Swamp/Infiltrator"].get_global_rect().get_center() - page.global_position
	var card_loupe_info: Dictionary = page._inspect_under_loupe(card_center)
	check.call(page.interactive_layer.loupe_active and heard_sounds.has("loupe_pick")
		and loupe_info.has("texture") and loupe_info["texture"] != null
		and card_loupe_info.has("texture") and card_loupe_info["texture"] != null,
		"codex v9: brass magnifying loupe resolves 4x NEAREST texture over both right stage and left-page cards")
	check.call(page.handle_escape() and not page.interactive_layer.loupe_active and heard_sounds.has("loupe_put"),
		"codex v9: Escape puts down the active brass loupe with loupe_put cue before closing the window")

	# 2b) Interactive bottom-right porcelain vermilion seal-paste box
	page.interactive_layer.trigger_seal_dip(true)
	check.call(heard_sounds.has("seal_dip"),
		"codex v9: tapping bottom-right porcelain vermilion seal box emits seal_dip cue and blooms hanko seal")

	# 2c) Neighbor 5-tier silk bond beads & 4x neighbor portrait loupe inspection
	page.open_entry("neighbors", "pet_mikan")
	await tree.process_frame
	var npc_stage_ctr: Vector2 = page.stage_frame.get_global_rect().get_center() - page.global_position
	var npc_loupe: Dictionary = page._inspect_under_loupe(npc_stage_ctr)
	check.call(page.neighbor_bond_bar.visible and npc_loupe.has("texture") and npc_loupe["texture"] != null,
		"codex v9: met neighbor shows 5-tier silk bond beads and resolves crisp 4x portrait texture under brass loupe")
	page.open_entry("monsters", "Monsters/Swamp/Infiltrator")
	await tree.process_frame
	check.call(not page.neighbor_bond_bar.visible,
		"codex v9: non-neighbor volumes hide the neighbor bond bead bar cleanly")

	# 3) Pullable translucent washi margin slip open, audio, Escape tuck, and page-turn auto-tuck
	page.detail_margin_slip.set_open(true, true)
	check.call(page.detail_margin_slip.is_open and heard_sounds.has("slip_slide"),
		"codex v9: pulling washi margin slip opens fact sheet smoothly with slip_slide cue")
	check.call(page.handle_escape() and not page.detail_margin_slip.is_open,
		"codex v9: Escape tucks an open margin slip before yielding to window close")
	page.detail_margin_slip.set_open(true, false)
	page.open_entry("monsters", "Monsters/Swamp/FungalGiant")
	await tree.process_frame
	check.call(not page.detail_margin_slip.is_open,
		"codex v9: turning the folio page automatically tucks any open margin slip")

	# 4) Unseen stone-rubbing ink dust reveal
	check.call(page.rubbing_overlay != null and page.rubbing_overlay.masked,
		"codex v9: unseen specimen activates stone-rubbing overlay on stage")
	page.rubbing_overlay.trigger_rub_burst(Vector2(140.0, 100.0), true)
	check.call(page.rubbing_overlay.reveal_level > 0.3 and heard_sounds.has("rubbing_dust"),
		"codex v9: brushing an unseen stone rubbing lifts ink-powder veil and emits rubbing_dust cue")

	# 5) Pullable crimson silk ribbon jump to featured entry
	var before_ribbon_id: String = page.active_detail_id
	page.interactive_layer.trigger_ribbon_pull(true)
	await tree.process_frame
	check.call(heard_sounds.has("ribbon_pull") and page.active_detail_id != before_ribbon_id,
		"codex v9: pulling the hanging crimson silk ribbon emits ribbon_pull and jumps to a featured entry")

	# 6) Zero native OS tooltips across entire CodexPage subtree
	var has_os_tooltip := false
	var stack: Array[Node] = [page]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control and not String((cur as Control).tooltip_text).is_empty():
			has_os_tooltip = true
			break
		for ch in cur.get_children():
			stack.append(ch)
	check.call(not has_os_tooltip,
		"codex v9: entire CodexPage subtree uses whisper-soft ink hover with zero native OS tooltip_text")

	# 7) Unified CodexContract.SPREAD_METHODS parity across all 3 dedicated spreads + CacheRegistry + ui_custom_feedback
	var spread_errs: Array[String] = []
	for sp: Control in page._all_spreads():
		spread_errs.append_array(CodexContract.validate_spread_interface(sp))
	check.call(page._all_spreads().size() == 3 and spread_errs.is_empty(),
		"codex v9: items, regions, and almanac spreads implement full CodexContract.SPREAD_METHODS (%s)" % str(spread_errs))
	var custom_fb_ok := (
		bool(page.curl_prev_btn.get_meta("ui_custom_feedback", false))
		and bool(page.curl_next_btn.get_meta("ui_custom_feedback", false))
		and bool(page.detail_margin_slip._ear_btn.get_meta("ui_custom_feedback", false))
		and bool(page.interactive_layer._lantern_btn.get_meta("ui_custom_feedback", false))
		and bool(page.interactive_layer._loupe_btn.get_meta("ui_custom_feedback", false))
		and bool(page.interactive_layer._seal_box_btn.get_meta("ui_custom_feedback", false))
	)
	check.call(custom_fb_ok and page._focus_ring() is StyleBox,
		"codex v9: custom-drawn buttons opt into ui_custom_feedback and use canonical UI.focus_ring()")
	var cache_reg := preload("res://scripts/services/cache_registry.gd")
	var desk_art_cls := preload("res://scripts/views/codex/codex_desk_art.gd")
	var codex_icons_cls := preload("res://scripts/views/codex/codex_icons.gd")

	# ── Codex 10.0「活态博物全书」跨卷互链、小物图标、camp/行囊双向直达、伴侣主面、快筛与藏书赏印 ──
	var trinket_icon_tex: Texture2D = codex_icons_cls.get_icon_16("trinkets", Color("2c231b"))
	var all_icon_tex: Texture2D = codex_icons_cls.get_icon_16("all", Color("2c231b"))
	check.call(codex_icons_cls.GLYPHS_16.has("trinkets") and trinket_icon_tex.get_image().get_data() != all_icon_tex.get_image().get_data(),
		"codex v10: trinkets filter seal renders a dedicated 16x16 glyph distinct from 'all'")

	# 8) Camp jump resolution for trinkets + Osuzu note & cross-volume links from Items -> Neighbors / Almanac + single-step back!
	game.open_codex_items("trinket_chipped_cat_bowl")
	await tree.process_frame
	check.call(page.active_volume == CodexContract.VOLUME_ITEMS
		and page.items_spread.active_item_id == "trinket_chipped_cat_bowl"
		and page.items_spread.jump_btn.visible
		and String(page.items_spread.jump_btn.get_meta("stamp_icon_id", "")) == "neighbors",
		"codex v10: camp-sourced trinket resolves camp jump stamp with neighbor teacup icon")
	var giver_btn: Node = page.items_spread.colophon_row.find_child("ItemGiver_innkeeper_osuzu", false, false)
	check.call(giver_btn is Button,
		"codex v10: trinket margin slip exposes clickable giver neighbor cross-volume chip")
	if giver_btn is Button:
		(giver_btn as Button).pressed.emit()
		await tree.process_frame
		check.call(page.active_volume == CodexContract.VOLUME_NEIGHBORS
			and page.active_detail_id == "innkeeper_osuzu"
			and page.back_volume_btn.visible,
			"codex v10: clicking trinket giver jumps to Neighbor volume and shows single-step back stamp")
		page.back_volume_btn.pressed.emit()
		await tree.process_frame
		check.call(page.active_volume == CodexContract.VOLUME_ITEMS
			and page.items_spread.active_item_id == "trinket_chipped_cat_bowl"
			and not page.back_volume_btn.visible,
			"codex v10: clicking back stamp returns cleanly to original volume & item")

	# 9) Almanac festival -> Items festival trinket cross-jump
	page.open_almanac_chronicle("occasions")
	await tree.process_frame
	page.almanac_spread.focus_occasion("hanami", false)
	await tree.process_frame
	var fest_trinket_btn: Node = page.almanac_spread.colophon_row.find_child("FestivalTrinket_trinket_fest_hanami", true, false)
	check.call(fest_trinket_btn is Button,
		"codex v10: almanac festival margin slip exposes clickable festival trinket chip with pixel icon")
	if fest_trinket_btn is Button:
		(fest_trinket_btn as Button).pressed.emit()
		await tree.process_frame
		check.call(page.active_volume == CodexContract.VOLUME_ITEMS
			and page.items_spread.active_item_id == "trinket_fest_hanami",
			"codex v10: clicking festival trinket chip in Almanac jumps directly to Items volume")

	# 10) Codex -> Bag exact item_id selection & Bag -> Codex reverse jump
	page.items_spread.focus_item("wood", false)
	await tree.process_frame
	page.items_spread.bag_requested.emit("wood")
	await tree.process_frame
	check.call(game.active_page == "bag" and game.pages.has("bag") and game.pages.bag.codex_jump_btn != null,
		"codex v10: Codex -> Bag jump routes to BagPage with reverse codex stamp mounted")
	if game.pages.has("bag") and game.pages.bag.codex_jump_btn != null:
		game.pages.bag.item_codex_requested.emit("trinket_crooked_iron_pony")
		await tree.process_frame
		check.call(game.active_page == "codex"
			and page.active_volume == CodexContract.VOLUME_ITEMS
			and page.items_spread.active_item_id == "trinket_crooked_iron_pony",
			"codex v10: Bag -> Codex reverse jump opens matching item in Items volume")

	# 11) Unified 3-state collection filter on Monsters/Neighbors + Seasonal desk token + Collector's '赏' chop
	page.open_entry("monsters", "Monsters/Swamp/Infiltrator")
	await tree.process_frame
	var all_order_n: int = page._current_order().size()
	page._cycle_collection_filter()
	var col_order_n: int = page._current_order().size()
	page._cycle_collection_filter()
	var uncol_order_n: int = page._current_order().size()
	page._cycle_collection_filter()
	check.call(col_order_n > 0 and uncol_order_n > 0 and col_order_n + uncol_order_n == all_order_n,
		"codex v10: 3-state collection filter cleanly partitions Monsters into collected + uncollected (all=%d col=%d uncol=%d)" % [all_order_n, col_order_n, uncol_order_n])

	var s0_tex: Texture2D = desk_art_cls.get_season_token_texture(0)
	var s2_tex: Texture2D = desk_art_cls.get_season_token_texture(2)
	check.call(s0_tex != null and s2_tex != null and s0_tex.get_image().get_data() != s2_tex.get_image().get_data(),
		"codex v10: seasonal desk still-life tokens render distinct 2x NEAREST textures across seasons")

	var fav_before: bool = page.is_current_favorite()
	page.interactive_layer.trigger_seal_dip(false)
	var fav_after: bool = page.is_current_favorite()
	page.interactive_layer.trigger_seal_dip(false)
	check.call(fav_after != fav_before and page.is_current_favorite() == fav_before,
		"codex v10: tapping bottom-right porcelain seal box toggles persistent collector's '赏' bookmark chop")

	# 12) Contract schema, 18px registered icon coverage (trinkets/keepsakes/festivals), & spine/bag layout clearance
	var item_entries: Array[Dictionary] = ItemCatalog.resolve_entries(model.snapshot())
	var item_schema_ok := not item_entries.is_empty()
	for row: Dictionary in item_entries:
		for req_k: String in CodexContract.ITEM_ROW_KEYS:
			if not row.has(req_k):
				item_schema_ok = false
				break
		if not item_schema_ok:
			break
	check.call(item_schema_ok,
		"codex v10: all %d CodexItemCatalog rows satisfy CodexContract.ITEM_ROW_KEYS schema" % item_entries.size())

	var CampNpcsCls := preload("res://scripts/models/neighbors/camp_npcs.gd")
	var UIIconsCls := preload("res://scripts/views/shared/icons/ui_icons.gd")
	var all_colophon_icons_ok := true
	for npc_row: Dictionary in CampNpcsCls.NPCS:
		var nid := String(npc_row.id)
		var sid := CampNpcsCls.Trinkets.signature_id_for(nid)
		if not sid.is_empty() and UIIconsCls.item_at(sid, 18) == null:
			all_colophon_icons_ok = false
		var ks_id := String(CampNpcsCls.Keepsakes.keepsake_of_npc(nid).get("id", ""))
		if not ks_id.is_empty() and UIIconsCls.texture_at(ItemIcons.id_for(ks_id), 18) == null:
			all_colophon_icons_ok = false
	for occ_id: String in ["new_year", "hanami", "tanabata", "summer_matsuri", "mid_autumn", "halloween", "winter_eve", "year_end"]:
		var ftid := CampNpcsCls.Trinkets.festival_item_for(occ_id)
		if not ftid.is_empty() and UIIconsCls.item_at(ftid, 18) == null:
			all_colophon_icons_ok = false
	check.call(all_colophon_icons_ok and UIIconsCls.texture_at("book", 16, &"dark") != null,
		"codex v10: all neighbor trinket/keepsake/festival 18px icons and BagPage 16px book icon resolve cleanly via UIIcons")

	var lp_rect: Rect2 = page.left_page_host.get_rect()
	var rp_rect: Rect2 = page.right_page_host.get_rect()
	var back_rect: Rect2 = page.back_volume_btn.get_rect()
	check.call(not back_rect.intersects(lp_rect) and not back_rect.intersects(rp_rect),
		"codex v10: single-step back stamp sits cleanly in top spine gutter without overlapping left or right page content")

	# ── Batch F regressions (#45 Almanac forage journal sync & overlay, #60 Items empty-filter right-page reset) ──
	var f45_snap := model.snapshot()
	f45_snap["camp_forage"] = {
		"caught_count": 3, "fish_total": 28, "wood_count": 2, "wood_total": 5,
		"caught_species": {"crucian": 1, "carp": 1, "ayu": 1},
		"collected_woods": {"pinecone": 1, "acorn": 1},
	}
	page.open_almanac_chronicle("phenomena")
	await tree.process_frame
	page.render(f45_snap)
	await tree.process_frame
	var alm_sp = page.almanac_spread
	var strip45_ok: bool = alm_sp.forage_strip_btn.text.contains("3/28") and alm_sp.forage_strip_btn.text.contains("2/5") \
		and not alm_sp.forage_detail_label.text.strip_edges().is_empty()
	alm_sp.forage_strip_btn.pressed.emit()
	await tree.process_frame
	var fbox45: PanelContainer = alm_sp.forage_detail_box
	var fstyle45 := fbox45.get_theme_stylebox("panel")
	var lp45_r := Rect2(alm_sp.left_page.position, alm_sp.left_page.size)
	var fbox45_r := Rect2(fbox45.position, fbox45.size)
	check.call(strip45_ok and fbox45.visible and fbox45.get_parent() != alm_sp.left_page
		and fstyle45 is StyleBoxFlat and (fstyle45 as StyleBoxFlat).border_width_left == 0
		and alm_sp.forage_detail_scroll != null and lp45_r.grow(1.0).encloses(fbox45_r),
		"batch F #45: Almanac forage strip syncs on render and detail opens as a zero-outline scrollable washi overlay inside left page")
	alm_sp.forage_strip_btn.pressed.emit()
	await tree.process_frame

	page.open_item_codex("item:sandglass")
	await tree.process_frame
	var isp60 = page.items_spread
	var zero_cat60 := "curios"
	for cid60: String in ["trinkets", "curios", "oils", "inscriptions", "consumables"]:
		var any_owned60 := false
		for ent60: Dictionary in isp60._entries:
			if String(ent60.category) == cid60 and bool(ent60.collected):
				any_owned60 = true
				break
		if not any_owned60:
			zero_cat60 = cid60
			break
	isp60.category_buttons[zero_cat60].pressed.emit()
	isp60.ownership_filter = "owned"
	isp60._rebuild_grid(true)
	await tree.process_frame
	var empty60_ok: bool = isp60.empty_box.visible and isp60.active_item_id.is_empty() and isp60._active_entry().is_empty() \
		and not isp60.jump_btn.visible and not isp60.hanko_seal.visible and not isp60.summary_bar.visible \
		and not isp60.story_label.visible and not isp60.drop_source_box.visible and not isp60.colophon_box.visible \
		and isp60.stage_bg_rect.texture == null and not isp60.rubbing_overlay.visible
	isp60.ownership_filter = "all"
	isp60.category_buttons["all"].pressed.emit()
	await tree.process_frame
	var recover60_ok: bool = not isp60.empty_box.visible and not isp60.active_item_id.is_empty() \
		and isp60.hanko_seal.visible and isp60.summary_bar.visible and isp60.stage_bg_rect.texture != null
	check.call(empty60_ok and recover60_ok,
		"batch F #60: CodexItemsSpread clears all right-page detail widgets & jump seal on 0-match filter and recovers cleanly")

	game.refs.motion.set_pressed(true)
	check.call(not page.motion_enabled and not page.is_processing() and not page.interactive_layer.is_processing()
		and is_zero_approx(page._ribbon_angle) and is_zero_approx(page._ribbon_vel)
		and is_equal_approx(page._turn_progress, 1.0),
		"codex ui: reduce motion preference propagates to codex page, stops idle processing, and settles ribbon/page physics")

	game.queue_free()
	await tree.process_frame

	cache_reg.clear_all()
	var rebuilt_desk: Texture2D = desk_art_cls.get_base_texture()
	var rebuilt_icon: Texture2D = codex_icons_cls.get_icon_16("all", Color("2c231b"))
	check.call(rebuilt_desk != null and rebuilt_desk.get_size() == Vector2(560, 350) and rebuilt_icon != null,
		"codex v9: CacheRegistry.clear_all safely clears and rebuilds desk art & seal icon caches")


func _fact(table: Control, id: String) -> String:
	var label := table.find_child("Fact_" + id, true, false)
	if label == null:
		return ""
	var value := label.get_node_or_null("Value")
	if value is RichTextLabel:
		return value.get_parsed_text()
	return value.text if value is Label else ""
