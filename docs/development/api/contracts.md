<!-- doc-meta: kind=generated status=generated -->
# 契约与只读视图 API 参考（`scripts/contracts/`）

[API 参考索引](README.md) · [成员对接接口清单](integration.md) · [术语词典与文案规范](../glossary.md)

本页由 `tools/api_doc_extractor.py` 从 `scripts/contracts/*.gd` 自动抽取生成，严禁手工编辑生成区块。运行 `python3 tools/sync_docs_generated.py` 同步最新签名。

<!-- GENERATED:BEGIN:api_contracts -->
> 以下接口文档由 `python3 tools/sync_docs_generated.py` 直接解析源码强类型签名与 `##` 注释生成（共 **27** 份模块、**6** 个信号、**365** 个公开方法）；严禁手工修改生成区。

跨层契约、强类型值对象（`scripts/contracts/types/`）与视图只读目录门面（`GameCatalogView`、`CampNpcCatalogView`）。视图层查询静态配置必须走本目录，禁止直接 `preload` `scripts/models/`。

### `scripts/contracts/achievement_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for the Achievement Hall (功绩阁): stage identifiers, 5-state plaque lifecycle, snapshot/row schema, validation, and audio event kinds.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func resolve_plaque_state(unlocked: bool, secret: bool, pending: bool, claimed: bool, claim_reason := "") -> int` | — |
| `static func is_state_unlocked(plaque_state: int) -> bool` | — |
| `static func is_state_actionable(plaque_state: int) -> bool` | — |
| `static func make_row(id: String, title: String, description: String, stage: int, secret: bool, unlocked: bool, progress: int, goal: int, reward: Dictionary, reward_label_text: String, pending := false,` | — |
| `static func make_snapshot(rows: Array, stages: Array, pending_count: int) -> Dictionary` | — |
| `static func validate_snapshot(snapshot: Dictionary) -> Array[String]` | Validates that a snapshot strictly conforms to the achievement contract. Returns an empty array when valid, or human-readable error strings otherwise. |

### `scripts/contracts/almanac_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for the Camp Calendar & Almanac (历书): calendar geometry, view modes, occasion kinds, audio event kinds, chronicle/conditions/blessing schemas and validators.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func is_valid_view_mode(mode: String) -> bool` | — |
| `static func is_valid_sound(kind: String) -> bool` | — |
| `static func is_valid_occasion_kind(kind: String) -> bool` | — |
| `static func is_valid_prayer_mode(mode: String) -> bool` | — |
| `static func normalize_chronicle(raw: Dictionary) -> Dictionary` | Returns an isolated, schema-complete climate_chronicle dictionary with all three buckets. |
| `static func validate_chronicle(chronicle: Dictionary) -> Array[String]` | Validates climate_chronicle shape. Returns empty array on success. |
| `static func validate_blessing(blessing: Dictionary) -> Array[String]` | Validates that a climate blessing respects the strict pure-positive (>= 1.0x) invariant. |
| `static func validate_conditions(cond: Dictionary) -> Array[String]` | Validates CampCalendarModel.conditions() / CampDock.conditions dictionary completeness & ranges. |

### `scripts/contracts/camp_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for Camp Headquarters & Cross-System Camp Hub (本阵): room IDs, cross-system hub action IDs, audio event kinds, snapshot schema & validator.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func is_valid_room(room: String) -> bool` | — |
| `static func room_index(room: String) -> int` | — |
| `static func step_room(current: String, dir: int) -> String` | — |
| `static func is_valid_action(action: String) -> bool` | — |
| `static func is_valid_sound(kind: String) -> bool` | — |
| `static func validate_hub_snapshot(snap: Dictionary) -> Array[String]` | — |

### `CampForageContract` (`scripts/contracts/camp_forage_contract.gd`)

- **基类**: `RefCounted` · **职责**: Read-only view contract for CampForage catalog data (keeps scripts/views/ decoupled from scripts/models/).

| 公开方法签名 | 说明 |
| --- | --- |
| `static func limits() -> Dictionary` | — |
| `static func fish_pool() -> Array` | — |
| `static func fish_def(fish_id: String) -> Dictionary` | — |
| `static func wood_finds() -> Array` | — |

### `CampNpcCatalogView` (`scripts/contracts/camp_npc_catalog_view.gd`)

