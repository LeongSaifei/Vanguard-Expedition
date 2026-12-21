extends RefCounted
## 三种功能物品的预备与消耗契约。预备只写状态，实际生效点才扣库存。
## 本模块不引用 BagShop / CampHub，避免商行与营地中枢之间的预加载环。

const Expedition = preload("res://scripts/models/expedition/expedition.gd")

const MEDKIT := "field_medkit"
const ORDER := "merchant_order_tag"
const BENTO := "hanami_bento"
const SUPPLY_IDS := [ORDER, BENTO]
const ORDER_CATEGORIES := ["supplies", "gifts"]


static func default_preparations() -> Array:
	return [
		{"stage": "", "bento": ""},
		{"stage": "", "bento": ""},
	]


static func ensure_state(state: Dictionary) -> Dictionary:
	if not state.get("inventory") is Dictionary:
		state["inventory"] = {}
	var inv: Dictionary = state.inventory
	if not inv.get("items") is Dictionary:
		inv["items"] = {}
	if not inv.get("stats") is Dictionary:
		inv["stats"] = {"used_total": 0, "curios_found": 0}
	if not inv.get("expedition_prep") is Array:
		inv["expedition_prep"] = default_preparations()
	var rows: Array = inv.expedition_prep
	while rows.size() < 2:
		rows.append({"stage": "", "bento": ""})
	for i in mini(rows.size(), 2):
		if not rows[i] is Dictionary:
			rows[i] = {"stage": "", "bento": ""}
		var row: Dictionary = rows[i]
		row["stage"] = String(row.get("stage", ""))
		row["bento"] = String(row.get("bento", ""))
		row.erase("medkit")
		row.erase("scout")
	return inv


static func _qty(state: Dictionary, item_id: String) -> int:
	var inv := ensure_state(state)
	return maxi(0, int((inv.items as Dictionary).get(item_id, 0)))


static func _consume(state: Dictionary, item_id: String) -> bool:
	var inv := ensure_state(state)
	var items: Dictionary = inv.items
	if int(items.get(item_id, 0)) <= 0:
		return false
	items[item_id] = int(items[item_id]) - 1
	if int(items[item_id]) <= 0:
		items.erase(item_id)
	var stats: Dictionary = inv.stats
	stats["used_total"] = int(stats.get("used_total", 0)) + 1
	return true


static func prep_for(state: Dictionary, team: int, stage_id: String) -> Dictionary:
	if team < 0 or team >= 2:
		return {}
	var row: Dictionary = ensure_state(state).expedition_prep[team]
	if String(row.get("stage", "")) != stage_id or Expedition.index_of_id(stage_id) < 0:
		return {"stage": stage_id, "bento": ""}
	return row


static func bind_stage(state: Dictionary, team: int, stage_id: String) -> void:
	if team < 0 or team >= 2:
		return
	var inv := ensure_state(state)
	var row: Dictionary = inv.expedition_prep[team]
	if String(row.get("stage", "")) == stage_id:
		return
	inv.expedition_prep[team] = {"stage": stage_id, "bento": ""}


static func _context(model: RefCounted) -> Dictionary:
	if model != null and model.has_method("_camp_hub_context"):
		return model._camp_hub_context()
	return {}


static func _parse_team_stage(target: String) -> Dictionary:
	var parts := target.split(":")
	if parts.size() < 2 or not String(parts[0]).is_valid_int():
		return {}
	var team := int(parts[0])
	var stage_id := String(parts[1])
	if team < 0 or team >= 2 or Expedition.index_of_id(stage_id) < 0:
		return {}
	return {"team": team, "stage_id": stage_id, "cancel": parts.size() > 2 and String(parts[2]) == "cancel"}


static func gate(model: RefCounted, item_id: String, target: String) -> Dictionary:
	var state: Dictionary = model.state if model != null else {}
	if item_id == ORDER:
		if target == "cancel":
			return {}
		if not ORDER_CATEGORIES.has(target):
			return {"reason": GameText.interface("expedition_supplies.order_target")}
		if order_for(state).is_empty() and available_qty(state, ORDER) <= 0:
			return {"reason": GameText.interface("expedition_supplies.already_reserved")}
		return {}
	if item_id == MEDKIT:
		return {"reason": GameText.interface("expedition_supplies.stage_target")}
	var parsed := _parse_team_stage(target)
	if parsed.is_empty():
		return {"reason": GameText.interface("expedition_supplies.stage_target")}
	if model != null and model.has_method("expedition_party_locked") and model.expedition_party_locked(int(parsed.team)):
		return {"reason": GameText.interface("expedition_supplies.team_locked")}
	if bool(parsed.cancel):
		return {}
	if not SUPPLY_IDS.has(item_id):
		return {"reason": GameText.interface("expedition_supplies.stage_target")}
	if item_id == BENTO:
		var ctx := _context(model)
		if String(ctx.get("occasion_kind", "")) != "festival" or String(ctx.get("occasion_id", "")).is_empty():
			return {"reason": GameText.interface("expedition_supplies.festival_required")}
	if available_qty(state, item_id, int(parsed.team)) <= 0:
		return {"reason": GameText.interface("expedition_supplies.already_reserved")}
	return {}


