extends Control
## 锻造坊主页面（1120 × 700 全幅沉浸和风铁匠铺：全景工坊 ⇄ 四座特写器物互动台面）。
## 彻底告别机械交易面板与文字按钮堆砌：
## - 全景态：100% 活态红砖火炉、铁砧与打铁的源藏；左上安静「‹ 庭院」+ 杉木铭牌「锻造坊」，底沿「金币 + 六种材料」点击直达熔炉特写
## - 特写态：镜头平滑推近进入四大高精细像素器物台面，交互全部藏于实物本体：
##   1. 材料熔炉：拖/点竹料篓入炉，拉动箱式木风箱鼓风成炉，炽热熔液沿青石槽注模冷却，嵌入黄铜滑尺切 1/10/100/1k/1m/max
##   2. 刀铭铁砧：黑漆悬绳刀铭架 + 末格锻印，直接敲击铁砧上的红热胚件铭刻/精锻，拖铭上底部家纹牌系绳装备，拖入左炭口熔毁返料
##   3. 工坊技艺：蓝轴宣纸秘传长卷，点选技艺并按压右下朱泥印盒落章升级
##   4. 战备药油：四格杉木药架 + 实时变色沸腾红铜大釜，拖瓶倾斜倒油至双队军旗点亮胜场玉珠，点炭火门加薪熬新瓶
## - 顶沿梁檐阴影退隐式暗藏 4 枚纯图标小木牌（悬停微亮、Q/E 切换），右键 / Esc / 左上「‹ 工坊」平滑拉远回归全景。

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const COST_SHORTAGE_COLOR := Color("ff8a77")
const COST_TEXT_COLOR := Color("e8d6b7")

signal forge_action_requested(action: String, payload: String)
signal bag_item_use_requested(item_id: String)
signal npc_interact_requested(npc_id: String, verb: String)
signal npc_codex_requested(npc_id: String)
signal npc_veranda_requested(npc_id: String)
signal camp_expand_requested
signal camp_requested
signal sound_requested(kind: String)
signal station_changed(station_key: String)

