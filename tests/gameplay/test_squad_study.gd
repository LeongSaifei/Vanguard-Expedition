extends SceneTree
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const Schema = preload("res://scripts/services/save_schema.gd")
const StudyHost = preload("res://scripts/views/residence/five_class_panel.gd")
const Study = preload("res://scripts/views/residence/squad_study_panel.gd")


func _initialize() -> void:
	var m = Model.new()
	var p = Provider.new(m)
	p.stage_index = 0
	p.request_start()
	p._settle({"result":"victory","elapsed":42.0})
	p.abort_run()
	var s: Dictionary = m.state
	var f: Dictionary = s.five_class
	for n in range(2, 6): m.five_victory(0, n, 0, false)
	assert(f.members.rogue.xp == 0)
	s.camp = 1
	s.gold = 500000
	f.handbooks = 100000
	var earned := Income.credit(m, 3600.0)
	assert(earned.handbooks > 0 and earned.xp == 0 and f.members.rogue.xp == 0 and f.handbooks == 100000 + earned.handbooks)
	var reserve: String = s.roster.back().id
	assert(not s.party.has(reserve))
	assert(m.execute("five_auto_study", reserve).ok)
	var stock: int = f.handbooks
	earned = Income.credit(m, 3600.0)
	assert(earned.auto_spent > 0 and earned.auto_spent * 5 + s.study_credit == earned.handbooks * 4)
	assert(f.handbooks == stock + earned.handbooks - earned.auto_spent and m.member_by_id(reserve).level > 1)
	assert(m.member_by_id("rogue").level == 1)
	assert(m.execute("five_auto_study", "").ok)
	var quote: Dictionary = m.availability("five_team_study", "10")
	assert(quote.ok and quote.changes.size() == 2 and m.member_by_id("rogue").level == 1)
	var raw := "10|" + JSON.stringify(quote)
	stock = f.handbooks
	assert(m.execute("five_team_study", raw).ok)
	assert(m.member_by_id("rogue").level == 10 and f.handbooks == stock - quote.books)
	assert(not m.execute("five_team_study", raw).ok)
	quote = m.availability("five_team_study", "0")
	assert(m.execute("five_team_study", "0|" + JSON.stringify(quote)).ok)
	assert(m.member_by_id("rogue").level == 20)
	f.drops.stones.break_1 = 1
	quote = m.availability("five_team_study", "break")
	assert(quote.ok and quote.changes.size() == 1)
	assert(m.execute("five_team_study", "break|" + JSON.stringify(quote)).ok)
	assert(f.drops.stones.break_1 == 0 and f.members.rogue.breaks == 1)
	assert(m.execute("five_auto_study", "party").ok)
	Income.credit(m, 1.0)
	assert(Schema.validate(JSON.parse_string(JSON.stringify(m.export_state()))).get("auto_study") == "party")
	var panel = StudyHost.new()
	panel.model = m
	panel.state = m.class_snapshot()
	panel.catalog = m.class_catalog()
	panel._rebuild_roster_cache()
	panel.set_meta("group_open", true)
	var box := VBoxContainer.new()
	Study.render(panel, box, "rogue")
	assert(box.get_child_count() >= 3)
	box.free()
	for child in [panel.page_heading, panel.entry, panel.sheet, panel.content, panel.scroll, panel.status, panel.purse]: child.free()
	panel.free()
	p.reset_session()
	print("SQUAD_STUDY_COMPLETE")
	quit()
