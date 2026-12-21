#!/usr/bin/env python3
"""Run the local content editor for this checkout with Python 3.9+."""

import argparse
import errno
import json
import os
import shutil
import subprocess
import tempfile
from time import monotonic
import webbrowser
from contextlib import closing
from http.client import HTTPConnection, HTTPException
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlsplit

import base64
import stages
import people
import editorial
import ai_tasks
import publication
from catalog import Catalog, Conflict

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


class EditorSessions:
    STARTUP_GRACE = 120
    CLOSE_GRACE = 12
    HEARTBEAT_TIMEOUT = 180

    def __init__(self):
        self.tabs = {}
        self.idle_at = monotonic() + self.STARTUP_GRACE

    def update(self, tab, active):
        if not isinstance(tab, str) or len(tab) != 36 or not isinstance(active, bool):
            raise ValueError("无效的编辑器标签页状态")
        now = monotonic()
        if active:
            self.tabs[tab] = now + self.HEARTBEAT_TIMEOUT
        elif self.tabs.pop(tab, None) is not None:
            self.idle_at = now + self.CLOSE_GRACE

    def expired(self):
        now = monotonic()
        self.tabs = {tab: deadline for tab, deadline in self.tabs.items() if deadline > now}
        return not self.tabs and now >= self.idle_at


class Editor(BaseHTTPRequestHandler):
    def reply(self, status, data, mime="application/json"):
        if mime == "application/json":
            data = json.dumps(data, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'; object-src 'none'",
        )
        self.end_headers()
        self.wfile.write(data)

    def local(self):
        port = self.server.server_port
        return self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}")

    def do_GET(self):
        if not self.local():
            return self.reply(403, {"error": "仅允许本地访问"})
        address = urlsplit(self.path)
        path = address.path
        if path == "/favicon.ico":
            return self.reply(204, b"", "image/x-icon")
        if path == "/api/ai-tasks":
            return self.reply(200, list(ai_tasks.pending(self.server.store).values()))
        if path == "/api/catalog":
            module = parse_qs(address.query).get("module", [None])[0]
            try:
                return self.reply(200, self.server.store.index(module))
            except (KeyError, ValueError, OSError) as exc:
                return self.reply(422, {"error": str(exc)})
        if path.startswith(("/icon-image/", "/resource-icon/")):
            id = unquote(path.removeprefix("/icon-image/")) if path.startswith("/icon-image/") else "resources/" + path.removeprefix("/resource-icon/")
            self.server.store.refresh_icons()
            image = self.server.store.icon_directory.get(id, {}).get("image")
            if not image:
                return self.reply(404, {"error": "未知图标"})
            root = self.server.store.root / "assets/icons"
            file = (root / image).resolve()
            if root.resolve() not in file.parents or not file.is_file():
                return self.reply(404, {"error": "图标文件不存在"})
            return self.reply(200, file.read_bytes(), "image/svg+xml" if file.suffix == ".svg" else "image/png")
        assets = {
            "/": (HERE / "index.html", "text/html; charset=utf-8"),
            "/handoff.js": (HERE / "handoff.js", "text/javascript"),
            "/people.js": (HERE / "people.js", "text/javascript"),
            "/stages.js": (HERE / "stages.js", "text/javascript"),
            "/progression.js": (HERE / "progression.js", "text/javascript"),
            "/editor.js": (HERE / "editor.js", "text/javascript"),
            "/dom.js": (HERE / "dom.js", "text/javascript"),
            "/editor.css": (HERE / "editor.css", "text/css"),
            "/bootstrap.css": (HERE / "vendor/bootstrap-5.3.8.min.css", "text/css"),
        }
        if path not in assets:
            return self.reply(404, {"error": "未知地址"})
        file, mime = assets[path]
        self.reply(200, file.read_bytes(), mime)

    def do_POST(self):
        if (
            not self.local()
            or self.headers.get("Origin", "http://" + self.headers["Host"])
            != "http://" + self.headers["Host"]
            or self.headers.get("X-Content-Editor") != "1"
            or self.headers.get_content_type() != "application/json"
        ):
            return self.reply(403, {"error": "请求来源无效"})
        try:
            length = int(self.headers.get("Content-Length", "0"))
            limit = 512000 if self.path in ("/api/save", "/api/preview") else 100000
            if not 0 < length <= limit:
                raise ValueError("请求大小无效")
            req = json.loads(self.rfile.read(length))
            if self.path == "/api/editor-session":
                self.server.sessions.update(req["id"], req["active"])
                return self.reply(200, {})
            store = self.server.store
            if self.path == "/api/ai-save":
                return self.reply(200, ai_tasks.save(store, req))
            if self.path == "/api/actor-clip":
                return self.reply(200, people.clip(store, req["key"], req["action"]))
            if self.path == "/api/references":
                return self.reply(
                    200, {"references": store.references(req["module"], req["key"])}
                )
            if self.path == "/api/stage-art":
                _, data = stages.prepare(store, req)
                image = stages.engine(store.root, req["key"], data, render=True)
                return self.reply(
                    200,
                    {
                        "image": "data:image/png;base64,"
                        + base64.b64encode(image).decode()
                    },
                )
            if self.path == "/api/verify" and req.get("module") in editorial.MODULES:
                return self.reply(
                    200, {"message": editorial.verify(store, req["module"], req["key"])}
                )
            if self.path == "/api/verify" and req.get("module") in people.MODULES:
                return self.reply(
                    200, {"message": people.verify(store, req["module"], req["key"])}
                )
            if self.path == "/api/verify" and req.get("module") == "stages":
                _, data = stages.prepare(store, req)
                return self.reply(
                    200, {"message": stages.engine(store.root, req["key"], data)}
                )
            if self.path == "/api/verify":
                if not any(row["key"] == req["key"] for row in store.index("items")["records"]):
                    raise ValueError("请先保存物品")
                godot = (
                    os.environ.get("GODOT_BIN")
                    or shutil.which("godot")
                    or "/Applications/Godot.app/Contents/MacOS/Godot"
                )
                with tempfile.TemporaryDirectory(prefix="expedition-editor-") as tmp:
                    proc = subprocess.run(
                        [
                            godot,
                            "--headless",
                            "--path",
                            str(store.root),
                            "--script",
                            "res://tools/content_editor/verify_item.gd",
                            "--",
                            req["key"],
                            (Path(tmp) / "content-editor-check.json").as_posix(),
                        ],
                        capture_output=True,
                        encoding="utf-8",
                        errors="replace",
                        timeout=90,
                    )
                ok = (
                    proc.returncode == 0
                    and "ITEM_VERIFIED" in proc.stdout
                    and "SCRIPT ERROR" not in proc.stderr
                )
                return self.reply(
                    200 if ok else 422,
                    {
                        "message" if ok else "error": proc.stdout
                        + ("" if ok else proc.stderr[-3000:])
                    },
                )
            if self.path not in ("/api/preview", "/api/save"):
                return self.reply(404, {"error": "未知地址"})
            raw, changes, diff = publication.prepare(store, req)
            if self.path == "/api/save":
                store.commit(raw, changes)
            self.reply(200, {"diff": diff, "files": list(changes)})
        except Conflict as exc:
            self.reply(409, {"error": str(exc)})
        except (
            ValueError,
            KeyError,
            TypeError,
            IndexError,
            OSError,
            subprocess.TimeoutExpired,
        ) as exc:
            self.reply(422, {"error": str(exc)})


