extends Control
## PvE 关卡测试器，使用 PveLevel 校验关卡与阵容。
##
## 职责与边界：
## - 关卡只读概览（规则 / 敌兵时间表 / 模板参数），不提供任何编辑入口。
## - 玩家布阵：左侧选职业 → 点击玩家格放置；拖动换位；右键移除。
##   同格校验 + rules.max_units 上限；单位 id 稳定（p1、p2……，删除后不复用）。
## - 固定步长（PvE 核心 STEP = 1/60 秒）累加器推进；倍率只改变每帧推进的固定步数，
##   绝不改变模拟结果，也绝不使用 Engine.time_scale。
## - 种子：准备阶段可编辑整数；默认取关卡 rules.default_seed，经
##   options.random_seed 传给 PveSim.start_level()；"新种子"在 UI 侧用时间 / UI RNG
##   采样，模拟器内部不读时钟。重试（重置）保持同一种子与开战前阵容。
## - 阶段渲染：combat 白 / last_stand 琥珀"等待反杀" / victory_tail 青"用时已冻结" /
##   timeout 红"超时"。模拟器一进入 finished 立即停；结算结果再等 0.5 秒真实时间才
##   显示，该等待不受倍速与暂停影响。
## - 阵容 JSON 手动保存/加载，与关卡文件加载完全分开；无自动保存；不读写玩家存档。
##
## 公开 API / 信号（契约冻结）：
##   signal back_requested
##   set_level(level: Dictionary) -> Array[String]     非法关卡保留当前状态
##   get_level() -> Dictionary
##   load_level_path(path: String) -> Array[String]
##   load_roster_path(path: String) -> Array[String]
##   save_roster_path(path: String) -> Array[String]
## 额外辅助（只读 / 测试用，不影响契约）：
##   current_phase() / current_placements() / current_snapshot() / current_seed() /
##   is_result_visible() / place_unit(class_id, cell) / set_back_available(enabled)
##
## 固定节点名（全部由代码创建，供场景与自动化测试对接）：
##   Root / BoardFrame / BoardView / Sidebar / SidebarMargin / SidebarScroll /
##   SidebarColumn / TitleLabel / LevelLabel / OverviewLabel / OverviewScroll /
##   OverviewBox / RulesLabel / TimetableLabel / TemplatesLabel / ClassOption /
##   SquadLabel / HintLabel / PhaseLabel / ResultLabel / TimeLabel / EnemyLabel /
##   PlayersLabel / LogLabel / StartButton / PauseButton / StepButton / ResetButton /
##   RetryButton / BackButton / SpeedOption / DebugCheck / SeedEdit / NewSeedButton /
##   OpenLevelButton / LoadRosterButton / SaveRosterButton / SampleRosterButton /
##   LevelFileDialog / RosterOpenDialog / RosterSaveDialog / BackConfirmDialog
## 只读访问器给测试用：current_phase()、is_result_visible()、current_snapshot()。

const Level := preload("res://tools/pve/scripts/pve_level.gd")
const PveSim := preload("res://tools/pve/scripts/pve_sim.gd")
const BattleConfig := preload("res://scripts/battle_core/battle_config.gd")
const SimCore := preload("res://scripts/battle_core/battle_sim.gd")
const BoardViewScript := preload("res://tools/battle_lab/legacy/board_view.gd")

signal back_requested

const PHASE_PREP := "prep"
const PHASE_RUNNING := "running"
const PHASE_PAUSED := "paused"
const PHASE_FINISHED := "finished"

const CLASS_ORDER := ["tank", "warrior", "mage", "archer"]
const CLASS_NAMES := {"tank": "坦克", "warrior": "战士", "mage": "法师", "archer": "射手"}

const SPEED_VALUES := [0.5, 1.0, 2.0]
const MAX_LOG_LINES := 300
const MAX_STEPS_PER_FRAME := 12
## 契约要求：模拟立即停，结果额外延迟 0.5 秒"真实时间"后显示，不受倍速与暂停影响。
const RESULT_DELAY_SECONDS := 0.5
const MAX_SAFE_SEED := 9007199254740991
const MAX_SAMPLE_SQUAD := 4

const LOCK_MESSAGE := "战斗进行中或已暂停：关卡、阵容与种子已锁定，请先重置或返回。"

const COLOR_IDLE := Color("8fa3b8")
const COLOR_COMBAT := Color("ffffff")
const COLOR_LAST_STAND := Color("ffb020")
const COLOR_VICTORY_TAIL := Color("4dd0e1")
const COLOR_TIMEOUT := Color("e05d5d")
const COLOR_VICTORY := Color("6dd36d")
const COLOR_HINT := Color("ffd166")
const COLOR_TEXT := Color("c9d6e2")
const COLOR_MUTED := Color("9fb0c2")
const COLOR_HEADING := Color("e8eef5")

## 只读状态：当前关卡（已 normalize）与玩家职业参数（默认 Config.classes()，不可编辑）。
var _level: Dictionary = {}
var _classes: Dictionary = {}

var _placements: Array = []
var _prebattle_placements: Array = []
var _selected_class := "warrior"
var _selected_unit_id := ""
var _max_units := 4
var _unit_serial := 0

var _phase := PHASE_PREP
var _speed := 1.0
var _debug_enabled := true
var _accumulator := 0.0

## 模拟器句柄保持无类型：PveSim 是无 class_name 的 RefCounted 派生脚本。
var _sim = null
var _last_snapshot: Dictionary = {}
var _final_snapshot: Dictionary = {}
var _result_delay_remaining := 0.0
var _result_visible := false

var _seed_value := 0
var _battle_seed := 0
var _last_sampled_seed := 0
var _has_battle := false
var _ui_rng := RandomNumberGenerator.new()

var _log_lines: Array = []
var _log_batching := false
var _lock_generation := 0
var _ui_ready := false
var _back_available := true

var _board = null

var _title_label: Label = null
var _level_label: Label = null
var _overview_label: Label = null
var _rules_label: Label = null
var _timetable_label: Label = null
var _templates_label: Label = null
var _class_option: OptionButton = null
var _squad_label: Label = null
var _hint_label: Label = null
var _phase_label: Label = null
var _result_label: Label = null
var _time_label: Label = null
var _enemy_label: Label = null
var _players_label: Label = null
var _log_label: RichTextLabel = null

var _start_button: Button = null
var _pause_button: Button = null
var _step_button: Button = null
var _reset_button: Button = null
var _retry_button: Button = null
var _back_button: Button = null
var _speed_option: OptionButton = null
var _debug_check: CheckButton = null
var _seed_edit: LineEdit = null
var _new_seed_button: Button = null
var _open_level_button: Button = null
var _load_roster_button: Button = null
var _save_roster_button: Button = null
var _sample_roster_button: Button = null

var _level_file_dialog: FileDialog = null
var _roster_open_dialog: FileDialog = null
var _roster_save_dialog: FileDialog = null
var _back_confirm_dialog: ConfirmationDialog = null
var _level_dialog_generation := -1
var _roster_open_generation := -1
var _roster_save_generation := -1


# --------------------------------------------------------------------------
# 生命周期
# --------------------------------------------------------------------------

func _enter_tree() -> void:
	preload("res://scripts/views/shared/shell/tool_window.gd").configure(self, Vector2i(1600, 900))


func _ready() -> void:
	get_window().title = "PvE 关卡测试器"
	if get_parent() == get_tree().root: _back_available = false
	_ui_rng.randomize()
	_load_classes()
	_build_ui()
	_ui_ready = true
	if _level.is_empty():
		_level = Level.default_level()
		_reset_for_level_change()
		_append_log("已载入默认关卡：%s。" % _level_title())
	_sync_ui_from_state()
	_append_log("PvE 关卡测试器就绪（固定步长 %.5f 秒，倍率只改每帧步数）。" % _step_size())
	_set_hint("准备阶段：左侧选职业 → 点击玩家格布阵；拖动换位，右键移除。")


func _process(delta: float) -> void:
	# 结果延迟只吃真实时间：与倍率、暂停、模拟推进都无关。
	if _result_delay_remaining > 0.0:
		_result_delay_remaining = maxf(0.0, _result_delay_remaining - delta)
		if _result_delay_remaining <= 0.0:
			_show_result()
	if _phase != PHASE_RUNNING or _sim == null:
		return
	var step_size := _step_size()
	if step_size <= 0.0:
		return
	_accumulator += delta * _speed
	var steps := 0
	while _accumulator >= step_size and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= step_size
		steps += 1
		_sim.step()
	if steps >= MAX_STEPS_PER_FRAME:
		_accumulator = 0.0
	if steps > 0:
		_refresh_from_sim()


