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
SOURCE = ROOT / "docs/gameplay/progression/design.md"
OUT = SOURCE.parent / "curves"
TEXT = SOURCE.read_text(encoding="utf-8")
CLASSES = {"战": "战士", "坦": "坦克", "法": "法师", "牧": "牧师", "射": "射手"}
COLORS = ["#9b493e", "#356ba0", "#7752a1", "#297052", "#966214"]
SHADES = ["#3373a0", "#b2592a", "#2b7958", "#894e8b", "#544e45"]
RATE = re.compile(r"(\d+(?:\.\d+)?)→(\d+(?:\.\d+)?)%([AH]?)")
LEVELS = list(range(1, 31))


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
STARS = [[1+x,1+x] for x in BOOK["growth"]["star"]]
SKILL = {}
for label, key in [("战技","tech"), ("大招","ult")]:
    rule = BOOK["skill"][key]
    SKILL[label+"本次金币"] = rule["gold"]
    SKILL[label+"累计金币"] = list(accumulate(rule["gold"]))
    SKILL[label+"等级"] = rule["levels"]

MAT = ["金币","铁锭","兽皮","星尘"]
SLOTS = {"累计金币":list(accumulate(BOOK["enhance"]["gold"]))}
for label,raw in zip(["武器本次铁锭","护具本次兽皮","饰品本次星尘"],["iron","hide","dust"]):
    SLOTS[label] = [x*BOOK["materials"]["recipe_factor"][raw] for x in BOOK["enhance"]["material"]]


