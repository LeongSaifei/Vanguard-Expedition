#!/usr/bin/env python3
"""Phase 3 Option C v6 Attack Upgrader for 20 Flagship [NEW] Units (10 Region Bosses + 10 Core Heroes).

Upgrades ONLY basic attack clips (preserving all Idle/Run/Hit/Death/Skill clips and all attached
VFX folders byte-for-byte, and strictly refusing to touch any [ORIG] studio role or archive/).
- Weight-classed 8f (agile/martial/caster) and 10f (titan/boss) attack frame budgets.
- Strictly binary-alpha (0/255) pixel Motion Smear frame at contact_frame - 1.
- Contrasting `attack2` combo animation for every single-attack flagship unit.
- Atomic contract sync: gallery_catalog.json, asset_manifest.json, basic_attacks.json,
  melee_art.json, held_lights.json, and character_motion.json.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from asset_paths import ROOT, RUNTIME_ANIMATIONS, character_path, primary_checkout
import build_batch_1x
import forge_unit_1x
import pixelize_1x
import polish_100_roles
import revise_pixel_1x
import rig_bake_1x as rb

BACKUP_DIR = ROOT / ".tools/sprite_cleanup/backups/phase3_v6"
WORK_DIR = ROOT / ".tools/sprite_cleanup/work/phase3_v6"

# 20 Flagship [NEW] Units: 10 Region Bosses + 10 Flagship Core Humans
# Format: unit_id -> {weight_class, attacks: [(anim_name, folder, archetype, element, melee_effect, melee_pigment)]}
FLAGSHIP_V6_SPECS: dict[str, dict[str, Any]] = {
    # ── 10 Region Bosses ────────────────────────────────────────────────────
    "Monsters/Swamp/FungalGiant": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "heavy_slam", "toxin", "bash", "#98b878"),
            ("attack2", "Attack2", "blade_horizontal", "toxin", "sweep", "#8cb56a"),
        ],
    },
    "Monsters/Swamp/Basilisk": {
        "weight_class": "agile",
        "attacks": [
            ("attack", "Attack", "monster_bite", "toxin", "venom", "#96c26c"),
            ("attack2", "Attack2", "whip_lash", "toxin", "sweep", "#a4cc7a"),
        ],
    },
    "Monsters/Void/RiftColossus": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "heavy_slam", "void", "bash", "#a88cd9"),
            ("attack2", "Attack2", "blade_uppercut", "void", "chop", "#ba9ce8"),
        ],
    },
    "Monsters/Swamp/Hydra": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "triple_venom_bite", "toxin", "venom", "#8fc468"),
            ("attack2", "Attack2", "breath_stream", "toxin", "venom", "#a3d177"),
        ],
    },
    "Monsters/Swamp/BogHag": {
        "weight_class": "caster",
        "attacks": [
            ("attack", "Attack", "ranged_throw", "toxin", None, None),
            ("attack2", "Attack2", "magic_orb", "toxin", None, None),
        ],
    },
    "Monsters/Void/AstralDevourer": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "monster_bite", "void", "rake", "#a482d6"),
            ("attack2", "Attack2", "claw_rake", "void", "spectral", "#bd9beb"),
        ],
    },
    "Monsters/Undead/Banshee": {
        "weight_class": "caster",
        "attacks": [
            ("attack1", "Attack1", "claw_rake", "frost", "spectral", "#9cc2d6"),
            ("attack2", "Attack2", "breath_stream", "frost", "spectral", "#b2d5e6"),
        ],
    },
    "Monsters/Undead/DreadKnight": {
        "weight_class": "titan",
        "attacks": [
            ("attack1", "Attack1", "blade_overhead", "frost", "chop", "#a8c4d6"),
            ("attack2", "Attack2", "blade_horizontal", "frost", "sweep", "#bfd7e6"),
        ],
    },
    "Monsters/Inferno/MagmaColossus": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "heavy_slam", "fire", "ember", "#e88d4f"),
            ("attack2", "Attack2", "magma_eruption", "fire", "ember", "#f2a45e"),
        ],
    },
    "Monsters/Inferno/PitLord": {
        "weight_class": "titan",
        "attacks": [
            ("attack", "Attack", "blade_overhead", "fire", "ember", "#e68548"),
            ("attack2", "Attack2", "blade_horizontal", "fire", "chop", "#f09f59"),
        ],
    },
    # ── 10 Flagship Core Human Heroes ───────────────────────────────────────
    "Humans/Knight/Guardian": {
        "weight_class": "martial",
        "attacks": [
            ("attack1", "Attack1", "spear_thrust", "steel", "thrust", "#bdcdd8"),
            ("attack2", "Attack2", "blade_horizontal", "steel", "sweep", "#d0bd9b"),
        ],
    },
    "Humans/Knight/Crusader": {
        "weight_class": "martial",
        "attacks": [
            ("attack1", "Attack1", "blade_overhead", "steel", "sweep", "#e8cc8f"),
            ("attack2", "Attack2", "blade_uppercut", "steel", "chop", "#cfc8b5"),
        ],
    },
    "Humans/Knight/Banneret": {
        "weight_class": "martial",
        "attacks": [
            ("attack1", "Attack1", "spear_thrust", "steel", "thrust", "#d8c79e"),
            ("attack2", "Attack2", "blade_horizontal", "steel", "sweep", "#e6d4a8"),
        ],
    },
    "Humans/Samurai/Ronin": {
        "weight_class": "agile",
        "attacks": [
            ("attack1", "Attack1", "blade_horizontal", "steel", "glint", "#cadce0"),
            ("attack2", "Attack2", "blade_uppercut", "steel", "sweep", "#dbe8eb"),
        ],
    },
    "Humans/Samurai/Kensei": {
        "weight_class": "martial",
        "attacks": [
            ("attack1", "Attack1", "blade_overhead", "steel", "chop", "#d4e0e4"),
            ("attack2", "Attack2", "blade_horizontal", "steel", "glint", "#e6d8b5"),
        ],
    },
    "Humans/Assassin/Shinobi": {
        "weight_class": "agile",
        "attacks": [
            ("attack1", "Attack1", "blade_horizontal", "steel", "glint", "#9db4c8"),
            ("attack2", "Attack2", "blade_uppercut", "steel", "double", "#b8cde0"),
        ],
    },
    "Humans/Assassin/Nightstalker": {
        "weight_class": "agile",
        "attacks": [
            ("attack1", "Attack1", "claw_rake", "void", "double", "#8f9fc0"),
            ("attack2", "Attack2", "blade_horizontal", "void", "glint", "#aab8d6"),
        ],
    },
    "Humans/Monk/IronFist": {
        "weight_class": "agile",
        "attacks": [
            ("attack1", "Attack1", "fist_punch", "steel", "punch", "#d4ab7c"),
            ("attack2", "Attack2", "blade_uppercut", "steel", "punch", "#e4c292"),
        ],
    },
    "Humans/Monk/WindDancer": {
        "weight_class": "agile",
        "attacks": [
            ("attack", "Attack", "fist_punch", "steel", "gust", "#b8d6c2"),
            ("attack2", "Attack2", "blade_horizontal", "steel", "gust", "#cde6d4"),
        ],
    },
    "Humans/Warlock/Pyromancer": {
        "weight_class": "caster",
        "attacks": [
            ("attack", "Attack", "breath_stream", "fire", None, None),
            ("attack2", "Attack2", "magic_orb", "fire", None, None),
        ],
    },
}


def _find_concepts_root() -> Path | None:
    local = ROOT / "docs/animation/sprite/concepts"
    if local.is_dir() and any(local.glob("*/pixel_1x_20261127/raw/Base/000.png")):
        return local
    primary = primary_checkout() / "docs/animation/sprite/concepts"
    if primary != local and primary.is_dir():
        return primary
    return None


def _parse_existing_anims(unit_id: str) -> list[dict[str, Any]]:
    """Read existing animations from sprite_frames.tres preserving exact PNG paths and durations."""
    tres_path = RUNTIME_ANIMATIONS / character_path(unit_id) / "sprite_frames.tres"
    txt = tres_path.read_text(encoding="utf-8")
    ext = {
        m.group(2): m.group(1)
        for m in re.finditer(r'\[ext_resource\s+[^\]]*path="([^"]+)"[^\]]*id="([^"]+)"', txt)
    }
    anims: list[dict[str, Any]] = []
    pattern = re.compile(
        r'"frames":\s*\[(.*?)\],\s*"loop":\s*(true|false),\s*"name":\s*&"([^"]+)",\s*"speed":\s*([0-9.]+)',
        re.S,
    )
    for m in pattern.finditer(txt):
        body, loop_str, name, speed_str = m.group(1), m.group(2), m.group(3), m.group(4)
        frames = []
        for fm in re.finditer(r'"duration":\s*([0-9.]+),\s*"texture":\s*ExtResource\("([^"]+)"\)', body):
            dur = float(fm.group(1))
            uri = ext[fm.group(2)]
            fs_p = ROOT / uri.removeprefix("res://")
            frames.append({"file": fs_p.name, "src_path": fs_p, "duration": dur})
        if not frames:
            continue
        folder = frames[0]["src_path"].parent.name
        anims.append({
            "name": name,
            "folder": folder,
            "fps": float(speed_str),
            "loop": loop_str == "true",
            "frames": frames,
        })
    return anims


def _load_multiposes_for_unit(
    unit_id: str,
    base_arr: np.ndarray,
    target_h: int,
    canvas: tuple[int, int],
    pivot: tuple[int, int],
    concepts_root: Path | None,
) -> dict[str, Image.Image]:
    if concepts_root is None:
        return {}
    uname = unit_id.split("/")[-1]
    raw_dir = concepts_root / uname / "pixel_1x_20261127/raw"
    base_raw = raw_dir / "Base/000.png"
    if not raw_dir.is_dir() or not base_raw.is_file():
        return {}
    spec = forge_unit_1x.UNIT_TOPOLOGIES.get(unit_id, {})
    profile = spec.get("profile", rb.default_color_profile_for_unit(unit_id))
    color_overrides = spec.get("color_overrides")
    # Build palette directly from locked 1x base_arr
    mask = base_arr[:, :, 3] > 127
    pal_rows = np.unique(base_arr[mask][:, :3].reshape(-1, 3), axis=0) if mask.any() else np.zeros((1, 3), dtype=np.uint8)
    pal = [(int(r), int(g), int(b)) for r, g, b in pal_rows]
    with Image.open(base_raw) as im:
        a = np.asarray(im.convert("RGBA"))[:, :, 3]
        ys = np.where(a > 127)[0]
        base_raw_h = int(ys.max() - ys.min() + 1) if len(ys) else 1

    poses: dict[str, Image.Image] = {}
    for sub in sorted(raw_dir.iterdir()):
        if not sub.is_dir() or sub.name in ("Base", "Idle"):
            continue
        png = sub / "000.png"
        if not png.is_file():
            continue
        with Image.open(png) as im:
            a = np.asarray(im.convert("RGBA"))[:, :, 3]
            ys = np.where(a > 127)[0]
            ph = int(ys.max() - ys.min() + 1) if len(ys) else base_raw_h
        rel_h = max(14, min(canvas[1] - 12, int(round(target_h * (ph / float(max(1, base_raw_h)))))))
        if sub.name.startswith("Death"):
            rel_h = min(rel_h, int(round(target_h * 0.72)))
        im_1x, _, _ = pixelize_1x.pixelize_master_to_canvas(
            png, target_height=rel_h, canvas=canvas, pivot=pivot, n_colors=24
        )
        arr = np.asarray(im_1x).copy()
        graded, _ = rb.grade_to_original_profile(arr, profile_name=profile, overrides=color_overrides)
        m = graded[:, :, 3] > 127
        if m.any() and pal:
            pal_np = np.asarray(pal, dtype=np.int32)
            pts = graded[m, :3].astype(np.int32)
            d2 = np.sum((pts[:, None, :] - pal_np[None, :, :]) ** 2, axis=2)
            graded[m, :3] = pal_np[np.argmin(d2, axis=1)].astype(np.uint8)
        poses[sub.name] = Image.fromarray(graded, "RGBA")
    return poses


def upgrade_unit(unit_id: str, v6_spec: dict[str, Any], concepts_root: Path | None) -> dict[str, Any]:
    (body_role, body_man), _ = build_batch_1x._discover_existing_contract(unit_id)
    unit_name = unit_id.split("/")[-1]
    subclass = unit_id.split("/")[1]
    topo_spec = forge_unit_1x.UNIT_TOPOLOGIES.get(unit_id, {})
    topology = topo_spec.get("topology", "humanoid")
    floating = topology == "floating"
    accent = tuple(topo_spec.get("accent", forge_unit_1x.FACTION_ACCENTS.get(subclass, (220, 194, 134))))
    origin_map = topo_spec.get("actions", {})

    existing_anims = _parse_existing_anims(unit_id)
    idle_anim = next((a for a in existing_anims if a["name"] == "idle"), existing_anims[0])
    idle0_path: Path = idle_anim["frames"][0]["src_path"]
    with Image.open(idle0_path) as im:
        base_im = im.convert("RGBA")
        canvas = base_im.size
        base_arr = np.asarray(base_im).copy()

    old_off = body_man["scene"]["offset"]
    pivot = (int(round(-old_off[0])), int(round(-old_off[1])))
    logical_h = int(body_role.get("logical_body_height") or 48)
    arc_scale = 0.72 if canvas[0] <= 100 else (0.86 if logical_h <= 44 else 1.0)

    # Check whether this unit uses skeletal or multipose/layered mode
    prog_path = ROOT / "docs/animation/sprite/pixel_1x_overhaul_progress.json"
    prog = json.loads(prog_path.read_text(encoding="utf-8")) if prog_path.is_file() else {}
    prior_mode = str(prog.get("rig_modes", {}).get(unit_id, "layered_fallback"))
    use_skeletal = prior_mode.startswith("skeletal:")
    rig = None
    if use_skeletal:
        if topology == "quadruped":
            rig, _, _ = rb.auto_segment_quadruped(base_arr, harmonize=False)
        elif topology == "amorphous":
            rig, _, _ = rb.auto_segment_amorphous(base_arr, floating=False, harmonize=False)
        elif topology == "floating":
            rig, _, _ = rb.auto_segment_humanoid(base_arr, floating=True, harmonize=False)
        else:
            rig, _, _ = rb.auto_segment_humanoid(
                base_arr, floating=False, cloth_side=topo_spec.get("cloth", "center"), harmonize=False
            )

    poses = _load_multiposes_for_unit(unit_id, base_arr, logical_h, canvas, pivot, concepts_root)
    pose_map = topo_spec.get("poses", {})

    stage_dir = WORK_DIR / unit_name
    stage_dir.mkdir(parents=True, exist_ok=True)

    weight_class = str(v6_spec["weight_class"])
    upgraded_names = {row[0] for row in v6_spec["attacks"]}
    new_anims: list[dict[str, Any]] = []
    # Preserve all non-attack animations untouched (copying existing 1x PNG references)
    for anim in existing_anims:
        if anim["name"] in upgraded_names:
            continue
        new_anims.append(anim)

    contact_map: dict[str, int] = {}
    smear_map: dict[str, list[int]] = {}
    budget = rb.V6_BUDGETS[weight_class]

    for aname, folder, arch, elem, _meff, _mpig in v6_spec["attacks"]:
        # Reuse per-action origin_rel if declared in UNIT_TOPOLOGIES
        orig_rel = None
        if isinstance(origin_map, dict):
            raw_act = origin_map.get(aname) or origin_map.get("attack") or origin_map.get("attack1")
            if isinstance(raw_act, tuple) and len(raw_act) >= 3 and isinstance(raw_act[2], tuple):
                orig_rel = raw_act[2]
            elif isinstance(raw_act, tuple) and len(raw_act) >= 4 and isinstance(raw_act[3], tuple):
                orig_rel = raw_act[3]

        if rig is not None:
            frames, durs, fps, cf = rb.bake_v6_strike(
                rig,
                archetype=arch,
                accent_rgb=accent,
                weight_class=weight_class,
                foot_y=pivot[1],
                scale=arc_scale,
                element=elem,
                origin_rel=orig_rel,
            )
            ok_coh, _, _ = rb.check_limb_cohesion(base_arr, [np.asarray(f) for f in frames], max_extra_components=4)
            if not ok_coh:
                frames, durs, fps, cf = rb.bake_v6_multipose_strike(
                    base_im,
                    archetype=arch,
                    accent_rgb=accent,
                    weight_class=weight_class,
                    foot_y=pivot[1],
                    scale=arc_scale,
                    element=elem,
                    origin_rel=orig_rel,
                )
        else:
            pm = pose_map.get(aname.lower()) or pose_map.get(aname) or pose_map.get("attack1") or pose_map.get("attack")
            wind_im = None
            peak_im = None
            if isinstance(pm, tuple) and len(pm) == 2:
                wind_im = poses.get(pm[0])
                peak_im = poses.get(pm[1])
            elif isinstance(pm, str):
                peak_im = poses.get(pm)
            frames, durs, fps, cf = rb.bake_v6_multipose_strike(
                base_im,
                archetype=arch,
                accent_rgb=accent,
                weight_class=weight_class,
                foot_y=pivot[1],
                scale=arc_scale,
                element=elem,
                origin_rel=orig_rel,
                wind_im=wind_im,
                peak_im=peak_im,
            )

        contact_map[aname] = cf
        smear_map[aname] = [int(budget["smear_frame"]), cf]
        new_anims.append({
            "name": aname,
            "folder": folder,
            "fps": fps,
            "loop": False,
            "frames": build_batch_1x._save_seq(stage_dir / folder, frames, durs),
        })

    staged_roles = {
        unit_id: {
            "canvas": list(canvas),
            "pivot": list(pivot),
            "logical_body_height": logical_h,
            "is_effect": False,
            "animations": new_anims,
        }
    }
    report = revise_pixel_1x.publish_unit_1x(unit_id, staged_roles, BACKUP_DIR)

    # Strict quantitative motion & purity audit
    audit_cmd = [sys.executable, str(ROOT / "tools/sprite_cleanup/audit_sprite_motion.py"), "--strict", "--units", unit_id]
    if floating:
        audit_cmd.extend(["--floating", unit_id])
    res = subprocess.run(audit_cmd, text=True, capture_output=True)
    if res.returncode != 0:
        raise RuntimeError(f"v6 motion audit FAILED for {unit_id}:\n{res.stdout}\n{res.stderr}")

    return {
        "unit": unit_id,
        "weight_class": weight_class,
        "n_frames": int(budget["n_frames"]),
        "fps": float(budget["fps"]),
        "contacts": contact_map,
        "smears": smear_map,
        "report": report,
    }


def sync_downstream_contracts(results: list[dict[str, Any]], specs_by_uid: dict[str, dict[str, Any]]) -> None:
    basic_p = ROOT / "data/expedition/basic_attacks.json"
    melee_p = ROOT / "data/expedition/melee_art.json"
    held_p = ROOT / "data/expedition/held_lights.json"
    motion_p = ROOT / "data/expedition/character_motion.json"

    basic = json.loads(basic_p.read_text(encoding="utf-8"))
    melee = json.loads(melee_p.read_text(encoding="utf-8"))
    held = json.loads(held_p.read_text(encoding="utf-8"))
    motion = json.loads(motion_p.read_text(encoding="utf-8"))

    for item in results:
        uid = item["unit"]
        contacts: dict[str, int] = item["contacts"]
        smears: dict[str, list[int]] = item["smears"]
        spec = specs_by_uid[uid]

        # 1. basic_attacks.json: update contact frames and preserve any extra basic actions (e.g. BogHag spore)
        cur_basic = basic.get(uid, {})
        updated_basic: dict[str, int] = {}
        for aname, cf in contacts.items():
            updated_basic[aname] = cf
        for old_k, old_v in cur_basic.items():
            if old_k not in updated_basic:
                updated_basic[old_k] = int(old_v)
        basic[uid] = updated_basic

        # 2. melee_art.json: update attack2 effect/pigment & calibrate non-hand-tuned anchors
        if uid in melee:
            mrec = melee[uid]
            actions_dict = mrec.setdefault("actions", {})
            for idx, (aname, folder, _arch, _elem, meff, mpig) in enumerate(spec["attacks"]):
                cf = contacts[aname]
                png_path = RUNTIME_ANIMATIONS / character_path(uid) / folder / f"{cf:03d}.png"
                uv = polish_100_roles.measure_tip_uv(png_path)
                if idx == 0:
                    if uid not in polish_100_roles.HAND_TUNED_ANCHORS and uv:
                        mrec["anchor"] = uv
                else:
                    act_rec = actions_dict.setdefault(aname, {})
                    if not act_rec.get("effect") and meff:
                        act_rec["effect"] = meff
                    if not act_rec.get("pigment") and mpig:
                        act_rec["pigment"] = mpig
                    if uid not in polish_100_roles.HAND_TUNED_ANCHORS and uv:
                        act_rec["anchor"] = uv

        # 3. held_lights.json: align windup frame windows to new contact_frame - 1 and mirror to attack2
        if uid in held:
            hrec = held[uid]
            primary_name = spec["attacks"][0][0]
            base_light = hrec.get(primary_name) or hrec.get("attack") or hrec.get("attack1")
            if isinstance(base_light, list) and len(base_light) >= 4:
                for aname, cf in contacts.items():
                    old_entry = hrec.get(aname, base_light)
                    rest = list(old_entry[2:])
                    hrec[aname] = [0, max(1, cf - 1), *rest]

        # 4. character_motion.json: annotate v6 frame budget and smear frames
        mroles = motion.get("roles", {})
        if uid in mroles:
            mroles[uid]["v6"] = {
                "weight_class": item["weight_class"],
                "attack_frames": item["n_frames"],
                "fps": item["fps"],
                "contacts": contacts,
                "smear_frames": smears,
            }

    basic_p.write_text(json.dumps(basic, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    melee_p.write_text(json.dumps(melee, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    held_p.write_text(json.dumps(held, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    motion_p.write_text(json.dumps(motion, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


SECONDARY_ARCH_MAP: dict[str, str] = {
    "blade_overhead": "blade_horizontal",
    "blade_horizontal": "blade_uppercut",
    "blade_uppercut": "blade_horizontal",
    "spear_thrust": "blade_horizontal",
    "heavy_slam": "blade_uppercut",
    "pincer_crush": "blade_horizontal",
    "monster_bite": "claw_rake",
    "claw_rake": "blade_horizontal",
    "saw_sparks": "blade_uppercut",
    "whip_lash": "blade_horizontal",
    "fist_punch": "blade_uppercut",
    "ranged_bow": "ranged_bow",
    "ranged_gun": "laser_aim",
    "laser_pulse": "magic_orb",
    "ranged_throw": "magic_orb",
    "magic_orb": "breath_stream",
    "breath_stream": "magic_orb",
}


def build_auto_spec(
    unit_id: str,
    basic_map: dict[str, dict[str, int]],
    melee_map: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    if unit_id in FLAGSHIP_V6_SPECS:
        return FLAGSHIP_V6_SPECS[unit_id]
    topo = forge_unit_1x.UNIT_TOPOLOGIES.get(unit_id, {})
    wc = polish_100_roles.weight_class(unit_id)
    if wc not in rb.V6_BUDGETS:
        wc = "martial"
    primary_arch = str(topo.get("default_atk", "blade_horizontal"))
    elem = str(topo.get("element", "steel"))
    secondary_arch = SECONDARY_ARCH_MAP.get(primary_arch, "blade_horizontal")
    if primary_arch == "heavy_slam" and elem == "fire":
        secondary_arch = "magma_eruption"

    existing_anims = {a["name"]: a["folder"] for a in _parse_existing_anims(unit_id)}
    ba_keys = list(basic_map.get(unit_id, {}).keys())
    if not ba_keys:
        ba_keys = ["attack"]

    mrec = melee_map.get(unit_id, {})
    base_eff = str(mrec.get("effect", "sweep")) if mrec else None
    base_pig = str(mrec.get("pigment", "#d2c8b0")) if mrec else None
    alt_eff = "sweep" if base_eff in ("chop", "thrust", "bash", "pinch", "punch") else ("chop" if base_eff == "sweep" else base_eff)

    attacks = []
    for idx, aname in enumerate(ba_keys):
        folder = existing_anims.get(aname, aname.capitalize())
        # Respect explicit per-action archetype if defined in UNIT_TOPOLOGIES["actions"]
        raw_act = topo.get("actions", {}).get(aname) if isinstance(topo.get("actions"), dict) else None
        if isinstance(raw_act, tuple) and len(raw_act) >= 1 and isinstance(raw_act[0], str):
            arch = raw_act[0]
            act_elem = raw_act[1] if (len(raw_act) >= 2 and isinstance(raw_act[1], str)) else elem
        else:
            arch = primary_arch if idx == 0 else secondary_arch
            act_elem = elem
        eff = base_eff if idx == 0 else alt_eff
        attacks.append((aname, folder, arch, act_elem, eff, base_pig))

    # Ensure every single-attack [NEW] role receives a contrasting 2nd combo clip (`attack2`)
    if len(attacks) == 1:
        attacks.append(("attack2", "Attack2", secondary_arch, elem, alt_eff, base_pig))

    return {"weight_class": wc, "attacks": attacks}


def main() -> int:
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("flagship", "remaining", "all"), default="flagship")
    args = parser.parse_args()

    catalog = json.loads((RUNTIME_ANIMATIONS / "catalog.json").read_text(encoding="utf-8"))
    orig_ids = {r["id"] for r in catalog["roles"]}
    gal = json.loads((RUNTIME_ANIMATIONS / "gallery_catalog.json").read_text(encoding="utf-8"))
    basic_map = json.loads((ROOT / "data/expedition/basic_attacks.json").read_text(encoding="utf-8"))
    melee_map = json.loads((ROOT / "data/expedition/melee_art.json").read_text(encoding="utf-8"))

    all_new = sorted(
        r["id"]
        for r in gal["roles"]
        if (r["id"].startswith("Humans/") or r["id"].startswith("Monsters/"))
        and "parent_id" not in r
        and r["id"] not in orig_ids
    )
    if args.mode == "flagship":
        targets = list(FLAGSHIP_V6_SPECS.keys())
    elif args.mode == "remaining":
        targets = [u for u in all_new if u not in FLAGSHIP_V6_SPECS]
    else:
        targets = all_new

    for uid in targets:
        if uid in orig_ids:
            raise SystemExit(f"REFUSING to modify protected [ORIG] studio character: {uid}")

    specs_by_uid = {uid: build_auto_spec(uid, basic_map, melee_map) for uid in targets}
    concepts_root = _find_concepts_root()
    print(f"Option C v6 Phase 3 Upgrade [{args.mode}]: {len(targets)} units (concepts={concepts_root})")
    results = []
    for idx, uid in enumerate(targets, 1):
        res = upgrade_unit(uid, specs_by_uid[uid], concepts_root)
        results.append(res)
        combos = ", ".join(f"{k}:{res['n_frames']}f(cf={v})" for k, v in res["contacts"].items())
        print(f"[{idx:02d}/{len(targets)}] OK {uid:34s} | {res['weight_class']:9s} @{res['fps']:4.1f}fps | {combos}")

    sync_downstream_contracts(results, specs_by_uid)
    print(f"PHASE3_V6_UPGRADE_COMPLETE mode={args.mode} upgraded={len(results)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