## 固定步长直接取核心常量（不复制魔法数字）。
func _step_size() -> float:
	var declared = SimCore.STEP
	if declared is float:
		var value := float(declared)
		if value > 0.0:
			return value
	return 1.0 / 60.0


func _load_classes() -> void:
	_ensure_classes()
	var ids := _class_ids()
	if not ids.is_empty():
		_selected_class = String(ids[0])


## 玩家职业参数来自 Config.classes()（只读：测试器不提供任何数值编辑入口）。
func _ensure_classes() -> void:
	if not _classes.is_empty():
		return
	var value = BattleConfig.classes()
	if value is Dictionary:
		var classes_value: Dictionary = value
		_classes = classes_value.duplicate(true)
	else:
		_classes = {}


# --------------------------------------------------------------------------
# 公开 API（契约冻结）
# --------------------------------------------------------------------------

## 载入一份关卡文档：合法则重置到准备阶段且玩家阵容为空；非法则完全保留当前状态。
func set_level(level: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if _is_locked():
		errors.append(LOCK_MESSAGE)
		return errors
	var validation: Array[String] = Level.validate(level)
	if not validation.is_empty():
		# 非法关卡：不触碰任何现有状态（含正在显示的结果与日志）。
		return validation
	_level = Level.normalize(level)
	_reset_for_level_change()
	_sync_ui_from_state()
	_append_log("已载入关卡：%s。" % _level_title())
	_set_hint("准备阶段：先选职业，再点击玩家格布阵（人数上限 %d）。" % _max_units)
	return errors


func get_level() -> Dictionary:
	return _level.duplicate(true)


func load_level_path(path: String) -> Array[String]:
	var errors: Array[String] = []
	if _is_locked():
		errors.append(LOCK_MESSAGE)
		return errors
	if path.strip_edges().is_empty():
		errors.append("关卡文件路径不能为空。")
		return errors
	var result: Dictionary = Level.load_level(path)
	var raw_errors = result.get("errors", [])
	if typeof(raw_errors) == TYPE_ARRAY:
		var error_list: Array = raw_errors
		for entry in error_list:
			errors.append(String(entry))
	if not errors.is_empty():
		return errors
	var raw_level = result.get("level", null)
	if typeof(raw_level) != TYPE_DICTIONARY:
		errors.append("关卡文件 %s 没有可用的关卡数据。" % path)
		return errors
	var level_data: Dictionary = raw_level
	if level_data.is_empty():
		errors.append("关卡文件 %s 没有可用的关卡数据。" % path)
		return errors
	var applied := set_level(level_data)
	if not applied.is_empty():
		return applied
	_append_log("关卡文件已加载：%s。" % path)
	return errors


func load_roster_path(path: String) -> Array[String]:
	var errors: Array[String] = []
	if _is_locked():
		errors.append(LOCK_MESSAGE)
		return errors
	if _level.is_empty():
		errors.append("尚未加载关卡，无法加载阵容。")
		return errors
	if path.strip_edges().is_empty():
		errors.append("阵容文件路径不能为空。")
		return errors
	var result: Dictionary = Level.load_roster(path, _level)
	var raw_errors = result.get("errors", [])
	if typeof(raw_errors) == TYPE_ARRAY:
		var error_list: Array = raw_errors
		for entry in error_list:
			errors.append(String(entry))
	if not errors.is_empty():
		return errors
	var raw_placements = result.get("placements", [])
	if typeof(raw_placements) != TYPE_ARRAY:
		errors.append("阵容文件 %s 的解析结果异常（placements 不是数组）。" % path)
		return errors
	var placement_list: Array = raw_placements
	var loaded: Array = placement_list.duplicate(true)
	if loaded.is_empty():
		errors.append("阵容文件 %s 里没有有效的玩家单位。" % path)
		return errors
	_placements = loaded
	_clear_selection()
	_after_placements_changed()
	_append_log("阵容文件已加载：%s（玩家 %d 名）。" % [path, _placements.size()])
	_set_hint("已加载阵容 %d 名玩家（文件：%s）。" % [_placements.size(), path])
	return errors


func save_roster_path(path: String) -> Array[String]:
	if _is_locked():
		var locked_errors: Array[String] = [LOCK_MESSAGE]
		return locked_errors
	if _level.is_empty():
		var no_level: Array[String] = ["尚未加载关卡，无法保存阵容。"]
		return no_level
	if path.strip_edges().is_empty():
		var no_path: Array[String] = ["阵容保存路径不能为空。"]
		return no_path
	if _placements.is_empty():
		var empty_errors: Array[String] = ["阵容为空：至少需要一名玩家单位才能保存。"]
		return empty_errors
	var errors: Array[String] = Level.save_roster(path, _level, _placements)
	if not errors.is_empty():
		return errors
	_append_log("阵容已保存：%s（玩家 %d 名）。" % [path, _placements.size()])
	_set_hint("阵容已保存到 %s。" % path)
	return errors


## 独立运行时可以隐藏"返回"按钮；编辑器预览时保持可用。
func set_back_available(available: bool) -> void:
	_back_available = available
	if _back_button != null:
		_back_button.visible = available
		_back_button.disabled = not available


# --------------------------------------------------------------------------
# 只读访问器（测试与集成用，不改变任何状态）
# --------------------------------------------------------------------------

func current_phase() -> String:
	return _phase


func current_placements() -> Array:
	return _placements.duplicate(true)


func current_snapshot() -> Dictionary:
	return _status_snapshot().duplicate(true)


func current_seed() -> int:
	return _seed_value


func is_result_visible() -> bool:
	return _result_visible


## 与点击布阵完全同一条校验路径；锁定或非法时返回可读错误。
func place_unit(class_id: String, cell: Vector2i) -> Array[String]:
	var errors: Array[String] = []
	if _phase != PHASE_PREP:
		errors.append("只有准备阶段可以布阵。")
		return errors
	var message := _try_place(cell, class_id)
	if not message.is_empty():
		errors.append(message)
		return errors
	_after_placements_changed()
	return errors


# --------------------------------------------------------------------------
# 状态迁移
# --------------------------------------------------------------------------

func _is_locked() -> bool:
	return _phase == PHASE_RUNNING or _phase == PHASE_PAUSED


func _reset_for_level_change() -> void:
	_placements = []
	_prebattle_placements = []
	_selected_unit_id = ""
	_sim = null
	_phase = PHASE_PREP
	_accumulator = 0.0
	_last_snapshot = {}
	_final_snapshot = {}
	_result_delay_remaining = 0.0
	_result_visible = false
	_unit_serial = 0
	_has_battle = false
	_lock_generation += 1
	var rules := _as_dictionary(_level.get("rules", null))
	_max_units = int(rules.get("max_units", 4))
	_seed_value = int(rules.get("default_seed", 0))
	_battle_seed = _seed_value
	_log_lines.clear()


func _on_start_pressed() -> void:
	if _is_locked():
		_set_hint("战斗已开始：请用暂停 / 单步 / 重置。")
		return
	_start_battle()


func _start_battle() -> void:
	if _is_locked():
		return
	if _level.is_empty():
		_set_hint("没有关卡文档，无法开始。")
		_append_log("开始被阻止：没有关卡文档。")
		return
	if _placements.is_empty():
		var empty_message := "开始失败：请先部署至少一名玩家单位（当前阵容为空）。"
		_set_hint(empty_message)
		_append_log("开始被阻止：" + empty_message)
		_phase = PHASE_PREP
		_update_controls()
		return
	if _placements.size() > _max_units:
		var over_message := "开始失败：玩家 %d 名超过人数上限 %d，请右键移除多余单位。" % [_placements.size(), _max_units]
		_set_hint(over_message)
		_append_log("开始被阻止：" + over_message)
		_phase = PHASE_PREP
		_update_controls()
		return
	if not _commit_seed_text(_seed_edit.text if _seed_edit != null else str(_seed_value)):
		return
	var sim = PveSim.new()
	var result = sim.start_level(
		_level.duplicate(true),
		_placements.duplicate(true),
		{},
		{"random_seed": _seed_value}
	)
	var errors: Array = []
	if result is Array:
		errors = result
	else:
		var type_message := "开始失败：模拟器 start_level() 返回值异常（不是错误数组），未进入战斗。"
		_set_hint(type_message)
		_append_log(type_message)
		_sim = null
		_phase = PHASE_PREP
		_update_controls()
		return
	if not errors.is_empty():
		for entry in errors:
			_append_log("开始失败：" + String(entry))
		_set_hint("开始失败：" + String(errors[0]))
		_sim = null
		_phase = PHASE_PREP
		_update_controls()
		return
	_sim = sim
	_battle_seed = _seed_value
	_has_battle = true
	_prebattle_placements = _placements.duplicate(true)
	_phase = PHASE_RUNNING
	_accumulator = 0.0
	_last_snapshot = {}
	_final_snapshot = {}
	_result_delay_remaining = 0.0
	_result_visible = false
	_lock_generation += 1
	_clear_selection()
	if _board != null:
		_board.clear_effects()
	_clear_log()
	var rules := _as_dictionary(_level.get("rules", null))
	_append_log("开始：%s，玩家 %d 名，人数上限 %d，种子 %d。" % [
		_level_title(),
		_placements.size(),
		_max_units,
		_seed_value,
	])
	_append_log("时限 %.2f 秒 · 复活 %d 次 · 复活延迟 %.2f 秒 · 倍率 %.1fx。" % [
		float(rules.get("timeout", 120.0)),
		int(rules.get("revives", 0)),
		float(rules.get("revive_delay", 0.0)),
		_speed,
	])
	_refresh_from_sim()
	_set_hint("战斗进行中：暂停 / 单步 / 重置可用；关卡、阵容与种子已锁定。")


func _on_pause_pressed() -> void:
	if _phase == PHASE_RUNNING:
		_phase = PHASE_PAUSED
		_accumulator = 0.0
		_set_hint("已暂停：点「单步」精确推进一个固定模拟步，或点「继续」。")
	elif _phase == PHASE_PAUSED:
		_phase = PHASE_RUNNING
		_accumulator = 0.0
		_set_hint("继续战斗。")
	else:
		return
	_update_labels()
	_update_controls()


func _on_step_pressed() -> void:
	if _phase != PHASE_PAUSED or _sim == null:
		return
	_sim.step()
	_accumulator = 0.0
	_refresh_from_sim()


func _on_reset_pressed() -> void:
	_sim = null
	_accumulator = 0.0
	_phase = PHASE_PREP
	_last_snapshot = {}
	_final_snapshot = {}
	_result_delay_remaining = 0.0
	_result_visible = false
	if not _prebattle_placements.is_empty():
		_placements = _prebattle_placements.duplicate(true)
	if _has_battle:
		# 重试语义：恢复上一局实际使用的种子（同种子 + 同阵容 = 同一局）。
		_seed_value = _battle_seed
	_selected_unit_id = ""
	_lock_generation += 1
	if _board != null:
		_board.set_battle_snapshot({})
		_board.clear_effects()
		_board.set_selected_unit("")
		_board.set_selected_cell(Vector2i(-1, -1))
	_refresh_board()
	_apply_seed_to_edit()
	_clear_log()
	_append_log("已重置：回到准备阶段，恢复开战前阵容（玩家 %d 名）与种子 %d。" % [_placements.size(), _seed_value])
	_update_labels()
	_update_controls()
	_set_hint("准备阶段：可继续调整阵容；再点开始会用同一种子复现同一局。")


## 重试 = 恢复开战前阵容与种子后立即重新开始（契约要求重试保持种子与阵容）。
func _on_retry_pressed() -> void:
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	_on_reset_pressed()
	_start_battle()


func _on_back_pressed() -> void:
	if _is_locked():
		_ensure_back_confirm_dialog()
		_back_confirm_dialog.popup_centered()
		return
	_emit_back_requested()


func _on_back_confirmed() -> void:
	_sim = null
	_accumulator = 0.0
	_phase = PHASE_PREP
	_result_delay_remaining = 0.0
	_result_visible = false
	_append_log("已放弃当前对局并返回（未写入任何存档）。")
	_update_controls()
	_emit_back_requested()


func _emit_back_requested() -> void:
	back_requested.emit()


# --------------------------------------------------------------------------
# 模拟刷新与阶段 / 结果
# --------------------------------------------------------------------------

func _refresh_from_sim() -> void:
	if _sim == null:
		return
	var snapshot := _as_dictionary(_sim.snapshot())
	var events: Array = []
	var events_value = _sim.drain_events()
	if events_value is Array:
		events = events_value
	_last_snapshot = snapshot
	if _board != null:
		_board.set_battle_snapshot(snapshot)
	_log_batching = true
	for event in events:
		if event is Dictionary:
			_handle_event(event)
	_log_batching = false
	_render_log()
	if (_phase == PHASE_RUNNING or _phase == PHASE_PAUSED) and String(snapshot.get("status", "")) == "finished":
		_enter_finished(snapshot)
	_update_labels()
	_update_controls()


## 模拟器已 finished：立即停止推进，只留 0.5 秒真实时间的结果显示延迟。
func _enter_finished(snapshot: Dictionary) -> void:
	_phase = PHASE_FINISHED
	_accumulator = 0.0
	_final_snapshot = snapshot.duplicate(true)
	_result_delay_remaining = RESULT_DELAY_SECONDS
	_result_visible = false
	_clear_selection()
	_append_log("模拟结束（结果 %s / 原因 %s）：模拟立即停止，结果显示再等 %.1f 秒真实时间（不受倍速与暂停影响）。" % [
		_result_text(String(snapshot.get("result", ""))) if not String(snapshot.get("result", "")).is_empty() else "未定",
		_reason_text(String(snapshot.get("reason", ""))) if not String(snapshot.get("reason", "")).is_empty() else "未定",
		RESULT_DELAY_SECONDS,
	])
	_set_hint("模拟已结束：结果显示延迟中……")


func _show_result() -> void:
	if _result_visible:
		return
	_result_visible = true
	var snapshot := _status_snapshot()
	_append_log("结果已显示：%s（%s），显示时间 %.2f 秒。" % [
		_result_text(String(snapshot.get("result", ""))),
		_reason_text(String(snapshot.get("reason", ""))),
		float(snapshot.get("time", 0.0)),
	])
	_set_hint("结果：%s。点重置回到准备阶段，或点重试用同一种子与阵容复现。" % _result_text(String(snapshot.get("result", ""))))
	_update_labels()
	_update_controls()


func _status_snapshot() -> Dictionary:
	if _phase == PHASE_FINISHED and not _final_snapshot.is_empty():
		return _final_snapshot
	return _last_snapshot


func _phase_display() -> Dictionary:
	if _phase == PHASE_PREP:
		return {"text": "准备阶段", "color": COLOR_IDLE}
	var snapshot := _status_snapshot()
	var suffix := ""
	if _phase == PHASE_PAUSED:
		suffix = "（已暂停）"
	elif _phase == PHASE_FINISHED and not _result_visible:
		suffix = "（结算中）"
	if _phase == PHASE_FINISHED:
		var reason := String(snapshot.get("reason", ""))
		var result := String(snapshot.get("result", ""))
		if reason == "timeout":
			return {"text": "超时" + suffix, "color": COLOR_TIMEOUT}
		if reason == "party_wiped":
			return {"text": "战败（全员阵亡）" + suffix, "color": COLOR_TIMEOUT}
		if result == "victory":
			return {"text": "胜利（用时已冻结）" + suffix, "color": COLOR_VICTORY_TAIL}
		return {"text": "已结束" + suffix, "color": COLOR_COMBAT}
	match String(snapshot.get("phase", "combat")):
		"last_stand":
			return {"text": "等待反杀" + suffix, "color": COLOR_LAST_STAND}
		"victory_tail":
			return {"text": "用时已冻结" + suffix, "color": COLOR_VICTORY_TAIL}
		"finished":
			return {"text": "已结束" + suffix, "color": COLOR_COMBAT}
		_:
			return {"text": "战斗" + suffix, "color": COLOR_COMBAT}


func _result_display() -> Dictionary:
	if _phase == PHASE_PREP:
		return {"text": "未开始", "color": COLOR_IDLE}
	if _phase == PHASE_RUNNING or _phase == PHASE_PAUSED:
		return {"text": "进行中", "color": COLOR_TEXT}
	if not _result_visible:
		return {"text": "结算中…（%.1f 秒真实时间后显示）" % maxf(_result_delay_remaining, 0.0), "color": COLOR_LAST_STAND}
	var snapshot := _status_snapshot()
	var result := String(snapshot.get("result", ""))
	var reason := String(snapshot.get("reason", ""))
	if result == "victory":
		return {"text": "胜利（%s）" % _reason_text(reason), "color": COLOR_VICTORY}
	return {"text": "失败（%s）" % _reason_text(reason), "color": COLOR_TIMEOUT}


func _result_text(result: String) -> String:
	match result:
		"victory":
			return "胜利"
		"defeat":
			return "失败"
		"":
			return "未定"
		_:
			return result


func _reason_text(reason: String) -> String:
	match reason:
		"all_enemies_defeated":
			return "全部敌兵被击败"
		"party_wiped":
			return "全员阵亡"
		"timeout":
			return "超时"
		"":
			return "未定"
		_:
			return reason


func _kind_text(kind: String) -> String:
	match kind:
		"melee":
			return "近战"
		"arrow":
			return "箭矢"
		"fireball":
			return "火球"
		"":
			return "攻击"
		_:
			return kind


func _class_text(class_id: String) -> String:
	var label := String(CLASS_NAMES.get(class_id, ""))
	if not label.is_empty():
		return label
	if class_id.is_empty():
		return "未知职业"
	return class_id


func _display_id(unit_id: String) -> String:
	if unit_id.begins_with("__enemy/"):
		return "敌·" + unit_id.trim_prefix("__enemy/")
	if unit_id.is_empty():
		return "？"
	return unit_id


# --------------------------------------------------------------------------
# 布阵（BoardView 信号 + 内部规则）
# --------------------------------------------------------------------------

func _on_cell_clicked(cell: Vector2i, button: int) -> void:
	if _phase != PHASE_PREP:
		_set_hint("只有准备阶段可以布阵（当前：%s）。" % String(_phase_display()["text"]))
		return
	if button == MOUSE_BUTTON_RIGHT:
		_remove_at(cell)
		return
	var occupant := _unit_at_cell(cell)
	if not occupant.is_empty():
		_select_unit(String(occupant.get("id", "")), cell)
		return
	var message := _try_place(cell, _selected_class)
	if not message.is_empty():
		_set_hint(message)
		_append_log("布阵被阻止：" + message)
		return
	_after_placements_changed()
	_set_hint("已在 (%d,%d) 部署%s（玩家 %d/%d）。" % [
		cell.x,
		cell.y,
		_class_text(_selected_class),
		_placements.size(),
		_max_units,
	])


func _on_unit_dragged(unit_id: String, cell: Vector2i) -> void:
	if _phase != PHASE_PREP:
		_set_hint("只有准备阶段可以移动单位（当前：%s）。" % String(_phase_display()["text"]))
		return
	var placement := _placement_by_id(unit_id)
	if placement.is_empty():
		return
	if not _cell_in_map(cell):
		_set_hint("目标格在地图外。")
		return
	if _permission_at(cell) != 1:
		_set_hint("(%d,%d) 不是合法的玩家部署格。" % [cell.x, cell.y])
		return
	var occupant := _unit_at_cell(cell)
	if not occupant.is_empty() and String(occupant.get("id", "")) != unit_id:
		_set_hint("(%d,%d) 已有玩家单位：一格最多一名。" % [cell.x, cell.y])
		return
	placement["position"] = Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	_select_unit(unit_id, cell)
	_after_placements_changed()
	_set_hint("玩家 %s 已移动到 (%d,%d)。" % [unit_id, cell.x, cell.y])


## 返回可读错误；空字符串表示成功。
func _try_place(cell: Vector2i, class_id: String) -> String:
	_ensure_classes()
	if not _cell_in_map(cell):
		return "目标格在地图外。"
	if _permission_at(cell) != 1:
		return "(%d,%d) 不是合法的玩家部署格。" % [cell.x, cell.y]
	if not _unit_at_cell(cell).is_empty():
		return "(%d,%d) 已有玩家单位：一格最多一名。" % [cell.x, cell.y]
	if _placements.size() >= _max_units:
		return "已到人数上限 %d：请先右键移除多余单位（不会自动删人）。" % _max_units
	if not _classes.has(class_id):
		return "未知职业：%s。" % class_id
	var placement := {
		"id": _next_unit_id(),
		"team": "red",
		"class_id": class_id,
		"position": Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5),
	}
	_placements.append(placement)
	_selected_unit_id = String(placement["id"])
	return ""


