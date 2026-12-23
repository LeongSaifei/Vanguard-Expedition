#!/usr/bin/env python3
"""Run the same repository, Godot and desktop checks locally and in CI."""
from __future__ import annotations

import argparse
from contextlib import ExitStack
from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT_VERSION = "4.7.2"
PROFILE_RANK = {"static": 1, "changed": 2, "custom": 2, "default": 3, "full": 4, "native": 5}
ENGINE_ERROR = re.compile(
    r"^\s*(?:(?:USER |SCRIPT |SHADER )?ERROR:|FAIL:|UI_SMOKE_TIMEOUT:)"
    r"|UID duplicate|were leaked at exit|was leaked at exit|resources? still in use at exit"
    r"|RIDs? of type|RID allocations of type|Attempting to parent and popup a dialog that already has a parent",
    re.MULTILINE | re.IGNORECASE,
)
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
CHECKS = r"[1-9]\d* checks, 0 failures"
ARTIFACT_PATHS = (
    ".local", ".tools", ".godot", "build", "artifacts", "outputs",
    ".agents", ".claude", ".codex", ".cursor", "CLAUDE.md", "llms.txt", ".github/copilot-instructions.md",
    ".vs", ".idea/workspace.xml", ".idea/shelf", ".idea/httpRequests", ":(top,glob).vscode/*.local.json",
    ".history", ".venv", ".pytest_cache", ".mypy_cache", ".ruff_cache", ":(glob)**/.DS_Store",
    ".env", ".env.local", ":(top,glob).env.*.local",
    *(f":(icase,glob)**/ExpeditionGuild*.{suffix}" for suffix in ("exe", "msi", "zip", "dmg", "pck")),
)


@dataclass(frozen=True)
class Gate:
    name: str
    command: list[str]
    engine: bool = False
    completion: str | None = None
    timeout: int = 180


def _find_godot() -> str:
    candidate = os.environ.get("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not candidate and sys.platform == "darwin":
        candidate = "/Applications/Godot.app/Contents/MacOS/Godot"
    if not candidate or not Path(candidate).is_file():
        raise FileNotFoundError("Godot not found. Set GODOT_BIN to the Godot executable.")
    return str(Path(candidate).resolve())


def _user_data_home() -> Path:
    if sys.platform == "darwin":
        return Path.home() / "Library/Application Support"
    if os.name == "nt":
        return Path(os.environ["APPDATA"])
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")


def _isolated_project(stack: ExitStack, *, warm: bool = False) -> tuple[Path, Path]:
    """Copy inputs to a temporary project and give it a unique user://."""
    data_home = _user_data_home()
    data_home.mkdir(parents=True, exist_ok=True)
    user = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="duelist-qa-", dir=data_home)))
    project = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="duelist-project-")))
    for source in ROOT.iterdir():
        if source.name == "override.cfg" or (source.name.startswith(".") and not (warm and source.name == ".godot")):
            continue
        if source.is_dir():
            shutil.copytree(source, project / source.name, ignore=shutil.ignore_patterns("__pycache__", ".DS_Store"))
        else:
            shutil.copy2(source, project / source.name)
    settings = ('[application]\nconfig/use_custom_user_dir=true\n'
                f'config/custom_user_dir_name="{user.name}"\n')
    if os.name == "nt" and os.environ.get("DUELIST_QA_WINDOWS_ROOTS") == "1":
        # Only the disposable QA project uses this snapshot. Never suppress engine errors.
        import ssl
        roots = [ssl.DER_cert_to_PEM_cert(der)
                 for der, encoding, trust in ssl.enum_certificates("ROOT")
                 if encoding == "x509_asn" and (trust is True or ssl.Purpose.SERVER_AUTH.oid in trust)]
        if not roots:
            raise RuntimeError("Windows ROOT has no TLS server trust anchors")
        (user / "windows-roots.pem").write_text("".join(roots), encoding="ascii")
        settings += '\n[network]\ntls/certificate_bundle_override="user://windows-roots.pem"\n'
    (project / "override.cfg").write_text(settings, encoding="utf-8")
    return project, user


