extends RefCounted
## Reconciles the recruit row controls against the camp page projection.

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")

static func present(host: Control, presentation: Dictionary) -> void:
	if host.visitors == null or presentation.is_empty():
		return
	var rows: Array = presentation.get("lobby", [])
	host.present_courtyard_visitors(rows)
	var cost := int(presentation.get("lobby_cost", GameCatalogView.lobby_refresh_cost()))
	var free := bool(presentation.get("lobby_free", false))
	var swap_state: Dictionary = presentation.get("lobby_refresh", {})
	if host.swap != null:
		host.swap.disabled = rows.is_empty() or not bool(swap_state.get("ok", false))
		var detail := GameText.camp_ui("camp_lobby_presenter.present.swap_free") if free else (
			GameText.camp_ui("camp_lobby_presenter.present.host_swap_text_2", true) % CopyFormat.amount_short_exact(cost))
		host.swap_caption.set_detail(detail)
	if host.visitors_panel != null and not host.visitors_panel.visible:
		return
	var signature := JSON.stringify(rows)
	if signature == host.lobby_signature:
		# Candidate identity can stay unchanged while money or capacity changes.
		for index in rows.size():
			var action: Button = host.visitors.get_child(index).get_child(-1)
			_update_lobby_action(presentation, action, rows[index], int(presentation.get("recruit_cost", 0)))
		return
	var previous_rows: Array = []
	if not host.lobby_signature.is_empty():previous_rows = JSON.parse_string(host.lobby_signature)
	var changed_talents := {}
	for entry in rows:
		for previous in previous_rows:
			if str(entry.id)==str(previous.id) and entry.get("talent_tiers",{})!=previous.get("talent_tiers",{}):
				changed_talents[str(entry.id)] = true
	host.lobby_signature = signature
	for child in host.visitors.get_children():
		host.visitors.remove_child(child)
		child.queue_free()
	if rows.is_empty():
		var empty := Label.new()
		UI.set_copy(empty, GameText.camp_ui("camp_lobby_presenter.present.empty_text"))
		empty.theme_type_variation = "CaptionLabel"
		UI.set_ink(empty, UI.MUTED)
		host.visitors.add_child(empty)
		return
	var recruit_cost := int(presentation.get("recruit_cost", 0))
	for entry in rows:
		var card := _lobby_card(host, presentation, entry, recruit_cost)
		host.visitors.add_child(card)
		if changed_talents.has(str(entry.id)):
			var talent: Label = card.get_node("Identity/Talents")
			var original_text := talent.text
			UI.set_ink(talent, UI.GREEN)
			talent.text += GameText.camp_ui("camp_lobby_presenter.present")
			if host.lobby_motion != null:host.lobby_motion.pulse(talent)
			var clear_highlight := Timer.new()
			clear_highlight.one_shot = true
			clear_highlight.wait_time = 2.5
			talent.add_child(clear_highlight)
			clear_highlight.timeout.connect(func():
				UI.set_copy(talent, original_text)
				UI.set_ink(talent, Color("665746"))
				clear_highlight.queue_free())
			clear_highlight.start()
	if host.active_drawer == "visitors" and host.recruit_drawer_open and not host.selected_candidate_id.is_empty():
		host.select_candidate(host.selected_candidate_id, false)


