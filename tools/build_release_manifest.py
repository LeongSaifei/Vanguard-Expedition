#!/usr/bin/env python3
"""Release helper: sync version metadata and build latest.json + SHA256SUMS.txt."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SEMVER_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(?:[-+][0-9A-Za-z.-]+)?$")


def normalize_version(raw: str) -> tuple[str, str, str]:
    """Return (tag, semver, win4_version) from a tag like 'v0.1.0' or '0.1.0'."""
    text = raw.strip()
    match = SEMVER_RE.match(text)
    if not match:
        raise ValueError(f"Unsupported version/tag format: {raw!r} (expected vX.Y.Z)")
    major, minor, patch = match.groups()
    semver = f"{major}.{minor}.{patch}"
    tag = text if text.startswith("v") else f"v{text}"
    win4 = f"{major}.{minor}.{patch}.0"
    return tag, semver, win4


def read_project_version(project_path: Path = ROOT / "project.godot") -> str:
    """Read application/config/version from project.godot."""
    text = project_path.read_text(encoding="utf-8")
    match = re.search(r'^config/version="([^"]+)"', text, re.MULTILINE)
    if not match:
        raise ValueError("Could not find config/version in project.godot")
    ver = match.group(1).strip()
    parts = ver.split(".")
    while len(parts) < 3:
        parts.append("0")
    return ".".join(parts[:3])


def sync_version_files(tag_or_version: str, root: Path = ROOT) -> tuple[str, str, str]:
    """Update project.godot and export_presets.cfg in-place to match the release tag."""
    tag, semver, win4 = normalize_version(tag_or_version)

    project_path = root / "project.godot"
    proj_text = project_path.read_text(encoding="utf-8")
    new_proj, count = re.subn(
        r'^config/version="[^"]+"',
        f'config/version="{semver}"',
        proj_text,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise ValueError("Failed to update config/version in project.godot")
    project_path.write_text(new_proj, encoding="utf-8", newline="\n")

    presets_path = root / "export_presets.cfg"
    presets_text = presets_path.read_text(encoding="utf-8")
    replacements = [
        (r'^application/file_version="[^"]+"', f'application/file_version="{win4}"'),
        (r'^application/product_version="[^"]+"', f'application/product_version="{win4}"'),
        (r'^application/short_version="[^"]+"', f'application/short_version="{semver}"'),
        (r'^application/version="[^"]+"', f'application/version="{semver}"'),
    ]
    for pattern, repl in replacements:
        presets_text, n = re.subn(pattern, repl, presets_text, count=1, flags=re.MULTILINE)
        if n != 1:
            raise ValueError(f"Failed to update {pattern} in export_presets.cfg")
    presets_path.write_text(presets_text, encoding="utf-8", newline="\n")
    return tag, semver, win4


def _sha256_file(path: Path) -> str:
    h = sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def build_manifest(
    *,
    tag_or_version: str,
    repo: str,
    download_page_url: str,
    windows_zip: Path | None,
    macos_zip: Path | None,
    notes: str,
    output_dir: Path,
) -> dict:
    """Generate latest.json and SHA256SUMS.txt in output_dir."""
    tag, semver, _ = normalize_version(tag_or_version)
    output_dir.mkdir(parents=True, exist_ok=True)
    release_base = f"https://github.com/{repo}/releases/download/{tag}"
    release_url = f"https://github.com/{repo}/releases/tag/{tag}"

    platforms: dict[str, dict] = {}
    checksum_lines: list[str] = []

    for key, artifact in (("windows", windows_zip), ("macos", macos_zip)):
        if artifact is None:
            continue
        if not artifact.is_file():
            raise FileNotFoundError(f"Release artifact not found for {key}: {artifact}")
        digest = _sha256_file(artifact)
        platforms[key] = {
            "filename": artifact.name,
            "url": f"{release_base}/{artifact.name}",
            "size_bytes": artifact.stat().st_size,
            "sha256": digest,
        }
        checksum_lines.append(f"{digest}  {artifact.name}")

    manifest = {
        "schema_version": 1,
        "version": semver,
        "tag": tag,
        "published_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "notes": notes.strip(),
        "download_page_url": download_page_url.rstrip("/") + "/",
        "release_url": release_url,
        "platforms": platforms,
    }

    (output_dir / "latest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    if checksum_lines:
        (output_dir / "SHA256SUMS.txt").write_text(
            "\n".join(checksum_lines) + "\n",
            encoding="utf-8",
            newline="\n",
        )
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_read = sub.add_parser("read-version", help="Print normalized semver from project.godot.")
    p_read.add_argument("--with-v", action="store_true", help="Prefix output with 'v'.")

    p_sync = sub.add_parser("sync-version", help="Sync project.godot and export_presets.cfg to a tag.")
    p_sync.add_argument("tag", help="Release tag or version (e.g. v0.1.0).")

    p_man = sub.add_parser("manifest", help="Generate latest.json and SHA256SUMS.txt.")
    p_man.add_argument("--tag", required=True)
    p_man.add_argument("--repo", default="LeongSaifei/Vanguard-Expedition")
    p_man.add_argument("--download-page-url", help="Defaults to the repository GitHub Pages URL")
    p_man.add_argument("--windows", type=Path, default=None)
    p_man.add_argument("--macos", type=Path, default=None)
    p_man.add_argument("--notes", default="")
    p_man.add_argument("--output-dir", type=Path, required=True)

    args = parser.parse_args(argv)
    if args.cmd == "read-version":
        ver = read_project_version()
        print(f"v{ver}" if args.with_v else ver)
        return 0
    if args.cmd == "sync-version":
        tag, semver, win4 = sync_version_files(args.tag)
        print(f"Synced release version: tag={tag} semver={semver} windows={win4}")
        return 0
    if args.cmd == "manifest":
        owner, _, name = args.repo.partition("/")
        if not owner or not name or "/" in name:
            parser.error("--repo must be OWNER/REPOSITORY")
        manifest = build_manifest(
            tag_or_version=args.tag,
            repo=args.repo,
            download_page_url=args.download_page_url or f"https://{owner.lower()}.github.io/{name}/",
            windows_zip=args.windows,
            macos_zip=args.macos,
            notes=args.notes,
            output_dir=args.output_dir,
        )
        print(f"Generated latest.json for {manifest['tag']} ({len(manifest['platforms'])} platforms)")
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
