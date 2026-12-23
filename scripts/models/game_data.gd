extends RefCounted
## Data-only definitions: extend these tables to add classes and regions.

const Modifiers = preload("res://scripts/models/modifier_pipeline.gd")
const ExpeditionCatalog = preload("res://scripts/models/expedition/expedition_catalog.gd")
const SaveFormat = preload("res://scripts/services/save_format.gd")
const Catalog = preload("res://scripts/models/gameplay_catalog.gd")

static var _economy: Dictionary = Catalog.table("game_balance", "economy", Catalog.EMPTY_DICTIONARY)
static var _expansion_values: Dictionary = _economy.get("expansion", Catalog.EMPTY_DICTIONARY)
static var _production_values: Dictionary = _economy.get("production", Catalog.EMPTY_DICTIONARY)
static var _recruitment_values: Dictionary = _economy.get("recruitment", Catalog.EMPTY_DICTIONARY)
static var _growth_values: Dictionary = _economy.get("growth", Catalog.EMPTY_DICTIONARY)

static var EARLY_REGION_COUNT: int = _expansion_values.get("early_region_count", 0)
static var LATE_CAP_STEP: int = _expansion_values.get("late_cap_step", 0)
static var PARTY_BASE: int = _expansion_values.get("party_base", 0)
static var PARTY_STEP: int = _expansion_values.get("party_step", 0)
static var MATERIAL_BASE: int = _production_values.get("material_base", 0)
static var MATERIAL_LEVEL_STEP: int = _production_values.get("material_level_step", 0)
static var SMELTING_MATERIAL_BONUS_PER_LEVEL: float = _production_values.get("smelting_material_bonus_per_level", 0.0)
static var RECRUIT_BASE: int = _recruitment_values.get("recruit_base", 0)
static var RECRUIT_STEP: int = _recruitment_values.get("recruit_step", 0)
static var RECRUIT_INCLUDED_MEMBERS: int = _recruitment_values.get("recruit_included_members", 0)
static var RECRUIT_DISCOUNT_CAP: float = _recruitment_values.get("recruit_discount_cap", 0.0)
static var ROSTER_BASE: int = _recruitment_values.get("roster_base", 0)
static var JOB_BASE: int = _recruitment_values.get("job_base", 0)
static var JOB_STEP: int = _recruitment_values.get("job_step", 0)
static var TEMPERING_GEAR_BONUS_PER_LEVEL: float = _growth_values.get("tempering_gear_bonus_per_level", 0.0)
static var TEMPERING_GOLD_DISCOUNT_PER_LEVEL: float = _growth_values.get("tempering_gold_discount_per_level", 0.0)
static var FORGE_BONUS_DISCOUNT_CAP: float = _growth_values.get("forge_bonus_discount_cap", 0.0)

## 成长曲线通过策略对象提供，换曲线不需要改模型与界面。
const Calendar = preload("res://scripts/models/camp/camp_calendar_model.gd")
const Growth = preload("res://scripts/models/roster/growth_curve.gd")
const Glossary = preload("res://scripts/contracts/glossary.gd")
const CURVE_KIND := Growth.KIND_EXPONENTIAL

## 角色身份由角色表提供，职业模板维护成长和战斗参数。
const Names = preload("res://scripts/models/roster/character_names.gd")
static var HEROES: Array:
	get:
		return Catalog.table("game_balance", "heroes", Catalog.EMPTY_ARRAY)


## 十二个固定槽位分别引用角色。前六个槽位沿用旧存档的键。
const SLOTS := ["knight", "ranger", "cleric", "mage", "rogue", "warden",
	"s7", "s8", "s9", "s10", "s11", "s12"]

## 同职业角色由角色表按登记次序提供。
static var CHARACTERS_BY_JOB: Dictionary = Catalog.table("game_balance", "characters_by_job", Catalog.EMPTY_DICTIONARY)


## 全部 50 位可招募人类角色（先排 6 位经典首发，再按职业池补齐其余 44 位，顺序稳定且无重复）。
static func all_human_visuals() -> Array[String]:
	var out: Array[String] = []
	for hero in HEROES:
		var vid := String(hero.get("visual_id", ""))
		if not vid.is_empty() and not out.has(vid):
			out.append(vid)
	for hero in HEROES:
		var key := String(hero.id)
		for vid in CHARACTERS_BY_JOB.get(key, []):
			var svid := String(vid)
			if not svid.is_empty() and not out.has(svid):
				out.append(svid)
	return out


## 根据任意人类角色反查其所属职业模板 id（图鉴查看未入队角色基础属性用）。
static func archetype_for_visual(visual_id: String) -> String:
	return Names.group_id(visual_id) if visual_id.begins_with("Humans/") else ""


## 名字池。名字不带任何数值，它只负责让"这批人"看起来真的是另一批人。
##
## **名字不绑职业**：职业每局重掷（见 roll_slots），绑死会出现"换个职业就得换名字"
## 的荒唐联动；反过来固定"一个职业只有一个名字"也不行 —— 那等于把 6 个模板名
## 当成 6 个角色的身份，随机化就白做了。
##
## 池子要远大于"一局最多 6 人"，因为**刷新大厅会重新掷名**，而且新名字要避开
## 已经入队的人（refresh_lobby 会把现有名字当 taken 传进来）。
## 30 个名字时这段逻辑是漏的：先招了"莱恩"，再刷大厅掷出"莱恩"，旅团里就两个莱恩。
static var HIRE_NAMES: Array = Catalog.table("game_balance", "hire_names", Catalog.EMPTY_ARRAY)

## 开局那两个人不许交给运气：一号位永远是前排（守卫 / 统领），
## 二号位永远是输出（游侠 / 刺客 / 法师）。否则掷出"两个前排"开局连第一关都过不去，
## 而开局这三个人是不能刷新的（刷新大厅只换没入队的人）。
const OPENING_TANKS := ["knight", "warden"]
const OPENING_DPS := ["ranger", "rogue", "mage"]


## 槽位的职业。member 上带了 archetype 就直接用，否则回落到 id
## （旧存档 / 测试里没绑定的场合，等于"槽位号就是职业"）。
static func archetype_of_member(member: Dictionary) -> String:
	var stored := String(member.get("archetype", ""))
	if not stored.is_empty():
		return stored
	return String(member.get("id", ""))


static func archetype_of_slot(slots: Dictionary, slot_id: String) -> String:
	var stored := String(slots.get(slot_id, {}).get("archetype", ""))
	if not stored.is_empty() and not hero(stored).is_empty():
		return stored
	return default_archetype(slot_id)


## 这个槽位"没掷过"时是什么职业。
## 前六位的号本来就是职业名（沿用旧 id），所以原样返回；s7…s12 没有对应职业，
## 按序循环补一个 —— 这样"不随机的一局"（seed 0 / 旧存档）也能凑齐六条材料线，
## 而不是后六个槽位拿不到职业、整个从名册里消失。
static func default_archetype(slot_id: String) -> String:
	var index := SLOTS.find(slot_id)
	if index < 0:
		return slot_id
	return String(HEROES[index % HEROES.size()].id)


## 存档字段 visual 保存稳定角色 ID；早期存档缺省为该职业的默认角色。
static func visual_of_slot(slots: Dictionary, slot_id: String) -> String:
	var stored := String(slots.get(slot_id, {}).get("visual", ""))
	if not stored.is_empty():
		return stored
	return visual_of(archetype_of_slot(slots, slot_id))


static func visual_name(visual_id: String, fallback := "") -> String:
	return String(Names.NAMES.get(visual_id, fallback))


static func slot_name(slots: Dictionary, slot_id: String) -> String:
	var entry: Dictionary = slots.get(slot_id, {})
	return String(entry.get("name", String(hero(slot_id).get("name", slot_id))))


## 合并角色正式名、槽位与职业模板，提供给招募、居所和战斗。
static func slot_hero(slots: Dictionary, slot_id: String) -> Dictionary:
	var archetype := archetype_of_slot(slots, slot_id)
	var template: Dictionary = hero(archetype).duplicate(true)
	if template.is_empty():
		return {}
	var visual := visual_of_slot(slots, slot_id)
	template["id"] = slot_id
	template["slot"] = slot_id
	template["archetype"] = archetype
	template["visual_id"] = visual
	template["name"] = visual_name(visual, String(template.get("name", slot_id)))
	template["nickname"] = slot_name(slots, slot_id)
	return template


