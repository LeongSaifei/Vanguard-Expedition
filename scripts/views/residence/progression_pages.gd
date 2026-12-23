extends RefCounted
## Route requests from the current member and bind confirmations to the displayed revision.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")


# The purse is independent of these pages. Keep the live controls only when
# their data stayed unchanged. Legacy recipes and level offers display balances.
static func can_reuse(panel: Variant, next: Dictionary) -> bool:
	if panel.tab != 0 or panel.section not in ["skills", "squad", "talents", "gear"]:
		return false
	if panel.section == "gear" and panel._gear_mode != "modern":
		return false
	var prev: Dictionary = panel.state
	if not prev.has("five_class") or not next.roster.has(panel.selected):
		return false
	for key: String in ["roster", "party", "squad_index", "party_next_stage", "party_cap", "core_enabled", "unlocked", "cleared", "guide_tasks"]:
		if prev.get(key) != next.get(key):
			return false
	if panel.section == "gear" and (prev.get("gold") != next.get("gold") or prev.get("materials") != next.get("materials")):
		return false
	var old: Dictionary = prev.five_class
	var fresh: Dictionary = next.five_class
	for key: String in ["members", "inventory", "equipment", "progression", "buildings", "certificates", "assignments"]:
		if old.get(key) != fresh.get(key):
			return false
	return true


static func command(request: Dictionary, panel: Variant, uid: String, revision: int, apply: bool) -> Dictionary:
	var op := str(request.get("action", ""))
	if uid != panel.selected:
		return {"ok": false, "reason": "stale"}
	if not apply and op == "page":
		return panel.model.class_warehouse_page(request.get("filters", {}), int(request.get("page", 0)))
	if not apply and op == "compare":
		return panel.model.class_gear_comparison(request.get("id", ""))
	var action := "five_progression"
	var payload := request.duplicate(true)
	payload.expected_revision = revision
	if op in ["career", "talents"]:
		payload.target_uid = uid
	var raw := JSON.stringify(payload)
	if op in ["five_wear", "five_remove", "five_lock"]:
		action = op
		raw = request.get("id", "")
		if raw.get_slice("@", 0) != uid:
			return {"ok": false, "reason": "member"}
		if revision != int(panel.model.state.five_class.get("progression", {}).get("revision", 0)):
			return {"ok": false, "reason": "stale"}
	if not apply:
		return panel.model.availability(action, raw)
	var result: Dictionary = panel.game.perform(action, raw)
	if result.ok and op in ["career", "talents"]:
		panel._career_ui.erase(uid)
	panel.status.show()
	UI.set_copy(panel.status, GameText.five_class("progression.updated" if result.ok else "progression.stale"))
	panel._dirty(true)
	return result


static func prepare_gear_lesson(panel: Variant, feature: String) -> void:
	panel._gear_mode = "modern"
	var f: Dictionary = panel.model.state.five_class
	var slot := "weapon"
	if feature == "enhance":
		for uid: String in f.members:
			var items: Dictionary = f.members[uid].items
			for key: String in items:
				if not str(items[key]).is_empty():
					panel.selected = uid
					slot = key
					panel._gear_ui[uid] = {"tab":"Equip", "slot":slot, "item":items[key]}
					return
	panel._gear_ui[panel.selected] = {"tab":"Equip", "slot":slot}


