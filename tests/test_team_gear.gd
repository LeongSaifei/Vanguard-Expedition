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
	s.gold = 100000
	var batch := m.availability(ACTION, "enhance:4:armor:" + first)
	assert(batch.ok and batch.count == 1 and batch.cost > 0)
	assert(m.execute(ACTION, batch.token).ok)
	assert(f.inventory[keep].enhance == 4 and f.inventory[extra].enhance == 1)
	assert(not m.execute(ACTION, batch.token).ok)
	assert(preload("res://scripts/models/achievements.gd")._count_any_gear(s, {}) == 4)
	assert(not m.availability(ACTION, "enhance:11::").ok)
	var replacement := Model.Rules.new_item(f, "armor", 0, 3, "")
	f.inventory[replacement].enhance = 2
	var swap := m.availability(ACTION, "upgrade")
	assert(swap.ok and swap.count == 1 and m.execute(ACTION, swap.token).ok)
	assert(f.members[second].items.armor == replacement and f.members[first].items.armor == keep)
	assert(m.class_warehouse_page({"enhance":1}).items.size() == 1)
	assert(m.class_warehouse_page({"enhance":3}).items.is_empty())
	assert(m.execute("squad_switch", "1").ok)
	assert(m.execute("five_wear", second + "@armor@" + extra).ok)
	assert(m.execute("squad_switch", "0").ok and f.members[second].items.armor == replacement)
	assert(m.execute("squad_switch", "1").ok and f.members[second].items.armor == extra)
	f.inventory[extra].locked = true
	assert(m.execute("squad_switch", "0").ok and f.members[second].items.armor == extra)
	f.buildings.forge = 10
	var raw := int(Model.Rules.EquipmentRules.enhance_cost("armor", 1, 4).gold)
	var discounted := Model.Rules.forge_gold(f, raw)
	var single := m.availability("five_enhance", first + "@armor@" + keep)
	var bulk := m.availability(ACTION, "enhance:5:armor:" + first)
	assert(single.ok and single.cost == discounted and bulk.cost == discounted)
	assert(m.execute(ACTION, bulk.token).ok)
	assert(f.inventory[keep].get("forge_saving", 0) == raw - discounted)
	assert(Model.Rules.gear_refund(f.inventory[keep]).gold <= Model.Rules.EquipmentRules.refund("armor", 1, 5).gold)
	print("TEAM_GEAR_PASS")
	quit()
