extends SceneTree
const Data = preload("res://scripts/models/game_data.gd")
const LegacyCampModel = preload("res://tests/fixtures/legacy_camp_battle/model.gd")
const Model = preload("res://scripts/models/game_model.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const Achievements = preload("res://scripts/models/achievements.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Sim = preload("res://scripts/battle_core/point_circle/sim.gd")
const BattleConfig = preload("res://scripts/battle_core/point_circle/config.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const WindowLayout = preload("res://scripts/views/shared/shell/window_layout.gd")
const Framework = preload("res://tests/test_framework.gd")
const AchievementArtTests = preload("res://tests/ui/shop_codex/test_achievement_art.gd")
const IconTests = preload("res://tests/ui/shared/test_icon_animations.gd")
const PresentationCaches = preload("res://scripts/views/shared/rendering/presentation_caches.gd")
const UIArchitectureTests = preload("res://tests/ui/shared/test_ui_architecture.gd")
const MotionTests = preload("res://tests/ui/shared/test_ui_motion.gd")
const SceneTests = preload("res://tests/ui/shared/test_ui_scenes.gd")
const HDAssetTests = preload("res://tests/sprites/test_hd_sprite_assets.gd")
const ActiveStyleTests = preload("res://tests/sprites/test_active_sprite_style.gd")
const TypographyTests = preload("res://tests/ui/shared/test_typography.gd")
const PreviewTests = preload("res://tests/ui/expedition/test_character_previews.gd")
const CampDockTests = preload("res://tests/ui/camp/test_camp_dock.gd")
const BattleView = preload("res://scripts/views/expedition/battle/expedition_battle.gd")
const CharacterLibrary = preload("res://scripts/views/shared/characters/character_library.gd")
const ResourceVisualTests = preload("res://tests/ui/shared/test_resource_visuals.gd")
const GrowthPanels = preload("res://tests/ui/expedition/test_growth_panels.gd")
const RosterDragTests = preload("res://tests/ui/expedition/test_roster_drag.gd")
const PartyEditingTests = preload("res://tests/ui/expedition/test_party_editing.gd")
const OverlayScrollTests = preload("res://tests/ui/shared/test_overlay_scroll.gd")
const AchievementLayoutTests = preload("res://tests/ui/shop_codex/test_achievement_layout.gd")
const CodexTests = preload("res://tests/ui/shop_codex/test_codex.gd")
const CampNpcTests = preload("res://tests/ui/camp/test_camp_npcs.gd")
const CampHubTests = preload("res://tests/gameplay/test_camp_hub.gd")
const LobbyTests = preload("res://tests/gameplay/test_lobby.gd")
const ForgeWorkshopTests = preload("res://tests/gameplay/test_forge_workshop.gd")
const ForgeWorkshopUiTests = preload("res://tests/ui/shop_codex/test_forge_workshop_ui.gd")
const BagShopTests = preload("res://tests/gameplay/test_bag_shop.gd")
const ExpeditionDropsTests = preload("res://tests/gameplay/test_expedition_drops.gd")
const ExpeditionSuppliesTests = preload("res://tests/gameplay/test_expedition_supplies.gd")
const BagShopUiTests = preload("res://tests/ui/shop_codex/test_bag_shop_ui.gd")
const CampForageTests = preload("res://tests/models/test_camp_forage.gd")
var failures := 0
var checks := 0

const CampaignSetup = preload("res://scripts/models/expedition/v2_setup.gd")
const CampaignSim = preload("res://scripts/battle_core/pve_v2/v2_sim.gd")
const Five = CampaignSetup.Five
## Fixed combat fixtures for the four skill trees. They do not gate stage entry.
const REFERENCE_LEVELS := [
	1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31, 33, 35, 37, 39,
	41, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60, 62, 64, 65, 67, 69, 70, 72, 74, 76,
	77, 78, 79, 80, 81, 82, 83, 84, 85, 86,
	87, 87, 87, 87, 88, 88, 88, 88, 89, 89,
	89, 89, 90, 90, 90, 90, 91, 91, 91, 92,
	92, 92, 92, 93, 93, 93, 93, 94, 94, 94,
	94, 95, 95, 95, 96, 96, 96, 96, 97, 97,
	97, 97, 98, 98, 98, 98, 99, 99, 99, 100,
]
## First stage: [gear quality, rank, hero quality, promoted count, optional gold gear count].
const REFERENCE_LOADOUTS := {
	1: [-1, 0, 0, 0], 7: [0, 0, 1, 2], 10: [0, 0, 1, 3],
	11: [0, 1, 1, 4], 16: [2, 2, 1, 5], 17: [2, 6, 1, 5], 20: [2, 10, 2, 5],
	30: [2, 10, 3, 5], 34: [3, 8, 3, 5], 50: [3, 10, 3, 5],
	60: [3, 10, 4, 5], 65: [3, 10, 4, 5, 1], 70: [3, 10, 4, 5, 2],
	75: [3, 10, 4, 5, 3], 80: [3, 10, 4, 5, 4], 85: [4, 10, 4, 5],
}


func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)
	else:
		print("PASS: " + description)

func advance(model: RefCounted, seconds: float) -> void:
	for i in range(int(seconds * 20)):
		model.tick(0.05)

func _selected_suites() -> PackedStringArray:
	var out := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		var text := String(arg)
		if text.begins_with("--suite="):
			for part in text.substr("--suite=".length()).split(",", false):
				var clean := part.strip_edges().to_lower()
				if not clean.is_empty():
					out.append(clean)
	return out


func _want_suite(selected: PackedStringArray, group: String) -> bool:
	return selected.is_empty() or selected.has(group)


func _run() -> void:
	var selected := _selected_suites()
	if _want_suite(selected, "layout"):
		_test_window_layout()
	if _want_suite(selected, "economy"):
		_test_idle_start()
		_test_economy()
		_test_economy_test_mode()
		_test_economy_pollution()
		_test_economy_camp_output()
		_test_combat()
		_test_party()
		_test_offline()
		_test_growth()
		_test_economy_balance()
		_test_walls()
		_test_prices()
		_test_unlocks()
		_test_slots_repair()
		_test_materials()
		_test_talent()
		_test_art_binding()
		_test_achievements()
	if _want_suite(selected, "saves"):
		_test_migration()
		_test_saves()
	if _want_suite(selected, "expedition"):
		# Retain the legacy tick loop and feedback checks on the synthetic roster.
		var prior_core := OS.get_environment("DUELIST_BATTLE_CORE")
		OS.set_environment("DUELIST_BATTLE_CORE", "legacy")
		_test_expedition()
		_test_battle_feedback()
		OS.set_environment("DUELIST_BATTLE_CORE", prior_core)
		_test_expedition_ladder()
		_test_battle_sync()
		_test_battle_animation()
		_test_expedition_payout()
		_test_expedition_abort()
		_test_expedition_auto_continue()
		_test_expedition_squad_presets()
		_test_expedition_deployment()
		ExpeditionSuppliesTests.new().run(check)
	if _want_suite(selected, "expedition") or selected.has("drops"):
		ExpeditionDropsTests.new().run(check)
	if _want_suite(selected, "copy"):
		_test_glossary_and_copy()
		TypographyTests.new().run(self, check)
	if _want_suite(selected, "forage"):
		CampForageTests.new().run(self, check)
	if _want_suite(selected, "ui"):
		Framework.new().run(self, check)
		await PreviewTests.new().run(self, check)
		await SceneTests.new().run(self, check)
		await LobbyTests.new().run(self, check)
		await GrowthPanels.new().run(self, check)
		await ResourceVisualTests.new().run(self, check)
		await RosterDragTests.new().run(self, check)
		await PartyEditingTests.new().run(self, check)
		await OverlayScrollTests.new().run(self, check)
		await AchievementLayoutTests.new().run(self, check)
		await MotionTests.new().run(self, check)
		AchievementArtTests.new().run(self, check)
		await IconTests.new().run(self, check)
		await UIArchitectureTests.new().run(self, check)
	if _want_suite(selected, "codex"):
		await CodexTests.new().run(self, check)
	if _want_suite(selected, "camp"):
		await CampNpcTests.new().run(self, check)
		await CampHubTests.new().run(self, check)
		await CampDockTests.new().run(self, check)
	if _want_suite(selected, "forge"):
		ForgeWorkshopTests.new().run(self, check)
		await ForgeWorkshopUiTests.new().run(self, check)
	if _want_suite(selected, "shop"):
		BagShopTests.new().run(check)
		await BagShopUiTests.new().run(self, check)
	if _want_suite(selected, "sprites"):
		ActiveStyleTests.new().run(self, check)
		HDAssetTests.new().run(self, check)
	# 单测同样会在 user:// 里建临时存档；跑完自己收拾，别让它们越攒越多。
	for file in DirAccess.get_files_at("user://"):
		var name := String(file)
		if name.begins_with("unit_test_") or name.begins_with("unit_achievement_") or name.begins_with("unit_talent_"):
			DirAccess.remove_absolute("user://" + name)
	# Flush deferred frees so sub-tests that called queue_free() finish releasing RIDs before exit.
	await process_frame
	for child in root.get_children():
		child.free()
	PresentationCaches.clear_all()
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _test_glossary_and_copy() -> void:
	const Glossary = preload("res://scripts/contracts/glossary.gd")
	const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
	const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
	const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
	const _Names = preload("res://scripts/models/roster/character_names.gd")

	check(CopyFormat.quote("他说：“来喝茶。”") == "“他说：‘来喝茶。’”",
		"copy: nested dialogue uses Chinese double and single quotation marks")
	var greeting := String(CampNpcs.npc_of("child_komame").greetings.evening)
	check(greeting.contains("铃子姐") and not greeting.contains("[[term:"),
		"copy: neighbor dialogue resolves the current NPC name by ID")
	var rumor := GameText.npc_dialogue("rumor.wish", {"neighbor": "甲", "gift": "乙"})
	check(rumor.contains("甲") and rumor.contains("乙") and not rumor.contains("{"),
		"copy: rumor substitutes the neighbor and requested gift")
	var settings_scene := preload("res://scenes/ui/pages/settings_page.tscn").instantiate()
	var defaults: Dictionary = preload("res://data/copy/scenes/settings_page.json").data
	var missing_fields: Array[String] = []
	for path: String in defaults:
		var node := settings_scene.get_node(NodePath(path))
		for field: String in defaults[path]:
			var expected: Variant = Glossary.resolve_copy_data(defaults[path][field])
			if node.get(field) != expected or (expected is String and ("[[term:" in expected or "[[icon:" in expected)):
				missing_fields.append("%s/%s" % [path, field])
	check(missing_fields.is_empty(), "copy: scene defaults resolve before ready, including menu and accessibility labels: %s" % [missing_fields])
	settings_scene.free()

	var self_errors := Glossary.validate_self()
	check(self_errors.is_empty(), "glossary: validate_self passes with zero collisions (%s)" % [", ".join(self_errors)])
	var page_names := {
		"expedition": "远征", "roster": "居所", "camp": "本阵",
		"pvp": "道场", "settings": "设置", "achievements": "功绩阁",
		"almanac": "历书", "codex": "图鉴", "forge": "锻造坊",
		"bag": "行囊", "shop": "商铺",
	}
	for page_id: String in page_names:
		var name: String = page_names[page_id]
		check(Glossary.page_name(page_id) == name
			and Glossary.resolve_copy("[[term:PAGE_NAMES/%s]]" % page_id) == name
			and Glossary.window_title(page_id).ends_with(name),
			"glossary: page %s shares its name across scripts, copy and window titles" % page_id)
	check(CampNpcs.venue_label("dojo") == Glossary.page_name("pvp")
		and CampNpcs.venue_label("shop") == Glossary.page_name("shop")
		and Glossary.camp_hall_name("shop") == Glossary.page_name("shop"),
		"glossary: NPC venue and camp hall share their corresponding page name")
	check(Glossary.resource_name("dust") == "星尘" and Glossary.resource_name("ash") == "灵灰" and Glossary.resource_name("amber") == "琥珀",
		"glossary: canonical Japanese-style 2-char material names are active")
	check(Data.EXPEDITION_TEAMS == 1 and Glossary.team_name(0) == "主队",
		"glossary: only the active squad deploys")
	check(Glossary.bond_title(0) == "初见" and Glossary.bond_title(5) == "挚友" and CampNpcs.BOND_TITLES == Glossary.BOND_TITLES,
		"glossary: CampNpcs.BOND_TITLES binds directly to Glossary.BOND_TITLES")
	check(ResourceText.NAMES == Glossary.RESOURCES,
		"glossary: ResourceText.NAMES binds directly to Glossary.RESOURCES")
	# Ensure ResourceText regex matches canonical 2-char amber without corrupting 柴犬琥珀 or 琥珀挂坠.
	var safe_dog := ResourceText.mark_amounts("柴犬琥珀与琥珀挂坠")
	check(safe_dog.count("[[icon:") == 0,
		"glossary: ResourceText never turns 柴犬琥珀 or 琥珀挂坠 into material icons")
	var mat_line := ResourceText.mark_amounts("星尘 2 灵灰 1 琥珀 3")
	check(mat_line.count("[[icon:") == 3,
		"glossary: ResourceText renders icons for 星尘, 灵灰 and 琥珀")
	# Ensure all 6 playable jobs in Data.HEROES & Names match Glossary.JOBS.
	for hero in Data.HEROES:
		var jid := String(hero.get("id", ""))
		check(String(hero.get("job", "")) == Glossary.job_name(jid),
			"glossary: hero archetype %s job label matches Glossary (%s)" % [jid, Glossary.job_name(jid)])
	# CopyFormat contract checks.
	check(CopyFormat.level(5) == "Lv 5" and CopyFormat.gear_level(3) == "+3" and CopyFormat.count(4) == "×4",
		"copy_format: level, gear and count follow canonical symbols")
	check((Glossary.resolve_copy("[[level:%d]]") % 12) == "Lv 12"
		and Glossary.resolve_copy("[[level:{level}]]").format({"level": 5}) == "Lv 5",
		"copy_format: level templates keep positional and named placeholders")
	check(CopyFormat.signed_int(-15, "%") == "−15%" and CopyFormat.signed_int(20, "%") == "+20%",
		"copy_format: negative values use Unicode minus −")
	check(CopyFormat.amount_exact(123456) == "123,456" and CopyFormat.amount_compact(12500) == "12.5K",
		"copy_format: exact and compact number formatting")
	check(CopyFormat.resource_bundle({"amber": 2, "gold": 100, "dust": 3}) == "金币 100 星尘 3 琥珀 2",
		"copy_format: resource_bundle sorts strictly by Glossary.RESOURCE_ORDER")
	check(CopyFormat.member_status(8, 0) == "Lv 8 主队" and CopyFormat.member_status(8, -1) == "Lv 8",
		"copy_format: member_status formats team suffix cleanly")
	check(CopyFormat.join_meta(["", "锻造坊", "", "熔炉"]) == "锻造坊 熔炉",
		"copy_format: join_meta skips empty items cleanly")
	check(CopyFormat.meta("  甲队\t", "   布阵  ") == "甲队\u2004布阵"
		and CopyFormat.meta("", "  待命 ") == "待命",
		"copy_format: pair spacing trims both fields and omits a gap for an empty field")
	check(CopyFormat.split_meta("甲队    \u00b7\t  布阵") == PackedStringArray(["甲队", "布阵"])
		and Glossary.resolve_copy("甲队    \u00b7  布阵") == "甲队\u2004布阵",
		"copy_format: legacy middle dots with uneven spaces normalize without changing the fields")
	check(CopyFormat.split_meta("甲队 \u2009  布阵") == PackedStringArray(["甲队", "布阵"])
		and Glossary.resolve_copy("甲队\u2009布阵") == "甲队\u2004布阵",
		"copy_format: previous thin separators still resolve and split")
	# Ensure GameData.MATERIALS matches Glossary.RESOURCES without retired terms.
	for mat in Data.MATERIALS:
		var mname := String(mat.get("name", ""))
		check(mname == Glossary.resource_name(String(mat.get("id", ""))) and not Glossary.RETIRED_TERMS.has(mname),
			"glossary: Data.MATERIALS entry %s uses canonical name" % String(mat.get("id", "")))
	# Cross-table single-source-of-truth checks for items, forge, codex items, keepsakes and 36 NPCs.
	const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
	const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
	const CodexItemCatalog = preload("res://scripts/models/codex/codex_item_catalog.gd")
	const Keepsakes = preload("res://scripts/models/neighbors/camp_npc_keepsakes.gd")
	for item in BagShop.ITEMS:
		var iid := String(item.id)
		check(String(item.name) == Glossary.item_name(iid), "glossary: BagShop item %s matches Glossary.ITEMS" % iid)
	for ins in ForgeWorkshop.INSCRIPTIONS:
		check(String(ins.name) == Glossary.inscription_name(String(ins.id)), "glossary: inscription %s matches Glossary" % String(ins.id))
	for oil in ForgeWorkshop.OILS:
		check(String(oil.name) == Glossary.oil_name(String(oil.id)), "glossary: oil %s matches Glossary" % String(oil.id))
	for doc in ForgeWorkshop.DOCTRINES:
		check(String(doc.name) == Glossary.doctrine_name(String(doc.id)), "glossary: doctrine %s matches Glossary" % String(doc.id))
	for entry in CodexItemCatalog.CATALOG:
		var cid := String(entry.id)
		var cname := String(entry.name)
		var expected := ""
		if String(entry.kind) == "material":
			expected = Glossary.resource_name("metals" if cid == "metal" else cid)
		elif String(entry.kind) == "item":
			expected = Glossary.item_name(cid)
		elif String(entry.kind) == "inscription":
			expected = Glossary.inscription_name(String(entry.forge_kind))
		elif String(entry.kind) == "oil":
			expected = Glossary.oil_name(String(entry.oil_id))
		check(cname == expected, "glossary: CodexItemCatalog %s matches Glossary (%s)" % [cid, expected])
	for ks in Keepsakes.KEEPSAKES:
		check(String(ks.name) == Glossary.keepsake_name(String(ks.id)), "glossary: keepsake %s matches Glossary.KEEPSAKES" % String(ks.id))
	for npc in CampNpcs.NPCS:
		var nid := String(npc.id)
		check(String(npc.name) == Glossary.npc_name(nid) and String(npc.title) == Glossary.npc_title(nid),
			"glossary: NPC %s name/title match Glossary (%s %s)" % [nid, Glossary.npc_name(nid), Glossary.npc_title(nid)])
	check(Glossary.npc_name("pet_kohaku") == "小麦" and Glossary.npc_title("innkeeper_osuzu") == "万屋女将" and Glossary.keepsake_name("ks_innkeeper_osuzu") == "木算盘",
		"glossary: disambiguated NPC/title/keepsake canonical terms active")
	const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
	var copy_errors := CopyCatalog.validate_self()
	check(copy_errors.is_empty(), "copy_catalog: validate_self passes with concise plain copy (%s)" % [", ".join(copy_errors)])
	for item in BagShop.ITEMS:
		check(String(item.desc) == CopyCatalog.item_desc(String(item.id)), "copy_catalog: BagShop desc matches CopyCatalog for " + String(item.id))
	for entry in CodexItemCatalog.CATALOG:
		if String(entry.kind) == "item":
			check(String(entry.desc) == CopyCatalog.item_desc(String(entry.id)), "copy_catalog: CodexItemCatalog desc matches CopyCatalog for " + String(entry.id))


func _test_window_layout() -> void:
	# Work areas exclude taskbars; negative origins cover displays left/above primary.
	for usable in [Rect2i(0, 0, 800, 560), Rect2i(0, 0, 1024, 728), Rect2i(0, 0, 1366, 728), Rect2i(0, 0, 1920, 1040), Rect2i(0, 0, 2560, 1400), Rect2i(0, 0, 3840, 2080), Rect2i(0, 0, 3440, 1400), Rect2i(0, 0, 5120, 1400), Rect2i(60, 40, 1860, 1040), Rect2i(-1080, -300, 1080, 1880), Rect2i(-2560, 40, 2560, 1400)]:
		for scale in [1.0, 1.25, 1.5, 2.0]:
			var plan := WindowLayout.plan(usable, scale)
			var fits: bool = usable.encloses(plan.dock) and usable.encloses(plan.management) and usable.encloses(plan.map) and usable.encloses(plan.dialog) and usable.encloses(plan.floating) and usable.encloses(plan.concealed)
			var expected_canvas := WindowLayout.management_canvas_size()
			var expected_aspect := float(expected_canvas.x) / float(expected_canvas.y)
			var fixed_canvas: bool = plan.management_canvas == expected_canvas and plan.management.size.x > 0 and plan.management.size.y > 0 and absf(float(plan.management.size.x) / float(plan.management.size.y) - expected_aspect) <= 0.03
			check(fits and fixed_canvas and plan.management.end.y < plan.dock.position.y, "window layout fits %s at %d%% with fixed 1120x700 canvas without overlapping dock" % [usable, scale * 100])
			check(plan.dock.position.x == usable.position.x and plan.dock.end == usable.end, "camp spans the full usable width and touches the bottom at %s / %d%%" % [usable, scale * 100])
			check(plan.dock_canvas == Vector2i(1280, 160) and absf(float(plan.dock.size.x) / 8.0 - plan.dock.size.y) <= 0.5, "camp retains its fixed 8:1 ratio across displays and DPI at %s / %d%%" % [usable, scale * 100])
			var uniform := true
			for fraction in [0.85, 0.7, 0.5]:
				var reduced := WindowLayout.plan(usable, scale, true, fraction)
				uniform = uniform and reduced.dock_canvas == plan.dock_canvas and usable.encloses(reduced.dock)
				uniform = uniform and absf(reduced.dock.size.x - plan.dock.size.x * fraction) <= 1 and absf(reduced.dock.size.y - plan.dock.size.y * fraction) <= 1
				uniform = uniform and reduced.dock.end.y == usable.end.y and absi(reduced.dock.get_center().x - usable.get_center().x) <= 1
			check(uniform, "manual camp sizing preserves the composition and scales both axes at %s / %d%%" % [usable, scale * 100])
	var native := WindowLayout.plan(Rect2i(0, 0, 1920, 1040), 1.0)
	var retina := WindowLayout.plan(Rect2i(0, 0, 3840, 2080), 2.0)
	check(retina.management.size == native.management.size * 2 and retina.dock.size == native.dock.size * 2, "4K 200% preserves logical text and button sizes")
	check(native.floating.size == WindowLayout.floating_canvas_size() and retina.floating.size == native.floating.size * 2, "floating window keeps notification-sized logical dimensions at high DPI")
	var other := WindowLayout.plan(Rect2i(-1280, 0, 1280, 984), 1.5, false)
	check(other.management_bounds.end.y > other.dock.position.y, "independent monitor does not reserve space for another monitor's dock")
	var recovered := WindowLayout.clamp_position(Vector2i(-1900, -400), Vector2i(1000, 500), Rect2i(0, 40, 1366, 688))
	check(Rect2i(0, 40, 1366, 688).encloses(Rect2i(recovered, Vector2i(1000, 500))), "lost monitor position recovers inside remaining work area")

func _test_idle_start() -> void:
	var model := Model.new()
	check(not model.has_method("begin_battle"), "default model waits for explicit expedition start")
	model.state.stage = 4
	model.state.wins = 7
	model.state.gold = 1000
	var restored := LegacyCampModel.new()
	restored.state = model.state.duplicate(true)
	restored.tick(Data.CAMP_PERIOD)
	check(restored.state.stage == 4 and restored.state.wins == 7 and restored.combat_clock == 0, "loading progress and waiting cannot advance combat")
	check(restored.state.gold == 1000 + Data.camp_gold(1), "idle camp still produces without combat rewards")
	check(restored.select_region(0) and not restored.battle_started, "selecting a region does not start an idle battle")
	# 法师挂在"露米 Lv.8 ＋ 营火 Lv.4"后面（见 Data.UNLOCKS），这里把门槛推上去。
	restored.member_by_id("cleric").level = 8
	restored.state.camp = 4
	restored.recruit("mage")
	check(restored.toggle_party("mage") and not restored.battle_started and restored.enemies.is_empty(), "editing roster does not initialize battle")
	restored.running = true
	advance(restored, 10)
	check(restored.state.wins == 7 and restored.combat_clock == 0, "running flag alone cannot bypass preparation")
	restored.begin_battle()
	check(restored.battle_started and restored.running and not restored.enemies.is_empty(), "explicit battle entry initializes legacy simulation")
	restored.stop_battle()
	advance(restored, 10)
	check(not restored.battle_started and not restored.running and restored.enemies.is_empty() and restored.state.wins == 7, "stop clears battle without changing saved progression")

func _test_economy() -> void:
	var model := Model.new()
	# 价格整体乘了 PRICE_SCALE（见 Data），开局那点金币不够升一级，先补足。
	model.state.gold = Data.level_cost({"id": "knight", "level": 1}) + 500
	var previous: int = model.state.gold
	check(model.upgrade("knight"), "upgrade succeeds with sufficient gold")
	check(model.state.gold == previous - Data.level_cost({"id": "knight", "level": 1}) and model.member_by_id("knight").level == 2, "upgrade charges exact cost once")
	model.state.gold = 0
	var before: Dictionary = model.state.duplicate(true)
	check(not model.upgrade("ranger") and model.state == before, "unaffordable upgrade leaves state unchanged")
	var wood_cost := Data.forge_amount({"id": "ranger", "gear": 0})
	var gold_cost := Data.forge_gold_cost({"id": "ranger", "gear": 0})
	model.state.wood = wood_cost
	model.state.gold = gold_cost
	check(model.forge("ranger") and model.state.wood == 0 and model.state.gold == 0,
		"forge spends wood and gold at exact balance")
	model.state.gold = 1000
	check(not model.forge("ranger") and model.member_by_id("ranger").gear == 1,
		"forge rejects insufficient materials even with gold")
	model.state.wood = 1000
	model.state.gold = gold_cost - 1
	check(not model.forge("ranger") and model.member_by_id("ranger").gear == 1,
		"forge rejects insufficient gold even with materials")
	# 招募改成刺客（工会锁在"莱恩 Lv.5"后面）；法师要走露米 Lv.8，会把下面营火用例的起手等级弄脏。
	# 刺客是第 4 种职业，所以营火得先到 Lv.4（职业容量 3 → 4），招完再退回去测扩建价目。
	model.member_by_id("knight").level = 5
	model.state.camp = 4
	model.state.gold = Data.recruit_cost(3)
	check(model.recruit("rogue") and model.state.gold == 0, "recruit spends the advertised amount")
	check(not model.recruit("rogue") and model.state.roster.size() == 4, "duplicate recruitment rejected")
	check(not model.recruit("unknown"), "unknown class rejected")
	model.state.camp = 1
	model.state.gold = Data.camp_upgrade_gold(1)
	model.state.wood = Data.camp_upgrade_wood(1)
	model.state.materials.iron = Data.camp_upgrade_iron(1) - 1
	var blocked := model.availability("camp")
	var before_expansion := model.export_state()
	check(not blocked.ok and blocked.reason == "还差 铁锭 1" and model.execute("camp") == blocked,
		"camp expansion: the action reports the same iron shortfall as the preview")
	check(model.export_state() == before_expansion, "camp expansion: a missing material leaves all balances and progress intact")
	model.state.materials.iron = Data.camp_upgrade_iron(1)
	check(model.upgrade_camp() and model.state.camp == 2 and model.state.gold == 0 and model.state.wood == 0 and model.material_amount("iron") == 0,
		"camp upgrade charges gold, wood and iron")
	model.state.gold = 100000000
	model.state.wood = 100000000
	model.state.materials.iron = 100000000
	# 等级硬墙跟着营火走：营火推到很高时，上限撞到绝对上限 MAX_LEVEL。
	model.state.camp = 60
	model.member_by_id("knight").level = Data.level_cap(60)
	model.member_by_id("knight").gear = Data.MAX_GEAR
	check(not model.upgrade("knight") and not model.forge("knight"), "level and gear caps enforced")
	# 营火天花板挂在区域进度上：一分钱都不缺，只要没通关区域就一级都扩不了。
	model.state.gold = 100000000
	model.state.wood = 100000000
	model.state.materials.iron = 100000000
	model.state.camp = Data.camp_cap(0)
	check(model.camp_at_cap() and not model.upgrade_camp(),
		"camp ceiling: a full purse cannot push past the region's ceiling")
	check(String(model.availability("camp").reason).contains("通关"),
		"camp ceiling: the refusal names the cure (clear the region) instead of quoting a price")
	# 通关一个区域，天花板抬一档，同一笔钱立刻又能花了。
	model.state.unlocked = 1
	check(not model.camp_at_cap() and model.upgrade_camp() and model.state.camp == Data.camp_cap(0) + 1,
		"camp ceiling: clearing a region lifts the ceiling by one step")

	var final_camp_model := Model.new()
	final_camp_model.state.unlocked = Data.REGIONS.size() - 1
	final_camp_model.state.camp = Data.camp_cap(final_camp_model.state.unlocked)
	final_camp_model.member_by_id("knight").level = Data.level_cap(final_camp_model.state.camp)
	check(final_camp_model.snapshot().camp_at_maximum and not final_camp_model.availability("camp").ok,
		"camp ceiling: the final authored region exposes completed construction without allowing another upgrade")
	check(String(final_camp_model.availability("camp").reason).contains("全部扩建") and not final_camp_model.ledger.camp_upgrade_note(final_camp_model).contains("通关"),
		"camp ceiling: final construction guidance never promises an unavailable next region")
	check(String(final_camp_model.availability("upgrade", "knight").reason).contains("最高等级"),
		"camp ceiling: final training guidance names the real content limit instead of asking for impossible construction")
	final_camp_model.state.camp -= 1
	check(not final_camp_model.snapshot().camp_at_maximum,
		"camp ceiling: entering the last region alone does not mark unfinished construction as completed")

	var frontier_model := Model.new()
	frontier_model.state.unlocked = 1
	frontier_model.state.region = 0
	frontier_model.state.camp = Data.camp_cap(1)
	frontier_model.state.progress = {"0":Data.PROGRESS_FULL, "1":1}
	var frontier_snapshot := frontier_model.snapshot()
	check(int(frontier_snapshot.camp_frontier.index) == 1 and int(frontier_snapshot.camp_frontier.progress) == 1 and int(frontier_snapshot.progress) == Data.PROGRESS_FULL,
		"camp frontier: construction reports the furthest region while legacy selected-region progress stays independent")
	check(String(frontier_model.availability("camp").reason).contains(str(Data.REGIONS[1].name)) and frontier_model.ledger.camp_upgrade_note(frontier_model).contains(str(Data.REGIONS[1].name)),
		"camp frontier: expansion instructions name the region whose duel actually raises the cap")


func _test_combat() -> void:
	var model := LegacyCampModel.new(true)
	model.state.auto_advance = false
	advance(model, 35)
	check(model.state.wins >= 1 and model.state.gold > Data.starting_state().gold, "starter team wins and gains loot")
	check(model.state.stage == 1 and model.state.region == 0, "farming repeats same stage")
	model.running = false
	var health: int = model.allies[0].health
	var gold: int = model.state.gold
	# 从干净的周期起点开始数，否则前面几十秒的余量会混进下面的"两跳"里。
	# 多给 1 秒：advance 是 6000 次 0.05 累加，浮点误差会让"正好 300 秒"差一点点。
	model.camp_clock = 0.0
	advance(model, Data.CAMP_PERIOD * 2.0 + 1.0)
	check(model.allies[0].health == health, "pause stops combat")
	check(model.state.gold == gold + Data.camp_gold(int(model.state.camp)) * 2, "camp produces while combat paused")
	var faster := LegacyCampModel.new(true)
	var normal := LegacyCampModel.new(true)
	faster.speed = 2
	normal.running = false
	faster.running = false
	advance(faster, 10)
	advance(normal, 10)
	check(faster.state.gold == normal.state.gold, "battle speed does not multiply passive production")
	model = LegacyCampModel.new()
	for member in model.state.roster:
		member.level = 30
	# 区域决斗的门槛：进度满 + 追随者够。追随者只来自首次通关，所以这里直接铺一份"前 3 关都通过"的记录。
	model.state.progress = {"0": Data.PROGRESS_FULL}
	model.state.cleared = ["stage_001", "stage_002", "stage_003"]
	model.state.stage = Data.DUEL_STAGE
	check(model.duel_ready(), "the region duel unlocks only with a full bar and enough followers")
	model.begin_battle()
	advance(model, 10)
	check(model.state.unlocked >= 1 and model.state.region >= 1, "boss victory unlocks and advances region")
	check(not model.select_region(3) and not model.select_region(-1), "invalid regions rejected")
	# 门槛没到就别把人丢进决斗：开场拦回第 4 关，而不是让玩家白打一场必败的首领战。
	var gated := LegacyCampModel.new()
	gated.state.stage = Data.DUEL_STAGE
	gated.begin_battle()
	check(gated.state.stage == Data.DUEL_STAGE - 1, "an unqualified duel falls back to the last challenge stage")
	model = LegacyCampModel.new()
	check(not model.select_region(1), "locked regions rejected")
	model.state.region = 2
	model.state.unlocked = 2
	model.state.stage = 5
	model.state.party = ["ranger"]
	model.begin_battle()
	var saw_retreat := false
	for i in range(1200):
		model.tick(0.05)
		if model.rest > 3:
			saw_retreat = true
			break
	check(saw_retreat and model.state.wins == 0 and model.state.gold >= Data.starting_state().gold, "defeat preserves resources and enters recovery")
	advance(model, 8.5)
	check(model.allies[0].health > 0, "party revives automatically after retreat")
	var healer := LegacyCampModel.new()
	# 开局只派 2 人（营火 Lv.1 的派遣上限），这里显式把露米换进来再测治疗。
	healer.state.party = ["knight", "cleric"]
	healer.begin_battle()
	healer.allies[0].health = 30
	healer.allies[1].turns = 2
	healer.allies[1].timer = 0
	healer.tick(0.05)
	check(healer.allies[0].health > 30, "cleric heals the weakest living teammate")
	var mage := LegacyCampModel.new()
	mage.state.gold = 1000
	mage.member_by_id("cleric").level = 8
	mage.state.camp = 4
	mage.recruit("mage")
	mage.toggle_party("mage")
	mage.begin_battle()
	mage.allies[2].turns = 2
	mage.allies[2].timer = 0
	mage.tick(0.05)
	check(mage.enemies[1].health < mage.enemies[1].hp and mage.enemies[2].health < mage.enemies[2].hp, "mage skill damages multiple enemies")

func _test_party() -> void:
	var model := Model.new()
	model.state.gold = 10000
	# 开局编队 2 人（营火 Lv.1 的上限）：先拆到只剩 1 人，再验证"不能拆空"。
	check(model.toggle_party("ranger") and model.state.party.size() == 1, "can remove members")
	check(not model.toggle_party("knight"), "cannot remove last member")
	check(not model.toggle_party("mage"), "cannot deploy an unowned hero")
	check(model.toggle_party("cleric") and model.state.party.size() == 2, "camp 1 allows a second member")
	check(not model.toggle_party("ranger") and model.state.party.size() == 2,
		"camp 1 caps the party at two")

	# 三条容量曲线：派遣 2→3→4→5、招募 4→5→6、职业 4→5→6。
	check(Data.party_cap(1) == 2 and Data.party_cap(4) == 3 and Data.party_cap(8) == 4 and Data.party_cap(12) == 5 and Data.party_cap(99) == 5,
		"party capacity steps 2 -> 3 -> 4 -> 5 with camp, never past 5")
	check(Data.roster_cap(1) == 4 and Data.roster_cap(6) == 5 and Data.roster_cap(12) == 6,
		"roster capacity steps 4 -> 5 -> 6 with camp")
	# 职业上限必须**不低于**人数上限：开局三个成员已经把 3 种职业占满，
	# 底数留在 3 就等于"大厅里的人一个都招不进来"。
	check(Data.job_cap(1) == 4 and Data.job_cap(4) == 5 and Data.job_cap(8) == 6,
		"job capacity steps 4 -> 5 -> 6 with camp")
	check(Data.job_cap(1) >= Data.roster_cap(1) and Data.job_cap(12) >= Data.roster_cap(12),
		"job capacity never gates tighter than the roster itself")
	model.state.camp = 3
	check(not model.toggle_party("ranger") and model.state.party.size() == 2,
		"camp 3 still caps the party at two")
	model.state.camp = 4
	check(model.toggle_party("ranger") and model.state.party.size() == 3, "camp 4 unlocks a third slot")

	# 法师与刺客各自的解锁门槛；刺客是第 5 种职业，要营火 Lv.8 才装得下。
	model.member_by_id("knight").level = 5
	model.member_by_id("cleric").level = 8
	model.state.gold = 100000
	model.state.camp = 8
	model.recruit("mage")
	model.recruit("rogue")
	check(model.roster_cap() == 5 and model.state.roster.size() == 5, "camp 8 lets the roster grow to five")
	check(model.toggle_party("mage") and model.state.party.size() == 4, "can deploy fourth member")
	check(not model.toggle_party("rogue") and model.state.party.size() == 4, "party limit enforced")
	model.state.camp = 12
	check(model.toggle_party("rogue") and model.state.party.size() == 5, "camp 12 unlocks the fifth deployment slot")
	check(SaveStore.validate(model.export_state()).is_empty(), "five active members need campaign progress")
	for stage in 15: model.state.cleared.append(Expedition.stage_id_at(stage))
	check(SaveStore.validate(model.export_state()).get("party",[]) == model.state.party, "stage 15 preserves all five deployed members")
	var five_battle := Expedition.new()
	var five_errors := five_battle.begin(0,model.state.party,model.state.roster,1)
	var red_units: Array = five_battle.snapshot().get("units",[]).filter(func(unit): return unit.get("team","") == "red")
	check(five_errors.is_empty() and red_units.size() == 5, "expedition spawns all five deployed members")

	# 招募上限要自己说出来：旅团满员时原因必须是"旅团已满"，而不是含糊地怪金币。
	var gated := Model.new()
	gated.state.gold = 100000
	gated.state.roster.append({"id": "mage", "archetype": "mage", "level": 1, "gear": 0,
		"broken": false, "awakened": false, "spec": "",
		"talent": {"hp": 1.0, "atk": 1.0, "spd": 1.0}})
	var reason := String(gated.availability("recruit", "rogue").reason)
	check(reason.contains("旅团已满"), "roster cap explains itself instead of hiding behind gold")

func _test_offline() -> void:
	var model := Model.new()
	model.state.last_seen = 1000
	# 周期改成 150 秒之后，"离线多久 = 几跳"必须一律从 Data.CAMP_PERIOD 推，
	# 不许再写死 30 —— 这条测试以前就是这么写死的，改周期时它第一个红。
	var two_ticks := int(Data.CAMP_PERIOD * 2.0)
	var result := model.apply_offline(1000 + two_ticks)
	check(result.gold == Data.camp_gold(1) * 2 and result.wood == Data.camp_wood(1) * 2, "two camp periods of offline time yield two ticks")
	check(model.apply_offline(1000 + two_ticks).gold == 0, "same timestamp cannot grant rewards twice")
	model.state.last_seen = 2000
	check(model.apply_offline(1000).gold == 0, "clock rollback never removes currency")
	check(model.apply_offline(2000).gold == 0, "clock rollback cannot re-award an elapsed interval")
	model.state.last_seen = 1000
	result = model.apply_offline(1000 + 86400)
	check(result.seconds == 28800 and result.gold == Data.camp_gold(1) * int(28800.0 / Data.CAMP_PERIOD), "offline rewards capped at eight hours")
	check(model.state.wins == 0, "offline rewards do not invent combat wins")

func _test_growth() -> void:
	# 1) 首级升级：扣费与属性变化
	var model := Model.new()
	model.state.gold = 5000
	model.state.wood = 5000
	var before := Data.stats({"id": "knight", "level": 1, "gear": 0})
	var upgraded: bool = model.upgrade("knight")
	check(upgraded, "growth: first upgrade succeeds")
	check(int(model.state.gold) == 5000 - Data.level_cost({"id": "knight", "level": 1}), "growth: the first upgrade charges exactly one level")
	var after := Data.stats({"id": "knight", "level": 2, "gear": 0})
	check(int(after.hp) == 231 and int(after.hp) > int(before.hp), "growth: level 2 raises hp 210 -> 231")
	check(int(after.def) == 8, "growth: armor grows 0.8 per level")

	# 2) 资源不足时不能升级，余额与等级都不变
	var poor := Model.new()
	poor.state.gold = Data.level_cost({"id": "knight", "level": 1}) - 1
	var blocked: Dictionary = poor.availability("upgrade", "knight")
	check(not blocked.ok and String(blocked.reason).begins_with("还差"), "growth: insufficient gold reports shortage")
	check(not poor.upgrade("knight") and int(poor.member_by_id("knight").level) == 1, "growth: failed upgrade changes nothing")

	# 3) v2：职业斜率决定满级差异，成本为指数
	var knight_max: float = float(Data.stats({"id": "knight", "level": 20, "gear": 0}).hp) / 210.0
	var mage_max: float = float(Data.stats({"id": "mage", "level": 20, "gear": 0}).hp) / 105.0
	check(knight_max > mage_max * 1.8, "growth: tank outgrows mage in hp by design (%.2f vs %.2f)" % [knight_max, mage_max])
	var knight_atk: float = float(Data.stats({"id": "knight", "level": 20, "gear": 0}).atk) / 15.0
	var mage_atk: float = float(Data.stats({"id": "mage", "level": 20, "gear": 0}).atk) / 30.0
	check(mage_atk > knight_atk * 1.8, "growth: mage outgrows tank in attack by design (%.2f vs %.2f)" % [mage_atk, knight_atk])
	check(Data.level_cost({"id": "rogue", "level": 20}) > Data.level_cost({"id": "rogue", "level": 10}) * 3,
		"growth: level cost is exponential, not linear")

	# 4) 等级是"指数墙 + 硬墙"：硬墙挂营火（营火 Lv.+5），封顶 MAX_LEVEL
	var gated := Model.new()
	gated.state.gold = 100000
	check(Data.level_cap(1) == 6 and Data.level_cap(10) == 15 and Data.level_cap(200) == Data.MAX_LEVEL,
		"growth: level cap follows the camp (+5) and stops at the absolute ceiling")
	gated.member_by_id("knight").level = 6
	var capped: Dictionary = gated.availability("upgrade", "knight")
	check(not capped.ok and String(capped.reason).contains("扩建营火"),
		"growth: the camp wall names its own cure instead of saying 'max level'")
	gated.state.camp = 10
	check(gated.availability("upgrade", "knight").ok, "growth: raising the camp re-opens the same upgrade")

	# 4b) 突破与专精：秘银驱动
	var rising := Model.new()
	rising.state.gold = 100000
	rising.member_by_id("knight").level = 4
	check(not rising.availability("breakthrough", "knight").ok, "growth: breakthrough needs level 5")
	rising.member_by_id("knight").level = 5
	check(String(rising.availability("breakthrough", "knight").reason).contains("秘银"),
		"growth: breakthrough is gated by metal, not gold")
	rising.state.metals = 1
	check(rising.breakthrough("knight") and rising.member_by_id("knight").broken,
		"growth: breakthrough consumes metal and unlocks spec")
	check(int(rising.state.metals) == 0, "growth: breakthrough spends exactly one metal")
	check(rising.availability("spec", "knight@bulwark").ok, "growth: spec becomes available after breakthrough")
	check(rising.specialize("knight", "bulwark"), "growth: spec choice applies")
	var tank_plain := int(Data.stats({"id": "knight", "level": 10, "gear": 0}).hp)
	var tank_bulwark := int(Data.stats({"id": "knight", "level": 10, "gear": 0, "spec": "bulwark"}).hp)
	check(tank_bulwark > tank_plain, "growth: bulwark raises hp (%d -> %d)" % [tank_plain, tank_bulwark])
	var sniper := StatMapper.definition("ranger", {"id": "ranger", "level": 10, "gear": 0, "spec": "sniper"})
	check(is_equal_approx(float(sniper.range), 4.5),
		"growth: ranger sniper extends range to 4.5 (4.2 + one hurt radius)")
	var flame := StatMapper.definition("mage", {"id": "mage", "level": 10, "gear": 0, "spec": "flame"})
	check(is_equal_approx(float(flame.aoe_radius), 1.1), "growth: mage flame widens splash to 1.1")

	# 5) 强化：吃的是该角色自己的材料线（刺客 = 兽皮），花费指数增长，每 2 级缩短攻击间隔
	var forged := Model.new()
	forged.state.wood = 5000
	forged.state.gold = 5000
	forged.state.roster.append({"id": "rogue", "level": 1, "gear": 0, "broken": false, "awakened": false, "spec": ""})
	forged.state.materials.hide = 5000
	var interval_before := float(Data.stats({"id": "rogue", "level": 1, "gear": 0}).interval)
	check(forged.forge("rogue") and forged.forge("rogue"), "growth: two forges succeed")
	check(int(forged.material_amount("hide")) == 5000 - Data.forge_amount({"id": "rogue", "gear": 0}) - Data.forge_amount({"id": "rogue", "gear": 1}),
		"growth: rogue pays its own hide line for both forges, not wood")
	check(int(forged.state.wood) == 5000, "growth: a non-ranger's forge never touches wood")
	check(int(forged.state.gold) == 5000 - Data.forge_gold_cost({"id": "rogue", "gear": 0}) - Data.forge_gold_cost({"id": "rogue", "gear": 1}),
		"growth: forging charges gold on top of the material line")
	var interval_after := float(Data.stats({"id": "rogue", "level": 1, "gear": 2}).interval)
	check(interval_after < interval_before and is_equal_approx(interval_after, 1.15),
		"growth: gear +2 shortens attack interval to 1.15s")

	# 6) 存档往返后成长状态不变
	var exported: Dictionary = forged.export_state()
	var restored := Model.new()
	restored.restore_state(exported)
	check(int(restored.member_by_id("rogue").gear) == 2, "growth: restore keeps forge level")
	check(Data.stats(restored.member_by_id("rogue")) == Data.stats({"id": "rogue", "level": 1, "gear": 2}),
		"growth: restore reproduces the same stats")

	# 7) 属性映射：1 级 0 强化必须与战斗基准完全一致
	var baseline: Dictionary = StatMapper.baseline("tank")
	var mapped: Dictionary = StatMapper.definition("knight", {"id": "knight", "level": 1, "gear": 0})
	check(mapped == baseline, "growth: level 1 mapping equals the battle baseline")
	mapped.hp = -1.0
	check(StatMapper.baseline("tank").hp == baseline.hp, "growth: customized definitions leave the battle template intact")
	var table := StatMapper.BATTLE_CONFIG.classes()
	table.tank.damage = -1.0
	check(StatMapper.BATTLE_CONFIG.classes().tank.damage == baseline.damage, "growth: editing a class table leaves the defaults intact")
	var fallback := StatMapper.baseline("unknown")
	fallback.damage = -1.0
	check(StatMapper.baseline("warrior").damage > 0, "growth: fallback templates are independent mutable copies")
	var maxed: Dictionary = StatMapper.definition("knight", {"id": "knight", "level": 20, "gear": 10})
	check(float(maxed.hp) > float(baseline.hp) * 5.0, "growth: maxed knight exceeds 5x baseline hp")
	check(is_equal_approx(float(maxed.range), float(baseline.range)),
		"growth: range stays a class constant, never grows")
	check(StatMapper.battle_class("cleric") == "mage", "growth: cleric borrows the mage behaviour template")


## 职业锁 **已停用**（2026-10-28）：大厅曾经刷出三个全是"未解锁"的职业，
## 一个都招不了，而"换一批"只换名字不换职业，玩家刷一百次还是那三张灰卡。
##
## 这组断言现在守两件事：
## 1) 没有任何职业会被锁住 —— 大厅里出现的人一定招得动；
## 2) 六个槽位的职业永远是一个排列 —— 重复职业会让旅团按立绘建卡时互相顶掉
##    （表现就是编队条上有人灰着、旅团名单少一个人）。
func _test_unlocks() -> void:
	var model := Model.new()
	for hero in Data.HEROES:
		var id := String(hero.id)
		check(model.hero_unlocked(id) and not model.hero_locked(id),
			"recruit: %s is recruitable from the start" % id)
	var blocked := 0
	for row in model.lobby():
		if not bool(row.get("unlocked", true)):
			blocked += 1
	check(blocked == 0, "recruit: every candidate in the lobby is actually recruitable")
	var seen := {}
	var visuals := {}
	var unique_visuals := true
	for slot_id in Data.SLOTS:
		seen[model.archetype_of(String(slot_id))] = true
		var visual := Data.visual_of_slot(model.state.slots, String(slot_id))
		unique_visuals = unique_visuals and not visual.is_empty() and not visuals.has(visual)
		visuals[visual] = true
	# 槽位数从 6 放到 12 之后，"六个槽位 = 六个职业的排列"这条契约换成了两条：
	#   1) 十二个槽位把六种职业全覆盖（不然某条材料线这一局就断了）；
	#   2) 立绘一张都不许重复 —— 旅团网格是一张立绘一张卡，撞了就少一个人。
	check(seen.size() == Data.HEROES.size() and Data.SLOTS.size() >= 8 and Data.ROSTER_LIMIT >= 8,
		"recruit: the twelve slots cover all six archetypes and the roster can pass eight people")
	check(unique_visuals and visuals.size() == Data.SLOTS.size(),
		"recruit: no two slots share a portrait, so the roster grid never loses a member")
	# 只剩两道真门：营火名额与金币。
	model.state.gold = Data.recruit_cost(model.state.roster.size())
	check(model.recruit("mage"), "recruit: an unowned archetype can be recruited with enough gold")
	model.state.gold = 0
	check(not model.recruit("rogue"), "recruit: gold is still a real gate")
	var snap: Dictionary = model.snapshot()
	var leftovers := 0
	for row in snap.members.values():
		if not bool(row.unlocked) or not String(row.unlock_text).is_empty():
			leftovers += 1
	check(leftovers == 0, "snapshot: no member carries a leftover unlock requirement")


## 槽位纠错与"换一批"的边界。
##
## 背景：refresh_lobby 曾经重掷**职业**，掷出过"两个槽位同职业"的脏档。
## 旅团界面是按立绘建卡的，重复职业会互相顶掉 —— 表现就是编队条上有人灰着、
## 旅团名单少一个人（露米那个 bug）。这组断言把这个回归钉死。
func _test_slots_repair() -> void:
	var model := Model.new()
	var member_ids: Array = []
	for member in model.state.roster:
		member_ids.append(String(member.id))
	var open: Array = []
	for slot_id in Data.SLOTS:
		if not member_ids.has(String(slot_id)):
			open.append(String(slot_id))
	var broken: Dictionary = (model.state.slots as Dictionary).duplicate(true)
	# 造脏：把两个没入队的槽位改成和成员一样的职业。
	broken[open[0]]["archetype"] = model.archetype_of(String(member_ids[0]))
	broken[open[1]]["archetype"] = model.archetype_of(String(member_ids[1]))
	var dirty: Dictionary = model.state.duplicate(true)
	dirty["slots"] = broken

	var restored := Model.new()
	restored.restore_state(dirty)
	# 重复职业现在是合法的（12 人 / 6 职），所以"修回一个排列"这条已经不成立了。
	# 真正要守的是：每个槽位都落在一个真实职业上，而且立绘互不相同 ——
	# 后者才是"名单里少一个人"那个 bug 的直接防线。
	var legal := true
	var visuals := {}
	for slot_id in Data.SLOTS:
		var archetype := String(restored.archetype_of(String(slot_id)))
		legal = legal and not Data.hero(archetype).is_empty()
		visuals[Data.visual_of_slot(restored.state.slots, String(slot_id))] = true
	check(legal and visuals.size() == Data.SLOTS.size(),
		"slots: loading a corrupted save repairs every slot onto a real archetype with its own portrait")
	var kept := true
	for member_id in member_ids:
		kept = kept and restored.archetype_of(String(member_id)) == model.archetype_of(String(member_id))
	check(kept, "slots: repairing never changes an existing member's archetype")

	# 换一批：只换名字与天赋，职业一个都不许动。
	var before := {}
	for slot_id in Data.SLOTS:
		before[String(slot_id)] = restored.archetype_of(String(slot_id))
	restored.state.gold = Data.LOBBY_REFRESH_COST + 10
	check(restored.refresh_lobby(), "lobby: a refresh goes through")
	var stable := true
	for slot_id in Data.SLOTS:
		stable = stable and String(before[String(slot_id)]) == restored.archetype_of(String(slot_id))
	check(stable, "lobby: 换一批 rerolls names and talents only, never archetypes")
	var names := {}
	var clashes := 0
	for slot_id in Data.SLOTS:
		var name := Data.slot_name(restored.state.slots, String(slot_id))
		if names.has(name):
			clashes += 1
		names[name] = true
	check(clashes == 0, "lobby: a refresh never hands out a name someone else already has")


## 天赋：离散档位、三项独立、随人固定、档位受营火门槛、刷新收费、入队锁定、乘在最终倍率上。
func _test_talent() -> void:
	# 1) 离散：任何一次 roll 都必须正好落在某一档的倍率上，不存在档内小数。
	#    这是"档位化"的全部意义——界面能说"这是出众档"，玩家读得懂。
	var grid := {}
	for tier in Data.TALENT_TIERS:
		grid[float(tier.mult)] = true
	var on_grid := true
	for hero in Data.HEROES:
		for attempt in range(150):
			var talent := Data.roll_talent(String(hero.id), attempt, 10)
			for key in Data.TALENT_KEYS:
				on_grid = on_grid and grid.has(float(talent[key]))
	check(on_grid, "talent: every roll lands exactly on a tier, never between two")

	# 2) 随人：同一 (hero_id, attempt) 永远得到同一组倍率。
	var first := Data.roll_talent("ranger", 3, 10)
	var second := Data.roll_talent("ranger", 3, 10)
	check(first == second, "talent: the same hero and attempt always roll the same numbers")
	check(Data.roll_talent("ranger", 4, 10) != first, "talent: refreshing rolls a different set")
	check(Data.roll_talent("mage", 3, 10) != first, "talent: different heroes get different rolls")

	# 3) 营火门槛：档位进池子是分级的，营火不够时高档位**根本抽不到**。
	check(Data.talent_pool(1).size() == 2 and Data.talent_pool(3).size() == 3
		and Data.talent_pool(6).size() == 4 and Data.talent_pool(10).size() == 5,
		"talent: each camp milestone widens the draw pool by one tier")
	var capped := true
	for hero in Data.HEROES:
		for attempt in range(300):
			var talent := Data.roll_talent(String(hero.id), attempt, 1)
			for key in Data.TALENT_KEYS:
				capped = capped and float(talent[key]) <= float(Data.TALENT_TIERS[1].mult) + 0.001
	check(capped, "talent: a level-1 camp physically cannot roll above 普通")
	var gate: Dictionary = Data.next_talent_gate(1)
	check(int(gate.get("camp", 0)) == 3, "talent: the UI can name the next camp needed for a better tier")
	check(Data.next_talent_gate(10).is_empty(), "talent: at camp 10 the whole staircase is open")

	# 4) 保底：三项全落偏弱会让人觉得"这个角色废了"，所以至少抬一项到普通。
	var all_weak := 0
	for hero in Data.HEROES:
		for attempt in range(400):
			var talent := Data.roll_talent(String(hero.id), attempt, 1)
			var weak := 0
			for key in Data.TALENT_KEYS:
				if float(talent[key]) < 1.0:
					weak += 1
			if weak == 3:
				all_weak += 1
	check(all_weak == 0, "talent: the floor stops a hero from rolling three 偏弱 stats")

	# 5) 分布形状：档位频率是严格阶梯，出众以上稀少但不是不存在。
	var counts := {}
	var samples := 0
	for hero in Data.HEROES:
		for attempt in range(600):
			var talent := Data.roll_talent(String(hero.id), attempt, 10)
			for key in Data.TALENT_KEYS:
				var id := Data.talent_tier_id(float(talent[key]))
				counts[id] = int(counts.get(id, 0)) + 1
				samples += 1
	var plain_rate := float(int(counts.get("plain", 0))) / float(samples)
	var rare_rate := float(int(counts.get("great", 0)) + int(counts.get("peerless", 0))) / float(samples)
	check(int(counts.get("weak", 0)) > int(counts.get("plain", 0))
		and int(counts.get("plain", 0)) > int(counts.get("good", 0))
		and int(counts.get("good", 0)) > int(counts.get("great", 0))
		and int(counts.get("great", 0)) > int(counts.get("peerless", 0)),
		"talent: tier frequency is a strict staircase, each tier rarer than the one below")
	check(plain_rate >= 0.28 and plain_rate <= 0.50,
		"talent: most single stats sit on 普通 (got %.0f%%)" % (plain_rate * 100.0))
	check(rare_rate >= 0.03 and rare_rate <= 0.14,
		"talent: 出众 and above stay a real but small surprise (got %.1f%%)" % (rare_rate * 100.0))

	# 6) 刷新与锁定：每天第一次免费，之后 20 金币；入队后锁死。
	var model := Model.new()
	model.state.talent_free_at = 0
	var mage_before := model.talent_of("mage").duplicate(true)
	model.state.gold = 100
	var attempt_before := model.talent_attempt("mage")
	check(model.talent_free_ready(), "talent: a fresh save has its daily free reroll in hand")
	check(model.refresh_talent("mage") and int(model.state.gold) == 100 and not model.talent_free_ready(),
		"talent: the daily free reroll costs nothing and is consumed")
	var free_at := int(model.state.talent_free_at) + Data.TALENT_FREE_PERIOD
	check(not model.talent_free_ready(free_at - 1) and model.talent_free_ready(free_at),
		"talent: shared free refresh becomes available at the exact cooldown boundary")
	check(not model.availability("lobby").ok and not model.refresh_lobby() and model.state.gold == 100,
		"talent: using the free individual refresh leaves the batch refresh at its full price")
	check(model.talent_attempt("mage") == attempt_before + 1, "talent: a refresh counts as one more attempt")
	check(model.talent_of("mage") != mage_before, "talent: a refresh replaces the three multipliers")
	check(model.refresh_talent("mage") and int(model.state.gold) == 100 - Data.TALENT_REFRESH_COST,
		"talent: the second reroll that day costs exactly the configured gold")
	model.state.gold = 0
	check(not model.refresh_talent("mage"), "talent: a paid refresh needs gold")
	model.state.gold = 100
	check(not model.refresh_talent("knight"), "talent: a recruited member is locked in for good")
	check(not model.availability("talent", "knight").ok, "talent: the action reports why a locked member cannot reroll")

	# 7) 费用：天赋档位进费用，所以"带最强的四个"不再是唯一解。
	var plain_row := {"id": "knight", "talent": {"hp": 1.00, "atk": 1.00, "spd": 1.00}}
	var peerless_row := {"id": "knight", "talent": {"hp": 1.18, "atk": 1.00, "spd": 1.00}}
	check(Data.member_cost(plain_row) == int(Data.HERO_COST.knight),
		"talent: a plain member costs exactly the class base")
	check(Data.member_cost(peerless_row) == int(Data.HERO_COST.knight) + int(Data.TALENT_COST_BONUS.peerless),
		"talent: a 绝世 member costs more to field, which is the point of the budget")

	# 8) 高等级同样乘天赋：倍率是相对值，不会被等级稀释。
	var plain := {"id": "ranger", "level": 20, "gear": 0,
		"talent": {"hp": 1.0, "atk": 1.0, "spd": 1.0}}
	var gifted := {"id": "ranger", "level": 20, "gear": 0,
		"talent": {"hp": 1.12, "atk": 1.12, "spd": 1.05}}
	var plain_mult: Dictionary = Data.growth_multipliers(plain)
	var gifted_mult: Dictionary = Data.growth_multipliers(gifted)
	check(is_equal_approx(float(gifted_mult.hp), float(plain_mult.hp) * 1.12),
		"talent: hp multiplies the final growth, so Lv.20 keeps the full 12%")
	check(is_equal_approx(float(gifted_mult.damage), float(plain_mult.damage) * 1.12),
		"talent: damage multiplies the final growth at any level")
	check(float(gifted_mult.interval) < float(plain_mult.interval),
		"talent: a higher agility stat shortens the attack interval")

	# 9) 存档往返保留天赋表与成员倍率。
	var store := SaveStore.new("user://unit_talent_%d.json" % Time.get_ticks_usec())
	check(store.write(model.state) == OK, "talent: a save carrying talents writes")
	var reloaded := store.read()
	var reloaded_mage: Dictionary = reloaded.get("talents", {}).get("mage", {})
	check(is_equal_approx(float(reloaded_mage.get("hp", 0.0)), float(model.state.talents.mage.hp))
		and int(reloaded_mage.get("attempt", -1)) == int(model.state.talents.mage.attempt),
		"talent: the unrecruited talent table round-trips")
	check(float(reloaded.roster[0].talent.hp) == float(model.state.roster[0].talent.hp),
		"talent: a recruited member's multipliers round-trip")
	check(int(reloaded.get("talent_free_at", -1)) == int(model.state.talent_free_at),
		"talent: the daily free reroll timer round-trips")
	DirAccess.remove_absolute(store.path)
	for suffix in [".bak", ".tmp"]:
		if FileAccess.file_exists(store.path + suffix):
			DirAccess.remove_absolute(store.path + suffix)


## 材料：木材是营地通用工料，其余五种只喂一个职业，而且只有招到那个职业才产出。
func _test_materials() -> void:
	var model := Model.new()
	# 专属料比金币/木材慢：营地每 30 秒结算一次，专属料每 3 次才产一份（= 90 秒）。
	model.tick(Data.CAMP_PERIOD)
	check(int(model.material_amount("iron")) == 0, "material: the guard's line waits for its own slower cycle")
	model.tick(Data.CAMP_PERIOD * 2.0)
	check(int(model.material_amount("iron")) == 1, "material: the guard's line produces iron once the guard is on the roster")
	check(int(model.material_amount("ash")) == 1, "material: the priest's line produces ash")
	for mat_id in ["hide", "dust", "amber"]:
		check(int(model.material_amount(mat_id)) == 0, "material: %s stays at zero while nobody of that class is hired" % mat_id)
	check(int(model.state.wood) == Data.starting_state().wood + 3 * Data.camp_wood(1), "material: wood still comes from the camp itself")

	# 各吃各的线：游侠吃木材，守卫吃铁锭，互不挪用。
	model.state.wood = 1000
	model.state.materials.iron = 1000
	model.state.gold = 1000
	var wood_row := {"id": "ranger", "gear": 0}
	var iron_row := {"id": "knight", "gear": 0}
	var wood_need := Data.forge_amount(wood_row)
	var gold_need := Data.forge_gold_cost(wood_row)
	check(model.forge("ranger") and int(model.state.wood) == 1000 - wood_need, "material: the ranger pays wood")
	check(int(model.state.gold) == 1000 - gold_need, "material: forging also charges gold")
	check(model.forge("knight") and int(model.material_amount("iron")) == 1000 - Data.forge_amount(iron_row),
		"material: the guard pays iron, not wood")
	check(int(model.state.wood) == 1000 - wood_need, "material: forging the guard leaves the ranger's wood alone")
	check(int(model.state.gold) == 1000 - gold_need * 2, "material: gold is charged per forge regardless of the line")

	# 招到刺客才开始产兽皮：解锁一个职业 = 打通一条材料线。
	# 刺客是第 4 种职业，营火要先到 Lv.4；测完把营火退回 Lv.1，好让下面的扩建价目从 Lv.1 起算。
	model.member_by_id("knight").level = 5
	model.state.camp = 4
	model.state.gold = 1000
	model.recruit("rogue")
	model.tick(Data.CAMP_PERIOD * 3.0)
	check(int(model.material_amount("hide")) == 1, "material: hiring the assassin starts the hide line")

	# 营火扩建也从 Lv.2 起要铁锭
	model.state.camp = 1
	model.state.gold = 1000
	model.state.wood = 1000
	model.state.materials.iron = 0
	check(not model.upgrade_camp(), "material: camp expansion refuses without the guard's iron")
	model.state.materials.iron = Data.camp_upgrade_iron(1)
	check(model.upgrade_camp(), "material: camp expansion proceeds once the iron is there")

	# 存档：材料是后加字段，缺失按 0 处理，不会判成损坏
	var exported: Dictionary = model.export_state()
	var restored := Model.new()
	restored.restore_state(exported)
	check(int(restored.material_amount("iron")) == int(model.material_amount("iron")), "material: round-trip keeps the counts")
	var legacy := exported.duplicate(true)
	legacy.erase("materials")
	var validated: Dictionary = SaveStore.validate(legacy)
	check(not validated.is_empty() and int(validated.materials.iron) == 0,
		"material: a save written before materials existed still loads")

## 玩法与美术的接缝守卫：界面上成员是靠 hero.visual_id 绑到 catalog.json 的卡面上的。
## 这一条以前没人守，合并 main 之后 6 个角色全都没了 visual_id，界面上属性表全是「—」、
## 「已编队」列表空着、突破/专精/觉醒三个按钮根本点不进去，但所有测试都是绿的。
func _test_art_binding() -> void:
	var library := CharacterLibrary.new(true)
	check(not library.entries.is_empty(), "art: 美术目录里至少有一个角色")
	var used := {}
	for hero in Data.HEROES:
		var id := String(hero.id)
		var visual_id := Data.visual_of(id)
		check(not visual_id.is_empty() and library.frames(visual_id) != null, "art: %s 的 visual_id 指向存在的美术资源（%s）" % [id, visual_id])
		check(not used.has(visual_id), "art: %s 的 visual_id 没有被别的角色占用（%s）" % [id, visual_id])
		used[visual_id] = true
	check(used.size() == Data.HEROES.size(), "art: 每个角色都有独立的美术绑定")
	# 全百名角色接入守卫：50 位人类全在 VISUAL_POOLS，每幕十境均覆盖全部 50 种魔物（40 常规 + 10 首领，零重复零撞车）。
	var gallery_raw := FileAccess.get_file_as_string("res://assets/characters/gallery_catalog.json")
	var gallery_parsed: Variant = JSON.parse_string(gallery_raw)
	check(gallery_parsed is Dictionary, "art: gallery_catalog.json 可解析")
	if gallery_parsed is Dictionary:
		var g_humans := {}
		var g_monsters := {}
		for role in (gallery_parsed as Dictionary).get("roles", []):
			var rid := str(role.id)
			if rid.count("/") != 2:
				continue
			if rid.begins_with("Humans/"):
				g_humans[rid] = true
			elif rid.begins_with("Monsters/"):
				g_monsters[rid] = true
		var all_humans := Data.all_human_visuals()
		var human_ok := all_humans.size() == 50 and g_humans.size() == 50
		for h in all_humans:
			if not g_humans.has(h):
				human_ok = false
		check(human_ok, "art: 全部 50 位现役人类已接入招募立绘池且与 gallery_catalog 完全一致")
		var per_act := Expedition.ExpeditionCatalog.REGIONS_PER_ACT
		check(Expedition.REGION_ENEMY_VISUALS.size() == 2 * per_act and Expedition.BOSS_VISUALS.size() == 2 * per_act,
			"art: both campaign acts have a lineup and boss per region")
		for act in 2:
			var first := act * per_act
			var reg_monsters := {}
			var boss_monsters := {}
			var overlap := false
			for r_table in Expedition.REGION_ENEMY_VISUALS.slice(first, first + per_act):
				for cid in ["warrior", "archer", "mage", "tank"]:
					var mv := String((r_table as Dictionary).get(cid, ""))
					if mv.is_empty() or reg_monsters.has(mv) or not g_monsters.has(mv):
						overlap = true
					reg_monsters[mv] = true
			for bv in Expedition.BOSS_VISUALS.slice(first, first + per_act):
				var sbv := String(bv)
				if sbv.is_empty() or boss_monsters.has(sbv) or reg_monsters.has(sbv) or not g_monsters.has(sbv):
					overlap = true
				boss_monsters[sbv] = true
			check(not overlap and reg_monsters.size() == 40 and boss_monsters.size() == 10 and (reg_monsters.size() + boss_monsters.size()) == g_monsters.size(),
				"art: act %d covers all 40 regular enemies and 10 distinct bosses" % (act + 1))


func _test_achievements() -> void:
	var model := Model.new()
	check(model.state.achievements.is_empty(), "achievement: a fresh crew starts with none unlocked")
	model.state.gold = 200000
	model.state.wood = 200000
	model.state.materials.iron = 200000
	model.state.camp = 10
	for i in range(4):
		model.execute("upgrade", "knight")
	check(model.state.achievements.has("level_5"), "achievement: reaching level 5 unlocks the milestone")
	var unique := {}
	for id in model.state.achievements:
		unique[id] = true
	check(unique.size() == model.state.achievements.size(), "achievement: unlocked list never duplicates an id")
	var before_count: int = model.state.achievements.size()
	model.execute("upgrade", "knight")
	check(model.state.achievements.size() >= before_count, "achievement: further progress keeps earlier unlocks")
	check(model.state.achievements.has("camp_10"), "achievement: camp level 10 recognised on the next check")

	for i in range(5):
		model.execute("forge", "knight")
	check(model.state.achievements.has("gear_5"), "achievement: gear +5 unlocks")

	# all_level_10 不能在队伍参差时误会解锁
	var mixed := Model.new()
	check(not Achievements.evaluate(mixed.state).any(func(row): return row.id == "all_level_10" and bool(row.unlocked)),
		"achievement: all-members milestone stays locked while levels differ")

	var spent := Data.starting_state()
	spent.gold = 0
	spent.achievements = ["gold_10000"]
	check(Achievements.evaluate(spent).any(func(row): return row.id == "gold_10000" and bool(row.unlocked)),
		"achievement: spending gold never relocks an earned milestone")
	check(Achievements.newly_unlocked(spent, spent.achievements).is_empty(),
		"achievement: retained unlocks cannot emit duplicate notifications")
	spent.camp = 10
	var excluded := ["camp_5"]
	var visible_ids := []
	for row in Achievements.evaluate(spent):
		if row.unlocked and not excluded.has(row.id):
			visible_ids.append(row.id)
	check(visible_ids.has("gold_10000") and visible_ids.has("camp_10")
		and Achievements.newly_unlocked(spent, excluded) == visible_ids,
		"achievement: model and panel agree on retained and newly earned milestones in catalog order")

	# 未知 id 不能写进存档
	var tampered := Data.starting_state()
	tampered.achievements = ["level_5", "not_a_real_achievement"]
	check(SaveStore.validate(tampered).is_empty(), "achievement: unknown ids are rejected by the save validator")

	# 每条成就都必须写明阶段与奖励：以后加一条忘了写 reward，这里先红。
	var missing: Array[String] = []
	var stages := {}
	for entry in Data.ACHIEVEMENT_STAGES:
		stages[int(entry.id)] = true
	for entry in Data.ACHIEVEMENTS:
		var id := String(entry.id)
		if not stages.has(int(entry.get("stage", 0))) or Achievements.reward_text(id).is_empty():
			missing.append(id)
	check(missing.is_empty(), "achievement: every entry sits in a stage and pays a reward (%s)" % ", ".join(missing))
	check(not Data.ACHIEVEMENT_STAGES.is_empty(), "achievement: the ladder declares its stages")

	# 奖励真的入账，而且只入一次。
	var paid := Model.new()
	paid.state.gold = 0
	paid.state.wood = 0
	paid.state.camp = 5
	paid._check_achievements()
	var camp_reward := Achievements.reward_of("camp_5")
	var want_wood := int(camp_reward.get("wood", 0))
	var want_gold := int(camp_reward.get("gold", 0))
	check(paid.state.achievements.has("camp_5"), "achievement: the camp milestone unlocks")
	check(paid.state.wood == 0 and paid.state.gold == 0 and paid.achievement_snapshot().pending_count == 1,
		"achievement: unlocking records an unclaimed reward without crediting the purse")
	var waiting := SaveStore.validate(paid.export_state())
	paid.restore_state(waiting)
	check(paid.execute("claim_achievement", "camp_5").ok and paid.state.wood == want_wood and paid.state.gold == want_gold,
		"achievement: a pending reward survives saving and pays exactly the authored amount")
	var collected := paid.export_state()
	paid.restore_state(SaveStore.validate(collected))
	check(not paid.execute("claim_achievement", "camp_5").ok and not paid.execute("claim_achievement", "camp_20").ok and paid.export_state() == collected,
		"achievement: duplicate and locked claims leave resources and progress untouched")
	var old := collected.duplicate(true)
	old.version = 5
	old.erase("pending_achievement_rewards")
	paid.restore_state(SaveStore.validate(old))
	check(paid.achievement_snapshot().pending_count == 0 and not paid.execute("claim_achievement", "camp_5").ok,
		"achievement: previously auto-paid legacy unlocks stay collected")
	var trial := Model.new()
	trial.restore_state(waiting)
	trial.ledger.set_test_mode(trial, true)
	check(trial.execute("claim_achievement", "camp_5").ok, "achievement: test-mode collection exercises the normal reward command")
	trial.ledger.set_test_mode(trial, false)
	check(trial.state.pending_achievement_rewards.has("camp_5") and trial.state.wood == waiting.wood,
		"achievement: rolling back test income also restores the pending claim")
	var invalid := collected.duplicate(true)
	invalid.pending_achievement_rewards = ["camp_20"]
	check(SaveStore.validate(invalid).is_empty(), "achievement: pending rewards must belong to unlocked achievements")
	invalid.pending_achievement_rewards = ["camp_5", "camp_5"]
	check(SaveStore.validate(invalid).is_empty(), "achievement: duplicate pending rewards are rejected")
	var capped := Model.new()
	capped.state.metals = Data.METAL_CAP
	for member in capped.state.roster:
		member.level = 10
	capped._check_achievements()
	check(not capped.execute("claim_achievement", "all_level_10").ok and capped.state.pending_achievement_rewards.has("all_level_10"),
		"achievement: a full mithril store preserves the entire unclaimed reward")
	capped.state.metals -= 1
	check(capped.execute("claim_achievement", "all_level_10").ok and capped.state.metals == Data.METAL_CAP,
		"achievement: freeing space lets the player collect the mithril")

	# ── 秘闻（隐藏成就）────────────────────────────────────────────────────
	# 一条判定一个"反常识"的玩法状态。这里逐条构造最小可判定状态：
	# 既验"该成立的成立"，也验"差一点点不成立"（否则以后谁把阈值写错都没人发现）。
	var secret_state := func() -> Dictionary:
		var state: Dictionary = Data.starting_state()
		state.roster = state.roster.duplicate(true)
		return state
	var secret_done := func(state: Dictionary, id: String) -> bool:
		for row in Achievements.evaluate(state):
			if String(row.id) == id:
				return bool(row.unlocked)
		return false
	var public_count := 0
	var secret_count := 0
	for entry in Data.ACHIEVEMENTS:
		if bool(entry.get("hidden", false)):
			secret_count += 1
		else:
			public_count += 1
	var fresh_snap: Dictionary = Model.new().achievement_snapshot()
	check(int(fresh_snap.total) == public_count and int(fresh_snap.secret_total) == secret_count,
		"achievement: the book counts public milestones and secrets separately (%d + %d)" % [
			int(fresh_snap.total), int(fresh_snap.secret_total)])
	check(int(fresh_snap.secret_unlocked) == 0,
		"achievement: a fresh crew has found none of the secrets")
	check(secret_count >= 6, "achievement: the secret shelf is actually stocked")

	# 遮蔽：未解锁的秘闻连名字、描述、奖励都不给看。
	# （这里不用跨行 lambda：GDScript 的匿名函数不支持在参数里换行续写，
	#   写成单行会超长，索性摊成一个循环。）
	var masked: Array = Achievements.evaluate(Data.starting_state()).filter(func(row): return bool(row.secret))
	var masked_ok: bool = masked.size() == secret_count
	for row in masked:
		masked_ok = masked_ok and String(row.name) == "？？？" and String(row.desc) == "做到之后才会显现" \
			and String(row.reward_text).is_empty() and (row.reward as Dictionary).is_empty() and not bool(row.unlocked)
	check(masked_ok, "achievement: locked secrets show a question mark, not the answer")

	var lone: Dictionary = secret_state.call()
	lone.party = ["knight"]
	lone.cleared = ["stage_001", "stage_002", "stage_003"]
	check(secret_done.call(lone, "lone_wolf"), "achievement: solo three clears unlocks 单枪匹马三连胜")
	var paired: Dictionary = secret_state.call()
	paired.party = ["knight", "ranger"]
	paired.cleared = ["stage_001", "stage_002", "stage_003"]
	check(not secret_done.call(paired, "lone_wolf"), "achievement: a two-person party never counts as solo")

	var bare: Dictionary = secret_state.call()
	bare.cleared = [Data.stage_id(0, Data.DUEL_STAGE)]
	check(secret_done.call(bare, "bare_hands"), "achievement: clearing a duel without gear unlocks 铁匠看了直摇头")
	var armed: Dictionary = secret_state.call()
	armed.cleared = [Data.stage_id(0, Data.DUEL_STAGE)]
	armed.roster[0].gear = 1
	check(not secret_done.call(armed, "bare_hands"), "achievement: a single forged piece breaks the bare-handed run")

	var even: Dictionary = secret_state.call()
	even.roster.append({"id": "mage", "archetype": "mage", "level": 5, "gear": 0,
		"broken": false, "awakened": false, "spec": ""})
	for member in even.roster:
		member.level = 5
	check(secret_done.call(even, "even_keel"), "achievement: four members on the exact same level unlock 强迫症极度舒适")
	even.roster[0].level = 6
	check(not secret_done.call(even, "even_keel"), "achievement: one level of drift breaks 强迫症极度舒适")

	var carried: Dictionary = secret_state.call()
	carried.roster[0].level = 15
	for index in range(1, carried.roster.size()):
		carried.roster[index].level = 5
	check(secret_done.call(carried, "carry"), "achievement: a ten-level lead unlocks 大爹带飞全场")
	carried.roster[0].level = 14
	check(not secret_done.call(carried, "carry"), "achievement: nine levels ahead is not a carry")

	var hoard: Dictionary = secret_state.call()
	hoard.wood = 60
	for entry in Data.MATERIALS:
		if String(entry.id) != "wood":
			hoard.materials[String(entry.id)] = 60
	check(secret_done.call(hoard, "hoarder"), "achievement: sixty of every material unlocks 只进不出貔貅命")
	hoard.materials["iron"] = 59
	check(not secret_done.call(hoard, "hoarder"), "achievement: one spent line breaks 只进不出貔貅命")

	var lucky: Dictionary = secret_state.call()
	lucky.lobby_rolled = 25
	check(secret_done.call(lucky, "gambler"), "achievement: twenty-five tavern rerolls unlock the gambler achievement")
	lucky.lobby_rolled = 24
	check(not secret_done.call(lucky, "gambler"), "achievement: twenty-four rerolls is not enough")

	var woke: Dictionary = secret_state.call()
	woke.roster[0].awakened = true
	check(secret_done.call(woke, "awakened"), "achievement: an awakened member unlocks 血脉觉醒")

	var swept: Dictionary = secret_state.call()
	for region in 3:
		for stage in range(1, Data.STAGES_PER_REGION + 1):
			swept.cleared.append(Data.stage_id(region, stage))
	check(secret_done.call(swept, "all_clear"), "achievement: the first three completed regions unlock 前三章全制霸")
	swept.cleared.pop_back()
	check(not secret_done.call(swept, "all_clear"), "achievement: one missing stage keeps 前三章全制霸 locked")

	# 新增公开成就（远征推图、首锻、满编出战、五境决斗）
	var clear_state: Dictionary = secret_state.call()
	check(not secret_done.call(clear_state, "first_clear"), "achievement: 第一关拿下 stays locked before any clear")
	clear_state.cleared = [Data.stage_id(0, 1)]
	check(secret_done.call(clear_state, "first_clear"), "achievement: clearing any first stage unlocks 第一关拿下")
	check(not secret_done.call(clear_state, "first_duel"), "achievement: a normal stage does not unlock 踢馆成功")
	clear_state.cleared.append(Data.stage_id(0, Data.DUEL_STAGE))
	check(secret_done.call(clear_state, "first_duel"), "achievement: clearing a region duel unlocks 踢馆成功")
	for r in range(1, 4):
		clear_state.cleared.append(Data.stage_id(r, Data.DUEL_STAGE))
	check(not secret_done.call(clear_state, "duels_5"), "achievement: four region duels keep 连踢五馆 locked")
	clear_state.cleared.append(Data.stage_id(4, Data.DUEL_STAGE))
	check(secret_done.call(clear_state, "duels_5"), "achievement: five region duels unlock 连踢五馆")

	var forge_state: Dictionary = secret_state.call()
	check(not secret_done.call(forge_state, "forge_first"), "achievement: 给武器开个光 stays locked at +0 gear")
	forge_state.roster[0].gear = 1
	check(secret_done.call(forge_state, "forge_first"), "achievement: forging any gear to +1 unlocks 给武器开个光")

	var party_state: Dictionary = secret_state.call()
	party_state.party = ["knight", "ranger", "cleric", "mage"]
	check(not secret_done.call(party_state, "full_party"), "achievement: four deployed members keep 五黑小队集结 locked")
	party_state.party.append("rogue")
	check(secret_done.call(party_state, "full_party"), "achievement: deploying five members unlocks 五黑小队集结")
	var team_b_party: Dictionary = secret_state.call()
	team_b_party.party = ["knight"]
	team_b_party.party_b = ["ranger", "cleric", "mage", "rogue", "paladin"]
	check(secret_done.call(team_b_party, "full_party"), "achievement: deploying five members in Team 2 (party_b) also unlocks 五黑小队集结")
	var split_lone: Dictionary = secret_state.call()
	split_lone.party = ["knight"]
	split_lone.party_b = ["ranger"]
	split_lone.cleared = ["stage_001", "stage_002", "stage_003"]
	check(not secret_done.call(split_lone, "lone_wolf"), "achievement: deploying a second team prevents 单枪匹马三连胜 solo exploit")

	# Direct forge_* model methods must also check achievements immediately (not solely via execute()).
	var forge_model := Model.new()
	forge_model.state.camp = 10
	forge_model.state.gold = 200000
	forge_model.state.wood = 200000
	for mk in ["iron", "hide", "dust", "ash", "amber"]:
		forge_model.state.materials[mk] = 200000
	check(forge_model.forge_smelt("wood", "iron", 1) and forge_model.state.achievements.has("forge_smelt_first"), "achievement: direct forge_smelt immediately unlocks 回炉重造")
	check(not forge_model.forge_craft_inscription("ironwall") and not forge_model.state.achievements.has("forge_inscription_first"), "achievement: retired inscription action grants no achievement")
	for _i in range(5):
		forge_model.forge_research("smelting")
	check(forge_model.state.achievements.has("forge_doctrine_5"), "achievement: direct forge_research immediately unlocks 工坊卷王")

	# Legacy stage IDs ("r1_s5" etc.) must canonicalize consistently across duel & all_clear checks.
	var legacy_duel: Dictionary = secret_state.call()
	legacy_duel.cleared = ["r1_s5"]
	check(secret_done.call(legacy_duel, "first_duel"), "achievement: legacy stage id r1_s5 canonicalizes for 踢馆成功")
	var legacy_all: Dictionary = secret_state.call()
	legacy_all.cleared = []
	for r in 3:
		for s in range(1, Data.STAGES_PER_REGION + 1):
			legacy_all.cleared.append("r%d_s%d" % [r + 1, s])
	check(secret_done.call(legacy_all, "all_clear"), "achievement: legacy stage ids r1_s1..r3_s5 canonicalize for 前三章全制霸")

	# Camp day rollover inside tick(delta) must unlock calendar/weather achievements immediately without waiting for CAMP_PERIOD.
	var day_model := Model.new()
	day_model.state.game_seconds = float(Data.CAMP_DAY_SECONDS) * 14.0 - 0.5 # 0.5s before Day 15 (weather_6 & festival_2)
	day_model.tick(1.0)
	check(day_model.state.achievements.has("weather_6") and day_model.state.achievements.has("festival_2") and day_model.state.pending_achievement_rewards.has("festival_2"), "achievement: crossing into a new camp day in tick() immediately unlocks and queues calendar/weather achievements")

	# 新增秘闻：天选之子入队 / 老三样打天下 / 大本营钉子户
	var chosen: Dictionary = secret_state.call()
	chosen.roster[0].talent = {"hp": 1.12, "atk": 1.00, "spd": 1.05}
	check(not secret_done.call(chosen, "peerless"), "achievement: great talent alone does not unlock 天选之子入队")
	chosen.roster[0].talent = {"hp": 1.18, "atk": 1.00, "spd": 1.00}
	check(secret_done.call(chosen, "peerless"), "achievement: a peerless talent member unlocks 天选之子入队")

	var trio: Dictionary = secret_state.call()
	trio.cleared = [Data.stage_id(0, Data.DUEL_STAGE)]
	check(secret_done.call(trio, "minimalist"), "achievement: clearing a duel with only the initial 3 members unlocks 老三样打天下")
	trio.roster.append({"id": "mage", "archetype": "mage", "level": 1, "gear": 0, "broken": false, "awakened": false, "spec": ""})
	check(not secret_done.call(trio, "minimalist"), "achievement: recruiting a 4th member breaks 老三样打天下")

	var homebody: Dictionary = secret_state.call()
	homebody.camp = Data.CAMP_CAP_BASE - 1
	check(not secret_done.call(homebody, "hearth_keeper"), "achievement: camp Lv.11 keeps 大本营钉子户 locked")
	homebody.camp = Data.CAMP_CAP_BASE
	check(secret_done.call(homebody, "hearth_keeper"), "achievement: camp Lv.12 with zero cleared stages unlocks 大本营钉子户")
	homebody.cleared = [Data.stage_id(0, 1)]
	check(not secret_done.call(homebody, "hearth_keeper"), "achievement: clearing any stage breaks 大本营钉子户")

	# 天气与四季成就（阴晴不定 / 陪你走过四季 / 老天爷全套皮肤 / 顶风冒雪去干架 / 赏月顺便打个架）
	var climate_state: Dictionary = secret_state.call()
	climate_state.game_seconds = 400.0
	check(not secret_done.call(climate_state, "weather_6"), "achievement: day 1 keeps 阴晴不定 locked")
	check(not secret_done.call(climate_state, "four_seasons"), "achievement: spring keeps 陪你走过四季 locked")
	check(not secret_done.call(climate_state, "all_weathers"), "achievement: day 1 keeps 老天爷全套皮肤 locked")
	climate_state.game_seconds = 14.5 * float(Data.CAMP_DAY_SECONDS) # Day 15 (6 distinct weathers)
	check(secret_done.call(climate_state, "weather_6"), "achievement: experiencing 6 weather types unlocks 阴晴不定")
	check(not secret_done.call(climate_state, "four_seasons"), "achievement: day 15 keeps 陪你走过四季 locked")
	climate_state.game_seconds = 90.5 * float(Data.CAMP_DAY_SECONDS) # Day 91 (Winter Day 1 -> all 4 seasons)
	check(secret_done.call(climate_state, "four_seasons"), "achievement: reaching winter after spring/summer/autumn unlocks 陪你走过四季")
	climate_state.game_seconds = 239.5 * float(Data.CAMP_DAY_SECONDS) # Day 240 (all 17 weathers incl. hail/hurricane/fog/frost/sunshower/sleet)
	check(secret_done.call(climate_state, "all_weathers"), "achievement: experiencing all 17 camp weathers unlocks 老天爷全套皮肤")

	# 岁时风物专类（天气/节气/历年/节假日/特殊事件成就与节气冬节秘闻）
	var almanac_ach: Dictionary = secret_state.call()
	almanac_ach.game_seconds = 400.0 # Day 1: 立春 + 新年 (1 festival, 0 events, 1 solar term)
	check(not secret_done.call(almanac_ach, "weather_12") and not secret_done.call(almanac_ach, "solar_terms_6") and not secret_done.call(almanac_ach, "solar_terms_24") and not secret_done.call(almanac_ach, "full_year") and not secret_done.call(almanac_ach, "festival_2") and not secret_done.call(almanac_ach, "festival_all") and not secret_done.call(almanac_ach, "event_all") and not secret_done.call(almanac_ach, "festival_battle"), "achievement: day 1 keeps all 岁时风物 category achievements locked")
	almanac_ach.game_seconds = 14.5 * float(Data.CAMP_DAY_SECONDS) # Day 15 (Spring Day 15 = 花见 -> 2 festivals)
	check(secret_done.call(almanac_ach, "festival_2"), "achievement: experiencing 2 camp festivals unlocks 好事成双")
	almanac_ach.game_seconds = 25.5 * float(Data.CAMP_DAY_SECONDS) # Day 26 (6th solar term 谷雨)
	check(secret_done.call(almanac_ach, "solar_terms_6") and not secret_done.call(almanac_ach, "solar_terms_24"), "achievement: experiencing 6 solar terms unlocks 一晃眼过一季")
	almanac_ach.game_seconds = 119.5 * float(Data.CAMP_DAY_SECONDS) # Day 120 (Year 1 Winter Day 30 = 除夜 -> 24 terms, 8 festivals, 4 events, >=12 weathers, but still Year 1)
	check(secret_done.call(almanac_ach, "weather_12") and secret_done.call(almanac_ach, "solar_terms_24") and secret_done.call(almanac_ach, "festival_all") and secret_done.call(almanac_ach, "event_all") and not secret_done.call(almanac_ach, "full_year"), "achievement: completing Year 1 Winter Day 30 unlocks 老天爷花样真多, 老黄历翻烂了, 逢节必过, 凑热闹专业户 while keeping 跨年成功 locked until Year 2")
	almanac_ach.game_seconds = 120.5 * float(Data.CAMP_DAY_SECONDS) # Day 121 (Year 2 Spring Day 1)
	check(secret_done.call(almanac_ach, "full_year"), "achievement: entering Year 2 (Day 121) unlocks 跨年成功")

	var holiday_fight: Dictionary = secret_state.call()
	holiday_fight.daily_logs = {"2": {"battles": 1}} # Day 2 is ordinary spring day (numeric save key)
	check(not secret_done.call(holiday_fight, "festival_battle") and not secret_done.call(holiday_fight, "christmas_battle") and not secret_done.call(holiday_fight, "solstice_battle"), "achievement: fighting on an ordinary day keeps festival and solstice battle achievements locked")
	holiday_fight.daily_logs = {"115": {"battles": 1}} # Day 115 = Year 1 Winter Day 25 (圣诞, numeric save key!)
	check(secret_done.call(holiday_fight, "festival_battle") and secret_done.call(holiday_fight, "christmas_battle") and not secret_done.call(holiday_fight, "solstice_battle"), "achievement: winning a battle on Christmas (numeric daily_logs key 115) unlocks 节假日三倍工资 and 别人团圆我打怪")
	holiday_fight.daily_logs = {"1-4-16": {"battles": 1}} # Year 1 Winter Day 16 = 冬至
	check(secret_done.call(holiday_fight, "solstice_battle"), "achievement: winning a battle on Winter Solstice unlocks 不是最热就最冷")

	var weather_fight: Dictionary = secret_state.call()
	weather_fight.daily_logs = {"1-1-01": {"battles": 1}} # Day 1 is calm spring day, not full moon
	check(not secret_done.call(weather_fight, "storm_battle"), "achievement: fighting on a calm day keeps 顶风冒雪去干架 locked")
	check(not secret_done.call(weather_fight, "moonlit_battle"), "achievement: fighting on day 1 keeps 赏月顺便打个架 locked")
	weather_fight.daily_logs = {"1-1-15": {"battles": 0}} # zero battles on day 15 should not trigger
	check(not secret_done.call(weather_fight, "storm_battle") and not secret_done.call(weather_fight, "moonlit_battle"),
		"achievement: zero battles on a storm or full-moon day keeps battle secrets locked")
	weather_fight.daily_logs = {"1-1-15": {"battles": 1}} # Day 15 is full moon (望月)
	check(secret_done.call(weather_fight, "moonlit_battle"), "achievement: winning a battle on a full moon day unlocks 赏月顺便打个架")
	weather_fight.daily_logs = {"1-2-26": {"battles": 1}} # Year 1 Summer Day 26 is Typhoon transit (hurricane = 9, severe weather)
	check(secret_done.call(weather_fight, "storm_battle"), "achievement: winning a battle on a severe weather day unlocks 顶风冒雪去干架")

	# 图鉴成就（小本本记了一半 / 远征怪物全摸透 / 四大天王全放倒）
	var codex_state: Dictionary = secret_state.call()
	codex_state.cleared = [Data.stage_id(0, 1), Data.stage_id(0, 2), Data.stage_id(0, 3)] # 4 regular enemies
	check(not secret_done.call(codex_state, "codex_half"), "achievement: 4 regular enemies keep 小本本记了一半 locked")
	for r in range(5):
		for s in range(1, Data.STAGES_PER_REGION + 1):
			var sid := Data.stage_id(r, s)
			if not codex_state.cleared.has(sid):
				codex_state.cleared.append(sid) # 5 regions * 5 unique monsters = 25
	check(secret_done.call(codex_state, "codex_half"), "achievement: recording 25 distinct expedition enemies unlocks 小本本记了一半")
	check(not secret_done.call(codex_state, "codex_boss_hunter"), "achievement: missing undead and inferno bosses keeps 四大天王全放倒 locked")
	codex_state.cleared.append_array([Data.stage_id(6, 5), Data.stage_id(8, 5)]) # +Undead & Inferno bosses
	check(secret_done.call(codex_state, "codex_boss_hunter"), "achievement: defeating bosses of all 4 factions unlocks 四大天王全放倒")
	check(not secret_done.call(codex_state, "codex_complete"), "achievement: partial regional roster keeps 远征怪物全摸透 locked")
	for r in Data.REGIONS.size():
		for s in range(1, Data.STAGES_PER_REGION + 1):
			var sid := Data.stage_id(r, s)
			if not codex_state.cleared.has(sid):
				codex_state.cleared.append(sid)
	check(secret_done.call(codex_state, "codex_complete"), "achievement: recording all 50 expedition enemies unlocks 远征怪物全摸透")

	# 双双躺平：判定只看存档里有没有"换家"记录，记录本身由远征结算写。
	var mutual_state: Dictionary = secret_state.call()
	check(not secret_done.call(mutual_state, "mutual"), "achievement: 双双躺平 stays locked before any mutual finish")
	mutual_state.mutual_wins = 1
	check(secret_done.call(mutual_state, "mutual"), "achievement: one mutual finish unlocks 双双躺平")

	# 结算口径：内核把"和"拆成超时/全灭两种，远征只认后者算过。
	check(Expedition.wave_outcome("red", "") == "victory", "expedition: a clean win is a win")
	check(Expedition.wave_outcome("draw", "wipe") == "mutual",
		"expedition: both sides wiped in the same moment still clears the wave")
	check(Expedition.wave_outcome("draw", "timeout") == "defeat",
		"expedition: running out of time is still a loss")
	check(Expedition.wave_outcome("blue", "") == "defeat",
		"expedition: getting wiped alone is a loss")

	# 结算时写进存档并换掉战报文案；奖励一分不少。
	var mutual_model := Model.new()
	mutual_model.state.gold = 0
	mutual_model.state.wood = 0
	mutual_model.grant_expedition_reward(100, 50, 0, 0, 1, true)
	check(int(mutual_model.state.mutual_wins) == 1 and String(mutual_model.recent_loot).begins_with("惨胜"),
		"expedition: a mutual finish is recorded and reported as a costly win")
	check(int(mutual_model.state.gold) == 100 and int(mutual_model.state.wood) == 50,
		"expedition: victory credits the stage payout and leaves its achievement reward pending")
	check(mutual_model.state.achievements.has("mutual"),
		"achievement: the mutual finish unlocks 双双躺平 on the spot")
	mutual_model.grant_expedition_reward(100, 50, 0, 0, 1, false)
	check(int(mutual_model.state.mutual_wins) == 1 and String(mutual_model.recent_loot).begins_with("远征胜利"),
		"expedition: a normal win never bumps the mutual counter")

	# 解锁之后不再遮蔽；而且"已经解锁过"这件事本身够用（条件不再成立也不回退）。
	var revealed: Dictionary = secret_state.call()
	revealed.achievements = ["gambler"]
	var shown: Dictionary = Achievements.evaluate(revealed).filter(func(row): return String(row.id) == "gambler")[0]
	check(bool(shown.unlocked) and String(shown.name) == Achievements.name_of("gambler")
		and String(shown.name) != "？？？" and not String(shown.reward_text).is_empty()
		and shown.reward == Achievements.reward_of("gambler"),
		"achievement: an unlocked secret reveals its name and reward for good")

	# 契约与架构守卫：快照严格符合 AchievementContract，模型层不依赖 scripts/views/，历法模型与视图重导出等价，确定性天气缓存准确。
	var Contract := preload("res://scripts/contracts/achievement_contract.gd")
	var fresh_errors: Array[String] = Contract.validate_snapshot(Model.new().achievement_snapshot())
	check(fresh_errors.is_empty(), "achievement contract: fresh snapshot passes strict validation (%s)" % ", ".join(fresh_errors))
	var blocked_snap: Dictionary = capped.achievement_snapshot()
	var blocked_errors: Array[String] = Contract.validate_snapshot(blocked_snap)
	check(blocked_errors.is_empty(), "achievement contract: claimed/pending/blocked snapshot passes strict validation (%s)" % ", ".join(blocked_errors))
	var blocked_row: Dictionary = blocked_snap.rows.filter(func(r): return String(r.id) == "all_level_10")[0]
	check(int(blocked_row.state) == Contract.PlaqueState.CLAIMED and String(blocked_row.claim_reason).is_empty(),
		"achievement contract: claimed row resolves to PlaqueState.CLAIMED with empty claim_reason")
	capped.state.metals = Data.METAL_CAP
	capped.state.pending_achievement_rewards = ["all_level_10"]
	var blocked_again: Dictionary = capped.achievement_snapshot()
	var blocked_again_row: Dictionary = blocked_again.rows.filter(func(r): return String(r.id) == "all_level_10")[0]
	check(Contract.validate_snapshot(blocked_again).is_empty() and int(blocked_again_row.state) == Contract.PlaqueState.BLOCKED and not String(blocked_again_row.claim_reason).is_empty(),
		"achievement contract: full-mithril pending row resolves to PlaqueState.BLOCKED with explicit claim_reason")
	var ach_src := FileAccess.get_file_as_string("res://scripts/models/achievements.gd")
	check(not ach_src.contains("res://scripts/views/"),
		"achievement architecture: scripts/models/achievements.gd has zero dependency on scripts/views/")
	var CalModel := preload("res://scripts/models/camp/camp_calendar_model.gd")
	var CalView := preload("res://scripts/views/camp/atmosphere/camp_calendar.gd")
	check(CalModel.new().conditions(15, false) == CalView.new().conditions(15, false),
		"achievement architecture: CampCalendar view re-export matches CampCalendarModel identically")
	Achievements._weather_count_cache.clear()
	var cache_state := Data.starting_state()
	cache_state.game_seconds = float(CalModel.CYCLE * 359.5)
	var first_w: int = int(Achievements.evaluate(cache_state).filter(func(r): return String(r.id) == "weather_6")[0].progress)
	var second_w: int = int(Achievements.evaluate(cache_state).filter(func(r): return String(r.id) == "weather_6")[0].progress)
	check(first_w == 6 and second_w == 6 and Achievements._weather_count_cache.has(360) and int(Achievements._weather_count_cache[360]) == CalModel.REGULAR_WEATHER_COUNT,
		"achievement performance: deterministic weather count cache matches full calendar scan")

	# 秘闻照常发奖，且只发一次。
	var secret_paid := Model.new()
	secret_paid.state.gold = 0
	secret_paid.state.wood = 0
	secret_paid.state.lobby_rolled = 25
	secret_paid._check_achievements()
	var lucky_reward := Achievements.reward_of("gambler")
	check(secret_paid.state.achievements.has("gambler")
		and secret_paid.state.wood == 0 and secret_paid.execute("claim_achievement", "gambler").ok
		and int(secret_paid.state.wood) == int(lucky_reward.get("wood", 0)),
		"achievement: a secret pays its reward like any other")
	secret_paid._check_achievements()
	check(int(secret_paid.state.wood) == int(lucky_reward.get("wood", 0)),
		"achievement: a secret never pays twice")

	# 存档往返保留成就；旧存档缺少该字段时按未达成处理
	var store := SaveStore.new("user://unit_achievement_%d.json" % Time.get_ticks_usec())
	check(store.write(model.state) == OK, "achievement: save with achievements writes")
	var reloaded := store.read()
	check(reloaded.achievements == model.state.achievements, "achievement: round-trip keeps unlocked ids")
	var legacy := Data.starting_state()
	legacy.erase("achievements")
	check(not SaveStore.validate(legacy).is_empty(), "achievement: legacy save without the field still loads")
	DirAccess.remove_absolute(store.path)
	for suffix in [".bak", ".tmp"]:
		if FileAccess.file_exists(store.path + suffix):
			DirAccess.remove_absolute(store.path + suffix)


func _test_migration() -> void:
	var clock_state := Data.starting_state()
	clock_state.created_at = 1700000000
	clock_state.last_seen = clock_state.created_at + Data.OFFLINE_CAP_SECONDS + 100
	clock_state.erase("game_seconds")
	var restored_clock := Model.new()
	restored_clock.restore_state(clock_state)
	check(restored_clock.state.game_seconds == Data.STARTING_DAY_SECONDS
		and SaveStore.validate(clock_state).game_seconds == Data.STARTING_DAY_SECONDS + Data.OFFLINE_CAP_SECONDS,
		"calendar: direct restore and file migration keep their distinct missing-time defaults")
	clock_state.game_seconds = INF
	restored_clock.restore_state(clock_state)
	check(restored_clock.state.game_seconds == Data.STARTING_DAY_SECONDS and SaveStore.validate(clock_state).is_empty(),
		"calendar: direct restore repairs infinite time while file validation rejects it")
	var legacy := {"version": 1, "gold": 500, "wood": 50, "camp": 3, "region": 0, "unlocked": 0,
		"stage": 1, "wins": 2, "roster": [{"id": "knight", "level": 25, "gear": 4},
		{"id": "ranger", "level": 50, "gear": 10}], "party": ["knight"], "auto_advance": true,
		"last_seen": 1000}
	var migrated := SaveStore.validate(legacy)
	check(not migrated.is_empty(), "migration: a v1 save still loads")
	check(int(migrated.version) == SaveStore.CURRENT_VERSION,
		"migration: the save is upgraded to the current version")
	check(int(migrated.roster[0].level) == 10 and int(migrated.roster[1].level) == 20,
		"migration: level 25 and 50 rescale to 10 and 20")
	check(int(migrated.roster[1].gear) == 10, "migration: gear is preserved")
	check(migrated.roster[0].has("spec") and not bool(migrated.roster[0].broken),
		"migration: spec fields default to unbroken so the metal cost still applies")
	check(int(migrated.metals) == 0 and float(migrated.metal_clock) == 0.0, "migration: metals start at zero")
	check(int(migrated.gold) == 500 and int(migrated.camp) == 3, "migration: resources and camp survive unchanged")
	# v4 的两个新字段由迁移补零，老档不会因为"没有区域进度"被判损坏。
	check(migrated.progress is Dictionary and migrated.progress.is_empty(),
		"migration: region progress starts empty instead of failing the load")
	check(int(migrated.talent_free_at) == 0, "migration: the daily free reroll is available on an old save")
	# 营火天花板不夹老档：v1 档的营火 Lv.3 原样保留，而不是被新规则往下削。
	check(int(migrated.camp) == 3 and int(migrated.roster[1].level) == 20,
		"migration: the new ceiling never shrinks a legacy save")

	# Exercise both handoffs in the migration chain with the old shapes.
	var v6 := Data.starting_state()
	v6.version = 6
	v6.last_seen = 1700000000
	v6.erase("created_at")
	v6.erase("party_b")
	for key in Data.SLOTS.slice(6):
		v6.slots.erase(key)
	var parallel := SaveStore.validate(v6)
	check(not parallel.is_empty() and parallel.slots.size() == Data.SLOTS.size()
		and parallel.party_b.is_empty() and parallel.created_at == v6.last_seen
		and not v6.has("party_b") and v6.slots.size() == 6,
		"migration: v6 fills parallel roster fields without changing the input")

	var v11 := Data.starting_state()
	v11.version = 11
	for field in ["forge", "formations", "camp_hub", "shop"]:
		v11.erase(field)
	v11.inventory.erase("displayed_curios")
	v11.inventory.erase("locked_items")
	var workshop := SaveStore.validate(v11)
	check(not workshop.is_empty() and workshop.version == SaveStore.CURRENT_VERSION
		and workshop.forge.inscriptions.is_empty() and workshop.formations.is_empty()
		and workshop.camp_hub.caravan_bought.is_empty() and workshop.shop.offers.is_empty()
		and workshop.inventory.displayed_curios.is_empty() and workshop.inventory.locked_items.is_empty(),
		"migration: v11 reaches the current workshop, camp hub and inventory format")

	# 未来版本仍然受保护
	var future := legacy.duplicate(true)
	future.version = SaveStore.CURRENT_VERSION + 1
	check(SaveStore.validate(future).is_empty(), "migration: unknown future versions are still rejected")


func _test_expedition() -> void:
	var state := Data.starting_state()
	# 第 1 关是"开局就能打"的那一关：2 人 Lv.1 的起始队伍打得过（阶梯见 _test_expedition_ladder）。
	# 这里用标准的 3 人阵容走完整流程，测的是关卡本身而不是阵容门槛。
	var crew := ["knight", "ranger", "cleric"]
	var battle := Expedition.new()
	# 逐关配置应覆盖所有区域。
	check(Expedition.total_stages() == Data.REGIONS.size() * Data.STAGES_PER_REGION
		and Expedition.stage_list().size() == 100,
		"expedition: 20 regions x 5 stages generate 100 stages")
	check(Expedition.stage_id_at(0) == "stage_001" and Expedition.stage_id_at(49) == "stage_050"
		and Expedition.stage_id_at(99) == "stage_100" and Expedition.index_of_id("stage_100") == 99,
		"expedition: stage ids encode region and stage")
	check(Expedition.index_of_id("stage_008") == Data.STAGES_PER_REGION + 2
		and Expedition.region_of(7) == 1 and Expedition.stage_of(7) == 3,
		"expedition: region/stage round-trip through the linear index")
	check(Expedition.is_duel(Expedition.stage_index(0, Data.DUEL_STAGE))
		and not Expedition.is_duel(0),
		"expedition: only the fifth stage of a region is a duel")
	check(not battle.active(), "expedition: nothing runs before an explicit start")
	check(not battle.begin(Expedition.total_stages(), crew, state.roster, 1).is_empty(), "expedition: unknown stage is rejected")
	check(not battle.begin(0, [], state.roster, 1).is_empty(), "expedition: empty party is rejected")
	check(battle.begin(0, crew, state.roster, 7).is_empty(), "expedition: a valid start reports no errors")
	check(battle.active(), "expedition: the simulation becomes active after start")
	var guard := 0
	while battle.active() and guard < 60 * 60:
		battle.tick(1.0 / 60.0)
		guard += 1
	var snap: Dictionary = battle.snapshot()
	check(not battle.active() and String(snap.result) == "victory",
		"expedition: a fresh party clears stage 1")
	check(float(snap.elapsed) > 0.0 and float(snap.elapsed) <= Expedition.WAVE_SECONDS * Expedition.wave_count(0),
		"expedition: legacy elapsed time fits the wave budget")
	check(int(snap.wave) == Expedition.wave_count(0) - 1 and int(snap.waves) == Expedition.wave_count(0),
		"expedition: clearing a stage walks through every wave")
	check(is_equal_approx(float(snap.elapsed), guard / 60.0), "expedition: elapsed seconds match all ticks including wave transitions")
	var red_alive := 0
	for unit in snap.units:
		if String(unit.team) == "red" and float(unit.hp) > 0.0:
			red_alive += 1
	check(red_alive > 0, "expedition: the winner still has standing units")

	# 同一份 seed 必须复现同一结果
	var again := Expedition.new()
	again.begin(0, crew, state.roster, 7)
	var again_guard := 0
	while again.active() and again_guard < 60 * 60:
		again.tick(1.0 / 60.0)
		again_guard += 1
	check(String(again.snapshot().result) == String(snap.result), "expedition: same seed reproduces the outcome")

	# 奖励结构：首通 > 重复刷；秘银只出现在区域决斗的首通上（这是和营地挂机最明确的结构差异）。
	var duel := Expedition.stage_index(0, Data.DUEL_STAGE)
	var first: Dictionary = Expedition.reward_for(duel, true)
	var repeat: Dictionary = Expedition.reward_for(duel, false)
	check(int(first.gold) > int(repeat.gold) and int(first.wood) > int(repeat.wood),
		"expedition: a first clear pays more than a repeat run")
	check(int(first.metals) == Data.DUEL_METALS and int(repeat.metals) == 0,
		"expedition: only a duel's first clear ships the metal bounty")
	check(int(Expedition.reward_for(0, true).metals) == 0,
		"expedition: the challenge stages never pay metal, no matter how often they are cleared")
	check(int(Expedition.stage_list()[duel].repeat.gold) == int(repeat.gold),
		"expedition: the map advertises the reduced repeat payout")
	# 奖励只有一份口径：自动战斗和远征都从 Data.stage_reward() 取，不存在第二份手抄的数字。
	check(int(Expedition.reward_for(Expedition.stage_index(0, 2), true).gold)
		== int(Data.stage_reward(0, 2).gold),
		"expedition: stage payouts come from the single shared table")


## Rehearse every production encounter with legal, progressively stronger parties.
## Compare fixed formations and loadouts at the same progression budget.
func _test_expedition_ladder() -> void:
	var rows: Array = []
	var previous_hp := 0.0
	const Drops = preload("res://scripts/models/expedition/drop_settlement.gd")
	var journey := Five.fresh()
	# Full squad cells follow warrior, priest, tank, archer, mage. Earlier stages use arrival order.
	var split := [[2, 5], [0, 3], [2, 2], [1, 6], [1, 0]]
	var center := [[2, 4], [0, 4], [2, 3], [1, 5], [1, 2]]
	var flank := [[2, 2], [1, 5], [2, 5], [0, 6], [0, 3]]
	var wide := [[2, 6], [1, 0], [2, 2], [1, 7], [1, 1]]
	var upper := [[2, 3], [0, 2], [2, 2], [1, 3], [1, 2]]
	var exposed := [[0, 5], [2, 2], [0, 4], [2, 1], [2, 6]]
	var isolated := [[0, 6], [2, 0], [0, 7], [2, 3], [1, 1]]
	var top_edge := [[2, 0], [1, 0], [2, 1], [1, 1], [1, 2]]
	var alternatives := {
		12: wide, 19: upper, 20: center, 27: flank, 31: center, 32: flank,
		37: center, 38: wide, 94: center,
		95: top_edge, 97: top_edge, 98: center, 100: wide,
	}
	var legacy_stages := [
		15, 19, 26, 32, 34, 46, 49, 50, 55, 60, 65, 68, 70, 74,
		76, 81, 82, 83, 84, 87, 88, 89, 90, 92, 94, 95, 99, 100,
	]
	for stage in Expedition.total_stages():
		var number := stage + 1
		if REFERENCE_LOADOUTS.has(number):
			rows = REFERENCE_LOADOUTS[number]
		var level: int = REFERENCE_LEVELS[stage]
		if stage > 0:
			journey.cleared.append(Expedition.stage_id_at(stage - 1))
			journey.party.append_array(Drops.arrivals(journey, stage))
		var state := journey.duplicate(true)
		var crew: Array = state.party
		var expected := ["rogue", "ranger"]
		if number > 3: expected.append("knight")
		if number > 8: expected.append("mage")
		if number > 15: expected.append("cleric")
		var size := crew.size()
		check(crew.map(Five.template_id) == expected and size <= Five.party_limit(state),
			"ladder: stage %d uses only previously earned recruits" % number)
		if size == 5:
			crew = [crew[0], crew[4], crew[2], crew[1], crew[3]]
		var fire := Five.fire_cap(state)
		check(level <= Five.level_cap(fire, 4) and size <= int(Five.book.camp_progression.party_slots[fire - 1]),
			"ladder: stage %d party and level are reachable before clearing" % number)
		# Stage 15 also probes the four-member party before its first breakthrough.
		if number in legacy_stages:
			var legacy_level := 20 if number == 15 else level
			var legacy := _reference_roster(state, crew, legacy_level, rows, false, number == 100)
			check(not _campaign_clear(stage, crew, legacy, state.slots, split),
				"ladder: split deployment with legacy gear is vulnerable on stage %d" % number)
		var roster := _reference_roster(state, crew, level, rows, true, number == 100)
		# Match a losing layout to a winning one with the same roster, seed and equipment.
		if number in alternatives and number not in [19, 37, 38]:
			var comparison := roster
			if number == 12:
				# Unenhanced white sets still clear the early encounter with a wide formation.
				comparison = _reference_roster(state, crew, 12, [0, 0, 1, 4], true, false)
				check(_campaign_clear(stage, crew, comparison, state.slots, wide), "ladder: wide formation clears stage 12 on a lower budget")
			check(not _campaign_clear(stage, crew, comparison, state.slots, isolated if number == 20 else split),
				"ladder: alternative deployment loses with the same series gear on stage %d" % number)
		if number == 88:
			# Three gold sets and two purple sets leave the outcome sensitive to deployment.
			var mixed := _reference_roster(state, crew, level, [3, 10, 4, 5, 3], true, false)
			check(not _campaign_clear(stage, crew, mixed, state.slots, split), "ladder: mixed sets lose in split formation on stage 88")
			check(_campaign_clear(stage, crew, mixed, state.slots, flank), "ladder: same mixed sets win on the flank on stage 88")
		var vulnerable := {71: exposed, 84: upper, 90: isolated, 94: isolated, 99: exposed, 100: exposed}
		if number in vulnerable:
			check(not _campaign_clear(stage, crew, roster, state.slots, vulnerable[number]),
				"ladder: exposed backline loses with the same series gear on stage %d" % number)
		if number == 100:
			check(not _campaign_clear(stage, crew, roster, state.slots, center),
				"ladder: center deployment loses with the same series gear on stage %d" % number)
		var deployment: Array = alternatives.get(number, split)
		if number == 99:
			# Use the stage 30 choice for a second archer. Only the original five are promoted.
			var extra := Five.add_individual(state, "ranger")
			crew.append(extra)
			size = crew.size()
			check(Five.cleared_stage(state, 30) and size == 6 and size <= Five.party_limit(state)
				and not extra.is_empty() and extra != "ranger", "ladder: a distinct sixth recruit is available after stage 30")
			roster = _reference_roster(state, crew, level, rows, true, false)
			check(not _campaign_clear(stage, crew, roster, state.slots, upper + [[0, 0]]),
				"ladder: upper deployment loses with the same six members on stage 99")
			deployment = center + [[0, 3]]
		var passed := _campaign_clear(stage, crew, roster, state.slots, deployment)
		check(passed, "ladder: stage %d clears at reference level with %d members" % [number, size])
		check(is_equal_approx(Expedition.wave_limit(stage), 250.0), "legacy wave budget %d" % number)
		if Expedition.is_duel(stage):
			var art := Expedition.boss_visual(stage)
			check(not art.is_empty() and not Expedition.ENEMY_VISUALS.values().has(art), "unique boss art %d" % number)
			for wave in Expedition.template_of(stage).waves:
				for enemy in wave.enemies:
					if enemy.get("boss", false):
						check(enemy.hp > previous_hp, "base boss health rises across regions")
						previous_hp = enemy.hp


func _reference_roster(state: Dictionary, crew: Array, level: int, rows: Array, series: bool, finale: bool) -> Array:
	var f: Dictionary = state.five_class
	f.buildings.fire = Five.fire_cap(state)
	var roster := []
	for id: String in crew:
		var m := Five.member(id, level)
		var d := Five.development(level)
		d.merge(Five.Career.initial(d, Five.template_id(id), Five.job(id)))
		d.quality = rows[2] if crew.find(id) < rows[3] else 0
		var mid := ceili(Five.Aptitude.cap(d.quality) * 0.8)
		d.aptitude = {"hp": mid, "atk": mid, "def": mid}
		d.aptitude_pending = {}
		if d.breaks >= 2:
			var branches := Five.Career.branches(d.base_class_id, Five.Career.DATA.data)
			d.branch_id = branches[1 if not finale and Five.job(id) in ["cleric", "ranger"] else 0]
			d.has_specialized = true
			d.career_revision = 1
		_reference_talents(d, level)
		if rows[0] >= 0:
			var gear_quality: int = 4 if rows.size() == 5 and crew.find(id) < rows[4] else rows[0]
			for slot in Five.SLOTS:
				var uid := Five.new_item(f, slot, 0, gear_quality, Five.job(id))
				d.items[slot] = uid
				f.inventory[uid].enhance = rows[1]
				if series:
					var kind := "hp" if Five.job(id) == "knight" else "atk"
					var affix := {}
					if gear_quality >= 2: affix = preload("res://scripts/models/roster/gear_attributes.gd").Affixes.roll_options(gear_quality, kind)[4]
					f.inventory[uid].merge({"series": kind, "affix": affix})
		f.members[id] = d
		m.five = Five.profile(m, f)
		roster.append(m)
	return roster


func _reference_talents(d: Dictionary, level: int) -> void:
	d.level = level
	var pools := Five.Career.TalentTree.pools(d, d.branch_id)
	var gates: Array = Five.Career.TalentTree.DATA.data.depth_breaks
	for slot: String in pools:
		var remaining := int(pools[slot].total)
		var owner := str(d.base_class_id if slot in ["basic", "tech"] else d.branch_id)
		for lane: String in ["a", "b", "c"]:
			for i in gates.size():
				if remaining == 0 or gates[i] > d.breaks or (lane == "b" and i == 5):
					break
				d.talent_ranks["%s.%s.%s%d" % [owner, slot, lane, i + 1]] = 1
				remaining -= 1
	var plan := preload("res://scripts/models/roster/career/talent_rules.gd").repair(d)
	check(plan.ok and plan.refund_points == 0, "ladder: legal talent allocation for %s at level %d" % [d.base_class_id, level])
	d.erase("level")


func _campaign_clear(stage: int, crew: Array, roster: Array, slots: Dictionary, positions: Array) -> bool:
	var preferred := {}
	for j in crew.size():
		preferred[crew[j]] = positions[j]
	var cells := Expedition.resolve_placements(Expedition.map_of(stage), crew, roster, slots, preferred)
	if stage < 5:
		cells = Expedition.smart_default_placements(Expedition.map_of(stage), crew, roster, slots)
	var setup := CampaignSetup.build(stage, crew, roster, 31, cells, slots, {})
	if not setup.ok:
		check(false, "ladder: stage %d must start before comparing outcomes" % (stage + 1))
		return false
	var budget := int(setup.rules.total_ticks)
	for wi in setup.waves.size():
		var sim := CampaignSim.new()
		if budget <= 0:
			return false
		var error := sim.start_wave(setup, wi, {"budget_ticks": budget})
		if not error.is_empty():
			check(false, "ladder: stage %d wave %d failed to start: %s" % [stage + 1, wi + 1, error])
			return false
		while sim._status == "running":
			sim.step()
		if sim.wave_outcome() != "clear":
			return false
		budget -= sim.active_ticks()
	return true


## 经济测试模式：资源补满 + 收支记账，而且**不能污染存档**。
##
## 这一条守的不是玩法，是"评测工具本身可信"：
## 如果记账漏了某条线，或者开关跟着存档跑，那用它的读数去调数值就是错的。
func _test_economy_test_mode() -> void:
	var model := Model.new()
	check(not model.ledger.test_mode and model.ledger.log_path().is_empty(), "test mode starts off and writes nothing")
	model.ledger.set_test_mode(model, true)
	check(model.ledger.test_mode, "test mode can be switched on")
	check(int(model.state.gold) == EconomyLedger.TEST_STOCK and int(model.state.wood) == EconomyLedger.TEST_STOCK,
		"test mode stocks gold and wood")
	check(model.material_amount("iron") == EconomyLedger.TEST_MATERIAL_STOCK, "test mode stocks the material lines")
	check(int(model.ledger.economy.in_gold) == 0, "the opening stock is not counted as earned income")
	var before_gold := int(model.state.gold)
	check(model.upgrade("knight"), "test mode still allows levelling")
	check(int(model.state.gold) == before_gold - Data.level_cost({"id": "knight", "level": 1}),
		"test mode still charges for real")
	check(int(model.ledger.economy.out_gold) == Data.level_cost({"id": "knight", "level": 1}),
		"the ledger records what was spent")
	var before_in := int(model.ledger.channel("camp").in_gold)
	model.camp_clock = 0.0
	model.tick(Data.CAMP_PERIOD)
	check(int(model.ledger.channel("camp").in_gold) == before_in + Data.camp_gold(int(model.state.camp)),
		"the ledger records camp income")
	check(int(model.ledger.economy.entries) >= 2, "every event lands as one ledger row")
	var camp := model.ledger.channel("camp")
	check(int(camp.in_gold) == Data.camp_gold(int(model.state.camp)),
		"economy: camp income is booked under its own channel")
	var body: String = model.ledger.summary(model)
	check(body.contains("营地挂机") and body.contains("总支出"),
		"economy: the summary separates camp income from spending")
	check(body.contains("产出不变"),
		"economy: the summary says so when the next camp level does not raise output")
	var path := model.ledger.log_path()
	check(FileAccess.file_exists(path), "the ledger is written to a real file")
	var text := FileAccess.get_file_as_string(path)
	check(text.begins_with("时间,方向,渠道"), "the ledger file carries a header row")
	check(text.count("\n") >= 3, "the ledger file keeps every row")
	var frozen := int(model.ledger.economy.entries)
	model.ledger.set_test_mode(model, false)
	model.upgrade("ranger")
	check(not model.ledger.test_mode and int(model.ledger.economy.entries) == frozen,
		"switching test mode off stops logging")
	var saved: Dictionary = model.export_state()
	check(not saved.has("test_mode") and not saved.has("economy"),
		"the test switch never leaks into the save file")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	var back := Model.new()
	back.state.gold = 27
	back.state.wood = 5
	var gold_before := int(back.state.gold)
	var wood_before := int(back.state.wood)
	var level_before: int = int(back.member_by_id("knight").level)
	back.ledger.set_test_mode(back, true)
	back.tick(Data.CAMP_PERIOD)
	check(back.state.achievements.has("gold_10000"),
		"economy: achievements keep working normally while testing")
	back.upgrade("knight")
	back.ledger.set_test_mode(back, false)
	check(int(back.state.gold) == gold_before and int(back.state.wood) == wood_before,
		"economy: closing the test gives the purse back as it found it (%d/%d)" % [
			int(back.state.gold), int(back.state.wood)])
	check(back.material_amount("iron") == 0,
		"economy: closing the test also empties the stuffed material lines")
	check(int(back.member_by_id("knight").level) == level_before + 1,
		"economy: upgrades bought while testing are kept, not rolled back")
	check(back.state.achievements.has("gold_10000"),
		"economy: milestones unlocked while testing stay unlocked")
	check(back.ledger.summary(back).contains("营地挂机"),
		"economy: the ledger survives the rollback so the run can still be read")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(back.ledger.log_path()))


