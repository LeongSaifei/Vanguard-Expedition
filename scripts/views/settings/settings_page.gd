extends BoxContainer
## Handcrafted Japanese pixel study desk & dual-page open washi ledger for 旅途设置 (1120x700).
## Visual StyleBoxes/icons live in `settings_page_chrome.gd`; developer climate calibration in `settings_page_almanac.gd`.

const TweenSlots = preload("res://scripts/views/shared/rendering/tween_slots.gd")
const MotionGuard = preload("res://scripts/views/shared/rendering/motion_guard.gd")
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const AccountForm = preload("res://scripts/views/shared/widgets/account_form.gd")
const ACCOUNT_SECTION := 5
const DeskArt = preload("res://scripts/views/settings/settings_desk_art.gd")
const Chrome = preload("res://scripts/views/settings/settings_page_chrome.gd")
const AlmanacHelper = preload("res://scripts/views/settings/settings_page_almanac.gd")
const DESK_SHADER = preload("res://assets/ui/materials/settings_desk.gdshader")

signal handbook_requested(destination: String, topic: String)
signal developer_changed(enabled: bool)
signal atmosphere_chosen(channel: String, amount: Variant)
signal temperature_previewed(degrees: int)
signal date_chosen(date: Dictionary)
signal climate_chosen(season: int, weather: int)
signal occasion_chosen(festival_id: String, event_id: String)
signal climate_reset_requested
signal defaults_reset_requested
signal fps_chosen(fps: int)
signal daylight_mode_chosen(mode: String)
signal update_check_requested
signal update_download_requested(url: String)

const DAYLIGHT_MODES := ["cycle", "realtime", "day", "night"]
static var SECTIONS: Array = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/interface.json").data["settings_page.sections"])

const INK_RULE := Chrome.INK_RULE
const VERMILION := Chrome.VERMILION
const QUIET_DOT := Chrome.QUIET_DOT
const NOTE_INK := Chrome.NOTE_INK
const LINK_INK := Chrome.LINK_INK
const BRASS := Color("d4a44a")
const BRASS_HI := Color("f7dc8d")

var selected_section := 0
var compact := false
var advanced_open := false
var nav_buttons: Array[Button] = []

@onready var account := AccountForm.new()
@onready var nav_panel: PanelContainer = $Navigation
@onready var nav_body: BoxContainer = nav_panel.get_node("Body")
@onready var nav_list: BoxContainer = nav_body.get_node("Categories")
@onready var folio_plate: Control = nav_body.get_node("FolioPlate")
@onready var main_panel: PanelContainer = $Main
@onready var sections: Array[Node] = main_panel.get_node("Body/Pages").get_children()
@onready var display_content: VBoxContainer = sections[0].get_node("Content")
@onready var almanac: VBoxContainer = sections[1].get_node("Content")
@onready var progress_content: VBoxContainer = sections[2].get_node("Content")
@onready var controls_content: VBoxContainer = sections[3].get_node("Content")
@onready var developer_content: VBoxContainer = sections[4].get_node("Content")
@onready var editor: VBoxContainer = almanac.get_node("Editor")
@onready var season_options: OptionButton = editor.get_node("Choices/Season/Options")
@onready var weather_options: OptionButton = editor.get_node("Choices/Weather/Options")
@onready var date_input: LineEdit = editor.get_node("DateRow/Input")
@onready var direction_options: OptionButton = editor.get_node("Choices/Direction/Options")
@onready var thunder_switch: CheckButton = almanac.get_node("ThunderRow/Value")
@onready var weather_icon: Control = almanac.get_node("Summary/WeatherBadge/Box/Icon")
var occasion_options: OptionButton
var _occasion_entries: Array[Dictionary] = []

var amount_rows := {}
var dragging_amounts := {}
var displayed_date := ""

var _desk_tex: ImageTexture
var _desk_mat: ShaderMaterial
var _elapsed := 0.0
var _motion_enabled := true
var _ui_audio: Node
var _motion_feedback: Node
var _last_season := 0
var _last_weather := 0
var _last_wind := 0.35
var _last_temp := 12.0
var _last_clock := "08:00"
var _last_rain_norm := 0.0
var _last_snow_norm := 0.0
@onready var seasonal_mode := OptionButton.new()
@onready var confirm_aptitude_reroll := CheckButton.new()
var _display_scale := 1.0
var _display_pinned := false
var _display_dock_pinned := true
var _display_reduced := false
var _bell_tex: Texture2D
var _bell_muted_tex: Texture2D
var _music_tex: Texture2D
var _music_muted_tex: Texture2D
var _camp_toys_card: PanelContainer
var _flip_tween: Tween
var _vernier_last_bucket := {}
var _dragging_sliders := {}

var camp_time: HSlider
var camp_time_label: Label
var restore_button: Button
var restore_hint: Label
var economy_button: Button
var economy_repair_button: Button
var economy_summary: Label
var _update_status_lbl: Label
var _update_action_btn: Button
var _update_download_url := ""
var _update_available := false


func _ready() -> void:
	seasonal_mode.name = "SeasonalMode"
	for key: String in ["seasonal.compact", "seasonal.full", "seasonal.silent"]:
		seasonal_mode.add_item(GameText.settings_ui(key))
	seasonal_mode.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	display_content.add_child(seasonal_mode)
	display_content.move_child(seasonal_mode, display_content.get_node("AudioGap").get_index())
	confirm_aptitude_reroll.name = "ConfirmAptitudeReroll"
	confirm_aptitude_reroll.set_pressed_no_signal(true)
	confirm_aptitude_reroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	confirm_aptitude_reroll.accessibility_name = GameText.settings_ui("settings_page.confirm_aptitude_reroll")
	display_content.add_child(confirm_aptitude_reroll)
	display_content.move_child(confirm_aptitude_reroll, display_content.get_node("AudioGap").get_index())
	var controls := Bindings.collect(self, "game_ref")
	camp_time = controls.camp_time
	camp_time_label = controls.camp_time_label
	restore_button = controls.restore_progress
	restore_hint = controls.restore_hint
	economy_button = controls.economy_toggle
	economy_repair_button = controls.economy_repair
	economy_summary = controls.economy_summary
	MotionGuard.bind(self, _sync_process, false)
	add_theme_constant_override("separation", 0)
	_desk_mat = ShaderMaterial.new()
	_desk_mat.shader = DESK_SHADER
	material = _desk_mat
	_setup_ledger_chrome()
	_setup_pages()
	Chrome.mount_handbook(self, controls_content)
	account.name = "GameAccount"
	sections[ACCOUNT_SECTION].get_node("Content").add_child(account)
	_connect_controls()
	select_section(0, true)
	_arrange.call_deferred()
	_sync_process()


func _sync_process() -> void:
	set_process(false)


func _draw() -> void:
	if _desk_tex == null:
		_desk_tex = DeskArt.get_texture()
	if _desk_tex != null and size.x > 16.0 and size.y > 16.0:
		draw_texture_rect(_desk_tex, Rect2(Vector2.ZERO, size), false)


