<!-- doc-meta: kind=generated status=generated -->
# 核心服务 API 参考（`scripts/services/`）

[API 参考索引](README.md) · [成员对接接口清单](integration.md) · [工程性能与统一服务规范](../engineering-standards.md)

本页由 `tools/api_doc_extractor.py` 从 `scripts/services/*.gd` 自动抽取生成，严禁手工编辑生成区块。运行 `python3 tools/sync_docs_generated.py` 同步最新签名。

<!-- GENERATED:BEGIN:api_services -->
> 以下接口文档由 `python3 tools/sync_docs_generated.py` 直接解析源码强类型签名与 `##` 注释生成（共 **18** 份模块、**10** 个信号、**180** 个公开方法）；严禁手工修改生成区。

跨系统基础设施均通过 `AppServices.of(self)` 获取，严禁 Autoload。持久化细分校验器（`scripts/services/save_validation/`，14 份）与版本迁移链（`scripts/services/save_migrations/`，5 份）由 `SaveStore` / `SaveSchema` 统一调度。

### `ActionRegistry` (`scripts/services/action_registry.gd`)

- **基类**: `RefCounted` · **职责**: Domain-segmented gameplay action command dispatcher. Decouples domain action handlers (forge, bag/shop, npc, archive, etc.) from monolithic GameModel.availability()/execute() branches while preserving 100% backward compatibility.

| 公开方法签名 | 说明 |
| --- | --- |
| `func set_event_bus(event_bus: AppEventBus) -> void` | — |
| `func register_action(action: String, avail_fn: Callable, exec_fn: Callable, domain: StringName = &"core") -> void` | — |
| `func register_actions(actions: Array, avail_fn: Callable, exec_fn: Callable, domain: StringName = &"core") -> void` | — |
| `func register_prefix(prefix: String, avail_fn: Callable, exec_fn: Callable, domain: StringName = &"core") -> void` | — |
| `func registration_revision() -> int` | — |
| `func has_handler(action: String) -> bool` | — |
| `func domain_of(action: String) -> StringName` | — |
| `func availability(model: RefCounted, action: String, id: String, missing_result: Dictionary = {}) -> Dictionary` | — |
| `func execute(model: RefCounted, action: String, id: String, missing_result: Dictionary = {}) -> Dictionary` | — |
| `func registered_domains() -> Dictionary` | — |

### `AppEventBus` (`scripts/services/app_event_bus.gd`)

- **基类**: `RefCounted` · **职责**: Typed cross-system event bus for decoupled UI, audio, environment, and domain notifications. Owned by AppServices (never an Autoload), keeping headless unit tests 100% isolated.
- **信号**: `environment_changed(env: Dictionary)`, `motion_changed(enabled: bool)`, `audio_requested(domain: StringName, kind: String)`, `page_navigated(from_page: String, to_page: String)`, `message_posted(text: String, level: StringName)`, `action_executed(action: String, id: String, domain: StringName, result: Dictionary)`, `npc_feedback_emitted(result: Dictionary)`

| 公开方法签名 | 说明 |
| --- | --- |
| `func emit_environment(env: Dictionary) -> void` | — |
| `func emit_motion(enabled: bool) -> void` | — |
| `func emit_audio(domain: StringName, kind: String) -> void` | — |
| `func emit_page_navigated(from_page: String, to_page: String) -> void` | — |
| `func emit_message(text: String, level: StringName = &"info") -> void` | — |
| `func emit_action(action: String, id: String, domain: StringName, result: Dictionary) -> void` | — |
| `func emit_npc_feedback(result: Dictionary) -> void` | — |
| `func clear_all() -> void` | — |

### `AppServices` (`scripts/services/app_services.gd`)

- **基类**: `RefCounted` · **职责**: Explicit, non-Autoload service container assembled at the composition root (main.gd). Supports tree-scoped lookup via AppServices.of(node) and stackable test scopes so headless unit tests stay 100% isolated without global singleton leaks.

