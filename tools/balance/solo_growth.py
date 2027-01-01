"""Replay measured solo victories in 10-minute steps; sample gold drops with --samples."""

import argparse
import csv
import random
from statistics import mean, quantiles
import json
from collections import Counter
from math import ceil
from pathlib import Path

OUT = Path(".local/artifacts")


def read(name):
    return json.loads(Path("data", name + ".json").read_text(encoding="utf8"))


RULES = read("five_class")
INCOME = RULES["income"]
GEAR = read("progression/gear_prices")
DROPS = read("progression/stage_drops")
RAW = ("iron", "hide", "dust")
OLD = [500, 2500, 12500]
TRIAL = [500, 750, 1000, 1300, 1650, 2050, 2500, 3000, 3600, 4300]


def price(q, rank):
    factor = (rank**4 + 20 * rank) / 10200
    units = ceil(GEAR["units_max"][q] * factor)
    cost = Counter(gold=3 * ceil(GEAR["gold_max"][q] * factor))
    for key, slot in zip(RAW, ("weapon", "armor", "trinket")):
        cost[key] = GEAR["factor"][slot] * units
    return cost


def drops(stage, rates):
    weights = next(
        b["weights"] for b in reversed(DROPS["bands"]) if b["stage"] <= stage
    )
    result = Counter()
    for q, weight in enumerate(weights):
        chance = weight / sum(weights)
        if q >= 3:
            result["sets" + str(q)] += chance / 3
            continue
        if q < 2:
            chance += weight / sum(weights[:2])
        chance *= 1 - DROPS["affix_percent"][q] / 100
        result["refund"] += chance * ceil(GEAR["base_gold"][q] * rates[q] / 100)
        for key, k in zip(RAW, (6, 3, 1)):
            units = ceil(GEAR["base_units"][q] * k * (0.5 if q < 2 else 1))
            result[key] += chance * ceil(units * rates[q] / 100) / 3
    return result


class GoldRoute:
    """Keep all gold gear. Follow the reference lineup including the stage 30 hire."""

    crew = ("rogue", "cleric", "knight", "ranger", "mage", "ranger")

    def __init__(self, seed, strategy):
        self.strategy = strategy
        self.rng = random.Random(seed)
        self.stock = Counter()
        self.used = 0
        self.pending = ""
        self.complete = 0
        self.odds = {
            stage: next(
                b["weights"][4] for b in reversed(DROPS["bands"]) if b["stage"] <= stage
            )
            for stage in range(1, 101)
        }

    def roll(self, stage, cleared, target, wallet):
        # The only job-specific slot is the weapon. Keep surplus for the next hero.
        if not self.odds[stage]:
            return 0
        config = DROPS["gold_order"]
        if (
            self.strategy == "orders"
            and not self.pending
            and self.used < len(config["unlock"])
            and cleared >= config["unlock"][self.used]
            and wallet["gold"] >= config["price"]
        ):
            quota = sum(cleared >= gate for gate in config["unlock"]) - self.used
            need = Counter(self.crew[:target])
            need.update({"armor": target, "trinket": target})
            missing = need - self.stock
            if 0 < sum(missing.values()) <= quota:
                self.pending = max(missing, key=missing.get)
                wallet["gold"] -= config["price"]
        if self.rng.randrange(10000) >= self.odds[stage]:
            return 0
        # Always draw all three random values, even for directed drops, for paired trials.
        slot = self.rng.choice(("weapon", "armor", "trinket"))
        job = self.rng.choice(tuple(RULES["roles"]))
        if self.pending:
            slot = self.pending
            self.used += 1
            self.pending = ""
        elif slot == "weapon":
            if self.strategy == "random":
                slot = job
            else:
                weapons = Counter(self.crew) - self.stock
                slot = next(iter(weapons), job)
        self.stock[slot] += 1
        previous = self.complete
        while self.complete < len(self.crew):
            goal = self.complete + 1
            if (
                min(self.stock["armor"], self.stock["trinket"]) < goal
                or Counter(self.crew[:goal]) - self.stock
            ):
                break
            self.complete = goal
        return self.complete - previous


