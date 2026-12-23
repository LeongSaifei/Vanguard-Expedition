"""Build the career reference from the same kit bindings used by the game."""
from __future__ import annotations

from itertools import accumulate
from pathlib import Path
import json
import math
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/gameplay/progression/curves"
COLORS = ["#9b493e", "#356ba0", "#7752a1", "#297052", "#966214"]
RATE = re.compile(r"(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%([AH]?)")
def config(key):
    return json.loads((ROOT / "data/progression" / (key + ".json")).read_text(encoding="utf-8"))


BOOK = json.loads((ROOT / "data/five_class.json").read_text(encoding="utf-8"))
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
ROUTES = {job: [job, *cfg["branches"]] for job, cfg in CAREER["classes"].items()}
STATS = {key: BOOK["heroes"][CAREER["kits"][key]["handler"]] for keys in ROUTES.values() for key in keys}
KITS = {key: row["kit"] for key, row in STATS.items()}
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
    assert set(ROUTES) == set(BOOK["roles"]) and len(ROUTES) == 5
    assert set(STATS) == set(CAREER["kits"]) and len(STATS) == 15
    for job, routes in ROUTES.items():
        assert len(routes) == 3 and all(CAREER["kits"][k]["handler"] in BOOK["roles"][job]["ids"] for k in routes)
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
            if slot == "ult" and key in ROUTES:
                continue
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
    for i, (job, routes) in enumerate(ROUTES.items()):
        role = BOOK["roles"][job]["name"]
        for column,field in enumerate(["生命","攻击"]):
            ax=axes[i,column]
            for j, k in enumerate(routes):
                ax.plot(LEVELS, [panel(k,l)[column] for l in LEVELS], label=STATS[k]["duty"],
                        color=COLORS[j], lw=1.8, ls=["-","--","-."][j])
            ax.set_title(role+" · "+field)
            ax.set_xticks([1,20,40,60,80,100])
            if column==0: ax.legend(ncol=3,fontsize=8,loc="upper left",columnspacing=.6,handlelength=1.2)
            if i==4: ax.set_xlabel("角色等级")
    fig.suptitle("五职业与转职分支　|　不计资质与装备",fontsize=17)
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
            key = branch
            for j, (slot, name, ranks) in enumerate([("tech", "战技", [3, 4, 5]), ("ult", "大招", [4, 5])]):
                ax.plot(ranks, [value(key, slot, 100, r) for r in ranks], marker="o", ls=["-", "--"][j],
                        label=STATS[branch]["duty"]+" · "+name, color=COLORS[2*i+j])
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
    aptitude = (ROOT / "scripts/models/roster/hero_aptitude.gd").read_text(encoding="utf-8")
    caps = json.loads(re.search(r"^const CAPS := (\[.+\])", aptitude, re.M).group(1))
    priest = (ROOT / "scripts/battle_core/pve_v2/priest.gd").read_text(encoding="utf-8")
    heal_interval = float(re.search(r"^const INTERVAL := ([0-9.]+)", priest, re.M).group(1))
    kits = {}
    for job, routes in ROUTES.items():
        for key in routes:
            h = STATS[key]
            skills = ("basic", "tech") if key == job else ("basic", "tech", "ult", "passive")
            kits[key] = {k: h[k] for k in ("hp", "atk", "armor", "duty", "interval", "reach")}
            kits[key]["kit"] = {k: h["kit"][k] for k in skills}
            kits[key]["cues"] = {k: h["skill_cues"][k] for k in skills}
            if "heal_bp" in CAREER["kits"][key]:
                kits[key]["interval"] = heal_interval
                kits[key]["cues"]["basic"] = "普通治疗"
                kits[key]["kit"]["basic"] = f'回复攻击的 {CAREER["kits"][key]["heal_bp"]/100:g}%'
    charts = "".join(f'<details><summary>{title}</summary><img loading="lazy" src="{name}.png" alt="{title}"></details>'
                     for name, title in [("growth","职业与转职属性"), ("level-costs","经验、突破与挂机"),
                                         ("skills","职业分支技能"), ("materials","材料消耗和产量"),
                                         ("other-costs","装备、升品与营地"), ("idle-reference","重刷与掉落")])
    payload = {
        "routes": ROUTES, "kits": kits,
        "tickets": APTITUDE["ticket_costs"],
        "roles": {key: [role["name"], role["armor_step"]] for key, role in BOOK["roles"].items()},
        "xp": XP_SUM, "breaks": BOOK["breakthrough"],
        "points": TREE,
        "caps": caps, "stones": [0, *accumulate(APTITUDE["stone_costs"])],
        "growth": {k: BOOK["growth"][k] for k in ("hp", "atk", "late_start", "late_cubic")},
        "gear": GEAR, "prices": PRICES,
    }
    page = r"""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>远征旅团 · 职业与转职</title>
<style>
*{box-sizing:border-box}body{background:#f4f1e9;color:#203931;font:15px/1.55 "Microsoft YaHei",sans-serif;margin:0}
main{max-width:1100px;margin:auto;padding:24px}h1,h2,h3{font-family:SimSun,serif;margin:0}h1{font-size:29px}h2{font-size:21px}label{display:block}button,select,input{font:inherit;color:inherit;cursor:pointer;accent-color:#236451}
section,details{background:#fffef9;border:1px solid #deded1;padding:20px;border-radius:12px;margin-top:14px}
nav,header,.header,#jobs{display:flex;align-items:center;justify-content:space-between;gap:8px}header{padding:12px 0 18px}
#jobs{background:#193e36;border-radius:10px;padding:6px;gap:4px}button{background:none;border:0;padding:11px;border-radius:7px}
#jobs button{color:#f2eddb;flex:1;font-size:18px;font-family:SimSun,serif;font-weight:bold}
#jobs button[aria-pressed=true]{background:#f5dfad;color:#273e35}
#routes,.stats,.controls{display:grid;gap:12px}#routes{grid-template-columns:repeat(3,1fr);margin:12px 0 0}
#routes button{border:1px solid #d8d8c8;background:#fffef9;text-align:left;padding:13px 18px}
#routes button[aria-pressed=true]{border-color:#236451;background:#e2eee4;box-shadow:inset 4px 0 #236451}
#routes button:disabled{cursor:default;background:#ebeae2;color:#747870}button:not(:disabled):hover{outline:2px solid #b8894a}
#routes b{font-size:19px;display:block;font-family:SimSun,serif}small,summary,span,label{color:#5e7066}small{font-size:13px}
.layout{display:grid;grid-template-columns:245px 1fr;gap:14px}.layout section{min-width:0}label+label{margin-top:9px}
input,select{width:100%;display:block}input{margin:4px 0}select{border:1px solid #d3d8cd;background:#fffef9;border-radius:6px;padding:5px}
label strong{float:right;color:#865526}.header select{width:auto}.stats{grid-template-columns:repeat(5,1fr);gap:6px;margin:14px 0}
.stats span{background:#f4f3ea;padding:8px;border-radius:6px;font-size:13px}.stats b{display:block;font-size:19px;color:#173e35}
#kit p{display:grid;grid-template-columns:86px 105px 1fr;align-items:baseline;gap:8px;border-top:1px solid #e3e4d9;padding:12px 0;margin:0}
#tree h3{margin-top:16px;font-size:16px}#tree ul{display:grid;padding:0;grid-template-columns:repeat(auto-fit,minmax(225px,1fr));gap:8px;list-style:none}
#tree li{padding:12px;background:#f6f4ec;border-radius:6px}#tree li span,#tree li small{display:block}
#kit b{color:#25624d}#kit .locked{color:#857d6d}svg,img{display:block;width:100%}summary{font-weight:bold;cursor:pointer}
#costs{font-size:13px;background:#f6efe0;border-radius:6px;padding:10px 12px;margin:6px 0 0}#costs strong{color:#8c502f}
p{margin:6px 0}#value{color:#226556}#unlock{font-size:13px;color:#81522b}
@media(max-width:760px){main,section,details{padding:12px}.layout{display:block}.controls{grid-template-columns:1fr 1fr}label+label{margin:0}#jobs button{padding:10px 0;font-size:16px}#routes{gap:5px}#routes button{padding:9px}#routes b{font-size:16px}.stats{grid-template-columns:repeat(3,1fr)}#kit p{grid-template-columns:75px 1fr;gap:2px}#kit p span:last-child{grid-column:1/-1}header small{display:none}svg text{font-size:21px}}
</style><main>
<header><h1>职业与转职</h1><small>远征旅团　 /　 成员养成</small></header>
<nav id="jobs" aria-label="基础职业"></nav><div id="routes" role="group" aria-label="转职路线"></div>
<div class="layout"><section><div class="controls">
<label>品质<select id="tier"></select></label>
<label>等级<strong id="lv"></strong><input id="level" type="range" min="1" max="100" value="60"></label>
<label>生命资质<strong id="hpValue"></strong><input id="hp" type="range" min="1" value="9"></label>
<label>攻击资质<strong id="atkValue"></strong><input id="atk" type="range" min="1" value="9"></label>
<label>护甲资质<strong id="defValue"></strong><input id="def" type="range" min="1" value="9"></label>
<label>装备品质 · 三件<select id="quality"><option>未穿戴</option></select></label>
<label>强化<strong id="rank"></strong><input id="enh" type="range" min="0" max="10" value="4"></label>
</div></section>
<section><div class="header"><h2 id="career"></h2><span id="unlock"></span></div>
<div class="stats" id="stats"></div><div id="kit"></div><p id="costs"></p></section></div>
<details><summary id="talentTitle">天赋</summary><div id="tree"></div></details>
<section><div class="header"><h2>成长曲线</h2><select aria-label="曲线" id="metric"></select></div>
<svg id="chart" viewBox="0 0 800 204" role="img" aria-label="一至一百级数值变化"></svg><p id="value"></p>
<small>含资质与装备基础属性，未加天赋、套装和附魔。突破按到达当前等级所需次数计算。</small></section>
CHARTS</main><script>
const data=PAYLOAD
const el=id=>document.getElementById(id), fmt=n=>n.toLocaleString("zh-CN"), val=id=>+el(id).value
const labels=["生命","攻击","护甲","累计经验","累计突破金币","战技首段","大招首段"]
for (const name of "白绿蓝紫金") for(const id of ["tier","quality"])el(id).add(new Option(name))
for (const name of labels)el("metric").add(new Option(name))
el("tier").selectedIndex=3;el("quality").selectedIndex=4
let job=Object.keys(data.routes)[0], route=0
function switcher(id,choices,choose){
 for(const [key,label] of choices){
  const b=document.createElement("button")
  b.type="button"; b.value=key; b.textContent=label
  b.onclick=()=>{choose(key);draw()}
  el(id).append(b)
 }
}
switcher("jobs",Object.entries(data.roles).map(([key,r])=>[key,r[0]]),key=>{job=key;route=0})
switcher("routes",[0,1,2].map(i=>[i,""]),i=>route=i)
function pools(level,quality,breaks,branch){
 const cfg=data.points, cap=cfg.caps[quality]
 return Object.entries(cfg.unlock).map(([key,start])=>{
   if(breaks<start||(start>=2&&!branch))return 0
   if(breaks===4)return level>=85+5*start?cap:cap-1
   if(key==="basic")return breaks?cfg.basic_points[breaks-1][quality]:Math.min(2,Math.floor(level/10))
   const curve=cfg.catch_up[key],i=Math.min(curve.length-1,Math.max(0,Math.floor(level/10)-2*start))
   return curve[i]+Math.floor((cap-7)*i/(curve.length-1))
 })
}
function draw(){
 const role=data.roles[job],q=el("tier").selectedIndex,l=val("level")
 const ready=level=>data.breaks.levels.filter(n=>level>n).length\n const breaks=ready(l)\n if(breaks<2)route=0
 for(const b of el("jobs").children)b.setAttribute("aria-pressed",b.value===job)
 data.routes[job].forEach((key,i)=>{
  const b=el("routes").children[i],hint=document.createElement("small"),title=document.createElement("b")
  b.disabled=i>0&&breaks<2;b.setAttribute("aria-pressed",route===i)
  hint.textContent=i?(breaks<2?"突破两次可转职":"转职"):"基础职业"
  title.textContent=data.kits[key].duty
  b.replaceChildren(hint,title)
 })
 const chosen=data.routes[job][route],h=data.kits[chosen],promoted=route>0
 const tech=+(breaks>=1),ult=+(promoted&&breaks>=3),g=el("quality").selectedIndex-1
 el("enh").disabled=g<0
 for(const key of ["hp","atk","def"]){
  el(key).max=data.caps[q]
  el(key+"Value").textContent=val(key)+" / "+data.caps[q]
 }
 const r=g<0?0:val("enh")
 el("lv").textContent=l;el("rank").textContent=g<0?"—":"+"+r
 el("career").textContent=role[0]+" · "+h.duty
 el("unlock").textContent=breaks<1?"首次突破开启战技":breaks<2?"突破两次可转职":!promoted?"可选择转职":breaks<3?"突破三次开启大招":"已转职"
 const budgets=pools(l,q,breaks,promoted),points=budgets.reduce((a,b)=>a+b,0)
 el("talentTitle").textContent="各技能天赋点"
 el("tree").textContent=budgets.map((p,i)=>["普攻","战技","被动","大招"][i]+" "+p).join("　")
 const flat=key=>g<0?0:data.gear[key].base[g]+r*data.gear[key].growth[g]
 const scale=(key,n)=>h[key]*(1+data.growth[key][0]*n+data.growth[key][1]*n*n+data.growth.late_cubic*Math.max(0,n+1-data.growth.late_start)**3)
 const interpolate=(left,right,rank)=>+left+(+right-left)*(rank-1)/4
 const formula=/(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%([AH]?)/g
 const series=data.xp.map((xp,n)=>{
   const stat=(base,key,apt)=>Math.round(base*(1+val(apt)*.005)+flat(key)+1e-9)
   const hp=stat(scale("hp",n),"armor","hp"),atk=stat(scale("atk",n),job,"atk"),armor=stat(h.armor+Math.floor(n/10)*role[1],"trinket","def")
   function first(key,rank){
     if(!rank)return 0
     const [,left,right,kind]=[...h.kit[key].matchAll(formula)][0]
     return Math.round(interpolate(left,right,rank)*(kind==="H"?hp:kind==="A"?atk:100)/100)
   }
   return [hp,atk,armor,xp,data.breaks.gold.slice(0,ready(n+1)).reduce((a,b)=>a+b,0),first("tech",+(ready(n+1)>=1)),first("ult",+(promoted&&ready(n+1)>=3))]
 })
 const stats=series[l-1]
 el("stats").innerHTML=[...stats.slice(0,3),h.interval+" 秒",h.reach+" 格"].map((v,i)=>"<span>"+[...labels.slice(0,3),"攻击间隔","射程"][i]+"<b>"+fmt(v)+"</b></span>").join("")
 const scaled=amount=>Math.ceil(amount*(r**4+20*r)/10200)
 const price=g<0?0:3*scaled(data.prices.gold_max[g])
 const materials=["weapon","armor","trinket"].map((slot,i)=>["铁锭","兽皮","星尘"][i]+" "+fmt(g<0?0:scaled(data.prices.units_max[g])*data.prices.factor[slot])).join("　")
 const tree="分技能独立计点"
 el("costs").innerHTML="<strong>天赋 "+points+" 点</strong>　"+tree+"　·　突破 "+ready(l)+" 次<br>累计经验 "+fmt(stats[3])+"　突破 "+fmt(stats[4])+" 金币　升品石 "+data.stones[q]+"<br>强化 "+fmt(price)+" 金币　"+materials+"<br>洗练锁定 0 / 1 / 2 项　"+data.tickets.join(" / ")+" 符"
 el("kit").replaceChildren()
 for(const [name,key,rank] of [["普攻","basic",1],["战技","tech",tech],["被动","passive",+promoted],["大招","ult",ult]]){
  const row=document.createElement("p"),tag=document.createElement("span"),cue=document.createElement("b"),desc=document.createElement("span")
  tag.textContent=name+(rank>1?" "+rank+" 阶":"")
  cue.textContent=h.cues[key]||"随转职"
  if(rank){
   desc.textContent=h.kit[key].replace(formula,(_,x,y,u)=>Number(interpolate(x,y,rank).toFixed(2))+"%"+u).replaceAll("%A","% 攻击").replaceAll("%H","% 生命")
  }else{
   row.className="locked"
   const previews=data.routes[job].slice(1).map(id=>data.kits[id].cues[key]).join(" / ")
   desc.textContent=key==="tech"?"突破一次":promoted?"突破三次":previews+(key==="ult"?" · 突破三次":" · 转职后")
  }
  row.append(tag,cue,desc);el("kit").append(row)
 }
 const k=el("metric").selectedIndex, max=Math.max(1,...series.map(row=>row[k])),x=i=>88+i*6.9,y=v=>166-145*v/max
 const svg=[0,.5,1].map(p=>'<path d="M88 '+y(max*p)+'H774" stroke="#dedfd6"/><text x="80" y="'+(y(max*p)+5)+'" text-anchor="end">'+fmt(Math.round(p*max))+'</text>').join("")
 el("chart").innerHTML=svg+[1,20,40,60,80,100].map(i=>'<text x="'+x(i-1)+'" y="192" text-anchor="middle">'+i+'</text>').join("")+
 '<path fill="none" stroke="#126453" stroke-width="3" d="M88 '+y(series[0][k])+series.map((row,i)=>" H"+x(i)+" V"+y(row[k])).join("")+'"/><circle cx="'+x(l-1)+'" cy="'+y(stats[k])+'" r="6" fill="#ab512e"/>'
 const unavailable=(k===5&&!tech)||(k===6&&!ult)
 el("chart").style.display=unavailable?"none":""
 el("value").textContent=unavailable?(k===5?"绿色品质开放战技":"紫色且已转职开放大招"):l+" 级　"+labels[k]+" "+fmt(stats[k])+(k>4?"　按第一段成长倍率折算，未计护甲或触发条件。":"")
}
el("talentTitle").parentNode.ontoggle=draw
document.querySelectorAll(".controls input,.controls select,#metric").forEach(item=>item.oninput=draw)
draw()
</script></html>"""
    (OUT/"index.html").write_text(page.replace("CHARTS", charts).replace(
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
    print("5 careers, 10 branches; budgets", report)


if __name__=="__main__":
    main()