func _draw_folio_numeral() -> void:
	if size.x < 600.0 or size.y < 300.0:
		return
	var numerals := [
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals"),
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals_2"),
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals_3"),
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals_4"),
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals_5"),
		GameText.settings_ui("settings_page.draw_folio_numeral.numerals_6"),
	]
	if selected_section < 0 or selected_section >= numerals.size():
		return
	var f := get_theme_font("font", "SectionLabel")
	if f == null:
		f = get_theme_font("font", "CaptionLabel")
	if f == null:
		return
	var text: String = numerals[selected_section]
	var fsize := 12
	var sz := UI.Typography.text_size(f, text, fsize)
	var seal_left_x := size.x * float(DeskArt.BOOK_R - 41) / float(DeskArt.W) - main_panel.position.x
	var seal_mid_y := size.y * float(DeskArt.BOOK_B - 31) / float(DeskArt.H) - main_panel.position.y
	UI.Typography.draw_text(main_panel, f, Vector2(floorf(seal_left_x - sz.x - 10.0), floorf(seal_mid_y + 4.5)), text, fsize, Color(0.45, 0.34, 0.23, 0.58))


func bind_feedback(audio: Node, motion: Node) -> void:
	_ui_audio = audio
	_motion_feedback = motion


func set_motion_enabled(enabled: bool) -> void:
	_motion_enabled = enabled
	preload("res://scripts/views/shared/rendering/ui_motion.gd").set_global_motion(enabled)
	if is_instance_valid(folio_plate):
		folio_plate.motion_enabled = enabled
		if folio_plate.has_method("_sync_process"):
			folio_plate._sync_process()
	_sync_process()


func sync_display_preview(scale_val: float, pinned: bool, reduced: bool, dock_pinned := true) -> void:
	_display_scale = scale_val
	_display_pinned = pinned
	_display_dock_pinned = dock_pinned
	_display_reduced = reduced
	if is_instance_valid(folio_plate):
		folio_plate.sync_display(scale_val, pinned, reduced, dock_pinned)
	_sync_process()


func show_volume(percent: int) -> void:
	var vol := clampi(percent, 0, 100)
	var row: HBoxContainer = display_content.get_node("VolumeRow")
	var amount: Label = row.get_node("Amount")
	UI.set_copy(amount, GameText.settings_ui("settings_page.show_volume.amount_text") if vol <= 0 else "%d%%" % vol)
	UI.set_ink(amount, UI.SEAL if vol <= 0 else NOTE_INK)
	var mute_btn: Button = row.get_node("MuteButton")
	mute_btn.icon = _bell_muted_tex if vol <= 0 else _bell_tex


func show_bgm_volume(percent: int) -> void:
	var vol := clampi(percent, 0, 100)
	var row: HBoxContainer = display_content.get_node("MusicRow")
	var amount: Label = row.get_node("Amount")
	UI.set_copy(amount, GameText.settings_ui("settings_page.show_volume.amount_text") if vol <= 0 else "%d%%" % vol)
	UI.set_ink(amount, UI.SEAL if vol <= 0 else NOTE_INK)
	var mute_btn: Button = row.get_node_or_null("MuteButton")
	if mute_btn != null:
		mute_btn.icon = _music_muted_tex if vol <= 0 else _music_tex


func show_fps(fps: int) -> void:
	var is_30 := fps <= 30
	var choices: Node = display_content.get_node("Scale/FpsChoices")
	choices.get_node("Fps60").set_pressed_no_signal(not is_30)
	choices.get_node("Fps30").set_pressed_no_signal(is_30)


func show_daylight_mode(mode: String) -> void:
	AlmanacHelper.show_daylight_mode(self, mode)


func show_archive_meta(text: String) -> void:
	UI.set_copy(progress_content.get_node("ArchiveStrip/Row/ArchiveMeta"), text)


func show_save_status(status: String, alert := false) -> void:
	var lbl: Label = progress_content.get_node("ArchiveStrip/Row/SettingsSave")
	UI.set_copy(lbl, status)
	UI.set_ink(lbl, UI.ORANGE if alert else NOTE_INK)


func sync_archive_preview(failed: bool, testing: bool, has_backup: bool) -> void:
	if is_instance_valid(folio_plate):
		folio_plate.sync_archive(failed, testing, has_backup)


func sync_economy_preview(active: bool, polluted: bool) -> void:
	if is_instance_valid(folio_plate):
		folio_plate.sync_economy(active, polluted)


func play_book_open() -> void:
	_play_sound("book_open")


func _play_sound(kind: String, vol := -17.0) -> void:
	if _ui_audio == null:
		return
	if _ui_audio.has_method("play_settings"):
		_ui_audio.play_settings(kind)
	elif _ui_audio.has_method("play"):
		_ui_audio.play(kind, vol)


func _bind_vernier_slider_audio(slider: HSlider, key: String, bucket_step: float) -> void:
	slider.drag_started.connect(func():
		_dragging_sliders[key] = true
		_vernier_last_bucket[key] = int(floorf(slider.value / bucket_step)))
	slider.value_changed.connect(func(val: float):
		if not bool(_dragging_sliders.get(key, false)):
			return
		var bucket := int(floorf(val / bucket_step))
		if bucket != int(_vernier_last_bucket.get(key, bucket)):
			_vernier_last_bucket[key] = bucket
			_play_sound("vernier_tick"))
	slider.drag_ended.connect(func(_changed: bool):
		_dragging_sliders.erase(key)
		_vernier_last_bucket.erase(key))