- **基类**: `RefCounted` · **职责**: Read-only contract facade for view scripts needing neighbor/NPC catalog metadata, schedules, bond titles, story helpers, and gift/action previews without importing mutable model modules (scripts/models/neighbors/camp_npcs.gd or camp_npc_stories.gd) directly.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func all_ids() -> Array[String]` | — |
| `static func npc_of(id: String) -> Dictionary` | — |
| `static func is_known(id: String) -> bool` | — |
| `static func role_to_npc_id(role_name: String) -> String` | — |
| `static func is_unlocked(id: String, camp_level: int) -> bool` | — |
| `static func bond_title(level: int) -> String` | — |
| `static func tier_unlocked_npcs(tier_level: int) -> Array[Dictionary]` | — |
| `static func group_label(group_id: String) -> String` | — |
| `static func home_venue_of(id: String) -> String` | — |
| `static func venue_label(venue_id: String) -> String` | — |
| `static func current_schedule_for(id: String, env := {}, daylight := Vector3.ZERO) -> Dictionary` | — |
| `static func venue_cast(venue_id: String, camp_level: int, env := {}, daylight := Vector3.ZERO, max_count := 4) -> Array[Dictionary]` | — |
| `static func curated_extra_verbs(id: String, has_favor: bool, has_moment: bool, max_extras := 2, bond_level := 5) -> Array[String]` | — |
| `static func action_cost_items(id: String, verb: String, snap: Dictionary) -> Array[Dictionary]` | — |
| `static func action_plain_ui(id: String, verb: String, snap: Dictionary, venue_id := "veranda", env := {}) -> Dictionary` | — |
| `static func active_festival_id(env := {}, snap := {}) -> String` | — |
| `static func owned_bag_gifts(snap: Dictionary, npc_id: String, env := {}) -> Array[Dictionary]` | — |
| `static func ambient_pairs_in_venue(venue_id: String, camp_level: int, env := {}, daylight := Vector3.ZERO) -> Array[Dictionary]` | — |
| `static func charm_spec_of(id: String) -> Dictionary` | — |
| `static func active_moment_for(id: String, env := {}) -> Dictionary` | — |
| `static func contextual_line(id: String, env := {}, verb := "greet", story_index := 0, bond_level := -1, day := 0, news_kind := "") -> String` | — |
| `static func feedback_line(result: Dictionary, env := {}) -> String` | — |
| `static func birthday_on_season_day(season: int, day_in_season: int, days_per_season := 30) -> Array[Dictionary]` | — |

### `scripts/contracts/camp_npc_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for Camp Neighbors & Keepsakes (营地邻里与挚友信物): action IDs, interaction verbs, 7 venues, 3 veranda wings, 14 physical craft artifacts, snapshot schema constants, payload formatters, and runtime snapshot validator.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func format_interact_id(npc_id: String, verb: String) -> String` | — |
| `static func format_venue_verb(venue_id: String) -> String` | — |
| `static func format_moment_verb(moment_key: String) -> String` | — |
| `static func format_dilemma_verb(pair_id: String, side: String) -> String` | — |
| `static func format_festival_verb(occasion_id: String) -> String` | — |
| `static func format_date_verb(choice_idx: int) -> String` | — |
| `static func format_story_verb(choice_idx: int) -> String` | — |
| `static func is_valid_action(action: String) -> bool` | — |
| `static func is_valid_verb(raw_verb: String) -> bool` | — |
| `static func is_valid_venue(venue_id: String) -> bool` | — |
| `static func validate_snapshot(snap: Dictionary) -> Array[String]` | — |

### `scripts/contracts/catalog_schema.gd`

- **基类**: `RefCounted` · **职责**: Lightweight runtime JSON schema validator shared by gameplay catalogs and content editor checks.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func check(value: Variant, shape: Variant, path: String, errors: Array[String]) -> Variant` | — |

### `scripts/contracts/character_motion_contract.gd`