def _judge(gate: Gate, code: int, log: str) -> list[str]:
    plain = ANSI.sub("", log)
    errors = [f"exit status {code}"] if code else []
    if gate.engine:
        errors.extend(line.strip() for line in plain.splitlines() if ENGINE_ERROR.search(line))
    if gate.completion and not re.search(gate.completion, plain, re.MULTILINE):
        errors.append(f"missing successful completion matching {gate.completion}")
    return errors


def _run_gate(gate: Gate, cwd: Path, env: dict[str, str], output: Path) -> dict:
    started = time.monotonic()
    log_path = output / f"{gate.name}.log"
    with log_path.open("wb") as raw:
        try:
            proc = subprocess.run(gate.command, cwd=cwd, env=env, stdout=raw, stderr=subprocess.STDOUT,
                                  timeout=gate.timeout)
            code = proc.returncode
            problem = None
        except subprocess.TimeoutExpired:
            code, problem = None, f"timed out after {gate.timeout}s"
        except OSError as exc:
            code, problem = None, str(exc)
    log = log_path.read_text(encoding="utf-8", errors="replace")
    errors = [problem] if problem else _judge(gate, code, log)
    plain = ANSI.sub("", log)
    match = re.search(gate.completion, plain, re.MULTILINE) if gate.completion else None
    summary = match[0].strip() if match else next((line for line in reversed(plain.splitlines()) if line.strip()), "")
    return {"name": gate.name, "status": "fail" if errors else "pass",
            "seconds": round(time.monotonic() - started, 2), "exit_code": code,
            "errors": errors, "log": log_path.name, "summary": summary}


def _static_gates() -> list[Gate]:
    py = sys.executable
    return [
        Gate("qa_contract_tests", _unittest("tools", "test_run_qa.py")),
        Gate("release_manifest_tests", _unittest("tools", "test_build_release_manifest.py")),
        Gate("move_gdscript_tests", _unittest("tools", "test_move_gdscript.py")),
        Gate("asset_layout", [py, "tools/check_asset_layout.py"]),
        Gate("character_names", [py, "tools/check_characters.py"]),
        Gate("glossary", [py, "tools/check_glossary.py", "--docs"]),
        Gate("docs_health", [py, "tools/check_docs_health.py", "--check-generated"]),
        Gate("docs_health_tests", _unittest("tools", "test_docs_health.py")),
        Gate("engineering_standards", [py, "tools/check_engineering_standards.py"]),
        Gate("ratchet_monotonic", [py, "tools/check_ratchet_monotonic.py"]),
        Gate("data_json_format", [py, "tools/format_data_json.py", "--check"]),
        Gate("test_wiring", [py, "tools/check_test_wiring.py"]),
        Gate("export_budget", [py, "tools/check_export_budget.py"]),
        Gate("content_pipeline", [py, "tools/check_content_pipeline.py"]),
        Gate("p2_gate_tests", _unittest("tools", "test_p2_gates.py")),
        Gate("content_editor_tests", _unittest("tools/content_editor")),
        Gate("tooltip_policy", [py, "tools/check_tooltip_policy.py"]),
        Gate("icon_registration_tests", _unittest("tools", "test_asset_layout.py")),
        Gate("glossary_tests", _unittest("tools", "test_glossary_markdown.py")),
        Gate("sprite_cleanup_tests", _unittest("tools/sprite_cleanup/tests", "test_*.py")),
        Gate("sprite_forge_tests", _unittest("tools/sprite_cleanup/forge/scripts", "test_*.py")),
        Gate("sprite_archive", [py, "tools/sprite_cleanup/verify_current.py", "--archive"]),
    ]


def _unittest(folder: str, pattern: str = "test_*.py") -> list[str]:
    return [sys.executable, "-m", "unittest", "discover", "-s", folder, "-p", pattern]


