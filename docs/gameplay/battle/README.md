<!-- doc-meta: kind=index status=active -->
# 战斗与开发工具

[文档首页](../../README.md) · [模块接口](../../development/api/integration.md)

## 当前接入与工具

| 文档 | 内容 |
| --- | --- |
| [远征整备与行军绘卷](../../UI/README.md#远征整备) | 准备地图、关卡简报、出战角色卡与资源加载流程 |
| [当前战斗接入](integration.md) | 正式远征、PvE v2 共享核心、v28 实验室和旧 PvE 的调用链与边界 |
| [敌人图谱与布阵推演](enemies.html) | 正式远征的 40 种魔物、10 位首领、100 关数值与布阵对照，下载后离线打开。 |
| [后台预计算与缓冲](BATTLE_CORE_BUFFERING.md) | 有界队列、播放接口、生产者生命周期与错误处理 |
| [角色与战斗表现](integration.md#战斗表现) | 人物/小型敌人体型、脚底锚点、细血条、命中反馈及实战预览 |
| [远征布局与美术手册](MAP_THEMES.md) | 30 套方案、23 张正式布局与带实机图的扩展指南 |
| [战斗测试台](../../../tools/battle_lab/README.md) | 启动、布阵、地图 JSON 和测试 |

统一检查：`python3 tools/check_battle_integration.py --godot <Godot可执行文件路径>`。结果写入 `.local/artifacts/battle-integration/`；通用检查步骤见 [检查与验收](../../development/testing.md)。
