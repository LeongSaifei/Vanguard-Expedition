"""Whole-stage combat and farm economics. See docs/progression/economy/07*.md."""
import argparse
import csv
import json
import os
from pathlib import Path
import subprocess
import tempfile

from progression import CFG, OUT, ROOT, audit, export, table

SCRIPT = r"""
extends SceneTree
const Setup = preload("res://scripts/models/expedition/v2_setup.gd")
const Run = preload("res://scripts/battle_core/pve_v2/v2_run.gd")
const F = Setup.Five
func _initialize():
	call_deferred("scan")

func scan():
	var args = OS.get_cmdline_user_args()
	var lv = int(args[0])
	var seed_value = int(args[1])
	var party = ["knight","rogue","cleric","ranger","mage"]
	var s = F.fresh()
	var f = s.five_class
	var roster = []
	var elite = args[5] == "elite"
	if elite: f.buildings.tent = 4
	for id in party:
		var member = F.member(id,lv)
		var d = F.development(lv)
		if elite:
			d.copies = 9
			d.tech = 5
			d.ult = 5
			d.paths = [1,1]
		f.members[id] = d
		var q = 2 if lv>=45 else (1 if lv>=18 else 0)
		for slot in F.SLOTS:
			d.items[slot] = F.new_item(f,slot,0,q,F.job(id))
			for gate in F.book.enhance.levels:
				if lv>=gate and d.enhance[slot]<2+2*q: d.enhance[slot]+=1
		member.five = F.profile(member,f)
		roster.append(member)
	var file = FileAccess.open(args[2],FileAccess.WRITE)
	for stage in range(int(args[3]),int(args[4])):
		var cells = Setup.Expedition.resolve_placements(Setup.Expedition.map_of(stage),party,roster,s.slots)
		var setup = Setup.build(stage,party,roster,seed_value,cells,s.slots,{})
		var runner = Run.new()
		var errors = runner.begin(setup)
		if not errors.is_empty():
			push_error(str(stage, errors))
			quit(1)
			return
		var deaths = 0
		while not runner._finished:
			if runner._sim == null:
				if not runner._open_wave(runner.current_wave_index()).is_empty():
					quit(2)
					return
			var sim = runner._sim
			while sim.get_status() != "finished": sim.step()
			for unit in sim._units_by_id.values():
				if unit.team == "red" and unit.hp <= 0: deaths+=1
			runner._after_step()
		var result = runner.summary()
		file.store_csv_line(PackedStringArray([stage+1,lv,seed_value,result.result,result.total_active_ticks,deaths,result.wave_scores.size(),result.wave_count]))
		file.flush()
		if stage == 0 or stage == 49 or stage == 99:
			var check_run = Run.new()
			check_run.begin(setup)
			while not check_run.pump(64, []): pass
			var other = check_run.summary()
			if other.total_active_ticks != result.total_active_ticks or other.result != result.result:
				quit(3)
				return
	file.close()
	quit()

"""
CASES = [('基础', lv, 42) for lv in (15, 45, 100)] + [
    ('强化', 100, seed) for seed in (42, 43, 44)]
RAW = '百关实战'
HEADER = '配置 关卡 等级 种子 结果 活跃帧 跨波阵亡 完成波 总波'


def scan(case, start=0, end=100):
    mode, level, seed = case
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp)/'scan.gd'
        raw = Path(tmp)/'result.csv'
        script.write_text(SCRIPT, encoding='utf8')
        env = dict(os.environ, APPDATA=tmp, LOCALAPPDATA=tmp, XDG_DATA_HOME=tmp)
        subprocess.run([env.get('GODOT_BIN', 'godot'), '--headless', '--path', str(ROOT),
                        '--script', str(script), '--', str(level), str(seed), str(raw),
                        str(start), str(end), 'elite' if mode == '强化' else 'base'],
                       check=True, env=env, timeout=1800)
        return [[mode, *r] for r in read(raw)]


def read(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.reader(f))


def summarize(rows, values, data):
    groups = {}
    for mode, stage, lv, seed, result, ticks, deaths, waves, total in rows:
        key = mode, int(lv), int(seed)
        assert key in CASES and result in ('victory', 'defeat')
        assert 0 < int(ticks) <= 36000 and 0 <= int(waves) <= int(total)
        groups.setdefault(key, []).append((int(stage), result == 'victory', int(ticks)/60,
                                           int(deaths), int(waves), int(total)))
    assert list(groups) == CASES and len(values) == 100
    summary, details, plans, durations = [], [], [], []
    for key, fights in groups.items():
        assert [x[0] for x in fights] == list(range(1, 101))
        frontier = next((s-1 for s, win, *_ in fights if not win), 100)
        wins = [s for s, win, *_ in fights if win]
        summary.append([*key, frontier, len(wins), max(wins, default=0)])
        for speed in (1, 2):
            rates = {}
            for s, win, sec, deaths, waves, total in fights:
                # Playback and between-wave assumptions are separate from kernel ticks.
                cost = (sec + 2.5*min(waves, total-1) + 0.5)/speed + 5
                count = int(3600/cost) if win else 0
                protected = data['protected'][s-1]
                ratio = min(1, sec/data['seconds'][s-1])
                unit = protected + ratio*(values[s-1]-protected)
                revenue = count*unit
                details.append([*key, s, speed, int(s <= frontier), int(win), round(sec, 3),
                                deaths, count, round(unit, 4), round(revenue, 2), round(count*values[s-1], 2)])
                if s <= frontier:
                    rates[s] = (revenue, count, sec)
            if not rates:
                continue
            for strategy, stage in [('最远', frontier), ('择优', max(rates, key=rates.get))]:
                revenue, count, sec = rates[stage]
                durations.append(sec)
                plans.append([*key, speed, strategy, stage, count, round(revenue, 2),
                              *skills(revenue, stage, count, sec)])
    table('实战进度', '配置 等级 种子 连续通关 独立胜场 最远单胜', summary)
    table('逐关刷取', '配置 等级 种子 关卡 倍速 连续可达 胜 活跃秒 阵亡 每小时胜场 每胜估值 每小时估值 未限时原估值', details)
    table('实战策略', '配置 等级 种子 倍速 选关 关卡 胜场 日寄售估值 纯采天数 加购天数 加购转料天数 组合购包数 组合转料数', plans)
    print(summary)
    sample(plans, durations)