def _runtime_gates(base: list[str], engine: str, full: bool, output: Path) -> list[Gate]:
    suites = (
        ("test_compile_all", "architecture/test_compile_all", r"COMPILE_ALL_COMPLETE checks=[1-9]\d* failures=0 .+$"),
        ("mixed_copy_layout", "ui/shared/test_mixed_copy_layout", f"MIXED_COPY_LAYOUT: {CHECKS}$"),
        ("test_font_coverage", "ui/shared/test_font_coverage", rf"FONT_COVERAGE: {CHECKS} \(.+\)$"),
        ("test_core_services", "architecture/test_core_services", r"CORE_SERVICES_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_update_checker", "architecture/test_update_checker", r"UPDATE_CHECKER_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_account_switch", "architecture/test_account_switch", r"ACCOUNT_SWITCH_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_beginner_guide", "architecture/test_beginner_guide", r"BEGINNER_GUIDE_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_perf_budget", "architecture/test_perf_budget", r"PERF_BUDGET_COMPLETE checks=[1-9]\d* failures=0$"),
        ("wave_report", "battle_art/test_wave_report", r"WAVE_REPORT_COMPLETE$"),
        ("test_squad_study", "gameplay/test_squad_study", r"SQUAD_STUDY_COMPLETE$"),
        ("team_gear", "test_team_gear", r"TEAM_GEAR_PASS$"),
        ("next_stage", "gameplay/test_next_stage", r"Next stage [1-9]\d* checks, 0 failures$"),
        ("idle_playback", "gameplay/test_idle_playback", r"Idle playback [1-9]\d* checks, 0 failures$"),
        ("campaign_range", "gameplay/test_campaign_range", r"Stage 9 range failures: 0$"),
        ("six_battle", "gameplay/test_six_battle", r"SIX_BATTLE_COMPLETE$"),
        ("squad_presets", "gameplay/test_squad_presets", r"Preset checks finished with 0 failures$"),
        ("single_expedition", "ui/expedition/test_single_expedition", r"PASS single expedition map and idle panel$"),
        ("test_expedition_dual_roster", "gameplay/test_expedition_dual_roster", f"RESULT: {CHECKS}$"),
        ("member_identity", "gameplay/test_member_identity", f"RESULT: {CHECKS}$"),
        ("gear_effects", "gameplay/test_gear_effects", f"RESULT: {CHECKS}$"),
        ("gear_recipes", "gameplay/test_gear_recipes", f"RESULT: {CHECKS}$"),
        ("career_rules", "test_career_rules", f"RESULT: {CHECKS}$"),
        ("progression_transactions", "gameplay/test_progression_transactions", f"RESULT: {CHECKS}$"),
        ("warehouse", "gameplay/test_warehouse", f"RESULT: {CHECKS}$"),
        ("talents", "gameplay/test_talents", f"RESULT: {CHECKS}$"),
        ("progression_combat", "gameplay/test_progression_combat", f"RESULT: {CHECKS}$"),
        ("progression_round2", "gameplay/test_progression_round2", f"RESULT: {CHECKS}$"),
        ("certificate_display", "gameplay/test_certificate_display", f"RESULT: {CHECKS}$"),
        ("certificates", "gameplay/test_certificates", f"RESULT: {CHECKS}$"),
        ("certificate_income", "test_certificate_income", f"RESULT: {CHECKS}$"),
        ("progression_journey", "gameplay/test_progression_journey", f"RESULT: {CHECKS}$"),
        ("progression_copy", "gameplay/test_progression_copy", f"RESULT: {CHECKS}$"),
        ("tavern", "gameplay/test_tavern", f"RESULT: {CHECKS}$"),
        ("stage_drops", "gameplay/test_stage_drops", f"RESULT: {CHECKS}$"),
        ("gear_workshop_ui", "gameplay/test_gear_workshop_ui", f"RESULT: {CHECKS}$"),
        ("career_tree_ui", "gameplay/test_career_tree_ui", f"RESULT: {CHECKS}$"),
        ("progression_battle", "gameplay/test_progression_battle", f"RESULT: {CHECKS}$"),
        ("expedition_cleanup", "gameplay/test_he02_expedition_cleanup", f"RESULT: {CHECKS}$"),
        ("camp_cleanup", "gameplay/test_he03_cleanup", f"HE03 RESULT: {CHECKS}$"),
        ("retired_mechanics", "gameplay/he04_91_regression", "HE04_91_COMPLETE status=PASS"),
        ("test_v2_campaign", "gameplay/test_v2_campaign", f"RESULT: {CHECKS}$"),
        ("test_settings_redesign", "ui/shared/test_settings_redesign", f"RESULT: {CHECKS} \\(headless\\)$"),
        ("test_offline_receipt", "ui/camp/test_offline_receipt", f"OFFLINE_RECEIPT: {CHECKS} \\(headless\\)$"),
        ("test_camp_management_ui", "ui/camp/test_camp_management_ui", f"CAMP_MANAGEMENT_UI: {CHECKS} \\(headless\\)$"),
    )
    extended = (
        ("test_combat_camera_tracking", "battle_art/test_combat_camera_tracking", r"COMBAT_CAMERA_TRACKING_RESULT failures=0$"),
        ("test_battle_effects", "battle_art/test_battle_effects", r"BATTLE_EFFECTS_RESULT failures=0$"),
        ("test_actor_animation_v2", "battle_art/test_actor_animation_v2", f"ANIMATION_V2_RESULT: {CHECKS}$"),
        ("test_impact_vfx_polish", "battle_art/test_impact_vfx_polish", f"IMPACT_VFX_POLISH_RESULT: {CHECKS}$"),
        ("test_combat_vfx_3_0", "battle_art/test_combat_vfx_3_0", f"COMBAT_VFX_3_0_RESULT: {CHECKS}$"),
        ("test_projectile_art", "battle_art/test_projectile_art", r"PROJECTILE_ART_RESULT .* failures=0$"),
        ("test_battle_locomotion", "battle_art/test_battle_locomotion", f"RESULT: {CHECKS}$"),
        ("test_board_island", "battle_art/test_board_island", f"RESULT: {CHECKS}$"),
        ("test_arena_drag", "battle_art/test_arena_drag", f"RESULT: {CHECKS}$"),
        ("test_battle_camera", "battle_art/test_battle_camera", f"RESULT: {CHECKS}$"),
        ("test_board_art", "battle_art/test_board_art", f"RESULT: {CHECKS}$"),
        ("test_board_effects", "battle_art/test_board_effects", f"RESULT: {CHECKS}$"),
        ("test_bridge_footing", "battle_art/test_bridge_footing", r"BRIDGE_FOOTING_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_combat_cohesion", "battle_art/test_combat_cohesion", r"COMBAT_COHESION_TEST_COMPLETE checks=[1-9]\d* failures=0$"),
        ("test_hover_movement_path", "battle_art/test_hover_movement_path", f"RESULT: {CHECKS}$"),
        ("test_map_themes", "battle_art/test_map_themes", f"RESULT: {CHECKS}$"),
        ("camp_roof_masks", "backgrounds/test_camp_roof_masks", r"CAMP_ROOF_MASKS_COMPLETE levels=[1-9]\d*$"),
        ("test_background_assets", "backgrounds/test_background_assets", r"BACKGROUND_ASSET_TEST_COMPLETE distinct_props=[1-9]\d*$"),
        ("test_background_animations", "backgrounds/test_background_animations", r"BACKGROUND_ANIMATION_TEST_COMPLETE .* motion=true$"),
        ("character_gallery", "sprites/test_gallery", f"GALLERY: {CHECKS}$"),
        ("test_human_movement", "sprites/test_human_movement", f"HUMAN AND MONSTER MOVEMENT: {CHECKS}$"),
        ("test_sprite_animations", "sprites/test_sprite_animations", r"SPRITE_TEST_COMPLETE .* failures=0$"),
        ("test_runner", "test_runner", f"RESULT: {CHECKS}$"),
    )
    gates = [Gate(name, base + ["--script", f"res://tests/{script}.gd"], True, f"^{marker}",
                  600 if name == "test_runner" else 180)
             for name, script, marker in suites + (extended if full else ())]
    if full:
        gates.extend([
            Gate("battle_integration", [sys.executable, "tools/check_battle_integration.py", "--godot", engine,
                 "--qa-snapshot", "--output-dir", str(output / "battle-integration")], completion=r"^BATTLE_INTEGRATION: [1-9]\d* suites, 0 failures$", timeout=600),
        ])
    return gates


