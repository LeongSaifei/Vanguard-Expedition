<!-- doc-meta: kind=spec status=active -->
# 双队挂机与旧档转换

## 从挑战到挂机

在远征手动打通目标关。系统记录开战时的成员编号、格位、装备编号和通关模拟秒数。甲乙可以挂同一关，各自取得认证。两份生效记录不能共用英雄或装备。角色升级、洗练、天赋调整和临时推关不改写挂机部署。战力提升后可以重打，缩短记录时间。

在地图或养成的挂机记录里选择记录启用、暂停或确认换证。首次取得记录时，空闲队伍尝试启用。相同配置保留更快成绩，换站位或装备后新成绩待确认。换证失败仍用原记录。历史最佳不占用资源。恢复时重新校验英雄、装备和另一队的占用。

## 收益

两队分别按有效时间结算。每小时金币、手札及出战经验按基础值乘以 `1 + min(0.25, victory_seconds / 通关秒数)`，小数留待后续结算。以配置 18 秒为例，90 秒通关加 20%，72 秒及以内加 25%。营地木材只结算一次。掉落另按关卡和有效时间计算。断线最多补 168 小时。后台展示速度、胜负及反复读档均不能增加收益。

首通奖励与手动每日挑战另计。主动挑战可借用挂机中的成员和装备，不额外发第二份时间收益。

## 转换旧档副本

关闭游戏，复制旧存档到独立工作目录。在项目根目录执行以下命令。替换路径和英雄映射，目标目录必须是新目录。

```powershell
& $env:GODOT_BIN --headless --path . --script res://tools/convert_progression.gd -- D:/migration/v17.json D:/migration/result knight=knight knight3=knight
```

核对 `original.bak` 和原件的 SHA-256，再检查 `report.json` 和 `converted.json`。仅在隔离用户目录验证副本。遇到缺失映射、无法核实的实付记录、未结清派遣或重复转换，保留原件，按报告排查。不要覆盖原件或重复发放补偿。

相关测试在 `tests/gameplay/test_certificates.gd`、`test_certificate_display.gd`、`test_progression_journey.gd`、`test_progression_copy.gd` 和 `tests/test_certificate_income.gd`。
