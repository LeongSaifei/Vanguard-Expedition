"""Repeatable extension exercises. All publication targets are temporary copies."""
from copy import deepcopy
import json
from pathlib import Path
import shutil
import tempfile
import unittest

import catalog
import progression
import publication
import stages

ROOT = Path(__file__).resolve().parents[2]


class ProgressionEditing(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for file in (*progression.FILES.values(), *stages.FILES, "data/characters.json", "data/terms.json", catalog.ICON_DIRECTORY):
            target = self.root / file
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / file, target)
        self.store = catalog.Catalog(self.root)
        self.request = dict(module="progression", key="config", **self.store.index("progression"))
        self.docs = {k: json.loads(v) for k, v in self.request["value"].items()}

    def prepare(self):
        self.request["value"] = {k: json.dumps(v, ensure_ascii=False) for k, v in self.docs.items()}
        return publication.prepare(self.store, self.request)

    def publish(self, *keys):
        raw, changes, diff = self.prepare()
        self.assertEqual(set(changes), {progression.FILES[key] for key in keys})
        self.assertTrue(diff)
        self.store.commit(raw, changes)
        current = self.store.index("progression")["value"]
        for key in keys:
            self.assertEqual(json.loads(current[key]), self.docs[key])
        self.assertRaises(catalog.Conflict, self.prepare)

    def test_branch(self):
        careers = self.docs["careers"]
        careers["classes"]["rogue"]["branches"].append("rogue.sample")
        careers["kits"]["rogue.sample"] = {"handler": "rogue3"}
        variants = self.docs["talents"]["variants"]
        variants["rogue.sample"] = deepcopy(variants["rogue.a"])
        self.publish("careers", "talents")

    def test_skill(self):
        nodes = self.docs["talents"]["branch"]
        nodes["echo"] = dict(nodes["swift"], name="回响", requires="life0",
                             effect={"kind": "double_cast", "value": 0.65})
        self.publish("talents")

    def test_material(self):
        self.docs["stage_drops"]["refining"] = {
            "bog_ore": {"name": "沼铁矿", "stage": 8, "target": "iron", "units": 2}
        }
        self.publish("stage_drops")

    def test_stage(self):
        shutil.copytree(ROOT / stages.STAGE_DIR, self.root / stages.STAGE_DIR)
        path = self.root / stages.CAMPAIGN
        campaign = json.loads(path.read_bytes())
        index = len(campaign["regions"])
        campaign["regions"].append(dict(campaign["regions"][0], name="试炼谷"))
        path.write_text(json.dumps(campaign), encoding="utf8")
        for slot in range(1, 6):
            key = f"stage_{index * 5 + slot:03}"
            row = json.loads((self.root / stages.stage_path(f"stage_{slot:03}")).read_bytes())
            row.update(id=key, region=index)
            (self.root / stages.stage_path(key)).write_text(json.dumps(row), encoding="utf8")
        record = stages.index(self.store)[0][-5]
        record["value"]["profile"] = "night"
        raw, data = stages.prepare(self.store, record)
        self.store.commit(raw, self.store.diff(raw, data)[1])
        again = stages.index(self.store)[0][-5]
        self.assertEqual(again["value"]["profile"], "night")
        self.assertEqual(again["group"], "试炼谷")

    def test_combined_balance(self):
        self.docs["wave_scales"]["wave_stage_100"] = 1.45
        self.docs["five_class"]["income"]["time"]["slow"] = 18
        self.docs["five_class"]["income"]["handbooks"]["hourly"][-1] = 1500
        self.docs["gear_attributes"]["mage"]["growth"][3] = 7
        raw, changes, _ = self.prepare()
        self.assertEqual(set(changes), {stages.WAVES, progression.FILES["five_class"], progression.FILES["gear_attributes"]})
        before = json.loads(raw[stages.WAVES])
        before["wave_stage_100"]["template"]["scale"] = 1.45
        self.assertEqual(json.loads(changes[stages.WAVES]), before)
        edited = json.loads(changes[progression.FILES["five_class"]])
        self.assertEqual(edited["income"]["handbooks"]["hourly"][-1], 1500)
        self.store.commit(raw, changes)
        self.assertRaises(catalog.Conflict, self.prepare)

    def test_invalid(self):
        original = deepcopy(self.docs)
        for patch in (
            lambda d: d["five_class"]["heroes"]["rogue"]["rates"]["tech"][0].__setitem__(0, 170),
            lambda d: d["five_class"]["growth"].update(hp=[-1, 0]),
            lambda d: d["wave_scales"].pop("wave_slot_1"),
            lambda d: d["wave_scales"].update(wave_stage_100=0),
            lambda d: d["five_class"]["income"]["time"].update(slow=101),
            lambda d: d["five_class"]["income"]["handbooks"]["hourly"].pop(),
            lambda d: d["five_class"]["income"]["handbooks"]["hourly"].__setitem__(12, 1),
            lambda d: d["five_class"]["income"]["aptitude"].update(stone_costs=[1, 2, 3]),
            lambda d: d["five_class"]["breakthrough"].update(gold=[5, 4, 2, 1]),
            lambda d: d["careers"]["kits"]["rogue.a"].update(handler="unknown"),
            lambda d: d["talents"]["branch"]["force0"].update(requires="force2"),
            lambda d: d["talents"]["branch"]["steady"].update(requires="swift"),
            lambda d: d["talents"]["branch"]["sun"].update(threshold=1000),
            lambda d: d["stage_drops"]["bands"][0].update(weights=[10001, -1, 0, 0, 0]),
            lambda d: d["stage_drops"]["recipes"][0].update(up=1, down=2),
            lambda d: d["stage_drops"]["specialties"].pop(9),
            lambda d: d["five_class"]["materials"]["exchange"]["iron"].update(hide=[1, 10]),
            lambda d: d["gear_blueprints"]["cost"]["normal"].update(phantom=1),
            lambda d: d["five_class"]["income"].update(victory_seconds=-1),
        ):
            self.docs = deepcopy(original)
            patch(self.docs)
            self.assertRaises(ValueError, self.prepare)
        self.request["value"] = {"careers": '{"id":1,"id":2}'}
        self.assertRaisesRegex(ValueError, "重复 ID", publication.prepare, self.store, self.request)