func _setup_ledger_chrome() -> void:
	UI.set_panel_style(nav_panel, StyleBoxEmpty.new())
	UI.set_panel_style(main_panel, StyleBoxEmpty.new())
	main_panel.draw.connect(_draw_folio_numeral)
	nav_body.get_node("BrandHeader/Brand").add_theme_color_override("font_color", UI.INK)
	for rule in [nav_body.get_node("BrandRule"), nav_body.get_node("SpineRule")]:
		rule.draw.connect(func():
			var w: float = rule.size.x
			if w > 12.0:
				rule.draw_rect(Rect2(4.0, 0.0, w - 8.0, 1.0), Color(0.35, 0.25, 0.16, 0.20))
				rule.draw_rect(Rect2(w * 0.5 - 12.0, 0.0, 24.0, 1.5), Color(0.62, 0.26, 0.20, 0.45)))
	var ver_lbl: Label = nav_body.get_node("Version")
	UI.set_ink(ver_lbl, UI.MUTED)
	if OS.has_feature("editor"):
		UI.set_copy(ver_lbl, GameText.settings_ui("settings_page.update.development"))
	else:
		UI.set_copy(ver_lbl, GameText.settings_ui("settings_page.setup_ledger_chrome.version_text") + str(ProjectSettings.get_setting("application/config/version", "0.1.0")))
		_mount_update_controls(ver_lbl)
	for i in SECTIONS.size():
		var button: Button = nav_list.get_child(i)
		nav_buttons.append(button)
		button.set_meta("ui_custom_audio", true)
		button.toggle_mode = true
		UI.set_copy(button, SECTIONS[i].title)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UI.button_icon(button, SECTIONS[i].icon, 18)
		button.pressed.connect(select_section.bind(i))
		button.mouse_entered.connect(func():
			if i != selected_section and not button.disabled:
				_play_sound("ema_hover"))
	for node in find_children("*", "CanvasItem", true, false):
		if node is Button or node is TextureRect or node is HSlider:
			node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _setup_pages() -> void:
	var section_pad := StyleBoxEmpty.new()
	section_pad.content_margin_left = 14.0
	section_pad.content_margin_bottom = 6.0

	var archive_cards: Node = progress_content.get_node("ArchiveCards")
	var backup_card: PanelContainer = archive_cards.get_node("BackupCard")
	var new_card: PanelContainer = archive_cards.get_node("NewCard")
	var action_cards: Node = controls_content.get_node("ActionCards")
	var section_headings := [
		display_content.get_node("VisualHeading"),
		display_content.get_node("AudioHeading"),
		almanac.get_node("ClimateHeading"),
		backup_card.get_node("Body/BackupHeading"),
		new_card.get_node("Body/NewHeading"),
		controls_content.get_node("NavCard/Body/Heading"),
		action_cards.get_node("CameraCard/Body/Heading"),
		action_cards.get_node("WindowCard/Body/Heading"),
		developer_content.get_node("TestHeading"),
		developer_content.get_node("SummaryHeading"),
	]
	for h in section_headings:
		h.add_theme_stylebox_override("normal", section_pad)
		var is_danger: bool = (h.name == "NewHeading")
		if is_danger:
			UI.set_ink(h, UI.SEAL)
		else:
			h.theme_type_variation = &"InkSectionTitle"
		Chrome.attach_section_heading_ornament(h, is_danger)

	var almanac_hdr: Control = almanac.get_node("SummaryHeader")
	var layout_hdr: Control = display_content.get_node("LayoutHeader")
	var save_hdr: Control = progress_content.get_node("SaveHeader")
	for pair in [
		[almanac_hdr, almanac_hdr.get_node("SummaryHeading")],
		[layout_hdr, layout_hdr.get_node("LayoutHeading")],
		[save_hdr, save_hdr.get_node("SaveHeading")],
	]:
		Chrome.attach_header_bar(pair[0], pair[1], section_pad)

	var scale_row: Node = display_content.get_node("Scale")
	var vol_row: Node = display_content.get_node("VolumeRow")
	var music_row: Node = display_content.get_node("MusicRow")
	var archive_strip: PanelContainer = progress_content.get_node("ArchiveStrip")
	for n in [
		scale_row.get_node("Copy/Note"), scale_row.get_node("FpsLabel"),
		display_content.get_node("Pinned/Copy/Note"), display_content.get_node("Motion/Copy/Note"),
		display_content.get_node("Companion/Copy/Note"), vol_row.get_node("Amount"),
		music_row.get_node("Amount"), display_content.get_node("UiSfxRow/Copy/Note"),
		almanac.get_node("DaylightRow/Copy/Note"), almanac.get_node("ThunderRow/Copy/Note"),
		almanac.get_node("PrecipitationRow/Copy/Note"), almanac.get_node("LeavesRow/Copy/Note"),
		almanac.get_node("FestivalDecorRow/Copy/Note"), archive_strip.get_node("Row/SettingsSave"),
		backup_card.get_node("Body/RestoreHint"), new_card.get_node("Body/NewNote"),
		developer_content.get_node("TestNote"),
	]:
		n.theme_type_variation = &"WashiCaptionMuted"
	for sep in [save_hdr.get_node("Sep1"), save_hdr.get_node("Sep2")]:
		UI.set_ink(sep, Color(0.45, 0.35, 0.24, 0.35))

	for row in [
		scale_row, display_content.get_node("Pinned"), display_content.get_node("Motion"),
		vol_row, music_row, almanac.get_node("DaylightRow"), almanac.get_node("ThunderRow"),
		almanac.get_node("PrecipitationRow"), almanac.get_node("LeavesRow"),
	]:
		Chrome.attach_washi_row_rule(row)
	for tail_row in [display_content.get_node("Companion"), display_content.get_node("UiSfxRow"), almanac.get_node("FestivalDecorRow")]:
		Chrome.attach_row_hover_wash(tail_row)

	for button in scale_row.get_node("FpsChoices").get_children():
		Chrome.style_carved_selector(button, 10.0)

	_bell_tex = UIIcons.texture_at("audio", 18)
	_bell_muted_tex = UIIcons.texture_at("mute", 18)
	_music_tex = Chrome.make_music_note_icon(false)
	_music_muted_tex = Chrome.make_music_note_icon(true)
	var mute_btn: Button = vol_row.get_node("MuteButton")
	mute_btn.icon = _bell_tex
	mute_btn.expand_icon = true
	mute_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mute_btn.add_theme_constant_override("icon_max_width", 18)
	Chrome.style_bell_mute_button(mute_btn)
	var bgm_mute_btn: Button = music_row.get_node("MuteButton")
	bgm_mute_btn.icon = _music_tex
	bgm_mute_btn.expand_icon = true
	bgm_mute_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bgm_mute_btn.add_theme_constant_override("icon_max_width", 18)
	Chrome.style_bell_mute_button(bgm_mute_btn)
	display_content.get_node("UiSfxRow/Icon").texture = Chrome.make_channel_icon()

	var vol_track := Chrome.GaugeTrackStyle.new()
	vol_track.mode = "volume"
	vol_track.content_margin_top = 4.0
	vol_track.content_margin_bottom = 4.0
	var vol_fill := UI.box("b88e44", "b88e44", 2, 0)
	vol_fill.content_margin_top = 3.5
	vol_fill.content_margin_bottom = 3.5
	var grab_norm := Chrome.make_vernier_grabber(false)
	var grab_hi := Chrome.make_vernier_grabber(true)
	for vol_slider: HSlider in [vol_row.get_node("Slider"), music_row.get_node("Slider")]:
		vol_slider.add_theme_stylebox_override("slider", vol_track)
		vol_slider.add_theme_icon_override("grabber", grab_norm)
		vol_slider.add_theme_icon_override("grabber_highlight", grab_hi)
		vol_slider.add_theme_stylebox_override("grabber_area", vol_fill)
		vol_slider.add_theme_stylebox_override("grabber_area_highlight", vol_fill)

	archive_strip.add_theme_stylebox_override("panel", UI.flat_box({
		"bg_color": Color("f4ecda"),
		"corner_radius_top_left": 3, "corner_radius_top_right": 3,
		"corner_radius_bottom_left": 3, "corner_radius_bottom_right": 3,
		"content_margin_left": 14.0, "content_margin_right": 14.0,
		"content_margin_top": 9.0, "content_margin_bottom": 9.0,
	}))
	archive_strip.get_node("Row/ArchiveMeta").theme_type_variation = &"WashiInkBodyLabel"
	archive_strip.draw.connect(func():
		if archive_strip.size.y > 10.0:
			archive_strip.draw_rect(Rect2(0.0, 6.0, 2.0, archive_strip.size.y - 12.0), Color(0.56, 0.44, 0.30, 0.42)))

	var summary_row: HBoxContainer = almanac.get_node("Summary")
	summary_row.draw.connect(func():
		var r := Rect2(Vector2.ZERO, summary_row.size)
		if r.size.x > 40.0 and r.size.y > 24.0:
			summary_row.draw_rect(r, Color("f4ecda"))
			summary_row.draw_rect(Rect2(0.0, 0.0, r.size.x, 1.0), Color(0.24, 0.17, 0.10, 0.08))
			summary_row.draw_rect(Rect2(0.0, r.size.y - 1.0, r.size.x, 1.0), Color(1.0, 0.98, 0.93, 0.60)))
	var cal_style := Chrome.CalendarCardStyle.new()
	cal_style.content_margin_left = 4.0
	cal_style.content_margin_right = 4.0
	cal_style.content_margin_top = 0.0
	cal_style.content_margin_bottom = 2.0
	var cal_card: Node = summary_row.get_node("Calendar")
	UI.set_panel_style(cal_card, cal_style)
	cal_card.get_node("Date/Month").add_theme_color_override("font_color", Color("faf4e6"))
	cal_card.get_node("Date/Day").add_theme_color_override("font_color", UI.INK)
	var report: Node = summary_row.get_node("Report")
	report.get_node("Conditions").add_theme_color_override("font_color", UI.INK)
	report.get_node("DateTime").add_theme_color_override("font_color", UI.MUTED)
	report.get_node("Wind").add_theme_color_override("font_color", UI.MUTED)

	var badge: PanelContainer = summary_row.get_node("WeatherBadge")
	var badge_box := StyleBoxEmpty.new()
	badge_box.content_margin_left = 12.0
	badge_box.content_margin_right = 10.0
	badge_box.content_margin_top = 6.0
	badge_box.content_margin_bottom = 6.0
	UI.set_panel_style(badge, badge_box)
	badge.draw.connect(func():
		if badge.size.y > 20.0:
			badge.draw_rect(Rect2(0.0, 12.0, 1.0, badge.size.y - 24.0), Color(0.35, 0.26, 0.17, 0.16)))
	badge.get_node("Box/Cadence").add_theme_color_override("font_color", UI.MUTED)
	var blessing_lbl: Label = almanac.get_node("BlessingLine")
	var bl_pad := StyleBoxEmpty.new()
	bl_pad.content_margin_left = 12.0
	bl_pad.content_margin_top = 1.0
	bl_pad.content_margin_bottom = 2.0
	blessing_lbl.add_theme_stylebox_override("normal", bl_pad)
	blessing_lbl.theme_type_variation = &"WashiGoldValueLabel"
	blessing_lbl.draw.connect(func():
		if blessing_lbl.visible and blessing_lbl.size.y > 8.0:
			blessing_lbl.draw_rect(Rect2(2.0, floorf((blessing_lbl.size.y - 4.0) * 0.5), 4.0, 4.0), Color("c49640")))
	almanac.get_node("ThunderRow/Icon").weather = 5
	almanac.get_node("PrecipitationRow/Icon").weather = 16
	almanac.get_node("LeavesRow/Icon").texture = Chrome.make_leaf_icon()
	almanac.get_node("FestivalDecorRow/Icon").texture = Chrome.make_lantern_icon()

	var ed_head: Label = editor.get_node("EditorHeader/Heading")
	var ed_pad := StyleBoxEmpty.new()
	ed_pad.content_margin_left = 26.0
	ed_pad.content_margin_top = 8.0
	ed_pad.content_margin_bottom = 2.0
	ed_head.theme_type_variation = &"InkSectionTitle"
	ed_head.add_theme_stylebox_override("normal", ed_pad)
	var reset_cli_btn: Button = editor.get_node("EditorHeader/ResetClimateAuto")
	Chrome.style_quiet_seal_link(self, reset_cli_btn)
	for st_name in ["normal", "hover", "pressed"]:
		var sb: StyleBox = reset_cli_btn.get_theme_stylebox(st_name)
		if sb != null:
			var adjusted := sb.duplicate() as StyleBox
			adjusted.content_margin_top = 7.0
			adjusted.content_margin_bottom = 1.0
			reset_cli_btn.add_theme_stylebox_override(st_name, adjusted)
	var err_pad := StyleBoxEmpty.new()
	err_pad.content_margin_left = 14.0
	var err_lbl: Label = editor.get_node("Error")
	err_lbl.theme_type_variation = &"VermilionStampLabel"
	err_lbl.add_theme_stylebox_override("normal", err_pad)
	editor.get_node("CampTime/TimeTag").add_theme_color_override("font_color", UI.MUTED)
	editor.draw.connect(Chrome.draw_editor_tray.bind(editor))
	Chrome.style_instrument_sliders(editor)

	var backup_pad := StyleBoxEmpty.new()
	backup_pad.content_margin_top = 10.0
	backup_pad.content_margin_bottom = 12.0
	backup_pad.content_margin_right = 8.0
	UI.set_panel_style(backup_card, backup_pad)
	var new_pad := StyleBoxEmpty.new()
	new_pad.content_margin_left = 16.0
	new_pad.content_margin_right = 14.0
	new_pad.content_margin_top = 10.0
	new_pad.content_margin_bottom = 12.0
	UI.set_panel_style(new_card, new_pad)
	new_card.draw.connect(func():
		var r := Rect2(Vector2.ZERO, new_card.size)
		if r.size.x > 20.0 and r.size.y > 20.0:
			new_card.draw_rect(r, Color(0.68, 0.28, 0.22, 0.042))
			new_card.draw_rect(Rect2(0.0, 6.0, 2.5, r.size.y - 12.0), Color(0.62, 0.26, 0.20, 0.38)))

	for card in [controls_content.get_node("NavCard"), action_cards.get_node("CameraCard"), action_cards.get_node("WindowCard")]:
		var cp := StyleBoxEmpty.new()
		cp.content_margin_top = 4.0
		cp.content_margin_bottom = 6.0
		UI.set_panel_style(card, cp)
	var keycap := Chrome.KeycapStyle.new()
	keycap.content_margin_left = 6.0
	keycap.content_margin_right = 6.0
	keycap.content_margin_top = 2.0
	keycap.content_margin_bottom = 4.0
	for key_label in controls_content.find_children("Key", "Label", true, false):
		key_label.add_theme_stylebox_override("normal", keycap)
		UI.set_ink(key_label, UI.INK)
	var icon_keycap := Chrome.KeycapStyle.new()
	icon_keycap.content_margin_left = 5.0
	icon_keycap.content_margin_right = 5.0
	icon_keycap.content_margin_top = 3.0
	icon_keycap.content_margin_bottom = 4.0
	for key_icon_box in controls_content.find_children("KeyIcon", "PanelContainer", true, false):
		UI.set_panel_style(key_icon_box, icon_keycap)
	for ctrl_row in controls_content.find_children("*", "HBoxContainer", true, false):
		if ctrl_row.name != "ActionCards":
			Chrome.attach_row_hover_wash(ctrl_row)
	Chrome.mount_camp_toys_footer(self, controls_content)

	var summary_lbl: Label = developer_content.get_node("EconomySummary")
	var ledger_box := Chrome.DaifukuchoLedgerStyle.new()
	ledger_box.content_margin_left = 20.0
	ledger_box.content_margin_right = 18.0
	ledger_box.content_margin_top = 18.0
	ledger_box.content_margin_bottom = 14.0
	summary_lbl.add_theme_stylebox_override("normal", ledger_box)
	UI.set_ink(summary_lbl, UI.INK)
	summary_lbl.add_theme_constant_override("line_spacing", 5)

	for opt in [seasonal_mode, scale_row.get_node("UiScale"), almanac.get_node("DaylightRow/Options"), season_options, weather_options, direction_options]:
		Chrome.style_carved_option(self, opt)

	var disp_actions: Node = display_content.get_node("Actions")
	var save_actions: Node = progress_content.get_node("SaveActions")
	var test_actions: Node = developer_content.get_node("TestActions")
	for button in [
		disp_actions.get_node("ResetWindows"), disp_actions.get_node("SetCompactButton"),
		disp_actions.get_node("HideToTrayButton"), editor.get_node("DateRow/Apply"),
		save_actions.get_node("RequestQuitButton"), backup_card.get_node("Body/RestoreProgress"),
		test_actions.get_node("EconomyToggle"), test_actions.get_node("EconomyLog"),
		test_actions.get_node("EconomyRepair"),
	]:
		UI.style_tablet_button(button, 12.0, 5.0)
	_mount_diagnostic_export_button()
	_mount_open_log_dir_button(save_hdr)
	for quiet_link in [
		almanac_hdr.get_node("OpenAlmanacButton"), layout_hdr.get_node("ResetDefaultsButton"),
		save_hdr.get_node("ExportSaveButton"), save_hdr.get_node("ImportSaveButton"),
		save_hdr.get_node("OpenSaveDirButton"),
	]:
		Chrome.style_quiet_seal_link(self, quiet_link)
	UI.button_icon(almanac_hdr.get_node("OpenAlmanacButton"), "almanac", 14)
	UI.button_icon(save_hdr.get_node("ExportSaveButton"), "export", 14)
	UI.button_icon(save_hdr.get_node("ImportSaveButton"), "import", 14)
	UI.style_seal_button(save_actions.get_node("EmitSaveButton"), 14.0, 5.0, false)
	UI.style_danger_button(new_card.get_node("Body/ConfirmNewGameButton"), 12.0, 5.0)
	Chrome.style_wood_toggle_bolts(_switches())


