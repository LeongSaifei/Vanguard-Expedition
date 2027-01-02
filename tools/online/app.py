"""Single-process HTTPS upstream. Reuse the existing auth service, never its save table."""

import base64
import hmac
import json
import logging
import os
import random
import re
import secrets
import sqlite3
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from collections import defaultdict, deque
from contextlib import asynccontextmanager, closing
from copy import deepcopy
from pathlib import Path
from threading import BoundedSemaphore, Event, RLock, Thread

from fastapi import BackgroundTasks, FastAPI, Header, HTTPException, Request
from fastapi.responses import JSONResponse


ROOT = Path(__file__).resolve().parents[2]
RULES = json.loads((ROOT / "data/expedition/race.json").read_text("utf-8"))
ROLES = json.loads((ROOT / "data/five_class.json").read_text("utf-8"))["roles"]
MAPS = json.loads((ROOT / "data/expedition/layouts.json").read_text("utf-8"))["maps"]
BOARDS = {n: MAPS[json.loads((ROOT / f"data/expedition/stages/stage_{n:03d}.json").read_text("utf-8"))["board"]]
          for n in RULES["stages"]}
JOBS = {hero: role for role, info in ROLES.items() for hero in info["ids"]}
if RULES["builds"].keys() != JOBS.keys():
    raise ValueError("Race presets must cover exactly the current roster")
DATABASE = os.getenv("RACE_DB", "/var/lib/duel-race/cloud.sqlite3")
ENGINE = os.getenv("GODOT_BIN", "/opt/duel-race/godot")
AUTH = "http://127.0.0.1:18080/api/v1/"


@asynccontextmanager
async def lifespan(_app):
    stop = Event()
    initialize_database()
    recover_rooms()
    timer = Thread(target=advance_loop, args=(stop,), daemon=True)
    timer.start()
    try:
        yield
    finally:
        stop.set()
        timer.join(timeout=2)


app = FastAPI(openapi_url=None, docs_url=None, redoc_url=None, lifespan=lifespan)
rooms = {}
unsaved_results = set()
limits = defaultdict(deque)
mutex = RLock()
workers = BoundedSemaphore(2)
race_slots = BoundedSemaphore(8)
TTL = 1800


def save_version(project):
    # The game owns its save format. Never infer it from a client release tag.
    source = (project / "scripts/services/save_format.gd").read_text("utf-8")
    match = re.search(r"(?m)^const\s+CURRENT_VERSION\s*:?=\s*([0-9]+)\s*$", source)
    if not match:
        raise RuntimeError("Missing game save format")
    return int(match[1])


SAVE_VERSION = save_version(ROOT)
BATCH_SIZE = 16
BUILD_FILE = ROOT / "SERVER_REVISION"
BUILD = BUILD_FILE.read_text("ascii").strip() if BUILD_FILE.is_file() else "source"
LOG = logging.getLogger("uvicorn.error")


@app.exception_handler(sqlite3.Error)
async def database_error(_request: Request, exc: sqlite3.Error):
    LOG.warning("Database request deferred (%s)", type(exc).__name__)
    return JSONResponse({"detail": "busy"}, status_code=503, headers={"Retry-After": "2"})


def require(ok, code="invalid", status=422):
    if not ok:
        raise HTTPException(status, detail=code)


def normalize_email(value):
    require(isinstance(value, str), "email")
    address = value.strip().lower()
    local, _, domain = address.partition("@")
    require(address.isascii() and len(address) <= 254 and 1 <= len(local) <= 64, "email")
    require(re.fullmatch(r"[a-z0-9!#$%&'*+/=?^_{}|~.-]+", local)
            and all(local.split(".")), "email")
    labels = domain.split(".")
    require(len(labels) >= 2 and len(labels[-1]) >= 2 and not labels[-1].isdigit()
            and all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", s) for s in labels), "email")
    return address


def email_handle(address):
    # Keep the existing account IDs and password verification service. Never send it the address.
    try:
        key = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "email-key").read_bytes()
    except (KeyError, OSError) as exc:
        raise HTTPException(503, "busy") from exc
    require(len(key) == 32, "busy", 503)
    digest = hmac.digest(key, address.encode("ascii"), "sha256")
    return "e_" + base64.b32encode(digest).decode("ascii")[:22].lower()


def public_name(user):
    if re.fullmatch(r"e_[a-z2-7]{22}", user["username"]):
        return "P-" + str(user["id"])[:8].upper()
    return user["username"]


