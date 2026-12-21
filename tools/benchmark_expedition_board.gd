extends SceneTree
## Two live providers, real controller and headless board. No user storage.
const Page = preload("res://scenes/ui/components/expedition_preparation.tscn")
const Status = preload("res://scenes/ui/windows/floating_status.tscn")
const Model = preload("res://scripts/models/roster/five_class_model.gd")
const Rules = preload("res://scripts/models/roster/five_class_rules.gd")
const Provider = preload("res://scripts/models/expedition/expedition_provider.gd")
const Controller = preload("res://scripts/controllers/expedition_controller.gd")
const Bench = preload("res://tools/benchmark_dual_expedition.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var page := Page.instantiate()
	page.theme = load("res://assets/ui/game_theme.tres")
	page.size = Vector2(1120, 700)
	root.add_child(page)
	var status := Status.instantiate()
	root.add_child(status)
	var model := Model.new()
	var controller := Controller.new(page, status)
	var providers := [Provider.new(model, 0), Provider.new(model, 1)]
	model.state = Rules.fresh()
	model.state.camp = 10
	model.state.five_class.buildings.fire = 10
	model.state.unlocked = 4
	model.state.roster.clear()
	for team in 2:
		var party := []
		for role: Dictionary in Rules.book.roles.values():
			var id := String(role.ids[team])
			var member := Rules.member(id, 20)
			model.state.five_class.members[id] = Rules.development(20)
			member.five = Rules.profile(member, model.state.five_class)
			member.five.hp *= 100
			model.state.roster.append(member)
			party.append(id)
		model.state[model.party_key(team)] = party
	controller.bind_providers(providers)
	await process_frame
	for speed in [1, 2]:
		for provider: Provider in providers:
			provider.stage_index = Bench.STAGES[provider.team]
			provider._seed = 5100 + provider.team
			provider._start_with_placements(provider._saved_placements_for_stage())
			provider.set_playback_speed(speed)
			if not provider.run.active():
				push_error("Battle setup rejected: %s" % provider._formation_gate(provider._saved_placements_for_stage()))
				quit(1)
				return
		page._show_team_view(0)
		print("Startup us ", [providers[0].startup_us, providers[1].startup_us])
		var times := PackedInt64Array()
		var submit := PackedInt64Array()
		var misses := 0
		var parts := {}
		for key in ["advance", "adapt", "sprites", "other_view", "hud", "other_signals", "background_signal"]:
			parts[key] = PackedInt64Array()
		var groups := {"attack": {}, "regular": {}, "idle": {}}
		for group: Dictionary in groups.values():
			for key in parts.keys() + ["total"]:
				group[key] = PackedInt64Array()
		var pushes := [0, 0]
		var start := Time.get_ticks_usec()
		for i in Bench.WARMUP + Bench.FRAMES:
			var wait := start + roundi((i + 1) * 1000000.0 / Bench.HZ) - Time.get_ticks_usec()
			if wait > 0:
				OS.delay_usec(wait)
			var serial: int = providers[0]._published_attack_serial
			var windups: Variant = providers[0]._published_windups
			var before := Time.get_ticks_usec()
			for p: Provider in providers:
				p.tick(1.0 / Bench.HZ)
			var cost := Time.get_ticks_usec() - before
			if i >= Bench.WARMUP:
				times.append(cost)
				var front: int = providers[0].board_submit_us
				var back: int = providers[1].board_submit_us
				var adapt: int = providers[0].adapt_us + providers[1].adapt_us
				submit.append(front + back)
				var layer: Control = page.battle_layer
				var hud: int = layer.hud_us if front else 0
				var view: int = layer.view_us if front else 0
				var sprites: int = layer.battle_view.sprite_submit_us if front else 0
				parts.advance.append(cost - front - back - adapt)
				parts.adapt.append(adapt)
				parts.sprites.append(sprites)
				parts.other_view.append(view - sprites)
				parts.hud.append(hud)
				parts.other_signals.append(front - hud - view)
				parts.background_signal.append(back)
				var edge: bool = serial != providers[0]._published_attack_serial or windups != providers[0]._published_windups
				var bucket: Dictionary = groups.attack if edge else (groups.regular if front or back else groups.idle)
				bucket.total.append(cost)
				for key in parts:
					bucket[key].append(parts[key][-1])
				pushes[0] += int(front > 0)
				pushes[1] += int(back > 0)
			else:
				misses = providers[0].run.underflows() + providers[1].run.underflows()
			await process_frame
		for p: Provider in providers:
			if not p.run.active() or p.run.attack_serial() == 0 or page.team_snaps[p.team].elapsed <= 0:
				push_error("Missing combat activity")
				quit(1)
				return
		if pushes[0] < Bench.FRAMES / 3 or pushes[1] != Bench.FRAMES / 3:
			push_error("Expected 20 Hz background and at least 20 Hz foreground updates")
			quit(1)
			return
		for key in parts:
			parts[key] = _stats(parts[key])
		for name in groups:
			var stats := {}
			for key in groups[name]:
				stats[key] = _stats(groups[name][key])
			print("GROUP ", JSON.stringify({"speed": speed, "kind": name, "parts": stats}))
		print("PARTS ", JSON.stringify({"speed": speed, "pushes": pushes, "parts": parts}))
		print("BOARD ", JSON.stringify({"speed": speed, "total": _stats(times), "signal": _stats(submit),
			"wall_s": (Time.get_ticks_usec() - start) / 1000000.0,
			"elapsed": [page.team_snaps[0].elapsed, page.team_snaps[1].elapsed],
			"underflows": providers[0].run.underflows() + providers[1].run.underflows() - misses}))
		for p: Provider in providers:
			p.abort_run()
	controller.unbind_provider()
	providers.clear()
	quit()


func _stats(samples: PackedInt64Array) -> Dictionary:
	var count := samples.size()
	if count == 0:
		return {"count": 0}
	var over := 0
	var total := 0
	for sample in samples:
		total += sample
		if sample > 5000:
			over += 1
	samples.sort()
	return {"count": count, "avg_ms": total / (samples.size() * 1000.0), "p95_ms": samples[ceili(count * 0.95) - 1] / 1000.0,
		"p99_ms": samples[ceili(count * 0.99) - 1] / 1000.0, "max_ms": samples[-1] / 1000.0, "over": over}