- **基类**: `RefCounted` · **职责**: Unified character motion & presentation contract (single source of truth for all 100 active roles). Presentation-only: never consumed by battle_core simulation.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func clear_cache() -> void` | — |
| `static func roles() -> Dictionary` | — |
| `static func has_role(visual: String) -> bool` | — |
| `static func profile(visual: String) -> Dictionary` | — |
| `static func archetype(visual: String) -> String` | — |
| `static func clip_for(visual: String, slot: String, frames: SpriteFrames = null) -> StringName` | — |
| `static func hit_clip(visual: String, frames: SpriteFrames = null) -> StringName` | — |
| `static func guard_clip(visual: String, frames: SpriteFrames = null) -> StringName` | — |
| `static func dash_clip(visual: String, frames: SpriteFrames = null) -> StringName` | — |
| `static func skill_clip(visual: String, frames: SpriteFrames = null) -> StringName` | — |
| `static func afterimage_spec(visual: String) -> Dictionary` | — |
| `static func locomotion_spec(visual: String) -> Dictionary` | — |
| `static func windup_spec(visual: String) -> Dictionary` | — |
| `static func weapon_socket(visual: String, flip_h: bool = false) -> Vector2` | — |
| `static func validate(library: RefCounted) -> Array[String]` | — |

### `scripts/contracts/codex_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for the Monster & Folklore Codex (图鉴六卷): volume identifiers, entry lifecycle states, action/sound event kinds, and snapshot schema validation.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func validate_spread_interface(spread: Object) -> Array[String]` | — |
| `static func is_valid_volume(volume: String) -> bool` | — |
| `static func is_valid_sound(kind: String) -> bool` | — |
| `static func validate_snapshot(snapshot: Dictionary) -> Array[String]` | Validates that snapshot().codex strictly conforms to the Codex contract. Returns an empty array when valid, or human-readable error strings otherwise. |

### `scripts/contracts/copy_catalog.gd`

- **基类**: `RefCounted` · **职责**: 从 data/copy/ 分用途读取共用说明、操作反馈和物品描述。 写作规则与模板维护方式见 docs/development/glossary.md。

| 公开方法签名 | 说明 |
| --- | --- |
| `static func action_reason(code: StringName, args: Array = []) -> String` | — |
| `static func feedback_for_rich_text(key: String) -> String` | — |
| `static func bag_tooltip(key: String) -> String` | — |
| `static func camp_tooltip(key: String) -> String` | — |
| `static func help_tooltip(key: String) -> String` | — |
| `static func item_desc_template(item_id: String) -> String` | Preserve an explicit icon only when the view is displaying the authored description. |
| `static func item_desc_for_rich_text(item_id: String, fallback: String) -> String` | — |
| `static func item_desc(item_id: String) -> String` | — |
| `static func material_desc(mat_id: String, metal_period_text := "") -> String` | — |
| `static func inscription_desc(kind_id: String) -> String` | — |
| `static func doctrine_desc(doc_id: String) -> String` | — |
| `static func oil_desc(oil_id: String) -> String` | — |
| `static func validate_self() -> Array[String]` | 契约自检：确认文案表齐全、无空值、单条简洁不啰嗦且零淘汰词。 |

### `scripts/contracts/copy_format.gd`

- **基类**: `RefCounted` · **职责**: 全游戏统一文案格式化契约（纯静态函数，零视图依赖、零磁盘 I/O）。

| 公开方法签名 | 说明 |
| --- | --- |
| `static func quote(text: String) -> String` | — |
| `static func inscription_name(base_name: String, tier: int) -> String` | — |
| `static func level_step(before: int, after: int) -> String` | — |
| `static func level(lv: int) -> String` | — |
| `static func level_with_cap(current: int, cap: int) -> String` | — |
| `static func gear_level(lv: int) -> String` | — |
| `static func count(amount: int) -> String` | — |
| `static func amount_exact(value: int, ascii_minus := false) -> String` | — |
| `static func amount_short_exact(value: int) -> String` | Exact integer-or-one-decimal abbreviation (never invents rounded digits; used by camp/view prices). |
| `static func amount_compact(value: int) -> String` | — |
| `static func duration_words(seconds: int) -> String` | — |
| `static func signed_int(value: int, suffix := "") -> String` | — |
| `static func percent_delta(pct: int) -> String` | — |
| `static func ratio(current: int, total: int, spaced := false) -> String` | — |
| `static func arrow_step(before_text: String, after_text: String) -> String` | — |
| `static func meta(left: Variant, right: Variant) -> String` | — |
| `static func join_meta(parts: Variant, sep := META_SPACE) -> String` | — |
| `static func split_meta(text: String, allow_empty := true, maxsplit := 0) -> PackedStringArray` | — |
| `static func resource_icon(res_id: String) -> String` | — |
| `static func inline_icon(id: String, alt: String) -> String` | — |
| `static func resource_item(res_id: String, amount: int, signed := false, use_mul := false, icons := false) -> String` | — |
| `static func resource_bundle(bundle: Dictionary, sep := META_SPACE, signed := false, use_mul := false, empty_text := "", icons := false) -> String` | — |
| `static func member_status(lv: int, team_index := -1) -> String` | — |
| `static func shortcut_hint(label: String, key_text: String) -> String` | — |
| `static func is_concise_button(label: String, max_chars := 6) -> bool` | — |

### `scripts/contracts/copy_spacing.gd`

- **基类**: `RefCounted` · **职责**: Typography shared by Glossary and CopyFormat without a circular dependency.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func inline_gap(size: int) -> int` | — |
| `static func field_gap(size: int) -> int` | — |
| `static func level(value: int) -> String` | — |
| `static func resolve_levels(text: String) -> String` | — |
| `static func replace_legacy(text: String) -> String` | — |
| `static func clean(text: String) -> String` | — |
| `static func join_parts(parts: Variant, separator := GAP) -> String` | — |

