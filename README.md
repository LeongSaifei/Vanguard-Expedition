# 远征旅团 / Vanguard-Expedition

《远征旅团》是一款运行在 Windows 与 macOS 上的和风桌面放置远征游戏，基于 **Godot 4.7.2 标准版（GL Compatibility）** 与 GDScript 构建。桌面营地随四季、昼夜与天气实时演变并持续产出；玩家可在居所整备旅团、在本阵经营五厅与 36 位邻里互动、在锻造坊与商铺/行囊调配器物，并派出甲队与乙队并行远征（选关并确认布阵后主动开战）。

---

## 启动游戏

远征 → 教学地图 → 选地标 → 前往布阵 → 开始练习。右上角「教学提示」查看本关要点。Esc 依次关闭提示、返回选关、退出教学。21 关使用独立练习队，无消耗、无掉落。

| 平台 | 工程根目录入口 |
| --- | --- |
| Windows | 双击 [Start-Game.cmd](Start-Game.cmd)。首次启动缺少固定版本引擎时，会自动准备。 |
| macOS | 将 Godot 4.7.2 放入「应用程序」，双击 [Start-Game.command](Start-Game.command)。 |
| Godot 编辑器 | 导入 [project.godot](project.godot)，按 `F5` 运行主场景 `scenes/main.tscn`。 |

以上入口启动**本地开发版**，可直接游玩。进度、设置和登录状态单独保存，不检查官网更新，不同步云存档。要参加双人竞速，在**设置**<!-- term:PAGE_NAMES/settings -->中登录。

**官网版**首次进入须用邮箱注册或登录。旧账号可用用户名登录。已有本机进度会保留。若账号有云存档，可选“从云存档继续”或“继续本机进度”。

新账号首次登录后自动打开**远征**<!-- term:PAGE_NAMES/expedition -->地图。跟随提示选第一关、出征、点头像查看站位，再自行开战。首胜后回到地图，跟着“初启手札”查看技能、升级营火、打造并穿戴武器、结识邻里。收起后点手札可继续。

注册和登录时默认勾选“下次自动登录”。在共用电脑上可取消勾选。重启时先打开本机进度，后台恢复账号。在**设置**<!-- term:PAGE_NAMES/settings -->的“账号与云存档”中退出账号会清除本机登录凭证。

新注册账号会自动同步。已有云存档时，选“下载云端进度”接回离线成果，或选“上传本机进度”覆盖云端。下载前自动备份本机存档。同步期间每分钟上传一次有变化的进度，云端有新版时停止覆盖。

正常退出并同步成功后，服务器继续计算营地产出和已开始的远征，最多 8 小时。暂停的队伍保持暂停。重启后点“下载云端进度”接回离线成果。登录过期时需要重新登录。竞速房间保留 30 分钟，重启服务后仍可登录原账号继续。

双人竞速从**道场**<!-- term:PAGE_NAMES/pvp -->进入。房主选图建房，另一人复制房间码后点“粘贴并加入”。双方各禁用一人，系统随机分配相同的五人。各自配装、布阵并锁定，通关用时短的一方获胜。

居所 → 角色养成。锻造坊 → 角色装备。本阵内，主殿管理营地，库房安排资源生产，招贤馆查看招募名单。新旅团从两名角色开始，旧旅团首次载入时自动备份并迁移。只有独立测试档提供 F6–F12 时间控制。

## 项目入口

| 要做什么 | 从这里开始 |
| --- | --- |
| 查角色、技能、装备与花费 | [五职业养成](docs/gameplay/progression/design.md) · [数值验算](docs/gameplay/progression/balance.md) · [成长曲线](docs/gameplay/progression/curves/growth.png) · [本地计算器](docs/gameplay/progression/curves/index.html) |
| 编辑人物、物品或关卡 | 内容编辑器 [Windows](tools/content_editor/Start-Content-Editor.cmd) / [macOS](tools/content_editor/Start-Content-Editor.command) · [使用说明](docs/development/content-registration.md#使用本地内容编辑器) |
| 参与开发 | [文档导航](docs/README.md) · [协作指南](CONTRIBUTING.md) · [开发守则](AGENTS.md) |
| 查工程目录或恢复进度 | [工程目录](docs/development/project-structure.md) · [存档修复](docs/development/README.md#存档恢复) |

## 页面与快捷键

点窗口左上角“返回”逐层退回。战斗中点“收起战场”，两队照常作战。再点营地条的“甲队战场”或“乙队战场”，直接回到刚才看的队伍。想看其他关卡，点战场内的“返回地图”。

管理窗口采用 **1120 × 700** 无顶栏固定逻辑画布（小屏等比缩放）。点营地建筑或小悬浮窗漆木匣切页。以下快捷键可选。

| 按键 | 页面 | 按键 | 页面 |
| --- | --- | --- | --- |
| `1` | **远征**<!-- term:PAGE_NAMES/expedition --> | `7` | **历书**<!-- term:PAGE_NAMES/almanac --> |
| `2` | **居所**<!-- term:PAGE_NAMES/roster --> | `8` | **图鉴**<!-- term:PAGE_NAMES/codex --> |
| `3` | **本阵**<!-- term:PAGE_NAMES/camp --> | `9` | **锻造坊**<!-- term:PAGE_NAMES/forge --> |
| `4` | **道场**<!-- term:PAGE_NAMES/pvp -->（双人竞速） | `0` | **商铺**<!-- term:PAGE_NAMES/shop --> |
| `5` | **设置**<!-- term:PAGE_NAMES/settings --> | `B` | **行囊**<!-- term:PAGE_NAMES/bag --> |
| `6` | **功绩阁**<!-- term:PAGE_NAMES/achievements --> | | |

## 本地战斗验收

Windows 双击根目录的 [launch-expedition-test.cmd](launch-expedition-test.cmd) 启动独立测试档，默认原速。传入 `legacy` 可对照旧核心。

| 管理窗口按键 | 效果 |
| --- | --- |
| `F6` | 取消快进，恢复原速 |
| `F7` / `F8` | 降一档 / 升一档。依次为 1、2、5、10、30、60、300、600、3600 倍 |
| `F9` / `F10` | 从现在起快进 1 小时 / 8 小时 |
| `F11` / `F12` | 从现在起快进 24 小时 / 7 天 |
| 战斗中按 `X` | 切换 1× / 2× 播放 |

定时快进按在线时间推进营历、生产、训练和每日额度。营地最高 3600 倍，战斗与连战倒计时最高 60 倍，实际速度受战斗计算速度限制。手动调速时战斗最高 10 倍。

要刷关，先亲自出发。快进沿用当前编队与连战选择，逐场结算。到点、战败、暂停、进入布阵或弹出确认框时恢复原速。未出发时只推进营地。招募、突破和换装仍由你操作。