const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const ForgeContract = preload("res://scripts/contracts/forge_contract.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const CraftButtons = preload("res://scripts/views/camp/halls/camp_craft_buttons.gd")
const ForgeButtons = preload("res://scripts/views/forge/forge_craft_buttons.gd")
const ForgeStage = preload("res://scripts/views/forge/forge_workshop_stage.gd")
const QuickMenu = preload("res://scripts/views/camp/neighbors/camp_npc_quick_menu.gd")

const WALNUT_TEX: Texture2D = preload("res://assets/ui/textures/walnut_grain.png")
const WASHI_TEX: Texture2D = preload("res://assets/ui/textures/washi_paper.png")

const STATION_ORDER := ["smelt", "doctrines"]
const STATION_ENTER_SOUND := {
	"smelt": "hearth_crackle",
	"doctrines": "paper",
}
static var STATION_META: Dictionary = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/forge_ui.json").data["forge_page.station_meta"])

var stage: Control
var back_to_camp_btn: Button
var nameplate: PanelContainer
var nameplate_label: Label
var eave_bar: Control
var eave_buttons := {}
var top_right_bar: HBoxContainer
var drawer_sub: Label
var drawer_gold_lbl: Label
var veranda_bar: PanelContainer
var veranda_gold_lbl: Label
var mat_chips := {}

# Full-bleed close-up craft tabletop host (keeps legacy aliases drawer/drawer_box/body_host clean!)
var closeup_host: Control
var drawer_box: Control
var drawer: Control
var body_host: Control
var ledge_cost: ResourceText
var inscription_costs: HBoxContainer
var primary_seal_btn: Button
var salvage_btn: Button
var stamp_fx: ShopCraftChrome.HankoStampFx

# Persistent bespoke close-up tables (unified ForgeCloseupBase contract, zero flicker on refresh!)
var smelt_table: ForgeCloseupTables.SmeltTable
var anvil_table: ForgeAnvilTable
var scroll_table: ForgeCloseupTables.ScrollTable
var cauldron_table: ForgeCloseupTables.CauldronTable
var _tables: Array[ForgeCloseupBase] = []
var locked_backdrop: Control
var locked_overlay: PanelContainer
var locked_title_lbl: Label
var locked_desc_lbl: Label
var locked_expand_btn: Button

var quick_menu: QuickMenu

var active_station := ""
var motion_enabled := true
var _snapshot := {}
var _forge := {}
var _daylight := Vector3(0.15, 0.0, 0.85)
var _env := {"season": 0, "weather": 0, "day_bucket": 1, "festival": "", "minute": 600.0}
var _zoom_t := 0.0
var _zoom_station := ""
var _drawer_tween: Tween
var _folio_tween: Tween

# Tactile craft selection state
var _ins_tab := 0 # 0 = owned hanging rack, 1 = 6-pattern forge rack
var _selected_ins_uid := -1
var _select_newest_ins := false
var _selected_recipe_id := "ironwall"
var _salvage_armed_uid := -1
var _salvage_timer := 0.0

var _smelt_from := "wood"
var _smelt_to := "iron"
var _smelt_batch_index := 0
var _smelt_custom_quantity := -1

var _selected_doctrine_id := "smelting"
var _selected_oil_id := ""

var _primary_callback: Callable = Callable()
var _fallback_cost_row: HBoxContainer
var _fallback_ledge_cost: ResourceText
var _fallback_primary_btn: Button
var _fallback_salvage_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_ui()
	set_process(false)


func _process(delta: float) -> void:
	if _salvage_timer > 0.0:
		_salvage_timer = maxf(0.0, _salvage_timer - delta)
		if _salvage_timer <= 0.0 and _salvage_armed_uid >= 0:
			_salvage_armed_uid = -1
			_rebuild_folio()
	if _salvage_timer <= 0.0:
		set_process(false)


func _unhandled_input(event: InputEvent) -> void:
	PageContract.route_standalone_shortcut(self, event)


func _build_ui() -> void:
	clip_contents = true
	# 1. Full-bleed panoramic pixel smithy stage
	stage = ForgeStage.new()
	stage.name = "ForgeStage"
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.station_clicked.connect(func(key: String):
		if active_station == key:
			close_drawer()
		else:
			open_station(key))
	stage.genzo_clicked.connect(_open_genzo_card)
	stage.empty_clicked.connect(func():
		if quick_menu != null and quick_menu.is_open:
			_close_genzo_card()
		elif not active_station.is_empty():
			close_drawer())
	stage.feedback_audio_requested.connect(func(kind: String): sound_requested.emit(kind))
	add_child(stage)

	# 2. Full-bleed Close-Up Craft Tabletop Layer (1120 × 700 — replaces right-side form box!)
	closeup_host = Control.new()
	closeup_host.name = "StationCloseupHost"
	closeup_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	closeup_host.visible = false
	closeup_host.mouse_filter = Control.MOUSE_FILTER_STOP
	closeup_host.gui_input.connect(_on_folio_gui_input)
	add_child(closeup_host)
	drawer = closeup_host
	drawer_box = closeup_host
	body_host = closeup_host

	# Instantiate all 4 bespoke close-up physical craft tabletops
	smelt_table = ForgeCloseupTables.SmeltTable.new()
	smelt_table.name = "SmeltCloseupTable"
	smelt_table.visible = false
	smelt_table.sound_requested.connect(func(k: String): sound_requested.emit(k))
	smelt_table.source_selected.connect(func(mid: String):
		if mid == _smelt_to:
			_smelt_to = _smelt_from
		_smelt_from = mid
		_rebuild_folio())
	smelt_table.target_selected.connect(func(mid: String):
		if mid == _smelt_from:
			_smelt_from = _smelt_to
		_smelt_to = mid
		_rebuild_folio())
	smelt_table.pair_selected.connect(func(from_id: String, to_id: String):
		if from_id != to_id:
			_smelt_from = from_id
			_smelt_to = to_id
			_rebuild_folio())
	smelt_table.swap_requested.connect(func():
		var tmp := _smelt_from
		_smelt_from = _smelt_to
		_smelt_to = tmp
		_rebuild_folio())
	smelt_table.batch_selected.connect(func(idx: int):
		_smelt_custom_quantity = -1
		_smelt_batch_index = idx
		_rebuild_folio())
	smelt_table.custom_quantity_changed.connect(func(quantity: int):
		_smelt_custom_quantity = quantity
		_rebuild_folio())
	smelt_table.smelt_triggered.connect(_trigger_primary_action)
	smelt_table.cancel_requested.connect(_cancel_smelt_job)
	smelt_table.doctrine_jump_requested.connect(func(): open_station("doctrines"))
	smelt_table.gui_input.connect(_on_folio_gui_input)
	closeup_host.add_child(smelt_table)

	anvil_table = ForgeAnvilTable.new()
	anvil_table.name = "AnvilCloseupTable"
	anvil_table.visible = false
	anvil_table.sound_requested.connect(func(k: String): sound_requested.emit(k))
	anvil_table.inscription_selected.connect(func(uid: int):
		_selected_ins_uid = uid
		_salvage_armed_uid = -1
		_rebuild_folio())
	anvil_table.recipe_selected.connect(func(rid: String):
		_selected_recipe_id = rid
		_rebuild_folio())
	anvil_table.craft_mode_toggled.connect(func(cm: bool):
		_ins_tab = 1 if cm else 0
		_salvage_armed_uid = -1
		_rebuild_folio()
		_pulse_folio_sheet())
	anvil_table.anvil_struck.connect(_trigger_primary_action)
	anvil_table.equip_toggled.connect(func(uid: int, tid: String):
		if tid.is_empty():
			var prev_owner := ""
			for it in _forge.get("rack", []):
				if int(it.get("uid", -1)) == uid:
					prev_owner = String(it.get("owner", ""))
					break
			anvil_table.fire_equip_fx(prev_owner, false)
			_emit_forge("forge_unequip_inscription", str(uid), "inscriptions", "anvil_tink")
		else:
			anvil_table.fire_equip_fx(tid, true)
			_emit_forge("forge_equip_inscription", "%d@%s" % [uid, tid], "inscriptions", "blade_ring"))
	anvil_table.salvage_pressed.connect(_on_salvage_pressed)
	anvil_table.temper_sand_requested.connect(func():
		sound_requested.emit("blade_ring")
		anvil_table.spawn_seal_bloom(Vector2(954, 420), GameText.forge_ui("forge_page.append_temper_sand_strip"), Color("d49a38"))
		bag_item_use_requested.emit("temper_sand"))
	anvil_table.gui_input.connect(_on_folio_gui_input)
	closeup_host.add_child(anvil_table)

	scroll_table = ForgeCloseupTables.ScrollTable.new()
	scroll_table.name = "ScrollCloseupTable"
	scroll_table.visible = false
	scroll_table.sound_requested.connect(func(k: String): sound_requested.emit(k))
	scroll_table.doctrine_selected.connect(func(did: String):
		_selected_doctrine_id = did
		_rebuild_folio())
	scroll_table.research_triggered.connect(_trigger_primary_action)
	scroll_table.gui_input.connect(_on_folio_gui_input)
	closeup_host.add_child(scroll_table)

	cauldron_table = ForgeCloseupTables.CauldronTable.new()
	cauldron_table.name = "CauldronCloseupTable"
	cauldron_table.visible = false
	cauldron_table.sound_requested.connect(func(k: String): sound_requested.emit(k))
	cauldron_table.oil_selected.connect(func(oid: String):
		_selected_oil_id = oid
		_rebuild_folio())
	cauldron_table.brew_triggered.connect(_trigger_primary_action)
	cauldron_table.apply_team_triggered.connect(func(team_idx: int, brew_direct: bool):
		cauldron_table.fire_pour_fx(team_idx)
		if brew_direct:
			_emit_forge("forge_brew_and_apply_oil", "%s@%d" % [_selected_oil_id, team_idx], "oils", "oil_brew")
		else:
			_emit_forge("forge_apply_oil", "%s@%d" % [_selected_oil_id, team_idx], "oils", ""))
	cauldron_table.gui_input.connect(_on_folio_gui_input)
	closeup_host.add_child(cauldron_table)
	_tables = [smelt_table, anvil_table, scroll_table, cauldron_table]

	# Quiet Locked-Station Washi Notice centered over dimmed close-up (Camp Lv locked)
	_build_locked_overlay()

	# Hidden fallback references (for locked view / panoramic idle state)
	_fallback_cost_row = HBoxContainer.new()
	_fallback_cost_row.visible = false
	closeup_host.add_child(_fallback_cost_row)
	_fallback_ledge_cost = ResourceText.new()
	_fallback_ledge_cost.visible = false
	closeup_host.add_child(_fallback_ledge_cost)
	_fallback_primary_btn = Button.new()
	_fallback_primary_btn.visible = false
	_fallback_primary_btn.set_meta("ui_custom_audio", true)
	closeup_host.add_child(_fallback_primary_btn)
	_fallback_salvage_btn = Button.new()
	_fallback_salvage_btn.visible = false
	_fallback_salvage_btn.set_meta("ui_custom_audio", true)
	closeup_host.add_child(_fallback_salvage_btn)

	inscription_costs = _fallback_cost_row
	ledge_cost = _fallback_ledge_cost
	primary_seal_btn = _fallback_primary_btn
	salvage_btn = _fallback_salvage_btn

	# Subtle Vermilion Hanko Stamp FX overlay
	stamp_fx = ShopCraftChrome.HankoStampFx.new()
	stamp_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	stamp_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closeup_host.add_child(stamp_fx)

	# 3. Top-left Quiet Return Pass ("‹ 庭院" in panorama, "‹ 工坊" in close-up!) + Cedar Nameplate
	var top_left_row := HBoxContainer.new()
	top_left_row.name = "TopLeftChrome"
	top_left_row.position = Vector2(20, 8)
	top_left_row.custom_minimum_size = Vector2(0, 32)
	UI.set_spacing(top_left_row, 8)
	add_child(top_left_row)

	back_to_camp_btn = Button.new()
	back_to_camp_btn.name = "BackToCampButton"
	UI.set_copy(back_to_camp_btn, GameText.forge_ui("forge_page.build_ui.back_to_camp_btn_text"))
	back_to_camp_btn.custom_minimum_size = Vector2(0, 30)
	back_to_camp_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_to_camp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_to_camp_btn.focus_mode = Control.FOCUS_NONE
	back_to_camp_btn.set_meta("ui_custom_audio", true)
	CraftButtons.style_return_pass(back_to_camp_btn)
	back_to_camp_btn.pressed.connect(func():
		if not active_station.is_empty():
			close_drawer()
		else:
			sound_requested.emit("wood")
			camp_requested.emit())
	top_left_row.add_child(back_to_camp_btn)

	nameplate = PanelContainer.new()
	nameplate.name = "Nameplate"
	nameplate.mouse_filter = Control.MOUSE_FILTER_PASS
	var np_box := UI.flat_box({
		"bg_color": Color("362418ea"),
		"corner_radius": 2,
		"shadow_size": 6,
		"shadow_offset": Vector2(0, 2),
		"shadow_color": Color(0.06, 0.04, 0.02, 0.36),
		"content_margin_left": 12.0,
		"content_margin_right": 14.0,
		"content_margin_top": 5.0,
		"content_margin_bottom": 5.0,
	})
	UI.set_panel_style(nameplate, np_box)
	nameplate.draw.connect(func():
		var s := nameplate.size
		if s.x < 12.0:
			return
		nameplate.draw_rect(Rect2(2.0, 0.0, s.x - 4.0, 1.5), Color("d4b068", 0.42))
		nameplate.draw_rect(Rect2(4.0, 6.0, 2.5, s.y - 12.0), Color("b8432e")))
	top_left_row.add_child(nameplate)

	nameplate_label = Label.new()
	UI.set_copy(nameplate_label, Glossary.page_name("forge"))
	Typography.apply(nameplate_label, &"heading", 15)
	UI.set_ink(nameplate_label, Color("fbf0d6"))
	nameplate.add_child(nameplate_label)

	# 4. Top-Center Receding Icon-Only Hanging Eave Plaques (tucked into dark rafters when in close-up!)
	eave_bar = Control.new()
	eave_bar.name = "StationEaveBar"
	eave_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	eave_bar.offset_left = 340.0
	eave_bar.offset_right = -340.0
	eave_bar.offset_top = 6.0
	eave_bar.offset_bottom = 42.0
	eave_bar.visible = false
	eave_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(eave_bar)

	var eave_row := HBoxContainer.new()
	eave_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	eave_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(eave_row, 12)
	eave_bar.add_child(eave_row)

	var station_icons := {"smelt": "smelt", "doctrines": "doctrine"}
	for key: String in STATION_ORDER:
		var btn := Button.new()
		btn.name = "Eave_" + key
		UI.set_copy(btn, "")
		btn.focus_mode = Control.FOCUS_NONE
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("h_separation", 0)
		btn.set_meta("ui_custom_audio", true)
		btn.custom_minimum_size = Vector2(44, 32)
		CraftButtons.style_eave_tag(btn, false)
		UI.button_icon(btn, String(station_icons.get(key, "forge")), 18, &"dark_color")
		btn.draw.connect(func():
			var bs := btn.size
			btn.draw_line(Vector2(10.0, -8.0), Vector2(10.0, 3.0), Color("d4c09b", 0.65), 1.4)
			btn.draw_line(Vector2(bs.x - 10.0, -8.0), Vector2(bs.x - 10.0, 3.0), Color("d4c09b", 0.65), 1.4)
			btn.draw_circle(Vector2(10.0, 4.0), 1.5, Color("c49c54", 0.78))
			btn.draw_circle(Vector2(bs.x - 10.0, 4.0), 1.5, Color("c49c54", 0.78)))
		var k: String = key
		btn.mouse_entered.connect(func():
			btn.modulate.a = 1.0)
		btn.mouse_exited.connect(func():
			btn.modulate.a = 1.0 if active_station == k else 0.72)
		btn.pressed.connect(func():
			if active_station == k:
				close_drawer()
			else:
				open_station(k))
		eave_row.add_child(btn)
		eave_buttons[key] = btn

	# 5. Top-Right Quiet Gold Balance & Genzo Discount (visible only inside close-up dark beam!)
	top_right_bar = HBoxContainer.new()
	top_right_bar.name = "CloseupTopRightPurse"
	top_right_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right_bar.offset_left = -260.0
	top_right_bar.offset_right = -20.0
	top_right_bar.offset_top = 8.0
	top_right_bar.offset_bottom = 40.0
	top_right_bar.alignment = BoxContainer.ALIGNMENT_END
	UI.set_spacing(top_right_bar, 12)
	top_right_bar.visible = false
	add_child(top_right_bar)

	drawer_sub = Label.new()
	drawer_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Typography.apply(drawer_sub, &"caption", 11)
	UI.set_ink(drawer_sub, Color("d6b87c"))
	top_right_bar.add_child(drawer_sub)

	var purse := HBoxContainer.new()
	UI.set_spacing(purse, 5)
	purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var p_ico := UI.icon_rect("coin", 16, &"dark")
	purse.add_child(p_ico)
	drawer_gold_lbl = Label.new()
	UI.set_copy(drawer_gold_lbl, "0")
	Typography.apply(drawer_gold_lbl, &"heading", 13)
	UI.set_ink(drawer_gold_lbl, Color("f4d793"))
	purse.add_child(drawer_gold_lbl)
	top_right_bar.add_child(purse)

	# 6. Slim Bottom Cedar Veranda Trough (Panoramic mode only — click any material to enter Smelt close-up!)
	veranda_bar = PanelContainer.new()
	veranda_bar.name = "VerandaDock"
	veranda_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	veranda_bar.offset_left = 22.0
	veranda_bar.offset_right = -22.0
	veranda_bar.offset_top = -50.0
	veranda_bar.offset_bottom = -10.0
	var vb_style := UI.flat_box({
		"bg_color": Color("342317ee"),
		"corner_radius": 3,
		"shadow_size": 8,
		"shadow_offset": Vector2(0, -2),
		"shadow_color": Color(0.05, 0.03, 0.01, 0.36),
		"content_margin_left": 14.0,
		"content_margin_right": 14.0,
		"content_margin_top": 5.0,
		"content_margin_bottom": 5.0,
	})
	UI.set_panel_style(veranda_bar, vb_style)
	veranda_bar.draw.connect(func():
		var s := veranda_bar.size
		if s.x < 16.0:
			return
		veranda_bar.draw_texture_rect(WALNUT_TEX, Rect2(Vector2.ZERO, s), true, Color(1.0, 0.96, 0.90, 0.24))
		veranda_bar.draw_rect(Rect2(6.0, 0.0, s.x - 12.0, 1.2), Color("d4b068", 0.36)))
	add_child(veranda_bar)

	var mats_row := HBoxContainer.new()
	mats_row.name = "MaterialTrough"
	mats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(mats_row, 10)
	veranda_bar.add_child(mats_row)

	var g_wrap := HBoxContainer.new()
	UI.set_spacing(g_wrap, 5)
	g_wrap.add_child(UI.icon_rect("coin", 16, &"dark"))
	veranda_gold_lbl = Label.new()
	UI.set_copy(veranda_gold_lbl, "0")
	Typography.apply(veranda_gold_lbl, &"heading", 13)
	UI.set_ink(veranda_gold_lbl, Color("f4d793"))
	g_wrap.add_child(veranda_gold_lbl)
	mats_row.add_child(g_wrap)

	var v_div := ColorRect.new()
	v_div.custom_minimum_size = Vector2(1, 18)
	v_div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v_div.color = Color("d4b068", 0.26)
	mats_row.add_child(v_div)

	for mat_id: String in GameCatalogView.FORGE_SMELT_MATERIALS:
		var chip := Button.new()
		chip.name = "Mat_" + mat_id
		chip.focus_mode = Control.FOCUS_NONE
		chip.set_meta("ui_custom_audio", true)
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chip.custom_minimum_size = Vector2(94, 28)
		UI.button_icon(chip, mat_id, 16, &"dark_color")
		chip.add_theme_constant_override("h_separation", 6)
		Typography.apply(chip, &"caption", 12)
		var c_norm := UI.flat_box({
			"bg_color": Color("261910a8"),
			"corner_radius": 2,
			"content_margin_left": 8.0,
			"content_margin_right": 8.0,
		})
		var c_hov := c_norm.duplicate()
		c_hov.bg_color = Color("4a3220d8")
		chip.add_theme_stylebox_override("normal", c_norm)
		chip.add_theme_stylebox_override("hover", c_hov)
		chip.add_theme_stylebox_override("pressed", c_hov)
		chip.add_theme_stylebox_override("focus", c_hov)
		UI.set_ink(chip, Color("f4e8d1"))
		chip.add_theme_color_override("font_hover_color", Color("fff6e0"))
		UI.set_copy(chip, "%s 0" % GameCatalogView.material_name(mat_id))
		var mid := mat_id
		chip.pressed.connect(func(): open_smelt_for(mid))
		mats_row.add_child(chip)
		mat_chips[mat_id] = chip

	# 7. Genzo Unified Neighbor QuickMenu
	quick_menu = QuickMenu.new()
	quick_menu.name = "GenzoQuickMenu"
	quick_menu.interact_requested.connect(func(nid: String, verb: String):
		npc_interact_requested.emit(nid, verb))
	quick_menu.codex_jump_requested.connect(func(nid: String):
		_close_genzo_card()
		npc_codex_requested.emit(nid))
	quick_menu.veranda_jump_requested.connect(func(nid: String):
		_close_genzo_card()
		npc_veranda_requested.emit(nid))
	quick_menu.closed.connect(func():
		if stage != null:
			stage.set_quick_menu_open(false))
	add_child(quick_menu)


func _build_locked_overlay() -> void:
	locked_backdrop = Control.new()
	locked_backdrop.name = "LockedStationBackdrop"
	locked_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	locked_backdrop.visible = false
	locked_backdrop.z_index = 25
	locked_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	locked_backdrop.draw.connect(func():
		locked_backdrop.draw_rect(Rect2(Vector2.ZERO, locked_backdrop.size), Color(0.05, 0.03, 0.02, 0.48)))
	locked_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				handle_escape()
				accept_event())
	closeup_host.add_child(locked_backdrop)

	locked_overlay = PanelContainer.new()
	locked_overlay.name = "LockedStationOverlay"
	locked_overlay.set_anchors_preset(Control.PRESET_CENTER)
	locked_overlay.offset_left = -210.0
	locked_overlay.offset_right = 210.0
	locked_overlay.offset_top = -84.0
	locked_overlay.offset_bottom = 84.0
	locked_overlay.visible = false
	UI.set_panel_style(locked_overlay, UI.padded_ornament("f3ebd7f6", "9c734b", 22.0, 18.0, "panel", false, "washi_inlay"))
	locked_backdrop.add_child(locked_overlay)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(col, 10)
	locked_overlay.add_child(col)

	locked_title_lbl = Label.new()
	locked_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Typography.apply(locked_title_lbl, &"heading", 16)
	UI.set_ink(locked_title_lbl, UI.INK)
	col.add_child(locked_title_lbl)

	locked_desc_lbl = Label.new()
	locked_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	locked_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Typography.apply(locked_desc_lbl, &"body", 12)
	locked_desc_lbl.add_theme_constant_override("line_spacing", 5)
	UI.set_ink(locked_desc_lbl, UI.MUTED)
	col.add_child(locked_desc_lbl)

	locked_expand_btn = Button.new()
	locked_expand_btn.name = "LockedExpandButton"
	UI.set_copy(locked_expand_btn, GameText.forge_ui("forge_page.fill_locked_folio"))
	locked_expand_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	locked_expand_btn.custom_minimum_size = Vector2(156, 36)
	ForgeButtons.style_forge_seal(locked_expand_btn)
	locked_expand_btn.pressed.connect(func(): camp_expand_requested.emit())
	col.add_child(locked_expand_btn)