def _desktop_gates(base: list[str], audit_dir: Path | None) -> list[Gate]:
    smoke = base + ["--", "--smoke-test"]
    gates = []
    for mode, extra, sentinel in (("mouse", [], "native_mouse"), ("keyboard", ["--keyboard-smoke"], "keyboard")):
        command = smoke + extra
        if audit_dir:
            capture = audit_dir / f"native-{mode}.json"
            capture.unlink(missing_ok=True)
            command += [f"--icon-size-audit={capture}"]
        gates.append(Gate(f"native_{mode}", command, True,
            rf"^UI_SMOKE_COMPLETE input={sentinel} checks=[1-9]\d* failures=0$", 330))
    gates.append(Gate("native_mixed_copy", base + ["--script", "res://tests/ui/shared/test_mixed_copy_layout.gd"],
                      True, f"^MIXED_COPY_LAYOUT: {CHECKS}$"))
    for index in range(1, 4):
        gates.append(Gate(f"native_startup_{index}", base + ["--script", "res://tests/ui/shared/benchmark_startup.gd"],
                          True, r"^STARTUP_TIMINGS \{.+\}$", 90))
    if audit_dir:
        gates.append(Gate("icon_size_report", [sys.executable, "tools/icons/report_icon_sizes.py",
            str(audit_dir / "native-mouse.json"), str(audit_dir / "native-keyboard.json"),
            "--output", str(audit_dir / "icon-size-usage.csv")]))
    return gates


