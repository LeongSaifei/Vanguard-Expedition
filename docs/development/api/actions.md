<!-- doc-meta: kind=generated status=generated -->
# 业务动作域 API 参考（`scripts/models/actions/`）

[API 参考索引](README.md) · [成员对接接口清单](integration.md) · [行动执行流与注册表](services.md)

本页由 `tools/api_doc_extractor.py` 从 `scripts/models/actions/*_actions.gd` 自动抽取生成，汇总 6 大业务域注册到 `ActionRegistry` 的全部动作 ID 与处理入口，严禁手工编辑生成区块。运行 `python3 tools/sync_docs_generated.py` 同步最新列表。

<!-- GENERATED:BEGIN:api_actions -->
> 以下动作清单由 `python3 tools/sync_docs_generated.py` 直接扫描 `scripts/models/actions/*_actions.gd` 生成（共 **7** 个业务域、**91** 个已注册动作）；严禁手工修改生成区。

所有玩家管理操作统一经控制器调用 `GameModel.availability(action, id)`（预检报价）与 `GameModel.execute(action, id)`（执行并向 `AppEventBus.action_executed` 发事件）。

| 业务域 | 处理器类 | 源码路径 | 动作数 | 职责摘要 |
| --- | --- | --- | ---: | --- |
| `archive` | `ArchiveActions` | `scripts/models/actions/archive_actions.gd` | 2 | Domain ActionRegistry handlers for achievements & codex archive actions. |
| `bag_shop` | `BagShopActions` | `scripts/models/actions/bag_shop_actions.gd` | 14 | Domain ActionRegistry handlers for Bag inventory, Yorozuya Shop, and Caravan trading actions. |
| `camp` | `CampActions` | `scripts/models/actions/camp_actions.gd` | 17 | Domain ActionRegistry handlers for camp headquarters expansion and visitor lobby refresh. |
| `five_class` | `five_class_actions` | `scripts/models/actions/five_class_actions.gd` | 33 | 复核报价，执行职业养成、招募、装备与营地操作。 |
| `forge` | `ForgeActions` | `scripts/models/actions/forge_actions.gd` | 11 | Domain ActionRegistry handlers for Forge Workshop actions (smelting, inscriptions, doctrines, oils). |
| `npc` | `NpcActions` | `scripts/models/actions/npc_actions.gd` | 3 | Domain ActionRegistry handlers for camp neighbors & seasonal courtyard ritual actions. |
| `roster` | `RosterActions` | `scripts/models/actions/roster_actions.gd` | 11 | Domain ActionRegistry handlers for roster growth, recruitment, specialization, and party formation. |

### 域 `archive` · `ArchiveActions`

- **源码**: `scripts/models/actions/archive_actions.gd` · **说明**: Domain ActionRegistry handlers for achievements & codex archive actions.
- **注册动作（2）**: `claim_achievement`, `claim_codex_milestone`

### 域 `bag_shop` · `BagShopActions`

- **源码**: `scripts/models/actions/bag_shop_actions.gd` · **说明**: Domain ActionRegistry handlers for Bag inventory, Yorozuya Shop, and Caravan trading actions.
- **注册动作（14）**: `camp_caravan_buy`, `bag_equip_keepsake`, `bag_display_curio`, `bag_toggle_lock`, `bag_mark_seen`, `bag_use`, `shop_buy_daily`, `shop_buy_staple`, `shop_restock`, `shop_sell_item`, `shop_sell_material`, `shop_sell_inscription`, `shop_sell_curios_all`, `shop_sell_trinkets_all`

### 域 `camp` · `CampActions`

- **源码**: `scripts/models/actions/camp_actions.gd` · **说明**: Domain ActionRegistry handlers for camp headquarters expansion and visitor lobby refresh.
- **注册动作（17）**: `camp`, `lobby`, `camp_decree`, `forage_chop`, `forage_fish`, `forage_feed_cat`, `forage_leaf`, `forage_wish`, `forage_sell_fish`, `forage_sell_fish_all`, `forage_toggle_lock_fish`, `forage_release_fish`, `forage_open_coffer`, `forage_gift_fish`, `beginner_guide_claim`, `beginner_guide_dismiss`, `beginner_guide_visit`

### 域 `five_class` · `five_class_actions`

- **源码**: `scripts/models/actions/five_class_actions.gd` · **说明**: 复核报价，执行职业养成、招募、装备与营地操作。
- **注册动作（33）**: `five_team_gear`, `five_squad_gift`, `five_scroll`, `five_certificate`, `five_drop`, `five_tavern_refresh`, `five_tavern_lock`, `five_hire`, `five_mark`, `five_dismiss`, `five_progression`, `five_gather`, `five_exchange`, `five_cancel_exchange`, `five_first`, `five_buy`, `five_direct`, `five_refresh`, `five_study`, `five_aptitude`, `five_break`, `five_guard`, `five_build`, `five_decor`, `five_craft`, `five_gift`, `five_upgrade`, `five_enhance`, `five_wear`, `five_remove`, `five_salvage`, `five_lock`, `five_style`

### 域 `forge` · `ForgeActions`

- **源码**: `scripts/models/actions/forge_actions.gd` · **说明**: Domain ActionRegistry handlers for Forge Workshop actions (smelting, inscriptions, doctrines, oils).
- **注册动作（11）**: `forge_smelt`, `forge_cancel_smelt`, `forge_craft_inscription`, `forge_upgrade_inscription`, `forge_equip_inscription`, `forge_unequip_inscription`, `forge_salvage_inscription`, `forge_research`, `forge_brew_oil`, `forge_apply_oil`, `forge_brew_and_apply_oil`

### 域 `npc` · `NpcActions`

- **源码**: `scripts/models/actions/npc_actions.gd` · **说明**: Domain ActionRegistry handlers for camp neighbors & seasonal courtyard ritual actions.
- **注册动作（3）**: `npc_interact`, `npc_welcome_ack`, `camp_festival_ritual`

### 域 `roster` · `RosterActions`

- **源码**: `scripts/models/actions/roster_actions.gd` · **说明**: Domain ActionRegistry handlers for roster growth, recruitment, specialization, and party formation.
- **注册动作（11）**: `upgrade`, `forge`, `breakthrough`, `awaken`, `spec`, `recruit`, `talent`, `party_slot`, `party`, `party_assign`, `squad_switch`
<!-- GENERATED:END:api_actions -->
