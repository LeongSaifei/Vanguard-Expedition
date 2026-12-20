#!/usr/bin/env python3
"""Glossary-safe incremental sync from sprite overhaul worktree -> main workspace.

Validates the character registry and glossary before and after synchronization.
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

if __package__:
    from .asset_paths import ROOT, primary_checkout
else:
    from asset_paths import ROOT, primary_checkout


PROTECTED_PREFIXES = (
    "archive/character_assets_20261026/",
    "archive/retired_familiars_20261111/",
)

def verify_glossary_guard(repo: Path) -> None:
    subprocess.run([sys.executable, "tools/check_characters.py"], cwd=repo, check=True)
    subprocess.run([sys.executable, "tools/check_glossary.py"], cwd=repo, check=True)


def sync_worktree_to_main(src: Path, dst: Path, skip_validate: bool = False) -> tuple[int, int, int]:
    verify_glossary_guard(src)

    out = subprocess.check_output(
        ["git", "-C", str(src), "-c", "core.quotepath=false", "status", "--porcelain", "-uall"],
        text=True,
    )
    copied = deleted = 0
    for line in out.splitlines():
        if not line:
            continue
        code, rel = line[:2], line[3:]
        if " -> " in rel:
            rel = rel.split(" -> ", 1)[1]
        if rel == "archive/README.md":
            continue
        if any(rel.startswith(p) for p in PROTECTED_PREFIXES):
            raise RuntimeError(f"Refusing to touch protected archive: {rel}")
        if ".DS_Store" in rel or rel.startswith((".tools/", ".local/", ".godot/")):
            raise RuntimeError(f"Refusing to sync forbidden path: {rel}")

        sp, dp = src / rel, dst / rel
        if "D" in code and not sp.exists():
            if dp.exists() or dp.is_symlink():
                dp.unlink()
                deleted += 1
        elif sp.is_file():
            dp.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(sp, dp)
            copied += 1

    # Sync gitignored raw concept masters under pixel_1x_20261127
    concept_copied = 0
    concepts_root = src / "docs/animation/sprite/concepts"
    if concepts_root.is_dir():
        for d in sorted(concepts_root.rglob("pixel_1x_20261127")):
            if not d.is_dir():
                continue
            for f in sorted(d.rglob("*")):
                if not f.is_file() or f.name == ".DS_Store" or f.suffix in (".import", ".uid"):
                    continue
                rel = f.relative_to(src)
                dp = dst / rel
                dp.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(f, dp)
                concept_copied += 1

    print(f"SYNC COMPLETE: copied={copied}, deleted={deleted}, raw_concepts={concept_copied}")

    if not skip_validate:
        verify_glossary_guard(dst)
        checks = [
            [sys.executable, "tools/check_asset_layout.py"],
            [sys.executable, "tools/sprite_cleanup/verify_current.py", "--archive"],
            [sys.executable, "tools/check_characters.py"],
            [sys.executable, "tools/check_glossary.py", "--docs"],
        ]
        for cmd in checks:
            subprocess.check_call(cmd, cwd=str(dst))
        print("MAIN WORKSPACE VALIDATIONS PASSED.")

    return copied, deleted, concept_copied


def main() -> int:
    ap = argparse.ArgumentParser(description="Glossary-safe incremental sync to main workspace")
    ap.add_argument("--src", type=Path, default=ROOT, help="Source worktree (default: this checkout)")
    ap.add_argument("--dst", type=Path, help="Destination (default: primary checkout of --src)")
    ap.add_argument("--skip-validate", action="store_true")
    args = ap.parse_args()
    src = args.src.resolve()
    dst = (args.dst or primary_checkout(src)).resolve()
    if src == dst:
        ap.error("Run from a linked worktree or specify different --src and --dst directories.")
    if not all((path / "project.godot").is_file() for path in (src, dst)):
        ap.error("Both directories must contain project.godot.")
    sync_worktree_to_main(src, dst, skip_validate=args.skip_validate)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