### `scripts/contracts/expedition_module.gd`

- **基类**: `RefCounted` · **职责**: PvE owner supplies selections, validation and combat. Defaults stay unavailable.
- **信号**: `preparation_changed(stage: String, team: String, valid: bool, reason: String)`, `availability_changed(available: bool)`, `map_changed(texture: Texture2D, locations: Array, selected_id: String)`, `battle_changed(snapshot: Dictionary)`

| 公开方法签名 | 说明 |
| --- | --- |
| `func is_available() -> bool` | — |
| `func preparation() -> Dictionary` | — |
| `func request_stage_selection() -> void` | — |
| `func map_presentation() -> Dictionary` | Locations: {id, label, available, reason} automatically form a horizontal route; optional route_index sorts it, landmark_kind chooses art and route_focus sets the initial chapter. Legacy position: Vector2 in 0..1 maps work unless route_index explicitly opts into the expandable layout. |
| `func shared_map_inputs() -> Array` | Inputs that affect another team's route. Unknown providers keep unconditional refreshes. |
| `func request_stage(id: String) -> void` | — |
| `func request_team_selection() -> void` | — |
| `func request_start() -> void` | — |
| `func request_deploy() -> void` | 战前排兵布阵契约：默认回退为直接开战，保持外部/测试 stub 完全兼容。 |
| `func preview_wave(_offset: int) -> void` | — |
| `func toggle_deployment_fixed(_hero_id: String) -> Dictionary` | — |
| `func move_deployment(_hero_id: String, _cell: Vector2i) -> Dictionary` | — |
| `func deploy_bench_hero(_hero_id: String, _cell: Vector2i) -> Dictionary` | — |
| `func recall_deployed_hero(_hero_id: String) -> Dictionary` | — |
| `func quick_deploy_bench_hero(_hero_id: String) -> Dictionary` | — |
| `func reset_deployment() -> void` | — |
| `func confirm_deployment() -> Dictionary` | — |
| `func sync_deployment_party() -> void` | — |
| `func cancel_deployment() -> void` | — |
| `func redeploy_current() -> void` | — |
| `func abort_run() -> bool` | 中止正在进行的远征并回到地图（不发奖励）。默认实现什么都不做， 返回 true 表示"确实停掉了一场正在运行的远征"。 |
| `func settle_map() -> void` | 结算面板上的三个出口。默认实现退回地图，免得别的模块接入时按钮点了没反应。 |
| `func settle_retry() -> void` | — |
| `func settle_next() -> void` | — |
| `func reset_session() -> void` | — |
| `func toggle_pause() -> void` | — |
| `func set_playback_speed(_speed: float) -> void` | — |

### `scripts/contracts/expedition_team_status.gd`

- **基类**: `RefCounted` · **职责**: Shared display state for a team's battle snapshot.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func kind(snapshot: Dictionary) -> Kind` | — |
| `static func label(snapshot: Dictionary) -> String` | — |
| `static func is_fighting(snapshot: Dictionary) -> bool` | — |
| `static func destination(team: int, snapshot: Dictionary) -> String` | 两种营地窗口共用的入口文字，跟随正在查看的队伍及其战斗阶段。 |

### `scripts/contracts/floating_reminders.gd`

- **基类**: `RefCounted` · **职责**: Collects the active reminders in display priority order, keyed by stable ID.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func collect(snapshot: Dictionary, defeated_teams: int) -> Dictionary[String, String]` | — |
| `static func dock_signals(snapshot: Dictionary, defeated_teams := 0) -> Dictionary` | — |

### `scripts/contracts/forge_contract.gd`

- **基类**: `RefCounted` · **职责**: Canonical contract for the Forge Workshop (锻造坊): station keys, gameplay action IDs, procedural smithy audio events, snapshot schema & validator.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func is_valid_station(key: String) -> bool` | — |
| `static func is_valid_action(action: String) -> bool` | — |
| `static func is_valid_sound(kind: String) -> bool` | — |
| `static func validate_snapshot(snap: Dictionary) -> Array[String]` | — |

