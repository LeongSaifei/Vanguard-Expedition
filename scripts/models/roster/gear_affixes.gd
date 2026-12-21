extends RefCounted
## Deterministic candidate enumeration. The transaction owns sampling and identity.

const Sets = preload("res://scripts/models/roster/gear_sets.gd")


static func stone_cost(refine: bool) -> int:
	return int(Sets.book.stone.refine if refine else Sets.book.stone.normal)


static func roll_options(q: int, kind: String = "") -> Array:
	var options := []
	if q < 2 or q > 4:
		return options
	for key in Sets.KINDS:
		if not kind.is_empty() and kind != key:
			continue
		var minimum := int(Sets.book.effects[key].min_bp[q - 2])
		for step in range(10):
			options.append({"kind": key, "bp": minimum + step * 10})
	return options


static func valid(q: int, affix: Variant) -> bool:
	if q < 0 or q > 4 or not affix is Dictionary:
		return false
	if affix.is_empty():
		return true
	if q < 2 or affix.size() != 2 or not affix.get("kind") in Sets.KINDS:
		return false
	if not affix.get("bp") is int:
		return false
	var delta := int(affix.bp) - int(Sets.book.effects[affix.kind].min_bp[q - 2])
	return delta >= 0 and delta <= 90 and delta % 10 == 0


static func plan(item: Dictionary, refine: bool, index: int) -> Dictionary:
	var q := int(item.get("q", -1))
	if not valid(q, item.get("affix")) or (refine and item.affix.is_empty()):
		return {}
	var options := roll_options(q, item.affix.kind if refine else "")
	if index < 0 or index >= options.size():
		return {}
	return {"old": item.affix.duplicate(), "new": options[index], "refine": refine}


static func choose(item: Dictionary, pending: Dictionary, take_new: bool) -> Dictionary:
	var q := int(item.get("q", -1))
	if not pending.get("refine") is bool or not valid(q, pending.get("old")):
		return {}
	if pending.old != item.get("affix") or not valid(q, pending.get("new")):
		return {}
	if pending.new.is_empty() or (pending.refine and pending.old.get("kind") != pending.new.kind):
		return {}
	var result := item.duplicate(true)
	if take_new:
		result.affix = pending.new.duplicate()
	return result


static func aggregate(items: Array) -> Dictionary:
	var result := Sets.zero()
	for item in items:
		var affix: Dictionary = item.get("affix", {})
		if not affix.is_empty():
			result[affix.kind] += int(affix.bp)
	return result
