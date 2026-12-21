extends RefCounted
## Real scene/input checks using isolated saves. No player progress is loaded.
const Data = preload("res://scripts/models/game_data.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
var app: Control
var ui: Control
var checks := 0
var failures := 0
var keyboard_input := false
var capture_dir := ""

func select_hall_member(slot_id: String) -> void:
	var hall = ui.pages.roster.hall_stage
	var visual_id := Data.visual_of(slot_id)
	if ui.selected_visual == visual_id and ui.refs.roster_browser.drawer_open:
		return
	if keyboard_input:
		for step in hall.ordered_floor_visuals().size():
			await key(KEY_RIGHT)
			if ui.selected_visual == visual_id:
				break
	else:
		for plate in hall.compute_nameplate_layouts():
			if plate.vid == visual_id:
				await click(hall, true, false, Rect2(plate.rect).get_center())
				break
	check(ui.selected_visual == visual_id and ui.refs.roster_browser.drawer_open, "hall selection opens the dossier for " + slot_id)


func _test_unbound_previews() -> void:
	var before: Dictionary = app.controller.model.export_state()
	await click(ui.nav.roster)
	_choose_roster_filter(0)
	var human_roles: Array = ui.character_library.roles("Humans")
	var human_count := human_roles.size()
	check(ui.roster_cards.size() == human_count and ui.visual_members.size() == Data.SLOTS.size(), "roster lists the same complete human catalog as the codex and binds only designed heroes")
	var complete := true
	for entry in human_roles:
		complete = complete and ui.roster_cards.has(str(entry.id))
	check(complete and ui.roster_cards.has("Humans/Samurai/Ronin"), "the complete human catalog, including Ronin, appears in the roster")
	ui._select_visual("Humans/Monk/IronFist")
	await frame()
	check(ui.refs.hero_portrait.visual_id == "Humans/Monk/IronFist" and ui.refs.portrait_action.item_count > 0 and ui.refs.upgrade.disabled and not ui.refs.gear_panel.visible, "new roster characters preview their real animations without inheriting stale gameplay")
	var hall = ui.pages.roster.hall_stage
	var standing = hall._actor_for_visual(Data.visual_of("knight"))
	check(standing.is_visible_in_tree() and _preview_preserves_proportions(standing), "residence keeps source proportions on the shared idle character ruler")
	ui.refs.search.text = "铁拳"
	ui.refs.search.text_changed.emit(ui.refs.search.text)
	check(ui.roster_cards["Humans/Monk/IronFist"].visible and ui.refs.roster_count.text == "1 人", "new characters participate in roster search")
	_choose_roster_filter(0)
	# 没接养成的卡：低饱和度 + 状态字 + 详情页不给任何数值，但仍然能看立绘。
	var preview_id := "Humans/Warlock/Necromancer"
	ui._select_visual(preview_id)
	await frame()
	check(ui.roster_cards[preview_id].preview.modulate != Color.WHITE and ui.roster_cards[preview_id].status.text == GameText.residence_ui("roster_page_presenter.card_status"), "unimplemented cards render desaturated with the preview-only badge")
	check(ui.refs.upgrade.disabled and not ui.refs.hero_move.visible and ui.refs.stat_values.hp.text == "—", "unbound portraits expose no invented gameplay or recruitment")
	var actor: AnimatedSprite2D = standing.actor
	var first_frame := actor.frame
	var first_progress := actor.frame_progress
	await ui.get_tree().create_timer(0.18).timeout
	check(actor.is_playing() and (actor.frame != first_frame or actor.frame_progress != first_progress), "residence portrait cycles idle frames")
	var browser = ui.refs.roster_browser
	check(browser.index_view != null and browser.portrait_view != null and browser.journal_view != null, "roster uses shared index, portrait and journal components")
	hall.set_motion_enabled(false)
	app.controller.refresh()
	check(not actor.is_playing(), "reduced motion pauses the visible hall actor through refresh")
	hall.set_motion_enabled(true)
	check(actor.is_playing(), "restoring motion resumes the visible hall actor")
	browser.next_entry.pressed.emit()
	check(ui.selected_visual != preview_id and browser.current_selection == ui.selected_visual, "shared next-page navigation selects a roster entry through the controller")
	ui._select_visual(preview_id)
	browser.speed.select(1)
	browser.speed.item_selected.emit(1)
	await frame()
	await capture("ui-roster-preview.png")
	# 从楼层上的成员进入详情。
	await select_hall_member("knight")
	check(ui.selected_visual == Data.visual_of("knight") and ui.roster_cards[Data.visual_of("knight")].preview.modulate == Color.WHITE and ui.roster_cards[Data.visual_of("knight")].status.text.begins_with("Lv "), "selecting a standing member shows the owned card and level badge")
	ui.refs.roster_browser.journal_scroll.scroll_vertical = 0
	await capture("ui-roster-integrated.png")
	check(ui.refs.roster_browser.find_child("PartyLineup", true, false) == null and ui.refs.roster_browser.find_child("QuickPartyToggle", true, false) == null, "residence drawer stays completely decoupled from party lineup and quick deploy toggles")
	_choose_roster_filter(1)
	check(ui.roster_filter == 1 and ui.refs.roster_count.text == "3 人", "owned filter narrows the single roster list")
	_choose_roster_filter(0)
	check(ui.refs.roster_count.text == "%d 人" % human_count, "all-members state lists the complete catalog")
	ui._select_visual(preview_id)
	await frame()
	check(ui.refs.hero_portrait.visual_id == preview_id and ui.refs.upgrade.disabled, "selecting another preview does not enable prototype recruitment")
	await click(ui.refs.upgrade)
	await capture("ui-recruit-preview.png")
	var original_size: Vector2i = ui.management_window.size
	ui.management_window.size = Vector2i(1120, 700)
	await frame()
	ui._select_visual(preview_id)
	await frame()
	check_layout("minimum residence with animated cards")
	check(ui.refs.hero_portrait.actor.scale.x > 0, "small-window portrait retains a visible pixel scale")
	await capture("ui-roster-preview-small.png")
	ui.management_window.size = original_size
	await frame()
	_choose_roster_filter(0)
	await _test_unbound_equipment()
	await _test_forge_selection_after_filter()
	await click(ui.nav.roster)
	await frame()
	check(ui.pages.roster.find_child("Monsters", true, false) == null and ui.refs.management.theme == preload("res://assets/ui/game_theme.tres"), "residence removes legacy monster tab and preserves the shared samurai theme")
	ui._return_to_camp()
	check(not ui.refs.hero_portrait.actor.is_playing(), "closed residence pauses its portrait")
	check(app.controller.model.export_state() == before and idle(), "viewing people and enemy animations cannot modify gameplay or start combat")

## 招募面、结算面、地图标记的守门断言。
##
## 这一组以前**完全没有**：冒烟只数了"出阵 2 人"，没人验"这两人的按钮点不点得动"，
## 于是"出阵 2/2 但只有一个人能点 / 大厅三张卡全是未解锁"这种逻辑错误
## 一路活到玩家手里。这里补三个纯视图断言（不改存档、不真打一场）。
func _test_recruit_surface() -> void:
	# 1) 远征出征位：成员个数和"真正可点的个数"是两件事（编队在远征页管理）。
	var slots: Array = ui.expedition.party_cards
	var clickable := 0
	for slot in slots:
		if not slot.disabled and not str(slot.member_id).is_empty():
			clickable += 1
	check(clickable == ui.expedition.party_entries.size(),
		"every deployed member has a clickable expedition party card (%d of %d)" % [clickable, ui.expedition.party_entries.size()])

	# 2) 大厅：候选职业应已解锁；金币和容量是否允许招募，以模型为准。
	ui._navigate("camp")
	ui.pages.camp.open_drawer("visitors", true)
	await frame()
	var camp = ui.pages.camp
	var candidates: Array = camp.teahouse_stage.filtered_candidates()
	var candidate_ids: Array = candidates.map(func(row: Dictionary) -> String: return String(row.id))
	var offered_ids: Array = ui.presentation.lobby.map(func(row: Dictionary) -> String: return String(row.id))
	check(candidate_ids == offered_ids, "teahouse candidates match the model offers in order")
	check(not candidate_ids.is_empty(), "the teahouse has candidates to recruit")
	for id: String in candidate_ids:
		camp.select_candidate(id, false)
		var offer: Dictionary = ui.presentation.members[id].actions.recruit
		check(camp.recruit_dossier._recruit_btn.disabled == (not bool(offer.ok)),
			"recruit dossier follows funds and capacity availability: " + id)

	# 3) 结算面板：三个出口，且「下一关」只在胜利时出现。
	var layer = ui.expedition.battle_layer
	layer.set_snapshot({"settlement": {"won": true, "stage": "风林 第 1 关", "waves": 3,
		"wave": 3, "seconds": 20, "gold": 8, "wood": 4, "metals": 0, "first_clear": true,
		"auto": false, "rate": 0.55, "has_next": true, "next_label": "苔径",
		"cleared_before": false, "delay": 4.0}})
	await frame()
	check(layer.settle_panel.visible and layer.settle_map_button.visible
		and layer.settle_redeploy_button.visible and layer.settle_next_button.visible,
		"a first victory offers map / redeploy / next")
	check(not layer.settle_map_button.disabled and not layer.settle_redeploy_button.disabled
		and not layer.settle_next_button.disabled,
		"settlement buttons are real buttons, not placeholders")
	check(not layer.settle_retry_button.visible and not layer.settle_next_button.disabled, "next stage is the primary action after the first clear")
	layer.set_snapshot({"settlement": {"won": false, "stage": "风林 第 1 关", "waves": 3,
		"wave": 2, "seconds": 9, "gold": 0, "wood": 0, "metals": 0, "first_clear": false,
		"auto": false, "rate": 1.0, "has_next": false, "next_label": "",
		"cleared_before": false, "delay": 4.0}})
	await frame()
	check(not layer.settle_next_button.visible and layer.settle_map_button.visible,
		"a loss hides the next-stage button and keeps the way back")
	layer.set_snapshot({"settlement": {"won": true, "stage": "风林 第 2 关", "waves": 3,
		"wave": 3, "seconds": 18, "gold": 5, "wood": 2, "metals": 0, "first_clear": false,
		"auto": false, "rate": 0.55, "has_next": false, "next_label": "",
		"cleared_before": true, "delay": 4.0}})
	await frame()
	check(layer.settle_retry_button.visible and layer.settle_retry_button.text == GameText.battle_ui("expedition_report_presenter.build_settlement.host_settle_retry_button") and layer.settle_note.text.contains("55%"),
		"the repeat action and its reduced payout are independently legible")
	layer.clear()

	# 4) 地图钉子：已通关打勾、当前关高亮、没解锁的灰掉。
	var map_view = ui.expedition.map_view
	map_view.set_map(null, [
		{"id": "a", "label": "第一关", "position": Vector2(0.2, 0.4), "available": true, "cleared": true, "reason": ""},
		{"id": "b", "label": "第二关", "position": Vector2(0.5, 0.4), "available": true, "cleared": false, "reason": ""},
		{"id": "c", "label": "第三关", "position": Vector2(0.8, 0.4), "available": false, "cleared": false, "reason": "先通关第二关"},
	], "b")
	await frame()
	check(String(map_view.markers[0].text).begins_with("✓"),
		"a cleared stage is marked on the map")
	check(String(map_view.markers[1].text).begins_with("▶"),
		"the stage the player is pointing at is highlighted")
	check(map_view.markers[2].disabled and map_view.markers[2].call("seal_color") != map_view.markers[1].call("seal_color"),
		"a stage that is still locked is greyed out and disabled")
	# Restore the active team’s route after the synthetic marker check.
	ui.expedition._render_map()

	# 5) 天赋块只提供已实装的御守操作。
	var talent_block = ui.talent_block
	var talent_buttons: Array = talent_block.find_children("*", "Button", true, false) if talent_block != null else []
	check(talent_block != null and talent_buttons == [ui.pages.roster.talent_talisman_btn],
		"the talent block exposes only the talisman action")

	# 6) 首领要**看起来**是首领。它和杂兵是同一个战斗职业（tank），
	#    造型、体型、血条三条里至少不能全一样 —— 否则玩家会拿打杂兵的经验
	#    去接一个 11 倍血的怪。这里量的是真实渲染结果，不是常量表。
	var field = ui.expedition.battle_layer.battle_view
	field.set_snapshot({"map": {"width": 10, "height": 8,
			"deployment": ["1110000222", "1110000222", "1110000222", "1110000222",
				"1110000222", "1110000222", "1110000222", "1110000222"]},
		"units": [
			{"id": "e00", "team": "blue", "class_id": "tank", "position": Vector2(8.5, 3.5),
				"hp": 500.0, "max_hp": 500.0, "visual": "Monsters/Swamp/FungalGiant",
				"boss": true, "phase": "idle", "body_size": Vector2(0.6, 0.6)},
			{"id": "e01", "team": "blue", "class_id": "mage", "position": Vector2(9.5, 1.5),
				"hp": 100.0, "max_hp": 100.0, "visual": "Monsters/Void/VoidMage",
				"boss": false, "phase": "idle", "body_size": Vector2(0.6, 0.6)}],
		"projectiles": [], "hits": [], "hit_life": 0.26, "swings": {}, "wave_seconds": 45.0})
	await frame()
	var boss_height: float = field.unit_height("e00")
	var mob_height: float = field.unit_height("e01")
	check(boss_height > mob_height * 1.15,
		"the duel leader renders visibly taller than a regular enemy (%.0f vs %.0f px)" % [boss_height, mob_height])
	var cell: Vector2 = field._cell_size()
	var boss_unit: Dictionary = field.snapshot.units[0]
	var mob_unit: Dictionary = field.snapshot.units[1]
	var boss_bar: Rect2 = field._place_bar(boss_unit, cell, [])
	var mob_bar: Rect2 = field._place_bar(mob_unit, cell, [])
	check(boss_bar.size.x > mob_bar.size.x and boss_bar.size.y > mob_bar.size.y,
		"the leader's health bar is wider and taller than a mob's")
	field.clear()


func _first_button(node: Node) -> Control:
	if node is Button:
		return node
	for child in node.get_children():
		var hit := _first_button(child)
		if hit != null:
			return hit
	return null


func _test_window_usability() -> void:
	ui._navigate("expedition")
	ui.management_window.size = Vector2i(1120, 700)
	await frame()
	check(ui.management_window.get_visible_rect().encloses(ui.refs.management.get_global_rect()), "unavailable expedition fits minimum height without stretching the panel")
	check_layout("minimum unavailable expedition")
	await key(KEY_ESCAPE)
	check(not ui.management_window.visible, "a second Escape closes the map")
	ui.window_mode.reset_layout()
	await frame()

func _preview_preserves_proportions(preview: Control) -> bool:
	var drawn: Vector2 = preview.visible_bounds.size * preview.actor.scale
	var room := preview.size - Vector2(8, 8)
	return preview.preserve_relative_size and drawn.x > 0 and drawn.y > 0 and drawn.x <= room.x and drawn.y <= room.y

func _choose_roster_filter(index: int) -> void:
	if ui.refs.filter.selected != index:
		ui.refs.filter.pressed.emit()
	else:
		ui.refs.search.text = ""
		ui.refs.search.text_changed.emit("")

func _test_unbound_equipment() -> void:
	var before: Dictionary = app.controller.model.export_state()
	var selected: String = ui.selected_visual
	check(ui.nav.has("forge") and not ui.refs.has("forge_grid") and not ui.refs.has("forge_portrait"), "forge workshop has its own entrance while residence keeps integrated +0..+10 equipment")
	check(not ui.refs.gear_panel.visible and ui.refs.forge.disabled, "unimplemented artwork exposes no equipment upgrade")
	ui._forge_selected()
	check(app.controller.model.export_state() == before, "unimplemented equipment never spends on a stale member")
	await click(ui.nav.forge)
	check(not ui.nav.forge.disabled and ui.active_page == "forge" and ui.selected_visual == selected, "smith entrance opens forge workshop without mutating residence selection")
	await click(ui.nav.roster)
	ui._select_hero("knight")
	await frame()
	ui.refs.roster_browser.journal_tabs.current_tab=1
	await frame()
	check(ui.refs.roster_browser.journal_view.actions.get_global_rect().encloses(ui.refs.forge.get_global_rect()), "residence equipment action stays in the fixed footer")
	check(ui.refs.hero_portrait.visual_id == ui.selected_visual and ui.refs.gear_title.text.begins_with("装备"), "integrated equipment describes the selected character")
	var data: Dictionary = ui.presentation.members[ui.visual_members[ui.selected_visual]]
	check(ui.refs.forge_preview.source_text.contains(str(data.material_name)) and ui.refs.forge_preview.source_text.contains("金币"), "equipment shows the character's actual material and gold costs")
	await capture("ui-integrated-equipment.png")
	var original_size: Vector2i = ui.management_window.size
	ui.management_window.size = Vector2i(1120, 700)
	await frame()
	await frame()
	check(ui.management_window.get_visible_rect().encloses(ui.refs.forge.get_global_rect()), "small roster keeps its integrated forge action on screen")
	check_layout("minimum integrated equipment")
	await capture("ui-integrated-equipment-small.png")
	ui.management_window.size = original_size
	_choose_roster_filter(0)
	ui._select_visual(selected)
	await frame()
	check(not ui.refs.gear_panel.visible and ui.refs.forge.disabled, "switching back to unimplemented artwork hides stale equipment offers")
	check(app.controller.model.export_state() == before, "equipment navigation never mutates gameplay")

## A numeric refresh must preserve a deliberately selected character, even if
## the current owned-only filter hides their card.
func _test_forge_selection_after_filter() -> void:
	_choose_roster_filter(1)
	check(ui.roster_filter == 1 and not ui.roster_cards[Data.visual_of("mage")].visible and ui.roster_cards[Data.visual_of("knight")].visible, "owned filter hides unrecruited members and keeps owned members")
	# 意图不变：筛选把某张卡藏起来的情况下选中它，后续刷新不能把选中项打回首张。
	ui._select_visual(Data.visual_of("mage"))
	await frame()
	check(ui.selected_visual == Data.visual_of("mage"), "a selection the filter hides is not reset by the next refresh")
	_choose_roster_filter(0)
	check(ui.roster_filter == 0 and ui.selected_visual == Data.visual_of("mage") and ui.roster_cards[Data.visual_of("mage")].visible, "clearing the filter restores the card without stealing the selection")

func idle() -> bool:
	return app.expedition_providers.all(func(provider): return not provider.run.active())
func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("UI FAILED: " + description)
	else:
		print("PASS: " + description)

func frame() -> void:
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame

# Windows DisplayServer.warp_mouse uses client pixels, while Control and
# Viewport use logical coordinates. Measure the actual client origin so
# opening a second native window does not reuse the dock's offset.
func _place_pointer(viewport: Viewport, point: Vector2) -> void:
	if OS.get_name() != "Windows" or not viewport is Window:
		viewport.warp_mouse(point)
		return
	var transform := viewport.get_final_transform()
	var client := (transform * point).round()
	var origin := Vector2(DisplayServer.mouse_get_position()) - (transform * viewport.get_mouse_position()).round()
	var expected := origin + client
	viewport.warp_mouse(point)
	var actual := Vector2(DisplayServer.mouse_get_position())
	if actual.distance_to(expected) > 2.0:
		# Correct a different native origin only if the warp actually moved.
		DisplayServer.warp_mouse(client)
		var landed := Vector2(DisplayServer.mouse_get_position())
		if landed != actual and landed.distance_to(expected) > 2.0:
			DisplayServer.warp_mouse(client + expected - landed)


func click(button: Control, wait_after := true, hover_only := false, local_point := Vector2.INF, expected_hit: Control = null) -> void:
	if button == ui.refs.quit or button == ui.refs.hide_dock:
		var ribbons = ui.camp_dock._topbar_ribbons
		if not ribbons.is_system_open():
			if keyboard_input:
				await click(ribbons.system_menu_btn)
			else:
				await click(ribbons.system_menu_btn, true, true)
		button = ribbons.system_ribbon.row.get_node("Quit" if button == ui.refs.quit else "HideDock")
	if ui.pages.settings.is_ancestor_of(button):
		ui.pages.settings.reveal_control(button)
	var ancestor := button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	await frame()
	var viewport := button.get_viewport()
	if keyboard_input:
		# Explicit alternate mode for a desktop obscured by other applications. It
		# verifies real focus/key handling but does not claim native mouse coverage.
		if button.mouse_default_cursor_shape == Control.CURSOR_MOVE:
			var drag_press := InputEventMouseButton.new()
			drag_press.button_index = MOUSE_BUTTON_LEFT
			drag_press.pressed = true
			button.gui_input.emit(drag_press)
		elif button is BaseButton:
			if button.disabled or button.focus_mode == Control.FOCUS_NONE:
				return
			button.grab_focus()
			var accept := InputEventKey.new()
			accept.window_id = button.get_window().get_window_id()
			accept.keycode = KEY_SPACE
			accept.pressed = true
			viewport.push_input(accept)
			accept = accept.duplicate()
			accept.pressed = false
			viewport.push_input(accept)
		else:
			var drag_press := InputEventMouseButton.new()
			drag_press.button_index = MOUSE_BUTTON_LEFT
			drag_press.pressed = true
			button.gui_input.emit(drag_press)
		if wait_after:
			await frame()
		return
	var native_display := DisplayServer.get_name() != "headless"
	if native_display:
		button.get_window().grab_focus()
		await ui.get_tree().create_timer(0.16).timeout
	var position := Vector2.ZERO
	var target := expected_hit if expected_hit != null else button
	var hovered: Control
	var hit := false
	for attempt in range(8):
		var point := button.size * 0.5 if local_point == Vector2.INF else local_point
		position = button.get_global_transform_with_canvas() * point
		if native_display:
			if attempt > 0:
				button.get_window().grab_focus()
				# A newly shown native child can miss WM_MOUSE_ENTER. Leave and
				# re-enter it before retrying the same logical hit test.
				var retry := position + Vector2(2, 0)
				if hovered == null and viewport is Window and attempt % 2 == 1:
					var desktop := DisplayServer.screen_get_position(viewport.current_screen)
					retry.x = -24.0 if viewport.position.x > desktop.x + 32 else viewport.get_visible_rect().size.x + 24.0
				_place_pointer(viewport, retry)
				await frame()
			_place_pointer(viewport, position)
			await ui.get_tree().create_timer(0.08).timeout
			# Re-read the transform after layout/hover animations. An external
			# pointer movement during the wait must not count as a successful hit.
			point = button.size * 0.5 if local_point == Vector2.INF else local_point
			position = button.get_global_transform_with_canvas() * point
			if viewport.get_mouse_position().distance_to(position) > 2.0:
				_place_pointer(viewport, position)
				await ui.get_tree().process_frame
				if viewport.get_mouse_position().distance_to(position) > 2.0:
					continue
		var motion := InputEventMouseMotion.new()
		motion.window_id = button.get_window().get_window_id()
		motion.position = position
		viewport.push_input(motion, true)
		hovered = viewport.gui_get_hovered_control()
		hit = hovered == target or (hovered != null and target.is_ancestor_of(hovered))
		if hit:
			break
	if not hit:
		print("UI_MOUSE_DIAG rect=", button.get_global_rect(), " local=", viewport.get_mouse_position(),
			" client_target=", viewport.get_final_transform() * position, " screen=", DisplayServer.mouse_get_position(), " window=", button.get_window().position,
			" size=", button.get_window().size, " viewport=", viewport.get_visible_rect(),
			" transform=", button.get_global_transform_with_canvas(), " dpi=", DisplayServer.screen_get_dpi(button.get_window().current_screen))
		var actual := str(hovered.get_path()) if is_instance_valid(hovered) else "none"
		check(false, "Mouse did not reach %s at %s (hovered %s, window focused %s)" % [
			target.get_path(), position, actual, button.get_window().has_focus()])
		await capture("ui-mouse-hit-failure.png")
		ui.get_tree().quit(1)
		return
	if hover_only:
		await ui.get_tree().create_timer(0.15).timeout
		return
	var event := InputEventMouseButton.new()
	event.window_id = button.get_window().get_window_id()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = true
	viewport.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	viewport.push_input(event, true)
	if wait_after:
		await frame()

func key(code: Key) -> void:
	var viewport: Viewport = active_viewport()
	var event := InputEventKey.new()
	event.window_id = viewport.get_window_id()
	event.keycode = code
	event.pressed = true
	viewport.push_input(event)
	event = event.duplicate()
	event.pressed = false
	viewport.push_input(event)
	await frame()

func active_viewport() -> Viewport:
	if ui.dialog_window.visible:
		return ui.dialog_window
	return ui.management_window if ui.management_window.visible else ui.get_window()

func run(shell: Control) -> void:
	app = shell
	ui = app.view
	keyboard_input = OS.get_cmdline_user_args().has("--keyboard-smoke")
	app.set_process(false)
	await frame()
	if OS.get_cmdline_user_args().has("--expedition-only"):
		await _test_expedition_input()
		await capture("ui-expedition.png")
		print("EXPEDITION_SMOKE_COMPLETE checks=%d failures=%d" % [checks, failures])
		ui.get_tree().quit(failures)
		return
	if OS.get_cmdline_user_args().has("--quick-exit-only"):
		await _test_successful_exit(OS.get_cmdline_user_args().has("--exit-floating"))
		return
	if OS.get_cmdline_user_args().has("--floating-only"):
		await _test_floating()
		print("FLOATING_SMOKE_COMPLETE input=%s checks=%d failures=%d" % ["keyboard" if keyboard_input else "native_mouse", checks, failures])
		ui.get_tree().quit(failures)
		return
	if OS.get_cmdline_user_args().has("--layout-only"):
		await _test_adaptive_windows(OS.get_cmdline_user_args().has("--interact"))
		print("LAYOUT_ONLY_COMPLETE checks=%d failures=%d" % [checks, failures])
		ui.get_tree().quit(failures)
		return
	if OS.get_cmdline_user_args().has("--pin-only"):
		await _test_pinned_input()
		print("PIN_SMOKE_COMPLETE checks=%d failures=%d" % [checks, failures])
		ui.get_tree().quit(failures)
		return
	if DisplayServer.get_name() == "headless":
		ui.get_viewport().notify_mouse_entered()
	await _test_achievement_book()
	if OS.get_cmdline_user_args().has("--achievements-only"):
		print("ACHIEVEMENTS_SMOKE_COMPLETE checks=%d failures=%d" % [checks, failures])
		ui.get_tree().quit(failures)
		return
	await _test_unbound_previews()
	await _test_recruit_surface()
	await _test_window_usability()
	if OS.get_cmdline_user_args().has("--portraits-only"):
		print("PORTRAITS_SMOKE_COMPLETE input=%s checks=%d failures=%d" % ["keyboard" if keyboard_input else "native_mouse", checks, failures])
		ui.get_tree().quit(failures)
		return
	ui._select_hero("knight")
	check(idle(), "startup shows preparation without constructing a battle")
	check(not ui.management_window.visible and ui.refs.dock.visible, "startup shows only the dock native window")
	check(ui.get_window().content_scale_size == Vector2i(1280, 160) and ui.get_window().content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP, "dock locks its authored 8:1 canvas and preserves aspect ratio")
	if DisplayServer.get_name() != "headless":
		check(ui.get_window().borderless, "native dock has no OS border")
	else:
		print("SKIP native border and stacking assertions: headless display has no OS window flags")
	check(not ui.get_window().gui_embed_subwindows, "native subwindows are enabled")
	check(ui.camp_dock.scenery.visible and ui.camp_dock.scenery.has_node("PixelVista") and ui.camp_dock.scenery.has_node("CherryTree01"), "normal game startup displays the supplied scenery assets")
	check(ui.camp_dock.scenery.mouse_filter == Control.MOUSE_FILTER_IGNORE and ui.camp_dock.scenery.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "camp scenery remains crisp and cannot intercept facility clicks")
	var facility_art_ready := true
	for facility in [ui.nav.roster, ui.nav.forge, ui.nav.camp, ui.nav.achievements, ui.nav.pvp]:
		facility_art_ready = facility_art_ready and facility.art_nodes().size() >= 2
		for art in facility.art_nodes():
			if art.visible:
				facility_art_ready = facility_art_ready and art.texture != null and art.texture.get_width() > 0
	check(facility_art_ready and ui.camp_dock.headquarters_level == app.controller.model.state.camp and ui.camp_dock.get_node("Camp/ThatchHouse").texture == ui.camp_dock.headquarters_pack.texture, "camp entrances resolve their artwork and headquarters reflects the current camp level")
	var inn: TextureRect = ui.nav.roster.get_node("Inn")
	var original_offset := Vector2(inn.offset_left, inn.offset_top)
	inn.position += Vector2(3, -2)
	app.controller.refresh()
	ui.camp_dock.arrange()
	check(ui.camp_dock.find_children("*", "AnimatedSprite2D", true, false).is_empty(), "camp refresh keeps the dock free of roaming character sprites")
	check(Vector2(inn.offset_left, inn.offset_top).is_equal_approx(original_offset + Vector2(3, -2)), "refresh preserves a building adjustment relative to its anchor")
	inn.position -= Vector2(3, -2)
	ui.camp_dock.set_background(ui.camp_dock.foreground_scenery.get_node("Grass02").texture)
	check(not ui.camp_dock.scenery.visible and not ui.camp_dock.foreground_scenery.visible, "a supplied replacement background takes precedence over default scenery")
	ui.camp_dock.set_background(null)
	check(ui.camp_dock.scenery.visible and ui.camp_dock.foreground_scenery.visible, "clearing a replacement restores the default camp scenery")
	await _test_uniform_camp_scale()
	ui.window_mode.tick(0.6)
	await frame()
	var dock_size := ui.get_window().size
	var dock_position := ui.get_window().position
	await capture("ui-home.png")
	check(ui.expedition.stage_summary.text == app.expedition_controller.provider_at(0).preparation().stage and ui.expedition.team_summary.text == app.expedition_controller.provider_at(0).preparation().team and ui.expedition.party_entries.size() == app.controller.model.state.party.size(), "startup shows no stage yet but already reports the real party")
	# 远征入口已接回战斗内核：provider 绑上之后关卡/队伍可选，只有"没选关"时不能出发。
	check(not ui.expedition.team_button.disabled and ui.expedition.start_button.disabled, "PvE controls wake up with the module bound, but start still waits for a stage")
	app._process(20.0)
	check(idle() and app.controller.model.state.wins == 0, "waiting in the shell never advances or rewards combat")
	app.controller.model.state = Data.starting_state()
	app.controller.model.camp_clock = 0.0
	# 容量夹具：营火 Lv.8 才够把"招募 / 编队 / 营火扩建"三段都跑到边界
	# （派遣 4 / 招募 5 / 职业 5），否则下面的用例会撞在开局上限上而不是被测的行为上。
	app.controller.model.state.camp = 8
	while Data.camp_cap(app.controller.model.state.unlocked) < 9:
		app.controller.model.state.unlocked += 1
	app.controller.model.state.materials.iron = 400
	app.controller.refresh()
	await click(ui.nav.roster)
	check(ui.active_page == "roster" and ui.pages.roster.visible, "facility navigation opens roster")
	check(ui.management_window.visible and not ui.management_window.is_embedded(), "residence opens as a native window outside the dock")
	if DisplayServer.get_name() != "headless":
		check(ui.management_window.get_window_id() != DisplayServer.INVALID_WINDOW_ID and ui.management_window.get_window_id() != ui.get_window().get_window_id(), "dock and residence have distinct valid OS window ids")
		check(ui.management_window.position.y + ui.management_window.size.y <= dock_position.y, "management is positioned above the dock without enlarging it")
	var management_position: Vector2i = ui.management_window.position
	ui.management_window.position += Vector2i(20, 10)
	await frame()
	check(ui.get_window().position == dock_position and ui.get_window().size == dock_size, "moving management leaves dock position and size unchanged")
	ui.management_window.position = management_position
	_choose_roster_filter(1)
	check(ui.roster_filter == 1 and not ui.roster_cards[Data.visual_of("mage")].visible, "owned filter narrows the roster to owned members")
	_choose_roster_filter(0)
	check(ui.roster_filter == 0 and ui.roster_cards[Data.visual_of("mage")].visible, "all-members toggle reveals available members")
	_choose_roster_filter(0)
	await key(KEY_ESCAPE)
	check(not ui.management_window.visible and ui.refs.dock.visible, "close removes native residence window and leaves only dock")
	if DisplayServer.get_name() != "headless":
		check(ui.management_window.get_window_id() == DisplayServer.INVALID_WINDOW_ID, "closed management window no longer owns a native drawing surface")
	check(ui.get_window().size == dock_size and ui.get_window().position == dock_position, "closing management leaves no expanded root window")
	await click(ui.nav.roster)
	check(ui.management_window.position == management_position, "reopening preserves management position")
	await key(KEY_ESCAPE)
	check(not ui.management_window.visible and not ui.modal.visible, "escape from management viewport closes its native window")
	ui.show_offline()
	check(ui.dialog_window.visible and not ui.management_window.visible, "dock-only confirmation opens independently without a blank management window")
	await key(KEY_ESCAPE)
	check(not ui.dialog_window.visible and not ui.management_window.visible, "closing standalone confirmation returns to dock only")
	await click(ui.nav.roster)
	await select_hall_member("knight")
	# 价格整体乘了 PRICE_SCALE（见 Data），开局那点金币不够升一级。
	# 这条断言验的是"扣掉的钱等于按钮上写的价"，不是"开局付不付得起"，所以先补足余额。
	app.controller.model.state.gold = Data.level_cost(app.controller.model.member_by_id("knight")) + 500
	app.controller.refresh()
	var gold_before_upgrade: int = app.controller.model.state.gold
	var level_cost: int = Data.level_cost(app.controller.model.member_by_id("knight"))
	await click(ui.refs.upgrade)
	check(app.controller.model.member_by_id("knight").level == 2 and app.controller.model.state.gold == gold_before_upgrade - level_cost, "upgrade button charges shown cost once")
	app.controller.model.state.gold = 0
	app.controller.refresh()
	check(ui.refs.upgrade.disabled and ui.refs.hero_reason.get_parsed_text().contains("还差"), "unaffordable upgrade has disabled state and reason")
	await click(ui.refs.upgrade)
	check(app.controller.model.member_by_id("knight").level == 2, "disabled upgrade cannot spend or level")
	ui.refs.search.grab_focus()
	await key(KEY_SPACE)
	check(idle(), "typing space does not resume combat")
	ui.refs.search.text = "不存在的成员"
	ui.refs.search.text_changed.emit(ui.refs.search.text)
	check(ui.refs.selection_empty.visible and not ui.refs.roster_empty.visible and not ui.roster_cards[Data.visual_of("knight")].visible, "search renders an empty state")
	ui.refs.search.text = Data.hero("mage").job
	ui.refs.search.text_changed.emit(ui.refs.search.text)
	check(ui.roster_cards[Data.visual_of("mage")].visible and not ui.roster_cards[Data.visual_of("knight")].visible, "search filters by job")
	ui.refs.search.text = ""
	ui.refs.search.text_changed.emit("")
	ui.refs.filter.select(0)
	ui.refs.filter.item_selected.emit(0)
	check(ui.roster_cards[Data.visual_of("mage")].visible and ui.roster_cards[Data.visual_of("knight")].visible, "all-members state includes both owned and unowned members")
	ui.refs.filter.select(0)
	ui.refs.filter.item_selected.emit(0)
	# 职业锁是设计门槛（法师要牧师 Lv.8、刺客要守卫 Lv.5），这里把前置等级推到位，
	# 才测得到"招募 / 编队"本身，而不是又测一遍锁。
	app.controller.model.member_by_id("cleric").level = 8
	app.controller.model.member_by_id("knight").level = 5
	# 夹具的钱要把"招募 2 人 + 强化 1 次 + 营火从 8 级扩建"一起覆盖掉。
	# 营火那笔按当前曲线现算，改经济数值时这里不用跟着改。
	app.controller.model.state.gold = 4000 + Data.camp_upgrade_gold(8)
	app.controller.model.state.wood = 400 + Data.camp_upgrade_wood(8)
	app.controller.refresh()
	await click(ui.nav.camp)
	var camp = ui.pages.camp
	camp.open_drawer("visitors", true)
	for candidate in ["mage", "rogue"]:
		camp.select_candidate(candidate, false)
		await frame()
		await click(camp.recruit_dossier._recruit_btn)
		check(not app.controller.model.member_by_id(candidate).is_empty(), "recruit seal adds the selected candidate: " + candidate)
	ui.expedition.party_slot_requested.emit("mage", 2)
	await frame()
	check(not ui.modal.visible and app.controller.model.state.party.has("mage") and app.controller.model.state.party.size() == 3, "expedition slot deployment takes effect immediately without a modal")
	check(idle(), "immediate deployment does not initialize battle")
	ui.expedition.party_slot_requested.emit("rogue", 3)
	await frame()
	check(not ui.modal.visible and app.controller.model.state.party.size() == 4, "party grows to the camp cap of four")
	check(idle(), "a fourth deployment still does not start a battle")
	await click(ui.nav.roster)
	await select_hall_member("ranger")
	var wood: int = app.controller.model.state.wood
	var gold_before_forge: int = app.controller.model.state.gold
	ui.refs.roster_browser.journal_tabs.current_tab=1
	await frame()
	await click(ui.refs.forge)
	check(app.controller.model.member_by_id("ranger").gear == 1 and app.controller.model.state.wood == wood - Data.forge_cost({"id": "ranger", "gear": 0}) and app.controller.model.state.gold == gold_before_forge - Data.forge_gold_cost({"id": "ranger", "gear": 0}), "forge charges material and gold once")
	await click(ui.nav.camp)
	ui.pages.camp.open_drawer("expansion", true)
	await frame()
	check(ui.refs.camp_upgrade.is_visible_in_tree() and not ui.refs.camp_upgrade.disabled, "funded expansion is actionable in the main hall")
	await click(ui.refs.camp_upgrade)
	check(app.controller.model.state.camp == 9, "camp button expands camp")
	ui.show_offline()
	var gold: int = app.controller.model.state.gold
	ui._close_modal()
	ui.show_offline()
	ui._close_modal()
	check(app.controller.model.state.gold == gold, "opening offline record never awards twice")
	await _test_expedition_input()
	await key(KEY_F1)
	check(not ui.modal.visible, "F1 leaves the current page visible")
	ui.show_modal("测试提示", "验证弹窗打开时的输入。")
	await click(ui.nav.camp, true, false, Vector2.INF, ui.refs.dock_blocker)
	check(ui.active_page == "expedition" and ui.modal.visible, "dialog blocks clicks on underlying navigation")
	await key(KEY_TAB)
	check(ui.modal.is_ancestor_of(ui.dialog_window.gui_get_focus_owner()), "tab focus remains inside confirmation viewport")
	await key(KEY_2)
	check(ui.active_page == "expedition", "page shortcut is blocked while dialog is open")
	await key(KEY_ESCAPE)
	await click(ui.nav.pvp)
	# 道场曾经摆着「创建房间」「加入房间」两个永远 disabled 的按钮和一个没人读的
	# 房间码输入框 —— 点了什么都不会发生，比没有按钮更糟。这里钉住"页面里不许再有
	# 按不动的控件"，而不是像以前那样断言那两个假按钮"仍然是禁用的"。
	var dead: Array[String] = []
	for node in ui.pages.pvp.find_children("*", "BaseButton", true, false):
		if (node as BaseButton).disabled:
			dead.append(str(node.name))
	check(dead.is_empty(), "pvp page keeps no dead buttons: %s" % [dead])
	check(not ui.refs.has("create_room") and not ui.refs.has("join_room") and not ui.refs.has("room_address"),
		"placeholder room controls are gone instead of being left switched off")
	await key(KEY_5)
	await click(ui.refs.motion)
	check(ui.refs.motion.button_pressed and not ui.refs.hero_portrait.motion_enabled, "reduce motion reaches character previews")
	await click(ui.nav.roster)
	check(not ui.refs.hero_portrait.actor.is_playing(), "reduced-motion portrait remains paused when opened")
	await click(ui.nav.forge)
	check(ui.active_page == "forge" and not ui.pages.forge.stage.motion_enabled, "smith entrance opens forge workshop and honors reduce motion")
	await click(ui.nav.roster)
	check(ui.active_page == "roster" and not ui.refs.hero_portrait.actor.is_playing() and not ui.roster_cards[ui.selected_visual].preview.actor.is_playing(), "returning to residence keeps reduced-motion previews paused")
	await key(KEY_5)
	await click(ui.refs.motion)
	await click(ui.nav.roster)
	check(ui.pages.roster.hall_stage._actor_for_visual(Data.visual_of("knight")).actor.is_playing(), "portrait resumes when reduce motion is disabled")
	await key(KEY_5)
	# 经济测试的入口在"开发测试"面板里：只确认它挂上了、文案是关闭态。
	# **不点它**——打开会把资源补到 10 亿，后面所有跟金币有关的断言都会失真。
	check(ui.economy_button != null and ui.economy_button.text.contains("经济测试")
		and ui.economy_summary != null, "the economy test switch is mounted in the dev panel")
	await click(ui.refs.pinned)
	check(ui.window_mode.pinned, "pin setting reaches window controller")
	if DisplayServer.get_name() != "headless":
		check(ui.management_window.always_on_top and ui.get_window().always_on_top, "management pin preference does not unpin the dock")
	var config := ConfigFile.new()
	check(config.load(app.controller.preferences.path) == OK and config.get_value("display", "pinned") == true, "display preference persists separately")
	await _test_pinned_input()
	ui._confirm_new_game()
	await key(KEY_ESCAPE)
	check(not ui.modal.visible and app.controller.model.state.camp == 9, "escape cancels destructive reset")
	app.controller.saves.writable = false
	check(not app.controller.save(true) and ui.refs.settings_save.text.contains("保存失败") and ui.refs.save.tooltip_text.is_empty(), "save failures are visible in settings without a save-button tooltip")
	app.controller.new_game()
	check(app.controller.model.state.camp == 9, "protected save blocks reset")
	app.controller.saves.writable = true
	check(app.controller.save(true) and not app.controller.saves.read().is_empty(), "save can be read back")
	ui._confirm_new_game()
	await click(ui.refs.modal_ok)
	check(app.controller.model.state.camp == 1 and app.controller.model.state.roster.size() == 3 and ui.active_page == "expedition", "confirmed new game resets UI and progression")
	check(idle() and ui.expedition.start_button.disabled, "new game returns to preparation without starting battle")
	var backup_found := false
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with(app.controller.saves.path.get_file() + ".before-reset-"):
			var backup = app.SaveStore.new("user://" + file).read()
			backup_found = not backup.is_empty() and int(backup.camp) == 9
	check(backup_found, "reset keeps independent old-progress backup")
	# 恢复闭环：刚写的备份要能被找回来，且恢复后进度回到备份那一刻。
	var backup_at: String = app.controller.saves.latest_reset_backup()
	check(not backup_at.is_empty() and ui.restore_available, "reset backup is discoverable and enables the restore control")
	ui._confirm_restore()
	await click(ui.refs.modal_ok)
	check(app.controller.model.state.camp == 9 and app.controller.model.state.roster.size() == 5, "restore brings the pre-reset progression back")
	app.controller.new_game()
	check(app.controller.model.state.camp == 1, "reset after restore still starts from the opening state")
	# Stable display fixture, separate from the player's file.
	app.controller.model.state.gold = 1240
	app.controller.model.state.wood = 180
	app.controller.refresh()
	ui._return_to_camp()
	for page in ui.PAGE_NAMES:
		if page == "shop":
			await key(KEY_0)
		elif page == "settings":
			await key(KEY_5)
		else:
			await click(ui.nav[page])
		app._process(0.0)
		# 失败时把现场一起打出来：点击是推到 active_viewport() 的，
		# 只要对话窗还开着，导航点击就全落在对话窗里，看起来像"点不动"。
		var opened_page: bool = ui.active_page == "camp" and ui.pages.camp.active_drawer == "shop" if page == "shop" else ui.active_page == page
		check(ui.management_window.visible and opened_page, "page navigation: %s (active=%s dialog=%s modal=%s)" % [
			page, ui.active_page, str(ui.dialog_window.visible), str(ui.modal.visible)])
		check(ui.pages[page].get_theme_font("font", "Label") == ui.refs.management.get_theme_font("font", "Label") and ui.floating_status.theme == ui.refs.management.theme and ui.modal.theme == ui.refs.management.theme, "page, window, floating panel and dialog share the samurai theme: " + page)
		await capture("ui-" + page + ".png")
		check_layout(page)
	ui.show_modal("测试提示", "验证弹窗打开时的输入。")
	await capture("ui-dialog.png")
	check_layout("message dialog")
	ui._close_modal()
	ui._navigate("roster")
	await key(KEY_ESCAPE)
	check(not ui.management_window.visible and ui.refs.dock.visible, "close button hides only management native window")
	await capture("prototype-desktop.png")
	check_layout("desktop")
	await click(ui.nav.roster)
	check(ui.management_window.visible and ui.active_page == "roster", "facility directly opens management without a duplicate open-panel button")
	ui.management_window.close_requested.emit()
	await frame()
	check(not ui.management_window.visible and ui.is_inside_tree(), "OS management close keeps game and dock running")
	var gold_before: int = app.controller.model.state.gold
	app.controller.model.camp_clock = 0.0
	app._process(Data.CAMP_PERIOD)
	check(app.controller.model.state.gold == gold_before + Data.camp_gold(int(app.controller.model.state.camp)) and idle(), "camp keeps producing after management closes without starting combat")
	await click(ui.nav.roster)
	ui._select_hero("knight")
	check(ui.active_page == "roster" and ui.management_window.visible and ui.refs.gear_panel.visible, "residence reopens with the member's integrated equipment")
	await click(ui.nav.roster)
	check(ui.management_window.visible and not ui.refs.roster_browser.drawer_open, "re-clicking residence closes its member drawer first")
	await click(ui.nav.roster)
	check(not ui.management_window.visible, "re-clicking active facility closes management native window")
	var dock_window := ui.get_window()
	var usable: Rect2i = ui.window_mode._usable(dock_window.current_screen)
	var expected_position := Vector2i(usable.get_center().x - dock_size.x / 2, usable.end.y - dock_size.y)
	check(ui.window_mode.dock_anchored and dock_window.size == dock_size and dock_window.position == expected_position, "page navigation keeps the camp at the current screen bottom: expected %s, actual %s" % [expected_position, dock_window.position])
	check(idle(), "window and page changes cannot start battle")
	if DisplayServer.get_name() != "headless":
		await _test_adaptive_windows()
	await _test_floating()
	ui._navigate("expedition")
	await capture("prototype-normal.png")
	print("UI_SMOKE_COMPLETE input=%s checks=%d failures=%d" % ["keyboard" if keyboard_input else "native_mouse", checks, failures])
	ui.get_tree().quit(failures)

func _test_expedition_input() -> void:
	await click(ui.nav.expedition)
	await key(KEY_SPACE)
	check(idle(), "space cannot bypass expedition preparation")
	var page = ui.expedition
	var map_view = page.map_view
	var controller = app.expedition_controller
	var stage_id := Expedition.stage_id_at(0)
	var locked_id := Expedition.stage_id_at(1)
	var start_handler := Callable(controller, "_on_start")
	var starts := [0]
	var record_start := func(): starts[0] += 1
	# Keep the real route and preparation visible. Intercept only the final start signal.
	page.start_requested.disconnect(start_handler)
	page.start_requested.connect(record_start)
	page.reset_preparation()
	await click(page.start_button)
	check(starts[0] == 0 and page.start_button.disabled, "incomplete preparation cannot dispatch start")

	map_view.ensure_location_visible(stage_id, true)
	await frame()
	var marker: Button = map_view.marker_for(stage_id)
	var locked: Button = map_view.marker_for(locked_id)
	if marker != null and locked != null:
		await click(marker)
		check(map_view.selected_id == stage_id and starts[0] == 0 and idle(),
			"selecting the first campaign stage prepares departure without starting")
		await click(locked)
		check(locked.disabled and map_view.selected_id == stage_id and starts[0] == 0 and idle(),
			"the locked campaign stage cannot replace the selected stage or start combat")
		if not page._locked_preview.is_empty():
			await key(KEY_ESCAPE)
	else:
		check(false, "the first two campaign markers are visible")
	await key(KEY_F)
	check(page.dual_roster.visible and starts[0] == 0 and idle(),
		"the formation shortcut opens the dual roster and keeps combat idle")
	page.close_dual_roster()
	await frame()
	check(page.stage_summary.text.contains(Expedition.stage_name_at(0))
		and not page.start_button.disabled and map_view.locations.size() == Expedition.total_stages(),
		"closing formation preserves the prepared stage and official campaign route")
	await click(page.start_button)
	await click(page.start_button)
	var departure_deadline := Time.get_ticks_msec() + 5000
	while starts[0] == 0 and Time.get_ticks_msec() < departure_deadline:
		await frame()
	check(starts[0] == 1 and idle(), "explicit start emits once and no combat runs in the input check")
	page.start_requested.disconnect(record_start)
	page.start_requested.connect(start_handler)
	controller._refresh_each()

func _test_camp_ribbon_navigation() -> void:
	var ribbons = ui.camp_dock._topbar_ribbons
	ui.expedition.set_battle({"stage_name": "第九关", "progress": 0.4}, 0)
	ribbons.open_materials()
	await ui.get_tree().create_timer(0.15).timeout
	var material_row: Control = ribbons.materials_ribbon
	var material_button: Button = ribbons.materials_rows.iron.button
	var material_caption: Label = ribbons.materials_rows.iron.amount
	await capture("ui-camp-materials-ribbon.png")
	ribbons.open_system()
	await ui.get_tree().create_timer(0.15).timeout
	var system_row: Control = ribbons.system_ribbon
	var system_button: Button = ribbons.system_settings_btn
	await capture("ui-camp-system-ribbon.png")
	ribbons.close_all()
	if keyboard_input:
		ribbons.open_expedition()
	else:
		await click(ui.nav.expedition, true, true)
	var team_a: Button = ribbons.expedition_ribbon.row.get_node("Team0")
	var team_b: Button = ribbons.expedition_ribbon.row.get_node("Team1")
	var team_caption: Label = ribbons._team_rows[0].caption
	check(ribbons.expedition_ribbon.visible and team_a is Button and team_b is Button,
		"camp expedition hover offers two actionable team buttons")
	check(team_a.size.y == material_button.size.y and team_a.size.y == system_button.size.y
		and team_a.get_theme_font_size("font_size") == material_caption.get_theme_font_size("font_size")
		and team_caption.get_theme_font_size("font_size") == system_button.get_theme_font_size("font_size")
		and material_row.row_y == system_row.row_y and material_row.row_y == ribbons.expedition_ribbon.row_y,
		"camp secondary menus share button height, font size and row baseline")
	await click(team_a)
	check(ui.management_window.visible and ui.expedition.viewing_team == 0 and ui.expedition.battle_running and idle(),
		"camp team action opens the existing battle view without starting an encounter")
	ui._return_to_camp()
	if keyboard_input:
		ribbons.open_expedition()
	else:
		await click(ui.nav.expedition, true, true)
	await click(team_b)
	check(ui.management_window.visible and ui.active_page == "expedition" and ui.expedition.map_view.visible
		and ui.expedition.selected_team == 1 and not ui.expedition.battle_running and idle(),
		"camp idle team action opens the map with that team selected while another team has a battlefield")
	ui._return_to_camp()
	ribbons.open_expedition()
	await ui.get_tree().create_timer(0.15).timeout
	await capture("ui-camp-expedition-ribbon.png")
	ui.expedition.set_battle({}, 0)
	ribbons.close_all()


func _test_floating() -> void:
	ui._return_to_camp()
	await _test_camp_ribbon_navigation()
	var window := ui.get_window()
	var original_position := window.position
	var original_size := window.size
	var root_id := window.get_window_id()
	var drag_targets: Array = []
	ui.window_mode.drag_handler = func(target): drag_targets.append(target)
	var drag_press := InputEventMouseButton.new()
	drag_press.button_index = MOUSE_BUTTON_LEFT
	drag_press.pressed = true
	drag_press.position = Vector2(4, 4)
	ui.camp_dock.gui_input.emit(drag_press)
	var origin: Vector2i = ui.window_mode._press_at
	ui.window_mode.update_drag(origin + Vector2i(5, 0), true)
	ui.window_mode.update_drag(origin, false)
	check(drag_targets.is_empty() and ui.window_mode.dock_anchored, "click and jitter keep camp anchored")
	ui.camp_dock.gui_input.emit(drag_press)
	ui.window_mode.update_drag(ui.window_mode._press_at + Vector2i(6, 0), true)
	check(drag_targets.size() == 1 and drag_targets[0] == window and not ui.window_mode.dock_anchored, "empty dock header routes native drag to the resident window")
	ui.window_mode.update_drag(origin, false)
	check(ui.window_mode.dock_anchored, "release at screen bottom snaps back")
	ui.camp_dock.gui_input.emit(drag_press)
	ui.window_mode.update_drag(ui.window_mode._press_at + Vector2i(0, -8), true)
	window.position.y -= 80
	ui.window_mode.update_drag(origin, false)
	check(not ui.window_mode.dock_anchored, "release away from bottom keeps free mode")
	ui.camp_dock.gui_input.emit(drag_press)
	check(ui.window_mode._dragging and drag_targets.size() == 3, "free dock starts native drag immediately")
	ui.window_mode.update_drag(origin, false)
	check(ui.camp_dock.tooltip_text.is_empty(), "dock header has no drag instruction tooltip")
	check(ui.camp_dock._system_menu_btn.position.x > ui.nav.expedition.get_global_rect().end.x, "window controls stay to the right of camp facilities")
	await _test_exit_failure(ui.refs.quit)
	await capture("ui-camp-controls.png")
	var usable: Rect2i = ui.window_mode._usable(ui.window_mode._screen(window))
	window.position = ui.WindowMode.Layout.clamp_position(original_position + Vector2i(20, -80), window.size, usable)
	var moved_camp := window.position
	ui.window_mode.tick(0.6)
	check(window.position == moved_camp and moved_camp != original_position, "moved camp stays put through display polling")
	await click(ui.nav.roster)
	await click(ui.refs.compact_dock)
	check(ui.window_mode.compact and ui.floating_status.visible and not ui.refs.dock.visible and not ui.management_window.visible, "collapse leaves only the floating status window")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"BGM"))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ambient"))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX"))
		and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")),
		"the floating status window silences BGM/Ambient/SFX while keeping delicate UI interaction Foley available")
	check(ui.floating_status.team_a_pie.custom_minimum_size.x == ui.floating_status.team_a_caption.get_theme_font_size("font_size"),
		"the floating battle progress marker follows the status font size")
	check(window.get_window_id() == root_id and window.content_scale_size == ui.WindowMode.Layout.floating_canvas_size() and ui.floating_status.size == Vector2(ui.WindowMode.Layout.FLOATING_SIZE), "floating mode shrinks the native root surface to the floating card and its shadow gutter")
	check(ui.floating_status.heading.text == "营地休整" and ui.floating_status.heading.visible and ui.floating_status.find_child("Detail", true, false) == null, "idle floating view restores the camp heading")
	check(ui.floating_status._reminder_snapshot.has("bag") and ui.floating_status._reminder_snapshot.has("camp_hub"),
		"opening floating mode loads its extra snapshot domains")
	var reminders_snapshot: Dictionary = app.controller.model.snapshot()
	reminders_snapshot.camp.action.ok = false
	reminders_snapshot.camp_npcs.has_attention = false
	reminders_snapshot.achievements.pending_count = 0
	reminders_snapshot.metals = 0
	reminders_snapshot.camp_hub.ritual_active = false
	reminders_snapshot.camp_hub.caravan_active = true
	reminders_snapshot.camp_hub.caravan_offers = [{"bought": true}]
	reminders_snapshot.bag.unseen_count = 0
	ui.render(reminders_snapshot)
	check(ui.floating_status.reminder_label.text == "放松一下吧",
		"floating reminders show the relaxed empty state after all notices clear")
	check_layout("floating idle")
	await capture("ui-floating-idle.png")
	await click(ui.floating_status)
	check(drag_targets.size() == 4 and drag_targets[3] == window, "floating card background routes whole-card drag smoothly")
	await _test_exit_failure(ui.floating_status.quit_button)
	window.position = ui.WindowMode.Layout.clamp_position(window.position + Vector2i(-70, -50), window.size, usable)
	var moved_floating := window.position
	ui.window_mode.tick(0.6)
	check(window.position == moved_floating, "floating window does not snap back during polling")
	ui.expedition.set_battle({"stage_name": "第九关", "progress": 0.25}, 0)
	check(not ui.floating_status.heading.visible and ui.floating_status.team_a_caption.text == "第九关"
		and not ui.floating_status.team_b_caption.get_parent().visible, "a single active team shows its own banner and stage")
	var floating = ui.floating_status
	var camp_level: Control = ui.camp_dock.get_node("CampBadge/Level")
	check(floating.camp_button.get_global_rect().encloses(floating.level_label.get_global_rect())
		and floating.level_label._sky_mode
		and floating.level_label.number.get_theme_font_size("font_size") == camp_level.number.get_theme_font_size("font_size")
		and floating.level_label.stamp.get_theme_color("font_color") == camp_level.stamp.get_theme_color("font_color"),
		"floating camp shortcut uses the dock crest and level typography")
	check(floating.weather_icon.size == Vector2(16, 16)
		and floating.almanac_button.get_global_rect().encloses(floating.weather_icon.get_global_rect()),
		"the weather badge has its full native icon area inside the shortcut")
	check(floating.team_a_pie.visible and is_equal_approx(floating.team_a_pie.fraction, 0.25),
		"the active team shows its current battle progress")
	ui.expedition.set_battle({"stage_name": "第九关", "progress": 0.60}, 0)
	check(is_equal_approx(floating.team_a_pie.fraction, 0.60), "progress updates while the stage title stays the same")
	ui.expedition.set_battle({"finished": true, "settlement": {"won": false}}, 1)
	await frame()
	var left: Control = ui.floating_status.team_a_caption.get_parent()
	var right: Control = ui.floating_status.team_b_caption.get_parent()
	check(left.get_child(0).texture != null and right.get_child(0).texture != null
		and ui.floating_status.team_b_caption.text == "战败"
		and not floating.team_b_pie.visible
		and is_equal_approx(right.get_global_rect().position.x - left.get_global_rect().end.x,
			float(UI.Typography.field_gap(ui.floating_status.team_a_caption.get_theme_font_size("font_size")))),
		"both statuses use their banners with a clear gap")
	reminders_snapshot.camp.action.ok = true
	reminders_snapshot.camp_npcs.has_attention = true
	reminders_snapshot.achievements.pending_count = 12
	reminders_snapshot.metals = reminders_snapshot.metal_cap
	reminders_snapshot.camp_hub.caravan_offers = [{"bought": false}]
	reminders_snapshot.bag.unseen_count = 12
	ui.render(reminders_snapshot)
	await frame()
	var reminders: Label = ui.floating_status.reminder_label
	var registry := preload("res://scripts/contracts/floating_reminders.gd")
	var entries := registry.collect(reminders_snapshot, 1)
	check(entries.keys() == ["defeated", "achievements", "expansion", "neighbors", "metals", "caravan", "bag"],
		"the reminder registry keeps one entry per source in display priority order")
	check(reminders.text.begins_with("1 队战败") and reminders.text.contains("12 项功绩待领")
		and not reminders.text.contains("行囊") and not reminders.text.contains("…")
		and reminders.get_line_count() == 1,
		"floating reminders fit one line and omit complete lower-priority entries")
	check(ui.floating_status.size == Vector2(ui.WindowMode.Layout.FLOATING_SIZE)
		and reminders.get_global_rect().end.y <= ui.floating_status.progress_label.get_global_rect().position.y,
		"the reminder line fits above the countdown in the fixed floating window")
	var reminder_center: float = (left.get_global_rect().end.y + floating.progress_label.get_global_rect().position.y) * 0.5
	check(absf(reminders.get_global_rect().get_center().y - reminder_center) <= 1.0,
		"the reminder text sits vertically between the team header and countdown")
	await capture("ui-floating-reminders.png")
	reminders_snapshot.camp.action.ok = false
	reminders_snapshot.camp_npcs.has_attention = false
	reminders_snapshot.achievements.pending_count = 0
	reminders_snapshot.metals = 0
	reminders_snapshot.camp_hub.caravan_offers = [{"bought": true}]
	ui.render(reminders_snapshot)
	check(reminders.text.contains("行囊有 12 件新物"), "a previously omitted reminder appears when space frees up")
	ui.refresh_model_projection()
	var gold_before: int = app.controller.model.state.gold
	app.controller.model.camp_clock = 0.0
	app._process(Data.CAMP_PERIOD)
	check(app.controller.model.state.gold == gold_before + Data.camp_gold(int(app.controller.model.state.camp))
		and ui.floating_status.team_a_caption.text == "第九关"
		and ui.floating_status.progress_label.text == "%d秒" % ceili(ui.camp_progress.remaining),
		"camp production and its seconds readout stay visible alongside team status")
	check(idle(), "displaying a team snapshot cannot start combat")
	await capture("ui-floating-activity.png")
	ui.expedition.set_battle({}, 0)
	ui.expedition.set_battle({}, 1)
	check(ui.floating_status.heading.visible and ui.floating_status.progress.visible, "two idle teams restore the camp heading")
	await click(ui.floating_status.expedition_button)
	check(ui.management_window.visible and ui.active_page == "expedition" and ui.window_mode.compact, "floating expedition entry opens preparation while keeping the small window")
	await key(KEY_ESCAPE)
	check(not ui.management_window.visible and ui.floating_status.visible and idle(), "closing preparation returns to floating idle without combat")
	ui.show_modal("测试提示", "验证弹窗打开时的输入。")
	await click(ui.floating_status.expand_button, true, false, Vector2.INF, ui.refs.dock_blocker)
	check(ui.modal.visible and ui.window_mode.compact, "confirmation blocks expanding the resident window")
	await key(KEY_ESCAPE)
	check(window.gui_get_focus_owner() == ui.floating_status.expand_button, "closing confirmation restores focus to the visible floating controls")
	ui._save_settings()
	var config := ConfigFile.new()
	config.load(app.controller.preferences.path)
	var preferences: Dictionary = ui.window_mode.export_dock_preferences()
	check(not config.has_section_key("display", "dock") and preferences.positions.floating == moved_floating and preferences.positions.camp == moved_camp, "both positions remain in this session without persisting across launches")
	await click(ui.floating_status.expand_button)
	check(not ui.window_mode.compact and ui.refs.dock.visible and window.position == moved_camp and window.size == original_size, "expand restores the moved camp's original size and position")
	await click(ui.refs.compact_dock)
	check(window.position == moved_floating, "repeated collapse restores the floating position")
	await click(ui.floating_status.settings_button)
	check(ui.management_window.visible and ui.active_page == "settings", "floating settings entry remains reachable")
	ui._return_to_camp()
	ui._set_compact(false)
	ui.window_mode.restore_dock_preferences(preferences)
	ui._sync_dock_mode()
	check(ui.window_mode.compact and ui.floating_status.visible and window.position == moved_floating, "restoring an in-session snapshot preserves floating mode and position")
	ui.window_mode.restore_dock_preferences({"compact": true, "anchored": false, "positions": {"floating": Vector2i(-50000, -50000)}})
	check(usable.encloses(Rect2i(window.position, window.size)), "obsolete monitor coordinates recover to an accessible floating window")
	ui.window_mode.drag_handler = Callable()
	ui._set_compact(false)
	ui.window_mode.reset_layout()
	await _test_concealed()

