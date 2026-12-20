"""Run from the repository root with Python 3.10+, scipy and Godot 4.7.2."""
import csv
import itertools
import json
import math
import os
from fractions import Fraction
from pathlib import Path
import subprocess
import tempfile

from scipy.optimize import linprog

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'docs/progression/economy/data'
CFG = json.loads((ROOT/'data/five_class.json').read_text(encoding='utf8'))
ITEMS = json.loads((ROOT/'data/bag_shop.json').read_text(encoding='utf8'))['items']
SCRIPT = r"""
extends SceneTree
const M = preload("res://scripts/models/roster/five_class_model.gd")
const B = preload("res://scripts/models/workshop/bag_shop.gd")
const W = preload("res://scripts/models/workshop/forge_workshop.gd")
const Drops = preload("res://scripts/models/expedition/expedition_drops.gd")
func _initialize():
	call_deferred("report")
func report():
	var m = M.new()
	var s = m.state
	var out = {"items":{}, "rates":[], "materials":{}, "pack":[], "drops":[]}
	for mat in W.SMELT_MATERIALS:
		out.materials[mat] = B.highest_material_sale(mat)
	for level in range(1,11):
		s.five_class.buildings.forge = level
		out.rates.append(W._pair_rates(s))
	for pack in B.DAILY_MAT_PACKS:
		out.pack.append([pack.mat,pack.qty,B.offer_unit_price(s,{"kind":"material","target_id":pack.mat,"qty":pack.qty,"base_price":pack.base_price},30)])
	for item in B.ITEMS:
		var prices = []
		for level in [1,10,30]:
			s.camp = level
			prices.append([B.item_buy_price(s,item.id,30),B.immediate_item_value(s,item)])
		out.items[item.id] = [B.item_sell_price(s,item.id),B._highest_sale(item.sell_base),prices,B.ItemEffects.retired(s,item.id)]
	s.camp = 10
	out.seconds = []
	for i in 100:
		out.seconds.append(Drops.repeat_seconds(i))
		var rows = []
		for x in Drops.entries_for_stage(i,false):
			if not B.ItemEffects.retired(s,x.item_id) and x.get("camp",1)<=10: rows.append(x)
		out.drops.append(rows)
	out.dust_offers = []
	s.seed = 42
	for day in range(1,366):
		var offer = B._roll_daily_offers(s,day,0)[0]
		if offer.target_id == "dust":
			out.dust_offers.append([day,offer.qty,B.offer_unit_price(s,offer,offer.discount_pct),offer.stock])
	var file = FileAccess.open(OS.get_environment("REPORT_FILE"),FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
"""


def export():
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp)/'report.gd'
        report = Path(tmp)/'report.json'
        script.write_text(SCRIPT, encoding='utf8')
        env = dict(os.environ, APPDATA=tmp, LOCALAPPDATA=tmp, XDG_DATA_HOME=tmp,
                   REPORT_FILE=str(report))
        exe = os.environ.get('GODOT_BIN', 'godot')
        subprocess.run([exe,'--headless','--path',str(ROOT),'--script',str(script)],
                       check=True, env=env, timeout=180)
        return json.loads(report.read_text(encoding='utf8'))


def table(name, header, rows):
    with (OUT/(name+'.csv')).open('w', encoding='utf-8-sig', newline='') as file:
        w = csv.writer(file)
        w.writerow(header.split())
        w.writerows(rows)