func _test_economy_pollution() -> void:
	var clean := Model.new()
	check(EconomyLedger.detect_pollution(clean.state).is_empty() and clean.ledger.repair_pollution(clean).is_empty(),
		"economy: a normal save is never mistaken for a polluted one")

	var dirty := Model.new()
	dirty.state.gold = EconomyLedger.TEST_STOCK + 9
	dirty.state.wood = EconomyLedger.TEST_STOCK + 309
	dirty.state.camp = 5
	var materials: Dictionary = dirty.state.materials
	for entry in Data.MATERIALS:
		materials[String(entry.id)] = EconomyLedger.TEST_MATERIAL_STOCK
	dirty.state["materials"] = materials
	dirty.state.achievements = ["gold_10000", "camp_5"]
	var found: Dictionary = EconomyLedger.detect_pollution(dirty.state)
	check(not found.is_empty() and int(found.get("materials", 0)) == Data.MATERIALS.size(),
		"economy: a save stuffed with test stock is recognised as polluted")
	var fixed: Dictionary = dirty.ledger.repair_pollution(dirty)
	check(int(dirty.state.gold) == 9 and int(dirty.state.wood) == 309,
		"economy: repairing subtracts exactly the test stock and keeps the residue (%d/%d)" % [
			int(dirty.state.gold), int(dirty.state.wood)])
	check(dirty.material_amount("iron") == 0 and int(fixed.get("materials", 0)) == Data.MATERIALS.size(),
		"economy: repairing empties the stuffed material lines")
	check(not dirty.state.achievements.has("gold_10000") and int(fixed.get("dropped", 0)) == 1,
		"economy: repairing drops the milestone the stuffed purse unlocked")
	check(dirty.state.achievements.has("camp_5"),
		"economy: repairing keeps milestones the real progress still earns")
	check(EconomyLedger.detect_pollution(dirty.state).is_empty(),
		"economy: a repaired save passes the pollution check afterwards")


