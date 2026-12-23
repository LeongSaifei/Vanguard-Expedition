extends RefCounted
## Certified hourly rates. Stage numbers start at one. Only configured resources get victory credit.
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Certificates = preload("res://scripts/models/expedition/certificates.gd")
const Drops = preload("res://scripts/models/expedition/stage_drops.gd")
const OFFLINE_CAP := 168 * 3600


## Settlement already receives effective time. Only scale the instantaneous rates shown in previews.
static func current_factor(model: RefCounted) -> float:
	var clock: Dictionary = model.state.five_class.clock
	var rule: Dictionary = Rules.book.income.time
	if int(clock.day) != model._utc_day() or float(clock.seconds) < float(rule.fullHours) * 3600.0:
		return 1.0
	return float(rule.slow) / float(rule.rate)


static func preview(model: RefCounted, stage: int, seconds: float, training := -1, full_speed := false) -> Dictionary:
	var index := stage - 1
	var band := Rules.band(floori(float(index) / Rules.Data.STAGES_PER_REGION))
	var perks: Dictionary = model.CampNpcs.production_perks(model.state)
	var level := int(model.state.five_class.buildings.training) if training < 0 else training
	var base := {
		"gold": roundi(int(Rules.book.income.gold[band]) * (1.0 + perks.resident / 100.0)),
		"handbooks": model.handbook_rates(0, level, [index], [1]).total,
		"xp": model._personal_hourly_rate(band),
	}
	if not full_speed:
		var factor := current_factor(model)
		for key: String in base:
			base[key] *= factor
	return hourly(base, seconds, float(Rules.book.income.victory_seconds))


static func hourly(base: Dictionary, seconds: float, victory_seconds: float) -> Dictionary:
	var ratio := victory_seconds / seconds if seconds > 0 else 0.0
	var extra := minf(0.25, ratio)
	var result := {"base": base, "bonus": {}, "multiplier": 1.0 + extra, "capped": ratio >= 0.25}
	for key: String in base:
		result.bonus[key] = float(base[key]) * extra
		result[key] = float(base[key]) + result.bonus[key]
	return result


static func eligible(state: Dictionary, team: int, stage_id: String) -> bool:
	return stage_id in state.cleared and (team == 0 or (team == 1 and Rules.second_open(state)))


static func rates(model: RefCounted, team: int, training := -1, full_speed := false) -> Dictionary:
	var f: Dictionary = model.state.five_class
	var cert := Certificates.active(f, team)
	if cert.is_empty() or not eligible(model.state, team, cert.stage_id):
		return {"gold": 0, "handbooks": 0, "xp": 0}
	return preview(model, int(cert.index) + 1, float(cert.seconds), training, full_speed)


static func _units(fractions: Array, team: int, value: float) -> int:
	var balance := float(fractions[team]) + value
	var earned := floori(balance + 1e-9)
	fractions[team] = maxf(0.0, balance - earned)
	return earned


static func gold_rate(model: RefCounted, full_speed := false) -> float:
	if model.state.cleared.is_empty():
		var perks: Dictionary = model.CampNpcs.production_perks(model.state)
		return roundi(int(Rules.book.income.gold[0]) * (1.0 + perks.resident / 100.0)) * (1.0 if full_speed else current_factor(model))
	return rates(model, 0, -1, full_speed).gold + rates(model, 1, -1, full_speed).gold


static func credit(model: RefCounted, elapsed: float, only_team := -1) -> Dictionary:
	var f: Dictionary = model.state.five_class
	var totals := {"gold": 0, "wood": 0, "handbooks": 0, "xp": 0}
	var batch := int(Rules.book.income.payout.gold)
	if only_team < 0 and model.state.cleared.is_empty():
		totals.gold = batch * _units(f.team_gold, 0, elapsed * gold_rate(model, true) / (3600.0 * batch))
	for team in 2:
		if only_team >= 0 and team != only_team: continue
		var rate := rates(model, team, -1, true)
		if rate.xp <= 0:
			continue
		var xp := _units(f.clock.xp, team, elapsed * rate.xp / 3600.0)
		var books := _units(f.team_books, team, elapsed * rate.handbooks / 3600.0)
		totals.gold += batch * _units(f.team_gold, team, elapsed * rate.gold / (3600.0 * batch))
		totals.xp += xp
		totals.handbooks += Rules.credit_handbooks(f, books)
		var overflow: int = model._grant_team_natural_xp(team, xp, Certificates.active(f, team).cells.keys())
		totals.handbooks += overflow
		totals["xp_team_" + str(team)] = xp
		totals["converted"] = int(totals.get("converted", 0)) + overflow
	if totals.xp > 0:
		model.sync_profiles()
	totals.gold = mini(totals.gold, Rules.BALANCE_CAP - int(model.state.gold))
	return totals