func _wait_minimized(window: Window) -> void:
	var deadline := Time.get_ticks_msec()+2000
	while window.mode != Window.MODE_MINIMIZED and Time.get_ticks_msec()<deadline:
		await frame()

func _test_concealed() -> void:
	ui._return_to_camp()
	await frame()
	var window := ui.get_window()
	# A moved camp must return to its own position after leaving the system tray.
	ui.window_mode.dock_anchored = false
	window.position -= Vector2i(0, 64)
	await frame()
	var original_size := window.size
	var original_position := window.position
	var middle: float = (ui.nav.bag.get_global_rect().position.x + ui.nav.expedition.get_global_rect().end.x) / 2.0
	check(absf(middle - window.content_scale_size.x / 2.0) <= 1.0 and ui.nav.codex.get_rect().end.y <= ui.camp_dock.TOP, "bag, codex and expedition attach to the top centre of the scene")
	check(ui.refs.gold.position.y < 32 and ui.refs.gold.position.x > ui.nav.expedition.get_global_rect().end.x, "resources sit at the upper right sky band")
	check(ui.refs.hide_dock.position.y < 32 and ui.refs.hide_dock.position.x > ui.refs.gold.position.x, "eye control sits in the top-right hover utility strip")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var pixels := window.get_texture().get_image()
		check(pixels.get_pixel(pixels.get_width() / 3, 2).a > 0.99, "continuous paper header covers the former desktop gaps")
		var gap := Vector2(window.size.x / 3.0, 2)
		check(Geometry2D.is_point_in_polygon(gap, window.mouse_passthrough_polygon), "native input region follows the continuous paper header")
	ui.show_modal("测试提示", "验证弹窗打开时的输入。")
	await click(ui.camp_dock._topbar_ribbons.system_menu_btn, true, false, Vector2.INF, ui.refs.dock_blocker)
	check(not ui.window_mode.concealed and ui.modal.visible, "an active confirmation blocks access to the hide action")
	await key(KEY_ESCAPE)
	await click(ui.refs.hide_dock)
	check(ui.window_mode.concealed and not ui.refs.dock.visible and not ui.management_window.visible, "eye hides the scene")
	# 隐藏后窗口**真的不在屏幕上了**：macOS 保持无边框 1x1 空透明穿透视口 + 菜单栏常驻图标，其他平台最小化到托盘。
	if OS.get_name() == "macOS":
		check(ui.window_mode.is_hidden_to_tray() and window.borderless and not ui.refs.restore_dock.visible and window.size.x <= 4 and window.size.y <= 4,
			"macOS hidden mode silently parks a tiny borderless transparent window without a native titlebar")
	else:
		await _wait_minimized(window)
		check(window.mode == Window.MODE_MINIMIZED, "hidden mode takes the native window off the desktop instead of shrinking it")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "hidden silent background mode mutes Master completely")
	check(ui.window_mode.indicator != null and ui.window_mode.indicator.visible, "a tray indicator stays behind for recovery")
	var before: int = app.controller.model.state.gold
	app.controller.model.camp_clock = 0.0
	app._process(Data.CAMP_PERIOD)
	check(app.controller.model.state.gold == before + Data.camp_gold(int(app.controller.model.state.camp)) and idle(), "hidden camp keeps producing without starting a battle")
	var preferences: Dictionary = ui.window_mode.export_dock_preferences()
	check(preferences.concealed and preferences.positions.camp == original_position, "hiding preserves the scene's position in preferences")
	# 恢复入口在托盘上：这里直接触发托盘那条信号，等价于点图标。
	ui.window_mode.indicator.pressed.emit(MOUSE_BUTTON_LEFT, DisplayServer.mouse_get_position())
	await frame()
	var restore_deadline := Time.get_ticks_msec() + 2000
	while (window.mode != Window.MODE_WINDOWED or window.position != original_position or window.size != original_size) and Time.get_ticks_msec() < restore_deadline:
		await frame()
	check(not ui.window_mode.concealed and ui.refs.dock.visible and window.mode == Window.MODE_WINDOWED and window.position == original_position and window.size == original_size, "tray restores geometry %s (actual %s)" % [Rect2i(original_position, original_size), Rect2i(window.position, window.size)])
	check(ui.window_mode.indicator.visible == (OS.get_name() == "macOS"), "macOS keeps its menu bar entry after restoring; other platforms retire the tray icon")
	ui.window_mode.restore_dock_preferences(preferences)
	ui._sync_dock_mode()
	await frame()
	if OS.get_name() == "macOS":
		check(ui.window_mode.concealed and ui.window_mode.is_hidden_to_tray() and window.borderless and not ui.refs.restore_dock.visible and window.size.x <= 4 and window.size.y <= 4,
			"a saved hidden mode boots straight into silent macOS background mode")
	else:
		await _wait_minimized(window)
		check(ui.window_mode.concealed and window.mode == Window.MODE_MINIMIZED, "a saved hidden mode boots straight into the tray")
	ui.window_mode.indicator.pressed.emit(MOUSE_BUTTON_LEFT, DisplayServer.mouse_get_position())
	await frame()
	check_layout("scene strip")
	await capture("ui-camp-strip.png")
	await click(ui.nav.achievements)
	check(ui.management_window.visible and ui.active_page == "achievements", "restored dock accepts a facility click on the desktop")
	ui._return_to_camp()
	ui.window_mode.reset_layout()

