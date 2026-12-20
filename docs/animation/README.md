<!-- doc-meta: kind=index status=active -->
# 动画与美术资料

[文档首页](../README.md) · [素材整理规范](assets.md)

| 查找内容 | 入口 |
| --- | --- |
| 角色正式名与分类 | [角色素材表](../../data/characters.json) |
| 角色资料结构与维护方式 | [角色资料说明](#角色登记与预览) |
| 角色生产记录与母图 | [制作资料索引](sprite/concepts/README.md) |
| 人类简约像素重绘与旧版归档 | [31位人类交付索引](#人类角色重绘) |
| 魔物简约像素重绘与旧版归档 | [41只魔物交付索引](#魔物角色重绘) |
| 背景设计资料 | [背景预览与验证](#背景预览与验证) |
| 素材制作与导出 | [sprite-forge](../../tools/sprite_cleanup/forge/README.md)、[处理工具](../../tools/sprite_cleanup/README.md) |

## 当前资源范围

[正式图录](../../assets/characters/gallery_catalog.json)记录角色与特效，[逐帧清单](../../assets/characters/asset_manifest.json)记录运行素材。图片和 Godot 动画都在 [角色素材目录](../../assets/characters/)。动作的播放速度与循环设置以对应的 SpriteFrames 为准。

已退役的 28 位灵宠及所属特效见[灵宠归档](../../archive/retired_familiars_20261111/README.md)。历史工作簿中的 128 个编号包含这些灵宠。

高清母图保存在本地的 `sprite/concepts/`，由 Git 忽略。当前帧数与颜色来源见[逐帧清单](../../assets/characters/asset_manifest.json)。

## 背景预览与验证

[营地绘图](../../scripts/views/camp/dock/camp_decoration_art.gd)生成草丛、花丛、苔石和落叶的八帧循环。风、雨雪和「减少动态效果」影响播放。可在[预览场景](../../scenes/dev/previews/background_animation_preview.tscn)逐项对照首帧与动画。远征地图另见[战斗地图主题](../gameplay/battle/MAP_THEMES.md)和[地图素材](../../assets/expedition/map/)。

在已导入资源的隔离工程运行背景检查：

```sh
godot --headless --path . --script tests/backgrounds/test_background_assets.gd
godot --headless --path . --script tests/backgrounds/test_background_animations.gd
```

预览场景支持 `-- --smoke-test`，连续八帧截图写入 `.local/artifacts/background-animation/`。

## 角色登记与预览

## 角色登记

[角色表](../../data/characters.json) 保存正式名与职业或魔物族群。角色文件夹直接存放 PNG、动作帧、SpriteFrames 和场景。当前动作、帧数、FPS 与循环见[动画图录](../../assets/characters/gallery_catalog.json)。旧编号、制作说明和表格留在[历史工作簿](../../archive/characters/workbook_20261129/README.md)。

后期[人类像素重绘](#人类角色重绘)（31位人类角色及41套附属特效）与[魔物像素重绘](#魔物角色重绘)（41只魔物及43套附属特效）均已接入；2026-11-27 进一步完成全部 74 位后期角色及 97 套附属特效向 `#1–#26` 对齐的**原生 1× 暗黑精炼像素与抗抖动重构**（详见 [pixel_1x_overhaul_progress.json](sprite/pixel_1x_overhaul_progress.json) 与归档 [pixel_1x_overhaul_20261127](../../archive/character_revisions/pixel_1x_overhaul_20261127/README.md)），全仓 100 位现役角色统一为 `pixel_density = 1`，素材表已同步正式帧数及动作明细。

## 目录与命名

```text
sprite/
├── README.md
├── concepts/            # 稳定生产路径，角色及本地母图
├── records/
│   ├── 98-113/          # README、batch.json、preview.png、validation_日期.json
│   └── 114-128/
└── reference/           # 历史表格导出、脑图和 Sketch 源文件
```

新增说明使用 `README.md` 或用途明确的 `snake_case.md`；新日期采用 `YYYY-MM-DD`。既有 JSON 中的生产日期、批次 stamp、哈希来源路径保留原值，不为改名而重写历史证据。批次验证文件只说明当次检查，不自动代表最新版本。

## 更新顺序

1. 在角色表登记正式名和归属，人物使用 `job`，魔物使用 `family`。
2. 将角色图片、动画场景和附属特效发布至同一角色目录，再更新图录。
3. 运行 `python3 tools/check_characters.py`、Godot 导入与动画校验。

批次历史见 `98–113`、`114–128`。来源、当前与历史文件的判定见 [制作资料索引](sprite/concepts/README.md)。

## 在 Godot 中使用

正式 PNG 位于 `assets/characters/`，Godot 定义位于 `assets/characters/`。完整目录读取 `gallery_catalog.json`；`catalog.json` 保留早期图集兼容用途，不代表当前全部资源。

将角色的 `animated_sprite.tscn` 拖入场景即可播放，或将 `sprite_frames.tres` 赋给 AnimatedSprite2D。角色场景已包含对应精度的显示缩放；不要为了统一画布尺寸改写源帧和锚点。

打开 `scenes/dev/previews/sprite_animation_preview.tscn` 按 F6，可独立选择角色、动作、镜像、缩放、暂停与倍速。资源发布和检查见 [处理工具](../../tools/sprite_cleanup/README.md)，当前数量与颜色来源见 [美术资料首页](README.md)。旧横向图集生成器用于兼容流程，不能覆盖当前 HD 正式资源。

## 人类角色重绘

人类图片与动画按角色 ID 存入 `assets/characters/Humans/`。修复或重新发布时保留帧顺序、脚底锚点和配对的 Godot 资源。旧素材、历史版本与复现输入见[素材归档](../../archive/README.md)。

## 魔物角色重绘

魔物及其独立特效使用 `assets/characters/Monsters/`。发布后在角色预览场景逐动作检查，再运行 `python3 tools/sprite_cleanup/verify_current.py --archive` 验证当前资源与原件。