func _remove_at(cell: Vector2i) -> void:
	var occupant := _unit_at_cell(cell)
	if occupant.is_empty():
		_set_hint("(%d,%d) 没有玩家单位可移除。" % [cell.x, cell.y])
		return
	var removed_id := String(occupant.get("id", ""))
	var kept: Array = []
	for placement in _placements:
		if placement is Dictionary:
			var item: Dictionary = placement
			if String(item.get("id", "")) == removed_id:
				continue
		kept.append(placement)
	_placements = kept
	if _selected_unit_id == removed_id:
		_selected_unit_id = ""
	_after_placements_changed()
	_set_hint("已移除玩家 %s（(%d,%d)）。" % [removed_id, cell.x, cell.y])


func _on_sample_roster_pressed() -> void:
	if _phase != PHASE_PREP:
		_set_hint("只有准备阶段可以快速布阵（当前：%s）。" % String(_phase_display()["text"]))
		return
	var cells := _legal_player_cells()
	if cells.is_empty():
		_set_hint("关卡没有合法的玩家部署格，无法快速布阵。")
		return
	var class_ids := _class_ids()
	if class_ids.is_empty():
		_set_hint("没有可用的玩家职业定义。")
		return
	var count: int = mini(mini(_max_units, cells.size()), MAX_SAMPLE_SQUAD)
	var picked := _spread_cells(cells, count)
	_placements = []
	_unit_serial = 0
	for index in range(picked.size()):
		var cell: Vector2i = picked[index]
		_placements.append({
			"id": _next_unit_id(),
			"team": "red",
			"class_id": String(class_ids[index % class_ids.size()]),
			"position": Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5),
		})
	_clear_selection()
	_after_placements_changed()
	_append_log("已快速部署 %d 名玩家，可继续调整。" % _placements.size())
	_set_hint("已快速布阵：%d 名玩家（上限 %d）。" % [_placements.size(), _max_units])


