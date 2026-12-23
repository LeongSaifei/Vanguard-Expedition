extends Control
## 行囊（俯视旅人案几与敞开桐木百宝箱 · 1120 × 700 固定无顶栏画布）。
## 全幅实木案面实时联动营地昼夜窗光、雨雪窗影与案角黄铜旅灯；
## 左侧为敞开的桐木榫卯百宝箱（箱缘 7 枚嵌入式木刻隔层签 + 滑轨切层 + 6 列锦缎多宝格）；
## 右侧为实木案头操作台：微型床之间木架 / 三股丝绦挂扣 + 染布鉴物绒垫（黄铜锁扣 / 竹筹 / 直接点物触发仪式）
## + 极简翻角手抄折笺（正面 2~3 行，右下翘角翻背看详注）+ 案角四器（朱砂圆印 / 外域木札 / 拴绳钱囊 / 万屋铜铃）。
## 支持物理拿起拖拽（拖向床之间、丝绦、绒垫、钱囊或目标木牌）与单击/快捷键无障碍双轨操作。

const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const UIMotion = preload("res://scripts/views/shared/rendering/ui_motion.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const CampNpcs = preload("res://scripts/contracts/camp_npc_catalog_view.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const CraftButtons = preload("res://scripts/views/camp/halls/camp_craft_buttons.gd")
const ForgeButtons = preload("res://scripts/views/forge/forge_craft_buttons.gd")
const BagDeskChrome = preload("res://scripts/views/shop_bag/bag_desk_chrome.gd")
const BagSlotControls = preload("res://scripts/views/shop_bag/bag_slot_controls.gd")
const BagSceneDioramas = preload("res://scripts/views/shop_bag/bag_scene_dioramas.gd")

const WALNUT_TEX: Texture2D = preload("res://assets/ui/textures/walnut_grain.png")
const DESK_SHADER: Shader = preload("res://assets/shop/shaders/bag_desk.gdshader")
const DRAG_THRESHOLD_PX := 7.0

signal bag_action_requested(action: String, payload: String)
signal shop_requested(tab: String)
signal forge_requested(station: String)
signal expedition_requested()
signal camp_lobby_requested()
signal neighbor_visit_requested(npc_id: String)
signal item_codex_requested(item_id: String)
signal sound_requested(kind: String)

var motion_enabled := true
var active_category := "all"
var selected_key := ""
var _selected_hero_id := ""
var _selected_npc_id := ""
var _use_batch := 1
var _sell_armed_key := ""
var _sell_armed_qty := 0
var _sell_armed_unit := 0
var _sell_timer := 0.0
var _primary_cb: Callable = Callable()
var _live_weather_cat := "sunny"
var _live_weather_title := GameText.shop_bag_ui("bag_page.live_weather_title")

# Live camp environment state driving the desk GPU lighting shader
var _daylight := Vector3(0.05, 0.08, 0.16)
var _season := 0
var _rain_rate := 0.0
var _snow_rate := 0.0
var _shader_time := 0.0

var _snapshot: Dictionary = {}
var _bag: Dictionary = {}
var _filtered_slots: Array[Dictionary] = []

# Public / contract-visible nodes
var desk_backdrop: TextureRect
var desk_mat: ShaderMaterial
var cat_buttons: Dictionary = {}
var chest_body: PanelContainer
var grid_host: VBoxContainer
var grid_container: GridContainer
var empty_box: VBoxContainer
var empty_lbl: Label
var empty_go: Button
var curio_display_bar: BagSceneDioramas.TokonomaAlcoveStage
var curio_bonus_lbl: Label
var keepsake_equip_bar: BagSceneDioramas.KeepsakeObiStage
var keepsake_bonus_lbl: Label
var ambient_strip: BagSceneDioramas.DeskStillLifeStage
var lamp_prop: BagDeskChrome.TravelerLampProp
var appraisal_mat: BagDeskChrome.AppraisalMatProp
var lock_item_btn: BagDeskChrome.BrassLockClasp
var codex_jump_btn: Button
var batch_bar: HBoxContainer
var flip_slip: BagDeskChrome.FlipWashiSlip
var washi_body: VBoxContainer
var washi_back: VBoxContainer
var primary_seal_btn: BagDeskChrome.MiniHankoSealButton
var context_pass_btn: BagDeskChrome.WoodPassToken
var quick_sell_btn: BagDeskChrome.DrawstringPouchProp
var clear_dups_btn: Button
var sort_btn: Button
var reply_slip: BagDeskChrome.RegiftReplySlip
var shop_bell_btn: BagDeskChrome.ShopBellProp
var sort_mode := 0 # 0=default, 1=displayable, 2=dups
var _neighbors_expanded := false
var _clear_dups_armed_cat := ""
var light_veil: Control
var stamp_fx: ShopCraftChrome.HankoStampFx
var ritual_fx: BagDeskChrome.BagRitualFx
var drag_ghost: BagDeskChrome.BagDragGhost

# Tactile drag-and-drop state
var _press_slot: Dictionary = {}
var _press_cell: ShopCraftChrome.PaulowniaCubbyCell = null
var _press_origin := Vector2.ZERO
var _dragging := false
var _drag_slot: Dictionary = {}
var _drag_out_kind := "" # "curio" | "keepsake" | ""
var _drag_out_id := ""
var _drag_drop_targets: Array[Dictionary] = [] # [{node, callback}]
var _veil_clock := MotionGuard.RedrawClock.new()
var _curio_resonance_pairs: Array[Vector2i] = []


func _ready() -> void:
	clip_contents = true
	_build_ui()
	MotionGuard.bind(self, _sync_motion_process)
	_sync_motion_process()


func _sync_motion_process() -> void:
	var need_shader := motion_enabled and MotionGuard.visible(self)
	var need_timer := _sell_timer > 0.0
	set_process(need_shader or need_timer)
	_push_shader_uniforms()


func _build_ui() -> void:
	# ── 0. Full-bleed Top-Down Traveler's Wooden Desk Backdrop (GPU Lighting Shader) ──
	desk_backdrop = TextureRect.new()
	desk_backdrop.name = "DeskBackdrop"
	desk_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk_backdrop.texture = WALNUT_TEX
	desk_backdrop.stretch_mode = TextureRect.STRETCH_TILE
	desk_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_mat = ShaderMaterial.new()
	desk_mat.shader = DESK_SHADER
	desk_backdrop.material = desk_mat
	add_child(desk_backdrop)

	# ── 1. Main Two-Column Tabletop Composition (1120 × 700, zero top dashboard bar!) ──
	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 20)
	outer.add_theme_constant_override("margin_right", 20)
	outer.add_theme_constant_override("margin_top", 14)
	outer.add_theme_constant_override("margin_bottom", 16)
	add_child(outer)

	var desk_split := HBoxContainer.new()
	desk_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(desk_split, 20)
	outer.add_child(desk_split)

	# ── LEFT COLUMN: Open Mortise-and-Tenon Paulownia Travel Chest (~630px) ───────────
	var chest_col := VBoxContainer.new()
	chest_col.name = "PaulowniaChest"
	chest_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chest_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(chest_col, 0)
	desk_split.add_child(chest_col)

	# Carved Wooden Drawer Divider Tabs tucked directly into the chest's top lip
	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 10)
	tab_margin.add_theme_constant_override("margin_right", 10)
	chest_col.add_child(tab_margin)

	var cat_row := HBoxContainer.new()
	cat_row.name = "CategoryBar"
	cat_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(cat_row, 3)
	for cat_id: String in GameCatalogView.BAG_CATEGORY_ORDER:
		var btn := BagDeskChrome.ChestDrawerTab.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_copy(btn, String(GameCatalogView.BAG_CATEGORY_LABELS[cat_id]))
		btn.is_active = (cat_id == active_category)
		btn.motion_enabled = motion_enabled
		var cid := cat_id
		btn.pressed.connect(func(): _select_category(cid))
		cat_buttons[cat_id] = btn
		cat_row.add_child(btn)
	tab_margin.add_child(cat_row)

	var chest_wrap := Control.new()
	chest_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chest_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chest_col.add_child(chest_wrap)

	# Open Paulownia Chest Interior Body (thick carved cedar rim + antique brass clasps)
	chest_body = PanelContainer.new()
	chest_body.name = "ChestInterior"
	chest_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	chest_body.mouse_filter = Control.MOUSE_FILTER_PASS
	var chest_sb := UI.flat_box({
		"bg_color": Color("1e140d"),
		"shadow_color": Color(0.03, 0.015, 0.01, 0.56),
		"shadow_size": 12,
		"shadow_offset": Vector2(0, 5),
		"content_margin_left": 14,
		"content_margin_right": 14,
		"content_margin_top": 14,
		"content_margin_bottom": 16,
	})
	UI.set_panel_style(chest_body, chest_sb)
	chest_body.draw.connect(_draw_chest_rim)
	chest_body.gui_input.connect(_on_chest_wood_input)
	chest_wrap.add_child(chest_body)

	var chest_tools := HBoxContainer.new()
	chest_tools.name = "ChestRimTools"
	chest_tools.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	chest_tools.offset_left = -240
	chest_tools.offset_right = -18
	chest_tools.offset_top = -25
	chest_tools.offset_bottom = -3
	chest_tools.alignment = BoxContainer.ALIGNMENT_END
	UI.set_spacing(chest_tools, 6)
	chest_tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chest_wrap.add_child(chest_tools)

	clear_dups_btn = Button.new()
	clear_dups_btn.name = "ClearDupsTag"
	clear_dups_btn.visible = false
	clear_dups_btn.pressed.connect(_on_clear_dups_pressed)
	chest_tools.add_child(clear_dups_btn)

	sort_btn = Button.new()
	sort_btn.name = "ChestSortChip"
	sort_btn.visible = false
	BagDeskChrome.style_sort_wood_chip(sort_btn)
	sort_btn.pressed.connect(_cycle_sort_mode)
	chest_tools.add_child(sort_btn)

	var scroll := ScrollContainer.new()
	scroll.name = "ChestScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	chest_body.add_child(scroll)

	grid_host = VBoxContainer.new()
	grid_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(grid_host, 10)
	scroll.add_child(grid_host)

	grid_container = GridContainer.new()
	grid_container.name = "CubbyGrid"
	grid_container.columns = 6
	grid_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_container.add_theme_constant_override("h_separation", 8)
	grid_container.add_theme_constant_override("v_separation", 8)
	grid_host.add_child(grid_container)

	empty_box = VBoxContainer.new()
	empty_box.visible = false
	empty_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty_box.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.set_spacing(empty_box, 10)
	var empty_spacer := Control.new()
	empty_spacer.custom_minimum_size = Vector2(0, 68)
	empty_box.add_child(empty_spacer)
	empty_lbl = Label.new()
	empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.set_copy(empty_lbl, CopyCatalog.BAG["empty_generic"])
	empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_lbl.add_theme_constant_override("line_spacing", 4)
	Typography.apply(empty_lbl, &"body")
	UI.set_ink(empty_lbl, Color("ccbca2"))
	empty_box.add_child(empty_lbl)
	empty_go = Button.new()
	UI.set_copy(empty_go, GameText.shop_bag_ui("bag_page.build_ui.empty_go_text"))
	empty_go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CraftButtons.style_wood_redirect(empty_go)
	empty_go.pressed.connect(func():
		sound_requested.emit("lucky_bell")
		shop_requested.emit("daily"))
	empty_box.add_child(empty_go)
	grid_host.add_child(empty_box)

	# ── RIGHT COLUMN: Living Physical Appraisal Desk (442px, real diorama stages!) ──
	var right_col := VBoxContainer.new()
	right_col.name = "AppraisalDesk"
	right_col.custom_minimum_size = Vector2(442, 0)
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.set_spacing(right_col, 8)
	desk_split.add_child(right_col)

	# 1. Top Desk Row: Miniature Physical Dioramas (Tokonoma Alcove / Woven Obi / Still Life) + Brass Lamp
	var top_desk_row := HBoxContainer.new()
	UI.set_spacing(top_desk_row, 8)
	right_col.add_child(top_desk_row)

	var shelf_host := VBoxContainer.new()
	shelf_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf_host.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_desk_row.add_child(shelf_host)

	_build_tokonoma_rack(shelf_host)
	_build_keepsake_silk_rack(shelf_host)
	_build_ambient_desk_strip(shelf_host)

	lamp_prop = BagDeskChrome.TravelerLampProp.new()
	lamp_prop.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lamp_prop.motion_enabled = motion_enabled
	lamp_prop.lamp_level_changed.connect(func(_lv: int, _pwr: float):
		sound_requested.emit("lamp_wick")
		_push_shader_uniforms())
	top_desk_row.add_child(lamp_prop)

	# 2. Unfolded Silk Fukusa Appraisal Mat with Mounted Brass Lock Clasp & Side Bamboo Tallies
	var mat_wrap := Control.new()
	mat_wrap.custom_minimum_size = Vector2(0, 144)
	mat_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_child(mat_wrap)

	appraisal_mat = BagDeskChrome.AppraisalMatProp.new()
	appraisal_mat.set_anchors_preset(Control.PRESET_FULL_RECT)
	appraisal_mat.empty_hint = GameText.shop_bag_ui("bag_page.desk.mat_empty_hint")
	appraisal_mat.drop_hint = GameText.shop_bag_ui("bag_page.desk.mat_drop_hint")
	appraisal_mat.motion_enabled = motion_enabled
	appraisal_mat.artifact_activated.connect(_on_mat_artifact_activated)
	mat_wrap.add_child(appraisal_mat)

	lock_item_btn = BagDeskChrome.BrassLockClasp.new()
	lock_item_btn.visible = false
	lock_item_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lock_item_btn.offset_left = -52
	lock_item_btn.offset_right = -14
	lock_item_btn.offset_top = 26
	lock_item_btn.offset_bottom = 62
	lock_item_btn.motion_enabled = motion_enabled
	lock_item_btn.pressed.connect(func():
		var cur_slot := _find_selected()
		var ckind := String(cur_slot.get("kind", ""))
		if not cur_slot.is_empty() and ckind in ["item", "fish"]:
			sound_requested.emit("brass_latch")
			bag_action_requested.emit("forage_toggle_lock_fish" if ckind == "fish" else "bag_toggle_lock", String(cur_slot.id)))
	mat_wrap.add_child(lock_item_btn)

	codex_jump_btn = BagDeskChrome.build_codex_jump_button(func():
		var cur_slot := _find_selected()
		if not cur_slot.is_empty():
			sound_requested.emit("paper")
			item_codex_requested.emit(String(cur_slot.get("icon_id", cur_slot.get("id", "")))))
	mat_wrap.add_child(codex_jump_btn)

	batch_bar = HBoxContainer.new()
	batch_bar.name = "BambooBatchBar"
	batch_bar.visible = false
	UI.set_spacing(batch_bar, 5)
	batch_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	batch_bar.offset_left = -104
	batch_bar.offset_right = -16
	batch_bar.offset_top = -34
	batch_bar.offset_bottom = -8
	batch_bar.alignment = BoxContainer.ALIGNMENT_END
	mat_wrap.add_child(batch_bar)

	# 3. Minimalist Hand-Copied Flip-Corner Washi Slip (front: 2~3 concise lines, back: full provenance)
	var slip_wrap := Control.new()
	slip_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slip_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slip_wrap.custom_minimum_size = Vector2(0, 128)
	right_col.add_child(slip_wrap)

	flip_slip = BagDeskChrome.FlipWashiSlip.new()
	flip_slip.set_anchors_preset(Control.PRESET_FULL_RECT)
	flip_slip.flip_label_back = GameText.shop_bag_ui("bag_page.desk.slip_flip_back")
	flip_slip.flip_label_front = GameText.shop_bag_ui("bag_page.desk.slip_flip_front")
	flip_slip.motion_enabled = motion_enabled
	flip_slip.flipped_changed.connect(func(_is_back: bool):
		sound_requested.emit("page_flip"))
	washi_body = flip_slip.front_body
	washi_back = flip_slip.back_body
	slip_wrap.add_child(flip_slip)

	reply_slip = BagDeskChrome.RegiftReplySlip.new()
	reply_slip.motion_enabled = motion_enabled
	reply_slip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	reply_slip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	reply_slip.offset_left = 10
	reply_slip.offset_right = -10
	reply_slip.offset_top = -36
	reply_slip.offset_bottom = -36
	slip_wrap.add_child(reply_slip)

	# 4. Bottom Desk Prop Row (Hanko Seal + On-demand Wooden Pass + Drawstring Coin Pouch + Shop Bell)
	var prop_row := HBoxContainer.new()
	prop_row.name = "DeskPropRow"
	prop_row.custom_minimum_size = Vector2(0, 54)
	UI.set_spacing(prop_row, 8)
	prop_row.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_child(prop_row)

	primary_seal_btn = BagDeskChrome.MiniHankoSealButton.new()
	primary_seal_btn.motion_enabled = motion_enabled
	primary_seal_btn.pressed.connect(func():
		if _primary_cb.is_valid():
			_primary_cb.call())
	prop_row.add_child(primary_seal_btn)

	context_pass_btn = BagDeskChrome.WoodPassToken.new()
	context_pass_btn.visible = false
	context_pass_btn.motion_enabled = motion_enabled
	prop_row.add_child(context_pass_btn)

	var prop_spacer := Control.new()
	prop_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prop_row.add_child(prop_spacer)

	quick_sell_btn = BagDeskChrome.DrawstringPouchProp.new()
	quick_sell_btn.visible = false
	quick_sell_btn.idle_label = GameText.shop_bag_ui("bag_page.desk.pouch_idle")
	quick_sell_btn.drop_hint = GameText.shop_bag_ui("bag_page.desk.pouch_drop_hint")
	quick_sell_btn.motion_enabled = motion_enabled
	quick_sell_btn.pressed.connect(_on_quick_sell_pressed)
	prop_row.add_child(quick_sell_btn)

	shop_bell_btn = BagDeskChrome.ShopBellProp.new()
	shop_bell_btn.tag_text = GameText.shop_bag_ui("bag_page.desk.shop_bell_tag")
	shop_bell_btn.motion_enabled = motion_enabled
	shop_bell_btn.pressed.connect(func():
		shop_bell_btn.ring()
		sound_requested.emit("lucky_bell")
		shop_requested.emit("daily"))
	prop_row.add_child(shop_bell_btn)

	# ── 5. Full-Page Top Overlays: Atmospheric Light Veil + Ritual Particles + Hanko Stamp + Drag Ghost ──
	light_veil = Control.new()
	light_veil.name = "DeskLightVeil"
	light_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	light_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	light_veil.draw.connect(_draw_light_veil)
	add_child(light_veil)

	ritual_fx = BagDeskChrome.BagRitualFx.new()
	ritual_fx.motion_enabled = motion_enabled
	add_child(ritual_fx)

	stamp_fx = ShopCraftChrome.HankoStampFx.new()
	stamp_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	stamp_fx.motion_enabled = motion_enabled
	mat_wrap.add_child(stamp_fx)

	drag_ghost = BagDeskChrome.BagDragGhost.new()
	add_child(drag_ghost)