class NeutralCalendar extends Data.Calendar:
	func gameplay_at(_seconds: float) -> Dictionary:
		return {"blessing": {}}


func _test_economy_camp_output() -> void:
	var model := Model.new()
	model.calendar = NeutralCalendar.new()
	# Isolate base camp output from the default harvest decree (+10% camp_prod).
	model.state.camp_hub.decree = "martial"
	check(model.state.party.size() == 2, "economy: the calibration case is a two-person party")
	model.ledger.set_test_mode(model, true)
	var ticks := int(3600.0 / Data.CAMP_PERIOD)
	var want_gold := ticks * Data.camp_gold(int(model.state.camp))
	var want_wood := ticks * Data.camp_wood(int(model.state.camp))
	model.camp_clock = 0.0
	for i in range(int(3600.0 / 0.05)):
		model.tick(0.05)
	var camp := model.ledger.channel("camp")
	check(int(camp.in_gold) == want_gold and int(camp.in_wood) == want_wood,
		"economy: one idle hour books exactly %d gold / %d wood on the camp channel (got %d / %d)" % [
			want_gold, want_wood, int(camp.in_gold), int(camp.in_wood)])
	check(int(camp.out_gold) == 0 and int(camp.out_wood) == 0,
		"economy: idling only ever books camp income, never camp spending")
	var hourly := EconomyLedger.camp_hourly(int(model.state.camp))
	check(absf(float(hourly.gold) - float(want_gold)) < 1.0
		and absf(float(hourly.wood) - float(want_wood)) < 1.0,
		"economy: the hourly readout matches what an hour actually pays")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(model.ledger.log_path()))


