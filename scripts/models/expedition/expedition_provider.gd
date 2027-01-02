extends "res://scripts/contracts/expedition_module.gd"
## 远征模块的实现：把 Expedition（战斗模型）接到界面的准备流程上。
##
## 它是「养成的队伍」和「战斗核心」之间唯一的粘合层：
## - 地图：全部已登记关卡组成一条可继续扩展的路线；点选地标准备出征
## - 出发：拿当前编队和存档里的成员数值调 Expedition.begin()
## - 推进：由 main 每帧调用 tick()，按固定步长推进模拟
## - 结算：手动胜利发放首通或重刷奖励，挂机展示不再发奖。
##
## 这一层不写任何战斗规则，也不改数值公式。

const IdleCommand = preload("res://scripts/models/actions/certificate_command.gd")
const Certificates = preload("res://scripts/models/expedition/certificates.gd")
const RegionProgression = preload("res://scripts/models/expedition/region_progression.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")
const Data = preload("res://scripts/models/game_data.gd")
const StatMapper = preload("res://scripts/models/roster/stat_mapper.gd")
const Names = preload("res://scripts/models/roster/character_names.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const Supplies = preload("res://scripts/models/expedition/expedition_supplies.gd")
const Feast = preload("res://scripts/models/expedition/expedition_feast.gd")

## 结算面板停留多久再自动继续。这是挂机循环的节拍，不要按"够不够读战报"来调 ——
## 想读战报的玩家会点面板上的按钮，不想读的玩家被卡住才是真问题。
const REPEAT_DELAY := 5.0
## 战斗快照推送频率（每帧推太浪费，20Hz 足够看清楚）。
const PUSH_INTERVAL := 1.0 / 20.0

var model: RefCounted
## 这是第几队（0 = 一队，1 = 二队）。两队各有一个 provider 实例：
## 运行态（run / 关卡 / 倒计时 / 随机种子）天然彼此独立，不需要再搞一个多槽大对象。
var team := 0
## 同场的其他队伍，只用来回答"这一关是不是别人在打"。由 main 在构造完之后挂上。
var peers: Array = []
var run := Expedition.new()
var board_submit_us := 0
var adapt_us := 0
var _board_observer: Callable
var _display_names := {}


func set_board_observer(observer: Callable) -> void:
	_board_observer = observer

var startup_us := 0
var stage_index := -1
## 结算倒计时结束后的去向：
## - 首通且下一关已解锁：进入下一关布阵，等待确认开战；
## - 旧关打赢后，有对应派遣记录则观看挂机，手动再战才结算下一场。
## 面板上的「返回地图 / 整备旅团 / 重玩 / 下一关」依然有效，点任何一个都会立刻取消倒计时。
var auto_repeat := true
var paused := false
var playback_speed := 1.0
## 这一次结算该"进下一关"还是"重开这一关"，在 _settle 里定死，倒计时结束时照它执行。
var _settle_advance := false
## 最近一次的结算快照：倒计时要把剩余秒数补进去推给界面，不能只发一次就冻在 5。
var _last_snap: Dictionary = {}
var _countdown_shown := -1
var _push_clock := 0.0
var _published_windups: Array[String] = []
var _published_attack_serial := 0
var _repeat_clock := 0.0
var _combat_roster: Array = []
var _result_text := ""
var _seed := 1
var _encounter_id := 0
var _settled_encounter := -1
var publishing_settlement := false
var _logger: GameLogger
const DeploymentCore = preload("res://scripts/models/expedition/core_switch.gd")
var _deploying := false
var _preview_wave := 0
var _deploy_cells: Dictionary = {}
var _run_codex_seen: Array[String] = []
var _run_codex_defeated: Array[String] = []


func _init(game_model: RefCounted, team_index := 0, logger: GameLogger = null) -> void:
	model = game_model
	team = team_index
	_logger = logger
	_idle_clock = -0.15 * team


## 阶段取自当前模拟、布阵与倒计时，避免在各条退出路径额外同步一个状态字段。
enum TeamPhase { IDLE, DEPLOYMENT, BATTLE, COUNTDOWN }

func team_phase() -> TeamPhase:
	if _deploying:
		return TeamPhase.DEPLOYMENT
	if run.active():
		return TeamPhase.BATTLE
	if _repeat_clock > 0.0:
		return TeamPhase.COUNTDOWN
	return TeamPhase.IDLE


## ok 表示本队占着此关，reason 可直接告诉另一队为什么不能进入。
func occupies_stage(index: int) -> Dictionary:
	if index >= 0 and index == stage_index and not _background:
		match team_phase():
			TeamPhase.DEPLOYMENT:
				return {"ok": true, "reason": GameText.battle_ui("expedition_provider.peer_deploying") % _team_label()}
			TeamPhase.BATTLE:
				return {"ok": true, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason_2") % _team_label()}
			TeamPhase.COUNTDOWN:
				return {"ok": true, "reason": GameText.battle_ui("expedition_provider.peer_countdown") % _team_label()}
	return {"ok": false, "reason": ""}


func _peer_occupation(index: int) -> Dictionary:
	for peer in peers:
		if peer != null and peer != self:
			var claim: Dictionary = peer.occupies_stage(index)
			if claim.ok:
				return {"team": peer.team, "reason": claim.reason}
	return {"team": -1, "reason": ""}


func occupied_by(index: int) -> int:
	return _peer_occupation(index).team


## 待命时可浏览已登记的关卡，包括尚未解锁和被另一队占用的关卡。
func can_select_stage(index: int) -> Dictionary:
	if index < 0 or index >= Expedition.total_stages():
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason")}
	var phase := team_phase()
	if phase == TeamPhase.IDLE:
		return {"ok": true, "reason": ""}
	if phase == TeamPhase.COUNTDOWN:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.countdown_busy")}
	var deploying := phase == TeamPhase.DEPLOYMENT
	var action := GameText.battle_ui("expedition_provider.request_stage") if deploying else GameText.battle_ui("expedition_provider.request_stage_2")
	var exit_action := GameText.battle_ui("expedition_provider.request_stage_3") if deploying else GameText.battle_ui("expedition_provider.request_stage_4")
	return {"ok": false, "reason": GameText.battle_ui("expedition_provider.request_stage.blocked_hint") % [
		_team_label(), _stage_name(), action, _team_label(), exit_action]}


## 空队可以进入布阵，从备战席补员。
func can_deploy(index: int) -> Dictionary:
	var selection := can_select_stage(index)
	if not selection.ok:
		return selection
	return _stage_gate(index)


func can_start(index: int, confirm_formation := false) -> Dictionary:
	var gate: Dictionary
	if confirm_formation:
		if team_phase() != TeamPhase.DEPLOYMENT or index != stage_index:
			return {"ok": false, "reason": GameText.battle_ui("expedition_provider.confirm_formation")}
		gate = _stage_gate(index)
	else:
		gate = can_deploy(index)
	if gate.ok and model.party_of(team).is_empty():
		return {"ok": false, "reason": GameText.battle_ui("expedition_page.request_start") % _team_label()}
	if gate.ok and confirm_formation:
		return _formation_gate(_deploy_cells)
	return _party_gate(_party_ids()) if gate.ok else gate


func is_available() -> bool:
	return true


## 是否包含五职业养成奖励字段（兼容仅有手札、个人经验或资质资源）。
static func has_five_reward_fields(payout: Dictionary) -> bool:
	return payout.has("xp") or payout.has("handbooks") or payout.has("aptitude_tickets") or payout.has("promotion_stones")


## 提取结算奖励中的个人经验、旅团手札与资质资源，缺省或非正值归零（手札不按人数相乘）。
static func reward_progression_fields(payout: Dictionary) -> Dictionary:
	return {
		"xp": maxi(0, int(payout.get("xp", 0))),
		"handbooks": maxi(0, int(payout.get("handbooks", 0))),
		"aptitude_tickets": maxi(0, int(payout.get("aptitude_tickets", 0))),
		"promotion_stones": maxi(0, int(payout.get("promotion_stones", 0))),
	}


func _payout(first: bool) -> Dictionary:
	if model.state.has("five_class"): return model.challenge_preview(Expedition.region_of(stage_index),Expedition.stage_of(stage_index),first,-1,team)
	return Expedition.reward_for(stage_index,first)


func preparation() -> Dictionary:
	var team_text := _team_text()
	var current_stage_id := Expedition.stage_id_at(stage_index) if stage_index >= 0 else ""
	var supplies := Supplies.preparation_snapshot(model, team, current_stage_id)
	if stage_index < 0:
		return {"stage": GameText.battle_ui("expedition_module.preparation.stage"), "team": team_text, "valid": false,
			"reason": GameText.battle_ui("expedition_provider.preparation.reason"), "supplies": supplies}
	var cleared: bool = model.expedition_cleared(Expedition.stage_id_at(stage_index))
	var payout: Dictionary = _payout(not cleared)
	var region := Expedition.region_of(stage_index)
	var reward_text := GameText.battle_ui("expedition_provider.preparation.reward_text") % [int(payout.gold), int(payout.wood)]
	if int(payout.metals) > 0:
		reward_text += GameText.battle_ui("expedition_provider.preparation") % int(payout.metals)
	if cleared:
		# 已经通关过：首通那一档已经领走了，这里只说"再打能给多少"，免得和结算面板打架。
		reward_text = GameText.battle_ui("expedition_provider.preparation.reward_text_2") % [int(payout.gold), int(payout.wood)]
	if has_five_reward_fields(payout) and model.has_method("five_reward_text"):
		reward_text = model.five_reward_text(payout)
	var stage_text := GameText.battle_ui("expedition_provider.preparation.stage_text") % [
		Expedition.stage_name_at(stage_index), String(Data.REGIONS[region].name),
		Expedition.wave_count(stage_index), reward_text]
	var gate := can_deploy(stage_index)
	if gate.ok:
		gate = _party_gate(_party_ids())
	if not bool(gate.ok):
		# 关卡锁着时也要把"刚才发生了什么"带上：玩家中止了一场再点下一个钉子，
		# 只看到"先通关第 1 关"会以为按钮没反应。
		var blocked := String(gate.reason)
		if team_phase() == TeamPhase.IDLE and not _result_text.is_empty() and _result_text != blocked and not _result_text.contains(blocked) and not blocked.contains(_result_text):
			blocked = _result_text + "  " + blocked
		return {"stage": stage_text, "team": team_text, "valid": false, "reason": blocked, "supplies": supplies}
	if _result_text.is_empty():
		return {"stage": stage_text, "team": team_text, "valid": true,
			"reason": GameText.battle_ui("expedition_provider.preparation.reason_2"), "supplies": supplies}
	return {"stage": stage_text, "team": team_text, "valid": true,
		"reason": _result_text, "supplies": supplies}


## 一关能不能打。两套门，对应两种关卡：
## - 挑战关卡（1~4）：前一关必须首通 —— 这是"一条阶梯"的形状；
## - 区域决斗（5）：**不看前一关**，只看「本区域进度满 + 追随者够」。
##
## 决斗故意不挂"前一关"这条：如果挂上，追随者在数学上就不再是约束
## （打到这里必然已首通 4 关，追随者必然 ≥ 4），那道门就是摆设。
## 不挂之后两道门都真的会咬人：把第 1 关刷四遍能凑满进度，但只有一个追随者，
## 决斗还是锁着 —— "原地刷钱刷出 Boss"这条路被堵死。
func _stage_gate(index: int) -> Dictionary:
	if team == 1 and model.state.has("five_class") and model.has_method("second_squad_open") and not model.second_squad_open():
		return {"ok": false, "reason": GameText.five_class("drop.squad_locked")}
	if index < 0 or index >= Expedition.total_stages():
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason")}
	# 一关同时只归一队。同一帧两队结算会把首通判给先结算的那队，
	# 后结算的立刻变"重复档"，玩家会觉得第一次打凭什么打折。
	var occupation := _peer_occupation(index)
	if occupation.team >= 0:
		return {"ok": false, "reason": occupation.reason}
	var region := Expedition.region_of(index)
	if region > int(model.state.unlocked):
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason_3") % String(Data.REGIONS[region].name)}
	var unlock: String = Expedition.stage_record(index).unlock
	if unlock == "duel":
		var gate := RegionProgression.duel_gate(model.state, region)
		if gate == RegionProgression.DuelGate.NEED_PROGRESS:
			return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason_4") % [
				model.region_progress(region), Data.PROGRESS_FULL]}
		if gate == RegionProgression.DuelGate.NEED_FOLLOWERS:
			return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason_5") % [
				model.followers(), Data.DUEL_FOLLOWERS]}
		return {"ok": true, "reason": ""}
	if unlock == "previous":
		var previous := Expedition.stage_id_at(index - 1)
		if not model.expedition_cleared(previous):
			return {"ok": false, "reason": GameText.battle_ui("expedition_provider.stage_gate.reason_6") % Expedition.stage_name_at(index - 1)}
	return {"ok": true, "reason": ""}


