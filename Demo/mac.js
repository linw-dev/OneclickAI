"use strict";

// A simulation with fixed selections and replies. No user input or clipboard access.
const macDemo = (() => {
  const id = key => document.getElementById(key);
  const modes = ["translate", "polish", "summary", "code", "lookup"];
  const ticket = "DEV-2048", url = "https://issues.example.com/" + ticket;
  const strings = {
    zh: {
      headline: "选中文字，直接在原处处理", download: "下载 Mac 版", home: "返回 Mac 演示",
      review: "独立工具 · 离线审阅页", privacy: "仅使用示例文本，不调用模型，不读写剪贴板或你的文稿。",
      notice: "macOS 13 及以上 · 未经 Apple 公证的预览版",
      start: "试着点一下「翻译」，再把结果填回邮件。", codeStart: "试试「代码解释」，再把说明增添到代码下方。",
      inspect: "核对结果，再决定替换选区还是增添到原文后面。",
      copied: "已模拟复制，系统剪贴板保持不变。", replaced: "已替换高亮部分。撤销后可以试试「增添」。",
      appended: "已将结果添加到原文下方。点「撤销」恢复原文。", switchSample: "切换示例",
      palette: "动作面板", keys: "⌃⇧空格", tip: "在 Mac 上，选中文字后按 ⌃⇧空格，或单击菜单栏星光打开动作列表。",
      ticketStart: "试试「查询工单」，查看标题并写回工单链接。", mapped: "写回链接", list: "动作列表",
      lookupHint: "模拟 HTTP 响应。预览取 data.title，替换和增添取 data.url。",
      names: ["项目邮件", "Swift 代码", "工单编号"], back: "返回列表",
      labels: { translate: "翻译", polish: "润色", summary: "总结", code: "代码解释", lookup: "查询工单" },
      copy: "复制", replace: "回填替换", append: "增添",
      greeting: "Hi team,", signature: "Thanks,\nLin",
      text: "The design review is on Friday. Please send the updated prototype by Thursday.",
      answers: {
        lookup: "登录异常 · 已解决",
        translate: "设计评审定在周五，请在周四前发来更新后的原型。",
        polish: "Could you share the latest prototype by Thursday so we can prepare for Friday’s design review?",
        summary: "Prototype due Thursday. Design review Friday.",
        code: "// 筛出已完成的任务，再按原顺序取出它们的标题。"
      }
    },
    en: {
      headline: "Select text. Run an action. Write back.", download: "Download for Mac", home: "Back to Mac demo",
      review: "Standalone tool · Offline reviewer", privacy: "Sample text only. No model calls, clipboard access or changes to your files.",
      notice: "macOS 13 or later · Preview without Apple notarization",
      start: "Choose Translate, then put the result back into the email.", codeStart: "Choose Explain code, then append the explanation.",
      inspect: "Check the result, then replace the selection or append to it.",
      copied: "Copy simulated. Your clipboard is unchanged.", replaced: "Selection replaced. Undo to try Append.",
      appended: "Result added below the original. Undo to restore the selection.", switchSample: "Switch sample",
      palette: "Actions", keys: "⌃⇧Space", tip: "On Mac, select text and press ⌃⇧Space or click the menu bar sparkle to open the action list.",
      ticketStart: "Choose Look up ticket to preview its title and insert a link.", mapped: "Write-back link", list: "Action list",
      lookupHint: "Sample HTTP response. Preview shows data.title. Replace and Append use data.url.",
      names: ["Project email", "Swift code", "Ticket ID"], back: "Back to list",
      labels: { translate: "Translate", polish: "Polish", summary: "Summarize", code: "Explain code", lookup: "Look up ticket" },
      copy: "Copy", replace: "Replace", append: "Append",
      greeting: "Hi team,", signature: "Thanks,\nLin",
      text: "设计评审定在周五。请在周四前发来更新后的原型。",
      answers: {
        lookup: "Sign-in issue · Resolved",
        translate: "The design review is on Friday. Please send the updated prototype by Thursday.",
        polish: "为准备周五的设计评审，烦请大家在周四前发来最新版原型，谢谢！",
        summary: "周四前交原型，周五评审。",
        code: "// Keep the completed tasks, then collect their titles in the original order."
      }
    }
  };
  const swift = "let titles = tasks\n    .filter { $0.isDone }\n    .map { $0.title }";
  const launch = id("launch"), list = id("actions");
  const svg = (name, attrs) => {
    const element = document.createElementNS("http://www.w3.org/2000/svg", name);
    for (const [key, value] of Object.entries(attrs)) element.setAttribute(key, value);
    return element;
  };
  let ui, sample, active, current;
  const shortcuts = [];
  for (let n = 0; n < 19; n++) {
    id("waves").append(svg("path", {
      d: "M0 " + (38 + 14*n) + " C320 " + (45 + n*19) + " 460 " + (450 - n*14) +
        " 830 " + (270 + n*2) + " S1210 " + (228 - n*6) + " 1440 " + (310 - n*15)
    }));
  }

  function highlight(index) {
    active = index;
    shortcuts.forEach((button, i) => button.classList.toggle("active", i === index));
  }

  for (const [index, mode] of modes.entries()) {
    const button = document.createElement("button");
    button.id = "choose-" + mode;
    const icon = svg("svg", { "aria-hidden": true });
    icon.append(svg("use", { href: "#" + mode + "-icon" }));
    button.append(icon, document.createElement("span"), document.createElement("kbd"));
    button.setAttribute("aria-keyshortcuts", String(index + 1));
    button.lastChild.setAttribute("aria-hidden", "true");
    button.lastChild.textContent = String(index + 1);
    button.onclick = () => run(index);
    button.onfocus = () => highlight(index);
    shortcuts.push(button);
    list.append(button);
  }

  function setText(key, value) { id(key).textContent = value; }
  function original() { return sample === 2 ? ticket : sample === 1 ? swift : ui.text; }
  function displayDraft(index) {
    sample = index;
    setText("example-name", ui.names[index]);
    id("mail").classList.toggle("snippet", index !== 0);
    id("signature").hidden = id("greeting").hidden = index !== 0;
    setText("greeting", ui.greeting);
    setText("signature", ui.signature);
    setText("selection", original());
    id("selection").lang = sample || ui === strings.zh ? "en" : "zh-Hans";
    id("selection").classList.remove("applied");
  }

  function showActions(focus) {
    id("answer").hidden = id("mapped").hidden = true;
    launch.hidden = list.hidden = false;
    const suggested = ["translate", "code", "lookup"][sample];
    highlight(modes.indexOf(suggested));
    setText("instruction", [ui.start, ui.codeStart, ui.ticketStart][sample]);
    if (focus) shortcuts[active].focus();
  }

  function run(index) {
    // Each action has a suitable fixture. No network or clipboard access.
    current = modes[index];
    sample = current === "lookup" ? 2 : current === "code" ? 1 : 0;
    launch.hidden = list.hidden = true;
    id("mapped").hidden = sample !== 2;
    setText("write-value", url);
    id("answer").hidden = false;
    setText("answer-title", ui.labels[current]);
    setText("answer-text", ui.answers[current]);
    undo();
    id("replace").focus();
  }

  function write(append) {
    const result = sample === 2 ? url : ui.answers[current];
    setText("selection", append ? original() + "\n" + result : result);
    id("selection").removeAttribute("lang");
    id("selection").classList.add("applied");
    setText("instruction", append ? ui.appended : ui.replaced);
    id("append").hidden = id("replace").hidden = true;
    id("undo-mac").hidden = false;
    id("undo-mac").focus();
  }

  function undo() {
    displayDraft(sample);
    setText("instruction", sample === 2 ? ui.lookupHint : ui.inspect);
    id("append").hidden = id("replace").hidden = false;
    id("undo-mac").hidden = true;
  }

  function reset(code = 0, focus = false) {
    displayDraft(code);
    showActions(focus);
  }
  id("mac-reset").onclick = () => reset();
  id("next-sample").onclick = () => reset((sample + 1) % 3);
  id("mac-back").onclick = () => reset(sample, true);
  id("simulate-copy").onclick = () => setText("instruction", ui.copied);
  id("replace").onclick = () => write(false);
  id("append").onclick = () => write(true);
  id("undo-mac").onclick = () => { undo(); id("replace").focus(); };

  launch.onclick = () => showActions(true);

  document.addEventListener("keydown", event => {
    if (id("mac").hidden || event.altKey || event.isComposing) return;
    if (event.ctrlKey && event.shiftKey && event.code === "Space" && !event.metaKey) {
      event.preventDefault();
      reset(sample, true);
      return;
    }
    if (event.metaKey || event.ctrlKey) return;
    const key = event.key;
    const inDemo = event.target === document.body || id("mac").contains(event.target);
    if (!inDemo) return;
    if (key === "Escape") {
      reset(sample, true);
    } else if (!list.hidden && (key === "ArrowDown" || key === "ArrowUp")) {
      const count = shortcuts.length;
      const focused = shortcuts.indexOf(event.target);
      const index = focused < 0 ? active : focused;
      highlight((index + (key === "ArrowDown" ? 1 : count - 1)) % count);
      shortcuts[active].focus();
    } else if (!list.hidden && /^[1-5]$/.test(key)) {
      run(Number(key) - 1);
    } else if (!list.hidden && key === "Enter" && event.target === document.body) {
      run(active);
    } else return;
    event.preventDefault();
  });

  return {
    localize(language) {
      ui = strings[language];
      for (const node of document.querySelectorAll("[data-mac]")) node.textContent = ui[node.dataset.mac];
      if (id("mac").hidden) return;
      document.title = "OneclickAI · " + ui.headline;
      list.setAttribute("aria-label", ui.list);
      shortcuts.forEach((button, i) => {
        const mode = modes[i];
        button.querySelector("span").textContent = ui.labels[mode] + (mode === "lookup" ? " · HTTP" : "");
      });
      reset();
    }
  };
})();

window.addEventListener("hashchange", localize);
document.querySelector('link[rel="icon"]').href = byId("logo").src;
localize();
byId("language").hidden = false;
