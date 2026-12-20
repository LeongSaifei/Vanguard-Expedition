<!-- doc-meta: kind=spec status=active -->
# 远征战利品与功能物品

[玩法导航](README.md) · [五职业养成](progression/design.md) · [内容注册指南](../development/content-registration.md) · [战斗接入](battle/integration.md)

五职业重刷先按下表抽取，再按有效作战秒数保留普通掉落。第 n 关每组保留概率为 min(1, 有效秒数 / max(40, 101 − n))。同组数量一起判定。首通、旧模式、遗留与秘藏不受过滤，独立珍玩机制不变。暂停、倒计时和波间整备不计入。表中为过滤前的概率。

本文是当前远征物品掉落与功能物品的数值和接口正文。掉落配置源为 [drops.json](../../data/expedition/drops.json)，物品正式名、说明、价格、图标与效果来自 [bag_shop.json](../../data/bag_shop.json) 和 [item_effects.json](../../data/item_effects.json)。表格由配置及战役阵容生成，不另维护一份物品名册。

## 1. 当前生效范围

<!-- GENERATED:BEGIN:expedition_drops_summary -->
> 以下实时规模由 `python3 tools/sync_docs_generated.py` 直接读取 `data/expedition/drops.json` 与 `data/bag_shop.json` 生成。

| 维度 | 当前实测配置 | 数据来源 |
| --- | --- | --- |
| 掉落配置版本 / 判定范围 | Schema v4 / `stage_victory_each_spawn` | `data/expedition/drops.json` |
| 普通魔物 / 首领掉落配置 | **40** 种普通魔物 / **10** 种首领 | `normal_enemies` · `bosses` |
| 区域共享拾遗 | **10** 个区域（每区 3 档） | `regional` |
| 物品目录 / 战利品总数 | 总计 **274** 件物品（其中 `spoils` **180** 件） | `data/bag_shop.json` |
<!-- GENERATED:END:expedition_drops_summary -->

- 100 个正式关卡胜利后，对本关实际击败的每个敌方出场单位分别建立一组三条独立掉落；同种魔物跨波次或同波多只也逐个判定，三条互不占位，因此可同场获得多件。
- 40 种普通魔物各有专属、遗留、秘藏 3 件战利品，共 120 件；10 种首领各有纪念品、异闻、秘藏，共 30 件；十组地貌另有材料、精细物件、区域珍藏各一件，共 30 件。全表共有 180 件 `category: "spoils"` 物品。
- 首领首通时纪念品和异闻各必得 1 件，秘藏按 1% 判定；再战分别按 12%、8%、1% 判定。普通三层掉落、首领三类掉落、区域拾遗与补给池互不占用次数。
- 每场胜利只进行一次区域拾遗，20% 概率入池后按 7500／2000／500 权重选一件，整关有效概率为 15%／4%／1%。数量依次为 2–5／1–2／1，不按敌方出场单位数量叠加。
- 每场胜利另判定一次通用补给池；首领战再判定一次首领可用物品池。失败、撤退和超时不触发掉落，同归于尽按现有胜利口径结算。
- 新战利品不上架，可收藏、进入物品卷并通过寄售换成金币；`use_kind: "curio"` 只表示不可主动使用，不会进入床之间陈设或风雅珍玩随机池。
- 现有物品目录共 212 件：原 28 件、180 件战利品和 4 件功能物品。四件功能物品已经接入预备、消耗、界面、存档与回归。

## 2. 普通魔物三层掉落（40 种）

概率使用配置中的万分比计算，下表换算为百分比。每个击杀单位分别判定：专属概率与数量保持原值；遗留按职业为 14%／12%／11%／10%，成功时掉落 10–20 个；秘藏统一为 1%，成功时掉落 1 个。基础寄售未计算邻里与信物加成。

