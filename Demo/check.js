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
  expect(document.documentElement.lang === language && !id("tour").hidden, "Wrong language");
  expect(matchMedia("(prefers-color-scheme: dark)").matches === dark, "Wrong appearance");
  if (step === "large") {
    expect(innerWidth === 390 && parseFloat(getComputedStyle(id("language")).fontSize) >= 32,
      "Compact layout and large text not active");
  }
  const zh = language === "zh-Hans";
  const guide = zh ? "README_ZH.md#mac-应用" : "README.md#mac-app";
  const tag = new URL(id("offline").href).pathname.split("/").at(-2);
  expect(/^v\d+\.\d+\.\d+$/.test(tag) &&
    decodeURIComponent(id("guide").href) === "https://github.com/linw-dev/OneclickAI/blob/" + tag + "/" + guide,
    "Wrong Mac installation guide");
  expect(id("offline").href.endsWith("-offline.html") &&
    id("checksum").href === id("offline").href + ".sha256", "Mismatched downloads");
  expect(!document.querySelector("textarea, [contenteditable], form, input:not([type=checkbox])"),
    "The public demo must use preset examples only");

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
  expect(checks === (zh ? 24 : 36) && warnings === 6, "Missing example outcomes");
}
