extends RefCounted
## Per-wave monster casts. V2 owns movement, normal attacks, damage and victory.
## The runtime only receives numeric profiles and ability IDs, never art or save data.
const ABILITIES := [
	"infiltrator", "scout", "void_mage", "colossus", "fungal_giant",
	"divider", "bomber", "shaman", "steam_goliath", "basilisk",
	"sawblade_scamp", "clockwork_sniper", "tesla_core", "clockwork_king", "rift_colossus",
	"drowned_captain", "deepsea_hunter", "siren", "crab_brute", "hydra",
	"mire_fiend", "krakenspawn", "tide_caller", "barnacle_golem", "bog_hag",
	"rift_stalker", "trickster", "cosmic_weaver", "void_behemoth", "astral_devourer",
	"bone_reaper", "blade_caller", "wraith", "grave_digger", "banshee",
	"void_larva", "angler_cultist", "lich", "abomination", "dread_knight",
	"hellhound", "fire_imp", "flame_dancer", "flame_automaton", "magma_colossus",
	"gear_prowler", "abyss_tentacle", "shield_drone", "brimstone_demon", "pit_lord",
]
const NORMAL_WINDUP := 36
const BOSS_WINDUP := 72
const HZ := 60

var _combat: RefCounted
var _terrain: RefCounted
var _pending: Array = []
var _race_ability: String


func _init(combat: RefCounted, terrain: RefCounted, race_ability: String = "") -> void:
	_race_ability = race_ability
	_combat = combat
	_terrain = terrain


## A frontliner can enable windup, but cannot extend primary targeting or lines.
## Explicit secondary effects (splash, jumps and hooks) use their own radii.
func _targets(actor: Dictionary) -> Array:
	return _combat.near(actor, false, maxf(1.55, actor.range + 0.65))


func step(units: Array, tick: int, hits: Array) -> void:
	for actor: Dictionary in units:
		if not actor.has("ability") or actor.hp <= 0:
			continue
		if not actor.has("skill_due"):
			actor.skill_due = roundi(actor.first * HZ)
		if tick < actor.skill_due and not actor.has("skill_start"):
			continue
		var windup := BOSS_WINDUP if actor.is_boss else NORMAL_WINDUP
		var blocked: bool = _combat.constrained(actor) or _combat.get_tag(actor, "silence", false)
		if not actor.has("skill_start"):
			if blocked or _targets(actor).is_empty():
				continue
			actor.skill_start = tick
			actor.skill_due = tick + windup
			continue
		# A short stun during the windup cancels even if it ends before release.
		if not blocked and tick < actor.skill_due:
			continue
		actor.skill_due = int(actor.skill_start) + roundi(actor.cooldown * HZ)
		actor.erase("skill_start")
		if blocked:
			continue
		var foes: Array = _targets(actor)
		if not foes.is_empty():
			actor.skill_casts = int(actor.get("skill_casts", 0)) + 1
			_cast(actor, foes)
	hits.append_array(_pending)
	_pending.clear()


func snapshot(actor: Dictionary, unit: Dictionary, tick: int) -> void:
	unit.skill_casts = int(actor.get("skill_casts", 0))
	if actor.has("skill_start"):
		var length: int = actor.skill_due - actor.skill_start
		unit.skill_charge = clampf(float(tick - actor.skill_start) / length, 0.0, 1.0)


func deflects_arrow(target: Dictionary) -> bool:
	return _combat.get_tag(target, "deflect", false)


func _hit(u: Dictionary, v: Dictionary, pct: float) -> void:
	_pending.append({"source_id": u.id, "target_id": v.id, "amount": u.damage * pct / 100.0, "position": v.position, "kind": "enemy_skill"})


func _area(v: Dictionary, r: float, lim: int) -> Array:
	return _combat.near(v, true, r).slice(0, lim)