| 公开方法签名 | 说明 |
| --- | --- |
| `func attach_engine_logger() -> bool` | — |
| `func detach_engine_logger() -> void` | — |
| `func enable_session_logging(dir_path := "user://logs") -> Error` | — |
| `static func install(root_node: Node, services: AppServices) -> void` | — |
| `static func uninstall(root_node: Node) -> void` | — |
| `static func push_test_scope(services: AppServices) -> void` | — |
| `static func pop_test_scope() -> void` | — |
| `static func of(node: Node = null) -> AppServices` | — |
| `static func engine_metrics() -> Dictionary` | — |
| `func record_snapshot_ms(ms: float) -> void` | — |
| `func install_performance_monitors(providers: Dictionary = {}) -> int` | — |
| `func uninstall_performance_monitors() -> void` | — |
| `func custom_monitor_ids() -> Array[StringName]` | — |
| `func export_diagnostic_bundle(path: String, extra: Dictionary = {}) -> Error` | — |
| `func dispose() -> void` | — |

### `AudioService` (`scripts/services/audio_service.gd`)

- **基类**: `RefCounted` · **职责**: Unified audio bus controller & domain sound router. Manages the 5-bus layout (Master / UI / SFX / Ambient / BGM), per-bus volume/mute state, ambient ducking, preference persistence, and centralized domain sound playback.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func ensure_buses() -> void` | — |
| `static func ensure_bus_effects() -> void` | — |
| `func set_indoor_muffle(muffled: bool, cutoff_hz := 1450.0) -> void` | — |
| `func is_indoor_muffled() -> bool` | — |
| `func set_room_reverb(enabled: bool, wet := 0.10) -> void` | — |
| `func is_room_reverb_enabled() -> bool` | — |
| `func dsp_state() -> Dictionary` | — |
| `static func resolve_bus(preferred: StringName) -> StringName` | — |
| `func bind_backends(ui_audio: Node, camp_ambient: Node = null, expedition_ambient: Node = null, thunder: Node = null) -> void` | — |
| `func play(domain: StringName, kind: String) -> bool` | — |
| `func set_ui_sfx_enabled(enabled: bool) -> void` | — |
| `func is_ui_sfx_enabled() -> bool` | — |
| `func set_ambient_enabled(enabled: bool) -> void` | — |
| `func is_ambient_enabled() -> bool` | — |
| `func set_thunder_enabled(enabled: bool) -> void` | — |
| `func set_window_silent(value: bool) -> void` | — |
| `func set_compact_quiet(value: bool) -> void` | — |
| `func set_bus_volume(bus_name: StringName, percent: int) -> void` | — |
| `func get_bus_volume(bus_name: StringName) -> int` | — |
| `func set_bus_muted(bus_name: StringName, muted: bool) -> void` | — |
| `func is_bus_muted(bus_name: StringName) -> bool` | — |
| `func duck_ambient(db_offset: float) -> void` | — |
| `func clear_ambient_duck() -> void` | — |
| `func apply_preferences(values: Dictionary) -> void` | — |
| `func export_preferences() -> Dictionary` | — |
| `func recent_plays() -> Array[Dictionary]` | — |
| `func clear_history() -> void` | — |

### `scripts/services/cache_registry.gd`

- **基类**: `RefCounted` · **职责**: Tracks loaded cache owners without extending their script lifetime.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func register(cleanup: Callable) -> void` | — |
| `static func registered_count() -> int` | — |
| `static func clear_all() -> void` | — |

### `EngineLoggerBridge` (`scripts/services/engine_logger_bridge.gd`)

- **基类**: `Logger` · **职责**: Bridges Godot 4.7 native C++ / GDScript / Shader errors & warnings into GameLogger via OS.add_logger(), capturing structured ScriptBacktrace frames without recursion.

| 公开方法签名 | 说明 |
| --- | --- |
| `func attach() -> bool` | — |
| `func detach() -> void` | — |
| `func is_attached() -> bool` | — |

### `GameLogger` (`scripts/services/game_logger.gd`)

- **基类**: `RefCounted` · **职责**: Structured leveled diagnostic logger (Logging 2.0): - Session ID + ISO-8601 wall-clock timestamps + monotonic tick_ms - 512-entry ring buffer with 5s rate-limit deduplication (prevents frame-loop flooding) - Automatic PII / home-directory path & raw-save redaction - Optional rotating JSONL session file persistence (max 5 files x 256 KB; off by default in headless tests) - Automatic AppEventBus tracing, Godot 4.7 EngineLoggerBridge sink, and diagnostic bundle export

