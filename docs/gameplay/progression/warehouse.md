<!-- doc-meta: kind=reference status=active -->
# 装备仓库与批量结算

[仓库模型](../../../scripts/models/workshop/warehouse/gear_warehouse.gd)提供只读分页、报价和收货计划。[交易入口](../../../scripts/models/actions/progression_transactions.gd)重验版本、余额与容量，在副本上提交，成功后统一通知一次。回归见 [test_warehouse.gd](../../../tests/gameplay/test_warehouse.gd)。

## 金装委托交付

[挂机设置](idle.md)中的委托使用 v20 角色域可选字段 five_class.gold_order。旧档无此字段时按未使用处理，次数依据已首通关卡计算。used 是已成功交付次数，slot 为空表示无待交付订单，job 只在委托武器时记录。存档校验同时检查已交付和预留次数。收货计划只在入库或暂存成功时标记 fulfilled，仓库提交时在同一副本中核销。抽取失败、容量阻塞和预览均不核销。

## 查询和保护

未穿戴件上限 600。每页 30 件，页码从 0 开始，先按品质、再按强化、最后按入库 UID 的数值降序。页码越界时取最近一页。空仓返回页码 0、总页数 0。筛选条件取交集，省略即不限。

| 字段 | 含义 |
| --- | --- |
| q、slot、series、job | 品质、部位、系列、武器职业精确匹配 |
| usable_job | 穿戴查询传入成员职业，同时保留共用防具与饰品 |
| affix、locked | 附魔种类（空字符串为未附魔）、锁定布尔值 |

每行 eligible 表示允许批量分解。已穿戴件不进列表。强化、附魔、待选择的附魔候选、锁定及当前证书占用均阻止批量分解。执行时重新检查，重复 UID 或任一不合格会拒绝整批。回收遵循[单件核价](gear-recipes.md)，先逐资源取整，再汇总。

## 落盘与领取

five_class.progression.warehouse 缺省为五个自动分解开关全关和空批次。auto 按白、绿、蓝、紫、金排列。batches 以部位、职业、系列、品质用冒号连接作为键。有附魔时键追加词条类型和基点值，批次另存 affix。基础字段为 slot、job、series、q、count，合计最多 4032 件（单队七天最多产生 2016 件）。读取时检查键值一致、数量和类型，恢复 JSON 整数。暂存不分配 UID，领取时按 serial 递增分配，无法穿戴或培养暂存件。

| 动作 | 参数 |
| --- | --- |
| auto_salvage | q、enabled，蓝及以上可选 mode，开启金色另传 confirm_gold 为 true |
| claim_batch | batch_id、count，仓位不足整批拒绝 |
| salvage_batch | batch_id、count，直接回收，不消耗 UID |
| salvage | uids，非空且不重复 |

挂机掉落的附魔概率按 stage_drops.json 的 affix_percent 配置，白绿为零，蓝紫金分别为 20%、60%、100%。直接从普通附魔的完整候选池等概率抽一条，入仓和领取暂存时不再抽取。打造和赠装不参与。

自动分解按品质独立设置。关闭存 false，旧档的 true 仅分解无附魔件。蓝及以上可在 enabled 为 true 时指定 mode，below_max 分解除该品质该词条满值以外的全部新掉落，all 则不保留满值。手动批量分解的保护规则保持不变。

所有动作带 expected_revision。内部收货入口 receive_loot 接收初始件数组，每件包含 slot、job、series、q，可带有效 affix。只有 online 和 offline 挂机来源先自动分解，其余来源跳过开关。试行规则为自动分解任一资源将溢出时把该件转暂存，其他件继续单独检查。普通入库满仓也转暂存。暂存无法继续容纳时以 paused 计数，结算方据此提示暂停新增装备，其他收益继续。plan.receipt 记录五档生成量 quality、已入库 stored、已暂存 held、自动分解数 salvaged、收益 auto_gain 与暂停数 paused。