@app.post("/api/v2/auth/{action}")
def email_auth(action: str, data: dict, request: Request):
    require(action in ("register", "login"), "invalid", 404)
    address = normalize_email(data.get("email"))
    password = data.get("password")
    require(isinstance(password, str) and 10 <= len(password) <= 128, "invalid_user")
    body = {"username": email_handle(address), "password": password}
    req = urllib.request.Request(AUTH + "auth/" + action, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json",
                                          "X-Forwarded-For": request.client.host})
    try:
        with urllib.request.urlopen(req, timeout=10) as reply:
            result = json.load(reply)
    except urllib.error.HTTPError as exc:
        reasons = {401: "credentials", 409: "taken", 422: "invalid_user", 429: "busy"}
        raise HTTPException(exc.code if exc.code in reasons else 503, reasons.get(exc.code, "busy")) from exc
    except (OSError, ValueError) as exc:
        raise HTTPException(503, "busy") from exc
    user = checked_user(result)
    require(isinstance(result.get("access_token"), str) and result["access_token"], "busy", 503)
    return {"user": {"id": user["id"], "username": public_name(user)}, "access_token": result["access_token"]}


def checked_user(result):
    user = result.get("user") if isinstance(result, dict) else None
    require(isinstance(user, dict) and isinstance(user.get("username"), str) and user["username"]
            and isinstance(user.get("id"), (str, int)) and user["id"], "busy", 503)
    return user


def account(token, route="auth/me"):
    require(token.startswith("Bearer ") and len(token) < 200 and token.isascii(), "auth", 401)
    req = urllib.request.Request(AUTH + route, headers={"Authorization": token})
    try:
        with urllib.request.urlopen(req, timeout=4) as reply:
            return json.load(reply)
    except urllib.error.HTTPError as exc:
        require(exc.code != 401, "auth", 401)
        raise HTTPException(503, "busy") from exc
    except (OSError, ValueError) as exc:
        raise HTTPException(503, "busy") from exc


def limit(key, count):
    now = time.monotonic()
    with mutex:
        line = limits[key]
        while line and line[0] < now - 60:
            line.popleft()
        require(len(line) < count, "busy", 429)
        line.append(now)
        if len(limits) > 1024:
            for old in [k for k, q in limits.items() if not q or q[-1] < now - 60]:
                del limits[old]


def worker(payload):
    with workers, tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / "input.json"
        path.write_text(json.dumps(payload, ensure_ascii=False, allow_nan=False), "utf-8")
        cmd = [ENGINE, "--headless", "--path", str(ROOT), "--log-file", str(Path(temp) / "engine.log"),
               "--script", "res://tools/online/adjudicate.gd", "--", str(path)]
        proc = subprocess.run(cmd, capture_output=True, timeout=75, env={**os.environ,
                              "DUELIST_BATTLE_CORE": "v2", "XDG_DATA_HOME": temp, "HOME": temp,
                              "APPDATA": temp, "LOCALAPPDATA": temp})
        if proc.returncode or b"SCRIPT ERROR" in proc.stderr:
            raise RuntimeError("engine")
        return json.loads(Path(str(path) + ".result").read_text("utf-8"))


def connect():
    return sqlite3.connect(DATABASE, timeout=5)


def initialize_database():
    with closing(connect()) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS saves (uid TEXT, rev INTEGER, stamp INTEGER, payload TEXT, PRIMARY KEY(uid,rev))")
        db.execute("CREATE TABLE IF NOT EXISTS journeys (uid TEXT PRIMARY KEY, rev INTEGER, runs TEXT, through INTEGER, until_ts INTEGER)")
        db.execute("CREATE TABLE IF NOT EXISTS rooms (code TEXT PRIMARY KEY, payload TEXT, expires REAL)")


        db.execute("""CREATE TABLE IF NOT EXISTS race_stats (
            uid TEXT, version INTEGER, stage INTEGER, games INTEGER, wins INTEGER,
            best INTEGER, recent TEXT, PRIMARY KEY(uid,version,stage))""")


def player_stats(uid):
    with closing(connect()) as db:
        rows = db.execute("SELECT stage,games,wins,best,recent FROM race_stats WHERE uid=? AND version=?",
                          (uid, RULES["race_version"])).fetchall()
    return {str(stage): dict(games=games, wins=wins, best=best or 0, recent=json.loads(recent))
            for stage, games, wins, best, recent in rows}