func _test_exit_failure(button: Button) -> void:
	app.controller.saves.writable = false
	await click(button)
	check(ui.modal.visible and ui.refs.modal_title.text == "保存失败，仍要退出？", "quick exit preserves the game when its save fails")
	await key(KEY_ESCAPE)
	check(not ui.modal.visible and ui.is_inside_tree(), "cancelled exit leaves the current window available")
	ui.show_modal("测试提示", "验证弹窗打开时的输入。")
	var blocked_entry: Button = ui.camp_dock._topbar_ribbons.system_menu_btn if button == ui.refs.quit else button
	await click(blocked_entry, true, false, Vector2.INF, ui.refs.dock_blocker)
	check(ui.modal.visible and ui.refs.modal_title.text == "测试提示", "quick exit cannot bypass an active modal")
	await key(KEY_ESCAPE)
	app.controller.saves.writable = true
	app.controller.save(false)

func _test_successful_exit(compact: bool) -> void:
	ui._set_compact(compact)
	app.controller.model.state.gold += 17
	app.controller.refresh()
	var expected_gold: int = app.controller.model.state.gold
	var save_path: String = app.controller.saves.path
	# Read back the isolated save during actual scene teardown, not a mocked quit.
	ui.tree_exiting.connect(func():
		var restored: Dictionary = app.SaveStore.new(save_path).read()
		check(restored.get("gold", -1) == expected_gold, "quick exit saves current progress before closing the actual game")
		print("QUICK_EXIT_COMPLETE mode=%s checks=%d failures=%d" % ["floating" if compact else "camp", checks, failures]))
	await click(ui.floating_status.quit_button if compact else ui.refs.quit, false)

