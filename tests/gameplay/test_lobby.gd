extends RefCounted
## 大厅与随机新人。
##
## 这一层要守住的东西很具体：
## 1. 每局掷出来的那批人**真的不一样**（名字不重复、职业是排列、开局两人能打）；
## 2. 天赋**跟随角色**不跟随大厅：招募之后，换多少批新人都不能动他；
## 3. 重置 = 一切归零：连"谁在这个旅团里"都换掉，天赋跟着换；
## 4. 存档往返与 v4 老档迁移都不能把人搞丢、搞错职业。
##
## 这三条只要有一条松了，玩家看到的就会是"天赋能刷"或"重置跟没重置一样"。

const Data = preload("res://scripts/models/game_data.gd")
const Model = preload("res://scripts/models/game_model.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Game = preload("res://scenes/ui/game_view.tscn")


static func prepare_legacy_roster(model: RefCounted) -> void:
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	# Recreate a pre-guide starter party for the original identity and dismissal checks.
	var s: Dictionary = model.state
	s.camp_hub.erase("guide_tasks")
	s.party[1] = "cleric"
	s.roster[1] = Rules.member("cleric", 1)
	var progress := Rules.development(1)
	Rules._init_aptitude(progress)
	progress.aptitude = {"hp":6, "atk":6, "def":6}
	progress.merge(Rules.Career.initial(progress, "cleric", "cleric"))
	s.five_class.members.erase("ranger")
	s.five_class.members.cleric = progress
	s.codex.humans.erase(s.slots.ranger.visual)
	s.codex.humans[s.slots.cleric.visual] = {"recruited":true}
	model.sync_profiles()


func run(tree: SceneTree, check: Callable) -> void:
	_canonical_names(check)
	_roll_is_deterministic(check)
	_roll_shape(check)
	_name_pool(check)
	_opening_is_playable(check)
	_slot_hero_merges(check)
	_talent_follows_the_person(check)
	_lobby_refresh_rerolls_talents(check)
	_reset_starts_over(check)
	_save_round_trip(check)
	_migrates_v4(check)
	_migrates_v6(check)
	_five_class_independent_recruit(check)
	await _panel_is_mounted(tree, check)


func _canonical_names(check: Callable) -> void:
	var names = preload("res://scripts/models/roster/character_names.gd")
	var library = preload("res://scripts/views/shared/characters/character_library.gd").new(true)
	var complete := true
	var count := 0
	for category in library.CATEGORIES:
		for entry in library.roles(category):
			count += 1
			var form: Variant = preload("res://data/progression/careers.json").data.forms.find_key(entry.id)
			var job: String = str(form).get_slice(".", 0) if form != null else names.group_id(entry.id)
			complete = complete and names.NAMES.has(entry.id) and library.title(entry.id) == names.NAMES[entry.id] and library.group_title(entry.id) == names.group_label(job)
	check.call(complete and count == names.NAMES.size(), "names: the complete runtime catalog uses canonical names and subcategories")
	for hero in Data.HEROES:
		check.call(hero.name == library.title(hero.visual_id) and hero.job == library.group_title(hero.visual_id), "names: gameplay and gallery agree for " + hero.id)
	var slots := {"knight":{"archetype":"warden","name":"尼尔"}}
	var before := slots.duplicate(true)
	var member := Data.slot_hero(slots,"knight")
	check.call(member.name == "统帅" and member.job == "统帅" and member.nickname == "尼尔" and slots == before, "names: old save nicknames survive without overriding formal names or changing the save")
	check.call(library.CATEGORIES.Monsters == "魔物" and names.FAMILIES.Clockwork == "机巧" and not library.CATEGORIES.has("Familiars"), "names: active faction and subcategory labels use workbook terminology")
	check.call(library.title("Humans/Alchemist/MadChemist") == "调药师" and not names.NAMES.has("Familiars/Feline/Titan"), "names: humans retain canonical names and archived familiars are excluded")

	# v15 could record a character with a different job from its slot.
	var old_state := {"slots": Data.identity_slots(), "roster": []}
	old_state.slots.knight = {"archetype": "warden", "visual": "Humans/Knight/Bulwark", "name": "旧名"}
	old_state.roster.append({"id": "knight", "archetype": "warden", "level": 9, "spec": "thorn"})
	Data.restore_character_jobs(old_state)
	var migrated: Dictionary = old_state.roster[0]
	check.call(old_state.slots.knight.visual == "Humans/Knight/Bulwark" and migrated.archetype == "knight" and migrated.level == 9 and migrated.spec == "vanguard", "legacy role keeps identity, level and specialization branch")


## 名字库：池子要够大，且刷新大厅时**不许和已入队的人重名**。
##
## 名字是"这批人是另一批人"的唯一可见信号，所以它比职业更容易被玩家察觉：
## 旅团里坐着一个莱恩，大厅里又站着一个莱恩，那就是明显露馅。
## 30 个名字的老池子还有第二个毛病：一局最多 6 人，但连刷几批之后重名概率会明显上升。
func _name_pool(check: Callable) -> void:
	var seen := {}
	var duplicated: Array[String] = []
	for name in Data.HIRE_NAMES:
		var key := String(name)
		if seen.has(key):
			duplicated.append(key)
		seen[key] = true
	check.call(duplicated.is_empty(), "names: the hire pool has no duplicates (%s)" % str(duplicated))
	check.call(Data.HIRE_NAMES.size() >= 100, "names: the hire pool is large enough (%d names)" % Data.HIRE_NAMES.size())
	# 掷一批时同一批内不重名
	var rolled := Data.roll_slots(4242)
	var batch := {}
	for slot_id in rolled:
		batch[String(rolled[slot_id].name)] = true
	check.call(batch.size() == rolled.size(), "names: one batch never repeats a name")
	# 刷新大厅之后，新人的名字必须避开已经在旅团里的人
	var model := Model.new()
	model.restore_state(Data.starting_state(9090))
	model.state.gold = 100000
	model.state.camp = 12
	var hired_names: Array[String] = []
	for member in model.state.roster:
		hired_names.append(Data.slot_name(model.state.slots, String(member.id)))
	for i in range(6):
		model.state["talent_free_at"] = 0
		model.refresh_lobby()
		var clash := ""
		for slot_id in Data.SLOTS:
			var id := String(slot_id)
			if not model.member_by_id(id).is_empty():
				continue
			var newcomer := Data.slot_name(model.state.slots, id)
			if hired_names.has(newcomer):
				clash = newcomer
		check.call(clash.is_empty(), "names: a refreshed newcomer never reuses a hired name (batch %d, %s)" % [i, clash])


## 同种子必须完全一致（否则存档重放和测试都没法复现），不同种子必须不一样。
func _roll_is_deterministic(check: Callable) -> void:
	var a := Data.roll_slots(12345)
	var b := Data.roll_slots(12345)
	check.call(JSON.stringify(a) == JSON.stringify(b), "slots: the same seed rolls the same batch")
	var c := Data.roll_slots(999)
	var differs := false
	for slot_id in Data.SLOTS:
		if String(a[slot_id].name) != String(c[slot_id].name) or String(a[slot_id].archetype) != String(c[slot_id].archetype):
			differs = true
	check.call(differs, "slots: a different seed rolls a different batch")


## 十二个槽位：前六个是六种职业的各一个，后面允许重复，名字和立绘都不重复。
func _roll_shape(check: Callable) -> void:
	var seen_names: Array = []
	var seen_visuals: Array = []
	var ok := true
	var opening_ok := true
	var last_batch := {}
	for seed_value in [7, 88, 1234, 555555, 987654321]:
		var batch := Data.roll_slots(seed_value)
		last_batch = batch
		seen_names.clear()
		seen_visuals.clear()
		var first_six: Array = []
		for index in Data.SLOTS.size():
			var slot_id := String(Data.SLOTS[index])
			var archetype := String(batch[slot_id].archetype)
			var hero_name := String(batch[slot_id].name)
			var visual := String(batch[slot_id].get("visual", ""))
			if Data.hero(archetype).is_empty() or seen_names.has(hero_name) \
				or seen_visuals.has(visual) or visual.is_empty():
				ok = false
			seen_names.append(hero_name)
			seen_visuals.append(visual)
			if index < Data.HEROES.size():
				if first_six.has(archetype):
					opening_ok = false
				first_six.append(archetype)
		if first_six.size() != Data.HEROES.size():
			opening_ok = false
	check.call(ok, "slots: every batch gives twelve unique names and twelve unique portraits")
	check.call(opening_ok, "slots: the first six slots still cover all six jobs exactly once")
	check.call(seen_names.size() == Data.SLOTS.size() and last_batch.size() == Data.SLOTS.size(),
		"slots: each batch fills every slot")


## 开局送的三个人是可以直接上阵的：一号位前排、二号位输出。
## 掷出"牧师 + 牧师"开局连第一关都过不去，而这三个人是不能刷新的。
func _opening_is_playable(check: Callable) -> void:
	var ok := true
	for seed_value in [3, 31, 314, 3141, 27182, 123456]:
		var batch := Data.roll_slots(seed_value)
		var first := String(batch[Data.SLOTS[0]].archetype)
		var second := String(batch[Data.SLOTS[1]].archetype)
		if not Data.OPENING_TANKS.has(first) or not Data.OPENING_DPS.has(second):
			ok = false
	check.call(ok, "slots: slot one is always a front-line job and slot two always deals damage")


## slot_hero 合并槽位与模板：槽位提供 id、不重复立绘及其对应的唯一正式名，模板提供职业类别与数值。
func _slot_hero_merges(check: Callable) -> void:
	var batch := Data.roll_slots(2024)
	var slot_id := String(Data.SLOTS[3])
	var row := Data.slot_hero(batch, slot_id)
	var template := Data.hero(String(batch[slot_id].archetype))
	var expected_name := Data.visual_name(String(row.visual_id), String(template.name))
	check.call(String(row.id) == slot_id and String(row.slot) == slot_id,
		"slots: a slot hero keeps its slot id")
	check.call(String(row.nickname) == String(batch[slot_id].name) and String(row.name) == expected_name,
		"slots: a slot hero uses its unique visual canonical formal name")
	check.call(String(row.job) == String(template.job) and int(row.hp) == int(template.hp),
		"slots: a slot hero takes job and stats from the job template")
	# 12 槽位（含默认 identity_slots 与任意随机种子）在招贤馆与旅团中绝不重名
	var all_unique := true
	for slots_case in [Data.identity_slots(), Data.roll_slots(2024), Data.roll_slots(4242), Data.roll_slots(98765)]:
		var seen := {}
		for sid in Data.SLOTS:
			var hname := String(Data.slot_hero(slots_case, String(sid)).get("name", ""))
			if hname.is_empty() or seen.has(hname):
				all_unique = false
			seen[hname] = true
	check.call(all_unique, "slots: all 12 slot heroes have strictly unique canonical names in lobby and roster")


## 天赋跟随角色：招募之后换多少批新人都不能动他。
## 这是"重置进度才重置一切"的唯一例外面 —— 大厅刷新不算重置。
func _talent_follows_the_person(check: Callable) -> void:
	var model := Model.new()
	var state := Data.starting_state(4242)
	# 身份映射钉死，不靠运气：刺客/法师/森卫各自有"前置职业到几级"的解锁门槛，
	# 掷到谁就是谁的档期，测"招募与天赋锁定"不该被那道门挡住。
	# 4 号位故意放成第二个游侠 —— 游侠没有解锁门槛，而且顺带钉住
	# "模型层允许两个槽位是同一职业"（界面那层还不允许，见 roll_slots 的注释）。
	state.slots = {
		"knight": {"archetype": "knight", "name": "莱恩"},
		"ranger": {"archetype": "ranger", "name": "希尔"},
		"cleric": {"archetype": "cleric", "name": "露米"},
		"mage": {"archetype": "ranger", "name": "陶恩"},
		"rogue": {"archetype": "rogue", "name": "夜雀"},
		"warden": {"archetype": "warden", "name": "奥恩"},
	}
	for member in state.roster:
		member["archetype"] = String(state.slots[member.id].archetype)
	model.restore_state(state)
	# 营火 Lv.1 只允许三种职业，第 4 个人会被上限挡住 —— 先扩建再招。
	model.state.camp = 12
	model.state.gold = 100000
	var target := String(Data.SLOTS[3])
	var before_archetype := model.archetype_of(target)
	var before_row := model.talent_of(target)
	var before_tiers := JSON.stringify({"hp": float(before_row.get("hp", 1.0)),
		"atk": float(before_row.get("atk", 1.0)), "spd": float(before_row.get("spd", 1.0))})
	check.call(model.recruit(target), "lobby: a newcomer from the lobby can be recruited")
	var hired := model.member_by_id(target)
	check.call(not hired.is_empty() and String(hired.archetype) == before_archetype,
		"lobby: the recruit keeps the job he was shown with")
	var frozen := JSON.stringify(hired.talent)
	check.call(frozen == before_tiers, "lobby: the recruit's talent is the one shown before hiring")
	# 连刷三批：已入队的人一样都不许变。
	var changed_others := false
	for i in range(3):
		model.state["talent_free_at"] = 0
		check.call(model.refresh_lobby(), "lobby: the hall can be refreshed while someone is hired")
		if JSON.stringify(hired.talent) != frozen or String(hired.archetype) != before_archetype:
			changed_others = true
	check.call(not changed_others, "lobby: refreshing the hall never touches a hired member")
	check.call(model.member_by_id(target).is_empty() == false, "lobby: the hired member stays in the roster")


## 换一批 = 换人 + 重掷天赋。salt 里如果只掺了本局 seed，
## 同一个槽位不管换多少批都会抽到同一组倍率 —— 换人只是个名字在变。
func _lobby_refresh_rerolls_talents(check: Callable) -> void:
	check.call(Data.talent_salt("mage", 5, 0) != Data.talent_salt("mage", 5, 1),
		"lobby: the talent seed carries the batch number, not just the run seed")
	var model := Model.new()
	model.restore_state(Data.starting_state(555))
	model.state.gold = 100000
	var before := JSON.stringify(model.state.talents)
	check.call(model.refresh_lobby(), "lobby: the hall refresh runs on a fresh save")
	check.call(int(model.state.lobby_rolled) == 1, "lobby: each refresh advances the batch number")
	check.call(JSON.stringify(model.state.talents) != before,
		"lobby: refreshing the hall re-rolls the talents of the people waiting")
	for candidate in model.lobby():
		var expected := Data.roll_talent(Data.talent_salt(candidate.id, 555, 1), 0, 1)
		check.call(candidate.talent == expected and candidate.talent_attempt == 0,
			"lobby: ordinary refresh uses the current camp talent pool for " + String(candidate.id))


## 重置 = 换一个种子 = 换一批人 = 天赋跟着重来。步数、资源全部回到开局。
func _reset_starts_over(check: Callable) -> void:
	var model := Model.new()
	model.restore_state(Data.starting_state(777))
	model.state.gold = 9999
	model.state.camp = 6
	var fresh := model.initial_state()
	check.call(int(fresh.gold) == 27 and int(fresh.camp) == 1,
		"reset: gold and camp go back to the opening values")
	check.call((fresh.roster as Array).size() == 3, "reset: the opening roster is three people again")
	check.call(int(fresh.seed) != 0, "reset: a fresh run always carries a rolled seed")
	var archetype_after := String(fresh.slots[Data.SLOTS[0]].archetype)
	var archetype_before := String(Data.starting_state(777).slots[Data.SLOTS[0]].archetype)
	var names_after := JSON.stringify(fresh.slots)
	var names_before := JSON.stringify(Data.starting_state(777).slots)
	check.call(names_after != names_before or archetype_after != archetype_before,
		"reset: the new run does not inherit the old batch of people")
	# 天赋也必须跟着换：salt 里掺了这一局的 seed，换局必然换一组测定结果。
	# **不能直接比两份天赋 JSON**：营火 Lv.1 只有"偏弱 / 普通"两档，
	# 两边都掷成普通时三项都是 1.00，看起来"一模一样"，但那只是巧合（约 10% 概率），
	# 拿它当断言会变成随机红。这里比 salt 本身，才是真的"换了种子"。
	check.call(int(fresh.seed) != 777, "reset: a reset never reuses the previous run seed")
	check.call(Data.talent_salt(Data.SLOTS[0], int(fresh.seed), 0) != Data.talent_salt(Data.SLOTS[0], 777, 0),
		"reset: talents are re-rolled with the new batch")


## 存档往返：槽位映射和成员职业都要原样回来。
func _save_round_trip(check: Callable) -> void:
	var store := SaveStore.new("user://test_lobby_round_trip.json")
	var state := Data.starting_state(31337)
	var model := Model.new()
	model.restore_state(state)
	model.state.gold = 400
	check.call(store.write(model.export_state()) == OK, "save: the current state writes cleanly")
	var loaded := store.read()
	check.call(not loaded.is_empty(), "save: the current state reads back")
	if loaded.is_empty():
		return
	check.call(JSON.stringify(loaded.slots) == JSON.stringify(state.slots),
		"save: the slot mapping survives a round trip")
	var same_jobs := true
	for member in loaded.roster:
		var original := {}
		for row in state.roster:
			if String(row.id) == String(member.id):
				original = row
		if String(member.get("archetype", "")) != String(original.get("archetype", "")):
			same_jobs = false
	check.call(same_jobs, "save: every member keeps the job he was rolled with")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store.path))