## 地图展示本队与同伴的占用，操作准入仍只查询其他队伍。
func map_assignment() -> Dictionary:
	var phase := team_phase()
	if phase == TeamPhase.IDLE:
		return {}
	var state := "battle"
	if phase == TeamPhase.DEPLOYMENT:
		state = "deploy"
	elif phase == TeamPhase.COUNTDOWN:
		state = "countdown"
	return {"index": stage_index, "team": team, "state": state}


func shared_map_inputs() -> Array:
	return [map_assignment(), model.state.region, model.state.unlocked, model.state.progress, model.state.cleared]


func map_presentation() -> Dictionary:
	# The route follows the complete catalogue; adding regions/stages extends it.
	var focus_index := stage_index if stage_index >= 0 else _next_playable()
	var current_region := clampi(Expedition.region_of(focus_index) if focus_index >= 0 else int(model.state.region), 0, Data.REGIONS.size() - 1)
	var assignments := {}
	for provider in [self] + peers:
		if provider == null:
			continue
		var assignment: Dictionary = provider.map_assignment()
		if not assignment.is_empty():
			assignments[assignment.index] = assignment
	var entries: Array = []
	var selection := can_select_stage(0)
	for i in Expedition.total_stages():
		var cleared: bool = model.expedition_cleared(Expedition.stage_id_at(i))
		var entry := Expedition.map_location(i, cleared)
		if model.state.has("five_class"): entry.reward = model.challenge_preview(Expedition.region_of(i),Expedition.stage_of(i),not cleared,-1,team)
		var stage_gate := _stage_gate(i)
		var gate := stage_gate if selection.ok else selection
		var assignment: Dictionary = assignments.get(i, {})
		var owner := int(assignment.get("team", -1))
		entry.route_focus = i == focus_index
		entry.available = gate.ok
		entry.unlocked = stage_gate.ok or not assignment.is_empty()
		entry.assignment = assignment
		entry.busy_team = owner if owner != team else -1
		entry.busy_label = Glossary.team_name(owner) if entry.busy_team >= 0 else ""
		entry.cleared = cleared
		entry.reason = entry.description if gate.ok else gate.reason
		if cleared and gate.ok:
			entry.reason += GameText.battle_ui("expedition_provider.map_presentation")
		entries.append(entry)
	return {"texture": null, "locations": entries,
		"selected_id": Expedition.stage_id_at(stage_index) if stage_index >= 0 else "",
		"region": current_region, "region_name": String(Data.REGIONS[current_region].name)}


func request_stage_selection() -> void:
	# 地图上的钉子才是手选入口；这个按钮负责"别让我挑，直接给下一关"。
	# 以前这里什么都不做，玩家点下去毫无反应，看起来就是个空按钮。
	var next := _next_playable()
	if next < 0:
		_emit_preparation()
		return
	request_stage(Expedition.stage_id_at(next))