## 首六个槽位覆盖全部职业，余下槽位可重复职业。角色在十二个槽位间唯一。
static func roll_slots(seed_value: int, taken: Array = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# 前六个槽位从"还没被用过的职业"里取，取完就空 —— 所以只能取六次。
	var pool: Array = []
	for entry in HEROES:
		pool.append(String(entry.id))
	var remaining_names: Array = []
	for name in HIRE_NAMES:
		if not taken.has(name):
			remaining_names.append(name)
	if remaining_names.size() < SLOTS.size():
		remaining_names = HIRE_NAMES.duplicate()
	var result := {}
	var used_visuals: Array = []
	for slot_index in SLOTS.size():
		var slot_id := String(SLOTS[slot_index])
		var archetype := ""
		if slot_index < HEROES.size():
			if slot_index == 0:
				archetype = _take_from(pool, OPENING_TANKS, rng)
			elif slot_index == 1:
				archetype = _take_from(pool, OPENING_DPS, rng)
			else:
				archetype = _take_any(pool, rng)
		else:
			# 池早就空了：多出来的槽位从六种职业里随便挑，重复是预期的。
			archetype = String(HEROES[rng.randi_range(0, HEROES.size() - 1)].id)
		var name_index := rng.randi_range(0, remaining_names.size() - 1)
		var visual := _pick_visual(archetype, used_visuals, rng)
		used_visuals.append(visual)
		result[slot_id] = {"archetype": Names.group_id(visual), "name": String(remaining_names[name_index]),
			"visual": visual}
		remaining_names.remove_at(name_index)
	return result


## 给某个槽位挑一张还没被别的槽位用掉的角色。
## 先在本职业的池子里挑；池子空了就退化成"任何还没被用的角色" ——
## 宁可长得不像这个职业，也不能两个人共用一张（那样名册会少一个人）。
static func _pick_visual(archetype: String, used: Array, rng: RandomNumberGenerator) -> String:
	var pool: Array = CHARACTERS_BY_JOB.get(archetype, [])
	var free: Array = []
	for visual in pool:
		if not used.has(visual):
			free.append(visual)
	if free.is_empty():
		for key in CHARACTERS_BY_JOB:
			for visual in CHARACTERS_BY_JOB[key]:
				if not used.has(visual):
					free.append(visual)
	if free.is_empty():
		return String(pool[0]) if not pool.is_empty() else visual_of(archetype)
	return String(free[rng.randi_range(0, free.size() - 1)])


## 从候选里优先取一个"池子里还有"的，没有就退化成随便取一个。
static func _take_from(pool: Array, preferred: Array, rng: RandomNumberGenerator) -> String:
	var candidates: Array = []
	for archetype in preferred:
		if pool.has(archetype):
			candidates.append(archetype)
	if candidates.is_empty():
		return _take_any(pool, rng)
	var pick := String(candidates[rng.randi_range(0, candidates.size() - 1)])
	pool.erase(pick)
	return pick


static func _take_any(pool: Array, rng: RandomNumberGenerator) -> String:
	var pick := String(pool[rng.randi_range(0, pool.size() - 1)])
	pool.erase(pick)
	return pick


## 按旧存档约定生成昵称。界面显示角色表中的正式名。
static func roll_names(seed_value: int, count: int, taken: Array = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pool: Array = []
	for name in HIRE_NAMES:
		if not taken.has(name):
			pool.append(String(name))
	if pool.size() < count:
		pool = HIRE_NAMES.duplicate()
	var out: Array = []
	for i in count:
		if pool.is_empty():
			break
		var index := rng.randi_range(0, pool.size() - 1)
		out.append(String(pool[index]))
		pool.remove_at(index)
	return out


## 刷新大厅时为未招募槽位抽取一批全新角色（保留各槽位职业不变，严格避开已招募成员，
## 并在有余量时尽量避开上一批刚展示过的角色，让 50 位人类角色都能在招贤馆轮番登场）。
static func roll_open_visuals(seed_value: int, archetypes: Array, locked_visuals: Array = [], previous_visuals: Array = []) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x51F15E
	var used: Array = locked_visuals.duplicate()
	var out: Array[String] = []
	for raw_arch in archetypes:
		var archetype := String(raw_arch)
		var pool: Array = CHARACTERS_BY_JOB.get(archetype, [])
		var fresh: Array = []
		var free: Array = []
		for visual in pool:
			var sv := String(visual)
			if used.has(sv):
				continue
			free.append(sv)
			if not previous_visuals.has(sv):
				fresh.append(sv)
		var pick := ""
		if not fresh.is_empty():
			pick = String(fresh[rng.randi_range(0, fresh.size() - 1)])
		elif not free.is_empty():
			pick = String(free[rng.randi_range(0, free.size() - 1)])
		else:
			pick = _pick_visual(archetype, used, rng)
		used.append(pick)
		out.append(pick)
	return out


## 先保留已登记的唯一角色，再给缺失或重复的槽位补人。
static func normalize_slots(slots: Dictionary, _member_ids: Array = []) -> Dictionary:
	var result := {}
	var used_visuals: Array = []
	var reserved := {}
	for slot_id in SLOTS:
		var current := String(slots.get(slot_id, {}).get("visual", ""))
		if not archetype_for_visual(current).is_empty() and not used_visuals.has(current):
			reserved[slot_id] = current
			used_visuals.append(current)
	for slot_id in SLOTS:
		var id := String(slot_id)
		var archetype := archetype_of_slot(slots, id)
		var visual := String(reserved.get(id, ""))
		# 撞车的角色必须换：两个人共用一张角色，旅团网格里会少掉一个人。
		if visual.is_empty():
			visual = _first_free_visual(archetype, used_visuals)
			used_visuals.append(visual)
		result[id] = {"archetype": archetype_for_visual(visual), "name": slot_name(slots, id), "visual": visual}
	return result


## 旧档里偶有角色与职业不一致。保留角色、等级、装备与所选专精分支。
static func restore_character_jobs(state: Dictionary) -> void:
	if state.has("five_class"): return
	state.slots = normalize_slots(state.get("slots", {}))
	for member: Dictionary in state.get("roster", []):
		var previous := archetype_of_member(member)
		var job := archetype_of_slot(state.slots, member.id)
		if previous == job:
			continue
		var choices := specs_for(previous)
		var new_choices := specs_for(job)
		for index in choices.size():
			if choices[index].id == member.get("spec", ""):
				member.spec = new_choices[index].id if index < new_choices.size() else ""
				break
		member.archetype = job


## 纠错专用的"第一张没被占的角色"。和 `_pick_visual` 的区别：这里**不掷骰**，
## 同样的输入永远得到同样的结果 —— 读档不能因为跑了一次修复就换脸。
static func _first_free_visual(archetype: String, used: Array) -> String:
	for visual in CHARACTERS_BY_JOB.get(archetype, []):
		if not used.has(visual):
			return String(visual)
	for key in CHARACTERS_BY_JOB:
		for visual in CHARACTERS_BY_JOB[key]:
			if not used.has(visual):
				return String(visual)
	return visual_of(archetype)


## 没掷过槽位时的身份映射：职业按序循环（前六位就是职业本身），名字用模板里的，
## 角色用职业的默认角色。测试和旧存档都落在这里，行为与"随机之前"完全一致。
static func identity_slots() -> Dictionary:
	var result := {}
	var used_visuals: Array = []
	for slot_id in SLOTS:
		var archetype := default_archetype(String(slot_id))
		var visual := visual_of(archetype)
		if used_visuals.has(visual):
			visual = _first_free_visual(archetype, used_visuals)
		used_visuals.append(visual)
		result[slot_id] = {"archetype": archetype,
			"name": visual_name(visual, String(hero(archetype).get("name", archetype))), "visual": visual}
	return result

## 材料分两条线：
## - 木材是营地通用工料：营火每 150 秒产一次，同时供营火扩建和游侠的装备强化；
## - 其余五种是职业专属料，**只有招到对应职业的成员才会开始产出**。
##   所以"解锁一个职业"不只是多一个人，还打通了一条材料线——这是职业锁真正的收益。
static var MATERIALS: Array = [
	{"id": "wood", "name": Glossary.RESOURCES["wood"], "note": Glossary.RESOURCE_NOTES["wood"]},
	{"id": "iron", "name": Glossary.RESOURCES["iron"], "note": Glossary.RESOURCE_NOTES["iron"]},
	{"id": "hide", "name": Glossary.RESOURCES["hide"], "note": Glossary.RESOURCE_NOTES["hide"]},
	{"id": "dust", "name": Glossary.RESOURCES["dust"], "note": Glossary.RESOURCE_NOTES["dust"]},
	{"id": "ash", "name": Glossary.RESOURCES["ash"], "note": Glossary.RESOURCE_NOTES["ash"]},
	{"id": "amber", "name": Glossary.RESOURCES["amber"], "note": Glossary.RESOURCE_NOTES["amber"]}
]

## 职业解锁：起始就是开局这三人（和 starting_state 的 roster / party 一致），
## 剩下三人各挂一个前置门槛，走成"三条线各自往深里走"的树，而不是一次全开。
## 条件全部是单调量（已有成员的最高等级 / 营火等级），所以解锁状态**是派生量、不写存档**：
## 既不用加字段，也不会出现"条件满足了又被锁回去"。
static var UNLOCKS: Dictionary:
	get:
		return Catalog.table("game_balance", "unlocks", Catalog.EMPTY_DICTIONARY)

## 远征（养成战斗）入口开关。关卡表、奖励表、首通记录与战斗内核都在，
## 关掉只是不绑定 provider —— 界面会停在"暂未开放"的禁用态。
## 关卡结构是「一个区域 5 关 × 3 个区域」：1~4 是可无限刷的挑战关卡，第 5 关是区域决斗。
## 数值阶梯在 expedition.gd 的 STAGE_TEMPLATES 里，回归测试会钉住"每关都不比前一关便宜"。
const EXPEDITION_ENABLED := true

## 玩法角色 → 美术资源。返回空串表示该角色还没接入美术。
static func visual_of(id: String) -> String:
	var base: Dictionary = hero(id)
	return String(base.get("visual_id", ""))


## 角色 → 他的装备强化要吃哪条材料线。
static func material_of(id: String) -> String:
	return String(hero(id).get("material", "wood"))


static func material(mat_id: String) -> Dictionary:
	for entry in MATERIALS:
		if entry.id == mat_id:
			return entry
	return {"id": mat_id, "name": mat_id, "note": ""}


static func material_name(mat_id: String) -> String:
	return String(material(mat_id).name)


## 专属料每 3 个营地周期结算一次（= 90 秒）。
## 为什么不是每个周期：按周期算，铁锭在营火 Lv20 能到 2160/小时，而守卫满强化只要六百多，
## 一小时就吃完，之后整条材料线彻底闲置 —— 材料变成没有意义的摆设。
## 放慢一档后，满强化约需 9~10 小时，和金币、木材落在同一量级。
static var MATERIAL_EVERY_N_CAMP_TICKS: int = _production_values.get("material_every_n_camp_ticks", 0)


## 每个材料周期的产量。木材跟营火等级走（`ceil(camp×0.08)`，Lv1~12 都是 1 份）；
## 专属料慢一档，营火每 8 级才多产 1 份——它只喂一个角色，不需要跟木材一样快。
static func material_income(mat_id: String, camp: int) -> int:
	if mat_id == "wood":
		return camp_wood(camp)
	return maxi(MATERIAL_BASE, MATERIAL_BASE + int(camp / MATERIAL_LEVEL_STEP))


## 当前有哪些材料线在产出：招到谁就产谁的那条，没招的职业不产。
static func material_lines(roster: Array, camp: int) -> Dictionary:
	var lines := {}
	for member in roster:
		var mat_id := material_of(archetype_of_member(member))
		if lines.has(mat_id):
			continue
		lines[mat_id] = material_income(mat_id, camp)
	return lines


## 职业解锁表 **已停用**（2026-10-28）。
##
## 原来的规则是"守卫练到 Lv.5 才解锁刺客"，本意是给成长加一条链，实际效果是：
## 旅团占掉三个职业之后，剩下的恰好是三个带锁的职业 —— 大厅里三张卡全是灰的
## 「未解锁」，一个能招的都没有；而"换一批"只换名字不换职业（职业集合由旅团决定），
## 玩家刷一百次还是这三张灰卡。招募等于死掉。
##
## 现在：六个职业里**没入队的都能招**，只受营火名额（roster_cap）和金币约束。
## UNLOCKS 表先留着（以后要重做"解锁"这条线时还有参考价值），但不再拦人。
static func unlock_state(_archetype: String, _roster: Array, _camp: int) -> Dictionary:
	return {"ok": true, "text": "", "hint": ""}

## 前三个区域金币基数为 8 / 80 / 800，后七区在表内逐区标定，关卡内每关加 25%。
## 原来三个区域是 24 / 48 / 82，区域之间只差 3 倍，而营火成本是指数的 ——
## 结果就是"越往后打越穷"，第三区域刷一场的钱还不够补第一级营火的零头。
## 后七区的金币基数从 1,600 增至 18,000，木材基数沿用金币的一半。
##
## 关卡掉落整体**除以 5**（40/20 → 8/4 等）：和"所有价格 ×5"（PRICE_SCALE）
## 是同一次调整的两面，两条产出线必须同比缩水，否则"推图"和"挂机"的性价比会立刻失衡 ——
## 只砍营地会变成必须推图（挂机党被劝退），只砍关卡会让推图失去意义。
## 首通大奖、重复刷 0.55 折扣、决斗关 ×3 与秘银的规则都不动。
static var REGIONS: Array:
	get:
		return Catalog.table("expedition", "regions", Catalog.EMPTY_ARRAY)

## 专精：Lv.10 突破后二选一，不可逆（洗点消耗 1 秘银）。
## 所有效果都落在战斗核心已有的字段上，不扩展核心。
static var SPECS: Dictionary:
	get:
		return Catalog.table("game_balance", "specs", Catalog.EMPTY_DICTIONARY)

## 成就分三阶段，判定口径（kind）完全相同，只是"这件事属于哪个阶段"。
##
## 阶段不只是分组：**同一阶段里的成就按顺序刚好能教会玩家一条链**。
##   一 · 扎下营盘：先有地方住、有人可用 —— 招募 → 营火 → 等级，三件事互为前提；
##   二 · 磨砺自身：等级到 5 之后解锁突破，突破解锁专精，强化补足战力；
##   三 · 远行千里：把旅团推到上限 —— 集齐人马、满强化、高营火。
## 所以玩家照着阶段往下做，就是一份不用读说明书的引导。
static var ACHIEVEMENT_STAGES: Array:
	get:
		return Catalog.table("game_balance", "achievement_stages", Catalog.EMPTY_ARRAY)
## 阶段表的查询口。放在 Data 这一层是因为它纯查表、不涉及任何判定逻辑；
## 界面（功绩阁分节）和判定层（achievements.gd）都从这里取，避免各写一份兜底文案。
static func achievement_stage(stage: int) -> Dictionary:
	for entry in ACHIEVEMENT_STAGES:
		if int(entry.id) == stage:
			return entry
	return {"id": stage, "name": GameText.interface("game_data.achievement_stage.name") % stage, "note": ""}


## 成就表：解锁后到功绩阁领取金币、木材或秘银。
##
## 奖励口径（刻意保守，不许推翻养成曲线）：
## - 只发基础资源，不发战力、不发成员、不发等级 —— 拿到奖励仍然要自己去点升级，
##   成就感来自"马上能再推进一步"，而不是"直接跳过一个阶段"；
## - 量级按"解锁时那档营火的 2~6 小时产量"定（营火 Lv.1 = 120 金/时 + 120 木/时，
##   Lv.10 = 240 金/时 + 120 木/时，Lv.20 = 360 金/时 + 240 木/时）；
##   全部 15 条加起来的金币总量约等于养成总需求的四分之一 —— 是一笔明显的补贴，
##   但远不足以替代挂机；
## - 秘银只在最后一条（一个都不落下）给 1 枚：它是唯一不可挂机刷的资源（12 小时 1 枚），
##   给一枚等于"提前半天"，刚好够一次突破/觉醒，不会让星台失去意义。
static var ACHIEVEMENTS: Array:
	get:
		return Catalog.table("game_balance", "achievements", Catalog.EMPTY_ARRAY)

## 等级改成「指数墙 + 硬墙」两层：
## - 指数墙：成本 40 × 1.92^L，每级贵一倍，是真正让人慢下来的东西；
## - 硬墙：`level_cap(camp)`，天花板挂在营火等级上，想练得更高级必须先扩营火。
## MAX_LEVEL 只是"指数墙已经彻底走不动"的绝对上限，留给存档校验用，不是玩法天花板。
const MAX_LEVEL := 40
static var LEVEL_CAP_BASE: int = _expansion_values.get("level_cap_base", 0)
const MAX_GEAR := 10

## 营火有两层约束，缺一不可：
## - 天花板 camp_cap()：每通关一个区域抬一档。关卡进度是营火的前置，躺着刷钱推不满。
## - 软墙：价格按 1.7 的指数走，天花板之内停在哪一级仍由玩家自己决定。
## 前三个区域对应天花板 12 / 21 / 30，后七区每开一区增加 1 级，最高为 37。
static var CAMP_CAP_BASE: int = _expansion_values.get("camp_cap_base", 0)
static var CAMP_CAP_STEP: int = _expansion_values.get("camp_cap_step", 0)

## 护甲：每级 +0.5，折算成有效生命。战斗核心没有防御属性，
## 所以防御在这里被重新定义为"等价生命"，映射见 stat_mapper.gd。
const ARMOR_PER_LEVEL := 0.5

## 突破与觉醒：两个里程碑各消耗 1 枚秘银；突破同时解锁专精（免费选择一次）。
## 门槛从 10/20 改成 5/10：等级曲线整体收紧一倍（原来够 20 级的资源现在只够 10 级），
## 这两个门槛按**同样的花费水位**平移——新 Lv.10 的花费（15,373）就是旧 Lv.20 的（15,412）。
## 门槛不动的话觉醒会落在 1,050 万金币上，直接变成不可达的死内容。
const BREAK_LEVEL := 5
const AWAKEN_LEVEL := 10
const METAL_PER_MILESTONE := 1
const RESPEC_COST := 1

## 秘银每 12 小时自然凝练 1 枚，库存上限为 5 枚。
static var METAL_PERIOD: int = _production_values.get("metal_period", 0)
const METAL_CAP := 5

## 营地结算周期：30 秒一跳。**不要动它**。
##
## 历史：最早 5 秒一跳（+1 金币很好看，但一小时 720 跳把所有价格推到四位数），
## 改成 30 秒后单位时间产出降到 1/6、价格整体除以 6，节奏不变而屏幕上的数字小一号。
##
## 曾经试过把周期拉长到 150 秒来砍产出，被否掉了：铁锭那条线每 3 跳才结算一次，
## 150 秒周期下就是 7.5 分钟才 +1 —— 一格资源隔七分半才动一次，玩家会以为它停了。
## **正确做法是把"出口"（所有价格）乘 5，周期保持 30 秒**：
## 每 30 秒仍然看得见金币/木材 +1、每 90 秒看得见铁 +1，只是要买的东西贵 5 倍。
## 数学上和"产出 ÷5"完全等价（买得起的时间一样），但反馈颗粒度保住了。
## 关卡掉落同步 ÷5（见 REGIONS），两条产出线的相对性价比保持不变。
static var CAMP_PERIOD: float = _production_values.get("camp_period", 0.0)

## 所有资源出口的价格乘子。和 CAMP_PERIOD 一起决定经济节奏，改之前先看上面那段。
##
## 只乘"花出去"的量：升级、强化、营火扩建、招募、天赋/大厅刷新。
## 不乘秘银（星台按真实时间产，12 小时 1 枚，和营地周期无关）。
## 关卡奖励不乘 —— 它已经在 REGIONS 里 ÷5 了，再乘就变成没收益。
static var PRICE_SCALE: int = _economy.get("price_scale", 0)

static var CAMP_GOLD_PER_LEVEL: float = _production_values.get("camp_gold_per_level", 0.0)
static var CAMP_WOOD_PER_LEVEL: float = _production_values.get("camp_wood_per_level", 0.0)
## 营火扩建是"底数 × 1.7^(c-1)"。底数从 1.22 抬到 1.7：
## 1.22 的曲线太缓，营火几乎不构成约束；1.7 之后扩建是真正的主轴消费，
## 而且和角色升级（底数 1.6）咬在一起——想练高级就得先扩营火，想扩营火就得先攒钱。
##
## **Lv.11 起换成 1.35**：全段 1.7 的话，Lv.30 的累计成本是 1.37 亿金币，
## 而三个区域 15 关的首通总和才 1,528 金币 —— 天花板 12/21/30 永远摸不到，
## "区域进度 → 营地上限"这条链等于没接上（真正卡人的一直是钱，不是进度）。
## 分段的理由：前 10 级的标定（Lv.1→10 = 3,360 金币）是拿经济自洽性测试锁过的，
## 动它会把前期节奏和四条资源线的比例一起推翻，而坏的只有后段。
static var CAMP_UPGRADE_RATE: float = _expansion_values.get("camp_upgrade_rate", 0.0)
static var CAMP_UPGRADE_RATE_LATE: float = _expansion_values.get("camp_upgrade_rate_late", 0.0)
static var CAMP_UPGRADE_KNEE: int = _expansion_values.get("camp_upgrade_knee", 0)
static var CAMP_UPGRADE_GOLD: float = _expansion_values.get("camp_upgrade_gold", 0.0)
static var CAMP_UPGRADE_WOOD: float = _expansion_values.get("camp_upgrade_wood", 0.0)
## 营火扩建从 Lv.2 起还要吃铁锭：铁锭是守卫那条线，等于"想扩建就得养一个前排"。
## 4 ÷ 6 取整到 1 —— 铁锭本来就走 maxi(1, ...)，Lv.1~3 的价都是 1 枚。
static var CAMP_UPGRADE_IRON: float = _expansion_values.get("camp_upgrade_iron", 0.0)
## 专属料比木材贵这么多：专属料只喂一个角色，按木材的量会瞬间吃满。
static var SPECIALTY_FORGE_RATE: float = _growth_values.get("specialty_forge_rate", 0.0)

## 队伍容量是**三条独立的曲线**，都挂在大本营上：
## - 派遣：一队一次能带几个人出征（2 → 5，营火 Lv.12 解锁第五席）
## - 招募：旅团里最多能有几个人（4 → 12）
## - 职业：最多同时拥有几种职业（4 → 6，**不再是"一职业一人"**）
##
## 招募上限 12 是"结构上的天花板"：不是非要练到 12，而是给以后加区域留出空间。
## 当前营火最高 Lv.31（三个区域打满），按 4 + 营火/5 算是 10 人 ——
## 正好等于"两队各 5 人"，旅团满编 = 两队都塞满，这个巧合是有意对齐的。
## 职业上限维持在 6 是因为职业表只有 6 项；现在同职业可以有第二、第三个人，
## 所以这两条曲线第一次真正独立了（以前职业数 == 人数，两个上限是同一件事）。
const PARTY_LIMIT := 6
const ROSTER_LIMIT := 12
const JOB_LIMIT := 6
## 招募名额每几级营火涨一档。派遣和职业都是 4，招募从 6 收到 5：
## 人数从 6 放到 12 之后，若还按 6 涨，最后一档要到营火 Lv.48 才见得到（那时候没关可打）。
static var ROSTER_STEP: int = _recruitment_values.get("roster_step", 0)

## 并行远征的队伍数。每队各有一个 `ExpeditionProvider` 实例（见 main.gd），
## 队伍本身只是一组成员的内存份：`state.party` 是一队、`state.party_b` 是二队。
## 加第三队时需要同步改这里、存档校验和远征页的标签行，不是改一个数字就完事。
const EXPEDITION_TEAMS := 1
## 一队 / 二队在存档里的字段名。第 0 队沿用 `party`（旧档、旧测试全都靠它），
## 第 1 队才用新字段，避免一次功能开发变成一次全仓改名。
const PARTY_KEYS := ["party", "party_b"]


## 成长曲线无运行状态。属性与费用计算共用此实例，单独请求策略仍可取得新实例。
static var _growth_curve := curve()


static func curve() -> RefCounted:
	return Growth.make(CURVE_KIND)


static func hero(id: String) -> Dictionary:
	for item in HEROES:
		if item.id == id:
			return item
	return {}


static func specs_for(id: String) -> Array:
	return SPECS.get(id, [])


static func spec_of(id: String, spec_id: String) -> Dictionary:
	if spec_id.is_empty():
		return {}
	for entry in specs_for(id):
		if entry.id == spec_id:
			return entry
	return {}


## 开局只派 2 人上阵：营火 Lv.1 的派遣上限就是 2（`party_cap(1)` = 2），
## 露米留在旅团待命——"带谁出门"从第一秒就是个决定，不是把三个人都塞进去。
## 想带 3 人要营火 Lv.4，带 4 人要 Lv.8。
## `seed_value` = 0 表示**不随机**（槽位号 == 职业、名字用模板里的）：
## 测试和旧存档都靠这个默认值保持可复现，行为跟随机之前完全一致。
## 真正开新局时由 GameModel 传一个随机种子进来，那才掷出一批新人。
static func starting_state(seed_value := 0) -> Dictionary:
	var slots := identity_slots() if seed_value == 0 else roll_slots(seed_value)
	var roster: Array = []
	var talents := {}
	# 全员先roll一遍：没招募的人也要有天赋，"待招募天赋随人"就是从这里来的。
	for slot_id in SLOTS:
		talents[slot_id] = {"attempt": 0}
		# 开局营火 Lv.1，只能抽到"偏弱 / 普通"两档：高天赋是推到营火之后才有的东西。
		# 种子掺进本局随机的 salt：换了人，天赋当然要重掷。
		# seed 0 不加 salt —— 那样"不随机的一局"跟随机化之前逐位一致，测试才好守。
		var salt: String = slot_id if seed_value == 0 else talent_salt(slot_id, seed_value)
		talents[slot_id].merge(roll_talent(salt, 0, 1), true)
	# 开局送三个槽位，上阵两个。这两个位置由 roll_slots 保证是"前排 + 输出"。
	for slot_id in SLOTS.slice(0, 3):
		roster.append({"id": slot_id, "archetype": archetype_of_slot(slots, slot_id),
			"level": 1, "gear": 0, "broken": false, "awakened": false, "spec": "",
			"talent": _talent_values(talents[slot_id])})
	var now := int(Time.get_unix_time_from_system())
	var first_date := date_string_from_dict(Time.get_date_dict_from_system())
	var starter_humans := {}
	for member in roster:
		var visual := visual_of_slot(slots, String(member.id))
		if not visual.is_empty():
			starter_humans[visual] = {"recruited": true}
	return {"version": SaveFormat.CURRENT_VERSION, "created_at": now, "first_play_date": first_date,
		"game_seconds": STARTING_DAY_SECONDS, "daily_logs": {}, "camp_production": SaveFormat.CAMP_PRODUCTION_DEFAULT.duplicate(),
		"gold": 27, "wood": 4, "metals": 0, "camp": 1, "region": 0,
		"unlocked": 0, "stage": 1, "wins": 0, "roster": roster, "talents": talents,
		# 一队沿用 `party`；二队默认空，玩家自己编。两队成员不许重复（存档与模型各挡一次）。
		"party": SLOTS.slice(0, 2), "party_b": [], "squad_presets": [{}, {}, {}], "squad_index": 0, "squad_reward_claimed": false, "auto_study": "", "study_credit": 0, "auto_advance": true,
		# 战前排兵布阵按地形 map_id 持久化记忆（hero_id -> [col, row]）。
		"formations": {},
		"achievements": [], "pending_achievement_rewards": [], "metal_clock": 0.0, "cleared": [],
		# 本局的随机身份：slots 决定"这个槽位是哪个职业、叫什么"，
		# seed 是重掷大厅的依据。重置进度 = 换一个 seed = 换一批人 = 天赋跟着重来。
		"slots": slots, "seed": seed_value, "lobby_rolled": 0,
		# 区域进度：每个区域累积了多少场可刷胜场（满 PROGRESS_FULL 解锁该区域决斗）。
		# 追随者不单独存：它就是「已首通关卡」列表的长度，少一个可以写错的字段。
		"progress": {}, "talent_free_at": 0,
		# 用"同归于尽"打下来的关数。只在结算里 +1，成就“双双躺平”靠它判定；
		# 留着计数而不是布尔，是因为这个数字本身就有炫耀价值（打了多少次换家）。
		"mutual_wins": 0,
		"materials": {"iron": 0, "hide": 0, "dust": 0, "ash": 0, "amber": 0},
		"codex": {"monsters": {}, "humans": starter_humans, "neighbors": {}, "claimed_milestones": []},
		"npc_bonds": {
			"entries": {},
			"daily_tokens_day": 1,
			"daily_tokens_used": 0,
			"tea_spirit_day": 1,
			"tea_spirit_used": 0,
			"rumor_day": 1,
			"rumor_used": 0,
			"dilemma_day": 1,
			"dilemmas_done": [],
			"seen_pairs": [],
			"charm_day": 0,
			"charm_npc_id": "",
			"tea_party_day": 0,
			"tea_parties": 0,
			"favors_done": 0,
			"venue_visits": 0,
			"welcomed_tiers": [1],
			"keepsakes": [],
			"equipped_keepsakes": [],
			"news_day": 0,
			"news_kind": "",
			"spouse_id": "",
			"married_day": 0,
			"divorce_day": 0,
			"romance_dates": 0,
			"trinkets_received": 0,
			"festival_item_day": 0,
			"festivals_celebrated": [],
			"strolled_npcs": [],
		},
		"forge": {
			"next_uid": 1,
			"inscriptions": [],
			"doctrines": {"tempering": 0, "smelting": 0, "engraving": 0, "provisions": 0},
			"oils": {"whetstone": 0, "ironwax": 0, "windbalm": 0, "vermilion": 0},
			"team_oils": [{"id": "", "charges": 0}, {"id": "", "charges": 0}],
			"stats": {"smelts": 0, "inscriptions_forged": 0, "oils_brewed": 0, "oil_wins": 0},
		},
		"camp_hub": {"caravan_day": 0, "caravan_bought": [], "ritual_day": 0, "ritual_id": "", "decree": "harvest", "feast_seq": 0, "last_feast": {}},
		"camp_forage": {"day": 1, "fish_today": 0, "leaf_today": 0, "fresh_fish": 0, "cat_fed_day": 0, "wish_day": 0, "total_chops": 0, "total_catches": 0, "caught_species": {}, "collected_woods": {}, "fish_bag": {}, "locked_fish": [], "released_kings": [], "fish_gifted_day": {}},
		"inventory": {
			"items": {},
			"discovered": [],
			"displayed_curios": [],
			"locked_items": [],
			"unseen": [],
			"charms": {"fortune_wins": 0, "edict_wins": 0, "drum_wins": 0, "temper_ready": 0},
			"stats": {"used_total": 0, "curios_found": 0},
			"expedition_prep": [{"stage": "", "bento": ""}, {"stage": "", "bento": ""}],
		},
		"shop": {
			"day": 0,
			"restock_count": 0,
			"offers": [],
			"order": {},
			"stats": {"bought_total": 0, "sold_total": 0, "gold_spent": 0, "gold_earned": 0},
		},
		"last_seen": now}


## 营历时间口径：现实 20 分钟 = 营历 1 日；离线有收益挂机最长 8 小时（24 营历日）。
## 新存档从第 1 年春季第 1 日清晨 08:00（400 秒）开始。
const CAMP_DAY_SECONDS := int(Calendar.CYCLE)
static var OFFLINE_CAP_SECONDS: int = _production_values.get("offline_cap_seconds", 0)
const STARTING_DAY_SECONDS := 400.0
const MAX_FORMATIONS := 64


static func date_string_from_dict(date: Dictionary) -> String:
	return "%04d-%02d-%02d" % [int(date.get("year", 1970)), int(date.get("month", 1)), int(date.get("day", 1))]


static func date_string_from_unix(unix_time: int) -> String:
	return date_string_from_dict(Time.get_date_dict_from_unix_time(unix_time))


static func is_valid_date_string(text: String) -> bool:
	var parts := text.split("-")
	if parts.size() != 3:
		return false
	if parts[0].length() != 4 or parts[1].length() != 2 or parts[2].length() != 2:
		return false
	if not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return false
	var year := int(parts[0])
	var month := int(parts[1])
	var day := int(parts[2])
	return year >= 1970 and year <= 9999 and month >= 1 and month <= 12 and day >= 1 and day <= 31


## 天赋种子里的 salt：同一个人在同一批人里第 n 次测定的结果要稳定，
## 但**换一局**（seed 变了）或**换一批大厅**（batch 变了）就该完全不同。
##
## batch 这一项是必须的：只掺 seed 的话，同一个槽位在大厅里换了多少批，
## 抽出来的三项倍率永远是同一组数 —— 换人只是换了个名字，天赋纹丝不动，
## 那"刷大厅追求更好的天赋"这个动机就根本不存在。
static func talent_salt(slot_id: String, seed_value: int, batch := 0) -> String:
	return "%s#%d#%d" % [slot_id, seed_value, batch]


## 从天赋表里抽出"只有三项倍率"的那部分，成员身上存的就是它。
static func _talent_values(entry: Dictionary) -> Dictionary:
	return {"hp": float(entry.get("hp", 1.0)), "atk": float(entry.get("atk", 1.0)),
		"spd": float(entry.get("spd", 1.0))}


## 硬墙：营火每升 1 级，角色等级上限 +1，封顶 MAX_LEVEL。
## 营火 Lv.1 时只能练到 Lv.6，想练到 Lv.15 得先把营火推到 Lv.10。
## 底数从 10 降到 5：营火本身有天花板（见 camp_cap），等级上限跟着收紧，
## 才能在"区域进度 → 营火 → 等级"这条链上留下推图的动力。
static func level_cap(camp_level: int) -> int:
	return mini(MAX_LEVEL, LEVEL_CAP_BASE + maxi(0, camp_level))


static func party_cap(camp_level: int) -> int:
	return mini(5, PARTY_BASE + int(maxi(0, camp_level) / PARTY_STEP))


static func roster_cap(camp_level: int) -> int:
	return mini(ROSTER_LIMIT, ROSTER_BASE + int(maxi(0, camp_level) / ROSTER_STEP))


const RESIDENCE_SLOTS_PER_FLOOR := 6


## 居所当前营火等级已解锁的楼层数（每层固定 6 席：前排 4 + 后排左右素障子 2，随招募名额 roster_cap 自动扩展；
## 现行 ROSTER_LIMIT = 12：营火 Lv.1–14 解锁 1 层，Lv.15+ 名额达 7 时解锁第 2 层；
## 后续扩编至 50 人时零改动自动解锁至 9 层）。
static func residence_unlocked_floors(camp_level: int) -> int:
	return maxi(1, int(ceil(float(roster_cap(camp_level)) / float(RESIDENCE_SLOTS_PER_FLOOR))))


## 居所按现行结构名额上限（ROSTER_LIMIT）最多可解锁的楼层数。
static func residence_max_floors() -> int:
	return maxi(1, int(ceil(float(ROSTER_LIMIT) / float(RESIDENCE_SLOTS_PER_FLOOR))))


## 解锁下一层居所所需的营火等级（已达结构上限时返回 -1）。
static func residence_next_floor_camp(camp_level: int) -> int:
	var unlocked := residence_unlocked_floors(camp_level)
	if unlocked >= residence_max_floors():
		return -1
	var start_lv := maxi(1, camp_level + 1)
	for lv in range(start_lv, start_lv + 200):
		if residence_unlocked_floors(lv) > unlocked:
			return lv
	return -1


static func job_cap(camp_level: int) -> int:
	# 底数从 3 抬到 4：开局那三个成员已经把职业名额占满，底数定成 3 的时候，
	# 大厅里刷出来的新人**一个都招不进来**，而原因写的是
	# "营火 Lv.X 时最多只能拥有 3 种职业"，玩家理解不了（看起来就是招募坏了）。
	#
	# 这条曲线以前其实等于人数曲线（六槽位 = 六职业、一职业一人）。现在人数放到 12、
	# 同职业可以有第二个人，两者第一次真正独立：**它只数"有几种职业"**，
	# 所以重复招募同一个职业不会撞这面墙，材料和专精按职业走的那套也照常。
	return mini(JOB_LIMIT, JOB_BASE + int(maxi(0, camp_level) / JOB_STEP))


## 某个容量要到第几级营火才会再涨一档（已经到顶时返回 -1）。
## 界面用它显示"再把营火推到 Lv.8 就能派 4 个人"，避免玩家猜门槛。
static func next_tier_camp(camp_level: int, cap_value: int, limit: int, step: int) -> int:
	if cap_value >= limit:
		return -1
	return (int(maxi(0, camp_level) / step) + 1) * step


static func armor(level: int) -> float:
	return ARMOR_PER_LEVEL * maxi(0, level - 1)


static func growth_multipliers(member: Dictionary, forge_mods := {}) -> Dictionary:
	var archetype := archetype_of_member(member)
	return _growth_multipliers(member, forge_mods, hero(archetype), spec_of(archetype, String(member.get("spec", ""))))


static func _growth_multipliers(member: Dictionary, forge_mods: Dictionary, base: Dictionary, spec: Dictionary) -> Dictionary:
	var steps := maxi(0, int(member.get("level", 1)) - 1)
	var hp_mult: float = _growth_curve.growth_mult(steps, float(base.get("hp_step", 1.09)))
	var atk_mult: float = _growth_curve.growth_mult(steps, float(base.get("atk_step", 1.09)))
	hp_mult *= float(spec.get("hp_mult", 1.0))
	atk_mult *= float(spec.get("atk_mult", 1.0))
	var gear_lv := int(member.get("gear", 0))
	var gear_mult: float = _growth_curve.gear_mult(gear_lv)
	var gear_iv_mult: float = _growth_curve.gear_interval_mult(gear_lv)
	var temp_bonus := float(forge_mods.get("tempering_bonus", 0.0))
	if gear_lv > 0 and temp_bonus > 0.0:
		gear_mult = 1.0 + (gear_mult - 1.0) * (1.0 + temp_bonus)
		gear_iv_mult = 1.0 - (1.0 - gear_iv_mult) * (1.0 + temp_bonus * 0.5)
	# 天赋：三项独立乘上去。敏捷是"攻速"口径，所以作用在攻击间隔上要做倒数，
	# 乘的是 1/倍率 —— 1.10 的敏捷 = 间隔 ×0.909，而不是间隔 ×1.10。
	var talent: Dictionary = member.get("talent", {})
	var speed := maxf(0.5, float(talent.get("spd", 1.0)))
	var f_hp := float(forge_mods.get("hp_mult", 1.0))
	var f_atk := float(forge_mods.get("atk_mult", 1.0))
	var f_iv := float(forge_mods.get("interval_mult", 1.0))
	return {"hp": hp_mult * gear_mult * float(talent.get("hp", 1.0)) * f_hp,
		"damage": atk_mult * gear_mult * float(talent.get("atk", 1.0)) * f_atk,
		"interval": gear_iv_mult * f_iv / speed}


static func stats(member: Dictionary, forge_mods := {}) -> Dictionary:
	return rounded_stats(stats_precise(member, forge_mods))


static func rounded_interval(precise: Dictionary) -> float:
	return snappedf(float(precise.interval), 0.01)


static func rounded_stats(precise: Dictionary) -> Dictionary:
	return {"hp": int(round(float(precise.hp))), "atk": int(round(float(precise.atk))),
		"def": int(round(float(precise.def))), "interval": rounded_interval(precise),
		"range": snappedf(float(precise.range), 0.1)}


## 未取整的属性，供成长预览使用：低攻击力的角色每级增量不足 1 点时，
## 直接显示整数会变成"+0"，看起来像没成长。
static func stats_precise(member: Dictionary, forge_mods := {}) -> Dictionary:
	if member.has("five"): return member.five.duplicate()
	var archetype := archetype_of_member(member)
	var base: Dictionary = hero(archetype)
	if base.is_empty():
		return {"hp": 0.0, "atk": 0.0, "def": 0.0, "interval": 1.0, "range": 0.0}
	var spec: Dictionary = spec_of(archetype, String(member.get("spec", "")))
	var mult := _growth_multipliers(member, forge_mods, base, spec)
	return {"hp": float(base.hp) * float(mult.hp),
		"atk": float(base.atk) * float(mult.damage),
		"def": (float(base.def) + armor(int(member.get("level", 1))) + float(spec.get("armor", 0.0)) + float(forge_mods.get("armor", 0.0))) * float(forge_mods.get("def_mult", 1.0)),
		"interval": maxf(0.20, float(base.interval) * float(mult.interval) * float(spec.get("interval_mult", 1.0))),
		"range": attack_range(base, spec, forge_mods)}


static func attack_range(base: Dictionary, spec: Dictionary, forge_mods: Dictionary) -> float:
	if base.is_empty():
		return 0.0
	return float(spec.get("range", base.range)) + float(forge_mods.get("range_add", 0.0))


## ── 价格规范化 ─────────────────────────────────────────────────────────────
## 所有"要花多少钱"的地方都过这一道，让价格看上去是整齐的数：
## - 最高位是 1：最多三位有效数字，保留三位时末位必须是 0 或 5（167 → 165，1234 → 1,250）
## - 最高位 2~4：最多两位有效数字（34,567 → 35,000）
## - 最高位 5~9：最多两位有效数字，且末位为偶数（55,555 → 56,000，73 → 74）
## - 个位数不动（7 就是 7，"保留几位"对一位数没有意义）
##
## 为什么在**成本函数里**收，而不是只在界面上收：按钮写 3,400、实际扣 3,360
## 是最让人不信任的那类 bug。要整齐就连真正付的钱一起整齐。
static func price(value: int) -> int:
	if value < 10:
		return maxi(0, value)
	var text := str(value)
	var digits := text.length()
	var lead := int(text.substr(0, 1))
	if digits == 2:
		# 两位数最多也就两位有效数字，能管的只有"最高位 ≥5 时末位为偶数"。
		return int(round(float(value) / 2.0)) * 2 if lead >= 5 else value
	if lead == 1:
		# 三位有效数字，末位限定 0/5 —— 等价于"必须是 5×步长 的整数倍"。
		var unit := 5 * int(pow(10, maxi(0, digits - 3)))
		return int(round(float(value) / float(unit))) * unit
	var step := int(pow(10, maxi(0, digits - 2)))
	if lead >= 5:
		# 末位偶数 —— 等价于"必须是 2×步长 的整数倍"。
		var even_unit := 2 * step
		return int(round(float(value) / float(even_unit))) * even_unit
	return int(round(float(value) / float(step))) * step


## 三个价格函数都先乘 PRICE_SCALE 再走 price() 取整：
## 乘在**取整之前**，整齐度才不会被 5 倍放大成"2500、3500"这种丑数。
static func level_cost(member: Dictionary) -> int:
	return _scaled(_growth_curve.level_cost(int(member.get("level", 1))))


static func forge_cost(member: Dictionary) -> int:
	return _scaled(_growth_curve.forge_cost(int(member.get("gear", 0))))


## 强化要付的金币。材料是"哪条线"，金币是通用门票，两者同时扣。
static func forge_gold_cost(member: Dictionary) -> int:
	return _scaled(_growth_curve.forge_gold_cost(int(member.get("gear", 0))))


## 出口价格的统一入口：先放大 5 倍，再交给 price() 取整。
static func _scaled(raw: float) -> int:
	return price(int(round(float(raw) * float(PRICE_SCALE))))


## 强化吃哪条线。木材那条（游侠）沿用原来的低成本曲线，其余五条用专属料系数：
## 专属料只喂一个角色，如果还按木材的量，六个角色会在一小时内全部吃满。
static func forge_material(member: Dictionary) -> String:
	return material_of(archetype_of_member(member))


static func forge_amount(member: Dictionary) -> int:
	var base := forge_cost(member)
	if forge_material(member) == "wood":
		return base
	# 专属料乘完系数之后再收一次：材料数量也是摆在按钮上的价格，同样要整齐。
	return price(int(round(float(base) * SPECIALTY_FORGE_RATE)))


## 营火价格的指数：前 10 级走 1.7（前期标定不动），之后走 1.35（后段要能真的爬到）。
## 三个成本函数共用这一份，免得某一条线偷偷用回全段 1.7。
static func _camp_pow(camp_level: int) -> float:
	var steps := maxi(0, camp_level - 1)
	var head := mini(steps, CAMP_UPGRADE_KNEE)
	return pow(CAMP_UPGRADE_RATE, head) * pow(CAMP_UPGRADE_RATE_LATE, maxi(0, steps - CAMP_UPGRADE_KNEE))


static func camp_upgrade_iron(camp_level: int) -> int:
	return maxi(1, _scaled(CAMP_UPGRADE_IRON * _camp_pow(camp_level)))


## 营火天花板：通关几个区域就能扩到第几级。
## 关卡进度是营火的前置，所以"躺着刷钱把营火推满"这条路被堵住了。
static func camp_cap(cleared_regions: int) -> int:
	var chapters := maxi(0, cleared_regions)
	return CAMP_CAP_BASE + CAMP_CAP_STEP * mini(chapters, EARLY_REGION_COUNT) + LATE_CAP_STEP * maxi(0, chapters - EARLY_REGION_COUNT)


## ── 队伍费用 ────────────────────────────────────────────────────────────────
## 只卡人数的话，最优解永远是"带最强的四个"；加上费用之后高天赋成员更贵，
## 编队才需要取舍。费用 = 职业基础 + 天赋档位加成（取三项里最高的一档）。
static var HERO_COST: Dictionary:
	get:
		return Catalog.table("game_balance", "hero_cost", Catalog.EMPTY_DICTIONARY)
static var TALENT_COST_BONUS: Dictionary:
	get:
		return Catalog.table("game_balance", "talent_cost_bonus", Catalog.EMPTY_DICTIONARY)
## 营火 Lv.1 的编队预算。**必须是 9**：开局那两人是掷出来的，
## 最贵的一组是"统领 5 + 法师 4"= 9（营火 Lv.1 只有偏弱/普通两档天赋，不加工本费）。
## 定成 8 的时候，掷出这一组会让开局队伍超预算 —— 界面显示"费用 9/8"，
## 而读档时 restore_state 会按预算裁编队，直接把第二个人踢出队伍。
const COST_BUDGET_BASE := 9
const COST_BUDGET_STEP := 1


static func party_budget(camp_level: int) -> int:
	return COST_BUDGET_BASE + COST_BUDGET_STEP * maxi(0, camp_level - 1)


static func member_cost(member: Dictionary) -> int:
	var base := int(HERO_COST.get(archetype_of_member(member), 3))
	var talent: Dictionary = member.get("talent", {})
	var bonus := 0
	for key in TALENT_KEYS:
		bonus = maxi(bonus, int(TALENT_COST_BONUS.get(talent_tier_id(float(talent.get(key, 1.0))), 0)))
	return base + bonus


## ── 关卡进度、追随者与区域决斗 ───────────────────────────────────────────────
## 一个区域 5 关：1~4 关是可无限刷的挑战关卡，第 5 关是只有一档奖励的区域决斗。
## 进度按胜场累积（可重复刷同一关），决斗另需追随者门槛；
## 追随者只在**首次通关**某关时累积，所以"往回刷早关"刷不出决斗。
const STAGES_PER_REGION := ExpeditionCatalog.STAGES_PER_REGION
const DUEL_STAGE := ExpeditionCatalog.DUEL_STAGE
const PROGRESS_FULL := 4
const DUEL_FOLLOWERS := 3
## 区域决斗首通奖励 2 枚秘银，用于角色突破与天赋等关键养成节点。
static var _stage_rewards: Dictionary = Catalog.table("expedition", "rewards", Catalog.EMPTY_DICTIONARY)
static var DUEL_METALS: int = _stage_rewards.get("duel_metals", 0)
## 重复刷同一关只给这个折扣档。它是**两条挂机线在奖励结构上的分界**：
## 营地挂机稳定全额，关卡线首通有大奖、重复刷要打折，所以往前推才是划算的。
static var REPEAT_RATE: float = _stage_rewards.get("repeat_rate", 0.0)

## Public IDs are global ordinals; old saves and appearance files used region/slot keys.
const LEGACY_DEMO_IDS := {
	"lvl_01_patrol": "stage_demo_001",
	"lvl_02_breach": "stage_demo_002",
	"lvl_03_siege": "stage_demo_003",
}

static func stage_id(region: int, stage: int) -> String:
	return ExpeditionCatalog.stage_id(maxi(0, region) * STAGES_PER_REGION + maxi(1, stage) - 1)

static func canonical_stage_id(id: String) -> String:
	if id.begins_with("r"):
		for region in REGIONS.size():
			for slot in range(1, STAGES_PER_REGION + 1):
				if id == "r%d_s%d" % [region + 1, slot]:
					return stage_id(region, slot)
	return LEGACY_DEMO_IDS.get(id, id)


## 关卡奖励的**唯一口径**：自动战斗与远征都从这里取，
## 不会出现"打同一关、两条线给不同的钱"。
## 挑战关卡 = 区域基准 × (1 + 0.25 × (序号-1))；区域决斗 = 再多三倍并附秘银奖励（只有首通发）。
## 木材始终是金币的一半 —— 营火成本也是 2:1，两条资源线同一比例，谁都不会单独卡住。
static func stage_reward(region: int, stage: int) -> Dictionary:
	var base: Dictionary = REGIONS[clampi(region, 0, REGIONS.size() - 1)]
	var step := maxi(1, stage)
	var scale := 1.0 + float(_stage_rewards.stage_step) * float(step - 1)
	var gold := int(round(float(base.gold) * scale))
	var wood := int(round(float(base.wood) * scale))
	var metals := 0
	if stage >= DUEL_STAGE:
		gold *= int(_stage_rewards.duel_multiplier)
		wood *= int(_stage_rewards.duel_multiplier)
		metals = DUEL_METALS
	return {"gold": gold, "wood": wood, "metals": metals}


## 首通 / 重复刷的实际到手额。first_clear 由存档里的「已通关」列表决定。
static func stage_payout(region: int, stage: int, first_clear: bool) -> Dictionary:
	var full := stage_reward(region, stage)
	if first_clear:
		return {"gold": int(full.gold), "wood": int(full.wood), "metals": int(full.metals)}
	return {"gold": int(floor(float(full.gold) * REPEAT_RATE)),
		"wood": int(floor(float(full.wood) * REPEAT_RATE)), "metals": 0}


## 仅用于折扣文案。扣款仍按实际折扣计算，再取整到金币。
static var RECRUIT_DISCOUNT_LABEL_THRESHOLD: float = _recruitment_values.get("recruit_discount_label_threshold", 0.0)


static func recruit_discount_rate(blessing: Dictionary) -> float:
	var discount := Modifiers.entry(&"climate_and_occasion", &"discount", &"add", float(blessing.get("recruit_discount", 0.0)))
	return clampf(float(Modifiers.evaluate({}, [discount]).discount), 0.0, RECRUIT_DISCOUNT_CAP)


## 招募价：底数 30（乘 PRICE_SCALE 后是 150），每多一人 +20（×5 = +100）。
## 第一个额外成员（第 4 人）150 金币 ≈ 25 分钟的营地收入，但它是"职业线 +1"，
## 后面的每个都是独立材料线，所以涨幅按人数而不是按营火。
static func recruit_cost(roster_size: int, discount_rate := 0.0) -> int:
	var base_cost := _scaled(RECRUIT_BASE + maxi(0, roster_size - RECRUIT_INCLUDED_MEMBERS) * RECRUIT_STEP)
	if discount_rate <= 0.0001:
		return base_cost
	return maxi(1, roundi(float(base_cost) * (1.0 - discount_rate)))


## 天赋：体质（生命）/ 力量（伤害）/ 敏捷（攻速）三个**互相独立**的倍率，
## 招募时随人定下，之后终身有效——它是乘在成长曲线之上的常数，
## 所以 Lv.20 的那个人依旧比同级的另一个多那 12%。
##
## 档位不是等概率（见 TALENT_TIERS）：偏弱与普通占多数，出众以上是长期的小概率惊喜。
const TALENT_KEYS := ["hp", "atk", "spd"]
static var TALENT_LABELS: Dictionary = preload("res://scripts/contracts/glossary.gd").resolve_copy_data(preload("res://data/copy/labels/interface.json").data["game_data.talent_labels"])
## 天赋改成**离散档位**：每档一个固定倍率，档内不再随机。
## 这样界面能直接说"这是出众档"，玩家读得懂；连续倍率只能显示成一个小数。
##
## `camp` 是该档位进入候选池所需的最低营火等级——营火不够时高档位根本抽不到。
## 这条把"抽到更好的天赋"变成"先把营火推上去"，和区域进度接成一条链。
static var TALENT_TIERS: Array:
	get:
		return Catalog.table("game_balance", "talent_tiers", Catalog.EMPTY_ARRAY)
## 每日免费刷一次人选；再想刷就付这个价。常量直接写死乘好的值（PRICE_SCALE=5）。
static var TALENT_REFRESH_COST: int = _recruitment_values.get("talent_refresh_cost", 0)
static var TALENT_FREE_PERIOD: int = _recruitment_values.get("talent_free_period", 0)
## 刷整批新人比刷一个人贵一档：一次换掉大厅里所有还没入队的人的名字与天赋。
## 所以不能按单人的价收。每日免费额度是共用的（talent_free_at 只有一份）。
static var LOBBY_REFRESH_COST: int = _recruitment_values.get("lobby_refresh_cost", 0)


## 新开一局用的随机种子。0 是保留值（=不随机），所以这里必须避开 0。
static func new_run_seed() -> int:
	var stamp := int(Time.get_unix_time_from_system() * 1000.0)
	var jitter := int(Time.get_ticks_usec() & 0xFFFF)
	return absi((stamp + jitter) & 0x7FFFFFFF) + 1


## 天赋是「随人」的：同一个人每次重开世界都会roll出同一组，
## 靠 hero_id + 第几次刷新 做一个稳定的 64 位散列当种子。
## 这样存档里只要记 attempt，天赋本身可以随时重算，也不会因为 RNG 状态漂移。
static func talent_seed(hero_id: String, attempt: int) -> int:
	var value := 1469598103934665603
	for i in hero_id.length():
		value = (value ^ hero_id.unicode_at(i)) * 1099511628211
		value = value & 0x7FFFFFFFFFFFFFFF
	return (value ^ ((attempt + 1) * 2654435761)) & 0x7FFFFFFFFFFFFFFF


## 当前营火等级能抽到的档位池。营火不够时高档位不在池子里——这是"高天赋要等营火"的落点。
static func talent_pool(camp_level: int) -> Array:
	var pool: Array = []
	for tier in TALENT_TIERS:
		if int(tier.camp) <= maxi(1, camp_level):
			pool.append(tier)
	if pool.is_empty():
		pool.append(TALENT_TIERS[0])
	return pool


## 按档位池抽三个倍率。camp_level 决定"能抽到多高"，
## 但结果一旦写进存档就不再随营火变化——想借营火上分只能主动刷新。
static func roll_talent(hero_id: String, attempt: int, camp_level := 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = talent_seed(hero_id, attempt)
	var pool := talent_pool(camp_level)
	var talent := {}
	for key in TALENT_KEYS:
		talent[key] = float(_sample_tier(rng, pool).mult)
	# 保底：三项都落在偏弱档时会让人觉得"这个角色废了"，
	# 随机把其中一项抬到普通档——不改上限，只去掉体感最差的结果。
	var best := 0.0
	for key in TALENT_KEYS:
		best = maxf(best, float(talent[key]))
	if best <= float(TALENT_TIERS[0].mult) + 0.001:
		var pick: String = TALENT_KEYS[rng.randi_range(0, TALENT_KEYS.size() - 1)]
		talent[pick] = float(TALENT_TIERS[1].mult)
	return talent


## 按权重选一个档位。
static func _sample_tier(rng: RandomNumberGenerator, pool: Array) -> Dictionary:
	var total := 0.0
	for tier in pool:
		total += float(tier.weight)
	var roll := rng.randf() * total
	for tier in pool:
		var weight := float(tier.weight)
		if roll > weight:
			roll -= weight
			continue
		return tier
	return pool[pool.size() - 1]


## 倍率 → 档位。给界面显示"这是出众档"用，也和费用挂钩（越高越贵）。
static func talent_tier_of(value: float) -> Dictionary:
	var best: Dictionary = TALENT_TIERS[0]
	var best_gap := 99.0
	for tier in TALENT_TIERS:
		var gap: float = absf(float(tier.mult) - value)
		if gap < best_gap:
			best_gap = gap
			best = tier
	return best


## 某一项的档位名，给界面用。
static func talent_tier(value: float) -> String:
	return String(talent_tier_of(value).name)


static func talent_tier_id(value: float) -> String:
	return String(talent_tier_of(value).id)


## 营火能抽到的最高档（界面用来提示"再升几级能抽到出众"）。
static func next_talent_gate(camp_level: int) -> Dictionary:
	for tier in TALENT_TIERS:
		if int(tier.camp) > maxi(1, camp_level):
			return {"name": String(tier.name), "camp": int(tier.camp)}
	return {}


static func camp_gold(camp_level: int) -> int:
	return maxi(1, int(ceil(camp_level * CAMP_GOLD_PER_LEVEL)))


static func camp_wood(camp_level: int) -> int:
	return maxi(1, int(ceil(camp_level * CAMP_WOOD_PER_LEVEL)))


static func camp_upgrade_gold(camp_level: int) -> int:
	return _scaled(CAMP_UPGRADE_GOLD * _camp_pow(camp_level))


## 木材跟着金币走（恒为一半），但**自己也要过一遍取整**。
## 直接用"金币的一半"会冒出不合规的数：13,500 的一半是 6,750（末位 7，最高位 6 要求偶数），
## 165 的一半是 82.5。所以先按金币算比例，再走 `price()`，允许两边差个一两趴 ——
## "木材只是金币的影子、不会单独卡人"这个设计意图还在，但价格先得整齐。
static func camp_upgrade_wood(camp_level: int) -> int:
	return _camp_wood_cost_from_gold(camp_upgrade_gold(camp_level))


static func _camp_wood_cost_from_gold(gold: int) -> int:
	var ratio := CAMP_UPGRADE_WOOD / CAMP_UPGRADE_GOLD
	return maxi(1, price(int(round(float(gold) * ratio))))


static func camp_upgrade_cost(camp_level: int) -> Dictionary:
	var gold := camp_upgrade_gold(camp_level)
	return {"gold": gold, "wood": _camp_wood_cost_from_gold(gold), "iron": camp_upgrade_iron(camp_level)}