func _line(u: Dictionary, v: Dictionary, others: Array, half_width: float) -> Array:
	var dir: Vector2 = u.position.direction_to(v.position)
	var out := []
	for x in others:
		var rel: Vector2 = x.position - u.position
		if absf(rel.cross(dir)) <= half_width and rel.dot(dir) >= 0:
			out.append(x)
	return out.slice(0, 3)


## Never cross a wall, land on a fixed tile or displace a stationary unit.
func _shift(v: Dictionary, toward: Dictionary, meters: float) -> void:
	var vec: Vector2 = v.position.direction_to(toward.position)
	for scale in [1.0, 0.75, 0.5, 0.25]:
		var to: Vector2 = v.position + vec*(meters * scale)
		if meters > 0.0 and to.distance_to(v.position) > v.position.distance_to(toward.position) - 0.65:
			continue
		if _terrain.segment_clear(v.position, to) and _combat.reposition(v, to):
			return


func _shield(u: Dictionary, v: Dictionary, fraction: float, sec: float) -> void:
	_combat.shield(u, v, fraction * v.max_hp, sec, "monster")


## The first occupied post in distance order. Empty posts draw no fire.
func _posted(foes: Array, fallback: Dictionary = {}) -> Dictionary:
	for target: Dictionary in foes:
		if target.get("fixed", false):
			return target
	return foes.back() if fallback.is_empty() else fallback


func _hook_target(u: Dictionary, fallback: Dictionary, signature: bool) -> Dictionary:
	var candidates: Array = _combat.near(u, false, 3.5)
	if candidates.is_empty():
		return fallback
	if not signature:
		if _race_ability != "legacy":
			for i in range(candidates.size() - 1, -1, -1):
				if not candidates[i].get("fixed", false):
					return candidates[i]
		return candidates.back()
	var isolated: Dictionary = candidates[0]
	for target: Dictionary in candidates:
		if _area(target, 1.45, 5).size() < _area(isolated, 1.45, 5).size():
			isolated = target
	return isolated


## Prefer a vulnerable target without giving a melee cast extra range.
func _contact(u: Dictionary, foes: Array, priority: String) -> Dictionary:
	var pick: Dictionary = foes[0]
	if _race_ability == "legacy":
		return pick
	for x: Dictionary in foes:
		if _combat.dist(u, x) > maxf(1.55, u.range + 0.65):
			break
		match priority:
			"injured":
				if _combat.ratio(x) < _combat.ratio(pick):
					pick = x
			"shield":
				if _combat.shield_total(x) > 0:
					return x
			"intact":
				if _combat.get_tag(x, "breach", 0) <= 0:
					return x
			_:
				if _combat.get_tag(x, priority, 0) > 0:
					return x
	return pick


func _stronger(a: Dictionary, b: Dictionary) -> bool:
	if a.damage == b.damage:
		return String(a.id) < String(b.id)
	return a.damage > b.damage


func _best_lane(u: Dictionary, foes: Array, width: float) -> Array:
	var lane: Array = []
	for aim: Dictionary in foes:
		var next := _line(u, aim, foes, width)
		if next.size() > lane.size():
			lane = next
			if lane.size() == 3:
				break
	return lane


func _shield_target(u: Dictionary, allies: Array, foes: Array) -> Dictionary:
	for ally: Dictionary in allies:
		for hero: Dictionary in foes:
			if hero.class_id == "archer" and hero.get("target_id") == ally.id:
				return ally
	return allies[0] if not allies.is_empty() else u