## 下一关 = 按顺序第一个"已解锁且还没通关"的关卡；全通了就停在最后一关。
func _next_playable() -> int:
	var fallback := -1
	# Continue the selected chapter (or the save's chapter on first opening).
	var region := Expedition.region_of(stage_index) if stage_index>=0 else clampi(int(model.state.region), 0, Data.REGIONS.size() - 1)
	var first := Expedition.stage_index(region, 1)
	var duel_cleared: bool=model.expedition_cleared(Expedition.stage_id_at(Expedition.stage_index(region,Data.DUEL_STAGE)))
	var end:=Expedition.total_stages() if duel_cleared else first+Data.STAGES_PER_REGION
	for index in range(first, end):
		if not bool(_stage_gate(index).get("ok", false)):
			continue
		fallback = index
		if not model.expedition_cleared(Expedition.stage_id_at(index)):
			return index
	return fallback


func request_stage(id: String) -> void:
	# 只认自己关卡表里的 id。页面测试/外部会注入假地图，认不出来的 id 直接忽略，
	# 免得用真数据把别人的地图顶掉。
	var index := Expedition.index_of_id(id)
	if index < 0:
		return
	# **正在打（或正在结算倒计时）的队不许换个关卡重开。**
	# 以前这里会静默中止当前这场再切过去，于是"手滑点错一个钉子"= 这一队被拽到别的关，
	# 前面打的进度白扔。退出战斗只留两条正当出口：点这一队标签里的撤退，或关掉整个关卡界面。
	if not can_select_stage(index).ok:
		_emit_map()
		_emit_preparation()
		return
	if stage_index != index:
		Supplies.bind_stage(model.state, team, Expedition.stage_id_at(index))
	stage_index = index
	_result_text = ""
	_emit_map()
	_emit_preparation()


func request_team_selection() -> void:
	_emit_preparation()


func _current_map_id(index := stage_index) -> String:
	if index < 0:
		return ""
	var key := String(Expedition.map_of(index).get("id", ""))
	return key if team == 0 else "team/%d/%s" % [team, key]


func _incomplete() -> Dictionary:
	return {"ok": false, "reason": GameText.battle_ui("expedition_provider.incomplete")}


func _party_gate(party: Array, background := false) -> Dictionary:
	var cap: int = model.party_cap()
	if party.size() > cap:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.over_capacity") % [_team_label(), party.size(), cap]}
	var other: Array = model.party_of(1 - team)
	var seen := {}
	for id: String in party:
		if not background and other.has(id):
			return {"ok": false, "reason": GameText.interface("party_roster_rules.check_join_capacity.reason") % Glossary.team_name(1 - team)}
		if seen.has(id) or model.member_by_id(id).is_empty():
			return _incomplete()
		seen[id] = true
	return {"ok": true, "reason": ""}


func _formation_gate(cells: Dictionary, background := false, index := stage_index) -> Dictionary:
	var party := cells.keys() if background else _party_ids()
	var gate := _party_gate(party, background)
	if not gate.ok:
		return gate
	if party.is_empty() or party.size() != cells.size():
		return _incomplete()
	var map_data := Expedition.map_of(index)
	var occupied := {}
	for id: String in party:
		if not cells.get(id) is Vector2i or occupied.has(cells[id]):
			return _incomplete()
		var cid := Expedition.hero_class_id(id, model.state.roster, model.state.get("slots", {}))
		var check := Expedition.is_cell_deployable(map_data, cells[id], cid)
		if not check.ok:
			return check
		occupied[cells[id]] = true
	return {"ok": true, "reason": ""}


# Companion formation contains manual preferences only. F cells force hold independently.
func _fixed_key() -> String:
	return "hold/" + _current_map_id()


func _fixed_for_stage(index := stage_index) -> Dictionary:
	var fixed := {}
	if DeploymentCore.enabled() and model != null and index >= 0:
		for id in PartyRosterRules.formation_for_map(model.state, "hold/" + _current_map_id(index)):
			if Expedition.is_ranged_class(Expedition.hero_class_id(id, model.state.roster, model.state.get("slots", {}))):
				fixed[id] = true
	return fixed


func toggle_deployment_fixed(hero_id: String) -> Dictionary:
	if not DeploymentCore.enabled() or not _deploying or not _deploy_cells.has(hero_id) or not _party_ids().has(hero_id):
		return _incomplete()
	var cid := Expedition.hero_class_id(hero_id, model.state.roster, model.state.get("slots", {}))
	if not Expedition.is_ranged_class(cid) or Expedition.terrain_at(Expedition.map_of(stage_index), _deploy_cells[hero_id]) == "F":
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.fixed_only")}
	var held := PartyRosterRules.formation_for_map(model.state, _fixed_key())
	if not held.erase(hero_id):
		held[hero_id] = _deploy_cells[hero_id]
	PartyRosterRules.set_formation_for_map(model, _fixed_key(), held)
	_emit_deploy_snapshot()
	return {"ok": true, "reason": ""}


func _saved_placements_for_stage() -> Dictionary:
	if stage_index < 0 or model == null:
		return {}
	var map_data := Expedition.map_of(stage_index)
	var map_id := _current_map_id()
	var saved := PartyRosterRules.formation_for_map(model.state, map_id)
	if team > 0 and saved.is_empty():
		saved = PartyRosterRules.formation_for_map(model.state, String(map_data.get("id", "")))
	var slots: Dictionary = model.state.get("slots", {})
	return Expedition.resolve_placements(map_data, _party_ids(), model.state.roster, slots, saved)


func _dual_active() -> bool:
	if team > 0:
		return true
	for peer in peers:
		if peer == null or peer == self:
			continue
		if peer.team_phase() != TeamPhase.IDLE:
			return true
	return false


func _deployed_party_ids(placements: Dictionary = {}) -> Array:
	var party := _party_ids()
	var source := placements if not placements.is_empty() else _deploy_cells
	if source.is_empty():
		return []
	var deployed: Array = []
	for hid in party:
		if source.has(hid):
			deployed.append(hid)
	return deployed


func _bench_members() -> Array:
	# 战前点将木案严格只列「当前队伍」成员（绝不显示乙队或未编队角色）。
	var party := _party_ids()
	var map_data := Expedition.map_of(stage_index)
	var cells := Expedition.deployable_cells(map_data)
	var slots: Dictionary = model.state.get("slots", {})
	var bench: Array = []
	var held := _fixed_for_stage()
	for hid_val in party:
		var hid := String(hid_val)
		if hid.is_empty():
			continue
		var member: Dictionary = model.member_by_id(hid) if model != null else {}
		if member.is_empty():
			continue
		var arch := Expedition.hero_archetype(hid, model.state.roster, slots)
		var visual := Expedition.hero_visual_id(hid, arch, slots, member)
		var cid := Expedition.hero_class_id(hid, model.state.roster, slots)
		var def := StatMapper.expedition_definition(arch, member, Expedition.hero_visual_id(hid, arch, slots))
		var hero_meta: Dictionary = model.hero_of(hid)
		var ranged := Expedition.is_ranged_class(cid)
		var is_deployed := _deploy_cells.has(hid)
		var targets: Array[Vector2i] = []
		var can_quick_deploy := false
		for cell: Vector2i in cells.all:
			if not ranged and cells.fixed.has(cell):
				continue
			targets.append(cell)
			if not is_deployed and not _deploy_cells.values().has(cell):
				can_quick_deploy = true
		bench.append({
			"id": hid,
			"name": String(hero_meta.get("name", Data.slot_name(slots, hid))),
			"job": String(hero_meta.get("job", cid)),
			"class_id": cid,
			"visual": visual,
			"level": int(member.get("level", 1)),
			"cost": Data.member_cost(member),
			"range": float(member.get("five", {}).get("range", def.get("range", 1.2))),
			"fixed": is_deployed and (held.has(hid) or cells.fixed.has(_deploy_cells[hid])),
			"toggle_fixed": DeploymentCore.enabled() and ranged and is_deployed and not cells.fixed.has(_deploy_cells[hid]),
			"can_fixed": ranged,
			"deployed": is_deployed,
			"deploy_targets": targets,
			"can_quick_deploy": can_quick_deploy,
		})
	return bench


