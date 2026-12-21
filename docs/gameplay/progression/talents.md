<!-- doc-meta: kind=spec status=active -->
# 个人天赋

[天赋配置](../../../data/progression/talents.json) 的 common 和 branch 是共享示例模板。职业与分支来自[职业目录](../../../data/progression/careers.json)。展开时用所属 ID 加点号和局部键生成稳定节点 ID，例如 mage.force0 与 mage.a.force0。新增公共节点时在 common 增加独立记录，指定 name、max_rank、requires、threshold、effect。requires 为空或同树局部键。职业目录的 common_nodes 由 CareerRules.catalog 展开填充，供转职保留合法公共投入。

## 编辑和持久化

[规则](../../../scripts/models/roster/career/talent_rules.gd) 接收含 level、breaks、quality 的成员副本。点数为等级除以 5 向下取整，再加突破次数和品质序号各自的两倍。白品质只累计额度，绿开放公共树，蓝分化后开放专属树，紫开放核心。两树共享余额，各自累计层级。重放从空树开始，前置至少投入一点，当前节点不参与自身门槛，循环依赖无法解锁。

propose 依次接收成员、编辑数组和含 target_uid、expected_revision 的上下文。每项如 {"id":"mage.force0","rank":2}，指定目标投入，零表示撤销。{"reset":"common"} 清公共树，branch 清专属树，all 清两树。独立互斥组 group 和替换槽 replace_slot 任一冲突就撤下原节点。每步重算可达性，自动撤下失效后继，超支或非法操作拒绝整个批次。成功返回 preview、removed_ranks、refund_points 和 changes。确认时按 UID 读取最新成员重新报价，整批只递增一次 career_revision。免费调整不修改旧战斗快照。

只持久化 talent_ranks 中非零等级。normalize 在读档副本中恢复 JSON 整数、退还已移除节点和不可达后继，发生退款才递增修订。编码错误、超过额度、品质不足或冲突拒绝写入。validate 供严格校验。转职先校验当前成员，再用职业报价清除专属投入，余额总由进度和保留投入推导。

project 返回节点、投入、总额、已用、可用和 effects。示例效果按 source 记录来源，value 是已乘等级的小数比例。extra_pct 进入对应 stat 的额外百分比，basic_amp 和 skill_amp 分别影响普攻和技能。替换槽目前仅演示互斥，正式技能引用与最终数值留到 R4。

专项回归见 [test_talents.gd](../../../tests/gameplay/test_talents.gd)。
