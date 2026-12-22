extends SceneTree
## 从空档逐波运行远征，记录真实战斗帧、重刷奖励、两队派遣时间及每日收支。
## godot --headless --path . --script tools/balance/simulate_campaign.gd -- sample 127 8 4 240
## 参数为日志名、起始种子、离线小时、路线、截止天数。每个样本另起日志，不读取或写入玩家存档。
## 路线 0 主队优先，1 两队同练，2 优先换装，3 打造套装，4 按强化缺口分工。
## 可选第六个参数为改变派遣偏好的首日。例：181 代表从第 181 天起，甲队缺金装时优先高掉率区。
## 在线掉落与正式游戏一样独立抽取，起始种子不保证整条路线完全相同。
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const R = Model.Rules
const Cert = Model.Income.Certificates
const Race = preload("res://scripts/models/expedition/race.gd")
const Setup = Race.Setup
const Exp = Setup.Expedition
const Sim = Race.Sim
const Talents = Race.Talents

const LAST_STAGE := 100
const LOG_DIR := "res://.local/artifacts/balance-pass/"
const Costs = preload("res://scripts/models/roster/equipment_rules.gd")
const BREAK_WINDOW := [3, 6, 4]
const WEIGHT := [0.56, 0.83, 0.68]
const SIDE_QUALITY := [2, 3, 3]
const SIDE_ENH := [5, 8, 7]


class ClockModel:
	extends Model
	var clock := 1800000000.0

	func progression_time() -> float:
		return clock


