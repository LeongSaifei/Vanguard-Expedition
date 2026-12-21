"""File-backed editing modules. Clients select records, never filesystem paths."""

import base64
import stages
import progression
import people
import editorial
import difflib
import hashlib
import json
import os
import re
import tempfile
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from check_glossary import COPY_CORNER_QUOTES_RE, strip_allowed
from copy_terms import read_terms, resolve, supports_copy, DESCRIPTION_FIELDS

SHOP = "data/bag_shop.json"
ICON_DIRECTORY = "assets/icons/_generated/directory.json"
ITEM_FILES = (SHOP,)
EDITOR_MODULES = {"items", "terms", "copy", "stages", *people.MODULES, *editorial.MODULES}
FIELD_NAMES = (
    "id",
    "name",
    "desc",
    "short",
    "use_label",
    "use_kind",
    "icon_id",
    "rarity",
    "camp",
    "buy_base",
    "sell_base",
    "staple",
    "codex_source",
    "codex_short",
    "codex_jump",
)
ITEM_EFFECTS = "data/item_effects.json"
INTERFACE_COPY = "data/copy/interface.json"
RARITY_KEYS = {
    "common": "item_icons.rarity_label_4",
    "uncommon": "item_icons.rarity_label",
    "rare": "item_icons.rarity_label_2",
    "epic": "item_icons.rarity_label_3",
}
ITEM_JUMPS = ("shop", "expedition", "bag", "forge")
FORMAT = re.compile(
    r"%%|%[-+0-9.*]*[sdifxXc]|\{[a-zA-Z_]\w*\}|\[/?(?:img|color|b|i)(?:=[^\]]+)?\]"
)
BOND_NUMBER = r"(?:\d+(?:\.\d+)?|%[dfs]|\{\w+\})"
HIDDEN_BOND = re.compile(
    rf"情谊(?:值|点数)?\s*(?:为|是|达到|[：:×x+＋−-]|增加|减少|扣除|提升|上限|下限)?\s*{BOND_NUMBER}"
    rf"|(?:增加|减少|扣除|提升|获得)\s*{BOND_NUMBER}\s*点?情谊"
    rf"|{BOND_NUMBER}\s*点情谊"
)


class Conflict(ValueError):
    pass


def walk(value, path=()):
    if isinstance(value, dict):
        for key, child in value.items():
            yield from walk(child, (*path, key))
    elif isinstance(value, list):
        for index, child in enumerate(value):
            yield from walk(child, (*path, index))
    elif isinstance(value, str) and re.search(
        r"[\u3400-\u9fff]|%[sd]|\{\w+\}|\[\[(?:term|icon):", value
    ):
        yield path, value