func _test_uniform_camp_scale() -> void:
	var saved_preferences: Dictionary = ui.get_preferences()
	var saved_metrics: Callable = ui.window_mode.screen_metrics
	for dpi in [1.5, 2.0]:
		var usable := Rect2i(0, 0, 2560, 1400)
		if not keyboard_input and DisplayServer.get_name() != "headless":
			# Keep the simulated resolution, but anchor the dock to the real
			# bottom edge. Windows clips physical pointer positions off screen.
			var host := DisplayServer.screen_get_usable_rect(ui.get_window().current_screen)
			usable.position = Vector2i(host.position.x, host.end.y - usable.size.y)
		ui.window_mode.screen_metrics = func(_screen): return {"usable": usable, "scale": dpi}
		ui.window_mode.dock_anchored = true
		ui.window_mode.set_scale(0.0)
		await frame()
		var baseline_size: Vector2i = ui.get_window().size
		var baseline_canvas: Vector2i = ui.get_window().content_scale_size
		var baseline_art: Array = ui.nav.roster.piece_rects()
		for index in range(1, ui.SCALE_OPTIONS.size()):
			var fraction: float = ui.SCALE_OPTIONS[index]
			ui.refs.ui_scale.select(index)
			ui.refs.ui_scale.item_selected.emit(index)
			await frame()
			var extent: Vector2i = ui.get_window().size
			check(absi(extent.x - roundi(baseline_size.x * fraction)) <= 1 and absi(extent.y - roundi(baseline_size.y * fraction)) <= 1, "camp width and height shrink together: %s / DPI %s" % [fraction, dpi])
			check(ui.get_window().content_scale_size == baseline_canvas and ui.nav.roster.piece_rects() == baseline_art, "camp scaling preserves its complete logical composition: %s / DPI %s" % [fraction, dpi])
			await click(ui.nav.roster)
			check(ui.management_window.visible and ui.active_page == "roster", "scaled entrance opens its management panel: %s / DPI %s" % [fraction, dpi])
			ui._return_to_camp()
		ui._set_compact(true)
		ui._set_compact(false)
		await frame()
		check(ui.get_window().size.x == roundi(baseline_size.x * 0.5) and ui.get_window().content_scale_size == baseline_canvas, "floating restore retains the camp scale and composition")
		var config := ConfigFile.new()
		check(config.load(app.controller.preferences.path) == OK and config.get_value("display", "dock_scale", 0.0) == 0.5, "camp size is saved separately from the old DPI override")
	ui.window_mode.screen_metrics = saved_metrics
	ui.apply_preferences({"ui_scale": 2.0})
	check(ui.window_mode.ui_scale == 0.0, "old 200-percent DPI preference migrates to the default full-width camp")
	ui.apply_preferences(saved_preferences)
	ui._save_settings()
	await frame()

