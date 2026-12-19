<!-- doc-meta: kind=reference status=active -->
# 工程目录

[开发文档](README.md) · [场景导航](../../scenes/README.md) · [素材规范](../animation/assets.md)

## 仓库实时规模（自动生成）

<!-- GENERATED:BEGIN:repo_facts -->
> 以下指标由 `python3 tools/sync_docs_generated.py` 直接扫描源码与数据文件生成，严禁手工修改。

| 维度 | 当前实测规模 | 唯一真相源 |
| --- | --- | --- |
| 存档格式版本 | `SaveStore.CURRENT_VERSION` = **v17** | `scripts/services/save_format.gd` |
| 运行时脚本 / 场景 | **445** 份 `.gd` / **31** 份 `.tscn` | `scripts/` · `scenes/` |
| 着色器 / 全局参数 | **46** 份 `.gdshader` / **20** 个 `[shader_globals]` | `assets/` · `project.godot` |
| 角色 / 邻里 / 节庆 | **100** 角色 / **36** 邻里 / **12** 节庆事件 | `data/characters.json` · `camp_npcs.json` · `occasions.json` |
| 远征关卡 / 文案表 | **100** 关 / **48** 份 JSON 文案表 | `data/expedition/stages/` · `data/copy/` |
| 活跃与历史文档 | **33** 份 Markdown 文档 | `docs/` |
<!-- GENERATED:END:repo_facts -->

## 代码

| 路径 | 职责 |
| --- | --- |
| `scripts/main.gd` | 创建模块、连接控制器与界面，作为模块接入入口 |
| `scripts/contracts/` | 统一术语词典、格式与通俗文案（`glossary.gd`、`copy_format.gd`、`copy_catalog.gd`）、页面统一契约（`page_contract.gd`）、玩法、远征、功绩阁（`achievement_contract.gd`）、历书（`almanac_contract.gd`）、图鉴（`codex_contract.gd`）、居所（`residence_contract.gd`）、锻造坊（`forge_contract.gd`）与本阵跨系统中枢（`camp_contract.gd`）契约及战斗地图通路标注校验，未实现的入口默认不可用 |
| `scripts/models/` | 游戏状态、配置、玩法规则、按业务域拆分的动作处理器（`actions/*_actions.gd`）、锻造坊（`forge_workshop.gd`）、行囊与商铺（`bag_shop.gd`）、本阵跨系统中枢（`camp_hub.gd`）、成就判定、确定性营地历法（`camp_calendar_model.gd`）、远征模型、图鉴模型与器物图录（`codex.gd` + `codex_item_catalog.gd`）、营地邻里与信物模型（`camp_npcs.gd` + `camp_npc_roster_ext.gd` + `camp_npc_keepsakes.gd`）与角色正式名表（`character_names.gd`） |
| `scripts/views/camp/` | 本阵、营地条、邻里、历书、天气与离线回执 |
| `scripts/views/expedition/` | 远征地图、双队整备、战斗表现与对战沙盘 |
| `scripts/views/codex/` | 图鉴、怪物浏览与功绩阁 |
| `scripts/views/forge/` | 锻造坊、工位与锻造坊美术 |
| `scripts/views/residence/` | 居所大厅、队员列表与详情 |
| `scripts/views/shop_bag/` | 行囊、商铺与交易工位 |
| `scripts/views/shared/` | 界面组合根、设置、窗口、共享控件、角色素材、主题和音效 |
| `scripts/controllers/` | 操作执行、刷新、保存、退出与模块绑定 |
| `scripts/services/` | 零 Autoload 服务骨架（`AppServices`、`AppEventBus`、`AudioService`、`InputRouter`、`InputActions`、`PageRegistry`、`ActionRegistry`、`NotificationService`、`GameLogger`）、存档（v16）与显示设置读写（详见 [工程性能与统一服务规范](engineering-standards.md)） |
| `scripts/dev/` | 保留的开发调参脚本，当前主场景没有调参服务启动入口 |
| `scripts/battle_core/` | 战斗模拟核心（`point_circle/` v28 及旧 `battle_sim.gd`），调用链见战斗文档 |
| `scripts/battle_art/` | 战斗棋盘美术配置、布局规划、水系、岛体、像素轮廓受击（`impact_silhouette.gd`）、着色与实战预览 |
| `tools/content_editor/` | 本地网页内容维护、差异预览、发布校验、隔离的 Godot 验证与 AI 任务书。启动入口与编辑器放在同一目录。 |
| `tools/battle_lab/`、`tools/pve/` | 独立战斗实验室与旧 PvE 工具，发行预设排除 `tools/*` |
| `scripts/backgrounds/`、`scripts/sprites/` | 背景与角色素材路径及辅助脚本 |
| `addons/trimmed_pose/` | Godot 编辑器导入插件：裁切角色独立帧透明留白并保留原画布信息 |
| `data/` | 术语、文案、角色、邻里、交易、成长、锻造及远征配置。各实体记录提供图鉴资料。正式关卡逐关保存，独立 PvE 测试样本在 `data/pve/levels/`。运行时校验玩法 Schema 和跨表引用 |

