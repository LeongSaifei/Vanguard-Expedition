class_name ForgeCloseupTables
extends RefCounted
## 锻造坊近景交互台面容器：材料熔炉（SmeltTable）、工坊技艺（ScrollTable）与战备药油（CauldronTable）。
## 刀铭铁砧与 50 人悬纸点将簿拆分于 ForgeAnvilTable（forge_anvil_table.gd），
## 四座台面统一继承 ForgeCloseupBase（forge_closeup_base.gd），共享公开接口与实时光影管线。

const Glossary = preload("res://scripts/contracts/glossary.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const ResourceText = preload("res://scripts/views/shared/widgets/resource_text.gd")
const UIIcons = preload("res://scripts/views/shared/icons/ui_icons.gd")
const InteriorArt = preload("res://scripts/views/forge/forge_interior_art.gd")
const ShopCraftChrome = preload("res://scripts/views/shop_bag/shop_craft_chrome.gd")


## ── 1. 材料熔炉特写台（竹料篓拖拽/点选 + 拉动箱式木风箱 + 熔液导流 + 铸铁锭模 + 铜尺刻度）──
const TradeQuantity = preload("res://scripts/views/shared/widgets/transaction_quantity.gd")

class SmeltTable extends ForgeCloseupBase:
	signal source_selected(mat_id: String)
	signal target_selected(mat_id: String)
	signal pair_selected(from_id: String, to_id: String)
	signal swap_requested
	signal batch_selected(index: int)
	signal custom_quantity_changed(quantity: int)
	signal smelt_triggered
	signal smelt_availability_changed
	signal cancel_requested
	signal doctrine_jump_requested

	var _from_mat := "wood"
	var _to_mat := "iron"
	var _from_amt := 0
	var _to_amt := 0
	var _from_stock := 0
	var _to_stock := 0
	var _can_smelt := false
	var _batch_index := 0
	var _smelt_level := 0
	var _ratio_in := 3
	var _ratio_out := 1
	var _materials := {}

	# 熔炉右侧红管：正在进行的转料进度（管身熔液填充 + 剩余份数 + 终止铁牌）
	const PIPE_CORE := Rect2(656.0, 326.0, 100.0, 12.0)
	const PIPE_CENTER_X := 706.0
	var _job_running := false
	var _job_target := ""
	var _job_left := 0
	var _job_progress := 0.0
	var _batch_seconds := 12
	var _cancel_btn: Button

	var _baskets := {}
	var _molds := {}
	var _hover_t := {}
	var _batch_buttons: Array[Button] = []
	var _bellows_btn: Button
	var _swap_btn: Button
	var _doc_link: Button
	var _focus_slip: PanelContainer
	var _cost_row: HBoxContainer
	var _output_lbl: ResourceText
	var _reason_lbl: Label

	# Tactile bellows pull & molten pour state
	var _bellows_pull := 0.0
	var _bellows_holding := false
	var _pour_t := 0.0
	var _dragging_mat := ""
	var _drag_origin := Vector2.ZERO
	var _drag_pos := Vector2.ZERO
	var _drag_prev_x := 0.0
	var _drag_tilt := 0.0
	var _drag_active := false

	# Compatibility field read by regression tests (`forge.body_host.get_child(0).to_amt`)
	var to_amt: int:
		get:
			return _to_amt

	func _init() -> void:
		_setup_stage("smelt", 0)
		_build_table()

	func get_primary_control() -> Button:
		return _bellows_btn

	func get_cost_row() -> HBoxContainer:
		return _cost_row

	func get_output_label() -> ResourceText:
		return _output_lbl

	func reset_transient_state() -> void:
		_bellows_holding = false
		_dragging_mat = ""
		_drag_active = false
		_drag_tilt = 0.0
		_heat_level = 0.35
		if _fx_layer != null:
			_fx_layer.queue_redraw()

	func _build_table() -> void:
		# Left 6 Woven Bamboo Baskets (exact 2x coordinates over closeup_smelt.png)
		var basket_coords := [
			Vector2(44, 152), Vector2(204, 152),
			Vector2(44, 280), Vector2(204, 280),
			Vector2(44, 408), Vector2(204, 408),
		]
		var smelt_mats := GameCatalogView.forge_smelt_materials()
		for i in smelt_mats.size():
			var mat_id: String = smelt_mats[i]
			var pos: Vector2 = basket_coords[i]
			var btn := Button.new()
			btn.name = "SmeltSrc_" + mat_id
			btn.position = pos
			btn.size = Vector2(148, 104)
			prep_hit_button(btn)
			var mid := mat_id
			btn.draw.connect(func(): _draw_basket_cell(btn, mid, true))
			btn.gui_input.connect(func(ev: InputEvent): _on_basket_gui_input(ev, mid, btn))
			btn.mouse_entered.connect(func(): btn.queue_redraw())
			btn.mouse_exited.connect(func(): btn.queue_redraw())
			add_child(btn)
			_baskets[mat_id] = btn

		# Right 6 Cast-Iron Ingot Molds (exact 2x coordinates over closeup_smelt.png)
		var mold_coords := [
			Vector2(768, 152), Vector2(928, 152),
			Vector2(768, 280), Vector2(928, 280),
			Vector2(768, 408), Vector2(928, 408),
		]
		for i in smelt_mats.size():
			var mat_id: String = smelt_mats[i]
			var pos: Vector2 = mold_coords[i]
			var btn := Button.new()
			btn.name = "SmeltDst_" + mat_id
			btn.position = pos
			btn.size = Vector2(148, 104)
			prep_hit_button(btn)
			var mid := mat_id
			btn.draw.connect(func(): _draw_basket_cell(btn, mid, false))
			btn.pressed.connect(func():
				sound_requested.emit("anvil_tink")
				target_selected.emit(mid))
			btn.mouse_entered.connect(func(): btn.queue_redraw())
			btn.mouse_exited.connect(func(): btn.queue_redraw())
			add_child(btn)
			_molds[mat_id] = btn

		# Quiet Brass Swap Ring mounted on furnace upper lintel (x=540..580, y=166..206)
		_swap_btn = Button.new()
		_swap_btn.name = "SmeltSwapRing"
		_swap_btn.position = Vector2(540, 166)
		_swap_btn.size = Vector2(40, 40)
		prep_hit_button(_swap_btn)
		_swap_btn.draw.connect(_draw_swap_ring)
		_swap_btn.pressed.connect(func():
			sound_requested.emit("wood")
			swap_requested.emit())
		add_child(_swap_btn)

		# Quiet engraved refining-level jump with dark soot-wood inset badge on furnace brick lintel
		_doc_link = Button.new()
		_doc_link.name = "SmeltRefineLink"
		_doc_link.position = Vector2(598, 88)
		_doc_link.size = Vector2(114, 24)
		_doc_link.alignment = HORIZONTAL_ALIGNMENT_CENTER
		prep_hit_button(_doc_link)
		_doc_link.flat = false
		var dl_norm := UI.flat_box({
			"bg_color": Color("1e130cd8"),
			"corner_radius": 2,
			"content_margin_left": 8.0,
			"content_margin_right": 8.0,
			"content_margin_top": 2.0,
			"content_margin_bottom": 2.0,
		})
		var dl_hov := dl_norm.duplicate()
		dl_hov.bg_color = Color("3a2517ee")
		_doc_link.add_theme_stylebox_override("normal", dl_norm)
		_doc_link.add_theme_stylebox_override("hover", dl_hov)
		_doc_link.add_theme_stylebox_override("pressed", dl_hov)
		_doc_link.add_theme_stylebox_override("focus", dl_hov)
		Typography.apply(_doc_link, &"caption", 11)
		UI.set_ink(_doc_link, Color("f4d48e"))
		_doc_link.add_theme_color_override("font_hover_color", Color("fff4cf"))
		_doc_link.pressed.connect(func(): doctrine_jump_requested.emit())
		add_child(_doc_link)

		# 炉壁红管下方的终止铁牌：仅转料进行中显现
		_cancel_btn = Button.new()
		_cancel_btn.name = "SmeltCancelButton"
		_cancel_btn.position = Vector2(660, 362)
		_cancel_btn.size = Vector2(92, 30)
		prep_hit_button(_cancel_btn)
		_cancel_btn.visible = false
		_cancel_btn.draw.connect(_draw_cancel_plate)
		_cancel_btn.pressed.connect(func():
			sound_requested.emit("wood")
			cancel_requested.emit())
		_cancel_btn.mouse_entered.connect(func(): _cancel_btn.queue_redraw())
		_cancel_btn.mouse_exited.connect(func(): _cancel_btn.queue_redraw())
		add_child(_cancel_btn)

		# Interactive Wooden Box Bellows + Pullable Handle (x=408..750, y=428..540)
		_bellows_btn = Button.new()
		_bellows_btn.name = "BellowsHandle"
		_bellows_btn.position = Vector2(408, 428)
		_bellows_btn.size = Vector2(342, 112)
		prep_hit_button(_bellows_btn)
		_bellows_btn.draw.connect(_draw_bellows_overlay)
		_bellows_btn.button_down.connect(_on_bellows_down)
		_bellows_btn.button_up.connect(_on_bellows_up)
		_bellows_btn.pressed.connect(_on_bellows_pressed)
		_bellows_btn.mouse_entered.connect(func():
			_sync_focus_slip_visibility()
			_bellows_btn.queue_redraw())
		_bellows_btn.mouse_exited.connect(func():
			_bellows_holding = false
			_sync_focus_slip_visibility()
			_bellows_btn.queue_redraw())
		add_child(_bellows_btn)

		# Embedded Brass Batch Slide Ruler (x=400..720, y=608..654) — preserves SmeltBatch* names
		var ruler_row := HBoxContainer.new()
		ruler_row.name = "BrassBatchRuler"
		ruler_row.position = Vector2(400, 608)
		ruler_row.size = Vector2(320, 46)
		ruler_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(ruler_row, 6)
		add_child(ruler_row)

		var entry := TradeQuantity.new()
		entry.name = "SmeltQuantity"
		entry.recessed = true
		entry.position = Vector2(426, 550)
		entry.size = Vector2(248, 36)
		add_child(entry)
		entry.quantity_changed.connect(func(quantity: int): custom_quantity_changed.emit(quantity))

		var options := GameCatalogView.forge_smelt_batch_options()
		for index in range(options.size() + 1):
			var is_max := index == options.size()
			var nb := Button.new()
			nb.name = "SmeltBatchMax" if is_max else "SmeltBatch%d" % options[index]
			UI.set_copy(nb, GameText.forge_ui("forge_page.fill_smelt_bench.max") if is_max else CopyFormat.amount_compact(int(options[index])).to_lower())
			nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nb.custom_minimum_size = Vector2(0, 34)
			prep_hit_button(nb)
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
				nb.add_theme_color_override(st, Color(0, 0, 0, 0))
			var idx := index
			nb.draw.connect(func(): _draw_brass_peg(nb, _batch_index == idx))
			nb.pressed.connect(func():
				sound_requested.emit("focus_tick")
				batch_selected.emit(idx))
			ruler_row.add_child(nb)
			_batch_buttons.append(nb)

		# Diegetic Compact Cost & Output Slip aligned flush with left bamboo baskets (x=44..352)
		_focus_slip = make_focus_slip_panel(true)
		_focus_slip.name = "SmeltFocusSlip"
		_focus_slip.position = Vector2(44, 574)
		_focus_slip.custom_minimum_size = Vector2(308, 72)
		add_child(_focus_slip)

		var scol := VBoxContainer.new()
		scol.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(scol, 5)
		_focus_slip.add_child(scol)

		_cost_row = HBoxContainer.new()
		_cost_row.name = "SmeltCostRow"
		_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(_cost_row, 12)
		scol.add_child(_cost_row)

		_output_lbl = ResourceText.new()
		_output_lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_output_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		_output_lbl.set_icon_surface(&"dark")
		_output_lbl.add_theme_font_size_override("normal_font_size", 12)
		_output_lbl.add_theme_color_override("default_color", Color("a8dba0"))
		scol.add_child(_output_lbl)

		_reason_lbl = Label.new()
		_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(_reason_lbl, &"caption", 11)
		UI.set_ink(_reason_lbl, COST_SHORTAGE_COLOR)
		_reason_lbl.visible = false
		scol.add_child(_reason_lbl)

	func present_state(data: Dictionary) -> void:
		_from_mat = String(data.from_mat)
		_to_mat = String(data.to_mat)
		_from_amt = int(data.in_amt)
		_to_amt = int(data.out_amt)
		_from_stock = int(data.have_from)
		_to_stock = int(data.have_to)
		_can_smelt = bool(data.can_smelt)
		_batch_index = int(data.batch_index)
		_smelt_level = int(data.smelt_level)
		_doc_link.visible = not data.get("instant", false)
		_ratio_in = maxi(1, int(data.get("unit_in", 3)))
		_ratio_out = maxi(1, int(data.get("unit_out", 1)))
		_materials = data.materials
		_batch_seconds = maxi(1, int(data.get("batch_seconds", 12)))
		_sync_job(data.get("job", {}))

		UI.set_copy(_doc_link, GameText.forge_ui("forge_page.fill_smelt_bench.doc_link_text") % _smelt_level)
		for b in _batch_buttons:
			b.queue_redraw()
		for mid in _baskets:
			(_baskets[mid] as Control).queue_redraw()
		for mid in _molds:
			(_molds[mid] as Control).queue_redraw()

		var req_in := int(data.req_in)
		var req_gold := int(data.req_gold)
		var have_gold := int(data.have_gold)
		fill_cost_row(_cost_row, {_from_mat: req_in, "gold": req_gold}, {_from_mat: _from_stock, "gold": have_gold}, true, true)
		var out_copy := GameText.forge_ui("forge_page.fill_smelt_bench.output", true) % [CopyFormat.amount_exact(_to_amt), CopyFormat.resource_icon(_to_mat)]
		_output_lbl.set_description(ResourceText.mark_amounts(out_copy))
		var reason := String(data.reason)
		UI.set_copy(_reason_lbl, reason)
		_reason_lbl.visible = not reason.is_empty()
		if _bellows_btn.disabled != (not _can_smelt):
			_bellows_btn.disabled = not _can_smelt
			smelt_availability_changed.emit()
		_bellows_btn.queue_redraw()
		_sync_focus_slip_visibility()
		if _fx_layer != null:
			_fx_layer.queue_redraw()

	func has_smelt_job() -> bool:
		return _job_running

	func update_smelt_progress(left: int, progress: float) -> void:
		if not _job_running: return
		_job_left = left
		_job_progress = progress
		if _fx_layer != null:
			_fx_layer.queue_redraw()

	func _sync_job(job: Dictionary) -> void:
		_job_running = not job.is_empty()
		_job_target = String(job.get("target", ""))
		var left := int(job.get("left", 0)) * int(job.get("unit", 1)) - int(job.get("delivered", 0))
		var progress := float(job.get("progress", 0.0))
		_job_progress = maxf(_job_progress, progress) if left == _job_left else progress
		_job_left = left
		if _cancel_btn != null:
			_cancel_btn.visible = _job_running
			_cancel_btn.queue_redraw()

	func fire_smelt_fx() -> void:
		_pour_t = 1.0 if motion_enabled else 0.0
		trigger_impact(4.2, 1.0)
		spawn_ring(Vector2(560, 300), 96.0, Color("ffbe4f", 0.85), 0.42)
		if _molds.has(_to_mat):
			var mb: Control = _molds[_to_mat]
			var mc := mb.position + mb.size * 0.5
			spawn_ring(mc, 58.0, Color("9de899", 0.90), 0.48)
			if _to_amt > 0:
				spawn_callout(mc + Vector2(0, -18), "+%s" % CopyFormat.amount_compact(_to_amt), Color("b8f5ad"))
			spawn_seal_bloom(Vector2(560, 482), GameText.forge_ui("forge_page.fill_smelt_bench_5"), Color("c44428"))
		spawn_burst(Vector2(560, 290), 22, [Color("fff4c2"), Color("ffbe4f"), Color("eb6a24")], 140.0, 70.0, 220.0)
		spawn_burst(Vector2(920, 600), 12, [Color("e6f0f5", 0.72), Color("bfd4e0", 0.52)], -65.0, 24.0, 72.0, -PI * 0.85, -PI * 0.15, 7.0)
		sound_requested.emit("furnace_bellows")
		sound_requested.emit("molten_pour")
		if motion_enabled and is_inside_tree():
			get_tree().create_timer(0.18).timeout.connect(func():
				if is_inside_tree():
					sound_requested.emit("quench_hiss"))

	func _sync_focus_slip_visibility() -> void:
		if _focus_slip != null:
			_focus_slip.modulate.a = 1.0 if (_bellows_btn.is_hovered() or _bellows_holding or not _can_smelt) else 0.88

	func _on_basket_gui_input(ev: InputEvent, mid: String, btn: Button) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := ev as InputEventMouseButton
			if mb.pressed:
				_dragging_mat = mid
				_drag_origin = btn.position + mb.position
				_drag_pos = _drag_origin
				_drag_prev_x = _drag_origin.x
				_drag_tilt = 0.0
				_drag_active = false
			else:
				if _drag_active and _dragging_mat == mid:
					_finish_basket_drop(mid, btn.position + mb.position)
				else:
					sound_requested.emit("wood")
					source_selected.emit(mid)
				_dragging_mat = ""
				_drag_active = false
				_drag_tilt = 0.0
				_heat_level = 0.35
				if _fx_layer != null:
					_fx_layer.queue_redraw()
		elif ev is InputEventMouseMotion and _dragging_mat == mid:
			var cur := btn.position + (ev as InputEventMouseMotion).position
			var dx := cur.x - _drag_prev_x
			_drag_prev_x = cur.x
			_drag_pos = cur
			if motion_enabled:
				_drag_tilt = clampf(lerpf(_drag_tilt, clampf(dx * 0.022, -0.26, 0.26), 0.35), -0.26, 0.26)
			if cur.distance_to(_drag_origin) > 10.0:
				_drag_active = true
				var in_hearth := Rect2(430, 170, 260, 250).has_point(cur)
				_heat_level = 0.95 if in_hearth else 0.50
				if _fx_layer != null:
					_fx_layer.queue_redraw()

	func _finish_basket_drop(mid: String, pos: Vector2) -> void:
		# Dropped into furnace mouth -> select source & pump!
		if Rect2(420, 160, 280, 260).has_point(pos):
			if _from_mat != mid:
				source_selected.emit(mid)
			sound_requested.emit("hearth_crackle")
			if _can_smelt:
				smelt_triggered.emit()
			return
		# Dropped onto a right ingot mold -> atomically set source & target without double-swapping!
		for dst_id in _molds:
			var mbtn: Button = _molds[dst_id]
			if Rect2(mbtn.position, mbtn.size).has_point(pos):
				if dst_id != mid:
					pair_selected.emit(mid, dst_id)
					sound_requested.emit("anvil_tink")
				else:
					source_selected.emit(mid)
					sound_requested.emit("wood")
				return
		source_selected.emit(mid)
		sound_requested.emit("wood")

	func _on_bellows_down() -> void:
		if not _can_smelt:
			sound_requested.emit("locked_thud")
			return
		_bellows_holding = true
		sound_requested.emit("bellows_draw")
		if motion_enabled:
			set_process(true)

	func _on_bellows_up() -> void:
		_bellows_holding = false

	func _on_bellows_pressed() -> void:
		_bellows_holding = false
		if _can_smelt:
			smelt_triggered.emit()
		else:
			sound_requested.emit("locked_thud")

	func _tick_table(dt: float) -> void:
		var target_pull := 1.0 if _bellows_holding else (0.18 if _bellows_btn.is_hovered() and _can_smelt else 0.0)
		var next_pull := lerpf(_bellows_pull, target_pull, minf(1.0, dt * (8.5 if _bellows_holding else 16.0)))
		if absf(next_pull - _bellows_pull) > 0.002:
			_bellows_pull = next_pull
			_heat_level = 0.35 + _bellows_pull * 0.65
			_bellows_btn.queue_redraw()
		if _pour_t > 0.0:
			_pour_t = maxf(0.0, _pour_t - dt * 1.45)
		if absf(_drag_tilt) > 0.004:
			_drag_tilt = move_toward(_drag_tilt, 0.0, dt * 2.2)
		for mid in _baskets:
			var b: Button = _baskets[mid]
			if step_hover_map(_hover_t, "src_" + String(mid), _from_mat == mid or b.is_hovered(), dt):
				b.queue_redraw()
		for mid in _molds:
			var m: Button = _molds[mid]
			if step_hover_map(_hover_t, "dst_" + String(mid), _to_mat == mid or m.is_hovered(), dt):
				m.queue_redraw()

	func _draw_basket_cell(btn: Button, mid: String, is_source: bool) -> void:
		var w := btn.size.x
		var h := btn.size.y
		var selected := (_from_mat == mid) if is_source else (_to_mat == mid)
		var hov := btn.is_hovered()
		var drag_over := (not is_source) and _drag_active and _dragging_mat != mid and Rect2(btn.position, btn.size).has_point(_drag_pos)
		var hkey := ("src_" if is_source else "dst_") + mid
		var ht := 1.0 if (selected or drag_over) else float(_hover_t.get(hkey, 1.0 if hov else 0.0))
		var accent := Color("e86a30") if is_source else Color("7ac278")
		if ht > 0.02:
			var glow_a := lerpf(0.0, 0.42 if (selected or drag_over) else 0.18, ht)
			ShopCraftChrome.draw_soft_glow(btn, Vector2(w * 0.5, h * 0.44), 56.0, Color(accent.r, accent.g, accent.b, glow_a))
		if selected or drag_over:
			btn.draw_rect(Rect2(10.0, 10.0, w - 20.0, 3.0), accent)
		var tex: Texture2D = UIIcons.item_at(mid, 38)
		if tex != null:
			var lift := 3.5 * ht
			btn.draw_texture_rect(tex, Rect2(roundf((w - 38.0) * 0.5), roundf(19.0 - lift), 38.0, 38.0), false)
		var amt := int(_materials.get(mid, 0))
		var fc := Typography.CAPTION
		if fc != null:
			var num_s := CopyFormat.amount_compact(amt)
			var nsz := Typography.text_size(fc, num_s, 12)
			var col := Color("fff2cf") if selected else Color("d8c4a0")
			Typography.draw_text(btn, fc, Vector2(roundf((w - nsz.x) * 0.5), h - 14.0), num_s, 12, col)
			if not is_source and selected and _to_amt > 0:
				var gain_s := "+%s" % CopyFormat.amount_compact(_to_amt)
				var gsz := Typography.text_size(fc, gain_s, 11)
				Typography.draw_text(btn, fc, Vector2(roundf(w - gsz.x - 10.0), 25.0), gain_s, 11, Color("9de899"))

	func _draw_swap_ring() -> void:
		var hov := _swap_btn.is_hovered()
		var c := _swap_btn.size * 0.5
		var gc := Color("ffe8a6") if hov else Color("d6b268")
		_swap_btn.draw_circle(c, 16.0, Color("2e1d12ee") if not hov else Color("4a2f1d"))
		_swap_btn.draw_arc(c, 15.0, 0.0, TAU, 24, Color("d4a44a", 0.90 if hov else 0.55), 1.5, true)
		_swap_btn.draw_line(c + Vector2(-7.0, -3.5), c + Vector2(6.5, -3.5), gc, 1.8)
		_swap_btn.draw_line(c + Vector2(3.0, -7.0), c + Vector2(7.0, -3.5), gc, 1.8)
		_swap_btn.draw_line(c + Vector2(3.0, 0.0), c + Vector2(7.0, -3.5), gc, 1.8)
		_swap_btn.draw_line(c + Vector2(7.0, 3.5), c + Vector2(-6.5, 3.5), gc, 1.8)
		_swap_btn.draw_line(c + Vector2(-3.0, 0.0), c + Vector2(-7.0, 3.5), gc, 1.8)
		_swap_btn.draw_line(c + Vector2(-3.0, 7.0), c + Vector2(-7.0, 3.5), gc, 1.8)

	func _draw_bellows_overlay() -> void:
		var pull_px := roundf(_bellows_pull * 34.0)
		var rod_x := 272.0
		var rod_y := 48.0
		var rod_w := 28.0 + pull_px
		_bellows_btn.draw_rect(Rect2(rod_x, rod_y + 16.0, rod_w + 14.0, 6.0), Color(0.05, 0.02, 0.01, 0.42))
		_bellows_btn.draw_rect(Rect2(rod_x, rod_y, rod_w, 12.0), Color("36353d"))
		_bellows_btn.draw_rect(Rect2(rod_x, rod_y + 2.0, rod_w, 3.0), Color("7d808f"))
		var hx := rod_x + rod_w - 2.0
		var grip_col := Color("a83a28") if _can_smelt else Color("54453a")
		if _bellows_btn.is_hovered() and _can_smelt:
			grip_col = Color("c94a34")
			ShopCraftChrome.draw_soft_glow(_bellows_btn, Vector2(hx + 8.0, rod_y + 6.0), 34.0, Color(1.0, 0.62, 0.28, 0.36))
		_bellows_btn.draw_rect(Rect2(hx, rod_y - 16.0, 14.0, 44.0), Color("24160e"))
		_bellows_btn.draw_rect(Rect2(hx + 2.0, rod_y - 14.0, 10.0, 40.0), grip_col)
		_bellows_btn.draw_rect(Rect2(hx + 3.0, rod_y - 12.0, 3.0, 36.0), grip_col.lightened(0.28))
		var fh := Typography.HEADING
		if fh != null:
			var label := GameText.forge_ui("smelt.add") if _job_running and _can_smelt else Glossary.verb("smelt")
			var lsz := Typography.text_size(fh, label, 15)
			var col := Color("fff0cc") if (_can_smelt and (_bellows_btn.is_hovered() or _bellows_holding)) else (Color("e8d2a8", 0.88) if _can_smelt else Color("9e8970", 0.56))
			Typography.draw_text(_bellows_btn, fh, Vector2(roundf(138.0 - lsz.x * 0.5), 62.0), label, 15, col)

	func _draw_brass_peg(btn: Button, active: bool) -> void:
		var w := btn.size.x
		var h := btn.size.y
		var hov := btn.is_hovered()
		if active:
			btn.draw_rect(Rect2(1.0, 3.0, w - 2.0, h - 4.0), Color(0.06, 0.03, 0.01, 0.45))
			btn.draw_rect(Rect2(1.0, 2.0, w - 2.0, h - 6.0), Color("e3bd68"))
			btn.draw_rect(Rect2(3.0, 2.0, w - 6.0, 2.5), Color("fff2c4"))
		else:
			var bg := Color("593d27") if hov else Color("382518")
			btn.draw_rect(Rect2(2.0, 4.0, w - 4.0, h - 8.0), bg)
			btn.draw_rect(Rect2(4.0, 4.0, w - 8.0, 1.5), Color("c49a52", 0.55 if hov else 0.28))
		var fc := Typography.CAPTION
		if fc != null:
			# Uppercase display prevents Typography's duration regex from splitting "1m" into "1 m"
			var t := btn.text.to_upper()
			var tsz := Typography.text_size(fc, t, 11)
			var col := Color("24160c") if active else (Color("fff3cf") if hov else Color("e8d2a6"))
			Typography.draw_text(btn, fc, Vector2(roundf((w - tsz.x) * 0.5), roundf(h * 0.5 + 3.5)), t, 11, col)

	func _draw_pipe_progress(canvas: Control) -> void:
		var prog := clampf(_job_progress, 0.0, 1.0)
		var fill_w := PIPE_CORE.size.x * prog
		if fill_w > 0.5:
			var head := Vector2(PIPE_CORE.position.x + fill_w, PIPE_CORE.position.y + PIPE_CORE.size.y * 0.5)
			ShopCraftChrome.draw_soft_glow(canvas, head, 22.0, Color(1.0, 0.66, 0.26, 0.42))
			canvas.draw_rect(Rect2(PIPE_CORE.position.x, PIPE_CORE.position.y + 1.0, fill_w, 10.0), Color("ff8a2e"))
			canvas.draw_rect(Rect2(PIPE_CORE.position.x, PIPE_CORE.position.y + 1.0, fill_w, 3.0), Color("ffdb8c", 0.92))
			canvas.draw_rect(Rect2(PIPE_CORE.position.x, PIPE_CORE.position.y + 9.0, fill_w, 2.0), Color("b93c1a", 0.90))
			if motion_enabled and fill_w > 8.0:
				for i in 3:
					var sx := fmod(_clock * 52.0 + float(i) * 31.0, PIPE_CORE.size.x)
					if sx + 4.0 > fill_w: continue
					var sy := PIPE_CORE.position.y + 2.0 + float((i * 3) % 5)
					canvas.draw_rect(Rect2(PIPE_CORE.position.x + roundf(sx), sy, 4.0, 2.0), Color("fff7d8", 0.60))
			# Split the moving highlight between adjacent pixels to avoid hard jumps.
			var edge := floorf(fill_w)
			var fraction := fill_w - edge
			for offset in range(-2, 1):
				if edge + offset < 0 or edge + offset >= PIPE_CORE.size.x: continue
				var alpha := (1.0 - fraction) if offset == -2 else (fraction if offset == 0 else 1.0)
				canvas.draw_rect(Rect2(PIPE_CORE.position.x + edge + offset, PIPE_CORE.position.y, 1.0, PIPE_CORE.size.y), Color("fff3c2", alpha))
		var fc := Typography.CAPTION
		if fc != null:
			var seconds := ceili((_job_left - prog) * _batch_seconds)
			var label := GameText.forge_ui("smelt.pipe_left") % _job_left
			var detail := GameText.forge_ui("smelt.progress") % [floori(prog * 100), seconds]
			var width := Typography.text_size(fc, detail, 11).x
			Typography.draw_text(canvas, fc, Vector2(roundf(PIPE_CENTER_X - width * 0.5), 312.0), detail, 11, Color("ffe4b0"))
			var lsz := Typography.text_size(fc, label, 12)
			var icon_tex: Texture2D = UIIcons.item_at(_job_target, 18)
			var icon_w := 18.0 if icon_tex != null else 0.0
			var gap := 4.0 if icon_tex != null else 0.0
			var cx := PIPE_CENTER_X - (icon_w + gap + lsz.x) * 0.5
			if icon_tex != null:
				canvas.draw_texture_rect(icon_tex, Rect2(roundf(cx), 278.0, 18.0, 18.0), false)
			var tx := roundf(cx + icon_w + gap)
			Typography.draw_text(canvas, fc, Vector2(tx + 1.0, 294.5), label, 12, Color(0.06, 0.03, 0.02, 0.82))
			Typography.draw_text(canvas, fc, Vector2(tx, 293.0), label, 12, Color("ffe4b0"))

	func _draw_cancel_plate() -> void:
		var w := _cancel_btn.size.x
		var h := _cancel_btn.size.y
		var hov := _cancel_btn.is_hovered()
		_cancel_btn.draw_rect(Rect2(1.0, 3.0, w - 2.0, h - 4.0), Color(0.03, 0.02, 0.01, 0.55))
		_cancel_btn.draw_rect(Rect2(1.0, 1.0, w - 2.0, h - 5.0), Color("4a1d15f2") if hov else Color("23140ef0"))
		_cancel_btn.draw_rect(Rect2(2.0, 2.0, w - 4.0, 2.0), Color("d0654a", 0.92 if hov else 0.55))
		_cancel_btn.draw_rect(Rect2(2.0, h - 6.0, w - 4.0, 1.5), Color("1a0f0b", 0.85))
		if hov:
			ShopCraftChrome.draw_soft_glow(_cancel_btn, Vector2(w * 0.5, h * 0.42), 40.0, Color(1.0, 0.42, 0.28, 0.30))
		var fc := Typography.CAPTION
		if fc != null:
			var label := GameText.forge_ui("smelt.cancel")
			var tsz := Typography.text_size(fc, label, 12)
			Typography.draw_text(_cancel_btn, fc, Vector2(roundf((w - tsz.x) * 0.5), roundf(h * 0.5 + 2.0)), label, 12, Color("ffe3d0") if hov else Color("eab79c"))

	func _draw_table_fx(canvas: Control) -> void:
		if _pour_t > 0.01 and not _job_running:
			var flow_w := lerpf(0.0, PIPE_CORE.size.x, minf(1.0, (1.0 - _pour_t) * 3.5))
			var alpha := minf(1.0, _pour_t * 2.2)
			canvas.draw_rect(Rect2(656.0, 326.0, flow_w, 10.0), Color(1.0, 0.52, 0.14, 0.85 * alpha))
			canvas.draw_rect(Rect2(656.0, 328.0, flow_w, 4.0), Color(1.0, 0.94, 0.68, 0.95 * alpha))
		var ft: Texture2D = UIIcons.item_at(_from_mat, 24)
		var tt: Texture2D = UIIcons.item_at(_to_mat, 24)
		var bob := sin(_clock * 3.2) * 1.8 if motion_enabled else 0.0
		if ft != null:
			ShopCraftChrome.draw_soft_glow(canvas, Vector2(506.0, 288.0 + bob), 22.0, Color(1.0, 0.54, 0.18, 0.34))
			canvas.draw_texture_rect(ft, Rect2(494.0, roundf(276.0 + bob), 24.0, 24.0), false, Color(1.0, 0.94, 0.84, 0.94))
		if tt != null:
			ShopCraftChrome.draw_soft_glow(canvas, Vector2(610.0, 288.0 - bob), 22.0, Color(0.68, 0.95, 0.62, 0.30))
			canvas.draw_texture_rect(tt, Rect2(598.0, roundf(276.0 - bob), 24.0, 24.0), false, Color(1.0, 0.96, 0.88, 0.94))
		# Quiet exchange-ratio tag inlaid cleanly in the right quenching water basin
		var fc := Typography.CAPTION
		if fc != null:
			var rt := CopyFormat.join_meta([GameText.forge_ui("forge_smelt.base_ratio_label"), GameText.forge_ui("forge_smelt.ratio_pair") % [_ratio_in, _ratio_out]])
			var rsz := Typography.text_size(fc, rt, 11)
			var pw := roundf(rsz.x + 28.0)
			var px := roundf(920.0 - pw * 0.5)
			canvas.draw_rect(Rect2(px, 602.0, pw, 24.0), Color(0.08, 0.13, 0.17, 0.90))
			canvas.draw_rect(Rect2(px + 2.0, 602.0, pw - 4.0, 1.5), Color("7eb6d4", 0.42))
			Typography.draw_text(canvas, fc, Vector2(roundf(920.0 - rsz.x * 0.5), 618.0), rt, 11, Color("d4eaf5", 0.94))
		if _job_running:
			_draw_pipe_progress(canvas)
		if _drag_active and not _dragging_mat.is_empty():
			if Rect2(430, 170, 260, 250).has_point(_drag_pos):
				ShopCraftChrome.draw_soft_glow(canvas, Vector2(560, 300), 110.0, Color(1.0, 0.65, 0.24, 0.34))
			var dtex: Texture2D = UIIcons.item_at(_dragging_mat, 38)
			if dtex != null:
				ShopCraftChrome.draw_soft_glow(canvas, _drag_pos, 32.0, Color(1.0, 0.62, 0.22, 0.38))
				canvas.draw_set_transform(_drag_pos, _drag_tilt, Vector2.ONE)
				canvas.draw_texture_rect(dtex, Rect2(-19.0, -19.0, 38.0, 38.0), false)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## ── 3. 工坊技艺案台特写（双折百炼秘传器谱：左四门工艺签 + 右水墨朱砂器图与五重朱印拓章）────
class ScrollTable extends ForgeCloseupBase:
	signal doctrine_selected(doctrine_id: String)
	signal research_triggered

	const ScrollBlueprint = preload("res://scripts/views/forge/forge_scroll_blueprint.gd")
	const DOCTRINE_ICONS := {
		"tempering": "forge",
		"smelting": "smelt",
		"engraving": "inscription",
		"provisions": "oil",
	}

	var _docs: Array = []
	var _selected_id := "tempering"
	var _selected_doc := {}
	var _can_research := false
	var _is_maxed := false
	var _stamp_label := ""
	var _stamp_press_t := 0.0
	var _hover_t := {}
	var _seal_target_hovered := false

	var _scroll_rows_box: VBoxContainer
	var _blueprint_canvas: Control
	var _row_btns := {}
	var _stamp_btn: Button
	var _cost_row: HBoxContainer
	var _reason_lbl: Label
	var _maxed_bar_lbl: Label

	func _init() -> void:
		_setup_stage("doctrines", 2)
		_build_table()

	func get_primary_control() -> Button:
		return _stamp_btn

	func get_cost_row() -> HBoxContainer:
		return _cost_row

	func reset_transient_state() -> void:
		_stamp_press_t = 0.0
		_seal_target_hovered = false
		if _blueprint_canvas != null:
			_blueprint_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
			_blueprint_canvas.queue_redraw()
		if _stamp_btn != null:
			_stamp_btn.queue_redraw()

	func _build_table() -> void:
		# Left Fold (x=140..472, y=154..534): 4 sculpted woodblock craft slips
		_scroll_rows_box = VBoxContainer.new()
		_scroll_rows_box.name = "ScrollMasterworkBands"
		_scroll_rows_box.position = Vector2(142, 154)
		_scroll_rows_box.size = Vector2(330, 380)
		UI.set_spacing(_scroll_rows_box, 10)
		add_child(_scroll_rows_box)

		# Right Fold (x=506..968, y=152..534): Interactive illustrated blueprint & 5-stage hanko seal track
		_blueprint_canvas = Control.new()
		_blueprint_canvas.name = "ScrollBlueprintFold"
		_blueprint_canvas.position = Vector2(506, 152)
		_blueprint_canvas.size = Vector2(462, 384)
		_blueprint_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_blueprint_canvas.draw.connect(_draw_blueprint_canvas)
		_blueprint_canvas.gui_input.connect(_on_blueprint_input)
		_blueprint_canvas.mouse_exited.connect(func():
			if _seal_target_hovered:
				_seal_target_hovered = false
				_blueprint_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
				_blueprint_canvas.queue_redraw())
		add_child(_blueprint_canvas)

		# Cost icons centered pixel-perfectly on the cast-bronze paperweight bar (x=464..720, y=624..656)
		var cost_wrap := VBoxContainer.new()
		cost_wrap.position = Vector2(464, 622)
		cost_wrap.size = Vector2(256, 36)
		cost_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(cost_wrap, 2)
		add_child(cost_wrap)

		_cost_row = HBoxContainer.new()
		_cost_row.name = "ScrollCostRow"
		_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(_cost_row, 14)
		cost_wrap.add_child(_cost_row)

		_maxed_bar_lbl = Label.new()
		_maxed_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(_maxed_bar_lbl, &"caption", 11)
		UI.set_ink(_maxed_bar_lbl, Color("2b1e14"))
		UI.set_copy(_maxed_bar_lbl, GameText.forge_ui("forge_page.fill_doctrines_scroll_2"))
		_maxed_bar_lbl.visible = false
		cost_wrap.add_child(_maxed_bar_lbl)

		_reason_lbl = Label.new()
		_reason_lbl.position = Vector2(412, 662)
		_reason_lbl.size = Vector2(360, 22)
		_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(_reason_lbl, &"caption", 11)
		UI.set_ink(_reason_lbl, COST_SHORTAGE_COLOR)
		_reason_lbl.visible = false
		add_child(_reason_lbl)

		# Bottom-Right Carved Walnut Seal Rest & 3D Boxwood Hanko Stamp (x=892..1044, y=596..680)
		_stamp_btn = Button.new()
		_stamp_btn.name = "ScrollHankoStamp"
		_stamp_btn.position = Vector2(892, 596)
		_stamp_btn.size = Vector2(152, 84)
		prep_hit_button(_stamp_btn)
		_stamp_btn.draw.connect(_draw_stamp_box)
		_stamp_btn.pressed.connect(func():
			if _can_research:
				research_triggered.emit()
			else:
				sound_requested.emit("locked_thud"))
		_stamp_btn.mouse_entered.connect(func(): _stamp_btn.queue_redraw())
		_stamp_btn.mouse_exited.connect(func(): _stamp_btn.queue_redraw())
		add_child(_stamp_btn)

	func _on_blueprint_input(ev: InputEvent) -> void:
		if _selected_doc.is_empty():
			return
		var lv := int(_selected_doc.get("level", 0))
		var max_lv := int(_selected_doc.get("max_level", 5))
		var hit_r := ScrollBlueprint.next_seal_rect(lv, max_lv)
		if ev is InputEventMouseMotion:
			var over := hit_r.has_area() and hit_r.has_point((ev as InputEventMouseMotion).position)
			if over != _seal_target_hovered:
				_seal_target_hovered = over
				_blueprint_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (over and _can_research) else Control.CURSOR_ARROW
				_blueprint_canvas.queue_redraw()
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if hit_r.has_area() and hit_r.has_point((ev as InputEventMouseButton).position):
				if _can_research:
					research_triggered.emit()
				else:
					sound_requested.emit("locked_thud")
				accept_event()

	func fire_stamp_fx() -> void:
		_stamp_press_t = 1.0 if motion_enabled else 0.0
		trigger_impact(2.5, 1.0)
		spawn_ring(Vector2(968, 634), 68.0, Color("d94a36", 0.90), 0.42)
		spawn_burst(Vector2(968, 630), 16, [Color("f5d27a"), Color("d94a36"), Color("fff2c4")], -48.0, 28.0, 95.0)
		if _blueprint_canvas != null and not _selected_doc.is_empty():
			var lv := int(_selected_doc.get("level", 0))
			var stage_idx := clampi(lv, 0, ScrollBlueprint.STAGE_CHARS.size() - 1)
			var seal_pos := _blueprint_canvas.position + ScrollBlueprint.seal_center(stage_idx)
			var ch: String = ScrollBlueprint.STAGE_CHARS[stage_idx]
			spawn_seal_bloom(seal_pos, ch, Color("b83624"))
			spawn_ring(seal_pos, 52.0, Color("f0c468", 0.90), 0.44)
			spawn_burst(seal_pos, 18, [Color("d94a36"), Color("f5d27a"), Color("fff0c8")], -44.0, 32.0, 110.0)
		sound_requested.emit("recruit_seal")

	func present_state(data: Dictionary) -> void:
		_docs = data.docs
		_selected_id = String(data.selected_id)
		_can_research = bool(data.can_research)
		_stamp_label = String(data.stamp_label)
		_is_maxed = (data.costs as Dictionary).is_empty()
		_selected_doc = {}
		for d in _docs:
			if String(d.id) == _selected_id:
				_selected_doc = d
				break
		if _selected_doc.is_empty() and not _docs.is_empty():
			_selected_doc = _docs[0]

		_row_btns.clear()
		for child in _scroll_rows_box.get_children():
			_scroll_rows_box.remove_child(child)
			child.queue_free()

		for doc in _docs:
			var did := String(doc.id)
			var is_sel := (did == _selected_id)
			var lv := int(doc.level)
			var max_lv := int(doc.max_level)
			var btn := Button.new()
			btn.name = "ScrollDoc_" + did
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 86)
			prep_hit_button(btn)
			var nm := String(doc.name)
			var sum_t := String(doc.summary)
			var icon_k: String = String(DOCTRINE_ICONS.get(did, "forge"))
			btn.draw.connect(func(): _draw_scroll_band(btn, did, icon_k, nm, lv, max_lv, sum_t, is_sel))
			btn.pressed.connect(func():
				if is_sel:
					if _can_research:
						research_triggered.emit()
					else:
						sound_requested.emit("locked_thud")
				else:
					sound_requested.emit("ink_brush")
					doctrine_selected.emit(did))
			_scroll_rows_box.add_child(btn)
			_row_btns[did] = btn

		fill_cost_row(_cost_row, data.costs, data.stock, false, false)
		_maxed_bar_lbl.visible = _is_maxed
		var reason := String(data.reason)
		UI.set_copy(_reason_lbl, reason)
		_reason_lbl.visible = not reason.is_empty() and not _is_maxed
		_stamp_btn.disabled = not _can_research
		_stamp_btn.queue_redraw()
		if _blueprint_canvas != null:
			_blueprint_canvas.queue_redraw()

	func _tick_table(dt: float) -> void:
		if _stamp_press_t > 0.0:
			_stamp_press_t = maxf(0.0, _stamp_press_t - dt * 3.8)
			_stamp_btn.queue_redraw()
		for did in _row_btns:
			var b: Button = _row_btns[did]
			if is_instance_valid(b) and step_hover_map(_hover_t, String(did), String(did) == _selected_id or b.is_hovered(), dt):
				b.queue_redraw()
		if motion_enabled and _blueprint_canvas != null:
			_blueprint_canvas.queue_redraw()
			_stamp_btn.queue_redraw()

	func _draw_scroll_band(btn: Button, did: String, icon_k: String, nm: String, lv: int, max_lv: int, sum_t: String, is_sel: bool) -> void:
		var w := btn.size.x
		var h := btn.size.y
		var hov := btn.is_hovered()
		var ht := 1.0 if is_sel else float(_hover_t.get(did, 1.0 if hov else 0.0))
		var accent: Color = ScrollBlueprint.DOCTRINE_ACCENTS.get(did, Color("a83223"))
		var shift_x := 4.0 * ht
		var r := Rect2(2.0 + shift_x, 3.0, w - 12.0 - shift_x, h - 6.0)
		if is_sel:
			btn.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0.24, 0.14, 0.08, 0.14))
			btn.draw_rect(r, Color("fbf4e4", 0.96))
			btn.draw_rect(Rect2(r.position.x, r.position.y, 4.5, r.size.y), accent)
			btn.draw_rect(Rect2(r.position.x + 4.5, r.position.y, r.size.x - 4.5, 1.5), Color(accent.r, accent.g, accent.b, 0.45))
			# Swallowtail silk bookmark arrow pointing into the right blueprint fold!
			var tip_y := r.get_center().y
			var arrow_pts := PackedVector2Array([
				Vector2(r.end.x, tip_y - 9.0),
				Vector2(r.end.x + 9.0, tip_y),
				Vector2(r.end.x, tip_y + 9.0),
			])
			btn.draw_colored_polygon(arrow_pts, accent)
		else:
			btn.draw_rect(r, Color("eee2c9", lerpf(0.50, 0.85, ht)))
			btn.draw_rect(Rect2(r.position.x, r.end.y - 1.5, r.size.x, 1.0), Color(0.42, 0.30, 0.20, 0.22))

		# Left carved ink medallion holding the doctrine pixel icon
		var mc := Vector2(r.position.x + 30.0, r.get_center().y)
		if is_sel:
			ShopCraftChrome.draw_soft_glow(btn, mc, 24.0, Color(accent.r, accent.g, accent.b, 0.24))
		btn.draw_circle(mc, 19.0, Color("f6eedc") if is_sel else Color("e4d5b7"))
		btn.draw_arc(mc, 19.0, 0.0, TAU, 22, accent if is_sel else Color("8a7052", 0.45), 1.6, true)
		var ico: Texture2D = UIIcons.texture_at(icon_k, 24, &"light_color")
		if ico != null:
			btn.draw_texture_rect(ico, Rect2(roundf(mc.x - 12.0), roundf(mc.y - 12.0), 24.0, 24.0), false)

		var fh := Typography.HEADING
		var fc := Typography.CAPTION
		var tx := r.position.x + 58.0
		if fh != null:
			var name_w := Typography.draw_text(btn, fh, Vector2(tx, r.position.y + 27.0), nm, 15, UI.INK)
			Typography.draw_level(btn, Vector2(tx + name_w + float(Typography.field_gap(15)), r.position.y + 27.0), lv, 14, accent if is_sel else Color("6e563f"))
		# Compact 5-seal mini pips at top-right of slip
		for si in range(max_lv):
			var px := r.end.x - 56.0 + float(si) * 9.5
			var py := r.position.y + 18.0
			var filled := si < lv
			btn.draw_rect(Rect2(px, py, 6.5, 6.5), Color("b83422") if filled else Color(0.45, 0.35, 0.25, 0.22))
		if fc != null:
			var sum_disp := clamp_text_width(fc, sum_t, 11, r.size.x - 68.0)
			Typography.draw_text(btn, fc, Vector2(tx, r.position.y + 52.0), sum_disp, 11, Color("5c4a38"))
		if lv >= max_lv:
			var sc := Vector2(r.end.x - 18.0, r.end.y - 18.0)
			btn.draw_circle(sc, 10.5, Color("a83223", 0.88))
			if fc != null:
				Typography.draw_text(btn, fc, Vector2(sc.x - 5.5, sc.y + 4.0), GameText.forge_ui("forge_scroll.max_seal"), 11, Color("faf0d8"))

	func _draw_blueprint_canvas() -> void:
		ScrollBlueprint.draw_blueprint_fold(_blueprint_canvas, _selected_doc, _can_research, _clock, motion_enabled, _seal_target_hovered)

	func _draw_stamp_box() -> void:
		ScrollBlueprint.draw_wooden_hanko(_stamp_btn, _stamp_label, _can_research, _stamp_press_t, _clock, motion_enabled)