## 一张新人卡：左边是"这个人是谁 + 天赋三档"，右边是招募按钮。
## 天赋写成三档的名字（普通/良好/出众），不写小数点 —— 档位是离散的，
## 玩家要能一眼看出"这个人体质出众"，而不是去比 1.05 和 1.12。
static func _lobby_card(host: Control, presentation: Dictionary, entry: Dictionary, cost: int) -> Control:
	var hero: Dictionary = entry.get("hero", {})
	var candidate_id := str(entry.id)
	var card := HBoxContainer.new()
	card.set_meta("candidate_id", candidate_id)
	card.set_meta("selected", host.selected_candidate_id == candidate_id)
	card.custom_minimum_size = Vector2(0, 76)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_spacing(card, 10)
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			host.select_candidate(candidate_id)
			if host.lobby_audio != null:
				host.lobby_audio.play("paper", -16.0))
	card.draw.connect(func():
		var r := Rect2(Vector2.ZERO, card.size.floor())
		if r.size.x > 12.0 and r.size.y > 12.0:
			var is_sel := bool(card.get_meta("selected", false))
			# Pure borderless recessed tatami washi seat with vermilion selection cushion!
			card.draw_rect(r, Color("efe4c9") if is_sel else Color("e4d9c2"))
			card.draw_rect(Rect2(0.0, 0.0, r.size.x, 2.0), Color(0.28, 0.20, 0.12, 0.11))
			card.draw_rect(Rect2(0.0, r.size.y - 1.0, r.size.x, 1.0), Color(1.0, 0.99, 0.94, 0.56))
			card.draw_rect(Rect2(0.0, 3.0, 4.0 if is_sel else 2.5, maxf(4.0, r.size.y - 6.0)), Color("9e4232") if is_sel else Color("a88e6b")))
	var spacer_l := Control.new()
	spacer_l.custom_minimum_size = Vector2(4, 0)
	spacer_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(spacer_l)
	var visual := str(hero.get("visual_id",""))
	var inspect := Button.new()
	inspect.name = "Inspect"
	inspect.theme_type_variation = "QuietButton"
	inspect.custom_minimum_size = Vector2(56, 68)
	inspect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inspect.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	inspect.pressed.connect(host.inspect_requested.emit.bind(candidate_id))
	card.add_child(inspect)
	var actor := preload("res://scripts/views/shared/characters/pixel_actor.gd").new()
	actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actor.ground_ratio = 0.92
	actor.preserve_relative_size = true
	actor.focus_idle_camera = true
	actor.max_display_size = Vector2(52.0, 62.0)
	actor.scale_step = 0.5
	actor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inspect.add_child(actor)
	if host.character_library != null and not visual.is_empty():
		actor.set_visual(host.character_library, visual)
		actor.set_motion_enabled(host.motion_enabled)
	var text := VBoxContainer.new()
	text.name = "Identity"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.set_spacing(text, 2)
	card.add_child(text)
	var title := Label.new()
	var hero_name := String(hero.get("name", "?"))
	var hero_job := String(hero.get("job", ""))
	UI.set_copy(title, CopyFormat.meta(hero_name, hero_job) if not hero_job.is_empty() and hero_job != hero_name else hero_name)
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.theme_type_variation = "SectionLabel"
	UI.set_ink(title, Color("34291f"))
	text.add_child(title)
	var member_data: Dictionary = presentation.get("members", {}).get(str(entry.id), {})
	var mat_name := str(member_data.get("material_name", ""))
	if not mat_name.is_empty():
		var yield_line := Label.new()
		UI.set_copy(yield_line, GameText.camp_ui("camp_lobby_presenter.lobby_card.yield_line_text") % mat_name)
		yield_line.theme_type_variation = "CaptionLabel"
		UI.set_ink(yield_line, Color("8a5222"))
		text.add_child(yield_line)
	var tiers: Dictionary = entry.get("talent_tiers", {})
	var talent := Label.new()
	talent.name = "Talents"
	talent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(talent, GameText.camp_ui("camp_lobby_presenter.lobby_card.talent_text") % [
		String(tiers.get("hp", "")), String(tiers.get("atk", "")), String(tiers.get("spd", ""))])
	talent.theme_type_variation = "CaptionLabel"
	talent.add_theme_constant_override("line_spacing", 4)
	UI.set_ink(talent, Color("665746"))
	var highlights: Array[String] = []
	for key in ["hp","atk","spd"]:
		if str(tiers.get(key, Glossary.TALENT_TIERS["plain"])) != Glossary.TALENT_TIERS["plain"]:
			highlights.append({"hp":GameText.camp_ui("camp_lobby_presenter.lobby_card.hp"),"atk":GameText.camp_ui("camp_lobby_presenter.lobby_card.atk"),"spd":GameText.camp_ui("camp_lobby_presenter.lobby_card.spd")}[key]+str(tiers[key]))
	talent.mouse_filter = Control.MOUSE_FILTER_PASS
	UI.set_copy(talent, CopyFormat.join_meta(highlights) if not highlights.is_empty() else GameText.camp_ui("camp_lobby_presenter.lobby_card.talent_text_2"))
	text.add_child(talent)
	var availability := Label.new()
	availability.theme_type_variation = "CaptionLabel"
	availability.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	availability.add_theme_constant_override("line_spacing", 4)
	UI.set_ink(availability, Color("b03f2c"))
	text.add_child(availability)
	var action := Button.new()
	action.name = "Recruit"
	action.set_meta("availability_label",availability)
	action.theme_type_variation = &"CaptionButton"
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action.custom_minimum_size = Vector2(96, 32)
	action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.button_icon(action,"coin",16)
	_update_lobby_action(presentation, action, entry, cost)
	# 招募就是普通的 recruit 动作，走的是同一条 _perform 通路，不另开一套规则。
	action.pressed.connect(func(): host.recruit_requested.emit(String(entry.get("id", ""))))
	card.add_child(action)
	return card


