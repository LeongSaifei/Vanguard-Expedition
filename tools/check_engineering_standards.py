#!/usr/bin/env python3
"""Automated engineering standards gate for Vanguard-Expedition.

Enforces docs/development/engineering-standards.md:
  1. Hard red lines (zero tolerance; any violation fails with non-zero exit code).
  2. Ratchet baselines in tools/standards_ratchet.json (existing migration debt may
     only stay flat or shrink; regressions fail immediately).

Usage:
  python3 tools/check_engineering_standards.py
  python3 tools/check_engineering_standards.py --update-ratchet
"""
from __future__ import annotations

import argparse
import ast
from collections import defaultdict
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RATCHET_PATH = ROOT / "tools" / "standards_ratchet.json"
RAW_THREAD_WHITELIST = {"scripts/battle_core/point_circle/buffered_sim.gd"}
PRINT_WHITELIST = {
    "scripts/services/game_logger.gd",
    "scripts/main.gd",
    "scripts/sprites/sprite_animation_preview.gd",
    "scripts/backgrounds/animation_preview.gd",
}
LAYER_FORBIDDEN: dict[str, set[str]] = {
    "battle_core": {"models", "services", "views", "controllers"},
    "services": {"views", "controllers"},
    "models": {"views", "controllers"},
    "contracts": {"views", "controllers"},
    "views": {"models", "controllers"},
}
CONTRACTS_MODEL_FACADE_WHITELIST = {
    "scripts/contracts/game_catalog_view.gd",
    "scripts/contracts/camp_npc_catalog_view.gd",
    "scripts/contracts/codex_contract.gd",
    "scripts/contracts/page_contract.gd",
}
ICON_GENERATED_INDEX_WHITELIST = {
    "scripts/views/camp/almanac/almanac_stamp_textures.gd",
    "scripts/views/codex/achievement_badge.gd",
}
ICON_LOAD_RE = re.compile(r'(?:preload|load|ResourceLoader\.load)\(\s*["\'](res://assets/icons/[^"\']*)["\']')
NEW_VIEW_MAX_LINES = 1200
CODE_DIR_MAX_FILES_TARGET = 24
SCRIPTS_MAX_DEPTH = 4
FORBIDDEN_DIR_NAMES = {"utils", "helpers", "misc", "common"}
CJK_CHAR_RE = re.compile(r"[\u4e00-\u9fff]")
SNAKE_CASE_RE = re.compile(r"^[a-z][a-z0-9_]*$")
PASCAL_CASE_RE = re.compile(r"^[A-Z][A-Za-z0-9]*$")
GD_FUNC_NAME_RE = re.compile(r"^_?[a-z][a-z0-9_]*$")
GD_CLASS_DECL_RE = re.compile(r"^class_name\s+([A-Za-z0-9_]+)\b")
GD_FUNC_DECL_RE = re.compile(r"^(?:\t*)(?:static\s+)?func\s+([A-Za-z0-9_]+)\s*\(")
GD_SIGNAL_DECL_RE = re.compile(r"^(?:\t*)signal\s+([A-Za-z0-9_]+)\b")


def _split_top_level(text: str) -> list[str]:
    """Split comma-separated parameter text ignoring nested (), [], {}, and string literals."""
    parts: list[str] = []
    buf: list[str] = []
    depth = 0
    in_str: str | None = None
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            buf.append(ch)
            if ch == "\\" and i + 1 < n:
                buf.append(text[i + 1])
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch in ('"', "'"):
                in_str = ch
                buf.append(ch)
            elif ch in "([{":
                depth += 1
                buf.append(ch)
            elif ch in ")]}":
                depth = max(0, depth - 1)
                buf.append(ch)
            elif ch == "," and depth == 0:
                parts.append("".join(buf).strip())
                buf = []
            else:
                buf.append(ch)
        i += 1
    if buf:
        parts.append("".join(buf).strip())
    return [p for p in parts if p]


def _extract_func_signature(line: str) -> tuple[str, str, bool] | None:
    """Return (func_name, params_str, has_return_type) for single-line GDScript func headers."""
    m = re.match(r"^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(", line)
    if not m:
        return None
    depth = 1
    in_str: str | None = None
    i = m.end()
    n = len(line)
    while i < n and depth > 0:
        ch = line[i]
        if in_str:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch in ('"', "'"):
                in_str = ch
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
        i += 1
    if depth != 0:
        return None
    params_str = line[m.end() : i - 1]
    tail = line[i:].split("#", 1)[0].strip()
    has_return = "->" in tail
    return m.group(1), params_str, has_return