### 当前运行链路

1. [主场景](../../scripts/main.gd)装配 `AppServices`、玩法模型、控制器与两队远征 provider。启动时先校验玩法配置，再加载进度和偏好。
2. 玩家管理操作通过 `GameController` 与 `ActionRegistry` 进入业务域。营火产出与远征模拟从各自的运行入口推进。进度由控制器合并保存。
3. `GameSnapshotBuilder` 生成独立快照与分域版本。各页面声明依赖、应用环境并复位自己的会话，`PageRegistry` 统一调度。窗口与跨页导航由 `GameView` 协调。
4. 存储核维护原子读写和备份，`SaveSchema` 组织 [各域校验](../../scripts/services/save_validation/)与[旧档迁移](../../scripts/services/save_migrations/)。

方法与字段见 [接口清单](api/integration.md)。

## 场景

`scenes/main.tscn` 是游戏入口，`scenes/ui/game_view.tscn` 是正式界面的组合根。

- `scenes/camp/`：营地建筑、景物与前景。
- `scenes/ui/windows/`：管理窗口、悬浮窗、确认弹窗。
- `scenes/ui/pages/`：居所大厅（`residence_page.tscn` / `roster_page.tscn`）、锻造坊（`forge_page.tscn`）、行囊（`bag_page.tscn`）、商铺（`shop_page.tscn`）、远征、本阵、对战沙盘、设置与历书（`almanac_page.tscn`）；功绩阁与图鉴由脚本动态挂载。
- `scenes/ui/components/`：名录、角色展示、资料区、上阵栏、远征准备、离线收益等复用组件。
- `scenes/dev/previews/`：角色与背景预览、远征 50 关美术画廊、战斗棋盘参考。
- `scenes/dev/battle/`：正式战斗表现预览。
- `tools/battle_lab/legacy/` 与 `tools/pve/scenes/`：旧战斗实验室、PvE 编辑器与测试器。

发行包启用 `export/convert_text_resources_to_binary=true`（见 `project.godot`），由发布冒烟与导出预算门禁共同验证打包完整性。

固定节点主要保存在 `.tscn`；数据卡片、整备页的信息栏重排、属性分组和部分装饰由表现脚本在运行时创建。编辑时同时参考 [场景编辑](../UI/scene-editing.md)。

## 素材、文档与本地产物

| 路径 | 内容 |
| --- | --- |
| `assets/characters/` | 正式像素角色 PNG（`Humans/`、`Monsters/`） |
| `assets/characters/` | 角色 SpriteFrames、场景、图录与清单 |
| `assets/camp/` | 营地室内、光照、牌匾与前景装饰动画包 |
| `assets/expedition/map/`、`assets/battle/map_themes/` | 远征与战斗地图的图片和元数据 |
| `assets/battle/shaders/` | 战斗地面、水系、岛体、氛围、植被与角色 Shader |
| `assets/ui/materials/` | 共享纸面、卡片、肖像与交互材质。页面专用 Shader 跟随页面素材目录 |
| `assets/icons/` | 按用途和 ID 组织图标、悬停图集与程序绘图入口，详见[图标指南](../../assets/icons/README.md) |
| `assets/ui/`、`assets/fonts/` | 主题、无描边样式、室内像素图集（`samurai/{camp,residence,textures}/`）与双轨混排字体（`numerals/` Crimson Pro & IBM Plex Sans + `mincho/` 方正筑紫明朝 + `wenkai/` 霞鹜文楷 + `plaque/` 匡山楷书）；细分规则见素材规范 |
| `tools/` | 启动、安装与检查；制作工具按用途放入子目录 |
| `tests/` | 测试入口与界面、战斗核心、战斗美术、角色、背景专项检查 |
| `docs/` | 当前维护指南、设计资料和历史记录 |
| `archive/` | 历史素材、停用灵宠与参考工程，不参与当前游戏运行 |
| `.local/artifacts/` | 本地截图、日志、数值工作簿和验证输出 |
| `.local/build/` | 应用导出结果 |
| `.local/archive/` | 本地旧安装包与检查记录 |