## Select on release. Ties keep the original distance and stable unit ordering.
func _cast(u: Dictionary, foes: Array) -> void:
	var cc := _combat
	var near: Dictionary = foes[0]
	var far: Dictionary = foes.back()
	var low: Dictionary = near
	var close: Dictionary = near
	var strong: Dictionary = near
	var group: Dictionary = near
	var max_count := 0
	var min_count := foes.size() + 1
	for x: Dictionary in foes:
		if cc.ratio(x) < cc.ratio(low):
			low = x
		if x.damage > strong.damage:
			strong = x
		var count := _area(x, 1.45, 5).size()
		if count > max_count or (count == max_count and u.ability == "void_mage" and x.damage > group.damage):
			group = x
			max_count = count
		if count < min_count or (count == min_count and u.ability == "rift_stalker"):
			close = x
			min_count = count
	var allies: Array = cc.allies(u).filter(func(a: Dictionary) -> bool: return a.id != u.id)
	var late: bool = cc.ratio(u) <= 0.5
	var signature: bool = u.ability == _race_ability
	match u.ability:
		"infiltrator":
			_hit(u, near, 135 if _area(near, 1.45, 2).size() == 1 else 65)
		"scout":
			var prey := _contact(u, foes, "injured")
			_hit(u, prey, 130 if cc.ratio(prey) < 0.7 else 75)
		"void_mage":
			for x in _area(group, 1.45, 3):
				_hit(u, x, 105)
		"colossus":
			var nearby: Array = cc.near(u, false, 1.65)
			nearby.sort_custom(_stronger)
			for x in nearby.slice(0, 2):
				_hit(u, x, 125)
				cc.tag(x, "slow", 2, 0.2)
		"fungal_giant":
			for x in _area(group, 1.45, 3):
				_hit(u, x, 110)
				if late:
					cc.tag(x, "slow", 3, 0.25)
		"divider":
			if not u.has("split") and late:
				u.split = true
				_shield(u, u, 0.18, 3)
				for x in foes.slice(0, 2):
					_hit(u, x, 105)
			else:
				_hit(u, near, 85)
		"bomber":
			var aim := _posted(foes) if signature else far
			for x in _area(aim, 1.55, 3):
				_hit(u, x, 120 if x.id == aim.id else 85)
		"shaman":
			var aim := near
			for x: Dictionary in foes:
				if x.armor > aim.armor:
					aim = x
			for x in _area(aim, 1.35, 2):
				_hit(u, x, 90)
				cc.tag(x, "chill", 3, 0.4)
				cc.tag(x, "breach", 3, 10)
		"steam_goliath":
			var aim := _contact(u, foes, "shield")
			_hit(u, aim, 130)
			_shift(aim, u, -1.4)
		"basilisk":
			var lane := _line(u, near, foes, 0.68)
			for x in lane:
				_hit(u, x, 105)
				if x.id == near.id or late:
					cc.control(x, "stun", 1.25)
		"sawblade_scamp":
			var aim := _contact(u, foes, "shield")
			for j in 3:
				_hit(u, aim, 52)
		"clockwork_sniper":
			var lane := _line(u, strong if signature else far, foes, 0.6)
			if not lane.is_empty():
				_hit(u, lane[0], 185)
		"tesla_core":
			_hit(u, near, 105)
			var struck := [near.id]
			var next: Dictionary = near
			for rate in [85, 65]:
				var more: Array = _area(next, 1.8, 5).filter(func(x: Dictionary) -> bool: return not x.id in struck)
				if more.is_empty():
					break
				more.sort_custom(_stronger)
				next = more[0]
				struck.append(next.id)
				_hit(u, next, rate)
		"clockwork_king":
			var center: Dictionary = allies[0] if not allies.is_empty() else u
			for a in cc.near(center, true, 3.5):
				cc.tag(a, "haste", 3, 0.25)
		"rift_colossus":
			for x in _line(u, near, foes, 0.8):
				_hit(u, x, 140)
				cc.tag(x, "breach", 3, 12)
			if late:
				for x in _line(u, _posted(foes) if signature else far, foes, 0.55):
					_hit(u, x, 70)
		"drowned_captain":
			var hook := _hook_target(u, near, signature)
			_hit(u, hook, 95)
			_shift(hook, u, 1.5)
		"deepsea_hunter":
			var aim := _contact(u, foes, "intact")
			_hit(u, aim, 135)
			cc.tag(aim, "breach", 3.5, 16)
		"siren":
			var aim := far if signature else strong
			if not signature and _race_ability != "legacy" and cc.get_tag(aim, "silence", false):
				var free := foes.filter(func(x: Dictionary) -> bool: return not cc.get_tag(x, "silence", false))
				free.sort_custom(_stronger)
				if not free.is_empty():
					aim = free[0]
			_hit(u, aim, 80)
			cc.control(aim, "silence", 1.8)
		"crab_brute":
			var aim := _contact(u, foes, "breach")
			_hit(u, aim, 105)
			if cc.get_tag(aim, "breach", 0) > 0:
				cc.control(aim, "stun", 1.1)
			else:
				cc.tag(aim, "slow", 2, 0.2)
		"hydra":
			var heads: Array = cc.near(group, true).filter(func(x: Dictionary) -> bool: return x in foes) if signature else foes
			if late and not signature and _race_ability != "legacy" and foes.size() > 3:
				heads = [near, far, strong if strong.id != near.id and strong.id != far.id else foes[1]]
			for x in heads.slice(0, 3):
				_hit(u, x, 90)
				if late:
					for a in _area(x, 1.25, 3):
						if a.id != x.id:
							_hit(u, a, 40)
		"mire_fiend":
			var aim := _contact(u, foes, "chill")
			var muddy: bool = cc.get_tag(aim, "chill", 0) > 0
			_hit(u, aim, 165 if muddy else 95)
			cc.tag(aim, "chill", 3, 0.35)
		"krakenspawn":
			var aim := near if signature else strong
			_hit(u, aim, 85)
			cc.tag(aim, "slow", 3, 0.28)
			cc.tag(aim, "chill", 2, 0.45)
		"tide_caller":
			var lane := _best_lane(u, foes, 1) if not signature and _race_ability != "legacy" else _line(u, far if signature else near, foes, 1)
			for x in lane:
				_hit(u, x, 110)
				cc.tag(x, "chill", 3, 0.35)
		"barnacle_golem":
			var guard := u
			if _race_ability != "legacy" and not signature and not allies.is_empty() and cc.ratio(allies[0]) < cc.ratio(u):
				guard = allies[0]
			_shield(u, guard, 0.1, 3)
			_hit(u, strong if signature else far, 95)
		"bog_hag":
			for x in _area(group, 1.45, 3):
				_hit(u, x, 125)
				if late:
					cc.tag(x, "breach", 4, 18)
			if late and not allies.is_empty():
				_shield(u, allies[0], 0.12, 3)

		"rift_stalker":
			var before: Vector2 = u.position
			var aim := low if signature else close
			_shift(u, aim, 2.5)
			_hit(u, aim, 145 if u.position != before else 80)
		"trickster":
			if not allies.is_empty():
				var guard: Dictionary = allies[0]
				if signature:
					for ally: Dictionary in allies:
						if ally.get("ability") == "rift_stalker":
							guard = ally
							break
				_shield(u, guard, 0.18, 2.5)
			else:
				_shield(u, u, 0.18, 2.5)
			_hit(u, near, 85)
		"cosmic_weaver":
			var center := _posted(foes, group)
			for x in _area(center, 2.4, 4):
				_hit(u, x, 90)
				if x.id != center.id:
					_shift(x, center, 1.25)
		"void_behemoth":
			var prey: Array = cc.near(u, false, 1.8).slice(0, 3)
			for x in prey:
				_hit(u, x, 95)
			if prey.size() >= 2:
				_shield(u, u, 0.14, 3)
		"astral_devourer":
			var ranged: Array = foes.filter(func(x: Dictionary) -> bool: return cc.dist(u, x) > 2.6)
			if not ranged.is_empty():
				ranged.sort_custom(_stronger)
				for x in ranged.slice(0, 2 if late else 1):
					_hit(u, x, 155)
			else:
				_hit(u, near, 80)
		"bone_reaper":
			for x in cc.near(u, false, 1.65).slice(0, 3):
				for j in 4:
					_hit(u, x, 32)
		"blade_caller":
			_hit(u, low, 135)
			for x in _area(low, 1.55, 3):
				if x.id != low.id:
					_hit(u, x, 65)
		"wraith":
			var aim := group if signature else near
			_hit(u, aim, 100)
			for x in _area(aim, 1.55, 3):
				cc.control(x, "silence", 1.5)
		"grave_digger":
			if not allies.is_empty():
				_hit(u, far, 75)
				_shield(u, allies[0], 0.22, 3)
				cc.tag(allies[0], "haste", 3, 0.20)
			else:
				_hit(u, near, 110)
		"banshee":
			for x in _area(group, 1.45, 3):
				_hit(u, x, 105)
				cc.control(x, "silence", 2.1 if late else 1.2)
			if late:
				_hit(u, strong, 65)
		"void_larva":
			var aim := _contact(u, foes, "breach")
			_hit(u, aim, 155 if cc.get_tag(aim, "breach", 0) > 0 else 90)
			cc.tag(aim, "breach", 4, 15)
		"angler_cultist":
			var aim := close
			var best := foes.size() + 1
			for x: Dictionary in foes:
				if x.get("fixed", false):
					continue
				var count := _area(x, 1.45, 5).size()
				if count < best:
					best = count
					aim = x
			_hit(u, aim, 105)
			_shift(aim, u, 1.45)
			cc.tag(aim, "slow", 3, 0.2)
		"lich":
			var aim := group
			for x: Dictionary in foes:
				if cc.get_tag(x, "slow", 0) > 0:
					aim = x
					break
			for x in _area(aim, 1.45, 3):
				if cc.get_tag(x, "slow", 0) > 0:
					cc.control(x, "stun", 1.25)
				_hit(u, x, 105)
				cc.tag(x, "slow", 3, 0.22)
		"abomination":
			var lane := _line(u, far, foes, 0.65)
			if not lane.is_empty():
				_hit(u, lane[0], 110)
				_shift(lane[0], u, 2.2)
				cc.tag(lane[0], "breach", 3.5, 12)
		"dread_knight":
			var aim := _contact(u, foes, "injured")
			_hit(u, aim, 165)
			if cc.ratio(aim) < 0.55:
				_shield(u, u, 0.065, 3)
			if late:
				var lane := _line(u, aim, foes, 0.7)
				for x in lane:
					if x.id != aim.id:
						_hit(u, x, 95)
		"hellhound":
			for x in _best_lane(u, cc.near(u, false, 2.8), 0.72):
				_hit(u, x, 115)
		"fire_imp":
			for x in foes.slice(0, 3):
				_hit(u, x, 90 if x.id == near.id else 65)
		"flame_dancer":
			_hit(u, far, 110)
			_shift(far, u, 1.8)
		"flame_automaton":
			var targets: Array = cc.near(u, false, 2.2)
			var chilled := targets.filter(func(x: Dictionary) -> bool: return cc.get_tag(x, "chill", 0) > 0)
			for x in (chilled + targets.filter(func(v: Dictionary) -> bool: return not chilled.has(v))).slice(0, 3):
				_hit(u, x, 145)
		"magma_colossus":
			for x in cc.near(u, false, 1.8).slice(0, 3):
				_hit(u, x, 125)
			for x in _area(far, 1.4, 3):
				_hit(u, x, 110 if late else 65)
		"gear_prowler":
			_shift(u, far, 2.9)
			_hit(u, far, 160 if _area(far, 1.45, 2).size() == 1 else 85)
		"abyss_tentacle":
			for x in _line(u, near, foes, 0.85):
				_hit(u, x, 110)
				_shift(x, u, -0.9)
		"shield_drone":
			var friend := _shield_target(u, allies, foes)
			_shield(u, friend, 0.14, 3)
			cc.tag(friend, "deflect", 3)
		"brimstone_demon":
			var aim := _contact(u, foes, "injured")
			_hit(u, aim, 190 if cc.ratio(aim) <= 0.45 else 100)
		"pit_lord":
			var centers := [group]
			if late: centers.append(far if far.id != group.id else near)
			for center in centers:
				for x in _area(center, 1.45, 3):
					_hit(u, x, 110)