## ── 公共接口（GameView 调用）───────────────────────────────────────────────────
func render(snapshot: Dictionary) -> void:
	present(snapshot)


func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	_forge = snapshot.get("forge", {})
	if stage != null:
		stage.apply_snapshot(_forge)
	_refresh_chrome()
	if not active_station.is_empty():
		_rebuild_folio()
	if quick_menu != null and quick_menu.is_open:
		quick_menu.refresh_if_open(_snapshot, _env, _daylight, _genzo_perk_badge())


## Open the same equipment controls offered from a character's dossier.
func install_equipment_route(callback: Callable) -> void:
	var rail := veranda_bar.get_node("MaterialTrough")
	if rail.has_node("OpenCharacterEquipment"):
		rail.get_node("OpenCharacterEquipment").visible = callback.is_valid()
		return
	if not callback.is_valid(): return
	var button := Button.new()
	button.name = "OpenCharacterEquipment"
	rail.add_child(button)
	rail.move_child(button, 0)
	UI.set_copy(button, GameText.five_class("nav.gear"))
	UI.style_seal_button(button)
	button.pressed.connect(callback)


func open_station(key: String, focus_member := "", target_mat := "") -> void:
	if not STATION_ORDER.has(key) or not STATION_META.has(key):
		return
	_close_genzo_card()
	var mat_target := target_mat if not target_mat.is_empty() else (focus_member if key == "smelt" else "")
	if key == "smelt" and GameCatalogView.FORGE_SMELT_MATERIALS.has(mat_target):
		_smelt_to = mat_target
		if _smelt_from == _smelt_to:
			_smelt_from = "wood" if _smelt_to != "wood" else "iron"
	_salvage_armed_uid = -1
	_reset_all_tables()
	var switching_open := not active_station.is_empty() and active_station != key
	active_station = key
	_zoom_station = key
	sound_requested.emit(String(STATION_ENTER_SOUND.get(key, "paper")))
	_sync_eave_tags()
	_rebuild_folio()
	if switching_open:
		_pulse_folio_sheet()
	_set_closeup_open(true)
	station_changed.emit(active_station)


