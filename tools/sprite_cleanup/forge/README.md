# Sprite Forge

为《Vanguard-Expedition》制作角色与附属特效（**方案 C v2：单张原生 `1×` 无线稿暗黑基准图 → 14 色标杆校色 → 2D 层次骨骼 + `#1–#26` 骨白月牙刀光烘焙 → 原生 `1×` 发布与严格防抖验收**）。

## 首要风格：原生 `1×` 暗黑无线稿像素（深度对齐 `#1–#26`）

生图前必须附上[无线稿暗黑标杆参考板](references/hero_lineless_1x_reference.png)（采样自 `#01 Berserker`、`#02 Blademaster`、`#03 Executioner`、`#04 SwordSaint`、`#05 Warlord`、`#06 Bulwark`、`#09 Paladin`、`#12 Necromancer`；必要时辅以[全阵营参考板](references/hero_pixel_1x_reference.png)）。

- **每角色仅需 1 张 `Base` 母图（节省 75% 生图额度）**：使用 `image-generator` 生成单张四分之三朝右战斗立姿 `Base`（纯白/纯绿单一背景，`transparent_background: true`，无地面阴影、无文字、无网格、无多余特效），存入 `docs/animation/sprite/concepts/<Unit>/pixel_1x_20261127/raw/Base/000.png`。
- **对齐 `#1–#26` 视觉基因**：
  - **纯原生 `1×` 像素精度（`pixel_density = 1.0`）**：标准画布 `162×162`，根锚点 `(81, 101)`，场景 `scale = Vector2(1, 1)`，彻底杜绝 Mixels。
  - **无线稿 / 冷灰紫暗部色块 + 严格 14 色低饱和调色板**：禁用厚重纯黑外描边与高饱和霓虹配色；经 `rig_bake_1x.harmonize_to_house_style()` 统一校色至 `#1–#26` 实测区间（`14` 色、`med_sat ≈ 0.35`、`p90_sat ≤ 0.56`、冷灰紫阴影 `#221C2E`）。
  - **2D 层次骨骼与 4× EPX RotSprite 无损旋转**：由 `tools/sprite_cleanup/rig_bake_1x.py` 将单张 `Base` 拆件补全关节并驱动全套动作（`Idle / Run / Attack1 / Attack2 / Special / Hit / Death`）；地面待机严格锁脚 `foot_y_range = 0.0 px`、`8 fps`、**无悬浮噪点粒子**、`mean_churn <= 30%`。
  - **`#02 剑客` / `#05 战将` 招牌骨白月牙刀光与受击反馈**：攻击峰值帧绘制实心羊皮骨白（`#F2EACE`）大弧月牙 + 极克制低饱和元素镶边，下一帧急速收细为 1–3px 锐利残弧并辅以 `#01 狂战` 式 `1px` 气劲电丝（禁止违和街机大星芒与大面积棋盘格残影）；受击首帧统一为 `#02 剑客` 经典纯骨白剪影。
- **透明硬边与零后期滤镜**：PNG 必须为真实 Alpha 透明（`Alpha ∈ {0, 255}`），严禁半透明抗锯齿像素、地面投影、Bloom、Sepia 或锐化滤镜。
- **质检、发布与安全同步（方案 C v3 闭环）**：
  - 生成前可用 `python3 tools/sprite_cleanup/forge_unit_1x.py --unit <UnitId> --print-prompt --desc "<外观特征>"` 生成标准「开放轮廓无线稿暗黑风」提示词；
  - 单角色一键执行 `python3 tools/sprite_cleanup/forge_unit_1x.py --unit <UnitId> --src <BaseImg>`（内置 `humanoid / floating / quadruped / amorphous` 4 套拓扑骨架，普攻纯骨白月牙 + 大招分阵营 `#01–#26` 低饱和像素特效，自动跑**防断肢连通性门禁**与严格防抖审计，若极端姿势触发断肢则自动无损降级为分层防抖+大招合成并登记 `rig_modes`）；
  - 批次完成后用 `python3 tools/sprite_cleanup/render_qa_sheet.py --units ... --out-png ... --out-gif ...` 输出质检接触表与动态对比 GIF；
  - 同步至主工作区统一使用 `python3 tools/sprite_cleanup/sync_to_main.py`（自动执行 6 职业 `glossary.gd` 防回退守卫与主仓全套校验）。

