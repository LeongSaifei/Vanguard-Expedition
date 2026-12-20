<!-- doc-meta: kind=spec status=active -->
# 素材整理规范

[文档首页](../README.md) · [工程目录](../development/project-structure.md) · [检查与验收](../development/testing.md)

本文件是本仓库新增、移动、生成、引用素材时的统一目录规范。先检查已有目录及本文件，再确定输出位置；不要根据口头名称或记忆另建近似目录。

## 1. 角色按实体归档，图标与背景按用途归档

| 类别 | 正式位置 | 存放内容 |
| --- | --- | --- |
| 图标与动画 | `assets/icons/` | 按用途与 ID 存放静态图和可选悬停图集，专题图集保留自己的切片信息 |
| 角色图片 | `assets/characters/` | 按类别、角色、动作组织的正式 PNG；角色的动画定义与图片放在同一个目录 |
| 角色 Godot 动画 | `assets/characters/` | SpriteFrames、可复用角色场景、角色图录及动画元数据 |
| 营地背景与装饰 | `assets/camp/` | `main_hall/`、`storehouse/`、`teahouse/` 只放室内图，`shaders/` 集中存放营地与历书着色器，`styles/` 放营地样式；严禁把 `.gdshader` 混入图片子目录 |
| 战斗与远征地图 | `assets/battle/map_themes/`、`assets/expedition/map/` | 图集、地图分层与该模块使用的清单；着色器归对应 `shaders/` |
| 页面专用素材 | `assets/residence/`、`assets/forge/`、`assets/shop/` | 统一按 `interior/`（室内底图与图集）、`closeup/`（特写台面）、`shaders/`（页面着色器，含 `shop/shaders/bag_desk.gdshader`）分轨，禁止在页面根目录散放 PNG 或单建 1 文件顶层目录 |
| UI 主题与样式 | `assets/ui/` | `game_theme.tres`、`controls/` 控件样式、`textures/` 共用纹理、`materials/` 共享界面/图鉴/设置着色器、`journal/` 共用图册样式 |
| 音频资产与总线 | `assets/audio/` | `default_bus_layout.tres` 及按需引入的音乐/音效资产 |
| 战斗背景 Shader | `assets/battle/shaders/` | `.gdshader`、共享 `.gdshaderinc` 与使用说明；不放入图片或动画资源目录 |
| 字体 | `assets/fonts/` | 字体原文件、运行封装与角色配置，按各自子目录保存 |
| 制作与生成工具 | `tools/backgrounds/`、`tools/icons/`、`tools/fonts/`、`tools/ui/`、`tools/sprite_cleanup/` | 绘制、编译、生成与预览脚本；通用启动和目录检查保留在 `tools/` 根目录 |
| 制作源文件 | `archive/` | 角色、字体、背景和印章的原件与校验清单 |
| 临时与检查输出 | `.local/artifacts/`、`.local/outputs/` | 中间构建数据、临时帧截图与本地检查结果，不作为运行依赖 |


按素材的用途分类，不只看文件后缀。例如 `.tres` 可以是 UI 样式、字体配置或动画资源，分别留在自己的业务目录；PNG 即使包含动画帧，依然是图片素材，应放在相应图片目录。

角色独立编号帧保留完整原图。Godot 的角色帧导入器把可见区域及边缘像素存入运行纹理，并记录原画布尺寸、裁切位置和可见边界。角色发布工具会为新帧配置导入器。手动添加编号帧后可运行 `python tools/sprite_cleanup/configure_pose_imports.py`，再执行 Godot 导入。传统整张动作图继续使用其原有的分帧区域。

## 2. 图标目录

普通图标以 `assets/icons/<用途>/<名字>/icon.svg` 或 `icon.png` 登记一次，动画图集放在同目录的 `hover.png`。运行 `python3 tools/icons/build_icon_index.py` 同时生成 Godot 资源引用与编辑器目录。所有来源共享唯一的用途 ID；重名时按报错中的两处登记位置处理。共享图集、程序绘制图标与普通图标均通过 `UIIcons.texture_at(id, size_px, surface, variant)` 提供给界面。示例、用途分类及专题包见[图标目录指南](../../assets/icons/README.md)。