ROLL = r"""
extends SceneTree
const M = preload("res://scripts/models/roster/five_class_model.gd")
const B = preload("res://scripts/models/workshop/bag_shop.gd")
const Drops = preload("res://scripts/models/expedition/expedition_drops.gd")
func _initialize():
	call_deferred("report")

func report():
	var path = OS.get_environment("ROLLS")
	var cases = JSON.parse_string(FileAccess.get_file_as_string(path))
	for row in cases:
		var model = M.new()
		var s = model.state
		s.seed = int(row[2])
		s.camp = 10
		var seconds = row.pop_back()
		var amount = 0
		var lost = 0
		for i in int(row[6]):
			s.wins = i
			var items = Drops.roll(s,int(row[5])-1,false,seconds).items
			for id in items:
				var qty = B.add_item(s,id,items[id],false)
				amount += qty * B.item_sell_price(s,id)
				lost += items[id] - qty
		row.append(amount)
		row.append(lost)
	var file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(cases))
	file.close()
	quit()
"""


def sample(plans, durations):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)/'sample.json'
        script = Path(tmp)/'sample.gd'
        script.write_text(ROLL, encoding='utf8')
        path.write_text(json.dumps([row[:8]+[sec] for row, sec in zip(plans, durations)]), encoding='utf8')
        env = dict(os.environ, APPDATA=tmp, LOCALAPPDATA=tmp, XDG_DATA_HOME=tmp, ROLLS=str(path))
        subprocess.run([env.get('GODOT_BIN', 'godot'), '--headless', '--path', str(ROOT),
                        '--script', str(script)], check=True, env=env, timeout=300)
        result = json.loads(path.read_text(encoding='utf8'))
        assert len(result) == len(plans) and all(len(row) == 10 for row in result)
        for row, plan in zip(result, plans):
            assert row[:8] == plan[:8]
            row[:8] = plan[:8]
        table('掉落实抽', '配置 等级 种子 倍速 选关 关卡 胜场 期望 实抽入包估值 溢出件数', result)


def skills(revenue, stage, count, seconds):
    # Controlled sub-budget: five heroes, both skills 1 -> 5, fire 10, forge 5.
    income = CFG['income']
    goal, dust = (5*sum(sum(rule[k][1:]) for rule in CFG['skill'].values())
                  for k in ('gold', 'dust'))
    camp = CFG['camp_progression']
    mat = CFG['materials']
    band = int(stage > 10) + int(stage > 30)
    rate = mat['gather'][band]*mat['yield_factor']['dust']*(1+camp['gather_bonus_pct'][9]/100)
    boss = stage % 5 == 0
    focus = (stage-1)//5 % 3 if stage % 5 == 4 else (stage-1) % 5
    bonus = 0
    if boss or focus == 2:
        cap = mat['boss_repeat' if boss else 'repeat'][band]*mat['yield_factor']['dust']
        bonus = count*min(cap, rate*seconds*income['time']['extraPct']/360000/(3 if boss else 1))
    hourly = round(income['wood'][band]*(1+camp['wood_bonus_pct'][9]/100))
    days = []
    for policy in range(3):
        cash = wood = stock = packages = converted = 0
        for day in range(1, 366):
            cash += income['gold'][band]*24 + revenue
            wood += 24*hourly
            stock += 24*rate + bonus
            if policy:
                qty, price, available = OFFERS.get(day, (0, 0, 0))
                for _ in range(available):
                    if stock >= dust or cash < price:
                        break
                    cash -= price
                    stock += qty
                    packages += 1
            if policy == 2:
                # Keep one production day in reserve. Never spend the skill principal.
                qty = max(0, min(dust-int(stock), (wood-24*hourly)//WOOD, int((cash-goal)//FEE)))
                stock += qty
                wood -= qty*WOOD
                cash -= qty*FEE
                converted += qty
            assert min(cash, wood, stock) >= 0
            if cash >= goal and stock >= dust:
                break
        else:
            raise ValueError('skill budget exceeds one year')
        days.append(day)
    return [*days, packages, converted]


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--reuse', action='store_true', help='reuse verified battle CSV only')
    args = parser.parse_args()
    data = export()
    values = audit(data)
    OFFERS = {day: (qty, price, stock) for day, qty, price, stock in data['dust_offers']}
    pair = data['rates'][4]['wood@dust']
    assert pair['output'] == 1
    WOOD = pair['input']
    FEE = json.loads((ROOT/'data/forge_workshop.json').read_text(encoding='utf8'))['smelting']['base_gold']
    print('Offer days, wood/dust, fee:', len(OFFERS), WOOD, FEE)
    rows = read(OUT/(RAW+'.csv'))[1:] if args.reuse else [row for case in CASES for row in scan(case)]
    if args.reuse:
        for i, case in enumerate(CASES):
            if scan(case, 0, 1) != [rows[i*100]]:
                raise ValueError('Battle snapshot changed. Re-run without --reuse.')
    summarize(rows, values, data)
    if not args.reuse:
        table(RAW, HEADER, rows)