func _connect_controls() -> void:
	for button in _switches():
		button.set_meta("ui_custom_audio", true)
		button.toggled.connect(func(value: bool):
			sync_switches()
			_play_sound("bolt_on" if value else "bolt_off")
			_update_local_previews())

	_bind_vernier_slider_audio(display_content.get_node("VolumeRow/Slider"), "volume", 5.0)
	_bind_vernier_slider_audio(display_content.get_node("MusicRow/Slider"), "bgm_volume", 5.0)
	_bind_vernier_slider_audio(editor.get_node("CampTime/Slider"), "camp_time", 30.0)
	_sync_controls_keycaps()

	display_content.get_node("Scale/UiScale").item_selected.connect(func(index):
		var scales := [1.0, 0.85, 0.70, 0.50]
		_display_scale = scales[clampi(index, 0, scales.size() - 1)]
		_update_local_previews())

	resized.connect(_arrange)
	visibility_changed.connect(_arrange)
	folio_plate.triple_clicked.connect(func(): _change_developer_mode(not advanced_open))
	AlmanacHelper.connect_controls(self)

	display_content.get_node("LayoutHeader/ResetDefaultsButton").pressed.connect(func():
		defaults_reset_requested.emit())
	var fps_choices: Node = display_content.get_node("Scale/FpsChoices")
	var fps60: Button = fps_choices.get_node("Fps60")
	var fps30: Button = fps_choices.get_node("Fps30")
	fps60.set_meta("ui_custom_audio", true)
	fps30.set_meta("ui_custom_audio", true)
	fps60.pressed.connect(func():
		show_fps(60)
		_play_sound("wood")
		fps_chosen.emit(60))
	fps30.pressed.connect(func():
		show_fps(30)
		_play_sound("wood")
		fps_chosen.emit(30))
	var econ_btn: Button = developer_content.get_node("TestActions/EconomyToggle")
	econ_btn.set_meta("ui_custom_audio", true)
	econ_btn.pressed.connect(func(): _play_sound("brass_latch"))