def store_progress(db, uid, rev, stamp, content, runs, through, until):
    db.execute("INSERT INTO saves VALUES(?,?,?,?)", (uid, rev, stamp, content))
    db.execute("DELETE FROM saves WHERE uid=? AND rev<=?", (uid, rev - 5))
    db.execute("INSERT OR REPLACE INTO journeys VALUES(?,?,?,?,?)", (uid, rev, json.dumps(runs), through, until))


def encode_state(state):
    raw = json.dumps(state, separators=(",", ":"), ensure_ascii=False, allow_nan=False)
    require(len(raw.encode()) <= 1024 * 1024, "save", 413)
    return raw


BATTLE_WINDOW = 8 * 3600
INCOME_WINDOW = 7 * 24 * 3600


def advance_one(row, now, claim=False):
    # Do not hold a database lock while running the real Godot battle core.
    uid, rev, runs, through, until, content = row
    outcome = {"state": json.loads(content), "runs": json.loads(runs)}
    version = outcome["state"]["version"]
    if version < SAVE_VERSION:
        # A client must be able to read back its own save. Return the original timestamp
        # for client-side catch-up instead of writing an unreadable upgraded snapshot.
        with closing(connect()) as db, db:
            updated = db.execute("UPDATE journeys SET until_ts=? WHERE uid=? AND rev=? AND until_ts=?",
                                 (0 if claim else through, uid, rev, until))
            if not updated.rowcount:
                return False
            if claim:
                return dict(outcome, revision=rev, stamp=through, away=False)
            return True
    target = max(through, min(now, until, through + (BATTLE_WINDOW if runs == "[]" else 120)))
    income_end = target
    if claim:
        require(target >= min(now, until), "busy", 503)
        # Stop replaying battles at 8h. Settle the remaining idle time once, at claim.
        income_end = max(target, min(now, until - BATTLE_WINDOW + INCOME_WINDOW))
    if income_end > through:
        outcome = worker({**outcome, "start": through, "end": target, "income_end": income_end})
        if not isinstance(outcome, dict) or not outcome.get("valid") or not isinstance(outcome.get("state"), dict) \
                or not isinstance(outcome.get("runs"), list) or outcome["state"].get("version") != version:
            raise RuntimeError("save")
    if claim:
        outcome["state"]["last_seen"] = now
    content = encode_state(outcome["state"])
    with closing(connect()) as db, db:
        db.execute("BEGIN IMMEDIATE")
        # A timer tick advances the cursor, not the player revision. An upload or a
        # claim changes the revision. Check both before publishing a worker result.
        if db.execute("SELECT rev,through,until_ts FROM journeys WHERE uid=?", (uid,)).fetchone() != (rev, through, until):
            return False
        if claim:
            store_progress(db, uid, rev + 1, now, content, outcome["runs"], income_end, 0)
            return {"source_revision": rev, "revision": rev + 1, "stamp": now, "away": False,
                    "state": outcome["state"], "runs": outcome["runs"]}
        db.execute("UPDATE saves SET payload=? WHERE uid=? AND rev=?", (content, uid, rev))
        db.execute("UPDATE journeys SET runs=?,through=? WHERE uid=? AND rev=?",
                   (json.dumps(outcome["runs"]), target, uid, rev))
        return True


def due_jobs(now, after=None):
    # Walk past failed rows, even if a whole page cannot advance. A new pass retries them.
    with closing(connect()) as db:
        def page(cursor):
            return db.execute("""SELECT uid,rev,runs,through,until_ts,payload FROM journeys
                JOIN saves USING(uid,rev) WHERE through < until_ts
                AND MIN(until_ts, through + CASE WHEN runs='[]' THEN 600 ELSE 60 END) <= ?
                AND (through, uid) > (?, ?) ORDER BY through, uid LIMIT ?""",
                (now, *cursor, BATCH_SIZE)).fetchall()
        rows = page(after or (-1, ""))
        return page((-1, "")) if not rows and after else rows


def advance_batch(stop, after):
    rows = due_jobs(int(time.time()), after)
    for row in rows:
        if stop.is_set():
            return None
        try:
            advance_one(row, int(time.time()))
        except (OSError, ValueError, KeyError, TypeError, OverflowError, HTTPException,
                RuntimeError, subprocess.SubprocessError, sqlite3.Error) as exc:
            LOG.warning("Offline expedition deferred, original revision retained (%s)", type(exc).__name__)
    if len(rows) == BATCH_SIZE:
        return rows[-1][3], rows[-1][0]
    return None