### `GameCatalogView` (`scripts/contracts/game_catalog_view.gd`)

- **基类**: `RefCounted` · **职责**: Read-only contract facade for view scripts that need static catalog metadata (job caps, economy constants, character titles/groups, neighbor profiles, shop/forge/codex/expedition read-only metadata) without importing mutable model modules directly.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func job_cap(camp_level: int) -> int` | — |
| `static func materials() -> Array` | — |
| `static func material_name(mat_id: String) -> String` | — |
| `static func achievement_slots() -> Array` | Only structural fields are used to prepare unbound, hidden cards. |
| `static func achievement_stages() -> Array` | — |
| `static func metal_period() -> int` | — |
| `static func offline_cap_seconds() -> int` | — |
| `static func lobby_refresh_cost() -> int` | — |
| `static func camp_gold(camp_lv: int) -> int` | — |
| `static func camp_wood(camp_lv: int) -> int` | — |
| `static func bag_wood_bundle_amount(camp_lv: int) -> int` | — |
| `static func bag_is_artisan_npc(npc_id: String) -> bool` | — |
| `static func npc_active_festival_id(state: Dictionary, snapshot: Dictionary = {}) -> String` | — |
| `static func keepsake_of_id(kid: String) -> Dictionary` | — |
| `static func member_stats(member: Dictionary, forge_mods := {}) -> Dictionary` | — |
| `static func regions() -> Array` | — |
| `static func heroes() -> Array` | — |
| `static func canonical_stage_id(stage_id: String) -> String` | — |
| `static func character_title(character_id: String) -> String` | — |
| `static func career_routes(base: String) -> Dictionary` | Display a career's current form without changing the original art pool used for slot allocation. |
| `static func career_has_talents(base: String) -> bool` | Character sheets and the folio read the same progression tables as battle. |
| `static func career_milestones() -> Array` | — |
| `static func career_skill_names(handler: String) -> Dictionary` | — |
| `static func career_point_caps() -> Array` | — |
| `static func career_title(key: String) -> String` | — |
| `static func career_key_for_visual(visual: String) -> String` | — |
| `static func character_group_id(character_id: String) -> String` | — |
| `static func character_group_label(group_key: String) -> String` | — |
| `static func character_group_title(character_id: String) -> String` | — |
| `static func character_profiles() -> Dictionary` | — |
| `static func neighbor_list() -> Array` | — |
| `static func neighbor_profile(npc_id: String) -> Dictionary` | — |
| `static func neighbor_record(npc_id: String) -> Dictionary` | — |
| `static func neighbor_ids() -> Array[String]` | — |
| `static func is_known_neighbor(npc_id: String) -> bool` | — |
| `static func is_neighbor_unlocked(npc_id: String, camp_level: int) -> bool` | — |
| `static func neighbor_bond_title(level: int) -> String` | — |
| `static func neighbor_group_label(group_id: String) -> String` | — |
| `static func neighbor_feedback_line(result: Dictionary, env := {}) -> String` | — |
| `static func role_to_npc_id(role_name: String) -> String` | — |
| `static func festival_name(occasion_id: String) -> String` | — |
| `static func trinket_item_def(item_id: String) -> Dictionary` | — |
| `static func festival_trinket_for(occasion_id: String) -> String` | — |
| `static func occasion_art_id(occasion_id: String) -> String` | — |
| `static func shop_curio_sets() -> Array` | — |
| `static func shop_item_def(item_id: String) -> Dictionary` | — |
| `static func weather_pray_yield(camp_level: int, weather_tag: String, tier := 1) -> Dictionary` | — |
| `static func forge_smelt_materials() -> Array` | — |
| `static func forge_smelt_batch_options() -> Array` | — |
| `static func freeze(value: Variant) -> void` | — |
| `static func total_expedition_stages() -> int` | — |
| `static func residence_next_floor_camp(camp_level: int) -> int` | — |
| `static func residence_unlocked_floors(camp_level: int) -> int` | — |
| `static func neighbor_unlock_tiers() -> Array` | — |
| `static func neighbor_tier_unlocked_count(camp_level: int) -> int` | — |
| `static func camp_decree_default() -> String` | — |
| `static func camp_decree_short(decree_id: String) -> String` | — |
| `static func camp_decree_specs(active_id: String) -> Array` | — |
| `static func expedition_drop_sources(item_id: String) -> Array` | — |
| `static func expedition_monster_drops(visual: String) -> Array` | — |
| `static func bag_item_def(item_id: String) -> Dictionary` | — |
| `static func max_charm_wins() -> int` | — |
| `static func region_name(region_index: int) -> String` | — |
| `static func expedition_stage_id_at(index: int) -> String` | — |
| `static func expedition_stage_name_at(index: int) -> String` | — |
| `static func expedition_enemy_preview(index: int) -> Dictionary` | Enemy-only board for the race lobby. No player party, deployment or battle is created. |
| `static func codex_monster_attributes(visual: String) -> Dictionary` | Descriptive bands only. A first encounter is not a permanent stat line. |
| `static func codex_encounter_catalog() -> Dictionary` | — |
| `static func codex_playable_human_ids() -> Array[String]` | — |
| `static func codex_playable_monster_ids() -> Array[String]` | — |
| `static func codex_stage_monster_entries(stage_index: int) -> Array` | — |
| `static func codex_item_category_labels() -> Dictionary` | — |
| `static func codex_item_rarity_labels() -> Dictionary` | — |
| `static func codex_item_entries(presentation: Dictionary) -> Array[Dictionary]` | — |
| `static func codex_item_summary_counts(entries: Array[Dictionary]) -> Dictionary` | — |
| `static func codex_almanac_category_labels() -> Dictionary` | — |
| `static func codex_almanac_season_short() -> Array` | — |
| `static func codex_almanac_entries(chronicle: Dictionary, live_context := {}) -> Array[Dictionary]` | — |
| `static func party_cap(camp_level: int) -> int` | — |
| `static func roster_cap(camp_level: int) -> int` | — |
| `static func spec_of(archetype: String, spec_id: String) -> Dictionary` | — |
| `static func archetype_for_visual(visual_id: String) -> String` | — |
| `static func bag_is_curio_id(item_id: String) -> bool` | — |
| `static func forge_smelt_ratio(kind: String, level := 0) -> Dictionary` | — |
| `static func forge_smelt_batch_quote(ratio: Dictionary, batches: int, discount: float) -> Dictionary` | — |
| `static func forge_smelt_output_room(stock: int) -> int` | — |
| `static func forge_max_smelt_batches(ratio: Dictionary, discount: float, source: int, gold: int, target: int) -> int` | — |
| `static func expedition_region_of(index: int) -> int` | — |
| `static func expedition_encounter_stats(stage_index: int, wave_index: int, enemy: Dictionary, average_level: float) -> Dictionary` | — |
| `static func expedition_class_stats(archetype: String) -> Dictionary` | — |
| `static func expedition_class_override(visual: String) -> String` | — |
| `static func expedition_definition(hero_id: String, member: Dictionary, visual: String, combat_mods := {}) -> Dictionary` | — |
| `static func calendar_weathers() -> Array` | — |
| `static func expedition_weather_bonus(ctx: Dictionary) -> Dictionary` | — |
| `static func codex_almanac_summary_counts(entries: Array[Dictionary]) -> Dictionary` | — |

### `GameText` (`scripts/contracts/game_text.gd`)

- **基类**: `RefCounted` · **职责**: JSON templates are loaded once as Godot resources. Callers supply runtime arguments. Supports zero-overhead default Chinese lookups plus optional TranslationServer locale overlays under `res://data/copy/locales/<lang>/<table>.json` with automatic fallback.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func clear_cache() -> void` | — |
| `static func set_locale(locale: String) -> void` | — |
| `static func active_locale() -> String` | — |
| `static func battle_ui(key: String, keep_icons := false) -> String` | — |
| `static func camp_ui(key: String, keep_icons := false) -> String` | — |
| `static func codex_ui(key: String, keep_icons := false) -> String` | — |
| `static func forge_ui(key: String, keep_icons := false) -> String` | — |
| `static func interface(key: String) -> String` | — |
| `static func npc_dialogue(key: String, fields: Dictionary = {}) -> String` | — |
| `static func npc_interactions(key: String, fields: Dictionary = {}) -> String` | — |
| `static func residence_ui(key: String, keep_icons := false) -> String` | — |
| `static func settings_ui(key: String) -> String` | — |
| `static func shop_bag_ui(key: String, keep_icons := false) -> String` | — |
| `static func almanac_ui(key: String) -> String` | — |
| `static func gear_workshop(key: String) -> String` | — |
| `static func career_tree(key: String) -> String` | — |
| `static func stage_drop(key: String) -> String` | — |
| `static func five_class(key: String) -> String` | — |

