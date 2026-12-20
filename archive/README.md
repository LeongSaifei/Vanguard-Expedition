# 素材归档总录

本目录集中存放已停用、被新版替代或仅作历史溯源的素材、旧文档、旧场景与外部参考工程。归档根目录包含 `.gdignore`，且已排除在导出配置之外；正式游戏不引用此目录。历史 JSON / TSCN 内的旧 URI 原样保留作追溯，不应直接拖入游戏。

[2026-11-29 正式游戏素材与旧地图编辑器归档](battle/game_only_assets_20261129/README.md)

[营地程序化前景与石井旧素材](camp/procedural_foreground_20261129/README.md)

[旧关卡对照表](battle/stage_reference_20261129/README.md)

> **完整性约定**：
> - 归档保存独立文件，不使用指向工作目录的符号链接；`.DS_Store` 不得写入任何归档或校验清单。
> - `character_assets_20261026/` 与 `retired_familiars_20261111/` 受自动化哈希验证器保护（`python3 tools/sprite_cleanup/verify_current.py --archive`），禁止改动其内容；后续重建中间文件写入 `.tools/sprite_cleanup/work/versions/`。

## 1. 角色与灵宠归档

| 目录 | 说明 |
| --- | --- |
| `character_assets_20261026/` | 2026-10-26 目录整理前完整快照，含 `source/`（原 `assets/sprites/`、`source/animations/characters/`）、`versions/{samurai_dark_v1,samurai_hd_v2,samurai_tone_v3}/` 与 `archive_manifest.json`（9,212 个文件 SHA-256 校验，原角色表格已固化为独立 XLSX 快照） |
| [`retired_familiars_20261111/`](retired_familiars_20261111/README.md) | 已从游戏与图鉴移除的全部灵宠资产：28 位灵宠、14 套特效、228 组动画，以及运行帧、制作输入、导入身份、旧图录与素材表快照（1,345 个归档文件 SHA-256 校验） |
| `character_revisions/` | 像素重绘备份：保留 [`pixel_1x_overhaul_20261127/`](character_revisions/pixel_1x_overhaul_20261127/README.md)（2026-11-27 后期角色回归原生 1× 重绘前备份，含 SHA-256 清单；更早 11 月初旧重绘备份已清理） |

## 2. 制作源文件与历史资料

| 目录 | 说明 |
| --- | --- |
| `sources/fonts/` | 现役字体的上游 TTF 源文件（`NotoSansSC-VF.ttf`、`NotoSerifSC-VF.ttf`、`MaShanZheng-Regular.ttf`），供字体重建脚本与 `test_typography.gd` 字节校验使用 |
| `sources/backgrounds/` | 远征地区参数 `authoring/source/expedition/biomes/regions.art.json` 与山谷底图母版 `sunlit_valley.png`。母版由历史生成器 Git blob `16c5d36885a8fa5fe70d8b69b75da1eeebb817c1` 的首幅风林远景重建，SHA-256 与现役底图记录一致 |
| [`icons/expedition_landmarks_before_shogi_20261127/`](icons/expedition_landmarks_before_shogi_20261127/README.md) | 2026-11-27 升级为和风将棋木棋地标前的远征地标图集备份（含 SHA-256 清单） |
| [`ui/almanac_stamp_generators_20261128/`](ui/almanac_stamp_generators_20261128/README.md) | 岁时印章改为加载 PNG 图集前的生成源码、导出脚本及 SHA-256 清单 |
| [旧背景切片](backgrounds/decoration_layout_20261129/README.md) | 营地背景布局 |
| [远征分层](backgrounds/expedition_layers_20261129/README.md) | 远征背景与路旁素材 |
| [角色工作簿](characters/workbook_20261129/README.md) | 原始编号与同步工具 |
| [旧工具场景](legacy_scenes/README.md) | 战斗实验室、关卡编辑器与测试器的场景快照 |
| [旧版关卡格式](docs/pve-legacy/PVE_LEVEL_FORMAT.md) | 旧编辑器的关卡与阵容字段 |
| [历史文档](docs/legacy_docs_20261128/README.md) | 旧版战斗、养成和版本记录的校验清单 |