| 区域 | 敌人（视觉 ID） | 类别 | 物品（物品 ID） | 概率 | 数量 | 基础寄售 | 轮廓、材质与绘制要点 |
| --- | --- | --- | --- | ---: | ---: | ---: | --- |
| 风林 | 吞山巨兽<br>`Monsters/Void/Colossus` | 专属 | 吞山紫晶<br>`spoil_colossus_amethyst` | 18% | 1 | 6 | `crystal`；紫晶与山岩；三棱紫晶从灰岩底座斜出，断口锋利 |
| 风林 | 吞山巨兽<br>`Monsters/Void/Colossus` | 遗留 | 吞山岩脊片<br>`trace_colossus_ridge` | 14% | 10–20 | 1 | `trace_colossus_ridge` → `exp_stone`；山岩与紫晶；厚岩片保留起伏山脊，裂缝透紫光 |
| 风林 | 吞山巨兽<br>`Monsters/Void/Colossus` | 秘藏 | 吞山回声核<br>`relic_colossus_echo_core` | 1% | 1 | 12 | `relic_colossus_echo_core` → `exp_orb`；回声石与铜箍；灰紫圆核套两道铜箍，中央留空洞 |
| 风林 | 泥底潜影<br>`Monsters/Swamp/Infiltrator` | 专属 | 潜影湿鳃<br>`spoil_mire_gill` | 16% | 1 | 6 | `gill`；湿鳃与细泥；三片灰绿鳃叶斜束，根部挂一滴泥水 |
| 风林 | 泥底潜影<br>`Monsters/Swamp/Infiltrator` | 遗留 | 潜影泥纹石<br>`trace_mire_mudprint` | 12% | 10–20 | 1 | `trace_mire_mudprint` → `exp_stone`；湿泥与贝粉；扁石留着三道趾痕，边缘嵌细碎贝粉 |
| 风林 | 泥底潜影<br>`Monsters/Swamp/Infiltrator` | 秘藏 | 潜影雾罩灯<br>`relic_mire_mist_lantern` | 1% | 1 | 12 | `relic_mire_mist_lantern` → `lantern`；雾玻璃与鱼骨；小鱼骨挑着灰绿灯罩，灯内没有火苗 |
| 风林 | 骨哨<br>`Monsters/Undead/Scout` | 专属 | 骨哨残簧<br>`spoil_bone_reed` | 15% | 1 | 6 | `whistle`；白骨与朱绳；截断的小骨哨，吹孔清晰，尾端系朱绳 |
| 风林 | 骨哨<br>`Monsters/Undead/Scout` | 遗留 | 骨哨裂吹片<br>`trace_bone_whistle_chip` | 11% | 10–20 | 1 | `trace_bone_whistle_chip` → `exp_blade`；薄骨与旧漆；弧形薄骨带半个吹孔，边缘残存朱漆 |
| 风林 | 骨哨<br>`Monsters/Undead/Scout` | 秘藏 | 骨哨无声唤符<br>`relic_bone_silent_call` | 1% | 1 | 12 | `relic_bone_silent_call` → `exp_tag`；咒纸与骨灰；窄符穿白骨环，纸面画着闭合的嘴 |
| 风林 | 虚空巫<br>`Monsters/Void/VoidMage` | 专属 | 虚空墨珠<br>`spoil_void_ink_pearl` | 14% | 1 | 6 | `orb`；虚空琉璃与铜箍；不规则紫黑圆珠，斜箍一细铜环 |
| 风林 | 虚空巫<br>`Monsters/Void/VoidMage` | 遗留 | 虚空碎星屑<br>`trace_void_star_grit` | 10% | 10–20 | 1 | `trace_void_star_grit` → `exp_orb`；星砂与墨晶；三粒紫黑砂围着一点冷光 |
| 风林 | 虚空巫<br>`Monsters/Void/VoidMage` | 秘藏 | 虚空折光墨瓶<br>`relic_void_prism_ink` | 1% | 1 | 12 | `relic_void_prism_ink` → `exp_vial`；墨汁与折光晶；小方瓶内分三层墨色，瓶塞嵌紫晶 |
| 秋原 | 锅炉巨人<br>`Monsters/Clockwork/SteamGoliath` | 专属 | 锅炉泄压阀<br>`spoil_steam_relief_valve` | 18% | 1 | 24 | `valve`；黄铜与铆铁；圆形四辐阀轮，中央带方孔和短管 |
| 秋原 | 锅炉巨人<br>`Monsters/Clockwork/SteamGoliath` | 遗留 | 锅炉铆钉束<br>`trace_steam_rivets` | 14% | 10–20 | 1 | `trace_steam_rivets` → `exp_gear`；铆铁与铜油；三枚粗铆钉被铜线串在一起 |
| 秋原 | 锅炉巨人<br>`Monsters/Clockwork/SteamGoliath` | 秘藏 | 锅炉蒸汽心阀<br>`relic_steam_heart_valve` | 1% | 1 | 48 | `relic_steam_heart_valve` → `valve`；心铜与耐热胶；小型圆阀带双层轮缘，中心透白光 |
| 秋原 | 裂泥<br>`Monsters/Swamp/Divider` | 专属 | 裂泥双核<br>`spoil_divider_core` | 16% | 1 | 24 | `twin_core`；黏土与树脂；两枚相连的不对称泥核，中间有细裂缝 |
| 秋原 | 裂泥<br>`Monsters/Swamp/Divider` | 遗留 | 裂泥黏指印<br>`trace_divider_fingerprint` | 12% | 10–20 | 1 | `trace_divider_fingerprint` → `exp_stone`；黏土与树脂；软泥板印着小手掌，中央分成两瓣 |
| 秋原 | 裂泥<br>`Monsters/Swamp/Divider` | 秘藏 | 裂泥再生芽<br>`relic_divider_sprout` | 1% | 1 | 48 | `relic_divider_sprout` → `exp_seed`；泥核与新芽；两瓣泥壳夹一株嫩绿新芽 |
| 秋原 | 沼爆手<br>`Monsters/Swamp/Bomber` | 专属 | 沼爆湿引线<br>`spoil_bomber_fuse` | 15% | 1–2 | 24 | `fuse`；浸油麻绳与铁帽；盘成半圈的粗麻引线，一端套暗铁帽 |
| 秋原 | 沼爆手<br>`Monsters/Swamp/Bomber` | 遗留 | 沼爆硝味布<br>`trace_bomber_saltpeter_cloth` | 11% | 10–20 | 1 | `trace_bomber_saltpeter_cloth` → `exp_cloth`；粗布与硝粉；折叠灰布撒白硝粉，一角烧焦 |
| 秋原 | 沼爆手<br>`Monsters/Swamp/Bomber` | 秘藏 | 沼爆未燃火绒<br>`relic_bomber_unlit_tinder` | 1% | 1 | 48 | `relic_bomber_unlit_tinder` → `exp_flame`；火绒与湿树脂；橙褐火绒包着透明树脂，外圈干燥 |
| 秋原 | 沼巫<br>`Monsters/Swamp/Shaman` | 专属 | 沼巫咒根<br>`spoil_shaman_hex_root` | 14% | 1 | 24 | `root`；老树根与咒纸；扭曲根须缠住小咒纸，轮廓似一只握拳 |
| 秋原 | 沼巫<br>`Monsters/Swamp/Shaman` | 遗留 | 沼巫药沫瓶<br>`trace_shaman_remedy_froth` | 10% | 10–20 | 1 | `trace_shaman_remedy_froth` → `exp_vial`；药汤与软木；粗瓶盛浅绿药沫，瓶口缠草绳 |
| 秋原 | 沼巫<br>`Monsters/Swamp/Shaman` | 秘藏 | 沼巫百咒结<br>`relic_shaman_hundred_knot` | 1% | 1 | 48 | `relic_shaman_hundred_knot` → `exp_tag`；草根与咒纸；小咒牌系满细草结，牌面只留一印 |
| 古迹 | 机皇<br>`Monsters/Clockwork/ClockworkKing` | 专属 | 机皇钟摆<br>`spoil_king_clock_pendulum` | 18% | 1 | 240 | `pendulum`；王铜与黑漆；细长皇杖形摆杆，下坠黑漆圆锤 |
| 古迹 | 机皇<br>`Monsters/Clockwork/ClockworkKing` | 遗留 | 机皇缺损齿冠<br>`trace_king_broken_cogcrown` | 14% | 10–20 | 9 | `trace_king_broken_cogcrown` → `exp_gear`；王铜与黑漆；半圈齿冠缺三齿，背面涂黑漆 |
| 古迹 | 机皇<br>`Monsters/Clockwork/ClockworkKing` | 秘藏 | 机皇停摆敕令<br>`relic_king_stop_edict` | 1% | 1 | 480 | `relic_king_stop_edict` → `exp_scroll`；令纸与铜印；短卷轴盖停摆铜印，末端系齿轮 |
| 古迹 | 飞锯<br>`Monsters/Clockwork/SawbladeScamp` | 专属 | 飞锯钝齿片<br>`spoil_sawblade_tooth` | 16% | 1 | 240 | `saw`；旧钢与木屑；扇形锯片断成三齿，孔边卡着木屑 |
| 古迹 | 飞锯<br>`Monsters/Clockwork/SawbladeScamp` | 遗留 | 飞锯木屑包<br>`trace_sawdust_pouch` | 12% | 10–20 | 9 | `trace_sawdust_pouch` → `exp_pouch`；木屑与油纸；小纸包鼓出卷曲木屑，绳口打双结 |
| 古迹 | 飞锯<br>`Monsters/Clockwork/SawbladeScamp` | 秘藏 | 飞锯偏心轴<br>`relic_saw_eccentric_axle` | 1% | 1 | 480 | `relic_saw_eccentric_axle` → `exp_gear`；蓝钢与黄铜；细轴穿过偏心齿轮，旁附定位销 |
| 古迹 | 铜狙<br>`Monsters/Clockwork/ClockworkSniper` | 专属 | 铜狙发条钥<br>`spoil_sniper_winding_key` | 15% | 1 | 240 | `key`；黄铜与蓝钢；长柄双翼钥匙，齿头像一枚小准星 |
| 古迹 | 铜狙<br>`Monsters/Clockwork/ClockworkSniper` | 遗留 | 铜狙校准片<br>`trace_sniper_calibration` | 11% | 10–20 | 9 | `trace_sniper_calibration` → `exp_tag`；薄铜与刻线；窄铜片刻满校准线，尾端穿细链 |
| 古迹 | 铜狙<br>`Monsters/Clockwork/ClockworkSniper` | 秘藏 | 铜狙无声准星<br>`relic_sniper_silent_sight` | 1% | 1 | 480 | `relic_sniper_silent_sight` → `exp_ring`；蓝钢与静默晶；小圆环内套十字星，中心不反光 |
| 古迹 | 磁暴球<br>`Monsters/Clockwork/TeslaCore` | 专属 | 磁暴绝缘珠<br>`spoil_tesla_insulator` | 14% | 1 | 240 | `insulator`；青瓷与铜针；层叠青瓷伞裙穿在铜针上，顶部跳一点电光 |
| 古迹 | 磁暴球<br>`Monsters/Clockwork/TeslaCore` | 遗留 | 磁暴铜须<br>`trace_tesla_copper_whisker` | 10% | 10–20 | 9 | `trace_tesla_copper_whisker` → `exp_rope`；铜丝与云母；一束弯铜丝缠着云母片 |
| 古迹 | 磁暴球<br>`Monsters/Clockwork/TeslaCore` | 秘藏 | 磁暴蓄电瓶<br>`relic_tesla_charge_bottle` | 1% | 1 | 480 | `relic_tesla_charge_bottle` → `exp_vial`；青瓷与电光；厚瓷瓶塞铜帽，瓶内跳一点蓝电 |
| 苇泽 | 巨蟹<br>`Monsters/Abyssal/CrabBrute` | 专属 | 巨蟹赤螯壳<br>`spoil_crab_red_chela` | 18% | 1 | 480 | `claw`；赤甲与钙质；弯月形螯壳张开，内缘有两枚钝齿 |
| 苇泽 | 巨蟹<br>`Monsters/Abyssal/CrabBrute` | 遗留 | 巨蟹软甲膜<br>`trace_crab_soft_shell` | 14% | 10–20 | 18 | `trace_crab_soft_shell` → `exp_cloth`；软甲与钙质；半透明薄膜带弧形甲纹 |
| 苇泽 | 巨蟹<br>`Monsters/Abyssal/CrabBrute` | 秘藏 | 巨蟹潮纹珍珠<br>`relic_crab_tide_pearl` | 1% | 1 | 960 | `relic_crab_tide_pearl` → `exp_orb`；珍珠与赤甲粉；圆珠表面绕赤色潮纹，光泽温润 |
| 苇泽 | 拖锚船长<br>`Monsters/Abyssal/DrownedCaptain` | 专属 | 船长锈锚扣<br>`spoil_captain_anchor_clasp` | 16% | 1 | 480 | `anchor`；锈铁与湿绳；小锚与断环咬合成扣，缠着湿麻绳 |
| 苇泽 | 拖锚船长<br>`Monsters/Abyssal/DrownedCaptain` | 遗留 | 船长缆绳结<br>`trace_captain_rope_knot` | 12% | 10–20 | 18 | `trace_captain_rope_knot` → `exp_rope`；湿麻绳与海藻；粗绳打成双股结，缝隙夹海藻 |
| 苇泽 | 拖锚船长<br>`Monsters/Abyssal/DrownedCaptain` | 秘藏 | 船长潮汐罗盘<br>`relic_captain_tide_compass` | 1% | 1 | 960 | `relic_captain_tide_compass` → `exp_ring`；铜壳与磁针；小圆盘刻潮位，指针永远偏向海 |
| 苇泽 | 渊猎<br>`Monsters/Abyssal/DeepseaHunter` | 专属 | 渊猎鱼骨叉<br>`spoil_hunter_bone_trident` | 15% | 1 | 480 | `trident`；海兽骨与铜线；三股骨叉长短不一，叉根缠青铜线 |
| 苇泽 | 渊猎<br>`Monsters/Abyssal/DeepseaHunter` | 遗留 | 渊猎倒钩<br>`trace_hunter_barb` | 11% | 10–20 | 18 | `trace_hunter_barb` → `exp_claw`；海兽骨与铜丝；弯骨倒钩缠细铜丝，钩尖向内 |
| 苇泽 | 渊猎<br>`Monsters/Abyssal/DeepseaHunter` | 秘藏 | 渊猎听潮骨<br>`relic_hunter_tide_bone` | 1% | 1 | 960 | `relic_hunter_tide_bone` → `exp_bone`；鲸骨与孔洞；空心白骨开三孔，末端磨得光滑 |
| 苇泽 | 海妖<br>`Monsters/Abyssal/Siren` | 专属 | 海妖裂音贝<br>`spoil_siren_cracked_shell` | 14% | 1 | 480 | `shell`；贝母与细裂纹；扇贝壳面展开，中央裂缝形成声波状纹路 |
| 苇泽 | 海妖<br>`Monsters/Abyssal/Siren` | 遗留 | 海妖泡沫珠<br>`trace_siren_foam_pearl` | 10% | 10–20 | 18 | `trace_siren_foam_pearl` → `exp_orb`；泡沫与贝母；两颗半透明小珠裹着虹色薄膜 |
| 苇泽 | 海妖<br>`Monsters/Abyssal/Siren` | 秘藏 | 海妖回声音叉<br>`relic_siren_echo_fork` | 1% | 1 | 960 | `relic_siren_echo_fork` → `tuning_fork`；音银与贝线；双股音叉缠贝线，一股略向外弯 |
| 菌窟 | 藤壶石巨<br>`Monsters/Abyssal/BarnacleGolem` | 专属 | 藤壶石巨甲片<br>`spoil_barnacle_armor` | 18% | 1 | 720 | `barnacle`；石甲与藤壶壳；不规则石片上叠着三枚环状藤壶 |
| 菌窟 | 藤壶石巨<br>`Monsters/Abyssal/BarnacleGolem` | 遗留 | 藤壶石巨苔衣<br>`trace_barnacle_moss_coat` | 14% | 10–20 | 26 | `trace_barnacle_moss_coat` → `exp_cloth`；苔衣与石粉；灰绿薄苔叠成甲片形，边缘掉石粉 |
| 菌窟 | 藤壶石巨<br>`Monsters/Abyssal/BarnacleGolem` | 秘藏 | 藤壶石巨心壳<br>`relic_barnacle_heart_shell` | 1% | 1 | 1440 | `relic_barnacle_heart_shell` → `exp_shell`；心壳与白垩；厚壳围成空心小室，内层泛珠光 |
| 菌窟 | 烂泥怪<br>`Monsters/Swamp/MireFiend` | 专属 | 烂泥靴印石<br>`spoil_mire_bootprint` | 16% | 1 | 720 | `bootprint`；干泥与靴钉痕；扁平泥块中央凹下鞋印，边缘掉两小角 |
| 菌窟 | 烂泥怪<br>`Monsters/Swamp/MireFiend` | 遗留 | 烂泥咕噜泡<br>`trace_mire_bubble` | 12% | 10–20 | 26 | `trace_mire_bubble` → `exp_orb`；泥膜与沼气；两颗泥膜泡大小不同，表面哑光 |
| 菌窟 | 烂泥怪<br>`Monsters/Swamp/MireFiend` | 秘藏 | 烂泥藏靴钉<br>`relic_mire_hidden_nail` | 1% | 1 | 1440 | `relic_mire_hidden_nail` → `exp_tool`；靴钉与干泥；弯靴钉包在小泥壳中，钉尖露出 |
| 菌窟 | 喷墨章<br>`Monsters/Abyssal/Krakenspawn` | 专属 | 喷墨章墨囊<br>`spoil_kraken_ink_sac` | 15% | 1 | 720 | `pouch`；软囊与木塞；鼓起的小墨囊用木塞封口，外系双圈绳 |
| 菌窟 | 喷墨章<br>`Monsters/Abyssal/Krakenspawn` | 遗留 | 喷墨章触腕结<br>`trace_kraken_wrist_knot` | 11% | 10–20 | 26 | `trace_kraken_wrist_knot` → `exp_rope`；软腕与墨膜；灰紫触腕绕成小圈，末端自然打结 |
| 菌窟 | 喷墨章<br>`Monsters/Abyssal/Krakenspawn` | 秘藏 | 喷墨章夜光墨<br>`relic_kraken_glow_ink` | 1% | 1 | 1440 | `relic_kraken_glow_ink` → `exp_vial`；夜光墨与木塞；墨瓶内浮着蓝绿光点，瓶塞缠绳 |
| 菌窟 | 唤潮祭司<br>`Monsters/Abyssal/TideCaller` | 专属 | 唤潮珊瑚枝<br>`spoil_tide_coral_branch` | 14% | 1–2 | 720 | `coral`；潮珊瑚与银沙；珊瑚分三杈向上生长，凹槽嵌细银沙 |
| 菌窟 | 唤潮祭司<br>`Monsters/Abyssal/TideCaller` | 遗留 | 唤潮泡沫螺<br>`trace_tide_foam_conch` | 10% | 10–20 | 26 | `trace_tide_foam_conch` → `exp_shell`；螺壳与泡沫；小螺壳泛白，壳口托一圈泡沫 |
| 菌窟 | 唤潮祭司<br>`Monsters/Abyssal/TideCaller` | 秘藏 | 唤潮引潮铃<br>`relic_tide_calling_bell` | 1% | 1 | 1440 | `relic_tide_calling_bell` → `exp_bell`；潮铜与贝舌；小铜铃以薄贝作舌，铃口刻浪纹 |
| 晶洞 | 魔眼<br>`Monsters/Void/VoidBehemoth` | 专属 | 魔眼吸附瞳<br>`spoil_behemoth_eye` | 18% | 1 | 1080 | `eye`；瞳晶与铜托；竖瞳晶珠嵌在八齿铜托中，背面有细槽 |
| 晶洞 | 魔眼<br>`Monsters/Void/VoidBehemoth` | 遗留 | 魔眼睫毛针<br>`trace_behemoth_lash` | 14% | 10–20 | 40 | `trace_behemoth_lash` → `exp_blade`；睫毛与瞳晶粉；三根弯针束在一起，尖端泛紫光 |
| 晶洞 | 魔眼<br>`Monsters/Void/VoidBehemoth` | 秘藏 | 魔眼聚焦晶<br>`relic_behemoth_focus_lens` | 1% | 1 | 2160 | `relic_behemoth_focus_lens` → `lens`；瞳晶与八齿托；厚镜片套八齿小托，中央聚一光点 |
| 晶洞 | 螳魔<br>`Monsters/Void/RiftStalker` | 专属 | 螳魔裂空镰<br>`spoil_rift_sickle` | 16% | 1 | 1080 | `sickle`；虚空镰刃与皮柄；弯月镰刃斜置，刃尖留一道错位裂口 |
| 晶洞 | 螳魔<br>`Monsters/Void/RiftStalker` | 遗留 | 螳魔刃鞘<br>`trace_rift_blade_sheath` | 12% | 10–20 | 40 | `trace_rift_blade_sheath` → `exp_blade`；软甲与虚空纤维；弯长薄片中间内凹，边缘细如刀口 |
| 晶洞 | 螳魔<br>`Monsters/Void/RiftStalker` | 秘藏 | 螳魔裂隙复眼<br>`relic_rift_compound_eye` | 1% | 1 | 2160 | `relic_rift_compound_eye` → `exp_orb`；复眼晶与紫膜；多面小晶珠映出错位光斑 |
| 晶洞 | 幻魔<br>`Monsters/Void/Trickster` | 专属 | 幻魔笑脸面<br>`spoil_trickster_grin_mask` | 15% | 1 | 1080 | `mask`；薄木与紫漆；半脸面具只画一只眼和过宽的弧笑 |
| 晶洞 | 幻魔<br>`Monsters/Void/Trickster` | 遗留 | 幻魔假票根<br>`trace_trickster_ticket` | 11% | 10–20 | 40 | `trace_trickster_ticket` → `exp_tag`；戏票与紫墨；半张票根写满错位座位号 |
| 晶洞 | 幻魔<br>`Monsters/Void/Trickster` | 秘藏 | 幻魔千面薄片<br>`relic_trickster_face_film` | 1% | 1 | 2160 | `relic_trickster_face_film` → `mask`；薄木与笑脸漆；极薄半面片叠出两张不同笑脸 |
| 晶洞 | 星蛛<br>`Monsters/Void/CosmicWeaver` | 专属 | 星蛛引光线<br>`spoil_weaver_star_thread` | 14% | 1 | 1080 | `spool`；星光丝与黑木轴；黑木线轴斜绕三圈亮丝，末端牵出小星结 |
| 晶洞 | 星蛛<br>`Monsters/Void/CosmicWeaver` | 遗留 | 星蛛结网扣<br>`trace_weaver_net_clasp` | 10% | 10–20 | 40 | `trace_weaver_net_clasp` → `exp_ring`；黑银与星丝；小环缠三圈亮丝，留一处活扣 |
| 晶洞 | 星蛛<br>`Monsters/Void/CosmicWeaver` | 秘藏 | 星蛛捕星瓶<br>`relic_weaver_star_bottle` | 1% | 1 | 2160 | `relic_weaver_star_bottle` → `exp_vial`；星砂与黑玻璃；黑瓶里浮一颗小星，瓶口结亮丝 |
| 霜林 | 掘墓鬼<br>`Monsters/Undead/GraveDigger` | 专属 | 掘墓空白碑<br>`spoil_gravedigger_blank_stele` | 18% | 1 | 1620 | `stele`；青石与白粉笔；圆顶小石碑立在碎土上，正面留白无字 |
| 霜林 | 掘墓鬼<br>`Monsters/Undead/GraveDigger` | 遗留 | 掘墓碎棺钉<br>`trace_gravedigger_coffin_nail` | 14% | 10–20 | 59 | `trace_gravedigger_coffin_nail` → `exp_tool`；棺钉与木屑；两枚弯钉缠着薄木屑 |
| 霜林 | 掘墓鬼<br>`Monsters/Undead/GraveDigger` | 秘藏 | 掘墓无名墓土<br>`relic_gravedigger_nameless_soil` | 1% | 1 | 3240 | `relic_gravedigger_nameless_soil` → `exp_pouch`；墓土与白纸条；小土包插空白纸条，绳结整齐 |
| 霜林 | 四臂骨镰<br>`Monsters/Undead/BoneReaper` | 专属 | 四镰连环骨节<br>`spoil_reaper_arm_joint` | 16% | 1 | 1620 | `bone_chain`；白骨与铁环；四枚骨节由铁环错向串联，形如小风车 |
| 霜林 | 四臂骨镰<br>`Monsters/Undead/BoneReaper` | 遗留 | 四镰磨刀布<br>`trace_reaper_whetcloth` | 12% | 10–20 | 59 | `trace_reaper_whetcloth` → `exp_cloth`；粗布与铁粉；灰布带四道平行擦痕，附细铁粉 |
| 霜林 | 四臂骨镰<br>`Monsters/Undead/BoneReaper` | 秘藏 | 四镰回旋骨刃<br>`relic_reaper_spin_blade` | 1% | 1 | 3240 | `relic_reaper_spin_blade` → `exp_blade`；骨刃与铁环；四片短骨刃绕中心铁环展开 |
| 霜林 | 御刃灵<br>`Monsters/Undead/BladeCaller` | 专属 | 御刃锈刀束<br>`spoil_caller_rust_blades` | 15% | 1–2 | 1620 | `knives`；锈刀与布条；三片破刀背对背扎成束，布结下垂 |
| 霜林 | 御刃灵<br>`Monsters/Undead/BladeCaller` | 遗留 | 御刃吞锋布<br>`trace_caller_blade_cloth` | 11% | 10–20 | 59 | `trace_caller_blade_cloth` → `exp_cloth`；软革与刀油；旧革留多道细刀痕，表面油亮 |
| 霜林 | 御刃灵<br>`Monsters/Undead/BladeCaller` | 秘藏 | 御刃鸣刀铃<br>`relic_caller_blade_bell` | 1% | 1 | 3240 | `relic_caller_blade_bell` → `exp_bell`；刀钢与细链；小铃形似刀镡，铃舌是一截薄刃 |
| 霜林 | 魇<br>`Monsters/Undead/Wraith` | 专属 | 魇的空门钥<br>`spoil_wraith_door_key` | 14% | 1 | 1620 | `ghost_key`；幽银与雾琉璃；半透明钥匙没有齿，匙柄是一道门洞 |
| 霜林 | 魇<br>`Monsters/Undead/Wraith` | 遗留 | 魇的冷灰<br>`trace_wraith_cold_ash` | 10% | 10–20 | 59 | `trace_wraith_cold_ash` → `exp_pouch`；冷灰与纸包；三角纸包盛细白灰，封口发蓝 |
| 霜林 | 魇<br>`Monsters/Undead/Wraith` | 秘藏 | 魇的引路灯<br>`relic_wraith_guide_lantern` | 1% | 1 | 3240 | `relic_wraith_guide_lantern` → `lantern`；雾玻璃与幽银；细骨灯架托蓝白灯芯，无灯油 |
| 雪岭 | 肉山<br>`Monsters/Undead/Abomination` | 专属 | 肉山补丁锅盾<br>`spoil_abomination_pot_patch` | 18% | 1 | 2430 | `pot_lid`；锅盖铁与粗线；歪圆锅盖打两块补丁，中央把手缝粗线 |
| 雪岭 | 肉山<br>`Monsters/Undead/Abomination` | 遗留 | 肉山粗缝线<br>`trace_abomination_suture` | 14% | 10–20 | 89 | `trace_abomination_suture` → `exp_rope`；粗线与软革；粗线穿两枚弯针，末端打结 |
| 雪岭 | 肉山<br>`Monsters/Undead/Abomination` | 秘藏 | 肉山拼合铆心<br>`relic_abomination_rivet_heart` | 1% | 1 | 4860 | `relic_abomination_rivet_heart` → `exp_gear`；铆铁与皮带；圆铆钉串三层皮带，中心轻颤 |
| 雪岭 | 爆酸幼虫<br>`Monsters/Void/VoidLarva` | 专属 | 爆酸幼虫壳<br>`spoil_larva_acid_husk` | 16% | 1–2 | 2430 | `husk`；酸壳与雪粉；分节空壳蜷成弓形，边缘沾一点白雪 |
| 雪岭 | 爆酸幼虫<br>`Monsters/Void/VoidLarva` | 遗留 | 幼虫酸晶粒<br>`trace_larva_acid_grit` | 12% | 10–20 | 89 | `trace_larva_acid_grit` → `exp_orb`；酸晶与雪粉；黄绿晶粒表面覆薄雪 |
| 雪岭 | 爆酸幼虫<br>`Monsters/Void/VoidLarva` | 秘藏 | 幼虫未爆酸囊<br>`relic_larva_unburst_sac` | 1% | 1 | 4860 | `relic_larva_unburst_sac` → `exp_vial`；软囊与酸液；透明小囊分层盛酸液，口部收缩 |
| 雪岭 | 提灯鱼<br>`Monsters/Abyssal/AnglerCultist` | 专属 | 提灯鱼冷光灯<br>`spoil_angler_cold_lantern` | 15% | 1 | 2430 | `lantern`；冷光脂与鱼骨；小鱼骨挑着垂灯，灯罩像一枚水滴 |
| 雪岭 | 提灯鱼<br>`Monsters/Abyssal/AnglerCultist` | 遗留 | 提灯鱼鳍骨<br>`trace_angler_fin_bone` | 11% | 10–20 | 89 | `trace_angler_fin_bone` → `exp_bone`；鳍骨与冷光脂；细骨呈扇形展开，根部沾冷光 |
| 雪岭 | 提灯鱼<br>`Monsters/Abyssal/AnglerCultist` | 秘藏 | 提灯鱼深雪灯油<br>`relic_angler_snow_oil` | 1% | 1 | 4860 | `relic_angler_snow_oil` → `exp_vial`；灯油与冰晶；小瓶油液不流动，瓶底有雪花纹 |
| 雪岭 | 霜巫妖<br>`Monsters/Undead/Lich` | 专属 | 霜巫妖冰冕<br>`spoil_lich_ice_crown` | 14% | 1 | 2430 | `ice_crown`；霜晶与旧银；五尖冰冠高低错落，底圈有旧银镶边 |
| 雪岭 | 霜巫妖<br>`Monsters/Undead/Lich` | 遗留 | 霜巫妖冻咒纸<br>`trace_lich_frozen_hex` | 10% | 10–20 | 89 | `trace_lich_frozen_hex` → `exp_tag`；咒纸与霜晶；薄纸冻得微卷，字迹覆白霜 |
| 雪岭 | 霜巫妖<br>`Monsters/Undead/Lich` | 秘藏 | 霜巫妖寒心瓶<br>`relic_lich_cold_heart` | 1% | 1 | 4860 | `relic_lich_cold_heart` → `exp_vial`；寒晶与旧银；银箍小瓶装蓝色寒晶，外壁无霜 |
| 岩谷 | 喷火铁炉<br>`Monsters/Clockwork/FlameAutomaton` | 专属 | 铁炉小炉门<br>`spoil_automaton_furnace_door` | 18% | 1 | 3600 | `furnace`；铸铁与耐热胶泥；方形拱顶炉门带格栅，门缝透出橙光 |
| 岩谷 | 喷火铁炉<br>`Monsters/Clockwork/FlameAutomaton` | 遗留 | 铁炉耐热垫<br>`trace_automaton_heat_pad` | 14% | 10–20 | 132 | `trace_automaton_heat_pad` → `exp_cloth`；耐热布与胶泥；厚方垫压出格栅印，四角耐焦 |
| 岩谷 | 喷火铁炉<br>`Monsters/Clockwork/FlameAutomaton` | 秘藏 | 铁炉恒温火芯<br>`relic_automaton_constant_core` | 1% | 1 | 7200 | `relic_automaton_constant_core` → `exp_flame`；火芯与铸铁壳；橙色火芯包灰铁薄片，火焰笔直 |
| 岩谷 | 喷火狱犬<br>`Monsters/Inferno/Hellhound` | 专属 | 狱犬焦牙<br>`spoil_hellhound_charred_fang` | 16% | 1 | 3600 | `fang`；焦骨与火山釉；弯牙尖端焦黑，根部流下一道火釉 |
| 岩谷 | 喷火狱犬<br>`Monsters/Inferno/Hellhound` | 遗留 | 狱犬灰烬爪套<br>`trace_hellhound_ash_claw` | 12% | 10–20 | 132 | `trace_hellhound_ash_claw` → `exp_claw`；焦革与火山灰；弯爪套包焦黑软革，灰中透红 |
| 岩谷 | 喷火狱犬<br>`Monsters/Inferno/Hellhound` | 秘藏 | 狱犬余焰涎珠<br>`relic_hellhound_ember_saliva` | 1% | 1 | 7200 | `relic_hellhound_ember_saliva` → `exp_orb`；涎晶与火釉；两颗红褐圆珠内封细小火线 |
| 岩谷 | 窜天鬼<br>`Monsters/Inferno/FireImp` | 专属 | 窜天鬼火星尾<br>`spoil_imp_comet_tail` | 15% | 1–2 | 3600 | `comet`；火绒与炭丝；弯曲火绒拖着三条短尾，末端结炭珠 |
| 岩谷 | 窜天鬼<br>`Monsters/Inferno/FireImp` | 遗留 | 窜天鬼黑炭角<br>`trace_imp_charcoal_horn` | 11% | 10–20 | 132 | `trace_imp_charcoal_horn` → `horn`；炭角与火粉；小弯角像烧透木炭，尖端橙亮 |
| 岩谷 | 窜天鬼<br>`Monsters/Inferno/FireImp` | 秘藏 | 窜天鬼藏火瓶<br>`relic_imp_fire_bottle` | 1% | 1 | 7200 | `relic_imp_fire_bottle` → `exp_vial`；耐火玻璃与炭塞；小瓶塞黑炭，瓶内火舌向上倒卷 |
| 岩谷 | 火鞭姬<br>`Monsters/Inferno/FlameDancer` | 专属 | 火鞭余焰梢<br>`spoil_dancer_whip_tip` | 14% | 1 | 3600 | `whip`；焰革与铜穗；长鞭梢弯成问号，铜穗里封着一点明焰 |
| 岩谷 | 火鞭姬<br>`Monsters/Inferno/FlameDancer` | 遗留 | 火鞭姬铜舞踝铃<br>`trace_dancer_ankle_bell` | 10% | 10–20 | 132 | `trace_dancer_ankle_bell` → `exp_bell`；舞铜与红绳；小铃成对系红绳，铃面有擦痕 |
| 岩谷 | 火鞭姬<br>`Monsters/Inferno/FlameDancer` | 秘藏 | 火鞭姬不熄火缎<br>`relic_dancer_fire_ribbon` | 1% | 1 | 7200 | `relic_dancer_fire_ribbon` → `exp_cloth`；火缎与铜丝；红缎折成回旋舞步，边缘嵌铜丝 |
| 古垒 | 硫魔<br>`Monsters/Inferno/BrimstoneDemon` | 专属 | 硫魔黑炎角<br>`spoil_brimstone_black_horn` | 18% | 1 | 5400 | `horn`；黑角与硫晶；弯角分两叉，根部嵌一粒黄硫晶 |
| 古垒 | 硫魔<br>`Monsters/Inferno/BrimstoneDemon` | 遗留 | 硫魔灼痕石<br>`trace_brimstone_scorch_stone` | 14% | 10–20 | 198 | `trace_brimstone_scorch_stone` → `exp_stone`；硫石与灼痕；黄石表面留黑色掌印，边缘龟裂 |
| 古垒 | 硫魔<br>`Monsters/Inferno/BrimstoneDemon` | 秘藏 | 硫魔封存黑焰<br>`relic_brimstone_sealed_flame` | 1% | 1 | 10800 | `relic_brimstone_sealed_flame` → `exp_flame`；黑焰与硫晶壳；黑色火芯被黄色晶壳包住 |
| 古垒 | 齿轮猎豹<br>`Monsters/Clockwork/GearProwler` | 专属 | 猎豹发条尾<br>`spoil_prowler_spring_tail` | 16% | 1 | 5400 | `gear_tail`；齿轮钢与弹簧；三节齿轮连成兽尾，末端卷起细弹簧 |
| 古垒 | 齿轮猎豹<br>`Monsters/Clockwork/GearProwler` | 遗留 | 猎豹爪齿轮<br>`trace_prowler_claw_gear` | 12% | 10–20 | 198 | `trace_prowler_claw_gear` → `exp_gear`；齿轮钢与爪尖；小齿轮外缘伸出四枚短爪 |
| 古垒 | 齿轮猎豹<br>`Monsters/Clockwork/GearProwler` | 秘藏 | 猎豹追风发条<br>`relic_prowler_wind_spring` | 1% | 1 | 10800 | `relic_prowler_wind_spring` → `gear_tail`；发条钢与薄铜；细长发条卷成奔兽轮廓，尾端上翘 |
| 古垒 | 裂隙触手<br>`Monsters/Void/AbyssTentacle` | 专属 | 裂隙触手吸盘<br>`spoil_abyss_suction_cup` | 15% | 1–2 | 5400 | `sucker`；软甲与虚空膜；偏心圆吸盘内套两轮薄膜，外缘带短刺 |
| 古垒 | 裂隙触手<br>`Monsters/Void/AbyssTentacle` | 遗留 | 触手倒刺膜<br>`trace_abyss_barbed_membrane` | 11% | 10–20 | 198 | `trace_abyss_barbed_membrane` → `exp_cloth`；软膜与细倒刺；紫灰薄膜边缘生短刺，中央透明 |
| 古垒 | 裂隙触手<br>`Monsters/Void/AbyssTentacle` | 秘藏 | 触手深渊原液<br>`relic_abyss_original_fluid` | 1% | 1 | 10800 | `relic_abyss_original_fluid` → `exp_vial`；原液与虚空膜；厚瓶内液体没有水平面，瓶口封膜 |
| 古垒 | 光盾蜂<br>`Monsters/Clockwork/ShieldDrone` | 专属 | 光盾蜂镜片<br>`spoil_drone_prism_lens` | 14% | 1 | 5400 | `lens`；棱镜与蜂翼铜框；六边镜片嵌在双翼框内，中央有折光刻线 |
| 古垒 | 光盾蜂<br>`Monsters/Clockwork/ShieldDrone` | 遗留 | 光盾蜂翼粉包<br>`trace_drone_wing_powder` | 10% | 10–20 | 198 | `trace_drone_wing_powder` → `exp_pouch`；翼粉与油纸；小纸包透出六边亮粉，折口整齐 |
| 古垒 | 光盾蜂<br>`Monsters/Clockwork/ShieldDrone` | 秘藏 | 光盾蜂反射心镜<br>`relic_drone_mirror_heart` | 1% | 1 | 10800 | `relic_drone_mirror_heart` → `lens`；心镜与蜂翼框；双层六边镜套小翼框，中心透亮 |

