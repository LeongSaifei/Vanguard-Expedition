<!-- doc-meta: kind=index status=active -->
# 开发手册

| 要做什么 | 入口 |
| --- | --- |
| 启动或导出游戏、恢复存档 | [启动与导出](#启动与导出) · [存档恢复](#存档恢复) |
| 查目录、模块边界与编码规范 | [工程目录](project-structure.md) · [工程规范](engineering-standards.md) |
| 修改角色、物品、关卡或文案 | [内容注册与编辑器](content-registration.md) |
| 调整音频或检查改动 | [音频](audio.md) · [测试与覆盖矩阵](testing.md) |
| 维护说明和接口文档 | [文档维护](#文档维护) · [API 参考](api/README.md) |

## 启动与导出

双击 `Start-Game.cmd`。优先使用项目内 `.tools/Godot-4.7.2/` 的引擎；缺失时查找 `GODOT_PATH` 和系统 PATH，再自动下载并校验固定版本。首次准备需要联网。

启动时会保留一个控制台窗口，逐段报告进度（校验素材缓存 → 重建素材 → 启动引擎），游戏窗口真正出现后该窗口自动关闭。只有贴图、字体这类**需要 Godot 导入**的资源变化时才重扫素材库，约 20~40 秒，期间会显示引擎自己的百分比；改脚本或场景不触发重扫。要强制重建素材缓存用 `-Reimport`。

macOS 安装 Godot 到“应用程序”后，双击或运行仓库根目录的 `Start-Game.command`。启动脚本会先刷新脚本类索引并导入有变动的资源，再打开游戏窗口。

macOS 菜单栏常驻山峰与剑图标，可显示营地、打开旅团／远征／图鉴／成就／设置、保存、切换悬浮窗、隐藏和保存后退出。应用菜单支持 `⌘,` 设置、`⌘S` 保存、`⌘0` 显示营地、`⌘1` 旅团、`⌘2` 远征、`⌘3` 图鉴；`⌘Q` 走正常保存流程。Dock 右键菜单也提供恢复营地与设置入口。

在 Godot 安装同版本导出模板后，选择 `macOS` 预设导出 Universal 应用（Apple Silicon / Intel），或运行：

```sh
mkdir -p .local/build/macos
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release macOS
```

输出为 `.local/build/macos/ExpeditionGuild.zip`，内含带原生图标的 `.app`。预设使用本地临时签名；公开分发仍需开发者签名与公证。应用图标源文件与重建命令见 [应用图标说明](../../assets/icons/README.md#应用图标)。

也可用 Godot 4.7.2 标准版导入 `project.godot`，按 F5 运行。界面采用随项目打包的专用数字/拉丁（Crimson Pro / IBM Plex Sans，全角色开启等宽数字）+ 中文双字族回退（Noto Serif SC / Noto Sans SC）可变字体；字号与字重见 [字体规范](../UI/design-principles.md#字体)。

```powershell
.\tools\Start-Game.ps1 -Editor
.\tools\Start-Game.ps1 -GodotPath 'C:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe'
```

## 存档与 Windows 导出

进度写入 `user://expedition_v1.json`（格式 v19）。普通操作等待约 1.5 秒合并保存，连续操作最多等待 10 秒。失焦时会尝试写入待保存进度，手动保存和退出则立即尝试写盘。写入会保留经校验的上一份主档作为 `.bak`。如遇损坏或升级异常，按 [存档损坏修复手册](#存档恢复) 排查。Windows 默认存档目录为 `%APPDATA%\Godot\app_userdata\远征旅团 · Expedition Guild\`，macOS 为 `~/Library/Application Support/Godot/app_userdata/远征旅团 · Expedition Guild/`。可以在 **设置 → 旅团档案** 点击「打开存档目录」、执行「导出存档… / 导入存档…」或从「旧档回溯」恢复最近一份新旅团备份。显示、帧率上限、独立置顶、主音量、界面微音效、自然环境音与历书偏好保存在同目录 `interface_settings.cfg`，可在设置页「恢复默认偏好」而不影响旅团存档。

安装 Godot 同版本导出模板后，使用 `Windows Desktop` 预设：

```powershell
New-Item -ItemType Directory -Force .local/build/windows
godot --headless --path . --export-release 'Windows Desktop'
```

`.godot/`、`.tools/` 及 `.local/` 内的本地产物不提交。许可证见 [LICENSE](../../LICENSE)。
## 存档恢复

发现进度异常时，先停止继续游玩并备份**整个存档目录**。游戏仍在运行时，失焦和退出都可能触发保存。可以先复制目录，再关闭游戏，然后另留一份退出后的副本。后续检查和修复只使用副本。

## 文件含义

在设置的「旅团档案」可以打开存档目录。Windows 和 macOS 的默认路径见[启动与存档位置](#启动与导出)。

| 文件 | 用途 |
| --- | --- |
| `expedition_v1.json` | 主存档，当前格式为 v19。 |
| `expedition_v1.json.bak` | 写新主档前保留的上一份经校验主档。主档缺失或校验失败时可读取此副本。 |
| `expedition_v1.json.write-lock` | 保存、重置、导入和恢复共用的短时写入锁。写入完成后清理，上次写入进程已退出时可由下一次写入回收。 |
| `expedition_v1.json.damaged` | 主档存在且主档、备份均无法读取时，游戏尝试复制的原档。文件是否成功保留取决于实际复制结果。 |
| `expedition_v1.json.before-reset-<unix>-<序号>.json` | 从游戏中重新开始或导入前保留的独立备份。设置页「旧档回溯」显示并读取最近一份可通过校验或迁移的备份。损坏、无法迁移或版本过新的备份会保留在目录中。有多份备份时先比较时间戳，再比较同秒序号。 |
| `interface_settings.cfg` | 独立的界面和音频偏好。 |

主档与内部备份使用紧凑 JSON。设置页导出的 JSON 带缩进，便于核对与修复。

主档或 `.bak` 的版本高于当前游戏支持的格式时，游戏会暂停写入。当主档缺失而 `.bak` 来自更新版本时，也会保留这份备份并暂停写入。用支持该版本的游戏打开，并保留原始文件和版本号。

同时运行多个游戏实例时，较旧会话发现主档已更新后会暂停写入。关掉该会话后重新打开游戏即可读取已保存的进度。如需保留旧会话中的进度，可先导出到独立文件。

## 选择恢复路径

1. **主档缺失或损坏**。先检查游戏是否已经提示从 `.bak` 恢复。将主档、`.bak`、`.damaged`、重置或导入前的备份按时间及内容核对，确定玩家认可的进度。可以先比较营火等级、已通关关卡、成员与资源；单一数值不足以判断哪份更新。
2. **旧档仍是完整 JSON**。使用能读取该版本的游戏，在隔离目录通过「导入存档…」验证副本。导入会执行现有迁移和校验。确认结果后，再在正式游戏导入同一份副本；成功导入会先把当前进度另存为重置前备份。
3. **重置或导入后想回退**。先在隔离目录验证选定副本。设置「旧档回溯」恢复最近备份，要恢复较早的一份可通过「导入存档…」明确选择文件。
4. **所有副本都读不出来**。保留原始文件，通过只读校验定位失败域并复现到存档样本。修复校验或迁移后再用副本重试。如果只能抢救一部分数据，与玩家确认取舍后，在隔离的新档副本上逐项验证，再决定是否导入正式进度。成员槽位、属性、装备与两队编制有交叉约束，手工改动前先核对对应域规则。

Windows 可用以下命令为目录留底。其他平台也可以用文件管理器把整个目录复制到新的位置。

```powershell
$dir = Join-Path $env:APPDATA 'Godot\app_userdata\远征旅团 · Expedition Guild'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
Copy-Item -LiteralPath $dir -Destination "$dir.rescue-$stamp" -Recurse
```

## 核对恢复结果

在隔离目录导入后，核对营火等级、资源、旅团成员、编队、装备与已通关关卡。保存并重新启动一次，确认相同进度能再次载入。遇到写入失败时，保留原副本和故障现场，结合保存状态、错误码与失败阶段排查。

从代码诊断时，[SaveStore](../../scripts/services/save_store.gd) 处理文件读写与版本保护，[SaveSchema](../../scripts/services/save_schema.gd) 负责迁移调度和白名单组装。任一域不通过时会拒绝该候选。运行中的 `AppServices.export_diagnostic_bundle(path)` 可导出最近日志，包含读取、迁移、备份回退和写入失败阶段。使用方式见[接口清单](api/integration.md)。

## 修改存档结构

- 更新 [SaveFormat](../../scripts/services/save_format.gd) 中的格式版本（如需升版）、[分段迁移](../../scripts/services/save_migrations/) 与适用的 [域校验器](../../scripts/services/save_validation/)。旧档缺省字段和新档初始状态都要经过同一现行校验。
- 在 [存档样本](../../tests/fixtures/saves/README.md) 中维护具有历史结构的样本；使用真实读盘入口验证迁移、关键数值、再次写盘和重新载入。现有 v5–v19 样本由核心服务回归覆盖。
- 对未来版本保护、主档损坏回退及写入失败分别回归。所有验证使用隔离目录，操作方法见[检查与验收](testing.md)。

## 文档维护

页面开头用 `doc-meta` 标明类型和状态。玩法规则归玩法文档，模块签名与清单由源码生成。新增规则的代码路径登记在 [doc_map.json](../doc_map.json)。在根目录运行：

```sh
python3 tools/sync_docs_generated.py
python3 tools/check_docs_health.py --check-generated
python3 tools/check_docs_health.py --changed
python3 tools/check_glossary.py --docs
```
