# PvE v2 实验室性能测试

## 关卡边界

| 用途 | 关卡根目录 | 本工具的行为 |
| --- | --- | --- |
| PvE v2 实验室 | `tools/battle_lab/pve_v2/data/levels/` | 仅读取这里的 JSON，配套阵容来自同级的 `rosters/` |
| 旧 PvE 示例 | `data/pve/levels/` | 不扫描、不转换、不写入 |
| 游戏正式远征 | `data/expedition/stages/` | 不扫描、不转换、不写入 |

脚本不会读取存档。阵容按文件名依次匹配关卡内容中的 id，选用第一个校验通过的阵容。
没有匹配阵容时，按行优先枚举部署格，均匀取点，填至人数上限，职业顺序见 `benchmark.gd`。
生成阵容只保存在报告里。战败也会计入性能样本，不能据此推断通关难度或未运行阶段的性能。

## 本地运行

Windows 下从仓库根目录运行，依赖 Python 3 和 Godot 4.7.2，首次运行需先导入项目。
可通过环境变量 GODOT_PATH 设置 Godot 可执行文件，建议使用控制台版。

```powershell
python tools/battle_lab/pve_v2/perf/run_lab.py
python tools/battle_lab/pve_v2/perf/run_lab.py --level mage_boss_crossroads
python tools/battle_lab/pve_v2/perf/run_lab.py --modes core 2x
```

默认顺序为 core、2x、1x、profile，各关每组运行一次。建议在相同电源模式下串行复测，关闭其他重负载程序。
按需用 `--out` 指定报告目录。默认写入当前仓库的 `.local/artifacts/pve-v2-perf/<时间>/`。
原始 JSONL 由 Godot 写到本次运行独立的 user:// 目录。独立工作树可复用主工作区的 Godot，测试数据保存在当前工作树。
给 `--read` 传入已有 JSONL 所在目录可重新汇总，不会重复启动游戏。
完整运行输出 lab.html、lab.csv 和 lab.json，部分模式只生成 CSV 和 JSON。
不同机器的耗时不可直接比较。Git 基线只记录 HEAD，未提交改动需另行保留。

## 读数

- core 按一次 pump(1) 计时，包含模拟、快照、事件出队和组帧。开波帧另计，排除 end 标记。
- 1x / 2x 在后台启用原有的 60 帧预填和 180 帧容量。按 16,667 微秒间隔调度主线程，每帧向 advance 传入固定的 1/60 或 2/60 秒，再读取一次只读 playback_snapshot()，与测试器一致。含换波和胜利等待。超时不追补墙钟欠帧。启动计时包含同步预填，关闭单列。
- 统计使用 Time.get_ticks_usec，单位换算为 ms。耗时包含线程调度等待。P95/P99 采用最近秩，over5 代表严格大于 5 ms 的样本数。各分项分位数不能相加。峰值用于验证严格逐帧预算。
- low 为生产未结束时取帧后的最低库存。underflows 为会话欠载计数。生产者追不上、主线程有尖峰是两个不同问题。
- profile 在单独一次运行中用模拟器子类计时，保存各阶段累计微秒。move 包括 select 和 route。route 仅计移向目标的调用。阶段可能嵌套，不可求和。比较模式间阵容、种子、最终结果、消费帧数，另核对 core 和 profile 的结算摘要。
- 性能数据只反映当前机器的 Headless 测试。不包含正式远征适配、战斗反馈分发、UI、GPU 和真实窗口调度。录制正式版时应单独测这些项目。

## 人工观察

用 `tools/battle_lab/launch-pve-v2.cmd` 打开实验室，加载关卡和阵容，按 F3 开关性能面板。
面板默认关闭。打开或重新开局后重新计数。P99 取最近 600 个运行帧，峰值和超预算帧数从本次采样开始累计。
推进和快照组成核心耗时。事件处理和棋盘提交单独显示，不含 GPU 绘制和后续界面刷新。
F3 仅在实验室测试器内有效。界面播放保持 1 倍速，2 倍速由基准工具模拟。

剖析轮每 30 tick 和波末额外复制两次快照。full_us 为完整快照深拷贝，live_us 为预先过滤 hp ≤ 0 的单位后深拷贝。
此对照不计过滤、回收或死亡表现维护成本，不替换原始帧。CSV 的 peak_dead 和 peak_live 是采样峰值，peak_units 是整场逐 tick 峰值。


### P0 播放快照约定

- 直接调用 Run 或 Buffer 时默认保留全部单位。Session 启用紧凑播放，忽略已阵亡蓝队的单位条目，保留死亡事件、统计、红队队员状态和所有有效弹道。剖析轮与纯核心仍使用完整帧。
- 消费队列时每个逻辑步都处理事件和胜负，advance 每次只发布最后一张有效画面。frames 是消费的逻辑帧数，visual_publications 是实际发布次数，不含重整静态画面及初始化。两者的差值不代表漏算 tick。
- playback_snapshot() 返回的嵌套数据仅供只读展示，禁止原地修改。要修改数据时用 session.snapshot() 获取独立副本。棋盘的 set_playback_view 只接收已发布的只读数据；外部输入仍使用 set_battle_snapshot。
- 执行 Godot 参数 `--headless --path . --script res://tools/battle_lab/pve_v2/tests/test_v2_playback_p0.gd -- --mage`，可核对公开副本隔离、逐帧事件、清波时序、胜负及大量召唤物的播放结果。