def compute_receipt_digest(environment: dict, results: list[dict]) -> str:
    """Compute tamper-evident SHA-256 over revision, dirty flag, profile, and gate outcomes."""
    canonical = {
        "revision": environment.get("revision", ""),
        "dirty": bool(environment.get("dirty", False)),
        "profile": environment.get("profile", "default"),
        "gates": [
            {
                "name": str(row.get("name", "")),
                "status": str(row.get("status", "")),
                "exit_code": row.get("exit_code"),
            }
            for row in results
        ],
    }
    blob = json.dumps(canonical, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(blob).hexdigest()


def resolve_changed_runtime_gates(changed_files: list[str], root: Path = ROOT) -> list[str]:
    """Map changed repository paths to impacted runtime QA gates using tests/test_map.json."""
    map_path = root / "tests" / "test_map.json"
    if not map_path.is_file():
        return []
    payload = json.loads(map_path.read_text(encoding="utf-8"))
    selected: list[str] = []
    seen: set[str] = set()
    for path in changed_files:
        for rule in payload.get("rules", []):
            prefixes = rule.get("prefixes", [])
            if any(path == pref or path.startswith(pref) for pref in prefixes):
                for gate_name in rule.get("gates", []):
                    if gate_name not in seen:
                        seen.add(gate_name)
                        selected.append(gate_name)
                break
    return selected


def _git_changed_paths(base_ref: str | None = None) -> list[str]:
    paths: set[str] = set()
    if base_ref:
        proc = subprocess.run(["git", "diff", "--name-only", f"{base_ref}...HEAD"], cwd=ROOT, capture_output=True, text=True)
        if proc.returncode == 0:
            paths.update(l.strip() for l in proc.stdout.splitlines() if l.strip())
    status = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True, text=True)
    if status.returncode == 0:
        for line in status.stdout.splitlines():
            if len(line) >= 4:
                p = line[3:].strip()
                if " -> " in p:
                    p = p.split(" -> ", 1)[1].strip()
                if p:
                    paths.add(p)
    return sorted(paths)


