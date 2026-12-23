extends RefCounted
## 资质洗练与升品二选一纯静态模块。
## begin() 先校验操作与费用再调用一次外部 roller，写入 aptitude_pending；
## resolve() 整组保留旧值或采用新值并清空待选。全流程深拷贝，失败返回原内容与零消耗。

const STAT_KEYS: Array[String] = ["hp", "atk", "def"]
const Aptitude = preload("res://scripts/models/roster/hero_aptitude.gd")
const MAX_QUALITY = Aptitude.MAX_QUALITY
const MAX_LOCKS := 2
const KIND_MANUAL := "manual"
const KIND_PROMOTION := "promotion"
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
static var TICKET_COSTS := Array(PackedInt32Array(Rules.book.income.aptitude.ticket_costs))
static var STONE_COSTS := Array(PackedInt32Array(Rules.book.income.aptitude.stone_costs))
const LIMIT := preload("res://scripts/models/camp/camp_resources.gd").MAX_SAVED_BALANCE


static func _retry_block(d: Dictionary, locks: Array) -> String:
	var pending: Dictionary = d.aptitude_pending
	if pending.is_empty(): return "no_pending"
	if pending.kind != KIND_MANUAL: return "pending_exists"
	if locks.size() != pending.locks.size(): return "locks"
	for key in pending.locks:
		if not locks.has(key): return "locks"
	var cap := Aptitude.cap(int(d.quality))
	var improved := false
	var worse := false
	for key in STAT_KEYS:
		var old := int(d.aptitude[key])
		var next := int(pending.candidate[key])
		if next == cap and old < cap: return "new_perfect"
		improved = improved or next > old
		worse = worse or next < old
	return "strict_upgrade" if improved and not worse else ""


## 面向已验证的五职业存档。动作层负责出征保护、同步属性和发送通知。
static func quote(f: Dictionary, uid: String, operation: String, locks: Array, revision: int) -> Dictionary:
	var d: Dictionary = f.members.get(uid, {})
	if d.is_empty(): return {"ok":false, "code":"member"}
	if revision != int(d.aptitude_revision): return {"ok":false, "code":"stale"}
	var quality := int(d.quality)
	var tickets := 0
	var stones := 0
	if operation == "keep" or operation == "accept":
		if not locks.is_empty(): return {"ok":false, "code":"locks"}
		if d.aptitude_pending.is_empty(): return {"ok":false, "code":"no_pending"}
	elif operation in [KIND_MANUAL, KIND_PROMOTION, "retry"]:
		if operation == "retry":
			var block := _retry_block(d, locks)
			if not block.is_empty(): return {"ok":false, "code":block}
		elif not d.aptitude_pending.is_empty(): return {"ok":false, "code":"pending_exists"}
		if revision >= LIMIT: return {"ok":false, "code":"limit"}
		if operation in [KIND_MANUAL, "retry"]:
			if not _parse_locks(locks).ok: return {"ok":false, "code":"locks"}
			tickets = TICKET_COSTS[locks.size()]
		else:
			if not locks.is_empty(): return {"ok":false, "code":"locks"}
			if quality >= MAX_QUALITY: return {"ok":false, "code":"max_quality"}
			stones = STONE_COSTS[quality]
			if int(d.promotion_spent) > LIMIT - stones: return {"ok":false, "code":"limit"}
			quality += 1
	else:
		return {"ok":false, "code":"operation"}
	var code := "ok"
	if tickets > int(f.aptitude_tickets): code = "tickets"
	if stones > int(f.promotion_stones): code = "stones"
	return {"ok":code == "ok", "code":code, "tickets":tickets, "stones":stones,
		"quality":quality, "cap":Aptitude.cap(quality), "revision":revision}