func _test_adaptive_windows(interaction := true) -> void:
	var profiles := [
		["1366-100", Vector2i(1366, 728), 1.0],
		["1366-125", Vector2i(1366, 728), 1.25],
		["1080p-150", Vector2i(1920, 1040), 1.5],
		["small-125", Vector2i(1024, 728), 1.25],
		["minimum", Vector2i(800, 560), 1.0],
		["2k-150", Vector2i(2560, 1400), 1.5],
		["ultrawide-100", Vector2i(3440, 1400), 1.0],
		["4k-200", Vector2i(3840, 2080), 2.0],
	]
	var actual := DisplayServer.screen_get_usable_rect(ui.get_window().current_screen)
	for profile in profiles:
		if profile[1].x > actual.size.x or profile[1].y > actual.size.y:
			print("SKIP graphical profile ", profile[0], ": larger than host display; pure layout checks still cover it")
			continue
		# Render the requested metrics without changing Windows display preferences.
		var usable := Rect2i(actual.position, profile[1])
		ui._set_compact(false)
		ui.window_mode.screen_metrics = func(_screen): return {"usable": usable, "scale": profile[2]}
		ui.window_mode.set_scale(0.0)
		await frame()
		check(usable.encloses(Rect2i(ui.get_window().position, ui.get_window().size)), "adaptive dock fits " + profile[0])
		check(ui.get_window().position.x == usable.position.x and ui.get_window().size.x == usable.size.x and ui.get_window().position.y + ui.get_window().size.y == usable.end.y, "camp fills the bottom edge at " + profile[0] + " actual=" + str(Rect2i(ui.get_window().position, ui.get_window().size)) + " usable=" + str(usable))
		var scenery_rect: Rect2 = ui.camp_dock.scenery.get_rect()
		check(scenery_rect.is_equal_approx(Rect2(Vector2.ZERO, ui.camp_dock.size)) and ui.camp_dock.scenery.mouse_filter == Control.MOUSE_FILTER_IGNORE, "camp scenery fills the scene strip without covering navigation at " + profile[0])
		var groups_fit := true
		var entrances := [ui.nav.roster, ui.nav.forge, ui.nav.camp, ui.nav.achievements, ui.nav.pvp]
		for i in entrances.size():
			var entrance: Button = entrances[i]
			for rect in entrance.piece_rects():
				groups_fit = groups_fit and Rect2(Vector2.ZERO, entrance.size).encloses(rect)
			for j in range(i + 1, entrances.size()):
				groups_fit = groups_fit and not entrance.get_rect().intersects(entrances[j].get_rect())
		check(groups_fit, "building groups remain inside separate entrance hit areas at " + profile[0])
		check(scenery_rect.encloses(ui.camp_dock.foreground_scenery.get_rect()) and ui.camp_dock.foreground_scenery.position.y >= ui.camp_dock.TOP and ui.camp_dock.foreground_scenery.mouse_filter == Control.MOUSE_FILTER_IGNORE, "foreground decorations fit the strip and leave entrances clickable at " + profile[0])
		for page in ui.PAGE_NAMES:
			ui._navigate(page)
			await frame()
			check(ui.management_window.unresizable and ui.management_window.content_scale_size == ui.WindowMode.Layout.management_canvas_size(), "fixed management canvas at %s on %s" % [profile[0], page])
			check_layout(profile[0] + " " + page)
		ui._navigate("roster")
		ui.refs.roster_scroll.scroll_vertical = 0
		await capture("ui-adaptive-" + profile[0] + ".png")
		ui._return_to_camp()
		await capture("ui-dock-" + profile[0] + ".png")
		if interaction:
			await click(ui.nav.roster)
			check(ui.management_window.visible and ui.active_page == "roster", "dock facility opens panel at " + profile[0])
			var before: int = app.controller.model.member_by_id("knight").level
			app.controller.model.state.gold = 100000
			# Each display profile tests one reachable action, not cumulative progression.
			app.controller.model.member_by_id("knight").level = 1
			before = 1
			app.controller.refresh()
			ui._select_hero("knight")
			ui.refs.roster_browser.journal_tabs.current_tab=0
			await frame()
			await click(ui.refs.upgrade)
			check(app.controller.model.member_by_id("knight").level == before + 1, "fixed growth action remains reachable at " + profile[0])
		else:
			ui._navigate("roster")
		ui.show_modal("测试提示", "验证弹窗打开时的输入。")
		await frame()
		check_layout(profile[0] + " dialog")
		if interaction:
			await click(ui.refs.modal_ok)
			check(not ui.modal.visible, "dialog confirmation reachable at " + profile[0])
		else:
			ui._close_modal()
		ui._set_compact(true)
		await frame()
		check(usable.encloses(Rect2i(ui.get_window().position, ui.get_window().size)), "floating geometry fits " + profile[0])
		check_layout(profile[0] + " floating")
		await capture("ui-floating-" + profile[0] + ".png")
		if interaction:
			await click(ui.floating_status.expand_button)
			check(not ui.window_mode.compact and ui.refs.dock.visible, "expand works at " + profile[0])
		else:
			ui._set_compact(false)
		# Real minimization and tray recovery are exercised on the physical desktop.
		var fallback: Rect2i = ui.WindowMode.Layout.plan(usable, profile[2]).concealed
		check(usable.encloses(fallback) and fallback.size == Vector2i(Vector2(40, 40) * float(profile[2])), "concealed fallback fits " + profile[0])
	# Live metric change, not a reset: preserve logical UI sizing and recover position.
	ui.management_window.position = Vector2i(-5000, -5000)
	ui.window_mode.screen_metrics = func(_screen): return {"usable": Rect2i(actual.position, Vector2i(1366, 728)), "scale": 1.25}
	ui.window_mode.tick(0.6)
	await frame()
	check(Rect2i(actual.position, Vector2i(1366, 728)).encloses(Rect2i(ui.management_window.position, ui.management_window.size)), "display change recovers off-screen panel")
	# Old centered coordinates must not override the current monitor's bottom edge.
	var smaller := Rect2i(actual.position, Vector2i(1024, 728))
	var larger := Rect2i(actual.position, Vector2i(1920, 1040))
	ui.window_mode.screen_metrics = func(_screen): return {"usable": smaller, "scale": 1.0}
	ui.window_mode.restore_dock_preferences({"anchored": true, "positions": {"camp": actual.position + Vector2i(180, 300)}})
	ui._sync_dock_mode()
	await frame()
	var window := ui.get_window()
	check(window.size.x == smaller.size.x and window.position == Vector2i(smaller.position.x, smaller.end.y - window.size.y), "old centered preferences reopen a full-width bottom dock")
	ui._set_compact(true)
	ui.window_mode.screen_metrics = func(_screen): return {"usable": larger, "scale": 1.5}
	ui.window_mode.tick(0.6)
	ui._set_compact(false)
	await frame()
	check(window.size.x == larger.size.x and window.position == Vector2i(larger.position.x, larger.end.y - window.size.y), "expanding after a resolution and DPI change fills the new bottom edge")
	ui._set_concealed(true)
	ui.window_mode.screen_metrics = func(_screen): return {"usable": smaller, "scale": 1.25}
	ui.window_mode.tick(0.6)
	ui._set_concealed(false)
	await frame()
	check(window.size.x == smaller.size.x and window.position == Vector2i(smaller.position.x, smaller.end.y - window.size.y), "eye restore after a display change uses the new full-width dock")
	ui.window_mode.screen_metrics = Callable()
	ui._navigate("settings")
	ui.refs.ui_scale.select(2)
	ui.refs.ui_scale.item_selected.emit(2)
	await frame()
	var config := ConfigFile.new()
	check(config.load(app.controller.preferences.path) == OK and config.get_value("display", "dock_scale", 0.0) == 0.7, "camp scale selection persists separately from game progress")
	check(ui.window_mode.ui_scale == 0.7, "camp scale selection updates window sizing")
	ui.window_mode.set_scale(0.0)
	ui.refs.ui_scale.select(0)
	ui._save_settings()
	ui.window_mode.reset_layout()