## 五职业 9.2 招募交易与独立入队：验证真实 execute 连招同模板、原子拒绝、满员与存读档。
func _five_class_independent_recruit(check: Callable) -> void:
	const FiveModel = preload("res://scripts/models/roster/five_class_model.gd")
	const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
	var model := FiveModel.new()
	prepare_legacy_roster(model)
	var s: Dictionary = model.state
	var f: Dictionary = s.five_class
	s.cleared = [Data.stage_id(0, 1), Data.stage_id(0, 2)]
	s.gold = 50000
	s.roster[0].level = 10
	f.buildings.tavern = 2
	f.shop = ["knight", "mage"]
	model.sync_profiles()
	var before_rogue: Dictionary = model.member_by_id("rogue").duplicate(true)
	var before_cleric: Dictionary = model.member_by_id("cleric").duplicate(true)
	var before_serial := int(f.member_serial)
	var projected := model.class_candidate_profile("knight")
	var quote1 := model.availability("five_first", "knight")
	check.call(bool(quote1.ok) and int(quote1.cost) == int(Rules.book.market.first) and int(f.member_serial) == before_serial,
		"five_recruit: first quote is pure and uses first price")
	var gold := int(s.gold)
	var r1 := model.execute("five_first", "knight")
	check.call(bool(r1.ok) and String(r1.get("template_id", "")) == "knight" and String(r1.get("member_id", "")) != "knight" and Rules.template_id(String(r1.get("member_id", ""))) == "knight",
		"five_recruit: first recruit allocates an independent member id")
	check.call(int(s.gold) == gold - int(Rules.book.market.first) and bool(f.first_used) and f.shop == ["knight", "mage"],
		"five_recruit: first recruit deducts first price without consuming shop slot")
	var m1 := model.member_by_id(String(r1.member_id))
	check.call(int(m1.level) == 1 and int(f.members[r1.member_id].xp) == 0 and m1.level == projected.level and int(f.members[r1.member_id].copies) == 1,
		"five_recruit: first recruit starts at level 1 without extra copies")
	# 模拟同模板成员在远征锁定中：购买新个体不应被拦截，也不得改动原出战者。
	s.cleared.append(Data.stage_id(0, 3))
	s.party = ["rogue", "cleric", String(r1.member_id)]
	model.set_expedition_party_locked(0, true)
	gold = int(s.gold)
	var r2 := model.execute("five_buy", "knight")
	check.call(bool(r2.ok) and String(r2.get("template_id", "")) == "knight" and String(r2.get("member_id", "")) != String(r1.member_id),
		"five_recruit: shop repeat recruit succeeds while same template is locked on expedition")
	check.call(int(s.gold) == gold - int(Rules.book.market.repeat) and f.shop == ["", "mage"],
		"five_recruit: shop repeat recruit charges repeat price and consumes matching slot")
	var m2 := model.member_by_id(String(r2.member_id))
	check.call(int(m2.level) == 1 and int(f.members[r2.member_id].xp) == 0 and int(f.members[r2.member_id].copies) == 1,
		"five_recruit: shop repeat recruit stays an independent level-1 one-copy member")
	# 重复点击已售出货位必须原子拒绝。
	gold = int(s.gold)
	var dup := model.execute("five_buy", "knight")
	check.call(not bool(dup.ok) and String(dup.code) == "five.sold" and int(s.gold) == gold and s.roster.size() == 4,
		"five_recruit: duplicate buy on consumed shop slot is rejected atomically")
	# 指定招募不得错误消耗普通货位。
	f.shop = ["knight", "mage"]
	var discount := int(Rules.book.camp_progression.direct_discount_pct[int(f.buildings.tavern)])
	var direct_cost := roundi(int(Rules.book.market.direct) * (100 - discount) / 100.0)
	gold = int(s.gold)
	var r3 := model.execute("five_direct", "knight")
	check.call(bool(r3.ok) and String(r3.get("template_id", "")) == "knight" and String(r3.get("member_id", "")) not in [String(r1.member_id), String(r2.member_id)],
		"five_recruit: direct recruit allocates a third distinct individual")
	check.call(int(s.gold) == gold - direct_cost and f.shop == ["knight", "mage"],
		"five_recruit: direct recruit charges direct price and preserves ordinary shop slot")
	check.call(model.member_by_id("rogue").level == before_rogue.level and model.member_by_id("cleric").level == before_cleric.level and int(f.members["rogue"].copies) == 1 and int(f.members["cleric"].copies) == 1,
		"five_recruit: starting legacy members stay untouched with original keys")
	# 原子拒绝：个体 ID 当作模板、资费不足、序号耗尽。
	var before_snap := JSON.stringify(model.export_state())
	var bad_id := model.execute("five_direct", String(r1.member_id))
	check.call(not bool(bad_id.ok) and String(bad_id.code) == "five.pool" and JSON.stringify(model.export_state()) == before_snap,
		"five_recruit: individual member id is rejected as a template atomically")
	s.gold = 100
	var broke := model.execute("five_direct", "knight")
	check.call(not bool(broke.ok) and String(broke.code) == "five.resources" and int(s.gold) == 100 and s.roster.size() == 5,
		"five_recruit: insufficient gold is rejected atomically")
	s.gold = 50000
	var saved_serial := int(f.member_serial)
	f.member_serial = Rules.MAX_MEMBER_SERIAL
	var exhausted := model.execute("five_direct", "knight")
	check.call(not bool(exhausted.ok) and String(exhausted.code) == "five.identity_limit" and int(s.gold) == 50000 and s.roster.size() == 5 and f.shop == ["knight", "mage"],
		"five_recruit: exhausted serial is rejected atomically")
	f.member_serial = saved_serial
	# 199 -> 200 -> 拒绝。
	while s.roster.size() < 199:
		if Rules.add_individual(s, "rogue").is_empty():
			break
	check.call(s.roster.size() == 199, "five_recruit: roster fills to 199 before boundary recruit")
	gold = int(s.gold)
	var r200 := model.execute("five_direct", "knight")
	check.call(bool(r200.ok) and s.roster.size() == 200 and int(s.gold) == gold - direct_cost,
		"five_recruit: 200th member can be recruited")
	var at_cap := JSON.stringify(model.export_state())
	var r201 := model.execute("five_direct", "knight")
	check.call(not bool(r201.ok) and String(r201.code) == "five.roster_full" and r201.reason == GameText.five_class("market.roster_full") and JSON.stringify(model.export_state()) == at_cap,
		"five_recruit: 201st member is rejected atomically")
	# 存读档往返。
	var round_trip := SaveStore.validate(JSON.parse_string(JSON.stringify(model.export_state())))
	check.call(not round_trip.is_empty(), "five_recruit: 200-member state validates after JSON round trip")
	if not round_trip.is_empty():
		var restored := FiveModel.new()
		restored.restore_state(round_trip)
		check.call(restored.state.roster.size() == 200 and bool(restored.state.five_class.first_used),
			"five_recruit: restored save preserves roster count and first_used")
		check.call(not restored.member_by_id(String(r1.member_id)).is_empty() and not restored.member_by_id(String(r2.member_id)).is_empty() and not restored.member_by_id(String(r3.member_id)).is_empty(),
			"five_recruit: restored save preserves all three recruited individuals")
		check.call(not restored.member_by_id("rogue").is_empty() and not restored.member_by_id("cleric").is_empty(),
			"five_recruit: restored save preserves legacy starting keys")


