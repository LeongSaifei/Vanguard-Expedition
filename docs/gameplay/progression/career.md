<!-- doc-meta: kind=spec status=active -->
# 职业身份与转职

成员以 roster 的 id 区分。template_id 保留来源，base_class_id 终身固定。data/progression/careers.json 给出每个职业可选的两个占位分支键，后续内容沿用键，不按顺序或前缀推断归属。外观、资质和候选均独立于分支。品质索引从白到金为 0 至 4，蓝起允许延后选择。resolve_kit 仅解析 kits 中明确提供的技能和来源，正式内容待 R4 接入。

首次选支设置 has_specialized。下次自愿换支设置 free_respec_used。再换支使用 respec_cost，初值为 100 金币和 1 铁锭。分支已删除时由当前目录与持久身份判断强制重选，保留已用次数。每次成功递增 career_revision。调用方按 target_uid 取成员，传入 expected_revision 和 balances，提交前重新报价，在同一副本扣款并合并 changes。失败丢弃副本。common_nodes 以公共节点键映射最大等级，保留有效投入，其余每级退一点，余额从总额度扣除有效投入推导。

游戏读档时，名册职业与角色模板一致才补齐缺失的职业字段，已有分支、天赋和转职次数保留。独立转换器仍要求显式映射，旧战士和坦克未确认时返回 pending_class，未知模板返回 unknown_template。已确认身份的旧成员清空 paths 和旧天赋，符合品质且有可靠 legacy_branches 时免费指定，否则延后选择。新建成员使用 initial，禁止用它重置存量成员。

回归见 tests/test_career_rules.gd。