func _reset_all_tables() -> void:
	for tbl in _tables:
		if tbl != null:
			tbl.reset_transient_state()


func open_smelt_for(target_mat: String) -> void:
	open_station("smelt", target_mat)


func open_inscriptions_for(_member_id: String) -> void:
	# He01: inscriptions station removed; keep no-op signature for compatibility.
	return


func close_drawer() -> void:
	if active_station.is_empty():
		return
	_reset_all_tables()
	active_station = ""
	_salvage_armed_uid = -1
	sound_requested.emit("wood")
	_sync_eave_tags()
	_set_closeup_open(false)
	station_changed.emit("")


func _has_blocking_overlay() -> bool:
	for tbl in _tables:
		if tbl != null and tbl.visible and tbl.has_blocking_overlay():
			return true
	return false


func step_station(dir: int) -> bool:
	if quick_menu != null and quick_menu.is_open:
		return false
	if _has_blocking_overlay():
		return false
	if active_station.is_empty():
		open_station(STATION_ORDER[0] if dir >= 0 else STATION_ORDER[STATION_ORDER.size() - 1])
		return true
	var idx := STATION_ORDER.find(active_station)
	if idx < 0:
		idx = 0
	var nxt := posmod(idx + dir, STATION_ORDER.size())
	open_station(STATION_ORDER[nxt])
	return true