func _prune_deploy_cells() -> bool:
	var party := _party_ids()
	var removed := false
	for hid in _deploy_cells.keys():
		if not party.has(String(hid)):
			_deploy_cells.erase(hid)
			removed = true
	return removed


func preview_wave(offset: int) -> void:
	if not _deploying or stage_index < 0: return
	_preview_wave = wrapi(_preview_wave + offset, 0, Expedition.wave_count(stage_index))
	_emit_deploy_snapshot()


func _emit_deploy_snapshot() -> void:
	if not _deploying or stage_index < 0:
		return
	_prune_deploy_cells()
	var slots: Dictionary = model.state.get("slots", {})
	var party := _party_ids()
	var deployed_party := _deployed_party_ids()
	var check := _formation_gate(_deploy_cells)
	var snap := Expedition.preview_deployment_snapshot(stage_index, deployed_party, model.state.roster, _deploy_cells, slots, {
		"wave": _preview_wave,
		"team": team,
		"team_label": _team_label(),
		"dual_active": _dual_active(),
		"roster_line": roster_line(),
		"paused": false,
		"playback_speed": playback_speed,
		"party_count": deployed_party.size(),
		"party_cap": model.party_cap(),
		"party_cost": model.party_cost_of(team),
		"party_budget": model.party_budget(),
		"bench_members": _bench_members(),
		"deployment_error": check.reason,
	}, _team_combat_modifiers(party))
	battle_changed.emit(snap)


func _publish_deployment_party_change() -> void:
	_emit_deploy_snapshot()
	for peer in peers:
		if peer != null and peer != self:
			peer._emit_deploy_snapshot()


func sync_deployment_party() -> void:
	if not _deploying or stage_index < 0:
		return
	_prune_deploy_cells()
	_combat_roster = roster_line()
	_publish_deployment_party_change()


## 进入战前排兵布阵阶段：允许空队进关并开放纯备战席直拖增减与换位（开战时再锁队）。
func request_deploy() -> void:
	_prepare_deployment({})

func _prepare_deployment(inherited: Dictionary) -> void:
	var gate := can_deploy(stage_index)
	if not bool(gate.ok):
		_emit_preparation()
		return
	_preview_wave = 0
	_deploying = true
	_result_text = ""
	paused = false
	_clear_countdown()
	_combat_roster = roster_line()
	_deploy_cells = inherited if not inherited.is_empty() else _saved_placements_for_stage()
	_emit_deploy_snapshot()
	_emit_map()
	_emit_preparation()


## 从底部当前队点将木案拖入棋盘红区：仅允许当前队成员上阵或换位，不改动双队编队归属。
func deploy_bench_hero(hero_id: String, cell: Vector2i) -> Dictionary:
	if not _deploying or stage_index < 0:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.deploy_bench_hero.reason")}
	_prune_deploy_cells()
	var party := _party_ids()
	if not party.has(hero_id):
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.move_deployment.reason")}
	if _deploy_cells.has(hero_id):
		return move_deployment(hero_id, cell)
	var map_data := Expedition.map_of(stage_index)
	var slots: Dictionary = model.state.get("slots", {})
	var cid := Expedition.hero_class_id(hero_id, model.state.roster, slots)
	var cell_check := Expedition.is_cell_deployable(map_data, cell, cid)
	if not bool(cell_check.ok):
		return cell_check
	var occupant := ""
	for other_id in _deploy_cells:
		if _deploy_cells[other_id] == cell and party.has(String(other_id)):
			occupant = String(other_id)
			break
	if not occupant.is_empty():
		_deploy_cells.erase(occupant)
	_deploy_cells[hero_id] = cell
	PartyRosterRules.set_formation_for_map(model, _current_map_id(), _deploy_cells)
	_emit_deploy_snapshot()
	return {"ok": true, "reason": ""}


## 场上角色拖出红区或右键暂撤回下方当前队木案（保留当前队编队归属，不踢出队伍）。
func recall_deployed_hero(hero_id: String) -> Dictionary:
	if not _deploying or stage_index < 0:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.deploy_bench_hero.reason")}
	_prune_deploy_cells()
	var party := _party_ids()
	if not party.has(hero_id) or not _deploy_cells.has(hero_id):
		return {"ok": false, "reason": ""}
	_deploy_cells.erase(hero_id)
	PartyRosterRules.set_formation_for_map(model, _current_map_id(), _deploy_cells)
	_emit_deploy_snapshot()
	return {"ok": true, "reason": ""}


## 点击/双击当前队木案中暂撤的成员：自动寻找该职业最优空闲合法格重新上阵。
func quick_deploy_bench_hero(hero_id: String) -> Dictionary:
	if not _deploying or stage_index < 0:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.deploy_bench_hero.reason")}
	_prune_deploy_cells()
	var party := _party_ids()
	if not party.has(hero_id):
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.move_deployment.reason")}
	if _deploy_cells.has(hero_id):
		return {"ok": true, "reason": ""}
	var map_data := Expedition.map_of(stage_index)
	var slots: Dictionary = model.state.get("slots", {})
	var cid := Expedition.hero_class_id(hero_id, model.state.roster, slots)
	var taken := {}
	for hid in _deploy_cells:
		taken[_deploy_cells[hid]] = true
	var defaults := Expedition.smart_default_placements(map_data, party, model.state.roster, slots)
	var chosen: Vector2i = defaults.get(hero_id, Vector2i(-1, -1))
	if chosen.x < 0 or taken.has(chosen) or not bool(Expedition.is_cell_deployable(map_data, chosen, cid).ok):
		chosen = Vector2i(-1, -1)
		var info := Expedition.deployable_cells(map_data)
		for cand in info.all:
			if not taken.has(cand) and bool(Expedition.is_cell_deployable(map_data, cand, cid).ok):
				chosen = cand
				break
	if chosen.x < 0:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.quick_deploy_bench_hero.reason")}
	return deploy_bench_hero(hero_id, chosen)


## 战前拖拽落格（含自动互换与地形/高台合法性权威校验），落位后按地形写入存档记忆。
func move_deployment(hero_id: String, cell: Vector2i) -> Dictionary:
	if not _deploying or stage_index < 0:
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.deploy_bench_hero.reason")}
	_prune_deploy_cells()
	var party := _party_ids()
	if not party.has(hero_id):
		return {"ok": false, "reason": GameText.battle_ui("expedition_provider.move_deployment.reason")}
	var map_data := Expedition.map_of(stage_index)
	var slots: Dictionary = model.state.get("slots", {})
	var cid := Expedition.hero_class_id(hero_id, model.state.roster, slots)
	var check := Expedition.is_cell_deployable(map_data, cell, cid)
	if not bool(check.ok):
		return check
	var prev_cell: Vector2i = _deploy_cells.get(hero_id, Vector2i(-1, -1))
	if prev_cell == cell:
		return {"ok": true, "reason": ""}
	var occupant := ""
	for other_id in _deploy_cells:
		if String(other_id) != hero_id and _deploy_cells[other_id] == cell and party.has(String(other_id)):
			occupant = String(other_id)
			break
	if not occupant.is_empty():
		var other_cid := Expedition.hero_class_id(occupant, model.state.roster, slots)
		var swap_check := Expedition.is_cell_deployable(map_data, prev_cell, other_cid)
		if not bool(swap_check.ok):
			return swap_check
		_deploy_cells[occupant] = prev_cell
	_deploy_cells[hero_id] = cell
	PartyRosterRules.set_formation_for_map(model, _current_map_id(), _deploy_cells)
	_emit_deploy_snapshot()
	return {"ok": true, "reason": ""}


