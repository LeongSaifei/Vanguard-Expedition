extends RefCounted
## Shared milestones and skill readings for the folio and the character sheet.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
const Skills = preload("res://scripts/battle_core/skill_description.gd")
const PINE := Color("#24483f")
const BRONZE := Color("#986125")
const DIM := Color("#776a56")
const ICONS := {"basic":"weapon", "tech":"skill", "passive":"doctrine", "ult":"inscription"}


static func milestones(parent: Control, breaks := -1, level := 0, specialized := false, base := "") -> HBoxContainer:
	var track := HBoxContainer.new()
	track.name = "BreakthroughPath"
	parent.add_child(track)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.set_spacing(track, 0)
	var limits := GameCatalogView.career_milestones()
	if breaks >= 0:
		var badge := VBoxContainer.new()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		track.add_child(badge)
		UI.set_spacing(badge, 3)
		_summary(badge, GameText.career_tree("track_title"), PINE, 14)
		_summary(badge, CopyFormat.ratio(breaks, limits.size() - 1), BRONZE, 16)
	for i in limits.size():
		var finished := i < breaks or level >= int(limits.back())
		var next := i == breaks and not finished
		var ink := PINE if finished or breaks < 0 else (BRONZE if next else DIM)
		var marker := VBoxContainer.new()
		marker.name = "Milestone%d" % i
		marker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		track.add_child(marker)
		UI.set_spacing(marker, 1)
		var title := CopyFormat.level(int(limits[i]))
		var unlock_key := "track_%d" % i if i < limits.size() - 1 else "track_end"
		var target := GameText.career_tree(unlock_key)
		if i == 3 and base != "" and not GameCatalogView.career_has_talents(base):
			target = GameText.career_tree("track_cap") % int(limits.back())
		if not specialized and finished:
			if i == 1: target = GameText.career_tree("track_ready")
			if i == 2: target = GameText.career_tree("need_branch")
		_summary(marker, title, ink, 14)
		var line := Control.new()
		marker.add_child(line)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.custom_minimum_size.y = 13
		line.draw.connect(_bead.bind(line, i, limits.size(), finished, next))
		_summary(marker, target, ink, 14 if next else 13)
		var tip := target
		if i < limits.size() - 1:
			tip = GameText.career_tree("track_tip") % [i + 1, CopyFormat.level(int(limits[i + 1]))]
		if finished and i < limits.size() - 1:
			tip = CopyFormat.meta(GameText.career_tree("track_done"), tip)
		elif next and i < limits.size() - 1:
			tip = CopyFormat.meta(GameText.career_tree("track_next"), tip)
		marker.accessibility_description = tip
	return track


static func _summary(parent: Control, title: String, ink: Color, px: int) -> void:
	var label := Label.new()
	parent.add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.set_copy(label, title)
	UI.Typography.apply(label, &"section", px)
	UI.set_ink(label, ink)


static func _bead(line: Control, index: int, count: int, done: bool, next: bool) -> void:
	var center := (line.size * 0.5).round()
	var dull := Color("#baaa88")
	var ink := PINE if done else (BRONZE if next else dull)
	if index > 0:
		line.draw_line(Vector2(0, center.y), center, ink, 1.5, true)
	if index < count - 1:
		line.draw_line(center, Vector2(line.size.x, center.y), PINE if done else dull, 1.5, true)
	line.draw_circle(center, 6 if next else 4.5, ink, true, -1, true)
	line.draw_circle(center, 3 if next else 2.5, Color("#fff2ce") if not done else Color("#edc889"), true, -1, true)
	if next: line.draw_circle(center, 1.8, ink, true, -1, true)


static func skill_title(profile: Dictionary, slot: String) -> String:
	var handler := str(profile.get("id", ""))
	if slot in ["basic", "tech"]:
		handler = str(profile.get("base_handler", handler))
	return GameCatalogView.career_skill_names(handler).get(slot, "")


static func skill_effect(profile: Dictionary, slot: String) -> String:
	var plain := profile.duplicate()
	plain["talent_effects"] = []
	return Skills.describe(plain, slot)