## 经济自洽性：四条资源线的"吃满时间"必须落在同一个量级。
## 以前出现过两种失衡：强化只吃材料（金币不参与）、材料 1 小时吃满而金币要 35 小时
## （材料线等于不存在）。这里用解析口径（营火参考水位 + 在线速率）守住比例。
##
## 营火 Lv.10 是现在的参考水位（觉醒门槛那一档）：既能招满 5 人、派 4 人上阵，
## 又还没进入营火价格的指数区，拿它统一比较，读数才有意义。
func _test_economy_balance() -> void:
	var ref_camp := 10
	var levels := 0
	# 等级按"练到当前的觉醒门槛"算：曲线收紧后 Lv.10 就是旧 Lv.20 的花费水位。
	for level in range(1, Data.AWAKEN_LEVEL):
		levels += Data.level_cost({"id": "knight", "level": level})
	var recruits := 0
	for i in range(3):
		recruits += Data.recruit_cost(3 + i)
	var camp_gold := 0
	var camp_wood := 0
	var camp_iron := 0
	for camp in range(1, ref_camp):
		camp_gold += Data.camp_upgrade_gold(camp)
		camp_wood += Data.camp_upgrade_wood(camp)
		camp_iron += Data.camp_upgrade_iron(camp)
	var forge_gold := 0
	var forge_wood := 0
	var forge_spec := 0
	var forge_iron := 0
	for gear in Data.MAX_GEAR:
		forge_gold += Data.forge_gold_cost({"id": "knight", "gear": gear}) * 6
		forge_wood += Data.forge_cost({"id": "ranger", "gear": gear})
		forge_spec += Data.forge_amount({"id": "knight", "gear": gear})
		forge_iron += Data.forge_amount({"id": "knight", "gear": gear})
	var needs := {
		"gold": float(levels * 6 + recruits + camp_gold + forge_gold),
		"wood": float(camp_wood + forge_wood),
		"iron": float(camp_iron + forge_iron),
		"spec": float(forge_spec),
	}
	# 营火参考水位的在线速率：跟着营地周期走，不写死秒数。
	var camp_ticks_per_hour := 3600.0 / Data.CAMP_PERIOD
	var rates := {
		"gold": float(Data.camp_gold(ref_camp)) * camp_ticks_per_hour,
		"wood": float(Data.camp_wood(ref_camp)) * camp_ticks_per_hour,
		"iron": float(Data.material_income("iron", ref_camp)) * camp_ticks_per_hour / float(Data.MATERIAL_EVERY_N_CAMP_TICKS),
		"spec": float(Data.material_income("amber", ref_camp)) * camp_ticks_per_hour / float(Data.MATERIAL_EVERY_N_CAMP_TICKS),
	}
	var slowest := 0.0
	var fastest := 1e9
	for key in needs.keys():
		var hours: float = float(needs[key]) / maxf(1.0, float(rates[key]))
		slowest = maxf(slowest, hours)
		fastest = minf(fastest, hours)
		# 带子的上下限跟着**整体节奏**走：营地周期 30→150 秒、关卡掉落 ÷5 是同一次调整，
		# 所有线的"吃满时间"同比 ×5，所以这条带子也从 4~90 挪到 20~450。
		# 它守的是"没有任何一条线离谱到没人能玩完 / 十分钟就吃穿"，不是某个具体小时数。
		check(hours >= 20.0 and hours <= 450.0,
			"economy: %s takes a sane %.0f hours to exhaust" % [key, hours])
	# 任何一条线都不许比其他线快 8 倍以上，否则那条线的资源就没有意义。
	check(slowest / maxf(0.01, fastest) <= 8.0,
		"economy: resource lines stay within 8x of each other (fastest %.0f h, slowest %.0f h)" % [fastest, slowest])
	check(float(needs.gold) > float(needs.wood) + float(needs.iron),
		"economy: gold remains the main axis, materials are the secondary gates")
	# 成就奖励是**补贴**，不是主收入：全部 15 条加起来不能超过总需求的 35%，
	# 否则"挂机/刷关"就没有意义了。改奖励数值时这条会先红。
	var reward_gold := 0
	var reward_wood := 0
	for entry in Data.ACHIEVEMENTS:
		var reward: Dictionary = entry.get("reward", {})
		reward_gold += int(reward.get("gold", 0))
		reward_wood += int(reward.get("wood", 0))
	check(float(reward_gold) <= float(needs.gold) * 0.35,
		"economy: achievement rewards stay a subsidy, not the main income (%d of %d gold)" % [
			reward_gold, int(needs.gold)])
	check(float(reward_wood) <= float(needs.wood) * 0.35,
		"economy: achievement rewards stay a subsidy on wood too (%d of %d)" % [
			reward_wood, int(needs.wood)])


