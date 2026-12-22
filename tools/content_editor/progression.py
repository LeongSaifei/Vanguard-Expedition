"""Progression source documents shared by the editor and the content pipeline."""
from fractions import Fraction
import json
import math
import re

FILES = {"five_class": "data/five_class.json", **{
    name: f"data/progression/{name}.json" for name in (
        "careers", "talents", "gear_attributes", "gear_blueprints", "gear_prices",
        "gear_effects", "stage_drops",
    )
}}
CAMPAIGN = "data/expedition/campaign.json"
WAVES = "data/expedition/waves.json"
DEPENDENCIES = (CAMPAIGN, "data/characters.json", WAVES)
RAW = {"iron", "hide", "dust"}
RESOURCES = RAW | {"handbooks", "stone", "gold", "gold_mat", "purple", "aptitude_tickets",
                  "promotion_stones", "break_1", "break_2", "break_3", "break_4"}


def require(condition, context):
    if not condition:
        raise ValueError(f"养成配置无效 · {context}")


def strict(text):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"重复 ID {key}")
            result[key] = value
        return result
    def finite(token):
        value = float(token)
        require(math.isfinite(value), token)
        return value
    return json.loads(text, object_pairs_hook=unique, parse_float=finite, parse_constant=finite)


def positive(value):
    return type(value) is int and 0 < value <= 1_000_000_000


def talents(nodes):
    for key, node in nodes.items():
        require(positive(node["max_rank"]) and type(node["threshold"]) is int and node["threshold"] >= 0, key)
        effect = node["effect"]
        require(effect["kind"] in {"extra_pct", "double_cast", "area_cast", "cast_energy", "cast_haste"}
                and type(effect["value"]) in (float, int) and 0 < effect["value"] <= 10000, key)
        if effect["kind"] == "extra_pct":
            require(effect["stat"] in {"atk", "hp", "armor"}, key)
        seen, groups, current = set(), set(), key
        while current:
            require(current in nodes and current not in seen, f"{key} 前置缺失或成环 {current}")
            seen.add(current)
            for field in ("group", "replace_slot"):
                group = nodes[current].get(field)
                if group:
                    require((field, group) not in groups, f"{key} 前置互斥 {group}")
                    groups.add((field, group))
            current = nodes[current]["requires"]
        available = {}
        pending = set(nodes) - {key}
        while pending:
            points = sum(available.values())
            eligible = {k for k in pending if nodes[k]["threshold"] <= points
                        and (not nodes[k]["requires"] or nodes[k]["requires"] not in pending | {key})
                        and nodes[k].get("group") != node.get("group", "")}
            if not eligible:
                break
            for k in eligible:
                slot = nodes[k].get("group", k)
                available[slot] = max(available.get(slot, 0), nodes[k]["max_rank"])
            pending -= eligible
        require(node["threshold"] <= sum(available.values()), f"不可达 {key}")


def exchange(edges):
    require(edges.keys() == RAW, "兑换材料")
    values = dict.fromkeys(RAW, Fraction(1))
    for _ in RAW:
        changed = False
        for src, rows in edges.items():
            require(rows.keys() == RAW - {src}, f"兑换目标 {src}")
            for dst, (cost, gain) in rows.items():
                require(positive(cost) and positive(gain), f"{src} / {dst}")
                amount = values[src] * Fraction(gain, cost)
                if amount > values[dst]:
                    values[dst] = amount
                    changed = True
        if not changed:
            return
    raise ValueError("材料兑换存在套利循环")