static func apply(model: RefCounted, item_id: String, target: String) -> Dictionary:
	var state: Dictionary = model.state
	if item_id == ORDER:
		var shop: Dictionary = state.shop
		if target == "cancel":
			shop["order"] = {}
			return {"ok": true, "used": 0, "note": GameText.interface("expedition_supplies.order_cancelled")}
		shop["order"] = {"category": target}
		var order_note := GameText.interface("expedition_supplies.order_note_supplies") if target == "supplies" else GameText.interface("expedition_supplies.order_note_gifts")
		return {"ok": true, "used": 0, "note": order_note}
	if item_id == MEDKIT:
		return {"ok": false, "used": 0, "reason": GameText.interface("expedition_supplies.stage_target")}
	var parsed := _parse_team_stage(target)
	if parsed.is_empty():
		return {"ok": false, "reason": GameText.interface("expedition_supplies.stage_target")}
	var team := int(parsed.team)
	if model != null and model.has_method("expedition_party_locked") and model.expedition_party_locked(team):
		return {"ok": false, "reason": GameText.interface("expedition_supplies.team_locked")}
	var stage_id := String(parsed.stage_id)
	var inv := ensure_state(state)
	if String((inv.expedition_prep[team] as Dictionary).get("stage", "")) != stage_id:
		bind_stage(state, team, stage_id)
	var row: Dictionary = inv.expedition_prep[team]
	if bool(parsed.cancel):
		if item_id == BENTO:
			row["bento"] = ""
		return {"ok": true, "used": 0, "note": GameText.interface("expedition_supplies.cancelled")}
	row["stage"] = String(parsed.stage_id)
	var note := ""
	if item_id == BENTO:
		row["bento"] = String(_context(model).get("occasion_id", ""))
		note = GameText.interface("expedition_supplies.prepared_hanami_bento")
	return {"ok": true, "used": 0, "note": note}


## 9.1 已移除急救包：保留最小兼容签名供旧调用方编译，始终无效果且不扣物。
static func medkit_options(_state: Dictionary, _team: int, _stage_id: String) -> Dictionary:
	return {}


## 9.1 已移除急救包：保留最小兼容签名供旧调用方编译，始终不消耗、不复活。
static func consume_medkit(_state: Dictionary, _team: int, _stage_id: String, _revives: Array) -> Dictionary:
	return {}


static func bento_occasion(state: Dictionary, team: int, stage_id: String) -> String:
	var row := prep_for(state, team, stage_id)
	return String(row.get("bento", ""))


static func consume_bento(state: Dictionary, team: int, stage_id: String, occasion_id: String) -> bool:
	var row := prep_for(state, team, stage_id)
	if occasion_id.is_empty() or String(row.get("bento", "")) != occasion_id:
		return false
	if not _consume(state, BENTO):
		return false
	row["bento"] = ""
	return true


static func reserved_qty(state: Dictionary, item_id: String, ignore_team := -1) -> int:
	var inv := ensure_state(state)
	var reserved := 0
	for i in inv.expedition_prep.size():
		if i == ignore_team:
			continue
		var raw: Variant = inv.expedition_prep[i]
		if not raw is Dictionary:
			continue
		if item_id == BENTO and not String(raw.get("bento", "")).is_empty():
			reserved += 1
	if item_id == ORDER and not order_for(state).is_empty():
		reserved += 1
	return reserved


static func available_qty(state: Dictionary, item_id: String, ignore_team := -1) -> int:
	return maxi(0, _qty(state, item_id) - reserved_qty(state, item_id, ignore_team))


static func order_for(state: Dictionary) -> Dictionary:
	var shop: Dictionary = state.get("shop", {})
	var order: Variant = shop.get("order", {})
	if not order is Dictionary:
		return {}
	var category := String(order.get("category", ""))
	return {"category": category} if ORDER_CATEGORIES.has(category) else {}


static func consume_order(state: Dictionary) -> String:
	var shop: Dictionary = state.get("shop", {})
	var order := order_for(state)
	if order.is_empty():
		shop["order"] = {}
		return ""
	shop["order"] = {}
	var category := String(order.category)
	return category if _consume(state, ORDER) else ""


static func preparation_snapshot(model: RefCounted, team: int, stage_id: String) -> Dictionary:
	var state: Dictionary = model.state
	var row := prep_for(state, team, stage_id)
	var ctx := _context(model)
	var festival := String(ctx.get("occasion_kind", "")) == "festival" and not String(ctx.get("occasion_id", "")).is_empty()
	return {
		"team": team, "stage_id": stage_id,
		"bento": not String(row.get("bento", "")).is_empty(),
		"bento_occasion": String(row.get("bento", "")),
		"festival": festival, "occasion_name": String(ctx.get("occasion_name", "")),
		"owned": {BENTO: _qty(state, BENTO)},
		"available": {
			BENTO: available_qty(state, BENTO, team),
		},
	}