## 两条墙的形状（v3 标定）：
## - 角色升级底数 1.6：仍然是指数墙，但前半段看得见进展（1→10 级累计 790 金币）；
## - 营火扩建底数 1.7：营火是主轴消费，Lv.10 之前还算温和，之后每一级都明显更贵。
func _test_walls() -> void:
	# 0) 底数本身：用户明确要求"等级底数别接近 2、营火底数抬到 1.6~2 之间"。
	var level_ratio := float(Data.level_cost({"id": "knight", "level": 10})) / float(Data.level_cost({"id": "knight", "level": 9}))
	check(level_ratio > 1.45 and level_ratio < 1.75,
		"walls: the level curve compounds at about 1.6x per level (%.2fx)" % level_ratio)
	check(Data.CAMP_UPGRADE_RATE >= 1.6 and Data.CAMP_UPGRADE_RATE <= 2.0,
		"walls: camp compounding sits inside the requested 1.6~2.0 band (%.2fx)" % Data.CAMP_UPGRADE_RATE)
	# 1) 角色练到觉醒门槛（Lv.10）的累计票价：设计目标是 790 金币 × PRICE_SCALE，容差 ±5%。
	var level_target := 790.0 * float(Data.PRICE_SCALE)
	var new_total := 0
	for level in range(1, Data.AWAKEN_LEVEL):
		new_total += Data.level_cost({"id": "knight", "level": level})
	check(absf(float(new_total) / level_target - 1.0) <= 0.05,
		"walls: levelling one member to Lv.10 costs about %d gold (%d)" % [int(level_target), new_total])
	# 2) 仍然是指数墙：第 10 级的单级价必须是第 1 级的几十倍以上。
	check(Data.level_cost({"id": "knight", "level": 10}) > Data.level_cost({"id": "knight", "level": 1}) * 30,
		"walls: the level curve still compounds, it is not a flat slope")
	# 3) 营火 Lv.1→10 的金币总量：设计目标 3,360 × PRICE_SCALE（主轴消费）。
	var camp_target := 3360.0 * float(Data.PRICE_SCALE)
	var camp_total := 0
	for camp in range(1, 10):
		camp_total += Data.camp_upgrade_gold(camp)
	check(absf(float(camp_total) / camp_target - 1.0) <= 0.05,
		"walls: camp Lv.1→10 costs about %d gold (%d)" % [int(camp_target), camp_total])
	check(Data.camp_upgrade_gold(40) > Data.camp_upgrade_gold(20) * 10,
		"walls: camp cost keeps climbing past the soft wall (%d at Lv.40)" % Data.camp_upgrade_gold(40))
	# 4) 三档资源同比收紧：木材跟着金币走（约一半），铁锭恒为金币的 1/30。
	# 取整之后两条线不可能分毫不差（13,500 的一半 6,750 就不合规），
	# 所以这里守的是"木柴不会单独卡人"——偏差在 5% 以内。
	var ratio_ok := true
	var worst := 0.0
	for camp in [1, 5, 12, 20, 33, 45]:
		var gold := Data.camp_upgrade_gold(camp)
		var off := absf(float(Data.camp_upgrade_wood(camp) * 2 - gold) / float(maxi(1, gold)))
		worst = maxf(worst, off)
		ratio_ok = ratio_ok and off <= 0.05
	check(ratio_ok, "walls: wood always tracks gold at about half, so no line gates alone (off by %.1f%%)" % (worst * 100.0))
	# 5) 容量台阶与门槛：开局 2 人 / 4 人 / 4 职业，突破 5 觉醒 10。
	check(Data.party_cap(1) == 2 and Data.roster_cap(1) == 4 and Data.job_cap(1) == 4,
		"walls: a level-1 camp can only field two, hire four and hold four jobs")
	check(Data.BREAK_LEVEL == 5 and Data.AWAKEN_LEVEL == 10,
		"walls: milestones followed the halved level scale")


## 价格整齐化（用户口径）：
## - 最高位 1：最多三位有效数字，第三位必须是 0 或 5；
## - 最高位 2~4：最多两位有效数字；
## - 最高位 ≥5：最多两位有效数字，且末位为偶数。
##
## 这里不只测 `Data.price()` 这个函数，还要把**游戏里真会出现的每一个价**都过一遍 ——
## 取整口径写在成本函数里，将来谁新加一条成本线忘了套 `price()`，这条会先红。
func _test_prices() -> void:
	var bad: Array[String] = []
	for n in range(10, 200000, 337):
		var rounded := Data.price(n)
		if not _price_is_tidy(rounded):
			bad.append("%d -> %d" % [n, rounded])
	check(bad.is_empty(), "prices: every rounded value keeps its significant digits (%s)" % [bad.slice(0, 6)])

	var real: Array[String] = []
	for level in range(1, 51):
		var member := {"id": "knight", "archetype": "knight", "level": level, "gear": 0}
		for pair in [["level", Data.level_cost(member)], ["forge", Data.forge_gold_cost(member)],
			["amount", Data.forge_amount(member)]]:
			if not _price_is_tidy(int(pair[1])):
				real.append("%s@%d=%d" % [pair[0], level, int(pair[1])])
	for camp in range(1, 41):
		for pair in [["camp_gold", Data.camp_upgrade_gold(camp)], ["camp_wood", Data.camp_upgrade_wood(camp)],
			["camp_iron", Data.camp_upgrade_iron(camp)]]:
			if not _price_is_tidy(int(pair[1])):
				real.append("%s@%d=%d" % [pair[0], camp, int(pair[1])])
	for size in range(3, 14):
		if not _price_is_tidy(Data.recruit_cost(size)):
			real.append("recruit@%d=%d" % [size, Data.recruit_cost(size)])
	check(real.is_empty(), "prices: every cost the game actually charges is tidy (%s)" % [real.slice(0, 6)])

	# 木材必须跟着金币走（约一半）。两条线各自取整后不可能分毫不差，
	# 所以容差按比例给 —— 要守的是"木材不会单独卡人"，不是小数点。
	var drift := 0.0
	for camp in range(1, 41):
		var gold := Data.camp_upgrade_gold(camp)
		drift = maxf(drift, absf(float(Data.camp_upgrade_wood(camp) * 2 - gold) / float(maxi(1, gold))))
	check(drift <= 0.05, "prices: wood still tracks the rounded gold at about half (off by %.1f%%)" % (drift * 100.0))


## 一个整数符不符合价格口径。个位数与 1~9 直接通过（"保留几位"对它们没有意义）。
func _price_is_tidy(value: int) -> bool:
	var text := str(absi(value))
	var digits: Array = []
	for i in text.length():
		digits.append(int(text.substr(i, 1)))
	if digits.size() == 1:
		return true
	if digits.size() == 2:
		# 两位数最多两位有效数字，只剩"最高位 ≥5 时末位为偶数"这一条能管。
		return int(digits[0]) < 5 or int(digits[1]) % 2 == 0
	var lead := int(digits[0])
	if lead == 1:
		if int(digits[2]) != 0 and int(digits[2]) != 5:
			return false
		for i in range(3, digits.size()):
			if int(digits[i]) != 0:
				return false
		return true
	for i in range(2, digits.size()):
		if int(digits[i]) != 0:
			return false
	if lead >= 5:
		return int(digits[1]) % 2 == 0
	return true



## 只留最能回归的几条：地图格式合法、单单位数值覆盖、固定位限制、墙与部署带互斥、超时判和。
func _test_battle_sync() -> void:
	var maps_ok := true
	for i in Expedition.stage_list().size():
		if not BattleConfig.validate_map(Expedition.map_of(i)).is_empty():
			maps_ok = false
	check(maps_ok, "sync: every stage ships a legal point-circle map")

	var classes: Dictionary = BattleConfig.classes()
	var twin = Sim.new()
	var twin_errors: Array[String] = twin.start(Expedition.map_of(0).duplicate(true), [
		{"id": "a", "team": "red", "class_id": "warrior", "position": Vector2(0.5, 2.5),
			"definition": {"hp": 100.0}},
		{"id": "b", "team": "red", "class_id": "warrior", "position": Vector2(1.5, 2.5),
			"definition": {"hp": 400.0}},
		{"id": "c", "team": "blue", "class_id": "warrior", "position": Vector2(8.5, 2.5)}],
		classes, {"random_seed": 1})
	check(twin_errors.is_empty(), "sync: same-class units accept per-placement stats")
	var hp_by_id := {}
	for unit in twin.snapshot().units:
		hp_by_id[String(unit.id)] = float(unit.hp)
	check(is_equal_approx(float(hp_by_id.get("a", 0.0)), 100.0)
		and is_equal_approx(float(hp_by_id.get("b", 0.0)), 400.0),
		"sync: a placement definition overrides the class stats per unit")

	# 固定位（F 格）：只允许法师与射手，站上去就不再移动。
	var fixed_map := {"id": "fx", "name": "固定位", "width": 4, "height": 1,
		"deployment": ["1002"], "terrain": ["F..."]}
	var blue_probe := {"id": "b", "team": "blue", "class_id": "warrior", "position": Vector2(3.5, 0.5)}
	var probe = Sim.new()
	check(not probe.start(fixed_map, [
		{"id": "a", "team": "red", "class_id": "warrior", "position": Vector2(0.5, 0.5)},
		blue_probe], classes).is_empty(),
		"sync: a fixed cell rejects melee units")
	check(probe.start(fixed_map, [
		{"id": "a", "team": "red", "class_id": "archer", "position": Vector2(0.5, 0.5)},
		blue_probe], classes).is_empty(),
		"sync: a fixed cell accepts an archer")

	# 墙格不允许同时是可部署格。
	check(not BattleConfig.validate_map({"id": "w", "name": "墙", "width": 3, "height": 1,
		"deployment": ["111"], "terrain": ["#.."]}).is_empty(),
		"sync: a wall cell may not double as a deployment cell")

	# 内核的 timeout 到点判和（result = "draw"）；远征把"没赢"一律按失败处理。
	var timed = Sim.new()
	timed.start(Expedition.map_of(0).duplicate(true), [
		{"id": "a", "team": "red", "class_id": "tank", "position": Vector2(0.5, 2.5)},
		{"id": "b", "team": "blue", "class_id": "tank", "position": Vector2(8.5, 6.5)}],
		classes, {"timeout": 0.5})
	var timed_guard := 0
	while timed.get_status() == "running" and timed_guard < 600:
		timed.step()
		timed_guard += 1
	check(String(timed.get_result()) == "draw", "sync: the core's timeout resolves the match as a draw")


## 界面只能照着快照画东西：快照里没有弹道，屏幕上的远程攻击就"看起来什么也没发生"；
## 没有命中余晖，近战砍上去也看不出打中了。这两样都是"攻击动画没效果"的直接成因，
## 所以在这里钉住契约 —— 内核改了事件名而界面没跟上时，这里会立刻报出来。
func _test_battle_feedback() -> void:
	var state := Data.starting_state()
	# 近战 + 弓箭 + 火球三种攻击形态齐全，才测得到三条反馈路径。
	var crew := ["knight", "ranger", "mage"]
	var battle := Expedition.new()
	check(battle.begin(0, crew, state.roster, 5).is_empty(), "feedback: a mixed party starts a stage")
	var saw_projectile := false
	var saw_melee := false
	var saw_ranged := false
	var saw_targeted := false
	var life_ok := true
	# 出手流水号：每出手一次号就变大，界面靠"号变了"整段播放攻击动作。
	var swing_hits: Dictionary = {}
	var swing_ids: Dictionary = {}
	var swing_ok := true
	var guard := 0
	while battle.active() and guard < 60 * 60:
		battle.tick(1.0 / 60.0)
		guard += 1
		var snap: Dictionary = battle.snapshot()
		if not snap.has("hit_life"):
			life_ok = false
		if not (snap.get("projectiles", []) as Array).is_empty():
			saw_projectile = true
		for hit in snap.get("hits", []):
			if float(hit.get("life", 0.0)) <= 0.0:
				life_ok = false
			var kind := String(hit.get("kind", ""))
			saw_melee = saw_melee or kind == "melee"
			saw_ranged = saw_ranged or kind == "arrow" or kind == "fireball"
			saw_targeted = saw_targeted or not String(hit.get("target_id", "")).is_empty()
		var swings: Dictionary = snap.get("swings", {})
		for id in swings:
			if String(id).is_empty():
				swing_ok = false
				continue
			var serial := int(swings[id])
			if serial <= 0:
				swing_ok = false
			if serial > int(swing_hits.get(id, 0)):
				swing_hits[id] = serial
				swing_ids[id] = int(swing_ids.get(id, 0)) + 1
	check(saw_projectile, "feedback: ranged shots reach the snapshot as projectiles the view can draw")
	check(saw_melee, "feedback: melee hits are reported instead of being dropped")
	check(saw_ranged, "feedback: projectile impacts keep their own kind, so the view can vary the spark")
	check(saw_targeted, "feedback: a hit names who it landed on, so that unit can flash")
	check(life_ok, "feedback: every hit carries a positive lifetime and the view is told how long it lasts")
	check(swing_ok, "feedback: every swing is filed under a real unit id with a positive serial")
	# 关键是"出手能被独立观察到"：近战职业的 windup 是 0、后摇 0.15 秒，
	# 而美术的攻击动作有 0.4~1.6 秒，界面靠 phase 根本抓不到这一刀。
	var repeated := false
	for id in swing_ids:
		if int(swing_ids[id]) >= 2:
			repeated = true
	check(repeated, "feedback: the same unit's swing serial advances, so every attack replays the animation")

	# 最后一击打完，余晖还得继续走完 —— 否则胜利画面上会留着一条永远不散的刀光。
	var tail := Expedition.new()
	tail.begin(0, ["knight", "ranger", "cleric"], state.roster, 7)
	var tail_guard := 0
	while tail.active() and tail_guard < 60 * 60:
		tail.tick(1.0 / 60.0)
		tail_guard += 1
	check(tail.finished(), "feedback: the battle ends before the hit trail expires")
	var trail_frames := ceili(maxf(Expedition.HIT_LIFE, Expedition.SPELL_HIT_LIFE) * 60.0)
	for _i in range(trail_frames + 1):
		tail.tick(1.0 / 60.0)
	check((tail.snapshot().get("hits", []) as Array).is_empty(),
		"feedback: the hit trail finishes after the battle ends, not frozen on the victory screen")


## "有些角色出手时屏幕上什么也没有" —— 这条用假 SpriteFrames 直接驱动播放决策，
## 不依赖真实帧推进，所以能把「近战 windup=0、后摇 0.15 秒而美术动作 0.4~1.6 秒」这个
## 必然丢失动作的场景钉成回归用例。
func _test_battle_animation() -> void:
	# add_frame 收 null 贴图会直接失败（帧数不涨），所以造一张 1x1 的空贴图充数。
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	var frames := SpriteFrames.new()
	for name in [&"idle", &"run", &"walk", &"death"]:
		frames.add_animation(name)
		frames.set_animation_loop(name, name != &"death")
	for name in [&"attack1", &"attack2", &"attack3"]:
		frames.add_animation(name)
		frames.set_animation_loop(name, false)
		# 照抄真实美术的规格：4 帧 @10fps = 0.4 秒。
		frames.set_animation_speed(name, 10.0)
		for _extra in range(4):
			frames.add_frame(name, blank)
	var view = BattleView.new()
	var sprite := AnimatedSprite2D.new()
	view.add_child(sprite)
	sprite.sprite_frames = frames
	view._sprites["p0"] = sprite
	view._tints["p0"] = Color.WHITE

	view._play(sprite, "p0", {"phase": "idle", "hp": 10.0})
	check(String(view._actions["p0"]) == "idle", "animation: a waiting unit shows its idle loop")

	# 关键用例：出手事件到达时 phase 已经走到 cooldown（近战的后摇只有 0.15 秒），
	# 旧写法只认 windup/backswing，这一刀会整个丢掉。
	view._swings = {"p0": 1}
	view._play(sprite, "p0", {"phase": "cooldown", "hp": 10.0})
	check(sprite.animation == &"attack1" and String(view._actions["p0"]) == "attack1",
		"animation: a swing plays even though the phase already moved on to cooldown")

	# 一刀没演完不许切走：下一帧内核可能已经让他走起来或站着。
	view._play(sprite, "p0", {"phase": "moving", "hp": 10.0})
	check(String(view._actions["p0"]) == "attack1",
		"animation: an unfinished swing is not cut off by moving or idling")
	check(is_equal_approx(float(view._attack_hold.get("p0", 0.0)), 0.4),
		"animation: the hold covers the clip's own length (0.4s for a 4-frame attack)")

	# 演完了就该回到该有的状态，不能一直卡在攻击动作上。
	view._attack_hold.erase("p0")
	view._play(sprite, "p0", {"phase": "moving", "hp": 10.0})
	check(String(view._actions["p0"]) == "run", "animation: movement resumes once the swing is over")

	# 第二次出手换下一套，连续攻击不会每刀一个样。
	view._swings = {"p0": 2}
	view._play(sprite, "p0", {"phase": "backswing", "hp": 10.0})
	check(String(view._actions["p0"]) == "attack2",
		"animation: consecutive swings rotate through attack1/2/3")

	# 只有一套攻击动作的角色永远播它自己，不会因为轮换而空转。
	var single := AnimatedSprite2D.new()
	view.add_child(single)
	var single_frames := SpriteFrames.new()
	single_frames.add_animation(&"idle")
	single_frames.add_animation(&"attack")
	single_frames.set_animation_loop(&"attack", false)
	single.sprite_frames = single_frames
	view._sprites["e00"] = single
	view._tints["e00"] = Color.WHITE
	for serial in [1, 2, 3, 4]:
		view._swings["e00"] = serial
		view._play(single, "e00", {"phase": "idle", "hp": 10.0})
	check(String(view._actions["e00"]) == "attack",
		"animation: a single-attack monster keeps swinging its only attack clip")

	# 阵亡切成死亡动作，且只播一次。
	view._play(sprite, "p0", {"phase": "dead", "hp": 0.0})
	check(String(view._actions["p0"]) == "death", "animation: a dying unit switches to its death clip")
	view._finished["p0"] = true
	var before_name := String(sprite.animation)
	view._play(sprite, "p0", {"phase": "dead", "hp": 0.0})
	check(String(sprite.animation) == before_name and view._finished.has("p0"),
		"animation: a finished death clip is not restarted every frame")

	# 没有死亡帧的怪物（虚空法师只有 attack/idle）：淡出，别原样站着装活人。
	var mute := AnimatedSprite2D.new()
	view.add_child(mute)
	var mute_frames := SpriteFrames.new()
	mute_frames.add_animation(&"idle")
	mute_frames.add_animation(&"attack")
	mute.sprite_frames = mute_frames
	view._play(mute, "e01", {"phase": "dead", "hp": 0.0})
	check(float(view._fade.get("e01", 0.0)) > 0.0,
		"animation: a monster without a death clip fades out instead of standing there alive")

	# 换波次时同一个 id 会满血回来：淡出与连击序号要复位，否则它会凭空消失、或者永远只播 attack1。
	view._play(sprite, "p0", {"phase": "idle", "hp": 10.0})
	view._place(sprite, {"id": "p0", "team": "red", "hp": 10.0, "position": Vector2(1.0, 1.0),
		"body_size": Vector2(0.6, 0.6)}, Vector2(60.0, 60.0))
	check(not view._was_dead.has("p0") and not view._fade.has("p0"),
		"animation: a revived unit comes back fully opaque instead of staying faded")
	view.free()


func _test_expedition_payout() -> void:
	# 首通 / 重复刷两条路径各跑一次完整战斗，确认存档记录与到账金额都对得上。
	var model := Model.new()
	var provider = Provider.new(model)
	provider.auto_repeat = false
	provider._seed = 7
	var first_stage := Expedition.stage_id_at(0)
	# 3 人阵容：见 _test_expedition 里的说明（第 1 关按 3 人调）。
	model.state.camp = 8
	model.state.party = ["knight", "ranger", "cleric"]
	provider.request_stage(first_stage)
	check(provider.stage_index == 0, "provider: selecting a stage by id lands on it")
	check(not model.expedition_cleared(first_stage), "provider: a fresh save has not cleared the stage yet")
	var gold_before := int(model.state.gold)
	var metals_before := int(model.state.metals)
	var pushed: Array = []
	provider.battle_changed.connect(func(snap): pushed.append(snap))
	provider.request_start()
	var guard := 0
	while provider.run.active() and guard < 60 * 400:
		provider.tick(1.0 / 60.0)
		guard += 1
	var first_gain := int(model.state.gold) - gold_before
	check(model.expedition_cleared(first_stage), "provider: a win records the stage as cleared")
	check(first_gain == int(Expedition.reward_for(0, true).gold),
		"provider: the first clear pays the full payout")
	check(int(model.state.metals) == metals_before,
		"provider: a challenge stage never pays metal, even on its first clear")
	check(model.followers() == 1 and model.region_progress(0) == 1,
		"provider: a first clear feeds both the follower count and the region bar")
	# 结算面板要的数据必须随快照一起推给界面，界面自己不算奖励。
	var last: Dictionary = pushed[-1] if not pushed.is_empty() else {}
	var settlement: Dictionary = last.get("settlement", {})
	check(not settlement.is_empty() and bool(settlement.get("won", false)),
		"provider: the verdict ships a settlement payload for the UI")
	check(bool(settlement.get("first_clear", false)),
		"provider: the settlement payload marks a first clear")
	check(float(last.get("progress", 0.0)) == 1.0, "provider: a finished run reports a full progress bar")

	# 第二轮：同一关、同一 seed，但存档里已记通关，所以只发重复档奖励。
	gold_before = int(model.state.gold)
	metals_before = int(model.state.metals)
	provider._seed = 7
	provider.request_start()
	guard = 0
	while provider.run.active() and guard < 60 * 400:
		provider.tick(1.0 / 60.0)
		guard += 1
	var repeat_gain := int(model.state.gold) - gold_before
	check(repeat_gain == int(Expedition.reward_for(0, false).gold),
		"provider: a repeat win pays the reduced payout")
	check(repeat_gain > 0 and repeat_gain < first_gain, "provider: repeating is worth less than the first clear")
	check(int(model.state.metals) == metals_before, "provider: repeating never pays metal again")
	check(provider.preparation().stage.contains("已通关"),
		"provider: the preparation line switches to the repeat payout once a stage is cleared")

	# 决斗关的两道门：区域进度满 + 追随者够。理由要指名道姓是"进度"还是"追随者"。
	var duel_id := Expedition.stage_id_at(Expedition.stage_index(0, Data.DUEL_STAGE))
	provider.request_stage(duel_id)
	var prep: Dictionary = provider.preparation()
	check(not bool(prep.valid) and String(prep.reason).contains("进度"),
		"provider: an unfinished progress bar blocks the duel, and says so")
	model.state.progress = {"0": Data.PROGRESS_FULL}
	check(not bool(prep.valid) and String(provider.preparation().reason).contains("追随者"),
		"provider: a full bar without followers still blocks the duel")
	model.state.cleared = ["stage_001", "stage_002", "stage_003"]
	check(bool(provider.preparation().valid),
		"provider: the duel opens once the bar and the followers are both there")
	# 决斗的奖励口径：三倍 + 一枚秘银，且秘银只在首通出现。
	var duel_first: Dictionary = Data.stage_payout(0, Data.DUEL_STAGE, true)
	var duel_repeat: Dictionary = Data.stage_payout(0, Data.DUEL_STAGE, false)
	check(int(duel_first.metals) == Data.DUEL_METALS and int(duel_repeat.metals) == 0,
		"provider: the duel pays its metal bounty once, never on repeats")

	# The settlement and toast must report credited mithril, including the cap.
	for stored in [Data.METAL_CAP - 1, Data.METAL_CAP]:
		var capped_model := Model.new()
		capped_model.state.metals = stored
		var capped_provider := Provider.new(capped_model)
		capped_provider.stage_index = Expedition.stage_index(0, Data.DUEL_STAGE)
		var reports: Array = []
		capped_provider.battle_changed.connect(func(value): reports.append(value))
		capped_provider._settle({"result":"victory", "elapsed":20.0, "wave":2, "waves":3})
		var credited: Dictionary = reports[-1].settlement
		var expected := mini(Data.DUEL_METALS, Data.METAL_CAP - stored)
		check(int(capped_model.state.metals) == stored + expected and int(credited.metals) == expected,
			"provider: settlement mithril matches the actual balance gain at stock %d" % stored)
		check(int(credited.metals_overflow) == Data.DUEL_METALS - expected,
			"provider: settlement discloses the mithril rejected by the cap")
		check((not capped_model.recent_loot.contains("+1 秘银")) if expected == 0 else capped_model.recent_loot.contains("+1 秘银"),
			"provider: resource toast never advertises uncredited mithril")

	var route_model := Model.new()
	route_model.state.unlocked = 1
	route_model.state.region = 0
	for cleared_stage in range(1, Data.DUEL_STAGE + 1):
		route_model.state.cleared.append(Data.stage_id(0, cleared_stage))
	route_model.state.cleared.append(Data.stage_id(1, 1))
	var route_provider := Provider.new(route_model)
	var route_before := route_model.export_state()
	var route: Dictionary = route_provider.map_presentation()
	var default_focus: Array = route.locations.filter(func(entry): return bool(entry.get("route_focus", false)))
	check(default_focus.size() == 1 and str(default_focus[0].id) == Expedition.stage_id_at(Expedition.stage_index(1, 2)) and int(route.region) == 1,
		"route: a new map view centers the next playable destination after an older saved chapter is complete")
	check(str(route.selected_id).is_empty() and not route_provider.run.active() and route_model.export_state() == route_before,
		"route: default camera guidance neither selects a stage nor changes progress or starts combat")
	route_provider.request_stage(Expedition.stage_id_at(0))
	var replay: Dictionary = route_provider.map_presentation()
	check(int(replay.region) == 0 and str(replay.selected_id) == Expedition.stage_id_at(0),
		"route: explicitly selected replay stages keep their original chapter")


func _test_expedition_abort() -> void:
	# 打一半想换关是常态：中止要干净（不给奖励、不写通关记录、能立刻重开）。
	var model := Model.new()
	var provider = Provider.new(model)
	provider.auto_repeat = false
	# 3 人阵容：见 _test_expedition 里的说明（第 1 关按 3 人调）。
	model.state.camp = 8
	model.state.party = ["knight", "ranger", "cleric"]
	provider.request_stage(Expedition.stage_id_at(0))
	var gold := int(model.state.gold)
	provider.request_start()
	for i in range(60 * 3):
		provider.tick(1.0 / 60.0)
	check(provider.run.active(), "abort: the run is still live after a few seconds")
	check(provider.abort_run(), "abort: stopping a live run reports that something was stopped")
	check(not provider.run.active(), "abort: the interrupted run is gone")
	check(int(model.state.gold) == gold and not model.expedition_cleared(Expedition.stage_id_at(0)),
		"abort: an interrupted run pays nothing and does not count as cleared")
	check(not provider.abort_run(), "abort: aborting again has nothing left to stop")
	# 正在打的时候点别的关卡：**不许把这一队拽走**（2026-11-25 用户定的规则）。
	# 退出战斗只有两条正当出口：该队标签里的撤退，或者关掉整个关卡界面。
	# 以前这里是"静默中止上一场再切过去"，手滑点错一个钉子就把这队扔到别的关，
	# 前面打的全白扔 —— 那正是玩家嘴里说的"点一下就被重置"。
	model.state.camp = 8
	model.state.party = ["knight", "ranger", "cleric"]
	provider.request_stage(Expedition.stage_id_at(0))
	provider.request_start()
	for i in range(60 * 2):
		provider.tick(1.0 / 60.0)
	provider.request_stage(Expedition.stage_id_at(1))
	check(provider.run.active() and provider.stage_index == 0,
		"abort: picking another stage mid-run leaves the live run alone")
	check(provider.preparation().reason.contains("撤退"),
		"abort: the player is told to retreat from that team's tab before switching")
	# 撤退才是出口；撤完之后同一个动作就该成功。
	check(provider.abort_run(), "abort: retreating is still the way out of a live run")
	provider.request_stage(Expedition.stage_id_at(1))
	check(not provider.run.active() and provider.stage_index == 1,
		"abort: after retreating, another stage can be picked")


