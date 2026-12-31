"use strict";

// A simulation with fixed selections and replies. No user input or clipboard access.
const macDemo = (() => {
  const id = key => document.getElementById(key);
  const modes = ["code", "polish", "translate", "summary", "more", "lookup"];
  const order = [2, 1, 3, 0, 5];
  const ticket = "DEV-2048", url = "https://issues.example.com/" + ticket;
  const strings = {
    zh: {
      headline: "选中文字，直接在原处处理", download: "下载 Mac 版", home: "返回 Mac 演示",
      review: "独立工具 · 离线审阅页", privacy: "仅使用示例文本，不调用模型，不读写剪贴板或你的文稿。",
      notice: "macOS 13 及以上 · 未经 Apple 公证的预览版",
      start: "试着点一下「翻译」，再把结果填回邮件。", codeStart: "试试「代码解释」，再把说明增添到代码下方。",
      choose: "选择一个操作，预览它对示例文本的处理结果。", inspect: "核对结果，再决定替换选区还是增添到原文后面。",
      copied: "已模拟复制，系统剪贴板保持不变。", replaced: "已替换高亮部分。撤销后可以试试「增添」。",
      appended: "已将结果添加到原文下方。点「撤销」恢复原文。", switchSample: "切换示例",
      palette: "动作面板", keys: "⌃⇧空格", tip: "在 Mac 上，选中文字后按 ⌃⇧空格。单击星光打开列表，按住拖动使用扇形菜单。",
      ticketStart: "试试「查询工单」，查看标题并写回工单链接。", mapped: "写回链接", list: "动作列表",
      lookupHint: "模拟 HTTP 响应。预览取 data.title，替换和增添取 data.url。",
      names: ["项目邮件", "Swift 代码", "工单编号"], preview: "仅预览", menu: "扇形菜单", back: "返回菜单",
      labels: ["代码解释", "润色", "翻译", "总结", "更多", "查询工单"], copy: "复制", replace: "回填替换", append: "增添",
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
      choose: "Choose an action to see its sample result.", inspect: "Check the result, then replace the selection or append to it.",
      copied: "Copy simulated. Your clipboard is unchanged.", replaced: "Selection replaced. Undo to try Append.",
      appended: "Result added below the original. Undo to restore the selection.", switchSample: "Switch sample",
      palette: "Actions", keys: "⌃⇧Space", tip: "On Mac, select text and press ⌃⇧Space. Click the sparkle for the list or drag from it for the fan.",
      ticketStart: "Choose Look up ticket to preview its title and insert a link.", mapped: "Write-back link", list: "Action list",
      lookupHint: "Sample HTTP response. Preview shows data.title. Replace and Append use data.url.",
      names: ["Project email", "Swift code", "Ticket ID"], preview: "Preview only", menu: "Fan menu", back: "Back to menu",
      labels: ["Explain code", "Polish", "Translate", "Summarize", "More", "Look up ticket"], copy: "Copy", replace: "Replace", append: "Append",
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
  const fan = id("fan"), wheel = id("wheel"), list = id("actions");
  const svg = (name, attrs) => {
    const element = document.createElementNS("http://www.w3.org/2000/svg", name);
    for (const [key, value] of Object.entries(attrs)) element.setAttribute(key, value);
    return element;
  };
  let ui, sample, active, current, pointer;
  const launch = id("launch"), toggle = id("switch-menu");
  const sectors = [], shortcuts = [];
  id("hub-icon").src = id("logo").src;
  for (let n = 0; n < 19; n++) {
    id("waves").append(svg("path", {
      d: "M0 " + (38 + 14*n) + " C320 " + (45 + n*19) + " 460 " + (450 - n*14) +
        " 830 " + (270 + n*2) + " S1210 " + (228 - n*6) + " 1440 " + (310 - n*15)
    }));
  }

  // Match StatusFanGeometry, including gaps that cancel a drag.
  function sector(index) {
    const step = Math.PI / 5, mid = (4.5 - index) * step;
    const a = mid - step / 2 + 0.012, b = mid + step / 2 - 0.012;
    const point = (r, t) => [210 + r * Math.cos(t), 6 + r * Math.sin(t)];
    const outer = 202, inner = 105, corner = 11;
    const path = [
      "M", point(inner + corner, a), "L", point(outer - corner, a),
      "Q", point(outer, a), point(outer, a + corner/outer),
      "A", outer, outer, 0, 0, 1, point(outer, b - corner/outer),
      "Q", point(outer, b), point(outer - corner, b), "L", point(inner + corner, b),
      "Q", point(inner, b), point(inner, b - corner/inner),
      "A", inner, inner, 0, 0, 0, point(inner, a + corner/inner),
      "Q", point(inner, a), point(inner + corner, a), "Z"
    ].join(" ");
    const [x, y] = point((inner + outer)/2, mid);
    const group = svg("g", { role: "button", "data-sector": index, tabindex: -1 });
    group.append(svg("path", { d: path }),
      svg("use", { href: "#" + modes[index] + "-icon", x: x-12, y: y-25, width: 24, height: 24 }),
      svg("text", { x, y: y+16 }),
      svg("use", { class: "return-key", href: "#back", x: x-7, y: y+21, width: 14, height: 14 }));
    group.addEventListener("focus", () => highlight(index));
    group.addEventListener("click", event => {
      // Pointer presses are handled on release. Assistive clicks have no press.
      if (!event.detail) run(index);
    });
    return group;
  }

  function highlight(index) {
    active = index;
    sectors.forEach((node, i) => {
      node.classList.toggle("active", i === index);
      node.tabIndex = i === index ? 0 : -1;
    });
    shortcuts.forEach((node, i) => node.classList.toggle("active", order[i] === index));
  }

  for (let i = 0; i < 5; i++) {
    const node = sector(i);
    fan.append(node);
    sectors.push(node);
  }
  for (const index of order) {
    const mode = modes[index];
    const button = document.createElement("button");
    button.id = "choose-" + mode;
    const icon = svg("svg", { "aria-hidden": true });
    icon.append(svg("use", { href: "#" + mode + "-icon" }));
    button.append(icon, document.createElement("span"), document.createElement("kbd"));
    button.lastChild.textContent = String(shortcuts.length + 1);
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

  function menu(focus, radial = false) {
    id("answer").hidden = id("mapped").hidden = true;
    id("mac-tools").hidden = false;
    wheel.hidden = false;
    // Avoid oversized text escaping the fan sectors.
    const large = sectors.some(node => node.querySelector("text").getComputedTextLength() > 92);
    wheel.hidden = !radial || large;
    list.hidden = !wheel.hidden;
    toggle.hidden = large;
    toggle.textContent = wheel.hidden ? ui.menu : ui.list;
    highlight(sample === 1 ? 0 : sample === 2 ? (wheel.hidden ? 5 : 4) : 2);
    setText("instruction", list.hidden ? ui.choose : [ui.start, ui.codeStart, ui.ticketStart][sample]);
    if (focus) (wheel.hidden ? shortcuts[order.indexOf(active)] : sectors[active]).focus();
  }

  function run(index) {
    if (index === 4) return menu(true);
    // Each action has a suitable fixture. No network or clipboard access.
    current = modes[index];
    sample = current === "lookup" ? 2 : current === "code" ? 1 : 0;
    id("mac-tools").hidden = true;
    id("mapped").hidden = sample !== 2;
    setText("write-value", url);
    list.hidden = wheel.hidden = true;
    id("answer").hidden = false;
    setText("answer-title", ui.labels[index]);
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
    menu(focus);
  }
  id("mac-reset").onclick = () => reset();
  id("next-sample").onclick = () => reset((sample + 1) % 3);
  id("mac-back").onclick = () => reset(sample, true);
  id("simulate-copy").onclick = () => setText("instruction", ui.copied);
  id("replace").onclick = () => write(false);
  id("append").onclick = () => write(true);
  id("undo-mac").onclick = () => { undo(); id("replace").focus(); };

  toggle.onclick = () => menu(true, wheel.hidden);
  let start, dragging = false;
  launch.onpointerdown = event => {
    if (event.button !== 0 || !event.isPrimary || toggle.hidden) return;
    dragging = false;
    start = event;
    launch.setPointerCapture(event.pointerId);
  };
  launch.onpointermove = event => {
    if (start?.pointerId !== event.pointerId) return;
    if (!dragging && Math.hypot(event.clientX - start.clientX, event.clientY - start.clientY) >= 8) {
      dragging = true;
      menu(false, true);
    }
    if (!dragging) return;
    const index = hit(event);
    if (index >= 0) highlight(index);
    wheel.classList.toggle("outside", index < 0);
  };
  launch.onpointerup = event => {
    if (start?.pointerId !== event.pointerId) return;
    start = null;
    wheel.classList.remove("outside");
    if (!dragging) return;
    const index = hit(event);
    if (index >= 0) run(index);
    else menu(false);
  };
  launch.onlostpointercapture = () => {
    if (start && dragging) menu(false);
    start = null;
    wheel.classList.remove("outside");
  };
  launch.onclick = event => { if (!event.detail || !dragging) menu(true); };

  function hit(event) {
    const target = document.elementFromPoint(event.clientX, event.clientY)?.closest("[data-sector]");
    return target ? Number(target.dataset.sector) : -1;
  }
  // Suppress the synthetic mouse click a touch can dispatch onto the newly
  // revealed Replace or Append button after pointerup has hidden the fan.
  wheel.addEventListener("touchstart", event => {
    if (event.touches.length === 1) event.preventDefault();
  }, { passive: false });
  wheel.onpointerdown = event => {
    if (event.button !== 0 || !event.isPrimary) return;
    pointer = event.pointerId;
    wheel.setPointerCapture(pointer);
  };
  wheel.onpointermove = event => {
    const index = hit(event);
    if (index >= 0) highlight(index);
    wheel.classList.toggle("outside", index < 0 && pointer === event.pointerId);
  };
  wheel.onpointerup = event => {
    if (pointer !== event.pointerId) return;
    const index = hit(event);
    pointer = null;
    wheel.classList.remove("outside");
    if (index >= 0) run(index);
  };
  wheel.onlostpointercapture = () => {
    pointer = null;
    wheel.classList.remove("outside");
  };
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
      start = pointer = null;
      wheel.classList.remove("outside");
      reset(sample, true);
    } else if (!wheel.hidden && (event.target === document.body || fan.contains(event.target))) {
      if (key === " " && event.target === document.body) return;
      if (key === "/" || key === "Enter" || key === " ") run(key === "/" ? 4 : active);
      else if (key === "ArrowRight" || key === "ArrowLeft") {
        sectors[(active + (key === "ArrowRight" ? 1 : 4)) % 5].focus();
      } else return;
    } else if (!list.hidden && (key === "ArrowDown" || key === "ArrowUp")) {
      const count = shortcuts.length;
      shortcuts[(order.indexOf(active) + (key === "ArrowDown" ? 1 : count - 1)) % count].focus();
    } else if (!list.hidden && /^[1-5]$/.test(key)) {
      run(order[Number(key) - 1]);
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
      fan.setAttribute("aria-label", ui.menu);
      sectors.forEach((node, index) => {
        node.setAttribute("aria-label", ui.labels[index]);
        node.querySelector("text").textContent = ui.labels[index];
      });
      shortcuts.forEach((button, i) => {
        button.querySelector("span").textContent = ui.labels[order[i]] + (order[i] === 5 ? " · HTTP" : "");
      });
      reset();
    }
  };
})();

window.addEventListener("hashchange", localize);
document.querySelector('link[rel="icon"]').href = byId("logo").src;
localize();
byId("language").hidden = false;