var m: ClockModel
var out: FileAccess
var day := 0
var stage := 0
var used := 0.0
var combat_seconds := 0.0
var retries := 0
var offline_hours := 8
var run_seed := 0
var style := 0
var workshop := false
var split_goals := false
var switch_day := 0
var actions := {}
var workshop_needs := {}
var last_workshop := 0
var farm_time := [{}, {}]
var routes := []
var last_b_loss := {}
var last_pref := [0, 0]
var rolls := 0
var last_roll := 0
var day_attempts := 0
var daily_reward := {}
var invalid_battle := false
var yesterday := 0
var recruited := 0
var last_hire := 0
var purchases := {}
var lowest := 0
var repeat_num := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if (
		args.size() not in [5, 6]
		or not args[0].is_valid_identifier()
		or not args[1].is_valid_int()
		or args[2] not in ["8", "22"]
		or args[3] not in ["0", "1", "2", "3", "4"]
		or not args[4].is_valid_int()
		or int(args[4]) <= 0
		or (args.size() == 6 and (not args[5].is_valid_int() or int(args[5]) <= 0))
	):
		push_error("Expected: run_name seed 8|22 plan_0_to_4 max_days [switch_day]")
		quit(1)
		return
	var path := LOG_DIR + args[0] + ".jsonl"
	if FileAccess.file_exists(path):
		push_error("Choose an unused run name.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	out = FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		push_error("Cannot open " + path)
		quit(1)
		return
	m = ClockModel.new()
	run_seed = int(args[1])
	offline_hours = int(args[2])
	split_goals = int(args[3]) == 4
	workshop = int(args[3]) >= 3
	style = mini(2, int(args[3]))
	switch_day = int(args[5]) if args.size() == 6 else 0
	seed(run_seed)
	m.clock = 1800057600.0 + run_seed
	var s := m.state
	s.created_at = int(m.clock)
	s.last_seen = int(m.clock)
	s.five_class.clock.day = 0
	s.seed = run_seed
	for d in range(1, int(args[4]) + 1):
		day = d
		play_day(d)
		if invalid_battle:
			quit(1)
			return
		if absf(used - 7200.0) > 0.01:
			push_error("Daily budget exceeded")
			quit(1)
			return
		var row := summary()
		row.merge(
			{
				"lowest": lowest,
				"roster": s.roster.size(),
				"recruited": recruited,
				"spent_gold": purchases,
				"level_b": s.party_b.map(func(uid: String) -> int: return m.member_by_id(uid).level),
				"old": repeat_num,
				"attempts": day_attempts,
				"reward": daily_reward,
				"materials": s.materials,
				"teamA": m.Income.rates(m, 0),
				"teamB": m.Income.rates(m, 1),
				"gold": s.gold,
				"wood": s.wood,
				"books": s.five_class.handbooks,
				"build": s.five_class.buildings,
				"stones": s.five_class.drops.stones,
				"active": s.five_class.assignments,
				"inventory": s.five_class.inventory.size(),
				"prom": s.five_class.promotion_stones,
				"spent": combat_seconds
			}
		)
		row.merge(
			{
				"plan": int(args[3]),
				"switch_day": switch_day,
				"initial_seed": run_seed,
				"offline": offline_hours,
				"actions": actions,
				"wallet": s.five_class.equipment.wallet,
				"farm": farm_time,
				"routes": routes,
				"online": used,
				"rolls": rolls,
				"tickets": s.five_class.aptitude_tickets
			}
		)
		emit(row)
		if d <= 4 or d % 10 == 0 or yesterday != stage:
			print("DAY ", day, " ", stage, " ", row.level, " q", row.q, " ", row.books, " ", row.active)
		yesterday = stage
		if row.level.size() == 5 and row.level.min() >= 100 and stage == LAST_STAGE:
			break
	print("DONE ", day, " ", stage, " ", summary().level, " ", LOG_DIR + args[0] + ".jsonl")
	out.close()
	quit()


func play_day(d: int) -> void:
	var s := m.state
	# 每天只结算约定的两个时间段，剩余时间不计收益。
	m.clock = 1800057600.0 + run_seed + (d - 1) * 86400.0
	used = 0
	lowest = int(s.gold)
	daily_reward = {}
	day_attempts = 0
	repeat_num = 0
	farm_time = [{}, {}]
	routes = []
	camp()
	if stage >= 5 and stage < LAST_STAGE:
		select_run(1, false)
		# 乙队已经重刷成功时，不重复追首刷奖励。
		if (
			repeat_num == 0
			and (not workshop or (retries > 0 and (not split_goals or s.five_class.aptitude_tickets < 18)))
			and (style == 0 and retries > 0 or style == 1 and d % 3 != 0 or style == 2)
		):
			var mode := retries
			retries = 0
			var n := active_stage(0)
			if n < 1 or n >= stage:
				n = maxi(1, stage - (2 if style == 2 else 4))
			fight(0, n)
			improve()
			retries = mode
	if stage < LAST_STAGE:
		while used < 6400 and stage < LAST_STAGE:
			day_attempts += 1
			if not fight(0, stage + 1):
				retries += 1
				if stage >= 5 and (retries == 1 or (style == 0 and retries % 2 == 1 and retries < 6)):
					continue
				break
			retries = 0
			stage += 1
			if stage <= 4:
				for unit: Dictionary in s.roster:
					if not unit.id in s.party and s.party.size() < m.party_cap():
						m.toggle_party(unit.id, 0)
			improve()
			if stage == 5 and not s.party_b.is_empty():
				select_run(1, false)
	select_run(0, false)
	if used < 6000:
		tick(6000 - used)
	camp()
	select_run(1, true)
	select_run(0, true)
	if used < 7200:
		tick(7200 - used)
	s.last_seen = int(m.clock)
	track(offline_hours * 3600.0)
	m.clock += offline_hours * 3600
	m.apply_offline(int(m.clock))
	improve()


func summary() -> Dictionary:
	var row := {"day": day, "stage": stage, "level": [], "q": [], "attack": [], "gear": []}
	for uid: String in m.state.party:
		var hero := m.member_by_id(uid)
		row.level.append(hero.level)
		row.q.append(hero.five.quality)
		row.get_or_add("enh", []).append(
			hero.five.gear_effects.flat.atk if hero.five.has("gear_effects") else 0
		)
		row.attack.append(hero.five.atk)
		row.get_or_add("talents", []).append(Talents.TalentTree.spent(hero.five.talent_ranks))
		row.get_or_add("exp", []).append(R.total_xp(hero.level) + hero.five.xp)
		for item: String in hero.five.items.values():
			row.gear.append(int(m.state.five_class.inventory.get(item, {}).get("q", -1)))
	return row


func emit(row: Dictionary) -> void:
	out.store_line(JSON.stringify(row))
	out.flush()


func tick(dt: float) -> void:
	track(dt)
	used += dt
	m.clock += dt
	m.tick(dt)


func fight(team: int, number: int) -> bool:
	var party := m.party_of(team)
	var s := m.state
	var board := Exp.map_of(number - 1)
	var cells := Exp.smart_default_placements(board, party, s.roster, s.slots)
	if team == 0 and number > 5 and number > stage and party.size() == 5 and retries > 0:
		var mode := retries % 6
		var units: Array = party.duplicate()
		if mode == 1:
			units.reverse()
			cells = Exp.smart_default_placements(board, units, s.roster, s.slots)
		elif mode >= 2:
			var pool: Array = Exp.deployable_cells(board).all.duplicate()
			var midpoint: float = (board.height - 1) / 2.0
			var occupied := []
			for uid: String in [party[2], party[0], party[4], party[3], party[1]]:
				var job := R.job(uid)
				var forward := job in ["knight", "rogue"]
				var line := 1.0 if job in ["ranger", "rogue"] else -1.0
				var cx: float = 1 if not forward else 9
				var cy: float = midpoint
				match mode:
					2:
						cy += line * (2 if forward else 3)
					3:
						cx = 1 if forward else 0
					4:
						cy = midpoint - 1.5 + line
						cx = 0.5 if not forward else 3.0
					5:
						cy = midpoint + 1.5 + line
						cx = 0.5 if not forward else 3.0
				var aim := Vector2(cx, cy)
				pool.sort_custom(
					func(a: Vector2i, b: Vector2i) -> bool:
						return Vector2(a).distance_squared_to(aim) < Vector2(b).distance_squared_to(aim)
				)
				for c: Vector2i in pool:
					if (
						c in occupied
						or not Exp.is_cell_deployable(board, c, Exp.hero_class_id(uid, s.roster, s.slots)).ok
					):
						continue
					occupied.append(c)
					cells[uid] = c
					break
	var mods := {}
	for uid: String in party:
		var raw: Dictionary = m.combat_mods_for(uid, team).duplicate(true)
		raw.erase("five_oil")
		mods[uid] = raw
	var setup := Setup.build(
		number - 1, party, s.roster, run_seed + day * 1000 + number * 7 + retries, cells, s.slots, mods
	)
	if not setup.ok:
		invalid_battle = true
		push_error("bad placement " + str(number))
		return false
	var opening := Cert.freeze(s.five_class, number - 1, cells)
	var ticks := 0
	var cleared := 0
	for i in setup.waves.size():
		var sim := Sim.new()
		var budget := int(setup.rules.total_ticks) - ticks
		if budget <= 0:
			break
		if not sim.start_wave(setup, i, {"budget_ticks": budget}).is_empty():
			invalid_battle = true
			push_error("bad wave")
			return false
		while sim._status == "running":
			sim.step()
		ticks += sim.active_ticks()
		if sim.wave_outcome() != "clear":
			break
		cleared += 1
	var won: bool = cleared == setup.waves.size()
	var seconds := ticks / 60.0
	combat_seconds += seconds
	tick(seconds)
	var row := summary()
	row.merge(
		{
			"tactic": retries % 6 if number > stage and team == 0 else 0,
			"cells": Cert.cells_of(cells),
			"team": team,
			"number": number,
			"ticks": ticks,
			"won": won,
			"waves": cleared
		}
	)
	emit(row)
	if not won:
		return false
	var cert := Cert.record(s.five_class, team, opening, seconds)
	var payout := m.five_victory(Exp.region_of(number - 1), Exp.stage_of(number - 1), team, false)
	if number <= stage or team == 1:
		repeat_num += 1
		for k: String in ["xp", "wood", "promotion_stones", "aptitude_tickets"]:
			daily_reward[k] = daily_reward.get(k, 0) + int(payout.get(k, 0))
	if cert.get("pending", false):
		Cert.switch(s.five_class, team, opening.stage_id, opening.cells, true)
	dispatch(team, number)
	return true


func dispatch(team: int, number: int) -> bool:
	var f: Dictionary = m.state.five_class
	var record: Dictionary = Cert.snapshot(f, team).selected.get(Exp.stage_id_at(number - 1), {})
	if record.is_empty():
		return false
	if not Cert.switch(f, team, record.stage_id, record.cells).ok:
		return false
	m.dispatch(team, number - 1)
	return true


func active_stage(team: int) -> int:
	return int(Cert.active(m.state.five_class, team).get("index", -1)) + 1


# 切换前按已生效的通关记录累计时长。未满一次的掉落进度由转派操作清零。
func track(dt: float) -> void:
	for team in 2:
		var n := active_stage(team)
		if n > 0:
			farm_time[team][n] = float(farm_time[team].get(n, 0)) + dt


func mean_lv(party: Array) -> float:
	var total := 0
	for uid: String in party:
		total += int(m.member_by_id(uid).level)
	return total / float(maxi(1, party.size()))


# 按实穿装备计算接下来两次强化的原料缺口，乙队只计算到本路线的强化目标。
func upgrade_bills() -> Dictionary:
	var s := m.state
	var f: Dictionary = s.five_class
	var totals := [0, 0, 0]
	for uid: String in s.party + s.party_b:
		for i in R.SLOTS.size():
			var slot: String = R.SLOTS[i]
			var item: Dictionary = f.inventory.get(f.members[uid].items[slot], {})
			if item.is_empty() or item.q < 2:
				continue
			var target := mini(10 if uid in s.party else int(SIDE_ENH[style]), item.enhance + 2)
			var finish := Costs.cumulative(slot, item.q, target)
			var now := Costs.cumulative(slot, item.q, item.enhance)
			totals[i] += maxi(0, finish.material - now.material)
	var need := {}
	var units := [s.materials.iron, s.materials.hide, s.materials.dust]
	for i in 3:
		if totals[i] > units[i]:
			need[i + 1] = 65.0 + 15.0 * (totals[i] - units[i]) / totals[i]
	return need


# 紫材、金材未开放时，同一尾号实际掉落一阶突破石。
func specialty(n: int) -> int:
	var materials := Model.StageDrops.materials(n)
	if (n % 10 == 8 and not materials.has("purple")) or (n % 10 == 9 and not materials.has("gold_mat")):
		return -1
	return n % 10


func shopping_list(team: int, other: int, long: bool, lack: bool) -> Dictionary:
	var s := m.state
	var f: Dictionary = s.five_class
	var need := {}
	if split_goals:
		need = upgrade_bills()
		need.merge(workshop_needs, true)
		if f.aptitude_tickets < 12 and stage >= 6:
			need[6] = 45
		if lack and (team == 1 or (other < 10 and stage >= 10)):
			need[0] = 50
		if other > 0:
			need.erase(specialty(other))
		return need
	var mats := [int(s.materials.iron) / 6.0, int(s.materials.hide) / 3.0, float(s.materials.dust)]
	var aim := int([50, 100, 200][style])
	for i in 3:
		if mats[i] < aim:
			need[i + 1] = 70 - 40 * mats[i] / aim
	if workshop:
		for tail: int in workshop_needs:
			need[tail] = workshop_needs[tail]
	if lack:
		need[0] = 60 if team == 1 or style == 1 or not long else 20
	if f.aptitude_tickets < 8 + style * 4 and stage >= 6:
		need[6] = 48
	if f.handbooks < 2000 and stage < 10:
		need[4] = 45
	return need


func stage_value(n: int, expected: Dictionary, team: int, party: Array, ceiling: int, long: bool) -> float:
	var score := 0.0
	var f: Dictionary = m.state.five_class
	if split_goals:
		var rates: float = (expected.handbooks + expected.xp * party.size()) / 60.0
		var new_gear: float = 0.0
		var weights := Model.StageDrops._weights(n)
		# 此处只比较品质提升空间，具体部位和职业由游戏掉落结算。
		for uid: String in party:
			for part: String in R.SLOTS:
				var q := int(f.inventory.get(f.members[uid].items[part], {}).get("q", -1))
				var probability := 0.0
				for quality in range(q + 1, 5):
					probability += float(weights[quality]) / 10000.0
				new_gear += probability
		score = rates + new_gear * 4.0
		if team == 0 and n == stage:
			score += 10.0
		if team == 1 and n == ceiling:
			score += 3.0
		return score
	score = expected.handbooks / 45.0 + expected.xp / 8.0
	if long and style == 0:
		score *= 1.6
	if n >= 81:
		score += [3.0, 7.0, 22.0][style]
	elif n >= 61:
		score += [2.0, 6.0, 17.0][style]
	elif n >= 21:
		score += 4
	if workshop:
		score = score * 0.6 + 20.0 * float(n) / ceiling
		if team == 0 and long and n == stage:
			score += 16
	return score


# 用途权重是验算假设。主队复用已通关的部署，乙队没有对应记录时需单独打赢。
func select_run(team: int, long: bool) -> void:
	var s := m.state
	var f: Dictionary = s.five_class
	var party := m.party_of(team)
	if party.is_empty() or stage == 0 or used > 6520:
		return
	var lv := floori(mean_lv(party))
	var other := active_stage(1 - team)
	var ceiling := stage if team == 0 else mini(stage - 1, maxi(4, floori(lv * 0.85) + 2))
	if ceiling < 1:
		return
	var priority := {}
	var lack := false
	for uid: String in s.party + s.party_b:
		var d: Dictionary = f.members[uid]
		var tier := int(d.breaks) + 1
		var q := int(d.quality)
		if (
			q < (4 if uid in s.party else int(SIDE_QUALITY[style]))
			and f.promotion_stones < int(R.book.income.aptitude.stone_costs[q])
		):
			lack = true
		if tier <= 4 and m.member_by_id(uid).level >= 20 * tier - int(BREAK_WINDOW[style]):
			var n := 7 + 20 * (tier - 1)
			var missing := 5 - int(f.drops.stones["break_" + str(tier)])
			if missing <= 0:
				continue
			if stage >= n:
				priority[n] = 125
			elif tier > 1 and stage >= n - 6 and f.drops.stones["break_" + str(tier - 1)] < 4 * missing:
				priority[n - 20] = 110
	var need := shopping_list(team, other, long, lack)
	var seek_gold: bool = team == 0 and switch_day > 0 and day >= switch_day and summary().gear.count(4) < 15
	var best := -1.0
	var chosen := 0
	var known: Dictionary = Cert.snapshot(f, team).selected
	for n in range(ceiling, 0, -1):
		if other == n:
			continue
		if int(last_b_loss.get(n, -10)) + 2 > lv and team == 1:
			continue
		var rec: Dictionary = known.get(Exp.stage_id_at(n - 1), {})
		if team == 0 and rec.is_empty():
			continue
		var expected := m.Income.preview(m, n, float(rec.get("seconds", 50.0)), -1, true)
		var score := stage_value(n, expected, team, party, ceiling, long)
		if seek_gold and n >= 81:
			score += 25
		score += priority.get(n, need.get(specialty(n), 0))
		if rec.is_empty():
			score -= 3
		if active_stage(team) == n:
			score += 1
		if score > best:
			best = score
			chosen = n
	if chosen <= 0:
		return
	if stage >= 21 and day - int(last_pref[team]) >= int([7, 5, 3][style]):
		var worst := 99
		var job := ""
		for uid: String in party:
			var w: Dictionary = f.inventory.get(f.members[uid].items.weapon, {})
			var value := int(w.get("q", -1)) * 11 + int(w.get("enhance", 0))
			if value < worst and value < 44:
				worst = value
				job = R.job(uid)
		if job != "" and m.execute("five_drop", "preference:%d:%s" % [team, job]).ok:
			last_pref[team] = day
	var ok := chosen == active_stage(team) or dispatch(team, chosen)
	if not ok and team == 1:
		ok = fight(1, chosen)
		if not ok:
			last_b_loss[chosen] = lv
			if active_stage(1) == 0 and chosen != 4:
				fight(1, 4)
	routes.append([team, long, chosen, active_stage(team), ok])


func reroll() -> void:
	if last_roll == day or day < 3:
		return
	last_roll = day
	var s := m.state
	for j in int([2, 4, 8][style]):
		var uid: String = s.party[(day + j) % s.party.size()]
		var d: Dictionary = s.five_class.members[uid]
		if int(d.quality) < 2:
			continue
		var key := "hp" if R.job(uid) == "knight" else "atk"
		var mask := 0
		if int(d.aptitude[key]) >= int(R.Aptitude.cap(d.quality)) * 0.85:
			mask = 1 if key == "hp" else 2
		if not m.execute("five_aptitude", uid + "@manual@" + str(d.aptitude_revision) + "@" + str(mask)).ok:
			break
		var a: Dictionary = d.aptitude
		var b: Dictionary = d.aptitude_pending.candidate
		var accept: bool = b.hp + b.atk + b.def + b[key] > a.hp + a.atk + a.def + a[key]
		m.execute(
			"five_aptitude", uid + ("@accept@" if accept else "@keep@") + str(d.aptitude_revision) + "@0"
		)
		rolls += 1


func plan_gear() -> void:
	if last_workshop == day or stage < 5:
		return
	last_workshop = day
	workshop_needs = {}
	var s := m.state
	var jobs := 0
	var crafted := false
	for uid: String in s.party:
		var kind := "hp" if R.job(uid) == "knight" else "atk"
		for slot: String in R.SLOTS:
			var f: Dictionary = s.five_class
			var id: String = f.members[uid].items[slot]
			var item: Dictionary = f.inventory.get(id, {})
			var q := int(item.get("q", -1))
			var goal := 3 if stage >= 28 and q < 3 else maxi(2, q)
			var tier := "normal" if goal == 2 else ("purple" if goal == 3 else "gold")
			if not f.get("progression", {}).get("blueprints", {}).has(kind + "_" + tier):
				if not trade({"action": "learn", "tier": tier, "choice_id": kind}):
					if goal == 3:
						workshop_needs[8] = 93
					if goal == 4:
						workshop_needs[9] = 93
					continue
			if q < goal and not crafted and s.gold > 3000:
				crafted = trade(
					{"action": "craft", "choice_id": kind, "job": R.job(uid), "slot": slot, "q": goal}
				)
				if not crafted and goal == 3 and s.five_class.equipment.wallet.purple < 10:
					workshop_needs[8] = 80
				continue
			if q < 2:
				continue
			if (
				item.get("series", "") != kind
				and not trade({"action": "change", "target_uid": id, "choice_id": kind})
			):
				if stage >= 28:
					workshop_needs[8] = 75
				continue
			if int(s.five_class.equipment.wallet.stone) < 1:
				workshop_needs[5] = 45
				continue
			var aff: Dictionary = s.five_class.inventory[id].get("affix", {})
			if aff.get("kind", "") == kind:
				continue
			if jobs >= 4:
				continue
			if not trade({"action": "enchant", "target_uid": id}):
				continue
			var offer: Dictionary = s.five_class.progression.pending[id]
			var use: bool = (
				aff.is_empty()
				or offer.new.kind == kind
				or (offer.new.kind == aff.kind and offer.new.bp > aff.bp)
			)
			trade({"action": "accept" if use else "keep", "target_uid": id, "candidate_id": offer.id})
			jobs += 1
	if crafted:
		outfit()


func camp() -> void:
	var s := m.state
	for i in 40:
		var f: Dictionary = s.five_class
		if f.buildings.training < 10 and m.execute("five_build", "training").ok:
			continue
		if f.buildings.fire < 30 and m.execute("five_build", "fire").ok:
			continue
		if f.buildings.tavern < 10 and m.execute("five_build", "tavern").ok:
			continue
		if f.buildings.forge < 10 and m.execute("five_build", "forge").ok:
			continue
		break
	if last_hire != day and s.gold >= 30000 and s.five_class.buildings.tavern >= 2:
		var owned := {}
		for u: Dictionary in s.roster:
			owned[R.template_id(u.id)] = true
		for id: String in R.book.heroes:
			if owned.has(id) or not R.unlocked(s, id):
				continue
			var before := int(s.gold)
			if m.execute("five_direct", id).ok:
				purchases.hire = int(purchases.get("hire", 0)) + before - int(s.gold)
				last_hire = day
				recruited += 1
				break
	outfit()
	if workshop:
		plan_gear()
	var fnew: Dictionary = s.five_class
	if fnew.inventory.size() > 220:
		var held := Cert.occupied(fnew, "equipment")
		for d: Dictionary in fnew.members.values():
			for id: String in d.items.values():
				held[id] = true
		var clear := []
		for uid: String in fnew.inventory:
			if not held.has(uid) and fnew.inventory[uid].q < 4 and fnew.inventory[uid].enhance == 0:
				clear.append(uid)
		if not clear.is_empty():
			trade({"action": "salvage", "uids": clear})
	improve()
	reroll()
	for uid: String in s.party + s.party_b:
		for slot: String in R.SLOTS:
			var id: String = s.five_class.members[uid].items[slot]
			if id == "" or s.gold < 12000:
				continue
			var item: Dictionary = s.five_class.inventory[id]
			if item.q < 2 or item.enhance >= mini(10 if uid in s.party else int(SIDE_ENH[style]), day):
				continue
			trade({"action": "enhance", "target_uid": id})


func improve() -> void:
	var s := m.state
	for pass_no in 5:
		for uid: String in s.party + s.party_b:
			if uid in s.party_b and int(s.five_class.members[uid].quality) >= int(SIDE_QUALITY[style]):
				continue
			var d: Dictionary = s.five_class.members[uid]
			if int(d.quality) > pass_no or int(d.quality) >= 4:
				continue
			if not m.execute("five_aptitude", uid + "@promotion@" + str(d.aptitude_revision) + "@0").ok:
				continue
			if not d.aptitude_pending.is_empty():
				m.execute("five_aptitude", uid + "@accept@" + str(d.aptitude_revision) + "@0")
	for j in 110:
		var changed := false
		var order: Array = s.party.duplicate()
		var goal := floori(mean_lv(s.party) * float(WEIGHT[style]))
		for uid: String in s.party_b:
			if m.member_by_id(uid).level < goal:
				order.append(uid)
		order.sort_custom(
			func(a: String, b: String) -> bool: return m.member_by_id(a).level < m.member_by_id(b).level
		)
		for uid: String in order:
			var d: Dictionary = s.five_class.members[uid]
			var level := int(m.member_by_id(uid).level)
			if level >= 100:
				continue
			if level >= 20 + 20 * int(d.breaks):
				var tier := int(d.breaks)
				var stones: Dictionary = s.five_class.drops.stones
				if tier > 0 and stones["break_" + str(tier + 1)] < 1 and stones["break_" + str(tier)] >= 4:
					m.execute("five_drop", "convert:%d:up:1" % tier)
				var before := int(s.gold)
				if m.execute("five_break", uid).ok:
					lowest = mini(lowest, int(s.gold))
					purchases.breaks = int(purchases.get("breaks", 0)) + before - int(s.gold)
					changed = true
			elif int(R.book.xp[level - 1]) - int(d.xp) <= int(s.five_class.handbooks):
				if m.execute("five_study", uid + "@" + str(level + 1)).ok:
					changed = true
		if not changed:
			break
	for uid: String in s.party + s.party_b:
		var d: Dictionary = s.five_class.members[uid]
		if int(d.quality) < 1:
			continue
		var job := R.job(uid)
		if int(d.quality) >= 2 and d.branch_id == "":
			trade({"action": "career", "target_uid": uid, "choice_id": job + ".a"})
			d = s.five_class.members[uid]
		var p: Dictionary = m.member_by_id(uid).five
		var available := Talents.TalentTree.total(p) - Talents.TalentTree.spent(d.talent_ranks)
		if available <= 0:
			continue
		var edits := []
		for owner: String in [job, d.branch_id]:
			if owner == "":
				continue
			var nodes := ["force0", "life0", "guard0"]
			if owner != job:
				nodes.append_array(["swift", "sun", "force1", "life1", "guard1"])
			for key: String in nodes:
				if key == "sun" and d.quality < 3:
					continue
				var id := owner + "." + key
				var existing := int(d.talent_ranks.get(id, 0))
				var cost := mini(available, (1 if key in ["swift", "sun"] else 3) - existing)
				if cost <= 0:
					continue
				edits.append({"id": id, "rank": existing + cost})
				available -= cost
		if not d.branch_id.is_empty() and available > 0:
			for key: String in ["force1", "life1", "guard1"]:
				var id := job + "." + key
				var rank := int(d.talent_ranks.get(id, 0))
				var buy := mini(available, 3 - rank)
				if buy <= 0:
					continue
				edits.append({"id": id, "rank": rank + buy})
				available -= buy
		if not edits.is_empty():
			trade({"action": "talents", "target_uid": uid, "edits": edits})


func trade(req: Dictionary) -> bool:
	req.expected_revision = m.state.five_class.get("progression", {}).get("revision", 0)
	var before := int(m.state.gold)
	var result := m.execute("five_progression", JSON.stringify(req))
	if result.ok:
		lowest = mini(lowest, int(m.state.gold))
		actions[req.action] = int(actions.get(req.action, 0)) + 1
		purchases[req.action] = int(purchases.get(req.action, 0)) + before - int(m.state.gold)
	return result.ok


func outfit() -> void:
	var f: Dictionary = m.state.five_class
	if f.inventory.is_empty():
		return
	var used_items := Cert.occupied(f, "equipment")
	for d: Dictionary in f.members.values():
		for id: String in d.items.values():
			used_items[id] = true
	for uid: String in m.state.party + m.state.party_b:
		for slot: String in R.SLOTS:
			var cur: String = f.members[uid].items[slot]
			var best := int(f.inventory.get(cur, {}).get("q", -1))
			var pick := ""
			for id: String in f.inventory:
				var item: Dictionary = f.inventory[id]
				if item.slot != slot or int(item.q) <= best or used_items.has(id):
					continue
				if slot == "weapon" and item.job != R.job(uid):
					continue
				best = int(item.q)
				pick = id
			if not pick.is_empty() and m.execute("five_wear", uid + "@" + slot + "@" + pick).ok:
				used_items[pick] = true