def run(rows, mode, hours, training=0, route=None):
    trial = mode.startswith("trial")
    rates = [30, 40, 55] if mode in ("trial-all", "trial-recycle") else [90] * 3
    if mode == "no-auto":
        rates = [0] * 3
    wallet, spent, earned = Counter(), Counter(), Counter()
    gear = {}
    ticks = 0
    records = []
    cache = {}
    for row in rows:
        n, size, level = row["stage"], row["size"], row["level"]
        q, rank, quality, promoted, *gold = row["gear"]
        bill = Counter()
        # Opening uses the separate no-wait first-fifteen regression.
        if n >= 16:
            bill["handbooks"] = (
                sum(RULES["xp"][: level - 1]) * size - spent["handbooks"]
            )
            bill["promotion_stones"] = (
                promoted * sum(INCOME["aptitude"]["stone_costs"][:quality])
                - spent["promotion_stones"]
            )
            for i, gate in enumerate(RULES["breakthrough"]["levels"], 1):
                if level > gate:
                    key = f"break_{i}"
                    bill[key] = size - spent[key]
                    bill["gold"] += bill[key] * RULES["breakthrough"]["gold"][i - 1]
            for hero in range(size):
                target = 4 if gold and hero < gold[0] else q
                old, prev = gear.get(hero, (-1, 0))
                if old != target and target == 2:
                    bill["gold"] += 3 * GEAR["base_gold"][target]
                    for k, factor in zip(RAW, (6, 3, 1)):
                        bill[k] += factor * GEAR["base_units"][target]
                if old != target and target >= 3:
                    bill[f"sets{target}"] += 1
                bill.update(price(target, rank))
                if old >= 0:
                    prior = price(old, prev)
                    if old != target:
                        prior = Counter({k: ceil(v * 0.9) for k, v in prior.items()})
                    bill.subtract(prior)
                gear[hero] = (target, rank)

        waits = Counter()
        while any(wallet[k] + 1e-7 < v for k, v in bill.items()):
            stage = n - 1
            # Farm specific stones before switching back to the furthest certificate.
            for key in [
                "break_1",
                "break_2",
                "break_3",
                "break_4",
                "promotion_stones",
                "iron",
                "hide",
                "dust",
            ]:
                if wallet[key] + 1e-7 >= bill[key]:
                    continue
                if key.startswith("break"):
                    stage = [7, 27, 47, 67][int(key[-1]) - 1]
                    if stage > n - 1:
                        tier = int(key[-1])
                        recipe = DROPS["recipes"][tier - 2]
                        if recipe["stage"] >= n:
                            raise ValueError((n, key))
                        stage = [7, 27, 47][tier - 2]
                        source = f"break_{tier - 1}"
                        if wallet[source] - bill[source] >= recipe["up"]:
                            wallet[source] -= recipe["up"]
                            wallet[key] += 1
                            stage = 0
                else:
                    suffix = ["promotion_stones", *RAW].index(key)
                    stage -= (stage - suffix) % 10
                break
            if not stage:
                continue
            if stage == n - 1 and wallet["sets3"] < bill["sets3"] and n > 28:
                stage = 28
            if stage not in cache:
                cache[stage] = drops(stage, rates)
            income = cache[stage].copy()
            if route is not None:
                target_sets = size if q == 4 else (gold[0] if gold else 0)
                income["sets4"] = route.roll(stage, n - 1, target_sets, wallet)
            special = DROPS["specialties"][stage % 10]
            if "break_tier" in special:
                tier = 1 + sum(stage >= recipe["stage"] for recipe in DROPS["recipes"])
                special = {f"break_{tier}": 1}
            income.update(special)
            # Craft missing purple pieces using specialty materials (pooled slots).
            if (
                stage == 28
                and wallet["purple"] >= 3 * GEAR["base_purple"]
                and wallet["sets3"] < bill["sets3"]
            ):
                wallet["purple"] -= 3 * GEAR["base_purple"]
                wallet["sets3"] += 1
                bill["gold"] += 3 * GEAR["base_gold"][3]
                for k, factor in zip(RAW, (6, 3, 1)):
                    bill[k] += factor * GEAR["base_units"][3]
            band = int(stage > 10) + int(stage > 30)
            speed = 1 + min(
                0.25, INCOME["victory_seconds"] / rows[stage - 1]["seconds"]
            )
            idx = (stage - 1) // 10
            if trial:
                base, bonus = TRIAL[idx], 1.15
            elif mode == "main":
                base, bonus = OLD[band], 1.5
            else:
                base, bonus = (
                    INCOME["handbooks"]["hourly"][(stage - 1) // 5],
                    INCOME["handbooks"]["specialty_factor"],
                )
            books = base * (
                1 + training * INCOME["handbooks"]["training_bonus_pct"] / 100
            )
            if stage % 5 == 0:
                books *= bonus
            income["handbooks"] += (
                (books + size * INCOME["handbooks"]["personal_hourly"][band])
                * speed
                / 6
            )
            direct = (
                [300, 350, 350, 400, 400, 450, 450, 500, 500, 550][idx]
                if mode == "trial-all"
                else INCOME["gold"][band]
            )
            income["gold"] = direct * speed / 6 + income["refund"]
            raw = max(
                RAW, key=lambda k: (bill[k] - wallet[k]) / (12, 6, 2)[RAW.index(k)]
            )
            income[raw] += (12, 6, 2)[RAW.index(raw)] / 6
            for k, v in bill.items():
                if wallet[k] + 1e-7 < v:
                    waits[k] += 1
            wallet.update(income)
            earned.update(income)
            ticks += 1
            if ticks > 500000:
                raise ValueError((n, bill, wallet))
        wallet.subtract(bill)
        spent.update(bill)
        band = int(n > 10) + int(n > 30)
        wallet["gold"] += INCOME["clear"][band]
        wallet["handbooks"] += (
            INCOME["xp"][band] if n <= 50 else INCOME["return_clear_xp"][(n - 1) % 5]
        )
        if n == 1 or n % INCOME["aptitude"]["first_clear_interval"] == 0:
            wallet["promotion_stones"] += INCOME["aptitude"]["first_clear_stones"]
        materials = RULES["materials"]
        region, slot = divmod(n - 1, 5)
        for j, key in enumerate(RAW):
            if slot == 4 or j == (region % 3 if slot == 3 else slot):
                wallet[key] += (
                    materials["boss_first" if slot == 4 else "first"][band]
                    * materials["yield_factor"][key]
                )
        wallet.update(DROPS["first"].get(str(n), {}))
        records.append(
            dict(
                mode=mode,
                hours=hours,
                training=training,
                stage=n,
                days=round(ticks / (6 * hours), 2),
                bottleneck=max(waits, key=waits.get, default="-"),
                refund=int(earned["refund"]),
                orders=route.used if route else 0,
                gold_items=sum(route.stock.values()) if route else 0,
                **{k: int(wallet[k]) for k in ["gold", "handbooks", *RAW]},
            )
        )
    return records


def sample(rows, count):
    """Fixed seeds. Do not pool three random gold pieces into a guaranteed set."""
    with (OUT / "solo_random.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(
            [
                "economy",
                "strategy",
                "stage",
                "mean_days",
                "median_days",
                "p90_days",
                "mean_gold",
                "mean_orders",
                "mean_gold_items",
            ]
        )
        for mode, strategy in [
            ("main", "preference"),
            ("branch", "random"),
            ("branch", "preference"),
            ("branch", "orders"),
        ]:
            runs = []
            for seed in range(20261227, 20261227 + count):
                route = GoldRoute(seed, strategy)
                path = run(rows, mode, 24, route=route)
                assert route.complete == 6 and not route.pending and route.used <= 3
                assert all(
                    r["gold"] >= 0
                    and r["orders"]
                    <= sum(r["stage"] > s for s in DROPS["gold_order"]["unlock"])
                    for r in path
                )
                runs.append(path)
            for n, stage in enumerate(zip(*runs), 1):
                days = [r["days"] for r in stage]
                qs = quantiles(days, n=10, method="inclusive")
                values = [
                    mean(days),
                    qs[4],
                    qs[8],
                    *(
                        mean(r[k] for r in stage)
                        for k in ("gold", "orders", "gold_items")
                    ),
                ]
                row = [mode, strategy, n, *[round(x, 2) for x in values]]
                writer.writerow(row)
                if n in (80, 100):
                    print(row, flush=True)
            stream.flush()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--samples",
        type=int,
        default=0,
        help="paired stochastic runs per route (at least 2)",
    )
    args = parser.parse_args()
    if args.samples < 0 or args.samples == 1:
        parser.error("use 0 or at least two samples")
    rows = [json.loads(line) for line in (OUT / "solo.jsonl").read_text().splitlines()]
    if [r["stage"] for r in rows] != list(range(1, 101)) or any(
        r["seconds"] <= 0
        or r["size"] != 2 + sum(r["stage"] > s for s in (3, 8, 15, 30))
        for r in rows
    ):
        raise ValueError("Require 100 victories and the solo recruitment order")
    with (OUT / "solo.csv").open("w", newline="") as stream:
        writer = None
        for mode in [
            "main",
            "trial-books",
            "trial-recycle",
            "trial-all",
            "branch",
            "no-auto",
        ]:
            for hours, training in [(24, 0), (16, 0), (8, 0), (24, 5)]:
                records = run(rows, mode, hours, training)
                if not writer:
                    writer = csv.DictWriter(stream, fieldnames=records[0])
                    writer.writeheader()
                writer.writerows(records)
                if hours == 24:
                    print(
                        mode,
                        training,
                        [records[i - 1]["days"] for i in (30, 60, 80, 100)],
                        records[-1],
                    )

    if args.samples:
        sample(rows, args.samples)