def panel(key, level, rounded=True):
    row = STATS[key]
    n = level - 1
    stats = []
    for field in ["hp","atk"]:
        linear, quadratic = BOOK["growth"][field]
        result = row[field]*(1+linear*n+quadratic*n*n)
        stats.append(math.floor(result+0.5) if rounded else result)
    return [*stats,row["armor"]+n//10*BOOK["growth"]["armor_step"][row["role"] if row["role"] in BOOK["roles"] else next(k for k,v in BOOK["roles"].items() if v["name"] == row["role"])]]


def caps(skill, level):
    return sum(level >= gate for gate in SKILL[skill+"等级"])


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
    assert sum(BREAKS) == 39000 and sum(BOOK["breakthrough"]["metals"]) == 4
    assert SKILL["战技累计金币"][-1] == 47700 and SKILL["大招累计金币"][-1] == 71700
    assert sum(BOOK["enhance"]["gold"]) + sum(BOOK["gear_recipe"]["gold"]) == 27900
    assert sum(BOOK["enhance"]["material"]) + sum(BOOK["gear_recipe"]["material"]) == 472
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
    fig.suptitle("25 人裸属性　|　一星、空装备",fontsize=17)
    save(fig,"growth.png")


def draw_costs():
    fig,axs=plt.subplots(2,2,figsize=(10,6.4),layout="constrained")
    for ax,seq,title,label in [(axs[0,0],XP,"下一级需要多少经验","经验"),(axs[0,1],XP_SUM,"升到该级累计经验","经验")]:
        ax.plot(range(1,len(seq)+1),seq,color=COLORS[1],marker=".",ms=3)
        ax.set(xlabel="角色等级",ylabel=label,title=title)
    ax=axs[1,0]
    for i,slot in enumerate(["战技","大招"]):
        ax.step(LEVELS,[sum(SKILL[slot+"本次金币"][:caps(slot,l)]) for l in LEVELS],where="post",label=slot,color=COLORS[i])
    ax.step(LEVELS,[sum(x for node,x in zip([21,41,61,81],BREAKS) if l>=node) for l in LEVELS],where="post",label="突破",color=COLORS[3])
    ax.set(xlabel="角色等级",ylabel="累计金币",title="立即购买已解锁的升阶");ax.legend()
    ax=axs[1,1]
    for i,rate in enumerate(IDLE_G[:1]):
        ax.plot(range(13),[rate*min(h,8) for h in range(13)],label="全额时段",color=COLORS[i])
    ax.set(xlabel="单次离线小时",ylabel="金币",title="营地离线收入 · 8 小时封顶");ax.legend()
    save(fig,"level-costs.png")
    fig,axs=plt.subplots(1,2,figsize=(10,3.8),layout="constrained")
    for name,key,color in [("战技","tech",COLORS[1]),("大招","ult",COLORS[0])]:
        axs[0].step(LEVELS,[sum(BOOK["skill"][key]["dust"][:caps(name,l)]) for l in LEVELS],where="post",label=name,color=color)
    axs[0].set(xlabel="角色等级",ylabel="累计星尘",title="每人按可用最高阶培养");axs[0].legend()
    for i,(raw,name) in enumerate([("iron","铁锭"),("hide","兽皮"),("dust","星尘")]):
        rates=[n*BOOK["materials"]["yield_factor"][raw] for n in BOOK["materials"]["gather"]]
        axs[1].plot([1,2,3],rates,marker="o",color=COLORS[i],label=name)
    axs[1].set(xticks=[1,2,3],xticklabels=["区域 1～2","区域 3～6","区域 7～10"],ylabel="每小时采集量",title="同一营地，每次选一种原料");axs[1].legend()
    save(fig,"materials.png")


def draw_skills():
    fig,axs=plt.subplots(2,3,figsize=(11,6),layout="constrained")
    samples=[("战01","主目标直接伤害"),("坦01","给自身的盾"),("法01","主目标伤害 · 无印"),("牧01","第一段单体治疗"),("射02","单发伤害")]
    for ax,(key,effect) in zip(axs.flat,samples):
        for slot,label,color in [("tech","战技",COLORS[1]),("ult","大招",COLORS[0])]:
            ax.plot(range(1,6),[value(key,slot,100,r) for r in range(1,6)],marker="o",label=label,color=color)
        ax.set(xticks=range(1,6),xlabel="技能阶数",ylabel="点",title=f"{NAMES[key]}　{effect}")
        ax.legend()
    axs[1,2].axis("off")
    axs[1,2].text(0,.8,"Lv100 · 一星 · 空装备\n\n伤害为扣甲前数值。\n其余 20 人及多段倍率\n可在逐人计算器查看。",va="top",linespacing=1.65)
    save(fig,"skills.png")


def draw_equipment():
    fig,axs=plt.subplots(2,2,figsize=(10,6.4),layout="constrained")
    for i,(q,cap) in enumerate(zip(["白","蓝","紫"],[2,4,6])):
        e=range(cap+1)
        axs[0,0].plot(e,[[4,7,10][i]+1.5*j for j in e],marker="o",label=q,color=COLORS[i])
    axs[0,0].set(xlabel="生效强化等级",ylabel="主属性加成（%）",title="武器攻击／护具生命");axs[0,0].legend()
    gold_ax = axs[0,1]
    materials_ax = gold_ax.twinx()
    gold_ax.plot(range(1,7), SLOTS["累计金币"], color=COLORS[0], marker="o", label="金币")
    for label,seq,color in zip(MAT[1:],["武器本次铁锭","护具本次兽皮","饰品本次星尘"],COLORS[1:]):
        materials_ax.plot(range(1,7),list(accumulate(SLOTS[seq])),color=color,marker=".",ls="--",label=label)
    gold_ax.set(xlabel="强化等级",ylabel="累计金币",title="单槽强化工费与原料")
    materials_ax.set_ylabel("累计原料")
    gold_ax.set_ylim(bottom=0)
    materials_ax.set_ylim(bottom=0)
    gold_ax.legend(gold_ax.lines + materials_ax.lines, [line.get_label() for line in gold_ax.lines + materials_ax.lines], fontsize=8)
    for i,(title,price) in enumerate([("全从名单买",BOOK["market"]["repeat"]),("全指定购买",BOOK["market"]["direct"])]):
        axs[1,0].plot([1,2,3],[BOOK["market"]["recruit"] + x*price for x in [0,2,8]],marker="o",label=title,color=COLORS[i])
    axs[1,0].set(xticks=[1,2,3],xlabel="目标星级",ylabel="累计金币",title="从零招到同一人 · 不含刷新");axs[1,0].legend()
    for i,(name,seq) in enumerate(BLD.items()):
        axs[1,1].plot(range(1,len(seq)+1),list(accumulate(seq)),ls=["-","--","-.",":","--"][i],marker=["o","s","^","D","x"][i],ms=4,color=COLORS[i],label=name)
    axs[1,1].set(xticks=[1,5,10,15,20,25,30],xlabel="建筑等级",ylabel="累计木材",title="五种建筑的累计木材");axs[1,1].legend(fontsize=8,ncol=2)
    save(fig,"other-costs.png")


def draw_scenarios():
    fig,axs=plt.subplots(1,2,figsize=(10,3.6),layout="constrained")
    solo= value("法01","ult",40,3)+3*value("法01","ult",40,3,1)
    for name,vs,col in [("法01 · 三印",[solo/1.25]*3,COLORS[0]),
                        ("法02 · 敌人相邻",[(value("法02","ult",40,3)+i*value("法02","ult",40,3,1))/1.25 for i in range(3)],COLORS[1])]:
        axs[0].plot([1,2,3],vs,marker="o",label=name,color=col)
    axs[0].set(xticks=[1,2,3],xlabel="存活敌人数",ylabel="一次大招实际总伤害",title="Lv40 · 对方 25 护甲");axs[0].legend()
    for key,count,c in [("牧01",1,COLORS[0]),("牧02",2,COLORS[1])]:
        raw=value(key,"tech",40,3)
        axs[1].plot([1,2,3],[min(i,count)*raw for i in range(1,4)],marker="o",label=NAMES[key],color=c)
    axs[1].set(xticks=[1,2,3],xlabel="受伤队友数（各缺 ≥100 血）",ylabel="一次战技有效治疗",title="Lv40 · III 阶 · 无储量");axs[1].legend()
    save(fig,"idle-reference.png")


def write_browser():
    data = {}
    for key,row in STATS.items():
        data[key] = {**{k:row[k] for k in ("reach","interval","duty")},**KITS[key], "levels":[panel(key,l,False) for l in LEVELS],
                     "caps":[[caps(s,l) for s in ["战技","大招"]] for l in LEVELS]}
    payload = {"breakGold":BREAKS, "breakMetal":BOOK["breakthrough"]["metals"],
               "techDust":list(accumulate(BOOK["skill"]["tech"]["dust"])), "ultDust":list(accumulate(BOOK["skill"]["ult"]["dust"])), "heroes":data, "xp":XP_SUM, "step":XP, "stars":STARS,
               "techCost":SKILL["战技累计金币"], "ultCost":SKILL["大招累计金币"]}
    characters = json.loads((ROOT / "data/characters.json").read_text(encoding="utf-8"))
    names = {hero["label"]: characters[hero["character_id"]]["name"] for hero in BOOK["heroes"].values()}
    options = "".join(f'<option value="{k}">{html.escape(names[k])}　{html.escape(v["duty"])}</option>' for k,v in STATS.items())
    charts = "".join(f'<section><h2>{title}</h2><img src="{file}" alt="{title}" loading="lazy"></section>'
                     for file,title in [("growth.png","25 人生命与攻击"),("level-costs.png","升级与挂机"),
                                        ("materials.png","星尘消耗与定向采集"),("skills.png","技能升阶"),("other-costs.png","装备、升星与营地"),
                                        ("idle-reference.png","单体、群体与有效治疗")])
    page = r"""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>25 人养成曲线</title><style>
*{box-sizing:border-box}body{background:#faf9f4;color:#20363a;font:16px/1.6 system-ui,"Microsoft YaHei",sans-serif;margin:0}
main{max-width:1040px;margin:auto;padding:24px}h1,h2{line-height:1.2}a{color:#216758}section{padding:15px 0;border-top:1px solid #c5cfca}
label{display:inline-flex;gap:7px;align-items:center;margin:3px 13px 6px 0}select,input{font:inherit;accent-color:#216758}select{max-width:100%}
output,strong{font-variant-numeric:tabular-nums}#stats{font-size:18px;font-weight:650}.note{color:#516665;font-size:14px}img{display:block;max-width:100%;height:auto}
table{border-collapse:collapse;width:100%;font-size:14px;font-variant-numeric:tabular-nums}td,th{padding:5px 8px;text-align:right;border-bottom:1px solid #d8ded9}th:first-child,td:first-child{text-align:left}
.copy{margin:6px 0}.scroll{overflow:auto}svg{display:block;width:100%;max-width:780px;height:auto}summary{cursor:pointer}
</style><main><h1>25 人养成曲线</h1><p><a href="../design.md">完整设计</a>　<a href="../balance.md">定价与验算</a></p>
<section><label>角色 <select id="hero">OPTIONS</select></label><label>等级 <input type="range" min="1" max="100" value="20" id="lv"><output id="level"></output></label>
<label>星级 <select id="star"><option>1</option><option>2</option><option>3</option></select></label>
<label>武器 <select id="weapon"></select></label><label>护具 <select id="armor"></select></label>
<p id="stats"></p><p id="budget" class="note"></p><div id="kit"></div></section>
<section><h2>该角色逐级变化</h2><label>曲线 <select id="metric"><option>生命</option><option>攻击</option><option>护甲</option><option>普攻面板秒伤</option><option>战技首项</option><option>大招首项</option></select></label>
<svg id="curve" viewBox="0 0 640 208" role="img" aria-label="该角色一至三十级曲线"></svg><p class="note">技能按该等级可购买的最高阶；数值只计算技能中第一项箭头倍率，额外段、目标数和触发条件见角色说明。普攻面板秒伤按单次 100% 攻击计算，实际普攻见上。</p>
<details><summary>展开 1～100 级数值表</summary><div class="scroll"><table><thead><tr><th>等级</th><th>生命</th><th>攻击</th><th>甲</th><th>累计经验</th><th>战技阶</th><th>大招阶</th><th>技能累计金</th><th>突破累计金</th><th>突破累计秘银</th><th>技能累计星尘</th></tr></thead><tbody id="levels"></tbody></table></div></details></section>
<section><h2>固定角色等级，查看技能 I～V 阶</h2><label>技能与倍率 <select id="rankEffect"></select></label><svg id="rankCurve" viewBox="0 0 640 190" role="img" aria-label="所选技能倍率随阶数变化"></svg><p class="note">实心表示当前等级能学到的阶数，空心为预览。每一项按一次命中、一名目标计算，扣甲、额外段数和触发条件见技能说明。</p></section>CHARTS
<script type="application/json" id="values">PAYLOAD</script><script>
const d=JSON.parse(document.getElementById("values").textContent);
const el=id=>document.getElementById(id);
for(const id of ["weapon","armor"]){const box=el(id);box.add(new Option("空槽","-1,0"));["白","蓝","紫"].forEach((name,q)=>{for(let e=0;e<=2+2*q;e++)box.add(new Option(name+" +"+e,q+","+e));});}
function gear(id){const [q,e]=el(id).value.split(",").map(Number);return q<0?[0,0]:[[4,7,10][q]+1.5*e,2+2*q+Math.floor(e/2)];}
function paint(){
const h=d.heroes[el("hero").value],l=+el("lv").value,i=l-1,s=d.stars[+el("star").value-1],w=gear("weapon"),a=gear("armor");
const rows=h.levels.map(([hp,atk,def],j)=>[Math.round(hp*s[0]*(1+a[0]/100)+1e-9),Math.round(atk*s[1]*(1+w[0]/100)+1e-9),def+a[1],...h.caps[j]]);
const row=rows[i];el("level").textContent=l;
function cost(r){return (d.techCost[r[3]-1]||0)+(d.ultCost[r[4]-1]||0);}
function breaks(n,b=d.breakGold){return b.reduce((sum,v,i)=>sum+(n>20*(i+1)?v:0),0);}
function dust(r){return (d.techDust[r[3]-1]||0)+(d.ultDust[r[4]-1]||0);}
el("stats").textContent="生命 "+row[0]+"　攻击 "+row[1]+"　护甲 "+row[2]+"　间隔 "+h.interval.toFixed(2)+" 秒　射程 "+h.reach+" 格";
el("budget").textContent="累计经验 "+d.xp[i]+"　"+(l<100?"下一级 "+d.step[i]+" 经验":"满级")+"　至此突破 "+breaks(l)+" 金、"+breaks(l,d.breakMetal)+" 秘银　两项技能升至当前上限 "+cost(row)+" 金、"+dust(row)+" 尘";
function part(x,y,unit,rank,r){const rate=+x+(+y-x)*(rank-1)/4;return unit==="A"?rate*r[1]/100:unit==="H"?rate*r[0]/100:rate;}
function amount(n){return String(Math.round(n*100)/100);}
function drawRanks(h,row){
  const box=el("rankEffect"), entries=[];
  for(const [slot,label,cap] of [["tech","战技",row[3]],["ult","大招",row[4]]]){
    for(const [j,m] of [...h[slot].matchAll(/([\d.]+)→([\d.]+)%([AH]?)/g)].entries()){
      entries.push({id:slot+j,label:label+" · 第"+(j+1)+"项 · "+m[0],m,cap});
    }
  }
  if(box.dataset.hero!==el("hero").value){
    box.replaceChildren();
    for(const entry of entries)box.add(new Option(entry.label,entry.id));
    box.dataset.hero=el("hero").value;
  }
  const sel=entries.find(e=>e.id===box.value)||entries[0],m=sel.m;
  const values=[1,2,3,4,5].map(k=>part(m[1],m[2],m[3],k,row));
  const max=Math.max(1,...values)*1.18,x=k=>75+k*127,y=v=>153-122*v/max;
  const points=values.map((v,k)=>x(k)+","+y(v)).join(" ");
  const label=m[3]?"点":"%";
  el("rankCurve").innerHTML='<path d="M50 24V153H610" fill="none" stroke="#9aa9a8"/><polyline points="'+points+'" fill="none" stroke="#236b61" stroke-width="3"/>'+
    values.map((v,k)=>'<circle cx="'+x(k)+'" cy="'+y(v)+'" r="4" fill="'+(k<sel.cap?'#236b61':'#faf9f4')+'" stroke="#236b61"/><text text-anchor="middle" x="'+x(k)+'" y="'+(y(v)-10)+'" font-size="13">'+amount(v)+label+'</text><text text-anchor="middle" x="'+x(k)+'" y="177" font-size="13">'+["I","II","III","IV","V"][k]+'</text>').join("");
}
drawRanks(h,row);
const metric=el("metric").selectedIndex;
const points=rows.map((r,j)=>{if(metric<3)return r[metric];if(metric===3)return r[1]/h.interval;const t=metric===4,rank=t?r[3]:r[4];const m=(t?h.tech:h.ult).match(/([\d.]+)→([\d.]+)%([AH]?)/);return rank?part(m[1],m[2],m[3],rank,r):0;});
const firstEffect=metric>=4?(metric===4?h.tech:h.ult).match(/[\d.]+→[\d.]+%([AH]?)/)[1]:null;
const unit=metric===3?"点/秒":firstEffect===""?"%":"点";const top=Math.max(1,...points)*1.12;
const x=j=>46+j*5.65,y=v=>168-137*v/top;
const lines=points.map((v,j)=>x(j).toFixed(1)+","+y(v).toFixed(1)).join(" ");
el("curve").innerHTML='<path d="M46 25V168H612" fill="none" stroke="#9aa9a8"/><polyline points="'+lines+'" fill="none" stroke="#236b61" stroke-width="3"/><circle r="4.5" cx="'+x(i)+'" cy="'+y(points[i])+'" fill="#a0492e"/><text x="48" y="19">Lv'+l+'　'+amount(points[i])+' '+unit+'</text>'+[1,20,40,60,80,100].map(n=>'<text x="'+x(n-1)+'" y="193" font-size="12" text-anchor="middle">'+n+'</text>').join("")+[0,.5,1].map(t=>'<text x="40" y="'+(y(t*top)+4)+'" text-anchor="end" font-size="11">'+Math.round(t*top)+'</text>').join("");
el("kit").replaceChildren();for(const [title,text,rank] of [["普攻",h.basic,1],["战技",h.tech,row[3]],["大招",h.ult,row[4]],["被动",h.passive,l>=12?1:0]]){
const p=document.createElement("p");p.className="copy";const b=document.createElement("strong");b.textContent=title+(rank&&(title==="战技"||title==="大招")?" "+rank+" 阶":"")+"　";p.append(b);p.append(document.createTextNode(!rank?"未解锁 · "+text:text.replace(/([\d.]+)→([\d.]+)%([AH]?)/g,(_,x,y,u)=>amount(part(x,y,u,rank,row))+(u?" 点":"%"))));el("kit").append(p);}
el("levels").innerHTML=rows.map((r,j)=>"<tr>"+[j+1,r[0],r[1],r[2],d.xp[j],r[3],r[4],cost(r),breaks(j+1),breaks(j+1,d.breakMetal),dust(r)].map(v=>"<td>"+v+"</td>").join("")+"</tr>").join("");
}
for(const id of ["hero","lv","star","weapon","armor","metric","rankEffect"])el(id).addEventListener("input",paint);paint();
</script></main></html>"""
    (OUT/"index.html").write_text(page.replace("OPTIONS",options).replace("CHARTS",charts).replace(
        "PAYLOAD",json.dumps(payload,ensure_ascii=False,separators=(",",":")).replace("<","\\u003c")),encoding="utf-8")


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