## 重置当前地形阵型为智能默认站位（远程优先高台/后排，近战前排）。
func reset_deployment() -> void:
	if not _deploying or stage_index < 0:
		return
	var map_id := _current_map_id()
	PartyRosterRules.clear_formation_for_map(model, map_id)
	PartyRosterRules.clear_formation_for_map(model, _fixed_key())
	var map_data := Expedition.map_of(stage_index)
	var slots: Dictionary = model.state.get("slots", {})
	_deploy_cells = Expedition.smart_default_placements(map_data, _party_ids(), model.state.roster, slots)
	_emit_deploy_snapshot()


## 确认布阵开战：校验至少 1 名出战队员后沿用当前已校验格点进入实时战斗。
func confirm_deployment() -> Dictionary:
	_prune_deploy_cells()
	var gate := can_start(stage_index, true)
	if not bool(gate.ok):
		_emit_deploy_snapshot()
		return gate
	var cells := _deploy_cells.duplicate()
	_deploying = false
	_deploy_cells.clear()
	_start_with_placements(cells)
	if not run.active():
		return {"ok": false, "reason": _result_text}
	return {"ok": true, "reason": ""}


## 取消布阵返回舆图：解锁编队、不扣任何进度或资源。
func cancel_deployment() -> void:
	if not _deploying:
		return
	_stop()
	battle_changed.emit({})
	_emit_map()
	_emit_preparation()


## 从战斗暂歇态或结算绘卷一键回到本关战前布阵态。
func redeploy_current() -> void:
	if stage_index < 0:
		return
	_stop()
	request_deploy()


func certificate_view() -> Dictionary:
	if not model.state.has("five_class"):
		return {}
	return {"team": team, "model": model, "showing": _background and team_phase() != TeamPhase.IDLE,
		"available": team_phase() == TeamPhase.IDLE and not Certificates.active(model.state.five_class, team).is_empty()}


func show_background() -> bool:
	if not certificate_view().get("available", false):
		return false
	var cert := Certificates.active(model.state.five_class, team)
	var index := int(cert.index)
	if team == 1 and not model.second_squad_open():
		return false
	var cells := _idle_cells(cert)
	var previous := stage_index
	stage_index = index
	if not _formation_gate(cells, true).ok:
		stage_index = previous
		return false
	if _idle_run != null and _idle_cert == cert and _idle_run.active() and _idle_party == model.state.party:
		run.close()
		run = _idle_run
		_idle_run = null
		_start_with_placements(cells, true, true)
	else:
		close_idle()
		_start_with_placements(cells, true)
	_idle_cert = cert
	_idle_party = model.state.party.duplicate()
	return run.active()


func request_start() -> void:
	var gate := can_start(stage_index)
	if not gate.ok:
		_emit_preparation()
		return
	var placements := _saved_placements_for_stage()
	_start_with_placements(placements)


func _team_combat_modifiers(party: Array) -> Dictionary:
	var unit_mods := {}
	if model.has_method("combat_mods_for"):
		for hero_id in party:
			var raw: Variant = model.combat_mods_for(String(hero_id), team)
			var clean: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
			clean.erase("five_oil")
			unit_mods[String(hero_id)] = clean
	return unit_mods

var _background := false
var _opening: Dictionary = {}


# A detached battle never publishes frames, reserves a stage or reaches settlement.
signal idle_visuals(team_index: int, frame: Dictionary)
var _idle_visual_key := ""
var _idle_run: Expedition
var _idle_cert := {}
var _idle_clock := 0.0
var _idle_party: Array = []
var _idle_seed := 1
var _run_seed := 1


func close_idle() -> void:
	if _idle_run != null: _idle_run.close()
	_idle_run = null
	_idle_cert = {}
	_idle_clock = 0.0


func _idle_cells(cert: Dictionary) -> Dictionary:
	var map_data := Expedition.map_of(int(cert.index))
	var saved := PartyRosterRules.formation_for_map(model.state, str(map_data.id))
	return Expedition.resolve_placements(map_data, model.state.party, model.state.roster, model.state.slots, saved)


func _tick_idle(delta: float) -> void:
	preload("res://scripts/models/expedition/idle_playback.gd").tick(self, delta)


func _start_with_placements(placements: Dictionary, background := false, attached := false) -> void:
	if not _formation_gate(placements, background).ok:
		_emit_preparation()
		return
	var party := placements.keys() if background else _party_ids()
	var startup := Time.get_ticks_usec()
	var errors: Array[String] = []
	if not attached:
		var slots: Dictionary = model.state.get("slots", {})
		errors = run.begin(stage_index, party, model.state.roster, _seed, placements, slots, _team_combat_modifiers(party), {}, _fixed_for_stage(), "", background)
	startup_us = Time.get_ticks_usec() - startup
	_run_seed = _idle_seed if attached else _seed
	if not attached: _seed += 1
	if not errors.is_empty():
		if _logger != null:
			_logger.warn(&"expedition", "Battle setup rejected", {
				"team": team + 1, "stage_id": Expedition.stage_id_at(stage_index), "seed": _run_seed,
				"validation_errors": errors.size(),
			})
		model.set_expedition_party_locked(team, false)
		_result_text = String(errors[0])
		_emit_preparation()
		return
	# Replaying the same seed is a new encounter with its own payout.
	_encounter_id += 1
	if _logger != null:
		_logger.info(&"expedition", "Battle started", {
			"team": team + 1, "stage_id": Expedition.stage_id_at(stage_index), "seed": _run_seed,
			"party_size": party.size(), "auto_repeat": auto_repeat,
		})
	_result_text = ""
	paused = false
	# Offset the regular cadence, never stagger logic or the visible attack edges.
	_push_clock = PUSH_INTERVAL * 0.5 if team == 1 and DeploymentCore.enabled() else 0.0
	_display_names = {}
	_published_windups.clear()
	_published_attack_serial = run.attack_serial()
	_clear_countdown()
	_run_codex_seen.clear()
	_run_codex_defeated.clear()
	_sync_codex_events()
	_combat_roster = roster_line(party)
	model.set_expedition_party_locked(team, not background)
	_background = background
	_opening = {}
	if model.state.has("five_class") and not background:
		_opening = Certificates.freeze(model.state.five_class, stage_index, placements)
	var opening := _decorate_snapshot(run.snapshot())
	battle_changed.emit(opening)
	# 开战之后必须重推一次地图：这一关（以及"这一队的其他关"）从此不可点。
	# 漏了这一步，界面上的钉子还亮着，玩家一点就会走进 request_stage —— 那正是
	# "一队被手滑点走"的由来。（2026-11-25 用户报的就是这个。）
	_emit_map()
	_emit_preparation()

func checkpoint() -> Dictionary:
	var cursor := run.playback_cursor()
	if cursor.is_empty() and _repeat_clock <= 0.0:
		return {}
	return {"team": team, "stage": stage_index, "id": Expedition.stage_id_at(stage_index),
		"seed": _run_seed, "speed": playback_speed, "paused": paused, "auto": auto_repeat,
		"background": _background, "opening": _opening.duplicate(true),
		"delay": _repeat_clock, "next": _settle_advance, "cursor": cursor}