| 公开方法签名 | 说明 |
| --- | --- |
| `static func sanitize_text(text: String) -> String` | — |
| `static func sanitize_value(value: Variant, depth := 0) -> Variant` | — |
| `func enable_file_logging(dir_path := "user://logs") -> Error` | — |
| `func disable_file_logging() -> void` | — |
| `func active_log_path() -> String` | — |
| `func log_event(level: int, domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func record_from_engine(level: int, domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func debug(domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func info(domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func warn(domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func error(domain: StringName, message: String, context: Dictionary = {}) -> void` | — |
| `func entries(filter_min_level: int = Level.DEBUG, domain: StringName = &"", limit := MAX_ENTRIES) -> Array[Dictionary]` | — |
| `func counts() -> Dictionary` | — |
| `func build_diagnostic_report(extra: Dictionary = {}) -> Dictionary` | — |
| `func export_diagnostic_json(path: String, extra: Dictionary = {}) -> Error` | — |
| `func clear() -> void` | — |
| `func dispose() -> void` | — |

### `InputActions` (`scripts/services/input_actions.gd`)

- **基类**: `RefCounted` · **职责**: Canonical semantic input action table and rebinding API backed by Godot's InputMap. Eliminates scattered raw KEY_* checks for global navigation, modal/drawer escape, and page stepping.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func ensure_registered() -> void` | — |
| `static func rebind(action_name: StringName, keycodes: Array) -> bool` | — |
| `static func reset_to_defaults() -> void` | — |
| `static func export_overrides() -> Dictionary` | — |
| `static func apply_overrides(overrides: Dictionary) -> void` | — |
| `static func matches(event: InputEvent, action_name: StringName) -> bool` | — |
| `static func tab_step(event: InputEventKey, allow_shift := false) -> int` | Signed page-local tab movement. The almanac uses Shift to browse a season. |
| `static func matched_page(event: InputEvent) -> String` | — |
| `static func display_label(action_name: StringName) -> String` | — |

### `InputRouter` (`scripts/services/input_router.gd`)

- **基类**: `RefCounted` · **职责**: Priority-ordered back/escape dispatch stack & text-input-safe semantic action matcher. Replaces hardcoded cascading `if active_page == ...` escape chains with declarative layer registration.

| 公开方法签名 | 说明 |
| --- | --- |
| `func register_back_handler(id: StringName, priority: int, handler: Callable, requires_close_allowed := false, keyboard_only := false) -> void` | — |
| `func unregister_back_handler(id: StringName) -> void` | — |
| `func has_back_handler(id: StringName) -> bool` | — |
| `func back_handler_order() -> Array[StringName]` | — |
| `func dispatch_back(allow_close_window := true, from_keyboard := false) -> bool` | — |
| `func is_text_input_focused(viewport: Viewport) -> bool` | — |
| `func match_action(event: InputEvent, action_name: StringName) -> bool` | — |
| `func clear() -> void` | — |

### `scripts/services/login_store.gd`

- **基类**: `RefCounted` · **职责**: Stores an opaque session separately from game saves. Only the OS user can unlock it. Call read/write/erase_key on WorkerService. Never pass a token in command arguments.

| 公开方法签名 | 说明 |
| --- | --- |
| `func sync_receipt(save_path: String) -> Dictionary` | — |
| `func bind_progress(save_path: String, user: String, revision: int, stamp: int, away: bool) -> void` | — |
| `func forget_progress() -> void` | — |
| `func exists() -> bool` | — |
| `func forget() -> String` | Invalidate in-flight writes before removing the local handle, even while offline. |
| `func write_task(username: String, token: String) -> Callable` | — |
| `func read() -> Dictionary` | — |
| `static func erase_key(handle: String) -> void` | — |

### `NotificationService` (`scripts/services/notification_service.gd`)

- **基类**: `RefCounted` · **职责**: Unified notification dispatcher with deduplication cooldown, priority tagging, capped history ring, and pluggable UI presenter callbacks (toasts & seasonal slips).
- **信号**: `notification_recorded(entry: Dictionary)`