通用图标须同时交付 12、14、16、18、20、22、24 像素七档。专题图集、程序图标在所属用途登记实际需要的档位。普通图标的特殊尺寸要在同包 `icon.json` 增加 `display_sizes`，并提交对应的静态像素稿与适用的悬停稿。生成的尺寸图集与索引由 `python3 tools/icons/build_icon_index.py --rebuild-sizes` 刷新。页面使用已登记尺寸，校验器检查素材、索引和场景声明。

横排图文和内联文本使用 `UIIcons.text_texture()`。该入口在当前会话按图标 ID、变体和字号登记缺档，从最近已登记稿一次生成同字号纹理。独立图标和专题图集仍按各自的素材档位维护。

## 3. 命名和原始文件

- 新资源使用稳定、描述用途的英文 ID，例如 `weapon.svg`、`weapon.png`；源图与帧图集使用同一 ID 便于关联。
- 原图、运行帧、制作中间结果和历史版本各自分开；不要用复制文件或随意追加 `final2` 代替清楚的目录与清单。
- 保留已有角色、背景的类别、动作名称和尺寸约定。不要在整理路径时改动画帧序、循环、播放速度、像素密度、锚点或业务含义。
- PNG 等正式图片保留必要透明通道。营地建筑背景必须透明，牌匾图标动画不改变建筑主体或点击区域。
- 当前素材目录只保留正式运行所需内容。历史版本放归档，检查截图和构建中间数据放检查输出目录，长期审阅示例按现有文档或素材预览目录保存。
- `.DS_Store` 等操作系统元数据不属于素材，不得加入 Git 或归档哈希清单。`.gitignore` 不会停止跟踪已经入库的文件，发现时需移出版本管理及清单；正式素材的原始哈希必须保留。

## 4. 移动素材时必须一起更新的内容

1. 检查目标目录是否已经存在、是否有同名资源；优先复用既有分类，不能覆盖未确认来源的同名文件。
2. 移动图片及其 `.import`；移动有 `.uid` 的资源/脚本时带上对应文件。保持已有 UID 身份，不为路径整理随意重新生成 UID。
3. 更新 `preload`、`load`、`res://`、`.tscn`、`.tres`、清单以及路径常量中的全部引用。
4. 同步修改生成工具的输出目录、编译脚本、预览工具、测试路径与 README。只改现有文件而不改生成工具，会在下次重建时重新混放。
5. 图片路径改变后，更新其导入源路径及缓存目标，由 Godot 重新导入；不提交 `.godot/` 导入缓存。生成工具也必须保留正确的导入设置。
6. 检查原路径是否已经清空并移除空的错误目录；仓库中不能同时保留单复数或大小写近似的两套正式路径。
7. 搜索残留旧引用，执行目录规范检查、Godot 导入和回归测试。若需要合并提交，确认最终目录结构、测试结果与 Git 工作区状态。

## 5. 验证与防回归

先执行目录检查，它不依赖 Godot 或第三方 Python 包：

```sh
python3 tools/check_asset_layout.py
```

该检查会拒绝单数错误目录、图标图片与 Godot 资源混放、过时的活动路径引用、错误的图片导入源路径，以及清单与素材文件不一致。已接入 GitHub Actions，在 Godot 导入之前执行。

目录或运行资源发生改变后，还需要执行：

```sh
Godot --headless --path . --editor --import --quit
Godot --headless --path . --script tests/test_runner.gd
Godot --path . -- --smoke-test --keyboard-smoke
```

引擎可执行文件名按本机安装位置调整。测试使用隔离存档；不要为了截图或检查加载、覆盖玩家存档。

仓库根目录的 `AGENTS.md` 要求后续处理素材前先读本规范，并在变更后执行检查。目录规则变更时应同时更新本文件、目录检查与相关工具，避免出现多份相互矛盾的约定。

## 6. 游戏组合场景

`scenes/` 的目录导航见 [场景导航](../../scenes/README.md)。根目录只保留 `main.tscn`；营地布局放 `scenes/camp/`，界面窗口、业务页面和复用组件分别放 `scenes/ui/windows/`、`scenes/ui/pages/`、`scenes/ui/components/`，预览 / 调试工具放 `scenes/dev/`。正式界面的组合根为 `scenes/ui/game_view.tscn`。

角色素材包的场景放入角色目录，营地装饰节点放在 `scenes/camp/camp_foreground.tscn`，按类型调用营地绘图代码。移动游戏场景需要保留 UID、节点资源 ID、布局和已有子场景覆盖，只更新文件位置及相关路径；同步更新运行引用、测试、生成工具和文档，再执行本文件第 5 节的验证。