### `scripts/contracts/gameplay_module.gd`

- **基类**: `RefCounted` · **职责**: Implement this port to replace the prototype without changing the UI.
- **信号**: `changed`, `message(text: String)`

| 公开方法签名 | 说明 |
| --- | --- |
| `func begin_change_batch() -> void` | Synchronous domain operations use these notifications to publish committed state. |
| `func end_change_batch() -> void` | — |
| `func after_change_batch(callback: Callable) -> void` | — |
| `func notify_changed() -> void` | — |
| `func notify_message(text: String) -> void` | — |
| `func snapshot() -> Dictionary` | — |
| `func progress() -> Dictionary` | — |
| `func availability(_action: String, _id := "") -> Dictionary` | — |
| `func execute(_action: String, _id := "") -> Dictionary` | — |
| `func tick(_delta: float) -> void` | — |
| `func export_state() -> Dictionary` | — |
| `func restore_state(_state: Dictionary) -> void` | — |
| `func replace_session(state: Dictionary) -> void` | — |
| `func initial_state() -> Dictionary` | — |
| `func apply_offline(_now: int) -> Dictionary` | — |

### `scripts/contracts/glossary.gd`

- **基类**: `RefCounted` · **职责**: 全游戏统一术语读取契约。公共配置与业务记录各维护一次正式名。

