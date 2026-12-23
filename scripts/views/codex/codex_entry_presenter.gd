extends RefCounted
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Applies the active entry to the detail folio and character stage.


const Specs = preload("res://scripts/views/codex/codex_page_specs.gd")
const Growth = preload("res://scripts/views/residence/career/growth_path.gd")
const Facts = preload("res://scripts/views/codex/codex_fact_table.gd")
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Typography = preload("res://scripts/views/shared/widgets/typography.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
const CodexCard = preload("res://scripts/views/codex/codex_card.gd")
const Habitat = preload("res://scripts/views/codex/codex_habitat.gd")
const CodexContract = preload("res://scripts/contracts/codex_contract.gd")
const CampNpcs = preload("res://scripts/contracts/camp_npc_catalog_view.gd")
const GameCatalogView = preload("res://scripts/contracts/game_catalog_view.gd")
static var STAT_LABELS := Specs.STAT_LABELS
static var CLASS_NAMES := Specs.CLASS_NAMES
const BasicAttacks := preload("res://data/expedition/basic_attacks.json")
const ATTACK_DEMOS := [
	"blackhole", "cast", "charge", "charm_song", "eruption", "fire_wave", "flame_breath", "flash_blind",
	"frost_cast", "ghost_anchor", "gravity_net", "howl", "infest", "ink", "overload",
	"overload_pulse", "pounce", "rain_of_fire", "rift_open", "roll_attack", "shurikenthrow",
	"silence_cast", "spew", "spin", "spore", "spore_aura", "steam_burst", "toss",
	"trap_place", "waterdash", "wave", "whippull",
]


static func _refresh_detail(host: Control, preserve_stage := false) -> void:
	host.detail_career.visible = host.active_volume == CodexContract.VOLUME_HUMANS
	if host.active_detail_id.is_empty():
		return
	if host.active_volume == "neighbors":
		host.detail_monster_notes.set_facts([])
		_refresh_neighbor_detail(host, host.active_detail_id, preserve_stage)
		return
	if not host.library.entries.has(host.active_detail_id):
		return
	if host.stage_npc_portrait != null:
		host.stage_npc_portrait.hide()
	host.stage_actor.show()
	if host.detail_visit_btn != null:
		host.detail_visit_btn.hide()
	if host.detail_divorce_btn != null:
		host.detail_divorce_btn.hide()
		host._divorce_armed_id = ""
	if host.neighbor_bond_bar != null:
		host.neighbor_bond_bar.hide()
	var id  = host.active_detail_id
	var state  = host._entry_state(host.active_volume, id)
	var masked  = state == "unseen"
	var detail_key  := "%s|%s|%s" % [host.active_volume, id, state]
	var keep_stage  = preserve_stage and (detail_key == host._rendered_detail_key)
	host._rendered_detail_key = detail_key
	var profile: Dictionary = host.almanac.get(id, {})
	var catalog  := GameCatalogView.codex_encounter_catalog()
	var is_monster  = host.active_volume == "monsters"
	var enc_meta: Dictionary = catalog.get(id, {})
	var is_boss  = is_monster and bool(enc_meta.get("boss", false))
	var vol_name  := GameText.codex_ui("codex_page_canvas.build_left_directory.host_volume_title_label_text") if is_monster else GameText.codex_ui("codex_entry_presenter.refresh_detail.vol_name")
	var serial_num  = host._plate_serial_of(host.active_volume, id)
	var cn_num  := CodexCard.format_cn_serial(serial_num)

	UI.set_copy(host.detail_serial, CopyFormat.meta(vol_name, cn_num))
	host._refresh_page_counter()

	var tier  := "unseen" if masked else ("sketch" if state in ["seen", "unrecruited", "locked"] else ("upcoming" if state == "upcoming" else ("boss" if is_boss else "collected")))
	var group := GameCatalogView.character_group_id(id)
	if not keep_stage:
		host.habitat_stage.set_daylight(host.daylight)
		host.habitat_stage.configure(group, not is_monster, masked, state == "upcoming", tier, maxi(0, serial_num - 1))
		var def_act  = host.library.default_action(id)
		var idle_norm_h  = host.library.bounds(id, def_act).size.y / maxf(1.0, host.library.pixel_density(id))
		# 魔物与人物右页舞台严格统一为 2.0x 真实世界像素比例（仅超巨型传闻武者回退 1.5x 防裁顶）
		host.stage_actor.zoom_ratio = 1.0 if is_monster else (1.15 if idle_norm_h <= 90.0 else 1.0)
		host.stage_actor.actor.flip_h = false
		host.stage_actor.set_visual(host.library, id, host.PixelActor.VisualMode.IDLE)
		host.stage_actor.arrange()
		host._sync_stage_depth_visual(tier)
		host.stage_actor.modulate = CodexCard.SILHOUETTE_TINT if masked else (CodexCard.SEEN_TINT if state == "seen" else (CodexCard.UPCOMING_TINT if state == "upcoming" else Color.WHITE))
		host.stage_frame.mouse_default_cursor_shape = Control.CURSOR_ARROW if masked else Control.CURSOR_POINTING_HAND
		_rebuild_action_chips(host, id, masked)
		if masked:
			host.stage_actor.play_action(host.library.default_action(id))
			host.stage_actor.set_motion_enabled(false)
			host.habitat_stage.set_motion_enabled(false)

	var group_title := GameCatalogView.character_group_label(group)
	UI.set_copy(host.detail_name, (GameText.codex_ui("codex_entry_presenter.refresh_detail.host_detail_name_text") if is_boss else GameText.codex_ui("codex_entry_presenter.refresh_detail.host_detail_name_text_2")) if masked else host.library.title(id))
	var member_id  := String(host.visual_members.get(id, ""))
	var form_key := GameCatalogView.career_key_for_visual(id) if not is_monster else ""
	var target := _folio_target(host, form_key, member_id) if not form_key.is_empty() else member_id
	host.detail_roster_btn.visible = not is_monster and not target.is_empty()
	host.detail_roster_btn.set_meta("target", target)
	_folio_skills(host, form_key)

	var member: Dictionary = host.presentation.get("members", {}).get(member_id, {})
	var has_growth: bool = member.get("hero", {}).has("design_role")
	if has_growth:
		if not masked:
			group_title = CopyFormat.meta(member.hero.design_role, member.hero.duty)
		UI.set_copy(host.detail_roster_btn, GameText.five_class("nav.character" if member.get("owned", false) else "nav.acquire"))
	else:
		UI.set_copy(host.detail_roster_btn, GameText.codex_ui("codex_page_canvas.build_right_monograph.host_detail_roster_btn_text"))
	var facts: Array = []
	var notes: Array = []
	if not form_key.is_empty():
		var destination: Dictionary = host.presentation.get("members", {}).get(target, {})
		var label := GameText.five_class("nav.character" if destination.get("owned", false) else "nav.acquire")
		if target != member_id or not member.get("owned", false):
			var job_name := GameCatalogView.character_group_title(id)
			label = GameText.career_tree("grow_job" if destination.get("owned", false) else "recruit_job") % job_name
		UI.set_copy(host.detail_roster_btn, label)
	var profile_open: bool = state in (["defeated", "upcoming"] if is_monster else ["recruited", "upcoming"]) or "." in form_key
	facts.append(["group", GameText.codex_ui("fact.family" if is_monster else "fact.job"), group_title])
	if is_monster:
		if not masked:
			var recorded: Dictionary = host.codex_data.get("monsters", {}).get(id, {})
			facts.append(["kills", GameText.codex_ui("fact.kills"), str(int(recorded.get("kills", 0)))])
		if state == "seen" or state == "upcoming":
			facts.append(["status", GameText.codex_ui("fact.status"), GameText.codex_ui("codex_entry_presenter.refresh_detail_2" if state == "seen" else "codex_entry_presenter.refresh_detail_3")])
		if is_boss:
			facts.append(["type", GameText.codex_ui("fact.category"), GameText.codex_ui("codex_entry_presenter.refresh_detail")])
	else:
		var status_key := "codex_entry_presenter.refresh_detail_3"
		match state:
			"recruited":
				status_key = "codex_entry_presenter.refresh_detail_4" if not member.is_empty() else "codex_almanac_catalog.resolve_entries_3"
			"unrecruited":
				status_key = "codex_entry_presenter.refresh_detail_5"
			"locked":
				status_key = "codex_entry_presenter.refresh_detail_6"
		facts.append(["status", GameText.codex_ui("fact.status"), GameText.codex_ui(status_key)])
		var progress: Dictionary = member.get("member", {})
		if state == "recruited" and not progress.is_empty():
			facts.append(["level", GameText.codex_ui("fact.level"), CopyFormat.level(int(progress.get("level", 1)))])
			if not has_growth: facts.append(["gear", GameText.codex_ui("fact.gear"), CopyFormat.gear_level(int(progress.get("gear", 0)))])
			var team := GameText.codex_ui("codex_entry_presenter.refresh_colophon_for_entry.team_label")
			for squad: Dictionary in host.presentation.get("teams", []):
				if member_id in squad.get("ids", []):
					team = String(squad.get("label", team))
					break
			facts.append(["team", GameText.codex_ui("fact.team"), team])
			var specialization := String(progress.get("spec", ""))
			if not specialization.is_empty():
				var archetype := String(progress.get("archetype", member_id))
				facts.append(["specialization", GameText.codex_ui("fact.specialization"), String(GameCatalogView.spec_of(archetype, specialization).get("name", specialization))])
			if bool(progress.get("awakened", false)) or bool(progress.get("broken", false)):
				facts.append(["growth", GameText.codex_ui("fact.growth"), GameText.codex_ui("codex_entry_presenter.refresh_colophon_for_entry_4" if progress.get("awakened", false) else "codex_entry_presenter.refresh_colophon_for_entry_5")])
		elif state == "locked" and "." in form_key:
			var condition := GameText.career_tree("locked_branch")
			if form_key.count(".") == 2:
				condition = GameText.career_tree("route_via") % GameCatalogView.career_title(form_key.get_basename())
				condition = CopyFormat.meta(condition, profile.skill_name)
			notes.append(["recruitment", GameText.codex_ui("fact.conditions"), condition])
		elif state == "locked" and member.has("unlock_text"):
			notes.append(["recruitment", GameText.codex_ui("fact.conditions"), String(member.unlock_text)])

	var stats := {}
	var monster_attributes: Dictionary = {}
	var combat_notes: Array = []
	if is_monster and not masked:
		monster_attributes = GameCatalogView.codex_monster_attributes(id)
		facts.append_array(Facts.monster_facts(profile, monster_attributes))
		facts.append(["hp", String(STAT_LABELS.hp), GameText.codex_ui("fact.stage")])
		facts.append(["damage", String(STAT_LABELS.damage), GameText.codex_ui("fact.stage")])
		facts.append(["armor", GameText.codex_ui("fact.armor"), GameText.codex_ui("fact.boss_armor" if is_boss else "fact.zone")])
		combat_notes.append(["effect", CopyFormat.meta(profile.skill_name, GameText.codex_ui("fact.cast")), profile.effect])
		combat_notes.append(["counter", GameText.codex_ui("fact.counter"), profile.counter])
		if not String(monster_attributes.get("tactic", "")).is_empty():
			combat_notes.append(["race", GameText.codex_ui("fact.race"), monster_attributes.tactic])
	elif not masked and not has_growth and (not member.is_empty() or GameCatalogView.career_key_for_visual(id).is_empty()):
		if not member.is_empty():
			var hstats: Dictionary = member.get("stats", {})
			stats = {"hp": hstats.get("hp", 0), "damage": hstats.get("atk", 0),
				"attack_interval": hstats.get("interval", 0), "range": hstats.get("range", 0)}
		else:
			var archetype := GameCatalogView.archetype_for_visual(id)
			if not archetype.is_empty():
				var base := GameCatalogView.member_stats({"id": archetype, "archetype": archetype, "level": 1, "gear": 0})
				stats = {"hp": base.get("hp", 0), "damage": base.get("atk", 0),
					"attack_interval": base.get("interval", 0), "range": base.get("range", 0)}

		var override := GameCatalogView.expedition_class_override(id)
		if not override.is_empty():
			var archetype := GameCatalogView.archetype_for_visual(id)
			var definition := GameCatalogView.expedition_definition(archetype, member.get("display_member", {}), id, member.get("forge_mods", {}))
			stats["range"] = definition.range

	for key: String in ["hp", "damage", "attack_interval", "range"]:
		if stats.has(key):
			var suffix := "s" if key == "attack_interval" else ""
			facts.append([key, String(STAT_LABELS[key]), String.num(snappedf(float(stats[key]), 0.01)).trim_suffix(".0") + suffix])
	if profile_open:
		var move := String(profile.get("skill_name", "")).strip_edges()
		if form_key.is_empty():
			move = String(member.get("hero", {}).get("skill", move)).strip_edges()
		if not move.is_empty():
			facts.append(["move", GameText.codex_ui("fact.move"), move])
		if is_monster:
			notes.append(["effect", GameText.codex_ui("fact.effect"), profile.effect])
			notes.append(["counter", GameText.codex_ui("fact.counter"), profile.counter])
	else:
		var clue_key := "codex_entry_presenter.refresh_detail.host_detail_sealed_label_text"
		if state == "seen":
			clue_key += "_2"
		elif state != "unseen":
			clue_key += "_3"
		notes.append(["lore", GameText.codex_ui("fact.conditions"), GameText.codex_ui(clue_key)])
	host.detail_monster_notes.set_facts([], combat_notes)
	host.detail_stats_block.set_facts(facts, notes)
	# Codex 9.0：主阅读面呈现手刻方印 + 单行像素微标摘要 + 未录拓片擦拭层 + 雅致诗意手记
	if host.detail_hanko_seal != null:
		if is_monster:
			if is_boss and state == "defeated":
				host.detail_hanko_seal.set_seal(CopyFormat.meta(GameText.codex_ui("codex_v9.seal.boss"), GameText.codex_ui("codex_v9.seal.defeated")), "gold")
			elif state == "defeated":
				host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.defeated"), "seal")
			elif state == "seen":
				host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.seen"), "moss")
			elif state == "upcoming":
				host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.rumor"), "muted")
			else:
				host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.unseen"), "muted")
		else:
			match state:
				"recruited":
					host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.in_party" if not member.is_empty() else "codex_v9.seal.recorded"), "seal")
				"unrecruited":
					host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.recruitable"), "moss")
				"locked":
					host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.locked"), "muted")
				_:
					host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.rumor"), "muted")
	if host.detail_summary_bar != null:
		var summary_items: Array = []
		if not masked:
			if stats.has("hp"):
				summary_items.append({"icon": "hp", "value": String.num(snappedf(float(stats["hp"]), 0.01)).trim_suffix(".0"), "whisper": String(STAT_LABELS.get("hp", "")), "accent": Color("9e4232")})
			if stats.has("damage"):
				summary_items.append({"icon": "damage", "value": String.num(snappedf(float(stats["damage"]), 0.01)).trim_suffix(".0"), "whisper": String(STAT_LABELS.get("damage", "")), "accent": Color("7d4c2c")})
			if stats.has("attack_interval"):
				summary_items.append({"icon": "attack_interval", "value": String.num(snappedf(float(stats["attack_interval"]), 0.01)).trim_suffix(".0") + "s", "whisper": String(STAT_LABELS.get("attack_interval", "")), "accent": Color("645948")})
			if stats.has("range"):
				summary_items.append({"icon": "range", "value": String.num(snappedf(float(stats["range"]), 0.01)).trim_suffix(".0"), "whisper": String(STAT_LABELS.get("range", "")), "accent": Color("4a635d")})
			if is_monster:
				if not monster_attributes.is_empty():
					summary_items.append({"icon": "range", "value": Facts.monster_label(monster_attributes.basic), "whisper": GameText.codex_ui("fact.basic"), "accent": Color("4a635d")})
					summary_items.append({"icon": "damage", "value": profile.trait, "whisper": GameText.codex_ui("fact.trait"), "accent": Color("7d4c2c")})
				var kcount := int(host.codex_data.get("monsters", {}).get(id, {}).get("kills", 0))
				summary_items.append({"icon": "kills", "value": str(kcount), "whisper": GameText.codex_ui("fact.kills"), "accent": Color("8f4938")})
			else:
				var mprog: Dictionary = member.get("member", {})
				if state == "recruited" and not mprog.is_empty():
					summary_items.append({"icon": "level", "value": CopyFormat.level(int(mprog.get("level", 1))), "whisper": GameText.codex_ui("fact.level"), "accent": Color("9a722d")})
		else:
			var clue_line: String = String(host._concise_place(enc_meta))
			if not clue_line.is_empty():
				summary_items.append({"icon": "region", "value": clue_line, "whisper": GameText.codex_ui("codex_v9.whisper.clue"), "accent": Color("7a6953")})
		if not form_key.is_empty():
			var branch := "." in form_key
			var label := GameText.career_tree("route_gate") % CopyFormat.level(int(GameCatalogView.career_milestones()[1])) if branch else GameText.career_tree("route_started")
			summary_items.append({"icon":"group", "value":label, "whisper":GameText.career_tree("teach"), "accent":Growth.PINE})
		host.detail_summary_bar.set_items(summary_items)
	if host.rubbing_overlay != null:
		var rub_clue: String = String(host._concise_place(enc_meta))
		if rub_clue.is_empty() and not notes.is_empty():
			rub_clue = String(notes[0][2])
		host.rubbing_overlay.configure(masked, rub_clue)
	var story := String(profile.get("story", ""))
	host.detail_story.visible = profile_open and not story.is_empty()
	UI.set_copy(host.detail_story, story if host.detail_story.visible else "")
	UI.set_ink(host.detail_story, Color("3f3326"))
	_refresh_colophon_for_entry(host, is_monster, enc_meta)
	if not keep_stage and host.detail_scroll != null:
		host.detail_scroll.scroll_vertical = 0


## A form is a preview, never a second recruit. Resolve a real owner before offering a jump.
static func _folio_target(host: Control, key: String, exact: String) -> String:
	var members: Dictionary = host.presentation.get("members", {})
	var base := key.get_slice(".", 0)
	var result := ""
	var best := -1
	for uid: String in members:
		var entry: Dictionary = members[uid]
		if not entry.get("owned", false): continue
		var profile: Dictionary = entry.get("member", {}).get("five", {})
		if profile.get("base_class_id", "") != base: continue
		var branch := str(profile.get("branch_id", ""))
		var match_key := branch if not branch.is_empty() else base
		var score := (1000 if match_key == key else 0) + int(profile.get("level", 1))
		if score > best:
			best = score
			result = uid
	if result != "": return result
	if members.get(base, {}).get("hero", {}).has("design_role"): return base
	return exact if "." not in key else ""


static func _folio_skills(host: Control, key: String) -> void:
	var body: VBoxContainer = host.detail_career
	body.visible = not key.is_empty()
	if key.is_empty() or body.get_meta("form", "") == key: return
	body.set_meta("form", key)
	for old in body.get_children():
		body.remove_child(old)
		old.queue_free()
	var base := key.get_slice(".", 0)
	var route: Dictionary = host.career_forms.get(base, {}).get(key, {})
	if route.is_empty(): return
	var branch := key != base
	var profile := {"base_handler":base, "id":route.handler, "tech":1, "branch_passive":branch}
	for slot: String in (["passive", "ult"] if branch else ["basic", "tech"]):
		Facts.add_ability(body, slot, Growth.ICONS[slot], Growth.skill_title(profile, slot), Growth.skill_effect(profile, slot))


static func _refresh_neighbor_detail(host: Control, id: String, preserve_stage := false) -> void:
	var npc  := CampNpcs.npc_of(id)
	if npc.is_empty():
		return
	var state  = host._entry_state("neighbors", id)
	var masked  = state != "recruited"
	var ninfo: Dictionary = host.codex_data.get("neighbors", {}).get(id, {})
	var camp_lvl  := int(host.presentation.get("camp", {}).get("level", 1))
	var unlocked  := CampNpcs.is_unlocked(id, camp_lvl)
	var group_id := String(npc.get("group", "resident"))
	var group_label := CampNpcs.group_label(group_id)
	var blv  := int(ninfo.get("bond_level", 0))
	var btitle  := String(ninfo.get("bond_title", CampNpcs.bond_title(blv)))
	var serial_num  = host._plate_serial_of("neighbors", id)
	var cn_num  := CodexCard.format_cn_serial(serial_num)

	UI.set_copy(host.detail_serial, GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail.host_detail_serial_text") % [cn_num, group_label])
	host._refresh_page_counter()

	var tier  := "unseen" if masked else ("boss" if blv >= 3 else "collected")
	var detail_key  := "neighbors|%s|%s|%s" % [id, state, tier]
	var keep_stage  = preserve_stage and (detail_key == host._rendered_detail_key)
	host._rendered_detail_key = detail_key
	if not keep_stage:
		host.habitat_stage.set_daylight(host.daylight)
		host.habitat_stage.configure(Habitat.neighbor_habitat_key(group_id), true, masked, not unlocked, tier, maxi(0, serial_num - 1))
		host.stage_actor.hide()
		if host.stage_npc_portrait != null:
			host.stage_npc_portrait.show()
			host.stage_npc_portrait.set_facing(1)
			host.stage_npc_portrait.configure(id, masked)
			host.stage_npc_portrait.modulate = Color(1.0, 0.94, 0.84, 0.66) if masked else Color.WHITE
			host.stage_npc_portrait.set_motion_enabled(not masked and host.motion_enabled and host.is_visible_in_tree())
		host._sync_stage_depth_visual(tier)
		host.stage_frame.mouse_default_cursor_shape = Control.CURSOR_ARROW if masked else Control.CURSOR_POINTING_HAND
		host.action_bar.visible = false
	host.detail_roster_btn.hide()
	if host.detail_visit_btn != null:
		host.detail_visit_btn.visible = unlocked
	if host.detail_divorce_btn != null:
		var sp_now: bool = (not masked) and bool(ninfo.get("is_spouse", false))
		host.detail_divorce_btn.visible = sp_now
		if not sp_now or host._divorce_armed_id != id:
			host._divorce_armed_id = ""
			UI.set_copy(host.detail_divorce_btn, GameText.codex_ui("codex_v10.neighbor.divorce"))
			UI.set_ink(host.detail_divorce_btn, Color("8f5c4e"))

	UI.set_copy(host.detail_name, GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail.host_detail_name_text") if masked else String(npc.get("name", "")))
	var facts: Array = [["group", GameText.codex_ui("fact.category"), group_label]]
	var notes: Array = []
	if not masked:
		facts.append(["title", GameText.codex_ui("fact.title"), String(npc.get("title", ""))])
		facts.append(["home", GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail_2"), String(npc.get("facility_label", ""))])
		facts.append(["gift", GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail_3"), String(npc.get("gift_name", ""))])
		facts.append(["bond", GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail_5"), CopyFormat.meta(CopyFormat.level(blv), btitle)])
		var bday_lbl := String(ninfo.get("birthday_label", CampNpcs.Stories.birthday_label(id)))
		if not bday_lbl.is_empty():
			facts.append(["birthday", GameText.codex_ui("fact.birthday"), bday_lbl])
		var st_total := int(ninfo.get("story_total", CampNpcs.Stories.story_act_count(id)))
		if st_total > 0:
			var st_stage := int(ninfo.get("story_stage", 0))
			var st_title := String(ninfo.get("story_arc_title", String(CampNpcs.Stories.story_arc_of(id).get("arc_title", ""))))
			var st_ep := String(ninfo.get("story_epilogue_title", ""))
			var st_val := CopyFormat.meta(st_title, st_ep) if not st_ep.is_empty() else CopyFormat.meta(st_title, GameText.codex_ui("codex_v10.neighbor.story_progress_fmt") % [st_stage, st_total])
			facts.append(["story_arc", GameText.codex_ui("fact.story_arc"), st_val])
		var personality := String(npc.get("personality", ""))
		if not personality.is_empty():
			facts.append(["personality", GameText.codex_ui("fact.personality"), personality])
		var _sig_id := String(ninfo.get("signature_trinket_id", CampNpcs.Trinkets.signature_id_for(id)))
		var sig_name := String(ninfo.get("signature_trinket_name", String(CampNpcs.Trinkets.signature_def_for(id).get("name", ""))))
		if not sig_name.is_empty():
			var sig_tag := GameText.codex_ui("codex_v10.trinket.owned" if bool(ninfo.get("signature_trinket_owned", false)) else "codex_v10.trinket.unowned")
			facts.append(["trinket", GameText.codex_ui("fact.trinket"), CopyFormat.meta(sig_name, sig_tag)])
		var _ks_id := String(ninfo.get("keepsake_id", String(CampNpcs.Keepsakes.keepsake_of_npc(id).get("id", ""))))
		var ks_name := String(ninfo.get("keepsake_name", String(CampNpcs.Keepsakes.keepsake_of_npc(id).get("name", ""))))
		if not ks_name.is_empty():
			var ks_tag := GameText.codex_ui("codex_v10.keepsake.claimed") if bool(ninfo.get("keepsake_claimed", false)) else CopyFormat.level(CampNpcs.Keepsakes.REQUIRED_BOND_LEVEL)
			facts.append(["keepsake", GameText.codex_ui("fact.keepsake"), CopyFormat.meta(ks_name, ks_tag)])
		var is_sp := bool(ninfo.get("is_spouse", false))
		var rom_ok := bool(ninfo.get("romanceable", false))
		var rval := int(ninfo.get("romance", 0))
		var rtitle := String(ninfo.get("romance_title", CampNpcs.Romance.romance_title(rval, is_sp)))
		if is_sp:
			facts.append(["romance", GameText.codex_ui("fact.romance"), GameText.codex_ui("codex_v10.romance.camp_spouse")])
			var sp_sum := String(ninfo.get("spouse_bonus_summary", ""))
			if not sp_sum.is_empty():
				notes.append(["spouse_bond", GameText.codex_ui("fact.spouse_bond"), sp_sum])
		elif rom_ok and blv >= CampNpcs.Romance.UNLOCK_BOND_LEVEL:
			facts.append(["romance", GameText.codex_ui("fact.romance"), rtitle])
		var habit := String(npc.get("habit", "")).strip_edges()
		if not habit.is_empty():
			notes.append(["habit", GameText.codex_ui("fact.habit"), habit])
		var rels := _neighbor_relations_text(id)
		if not rels.is_empty():
			notes.append(["relations", GameText.codex_ui("fact.relations"), rels])
		if blv < 3:
			notes.append(["lore", GameText.codex_ui("fact.conditions"), GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail.host_detail_story_text")])
	else:
		var status_key := "codex_entry_presenter.refresh_neighbor_detail" if unlocked else "codex_entry_presenter.refresh_detail_6"
		facts.append(["status", GameText.codex_ui("fact.status"), GameText.codex_ui(status_key)])
		var clue := GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail.host_detail_sealed_label_text_2") if unlocked else GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail.host_detail_sealed_label_text") % int(npc.get("unlock_camp", 1))
		notes.append(["lore", GameText.codex_ui("fact.conditions"), clue])
		if unlocked:
			facts.append(["home", GameText.codex_ui("codex_entry_presenter.refresh_neighbor_detail_2"), String(npc.get("facility_label", ""))])
	host.detail_stats_block.set_facts(facts, notes)
	var is_spouse_now: bool = (not masked) and bool(ninfo.get("is_spouse", false))
	var rom_open: bool = (not masked) and bool(ninfo.get("romanceable", false)) and blv >= CampNpcs.Romance.UNLOCK_BOND_LEVEL
	if host.detail_hanko_seal != null:
		if is_spouse_now:
			host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v10.romance.spouse"), "gold")
		elif not masked:
			host.detail_hanko_seal.set_seal(btitle if blv >= 3 else GameText.codex_ui("codex_v9.seal.met"), "gold" if blv >= 3 else "seal")
		elif unlocked:
			host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.unmet"), "moss")
		else:
			host.detail_hanko_seal.set_seal(GameText.codex_ui("codex_v9.seal.unarrived"), "muted")
	if host.detail_summary_bar != null:
		var n_items: Array = []
		if not masked:
			if is_spouse_now:
				n_items.append({"icon": "heart", "value": GameText.codex_ui("codex_v10.romance.spouse"), "whisper": GameText.codex_ui("codex_v10.whisper.spouse"), "accent": Color("b83b32")})
			elif rom_open:
				var rv := int(ninfo.get("romance", 0))
				var rt := String(ninfo.get("romance_title", CampNpcs.Romance.romance_title(rv, false)))
				n_items.append({"icon": "heart", "value": rt, "whisper": GameText.codex_ui("codex_v10.whisper.romance"), "accent": Color("b84b44")})
			n_items.append({"icon": "bond", "value": CopyFormat.meta(CopyFormat.level(blv), btitle), "whisper": GameText.codex_ui("codex_v9.whisper.bond"), "accent": Color("9e4232") if blv >= 3 else Color("7a6953")})
			var fac := String(npc.get("facility_label", ""))
			if not fac.is_empty():
				n_items.append({"icon": "region", "value": fac, "whisper": GameText.codex_ui("codex_v9.whisper.home"), "accent": Color("4c6b53")})
			var gname := String(npc.get("gift_name", ""))
			if not gname.is_empty() and not is_spouse_now:
				n_items.append({"icon": "rarity", "value": gname, "whisper": GameText.codex_ui("codex_v9.whisper.gift"), "accent": Color("9a722d")})
		elif unlocked:
			var fac2 := String(npc.get("facility_label", ""))
			if not fac2.is_empty():
				n_items.append({"icon": "region", "value": fac2, "whisper": GameText.codex_ui("codex_v9.whisper.home"), "accent": Color("7a6953")})
		host.detail_summary_bar.set_items(n_items)
	if host.neighbor_bond_bar != null:
		host._neighbor_bond_lvl = blv
		host.neighbor_bond_bar.visible = not masked
		host.neighbor_bond_bar.queue_redraw()
	if host.rubbing_overlay != null:
		var n_clue := String(notes[0][2]) if not notes.is_empty() else ""
		host.rubbing_overlay.configure(masked, n_clue)
	var story := String(npc.get("bio", "")) if not masked else ""
	if not masked and blv >= 3:
		story = "%s\n%s" % [story, npc.get("bond_note", "")]
	if not masked:
		var chrons: Array = ninfo.get("story_chronicles", [])
		for ch in chrons:
			var line_c := String(ch).strip_edges()
			if not line_c.is_empty():
				story = "%s\n%s" % [story, line_c]
	if is_spouse_now:
		var vow := CampNpcs.Romance.wedding_vow_for(id).strip_edges()
		if not vow.is_empty():
			story = "%s\n%s" % [story, vow]
	host.detail_story.visible = not story.is_empty()
	UI.set_copy(host.detail_story, story)
	UI.set_ink(host.detail_story, Color("3f3326"))
	_refresh_neighbor_colophon(host, id, masked, ninfo)
	if not keep_stage and host.detail_scroll != null:
		host.detail_scroll.scroll_vertical = 0


static func _refresh_neighbor_colophon(host: Control, id: String, masked: bool, ninfo: Dictionary) -> void:
	if host.detail_colophon_box == null:
		return
	_clear_colophon(host)
	if masked:
		host.detail_colophon_box.hide()
		return
	var added := false
	var sig_id := String(ninfo.get("signature_trinket_id", CampNpcs.Trinkets.signature_id_for(id)))
	var sig_name := String(ninfo.get("signature_trinket_name", String(CampNpcs.Trinkets.signature_def_for(id).get("name", ""))))
	if not sig_id.is_empty() and not sig_name.is_empty():
		host.detail_colophon_row.add_child(Facts.create_colophon_link(
			CopyFormat.meta(GameText.codex_ui("codex_v10.colophon.signature_trinket"), sig_name),
			"NeighborTrinket_" + sig_id,
			host._apply_ink_tab_skin,
			func():
				host.sound_requested.emit(CodexContract.SOUND_WOOD)
				host._cross_jump_to_item(sig_id),
			UIIcons.item_at(sig_id, 18)
		))
		added = true
	var ks_id := String(ninfo.get("keepsake_id", String(CampNpcs.Keepsakes.keepsake_of_npc(id).get("id", ""))))
	var ks_name := String(ninfo.get("keepsake_name", String(CampNpcs.Keepsakes.keepsake_of_npc(id).get("name", ""))))
	if not ks_id.is_empty() and not ks_name.is_empty():
		host.detail_colophon_row.add_child(Facts.create_colophon_badge(
			CopyFormat.meta(GameText.codex_ui("codex_v10.colophon.keepsake"), ks_name),
			UIIcons.texture_at(ItemIcons.id_for(ks_id), 18),
			not bool(ninfo.get("keepsake_claimed", false))
		))
		added = true
	for pair: Dictionary in CampNpcs.Ext.SOCIAL_PAIRS:
		var a := String(pair.get("a", ""))
		var b := String(pair.get("b", ""))
		if a != id and b != id:
			continue
		var other_id := b if a == id else a
		var other_name := String(CampNpcs.npc_of(other_id).get("name", ""))
		if other_name.is_empty():
			continue
		var cap_other := other_id
		host.detail_colophon_row.add_child(Facts.create_colophon_link(
			CopyFormat.meta(GameText.codex_ui("codex_v10.colophon.relations"), other_name),
			"NeighborRel_" + other_id,
			host._apply_ink_tab_skin,
			func():
				host.sound_requested.emit(CodexContract.SOUND_WOOD)
				host._cross_jump_to_neighbor(cap_other)
		))
		added = true
	host.detail_colophon_box.visible = added


static func _neighbor_relations_text(id: String) -> String:
	var parts: Array[String] = []
	for pair: Dictionary in CampNpcs.Ext.SOCIAL_PAIRS:
		var a := String(pair.get("a", ""))
		var b := String(pair.get("b", ""))
		if a != id and b != id:
			continue
		var other_id := b if a == id else a
		var other_name := String(CampNpcs.npc_of(other_id).get("name", ""))
		if other_name.is_empty():
			continue
		var rel := String(pair.get("relation", ""))
		parts.append("%s（%s）" % [other_name, rel] if not rel.is_empty() else other_name)
	return CopyFormat.join_meta(parts)


static func _clear_colophon(host: Control) -> void:
	if host.detail_colophon_row != null:
		for child in host.detail_colophon_row.get_children():
			host.detail_colophon_row.remove_child(child)
			child.queue_free()
	if host.detail_drops_row != null:
		for child in host.detail_drops_row.get_children():
			host.detail_drops_row.remove_child(child)
			child.queue_free()
	if host.detail_drops_box != null:
		host.detail_drops_box.hide()


static func _add_colophon_note(host: Control, text_val: String, accent := false) -> void:
	var lbl  := Label.new()
	UI.set_copy(lbl, text_val)
	Typography.apply(lbl, &"section" if accent else &"caption")
	lbl.add_theme_font_size_override("font_size", 11)
	UI.set_ink(lbl, UI.SEAL if accent else Color("7b6c58"))
	host.detail_colophon_row.add_child(lbl)


static func _refresh_colophon_for_entry(host: Control, is_monster: bool, enc_meta: Dictionary) -> void:
	if host.detail_colophon_box == null:
		return
	_clear_colophon(host)
	if is_monster:
		var stages: Array = enc_meta.get("stages", [])
		if stages.is_empty():
			host.detail_colophon_box.hide()
			return
		_add_colophon_note(host, GameText.codex_ui("codex_entry_presenter.refresh_colophon_for_entry"))
		var shown_regions: Array[int] = []
		var added  := 0
		for st_raw in stages:
			var st_idx  := int(st_raw)
			var reg  := GameCatalogView.expedition_region_of(st_idx)
			if shown_regions.has(reg) and stages.size() > 2:
				continue
			shown_regions.append(reg)
			var st_id  := GameCatalogView.expedition_stage_id_at(st_idx)
			var reg_name  := GameCatalogView.region_name(reg)
			var st_name  := GameCatalogView.expedition_stage_name_at(st_idx)
			var btn  := Button.new()
			btn.name = "SightingStage_%d" % st_idx
			UI.set_copy(btn, GameText.codex_ui("codex_entry_presenter.region_stage_fmt") % [CopyFormat.quote(reg_name), st_name])
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			Typography.apply(btn, &"caption", 11)
			host._apply_ink_tab_skin(btn, true)
			UI.set_ink(btn, Color("6f5b46"))
			btn.add_theme_color_override("font_hover_color", UI.SEAL)
			btn.pressed.connect(func():
				host.sound_requested.emit(CodexContract.SOUND_WOOD)
				host.expedition_stage_requested.emit(st_id))
			host.detail_colophon_row.add_child(btn)
			added += 1
			if added >= 2:
				break
		if stages.size() > added:
			_add_colophon_note(host, GameText.codex_ui("codex_entry_presenter.refresh_colophon_for_entry_2") % stages.size())
		if not shown_regions.is_empty():
			var first_reg := shown_regions[0]
			host.detail_colophon_row.add_child(Facts.create_colophon_link(
				CopyFormat.meta(GameText.codex_ui("codex_v10.colophon.regions"), GameCatalogView.region_name(first_reg)),
				"SightingRegion_%d" % first_reg,
				host._apply_ink_tab_skin,
				func():
					host.sound_requested.emit(CodexContract.SOUND_WOOD)
					host._cross_jump_to_region(first_reg),
				null,
				Color("3f5e5c")
			))
		var monster_drops := GameCatalogView.expedition_monster_drops(String(host.active_detail_id))
		if not monster_drops.is_empty():
			_add_colophon_note(host, GameText.codex_ui("codex_v10.colophon.monster_drops"))
			if host.detail_drops_row != null:
				var dlbl := Label.new()
				dlbl.theme_type_variation = &"WashiCaptionMuted"
				UI.set_copy(dlbl, GameText.codex_ui("codex_v10.colophon.monster_drops"))
				Typography.apply(dlbl, &"caption", 11)
				host.detail_drops_row.add_child(dlbl)
			for dr: Dictionary in monster_drops:
				var iid := String(dr.get("item_id", ""))
				var idef := GameCatalogView.bag_item_def(iid)
				var iname := String(idef.get("name", iid))
				if iid.is_empty() or iname.is_empty():
					continue
				var cb := func():
					host.sound_requested.emit(CodexContract.SOUND_WOOD)
					host._cross_jump_to_item(iid)
				var itex := UIIcons.item_at(iid, 18)
				host.detail_colophon_row.add_child(Facts.create_colophon_link(iname, "MonsterDrop_" + iid, host._apply_ink_tab_skin, cb, itex))
				if host.detail_drops_row != null:
					host.detail_drops_row.add_child(Facts.create_colophon_link(iname, "PageMonsterDrop_" + iid, host._apply_ink_tab_skin, cb, itex))
			if host.detail_drops_box != null:
				host.detail_drops_box.show()
		host.detail_colophon_box.show()
		return

	host.detail_colophon_box.hide()


static func _rebuild_action_chips(host: Control, id: String, masked: bool) -> void:
	for child in host.action_chips_box.get_children():
		host.action_chips_box.remove_child(child)
		child.queue_free()
	host.action_chips.clear()
	host.stage_projectile.clear_shot()
	host._stage_cycle_actions.clear()
	host._stage_cycle_cursor = 0
	host.action_bar.visible = not masked
	if masked or not host.library.entries.has(id):
		return

	var avail: Array[String] = []
	for entry in host.library.entries[id].animations:
		avail.append(String(entry.name))
	var def_act  := String(host.library.default_action(id))
	var sig_act  = host._signature_action_name(id)
	var battle_actions: Dictionary = BasicAttacks.data.get(id, {})

	var chosen: Array[String] = []
	if not def_act.is_empty() and avail.has(def_act):
		chosen.append(def_act)
	for candidate in avail:
		var is_attack := battle_actions.has(candidate) or candidate.begins_with("attack") or candidate in ATTACK_DEMOS
		if is_attack and not chosen.has(candidate) and not _effect_only(id, candidate):
			chosen.append(candidate)
	if avail.has(sig_act) and not chosen.has(sig_act) and not _effect_only(id, sig_act):
		chosen.append(sig_act)

	for act in chosen:
		if act != def_act:
			host._stage_cycle_actions.append(act)
	if host._stage_cycle_actions.is_empty() and not chosen.is_empty():
		host._stage_cycle_actions.append(chosen[0])

	for act in chosen:
		var is_sig  = (act == sig_act and act != def_act)
		var btn  := Button.new()
		btn.name = "ActionChip_" + act
		var base_label  := String(Library.ACTIONS.get(act, act))
		UI.set_copy(btn, "")
		btn.flat = true
		btn.toggle_mode = true
		btn.set_meta("ui_custom_feedback", true)
		btn.custom_minimum_size = Vector2(14, 14)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.set_meta("action_whisper", base_label)
		btn.set_meta("action_is_sig", is_sig)
		btn.set_meta("action_hovered", false)
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", UI.focus_ring())
		btn.draw.connect(func():
			var c := btn.size * 0.5
			var pressed := btn.button_pressed
			var hovered := bool(btn.get_meta("action_hovered", false))
			var sig := bool(btn.get_meta("action_is_sig", false))
			if pressed:
				var col := UI.SEAL if sig else Color("5c3f28")
				btn.draw_circle(c, 4.2, col)
				btn.draw_arc(c, 5.8, 0.0, TAU, 16, Color(col.r, col.g, col.b, 0.42), 1.0, true)
			else:
				var col := Color("9e4232", 0.65) if (sig and hovered) else (Color("5a4937", 0.72) if hovered else (Color("9e4232", 0.36) if sig else Color("8a7962", 0.44)))
				btn.draw_circle(c, 3.0 if hovered else 2.5, col))
		btn.mouse_entered.connect(func():
			btn.set_meta("action_hovered", true)
			btn.queue_redraw()
			host._show_whisper(btn.get_global_rect().get_center() + Vector2(0, -16), base_label))
		btn.mouse_exited.connect(func():
			btn.set_meta("action_hovered", false)
			btn.queue_redraw()
			host._hide_whisper())
		btn.pressed.connect(func():
			var is_boss  = host.active_volume == "monsters" and bool(GameCatalogView.codex_encounter_catalog().get(host.active_detail_id, {}).get("boss", false))
			var one_shot  = host._is_one_shot_demo(act)
			var demo_cue: String = host._demo_sound_for_action(act, is_boss)
			var defer_cue: bool = one_shot and host.stage_projectile.will_fire(host.active_detail_id, StringName(act))
			if not defer_cue:
				host.sound_requested.emit(demo_cue)
			if one_shot:
				host.habitat_stage.pulse_signature()
			host._play_stage_action(act, one_shot, false, demo_cue if defer_cue else "")
			host._animate_brush_stroke(btn))
		host.action_chips_box.add_child(btn)
		host.action_chips[act] = btn

	host._play_stage_action(def_act if not def_act.is_empty() else (chosen[0] if not chosen.is_empty() else "idle"), false)


static func _effect_only(id: String, action: String) -> bool:
	# These legacy effects share the actor's SpriteFrames instead of a child resource.
	return action in ["bomb", "poison"] or (action == "spore" and id == "Monsters/Swamp/Shaman")