def audit(data):
    materials = data['materials']
    graph_rows = []
    summary = []
    prices = data['items']
    goods = []
    for item in ITEMS:
        key = item['id']
        unit, high, offers, retired = prices[key]
        goods.append([key,item['name'],item['category'],item.get('use_kind',''),
                      '暂停' if retired else '保留',unit,high,*[x[0] for x in offers]])
        if not retired:
            assert all(buy > max(high, liquid) for buy, liquid in offers), key
    table('全物品用途与价格','物品 名称 类别 用途 五职业 常规寄售 最高寄售 营火1报价 营火10报价 营火30报价',goods)
    for level, rates in enumerate(data['rates'],1):
        graph = {}
        actions = []
        for pair, row in rates.items():
            a,b = pair.split('@')
            i,o = row['input'],row['output']
            graph[a,b] = Fraction(o,i)
            graph_rows.append([level,a,b,i,o])
            actions.append({a:-i,b:o})  # intentionally waive smelting fee
        cycles = [math.prod(graph[a,b] for a,b in zip(p,p[1:]+p[:1]))
                  for n in range(2,7) for p in itertools.permutations(materials,n) if min(p)==p[0]]
        assert len(cycles)==409 and max(cycles)<1
        for mat, price in materials.items():
            actions.append({mat:-1,'gold':price})
        for mat,qty,buy in data['pack']:
            actions.append({'gold':-buy,mat:qty})
        for key, (_,sale,offers,retired) in prices.items():
            if not retired:
                for buy,liquid in offers:
                    actions.append({'gold':max(sale,liquid)-buy})
        recipe = CFG['gear_recipe']
        for raw, factor in CFG['materials']['recipe_factor'].items():
            for q in range(3):
                cost = recipe['material'][0] + sum(math.ceil(x/2) for x in recipe['material'][1:q+1])
                refund = math.floor(sum(recipe['material'][:q+1])*factor*recipe['salvage_pct']/100)
                actions.append({raw:refund-cost*factor})
        # Any nonnegative net portfolio with one positive component is an arbitrage.
        balances = [[-a.get(k,0) for a in actions] for k in [*materials,'gold']]
        result = linprog([-sum(a.values()) for a in actions],
                         A_ub=balances+[[1]*len(actions)], b_ub=[0]*len(balances)+[1],
                         bounds=(0,None),method='highs')
        if not result.success or result.fun < -1e-8:
            raise ValueError((level,result.message,result.fun))
        summary.append([level,len(cycles),str(max(cycles)),len(actions),round(abs(result.fun),8)])
    table('材料兑换矩阵','锻造坊等级 原料 目标 消耗 产出',graph_rows)
    table('组合交易校验','锻造坊等级 简单环 最大倍率 交易列数 线性规划最大净增量',summary)
    values = []
    data["protected"] = []
    for index, drops in enumerate(data['drops']):
        total = protected = 0
        for row in drops:
            chance = row['chance_bp']/10000
            if 'weight' in row:
                chance *= row['weight']/sum(x['weight'] for x in drops if x['kind']==row['kind'])
            value = chance*(row['qty_min']+row['qty_max'])/2*prices[row['item_id']][0]
            total += value
            if row['kind'] in ('relic', 'treasure'):
                protected += value
        data['protected'].append(protected)
        values.append(round(total,4))
    table('新版重刷掉落','关卡 不含珍玩的每胜寄售期望',enumerate(values,1))
    return values


