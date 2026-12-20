# 场景导航

[项目首页](../README.md) · [文档导航](../docs/README.md) · [场景编辑](../docs/UI/scene-editing.md)

从 Godot 运行整个游戏：打开 `main.tscn`，或按 F5。只运行某个预览 / 调试工具：打开 `dev/` 下对应场景后按 F6。

```text
scenes/
├── main.tscn                   # 游戏入口
├── camp/                       # 营地布局与景物
│   ├── camp_dock.tscn          # 建筑、牌匾、点击入口与营地条
│   ├── camp_scenery.tscn       # 天空、远景、树木与地面
│   └── camp_foreground.tscn    # 花丛、草、石头与落叶
├── ui/
│   ├── game_view.tscn          # 正式界面的组合根
│   ├── windows/               # 无顶栏管理窗口壳、悬浮窗、确认弹窗
│   ├── pages/                 # 远征、居所/旅团/怪物、锻造坊、行囊、商铺、本阵、对战沙盘、设置、历书页面
│   └── components/            # 角色浏览、图鉴、远征准备等复用组件
└── dev/
    ├── battle/                # 战斗实验室、PvE 编辑器与测试器
    └── previews/              # 角色动画、背景动画与横版背景预览
```

## 想调整什么，打开哪个场景

| 内容 | 场景 |
| --- | --- |
| 单栋建筑、功绩阁、牌匾及建筑入口 | [camp/camp_dock.tscn](camp/camp_dock.tscn) |
| 树木、山峰、地面、灯笼 | [camp/camp_scenery.tscn](camp/camp_scenery.tscn) |
| 花丛、草、石头、落叶 | [camp/camp_foreground.tscn](camp/camp_foreground.tscn) |
| 管理窗口壳与页面组合（无顶栏 `1120 × 700`） | [ui/windows/management_panel.tscn](ui/windows/management_panel.tscn) |
| 悬浮窗 | [ui/windows/floating_status.tscn](ui/windows/floating_status.tscn) |
| 手抄和纸无框确认弹窗（含离线「归营围炉」结算明信片） | [ui/windows/confirmation_dialog.tscn](ui/windows/confirmation_dialog.tscn)、[ui/components/offline_receipt.tscn](ui/components/offline_receipt.tscn) |
| 居所多楼层町家大厅容器（旧版怪物切签已隐藏，图鉴迁至独立图鉴） | [ui/pages/residence_page.tscn](ui/pages/residence_page.tscn) |
| 居所多楼层室内大厅与旅团整备 | [ui/pages/roster_page.tscn](ui/pages/roster_page.tscn) |
| 本阵庭院与四厅室内（主殿/库房/茶寮/邻里茶亭） | [ui/pages/camp_page.tscn](ui/pages/camp_page.tscn) |
| 锻造坊室内工坊与四大玩法（第 9 页） | [ui/pages/forge_page.tscn](ui/pages/forge_page.tscn) |
| 行囊和风桐木百宝匣（快捷键 `B`） | [ui/pages/bag_page.tscn](ui/pages/bag_page.tscn) |
| 商铺室内舞台与三大交易工位（快捷键 `0`） | [ui/pages/shop_page.tscn](ui/pages/shop_page.tscn) |
| 案头演武对阵沙盘（联机待开放） | [ui/pages/pvp_page.tscn](ui/pages/pvp_page.tscn) |
| 像素书斋案台设置页 | [ui/pages/settings_page.tscn](ui/pages/settings_page.tscn) |
| 独立历书与每日账本（第 7 页） | [ui/pages/almanac_page.tscn](ui/pages/almanac_page.tscn) |
| 远征页面 | [ui/pages/expedition_page.tscn](ui/pages/expedition_page.tscn) |
| 远征准备地图与操作区 | [ui/components/expedition_preparation.tscn](ui/components/expedition_preparation.tscn) |
| 共用角色索引、播放器、资料区 | [ui/components/character_browser.tscn](ui/components/character_browser.tscn) 及同目录 `character_*` |
| 角色动画预览 | [dev/previews/sprite_animation_preview.tscn](dev/previews/sprite_animation_preview.tscn) |
| 魔物动画重绘（已接入） | [制作索引](../docs/animation/README.md#魔物角色重绘)；打开[动画预览](dev/previews/sprite_animation_preview.tscn)按F6，可查看41只魔物的整套动作与所属特效；旧待机基准仅保留制作历史 |
| 背景动画预览 | [dev/previews/background_animation_preview.tscn](dev/previews/background_animation_preview.tscn) |
| 旧横版背景预览 | 历史场景，保留作制作参考 |
| 远征50地标与10组场景美术预览 | [dev/previews/expedition_art_gallery.tscn](dev/previews/expedition_art_gallery.tscn)，仅美术、无存档或战斗 |
| 正式远征战斗表现预览 | [dev/battle/combat_preview.tscn](dev/battle/combat_preview.tscn)（滚轮缩放、中键拖动、F 复位；空格暂停、R 重播） |

旅团信息栏、上阵卡片和部分装饰在运行时由脚本创建或重排，Local 场景树不完全代表最终布局。当前整备结构见 [旅团整备说明](../docs/UI/README.md#居所)。


远征准备界面以行军图、关卡简报和真实出战角色卡组合，场景及数据说明见 [远征整备](../docs/UI/README.md#远征整备)。

具体拖动、替换素材和子场景编辑方法见 [场景编辑说明](../docs/UI/scene-editing.md)。功绩阁由 `scripts/views/codex/achievement_page.gd` 动态构建（入口建筑在 `camp/camp_dock.tscn`）；图鉴由 `scripts/views/codex/codex_page.gd` 动态挂载（入口在营地顶栏「图鉴」标签 / 快捷键 `8`）。

开发工具入口为 [战斗实验室](../tools/battle_lab/legacy/battle_lab.tscn)、[PvE 编辑器](../tools/pve/scenes/pve_editor.tscn)和 [PvE 测试器](../tools/pve/scenes/pve_tester.tscn)。

## 新场景的归类

- 根目录只放游戏入口 `main.tscn`。
- 营地的建筑与景物场景放 `camp/`；业务整页放 `ui/pages/`；复用界面组合放 `ui/components/`；独立窗口放 `ui/windows/`。
- 项目内的美术预览放 `dev/`。仅供开发的独立工具入口和脚本放在对应的 `tools/` 子目录。
- 角色动画放在 `assets/characters/`。营地前景在 `camp/camp_foreground.tscn` 布置，由营地代码生成动画，遵循 [素材整理规范](../docs/animation/assets.md)。
- 移动场景时保留场景 UID、节点、资源 ID、布局及 `.uid` 等关联文件，并同步更新引用、测试、工具和文档。

文档总入口见 [文档导航](../docs/README.md)，完整代码和素材分工见 [工程目录](../docs/development/project-structure.md)。