## ── 4. 战备药油铜釜特写台（杉木药架 + 实时变色沸腾铜釜 + 火门铁牌 + 拖瓶倾倒军旗）──
class CauldronTable extends ForgeCloseupBase:
	signal oil_selected(oil_id: String)
	signal brew_triggered
	signal apply_team_triggered(team_idx: int, brew_direct: bool)

	var _oils: Array = []
	var _team_oils: Array = []
	var _selected_id := "whetstone"
	var _selected_oil := {}
	var _can_brew := false
	var _bottle_btns := {}
	var _banner_btns: Array[Button] = []
	var _firebox_btn: Button
	var _effect_lbl: Label
	var _cost_row: HBoxContainer
	var _reason_lbl: Label

	var _bubbles: Array[Dictionary] = []
	var _hover_t := {}
	var _dragging_oil_idx := -1
	var _dragging_oil_id := ""
	var _drag_origin := Vector2.ZERO
	var _drag_pos := Vector2.ZERO
	var _drag_prev_x := 0.0
	var _drag_tilt := 0.0
	var _drag_active := false
	var _pour_banner_idx := -1
	var _pour_anim_t := 0.0

	func _init() -> void:
		_setup_stage("oils", 3)
		for i in range(9):
			_bubbles.append({
				"rx": _rng.randf_range(-0.78, 0.78),
				"ry": _rng.randf_range(-0.62, 0.62),
				"phase": _rng.randf_range(0.0, 1.0),
				"spd": _rng.randf_range(0.45, 0.95),
				"rad": _rng.randf_range(3.5, 8.5),
			})
		_build_table()

	func get_primary_control() -> Button:
		return _firebox_btn

	func get_cost_row() -> HBoxContainer:
		return _cost_row

	func reset_transient_state() -> void:
		_dragging_oil_idx = -1
		_dragging_oil_id = ""
		_drag_active = false
		_drag_tilt = 0.0
		_pour_anim_t = 0.0
		if _fx_layer != null:
			_fx_layer.queue_redraw()

	func _build_table() -> void:
		var cubby_xs := [123.0, 350.0, 574.0, 797.0]
		for i in range(4):
			var btn := Button.new()
			btn.name = "OilShelfCubby_%d" % i
			btn.position = Vector2(cubby_xs[i], 76.0)
			btn.size = Vector2(204.0, 188.0)
			prep_hit_button(btn)
			var idx := i
			btn.draw.connect(func(): _draw_bottle_cubby(btn, idx))
			btn.gui_input.connect(func(ev: InputEvent): _on_bottle_gui_input(ev, idx, btn))
			add_child(btn)
			_bottle_btns[i] = btn

		_firebox_btn = Button.new()
		_firebox_btn.name = "CauldronFirebox"
		_firebox_btn.position = Vector2(444, 428)
		_firebox_btn.size = Vector2(232, 88)
		prep_hit_button(_firebox_btn)
		_firebox_btn.draw.connect(_draw_firebox_overlay)
		_firebox_btn.pressed.connect(func():
			if _can_brew:
				brew_triggered.emit()
			else:
				sound_requested.emit("locked_thud"))
		_firebox_btn.mouse_entered.connect(func(): _firebox_btn.queue_redraw())
		_firebox_btn.mouse_exited.connect(func(): _firebox_btn.queue_redraw())
		add_child(_firebox_btn)

		var slip := make_focus_slip_panel(true)
		slip.position = Vector2(764, 282)
		slip.custom_minimum_size = Vector2(292, 74)
		add_child(slip)
		var scol := VBoxContainer.new()
		scol.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(scol, 5)
		slip.add_child(scol)

		_effect_lbl = Label.new()
		_effect_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(_effect_lbl, &"heading", 13)
		UI.set_ink(_effect_lbl, Color("faf0d8"))
		scol.add_child(_effect_lbl)

		_cost_row = HBoxContainer.new()
		_cost_row.name = "OilCostRow"
		_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.set_spacing(_cost_row, 12)
		scol.add_child(_cost_row)

		_reason_lbl = Label.new()
		_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Typography.apply(_reason_lbl, &"caption", 11)
		UI.set_ink(_reason_lbl, COST_SHORTAGE_COLOR)
		_reason_lbl.visible = false
		scol.add_child(_reason_lbl)

		var banner_xs := [108.0, 576.0]
		for t in GameCatalogView.EXPEDITION_TEAMS:
			var b := Button.new()
			b.name = "WarBanner_%d" % t
			b.position = Vector2(banner_xs[t], 544.0)
			b.size = Vector2(436.0, 116.0)
			prep_hit_button(b)
			var tidx := t
			b.draw.connect(func(): _draw_war_banner(b, tidx))
			b.pressed.connect(func(): _trigger_banner(tidx))
			b.mouse_entered.connect(func(): b.queue_redraw())
			b.mouse_exited.connect(func(): b.queue_redraw())
			add_child(b)
			_banner_btns.append(b)

	func fire_brew_fx() -> void:
		trigger_impact(3.0, 1.0)
		spawn_ring(Vector2(560, 332), 108.0, _oil_tint.lightened(0.40), 0.48)
		spawn_burst(Vector2(560, 332), 22, [_oil_tint.lightened(0.32), Color("fff0c2"), _oil_tint], -90.0, 35.0, 115.0, -PI * 0.88, -PI * 0.12, 6.0)
		spawn_callout(Vector2(560, 294), "+1", _oil_tint.lightened(0.55))
		sound_requested.emit("oil_brew")

	func fire_pour_fx(team_idx: int) -> void:
		_pour_banner_idx = team_idx
		_pour_anim_t = 1.0 if motion_enabled else 0.0
		trigger_impact(2.5, 0.85)
		var bx := 326.0 if team_idx == 0 else 794.0
		spawn_ring(Vector2(bx, 602), 84.0, _oil_tint.lightened(0.38), 0.44)
		spawn_burst(Vector2(bx, 588), 20, [_oil_tint.lightened(0.35), _oil_tint, Color("fff3cc")], 160.0, 45.0, 130.0)
		spawn_seal_bloom(Vector2(bx + 110.0, 602.0), GameText.forge_ui("forge_page.fill_oils_cauldron"), _oil_tint)
		sound_requested.emit("oil_pour")

	func present_state(data: Dictionary) -> void:
		_oils = data.oils
		_team_oils = data.team_oils
		_selected_id = String(data.selected_id)
		_selected_oil = data.selected_oil
		_can_brew = bool(data.can_brew)
		if not _selected_oil.is_empty():
			_oil_tint = Color(String(_selected_oil.get("accent", "c25036")))
			UI.set_copy(_effect_lbl, CopyFormat.join_meta([String(_selected_oil.name), String(_selected_oil.effect_text), GameText.forge_ui("forge_oil.wins_badge") % int(_selected_oil.charges)]))
		fill_cost_row(_cost_row, data.costs, data.stock, true, false)
		var reason := String(data.reason)
		UI.set_copy(_reason_lbl, reason)
		_reason_lbl.visible = not reason.is_empty()
		for i in _bottle_btns:
			(_bottle_btns[i] as Control).queue_redraw()
		for b in _banner_btns:
			b.queue_redraw()
		_firebox_btn.disabled = not _can_brew
		_firebox_btn.queue_redraw()

	func _is_same_oil_full(team_idx: int) -> bool:
		if _selected_oil.is_empty():
			return false
		var to: Dictionary = _team_oils[team_idx] if team_idx < _team_oils.size() else {}
		var cur_oid := String(to.get("id", ""))
		var charges := int(to.get("charges", 0))
		var full_charges := int(_selected_oil.get("charges", 3))
		return cur_oid == _selected_id and charges >= full_charges

	func _trigger_banner(team_idx: int) -> void:
		if _selected_oil.is_empty():
			return
		var apply_offers: Array = _selected_oil.get("apply_actions", [])
		var a_ok := team_idx < apply_offers.size() and bool(apply_offers[team_idx].ok)
		var stock_n := int(_selected_oil.stock)
		var to: Dictionary = _team_oils[team_idx] if team_idx < _team_oils.size() else {}
		var locked := bool(to.get("locked", false))
		var same_full := _is_same_oil_full(team_idx)
		var brew_direct := (not a_ok) and (not same_full) and stock_n <= 0 and (not locked) and _can_brew
		if (a_ok and not same_full) or brew_direct:
			apply_team_triggered.emit(team_idx, brew_direct)
		else:
			sound_requested.emit("locked_thud")

	func _on_bottle_gui_input(ev: InputEvent, idx: int, btn: Button) -> void:
		if idx >= _oils.size():
			return
		var oil: Dictionary = _oils[idx]
		var oid := String(oil.id)
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := ev as InputEventMouseButton
			if mb.pressed:
				_dragging_oil_idx = idx
				_dragging_oil_id = oid
				_drag_origin = btn.position + mb.position
				_drag_pos = _drag_origin
				_drag_prev_x = _drag_origin.x
				_drag_tilt = 0.0
				_drag_active = false
				if _selected_id != oid:
					sound_requested.emit("cork_pop")
					oil_selected.emit(oid)
			else:
				if _drag_active and _dragging_oil_id == oid:
					var drop_p := btn.position + mb.position
					for t in _banner_btns.size():
						var b: Button = _banner_btns[t]
						if Rect2(b.position, b.size).has_point(drop_p):
							_trigger_banner(t)
							break
				_dragging_oil_idx = -1
				_dragging_oil_id = ""
				_drag_active = false
				_drag_tilt = 0.0
				if _fx_layer != null:
					_fx_layer.queue_redraw()
		elif ev is InputEventMouseMotion and _dragging_oil_id == oid:
			var cur := btn.position + (ev as InputEventMouseMotion).position
			var dx := cur.x - _drag_prev_x
			_drag_prev_x = cur.x
			_drag_pos = cur
			if motion_enabled:
				_drag_tilt = clampf(lerpf(_drag_tilt, clampf(dx * 0.018, -0.24, 0.24), 0.35), -0.24, 0.24)
			if cur.distance_to(_drag_origin) > 12.0:
				_drag_active = true
				for b in _banner_btns:
					b.queue_redraw()
				if _fx_layer != null:
					_fx_layer.queue_redraw()

	func _tick_table(dt: float) -> void:
		if _pour_anim_t > 0.0:
			_pour_anim_t = maxf(0.0, _pour_anim_t - dt * 1.9)
			if _pour_banner_idx >= 0 and _pour_banner_idx < _banner_btns.size():
				_banner_btns[_pour_banner_idx].queue_redraw()
		if absf(_drag_tilt) > 0.004:
			_drag_tilt = move_toward(_drag_tilt, 0.0, dt * 2.2)
		for idx in _bottle_btns:
			var i := int(idx)
			var b: Button = _bottle_btns[idx]
			var is_sel: bool = i < _oils.size() and String(_oils[i].id) == _selected_id
			if step_hover_map(_hover_t, i, is_sel or b.is_hovered(), dt):
				b.queue_redraw()

	func _draw_bottle_cubby(btn: Button, idx: int) -> void:
		if idx >= _oils.size():
			return
		var oil: Dictionary = _oils[idx]
		var oid := String(oil.id)
		var is_sel := (oid == _selected_id)
		var hov := btn.is_hovered()
		var ht := 1.0 if is_sel else float(_hover_t.get(idx, 1.0 if hov else 0.0))
		var stock := int(oil.stock)
		var acc := Color(String(oil.get("accent", "c25036")))
		var w := btn.size.x
		var shelf_y := 152.0
		var lift := 5.5 * ht
		if ht > 0.02:
			ShopCraftChrome.draw_soft_glow(btn, Vector2(w * 0.5, 92.0), 62.0, Color(acc.r, acc.g, acc.b, lerpf(0.0, 0.42 if is_sel else 0.22, ht)))
		btn.draw_rect(Rect2(w * 0.5 - 26.0, shelf_y - 4.0, 52.0, 6.0), Color(0.05, 0.02, 0.01, 0.48))
		var btex: Texture2D = InteriorArt.oil_bottle_texture(idx)
		if btex != null:
			var tint := Color.WHITE if stock > 0 or is_sel else Color(0.76, 0.72, 0.68, 0.78)
			btn.draw_texture_rect(btex, Rect2(roundf(w * 0.5 - 32.0), roundf(shelf_y - 96.0 - lift), 64.0, 96.0), false, tint)
		var tag_r := Rect2(w * 0.5 - 46.0, shelf_y + 4.0, 92.0, 30.0)
		btn.draw_rect(Rect2(tag_r.position + Vector2(0, 2), tag_r.size), Color(0.05, 0.02, 0.01, 0.42))
		btn.draw_rect(tag_r, Color("fcf4e4") if is_sel else Color("e8dcc2"))
		if is_sel:
			btn.draw_rect(Rect2(tag_r.position.x, tag_r.position.y, tag_r.size.x, 3.0), acc)
		var fc := Typography.CAPTION
		if fc != null:
			var label := CopyFormat.join_meta([String(oil.name).left(2), ("×%d" % stock) if stock > 0 else "—"])
			var lsz := Typography.text_size(fc, label, 11)
			Typography.draw_text(btn, fc, Vector2(roundf(tag_r.get_center().x - lsz.x * 0.5), tag_r.position.y + 19.0), label, 11, UI.INK)

	func _draw_firebox_overlay() -> void:
		var w := _firebox_btn.size.x
		var h := _firebox_btn.size.y
		var hov := _firebox_btn.is_hovered()
		if hov and _can_brew:
			ShopCraftChrome.draw_soft_glow(_firebox_btn, Vector2(w * 0.5, h * 0.5), 56.0, Color(1.0, 0.56, 0.20, 0.36))
		var fh := Typography.HEADING
		if fh != null:
			var is_unlocked := bool(_selected_oil.get("unlocked", true))
			var is_full := int(_selected_oil.get("stock", 0)) >= int(_selected_oil.get("cap", GameCatalogView.FORGE_OIL_STOCK_CAP))
			var txt := CopyFormat.join_meta([GameText.forge_ui("forge_oil.firebox_brew"), "+1"]) if _can_brew else (GameText.forge_ui("forge_oil.firebox_locked") % int(_selected_oil.get("camp", 1)) if not is_unlocked else (GameText.forge_ui("forge_oil.firebox_full") if is_full else GameText.forge_ui("forge_oil.firebox_shortage")))
			var tsz := Typography.text_size(fh, txt, 12)
			var plate_w := maxf(tsz.x + 22.0, 108.0)
			var pr := Rect2(roundf((w - plate_w) * 0.5), h - 24.0, plate_w, 22.0)
			_firebox_btn.draw_rect(pr, Color(0.08, 0.04, 0.02, 0.84))
			_firebox_btn.draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 1.5), Color("e8b25a", 0.58 if _can_brew else 0.22))
			var col := Color("fff4cf") if (_can_brew and hov) else (Color("f7dc9c") if _can_brew else Color("b59b84", 0.72))
			Typography.draw_text(_firebox_btn, fh, Vector2(roundf((w - tsz.x) * 0.5), h - 9.0), txt, 12, col)

	func _draw_war_banner(btn: Button, team_idx: int) -> void:
		var w := btn.size.x
		var h := btn.size.y
		var to: Dictionary = _team_oils[team_idx] if team_idx < _team_oils.size() else {}
		var active_name := String(to.get("name", ""))
		var charges := int(to.get("charges", 0))
		var has_oil := not active_name.is_empty() and charges > 0
		var locked := bool(to.get("locked", false))
		var apply_offers: Array = _selected_oil.get("apply_actions", [])
		var same_full := _is_same_oil_full(team_idx)
		var can_apply := (not same_full) and team_idx < apply_offers.size() and bool(apply_offers[team_idx].ok)
		var stock_n := int(_selected_oil.get("stock", 0))
		var brew_direct := (not can_apply) and (not same_full) and stock_n <= 0 and (not locked) and _can_brew
		var interactive := can_apply or brew_direct
		var hov := btn.is_hovered() and interactive
		var drag_over := _drag_active and interactive and Rect2(btn.position, btn.size).has_point(_drag_pos)

		var acc := Color("b8432e") if team_idx == 0 else Color("3c648f")
		var cloth := Color("f8f1e2") if (hov or drag_over) else (Color("f0e5ce") if has_oil else Color("e3d6bc"))
		if locked:
			cloth = Color("cec3ae")
		btn.draw_rect(Rect2(6.0, 8.0, w - 12.0, h - 14.0), cloth)
		btn.draw_rect(Rect2(6.0, 8.0, 6.0, h - 14.0), acc if not locked else Color("8a7c6c"))
		if has_oil or drag_over:
			ShopCraftChrome.draw_soft_glow(btn, Vector2(w * 0.5, h * 0.5), 110.0, Color(_oil_tint.r, _oil_tint.g, _oil_tint.b, 0.24 if drag_over else 0.12))
		# Silk-oil sheen wave sweeping across the banner cloth upon pouring!
		if _pour_banner_idx == team_idx and _pour_anim_t > 0.01:
			var prog := 1.0 - _pour_anim_t
			var wave_x := lerpf(16.0, w - 36.0, prog)
			var wave_a := sin(prog * PI) * 0.42
			btn.draw_rect(Rect2(wave_x - 28.0, 8.0, 56.0, h - 14.0), Color(_oil_tint.lightened(0.45).r, _oil_tint.lightened(0.45).g, _oil_tint.lightened(0.45).b, wave_a))
			btn.draw_rect(Rect2(wave_x - 8.0, 8.0, 16.0, h - 14.0), Color(1.0, 0.96, 0.86, wave_a * 0.85))
		var btex: Texture2D = UIIcons.texture_at("expedition/team_banner_%d" % team_idx, 32, &"light", &"default" if not locked else &"inactive")
		if btex != null:
			btn.draw_texture_rect(btex, Rect2(28.0, roundf((h - 32.0) * 0.5), 32.0, 32.0), false)
		var fh := Typography.HEADING
		var fc := Typography.CAPTION
		if fh != null:
			var base_name := String(to.get("label", Glossary.team_name(team_idx)))
			var tlbl := CopyFormat.join_meta([base_name, GameText.forge_ui("forge_wall.on_expedition")]) if locked else base_name
			Typography.draw_text(btn, fh, Vector2(76.0, 46.0), tlbl, 16, UI.INK if not locked else UI.MUTED)
		if fc != null:
			var sel_short := String(_selected_oil.get("name", "")).left(2)
			var cur_oid := String(to.get("id", ""))
			var sub := ""
			var scol := UI.MUTED
			if drag_over:
				sub = (GameText.forge_ui("forge_oil.banner_drop_swap") % sel_short) if (has_oil and cur_oid != _selected_id) else GameText.forge_ui("forge_oil.banner_drop_apply")
				scol = UI.SEAL
			elif hov and has_oil and interactive and cur_oid != _selected_id:
				sub = CopyFormat.join_meta([active_name.left(2), GameText.forge_ui("forge_oil.banner_hover_swap") % sel_short])
				scol = UI.SEAL
			elif has_oil:
				sub = CopyFormat.join_meta([active_name.left(2), GameText.forge_ui("forge_oil.wins_left") % charges])
				scol = UI.GREEN
			elif can_apply:
				sub = GameText.forge_ui("forge_oil.banner_apply")
				scol = UI.INK
			elif brew_direct:
				sub = GameText.forge_ui("forge_oil.banner_brew_apply")
				scol = UI.SEAL
			else:
				sub = GameText.forge_ui("forge_wall.on_expedition") if locked else GameText.forge_ui("forge_oil.banner_shortage")
				scol = UI.MUTED
			Typography.draw_text(btn, fc, Vector2(76.0, 74.0), sub, 12, scol)
		var max_pips := clampi(maxi(int(_selected_oil.get("charges", 3)), charges), 3, 5)
		var start_x := w - 28.0 - float(max_pips - 1) * 18.0
		var cy := h * 0.5
		for pi in max_pips:
			var px := start_x + float(pi) * 18.0
			var lit := has_oil and pi < charges
			btn.draw_circle(Vector2(px, cy), 6.0, Color("437846") if lit else Color(0.52, 0.45, 0.36, 0.28))
			if lit:
				btn.draw_circle(Vector2(px - 1.8, cy - 1.8), 2.0, Color("d8f5c9"))

	func _draw_table_fx(canvas: Control) -> void:
		var center := Vector2(560.0, 330.0)
		var rx := 124.0
		var ry := 22.0
		var pts := PackedVector2Array()
		for i in 28:
			var a := float(i) / 28.0 * TAU
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		canvas.draw_colored_polygon(pts, _oil_tint.darkened(0.18))
		var pts2 := PackedVector2Array()
		for i in 24:
			var a := float(i) / 24.0 * TAU
			pts2.append(center + Vector2(cos(a) * (rx * 0.72), sin(a) * (ry * 0.65)))
		canvas.draw_colored_polygon(pts2, _oil_tint.lightened(0.16))
		if motion_enabled:
			for b in _bubbles:
				var f := fposmod(_clock * float(b.spd) + float(b.phase), 1.0)
				var bx := center.x + float(b.rx) * rx * 0.78
				var by := center.y + float(b.ry) * ry * 0.65
				var rad := float(b.rad) * sin(f * PI)
				if rad > 0.8:
					canvas.draw_arc(Vector2(bx, by), rad, 0.0, TAU, 12, _oil_tint.lightened(0.55), 1.4, true)
			for s in 4:
				var sf := fposmod(_clock * 0.36 + float(s) * 0.25, 1.0)
				var sx := center.x + float(s - 1.5) * 44.0 + sin(_clock * 2.0 + float(s)) * 10.0
				var sy := center.y - 8.0 - sf * 56.0
				canvas.draw_rect(Rect2(sx - 10.0, sy, 20.0, 5.0), Color(_oil_tint.lightened(0.55).r, _oil_tint.lightened(0.55).g, _oil_tint.lightened(0.55).b, sin(sf * PI) * 0.30))
		if _drag_active and _dragging_oil_idx >= 0:
			var btex: Texture2D = InteriorArt.oil_bottle_texture(_dragging_oil_idx)
			if btex != null:
				canvas.draw_set_transform(_drag_pos, -0.72 + _drag_tilt, Vector2.ONE)
				canvas.draw_texture_rect(btex, Rect2(-32.0, -48.0, 64.0, 96.0), false)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				for b in _banner_btns:
					if Rect2(b.position, b.size).has_point(_drag_pos):
						for d in 3:
							var df := fposmod(_clock * 4.2 + float(d) * 0.33, 1.0)
							canvas.draw_circle(_drag_pos + Vector2(-20.0, 14.0 + df * 36.0), 3.5 * (1.0 - df * 0.4), _oil_tint.lightened(0.35))
						break
