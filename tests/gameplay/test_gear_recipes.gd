extends SceneTree
## Standalone price, license, item patch and exchange regressions without live saves.
const Rules = preload("res://scripts/models/roster/equipment_rules.gd")
const Plans = preload("res://scripts/models/workshop/gear_blueprints.gd")
const Recipes = preload("res://scripts/models/workshop/gear_recipes.gd")
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	_prices()
	_licenses()
	_exchange()
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _prices() -> void:
	check(Rules.standard_cost("weapon", 3, 0) == {"gold":150, "material":24, "purple":10, "gold_mat":0}, "purple base")
	check(Rules.refund("weapon", 3, 0).material * 2 == 44, "round individual pieces")
	check(Rules.refund("weapon", 4, 0) == {"gold":180, "material":27, "purple":0, "gold_mat":1}, "gold refund")
	check(Rules.standard_cost("armor", 0, 11).is_empty(), "invalid rank")
	var raw := {"weapon": 7200, "armor": 3600, "trinket": 1200}
	for slot: String in raw:
		var cap := Rules.cumulative(slot, 4, 10)
		check(cap.gold == 90000 and cap.material == raw[slot], "gold item budget " + slot)
		check(Rules.refund(slot, 4, 10).gold == 81180, "gold refund includes base price " + slot)
	for slot: String in Rules.SLOTS:
		for q in range(5):
			var paid := Rules.standard_cost(slot, q, 0)
			check(Rules.craft_cost(slot, q) == ({} if q == 4 else paid), "craft gate")
			for rank in range(11):
				var returned := Rules.refund(slot, q, rank)
				check(paid == Rules.standard_cost(slot, q, rank), "cumulative charges")
				for key: String in returned:
					check(returned[key] == ceili(0.9 * paid[key]) and returned[key] <= paid[key], "refund bound")
				var delta := Rules.enhance_cost(slot, q, rank)
				check(delta.is_empty() == (rank == 10), "rank cap")
				for key: String in delta:
					check(delta[key] >= 0, "nonnegative increase")
					paid[key] += delta[key]


func _context() -> Dictionary:
	return {"revision": 7, "unlocked": true, "jobs": ["cleric"],
		"equipment": {"wallet": {"gold_mat": 8}, "blueprints": {}, "free_used": false}}


func _licenses() -> void:
	var ids := {}
	for series: String in ["hp", "atk", "armor", "normal", "skill", "received"]:
		for grade: String in ["normal", "purple", "gold"]:
			var ctx := _context()
			var learn := {"action":"learn", "choice_id":series, "tier":grade}
			var before := ctx.duplicate(true)
			var result := Recipes.plan_recipe(learn, ctx)
			check(result.ok and result.changes.free == (grade == "normal") and ctx == before, "independent license")
			if not result.ok:
				continue
			var id: String = result.changes.blueprint
			ids[id] = true
			ctx.equipment.blueprints[id] = true
			ctx.equipment.free_used = result.changes.free
			check(not Recipes.plan_recipe(learn, ctx).ok, "duplicate license")
			for q in range(5):
				var allowed := (grade == "normal" and q < 3) or (grade == "purple" and q == 3) or (grade == "gold" and q == 4)
				var craft := {"action":"craft", "choice_id":series, "slot":"weapon", "job":"cleric", "q":q}
				var made := Recipes.plan_recipe(craft, ctx)
				check(made.ok == (allowed and q != 4), "craft permission " + id)
				if made.ok:
					check(made.changes.item.affix == {} and made.changes.item.enhance == 0, "fresh item")
					check(made.cost.get("purple", 0) == (10 if q == 3 else 0), "purple charge")
				var other := "hp" if series == "atk" else "atk"
				craft.choice_id = other
				check(not Recipes.plan_recipe(craft, ctx).ok, "series isolated")
				ctx.item = {"slot":"armor", "series":other, "q":q, "enhance":8, "locked":true, "affix":{"kind":"hp","bp":110}}
				before = ctx.duplicate(true)
				var change := {"action":"change", "choice_id":series, "q":0}
				var changed := Recipes.plan_recipe(change, ctx)
				check(changed.ok == allowed and ctx == before, "use original quality")
				if allowed:
					check(changed.changes == {"patch":{"series":series}}, "preserve all other fields")
					check(changed.cost.keys() == ["purple"] and changed.cost.purple > 0, "no gold material")
				check(not Recipes.plan_recipe({"action":"refund"}, ctx).ok, "locked item")
	check(ids.size() == 18, "unique IDs")
	var state := _context()
	state.equipment.blueprints.atk_normal = true
	check(not Plans.valid_state(state.equipment), "missing first use")
	state.equipment.free_used = true
	var next := {"action":"learn", "choice_id":"hp", "tier":"normal"}
	check(Recipes.plan_recipe(next, state).cost == {"iron":6,"hide":3,"dust":1}, "second license charged")
	next.expected_revision = 6
	check(not Recipes.plan_recipe(next, state).ok, "stale")


func _exchange() -> void:
	var ctx := _context()
	var request := {"action":"exchange", "quick":true}
	var plan := Recipes.plan_recipe(request, ctx)
	check(plan.cost == {"gold_mat":2} and plan.gain == {"purple":20} and not plan.changes.warn, "surplus only")
	ctx.equipment.blueprints.hp_gold = true
	check(Plans.reserve(ctx.equipment) == 5, "remaining gold licenses")
	ctx.equipment.wallet.gold_mat = 5
	check(not Recipes.plan_recipe(request, ctx).ok, "no surplus")
	request = {"action":"exchange", "count":1}
	check(Recipes.plan_recipe(request, ctx).changes.warn, "spending reserve")
	request.count = 9223372036854775807
	ctx.equipment.wallet.gold_mat = request.count
	check(not Recipes.plan_recipe(request, ctx).ok, "overflow")
	request.count = -1
	check(not Recipes.plan_recipe(request, ctx).ok, "no reverse")