func handle_escape() -> bool:
	if quick_menu != null and quick_menu.is_open:
		_close_genzo_card()
		return true
	for tbl in _tables:
		if tbl != null and tbl.visible and tbl.handle_escape():
			return true
	if _salvage_armed_uid >= 0:
		_salvage_armed_uid = -1
		_rebuild_folio()
		return true
	if active_station == "inscriptions" and _ins_tab == 1 and not (_forge.get("rack", []) as Array).is_empty():
		_ins_tab = 0
		sound_requested.emit("paper")
		_rebuild_folio()
		return true
	if not active_station.is_empty():
		close_drawer()
		return true
	return false


func handle_confirm() -> bool:
	if active_station.is_empty() or (quick_menu != null and quick_menu.is_open):
		return false
	if primary_seal_btn != null and primary_seal_btn.visible:
		if not primary_seal_btn.disabled and _primary_callback.is_valid():
			_primary_callback.call()
		else:
			sound_requested.emit("locked_thud")
		return true
	return false


func is_drawer_open() -> bool:
	return not active_station.is_empty()


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	if stage != null:
		stage.set_motion_enabled(enabled)
	for tbl in [smelt_table, anvil_table, scroll_table, cauldron_table]:
		if tbl != null:
			tbl.motion_enabled = enabled
	if stamp_fx != null:
		stamp_fx.motion_enabled = enabled
	if quick_menu != null:
		quick_menu.set_motion_enabled(enabled)
	if not enabled:
		_drawer_tween = _kill_tween(_drawer_tween)
		_folio_tween = _kill_tween(_folio_tween)
		_apply_zoom_t(1.0 if not active_station.is_empty() else 0.0)
		if closeup_host != null:
			closeup_host.visible = not active_station.is_empty()
			closeup_host.modulate = Color.WHITE
	if not active_station.is_empty():
		_rebuild_folio()


func set_environment(dl: Vector3, s_idx := -1, mp := -1.0) -> void:
	_daylight = dl
	if s_idx >= 0:
		_env["season"] = s_idx
	if stage != null:
		stage.set_environment(dl, s_idx, mp)
	for tbl in [smelt_table, anvil_table, scroll_table, cauldron_table]:
		if tbl != null:
			tbl.set_daylight(dl)


func apply_environment_context(env: Dictionary) -> void:
	if not env.npc_env.is_empty():
		set_npc_environment(env.daylight, env.npc_env, int(env.season))


func set_npc_environment(dl: Vector3, env: Dictionary, s_idx := -1) -> void:
	_daylight = dl
	_env = env.duplicate(true)
	if s_idx >= 0 and stage != null:
		stage.set_environment(dl, s_idx, -1.0)
	for tbl in [smelt_table, anvil_table, scroll_table, cauldron_table]:
		if tbl != null:
			tbl.set_daylight(dl)
	if quick_menu != null and quick_menu.is_open:
		quick_menu.refresh_if_open(_snapshot, _env, _daylight, _genzo_perk_badge())


func set_ambient_environment(dl: Vector3, env: Dictionary) -> void:
	set_npc_environment(dl, env, int(env.get("season", -1)))


func show_npc_result(result: Dictionary) -> void:
	if String(result.get("npc_id", "")) != GameCatalogView.FORGE_GENZO_NPC_ID:
		return
	var line := String(result.get("line", ""))
	var delta := int(result.get("bond_delta", 0))
	var pop := ("+%d" % delta) if delta > 0 else (str(delta) if delta < 0 else "")
	var reward_lbl := String(result.get("reward_label", ""))
	if not reward_lbl.is_empty():
		pop = (pop + "  " + reward_lbl).strip_edges()
	if stage != null:
		stage.trigger_fx("genzo")
		stage.show_genzo_bubble(line, delta > 0, pop, delta < 0)


## ── 鼠标右键返回全景 & 滚轮步进当前焦点项 ──────────────────────────────────────────
func _on_folio_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			handle_escape()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _has_blocking_overlay():
				return
			var step := -1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if _cycle_station_selection(step):
				sound_requested.emit("focus_tick")
				_rebuild_folio()
				accept_event()


func _cycle_station_selection(step: int) -> bool:
	match active_station:
		"inscriptions":
			if _ins_tab == 0:
				var rack: Array = _forge.get("rack", [])
				if rack.size() <= 1:
					return false
				var cur := 0
				for i in rack.size():
					if int(rack[i].uid) == _selected_ins_uid:
						cur = i
						break
				_selected_ins_uid = int(rack[posmod(cur + step, rack.size())].uid)
				_salvage_armed_uid = -1
				return true
			else:
				var recipes: Array = _forge.get("recipes", [])
				if recipes.size() <= 1:
					return false
				var cur := 0
				for i in recipes.size():
					if String(recipes[i].id) == _selected_recipe_id:
						cur = i
						break
				_selected_recipe_id = String(recipes[posmod(cur + step, recipes.size())].id)
				return true
		"smelt":
			var option_count := GameCatalogView.FORGE_SMELT_BATCH_OPTIONS.size() + 1
			var next_index := clampi(_smelt_batch_index - step, 0, option_count - 1)
			if next_index != _smelt_batch_index:
				_smelt_custom_quantity = -1
				_smelt_batch_index = next_index
				return true
			return false
		"doctrines":
			var docs: Array = _forge.get("doctrines", [])
			if docs.size() <= 1:
				return false
			var cur := 0
			for i in docs.size():
				if String(docs[i].id) == _selected_doctrine_id:
					cur = i
					break
			_selected_doctrine_id = String(docs[posmod(cur + step, docs.size())].id)
			return true
		"oils":
			var oils: Array = _forge.get("oils", [])
			if oils.size() <= 1:
				return false
			var cur := 0
			for i in oils.size():
				if String(oils[i].id) == _selected_oil_id:
					cur = i
					break
			_selected_oil_id = String(oils[posmod(cur + step, oils.size())].id)
			return true
	return false


## ── 镜头推近动画与壳层刷新 ───────────────────────────────────────────────────────
func _refresh_chrome() -> void:
	var gold := int(_snapshot.get("gold", 0))
	var gold_txt := CopyFormat.amount_compact(gold)
	if veranda_gold_lbl != null:
		UI.set_copy(veranda_gold_lbl, gold_txt)
	if drawer_gold_lbl != null:
		UI.set_copy(drawer_gold_lbl, gold_txt)
	var g: Dictionary = _forge.get("genzo", {})
	var disc := int(g.get("discount_pct", 0))
	if drawer_sub != null:
		UI.set_copy(drawer_sub, (GameText.forge_ui("forge_page.rebuild_folio.drawer_sub_text") % disc) if disc > 0 else "")
		drawer_sub.visible = disc > 0
	var mats: Dictionary = _forge.get("materials", {})
	for mat_id in mat_chips:
		var chip: Button = mat_chips[mat_id]
		var amt := int(mats.get(mat_id, 0))
		UI.set_copy(chip, "%s %s" % [GameCatalogView.material_name(mat_id), CopyFormat.amount_compact(amt)])
	_sync_eave_tags()


