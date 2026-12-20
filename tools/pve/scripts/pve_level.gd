extends RefCounted

## PvE 数据层：关卡 / 阵容文档的校验、规范化与安全 JSON 读写。
## 关卡和阵容格式见 data/pve/level.schema.json 与 data/pve/roster.schema.json。
## 本脚本只做纯数据处理：不依赖场景树、时钟或随机数，validate() 永不修改入参。
## 仅使用 0/1 部署字符：1 = 允许红方玩家部署，0 = 不可部署；敌兵可在任意格生成。

const GameData := preload("res://scripts/models/game_data.gd")
const BATTLE_CONFIG := preload("res://scripts/battle_core/battle_config.gd")

const SCHEMA_VERSION := 1
const MAX_MAP_SIZE := 32
const MAX_UNITS_LIMIT := 12
const MAX_REVIVES_LIMIT := 20
const MAX_TIMEOUT := 3600.0
const MAX_REVIVE_DELAY := 3600.0
const MAX_ENEMIES := 512
## 可移植 seed 上限 2^53-1；用整数常量，避免 (2^53-1) 浮点字面量在边界处被解析成 9007199254740990.0。
const MAX_SAFE_INT := 9007199254740991
## 2^53，可被 double 精确表示；|x| 严格小于它才允许转 int。由整数移位得到，不含浮点字面量。
const MAX_SAFE_INT_EXCLUSIVE := 1 << 53
const CENTER_EPSILON := 1e-4
const BODY_EPSILON := 1e-4

const DEFAULT_MAX_UNITS := 4
const DEFAULT_TIMEOUT := 120.0
const DEFAULT_REVIVES := 2
const DEFAULT_REVIVE_DELAY := 5.0
const DEFAULT_SEED := 0

const TEAM_RED := "red"

const LEVEL_KEYS := [
	"schema_version",
	"id",
	"name",
	"description",
	"map",
	"rules",
	"enemy_templates",
	"spawns"
]
const MAP_KEYS := ["width", "height", "deployment"]
const RULES_KEYS := ["max_units", "timeout", "revives", "revive_delay", "default_seed"]
const TEMPLATE_KEYS := ["class_id", "stats"]
const SPAWN_KEYS := ["id", "time", "template_id", "cell", "count", "interval", "wave"]
const ROSTER_KEYS := ["schema_version", "level_id", "placements"]
const PLACEMENT_JSON_KEYS := ["id", "class_id", "cell"]
const PLACEMENT_RUNTIME_KEYS := ["id", "team", "class_id", "position"]


# --------------------------------------------------------------------------
# 默认关卡
# --------------------------------------------------------------------------

## 全新的 8x6 单敌兵起始关卡（完整合法），调用方修改不会影响内部状态。
static func default_level() -> Dictionary:
	var rows: Array[String] = []
	for _row_index in 6:
		rows.append("11000000")
	var warrior_stats: Dictionary = BATTLE_CONFIG.classes()["warrior"]
	var raw := {
		"schema_version": SCHEMA_VERSION,
		"id": "starter",
		"name": "初始试炼",
		"description": "8x6 单敌兵起始关卡",
		"map": {
			"width": 8,
			"height": 6,
			"deployment": rows
		},
		"rules": {
			"max_units": DEFAULT_MAX_UNITS,
			"timeout": DEFAULT_TIMEOUT,
			"revives": DEFAULT_REVIVES,
			"revive_delay": DEFAULT_REVIVE_DELAY,
			"default_seed": DEFAULT_SEED
		},
		"enemy_templates": {
			"grunt": {
				"class_id": "warrior",
				"stats": warrior_stats
			}
		},
		"spawns": [
			{
				"id": "spawn_1",
				"time": 1.0,
				"template_id": "grunt",
				"cell": [6, 3],
				"count": 1,
				"interval": 0.0,
				"wave": "wave_1"
			}
		]
	}
	return normalize(raw)


# --------------------------------------------------------------------------
# 规范化
# --------------------------------------------------------------------------

## 返回补全可选默认值并做整数规范化的全新副本；只应在 validate() 成功后调用。
static func normalize(level: Dictionary) -> Dictionary:
	var source: Dictionary = level
	var map_source := _dictionary_value(source.get("map", null))
	var rules_source := _dictionary_value(source.get("rules", null))

	var deployment: Array[String] = []
	var raw_rows = map_source.get("deployment", null)
	if typeof(raw_rows) == TYPE_ARRAY:
		for raw_row in raw_rows:
			if typeof(raw_row) == TYPE_STRING:
				deployment.append(String(raw_row))

	var rules := {
		"max_units": _int_value(rules_source.get("max_units", null), DEFAULT_MAX_UNITS),
		"timeout": _float_value(rules_source.get("timeout", null), DEFAULT_TIMEOUT),
		"revives": _int_value(rules_source.get("revives", null), DEFAULT_REVIVES),
		"revive_delay": _float_value(rules_source.get("revive_delay", null), DEFAULT_REVIVE_DELAY),
		"default_seed": _int_value(rules_source.get("default_seed", null), DEFAULT_SEED)
	}

	var templates_output := {}
	var raw_templates = source.get("enemy_templates", null)
	if typeof(raw_templates) == TYPE_DICTIONARY:
		var templates_source: Dictionary = raw_templates
		for key in templates_source.keys():
			var template_id := String(key)
			var template_source := _dictionary_value(templates_source[key])
			if template_source.is_empty():
				continue
			var stats_output := {}
			var raw_stats = template_source.get("stats", null)
			if typeof(raw_stats) == TYPE_DICTIONARY:
				var stats_source: Dictionary = raw_stats
				for field in BATTLE_CONFIG.class_fields():
					var field_name := String(field)
					stats_output[field_name] = _float_value(stats_source.get(field_name, null), 0.0)
			templates_output[template_id] = {
				"class_id": String(template_source.get("class_id", "")),
				"stats": stats_output
			}

	var spawns_output: Array = []
	var raw_spawns = source.get("spawns", null)
	if typeof(raw_spawns) == TYPE_ARRAY:
		var spawns_source: Array = raw_spawns
		for raw_spawn in spawns_source:
			var spawn_source := _dictionary_value(raw_spawn)
			if spawn_source.is_empty():
				continue
			var cell_output: Array = []
			var cell_values := _array_value(spawn_source.get("cell", null))
			if cell_values.size() == 2:
				cell_output = [
					_int_value(cell_values[0], 0),
					_int_value(cell_values[1], 0)
				]
			var spawn_output := {
				"id": String(spawn_source.get("id", "")),
				"time": _float_value(spawn_source.get("time", null), 0.0),
				"template_id": String(spawn_source.get("template_id", "")),
				"cell": cell_output,
				"count": _int_value(spawn_source.get("count", null), 1),
				"interval": _float_value(spawn_source.get("interval", null), 0.0)
			}
			if spawn_source.has("wave"):
				spawn_output["wave"] = String(spawn_source["wave"])
			spawns_output.append(spawn_output)

	var normalized := {
		"schema_version": SCHEMA_VERSION,
		"id": String(source.get("id", "")),
		"name": String(source.get("name", "")),
		"map": {
			"width": _int_value(map_source.get("width", null), 0),
			"height": _int_value(map_source.get("height", null), 0),
			"deployment": deployment
		},
		"rules": rules,
		"enemy_templates": templates_output,
		"spawns": spawns_output
	}
	if source.has("description"):
		normalized["description"] = String(source.get("description", ""))
	return normalized


