"use strict";

const labels = {
  en: {
    title: "OneclickAI · Standalone draft reviewer",
    language: "中文", build: "Install guide",
    download: "Download offline reviewer", shortDownload: "Download",
    offline: "Download offline reviewer for desktop browsers (HTML)",
    checksum: "Download SHA-256 checksum for the offline reviewer",
    topics: "Sample drafts", meeting: "Meeting", price: "Price", link: "Link", units: "Units", tasks: "Tasks", number: "Number",
    undo: "Undo", redo: "Redo", reset: "Reset",
    finish: "Edit final text", resume: "Resume edit", reviewEdit: "Review edit",
    editorHint: "Add a sample sentence, then go back. Your edit stays here until you reload.",
    changed: "Your choices changed",
    compare: "Restore the choices you used for this edit, or discard the sentence to start from your current choices.",
    choices: "Current choices", saved: "Your edit", restore: "Restore choices", discard: "Discard edit",
    taskAction: "Reorder the tasks.",
    warning: ({ missing, duplicate }) => "“" + missing + "” is missing. “" + duplicate + "” appears twice.",
    locate: time => "Check " + time,
    reference: "Reference", original: "Original", revision: "Revision", final: "Final text",
    add: "Add a sentence", edited: "Edited", return: "Back to review", shortReturn: "Back",
    added: "Sentence added.", removed: "Sentence removed.",
    sentences: {
      meeting: "Please bring your latest sketches.",
      price: "I’ve attached the cost breakdown.",
      link: "Feel free to leave a comment.",
      units: "Please close the door when you leave.",
      tasks: "Doors open at noon."
    },
    suggestions: "Suggested edits", reviewed: "Reviewed text",
    count: (n, total) => n + " of " + total + " selected",
    change: (from, to) => "Change “" + from + "” to “" + to + "”",
    privacy: "Sample drafts only. No text leaves your browser.",
    explain: "Offline guide", benchmarks: "Benchmarks",
    action: "Keep the wording.",
    cases: {
      meeting: ["Keep the time.", "A rewrite moved your meeting. Uncheck the time change to keep 15:00.",
        "The meeting still starts at 15:00. You can keep reviewing the wording."],
      price: ["Keep the price.", "Two digits changed places. Uncheck the price change to keep $24.50.",
        "The total is still $24.50. You can keep reviewing the wording."],
      link: ["Keep the link.", "The new link points to a different page. Uncheck it to keep the original.",
        "The original link is back. Neither address opens in this demo."],
      units: ["Keep the unit.", "Same number, different unit. Uncheck 20°F to keep 20°C.",
        "The room stays at 20°C. The number and its unit go together."],
      tasks: ["Keep all three.", "Uncheck one change. Can you spot the missing task?",
        "All three tasks are back in their original time slots.",
        "One task appears twice. Check the schedule or undo your last choice."]
    }
  },
  zh: {
    title: "OneclickAI · 独立审阅页",
    language: "EN", build: "安装指南",
    download: "下载离线版", shortDownload: "下载离线版",
    offline: "下载离线版（HTML 审阅页，供桌面浏览器使用）",
    checksum: "下载离线审阅页的 SHA-256 校验文件",
    topics: "示例草稿", meeting: "会议", price: "金额", link: "链接", units: "单位", tasks: "调序", number: "数字",
    undo: "撤销", redo: "重做", reset: "重置",
    finish: "微调成稿", resume: "继续微调", reviewEdit: "查看微调",
    editorHint: "加一句示例再返回审阅。刷新页面前，可以继续刚才的微调。",
    changed: "勾选已变化", compare: "恢复微调时的勾选，或放弃已加的示例句，按当前勾选重新微调。",
    choices: "当前勾选", saved: "微调稿", restore: "恢复勾选", discard: "放弃微调",
    taskAction: "调整时间表，",
    warning: ({ missing, duplicate }) => "漏掉了“" + missing + "”，“" + duplicate + "”出现了两次。",
    locate: time => "核对 " + time,
    reference: "对照", original: "原稿", revision: "修订稿", final: "成稿",
    add: "加一句话", edited: "已修改", return: "返回审阅", shortReturn: "返回",
    added: "已添加示例句。", removed: "已撤销添加的句子。",
    sentences: {
      meeting: "请带上最新的草图。",
      price: "费用明细见附件。",
      link: "欢迎在文档里留言。",
      units: "离开时请随手关门。",
      tasks: "中午十二点开门。"
    },
    suggestions: "建议改动", reviewed: "采用后的文本",
    count: (n, total) => "已采用 " + n + " / " + total,
    change: (from, to) => "将“" + from + "”改为“" + to + "”",
    privacy: "仅用示例，文本留在浏览器内。",
    explain: "离线版指南", benchmarks: "性能实测",
    action: "采用新措辞，",
    cases: {
      meeting: ["保留原时间。", "取消勾选时间改动，保留原定的 15:00。",
        "会议仍在 15:00 开始。你可以继续逐处审阅。"],
      price: ["保留原金额。", "取消勾选金额改动，保留原价 248.00 元。",
        "含税总价仍为 248.00 元。你可以继续逐处审阅。"],
      link: ["保留原链接。", "新链接指向了别处。取消勾选，保留原链接。",
        "已保留原链接。演示不会打开示例中的网址。"],
      units: ["保留原单位。", "数字没变，温标变了。取消勾选，保留 20°C。",
        "展厅仍设为 20°C。数字和单位一起保留。"],
      tasks: ["别漏掉任务。", "取消勾选一处，看看哪项任务不见了。",
        "三项任务都回到了原来的时段。", "有任务重复了。核对对应时段，或撤销上次勾选。"]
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

function retained(index, mask = session.mask) {
  return Boolean(mask & (1 << index));
}

// Swift NSRange offsets and JavaScript string indexes both use UTF-16.
// Build text nodes rather than parsing a proposal (including URLs) as HTML.
function renderText(target, mask, flagsOnly = false) {
  const { text, ranges, warning } = sample.previews[mask];
  const fragment = document.createDocumentFragment();
  let start = 0;
  ranges.forEach(([offset, length], i) => {
    if (flagsOnly && !sample.edits[i].flag && !sample.edits[i].time) return;
    const word = document.createElement("mark");
    if (start < offset) fragment.append(text.slice(start, offset));
    start = offset + length;
    word.textContent = text.slice(offset, start);
    if (retained(i, mask)) word.className = "kept";
    else if (sample.edits[i].flag) word.className = "verify";
    if (word.textContent === warning?.duplicate) word.classList.add("verify");
    fragment.append(word);
  });
  fragment.append(text.slice(start));
  target.replaceChildren(fragment);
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
  const { warning } = sample.previews[session.mask];
  let selected = 0;
  [...byId("edits").children].forEach((row, i) => {
    const use = !retained(i);
    if (use) selected++;
    const input = row.querySelector("input");
    input.checked = use;
    if (warning?.checkID === i) input.setAttribute("aria-describedby", "task-message");
    else input.removeAttribute("aria-describedby");
    row.classList.toggle("keep", !use);
    row.classList.remove("target");
  });
  byId("count").textContent = copy.count(selected, sample.edits.length);
  const [, prompt, success, check] = copy.cases[topic];
  if (topic === "tasks") {
    showPhrase("hint", warning ? check : session.mask ? success : prompt);
  } else {
    showPhrase("hint", retained(sample.edits.findIndex(edit => edit.flag)) ? success : prompt);
  }
  byId("task-warning").hidden = !warning;
  byId("task-message").textContent = warning ? copy.warning(warning) : "";
  if (warning) {
    const target = sample.edits[warning.checkID];
    byId("locate-task").textContent = copy.locate(target.time);
  }
  updateFinish();
  byId("undo").setAttribute("aria-disabled", session.past.length === 0);
  byId("redo").setAttribute("aria-disabled", session.future.length === 0);
  byId("reset").setAttribute("aria-disabled", session.mask === 0);
  renderText(byId("result"), session.mask);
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
  const cue = edit.time || copy[edit.flag];
  if (!cue) flag.remove();
  else {
    flag.querySelector("span").textContent = cue;
    if (edit.time) {
      flag.className = "slot";
      flag.querySelector("svg").remove();
    }
  }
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
  return "#" + language + "/" + topic;
}

function select(next) {
  topic = next;
  byId("language").href = fragment(lang === "zh" ? "en" : "zh");
  sample = examples[lang][topic];
  const key = lang + "/" + topic;
  if (!sessions.has(key)) sessions.set(key, { mask: 0, past: [], future: [], saved: null });
  session = sessions.get(key);
  for (const tab of tabs) {
    tab.setAttribute("aria-selected", tab.id === topic);
    tab.tabIndex = tab.id === topic ? 0 : -1;
  }
  byId("panel").setAttribute("aria-labelledby", topic);
  showPhrase("action", topic === "tasks" ? copy.taskAction : copy.action);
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
  if (editor.open) editor.close();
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
  byId("guide").href = lang === "zh" ? guide.replace("README.md#mac-app", "README_ZH.md#mac-应用") : guide;
  byId("topics").setAttribute("aria-label", copy.topics);
  byId("add-sentence").dataset.reserve = copy.add;
  for (const id of ["offline", "checksum", "undo", "redo", "reset"]) {
    byId(id).title = copy[id];
    byId(id).setAttribute("aria-label", copy[id]);
  }
  preparePhrases("action", [copy.action, copy.taskAction]);
  preparePhrases("goal", Object.values(copy.cases).map(row => row[0]));
  preparePhrases("hint", Object.values(copy.cases).flatMap(row => row.slice(1)));
  const match = route && tabs.find(tab => tab.id === route[2]);
  const review = Boolean(match);
  document.documentElement.classList.toggle("mac-page", !review);
  for (const id of ["tour", "offline", "home"]) byId(id).hidden = !review;
  for (const id of ["mac", "mac-download", "mac-checksum", "review-link"]) byId(id).hidden = review;
  byId("home").href = "#" + lang;
  byId("review-link").href = "#" + lang + "/meeting";
  macDemo.localize(lang);
  if (!review) {
    toggle.href = lang === "zh" ? "#en" : "#zh";
    return;
  }
  select(match.id);

  // History restores the page scroll separately from the dialog's return focus.
  if (document.activeElement === finish && finish.matches(":focus-visible")) {
    finish.scrollIntoView({ block: "nearest" });
  }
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

function isUndoShortcut(event) {
  return !event.isComposing && !event.altKey && (event.metaKey || event.ctrlKey) &&
    event.key.toLowerCase() === "z";
}

byId("locate-task").addEventListener("click", () => {
  const { warning } = sample.previews[session.mask];
  if (!warning) return;
  const row = byId("edits").children[warning.checkID];
  row.classList.add("target");
  row.querySelector("input").focus({ preventScroll: true });
  row.scrollIntoView({ block: "nearest" });
});

byId("undo").addEventListener("click", () => step("past", "future"));
byId("redo").addEventListener("click", () => step("future", "past"));
byId("reset").addEventListener("click", () => decide(0));
byId("tour").addEventListener("keydown", event => {
  if (!isUndoShortcut(event)) return;
  event.preventDefault();
  if (event.shiftKey) step("future", "past");
  else step("past", "future");
});

// Each sample can retain one preset sentence. The mask is the choice snapshot
// that sentence belongs to. Zero means all edits accepted, null means no copy.
const editor = byId("editor");
const finish = byId("finish");
let canRedo = false;

function differentChoices() {
  return session.saved !== null && session.saved !== session.mask;
}

function updateFinish() {
  finish.querySelector("span").textContent = differentChoices() ? copy.reviewEdit :
    session.saved !== null ? copy.resume : copy.finish;
}

function reference(original) {
  byId("original").setAttribute("aria-pressed", original);
  byId("revision").setAttribute("aria-pressed", !original);
  // Let the longer draft reserve space for both, including wrapped lines.
  const last = sample.previews.length - 1;
  renderText(byId("reference-text"), original ? last : 0, true);
  renderText(byId("other-reference"), original ? 0 : last, true);
}

function showSentence() {
  const added = session.saved !== null;
  byId("edited").setAttribute("aria-hidden", !added || differentChoices());
  byId("sentence").setAttribute("aria-hidden", !added);
  const button = byId("add-sentence");
  byId("sentence-action").textContent = added ? copy.undo : canRedo ? copy.redo : copy.add;
  button.querySelector("use").setAttribute("href", added || canRedo ? "#back" : "#plus");
  button.classList.toggle("redo", canRedo);
  updateFinish();
}

function toggleSentence() {
  if (differentChoices()) return;
  canRedo = session.saved !== null;
  session.saved = canRedo ? null : session.mask;
  showSentence();
  byId("editor-status").textContent = canRedo ? copy.removed : copy.added;
  if (!canRedo) byId("sentence").scrollIntoView({ block: "nearest" });
}

function displayEditor() {
  const changed = differentChoices();
  editor.classList.toggle("changed", changed);
  byId("editor-title").querySelector("span").textContent = changed ? copy.changed : copy.finish;
  byId("editor-hint").textContent = changed ? copy.compare : copy.editorHint;
  byId("reference-title").textContent = changed ? copy.choices : copy.reference;
  byId("final-title").textContent = changed ? copy.saved : copy.final;
  editor.querySelector(".versions").hidden = changed;
  byId("discard-edit").hidden = byId("restore-choices").hidden = !changed;
  byId("add-sentence").hidden = changed;
  if (changed) {
    renderText(byId("reference-text"), session.mask);
    byId("other-reference").replaceChildren();
  } else {
    reference(false);
  }
  renderText(byId("final-text"), session.saved ?? session.mask, !changed);
  byId("sentence").firstElementChild.textContent = copy.sentences[topic];
  byId("editor-status").textContent = "";
  canRedo = false;
  showSentence();
  if (!editor.open) editor.showModal();
  byId("editor-title").focus({ preventScroll: true });
  editor.scrollTop = byId("editor-body").scrollTop = 0;
}

if (typeof editor.showModal === "function") {
  finish.hidden = false;
  finish.addEventListener("click", () => {
    finish.focus({ preventScroll: true });
    displayEditor();
  });
  byId("original").addEventListener("click", () => reference(true));
  byId("revision").addEventListener("click", () => reference(false));
  byId("add-sentence").addEventListener("click", toggleSentence);
  byId("back-to-review").addEventListener("click", () => editor.close());
  byId("restore-choices").addEventListener("click", () => {
    if (!differentChoices()) return;
    decide(session.saved);
    displayEditor();
  });
  byId("discard-edit").addEventListener("click", () => {
    if (!differentChoices()) return;
    session.saved = null;
    displayEditor();
  });
  editor.addEventListener("keydown", event => {
    if (!isUndoShortcut(event)) return;
    event.preventDefault();
    if (event.shiftKey ? canRedo : session.saved !== null) toggleSentence();
  });
}
