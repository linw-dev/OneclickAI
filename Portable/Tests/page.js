// Called in the same isolated WebKit page before each snapshot. Capture
// the actual download bytes in memory instead of using the Downloads folder.
async function checkPage(language, dark, step) {
  "use strict";
  const id = key => document.getElementById(key);
  const click = key => id(key).click();
  const input = (key, value) => {
    id(key).value = value;
    id(key).dispatchEvent(new Event("input", { bubbles: true }));
  };
  function expect(ok, message) {
    if (!ok) throw new Error(message);
  }
  function press(key, options = {}) {
    document.dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true, ...options }));
  }
  function allowsHistory(area, inputType) {
    return area.dispatchEvent(new InputEvent("beforeinput", { inputType, bubbles: true, cancelable: true }));
  }
  // Simulate a browser that reports Undo only after changing the field.
  function lateUndo(key) {
    const area = id(key);
    area.value = "Unexpected older text";
    area.dispatchEvent(new InputEvent("input", { inputType: "historyUndo", bubbles: true }));
  }
  function fits(...keys) {
    for (const key of keys) {
      const el = id(key);
      expect(el.clientWidth && el.clientHeight && el.scrollWidth <= el.clientWidth + 1 &&
        el.scrollHeight <= el.clientHeight + 1, "Clipped sample in " + key);
    }
    expect(document.documentElement.scrollWidth <= innerWidth &&
      document.documentElement.scrollHeight <= innerHeight + 1, "Unexpected page scrolling");
  }
  // Check the request for a browser warning without showing a real dialog.
  const wouldWarn = () => !window.dispatchEvent(new Event("beforeunload", { cancelable: true }));
  async function compare() {
    click("compare");
    for (let i = 0; (!id("app") || id("app").hidden) && i < 500; i++) {
      if (id("message").hasAttribute("data-error")) break;
      await new Promise(resolve => setTimeout(resolve, 20));
    }
    expect(id("app") && !id("app").hidden && id("desk").inert, "Comparison failed");
  }
  const pair = JSON.parse(id("examples").content.textContent);
  const selected = pair[1].replaceAll("16:00", "15:00").replaceAll("20°F", "20°C");
  const edited = language === "en"
    ? selected.replace("20°C.\n", "20°C.\nPlease bring your latest sketches.\n")
    : selected + "请带上最新的草图。\n";
  expect(matchMedia("(prefers-color-scheme: dark)").matches === dark, "Incorrect color scheme");

  if (step === "portable") {
    if (document.documentElement.lang !== language) click("locale");
    click("example");
    expect(document.documentElement.lang === language, "Incorrect language");
    expect(id("a").value === pair[0] && id("b").value === pair[1], "Missing sample");
    fits("a", "b", "compare");
    return;
  }

  if (step === "edit") {
    // Some input methods clear isComposing on the key that commits a word.
    id("a").dispatchEvent(new Event("compositionstart"));
    press("Enter", { metaKey: true });
    expect(id("compare").disabled && id("stop").hidden, "Compared a provisional draft");
    id("a").dispatchEvent(new Event("compositionend"));
    await compare();
    // Start from the original. In the filtered list, applying all visible
    // changes must leave both wording choices alone.
    const count = () => document.querySelectorAll("#list input:checked").length;
    const flagged = pair[0].replaceAll("15:00", "16:00").replaceAll("20°C", "20°F");
    expect(id("reject") && id("accept").getAttribute("aria-disabled") === "true", "Missing bulk controls");
    id("reject").focus();
    click("reject");
    expect(id("paper").textContent === pair[0] && count() === 0, "Could not start with the original");
    expect(document.activeElement === id("reject"), "Bulk decision moved focus");
    click("flagged");
    expect(id("reject").hidden, "Offered to change hidden rows");
    click("accept");
    expect(id("paper").textContent === flagged && count() === 4, "Touched hidden wording");
    click("accept");
    click("undo");
    expect(id("paper").textContent === pair[0] && count() === 0, "Undo lost the original");
    click("redo");
    expect(id("paper").textContent === flagged && count() === 4, "Redo changed hidden rows");
    // A highlight can point to wording hidden by the filter. Show the
    // matching row without accepting it, and leave Undo for actual edits.
    const marks = id("paper").querySelectorAll("mark");
    marks[4].click();
    const row = id("list").children[4];
    expect(!row.hidden && row.classList.contains("current") && marks[4].classList.contains("current") &&
      id("all").getAttribute("aria-pressed") === "true", "Could not find a hidden change from the preview");
    id("paper").focus();
    id("paper").dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    document.activeElement.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", repeat: true, bubbles: true }));
    expect(document.activeElement === row.querySelector("input") && id("paper").textContent === flagged,
      "Preview shortcut missed the choice or changed it");
    marks[3].click();
    click("go-choice");
    expect(document.activeElement === id("list").children[3].querySelector("input") &&
      id("paper").textContent === flagged, "Show in list missed the later time");
    click("undo");
    expect(id("paper").textContent === pair[0], "Locating a change added an undo step");
    click("redo");
    click("accept");
    expect(id("paper").textContent === pair[1], "Could not accept all six");
    click("keep");
    expect(id("paper").textContent === selected, "Unexpected selections");
    expect(document.querySelectorAll("#list input:checked").length === 2, "Wrong number of choices");
    fits("list", "paper");
    click("edit");
    expect(id("manuscript").value === selected, "Edited a reference instead of the selections");
    expect(!wouldWarn(), "Close warning on an untouched copy");
    input("manuscript", edited);
    expect(wouldWarn(), "No warning for hand edits");
    document.querySelector('[data-source="revision"]').click();
    expect(id("reference").textContent === pair[1], "Wrong reference");
    expect(id("manuscript").value === edited && !id("save-edit").disabled, "Missing edited copy");
    id("manuscript").blur();
    fits("reference", "manuscript", "save-edit");
    return;
  }

  if (step === "large") {
    function inside(selector) {
      const el = document.querySelector(selector);
      const rect = el.getBoundingClientRect();
      expect(el.clientWidth && el.scrollWidth <= el.clientWidth + 1 &&
        rect.left >= -1 && rect.right <= innerWidth + 1 &&
        document.documentElement.scrollWidth <= innerWidth, "Clipped large controls in " + selector);
    }
    expect(innerWidth === 390 && parseFloat(getComputedStyle(id("locale")).fontSize) >= 32,
      "Did not apply the compact viewport and minimum font");
    const original = id("a");
    const long = "~".repeat(4095);
    const offset = "説 🦋 " + long + " ";
    input("a", offset + long);
    expect(!original.classList.contains("unbroken"), "Joined two shorter words");
    original.dispatchEvent(new Event("compositionstart"));
    input("a", offset + long + "!");
    expect(!original.classList.contains("unbroken"), "Changed font during composition");
    original.dispatchEvent(new Event("compositionend"));
    expect(original.classList.contains("unbroken"), "Missed an offset 4096-character word");
    input("a", "\udc00");
    expect(id("compare").disabled, "Incomplete input accepted");
    input("a", "");
    expect(!original.classList.contains("unbroken"), "Did not restore the usual font");
    click("example");
    inside(".mast");
    // Text-only scaling can leave the screen wider than a media breakpoint.
    const root = document.documentElement;
    root.style.fontSize = "300%";
    for (const selector of ["#help", ".caption", "#label-a", "#label-b", "#compare"]) inside(selector);
    click("help");
    inside("#guide .bar");
    inside("#guide .instructions");
    click("done");
    root.style.removeProperty("font-size");
    await compare();
    click("keep");
    inside(".bulk");
    inside("#reject");
    inside(".head .switch");
    const paper = id("paper"), style = getComputedStyle(paper);
    expect(paper.clientHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom) >=
      parseFloat(style.lineHeight), "Not enough room for a preview line");
    expect(document.querySelector(".key").getBoundingClientRect().bottom <=
      document.querySelector(".heading").getBoundingClientRect().top, "Legend overlaps the list");
    click("edit");
    inside("#sources");
    expect(id("manuscript").value === selected, "Lost review after resizing");
    root.style.fontSize = "300%";
    for (const selector of ["#sources", "#save-edit", "#edit-heading"]) inside(selector);
    root.style.removeProperty("font-size");
    // A WebKit textarea can report a normal scrollWidth yet clip the last
    // part of an unbroken word. The final visual line must fit on its own.
    if (CSS.supports("font-size-adjust", "ic-width calc(round(1ch, 1px) / 1ch)")) {
      const area = id("manuscript");
      const value = "A".repeat(131068) + "END!";
      input("manuscript", value);
      area.setSelectionRange(value.length - 1, value.length - 1);
      getSelection().modify("move", "backward", "lineboundary");
      const last = value.slice(area.selectionStart);
      area.scrollLeft = 1e6;
      expect(area.scrollLeft <= 1 && area.value === value, "Unexpected horizontal scroll or changed text");
      area.value = last;
      area.setSelectionRange(0, 0);
      getSelection().modify("move", "forward", "lineboundary");
      expect(last.endsWith("END!") && area.selectionEnd === last.length, "Clipped final line");
    }
    return;
  }

  let file, name, prompts = 0;
  const create = URL.createObjectURL;
  URL.createObjectURL = blob => {
    if (blob.type.startsWith("text/plain")) file = blob;
    return create.call(URL, blob);
  };
  HTMLAnchorElement.prototype.click = function () { name = this.download; };
  window.confirm = () => { prompts++; return false; };
  async function checkFile(filename, value) {
    const expected = new TextEncoder().encode(value);
    expect(file && name === filename && file.size === expected.length, "Wrong download");
    const actual = new Uint8Array(await file.arrayBuffer());
    expect(actual.every((byte, i) => byte === expected[i]), "Wrong download bytes");
    file = name = null;
  }

  const editor = id("manuscript");
  expect(allowsHistory(editor, "historyUndo") && !allowsHistory(id("b"), "historyRedo"),
    "History crossed from the editor to an inactive draft");
  editor.dispatchEvent(new Event("compositionstart"));
  press("s", { metaKey: true });
  press("Escape");
  expect(!file && !id("finish").inert, "Saved or left during composition");
  editor.dispatchEvent(new Event("compositionend"));
  press("s", { ctrlKey: true });
  await checkFile("oneclick-edited.txt", edited);
  expect(!wouldWarn(), "Close warning after requesting the edited copy");
  input("manuscript", edited + "!");
  press("Escape");
  expect(wouldWarn(), "Returning to review lost the close warning");
  expect(id("finish").inert && id("paper").textContent === selected, "Lost review");
  click("save");
  expect(!file && prompts === 1, "Saved selections without warning");
  expect(wouldWarn(), "Saving selections dismissed the warning for a different copy");
  click("edit");
  input("manuscript", edited);
  press("Escape");
  click("accept");
  click("edit");
  const earlier = id("save-edit");
  expect(editor.readOnly && !id("resolve").hidden && !earlier.disabled, "Missing earlier copy");
  expect(earlier.getAttribute("aria-describedby") === "different", "Unclear download target");
  const restore = id("restore-decisions");
  expect(document.activeElement === restore && restore.getAttribute("aria-describedby") === "different" &&
    id("different").textContent.trim(), "Missing explanation on the focused conflict action");
  expect(!allowsHistory(editor, "historyUndo"), "History allowed in the read-only copy");
  expect(id("reference").textContent === pair[1] && editor.value === edited, "Copies mixed");
  // Declining or saving the earlier copy must keep the newer decisions
  // and the hand edits separate. Confirm once per request.
  press("s", { metaKey: true });
  expect(!file && prompts === 2 && wouldWarn() && id("edit-receipt").textContent,
    "Cancelled download dismissed the warning or left no feedback");
  click("discard-edit");
  expect(prompts === 3 && editor.value === edited, "Discarded without consent");
  let confirmation;
  window.confirm = message => { confirmation = message; prompts++; return true; };
  click("save-edit");
  expect(prompts === 4 && confirmation.includes("oneclick-edited.txt"), "Missing earlier copy confirmation");
  await checkFile("oneclick-edited.txt", edited);
  expect(!wouldWarn() && editor.readOnly && editor.value === edited && !id("resolve").hidden,
    "Saving an earlier copy changed the conflict");
  press("Escape");
  expect(id("paper").textContent === pair[1] && id("list").querySelectorAll("input:checked").length === 6,
    "Saving an earlier copy restored its choices");
  click("save");
  expect(prompts === 5, "No warning before omitting hand edits");
  await checkFile("oneclick-final.txt", pair[1]);
  click("edit");
  expect(editor.readOnly && editor.value === edited, "Saving the selections lost the earlier copy");
  window.confirm = () => false;
  click("edit-language");
  const translated = document.documentElement.lang;
  click("restore-decisions");
  expect(translated !== language && document.documentElement.lang === translated,
    "Restoring choices reset the editor language");
  click("edit-language");
  expect(!editor.readOnly && editor.value === edited && !earlier.hasAttribute("aria-describedby"),
    "Lost earlier edits or retained an obsolete warning");
  press("Escape");
  expect(id("paper").textContent === selected, "Choices did not return");
  click("undo");
  expect(id("paper").textContent === pair[1], "Could not undo restoration");
  click("redo");
  click("back");
  expect(id("a").value === pair[0] && id("b").value === pair[1], "Changed the original inputs");
  expect(!allowsHistory(editor, "historyUndo") && allowsHistory(id("a"), "historyRedo"),
    "History crossed from a draft to the inactive editor");
  if (!id("help").hidden) {
    click("help");
    expect(!allowsHistory(id("a"), "historyUndo"), "Draft history allowed behind Help");
    click("done");
  }
  click("compare");
  click("edit");
  expect(id("manuscript") === editor && editor.value === edited, "Could not resume editing");
  input("manuscript", "\ud800");
  expect(id("save-edit").disabled, "Incomplete UTF-16 allowed");
  const large = "雪".repeat(43691);
  input("manuscript", large);
  expect(!id("edit-note").hidden && !id("save-edit").disabled, "Missing size notice");
  window.confirm = () => true;
  click("save-edit");
  await checkFile("oneclick-edited.txt", large);
  click("start-again");
  expect(id("manuscript") !== editor && id("manuscript").value === selected, "Reset failed");
  const original = id("a");
  lateUndo("b");
  expect(id("b").value === pair[1] && id("a") === original, "Undo reached an inactive draft");
  input("manuscript", edited);
  click("save-edit");
  await checkFile("oneclick-edited.txt", edited);
  press("Escape");
  lateUndo("manuscript");
  expect(id("manuscript").value === edited && !wouldWarn(), "Undo reached the saved copy");
  click("edit");
  click("save-edit");
  await checkFile("oneclick-edited.txt", edited);
  click("start-again");
  press("Escape");
  click("save");
  await checkFile("oneclick-final.txt", selected);
  click("back");
  const oldA = id("a"), oldB = id("b");
  input("b", "");
  click("clear");
  expect(!wouldWarn(), "Stale close warning");
  expect(!id("app") && !id("finish") && !id("a").value && !id("b").value, "Clear failed");
  expect(oldA !== id("a") && oldB !== id("b"), "Clear kept a draft's native history");
  id("b").dispatchEvent(new Event("compositionstart"));
  expect(id("compare").disabled, "Replacement field ignored composition");
  id("b").dispatchEvent(new Event("compositionend"));
  expect(!id("compare").disabled, "Replacement field stayed disabled");

  // Each new pair gets a new worker. Losing a compiled module in transit
  // must not lose the drafts or send a second copy of them.
  const NativeWorker = window.Worker;
  let opened = 0, closed = 0, sent = 0;
  window.Worker = class extends NativeWorker {
    constructor(...args) {
      super(...args);
      opened++;
    }
    postMessage(data, ...args) {
      if (data instanceof WebAssembly.Module) {
        if (opened === 3) return; // Dropped while receiving.
        if (opened === 5) throw new DOMException("Unavailable", "DataCloneError");
      } else if (data.left || data.right) {
        sent++;
        expect(!data.prepare && data.left instanceof Uint8Array && data.right instanceof Uint8Array,
          "Unexpected draft bytes");
      }
      return super.postMessage(data, ...args);
    }
    terminate() { closed++; super.terminate(); }
  };
  try {
    // Simulate a foreground tab in this offscreen window.
    Object.defineProperty(document, "hidden", { value: false, configurable: true });
    input("a", pair[0]);
    for (let i = 1; i <= 5; i++) {
      const next = pair[1] + i;
      input("b", next);
      await compare();
      expect(id("paper").textContent === next, "Stale comparison");
      expect(opened === i && closed === i && sent === i, "Unexpected worker lifetime");
      click("back");
    }
    click("clear");
  } finally {
    delete document.hidden;
    window.Worker = NativeWorker;
  }
}
