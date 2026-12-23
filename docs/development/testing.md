<!-- doc-meta: kind=runbook status=active -->
# 检查与验收

[开发文档](README.md) · [测试覆盖矩阵与编写规范](#测试覆盖矩阵) · [素材整理规范](../animation/assets.md) · [统一术语词典与文案规范](glossary.md)

从仓库根目录执行命令。以下 `Godot` 表示本机 Godot 4.7.2 可执行文件；macOS 通常为 `/Applications/Godot.app/Contents/MacOS/Godot`。

## 按改动选择检查

| 改动 | 检查 |
| --- | --- |
| 只改 Markdown 与文档目录 | 运行 `python3 tools/check_docs_health.py --check-generated`、`python3 tools/check_glossary.py --docs` 和 `git diff --check` |
| 内容注册、编辑器保存或 AI 交付 | 跑编辑器回归，核对预览差异、提交后重载、Godot 实读和共享依赖冲突。待补草稿应继续保留。 |
| 术语、文案、模型、界面 | `python3 tools/check_glossary.py --docs`、角色名表检查、自动测试；涉及界面时增加真实窗口检查 |
| 运行图片、动画、资源路径 | 素材目录检查、Godot 导入、相关自动测试与回归 |
| 营地或界面布局、拖放与窗口 | 原生窗口验证命中、滚动、缩放和鼠标操作；截图检查排版 |
| 战斗、地图或核心接入 | 统一战斗检查与相关夹具；入口见战斗文档 |

## 一键 QA 与基础命令

本地和 GitHub Actions 使用同一套 `tools/run_qa.py` 检查定义。日常开发使用已有缓存的临时副本。全量和 CI 从空导入缓存开始，运行目录和 `user://` 均与玩家存档隔离。静态检查在工作区执行，运行时和编辑器测试在临时项目执行。可通过 `GODOT_BIN` 指定 Godot 4.7.2 stable。

首次克隆或多人/多 Agent 协作开发前，运行一次本地钩子安装命令，即可通过共享的 `core.hooksPath=.githooks` 对主仓库与所有 `git worktree` 同时启用 `pre-commit`（<3 秒纯静态、`.gd.uid` 配对与防棘轮倒退检查）与 `pre-push`（静态全量 + 核心引擎冒烟）：

```sh
python3 tools/install_hooks.py
```

| 阶段 | 命令或 GitHub 检查 | 覆盖范围 |
| --- | --- | --- |
| 日常开发 | `python3 tools/run_qa.py` | 静态规则（含防棘轮倒退、导出包体预算、内容管线含采集/掉落跨表校验）和核心运行回归（含数据表与视图脚本字库字形覆盖、无头性能基准门禁），自动生成绑定当前 `HEAD` 的 `receipt.md` 验收回执 |
| 静态门禁 | `python3 tools/run_qa.py --static`，**QA / Static** | 素材、术语、角色、19 条工程硬红线（含 6 层 DAG、零孤儿测试、命名卫生、图标/字体直载禁令、静态 `res://` 与 `.uid` 完整性、运行时禁裸 `print()`）、棘轮单调性（含 `views_hardcoded_cjk_max`）、导出包体预算、内容管线跨表引用、悬停规则、归档哈希及误提交产物；PR 阶段同时核对新增视图脚本零债务与零硬编码中文 |
| 合并前 | `python3 tools/run_qa.py --full`，**QA / Headless** | 冷导入、核心与综合回归、编辑器、棋盘、角色图录、背景和战斗专项。CI 已独立执行静态作业，因此运行时作业使用 `--full --runtime-only` |
| Windows 源码启动 | **QA / Windows launcher** | Windows 本机启动、首次导入、复用与修复缓存 |
| 原生桌面 | `python3 tools/run_qa.py --full --native` | 原生窗口鼠标和键盘、窗口切换、启动与首次打开计时 |
| 发布前 | **Verify release packages** | Windows 和 macOS 使用正式预设导出并运行成品，在隔离目录验证进入营地、加载图标、写入及重读存档、正常退出 |

Godot 门禁要求退出码为 0、输出该用例的成功完成标记，并且日志无运行错误、导入错误或退出泄漏。失败用例在自己的测试进程中检查预期错误。默认单项限时 180 秒，冷导入限时 300 秒，综合回归和战斗集成各限时 600 秒。冷导入失败时，依赖导入的测试停止运行。

每次执行保存原始日志和 `summary.json`，原生运行还保留截图。默认位置为 `.local/artifacts/qa/run-*/`，CI 每项上传自己的验收文件。用 `--output-dir` 指定结果位置，或用 `--gate` 复验单项。例如：

```sh
python3 tools/run_qa.py --gate godot_import_uid
python3 tools/run_qa.py --gate native_mouse
python3 tools/run_qa.py --full --native
```

手工单跑下文的 Godot 命令、预览或截图时，使用专用测试副本，并在副本的 `override.cfg` 设置 `application/config/use_custom_user_dir=true` 和独立的 `application/config/custom_user_dir_name`。

先在 `data/terms.json` 或实体所属记录修改术语，再运行 `python3 tools/check_glossary.py --write-docs` 生成词典表。CI 会在推送和拉取请求时检查生成区域及活跃文档。旧称或术语标记不一致时，按文件和行号修正文案，历史例外按术语规范处理。

[验证工作流](../../.github/workflows/validate.yml)在拉取请求和 `main` 提交后运行。仓库管理员在三项固定名称的检查跑通后，使用 [main 规则集定义](../../.github/main-ruleset.json)启用拉取请求与必过检查。若仓库已有同名规则，更新已有规则。启用后核对 `main` 的适用规则和下一条拉取请求的必过项。

[发布包工作流](../../.github/workflows/release-smoke.yml)随版本标签运行，也可手动执行。结果以发布候选提交为准。测试导出使用正式预设并写入独立的测试专用存档目录。验收作业上传日志及结论。

完整桌面验收可在同一入口加 `--native`。它在隔离项目中依次运行原生鼠标、键盘冒烟，并对营地首帧和各个按需挂载的页面首次打开记录三次独立启动的中位数。运行时保持桌面解锁、游戏窗口无遮挡。

原生键盘冒烟使用隔离存档，从功绩绘马、居所楼层、本阵主殿和远征双队编成等实际入口检查操作。默认的 `Godot --path . -- --smoke-test` 使用原生窗口鼠标输入，加 `--keyboard-smoke` 可复测键盘路径。两种完整运行都应输出 `UI_SMOKE_COMPLETE`、`failures=0` 并以 0 退出。可加 `--expedition-only` 单测正式远征地图的选关和出发按钮，测试会接收出发信号以免进入战斗；`--layout-only --interact` 在模拟屏幕尺寸下验证视口交互。

界面冒烟按进程在 `user://ui-smoke/` 下分目录保存 PNG。日志的 `UI_SMOKE_CAPTURE_DIR` 给出实际目录，QA 结束时复制到本轮输出目录的 `desktop/ui-smoke/`。截图保存失败仍计入失败。鼠标命中失败时请检查 `UI_MOUSE_DIAG` 的控件矩形、视口及屏幕坐标，复测时避免移动鼠标。

Windows 上若 Godot 在隔离项目中无法读取根证书库，可以只在运行 QA 的进程内设置 `DUELIST_QA_WINDOWS_ROOTS=1`。此时 `tools/run_qa.py` 将 Windows ROOT 库中适用 TLS 服务器认证的公开证书写入本次临时用户目录，供该隔离项目加载。该选项不更改系统证书、游戏配置或 QA 错误判定。执行进程还需能在其临时目录和应用数据目录读写文件。

## 自动生成的门禁清单

<!-- GENERATED:BEGIN:qa_gates -->
> 以下清单由 `python3 tools/sync_docs_generated.py` 直接读取 `tools/run_qa.py` 生成（当前共 **22** 项静态门禁、**44** 项默认运行时门禁、**24** 项 `--full` 扩展运行时门禁）。

| 门禁 ID | 执行阶段 | 超时上限 |
| --- | --- | --- |
| `qa_contract_tests` | 静态（`--static` / 默认） | `180s` |
| `release_manifest_tests` | 静态（`--static` / 默认） | `180s` |
| `move_gdscript_tests` | 静态（`--static` / 默认） | `180s` |
| `asset_layout` | 静态（`--static` / 默认） | `180s` |
| `character_names` | 静态（`--static` / 默认） | `180s` |
| `glossary` | 静态（`--static` / 默认） | `180s` |
| `docs_health` | 静态（`--static` / 默认） | `180s` |
| `docs_health_tests` | 静态（`--static` / 默认） | `180s` |
| `engineering_standards` | 静态（`--static` / 默认） | `180s` |
| `ratchet_monotonic` | 静态（`--static` / 默认） | `180s` |
| `data_json_format` | 静态（`--static` / 默认） | `180s` |
| `test_wiring` | 静态（`--static` / 默认） | `180s` |
| `export_budget` | 静态（`--static` / 默认） | `180s` |
| `content_pipeline` | 静态（`--static` / 默认） | `180s` |
| `p2_gate_tests` | 静态（`--static` / 默认） | `180s` |
| `content_editor_tests` | 静态（`--static` / 默认） | `180s` |
| `tooltip_policy` | 静态（`--static` / 默认） | `180s` |
| `icon_registration_tests` | 静态（`--static` / 默认） | `180s` |
| `glossary_tests` | 静态（`--static` / 默认） | `180s` |
| `sprite_cleanup_tests` | 静态（`--static` / 默认） | `180s` |
| `sprite_forge_tests` | 静态（`--static` / 默认） | `180s` |
| `sprite_archive` | 静态（`--static` / 默认） | `180s` |
| `test_compile_all` | 核心运行（默认） | `180s` |
| `mixed_copy_layout` | 核心运行（默认） | `180s` |
| `test_font_coverage` | 核心运行（默认） | `180s` |
| `test_core_services` | 核心运行（默认） | `180s` |
| `test_update_checker` | 核心运行（默认） | `180s` |
| `test_account_switch` | 核心运行（默认） | `180s` |
| `test_beginner_guide` | 核心运行（默认） | `180s` |
| `test_perf_budget` | 核心运行（默认） | `180s` |
| `wave_report` | 核心运行（默认） | `180s` |
| `test_squad_study` | 核心运行（默认） | `180s` |
| `team_gear` | 核心运行（默认） | `180s` |
| `next_stage` | 核心运行（默认） | `180s` |
| `idle_playback` | 核心运行（默认） | `180s` |
| `campaign_range` | 核心运行（默认） | `180s` |
| `six_battle` | 核心运行（默认） | `180s` |
| `squad_presets` | 核心运行（默认） | `180s` |
| `single_expedition` | 核心运行（默认） | `180s` |
| `test_expedition_dual_roster` | 核心运行（默认） | `180s` |
| `member_identity` | 核心运行（默认） | `180s` |
| `gear_effects` | 核心运行（默认） | `180s` |
| `gear_recipes` | 核心运行（默认） | `180s` |
| `career_rules` | 核心运行（默认） | `180s` |
| `progression_transactions` | 核心运行（默认） | `180s` |
| `warehouse` | 核心运行（默认） | `180s` |
| `talents` | 核心运行（默认） | `180s` |
| `progression_combat` | 核心运行（默认） | `180s` |
| `progression_round2` | 核心运行（默认） | `180s` |
| `certificate_display` | 核心运行（默认） | `180s` |
| `certificates` | 核心运行（默认） | `180s` |
| `certificate_income` | 核心运行（默认） | `180s` |
| `progression_journey` | 核心运行（默认） | `180s` |
| `progression_copy` | 核心运行（默认） | `180s` |
| `tavern` | 核心运行（默认） | `180s` |
| `stage_drops` | 核心运行（默认） | `180s` |
| `gear_workshop_ui` | 核心运行（默认） | `180s` |
| `career_tree_ui` | 核心运行（默认） | `180s` |
| `progression_battle` | 核心运行（默认） | `180s` |
| `expedition_cleanup` | 核心运行（默认） | `180s` |
| `camp_cleanup` | 核心运行（默认） | `180s` |
| `retired_mechanics` | 核心运行（默认） | `180s` |
| `test_v2_campaign` | 核心运行（默认） | `180s` |
| `test_settings_redesign` | 核心运行（默认） | `180s` |
| `test_offline_receipt` | 核心运行（默认） | `180s` |
| `test_camp_management_ui` | 核心运行（默认） | `180s` |
| `test_combat_camera_tracking` | 全量运行（`--full`） | `180s` |
| `test_battle_effects` | 全量运行（`--full`） | `180s` |
| `test_actor_animation_v2` | 全量运行（`--full`） | `180s` |
| `test_impact_vfx_polish` | 全量运行（`--full`） | `180s` |
| `test_combat_vfx_3_0` | 全量运行（`--full`） | `180s` |
| `test_projectile_art` | 全量运行（`--full`） | `180s` |
| `test_battle_locomotion` | 全量运行（`--full`） | `180s` |
| `test_board_island` | 全量运行（`--full`） | `180s` |
| `test_arena_drag` | 全量运行（`--full`） | `180s` |
| `test_battle_camera` | 全量运行（`--full`） | `180s` |
| `test_board_art` | 全量运行（`--full`） | `180s` |
| `test_board_effects` | 全量运行（`--full`） | `180s` |
| `test_bridge_footing` | 全量运行（`--full`） | `180s` |
| `test_combat_cohesion` | 全量运行（`--full`） | `180s` |
| `test_hover_movement_path` | 全量运行（`--full`） | `180s` |
| `test_map_themes` | 全量运行（`--full`） | `180s` |
| `camp_roof_masks` | 全量运行（`--full`） | `180s` |
| `test_background_assets` | 全量运行（`--full`） | `180s` |
| `test_background_animations` | 全量运行（`--full`） | `180s` |
| `character_gallery` | 全量运行（`--full`） | `180s` |
| `test_human_movement` | 全量运行（`--full`） | `180s` |
| `test_sprite_animations` | 全量运行（`--full`） | `180s` |
| `test_runner` | 全量运行（`--full`） | `600s` |
| `battle_integration` | 全量运行（`--full`） | `600s` |
<!-- GENERATED:END:qa_gates -->

## Windows 入口

```powershell
.\tools\Start-Game.ps1 -Test
.\tools\Start-Game.ps1 -SmokeTest
```

先按上面的步骤设置独立存档路径，再运行上述入口。截图输出到 `.local/artifacts/`。鼠标检查要求桌面解锁且游戏窗口无遮挡。`godot --path . -- --smoke-test --keyboard-smoke` 可检查键盘流程和渲染，不替代鼠标验收。

界面冒烟测试会开**真实窗口**逐个点按钮，因此带 300 秒看门狗：超时无条件退出，跑完自动清掉本次的临时存档，不会留下点了没反应的窗口。测试用例中途抛错时协程不会走到 `quit()`，这是看门狗存在的唯一理由。

## 专项入口

| 范围 | 命令或说明 |
| --- | --- |
| 旅团布局与真实拖放 | `Godot --path . --script tools/ui/previews/preview_roster_redesign.gd -- --smoke-test --drag-smoke` |
| Tooltip 白名单与实机悬停 | `python3 tools/check_tooltip_policy.py`，再用 `Godot --path . --script tests/ui/shared/test_label_tooltips.gd` 验证资材缺口和普通控件。 |
| 卡片悬浮与材质 | `Godot --path . --script tools/ui/previews/preview_floating_cards.gd -- --smoke-test` |
| 居所页签、固定操作区与键盘培养 | `Godot --path . --script tests/ui/shared/test_ui_polish.gd`（隔离模型；鼠标页签 + 键盘培养，可另加 `--headless`） |
| 界面可达性、资源缺口与建筑同步 | `Godot --path . --script tests/ui/shared/test_ui_refinement.gd`（隔离模型；可加 `--headless`，覆盖扩建、缺口、单次命令、跨页建筑一致与功绩栏） |
| 设置导航、偏好与存档导入导出 | `Godot --path . --script tests/ui/shared/test_settings_redesign.gd`（隔离模型；可加 `--headless`） |
| 本阵庭院、五厅室内与来访者 | `Godot --path . --script tests/ui/camp/test_camp_management_ui.gd`（隔离模型；原生鼠标扩建/档案、键盘刷新/远征；可加 `--headless`） |
| 锻造坊契约、工位折帖、音效与联动 | 随 `tests/test_runner.gd` 运行 `tests/gameplay/test_forge_workshop.gd` 与 `tests/ui/shop_codex/test_forge_workshop_ui.gd`；实机截图预览 `Godot --path . --script tools/ui/previews/preview_forge_workshop.gd -- --smoke-test` |
| 行囊、商铺与零套利交易 | 随 `tests/test_runner.gd` 运行 `tests/gameplay/test_bag_shop.gd` 与 `tests/ui/shop_codex/test_bag_shop_ui.gd`；实机截图预览 `Godot --path . --script tools/ui/previews/preview_bag_shop.gd -- --smoke-test` |
| 远征战利品与胜利结算 | 随 `tests/test_runner.gd` 运行 `tests/gameplay/test_expedition_drops.gd`，覆盖 40 种普通魔物／10 种首领／20 区共享拾遗／180 件物品、逐击杀三层独立多掉、普通遗留 10–20 个、秘藏 1%、区域三档有效概率与单件上限、确定性、首通、实际入账、堆叠上限、寄售与物品卷；表和接口见[掉落专题](../gameplay/EXPEDITION_DROPS.md) |
| 四种远征功能物品 | 随 `tests/test_runner.gd` 运行 `tests/gameplay/test_expedition_supplies.gd`，覆盖预备／取消／切关、成功开战、30% 救援与跨波一次、寄售预留、货签真实生成、节庆胜败边界、每日共宴与存档拒脏；另用隔离存档复核行装菜单、货签菜单和庭院共宴 |
| 离线收益开场、全资源与减少动态 | `Godot --path . --script tests/ui/camp/test_offline_receipt.gd`（隔离模型；金额动画、重开、八资源、动画中继续与减少动态；可加 `--headless`） |
| 场景配乐、角色招式与分轨静音 | [音频验收路线](audio.md#验收)覆盖同职业辨声、图鉴与实战开关、跨窗口续播与混战优先级 |
| 图鉴契约、微物理音效与跨页联动 | 随 `tests/test_runner.gd` 运行 `tests/ui/shop_codex/test_codex.gd`（`RefCounted` 模块）、`Godot --headless --path . --script tests/ui/shared/test_ui_refinement.gd`、`Godot --path . --script tools/ui/previews/preview_codex.gd` |
| 功绩阁绘马架、五态交互与 62 徽章 | `tools/ui/previews/preview_achievement_page.gd -- --smoke-test`、`tests/ui/shop_codex/test_achievement_art.gd`、`tests/ui/shop_codex/test_achievement_layout.gd`、`Godot --path . -- --smoke-test --keyboard-smoke --achievements-only` |
| 全局主题、字体与滚动条 | `tools/ui/previews/preview_samurai_theme.gd -- --smoke-test`、`tests/ui/shared/test_typography.gd`、`tests/ui/shared/test_overlay_scroll.gd` |
| 营地天气、日历与牌匾状态 | `Godot --headless --path . --script tests/ui/camp/test_camp_dock.gd` |
| 战斗美术主题、镜头与表现 | `tests/battle_art/test_map_themes.gd`、`test_combat_presentation.gd`、`test_battle_camera.gd`、`test_actor_animation_v2.gd`、`test_impact_vfx_polish.gd`、`test_combat_vfx_3_0.gd` |
| 角色图录与归档校验 | `Godot --headless --path . --script tests/sprites/test_gallery.gd`、`python3 tools/sprite_cleanup/verify_current.py --archive` |
| 背景资源 | [背景制作与验证](../animation/README.md#背景预览与验证)，覆盖营地程序化装饰的帧、天气材质、播放控制与石井屋面几何 |
| 战斗与开发工具 | `python3 tools/check_battle_integration.py --godot <Godot可执行文件路径>` |

卡片预览截图写入 `.local/artifacts/roster-redesign/` 与 `.local/artifacts/floating-cards/`。部分主题工具会更新 `docs/UI/` 中已跟踪的预览图，运行后检查 diff 再决定是否保留。

单独运行的界面检查要列出执行环境、命令和结果。

全量 QA 同时运行图标登记与内容编辑器回归，覆盖跨来源重名、生成中断回滚、页面直引图片、独立物品图标预览目录与正式 ID 写入。

完整 QA 会检查编辑器恢复场景时的重复弹窗报错，以及主回归退出时 Godot 报出的对象、资源与 RID 泄漏。

## 测试覆盖矩阵

本页与 [检查与验收](testing.md) 配套：前者说明怎么跑 QA 命令与 CI 流水线，本页维护**实时测试资产覆盖矩阵（自动生成）**、**新测试编写与接入规范**以及**发版前手工探索性验收 Checklist**。

---

## 一、功能域 ↔ 自动化测试覆盖矩阵

<!-- GENERATED:BEGIN:test_coverage_matrix -->
> 以下实时覆盖矩阵由 `python3 tools/sync_docs_generated.py` 直接扫描 `tests/`、`tools/`、`tools/run_qa.py` 与 `tests/test_registry.json` 生成（共 **122** 份 GDScript 测试、**23** 份 Python 测试，其中 **13** 份原生桌面测试、**4** 份手工基准，`check_test_wiring.py` 强制 0 孤儿）；严禁手工修改生成区。

| 功能域 | 测试路径 | 文件数 | 自动执行通道 | 核心验证范围 |
| --- | --- | --- | --- | --- |
| 核心服务、编译与性能 | `tests/architecture/` | 6 | 默认回归（`run_qa`） | 全脚本静态编译、AppServices/SaveStore v5–v16 迁移与损坏档、性能预算 |
| 玩法模型与成长经济 | `tests/gameplay/` · `tests/models/` | 34 | `test_runner`（`--full`） / 默认回归（`run_qa`） | 本阵、招贤、锻造坊、行囊/商铺、采集、战利品掉落与功能补给 |
| 综合回归主控与基建（5,404+ 断言） | `tests/test_runner.gd` · `tests/test_framework.gd` | 2 | `test_runner`（`--full`） / 全量运行（`--full`） | 断言基建与经济、养成、编队、图鉴、功绩阁、邻里、排版与布局端到端串联回归 |
| 营地与邻里界面 | `tests/ui/camp/` | 6 | `test_runner`（`--full`） / 原生桌面（`--native`） / 默认回归（`run_qa`） | 本阵大厅、桌面营地条、36 邻里互动、历书与天气表现 |
| 远征与编队界面 | `tests/ui/expedition/` | 8 | `test_runner`（`--full`） / 原生桌面（`--native`） / 默认回归（`run_qa`） | 双队远征、编队拖放、备战成长面板、角色预览与地标 |
| 商铺、行囊、锻造与图鉴界面 | `tests/ui/shop_codex/` | 5 | `test_runner`（`--full`） | 行囊、商铺、锻造坊、图鉴分卷、功绩阁排版与徽章像素验收 |
| 共享 UI 架构、排版、图标与设置 | `tests/ui/shared/` | 16 | `test_runner`（`--full`） / 原生桌面（`--native`） / 默认回归（`run_qa`） | 1120 × 700 几何不变量、字库覆盖、混排、图标动效、设置页与主题 |
| 战斗核心与 PVE 关卡 | `tests/battle_core/` · `tests/pve/` | 15 | `battle_integration`（`--full`） | 点圆碰撞、地形导航、预计算缓冲、技能数值与关卡集成 |
| 战斗表现与地图主题 | `tests/battle_art/` | 19 | 全量运行（`--full`） / 原生桌面（`--native`） / 默认回归（`run_qa`） | 镜头追踪、受击特效、抛射物、地图岛屿、桥梁落脚与 30 套主题 |
| 角色精灵与背景资产 | `tests/sprites/` · `tests/backgrounds/` | 8 | `test_runner`（`--full`） / 全量运行（`--full`） | 高清角色帧、动作样式、行走周期、背景图层与动态动画 |
| 静态门禁、文档与内容编辑器（Python） | `tools/**/test_*.py` | 23 | 静态门禁（`--static` / CI） | QA 契约、工程红线、棘轮单调性、文档健康、术语、图标、精灵与编辑器 |

### 非无头原生与基准测试登记表（`tests/test_registry.json`）

| 类别 | 测试脚本 | 运行条件 |
| --- | --- | --- |
| 原生桌面（`native`） | `tests/battle_art/test_battle_ui_interactions.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/battle_art/test_combat_presentation.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/camp/test_headquarters_colors.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/camp/test_headquarters_layout.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/expedition/test_expedition_landmarks.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/expedition/test_expedition_redesign.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/expedition/test_expedition_scroll.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_bgm_transitions.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_label_tooltips.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_macos_desktop.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_resource_hover.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_ui_polish.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 原生桌面（`native`） | `tests/ui/shared/test_ui_refinement.gd` | 需真实窗口 / 音频上下文，由 `run_qa.py --full --native` 或本机桌面运行 |
| 手工基准（`manual_bench`） | `tests/battle_core/bench_buffered_core.gd` | 性能基准或桌面冒烟入口，按需手工执行 |
| 手工基准（`manual_bench`） | `tests/ui/shared/benchmark_startup.gd` | 性能基准或桌面冒烟入口，按需手工执行 |
| 手工基准（`manual_bench`） | `tests/ui/shared/ui_smoke.gd` | 性能基准或桌面冒烟入口，按需手工执行 |
| 手工基准（`manual_bench`） | `tools/online/verify_service.py` | 性能基准或桌面冒烟入口，按需手工执行 |
<!-- GENERATED:END:test_coverage_matrix -->

---

## 二、新增测试编写与接入规范

### 1. 隔离与卫生铁律
- **严禁触碰玩家真实存档**：所有 Godot 测试必须在 `run_qa.py` 临时项目目录或隔离 `user://` 下运行；跨系统服务测试统一用 `AppServices.push_test_scope(svc)` / `pop_test_scope()` 隔离，结束时释放节点并清理静态缓存，确保退出无 `ObjectDB / RID` 泄漏。
- **零孤儿测试门禁（`check_test_wiring.py`）**：新建任何 `tests/**/test_*.gd` 或 `tools/**/test_*.py` 后，**必须**接入以下通道之一，否则门禁直接拦截：
  1. **日常高频/核心回归**：注册进 `tools/run_qa.py` 默认门禁列表或 `tests/test_runner.gd`；
  2. **耗时/专项无头回归**：注册进 `tools/run_qa.py` 的 `if full:` 区块或 `tools/check_battle_integration.py`；
  3. **纯静态/工具单测**：在 `tools/run_qa.py` `_static_gates()` 注册 `unittest` 门禁；
  4. **依赖真实窗口或音频上下文的测试**：在 [test_registry.json](../../tests/test_registry.json) 的 `native` 或 `manual_bench` 中显式登记。
- **配对 `.gd.uid`**：新建 `tests/**/*.gd` 后运行 `Godot --headless --path . --import` 生成并提交 `.gd.uid`。

### 2. 无头 GDScript 测试最小模板

```gdscript
## <一句话说明本测试覆盖的模块与边界>
extends SceneTree

const AppServicesScript := preload("res://scripts/services/app_services.gd")
var _failures := 0
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, desc: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("FAIL: " + desc)

func _run() -> void:
	var svc := AppServicesScript.new()
	AppServicesScript.push_test_scope(svc)
	# ... 构造纯模型 / 契约 / 视图断言 ...
	_check(true, "example invariant holds")
	AppServicesScript.pop_test_scope()
	svc.dispose()
	print("EXAMPLE_TEST_OK checks=%d failures=%d" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
```

### 3. Python 工具单测模板
- 放置于 `tools/test_<topic>.py`，继承 `unittest.TestCase`，使用 `tempfile.TemporaryDirectory()` 隔离临时文件，不依赖外部网络或本机绝对路径，并在 `tools/run_qa.py` `_static_gates()` 登记执行。

---

## 三、发版前手工探索性验收 Checklist

以下体验维度无法由 Linux 无头 CI 完全替代，每次正式发版或大改动合入前须在目标桌面（macOS / Windows）逐项核对：

- [ ] **桌宠窗口与鼠标穿透**：底部桌面营地条置顶/透明无黑边、空白区域正确穿透到下层应用、点击建筑与邻里热区响应准确；切小悬浮窗与收折/展开无闪烁。
- [ ] **1120 × 700 固定画布与多屏缩放**：在 1080p / 2K / Retina（HiDPI）屏幕下等比缩放清晰，像素精灵严格近邻采样无发糊，切页、弹窗与滚动条无裁切。
- [ ] **快捷键与 `Esc` 逐层返回**：管理页快捷键、`Tab` 切页、模态确认弹窗、`Esc` 逐层退出与桌面营地条联动正常，无焦点丢失。
- [ ] **五轨音频与节能静默**：`UI` / `SFX` / `Ambient` / `BGM` 音量滑块与静音开关即时生效；窗口隐藏或开启「减少动态效果」后环境音静默、逐帧动画停转、CPU 占用回落至待机水平。
- [ ] **存档兼容与救援**：在隔离目录用旧版存档（`tests/fixtures/saves/`）实测升级读档、自动保存、失焦立即落盘、手动导出/导入与损坏档备份恢复，确认读档后不会自行开战。
- [ ] **成品包首启与日志脱敏**：运行 `release-smoke` 导出的 Windows / macOS 成品包，确认首启无缺字（生僻字/标点完整）、无控制台报错，且设置页「导出诊断包」中不含本机用户名或存档原文。
