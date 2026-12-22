"""Read the 25-character design, verify budgets and draw its local balance report."""
from __future__ import annotations

from itertools import accumulate
from pathlib import Path
import html
import json
import math
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/gameplay/progression/curves"
CLASSES = {"战": "战士", "坦": "坦克", "法": "法师", "牧": "牧师", "射": "射手"}
COLORS = ["#9b493e", "#356ba0", "#7752a1", "#297052", "#966214"]
SHADES = ["#3373a0", "#b2592a", "#2b7958", "#894e8b", "#544e45"]
RATE = re.compile(r"(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%([AH]?)")
def config(key):
    return json.loads((ROOT / "data/progression" / (key + ".json")).read_text(encoding="utf-8"))


BOOK = json.loads((ROOT / "data/five_class.json").read_text(encoding="utf-8"))
CHARACTERS = json.loads((ROOT / "data/characters.json").read_text(encoding="utf-8"))
STATS = {row["label"]: row for row in BOOK["heroes"].values()}
NAMES = {key: CHARACTERS[row["character_id"]]["name"] for key,row in STATS.items()}
KITS = {key: row["kit"] for key,row in STATS.items()}
XP = BOOK["xp"]
LEVELS = range(1,len(XP)+2)
XP_SUM = [0,*accumulate(XP)]
BREAKS = BOOK["breakthrough"]["gold"]
IDLE_G = BOOK["income"]["gold"]
BLD = {row[0]: row[1:] for row in BOOK["buildings"].values()}
PRICES = config("gear_prices")
GEAR = config("gear_attributes")
CAREER = config("careers")
TREE = config("talents")
APTITUDE = BOOK["income"]["aptitude"]


