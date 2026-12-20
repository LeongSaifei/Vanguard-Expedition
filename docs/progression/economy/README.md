<!-- doc-meta: kind=index status=active -->
# 远征旅团 · 养成改版经济对接

本轮合入 main 的 8633735d4，前六篇保留原基线 24c5b8727。分支 codex/progression-economy-v2 供联调，按五职业正式模式实现。请用独立测试档。旧模式未切换。分工为认领建议，尚待组内确认。

| 阅读顺序 | 用途 |
| --- | --- |
| [01 分工与接口](01-养成改版分工与接口对接.md) | 先看哪些文件需要一起改 |
| [02 现行审计](02-现行经济系统审计报告.md) | 区分旧版实测和新版掉落 |
| [03 资源规则](03-新版资源经济设计.md) | 复核时间、存档、材料和商品 |
| [04 防套利](04-转料汇率与防套利设计.md) | 排查转料、寄售、礼包和分解 |
| [05 成本测算](05-养成成本与收益测算.md) | 比较六种策略和跨包假设 |
| [06 请组员确认](06-跨模块待确认事项.md) | 合并前逐项回复 |
| [07 百关实战](07-百关实战与重刷经济.md) | 对照连续推进、重刷估值和技能预算 |

## 复算

仓库根目录运行 `python tools/economy/progression.py`。需要 Python 3.10 以上、SciPy 和 Godot 4.7.2。设置环境变量 GODOT_BIN 为引擎可执行文件路径。脚本通过临时目录启动无界面引擎，不写玩家存档。刷新本目录 data 下的新版表，两份历史 CSV 保留原样。复算前后用 `git diff -- docs/progression/economy/data` 检查变化。

开发验证用 `python tools/run_qa.py`。另用 Godot 执行 `--headless --path . --script res://tests/test_runner.gd -- --suite=forge,shop,drops,economy,saves,copy,achievements`。合入前还需完整测试和客户端实机联调。
