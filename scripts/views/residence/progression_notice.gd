extends RefCounted
## Keep a failed preview readable when passive income rebuilds the panel.
const LIFETIME_MS := 5000


static func show_error(ui: Dictionary, text: String) -> void:
	ui.notice = {"text": text, "until": Time.get_ticks_msec() + LIFETIME_MS}


static func render(parent: Control, ui: Dictionary) -> void:
	if not ui.has("notice"):
		return
	var remaining := int(ui.notice.until) - Time.get_ticks_msec()
	if remaining <= 0:
		ui.erase("notice")
		return
	var label := Label.new()
	label.name = "ProgressionError"
	preload("res://scripts/views/shared/widgets/ui_theme.gd").set_copy(label, ui.notice.text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#923e27"))
	parent.add_child(label)
	var timer := Timer.new()
	timer.one_shot = true
	timer.ignore_time_scale = true
	label.add_child(timer)
	timer.timeout.connect(label.queue_free)
	timer.start(remaining / 1000.0)