func _update_local_previews() -> void:
	var pinned_row: Node = display_content.get_node("Pinned")
	_display_pinned = pinned_row.get_node("Value").button_pressed
	_display_dock_pinned = pinned_row.get_node("DockPinned").button_pressed
	_display_reduced = display_content.get_node("Motion/Value").button_pressed
	if is_instance_valid(folio_plate):
		folio_plate.sync_display(_display_scale, _display_pinned, _display_reduced, _display_dock_pinned)
		folio_plate.sync_climate(_last_season, _last_weather, _last_wind, _last_temp, _last_clock, thunder_switch.button_pressed)


func _switches() -> Array[CheckButton]:
	var pinned_row: Node = display_content.get_node("Pinned")
	var comp_row: Node = display_content.get_node("Companion")
	var sfx_row: Node = display_content.get_node("UiSfxRow")
	return [
		pinned_row.get_node("DockPinned"),
		pinned_row.get_node("Value"),
		display_content.get_node("Motion/Value"),
		comp_row.get_node("Bubbles"),
		comp_row.get_node("StartCompact"),
		confirm_aptitude_reroll,
		sfx_row.get_node("Value"),
		sfx_row.get_node("AmbientAudio"),
		sfx_row.get_node("Battle"),
		thunder_switch,
		almanac.get_node("PrecipitationRow/Value"),
		almanac.get_node("LeavesRow/Value"),
		almanac.get_node("FestivalDecorRow/Value"),
	]


func _apply_date() -> void:
	AlmanacHelper.apply_date(self)


func _change_developer_mode(enabled: bool) -> void:
	set_developer_mode(enabled)
	_play_sound("brass_latch")
	developer_changed.emit(enabled)


func set_developer_mode(enabled: bool) -> void:
	advanced_open = enabled
	editor.visible = enabled
	for n_name in ["ClimateGap", "ClimateHeading", "DaylightRow", "PrecipitationRow", "LeavesRow", "FestivalDecorRow"]:
		var node := almanac.get_node_or_null(n_name)
		if node != null:
			node.visible = not enabled
	editor.get_node("Error").hide()
	if not enabled and selected_section == 4:
		select_section(0, true)
	_arrange()