static func _update_lobby_action(presentation: Dictionary, action: Button, entry: Dictionary, cost: int) -> void:
	var id := str(entry.get("id", ""))
	var offer: Dictionary = presentation.get("members", {}).get(id, {}).get("actions", {}).get("recruit", {})
	var unlocked := bool(entry.get("unlocked", false))
	UI.set_copy(action, GameText.camp_ui("camp_lobby_presenter.update_lobby_action.action_text") % CopyFormat.amount_short_exact(int(offer.get("cost", cost))) if unlocked else GameText.camp_ui("camp_lobby_presenter.update_lobby_action.action_text_2"))
	action.disabled = not bool(offer.get("ok", false))
	if not action.disabled:
		UI.style_estate_seal_button(action, 10.0, 4.0)
	else:
		UI.style_estate_button(action, 10.0, 4.0)
	if action.has_meta("availability_label"):
		var explanation: Label = action.get_meta("availability_label")
		var shared_capacity := int(presentation.roster_count)>=int(presentation.roster_limit)
		var shared_gold := int(presentation.get("gold",0))<int(presentation.get("recruit_cost",0))
		UI.set_copy(explanation, str(offer.get("reason", entry.get("unlock_text", GameText.camp_ui("camp_lobby_presenter.update_lobby_action.fallback_reason")))))
		explanation.visible = action.disabled and (not unlocked or (not shared_capacity and not shared_gold))


static func install_growth_routes(host: Control, facility: Callable, member: Callable) -> void:
	host.growth_member_route = member
	if is_instance_valid(host.growth_market_button):
		host.growth_build_button.show()
		host._sync_growth_controls()
		return
	host.growth_market_button = Button.new()
	host.growth_market_button.name = "OpenRecruitMarket"
	host.swap.get_parent().add_child(host.growth_market_button)
	UI.set_copy(host.growth_market_button, GameText.five_class("sheet.market"))
	UI.style_seal_button(host.growth_market_button)
	host.growth_market_button.pressed.connect(_route_lesson.bind(host, facility, "recruit", "market"))
	host.growth_stock_button = Button.new()
	host.growth_stock_button.name = "OpenProduction"
	host.swap.get_parent().add_child(host.growth_stock_button)
	UI.set_copy(host.growth_stock_button, GameText.five_class("nav.stock"))
	UI.style_cedar_slip_button(host.growth_stock_button)
	host.growth_stock_button.pressed.connect(facility.bind("stock"))
	host.growth_build_button = Button.new()
	host.growth_build_button.name = "ManageCampBuildings"
	host.expansion.add_child(host.growth_build_button)
	host.expansion.move_child(host.growth_build_button, 0)
	UI.set_copy(host.growth_build_button, GameText.five_class("nav.camp"))
	UI.style_seal_button(host.growth_build_button)
	host.growth_build_button.pressed.connect(_route_lesson.bind(host, facility, "campfire", "camp"))
	host.room_changed.connect(host._sync_growth_controls)
	host._sync_growth_controls()