| 公开方法签名 | 说明 |
| --- | --- |
| `func bind_presenters(toast_presenter: Callable, slip_presenter: Callable = Callable()) -> void` | — |
| `func clear_presenters() -> void` | — |
| `static func classify_level(text: String, explicit_level: StringName = &"") -> StringName` | — |
| `static func priority_for(level: StringName) -> int` | — |
| `func notify(text: String, level: StringName = &"", dedupe_key := "", dedupe_ms := DEFAULT_DEDUPE_MS) -> bool` | — |
| `func post_slip(title: String, subtitle: String, stamp_tex: Texture2D = null, accent := Color("9c3e2e"), duration := 5.5, dedupe_key := "", dedupe_ms := 4000, context: Dictionary = {}) -> bool` | — |
| `func history(limit := MAX_HISTORY) -> Array[Dictionary]` | — |
| `func last_notice() -> Dictionary` | — |
| `func clear_history() -> void` | — |

### `PageRegistry` (`scripts/services/page_registry.gd`)

- **基类**: `RefCounted` · **职责**: Centralized registry for pages and persistent HUD/overlay components. Unifies sound_requested -> AppEventBus routing, single-call motion/environment fan-out, session reset broadcasting, and active-page escape/shortcut lookup.

| 公开方法签名 | 说明 |
| --- | --- |
| `func register(key: String, node: Node, config: Dictionary = {}) -> void` | Register a page or persistent view surface. Optional config keys: - audio_domain: StringName (auto-wires node.sound_requested -> AppEventBus.emit_audio) - motion_method: StringName (defaults to &"set_motion_enabled", falls back to &"set_enabled" if configured) - is_page: bool (defaults to true) |
| `func register_factory(key: String, factory: Callable, config: Dictionary = {}) -> void` | — |
| `func mount_page(key: String) -> Node` | — |
| `func open_page(key: String, changed: bool) -> void` | — |
| `func play_page_open_sound(key: String) -> bool` | — |
| `func focus_page(key: String, changed: bool) -> void` | — |
| `func active_music_context(active_key: String) -> Dictionary` | — |
| `func has_audible_battle(active_key: String) -> bool` | — |
| `func dispatch_active_back(active_key: String, from_keyboard := false) -> bool` | — |
| `func unregister(key: String) -> void` | — |
| `func has(key: String) -> bool` | — |
| `func get_node_by_key(key: String) -> Node` | — |
| `func keys() -> Array[String]` | — |
| `func snapshot_domains(key: String) -> Array` | — |
| `func present_page(key: String, snapshot: Dictionary, revisions: Dictionary, context: Dictionary) -> void` | — |
| `func invalidate_page(key: String) -> void` | — |
| `func present_environment(key: String, snapshot: Dictionary) -> void` | — |
| `func broadcast_motion(enabled: bool) -> int` | — |
| `func broadcast_environment(env: Dictionary, page_context: Dictionary = {}) -> int` | — |
| `func apply_environment(key: String, env: Dictionary) -> bool` | — |
| `func dispatch_shortcut(active_key: String, event: InputEventKey, viewport: Viewport) -> bool` | — |
| `func dispatch_escape(active_key: String) -> bool` | — |
| `func reset_all_sessions() -> int` | — |
| `func finish_session_reset(snapshot: Dictionary) -> void` | — |
| `func clear() -> void` | — |

### `scripts/services/preferences_store.gd`

- **基类**: `RefCounted` · **职责**: Display, audio, and camp environment preferences persisted separately from game progression. Stored in INI format under `user://interface_settings.cfg` (`[display]` section).

| 公开方法签名 | 说明 |
| --- | --- |
| `static func os_prefers_reduced_motion() -> bool` | Returns true when the OS requests reduced animation (non-headless only). |
| `static func defaults() -> Dictionary` | Returns a copy of default scalar display/audio preference values. |
| `func read() -> Dictionary` | Reads whitelisted keys from the `[display]` section; returns `{}` when missing or unreadable. |
| `func account_initialized() -> bool` | Keep only an installation flag, never an identity, password or session token. |
| `func mark_account_initialized() -> Error` | — |
| `func write(values: Dictionary) -> Error` | Writes whitelisted keys in `values` to the `[display]` section. |