## 3. 首领纪念品、异闻与秘藏（10 种首领）

首通与再战分别判定，三类数量均为 1。纪念品与异闻保持首通必得；秘藏是额外的独立稀有奖励。首通资格在写入通关进度前计算。

| 区域 | 首领（视觉 ID） | 类别 | 物品（物品 ID） | 首通 | 再战 | 数量 | 基础寄售 | 轮廓、材质与绘制要点 |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| 风林 | 菌人<br>`Monsters/Swamp/FungalGiant` | 纪念品 | 菌人小斗笠<br>`souvenir_fungal_hat` | 100% | 12% | 1 | 12 | `mushroom`；菌盖与竹骨；菌褶斗笠配竹骨，伞缘缺一小口 |
| 风林 | 菌人<br>`Monsters/Swamp/FungalGiant` | 异闻 | 背篓菇语<br>`rumor_mushroom_basket` | 100% | 8% | 1 | 8 | `folded_note`；和纸与孢粉；折成背篓形的短笺，封口沾绿色孢粉 |
| 风林 | 菌人<br>`Monsters/Swamp/FungalGiant` | 秘藏 | 菌人祖菌瓶<br>`treasure_fungal_ancestor` | 1% | 1% | 1 | 18 | `treasure_fungal_ancestor` → `exp_vial`；祖菌与孢光；厚瓶装一朵小菌，瓶内浮绿光 |
| 秋原 | 石眸巨蜥<br>`Monsters/Swamp/Basilisk` | 纪念品 | 石眸镇纸<br>`souvenir_basilisk_scale` | 100% | 12% | 1 | 96 | `eye_stone`；石化鳞与铜座；眼形鳞片嵌在矮铜座中，瞳孔不反光 |
| 秋原 | 石眸巨蜥<br>`Monsters/Swamp/Basilisk` | 异闻 | 不眨眼赌约<br>`rumor_staring_wager` | 100% | 8% | 1 | 64 | `wager`；契纸与干墨；双栏契纸只按了一枚手印，另一栏空白 |
| 秋原 | 石眸巨蜥<br>`Monsters/Swamp/Basilisk` | 秘藏 | 石眸不瞬晶瞳<br>`treasure_basilisk_unblinking` | 1% | 1% | 1 | 144 | `treasure_basilisk_unblinking` → `eye`；晶瞳与石化膜；竖瞳晶珠嵌灰膜，目光凝在中央 |
| 古迹 | 紫晶像<br>`Monsters/Void/RiftColossus` | 纪念品 | 紫晶拳印板<br>`souvenir_rift_fist_slab` | 100% | 12% | 1 | 960 | `fist_slab`；古石与紫晶；方石板上凹下拳印，裂缝嵌紫晶 |
| 古迹 | 紫晶像<br>`Monsters/Void/RiftColossus` | 异闻 | 无头造物记<br>`rumor_headless_notes` | 100% | 8% | 1 | 640 | `booklet`；旧册与麻线；三页小册用麻线装订，封面画空白头框 |
| 古迹 | 紫晶像<br>`Monsters/Void/RiftColossus` | 秘藏 | 紫晶太古拳骨<br>`treasure_rift_ancient_knuckle` | 1% | 1% | 1 | 1440 | `treasure_rift_ancient_knuckle` → `exp_bone`；拳骨与古晶；粗拳骨嵌三粒紫晶，骨纹如裂谷 |
| 苇泽 | 九头毒蜥<br>`Monsters/Swamp/Hydra` | 纪念品 | 九首小齿冠<br>`souvenir_hydra_tooth_crown` | 100% | 12% | 1 | 1920 | `tooth_crown`；蜥牙与沼铜；九枚弯牙围成小冠，高低各不相同 |
| 苇泽 | 九头毒蜥<br>`Monsters/Swamp/Hydra` | 异闻 | 九头午餐簿<br>`rumor_hydra_menu` | 100% | 8% | 1 | 1280 | `menu`；册页与草绳；九格食单被不同笔迹涂改，系一根草绳 |
| 苇泽 | 九头毒蜥<br>`Monsters/Swamp/Hydra` | 秘藏 | 九首同心毒珠<br>`treasure_hydra_united_venom` | 1% | 1% | 1 | 2880 | `treasure_hydra_united_venom` → `exp_orb`；毒珠与九环纹；圆珠绕九道细环，中心颜色各异 |
| 菌窟 | 毒汤婆<br>`Monsters/Swamp/BogHag` | 纪念品 | 毒汤长柄勺<br>`souvenir_bog_spoon` | 100% | 12% | 1 | 2880 | `spoon`；药木与瓷釉；长柄木勺挂小瓷碗，勺面留绿色汤痕 |
| 菌窟 | 毒汤婆<br>`Monsters/Swamp/BogHag` | 异闻 | 免费养生茶单<br>`rumor_free_tea_menu` | 100% | 8% | 1 | 1920 | `tea_menu`；草纸与茶渍；狭长茶单印着空碗，角落晕开褐色茶渍 |
| 菌窟 | 毒汤婆<br>`Monsters/Swamp/BogHag` | 秘藏 | 毒汤婆秘制汤种<br>`treasure_bog_soup_culture` | 1% | 1% | 1 | 4320 | `treasure_bog_soup_culture` → `exp_vial`；汤种与药木塞；陶瓶里浮着小菌团，木塞刻汤勺 |
| 晶洞 | 吞星魔<br>`Monsters/Void/AstralDevourer` | 纪念品 | 吞星小餐盒<br>`souvenir_devourer_bento` | 100% | 12% | 1 | 4320 | `star_box`；黑漆与星银；方盒盖嵌四芒星，盒角像被咬掉一块 |
| 晶洞 | 吞星魔<br>`Monsters/Void/AstralDevourer` | 异闻 | 原路退回咒单<br>`rumor_returned_spell` | 100% | 8% | 1 | 2880 | `return_scroll`；符纸与朱印；卷纸两端朝同方向卷起，中间盖退回朱印 |
| 晶洞 | 吞星魔<br>`Monsters/Void/AstralDevourer` | 秘藏 | 吞星魔未消化星核<br>`treasure_devourer_star_core` | 1% | 1% | 1 | 6480 | `treasure_devourer_star_core` → `exp_orb`；星核与黑晶；多面黑核包一颗亮星，外壳有咬痕 |
| 霜林 | 哭丧女妖<br>`Monsters/Undead/Banshee` | 纪念品 | 哭丧哑音叉<br>`souvenir_banshee_tuning_fork` | 100% | 12% | 1 | 6480 | `tuning_fork`；哑银与黑缎；双股音叉一长一短，柄上系褪色的黑缎 |
| 霜林 | 哭丧女妖<br>`Monsters/Undead/Banshee` | 异闻 | 无处退场歌单<br>`rumor_no_exit_playlist` | 100% | 8% | 1 | 4320 | `playlist`；歌纸与泪墨；长条歌单被泪水浸出波纹，末尾打了叉 |
| 霜林 | 哭丧女妖<br>`Monsters/Undead/Banshee` | 秘藏 | 哭丧女妖寂静声带<br>`treasure_banshee_silence_cord` | 1% | 1% | 1 | 9720 | `treasure_banshee_silence_cord` → `exp_cloth`；银灰声带与黑缎；薄银带两端系黑缎，中段没有振动纹 |
| 雪岭 | 幽火死骑<br>`Monsters/Undead/DreadKnight` | 纪念品 | 幽火死骑面甲<br>`souvenir_dread_visage` | 100% | 12% | 1 | 9720 | `visor`；黑铁与幽火；尖面甲开窄缝，缝隙透一线幽蓝 |
| 雪岭 | 幽火死骑<br>`Monsters/Undead/DreadKnight` | 异闻 | 头盔闷火录<br>`rumor_helmet_heat_log` | 100% | 8% | 1 | 6480 | `logbook`；灰纸与蓝墨；方形小册夹着散热孔样纸，蓝墨记满日期 |
| 雪岭 | 幽火死骑<br>`Monsters/Undead/DreadKnight` | 秘藏 | 幽火死骑永夜缰环<br>`treasure_dread_night_rein` | 1% | 1% | 1 | 14580 | `treasure_dread_night_rein` → `exp_ring`；缰环与幽火；黑铁双环穿一线蓝火，扣舌完整 |
| 岩谷 | 行走火山<br>`Monsters/Inferno/MagmaColossus` | 纪念品 | 行走火山石芯<br>`souvenir_magma_core` | 100% | 12% | 1 | 14400 | `magma_core`；玄岩与熔金；多面黑石心裂成四瓣，熔金光从缝内透出 |
| 岩谷 | 行走火山<br>`Monsters/Inferno/MagmaColossus` | 异闻 | 起床气预报<br>`rumor_eruption_forecast` | 100% | 8% | 1 | 9600 | `forecast`；图纸与火山灰；折成四宫格的预报图，最后一格全被烧穿 |
| 岩谷 | 行走火山<br>`Monsters/Inferno/MagmaColossus` | 秘藏 | 行走火山初焰核<br>`treasure_magma_first_flame` | 1% | 1% | 1 | 21600 | `treasure_magma_first_flame` → `exp_flame`；初焰与玄岩壳；金橙火芯包多面玄岩，裂缝整齐 |
| 古垒 | 狱主<br>`Monsters/Inferno/PitLord` | 纪念品 | 狱主陨石门环<br>`souvenir_pit_meteor_knocker` | 100% | 12% | 1 | 21600 | `door_knocker`；陨铁与地狱铜；陨石块咬在粗门环上，环尾带小翼 |
| 古垒 | 狱主<br>`Monsters/Inferno/PitLord` | 异闻 | 岩谷改图令<br>`rumor_valley_map_edict` | 100% | 8% | 1 | 14400 | `map_edict`；地图纸与焦边；卷起的旧地图改了多条线，边缘被火星烧焦 |
| 古垒 | 狱主<br>`Monsters/Inferno/PitLord` | 秘藏 | 狱主无间印玺<br>`treasure_pit_abyss_seal` | 1% | 1% | 1 | 32400 | `treasure_pit_abyss_seal` → `exp_seal`；陨铁与地狱铜；方印刻双翼门纹，底部压火星 |