def verify_receipt_file(target: Path, *, require_clean: bool = False, min_profile: str | None = None,
                        expected_revision: str | None = None) -> list[str]:
    """Validate summary.json tamper-evident digest, pass status, cleanliness, and profile floor."""
    summary_path = target / "summary.json" if target.is_dir() else target
    if not summary_path.is_file():
        return [f"Missing summary.json at {summary_path}"]
    try:
        data = json.loads(summary_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return [f"Invalid JSON in {summary_path}: {exc}"]
    env = data.get("environment", {})
    gates = data.get("gates", [])
    errors: list[str] = []
    recorded_digest = str(data.get("integrity_sha256", ""))
    expected_digest = compute_receipt_digest(env, gates)
    if not recorded_digest or recorded_digest != expected_digest:
        errors.append(f"Integrity SHA-256 mismatch (recorded={recorded_digest[:12] or 'missing'}, expected={expected_digest[:12]})")
    failed = [row.get("name", "?") for row in gates if row.get("status") != "pass"]
    if failed:
        errors.append(f"Receipt contains failed gate(s): {', '.join(failed)}")
    if require_clean and env.get("dirty"):
        errors.append("Receipt was generated from a dirty working tree (--require-clean)")
    if expected_revision and env.get("revision") != expected_revision:
        errors.append(f"Receipt revision {str(env.get('revision', ''))[:12]} != current HEAD {expected_revision[:12]}")
    if min_profile:
        got_prof = str(env.get("profile", "default"))
        if PROFILE_RANK.get(got_prof, 0) < PROFILE_RANK.get(min_profile, 0):
            errors.append(f"Receipt profile '{got_prof}' is below required minimum '{min_profile}'")
    return errors


def _write_receipt(results: list[dict], output: Path, environment: dict, failed: list[str], digest: str) -> Path:
    observed = len([row for row in results if row["status"] == "pass"])
    status = "FAILED" if failed else "PASSED"
    lines = [
        f"# QA Delivery Receipt ({status}: {observed}/{len(results)})",
        "",
        f"- **Profile**: `{environment.get('profile', 'default')}`",
        f"- **Branch**: `{environment.get('branch', 'unknown')}`",
        f"- **Commit**: `{environment.get('revision', 'unknown')[:12]}` ({'dirty' if environment.get('dirty') else 'clean'})",
        f"- **Timestamp (UTC)**: `{environment.get('timestamp_utc', '')}`",
        f"- **Platform / Python**: `{environment.get('platform', '')}` / `{environment.get('python', '')}`",
    ]
    if environment.get("godot"):
        lines.append(f"- **Godot**: `{environment['godot']}`")
    ratchet_path = ROOT / "tools" / "standards_ratchet.json"
    if ratchet_path.is_file():
        ratchet = json.loads(ratchet_path.read_text(encoding="utf-8"))
        lines.append(
            f"- **Ratchet**: `>2000L={ratchet.get('max_large_script_count')}`, "
            f"`model_preload={ratchet.get('views_model_preload_max')}`, "
            f"`deep_path={ratchet.get('views_deep_node_path_max')}`, "
            f"`StyleBoxFlat={ratchet.get('views_stylebox_flat_new_max')}`, "
            f"`tween={ratchet.get('views_bare_create_tween_max')}`, "
            f"`hardcoded_cjk={ratchet.get('views_hardcoded_cjk_max')}`, "
            f"`untyped_params={ratchet.get('scripts_untyped_params_max')}`, "
            f"`theme_override={ratchet.get('views_theme_override_max')}`"
        )
    lines.append(f"- **Integrity SHA-256**: `{digest}`")
    lines.extend(["", "| Gate | Status | Time | Summary |", "| --- | --- | ---: | --- |"])
    for row in results:
        summary = str(row.get("summary", "")).replace("|", "\\|")
        lines.append(f"| `{row['name']}` | **{row['status'].upper()}** | {row.get('seconds', 0):.1f}s | {summary} |")
    receipt_path = output / "receipt.md"
    receipt_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return receipt_path


def _result_summary(results: list[dict], output: Path, environment: dict) -> int:
    failed = [row["name"] for row in results if row["status"] == "fail"]
    digest = compute_receipt_digest(environment, results)
    (output / "summary.json").write_text(
        json.dumps({"environment": environment, "integrity_sha256": digest, "gates": results},
                   indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    receipt_path = _write_receipt(results, output, environment, failed, digest)
    startup = [row for row in results if row["name"].startswith("native_startup_") and row["status"] == "pass"]
    if len(startup) == 3:
        samples = [json.loads(row["summary"].split("STARTUP_TIMINGS ", 1)[1]) for row in startup]
        print("Startup medians: " + ", ".join(f"{key}={statistics.median(s[key] for s in samples):.0f} ms"
                                              for key in samples[0]))
    observed = len([row for row in results if row["status"] == "pass"])
    print(f"QA {'FAILED' if failed else 'PASSED'}: {observed}/{len(results)} passed. Logs: {output}", flush=True)
    print(f"Receipt: {receipt_path}", flush=True)
    if failed:
        print("Failed: " + ", ".join(failed), flush=True)
    return int(bool(failed))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--static", action="store_true", help="Run only repository checks.")
    scope.add_argument("--runtime-only", action="store_true", help="Run Godot checks without the static checks.")
    scope.add_argument("--changed", action="store_true", help="Run all static gates plus impacted runtime gates via tests/test_map.json.")
    parser.add_argument("--base", help="Optional git base ref combined with --changed.")
    parser.add_argument("--full", action="store_true", help="Run the complete suite from a cold import.")
    parser.add_argument("--native", action="store_true", help="Also run native mouse, keyboard and startup checks.")
    parser.add_argument("--gate", action="append", help="Run a named gate and its import prerequisite. Repeat to add more.")
    parser.add_argument("--output-dir", type=Path, help="Directory for raw logs, screenshots and summary.json.")
    parser.add_argument("--icon-size-audit-dir", type=Path, help="Write icon captures and the combined CSV here when the icon reporter is installed.")
    parser.add_argument("--verify-receipt", type=Path, help="Verify integrity, cleanliness, and profile of an existing QA summary.json or run dir.")
    parser.add_argument("--require-clean", action="store_true", help="Used with --verify-receipt: fail if receipt was run on a dirty working tree.")
    parser.add_argument("--min-profile", choices=tuple(PROFILE_RANK.keys()), help="Used with --verify-receipt: enforce minimum QA profile.")
    args = parser.parse_args()

    if args.verify_receipt:
        head_rev = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        errs = verify_receipt_file(args.verify_receipt, require_clean=args.require_clean,
                                   min_profile=args.min_profile, expected_revision=head_rev)
        if errs:
            print("RECEIPT VERIFICATION FAILED:", file=sys.stderr)
            for err in errs:
                print(f"  - {err}", file=sys.stderr)
            return 1
        print(f"RECEIPT VERIFICATION OK: {args.verify_receipt} matches HEAD {head_rev[:12]}.")
        return 0

    audit = args.icon_size_audit_dir
    if ((args.static or args.changed) and (args.full or args.native)) or (audit and not args.native):
        parser.error("static/changed, full and native flags are incompatible in that combination")
    if audit:
        if not (ROOT / "tools/icons/report_icon_sizes.py").is_file():
            parser.error("the icon size reporter is not installed in this checkout")
        audit = audit.resolve()
        audit.mkdir(parents=True, exist_ok=True)
    output = args.output_dir.resolve() if args.output_dir else ROOT / ".local/artifacts/qa"
    output.mkdir(parents=True, exist_ok=True)
    if not args.output_dir:
        output = Path(tempfile.mkdtemp(prefix="run-", dir=output))
    env = dict(os.environ)
    if env.get("CI") != "true":
        hp = subprocess.run(["git", "config", "--get", "core.hooksPath"], cwd=ROOT, capture_output=True, text=True)
        if hp.returncode != 0 or hp.stdout.strip() != ".githooks":
            print(
                "[qa-notice] Local git hooks are not active (core.hooksPath != .githooks). "
                "Run once: python3 tools/install_hooks.py",
                flush=True,
            )
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT, text=True).strip())
    if args.native:
        profile = "native"
    elif args.full:
        profile = "full"
    elif args.static:
        profile = "static"
    elif args.changed:
        profile = "changed"
    elif args.gate:
        profile = "custom"
    else:
        profile = "default"
    context = {"platform": sys.platform, "python": sys.version.split()[0],
               "branch": branch, "dirty": dirty, "profile": profile,
               "timestamp_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
               "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()}
    results: list[dict] = []

    def run(gate: Gate, cwd: Path = ROOT) -> bool:
        row = _run_gate(gate, cwd, env, output)
        results.append(row)
        print(f"[{row['status'].upper()}] {gate.name:<28} ({row['seconds']:5.1f}s) {row['summary']}", flush=True)
        for error in row["errors"][:8]:
            print(f"       {error}", flush=True)
        return row["status"] == "pass"

    static = _static_gates()
    if (not args.gate and not args.runtime_only) or "tracked_artifacts" in (args.gate or []):
        found = subprocess.check_output(["git", "ls-files", "--", *ARTIFACT_PATHS], cwd=ROOT, text=True)
        row = {"name": "tracked_artifacts", "status": "fail" if found else "pass",
               "seconds": 0, "errors": found.splitlines(), "log": "tracked_artifacts.log"}
        (output / row["log"]).write_text(found, encoding="utf-8")
        results.append(row)
        print(f"[{row['status'].upper()}] tracked_artifacts", flush=True)
    static_names = {gate.name for gate in static} | {"tracked_artifacts"}
    requested = set(args.gate or [])
    if args.changed:
        changed_paths = _git_changed_paths(args.base)
        impacted_runtime = resolve_changed_runtime_gates(changed_paths, ROOT)
        context["changed_files_count"] = len(changed_paths)
        print(f"[qa-changed] {len(changed_paths)} changed path(s) -> impacted runtime gates: {impacted_runtime or 'none (static only)'}", flush=True)
        for gate in static:
            run(gate)
        if not impacted_runtime:
            return _result_summary(results, output, context)
        requested = set(impacted_runtime)
    else:
        for gate in static:
            if (not requested and not args.runtime_only) or gate.name in requested:
                run(gate)
    if args.static or (not args.changed and requested and requested <= static_names):
        if requested - static_names:
            parser.error(f"unknown static gate: {', '.join(sorted(requested - static_names))}")
        return _result_summary(results, output, context)

    try:
        engine = _find_godot()
        env["GODOT_BIN"] = engine
    except OSError as exc:
        parser.error(str(exc))
    version_gate = Gate("godot_version", [engine, "--version"], completion=rf"^{re.escape(GODOT_VERSION)}\.stable\..+$")
    if not run(version_gate):
        return _result_summary(results, output, context)
    context["godot"] = results[-1]["summary"]
    with ExitStack() as stack:
        cold = args.full or "godot_import_uid" in requested
        project, user = _isolated_project(stack, warm=not cold)
        base = [engine, "--headless", "--path", str(project)]
        gates = _runtime_gates(base, engine, args.full or bool(requested), output)
        if args.native or any(name.startswith("native_") for name in requested):
            gates += _desktop_gates([engine, "--path", str(project)], audit)
        known = static_names | {gate.name for gate in gates} | {"godot_version", "godot_import_uid"}
        if requested - known:
            parser.error(f"unknown gate: {', '.join(sorted(requested - known))}")
        if cold or not (project / ".godot/global_script_class_cache.cfg").is_file():
            imported = run(Gate("godot_import_uid", base + ["--import"], True,
                                r"\[ DONE \].*first_scan_filesystem", 300), project)
            if not imported:
                return _result_summary(results, output, context)
        # Shell-independent Python tools and Godot share the same snapshot and user directory.
        for gate in gates:
            if not requested or gate.name in requested:
                run(gate, project)
        artifacts = project / ".local/artifacts"
        if artifacts.is_dir():
            shutil.copytree(artifacts, output / "desktop", dirs_exist_ok=True)
        captures = user / "ui-smoke"
        if captures.is_dir():
            shutil.copytree(captures, output / "desktop/ui-smoke", dirs_exist_ok=True)
    return _result_summary(results, output, context)


if __name__ == "__main__":
    sys.exit(main())