## v4 老档：没有 slots / archetype，迁移之后必须补成恒等映射，而不是把档判坏。
func _migrates_v4(check: Callable) -> void:
	var legacy := Data.starting_state()
	legacy["version"] = 4
	legacy.erase("slots")
	legacy.erase("seed")
	legacy.erase("lobby_rolled")
	for member in legacy.roster:
		member.erase("archetype")
	var migrated := SaveStore.validate(legacy)
	check.call(not migrated.is_empty(), "save: a v4 save still validates after migration")
	if migrated.is_empty():
		return
	check.call(int(migrated.version) == SaveStore.CURRENT_VERSION, "save: migration reaches the current save version")
	check.call(String(migrated.slots[Data.SLOTS[0]].archetype) == String(Data.SLOTS[0]),
		"save: migration maps every old job onto its own slot")
	var ok := true
	for member in migrated.roster:
		var expected_job := "knight" if member.id == "cleric" else String(member.id)
		if String(member.get("archetype", "")) != expected_job:
			ok = false
	check.call(ok, "save: migration restores old jobs and maps the historical Paladin to his current job")


## v6 老档：只认识**六个**槽位（12 槽之前的形状），而且槽位里没有立绘。
##
## **必须手写这份形状**。拿 `Data.starting_state()` 改个版本号是测不出问题的：
## 它本来就十二个槽位齐全，缺键这条路径根本走不到。2026-11-25 玩家丢档就是
## "`_slots_block()` 要求十二个槽位一个不少，而 v6 档只有六个"—— 测试全绿，真档全丢。
func _migrates_v6(check: Callable) -> void:
	var legacy := Data.starting_state()
	legacy["version"] = 6
	legacy.erase("party_b")
	var six := {}
	for index in 6:
		var slot_id := String(Data.SLOTS[index])
		var row: Dictionary = (legacy.slots[slot_id] as Dictionary).duplicate(true)
		row.erase("visual")
		six[slot_id] = row
	legacy["slots"] = six
	var camp := int(legacy.camp)
	var gold := int(legacy.gold)
	var cleared: Array = (legacy.cleared as Array).duplicate()
	var migrated := SaveStore.validate(legacy)
	check.call(not migrated.is_empty(), "save: a six-slot v6 save still validates after migration")
	if migrated.is_empty():
		return
	check.call((migrated.slots as Dictionary).size() == 12,
		"save: migration fills the six slots an old save never had")
	check.call(int(migrated.camp) == camp and int(migrated.gold) == gold
		and (migrated.cleared as Array) == cleared,
		"save: migration keeps camp / gold / cleared exactly as they were")
	check.call((migrated.party_b as Array).is_empty(), "save: migration never invents a second team")
	var kept := true
	var visuals := {}
	for slot_id in six:
		var before: Dictionary = six[slot_id]
		var after: Dictionary = migrated.slots.get(slot_id, {})
		var expected_job := "knight" if slot_id == "cleric" else String(before.get("archetype", ""))
		if String(after.get("archetype", "")) != expected_job \
			or String(after.get("name", "")) != String(before.get("name", "")):
			kept = false
	for slot_id in migrated.slots:
		var visual := String((migrated.slots[slot_id] as Dictionary).get("visual", ""))
		if visual.is_empty() or visuals.has(visual):
			kept = false
		visuals[visual] = true
	check.call(kept, "save: migration keeps nicknames and assigns unique portraits with their current jobs")