func _after_placements_changed() -> void:
	_refresh_board()
	_update_labels()
	_update_controls()


func _refresh_board() -> void:
	if _board == null:
		return
	_board.set_placements(_placements)
	_board.set_selected_unit(_selected_unit_id)


func _clear_selection() -> void:
	_selected_unit_id = ""
	if _board != null:
		_board.set_selected_unit("")
		_board.set_selected_cell(Vector2i(-1, -1))


func _select_unit(unit_id: String, cell: Vector2i) -> void:
	_selected_unit_id = unit_id
	if _board != null:
		_board.set_selected_unit(unit_id)
		_board.set_selected_cell(cell)
	_set_hint("已选中玩家 %s（%s），可拖动到其他合法空格，右键移除。" % [
		unit_id,
		_class_text(String(_placement_by_id(unit_id).get("class_id", ""))),
	])


func _next_unit_id() -> String:
	var candidate := ""
	while candidate.is_empty() or not _placement_by_id(candidate).is_empty():
		_unit_serial += 1
		candidate = "p%d" % _unit_serial
	return candidate


func _placement_by_id(unit_id: String) -> Dictionary:
	for placement in _placements:
		if not (placement is Dictionary):
			continue
		var item: Dictionary = placement
		if String(item.get("id", "")) == unit_id:
			return item
	return {}


func _unit_at_cell(cell: Vector2i) -> Dictionary:
	var fallback: Dictionary = {}
	for placement in _placements:
		if not (placement is Dictionary):
			continue
		var item: Dictionary = placement
		if _cell_of_position(item) != cell:
			continue
		if String(item.get("id", "")) == _selected_unit_id:
			return item
		if fallback.is_empty():
			fallback = item
	return fallback


func _cell_of_position(placement: Dictionary) -> Vector2i:
	var value = placement.get("position", Vector2.ZERO)
	var world_position := Vector2.ZERO
	if value is Vector2:
		world_position = value
	elif value is Vector2i:
		world_position = Vector2(value)
	return Vector2i(int(floor(world_position.x)), int(floor(world_position.y)))


func _cell_in_map(cell: Vector2i) -> bool:
	var map_data := _as_dictionary(_level.get("map", null))
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func _permission_at(cell: Vector2i) -> int:
	if not _cell_in_map(cell):
		return 0
	var map_data := _as_dictionary(_level.get("map", null))
	var rows = map_data.get("deployment", null)
	if typeof(rows) != TYPE_ARRAY:
		return 0
	var deployment: Array = rows
	if cell.y >= deployment.size():
		return 0
	if typeof(deployment[cell.y]) != TYPE_STRING:
		return 0
	var line := String(deployment[cell.y])
	if cell.x >= line.length():
		return 0
	return 1 if line[cell.x] == "1" else 0