## 首通等待下一关布阵，刷关原地重开，败北等待手动操作。
func _test_expedition_auto_continue() -> void:
	var delay: float = Provider.REPEAT_DELAY
	var model := Model.new()
	var provider = Provider.new(model)
	provider._seed = 7
	# 3 人阵容：见 _test_expedition 里的说明（第 1 关按 3 人调）。
	model.state.camp = 8
	model.state.party = ["knight", "ranger", "cleric"]
	provider.request_stage(Expedition.stage_id_at(0))
	var pushed: Array = []
	provider.battle_changed.connect(func(snap): pushed.append(snap))
	provider.request_start()
	var guard := 0
	while provider.run.active() and guard < 60 * 400:
		provider.tick(1.0 / 60.0)
		guard += 1
	check(provider.auto_repeat, "auto: the idle loop continues on its own without any button")
	var settlement: Dictionary = pushed[-1].get("settlement", {}) if not pushed.is_empty() else {}
	check(settlement.first_clear and settlement.has_next, "first report offers manual next")
	check(provider._repeat_clock == 0.0 and settlement.delay == 0.0 and settlement.countdown == 0,
		"first report has no countdown")
	check(not settlement.auto and not settlement.auto_next, "first report waits for input")
	provider.tick(delay + 1.0)
	check(not provider.run.active() and provider.stage_index == 0 and not provider._deploying,
		"waiting never skips the first report")
	provider.settle_next()
	check(provider.stage_index == 1 and provider._deploying and not provider.run.active()
		and pushed[-1].get("phase") == "deploy" and not model.expedition_party_locked(0),
		"auto: a first clear opens editable deployment on the next stage")
	check(provider._repeat_clock == 0.0 and provider._last_snap.is_empty(),
		"auto: moving on clears the leftover countdown and the old settlement")
	provider.tick(60.0)
	check(provider._deploying and not provider.run.active() and provider.checkpoint().is_empty(),
		"auto: waiting on the next stage never starts combat")
	check(provider.confirm_deployment().ok and provider.run.active(),
		"auto: confirming starts the next stage")
	provider.abort_run()

	# 重复通关（刷关）：倒计时结束后留在这一关重开，不能把玩家往前推。
	var farm_model := Model.new()
	farm_model.state.camp = 8
	farm_model.state.party = ["knight", "ranger", "cleric"]
	farm_model.state.cleared = [Expedition.stage_id_at(0)]
	var farm = Provider.new(farm_model)
	farm.stage_index = 0
	var farm_pushed: Array = []
	farm.battle_changed.connect(func(snap): farm_pushed.append(snap))
	farm._settle({"result": "victory", "elapsed": 12.0, "wave": 2, "waves": 3})
	var farm_settle: Dictionary = farm_pushed[-1].settlement
	check(bool(farm_settle.get("auto", false)) and not bool(farm_settle.get("auto_next", true)),
		"auto: a repeat clear announces a replay instead of the next stage")
	check(is_equal_approx(farm._repeat_clock, delay) and is_equal_approx(float(farm_settle.delay), delay)
		and farm_settle.countdown == int(ceilf(delay)), "repeat clear carries the full countdown")
	farm.tick(2.0)
	check(farm_pushed[-1].settlement.countdown == int(ceilf(delay)) - 2 and not farm.run.active(),
		"repeat countdown decreases without premature restart")
	for i in range(60 * int(delay - 2) + 4):
		farm.tick(1.0 / 60.0)
	check(farm.stage_index == 0 and farm.run.active(),
		"auto: a repeat clear replays the same stage once the countdown ends")
	farm.abort_run()

	# 战败停在战报，直到玩家操作。
	var lose_model := Model.new()
	lose_model.state.camp = 8
	lose_model.state.party = ["knight", "ranger", "cleric"]
	var loser = Provider.new(lose_model)
	loser.stage_index = 0
	var lose_pushed: Array = []
	loser.battle_changed.connect(func(snap): lose_pushed.append(snap))
	loser._settle({"result": "defeat", "elapsed": 30.0, "wave": 1, "waves": 3, "defeat_reason": "timeout"})
	var lose_settle: Dictionary = lose_pushed[-1].settlement
	check(not bool(lose_settle.get("auto", true)) and int(lose_settle.get("countdown", -1)) == 0,
		"auto: a defeat has no automatic countdown")
	for i in range(60 * int(delay) + 4):
		loser.tick(1.0 / 60.0)
	check(loser.stage_index == 0 and not loser.run.active() and lose_pushed.size() == 1,
		"auto: a defeat remains settled beyond the old retry delay")
	loser.settle_retry()
	check(loser.stage_index == 0 and loser.run.active() and loser._last_snap.is_empty(),
		"auto: a manual retry resumes the defeated team")
	loser.abort_run()

	# 已经到最后一关：没有「下一关」可去，倒计时结束后原地重开，不许弹回地图。
	var last_index := Expedition.total_stages() - 1
	var last_model := Model.new()
	last_model.state.camp = 8
	last_model.state.party = ["knight", "ranger", "cleric"]
	var laster = Provider.new(last_model)
	laster.stage_index = last_index
	laster._settle({"result": "victory", "elapsed": 25.0, "wave": 2, "waves": 3})
	check(not bool(laster._last_snap.get("settlement", {}).get("auto_next", true)),
		"auto: clearing the final stage never promises a next stage")
	check(laster._repeat_clock == 0.0, "last stage first clear also waits for input")
	laster.settle_map()
	laster.stage_index = last_index
	laster._settle({"result": "victory", "elapsed": 25.0, "wave": 2, "waves": 3})
	check(laster._repeat_clock > 0.0 and not laster._last_snap.settlement.auto_next,
		"repeating the final stage arms only a replay")

	# 面板上的按钮必须能立刻打断倒计时，否则玩家点了「返回地图」几秒后还是会在后台开一场。
	var cancel_model := Model.new()
	cancel_model.state.camp = 8
	cancel_model.state.party = ["knight", "ranger", "cleric"]
	var cancel = Provider.new(cancel_model)
	cancel.stage_index = 0
	cancel._settle({"result": "victory", "elapsed": 12.0, "wave": 2, "waves": 3})
	check(cancel._repeat_clock == 0.0 and cancel._last_snap.settlement.has_next, "manual next available on first report")
	cancel.settle_next()
	cancel.settle_next()
	cancel.settle_retry()
	cancel.tick(delay + 1.0)
	check(cancel.stage_index == 1 and cancel._deploying and not cancel.run.active() and cancel._repeat_clock == 0.0,
		"auto: manual next goes straight to deployment and ignores stale report actions")
	cancel.cancel_deployment()
	cancel.request_stage(Expedition.stage_id_at(0))
	cancel._settle({"result": "victory", "elapsed": 12.0, "wave": 2, "waves": 3})
	check(cancel._repeat_clock > 0.0, "replay countdown starts before cancellation")
	cancel.settle_map()
	check(cancel._repeat_clock == 0.0 and not cancel.run.active(),
		"auto: leaving to the map cancels the countdown instead of starting a hidden run")
	cancel._settle({"result": "victory", "elapsed": 12.0, "wave": 2, "waves": 3})
	cancel.settle_retry()
	check(cancel._repeat_clock == 0.0 and cancel.run.active(),
		"auto: replaying by hand starts at once and kills the leftover countdown")


## 双队并行：一队、二队各一个 provider 实例，成员不重复、不能打同一关、奖励口径完全一致。
##
## 这组断言盯的是"多队"最容易悄悄坏掉的三处：
##   1) 两队真的各跑各的（不是一个 stage_index 拖着两队走）；
##   2) 同一关只归一队（否则两队同帧结算，首通判给先结算的那队，后那队立刻变"重复档"，
##      玩家看到的就是"我先打的凭什么打折"）；
##   3) 二队不打折 —— 奖励只看关卡与首通，结算里根本没有"哪一队"这个入参。
func _test_expedition_squad_presets() -> void:
	var model := Model.new()
	model.state.camp = 12
	# 先把身份掷一遍，并且要求"槽位号 != 职业"：默认身份是恒等映射（knight 就是骑士），
	# 那种情况下"职业按 id 取"和"职业按映射取"结果一样，断言根本抓不住这个 bug。
	# 只盯二号位：一号位被开局规则钉死在前排（守卫 / 统御），两者同属一组，
	# 拿它做断言时"按 id 取"和"按映射取"永远是同一个字符串。
	var roll_seed := 4242
	var ranger_job := String(Data.hero("ranger").get("job", ""))
	var expected_job := ""
	for attempt in 200:
		model.state.slots = Data.roll_slots(roll_seed)
		expected_job = String(Data.hero(Data.archetype_of_slot(model.state.slots, "ranger")).get("job", ""))
		if expected_job != ranger_job:
			break
		roll_seed += 1
	for member in model.state.roster:
		member["archetype"] = Data.archetype_of_slot(model.state.slots, String(member.id))
	model.state.roster.append({"id": "mage", "archetype": "mage", "level": 1, "gear": 0,
		"broken": false, "awakened": false, "spec": ""})
	model.state.party = ["knight", "ranger"]
	const Presets = preload("res://scripts/models/roster/squad_presets.gd")
	model.state.squad_presets[1] = Presets.capture(["cleric"], {})
	model.state.cleared = [Expedition.stage_id_at(0)]
	var a = Provider.new(model, 0)
	a._seed = 11
	check(a.roster_line().size() == 2 and model.party_of(1).is_empty(),
		"squad: a preset is not a second deployed party")
	# 队伍里存的是**槽位号**，职业要按本局映射取；拿 id 当职业会显示成 "knight 打 knight"。
	var line: Dictionary = a.roster_line()[1]
	check(not expected_job.is_empty() and String(line.get("job", "")) == expected_job
		and expected_job != ranger_job,
		"teams: the battle roster line shows the archetype's job resolved through this run's slot map")
	check(str(a.preparation().team).contains("主队"),
		"teams: the preparation summary names which team it belongs to")

	a.request_stage(Expedition.stage_id_at(0))
	# 战场 HUD 只读快照里这三个字段（team / team_label / roster_line），
	# 所以断言要打在快照上，而不是只打在 preparation 的文案上。
	var a_pushes: Array = []
	a.battle_changed.connect(func(snap): a_pushes.append(snap))
	a.request_start()
	check(a.run.active(), "teams: the first team starts normally")
	var opening: Dictionary = a_pushes[-1] if not a_pushes.is_empty() else {}
	check(String(opening.get("team_label", "")) == "主队"
		and Array(opening.get("roster_line", [])).size() == 2,
		"teams: the battle snapshot carries its team label and the exact roster line")
	check(not Presets.switch_to(model, 1, true).is_empty() and model.state.party == ["knight", "ranger"],
		"squad: a live battle protects the deployed roster")
	a._settle({"result": "victory", "elapsed": 9.0, "wave": 2, "waves": 3})
	check(a._repeat_clock > 0.0, "squad: the active battle owns the settlement countdown")
	a.abort_run()
	check(Presets.switch_to(model, 1, true).is_empty() and a.roster_line().size() == 1 and model.state.party == ["cleric"],
		"squad: switching after battle restores the stored one-person formation")
	check(Presets.switch_to(model, 0, true).is_empty() and model.state.party == ["knight", "ranger"],
		"squad: switching back restores both members in order")

	# 同关同用时，切换预设不改变结算。
	var pay_a := Model.new()
	var pay_b := Model.new()
	for paying in [pay_a, pay_b]:
		paying.state.camp = 12
		paying.state.cleared = [Expedition.stage_id_at(0)]
	pay_a.state.party = ["knight", "ranger"]
	pay_b.state.party = ["knight", "ranger"]
	Presets.switch_to(pay_b, 1, true)
	var pa = Provider.new(pay_a, 0)
	var pb = Provider.new(pay_b, 0)
	pa.stage_index = 0
	pb.stage_index = 0
	var got_a: Array = []
	var got_b: Array = []
	pa.battle_changed.connect(func(snap): got_a.append(snap))
	pb.battle_changed.connect(func(snap): got_b.append(snap))
	pa._settle({"result": "victory", "elapsed": 12.0, "wave": 3, "waves": 3})
	pb._settle({"result": "victory", "elapsed": 12.0, "wave": 3, "waves": 3})
	var paid_a: Dictionary = got_a[-1].get("settlement", {}) if not got_a.is_empty() else {}
	var paid_b: Dictionary = got_b[-1].get("settlement", {}) if not got_b.is_empty() else {}
	check(not paid_a.is_empty() and not paid_b.is_empty()
		and int(paid_a.gold) == int(paid_b.gold) and int(paid_a.wood) == int(paid_b.wood)
		and int(paid_a.metals) == int(paid_b.metals),
		"teams: switching preset slots leaves payouts unchanged")

	# 空队：文案要说"无可用队伍"，不能显示成"出战 0 人"。
	var empty_model := Model.new()
	empty_model.state.party = []
	var idle = Provider.new(empty_model, 0)
	check(str(idle.preparation().team).contains("无可用队伍"),
		"teams: an empty team says there is nobody to send, not 'zero people'")


func _test_expedition_deployment() -> void:
	# 1) 格点规则校验：红区放行、敌区/墙拦截、F 固定位仅放行远程（archer/mage）。
	var fx_map := {"id": "fx_deploy", "name": "高台测试", "width": 6, "height": 3,
		"deployment": ["110022", "110022", "110022"],
		"terrain": ["F..#..", "...#..", "......"]}
	check(bool(Expedition.is_cell_deployable(fx_map, Vector2i(1, 0), "tank").ok),
		"deploy: red open cell accepts melee unit")
	check(not bool(Expedition.is_cell_deployable(fx_map, Vector2i(0, 0), "tank").ok),
		"deploy: fixed F sniper post rejects melee unit")
	check(bool(Expedition.is_cell_deployable(fx_map, Vector2i(0, 0), "archer").ok)
		and bool(Expedition.is_cell_deployable(fx_map, Vector2i(0, 0), "mage").ok),
		"deploy: fixed F sniper post accepts archer and mage")
	check(not bool(Expedition.is_cell_deployable(fx_map, Vector2i(3, 0), "archer").ok)
		and not bool(Expedition.is_cell_deployable(fx_map, Vector2i(4, 0), "archer").ok),
		"deploy: walls and enemy zone cells are rejected")

	# 2) Provider 布阵完整闭环：进布阵不自动开战 → 拖位与互换 → 按地形持久化 → 开战生效 → 调阵重入。
	var model := Model.new()
	model.state.party = ["knight", "ranger"]
	var provider = Provider.new(model, 0)
	var snaps: Array = []
	provider.battle_changed.connect(func(s): snaps.append(s))
	provider.request_stage(Expedition.stage_id_at(0))
	provider.request_deploy()
	var deploy_snap: Dictionary = snaps[-1] if not snaps.is_empty() else {}
	check(provider._deploying and not provider.run.active() and not model.expedition_party_locked(0)
		and String(deploy_snap.get("phase", "")) == "deploy",
		"deploy: request_deploy enters deployment phase without starting combat and keeps bench editable")
	var map_id := String(Expedition.map_of(0).get("id", ""))
	var move_ok := provider.move_deployment("knight", Vector2i(2, 5))
	var move_bad := provider.move_deployment("knight", Vector2i(8, 2))
	check(bool(move_ok.ok) and not bool(move_bad.ok),
		"deploy: valid red-zone drop succeeds and enemy-zone drop is rejected")
	var saved_cells: Dictionary = PartyRosterRules.formation_for_map(model.state, map_id)
	check(saved_cells.get("knight", Vector2i(-1, -1)) == Vector2i(2, 5),
		"deploy: moved hero position persists in GameModel by map_id")
	var ranger_prev: Vector2i = provider._deploy_cells.get("ranger", Vector2i(-1, -1))
	var swap_ok := provider.move_deployment("ranger", Vector2i(2, 5))
	check(bool(swap_ok.ok) and provider._deploy_cells.get("ranger") == Vector2i(2, 5)
		and provider._deploy_cells.get("knight") == ranger_prev,
		"deploy: dropping onto a teammate atomically swaps both positions")
	provider.confirm_deployment()
	check(not provider._deploying and provider.run.active(),
		"deploy: confirm_deployment transitions cleanly into live combat")
	var combat_snap: Dictionary = provider.run.snapshot()
	var ranger_spawn := Vector2.ZERO
	for u in combat_snap.get("units", []):
		if u is Dictionary and String(u.get("id", "")) == "p1":
			ranger_spawn = u.get("position", Vector2.ZERO)
	check(ranger_spawn.is_equal_approx(Vector2(2.5, 5.5)),
		"deploy: live combat spawns units at the player's customized grid center")
	provider.redeploy_current()
	check(provider._deploying and not provider.run.active()
		and provider._deploy_cells.get("ranger") == Vector2i(2, 5),
		"deploy: redeploy_current returns to deployment with saved map formation intact")
	provider.reset_deployment()
	check(PartyRosterRules.formation_for_map(model.state, map_id).is_empty(),
		"deploy: reset_deployment clears saved custom formation for that map")
	# 2b) 关卡内当前队点将木案：仅含当前队伍成员，暂撤保留队籍、可拖回或换位，禁止非本队成员混入
	var recall_one := provider.recall_deployed_hero("knight")
	check(bool(recall_one.ok) and model.party_of(0) == ["knight", "ranger"] and not provider._deploy_cells.has("knight"),
		"deploy: recalling a deployed hero stages them on the bench while preserving current-team membership")
	var recall_last := provider.recall_deployed_hero("ranger")
	check(bool(recall_last.ok) and provider._deploy_cells.is_empty() and not provider.can_start(0, true).ok,
		"deploy: team one may recall the last hero but cannot start with missing members")
	var foreign_res := provider.deploy_bench_hero("cleric", provider._deploy_cells.get("ranger", Vector2i(0, 2)))
	check(not bool(foreign_res.ok) and model.party_of(0) == ["knight", "ranger"],
		"deploy: heroes outside the current team cannot be deployed from the in-stage bench")
	var add_res := provider.deploy_bench_hero("knight", Vector2i(2, 3))
	check(bool(add_res.ok) and provider._deploy_cells.get("knight") == Vector2i(2, 3),
		"deploy: dropping a staged current-team hero onto an open red cell deploys them at that exact cell")
	provider.cancel_deployment()
	check(not provider._deploying and not model.expedition_party_locked(0),
		"deploy: cancel_deployment returns to map cleanly")
	const Presets = preload("res://scripts/models/roster/squad_presets.gd")
	model.state.squad_presets[1] = Presets.capture(["cleric"], {})
	check(Presets.switch_to(model, 1, true).is_empty(), "deploy: switch to another preset")
	provider.request_stage(Expedition.stage_id_at(0))
	provider.request_deploy()
	check(provider._deploying and provider._deploy_cells.has("cleric"),
		"deploy: only the selected preset enters deployment")
	var recall := provider.recall_deployed_hero("cleric")
	check(bool(recall.ok) and model.party_of(0) == ["cleric"] and provider._deploy_cells.is_empty(),
		"deploy: staging the preset member off-board keeps membership")
	var redeploy := provider.deploy_bench_hero("cleric", Vector2i(1, 3))
	check(bool(redeploy.ok) and provider._deploy_cells.get("cleric") == Vector2i(1, 3),
		"deploy: dragging a staged preset member back restores placement")
	provider.cancel_deployment()

	# 3) SaveStore v11 -> v12 迁移与 formations 校验往返。
	var v11 := Data.starting_state()
	v11["version"] = 11
	v11.erase("formations")
	var migrated := SaveStore.validate(v11)
	check(not migrated.is_empty() and migrated.get("formations") is Dictionary and (migrated.formations as Dictionary).is_empty(),
		"deploy: v11 save migrates smoothly to v12 with empty formations")
	var with_form := Data.starting_state()
	with_form["formations"] = {"pass": {"knight": [2, 5], "ranger": [0, 3]}}
	var validated := SaveStore.validate(with_form)
	check(validated.get("formations", {}).get("pass", {}).get("knight", []) == [2, 5],
		"deploy: valid formations survive SaveStore v12 validation")
	var corrupt_form := Data.starting_state()
	corrupt_form["formations"] = {"pass": {"unknown_slot": [0, 0]}}
	check(SaveStore.validate(corrupt_form).is_empty(),
		"deploy: unknown slot id in formations is rejected by SaveStore whitelist")
	corrupt_form = Data.starting_state()
	corrupt_form["formations"] = {"pass": {"knight": [99, 0]}}
	check(SaveStore.validate(corrupt_form).is_empty(),
		"deploy: out-of-bounds cell coordinate in formations is rejected")


func _test_progression_saves() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var model := ClassModel.new()
	var fresh := model.export_state()
	check(fresh.party == ["rogue", "ranger"] and fresh.camp_hub.has("guide_tasks") and fresh.roster.size() == 2 and fresh.roster.all(
		func(member: Dictionary) -> bool: return member.level == 1), "production starts two level-one members")
	check(fresh.gold == 0 and fresh.wood == 0 and fresh.materials.values().all(
		func(count: Variant) -> bool: return count == 0) and fresh.cleared.is_empty() and fresh.unlocked == 0,
		"production starter balances and expedition progress")
	check(model.class_roster_ids().size() == 25 and not model.execute("five_direct", "mage").ok, "catalog and recruitment gate")
	model.five_victory(0, 1, 0, false)
	var first_gold := int(model.state.gold)
	model.five_victory(0, 1, 0, false)
	var workshop := ClassModel.StageDrops.first_clear(1)
	check(first_gold == 300 + workshop.gold and model.state.gold == first_gold and model.state.wins == 2
		and model.state.materials.iron == 30 + workshop.iron and model.state.five_class.drops.stones.break_1 == 1, "first-clear base and workshop rewards settle once")
	var saved := SaveStore.validate(model.export_state())
	check(saved.has("five_class"), "class progression round-trips through the production save schema")
	if saved.has("five_class"):
		model.restore_state(saved)
		check(model.state.five_class.members.rogue.xp == saved.five_class.members.rogue.xp and model.state.gold == first_gold,
			"reloading preserves earned experience and currency")
	var legacy := SaveStore.validate(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/v16.json")))
	model.restore_state(legacy)
	check(model.state.party == legacy.party and model.state.roster == legacy.roster and model.state.gold == legacy.gold
		and not model.state.has("five_class"), "legacy save keeps its party, growth and balance")
	check(not model.execute("five_first", "mage").ok and not model.snapshot().is_empty(), "legacy session remains playable")
	_test_progression_wood()
	_test_class_expedition_damage()
	_test_class_camp_progression()
	_test_talent_payment()
	_test_exchange_queue()
	_test_spoil_gifts()
	_test_handbook_study_actions()
	_test_aptitude_actions()
	_test_equipment_ledger()

func _test_aptitude_actions() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = ClassModel.Rules
	const Ops = ClassModel.Operations
	const Reroll = preload("res://scripts/models/roster/aptitude_reroll.gd")
	const Aptitude = preload("res://scripts/models/roster/hero_aptitude.gd")
	var model := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	model.state.camp_hub.erase("guide_tasks")
	check("five_aptitude" in Ops.ACTIONS, "he01: five_aptitude registered in ACTIONS")
	# 同模板双个体隔离：新招出的 rogue 分身使用独立 UID，且不会回退到模板。
	model.state.gold = 20000
	model.state.five_class.buildings.tavern = 2
	model.state.cleared.append(Data.stage_id(0, 1))
	model.state.cleared.append(Data.stage_id(0, 2))
	var hired := model.execute("five_direct", "rogue")
	check(hired.ok and String(hired.member_id) != "rogue", "he01: distinct rogue UID recruited")
	var twin_id := String(hired.member_id)
	var mage_hire := model.execute("five_direct", "mage")
	var mage_uid := String(mage_hire.member_id)
	check(mage_hire.ok and mage_uid != "mage", "he01: distinct mage UID recruited")
	var f: Dictionary = model.state.five_class
	var base_m := model.member_by_id("rogue")
	var base_d: Dictionary = f.members["rogue"]
	var twin_m := model.member_by_id(twin_id)
	var twin_d: Dictionary = f.members[twin_id]
	# 初始固定资质便于精确校验属性生效时点与锁定保留。
	base_d.quality = 0
	base_d.aptitude = {"hp": 2, "atk": 3, "def": 4}
	base_d.aptitude_pending = {}
	base_d.aptitude_revision = 0
	base_d.promotion_spent = 0
	twin_d.quality = 0
	twin_d.aptitude = {"hp": 5, "atk": 6, "def": 7}
	twin_d.aptitude_pending = {}
	twin_d.aptitude_revision = 0
	twin_d.promotion_spent = 0
	f.aptitude_tickets = 10
	f.promotion_stones = 20
	model.sync_profiles()
	var twin_panel_before: Dictionary = twin_m.five.duplicate(true)
	var base_panel_before: Dictionary = base_m.five.duplicate(true)
	var twin_snapshot_before: Dictionary = twin_d.duplicate(true)
	# 非法参数、越界、前导零、模板回退与非法操作。
	var bad_args: Array[String] = [
		"", "rogue", "rogue@manual", "rogue@manual@0", "rogue@manual@0@0@extra",
		"rogue@unknown@0@0", "rogue@manual@-1@0", "rogue@manual@-0@0", "rogue@manual@+0@0",
		"rogue@manual@00@0", "rogue@manual@01@0", "rogue@manual@ 0@0", "rogue@manual@0 @0",
		"rogue@manual@0.0@0", "rogue@manual@999999999999999999999@0",
		"rogue@manual@0@-1", "rogue@manual@0@+1", "rogue@manual@0@00", "rogue@manual@0@01",
		"rogue@manual@0@7", "rogue@manual@0@ 1", "rogue@manual@0@1 ", "rogue@manual@0@abc",
		"rogue@promotion@0@1", "rogue@keep@0@1", "rogue@accept@0@2",
		"mage@manual@0@0", "invalid@manual@0@0", "u999_rogue@manual@0@0", "@manual@0@0",
	]
	var changed_hits := [0]
	var on_change := func() -> void: changed_hits[0] += 1
	model.changed.connect(on_change)
	var all_bad_ok := true
	for raw_arg: String in bad_args:
		if model.availability("five_aptitude", raw_arg).ok or model.execute("five_aptitude", raw_arg).ok:
			all_bad_ok = false
			push_error("he01: unexpectedly accepted bad arg: " + raw_arg)
			break
	check(all_bad_ok and int(f.aptitude_tickets) == 10 and int(f.promotion_stones) == 20
		and int(base_d.aptitude_revision) == 0 and int(changed_hits[0]) == 0,
		"he01: malformed args, mask 7, non-manual locks, and template fallback rejected cleanly")
	# 出征保护：甲队锁定期间不可洗练/升品/确认，且不扣费不改状态。
	model.set_expedition_party_locked(0, true)
	changed_hits[0] = 0
	var busy_offer := model.availability("five_aptitude", "rogue@manual@0@0")
	var busy_exec := model.execute("five_aptitude", "rogue@manual@0@0")
	check(not busy_offer.ok and busy_offer.code == "five.busy"
		and not busy_exec.ok and busy_exec.code == "five.busy"
		and int(f.aptitude_tickets) == 10 and int(base_d.aptitude_revision) == 0
		and int(changed_hits[0]) == 0,
		"he01: expedition lock blocks five_aptitude without mutating state")
	model.set_expedition_party_locked(0, false)
	# 报价纯净无副作用，且覆盖 0/1/2 锁价格 1/2/4 与顺序。
	changed_hits[0] = 0
	var expected_costs := {0: 1, 1: 2, 2: 2, 3: 4, 4: 2, 5: 4, 6: 4}
	var quotes_ok := true
	for mask: int in expected_costs:
		var q := model.availability("five_aptitude", "rogue@manual@0@" + str(mask))
		if not q.ok or not q.has("aptitude") or int(q.aptitude.tickets) != int(expected_costs[mask]) or int(q.aptitude.stones) != 0:
			quotes_ok = false
			break
	check(quotes_ok and int(f.aptitude_tickets) == 10 and int(base_d.aptitude_revision) == 0
		and base_d.aptitude_pending.is_empty() and int(changed_hits[0]) == 0,
		"he01: availability quotes 0/1/2 locks purely with ticket costs 1/2/4")
	# 余额不足：返回 ok=false、code=five.tickets 且附带价格，不扣费不改序号。
	f.aptitude_tickets = 3
	var short_t := model.execute("five_aptitude", "rogue@manual@0@3")
	check(not short_t.ok and short_t.code == "five.tickets" and short_t.has("aptitude")
		and int(short_t.aptitude.tickets) == 4 and int(f.aptitude_tickets) == 3
		and int(base_d.aptitude_revision) == 0 and base_d.aptitude_pending.is_empty(),
		"he01: insufficient tickets fails with price and preserves state")
	f.aptitude_tickets = 10
	# 执行 2 锁（mask=5 -> hp+def），扣 4 符，通知 1 次，待选不入战斗投影。
	changed_hits[0] = 0
	var roll_res := model.execute("five_aptitude", "rogue@manual@0@5")
	check(roll_res.ok and roll_res.has("aptitude") and int(roll_res.aptitude.tickets) == 4
		and int(roll_res.aptitude.revision) == 1 and int(f.aptitude_tickets) == 6
		and int(base_d.aptitude_revision) == 1 and int(changed_hits[0]) == 1
		and base_d.aptitude_pending.locks == ["hp", "def"]
		and int(base_d.aptitude_pending.candidate.hp) == 2
		and int(base_d.aptitude_pending.candidate.def) == 4,
		"he01: manual reroll mask 5 locks hp and def in order, charges 4 tickets, and notifies once")
	check(not base_m.five.has("aptitude_pending") and not base_m.five.has("aptitude_revision")
		and not base_m.five.has("promotion_spent")
		and base_m.five.aptitude == {"hp": 2, "atk": 3, "def": 4}
		and int(base_m.five.hp) == int(base_panel_before.hp)
		and int(base_m.five.atk) == int(base_panel_before.atk)
		and int(base_m.five.def) == int(base_panel_before.def),
		"he01: pending candidate does not affect combat projection until accepted")
	check(twin_d == twin_snapshot_before and twin_m.five == twin_panel_before, "he01: same-template twin unaffected by rogue reroll")
	# 待选互斥与旧序号重放拒绝。
	var stale_res := model.execute("five_aptitude", "rogue@manual@0@0")
	var dup_res := model.execute("five_aptitude", "rogue@manual@1@0")
	var bad_keep := model.execute("five_aptitude", "rogue@keep@0@0")
	check(not stale_res.ok and stale_res.code == "five.stale"
		and not dup_res.ok and dup_res.code == "five.pending_exists"
		and not bad_keep.ok and bad_keep.code == "five.stale"
		and int(f.aptitude_tickets) == 6 and int(base_d.aptitude_revision) == 1,
		"he01: stale revision replay and overlapping reroll rejected without charging")
	# 跨读档：已付费待选保留，不可重复扣款，可继续选择。
	var saved_pending: Dictionary = base_d.aptitude_pending.duplicate(true)
	var reloaded := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not reloaded.is_empty(), "he01: save with paid pending validates cleanly")
	if not reloaded.is_empty():
		var fresh_model := ClassModel.new()
		fresh_model.restore_state(reloaded)
		var rf: Dictionary = fresh_model.state.five_class
		var rd: Dictionary = rf.members["rogue"]
		check(int(rf.aptitude_tickets) == 6 and int(rd.aptitude_revision) == 1
			and rd.aptitude_pending == saved_pending,
			"he01: reload preserves tickets, revision, and paid pending")
		check(not fresh_model.execute("five_aptitude", "rogue@manual@1@0").ok
			and int(rf.aptitude_tickets) == 6,
			"he01: reload cannot double-charge while pending exists")
		var kept := fresh_model.execute("five_aptitude", "rogue@keep@1@0")
		check(kept.ok and rd.aptitude_pending.is_empty() and int(rd.aptitude_revision) == 1
			and rd.aptitude == {"hp": 2, "atk": 3, "def": 4} and int(rf.aptitude_tickets) == 6,
			"he01: keep after reload clears pending without refunding or changing revision")
	# 当前模型手动采用新候选（验证属性生效时点）。
	base_d.aptitude_pending.candidate = {"hp": 2, "atk": 8, "def": 4}
	changed_hits[0] = 0
	var acc := model.execute("five_aptitude", "rogue@accept@1@0")
	check(acc.ok and base_d.aptitude_pending.is_empty() and int(base_d.aptitude_revision) == 1
		and base_d.aptitude == {"hp": 2, "atk": 8, "def": 4}
		and int(base_m.five.atk) > int(base_panel_before.atk) and int(changed_hits[0]) == 1,
		"he01: accept applies candidate to combat projection immediately and notifies once")
	# 升品逐档 1/2/4/8 石，零符亦可升品；保留旧资质不降品质不退款。
	f.aptitude_tickets = 0
	f.promotion_stones = 0
	var short_s := model.execute("five_aptitude", "rogue@promotion@1@0")
	check(not short_s.ok and short_s.code == "five.stones" and short_s.has("aptitude")
		and int(short_s.aptitude.stones) == 1 and int(base_d.quality) == 0
		and int(base_d.promotion_spent) == 0,
		"he01: insufficient stones fails with price and preserves quality")
	f.promotion_stones = 15
	var spent_total := 0
	var rev := 1
	var stone_costs: Array[int] = [1, 2, 4, 8]
	for q_step in stone_costs.size():
		var price_s := stone_costs[q_step]
		var prev_apt: Dictionary = base_d.aptitude.duplicate(true)
		var p_res := model.execute("five_aptitude", "rogue@promotion@%d@0" % rev)
		rev += 1
		spent_total += price_s
		check(p_res.ok and int(p_res.aptitude.stones) == price_s and int(p_res.aptitude.tickets) == 0
			and int(base_d.quality) == q_step + 1 and int(base_m.five.quality) == q_step + 1
			and int(base_m.five.aptitude_cap) == Aptitude.cap(q_step + 1)
			and int(base_d.promotion_spent) == spent_total
			and base_d.aptitude == prev_apt
			and String(base_d.aptitude_pending.kind) == "promotion"
			and base_d.aptitude_pending.locks.is_empty(),
			"he01: promotion step %d costs %d stones, 0 tickets, raises quality immediately" % [q_step + 1, price_s])
		var k_res := model.execute("five_aptitude", "rogue@keep@%d@0" % rev)
		check(k_res.ok and int(base_d.quality) == q_step + 1 and int(base_d.promotion_spent) == spent_total
			and base_d.aptitude == prev_apt and base_d.aptitude_pending.is_empty(),
			"he01: keep after promotion keeps new quality and spent stones")
	check(int(f.promotion_stones) == 0 and int(base_d.promotion_spent) == 15 and int(base_d.quality) == 4,
		"he01: total promotion stones 1+2+4+8 recorded in promotion_spent")
	var max_q := model.execute("five_aptitude", "rogue@promotion@%d@0" % rev)
	check(not max_q.ok and max_q.code == "five.max_quality",
		"he01: gold quality rejects further promotion")
	# 突破与手札升级不改候选、品质、序号和投入账本。
	f.aptitude_tickets = 5
	var pend_res := model.execute("five_aptitude", "rogue@manual@%d@0" % rev)
	rev += 1
	check(pend_res.ok and not base_d.aptitude_pending.is_empty(), "he01: pending created before study/break")
	var before_pend: Dictionary = base_d.aptitude_pending.duplicate(true)
	var before_apt: Dictionary = base_d.aptitude.duplicate(true)
	f.handbooks = Rules.total_xp(25)
	model.state.camp = 5
	f.buildings.fire = 5
	model.state.gold = 50000
	model.state.metals = 2
	model.state.five_class.drops.stones.break_1 = 1
	check(model.execute("five_study", "rogue@0").ok and model.execute("five_break", "rogue").ok,
		"he01: study and breakthrough succeed with pending aptitude")
	check(base_d.aptitude_pending == before_pend and base_d.aptitude == before_apt
		and int(base_d.quality) == 4 and int(base_d.aptitude_revision) == rev
		and int(base_d.promotion_spent) == 15,
		"he01: study and breakthrough never mutate aptitude, quality, pending, or spent")
	# 旧档兼容：revision=0 且已有 pending 仍可保留或采用。
	twin_d.quality = 1
	twin_d.aptitude = {"hp": 4, "atk": 4, "def": 4}
	twin_d.aptitude_pending = {"kind": "manual", "candidate": {"hp": 7, "atk": 4, "def": 4}, "locks": ["atk", "def"]}
	twin_d.aptitude_revision = 0
	var legacy_acc := model.execute("five_aptitude", twin_id + "@accept@0@0")
	check(legacy_acc.ok and twin_d.aptitude_pending.is_empty()
		and twin_d.aptitude == {"hp": 7, "atk": 4, "def": 4} and int(twin_d.aptitude_revision) == 0,
		"he01: legacy pending at revision 0 can still be accepted")
	model.changed.disconnect(on_change)
	# 旧版无 five_class 存档拒绝 five_aptitude。
	var legacy_save := SaveStore.validate(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/v16.json")))
	var legacy_model := ClassModel.new()
	legacy_model.restore_state(legacy_save)
	check(not legacy_model.availability("five_aptitude", "rogue@manual@0@0").ok
		and not legacy_model.execute("five_aptitude", "rogue@manual@0@0").ok,
		"he01: legacy save without five_class rejects five_aptitude")
	# 确认 Reroll 常量与文档契约一致。
	check(Reroll.TICKET_COSTS == [1, 2, 4] and Reroll.STONE_COSTS == [1, 2, 4, 8],
		"he01: reroll cost tables match spec")

func _test_handbook_study_actions() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = ClassModel.Rules
	const Ops = ClassModel.Operations
	var model := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	model.state.camp_hub.erase("guide_tasks")
	check("five_study" in Ops.ACTIONS, "he02: five_study registered in ACTIONS")
	for retired_action: String in ["five_train", "five_untrain"]:
		check(retired_action not in Ops.ACTIONS, "he02: retired action removed from ACTIONS: " + retired_action)
	# 同模板不同 UID，不要求上阵；拒绝模板回退与无效 UID。
	model.state.gold = 20000
	model.state.five_class.buildings.tavern = 2
	var hired := model.execute("five_direct", "rogue")
	check(hired.ok and String(hired.member_id) != "rogue", "he02: distinct rogue UID recruited")
	var twin_id := String(hired.member_id)
	check(twin_id not in model.state.party and twin_id not in model.state.party_b, "he02: twin starts off-party")
	# 清空旧池后准备手札；报价无副作用，执行只通知一次且不扣金币。
	var f: Dictionary = model.state.five_class
	var twin_m := model.member_by_id(twin_id)
	var twin_d: Dictionary = f.members[twin_id]
	var base_m := model.member_by_id("rogue")
	var base_d: Dictionary = f.members["rogue"]
	var need_lv2 := int(Rules.book.xp[0])
	var gold_before := int(model.state.gold)
	Rules.credit_handbooks(f, need_lv2 - 1)
	var short_offer := model.availability("five_study", twin_id + "@2")
	var short_exec := model.execute("five_study", twin_id + "@2")
	check(not short_offer.ok and not short_exec.ok and int(twin_m.level) == 1 and int(f.handbooks) == need_lv2 - 1 and int(twin_d.handbooks_spent) == 0,
		"he02: insufficient balance for one level rejects without mutation")
	# 刚好够升 1 级，报价无副作用且不扣金币。
	Rules.credit_handbooks(f, 1)
	var changed_hits := [0]
	var on_change := func() -> void: changed_hits[0] += 1
	model.changed.connect(on_change)
	var q_ok := model.availability("five_study", twin_id + "@2")
	check(q_ok.ok and q_ok.has("study") and int(q_ok.study.target) == 2 and int(q_ok.study.cost) == need_lv2
		and int(q_ok.cost) == 0 and int(f.handbooks) == need_lv2 and int(twin_m.level) == 1 and int(changed_hits[0]) == 0,
		"he02: study quote is pure and returns study sub-dictionary")
	var r_ok := model.execute("five_study", twin_id + "@2")
	check(r_ok.ok and r_ok.has("study") and int(r_ok.study.target) == 2 and int(r_ok.study.cost) == need_lv2
		and int(twin_m.level) == 2 and int(base_m.level) == 1 and int(f.handbooks) == 0
		and int(twin_d.handbooks_spent) == need_lv2 and int(base_d.handbooks_spent) == 0
		and int(model.state.gold) == gold_before and int(changed_hits[0]) == 1,
		"he02: study upgrades only target UID off-party, spends no gold, and notifies once")
	model.changed.disconnect(on_change)
	# 重复目标拒绝。
	var repeat_res := model.execute("five_study", twin_id + "@2")
	check(not repeat_res.ok and int(twin_m.level) == 2 and int(twin_d.handbooks_spent) == need_lv2,
		"he02: repeated target level rejected without mutation")
	# 无效格式、冒名与模板回退。
	model.state.cleared.append(Data.stage_id(0, 1))
	model.state.cleared.append(Data.stage_id(0, 2))
	var mage_hire := model.execute("five_direct", "mage")
	if mage_hire.ok:
		var mage_uid := String(mage_hire.member_id)
		check(not model.execute("five_study", "mage@2").ok and int(model.member_by_id(mage_uid).level) == 1,
			"he02: template id never falls back to owned individual UID")
	var bad_args: Array[String] = [
		"rogue", "rogue@", "rogue@-1", "rogue@-0", "rogue@+2", "rogue@ 2", "rogue@2 ",
		"rogue@2.0", "rogue@abc", "rogue@02", "rogue@00", "rogue@2@1", "rogue@101",
		"rogue@999999", "invalid@2", "u999_rogue@2", "@2", "",
	]
	Rules.credit_handbooks(f, 5000)
	var before_bad_pool := int(f.handbooks)
	var all_bad_rejected := true
	for raw_arg: String in bad_args:
		if model.availability("five_study", raw_arg).ok or model.execute("five_study", raw_arg).ok:
			all_bad_rejected = false
			break
	check(all_bad_rejected and int(f.handbooks) == before_bad_pool and int(base_m.level) == 1,
		"he02: invalid study formats, spoofed UIDs, and out-of-range targets rejected")
	# 部分可达与过期报价后余额变化。
	var cost_2_to_4 := int(Rules.book.xp[1]) + int(Rules.book.xp[2])
	var cost_2_to_5 := cost_2_to_4 + int(Rules.book.xp[3])
	f.handbooks = cost_2_to_5
	var stale_offer := model.availability("five_study", twin_id + "@10")
	check(stale_offer.ok and int(stale_offer.study.requested) == 10 and int(stale_offer.study.target) == 5,
		"he02: partial reach quote targets highest affordable level under requested goal")
	# 模拟报价后余额减少，执行必须按实时余额重算。
	f.handbooks = cost_2_to_4
	var requoted := model.execute("five_study", twin_id + "@10")
	check(requoted.ok and int(requoted.study.requested) == 10 and int(requoted.study.target) == 4
		and int(requoted.study.cost) == cost_2_to_4 and int(twin_m.level) == 4 and int(f.handbooks) == 0,
		"he02: stale quote recomputes against live balance on execute")
	var drained_exec := model.execute("five_study", twin_id + "@10")
	check(not drained_exec.ok and int(twin_m.level) == 4,
		"he02: stale quote after pool drained fails cleanly")
	# 双上限：营火上限与个人突破上限，target=0 不自动突破。
	f.handbooks = Rules.total_xp(100)
	model.state.camp = 1
	f.buildings.fire = 1
	var fire_cap := Rules.level_cap(1, 0)
	check(not model.availability("five_study", "rogue@" + str(fire_cap + 1)).ok,
		"he02: study rejects target above fire cap")
	var max_fire := model.execute("five_study", "rogue@0")
	check(max_fire.ok and int(base_m.level) == fire_cap and int(base_d.breaks) == 0,
		"he02: target 0 stops at fire cap without auto-breakthrough")
	model.state.camp = 5
	f.buildings.fire = 5
	var personal_cap := Rules.level_cap(5, 0)
	check(not model.availability("five_study", "rogue@" + str(personal_cap + 1)).ok,
		"he02: study rejects target above personal breakthrough cap")
	if int(base_m.level) < personal_cap:
		var max_personal := model.execute("five_study", "rogue@0")
		check(max_personal.ok and int(base_m.level) == personal_cap and int(base_d.breaks) == 0,
			"he02: target 0 stops at personal breakthrough cap without auto-breakthrough")
	# 突破预览：副本模拟释放储存经验，不改状态，且与真实执行一致。
	base_d.xp = Rules.total_xp(30) - Rules.total_xp(20)
	model.state.gold = 50000
	model.state.metals = 2
	model.state.five_class.drops.stones.break_1 = 1
	var bp_level := int(base_m.level)
	var bp_xp := int(base_d.xp)
	var bp_breaks := int(base_d.breaks)
	var bp_gold := int(model.state.gold)
	var bp_metals := int(model.state.metals)
	var bp_offer := model.availability("five_break", "rogue")
	check(bp_offer.ok and bp_offer.has("after_level") and int(bp_offer.after_level) == 30
		and int(base_m.level) == bp_level and int(base_d.xp) == bp_xp and int(base_d.breaks) == bp_breaks
		and int(model.state.gold) == bp_gold and int(model.state.metals) == bp_metals,
		"he02: five_break preview simulates released XP as after_level without side effects")
	var bp_exec := model.execute("five_break", "rogue")
	check(bp_exec.ok and int(base_m.level) == int(bp_offer.after_level) and int(base_d.breaks) == bp_breaks + 1,
		"he02: five_break execution matches previewed after_level")
	# 存档重载保留手札池与成员 handbooks_spent 账本。
	var saved_pool := int(f.handbooks)
	var saved_spent := int(base_d.handbooks_spent)
	var reloaded := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not reloaded.is_empty(), "he02: save round-trip validates handbook ledger")
	if not reloaded.is_empty():
		var fresh_model := ClassModel.new()
		fresh_model.restore_state(reloaded)
		check(int(fresh_model.state.five_class.handbooks) == saved_pool
			and int(fresh_model.state.five_class.members.rogue.handbooks_spent) == saved_spent,
			"he02: reload preserves handbooks pool and member handbooks_spent")
	# 退役动作：five_train / five_untrain 拒绝且不改状态，训练建筑仍可升级。
	model.state.wood = 5000
	model.state.five_class.training = {"rogue": 0}
	var tr_before: Dictionary = model.state.five_class.training.duplicate(true)
	for pair: Array in [["five_train", twin_id + "@0"], ["five_untrain", "rogue"]]:
		var act := String(pair[0])
		var arg := String(pair[1])
		check(not model.availability(act, arg).ok and not model.execute(act, arg).ok
			and not Ops.offer(model, act, arg).ok and not Ops.perform(model, act, arg).ok
			and not Ops.resolve(model, act, arg, true).ok,
			"he02: retired training action rejected everywhere: " + act)
	check(model.state.five_class.training == tr_before, "he02: retired training actions leave state unchanged")
	check(model.availability("five_build", "training").ok and model.execute("five_build", "training").ok
		and int(model.state.five_class.buildings.training) == 1,
		"he02: training building remains upgradable after retiring training actions")