def advance_loop(stop):
    after = None
    while not stop.wait(10):
        try:
            after = advance_batch(stop, after)
        except sqlite3.Error:
            LOG.warning("Database busy, offline progress deferred")


def cloud(uid, data=None, with_state=False, expected=None):
    if data is not None:
        limit((uid, "write"), 6)
        state = data.get("state")
        base = data.get("revision")
        require(type(base) is int and base >= 0 and isinstance(state, dict), "save")
        version = state.get("version")
        require(type(version) is int and 17 <= version <= SAVE_VERSION, "version", 409)
        # Reject stale uploads before spawning Godot. Check again under the write lock below.
        with closing(connect()) as db:
            current = db.execute("SELECT rev,payload FROM saves WHERE uid=? ORDER BY rev DESC LIMIT 1", (uid,)).fetchone()
        require(base == (current[0] if current else 0), "conflict", 409)
        # An older installation must never overwrite a newer save, even after refreshing its revision.
        if current:
            require(version >= json.loads(current[1]).get("version", 0), "version", 409)
        try:
            raw = encode_state(state)
            runs = data.get("runs", [])
            require(isinstance(runs, list) and len(runs) <= 2 and len(json.dumps(runs)) <= 4096, "save")
            if version < SAVE_VERSION:
                # Match SaveStore.read_runs: only the primary encounter survives migration.
                require(all(isinstance(row, dict) and type(row.get("team")) is int and
                            row["team"] in (0, 1) for row in runs), "save")
                runs = [row for row in runs if row["team"] == 0]
            result = worker({"state": state, "runs": runs})
            require(isinstance(result, dict) and "valid" in result, "busy", 503)
            require(result["valid"] is True, "save")
        except (OverflowError, ValueError, RecursionError) as exc:
            raise HTTPException(422, "save") from exc
        except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
            raise HTTPException(503, "busy") from exc
    with closing(connect()) as db, db:
        db.execute("BEGIN IMMEDIATE" if data is not None else "BEGIN")
        row = db.execute("SELECT rev,stamp,payload FROM saves WHERE uid=? ORDER BY rev DESC LIMIT 1", (uid,)).fetchone()
        rev, stamp, content = row or (0, 0, None)
        prior = db.execute("SELECT runs,through,until_ts FROM journeys WHERE uid=? AND rev=?", (uid, rev)).fetchone()
        active = bool(prior and prior[2])
        if data is not None:
            require(base == rev, "conflict", 409)
            rev, stamp, content = rev + 1, int(time.time()), raw
            active = data.get("away") is True and "five_class" in state
            until = stamp + BATTLE_WINDOW if version == SAVE_VERSION else stamp
            store_progress(db, uid, rev, stamp, content, runs, stamp, until if active else 0)
        result = {"revision": rev, "stamp": stamp, "away": active}
        if with_state:
            require(content is not None, "empty", 404)
            require(expected is None or expected == rev, "conflict", 409)
            if not active:
                result["state"] = json.loads(content)
                result["runs"] = json.loads(prior[0]) if prior else []
    if with_state and active:
        limit((uid, "claim"), 6)
        try:
            result = advance_one((uid, rev, *prior, content), int(time.time()), claim=True)
            if not result:
                # A timer won the write race. Retry only the identical player revision.
                with closing(connect()) as db:
                    fresh = db.execute("""SELECT uid,rev,runs,through,until_ts,payload FROM journeys
                        JOIN saves USING(uid,rev) WHERE uid=? AND rev=? AND until_ts>0""", (uid, rev)).fetchone()
                if fresh:
                    result = advance_one(fresh, int(time.time()), claim=True)
                    require(result, "busy", 503)
        except (OSError, ValueError, TypeError, KeyError, OverflowError, RuntimeError, subprocess.SubprocessError) as exc:
            raise HTTPException(503, "busy") from exc
        require(result, "conflict", 409)
    return result


def draft(bans, rng):
    # One of each, or two frontline / damage dealers with a guaranteed healer.
    jobs = ["rogue", "knight", "mage", "ranger", "cleric"]
    if rng.randrange(2):
        jobs[rng.choice([2, 3])] = rng.choice(["rogue", "knight"])
    result = []
    for job in jobs:
        pool = [h for h in ROLES[job]["ids"] if h not in bans and h not in result]
        result.append(rng.choice(pool))
    return result