func show_conditions(state: Dictionary, season: int, weather: int) -> void:
	AlmanacHelper.show_conditions(self, state, season, weather)
	if not date_input.has_focus():
		date_input.text = displayed_date


func show_atmosphere(overrides: Dictionary, wind: float, rates: Vector2, temperature: float) -> void:
	AlmanacHelper.show_atmosphere(self, overrides, wind, rates, temperature)


func show_time(clock: String, temperature: float) -> void:
	AlmanacHelper.show_time(self, clock, temperature)


func show_occasion(fest_override: String, ev_override: String) -> void:
	AlmanacHelper.show_occasion(self, fest_override, ev_override)


func _arrange() -> void:
	if not is_node_ready():
		return
	compact = false
	vertical = false
	add_theme_constant_override("separation", 0)
	var spine_px := maxf(336.0, roundf(size.x * float(DeskArt.SPINE_X) / float(DeskArt.W))) if size.x > 600.0 else 364.0
	nav_panel.custom_minimum_size.x = spine_px
	nav_panel.size_flags_horizontal = Control.SIZE_FILL
	nav_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var nav_style_box: StyleBox = nav_panel.get_theme_stylebox("panel")
	if nav_style_box != null:
		nav_style_box.content_margin_left = 84.0
		nav_style_box.content_margin_right = 32.0
		nav_style_box.content_margin_top = 74.0
		nav_style_box.content_margin_bottom = 78.0
	var main_style: StyleBox = main_panel.get_theme_stylebox("panel")
	if main_style != null:
		main_style.content_margin_left = 44.0
		main_style.content_margin_right = 84.0
		main_style.content_margin_top = 76.0
		main_style.content_margin_bottom = 74.0

	nav_body.vertical = true
	UI.set_spacing(nav_body, 8)
	nav_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_list.vertical = true
	nav_buttons[4].visible = advanced_open
	folio_plate.custom_minimum_size.y = 118 if advanced_open else 156
	_sync_switches()

	var nav_focus := UI.ornament("00000000", "9e4232", 4, "focus")
	for i in nav_buttons.size():
		var button: Button = nav_buttons[i]
		var active := i == selected_section
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.set_copy(button, SECTIONS[i].title)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.theme_type_variation = "Button"
		button.custom_minimum_size.y = 36
		button.add_theme_stylebox_override("normal", Chrome.nav_style(active, false))
		button.add_theme_stylebox_override("hover", Chrome.nav_style(active, true))
		button.add_theme_stylebox_override("pressed", Chrome.nav_style(true, false))
		button.add_theme_stylebox_override("hover_pressed", Chrome.nav_style(true, true))
		button.add_theme_stylebox_override("focus", nav_focus)
		var text_col := UI.SEAL_PRESSED if active else UI.INK
		for col_key in ["font_color", "font_focus_color", "font_hover_color"]:
			button.add_theme_color_override(col_key, text_col)
		button.add_theme_color_override("font_pressed_color", UI.SEAL_PRESSED)
		button.add_theme_color_override("font_hover_pressed_color", UI.SEAL_PRESSED)

	queue_redraw()
	if is_instance_valid(main_panel):
		main_panel.queue_redraw()


func step_section(delta: int) -> bool:
	var next_idx := posmod(selected_section + delta, sections.size())
	if next_idx == 4 and not advanced_open:
		next_idx = posmod(next_idx + delta, sections.size())
	if next_idx == selected_section:
		return false
	select_section(next_idx, false)
	return true