func _sync_eave_tags() -> void:
	var in_closeup := not active_station.is_empty()
	if eave_bar != null:
		eave_bar.visible = in_closeup
	if top_right_bar != null:
		top_right_bar.visible = in_closeup
	if veranda_bar != null:
		veranda_bar.visible = not in_closeup
	if back_to_camp_btn != null:
		UI.set_copy(back_to_camp_btn, GameText.forge_ui("forge_page.back_to_workshop") if in_closeup else GameText.forge_ui("forge_page.build_ui.back_to_camp_btn_text"))
	if nameplate_label != null:
		if in_closeup:
			var meta: Dictionary = STATION_META.get(active_station, {})
			UI.set_copy(nameplate_label, String(meta.get("title", Glossary.page_name("forge"))))
		else:
			UI.set_copy(nameplate_label, Glossary.page_name("forge"))
	for key in eave_buttons:
		var btn: Button = eave_buttons[key]
		var act: bool = (key == active_station)
		CraftButtons.style_eave_tag(btn, act)
		btn.modulate.a = 1.0 if act else 0.72
		btn.queue_redraw()


func _kill_tween(t: Tween) -> Tween:
	if t != null and t.is_valid():
		t.kill()
	return null


func _set_closeup_open(open: bool) -> void:
	_drawer_tween = _kill_tween(_drawer_tween)
	var target: float = 1.0 if open else 0.0
	if open:
		closeup_host.visible = true
	if motion_enabled and is_inside_tree():
		_drawer_tween = TweenSlots.restart_tween(self, &"_drawer_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_drawer_tween.tween_method(_apply_zoom_t, _zoom_t, target, 0.24)
		_drawer_tween.finished.connect(func():
			_drawer_tween = null
			_apply_zoom_t(target)
			if not open:
				closeup_host.visible = false)
	else:
		_apply_zoom_t(target)
		closeup_host.visible = open


func _apply_zoom_t(t: float) -> void:
	_zoom_t = clampf(t, 0.0, 1.0)
	if stage != null:
		stage.set_zoom_focus(_zoom_station, _zoom_t)
	if closeup_host != null:
		closeup_host.modulate.a = smoothstep(0.15, 0.95, _zoom_t)
		var sc := lerpf(0.95, 1.0, _zoom_t)
		closeup_host.pivot_offset = closeup_host.size * 0.5
		closeup_host.scale = Vector2(sc, sc)


func _pulse_folio_sheet() -> void:
	if not motion_enabled or closeup_host == null or not is_inside_tree():
		return
	_folio_tween = _kill_tween(_folio_tween)
	closeup_host.modulate.a = 0.78
	_folio_tween = TweenSlots.restart_tween(self, &"_folio_tween").set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_folio_tween.tween_property(closeup_host, "modulate:a", 1.0, 0.14)
	_folio_tween.finished.connect(func(): _folio_tween = null)


## ── 特写台面数据装配 ────────────────────────────────────────────────────────────
func _rebuild_folio() -> void:
	if active_station.is_empty():
		return
	_primary_callback = Callable()
	smelt_table.visible = false
	anvil_table.visible = false
	scroll_table.visible = false
	cauldron_table.visible = false
	if locked_backdrop != null:
		locked_backdrop.visible = false
	locked_overlay.visible = false
	inscription_costs = _fallback_cost_row
	ledge_cost = _fallback_ledge_cost
	primary_seal_btn = _fallback_primary_btn
	salvage_btn = _fallback_salvage_btn
	_fallback_primary_btn.visible = false
	_fallback_salvage_btn.visible = false
	_fallback_ledge_cost.visible = false

	match active_station:
		"smelt":
			_present_smelt_table()
		"doctrines":
			_present_scroll_table()


func _trigger_primary_action() -> void:
	if _primary_callback.is_valid():
		_primary_callback.call()


func _cancel_smelt_job() -> void:
	if (_forge.get("smelt_job", {}) as Dictionary).is_empty():
		return
	_emit_forge("forge_cancel_smelt", "", "", "")


func _emit_forge(action: String, payload: String, fx_station: String, snd: String, stamp_glyph := "") -> void:
	if not snd.is_empty():
		sound_requested.emit(snd)
	if not stamp_glyph.is_empty() and stamp_fx != null:
		stamp_fx.trigger(stamp_glyph)
	if stage != null and not fx_station.is_empty():
		stage.trigger_fx(fx_station)
	forge_action_requested.emit(action, payload)


func _smelt_unit_ratio() -> Dictionary:
	var ratios: Dictionary = _forge.get("smelt_ratios", {})
	if _smelt_from == "wood":
		return ratios.get("wood_to_spec", GameCatalogView.forge_smelt_ratio("wood_to_spec"))
	if _smelt_to == "wood":
		return ratios.get("spec_to_wood", GameCatalogView.forge_smelt_ratio("spec_to_wood"))
	return ratios.get("spec_to_spec", GameCatalogView.forge_smelt_ratio("spec_to_spec"))


func _present_smelt_table() -> void:
	smelt_table.visible = true
	var ratio := _smelt_unit_ratio()
	var job: Dictionary = _forge.get("smelt_job", {})
	var matches: bool = job.get("from", "") == _smelt_from and job.get("target", "") == _smelt_to
	if matches:
		var unit_in := maxi(1, roundi(float(job.cost_in) / int(job.paid)))
		ratio = {"input":unit_in, "output":int(job.unit), "unit_in":unit_in, "unit_out":int(job.unit)}
	var mats: Dictionary = _forge.get("materials", {})
	var have_from := int(mats.get(_smelt_from, 0))
	var have_to := int(mats.get(_smelt_to, 0))
	var occupied := have_to + (int(job.left) * int(job.unit) - int(job.get("delivered", 0)) if matches else 0)
	var have_gold := int(_snapshot.get("gold", 0))
	var discount := float(_forge.get("genzo", {}).get("discount", 0.0))
	var options := GameCatalogView.FORGE_SMELT_BATCH_OPTIONS
	var max_selected := _smelt_batch_index == options.size()
	var batches := GameCatalogView.forge_max_smelt_batches(ratio, discount, have_from, have_gold, occupied) if max_selected else int(options[_smelt_batch_index])
	if _smelt_custom_quantity >= 0:
		batches = _smelt_custom_quantity
	var quote := GameCatalogView.forge_smelt_batch_quote(ratio, batches, discount)
	var in_amt := int(quote.input)
	var out_amt := int(quote.output)
	var gold_need := int(quote.gold)
	var required := GameCatalogView.forge_smelt_batch_quote(ratio, 1, discount) if batches == 0 else quote
	var can_smelt := batches > 0 and have_from >= in_amt and have_gold >= gold_need and out_amt <= GameCatalogView.forge_smelt_output_room(occupied)
	var output_full := int(required.output) > GameCatalogView.forge_smelt_output_room(occupied)
	var reason := CopyCatalog.action_reason(&"forge.smelt_output_full") if output_full else ""
	if _smelt_custom_quantity == 0:
		reason = GameText.interface("trade.quantity_invalid")

	var base_seconds := maxi(1, int(_forge.get("batch_seconds", 12)))
	if not job.is_empty() and not matches:
		can_smelt = false
		reason = GameText.forge_ui("smelt.mismatch") % [Glossary.resource_name(job.from), Glossary.resource_name(job.target)] if job.has("from") else CopyCatalog.action_reason(&"forge.busy")
	elif can_smelt:
		reason = GameText.forge_ui("smelt.duration") % [base_seconds, base_seconds * out_amt]
	smelt_table.present_state({
		"from_mat": _smelt_from,
		"to_mat": _to_mat_safe(),
		"in_amt": in_amt,
		"out_amt": out_amt,
		"have_from": have_from,
		"have_to": have_to,
		"have_gold": have_gold,
		"req_in": int(required.input),
		"req_gold": int(required.gold),
		"can_smelt": can_smelt,
		"batch_index": -1 if _smelt_custom_quantity >= 0 else _smelt_batch_index,
		"smelt_level": int(_forge.get("smelt_level", 0)),
		"unit_in": int(ratio.input),
		"unit_out": int(ratio.output),
		"materials": mats,
		"reason": reason,
		"batch_seconds": base_seconds,
		"job": job,
	})
	inscription_costs = smelt_table.get_cost_row()
	ledge_cost = smelt_table.get_output_label()
	primary_seal_btn = smelt_table.get_primary_control()
	_primary_callback = func():
		if not can_smelt:
			sound_requested.emit("locked_thud")
			return
		smelt_table.fire_smelt_fx()
		_emit_forge("forge_smelt", "%s@%s@%d" % [_smelt_from, _smelt_to, batches], "smelt", "")


func _to_mat_safe() -> String:
	return _smelt_to


func _present_anvil_table() -> void:
	var unlocks: Dictionary = _forge.get("unlocks", {})
	if not bool(unlocks.get("inscriptions", false)):
		anvil_table.visible = true
		anvil_table.modulate = Color(0.55, 0.50, 0.46, 1.0)
		_show_locked_overlay(GameText.forge_ui("forge_page.fill_inscriptions_bench") % int(unlocks.get("inscriptions_camp", 2)), CopyCatalog.FORGE["locked_inscriptions"])
		return
	anvil_table.modulate = Color.WHITE
	anvil_table.visible = true

	var rack: Array = _forge.get("rack", [])
	if rack.is_empty():
		_ins_tab = 1

	var selected_item: Dictionary = {}
	var selected_rec: Dictionary = {}
	var costs: Dictionary = {}
	var stock: Dictionary = _forge.get("materials", {}).duplicate()
	stock["gold"] = int(_snapshot.get("gold", 0))
	var can_strike := false
	var can_salvage := false
	var salvage_armed := false
	var strike_label := ""
	var reason := ""
	var can_sand := false

	if _ins_tab == 1:
		var recipes: Array = _forge.get("recipes", [])
		for r in recipes:
			if String(r.id) == _selected_recipe_id:
				selected_rec = r
				break
		if selected_rec.is_empty() and not recipes.is_empty():
			selected_rec = recipes[0]
			_selected_recipe_id = String(selected_rec.id)
		if not selected_rec.is_empty():
			var offer: Dictionary = selected_rec.action
			var rid := String(selected_rec.id)
			can_strike = bool(offer.get("ok", false))
			strike_label = Glossary.verb("inscribe")
			costs = {"gold": selected_rec.cost.get("gold", 0)}
			costs.merge(selected_rec.cost.get("mats", {}))
			reason = String(offer.get("reason", "")) if not String(offer.get("code", "")).is_empty() else ""
			can_sand = true
			_primary_callback = func():
				if not can_strike:
					sound_requested.emit("locked_thud")
					return
				_ins_tab = 0
				_select_newest_ins = true
				var q_note := GameText.forge_ui("forge_page.quench_refund_note") if bool(_forge.get("quench_weather", false)) else ""
				anvil_table.fire_hammer_fx(GameText.forge_ui("forge_page.fill_inscription_craft_mode"), q_note)
				_emit_forge("forge_craft_inscription", rid, "inscriptions", "")
	else:
		if _select_newest_ins and not rack.is_empty():
			var newest_uid := -1
			for item in rack:
				var u := int(item.uid)
				if u > newest_uid:
					newest_uid = u
			if newest_uid >= 0:
				_selected_ins_uid = newest_uid
			_select_newest_ins = false
		for item in rack:
			if int(item.uid) == _selected_ins_uid:
				selected_item = item
				break
		if selected_item.is_empty() and not rack.is_empty():
			selected_item = rack[0]
			_selected_ins_uid = int(selected_item.uid)
		if not selected_item.is_empty():
			var cur_uid := int(selected_item.uid)
			var tier_val := int(selected_item.tier)
			var t_offer: Dictionary = selected_item.get("upgrade_action", {"ok": false, "reason": ""})
			var roman := ["Ⅰ", "Ⅱ", "Ⅲ"]
			if tier_val >= GameCatalogView.FORGE_MAX_INSCRIPTION_TIER:
				can_strike = false
				strike_label = GameText.forge_ui("forge_page.fill_inscription_rack_mode_4")
			else:
				can_strike = bool(t_offer.get("ok", false))
				strike_label = CopyFormat.meta(Glossary.verb("refine"), roman[clampi(tier_val, 0, 2)])
				var next_c: Dictionary = selected_item.get("next_cost", {})
				costs = {"gold": next_c.get("gold", 0)}
				costs.merge(next_c.get("mats", {}))
				reason = String(t_offer.get("reason", "")) if not String(t_offer.get("code", "")).is_empty() else ""
				can_sand = true
				_primary_callback = func():
					if not can_strike:
						sound_requested.emit("locked_thud")
						return
					anvil_table.fire_hammer_fx(GameText.forge_ui("forge_page.fill_inscription_rack_mode_5"), strike_label)
					_emit_forge("forge_upgrade_inscription", str(cur_uid), "inscriptions", "")
			var s_offer: Dictionary = selected_item.salvage_action
			can_salvage = bool(s_offer.ok)
			salvage_armed = (_salvage_armed_uid == cur_uid and can_salvage)

	var bag_d: Dictionary = _snapshot.get("bag", {})
	var temper_ready := int((bag_d.get("charms", {}) as Dictionary).get("temper_ready", 0))
	var sand_qty := 0
	for s_raw in bag_d.get("slots", []):
		if s_raw is Dictionary and String(s_raw.get("kind", "")) == "item" and String(s_raw.get("id", "")) == "temper_sand":
			sand_qty = int(s_raw.get("qty", 0))
			break

	anvil_table.present_state({
		"craft_mode": _ins_tab == 1,
		"rack": rack,
		"rack_cap": int(_forge.get("rack_cap", GameCatalogView.FORGE_MAX_INSCRIPTIONS)),
		"recipes": _forge.get("recipes", []),
		"equip_targets": _forge.get("equip_targets", []),
		"selected_uid": _selected_ins_uid,
		"selected_recipe_id": _selected_recipe_id,
		"selected_item": selected_item,
		"selected_recipe": selected_rec,
		"can_strike": can_strike,
		"can_salvage": can_salvage,
		"salvage_armed": salvage_armed,
		"strike_label": strike_label,
		"costs": costs,
		"stock": stock,
		"reason": reason,
		"temper_ready": temper_ready,
		"sand_qty": sand_qty,
		"can_sand": can_sand,
		"quench_weather": bool(_forge.get("quench_weather", false)),
	})
	inscription_costs = anvil_table.get_cost_row()
	primary_seal_btn = anvil_table.get_primary_control()
	salvage_btn = anvil_table.get_salvage_control()


func _on_salvage_pressed() -> void:
	if _selected_ins_uid < 0:
		return
	if _salvage_armed_uid == _selected_ins_uid:
		var uid := _selected_ins_uid
		_salvage_armed_uid = -1
		_salvage_timer = 0.0
		anvil_table.fire_salvage_fx()
		_emit_forge("forge_salvage_inscription", str(uid), "smelt", "hearth_crackle")
	else:
		_salvage_armed_uid = _selected_ins_uid
		_salvage_timer = 2.6
		set_process(true)
		sound_requested.emit("wood")
		_rebuild_folio()


func _present_scroll_table() -> void:
	var unlocks: Dictionary = _forge.get("unlocks", {})
	if not bool(unlocks.get("doctrines", false)):
		scroll_table.visible = true
		scroll_table.modulate = Color(0.55, 0.50, 0.46, 1.0)
		_show_locked_overlay(GameText.forge_ui("forge_page.fill_doctrines_scroll") % int(unlocks.get("doctrines_camp", 3)), CopyCatalog.FORGE["locked_doctrines"])
		return
	scroll_table.modulate = Color.WHITE
	scroll_table.visible = true

	var docs: Array = _forge.get("doctrines", [])
	var selected_doc: Dictionary = {}
	for d in docs:
		if String(d.id) == _selected_doctrine_id:
			selected_doc = d
			break
	if selected_doc.is_empty() and not docs.is_empty():
		selected_doc = docs[0]
		_selected_doctrine_id = String(selected_doc.id)

	var costs: Dictionary = {}
	var stock: Dictionary = _forge.get("materials", {}).duplicate()
	stock["gold"] = int(_snapshot.get("gold", 0))
	var can_research := false
	var stamp_label := GameText.forge_ui("forge_page.fill_doctrines_scroll_2")
	var reason := ""

	if not selected_doc.is_empty():
		var s_lv := int(selected_doc.level)
		var s_max := int(selected_doc.max_level)
		if s_lv < s_max:
			var offer: Dictionary = selected_doc.action
			var did := String(selected_doc.id)
			can_research = bool(offer.ok)
			stamp_label = "%s %s" % [Glossary.verb("research"), CopyFormat.level(s_lv + 1)]
			costs = {"gold": selected_doc.cost.get("gold", 0)}
			costs.merge(selected_doc.cost.get("mats", {}))
			reason = String(offer.get("reason", "")) if not String(offer.get("code", "")).is_empty() else ""
			_primary_callback = func():
				if not can_research:
					sound_requested.emit("locked_thud")
					return
				scroll_table.fire_stamp_fx()
				_emit_forge("forge_research", did, "doctrines", "")

	scroll_table.present_state({
		"docs": docs,
		"selected_id": _selected_doctrine_id,
		"can_research": can_research,
		"stamp_label": stamp_label,
		"costs": costs,
		"stock": stock,
		"reason": reason,
	})
	inscription_costs = scroll_table.get_cost_row()
	primary_seal_btn = scroll_table.get_primary_control()


func _present_cauldron_table() -> void:
	cauldron_table.visible = true
	var oils: Array = _forge.get("oils", [])
	var selected_oil: Dictionary = {}
	for o in oils:
		if String(o.id) == _selected_oil_id:
			selected_oil = o
			break
	if selected_oil.is_empty() and not oils.is_empty():
		selected_oil = oils[0]
		_selected_oil_id = String(selected_oil.id)

	var costs: Dictionary = {}
	var stock: Dictionary = _forge.get("materials", {}).duplicate()
	stock["gold"] = int(_snapshot.get("gold", 0))
	var can_brew := false
	var reason := ""
	if not selected_oil.is_empty():
		var brew_offer: Dictionary = selected_oil.brew_action
		var oid := String(selected_oil.id)
		can_brew = bool(brew_offer.ok)
		costs = {"gold": selected_oil.cost.get("gold", 0)}
		costs.merge(selected_oil.cost.get("mats", {}))
		reason = String(brew_offer.get("reason", "")) if not String(brew_offer.get("code", "")).is_empty() else ""
		_primary_callback = func():
			if not can_brew:
				sound_requested.emit("locked_thud")
				return
			cauldron_table.fire_brew_fx()
			_emit_forge("forge_brew_oil", oid, "oils", "")

	cauldron_table.present_state({
		"oils": oils,
		"team_oils": _forge.get("team_oils", []),
		"selected_id": _selected_oil_id,
		"selected_oil": selected_oil,
		"can_brew": can_brew,
		"costs": costs,
		"stock": stock,
		"reason": reason,
	})
	inscription_costs = cauldron_table.get_cost_row()
	primary_seal_btn = cauldron_table.get_primary_control()


func _show_locked_overlay(heading: String, detail: String) -> void:
	UI.set_copy(locked_title_lbl, heading)
	UI.set_copy(locked_desc_lbl, detail)
	if locked_backdrop != null:
		locked_backdrop.visible = true
	locked_overlay.visible = true
	primary_seal_btn = locked_expand_btn
	_primary_callback = func(): camp_expand_requested.emit()


## ── 源藏漆木小茶托（复用 CampNpcQuickMenu）───────────────────────────────────
func _genzo_perk_badge() -> String:
	var g: Dictionary = _forge.get("genzo", {})
	var disc := int(g.get("discount_pct", 0))
	if disc > 0:
		return GameText.forge_ui("forge_page.genzo_perk_badge") % disc
	return GameText.forge_ui("forge_page.genzo_perk_badge_2")


func _open_genzo_card() -> void:
	if quick_menu == null:
		return
	sound_requested.emit("anvil_tink")
	var anchor: Vector2 = stage.genzo_anchor_pos() if stage != null else Vector2(560.0, 420.0)
	if stage != null:
		stage.set_quick_menu_open(true)
	quick_menu.open_near(anchor, _snapshot, GameCatalogView.FORGE_GENZO_NPC_ID, "forge", _env, _daylight, _genzo_perk_badge())


func _close_genzo_card() -> void:
	if quick_menu != null:
		quick_menu.close_menu()
	if stage != null:
		stage.set_quick_menu_open(false)


func snapshot_domains() -> Array[String]:
	return ["common", "forge", "bag", "neighbors"]


func present_snapshot(snapshot: Dictionary, _context: Dictionary) -> void:
	render(snapshot)


func handle_shortcut(event: InputEventKey, viewport: Viewport) -> bool:
	var focus_owner := viewport.gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return false
	if quick_menu != null and quick_menu.is_open:
		return false
	if _has_blocking_overlay():
		return false
	var kc := event.keycode
	var step := InputActions.tab_step(event)
	if step != 0:
		return step_station(step)
	if kc in [KEY_ENTER, KEY_KP_ENTER] and not (focus_owner is BaseButton):
		return handle_confirm()
	return false