def simulate(values):
    # Isolate the economy from party AI. Assume one lead and four equal followers.
    camp, costs = CFG['camp_progression'], CFG['buildings']
    gear, enhance = CFG['gear_recipe'], CFG['enhance']
    b, income = CFG['breakthrough'], CFG['income']
    factors = CFG['materials']['recipe_factor']
    rows = []
    milestones = []
    styles = [('休闲',15,60),('普通',60,60),('活跃',180,60),('仅离线',0,60),
              ('极限',1440,45),('囤积',60,60)]
    for name, minutes, duration in styles:
        money = wood = xp = cleared = overflow = 0
        fire = forge = level = 1
        metal = breaks = 0
        stock = dict.fromkeys(factors,0)
        # Five identical kits; -1 means nothing crafted yet.
        steps = {raw:[-1]*5 for raw in stock}
        dates = {}
        for day in range(1,181):
            wins = minutes*60//duration
            new = min(wins,100-cleared,math.ceil(minutes/30))
            old = cleared
            cleared += new
            band = int(cleared>=10)+int(cleared>=30)
            money += 24*income['gold'][band]
            hourly = round(income['wood'][band]*(1+camp['wood_bonus_pct'][fire-1]/100))
            wood += 24*hourly
            if cleared:
                xp += 24*income['time']['rate']
            gain = 2
            for stage in range(old+1,cleared+1):
                k = int(stage>10)+int(stage>30)
                money += income['clear'][k]
                xp += income['xp'][k] if stage<=50 else income['return_clear_xp'][(stage-1)%5]
                if stage%5==0:
                    gain += 2
                for index,raw in enumerate(stock):
                    if stage%5==0:
                        stock[raw] += factors[raw]*CFG['materials']['boss_first'][k]
                    elif index == ((stage-1)//5%3 if stage%5==4 else stage%5-1):
                        stock[raw] += factors[raw]*CFG['materials']['first'][k]
            overflow += max(0,metal+gain-5)
            metal = min(5,metal+gain)
            repeats = wins-new
            if repeats:
                target = max(range(cleared),key=values.__getitem__) if name=='极限' else cleared-1
                money += values[target]*repeats
                hours = duration*repeats/3600
                extra = income['time']['extraPct']/100
                xp += min(repeats*income['time']['winXp'],hours*income['time']['rate']*extra)
                wood += min(repeats*(2+fire)*2,hours*hourly*extra)
                for index,raw in enumerate(stock):
                    boss = target%5==4
                    if boss or index==(target//5%3 if target%5==3 else target%5):
                        stock[raw] += factors[raw]*hours*extra*CFG['materials']['gather'][band]*(1+camp['gather_bonus_pct'][fire-1]/100)/(3 if boss else 1)
            for raw in stock:
                stock[raw] += 8*factors[raw]*CFG['materials']['gather'][band]*(1+camp['gather_bonus_pct'][fire-1]/100)
            delay = name=='囤积' and day<=30
            blocked = set()
            if not delay:
                for building in ['fire','forge']:
                    n = fire if building=='fire' else forge
                    while n+1<len(costs[building]):
                        if building=='fire' and cleared<camp['clear_stage'][n]: break
                        if building=='forge' and fire<camp['facility_fire']['forge'][n]: break
                        if wood<costs[building][n+1]:
                            blocked.add('木材')
                            break
                        wood -= costs[building][n+1]
                        n += 1
                    if building=='fire': fire=n
                    else: forge=n
                    if n+1==len(costs[building]): dates.setdefault(building,day)
            while level<100 and xp>=CFG['xp'][level-1] and cleared:
                if level==20*(1+breaks):
                    if delay or metal<5 or money<5*b['gold'][breaks]:
                        blocked.add('秘银' if metal<5 else '金币或囤积')
                        break
                    metal -= 5
                    money -= 5*b['gold'][breaks]
                    breaks += 1
                xp -= CFG['xp'][level-1]
                level += 1
            if level==100: dates.setdefault('level',day)
            if not delay:
                for raw in stock:
                    for index in range(5):
                        while steps[raw][index]<8:
                            step=steps[raw][index]+1
                            crafting = step in (0,3,6)
                            spec = gear if crafting else enhance
                            i = step//3 if crafting else step-step//3-1
                            if level<spec['levels'][i] or (crafting and forge<i+1) or (step==8 and forge<5): break
                            price=spec['gold'][i]
                            if step: price=math.floor(price*(100-camp['forge_discount_pct'][forge])/100+0.5)
                            need=spec['material'][i]*factors[raw]
                            if stock[raw]<need or money<price:
                                blocked.add(raw if stock[raw]<need else '金币')
                                break
                            money -= price
                            stock[raw] -= need
                            steps[raw][index]=step
            progress = sum(n+1 for group in steps.values() for n in group)
            if progress==135: dates.setdefault('gear',day)
            if day in (1,3,7,14,30,60,90,180):
                rows.append([name,day,cleared,level,breaks,fire,forge,progress,int(money),int(wood),
                             *map(int,stock.values()),metal,overflow,'/'.join(sorted(blocked)) or '无或等级门槛'])
        milestones.append([name,*[dates.get(k,'超过180天') for k in ('fire','forge','level','gear')]])
    table('经济模拟结果','策略 天数 假定首通 角色等级 突破 营火 锻造坊 装备步骤共135 金币 木材 '+' '.join(factors)+' 秘银 累计溢出 当日约束',rows)
    table('模拟满级日','策略 营火 锻造坊 等级 装备',milestones)
    assert len(rows)==48 and all(min(r[8:14])>=0 for r in rows)
    print('Scenarios:',len(rows),'Peak:',values.index(max(values))+1,max(values))




def decisions():
    from scipy.stats import nbinom
    rows = []
    for cap in (8,11,14,17,20):
        for goal in {math.ceil(cap*.8),cap}:
            p = (cap-goal+1)/cap
            for count in (1,3):
                def needed(percent):
                    return count if p==1 else count+int(nbinom.ppf(percent,count,p))
                rows.append([cap,goal,count,round(count/p,3),needed(.5),needed(.9),round(count/p/20,3)])
    table('资质洗练敏感性','品质上限 单项目标 项数 平均单项尝试 中位次数 九成次数 按周20次折周',sorted(rows))
    costs = []
    for pct in (50,70,80):
        for promotion in (100,500,1000):
            for fee in (CFG['market']['recruit'],CFG['market']['direct']):
                net = fee+promotion*(1-pct/100)
                costs.append([pct,promotion,fee,round(net),round(net/2,1)])
    table('解雇返还敏感性','升品退还百分比 假定升品等价金 招募金 一次招退净金 两次同档重抽时单次等价金',costs)
    # One hypothetical new item with a 50% material discount at promotion.
    equipment = []
    for raw,factor in CFG['materials']['recipe_factor'].items():
        for q in range(3):
            units = CFG['gear_recipe']['material'][:q+1]
            paid = units[0]*factor+sum(math.ceil(n*factor/2) for n in units[1:])
            equipment.append([raw,q,paid,sum(units)*factor,paid,0])
    table('装备退还样例','材料 品阶 首制原价升品半价实付 原价全退风险值 建议返还 免费部分返还',equipment)


if __name__ == '__main__':
    decisions()
    simulate(audit(export()))