### `scripts/services/save_format.gd`

- **基类**: `RefCounted` · **职责**: Current save version and numeric shape checks for decoded JSON.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func whole(value: Variant, low: int, high: int) -> bool` | — |

### `scripts/services/save_schema.gd`

- **基类**: `RefCounted` · **职责**: Validates the whole save through the ordered domain slices. Only a complete result is published.

| 公开方法签名 | 说明 |
| --- | --- |
| `static func validate(raw: Variant) -> Dictionary` | — |

### `scripts/services/save_store.gd`

- **基类**: `RefCounted` · **职责**: Versioned JSON saves. A validated prior save is kept as a recovery copy.

| 公开方法签名 | 说明 |
| --- | --- |
| `func autosave_writer() -> RefCounted` | — |
| `func write_autosave(snapshot: Dictionary, records: Array = []) -> void` | — |
| `func accept_autosave(writer: RefCounted) -> Error` | Called on the main thread only after the worker has finished. |
| `func replace_with_backup(previous: Dictionary, initial: Dictionary, progression := false) -> Error` | — |
| `func restore_latest() -> Dictionary` | 恢复最近一次"重置前"的备份。恢复本身也可回退：write() 会先把当前主存档复制成 .bak， 所以"重置 → 恢复 → 又想回到重置后的状态"这条路没有断。 |
| `func latest_reset_backup_info() -> Dictionary` | 返回最近一次重置/导入前备份的元信息（路径与 unix 秒级时间戳），供档案页展示。 |
| `func export_to_file(state: Dictionary, dest_path: String) -> Error` | 导出当前有效存档到指定路径（原子写入，不改动主存档）。 |
| `func import_from_file(src_path: String, current_state: Dictionary) -> Dictionary` | 从外部 JSON 文件导入存档：严格校验并自动迁移旧版本，覆盖前先把当前进度备份为 .before-reset。 |
| `func latest_reset_backup() -> String` | — |
| `func read() -> Dictionary` | — |
| `func write(state: Dictionary) -> Error` | — |
| `func read_runs() -> Array` | A replay cursor is disposable. A mismatched backup or imported save must never pick it up. |
| `func write_runs(state: Dictionary, records: Array) -> Error` | — |
| `static func validate(raw: Variant) -> Dictionary` | — |

### `UpdateChecker` (`scripts/services/update_checker.gd`)

- **基类**: `Node` · **职责**: Non-blocking GitHub release update checker. Queries the static latest.json manifest hosted on GitHub Pages (with fallback to GitHub Releases) and compares semver against application/config/version.
- **信号**: `status_changed(info: Dictionary)`, `update_available(info: Dictionary)`

| 公开方法签名 | 说明 |
| --- | --- |
| `static func current_version() -> String` | — |
| `static func platform_key(os_name: String = "") -> String` | — |
| `static func parse_version(raw: String) -> Dictionary` | — |
| `static func compare_versions(a: String, b: String) -> int` | — |
| `static func is_newer_version(remote: String, local: String) -> bool` | — |
| `static func parse_manifest(body_text: String, local_version: String, os_name: String = "") -> Dictionary` | — |
| `func latest_info() -> Dictionary` | — |
| `func check_for_updates(manual: bool = false) -> void` | — |
| `func open_download_page(url: String = "") -> void` | — |

### `WorkerService` (`scripts/services/worker_service.gd`)

- **基类**: `RefCounted` · **职责**: Managed wrapper over Godot 4's native WorkerThreadPool. Supports priority submission, deferred main-thread result delivery, cancellation, and guaranteed drain on AppServices.dispose() so zero tasks leak at exit.

| 公开方法签名 | 说明 |
| --- | --- |
| `func submit(work: Callable, on_done: Callable = Callable(), description := "", high_priority := false) -> int` | — |
| `func cancel(task_id: int) -> void` | — |
| `func is_running(task_id: int) -> bool` | Completed tasks may already have been collected by stats() or submit(). |
| `func wait(task_id: int) -> Variant` | — |
| `func pending_count() -> int` | — |
| `func stats() -> Dictionary` | — |
| `func dispose() -> void` | — |
<!-- GENERATED:END:api_services -->
