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
DEPENDENCIES = (CAMPAIGN, "data/characters.json")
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


def talents(tree):
    caps = tree["caps"]
    require(len(caps) == 5 and all(map(positive, caps)) and caps == sorted(caps) and caps[0] >= 7, "品质点数")
    require(tree["unlock"] == {"basic": 0, "tech": 1, "passive": 2, "ult": 3}
            and all(type(v) is int for v in tree["unlock"].values()), "技能解锁")
    depths = tree["depth_breaks"]
    require(len(depths) == 6 and all(type(v) is int and 0 <= v <= 4 for v in depths)
            and depths == sorted(depths) and depths[0] == 0, "天赋深度")
    rows = tree["basic_points"]
    require(len(rows) == 3, "普攻突破阶段")
    for row in rows:
        require(len(row) == 5 and all(map(positive, row)) and row == sorted(row)
                and all(v < cap for v, cap in zip(row, caps)), "普攻点数")
    require(all(list(col) == sorted(col) for col in zip(*rows)), "普攻点数回退")
    require(tree["catch_up"].keys() == {"tech", "passive", "ult"}, "技能追赶")
    for slot, curve in tree["catch_up"].items():
        require(len(curve) == 9 - 2 * tree["unlock"][slot] and all(map(positive, curve))
                and curve == sorted(curve) and curve[-1] <= 6, slot)
    placeholder = tree["placeholder"]
    require(placeholder["name"] and placeholder["description"]
            and placeholder["effects"] == [{"kind": "noop", "value": 0}], "占位节点")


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
    classes = career["classes"]
    require(classes.keys() == book["roles"].keys(), "职业引用")
    branches = [branch for row in classes.values() for branch in row["branches"]]
    require(len(set(branches)) == len(branches) and not set(branches).intersection(classes), "重复分支")
    require(career["kits"].keys() == set(classes) | set(branches), "技能包引用")
    for role, row in classes.items():
        require(len(row["branches"]) >= 2, role)
        for key in [role, *row["branches"]]:
            handler = career["kits"][key]["handler"]
            require(handler in book["roles"][role]["ids"] and handler in book["heroes"], f"{key} 技能 {handler}")
            require({"basic", "tech", "ult", "passive"} <= book["heroes"][handler]["skill_cues"].keys(), handler)
    talents(tree)
    exchange(book["materials"]["exchange"])
    income = book["income"]
    require(positive(income["victory_seconds"]) and 1 <= income["handbooks"]["specialty_factor"] <= 10, "收益")
    for rates in [income["gold"], income["wood"], income["handbooks"]["hourly"], income["handbooks"]["personal_hourly"]]:
        require(len(rates) == 3 and all(map(positive, rates)), "收益档")
    require(all(positive(income["payout"][k]) for k in ("gold", "wood")), "发放批次")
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
    rates = drops["affix_percent"]
    require(isinstance(rates, list) and len(rates) == 5 and rates[:2] == [0, 0]
            and all(type(rate) is int and 0 <= rate <= 100 for rate in rates), "装备掉落附魔概率")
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
    for rows, extra in [(drops["first"].values(), {"wood", "idle_scrolls"}), (drops["specialties"], {"break_tier"})]:
        for row in rows:
            require(row and row.keys() <= RESOURCES | extra and all(map(positive, row.values())), f"掉落 {row}")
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
    return {"revision": store.revision(raw), "value": {k: raw[f].decode() for k, f in FILES.items()}}


def prepare(store, req):
    from catalog import Conflict
    raw = store.read([*FILES.values(), *DEPENDENCIES])
    if store.revision(raw) != req["revision"]:
        raise Conflict("养成配置或关卡已更改，请保留草稿后重新载入")
    proposed = raw.copy()
    for key, text in req["value"].items():
        require(key in FILES and isinstance(text, str), "配置文件")
        proposed[FILES[key]] = text.encode()
    check(proposed)
    return store.diff(raw, {file: strict(text) for file, text in proposed.items()})