def validate(data, stages, characters):
    book, career, tree, drops = (data[k] for k in ("five_class", "careers", "talents", "stage_drops"))
    require({"roles", "xp", "talent_levels", "camp_progression", "buildings", "heroes", "skill",
             "enhance", "income", "materials", "breakthrough", "gear_recipe", "market", "growth"}
            <= book.keys(), "成长配置缺失")
    require(len(book["xp"]) == 99 and all(map(positive, book["xp"])), "升级经验")
    templates = [uid for row in book["roles"].values() for uid in row["ids"]]
    require(len(set(templates)) == len(templates) and set(templates) == book["heroes"].keys(), "职业模板")
    for uid, hero in book["heroes"].items():
        require(hero["character_id"] in characters, f"{uid} 外观引用")
        require(hero["hp"] > 0 and hero["atk"] > 0 and hero["interval"] > 0 and hero["reach"] > 0, uid)
        require({"basic", "tech", "ult", "passive"} <= hero["skill_cues"].keys(), uid)
        for slot in ("tech", "ult"):
            pairs = hero["rates"][slot]
            displayed = re.findall(r"(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%", hero["kit"][slot])
            require(pairs and pairs == [[float(a), float(b)] for a, b in displayed]
                    and all(type(n) in (float, int) and n > 0 for pair in pairs for n in pair), f"{uid} 技能倍率 {slot}")
    for key in ("hp", "atk"):
        coeffs = book["growth"][key]
        require(len(coeffs) == 2 and all(type(n) in (float, int) and n >= 0 for n in coeffs), f"{key} 属性成长")
    late = book["growth"]
    require(type(late["late_start"]) is int and 1 <= late["late_start"] <= 100, "后段成长起始等级")
    require(type(late["late_cubic"]) in (float, int) and late["late_cubic"] >= 0, "后段成长系数")
    classes = career["classes"]
    require(classes.keys() == book["roles"].keys(), "职业引用")
    branches = [branch for row in classes.values() for branch in row["branches"]]
    require(len(set(branches)) == len(branches) and not set(branches).intersection(classes), "重复分支")
    require(tree["variants"].keys() == set(branches), "分支天赋引用")
    require(career["kits"].keys() == set(classes) | set(branches), "技能包引用")
    for role, row in classes.items():
        require(len(row["branches"]) >= 2, role)
        for key in [role, *row["branches"]]:
            handler = career["kits"][key]["handler"]
            require(handler in book["roles"][role]["ids"] and handler in book["heroes"], f"{key} 技能 {handler}")
            require({"basic", "tech", "ult", "passive"} <= book["heroes"][handler]["skill_cues"].keys(), handler)
    for key, variant in tree["variants"].items():
        follow = variant["followup"]
        require(follow["tag"] in {"breach", "slow", "haste", "wall", "chill"}
                and 0 < follow["seconds"] <= 3600 and variant["swift"] and variant["steady"], key)
    for key in ("common", "branch"):
        talents(tree[key])
    require(positive(tree["level_step"]), "天赋等级")
    exchange(book["materials"]["exchange"])
    income = book["income"]
    require(positive(income["victory_seconds"]) and 1 <= income["handbooks"]["specialty_factor"] <= 10, "收益")
    require(positive(book["market"]["recruit"]) and positive(book["market"]["direct"]), "招募金币")
    for key in ["daily_first_repeat_stones", "daily_first_repeat_tickets"]:
        require(positive(income["aptitude"][key]), key)
    require(type(income["handbooks"]["training_bonus_pct"]) is int and income["handbooks"]["training_bonus_pct"] >= 0, "训练场增益")
    for building in book["buildings"].values():
        require(all(type(cost) is int and cost >= 0 for cost in building[1:]), "建筑木材")
    for rates in [income["gold"], income["wood"], income["handbooks"]["personal_hourly"]]:
        require(len(rates) == 3 and all(map(positive, rates)), "收益档")
    hourly = income["handbooks"]["hourly"]
    require(len(hourly) == 20 and all(map(positive, hourly)), "每五关一档手札")
    require(all(a <= b for a, b in zip(hourly, hourly[1:])), "后续区域基础手札不可减少")
    require(all(positive(income["payout"][k]) for k in ("gold", "wood")), "发放批次")
    for key in ["return_clear_xp", "return_clear_gold"]:
        require(len(income[key]) == 5 and all(map(positive, income[key])), key)
    clock = income["time"]
    require(positive(clock["fullHours"]) and clock["fullHours"] <= 24
            and positive(clock["rate"]) and positive(clock["slow"]) and clock["slow"] <= clock["rate"]
            and positive(clock["halfWins"]) and positive(clock["repeatCeil"]), "每日挂机与重刷")
    for values, size, name in (
        (book["breakthrough"]["gold"], 4, "突破金币"),
        (income["aptitude"]["stone_costs"], 4, "升品石"),
        (income["aptitude"]["ticket_costs"], 3, "洗练符"),
    ):
        require(len(values) == size and all(map(positive, values)) and values == sorted(values), name)
    bonus = book["camp_progression"]["wood_bonus_pct"]
    require(len(bonus) == len(book["buildings"]["fire"]) - 1 and all(type(v) is int and v >= 0 for v in bonus)
            and bonus == sorted(bonus), "营火木材加成")
    require(positive(tree["per_break"]) and positive(tree["per_quality"]), "天赋点数")
    plans = data["gear_blueprints"]
    require(plans["cost"].keys() == {"normal", "purple", "gold"}
            and plans["cost"]["normal"].keys() == RAW
            and plans["cost"]["purple"].keys() == {"purple"}
            and plans["cost"]["gold"].keys() == {"gold_mat"}, "图纸材料")
    require(len(plans["series"]) == 6 and set(plans["series"]) == data["gear_effects"]["effects"].keys(), "套装引用")
    for row in data["gear_effects"]["effects"].values():
        for key, size in [("min_bp", 3), ("set_bp", 5)]:
            require(len(row[key]) == size and all(0 < n <= 10000 for n in row[key]), key)
    for key in [*classes, "armor", "trinket"]:
        for field in ("base", "growth"):
            vector = data["gear_attributes"][key][field]
            require(len(vector) == 5 and all(map(positive, vector)), key)
    for key in ("gold_max", "units_max", "base_gold", "base_units", "change_purple"):
        vector = data["gear_prices"][key]
        require(len(vector) == 5 and all(map(positive, vector)), key)
    previous = 0
    for band in drops["bands"]:
        weights = band["weights"]
        require(previous < band["stage"] <= stages and len(weights) == 5 and
                all(type(n) is int and n >= 0 for n in weights) and sum(weights) == 10000, "掉落概率")
        previous = band["stage"]
    require(drops["bands"][0]["stage"] == 1 and len(drops["recipes"]) == 3, "掉落起点与突破配方")
    require(all(a["stage"] < b["stage"] for a, b in zip(drops["recipes"], drops["recipes"][1:])), "配方顺序")
    for row in drops["recipes"]:
        require(1 <= row["stage"] <= stages and positive(row["down"]) and positive(row["up"])
                and row["down"] <= row["up"], "突破兑换套利")
    for key, jobs in drops["recruits"].items():
        require(1 <= int(key) <= stages and set(jobs) <= classes.keys(), f"招募 {key}")
    for stage in [*drops["first"], drops["workshop_stage"], drops["squad_stage"]]:
        require(1 <= int(stage) <= stages, f"关卡 {stage}")
    sources = set()
    for first in drops["first"].values():
        require(first.keys() <= RESOURCES, "首通材料")
    for row in drops["specialties"] + list(drops["first"].values()):
        require(row and row.keys() <= RESOURCES | {"break_tier"} and all(map(positive, row.values())), f"掉落 {row}")
        sources.update(row)
    require(RESOURCES <= sources and drops["specialties"], f"材料无来源 {RESOURCES - sources}")
    for name, cost in plans["cost"].items():
        require(cost and cost.keys() <= sources and all(map(positive, cost.values())), f"图纸成本 {name}")
    for key, material in drops.get("refining", {}).items():
        require(re.fullmatch("[a-z][a-z0-9_]*", key) and key not in RESOURCES and material["name"]
                and material["target"] in RAW and positive(material["units"])
                and positive(material["stage"]) and material["stage"] <= stages, f"关卡材料 {key}")


