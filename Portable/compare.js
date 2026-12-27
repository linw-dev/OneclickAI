// TextEncoder would silently replace a lone surrogate. Older browsers
// can check in Unicode mode, which skips valid pairs including emoji.
function isDraftWellFormed(value) {
  return typeof value.isWellFormed === "function"
    ? value.isWellFormed() : !/[\uD800-\uDFFF]/u.test(value);
}

// WebKit can clip the end of a single huge word even when scrollWidth
// matches clientWidth. Only such runs need a fixed advance. Do not switch
// fonts while the input method owns the marked text.
function sizeDraftText(area, value, composing) {
  area.classList.toggle("lengthy", value.length >= 2048);
  if (composing) return;
  const limit = 4096;
  let run = 0;
  // Scan each possible window from its end. A separator at i rules out
  // every remaining window ending before i + limit.
  for (let i = limit - 1; i < value.length && run < limit;) {
    const code = value.charCodeAt(i);
    if (code > 32 && code < 127) {
      run++;
      i--;
    } else {
      run = 0;
      i += limit;
    }
  }
  const unbroken = run === limit;
  if (area.classList.contains("unbroken") === unbroken) return;
  area.classList.toggle("unbroken", unbroken);
  if (unbroken) alignDraftText(area);
  else area.style.removeProperty("--draft-step");
}

function alignDraftText(area) {
  // Scale the half-pixel grid with desktop zoom, including fractional ratios.
  const ratio = window.devicePixelRatio || 1;
  const step = Math.max(1, Math.round(ratio)) / (2 * ratio);
  area.style.setProperty("--draft-step", step + "px");
}

