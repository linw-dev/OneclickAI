// Exercise the generated tour, including every outcome encoded by Samples.swift.
// This file is only run by the offscreen test. It never ships on Pages.
async function checkPage(language, dark, step) {
  "use strict";
  const id = key => document.getElementById(key);
  const click = key => id(key).click();
  const visible = node => node.getClientRects().length && getComputedStyle(node).visibility === "visible";
  function expect(condition, message) {
    if (!condition) throw new Error(message);
  }
  function fits(node) {
    const box = node.getBoundingClientRect();
    expect(box.width && box.left >= -1 && box.right <= innerWidth + 1 &&
      node.scrollWidth <= node.clientWidth + 2, "Clipped " + (node.id || node.className));
  }
  function fitsSentenceAction() {
    const button = id("add-sentence");
    fits(button);
    fits(button.parentElement);
    fits(id("editor"));
  }
  if (document.documentElement.lang !== language) {
    click("language");
    for (let i = 0; i < 100 && document.documentElement.lang !== language; i++) {
      await new Promise(resolve => setTimeout(resolve, 10));
    }
  }
  expect(document.documentElement.lang === language && !id("mac").hidden, "Wrong language");
  expect(matchMedia("(prefers-color-scheme: dark)").matches === dark, "Wrong appearance");
  if (step === "large") {
    expect(innerWidth === 390 && parseFloat(getComputedStyle(id("language")).fontSize) >= 32,
      "Compact layout and large text not active");
  }
  const zh = language === "zh-Hans";
  const guide = zh ? "README_ZH.md#mac-应用" : "README.md#mac-app";
  const tag = new URL(id("offline").href).pathname.split("/").at(-2);
  expect(/^v\d+\.\d+\.\d+$/.test(tag) &&
    decodeURIComponent(id("guide").href) === "https://github.com/linw-dev/OneclickAI/blob/main/" + guide,
    "Wrong Mac installation guide");
  expect(id("offline").href.endsWith("-offline.html") &&
    id("checksum").href === id("offline").href + ".sha256", "Mismatched downloads");
  expect(!document.querySelector("textarea, [contenteditable], form, input:not([type=checkbox])"),
    "The public demo must use preset examples only");

  const prefix = zh ? "#zh" : "#en";
  async function visit(key, target) {
    click(key);
    for (let i = 0; i < 100 && id(target).hidden; i++) {
      await new Promise(resolve => setTimeout(resolve, 10));
    }
    expect(!id(target).hidden, "Failed navigation to " + target);
  }
  expect(id("mac-download").href === id("offline").href.replace("-offline.html", "-macOS-universal-adhoc.dmg") &&
    id("mac-checksum").href === id("mac-download").href + ".sha256", "Mismatched Mac downloads");
  expect(id("tour").hidden && id("offline").hidden && id("review-link").hash === prefix + "/meeting", "Wrong landing page");
  const initial = id("selection").textContent;
  click("next-sample");
  expect(id("selection").textContent.includes(".filter"), "Missing Swift example");
  click("mac-reset");
  expect(id("selection").textContent === initial, "Mac reset failed");
  const modes = ["translate", "polish", "summary", "code", "lookup"];
  const actions = id("actions");
  expect(visible(actions) && actions.children.length === modes.length &&
    actions.getAttribute("aria-label") === (zh ? "动作列表" : "Action list"), "Missing Mac action list");
  modes.forEach((mode, index) => {
    const button = actions.children[index];
    expect(button.id === "choose-" + mode && button.getAttribute("aria-keyshortcuts") === String(index + 1),
      "Wrong action order or shortcut for " + mode);
    fits(button);
  });
  for (const key of ["launch", "mac", "mail"]) fits(id(key));
  function press(key, options = {}) {
    const event = new KeyboardEvent("keydown", { key, bubbles: true, cancelable: true, ...options });
    document.activeElement.dispatchEvent(event);
    expect(event.defaultPrevented, "Unhandled Mac shortcut " + key);
  }
  click("launch");
  expect(document.activeElement === id("choose-translate"), "Sparkle did not focus Translate");
  press("ArrowUp");
  expect(document.activeElement === id("choose-lookup"), "Up did not wrap to the HTTP workflow");
  press("ArrowDown");
  expect(document.activeElement === id("choose-translate"), "Down did not wrap to Translate");
  press("5");
  expect(visible(id("mapped")) && !visible(actions) && id("selection").textContent === "DEV-2048",
    "Number key did not open the HTTP sample");
  press("Escape");
  expect(visible(actions) && document.activeElement === id("choose-lookup"), "Escape lost the ticket action");
  press("4");
  expect(visible(id("answer")) && id("selection").textContent.includes(".filter"), "Missing code shortcut");
  press(" ", { code: "Space", ctrlKey: true, shiftKey: true });
  expect(visible(actions) && document.activeElement === id("choose-code"), "Palette shortcut lost the code action");
  click("mac-reset");
  for (const mode of modes) {
    click("choose-" + mode);
    const original = id("selection").textContent, answer = id("answer-text").textContent;
    expect(visible(id("answer")) && answer && answer !== original, "Missing Mac result");
    const applied = mode === "lookup" ? "https://issues.example.com/DEV-2048" : answer;
    expect(Boolean(visible(id("mapped"))) === (mode === "lookup"), "Wrong HTTP mapping");
    if (mode === "lookup") {
      expect(original === "DEV-2048" && id("write-value").textContent === applied && applied !== answer,
        "The ticket should display the title and apply the link");
    }
    const hint = id("instruction").textContent;
    click("simulate-copy");
    expect(id("instruction").textContent !== hint && id("selection").textContent === original, "Copy changed example");
    click("replace");
    expect(id("selection").textContent === applied, "Replace failed");
    click("undo-mac");
    expect(id("selection").textContent === original, "Undo failed");
    click("append");
    expect(id("selection").textContent === original + "\n" + applied, "Append failed");
    for (const key of ["mac-download", "mac", "mail", "answer", "undo-mac"]) fits(id(key));
    expect(document.documentElement.scrollWidth <= innerWidth, "Mac demo horizontal scroll");
    click("undo-mac");
    click("mac-back");
    expect(!visible(id("answer")), "Return to action list failed");
  }
  click("mac-reset");
  await visit("review-link", "tour");
  expect(id("mac").hidden && id("home").hash === prefix && id("meeting").getAttribute("aria-selected") === "true",
    "Wrong reviewer destination");

  let checks = 0, warnings = 0;
  const samples = JSON.parse(id("examples").textContent)[zh ? "zh" : "en"];
  for (const [topic, { edits, previews }] of Object.entries(samples)) {
    click(topic);
    const boxes = [...id("edits").querySelectorAll("input")];
    expect(boxes.length === edits.length && id(topic).getAttribute("aria-selected") === "true", topic);
    for (const [mask, { text, ranges, warning }] of previews.entries()) {
      // A set bit keeps the original. Each checked box accepts the proposal.
      boxes.forEach((box, i) => {
        if (box.checked === Boolean(mask & (1 << i))) box.click();
      });
      const result = id("result");
      const marks = [...result.querySelectorAll("mark")];
      expect(result.textContent === text && marks.length === ranges.length && !result.querySelector("a"),
        "Wrong preview in " + topic);
      ranges.forEach(([start, length], i) => {
        expect(marks[i].textContent === text.slice(start, start + length) &&
          marks[i].classList.contains("kept") !== boxes[i].checked, "Wrong highlight");
      });
      for (const node of document.querySelectorAll("#offline, .diff, .values, #result, .resources")) fits(node);
      expect(document.documentElement.scrollWidth <= innerWidth, "Unexpected horizontal scroll");
      expect(id("task-warning").hidden === !warning, "Unexpected task warning");
      if (topic === "tasks" && mask === 1) {
        expect(warning?.checkID === 0 && warning.missing === (zh ? "座位" : "Seating") &&
          warning.duplicate === (zh ? "灯光" : "Lights"), "Wrong 09:00 task warning");
      }
      if (warning) {
        const target = boxes[warning.checkID];
        const message = id("task-message").textContent;
        expect(message.includes(warning.missing) && message.includes(warning.duplicate) &&
          target.getAttribute("aria-describedby") === "task-message", "Missing task details");
        const action = (zh ? "核对 " : "Check ") + edits[warning.checkID].time;
        expect(id("locate-task").textContent === action, "Wrong task location label");
        click("locate-task");
        expect(document.activeElement === target && result.textContent === text &&
          boxes.every((box, i) => box.checked !== Boolean(mask & (1 << i))), "Wrong task focus or choice");
        target.click();
        expect(id("task-warning").hidden && !target.hasAttribute("aria-describedby"), "Stale warning");
        click("undo");
        expect(!id("task-warning").hidden && result.textContent === text, "Could not undo task change");
        warnings++;
      }
      checks++;
    }
    click("reset");
    click("undo");
    expect(boxes.every(box => !box.checked), "Could not undo reset");
    click("redo");
    expect(boxes.every(box => box.checked), "Could not redo reset");
    click("finish");
    fitsSentenceAction();
    click("original");
    expect(id("reference-text").textContent === previews.at(-1).text, "Wrong reference");
    click("revision");
    click("add-sentence");
    click("back-to-review");
    boxes[0].click();
    click("finish");
    expect(visible(id("sentence")) && visible(id("restore-choices")) &&
      id("reference-text").textContent === previews[1].text &&
      id("final-text").textContent === previews[0].text, "Edits and choices mixed");
    click("restore-choices");
    fitsSentenceAction();
    expect(visible(id("sentence")) && boxes[0].checked, "Could not restore edited choices");
    click("add-sentence");
    fitsSentenceAction();
    expect(!visible(id("sentence")), "Could not undo sample sentence");
    click("back-to-review");
  }
  await visit("home", "mac");
  expect(checks === (zh ? 24 : 36) && warnings === 6, "Missing example outcomes");
}