func _legal_player_cells() -> Array:
	var cells: Array = []
	var map_data := _as_dictionary(_level.get("map", null))
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	for row in range(height):
		for column in range(width):
			var cell := Vector2i(column, row)
			if _permission_at(cell) == 1:
				cells.append(cell)
	return cells


## 确定性最远点采样：从最靠玩家老家的一格开始，逐步挑离已选格最远的一格。
func _spread_cells(cells: Array, count: int) -> Array:
	if cells.is_empty() or count <= 0:
		return []
	var map_data := _as_dictionary(_level.get("map", null))
	var map_height := int(map_data.get("height", 0))
	var home := Vector2(-1.0, float(map_height) * 0.5 - 0.5)
	var picked: Array = []
	var seed_cell: Vector2i = cells[0]
	var best_distance := INF
	for cell in cells:
		var coord: Vector2i = cell
		var distance := home.distance_to(Vector2(coord) + Vector2(0.5, 0.5))
		if distance < best_distance:
			best_distance = distance
			seed_cell = coord
	picked.append(seed_cell)
	while picked.size() < count:
		var next_cell := Vector2i(-1, -1)
		var next_distance := -1.0
		for cell in cells:
			var coord: Vector2i = cell
			if picked.has(coord):
				continue
			var nearest := INF
			for chosen in picked:
				var chosen_cell: Vector2i = chosen
				var distance := Vector2(coord).distance_to(Vector2(chosen_cell))
				if distance < nearest:
					nearest = distance
			if nearest > next_distance:
				next_distance = nearest
				next_cell = coord
		if next_cell.x < 0:
			break
		picked.append(next_cell)
	return picked


# --------------------------------------------------------------------------
# 种子
# --------------------------------------------------------------------------

func _apply_seed_to_edit() -> void:
	if _seed_edit != null and _seed_edit.text != str(_seed_value):
		_seed_edit.text = str(_seed_value)


## 提交种子文本；非法值还原显示并给出可读错误。
func _commit_seed_text(raw_text: String) -> bool:
	if _is_locked():
		_apply_seed_to_edit()
		_set_hint(LOCK_MESSAGE)
		return false
	var text := raw_text.strip_edges()
	if text.is_empty():
		text = "0"
	if not text.is_valid_int():
		_apply_seed_to_edit()
		_set_hint("种子必须是整数（当前 %d）。" % _seed_value)
		return false
	var value := text.to_int()
	var normalized := text.trim_prefix("+")
	var negative := normalized.begins_with("-")
	normalized = normalized.trim_prefix("-").lstrip("0")
	if normalized.is_empty():
		normalized = "0"
	if negative and normalized != "0":
		normalized = "-" + normalized
	if str(value) != normalized:
		_apply_seed_to_edit()
		_set_hint("种子超出 64 位整数范围（当前 %d）。" % _seed_value)
		return false
	if absf(float(value)) > MAX_SAFE_SEED:
		_apply_seed_to_edit()
		_set_hint("种子绝对值不能超过 9007199254740991（当前 %d）。" % _seed_value)
		return false
	_seed_value = value
	_apply_seed_to_edit()
	return true


func _on_seed_submitted(text: String) -> void:
	if _commit_seed_text(text):
		_append_log("种子已设为 %d（准备阶段结束后锁定）。" % _seed_value)


func _on_seed_focus_exited() -> void:
	if _seed_edit != null:
		_commit_seed_text(_seed_edit.text)


func _on_new_seed_pressed() -> void:
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	if _phase != PHASE_PREP:
		_set_hint("只有准备阶段可以采样新种子。")
		return
	_seed_value = _sample_seed()
	_apply_seed_to_edit()
	_append_log("已采样新种子：%d（在 UI 侧用时间 / UI RNG 采样，模拟器内部不读时钟）。" % _seed_value)
	_set_hint("新种子：%d。相同种子 + 相同阵容可复现同一局。" % _seed_value)


## UI 侧采样：时间微秒 + UI 专用 RNG，严格递增，绝不在模拟器内部读时钟。
func _sample_seed() -> int:
	var time_part := int(Time.get_ticks_usec() % 1000000000)
	var random_part := _ui_rng.randi_range(1, 1000000000)
	var candidate := (time_part * 31 + random_part) % 9007199254740
	if candidate <= _last_sampled_seed:
		candidate = _last_sampled_seed + 1
	_last_sampled_seed = candidate
	return candidate


# --------------------------------------------------------------------------
# 文件对话框（关卡 / 阵容分开；含过期回调防护）
# --------------------------------------------------------------------------

func _on_open_level_pressed() -> void:
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	_ensure_level_dialog()
	_level_dialog_generation = _lock_generation
	_level_file_dialog.popup_centered_ratio(0.6)


func _on_load_roster_pressed() -> void:
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	_ensure_roster_open_dialog()
	_roster_open_generation = _lock_generation
	_roster_open_dialog.popup_centered_ratio(0.6)


func _on_save_roster_pressed() -> void:
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	if _placements.is_empty():
		_set_hint("阵容为空：至少需要一名玩家单位才能保存。")
		return
	_ensure_roster_save_dialog()
	_roster_save_generation = _lock_generation
	_roster_save_dialog.current_file = "roster_%s.json" % _slug(String(_level.get("id", "level")))
	_roster_save_dialog.popup_centered_ratio(0.6)


func _ensure_level_dialog() -> void:
	if _level_file_dialog != null:
		return
	_level_file_dialog = FileDialog.new()
	_level_file_dialog.name = "LevelFileDialog"
	_level_file_dialog.title = "加载关卡 JSON（与阵容文件分开）"
	_level_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_level_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_level_file_dialog.use_native_dialog = false
	_level_file_dialog.add_filter("*.json", "关卡 JSON")
	_level_file_dialog.current_dir = _default_dialog_dir("res://data/pve/levels")
	_level_file_dialog.file_selected.connect(_on_level_file_selected)
	add_child(_level_file_dialog)


func _ensure_roster_open_dialog() -> void:
	if _roster_open_dialog != null:
		return
	_roster_open_dialog = FileDialog.new()
	_roster_open_dialog.name = "RosterOpenDialog"
	_roster_open_dialog.title = "加载阵容 JSON（与关卡文件分开）"
	_roster_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_roster_open_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_roster_open_dialog.use_native_dialog = false
	_roster_open_dialog.add_filter("*.json", "阵容 JSON")
	_roster_open_dialog.current_dir = _default_dialog_dir("res://data/pve/rosters")
	_roster_open_dialog.file_selected.connect(_on_roster_open_selected)
	add_child(_roster_open_dialog)


func _ensure_roster_save_dialog() -> void:
	if _roster_save_dialog != null:
		return
	_roster_save_dialog = FileDialog.new()
	_roster_save_dialog.name = "RosterSaveDialog"
	_roster_save_dialog.title = "保存阵容 JSON（手动保存，无自动存档）"
	_roster_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_roster_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_roster_save_dialog.use_native_dialog = false
	_roster_save_dialog.add_filter("*.json", "阵容 JSON")
	_roster_save_dialog.current_dir = _default_dialog_dir("res://data/pve/rosters")
	_roster_save_dialog.file_selected.connect(_on_roster_save_selected)
	add_child(_roster_save_dialog)


func _ensure_back_confirm_dialog() -> void:
	if _back_confirm_dialog != null:
		return
	_back_confirm_dialog = ConfirmationDialog.new()
	_back_confirm_dialog.name = "BackConfirmDialog"
	_back_confirm_dialog.title = "放弃当前战斗"
	_back_confirm_dialog.dialog_text = "战斗仍在进行或已暂停：返回编辑器会放弃这场对局（不会写入任何存档）。确认返回？"
	_back_confirm_dialog.ok_button_text = "放弃并返回"
	_back_confirm_dialog.cancel_button_text = "留在测试器"
	_back_confirm_dialog.confirmed.connect(_on_back_confirmed)
	var cancel_button := _back_confirm_dialog.get_cancel_button()
	if cancel_button != null:
		cancel_button.pressed.connect(_on_back_canceled)
	add_child(_back_confirm_dialog)


func _on_back_canceled() -> void:
	_set_hint("已取消返回：对局继续。")


func _on_level_file_selected(path: String) -> void:
	var generation := _level_dialog_generation
	_level_dialog_generation = -1
	if generation != _lock_generation:
		_append_log("忽略过期关卡加载回调（期间对局状态已变化）：%s。" % path)
		_set_hint("关卡加载已过期：期间对局或关卡已变化，该文件被忽略。")
		return
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	var errors := load_level_path(path)
	if not errors.is_empty():
		for entry in errors:
			_append_log("关卡加载失败：" + String(entry))
		_set_hint("关卡加载失败：" + String(errors[0]))
		return
	_set_hint("已加载关卡：%s。" % _level_title())


