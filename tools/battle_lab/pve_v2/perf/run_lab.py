"""Local PvE v2 performance sweep. No campaign inputs or third-party packages."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
LAB = HERE.parent
MODES = ('core', '2x', '1x', 'profile')


def primary_checkout():
    try:
        path = subprocess.check_output(
            ['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'],
            cwd=ROOT, text=True, encoding='utf-8', stderr=subprocess.DEVNULL)
        return Path(path.strip()).parent
    except (OSError, subprocess.CalledProcessError):
        return ROOT


def engine():
    exe = Path('.tools/Godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe')
    for item in [os.getenv('GODOT_PATH'), ROOT / exe, primary_checkout() / exe, shutil.which('godot')]:
        if item and Path(item).is_file():
            return str(Path(item).resolve())
    raise SystemExit('Set GODOT_PATH to Godot 4.7.2.')


def run(mode, env, level):
    command = [engine(), '--headless', '--path', str(ROOT), '--script',
               'res://tools/battle_lab/pve_v2/perf/benchmark.gd', '--', mode]
    if level:
        command.append(level)
    log = []
    with subprocess.Popen(command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, encoding='utf-8', errors='replace') as proc:
        for line in proc.stdout:
            print(line.rstrip(), flush=True)
            log.append(line)
        rc = proc.wait()
    if rc or any('SCRIPT ERROR:' in line or ('ERROR:' in line and
              'Failed to read the root certificate store' not in line) for line in log):
        raise SystemExit(f'{mode} run failed. See console output.')


def load(raw, mode, level):
    suffix = '_' + level if level else ''
    file = raw / f'lab_{mode}{suffix}.jsonl'
    records = [json.loads(s) for s in file.read_text(encoding='utf-8').splitlines()]
    expected = {p.name for p in (LAB/'data/levels').glob('*.json') if not level or p.stem == level}
    if not expected or len(records) != len(expected) or {r['file'] for r in records} != expected:
        raise ValueError(f'Incomplete or duplicate lab levels in {file}')
    for r in records:
        if r['source'] != 'battle_lab_v2' or r['mode'] != mode or 'error' in r or not r['cost']['n']:
            raise ValueError(r)
    return {r['file']: r for r in records}


def flatten(r):
    row = {k:r[k] for k in ['file','id','name','mode','roster','seed','result','waves']}
    for k in ['ticks','peak_units','frames','visual_publications','snapshot_api','start_ms','close_ms','wall_s','underflows','low']:
        row[k]=r.get(k,'')
    for k in ['cost','advance','snapshot']:
        for key in ['n','avg','p95','p99','max','over5']:
            row[k+'_'+key]=r.get(k,{}).get(key,'')
    for key in ['builds','restores','restore_us']:
        row['nav_'+key]=r.get('nav',{}).get(key,'')
    for key in ['move','select','route','release','projectile','damage','snapshot']:
        row['profile_'+key+'_ms_per_tick']=r['phase_us'][key]/r['ticks']/1000 if 'phase_us' in r else ''
    samples = r.get('copy_samples',[])
    row['peak_live'] = max((x['live'] for x in samples),default='')
    row['peak_dead'] = max((x['units']-x['live'] for x in samples),default='')
    for key in ['full_us','live_us']:
        row['copy_median_'+key] = median(x[key] for x in samples) if samples else ''
    return row


def report(raw, dest, level, modes, cpu):
    data = {mode:load(raw, mode, level) for mode in modes}
    reference = data[modes[0]]
    for mode, result in data.items():
        for file, r in result.items():
            ref = reference[file]
            if any(r[k]!=ref[k] for k in ['id','placements','seed','result']):
                raise ValueError(f'Inconsistent setup or result: {mode} {file}')
            if 'core' in data:
                core = data['core'][file]
                if mode == 'profile' and (r['ticks']!=core['ticks'] or r['summary']!=core['summary']):
                    raise ValueError(f'Profile result mismatch: {file}')
                if 'frames' in r and r['frames']!=core['ticks']+len(core['open_ms']):
                    raise ValueError(f'Frame count mismatch: {mode} {file}')
    dest.mkdir(parents=True,exist_ok=True)
    rows = [flatten(r) for d in data.values() for r in d.values()]
    with (dest/'lab.csv').open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    inputs = sorted([*(LAB/'data/levels').glob('*.json'),*(LAB/'data/rosters').glob('*.json')])
    digest = hashlib.sha256()
    for f in inputs:
        digest.update(f.name.encode())
        digest.update(f.read_bytes())
    meta = {'cpu':cpu,'report_time':time.strftime('%Y-%m-%d %H:%M:%S'),'lab_data_sha256':digest.hexdigest(),
            'git_base':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
            'scope':'battle_lab_v2','units':'ms, except *_us; 60 Hz playback; headless'}
    blob=json.dumps({'meta':meta,'data':data},ensure_ascii=False,indent=2)
    (dest/'lab.json').write_text(blob,encoding='utf-8')
    if set(MODES).issubset(data):
        template=(HERE/'report.html').read_text(encoding='utf-8')
        (dest/'lab.html').write_text(template.replace('/*LAB_DATA*/',blob.replace('<',r'\u003c')),encoding='utf-8')
    print(dest)


def main():
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(errors='replace')
    ap=argparse.ArgumentParser()
    ap.add_argument('--modes',choices=MODES,nargs='+',default=MODES)
    ap.add_argument('--level',help='One lab filename without .json')
    ap.add_argument('--read',type=Path,help='Report only, from an existing user:// folder')
    ap.add_argument('--out',type=Path,default=ROOT/'.local/artifacts/pve-v2-perf'/time.strftime('%Y%m%d-%H%M%S'))
    ap.add_argument('--cpu',default=os.getenv('PROCESSOR_IDENTIFIER',''))
    args=ap.parse_args()
    if args.level and args.level not in {p.stem for p in (LAB/'data/levels').glob('*.json')}:
        ap.error('Unknown lab level')
    if args.read:
        raw=args.read
    else:
        env=os.environ.copy()
        if sys.platform!='win32':
            ap.error('Run benchmark.gd directly outside Windows. Use --read to summarize.')
        if not (ROOT/'.godot/global_script_class_cache.cfg').is_file():
            raise SystemExit('Import the project in Godot first.')
        home=ROOT/'.local/artifacts/pve-v2-perf'/f'{time.time_ns()}'
        home.mkdir(parents=True)
        env['APPDATA']=str(home)
        for mode in args.modes:
            run(mode,env,args.level)
        raw, = (home/'Godot/app_userdata').glob('*')
    report(raw,args.out,args.level,args.modes,args.cpu)


if __name__=='__main__':
    main()