def validate_plan(room, plan):
    require(isinstance(plan, dict) and set(plan) == {"gear", "cells"})
    gear, cells = plan["gear"], plan["cells"]
    require(isinstance(gear, dict) and gear.keys() == RULES["gear"].keys())
    for order in gear.values():
        require(isinstance(order, list) and len(order) == 5 and all(type(x) is int for x in order)
                and sorted(order) == list(range(5)))
    board = BOARDS[room["stage"]]
    require(isinstance(cells, list) and len(cells) == 5)
    for i, hero in enumerate(room["heroes"]):
        c = cells[i]
        require(isinstance(c, list) and len(c) == 2 and all(type(x) is int for x in c) and c not in cells[:i])
        x, y = c
        require(0 <= x < board["width"] and 0 <= y < board["height"] and board["deployment"][y][x] == "1")
        terrain = board["terrain"][y][x]
        require(terrain != "#" and (terrain != "F" or JOBS[hero] in ("mage", "ranger")))


def decide(scores):
    if not isinstance(scores, list) or len(scores) != 2 or not all(
        isinstance(score, dict) and type(score.get("clear")) is bool
        and type(score.get("ticks")) is int and score["ticks"] >= 0 for score in scores
    ):
        raise ValueError("invalid race scores")
    a, b = scores
    if not a["clear"] and not b["clear"]:
        return -2
    if a["clear"] != b["clear"]:
        return 0 if a["clear"] else 1
    if a["ticks"] == b["ticks"]:
        return -1
    return 0 if a["ticks"] < b["ticks"] else 1


def persist_room(room):
    with closing(connect()) as db, db:
        db.execute("DELETE FROM rooms WHERE expires<=?", (time.time(),))
        recorded = room.get("recorded", 0)
        if room["phase"] == "done" and recorded != room.get("round", 1):
            recorded = room.get("round", 1)
            for seat, uid in enumerate(room["uids"]):
                if not uid:
                    continue
                key = (uid, room["race_version"], room["stage"])
                games, wins, best, recent = db.execute(
                    "SELECT games,wins,best,recent FROM race_stats WHERE uid=? AND version=? AND stage=?",
                    key).fetchone() or (0, 0, None, "[]")
                score = room["scores"][seat]
                if score["clear"] and (best is None or score["ticks"] < best):
                    best = score["ticks"]
                won = room["winner"] == seat
                result = "win" if won else ("loss" if room["winner"] >= 0 else "draw")
                db.execute("INSERT OR REPLACE INTO race_stats VALUES(?,?,?,?,?,?,?)",
                           (*key, games + 1, wins + int(won), best, json.dumps(([result] + json.loads(recent))[:5])))
        if any(room["uids"]):
            db.execute("INSERT OR REPLACE INTO rooms VALUES(?,?,?)",
                       (room["code"], json.dumps(dict(room, recorded=recorded)), room["expires"]))
        else:
            db.execute("DELETE FROM rooms WHERE code=?", (room["code"],))
    room["recorded"] = recorded
    unsaved_results.discard(room["code"])


def load_room(code, payload, expires):
    room = json.loads(payload)
    if not isinstance(room, dict) or room.get("code") != code or room.get("stage") not in RULES["stages"]:
        raise ValueError("room identity")
    if type(room.get("round", 1)) is not int or room.get("round", 1) < 1:
        raise ValueError("room round")
    phase = room.get("phase")
    if phase not in ("wait", "ban", "plan", "running", "done", "closed", "error"):
        raise ValueError("room phase")
    if not all(isinstance(room.get(k), list) for k in ("uids", "names", "plans", "heroes", "bans")):
        raise ValueError("room data")
    seats = 1 if phase == "wait" else 2
    if len(room["uids"]) != seats or len(room["names"]) != seats or len(room["plans"]) != 2:
        raise ValueError("room seats")
    if phase in ("plan", "running", "done") and (len(room["heroes"]) != 5 or type(room.get("seed")) is not int):
        raise ValueError("room draft")
    if phase == "done" and decide(room["scores"]) != room["winner"]:
        raise ValueError("room result")
    room["expires"] = float(expires)
    return room


