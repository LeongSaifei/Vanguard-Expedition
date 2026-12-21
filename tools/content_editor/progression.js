const dialog = document.querySelector("#progression-dialog");
const select = dialog.querySelector("select");
const text = dialog.querySelector("textarea");
const output = dialog.querySelector("pre");
const save = dialog.querySelector("[data-save]");
const titles = {five_class:"职业与经济", careers:"分支与技能", talents:"天赋", gear_prices:"装备价格",
  gear_attributes:"装备属性", gear_blueprints:"图纸", gear_effects:"附魔与套装", stage_drops:"掉落与材料"};
let source, draft;
async function request(action) {
  const loading = action === "catalog";
  save.disabled = true;
  for (const el of dialog.querySelectorAll("button:not([data-close]),textarea,select")) el.disabled = true;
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
      select.replaceChildren(...Object.keys(draft).map(k => new Option(titles[k] || k,k)));
      if (old in draft) select.value = old;
      text.value = draft[select.value];
      output.textContent = "";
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
    for (const el of dialog.querySelectorAll("button:not([data-save]),textarea,select")) el.disabled = false;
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
select.onchange = () => { text.value = draft[select.value]; };
text.oninput = () => {
  draft[select.value] = text.value;
  save.disabled = true;
  output.textContent = "";
};
dialog.querySelector("[data-preview]").onclick = () => request("preview");
save.onclick = () => request("save");