## 不变要求

- 日本武士 / 暗黑妖怪风，保留用户指定武器、生物结构与职业特征；默认朝右四分之三侧面，不强制正侧视或人人持刀。
- 每次生图只生成一个姿势或一个独立特效状态；每个计划姿势只生成一次。使用相同身份参考，不仅沿上一帧串联引用。
- **PNG 必须是真实 Alpha 透明背景**，主体之外 Alpha 为 0。内置生图调用设置 `transparent_background: true`。禁止地面阴影、接触阴影、投影、环境遮蔽、背景色板及模拟透明的棋盘格；参考图中的背景和阴影一律忽略。角色内部保持平涂色块，不添加光照阴影、柔光或阴影图层。
- 提示词强调清楚轮廓、大色块、有限色板，避免微纹理和散点高光。不让生图模型模拟最终调色、Bloom 或锐化。
- **不添加后期滤镜。** C 导出后保留该版本原色，不执行 Sepia、Gloom、HueAdjust、Bloom、UnsharpMask，也不运行 `--tone` 或 `--apply-tone`。已有滤镜应恢复其滤镜前 HD 文件，不能在成品上反向调色猜测原色。
- 工具不保证生成精确尺寸。保留实际母图，由本地程序缩小；不能将现有 50px 小图放大冒充高清母图。
- 不做多帧条带、猜网格切割、切片加间距、重叠检查或审美驱动的自动重生成。必要的文件、几何和资源检查仍要执行；失败保留母图并说明原因。429/额度失败时记录待补，不改走 CLI/API 或循环重试。

## 精度与正式目录

**逻辑尺寸决定角色体型，资源像素密度决定清晰度。** 早期「多帧合在一张 PNG」的图集保持 1× 和已有颜色，不经过新流程；新角色及其独立特效使用 2×。同屏显示时归一化精度，不把新角色显示成两倍大。

| 类型 | 逻辑待机净高 | 逻辑画布 / 根锚点 | 新素材实际画布 / 锚点 |
| --- | --- | --- | --- |
| 5 头身 | 58–64px，默认 61px | 162×162 / (81,101) | 324×324 / (162,202) |
| 3.5 头身 | 48–52px，默认 50px | 162×162 / (81,101) | 324×324 / (162,202) |
| 3 头身 | 36–42px，默认 39px | 162×162 / (81,101) | 324×324 / (162,202) |
| 1.5–2 头身 / 灵宠 | 18–30px，默认 24px | 100×100 / (50,64) | 200×200 / (100,128) |

用户指定净高优先；90×90 或特殊特效画布单独标定后同比乘 2。净高只约束标准待机身体，不限制下蹲、腾空、突刺和死亡的包围盒。武器、披风、翅膀、特效外沿不能充当身体标尺。

- 正式 PNG、动画场景和附属特效放在同一角色目录 `assets/characters/{Humans,Monsters}/{Unit}/`。
- 附属特效放所属角色下一级，例如 `{Unit}/Arrow/`；只在图鉴动作菜单中展示，不混作角色卡。
- 母图 / manifest：`docs/animation/sprite/concepts/{Unit}/`。
- 制作暂存：`.tools/sprite_cleanup/work/source/{sprites,animations/characters}/`；历史暂存移到 `work/history/`，不要在角色目录里套 `v2/frames-v2`。
- 中间版本：`.tools/sprite_cleanup/work/versions/`。归档 `archive/character_assets_20261026/` 只读、不导入、不打包。

## 工作步骤