func _test_spoil_gifts() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Shop = preload("res://scripts/models/workshop/bag_shop.gd")
	const Neighbors = preload("res://scripts/models/neighbors/camp_npcs.gd")
	var m := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	m.state.camp_hub.erase("guide_tasks")
	var id := "spoil_mire_gill"
	var who := "blacksmith_genzo"
	var key := id + "@" + who
	Shop.add_item(m.state, id, 1)
	check(not m.execute("bag_use", key).ok, "spoil QA: reserve last copy")
	Shop.add_item(m.state, id, 2)
	m.execute("bag_toggle_lock", id)
	check(not m.execute("bag_use", key).ok, "spoil QA: locked stack")
	m.execute("bag_toggle_lock", id)
	var menu := Neighbors.owned_bag_gifts(m.snapshot(), who)
	check(menu.any(func(g): return g.id == id), "spoil QA: gift menu")
	var sent := m.execute("bag_use", key)
	check(sent.ok and Shop.item_qty(m.state, id) == 2 and Neighbors.entry_row(m.state,who).bond == 12, "spoil QA: favorite pays double")
	check(not m.execute("bag_use", key).ok and Shop.item_qty(m.state,id) == 2, "spoil QA: once per day")
	check(not Neighbors.owned_bag_gifts(m.snapshot(), who).any(func(g): return g.id == id), "spoil QA: exhausted gift hidden")
	Shop.add_item(m.state, "trace_mire_mudprint", 3)
	check(not m.execute("bag_use", "trace_mire_mudprint@" + who).ok, "spoil QA: switching item cannot bypass limit")
	check(m.execute("bag_use", "trace_mire_mudprint@innkeeper_osuzu").ok and Neighbors.entry_row(m.state,"innkeeper_osuzu").bond == 2, "spoil QA: separate recipients and standard gain")
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(m.export_state())))
	check(not saved.is_empty(), "spoil QA: valid save")
	if saved.is_empty(): return
	m.restore_state(saved)
	check(not m.execute("bag_use",key).ok, "spoil QA: daily limit persists")
	m.state.game_seconds += 1200
	check(m.execute("bag_use",key).ok and Neighbors.production_perks(m.state).artisan == 1, "spoil QA: daily renewal and passive")
	m.state.camp = 10
	for npc in Neighbors.NPCS: m.state.npc_bonds.entries[npc.id] = {"bond":300,"met":true}
	check(Neighbors.production_perks(m.state) == {"resident":15,"artisan":15,"elder":15,"pet":10}, "spoil QA: group caps")
	var rates := m.class_hourly_income()
	m.tick(3600)
	check(m.state.gold == floori(rates.gold / 20.0) * 20 and m.state.wood == floori(rates.wood / 4.0) * 4 and m.state.materials.dust == floori(rates.dust) and is_equal_approx(m.state.metal_clock,4140.0), "spoil QA: four actual production bonuses")

func _test_exchange_queue() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var m := ClassModel.new()
	m.state.materials.iron = 24
	m.state.materials.hide = 20
	m.execute("five_exchange", "iron@dust")
	m.tick(1)
	check(not m.execute("five_exchange", "hide@dust").ok and not m.execute("five_exchange", "iron@hide").ok, "append: camp rejects mixed queue")
	check(m.execute("five_exchange", "iron@dust").ok and m.state.five_class.exchange_progress > 0, "append: camp preserves progress")
	check(m.execute("five_cancel_exchange","").ok and m.state.materials.iron == 24 and m.state.five_class.exchange_progress == 0, "append: camp interruption")
	for i in 2: m.execute("five_exchange", "iron@dust")
	check(m.state.materials.iron == 0 and m.state.materials.dust == 0 and not m.execute("five_exchange", "iron@dust").ok, "queue: pay before delivery")
	m.execute("five_gather", "hide")
	m.tick(5)
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(m.export_state())))
	check(not saved.is_empty(), "queue: valid save")
	if saved.is_empty(): return
	m.restore_state(saved)
	m.tick(6)
	check(m.state.materials.dust == 1, "queue: first delivery after reload")
	m.state.camp = 10
	m.apply_offline(int(m.state.last_seen) + 2)
	check(m.state.materials.dust == 2 and m.state.five_class.exchange_queue.is_empty(), "queue: faster offline delivery")


func _test_talent_payment() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var model := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	model.state.camp_hub.erase("guide_tasks")
	var member := model.member_by_id("rogue")
	var dev: Dictionary = model.state.five_class.members.rogue
	model.state.metals = 0
	model.five_victory(0, Data.DUEL_STAGE, 0, false)
	model.five_victory(0, Data.DUEL_STAGE, 0, false)
	check(model.class_snapshot().metals == 2, "talent: duel first clear gives two, repeat gives none")
	model.state.metals = Data.METAL_CAP - 1
	var capped := model.five_victory(1, Data.DUEL_STAGE, 0, false)
	check(model.state.metals == 5 and capped.metals == 1 and capped.metals_overflow == 1, "talent: first clear respects the five-metal cap")
	model.state.metals = 1
	var tiers: Array = ClassModel.Rules.book.talent_levels
	member.level = int(tiers[0]) - 1
	check(not model.execute("five_path","rogue@0@1").ok and model.state.metals == 1, "talent: level lock")
	member.level = int(tiers[0])
	check(not model.availability("five_path","rogue@0@1").ok, "talent: legacy purchase unavailable")
	check(not model.execute("five_path","rogue@0@1").ok and model.state.metals == 1, "talent: no legacy payment")
	check(not model.execute("five_path","rogue@0@2").ok and dev.paths[0] == 0, "talent: no legacy switch")
	member.level = int(tiers[1])
	check(not model.execute("five_path","rogue@1@2").ok and dev.paths[1] == 0, "talent: second legacy tier retired")
	model.state.metal_clock = Data.METAL_PERIOD - 2
	model.tick(1.0)
	var report := model.apply_offline(int(model.state.last_seen) + 1)
	check(report.metals == 1 and not model.execute("five_path","rogue@1@2").ok and model.state.metals == 2, "talent: offline production without legacy payment")
	model.tick(Data.METAL_PERIOD * 24.0)
	check(model.state.metals == Data.METAL_CAP, "talent: production respects storage limit")


func _test_class_camp_progression() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var model := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	model.state.camp_hub.erase("guide_tasks")
	model.state.gold = 500000
	model.state.wood = 386000
	for resource in ["iron","hide","dust"]: model.state.materials[resource] = 4000
	var member := model.member_by_id("rogue")
	var development: Dictionary = model.state.five_class.members.rogue
	var buildings: Dictionary = model.state.five_class.buildings
	var prices := [360, 920, 1480, 2040, 2600, 3160, 3720, 4280, 4840, 5400, 5960, 6520, 7080, 7640, 8200, 8760, 9320, 9880, 10440, 11000, 11560, 12120, 12680, 13240, 13800, 14360, 14920, 15480, 16040]
	check(prices.size() == 29, "camp curve covers 30 levels")
	var squad := ClassModel.new()
	for stage in range(31):
		if stage > 0: squad.state.cleared.append(Expedition.stage_id_at(stage - 1))
		var expected := 2 + int(stage >= 3) + int(stage >= 8) + int(stage >= 15) + int(stage >= 30)
		check(squad.party_cap() == expected, "deployment capacity after stage %d" % stage)
	check(ClassModel.Rules.book.buildings.fire.size() == 31 and ClassModel.Rules.building_max("fire") == 30, "camp cap restored to 30")
	for facility: String in ["tavern","forge","training"]:
		check(ClassModel.Rules.building_max(facility) == 10, "workshop cap is 10")
		var row: Array = ClassModel.Rules.book.buildings[facility]
		var previous_step := 0
		for level in range(1, row.size()):
			var step: int = int(row[level]) - int(row[level - 1]) if level > 1 else int(row[level])
			check(step >= previous_step, "%s upgrade increments never decrease" % facility)
			previous_step = step
	var fire_row: Array = ClassModel.Rules.book.buildings.fire
	var fire_step := 0
	for level in range(1, fire_row.size()):
		var step: int = int(fire_row[level]) - int(fire_row[level - 1]) if level > 1 else int(fire_row[level])
		check(step >= fire_step, "fire upgrade increments never decrease")
		fire_step = step
	check(model.availability("five_build","training").code == "five.fire", "training requires fire III")
	check(model.availability("five_build","forge").code == "five.fire", "blue forge requires fire IV")
	model.grant_team_xp(0, ClassModel.Rules.total_xp(100))
	check(member.level == 20 and development.xp > 0, "bank experience at first cap")
	var craft := model.execute("five_craft", "rogue@weapon@0")
	var weapon := "rogue@weapon@" + String(craft.uid)
	check(model.execute("five_wear", weapon).ok, "equip white weapon")
	check(not model.execute("five_upgrade", weapon).ok, "forge I cannot upgrade")
	for i in prices.size():
		var required_stage := int(ClassModel.Rules.book.camp_progression.clear_stage[int(buildings.fire)])
		if required_stage > 0:
			var stage_id := Data.stage_id(floori(float(required_stage - 1) / Data.STAGES_PER_REGION), (required_stage - 1) % Data.STAGES_PER_REGION + 1)
			if stage_id not in model.state.cleared: model.state.cleared.append(stage_id)
		check(model.availability("five_build","fire").wood == prices[i], "fire upgrade price")
		var prior_cap := model.party_cap()
		check(model.execute("five_build","fire").ok and model.party_cap() == prior_cap, "campfire does not unlock party slots")
		for facility: String in ["training","tavern","forge"]:
			while model.availability("five_build",facility).ok:
				check(model.execute("five_build",facility).ok, "facility upgrade")
		if i == 2:
			check(buildings.forge == 2 and not model.execute("five_upgrade",weapon).ok, "five_upgrade retired at forge II")
			for j in 2: check(model.execute("five_enhance",weapon).ok, "white weapon enhancement without level gate")
			check(not model.execute("five_upgrade",weapon).ok and model.availability("five_upgrade",weapon).code == "five.retired", "five_upgrade remains retired")
		if i == 4:
			check(buildings.forge == 3 and model.availability("five_enhance",weapon).ok, "enhance has no hero level gate")
			development.copies = 2
			model.sync_profiles()
			var old_profile: Dictionary = member.five.duplicate(true)
			var before_buy := int(model.state.gold)
			var quoted := model.availability("five_direct","rogue")
			var hired := model.execute("five_direct","rogue")
			check(hired.ok and hired.member_id != member.id and before_buy - model.state.gold == quoted.cost, "repeat hire below level 25 spends the quoted amount")
			check(member.five == old_profile and development.copies == 2, "legacy copies no longer upgrade the owner")
			model.state.metals = 0
			model.state.five_class.drops.stones.break_1 = 0
			var dust_before := int(model.state.materials.dust)
			var gold_before := int(model.state.gold)
			check(not model.execute("five_break","rogue").ok and model.state.gold == gold_before and model.state.materials.dust == dust_before, "breakthrough: insufficient breakthrough stone preserves balances")
			model.state.metals = 4
			for next_level: int in [40,60,80,100]:
				var metal_before := int(model.state.metals)
				var tier_key := "break_%d" % (int(next_level / 20) - 1)
				model.state.five_class.drops.stones[tier_key] = 1
				var price_before := int(model.state.gold)
				var offer := model.availability("five_break","rogue")
				check(offer.ok and offer.get("stone") == tier_key and model.state.five_class.drops.stones[tier_key] == 1 and not offer.materials.has("dust") and model.state.metals == metal_before, "breakthrough: quote requires one tier stone and gold")
				check(model.execute("five_break","rogue").ok and member.level == next_level and model.state.metals == metal_before and model.state.five_class.drops.stones[tier_key] == 0 and model.state.gold == price_before - int(offer.cost) and model.state.materials.dust == dust_before, "breakthrough: pay one tier stone and release earned XP")
				if next_level == 40:
					development.copies = 8
					var prior := development.duplicate(true)
					var expected := model.class_candidate_profile("rogue")
					var extra := model.execute("five_direct","rogue")
					check(extra.ok and model.member_by_id(extra.member_id).level == expected.level and expected.weapon == -1, "repeat below 65 gets fresh gear and catch-up level")
					check(development == prior and model.member_by_id(extra.member_id).five.weapon == -1, "hire leaves equipment and old copies intact")
			var max_gold := int(model.state.gold)
			var max_metals := int(model.state.metals)
			var max_offer := model.availability("five_break","rogue")
			check(not max_offer.ok and max_offer.code == "five.max" and not model.execute("five_break","rogue").ok and model.state.gold == max_gold and model.state.metals == max_metals, "breakthrough: maxed member rejects without charge")
			var last := model.execute("five_direct","rogue")
			check(last.ok and member.five.copies == 8 and model.state.five_class.members[last.member_id].copies == 1, "further recruits remain separate")
			# Retired paid skill actions must be rejected everywhere without mutating resources or legacy ledgers.
			for retired_action: String in ["five_tech", "five_ult", "five_refund"]:
				check(retired_action not in ClassModel.Operations.ACTIONS, "retired action removed from ACTIONS: " + retired_action)
			development.tech = 3
			development.ult = 2
			development.spent = {"tech": 4500, "ult": 1500}
			development.spent_dust = {"tech": 18, "ult": 0}
			var retired_gold := int(model.state.gold)
			var retired_wood := int(model.state.wood)
			var retired_metals := int(model.state.metals)
			var retired_dust := int(model.state.materials.dust)
			var retired_dev := development.duplicate(true)
			for pair: Array in [["five_tech", "rogue"], ["five_ult", "rogue"], ["five_refund", "rogue@tech"], ["five_refund", "rogue@ult"]]:
				var act := String(pair[0])
				var arg := String(pair[1])
				check(not model.availability(act, arg).ok, "retired action availability rejected: " + act)
				check(not model.execute(act, arg).ok, "retired action execute rejected: " + act)
				check(not ClassModel.Operations.offer(model, act, arg).ok, "retired action direct offer rejected: " + act)
				check(not ClassModel.Operations.perform(model, act, arg).ok, "retired action direct perform rejected: " + act)
				check(not ClassModel.Operations.resolve(model, act, arg, true).ok, "retired action direct resolve rejected: " + act)
			check(model.state.gold == retired_gold and model.state.wood == retired_wood and model.state.metals == retired_metals and model.state.materials.dust == retired_dust, "retired actions preserve all resources")
			check(development == retired_dev, "retired actions preserve skill ranks, spent, and spent_dust")
			# Breakthrough: same price across qualities, independent by UID, insufficient gold, repeat click, preserves aptitude/pending.
			var twin_model := ClassModel.new()
			twin_model.state.camp_hub.erase("guide_tasks")
			twin_model.state.gold = 50000
			twin_model.state.metals = ClassModel.Rules.Data.METAL_CAP
			twin_model.state.five_class.drops.stones.break_1 = 2
			twin_model.state.five_class.drops.stones.break_2 = 1
			twin_model.state.five_class.buildings.tavern = 2
			var twin_hire := twin_model.execute("five_direct", "rogue")
			check(twin_hire.ok and String(twin_hire.member_id) != "rogue", "breakthrough twin: distinct UID hired")
			var twin_id := String(twin_hire.member_id)
			var m_white := twin_model.member_by_id("rogue")
			var d_white: Dictionary = twin_model.state.five_class.members["rogue"]
			var m_gold := twin_model.member_by_id(twin_id)
			var d_gold: Dictionary = twin_model.state.five_class.members[twin_id]
			d_white.quality = 0
			d_white.aptitude = {"hp": 1, "atk": 2, "def": 1}
			d_white.aptitude_pending = {"kind": "manual", "locks": ["atk"], "candidate": {"hp": 2, "atk": 2, "def": 1}}
			d_gold.quality = 4
			d_gold.aptitude = {"hp": 10, "atk": 9, "def": 8}
			d_gold.aptitude_pending = {"kind": "manual", "locks": ["atk"], "candidate": {"hp": 11, "atk": 9, "def": 8}}
			ClassModel.Rules.add_xp(m_white, d_white, ClassModel.Rules.total_xp(100), int(twin_model.state.camp))
			ClassModel.Rules.add_xp(m_gold, d_gold, ClassModel.Rules.total_xp(100), int(twin_model.state.camp))
			twin_model.sync_profiles()
			var white_quote := twin_model.availability("five_break", "rogue")
			var gold_quote := twin_model.availability("five_break", twin_id)
			check(white_quote.ok and gold_quote.ok and white_quote.cost == gold_quote.cost and white_quote.stone == gold_quote.stone and white_quote.materials == gold_quote.materials, "breakthrough: white and gold quality share identical cost")
			var saved_gold_member := m_gold.duplicate(true)
			var saved_gold_dev := d_gold.duplicate(true)
			var white_apt: Dictionary = d_white.aptitude.duplicate(true)
			var white_pend: Dictionary = d_white.aptitude_pending.duplicate(true)
			var gold_apt: Dictionary = d_gold.aptitude.duplicate(true)
			var gold_pend: Dictionary = d_gold.aptitude_pending.duplicate(true)
			check(twin_model.execute("five_break", "rogue").ok and int(m_white.level) == 40 and int(d_white.breaks) == 1 and int(d_white.xp) > 0, "breakthrough: stops at next cap with backlog retained")
			check(m_gold == saved_gold_member and d_gold == saved_gold_dev, "breakthrough: same template twin unaffected")
			check(int(d_white.quality) == 0 and d_white.aptitude == white_apt and d_white.aptitude_pending == white_pend, "breakthrough: preserves quality, aptitude, and pending")
			var next_offer := twin_model.availability("five_break", "rogue")
			check(next_offer.ok and int(next_offer.cost) == int(ClassModel.Rules.book.breakthrough.gold[1]) and next_offer.stone == "break_2", "breakthrough: repeat click requotes next tier")
			check(twin_model.execute("five_break", "rogue").ok and int(m_white.level) == 60 and int(d_white.breaks) == 2, "breakthrough: repeat click releases backlog to next cap")
			check(twin_model.execute("five_break", twin_id).ok and int(m_gold.level) == 40 and int(d_gold.quality) == 4 and d_gold.aptitude == gold_apt and d_gold.aptitude_pending == gold_pend, "breakthrough: gold quality breakthrough preserves aptitude and pending")
			check(not SaveStore.validate(JSON.parse_string(JSON.stringify(twin_model.export_state()))).is_empty(), "review94: valid pending on white and gold survives breakthrough and reload")
			twin_model.state.gold = 0
			var no_gold_metals := int(twin_model.state.metals)
			var no_gold_breaks := int(d_white.breaks)
			var no_gold_level := int(m_white.level)
			check(not twin_model.availability("five_break", "rogue").ok and not twin_model.execute("five_break", "rogue").ok and int(twin_model.state.metals) == no_gold_metals and int(d_white.breaks) == no_gold_breaks and int(m_white.level) == no_gold_level, "breakthrough: insufficient gold preserves state")
			for j in 2: check(model.execute("five_enhance",weapon).ok, "white weapon enhancement continues past +2")
			check(not model.execute("five_upgrade",weapon).ok, "five_upgrade always retired")
			var purple_uid := str(int(model.state.five_class.serial) + 1)
			model.state.five_class.serial = int(purple_uid)
			model.state.five_class.inventory[purple_uid] = {"slot":"weapon","style":0,"q":3,"job":"rogue","enhance":5}
			model.state.five_class.members.rogue.items.weapon = purple_uid
			model.sync_profiles()
			var purple_weapon := "rogue@weapon@" + purple_uid
			check(model.availability("five_enhance",purple_weapon).ok, "no forge V gate for enhance")
			check(not model.execute("five_style",purple_weapon+"@gold").ok, "purple style gate requires forge IV")
			weapon = purple_weapon
		if i == 5:
			var before := int(model.state.gold)
			check(model.execute("five_style",weapon+"@gold").ok and before-model.state.gold == 1600, "one paid swap")
			var purple_key := weapon.get_slice("@", 2)
			check(member.five.weapon == 1 and int(model.state.five_class.inventory[purple_key].enhance) == 5, "swap keeps reinforcement")
			var item := "regional_wind_pressed_fern"
			var bag := preload("res://scripts/models/workshop/bag_shop.gd")
			bag.add_item(model.state,item,8)
			model.state.inventory.locked_items.append(item)
			check(not model.execute("five_style",weapon+"@"+item).ok, "locked materials protected")
			model.state.inventory.locked_items.erase(item)
			var quote := model.class_snapshot()
			check(quote.payments.weapon[0].qty == 8 and model.execute("five_style",weapon+"@"+item).ok, "regional style payment")
			check(bag.item_qty(model.state,item) == 0 and int(model.state.five_class.inventory[purple_key].enhance) == 5 and member.five.weapon == 0, "only consume the selected payment")
	check(model.state.wood == 0 and ClassModel.Rules.all_built(model.state.five_class), "30 fire levels and three level-10 workshops cost 386000 wood")
	var eq_rules := preload("res://scripts/models/roster/equipment_rules.gd")
	var enh_offer := model.availability("five_enhance", weapon)
	var enh_expected := eq_rules.enhance_cost("weapon", 3, 5)
	check(enh_offer.ok and enh_offer.cost == enh_expected.gold and enh_offer.materials.iron == enh_expected.material, "forge X gives no discount on equipment enhance")
	check(model.execute("five_enhance",weapon).ok and model.camp_at_maximum() and not model.execute("five_build","fire").ok, "fire XXX and forge X")
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(saved.get("camp",0) == 30 and saved.roster[0].level == 100 and int(saved.five_class.inventory[weapon.get_slice("@", 2)].get("enhance", 0)) == 6, "maximum development round trip")
	for i in 4:
		check(model.execute("five_refresh", "").cost == 0, "max tavern grants four free rolls")
	check(model.availability("five_refresh", "").cost == 100, "fifth roll costs gold")
	check(model.class_hourly_income().wood == 816, "max camp timber rate")
	var offered := model.execute("five_craft", "rogue@armor@1")
	check(offered.ok and model.state.five_class.inventory[offered.uid].q == 0, "craft style never inherits matching inventory ID quality")
	var expected_armor_refund := eq_rules.refund("armor", 0, 0)
	var spare := "rogue@armor@" + String(offered.uid)
	var gold_before_salvage := int(model.state.gold)
	var hide_before_salvage := int(model.state.materials.hide)
	var salvage_offer := model.availability("five_salvage", spare)
	var salvaged := model.execute("five_salvage", spare)
	check(salvage_offer.ok and salvage_offer.refund == expected_armor_refund
		and salvaged.ok and salvaged.refund == expected_armor_refund
		and int(model.state.gold) == gold_before_salvage + int(expected_armor_refund.gold)
		and int(model.state.materials.hide) == hide_before_salvage + int(expected_armor_refund.material),
		"salvage refunds EquipmentRules four-key quote")
	model.state.metals = 3
	check(not model.execute("five_path","rogue@0@2").ok and not model.execute("five_path","rogue@1@2").ok and model.state.metals == 3, "talent: old routes cannot charge")
	model.state.five_class.members.rogue.paths = [2, 2]
	model.state.metals = 1
	var paid_model := ClassModel.new()
	var paid := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	if not paid.is_empty(): paid_model.restore_state(paid)
	check(paid_model.state.five_class.members.rogue.paths == [2,2] and paid_model.state.metals == 1, "talent: save retains both choices and balance")
	var previous := ClassModel.new().export_state()
	previous.camp_hub.erase("guide_tasks")
	previous.roster[0].level = 30
	previous.five_class.members.rogue = ClassModel.Rules.development(30)
	previous.five_class.members.rogue.breaks = 2
	previous.five_class.buildings.forge = 3
	for old_member: Dictionary in previous.five_class.members.values(): old_member.enhance = {"weapon":0,"armor":0,"trinket":0}
	previous.five_class.members.rogue.enhance.weapon = 6
	previous.camp = 3
	previous.five_class.version = 6
	previous.five_class.buildings.fire = 3
	previous.five_class.repeat_wood_day = 20000
	previous.five_class.repeat_wood_wins = 8
	var restored := SaveStore.validate(previous)
	check(int(restored.get("camp", 0)) == 5 and int(restored.get("wood", -1)) == int(previous.wood),
		"camp migration: old three maps to five without reissuing first-clear wood")
	if not restored.is_empty():
		model.restore_state(restored)
		check(model.party_cap() == 2 and int(model.state.five_class.buildings.forge) == 3
			and int(model.member_by_id("rogue").level) == 30 and not model.state.five_class.members.rogue.has("enhance")
			and int(model.state.gold) == int(previous.gold) + 21300
			and int(model.state.materials.iron) == int(previous.materials.get("iron", 0)) + 2016
			and int(model.state.five_class.repeat_wood_wins) == 8,
			"camp migration: refund empty weapon slot once and preserve buildings, level and daily rewards")