def atomic(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temp = Path(output.name)
        try:
            output.write(content)
            output.flush()
            os.fsync(output.fileno())
            if path.exists():
                temp.chmod(path.stat().st_mode & 0o777)
        except BaseException:
            temp.unlink(missing_ok=True)
            raise
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


class Catalog:
    def __init__(self, root):
        self.root = root
        self.cache_dir = root / ".local/content-editor"
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self.journal = self.cache_dir / "pending.json"
        self._icon_version = None
        self.refresh_icons()
        self.recover()

    def refresh_icons(self):
        path = self.root / ICON_DIRECTORY
        stat = path.stat()
        version = (stat.st_ino, stat.st_size, stat.st_mtime_ns)
        if version != self._icon_version:
            self.icon_directory = json.loads(path.read_text(encoding="utf-8"))
            self.icons = {key: entry for key, entry in self.icon_directory.items() if key.startswith("items/")}
            self._icon_version = version

    def recover(self):
        if self.journal.exists():
            entries = json.loads(self.journal.read_text(encoding="utf-8"))
            for file, (before, after) in entries.items():
                if isinstance(before, dict):
                    before, after = (
                        base64.b64decode(before["base64"]),
                        base64.b64decode(after["base64"]),
                    )
                else:
                    before, after = before.encode(), after.encode()
                if (self.root / file).read_bytes() == after:
                    atomic(self.root / file, before)
            self.journal.unlink()

    def copy_files(self):
        return {
            p.relative_to(self.root).as_posix()
            for p in (self.root / "data/copy").rglob("*.json")
        }

    def read(self, files):
        return {file: (self.root / file).read_bytes() for file in files}

    def revision(self, raw):
        h = hashlib.sha256()
        for name, content in sorted(raw.items()):
            h.update(name.encode() + b"\0" + content + b"\0")
        return h.hexdigest()

    def index(self, module=None):
        if module == "progression":
            return progression.index(self)
        if module is not None and module not in EDITOR_MODULES:
            raise ValueError("未知内容模块")
        self.refresh_icons()
        records = []
        copy_terms = read_terms(self.root)
        result = {
            "records": records,
            "copy_terms": {key: value for key, value in copy_terms.items() if not key.startswith("@icon/")},
            "copy_icons": {
                key: {field: entry[field] for field in ("region", "sheet") if field in entry}
                for key, entry in self.icon_directory.items() if entry.get("image") and entry.get("sizes")
            },
            "icons": self.icons,
            "workspace": str(self.root),
        }

        def includes(*modules):
            return module is None or module in modules

        def display(text):
            try:
                return resolve(text, copy_terms)
            except ValueError:
                return text

        if includes("items", "terms", "copy"):
            raw = self.read(ITEM_FILES)
            shop = json.loads(raw[SHOP])
            shop_revision = self.revision(raw)
            if includes("items"):
                effect_raw = self.read([ITEM_EFFECTS])
                effect_revision = self.revision(effect_raw)
                item_revision = self.revision({**raw, **effect_raw})
                effects = json.loads(effect_raw[ITEM_EFFECTS])
                copy = json.loads((self.root / INTERFACE_COPY).read_text(encoding="utf-8"))
                result.update(item_revision=item_revision, item_schema={
                    "rarities": {key: display(copy[label]) for key, label in RARITY_KEYS.items()},
                    "jumps": {key: copy_terms[f"PAGE_NAMES/{key}"] for key in ITEM_JUMPS},
                    "effects": {key: spec["label"] for key, spec in effects.items() if spec["authorable"]},
                    "specs": effects,
                    "quantity_rules": {key: shop["rules"][key] for key in {
                        value for spec in effects.values() for field, value in spec.get("quantity", {}).items()
                        if field.endswith("_rule")
                    }},
                })
            for row in shop["items"]:
                key = row["id"]
                if includes("items"):
                    value = {field: row[field] for field in FIELD_NAMES if field in row}
                    value["effect_args"] = row.get("effect_args", {})
                    value["icon_id"] = self.item_icon_id(row.get("icon_id", key))
                    records.append(dict(module="items", key=key, title=row["name"], group=row["category"],
                                        revision=item_revision, contract_revision=effect_revision, value=value, files=(*ITEM_FILES, ITEM_EFFECTS)))
                if includes("terms"):
                    records.append(dict(module="terms", key=key, title=row["name"], group="物品正式名",
                                        revision=shop_revision, value={"text": row["name"]}, files=[SHOP]))
                if includes("copy"):
                    records.append(dict(module="copy", key=json.dumps([SHOP, key], ensure_ascii=False),
                                        title=display(row["desc"]), group="item_descs",
                                        revision=shop_revision, value={"text": row["desc"]}, files=[SHOP]))

        if includes("copy"):
            for file in sorted(self.copy_files()):
                source = self.read([file])
                version = self.revision(source)
                group = file.removeprefix("data/copy/").removesuffix(".json")
                for path, text in walk(json.loads(source[file])):
                    records.append(dict(
                        module="copy", key=json.dumps([file, *path], ensure_ascii=False),
                        title=display(text), group=group, revision=version,
                        value={"text": text}, files=[file],
                    ))
        if includes("stages"):
            stage_rows, result["stage_schema"] = stages.index(self)
            records.extend(stage_rows)
        if includes("achievements"):
            raw = self.read([editorial.BALANCE, editorial.METRICS])
            data = json.loads(raw[editorial.BALANCE])
            result["achievement_schema"] = {
                "revision": self.revision(raw),
                "conditions": {
                    key: spec["label"] for key, spec in json.loads(raw[editorial.METRICS]).items() if spec["authorable"]
                },
                "groups": {row["id"]: row["name"] for row in data["achievement_stages"]},
            }
        if includes(*editorial.MODULES):
            for row in editorial.index(self):
                if includes(row["module"]):
                    row["copy_fields"] = [
                        label for label, (file, path) in row["fields"].items()
                        if supports_copy(file, path)
                    ]
                    records.append(row)
        if includes("codex", *people.MODULES):
            actors, result["people_schema"] = people.index(self)
            if includes("codex"):
                volumes = {"humans": "人物卷", "monsters": "魔物卷", "neighbors": "邻里卷"}
                records.extend(
                    {**actor, "module": "codex", "group": volumes[actor["module"]], "target": actor["module"]}
                    for actor in actors
                )
            records.extend(actor for actor in actors if includes(actor["module"]))
        if includes("codex"):
            raw = self.read(ITEM_FILES)
            records.extend(
                dict(module="codex", key=row["id"], title=row["name"], group="物品卷",
                     revision=self.revision(raw), value=row, files=ITEM_FILES, target="items")
                for row in json.loads(raw[SHOP])["items"]
            )
        return result

    def proposal(self, req):
        self.refresh_icons()
        module, key, value = req["module"], req["key"], req["value"]
        if not isinstance(value, dict) or not isinstance(key, str):
            raise ValueError("条目格式无效")
        if module == "progression":
            return progression.prepare(self, req)
        if module in editorial.MODULES:
            return editorial.prepare(self, req)
        if module in people.MODULES:
            return people.prepare(self, req)
        if module == "stages":
            raw, data = stages.prepare(self, req)
            stages.engine(self.root, key, data)
            return self.diff(raw, data)
        if module == "copy":
            file, *parts = json.loads(key)
            if file not in self.copy_files() | {SHOP} or not parts:
                raise ValueError("未知文案")
            files = [file]
        elif module in ("items", "terms"):
            files = ITEM_FILES + (ITEM_EFFECTS,) if module == "items" else ITEM_FILES
        else:
            raise ValueError("未知模块")
        raw = self.read(files)
        if self.revision(raw) != req["revision"]:
            raise Conflict("源文件已变更，请重新载入条目后再编辑。")
        data = {k: json.loads(v) for k, v in raw.items()}
        if module == "copy":
            target = data[file]
            if file == SHOP:
                if len(parts) != 1:
                    raise ValueError("未知物品说明")
                target = next((row for row in target["items"] if row["id"] == parts[0]), {})
                parts = ["desc"]
            else:
                if tuple(parts) not in dict(walk(target)):
                    raise ValueError("未知或不可编辑的文字字段")
                for part in parts[:-1]:
                    target = target[part]
            old = target[parts[-1]]
            new = self.text(value["text"], allow_terms=True)
            if not isinstance(old, str) or not self.same_format(old, new):
                raise ValueError("请保留命名参数、格式标记以及位置参数的顺序。")
            target[parts[-1]] = new
        else:
            rows = data[SHOP]["items"]
            names = {row["id"]: row["name"] for row in rows}
            row = next((r for r in rows if r["id"] == key), None)
            if module == "terms" and key not in names:
                raise ValueError("未知物品术语")
            name = self.text(value["text"] if module == "terms" else value["name"])
            if name != name.strip() or len(name.splitlines()) != 1 or any(
                k != key and v == name for k, v in names.items()
            ):
                raise ValueError("物品名称须为唯一的单行名称。")
            if module == "items":
                creating = req.get("create") is True
                if creating:
                    if (
                        row is not None
                        or key.startswith(("ks_", "ins_", "oil_"))
                    ):
                        raise ValueError("物品 ID 已被占用。")
                    if not re.fullmatch(r"[a-z][a-z0-9_]{1,63}", key):
                        raise ValueError("ID 需为 2–64 位小写英文、数字或下划线。")
                    row = dict(
                        id=key,
                        category="supplies",
                        codex_order=max(r["codex_order"] for r in rows) + 1,
                    )
                    rows.append(row)
                if row is None or value.get("id") != key:
                    raise ValueError("已发布物品的 ID 不可修改。")
                self.update_item(row, value, data[ITEM_EFFECTS], creating)
                row["desc"] = self.text(value["desc"], allow_terms=True)
                params = set(re.findall(r"\{([a-zA-Z_]\w*)\}", row["desc"]))
                spec = data[ITEM_EFFECTS][row["use_kind"]]
                arguments = value.get("effect_args", {})
                if not isinstance(arguments, dict):
                    raise ValueError("效果参数格式无效")
                limits = spec.get("arguments", {})
                for name, amount in arguments.items():
                    if name not in limits or type(amount) is not int or not limits[name]["min"] <= amount <= limits[name]["max"]:
                        raise ValueError("效果参数取值无效：" + name)
                if arguments:
                    row["effect_args"] = arguments
                else:
                    row.pop("effect_args", None)
                supported = set(spec["variables"])
                if params - supported:
                    raise ValueError("说明包含当前效果无法提供的参数：" + "、".join(sorted(params - supported)))
            row["name"] = name
        return self.diff(raw, data)

    @staticmethod
    def diff(raw, data):
        changed = {}
        for file in raw:
            if data[file] != json.loads(raw[file]):
                indent = "\t" if b"\n\t" in raw[file] else 2
                changed[file] = (
                    json.dumps(data[file], ensure_ascii=False, indent=indent) + "\n"
                )
        diff = "".join(
            line
            for f, new in changed.items()
            for line in difflib.unified_diff(
                raw[f].decode().splitlines(True), new.splitlines(True), f, f
            )
        )
        return raw, changed, diff

    @staticmethod
    def same_format(before, after):
        def signature(text):
            tokens = FORMAT.findall(text)
            return (
                [t for t in tokens if not t.startswith("{")],
                Counter(t for t in tokens if t.startswith("{")),
            )

        return signature(before) == signature(after)

    def text(self, value, *, allow_terms=False):
        if (
            not isinstance(value, str)
            or not value.strip()
            or len(value) > 12000
            or "\0" in value
        ):
            raise ValueError("请输入有效文字。")
        visible = value
        if "[[term:" in value or "[[icon:" in value or "[[level:" in value:
            if not allow_terms:
                raise ValueError("此字段使用正式名或原文，请在文案模板中插入术语引用。")
            visible = resolve(value, read_terms(self.root))
        if COPY_CORNER_QUOTES_RE.search(visible):
            raise ValueError("游戏文案请用中文双引号“”及内层单引号‘’。")
        if HIDDEN_BOND.search(visible):
            raise ValueError("玩家可见文字不能透露情谊点数或增减量。")
        glossary = json.loads((self.root / people.GLOSSARY).read_bytes())
        for term, replacement in glossary["RETIRED_TERMS"].items():
            if term in strip_allowed(visible, term):
                raise ValueError(f"请将“{term}”改用“{replacement}”。")
        return value

    def references(self, module, key):
        if module in people.MODULES:
            needle = json.dumps(key, ensure_ascii=False)
            paths = [
                self.root / p for p in people.SOURCES[module]
            ]
        elif module in editorial.MODULES:
            row = next(
                (
                    r
                    for r in editorial.index(self)
                    if r["module"] == module and r["key"] == key
                ),
                None,
            )
            if row is None:
                raise ValueError("未知条目")
            needle = json.dumps(key.rsplit("/", 1)[-1], ensure_ascii=False)
            paths = [self.root / p for p in row["files"]]
        elif module == "stages":
            if key not in stages.ids(
                json.loads((self.root / stages.CAMPAIGN).read_bytes())
            ):
                raise ValueError("未知关卡")
            needle = json.dumps(key)
            paths = [self.root / p for p in (*stages.FILES, stages.stage_path(key))]
        elif module in ("items", "terms"):
            names = {row["id"] for row in json.loads((self.root / SHOP).read_bytes())["items"]}
            if key not in names:
                raise ValueError("未知物品")
            needle = json.dumps(key, ensure_ascii=False)
            paths = [self.root / SHOP]
        elif module == "copy":
            file, *parts = json.loads(key)
            if file not in self.copy_files() | {SHOP} or not parts:
                raise ValueError("未知文案")
            needle = json.dumps(parts[-1], ensure_ascii=False)
            if file.startswith("data/copy/scenes/"):
                scene = Path(file).stem + ".tscn"
                return [
                    f"{p.relative_to(self.root)} · {parts[0]} / {parts[-1]}"
                    for p in (self.root / "scenes").rglob(scene)
                ]
            paths = [self.root / file]
        else:
            raise ValueError("未知模块")
        paths.extend((self.root / "scripts").rglob("*.gd"))
        matches = []
        for p in paths:
            for i, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
                if needle in line:
                    matches.append(f"{p.relative_to(self.root)}:{i}")
        if module in ("glossary", "terms"):
            term_id = key if module == "glossary" else f"ITEMS/{key}"
            token = f"[[term:{term_id}]]"
            files = {
                (self.root / f) for f in (*DESCRIPTION_FIELDS, people.NAMES)
            } | set((self.root / "data/copy").rglob("*.json"))
            for p in sorted(files):
                if not p.is_file():
                    continue
                for i, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
                    if token in line or (
                        key.startswith("RESOURCES/") and f"[[icon:{key[10:]}]]" in line
                    ):
                        matches.append(f"{p.relative_to(self.root)}:{i}")
        return list(dict.fromkeys(matches))

    @staticmethod
    def item_icon_id(key):
        return key if "/" in key else "items/" + key

    def update_item(self, row, v, effects, creating=False):
        for k in ("camp", "buy_base", "sell_base"):
            if (
                type(v[k]) is not int
                or not (1 if k == "camp" else 0) <= v[k] <= 2**53 - 1
            ):
                raise ValueError("营火门槛须为正整数，基价须为非负整数。")
        icon_id = v["icon_id"]
        if not isinstance(icon_id, str):
            raise ValueError("图标 ID 须为文字。")
        selected = self.item_icon_id(icon_id)
        if v["rarity"] not in RARITY_KEYS or selected not in self.icons:
            raise ValueError("未知稀有度或图标。")
        if (
            v["codex_jump"] != row.get("codex_jump")
            and v["codex_jump"] not in ITEM_JUMPS
        ):
            raise ValueError("未知跳转目标。")
        if type(v["staple"]) is not bool:
            raise ValueError("常备商品字段无效。")
        if v["use_kind"] != row.get("use_kind") and not (
            row["category"] == "supplies" and effects.get(v["use_kind"], {}).get("authorable", False)
        ):
            raise ValueError("该物品不支持所选使用效果。")
        for key in ("short", "use_label", "codex_source", "codex_short"):
            row[key] = self.text(v[key], allow_terms=True)
        for key in (
            "camp",
            "buy_base",
            "sell_base",
            "staple",
            "rarity",
            "use_kind",
            "codex_jump",
        ):
            row[key] = v[key]
        if creating or selected != self.item_icon_id(row.get("icon_id", row["id"])):
            row["icon_id"] = selected

    def commit(self, raw, changed):
        if not changed:
            return
        if self.read(raw) != raw:
            raise Conflict("源文件在预览后已变更。")
        contents = {
            f: new if isinstance(new, bytes) else new.encode()
            for f, new in changed.items()
        }
        backups = {
            f: [{"base64": base64.b64encode(v).decode()} for v in (raw[f], new)]
            for f, new in contents.items()
        }
        atomic(self.journal, json.dumps(backups, ensure_ascii=False).encode())
        try:
            for f, new in contents.items():
                if (self.root / f).read_bytes() != raw[f]:
                    raise Conflict(f"{f} 已被其他工具修改。")
                atomic(self.root / f, new)
        except BaseException:
            self.recover()
            raise
        self.journal.unlink()