def serves_this_workspace(port):
    try:
        with closing(HTTPConnection("127.0.0.1", port, timeout=2)) as client:
            client.request("GET", "/api/catalog?module=items")
            response = client.getresponse()
            if response.status != 200:
                return False
            catalog = json.loads(response.read(1_000_000))
            return isinstance(catalog, dict) and catalog.get("workspace") == str(ROOT)
    except (OSError, HTTPException, ValueError):
        return False


def open_editor(port, no_browser):
    url = f"http://127.0.0.1:{port}/"
    print(url, flush=True)
    if not no_browser:
        webbrowser.open(url)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--no-browser", action="store_true")
    args = parser.parse_args()
    try:
        server = HTTPServer(("127.0.0.1", args.port), Editor)
    except OSError as exc:
        port_in_use = exc.errno == errno.EADDRINUSE or getattr(exc, "winerror", 0) == 10048
        if port_in_use and serves_this_workspace(args.port):
            print("当前工作树的内容编辑器已在运行。")
            open_editor(args.port, args.no_browser)
            return
        parser.exit(1, f"无法使用端口 {args.port}，可用 --port 选择其他端口。{exc}\n")
    with server:
        # One writer per worktree, including servers launched on another port.
        folder = ROOT / ".local/content-editor"
        folder.mkdir(parents=True, exist_ok=True)
        with (folder / "editor.lock").open("a+b") as lock:
            try:
                if os.name == "nt":
                    import msvcrt

                    lock.seek(0)
                    msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl

                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError:
                parser.exit(1, "当前工作树已有编辑器在运行，请先关闭旧的启动窗口。\n")
            server.store = Catalog(ROOT)
            server.sessions = EditorSessions()
            server.timeout = 1
            open_editor(server.server_port, args.no_browser)
            try:
                while not server.sessions.expired():
                    server.handle_request()
            except KeyboardInterrupt:
                pass
            print("内容编辑器已关闭。")


if __name__ == "__main__":
    main()