func resume_checkpoint(record: Dictionary) -> bool:
	var index := int(record.stage)
	var display: bool = record.get("background", true)
	if not display and not can_start(index).ok:
		return false
	var current := Certificates.active(model.state.five_class, team)
	if display and current.get("index", -1) != index:
		return false
	close_idle()
	_background = display
	if display: _idle_cert = current
	_opening = record.get("opening", {}).duplicate(true)
	if not _background and not Certificates.valid_opening(_opening, index):
		return false
	stage_index = index
	_seed = int(record.seed)
	_run_seed = _seed
	auto_repeat = record.auto
	playback_speed = float(record.speed)
	if float(record.delay) > 0.0:
		if not model.expedition_cleared(Expedition.stage_id_at(index)):
			return false
		_seed += 1
		_repeat_clock = float(record.delay)
		_settle_advance = record.next
		model.set_expedition_party_locked(team, not _background)
		_emit_map()
		_emit_preparation()
		return true
	var saved := _opening
	var placements := _idle_cells(current) if display else _saved_placements_for_stage()
	if not _background and Certificates.cells_of(placements) != Certificates.cells_of(saved.cells):
		return false
	_start_with_placements(placements, _background)
	_opening = saved
	var resumed := run.active() and run.restore_cursor(record.cursor, display)
	if not resumed and display and run.finished() and run.runtime_error.is_empty():
		# A faster idle team already finished. Restart its display without settlement.
		_seed = int(record.seed)
		_start_with_placements(placements, true)
		resumed = run.active()
	if not resumed:
		_stop()
		battle_changed.emit({})
		return false
	paused = record.paused
	_sync_codex_events()
	battle_changed.emit(_decorate_snapshot(run.snapshot()))
	return true


func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	if run.active():
		battle_changed.emit(_decorate_snapshot(run.snapshot()))

func toggle_pause() -> void:
	set_paused(not paused)

func set_playback_speed(speed: float) -> void:
	var clamped := 2.0 if speed >= 1.5 else 1.0
	if _background or is_equal_approx(playback_speed, clamped):
		return
	playback_speed = clamped
	if _deploying:
		_emit_deploy_snapshot()
	elif run.active():
		battle_changed.emit(_decorate_snapshot(run.snapshot()))

func _decorate_snapshot(snap: Dictionary) -> Dictionary:
	if snap.is_empty():
		return snap
	snap["progress"] = _fraction(snap)
	snap["paused"] = paused
	snap["background"] = _background
	if stage_index == 1 and not _background: snap["show_speed_hint"] = true
	snap["playback_speed"] = 1.0 if _background else playback_speed
	snap["encounter_id"] = _encounter_id
	if _display_names.is_empty():
		var stats: Dictionary = snap.get("unit_stats", {})
		for unit_id in stats:
			var hero_id := String(stats[unit_id].get("hero_id", ""))
			if not hero_id.is_empty():
				_display_names[String(unit_id)] = String(model.hero_of(hero_id).get("name", hero_id))
	if not _display_names.is_empty():
		snap["ally_names"] = _display_names.duplicate()
	_decorate(snap)
	return snap

## 由 main 每帧调用。
func tick(delta: float) -> void:
	board_submit_us = 0
	adapt_us = 0
	_tick_idle(delta)
	if _background and _idle_cert != Certificates.active(model.state.five_class, team):
		_stop()
		battle_changed.emit({})
		_emit_map()
		_emit_preparation()
		return
	if not run.active():
		if _repeat_clock > 0.0:
			_repeat_clock -= delta
			if _repeat_clock <= 0.0:
				_finish_countdown()
			else:
				_publish_countdown()
		return
	if paused:
		return
	var scaled := delta if _background else delta * clampf(playback_speed, 1.0, 2.0)
	run.tick(scaled)
	if not run.runtime_error.is_empty():
		if _logger != null:
			_logger.warn(&"expedition", "Playback stopped", {"error": run.runtime_error})
		_stop()
		battle_changed.emit({})
		_emit_map()
		_emit_preparation()
		model.notify_message(GameText.battle_ui("expedition.core_failed"))
		return
	run.drain_revives()
	if run.finished():
		_settle(_decorate_snapshot(run.snapshot()))
		return
	_sync_codex_events()
	_push_clock += delta
	var due := _push_clock + 0.000001 >= PUSH_INTERVAL
	if not due and _board_observer.is_valid() and not _board_observer.call():
		return
	var windups := run.windup_ids()
	var attack_serial := run.attack_serial()
	# Publish attack edges between ordinary snapshots without shifting the steady cadence.
	if not due and windups == _published_windups and attack_serial == _published_attack_serial:
		return
	if due:
		_push_clock = maxf(0.0, _push_clock - floori((_push_clock + 0.000001) / PUSH_INTERVAL) * PUSH_INTERVAL)
	_published_windups = windups
	_published_attack_serial = attack_serial
	var adapt_start := Time.get_ticks_usec()
	var snap := _decorate_snapshot(run.snapshot())
	var start := Time.get_ticks_usec()
	adapt_us = start - adapt_start
	battle_changed.emit(snap)
	board_submit_us = Time.get_ticks_usec() - start



## 倒计时在走的时候，只在"显示的整数"变化时补推一次 ——
## 结算面板上那行「N 秒后自动…」要真的在递减，否则玩家看到的是一个冻住的 5。
func _publish_countdown() -> void:
	if _last_snap.is_empty():
		return
	var shown := int(ceilf(_repeat_clock))
	if shown == _countdown_shown:
		return
	_countdown_shown = shown
	var settlement: Dictionary = _last_snap.get("settlement", {})
	if settlement.is_empty():
		return
	settlement["countdown"] = shown
	battle_changed.emit(_last_snap)


## 首通进入下一关布阵，刷关和末关仍自动重开本关。
##
## "首通但下一关打不开" 也走重开：决斗没解锁时往下走会撞门，
## 与其把玩家踢回地图，不如让挂机继续在能打的那一关转。
func _finish_countdown() -> void:
	_repeat_clock = 0.0
	if not auto_repeat or stage_index < 0:
		return_to_map()
		return
	var next := stage_index + 1
	if _settle_advance and next < Expedition.total_stages() and bool(_stage_gate(next).get("ok", false)):
		settle_next()
		return
	if model.state.has("five_class"):
		var current := Certificates.active(model.state.five_class, team)
		if current.get("index", -1) != stage_index:
			return_to_map()
			return
		if not show_background():
			return_to_map()
	else:
		settle_retry()


## 中止正在进行的远征：丢掉这一场、不发奖励、立刻回地图，可以直接改选别的关。
## 挂机游戏里"打一半想换关"是常态，所以不留惩罚，也不做二次确认。
func leave_background() -> void:
	if not _background: return
	if run.active() and _idle_cert == Certificates.active(model.state.five_class, team):
		_idle_run = run
		_idle_seed = _run_seed
		run = Expedition.new()
	elif run.active():
		abort_run()
		return
	return_to_map()


func abort_run() -> bool:
	var running: bool = run.active()
	if _deploying:
		cancel_deployment()
		return true
	if not running and _repeat_clock <= 0.0:
		return false
	if running and _logger != null:
		_logger.info(&"expedition", "Battle aborted", {
			"team": team + 1, "stage_id": Expedition.stage_id_at(stage_index), "seed": _run_seed,
		})
	_stop()
	_result_text = GameText.battle_ui("expedition_provider.abort_run.result_text")
	battle_changed.emit({})
	_emit_map()
	_emit_preparation()
	return true


## 只重置运行态，不发信号（abort / 换关两条路共用）。
func _stop() -> void:
	run.close()
	_background = false
	_opening = {}
	run = Expedition.new()
	_deploying = false
	_deploy_cells.clear()
	paused = false
	_clear_countdown()
	_combat_roster.clear()
	model.set_expedition_party_locked(team, false)


## 收尾：停掉自动重复并回到地图（结算展示结束后走这里）。
func return_to_map() -> void:
	if run.active():
		return
	_stop()
	battle_changed.emit({})
	_emit_map()
	_emit_preparation()


## 清掉倒计时与上一次的结算快照。任何"离开结算面板"的路径都要经过这里，
## 否则残留的快照会在下一轮战斗里冒出来（表现为战报闪一下又消失）。
func _clear_countdown() -> void:
	_repeat_clock = 0.0
	_settle_advance = false
	_countdown_shown = -1
	_last_snap = {}


## ── 结算面板上的出口 ────────────────────────────────────────────────────────
## 面板会自己倒计时（见 _finish_countdown），但这几个按钮永远优先：
## 点下去第一件事就是取消倒计时，免得"点完还自动开一场"。
func settle_map() -> void:
	return_to_map()