func _test_equipment_ledger() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = ClassModel.Rules
	const EquipmentRules = preload("res://scripts/models/roster/equipment_rules.gd")
	const Stock = preload("res://scripts/models/camp/camp_resources.gd")
	const Bag = preload("res://scripts/models/workshop/bag_shop.gd")
	var model := ClassModel.new()
	# Preserve pre-guide action availability for this isolated subsystem.
	model.state.camp_hub.erase("guide_tasks")
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	# Explicit v14 equipment fixture (He01 owns schema creation/normalization).
	f.equipment = {"wallet": {"purple": 0, "gold_mat": 0, "stone": 7}, "legacy_paid": {"old_uid": 42}}
	var changed_hits := [0]
	var on_change := func() -> void: changed_hits[0] += 1
	model.changed.connect(on_change)

	# 1. Empty bag and malformed / trailing / legacy 2-part requests.
	var snap_empty := JSON.stringify(model.export_state())
	changed_hits[0] = 0
	for bad_pair: Array in [
		["five_salvage", "rogue@weapon@999"],
		["five_enhance", "rogue@weapon"],
		["five_enhance", "rogue@weapon@"],
		["five_enhance", "rogue@weapon@999"],
		["five_enhance", "rogue@weapon@999@extra"],
		["five_craft", "rogue@weapon@0@3"],
		["five_craft", "rogue@weapon@0@"],
		["five_gift", "rogue@trinket@0@5abc"],
		["five_upgrade", "rogue@weapon@1"],
		["five_upgrade", "rogue@weapon@1@extra"],
	]:
		check(not model.availability(String(bad_pair[0]), String(bad_pair[1])).ok
			and not model.execute(String(bad_pair[0]), String(bad_pair[1])).ok,
			"he02: malformed/retired rejected purely: " + String(bad_pair[0]) + ":" + String(bad_pair[1]))
	check(JSON.stringify(model.export_state()) == snap_empty and int(changed_hits[0]) == 0,
		"he02: malformed/retired checks leave state untouched with zero signals")

	# Prepare balances at Lv 1 / forge I (no level, forge, or discount gates for enhance).
	s.gold = 500000
	s.materials = {"iron": 50000, "hide": 50000, "dust": 50000}
	s.camp = 1
	f.buildings.fire = 1
	f.buildings.tavern = 2
	f.buildings.forge = 1
	var hire := model.execute("five_direct", "rogue")
	check(hire.ok and String(hire.member_id) != "rogue", "he02: twin rogue recruited")
	var twin_id := String(hire.member_id)
	var rogue_d: Dictionary = f.members.rogue

	# 2. All 5 qualities x 3 slots x 11 ranks (0..10): step ledger, max cap, no arbitrage, snapshot isolation.
	for q in range(5):
		for slot: String in EquipmentRules.SLOTS:
			var raw: String = EquipmentRules.RAW[slot]
			var item_uid := str(int(f.serial) + 1)
			f.serial = int(item_uid)
			f.inventory[item_uid] = {"slot": slot, "style": 0, "q": q, "job": "rogue" if slot == "weapon" else "", "enhance": 0}
			var req := "rogue@" + slot + "@" + item_uid
			check(model.execute("five_wear", req).ok, "he02: wear fixture q=%d slot=%s" % [q, slot])
			var cum_gold := 0
			var cum_mat := 0
			for e in range(EquipmentRules.MAX_RANK):
				var expected_step := EquipmentRules.enhance_cost(slot, q, e)
				var g0 := int(s.gold)
				var m0 := Stock.material_amount(s, raw)
				var state_before := JSON.stringify(model.export_state())
				changed_hits[0] = 0
				var offer := model.availability("five_enhance", req)
				check(offer.ok and int(offer.cost) == int(expected_step.gold)
					and int(offer.materials.get(raw, 0)) == int(expected_step.material)
					and JSON.stringify(model.export_state()) == state_before and int(changed_hits[0]) == 0,
					"he02: pure enhance quote q=%d slot=%s e=%d" % [q, slot, e])
				var enh := model.execute("five_enhance", req)
				var item: Dictionary = f.inventory[item_uid]
				check(enh.ok and int(item.enhance) == e + 1
					and g0 - int(s.gold) == int(expected_step.gold)
					and m0 - Stock.material_amount(s, raw) == int(expected_step.material)
					and not item.has("paid_gold") and not item.has("paid_material")
					and not rogue_d.has("enhance"),
					"he02: enhance exact deduction without paid_* q=%d slot=%s e=%d" % [q, slot, e])
				cum_gold += int(expected_step.gold)
				cum_mat += int(expected_step.material)
				var snap := model.class_snapshot()
				var expected_refund := EquipmentRules.refund(slot, q, e + 1)
				check(snap.gear_refunds.get(item_uid, {}) == expected_refund,
					"he02: snapshot gear_refunds matches E.refund q=%d slot=%s e=%d" % [q, slot, e + 1])
				var base := EquipmentRules.refund(slot, q, 0)
				check(int(expected_refund.gold) <= int(EquipmentRules.BASE_GOLD[q]) + cum_gold
					and int(expected_refund.material) <= int(EquipmentRules.BASE_UNITS[q]) * int(EquipmentRules.FACTOR[slot]) + cum_mat
					and int(expected_refund.purple) <= (10 if q == 3 else 0)
					and int(expected_refund.gold_mat) <= (1 if q == 4 else 0)
					and int(base.gold) >= 0,
					"he02: no salvage arbitrage q=%d slot=%s e=%d" % [q, slot, e + 1])
			var expected_cum := EquipmentRules.cumulative(slot, q, EquipmentRules.MAX_RANK)
			check(cum_gold == int(expected_cum.gold) and cum_mat == int(expected_cum.material),
				"he02: cumulative step sum matches E.cumulative q=%d slot=%s" % [q, slot])
			# Max level +10 rejected purely.
			var max_before := JSON.stringify(model.export_state())
			changed_hits[0] = 0
			var max_offer := model.availability("five_enhance", req)
			var max_exec := model.execute("five_enhance", req)
			check(not max_offer.ok and max_offer.code == "five.max"
				and not max_exec.ok and max_exec.code == "five.max"
				and JSON.stringify(model.export_state()) == max_before and int(changed_hits[0]) == 0,
				"he02: +10 enhance rejected purely q=%d slot=%s" % [q, slot])
			if q == 2 and slot == "weapon":
				check(cum_gold == 6000 and cum_mat == 600, "he02: blue weapon +10 cumulative 6000g/600 iron")
				check(EquipmentRules.refund("weapon", 2, 10) == {"gold": 5490, "material": 557, "purple": 0, "gold_mat": 0},
					"he02: blue weapon +10 refund matches 5490g/557 iron")
			if q == 3 and slot == "weapon":
				check(int(EquipmentRules.refund("weapon", 3, 10).purple) == 9, "he02: purple salvage returns 9 purple mats")
			if q == 4 and slot == "weapon":
				check(int(EquipmentRules.refund("weapon", 4, 10).gold_mat) == 1, "he02: gold salvage returns 1 gold mat")
			check(model.execute("five_remove", "rogue@" + slot).ok, "he02: remove fixture")
			f.inventory.erase(item_uid)

	# 3. Crafted weapon + snapshot immutability + forge X ignores discount + style swap rules.
	s.gold = 200000
	s.materials = {"iron": 10000, "hide": 10000, "dust": 10000}
	var g0 := int(s.gold)
	var i0 := int(s.materials.iron)
	var state_before_offer := JSON.stringify(model.export_state())
	changed_hits[0] = 0
	var craft_offer := model.availability("five_craft", "rogue@weapon@0")
	var white_craft_cost := EquipmentRules.craft_cost("weapon", 0)
	check(craft_offer.ok and int(craft_offer.cost) == int(white_craft_cost.gold)
		and int(craft_offer.materials.iron) == int(white_craft_cost.material)
		and JSON.stringify(model.export_state()) == state_before_offer and int(changed_hits[0]) == 0,
		"he02: craft preview is pure read and uses E.craft_cost")
	var crafted := model.execute("five_craft", "rogue@weapon@0")
	check(crafted.ok and g0 - int(s.gold) == int(white_craft_cost.gold)
		and i0 - int(s.materials.iron) == int(white_craft_cost.material),
		"he02: craft deducts exact E.craft_cost")
	var uid := String(crafted.uid)
	var req := "rogue@weapon@" + uid
	var item: Dictionary = f.inventory[uid]
	check(int(item.q) == 0 and int(item.enhance) == 0 and not item.has("paid_gold") and not item.has("paid_material"),
		"he02: crafted item has no paid_* fields")
	var snap_copy := model.class_snapshot()
	snap_copy.five_class.equipment.wallet.purple = 999
	snap_copy.five_class.equipment.legacy_paid.old_uid = 999
	snap_copy.gear_refunds[uid].gold = 999999
	check(int(f.equipment.wallet.purple) == 0 and int(f.equipment.legacy_paid.old_uid) == 42
		and int(model.class_snapshot().gear_refunds[uid].gold) == int(EquipmentRules.refund("weapon", 0, 0).gold),
		"he02: class_snapshot deep-copies equipment, wallet, legacy_paid, and gear_refunds")

	# Unequipped enhance rejected; wear does not mutate; twin impersonation rejected.
	check(not model.execute("five_enhance", req).ok and int(item.enhance) == 0,
		"he02: unequipped enhance rejected")
	check(model.execute("five_wear", req).ok, "he02: wear crafted weapon")
	check(not model.execute("five_enhance", twin_id + "@weapon@" + uid).ok
		and not model.execute("five_upgrade", twin_id + "@weapon@" + uid).ok
		and not model.execute("five_salvage", twin_id + "@weapon@" + uid).ok,
		"he02: same-template twin cannot enhance, upgrade, or salvage another member's gear")

	# Retired five_upgrade rejected purely even on high forge.
	f.buildings.forge = 10
	state_before_offer = JSON.stringify(model.export_state())
	changed_hits[0] = 0
	check(not model.availability("five_upgrade", req).ok and model.availability("five_upgrade", req).code == "five.retired"
		and not model.execute("five_upgrade", req).ok
		and JSON.stringify(model.export_state()) == state_before_offer and int(changed_hits[0]) == 0,
		"he02: five_upgrade always rejected without side effects")

	# Style swap: white/green/gold rejected; blue allowed at forge I; purple requires forge IV; swap does not alter refund.
	f.buildings.forge = 1
	check(not model.execute("five_style", req + "@gold").ok, "he02: white gear cannot style swap")
	item.q = 1
	check(not model.execute("five_style", req + "@gold").ok, "he02: green gear cannot style swap")
	item.q = 2
	check(model.execute("five_style", req + "@gold").ok, "he02: blue gear can style swap at forge I")
	item.q = 3
	check(not model.execute("five_style", req + "@gold").ok, "he02: purple gear requires forge IV to style swap")
	f.buildings.forge = 4
	var refund_before_swap: Dictionary = model.class_snapshot().gear_refunds[uid].duplicate()
	var reg_item := "regional_wind_pressed_fern"
	Bag.add_item(s, reg_item, 8)
	check(model.execute("five_style", req + "@" + reg_item).ok
		and model.class_snapshot().gear_refunds[uid] == refund_before_swap,
		"he02: purple style swap at forge IV does not affect refund")
	item.q = 4
	check(not model.execute("five_style", req + "@gold").ok, "he02: gold gear cannot style swap")
	item.q = 3
	item.enhance = 10

	# Equipped, locked, malformed, expedition lock protections.
	check(not model.execute("five_salvage", req).ok and f.inventory.has(uid), "he02: equipped gear cannot be salvaged")
	check(model.execute("five_remove", "rogue@weapon").ok, "he02: remove purple +10 weapon")
	state_before_offer = JSON.stringify(model.export_state())
	for bad in [req + "@extra", req + "@", "rogue@weapon", "rogue@weapon@"]:
		check(not model.availability("five_salvage", bad).ok
			and not model.execute("five_salvage", bad).ok
			and JSON.stringify(model.export_state()) == state_before_offer,
			"he02: malformed salvage rejected: " + bad)
	check(model.execute("five_lock", req).ok and not model.execute("five_salvage", req).ok and f.inventory.has(uid),
		"he02: locked gear cannot be salvaged")
	check(model.execute("five_lock", req).ok, "he02: unlock gear")
	model.set_expedition_party_locked(0, true)
	check(not model.execute("five_salvage", req).ok and f.inventory.has(uid), "he02: expedition lock blocks salvage")
	model.set_expedition_party_locked(0, false)

	# 4. Four-resource overflow protection (gold, material, purple, gold_mat) rejects atomically.
	var purple_ref := EquipmentRules.refund("weapon", 3, 10)
	var saved_gold := int(s.gold)
	var saved_iron := int(s.materials.iron)
	var saved_purple := int(f.equipment.wallet.purple)
	var saved_gold_mat := int(f.equipment.wallet.gold_mat)
	s.gold = Stock.MAX_SAVED_BALANCE - int(purple_ref.gold) + 1
	changed_hits[0] = 0
	check(not model.availability("five_salvage", req).ok and model.availability("five_salvage", req).code == "five.refund_overflow"
		and not model.execute("five_salvage", req).ok and f.inventory.has(uid) and int(changed_hits[0]) == 0,
		"he02: gold overflow rejects salvage atomically")
	s.gold = saved_gold
	s.materials.iron = Stock.MAX_SAVED_BALANCE - int(purple_ref.material) + 1
	check(not model.availability("five_salvage", req).ok and model.availability("five_salvage", req).code == "five.refund_overflow"
		and not model.execute("five_salvage", req).ok and f.inventory.has(uid),
		"he02: material overflow rejects salvage atomically")
	s.materials.iron = saved_iron
	f.equipment.wallet.purple = Stock.MAX_SAVED_BALANCE - int(purple_ref.purple) + 1
	check(not model.availability("five_salvage", req).ok and model.availability("five_salvage", req).code == "five.refund_overflow"
		and not model.execute("five_salvage", req).ok and f.inventory.has(uid),
		"he02: purple wallet overflow rejects salvage atomically")
	f.equipment.wallet.purple = saved_purple

	# Gold mat overflow check on a gold item fixture.
	var gold_uid := str(int(f.serial) + 1)
	f.serial = int(gold_uid)
	f.inventory[gold_uid] = {"slot": "weapon", "style": 0, "q": 4, "job": "rogue", "enhance": 0}
	var gold_req := "rogue@weapon@" + gold_uid
	var gold_ref := EquipmentRules.refund("weapon", 4, 0)
	f.equipment.wallet.gold_mat = Stock.MAX_SAVED_BALANCE - int(gold_ref.gold_mat) + 1
	check(not model.availability("five_salvage", gold_req).ok and model.availability("five_salvage", gold_req).code == "five.refund_overflow"
		and not model.execute("five_salvage", gold_req).ok and f.inventory.has(gold_uid),
		"he02: gold_mat wallet overflow rejects salvage atomically")
	f.equipment.wallet.gold_mat = saved_gold_mat

	# Valid salvage credits all 4 resources, preserves legacy_paid and stone, and blocks duplicates.
	g0 = int(s.gold)
	i0 = int(s.materials.iron)
	var sal_offer := model.availability("five_salvage", req)
	var sal_exec := model.execute("five_salvage", req)
	check(sal_offer.ok and sal_offer.refund == purple_ref and sal_exec.ok and sal_exec.refund == purple_ref
		and int(s.gold) == g0 + int(purple_ref.gold)
		and int(s.materials.iron) == i0 + int(purple_ref.material)
		and int(f.equipment.wallet.purple) == saved_purple + int(purple_ref.purple)
		and int(f.equipment.wallet.gold_mat) == saved_gold_mat
		and int(f.equipment.wallet.stone) == 7
		and int(f.equipment.legacy_paid.old_uid) == 42
		and not f.inventory.has(uid),
		"he02: purple salvage credits gold/material/purple and leaves legacy_paid and stone untouched")
	check(not model.execute("five_salvage", req).ok and int(f.equipment.wallet.purple) == saved_purple + int(purple_ref.purple),
		"he02: duplicate salvage rejected without double refund")
	var gold_sal := model.execute("five_salvage", gold_req)
	check(gold_sal.ok and gold_sal.refund == gold_ref and int(f.equipment.wallet.gold_mat) == saved_gold_mat + int(gold_ref.gold_mat),
		"he02: gold salvage credits gold_mat wallet")

	# 5. Gift gear maps by E.gift_q (5/15/25/35/45 -> 0/0/2/2/3) and matches origin-independent refund.
	for stage_no: int in [5, 15, 25, 35, 45]:
		s.cleared.append(Data.stage_id(floori((stage_no - 1) / 5.0), (stage_no - 1) % 5 + 1))
	var gift25 := model.execute("five_gift", "rogue@trinket@0@25")
	check(gift25.ok, "he02: claim stage 25 gift")
	var gift25_uid := String(gift25.uid)
	var gift25_item: Dictionary = f.inventory[gift25_uid]
	check(int(gift25_item.q) == EquipmentRules.gift_q(25) and bool(gift25_item.get("gift", false))
		and not gift25_item.has("paid_gold") and not gift25_item.has("paid_material"),
		"he02: stage 25 gift maps to q=2 without paid_*")
	var gift25_ref := model.availability("five_salvage", "rogue@trinket@" + gift25_uid)
	check(gift25_ref.ok and gift25_ref.refund == EquipmentRules.refund("trinket", 2, 0),
		"he02: gift item refunds identically to crafted/dropped item of same (slot,q,enhance)")

	# 6. JSON round-trip preserves wallet, legacy_paid, gear q/enhance, and refund quotes.
	var exported: Dictionary = JSON.parse_string(JSON.stringify(model.export_state()))
	var reloaded_model := ClassModel.new()
	reloaded_model.state = exported
	check(int(reloaded_model.class_snapshot().five_class.equipment.wallet.purple) == int(purple_ref.purple)
		and int(reloaded_model.class_snapshot().five_class.equipment.wallet.gold_mat) == int(gold_ref.gold_mat)
		and int(reloaded_model.class_snapshot().five_class.equipment.legacy_paid.old_uid) == 42
		and reloaded_model.class_snapshot().gear_refunds.get(gift25_uid, {}) == EquipmentRules.refund("trinket", 2, 0),
		"he02: JSON exit/reload preserves wallet, legacy_paid, and gear_refunds")

	# 7. Insufficient balance preserves item & balances; full bag (60) blocks craft/gift/remove.
	var low_res := model.execute("five_craft", "rogue@armor@0")
	check(low_res.ok, "he02: craft armor for insufficient-balance check")
	var low_uid := String(low_res.uid)
	var low_req := "rogue@armor@" + low_uid
	var low_item: Dictionary = f.inventory[low_uid]
	check(model.execute("five_wear", low_req).ok, "he02: wear armor")
	s.gold = 0
	check(not model.execute("five_enhance", low_req).ok and int(low_item.enhance) == 0,
		"he02: insufficient gold preserves item enhance")
	s.gold = 100000
	s.materials.hide = 0
	check(not model.execute("five_enhance", low_req).ok and int(low_item.enhance) == 0,
		"he02: insufficient material preserves item enhance")
	while Rules.bag_size(f) < 600:
		var filler := Rules.new_item(f, "trinket", 0, 0, "")
		f.inventory[filler].erase("paid_gold")
		f.inventory[filler].erase("paid_material")
	check(not model.execute("five_craft", "rogue@weapon@0").ok
		and not model.execute("five_gift", "rogue@trinket@0@45").ok
		and not model.execute("five_remove", "rogue@armor").ok,
		"he02: full bag blocks craft, gift, and remove")


func _test_class_expedition_damage() -> void:
	var boss_wave := Expedition.wave_count(19) - 1
	var boss: Dictionary = Expedition.template_of(19).waves[boss_wave].enemies[0]
	var stats := Expedition.encounter_stats(19, boss_wave, boss, 15.0)
	check(boss.armor == 21, "stage 20 retains the legacy Hydra armor")
	check(stats.hp == 4114 * 1.6 and stats.damage == 170 * 1.6 and stats.armor == 13
		and stats == Expedition.encounter_stats(19, boss_wave, boss, 100.0, true), "stage 20 fixed Hydra encounter")
	var hunter_wave := Expedition.wave_count(18) - 1
	var hunter: Dictionary = Expedition.template_of(18).waves[hunter_wave].enemies[2]
	stats = Expedition.encounter_stats(18, hunter_wave, hunter, 15.0)
	check(stats.ability == "deepsea_hunter" and stats.damage == 116 * 1.54 and stats.range == 0.85
		and stats == Expedition.encounter_stats(18, hunter_wave, hunter, 1.0, true), "stage 19 hunter keeps its melee profile")


func _test_progression_wood() -> void:
	const ClassModel = preload("res://scripts/models/roster/five_class_model.gd")
	var model := ClassModel.new()
	model.state.unlocked = 2
	var first := model.five_victory(2,1,0,false)
	check(first.gold == 600 and first.wood == 0 and first.xp == 0 and first.handbooks == 400, "second band first clear")
	var clock: Dictionary = model.state.five_class.clock
	var day := int(clock.day)
	var preview := model.five_reward(2,1,false,day)
	check(clock.wins == [0,0] and preview.materials.iron == 6, "preview never spends repeat budget")
	var earned := 0
	for win in 72:
		var reward := model.five_victory(2,1,0,false)
		earned += int(reward.xp)
		check(reward.materials.iron == (6 if win < 24 else 3) and reward.wood == (6 if win < 24 else 3), "repeat yield tiers")
	check(model.five_reward(2,1,false,day,1).wood == 0, "both teams share repeat wood cap")
	check(earned == 0 and clock.wins == [72,0], "repeat wins grant no personal XP")
	check(model.five_reward(2,1,false,day,1).materials.is_empty() and model.five_reward(2,1,false,day,1).xp == 0, "shared materials, no repeat XP")
	check(model.five_reward(2,1,false,day+1).materials.iron == 6 and clock.wins[0] == 72, "daily refresh preview")
	for i in 8: model.five_victory(2,1,0,false)
	check(model.state.materials.iron == 318, "fractional drops accumulate")
	var saved := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(saved.has("five_class") and saved.five_class.clock.wins[0] == 80, "daily limits saved")
	var ts := day * 86400 + 15 * 3600
	var full := model._produce(7200, float(ts))
	model.state.last_seen = ts
	var offline := model.apply_offline(ts + 28800)
	check(full.gold == 0 and full.wood == 240 and full.xp == 0 and full.handbooks == 0, "no certification, camp only")
	check(offline.gold == 0 and offline.wood == 960 and offline.xp == 0 and offline.handbooks == 0 and model.apply_offline(ts+28800).wood == 0, "single offline camp credit")
	const Cert = ClassModel.Income.Certificates
	var cell: Vector2i = Cert.Expedition.deployable_cells(Cert.Expedition.map_of(10)).all[0]
	var f: Dictionary = model.state.five_class
	var opening := Cert.freeze(f, 10, {model.party_of(0)[0]: cell})
	check(Cert.record(f, 0, opening, 90).ok, "certified after ten hours")
	check(Cert.switch(f, 0, opening.stage_id, opening.cells).ok, "activate stage eleven for idle income")
	# Stage 11 is in region 3, income band 2. Only stage 11 was cleared, so two slots are open.
	var books: Dictionary = ClassModel.Rules.book.income.handbooks
	var base_books := int(books.hourly[2]) + 2 * int(books.personal_hourly[1])
	var expected_books := floori(base_books * 1.2) # 90-second clear, 20% bonus.
	var books_before := int(f.handbooks)
	var late := model._produce(3600, float(ts+32400))
	check(late.gold == 720 and late.xp == 0, "certified income without ten-hour slowdown")
	check(late.handbooks == expected_books and int(f.handbooks) - books_before == expected_books,
		"stage eleven credits the full shared handbook rate after ten hours")
	var previous := ClassModel.new().export_state()
	previous.camp_hub.erase("guide_tasks")
	for old_member: Dictionary in previous.five_class.members.values(): old_member.enhance = {"weapon":0,"armor":0,"trinket":0}
	previous.five_class.version = 5
	previous.five_class.erase("repeat_wood_day")
	previous.five_class.erase("repeat_wood_wins")
	previous.wood = 1200
	previous.cleared = ["stage_010", "stage_011", "stage_019", "stage_020"]
	var migrated := SaveStore.validate(previous)
	check(int(migrated.get("wood", -1)) == 1360, "migration credits only previously cleared qualifying stages")
	model.restore_state(migrated)
	var reloaded := SaveStore.validate(model.export_state())
	check(model.state.wood == 1360 and int(reloaded.get("wood", -1)) == 1360,
		"loading or saving a migrated file cannot claim first-clear wood again")


func _test_saves() -> void:
	_test_progression_saves()
	var state := Data.starting_state()
	check(not SaveStore.validate(state).is_empty(), "valid initial state accepted")
	check(SaveStore.validate({}).is_empty() and SaveStore.validate(null).is_empty(), "missing and invalid JSON rejected")
	var bad := state.duplicate(true)
	bad.gold = -1
	check(SaveStore.validate(bad).is_empty(), "negative resources rejected")
	bad = state.duplicate(true)
	bad.roster[0].level = 1.5
	check(SaveStore.validate(bad).is_empty(), "fractional levels rejected")
	bad = state.duplicate(true)
	bad.party = ["knight", "knight"]
	check(SaveStore.validate(bad).is_empty(), "duplicate deployed heroes rejected")
	bad = state.duplicate(true)
	bad.party = ["mage"]
	check(SaveStore.validate(bad).is_empty(), "save cannot deploy unowned hero")
	bad = state.duplicate(true)
	bad.region = 2
	check(SaveStore.validate(bad).is_empty(), "save cannot select locked region")
	# 远征「已通关」列表：形状要合法，但不要求 id 一定在今天的关卡表里（以后会加关卡）。
	bad = state.duplicate(true)
	bad.cleared = ["r1_s1", "r9_s9"]
	check(SaveStore.validate(bad).cleared == ["stage_001","r9_s9"], "cleared stages survive validation, including future stage ids")
	bad.cleared = ["stage_001", "r1_s1", "r3_s5"]
	check(SaveStore.validate(bad).cleared == ["stage_001", "stage_015"], "mixed old and current ids count each clear once")
	bad = state.duplicate(true)
	bad.unlocked = 2
	bad.cleared = ["r3_s5"]
	check(SaveStore.validate(bad).unlocked == 3, "old final duel unlocks the fourth region on load")
	bad.cleared = ["stage_014"]
	check(SaveStore.validate(bad).unlocked == 2, "unfinished old final region retains its gate")
	bad = state.duplicate(true)
	bad.cleared = ["r1_s1", "r1_s1"]
	check(SaveStore.validate(bad).is_empty(), "duplicate cleared ids are rejected")
	bad = state.duplicate(true)
	bad.cleared = [1]
	check(SaveStore.validate(bad).is_empty(), "non-string cleared ids are rejected")
	bad = state.duplicate(true)
	bad.erase("cleared")
	check(SaveStore.validate(bad).cleared.is_empty(), "a save from before the field existed loads as nothing cleared")
	var store := SaveStore.new("user://unit_test_%d.json" % Time.get_ticks_usec())
	check(store.write(state) == OK, "save write succeeds")
	var loaded := store.read()
	check(loaded.roster == state.roster and loaded.gold == state.gold, "JSON round-trip preserves progress")
	state.gold = 12345
	check(store.write(state) == OK and store.read().gold == 12345, "save atomically replaces prior file")
	var file := FileAccess.open(store.path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	check(store.read().gold == Data.starting_state().gold and not store.warning.is_empty(), "corrupt main save recovers validated backup")
	DirAccess.remove_absolute(store.path)
	check(store.read().gold == Data.starting_state().gold, "missing main save recovers validated backup")
	check(store.write(state) == OK, "saving after recovery recreates the primary")
	var external := state.duplicate(true)
	external.gold = 4521
	check(SaveStore.new(store.path).write(external) == OK, "another store can replace the primary")
	check(store.write(state) == ERR_BUSY and not store.writable and SaveStore.new(store.path).read().gold == 4521,
		"a stale session cannot overwrite another store's primary")
	store = SaveStore.new(store.path)
	check(store.read().gold == 4521 and store.write(state) == OK and SaveStore.new(store.path + ".bak").read().gold == 4521,
		"a freshly loaded store can update the primary and retains its previous contents")
	var blocked_backup := store.path + ".bak.tmp"
	check(DirAccess.make_dir_absolute(blocked_backup) == OK, "backup write failure fixture is mounted")
	external.gold += 1
	check(store.write(external) != OK and store.read().gold == state.gold
		and SaveStore.new(store.path + ".bak").read().gold == 4521,
		"backup staging failure preserves both previous saves")
	DirAccess.remove_absolute(blocked_backup)
	check(store.write(external) == OK and SaveStore.new(store.path).read().gold == external.gold,
		"retry publishes the latest progress and a fresh store reads it")
	file = FileAccess.open(store.path, FileAccess.WRITE)
	file.store_string('{"version":%d}' % (SaveStore.CURRENT_VERSION + 1))
	file.close()
	check(store.read().is_empty() and not store.writable and store.write(state) != OK, "future-version save is protected from overwrite")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(store.path + suffix):
			DirAccess.remove_absolute(store.path + suffix)
