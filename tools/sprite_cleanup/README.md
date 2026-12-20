# 游戏素材处理与发布

[素材整理规范](../../docs/animation/assets.md) · [动画与美术资料](../../docs/animation/README.md)

运行类别由 `asset_paths.ACTIVE_CATEGORIES` 限定为 `Humans` 和 `Monsters`。批量重绘的对照图见[素材源文件](../../archive/README.md)。

游戏只使用两个正式目录：

- `assets/characters/`：全部当前 PNG。
- `assets/characters/`：全部当前 SpriteFrames、独立角色场景、图录和校验清单。

当前角色、附属效果及动画数量以 `assets/characters/gallery_catalog.json` 为准，PNG 与资源契约以同目录 `asset_manifest.json` 为准。早期多帧图集保持已有样式；序号不代表制作流程，37号人类影刃是后补独立帧，已按用户要求单独重绘。后期独立帧资源使用 C 方案二倍精度，直接发布未加后期滤镜的原色版本。逻辑体型、锚点与动画时间信息保持不变。

## 按角色新增素材

新角色可先准备含手工源锚点的 `animation.json`，再调用单角色发布器：

```sh
python3 tools/sprite_cleanup/publish_single_unit.py \
  --unit Humans/Samurai/NewUnit \
  --manifest docs/animation/sprite/concepts/NewUnit/animation.json
```

角色 manifest 可通过 `effects` 数组声明所属效果，例如 `{"id":"Humans/Samurai/NewUnit/Impact","manifest":"effects/Impact.json"}`。发布器对角色和这些效果调用现有锚定导出、C 方案函数（默认不调色），合并图录和哈希清单，不重建其他角色。中间结果放在 `.tools/sprite_cleanup/work/versions/<stamp>/<Unit>_hd/`，正式文件仍发布到上面的规范目录。

该入口只接受尚无同 ID 暂存和正式贴图的新资源；已有资源需先保存可恢复历史，再按既有更新流程处理。它不生图、不猜锚点、不做条带切割或审美重试。发布后仍须补齐图鉴、登记素材表，并执行导入和下方的验证命令。

### 单独重做已有角色

将该角色及其附属效果的当前 PNG、`.import`、动画资源和清单保存在 `archive/character_revisions/<stamp>/` 下，保留相同的仓库相对路径。使用：

```sh
python3 tools/sprite_cleanup/revise_single_unit.py \
  --unit Humans/Warlock/Chronomancer \
  --manifest docs/animation/sprite/concepts/Chronomancer/simple_pixel_20261109/animation.json \
  --stamp chronomancer_simple_20261109 \
  --backup archive/character_revisions/chronomancer_20261109 \
  --style tools/sprite_cleanup/styles/simple_pixel_v1.json
```

发布器先核对备份与当前文件哈希，再导出并仅替换 manifest 声明的角色及效果；其他角色必须逐文件不变。已有制作暂存也会移入历史目录。此命令用于首次发布该修订，已发布后不能用原备份重复覆盖。再次修订需为当时的当前版本新建备份与 stamp。

已有通过原生预览校验的C方案输出时，可传`--prepared-hd <Unit_hd目录>`。发布器核对母图、成品哈希、色板配置、画布与源锚点后直接复用该输出，同时更新制作输入，保留原SpriteFrames和场景UID。批次接入还核对预览中实际播放的帧序、时长和场景几何。

本轮魔物图录记录`logical_body_height`、`logical_canvas`和`logical_pivot`。战斗层仅对魔物使用身体标尺，保留小型、巨型、悬浮单位的差异；人类保持统一可读战斗高度，并沿用巨兽已有显示系数；血条按实际可见轮廓上沿定位。没有这些标定信息的旧图集继续使用原显示规则。

`simple_pixel_v1.json` 供新绘制的简约像素角色选用：角色全帧共用最多 18 色，边缘 Alpha 以 128 为阈值转为 0/255，消除透明毛边；不改变像素位置、锚点或动作时长。默认旧流程保持原有 Alpha，旧图集不经过此配置。2×资源密度不增加逻辑造型复杂度。

新增角色时在 `data/characters.json` 登记正式名与职业或族群，运行 `python3 tools/check_characters.py` 核对图录覆盖。动作和特效明细保存在 `assets/characters/gallery_catalog.json`。

### 批量重绘的源图、锚点与消失状态

`record_pose_generation.py --record <JSON>` 保存内置生图工具返回的单姿势原图、实际提示词、参考文件和源图哈希。每个计划姿势只生成一次；原图不会因审美检查而循环重生。缺少真实透明背景等技术失败另存到 `failed_sources/`，不能覆盖已接受的母图。 必要的透明清理另存 `technical_repairs/`，记录指向通过检查的修复图，保留原图及原记录。额度失败时保留待补项，不改走其他生图接口。

`build_revision_manifest.py --unit <ID> --plan-dir <计划目录> --anchors <手工标定.json>` 核对每张独立母图与生成记录后，生成角色及效果 manifest。标定文件明确记录身体标尺、地面根点与倒地姿势的接触面；不按 Alpha 包围盒自动对齐、缩放或拉伸。动作文件夹保留原有大小写，新增动作使用既有命名规则。

原动画用于消失的透明末帧由 `retain_terminal_states.py --plan-dir <计划目录> --backup <原版备份>` 单独保留。它同时保持原来的可见时长、不可见停留时长和循环设定；已经画好的终态原图仍保存在原位及追溯目录，不冒充需要生成的姿势。所有新生图完成后才进入正式发布。