static func clear_growth_routes(host: Control) -> void:
	host.growth_member_route = Callable()
	if not is_instance_valid(host.growth_market_button): return
	for button: Button in [host.growth_build_button, host.growth_market_button, host.growth_stock_button]:
		button.hide()
	for key: String in ["CampUpgrade", "CampReason", "Costs", "CostHeading"]:
		var control := host.expansion.get_node_or_null(key) as Control
		if control != null: control.show()


static func _route_lesson(host: Control, facility: Callable, feature: String, area: String) -> void:
	var summary: Dictionary = host._full_snapshot.get("camp_hub", {}).get("guide_summary", {})
	if summary.get("features", {}).get(feature, true):
		facility.call(area)
	else:
		host.lesson_requested.emit(feature)


static func _sync_growth_controls(host: Control) -> void:
	if not host.growth_member_route.is_valid(): return
	var summary: Dictionary = host._full_snapshot.get("camp_hub", {}).get("guide_summary", {})
	var features: Dictionary = summary.get("features", {})
	for step: Dictionary in summary.get("steps", []):
		if step.id not in ["campfire", "recruit"]:
			continue
		var button: Button = host.growth_build_button if step.id == "campfire" else host.growth_market_button
		var caption := GameText.five_class("nav.camp" if step.id == "campfire" else "sheet.market")
		if not features.get(step.id, true):
			caption = GameText.interface("beginner_guide.preview") % [caption, step.stage] if step.status == "locked" else GameText.interface("beginner_guide.study") % caption
		UI.set_copy(button, caption)
	host.growth_market_button.visible = host.active_drawer == "visitors"
	host.growth_stock_button.visible = host.active_drawer == "store"
	host.swap.hide()
	for key: String in ["CampUpgrade", "CampReason", "Costs", "CostHeading"]:
		var control := host.expansion.get_node_or_null(key) as Control
		if control != null: control.hide()


static func _on_teahouse_candidate_clicked(host: Control, hero_id: String) -> void:
	if host.growth_member_route.is_valid():
		host.growth_member_route.call(hero_id)
		return
	if host.recruit_drawer_open and host.selected_candidate_id == hero_id:
		host.sound_requested.emit("paper")
		host.set_recruit_drawer_open(false, true)
		return
	host.sound_requested.emit("wood")
	host.select_candidate(hero_id, true)


static func _show_post_recruit_bar(host: Control, hero_id: String, hero_name: String) -> void:
	if host.post_recruit_bar == null or host.post_recruit_label == null or hero_id.is_empty():
		return
	host._last_recruited_id = hero_id
	UI.set_copy(host.post_recruit_label, GameText.camp_ui("camp_management.post_recruit.joined") % (hero_name if not hero_name.is_empty() else hero_id))
	host.post_recruit_bar.visible = true
	host.post_recruit_bar.reset_size()
	var sz: Vector2 = host.post_recruit_bar.get_combined_minimum_size()
	var vw: float = host.teahouse_view.size.x if host.teahouse_view != null and host.teahouse_view.size.x > 80.0 else host.size.x
	var top_bottom := 61.0
	if host.room_top_bar != null and host.room_top_bar.visible:
		top_bottom = maxf(top_bottom, host.room_top_bar.position.y + maxf(51.0, host.room_top_bar.size.y))
	host.post_recruit_bar.position = Vector2(floorf((vw - sz.x) * 0.5), floorf(top_bottom + 8.0))
	host.post_recruit_bar.size = sz
	if host._post_recruit_timer == null:
		host._post_recruit_timer = Timer.new()
		host._post_recruit_timer.one_shot = true
		host._post_recruit_timer.timeout.connect(host._hide_post_recruit_bar)
		host.add_child(host._post_recruit_timer)
	host._post_recruit_timer.start(5.5)


static func _hide_post_recruit_bar(host: Control) -> void:
	host._last_recruited_id = ""
	if host._post_recruit_timer != null:
		host._post_recruit_timer.stop()
	if host.post_recruit_bar != null:
		host.post_recruit_bar.visible = false
