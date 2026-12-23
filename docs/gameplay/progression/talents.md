<!-- doc-meta: kind=spec status=active -->
# 个人天赋

[天赋配置](../../../data/progression/talents.json) 定义技能解锁次序、各品质额度及层数限制。普攻初始可用，战技需要一破，被动需要二破并选择分支，绝技需要三破并选择分支。每个技能有独立点池。基础职业持有普攻与战技，分支持有被动与绝技。换支保留前两项投入，后两项全退。

每个技能有 a、b、c 三条路线，每条六层。各层依次需要突破 0、0、1、2、3、4 次，并满足技能条件。首层自由选择，之后只需点亮本路线紧邻的上一层。每节点只投一点。节点 ID 由所属职业或分支、技能和路线层数组成，如 mage.basic.a1、mage.a.passive.c6。实际效果读取 [技能记录](../../../data/progression/rogue_skills.json) 的 nodes，其他职业暂用 noop 占位。

## 点数推导

白至金的单池上限依次为 7、8、10、12、14。普攻在 [[level:10]] 与 [[level:20]] 各得一点。一至三破时普攻按 basic_points 表取值。战技、被动、绝技分别从 [[level:20]]、[[level:40]]、[[level:60]] 起算，每十级按 catch_up 表取白品质额度，品质上限差额按已走过的步数占全部步数的比例向下取整后追加。延后选支会补齐当前进度。四破时各池距上限差一点，普攻、战技、被动和绝技依次在 [[level:85]]、[[level:90]]、[[level:95]]、[[level:100]] 补满。

## 编辑和持久化

[规则](../../../scripts/models/roster/career/talent_rules.gd) 的 propose 按顺序接受编辑，如 {"id":"mage.basic.a1","rank":1}，零表示撤销。reset 接受技能键、common、branch 或 all。技能内同 group 形态互斥，替换或撤销后自动退还失效后继。免费编辑按池检查预算，失败时整批拒绝。确认时按 target_uid 与 expected_revision 重新报价，成功只递增一次 career_revision。

只保存 talent_ranks 的非零投入。旧版共用树迁移时清空投入，额度随成员进度重算。normalize 在副本中退还移除节点和孤立后继，拒绝非法等级、锁定、冲突与超支。project 返回 pools、节点、投入、总额和按 source 标记的效果列表。

专项回归见 [test_talents.gd](../../../tests/gameplay/test_talents.gd)。