## 4. 区域共享拾遗（20 区共用 30 件）

后 10 区依次复用前 10 区的拾遗池，例如风隙对应风林，烬城对应古垒。区域池每场胜利有 20% 概率入池，只使用本关所属区域的三条记录。入池后按权重选中一件，权重合计 10000，所以下表有效概率已包含入池判定。区域条目不绑定敌人，也不受营火门槛影响。

| 区域 | 档位 | 物品（物品 ID） | 权重 | 整关有效概率 | 数量 | 基础寄售 | 轮廓、材质与绘制要点 |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| 风林 | 风物材料 | 风林压雾蕨<br>`regional_wind_pressed_fern` | 7500 | 15% | 2–5 | 2 | `regional_wind_pressed_fern` → `exp_stone`；雾蕨与和纸；羽状蕨叶压在薄纸间，叶脉凝着细小水珠 |
| 风林 | 精细物件 | 风林香脂块<br>`regional_wind_resin` | 2000 | 4% | 1–2 | 8 | `regional_wind_resin` → `exp_stone`；松脂与软木封；琥珀色香脂切成小方块，木封留有年轮 |
| 风林 | 区域珍藏 | 候鸟风向标<br>`regional_wind_bird_dial` | 500 | 1% | 1 | 20 | `regional_wind_bird_dial` → `exp_stone`；轻铜与鸟羽；鸟形铜片立在小型方位座上，尾羽指向来风 |
| 秋原 | 风物材料 | 秋原金谷壳<br>`regional_amber_husk` | 7500 | 15% | 2–5 | 7 | `regional_amber_husk` → `exp_stone`；谷壳与薄金粉；数枚饱满谷壳叠成禾束，壳尖染暖金色 |
| 秋原 | 精细物件 | 秋原蜂巢蜡<br>`regional_amber_bee_wax` | 2000 | 4% | 1–2 | 22 | `regional_amber_bee_wax` → `exp_stone`；蜂蜡与蜜渍线；六边蜡块留着蜂房压纹，细线捆住一角 |
| 秋原 | 区域珍藏 | 追日铜盘<br>`regional_amber_sun_disc` | 500 | 1% | 1 | 72 | `regional_amber_sun_disc` → `exp_stone`；磨铜与麦珐琅；浅铜盘刻放射芒纹，中央嵌一粒麦色珐琅 |
| 古迹 | 风物材料 | 古迹残字砖<br>`regional_ruin_letter_tile` | 7500 | 15% | 2–5 | 72 | `regional_ruin_letter_tile` → `exp_stone`；字砖与矿墨；断砖只留半个古字，刻痕填着深色矿墨 |
| 古迹 | 精细物件 | 测绘印蜡<br>`regional_ruin_survey_wax` | 2000 | 4% | 1–2 | 216 | `regional_ruin_survey_wax` → `exp_stone`；印蜡与银石粉；扁圆印蜡压有纵横测线，边缘掺银灰粉 |
| 古迹 | 区域珍藏 | 古迹星轨仪<br>`regional_ruin_astrolabe` | 500 | 1% | 1 | 720 | `regional_ruin_astrolabe` → `exp_stone`；旧银与星蓝玻；多层细环围抱蓝色小盘，刻度沿斜轨排列 |
| 苇泽 | 风物材料 | 苇泽韧苇丝<br>`regional_reed_fiber` | 7500 | 15% | 2–5 | 144 | `regional_reed_fiber` → `exp_stone`；苇纤维与草绳；青白苇丝理成细束，两端用深绿草绳扎紧 |
| 苇泽 | 精细物件 | 苇泽鱼胶<br>`regional_reed_fish_glue` | 2000 | 4% | 1–2 | 432 | `regional_reed_fish_glue` → `exp_stone`；鱼鳔胶与浅陶；浅陶小碟盛半透明胶片，表面留细波纹 |
| 苇泽 | 区域珍藏 | 潮汐木符<br>`regional_reed_tide_token` | 500 | 1% | 1 | 1440 | `regional_reed_tide_token` → `exp_stone`；浸水木与贝线；弧形木牌刻三道潮线，穿孔系一枚小贝 |
| 菌窟 | 风物材料 | 菌窟孢纹纸<br>`regional_fungal_spore_print` | 7500 | 15% | 2–5 | 216 | `regional_fungal_spore_print` → `exp_stone`；孢粉与薄纤维纸；圆纸留下放射状孢纹，边缘散布细小褐点 |
| 菌窟 | 精细物件 | 菌丝养蜡<br>`regional_fungal_culture_wax` | 2000 | 4% | 1–2 | 648 | `regional_fungal_culture_wax` → `exp_stone`；菌蜡与木培养片；乳白养蜡包着薄木片，表面爬开浅色菌纹 |
| 菌窟 | 区域珍藏 | 月光孢子<br>`regional_fungal_moon_spore` | 500 | 1% | 1 | 2160 | `regional_fungal_moon_spore` → `exp_stone`；孢囊与月光膜；薄透小囊含一粒冷光孢子，细柄微微弯曲 |
| 晶洞 | 风物材料 | 晶洞折光砂<br>`regional_crystal_cutting_dust` | 7500 | 15% | 2–5 | 324 | `regional_crystal_cutting_dust` → `exp_stone`；晶砂与麂皮袋；三角晶砂散在小皮垫上，各自折出不同亮色 |
| 晶洞 | 精细物件 | 谐振晶线<br>`regional_crystal_resonance_wire` | 2000 | 4% | 1–2 | 972 | `regional_crystal_resonance_wire` → `exp_stone`；晶丝与铜线轴；细晶线绕成双股线轴，尾端连一枚小铜扣 |
| 晶洞 | 区域珍藏 | 星核棱镜<br>`regional_crystal_star_prism` | 500 | 1% | 1 | 3240 | `regional_crystal_star_prism` → `exp_stone`；星晶与黑银托；多面棱镜嵌在黑银托中，中心封着一点星光 |
| 霜林 | 风物材料 | 霜林雪松针<br>`regional_frost_pine_needle` | 7500 | 15% | 2–5 | 486 | `regional_frost_pine_needle` → `exp_stone`；雪松针与薄霜；硬挺松针束成扇形，针尖覆一线白霜 |
| 霜林 | 精细物件 | 防冻树脂膏<br>`regional_frost_warming_salve` | 2000 | 4% | 1–2 | 1458 | `regional_frost_warming_salve` → `exp_stone`；树脂膏与角盒；圆角盒盛乳白膏体，盒盖压着松枝纹 |
| 霜林 | 区域珍藏 | 冰针罗盘<br>`regional_frost_ice_compass` | 500 | 1% | 1 | 4860 | `regional_frost_ice_compass` → `exp_stone`；寒冰针与霜银；透蓝磁针浮在霜银圆盘上，北端呈细雪晶 |
| 雪岭 | 风物材料 | 雪岭寒铁屑<br>`regional_snow_iron_filing` | 7500 | 15% | 2–5 | 729 | `regional_snow_iron_filing` → `exp_stone`；寒铁屑与磁石；蓝黑铁屑吸附在小磁石上，排成细密弧纹 |
| 雪岭 | 精细物件 | 雪岭登山扣<br>`regional_snow_climbing_clasp` | 2000 | 4% | 1–2 | 2187 | `regional_snow_climbing_clasp` → `exp_stone`；寒钢与皮垫；双环登山扣带锁舌，握持处缠着防滑皮垫 |
| 雪岭 | 区域珍藏 | 登顶徽章<br>`regional_snow_summit_badge` | 500 | 1% | 1 | 7290 | `regional_snow_summit_badge` → `exp_stone`；雪银与山珐琅；山峰形徽章覆雪白银边，背面留登顶刻痕 |
| 岩谷 | 风物材料 | 岩谷多孔焦石<br>`regional_basalt_cinder` | 7500 | 15% | 2–5 | 1080 | `regional_basalt_cinder` → `exp_stone`；玄武岩与火山灰；黑红焦石布满气孔，断口仍透暗橙色 |
| 岩谷 | 精细物件 | 耐火铆钉<br>`regional_basalt_heat_rivet` | 2000 | 4% | 1–2 | 3240 | `regional_basalt_heat_rivet` → `exp_stone`；耐火钢与陶环；粗短铆钉套着灰陶环，钉帽有十字热纹 |
| 岩谷 | 区域珍藏 | 熔流封印<br>`regional_basalt_lava_seal` | 500 | 1% | 1 | 10800 | `regional_basalt_lava_seal` → `exp_stone`；熔岩玻与玄铁；黑亮印面凝着橙红流纹，玄铁印柄粗短 |
| 古垒 | 风物材料 | 古垒旧箭簇<br>`regional_fort_arrowhead` | 7500 | 15% | 2–5 | 1620 | `regional_fort_arrowhead` → `exp_stone`；旧铁与缠柄麻；三菱箭簇带磨钝刃口，根部缠一小段旧麻 |
| 古垒 | 精细物件 | 古垒军令签<br>`regional_fort_signal_tab` | 2000 | 4% | 1–2 | 4860 | `regional_fort_signal_tab` → `exp_stone`；漆木与朱印；窄木签写简化军令，末端押半枚朱印 |
| 古垒 | 区域珍藏 | 残军旗<br>`regional_fort_standard_fragment` | 500 | 1% | 1 | 16200 | `regional_fort_standard_fragment` → `exp_stone`；旧军绸与断旗杆；破损军旗卷在断杆上，中央纹章仍可辨认 |

