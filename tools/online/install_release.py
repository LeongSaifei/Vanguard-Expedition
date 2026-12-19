"""Install a prepared release on the duel-race host. Never copy or replace service data."""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path


def control(action):
    subprocess.run(["systemctl", action, "duel-race.service"], check=True, timeout=120)


def wait_ready(revision):
    for _ in range(30):
        try:
            with urllib.request.urlopen("http://127.0.0.1:18081/api/v2/ready", timeout=2) as reply:
                info = json.load(reply)
            if isinstance(info, dict) and info.get("protocol") and (revision is None or info.get("build") == revision):
                return
        except (OSError, ValueError):
            pass
        time.sleep(1)
    raise RuntimeError("Expected server revision did not become ready")


def install(base: Path, source: Path, revision: str):
    live = base / "game"
    if not re.fullmatch("[0-9a-f]{40}", revision) or not live.is_dir() or live.is_symlink():
        raise ValueError("Unexpected revision or server layout")
    for component in ("project.godot", ".godot/global_script_class_cache.cfg", "tools/online/app.py",
                      "tools/online/adjudicate.gd", "tools/online/backup.py"):
        if not (source / component).is_file():
            raise ValueError(f"Missing release component: {component}")

    old_marker = live / "SERVER_REVISION"
    old_revision = old_marker.read_text("ascii").strip() if old_marker.is_file() else None

    # Stage on the same filesystem. A failure before stop leaves the live tree untouched.
    work = Path(tempfile.mkdtemp(dir=base, prefix=".release-"))
    candidate, previous = work / "candidate", work / "previous"
    try:
        if any(path.is_symlink() for path in source.rglob("*")):
            raise ValueError("Unexpected release symlink")
        shutil.copytree(source, candidate, symlinks=True)
        candidate.chmod(0o755)
        with (candidate / "SERVER_REVISION").open("x", encoding="ascii") as marker:
            marker.write(revision + "\n")
        (candidate / "SERVER_REVISION").chmod(0o644)
        try:
            control("stop")
            live.rename(previous)
            candidate.rename(live)
            control("start")
            wait_ready(revision)
        except BaseException:
            if previous.exists():
                if live.exists():
                    control("stop")
                    live.rename(candidate)
                previous.rename(live)
            control("start")
            wait_ready(old_revision)
            raise
    except BaseException:
        if previous.exists():
            print(f"Manual recovery required. Previous release preserved at {previous}", file=sys.stderr)
        else:
            shutil.rmtree(work)
        raise
    shutil.rmtree(work)


def prepare_and_install(root: Path, revision: str):
    # This file is provisioned outside the upload tree. Never run incoming code as root.
    if not re.fullmatch("[0-9a-f]{40}", revision):
        raise ValueError("Invalid revision")
    incoming = Path("/var/lib/duel-publish/incoming")
    with tempfile.TemporaryDirectory(dir=root, prefix=".import-") as tmp:
        scratch = Path(tmp)
        shutil.chown(scratch, user="duel-publish")
        try:
            subprocess.run([
                "systemd-run", "--quiet", "--wait", "--pipe", "--collect", "--uid=duel-publish",
                "-p", "PrivateNetwork=yes", "-p", "PrivateTmp=yes", "-p", "NoNewPrivileges=yes",
                "-p", "ProtectSystem=strict", "-p", "ProtectHome=yes", "-p", f"ReadWritePaths={scratch}",
                "-p", "RuntimeMaxSec=360", "-p", "MemoryMax=1500M", "-p", "UMask=0022",
                "/bin/bash", "-eu", "-c", """
                cd "$1"
                mkdir home game
                cp -R "$2/." game/
                cd game
                export HOME="$1/home" XDG_DATA_HOME="$1/home" PYTHONDONTWRITEBYTECODE=1
                export GODOT_BIN=/opt/duel-race/godot LD_LIBRARY_PATH=/opt/duel-race/lib
                export RACE_DB="$1/test.sqlite3"
                "$GODOT_BIN" --headless --path . --import >"$1/import.log" 2>&1 || { tail -40 "$1/import.log"; exit 1; }
                if grep -q "SCRIPT ERROR" "$1/import.log"; then tail -40 "$1/import.log"; exit 1; fi
                /opt/expedition/venv/bin/python -m tools.online.verify_service
                /opt/expedition/venv/bin/python -c 'from tools.online import app; app.initialize_database(); app.ready()'
                chmod -R u=rwX,go=rX .
                """, "prepare-release", str(scratch), str(incoming)
            ], check=True, stdin=subprocess.DEVNULL)
        finally:
            os.chown(scratch, 0, 0)
            scratch.chmod(0o700)
        control_backup = ["systemctl", "start", "duel-race-backup.service"]
        subprocess.run(control_backup, check=True, timeout=310)
        install(root, scratch / "game", revision)


if __name__ == "__main__":
    import fcntl

    root = Path("/opt/duel-race")
    with (root / ".deploy.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        prepare_and_install(root, sys.stdin.readline(42).strip())
