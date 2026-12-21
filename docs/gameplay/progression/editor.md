<!-- doc-meta: kind=spec status=active -->
# 养成配置与扩展验证

在内容编辑器左侧打开“养成配置”。顶部下拉框切换八份运行时配置，切换文件保留草稿。修改后点“校验并预览”，逐行核对差异再保存。冲突时保留当前草稿，复制需要保留的内容后重新载入并合并。预览和保存都检查全部八份配置、角色来源和关卡清单，保存复用编辑器的回滚日志。

## 临时副本练习

运行以下命令。测试把所需文件复制到系统临时目录，经过编辑器校验、差异预览、落盘和回读，退出后删除副本。不会给正式内容添加示例条目。

```sh
python -m unittest discover -s tools/content_editor -p test_progression.py -v
python tools/check_content_pipeline.py
```

| 练习 | 修改范围 | 回读内容 |
| --- | --- | --- |
| 分支 | 在 `data/progression/careers.json` 的 `classes.rogue.branches` 增加 `rogue.sample`，同名技能包使用已注册的 `rogue3`。在 `talents.json` 的 `variants` 复制 `rogue.a` 为新分支 | 两份文件一起写入，旧修订再次提交会被拒绝 |
| 技能和天赋 | 在 `talents.json` 的 `branch` 下复制 `swift` 为 `echo`，前置设为 `life0`，使用 `double_cast` 效果，数值为 0.65 | 保留原技能槽和互斥组，检查新增节点 |
| 材料 | 在 `stage_drops.json` 增加下方的 `refining` 项 | 第 8 关每次掉落时自动精炼为两份铁，沿用原材料余额与上限，不新增库存货币 |
| 关卡 | 在 `data/expedition/campaign.json` 追加一个临时区域，复制首区五份关卡文件，更新稳定 ID 和区域索引。通过关卡编辑器的 `stages.prepare` 修改新增区域首关的光照 | 回读第 101 关的夜间配置和新区域名。此练习只验证编辑器读写。正式扩展还要同步地图、解锁和奖励范围并运行引擎验收 |

```json
{
  "refining": {
    "bog_ore": {"name": "沼铁矿", "stage": 8, "target": "iron", "units": 2}
  }
}
```

## 其他变更边界

- 新职业需要同时登记 `data/five_class.json` 的职业、角色模板与现有外观 ID，`careers.json` 的职业与技能包，`talents.json` 的分支变体和 `gear_attributes.json` 的五档武器属性。参照现有职业完成战斗处理器、招募入口与界面验证后再发布。新增特殊行为还须实现脚本并登记对应校验。
- 调整 `income.victory_seconds` 可改变等效单次胜利奖励。默认 18 秒，单次奖励为该资源每小时基础值的 18/3600。金币、手札和自然经验使用这个比例，装备和关卡特产仍按每 600 秒一次结算。
- 在隔离用户目录运行 `Godot --headless --path . --script res://tools/convert_progression.gd -- SOURCE NEW_DIRECTORY`。源文件与输出目录分开。若报告缺少模板归属，核实后追加 `TEMPLATE=CLASS` 参数。检查报告和新档回读结果后再交付。
- 校验会拒绝重复键、缺失引用、前置环、互斥前置、无法达到的门槛、非法掉落权重、兑换套利和缺失来源。配置通过后仍需验证游戏内表现、存档兼容和数值平衡。