## 5. 通用补给与首领可用物品池

通用池每场胜利有 18% 概率入池，首领可用物品池每场首领胜利有 35% 概率入池。入池后按当前区域和营火过滤条目，再按权重选中一件；同种物品若从两个池同时出现，数量相加。秘银不在任何池内。

| 池 | 物品（物品 ID） | 权重 | 最低区域 | 营火 | 数量 | 基础寄售 |
| --- | --- | ---: | --- | --- | ---: | ---: |
| 通用补给 | 祈材线香<br>`weather_incense` | 20 | 风林 | Lv 1 | 1 | 38 |
| 通用补给 | 松木捆<br>`timber_bundle` | 18 | 风林 | Lv 1 | 1 | 22 |
| 通用补给 | 茶叶礼盒<br>`uji_tea_box` | 12 | 风林 | Lv 1 | 1 | 32 |
| 通用补给 | 点心礼盒<br>`wagashi_box` | 10 | 风林 | Lv 1 | 1 | 46 |
| 通用补给 | 招财符<br>`fortune_omamori` | 8 | 风林 | Lv 1 | 1 | 54 |
| 通用补给 | 材料箱<br>`artisan_crate` | 8 | 秋原 | Lv 2 | 1 | 76 |
| 通用补给 | 刀铭省料砂<br>`temper_sand` | 7 | 秋原 | Lv 2 | 1 | 72 |
| 通用补给 | 加速沙漏<br>`sandglass` | 6 | 秋原 | Lv 1 | 1 | 58 |
| 首领可用物品 | 寻宝符<br>`swift_edict` | 18 | 古迹 | Lv 3 | 1 | 92 |
| 首领可用物品 | 护油战鼓<br>`war_drum_order` | 18 | 秋原 | Lv 2 | 1 | 68 |
| 首领可用物品 | 招贤帖<br>`recruit_invite` | 16 | 风林 | Lv 1 | 1 | 62 |
| 首领可用物品 | 加速沙漏<br>`sandglass` | 16 | 风林 | Lv 1 | 1 | 58 |
| 首领可用物品 | 材料箱<br>`artisan_crate` | 14 | 秋原 | Lv 2 | 1 | 76 |
| 首领可用物品 | 招财符<br>`fortune_omamori` | 10 | 风林 | Lv 1 | 1 | 54 |
| 首领可用物品 | 刀铭省料砂<br>`temper_sand` | 8 | 秋原 | Lv 2 | 1 | 72 |
| 首领可用物品 | 救伤药包<br>`field_medkit` | 12 | 秋原 | Lv 2 | 1 | 82 |
| 首领可用物品 | 行商货签<br>`merchant_order_tag` | 12 | 风林 | Lv 1 | 1 | 64 |
| 首领可用物品 | 花见食盒<br>`hanami_bento` | 12 | 风林 | Lv 1 | 1 | 60 |