func select_section(index: int, silent := false) -> void:
	if index < 0 or index >= sections.size():
		return
	if index == 4 and not advanced_open:
		return
	var prev_idx := selected_section
	var changed := index != selected_section
	selected_section = index
	if _flip_tween != null and _flip_tween.is_running():
		_flip_tween.kill()
	for i in sections.size():
		var sec: Control = sections[i]
		sec.visible = i == index
		sec.modulate.a = 1.0
		if sec.get_child_count() > 0:
			var body := sec.get_child(0) as Control
			if body != null:
				body.position.x = 0.0
		nav_buttons[i].set_pressed_no_signal(i == index)
	if is_instance_valid(folio_plate):
		folio_plate.set_section(index)
	if index == 3:
		_sync_controls_keycaps()
	_arrange()
	if changed and not silent:
		_play_sound("volume_turn")
		if _motion_enabled and not _display_reduced and is_inside_tree():
			var target: Control = sections[index]
			var body := target.get_child(0) as Control if target.get_child_count() > 0 else null
			var dir := 1.0 if index > prev_idx else -1.0
			target.modulate.a = 0.65
			_flip_tween = TweenSlots.restart_tween(self, &"flip_tween").set_parallel(true)
			_flip_tween.tween_property(target, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if body != null:
				body.position.x = dir * 6.0
				_flip_tween.tween_property(body, "position:x", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func reveal_control(control: Control) -> void:
	for i in sections.size():
		if sections[i].is_ancestor_of(control):
			if i == 4 and not advanced_open:
				_change_developer_mode(true)
			select_section(i, true)
			sections[i].call_deferred("ensure_control_visible", control)
			return


func sync_switches() -> void:
	var pinned_row: Node = display_content.get_node("Pinned")
	var sfx_row: Node = display_content.get_node("UiSfxRow")
	var comp_row: Node = display_content.get_node("Companion")
	var paired_labels := {
		sfx_row.get_node("Battle"): GameText.settings_ui("settings_page.sync_switches.battle"),
		pinned_row.get_node("DockPinned"): GameText.settings_ui("settings_page.sync_switches"),
		pinned_row.get_node("Value"): GameText.settings_ui("settings_page.sync_switches_2"),
		sfx_row.get_node("Value"): GameText.settings_ui("settings_page.sync_switches_3"),
		sfx_row.get_node("AmbientAudio"): GameText.settings_ui("settings_page.sync_switches_4"),
		comp_row.get_node("Bubbles"): GameText.settings_ui("settings_page.sync_switches_bubbles"),
		confirm_aptitude_reroll: GameText.settings_ui("settings_page.confirm_aptitude_reroll"),
		comp_row.get_node("StartCompact"): GameText.settings_ui("settings_page.sync_switches_start_compact"),
	}
	for button in _switches():
		UI.Typography.apply(button, &"caption")
		if paired_labels.has(button):
			UI.set_copy(button, paired_labels[button])
			var pcol := UI.INK if button.button_pressed else NOTE_INK
			for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
				button.add_theme_color_override(state, pcol)
		else:
			UI.set_copy(button, GameText.settings_ui("settings_page.sync_switches.button_text") if button.button_pressed else GameText.settings_ui("settings_page.sync_switches.button_text_2"))
			var color := UI.GREEN if button.button_pressed else NOTE_INK
			for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
				button.add_theme_color_override(state, color)
		var font := button.get_theme_font("font")
		var font_size := button.get_theme_font_size("font_size")
		var text_width := UI.Typography.text_width(font, button.text, font_size)
		var icon_width := button.get_theme_icon("checked").get_width()
		var padding := button.get_theme_stylebox("hover").get_minimum_size().x
		button.custom_minimum_size.x = ceilf(text_width + icon_width + padding + button.get_theme_constant("h_separation"))


func _sync_switches() -> void:
	sync_switches()


func snapshot_domains() -> Array[String]:
	return ["common", "calendar", "economy"]


func snapshot_context_keys() -> Array[String]:
	return ["restore_available", "backup_info", "save_status", "save_failed"]


func present_snapshot(snapshot: Dictionary, context: Dictionary) -> void:
	var has_backup := bool(context.get("restore_available", false))
	_present_economy(snapshot)
	restore_button.disabled = not has_backup
	UI.set_copy(restore_hint, _format_backup_hint(has_backup, context.get("backup_info", {})))
	_present_archive_meta(snapshot)
	present_save_status(snapshot, String(context.get("save_status", GameText.interface("game_view.save_status"))), bool(context.get("save_failed", false)), has_backup)


func present_save_status(snapshot: Dictionary, save_status: String, save_failed: bool, restore_available: bool) -> void:
	var testing := bool(snapshot.get("economy", {}).get("test_mode", false))
	var status := GameText.settings_ui("settings_page.present_save_status.status") if save_status == GameText.interface("game_view.save_status") else save_status
	if testing:
		status = GameText.settings_ui("settings_page.present_save_status.status_2")
	show_save_status(status, save_failed or testing)
	sync_archive_preview(save_failed, testing, restore_available)


func _present_economy(snapshot: Dictionary) -> void:
	if economy_button == null or economy_summary == null:
		return
	var data: Dictionary = snapshot.get("economy", {})
	var enabled := bool(data.get("test_mode", false))
	UI.set_copy(economy_button, GameText.settings_ui("settings_page.present_economy.economy_button_text") % (GameText.settings_ui("settings_page.present_economy.economy_button_text_2") if enabled else GameText.settings_ui("settings_page.present_economy.economy_button_text_3")))
	if enabled:
		var brass_normal := UI.padded_ornament("ead092", "946b32", 12.0, 5.0, "button", true)
		var brass_hover := UI.padded_ornament("f2dba4", "946b32", 12.0, 5.0, "button", true)
		economy_button.add_theme_stylebox_override("normal", brass_normal)
		economy_button.add_theme_stylebox_override("hover", brass_hover)
		economy_button.add_theme_stylebox_override("pressed", brass_normal)
		economy_button.add_theme_stylebox_override("hover_pressed", brass_hover)
		for col in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			economy_button.add_theme_color_override(col, UI.INK)
	else:
		UI.style_tablet_button(economy_button, 12.0, 5.0)
	if economy_repair_button != null:
		economy_repair_button.disabled = enabled or not bool(data.get("pollution", false))
	var body := String(data.get("summary", GameText.settings_ui("settings_page.present_economy.body")))
	if body.ends_with("。"):
		body = body.left(body.length() - 1)
	var path := String(data.get("path", ""))
	if not path.is_empty():
		body += "\n" + path
	UI.set_copy(economy_summary, body)
	sync_economy_preview(enabled, bool(data.get("pollution", false)))


func _format_backup_hint(restore_available: bool, backup_info: Dictionary) -> String:
	if not restore_available:
		return CopyCatalog.HELP["no_backup_short"]
	var ts := int(backup_info.get("unix", 0))
	if ts > 0:
		var tz_bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var dt := Time.get_datetime_dict_from_unix_time(ts + tz_bias)
		return GameText.settings_ui("settings_page.format_backup_hint") % [
			int(dt.year), int(dt.month), int(dt.day), int(dt.hour), int(dt.minute)]
	return GameText.settings_ui("settings_page.format_backup_hint_2")


func _present_archive_meta(snapshot: Dictionary) -> void:
	var day_num := maxi(1, int(snapshot.get("journey_day", 1)))
	var camp_lv := int(snapshot.get("camp", {}).get("level", 1))
	var members_dict: Dictionary = snapshot.get("members", {})
	var owned := 0
	for entry in members_dict.values():
		if entry is Dictionary and bool(entry.get("owned", false)):
			owned += 1
	var region_idx := int(snapshot.get("region", 0)) + 1
	var stage_num := int(snapshot.get("stage", 1))
	show_archive_meta(GameText.settings_ui("settings_page.present_archive_meta") % [
		day_num, camp_lv, maxi(1, owned), region_idx, stage_num])


func apply_environment_context(env: Dictionary) -> void:
	match env.get("display_event", &""):
		&"conditions":
			show_conditions(env.conditions, int(env.season_override), int(env.weather_override))
			show_occasion(String(env.festival_override), String(env.event_override))
		&"clock":
			camp_time.set_value_no_signal(int(env.display_minute))
			UI.set_copy(camp_time_label, String(env.clock_text))
			show_time(camp_time_label.text, float(env.temperature))
			show_atmosphere(env.overrides, float(env.wind), env.target_rates, float(env.temperature))


func _mount_diagnostic_export_button() -> void:
	var host: Control = developer_content.get_node("TestActions")
	if host == null or host.has_node("DiagnosticExport"):
		return
	var btn := Button.new()
	btn.name = "DiagnosticExport"
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_copy(btn, GameText.settings_ui("settings_page.diagnostic_export.button"))
	UI.style_tablet_button(btn, 12.0, 5.0)
	btn.set_meta("ui_custom_audio", true)
	btn.pressed.connect(_on_diagnostic_export_pressed)
	host.add_child(btn)


func _on_diagnostic_export_pressed() -> void:
	var svc := AppServices.of(self)
	if svc == null:
		return
	var dir_path := "user://diagnostics"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var out_path := "%s/expedition-guild-diagnostic-%d.json" % [dir_path, int(Time.get_unix_time_from_system())]
	var err := svc.export_diagnostic_bundle(out_path, {"source": "settings_developer"})
	if svc.logger != null:
		svc.logger.info(&"diagnostics", "manual_export", {"ok": err == OK, "error": err})
	if svc.notifications != null:
		svc.notifications.notify((GameText.settings_ui("settings_page.diagnostic_export.ok") % out_path) if err == OK else (GameText.settings_ui("settings_page.diagnostic_export.fail") % err), &"diagnostics", "", 0)
	_play_sound("seal" if err == OK else "locked_thud")


func _mount_open_log_dir_button(save_hdr: Control) -> void:
	if save_hdr == null or save_hdr.has_node("OpenLogDirButton"):
		return
	var sep_src := save_hdr.get_node_or_null("Sep2") as Label
	if sep_src != null and not save_hdr.has_node("Sep3"):
		var sep := sep_src.duplicate() as Label
		sep.name = "Sep3"
		save_hdr.add_child(sep)
	var btn := Button.new()
	btn.name = "OpenLogDirButton"
	btn.theme_type_variation = &"CaptionButton"
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(0, 26)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var save_dir_btn := save_hdr.get_node_or_null("OpenSaveDirButton") as Button
	if save_dir_btn != null and save_dir_btn.icon != null:
		btn.icon = save_dir_btn.icon
		btn.expand_icon = true
	UI.set_copy(btn, GameText.settings_ui("settings_page.open_log_dir.button"))
	Chrome.style_quiet_seal_link(self, btn)
	btn.set_meta("ui_custom_audio", true)
	btn.pressed.connect(_on_open_log_dir_pressed)
	save_hdr.add_child(btn)


func _on_open_log_dir_pressed() -> void:
	var dir_path := ProjectSettings.globalize_path("user://logs")
	DirAccess.make_dir_recursive_absolute(dir_path)
	if DisplayServer.get_name() != "headless":
		OS.shell_open(dir_path)
	var svc := AppServices.of(self)
	if svc != null and svc.logger != null:
		svc.logger.info(&"diagnostics", "open_log_dir", {"path": "user://logs"})
	_play_sound("seal")


func _mount_update_controls(ver_lbl: Label) -> void:
	if nav_body == null or nav_body.has_node("UpdateBox"):
		return
	var box := VBoxContainer.new()
	box.name = "UpdateBox"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_status_lbl = Label.new()
	_update_status_lbl.name = "UpdateStatus"
	_update_status_lbl.theme_type_variation = &"CaptionLabel"
	_update_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_update_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_status_lbl.visible = false
	UI.set_ink(_update_status_lbl, UI.MUTED)
	box.add_child(_update_status_lbl)

	_update_action_btn = Button.new()
	_update_action_btn.name = "UpdateActionButton"
	_update_action_btn.theme_type_variation = &"CaptionButton"
	_update_action_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_update_action_btn.custom_minimum_size = Vector2(0, 24)
	_update_action_btn.focus_mode = Control.FOCUS_ALL
	_update_action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.set_copy(_update_action_btn, GameText.settings_ui("settings_page.update.check_button"))
	Chrome.style_quiet_seal_link(self, _update_action_btn)
	_update_action_btn.set_meta("ui_custom_audio", true)
	_update_action_btn.pressed.connect(_on_update_action_pressed)
	box.add_child(_update_action_btn)

	nav_body.add_child(box)
	if is_instance_valid(ver_lbl):
		nav_body.move_child(box, ver_lbl.get_index() + 1)


func _on_update_action_pressed() -> void:
	_play_sound("seal")
	if _update_available and not _update_download_url.is_empty():
		update_download_requested.emit(_update_download_url)
	else:
		update_check_requested.emit()


func present_update_state(info: Dictionary) -> void:
	if not is_instance_valid(_update_action_btn) or not is_instance_valid(_update_status_lbl):
		return
	var state := String(info.get("state", "idle"))
	var manual := bool(info.get("manual", false))
	match state:
		"checking":
			_update_available = false
			_update_download_url = ""
			_update_action_btn.disabled = true
			UI.set_copy(_update_status_lbl, GameText.settings_ui("settings_page.update.checking"))
			UI.set_ink(_update_status_lbl, UI.MUTED)
			_update_status_lbl.visible = manual
		"available":
			_update_available = true
			_update_download_url = String(info.get("download_url", ""))
			_update_action_btn.disabled = false
			var tag := String(info.get("tag", ""))
			UI.set_copy(_update_status_lbl, GameText.settings_ui("settings_page.update.available") % tag)
			UI.set_ink(_update_status_lbl, UI.SEAL)
			_update_status_lbl.visible = true
			UI.set_copy(_update_action_btn, GameText.settings_ui("settings_page.update.download_button"))
		"up_to_date":
			_update_available = false
			_update_download_url = ""
			_update_action_btn.disabled = false
			UI.set_copy(_update_status_lbl, GameText.settings_ui("settings_page.update.up_to_date"))
			UI.set_ink(_update_status_lbl, UI.MUTED)
			_update_status_lbl.visible = manual
			UI.set_copy(_update_action_btn, GameText.settings_ui("settings_page.update.check_button"))
		"error":
			_update_available = false
			_update_download_url = ""
			_update_action_btn.disabled = false
			UI.set_copy(_update_status_lbl, GameText.settings_ui("settings_page.update.failed"))
			UI.set_ink(_update_status_lbl, UI.MUTED)
			_update_status_lbl.visible = manual
			UI.set_copy(_update_action_btn, GameText.settings_ui("settings_page.update.check_button"))
		_:
			_update_available = false
			_update_download_url = ""
			_update_action_btn.disabled = false
			_update_status_lbl.visible = false
			UI.set_copy(_update_action_btn, GameText.settings_ui("settings_page.update.check_button"))


func handle_shortcut(event: InputEventKey, _viewport: Viewport) -> bool:
	var kc := event.keycode
	var step := InputActions.tab_step(event)
	if step < 0 or kc == KEY_BRACKETLEFT:
		if has_method("step_section"):
			step_section(-1)
			return true
	elif step > 0 or kc == KEY_BRACKETRIGHT:
		if has_method("step_section"):
			step_section(1)
			return true
	return false


func _sync_controls_keycaps() -> void:
	if controls_content == null:
		return
	var nav_grid: Node = controls_content.get_node_or_null("NavCard/Body/Grid")
	var cam_body: Node = controls_content.get_node_or_null("ActionCards/CameraCard/Body")
	var win_body: Node = controls_content.get_node_or_null("ActionCards/WindowCard/Body")
	var nav_actions: Array[StringName] = [
		&"nav_page_1", &"nav_page_2", &"nav_page_3", &"nav_page_4", &"nav_page_5", &"nav_page_6",
		&"nav_page_7", &"nav_page_8", &"nav_page_9", &"nav_shop", &"nav_bag", &"toggle_mute",
	]
	if nav_grid != null:
		for idx in nav_actions.size():
			var lbl := nav_grid.get_node_or_null("%d/Key" % idx) as Label
			if lbl != null:
				var txt := InputActions.display_label(nav_actions[idx])
				if not txt.is_empty():
					UI.set_copy(lbl, txt)
	if cam_body != null:
		var pause_lbl := cam_body.get_node_or_null("4/Key") as Label
		if pause_lbl != null:
			var ptxt := InputActions.display_label(&"battle_pause")
			if not ptxt.is_empty():
				UI.set_copy(pause_lbl, ptxt)
		var tab_lbl := cam_body.get_node_or_null("0/Key") as Label
		if tab_lbl != null:
			var prev_k := InputActions.display_label(InputActions.NAV_TAB_PREV)
			var next_k := InputActions.display_label(InputActions.NAV_TAB_NEXT)
			if not prev_k.is_empty() and not next_k.is_empty():
				UI.set_copy(tab_lbl, "%s / %s" % [prev_k, next_k])
	if win_body != null:
		var back_lbl := win_body.get_node_or_null("0/Key") as Label
		if back_lbl != null:
			var btxt := InputActions.display_label(&"nav_back")
			if not btxt.is_empty():
				UI.set_copy(back_lbl, btxt)