## 大厅面板必须挂在营地页上：挂在别处、或者根本没挂上，玩家就还是找不到招募入口。
func _panel_is_mounted(tree: SceneTree, check: Callable) -> void:
	var game := Game.instantiate()
	tree.root.add_child(game)
	await tree.process_frame
	# 先喂一份真实快照：没有 presentation 的话面板会保持空壳，测不到内容。
	var model := Model.new()
	model.restore_state(Data.starting_state(1234))
	game.render(model.snapshot())
	game._navigate("camp")
	await tree.process_frame
	var rows: Node = game.lobby_rows
	check.call(rows != null, "lobby: the newcomer panel is mounted at all")
	if rows != null:
		check.call(game.pages.camp.is_ancestor_of(rows), "lobby: the newcomer panel lives on the camp page")
		check.call(game.lobby_header != null and not bool(game.lobby_header.text.is_empty()),
			"lobby: the refresh button carries a price label")
	model.state.camp = 8
	model.state.gold = 0
	game.pages.camp.open_drawer("visitors")
	game.pages.camp.visitors_panel.visible = true
	game.render(model.snapshot())
	var first_card: Control = game.lobby_rows.get_child(0)
	var first_action: Button = first_card.get_child(-1)
	var first_id: String = game.presentation.lobby[0].id
	var _unavailable: Dictionary = game.presentation.members[first_id].actions.recruit
	check.call(first_action.disabled and first_action.tooltip_text.is_empty(), "lobby: an unaffordable recruit is disabled without a button tooltip")
	model.state.gold = 100000
	game.render(model.snapshot())
	check.call(game.lobby_rows.get_child(0) == first_card and not first_action.disabled, "lobby: new funds enable recruitment without rebuilding or shifting the candidate card")
	model.state.gold = 0
	game.render(model.snapshot())
	check.call(first_action.disabled and first_action.tooltip_text.is_empty(), "lobby: spending funds disables an unchanged candidate without a button tooltip")
	game.queue_free()
	await tree.process_frame
