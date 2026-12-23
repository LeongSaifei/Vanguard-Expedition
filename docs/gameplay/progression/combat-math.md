<!-- doc-meta: kind=reference status=active -->
# 成长战斗计算

[计算脚本](../../../scripts/battle_core/progression/combat_math.gd) 只处理一次效果。调用方传入[装备投影](gear-effects.md)或空字典。计算保留浮点精度，生命扣除、治疗缺口、饱和与最终舍入由战斗适配层处理。双人竞速使用同一计算脚本。

## 每段伤害

每次命中和每跳持续伤害分别调用 `hit(base, armor, source, channel, options)`。原始量含攻击等属性与技能倍率。先从护甲减去非负固定穿透 `penetration`，有效护甲 A 最低为零。原始伤害 D 非正时返回零，否则护甲后为 D × (1 − 0.70 × A / (A + k × D))。`k` 默认 1，非正或非有限时回退默认值。护甲为 100 时，300 一击为 247.5，三击各 100 合计 195，十击各 30 合计约 138.46。

`after_armor` 是护甲后值。再应用来源增幅，扣除同类合计的 `reduction_bp`（上限 3000 基点），得到 `damage`。按 `share_bp` 分出 `shared`，剩余量依次消耗 `shields` 数组。返回副本保留耗尽层的零值，另给出吸收量 `absorbed` 和未按剩余生命截断的 `hp_loss`。对承担者以 `shared` 通道重新传入分摊量，只消耗其护盾并计算扣血。

## 效果归属

`amount(base, source, target, channel, effect, amplified)` 可单独计算治疗和护盾。普攻及普通治疗用 `normal`，战技、大招、被动、反击及技能盾用 `skill`。仅 `damage`、`heal`、`shield` 参与。明确治疗和盾再乘目标受援，自施也适用。环境、自然恢复、吸血分别用 `environment`、`natural`、`lifesteal`，均跳过增幅与受援。

派生效果沿用根通道或显式覆盖。基数已含施加者增幅时传入 `amplified = true`（伤害放入 options），仍可计算新目标受援。事件触发与递归限制由上层处理。见[公式回归](../../../tests/gameplay/test_progression_combat.gd)。