## 6. 外观与价格维护

- 180 件战利品都有独立 `shape` 标识、材质、主色、辅色和绘制要点。`base` 选择参数化轮廓族，`tools/icons/spoil_icon_refinement.py` 按稳定 `shape` 补画专属结构和材质纹样；30 件区域物品另由 `tools/icons/regional_spoil_icons.py` 绘制完整轮廓。旧记录中的 `variant` 只保留数据兼容，不再用外围观记参与绘制。
- 当前为程序绘制的 **32 像素精修图集**：同族保留统一配色，以器物本体、内部结构和材质高光区分；纸张、布料、金属、玻璃、骨石分别处理，所有格子均有独立像素结果。后续改稿保留物品 ID 与 `icon_id`，并复核近邻采样和实际界面尺寸。
- 图集源为 `assets/icons/items/spoils/spoils_atlas.png`，10 列 × 18 行，每格 32 × 32；`pack.json` 登记坐标。生成器为 `tools/icons/generate_spoil_icons.py`，修改后运行 `python3 tools/icons/generate_spoil_icons.py` 和 `python3 tools/icons/build_icon_index.py --rebuild-sizes`。
- 普通专属基础寄售保持原值；批量遗留单价为对应专属的 55% ÷ 15（最低 1），按平均 15 个计算时，单次成功判定的寄售估值约等于调整前。秘藏为 200%，首领秘藏为对应纪念品的 150%。区域价格以本区四件普通专属的平均寄售价为锚，材料、精细物件、区域珍藏分别为 30%（最低 2）、90%（最低 8）、300%（最低 20）。`buy_base = max(7, ceil(sell_base × 2.5))` 仅用于统一估值和零套利校验，最低 7 避免低价物品在折扣、加成与取整后买入价不高于寄售价；因 `staple: false` 不会在商铺出售。
- 新增或替换魔物时，先用视觉 ID 更新 `drops.json`，再补三档物品记录和图标。新增区域拾遗时在 `regional.regions` 补三档记录。`ExpeditionDrops.validate()` 会拦截缺少任一层级、未知视觉或区域、重复物品、非法概率数量、无效门槛和未接入掉落的战利品。
## 7. 运行接口与结算接入

