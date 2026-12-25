"use strict";

const labels = {
  en: {
    title: "OneclickAI · Try draft review",
    language: "中文", build: "Build the Mac app", shortBuild: "Build",
    topics: "Sample drafts", meeting: "Meeting", price: "Price", link: "Link", units: "Units", number: "Number",
    undo: "Undo", redo: "Redo", reset: "Reset",
    suggestions: "Suggested edits", reviewed: "Reviewed text",
    count: (n, total) => n + " of " + total + " selected",
    change: (from, to) => "Change “" + from + "” to “" + to + "”",
    privacy: "Sample drafts only. No text leaves your browser.",
    explain: "How review works", source: "Source preview", benchmarks: "Benchmarks",
    action: "Keep the wording.",
    cases: {
      meeting: ["Keep the time.", "A rewrite moved your meeting. Uncheck the time change to keep 15:00.",
        "The meeting still starts at 15:00. You can keep reviewing the wording."],
      price: ["Keep the price.", "Two digits changed places. Uncheck the price change to keep $24.50.",
        "The total is still $24.50. You can keep reviewing the wording."],
      link: ["Keep the link.", "The new link points to a different page. Uncheck it to keep the original.",
        "The original link is back. Neither address opens in this demo."],
      units: ["Keep the unit.", "Same number, different unit. Uncheck 20°F to keep 20°C.",
        "The room stays at 20°C. The number and its unit go together."]
    }
  },
  zh: {
    title: "OneclickAI · 试用草稿审阅",
    language: "EN", build: "构建 Mac 应用", shortBuild: "构建指南",
    topics: "示例草稿", meeting: "会议", price: "金额", link: "链接", units: "单位", number: "数字",
    undo: "撤销", redo: "重做", reset: "重置",
    suggestions: "建议改动", reviewed: "采用后的文本",
    count: (n, total) => "已采用 " + n + " / " + total,
    change: (from, to) => "将“" + from + "”改为“" + to + "”",
    privacy: "仅用示例，文本留在浏览器内。",
    explain: "审阅说明", source: "源码预览", benchmarks: "性能实测",
    action: "采用新措辞，",
    cases: {
      meeting: ["保留原时间。", "取消勾选时间改动，保留原定的 15:00。",
        "会议仍在 15:00 开始。你可以继续逐处审阅。"],
      price: ["保留原金额。", "取消勾选金额改动，保留原价 248.00 元。",
        "含税总价仍为 248.00 元。你可以继续逐处审阅。"],
      link: ["保留原链接。", "新链接指向了别处。取消勾选，保留原链接。",
        "已保留原链接。演示不会打开示例中的网址。"],
      units: ["保留原单位。", "数字没变，温标变了。取消勾选，保留 20°C。",
        "展厅仍设为 20°C。数字和单位一起保留。"]
    }
  }
};

const byId = id => document.getElementById(id);
const examples = JSON.parse(byId("examples").textContent);
const tabs = [...document.querySelectorAll('[role="tab"]')];
const guide = byId("guide").href;
const sessions = new Map();
let topic = tabs[0].id;
let lang, copy, sample, session;

function retained(index) {
  return Boolean(session.mask & (1 << index));
}

// Swift NSRange offsets and JavaScript string indexes both use UTF-16.
// Build text nodes rather than parsing a proposal (including URLs) as HTML.
function renderText() {
  const { text, ranges } = sample.previews[session.mask];
  const fragment = document.createDocumentFragment();
  let start = 0;
  ranges.forEach(([offset, length], i) => {
    const word = document.createElement("mark");
    if (start < offset) fragment.append(text.slice(start, offset));
    start = offset + length;
    word.textContent = text.slice(offset, start);
    if (retained(i)) word.className = "kept";
    else if (sample.edits[i].flag) word.className = "verify";
    fragment.append(word);
  });
  fragment.append(text.slice(start));
  byId("result").replaceChildren(fragment);
}

// Stack alternatives in one grid cell so controls stay put as the
// heading or hint changes. Only the current phrase is accessible.
function preparePhrases(id, phrases) {
  byId(id).replaceChildren(...phrases.map(text => {
    const span = document.createElement("span");
    span.textContent = text;
    return span;
  }));
}

function showPhrase(id, current) {
  for (const label of byId(id).children) {
    label.setAttribute("aria-hidden", label.textContent !== current);
  }
}

function update() {
  let selected = 0;
  [...byId("edits").children].forEach((row, i) => {
    const use = !retained(i);
    if (use) selected++;
    row.querySelector("input").checked = use;
    row.classList.toggle("keep", !use);
  });
  byId("count").textContent = copy.count(selected, sample.edits.length);
  const flag = sample.edits.findIndex(edit => edit.flag);
  const [, prompt, success] = copy.cases[topic];
  showPhrase("hint", retained(flag) ? success : prompt);
  byId("undo").setAttribute("aria-disabled", session.past.length === 0);
  byId("redo").setAttribute("aria-disabled", session.future.length === 0);
  byId("reset").setAttribute("aria-disabled", session.mask === 0);
  renderText();
}