def recover_rooms():
    pending = []
    with mutex, closing(connect()) as db, db:
        db.execute("DELETE FROM rooms WHERE expires<=?", (time.time(),))
        rooms.clear()
        unsaved_results.clear()
        for code, payload, expires in db.execute("SELECT code,payload,expires FROM rooms"):
            try:
                room = load_room(code, payload, expires)
            except (ValueError, KeyError, TypeError, OverflowError, RecursionError):
                LOG.warning("Unreadable room skipped during recovery")
                continue
            # Keep old rows until normal expiry, but never replay them under a different combat version.
            if room.get("race_version") != RULES["race_version"]:
                continue
            rooms[code] = room
            if room["phase"] == "running":
                pending.append(room)
    for room in pending:
        race_slots.acquire()
        try:
            Thread(target=adjudicate, args=(room,), daemon=True).start()
        except RuntimeError:
            race_slots.release()
            room["phase"] = "error"
            unsaved_results.add(room["code"])
            LOG.warning("Could not schedule recovered room")


def save_result(room):
    # Keep the terminal state playable during a transient DB failure. Retry on polling.
    # The previous durable "running" record can still be replayed after a restart.
    try:
        persist_room(room)
    except sqlite3.Error:
        unsaved_results.add(room["code"])
        LOG.warning("Race result persistence deferred")


def adjudicate(room):
    try:
        try:
            match = {k: room[k] for k in ("stage", "heroes", "seed")}
            match["race_version"] = room["race_version"]
            scores = worker({"room": match, "plans": room["plans"]})["scores"]
            update = dict(scores=scores, winner=decide(scores), phase="done")
        except (ValueError, KeyError, TypeError, OverflowError, RuntimeError, OSError, subprocess.SubprocessError) as exc:
            LOG.warning("Race adjudication failed (%s)", type(exc).__name__)
            update = {"phase": "error"}
        with mutex:
            if rooms.get(room["code"]) is room:
                room.update(update, expires=time.time() + TTL)
                save_result(room)
    finally:
        race_slots.release()


def public(room, index):
    result = {k: room[k] for k in ("code", "names", "phase", "stage", "bans", "heroes")}
    result.update(seat=index, round=int(room.get("round", 1)), race_version=room["race_version"],
                  present=[bool(u) for u in room["uids"]],
                  locked=[bool(p) for p in room["plans"]])
    if room["plans"][index]:
        result["mine"] = room["plans"][index]
    if room["phase"] in ("running", "done"):
        result.update(plans=room["plans"], seed=room["seed"])
    if "offer" in room:
        result["offer"] = room["offer"]
    if room["phase"] == "done":
        result.update(winner=room["winner"], scores=room["scores"])
    return result


def pick_stage(stage):
    pool = RULES["stages"]
    require(type(stage) is int and stage in [0] + pool)
    return stage or secrets.choice(pool)