`.godot/`、`.tools/`、`.local/` 是本地产物，不提交。图片、Godot 动画和制作记录的完整规则见 [素材整理规范](../animation/assets.md)。

## 目录组织规范（防拥挤红线）

1. **单目录源码上限**：`scripts/` 下单个目录最多存放 **24 份** 逻辑 `.gd` 文件（推荐舒适区 `≤ 15` 份，不含配对 `.gd.uid`）；由 `tools/check_engineering_standards.py` 红线 #18 与 `code_dir_max_files` 棘轮自动守卫。
2. **目录深度与反碎片化**：`scripts/` 最多 **4 层**深度（`scripts/<layer>/<domain>/<subfeature>/<file>.gd`）；禁止建立 1–2 个文件的空壳子目录（新建子目录至少承载 3 份以上高内聚文件）。
3. **按功能切片分组，禁建垃圾桶目录**：优先按业务子域分组（如 `views/camp/almanac/`、`views/shared/audio/`、`models/neighbors/`），域主入口保留在顶层；严禁在 `scripts/` 下建 `utils/`、`helpers/`、`misc/`、`common/`。
4. **原子迁移流程**：重排目录或移动脚本统一走 `python3 tools/move_gdscript.py`（自动 `git mv` 同移 `.gd` + `.gd.uid` 并重写全仓静态引用），严禁丢弃 `.uid`。
5. **同构批量目录豁免**：`data/expedition/stages/`、`data/copy/**`、`tests/fixtures/**`、`assets/**`、`archive/**` 不适用 24 文件上限。

## 服务层与契约层目录（自动生成）

<!-- GENERATED:BEGIN:service_catalog -->
> 以下目录由 `python3 tools/sync_docs_generated.py` 直接读取各脚本顶部 `##` 文档注释生成。