func _test_pinned_input() -> void:
	ui._return_to_camp()
	ui.refs.pinned.button_pressed = false
	await key(KEY_5)
	var window: Window = ui.management_window
	var original_rect := Rect2i(window.position, window.size)
	var motion: bool = ui.refs.motion.button_pressed
	var original_motion := motion
	await _check_native_panel_input("before pinning")
	for enabled in [true, false, true]:
		await click(ui.refs.pinned)
		check(ui.window_mode.pinned == enabled, "pin toggle updates the window controller: " + str(enabled))
		if DisplayServer.get_name() != "headless":
			check(window.always_on_top == enabled and ui.get_window().always_on_top, "pin toggle changes only management stacking: " + str(enabled))
		check(window.visible and not window.mouse_passthrough and Rect2i(window.position, window.size) == original_rect, "pin toggle preserves visible panel geometry and mouse input: " + str(enabled))
		check(window.gui_get_focus_owner() == ui.refs.pinned, "pin toggle preserves keyboard focus")
		await _check_native_panel_input("after pin toggle " + str(enabled))
		await click(ui.refs.motion)
		motion = not motion
		check(ui.refs.motion.button_pressed == motion, "another setting still responds after pin toggle")
		var native_id := window.get_window_id()
		ui.window_mode.set_pinned(window, enabled)
		check(window.get_window_id() == native_id, "reapplying the same pin setting does not recreate the window")
	ui._return_to_camp()
	ui.refs.pinned.button_pressed = false
	check(not window.visible, "changing a hidden panel's pin setting does not open it")
	ui.refs.pinned.button_pressed = true
	await key(KEY_5)
	await _check_native_panel_input("after reopening a pinned panel")
	await key(KEY_ESCAPE)
	check(not window.visible, "pinned panel remains closable")
	await key(KEY_5)
	ui.refs.motion.button_pressed = original_motion