function decide(mask) {
  if (mask === session.mask) return;
  if (session.past.length === 100) session.past.shift();
  session.past.push(session.mask);
  session.future = [];
  session.mask = mask;
  update();
}

function step(from, to) {
  if (!session[from].length) return;
  session[to].push(session.mask);
  session.mask = session[from].pop();
  update();
}

function choice(edit, i) {
  const row = byId("choice").content.firstElementChild.cloneNode(true);
  const input = row.querySelector("input");
  const flag = row.querySelector(".flag");
  const cue = edit.flag ? copy[edit.flag] : "";
  if (!cue) flag.remove();
  else flag.querySelector("span").textContent = cue;
  row.querySelector(".old").textContent = edit.original;
  row.querySelector(".new").textContent = edit.proposed;
  row.classList.toggle("address", edit.flag === "link");
  const change = copy.change(edit.original, edit.proposed);
  input.setAttribute("aria-label", cue ? cue + (lang === "zh" ? "。" : ". ") + change : change);
  input.addEventListener("change", () => decide(session.mask ^ (1 << i)));
  return row;
}

// A link names a language and a fictional example. Choices stay in memory.
function fragment(language) {
  return "#" + language + (topic === "meeting" ? "" : "/" + topic);
}

function select(next) {
  topic = next;
  byId("language").href = fragment(lang === "zh" ? "en" : "zh");
  sample = examples[lang][topic];
  const key = lang + "/" + topic;
  if (!sessions.has(key)) sessions.set(key, { mask: 0, past: [], future: [] });
  session = sessions.get(key);
  for (const tab of tabs) {
    tab.setAttribute("aria-selected", tab.id === topic);
    tab.tabIndex = tab.id === topic ? 0 : -1;
  }
  byId("panel").setAttribute("aria-labelledby", topic);
  byId("action").textContent = copy.action;
  showPhrase("goal", copy.cases[topic][0]);
  byId("edits").replaceChildren(...sample.edits.map(choice));
  update();
}

function switchTab(next) {
  if (topic === next) return;
  select(next);
  // Arrow keys should not fill the browser's Back history. Local files
  // and restricted web views can disallow URL changes.
  try {
    history.replaceState(null, "", fragment(lang));
  } catch (error) {
    if (error.name !== "SecurityError") throw error;
  }
}

function localize() {
  const route = /^#(en|zh)(?:\/([a-z]+))?$/.exec(location.hash);
  const prefersChinese = navigator.language.toLowerCase().startsWith("zh");
  lang = route ? route[1] : prefersChinese ? "zh" : "en";
  copy = labels[lang];
  document.documentElement.lang = lang === "zh" ? "zh-Hans" : "en";
  document.title = copy.title;
  for (const element of document.querySelectorAll("[data-label]")) {
    element.textContent = copy[element.dataset.label];
  }
  const toggle = byId("language");
  toggle.textContent = copy.language;
  toggle.lang = lang === "zh" ? "en" : "zh-Hans";
  byId("guide").href = lang === "zh" ? guide.replace("README.md#start-here", "README_ZH.md#快速开始") : guide;
  byId("topics").setAttribute("aria-label", copy.topics);
  for (const id of ["undo", "redo", "reset"]) {
    byId(id).title = copy[id];
    byId(id).setAttribute("aria-label", copy[id]);
  }
  preparePhrases("goal", Object.values(copy.cases).map(row => row[0]));
  preparePhrases("hint", Object.values(copy.cases).flatMap(row => row.slice(1)));
  const match = route && tabs.find(tab => tab.id === route[2]);
  select((match || tabs[0]).id);
}

for (const [index, tab] of tabs.entries()) {
  tab.addEventListener("click", () => switchTab(tab.id));
  tab.addEventListener("keydown", event => {
    const offset = { ArrowLeft: index - 1, ArrowRight: index + 1, Home: 0, End: tabs.length - 1 }[event.key];
    if (offset === undefined) return;
    event.preventDefault();
    const next = tabs[(offset + tabs.length) % tabs.length];
    switchTab(next.id);
    next.focus();
  });
}

byId("undo").addEventListener("click", () => step("past", "future"));
byId("redo").addEventListener("click", () => step("future", "past"));
byId("reset").addEventListener("click", () => decide(0));
byId("tour").addEventListener("keydown", event => {
  if (event.altKey || event.isComposing || !(event.ctrlKey || event.metaKey)) return;
  if (event.key.toLowerCase() !== "z") return;
  event.preventDefault();
  if (event.shiftKey) step("future", "past");
  else step("past", "future");
});

window.addEventListener("hashchange", localize);
document.querySelector('link[rel="icon"]').href = byId("logo").src;
localize();
byId("language").hidden = false;
byId("tour").hidden = false;
