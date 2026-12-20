<!-- doc-meta: kind=spec status=active -->
# v28 后台预计算与有界播放缓冲

[战斗导航](README.md) · [当前战斗接入](integration.md)

当前 v28 核心已接入正式远征（同步模式）及独立战斗测试台（缓冲模式），现行调用链见 [当前战斗接入](integration.md)。同步核心与寻路缓存保持不变；“无缓冲版本”指没有提前计算的播放队列，并非关闭导航缓存。

## 版本与线程

- 同步快照：`core-v28-sync-20261024`，提交 `e4e796cf97e8c9ab348401bd20838db775dfc747`。
- 缓冲快照：`core-v28-buffered-20261024`。
- `buffered_sim.gd`：一个工作线程独占一个 Sim、地形、随机数与寻路缓存。
- `buffered_playback.gd`：主线程消费快照及事件。所有公共方法只能由主线程调用。
- 固定模拟步长 1/60 秒。每个包按 tick 顺序交付，不跳模拟步、不重新播事件；不从后台线程操作节点、渲染或声音。

正式产品按 **1× 播放**验收，不添加倍速界面。`set_speed()` 为实验/诊断接口；2× 压力数据仅供参考，不作为本次通过/不通过条件。

## 最小调用示例

```gdscript
const Config = preload("res://scripts/battle_core/point_circle/config.gd")
const Playback = preload("res://scripts/battle_core/point_circle/buffered_playback.gd")
var playback = Playback.new()

func begin_battle() -> Array[String]:
    var loaded: Dictionary = Config.load_file("res://tests/fixtures/point_circle/fixture_normal.json")
    if not loaded.errors.is_empty():
        return loaded.errors
    return playback.start(loaded.data.map, loaded.data.placements,
        loaded.data.classes, loaded.data.options,
        {"prefill_ticks": 60, "capacity_ticks": 180})

func update_display(delta: float) -> void:
    for packet in playback.advance(delta):
        # 在这里处理 packet.events；每个包只返回一次。
        pass
    var displayed: Dictionary = playback.snapshot()
    # 仅绘制 displayed；loading/buffering 保持当前画面并显示等待状态。
    if playback.get_status() == "error":
        push_error(str(playback.get_errors()))
    if playback.get_status() == "finished":
        var result: String = playback.get_result()
        # 消费到最终快照后才展示结果。

func release_battle() -> void:
    playback.close() # 退出/换关卡前显式调用
```

`start()` 的返回值仅包含立即可知的配置/线程启动错误。战斗输入验证在线程内执行，后续需检查 `get_status()`/`get_errors()`。输入深拷贝不等于任意 Node/Resource 的线程安全：只传 Config 产生的纯数据，不传场景节点或可变资源对象。

## 播放接口

| 方法 | 行为 |
| --- | --- |
| `start(map, placements, definitions={}, options={}, buffer_options={}) -> Array[String]` | 关闭旧任务，丢弃旧队列，开始新任务，自动解除暂停；保留已设的 speed 与 max_steps_per_advance |
| `advance(delta:float) -> Array[Dictionary]` | 返回本次消费的包；负数、NaN、Inf 不推进 |
| `snapshot() -> Dictionary` | 当前已显示快照的深拷贝，不消耗事件 |
| `set_paused(bool)` | 暂停/手动继续；后台可继续计算至队列容量 |
| `step_once() -> Dictionary` | 仅暂停状态下消费至多一个已就绪包 |
| `get_status() -> String` | idle/loading/playing/paused/buffering/finished/error/stopped |
| `get_result() -> String` | 仅显示已完成时给结果，否则空串 |
| `get_errors() -> Array[String]` | 错误的副本，close 清空 |
| `get_stats() -> Dictionary` | producer 状态、displayed_tick、consumed_ticks、underflow_count、budget_limited_calls |
| `close()` | 取消、唤醒、等待后台线程退出，清空显示和队列；可重复调用，可重新 start |
| `set_max_steps_per_advance(int) -> bool` | 1..240，默认8，限制单次表现更新消费量 |
| `set_speed(float) -> bool` | 正有限值；默认1，仅诊断用途 |

加载不累计墙钟时间；初次就绪只安装 tick0，下一次调用才正常播放。欠载时冻结已显示状态，补足预填充量或计算完成后恢复，恢复当次不追赶。超过单次消费预算会舍弃多余墙钟债务，表现可能变慢，但模拟包不会被跳过。暂停后继续必须显式调用 `set_paused(false)`。

## 生产者接口与包

`buffered_sim.gd` 提供同签名 `start()`、`poll_state()`、`initial_snapshot()`、`try_pop()`、`close()`。

包结构：`{session_id:int, tick:int, snapshot:Dictionary, events:Array}`；从 tick1 开始，tick0 独立获取。`try_pop()` 转移包所有权，生产者不再修改。初始快照 getter 深拷贝。

`poll_state()`：session_id/status/ready/queued_ticks/capacity_ticks/prefill_ticks/produced_ticks/consumed_ticks/eof/errors/stats。eof 仅说明后台已计算完；它不是展示结算的信号，不应直接驱动游戏结果 UI。状态不包含未来结果或最终快照。会话 ID 每次 start 递增，包括失败的 start。

默认预填充60步（1模拟秒），容量180步（3模拟秒），固定环形队列满后通过 Semaphore 等待，不忙轮询。`prefill_ticks` 为1..3600整数；`capacity_ticks` 为 prefill..3600 整数。未显式指定容量时仍为180，不能用 prefill>180 自动扩大容量。未知选项/非整数均拒绝。

可选诊断参数 `diagnostic_step_delay_usec`（0..1000000，默认0）和 `diagnostic_delay_every_ticks`（>=1，默认1），仅用来注入生产尖峰。正常运行不设置。统计包含 preprocess_us、ready_us、core_step_us_total/max、packet_build_us_total、produced_ticks、queue_high_water、full_waits、diagnostic_delay_us_total。容量按包数限制，不代表固定字节数，快照大小随单位、弹体和事件变化。

close 不强杀线程；可能等待当前 Sim.start/step 完成，因此换关/退出阶段可能有等待。析构提供兜底，但调用方仍需显式 close。高层只能用一个消费者；不要同时混用 Playback 与手工弹出其内部生产者。

## 验证

Godot 4.7.2，从项目目录运行：

```powershell
godot --headless --path . --script tests/battle_core/test_point_circle.gd
godot --headless --path . --script tests/battle_core/test_v28_digest.gd
godot --headless --path . --script tests/battle_core/test_buffered_core.gd -- --stress=1 --out=buffered_checks.json
godot --headless --path . --script tests/battle_core/bench_buffered_core.gd -- --mode=buffered --steps=600 --speed=1 --out=buffered_bench.json
```