func _on_roster_open_selected(path: String) -> void:
	var generation := _roster_open_generation
	_roster_open_generation = -1
	if generation != _lock_generation:
		_append_log("忽略过期阵容加载回调（期间对局状态已变化）：%s。" % path)
		_set_hint("阵容加载已过期：期间对局或关卡已变化，该文件被忽略。")
		return
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	var errors := load_roster_path(path)
	if not errors.is_empty():
		for entry in errors:
			_append_log("阵容加载失败：" + String(entry))
		_set_hint("阵容加载失败：" + String(errors[0]))


func _on_roster_save_selected(path: String) -> void:
	var generation := _roster_save_generation
	_roster_save_generation = -1
	if generation != _lock_generation:
		_append_log("忽略过期阵容保存回调（期间对局状态已变化）：%s。" % path)
		_set_hint("阵容保存已过期：期间对局或关卡已变化，未写入文件。")
		return
	if _is_locked():
		_set_hint(LOCK_MESSAGE)
		return
	var errors := save_roster_path(path)
	if not errors.is_empty():
		for entry in errors:
			_append_log("阵容保存失败：" + String(entry))
		_set_hint("阵容保存失败：" + String(errors[0]))


func _default_dialog_dir(res_relative: String) -> String:
	var global_path := ProjectSettings.globalize_path(res_relative)
	if DirAccess.dir_exists_absolute(global_path):
		return global_path
	return ProjectSettings.globalize_path("res://")


func _slug(text: String) -> String:
	var output := ""
	for index in range(text.length()):
		var symbol := text[index]
		if symbol.is_valid_identifier() or symbol.is_valid_int() or symbol == "-" or symbol == "_":
			output += symbol
		else:
			output += "_"
	if output.is_empty():
		output = "level"
	return output


# --------------------------------------------------------------------------
# 只读关卡概览
# --------------------------------------------------------------------------

func _refresh_level_overview() -> void:
	if _level.is_empty():
		_level_label.text = "关卡：未加载"
		_rules_label.text = "无规则"
		_timetable_label.text = "无排程"
		_templates_label.text = "无模板"
		_overview_label.text = "关卡只读概览：尚未加载关卡。"
		return
	var map_data := _as_dictionary(_level.get("map", null))
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	var rules := _as_dictionary(_level.get("rules", null))
	_level_label.text = "关卡：%s · %s（%d×%d）" % [
		String(_level.get("id", "")),
		String(_level.get("name", "")),
		width,
		height,
	]
	_overview_label.text = "关卡只读概览（不可编辑）：规则 / 敌兵时间表 / 模板参数"
	_rules_label.text = "人数上限 %d · 时限 %s 秒 · 复活 %d 次 · 复活延迟 %s 秒 · 默认种子 %d" % [
		int(rules.get("max_units", 4)),
		_format_number(float(rules.get("timeout", 120.0))),
		int(rules.get("revives", 0)),
		_format_number(float(rules.get("revive_delay", 0.0))),
		int(rules.get("default_seed", 0)),
	]
	_refresh_timetable_text()
	_refresh_templates_text()


func _refresh_timetable_text() -> void:
	var rows: Array = []
	var raw_spawns = _level.get("spawns", null)
	if typeof(raw_spawns) == TYPE_ARRAY:
		var spawn_list: Array = raw_spawns
		for raw in spawn_list:
			if raw is Dictionary:
				rows.append(raw)
	rows.sort_custom(func(a, b):
		var first: Dictionary = a
		var second: Dictionary = b
		var time_a := float(first.get("time", 0.0))
		var time_b := float(second.get("time", 0.0))
		if time_a != time_b:
			return time_a < time_b
		return String(first.get("id", "")) < String(second.get("id", "")))
	var total_enemies := 0
	var lines: Array[String] = []
	for raw in rows:
		var spawn: Dictionary = raw
		var count := int(spawn.get("count", 1))
		total_enemies += count
		var cell_value = spawn.get("cell", [])
		var cell_text := "(?,?)"
		if typeof(cell_value) == TYPE_ARRAY:
			var cell: Array = cell_value
			if cell.size() == 2:
				cell_text = "(%d,%d)" % [int(cell[0]), int(cell[1])]
		var wave := String(spawn.get("wave", ""))
		var wave_text := ("波次 %s" % wave) if not wave.is_empty() else "无波次"
		lines.append("· [%ss] %s ×%d @%s 间隔 %ss · %s" % [
			_format_number(float(spawn.get("time", 0.0))),
			String(spawn.get("id", "")),
			count,
			cell_text,
			_format_number(float(spawn.get("interval", 0.0))),
			wave_text,
		])
	var header := "共 %d 条排程 / %d 名敌兵，按时间排序：" % [rows.size(), total_enemies]
	if lines.is_empty():
		_timetable_label.text = header + "\n（无）"
		return
	_timetable_label.text = header + "\n" + "\n".join(lines)


func _refresh_templates_text() -> void:
	var templates := _as_dictionary(_level.get("enemy_templates", null))
	var keys: Array = templates.keys()
	keys.sort()
	var lines: Array[String] = []
	for raw_key in keys:
		var template_id := String(raw_key)
		var template := _as_dictionary(templates[raw_key])
		var class_id := String(template.get("class_id", ""))
		var stats := _as_dictionary(template.get("stats", null))
		lines.append("· %s（%s）hp %s · 伤害 %s · 间隔 %s\n  射程 %s · 前摇 %s · 后摇 %s\n  移速 %s · 半径 %s · 弹速 %s · AOE %s" % [
			template_id,
			_class_text(class_id),
			_format_number(float(stats.get("hp", 0.0))),
			_format_number(float(stats.get("damage", 0.0))),
			_format_number(float(stats.get("attack_interval", 0.0))),
			_format_number(float(stats.get("range", 0.0))),
			_format_number(float(stats.get("windup", 0.0))),
			_format_number(float(stats.get("backswing", 0.0))),
			_format_number(float(stats.get("move_speed", 0.0))),
			_format_number(float(stats.get("radius", 0.0))),
			_format_number(float(stats.get("projectile_speed", 0.0))),
			_format_number(float(stats.get("aoe_radius", 0.0))),
		])
	if lines.is_empty():
		_templates_label.text = "（无模板）"
		return
	_templates_label.text = "模板参数（只读）：\n" + "\n".join(lines)


func _format_number(value: float) -> String:
	if not is_finite(value):
		return str(value)
	if value == floor(value) and absf(value) < 1e15:
		return str(int(value))
	return String.num(value, 4)


# --------------------------------------------------------------------------
# 状态标签刷新
# --------------------------------------------------------------------------

func _update_labels() -> void:
	if not _ui_ready:
		return
	var phase_display := _phase_display()
	if _phase_label != null:
		_phase_label.text = "阶段：" + String(phase_display["text"])
		_phase_label.add_theme_color_override("font_color", phase_display["color"])
	var result_display := _result_display()
	if _result_label != null:
		_result_label.text = "结果：" + String(result_display["text"])
		_result_label.add_theme_color_override("font_color", result_display["color"])
	if _time_label != null:
		_time_label.text = _time_text()
	if _enemy_label != null:
		_enemy_label.text = _enemy_text()
	if _players_label != null:
		_players_label.text = _players_text()
	if _squad_label != null:
		_squad_label.text = "阵容 %d/%d" % [_placements.size(), _max_units]
	if _seed_edit != null:
		_seed_edit.editable = _phase == PHASE_PREP and not _is_locked()


func _time_text() -> String:
	var snapshot := _status_snapshot()
	if snapshot.is_empty():
		return "显示时间 0.00 秒"
	var displayed := float(snapshot.get("time", 0.0))
	var elapsed := float(snapshot.get("elapsed_time", displayed))
	var frozen := bool(snapshot.get("time_frozen", false))
	var freeze_text := "（已冻结）" if frozen else ""
	return "显示时间 %.2f 秒%s · 实际模拟 %.2f 秒" % [displayed, freeze_text, elapsed]


func _enemy_text() -> String:
	var snapshot := _status_snapshot()
	if snapshot.is_empty():
		return "敌兵：尚未开始"
	var spawned := int(snapshot.get("spawned_enemies", 0))
	var total := int(snapshot.get("total_enemies", 0))
	var killed := int(snapshot.get("killed_enemies", 0))
	var next_spawn := float(snapshot.get("next_spawn_time", -1.0))
	var next_text := "无（已全部生成）"
	if next_spawn >= 0.0:
		next_text = "%.2f 秒" % next_spawn
	return "敌兵 已生成 %d/%d · 已击杀 %d · 下次生成 %s" % [spawned, total, killed, next_text]


