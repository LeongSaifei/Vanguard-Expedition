"""Create a checked SQLite snapshot of the v2 saves, separate from the v1 backup."""
import os
import sqlite3
import tempfile
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path


def snapshot(database: Path, folder: Path) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    with tempfile.TemporaryDirectory(dir=folder) as tmp:
        path = Path(tmp) / "snapshot.sqlite3"
        with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as source, \
                closing(sqlite3.connect(path)) as target:
            source.backup(target, pages=128)
            if target.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
                raise RuntimeError("Cloud snapshot failed validation")
            target.execute("SELECT uid,rev,stamp,payload FROM saves LIMIT 0")
            target.execute("SELECT uid,rev,runs,through,until_ts FROM journeys LIMIT 0")
            target.execute("SELECT code,payload,expires FROM rooms LIMIT 0")
            if target.execute("""SELECT 1 FROM journeys LEFT JOIN saves USING(uid,rev)
                                  WHERE saves.rev IS NULL LIMIT 1""").fetchone():
                raise RuntimeError("Cloud snapshot contains an unresolved journey")
        path.chmod(0o600)
        os.replace(path, folder / f"cloud-{day}.sqlite3")
    for expired in sorted(folder.glob("cloud-????-??-??.sqlite3"))[:-7]:
        expired.unlink()


if __name__ == "__main__":
    snapshot(Path("/var/lib/duel-race/cloud.sqlite3"), Path("/var/backups/duel-race"))