模块：`scripts/models/expedition/expedition_drops.gd`。接口不修改传入的存档；实际入账统一由 `Rewards.credit()` 处理。

```gdscript
const ExpeditionDrops = preload("res://scripts/models/expedition/expedition_drops.gd")

# 潜在条目：用于调试、内容校验或后续战前展示，不表示本次必得。
var entries: Array[Dictionary] = ExpeditionDrops.entries_for_stage(stage_index, first_clear)

# 本次掉落：items 为 {物品 ID: 数量}，rows 保留来源与类别。
var result: Dictionary = ExpeditionDrops.roll(model.state, stage_index, first_clear)

# 内容校验与热重载缓存清理。
var errors: Array[String] = ExpeditionDrops.validate()
ExpeditionDrops.clear_cache()
```

`roll()` 的确定性输入为 `state.seed`、`state.wins + 1`、线性关卡索引、敌方出场序号和物品类别盐值。区域条目使用 `kind: "regional"`、`spawn_index: -2` 和空 `enemy_visual`，与 `common`／`boss_usables` 一样由共享池 `_roll_pool()` 结算。同一个输入必须返回同一个结果；正式远征胜利入账后推进一次 `state.wins`，自动连战因此使用下一组结果。

`ExpeditionRewards.grant()` 在写入首通进度前计算首领资格，把原有珍玩与新掉落合并进同一次奖励入账。返回及 `settlement` 快照中的 `drop_items`、`drop_count`、`drop_text` 只包含实际到账数量；某件物品已达 999 堆叠上限时，不会出现在战报中。