| 公开方法签名 | 说明 |
| --- | --- |
| `static func has_retired_term(text: String, term: String) -> bool` | — |
| `static func resolve_copy(text: String, keep_icons := false) -> String` | — |
| `static func icon_alt(id: String, supplied := "") -> String` | — |
| `static func resolve_copy_data(data: Variant) -> Variant` | — |
| `static func is_known_resource(id: String) -> bool` | — |
| `static func resource_name(id: String) -> String` | — |
| `static func resource_note(id: String) -> String` | — |
| `static func resource_tip(id: String) -> String` | — |
| `static func resource_regex_pattern() -> String` | 供 ResourceText 内联图标匹配使用的正则：排除「琥珀挂坠」「琥珀石像」「琥珀清酒」与旧称「柴犬琥珀」误匹配。 |
| `static func is_known_job(id: String) -> bool` | — |
| `static func job_name(id: String) -> String` | — |
| `static func job_material(id: String) -> String` | — |
| `static func page_name(key: String) -> String` | — |
| `static func page_names_map() -> Dictionary` | — |
| `static func window_title(page_key: String) -> String` | — |
| `static func camp_hall_name(room_key: String) -> String` | — |
| `static func camp_venue_name(venue_id: String) -> String` | — |
| `static func forge_station_name(station_key: String) -> String` | — |
| `static func shop_station_name(station_key: String) -> String` | — |
| `static func team_name(index: int) -> String` | — |
| `static func team_lineup_caption(index: int) -> String` | — |
| `static func team_member_taken_reason(index: int) -> String` | — |
| `static func team_stage_busy_reason(index: int) -> String` | — |
| `static func bond_title(level: int) -> String` | — |
| `static func team_status(id: String) -> String` | — |
| `static func talent_tier_name(tier_id: String) -> String` | — |
| `static func stat_name(stat_id: String) -> String` | — |
| `static func verb(action_key: String) -> String` | — |
| `static func item_name(item_id: String) -> String` | — |
| `static func inscription_name(kind_id: String) -> String` | — |
| `static func oil_name(oil_id: String) -> String` | — |
| `static func doctrine_name(doc_id: String) -> String` | — |
| `static func keepsake_name(ks_id: String) -> String` | — |
| `static func npc_name(npc_id: String) -> String` | — |
| `static func npc_title(npc_id: String) -> String` | — |
| `static func npc_display(npc_id: String) -> String` | — |
| `static func region_name(index: int) -> String` | — |
| `static func validate_self() -> Array[String]` | 契约自检：确保词典完整、无空值、无重名且正式词不落入淘汰词清单。 |

### `BeginnerGuide` (`scripts/contracts/guide/beginner_guide.gd`)

- **基类**: `RefCounted` · **职责**: Stage lessons for new expeditions and compatibility evaluator for legacy saves. Reads either raw model state or projected UI snapshots with zero scene/model coupling.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func locked_until(state: Dictionary, key: String) -> int` | — |
| `static func fresh() -> Dictionary` | — |
| `static func valid_tasks(value: Variant) -> bool` | — |
| `static func allowed(state: Dictionary, feature: String) -> bool` | — |
| `static func record(state: Dictionary, feature: String) -> void` | — |
| `static func can_select(state: Dictionary, id: String, skip: bool) -> bool` | — |
| `static func select_task(state: Dictionary, id: String, skip: bool) -> void` | — |
| `static func prerequisite(state: Dictionary, feature: String) -> String` | — |
| `static func payout(summary: Dictionary, target: String) -> Dictionary` | — |
| `static func evaluate_state(state: Dictionary) -> Dictionary` | — |
| `static func evaluate_snapshot(snapshot: Dictionary) -> Dictionary` | — |

### `scripts/contracts/item_effects.gd`

- **基类**: `RefCounted` · **职责**: Read-only contract exposing declarative item effect specs from data/item_effects.json.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func spec(id: String) -> Dictionary` | — |
| `static func amount(id: String, rules: Dictionary, camp: int, args: Dictionary = {}) -> int` | — |
| `static func validate_args(id: String, args: Dictionary) -> bool` | — |

