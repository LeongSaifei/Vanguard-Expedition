extends RefCounted
const Certificates = preload("res://scripts/models/expedition/certificates.gd")
const Expedition = preload("res://scripts/models/expedition/expedition.gd")


static func tick(host: RefCounted, delta: float) -> void:
	if host._background or not host.model.state.has("five_class"): return
	var cert := Certificates.active(host.model.state.five_class, host.team)
	if cert.is_empty():
		if host._idle_run != null: host.close_idle()
		return
	if host._idle_run != null and (host._idle_cert != cert or host._idle_party != host.model.state.party): host.close_idle()
	host._idle_clock += delta
	if host._idle_clock < host.PUSH_INTERVAL: return
	var step: float = host._idle_clock
	host._idle_clock = 0.0
	if host._idle_run == null:
		if host.team == 1 and not host.model.second_squad_open(): return
		var index := int(cert.index)
		var cells: Dictionary = host._idle_cells(cert)
		if not host._formation_gate(cells, true, index).ok:
			host._idle_clock = -1.0
			return
		var party := cells.keys()
		host._idle_party = host.model.state.party.duplicate()
		host._idle_seed = host._idle_seed + 1
		host._idle_cert = cert
		host._idle_run = Expedition.new()
		var errors: Array = host._idle_run.begin(index, party, host.model.state.roster, host._idle_seed, cells,
			host.model.state.get("slots", {}), host._team_combat_modifiers(party), {}, host._fixed_for_stage(index), "", true)
		if not errors.is_empty():
			host.close_idle()
			host._idle_clock = -1.0
		elif host.idle_visuals.has_connections():
			var key := str(cert.stage_id) + str(party)
			if key != host._idle_visual_key:
				host._idle_visual_key = key
				host.idle_visuals.emit(host.team, host._idle_run.snapshot())
		return
	host._idle_run.tick(step)
	if not host._idle_run.active() or not host._idle_run.runtime_error.is_empty():
		host.close_idle()
		return
	host._idle_run.drain_revives()
	host._idle_run.drain_codex_events()