(() => {
  "use strict";
  // Never create an editable field inside a hosted document, embedded preview
  // or remote file URL. The public demo is a separate, example-only page.
  if (location.protocol !== "file:" || location.hostname || window.top !== window) return;
  if (!window.Worker || !window.WebAssembly || !window.DecompressionStream ||
      !window.TextEncoder || !window.TextDecoder || !window.AbortController ||
      !("inert" in HTMLElement.prototype)) return;

  const id = key => document.getElementById(key);
  id("input").append(id("entry").content.cloneNode(true));
  const desk = id("desk"), mount = id("review"), submit = id("compare"), stop = id("stop");
  const encoder = new TextEncoder();
  const limit = 128 * 1024;
  window.addEventListener("resize", () => {
    for (const area of document.querySelectorAll("textarea.unbroken")) alignDraftText(area);
  });
  const guide = id("guide");
  const example = JSON.parse(id("examples").content.textContent);

  // A browser can send Undo to a different panel from the one with focus.
  // WebKit moves the native history cursor before beforeinput. Cancelling
  // the edit alone leaves a Redo that would repeat the unchanged text.
  let freshEdit = false, movesHistoryFirst = true;
  function bindDraftInput(parent, rebind, changed) {
    // Keep only the current display value. A browser can report a history
    // action as input alone, after it has already changed the DOM.
    let display = "";
    function replace(area, fresh) {
      display = fresh.value;
      area.replaceWith(fresh);
      rebind(fresh);
    }
    function listen(event) {
      const area = event.target;
      if (!(area instanceof HTMLTextAreaElement)) return;
      const before = event.type === "beforeinput";
      const undo = event.inputType === "historyUndo";
      const history = undo || event.inputType === "historyRedo";
      if (event.isTrusted) {
        // After typing, Redo is empty until the first Undo advances.
        // With two populated stacks a query cannot tell us the order.
        if (before && undo && freshEdit) {
          movesHistoryFirst = document.queryCommandEnabled?.("redo") !== false;
        }
        if (history) freshEdit = false;
        else if (!before) freshEdit = true;
      }
      if (!history || (!guide.open && !area.readOnly && !area.closest("[inert]"))) {
        if (!before) {
          display = area.value;
          changed();
        }
        return;
      }
      if (before) {
        event.preventDefault();
        if (!event.isTrusted || !movesHistoryFirst) return;
      }

      // Retire just the affected native history if it already advanced,
      // including commands reported only as input. Never replay an edit.
      const { selectionStart, selectionEnd, selectionDirection, scrollLeft, scrollTop } = area;
      const focused = document.activeElement === area;
      const fresh = area.cloneNode(false);
      fresh.value = before ? area.value : display;
      replace(area, fresh);
      if (focused) fresh.focus({ preventScroll: true });
      fresh.setSelectionRange(selectionStart, selectionEnd, selectionDirection);
      fresh.scrollLeft = scrollLeft;
      fresh.scrollTop = scrollTop;
    }
    parent.addEventListener("beforeinput", listen, true);
    parent.addEventListener("input", listen, true);
    return replace;
  }

  const english = {
    title: "Compare drafts", local: "This file compares text on your device. Nothing is uploaded.",
    help: "Help", done: "Done", licenses: "Licenses and acknowledgments",
    start: "Start with two drafts",
    add: "Paste text, open a UTF-8 text file or drop one file on each side. Use ⌘↩ or Ctrl+Enter to compare. Each draft can be up to 128 KiB.",
    choose: "Decide what to keep",
    how: "Uncheck an edit to keep the original. Click a highlight to find its row. Show in list takes you to its checkbox. Use ↑ and ↓ to move and Space to toggle. Flags can miss changes. Read the final text before saving.",
    keep: "Save before closing",
    save: "Choose Edit final text to write in a copy. Escape returns to review. ⌘S or Ctrl+S in the editor saves the copy. In review it saves the checked text. Downloads are unencrypted UTF-8 files. Reloading or closing this tab clears your work.",
    privacy: "Working offline",
    safety: "This file uses local rules. It makes no network requests and stores no draft history. Browser extensions, cloud folders and input tools may still have access to your text.",
    example: "Load example", original: "Original", revision: "Revision", open: "Open file",
    from: "Open original file", to: "Open revision file",
    paste: ["Paste the original here", "Paste the revision here"],
    swap: "Swap drafts", clear: "Clear both", limit: "128 KiB per draft",
    compare: "Review changes", resume: "Resume review", restore: "Restore previous drafts",
    cancel: "Cancel", compareKey: "Review changes (⌘ or Ctrl + Enter)",
    bytes: n => n === 1 ? "1 byte" : n.toLocaleString("en-US") + " bytes",
    crlf: "Keeps CRLF line breaks.", cr: "Keeps CR line breaks.",
    endings: "Mixed line breaks. Edits use LF.", edited: "Edited text uses LF.",
    over: "Over 128 KiB", shorter: "Shorten this draft to 128 KiB or less.",
    incomplete: "Incomplete character. Paste the affected text again.",
    empty: "Add some text or load the example.",
    saveHint: "Review the changes first. Then press ⌘S or Ctrl+S to save the final text.",
    replace: "Replace both drafts with the example?",
    replaceFile: ["Replace the original with this file?", "Replace the revision with this file?"],
    erase: "Clear both drafts, review choices and hand edits from this tab?",
    returnToPair: "Replace these drafts with the pair from your previous review?",
    newPair: "Start a new review? This will clear your previous choices and hand edits.",
    reading: "Reading file…", running: "Comparing on this device…", stopped: "Cancelled. Your drafts are unchanged.",
    tooBig: "File exceeds 128 KiB. Choose a smaller file.",
    utf8: "This file is not valid UTF-8. Export it as UTF-8 plain text and try again.",
    readError: "Couldn’t read this file. Try opening a local copy or paste the text.",
    drop: "Drop one text file onto Original or Revision.",
    timeout: "Comparison took too long. Try shorter drafts.",
    failure: "Couldn’t compare here. Try a fresh copy of this file in a current desktop browser.",
    cleared: "Drafts, choices and hand edits cleared.", swapped: "Drafts swapped.",
    loaded: "File opened.", ready: "Example loaded."
  };
  const chinese = {
    title: "对比草稿", local: "在本机对比，不上传文字。",
    help: "帮助", done: "完成", licenses: "许可与致谢",
    start: "放入两份草稿",
    add: "粘贴文字、打开 UTF-8 纯文本文件，或往每一栏拖入一个文件。每份最多 128 KiB。按 ⌘↩ 或 Ctrl+回车对比。",
    choose: "挑选要采用的改动",
    how: "取消勾选可保留原文。点预览中的高亮处找到对应行，点“定位改动”跳到勾选框。用 ↑ 和 ↓ 移动，按空格键切换。提醒可能有遗漏，请在保存前通读定稿。",
    keep: "关闭前保存",
    save: "点“微调定稿”可在副本中改写，按 Esc 返回审阅。在微调时按 ⌘S 或 Ctrl+S 保存副本，在审阅时保存勾选结果。下载的是未加密的 UTF-8 纯文本。重新载入或关闭标签页会清空进度。",
    privacy: "离线使用",
    safety: "这个文件用本机规则对比文字，不请求网络，也不保存草稿历史。浏览器扩展、云端文件夹和输入工具仍可能接触文字。",
    example: "载入示例", original: "原稿", revision: "修订稿", open: "打开文件",
    from: "打开原稿文件", to: "打开修订稿文件",
    paste: ["在这里粘贴原稿", "在这里粘贴修订稿"],
    swap: "交换两稿", clear: "清空", limit: "每份最多 128 KiB",
    compare: "审阅改动", resume: "继续审阅", restore: "恢复上次审阅的草稿",
    cancel: "取消", compareKey: "审阅改动（⌘ 或 Ctrl + 回车）",
    bytes: n => n.toLocaleString("zh-Hans") + " 字节",
    crlf: "保留 CRLF 换行。", cr: "保留 CR 换行。",
    endings: "混合换行，编辑后改用 LF。", edited: "已编辑，换行使用 LF。",
    over: "超过 128 KiB", shorter: "请将这份草稿缩短至 128 KiB 以内。",
    incomplete: "字符不完整。请重新粘贴这段文字。",
    empty: "请先输入文字或载入示例。",
    saveHint: "请先审阅改动，再按 ⌘S 或 Ctrl+S 保存定稿。",
    replace: "用示例替换两份草稿？", replaceFile: ["用此文件替换原稿？", "用此文件替换修订稿？"],
    erase: "清空此标签页中的两份草稿、审阅选择和手动修改？",
    returnToPair: "用上次审阅的两份草稿替换当前内容？",
    newPair: "开始新的审阅？上次的审阅选择和手动修改将被清除。",
    reading: "正在读取文件…", running: "正在本机对比…", stopped: "已取消，两份草稿保持不变。",
    tooBig: "文件超过 128 KiB，请选择较小的文件。",
    utf8: "文件编码不是有效的 UTF-8。请另存为 UTF-8 纯文本后重试。",
    readError: "无法读取此文件。请尝试打开本机副本，或直接粘贴文字。",
    drop: "请将单个文本文件拖入原稿或修订稿区域。",
    timeout: "对比耗时过长，请缩短草稿后重试。",
    failure: "无法在此对比。请重新下载文件并使用新版桌面浏览器打开。",
    cleared: "已清空草稿、审阅选择和手动修改。", swapped: "已交换两稿。",
    loaded: "已打开文件。", ready: "已载入示例。"
  };
  let t = /^zh\b/i.test(navigator.language) ? chinese : english;
  let review = null, pending = null, picker = null, composing = null;
  let message = "", error = false;
  let idle = null, timer;
  let compiled = null, expiry;

  // A textarea normalizes CRLF and CR to LF. Keep the file's convention
  // when editing it. A mixed file keeps its exact bytes until changed, and
  // browser Undo can still recover those original endings.
  function draftBuffer(raw) {
    const display = raw.replace(/\r\n?/g, "\n");
    const format = !raw.includes("\r") ? "lf"
      : !raw.includes("\n") ? "cr"
      : /[\r\n]/.test(raw.replace(/\r\n/g, "")) ? "mixed" : "crlf";
    function text(value) {
      if (value === display) return raw;
      if (format === "crlf") return value.replace(/\n/g, "\r\n");
      if (format === "cr") return value.replace(/\n/g, "\r");
      return value;
    }
    function notice(value) {
      if (format === "lf") return "";
      return format === "mixed" ? (value === display ? "endings" : "edited") : format;
    }
    return { display, text, notice };
  }
  const fields = ["a", "b"].map((key, index) => {
    let area = id(key), source = null;
    const count = id("bytes-" + key), ending = id("ending-" + key);
    const open = id("open-" + key), section = area.closest("section");
    const replaceArea = bindDraftInput(section, fresh => { area = fresh; }, () => {
      invalidatePicker();
      if (pending) finish(pending);
      show();
      prepare();
    });
    function set(value) {
      // Assigning .value can leave native Undo or Redo pointing at the
      // previous draft, even after clearing an already empty field.
      source = value.includes("\r") ? draftBuffer(value) : null;
      const fresh = id("entry").content.querySelector("#" + key).cloneNode(false);
      fresh.value = source ? source.display : value;
      replaceArea(area, fresh);
      area.setSelectionRange(0, 0);
    }
    function text() {
      return source ? source.text(area.value) : area.value;
    }
    function measure() {
      const value = text();
      const n = value.length > limit ? limit + 1 :
        isDraftWellFormed(value) ? encoder.encode(value).length : -1;
      const issue = n < 0 ? "incomplete" : n > limit ? "shorter" : "";
      sizeDraftText(area, value, composing === area);
      count.textContent = n < 0 ? t.incomplete : n > limit ? t.over : t.bytes(n);
      ending.textContent = source ? t[source.notice(area.value)] : "";
      count.parentElement.toggleAttribute("data-error", !!issue);
      area.setAttribute("aria-invalid", String(!!issue));
      area.placeholder = t.paste[index];
      open.setAttribute("aria-label", index ? t.to : t.from);
      return issue;
    }
    // The section outlives the textarea. Capture events only from its
    // current draft, including non-bubbling input method events.
    function on(type, handle) {
      section.addEventListener(type, event => {
        if (event.target === area) handle();
      }, true);
    }
    // The key that commits an input method can arrive with isComposing
    // already false. Keep provisional text in this field until compositionend.
    on("compositionstart", () => {
      invalidatePicker();
      composing = area;
      show();
    });
    on("compositionend", () => {
      if (composing !== area) return;
      composing = null;
      show();
      prepare();
    });
    open.onclick = () => pick(index);
    return { get area() { return area; }, section, set, text, measure };
  });

  function hasText() { return fields.some(field => field.text().length); }
  function same() { return review && fields.every((field, i) => field.text() === review.pair[i]); }

  function show(key = "", failed = false) {
    message = key;
    error = failed;
    const valid = !fields.map(field => field.measure()).some(Boolean);
    const unchanged = same();
    const status = id("message");
    status.classList.toggle("sr", ["loaded", "cleared", "swapped", "ready"].includes(key));
    status.toggleAttribute("data-error", failed);
    status.textContent = key ? t[key] : "";
    id("restore").hidden = !review || !!unchanged;
    submit.querySelector("span").textContent = unchanged ? t.resume : t.compare;
    submit.title = t.compareKey;
    submit.disabled = !valid || !!composing;
    submit.hidden = !!pending;
    stop.hidden = !pending;
    for (const button of desk.querySelectorAll("button:not(#stop, #compare)")) {
      button.disabled = !!pending || !!composing;
    }
    for (const { area } of fields) area.readOnly = !!pending;
    desk.setAttribute("aria-busy", String(!!pending));
  }

  function localize(zh) {
    t = zh ? chinese : english;
    document.documentElement.lang = zh ? "zh-Hans" : "en";
    document.title = "OneclickAI · " + t.title;
    id("locale").textContent = zh ? "English" : "中文";
    id("locale").lang = zh ? "en" : "zh-Hans";
    for (const label of desk.querySelectorAll("[data-copy]")) label.textContent = t[label.dataset.copy];
    show(message, error);
  }

  function replace(pair, key, clear = false) {
    invalidatePicker();
    const focused = !clear && fields.find(field => field.area === document.activeElement);
    fields.forEach((field, i) => {
      if (clear || field.text() !== pair[i]) field.set(pair[i]);
    });
    show(key);
    if (focused) focused.area.focus({ preventScroll: true });
    prepare();
  }

  function wipe() {
    if (guide.open) guide.close();
    composing = null;
    expire();
    forget();
    if (pending) finish(pending);
    if (review) review.controller.abort();
    review = null;
    mount.replaceChildren();
    replace(["", ""], "", true);
    desk.inert = false;
  }

  function invalidatePicker() {
    if (picker) picker.remove();
    picker = null;
  }

  function begin(key) {
    invalidatePicker();
    const job = {};
    pending = job;
    show(key);
    stop.focus({ preventScroll: true });
    return job;
  }

  function finish(job, key, failed = false) {
    if (pending !== job) return false;
    clearTimeout(job.timer);
    if (failed && job.worker) expire();
    release(job);
    pending = null;
    show(key, failed);
    if (key) submit.focus({ preventScroll: true });
    return true;
  }

  // A stale OS dialog or a late arrayBuffer() must never replace a newer draft.
  function pick(index) {
    if (pending) return;
    invalidatePicker();
    const input = document.createElement("input");
    picker = input;
    input.type = "file";
    input.hidden = true;
    input.autocomplete = "off";
    input.oncancel = () => { if (picker === input) invalidatePicker(); };
    input.onchange = () => {
      if (picker !== input) return;
      const file = input.files[0];
      invalidatePicker();
      if (file) read(index, file);
    };
    desk.append(input);
    input.click();
  }

  async function read(index, file) {
    if (pending || composing || desk.inert) return;
    if (file.size > limit) return show("tooBig", true);
    const job = begin("reading");
    try {
      const data = await file.slice(0, limit + 1).arrayBuffer();
      if (pending !== job) return;
      if (data.byteLength > limit) return finish(job, "tooBig", true);
      if (data.byteLength !== file.size) return finish(job, "readError", true);
      let text;
      try {
        text = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(data);
      } catch {
        return finish(job, "utf8", true);
      }
      const field = fields[index];
      if (field.text() && field.text() !== text && !confirm(t.replaceFile[index])) {
        finish(job, "stopped");
        return;
      }
      field.set(text);
      finish(job);
      show("loaded");
      prepare();
      field.area.focus({ preventScroll: true });
    } catch {
      finish(job, "readError", true);
    }
  }

  function home(zh) {
    id("app").hidden = true;
    desk.inert = false;
    localize(zh);
    submit.focus();
  }

  function present(pair, result) {
    // Keep previous decisions until the replacement report passes all the
    // shared CLI span and task checks. A failed comparison remains retryable.
    const previous = Array.from(mount.childNodes);
    const controller = new AbortController();
    mount.replaceChildren(id("interface").content.cloneNode(true));
    try {
      const data = { original: pair[0], revision: pair[1], report: result.report, moves: result.moves };
      const ui = mountReview(data, {
        signal: controller.signal, chinese: t === chinese, back: home,
        makeEditor: api => mountFinalEditor(api, draftBuffer, zh => zh ? chinese : english, bindDraftInput)
      });
      if (review) review.controller.abort();
      review = { ui, controller, pair };
      desk.inert = true;
      id("back").focus();
      return true;
    } catch {
      controller.abort();
      mount.replaceChildren(...previous);
      localize(t === chinese);
      show("failure", true);
      submit.focus();
    }
  }

  function bundle() {
    const engine = id("engine");
    return { encoded: engine.content.textContent, byteLength: Number(engine.dataset.size) };
  }

  function connect(job) {
    // No user input goes into script, markup or a URL.
    const source = new Blob(["(", offlineEngine.toString(), ")(self)"], { type: "text/javascript" });
    job.url = URL.createObjectURL(source);
    job.worker = new Worker(job.url);
    if (compiled) {
      try {
        job.worker.postMessage(compiled);
        job.sentCode = true;
        return;
      } catch { expire(); }
    }
    job.worker.postMessage({ prepare: true, ...bundle() });
  }

  // Keep only immutable code. Never capture a job or a pair in the timer.
  function expire() {
    clearTimeout(expiry);
    compiled = null;
  }

  function remember(module) {
    if (document.hidden || !module) return;
    compiled = module;
    clearTimeout(expiry);
    expiry = setTimeout(expire, 60000);
  }

  function release(job) {
    if (job.worker) {
      job.worker.onmessage = job.worker.onmessageerror = job.worker.onerror = null;
      job.worker.terminate();
    }
    if (job.url) URL.revokeObjectURL(job.url);
  }

  function forget() {
    clearTimeout(timer);
    timer = null;
    if (idle) release(idle);
    idle = null;
  }

  // Decode and compile while the user prepares a draft. This worker has
  // no text. Retire it after a minute, when hidden or when the pair clears.
  function prepare() {
    if (!hasText() || same() || submit.disabled) return forget();
    if (timer || idle || document.hidden) return;
    timer = setTimeout(() => {
      timer = null;
      if (pending || desk.inert || document.hidden) return;
      try {
        const job = idle = {};
        connect(job);
        job.worker.onerror = event => {
          event.preventDefault();
          if (job === idle) forget();
        };
        timer = setTimeout(forget, 60000);
      } catch {
        forget();
      }
    }, 80);
  }

  function compare() {
    if (pending || composing || desk.inert) return;
    invalidatePicker();
    const issues = fields.map(field => field.measure());
    const invalid = issues.findIndex(Boolean);
    if (invalid >= 0 || !hasText()) {
      show(issues[invalid] || "empty", true);
      (fields[invalid] || fields[0]).area.focus();
      return;
    }
    if (same()) {
      desk.inert = true;
      review.ui.show(t === chinese);
      id("back").focus();
      return;
    }
    if (review && review.ui.hasChoices() && !confirm(t.newPair)) return;
    clearTimeout(timer);
    timer = null;
    const pair = fields.map(field => field.text());
    const job = begin("running");
    try {
      if (idle) {
        Object.assign(job, idle);
        idle = null;
      } else {
        connect(job);
      }
      const worker = job.worker;
      job.timer = setTimeout(() => finish(job, "timeout", true), 30000);
      const share = !compiled && !document.hidden;
      worker.onerror = event => {
        event.preventDefault();
        finish(job, "failure", true);
      };
      // The optional code message can fail to deserialize independently of
      // the report. Only tolerate it once, and only when we asked for it.
      worker.onmessageerror = share ? () => { worker.onmessageerror = worker.onerror; } : worker.onerror;
      worker.onmessage = ({ data }) => {
        if (pending !== job) return;
        if (data === "bundle" && job.sentCode) {
          job.sentCode = false;
          expire();
          try { worker.postMessage(bundle()); } catch { finish(job, "failure", true); }
          return;
        }
        if (share && data instanceof WebAssembly.Module) {
          worker.onmessageerror = worker.onerror;
          job.code = data;
          return;
        }
        if (!data) return finish(job, "failure", true);
        if (!finish(job)) return;
        if (present(pair, data)) remember(job.code ?? compiled);
        else expire();
      };
      const [left, right] = pair.map(value => encoder.encode(value));
      worker.postMessage({ left, right, share }, [left.buffer, right.buffer]);
    } catch {
      finish(job, "failure", true);
    }
  }

  id("help").hidden = typeof guide.showModal !== "function";
  id("help").onclick = () => {
    invalidatePicker();
    id("notices").open = false;
    guide.showModal();
    guide.querySelector(".instructions").scrollTop = 0;
  };
  id("notices").ontoggle = () => {
    const text = guide.querySelector("pre");
    if (!text.firstChild && id("notices").open) text.textContent = id("licenses").content.textContent;
  };
  id("done").onclick = () => guide.close();

  submit.onclick = compare;
  stop.onclick = () => { if (pending) finish(pending, "stopped"); };
  id("locale").onclick = () => localize(t !== chinese);
  id("example").onclick = () => {
    if (!hasText() || confirm(t.replace)) replace(example, "ready");
  };
  id("swap").onclick = () => replace([fields[1].text(), fields[0].text()], "swapped");
  id("clear").onclick = () => {
    if ((hasText() || review) && !confirm(t.erase)) return;
    wipe();
    show("cleared");
    fields[0].area.focus();
  };
  id("restore").onclick = () => {
    if (review && (!hasText() || confirm(t.returnToPair))) {
      replace(review.pair);
      submit.focus();
    }
  };
  document.addEventListener("keydown", event => {
    if (desk.inert || event.altKey || event.shiftKey) return;
    if (event.key.toLowerCase() === "s" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault();
      if (!pending && !event.repeat && !guide.open && !composing && !event.isComposing) show("saveHint");
      return;
    }
    if (event.repeat || guide.open || composing || event.isComposing) return;
    if (event.key === "Escape" && pending) {
      event.preventDefault();
      stop.click();
    } else if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault();
      compare();
    }
  });

  function highlight(index) {
    fields.forEach((field, i) => field.section.classList.toggle("drop", index === i));
  }
  for (const type of ["dragover", "drop"]) {
    document.addEventListener(type, event => {
      const data = event.dataTransfer;
      if (!data || !data.types.includes("Files")) return;
      event.preventDefault();
      if (desk.inert || pending || guide.open || composing) return;
      const index = fields.findIndex(field => field.section.contains(event.target));
      if (event.type === "dragover") {
        data.dropEffect = index < 0 ? "none" : "copy";
        highlight(index);
        return;
      }
      highlight(-1);
      if (index < 0 || data.files.length !== 1) return show("drop", true);
      read(index, data.files[0]);
    });
  }
  document.addEventListener("dragleave", event => { if (!event.relatedTarget) highlight(-1); });

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      forget();
      expire();
    }
  });
  window.addEventListener("pagehide", () => {
    wipe();
    localize(t === chinese);
  });
  localize(t === chinese);
  id("start").hidden = true;
})();
