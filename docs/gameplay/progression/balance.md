<!-- doc-meta: kind=reference status=active -->
# 五人队养成验算

[逐人计算器](curves/index.html) ｜ [角色、建筑与装备](design.md)

## V2 区域护甲与敌人技能

沿用旧版百关记录，按各关结算后的等级、星级、技能、装备与该场站位独立重打一次。种子 96，原速，未用油剂。前 50 关赢 39 场，后 50 关赢 23 场。所有关卡均有敌人施放技能，共 1,855 次。当前版本的连续首通天数待重算。

第 100 关实测通关时，全员 Lv 100、三星、双技能 V、三槽紫装 +6，天赋均选第一项，医帐 IV。暗忍 (2,5)、禅心尊者 (0,3)、重卫 (2,2)、弓侍 (1,6)、术师 (1,0)。武器与护具均选第一款，牧师用治疗饰品，其余用攻速饰品。有效战斗 60.8 秒，存活 4 人。

## 接入纯治疗牧师前的首通记录

这组数据使用旧版英雄战斗规则，保留作对照。新档第 158 天首通第 100 关，主队 Lv 97～98。每天在线 2 小时，次日起每天领取 8 小时离线收益。前 157 天每天获胜 90～387 场，中位数 160 场。

[逐日战绩与首通曲线](curves/campaign.html)中，在线共 314.1 小时，其中挑战新关 8.1 小时、重刷旧关 271.5 小时、等待连战 34.5 小时。新关 100 胜 333 败，重刷 24715 胜 7 败，另有 145 场在下线时中断。

| 关卡 | 首通日 | 当天已在线 | 主队等级 |
| ---: | ---: | ---: | --- |
| 10 | 6 | 1 分 46 秒 | Lv 15～18 |
| 20 | 17 | 0 分 32 秒 | Lv 31～32 |
| 30 | 36 | 4 分 21 秒 | Lv 46～47 |
| 40 | 89 | 2 分 26 秒 | Lv 72～73 |
| 50 | 107 | 3 分 46 秒 | Lv 81 |
| 60 | 111 | 4 分 36 秒 | Lv 82～83 |
| 70 | 127 | 2 分 26 秒 | Lv 87～88 |
| 80 | 129 | 3 分 33 秒 | Lv 88～89 |
| 90 | 140 | 1 分 5 秒 | Lv 92 |
| 100 | 158 | 4 分 40 秒 | Lv 97～98 |

相邻两关首通间隔最长的是第 39 关（30 天）、第 24 关（18 天）、第 49 关（17 天）。

- 暗忍、执政官开局，依次招募重卫、弓侍、术师。首通后继续推关，失败换阵再试，仍失败则重刷已通关的原料关。每天轮换采集，优先留足突破资源。未用磨刀油、交易、活动和成就收益。
- 正式 PvE v2 原速，每秒 60 步。统计胜负、余弹、每波 0.5 秒收尾、波间 2 秒重整和连战 5 秒倒计时。当天未打完的场次不发奖。未扣除设备加载、读说明和手动操作时间。
- 仅在战斗输入相同且未触发随机选择时复用已算出的胜负与耗时。每次重刷分别结算经验和材料。结果仅代表上面的编队、站位和资源分配。

[逐关推演](../battle/enemies.html)对照了四种站位。后 50 关中，有 30 关在等级和装备不变时可以通过换位改变胜负。

## 哪种投入划算

| 从一星、空装备起算 | 每人金币 | 每人铁锭 | 每人兽皮 | 每人星尘 |
| --- | ---: | ---: | ---: | ---: |
| 四次突破（另需 4 枚秘银） | 39000 | 0 | 0 | 0 |
| 两个技能升满 | 119400 | 0 | 0 | 585 |
| 指定招募八份 | 28800 | 0 | 0 | 0 |
| 三槽紫装 +6 | 83700 | 2832 | 1416 | 472 |
| 合计 | 270900 | 2832 | 1416 | 1057 |

两层天赋另需 2 枚秘银，每个角色完整培养共需 6 枚。

五人合计 1354500 金，新招三人另付 4200 金。前 50 关首通 39000 金，后 50 关首通 60000 金。仅靠每小时 600 金，每天 10 小时，补足差额需要 209.95 天。按名单购买重复角色，每份省 1200 金。选同一名成员升三星，八份共省 9600 金，未计换批费用。

## 等级与技能为什么这样定