func _players_text() -> String:
	var snapshot := _status_snapshot()
	var players_value = snapshot.get("players", null)
	if typeof(players_value) == TYPE_ARRAY:
		var player_list: Array = players_value
		if not player_list.is_empty():
			var lines: Array[String] = []
			for raw in player_list:
				if not (raw is Dictionary):
					continue
				var player: Dictionary = raw
				var alive := bool(player.get("alive", false))
				var state_text := "存活"
				if not alive:
					var revive_in := float(player.get("revive_in", -1.0))
					if revive_in >= 0.0 and not bool(snapshot.get("time_frozen",false)):
						state_text = "阵亡 · %.1f 秒后复活" % revive_in
					elif snapshot.get("time_frozen",false) and (snapshot.get("result","")=="victory" or snapshot.get("phase","")=="victory_tail"):
						state_text = "阵亡 · 通关已锁定"
					elif snapshot.get("reason","")=="timeout":
						state_text = "阵亡 · 超时停止复活"
					else:
						state_text = "阵亡 · 无剩余复活"
				lines.append("%s %s · 阵亡 %d 次 · 剩余复活 %d · %s" % [
					String(player.get("id", "")),
					_class_text(String(player.get("class_id", ""))),
					int(player.get("deaths", 0)),
					int(player.get("revives_left", 0)),
					state_text,
				])
			return "玩家（逐人 deaths / revives）：\n" + "\n".join(lines)
	if _placements.is_empty():
		return "玩家（逐人 deaths / revives）：尚未布阵"
	var prep_lines: Array[String] = []
	for raw in _placements:
		if not (raw is Dictionary):
			continue
		var placement: Dictionary = raw
		prep_lines.append("%s %s · 未开战" % [
			String(placement.get("id", "")),
			_class_text(String(placement.get("class_id", ""))),
		])
	return "玩家（逐人 deaths / revives）：\n" + "\n".join(prep_lines)


# --------------------------------------------------------------------------
# 事件日志（最近 300 条，中文文案）
# --------------------------------------------------------------------------

func _handle_event(event: Dictionary) -> void:
	if _board != null:
		_board.add_effect(event)
	var line := _format_event(event)
	if not line.is_empty():
		_append_log(line)


func _format_event(event: Dictionary) -> String:
	var prefix := "[%7.2fs] " % float(event.get("time", 0.0))
	var event_type := String(event.get("type", ""))
	match event_type:
		"spawn":
			return prefix + "敌兵生成 %s（模板 %s，%s）@%s" % [
				_display_id(String(event.get("unit_id", ""))),
				String(event.get("template_id", "")),
				("波次 " + String(event.get("wave", ""))) if not String(event.get("wave", "")).is_empty() else "无波次",
				_format_position(event),
			]
		"revive":
			return prefix + "玩家复活 %s @%s" % [
				_display_id(String(event.get("unit_id", ""))),
				_format_position(event),
			]
		"clear":
			return prefix + "全部敌兵已清空，用时冻结于 %.2f 秒。" % float(event.get("clear_time", 0.0))
		"result":
			return prefix + "结算：%s（%s）。" % [
				_result_text(String(event.get("result", ""))),
				_reason_text(String(event.get("reason", ""))),
			]
		"attack":
			return prefix + "攻击 %s → %s（%s）" % [
				_display_id(String(event.get("source_id", ""))),
				_display_id(String(event.get("target_id", ""))),
				_kind_text(String(event.get("kind", ""))),
			]
		"projectile_spawn":
			return prefix + "发射 %s：%s → %s" % [
				_kind_text(String(event.get("kind", ""))),
				_display_id(String(event.get("source_id", ""))),
				_display_id(String(event.get("target_id", ""))),
			]
		"hit":
			return prefix + "命中（%s）@%s" % [
				_kind_text(String(event.get("kind", ""))),
				_format_position(event),
			]
		"damage":
			return prefix + "伤害 %s → %s -%s" % [
				_display_id(String(event.get("source_id", ""))),
				_display_id(String(event.get("target_id", ""))),
				_format_number(float(event.get("amount", 0.0))),
			]
		"death":
			return prefix + "阵亡 %s（%s）" % [
				_display_id(String(event.get("unit_id", ""))),
				"红方玩家" if String(event.get("team", "")) == "red" else "蓝方敌兵",
			]
		_:
			return prefix + (event_type if not event_type.is_empty() else "事件")


func _format_position(event: Dictionary) -> String:
	var value = event.get("position", null)
	if value is Vector2:
		var world_position: Vector2 = value
		return "(%.2f,%.2f)" % [world_position.x, world_position.y]
	if value is Vector2i:
		var cell_position: Vector2i = value
		return "(%d,%d)" % [cell_position.x, cell_position.y]
	return ""


func _append_log(line: String) -> void:
	if line.is_empty():
		return
	_log_lines.append(line)
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	# 一帧内可能有几十条事件：批量期间只记数据，整批结束再刷新一次控件文本。
	if _log_batching:
		return
	_render_log()


func _render_log() -> void:
	if _log_label == null:
		return
	var text := ""
	for index in range(_log_lines.size()):
		if index > 0:
			text += "\n"
		text += String(_log_lines[index])
	_log_label.text = text


func _clear_log() -> void:
	_log_lines.clear()
	_render_log()


func _set_hint(text: String) -> void:
	if _hint_label != null:
		_hint_label.text = text


# --------------------------------------------------------------------------
# UI 构建（全部节点在代码里创建）
# --------------------------------------------------------------------------

