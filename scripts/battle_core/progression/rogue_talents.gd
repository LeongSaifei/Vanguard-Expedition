extends RefCounted
## Aggregate once per wave. Secondary damage never dispatches a second modifier set.
const DATA = preload("res://data/progression/rogue_skills.json")


static func compile_slots(effects: Array) -> Dictionary:
	var out := {}
	for effect: Dictionary in effects:
		var slot := str(effect.get("slot", ""))
		if slot == "passive": slot = "tech"
		if not out.has(slot): out[slot] = {}
		var mods: Dictionary = out[slot]
		mods[effect.kind] = float(mods.get(effect.kind, 0)) + float(effect.value)
	return out


static func for_hit(unit: Dictionary, entry: Dictionary) -> Dictionary:
	var slot := str(entry.kind)
	if slot in ["arrow", "melee", "fireball"]: slot = "basic"
	if entry.get("stance_counter", false): slot = "tech"
	return unit.rogue_mods.get(slot, {})


static func factor(core: RefCounted, u: Dictionary, v: Dictionary, mods: Dictionary) -> float:
	var bonus := float(mods.get("power", 0))
	if core.ratio(v) < 0.5: bonus += float(mods.get("execute", 0))
	if core.ratio(u) < 0.5: bonus += float(mods.get("desperate", 0))
	if mods.has("crowd") and not core.neighbors(v, 1).is_empty(): bonus += mods.crowd
	return 1.0 + bonus / 100.0


static func follow(core: RefCounted, u: Dictionary, v: Dictionary, entry: Dictionary, dealt: float) -> void:
	var mods := for_hit(u, entry)
	if mods.is_empty(): return
	var kind := "basic_splash" if entry.kind in ["arrow", "melee", "fireball"] else "splash"
	if mods.has("drain") and dealt > 0: core.heal(u, u, dealt * mods.drain / 100, false, "lifesteal", true)
	if mods.has("guard"): core.shield(u, u, u.damage * mods.guard / 100, 3, "talent_" + entry.kind)
	if mods.has("haste"): core.tag(u, "haste", 3, mods.haste / 100)
	if mods.has("slow"): core.tag(v, "slow", 2, mods.slow / 100)
	# Never shorten or weaken a combo breach already applied by the root skill.
	if mods.has("expose") and float(core.get_tag(v, "breach", 0)) <= mods.expose:
		core.tag(v, "breach", 3, mods.expose)
	if mods.has("bleed"):
		for second in [1, 2]: core.later(u, v, second, "bleed", mods.bleed)
	if mods.has("echo"): core.strike(u, v, mods.echo, kind)
	if mods.has("sweep"):
		for enemy in core.neighbors(v, 2): core.strike(u, enemy, mods.sweep, kind)
	if mods.has("flurry"):
		for i in 2: core.strike(u, v, mods.flurry, kind)
	if mods.has("nova"):
		for enemy in [v] + core.neighbors(v, 3): core.strike(u, enemy, mods.nova, kind)