每人升满累计需要 1000000 经验。前 50 关首通共 26000 经验，后 50 关另给 6000 经验。首次通关后每小时 100 经验，受每日产出额度限制。每队当天重刷 w 胜时，累计经验为 floor(300 × w / (w + 60))。首通不计入 w。技能每阶固定提高端点差值的四分之一，后两阶涨价，给突破和装备留出选择空间。

![单体、群体伤害和有效治疗](curves/idle-reference.png)

## 自走棋原始参考

| 参考 | 可查到的数值 | 本作采用的部分 |
| --- | --- | --- |
| 《多多自走棋》常规升星 | 三个一星合成二星，三个二星合成三星，等价于累计 1／3／9 份。[官方玩法](https://ac.dragonest.com/en/gameIntroduction) | 采用同一份数曲线。永久名册中只提高生命和攻击，完整机制一星即可取得。 |
| 《云顶之弈》13.23 商店与经验 | 7 级每格出四费卡的概率为 10%，8 级为 18%；升 7／8／9／10 级分别需 36／48／80／84 经验。[官方版本说明](https://teamfighttactics.leagueoflegends.com/en-sg/news/game-updates/teamfight-tactics-patch-13-23-notes/) | 招募所扩容增加可见候选数，保留指定招募。 |
| 《多多自走棋》独角兽 | 治疗每 1.5 秒结算，单次最多三名友军、每人 25 点，持续 11 秒。[官方棋子页](https://ac.dragonest.com/zh-cn/charactor/detail/16eaba5e231) | 群疗单独规定目标数、每跳数值、时点；用实际补回的生命和单救对照。 |
| 《云顶之弈》10.19 装备 | 石像鬼石板甲按锁定持有者的敌人数提供双抗，每敌人各加 12；朔极之矛按普攻回复固定 5 法力。[官方版本说明](https://teamfighttactics.leagueoflegends.com/en-us/news/game-updates/teamfight-tactics-patch-10-19-notes/) | 同槽通过触发条件区分用途。开场能量改变第一次大招时间，持续普攻改变整场出手次数。 |

## 9.2 个体身份及存档契约

五职业存档外层保持 v17，内层现已升至 `five_class.version = 10`（9.2 阶段为 `five_class.version = 9`）。通用 v17 夹具仍覆盖没有五职业块的旧档，带职业块的 v8/v9 迁移与 v10 往返由 [身份专项](../../../tests/gameplay/test_member_identity.gd) 构造并验证。已有成员键、阵型和装备归属不重排，v8 的结算时钟与 v9 的 `member_serial` 不重置。旧份数不展开成新人。原始通用名册和竞速模板保持各自规则。

| 数据 | 使用的键 | 约束 |
|---|---|---|
| 名册、队伍、阵型、训练、守护、培养和装备归属 | member.id | 同一人全团只占一个出战位，多个同模板个体可同队 |
| 商店、图鉴、技能、职业变体 | Rules.template_id(member.id) | 25 个模板。禁止按姓名或立绘反查 |
| 成员战斗档案 | five.member_id 为个体，five.template_id 为来源模板 | five.id 兼容旧技能表，仍为模板。局内 p0 等编号仅在当场有效 |
| 序号 | five_class.member_serial | 独立于装备 serial。只增不减，达到上界拒绝分配 |

现有模板键作为历史个体键继续有效。新个体使用单调序号和不可变来源模板组成的键，调用方只经 FiveClassRules 解析。转职或改名不能重写此键。模板槽保留给招募预览，新增成员有独立槽位和培养字典。class_roster_ids() 返回模板，class_snapshot_ids() 另含新个体，snapshot().members 按个体键查询，catalog 只列模板。

报价调用 Rules.next_member_id(state, template_id)，空字符串表示不能分配。通过全部交易校验后才可调用 Rules.add_individual(state, template_id)。该方法沿用新人追赶规则并返回新键，不扣款、不消耗货位、不发信号。动作层负责一次性完成交易、sync_profiles() 和变更通知。名册上限 200，不改变两队出战上限。9.2.1 的三个招募动作已统一返回 member_id 和 template_id。商店预览使用 class_candidate_profile，档案仍按成员键读取。满员、无效模板、编号耗尽分别返回 five.roster_full、five.pool、five.identity_limit。

## 9.3 个体资质生成与存档

`five_class.version = 10` 为每位真实个体在 `five_class.members[uid]` 保存三项资质字段，外层 `SaveStore.CURRENT_VERSION` 维持 17：

| 字段 | 结构与约束 |
|---|---|
| `quality` | 整数 `0..4`（白／绿／蓝／紫／金），对应单条上限 `8 / 11 / 14 / 17 / 20`，未指定品质暂用白（`0`） |
| `aptitude` | 恰含 `hp`（体质）、`atk`（力量）、`def`（坚韧）三键；各自独立等概率整数 `1..cap(quality)`，无总和限制 |
| `aptitude_pending` | 平时 `{}`；待选态仅允许 `{kind, candidate, locks}`：`kind` 为 `"manual"` 或 `"promotion"`，`locks` 为普通数组（非 `PackedStringArray`）。`"manual"` 允许 `0..2` 个不重复合法键且锁值与当前相同；`"promotion"` 禁止上锁、要求 `quality >= 1` 且当前 `aptitude` 符合 `quality - 1` 上限 |

静态模块 `scripts/models/roster/hero_aptitude.gd`（无 `class_name`）提供 `cap(quality)`、`roll(quality, rng)` 与 `valid(quality, values)`。仅在真实个体 UID 落地后初始化（`fresh`、`add_individual`、`upgrade_legacy` 与旧档迁移）；`recruit_draft`、商店预览与竞速模板不抽值、不扰动全局随机流。旧档迁移（v8/v9 → v10）保留既有 `clock`、`member_serial`、UID、队伍与装备，并用存档 `seed` 与个体 UID 确定性初始化资质并忽略旧版中混入的未校验资质字段（缺 `seed` 回退为 `0`）。`Rules.profile()` 仅投影 `quality`、`aptitude_cap` 与当前 `aptitude` 副本，剔除 `aptitude_pending`，通过 HeroAttributes.panel 将三项资质各计入一次基础百分比。V2 读取该面板，待选值不参与计算。

## 9.4 经验结算与训练追赶

`scripts/models/roster/five_class_model.gd` 将 `grant_team_xp(team, amount)` 与 `_grant_xp(id, amount, target)` 中的数值规则抽出为三个纯计算静态函数，不改变原有 90%/95% 追赶目标、训练分成比例与余数精度，也不在成员循环内刷新全局快照：

| 纯函数 | 口径与约束 |
|---|---|
| `catchup_target_xp(roster, camp, training_level)` | 训练场未建（`training_level <= 0`）返回 `0`；否则以当前批结算前的全团最高等级 `leader` 快照计算目标总经验：`Rules.total_xp(maxi(1, floori(leader * ratio)))`，其中营火达到 `Lv 10` 取 `0.95`，否则取 `0.9` |
| `training_xp_share(remainder_units, amount, training_pct)` | 以百分之一经验整数单位累计 `kept + amount * training_pct`，返回 `{xp: floori(units / 100.0), remainder: units % 100}`；`amount <= 0` 或 `training_pct <= 0` 时不产出整点且原样保留非负余数 |
| `resolve_xp_grant(level, stored_xp, base_amount, target_xp)` | `current_xp = Rules.total_xp(level) + stored_xp`（已储经验计入差额），额外追赶经验 `extra = clampi(target_xp - current_xp - base_amount, 0, base_amount)`；超过目标仍领取完整 `base_amount`，`base_amount <= 0` 时返回全 `0` |

### 批次顺序与隔离边界

- `grant_team_xp(team, amount)` 仅接受 `team` 为 `0` 或 `1` 且 `amount > 0`；零/负经验或非法队伍编号直接返回，不改变经验与训练余数。
- 每批结算在入口处快照一次领队等级与 `target`；同批内先结算的成员升级不会抬高同批后续成员的追赶目标。`_credit_production` 按甲队、乙队各自成批调用，并在两队结算完毕后统一执行一次 `sync_profiles()`。
- 结算顺序为先本队出战成员（`party_of(team)`），再挂靠本队且不在 `state.party` 或 `state.party_b` 中的训练成员（`f.training`）；出战与训练严格互斥，禁止跨队领取。
- 训练余数按个体 UID 存入 `five_class.clock.bench[id]`（`0..99` 整数百分之一单位），小额多次结算与中途存档读档均不把小数当整点。
- 经验入账由 `Rules.add_xp()` 统一处理：达到当前上限（`mini(20 + 20 * breaks, hero_level_cap[fire - 1])`）时储存多余经验，达到 `Lv 100` 时剩余经验封顶为 `0`。结算过程不改动资质、品质与待选态。

### 实测计算示例

来自 `tests/gameplay/test_member_identity.gd`（545 项断言全部通过）：

- **追赶目标**：最高 `Lv 40` 时，营火 `Lv 9` 目标为 `Lv 36`（总经验 `30345`），营火 `Lv 10` 目标为 `Lv 38`（总经验 `33781`）。
- **训练分成**：余数 `40`、基础 `3`、比例 `65%` 时，`units = 40 + 3 × 65 = 235`，产出 `2` 整点、保留余数 `35`。
- **差额补齐**：目标 `Lv 10` 总经验下，距目标差 `150` 且基础 `100` 时，`extra = 50`、总入账 `150`（恰好抵目标）。
- **同模板分置与中途读档**：训练场 `Lv 3`（`65%`）、营火 `Lv 9`、领队 `Lv 40` 下，甲队出战个体连吃 4 次 `1` 经验各获 `1 + 1 = 2`（共 `+8`）；同模板挂靠甲队的训练个体经第 1 次后存余数 `65` 并经 `SaveStore` 往返，第 2 次产 `1`（含追赶 `+1`，余 `30`），第 3 次存余数 `95`（不进位），第 4 次产 `1`（含追赶 `+1`，余 `60`），4 次共 `+4`；随后追加一次 `10` 经验测试出战互斥时，该训练个体累计 `60 + 650 = 710`（再产 `7 + 7 = 14`，总计 `+18`、余 `10`），挂靠乙队的同模板个体始终 `+0`。

### 只读核实与跨组交接

- **营火与突破释放路径（动作层，未在本组改动）**：`scripts/models/actions/five_class_actions.gd` 中 `five_break` 在 `d.breaks += 1` 后调用 `Rules.add_xp(m, d, 0, int(s.camp))` 释放已储经验；`five_build` 升级 `"fire"` 时遍历 `s.roster`，仅对 `not model.member_expedition_locked(member.id)` 的成员调用 `Rules.add_xp(..., 0, int(s.camp))`，远征锁定中的成员不会在升级瞬间释放，需待下次结算或解锁动作。另当前 `data/five_class.json` 中 `camp_progression.hero_level_cap` 全为 `100`，营火等级暂不构成低于 `Lv 100` 的实际卡级上限。
- **新人追赶（只读检查，未改动招募）**：`scripts/models/roster/five_class_rules.gd` 的 `recruit_level()` 按全团最高等级的 `80%` 向下取整；`recruit_draft()` 以 `breaks = 0` 调用 `add_xp()`，因此例如领队 `Lv 100` 时新兵显示 `Lv 20`，并将至 `Lv 80` 的差额经验储存在 `progress.xp` 中待突破释放。

## 9.5 共享手札产出、训练场与追赶退场

本节记录 `five_class v11` 共享手札结算（He01）的数值配置、实测产率、天数换算假设及跨组交接事项。共用升级、曲线与迁移实现保持基线不变。

### 产出配置与公式

配置集中于 `data/five_class.json` 的 `income.handbooks`，可按后续平衡替换 `specialty_stages`、`hourly` 与比例：

| 字段 | 当前值 | 含义 |
| --- | --- | --- |
| `hourly` | `[500, 2500, 12500]` | 分段 `band 0 / 1 / 2` 的基准手札产率（训练场 `Lv 0`、双普通队合计，手札/有效小时） |
| `passive_pct` | `70` | 常驻部分占比；按历史最高主线进度 `state.unlocked` 对应分段与训练场等级计算，全旅团仅计一次，无需驻人 |
| `normal_team_pct` | `15` | 非空队伍派遣至普通关时的增量占比（按目标关所在分段计算） |
| `specialty_team_pct` | `40` | 非空队伍派遣至特产关时的增量占比（空队、未派遣均为 `0`） |
| `training_bonus_pct` | `5` | 训练场每级对**常驻部分**的加成百分比（`Lv 0` 为 `1.0×`，`Lv 10` 为 `1.5×`，不影响派遣增量） |
| `specialty_stages` | `[5]` | 每 5 关中第 5 关视为特产关 |
| `personal_hourly` | `[10, 45, 220]` | 每名上阵成员的个人自然经验/有效小时（按双队满编 10 人试算约占总经验 15%，不按每人发全团额度） |

- **有效时间与尾数**：`_credit_production()` 沿用 `_effective_seconds()` 的跨日、`fullHours = 10` 与超额 `slow = 25%` 边界（不改动通用经济规则）。生产尾数保存在 `f.handbook_fraction`，与个人时钟 `f.clock.xp`、满级溢出半点 `f.handbook_half` 分离；跨日分段与存档往返不丢量。
- **个人经验占比核算**：典型双队满编 10 人在 `band 2` 双普通下，个人自然经验合计 `220 × 10 = 2200`/有效小时，对比共享手札 `12500`/有效小时，占比为 `2200 / (12500 + 2200) = 14.97%`（约 15%）；`band 0 / 1` 在满编 10 人下分别为 `100 / 600 = 16.7%` 与 `450 / 2950 = 15.3%`。
- **首通与重刷契约**：`five_reward()` 与 `five_victory()` 均同时返回 `xp` 与 `handbooks` 两键。首通（含回程 `region >= REGIONS_PER_ACT`）直接发放表值一份到手札池（不乘人数，`xp = 0`）；重刷保留少量个人自然经验经 `Rules.grant_natural_xp()` 入账（`handbooks = 0`），仅 `Lv 100` 溢出按 50% 回流。预览不写状态；金币、木材、材料、掉落、成就与通知次数保持不变。
- **追赶与后备退场**：移除新人 80% 补级、90%/95% 追赶与后备分成；`Rules.recruit_level()` 返 `1`，`recruit_draft()` 与 `add_individual()` 均为 `Lv 1`、`0` 经验，已有成员不回退。`catchup_target_xp()`、`training_xp_share()`、`resolve_xp_grant()` 保留兼容签名但不再产出追赶或训练分成；旧 `f.training` 与 `f.clock.bench` 字段保持可读但不再生产。

### 实测产率与天数换算假设

来自 `tests/gameplay/test_member_identity.gd`（`579 checks, 0 failures`）的 `HANDBOOK_TABLE`：

| 场景（分段 / 训练场等级 / 派遣） | 常驻/有效小时 | 派遣增量/有效小时 | 合计/有效小时 | 折算 10h/日 | 1 人满级（100 万） | 5 人满级（500 万） | 10 人满级（1000 万） |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 前期 `band 0` / `Lv 0` / 双普通 | 350 | 75 + 75 | 500 | 5,000 | — | — | — |
| 中期 `band 1` / `Lv 0` / 双普通 | 1,750 | 375 + 375 | 2,500 | 25,000 | — | — | — |
| 后期 `band 2` / `Lv 0` / 空队或未派遣 | 8,750 | 0 | 8,750 | 87,500 | 11.4 天 | 57.1 天 | 114.3 天 |
| 后期 `band 2` / `Lv 0` / 双普通 | 8,750 | 1,875 + 1,875 | 12,500 | 125,000 | 8.0 天 | 40.0 天 | 80.0 天 |
| 后期 `band 2` / `Lv 0` / 混刷 | 8,750 | 1,875 + 5,000 | 15,625 | 156,250 | 6.4 天 | 32.0 天 | 64.0 天 |
| 后期 `band 2` / `Lv 0` / 双特产 | 8,750 | 5,000 + 5,000 | 18,750 | 187,500 | 5.3 天 | 26.7 天 | 53.3 天 |
| 后期 `band 2` / `Lv 10` / 双普通 | 13,125 | 1,875 + 1,875 | 16,875 | 168,750 | 5.9 天 | 29.6 天 | 59.3 天 |
| 后期 `band 2` / `Lv 10` / 双特产 | 13,125 | 5,000 + 5,000 | 23,125 | 231,250 | 4.3 天 | 21.6 天 | 43.2 天 |

> 上表天数仅按“已处于后期 `band 2`、每日固定 10 个满额有效小时（如 2h 在线 + 8h 离线）、全部手札集中投入且不计突破/金币/材料门槛与前期爬坡”的稳态口径折算；真实新档从头推进至全队满级需更久，不宣称 3～5 天毕业。超过 10h/日的部分受现有 `slow = 25%` 限制，每多 1 实际小时仅增 `0.25` 有效小时。

### 跨组依赖与交接事项

- **其他测试套件旧断言（需集成人统一对齐）**：`tests/test_runner.gd:3206` 仍断言重刷 `five_reward(2,1,false,day,1).xp == 4`；`tests/test_runner.gd:2999`、`tests/ui/expedition/test_growth_panels.gd:1214`、`tests/architecture/test_beginner_guide.gd:152` 调用 `grant_team_xp()`。
- **动作与界面接线（He02 / He04）**：`scripts/models/actions/five_class_actions.gd` 仍保留 `five_train` / `five_untrain`（由 He02 停动作）；`scripts/views/residence/five_class_panel.gd:885` 与 `scripts/services/save_validation/five_class.gd:108` 仍引用 `training_slots` / `training_pct`，因此 `data/five_class.json` 中保留这两组兼容字段未删。
