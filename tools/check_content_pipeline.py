#!/usr/bin/env python3
"""Cross-table content pipeline validator for NPC copy, markup tokens, and expedition stages."""
from __future__ import annotations

import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]

_BOND_NUM = r"(?:\d+|%(?:\([^)]+\))?[dfs]|\{[^}]+\})"
BOND_LEAK_RE = re.compile(
    rf"(?:情谊|好感)(?:值|度)?\s*[+＋\-－]\s*{_BOND_NUM}"
    rf"|(?:情谊值|好感度|好感值)\s*[:：]?\s*{_BOND_NUM}"
    rf"|[+＋\-－]\s*{_BOND_NUM}\s*(?:点)?\s*(?:情谊|好感)(?:值|度)?"
)
LEGACY_LEVEL_COPY_RE = re.compile(r"\bLv\.\s*\d")
VALID_TOKEN_PREFIXES = ("term:", "icon:", "level:")


def _reject_dup_keys(pairs: list[tuple[str, object]]) -> dict[str, object]:
    out: dict[str, object] = {}
    for k, v in pairs:
        if k in out:
            raise ValueError(f"duplicate JSON key {k!r}")
        out[k] = v
    return out


def _load_json_strict(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_reject_dup_keys)


def _check_brace_placeholders(text: str) -> list[str]:
    """Ensure named format placeholders {name} have balanced braces."""
    errs: list[str] = []
    depth = 0
    for idx, ch in enumerate(text):
        if ch == "{":
            depth += 1
            if depth > 1:
                errs.append(f"nested '{{' at offset {idx}")
        elif ch == "}":
            if depth == 0:
                errs.append(f"unmatched '}}' at offset {idx}")
            else:
                depth -= 1
    if depth > 0:
        errs.append("unclosed '{' placeholder")
    return errs


def _iter_strings(obj, path: str = ""):
    if isinstance(obj, str):
        yield path, obj
    elif isinstance(obj, dict):
        for k, v in obj.items():
            sub = f"{path}.{k}" if path else str(k)
            yield from _iter_strings(v, sub)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            yield from _iter_strings(v, f"{path}[{i}]")


def check_markup_tokens(text: str) -> list[str]:
    """Return list of syntax errors for [[...]] tokens in a copy string."""
    errs: list[str] = []
    pos = 0
    while True:
        start = text.find("[[", pos)
        close = text.find("]]", pos)
        if start == -1 and close == -1:
            break
        if close != -1 and (start == -1 or close < start):
            errs.append(f"unmatched ']]' at offset {close}")
            pos = close + 2
            continue
        end = text.find("]]", start + 2)
        if end == -1:
            errs.append(f"unclosed '[[' at offset {start}")
            break
        nested = text.find("[[", start + 2, end)
        if nested != -1:
            errs.append(f"nested '[[' before ']]' at offset {nested}")
        inner = text[start + 2 : end]
        if not inner.startswith(VALID_TOKEN_PREFIXES):
            errs.append(f"unknown token prefix '[[{inner}]]'")
        pos = end + 2
    return errs