func _build_tokonoma_rack(parent: Control) -> void:
	curio_display_bar = BagSceneDioramas.TokonomaAlcoveStage.new()
	curio_display_bar.title_text = GameText.shop_bag_ui("bag_page.build_ui.cdb_h_text")
	curio_display_bar.drop_hint = GameText.shop_bag_ui("bag_page.desk.tokonoma_drop_hint")
	curio_display_bar.again_remove_hint = GameText.shop_bag_ui("bag_page.desk.tokonoma_again_remove")
	curio_display_bar.season_tag = GameText.shop_bag_ui("bag_page.desk.season_in_tag")
	curio_display_bar.motion_enabled = motion_enabled
	curio_bonus_lbl = curio_display_bar.curio_bonus_lbl
	curio_display_bar.curio_focused.connect(func(cid: String):
		sound_requested.emit("porcelain_tap")
		select_item_by_id(cid))
	curio_display_bar.curio_remove_requested.connect(func(cid: String):
		sound_requested.emit("wood")
		stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_24"))
		bag_action_requested.emit("bag_display_curio", cid))
	curio_display_bar.curio_place_requested.connect(func(slot_idx: int):
		_try_display_curio(_find_selected(), slot_idx))
	curio_display_bar.curio_hovered.connect(func(gpos: Vector2):
		if ritual_fx != null:
			ritual_fx.play_ritual("sparkle", _to_local(gpos)))
	curio_display_bar.curio_drag_out_started.connect(func(cid: String, tex: Texture2D, gpos: Vector2):
		_begin_diorama_drag_out("curio", cid, tex, gpos))
	parent.add_child(curio_display_bar)


