extends RefCounted
## Workshop items, owners, doctrines, oils and statistics.
const Data = preload("res://scripts/models/game_data.gd")
const ForgeWorkshop = preload("res://scripts/models/workshop/forge_workshop.gd")
const Format = preload("res://scripts/services/save_format.gd")


static func register(registry: Dictionary) -> void:
	registry[&"forge"] = {"validate": validate_slice, "after": [&"roster"]}


static func validate_slice(source: Dictionary, result: Dictionary) -> bool:
	# 锻造坊（v12）：旧档省略时初始化为空锻造坊；存在时按白名单校验刀铭、研造、油膏与双队涂抹。
	if source.has("forge"):
		var ids: Array = []
		for member: Dictionary in result.roster:
			ids.append(member.id)
		var forge_data := _forge_block(source.get("forge", null), ids)
		if forge_data.is_empty():
			return false
		if source.forge.has("smelt_job"):
			var j: Variant = source.forge.smelt_job
			if not j is Dictionary or j.get("target") not in ForgeWorkshop.SMELT_MATERIALS: return false
			if not Format.whole(j.get("unit"), 1, 5) or not Format.whole(j.get("left"), 1, 1000000000000): return false
			var work: Variant = j.get("progress")
			if not (work is float or work is int) or not is_finite(work) or work < 0 or work > 1: return false
			var job_data := {"target":j.target,"unit":int(j.unit),"left":int(j.left),"progress":float(work)}
			if j.has("delivered"):
				if not Format.whole(j.delivered, 0, int(j.unit) - 1): return false
				job_data["delivered"] = int(j.delivered)
			var has_cost: bool = j.has("from") or j.has("cost_in") or j.has("cost_gold") or j.has("paid")
			if has_cost:
				if not j.get("from") is String or not ForgeWorkshop.is_smelt_material(String(j.get("from", ""))) or String(j.get("from", "")) == String(j.target): return false
				if not Format.whole(j.get("cost_in"), 0, 1000000000000) or not Format.whole(j.get("cost_gold"), 0, 1000000000000): return false
				if not Format.whole(j.get("paid"), 1, 1000000000000) or int(j.paid) < int(j.left): return false
				job_data["from"] = String(j.from)
				job_data["cost_in"] = int(j.cost_in)
				job_data["cost_gold"] = int(j.cost_gold)
				job_data["paid"] = int(j.paid)
			forge_data.smelt_job = job_data
		result["forge"] = forge_data
	else:
		result["forge"] = ForgeWorkshop.default_state()
	return true


static func _forge_block(source: Variant, roster_ids: Array) -> Dictionary:
	if not source is Dictionary:
		return {}
	if not Format.whole(source.get("next_uid", 1), 1, 1000000000):
		return {}
	var next_uid := int(source.get("next_uid", 1))
	var raw_ins: Variant = source.get("inscriptions", [])
	if not raw_ins is Array or (raw_ins as Array).size() > ForgeWorkshop.MAX_INSCRIPTIONS:
		return {}
	var inscriptions: Array = []
	var seen_uids := {}
	var seen_owners := {}
	for entry in raw_ins:
		if not entry is Dictionary:
			return {}
		if not Format.whole(entry.get("uid", 0), 1, 1000000000):
			return {}
		var uid := int(entry.uid)
		if seen_uids.has(uid):
			return {}
		seen_uids[uid] = true
		var kind_raw: Variant = entry.get("kind", "")
		if not kind_raw is String or not ForgeWorkshop.is_known_inscription(String(kind_raw)):
			return {}
		if not Format.whole(entry.get("tier", 1), 1, ForgeWorkshop.MAX_INSCRIPTION_TIER):
			return {}
		var owner_raw: Variant = entry.get("owner", "")
		if not owner_raw is String:
			return {}
		var owner := String(owner_raw)
		if not owner.is_empty():
			if not roster_ids.has(owner) or seen_owners.has(owner):
				return {}
			seen_owners[owner] = true
		next_uid = maxi(next_uid, uid + 1)
		inscriptions.append({
			"uid": uid,
			"kind": String(kind_raw),
			"tier": int(entry.tier),
			"owner": owner,
		})
	var raw_doc: Variant = source.get("doctrines", {})
	if not raw_doc is Dictionary:
		return {}
	var doctrines := {}
	for key in (raw_doc as Dictionary):
		if not key is String or not ForgeWorkshop.is_known_doctrine(String(key)):
			return {}
	for def in ForgeWorkshop.DOCTRINES:
		var did := String(def.id)
		if not Format.whole((raw_doc as Dictionary).get(did, 0), 0, ForgeWorkshop.MAX_DOCTRINE_LEVEL):
			return {}
		doctrines[did] = int((raw_doc as Dictionary).get(did, 0))
	var raw_oils: Variant = source.get("oils", {})
	if not raw_oils is Dictionary:
		return {}
	var oils := {}
	for key in (raw_oils as Dictionary):
		if not key is String or not ForgeWorkshop.is_known_oil(String(key)):
			return {}
	for def in ForgeWorkshop.OILS:
		var oid := String(def.id)
		if not Format.whole((raw_oils as Dictionary).get(oid, 0), 0, ForgeWorkshop.OIL_STOCK_CAP):
			return {}
		oils[oid] = int((raw_oils as Dictionary).get(oid, 0))
	# Preserve the inactive legacy oil without granting a second use.
	var raw_toils: Variant = source.get("team_oils", [])
	if not raw_toils is Array or (raw_toils as Array).size() > 2:
		return {}
	var team_oils: Array = []
	for i in 2:
		if i >= (raw_toils as Array).size():
			team_oils.append({"id": "", "charges": 0})
			continue
		var tentry: Variant = (raw_toils as Array)[i]
		if not tentry is Dictionary:
			return {}
		var tid_raw: Variant = tentry.get("id", "")
		if not tid_raw is String:
			return {}
		var tid := String(tid_raw)
		if not tid.is_empty() and not ForgeWorkshop.is_known_oil(tid):
			return {}
		if not Format.whole(tentry.get("charges", 0), 0, ForgeWorkshop.MAX_TEAM_OIL_CHARGES):
			return {}
		var charges := int(tentry.get("charges", 0))
		if tid.is_empty() or charges <= 0:
			team_oils.append({"id": "", "charges": 0})
		else:
			team_oils.append({"id": tid, "charges": charges})
	var raw_stats: Variant = source.get("stats", {})
	if not raw_stats is Dictionary:
		return {}
	var stats := {}
	for sk in ["smelts", "inscriptions_forged", "oils_brewed", "oil_wins"]:
		if not Format.whole((raw_stats as Dictionary).get(sk, 0), 0, 1000000000):
			return {}
		stats[sk] = int((raw_stats as Dictionary).get(sk, 0))
	return {
		"next_uid": next_uid,
		"inscriptions": inscriptions,
		"doctrines": doctrines,
		"oils": oils,
		"team_oils": team_oils,
		"stats": stats,
	}