static func gear(panel: Variant, parent: Control) -> void:
	if not BeginnerGuide.allowed(panel.model.state, "equip"):
		panel._text(parent, GameText.five_class("guide.locked"))
		return
	if BeginnerGuide.allowed(panel.model.state, "scroll"):
		panel._button(parent, GameText.five_class("drop.open"), panel._open_facility.bind("stock"))
	var info: Dictionary = panel.model.class_workshop_data(panel.selected)
	# Craft completes the guide flag before its wear and enhance steps.
	if panel._gear_mode.is_empty():
		panel._gear_mode = "modern" if info.guided else "legacy"
	var modern: bool = panel._gear_mode == "modern"
	var switch: Button = panel._button(parent, GameText.five_class("progression.legacy" if modern else "progression.gear"),
		panel._switch_workshop.bind("legacy" if modern else "modern"))
	switch.name = "SwitchWorkshop"
	switch.visible = panel.state.get("guide_tasks", {}).get("learning", "") != "equip"
	if panel.state.get("guide_tasks", {}).get("learning", "") not in ["equip", "enhance"]:
		var row := HFlowContainer.new()
		parent.add_child(row)
		for mode: String in ["equip", "enhance"]:
			if not BeginnerGuide.allowed(panel.model.state, mode):
				continue
			var quote: Dictionary = panel.model.availability("five_team_gear", mode)
			var title := GameText.five_class("group.equip") if mode == "equip" else GameText.five_class("group.enhance")
			if quote.has("count"):
				title += GameText.five_class("group.count") % quote.count
			panel._act(row, title, "five_team_gear", quote.get("token", mode))
	if modern:
		if not panel._gear_ui.has(panel.selected):
			panel._gear_ui[panel.selected] = {}
		var snap: Dictionary = panel.state.duplicate()
		snap.merge(info, true)
		snap.ui = panel._gear_ui[panel.selected]
		snap.enhance_open = BeginnerGuide.allowed(panel.model.state, "enhance")
		var workshop := preload("res://scripts/views/residence/gear/gear_workshop.gd").new()
		workshop.name = "GearWorkshop"
		parent.add_child(workshop)
		workshop.setup(snap, command.bind(panel, panel.selected, int(info.revision), false),
			command.bind(panel, panel.selected, int(info.revision), true))
		return
	panel._legacy_gear(parent)


static func prepare_skill_lesson(panel: Variant, slot: String, first_point: bool) -> void:
	var highest := -1
	for uid: String in panel.model.state.five_class.members:
		if first_point:
			var tree: Dictionary = panel.model.class_talent_tree(uid)
			if tree.get("pools", {}).get("basic", {}).get("available", 0) > 0:
				panel.selected = uid
				break
		else:
			var stage := int(panel.model.state.five_class.members[uid].get("breaks", 0))
			if stage > highest:
				highest = stage
				panel.selected = uid
	var session: Dictionary = panel._career_ui.get(panel.selected, {})
	session["lesson_slot"] = slot
	panel._career_ui[panel.selected] = session


static func career_editor(panel: Variant, parent: Control, id: String) -> void:
	var data: Dictionary = panel.model.class_career_data(id)
	if data.get("pending_class", false):
		panel._text(parent, GameText.five_class("progression.pending_class"))
	elif not data.is_empty():
		if not panel._career_ui.has(id):
			panel._career_ui[id] = {}
		data.ui = panel._career_ui[id]
		var career := preload("res://scripts/views/residence/career/career_tree.gd").new()
		career.name = "CareerTree"
		parent.add_child(career)
		career.confirmed.connect(command.bind(panel, id, int(data.revision), true))
		career.setup(id, data, command.bind(panel, id, int(data.revision), false))

static func drop_panel(panel: Variant, parent: Control) -> void:
	panel._text(parent, GameText.five_class("drop.instructions"))
	var bar: Control = panel._row(parent)
	panel._button(bar, GameText.five_class("drop.travel"), panel._travel_to_expedition).name = "DropExpedition"
	if int(panel.state.five_class.assignments[0]) < 0:
		panel._text(parent, GameText.five_class("drop.inactive"))
	var view := preload("res://scripts/views/residence/stage_drop_panel.gd").new()
	parent.add_child(view)
	view.setup(panel.model.class_drop_data(0), panel._use.bind(GameText.five_class("drop.updated")))
	var records := preload("res://scripts/views/residence/certificate_panel.gd").new()
	records.name = "IdleRecords"
	parent.add_child(records)
	records.setup(panel.model, 0, panel.game.perform)