# --------------------------------------------------------------------------
# 校验
# --------------------------------------------------------------------------

## 校验一份关卡文档，返回可读错误（空数组表示合法）。对畸形类型安全，永不修改入参。
static func validate(level: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(level) != TYPE_DICTIONARY:
		errors.append("level 必须是字典，实际为 %s" % _type_name(level))
		return errors
	var data: Dictionary = level
	_check_unknown_keys(errors, data, LEVEL_KEYS, "")

	_validate_header(errors, data)

	_validate_map(errors, data)
	# 另行解析合法尺寸用于单元格边界检查（helper 不能按引用回传）。
	var width := 0
	var height := 0
	var map_width_ok := false
	var map_height_ok := false
	if data.has("map") and typeof(data["map"]) == TYPE_DICTIONARY:
		var parsed_map: Dictionary = data["map"]
		var width_value = _int_or_null(parsed_map.get("width", null))
		if width_value != null and int(width_value) >= 1 and int(width_value) <= MAX_MAP_SIZE:
			width = int(width_value)
			map_width_ok = true
		var height_value = _int_or_null(parsed_map.get("height", null))
		if height_value != null and int(height_value) >= 1 and int(height_value) <= MAX_MAP_SIZE:
			height = int(height_value)
			map_height_ok = true

	var parsed_rules := _validate_rules(errors, data)
	var timeout: float = float(parsed_rules["timeout"])
	var timeout_ok: bool = bool(parsed_rules["timeout_ok"])

	var template_ids := _validate_templates(errors, data)

	_validate_spawns(errors, data, template_ids, width, height, map_width_ok and map_height_ok, timeout, timeout_ok)
	return errors


static func _validate_header(errors: Array[String], data: Dictionary) -> void:
	if not data.has("schema_version"):
		errors.append("缺少必填字段 schema_version（必须为 %d）" % SCHEMA_VERSION)
	else:
		var version = _int_or_null(data["schema_version"])
		if version == null:
			errors.append("schema_version 必须是整数 %d，实际为 %s" % [SCHEMA_VERSION, _value_name(data["schema_version"])])
		elif int(version) != SCHEMA_VERSION:
			errors.append("schema_version 只支持 %d，实际为 %d" % [SCHEMA_VERSION, int(version)])
	if not data.has("id"):
		errors.append("缺少必填字段 id")
	elif typeof(data["id"]) != TYPE_STRING:
		errors.append("id 必须是字符串，实际为 %s" % _type_name(data["id"]))
	elif String(data["id"]).strip_edges().is_empty():
		errors.append("id 必须是非空字符串")
	if not data.has("name"):
		errors.append("缺少必填字段 name")
	elif typeof(data["name"]) != TYPE_STRING:
		errors.append("name 必须是字符串，实际为 %s" % _type_name(data["name"]))
	if data.has("description") and typeof(data["description"]) != TYPE_STRING:
		errors.append("description 必须是字符串，实际为 %s" % _type_name(data["description"]))


static func _validate_map(errors: Array[String], data: Dictionary) -> void:
	if not data.has("map"):
		errors.append("缺少必填字段 map")
		return
	if typeof(data["map"]) != TYPE_DICTIONARY:
		errors.append("map 必须是字典，实际为 %s" % _type_name(data["map"]))
		return
	var map_data: Dictionary = data["map"]
	_check_unknown_keys(errors, map_data, MAP_KEYS, "map")

	var width := 0
	var height := 0
	var width_ok := false
	var height_ok := false
	if not map_data.has("width"):
		errors.append("缺少必填字段 map.width")
	else:
		var width_value = _int_or_null(map_data["width"])
		if width_value == null:
			errors.append("map.width 必须是整数 1..%d，实际为 %s" % [MAX_MAP_SIZE, _value_name(map_data["width"])])
		elif int(width_value) < 1 or int(width_value) > MAX_MAP_SIZE:
			errors.append("map.width 必须在 1..%d 之间，实际为 %d" % [MAX_MAP_SIZE, int(width_value)])
		else:
			width = int(width_value)
			width_ok = true
	if not map_data.has("height"):
		errors.append("缺少必填字段 map.height")
	else:
		var height_value = _int_or_null(map_data["height"])
		if height_value == null:
			errors.append("map.height 必须是整数 1..%d，实际为 %s" % [MAX_MAP_SIZE, _value_name(map_data["height"])])
		elif int(height_value) < 1 or int(height_value) > MAX_MAP_SIZE:
			errors.append("map.height 必须在 1..%d 之间，实际为 %d" % [MAX_MAP_SIZE, int(height_value)])
		else:
			height = int(height_value)
			height_ok = true

	if not map_data.has("deployment"):
		errors.append("缺少必填字段 map.deployment")
		return
	if typeof(map_data["deployment"]) != TYPE_ARRAY:
		errors.append("map.deployment 必须是字符串数组，实际为 %s" % _type_name(map_data["deployment"]))
		return
	var rows: Array = map_data["deployment"]
	var deployment_ok := true
	var player_cells := 0
	if rows.is_empty():
		errors.append("map.deployment 至少需要一行")
		deployment_ok = false
	if height_ok and rows.size() != height:
		errors.append("map.deployment 行数 %d 必须等于 map.height %d" % [rows.size(), height])
		deployment_ok = false
	for row_index in rows.size():
		var row_path := "map.deployment[%d]" % row_index
		if typeof(rows[row_index]) != TYPE_STRING:
			errors.append("%s 必须是字符串，实际为 %s" % [row_path, _type_name(rows[row_index])])
			deployment_ok = false
			continue
		var line := String(rows[row_index])
		if line.is_empty():
			errors.append("%s 不能为空" % row_path)
			deployment_ok = false
			continue
		if width_ok and line.length() != width:
			errors.append("%s 长度 %d 必须等于 map.width %d" % [row_path, line.length(), width])
			deployment_ok = false
		for column_index in line.length():
			var code := line[column_index]
			if code == "1":
				player_cells += 1
			elif code != "0":
				errors.append("%s[%d] 只能是字符 0 或 1，实际为 \"%s\"" % [row_path, column_index, code])
				deployment_ok = false
				break
	if deployment_ok and player_cells == 0:
		errors.append("map.deployment 至少需要一个合法玩家格（字符 1）")


static func _validate_rules(errors: Array[String], data: Dictionary) -> Dictionary:
	var max_units := DEFAULT_MAX_UNITS
	var timeout := DEFAULT_TIMEOUT
	var timeout_ok := true
	var revives := DEFAULT_REVIVES
	var revive_delay := DEFAULT_REVIVE_DELAY
	var default_seed := DEFAULT_SEED
	if data.has("rules"):
		if typeof(data["rules"]) != TYPE_DICTIONARY:
			errors.append("rules 必须是字典，实际为 %s" % _type_name(data["rules"]))
			timeout_ok = false
		else:
			var rules: Dictionary = data["rules"]
			_check_unknown_keys(errors, rules, RULES_KEYS, "rules")
			if rules.has("max_units"):
				var max_units_value = _int_or_null(rules["max_units"])
				if max_units_value == null:
					errors.append("rules.max_units 必须是整数 1..%d，实际为 %s" % [MAX_UNITS_LIMIT, _value_name(rules["max_units"])])
				elif int(max_units_value) < 1 or int(max_units_value) > MAX_UNITS_LIMIT:
					errors.append("rules.max_units 必须在 1..%d 之间，实际为 %d" % [MAX_UNITS_LIMIT, int(max_units_value)])
				else:
					max_units = int(max_units_value)
			if rules.has("timeout"):
				var timeout_value = _number_or_null(rules["timeout"])
				if timeout_value == null:
					errors.append("rules.timeout 必须是有限数值，实际为 %s" % _value_name(rules["timeout"]))
					timeout_ok = false
				elif float(timeout_value) <= 0.0 or float(timeout_value) > MAX_TIMEOUT:
					errors.append("rules.timeout 必须大于 0 且不超过 3600，实际为 %s" % _format_number(float(timeout_value)))
					timeout_ok = false
				else:
					timeout = float(timeout_value)
			if rules.has("revives"):
				var revives_value = _int_or_null(rules["revives"])
				if revives_value == null:
					errors.append("rules.revives 必须是整数 0..%d，实际为 %s" % [MAX_REVIVES_LIMIT, _value_name(rules["revives"])])
				elif int(revives_value) < 0 or int(revives_value) > MAX_REVIVES_LIMIT:
					errors.append("rules.revives 必须在 0..%d 之间，实际为 %d" % [MAX_REVIVES_LIMIT, int(revives_value)])
				else:
					revives = int(revives_value)
			if rules.has("revive_delay"):
				var revive_delay_value = _number_or_null(rules["revive_delay"])
				if revive_delay_value == null:
					errors.append("rules.revive_delay 必须是有限数值，实际为 %s" % _value_name(rules["revive_delay"]))
				elif float(revive_delay_value) < 0.0 or float(revive_delay_value) > MAX_REVIVE_DELAY:
					errors.append("rules.revive_delay 必须不小于 0 且不超过 3600，实际为 %s" % _format_number(float(revive_delay_value)))
				else:
					revive_delay = float(revive_delay_value)
			if rules.has("default_seed"):
				var seed_value = _int_or_null(rules["default_seed"])
				if seed_value == null:
					errors.append("rules.default_seed 必须是整数且绝对值不超过 9007199254740991，实际为 %s" % _value_name(rules["default_seed"]))
				else:
					default_seed = int(seed_value)
	return {
		"max_units": max_units,
		"timeout": timeout,
		"timeout_ok": timeout_ok,
		"revives": revives,
		"revive_delay": revive_delay,
		"default_seed": default_seed
	}


static func _validate_templates(errors: Array[String], data: Dictionary) -> Dictionary:
	var template_ids := {}
	if not data.has("enemy_templates"):
		errors.append("缺少必填字段 enemy_templates")
		return template_ids
	if typeof(data["enemy_templates"]) != TYPE_DICTIONARY:
		errors.append("enemy_templates 必须是字典，实际为 %s" % _type_name(data["enemy_templates"]))
		return template_ids
	var templates: Dictionary = data["enemy_templates"]
	if templates.is_empty():
		errors.append("enemy_templates 至少需要一个模板")
		return template_ids
	var class_ids := BATTLE_CONFIG.class_ids()
	var class_fields := BATTLE_CONFIG.class_fields()
	var known_fields := {}
	for field in class_fields:
		known_fields[String(field)] = true
	for key in templates.keys():
		var template_id := String(key)
		if template_id.strip_edges().is_empty():
			errors.append("enemy_templates 的 template_id 必须是非空字符串")
			continue
		template_ids[template_id] = true
		var base := "enemy_templates[\"%s\"]" % template_id
		var raw_template = templates[key]
		if typeof(raw_template) != TYPE_DICTIONARY:
			errors.append("%s 必须是字典，实际为 %s" % [base, _type_name(raw_template)])
			continue
		var template: Dictionary = raw_template
		_check_unknown_keys(errors, template, TEMPLATE_KEYS, base)

		var class_id := ""
		if not template.has("class_id"):
			errors.append("%s 缺少必填字段 class_id" % base)
		elif typeof(template["class_id"]) != TYPE_STRING:
			errors.append("%s.class_id 必须是字符串，实际为 %s" % [base, _type_name(template["class_id"])])
		else:
			class_id = String(template["class_id"])
			if not class_ids.has(class_id):
				errors.append("%s.class_id 必须是 %s 之一，实际为 \"%s\"" % [base, ", ".join(class_ids), class_id])
				class_id = ""

		var stats_path := "%s.stats" % base
		var stats := {}
		var stats_ok := false
		if not template.has("stats"):
			errors.append("%s 缺少必填字段 stats" % base)
		elif typeof(template["stats"]) != TYPE_DICTIONARY:
			errors.append("%s 必须是字典，实际为 %s" % [stats_path, _type_name(template["stats"])])
		else:
			var raw_stats: Dictionary = template["stats"]
			stats_ok = true
			for field in class_fields:
				var field_name := String(field)
				if not raw_stats.has(field_name):
					errors.append("%s.%s 是必填统计字段" % [stats_path, field_name])
					stats_ok = false
					continue
				var number = _number_or_null(raw_stats[field_name])
				if number == null:
					errors.append("%s.%s 必须是有限数值，实际为 %s" % [stats_path, field_name, _value_name(raw_stats[field_name])])
					stats_ok = false
					continue
				stats[field_name] = float(number)
			for stat_key in raw_stats.keys():
				var stat_key_name := String(stat_key)
				if not known_fields.has(stat_key_name):
					errors.append("%s.%s 是未知统计字段" % [stats_path, stat_key_name])
					stats_ok = false

		if stats_ok and not class_id.is_empty():
			# 契约要求：把该职业替换进一份完整的默认字典，再交给 BattleConfig 校验。
			var definitions: Dictionary = BATTLE_CONFIG.classes()
			definitions[class_id] = stats
			for message in BATTLE_CONFIG.validate_classes(definitions):
				errors.append("%s 不合法：%s" % [stats_path, message])
	return template_ids


static func _validate_spawns(
	errors: Array[String],
	data: Dictionary,
	template_ids: Dictionary,
	width: int,
	height: int,
	board_ok: bool,
	timeout: float,
	timeout_ok: bool
) -> void:
	if not data.has("spawns"):
		errors.append("缺少必填字段 spawns")
		return
	if typeof(data["spawns"]) != TYPE_ARRAY:
		errors.append("spawns 必须是数组，实际为 %s" % _type_name(data["spawns"]))
		return
	var spawns: Array = data["spawns"]
	if spawns.is_empty():
		errors.append("spawns 至少需要一条已排程敌兵")
		return
	var seen_ids := {}
	var total_enemies := 0
	var enemies_counted := true
	var latest_spawn := -1.0
	var latest_ok := true
	for index in spawns.size():
		var base := "spawns[%d]" % index
		var raw_spawn = spawns[index]
		if typeof(raw_spawn) != TYPE_DICTIONARY:
			errors.append("%s 必须是字典，实际为 %s" % [base, _type_name(raw_spawn)])
			latest_ok = false
			continue
		var spawn: Dictionary = raw_spawn
		_check_unknown_keys(errors, spawn, SPAWN_KEYS, base)

		if not spawn.has("id"):
			errors.append("%s.id 是必填字段" % base)
		elif typeof(spawn["id"]) != TYPE_STRING:
			errors.append("%s.id 必须是字符串，实际为 %s" % [base, _type_name(spawn["id"])])
		elif String(spawn["id"]).strip_edges().is_empty():
			errors.append("%s.id 必须是非空字符串" % base)
		else:
			var spawn_id := String(spawn["id"])
			if seen_ids.has(spawn_id):
				errors.append("%s.id 重复：%s" % [base, spawn_id])
			else:
				seen_ids[spawn_id] = true

		var time_value := 0.0
		var time_ok := false
		if not spawn.has("time"):
			errors.append("%s.time 是必填字段" % base)
		else:
			var parsed_time = _number_or_null(spawn["time"])
			if parsed_time == null:
				errors.append("%s.time 必须是有限数值，实际为 %s" % [base, _value_name(spawn["time"])])
			elif float(parsed_time) < 0.0:
				errors.append("%s.time 必须不小于 0，实际为 %s" % [base, _format_number(float(parsed_time))])
			else:
				time_value = float(parsed_time)
				time_ok = true

		if not spawn.has("template_id"):
			errors.append("%s.template_id 是必填字段" % base)
		elif typeof(spawn["template_id"]) != TYPE_STRING:
			errors.append("%s.template_id 必须是字符串，实际为 %s" % [base, _type_name(spawn["template_id"])])
		elif String(spawn["template_id"]).strip_edges().is_empty():
			errors.append("%s.template_id 必须是非空字符串" % base)
		elif not template_ids.has(String(spawn["template_id"])):
			errors.append("%s.template_id 引用了不存在的模板 \"%s\"" % [base, String(spawn["template_id"])])

		var count_value := 1
		var count_ok := true
		if spawn.has("count"):
			var parsed_count = _int_or_null(spawn["count"])
			if parsed_count == null:
				errors.append("%s.count 必须是整数 1..%d，实际为 %s" % [base, MAX_ENEMIES, _value_name(spawn["count"])])
				count_ok = false
			elif int(parsed_count) < 1 or int(parsed_count) > MAX_ENEMIES:
				errors.append("%s.count 必须在 1..%d 之间，实际为 %d" % [base, MAX_ENEMIES, int(parsed_count)])
				count_ok = false
			else:
				count_value = int(parsed_count)
		if count_ok:
			total_enemies += count_value
		else:
			enemies_counted = false

		var interval_value := 0.0
		var interval_ok := true
		if spawn.has("interval"):
			var parsed_interval = _number_or_null(spawn["interval"])
			if parsed_interval == null:
				errors.append("%s.interval 必须是有限数值，实际为 %s" % [base, _value_name(spawn["interval"])])
				interval_ok = false
			elif float(parsed_interval) < 0.0:
				errors.append("%s.interval 必须不小于 0，实际为 %s" % [base, _format_number(float(parsed_interval))])
				interval_ok = false
			else:
				interval_value = float(parsed_interval)

		if spawn.has("wave") and typeof(spawn["wave"]) != TYPE_STRING:
			errors.append("%s.wave 必须是字符串，实际为 %s" % [base, _type_name(spawn["wave"])])

		_validate_spawn_cell(errors, spawn, base, width, height, board_ok)

		if time_ok and count_ok and interval_ok:
			var end_time := time_value + float(count_value - 1) * interval_value
			if not is_finite(end_time):
				errors.append("%s 的最后一个生成时间溢出为非有限数" % base)
				latest_ok = false
			elif end_time > latest_spawn:
				latest_spawn = end_time
		else:
			latest_ok = false

	if enemies_counted and total_enemies > MAX_ENEMIES:
		errors.append("敌兵总数 %d 超过上限 %d" % [total_enemies, MAX_ENEMIES])
	if latest_ok and timeout_ok and latest_spawn >= 0.0 and latest_spawn >= timeout:
		errors.append("最后生成的敌兵时间 %s 必须严格早于 rules.timeout %s" % [_format_number(latest_spawn), _format_number(timeout)])
	elif latest_ok and timeout_ok and latest_spawn >= 0.0:
		var spawn_tick := maxi(0, int(ceil(latest_spawn / (1.0 / 60.0) - 1e-6)))
		var deadline_tick := maxi(1, int(ceil(timeout / (1.0 / 60.0) - 1e-6)))
		if spawn_tick >= deadline_tick:
			errors.append("最后生成时间换算为模拟步后已到截止时刻，无法生成：请至少提前一个模拟步（1/60秒），或增加 rules.timeout")


static func _validate_spawn_cell(
	errors: Array[String],
	spawn: Dictionary,
	base: String,
	width: int,
	height: int,
	board_ok: bool
) -> void:
	var cell_path := "%s.cell" % base
	if not spawn.has("cell"):
		errors.append("%s 是必填字段" % cell_path)
		return
	if typeof(spawn["cell"]) != TYPE_ARRAY:
		errors.append("%s 必须是 [x, y] 整数数组，实际为 %s" % [cell_path, _type_name(spawn["cell"])])
		return
	var cell: Array = spawn["cell"]
	if cell.size() != 2:
		errors.append("%s 必须是长度 2 的整数数组，实际长度为 %d" % [cell_path, cell.size()])
		return
	var coordinates := [0, 0]
	var cell_ok := true
	for axis in 2:
		var axis_path := "%s[%d]" % [cell_path, axis]
		var coordinate = _int_or_null(cell[axis])
		if coordinate == null:
			errors.append("%s 必须是整数，实际为 %s" % [axis_path, _value_name(cell[axis])])
			cell_ok = false
			continue
		coordinates[axis] = int(coordinate)
	if cell_ok and board_ok:
		var cell_x := int(coordinates[0])
		var cell_y := int(coordinates[1])
		if cell_x < 0 or cell_y < 0 or cell_x >= width or cell_y >= height:
			errors.append("%s 必须在棋盘内（x 0..%d, y 0..%d），实际为 [%d, %d]" % [cell_path, width - 1, height - 1, cell_x, cell_y])


# --------------------------------------------------------------------------
# 地图适配
# --------------------------------------------------------------------------

## 转换为旧 BoardView 可用的地图字典（红方"1"、其余"0"）。
static func map_for(level: Dictionary) -> Dictionary:
	var output := {
		"id": "",
		"name": "",
		"width": 0,
		"height": 0,
		"deployment": []
	}
	if typeof(level) != TYPE_DICTIONARY:
		return output
	var raw_map = level.get("map", null)
	if typeof(raw_map) != TYPE_DICTIONARY:
		return output
	var map_data: Dictionary = raw_map
	var deployment: Array[String] = []
	var raw_rows = map_data.get("deployment", null)
	if typeof(raw_rows) == TYPE_ARRAY:
		var rows: Array = raw_rows
		for raw_row in rows:
			if typeof(raw_row) == TYPE_STRING:
				deployment.append(String(raw_row))
	output["id"] = String(level.get("id", ""))
	output["name"] = String(level.get("name", ""))
	output["width"] = _int_value(map_data.get("width", null), 0)
	output["height"] = _int_value(map_data.get("height", null), 0)
	output["deployment"] = deployment
	return preload("res://scripts/battle_art/board_art_library.gd").apply_to_map(output,String(level.get("id","")))


# --------------------------------------------------------------------------
# 阵容校验与编解码
# --------------------------------------------------------------------------

## 校验运行时玩家阵容（红方、唯一 id、格心吸附、玩家部署格、一格一名玩家、身体几何完整在棋盘内、人数上限）。
static func validate_roster(level: Dictionary, placements: Array, definitions: Dictionary = {}) -> Array[String]:
	var errors: Array[String] = []
	var level_errors := validate(level)
	if not level_errors.is_empty():
		for message in level_errors:
			errors.append("level 不合法：%s" % message)
		return errors
	var map_data: Dictionary = level["map"]
	var width := _int_value(map_data.get("width", null), 0)
	var height := _int_value(map_data.get("height", null), 0)
	var rules := _dictionary_value(level.get("rules", null))
	var max_units := _int_value(rules.get("max_units", null), DEFAULT_MAX_UNITS)
	var classes := _definitions_or_default(definitions)
	var class_ids := BATTLE_CONFIG.class_ids()

	if typeof(placements) != TYPE_ARRAY:
		errors.append("placements 必须是数组，实际为 %s" % _type_name(placements))
		return errors
	if placements.is_empty():
		errors.append("至少需要一名红方玩家单位")
		return errors
	if placements.size() > max_units:
		errors.append("红方单位数 %d 超过上限 %d" % [placements.size(), max_units])

	var seen_ids := {}
	var seen_cells := {}
	for index in placements.size():
		var base := "placements[%d]" % index
		var raw_placement = placements[index]
		if typeof(raw_placement) != TYPE_DICTIONARY:
			errors.append("%s 必须是字典，实际为 %s" % [base, _type_name(raw_placement)])
			continue
		var placement: Dictionary = raw_placement
		_check_unknown_keys(errors, placement, PLACEMENT_RUNTIME_KEYS, base)

		var unit_id := ""
		if typeof(placement.get("id", null)) != TYPE_STRING:
			errors.append("%s.id 必须是非空字符串" % base)
		elif String(placement.get("id", "")).strip_edges().is_empty():
			errors.append("%s.id 必须是非空字符串" % base)
		else:
			unit_id = String(placement["id"])
			if seen_ids.has(unit_id):
				errors.append("%s.id 重复：%s" % [base, unit_id])
			else:
				seen_ids[unit_id] = true

		if typeof(placement.get("team", null)) != TYPE_STRING:
			errors.append("%s.team 必须是字符串 \"red\"" % base)
		elif String(placement["team"]) != TEAM_RED:
			errors.append("%s.team 只允许红方玩家，实际为 \"%s\"" % [base, String(placement["team"])])

		var class_id := ""
		if typeof(placement.get("class_id", null)) != TYPE_STRING:
			errors.append("%s.class_id 必须是非空字符串" % base)
		elif String(placement.get("class_id", "")).strip_edges().is_empty():
			errors.append("%s.class_id 必须是非空字符串" % base)
		else:
			class_id = String(placement["class_id"])
			if not class_ids.has(class_id):
				errors.append("%s.class_id 必须是 %s 之一，实际为 \"%s\"" % [base, ", ".join(class_ids), class_id])
				class_id = ""

		var raw_position = placement.get("position", null)
		if typeof(raw_position) != TYPE_VECTOR2:
			errors.append("%s.position 必须是 Vector2，实际为 %s" % [base, _type_name(raw_position)])
			continue
		var position: Vector2 = raw_position
		if not is_finite(position.x) or not is_finite(position.y):
			errors.append("%s.position 必须是有限坐标" % base)
			continue

		var cell := Vector2i(int(floor(position.x)), int(floor(position.y)))
		var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
		if position.distance_to(center) > CENTER_EPSILON:
			errors.append(
				"%s.position 未吸附到格心（id \"%s\"），应为 (%.3f, %.3f)，实际为 (%.3f, %.3f)" % [base, unit_id, center.x, center.y, position.x, position.y]
			)
		var cell_key := "%d,%d" % [cell.x, cell.y]
		if seen_cells.has(cell_key):
			errors.append("%s.position 与其他单位落在同一格（一格一名玩家）" % base)
		else:
			seen_cells[cell_key] = true
		var radius := 0.0
		if not class_id.is_empty():
			var definition := _dictionary_value(classes.get(class_id, null))
			radius = maxf(0.0, _float_value(definition.get("radius", null), 0.0))
		var left_out := position.x - radius < -BODY_EPSILON
		var top_out := position.y - radius < -BODY_EPSILON
		var right_out := position.x + radius > float(width) + BODY_EPSILON
		var bottom_out := position.y + radius > float(height) + BODY_EPSILON
		if left_out or top_out or right_out or bottom_out:
			errors.append(
				"%s.position (%.3f, %.3f) 的身体（半径 %.3f）超出 %dx%d 棋盘" % [base, position.x, position.y, radius, width, height]
			)
		var deployment_code := _deployment_code_at(map_data, cell.x, cell.y)
		if deployment_code != "1":
			var actual_code := ""
			if deployment_code.is_empty():
				actual_code = "格子在棋盘外或部署行无效"
			else:
				actual_code = "\"%s\"" % deployment_code
			errors.append(
				"%s.position 所在格 (%d, %d)（id \"%s\"）不允许玩家部署，部署字符必须为 \"1\"，实际为 %s" % [base, cell.x, cell.y, unit_id, actual_code]
			)
	return errors


## 把合法运行时阵容编码为 roster JSON 文档；非法、不在格心或同格重复时返回空字典（不静默重定位）。
static func encode_roster(level: Dictionary, placements: Array) -> Dictionary:
	if not validate_roster(level, placements).is_empty():
		return {}
	var rows: Array = []
	var seen_cells := {}
	for index in placements.size():
		var placement: Dictionary = placements[index]
		var position: Vector2 = placement["position"]
		var cell_x := int(floor(position.x))
		var cell_y := int(floor(position.y))
		var center := Vector2(float(cell_x) + 0.5, float(cell_y) + 0.5)
		if position.distance_to(center) > CENTER_EPSILON:
			return {}
		var cell_key := "%d,%d" % [cell_x, cell_y]
		if seen_cells.has(cell_key):
			return {}
		seen_cells[cell_key] = true
		rows.append({
			"id": String(placement["id"]),
			"class_id": String(placement["class_id"]),
			"cell": [cell_x, cell_y]
		})
	return {
		"schema_version": SCHEMA_VERSION,
		"level_id": String(level.get("id", "")),
		"placements": rows
	}


## 解析 roster JSON 文档（红方、格心、一格一名玩家），返回 {placements, errors}；失败时 placements 为空数组。
static func decode_roster(level: Dictionary, data: Variant) -> Dictionary:
	var placements: Array = []
	var errors: Array[String] = []
	var level_errors := validate(level)
	if not level_errors.is_empty():
		for message in level_errors:
			errors.append("level 不合法：%s" % message)
		return {"placements": placements, "errors": errors}
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("roster 数据必须是字典，实际为 %s" % _type_name(data))
		return {"placements": placements, "errors": errors}
	var document: Dictionary = data
	_check_unknown_keys(errors, document, ROSTER_KEYS, "")

	if not document.has("schema_version"):
		errors.append("缺少必填字段 schema_version（必须为 %d）" % SCHEMA_VERSION)
	else:
		var version = _int_or_null(document["schema_version"])
		if version == null:
			errors.append("schema_version 必须是整数 %d，实际为 %s" % [SCHEMA_VERSION, _value_name(document["schema_version"])])
		elif int(version) != SCHEMA_VERSION:
			errors.append("schema_version 只支持 %d，实际为 %d" % [SCHEMA_VERSION, int(version)])

	var level_id := String(level.get("id", ""))
	if not document.has("level_id"):
		errors.append("缺少必填字段 level_id")
	elif typeof(document["level_id"]) != TYPE_STRING:
		errors.append("level_id 必须是字符串，实际为 %s" % _type_name(document["level_id"]))
	elif String(document["level_id"]).strip_edges().is_empty():
		errors.append("level_id 必须是非空字符串")
	elif GameData.canonical_stage_id(document.level_id) != GameData.canonical_stage_id(level_id):
		errors.append("roster 的 level_id \"%s\" 与关卡 id \"%s\" 不匹配" % [String(document["level_id"]), level_id])

	if not document.has("placements"):
		errors.append("缺少必填字段 placements")
		return {"placements": placements, "errors": errors}
	if typeof(document["placements"]) != TYPE_ARRAY:
		errors.append("placements 必须是数组，实际为 %s" % _type_name(document["placements"]))
		return {"placements": placements, "errors": errors}
	var raw_placements: Array = document["placements"]
	if raw_placements.is_empty():
		errors.append("placements 至少需要一名红方玩家单位")
		return {"placements": placements, "errors": errors}

	var map_data: Dictionary = level["map"]
	var class_ids := BATTLE_CONFIG.class_ids()
	var seen_ids := {}
	var seen_cells := {}
	var built: Array = []
	for index in raw_placements.size():
		var base := "placements[%d]" % index
		var raw_placement = raw_placements[index]
		if typeof(raw_placement) != TYPE_DICTIONARY:
			errors.append("%s 必须是字典，实际为 %s" % [base, _type_name(raw_placement)])
			continue
		var placement: Dictionary = raw_placement
		_check_unknown_keys(errors, placement, PLACEMENT_JSON_KEYS, base)

		var unit_id := ""
		if typeof(placement.get("id", null)) != TYPE_STRING:
			errors.append("%s.id 必须是非空字符串" % base)
		elif String(placement.get("id", "")).strip_edges().is_empty():
			errors.append("%s.id 必须是非空字符串" % base)
		else:
			unit_id = String(placement["id"])
			if seen_ids.has(unit_id):
				errors.append("%s.id 重复：%s" % [base, unit_id])
				unit_id = ""
			else:
				seen_ids[unit_id] = true

		var class_id := ""
		if typeof(placement.get("class_id", null)) != TYPE_STRING:
			errors.append("%s.class_id 必须是非空字符串" % base)
		elif String(placement.get("class_id", "")).strip_edges().is_empty():
			errors.append("%s.class_id 必须是非空字符串" % base)
		else:
			class_id = String(placement["class_id"])
			if not class_ids.has(class_id):
				errors.append("%s.class_id 必须是 %s 之一，实际为 \"%s\"" % [base, ", ".join(class_ids), class_id])
				class_id = ""

		var raw_cell = placement.get("cell", null)
		if typeof(raw_cell) != TYPE_ARRAY:
			errors.append("%s.cell 必须是 [x, y] 整数数组，实际为 %s" % [base, _type_name(raw_cell)])
			continue
		var cell: Array = raw_cell
		if cell.size() != 2:
			errors.append("%s.cell 必须是长度 2 的整数数组，实际长度为 %d" % [base, cell.size()])
			continue
		var cell_x := 0
		var cell_y := 0
		var cell_ok := true
		for axis in 2:
			var axis_path := "%s.cell[%d]" % [base, axis]
			var coordinate = _int_or_null(cell[axis])
			if coordinate == null:
				errors.append("%s 必须是整数，实际为 %s" % [axis_path, _value_name(cell[axis])])
				cell_ok = false
				continue
			if axis == 0:
				cell_x = int(coordinate)
			else:
				cell_y = int(coordinate)
		if not cell_ok:
			continue
		if not _player_cell_allowed(map_data, cell_x, cell_y):
			errors.append("%s.cell [%d, %d] 不是棋盘内的合法玩家格" % [base, cell_x, cell_y])
			continue
		var cell_key := "%d,%d" % [cell_x, cell_y]
		if seen_cells.has(cell_key):
			errors.append("%s.cell [%d, %d] 与已有单位重复部署（一格一名玩家）" % [base, cell_x, cell_y])
			continue
		seen_cells[cell_key] = true
		if unit_id.is_empty() or class_id.is_empty():
			continue
		built.append({
			"id": unit_id,
			"team": TEAM_RED,
			"class_id": class_id,
			"position": Vector2(float(cell_x) + 0.5, float(cell_y) + 0.5)
		})

	var roster_errors := validate_roster(level, built)
	errors.append_array(roster_errors)
	if errors.is_empty():
		placements = built
	return {"placements": placements, "errors": errors}


# --------------------------------------------------------------------------
# 关卡 JSON 读写
# --------------------------------------------------------------------------

## 读取、校验并规范化关卡文件；失败返回 {level:{}, errors:[带路径 + 字段路径]}。
static func load_level(path: String) -> Dictionary:
	var errors: Array[String] = []
	var read_result := _read_text(path)
	var read_errors: Array = read_result["errors"]
	errors.append_array(read_errors)
	if not errors.is_empty():
		return {"level": {}, "errors": errors}
	var json := JSON.new()
	if json.parse(String(read_result["text"])) != OK:
		errors.append("%s JSON 解析失败（第 %d 行）：%s" % [path, json.get_error_line(), json.get_error_message()])
		return {"level": {}, "errors": errors}
	var parsed = json.data
	var level_errors := validate(parsed)
	if not level_errors.is_empty():
		for message in level_errors:
			errors.append("%s 校验失败：%s" % [path, message])
		return {"level": {}, "errors": errors}
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("%s 顶层必须是 JSON 对象" % path)
		return {"level": {}, "errors": errors}
	var document: Dictionary = parsed
	return {"level": normalize(document), "errors": errors}


## 校验通过后安全落盘（临时文件 + 备份替换）；错误信息都带路径。
static func save_level(path: String, level: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if path.strip_edges().is_empty():
		errors.append("保存路径不能为空")
		return errors
	var level_errors := validate(level)
	if not level_errors.is_empty():
		for message in level_errors:
			errors.append("%s 校验失败：%s" % [path, message])
		return errors
	return _write_json(path, normalize(level))


# --------------------------------------------------------------------------
# 阵容 JSON 读写
# --------------------------------------------------------------------------

## 读取并解析 roster 文件，结果与 decode_roster 一致（错误带路径）。
static func load_roster(path: String, level: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var read_result := _read_text(path)
	var read_errors: Array = read_result["errors"]
	errors.append_array(read_errors)
	if not errors.is_empty():
		return {"placements": [], "errors": errors}
	var json := JSON.new()
	if json.parse(String(read_result["text"])) != OK:
		errors.append("%s JSON 解析失败（第 %d 行）：%s" % [path, json.get_error_line(), json.get_error_message()])
		return {"placements": [], "errors": errors}
	var result := decode_roster(level, json.data)
	var decoded_errors: Array = result["errors"]
	for message in decoded_errors:
		errors.append("%s：%s" % [path, String(message)])
	if not errors.is_empty():
		return {"placements": [], "errors": errors}
	return result


## 校验运行时阵容后安全落盘；错误信息带路径。
static func save_roster(path: String, level: Dictionary, placements: Array) -> Array[String]:
	var errors: Array[String] = []
	if path.strip_edges().is_empty():
		errors.append("保存路径不能为空")
		return errors
	var roster_errors := validate_roster(level, placements)
	if not roster_errors.is_empty():
		for message in roster_errors:
			errors.append("%s 校验失败：%s" % [path, message])
		return errors
	var data := encode_roster(level, placements)
	if data.is_empty():
		errors.append("%s 无法编码：单位必须落在格心（cell 中心）才能保存 roster" % path)
		return errors
	return _write_json(path, data)


# --------------------------------------------------------------------------
# 内部工具
# --------------------------------------------------------------------------

static func _read_text(path: String) -> Dictionary:
	var errors: Array[String] = []
	if path.strip_edges().is_empty():
		errors.append("路径不能为空")
		return {"text": "", "errors": errors}
	if not FileAccess.file_exists(path):
		errors.append("文件不存在：%s" % path)
		return {"text": "", "errors": errors}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("无法读取文件 %s（错误码 %d）" % [path, FileAccess.get_open_error()])
		return {"text": "", "errors": errors}
	var text := file.get_as_text()
	file.close()
	return {"text": text, "errors": errors}


## 写临时文件，确认无写错误后用备份替换目标；失败不破坏既有文件。
static func _write_json(path: String, data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var target := _global_path(path)
	var directory := target.get_base_dir()
	if directory.is_empty():
		errors.append("无法解析保存目录：%s" % path)
		return errors
	if not DirAccess.dir_exists_absolute(directory):
		var make_error := DirAccess.make_dir_recursive_absolute(directory)
		if make_error != OK:
			errors.append("无法创建目录 %s（错误码 %d），保存路径 %s" % [directory, make_error, path])
			return errors
	var text := JSON.stringify(data, "\t", false)
	if text.is_empty():
		errors.append("JSON 序列化失败，保存路径 %s" % path)
		return errors
	var stamp := Time.get_ticks_usec()
	var temp_path := "%s.%d.tmp" % [target, stamp]
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		errors.append("无法写入临时文件 %s（错误码 %d），保存路径 %s" % [temp_path, FileAccess.get_open_error(), path])
		return errors
	file.store_string(text + "\n")
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		errors.append("写入临时文件失败 %s（错误码 %d），保存路径 %s" % [temp_path, write_error, path])
		return errors
	var backup_path := ""
	if FileAccess.file_exists(target):
		backup_path = "%s.%d.bak" % [target, stamp]
		var backup_error := DirAccess.rename_absolute(target, backup_path)
		if backup_error != OK:
			DirAccess.remove_absolute(temp_path)
			errors.append("无法备份原文件 %s（错误码 %d），保存路径 %s" % [target, backup_error, path])
			return errors
	var replace_error := DirAccess.rename_absolute(temp_path, target)
	if replace_error != OK:
		if not backup_path.is_empty():
			DirAccess.rename_absolute(backup_path, target)
		DirAccess.remove_absolute(temp_path)
		errors.append("无法替换目标文件 %s（错误码 %d），保存路径 %s" % [target, replace_error, path])
		return errors
	if not backup_path.is_empty():
		DirAccess.remove_absolute(backup_path)
	return errors


static func _global_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _definitions_or_default(definitions: Dictionary) -> Dictionary:
	if definitions.is_empty():
		return BATTLE_CONFIG.classes()
	return definitions.duplicate(true)


## 该格的部署字符（"0"/"1"）；越界或部署行畸形返回 ""。
static func _deployment_code_at(map_data: Dictionary, cell_x: int, cell_y: int) -> String:
	var width := _int_value(map_data.get("width", null), 0)
	var height := _int_value(map_data.get("height", null), 0)
	if cell_x < 0 or cell_y < 0 or cell_x >= width or cell_y >= height:
		return ""
	var rows = map_data.get("deployment", null)
	if typeof(rows) != TYPE_ARRAY:
		return ""
	var deployment: Array = rows
	if cell_y >= deployment.size():
		return ""
	if typeof(deployment[cell_y]) != TYPE_STRING:
		return ""
	var line := String(deployment[cell_y])
	if cell_x >= line.length():
		return ""
	return line[cell_x]


static func _player_cell_allowed(map_data: Dictionary, cell_x: int, cell_y: int) -> bool:
	return _deployment_code_at(map_data, cell_x, cell_y) == "1"


## 整数读取：接受数学上取整的有限数（JSON 解析会把整数变成 float），拒绝字符串/布尔/非有限数。
## 边界：|x| <= 2^53-1 接受，|x| >= 2^53 拒绝。int 走整数比较；float 先用精确的 2^53 浮点上界过滤，
## 再转 int 复核，保证 ±9007199254740991 通过、±9007199254740992 被拒。
static func _int_or_null(value: Variant) -> Variant:
	var value_type := typeof(value)
	if value_type == TYPE_INT:
		var int_value := int(value)
		if int_value > MAX_SAFE_INT or int_value < -MAX_SAFE_INT:
			return null
		return int_value
	if value_type != TYPE_FLOAT:
		return null
	var number := float(value)
	if not is_finite(number):
		return null
	if number != floor(number):
		return null
	if absf(number) >= float(MAX_SAFE_INT_EXCLUSIVE):
		return null
	var parsed := int(number)
	if parsed > MAX_SAFE_INT or parsed < -MAX_SAFE_INT:
		return null
	return parsed


## 数值读取：只接受有限 int/float，绝不把字符串或布尔当数字。
static func _number_or_null(value: Variant) -> Variant:
	var value_type := typeof(value)
	if value_type != TYPE_INT and value_type != TYPE_FLOAT:
		return null
	var number := float(value)
	if not is_finite(number):
		return null
	return number


static func _int_value(value: Variant, fallback: int) -> int:
	var parsed = _int_or_null(value)
	if parsed == null:
		return fallback
	return int(parsed)


static func _float_value(value: Variant, fallback: float) -> float:
	var parsed = _number_or_null(value)
	if parsed == null:
		return fallback
	return float(parsed)


static func _dictionary_value(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = value
	return data


static func _array_value(value: Variant) -> Array:
	if typeof(value) != TYPE_ARRAY:
		return []
	var data: Array = value
	return data


static func _field_path(base: String, key: String) -> String:
	if base.is_empty():
		return key
	return "%s.%s" % [base, key]


static func _check_unknown_keys(errors: Array[String], data: Dictionary, allowed: Array, base: String) -> void:
	for key in data.keys():
		var key_name := String(key)
		if allowed.has(key_name):
			continue
		errors.append("未知字段 %s，实际为 %s" % [_field_path(base, key_name), _value_name(data[key])])


static func _type_name(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "整数"
		TYPE_FLOAT:
			return "浮点数"
		TYPE_STRING:
			return "字符串"
		TYPE_ARRAY:
			return "数组"
		TYPE_DICTIONARY:
			return "字典"
		TYPE_VECTOR2:
			return "Vector2"
		_:
			return type_string(typeof(value))


static func _value_name(value: Variant) -> String:
	var value_type := typeof(value)
	if value_type == TYPE_INT or value_type == TYPE_FLOAT:
		return _format_number(float(value))
	if value_type == TYPE_STRING:
		return "\"%s\"" % String(value)
	return _type_name(value)


static func _format_number(value: float) -> String:
	if is_nan(value) or is_inf(value):
		return str(value)
	if value == floor(value) and absf(value) < 1e15:
		return str(int(value))
	return String.num(value, 6)