func refresh_idle_report() -> void:
	if IdleCommand.refresh_report(model, team, _last_snap.get("settlement", {})):
		battle_changed.emit(_last_snap)

func settle_join() -> void:
	var report: Dictionary = _last_snap.get("settlement", {})
	var uid := str(report.get("arrival_uid", ""))
	if uid.is_empty() or run.active() or _deploying or uid in _party_ids():
		return
	if _party_ids().size() >= model.party_cap() or not model.execute("party", uid).ok:
		return
	report.erase("arrival_uid")
	settle_next()

func settle_idle() -> void:
	if IdleCommand.switch_from_report(model, team, _last_snap.get("settlement", {})):
		_repeat_clock = 0.0
		_settle_advance = false
		model.set_expedition_party_locked(team, false)
	battle_changed.emit(_last_snap)


## 重玩当前关。已经通关的关卡照样能打（就是"刷关"），奖励按重复挑战的折扣结算。
func settle_retry() -> void:
	if run.active() or _deploying:
		return
	_clear_countdown()
	if stage_index < 0:
		return_to_map()
		return
	request_start()
	if not run.active():
		return_to_map()


## 手动和倒计时换关都先解除上一关的派遣与锁队，再按新地图恢复阵型。
func settle_next() -> void:
	if run.active() or _deploying:
		return
	var next := stage_index + 1
	if stage_index < 0 or not _stage_gate(next).ok:
		return_to_map()
		return
	var inherited := _carry_formation(next)
	_stop()
	Supplies.bind_stage(model.state, team, Expedition.stage_id_at(next))
	stage_index = next
	_prepare_deployment(inherited)


func _carry_formation(next: int) -> Dictionary:
	var cells := Certificates.opening_cells(_opening)
	if cells.is_empty(): return {}
	return Expedition.resolve_placements(Expedition.map_of(next), _party_ids(), model.state.roster, model.state.get("slots", {}), cells)


func reset_session() -> void:
	_idle_visual_key = ""
	close_idle()
	_stop()
	stage_index = -1
	paused = false
	playback_speed = 1.0
	_result_text = ""
	battle_changed.emit({})
	_emit_map()
	_emit_preparation()


func _settle(snap: Dictionary) -> void:
	# Claim the terminal frame before any model notification can re-enter settlement.
	if snap.has("encounter_id"):
		var encounter := int(snap.encounter_id)
		if encounter != _encounter_id or encounter <= _settled_encounter:
			return
		_settled_encounter = encounter
	model.begin_change_batch()
	_sync_codex_events()
	var won := String(snap.get("result", "")) == "victory"
	var seconds := float(snap.get("elapsed", 0.0))
	var region := Expedition.region_of(stage_index)
	var stage := Expedition.stage_of(stage_index)
	var stage_id := Expedition.stage_id_at(stage_index)
	# 首通判定放在发奖之前：拿到 payout 之后 grant 会把这一关写进「已通关」。
	var certified: bool = model.state.has("five_class")
	var first: bool = won and not _background and not model.expedition_cleared(stage_id)
	var certification := {}
	if certified and not _background and not _opening.is_empty():
		model.record_challenge(_opening, won, first, stage == Data.DUEL_STAGE)
	if certified and won and not _background and not _opening.is_empty():
		certification = IdleCommand.record_victory(model, team, _opening, seconds, first)
	var payout: Dictionary = _payout(first) if won and (first or not certified) else {"gold": 0, "wood": 0, "metals": 0}
	# 同归于尽也算赢（对面清空了），但要把代价带到结算文案里。
	var mutual := won and bool(snap.get("mutual", false))
	var unlocked_before := int(model.state.unlocked)
	var followers_before := int(model.followers())
	var unlock_notice := ""
	var feast_used := {}
	var next_index := stage_index + 1
	var has_next := false
	if won:
		var credited: Dictionary
		if certified and _background:
			# Idle time and drops have already been credited by the camp clock.
			credited = {}
		elif certified and not first:
			credited = model.claim_daily_challenge(team)
		elif certified:
			credited = model.five_victory(region,stage,team,mutual)
		else:
			credited = model.grant_expedition_reward(int(payout.gold), int(payout.wood), int(payout.metals),region,stage,mutual)
		payout.merge(credited, true)
		payout.erase("oil_drop")
		if first or not certified:
			feast_used = Feast.settle(model, team, stage_id)
		has_next = bool(_stage_gate(next_index).ok)
		if first and has_next and not _opening.is_empty():
			PartyRosterRules.set_formation_for_map(model, _current_map_id(next_index), _carry_formation(next_index))
		if int(model.state.unlocked) > unlocked_before and int(model.state.unlocked) < Data.REGIONS.size():
			unlock_notice = GameText.battle_ui("expedition_provider.settle.unlock_notice") % String(Data.REGIONS[int(model.state.unlocked)].name)
		elif int(model.followers()) > followers_before:
			unlock_notice = GameText.battle_ui("expedition_provider.settle.unlock_notice_2") % (int(model.followers()) - followers_before)
		elif first and has_next:
			unlock_notice = GameText.battle_ui("expedition_provider.settle.unlock_notice_3") % Expedition.stage_name_at(next_index)
		var loot := GameText.battle_ui("expedition_provider.settle.loot") % [int(payout.gold), int(payout.wood)]
		if int(payout.metals) > 0:
			loot += GameText.battle_ui("expedition_provider.settle") % int(payout.metals)
		if int(payout.get("metals_overflow", 0)) > 0:
			loot += GameText.battle_ui("expedition_provider.settle_2")
		if has_five_reward_fields(payout) and model.has_method("five_reward_text"):
			loot = model.five_reward_text(payout)
		var hint := GameText.battle_ui("expedition_provider.settle_3") if auto_repeat and not certified else GameText.battle_ui("expedition_provider.settle_4")
		if first and has_next:
			hint = GameText.battle_ui("expedition_provider.settle.deploy_next")
		if mutual:
			_result_text = GameText.battle_ui("expedition_provider.settle.result_text") % [
				loot, int(round(seconds)),
				"  " + hint]
		else:
			_result_text = GameText.battle_ui("expedition_provider.settle.result_text_2") % [
				_stage_name(), int(round(seconds)), loot,
				"  " + hint]
	else:
		# 输要输得明白：超时（人还在、血没打完）和全灭（被打光）该补的东西不一样。
		# 以前两种情况都写"先去居所提升等级"，玩家照着点进去也不知道点哪一栏。
		var why := String(snap.get("defeat_reason", ""))
		var advice := GameText.battle_ui("expedition_provider.settle.advice")
		if why == "timeout":
			advice = GameText.battle_ui("expedition_provider.settle.advice_2")
		elif why == "wipe":
			advice = GameText.battle_ui("expedition_provider.settle.advice_3")
		_result_text = GameText.battle_ui("expedition_provider.settle.result_text_3") % [_stage_name(), int(round(seconds)), advice]
	if _logger != null:
		_logger.info(&"expedition", "Battle settled", {
			"team": team + 1, "stage_id": stage_id, "seed": _run_seed,
			"outcome": String(snap.get("result", "")), "defeat_reason": String(snap.get("defeat_reason", "")),
			"wave": int(snap.get("wave", 0)) + 1, "elapsed_seconds": seconds,
			"first_clear": first, "mutual": mutual, "auto_repeat": auto_repeat,
			"gold": int(payout.gold) if won else 0, "wood": int(payout.wood) if won else 0,
			"metals": int(payout.metals) if won else 0,
			"metals_overflow": int(payout.get("metals_overflow", 0)) if won else 0,
			"curio_id": String(payout.get("curio_id", "")) if won else "",
		})
	# 结算面板的数据：界面只负责显示，奖励口径全在这一层算完。
	var raw_stats: Dictionary = snap.get("unit_stats", {})
	var keys := raw_stats.keys()
	keys.sort()
	var unit_stats: Array[Dictionary] = []
	for key in keys:
		var entry: Dictionary = raw_stats[key].duplicate()
		var hero_id := String(entry.get("hero_id", ""))
		entry["name"] = String(model.hero_of(hero_id).get("name", hero_id))
		unit_stats.append(entry)
	var codex_updates: Array = []
	for visual in _run_codex_defeated:
		codex_updates.append({"id": visual, "name": Names.title(visual), "kind": "defeated"})
	for visual in _run_codex_seen:
		if not _run_codex_defeated.has(visual):
			codex_updates.append({"id": visual, "name": Names.title(visual), "kind": "seen"})
	var repeat_delay := REPEAT_DELAY if (won or _background) and auto_repeat and (not first or _background) else 0.0
	snap["stage_name"] = _stage_name()
	var progression := reward_progression_fields(payout) if won else {"xp": 0, "handbooks": 0, "aptitude_tickets": 0, "promotion_stones": 0}
	snap["reward"] = payout.duplicate(true) if won else {}
	if won:
		snap["reward"]["first_clear"] = first
	snap["settlement"] = {"won": won, "background": _background, "certification": certification, "stage": _stage_name(), "stage_id": stage_id,
		"mutual": mutual, "defeat_reason": str(snap.get("defeat_reason", "")),
		"waves": int(snap.get("waves", 0)), "wave": int(snap.get("wave", 0)) + 1,
		"seconds": int(round(seconds)), "gold": int(payout.gold), "wood": int(payout.wood),
		"metals": int(payout.metals), "metals_overflow": int(payout.get("metals_overflow", 0)),
		"xp": int(progression.xp),
		"handbooks": int(progression.handbooks),
		"aptitude_tickets": int(progression.aptitude_tickets),
		"promotion_stones": int(progression.promotion_stones),
		"materials": payout.get("materials", {}), "items": payout.get("items", {}),
		"first_clear": first, "auto": repeat_delay > 0.0,
		"stage_bonus": payout.get("stage_bonus", {}), "kit": payout.get("kit", false),
		"arrival_uid": payout.recruits[0] if not payout.get("recruits", []).is_empty() and _party_ids().size() < model.party_cap() else "",
		"arrival": model.class_label(payout.recruits[0]) if not payout.get("recruits", []).is_empty() else "",
		"squad": payout.get("squad", false),
		"unlock_notice": unlock_notice, "unit_stats": unit_stats,
		"team": team, "team_label": _team_label(),
		# 「重玩」在已经通关的关卡上就是刷关，按钮文案要跟着变。
		"cleared_before": (not first) if won else model.expedition_cleared(stage_id),
		"duel": stage == Data.DUEL_STAGE, "rate": Data.REPEAT_RATE,
		"campaign_complete": won and first and not _background and next_index == Expedition.total_stages(),
		"has_next": won and has_next,
		"next_label": Expedition.stage_name_at(next_index) if has_next else "",
		"codex_new": codex_updates,
		"feast": feast_used,
		"curio_id": String(payout.get("curio_id", "")),
		"curio_name": String(payout.get("curio_name", "")),
		"curio_is_new": bool(payout.get("curio_is_new", false)),
		"drop_items": (payout.get("drop_items", {}) as Dictionary).duplicate(),
		"drop_count": int(payout.get("drop_count", 0)),
		"drop_text": String(payout.get("drop_text", "")),
		"bonus_mat": String(payout.get("bonus_mat", "")),
		"fortune_used": bool(payout.get("fortune_used", false)),
		"edict_used": bool(payout.get("edict_used", false)),
		# 首通进下一关布阵，其余重开本关。
		"auto_next": repeat_delay > 0 and won and first and has_next,
		"delay": repeat_delay, "countdown": int(ceilf(repeat_delay)),
		"reason": _result_text}
	_settle_advance = won and first and has_next
	_countdown_shown = int(ceilf(repeat_delay))
	_repeat_clock = repeat_delay
	model.set_expedition_party_locked(team, not _background and _repeat_clock > 0.0)
	_last_snap = _decorate_snapshot(snap)
	model.notify_changed()
	publishing_settlement = true
	model.end_change_batch()
	publishing_settlement = false
	battle_changed.emit(_last_snap)
	_emit_map()
	_emit_preparation()