func _build_keepsake_silk_rack(parent: Control) -> void:
	keepsake_equip_bar = BagSceneDioramas.KeepsakeObiStage.new()
	keepsake_equip_bar.title_text = GameText.shop_bag_ui("bag_page.build_ui.ksb_h_text")
	keepsake_equip_bar.drop_hint = GameText.shop_bag_ui("bag_page.desk.keepsake_drop_hint")
	keepsake_equip_bar.again_remove_hint = GameText.shop_bag_ui("bag_page.desk.keepsake_again_remove")
	keepsake_equip_bar.motion_enabled = motion_enabled
	keepsake_bonus_lbl = keepsake_equip_bar.keepsake_bonus_lbl
	keepsake_equip_bar.keepsake_focused.connect(func(kid: String):
		sound_requested.emit("silk_rustle")
		selected_key = "ks:" + kid
		_sell_armed_key = ""
		_reset_slip_overlays()
		_rebuild_grid()
		_rebuild_detail())
	keepsake_equip_bar.keepsake_remove_requested.connect(func(kid: String):
		sound_requested.emit("silk_rustle")
		stamp_fx.trigger(GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar"))
		bag_action_requested.emit("bag_equip_keepsake", kid))
	keepsake_equip_bar.keepsake_equip_requested.connect(func(slot_idx: int):
		var cur_sel := _find_selected()
		if not cur_sel.is_empty() and String(cur_sel.get("kind", "")) == "keepsake" and not bool(cur_sel.get("equipped", false)):
			sound_requested.emit("silk_rustle")
			ritual_fx.play_ritual("keepsake", _to_local(keepsake_equip_bar.slot_global_center(slot_idx)))
			stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_keepsake_controls_3"))
			bag_action_requested.emit("bag_equip_keepsake", String(cur_sel.id)))
	keepsake_equip_bar.keepsake_drag_out_started.connect(func(kid: String, tex: Texture2D, gpos: Vector2):
		_begin_diorama_drag_out("keepsake", kid, tex, gpos))
	parent.add_child(keepsake_equip_bar)


func _build_ambient_desk_strip(parent: Control) -> void:
	ambient_strip = BagSceneDioramas.DeskStillLifeStage.new()
	ambient_strip.title_text = GameText.shop_bag_ui("bag_page.desk.still_life_title")
	ambient_strip.quiet_text = GameText.shop_bag_ui("bag_page.desk.still_life_quiet")
	ambient_strip.motion_enabled = motion_enabled
	ambient_strip.charm_clicked.connect(func(cid: String):
		sound_requested.emit("wood")
		select_item_by_id(cid, "supplies"))
	parent.add_child(ambient_strip)


func _draw_chest_rim() -> void:
	BagDeskChrome.draw_chest_rim(chest_body, not empty_box.visible)


func _draw_light_veil() -> void:
	BagDeskChrome.draw_light_veil(light_veil, _daylight, _rain_rate, _snow_rate, lamp_prop.current_power() if lamp_prop != null else 1.0, _shader_time, motion_enabled)


func _on_chest_wood_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _dragging:
			# Subtle easter egg: tapping empty paulownia wood interior gives a hollow wood knock
			sound_requested.emit("wood")
			if ritual_fx != null:
				ritual_fx.play_ritual("sparkle", get_local_mouse_position())


func _desk_dioramas() -> Array:
	var list: Array = []
	for d in [curio_display_bar, keepsake_equip_bar, ambient_strip]:
		if d != null:
			list.append(d)
	return list


func _desk_env_dict() -> Dictionary:
	return {
		"season": _season,
		"daylight": _daylight,
		"rain_rate": _rain_rate,
		"snow_rate": _snow_rate,
		"lamp_power": lamp_prop.current_power() if lamp_prop != null else 1.0,
		"occasion_id": String((_snapshot.get("camp_hub", {}) as Dictionary).get("occasion_id", "")),
	}


func _motion_widgets() -> Array:
	var list: Array = []
	for btn in cat_buttons.values():
		if btn != null:
			list.append(btn)
	for w in [lamp_prop, curio_display_bar, keepsake_equip_bar, ambient_strip, appraisal_mat, lock_item_btn, flip_slip, reply_slip, primary_seal_btn, context_pass_btn, quick_sell_btn, shop_bell_btn, stamp_fx, ritual_fx]:
		if w != null:
			list.append(w)
	return list


func _push_shader_uniforms() -> void:
	var env := _desk_env_dict()
	if desk_mat != null:
		desk_mat.set_shader_parameter("dusk_weight", clampf(_daylight.y, 0.0, 1.0))
		desk_mat.set_shader_parameter("night_weight", clampf(_daylight.z, 0.0, 1.0))
		desk_mat.set_shader_parameter("rain_weight", clampf(_rain_rate, 0.0, 1.0))
		desk_mat.set_shader_parameter("snow_weight", clampf(_snow_rate, 0.0, 1.0))
		desk_mat.set_shader_parameter("season_idx", float(_season))
		desk_mat.set_shader_parameter("lamp_power", float(env.lamp_power))
	for d in _desk_dioramas():
		d.apply_desk_env(env)
	if light_veil != null:
		light_veil.queue_redraw()


func render(snapshot: Dictionary) -> void:
	present(snapshot)


func present(snapshot: Dictionary) -> void:
	var refresh_grid: bool = _snapshot.is_empty() or _bag != snapshot.get("bag", {})
	_snapshot = snapshot
	_bag = snapshot.get("bag", {})
	_refresh_categories()
	if refresh_grid:
		_rebuild_grid()
	_rebuild_detail()
	_refresh_ambient_desk_strip()
	if _dragging:
		_update_drag_highlights(get_local_mouse_position())


func reset_session() -> void:
	_cancel_drag()
	_snapshot = {}
	UIMotion.kill_tween(self, &"bag_drawer_slide")
	UIMotion.kill_tween(self, &"bag_sand_flip")
	active_category = "all"
	selected_key = ""
	_selected_hero_id = ""
	_selected_npc_id = ""
	_use_batch = 1
	_sell_armed_key = ""
	_sell_armed_qty = 0
	_sell_armed_unit = 0
	_clear_dups_armed_cat = ""
	_neighbors_expanded = false
	sort_mode = 0
	_sell_timer = 0.0
	_reset_slip_overlays()
	_sync_motion_process()


func _reset_slip_overlays() -> void:
	if flip_slip != null:
		flip_slip.reset_to_front()
	if reply_slip != null:
		reply_slip.dismiss()


func finish_session_reset(snapshot: Dictionary) -> void:
	present(snapshot)


func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	for w in _motion_widgets():
		w.motion_enabled = enabled
	_sync_motion_process()
	_rebuild_grid()


func apply_environment_context(env: Dictionary) -> void:
	if env.has("daylight") and env.daylight is Vector3:
		_daylight = env.daylight
	if env.has("season"):
		_season = int(env.season)
	if env.has("rain_rate"):
		_rain_rate = float(env.rain_rate)
	if env.has("snow_rate"):
		_snow_rate = float(env.snow_rate)
	_push_shader_uniforms()
	set_live_weather(String(env.get("weather_category", "sunny")), String(env.get("weather_label", "")))


func set_live_weather(weather_cat: String, weather_title := "") -> void:
	var category := weather_cat.strip_edges().to_lower()
	if category.is_empty():
		category = "sunny"
	var title := _live_weather_title if weather_title.is_empty() else weather_title
	if category == _live_weather_cat and title == _live_weather_title:
		return
	_live_weather_cat = category
	_live_weather_title = title
	_refresh_ambient_desk_strip()
	if is_visible_in_tree() and not _snapshot.is_empty():
		_rebuild_detail()


func select_item_by_id(item_id: String, category := "") -> void:
	var iid := item_id.strip_edges()
	if iid.is_empty():
		return
	var is_ks := iid.begins_with("ks_") and not CampNpcs.Keepsakes.keepsake_of_id(iid).is_empty()
	var resolved := BagDeskChrome.resolve_slot_by_item_id(_bag.get("slots", []), iid, category)
	var target_cat := String(resolved.get("category", ""))
	var resolved_key := String(resolved.get("key", ("ks:" if is_ks else "item:") + iid))
	if target_cat.is_empty():
		if is_ks:
			target_cat = "keepsakes"
			resolved_key = "ks:" + iid
		else:
			var idef := GameCatalogView.bag_item_def(iid)
			target_cat = String(idef.get("category", "all")) if not idef.is_empty() else "all"
	if not GameCatalogView.BAG_CATEGORY_ORDER.has(target_cat):
		target_cat = "all"
	active_category = target_cat
	selected_key = resolved_key
	_sell_armed_key = ""
	_clear_dups_armed_cat = ""
	_neighbors_expanded = false
	_use_batch = 1
	_reset_slip_overlays()
	_refresh_categories()
	_rebuild_grid()
	_rebuild_detail()
	var slot := _find_selected()
	if not slot.is_empty() and bool(slot.get("unseen", false)):
		bag_action_requested.emit("bag_mark_seen", iid)


func show_action_reply(npc_id: String, line: String, _relation := "") -> void:
	if reply_slip == null or line.is_empty():
		return
	var npc := CampNpcs.npc_of(npc_id)
	var nname := String(npc.get("name", npc_id))
	reply_slip.show_reply(GameText.shop_bag_ui("bag_page.desk.reply_from_fmt") % nname, line)


func handle_escape() -> bool:
	if _dragging or not _drag_out_kind.is_empty():
		_cancel_drag()
		return true
	if not _sell_armed_key.is_empty() or not _clear_dups_armed_cat.is_empty():
		_sell_armed_key = ""
		_clear_dups_armed_cat = ""
		_sell_timer = 0.0
		_sync_motion_process()
		_rebuild_detail()
		return true
	if reply_slip != null and reply_slip.visible:
		reply_slip.dismiss(true)
		return true
	if flip_slip != null and flip_slip.is_back:
		flip_slip.toggle_flip()
		return true
	return false


func step_category(dir: int) -> void:
	var idx := GameCatalogView.BAG_CATEGORY_ORDER.find(active_category)
	if idx < 0:
		idx = 0
	var nxt := posmod(idx + dir, GameCatalogView.BAG_CATEGORY_ORDER.size())
	_select_category(String(GameCatalogView.BAG_CATEGORY_ORDER[nxt]), dir)


func _select_category(cat_id: String, slide_dir := 0) -> void:
	if active_category == cat_id:
		return
	var prev_idx := GameCatalogView.BAG_CATEGORY_ORDER.find(active_category)
	var next_idx := GameCatalogView.BAG_CATEGORY_ORDER.find(cat_id)
	var dir := slide_dir if slide_dir != 0 else (1 if next_idx > prev_idx else -1)
	active_category = cat_id
	_sell_armed_key = ""
	_clear_dups_armed_cat = ""
	_neighbors_expanded = false
	_use_batch = 1
	_reset_slip_overlays()
	sound_requested.emit("drawer_open")
	_refresh_categories()
	_rebuild_grid()
	_rebuild_detail()
	_refresh_ambient_desk_strip()
	_animate_drawer_slide(dir)


func _animate_drawer_slide(dir: int) -> void:
	if not motion_enabled or grid_container == null:
		return
	grid_container.position.x = float(dir) * 18.0
	grid_container.modulate.a = 0.72
	var tw := UIMotion.restart_tween(self, &"bag_drawer_slide").set_parallel(true)
	tw.tween_property(grid_container, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(grid_container, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	if motion_enabled and MotionGuard.visible(self):
		_shader_time += delta
		if light_veil != null and _veil_clock.step(delta):
			light_veil.queue_redraw()
	if _sell_timer > 0.0:
		_sell_timer -= delta
		if _sell_timer <= 0.0:
			_sell_armed_key = ""
			_clear_dups_armed_cat = ""
			_sync_motion_process()
			_rebuild_detail()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _press_slot.is_empty() and not _dragging and _drag_out_kind.is_empty():
		return
	if event is InputEventMouseMotion:
		var mpos := get_local_mouse_position()
		if not _drag_out_kind.is_empty():
			drag_ghost.update_pos(mpos)
			return
		if not _dragging:
			if mpos.distance_to(_press_origin) >= DRAG_THRESHOLD_PX:
				_begin_drag(_press_slot, mpos)
		if _dragging:
			drag_ghost.update_pos(mpos)
			_update_drag_highlights(mpos)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if not _drag_out_kind.is_empty():
				_finish_diorama_drag_out(get_local_mouse_position())
				return
			if _dragging:
				_finish_drag(get_local_mouse_position())
			_press_slot = {}
			_press_cell = null


func _unhandled_input(event: InputEvent) -> void:
	PageContract.route_standalone_shortcut(self, event)


func _material_sound_for(slot: Dictionary) -> String:
	return BagDeskChrome.material_sound_for(slot)


func _is_displayable_curio(slot: Dictionary) -> bool:
	return String(slot.get("kind", "")) == "item" and (bool(slot.get("can_display", false)) or String(slot.get("category", "")) == "curios" or GameCatalogView.bag_is_curio_id(String(slot.get("id", ""))))


func _try_display_curio(slot: Dictionary, slot_idx: int) -> void:
	if not _is_displayable_curio(slot) or bool(slot.get("displayed", false)):
		return
	var disp_ids: Array = _bag.get("displayed_curios", [])
	if disp_ids.size() >= int(_bag.get("curio_max_displayed", 3)):
		return
	sound_requested.emit("porcelain_tap")
	ritual_fx.play_ritual("curio", _to_local(curio_display_bar.slot_global_center(slot_idx)))
	stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_28"))
	bag_action_requested.emit("bag_display_curio", String(slot.id))


func _is_drag_curio() -> bool:
	return _is_displayable_curio(_drag_slot)


func _begin_drag(slot: Dictionary, local_pos: Vector2) -> void:
	_dragging = true
	_drag_slot = slot
	# Programmatic drags may start without a preceding gui_input on the cell.
	if not is_instance_valid(_press_cell):
		var index := _filtered_slots.find(slot)
		if index >= 0 and index < grid_container.get_child_count():
			_press_cell = grid_container.get_child(index)
	if _press_cell != null and is_instance_valid(_press_cell):
		_press_cell.is_lifted = true
		_press_cell.queue_redraw()
	# Focus the lifted item on the appraisal desk so contextual targets (slips/pouch/rack) appear immediately!
	var skey := String(slot.get("key", ""))
	if selected_key != skey:
		selected_key = skey
		_sell_armed_key = ""
		_use_batch = 1
		if flip_slip != null:
			flip_slip.reset_to_front()
		_rebuild_detail()
	var tex := UIIcons.texture_at(ItemIcons.id_for(String(slot.get("icon_id", "coin"))), 48)
	drag_ghost.start_drag(tex, local_pos)
	sound_requested.emit(_material_sound_for(slot))
	_refresh_curio_display_bar()
	_refresh_keepsake_equip_bar()
	_refresh_ambient_desk_strip()
	_update_drag_highlights(local_pos)


func _begin_diorama_drag_out(kind: String, item_id: String, tex: Texture2D, global_pos: Vector2) -> void:
	_drag_out_kind = kind
	_drag_out_id = item_id
	if kind == "curio" and curio_display_bar != null:
		curio_display_bar.set_lifted_id(item_id)
		sound_requested.emit("porcelain_tap")
	elif kind == "keepsake" and keepsake_equip_bar != null:
		keepsake_equip_bar.set_lifted_id(item_id)
		sound_requested.emit("silk_rustle")
	drag_ghost.start_drag(tex, _to_local(global_pos))


func _finish_diorama_drag_out(local_pos: Vector2) -> void:
	var kind := _drag_out_kind
	var iid := _drag_out_id
	var gp := get_global_transform() * local_pos
	_cancel_drag()
	if kind == "curio" and curio_display_bar != null and not curio_display_bar.get_global_rect().has_point(gp):
		sound_requested.emit("wood")
		stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_item_controls_24"))
		bag_action_requested.emit("bag_display_curio", iid)
	elif kind == "keepsake" and keepsake_equip_bar != null and not keepsake_equip_bar.get_global_rect().has_point(gp):
		sound_requested.emit("silk_rustle")
		stamp_fx.trigger(GameText.shop_bag_ui("bag_page.refresh_keepsake_equip_bar"))
		bag_action_requested.emit("bag_equip_keepsake", iid)


func _update_drag_highlights(local_pos: Vector2) -> void:
	var gp := get_global_transform() * local_pos
	var sellable := _quick_sell_quantity(_drag_slot) > 0
	var use_kind := String(_drag_slot.get("use_kind", ""))
	var target := String(_drag_slot.get("use_target", ""))
	var mat_can_use := String(_drag_slot.get("kind", "")) == "item" and target != "member" and target != "neighbor" and use_kind != "curio" and String(_drag_slot.get("use_blocked", "")).is_empty()
	if appraisal_mat != null:
		appraisal_mat.set_drop_highlight(mat_can_use and appraisal_mat.get_global_rect().has_point(gp))
	if quick_sell_btn != null:
		quick_sell_btn.set_drop_highlight(sellable and quick_sell_btn.visible and quick_sell_btn.get_global_rect().has_point(gp))
	if curio_display_bar != null and curio_display_bar.visible:
		curio_display_bar.set_drop_highlight(_is_drag_curio())
	if keepsake_equip_bar != null and keepsake_equip_bar.visible:
		keepsake_equip_bar.set_drop_highlight(String(_drag_slot.get("kind", "")) == "keepsake")


func _finish_drag(local_pos: Vector2) -> void:
	var slot := _drag_slot
	var gp := get_global_transform() * local_pos
	_cancel_drag()
	if slot.is_empty():
		return
	var iid := String(slot.get("id", ""))
	var kind := String(slot.get("kind", ""))

	# 1. Dropped onto Drawstring Coin Pouch -> arm or confirm quick consignment!
	if quick_sell_btn != null and quick_sell_btn.visible and quick_sell_btn.get_global_rect().has_point(gp):
		_on_quick_sell_pressed()
		return

	# 2. Curio or displayable trinket dropped onto Miniature Tokonoma Alcove -> display in Tokonoma!
	if _is_displayable_curio(slot) and curio_display_bar != null and curio_display_bar.visible and curio_display_bar.get_global_rect().has_point(gp):
		_try_display_curio(slot, (_bag.get("displayed_curios", []) as Array).size())
		return

	# 3. Keepsake dropped onto Woven Obi Silk Cord -> tie & equip!
	if kind == "keepsake" and keepsake_equip_bar != null and keepsake_equip_bar.visible and keepsake_equip_bar.get_global_rect().has_point(gp):
		if not bool(slot.get("equipped", false)):
			var eq_ids: Array = _bag.get("equipped_keepsakes", [])
			var max_eq := int(_bag.get("keepsake_max_equipped", 3))
			if eq_ids.size() < max_eq:
				sound_requested.emit("silk_rustle")
				keepsake_equip_bar.impulse_slot(eq_ids.size(), 2.8)
				ritual_fx.play_ritual("keepsake", _to_local(keepsake_equip_bar.slot_global_center(eq_ids.size())))
				stamp_fx.trigger(GameText.shop_bag_ui("bag_page.build_keepsake_controls_3"))
				bag_action_requested.emit("bag_equip_keepsake", iid)
		return

	# 4. Dropped directly onto a contextual wooden target slip (hero / neighbor / team banner)!
	for dt: Dictionary in _drag_drop_targets:
		var node: Control = dt.node
		if is_instance_valid(node) and node.is_visible_in_tree() and node.get_global_rect().has_point(gp):
			var cb: Callable = dt.callback
			if cb.is_valid():
				cb.call()
			return

	# 5. Dropped onto Appraisal Cloth Mat -> trigger direct item ritual!
	if appraisal_mat != null and appraisal_mat.get_global_rect().has_point(gp):
		_on_mat_artifact_activated()


func _cancel_drag() -> void:
	_dragging = false
	_drag_slot = {}
	_drag_out_kind = ""
	_drag_out_id = ""
	if _press_cell != null and is_instance_valid(_press_cell):
		_press_cell.is_lifted = false
		_press_cell.queue_redraw()
	_press_cell = null
	_press_slot = {}
	if drag_ghost != null:
		drag_ghost.end_drag()
	if appraisal_mat != null:
		appraisal_mat.set_drop_highlight(false)
	if quick_sell_btn != null:
		quick_sell_btn.set_drop_highlight(false)
	for d in _desk_dioramas():
		d.set_drop_highlight(false)
		d.set_lifted_id("")
	_refresh_curio_display_bar()
	_refresh_keepsake_equip_bar()
	_refresh_ambient_desk_strip()


func _on_mat_artifact_activated() -> void:
	var slot := _find_selected()
	if slot.is_empty():
		return
	var target := String(slot.get("use_target", ""))
	# For single-step supplies, curios, and keepsakes, clicking/dropping onto the resting artifact directly runs the primary ritual!
	if target != "member" and target != "neighbor" and _primary_cb.is_valid() and not primary_seal_btn.disabled:
		_primary_cb.call()
	else:
		sound_requested.emit(_material_sound_for(slot))
		if ritual_fx != null and appraisal_mat != null:
			ritual_fx.play_ritual("sparkle", _to_local(appraisal_mat.artifact_center_global()))


func _to_local(global_pt: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_pt


func _play_item_ritual(use_kind: String) -> void:
	var origin := _to_local(appraisal_mat.artifact_center_global()) if appraisal_mat != null else Vector2(860, 260)
	match use_kind:
		"camp_harvest", "seasonal_brew":
			sound_requested.emit("sand_pour")
			ritual_fx.play_ritual("sand", origin)
			_animate_sandglass_flip()
		"weather_pray":
			sound_requested.emit("incense_ignite")
			ritual_fx.play_ritual("incense", origin)
		"open_wood", "open_mats", "seasonal_hearth":
			sound_requested.emit("wood")
			ritual_fx.play_ritual("wood", origin)
		"charm_fortune", "charm_edict":
			sound_requested.emit("seal")
			ritual_fx.play_ritual("drum", origin)
		"recruit_lobby":
			sound_requested.emit("page_flip")
			ritual_fx.play_ritual("sparkle", origin)
		"gift_npc":
			sound_requested.emit("silk_rustle")
			ritual_fx.play_ritual("sparkle", origin)
		_:
			sound_requested.emit("seal")
			ritual_fx.play_ritual("sparkle", origin)


func _animate_sandglass_flip() -> void:
	if not motion_enabled or appraisal_mat == null:
		return
	appraisal_mat.flip_angle = 0.0
	var tw := UIMotion.restart_tween(self, &"bag_sand_flip")
	tw.tween_method(func(a: float):
		if is_instance_valid(appraisal_mat):
			appraisal_mat.flip_angle = a
			appraisal_mat.queue_redraw(), 0.0, PI, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		if is_instance_valid(appraisal_mat):
			appraisal_mat.flip_angle = 0.0
			appraisal_mat.queue_redraw())


func _refresh_categories() -> void:
	var unseen_by_cat := {}
	for s_raw in _bag.get("slots", []):
		if s_raw is Dictionary and bool(s_raw.get("unseen", false)) and int(s_raw.get("qty", 0)) > 0:
			unseen_by_cat[String(s_raw.get("category", ""))] = true
			unseen_by_cat["all"] = true
	for cat_id: String in cat_buttons:
		var btn: BagDeskChrome.ChestDrawerTab = cat_buttons[cat_id]
		btn.is_active = (cat_id == active_category)
		btn.has_unseen = bool(unseen_by_cat.get(cat_id, false)) and cat_id != "all"
		btn.queue_redraw()


func _refresh_ambient_desk_strip() -> void:
	if ambient_strip == null:
		return
	var show_ambient := (not curio_display_bar.visible) and (not keepsake_equip_bar.visible)
	ambient_strip.visible = show_ambient
	if not show_ambient:
		return
	var parts: Array[String] = []
	var charms: Dictionary = _bag.get("charms", {})
	ambient_strip.charms = charms
	ambient_strip.apply_desk_env(_desk_env_dict())
	var fw := int(charms.get("fortune_wins", 0))
	var ew := int(charms.get("edict_wins", 0))
	if fw > 0:
		parts.append(GameText.shop_bag_ui("bag_page.append_provenance_rows_14") % fw)
	if ew > 0:
		parts.append(GameText.shop_bag_ui("bag_page.append_provenance_rows_17") % ew)
	if active_category == "trinkets":
		parts.insert(0, GameText.shop_bag_ui("bag_page.trinket.still_life_fmt") % [int(_bag.get("trinket_discovered", 0)), int(_bag.get("trinket_total", 54))])
	var curio_sum: Array = _bag.get("curio_bonus_summary", [])
	if parts.is_empty() and not curio_sum.is_empty():
		parts.append(GameText.shop_bag_ui("bag_page.refresh_curio_display_bar.curio_bonus_lbl_text_2") + String(curio_sum[0]))
	if parts.is_empty():
		var wp := _weather_pray_preview()
		ambient_strip.set_status_copy(String(wp.label))
	else:
		ambient_strip.set_status_copy(CopyFormat.join_meta(parts))


func _rebuild_grid() -> void:
	for child in grid_container.get_children():
		grid_container.remove_child(child)
		child.queue_free()

	_filtered_slots.clear()
	var raw_slots: Array = _bag.get("slots", [])
	for s_raw in raw_slots:
		var s: Dictionary = s_raw
		if int(s.get("qty", 0)) <= 0 and active_category != "materials":
			continue
		if active_category != "all" and String(s.get("category", "")) != active_category:
			continue
		_filtered_slots.append(s)

	_filtered_slots = BagDeskChrome.sort_bag_slots(_filtered_slots, sort_mode)
	_refresh_sort_btn()
	var found_sel := false
	for s: Dictionary in _filtered_slots:
		if String(s.key) == selected_key:
			found_sel = true
			break
	if not found_sel:
		selected_key = String(_filtered_slots[0].key) if not _filtered_slots.is_empty() else ""

	_refresh_curio_display_bar()
	_refresh_keepsake_equip_bar()
	_refresh_ambient_desk_strip()

	empty_box.visible = _filtered_slots.is_empty()
	grid_container.visible = not _filtered_slots.is_empty()
	if empty_lbl != null and empty_go != null:
		if active_category == "keepsakes":
			UI.set_copy(empty_lbl, CopyCatalog.BAG["empty_keepsakes_fmt"] % Glossary.bond_title(5))
			empty_go.visible = false
		else:
			UI.set_copy(empty_lbl, CopyCatalog.BAG["empty_generic"])
			empty_go.visible = true

	var partner_ids := _selected_curio_partner_ids()
	for s: Dictionary in _filtered_slots:
		var skey := String(s.key)
		var cell := ShopCraftChrome.PaulowniaCubbyCell.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.item_name = CopyFormat.split_meta(String(s.name), true, 1)[0]
		cell.icon_tex = UIIcons.texture_at(ItemIcons.id_for(String(s.get("icon_id", "coin"))), 48)
		cell.qty = int(s.get("qty", 0))
		cell.rarity = String(s.get("rarity", "common"))
		cell.owner_str = String(s.get("owner", ""))
		cell.is_locked = bool(s.get("locked", false))
		cell.is_unseen = bool(s.get("unseen", false))
		cell.is_selected = (skey == selected_key)
		cell.is_lifted = _dragging and (skey == String(_drag_slot.get("key", "")))
		if cell.is_lifted:
			_press_cell = cell
		cell.is_set_partner = (String(s.get("category", "")) in ["curios", "trinkets"]) and partner_ids.has(String(s.get("id", "")))
		cell.motion_enabled = motion_enabled
		var slot_copy := s
		var was_unseen := bool(s.get("unseen", false))
		var item_iid := String(s.get("id", ""))
		cell.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and int(slot_copy.get("qty", 0)) > 0:
					_press_slot = slot_copy
					_press_cell = cell
					_press_origin = get_local_mouse_position())
		cell.pressed.connect(func():
			if was_unseen and String(slot_copy.get("kind", "")) == "item":
				bag_action_requested.emit("bag_mark_seen", item_iid)
			if selected_key != skey:
				selected_key = skey
				_sell_armed_key = ""
				_clear_dups_armed_cat = ""
				_neighbors_expanded = false
				_use_batch = 1
				_reset_slip_overlays()
				sound_requested.emit(_material_sound_for(slot_copy))
				_rebuild_grid()
				_rebuild_detail())
		grid_container.add_child(cell)


func _find_selected() -> Dictionary:
	for s: Dictionary in _filtered_slots:
		if String(s.key) == selected_key:
			return s
	return {}


func _rebuild_detail() -> void:
	BagDetailPresenter.rebuild_detail(self)


func _front_status_line(slot: Dictionary) -> String:
	return BagDetailPresenter.front_status_line(self, slot)


func _append_provenance_rows(slot: Dictionary) -> void:
	BagDeskChrome.append_provenance_rows(washi_back, _bag, slot)


func _add_ledger_kv(target_box: VBoxContainer, k: String, v: String) -> void:
	BagDeskChrome.add_ledger_kv(target_box, k, v)


func _mount_bamboo_batch_tallies(qty: int) -> void:
	if qty <= 1:
		return
	batch_bar.visible = true
	for b in [1, 5]:
		var bv := mini(int(b), qty)
		if int(b) == 5 and qty < 2:
			continue
		var nb := Button.new()
		UI.set_copy(nb, "×%d" % bv)
		ForgeButtons.style_bamboo_notch(nb, _use_batch == bv)
		nb.pressed.connect(func():
			_use_batch = bv
			sound_requested.emit("abacus_clack")
			_rebuild_detail())
		batch_bar.add_child(nb)


func _set_context_pass(label: String, cb: Callable) -> void:
	context_pass_btn.visible = true
	UI.set_copy(context_pass_btn, label)
	context_pass_btn.queue_redraw()
	for conn in context_pass_btn.pressed.get_connections():
		context_pass_btn.pressed.disconnect(conn.callable)
	context_pass_btn.pressed.connect(cb)


func _build_item_controls(slot: Dictionary) -> void:
	BagDetailPresenter.build_item_controls(self, slot)


func _weather_pray_preview() -> Dictionary:
	var camp_raw: Variant = _snapshot.get("camp", 1)
	var camp_lv := maxi(1, int((camp_raw as Dictionary).get("level", 1)) if camp_raw is Dictionary else int(camp_raw))
	return BagDeskChrome.weather_pray_preview(camp_lv, _live_weather_cat, _live_weather_title)


func _selected_curio_partner_ids() -> Dictionary:
	return BagDeskChrome.curio_partner_ids_for(_find_selected())


func _curio_set_entries_for(curio_id: String) -> Array[Dictionary]:
	return BagDeskChrome.curio_set_entries_for(_bag, curio_id)


func _refresh_curio_display_bar() -> void:
	if curio_display_bar == null:
		return
	var cur_sel := _find_selected()
	var sel_disp := bool(cur_sel.get("can_display", false))
	var show_bar := (active_category == "curios") or (active_category == "trinkets" and sel_disp) or (_dragging and _is_drag_curio())
	curio_display_bar.visible = show_bar
	if not show_bar:
		return
	_curio_resonance_pairs = curio_display_bar.populate_from_bag(_bag, cur_sel, GameCatalogView.BAG_CURIO_SETS, _desk_env_dict(), _dragging and _is_drag_curio())


func _refresh_keepsake_equip_bar() -> void:
	BagDetailPresenter.refresh_keepsake_equip_bar(self)


func _build_keepsake_controls(slot: Dictionary) -> void:
	BagDetailPresenter.build_keepsake_controls(self, slot)


func _build_material_controls(slot: Dictionary) -> void:
	BagSlotControls.build_material_controls(self, slot)


func _build_inscription_controls(slot: Dictionary) -> void:
	BagDetailPresenter.build_inscription_controls(self, slot)


func _build_oil_controls(slot: Dictionary) -> void:
	BagDetailPresenter.build_oil_controls(self, slot)


func _build_fish_controls(slot: Dictionary) -> void:
	BagSlotControls.build_fish_controls(self, slot)


func _quick_sell_quantity(slot: Dictionary) -> int:
	return BagDetailPresenter.quick_sell_quantity(self, slot)


func _update_quick_sell(slot: Dictionary) -> void:
	BagDetailPresenter.update_quick_sell(self, slot)


func _on_quick_sell_pressed() -> void:
	BagDetailPresenter.on_quick_sell_pressed(self)


func _cycle_sort_mode() -> void:
	sort_mode = (sort_mode + 1) % 3
	sound_requested.emit("abacus_clack")
	_rebuild_grid()
	_rebuild_detail()


func _refresh_sort_btn() -> void:
	if sort_btn == null:
		return
	sort_btn.visible = _filtered_slots.size() > 8 or sort_mode > 0
	var keys := ["bag_page.desk.sort_default", "bag_page.desk.sort_displayable", "bag_page.desk.sort_dups"]
	UI.set_copy(sort_btn, GameText.shop_bag_ui(keys[sort_mode % 3]))


func _dup_batch_summary() -> Dictionary:
	return BagDeskChrome.dup_batch_summary(_bag, active_category)


func _update_clear_dups_btn() -> void:
	if clear_dups_btn == null:
		return
	var info := _dup_batch_summary()
	var cnt := int(info.count)
	clear_dups_btn.visible = cnt > 0
	if cnt <= 0:
		_clear_dups_armed_cat = ""
		return
	var armed := (_clear_dups_armed_cat == active_category)
	BagDeskChrome.style_clear_dups_tag(clear_dups_btn, armed)
	UI.set_copy(clear_dups_btn, BagSlotControls.clear_dups_label(active_category, armed, cnt, int(info.gold)))


func _on_clear_dups_pressed() -> void:
	var info := _dup_batch_summary()
	if int(info.count) <= 0:
		return
	if _clear_dups_armed_cat == active_category:
		_clear_dups_armed_cat = ""
		_sell_timer = 0.0
		_sync_motion_process()
		sound_requested.emit("coin_spill")
		if quick_sell_btn != null:
			quick_sell_btn.trigger_bounce()
		stamp_fx.trigger(GameText.shop_bag_ui("shop_page.fill_sell_counter_7"))
		var bulk_act := "forage_sell_fish_all" if active_category == "fish" else ("shop_sell_trinkets_all" if active_category == "trinkets" else "shop_sell_curios_all")
		bag_action_requested.emit(bulk_act, "")
	else:
		_clear_dups_armed_cat = active_category
		_sell_armed_key = ""
		_sell_timer = 3.2
		_sync_motion_process()
		sound_requested.emit("pouch_cinch")
		_update_clear_dups_btn()


func _set_seal(label: String, enabled: bool, cb: Callable, tone := "vermilion") -> void:
	UI.set_copy(primary_seal_btn, label); primary_seal_btn.seal_tone = tone; primary_seal_btn.disabled = not enabled; primary_seal_btn.queue_redraw(); _primary_cb = cb if enabled else Callable()

func _rule() -> ColorRect:
	var r := ColorRect.new(); r.custom_minimum_size = Vector2(0, 1); r.color = Color(0.56, 0.45, 0.31, 0.22); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; return r

func snapshot_domains() -> Array[String]: return ["common", "roster", "bag", "neighbors", "hub"]
func present_snapshot(snapshot: Dictionary, _context: Dictionary) -> void: render(snapshot)


func handle_shortcut(event: InputEventKey, viewport: Viewport) -> bool:
	var focus_owner := viewport.gui_get_focus_owner()
	var kc := event.keycode
	var step := InputActions.tab_step(event)
	if step != 0:
		step_category(step)
		return true
	if kc in [KEY_ENTER, KEY_KP_ENTER] and not (focus_owner is BaseButton):
		if primary_seal_btn != null and primary_seal_btn.visible and not primary_seal_btn.disabled and _primary_cb.is_valid():
			_primary_cb.call()
			return true
	return false
