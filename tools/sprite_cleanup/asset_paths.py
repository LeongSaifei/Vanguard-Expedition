"""Canonical runtime paths and byte-preserved authoring archives."""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / 'archive/character_assets_20261026'
SOURCE_SPRITES = ARCHIVE / 'source/sprites'
SOURCE_ANIMATIONS = ARCHIVE / 'source/animations/characters'
WORK = ROOT / '.tools/sprite_cleanup/work/versions'
STAGED_ANIMATIONS = ROOT / '.tools/sprite_cleanup/work/source/animations/characters'


def primary_checkout(root=ROOT):
    """Find the checkout containing the shared Git directory, independent of its name."""
    try:
        path = subprocess.check_output(
            ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
            cwd=root, text=True, encoding="utf-8", stderr=subprocess.DEVNULL,
        )
        return Path(path.strip()).parent
    except (OSError, subprocess.CalledProcessError):
        return root


def version_dir(name):
    candidate = WORK / name
    return candidate if (candidate / 'gallery_catalog.json').exists() else ARCHIVE / 'versions' / name

V1 = version_dir('samurai_dark_v1')
V2 = version_dir('samurai_hd_v2')
V3 = version_dir('samurai_tone_v3')
RUNTIME_SPRITES = ROOT / 'assets/characters'
RUNTIME_ANIMATIONS = RUNTIME_SPRITES
ACTIVE_CATEGORIES = ('Humans', 'Monsters')


def character_path(role_id):
    """Map stable save/catalog IDs to their flat on-disk character folder."""
    parts = str(role_id).split('/')
    # Only older IDs carry this historical segment. New records use Category/Character.
    old_groups = {'Assassin', 'Warlock', 'Monk', 'Knight', 'Ranger', 'Samurai', 'Alchemist',
                  'Swamp', 'Undead', 'Void', 'Abyssal', 'Inferno', 'Clockwork'}
    if len(parts) > 2 and parts[1] in old_groups:
        return '/'.join([parts[0], *parts[2:]])
    return '/'.join(parts)


def is_active_role(role_id):
    """Retired workbook identities remain historical, never runtime inputs."""
    return str(role_id).split('/', 1)[0] in ACTIVE_CATEGORIES


def active_catalog(catalog):
    """Filter historical catalogs without modifying the source snapshots."""
    result = dict(catalog)
    result['roles'] = [role for role in catalog['roles'] if is_active_role(role['id'])]
    roles = result['roles']
    for key, value in {
        'character_count': sum('parent_id' not in role for role in roles),
        'effect_count': sum('parent_id' in role for role in roles),
        'role_count': len(roles),
        'animation_count': sum(len(role.get('animations', [])) for role in roles),
        'frame_count': sum(action['frame_count'] for role in roles for action in role.get('animations', [])),
    }.items():
        if key in result:
            result[key] = value
    return result


def uri(path):
    return 'res://' + path.relative_to(ROOT).as_posix()


def resolve_version(value):
    """Archived metadata retains its historical URI for exact byte preservation."""
    if value.startswith('res://assets/pixel_style/'):
        return ARCHIVE / 'versions' / value.removeprefix('res://assets/pixel_style/')
    return ROOT / value.removeprefix('res://')


def resolve_source(value):
    if value.startswith('res://assets/sprites/'):
        return SOURCE_SPRITES / value.removeprefix('res://assets/sprites/')
    return ROOT / value.removeprefix('res://')
