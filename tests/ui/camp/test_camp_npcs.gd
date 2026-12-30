extends RefCounted
## Verification suite for Camp NPCs:
## - 36 named townsfolk & village pets across Lv.1/6/12/21/30, 4-slot routines, home venues & night sleep
## - 12 festivals/events + 17 weathers bespoke moments, Ema paintings & festival headgear
## - Contextual CampNpcQuickMenu beside any clicked NPC + -5 bond wake penalty
## - Dual-stage Camp Upgrade Welcome & Entrance Ceremony (pending_welcome_tier + npc_welcome_ack)
## - All 7 camp venues (courtyard, storehouse, teahouse, residence, dojo, shrine, 3-wing veranda)
## - Codex 邻里卷 (36 entries, milestones codex_n_4..codex_n_36) & SaveStore persistence

const Data = preload("res://scripts/models/game_data.gd")
const LegacyCampModel = preload("res://tests/fixtures/legacy_camp_battle/model.gd")
const Model = preload("res://scripts/models/game_model.gd")
const CampNpcs = preload("res://scripts/models/neighbors/camp_npcs.gd")
const CampNpcContract = preload("res://scripts/contracts/camp_npc_contract.gd")
const Keepsakes = preload("res://scripts/models/neighbors/camp_npc_keepsakes.gd")
const KeepsakeIcons = preload("res://assets/icons/keepsakes/keepsake_icons.gd")
const NpcSprites = preload("res://scripts/views/camp/neighbors/camp_npc_sprites.gd")
const TeaArtifacts = preload("res://scripts/views/camp/neighbors/camp_tea_artifacts.gd")
const HoverPlacement = preload("res://scripts/views/shared/widgets/hover_placement.gd")
const Codex = preload("res://scripts/models/codex/codex.gd")
const NeighborSave = preload("res://scripts/services/save_validation/neighbors.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const GameViewScene = preload("res://scenes/ui/game_view.tscn")


func run(tree: SceneTree, check: Callable) -> void:
	_test_model_and_pacing(check)
	_test_hover_amounts(check)
	_test_hover_placement(check)
	_test_festivals_weather_sleep_and_welcome(check)
	_test_save_migration_and_validation(check)
	await _test_ui_and_codex_flow(tree, check)


func _test_hover_amounts(check: Callable) -> void:
	var npc_id := "blacksmith_genzo"
	var info := {"wish_pending": true, "bond_level": 4}
	var snapshot := {"gold": 0, "materials": {"iron": 0}, "camp_npcs": {"by_id": {npc_id: info}}}
	var gift := CampNpcs.action_plain_ui(npc_id, "gift", snapshot)
	var gift_cost := CampNpcs.action_cost_items(npc_id, "gift", snapshot)
	var entry := CampNpcs.npc_of(npc_id)
	check.call(gift.get("reward_amounts") == entry.wish_reward and not gift_cost.is_empty()
		and not bool(gift_cost[0].affordable) and not gift.has("bond"),
		"npc hover: wish preview uses authored resource counts and highlights inadequate stock")

	var lesson := CampNpcs.action_plain_ui(npc_id, "lesson", snapshot)
	var multiplier := CampNpcs.reward_mult_for("lesson", int(info.bond_level))
	var spec := CampNpcs.lesson_spec_of(npc_id)
	var costs := CampNpcs.action_cost_items(npc_id, "lesson", snapshot)
	check.call(lesson.get("reward_options", {}) == {
		"good": CampNpcs.scale_reward(spec.good_reward, multiplier),
		"great": CampNpcs.scale_reward(spec.great_reward, multiplier),
	} and costs.size() == 2 and costs[0].kind == "tea" and costs[1].kind == "iron",
		"npc hover: lesson lists exact possible outcomes and matching tea and iron costs")

	info.lesson_done_today = true
	lesson = CampNpcs.action_plain_ui(npc_id, "lesson", snapshot)
	check.call(not lesson.has("reward_options") and not lesson.has("reward_amounts")
		and CampNpcs.action_cost_items(npc_id, "lesson", snapshot).is_empty(),
		"npc hover: completed lesson no longer quotes a cost or resource reward")


func _test_hover_placement(check: Callable) -> void:
	var bounds := Rect2(12, 12, 1096, 676)
	var extent := Vector2(180, 64)
	var top_left := Rect2(14, 56, 60, 118)
	var bottom_right := Rect2(1040, 550, 60, 118)
	check.call(HoverPlacement.place(top_left, extent, bounds) == Vector2(12, 182),
		"hover: a three-row reward slip flips below the top-left tray and clears the left edge")
	check.call(HoverPlacement.place(top_left, Vector2(180, 24), bounds) == Vector2(12, 24),
		"hover: a one-row slip still fits above the same tray")
	check.call(HoverPlacement.place(bottom_right, extent, bounds) == Vector2(928, 478),
		"hover: a three-row slip stays above the bottom-right tray and clears the right edge")


func _test_model_and_pacing(check: Callable) -> void:
	check.call(CampNpcs.NPCS.size() == 36 and Codex.VOLUMES.size() == 3,
		"npc: catalog defines 36 named camp NPCs & pets across all tiers and registers 3 Codex volumes")

	# Verify high-craft 28x36 / 28x26 pixel sprites (idle/blink/react/sleep & silhouette) exist for all 36 NPCs
	var sprites_ok := true
	for entry in CampNpcs.NPCS:
		var sid := String(entry.id)
		var exp_sz := NpcSprites.sprite_size_for(sid)
		var t0 := NpcSprites.get_texture(sid, "idle_0", false)
		var tb := NpcSprites.get_texture(sid, "blink", false)
		var tr := NpcSprites.get_texture(sid, "react", false)
		var tsl := NpcSprites.get_texture(sid, "sleep", false)
		var ts := NpcSprites.get_texture(sid, "idle_0", true)
		if t0 == null or tb == null or tr == null or tsl == null or ts == null or t0.get_size() != Vector2(exp_sz):
			sprites_ok = false
			break
	check.call(sprites_ok,
		"npc art: CampNpcSprites generates valid 28x36/28x26 idle/blink/react/sleep & silhouette textures for all 36 NPCs")

	# Verify tier unlock counts: Lv.1=20, Lv.6=24 (+4), Lv.12=28 (+4), Lv.21=32 (+4), Lv.30=36 (+4)
	var count_at := func(lvl: int) -> int:
		var c := 0
		for e in CampNpcs.NPCS:
			if CampNpcs.is_unlocked(String(e.id), lvl):
				c += 1
		return c
	check.call(
		count_at.call(1) == 20
		and count_at.call(6) == 24
		and count_at.call(12) == 28
		and count_at.call(21) == 32
		and count_at.call(30) == 36
		and CampNpcs.tier_unlocked_npcs(6).size() == 4
		and CampNpcs.tier_unlocked_npcs(12).size() == 4
		and CampNpcs.tier_unlocked_npcs(21).size() == 4
		and CampNpcs.tier_unlocked_npcs(30).size() == 4,
		"npc: unlock tiers expand cleanly from 20 (Lv.1) -> 24 (Lv.6) -> 28 (Lv.12) -> 32 (Lv.21) -> 36 (Lv.30)")

	var model := Model.new()
	# The host date may grant a real-world festival on an ordinary camp day.
	model.calendar.real_world_festivals_enabled = false
	# Lv.1 locks Lv.6 (萤/辰吉/小梅/铃子), Lv.12 (玄海), Lv.21 (青岚), Lv.30 (藤乃)
	var locked_tea := model.availability("npc_interact", "tea_maiden_hotaru@greet")
	var locked_carp := model.availability("npc_interact", "carpenter_tatsukichi@greet")
	var locked_monk := model.availability("npc_interact", "monk_genkai@greet")
	var locked_21 := model.availability("npc_interact", "scholar_seiran@greet")
	var locked_30 := model.availability("npc_interact", "noble_lady_fuji@greet")
	var open_herb := model.availability("npc_interact", "herbalist_chizuru@greet")
	var open_drum := model.availability("npc_interact", "drummer_raizo@greet")
	check.call(not bool(locked_tea.ok) and not bool(locked_carp.ok) and not bool(locked_monk.ok)
		and not bool(locked_21.ok) and not bool(locked_30.ok)
		and bool(open_herb.ok) and bool(open_drum.ok),
		"npc: higher-tier camp NPCs require camp Lv.6 / Lv.12 / Lv.21 / Lv.30 while Lv.1 unlocks starter cast")

	# First greet on Day 1 grants +10 bond, daily token reward, records Codex 邻里卷 & unlocks npc_first_greet
	var gold_before := int(model.state.gold)
	var r_greet := model.execute("npc_interact", "innkeeper_osuzu@greet")
	check.call(bool(r_greet.ok) and bool(r_greet.newly_met) and int(r_greet.bond_delta) == CampNpcs.GREET_BOND
		and int(model.state.gold) > gold_before
		and bool(model.codex_snapshot().neighbors["innkeeper_osuzu"].met)
		and model.state.achievements.has("npc_first_greet"),
		"npc: first greeting records NPC in Codex 邻里卷, awards daily token and unlocks npc_first_greet")

	# Anti-spam pacing: repeating greet on the same camp day stays playful (ok=true) but adds 0 bond!
	var r_repeat := model.execute("npc_interact", "innkeeper_osuzu@greet")
	check.call(bool(r_repeat.ok) and bool(r_repeat.already_counted) and int(r_repeat.bond_delta) == 0
		and int(r_repeat.bond) == CampNpcs.GREET_BOND,
		"npc: repeating greet on the same camp day stays playful without granting extra bond")

	check.call(r_repeat.raw_verb == "greet" and r_repeat.verb == "repeat"
		and not r_repeat.newly_met and r_repeat.reward_text.is_empty() and r_repeat.custom_line.is_empty(),
		"npc: repeat feedback keeps the requested verb and carries no reward or line from the previous visit")

	# Advancing 1 camp day (1200s) re-enables daily greet bond gain (+10 -> Lv.1 初识)
	model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
	var r_day2 := model.execute("npc_interact", "innkeeper_osuzu@greet")
	check.call(bool(r_day2.ok) and not bool(r_day2.already_counted)
		and int(r_day2.bond_delta) == CampNpcs.GREET_BOND and int(r_day2.bond_level) == 1,
		"npc: advancing to the next camp day restores per-NPC daily greet bond gain")

	# Daily wish vs normal gift + same-day gift cap
	model.state.wood = 200
	model.state.gold = 500
	model.state.materials = {"iron": 20, "hide": 20, "dust": 20, "ash": 20, "amber": 20}
	var cur_day := model.journey_day()
	var wishes := CampNpcs.daily_wish_ids(cur_day, int(model.state.camp))
	check.call(wishes.size() == 2, "npc: daily wish selector picks 2 unlocked neighbors deterministically per camp day")
	var wish_id: String = wishes[0]
	var r_wish := model.execute("npc_interact", wish_id + "@gift")
	check.call(bool(r_wish.ok) and bool(r_wish.wish_hit) and int(r_wish.bond_delta) == CampNpcs.WISH_GIFT_BOND
		and not String(r_wish.reward_text).is_empty(),
		"npc: gifting a neighbor's Daily Wish grants +35 bond and a bonus return gift")
	var r_gift_again := model.availability("npc_interact", wish_id + "@gift")
	check.call(not bool(r_gift_again.ok),
		"npc: gifting the same neighbor a second time on the same camp day is blocked")

	# Free Tea-House Micro-Game ("雅玩"): +12..16 bond + reward, 1x/camp-day per NPC
	var r_play := model.execute("npc_interact", "shrine_kaede@play")
	var r_play_again := model.availability("npc_interact", "shrine_kaede@play")
	check.call(bool(r_play.ok) and int(r_play.bond_delta) >= CampNpcs.PLAY_BOND_BASE
		and not String(r_play.play_tag).is_empty() and not bool(r_play_again.ok),
		"npc: free daily tea-house micro-game grants bond & fortune tag once per camp day")

	# Daily Favor Barter ("茶亭小托付"): 2 unlocked neighbors/camp-day, +22 bond + barter reward
	var favors := CampNpcs.daily_favor_ids(cur_day, int(model.state.camp))
	check.call(favors.size() == 2, "npc: daily favor selector picks 2 unlocked neighbors per camp day")
	var favor_id: String = favors[0]
	var r_favor := model.execute("npc_interact", favor_id + "@favor")
	var r_favor_again := model.availability("npc_interact", favor_id + "@favor")
	check.call(bool(r_favor.ok) and int(r_favor.bond_delta) == CampNpcs.FAVOR_BOND
		and not String(r_favor.reward_text).is_empty() and not bool(r_favor_again.ok),
		"npc: completing a neighbor's Daily Favor grants +22 bond & barter reward once per camp day")

	# Camp-wide Tea Gathering ("全廊围炉煮茶"): costs 10 wood + 2 tea spirit, boosts all 20 Lv.1 unlocked neighbors +6
	var wood_before_party := int(model.state.wood)
	var tea_before_party := CampNpcs.tea_spirit_remaining(model.state, model.journey_day())
	var r_party := model.execute("npc_interact", "all@tea_party")
	var r_party_again := model.availability("npc_interact", "all@tea_party")
	check.call(model._camp_hub_context().occasion_kind != "festival"
		and int(model.state.wood) == wood_before_party - CampNpcs.tea_party_wood_cost(model.state)
		and bool(r_party.ok) and (r_party.guests as Array).size() == 20
		and int(r_party.bond_delta) == CampNpcs.TEA_PARTY_BOND and not bool(r_party_again.ok)
		and CampNpcs.tea_spirit_remaining(model.state, model.journey_day()) == tea_before_party - CampNpcs.TEA_PARTY_SPIRIT_COST,
		"npc: camp-wide Tea Gathering costs wood + 2 tea spirit and boosts all 20 Lv.1 unlocked neighbors +6 once per day")

	# New depth verbs (toast / lesson / rumor) + daily Tea Spirit (6/day) depletion & next-day refill
	model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
	check.call(CampNpcs.tea_spirit_remaining(model.state, model.journey_day()) == CampNpcs.TEA_SPIRIT_MAX,
		"npc: advancing to next camp day refills daily Tea Spirit to 6/6")
	var gold_before_toast := int(model.state.gold)
	# Toast unlocks at Lv.1, lesson at Lv.2: raise Genzo to 熟络 before the depth verbs.
	var gz_row := CampNpcs.entry_row(model.state, "blacksmith_genzo")
	gz_row["bond"] = maxi(int(gz_row.get("bond", 0)), 60)
	CampNpcs.ensure_state(model.state).entries["blacksmith_genzo"] = gz_row
	var r_toast := model.execute("npc_interact", "blacksmith_genzo@toast")
	var r_lesson := model.execute("npc_interact", "blacksmith_genzo@lesson")
	var tea_after_tl := CampNpcs.tea_spirit_remaining(model.state, model.journey_day())
	var r_rumor := model.execute("npc_interact", "storyteller_soan@rumor")
	check.call(bool(r_toast.ok) and int(r_toast.bond_delta) >= CampNpcs.TOAST_BOND_BASE
		and bool(r_lesson.ok) and int(r_lesson.bond_delta) >= CampNpcs.LESSON_BOND_BASE
		and tea_after_tl == CampNpcs.TEA_SPIRIT_MAX - 2
		and bool(r_rumor.ok) and int(r_rumor.bond_delta) == CampNpcs.RUMOR_BOND
		and not String(r_rumor.custom_line).is_empty()
		and CampNpcs.tea_spirit_remaining(model.state, model.journey_day()) == tea_after_tl
		and int(model.state.gold) != gold_before_toast,
		"npc: toast & lesson spend tea spirit + resources for deep rewards; rumor spends gold only and reveals camp intel")
	# Drain remaining 4 tea spirit on the same day -> next paid tea action is blocked, free repeat poke still works!
	model.execute("npc_interact", "innkeeper_osuzu@greet")
	model.execute("npc_interact", "shrine_kaede@greet")
	model.execute("npc_interact", "child_komame@greet")
	model.execute("npc_interact", "watchman_tetsuzo@greet")
	var blocked_by_tea := model.availability("npc_interact", "pet_mikan@greet")
	var free_repeat_ok := model.execute("npc_interact", "innkeeper_osuzu@greet")
	check.call(CampNpcs.tea_spirit_remaining(model.state, model.journey_day()) == 0
		and not bool(blocked_by_tea.ok) and bool(free_repeat_ok.ok) and bool(free_repeat_ok.already_counted),
		"npc: depleting all 6 daily Tea Spirit blocks new tea-cost actions while keeping 0-cost repeat poke open")

	# Raising both pets to Bond Lv.3 unlocks hidden secret npc_pet_whisperer (across camp days)
	for day_step in range(5):
		model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
		model.execute("npc_interact", "pet_mikan@gift")
		model.execute("npc_interact", "pet_kohaku@gift")
	check.call(model.state.achievements.has("npc_pet_whisperer"),
		"npc: raising both ginger cat Mikan and Shiba Kohaku to Bond Lv.3 unlocks secret npc_pet_whisperer")

	# Meeting all 36 neighbors at Lv.30 (advancing days as Tea Spirit refills) unlocks npc_meet_all & Codex milestones
	model.state.camp = 30
	var _greet_batch := 0
	for id in CampNpcs.all_ids():
		if CampNpcs.tea_spirit_remaining(model.state, model.journey_day()) <= 0:
			model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
		model.execute("npc_interact", id + "@greet")
		_greet_batch += 1
	for day_step in range(15):
		model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
		model.execute("npc_interact", "innkeeper_osuzu@greet")
		model.execute("npc_interact", "innkeeper_osuzu@gift")
	check.call(model.state.achievements.has("npc_meet_all") and model.state.achievements.has("npc_best_friend")
		and CampNpcs.bond_blessing_mult(model.state) > 1.0,
		"npc: meeting all 36 neighbors and reaching Lv.5 unlocks achievements and pure-positive bond warmth")

	var claim_10 := model.execute("claim_codex_milestone", "codex_n_10")
	var claim_14 := model.execute("claim_codex_milestone", "codex_n_14")
	var claim_24 := model.execute("claim_codex_milestone", "codex_n_24")
	var claim_36 := model.execute("claim_codex_milestone", "codex_n_36")
	check.call(bool(claim_10.ok) and bool(claim_14.ok) and bool(claim_24.ok) and bool(claim_36.ok)
		and model.state.codex.claimed_milestones.has("codex_n_36"),
		"npc: Codex 邻里卷 milestones codex_n_10, 14, 24 & 36 can be claimed once all 36 neighbors are met")


func _test_festivals_weather_sleep_and_welcome(check: Callable) -> void:
	# 1. All 12 festivals & special events surface bespoke moments, Ema art & festive rewards
	var all_occasions := [
		"new_year", "hanami", "tanabata", "summer_matsuri", "mid_autumn", "halloween", "christmas", "new_years_eve",
		"caravan_market", "lantern_night", "bonfire_feast", "starlight_watch",
	]
	var fest_ok := true
	for occ in all_occasions:
		var env := {"weather_mode": "clear", "phase": "day", "phenomenon": "", "occasion": String(occ)}
		var m := CampNpcs.active_moment_for("innkeeper_osuzu", env)
		var tex := TeaArtifacts.get_texture("ema_plaque", String(occ))
		var rew := CampNpcs.moment_reward_for("innkeeper_osuzu", "occasion:" + String(occ))
		if m.is_empty() or String(m.key) != ("occasion:" + String(occ)) or tex == null or rew.is_empty():
			fest_ok = false
			break
	check.call(fest_ok,
		"npc: all 12 festivals & special events expose bespoke moments, painted Ema plaques & festive rewards")

	# 2. Granular weather moments (7 rare weathers + rainbow) + contextual dialogue
	var sunshower_m := CampNpcs.active_moment_for("innkeeper_osuzu", {"weather_mode": "rain", "weather_key": "sunshower", "phase": "day", "occasion": ""})
	var frost_m := CampNpcs.active_moment_for("blacksmith_genzo", {"weather_mode": "clear", "weather_key": "hoarfrost", "phase": "day", "occasion": ""})
	var rb_env := {"weather_mode": "clear", "phase": "day", "phenomenon": "rainbow", "summer_sun": false, "occasion": ""}
	var rb_m := CampNpcs.active_moment_for("child_komame", rb_env)
	var rb_line := CampNpcs.contextual_line("child_komame", rb_env, "greet")
	var snow_line := CampNpcs.contextual_line("pet_kohaku", {"weather_mode": "light_snow", "phase": "day"}, "greet")
	check.call(String(sunshower_m.get("key", "")) == "weather:sunshower"
		and String(frost_m.get("key", "")) == "weather:hoarfrost"
		and String(rb_m.get("key", "")) == "rainbow"
		and rb_line.contains("彩虹") and snow_line.contains("雪") and rb_line.length() <= 24,
		"npc: granular weather & phenomenon moments and concise contextual lines work across weathers")

	# 3. Multi-building 4-slot routines & all 6 live building venues (including shrine) + storm indoor sheltering
	var routines_ok := true
	for id in CampNpcs.all_ids():
		var sum_txt := CampNpcs.schedule_summary_for(String(id))
		if sum_txt.is_empty() or not sum_txt.contains("晨") or not sum_txt.contains("夜"):
			routines_ok = false
			break
	var venues_populated := true
	var zero_clones := true
	for slot_min in [480.0, 780.0, 1080.0, 1380.0]:
		for clvl in [1, 12]:
			var seen_in_slot := {}
			for vid in ["courtyard", "storehouse", "teahouse", "residence", "dojo", "shrine"]:
				var cast := CampNpcs.venue_cast(String(vid), int(clvl), {"weather_mode": "clear", "minute": float(slot_min)})
				if cast.size() < 2:
					venues_populated = false
				for row in cast:
					var nid := String(row.id)
					if seen_in_slot.has(nid):
						zero_clones = false
					seen_in_slot[nid] = String(vid)
	var shelter_sched := CampNpcs.current_schedule_for("child_komame", {"weather_mode": "severe", "minute": 480.0})
	check.call(routines_ok and venues_populated and zero_clones and String(shelter_sched.venue) == "residence",
		"npc: all 36 NPCs have 4-slot routines, all 6 live venues stay populated (>=2) across all 4 slots with ZERO cross-venue clones & storms shelter kids indoors")

	# 4. Nighttime sleep detection & -5 bond wake penalty vs nocturnal roles
	var night_env := {"weather_mode": "clear", "phase": "late_night", "minute": 23.0 * 60.0}
	var osuzu_sleep := CampNpcs.is_sleeping("innkeeper_osuzu", night_env, Vector3(0.8, 0.0, 0.0))
	var watch_awake := not CampNpcs.is_sleeping("watchman_tetsuzo", night_env, Vector3(0.8, 0.0, 0.0))
	var ayane_awake := not CampNpcs.is_sleeping("lantern_ayane", night_env, Vector3(0.8, 0.0, 0.0))
	var wmodel := Model.new()
	wmodel.state.camp = 6
	wmodel.execute("npc_interact", "innkeeper_osuzu@greet") # bond = 10
	var r_wake := wmodel.execute("npc_interact", "innkeeper_osuzu@wake")
	check.call(osuzu_sleep and watch_awake and ayane_awake
		and bool(r_wake.ok) and bool(r_wake.woken)
		and int(r_wake.bond_delta) == -CampNpcs.WAKE_BOND_PENALTY
		and int(r_wake.bond) == (CampNpcs.GREET_BOND - CampNpcs.WAKE_BOND_PENALTY)
		and not String(r_wake.custom_line).is_empty(),
		"npc: non-nocturnal residents sleep at night while night-watch stay awake, and waking deducts -5 bond")

	# 5. Venue interactions across all 6 venues (including shrine)
	var vmodel := Model.new()
	vmodel.state.camp = 12
	var st_res := vmodel.execute("npc_interact", "blacksmith_genzo@venue:storehouse")
	var st_rep := vmodel.execute("npc_interact", "blacksmith_genzo@venue:storehouse")
	var th_res := vmodel.execute("npc_interact", "storyteller_soan@venue:teahouse")
	var rs_res := vmodel.execute("npc_interact", "innkeeper_osuzu@venue:residence")
	var dj_res := vmodel.execute("npc_interact", "drummer_raizo@venue:dojo")
	var sh_res := vmodel.execute("npc_interact", "shrine_kaede@venue:shrine")
	var cy_res := vmodel.execute("npc_interact", "child_komame@venue:courtyard")
	check.call(bool(st_res.ok) and int(st_res.bond_delta) == CampNpcs.VENUE_BOND
		and bool(st_rep.ok) and int(st_rep.bond_delta) == 0 and bool(st_rep.already_counted)
		and bool(th_res.ok) and bool(rs_res.ok) and bool(dj_res.ok) and bool(sh_res.ok) and bool(cy_res.ok)
		and String(st_res.play_tag) != String(sh_res.play_tag)
		and String(sh_res.venue_id) == "shrine",
		"npc: venue-specific interactions work across all 6 buildings including 功绩阁 (shrine)")

	# 6. Pending Camp Upgrade Welcome Tier & npc_welcome_ack
	var cmodel := Model.new()
	check.call(CampNpcs.pending_welcome_tier(cmodel.state, int(cmodel.state.camp)) == 0,
		"npc: Lv.1 starts with no pending upgrade welcome ceremony")
	cmodel.state.camp = 6
	check.call(CampNpcs.pending_welcome_tier(cmodel.state, int(cmodel.state.camp)) == 6,
		"npc: upgrading camp to Lv.6 queues pending_welcome_tier = 6")
	var ack_res := cmodel.execute("npc_welcome_ack", "6")
	check.call(bool(ack_res.ok) and CampNpcs.pending_welcome_tier(cmodel.state, int(cmodel.state.camp)) == 0
		and (cmodel.state.npc_bonds.welcomed_tiers as Array).has(6),
		"npc: npc_welcome_ack clears pending_welcome_tier and records tier 6 in welcomed_tiers")

	# 7. NPC 2.0: Live Social Pairs, Dramatic Dilemma (+22 winner / -3 pout), 4-Faction Blessings & Send-off Omamori Charm
	var smodel := LegacyCampModel.new()
	smodel.state.camp = 6
	# Pre-seed bond so pout -3 is verifiable cleanly, and Genzo is Lv.3 知交 for Omamori charm
	var sblock := CampNpcs.ensure_state(smodel.state)
	var genzo_r := CampNpcs.entry_row(smodel.state, "blacksmith_genzo")
	genzo_r["met"] = true
	genzo_r["bond"] = 100
	sblock.entries["blacksmith_genzo"] = genzo_r
	var shinta_r := CampNpcs.entry_row(smodel.state, "forge_hand_shinta")
	shinta_r["met"] = true
	shinta_r["bond"] = 20
	sblock.entries["forge_hand_shinta"] = shinta_r
	var mikan_r := CampNpcs.entry_row(smodel.state, "pet_mikan")
	mikan_r["met"] = true
	mikan_r["bond"] = 100
	sblock.entries["pet_mikan"] = mikan_r
	var fb := CampNpcs.faction_blessings(smodel.state)
	var morning_store_dils := CampNpcs.active_dilemmas_in_venue(smodel.state, "storehouse", 6, smodel.journey_day(), {"weather_mode": "clear", "minute": 480.0})
	var r_dil := smodel.execute("npc_interact", "all@dilemma:genzo_shinta:a")
	var r_dil_dup := smodel.availability("npc_interact", "all@dilemma:genzo_shinta:b")
	var r_charm := smodel.execute("npc_interact", "blacksmith_genzo@charm")
	var r_charm_dup := smodel.availability("npc_interact", "pet_mikan@charm")
	var charm_now := CampNpcs.active_charm(smodel.state, smodel.journey_day())
	var omamori_tex := TeaArtifacts.get_texture("omamori_charm", "b53e2e|f4d47c")
	check.call(
		float(fb.mat_bonus) > 0.0 and float(fb.scavenge_chance) > 0.0
		and not morning_store_dils.is_empty()
		and bool(r_dil.ok) and int(r_dil.bond_delta) == CampNpcs.DILEMMA_WIN_BOND
		and int(r_dil.partner_delta) == -CampNpcs.DILEMMA_POUT_PENALTY
		and int(CampNpcs.entry_row(smodel.state, "forge_hand_shinta").bond) == 17
		and (smodel.state.npc_bonds.seen_pairs as Array).has("genzo_shinta")
		and not bool(r_dil_dup.ok)
		and bool(r_charm.ok) and bool(charm_now.active) and String(charm_now.npc_id) == "blacksmith_genzo"
		and not bool(r_charm_dup.ok)
		and omamori_tex != null and omamori_tex.get_width() >= 24,
		"npc 2.0: social dilemmas (+22/-3 + seen_pairs), 4-faction blessings & daily Send-off Omamori charm work end-to-end")

	# SaveStore round-trip for NPC 2.0 fields (dilemmas_done, seen_pairs, charm_day, charm_npc_id)
	var guard_m := smodel.member_by_id("guard")
	var base_fg := Data.forge_gold_cost(guard_m)
	var disc_fg := smodel._effective_forge_gold_cost(guard_m)
	smodel.begin_battle()
	var base_atk := int(Data.stats(guard_m).atk)
	var charm_atk := int(smodel.allies[0].atk) if not smodel.allies.is_empty() else 0
	check.call(disc_fg < base_fg and charm_atk > base_atk,
		"npc 2.0: craft Lv.3 forge discount (%d < %d) and Blade Omamori atk boost (%d > %d) apply in live gameplay" % [disc_fg, base_fg, charm_atk, base_atk])
	var srt := SaveStore.validate(smodel.export_state())
	check.call(not srt.is_empty()
		and (srt.npc_bonds.seen_pairs as Array).has("genzo_shinta")
		and (srt.npc_bonds.dilemmas_done as Array).has("genzo_shinta")
		and String(srt.npc_bonds.charm_npc_id) == "blacksmith_genzo"
		and int(srt.npc_bonds.charm_day) == smodel.journey_day(),
		"npc 2.0: dilemmas_done, seen_pairs & active Send-off Omamori charm survive SaveStore round-trip")


func _test_save_migration_and_validation(check: Callable) -> void:
	var v9 := Data.starting_state(42)
	v9["version"] = 9
	v9.erase("npc_bonds")
	v9.codex.erase("neighbors")
	var validated := SaveStore.validate(v9)
	check.call(not validated.is_empty() and int(validated.version) == SaveStore.CURRENT_VERSION
		and validated.has("npc_bonds") and validated.codex.has("neighbors"),
		"npc: v9 save migrates cleanly with npc_bonds and codex.neighbors")

	# Round-trip v12 npc_bonds including tea_spirit, toast/lesson/rumor, wake_day and welcomed_tiers
	var model := Model.new()
	model.state.camp = 6
	model.state.gold = 300
	model.state.wood = 200
	model.state.materials = {"iron": 10, "hide": 10, "dust": 10, "ash": 10, "amber": 10}
	model.execute("npc_interact", "pet_mikan@greet")
	model.execute("npc_interact", "pet_mikan@gift")
	model.execute("npc_interact", "pet_mikan@play")
	model.execute("npc_interact", "pet_mikan@venue:residence")
	model.execute("npc_interact", "innkeeper_osuzu@greet")
	model.execute("npc_interact", "innkeeper_osuzu@wake")
	model.execute("npc_interact", "storyteller_soan@rumor")
	model.execute("npc_welcome_ack", "6")
	# Advance day so tea spirit refills cleanly, then test toast + lesson + tea_party round-trip
	model.state.game_seconds = float(model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
	var day2 := model.journey_day()
	var gz_rt := CampNpcs.entry_row(model.state, "blacksmith_genzo")
	gz_rt["bond"] = maxi(int(gz_rt.get("bond", 0)), 60)
	CampNpcs.ensure_state(model.state).entries["blacksmith_genzo"] = gz_rt
	model.execute("npc_interact", "blacksmith_genzo@toast")
	model.execute("npc_interact", "blacksmith_genzo@lesson")
	model.execute("npc_interact", "all@tea_party")
	var exported := model.export_state()
	var rt := SaveStore.validate(exported)
	check.call(not rt.is_empty()
		and int(rt.npc_bonds.entries["pet_mikan"].gift_day) == day2 - 1
		and int(rt.npc_bonds.entries["pet_mikan"].play_day) == day2 - 1
		and int(rt.npc_bonds.entries["pet_mikan"].venue_day) == day2 - 1
		and int(rt.npc_bonds.entries["innkeeper_osuzu"].wake_day) == day2 - 1
		and int(rt.npc_bonds.entries["blacksmith_genzo"].toast_day) == day2
		and int(rt.npc_bonds.entries["blacksmith_genzo"].lesson_day) == day2
		and int(rt.npc_bonds.entries["storyteller_soan"].rumor_day) == day2 - 1
		and int(rt.npc_bonds.tea_spirit_day) == day2
		and int(rt.npc_bonds.tea_spirit_used) == 4
		and (rt.npc_bonds.welcomed_tiers as Array).has(6)
		and int(rt.npc_bonds.venue_visits) == 1
		and int(rt.npc_bonds.tea_party_day) == day2
		and bool(rt.codex.neighbors["pet_mikan"].met),
		"npc: tea_spirit, toast/lesson/rumor, wake_day, welcomed_tiers and tea_party survive SaveStore round-trip")

	# Tamper rejection: unknown NPC id in npc_bonds
	var bad := exported.duplicate(true)
	bad.npc_bonds.entries["ghost_npc_999"] = {"met": true, "bond": 999, "talks": 1, "gifts": 0, "stories": 0}
	check.call(SaveStore.validate(bad).is_empty(),
		"npc: SaveStore rejects unknown NPC ids in npc_bonds")


func _test_ui_and_codex_flow(tree: SceneTree, check: Callable) -> void:
	var model := Model.new()
	model.state.gold = 300
	model.state.wood = 200
	model.execute("npc_interact", "pet_mikan@greet")
	model.execute("npc_interact", "innkeeper_osuzu@greet")
	var snap := model.snapshot()

	var game := GameViewScene.instantiate()
	tree.root.add_child(game)
	await tree.process_frame
	game.pages.camp.set_motion_enabled(false)
	game.render(snap)
	await tree.process_frame

	# 1. Courtyard exposes visible 4th landmark Hotspot_neighbors + strolling courtyard neighbors
	game.camp_dock.nav.camp.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	var camp_page = game.pages.camp
	camp_page._layout_stage_objects()
	var h_neigh: Button = camp_page._hotspot_buttons.get("neighbors", null)
	var h_house: Button = camp_page._hotspot_buttons.get("expansion", null)
	var h_store: Button = camp_page._hotspot_buttons.get("store", null)
	var h_visit: Button = camp_page._hotspot_buttons.get("visitors", null)
	var no_overlap := h_neigh != null and h_neigh.visible \
		and not Rect2(h_neigh.position, h_neigh.size).intersects(Rect2(h_store.position, h_store.size)) \
		and not Rect2(h_neigh.position, h_neigh.size).intersects(Rect2(h_visit.position, h_visit.size))
	check.call(h_neigh != null and h_neigh.visible and h_neigh.get_node("Plaque").text == "茶亭"
		and h_house != null and no_overlap,
		"npc ui: 本阵 Courtyard mounts visible 4th landmark '茶亭' cleanly separated from other buildings")

	var cy_npcs = camp_page.courtyard_neighbors
	var cy_clear: bool = cy_npcs != null and bool(cy_npcs.visible) and (cy_npcs.active_npc_ids() as Array).size() >= 3
	check.call(cy_clear,
		"npc ui: 本阵 Courtyard mounts 3-4 living 28x36 strolling neighbors")

	# 1b. Contextual QuickMenu: minimalist cost-only hover, zero duplicate tooltips, 1-click NPC switch & Esc close
	var cy_ids: Array = cy_npcs.active_npc_ids()
	var cy_first: String = String(cy_ids[0])
	var cy_second: String = String(cy_ids[1])
	cy_npcs.open_quick_menu_for(cy_first)
	await tree.process_frame
	var qm = cy_npcs.quick_menu
	var qm_open: bool = qm != null and qm.is_open and not qm.is_sleeping_mode()
	var cost_only_ok: bool = qm._play_btn.tooltip_text == "" and qm._play_btn.badge_text == "" \
		and not qm._play_btn.cost_items.is_empty() and qm._codex_btn.cost_items.is_empty()
	# 1-click direct switch to the second courtyard NPC without closing first
	var second_hit: Control = null
	for a in cy_npcs.actors:
		if String(a.npc_id) == cy_second:
			second_hit = a.hit_ctrl
			break
	var switched_in_one: bool = second_hit != null \
		and bool(cy_npcs._handle_quick_menu_outside_click(second_hit.position + second_hit.size * 0.5)) \
		and qm.is_open and qm.current_npc_id == cy_second
	var esc_closed: bool = camp_page.handle_escape() and not qm.is_open
	check.call(qm_open and cost_only_ok and switched_in_one and esc_closed,
		"npc ui: QuickMenu exposes pure cost-only artifacts (zero spoiler badges/tooltips), 1-click NPC switching & Esc close")

	game._services().pages.mount_page("achievements")
	# 1c. Multi-building scheduled roaming NPCs mount cleanly in all 5 indoor buildings including 功绩阁 (shrine)
	var multi_venue_ok: bool = camp_page.storehouse_neighbors != null \
		and (camp_page.storehouse_neighbors.active_npc_ids() as Array).size() >= 2 \
		and camp_page.teahouse_neighbors != null \
		and (camp_page.teahouse_neighbors.active_npc_ids() as Array).size() >= 2 \
		and game.pages.roster.residence_neighbors != null \
		and (game.pages.roster.residence_neighbors.active_npc_ids() as Array).size() >= 2 \
		and game.pages.pvp.dojo_neighbors != null \
		and (game.pages.pvp.dojo_neighbors.active_npc_ids() as Array).size() >= 2 \
		and game.achievement_page.shrine_neighbors != null \
		and (game.achievement_page.shrine_neighbors.active_npc_ids() as Array).size() >= 2
	check.call(multi_venue_ok,
		"npc ui: scheduled roaming neighbors mount cleanly in 土藏库房, 招贤茶寮, 居所町家, 道场 and 功绩阁")

	# 1d. Camp Upgrade Welcome Entrance Ceremony activates on first Courtyard view when pending_welcome_tier == 6
	model.state.camp = 6
	game.render(model.snapshot())
	await tree.process_frame
	var cer_active: bool = camp_page.welcome_ceremony != null and camp_page.welcome_ceremony.is_active \
		and camp_page.welcome_ceremony.active_tier == 6 and camp_page.welcome_ceremony._newcomers.size() == 4
	var cer_esc: bool = camp_page.handle_escape() and not camp_page.welcome_ceremony.is_active
	check.call(cer_active and cer_esc,
		"npc ui: upgrading camp to Lv.6 triggers Courtyard CampWelcomeCeremony with 4 newcomers and dismisses on Esc")

	# 2. Desktop CampDock villagers: MOUSE_FILTER_IGNORE, pick_npc_at, hover nameplate & commuter click
	var dock = game.camp_dock
	dock.calendar.season_override = 0
	dock.calendar.weather_override = 0
	dock.preview_clock(11 * 60)
	dock.refresh_environment()
	dock.villagers.snap_to_environment()
	await tree.process_frame
	var cat_pos := Vector2.ZERO
	for pet in dock.villagers.pets:
		if String(pet.get("kind", "")) == "cat":
			cat_pos = Vector2(pet.get("pos", pet.base_pos))
	var picked: String = dock.villagers.pick_npc_at(cat_pos)
	dock.villagers.set_hovered_npc(picked)
	var commuter_hit := false
	for c in dock.villagers.commuters:
		if String(c.get("state", "inside")) != "inside" and float(c.get("alpha", 0.0)) >= 0.5:
			commuter_hit = dock.villagers.interact_commuter_at(Vector2(float(c.x), float(c.y)))
			if commuter_hit:
				break
	check.call(dock.villagers.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and picked == "pet_mikan" and dock.villagers.hovered_npc_id == "pet_mikan"
		and dock.has_signal("npc_quick_greet_requested") and commuter_hit,
		"npc ui: CampVillagers resolves named NPCs, exposes quick greet & passing commuters respond on click")

	# 3. 3-Wing Veranda hosts all 36 portraits (12 per wing), auto-switches wings & renders all 12 artifact shapes + cost icons
	dock.npc_clicked.emit("pet_mikan")
	await tree.process_frame
	var npanel = camp_page.neighbors_panel
	var play_r: Rect2 = Rect2(npanel.dossier._play_btn.global_position, npanel.dossier._play_btn.size)
	var gift_r: Rect2 = Rect2(npanel.dossier._gift_btn.global_position, npanel.dossier._gift_btn.size)
	var tray_ok: bool = play_r.size.x >= 70.0 and gift_r.size.x >= 70.0 and not play_r.intersects(gift_r) and absf(play_r.position.y - gift_r.position.y) < 4.0
	var dossier_clean_ok: bool = npanel.dossier._play_btn.tooltip_text == "" and npanel.dossier._gift_btn.badge_text == "" \
		and not npanel.dossier._gift_btn.cost_items.is_empty() and npanel.tea_party_btn.cost_items.size() == 2
	var table_r: Rect2 = Rect2(npanel.dossier_slot.position, npanel.dossier_slot.size)
	var brazier_r: Rect2 = Rect2(npanel.tea_party_btn.position, npanel.tea_party_btn.size)
	var table_geo_ok: bool = table_r.size.x >= 700.0 and table_r.position.y > 460.0 \
		and not table_r.intersects(brazier_r) and float(npanel.stage.offset_top) < -40.0
	var all_art_ok := TeaArtifacts.get_cost_icon("tea") != null and TeaArtifacts.get_cost_icon("bond") != null
	for akind in ["seal_hanko", "teacup_poke", "omikuji_box", "furoshiki_bundle", "favor_scroll", "ema_plaque", "codex_book", "brazier_kettle", "wake_bell", "sake_cup", "craft_lesson", "rumor_fan", "omamori_charm", "keepsake_box"]:
		var atex: Texture2D = TeaArtifacts.get_texture(String(akind), "normal")
		if atex == null or atex.get_width() < 24 or atex.get_height() < 24:
			all_art_ok = false
			break
	var wing1_id := ""
	for idx in range(12, 24):
		var cid := String(CampNpcs.NPCS[idx].id)
		if CampNpcs.is_unlocked(cid, 6):
			wing1_id = cid
			break
	npanel.select_npc(wing1_id, false)
	var switched_wing: bool = not wing1_id.is_empty() and int(npanel.stage.current_wing) == 1
	var shoji_linear_ok: bool = npanel.stage.can_slide_left() and npanel.stage.can_slide_right() \
		and npanel.stage.step_wing(-1, false) and int(npanel.stage.current_wing) == 0 and not npanel.stage.can_slide_left() \
		and npanel.stage.step_wing(1, false) and npanel.stage.step_wing(1, false) and int(npanel.stage.current_wing) == 2 and not npanel.stage.can_slide_right()
	check.call(game.active_page == "camp" and camp_page.active_drawer == "neighbors"
		and npanel.visible and npanel.dossier_open and switched_wing and shoji_linear_ok
		and npanel.stage != null and npanel.stage._portraits.size() == 36
		and npanel.tea_party_btn != null and npanel.tea_party_btn.visible
		and not camp_page.courtyard_neighbors.visible
		and tray_ok and dossier_clean_ok and table_geo_ok and all_art_ok,
		"npc ui: 3-wing 町街茶亭暖廊 hosts all 36 portraits, linear Shoji sliding doors, pure cost-chip artifacts & all 12 craft objects")

	# 4. Two-step Esc & Codex 邻里卷 (36 entries, silhouettes & Visit jump)
	check.call(camp_page.handle_escape() and not npanel.dossier_open and camp_page.active_drawer == "neighbors",
		"npc ui: first Esc in 町街茶亭 closes the Lacquer Tea Table while staying in the Veranda")

	npanel.select_npc("pet_mikan", false)
	await tree.process_frame
	npanel.dossier._codex_btn.pressed.emit()
	await tree.process_frame
	var cpage = game.codex_page
	check.call(game.active_page == "codex" and cpage.active_volume == "neighbors"
		and cpage.active_detail_id == "pet_mikan" and cpage.is_detail_open(),
		"npc ui: jumping from 茶札 opens Codex 邻里卷 drawer")

	cpage.close_detail()
	await tree.process_frame
	var unmet_cap: String = String(cpage.cards["blacksmith_genzo"].caption.text)
	check.call(cpage.cards.size() == 36 and cpage.tally_label.text.contains("2 / 36")
		and cpage.cards["pet_mikan"].caption.text == "蜜柑"
		and not unmet_cap.is_empty() and not unmet_cap.contains("源造")
		and cpage.cards["blacksmith_genzo"].npc_portrait.masked,
		"npc ui: Codex 邻里卷 renders all 36 entries with color met NPCs and masked silhouettes for unmet ones")

	cpage.open_entry("neighbors", "blacksmith_genzo")
	await tree.process_frame
	cpage.detail_visit_btn.pressed.emit()
	await tree.process_frame
	check.call(game.active_page == "camp" and camp_page.active_drawer == "neighbors"
		and npanel.selected_npc_id == "blacksmith_genzo" and npanel.dossier_open,
		"npc ui: clicking 去拜访 in Codex jumps straight to that NPC in 町街茶亭暖廊")

	# 5. Lv.5 Max-Bond Exclusive Keepsakes (36 items, 36 bespoke 32x32 icons, 0-cost ritual, 3-slot equip, QoL bonuses & SaveStore round-trip)
	var all_36_ks_ok := Keepsakes.KEEPSAKES.size() == 36
	var seen_ks_ids := {}
	for entry in CampNpcs.NPCS:
		var ks := Keepsakes.keepsake_of_npc(String(entry.id))
		if ks.is_empty() or seen_ks_ids.has(String(ks.id)):
			all_36_ks_ok = false
			break
		seen_ks_ids[String(ks.id)] = true
		var ktex: Texture2D = KeepsakeIcons.texture(String(ks.id))
		if ktex == null or ktex.get_width() != 32 or ktex.get_height() != 32:
			all_36_ks_ok = false
			break
	check.call(all_36_ks_ok, "keepsake catalog: all 36 NPCs have unique Lv.5 keepsakes with valid 32x32 pixel icons")

	var kmodel := Model.new()
	kmodel.state.camp = 30
	kmodel.state.gold = 9999
	kmodel.state.wood = 9999
	# Lv.4 cannot claim keepsake
	var kb := CampNpcs.ensure_state(kmodel.state)
	kb.entries["innkeeper_osuzu"] = {"met": true, "bond": 299}
	kb.entries["blacksmith_genzo"] = {"met": true, "bond": 300}
	kb.entries["storyteller_soan"] = {"met": true, "bond": 300}
	kb.entries["shrine_kaede"] = {"met": true, "bond": 300}
	kb.entries["tea_maiden_hotaru"] = {"met": true, "bond": 300}
	var lv4_fail := kmodel.execute("npc_interact", "innkeeper_osuzu@keepsake")
	check.call(not bool(lv4_fail.ok), "keepsake ritual: Lv.4 neighbor cannot claim Lv.5 keepsake")

	# Lv.5 claims at 0 cost (tea spirit unchanged), duplicate claim blocked
	var tea_before := CampNpcs.tea_spirit_remaining(kmodel.state, kmodel.journey_day())
	var claim_genzo := kmodel.execute("npc_interact", "blacksmith_genzo@keepsake")
	var tea_after := CampNpcs.tea_spirit_remaining(kmodel.state, kmodel.journey_day())
	var dup_fail := kmodel.execute("npc_interact", "blacksmith_genzo@keepsake")
	check.call(bool(claim_genzo.ok) and tea_before == tea_after and not bool(dup_fail.ok)
		and Keepsakes.is_npc_claimed(kmodel.state, "blacksmith_genzo")
		and CampNpcs.action_cost_items("blacksmith_genzo", "keepsake", kmodel.snapshot()).is_empty(),
		"keepsake ritual: Lv.5 claims at 0 cost, grants keepsake, and blocks duplicate claim")

	# Claim 3 more keepsakes -> test 3-slot equip cap, unequip toggle & live QoL bonuses (tea_spirit_max + forge_discount)
	kmodel.execute("npc_interact", "storyteller_soan@keepsake")
	kmodel.execute("npc_interact", "shrine_kaede@keepsake")
	kmodel.execute("npc_interact", "tea_maiden_hotaru@keepsake")
	var ks_genzo := String(Keepsakes.keepsake_of_npc("blacksmith_genzo").id)
	var ks_soan := String(Keepsakes.keepsake_of_npc("storyteller_soan").id)
	var ks_kaede := String(Keepsakes.keepsake_of_npc("shrine_kaede").id)
	var ks_hotaru := String(Keepsakes.keepsake_of_npc("tea_maiden_hotaru").id)
	var eq1 := kmodel.execute("bag_equip_keepsake", ks_genzo)
	var eq2 := kmodel.execute("bag_equip_keepsake", ks_soan)
	var eq3 := kmodel.execute("bag_equip_keepsake", ks_hotaru)
	var eq4_cap := kmodel.execute("bag_equip_keepsake", ks_kaede)
	var tea_cap_boosted := CampNpcs.tea_spirit_max(kmodel.state)
	var unq := kmodel.execute("bag_equip_keepsake", ks_soan)
	var eq4_after := kmodel.execute("bag_equip_keepsake", ks_kaede)
	var ksb := Keepsakes.total_bonuses(kmodel.state)
	check.call(bool(eq1.ok) and bool(eq2.ok) and bool(eq3.ok) and not bool(eq4_cap.ok)
		and bool(unq.ok) and bool(eq4_after.ok)
		and Keepsakes.equipped_ids(kmodel.state).size() == 3
		and tea_cap_boosted >= CampNpcs.TEA_SPIRIT_MAX + 1
		and float(ksb.get("forge_discount", 0.0)) >= 0.09,
		"keepsake equip & bonuses: 3-slot cap, toggle unequip, +1 Tea Spirit cap & forge discount active")

	# Tea Table UI displays 0-cost keepsake_box at Lv.5 unclaimed and hides it after claim
	var ui_nb := CampNpcs.ensure_state(model.state)
	ui_nb.entries["blacksmith_genzo"] = {"met": true, "bond": 300}
	npanel.present(model.snapshot())
	npanel.select_npc("blacksmith_genzo", false)
	await tree.process_frame
	var ks_btn_before: bool = npanel.dossier._keepsake_btn.visible and npanel.dossier._keepsake_btn.cost_items.is_empty()
	model.execute("npc_interact", "blacksmith_genzo@keepsake")
	npanel.present(model.snapshot())
	npanel.select_npc("blacksmith_genzo", false)
	await tree.process_frame
	var ks_btn_after: bool = not npanel.dossier._keepsake_btn.visible
	check.call(ks_btn_before and ks_btn_after,
		"keepsake ui: 0-cost keepsake_box appears on Tea Table at Lv.5 and clears cleanly after claiming")

	# SaveStore round-trip & tamper validation
	var saved_ks: Dictionary = NeighborSave.validate_bonds(kmodel.state.npc_bonds, 30)
	var bad_unknown: Dictionary = kmodel.state.npc_bonds.duplicate(true)
	bad_unknown["keepsakes"] = ["ks_hacked_fake"]
	var bad_over_eq: Dictionary = kmodel.state.npc_bonds.duplicate(true)
	bad_over_eq["equipped_keepsakes"] = [ks_genzo, ks_soan, ks_kaede, ks_hotaru]
	check.call(not saved_ks.is_empty() and (saved_ks.get("keepsakes", []) as Array).size() == 4
		and (saved_ks.get("equipped_keepsakes", []) as Array).size() == 3
		and NeighborSave.validate_bonds(bad_unknown, 30).is_empty()
		and NeighborSave.validate_bonds(bad_over_eq, 30).is_empty(),
		"keepsake save: SaveStore persists owned & equipped keepsakes and rejects tampered data")

	var contract_errs := CampNpcContract.validate_snapshot(kmodel.snapshot().camp_npcs)
	check.call(contract_errs.is_empty(),
		"npc contract: CampNpcContract.validate_snapshot() passes with zero errors (%s)" % str(contract_errs))

	# ── Polish & Bugfix Regression Suite (36 crests, Forge/Shop venues, 8-bead QuickMenu, copy guards, multi-tier welcome) ──
	var all_36_crests := true
	var copy_clean := true
	for entry in CampNpcs.NPCS:
		var nid := String(entry.id)
		if not npanel.dossier.CREST_GLYPHS.has(nid):
			all_36_crests = false
		if String(entry.get("bio", "")).strip_edges().is_empty() or String(entry.get("personality", "")).strip_edges().is_empty():
			copy_clean = false
		var ks_e := Keepsakes.keepsake_of_npc(nid)
		if String(ks_e.get("quote", "")).length() > 18 or String(ks_e.get("quote", "")).contains("（"):
			copy_clean = false
		var greets: Dictionary = entry.get("greetings", {})
		for gk in greets:
			if String(greets[gk]).contains("（"):
				copy_clean = false
	check.call(all_36_crests, "npc polish: all 36 NPCs have bespoke Hanko crests in CampNeighborDossier.CREST_GLYPHS")
	check.call(copy_clean, "npc polish: all 36 NPCs have a bio and personality, with concise keepsake quotes and no parenthetical narration in greetings")

	# Forge & Shop venues + 7-arg QuickMenu with 8 Tea-Spirit beads
	var fmodel := Model.new()
	fmodel.state.camp = 30
	fmodel.state.gold = 9999
	fmodel.state.wood = 9999
	var forge_res := fmodel.execute("npc_interact", "blacksmith_genzo@venue:forge")
	var shop_res := fmodel.execute("npc_interact", "innkeeper_osuzu@venue:shop")
	check.call(bool(forge_res.ok) and bool(shop_res.ok),
		"npc venues: forge (Genzo) & shop (Osuzu) venue interactions succeed cleanly")

	# Multi-tier welcome queue (Lv.1 -> Lv.12 queues tier 6 first, then tier 12 after ack)
	var mt_model := Model.new()
	mt_model.state.camp = 12
	var t_first := CampNpcs.pending_welcome_tier(mt_model.state, int(mt_model.state.camp))
	mt_model.execute("npc_welcome_ack", "6")
	var t_second := CampNpcs.pending_welcome_tier(mt_model.state, int(mt_model.state.camp))
	mt_model.execute("npc_welcome_ack", "12")
	var t_done := CampNpcs.pending_welcome_tier(mt_model.state, int(mt_model.state.camp))
	check.call(t_first == 6 and t_second == 12 and t_done == 0,
		"npc welcome: jumping Lv.1->Lv.12 queues tier 6 then tier 12 without skipping newcomers")

	# Keepsake active bonus summary helper + 8-bead QuickMenu 7-arg layout check
	var summary_tags := Keepsakes.active_bonus_summary(kmodel.state)
	check.call(not summary_tags.is_empty(),
		"keepsakes summary: CampNpcKeepsakes.active_bonus_summary() formats live bonuses cleanly")

	var qm_test := preload("res://scripts/views/camp/neighbors/camp_npc_quick_menu.gd").new()
	tree.root.add_child(qm_test)
	qm_test.size = Vector2(1120, 700)
	# Give 2 tea_spirit_max keepsakes (so _tea_max == 8!)
	var k8 := Model.new()
	k8.state.camp = 30
	var kb8 := CampNpcs.ensure_state(k8.state)
	kb8.entries["storyteller_soan"] = {"met": true, "bond": 300}
	kb8.entries["monk_genkai"] = {"met": true, "bond": 300}
	kb8.entries["blacksmith_genzo"] = {"met": true, "bond": 300}
	k8.execute("npc_interact", "storyteller_soan@keepsake")
	k8.execute("npc_interact", "monk_genkai@keepsake")
	k8.execute("bag_equip_keepsake", "ks_storyteller_soan")
	k8.execute("bag_equip_keepsake", "ks_monk_genkai")
	qm_test.open_near(Vector2(560, 420), k8.snapshot(), "blacksmith_genzo", "forge", {}, Vector3.ZERO, "锻造 −10% 金")
	await tree.process_frame
	check.call(qm_test.is_open and qm_test.perk_badge_text == "锻造 −10% 金" and qm_test._tea_max == 8 and qm_test._tray.size.x >= 320.0,
		"npc quickmenu: 7-arg open_near renders perk_badge_text cleanly with 8 celadon Tea-Spirit beads")
	qm_test.queue_free()

	# ── NPC 3.0: bond-tier dialogue, camp news, bond-gated verbs & Lv.4 generous rewards ──
	var Lines := preload("res://scripts/models/neighbors/camp_npc_lines.gd")
	var lines_ok := not CampNpcs.NPCS.is_empty()
	for entry in CampNpcs.NPCS:
		var row_l: Array = entry.get("bond_lines", [])
		if row_l.size() != 5:
			lines_ok = false
			continue
		for ln in row_l:
			if String(ln).length() > 16 or String(ln).contains("（"):
				lines_ok = false
		if String(row_l[0]) == String(row_l[2]):
			lines_ok = false
	for nk in Lines.NEWS_KINDS:
		for grp in CampNpcs.GROUPS:
			var nl := Lines.news_line(String(nk), String(grp))
			if nl.is_empty() or nl.length() > 16 or nl.contains("（"):
				lines_ok = false
	check.call(lines_ok, "npc 3.0: all 36 NPCs have 3 bond-tier greetings + 2 rotating pokes and 16 camp-news lines (<=16 chars, no parentheses)")

	var t_env := {"weather_mode": "clear", "phase": "day"}
	var stranger_seen := {}
	var friend_seen := {}
	for d in range(1, 8):
		stranger_seen[CampNpcs.contextual_line("innkeeper_osuzu", t_env, "greet", 0, 0, d)] = true
		friend_seen[CampNpcs.contextual_line("innkeeper_osuzu", t_env, "greet", 0, 5, d)] = true
	var pokes_seen := {}
	for i in range(3):
		pokes_seen[CampNpcs.contextual_line("innkeeper_osuzu", t_env, "repeat", i, 3, 1)] = true
	var legacy_line := CampNpcs.contextual_line("innkeeper_osuzu", t_env, "greet")
	check.call(stranger_seen.has(Lines.tier_line("innkeeper_osuzu", 0)) and friend_seen.has(Lines.tier_line("innkeeper_osuzu", 5))
		and not stranger_seen.has(Lines.tier_line("innkeeper_osuzu", 5)) and pokes_seen.size() == 3
		and legacy_line == String(CampNpcs.npc_of("innkeeper_osuzu").greetings.clear),
		"npc 3.0: greetings shift tone with bond tier, repeat pokes rotate, legacy 3-arg calls stay unchanged")

	var g_model := Model.new()
	g_model.state.camp = 30
	g_model.state.gold = 9999
	g_model.state.wood = 9999
	g_model.state.materials = {"iron": 50, "hide": 50, "dust": 50, "ash": 50, "amber": 50}
	var gate_toast0 := g_model.availability("npc_interact", "well_goro@toast")
	var gate_lesson0 := g_model.availability("npc_interact", "well_goro@lesson")
	var gb := CampNpcs.ensure_state(g_model.state)
	gb.entries["well_goro"] = {"met": true, "bond": 20}
	var gate_toast1 := g_model.availability("npc_interact", "well_goro@toast")
	var gate_lesson1 := g_model.availability("npc_interact", "well_goro@lesson")
	gb.entries["well_goro"] = {"met": true, "bond": 50}
	var gate_lesson2 := g_model.availability("npc_interact", "well_goro@lesson")
	var hidden_lv0 := CampNpcs.curated_extra_verbs("well_goro", false, false, 3, 0)
	var shown_lv2 := CampNpcs.curated_extra_verbs("well_goro", false, false, 3, 2)
	check.call(not bool(gate_toast0.ok) and not bool(gate_lesson0.ok) and bool(gate_toast1.ok) and not bool(gate_lesson1.ok) and bool(gate_lesson2.ok)
		and not hidden_lv0.has("toast") and not hidden_lv0.has("lesson") and shown_lv2.has("toast") and shown_lv2.has("lesson"),
		"npc 3.0: toast unlocks at Lv.1 and lesson at Lv.2 in both model validation and curated table artifacts")

	# Lv.4 generous: venue reward doubles vs Lv.3 for the same spec
	gb.entries["steward_kurobe"] = {"met": true, "bond": 100}
	var gold_a := int(g_model.state.gold)
	g_model.execute("npc_interact", "steward_kurobe@venue:storehouse")
	var gain_lv3 := int(g_model.state.gold) - gold_a
	gb.entries["steward_kurobe"] = {"met": true, "bond": 180}
	g_model.state.game_seconds = float(g_model.state.game_seconds) + float(Data.CAMP_DAY_SECONDS)
	var gold_b := int(g_model.state.gold)
	g_model.execute("npc_interact", "steward_kurobe@venue:storehouse")
	var gain_lv4 := int(g_model.state.gold) - gold_b
	check.call(gain_lv3 > 0 and gain_lv4 == gain_lv3 * CampNpcs.GENEROUS_REWARD_MULT
		and CampNpcs.reward_mult_for("favor", 5) == 1 and CampNpcs.reward_mult_for("play", 4) == 2,
		"npc 3.0: Lv.4 莫逆 doubles tea-spirit interaction rewards (venue x2) while favor barter stays x1")

	# Camp news: recruiting today makes the first daily greeting carry a faction congratulation
	var n_model := Model.new()
	n_model.state.camp = 30
	CampNpcs.record_news(n_model.state, "recruit", n_model.journey_day())
	CampNpcs.record_news(n_model.state, "expedition", n_model.journey_day())
	var g_first := n_model.execute("npc_interact", "blacksmith_genzo@greet")
	var g_again := n_model.execute("npc_interact", "blacksmith_genzo@greet")
	var news_line := CampNpcs.feedback_line(g_first, t_env)
	check.call(String(g_first.news_kind) == "recruit" and news_line == Lines.news_line("recruit", "artisan")
		and String(g_again.news_kind).is_empty() and String(g_again.verb) == "repeat",
		"npc 3.0: camp news keeps the higher-priority event and colors only the first daily greeting")
	var n_saved: Dictionary = NeighborSave.validate_bonds(n_model.state.npc_bonds, 30)
	var n_bad: Dictionary = n_model.state.npc_bonds.duplicate(true)
	n_bad["news_kind"] = "hacked"
	check.call(String(n_saved.get("news_kind", "")) == "recruit" and int(n_saved.get("news_day", 0)) == n_model.journey_day()
		and NeighborSave.validate_bonds(n_bad, 30).is_empty(),
		"npc 3.0: SaveStore persists camp news and rejects unknown news kinds")

	# ── NPC 3.1: wish fairness, personal moments for all 36, 16 co-located social pairs, no emoji glyphs ──
	var wish_hits := {}
	for d in range(1, 61):
		for w in CampNpcs.daily_wish_ids(d, 30):
			wish_hits[w] = int(wish_hits.get(w, 0)) + 1
	var wish_fair := true
	for entry in CampNpcs.NPCS:
		if int(wish_hits.get(String(entry.id), 0)) < 2:
			wish_fair = false
	var lv1_hits := {}
	for d in range(1, 31):
		var pair_w := CampNpcs.daily_wish_ids(d, 1)
		if pair_w.size() != 2 or pair_w[0] == pair_w[1]:
			wish_fair = false
		for w in pair_w:
			lv1_hits[w] = true
	check.call(wish_fair and lv1_hits.size() == CampNpcs.tier_unlocked_npcs(1).size(),
		"npc 3.1: daily wishes rotate fairly so every unlocked neighbor gets a turn (Lv.30 & Lv.1 pools)")

	var moments_ok := true
	for entry in CampNpcs.NPCS:
		var pm := CampNpcs.personal_moments_of(String(entry.id))
		if pm.is_empty():
			moments_ok = false
		for mk in pm:
			var mrow: Dictionary = pm[mk]
			if String(mrow.get("line", "")).length() > 16 or String(mrow.get("label", "")).length() > 6 or String(mrow.get("line", "")).contains("（"):
				moments_ok = false
	var snow_m := CampNpcs.active_moment_for("snow_worker_yohei", {"weather_mode": "light_snow", "phase": "day"})
	check.call(moments_ok and String(snow_m.get("label", "")) == "初雪清径",
		"npc 3.1: all 36 neighbors own personal sky/weather moments (expanded residents included)")

	var Ext := preload("res://scripts/models/neighbors/camp_npc_roster_ext.gd")
	var slot_minutes := [480.0, 780.0, 1140.0, 1290.0]
	var pairs_ok := Ext.SOCIAL_PAIRS.size() == 22
	var pair_people := {}
	for pair in Ext.SOCIAL_PAIRS:
		pair_people[String(pair.a)] = true
		pair_people[String(pair.b)] = true
		for key in ["ambient_a", "ambient_b", "win_a", "win_b", "pout_a", "pout_b", "topic"]:
			if String(pair.get(key, "")).length() > 18 or String(pair.get(key, "")).is_empty():
				pairs_ok = false
		var met_once := false
		for mnt in slot_minutes:
			for v in ["courtyard", "storehouse", "teahouse", "residence", "dojo", "shrine", "veranda"]:
				for p in CampNpcs.ambient_pairs_in_venue(v, 30, {"weather_mode": "clear", "phase": "day", "minute": mnt}):
					if String(p.id) == String(pair.id):
						met_once = true
		if not met_once:
			pairs_ok = false
	check.call(pairs_ok and pair_people.size() == 36,
		"npc 3.1: 22 social pairs (all 36 neighbors) each share a room awake in at least one time slot")

	var emoji_free := true
	for vpath in ["res://scripts/views/camp/neighbors/camp_neighbor_dossier.gd", "res://scripts/views/camp/neighbors/camp_venue_neighbors.gd", "res://scripts/views/camp/courtyard/camp_courtyard_neighbors.gd", "res://scripts/views/camp/neighbors/camp_npc_quick_menu.gd"]:
		var src := FileAccess.get_file_as_string(vpath)
		if src.contains("🌙"):
			emoji_free = false
	check.call(emoji_free, "npc 3.1: NPC views use font-safe text (no emoji glyphs missing from Noto/Crimson/Plex)")

	# ── NPC 4.0: Personalized verbs, 42 Trinkets, Regift, Batch Sell, Romance/Date/Marriage/Divorce ──
	var Catalog := preload("res://scripts/models/gameplay_catalog.gd")
	var BagShop := preload("res://scripts/models/workshop/bag_shop.gd")
	var ForgeWorkshop := preload("res://scripts/models/workshop/forge_workshop.gd")
	var ItemIcons := preload("res://scripts/views/shared/icons/item_icons.gd")
	check.call(Catalog.validation_errors().is_empty() and CampNpcs.Trinkets.total_count() == 54 and CampNpcs.Trinkets.festival_item_count() == 12,
		"npc 4.0: GameplayCatalog passes with zero errors and registers all 42 neighbor trinkets + 12 festival items")

	var all_trinket_icons := ItemIcons.has_icon("red_string_knot") and ItemIcons.texture("red_string_knot") != null
	for tdef: Dictionary in BagShop.trinket_defs():
		var tid := String(tdef.id)
		if not ItemIcons.has_icon(tid) or ItemIcons.texture(tid) == null or UIIcons.item_at(tid, 32) == null:
			all_trinket_icons = false
			break
	check.call(all_trinket_icons, "npc 4.0: all 42 trinkets and red_string_knot render valid 32x32 NEAREST icons")

	# Personalized action captions reflect each NPC's identity rather than generic placeholders
	var p_model := Model.new()
	p_model.state.camp = 30
	var p_snap := p_model.snapshot()
	var osu_greet := String(CampNpcs.action_plain_ui("innkeeper_osuzu", "greet", p_snap).caption)
	var gen_greet := String(CampNpcs.action_plain_ui("blacksmith_genzo", "greet", p_snap).caption)
	var gen_toast := String(CampNpcs.action_plain_ui("blacksmith_genzo", "toast", p_snap).caption)
	var cat_toast := String(CampNpcs.action_plain_ui("pet_mikan", "toast", p_snap).caption)
	var osu_play := String(CampNpcs.action_plain_ui("innkeeper_osuzu", "play", p_snap).caption)
	check.call(osu_greet == "斟茶问好" and gen_greet == "拉风箱" and gen_toast == "炙铁小酌" and cat_toast == "喂小鱼干" and osu_play == "猜新茶香",
		"npc 4.0: interaction buttons surface personalized per-NPC captions instead of generic labels")

	# First-time guaranteed signature trinket drop + cross-NPC regift + batch sell keeping 1 copy
	var tr_res := p_model.execute("npc_interact", "innkeeper_osuzu@play")
	var sig_osuzu := CampNpcs.Trinkets.signature_id_for("innkeeper_osuzu")
	check.call(bool(tr_res.ok) and String(tr_res.get("trinket_id", "")) == sig_osuzu and BagShop.item_qty(p_model.state, sig_osuzu) == 1,
		"npc 4.0: first play interaction guarantees the neighbor's signature trinket into the bag")

	BagShop.add_item(p_model.state, sig_osuzu, 3)
	var fav_gift := p_model.execute("bag_use", "%s@pet_mikan" % sig_osuzu)
	var self_gift := p_model.execute("bag_use", "%s@innkeeper_osuzu" % sig_osuzu)
	check.call(bool(fav_gift.ok) and String(fav_gift.get("relation", "")) == "favorite" and int(fav_gift.get("bond_gain", 0)) >= 28
		and bool(self_gift.ok) and String(self_gift.get("relation", "")) == "self" and BagShop.item_qty(p_model.state, sig_osuzu) == 2,
		"npc 4.0: regifting trinkets triggers distinct favorite/self cross-NPC reactions and bond rewards")

	BagShop.add_item(p_model.state, "trinket_rare_windbell", 2)
	BagShop.add_item(p_model.state, "trinket_rare_miniforge", 1)
	p_model.execute("bag_toggle_lock", "trinket_rare_windbell")
	var sell_t := p_model.execute("shop_sell_trinkets_all", "")
	check.call(bool(sell_t.ok) and BagShop.item_qty(p_model.state, sig_osuzu) == 1 and BagShop.item_qty(p_model.state, "trinket_rare_windbell") == 2,
		"npc 4.0: shop_sell_trinkets_all sells excess duplicates, keeps 1 collectible copy, and respects locks")

	var disp_r1 := p_model.execute("bag_display_curio", "trinket_rare_windbell")
	var disp_r2 := p_model.execute("bag_display_curio", "trinket_rare_miniforge")
	var r_sets: Array = BagShop.curio_display_bonuses(p_model.state).active_sets
	var has_hearth_set := false
	for aset: Dictionary in r_sets:
		if String(aset.id) == "hearth_trinkets":
			has_hearth_set = true
	check.call(bool(disp_r1.ok) and bool(disp_r2.ok) and has_hearth_set,
		"npc 4.0: rare displayable trinkets mount on Tokonoma and activate hearth_trinkets resonance")

	# Romance eligibility, 3-choice date scenario, marriage with red_string_knot, spouse bonuses & peaceful divorce
	var r_model := Model.new()
	r_model.state.camp = 30
	var rb := CampNpcs.ensure_state(r_model.state)
	rb.entries["blacksmith_genzo"] = {"met": true, "bond": 190, "romance": 80}
	rb.entries["child_komame"] = {"met": true, "bond": 300}
	rb.entries["pet_mikan"] = {"met": true, "bond": 300}
	rb.entries["monk_genkai"] = {"met": true, "bond": 300}
	check.call(CampNpcs.Romance.is_romanceable("blacksmith_genzo")
		and not CampNpcs.Romance.is_romanceable("child_komame")
		and not CampNpcs.Romance.is_romanceable("pet_mikan")
		and not CampNpcs.Romance.is_romanceable("monk_genkai")
		and not bool(r_model.execute("npc_interact", "child_komame@date:0").ok),
		"npc 4.0: romance strictly allows eligible adults and rejects children, pets, elders, and monks")

	var gen_sc := CampNpcs.Romance.date_scenario_for("blacksmith_genzo")
	var best_idx := int(gen_sc.best)
	var date_res := r_model.execute("npc_interact", "blacksmith_genzo@date:%d" % best_idx)
	var date_dup := r_model.execute("npc_interact", "blacksmith_genzo@date:%d" % best_idx)
	check.call(bool(date_res.ok) and int(date_res.get("romance_delta", 0)) == 22
		and CampNpcs.Romance.romance_value(r_model.state, "blacksmith_genzo") == 100
		and not bool(date_dup.ok),
		"npc 4.0: best date choice grants +22 romance to 100 cap and enforces once-per-day date limit")

	var marry_no_knot := r_model.execute("npc_interact", "blacksmith_genzo@marry")
	BagShop.add_item(r_model.state, "red_string_knot", 1)
	var mods_before: Dictionary = ForgeWorkshop.combat_mods_for(r_model.state, "knight", "knight", 0)
	var atk_before := float(mods_before.get("atk_mult", 1.0))
	var def_before := float(mods_before.get("def_mult", 1.0))
	var marry_ok := r_model.execute("npc_interact", "blacksmith_genzo@marry")
	var mods_after: Dictionary = ForgeWorkshop.combat_mods_for(r_model.state, "knight", "knight", 0)
	var atk_after := float(mods_after.get("atk_mult", 1.0))
	var def_after := float(mods_after.get("def_mult", 1.0))
	var sg_ok := r_model.execute("npc_interact", "blacksmith_genzo@spouse_gift")
	var sg_dup := r_model.execute("npc_interact", "blacksmith_genzo@spouse_gift")
	check.call(not bool(marry_no_knot.ok) and bool(marry_ok.ok) and bool(marry_ok.get("married_now", false))
		and CampNpcs.Romance.is_spouse(r_model.state, "blacksmith_genzo")
		and BagShop.item_qty(r_model.state, "red_string_knot") == 0
		and atk_after > atk_before + 0.05 and def_after > def_before + 0.05 and bool(sg_ok.ok) and not bool(sg_dup.ok),
		"npc 4.0: marriage consumes red_string_knot, activates craft spouse synergy & daily spouse gift")

	# SaveStore persistence & tamper guard for romance/spouse fields
	var r_saved: Dictionary = NeighborSave.validate_bonds(r_model.state.npc_bonds, 30)
	var r_bad_spouse: Dictionary = r_model.state.npc_bonds.duplicate(true)
	r_bad_spouse["spouse_id"] = "child_komame"
	var r_bad_rom: Dictionary = r_model.state.npc_bonds.duplicate(true)
	r_bad_rom.entries["blacksmith_genzo"]["romance"] = 999
	check.call(String(r_saved.get("spouse_id", "")) == "blacksmith_genzo"
		and int(r_saved.entries["blacksmith_genzo"].get("romance", 0)) == 100
		and NeighborSave.validate_bonds(r_bad_spouse, 30).is_empty()
		and NeighborSave.validate_bonds(r_bad_rom, 30).is_empty(),
		"npc 4.0: SaveStore persists spouse/romance state and rejects ineligible spouse_id or out-of-range romance")

	# Peaceful divorce preserves bond, resets romance to 45, and frees single-spouse slot
	var bond_pre_div := int(CampNpcs.entry_row(r_model.state, "blacksmith_genzo").bond)
	var div_ok := r_model.execute("npc_interact", "blacksmith_genzo@divorce")
	check.call(bool(div_ok.ok) and CampNpcs.Romance.spouse_id(r_model.state).is_empty()
		and int(CampNpcs.entry_row(r_model.state, "blacksmith_genzo").bond) == bond_pre_div
		and CampNpcs.Romance.romance_value(r_model.state, "blacksmith_genzo") == CampNpcs.Romance.DIVORCE_ROMANCE_RESET,
		"npc 4.0: peaceful divorce clears spouse_id, preserves bond level, and resets romance to 45")

	# DateTray & WeddingCeremony UI flow + Esc dismissal
	var npanel4 = game.pages.camp.neighbors_panel
	npanel4.date_tray.open_for("innkeeper_osuzu")
	var dt_open: bool = npanel4.date_tray.is_open and npanel4.date_tray.handle_escape() and not npanel4.date_tray.is_open
	npanel4.wedding_ceremony.begin_wedding("innkeeper_osuzu", "烟火同心")
	var wc_open: bool = npanel4.wedding_ceremony.is_active and npanel4.wedding_ceremony.handle_escape() and not npanel4.wedding_ceremony.is_active
	check.call(dt_open and wc_open,
		"npc 4.0 ui: CampNpcDateTray and CampWeddingCeremony open cleanly and dismiss on Escape")

	# ── NPC 4.1: Full 36-NPC Copy, Dialogue, Social Web, Romance & Codex Completeness Audit ──
	var all_routine_venues_bespoke := true
	var gift_names_seen := {}
	var gifts_unique := true
	var copy_clean41 := true
	for n_entry in CampNpcs.NPCS:
		var nid := String(n_entry.id)
		var gname := String(n_entry.get("gift_name", ""))
		if gname.is_empty() or gift_names_seen.has(gname):
			gifts_unique = false
		gift_names_seen[gname] = nid
		var va: Dictionary = n_entry.get("venue_acts", {})
		var rt: Dictionary = n_entry.get("routine", {})
		for slot_k in rt:
			var vname := String((rt[slot_k] as Dictionary).get("venue", ""))
			if not vname.is_empty() and vname != "veranda" and not va.has(vname):
				all_routine_venues_bespoke = false
		if String(n_entry.get("habit", "")).contains("九点"):
			copy_clean41 = false
	if String(CampNpcs.npc_of("festival_child_maru").get("clue", "")).contains("他"):
		copy_clean41 = false
	check.call(all_routine_venues_bespoke and gifts_unique and copy_clean41,
		"npc 4.1 copy: all 36 NPCs have bespoke routine venue_acts, unique gift names, and clean era/pronoun copy")

	var social_covered := {}
	for sp_row in CampNpcs.Ext.SOCIAL_PAIRS:
		social_covered[String(sp_row.a)] = true
		social_covered[String(sp_row.b)] = true
	var fav_covered := {}
	var src_named_ok := true
	for tdef2: Dictionary in BagShop.trinket_defs():
		var fav_id := String(tdef2.get("fav_recipient", ""))
		var giv_id := String(tdef2.get("giver_npc", ""))
		if not fav_id.is_empty():
			fav_covered[fav_id] = true
		if not giv_id.is_empty():
			var g_npc_name := String(CampNpcs.npc_of(giv_id).get("name", ""))
			if not String(tdef2.get("codex_source", "")).contains(g_npc_name):
				src_named_ok = false
	check.call(social_covered.size() == 36 and fav_covered.size() == 36 and src_named_ok,
		"npc 4.1 web: all 36 NPCs participate in social_pairs, have a favorite trinket, and named trinket codex_source")

	var all_21_bespoke_romance := true
	for rom_id: String in CampNpcs.Romance.ROMANCE_ARCHETYPES:
		if not CampNpcs.Romance.DATE_SCENARIOS.has(rom_id) \
				or not CampNpcs.Romance.WEDDING_VOWS.has(rom_id) \
				or not CampNpcs.Romance.SPOUSE_WHISPERS_BY_ID.has(rom_id):
			all_21_bespoke_romance = false
			break
		if String(CampNpcs.Romance.DATE_SCENARIOS[rom_id].get("prompt", "")).contains("对方"):
			all_21_bespoke_romance = false
			break
	check.call(all_21_bespoke_romance and CampNpcs.Romance.ROMANCE_ARCHETYPES.size() == 21,
		"npc 4.1 romance: all 21 romanceable adults have bespoke date scenarios, wedding vows, and spouse whispers")

	var cat_wake := CampNpcs.sleep_grumble_line("pet_mikan")
	var dog_wake := CampNpcs.sleep_grumble_line("pet_kohaku")
	var cat_self := String(CampNpcs.Trinkets.evaluate_regift(p_model.state, "trinket_shiny_copper_cap", "pet_mikan").get("line", ""))
	var monk_reg := String(CampNpcs.Trinkets.evaluate_regift(p_model.state, "trinket_chipped_cat_bowl", "monk_genkai").get("line", ""))
	var toru_toast := String(CampNpcs.action_plain_ui("bellows_boy_toru", "toast", p_snap).caption)
	check.call(cat_wake.contains("喵") and dog_wake.contains("汪")
		and cat_self.contains("喵") and not cat_self.contains("前阵子")
		and monk_reg.contains("贫僧") and not monk_reg.contains("老夫")
		and toru_toast == "围炉甜茶",
		"npc 4.1 persona: pets, monks, and apprentices stay strictly in-character across wake, regift, and toast")

	# Regression test: switching CampNeighborDossier from a romanceable Lv.3+ adult to a child hides date/marry/spouse buttons
	var d_model := Model.new()
	d_model.state.camp = 30
	var db := CampNpcs.ensure_state(d_model.state)
	db.entries["innkeeper_osuzu"] = {"met": true, "bond": 190, "romance": 60}
	db.entries["child_komame"] = {"met": true, "bond": 190}
	var d_snap := d_model.snapshot()
	var dossier4 = npanel4.dossier
	dossier4.present_neighbor(d_snap, "innkeeper_osuzu", {"phase": "day"})
	var showed_date_adult: bool = dossier4._date_btn.visible
	dossier4.present_neighbor(d_snap, "child_komame", {"phase": "day"})
	var hid_romance_child: bool = (not dossier4._date_btn.visible) and (not dossier4._marry_btn.visible) and (not dossier4._spouse_gift_btn.visible)
	check.call(showed_date_adult and hid_romance_child,
		"npc 4.1 ui: CampNeighborDossier cleanly hides romance/marry/spouse buttons when switching to ineligible neighbors")

	# Neighbor Codex & Item Codex surface habit, trinket, keepsake, relations, romance, and regift hints
	var codex_p = game.pages.codex
	codex_p.render(d_snap)
	await tree.process_frame
	codex_p.open_entry("neighbors", "innkeeper_osuzu")
	await tree.process_frame
	var f_habit = codex_p.detail_stats_block.find_child("Fact_habit", true, false)
	var f_trinket = codex_p.detail_stats_block.find_child("Fact_trinket", true, false)
	var f_keepsake = codex_p.detail_stats_block.find_child("Fact_keepsake", true, false)
	var f_relations = codex_p.detail_stats_block.find_child("Fact_relations", true, false)
	var f_romance = codex_p.detail_stats_block.find_child("Fact_romance", true, false)
	var ItemCatalog := preload("res://scripts/models/codex/codex_item_catalog.gd")
	var bowl_meta := ""
	for ient: Dictionary in ItemCatalog.resolve_entries(d_snap):
		if String(ient.id) == "trinket_chipped_cat_bowl":
			bowl_meta = String(ient.get("extra_meta", ""))
			break
	check.call(f_habit != null and f_trinket != null and f_keepsake != null and f_relations != null and f_romance != null
		and bowl_meta.contains("蜜柑"),
		"npc 4.1 codex: Neighbor Codex renders habit/trinket/keepsake/relations/romance and Item Codex renders trinket regift match")

	# ── NPC 5.0: 12-Festival Exclusive Interactions & Items, 36-NPC Stroll, Festive Tea Party & UI ──
	var Artifacts5 := preload("res://scripts/views/camp/neighbors/camp_tea_artifacts.gd")
	var all_12_fest_ok := CampNpcs.Festivals.FESTIVAL_SPECS.size() == 12
	for occ_k: String in CampNpcs.Festivals.FESTIVAL_SPECS:
		var fid := CampNpcs.Festivals.festival_item_id(occ_k)
		var fdef := BagShop.item_def(fid)
		if fid.is_empty() or fdef.is_empty() or not ItemIcons.has_icon(fid) or UIIcons.item_at(fid, 32) == null:
			all_12_fest_ok = false
			break
		var fspec_t := CampNpcs.Festivals.festival_spec(occ_k)
		var ltex: ImageTexture = Artifacts5.get_texture("festival_lantern", "%s|%s" % [String(fspec_t.accent), String(fspec_t.trim)])
		if ltex == null:
			all_12_fest_ok = false
			break
	var all_36_stroll_ok := CampNpcs.Festivals.STROLL_SPECS.size() == 36 and Artifacts5.get_texture("stroll_parasol", "normal") != null
	check.call(all_12_fest_ok and all_36_stroll_ok,
		"npc 5.0 catalog: all 12 festivals have exclusive items/32x32 icons/lanterns and all 36 NPCs have bespoke strolls")

	# Festival interaction: 0 tea spirit cost, guaranteed festival item on first celebration, blocks duplicate same-day
	var f_model := Model.new()
	f_model.state.camp = 30
	f_model.state.wood = 200
	var tea_before_fest := CampNpcs.tea_spirit_remaining(f_model.state, f_model.journey_day())
	var f_res := f_model.execute("npc_interact", "innkeeper_osuzu@festival:new_year")
	var f_dup := f_model.execute("npc_interact", "innkeeper_osuzu@festival:new_year")
	var tea_after_fest := CampNpcs.tea_spirit_remaining(f_model.state, f_model.journey_day())
	check.call(bool(f_res.ok) and not bool(f_dup.ok) and tea_after_fest == tea_before_fest
		and String(f_res.get("trinket_id", "")) == "trinket_fest_new_year"
		and BagShop.item_qty(f_model.state, "trinket_fest_new_year") == 1,
		"npc 5.0 festival: celebration costs 0 tea spirit, guarantees festival item once per day, and blocks duplicate same-day")

	# Festival item regift bonus + Tokonoma festival_four_seasons resonance set
	var f_gift := f_model.execute("bag_use", "trinket_fest_new_year@innkeeper_osuzu")
	BagShop.add_item(f_model.state, "trinket_fest_new_year", 1)
	BagShop.add_item(f_model.state, "trinket_fest_mid_autumn", 1)
	var fd1 := f_model.execute("bag_display_curio", "trinket_fest_new_year")
	var fd2 := f_model.execute("bag_display_curio", "trinket_fest_mid_autumn")
	var f_sets: Array = BagShop.curio_display_bonuses(f_model.state).active_sets
	var has_fest_set := false
	for aset2: Dictionary in f_sets:
		if String(aset2.id) == "festival_four_seasons":
			has_fest_set = true
	check.call(bool(f_gift.ok) and String(f_gift.get("relation", "")) == "festival_match" and int(f_gift.get("bond_gain", 0)) >= 42
		and bool(fd1.ok) and bool(fd2.ok) and has_fest_set,
		"npc 5.0 festival items: matching regift grants +42 festival_match bond and displayable items activate festival_four_seasons")

	# Stroll interaction: Lv.1 unlock, spends 1 tea spirit, grants +18 bond & blocks same-day repeat
	var st_res := f_model.execute("npc_interact", "innkeeper_osuzu@stroll")
	var st_dup := f_model.execute("npc_interact", "innkeeper_osuzu@stroll")
	check.call(bool(st_res.ok) and not bool(st_dup.ok) and int(st_res.get("bond_delta", 0)) >= 18
		and String(st_res.get("play_tag", "")) == "满载欢喜",
		"npc 5.0 stroll: Lv.1 neighbor stroll grants bespoke scenic line, +18 bond, and enforces daily limit")

	# Festive Tea Party upgrade: 1.5x bond + guaranteed festival item + festival-specific caption
	var tp_ui := CampNpcs.action_plain_ui("all", "tea_party", f_model.snapshot(), "veranda", {"occasion": "hanami"})
	var tp_res := f_model.execute("npc_interact", "all@tea_party")
	check.call(bool(tp_res.ok) and int(tp_res.get("bond_delta", 0)) >= int(round(float(CampNpcs.TEA_PARTY_BOND) * 1.5))
		and String(tp_res.get("festival_item_id", "")) == "trinket_fest_new_year"
		and String(tp_ui.get("caption", "")) == "花见茶宴",
		"npc 5.0 festive tea party: grants 1.5x bond, matching festival item, and festival-specific caption")

	# SaveStore persistence & tamper guard for stroll_day / festival_day / festival_last / festival_item_day
	var f_saved := NeighborSave.validate_bonds(f_model.state.npc_bonds, 30)
	var f_bad: Dictionary = f_model.state.npc_bonds.duplicate(true)
	f_bad.entries["innkeeper_osuzu"]["festival_last"] = "bogus_holiday"
	check.call(String(f_saved.entries["innkeeper_osuzu"].get("festival_last", "")) == "new_year"
		and int(f_saved.entries["innkeeper_osuzu"].get("stroll_day", 0)) == f_model.journey_day()
		and NeighborSave.validate_bonds(f_bad, 30).is_empty(),
		"npc 5.0 save: SaveStore persists stroll/festival fields and rejects unknown festival_last")

	# UI check: Tea Table & Quick Menu show dedicated _festival_btn on festival days, hide on normal days, and show _bag_gift_btn on Tea Table
	var f_snap := f_model.snapshot()
	var unified_gifts := CampNpcs.owned_bag_gifts(f_snap, "blacksmith_genzo", {"phase": "day", "occasion": "new_year"})
	dossier4.present_neighbor(f_snap, "blacksmith_genzo", {"phase": "day", "occasion": "hanami"})
	var fest_shown_table: bool = dossier4._festival_btn.visible and dossier4._bag_gift_btn.visible
	dossier4.present_neighbor(f_snap, "blacksmith_genzo", {"phase": "day", "occasion": ""})
	var fest_hidden_normal: bool = not dossier4._festival_btn.visible
	var qm5 = game.pages.camp.courtyard_neighbors.quick_menu
	qm5.open_near(Vector2(420, 320), f_snap, "blacksmith_genzo", "courtyard", {"phase": "day", "occasion": "mid_autumn"})
	var fest_shown_qm: bool = qm5._festival_btn.visible
	qm5.close_menu()
	check.call(fest_shown_table and fest_hidden_normal and fest_shown_qm
		and not unified_gifts.is_empty() and String(unified_gifts[0].get("gift_tag", "")) == "★佳节"
		and UIIcons.has_any("items/red_string_knot") and UIIcons.has_any("items/trinket_fest_new_year")
		and not String(f_gift.get("note", "")).contains("+") and not String(tp_ui.get("detail", "")).contains("1.5"),
		"npc 5.0 ui & compliance: Tea Table/Quick Menu festival buttons, unified owned_bag_gifts, registered item providers, and bond secrecy")

	# ── NPC 6.0 Regression Suite (Birthdays, 12x3 Story Arcs, Living Memory, Wedding News, Reminders, 6 Achievements, UI 2.0) ──
	const Reminders6 = preload("res://scripts/contracts/floating_reminders.gd")
	var bday_seen_days := {}
	var bday_seasons := [0, 0, 0, 0]
	var fixed_fests := ["0-1", "0-15", "1-7", "1-22", "2-15", "2-28", "3-25", "3-30"]
	var bdays_ok := CampNpcs.Stories.BIRTHDAYS.size() == 36
	for entry6: Dictionary in CampNpcs.NPCS:
		var nid6 := String(entry6.id)
		var bd := CampNpcs.Stories.birthday_of(nid6)
		if bd.is_empty():
			bdays_ok = false
			continue
		var s6 := int(bd.get("season", -1))
		var d6 := int(bd.get("day", -1))
		var key6 := "%d-%d" % [s6, d6]
		if s6 < 0 or s6 > 3 or d6 < 1 or d6 > 30 or bday_seen_days.has(key6) or fixed_fests.has(key6):
			bdays_ok = false
		bday_seen_days[key6] = nid6
		if s6 >= 0 and s6 <= 3:
			bday_seasons[s6] += 1
	var arcs_ok := CampNpcs.Stories.STORY_ARCS.size() == 12
	for aid6 in CampNpcs.Stories.STORY_ARCS:
		if CampNpcs.Stories.story_act_count(String(aid6)) != 3:
			arcs_ok = false
	check.call(bdays_ok and bday_seasons == [9, 9, 9, 9] and arcs_ok,
		"npc 6.0 catalog: 36 unique festival-free birthdays (9/season) and 12x3 personal story arcs load cleanly")

	# Birthday interaction & gift bonus on NPC's exact birthday
	var m6 := Model.new()
	m6.state.camp = 30
	m6.state.gold = 9999
	m6.state.wood = 9999
	var genzo_bd := CampNpcs.Stories.birthday_of("blacksmith_genzo")
	var genzo_day := int(genzo_bd.season) * 30 + int(genzo_bd.day)
	m6.state.game_seconds = float(genzo_day - 1) * 1200.0 + 300.0
	var bday_snap := m6.snapshot()
	var contract_errs6 := CampNpcContract.validate_snapshot(bday_snap.camp_npcs)
	var bday_tea_before := CampNpcs.tea_spirit_remaining(m6.state, m6.journey_day())
	var bday_res := m6.execute("npc_interact", "blacksmith_genzo@birthday")
	var bday_dup := m6.execute("npc_interact", "blacksmith_genzo@birthday")
	var non_bday := m6.execute("npc_interact", "innkeeper_osuzu@birthday")
	check.call(contract_errs6.is_empty() and bool(bday_res.ok) and not bool(bday_dup.ok) and not bool(non_bday.ok)
		and CampNpcs.tea_spirit_remaining(m6.state, m6.journey_day()) == bday_tea_before
		and not String(bday_res.get("trinket_id", "")).is_empty() and int(bday_res.get("bond_delta", 0)) >= 30,
		"npc 6.0 birthday: 0 Tea Spirit, guaranteed signature trinket, once/day limit, and upgraded CampNpcContract passes")

	# 3-Act Personal Story Arc progression -> permanent chronicles & epilogue_title
	var m6_row := CampNpcs.entry_row(m6.state, "blacksmith_genzo")
	m6_row["bond"] = 350
	CampNpcs.ensure_state(m6.state).entries["blacksmith_genzo"] = m6_row
	var st1 := m6.execute("npc_interact", "blacksmith_genzo@story:0")
	var st2 := m6.execute("npc_interact", "blacksmith_genzo@story:1")
	var st3 := m6.execute("npc_interact", "blacksmith_genzo@story:2")
	var st4 := m6.execute("npc_interact", "blacksmith_genzo@story:0")
	var st_chrons := CampNpcs.Stories.unlocked_chronicles(m6.state, "blacksmith_genzo")
	var st_ep := CampNpcs.Stories.epilogue_title_of(m6.state, "blacksmith_genzo")
	check.call(bool(st1.ok) and bool(st2.ok) and bool(st3.ok) and not bool(st4.ok)
		and bool(st3.get("story_finale", false)) and st_chrons.size() == 3 and not st_ep.is_empty(),
		"npc 6.0 story arcs: 3-act progression unlocks chronicles, epilogue title, and blocks post-finale replay")

	# Wedding news & cross-system Living Memory
	var ks_g := CampNpcs.Keepsakes.keepsake_of_npc("blacksmith_genzo")
	m6.state.npc_bonds.keepsakes = [String(ks_g.id)]
	m6.state.npc_bonds.equipped_keepsakes = [String(ks_g.id)]
	var lm_hit := false
	for lday in range(1, 10):
		if not CampNpcs.Stories.living_memory_line(m6.state, "blacksmith_genzo", lday).is_empty():
			lm_hit = true
			break
	var rom_row6 := CampNpcs.entry_row(m6.state, "innkeeper_osuzu")
	rom_row6["bond"] = 350
	rom_row6["romance"] = 100
	CampNpcs.ensure_state(m6.state).entries["innkeeper_osuzu"] = rom_row6
	BagShop.add_item(m6.state, "red_string_knot", 1)
	var wed6 := m6.execute("npc_interact", "innkeeper_osuzu@marry")
	var wed_news := CampNpcs.news_today(m6.state, m6.journey_day())
	var wed_line := CampNpcs.Lines.news_line("wedding", "resident")
	check.call(lm_hit and bool(wed6.ok) and wed_news == "wedding" and not wed_line.is_empty() and wed_line.length() <= 16
		and m6.state.achievements.has("npc_red_thread"),
		"npc 6.0 living memory & wedding news: keepsake awareness, full-camp wedding news, and secret npc_red_thread unlock")

	# FloatingReminders contextual priority (birthday -> spouse -> festival -> default)
	var rem_bday := Reminders6.collect(bday_snap, 0)
	var rem_spouse := Reminders6.collect(m6.snapshot(), 0)
	check.call(String(rem_bday.get("neighbors", "")).contains("生辰") and String(rem_spouse.get("neighbors", "")).contains("伴侣"),
		"npc 6.0 reminders: FloatingReminders surfaces birthday & spouse gift alerts under stable neighbors key")

	# SaveStore persistence & tamper checks for birthday_day / story_stage / festivals_celebrated / strolled_npcs
	var s6_ok := NeighborSave.validate_bonds(m6.state.npc_bonds, 30)
	var s6_bad: Dictionary = m6.state.npc_bonds.duplicate(true)
	s6_bad.entries["blacksmith_genzo"]["story_stage"] = 99
	var s6_bad2: Dictionary = m6.state.npc_bonds.duplicate(true)
	s6_bad2["festivals_celebrated"] = ["fake_festival"]
	check.call(int(s6_ok.entries["blacksmith_genzo"].get("story_stage", 0)) == 3
		and int(s6_ok.entries["blacksmith_genzo"].get("birthday_day", 0)) == genzo_day
		and NeighborSave.validate_bonds(s6_bad, 30).is_empty()
		and NeighborSave.validate_bonds(s6_bad2, 30).is_empty(),
		"npc 6.0 save: SaveStore persists birthday_day/story_stage/festivals_celebrated and rejects tampered values")

	# UI 2.0 checks: DateTray Story mode, WeddingCeremony ToriiBackdrop, Dossier 2-step Divorce & Birthday/Story, QuickMenu Romance/Story, Codex Chronicles
	const DateTray6 = preload("res://scripts/views/camp/neighbors/camp_npc_date_tray.gd")
	const WeddingCeremony6 = preload("res://scripts/views/camp/neighbors/camp_wedding_ceremony.gd")
	var snap6 := m6.snapshot()
	var dt6 := DateTray6.new()
	tree.root.add_child(dt6)
	var act_ui := CampNpcs.Stories.next_story_act_for_stage("innkeeper_osuzu", 0, 5)
	dt6.open_story_for("innkeeper_osuzu", act_ui)
	var dt6_ok := dt6.is_open and dt6.mode == "story" and dt6.handle_escape() and not dt6.is_open
	dt6.free()
	var wc6 := WeddingCeremony6.new()
	tree.root.add_child(wc6)
	wc6.begin_wedding("innkeeper_osuzu", "伴侣测试加成")
	var wc6_ok := wc6.is_active and wc6.get_node_or_null("ToriiBackdrop") != null and wc6.handle_escape()
	wc6.free()
	dossier4.present_neighbor(snap6, "innkeeper_osuzu", {"phase": "day"})
	var div_btn_ok: bool = dossier4._divorce_btn.visible and dossier4._story_btn.visible
	dossier4._divorce_btn.emit_signal("pressed")
	var div_armed_ok: bool = dossier4._divorce_armed and dossier4._divorce_btn.text == "确认解缘"
	qm5.open_near(Vector2(420, 320), snap6, "innkeeper_osuzu", "courtyard", {"phase": "day"})
	var qm6_ok: bool = qm5._spouse_gift_btn.visible and qm5._story_btn.visible
	qm5.close_menu()
	var codex6: Dictionary = snap6.codex.neighbors["blacksmith_genzo"]
	check.call(dt6_ok and wc6_ok and div_btn_ok and div_armed_ok and qm6_ok
		and not String(codex6.get("birthday_label", "")).is_empty()
		and (codex6.get("story_chronicles", []) as Array).size() == 3
		and TeaArtifacts.get_texture("birthday_mochi", "normal").get_width() == 44
		and TeaArtifacts.get_texture("story_scroll", "normal").get_width() == 44,
		"npc 6.0 ui 2.0: DateTray story folio, Torii wedding ceremony, 2-step divorce, QuickMenu romance/story, Codex chronicles, and artifacts")

	# ── Batch F regressions (#51, #54, #76, #77, #78) ──
	# #76: Phenomenon moment rewards (aurora / afterglow / double_rainbow) match in preview and execution
	var rew_aurora := CampNpcs.moment_reward_for("innkeeper_osuzu", "aurora")
	var rew_afterglow := CampNpcs.moment_reward_for("innkeeper_osuzu", "afterglow")
	var rew_double := CampNpcs.moment_reward_for("innkeeper_osuzu", "double_rainbow")
	var phen_model := Model.new()
	phen_model.state.camp = 30
	var iron_before_p: int = int((phen_model.state.materials as Dictionary).get("iron", 0))
	var gold_before_p: int = int(phen_model.state.gold)
	var phen_ui := CampNpcs.action_plain_ui("innkeeper_osuzu", "moment", phen_model.snapshot(), "veranda", {"phenomenon": "aurora", "phase": "night"})
	var phen_res := phen_model.execute("npc_interact", "innkeeper_osuzu@moment:aurora")
	var iron_gain_p: int = int((phen_model.state.materials as Dictionary).get("iron", 0)) - iron_before_p
	var gold_gain_p: int = int(phen_model.state.gold) - gold_before_p
	var phen_preview: Dictionary = phen_ui.get("reward_amounts", {})
	check.call(int(rew_aurora.get("iron", 0)) == 1 and int(rew_aurora.get("gold", 0)) == 22
		and int(rew_afterglow.get("gold", 0)) == 18 and int(rew_afterglow.get("wood", 0)) == 12
		and int(rew_double.get("gold", 0)) == 22 and int(rew_double.get("amber", 0)) == 1
		and bool(phen_res.ok) and int(phen_preview.get("iron", 0)) == iron_gain_p and int(phen_preview.get("gold", 0)) == gold_gain_p,
		"batch F #76: aurora/afterglow/double_rainbow phenomenon rewards apply identically in UI preview and execution")

	# #51: Attention list & CampVillagersSim read wish_pending / favor_pending (not obsolete keys)
	var syn_by_id := {}
	for entry in CampNpcs.NPCS:
		var sid := String(entry.id)
		syn_by_id[sid] = {
			"id": sid, "unlocked": true, "met": true, "bond_level": 1, "greeted_today": true,
			"has_wish": false, "wish_pending": false,
			"has_favor": false, "favor_pending": false, "favor_done_today": false,
			"keepsake_claimable": false, "spouse_gift_ready": false, "can_marry": false,
			"is_birthday_today": false, "birthday_done_today": false, "story_available": false,
			"festival_done_today": true, "moment_pending": false,
		}
	syn_by_id["innkeeper_osuzu"]["has_wish"] = true
	syn_by_id["innkeeper_osuzu"]["wish_pending"] = false
	syn_by_id["herbalist_chizuru"]["has_favor"] = true
	syn_by_id["herbalist_chizuru"]["favor_pending"] = true
	var syn_snap := {"camp": {"level": 30}, "camp_npcs": {"by_id": syn_by_id, "wish_ids": [], "spouse_id": ""}}
	npanel.present(syn_snap)
	var att51: Array[String] = npanel.attention_neighbor_ids()
	const VillagersSim51 = preload("res://scripts/views/camp/courtyard/camp_villagers_sim.gd")
	VillagersSim51.sync_npc_status_from_snapshot(dock.villagers, syn_snap)
	check.call(not att51.has("innkeeper_osuzu") and att51.has("herbalist_chizuru")
		and dock.villagers.favor_npc_ids.has("herbalist_chizuru"),
		"batch F #51: attention list and CampVillagersSim consume wish_pending and favor_pending cleanly")

	# #77: QuickMenu shows omamori _charm_btn for romanceable Lv.3+ and unclaimed Lv.5 keepsake neighbors
	var qm77_model := Model.new()
	qm77_model.state.camp = 30
	qm77_model.state.gold = 9999
	qm77_model.state.wood = 9999
	var qm77_nb := CampNpcs.ensure_state(qm77_model.state)
	qm77_nb.entries["innkeeper_osuzu"] = {"met": true, "bond": 300}
	var qm77_snap := qm77_model.snapshot()
	qm5.open_near(Vector2(420, 320), qm77_snap, "innkeeper_osuzu", "courtyard", {"phase": "day"})
	var charm77_ok: bool = qm5._charm_btn.visible and qm5._keepsake_btn.visible and qm5._date_btn.visible
	qm5.close_menu()
	check.call(charm77_ok,
		"batch F #77: QuickMenu shows _charm_btn independently alongside keepsake & romance buttons for Lv.3+ romanceable neighbors")

	# #54: Dossier _artifact_tray stays inside lacquer tea table even with >=10 visible buttons; VenueNeighbors dilemma seal stays grounded
	dossier4.size = Vector2(864.0, 156.0)
	var b54 := CampNpcs.ensure_state(qm77_model.state)
	b54.entries["innkeeper_osuzu"] = {"met": true, "bond": 300, "story_stage": 0}
	BagShop.add_item(qm77_model.state, "uji_tea_box", 1)
	var bday54 := CampNpcs.Stories.birthday_of("innkeeper_osuzu")
	var bday54_day := int(bday54.get("season", 0)) * 30 + int(bday54.get("day", 1))
	qm77_model.state.game_seconds = float(maxi(0, bday54_day - 1) * Data.CAMP_DAY_SECONDS + 400)
	var snap54 := qm77_model.snapshot()
	var env54 := {"phase": "day", "occasion": "hanami", "occasion_kind": "festival", "weather_mode": "clear"}
	dossier4.present_neighbor(snap54, "innkeeper_osuzu", env54)
	dossier4._layout_table_zones()
	var vis54 := 0
	var slot_w54 := 0.0
	for tb in dossier4._all_tray_buttons():
		if tb != null and tb.visible:
			vis54 += 1
			slot_w54 = tb.custom_minimum_size.x
	var sep54: int = dossier4._artifact_tray.get_theme_constant("separation")
	var req_w54: float = float(vis54) * slot_w54 + float(maxi(0, vis54 - 1)) * float(sep54)
	var tray_fit54: bool = vis54 >= 10 and req_w54 <= dossier4._artifact_tray.size.x + 0.5 \
		and dossier4._artifact_tray.position.x + req_w54 <= dossier4.size.x
	var res_vn = game.pages.roster.residence_neighbors
	res_vn.size = Vector2(1120.0, 700.0)
	res_vn._layout_actors()
	var sample_pair54 := {"id": "test_pair", "a": String(res_vn.actors[0].npc_id), "b": String(res_vn.actors[1].npc_id)}
	var mid54: Vector2 = (res_vn._foot_for(String(sample_pair54.a)) + res_vn._foot_for(String(sample_pair54.b))) * 0.5
	var seal54: Vector2 = res_vn._dilemma_seal_origin(sample_pair54)
	var seal54_grounded: bool = seal54.y >= mid54.y - 30.0 and seal54.y <= res_vn.size.y - 20.0
	check.call(tray_fit54 and seal54_grounded,
		"batch F #54: dossier artifact tray fits >=10 buttons within lacquer table (%d btns, %.1f<=%.1f) and venue dilemma seal stays grounded (y=%.1f near foot=%.1f)" % [vis54, req_w54, dossier4._artifact_tray.size.x, seal54.y, mid54.y])

	# #78: _rebuild_cast_if_needed keeps dilemma hits & dilemma_tray above newly created NPC hit controls
	var test_hit78 := Control.new()
	test_hit78.name = "DilemmaTestHit78"
	cy_npcs.add_child(test_hit78)
	cy_npcs._dilemma_hits.append({"pair": {"id": "pair78", "a": cy_first, "b": cy_second}, "hit_ctrl": test_hit78, "hovered": false})
	cy_npcs._cast_signature = ""
	cy_npcs._rebuild_cast_if_needed()
	var cy_max_actor_idx := -1
	for a in cy_npcs.actors:
		var ah: Control = a.hit_ctrl
		if is_instance_valid(ah):
			cy_max_actor_idx = maxi(cy_max_actor_idx, ah.get_index())
	var cy_z_ok: bool = test_hit78.get_index() > cy_max_actor_idx and cy_npcs.dilemma_tray.get_index() > cy_max_actor_idx
	cy_npcs._dilemma_hits.pop_back()
	test_hit78.queue_free()

	var vn_hit78 := Control.new()
	vn_hit78.name = "VenueDilemmaTestHit78"
	res_vn.add_child(vn_hit78)
	res_vn._dilemma_hits.append({"pair": sample_pair54, "hit_ctrl": vn_hit78, "hovered": false})
	res_vn._cast_signature = ""
	res_vn._rebuild_cast_if_needed()
	var vn_max_actor_idx := -1
	for a in res_vn.actors:
		var ah: Control = a.hit_ctrl
		if is_instance_valid(ah):
			vn_max_actor_idx = maxi(vn_max_actor_idx, ah.get_index())
	var vn_z_ok: bool = vn_hit78.get_index() > vn_max_actor_idx and res_vn.dilemma_tray.get_index() > vn_max_actor_idx
	res_vn._dilemma_hits.pop_back()
	vn_hit78.queue_free()
	check.call(cy_z_ok and vn_z_ok,
		"batch F #78: _rebuild_cast_if_needed raises dilemma hit controls and dilemma_tray above newly added NPC hit controls")

	game.queue_free()
	await tree.process_frame