### `scripts/contracts/map_crossings.gd`

- **基类**: `RefCounted` · **职责**: Optional map crossing contract shared by core navigation and presentation. Entries with kind=="bridge" narrow the walkable corridor inside each bridge cell to [BRIDGE_CORRIDOR_MIN, BRIDGE_CORRIDOR_MAX] along the cross-bridge axis so simulated trajectories stay on the painted bridge deck, while map.visual remains strictly presentation-only.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func cells_of(entry: Dictionary) -> Array[Vector2i]` | — |
| `static func decode(map: Dictionary, errors: Array[String]) -> Array[Dictionary]` | — |
| `static func legacy_axis(map: Dictionary, cell: Vector2i) -> Vector2i` | — |
| `static func bridge_guardrail_rects(map: Dictionary) -> Array[Rect2]` | Returns obstacle rectangles for explicit map.crossings bridges that narrow each bridge span to [BRIDGE_CORRIDOR_MIN, BRIDGE_CORRIDOR_MAX] across its width and seal seams against adjacent '#' water walls without blocking any walkable land cells. |

### `PageContract` (`scripts/contracts/page_contract.gd`)

- **基类**: `RefCounted` · **职责**: Standard cross-page environment value object and optional lifecycle adapter contract. Carries live environment values to pages without passing the dock node.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func route_standalone_shortcut(page: Control, event: InputEvent) -> void` | Standalone page scenes do not have a management-window input dispatcher. |
| `static func make_environment(camp_dock: Node, presentation: Dictionary = {}) -> Dictionary` | — |
| `static func make_page_environment(camp_dock: Control, clock_text: String, chronicle: Dictionary, event: StringName, minute: int) -> Dictionary` | — |
| `static func weather_category(conditions: Dictionary, rates: Vector2) -> String` | — |
| `static func validate_environment(env: Dictionary) -> Array[String]` | — |

### `scripts/contracts/residence_contract.gd`

- **基类**: `RefCounted` · **职责**: Single source of truth for Residence ("居所") layout constants, audio cue IDs, animation timings, and snapshot/entry validation contracts.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func is_valid_sound(kind: String) -> bool` | — |
| `static func is_valid_life_state(state: String) -> bool` | — |
| `static func is_valid_emote(kind: String) -> bool` | — |
| `static func sound_volume_db(kind: String) -> float` | — |
| `static func sound_cooldown_ms(kind: String) -> int` | — |
| `static func make_hall_entry(visual_id: String, member_id: String, display_name: String, owned: bool, level: int, state := "", status := "", sort_rank := 0) -> Dictionary` | — |
| `static func validate_hall_entry(entry: Dictionary) -> Array[String]` | — |
| `static func validate_stage_state(state: Dictionary) -> Array[String]` | — |

### `BattleUnitSpec` (`scripts/contracts/types/battle_unit_spec.gd`)

- **基类**: `RefCounted` · **职责**: Typed immutable-style DTO for a unit entering point-circle battle simulation. Bridges Dictionary-based JSON/save data and strongly typed GDScript consumers.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func from_dict(raw: Dictionary) -> RefCounted` | — |
| `func to_dict() -> Dictionary` | — |

### `EconomyDelta` (`scripts/contracts/types/economy_delta.gd`)

- **基类**: `RefCounted` · **职责**: Typed resource ledger delta using Godot 4.7 typed Dictionary[StringName, int]. Eliminates stringly-typed `.get("gold", 0)` boilerplate across reward and cost paths.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func from_dict(raw: Dictionary, source_channel: StringName = &"general") -> RefCounted` | — |
| `func add(resource_id: StringName, amount: int) -> void` | — |
| `func merge_delta(other: Variant) -> void` | — |
| `func amount_of(resource_id: StringName) -> int` | — |
| `func is_empty() -> bool` | — |
| `func to_dict() -> Dictionary` | — |
<!-- GENERATED:END:api_contracts -->