func _check_native_panel_input(context: String) -> void:
	if DisplayServer.get_name() != "Windows":
		return
	# Native hit testing catches a stale visible drawing that push_input cannot.
	var window: Window = ui.management_window
	if keyboard_input and not window.always_on_top:
		print("SKIP unpinned OS hit test in keyboard mode; other applications can cover this window")
		return
	window.grab_focus()
	await ui.get_tree().create_timer(0.2).timeout
	var scale := Vector2(window.size) / Vector2(window.content_scale_size)
	for control in [ui.refs.pinned]:
		var point := window.position + Vector2i(control.get_global_rect().get_center() * scale)
		check(DisplayServer.get_window_at_screen_position(point) == window.get_window_id(), "native mouse targets management " + context)

func check_layout(context: String) -> void:
	var good := true
	for button in ui.find_children("*", "BaseButton", true, false):
		if not button.is_visible_in_tree() or not button.get_window().visible:
			continue
		var viewport: Rect2 = button.get_viewport().get_visible_rect()
		var visible_rect: Rect2 = button.get_global_rect()
		var clipped := false
		var parent: Node = button.get_parent()
		while parent != null:
			# Pooled route buttons may extend beyond their deliberately clipped
			# horizontal viewport. Validate the visible part, not the world rect.
			if parent.get_script() == preload("res://scripts/views/expedition/world/expedition_map.gd") and parent.scrolling_route:
				visible_rect=visible_rect.intersection(parent.get_global_rect())
			if parent is Control and parent.clip_contents and not parent is ScrollContainer:
				visible_rect = visible_rect.intersection(parent.get_global_rect())
			if parent is ScrollContainer and not parent.get_global_rect().encloses(visible_rect):
				clipped = true
				var clip_rect: Rect2 = parent.get_global_rect()
				var button_rect: Rect2 = visible_rect
				if button_rect.has_area() and (button_rect.position.x < clip_rect.position.x - 1 or button_rect.end.x > clip_rect.end.x + 1):
					good = false
					print("HORIZONTAL CLIP: ", context, " / ", button.text)
			parent = parent.get_parent()
		if visible_rect.has_area() and not clipped and not viewport.grow(1).encloses(visible_rect):
			good = false
			print("OVERFLOW: ", context, " / ", button.text, " / ", button.get_global_rect())
	check(good, "visible buttons fit viewport: " + context)