def _count_untyped_in_lines(lines: list[str]) -> tuple[int, int]:
    """Return (untyped_params, untyped_returns) for a GDScript file's lines."""
    untyped_params = 0
    untyped_returns = 0
    for line in lines:
        sig = _extract_func_signature(line)
        if not sig:
            continue
        _, params_str, has_return = sig
        if not has_return:
            untyped_returns += 1
        for param in _split_top_level(params_str):
            head = param.split("=", 1)[0]
            if ":" not in head:
                untyped_params += 1
    return untyped_params, untyped_returns


def _extract_gd_string_literals(line: str) -> list[str]:
    """Extract string literal contents from a GDScript line, ignoring comments."""
    out: list[str] = []
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if ch == "#":
            break
        if ch in ('"', "'"):
            quote = ch
            i += 1
            buf: list[str] = []
            while i < n:
                c = line[i]
                if c == "\\" and i + 1 < n:
                    buf.append(line[i + 1])
                    i += 2
                    continue
                if c == quote:
                    i += 1
                    break
                buf.append(c)
                i += 1
            out.append("".join(buf))
            continue
        i += 1
    return out


def _strip_gd_strings_and_comments(line: str) -> str:
    """Return code outside string literals and comments for reliable token matching."""
    out: list[str] = []
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if ch == "#":
            break
        if ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if line[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if line[i] == quote:
                    i += 1
                    break
                i += 1
            out.append('""')
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def _iter_gd_files(subdir: str = "scripts") -> list[Path]:
    base = ROOT / subdir
    if not base.exists():
        return []
    return sorted(base.rglob("*.gd"))


def check_hard_red_lines() -> list[str]:
    errors: list[str] = []

    # 1. Zero Autoloads + required audio bus layout in project.godot
    proj_path = ROOT / "project.godot"
    if not proj_path.exists():
        errors.append("Missing project.godot")
    else:
        proj = proj_path.read_text(encoding="utf-8")
        autoload_match = re.search(r"(?ms)^\[autoload\]\s*(.*?)(?=^\[|\Z)", proj)
        if autoload_match:
            entries = [
                line.strip()
                for line in autoload_match.group(1).splitlines()
                if line.strip() and not line.strip().startswith(";")
            ]
            if entries:
                errors.append(f"project.godot defines forbidden Autoload(s): {entries}")
        if 'default_bus_layout="res://assets/audio/default_bus_layout.tres"' not in proj:
            errors.append(
                'project.godot must configure buses/default_bus_layout="res://assets/audio/default_bus_layout.tres"'
            )
        if not (ROOT / "assets/audio/default_bus_layout.tres").exists():
            errors.append("Missing assets/audio/default_bus_layout.tres")

    # 2. .gdignore protection on non-runtime directories (prevents Godot UID duplicates)
    for folder in ("archive", "docs", "outputs", "artifacts"):
        d = ROOT / folder
        if d.exists() and not (d / ".gdignore").exists():
            errors.append(f"Non-runtime directory '{folder}/' is missing .gdignore")

    # 3. No scripts/legacy/ directory revival
    legacy_dir = ROOT / "scripts" / "legacy"
    if legacy_dir.exists() and any(legacy_dir.rglob("*.gd")):
        errors.append("scripts/legacy/ contains .gd files (archive dead scripts under archive/ instead)")

    # 4. Typography SSOT: one font, copy, measurement and drawing entry point.
    font_re = re.compile(r'(?:preload|load)\(\s*["\']res://assets/fonts/')
    raw_draw_re = re.compile(r"\b(?:draw_string|get_string_size)\s*\(")
    raw_copy_re = re.compile(r"\b(\w+)\.text\s*=(?!=)")
    editable_inputs = {
        "scripts/views/settings/settings_page.gd": {"date_input"},
        "scripts/views/shared/shell/game_view.gd": {"search"},
        "scripts/views/residence/residence_page.gd": {"search"},
        "scripts/views/codex/enemy_gallery.gd": {"search"},
    }
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        if rel == "scripts/views/shared/widgets/typography.gd":
            continue
        text = gd.read_text(encoding="utf-8")
        for idx, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if font_re.search(line):
                errors.append(f"{rel}:{idx}: direct font load forbidden (use Typography.*): {line.strip()}")
            icon_err = check_icon_load_line(rel, idx, line)
            if icon_err:
                errors.append(icon_err)
            if rel.startswith("scripts/views/") and raw_draw_re.search(line):
                errors.append(f"{rel}:{idx}: measure and draw player text with Typography.*")
            if rel.startswith("scripts/views/") and rel != "scripts/views/shared/widgets/level_copy.gd":
                for assignment in raw_copy_re.finditer(line):
                    if assignment.group(1) not in editable_inputs.get(rel, set()):
                        errors.append(f"{rel}:{idx}: set visible text with UI.set_copy()")

    # 5. Audio bus SSOT: no hardcoded Master bus assignment on AudioStreamPlayer
    master_bus_re = re.compile(r'\.bus\s*=\s*&?["\']Master["\']')
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        text = gd.read_text(encoding="utf-8")
        for idx, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if master_bus_re.search(line):
                errors.append(f"{rel}:{idx}: hardcoded Master bus forbidden (use AudioService.BUS_*): {line.strip()}")

    # 6. Action dispatch architecture: game_model.gd must not regrow giant `match action:`
    gm_path = ROOT / "scripts/models/game_model.gd"
    if gm_path.exists():
        gm_text = gm_path.read_text(encoding="utf-8")
        if re.search(r"^\s*match\s+action\s*:", gm_text, re.M):
            errors.append("scripts/models/game_model.gd must dispatch via ActionRegistry, not `match action:`")

    # 7. Canonical Escape routing: game_view.gd must not regress to raw KEY_ESCAPE checks
    gv_path = ROOT / "scripts/views/shared/shell/game_view.gd"
    if gv_path.exists():
        gv_text = gv_path.read_text(encoding="utf-8")
        for idx, line in enumerate(gv_text.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if "KEY_ESCAPE" in line:
                errors.append(f"scripts/views/shared/shell/game_view.gd:{idx}: raw KEY_ESCAPE forbidden (use InputActions/InputRouter)")

    # 8. Snapshot read-only purity guard
    purity_checks = [
        ("scripts/models/neighbors/camp_npcs.gd", "static func snapshot(", "ensure_state(state)"),
        ("scripts/models/camp/camp_hub.gd", "static func snapshot(", "ensure_state(state)"),
        ("scripts/models/workshop/forge_workshop.gd", "static func snapshot(", "ensure_state(state)"),
        ("scripts/models/workshop/bag_shop.gd", "static func snapshot_bag(", "ensure_inventory(st)"),
        ("scripts/models/workshop/bag_shop.gd", "static func snapshot_shop(", "ensure_shop(st)"),
        ("scripts/models/workshop/bag_shop.gd", "static func snapshot_shop(", "ensure_daily_offers(st"),
    ]
    for rel, fn_sig, forbidden in purity_checks:
        p = ROOT / rel
        if not p.exists():
            continue
        lines = p.read_text(encoding="utf-8").splitlines()
        in_fn = False
        for idx, line in enumerate(lines, 1):
            if line.startswith(fn_sig):
                in_fn = True
                continue
            if in_fn and (line.startswith("func ") or line.startswith("static func ")):
                break
            if in_fn and not line.lstrip().startswith("#") and forbidden in line:
                errors.append(f"{rel}:{idx}: read-only snapshot() must not mutate live state via '{forbidden}'")

    # 9. Every scripts/**/*.gd must have a sibling .gd.uid (prevents broken scene/UID refs on merge)
    for gd in _iter_gd_files("scripts"):
        if not Path(f"{gd}.uid").exists():
            rel = gd.relative_to(ROOT).as_posix()
            errors.append(f"{rel}: missing sibling .gd.uid (run Godot --headless --path . --import)")

    # 10. Raw Thread.new() forbidden outside dedicated Semaphore worker whitelist (use WorkerService)
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        if rel in RAW_THREAD_WHITELIST:
            continue
        for idx, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
            if not line.lstrip().startswith("#") and "Thread.new(" in line:
                errors.append(f"{rel}:{idx}: raw Thread.new() forbidden (use WorkerService / WorkerThreadPool)")

    # 11. View scripts defining static clear_cache* must register with CacheRegistry
    clear_cache_re = re.compile(r"^\s*static\s+func\s+clear_caches?\s*\(", re.M)
    for gd in _iter_gd_files("scripts/views"):
        rel = gd.relative_to(ROOT).as_posix()
        if rel == "scripts/views/shared/rendering/presentation_caches.gd":
            continue
        text = gd.read_text(encoding="utf-8")
        if clear_cache_re.search(text) and "CacheRegistry" not in text and "cache_registry.gd" not in text:
            errors.append(f"{rel}: defines static clear_cache() without CacheRegistry.register() (risk of exit RID leak)")

    # 13. Resource integrity: static res:// existence, .gdshader.uid pairing, zero duplicate class_name
    gd_res_re = re.compile(r'(?:preload|load|ResourceLoader\.load)\(\s*["\'](res://[^"\']+)["\']')
    ext_res_re = re.compile(r'path="(res://[^"]+)"')
    class_name_re = re.compile(r"^\s*class_name\s+([A-Za-z_][A-Za-z0-9_]*)", re.M)
    seen_class_names: dict[str, str] = {}
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        text = gd.read_text(encoding="utf-8")
        cn_match = class_name_re.search(text)
        if cn_match:
            cname = cn_match.group(1)
            if cname in seen_class_names:
                errors.append(f"{rel}: duplicate class_name '{cname}' (already declared in {seen_class_names[cname]})")
            else:
                seen_class_names[cname] = rel
        for idx, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            for m in gd_res_re.finditer(line):
                raw = m.group(1)
                if "%" in raw or raw.endswith("/"):
                    continue
                target = raw[len("res://"):]
                if not (ROOT / target).exists():
                    errors.append(f"{rel}:{idx}: missing static resource '{raw}'")
    for folder, glob_pat in (("scenes", "*.tscn"), ("assets", "*.tres")):
        base_dir = ROOT / folder
        if not base_dir.exists():
            continue
        for res_file in sorted(base_dir.rglob(glob_pat)):
            rel = res_file.relative_to(ROOT).as_posix()
            for idx, line in enumerate(res_file.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
                for m in ext_res_re.finditer(line):
                    raw = m.group(1)
                    target = raw[len("res://"):]
                    if not (ROOT / target).exists():
                        errors.append(f"{rel}:{idx}: missing ext_resource '{raw}'")
    assets_dir = ROOT / "assets"
    if assets_dir.exists():
        for shader in sorted(assets_dir.rglob("*.gdshader")):
            if not Path(f"{shader}.uid").exists():
                rel = shader.relative_to(ROOT).as_posix()
                errors.append(f"{rel}: missing sibling .gdshader.uid (run Godot --headless --path . --import)")

    # 14. Structured logging discipline: ban raw print() in scripts/ outside explicit whitelist
    raw_print_re = re.compile(r"\bprint\s*\(")
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        if rel in PRINT_WHITELIST:
            continue
        for idx, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            code = _strip_gd_strings_and_comments(line)
            if raw_print_re.search(code):
                errors.append(f"{rel}:{idx}: raw print() forbidden in runtime scripts (use AppServices.of(self).logger)")

    # 15. Full 6-layer DAG dependency boundary enforcement
    layer_preload_re = re.compile(r'(?:preload|load)\(\s*["\']res://scripts/([^"\']+)["\']')
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        parts = rel.split("/")
        src_layer = parts[1] if len(parts) > 2 else "root"
        forbidden_targets = LAYER_FORBIDDEN.get(src_layer, set())
        for idx, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            for m in layer_preload_re.finditer(line):
                target = m.group(1)
                dst_layer = target.split("/")[0] if "/" in target else "root"
                if dst_layer in forbidden_targets:
                    errors.append(
                        f"{rel}:{idx}: forbidden layer dependency {src_layer} -> {dst_layer} (scripts/{target})"
                    )
                elif src_layer == "contracts" and dst_layer == "models" and rel not in CONTRACTS_MODEL_FACADE_WHITELIST:
                    errors.append(
                        f"{rel}:{idx}: contracts -> models only allowed for read-only catalog facades (scripts/{target})"
                    )

    # 16. Full-repo UID hygiene (paired .gd.uid across tests/addons/tools, zero orphans/duplicates),
    #     .tscn [connection] method verification, Python tool syntax check, and SaveStore fixture parity.
    for folder in ("tests", "addons", "tools"):
        for gd in _iter_gd_files(folder):
            if not Path(f"{gd}.uid").exists():
                rel = gd.relative_to(ROOT).as_posix()
                errors.append(f"{rel}: missing sibling .gd.uid (run Godot --headless --path . --import)")
    uid_owners: dict[str, list[str]] = defaultdict(list)
    for uid_file in sorted(ROOT.rglob("*.uid")):
        rel = uid_file.relative_to(ROOT).as_posix()
        if rel.startswith((".godot/", "archive/", ".local/", ".tools/", "outputs/", "artifacts/")):
            continue
        target = Path(str(uid_file)[:-4])
        if not target.exists():
            errors.append(f"{rel}: orphan .uid file (target '{target.relative_to(ROOT).as_posix()}' missing)")
        uid_val = uid_file.read_text(encoding="utf-8", errors="ignore").strip()
        if uid_val:
            uid_owners[uid_val].append(rel)
    for uid_val, owners in sorted(uid_owners.items()):
        if len(owners) > 1:
            errors.append(f"Duplicate UID {uid_val} shared by: {', '.join(owners)}")

    conn_re = re.compile(r'\[connection\s+signal="[^"]+"\s+from="[^"]+"\s+to="([^"]+)"\s+method="([^"]+)"')
    ext_id_re = re.compile(r'\[ext_resource\s+[^\]]*path="(res://[^"]+\.gd)"[^\]]*id="([^"]+)"')
    script_attach_re = re.compile(r'script\s*=\s*ExtResource\(\s*"([^"]+)"\s*\)')
    scenes_dir = ROOT / "scenes"
    if scenes_dir.exists():
        for tscn in sorted(scenes_dir.rglob("*.tscn")):
            rel = tscn.relative_to(ROOT).as_posix()
            txt = tscn.read_text(encoding="utf-8", errors="ignore")
            ext_scripts = {m.group(2): m.group(1) for m in ext_id_re.finditer(txt)}
            root_script_path: str | None = None
            first_node = re.search(r'(?ms)^\[node\b[^\n]*\n(.*?)(?=^\[|\Z)', txt)
            if first_node:
                sm = script_attach_re.search(first_node.group(1))
                if sm and sm.group(1) in ext_scripts:
                    root_script_path = ext_scripts[sm.group(1)]
            for cm in conn_re.finditer(txt):
                to_node, method_name = cm.group(1), cm.group(2)
                if to_node == "." and root_script_path:
                    sp = ROOT / root_script_path[len("res://"):]
                    if sp.is_file():
                        stxt = sp.read_text(encoding="utf-8", errors="ignore")
                        if not re.search(rf"^\s*(?:static\s+)?func\s+{re.escape(method_name)}\s*\(", stxt, re.M):
                            errors.append(f"{rel}: [connection] target method '{method_name}' not found in {root_script_path}")

    for py_dir in (ROOT / "tools", ROOT / "tools" / "content_editor"):
        if not py_dir.is_dir():
            continue
        for py_file in sorted(py_dir.glob("*.py")):
            try:
                ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
            except SyntaxError as exc:
                errors.append(f"{py_file.relative_to(ROOT).as_posix()}:{exc.lineno}: Python syntax error: {exc.msg}")

    save_store = ROOT / "scripts/services/save_store.gd"
    if save_store.is_file():
        m_ver = re.search(r"const\s+CURRENT_VERSION\s*:?=\s*(\d+)", save_store.read_text(encoding="utf-8"))
        if m_ver:
            cur_ver = int(m_ver.group(1))
            fixture = ROOT / "tests/fixtures/saves" / f"v{cur_ver}.json"
            if not fixture.is_file():
                errors.append(
                    f"scripts/services/save_store.gd defines CURRENT_VERSION={cur_ver} without fixture {fixture.relative_to(ROOT).as_posix()}"
                )

    # 18. Directory organization standard: scripts/ depth <= 4 and no trash-can directories
    scripts_root = ROOT / "scripts"
    if scripts_root.is_dir():
        for d in sorted(scripts_root.rglob("*")):
            if not d.is_dir():
                continue
            rel_parts = d.relative_to(scripts_root).parts
            if len(rel_parts) > SCRIPTS_MAX_DEPTH:
                errors.append(
                    f"scripts/{'/'.join(rel_parts)}: exceeds max directory depth {SCRIPTS_MAX_DEPTH}"
                )
            if d.name in FORBIDDEN_DIR_NAMES:
                errors.append(
                    f"scripts/{'/'.join(rel_parts)}: forbidden generic directory name '{d.name}' (group by feature/domain instead)"
                )

    # Red line 19: coding style naming hygiene (snake_case files/funcs/signals, PascalCase class_name)
    errors.extend(check_coding_style_hygiene())

    return errors


def check_icon_load_line(rel: str, idx: int, line: str) -> str | None:
    """Forbid direct res://assets/icons/ loads outside the shared icon subsystem (Red line 4)."""
    if rel.startswith("scripts/views/shared/icons/"):
        return None
    m = ICON_LOAD_RE.search(line)
    if not m:
        return None
    target = m.group(1)
    if target.startswith("res://assets/icons/_generated/") and rel in ICON_GENERATED_INDEX_WHITELIST:
        return None
    return f"{rel}:{idx}: direct icon load forbidden (use UIIcons / UI.icon / ItemIcons): {line.strip()}"


def check_coding_style_text(rel: str, text: str) -> list[str]:
    """Validate GDScript naming conventions for a single file (Red line 19)."""
    errors: list[str] = []
    stem = Path(rel).stem
    if not SNAKE_CASE_RE.match(stem):
        errors.append(f"{rel}: filename stem '{stem}' must be snake_case (see docs/development/engineering-standards.md)")
    for idx, line in enumerate(text.splitlines(), 1):
        mc = GD_CLASS_DECL_RE.match(line)
        if mc and not PASCAL_CASE_RE.match(mc.group(1)):
            errors.append(f"{rel}:{idx}: class_name '{mc.group(1)}' must be PascalCase")
        mf = GD_FUNC_DECL_RE.match(line)
        if mf and not GD_FUNC_NAME_RE.match(mf.group(1)):
            errors.append(f"{rel}:{idx}: func '{mf.group(1)}' must be snake_case (optional leading '_')")
        ms = GD_SIGNAL_DECL_RE.match(line)
        if ms and not SNAKE_CASE_RE.match(ms.group(1)):
            errors.append(f"{rel}:{idx}: signal '{ms.group(1)}' must be snake_case")
    return errors


def check_coding_style_hygiene() -> list[str]:
    """Red line 19: zero-false-positive naming conventions across scripts/ and tools/."""
    errors: list[str] = []
    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        errors.extend(check_coding_style_text(rel, gd.read_text(encoding="utf-8")))
    tools_root = ROOT / "tools"
    if tools_root.is_dir():
        for py in sorted(tools_root.rglob("*.py")):
            if "__pycache__" in py.parts:
                continue
            stem = py.stem
            if stem != "__init__" and not SNAKE_CASE_RE.match(stem):
                rel = py.relative_to(ROOT).as_posix()
                errors.append(f"{rel}: Python module stem '{stem}' must be snake_case (see docs/development/engineering-standards.md)")
    return errors


def check_new_view_files(base_ref: str | None = None, staged: bool = False) -> list[str]:
    """Red line 12: brand-new scripts/views/**/*.gd files must introduce zero legacy debt."""
    if not base_ref and not staged:
        return []
    cmd = ["git", "diff", "--name-only", "--diff-filter=A"]
    if staged:
        cmd.append("--cached")
    elif base_ref:
        cmd.append(f"{base_ref}...HEAD")
    proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if proc.returncode != 0:
        return []

    errors: list[str] = []
    model_preload_re = re.compile(r'preload\(\s*["\']res://scripts/models/')
    deep_path_re = re.compile(r'\$[A-Za-z0-9_]+(?:/[A-Za-z0-9_]+){3,}')
    for rel in [line.strip() for line in proc.stdout.splitlines() if line.strip()]:
        if not (rel.startswith("scripts/views/") and rel.endswith(".gd")):
            continue
        p = ROOT / rel
        if not p.is_file():
            continue
        lines = p.read_text(encoding="utf-8").splitlines()
        if len(lines) > NEW_VIEW_MAX_LINES:
            errors.append(f"{rel}: new view script exceeds {NEW_VIEW_MAX_LINES} lines ({len(lines)}L); split by responsibility")
        for idx, line in enumerate(lines, 1):
            if line.lstrip().startswith("#"):
                continue
            if model_preload_re.search(line):
                errors.append(f"{rel}:{idx}: new view script must not preload scripts/models/ directly (use GameCatalogView / contracts)")
            if deep_path_re.search(line):
                errors.append(f"{rel}:{idx}: new view script must not use deep $A/B/C/D+ paths (use %UniqueName or parent-relative refs)")
            if "StyleBoxFlat.new()" in line:
                errors.append(f"{rel}:{idx}: new view script must use UI.make_box() / UI.flat_box() instead of StyleBoxFlat.new()")
            if "create_tween()" in line:
                errors.append(f"{rel}:{idx}: new view script must use TweenSlots.restart_tween() instead of bare create_tween()")
            for literal in _extract_gd_string_literals(line):
                if CJK_CHAR_RE.search(literal):
                    errors.append(
                        f"{rel}:{idx}: new view script must not hardcode CJK copy {literal!r} (move to data/copy/ and use GameText)"
                    )
    return errors


def measure_ratchet_metrics() -> dict:
    large_scripts: dict[str, int] = {}
    large_scripts_1500: dict[str, int] = {}
    stylebox_flat_count = 0
    bare_tween_count = 0
    view_model_preload_count = 0
    view_deep_node_path_count = 0
    view_theme_override_count = 0
    view_hardcoded_cjk_count = 0
    untyped_params_count = 0
    untyped_return_count = 0
    model_preload_re = re.compile(r'preload\(\s*["\']res://scripts/models/')
    deep_path_re = re.compile(r'\$[A-Za-z0-9_]+(?:/[A-Za-z0-9_]+){3,}')
    theme_override_re = re.compile(r'add_theme_[a-z_]+_override\(')

    for gd in _iter_gd_files("scripts"):
        rel = gd.relative_to(ROOT).as_posix()
        text = gd.read_text(encoding="utf-8")
        lines = text.splitlines()
        up, ur = _count_untyped_in_lines(lines)
        untyped_params_count += up
        untyped_return_count += ur
        if len(lines) > 2000:
            large_scripts[rel] = len(lines)
        if len(lines) > 1500:
            large_scripts_1500[rel] = len(lines)
        if rel.startswith("scripts/views/"):
            for line in lines:
                stripped = line.lstrip()
                if stripped.startswith("#"):
                    continue
                if "StyleBoxFlat.new()" in line and rel != "scripts/views/shared/widgets/ui_theme.gd":
                    stylebox_flat_count += 1
                if "create_tween()" in line and rel not in (
                    "scripts/views/shared/rendering/ui_motion.gd",
                    "scripts/views/shared/rendering/tween_slots.gd",
                ):
                    bare_tween_count += 1
                if model_preload_re.search(line):
                    view_model_preload_count += 1
                view_deep_node_path_count += len(deep_path_re.findall(line))
                view_theme_override_count += len(theme_override_re.findall(line))
                for literal in _extract_gd_string_literals(line):
                    if CJK_CHAR_RE.search(literal):
                        view_hardcoded_cjk_count += 1

    # Also track the 7 core refactored hubs explicitly even after they drop below 2,000 lines
    tracked_hubs = {}
    for rel in (
        "scripts/models/game_model.gd",
        "scripts/models/camp/camp_calendar_model.gd",
        "scripts/views/shared/shell/game_view.gd",
        "scripts/views/camp/courtyard/camp_villagers.gd",
        "scripts/views/camp/camp_management.gd",
        "scripts/views/camp/dock/camp_dock.gd",
        "scripts/views/shop_bag/bag_page.gd",
    ):
        p = ROOT / rel
        if p.exists():
            tracked_hubs[rel] = len(p.read_text(encoding="utf-8").splitlines())

    # Track overcrowded code directories under scripts/ (> CODE_DIR_MAX_FILES_TARGET logical .gd files)
    dir_counts: dict[str, int] = defaultdict(int)
    for gd in _iter_gd_files("scripts"):
        dir_counts[gd.parent.relative_to(ROOT).as_posix()] += 1
    overcrowded_dirs = {
        d: n for d, n in sorted(dir_counts.items()) if n > CODE_DIR_MAX_FILES_TARGET
    }

    return {
        "max_large_script_count": len(large_scripts),
        "large_scripts_max_lines": dict(sorted(large_scripts.items())),
        "large_scripts_1500_max_lines": dict(sorted(large_scripts_1500.items())),
        "core_hubs_max_lines": tracked_hubs,
        "code_dir_max_files": overcrowded_dirs,
        "views_stylebox_flat_new_max": stylebox_flat_count,
        "views_bare_create_tween_max": bare_tween_count,
        "views_model_preload_max": view_model_preload_count,
        "views_deep_node_path_max": view_deep_node_path_count,
        "views_theme_override_max": view_theme_override_count,
        "views_hardcoded_cjk_max": view_hardcoded_cjk_count,
        "scripts_untyped_params_max": untyped_params_count,
        "scripts_untyped_return_max": untyped_return_count,
    }


def check_ratchet(current: dict, baseline: dict) -> list[str]:
    errors: list[str] = []

    if current["max_large_script_count"] > baseline["max_large_script_count"]:
        errors.append(
            f"Scripts >2000 lines grew: {current['max_large_script_count']} > baseline {baseline['max_large_script_count']}"
        )

    base_large: dict[str, int] = baseline.get("large_scripts_max_lines", {})
    for rel, count in current["large_scripts_max_lines"].items():
        if rel not in base_large:
            errors.append(f"New oversized script (>2000L) introduced: {rel} ({count}L)")
        elif count > base_large[rel]:
            errors.append(f"Oversized script grew: {rel} ({count}L > baseline {base_large[rel]}L)")

    base_hubs: dict[str, int] = baseline.get("core_hubs_max_lines", {})
    for rel, count in current["core_hubs_max_lines"].items():
        if rel in base_hubs and count > base_hubs[rel]:
            errors.append(f"Core hub grew past ratchet cap: {rel} ({count}L > baseline {base_hubs[rel]}L)")

    if current["views_stylebox_flat_new_max"] > baseline["views_stylebox_flat_new_max"]:
        errors.append(
            f"Raw StyleBoxFlat.new() in scripts/views/ grew: {current['views_stylebox_flat_new_max']} > "
            f"baseline {baseline['views_stylebox_flat_new_max']} (use UI.make_box)"
        )

    if current["views_bare_create_tween_max"] > baseline["views_bare_create_tween_max"]:
        errors.append(
            f"Bare create_tween() in scripts/views/ grew: {current['views_bare_create_tween_max']} > "
            f"baseline {baseline['views_bare_create_tween_max']} (use UIMotion.restart_tween)"
        )

    if "views_model_preload_max" in baseline and current["views_model_preload_max"] > baseline["views_model_preload_max"]:
        errors.append(
            f"Direct scripts/views -> scripts/models preload grew: {current['views_model_preload_max']} > "
            f"baseline {baseline['views_model_preload_max']} (route through scripts/contracts/)"
        )

    if "views_deep_node_path_max" in baseline and current["views_deep_node_path_max"] > baseline["views_deep_node_path_max"]:
        errors.append(
            f"Deep $A/B/C/D+ node paths in scripts/views/ grew: {current['views_deep_node_path_max']} > "
            f"baseline {baseline['views_deep_node_path_max']} (prefer %UniqueName or @export)"
        )

    if "views_theme_override_max" in baseline and current["views_theme_override_max"] > baseline["views_theme_override_max"]:
        errors.append(
            f"Manual add_theme_*_override() in scripts/views/ grew: {current['views_theme_override_max']} > "
            f"baseline {baseline['views_theme_override_max']} (prefer game_theme.tres Type Variations)"
        )

    if "views_hardcoded_cjk_max" in baseline and current["views_hardcoded_cjk_max"] > baseline["views_hardcoded_cjk_max"]:
        errors.append(
            f"Hardcoded CJK string literals in scripts/views/ grew: {current['views_hardcoded_cjk_max']} > "
            f"baseline {baseline['views_hardcoded_cjk_max']} (move player copy to data/copy/ and use GameText)"
        )

    if "scripts_untyped_params_max" in baseline and current["scripts_untyped_params_max"] > baseline["scripts_untyped_params_max"]:
        errors.append(
            f"Untyped function parameters in scripts/ grew: {current['scripts_untyped_params_max']} > "
            f"baseline {baseline['scripts_untyped_params_max']} (add explicit parameter types)"
        )

    if "scripts_untyped_return_max" in baseline and current["scripts_untyped_return_max"] > baseline["scripts_untyped_return_max"]:
        errors.append(
            f"Untyped function returns in scripts/ grew: {current['scripts_untyped_return_max']} > "
            f"baseline {baseline['scripts_untyped_return_max']} (add explicit -> ReturnType)"
        )

    base_1500: dict[str, int] = baseline.get("large_scripts_1500_max_lines", {})
    if base_1500:
        for rel, count in current.get("large_scripts_1500_max_lines", {}).items():
            if rel not in base_1500:
                errors.append(f"New >1500L script introduced: {rel} ({count}L; split before crossing 1500L)")
            elif count > base_1500[rel]:
                errors.append(f">1500L script grew past cap: {rel} ({count}L > baseline {base_1500[rel]}L)")

    if "code_dir_max_files" in baseline:
        base_dirs: dict[str, int] = baseline.get("code_dir_max_files", {})
        for rel, count in current.get("code_dir_max_files", {}).items():
            if rel not in base_dirs:
                errors.append(
                    f"Code directory exceeds {CODE_DIR_MAX_FILES_TARGET} scripts: {rel}/ ({count} files; split by feature subpackage)"
                )
            elif count > base_dirs[rel]:
                errors.append(
                    f"Overcrowded directory grew: {rel}/ ({count} > baseline {base_dirs[rel]} files)"
                )

    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--update-ratchet",
        action="store_true",
        help="Tighten tools/standards_ratchet.json to current metrics (refuses increases unless --allow-increase).",
    )
    parser.add_argument(
        "--allow-increase",
        action="store_true",
        help="Explicit human override allowing --update-ratchet to raise a metric baseline.",
    )
    parser.add_argument(
        "--base",
        help="Git base ref for checking Red Line 12 (zero debt in newly added view scripts).",
    )
    parser.add_argument(
        "--staged",
        action="store_true",
        help="Check Red Line 12 on newly staged view scripts (used by pre-commit hook).",
    )
    args = parser.parse_args(argv)

    red_errors = check_hard_red_lines()
    red_errors.extend(check_new_view_files(base_ref=args.base, staged=args.staged))
    current = measure_ratchet_metrics()

    if args.update_ratchet:
        if RATCHET_PATH.exists() and not args.allow_increase:
            prev = json.loads(RATCHET_PATH.read_text(encoding="utf-8"))
            regressions = check_ratchet(current, prev)
            if regressions:
                print("REFUSING --update-ratchet: current metrics regressed above baseline (fix regressions instead of loosening ratchets):")
                for err in regressions:
                    print(f"  - {err}")
                return 1
        RATCHET_PATH.write_text(json.dumps(current, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Updated ratchet baseline -> {RATCHET_PATH.relative_to(ROOT).as_posix()}")

    ratchet_errors: list[str] = []
    if not RATCHET_PATH.exists():
        ratchet_errors.append(
            "Missing tools/standards_ratchet.json (run with --update-ratchet to initialize baseline)"
        )
    else:
        baseline = json.loads(RATCHET_PATH.read_text(encoding="utf-8"))
        ratchet_errors = check_ratchet(current, baseline)

    all_errors = red_errors + ratchet_errors
    if all_errors:
        print(f"ENGINEERING STANDARDS CHECK FAILED ({len(all_errors)} issue(s)):")
        for err in all_errors:
            print(f"  - {err}")
        return 1

    print(
        "ENGINEERING STANDARDS OK: 19 hard red lines passed; ratchet metrics "
        f"(>2000L={current['max_large_script_count']}, "
        f"StyleBoxFlat={current['views_stylebox_flat_new_max']}, "
        f"tween={current['views_bare_create_tween_max']}, "
        f"hardcoded_cjk={current['views_hardcoded_cjk_max']}, "
        f"untyped_params={current['scripts_untyped_params_max']}, "
        f"crowded_dirs={len(current['code_dir_max_files'])}) within baseline."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