## 整关进度 0..1：已完成的波 + 本波在单波时限内走了多少。
func _fraction(snap: Dictionary) -> float:
	if bool(snap.get("finished", false)):
		return 1.0
	var waves := maxi(1, int(snap.get("waves", 1)))
	var wave := clampi(int(snap.get("wave", 0)), 0, waves - 1)
	var limit := maxf(1.0, float(snap.get("wave_seconds", 1.0)))
	var within := clampf(float(snap.get("wave_active_time", snap.get("wave_elapsed", 0.0))) / limit, 0.0, 0.99)
	return clampf((float(wave) + within) / float(waves), 0.0, 1.0)


func _stage_name() -> String:
	if stage_index < 0:
		return GameText.battle_ui("expedition_provider.stage_name")
	return Expedition.stage_name_at(stage_index)


func _party_ids() -> Array:
	var party: Array = []
	for id in model.party_of(team):
		party.append(String(id))
	return party


## 战场顶部那行"这一场谁在打"。职业按本局映射取 —— 队伍里存的是槽位号，
## 拿 id 当职业会显示成"knight 打 knight"，之前踩过一次。
func roster_line(party: Array = []) -> Array:
	var rows: Array = []
	for id in (_party_ids() if party.is_empty() else party):
		var hero: Dictionary = model.hero_of(String(id))
		if hero.is_empty():
			continue
		rows.append({"id": String(id), "name": String(hero.name), "job": String(hero.job)})
	return rows


## 给战场快照盖上"这是哪一队、谁在打"。界面只读这些字段，不再自己查模型。
func _decorate(snap: Dictionary) -> void:
	snap["team"] = team
	snap["team_label"] = _team_label()
	snap["dual_active"] = _dual_active()
	snap["roster_line"] = _combat_roster.duplicate(true)


func _team_text() -> String:
	var names: Array[String] = []
	for id in _party_ids():
		# 队伍里存的是槽位号，职业要按本局的映射取（谁是哪一行每局都在变）。
		var hero: Dictionary = model.hero_of(String(id))
		if hero.is_empty():
			continue
		names.append("%s(%s)" % [String(hero.name), String(hero.job)])
	if names.is_empty():
		return GameText.battle_ui("expedition_provider.team_text") % _team_label()
	var caption := GameText.battle_ui("expedition_provider.team_text_2") % [_team_label(), names.size(), " / ".join(names)]
	var free := int(model.party_cap()) - names.size()
	if free > 0 and model.state.has("five_class"):
		caption += GameText.five_class("drop.vacancy") % free
	return caption


func _team_label() -> String:
	return Glossary.team_name(team)

func _emit_map() -> void:
	var data := map_presentation()
	map_changed.emit(data.texture, data.locations, str(data.selected_id))


## 行囊等外部域完成操作后，重发同源的预备快照，视图无需知道物品规则。
func refresh_preparation() -> void:
	_emit_preparation()


func _emit_preparation() -> void:
	var data := preparation()
	preparation_changed.emit(str(data.stage), str(data.team), bool(data.valid), str(data.reason))


func _sync_codex_events() -> void:
	if model == null or not model.has_method("record_codex_encounter"):
		return
	var batch: Dictionary = run.drain_codex_events()
	var seen: Array = batch.get("seen", [])
	var defeated: Array = batch.get("defeated", [])
	if not seen.is_empty():
		for id in model.record_codex_encounter(seen):
			if not _run_codex_seen.has(id):
				_run_codex_seen.append(id)
	if not defeated.is_empty():
		for id in model.record_codex_defeat(defeated):
			if not _run_codex_defeated.has(id):
				_run_codex_defeated.append(id)
