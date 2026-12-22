<!-- doc-meta: kind=reference status=active -->
# 装备配方与标准核价

[养成设计](design.md)的旧款式计算仍供兼容调用。新配方通过 [GearRecipes](../../../scripts/models/workshop/gear_recipes.gd) 单次报价。测试入口为 [test_gear_recipes.gd](../../../tests/gameplay/test_gear_recipes.gd)。

## 价格版本 2

[价格表](../../../data/progression/gear_prices.json)的数组按白、绿、蓝、紫、金排列。蓝装基础打造费从 100 调至 80 金币，未强化蓝装分解返还 72 金币，已有装备同样按现价核算。单件从 +0 强化到 +10 的金币依次为 3000、4500、6000、12000、36000。材料单位按武器铁锭、防具兽皮、饰品星尘分别乘 6、3、1。强化进度 r 的累计金币和单位分别取上整，公式为满额乘以 `(r⁴ + 20r) / 10200`。每次收费为相邻累计值之差。旧金装保留强化等级，不补扣价差。按现价核算，+10 金装的分解金币由 21780 变为 32580。

[EquipmentRules](../../../scripts/models/roster/equipment_rules.gd) 的 `standard_cost(slot, q, rank)` 合并基础价和累计强化价，金装也可核价。分解将每件每项标准成本乘九成后向上取整，再按数量加总。例如两件未强化紫武器共退 44 铁锭。附魔、精炼、改系均不退费，赠装按同表处理，历史实付仅供转换对账。

## 团队图纸与兑换

[图纸表](../../../data/progression/gear_blueprints.json)用六个系列与三个阶级的笛卡尔积定义十八个永久权限。键为系列 ID、下划线和阶级 ID，例如 `normal_normal` 是普攻系普通图纸。存档 `five_class.progression.blueprints` 只记录已掌握的键，值为 true。首次普通图纸自动免费，成功时同时写入 `five_class.progression.free_used`。紫阶和金阶互相独立，均不消耗首免。首通材料由奖励入口另发。

| 阶级 | 品质 | 暂定制图成本 | 允许操作 |
| --- | --- | --- | --- |
| normal | 白绿蓝 | 6 铁锭、3 兽皮、1 星尘 | 打造、改系 |
| purple | 紫 | 10 紫材 | 打造、改系 |
| gold | 金 | 1 金材 | 改系 |

改系只写入系列，按原件品质每次消耗 1、1、2、3、5 紫材。金材单向兑换紫材暂按 1 换 10。快捷兑换扣除未掌握金阶图纸所需的预留量，手动兑换动用预留时返回 `changes.warn`。余额、容量及确认由交易层重验。

## 接口

`plan_recipe(request, context)` 接收 action、choice_id（目标系列）、expected_revision 及动作参数。learn 传 tier，craft 传 slot、q 和武器 job，exchange 传 count 或 quick。change、enhance、refund 使用调用方按 target_uid 解析的权威 item。上下文提供 equipment、revision、unlocked、jobs 与可选的有效 series 数组。主线解锁只限制制图、打造、改系和兑换。

报价返回 ok、reason、revision、cost、gain、changes。资源按稳定 ID 分列并省略零值。执行方负责核对原件、占用、余额、容量和报价，统一落账及发放 UID。批量分解按单件 gain 汇总。