1. **计划角色与动作。** 先遵守上面的风格规格，再明确身份、逻辑净高、画布、相机、根锚点与必要关键姿势，用时长和计划内复用表达节奏，不强制每个动作八帧。先读 [specifications.md](#逻辑帧与像素密度)；按需读 [animation_reference.md](#动作与锚点)。
2. **保留标准参考和单姿势母图。** 每张源图存 `raw/{Action}/000.png`。记录参考身体净高和各帧实际源锚点；不可按 Alpha 包围盒自动底对齐或缩放。漂移仅用有根据的 `source_pixel_ratio` 标定。
3. **制作 manifest，并导出逻辑暂存。** 按 [export_workflow.md](#导出流程) 使用 `export_animation.py`。此阶段的 1× PNG 用于标定和记录，**不是最终交付**；不得直接覆盖正式 `assets/characters`。
4. **C 导出、原色发布。** 按 [processing_pipeline.md](#发布与验证) 运行 `--hd` 并直接发布未加滤镜的 HD 文件。从母图 BOX 面积平均缩小至二倍目标精度，共用角色全帧色板；不再增加调色、柔光或锐化。单角色发布器默认无滤镜，新暂存角色会覆盖同 ID 的制作输入，不改归档。
5. **接入图鉴和登记。** 更新中文显示名、该角色的图鉴本传 / 定位 / 招式 / 手记与必要动作译名；不捏造实装战斗数值。在 `data/characters.json` 登记正式名和职业或族群，再运行 `python3 tools/check_characters.py`。
6. **检查并交付。** 确认正式引用、Alpha、画布、pixel_density、根位置与动画时间正确；旧图集不变。报告实际生成帧数、逻辑与资源尺寸、最终路径及缺失项。不得把标定暂存或中间版本当成已交付游戏素材。

单姿势提示词可使用 `scripts/generate_prompt.py`，详见 [prompt_templates.md](#单姿势制作)。导出依赖 Pillow，C 方案依赖 numpy，登记依赖 openpyxl；优先使用项目或捆绑 Python。默认制作不依赖 Core Image / Xcode；游戏运行不依赖这些制作工具。

`pixelate.py` / `validate_strip.py` 仅用于明确要求的历史条带兼容。旧 `monster_catalog.md` 只供角色内容参考，其旧条带布局和旧导出命令不覆盖本流程。

## 动作与锚点

Historical counts below describe existing assets, not the number of new generation calls. Plan essential key poses and durations first; each new image contains exactly one pose, and scripts export the final frames. Confirm gameplay needs and inspect the corresponding existing unit before choosing the final sequence.

| Unit type | Useful actions and typical frames |
| --- | --- |
| Human baseline | Idle 8–10; Run 8; Hit 3–4; Death 6–10; Jump/Fall 3 each |
| Samurai | Attack1–Attack3, occasionally Attack4, 7–8 each; GoingUp/GoingDown; optional Hit_WhiteSilhouette |
| Knight | Attack1/Attack2; Dash 4–6 |
| Warlock | Attack; Walk/Move; Orb_Move and Orb_Explode as separate assets |
| Ranger | Attack1–Attack3; Arrow_Static/Arrow_Move or Spear/SpearMove |
| Assassin | Crouch, Roll, Slide, RunFast |
| Void monster | IdleClosed, Opening, IdleOpen, Transform, IdleTransformed; Fireball_Move/Fireball_Explode or Poison |
| Swamp monster | Bomb 12–19; Spore |
| Undead | Fly, FlyToFall, Sword |
| Familiar | Sitting/Sleeping 1; Itch 2; Meow/Bark 3–4; Licking 4–5; Laying 7–8; Stretching 10–13; Walk/Run 8; MeowVFX separate |

A projectile, effect, alternate form, or familiar pose may have no conventional `Run`, `Hit`, or `Death`. Choose its own relevant set. Loops need a visually seamless first-to-last transition; one-shot actions need clear anticipation, event, recovery or final hold as appropriate.
## 导出流程

`scripts/export_animation.py` 读取单姿势 PNG 与 JSON manifest，输出 1× 标定 PNG、原始动画定义和 `export_report.json`。它不生图、不猜锚点；最终二倍精度与无滤镜发布见 [processing_pipeline.md](#发布与验证)。

## Manifest 坐标约定

复用 [animation_manifest.example.json](references/animation_manifest.example.json)，替换为实际测量值：

- `schema_version: 1`，`unit_name` 为 PascalCase。
- `canvas` / `pivot` / `scale_reference.target_height_px` **均为逻辑 1× 数值**，例如 162×162、(81,101)、48px；不要预先改成二倍，否则后处理会再乘二。
- `scale_reference.source` 指向实际标准母图；`body_height_px` 是源图身体净高，排除武器、披风外沿等。
- `animations` 记录 FPS、loop 与有序 frames；动作名导出为小写。
- 帧字段：`source` 相对 manifest 的源文件、`anchor` 源图实际根锚点、`offset` 逻辑像素偏移（默认 [0,0]）、`duration` 相对 1/FPS 时长（默认 1）。
- `source_pixel_ratio` 是有测量依据的源图尺度校正，默认 1；不可从整姿势包围盒计算。
- `allow_empty: true` 仅用于明确计划的全透明终帧。普通空帧或溢出应报错，不自动重生成。

腾空可使用动作坐标系的虚拟源根，或显式 offset；同一位移不要记录两遍。参考身体 600px、逻辑净高 48px 时基础缩放为 0.08；蹲姿身体 360px 应约 29px，不能拉回 48px。最终 C 导出从母图以 0.16 采样，而非放大此处的低清 PNG。

## 暂存路径与命令

```sh
python3 tools/sprite_cleanup/forge/scripts/export_animation.py \
  --manifest docs/animation/sprite/concepts/Duelist/animation.json \
  --sprite-dir .tools/sprite_cleanup/work/source/sprites/Humans/Assassin/Duelist \
  --animation-dir .tools/sprite_cleanup/work/source/animations/characters/Humans/Assassin/Duelist \
  --dry-run
```

预检通过后去掉 `--dry-run` 导出。目录必须新建或为空；更新已有暂存时，先把旧暂存的该角色移到 `.tools/sprite_cleanup/work/history/{time}/`，不要删除母图、改写只读归档或在角色内部嵌套版本文件夹。

投射物与特效使用独立 manifest、画布、标尺及锚点，目录位于所属角色下，例如 `.../Duelist/RiposteFlash/`。源 `unit_name` 继续满足 PascalCase，不以文件夹身份推断人物净高。

暂存结构：

```text
source/sprites/Humans/Assassin/Duelist/Idle/000.png
source/sprites/Humans/Assassin/Duelist/Attack1/000.png
source/animations/characters/Humans/Assassin/Duelist/sprite_frames.tres
source/animations/characters/Humans/Assassin/Duelist/animated_sprite.tscn
source/animations/characters/Humans/Assassin/Duelist/export_report.json
```

报告保存母图位置、每帧有效缩放、源锚点及偏移。C 导出自动合并该暂存与历史制作输入，同 ID 以暂存为准。不要把报告改成指向低清暂存 PNG，也不要直接用暂存场景替代正式场景。

几何预检只负责真实 Alpha、有效数值、空帧与溢出，不证明身份 / 解剖 / 动作一致性。若标尺或锚点无法可靠确定，应报告具体缺失信息。
## 发布与验证

执行前读取项目 `tools/sprite_cleanup/README.md` 和实际参数文件；以下步骤使用仓库现有工具，不另写近似滤镜。操作均为本地处理，不消耗生图额度。

造型先遵守 [简约像素规格](#像素风格)。C 方案处理尺寸与共用色板；默认直接发布该版本，不添加统一调色、Gloom、Bloom 或锐化。2×是资源密度，不增加细节预算。

## 1. 输入与范围

- 新角色先按 [export_workflow.md](#导出流程) 导出到 `.tools/sprite_cleanup/work/source/`。
- `build_hd.py` 自动合并暂存和历史制作报告，暂存覆盖同 ID；自动将新增角色 / 效果加入完整图录。
- 早期 AtlasTexture 多帧图集保持其已有精度和效果。不能为了统一流程而拆条带、重新调色或覆盖原图集。
- 保留高分辨率母图。只有低清成品而没有母图时，不能声称完成 C 方案高清重导出。

## 2. C 方案

```sh
./tools/sprite_cleanup/cleanup_sprites.sh --hd --rebuild
```

从母图依据原标尺与源锚点重新采样，使用 BOX 面积平均而非大比例最近邻压缩。整套角色或一个独立特效共用 24 色子集（公共 80 色材质色板）及有界内部碎色合并。不得逐帧独立选色、自动 fit、拉伸、裁切溢出或以 Alpha 底部重新对齐。

资源画布、净高、根枢轴、显式偏移均为逻辑值的 2 倍：48px 身体 → 96px，162×162 → 324×324，(81,101) → (162,202)。帧数、FPS、loop 和 duration 不变。

输出暂存在 `.tools/sprite_cleanup/work/versions/samurai_hd_v2/`；不是正式交付目录。

## 3. 保留 C 导出原色

新增角色优先使用 `tools/sprite_cleanup/publish_single_unit.py`，该入口默认从 HD 导出直接发布，不调用 Core Image。

完整 HD 工作版覆盖全部当前角色时，可以执行：

```sh
python3 tools/sprite_cleanup/publish_current.py
```

发布器默认选择未加滤镜的 `samurai_hd_v2`；如果工作版缺少已发布角色会报错，不能用过期整批工作版覆盖新增角色。按角色追加制作优先使用单角色发布器。

旧 `--tone`、`--apply-tone` 和 tone_profile.json 只保留为历史兼容，不属于当前制作步骤。禁止自动调用它们。需要去掉已有滤镜时，从已验证的 HD 输入复制相同 PNG；不尝试逆向滤镜，不重新采样、不修改 Alpha、画布和动画时序。

## 4. 正式目录与混合精度

- PNG：`assets/sprites/{Category}/{Subclass}/{Unit}/{Action}/000.png`。
- SpriteFrames / 角色场景：`assets/animations/characters/{Category}/{Subclass}/{Unit}/`。
- 旧图集 pixel_density=1，新独立帧 pixel_density=2；图录和 SpriteFrames 均携带精度信息。
- 新独立场景 `scale=(0.5,0.5)`、`offset=-2×逻辑 pivot`，不改变世界体型；PixelActor 用逻辑像素比较卡片比例。
- `catalog.json` 保留原成员绑定范围；完整 `gallery_catalog.json` 收录新增角色及附属效果。浏览新角色不等于赋予其战斗数据。
- `asset_manifest.json` 记录实际文件哈希、角色精度、动画契约与来源。
- 发布前保留既有正式文件的可恢复版本；当前发布来源留在工作版本目录，历史只读文件留在 `archive/`。不要只生成中间目录后让用户自行改引用。

## 5. 图鉴、清单与检查

新增角色时补齐 `data/characters.json` 的正式名和职业或族群、必要动作译名，并在同一角色记录的 `profile` 填写 `role`、`skill_name`、`story`；需要时用 action 指定已有代表动作。文案保持角色设定，不捏造已实装伤害、生命、概率或价格。独立特效不建角色卡。

```sh
Godot --headless --path . --editor --import --quit
Godot --headless --path . --script tools/sprite_cleanup/generate_gallery_catalog.gd
Godot --headless --path . --script tests/test_runner.gd
Godot --headless --path . --script tests/sprites/test_gallery.gd
# 下面的 python3 应使用具备依赖的解释器
python3 tools/sprite_cleanup/verify_current.py --archive
python3 tools/sprite_cleanup/verify_hd.py
python3 tools/check_characters.py
```

`Godot` 表示实际检测到的 Godot 4 可执行文件，不假设此命令已在 PATH。验证针对文件、几何、精度、时间与引用，不触发生图审美 / 重叠检查循环。需要批量时按角色逐个完成母图与暂存，再统一执行本地后处理；生图工具限额中断时登记实际待补项。
## 逻辑帧与像素密度

## Logical 1× frame profiles

| Tier | Idle body height | Canvas | Default root pivot |
| --- | --- | --- | --- |
| 5head | 58–64px (61) | 162×162 | (81,101) |
| 3.5head | 48–52px (50) | 162×162 | (81,101) |
| 3head | 36–42px (39) | 162×162 | (81,101) |
| 1.5–2head/pet | 18–30px (24) | 100×100 or explicit 90×90 | (50,64) for 100×100; configure 90×90 separately |

Explicit user heights override defaults. Define the standard idle body's measuring convention once; weapons, particles and extended cloak edges are not a body-height ruler. New single-pose resources use twice these canvas, pivot and body-height values; legacy multi-frame sheets stay at density 1. Runtime size is normalized, so resource density does not double the character. The final frame includes generous transparent margins. Crouching is shorter, thrusting is wider and death poses may be horizontal.

## Coordinate contract

The logical body height also sets the visual-detail budget: read [simple_pixel_style.md](#像素风格). A 50px character is designed as a simple 50px sprite even when the resource is 100 pixels tall. The 2× resource density and a large source master are not instructions for twice as many scales, facial features or cloth folds. Proportion tiers are body-height ratios, not anatomical head counts.

- One source file contains one pose. Never infer a frame grid or separate touching figures from old sheets.
- Determine base scale once: target idle body height / measured source reference body height.
- Each source frame has an explicit source-space anchor. Source zoom calibration, if needed, uses a documented stable segment (`source_pixel_ratio`), not its overall alpha box.
- Place source anchor at target pivot + explicit target-pixel offset. This preserves intentional airborne/root offsets; do not snap every foot or the lowest visible pixel to y=101.
- The initial manifest exporter uses nearest-neighbor only for logical calibration/staging. The final C exporter reads the original master and uses BOX area reduction at 2× density, then fixed palette processing and native grading/sharpening. It never enlarges the low-resolution staging PNG. Placement still uses the explicit source root and uniformly scaled offsets.
- Alpha bounds may be used only to detect blank images and overflow, not as a centering or scaling target. Reject visible overflow before saving; never shrink-to-fit, clip, enlarge a particular pose canvas to conceal overflow, or auto-regenerate. The planned 2× density transform applies uniformly to the entire asset.
- Independent projectiles/effects use their own manifest and chosen frame profile. Their root may be their center or impact point.

## Godot resources

The staging exporter writes independent logical PNG frames and a SpriteFrames resource with manifest FPS, loop and relative per-frame duration. It also writes an AnimatedSprite2D scene with `texture_filter = 1` (Nearest), `centered = false`, and `offset = -pivot`. Thus the logical staging pivot (81,101) uses offset (-81,-101). Final 2× resources use a 324×324 canvas, offset (-162,-202), scale (0.5,0.5), and pixel_density=2 metadata. Both represent the same world root. Do not restore centered=true with an arbitrary offset.

Import PNGs losslessly without mipmaps; texture filtering is a Godot 4 CanvasItem/project setting, not a requirement to fabricate .import sidecars. Node origin is the unit's world root; parent Y-sort, collision and hitboxes are separate gameplay concerns. Death uses loop=false so playback stops at its final frame. The generated scene is visual-only and does not replace existing combat scenes.

Publish final PNGs to assets/sprites and final resources/catalogs to assets/animations/characters through the maintained pipeline. Keep calibration and version outputs under .tools; historical archives stay immutable. See [processing_pipeline.md](#发布与验证).

No atlas is required. If an atlas is later explicitly requested, pack these known-size final frames by coordinates, never re-slice AI artwork. Eight 162×162 frames would form 1296×162; actual frame counts come from the action plan.

## Automated checks

Check PNG/real alpha, manifest completeness, valid finite scales/anchors, FPS and durations, empty-frame policy, output paths and visible overflow. Preserve originals and stop with a concrete error on failure. Do not run image-overlap inspection, subjective visual-quality loops or automatic image generation retries.
## 像素风格

![风格参考](references/simple_pixel_reference.png)

这是风格图，不能将它当作新角色的身份图或输出背景。生成前查看它，并将其作为风格输入实际附给生图工具，不能只把路径写在提示词里。

## 从参考图提取什么

|要素|后续生成要求|
|---|---|
|像素尺度|按用户给出的逻辑身体净高组织形体。母图像整倍数放大的低分辨率sprite，像素台阶清楚、大小统一。工具输出画布尺寸仍不作精确承诺。|
|剪影|头、躯干、四肢、衣摆、武器以少量连贯色块区分。轮廓比材质细节优先。|
|颜色|每种材质用少量平涂色块区分结构，不添加光照阴影或高光效果。约12–18个设计色为默认预算，复杂角色最多约24色。避免靠很多相近颜色塑形。|
|明暗|平涂色块，无光照阴影、柔光、体积渐变、环境反光或毛玻璃渲染。|
|面部|眼、鼻、嘴用少量像素标记暗示；保持动作与朝向可读，不画精细动漫眼睛、睫毛和瞳孔反射。|
|衣甲|衣襟、腰带、衣摆和甲壳整体轮廓即可表达职业。少量大褶皱，不逐片描绘鳞甲、刺绣、花纹、铆钉。|
|边缘|阶梯形像素边，深色描边仅用于必要分界，不为每个内部形体套细线。默认不抖色，不做散点纹理。|
|特效|用少量独立像素块表现火、冰、光或烟，集中在动作事件处。发射物/区域效果明确要求无角色、无施法者、无同伴。|

参考图中的暖色场景、地面及任何阴影都不进入生成。输出真实Alpha透明PNG，主体外Alpha为0；禁止地面阴影、接触阴影、投影、环境遮蔽和假透明棋盘格。不能因此给所有角色套紫色兜帽、法杖、书本、同一种性别或头身比。

## 参考图优先级

1. 用户新给的明确风格指令优先。默认使用本图；不得默默改用后期复杂立绘作为风格标准。
2. 身份图只约束角色种类、身体结构、服装和武器。若已有身份图比本风格复杂，用大色块保留主要识别特征，不继承它的纹理密度、光泽和插画细节。
3. 姿势图只约束肢体与动作，不继承画风、背景或另一角色身份。单个母图仍只画一个姿势。

## 可直接使用的风格段

```text
Simple low-resolution 2D pixel-art game sprite, matching the attached STYLE reference's visual complexity. Design at a logical body height of {target_height}px. The large source image must look like a nearest-neighbor enlargement of that tiny sprite, not a high-resolution illustration with a pixel filter. Large flat connected color clusters, consistent square pixel steps, minimal facial marks, a few solid colors per main material, about 12–18 design colors (up to 24 for a complex subject). Flat unlit color regions, sparse selective dark boundaries; no lighting shadows or highlights. Show clothing, fur, scales and armor as broad grouped shapes, without individual fibers, plates, scales, engraving or texture. Keep the user's specified anatomy, equipment and camera. No cinematic lighting, smooth gradients, glossy highlights, dense particles, painterly rendering or highly detailed anime/chibi illustration. The 2x export density must not increase visual detail. Genuine alpha-transparent PNG, alpha 0 outside the subject. No background, floor, ground shadow, contact shadow, cast shadow, drop shadow, ambient occlusion, halo or painted checkerboard. Exactly one pose.
```

颜色数、像素格和母图尺寸都是提示目标，不作模型精确服从的保证。本地色板、缩放和滤镜只处理输出，不证明风格一致。按用户既有约定不另做审美检查、自动重生或八帧试画；发现明显偏离时保留原图、如实标注，不自行进入改图循环。

## 已交付的动画样本

时灵法师重绘样本见 [制作说明与 Godot 动图](../../../docs/animation/sprite/concepts/Chronomancer/simple_pixel_20261109/README.md)：58px 逻辑身体、2×资源、18色本体共用色板，42 张角色姿势与 6 张独立领域效果。后续参考其色块复杂度、固定标尺与动作关键姿势，不复制其身份，也不机械照搬每个动作帧数。重做已有角色使用 `revise_single_unit.py` 与 `styles/simple_pixel_v1.json`，先保存并核对当前版本备份；旧图集不经过该配置。
## 单姿势制作

Every generation request produces exactly ONE character pose, or ONE projectile/effect state. Never ask the image model for an animation strip, sequence, collage, panels or a sprite sheet.

## Prompt structure

```text
Image 1: STYLE ONLY, the bundled simple_pixel_reference.png (or the user's explicit replacement). Copy pixel construction and simplicity, not the mage, hood, outfit, staff, book or scenery.
Image 2 if supplied: canonical character identity reference. Keep species, anatomy, main outfit, weapons and palette; simplify any dense detail to Image 1's style.
Image 3 if both above are supplied: pose/layout reference. Use its coordinates and body scale, not its appearance. If no identity image is supplied, the pose guide is Image 2.
Subject: character, role and user-specified weapons/anatomy.
Pose: ONE precise instant of Action/frame index, including limb positions and weapon position.
Camera: fixed right-facing three-quarter side view; match canonical camera and physical body scale.
Composition: entire subject and effects visible with transparent margins. Do not zoom to fill the image.
Style: simple low-resolution 2D pixel sprite designed at {target_height}px logical body height. Large source image looks like a nearest-neighbor enlargement of that tiny sprite, not a pixel-filtered illustration. Large flat connected clusters, consistent square pixel steps, minimal facial marks, a few solid colors per main material, about 12–18 design colors (up to 24 for complex subjects), flat unlit color regions and selective dark boundaries, without lighting shadows or highlights. No individual fur strands, scales, engraving, microtexture, glossy shading, smooth gradients or dense glow haze. Japanese samurai/yokai cues stay simple and subordinate to the reference's visual complexity. 2x export density does not increase detail.
Output: PNG with genuine alpha transparency; alpha 0 outside the subject. No scenery, floor, ground shadow, contact shadow, cast shadow, drop shadow, ambient occlusion, halo, text, opaque background or painted checkerboard.
```

Set `transparent_background: true` in the actual tool call. Do not place `pixel art` in the negative prompt. Logical game canvas, body scale and root coordinates are deterministic export metadata, not guarantees of generated pixel positions. Preserve source masters for the final 2× C export. Do not request the model to bake sepia, gloom, hue rotation, bloom or sharpening; the local filter chain applies them consistently afterward.

Read [simple_pixel_style.md](#像素风格) first. `generate_prompt.py` returns `reference_images` with explicit roles: attach those files in that order to the actual image tool; writing their paths in the prompt does not attach them. View local inputs before using them. A proportion such as two head-heights tall never requests two anatomical heads; head count comes from the species brief.

For independent projectiles/VFX, use the style image only by default. Refer to the character in text for the main colors; do not attach the full caster as an identity reference unless the requested image includes that caster. Specify exactly one effect state, no character or companion, sparse hard-edged pixel clusters and a clearly identified emitter/impact center. This avoids inheriting a full character in an intended standalone effect.

## Action planning examples

- Idle: neutral → inhale → exhale; reuse a file or adjust duration for holds.
- Thrust: ready → anticipation → maximum thrust → recovery. Make the impact frame short.
- Parry/riposte: guard → contact → deflection → counterthrust → recovery.
- Run: alternating foot contacts and passing/airborne poses; keep game translation separate.
- Hit: recoil → maximum flinch → recovery.
- Death: stagger → buckle → fall → settled corpse; final hold and loop=false.
- Projectile: single independent object, consistent local center; code handles travel.

Choose a few essential keyframes first. Additional distinct poses require a concrete motion need; do not automatically generate eight frames, interpolate with optical flow, or redraw the whole action after a quality check. Use duration and planned reuse when suitable; a sparse keyframe sequence is not guaranteed to look smooth.

## Art direction

Samurai-inspired visual language applies to all classes: lamellar/lacquer accents, tied cords, Japanese clothing construction and restrained clan/yokai motifs as appropriate. Preserve the user's rapier, crossbow, blowpipe, claws or quadrupedal body. Use role-specific clothing rather than adding a katana or helmet to every character.

## Source layout and anchors

Ask for the same camera and relative body scale. A shared source canvas or textual coordinates alone do not prove the model complied. Record each actual source anchor explicitly. If source zoom changes, measure `source_pixel_ratio` from a stable anatomical segment or layout marker, never the changing full-pose bounds. Anchor assignment is coordinate annotation, not an aesthetic quality review. If it cannot be established reliably, report that limitation instead of promising jitter-free output.
