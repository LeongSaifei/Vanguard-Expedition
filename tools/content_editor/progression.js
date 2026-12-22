const dialog = document.querySelector("#progression-dialog");
const select = dialog.querySelector("select");
const text = dialog.querySelector("textarea");
const output = dialog.querySelector("pre");
const save = dialog.querySelector("[data-save]");
const titles = {five_class:"职业与经济", careers:"分支与技能", talents:"天赋", gear_prices:"装备价格",
  gear_attributes:"装备属性", gear_blueprints:"图纸", gear_effects:"附魔与套装", stage_drops:"掉落与材料", wave_scales:"敌人强度"};
let source, draft;
async function request(action) {
  const loading = action === "catalog";
  if (!loading && !balance.hidden && balance.querySelector("input:invalid")) {
    output.textContent = "请补全数值。";
    return;
  }
  save.disabled = true;
  for (const el of dialog.querySelectorAll("button:not([data-close]),textarea,select,input")) el.disabled = true;
  try {
    const value = loading ? null : Object.fromEntries(Object.entries(draft).filter(([k,v]) => source.value[k] !== v));
    const response = await fetch(loading ? "/api/catalog?module=progression" : "/api/" + action, loading ? {} : {
      method:"POST", headers:{"Content-Type":"application/json","X-Content-Editor":"1"},
      body:JSON.stringify({module:"progression", key:"config", revision:source.revision, value})
    });
    const result = await response.json();
    if (!response.ok) throw new Error(result.error);
    if (loading) {
      source = result;
      draft = {...source.value};
      const old = select.value;
      select.replaceChildren(new Option("数值总览",""), ...Object.keys(draft).map(k => new Option(titles[k] || k,k)));
      if (old in draft) select.value = old;
      output.textContent = "";
      showDocument();
    } else if (action === "save") {
      await request("catalog");
      if (!output.textContent) output.textContent = "已保存 " + result.files.join("、");
    } else {
      output.textContent = result.diff || "校验通过，没有变更。";
      save.disabled = !result.files.length;
    }
  } catch (error) {
    output.textContent = error.message;
  } finally {
    for (const el of dialog.querySelectorAll("button:not([data-save]),textarea,select,input")) el.disabled = false;
    text.disabled = !draft;
    dialog.querySelector("[data-preview]").disabled = !draft;
  }
}
document.querySelector("#progression-open").onclick = () => {
  dialog.showModal();
  if (!draft) request("catalog");
};
dialog.querySelector("[data-close]").onclick = () => dialog.close();
dialog.querySelector("[data-reset]").onclick = () => {
  if (!draft || confirm("重新载入将丢弃这些配置的未保存修改，继续吗？")) request("catalog");
};
select.onchange = showDocument;
text.oninput = () => {
  draft[select.value] = text.value;
  save.disabled = true;
  output.textContent = "";
};
dialog.querySelector("[data-preview]").onclick = () => request("preview");
save.onclick = () => request("save");

const balance = dialog.querySelector("#balance");
const sum = values => values.reduce((a, b) => a + b, 0);
const fmt = n => n.toLocaleString("zh-CN", {maximumFractionDigits: 2});

function showDocument() {
  if (select.value && !balance.hidden && balance.querySelector("input:invalid")) {
    output.textContent = "请补全数值。";
    select.value = "";
    return;
  }
  text.hidden = !select.value;
  balance.hidden = !text.hidden;
  if (select.value) {
    text.value = draft[select.value];
    return;
  }
  balance.replaceChildren();
  try {
    renderBalance(Object.fromEntries(Object.entries(draft).map(([key, value]) => [key, JSON.parse(value)])));
  } catch {
    balance.textContent = "请先检查各项配置的格式，再打开数值总览。";
  }
}