def check(raw):
    try:
        data = {key: strict(raw[file]) for key, file in FILES.items()}
        validate(data, len(strict(raw[CAMPAIGN])["regions"]) * 5, strict(raw["data/characters.json"]))
    except (KeyError, IndexError, AttributeError, TypeError, OverflowError) as exc:
        raise ValueError(f"养成配置字段错误 {exc}") from exc


def index(store):
    raw = store.read([*FILES.values(), *DEPENDENCIES])
    values = {k: raw[f].decode() for k, f in FILES.items()}
    # Keep formations, skills and shared wave membership under the stage editor.
    scales = {k: v["template"]["scale"] for k, v in strict(raw[WAVES]).items()}
    values["wave_scales"] = json.dumps(scales, indent=2)
    return {"revision": store.revision(raw), "value": values}


def prepare(store, req):
    from catalog import Conflict
    raw = store.read([*FILES.values(), *DEPENDENCIES])
    if store.revision(raw) != req["revision"]:
        raise Conflict("养成配置或关卡已更改，请保留草稿后重新载入")
    proposed = raw.copy()
    for key, text in req["value"].items():
        if key == "wave_scales" and isinstance(text, str):
            scales = strict(text)
            waves = strict(raw[WAVES])
            require(isinstance(scales, dict) and scales.keys() == waves.keys(), "敌人模板")
            for wave, scale in scales.items():
                require(type(scale) in (float, int) and 0.001 <= scale <= 1000, f"敌人强度 {wave}")
                if waves[wave]["template"]["scale"] != scale:
                    waves[wave]["template"]["scale"] = scale
            proposed[WAVES] = json.dumps(waves, ensure_ascii=False).encode()
            continue
        require(key in FILES and isinstance(text, str), "配置文件")
        proposed[FILES[key]] = text.encode()
    check(proposed)
    return store.diff(raw, {file: strict(text) for file, text in proposed.items()})