## 每次成功生成待选递增一次序号，防止旧选择误操作同一英雄的下一轮。
static func transact(f: Dictionary, uid: String, operation: String, locks: Array, revision: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var offer := quote(f, uid, operation, locks, revision)
	if not offer.ok: return offer
	var d: Dictionary = f.members[uid]
	var result: Dictionary
	if operation == "keep" or operation == "accept":
		result = resolve(d, operation == "accept")
	else:
		var roller := rng if rng != null else RandomNumberGenerator.new()
		var source := d
		if operation == "retry":
			source = d.duplicate(true)
			source.aptitude_pending = {}
			operation = KIND_MANUAL
		result = begin_with_rng(source, operation, locks, int(f.aptitude_tickets), TICKET_COSTS, roller)
	if not result.ok: return {"ok":false, "code":result.error}
	f.aptitude_tickets -= int(offer.tickets)
	f.promotion_stones -= int(offer.stones)
	d.promotion_spent += int(offer.stones)
	for key in ["quality", "aptitude", "aptitude_pending"]:
		d[key] = result.member[key]
	if not d.aptitude_pending.is_empty(): d.aptitude_revision += 1
	offer.revision = int(d.aptitude_revision)
	return offer


static func begin_with_rng(member: Dictionary, kind: String, locks: Array, balance: int, costs: Array, rng: RandomNumberGenerator) -> Dictionary:
	return begin(member, kind, locks, balance, costs, Aptitude.roll.bind(rng))


static func begin(
	member: Dictionary,
	kind: String,
	locks: Array,
	balance: int,
	costs: Array,
	roller: Callable
) -> Dictionary:
	var fallback := member.duplicate(true)
	if kind != KIND_MANUAL and kind != KIND_PROMOTION:
		return _result(false, fallback, 0, "invalid_kind")
	if member.has("aptitude_pending"):
		var raw_pending: Variant = member["aptitude_pending"]
		if typeof(raw_pending) != TYPE_DICTIONARY:
			return _result(false, fallback, 0, "invalid_pending")
		if not (raw_pending as Dictionary).is_empty():
			return _result(false, fallback, 0, "pending_exists")

	var quality_res := _parse_quality(member, true)
	if not bool(quality_res.ok):
		return _result(false, fallback, 0, String(quality_res.error))
	var quality := int(quality_res.value)
	var current_cap := Aptitude.cap(quality)

	var apt_res := _parse_aptitude(member.get("aptitude"), current_cap, "invalid_aptitude", true)
	if not bool(apt_res.ok):
		return _result(false, fallback, 0, String(apt_res.error))
	var current_apt: Dictionary = apt_res.value

	var clean_locks := []
	var target_quality := quality
	var price := 0

	if kind == KIND_MANUAL:
		var locks_res := _parse_locks(locks)
		if not bool(locks_res.ok):
			return _result(false, fallback, 0, String(locks_res.error))
		clean_locks = locks_res.value

		var costs_res := _parse_costs(costs)
		if not bool(costs_res.ok):
			return _result(false, fallback, 0, String(costs_res.error))
		var clean_costs: Array[int] = costs_res.value
		price = clean_costs[clean_locks.size()]
		if balance < price:
			return _result(false, fallback, 0, "insufficient_balance")
	else:
		if not locks.is_empty():
			return _result(false, fallback, 0, "promotion_forbids_locks")
		if quality >= MAX_QUALITY:
			return _result(false, fallback, 0, "max_quality")
		target_quality = quality + 1

	if not roller.is_valid():
		return _result(false, fallback, 0, "invalid_roller")

	var target_cap := Aptitude.cap(target_quality)
	var rolled: Variant = roller.call(target_quality)
	var cand_res := _parse_aptitude(rolled, target_cap, "invalid_candidate", false)
	if not bool(cand_res.ok):
		return _result(false, fallback, 0, String(cand_res.error))
	var candidate: Dictionary = cand_res.value

	if kind == KIND_MANUAL:
		for key_variant: Variant in clean_locks:
			var key := String(key_variant)
			candidate[key] = int(current_apt[key])

	var out_member := member.duplicate(true)
	out_member["quality"] = target_quality
	out_member["aptitude"] = current_apt.duplicate(true)
	out_member["aptitude_pending"] = {
		"kind": kind,
		"candidate": candidate,
		"locks": clean_locks.duplicate(true),
	}
	return _result(true, out_member, price, "")


static func resolve(member: Dictionary, use_new: bool) -> Dictionary:
	var fallback := member.duplicate(true)
	if not member.has("aptitude_pending"):
		return _result(false, fallback, 0, "no_pending")
	var raw_pending: Variant = member["aptitude_pending"]
	if typeof(raw_pending) != TYPE_DICTIONARY:
		return _result(false, fallback, 0, "invalid_pending")
	var pending := raw_pending as Dictionary
	if pending.is_empty():
		return _result(false, fallback, 0, "no_pending")
	if pending.size() != 3 or not pending.has("kind") or not pending.has("candidate") or not pending.has("locks"):
		return _result(false, fallback, 0, "invalid_pending")

	var raw_kind: Variant = pending["kind"]
	if typeof(raw_kind) != TYPE_STRING:
		return _result(false, fallback, 0, "invalid_pending")
	var kind := String(raw_kind)
	if kind != KIND_MANUAL and kind != KIND_PROMOTION:
		return _result(false, fallback, 0, "invalid_pending")

	var quality_res := _parse_quality(member, true)
	if not bool(quality_res.ok):
		return _result(false, fallback, 0, String(quality_res.error))
	var quality := int(quality_res.value)

	var raw_locks: Variant = pending["locks"]
	if typeof(raw_locks) != TYPE_ARRAY:
		return _result(false, fallback, 0, "invalid_pending")
	var locks_res := _parse_locks(raw_locks as Array)
	if not bool(locks_res.ok):
		return _result(false, fallback, 0, "invalid_pending")
	var clean_locks: Array = locks_res.value

	var current_cap := Aptitude.cap(quality)
	if kind == KIND_PROMOTION:
		if not clean_locks.is_empty() or quality < 1:
			return _result(false, fallback, 0, "invalid_pending")
		current_cap = Aptitude.cap(quality - 1)

	var apt_res := _parse_aptitude(member.get("aptitude"), current_cap, "invalid_aptitude", true)
	if not bool(apt_res.ok):
		return _result(false, fallback, 0, String(apt_res.error))
	var current_apt: Dictionary = apt_res.value

	var cand_res := _parse_aptitude(pending["candidate"], Aptitude.cap(quality), "invalid_pending", true)
	if not bool(cand_res.ok):
		return _result(false, fallback, 0, String(cand_res.error))
	var candidate: Dictionary = cand_res.value

	if kind == KIND_MANUAL:
		for key_variant: Variant in clean_locks:
			var key := String(key_variant)
			if int(candidate[key]) != int(current_apt[key]):
				return _result(false, fallback, 0, "invalid_pending")

	var out_member := member.duplicate(true)
	out_member["quality"] = quality
	out_member["aptitude"] = candidate.duplicate(true) if use_new else current_apt.duplicate(true)
	out_member["aptitude_pending"] = {}
	return _result(true, out_member, 0, "")


static func _to_exact_int(raw: Variant, allow_json_float: bool) -> Dictionary:
	var t := typeof(raw)
	if t == TYPE_INT:
		return {"ok": true, "value": int(raw)}
	if allow_json_float and t == TYPE_FLOAT:
		var fv := float(raw)
		if is_finite(fv) and floor(fv) == fv:
			return {"ok": true, "value": int(fv)}
	return {"ok": false, "value": 0}


static func _parse_quality(member: Dictionary, allow_json_float: bool) -> Dictionary:
	if not member.has("quality"):
		return {"ok": true, "value": 0, "error": ""}
	var iv := _to_exact_int(member["quality"], allow_json_float)
	if not bool(iv.ok):
		return {"ok": false, "value": 0, "error": "invalid_quality"}
	var q := int(iv.value)
	if q < 0 or q > MAX_QUALITY:
		return {"ok": false, "value": 0, "error": "invalid_quality"}
	return {"ok": true, "value": q, "error": ""}


static func _parse_aptitude(raw: Variant, cap: int, err: String, allow_json_float: bool) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "value": {}, "error": err}
	var d := raw as Dictionary
	if d.size() != STAT_KEYS.size():
		return {"ok": false, "value": {}, "error": err}
	var clean := {}
	for key: String in STAT_KEYS:
		if not d.has(key):
			return {"ok": false, "value": {}, "error": err}
		var parsed := _to_exact_int(d[key], allow_json_float)
		if not bool(parsed.ok):
			return {"ok": false, "value": {}, "error": err}
		var iv := int(parsed.value)
		if iv < 1 or iv > cap:
			return {"ok": false, "value": {}, "error": err}
		clean[key] = iv
	return {"ok": true, "value": clean, "error": ""}


