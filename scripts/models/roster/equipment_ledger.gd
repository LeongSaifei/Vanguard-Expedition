extends RefCounted
## 冻结的 v13 装备投入与返还辅助模块。保留给旧档迁移与单树兼容依赖，v14 新路径改用 EquipmentRules。
const LIMIT := preload("res://scripts/models/camp/camp_resources.gd").MAX_SAVED_BALANCE
# 冻结 v12 槽位配方。历史折扣未记录，按无折扣标价补偿，禁止随新版定价变化。
const OLD_GOLD := [0, 300, 900, 2100, 4500, 8700, 21300]
const OLD_UNITS := [0, 6, 18, 42, 90, 174, 336]
const OLD_FACTOR := {"weapon": 6, "armor": 3, "trinket": 1}


static func level(item: Dictionary) -> int:
	return int(item.get("enhance", 0))


static func initialize(item: Dictionary) -> void:
	item.enhance = 0
	item.paid_gold = 0
	item.paid_material = 0


## 仅在制作、升品或强化成功后调用。材料数量已经乘过部位系数。
static func record(item: Dictionary, gold: int, material: int) -> void:
	assert(gold >= 0 and material >= 0)
	item.paid_gold = int(item.paid_gold) + gold
	item.paid_material = int(item.paid_material) + material


static func refund(item: Dictionary) -> Dictionary:
	return {"gold": int(item.get("paid_gold", 0)), "material": int(item.get("paid_material", 0))}


static func fits(amounts: Dictionary, gold: int, material: int) -> bool:
	return gold >= 0 and material >= 0 and int(amounts.gold) >= 0 and int(amounts.material) >= 0 \
		and int(amounts.gold) <= LIMIT - gold and int(amounts.material) <= LIMIT - material


## 旧槽按部位结算，空槽也适用。非法等级由存档入口提前拒绝。
static func legacy_slot(slot: String, rank: int) -> Dictionary:
	assert(OLD_FACTOR.has(slot) and rank >= 0 and rank < OLD_GOLD.size())
	return {"gold": OLD_GOLD[rank], "material": int(OLD_UNITS[rank]) * int(OLD_FACTOR[slot])}