def panel(key, level, rounded=True):
    row = STATS[key]
    n = level - 1
    stats = []
    for field in ["hp","atk"]:
        linear, quadratic = BOOK["growth"][field]
        extra = max(0, level - BOOK["growth"]["late_start"])
        result = row[field]*(1+linear*n+quadratic*n*n+BOOK["growth"]["late_cubic"]*extra**3)
        stats.append(math.floor(result+0.5) if rounded else result)
    role = next(role for role in BOOK["roles"].values() if role["name"] == row["role"])
    return [*stats, row["armor"] + n//10 * role["armor_step"]]


def coeff(key, slot, rank, index=0):
    x,y,unit = RATE.findall(KITS[key][slot])[index]
    return float(x) + (float(y)-float(x))*(rank-1)/4, unit


def value(key, slot, level, rank, index=0):
    if not rank:
        return 0
    rate, unit = coeff(key,slot,rank,index)
    hp, atk, _ = panel(key,level)
    return rate*({"A":atk, "H":hp}.get(unit,100))/100


def verify():
    assert len(STATS) == len(set(NAMES.values())) == 25
    assert len(XP) == 99 and XP_SUM[-1] == 1000000
    assert [XP_SUM[i-1] for i in (20,40,60,80,90)] == [2000,12500,50000,200000,450000]
    assert all(a < b for a,b in zip(XP,XP[1:]))
    assert sum(map(sum, BLD.values())) == 386000
    for row in BLD.values():
        assert all(b - a <= c - b for a, b, c in zip(row, row[1:], row[2:]))
    assert len(BLD["营火"]) == 30 and all(len(row) == 10 for name, row in BLD.items() if name != "营火")
    assert len(BREAKS) == len(BOOK["breakthrough"]["levels"]) == 4
    assert len(PRICES["gold_max"]) == len(APTITUDE["stone_costs"]) + 1 == 5
    assert all(kit["handler"] in BOOK["heroes"] for kit in CAREER["kits"].values())
    for key, row in STATS.items():
        assert all(row["kit"].values())
        for slot in ("tech","ult"):
            matches = RATE.findall(row["kit"][slot])
            assert matches and [[float(a),float(b)] for a,b,_ in matches] == row["rates"][slot], (key,slot)
        for lv in range(2,101):
            assert all(a <= b for a,b in zip(panel(key,lv-1),panel(key,lv)))
    return {"xp":XP_SUM[-1], "wood":sum(map(sum,BLD.values()))}


def style():
    names = {font.name for font in font_manager.fontManager.ttflist}
    font = next((n for n in ["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"] if n in names), None)
    if font is None:
        path=ROOT/"assets/fonts/wenkai/LXGWWenKai-Regular.ttf"
        font_manager.fontManager.addfont(path)
        font=font_manager.FontProperties(fname=path).get_name()
    plt.rcParams.update({"font.family":font,"font.size":10,"axes.unicode_minus":False,
                         "axes.spines.top":False,"axes.spines.right":False,
                         "figure.facecolor":"#faf9f4","axes.facecolor":"#faf9f4",
                         "axes.edgecolor":"#b3bfbc","text.color":"#21363b","axes.labelcolor":"#334d50",
                         "legend.frameon":False, "axes.titlelocation":"left"})


def save(fig,name):
    for ax in fig.axes:
        ax.grid(axis="y",alpha=.19)
        ax.set_axisbelow(True)
    fig.savefig(OUT/name,dpi=145,bbox_inches="tight",pad_inches=.22)
    plt.close(fig)


def draw_growth():
    fig,axes=plt.subplots(5,2,figsize=(10,12),layout="constrained")
    for i,(prefix,role) in enumerate(CLASSES.items()):
        for column,field in enumerate(["生命","攻击"]):
            ax=axes[i,column]
            for j in range(5):
                k=prefix+f"{j+1:02}"
                ax.plot(LEVELS,[panel(k,l)[column] for l in LEVELS],label=NAMES[k],color=SHADES[j],lw=1.8,ls=["-","--","-.",":","-"][j],
                        marker="o" if j==4 else None,markevery=6,ms=2.5)
            ax.set_title(role+" · "+field)
            ax.set_xticks([1,20,40,60,80,100])
            if column==0: ax.legend(ncol=5,fontsize=7,loc="upper left",columnspacing=.6,handlelength=1.2)
            if i==4: ax.set_xlabel("角色等级")
    fig.suptitle("25 套技能模板的基础值　|　不计资质与装备",fontsize=17)
    save(fig,"growth.png")


def draw_costs():
    fig,axs=plt.subplots(2,2,figsize=(10,6.4),layout="constrained")
    for ax,seq,title,label in [(axs[0,0],XP,"下一级需要多少经验","经验"),(axs[0,1],XP_SUM,"升到该级累计经验","经验")]:
        ax.plot(range(1,len(seq)+1),seq,color=COLORS[1],marker=".",ms=3)
        ax.set(xlabel="角色等级",ylabel=label,title=title)
    ax = axs[1,0]
    nodes = BOOK["breakthrough"]["levels"]
    ax.step(LEVELS, [sum(x for node, x in zip(nodes, BREAKS) if level > node) for level in LEVELS],
            where="post", color=COLORS[3])
    ax.set(xlabel="角色等级", ylabel="累计金币", title="单人突破")
    ax = axs[1,1]
    time = BOOK["income"]["time"]
    hours = range(25)
    full = time["fullHours"]
    ax.plot(hours, [IDLE_G[0] * (min(h, full) + max(0, h - full) * time["slow"] / time["rate"]) for h in hours],
            color=COLORS[0])
    ax.set(xlabel="同一天累计挂机小时", ylabel="金币", title="单队基础产出（未计通关速度）")
    save(fig, "level-costs.png")
    fig, axs = plt.subplots(1, 2, figsize=(10, 3.8), layout="constrained")
    for i, (raw, label) in enumerate([("weapon", "铁锭"), ("armor", "兽皮"), ("trinket", "星尘")]):
        axs[0].plot(range(11), [cumulative(PRICES["units_max"][-1], r) * PRICES["factor"][raw] for r in range(11)],
                    color=COLORS[i], marker="o", label=label)
    axs[0].set(xlabel="强化等级", ylabel="累计原料", title="金装三部位强化")
    axs[0].legend()
    for i, (raw, label) in enumerate([("iron", "铁锭"), ("hide", "兽皮"), ("dust", "星尘")]):
        rates = [BOOK["materials"]["gather"][0] * BOOK["materials"]["yield_factor"][raw] * (1 + n / 100)
                 for n in BOOK["camp_progression"]["gather_bonus_pct"]]
        axs[1].plot(range(1, len(rates) + 1), rates, color=COLORS[i], label=label)
    axs[1].set(xlabel="营火等级", ylabel="每小时基础采集量", title="前十关 · 每次选一种原料")
    axs[1].legend()
    save(fig, "materials.png")


def cumulative(price, rank):
    return math.ceil(price * (rank ** 4 + 20 * rank) / 10200)


def draw_skills():
    fig,axs=plt.subplots(2,3,figsize=(11,6),layout="constrained")
    for ax, (job, row) in zip(axs.flat, BOOK["roles"].items()):
        for i, branch in enumerate(CAREER["classes"][job]["branches"]):
            key = BOOK["heroes"][CAREER["kits"][branch]["handler"]]["label"]
            for j, (slot, name, ranks) in enumerate([("tech", "战技", [3, 4, 5]), ("ult", "大招", [4, 5])]):
                ax.plot(ranks, [value(key, slot, 100, r) for r in ranks], marker="o", ls=["-", "--"][j],
                        label=branch.split(".")[-1].upper()+" · "+name, color=COLORS[2*i+j])
        ax.set(xticks=[3,4,5], xticklabels=["蓝","紫","金"], ylabel="点", title=row["name"])
        ax.legend(fontsize=8)
    axs[1,2].axis("off")
    axs[1,2].text(0,.8,"100 级 · 只计基础属性\n\n仅取第一段随品质成长的数值。\n伤害未扣除护甲。",va="top")
    save(fig,"skills.png")


def draw_equipment():
    fig,axs=plt.subplots(2,2,figsize=(10,6.4),layout="constrained")
    for q, label in enumerate("白绿蓝紫金"):
        item = GEAR["rogue"]
        axs[0,0].plot(range(11), [item["base"][q] + item["growth"][q]*r for r in range(11)],
                      marker=".", label=label, color=COLORS[q])
        axs[0,1].plot(range(11), [cumulative(PRICES["gold_max"][q], r) for r in range(11)],
                      marker=".", label=label, color=COLORS[q])
    axs[0,0].set(xlabel="强化等级", ylabel="攻击", title="战士武器")
    axs[0,1].set(xlabel="强化等级", ylabel="累计金币", title="单件强化")
    for ax in axs[0]:
        ax.legend()
    axs[1,0].bar(list("绿蓝紫金"), list(accumulate(APTITUDE["stone_costs"])), color=COLORS[1:])
    axs[1,0].set(ylabel="累计升品石", title="单人从白色升品")
    for i,(name,seq) in enumerate(BLD.items()):
        axs[1,1].plot(range(1,len(seq)+1),list(accumulate(seq)),ls=["-","--","-.",":","--"][i],marker=["o","s","^","D","x"][i],ms=4,color=COLORS[i],label=name)
    axs[1,1].set(xticks=[1,5,10,15,20,25,30],xlabel="建筑等级",ylabel="累计木材",title="四种建筑的累计木材");axs[1,1].legend(fontsize=8,ncol=2)
    save(fig,"other-costs.png")


def draw_scenarios():
    fig, axes = plt.subplots(1,2,figsize=(10,3.6),layout="constrained")
    wins = range(1, 181)
    rule = BOOK["income"]["time"]
    axes[0].plot(wins, [w * rule["repeatCeil"] // (w + rule["halfWins"]) for w in wins], color=COLORS[1])
    axes[0].set(xlabel="本队当日重刷胜场", ylabel="每人累计经验", title="手动重刷")
    for band in config("stage_drops")["bands"]:
        chance = band["weights"][4] / 30000
        if chance:
            axes[1].plot(range(31), [100 * (1 - (1 - chance) ** (60*d)) for d in range(31)],
                         label=f'第 {band["stage"]} 关起')
    axes[1].set(xlabel="每天 10 小时 · 天", ylabel="至少出一件的概率（%）", title="单队指定职业金武器")
    axes[1].legend()
    save(fig,"idle-reference.png")


def write_browser():
    heroes = BOOK["heroes"]
    aptitude = (ROOT / "scripts/models/roster/hero_aptitude.gd").read_text(encoding="utf-8")
    caps = json.loads(re.search(r"^const CAPS := (\[.+\])", aptitude, re.M).group(1))
    options = "".join(f'<option value="{key}">{html.escape(NAMES[row["label"]])}</option>'
                      for key, row in heroes.items())
    charts = "".join(f'<details><summary>{title}</summary><img loading="lazy" src="{name}.png" alt="{title}"></details>'
                     for name, title in [("growth","模板基础属性"), ("level-costs","经验、突破与挂机"),
                                         ("skills","职业分支技能"), ("materials","材料消耗和产量"),
                                         ("other-costs","装备、升品与营地"), ("idle-reference","重刷与掉落")])
    payload = {
        "heroes": {key: {k: h[k] for k in ("hp", "atk", "armor", "kit", "reach", "interval")}
                   for key, h in heroes.items()},
        "jobs": {hero: key for key, role in BOOK["roles"].items() for hero in role["ids"]},
        "roles": {key: [role["name"], role["armor_step"]] for key, role in BOOK["roles"].items()},
        "branches": {key: row["branches"] for key, row in CAREER["classes"].items()},
        "kits": CAREER["kits"], "xp": XP_SUM, "breaks": BOOK["breakthrough"],
        "points": [TREE["level_step"], TREE["per_break"], TREE["per_quality"]],
        "caps": caps, "stones": [0, *accumulate(APTITUDE["stone_costs"])],
        "growth": {k: BOOK["growth"][k] for k in ("hp", "atk", "late_start", "late_cubic")},
        "gear": GEAR, "prices": PRICES,
    }
    page = r"""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>远征旅团 · 角色养成</title>
<style>
*{box-sizing:border-box}body{background:#f3f0e9;color:#193b34;font:15px/1.75 "Microsoft YaHei",sans-serif;margin:0}
main{max-width:1000px;margin:auto;padding:20px}h1{font:700 30px SimSun,serif;margin:10px 0 18px}h2{font-size:18px;margin:0}
section,details{background:#fffef9;border:1px solid #deded5;border-radius:12px;padding:18px 24px;margin:12px 0}
.controls,.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(185px,1fr));gap:14px}
label,span{display:block;color:#526860}select,input{font:inherit;width:100%;accent-color:#195749;color:#164236}
select{border:1px solid #bfcfc4;background:white;border-radius:6px;padding:5px}
b{font-size:22px;color:#195749}strong{color:#a94f31}p{margin:6px 0}svg,img{width:100%;display:block}
summary{cursor:pointer;font-weight:bold}.header{display:flex;gap:18px;align-items:center;justify-content:space-between}.header select{width:auto}
small{color:#63716a}#kit{margin-top:10px}#kit b{font-size:15px}#kit p{border-top:1px solid #ece9df;padding-top:6px}
@media(max-width:600px){.controls,.stats{grid-template-columns:1fr 1fr}section,details{padding:12px}main{padding:10px}svg text{font-size:21px}}
</style><main><h1>角色养成</h1><section class="controls">
<label>角色<select id="hero">OPTIONS</select></label><label>品质<select id="tier"></select></label>
<label>职业<select id="branch"></select></label><label>角色等级　<strong id="lv"></strong><input id="level" type="range" min="1" max="100" value="60"></label>
<label>三项资质各　<strong id="amount"></strong><input id="apt" type="range" min="1" max="17" value="9"></label>
<label>三件装备<select id="quality"><option>未穿戴</option></select></label>
<label>强化　<strong id="rank"></strong><input id="enh" type="range" min="0" max="10" value="4"></label>
<label>天赋点上限　<b id="talents"></b></label></section>
<section><div class="stats" id="stats"></div><p id="costs"></p><small>按升到当前等级所需的最低突破次数计算。属性含资质和三件装备，未计天赋、套装、附魔和战斗增益。</small>
<div id="kit"></div></section><section><div class="header"><h2>随等级变化</h2><select aria-label="曲线" id="metric"></select></div>
<svg id="chart" viewBox="0 0 800 204" role="img" aria-label="一至一百级数值变化"></svg><p id="value"></p></section>
CHARTS</main><script>
const data=PAYLOAD
const el=id=>document.getElementById(id), fmt=n=>n.toLocaleString("zh-CN"), val=id=>+el(id).value
const labels=["生命","攻击","护甲","累计经验","累计突破金币","战技首段","大招首段"]
for (const name of "白绿蓝紫金") for(const id of ["tier","quality"])el(id).add(new Option(name))
for (const name of labels)el("metric").add(new Option(name))
el("tier").selectedIndex=3;el("quality").selectedIndex=4
function draw(event){
 const job=data.jobs[el("hero").value],role=data.roles[job],q=el("tier").selectedIndex,l=val("level")
 const prev=el("branch").selectedIndex
 el("branch").replaceChildren(new Option(role[0],job))
 if(q>=2)data.branches[job].forEach((key,i)=>el("branch").add(new Option(role[0]+" · "+String.fromCharCode(65+i),key)))
 el("branch").selectedIndex=prev<0||event?.target===el("hero")?(q>=2?1:0):Math.min(prev,el("branch").options.length-1)
 const chosen=el("branch").value,cls=data.kits[chosen],h=data.heroes[cls.handler],promoted=chosen!==job
 const tech=q>=1?q+1:0,ult=promoted&&q>=3?q+1:0,g=el("quality").selectedIndex-1
 el("enh").disabled=g<0;el("apt").max=data.caps[q]
 const a=val("apt"),r=g<0?0:val("enh")
 el("lv").textContent=l;el("rank").textContent=g<0?"—":"+"+r;el("amount").textContent=a+" / "+data.caps[q]
 const ready=level=>data.breaks.levels.filter(n=>level>n).length
 const [step,perBreak,perQuality]=data.points
 el("talents").textContent=Math.floor(l/step)+ready(l)*perBreak+q*perQuality
 const flat=key=>g<0?0:data.gear[key].base[g]+r*data.gear[key].growth[g]
 const scale=(key,n)=>h[key]*(1+data.growth[key][0]*n+data.growth[key][1]*n*n+data.growth.late_cubic*Math.max(0,n+1-data.growth.late_start)**3)
 const interpolate=(left,right,rank)=>+left+(+right-left)*(rank-1)/4
 const formula=/(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%([AH]?)/g
 const series=data.xp.map((xp,n)=>{
   const stat=(base,key)=>Math.round(base*(1+a*.005)+flat(key)+1e-9)
   const hp=stat(scale("hp",n),"armor"),atk=stat(scale("atk",n),job),armor=stat(h.armor+Math.floor(n/10)*role[1],"trinket")
   function first(key,rank){
     if(!rank)return 0
     const [,left,right,kind]=[...h.kit[key].matchAll(formula)][0]
     return Math.round(interpolate(left,right,rank)*(kind==="H"?hp:kind==="A"?atk:100)/100)
   }
   return [hp,atk,armor,xp,data.breaks.gold.slice(0,ready(n+1)).reduce((a,b)=>a+b,0),first("tech",tech),first("ult",ult)]
 })
 const stats=series[l-1]
 el("stats").innerHTML=stats.slice(0,3).map((v,i)=>"<span>"+labels[i]+"　<b>"+fmt(v)+"</b></span>").join("")+"<span>攻击间隔　<b>"+h.interval+"</b> 秒</span>"
 const price=g<0?0:3*Math.ceil(data.prices.gold_max[g]*(r**4+20*r)/10200)
 el("costs").textContent="累计经验 "+fmt(stats[3])+"　突破 "+fmt(stats[4])+" 金币　升品石 "+data.stones[q]+"　强化 "+fmt(price)+" 金币"
 el("kit").replaceChildren()
 for(const [name,key,rank] of [["普攻","basic",1],["战技","tech",tech],["大招","ult",ult],["被动","passive",+promoted]]){
  const row=document.createElement("p"),tag=document.createElement("b")
  tag.textContent=name+(rank>1?" "+rank+" 阶":"")+"　"
  let line=h.kit[key].replace(formula,(_,x,y,u)=>Number(interpolate(x,y,rank).toFixed(2))+"%"+u).replaceAll("%A","% 攻击").replaceAll("%H","% 生命")
  if(!rank)line=key==="tech"?"绿色开放":key==="ult"?"紫色且已转职开放":"转职开放"
  else if(key==="basic"&&cls.heal_bp)line="治疗量为攻击的 "+cls.heal_bp/100+"%"
  row.append(tag,line);el("kit").append(row)
 }
 const k=el("metric").selectedIndex, max=Math.max(1,...series.map(row=>row[k])),x=i=>88+i*6.9,y=v=>166-145*v/max
 const svg=[0,.5,1].map(p=>'<path d="M88 '+y(max*p)+'H774" stroke="#dedfd6"/><text x="80" y="'+(y(max*p)+5)+'" text-anchor="end">'+fmt(Math.round(p*max))+'</text>').join("")
 el("chart").innerHTML=svg+[1,20,40,60,80,100].map(i=>'<text x="'+x(i-1)+'" y="192" text-anchor="middle">'+i+'</text>').join("")+
 '<path fill="none" stroke="#126453" stroke-width="3" d="M88 '+y(series[0][k])+series.map((row,i)=>" H"+x(i)+" V"+y(row[k])).join("")+'"/><circle cx="'+x(l-1)+'" cy="'+y(stats[k])+'" r="6" fill="#ab512e"/>'
 el("value").textContent=l+" 级　"+labels[k]+" "+fmt(stats[k])+(k>4?"　按第一段成长倍率折算，未计护甲或触发条件。":"")
}
document.querySelectorAll("input,select").forEach(item=>item.oninput=draw)
draw()
</script></html>"""
    (OUT/"index.html").write_text(page.replace("OPTIONS", options).replace("CHARTS", charts).replace(
        "PAYLOAD", json.dumps(payload, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")), encoding="utf-8", newline="\n")


def main():
    report=verify()
    style()
    OUT.mkdir(exist_ok=True)
    draw_growth()
    draw_costs()
    draw_skills()
    draw_equipment()
    draw_scenarios()
    write_browser()
    print("25 heroes, 50 ranked skills, 2500 level rows; budgets", report)


if __name__=="__main__":
    main()
