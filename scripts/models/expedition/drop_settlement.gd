extends RefCounted
## Single settlement for elapsed expedition time. Victory events never roll gear.
const Drops = preload("res://scripts/models/expedition/stage_drops.gd")
const Transactions = preload("res://scripts/models/actions/progression_transactions.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Certificates = preload("res://scripts/models/expedition/certificates.gd")
const Income = preload("res://scripts/models/expedition/certificate_income.gd")
const INTERVAL := 600
const BASIC_INTERVAL := 300


# Keep the original 600s save clock and specialty cadence, even across split payouts.
static func append_gear(items: Array, stage: int, job: String, rng: RandomNumberGenerator, start: float, elapsed: float) -> void:
	var first := floori(start / BASIC_INTERVAL) + 1
	var last := floori((start + elapsed) / BASIC_INTERVAL)
	for tick in range(first, last + 1):
		items.append(Drops.roll(stage, job, rng, tick % 2 == 1))


static func advance(model: RefCounted, elapsed: float, source: String) -> Dictionary:
	var f: Dictionary = model.state.five_class
	var d: Dictionary = f.drops
	var before: Array = d.seconds.duplicate()
	var items := []
	var rewards := {}
	for team in 2:
		var cert := Certificates.active(f, team)
		if cert.is_empty() or not Income.eligible(model.state, team, cert.stage_id):
			continue
		var stage := int(cert.index) + 1
		if stage < 1 or stage > Certificates.Expedition.total_stages():
			continue
		var balance := float(d.seconds[team]) + elapsed
		var count := floori(balance / INTERVAL)
		d.seconds[team] = balance - count * INTERVAL
		if floori(balance / BASIC_INTERVAL) == floori(float(before[team]) / BASIC_INTERVAL):
			continue
		var rng := RandomNumberGenerator.new()
		if source == "offline":
			# Splitting the streams keeps team B's first roll stable if A earns another interval.
			var revision := int(f.get("progression", {}).get("revision", 0))
			rng.seed = hash([int(model.state.created_at), int(f.serial), revision, team])
		append_gear(items, stage, d.preferences[team], rng, before[team], elapsed)
		if count == 0: continue
		var bundle := Drops.materials(stage)
		for key: String in bundle:
			rewards[key] = int(rewards.get(key, 0)) + int(bundle[key]) * count
	if items.is_empty():
		return {}
	model.begin_change_batch()
	var result := Transactions.receive_loot(model, items, source)
	if result.ok:
		result.materials = Drops.grant(model.state, rewards)
	else:
		d.seconds = before
	model.end_change_batch()
	return result


static func arrivals(s: Dictionary, number: int) -> Array[String]:
	var result: Array[String] = []
	var guided: bool = s.camp_hub.has("guide_tasks")
	var gifts: Array = Drops.book.recruits.get(str(number), [])
	if not guided:
		if number == 4: gifts = ["ranger"]
		if number == 5: gifts = Drops.book.recruits[str(int(Drops.book.squad_stage))]
		if number == Drops.book.squad_stage: gifts = []
	for job: String in gifts:
		var uid := Rules.add_individual(s, job)
		if uid.is_empty():
			if not s.five_class.has("waiting_recruits"): s.five_class.waiting_recruits = []
			s.five_class.waiting_recruits.append(job)
			continue
		if guided:
			var points := 6 if number <= 4 else 4
			s.five_class.members[uid].aptitude = {"hp":points, "atk":points, "def":points}
		result.append(uid)
	if number == (Drops.book.squad_stage if guided else 5) and s.party_b.is_empty():
		s.party_b.assign(result)
	return result
