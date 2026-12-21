extends RefCounted

const Model = preload("res://tests/test_framework.gd").CalendarFixtureModel
const Data = preload("res://scripts/models/game_data.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const CampContract = preload("res://scripts/contracts/camp_contract.gd")
const CampHub = preload("res://scripts/models/camp/camp_hub.gd")
const CampPageScene = preload("res://scenes/ui/pages/camp_page.tscn")


func run(tree: SceneTree, check: Callable) -> void:
	_test_save_v12_migration_and_tamper(check)
	_test_caravan_and_ritual_model(check)
	_test_occasion_previews(check)
	await _test_camp_hub_ui(tree, check)


func _test_save_v12_migration_and_tamper(check: Callable) -> void:
	check.call(SaveStore.CURRENT_VERSION >= 13, "CampHub: SaveStore.CURRENT_VERSION >= 13")
	var v12 := Data.starting_state()
	v12["version"] = 12
	v12.erase("camp_hub")
	var st: Dictionary = SaveStore.validate(v12)
	check.call(not st.is_empty(), "CampHub: v12 -> current migration succeeds")
	check.call(int(st.get("version", 0)) == SaveStore.CURRENT_VERSION, "CampHub: migrated state carries SaveStore.CURRENT_VERSION")
	var hub: Dictionary = st.get("camp_hub", {})
	check.call(
		int(hub.get("caravan_day", -1)) == 0
		and hub.get("caravan_bought", null) is Array
		and int(hub.get("ritual_day", -1)) == 0
		and String(hub.get("ritual_id", "x")) == "",
		"CampHub: migrated state initializes clean camp_hub defaults"
	)

	var tampered := st.duplicate(true)
	tampered["camp_hub"]["caravan_bought"] = ["supply", "invalid_offer"]
	var v_bad1: Dictionary = SaveStore.validate(tampered)
	check.call(v_bad1.is_empty(), "CampHub: SaveStore rejects unknown caravan offer IDs")

	var tampered2 := st.duplicate(true)
	tampered2["camp_hub"]["ritual_id"] = "hacked_festival"
	var v_bad2: Dictionary = SaveStore.validate(tampered2)
	check.call(v_bad2.is_empty(), "CampHub: SaveStore rejects unknown festival ritual IDs")


func _test_caravan_and_ritual_model(check: Callable) -> void:
	var model = Model.new()
	model.state.gold = 2000
	model.state.wood = 200
	for material in CampHub.SPECIALTY_MATS:
		model.state.materials[material] = 60
	model.state.metals = 0
	model.set_camp_calendar_context({
		"day": 12,
		"occasion_id": "",
		"occasion_name": "",
		"occasion_kind": "",
		"special_event_id": "",
		"festival_id": "",
		"blessing_title": "",
		"blessing_short": "",
	})
	var snap0: Dictionary = model.snapshot()
	var hub0: Dictionary = snap0.get("camp_hub", {})
	var err0 := CampContract.validate_hub_snapshot(hub0)
	check.call(err0.is_empty(), "CampHub: ordinary-day snapshot passes CampContract validation (%s)" % ", ".join(err0))
	check.call(not bool(hub0.caravan_active), "CampHub: ordinary day has caravan_active=false")
	check.call(not bool(hub0.ritual_active), "CampHub: ordinary day has ritual_active=false")
	check.call(int(hub0.caravan_next_days) >= 1, "CampHub: ordinary day reports positive caravan_next_days")
	var bad_buy: Dictionary = model.execute(CampContract.ACTION_CARAVAN_BUY, "supply")
	check.call(not bool(bad_buy.ok), "CampHub: caravan purchase blocked on non-caravan day")

	# Switch to Caravan Market day via Developer Mode / calendar context
	model.set_camp_calendar_context({
		"day": 15,
		"occasion_id": "caravan_market",
		"occasion_name": "集市",
		"occasion_kind": "event",
		"special_event_id": "caravan_market",
		"festival_id": "",
		"blessing_title": "货通四方",
		"blessing_short": "今日行商入营，特惠限量物资开放兑换。",
	})
	var snap1: Dictionary = model.snapshot()
	var hub1: Dictionary = snap1.get("camp_hub", {})
	check.call(bool(hub1.caravan_active), "CampHub: caravan day sets caravan_active=true")
	check.call(hub1.caravan_offers.size() == 3, "CampHub: caravan day generates exactly 3 limited offers")
	var offers_again := CampHub.caravan_offers(model.state, 15, true)
	check.call(
		offers_again.size() == 3 and String(offers_again[0].title) == String(hub1.caravan_offers[0].title) and String(offers_again[1].title) == String(hub1.caravan_offers[1].title),
		"CampHub: caravan offers are deterministic for the same day"
	)

	var gold_before := int(model.state.gold)
	var buy_res: Dictionary = model.execute(CampContract.ACTION_CARAVAN_BUY, "supply")
	check.call(bool(buy_res.ok), "CampHub: purchasing supply succeeds on caravan day")
	check.call(int(model.state.gold) < gold_before, "CampHub: purchasing supply deducts gold")
	var dup_res: Dictionary = model.execute(CampContract.ACTION_CARAVAN_BUY, "supply")
	check.call(not bool(dup_res.ok), "CampHub: duplicate purchase of same caravan offer on same day is blocked")

	# Metal cap guard on curio if it grants metal
	var curio := CampHub.find_caravan_offer(model.state, 15, true, "curio")
	if int(curio.get("reward", {}).get("metals", 0)) > 0:
		model.state.metals = Data.METAL_CAP
		var cap_res: Dictionary = model.execute(CampContract.ACTION_CARAVAN_BUY, "curio")
		check.call(not bool(cap_res.ok), "CampHub: caravan curio metal purchase blocked at METAL_CAP")

	# Switch to Lantern Night festival/special-event day
	model.set_camp_calendar_context({
		"day": 18,
		"occasion_id": "lantern_night",
		"occasion_name": "放灯夜",
		"occasion_kind": "event",
		"special_event_id": "lantern_night",
		"festival_id": "",
		"blessing_title": "万灯映夜",
		"blessing_short": "长夜灯火如昼，本阵士气振奋。",
	})
	var snap2: Dictionary = model.snapshot()
	var hub2: Dictionary = snap2.get("camp_hub", {})
	check.call(bool(hub2.ritual_active) and not bool(hub2.ritual_claimed), "CampHub: lantern_night exposes unclaimed ritual")
	var gold_pre_rit := int(model.state.gold)
	var rit_res: Dictionary = model.execute(CampContract.ACTION_FESTIVAL_RITUAL, "lantern_night")
	check.call(bool(rit_res.ok), "CampHub: executing camp_festival_ritual succeeds once per day")
	check.call(int(model.state.gold) > gold_pre_rit, "CampHub: festival ritual grants gold reward")
	var rit_dup: Dictionary = model.execute(CampContract.ACTION_FESTIVAL_RITUAL, "lantern_night")
	check.call(not bool(rit_dup.ok), "CampHub: duplicate festival ritual on same day is blocked")

	# Expedition spoils tracking
	var seq_before := int(model.snapshot().camp_hub.last_spoils_seq)
	model.grant_expedition_reward(240, 35, 0)
	var hub_spoils: Dictionary = model.snapshot().camp_hub
	check.call(int(hub_spoils.last_spoils_seq) == seq_before + 1, "CampHub: grant_expedition_reward increments last_spoils_seq")
	check.call(int(hub_spoils.last_spoils.get("gold", 0)) == 240 and int(hub_spoils.last_spoils.get("wood", 0)) == 35, "CampHub: last_spoils records exact gold & wood payout")


func _test_occasion_previews(check: Callable) -> void:
	var model := Model.new()
	model.set_camp_calendar_context({"day": 15, "occasion_id": "caravan_market"})
	# Early caravans retain a specialty-material offer instead of the retired oil.
	var offer := CampHub.find_caravan_offer(model.state, 15, true, "curio")
	check.call(not offer.reward.has("oil_id") and CampHub.SPECIALTY_MATS.has(offer.reward.keys()[0]), "CampHub: material curio replaces retired oils")
	model.state.gold = 0
	var before := model.export_state()
	var preview := model.availability(CampContract.ACTION_CARAVAN_BUY, "curio")
	check.call(not preview.ok and not String(preview.reason).is_empty() and preview.gold_cost == offer.cost.gold,
		"CampHub: unaffordable material offer remains quoted")
	check.call(model.execute(CampContract.ACTION_CARAVAN_BUY, "curio") == preview and model.export_state() == before,
		"CampHub: a blocked purchase preserves the quote, inventory and daily limit")

	model.set_camp_calendar_context({"day": 18, "occasion_id": "hanami"})
	model.state.metals = 0
	before = model.export_state()
	preview = model.availability(CampContract.ACTION_FESTIVAL_RITUAL, "")
	check.call(preview.ok and model.export_state() == before, "CampHub: previewing a festival gift preserves progress")
	check.call(model.execute(CampContract.ACTION_FESTIVAL_RITUAL, "").get("ritual_id") == "hanami",
		"CampHub: an empty ritual ID claims the active festival")
	var claimed := model.export_state()
	check.call(not model.camp_festival_ritual("hanami").ok and model.export_state() == claimed,
		"CampHub: a repeated direct claim preserves the seasonal item and all credited resources")
	model.set_camp_calendar_context({"day": 19, "occasion_id": "hanami"})
	check.call(model.camp_festival_ritual("hanami").ok, "CampHub: the same ritual can be claimed on a new day")

	# Camp 2.0: Hearth Decree (炉火施策) rules, modifiers, recruit discount & old-save compatibility
	var SaveSchemaScript = preload("res://scripts/services/save_schema.gd")
	var CampProdScript = preload("res://scripts/models/camp/camp_production.gd")
	var ForgeScript = preload("res://scripts/models/workshop/forge_workshop.gd")
	var RecruitScript = preload("res://scripts/models/roster/recruitment.gd")
	check.call(CampHub.active_decree(model.state) == "harvest", "CampHub: Hearth Decree defaults to 'harvest'")
	check.call(not model.availability(CampContract.ACTION_DECREE, "bogus").ok, "CampHub: invalid Hearth Decree ID is rejected")
	var prod_harvest: Dictionary = CampProdScript.production_factors(model.state, {}, {}, {}, {})
	check.call(float(prod_harvest.gold) >= 1.099 and float(prod_harvest.material) >= 1.079, "CampHub: 'harvest' decree boosts camp gold/wood (+10%) and specialty materials (+8%)")
	var StatMapperScript = preload("res://scripts/models/roster/stat_mapper.gd")
	var knight_member: Dictionary = model.member_by_id("knight")
	var harvest_mods: Dictionary = ForgeScript.combat_mods_for(model.state, "knight", "knight", 0)
	var harvest_precise: Dictionary = Data.stats_precise(knight_member, harvest_mods)
	var harvest_def: Dictionary = StatMapperScript.definition("knight", knight_member, harvest_mods)
	var sw_martial: Dictionary = model.execute(CampContract.ACTION_DECREE, "martial")
	check.call(sw_martial.ok and CampHub.active_decree(model.state) == "martial", "CampHub: switching Hearth Decree to 'martial' succeeds free of charge")
	var martial_totals: Dictionary = ForgeScript.combat_mods_for(model.state, "knight", "knight", 0)
	var martial_precise: Dictionary = Data.stats_precise(knight_member, martial_totals)
	var martial_def: Dictionary = StatMapperScript.definition("knight", knight_member, martial_totals)
	check.call(float(martial_totals.get("atk_mult", 1.0)) >= 1.039 and float(martial_totals.get("def_mult", 1.0)) >= 1.039
		and float(martial_precise.atk) > float(harvest_precise.atk) * 1.039
		and float(martial_precise.def) > float(harvest_precise.def) * 1.039
		and float(martial_def.damage) > float(harvest_def.damage) * 1.039
		and float(martial_def.hp) > float(harvest_def.hp) * 1.039,
		"CampHub: 'martial' decree boosts real combat atk/def and StatMapper damage/hp by +4%")
	var cost_before_talent: int = model.effective_recruit_cost()
	var sw_talent: Dictionary = model.execute(CampContract.ACTION_DECREE, "talent")
	check.call(sw_talent.ok and CampHub.active_decree(model.state) == "talent", "CampHub: switching Hearth Decree to 'talent' succeeds")
	check.call(model.effective_recruit_cost() < cost_before_talent, "CampHub: 'talent' decree discounts recruit cost by 15%")
	model.state["talent_free_at"] = int(Time.get_unix_time_from_system())
	check.call(RecruitScript.refresh_price(model, 100) == 75, "CampHub: 'talent' decree discounts paid lobby refresh cost by 25%")
	var old_v16_save: Dictionary = model.export_state().duplicate(true)
	(old_v16_save["camp_hub"] as Dictionary).erase("decree")
	var validated_old: Dictionary = SaveSchemaScript.validate(old_v16_save)
	check.call(not validated_old.is_empty() and String(validated_old.get("camp_hub", {}).get("decree", "")) == "harvest",
		"CampHub: legacy v16 save missing camp_hub.decree validates cleanly and defaults to 'harvest'")
	model.state.camp = 12
	model.state.gold = 9999
	var pref_ok: bool = model.execute("lobby", "ranger").ok
	var has_ranger := false
	for lrow in model.lobby():
		if String(lrow.get("archetype", "")) == "ranger":
			has_ranger = true
			break
	check.call(pref_ok and has_ranger, "CampHub: lobby refresh with unlocked archetype preference biases an open slot toward that archetype")


func _test_camp_hub_ui(tree: SceneTree, check: Callable) -> void:
	var host := Control.new()
	host.size = Vector2(1120, 700)
	tree.root.add_child(host)
	var camp: Control = CampPageScene.instantiate()
	camp.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(camp)
	await tree.process_frame
	await tree.process_frame

	var model = Model.new()
	model.state.gold = 1500
	model.state.wood = 120
	# Ordinary day: zero clutter!
	model.set_camp_calendar_context({
		"day": 12,
		"occasion_id": "",
		"occasion_name": "",
		"occasion_kind": "",
		"special_event_id": "",
		"festival_id": "",
		"blessing_title": "",
		"blessing_short": "",
	})
	camp.present(model.snapshot())
	await tree.process_frame
	check.call(camp.overview.get_node_or_null("CourtyardBlessingSlip") == null, "CampHub UI: courtyard sky keeps zero extra blessing pill clutter")
	check.call(camp.get_node_or_null("ExpeditionWarBanner") == null, "CampHub UI: courtyard sky keeps zero extra expedition banner button")
	check.call(camp.get_node_or_null("VerandaDock/Bar/ShopVerandaButton") == null, "CampHub UI: courtyard veranda keeps zero extra ShopVerandaButton")
	check.call(not bool(camp.art.caravan_active) and not bool(camp.art.ritual_active), "CampHub UI: ordinary day hides caravan state & ritual prop")
	check.call(camp.shop_panel == null, "CampHub UI: courtyard leaves the shop unmounted")
	camp.open_drawer("shop", true)
	await tree.process_frame
	check.call(camp.shop_panel != null and not camp.shop_panel.has_caravan_station(), "CampHub UI: ordinary day hides Caravan station inside Yorozuya")
	camp.open_drawer("", true)

	# Caravan Market day -> integrated directly into Yorozuya ("商铺") 5th Camp sub-room!
	model.set_camp_calendar_context({
		"day": 15,
		"occasion_id": "caravan_market",
		"occasion_name": "集市",
		"occasion_kind": "event",
		"special_event_id": "caravan_market",
		"festival_id": "",
		"blessing_title": "货通四方",
		"blessing_short": "今日行商入营。",
	})
	camp.present(model.snapshot())
	await tree.process_frame
	check.call(bool(camp.art.caravan_active), "CampHub UI: caravan day lights up unified 商铺 festive bunting")
	check.call(camp.find_child("CourtyardShopDot", true, false) == null, "CampHub UI: caravan day keeps the shop plaque clear")

	# Enter Yorozuya as unified 5th Camp sub-room (same RoomTopBar, Esc, Q/E, A/D!)
	camp.open_shop_station("caravan", true)
	await tree.process_frame
	check.call(camp.shop_panel.has_caravan_station() and camp.shop_panel.get_caravan_offer_count() == 3, "CampHub UI: Yorozuya exposes 3-offer Caravan station on caravan day")
	check.call(camp.active_drawer == "shop" and camp.shop_panel.visible, "CampHub UI: Yorozuya opens inside CampPage as unified 5th sub-room")
	check.call(camp.room_top_bar.visible and not camp.shop_panel.top_left_row.visible, "CampHub UI: embedded Yorozuya uses unified Camp RoomTopBar without duplicate header")
	check.call(camp.shop_panel.active_station == "caravan" and camp.shop_panel.drawer.visible, "CampHub UI: open_shop_station('caravan') opens integrated 行商特惠摊 folio")
	check.call(camp.handle_escape() and camp.active_drawer == "shop" and not camp.shop_panel.is_drawer_open(), "CampHub UI: first Esc closes Caravan folio while staying in panoramic Yorozuya")
	check.call(camp.handle_escape() and camp._effective_room().is_empty(), "CampHub UI: second Esc returns from panoramic Yorozuya to Courtyard (identical to all sub-rooms)")

	# Q / E 5-room cycling includes shop seamlessly!
	camp.open_drawer("neighbors", true)
	await tree.process_frame
	var ke_e := InputEventKey.new()
	ke_e.keycode = KEY_E
	ke_e.pressed = true
	camp._input(ke_e)
	await tree.process_frame
	check.call(camp.active_drawer == "shop" or camp._effective_room() == "shop", "CampHub UI: pressing E from Neighbors cycles cleanly into 5th room Yorozuya")

	# Storehouse keeps the furnace shortcut in the ledger footer.
	var got_smelt := [""]
	camp.forge_smelt_requested.connect(func(mat_id: String): got_smelt[0] = mat_id)

	camp.open_drawer("store", true)
	await tree.process_frame
	check.call(camp.room_top_bar.get_node_or_null("CaravanButton") == null and camp.room_top_bar.get_node_or_null("SmeltJumpButton") == null, "CampHub UI: Storehouse top bar stays clean (庭院 | 账簿 only)")
	camp._on_shelf_selected("wood")
	camp.set_ledger_open(true)
	await tree.process_frame
	var smelt_link: Button = camp.ledger_body.get_node("LedgerFooter/LedgerSmeltLink")
	check.call(smelt_link != null, "CampHub UI: Storehouse ledger provides quiet 熔炉 › jump link")
	smelt_link.pressed.emit()
	check.call(got_smelt[0] == "wood", "CampHub UI: clicking ledger 熔炉 › emits forge_smelt_requested('wood')")

	# The footer keeps its button through snapshot refreshes and hides the off-day caravan link.
	model.set_camp_calendar_context({"day": 12, "occasion_id": "", "occasion_name": "", "occasion_kind": "", "special_event_id": "", "festival_id": "", "blessing_title": "", "blessing_short": ""})
	camp.present(model.snapshot())
	camp.set_ledger_open(true)
	await tree.process_frame
	check.call(not camp.ledger_caravan_link.visible, "CampHub UI: the ledger hides the caravan shortcut outside trading days")
	check.call(camp.ledger_body.get_node("LedgerFooter/LedgerSmeltLink") == smelt_link
		and smelt_link.get_theme_stylebox("hover") == smelt_link.get_theme_stylebox("normal"),
		"CampHub UI: ledger refresh preserves the furnace hitbox and hover style metrics")

	camp.open_drawer("", true)
	await tree.process_frame

	# Festival day + Reduced Motion safety
	model.set_camp_calendar_context({
		"day": 18,
		"occasion_id": "lantern_night",
		"occasion_name": "放灯夜",
		"occasion_kind": "event",
		"special_event_id": "lantern_night",
		"festival_id": "",
		"blessing_title": "万灯映夜",
		"blessing_short": "灯火如昼。",
	})
	camp.present(model.snapshot())
	await tree.process_frame
	var rit_r: Rect2 = camp.art.ritual_prop_rect()
	check.call(bool(camp.art.ritual_active) and camp.art.hit_courtyard_prop(rit_r.get_center()) == "festival_ritual", "CampHub UI: festival day renders clickable festival_ritual prop")
	camp.art.trigger_ritual_celebration("lantern_night")
	camp.set_motion_enabled(false)
	check.call(camp.art._ritual_particles.is_empty(), "CampHub UI: reduced motion clears courtyard ritual particles cleanly")

	# Regression: CampCourtyardHeroes handle_motion / handle_click / handle_escape & courtyard navigation + env forwarding
	check.call(camp.courtyard_heroes.has_method("handle_motion") and camp.courtyard_heroes.has_method("handle_click") and camp.courtyard_heroes.has_method("handle_escape"),
		"CampHub UI: CampCourtyardHeroes exposes handle_motion / handle_click / handle_escape cleanly")
	check.call(not camp.courtyard_heroes.handle_motion(Vector2(4, 4)) and not camp.courtyard_heroes.handle_click(Vector2(4, 4)) and not camp.courtyard_heroes.handle_escape(),
		"CampHub UI: CampCourtyardHeroes handles empty courtyard hits and escape without script errors")
	camp.set_npc_env_context(Vector3(0.1, 0.2, 0.8), {"weather_mode": "rain", "phase": "evening", "occasion": "lantern_night"}, 2)
	check.call(String(camp.shop_panel._env.get("weather_mode", "")) == "rain" and String(camp.shop_panel._env.get("occasion", "")) == "lantern_night",
		"CampHub UI: set_npc_env_context forwards live weather/occasion context to embedded ShopPage")
	check.call(camp._hotspot_buttons.values().all(func(button: Button) -> bool: return button.tooltip_text.is_empty()) and camp.art.tooltip_text.is_empty(),
		"CampHub UI: courtyard buildings use their plaques without tooltip overlays")

	# Regression: CampContract sounds & CampNpcContract venues parity
	var UiAudioScript = preload("res://scripts/views/shared/audio/ui_audio.gd")
	var CampNpcContractScript = preload("res://scripts/contracts/camp_npc_contract.gd")
	var CampNpcsScript = preload("res://scripts/models/neighbors/camp_npcs.gd")
	var all_camp_sounds_ok := true
	for snd: String in CampContract.VALID_SOUNDS:
		if not UiAudioScript.CAMP_VOLUME_DB.has(snd):
			all_camp_sounds_ok = false
			break
	check.call(all_camp_sounds_ok, "CampContract: every VALID_SOUNDS event is registered in UiAudio.CAMP_VOLUME_DB")
	var venues_match: bool = CampNpcContractScript.VALID_VENUES.size() == CampNpcsScript.VENUES.size()
	for vk in CampNpcsScript.VENUES.keys():
		if not CampNpcContractScript.is_valid_venue(String(vk)):
			venues_match = false
			break
	check.call(venues_match, "CampNpcContract: VALID_VENUES stays 1:1 synchronized with CampNpcs.VENUES (including shop & forge)")

	host.queue_free()
	await tree.process_frame