// Numeric controls and the source view share one draft. Only touched files enter the preview.
function renderBalance(docs) {
  const {five_class: book, gear_attributes: gear, gear_prices: prices, talents, wave_scales: waves} = docs;
  const {income, buildings, breakthrough, market} = book;
  const {time, aptitude, handbooks} = income;
  const stats = document.createElement("div");
  balance.append(stats);
  function updateTotals() {
    const hours = time.fullHours + (24 - time.fullHours) * time.slow / time.rate;
    const fullGear = 15 * prices.gold_max[4];
    const camp = sum(Object.values(buildings).map(b => sum(b.slice(1))));
    const entries = [
      ["五人满级经验", sum(book.xp) * 5], ["五人突破金币", sum(breakthrough.gold) * 5],
      ["五人升金用石", sum(aptitude.stone_costs) * 5], ["15 件金装强化金币", fullGear],
      ["建筑总木材", camp], ["全天折合全速小时", hours]
    ];
    stats.replaceChildren(...entries.map(([label, value]) => {
      const item = document.createElement("span"), amount = document.createElement("b");
      amount.textContent = fmt(value);
      item.append(label, amount);
      return item;
    }));
  }
  function field(object, key, doc = "five_class", sync = null) {
    const item = document.createElement("input");
    item.type = "number";
    item.step = "any";
    item.required = true;
    item.value = object[key];
    item.oninput = () => {
      output.textContent = "";
      save.disabled = true;
      if (!item.validity.valid) return;
      object[key] = item.valueAsNumber;
      if (sync) sync();
      draft[doc] = JSON.stringify(docs[doc], null, 2) + "\n";
      updateTotals();
    };
    return item;
  }
  function block(title, columns, rows, expanded = false) {
    const details = document.createElement("details");
    const heading = document.createElement("summary");
    const table = document.createElement("table");
    heading.textContent = title;
    details.open = expanded;
    details.append(heading, table);
    balance.append(details);
    const header = table.createTHead().insertRow(), body = table.createTBody();
    for (const name of columns) header.insertCell().textContent = name;
    for (const [label, ...values] of rows) {
      const row = body.insertRow();
      row.insertCell().textContent = label;
      values.forEach((value, i) => {
        if (value instanceof HTMLInputElement) value.setAttribute("aria-label", [title, label, columns[i + 1]].join(" "));
        row.insertCell().append(value);
      });
    }
  }
  const vector = (array, doc) => array.map((_, i) => field(array, i, doc));
  const quality = ["白", "绿", "蓝", "紫", "金"];
  updateTotals();
  block("升级、突破与升品", ["项目", "一阶", "二阶", "三阶", "四阶"], [
    ["突破等级", ...breakthrough.levels], ["突破金币", ...vector(breakthrough.gold)],
    ["升品至", ...quality.slice(1)], ["升品石", ...vector(aptitude.stone_costs)]
  ], true);
  block("每队挂机与首通", ["项目", "1–10 关", "11–30 关", "31–100 关"], [
    ["金币 / 小时", ...vector(income.gold)],
    ["个人经验 / 小时", ...vector(handbooks.personal_hourly)], ["首通金币", ...vector(income.clear)],
    ["前 50 关首通手札", ...vector(income.xp)]
  ]);
  block("每队每小时基础手札", ["关卡", "前五关", "后五关"],
    Array.from({length: handbooks.hourly.length / 2}, (_, i) => [
      (i * 10 + 1) + "–" + (i * 10 + 10) + " 关",
      field(handbooks.hourly, i * 2), field(handbooks.hourly, i * 2 + 1)
    ]));
  block("挂机、重刷与招募", ["项目", "数值", "项目", "数值"], [
    ["每日全速小时", field(time,"fullHours"), "后续产速（基准 " + time.rate + "）", field(time,"slow")],
    ["重刷经验上限", field(time,"repeatCeil"), "过半所需胜场", field(time,"halfWins")],
    ["每日首刷洗练符", field(aptitude,"daily_first_repeat_tickets"), "每日首刷升品石", field(aptitude,"daily_first_repeat_stones")],
    ["招募新角色", field(market,"recruit"), "指定重复角色", field(market,"direct")],
    ["每级训练场手札加成 %", field(handbooks,"training_bonus_pct"), "特产关手札倍率", field(handbooks,"specialty_factor")]
  ]);
  block("51–100 关首通", ["区域内关位", "1", "2", "3", "4", "5"], [
    ["手札", ...vector(income.return_clear_xp)], ["金币", ...vector(income.return_clear_gold)]
  ]);
  block("技能与天赋", ["项目", "数值", "项目", "数值"], [
    ["每点所需等级", field(talents,"level_step","talents"), "每次突破点数", field(talents,"per_break","talents")],
    ["每次升品点数", field(talents,"per_quality","talents"), "战技 / 转职 / 大招", "绿 / 蓝 / 紫"]
  ]);
  block("职业与分支基础值", ["职业", "生命", "攻击", "护甲", "攻击间隔", "射程"],
    Object.entries(docs.careers.kits).map(([id, kit]) => {
      const hero = book.heroes[kit.handler];
      const [job, branch] = id.split(".");
      return [book.roles[job].name + (branch ? " · " + branch.toUpperCase() : ""),
        ...["hp", "atk", "armor", "interval", "reach"].map(k => field(hero, k))];
    }));
  block("每级属性成长", ["属性", "一次项", "二次项"], [
    ["生命", ...vector(book.growth.hp)], ["攻击", ...vector(book.growth.atk)]
  ]);
  block("后段属性成长", ["属性", "起始等级", "超出等级的三次项"], [
    ["生命与攻击", field(book.growth,"late_start"), field(book.growth,"late_cubic")]
  ]);
  const skillRows = [];
  for (const [owner, kit] of Object.entries(docs.careers.kits)) {
    const hero = book.heroes[kit.handler];
    const [job, branch] = owner.split(".");
    const name = book.roles[job].name + (branch ? " · " + branch.toUpperCase() : "");
    for (const slot of ["tech", "ult"]) {
      if (!branch && slot === "ult") continue;
      const rates = hero.rates[slot];
      const sync = () => {
        let i = 0;
        hero.kit[slot] = hero.kit[slot].replace(/\d+(?:\.\d+)?→\d+(?:\.\d+)?%/g, () => rates[i++].join("→") + "%");
      };
      rates.forEach((pair, index) => {
        const label = (slot === "tech" ? "战技" : "大招") + (rates.length > 1 ? " · " + (index+1) : "");
        skillRows.push([name + " " + label, field(pair,0,"five_class",sync), field(pair,1,"five_class",sync)]);
      });
    }
  }
  block("技能倍率 · 每阶等差增长", ["职业与技能", "起点 %（Ⅰ）", "终点 %（Ⅴ）"], skillRows);
  block("装备属性与强化开销", ["项目", ...quality], [
    ...Object.entries(gear).flatMap(([k, row]) => {
      const name = book.roles[k]?.name || (k === "armor" ? "护具" : "饰品");
      return [[name + " · 基础", ...vector(row.base,"gear_attributes")], [name + " · 每级", ...vector(row.growth,"gear_attributes")]];
    }),
    ["强化至 +10 金币", ...vector(prices.gold_max,"gear_prices")],
    ["强化至 +10 材料基数", ...vector(prices.units_max,"gear_prices")]
  ]);
  block("装备掉落权重 · 每行合计 10000", ["起始关", ...quality],
    docs.stage_drops.bands.map(row => [row.stage, ...vector(row.weights,"stage_drops")]));
  block("营地建筑 · 每级木材", ["等级", "营火", "训练场", "招募所", "锻造坊", "木材加成 %"],
    book.camp_progression.wood_bonus_pct.map((_, i, bonus) => [i + 1,
      ...["fire","training","tavern","forge"].map(k => i + 1 < buildings[k].length ? field(buildings[k], i + 1) : "—"),
      field(bonus, i)]));
  block("角色经验", ["升级", "所需经验"], book.xp.map((_, i) => [i + 1 + " → " + (i + 2), field(book.xp,i)]));
  block("敌人生命与攻击倍率", ["关卡或共用模板", "倍率"],
    Object.keys(waves).sort().map(id => [id.replace("wave_stage_","第 ").replace("wave_slot_","共用关位 "), field(waves, id, "wave_scales")]));
}