| 分层 | 脚本路径 | 职责摘要（来自顶部 `##` 注释） |
| --- | --- | --- |
| 服务层 | `scripts/services/action_registry.gd` | Domain-segmented gameplay action command dispatcher. |
| 服务层 | `scripts/services/app_event_bus.gd` | Typed cross-system event bus for decoupled UI, audio, environment, and domain notifications. |
| 服务层 | `scripts/services/app_services.gd` | Explicit, non-Autoload service container assembled at the composition root (main.gd). |
| 服务层 | `scripts/services/audio_service.gd` | Unified audio bus controller & domain sound router. |
| 服务层 | `scripts/services/cache_registry.gd` | Tracks loaded cache owners without extending their script lifetime. |
| 服务层 | `scripts/services/engine_logger_bridge.gd` | Bridges Godot 4.7 native C++ / GDScript / Shader errors & warnings into GameLogger |
| 服务层 | `scripts/services/game_logger.gd` | Structured leveled diagnostic logger (Logging 2.0): |
| 服务层 | `scripts/services/input_actions.gd` | Canonical semantic input action table and rebinding API backed by Godot's InputMap. |
| 服务层 | `scripts/services/input_router.gd` | Priority-ordered back/escape dispatch stack & text-input-safe semantic action matcher. |
| 服务层 | `scripts/services/login_store.gd` | Stores an opaque session separately from game saves. Only the OS user can unlock it. |
| 服务层 | `scripts/services/notification_service.gd` | Unified notification dispatcher with deduplication cooldown, priority tagging, |
| 服务层 | `scripts/services/page_registry.gd` | Centralized registry for pages and persistent HUD/overlay components. |
| 服务层 | `scripts/services/preferences_store.gd` | Display, audio, and camp environment preferences persisted separately from game progression. |
| 服务层 | `scripts/services/save_format.gd` | Current save version and numeric shape checks for decoded JSON. |
| 服务层 | `scripts/services/save_schema.gd` | Validates the whole save through the ordered domain slices. Only a complete result is published. |
| 服务层 | `scripts/services/save_store.gd` | Versioned JSON saves. A validated prior save is kept as a recovery copy. |
| 服务层 | `scripts/services/update_checker.gd` | Non-blocking GitHub release update checker. |
| 服务层 | `scripts/services/worker_service.gd` | Managed wrapper over Godot 4's native WorkerThreadPool. |
| 契约层 | `scripts/contracts/achievement_contract.gd` | Canonical contract for the Achievement Hall (功绩阁): |
| 契约层 | `scripts/contracts/almanac_contract.gd` | Canonical contract for the Camp Calendar & Almanac (历书): |
| 契约层 | `scripts/contracts/camp_contract.gd` | Canonical contract for Camp Headquarters & Cross-System Camp Hub (本阵): |
| 契约层 | `scripts/contracts/camp_forage_contract.gd` | Read-only view contract for CampForage catalog data (keeps scripts/views/ decoupled from scripts/models/). |
| 契约层 | `scripts/contracts/camp_npc_catalog_view.gd` | Read-only contract facade for view scripts needing neighbor/NPC catalog metadata, |
| 契约层 | `scripts/contracts/camp_npc_contract.gd` | Canonical contract for Camp Neighbors & Keepsakes (营地邻里与挚友信物): |
| 契约层 | `scripts/contracts/catalog_schema.gd` | Lightweight runtime JSON schema validator shared by gameplay catalogs and content editor checks. |
| 契约层 | `scripts/contracts/character_motion_contract.gd` | Unified character motion & presentation contract (single source of truth for all 100 active roles). |
| 契约层 | `scripts/contracts/codex_contract.gd` | Canonical contract for the Monster & Folklore Codex (图鉴六卷): |
| 契约层 | `scripts/contracts/copy_catalog.gd` | 从 data/copy/ 分用途读取共用说明、操作反馈和物品描述。 |
| 契约层 | `scripts/contracts/copy_format.gd` | 全游戏统一文案格式化契约（纯静态函数，零视图依赖、零磁盘 I/O）。 |
| 契约层 | `scripts/contracts/copy_spacing.gd` | Typography shared by Glossary and CopyFormat without a circular dependency. |
| 契约层 | `scripts/contracts/expedition_module.gd` | PvE owner supplies selections, validation and combat. Defaults stay unavailable. |
| 契约层 | `scripts/contracts/expedition_team_status.gd` | Shared display state for a team's battle snapshot. |
| 契约层 | `scripts/contracts/floating_reminders.gd` | Collects the active reminders in display priority order, keyed by stable ID. |
| 契约层 | `scripts/contracts/forge_contract.gd` | Canonical contract for the Forge Workshop (锻造坊): |
| 契约层 | `scripts/contracts/game_catalog_view.gd` | Read-only contract facade for view scripts that need static catalog metadata |
| 契约层 | `scripts/contracts/game_text.gd` | JSON templates are loaded once as Godot resources. Callers supply runtime arguments. |
| 契约层 | `scripts/contracts/gameplay_module.gd` | Implement this port to replace the prototype without changing the UI. |
| 契约层 | `scripts/contracts/glossary.gd` | 全游戏统一术语读取契约。公共配置与业务记录各维护一次正式名。 |
| 契约层 | `scripts/contracts/item_effects.gd` | Read-only contract exposing declarative item effect specs from data/item_effects.json. |
| 契约层 | `scripts/contracts/map_crossings.gd` | Optional map crossing contract shared by core navigation and presentation. |
| 契约层 | `scripts/contracts/page_contract.gd` | Standard cross-page environment value object and optional lifecycle adapter contract. |
| 契约层 | `scripts/contracts/residence_contract.gd` | Single source of truth for Residence ("居所") layout constants, audio cue IDs, |
<!-- GENERATED:END:service_catalog -->