简约角色的 manifest 与导出报告带有 `processing` 设置，记录18色色板预算、binary Alpha 与128阈值。混合风格的全局重建按角色读取这些设置，未声明的旧资源沿用原默认规则。几何检查采用显式 Alpha 阈值，忽略几乎透明的源噪点；实心越界仍报错，不自动缩放到画布。

`.DS_Store` 不属于素材，备份核对与未改动资源检查均排除它。每次发布仍需校验正式 PNG、原动作总时长、循环、资源密度、根位置，并使用 Godot 的正式场景检查播放结果。

## 历史与制作目录

旧的 `assets/characters`、制作版动画和 `assets/pixel_style` 已原样归档到 `archive/character_assets_20261026/`。此目录不导入、不打包。高分辨率母图仍在制作文档的 concepts 目录中。

`asset_paths.py` 区分只读归档、工作目录和正式目录。后续生成的中间版本写入被 Git 忽略的 `.tools/sprite_cleanup/work/versions/`，不覆盖历史文件。`publish_current.py` 将最新版本发布到正式目录，保留早期多帧图集的现有效果。

## 重新生成现有独立帧

```sh
./tools/sprite_cleanup/cleanup_sprites.sh --hd --rebuild
python3 tools/sprite_cleanup/publish_current.py
```

`--hd` 读取原始母图和旧导出报告，以 BOX 面积平均缩小到原来的二倍目标精度，再使用整套动画共用的 24 色子集及有限碎色清理。所有帧画布、根枢轴和偏移同步放大二倍。若母图丢失则报错，不放大低清图片冒充母图。新角色或重做角色可先用锚定导出器写入 `.tools/sprite_cleanup/work/source/{sprites,animations/characters}/`；HD 导出自动合并暂存与历史制作输入，同 ID 暂存优先，并将新增角色及附属效果加入图录。

HD 输出直接作为正式颜色版本，不添加 Sepia、Gloom、HueAdjust、Bloom 或 UnsharpMask。保留原有 BOX 缩小、共用色板、画布与锚点。`publish_current.py` 默认发布 HD；若旧工作版缺少现有角色会拒绝整批覆盖，新增角色使用上面的单角色入口。

历史滤镜工具和 tone_profile.json 保留用于追溯；`--tone` / `--apply-tone` 只在明确要求重现旧滤镜时调用，不属于默认流程。默认导出依赖 Pillow、numpy，不要求 macOS 或 Xcode。

## 去掉已有滤镜

```sh
# 按素材表稳定序号选取，先验证全部滤镜前文件；默认只预检
python3 tools/sprite_cleanup/remove_tone.py --min-id 39 --max-id 128 \
  --source-root /path/to/project-with-HD-work-files
# 确认源文件齐全后，在同一命令加 --apply 执行
```

从 HD report 校验原文件哈希，确认 PNG 画布与 Alpha 逐像素相同后才复制。正式 PNG 与 manifest 的修改前版本保存在 `.local/outputs/remove-sprite-filters-20261030/`。已无滤镜的旧图集跳过；正式动画、帧序、时长、FPS 和根锚点保持原样。不会调用生图或反向猜色。

## 发布与验证

```sh
# 从完整的未加滤镜 HD 工作版发布；不需要原始大图
python3 tools/sprite_cleanup/publish_current.py
# 验证正式贴图、路径与归档原文件
python3 tools/sprite_cleanup/verify_current.py --archive
# 验证制作阶段
python3 tools/sprite_cleanup/verify_hd.py
python3 -m unittest discover -s tools/sprite_cleanup -p 'test_*.py'
# 导入、更新图录并验证游戏
Godot --headless --path . --editor --import --quit
Godot --headless --path . --script tools/sprite_cleanup/generate_gallery_catalog.gd
Godot --headless --path . --script tests/test_runner.gd
Godot --headless --path . --script tests/sprites/test_gallery.gd
```

运行上述 Python 命令时使用已安装依赖的解释器。缺少依赖可建立 `.tools/sprite-cleanup` 虚拟环境并安装 `requirements.txt`。

发布器在写入前校验全部图片和动画结构，统一复制到正式目录。`asset_manifest.json` 记录图片哈希、来源、精度、所有动作帧尺寸 / 时长 / FPS / 循环及独立场景的 scale / offset。首次整理还与迁移前的 Godot 原生快照逐项比较，确保目录变化不改变角色表现。

在 Godot 编辑器中可直接浏览 `assets/characters` 或拖入 `assets/characters/.../animated_sprite.tscn`。正式高精度场景自带 scale=0.5；图鉴通过 pixel_density 统一像素尺度。

## 第一版清理工具

`cleanup.py --all` 仍能从归档制作源生成基础像素清理结果到 `.local/outputs/sprite_cleanup/v1/`；`promote.py` 只更新工作目录中的 V1，不覆盖归档或当前游戏素材。`tools/sprite_cleanup/generate_sprite_animations.py` 仅处理原制作源的横向图集，结果写入 `.tools/sprite_cleanup/legacy_generated/`。不要用其输出覆盖高精度正式资源。

参考滤镜：[Apple Core Image Filter Reference](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Reference/CoreImageFilterReference/index.html)。

## 技能流程的独立验证

```sh
python3 tools/sprite_cleanup/forward_smoke.py
```

在临时项目中构造一套旧图集、一个新角色和一个所属特效，调用真实锚定导出、HD 与无滤镜发布器，再由 Godot 检查精度、动作与根位置；不生图、不登记正式表格、不写当前游戏素材。可用 `SPRITE_FORGE_GODOT` 指定 Godot 可执行文件。