static func _parse_locks(locks: Array) -> Dictionary:
	if locks.size() > MAX_LOCKS:
		return {"ok": false, "value": [], "error": "too_many_locks"}
	var seen := {}
	var clean := []
	for item: Variant in locks:
		if typeof(item) != TYPE_STRING:
			return {"ok": false, "value": [], "error": "invalid_lock_key"}
		var key := String(item)
		if not STAT_KEYS.has(key):
			return {"ok": false, "value": [], "error": "invalid_lock_key"}
		if seen.has(key):
			return {"ok": false, "value": [], "error": "duplicate_lock"}
		seen[key] = true
		clean.append(key)
	return {"ok": true, "value": clean, "error": ""}


static func _parse_costs(costs: Array) -> Dictionary:
	if costs.size() != 3:
		return {"ok": false, "value": [] as Array[int], "error": "invalid_costs"}
	var clean: Array[int] = []
	for item: Variant in costs:
		if typeof(item) != TYPE_INT:
			return {"ok": false, "value": [] as Array[int], "error": "invalid_costs"}
		var v := int(item)
		if v <= 0:
			return {"ok": false, "value": [] as Array[int], "error": "invalid_costs"}
		clean.append(v)
	if clean[0] >= clean[1] or clean[1] >= clean[2]:
		return {"ok": false, "value": [] as Array[int], "error": "invalid_costs"}
	return {"ok": true, "value": clean, "error": ""}


static func _result(ok: bool, member: Dictionary, spent: int, error: String) -> Dictionary:
	return {
		"ok": ok,
		"member": member,
		"spent": spent,
		"error": error,
	}
