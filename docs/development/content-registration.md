<!-- doc-meta: kind=runbook status=active -->
# 游戏内容注册指南

[开发文档](README.md) · [文档首页](../README.md) · [术语词典](glossary.md) · [检查与验收](testing.md)

新增内容时，先确定玩家要在哪里遇见它。同一件「松木捆」在商铺可以购买，在物品卷可以查阅，两处按同一个物品 ID 读取玩法定义。第十一关在同一关卡记录选择敌人、棋盘和画面，三种内容由共享素材库提供。下表可用于定位首次改动。

| 要新增的内容 | 首先编辑 | 关联键 |
| --- | --- | --- |
| 功绩阁成就 | [game_balance.json](../../data/game_balance.json) 的 `achievements` | 成就 `id` |
| 图鉴条目 | 对应角色、邻里、物品、地域或岁时记录，见下文 | 外观 ID、NPC ID 或物品卷条目 ID |
| 行囊／商铺物品 | [bag_shop.json](../../data/bag_shop.json) 的 `items` | 物品 `id`，使用行为另用 `use_kind` |
| 可招募角色 | [角色表](../../data/characters.json)、[game_balance.json](../../data/game_balance.json) | 外观 `visual_id`，职业原型 `heroes[].id` |
| 远征魔物 | [角色表](../../data/characters.json)登记资料，[战役配置](../../data/expedition/campaign.json)的区域阵容与[波次库](../../data/expedition/waves.json)安排出场 | 战斗 `class_id` → 区域外观 ID |
| 远征战利品 | [掉落配置](../../data/expedition/drops.json)关联视觉 ID 与[物品记录](../../data/bag_shop.json)，数值和外观表见[专题](../gameplay/EXPEDITION_DROPS.md) | 魔物视觉 ID → 物品 `id` / `icon_id` |
| 远征功能物品 | 物品记录、`item_effects.json` 的 `supply` 效果与[预备规则](../../scripts/models/expedition/expedition_supplies.gd)；现行接口见[专题](../gameplay/EXPEDITION_DROPS.md#8-三种功能物品现行规则) | 物品 `id`、队伍索引、稳定关卡 ID、商铺类别、节庆 ID |
| 正式远征关卡 | [逐关文件](../../data/expedition/stages/) | 全局关卡 `stage_NNN`、布局 ID |
| 战场美术／远征舆图地标 | [关卡外观字段](../../data/expedition/stages/stage_011.json)／[地标编译器](../../tools/icons/build_expedition_landmarks.py) | 关卡 ID → 主题 ID／地标键 |
| 营地邻里、信物、锻件 | [camp_npcs.json](../../data/camp_npcs.json)、[forge_workshop.json](../../data/forge_workshop.json) | NPC ID、信物 ID、锻件种类 ID |

## 1. 成就 · 凑齐一桌麻将

在 `achievements` 搜索 `first_party`。该行的 `name` 和 `desc` 供功绩阁显示，`stage: 1` 指向成就分组，`kind: "roster"`、`goal: 4` 表示招募到四名成员，`reward: {"wood": 40}` 定义可领取的奖励。

1. 加一行独立的成就 ID，填名称、说明、已有分组、条件和奖励。按[进度指标目录](../../data/progress_metrics.json)选择已有指标即可由面板自动列出。新增分组还涉及 `achievement_stages` 和[成就分组契约](../../scripts/contracts/achievement_contract.gd)。
2. 新增条件先声明进度指标，再在模型注册相应的处理器。计数与收集类指标使用 `kind`，布尔条件使用 `test`，收集类由图鉴的进度提供者计算。三类都经 `_entry_progress()` 供解锁判定与面板共用。[判定实现](../../scripts/models/achievements.gd)
3. **另行登记徽章**。专属徽章在 `DESIGNS`、`ARTWORK` 中以同一成就 ID 绑定设计和图片。未配置专属图时会使用默认徽章。已发布 ID 还用于解锁与领取记录，改名时只改显示名。[徽章绑定](../../scripts/views/codex/achievement_badge.gd)

## 2. 图鉴 · 缝尸屠夫

“缝尸屠夫”的正式名、族群、招式、效果、布阵对策和图鉴故事都位于 [角色记录](../../data/characters.json) 的 `Monsters/Undead/Abomination`。雪岭区域通过这个 ID 引用外观。魔物卷从实际波次推导出没地点。

当养成职业或波次模板的攻击形态与造型不一致时，在角色记录中用 `expedition_class` 指定远征攻击类型（近战 `tank` 或 `warrior`，远程 `archer` 或 `mage`）。布阵、图鉴和正式战斗按稳定造型 ID 读取，旧档缺少造型时使用职业默认造型。[普攻动作表](../../data/expedition/basic_attacks.json)为每个角色和魔物登记实战动作顺序与接触帧。会发射投掷物的造型还需在[投掷物配置](../../data/expedition/projectile_art.json)登记飞行、命中和适用的动作变体，按[战斗表现规范](../gameplay/battle/integration.md#远程攻击的飞行物与落点)验证。

居所和招贤馆从成员所绑定的职业读取正式职业名。通用职业模板维护默认形象、属性、成长、招式和专属材料。已存档的誓卫按外观 ID 保留身份并归入重卫，早期未记录外观的旧祈师槽位由存档迁移补回当时的持剑形象。

### 图鉴如何收录

| 分卷 | 条目从哪里来 | 新增时还要登记什么 |
| --- | --- | --- |
| 人物卷 | 职业默认外观和招募外观池合并去重 | 按同一 `Humans/…` 键补角色资料。仅加入动画目录不会进入这份玩法名册。[人物来源](../../scripts/models/game_data.gd) |
| 魔物卷 | 各关波次实际解析到的魔物外观 | 按 `Monsters/…` 键补详情。出没关卡由战役推导，无需逐张卡登记。[出没解析](../../scripts/models/codex/codex.gd) |
| 邻里卷 | 营地邻里目录 | 用 NPC ID 编辑邻里资料，可选配关联信物。卷内状态由营地数据生成。[邻里目录](../../scripts/models/neighbors/camp_npcs.gd) |
| 物品卷 | `CodexItemCatalog.CATALOG` 合并商品、资材和锻件 | 普通物品自动收录；来源、短说明、跳转与展示顺序在商品表维护。锻件另有卷内 ID。[物品卷目录](../../scripts/models/codex/codex_item_catalog.gd) |
| 地志卷 | 战役地域 | 维护战役名称、地域资料及正式关卡。按地域 ID 收录。 |
| 历书卷 | 历书目录按时令、节日等数据构造条目 | 改对应时历来源或目录定义，并核对 `resolve_entries()` 如何读取历书记录、生成发现状态。[历书卷目录](../../scripts/models/codex/codex_almanac_catalog.gd) |

收集里程碑和功绩在 [玩法平衡表](../../data/game_balance.json) 维护各自的目标和奖励。两者可引用[进度指标目录](../../data/progress_metrics.json)中的收集指标，并各自保留领奖记录。

## 3. 行囊与商铺物品 · 松木捆

以 `timber_bundle` 搜索下列文件，可以从购买一直追到使用和图鉴。

| 改动位置 | 示例与新增步骤 |
| --- | --- |
| [商品／物品定义](../../data/bag_shop.json) | 在 `items` 登记 ID、分类、稀有度、营火门槛、上架方式、买卖基价、按钮文字和 `use_kind`。本例为常备补给，买卖基价分别为 56 和 22。 |
| [物品记录](../../data/bag_shop.json) | 正式名、描述、获取条件和图鉴资料在同一条物品记录。Glossary 和图鉴读取这条记录。 |
| [物品使用](../../scripts/models/workshop/bag_item_use.gd) | `open_wood` 处理拆封、木材入账和反馈。复用已有行为可直接填对应键及 `effect_args`。新行为先在物品效果目录声明参数和文案变量，再接入执行与适用条件。 |
| [物品卷目录](../../scripts/models/codex/codex_item_catalog.gd) | 自动收录商品表，沿用分类、稀有度、价格、门槛和图标。商品行的 `codex_source`、`codex_short`、`codex_jump`、`codex_order` 分别控制卷内来源、短说明、跳转和顺序。 |
| [物品图标登记](../../assets/icons/README.md) | 本例使用 `items/timber_bundle`。独立物品图和图集切片均可在内容编辑器选择。 |

[术语检查](../../tools/check_glossary.py)核对物品 ID、唯一的正式名和玩法表。可以直接使用本地编辑器完成上述登记。

### 使用本地内容编辑器

在 `tools/content_editor/` 双击 [Start-Content-Editor.command](../../tools/content_editor/Start-Content-Editor.command)（macOS）或 [Start-Content-Editor.cmd](../../tools/content_editor/Start-Content-Editor.cmd)（Windows）。使用 Python 3.9 或更新版本。也可以在根目录运行 `python3 tools/content_editor/server.py`。浏览器会自动打开 `http://127.0.0.1:8765/`，再次打开同一工作树的启动入口会打开现有页面。关闭最后一个编辑器标签页后，服务约 12 秒后自动退出。刷新和切换标签页期间，服务继续运行。浏览器意外退出时，服务会在心跳超时后退出。也可以关闭启动终端立即停止服务。使用 `--no-browser` 时，请在两分钟内打开终端显示的网址。若端口被其他工作树或程序占用，可用 `--port` 指定端口。

左栏选择内容模块，中栏按名称、ID 或文字搜索，可再按分组过滤。右侧编辑条目，底部可查看差异、写入和验证，文件与引用可按需展开。页面顶栏显示正在编辑的工作树路径。保存写入该工作树，已打开的游戏重启后读取新内容。

工作台用随仓库分发的 Bootstrap 5.3 样式，各模块按需加载，列表按页渲染。修改工作树中的源文件后，可点「重新载入」更新当前内容。

- **远征关卡**页支持按地域和 ID 查找。选择棋盘后可选兼容波次，调整敌人、出生格、主题、天气和舆图地标。共用波次列出受影响的关卡。复制波次可为本关另做部署。Godot 用实际部署规则验证并生成实景。
- **人物**页按职业查找角色，可改人物详录、图鉴故事与招募职业池。六位职业默认外观还可编辑职业基础属性、成长和招式名；这些字段影响使用该职业的所有成员。人物与魔物的正式名可直接修改，保存会更新角色表。职业名由术语表独立维护。动画预览直接读取该外观的 Godot 帧资源，可切换动作或暂停。
- **魔物**页列出魔物实际出现的关卡，可直接打开关卡编辑器。替换一个地域的职业席位或首领时，所有使用该席位的波次一起更新；独立波次也按实际使用的席位计算。可在写入前核对地域、旧魔物和新魔物。
- **营地邻里**页可改入住门槛、分时段作息、资料与个人对白。先选文案用途，再选情境，能编辑问候、赠礼、托付、同乐和场所互动等已有文本。按人物配对的闲谈可改双方共用的话题及当前人物的回应。节庆对白在「节庆」页与历法和仪式一同编辑。其他共用对白可按天气、营地消息、叫醒、互动模板等用途筛选。带参数的模板可试填预览，保存会校验原有参数。对白只表达关系变化，情谊点数和增减量留给玩家探索。
- 三类条目均支持“运行验证”，通过游戏实际的读取接口核对当前人物的职业与收录、当前魔物的出场关卡，或当前邻里的赠礼回应与入住门槛。实现见[人物、魔物和邻里模块](../../tools/content_editor/people.py)。
- **功绩阁**页可按已有条件新建功绩，也可编辑目标、分组和奖励。收集进度奖励也在这里维护。
- **图鉴**页按卷搜索。商品、人物、魔物和邻里条目可打开对应编辑页。岁时卷可编辑天象、季候天气和节气正文。节庆的图鉴正文在「节庆」页。四类正文按岁时卷条目 ID 一起保存到 `data/copy/labels/almanac_ui.json`，历书提示和节庆说明在各自记录维护。节气名用于存档的发现记录，因此图鉴编辑页保留原名作为索引。
- **术语**页编辑职业、资材、页面名、地域、信物、邻里名字与称号等。编辑器写回词条所属的公共术语或实体记录。职业名称和默认角色正式名是不同的词条。物品正式名在“物品术语”页。
- 功绩阁、图鉴、术语和共用对白均可在保存后点“运行验证”。Godot 会核对功绩目录、图鉴收录以及游戏实际读取的术语与对白。角色改名另会核对角色记录和游戏名表。
- **物品**页可编辑商品和新建补给。已有木材、材料和营地产出效果可直接选用。图标选择器支持已登记的独立图片和图集切片。
- 在[物品效果目录](../../data/item_effects.json)登记效果的实现 ID、适用对象、参数和文案变量。木材与材料补给可覆盖单件的产出，说明用 `{amount}` 获取实际计算值。行囊、商铺和图鉴共用该计算。复用已有功绩条件或补给操作时编辑参数即可。需要新的状态、触发时机或行为时，在任务书中说明，交给 AI 补模型和回归。
- **文案**页可搜索和编辑 `data/copy/` 中的中文文案和模板，试填参数并查看预览。可从「插入术语或资材图标」按名称或 ID 选词，在光标位置插入 `[[term:RESOURCES/gold]]` 这样的引用，也可插入 `[[icon:gold]]` 预览现有资材图标。操作指南、物品说明和已接入的费用、库存与奖励正文支持图文混排。普通标签会显示资材名。词条详情的「查找直接引用」会列出引用该 ID 的文案。**物品术语**页编辑正式名并可跳回对应物品。专属剧情和其他玩法表暂沿用各自来源。
- 在任何可编辑条目中填写「交给 AI 完善」。可只填写名称和意图，也可按条目勾选制作演示视频。物品图标和功绩徽章可以选择「让 AI 生成并注册」。切换条目会把本轮修改纳入同一次交付。
- 点击右下角 **AI** 保存并直接下载 Markdown。有效数据写入游戏配置，游戏重新加载后生效。待补全项保存在当前工作树的 `.local/content-editor/ai_tasks.json`。任务书列出字段前后值、源文件、校验问题、补图要求和制作脚本。把文件交给能访问项目的 AI。正式名变化会同时刷新 Markdown 术语表。
- 图标任务附目标 ID、路径、尺寸和绑定。AI 放入透明的 `32×32` 物品图标，运行 `python3 tools/icons/build_icon_index.py` 并绑定正式 ID。等待期间显示现用图标或默认图。重载编辑器即可检查素材。
- 保存前用「查看变更」审核逐文件差异。网页预览、保存和 AI 交付共用[发布校验](../../tools/content_editor/publication.py)。保存关卡时还会比较编辑前后的波次、棋盘、美术和地标等依赖。共享依赖变更会拦截写入并保留草稿。先查看差异，在最新配置上应用仍需要的修改。
- 已保存的物品可点“运行验证”。它启动独立 Godot 进程，检查图鉴与图标、常备商品购买、临时存档往返及支持的补给使用效果。可用 `GODOT_BIN` 指定 Godot 可执行文件。在新检出的工作树先按[检查与验收](testing.md)完成 Godot 导入。

## 4. 可招募角色 · 重卫

`knight` 是职业原型，`Humans/Knight/Bulwark` 是重卫外观。前者关联成长、编队费用和专精，后者关联正式名、动画和人物资料。同一职业可从外观池中招到不同形象。

1. **接入新外观**。按[素材规范](../animation/assets.md)准备 `Humans/<角色>` 对应的动画资源。可对照[重卫动画](../../assets/characters/Humans/Bulwark/sprite_frames.tres)。正式名在[角色表](../../data/characters.json)维护，运行 [角色表校验](../../tools/check_characters.py) 验证角色表。完整图集目录由 [generate_gallery_catalog.gd](../../tools/sprite_cleanup/generate_gallery_catalog.gd) 从现有动画生成。默认动画目录和完整展示目录的选择见 [CharacterLibrary](../../scripts/views/shared/characters/character_library.gd)。
2. **加入招募**。在角色表中为新人物登记 `name`、`job`、`profile.skill_name` 和 `profile.story`。人物条目的图鉴资料使用招式名与故事。六个职业的招募名单由该字段生成。职业默认角色仍由 `heroes[].visual_id` 引用。
3. **新增职业时**，另查 `heroes`、`specs`、`hero_cost` 及有前置条件时的 `unlocks`，同步词典职业、材料关系与战斗职业映射。由 [hero_class_id()](../../scripts/models/expedition/expedition.gd) 可追到战斗映射器。验收时分开确认能招到该形象，以及出战后使用了预期职业。

## 5. 远征魔物 · 潜沼鼠

潜沼鼠的外观 ID 是 `Monsters/Swamp/Infiltrator`。在[战役配置](../../data/expedition/campaign.json)中，第一区域的 `region_enemy_visuals[0].warrior` 指向它。第一关的战士席位在[波次库](../../data/expedition/waves.json)指定出生格、基础生命、攻击和护甲。开战时按形象读取魔物记录的 expedition_combat，取得射程、攻速、移速、技能与冷却。

- **加一款魔物形象**：按角色素材流程接入 `Monsters/<魔物>` 的动画和正式名，再在目标区域的 `region_enemy_visuals` 绑定已有战斗职业。全局默认映射在 `enemy_visuals`。改变区域映射会影响该区域使用此职业的普通敌人。[外观选择](../../scripts/models/expedition/expedition.gd)
- **加敌人或换首领**：改变出场数量、位置或强度，编辑波次库中对应模板的 `waves[].enemies[]`。首领需由波次标记 `boss`，并由对应区域的 `boss_visuals` 选择形象。若确需新增战斗职业，还要扩展战斗内核支持的 `class_id` 和行为。[波次与出场校验](../../scripts/models/expedition/expedition_catalog.gd)
- **补图鉴**：按外观 ID 编辑招式、图鉴故事和需要的补充短文。魔物卷从波次推导名单与出没地点。素材库能预览、实际战斗能遇到、图鉴显示资料是三个独立的检查点。
- **配战利品**：普通魔物在 [drops.json](../../data/expedition/drops.json) 的 `normal_enemies` 以视觉 ID 登记 `exclusive`、`trace`、`relic` 三件独立掉落；首领在 `bosses` 登记 `souvenir`、`rumor`、`treasure`。运行时按每个敌方出场序号分别判定，不按视觉 ID 去重；普通遗留数量为 10–20，普通与首领秘藏概率均为 1%。区域共享物品在 `regional.regions` 按区域登记材料、精细物件、区域珍藏，权重为 7500／2000／500，每场胜利只有一次 20% 入池判定，整关有效概率为 15%／4%／1%，最多入账一件且不随敌人数量叠加。物品定义、外观与价格仍在 `bag_shop.json`，图标按物品自己的 `icon_id` 读取。新增后用 `ExpeditionDrops.validate()` 和 `tests/gameplay/test_expedition_drops.gd` 核对三层覆盖、区域过滤、独立多掉、概率数量、实际入账、寄售和物品卷；完整表见[远征战利品与功能物品](../gameplay/EXPEDITION_DROPS.md)。

## 6. 正式远征关卡 · 第十一关

每关有独立文件，现有 100 关在 [data/expedition/stages/](../../data/expedition/stages/)。独立战斗测试用例在 [data/pve/levels/](../../data/pve/levels/)。游戏和网页验证共用关卡解析器，按地域、关位与稳定的 `stage_###` 读取正式记录。当前按每地域五个关位编排。增加关位或改变顺序属于战役结构改动，需一并核对关卡解析、解锁与奖励、舆图和旧档。存档继续使用原 ID。

[第十一关](../../data/expedition/stages/stage_011.json) 记录地域、关位、解锁规则、结算规则、棋盘、波次、外观和舆图地标。它使用 `layout_moated_islet`、`wave_slot_1`、神社主题与黄昏光照。

| 内容 | 配置入口 |
| --- | --- |
| 棋盘几何和部署区 | [棋盘库](../../data/expedition/layouts.json) 的 `maps`。在关卡的 `board` 引用 ID。 |
| 敌人、数值、出生格 | [波次库](../../data/expedition/waves.json)。在关卡的 `waves` 引用 ID，波次的 `boards` 列出兼容棋盘。出生格不兼容时可为本关复制一套波次，调整后由 Godot 校验。 |
| 解锁与奖励 | `unlock` 选择对应关位规则，`reward` 指向按地域结算的规则。区域基数和倍率在[战役配置](../../data/expedition/campaign.json)。 |

## 7. 关卡美术与舆图

在关卡文件的 `art` 选择[主题](../../data/map_art/themes.json)，可覆盖光照、天气和雾量。复用布景从[布景库](../../data/map_art/scene_expansion.json)选择。舆图上用 `landmark` 引用[地标索引](../../assets/icons/expedition/landmarks/landmarks.json)的 ID。新增地标素材后用[地标编译器](../../tools/icons/build_expedition_landmarks.py)更新索引。旧的美术分配表用于独立测试场景。

## 8. 营地邻里与信物 · 铃子的算盘

用 `innkeeper_osuzu` 定位 [camp_npcs.json](../../data/camp_npcs.json) 中的邻里，再查 `keepsakes` 的 `ks_innkeeper_osuzu`。信物通过 `npc_id: "innkeeper_osuzu"` 绑定赠予者，正式名「木算盘」在信物自己的记录中。

- 在 `neighbors` 新建邻里记录。姓名、头衔、性格、作息、问候、个人小游戏与对白都属于这条记录。场所共用对白和双人闲谈继续由共享表维护。Glossary 与邻里卷读取同一份数据。
- `group` 使用固定的分组 ID。共用问候、叫醒对白、送行御守和节庆对白按这个 ID 选择。界面和编辑器显示 [邻里分组术语](glossary.md#8-营地邻里与远征地域) 中的名称。改显示名时在 `data/terms.json` 修改 `NPC_GROUP_NAMES`。
- 信物按需在 `keepsakes` 定义，并用 `npc_id` 关联有效的邻里。
- 面向玩家的对白、物品说明和提示遵守[情谊保密规则](glossary.md)。用反应、关系称号表达变化，具体点数、增减量和倍率只供内部逻辑使用。

## 9. 锻件 · 铁壁铭

在 [forge_workshop.json](../../data/forge_workshop.json) 的 `inscriptions` 查 `ironwall`。同一条定义包括正式名、说明、材料和各阶效果。Glossary 自动读取名称。新增铭刻时检查现有锻造坊能否处理配置的效果。

图鉴从这条锻造坊定义读取来源与短说明，并用种类 ID 自动派生卷内 ID 与图标 ID。例如 `ironwall` 对应 `ins_ironwall`，无需再登记图鉴条目。

## 10. 节庆与营地事件 · 花见

[节庆记录](../../data/occasions.json) 的 `hanami` 包含游戏内外历法、祝福、仪式、奖品 ID、邻里共用对白和线索。网页「节庆」页只维护一个名称字段 `name`。历书、营地徽标、通知和图鉴统一读取现名，物品、功绩和通用提示通过 `[[term:OCCASIONS/hanami]]` 这类标记引用。祝福里的 `short` 是效果摘要。新增专属营地布景时，按现有绘制逻辑验证演出。

## 核对与验收

- 对照本文示例，可用 `rg -n 'timber_bundle' data scripts tests` 找出定义、引用、图鉴读取入口和测试。关卡按 `stage_011`、`layout_moated_islet`、`art_shrine` 三个键分别查找，才能看到共享范围。
- 数据与文案改动运行 `python3 tools/check_glossary.py --docs` 和项目对应回归。修改角色记录后运行 `python3 tools/check_characters.py` 核对角色表与素材。编辑器或注册接口改动运行 `python3 -m unittest discover -s tools/content_editor`。素材及路径改动按[素材规范](../animation/assets.md)依次做布局检查、Godot 导入与全量回归。舆图另有 [check_expedition_art.py](../../tools/check_expedition_art.py) 检查地标数量、索引与图集。
- 用隔离存档实际走一次目标流程，例如购买 → 拆封 → 查看物品卷，或舆图选关 → 开战遇敌 → 查看魔物出没记录。命令与存档隔离方式见[检查与验收](testing.md)。
