extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Pages = preload("res://scripts/views/residence/progression_pages.gd")
const ACTION := "five_team_gear"

func _initialize() -> void:
	var m := Model.new()
	var s := m.state
	for stage in range(1, 9):
		s.cleared.append("stage_%03d" % stage)
	var done: Array = s.camp_hub.guide_tasks.done
	var f: Dictionary = s.five_class
	var first: String = s.party[0]
	var second: String = s.party[1]
	var keep := Model.Rules.new_item(f, "armor", 0, 1, "")
	f.members[first].items.armor = keep
	var extra := Model.Rules.new_item(f, "armor", 0, 2, "")
	var blocked := Model.Rules.new_item(f, "trinket", 0, 2, "")
	f.inventory[blocked].locked = true
	var preview := m.availability(ACTION, "equip")
	assert("equip" not in done)
	assert(preview.ok and f.members[second].items.armor == "")
	assert(Model.Operations.perform(m, ACTION, preview.token).ok)
	assert("equip" in done)
	assert(f.members[first].items.armor == keep and f.members[second].items.armor == extra)
	assert(Model.Rules.owner(f, blocked).is_empty())
	assert(not Model.Operations.perform(m, ACTION, preview.token).ok)
	s.gold = 0
	s.materials.hide = 100000
	var price := m.availability(ACTION, "enhance")
	assert(not price.ok and not Model.Operations.perform(m, ACTION, price.token).ok)
	assert(f.inventory[keep].enhance == 0 and "enhance" not in done)
	s.gold = price.cost
	assert(Model.Operations.perform(m, ACTION, price.token).ok)
	assert("enhance" in done)
	assert(s.gold == 0 and s.materials.hide == 100000 - price.materials.hide)
	assert(f.inventory[keep].enhance == 1 and f.inventory[extra].enhance == 1)
	print("TEAM_GEAR_PASS")
	quit()