def room_action(uid, username, action, data, tasks):
    now = time.time()
    for key in [k for k, r in rooms.items() if r["expires"] <= now]:
        del rooms[key]
        unsaved_results.discard(key)
    current = next((r for r in rooms.values() if uid in r["uids"]), None)
    version = data.get("race_version")
    if type(version) is not int or version != RULES["race_version"]:
        if action == "status":
            return {}  # Older clients can validate a login, never enter a mismatched match.
        raise HTTPException(409, "version")
    if action == "status":
        if current and current["code"] in unsaved_results:
            save_result(current)
        return public(current, current["uids"].index(uid)) if current else {}
    if current:
        current = deepcopy(current)
    code = data.get("code")
    require(isinstance(code, str) and len(code) <= 8)
    if action in ("create", "join"):
        require(current is None, "already", 409)
        limit((uid, "entry"), 15)
        if action == "create":
            require(len(rooms) < 300, "busy", 503)
            stage = pick_stage(data.get("stage", 0))
            while True:
                code = "".join(secrets.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(6))
                if code not in rooms:
                    break
            current = dict(code=code, uids=[], names=[], phase="wait", heroes=[], round=1,
                stage=stage, race_version=version, bans=[], plans=[None, None], expires=now + TTL)
        else:
            current = rooms.get(code)
            require(current and current["phase"] == "wait", "missing", 404)
            require(version == current["race_version"], "version", 409)
            current = deepcopy(current)
            current["phase"] = "ban"
        current["uids"].append(uid)
        current["names"].append(username)
    require(current and current["code"] == code, "missing", 404)
    seat = current["uids"].index(uid)
    phase = current["phase"]
    if action == "leave":
        current.pop("offer", None)
        if phase in ("done", "error", "closed"):
            current["uids"][seat] = None
        elif phase == "running":
            raise HTTPException(409, "locked")
        else:
            current["phase"] = "closed"
            current["uids"][seat] = None
        persist_room(current)
        if any(current["uids"]):
            rooms[code] = current
        else:
            del rooms[code]
        return {}
    if action == "ban":
        hero = data.get("hero")
        require(phase == "ban" and seat == len(current["bans"]), "turn", 409)
        require(isinstance(hero, str) and hero in JOBS and hero not in current["bans"])
        current["bans"].append(hero)
        if len(current["bans"]) == 2:
            current.update(phase="plan", seed=secrets.randbelow(2147483646) + 1,
                           heroes=draft(current["bans"], random.SystemRandom()))
    elif action == "lock":
        require(phase == "plan" and current["plans"][seat] is None, "locked", 409)
        plan = data.get("plan")
        validate_plan(current, plan)
        if current["plans"][1 - seat] is not None:
            require(race_slots.acquire(False), "busy", 503)
            current["phase"] = "running"
        current["plans"][seat] = plan
    elif action == "rematch":
        require(phase in ("done", "error"), "locked", 409)
        require(len(current["uids"]) == 2 and all(current["uids"]), "closed", 409)
        mode = data.get("mode", "ban")
        require(mode in ("ban", "plan"))
        require(data.get("round") == current.get("round", 1), "turn", 409)
        stage = pick_stage(data.get("stage", current["stage"]))
        offer = current.get("offer")
        if not offer:
            require(data.get("accept") is not True, "turn", 409)
            current.update(offer=dict(seat=seat, stage=stage, mode=mode), expires=now + TTL)
            persist_room(current)
            rooms[code] = current
            return public(current, seat)
        require(data.get("accept") is True and offer == dict(seat=1-seat, stage=stage, mode=mode), "turn", 409)
        current.pop("offer")
        current["stage"] = stage
        current["round"] = int(current.get("round", 1)) + 1
        current["plans"] = [None, None]
        current.pop("scores", None)
        current.pop("winner", None)
        if mode == "plan":
            require(len(current.get("heroes", [])) == 5)
            current.update(phase="plan", seed=secrets.randbelow(2147483646) + 1)
        else:
            current.update(phase="ban", bans=[], heroes=[])
            current.pop("seed", None)
    else:
        require(action in ("create", "join"))
    current["expires"] = now + TTL
    try:
        persist_room(current)
    except sqlite3.Error:
        if current["phase"] == "running":
            race_slots.release()
        raise
    rooms[code] = current
    if current["phase"] == "running":
        tasks.add_task(adjudicate, current)
    return public(current, seat)


@app.get("/api/v2/ready")
def ready():
    require(Path(ENGINE).is_file() and os.access(ENGINE, os.X_OK), "busy", 503)
    # A probe must not create a fresh empty DB if a mount disappears.
    uri = Path(DATABASE).resolve().as_uri() + "?mode=ro"
    with closing(sqlite3.connect(uri, uri=True, timeout=1)) as db:
        db.execute("SELECT uid,rev,stamp,payload FROM saves LIMIT 0")
        db.execute("SELECT uid,rev,runs,through,until_ts FROM journeys LIMIT 0")
        db.execute("SELECT code,payload,expires FROM rooms LIMIT 0")
    return {"protocol": RULES["protocol"], "stages": RULES["stages"], "version": SAVE_VERSION,
            "race_version": RULES["race_version"],
            "journeys": 1, "persistent_rooms": True, "build": BUILD}


@app.post("/api/v2/{action}")
def dispatch(action: str, data: dict, tasks: BackgroundTasks, authorization: str = Header(default="")):
    require(data.get("protocol") == RULES["protocol"], "version", 409)
    user = checked_user(account(authorization))
    uid = user["id"]
    limit((uid, "all"), 120)
    if action in ("upload", "download", "info"):
        result = cloud(uid, data if action == "upload" else None, action == "download", data.get("revision"))
        if action == "info":
            with mutex:
                # Cloud saves remain accessible even when this device predates the active room.
                result["room"] = room_action(uid, public_name(user), "status", data, tasks)
            result["stats"] = player_stats(uid)
        return result
    with mutex:
        result = {"room": room_action(uid, public_name(user), action, data, tasks)}
        if action in ("status", "leave") and not result["room"]:
            result["stats"] = player_stats(uid)
        return result