def validate_repo(root: Path = ROOT) -> tuple[list[str], dict[str, int]]:
    errors: list[str] = []
    data = root / "data"

    from content_editor import progression
    try:
        paths = [*progression.FILES.values(), *progression.DEPENDENCIES]
        progression.check({file: (root / file).read_bytes() for file in paths})
    except (ValueError, OSError) as exc:
        errors.append(f"progression: {exc}")

    # Load primary registries
    camp_npcs = json.loads((data / "camp_npcs.json").read_text(encoding="utf-8"))
    npc_ids = {row["id"] for row in camp_npcs.get("neighbors", []) if isinstance(row, dict) and "id" in row}
    occasions_raw = json.loads((data / "occasions.json").read_text(encoding="utf-8"))
    occasion_ids = {row["id"] for row in occasions_raw if isinstance(row, dict) and "id" in row}
    bag_shop = json.loads((data / "bag_shop.json").read_text(encoding="utf-8"))
    items_raw = bag_shop.get("items", {})
    if isinstance(items_raw, dict):
        item_ids = set(items_raw.keys())
    else:
        item_ids = {row["id"] for row in items_raw if isinstance(row, dict) and "id" in row}

    # 1. Validate NPC 4.0-6.0 story/copy tables (camp_npc_stories.json + copy/npc_trinkets.json)
    stories_path = data / "camp_npc_stories.json"
    trinkets_path = data / "copy" / "npc_trinkets.json"

    stories = json.loads(stories_path.read_text(encoding="utf-8"))
    date_keys = set(stories.get("romance_dates", {}).keys())
    vow_keys = set(stories.get("wedding_vows", {}).keys())
    whisper_keys = set(stories.get("spouse_whispers_by_id", {}).keys())
    bday_keys = set(stories.get("birthdays", {}).keys())
    if not date_keys:
        errors.append("camp_npc_stories.json: romance_dates is empty")
    for label, keyset in (
        ("birthdays", bday_keys),
        ("romance_dates", date_keys),
        ("wedding_vows", vow_keys),
        ("spouse_whispers_by_id", whisper_keys),
    ):
        unknown = sorted(keyset - npc_ids)
        if unknown:
            errors.append(f"camp_npc_stories.json:{label} references unknown npc_id(s): {unknown}")
    missing_bdays = sorted(npc_ids - bday_keys)
    if missing_bdays:
        errors.append(f"camp_npc_stories.json:birthdays missing neighbor(s): {missing_bdays}")
    if date_keys != vow_keys or date_keys != whisper_keys:
        errors.append(
            f"camp_npc_stories.json: romanceable NPC sets disagree "
            f"(dates={len(date_keys)}, vows={len(vow_keys)}, whispers={len(whisper_keys)})"
        )

    fest_map = stories.get("festival_specs", {})
    unknown_fests = sorted(set(fest_map.keys()) - occasion_ids)
    if unknown_fests:
        errors.append(f"camp_npc_stories.json:festival_specs references unknown occasion_id(s): {unknown_fests}")
    for fid, fspec in fest_map.items():
        if not isinstance(fspec, dict):
            errors.append(f"camp_npc_stories.json:festival_specs.{fid} must be an object")
            continue
        item_id = fspec.get("item_id", "")
        if item_id and item_id not in item_ids:
            errors.append(f"camp_npc_stories.json:festival_specs.{fid}.item_id '{item_id}' not found in data/bag_shop.json")
    stroll_keys = set(stories.get("stroll_specs", {}).keys())
    unknown_strolls = sorted(stroll_keys - npc_ids)
    missing_strolls = sorted(npc_ids - stroll_keys)
    if unknown_strolls:
        errors.append(f"camp_npc_stories.json:stroll_specs references unknown npc_id(s): {unknown_strolls}")
    if missing_strolls:
        errors.append(f"camp_npc_stories.json:stroll_specs missing neighbor(s): {missing_strolls}")

    trinkets = json.loads(trinkets_path.read_text(encoding="utf-8"))
    fav_keys = set(trinkets.get("favorite_reactions", {}).keys()) - {"default"}
    unknown_favs = sorted(fav_keys - npc_ids)
    if unknown_favs:
        errors.append(f"npc_trinkets.json:favorite_reactions references unknown npc_id(s): {unknown_favs}")

    # Zero bond-number leaks in NPC story tables (data/copy/**/*.json is checked in step 2)
    rel_stories = stories_path.relative_to(root).as_posix()
    for key_path, text in _iter_strings(stories):
        if BOND_LEAK_RE.search(text):
            errors.append(f"{rel_stories}:{key_path} exposes raw bond value/delta: {text!r}")

    # 2. Validate markup tokens, duplicate keys, legacy Lv.N, bond privacy, and brace balance across ALL data/copy/**/*.json
    copy_files = sorted((data / "copy").rglob("*.json"))
    copy_string_count = 0
    for cf in copy_files:
        rel = cf.relative_to(root).as_posix()
        try:
            payload = _load_json_strict(cf)
        except ValueError as exc:
            errors.append(f"{rel}: {exc}")
            continue
        for key_path, text in _iter_strings(payload):
            copy_string_count += 1
            for terr in check_markup_tokens(text):
                errors.append(f"{rel}:{key_path}: {terr}")
            for berr in _check_brace_placeholders(text):
                errors.append(f"{rel}:{key_path}: {berr}")
            if LEGACY_LEVEL_COPY_RE.search(text):
                errors.append(f"{rel}:{key_path}: legacy dot-level notation 'Lv.N' forbidden (use [[level:N]] or Lv N)")
            if BOND_LEAK_RE.search(text):
                errors.append(f"{rel}:{key_path} exposes raw bond value/delta: {text!r}")

    # 3. Validate expedition stages cross-references against layouts.json & waves.json
    layouts = json.loads((data / "expedition" / "layouts.json").read_text(encoding="utf-8"))
    board_ids = set(layouts.get("maps", {}).keys())
    waves_lib = json.loads((data / "expedition" / "waves.json").read_text(encoding="utf-8"))
    wave_ids = set(waves_lib.keys())
    stage_files = sorted((data / "expedition" / "stages").glob("stage_*.json"))
    seen_stage_ids: set[str] = set()
    for sf in stage_files:
        rel = sf.relative_to(root).as_posix()
        st = json.loads(sf.read_text(encoding="utf-8"))
        sid = str(st.get("id", ""))
        if not sid:
            errors.append(f"{rel}: missing stage id")
        elif sid in seen_stage_ids:
            errors.append(f"{rel}: duplicate stage id '{sid}'")
        seen_stage_ids.add(sid)
        board = st.get("board")
        if isinstance(board, str) and board not in board_ids:
            errors.append(f"{rel}: unknown board '{board}' (not in data/expedition/layouts.json)")
        waves = st.get("waves")
        if isinstance(waves, str) and waves not in wave_ids:
            errors.append(f"{rel}: unknown waves '{waves}' (not in data/expedition/waves.json)")

    # 4. Validate data/camp_forage.json (daily limits, wood_finds, fish_pool)
    forage_path = data / "camp_forage.json"
    forage_count = 0
    if forage_path.is_file():
        forage = json.loads(forage_path.read_text(encoding="utf-8"))
        valid_rarities = {"common", "uncommon", "rare", "epic", "legendary"}
        valid_trees = {"bamboo", "cherry", "ginkgo", "maple"}
        valid_weather = {"clear", "fog", "rain", "snow", "storm"}
        valid_times = {"dawn", "day", "dusk", "night"}
        for lim_k, lim_v in forage.get("daily_limits", {}).items():
            if not isinstance(lim_v, (int, float)) or lim_v <= 0:
                errors.append(f"camp_forage.json:daily_limits.{lim_k} must be > 0 (got {lim_v!r})")
        seen_forage_ids: set[str] = set()
        for idx, wf in enumerate(forage.get("wood_finds", [])):
            forage_count += 1
            wid = str(wf.get("id", ""))
            if not wid:
                errors.append(f"camp_forage.json:wood_finds[{idx}] missing id")
            elif wid in seen_forage_ids:
                errors.append(f"camp_forage.json:wood_finds[{idx}] duplicate id '{wid}'")
            seen_forage_ids.add(wid)
            if wf.get("rarity") not in valid_rarities:
                errors.append(f"camp_forage.json:wood_finds.{wid} invalid rarity {wf.get('rarity')!r}")
            bad_seasons = [s for s in wf.get("seasons", []) if s not in (0, 1, 2, 3)]
            if bad_seasons:
                errors.append(f"camp_forage.json:wood_finds.{wid} invalid seasons {bad_seasons}")
            trees = wf.get("trees", [])
            if not trees or any(t not in valid_trees for t in trees):
                errors.append(f"camp_forage.json:wood_finds.{wid} invalid trees {trees!r}")
        for idx, fish in enumerate(forage.get("fish_pool", [])):
            forage_count += 1
            fid = str(fish.get("id", ""))
            if not fid:
                errors.append(f"camp_forage.json:fish_pool[{idx}] missing id")
            elif fid in seen_forage_ids:
                errors.append(f"camp_forage.json:fish_pool[{idx}] duplicate id '{fid}'")
            seen_forage_ids.add(fid)
            if fish.get("rarity") not in valid_rarities:
                errors.append(f"camp_forage.json:fish_pool.{fid} invalid rarity {fish.get('rarity')!r}")
            if not isinstance(fish.get("weight"), (int, float)) or fish["weight"] <= 0:
                errors.append(f"camp_forage.json:fish_pool.{fid} weight must be > 0")
            if not isinstance(fish.get("gold_mult"), (int, float)) or fish["gold_mult"] <= 0:
                errors.append(f"camp_forage.json:fish_pool.{fid} gold_mult must be > 0")
            bad_seasons = [s for s in fish.get("seasons", []) if s not in (0, 1, 2, 3)]
            if bad_seasons:
                errors.append(f"camp_forage.json:fish_pool.{fid} invalid seasons {bad_seasons}")
            bad_weather = [w for w in fish.get("weather", []) if w not in valid_weather]
            if bad_weather:
                errors.append(f"camp_forage.json:fish_pool.{fid} invalid weather {bad_weather}")
            bad_times = [t for t in fish.get("time", []) if t not in valid_times]
            if bad_times:
                errors.append(f"camp_forage.json:fish_pool.{fid} invalid time {bad_times}")

    # 5. Validate data/expedition/drops.json against characters.json and bag_shop.json
    drops_path = data / "expedition" / "drops.json"
    drop_enemy_count = 0
    if drops_path.is_file():
        chars_raw = json.loads((data / "characters.json").read_text(encoding="utf-8"))
        char_ids = set(chars_raw.keys()) if isinstance(chars_raw, dict) else {
            row["id"] for row in chars_raw if isinstance(row, dict) and "id" in row
        }
        drops = json.loads(drops_path.read_text(encoding="utf-8"))

        def _check_drop_entry(entry: dict, ctx: str) -> None:
            if not isinstance(entry, dict):
                errors.append(f"drops.json:{ctx} must be an object")
                return
            iid = str(entry.get("item_id", ""))
            if not iid or iid not in item_ids:
                errors.append(f"drops.json:{ctx}.item_id '{iid}' not found in data/bag_shop.json")
            if "chance_bp" in entry:
                cbp = entry["chance_bp"]
                if not isinstance(cbp, int) or cbp < 0 or cbp > 10000:
                    errors.append(f"drops.json:{ctx}.chance_bp out of [0, 10000]: {cbp!r}")
            if "weight" in entry:
                w = entry["weight"]
                if not isinstance(w, (int, float)) or w <= 0:
                    errors.append(f"drops.json:{ctx}.weight must be > 0: {w!r}")
            qmin = entry.get("qty_min", 1)
            qmax = entry.get("qty_max", qmin)
            if not isinstance(qmin, int) or not isinstance(qmax, int) or qmin < 1 or qmax < qmin:
                errors.append(f"drops.json:{ctx} invalid qty range [{qmin!r}, {qmax!r}]")

        for bucket in ("normal_enemies", "bosses"):
            table = drops.get(bucket, {})
            if not isinstance(table, dict):
                errors.append(f"drops.json:{bucket} must be an object")
                continue
            for enemy_id, slots in table.items():
                drop_enemy_count += 1
                if enemy_id not in char_ids:
                    errors.append(f"drops.json:{bucket}.{enemy_id} not found in data/characters.json")
                if isinstance(slots, dict):
                    for slot_name, slot_entry in slots.items():
                        _check_drop_entry(slot_entry, f"{bucket}.{enemy_id}.{slot_name}")

        for pool_name in ("regional", "common", "boss_usables"):
            pool = drops.get(pool_name, {})
            if not isinstance(pool, dict):
                continue
            any_bp = pool.get("any_drop_chance_bp")
            if any_bp is not None and (not isinstance(any_bp, int) or any_bp < 0 or any_bp > 10000):
                errors.append(f"drops.json:{pool_name}.any_drop_chance_bp out of [0, 10000]: {any_bp!r}")
            if pool_name == "regional":
                seen_regions: set[int] = set()
                for ridx, reg in enumerate(pool.get("regions", [])):
                    rnum = reg.get("region")
                    if not isinstance(rnum, int) or rnum < 0:
                        errors.append(f"drops.json:regional.regions[{ridx}] invalid region {rnum!r}")
                    elif rnum in seen_regions:
                        errors.append(f"drops.json:regional duplicate region {rnum}")
                    else:
                        seen_regions.add(rnum)
                    for eidx, entry in enumerate(reg.get("entries", [])):
                        _check_drop_entry(entry, f"regional.region_{rnum}.entries[{eidx}]")
            else:
                for eidx, entry in enumerate(pool.get("entries", [])):
                    _check_drop_entry(entry, f"{pool_name}.entries[{eidx}]")

    # 6. Validate data/bag_shop.json items[].use_kind against data/item_effects.json
    item_effects_path = data / "item_effects.json"
    effects_count = 0
    if item_effects_path.is_file():
        item_effects = _load_json_strict(item_effects_path)
        if isinstance(item_effects, dict):
            effects_count = len(item_effects)
            for ek, espec in item_effects.items():
                if not isinstance(espec, dict) or not str(espec.get("handler", "")).strip():
                    errors.append(f"item_effects.json:{ek} missing non-empty 'handler'")
            items_iter = items_raw.values() if isinstance(items_raw, dict) else items_raw
            for row in items_iter:
                if not isinstance(row, dict):
                    continue
                uk = str(row.get("use_kind", "")).strip()
                if uk and uk not in item_effects:
                    errors.append(f"bag_shop.json:item '{row.get('id', '?')}' references unknown use_kind '{uk}' (not in item_effects.json)")

    # 7. Validate data/game_balance.json achievements[].kind against data/progress_metrics.json
    metrics_path = data / "progress_metrics.json"
    balance_path = data / "game_balance.json"
    achievements_count = 0
    if metrics_path.is_file() and balance_path.is_file():
        metrics = _load_json_strict(metrics_path)
        balance = _load_json_strict(balance_path)
        if isinstance(metrics, dict) and isinstance(balance, dict):
            metric_ids = set(metrics.keys())
            seen_ach_ids: set[str] = set()
            for idx, ach in enumerate(balance.get("achievements", [])):
                if not isinstance(ach, dict):
                    continue
                achievements_count += 1
                aid = str(ach.get("id", "")).strip()
                if not aid:
                    errors.append(f"game_balance.json:achievements[{idx}] missing id")
                elif aid in seen_ach_ids:
                    errors.append(f"game_balance.json:achievements duplicate id '{aid}'")
                seen_ach_ids.add(aid)
                kind = str(ach.get("kind", "")).strip()
                test_flag = str(ach.get("test", "")).strip()
                if not kind and not test_flag:
                    errors.append(f"game_balance.json:achievements.{aid} must define either 'kind' or 'test'")
                elif kind and kind not in metric_ids:
                    errors.append(f"game_balance.json:achievements.{aid} unknown kind '{kind}' (not in progress_metrics.json)")
                goal = ach.get("goal")
                if not isinstance(goal, (int, float)) or goal <= 0:
                    errors.append(f"game_balance.json:achievements.{aid} goal must be > 0 (got {goal!r})")

    # 8. Validate data/expedition/campaign.json enemy/boss visuals against data/characters.json
    campaign_path = data / "expedition" / "campaign.json"
    chars_path = data / "characters.json"
    if campaign_path.is_file() and chars_path.is_file():
        chars_raw2 = _load_json_strict(chars_path)
        char_ids2 = set(chars_raw2.keys()) if isinstance(chars_raw2, dict) else {
            row["id"] for row in chars_raw2 if isinstance(row, dict) and "id" in row
        }
        campaign = _load_json_strict(campaign_path)
        if isinstance(campaign, dict):
            for role, cid in (campaign.get("enemy_visuals") or {}).items():
                if isinstance(cid, str) and cid not in char_ids2:
                    errors.append(f"campaign.json:enemy_visuals.{role} '{cid}' not found in data/characters.json")
            for bidx, cid in enumerate(campaign.get("boss_visuals") or []):
                if isinstance(cid, str) and cid not in char_ids2:
                    errors.append(f"campaign.json:boss_visuals[{bidx}] '{cid}' not found in data/characters.json")
            for ridx, rmap in enumerate(campaign.get("region_enemy_visuals") or []):
                if isinstance(rmap, dict):
                    for role, cid in rmap.items():
                        if isinstance(cid, str) and cid not in char_ids2:
                            errors.append(f"campaign.json:region_enemy_visuals[{ridx}].{role} '{cid}' not found in data/characters.json")

    stats = {
        "npcs": len(npc_ids),
        "occasions": len(occasion_ids),
        "copy_files": len(copy_files),
        "copy_strings": copy_string_count,
        "stages": len(stage_files),
        "forage_entries": forage_count,
        "drop_enemies": drop_enemy_count,
        "item_effects": effects_count,
        "achievements": achievements_count,
    }
    return errors, stats


def main() -> int:
    errors, stats = validate_repo(ROOT)
    if errors:
        print("CONTENT PIPELINE FAILED:", file=sys.stderr)
        for err in errors[:30]:
            print(f"  - {err}", file=sys.stderr)
        if len(errors) > 30:
            print(f"  ... and {len(errors) - 30} more errors", file=sys.stderr)
        return 1
    print(
        f"CONTENT PIPELINE OK: {stats['npcs']} NPCs, {stats['occasions']} occasions, "
        f"{stats['copy_files']} copy tables ({stats['copy_strings']} strings), "
        f"{stats['stages']} stages, {stats['forage_entries']} forage entries, "
        f"{stats['drop_enemies']} drop tables, {stats['item_effects']} item effects, "
        f"{stats['achievements']} achievements verified."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