行囊、寄售和物品卷按 `spoils` 分类读取；结算笺只增加一行战利品总数，完整名称与数量进入现有战报消息，不增加新的操作按钮。回归入口为 `tests/gameplay/test_expedition_drops.gd`。

## 8. 三种功能物品（现行规则）

三件物品均为 `category: "supplies"`、`staple: false`，可出现在商铺特惠补给席及首领可用物品池。统一入口为 `bag_use`；预备只写状态，实际生效点才扣库存。预备中的物品参与寄售预留与跨队余量校验，不能卖掉或被两队同时占用最后一件。

| 物品 | ID | 买入基价 | 寄售基价 | 预备入口与效果 | 实际消耗点 |
| --- | --- | ---: | ---: | --- | --- |
| 救伤药包 | `field_medkit` | 196 | 82 | 远征案台「行装」和纸浮签，每队同关预备 1 件；整关首位倒下的红方成员以 30% 最大生命复起 | 收到实际 `revive` 才扣 1；跨波不重置，触发后战败不返还，未触发与撤退不扣 |
| 行商货签 | `merchant_order_tag` | 156 | 64 | 商铺特惠摊木札挂签，指定下次摇铃补货或次日刷新时中间两席全摆 `supplies` 或 `gifts`，材料包与珍玩席保留 | 下一次实际生成特惠货架时扣 1；下订、取消、只读快照和报价不扣，不接集市 |
| 花见食盒 | `hanami_bento` | 148 | 60 | 节庆期间的远征行装浮签；记录队伍、关卡和 `occasion_id`，胜利且结算时仍为同一节庆才共宴 | 胜利共宴成立时扣 1；失败、撤退、超时、换节庆或节庆结束不扣，每个节庆日最多一次 |

### 模型与界面接口

`scripts/models/expedition/expedition_supplies.gd` 提供 `gate()` / `apply()` 给 `bag_use`，以及 `preparation_snapshot()`、`medkit_options()`、`consume_medkit()`、`consume_bento()`、`order_for()` / `consume_order()`、`reserved_qty()` 和 `available_qty()`。预备存在 `inventory.expedition_prep` 的两队记录中；货签订单存在 `shop.order.category`。主场景在成功的 `bag_use` 后调用两队的 `ExpeditionProvider.refresh_preparation()`，让行装浮签立即读取最新预备状态；浮签不直接修改模型。

救援参数通过 `Expedition.begin(..., supply_options)` 进入战斗内核；内核发出 `revive` 后 Provider 才扣库存，并立即关闭后续波次的救援参数。

花见共宴由 `scripts/models/expedition/expedition_feast.gd` 在胜利结算中核对当前节庆与每日记录，写入 `camp_hub.last_feast` 和 `feast_seq`。参与者只取当前庭院在场邻里和现有节庆对白，不执行 `dialogue.reward`，不改变情谊。庭院可见且没有室内抽屉时复用现有庆典、气泡和提示；结算笺的 `settlement.feast` 携带同一份记录。

三枚 `items/expedition_supplies/<物品ID>` 图标登记于 `assets/icons/items/expedition_supplies/pack.json`；180 件战利品均已完成 16×16 像素网格双倍精修图集，回归入口为 `tests/gameplay/test_expedition_supplies.gd`。

## 9. 验收重点

- 配置覆盖 40 种普通魔物的 120 条掉落、10 种首领的 30 条掉落、20 个区域共用的 30 条拾遗和 180 件战利品；全部有独立图标、正数寄售基价且不上架。
- 相同输入结果一致且不修改状态；不同胜场序号会改变结果；每个敌方出场单位独立判定三条掉落，同种魔物重复出场也会分别结算。
- 首领首通纪念品与异闻必得，秘藏首通与再战均为 1%；再战纪念品与异闻分别为 12%、8%；通用池的区域与营火过滤在加权选择前生效。
- 每场胜利只判定一次区域拾遗，入池率 20%；三档整关有效概率为 15%／4%／1%，每次最多一件，数量分别为 2–5／1–2／1，且不随敌方出场数叠加。
- 实际胜利后物品进入行囊，可寄售、可查阅；999 堆叠上限不虚报；结算、库房送货和战报使用同一份到账数据。
- 使用 `python3 tools/run_qa.py --full` 在隔离副本和隔离存档中验收，另跑词典、角色与素材布局门禁。

## 五职业改版分支

五职业首领消耗品池排除旧战鼓令，再按剩余物品的权重分配。其他模式继续使用原表。首通和复刷的独立物品掉落与时间收益分开统计。
