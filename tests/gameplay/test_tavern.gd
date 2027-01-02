extends SceneTree
## Persistent candidate identity, refresh limits and guarded roster refunds.
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Tavern = preload("res://scripts/models/roster/tavern.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Save = preload("res://scripts/services/save_store.gd")
const TavernPanel = preload("res://scripts/views/residence/tavern_panel.gd")
const Sheet = preload("res://scripts/views/residence/five_class_panel.gd")


class Host extends Control:
	var character_library := preload("res://scripts/views/shared/characters/character_library.gd").new()


var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _test_buildings_and_records() -> void:
	var m := Model.new()
	var s: Dictionary = m.state
	var f: Dictionary = s.five_class
	s.camp_hub.erase("guide_tasks")
	f.buildings.tavern = 10
	f.tavern.free = 0
	var roll := m.execute("five_tavern_refresh", str(f.tavern.serial))
	check(roll.ok and roll.cost == 0 and f.tavern.offers.size() == 12, "tavern applies daily bonus and capacity")
	var offer := str(f.tavern.offers.keys()[0])
	check(m.availability("five_hire", offer).cost == int(Rules.book.market.recruit), "standard tavern price")
	var before := m.export_state().duplicate(true)
	m.record_challenge({}, false, false, false)
	check(before == m.export_state(), "absent encounter has no effect on the streak")
	var solo := {"cells":{"rogue":[1,1]}, "equipment":[]}
	m.record_challenge(solo, true, false, false)
	m.record_challenge(solo, true, false, false)
	m.record_challenge(solo, false, false, false)
	for i in 2: m.record_challenge(solo, true, false, false)
	check("lone_wolf" not in s.achievements, "a loss resets the solo streak")
	m.record_challenge(solo, true, false, true)
	check("lone_wolf" in s.achievements and "bare_hands" in s.achievements, "real victories award the streak and duel")
	check("minimalist" not in s.achievements, "duel uses roster at settlement")


func _initialize() -> void:
	_test_buildings_and_records()
	const Validation = preload("res://scripts/services/save_validation/five_class.gd")
	var history := {"breaks":4, "break_stones":{"break_1":1, "break_2":1, "break_3":1, "break_4":1}}
	for paid in [39000, 39600, 44400, 45000, 66000, 71400, 72000]:
		history.break_gold = float(paid)
		check(Validation._valid_break_payment(history) and history.break_gold == paid, "preserve actual old and mixed payments")
	for invalid in [39001, 66600, 72001]:
		history.break_gold = invalid
		check(not Validation._valid_break_payment(history), "reject impossible payment history")
	var model := Model.new()
	preload("res://tests/gameplay/test_lobby.gd").prepare_legacy_roster(model)
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	s.gold = 200000
	_render(model, 0)
	var unlocked := Model.new()
	for slot in range(30):
		unlocked.five_victory(slot / 5, slot % 5 + 1, 0, false)
	_render(unlocked, 5)
	check(unlocked.execute("five_squad_gift", "mage").ok, "choose a companion")
	_render(unlocked, 0)
	var first := Tavern.snapshot(model)
	check(first.offers.size()==5,"five offers")
	check(model.execute("five_tavern_lock","1").ok and model.execute("five_tavern_lock","2").ok,"two locks")
	check(not model.execute("five_tavern_lock","3").ok,"lock ceiling")
	check(model.execute("five_tavern_refresh","5").ok and s.gold==200000,"free refresh")
	check(f.tavern.offers["1"].aptitude==first.offers["1"].aptitude,"retained")
	check(model.execute("five_tavern_refresh","8").ok and s.gold==199900,"paid refresh")
	f.tavern.at -= 15*Tavern.PERIOD
	check(Tavern.snapshot(model).free==12 and f.tavern.free==0,"cap and pure snapshot")
	var saved := Save.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check(not saved.is_empty() and saved.five_class.tavern==f.tavern,"save validation")
	if not saved.is_empty():
		var restored := Model.new()
		restored.restore_state(saved)
		check(restored.state.five_class.tavern==f.tavern,"load preserves offers")
		saved.five_class.tavern.offers["1"].quality = 4
		check(Save.validate(saved).is_empty(),"reject gold")
	var full: Array = s.roster.duplicate()
	while s.roster.size() < Rules.MEMBER_LIMIT: s.roster.append(s.roster[0].duplicate())
	check(not model.execute("five_hire","1").ok and s.gold==199900 and f.tavern.offers.has("1"),"full roster")
	s.roster.assign(full)
	var hire := model.execute("five_hire","1")
	check(hire.ok and f.tavern.offers.size()==4,"no replacement")
	if not hire.ok:
		quit(1)
		return
	var uid: String = hire.member_id
	var d: Dictionary = f.members[uid]
	check(d.aptitude==first.offers["1"].aptitude and not model.execute("five_hire","1").ok,"exact hire and replay")
	check(model.execute("five_mark",uid+"@locked").ok and not model.availability("five_dismiss",uid).ok,"lock protection")
	model.execute("five_mark",uid+"@locked")
	check(model.availability("five_dismiss","batch").ids==[uid],"batch protects party")
	f.occupied_members = {uid:true}
	check(not model.availability("five_dismiss",uid).ok,"certificate protection")
	f.erase("occupied_members")
	f.training[uid] = 0
	check(not model.availability("five_dismiss",uid).ok,"training protection")
	f.training.erase(uid)
	d.aptitude_pending = {"candidate":{}}
	check(not model.availability("five_dismiss",uid).ok,"pending protection")
	d.aptitude_pending = {}
	d.items.weapon = "1"
	for n in 601: f.inventory[str(n+1)] = {}
	check(not model.availability("five_dismiss",uid).ok,"warehouse full")
	f.inventory.erase("601")
	check(model.availability("five_dismiss",uid).refund.gear==1,"exact warehouse room")
	d.items.weapon = ""
	f.inventory.clear()
	d.handbooks_spent = 100
	d.breaks = 1
	d.break_gold = 1800
	d.break_stones = {"break_1":1}
	var q := model.availability("five_dismiss",uid)
	check(q.ok and q.refund.gold==1620 and q.refund.stones.break_1==1,"break refund")
	check(not model.availability("five_dismiss","batch").ok,"protect investments")
	var gold: int = s.gold
	var books: int = f.handbooks
	d.handbooks_spent += 1
	check(not model.execute("five_dismiss",q.confirm).ok and s.gold==gold,"stale quote")
	q = model.availability("five_dismiss",uid)
	check(model.execute("five_dismiss",q.confirm).ok and s.gold==gold+1620 and f.handbooks==books+101,"refund")
	check(not model.execute("five_dismiss",q.confirm).ok and not s.slots.has(uid),"replay")
	check(not Save.validate(model.export_state()).is_empty(),"save after dismissal")
	f.tavern.offers["2"].quality = 3
	var purple := model.execute("five_hire","2")
	check(purple.ok and f.members[purple.member_id].quality==3 and f.members[purple.member_id].branch_id=="","purple deferred specialization")
	check(not Save.validate(model.export_state()).is_empty(),"purple member save")
	s.squad_presets[1] = {"party": [purple.member_id], "formations": {"map": {purple.member_id: [1, 1]}}}
	var remove := model.availability("five_dismiss",purple.member_id)
	check(model.execute("five_dismiss",remove.confirm).ok,"single high quality dismissal")
	check(s.squad_presets[1].is_empty(), "dismissal removes stale preset references")
	s.party.erase("rogue")
	check(not model.availability("five_dismiss","rogue").ok,"last non-cleric")
	print("RESULT: %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _render(model: RefCounted, gift_count: int) -> void:
	var panel := Sheet.new()
	var host := Host.new()
	panel.host = host
	panel.model = model
	panel.state = model.class_snapshot()
	panel.catalog = model.class_catalog()
	panel._rebuild_roster_cache()
	TavernPanel.render(panel,panel.content)
	var guide := panel.content.find_child("TavernTeamGuide", true, false) as Label
	check(guide != null and guide.text == GameText.five_class("tavern.first_team"), "single squad guide")
	var gifts := panel.content.find_children("SquadGift_*", "Button", true, false)
	check(gifts.size() == gift_count, "stage 30 selector offered only until claimed")
	for button: Button in gifts:
		check(not button.disabled and button.get_meta("growth_action") == "five_squad_gift" and button.name == "SquadGift_" + button.get_meta("growth_target"), "selectable role payload")
	check(panel.content.find_children("TavernPortrait_*","TextureRect",true,false).size()==5,"five portraits")
	check(panel.content.find_child("DismissBatch",true,false) == null,"recruitment is separate from dismissal")
	panel.market_area = "manage"
	TavernPanel.render(panel,panel.content)
	check(panel.content.find_children("Dismiss_*","Button",true,false).size()==mini(TavernPanel.PER_PAGE, model.state.roster.size()),"only current page shown")
	check(panel.content.find_child("DismissBatch",true,false) != null,"batch dismissal available")
	for portrait in panel.content.find_children("TavernPortrait_*","TextureRect",true,false):
		var title := portrait.get_parent().find_child("TavernOffer_*", false, false) as Button
		check(title != null and title.pressed.has_connections() and title.autowrap_mode == TextServer.AUTOWRAP_OFF and title.custom_minimum_size.x >= 150,"readable candidate")
	check(panel.content.find_children("*","OptionButton",true,false).size()==3,"management selectors")
	for node: Node in [panel.page_heading,panel.entry,panel.sheet,panel.content,panel.scroll,panel.status,panel.purse,panel,host]:
		node.free()