func capture(filename: String) -> void:
	await frame()
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	if capture_dir.is_empty():
		capture_dir = ProjectSettings.globalize_path("user://ui-smoke/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		print("UI_SMOKE_CAPTURE_DIR ", capture_dir)
	var path := capture_dir.path_join(filename)
	var result := DirAccess.make_dir_recursive_absolute(capture_dir)
	if result == OK:
		result = active_viewport().get_texture().get_image().save_png(path)
	check(result == OK and FileAccess.file_exists(path), "screenshot %s (%s, %d)" % [path, error_string(result), result])

func _test_achievement_book() -> void:
	var model = app.controller.model
	var original: Dictionary = model.export_state()
	check(ui.nav.has("achievements") and ui.nav.achievements.visible and ui.nav.achievements.caption == "功绩阁", "achievement book has a permanent building entrance")
	check(ui.nav.achievements.art_nodes()[0].texture != null and ui.nav.achievements.art_nodes()[0].texture.get_width() > 0, "achievement hall renders its procedural pavilion artwork")
	await capture("ui-achievement-camp.png")
	check(ui.find_children("AchievementNotice","",true,false).is_empty(), "achievement unlocks have no floating window")
	await click(ui.nav.achievements)
	check(ui.active_page == "achievements" and ui.management_window.visible, "camp achievement entrance opens its own management page")
	var book = ui.achievement_page
	if book == null:
		check(false, "achievement page must be mounted before inspecting badges")
		return
	check(book.cards.size() == Data.ACHIEVEMENTS.size(), "every achievement has a badge, progress and status card")
	# 美术图标只覆盖**公开**成就。秘闻刻意不进美术清单（文件名就是剧透），
	# 它们靠 badge 自己画的封印显示，未解锁时还要把奖励藏起来。
	var public_ids: Array = []
	for entry in Data.ACHIEVEMENTS:
		if not bool(entry.get("hidden", false)):
			public_ids.append(str(entry.id))
	var designs := {}
	for id in public_ids:
		var badge = book.cards[id].badge
		check(badge.ARTWORK.has(id), "generated samurai artwork exists for " + str(id))
		var path := String(badge.ARTWORK.get(id, ""))
		check(not path.is_empty() and ResourceLoader.exists(path, "Texture2D"), "badge texture exists for " + str(id))
		designs[path] = true
	check(designs.size() == public_ids.size(),
		"all %d public achievements use distinct generated samurai images" % public_ids.size())
	var sealed_ok := true
	var secret_total := 0
	for entry in Data.ACHIEVEMENTS:
		if not bool(entry.get("hidden", false)):
			continue
		secret_total += 1
		var seal: Dictionary = book.cards[str(entry.id)]
		sealed_ok = sealed_ok and seal.badge.secret and seal.badge.is_masked() and not seal.badge.is_unlocked() \
			and seal.panel.is_masked() and not bool(seal.reward.visible) and not bool(seal.bar.visible) \
			and seal.status.text == "尚未发现"
	check(sealed_ok and secret_total > 0,
		"locked secrets show a seal with no reward and no progress bar")
	model.state.achievements = []
	model.state.pending_achievement_rewards = []
	model.state.gold = 0
	app.controller.refresh()
	model.state.camp = 10
	model.state.gold = 10000
	model._check_achievements()
	app.controller.refresh()
	ui.tick_display(0)
	await frame()
	var unclaimed_wood: int = model.state.wood
	check(ui.nav.achievements.attention_active and model.state.pending_achievement_rewards.size()==3, "three unlocks activate the hall attention dot")
	var plaque: Panel = ui.nav.achievements.get_node("Plaque")
	var caption: Label = plaque.get_node("Content/Caption")
	var icon: TextureRect = plaque.get_node("Content/Icon")
	var hall_group := icon.get_rect().merge(caption.get_rect())
	check(ui.nav.achievements.attention_color == Color("e8b95a") and caption.get_node_or_null("PendingReward") == null, "the hall uses only the yellow corner dot")
	for key in ["roster", "forge", "camp", "achievements", "pvp"]:
		var sign: Panel = ui.nav[key].get_node("Plaque")
		var symbol: Control = sign.get_node("Content/Icon")
		var title: Label = sign.get_node("Content/Caption")
		var group := symbol.get_global_rect().merge(title.get_global_rect())
		check(group.get_center().distance_to(sign.get_global_rect().get_center()) <= 0.5, "icon and title center together on the plaque: " + key)
		var gap := UI.Typography.inline_gap(title.get_theme_font_size("font_size"))
		check(is_equal_approx(title.position.x - symbol.get_rect().end.x, gap), "the plaque uses the shared icon and text spacing: " + key)
	ui._return_to_camp()
	await frame()
	await capture("ui-achievement-camp.png")
	await click(ui.nav.achievements)
	check(model.state.wood == unclaimed_wood and ui.nav.achievements.attention_active, "entering the hall preserves outstanding rewards")
	await capture("ui-achievement-unlock.png")
	await activate_claim(book.cards.camp_5)
	check(model.state.wood == unclaimed_wood + int(model.Achievements.reward_of("camp_5").wood) and book.cards.camp_5.status.text=="已领取" and not book.cards.camp_5.claim.visible, "claiming a card credits the reward and marks it collected")
	check(ui.nav.achievements.attention_active, "the hall keeps its dot while other rewards are waiting")
	await activate_claim(book.cards.camp_10)
	await activate_claim(book.cards.gold_10000)
	check(not ui.nav.achievements.attention_active and model.state.pending_achievement_rewards.is_empty(), "claiming the final reward clears the hall dot")
	check(hall_group.is_equal_approx(icon.get_rect().merge(caption.get_rect())), "collecting the final reward keeps the plaque title in place")
	await click(book.stage_boxes[2].button)
	check(not book.cards.camp_5.panel.visible and book.cards.gear_5.panel.visible and book.stage_boxes[2].button.button_pressed, "training category selects its achievements with a persistent active state")
	await frame()
	await capture("ui-achievements-training.png")
	await click(book.stage_boxes[1].button)
	check(book.cards.camp_5.panel.visible and not book.cards.gear_5.panel.visible, "camp category filters the same achievement grid")
	await click(book.stage_boxes[0].button)
	model.state.gold = 0
	app.controller.refresh()
	check(book.cards.gold_10000.badge.is_unlocked() and book.cards.gold_10000.bar.value == 10000, "spending gold keeps its earned seal and completed progress")
	ui.refs.motion.set_pressed_no_signal(true)
	ui._sync_portrait_playback()
	check(not book.cards.camp_5.badge.is_processing(), "reduce motion stops badge animation immediately")
	await capture("ui-achievements.png")
	ui.refs.motion.set_pressed_no_signal(false)
	ui._sync_portrait_playback()
	await key(KEY_6)
	check(ui.active_page == "achievements", "keyboard shortcut 6 opens the achievement book")
	ui._return_to_camp()
	await frame()
	check(not book.cards.camp_5.badge.is_processing(), "hidden management window stops achievement animation")
	model.restore_state(original)
	app.controller.refresh()
	check(ui.nav.achievements.attention_active == (not model.state.pending_achievement_rewards.is_empty()), "restoring the session restores its correct reward indicator")


func activate_claim(card: Dictionary) -> void:
	await click(ui.achievement_page.stage_boxes[card.stage].button)
	if keyboard_input:
		card.panel.grab_focus()
		await key(KEY_ENTER)
	else:
		await click(card.claim)