func _build_ui() -> void:
	var root := HBoxContainer.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8.0
	root.offset_top = 8.0
	root.offset_right = -8.0
	root.offset_bottom = -8.0
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var board_frame := PanelContainer.new()
	board_frame.name = "BoardFrame"
	board_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(board_frame)

	_board = BoardViewScript.new()
	_board.name = "BoardView"
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_frame.add_child(_board)
	_board.cell_clicked.connect(_on_cell_clicked)
	_board.unit_dragged.connect(_on_unit_dragged)
	_board.set_editable(false)
	_board.set_debug_enabled(_debug_enabled)

	var sidebar := PanelContainer.new()
	sidebar.name = "Sidebar"
	sidebar.custom_minimum_size = Vector2(480.0, 0.0)
	root.add_child(sidebar)

	var margin := MarginContainer.new()
	margin.name = "SidebarMargin"
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	sidebar.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.name = "SidebarScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var column := VBoxContainer.new()
	column.name = "SidebarColumn"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	scroll.add_child(column)

	_title_label = _add_label(column, "PvE 关卡测试器", 18, COLOR_HEADING)
	_title_label.name = "TitleLabel"
	_level_label = _add_label(column, "关卡：未加载", 12, COLOR_TEXT)
	_level_label.name = "LevelLabel"
	_level_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 只读概览区（无任何编辑控件，滚动查看）。
	var overview_scroll := ScrollContainer.new()
	overview_scroll.name = "OverviewScroll"
	overview_scroll.custom_minimum_size = Vector2(0.0, 168.0)
	overview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(overview_scroll)
	var overview_box := VBoxContainer.new()
	overview_box.name = "OverviewBox"
	overview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overview_box.add_theme_constant_override("separation", 4)
	overview_scroll.add_child(overview_box)
	_overview_label = _add_label(overview_box, "关卡只读概览（不可编辑）", 12, COLOR_HEADING)
	_overview_label.name = "OverviewLabel"
	_overview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_label(overview_box, "规则", 12, COLOR_HINT)
	_rules_label = _add_label(overview_box, "无规则", 11, COLOR_TEXT)
	_rules_label.name = "RulesLabel"
	_rules_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_label(overview_box, "敌兵时间表", 12, COLOR_HINT)
	_timetable_label = _add_label(overview_box, "无排程", 11, COLOR_TEXT)
	_timetable_label.name = "TimetableLabel"
	_timetable_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_templates_label = _add_label(overview_box, "（无模板）", 11, COLOR_TEXT)
	_templates_label.name = "TemplatesLabel"
	_templates_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	column.add_child(HSeparator.new())

	var deploy_row := _add_row(column)
	_add_label(deploy_row, "玩家职业", 12, COLOR_TEXT)
	_class_option = OptionButton.new()
	_class_option.name = "ClassOption"
	var class_ids := _class_ids()
	for index in range(class_ids.size()):
		_class_option.add_item(_class_text(String(class_ids[index])), index)
	_class_option.selected = 0
	_class_option.item_selected.connect(_on_class_selected)
	deploy_row.add_child(_class_option)
	_squad_label = _add_label(deploy_row, "阵容 0/4", 12, COLOR_TEXT)
	_squad_label.name = "SquadLabel"
	_squad_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var instruction := _add_label(
		column,
		"左键：在玩家格放置所选职业；点自己的单位选中；按住拖到其他合法空格换位。右键：移除该格玩家。一格最多一名玩家，人数受规则上限约束。",
		11,
		COLOR_MUTED
	)
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_hint_label = _add_label(column, "", 12, COLOR_HINT)
	_hint_label.name = "HintLabel"
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	column.add_child(HSeparator.new())

	var status_row := _add_row(column)
	_phase_label = _add_label(status_row, "阶段：准备阶段", 12, COLOR_IDLE)
	_phase_label.name = "PhaseLabel"
	_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_label = _add_label(status_row, "结果：未开始", 12, COLOR_IDLE)
	_result_label.name = "ResultLabel"
	_result_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_time_label = _add_label(column, "显示时间 0.00 秒", 12, COLOR_TEXT)
	_time_label.name = "TimeLabel"
	_time_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enemy_label = _add_label(column, "敌兵：尚未开始", 12, COLOR_TEXT)
	_enemy_label.name = "EnemyLabel"
	_enemy_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_players_label = _add_label(column, "玩家（逐人 deaths / revives）：尚未布阵", 11, COLOR_TEXT)
	_players_label.name = "PlayersLabel"
	_players_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	column.add_child(HSeparator.new())

	var action_row := _add_row(column)
	_start_button = _make_button(action_row, "开始", _on_start_pressed)
	_start_button.name = "StartButton"
	_pause_button = _make_button(action_row, "暂停", _on_pause_pressed)
	_pause_button.name = "PauseButton"
	_step_button = _make_button(action_row, "单步", _on_step_pressed)
	_step_button.name = "StepButton"
	_reset_button = _make_button(action_row, "重置", _on_reset_pressed)
	_reset_button.name = "ResetButton"

	var action_row_two := _add_row(column)
	_retry_button = _make_button(action_row_two, "重试（同种子同阵容）", _on_retry_pressed)
	_retry_button.name = "RetryButton"
	_back_button = _make_button(action_row_two, "返回", _on_back_pressed)
	_back_button.name = "BackButton"

	var playback_row := _add_row(column)
	_add_label(playback_row, "倍率", 12, COLOR_TEXT)
	_speed_option = OptionButton.new()
	_speed_option.name = "SpeedOption"
	_speed_option.add_item("0.5x", 0)
	_speed_option.add_item("1x", 1)
	_speed_option.add_item("2x", 2)
	_speed_option.selected = 1
	_speed_option.item_selected.connect(_on_speed_selected)
	playback_row.add_child(_speed_option)
	_debug_check = CheckButton.new()
	_debug_check.name = "DebugCheck"
	_debug_check.text = "调试显示"
	_debug_check.button_pressed = _debug_enabled
	_debug_check.toggled.connect(_on_debug_toggled)
	playback_row.add_child(_debug_check)

	var seed_row := _add_row(column)
	_add_label(seed_row, "种子", 12, COLOR_TEXT)
	_seed_edit = LineEdit.new()
	_seed_edit.name = "SeedEdit"
	_seed_edit.text = "0"
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.tooltip_text = "整数种子。默认取关卡 rules.default_seed；相同种子 + 相同阵容可复现同一局。"
	_seed_edit.text_submitted.connect(_on_seed_submitted)
	_seed_edit.focus_exited.connect(_on_seed_focus_exited)
	seed_row.add_child(_seed_edit)
	_new_seed_button = _make_button(seed_row, "新种子", _on_new_seed_pressed)
	_new_seed_button.name = "NewSeedButton"

	var file_row := _add_row(column)
	_open_level_button = _make_button(file_row, "加载关卡", _on_open_level_pressed)
	_open_level_button.name = "OpenLevelButton"
	_load_roster_button = _make_button(file_row, "加载阵容", _on_load_roster_pressed)
	_load_roster_button.name = "LoadRosterButton"
	_save_roster_button = _make_button(file_row, "保存阵容", _on_save_roster_pressed)
	_save_roster_button.name = "SaveRosterButton"
	_sample_roster_button = _make_button(file_row, "快速布阵", _on_sample_roster_pressed)
	_sample_roster_button.name = "SampleRosterButton"

	column.add_child(HSeparator.new())
	_add_label(column, "事件日志（最近 %d 条）" % MAX_LOG_LINES, 12, COLOR_HEADING)
	_log_label = RichTextLabel.new()
	_log_label.name = "LogLabel"
	_log_label.bbcode_enabled = false
	_log_label.scroll_following = true
	_log_label.fit_content = false
	_log_label.custom_minimum_size = Vector2(0.0, 150.0)
	column.add_child(_log_label)


func _add_label(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _add_row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


func _make_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


# --------------------------------------------------------------------------
# 控件状态
# --------------------------------------------------------------------------

func _update_controls() -> void:
	if not _ui_ready:
		return
	var locked := _is_locked()
	var preparing := _phase == PHASE_PREP and not locked
	if _start_button != null:
		_start_button.disabled = _phase != PHASE_PREP
	if _pause_button != null:
		_pause_button.disabled = not (_phase == PHASE_RUNNING or _phase == PHASE_PAUSED)
		_pause_button.text = "继续" if _phase == PHASE_PAUSED else "暂停"
	if _step_button != null:
		_step_button.disabled = _phase != PHASE_PAUSED
	if _reset_button != null:
		_reset_button.disabled = false
	if _retry_button != null:
		_retry_button.disabled = locked
	if _back_button != null:
		_back_button.visible = _back_available
		_back_button.disabled = not _back_available
	if _class_option != null:
		_class_option.disabled = not preparing
	if _seed_edit != null:
		_seed_edit.editable = preparing
	if _new_seed_button != null:
		_new_seed_button.disabled = not preparing
	if _open_level_button != null:
		_open_level_button.disabled = locked
	if _load_roster_button != null:
		_load_roster_button.disabled = not preparing
	if _save_roster_button != null:
		_save_roster_button.disabled = locked
	if _sample_roster_button != null:
		_sample_roster_button.disabled = not preparing
	if _board != null:
		_board.set_editable(preparing)


func _on_class_selected(index: int) -> void:
	var class_ids := _class_ids()
	if index < 0 or index >= class_ids.size():
		return
	_selected_class = String(class_ids[index])
	_set_hint("当前职业：%s。点击玩家格放置。" % _class_text(_selected_class))


func _on_speed_selected(index: int) -> void:
	_speed = float(SPEED_VALUES[clampi(index, 0, SPEED_VALUES.size() - 1)])
	_set_hint("倍率 %.1fx：只改变每帧推进的固定步数量，不改变模拟结果。" % _speed)


func _on_debug_toggled(pressed: bool) -> void:
	_debug_enabled = pressed
	if _board != null:
		_board.set_debug_enabled(pressed)


func _class_ids() -> Array:
	_ensure_classes()
	var ids: Array = []
	for class_id in CLASS_ORDER:
		if _classes.has(class_id):
			ids.append(class_id)
	for raw_key in _classes.keys():
		var key_text := String(raw_key)
		if not ids.has(key_text):
			ids.append(key_text)
	if ids.is_empty():
		ids = CLASS_ORDER.duplicate()
	return ids


# --------------------------------------------------------------------------
# 通用工具
# --------------------------------------------------------------------------

func _sync_ui_from_state() -> void:
	if not _ui_ready:
		return
	if _board != null:
		_board.configure(Level.map_for(_level))
		_board.set_debug_enabled(_debug_enabled)
		_board.set_battle_snapshot({})
		_board.clear_effects()
		_board.set_selected_unit("")
		_board.set_selected_cell(Vector2i(-1, -1))
	_refresh_board()
	_apply_seed_to_edit()
	_refresh_level_overview()
	_render_log()
	_update_labels()
	_update_controls()


func _level_title() -> String:
	if _level.is_empty():
		return "未加载关卡"
	var map_data := _as_dictionary(_level.get("map", null))
	return "%s · %s（%d×%d）" % [
		String(_level.get("id", "")),
		String(_level.get("name", "")),
		int(map_data.get("width", 0)),
		int(map_data.get("height", 0)),
	]


func _as_dictionary(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = value
	return data
