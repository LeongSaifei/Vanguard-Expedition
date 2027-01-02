"""Run with python -m tools.online.verify_service. No account service or live database required."""
import json
import os
import subprocess
import sys
import random
import sqlite3
import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from threading import BoundedSemaphore, Event
from unittest.mock import call, patch

from fastapi import BackgroundTasks, HTTPException

from . import app as service
from . import install_release
from .backup import snapshot


class Release(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.source = self.base / "incoming"
        self.live = self.base / "game"
        self.live.mkdir()
        (self.live / "old").write_text("original")
        (self.base / "cloud.sqlite3").write_bytes(b"untouched")
        self.revision = "e" * 40
        for name in ("project.godot", ".godot/global_script_class_cache.cfg", "tools/online/app.py",
                     "tools/online/adjudicate.gd", "tools/online/backup.py"):
            path = self.source / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.touch()
        self.control = self.enterContext(patch.object(install_release, "control"))
        self.check_ready = install_release.wait_ready
        self.ready = self.enterContext(patch.object(install_release, "wait_ready"))

    def tearDown(self):
        self.assertEqual((self.base / "cloud.sqlite3").read_bytes(), b"untouched")
        self.assertFalse(list(self.base.glob(".release-*")))

    def test_switch_and_check_revision(self):
        install_release.install(self.base, self.source, self.revision)
        self.assertEqual((self.live / "SERVER_REVISION").read_text().strip(), self.revision)
        self.assertFalse((self.live / "old").exists())
        self.ready.assert_called_once_with(self.revision)
        self.assertEqual(self.control.call_args_list, [call("stop"), call("start")])

    def test_failed_health_check_restores_previous(self):
        self.ready.side_effect = [RuntimeError("wrong build"), None]
        with self.assertRaisesRegex(RuntimeError, "wrong build"):
            install_release.install(self.base, self.source, self.revision)
        self.assertEqual((self.live / "old").read_text(), "original")
        self.assertFalse((self.live / "SERVER_REVISION").exists())
        self.assertEqual(self.ready.call_args_list, [call(self.revision), call(None)])
        self.assertEqual(self.control.call_args_list, [call("stop"), call("start")] * 2)

    def test_wrong_build_never_reports_success(self):
        with patch.object(install_release.urllib.request, "urlopen") as request, \
                patch.object(install_release.time, "sleep"):
            response = request.return_value.__enter__.return_value
            response.read.return_value = b'{"protocol":1, "build":"old"}'
            with self.assertRaises(RuntimeError):
                self.check_ready(self.revision)
            self.check_ready("old")

    def test_incomplete_import_keeps_service_running(self):
        (self.source / ".godot/global_script_class_cache.cfg").unlink()
        with self.assertRaisesRegex(ValueError, "Missing release"):
            install_release.install(self.base, self.source, self.revision)
        self.control.assert_not_called()
        self.assertEqual((self.live / "old").read_text(), "original")


class Rooms(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        database = patch.object(service, "DATABASE", str(Path(tmp.name) / "test.sqlite3"))
        database.start()
        self.addCleanup(database.stop)
        service.initialize_database()
        service.rooms.clear()
        service.unsaved_results.clear()
        service.limits.clear()
        self.tasks = BackgroundTasks()
        self.code = ""

    def do(self, user, action, **fields):
        fields.setdefault("race_version", service.RULES["race_version"])
        return service.room_action(user, user, action, dict(code=self.code, **fields), self.tasks)

    def test_ready_checks_real_dependencies(self):
        with patch.object(service, "ENGINE", sys.executable):
            self.assertEqual(service.ready()["build"], service.BUILD)
            with patch.object(service, "DATABASE", service.DATABASE + ".missing"):
                with self.assertRaises(sqlite3.Error):
                    service.ready()
                self.assertFalse(Path(service.DATABASE).exists())
        with patch.object(service, "ENGINE", service.DATABASE + ".missing"):
            with self.assertRaises(HTTPException) as exc:
                service.ready()
            self.assertEqual(exc.exception.status_code, 503)

    def test_invalid_auth_reply(self):
        for data in [None, {}, {"user": None}, {"user": {"id": "", "username": "guest"}}]:
            with self.assertRaises(HTTPException) as exc:
                service.checked_user(data)
            self.assertEqual(exc.exception.status_code, 503)

    def test_recovery_isolates_corrupt_rooms(self):
        valid = self.do("a", "create", stage=17)
        with closing(service.connect()) as db, db:
            db.executemany("INSERT INTO rooms VALUES(?,?,?)",
                           [("bad", "{", 9999999999), ("empty", "{}", 9999999999)])
        with self.assertLogs(service.LOG, "WARNING"):
            service.recover_rooms()
        self.assertEqual(set(service.rooms), {valid["code"]})
        self.assertEqual(self.do("a", "status"), valid)

    def test_adjudication_releases_slot_and_retries_persistence(self):
        self.code = self.do("a", "create", stage=17)["code"]
        self.do("b", "join")
        room = service.rooms[self.code]
        room.update(phase="running", seed=31, heroes=["rogue", "knight", "mage", "ranger", "cleric"])
        service.persist_room(room)
        slots = BoundedSemaphore(1)
        with patch.object(service, "race_slots", slots), self.assertLogs(service.LOG, "WARNING"):
            self.assertTrue(slots.acquire(False))
            with patch.object(service, "worker", return_value={"scores": None}):
                service.adjudicate(room)
            self.assertEqual(room["phase"], "error")
            self.assertTrue(slots.acquire(False))
            room["phase"] = "running"
            with patch.object(service, "worker", return_value={"scores": [{"clear": True, "ticks": 17}] * 2}), \
                    patch.object(service, "persist_room", side_effect=sqlite3.OperationalError("busy")):
                service.adjudicate(room)
            self.assertTrue(slots.acquire(False))
            self.assertIn(self.code, service.unsaved_results)
            self.assertEqual(self.do("a", "status")["winner"], -1)
            self.assertNotIn(self.code, service.unsaved_results)
            service.recover_rooms()
            self.assertEqual(self.do("b", "status")["phase"], "done")

    def test_due_batch_passes_failed_rows(self):
        with closing(service.connect()) as db, db:
            for i in range(service.BATCH_SIZE + 1):
                service.store_progress(db, f"player-{i:03}", 1, 0, "{}", [], 0, 1000)
        last = f"player-{service.BATCH_SIZE:03}"
        def advance(row, _now):
            if row[0] != last:
                raise sqlite3.OperationalError("busy")
        with patch.object(service, "advance_one", side_effect=advance) as simulate, self.assertLogs(service.LOG, "WARNING"):
            cursor = service.advance_batch(Event(), None)
            self.assertIsNotNone(cursor)
            self.assertIsNone(service.advance_batch(Event(), cursor))
            self.assertEqual(simulate.call_args.args[0][0], last)

    def test_upload_preflight_and_commit_conflict(self):
        data = {"state": {"version": service.SAVE_VERSION}, "revision": 0}
        with patch.object(service, "worker", return_value={"valid": True}) as validate:
            service.cloud("a", data)
            with self.assertRaises(HTTPException) as exc:
                service.cloud("a", data)
            self.assertEqual(exc.exception.status_code, 409)
            self.assertEqual(validate.call_count, 1)
        def competing_writer(_payload):
            with closing(service.connect()) as db, db:
                service.store_progress(db, "a", 2, 100, "{}", [], 100, 0)
            return {"valid": True}
        with patch.object(service, "worker", side_effect=competing_writer):
            with self.assertRaises(HTTPException) as exc:
                service.cloud("a", dict(data, revision=1))
            self.assertEqual(exc.exception.status_code, 409)
            self.assertEqual(service.cloud("a")["revision"], 2)

    def test_bad_backup_cannot_replace_a_checked_copy(self):
        root = Path(service.DATABASE).parent
        snapshot(Path(service.DATABASE), root)
        backup, = root.glob("cloud-*.sqlite3")
        original = backup.read_bytes()
        with closing(service.connect()) as db, db:
            db.execute("INSERT INTO journeys VALUES('orphan',1,'[]',0,0)")
        with self.assertRaises(RuntimeError):
            snapshot(Path(service.DATABASE), root)
        self.assertEqual(backup.read_bytes(), original)

    def test_email(self):
        for invalid in ["legacy_user", "a@b", "a@b..com", "a@-b.org", "a b@foo.net", "a..b@foo.net",
                        "u@" + "b"*64 + ".net", "a@b@c.org", None]:
            with self.assertRaises(HTTPException):
                service.normalize_email(invalid)
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, CREDENTIALS_DIRECTORY=folder):
            (Path(folder) / "email-key").write_bytes(os.urandom(32))
            email = service.normalize_email("  Test+1@Example.ORG ")
            self.assertEqual(email, "test+1@example.org")
            name = service.email_handle(email)
            self.assertEqual(name, service.email_handle("test+1@example.org"))
            self.assertNotEqual(name, service.email_handle("test@example.org"))
            self.assertRegex(name, r"^e_[a-z2-7]{22}$")
            self.assertEqual(service.public_name({"id":"abcd123456", "username":name}), "P-ABCD1234")
            self.assertEqual(service.public_name({"username":"old_player"}), "old_player")

    def test_draft(self):
        rng = random.Random(31)
        sizes = set()
        seen = set()
        for _ in range(500):
            bans = rng.sample(list(service.JOBS), 2)
            ids = service.draft(bans, rng)
            self.assertFalse(set(ids).intersection(bans))
            self.assertEqual(len(set(ids)), 5)
            jobs = [service.JOBS[x] for x in ids]
            self.assertIn("cleric", jobs)
            self.assertIn("knight", jobs)
            sizes.add(len(set(jobs)))
            seen.update(ids)
        self.assertEqual(sizes, {4, 5})
        self.assertEqual(len(seen), 25)

    def test_race_pool(self):
        version = service.RULES["race_version"]
        self.assertEqual(list(service.BOARDS), [17, 19, 20, 21, 22, 24, 12, 15, 26, 33, 86, 96])
        for n in service.BOARDS:
            with self.subTest(stage=n):
                host = f"host{n}"
                room = self.do(host, "create", stage=n, race_version=version)
                self.code = room["code"]
                self.assertEqual(room["stage"], n)
                with self.assertRaises(HTTPException) as rejected:
                    self.do("old", "join", race_version=version - 1)
                self.assertEqual(rejected.exception.status_code, 409)
                joined = self.do(f"guest{n}", "join", race_version=version)
                self.assertEqual(joined["race_version"], version)
                self.assertEqual(joined["stage"], n)
        for old in (None, 1, 2):
            with self.assertRaises(HTTPException) as rejected:
                self.do("old", "create", stage=17, race_version=old)
            self.assertEqual(rejected.exception.detail, "version")
            self.assertEqual(self.do("host17", "status", race_version=old), {})
        with self.assertRaises(HTTPException):
            self.do("unknown", "create", stage=99, race_version=version)

    def test_retired_room_is_not_rescored(self):
        self.code = self.do("a", "create", stage=17)["code"]
        self.do("b", "join")
        room = service.rooms[self.code]
        room.update(race_version=2, phase="running", seed=31, heroes=["rogue","mage","ranger","knight","cleric"])
        service.persist_room(room)
        with patch.object(service, "Thread") as thread:
            service.recover_rooms()
            thread.assert_not_called()
        self.assertEqual(self.do("a", "status"), {})
        self.assertEqual(self.do("a", "create", stage=17)["phase"], "wait")

    def test_two_seats(self):
        self.code = self.do("a", "create", stage=17)["code"]
        with self.assertRaises(HTTPException):
            self.do("a", "join")
        self.do("b", "join")
        with self.assertRaises(HTTPException):
            self.do("c", "join")
        with self.assertRaises(HTTPException):
            self.do("b", "ban", hero="rogue")
        self.do("a", "ban", hero="rogue")
        with self.assertRaises(HTTPException):
            self.do("b", "ban", hero="rogue")
        ready = self.do("b", "ban", hero="ranger")
        self.assertEqual(ready["heroes"], self.do("a", "status")["heroes"])
        gear = {"weapon": list(range(5)), "armor": list(range(5)), "trinket": [4,1,2,3,0]}
        plan = {"cells": [[2,3],[2,4],[0,3],[0,4],[1,2]], "gear": gear}
        with self.assertRaises(HTTPException):
            self.do("a", "lock", plan={**plan, "talent_ranks": {"mage.force0": 3}})
        with self.assertRaises(HTTPException):
            self.do("a", "lock", plan=dict(plan, gear=dict(gear, armor=[0]*5)))
        with self.assertRaises(HTTPException):
            self.do("a", "lock", plan=dict(plan, cells=[[1,1]]*5))
        self.do("a", "lock", plan=plan)
        service.rooms.clear()
        service.recover_rooms()
        self.assertEqual(self.do("a", "status")["mine"], plan)
        with self.assertRaises(HTTPException):
            self.do("a", "lock", plan=plan)
        other = self.do("b", "status")
        for field in ("mine", "plans", "seed", "scores"):
            self.assertNotIn(field, other)
        both = self.do("b", "lock", plan=plan, ticks=1)
        self.assertEqual(both["phase"], "running")
        self.assertEqual(both["plans"], [plan, plan])
        service.race_slots.release()  # the pending task was lost with the old process
        with patch.object(service, "worker", return_value={"scores": [{"clear":True,"ticks":99}]*2}), \
                patch.object(service, "Thread") as thread:
            service.recover_rooms()
            thread.return_value.start.assert_called_once()
            thread.call_args.kwargs["target"](*thread.call_args.kwargs["args"])
        service.recover_rooms()
        self.assertEqual(self.do("b", "status")["winner"], -1)
        # Keep the room alive for rematch: re-plan with same heroes on a new map, then re-ban.
        same_heroes = self.do("a", "status")["heroes"]
        offer = self.do("a", "rematch", mode="plan", stage=20, round=1)
        self.assertEqual(offer["phase"], "done")
        service.recover_rooms()
        self.assertEqual(self.do("b", "status")["offer"], offer["offer"])
        with self.assertRaises(HTTPException):
            self.do("a", "rematch", mode="plan", stage=20, round=1, accept=True)
        with self.assertRaises(HTTPException):
            self.do("b", "rematch", mode="ban", stage=20, round=1, accept=True)
        self.assertEqual(service.player_stats("a")[str(offer["stage"])]["games"], 1)
        replan = self.do("b", "rematch", mode="plan", stage=20, round=1, accept=True)
        self.assertEqual(replan["phase"], "plan")
        self.assertEqual(replan["stage"], 20)
        self.assertEqual(replan["round"], 2)
        self.assertEqual(replan["heroes"], same_heroes)
        self.assertEqual(replan["locked"], [False, False])
        service.rooms[self.code]["phase"] = "done"
        service.rooms[self.code]["winner"] = 0
        service.rooms[self.code]["scores"] = [{"clear": True, "ticks": 90}, {"clear": True, "ticks": 100}]
        self.do("b", "rematch", mode="ban", stage=24, round=2)
        reban = self.do("a", "rematch", mode="ban", stage=24, round=2, accept=True)
        self.assertEqual(service.player_stats("a")["20"]["best"], 90)
        self.assertEqual(service.player_stats("b")["20"]["recent"][0], "loss")
        self.assertEqual(reban["phase"], "ban")
        self.assertEqual(reban["stage"], 24)
        self.assertEqual(reban["round"], 3)
        self.assertEqual(reban["bans"], [])
        self.assertEqual(reban["heroes"], [])
        service.rooms[self.code]["phase"] = "done"
        service.rooms[self.code]["seed"] = 123
        service.rooms[self.code]["winner"] = -1
        service.rooms[self.code]["scores"] = [{"clear": True, "ticks": 99}] * 2
        self.do("a", "leave")
        remaining = self.do("b", "status")
        self.assertEqual(remaining["winner"], -1)
        self.assertEqual(remaining["present"], [False, True])
        with self.assertRaises(HTTPException) as exc:
            self.do("b", "rematch", mode="ban", stage=17)
        self.assertEqual(exc.exception.status_code, 409)
        self.do("b", "leave")
        service.recover_rooms()
        self.assertFalse(service.rooms)

    def test_room_expiry(self):
        self.code = self.do("a", "create", stage=17)["code"]
        with patch.object(service.time, "time", return_value=service.rooms[self.code]["expires"]):
            service.recover_rooms()
            self.assertFalse(service.rooms)

    def test_format_and_stale_clients(self):
        latest = service.SAVE_VERSION
        with patch.object(service, "worker", return_value={"valid": True}) as validate:
            for invalid in (True, None, str(latest), latest + 1):
                with self.assertRaises(HTTPException):
                    service.cloud("invalid", {"revision": 0, "state": {"version": invalid}})
            validate.assert_not_called()
            state = {"version": 19, "five_class": {}, "last_seen": 123}
            upload = {"state": state, "revision": 0, "away": True, "runs": [{"team": 0}, {"team": 1}]}
            first = service.cloud("a", upload)
            self.assertTrue(first["away"])
            self.assertEqual(service.due_jobs(first["stamp"] + 600), [])
            saved = service.cloud("a", with_state=True, expected=1)
            self.assertEqual(saved["state"], state)
            self.assertNotIn("source_revision", saved)
            self.assertFalse(saved["away"])
            self.assertEqual(saved["runs"], [{"team": 0}])
            validate.assert_called_once_with({"state": state, "runs": saved["runs"]})
            service.cloud("a", {"revision": 1, "state": {"version": latest}})
            with self.assertRaises(HTTPException) as exc:
                service.cloud("a", dict(upload, revision=2))
            self.assertEqual(exc.exception.detail, "version")
            self.assertEqual(service.cloud("a")["revision"], 2)

    @unittest.skipUnless(os.environ.get("GODOT_BIN"), "deployment checks run with the game engine")
    def test_active_battle_round_trip(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "sample.json"
            env = dict(os.environ, HOME=temp, XDG_DATA_HOME=temp, APPDATA=temp, LOCALAPPDATA=temp,
                       DUELIST_BATTLE_CORE="v2")
            subprocess.run([service.ENGINE, "--headless", "--path", str(service.ROOT),
                            "--log-file", str(path.with_suffix(".log")), "--script",
                            "res://tools/online/cloud_sample.gd", "--", str(path)],
                           timeout=75, check=True, capture_output=True, env=env)
            payload = json.loads(path.read_text("utf-8"))
        self.assertEqual(payload["state"]["version"], service.SAVE_VERSION)
        first = service.cloud("probe", dict(payload, revision=0, away=True))
        self.assertTrue(first["away"])
        with patch.object(service.time, "time", return_value=first["stamp"] + 2):
            saved = service.cloud("probe", with_state=True, expected=1)
        self.assertEqual(saved["source_revision"], 1)
        self.assertEqual(saved["state"]["version"], service.SAVE_VERSION)
        self.assertEqual(saved["state"]["last_seen"], first["stamp"] + 2)
        self.assertEqual(len(saved["runs"]), 1)
        self.assertGreater(saved["runs"][0]["cursor"]["frames"], payload["runs"][0]["cursor"]["frames"])
        self.assertEqual(service.cloud("probe", with_state=True)["state"], saved["state"])

    def test_away(self):
        def simulate(body):
            progress = body["state"]
            if "start" in body:
                progress["ticks"] += body["income_end"] - body["start"]
            return dict(valid=True, state=progress, runs=body["runs"])

        state = {"version": service.SAVE_VERSION, "five_class": {}, "ticks": 0}
        with patch.object(service, "worker", side_effect=simulate), patch.object(service.time, "time") as now:
            now.return_value = 100
            service.cloud("a", {"revision": 0, "state": state, "runs": [{}], "away": True})
            self.assertEqual(service.due_jobs(159), [])
            job, = service.due_jobs(160)
            self.assertTrue(service.advance_one(job, 160))
            self.assertFalse(service.advance_one(job, 160))
            now.return_value = 225
            delayed, = service.due_jobs(225)
            with self.assertRaises(HTTPException):
                service.cloud("a", with_state=True, expected=0)
            claimed = service.cloud("a", with_state=True, expected=1)
            self.assertEqual(claimed["state"]["ticks"], 125)
            self.assertFalse(service.advance_one(delayed, 225))
            self.assertEqual(service.due_jobs(400), [])
            self.assertEqual(service.cloud("a")["revision"], 2)
            service.cloud("b", {"revision": 0, "state": state, "away": True})
            now.return_value += 50000
            held = service.cloud("b", with_state=True, expected=1)
            self.assertEqual(held["state"]["ticks"], 50000)
            self.assertEqual(held["state"]["last_seen"], now.return_value)
            self.assertEqual(service.cloud("b", with_state=True)["state"], held["state"])
            service.cloud("c", {"revision": 0, "state": state, "away": True})
            now.return_value += 10 * 86400
            capped = service.cloud("c", with_state=True, expected=1)
            self.assertEqual(capped["state"]["ticks"], 7 * 86400)

    def test_scoring(self):
        quick, slow, lost = {"clear":True,"ticks":32}, {"clear":True,"ticks":33}, {"clear":False,"ticks":2}
        for a, b, result in [(quick,slow,0),(slow,quick,1),(lost,slow,1),(quick,lost,0),(lost,lost,-2),(quick,quick,-1)]:
            self.assertEqual(service.decide([a,b]), result)

    def test_cloud(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(service, "DATABASE", Path(temp) / "test.db"), \
                patch.object(service, "worker", return_value={"valid":True}):
            service.initialize_database()
            state = {"version":service.SAVE_VERSION}
            data = {"revision":0, "state":state}
            self.assertEqual(service.cloud("a",data)["revision"], 1)
            with self.assertRaises(HTTPException) as exc:
                service.cloud("a",data)
            self.assertEqual(exc.exception.status_code, 409)
            self.assertEqual(service.cloud("a",with_state=True)["state"], state)
            self.assertEqual(service.cloud("b")["revision"], 0)
            with self.assertRaises(HTTPException):
                service.cloud("b",{"revision":0, "state":{"version":6}})
            for revision in range(1, 5):
                service.cloud("a", {"revision":revision, "state":state})
            folder = Path(temp) / "backups"
            folder.mkdir()
            for day in range(1, 8):
                (folder / f"cloud-2000-01-{day:02}.sqlite3").touch()
            snapshot(service.DATABASE, folder)
            snapshot(service.DATABASE, folder)
            copies = sorted(folder.glob("cloud-*.sqlite3"))
            self.assertEqual(len(copies), 7)
            with closing(sqlite3.connect(copies[-1])) as copy:
                self.assertEqual(copy.execute("SELECT MAX(rev) FROM saves").fetchone(), (5,))


if __name__ == "__main__":
    unittest.main()
