extends RefCounted
const CopyCatalog = preload("res://scripts/contracts/copy_catalog.gd")
## 锻造坊的操作与药油胜场结算。报价和效果计算统一由 ForgeWorkshop 提供。
const Rewards = preload("res://scripts/models/reward_pipeline.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const BagShop = preload("res://scripts/models/workshop/bag_shop.gd")
const Data = preload("res://scripts/models/game_data.gd")


static func smelt(model: RefCounted, from_mat: String, to_mat: String, batches := 1) -> bool:
	var state: Dictionary = model.state
	var quote := ForgeWorkshop.smelt_quote(state, from_mat, to_mat, batches)
	if not bool(quote.ok) or quote.busy or not bool(quote.fits_output):
		return false
	var mats := {from_mat: int(quote.input)}
	if not model._spend_workshop_resources(int(quote.gold), mats, GameText.forge_ui("forge_operations.smelt") % [Data.material_name(from_mat), Data.material_name(to_mat), int(quote.output)]):
		return false
	var job: Dictionary = state.forge.get("smelt_job", {})
	if job.is_empty():
		state.forge.smelt_job = {
			"target": to_mat,
			"left": batches,
			"delivered": 0,
			"unit": int(quote.unit_out),
			"progress": 0.0,
			"from": from_mat,
			"cost_in": int(quote.input),
			"cost_gold": int(quote.gold),
			"paid": batches,
		}
	else:
		# Rebase refundable costs on unfinished batches only. Keep partial work intact.
		var remaining := float(job.left) / int(job.paid)
		job.cost_in = roundi(int(job.cost_in) * remaining) + int(quote.input)
		job.cost_gold = floori(float(job.cost_gold) * int(job.left) / int(job.paid)) + int(quote.gold)
		job.left = int(job.left) + batches
		job.paid = job.left
	var block := ForgeWorkshop.ensure_state(state)
	block.stats["smelts"] = int(block.stats.get("smelts", 0)) + 1
	model._check_achievements()
	model.notify_message(GameText.forge_ui("forge_operations.smelt_2" if job.is_empty() else "smelt.appended") % [int(quote.input), Data.material_name(from_mat), int(quote.output), Data.material_name(to_mat)])
	model.notify_changed()
	return true


static func advance_smelt(model: RefCounted, seconds: float) -> void:
	var state: Dictionary = model.state
	var job: Dictionary = state.forge.get("smelt_job", {})
	if job.is_empty() or seconds <= 0: return
	# Keep whole recipes for pricing. Track individual deliveries inside the first recipe.
	var unit := int(job.unit)
	var delivered := int(job.get("delivered", 0))
	var pending := int(job.left) * unit - delivered
	# Old saves measured work in whole recipes and had no partial deliveries.
	var work := float(job.progress) * (1 if job.has("delivered") else unit)
	work += seconds / ForgeWorkshop.batch_seconds(state)
	var room := ForgeWorkshop.smelt_output_room(model.material_amount(job.target))
	var amount := mini(mini(pending, room), floori(work + 1e-9))
	job.progress = clampf(work - amount, 0.0, 1.0)
	var key := String(job.target)
	var completed := delivered + amount
	job.delivered = completed % unit
	@warning_ignore("integer_division")
	job.left = int(job.left) - completed / unit
	if amount <= 0: return
	if job.left == 0: state.forge.erase("smelt_job")
	Rewards.grant(model, {"materials": {key: amount}}, "workshop",
		{"note": GameText.forge_ui("forge_operations.smelt.note") % amount, "record_daily": false, "check_achievements": false})
	model.notify_changed()


## 终止未完成的转料：剩余份数尚未交付，按份退回已扣的原料与金币。
static func cancel_smelt(model: RefCounted) -> bool:
	var state: Dictionary = model.state
	var job: Dictionary = state.forge.get("smelt_job", {})
	if job.is_empty():
		return false
	var unit := int(job.unit)
	var left := int(job.left) * unit - int(job.get("delivered", 0))
	var paid := maxi(1, int(job.get("paid", 0))) * unit
	var from_mat := String(job.get("from", ""))
	var refund_in := int(floor(float(job.get("cost_in", 0)) * float(left) / float(paid)))
	var refund_gold := int(floor(float(job.get("cost_gold", 0)) * float(left) / float(paid)))
	state.forge.erase("smelt_job")
	var refunded: Array[String] = []
	if refund_in > 0 and not from_mat.is_empty():
		refunded.append("%s ×%d" % [Data.material_name(from_mat), refund_in])
	if refund_gold > 0:
		refunded.append("%s ×%d" % [GameText.interface("achievements.resource_name"), refund_gold])
	if not refunded.is_empty():
		var bundle := {"materials": {from_mat: refund_in}}
		if refund_gold > 0:
			bundle["gold"] = refund_gold
		Rewards.grant(model, bundle, "workshop",
			{"note": GameText.forge_ui("forge_operations.cancel_smelt.note"), "record_daily": false, "check_achievements": false})
		model.notify_message(GameText.forge_ui("forge_operations.cancel_smelt") % "、".join(refunded))
	else:
		model.notify_message(GameText.forge_ui("forge_operations.cancel_smelt_2"))
	model.notify_changed()
	return true


static func craft_inscription(_model: RefCounted, _kind: String) -> bool:
	# He01: inscriptions retired; reject without cost or state mutation.
	return false


static func upgrade_inscription(_model: RefCounted, _uid: int) -> bool:
	return false


static func equip_inscription(_model: RefCounted, _uid: int, _member_id: String) -> bool:
	return false


static func salvage_inscription(_model: RefCounted, _uid: int) -> bool:
	return false


static func research(model: RefCounted, doctrine_id: String) -> bool:
	if not ForgeWorkshop.is_active_doctrine(doctrine_id):
		return false
	var state: Dictionary = model.state
	var block := ForgeWorkshop.ensure_state(state)
	var lv := ForgeWorkshop.doctrine_level(state, doctrine_id)
	var cost := ForgeWorkshop.doctrine_cost(state, doctrine_id, lv)
	if cost.is_empty() or int(state.camp) < int(cost.camp):
		return false
	var def := ForgeWorkshop.doctrine_def(doctrine_id)
	if not model._spend_workshop_resources(int(cost.gold), cost.mats, GameText.forge_ui("forge_operations.research") % [String(def.name), lv + 1]):
		return false
	block.doctrines[doctrine_id] = lv + 1
	model._check_achievements()
	model.notify_message(GameText.forge_ui("forge_operations.research_2") % [String(def.name), lv + 1, ForgeWorkshop.doctrine_summary_text(doctrine_id, lv + 1)])
	model.notify_changed()
	return true


static func brew_oil(_model: RefCounted, _oil_id: String) -> bool:
	# He01: shared tactical oils retired; reject without cost or state mutation.
	return false


static func apply_oil(_model: RefCounted, _oil_id: String, _team: int) -> bool:
	return false


static func brew_and_apply_oil(_model: RefCounted, _oil_id: String, _team: int) -> bool:
	return false


static func consume_team_oil(_model: RefCounted, _team: int) -> Dictionary:
	# He01: temporary safe empty bridge for external callers (He02 owns expedition consumption).
	return {}
