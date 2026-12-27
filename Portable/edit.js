// The copy belongs to one in-memory comparison. Keep the same textarea on
// Back so the browser owns its undo stack, selection and input method.
function mountFinalEditor(api, draftBuffer, copy, bindDraftInput) {
  "use strict";
  const { app, signal, limit, bytes } = api;
  const id = key => document.getElementById(key);
  const fragment = id("editing").content.cloneNode(true);
  const edit = fragment.querySelector("#edit"), panel = fragment.querySelector("#finish");
  app.querySelector(".privacy").append(edit);
  app.after(panel);
  const save = id("save-edit"), reset = id("start-again"), language = id("edit-language");
  const receipt = id("edit-receipt"), note = id("edit-note"), resolve = id("resolve");
  const reference = id("reference"), buttons = id("sources").querySelectorAll("button");
  const english = {
    heading: "Edit final text", edit: "Edit final text", short: "Edit", resume: "Resume editing",
    compare: "Check edits", save: "Save edited copy", shortSave: "Save", selections: "Save selections",
    back: "← Back to review", local: "Edits stay in this tab. Save a copy before closing.",
    reference: "Reference draft", original: "Original", revision: "Revision", preview: "Preview",
    readOnly: "Read only", label: "Edited copy", reset: "Start over",
    different: "Your choices changed. The earlier edit is read only. Save it separately or restore its choices to keep writing.",
    earlier: "Save earlier edit", previous: "Earlier edit",
    explain: "This earlier edit leaves out your new choices. Both versions will stay in this tab.",
    downloadEarlier: "Download the earlier edit as oneclick-edited.txt?",
    cancelled: "Download cancelled. Your edit is still here.",
    restore: "Restore earlier choices", discard: "Use current preview",
    replace: "Discard your hand edits and start again from the current preview?",
    separate: "Hand edits are separate.",
    exclusion: "This download will leave out your hand edits. Open the editor to save them.",
    size: "Over 128 KiB. You can save the whole copy. Split it before comparing again.",
    caution: "The starting text had task warnings. Check for repeated or missing tasks.",
    empty: "The edited copy is empty.", confirm: "Download the edited copy?",
    saved: "Download requested.", failed: "Couldn’t start the download."
  };
  const chinese = {
    heading: "微调定稿", edit: "微调定稿", short: "微调", resume: "继续微调",
    compare: "核对手动修改", save: "保存微调稿", shortSave: "保存", selections: "保存勾选结果",
    back: "← 返回审阅", local: "手动修改只在此标签页中保留，请在关闭前保存副本。",
    reference: "参考稿", original: "原稿", revision: "修订稿", preview: "当前预览",
    readOnly: "只读", label: "微调稿", reset: "重新开始",
    different: "勾选已改变，之前的微调稿暂时只读。可单独保存微调稿，或恢复之前的勾选接着写。",
    earlier: "另存微调稿", previous: "之前的微调稿",
    explain: "之前的微调稿不含新勾选的改动。两版内容都会留在此标签页中。",
    downloadEarlier: "将之前的微调稿下载为 oneclick-edited.txt 吗？",
    cancelled: "已取消下载，微调稿仍在。",
    restore: "恢复之前的勾选", discard: "使用当前预览",
    replace: "放弃手动修改，按当前预览重新开始？",
    separate: "手动修改请在微调页保存。",
    exclusion: "此次下载不含手动修改。如需保存手动修改，请回到微调界面。",
    size: "超过 128 KiB。可完整保存，再次对比时请分段。",
    caution: "微调前的定稿有调序提醒，请核对是否仍有重复或遗漏。",
    empty: "微调稿为空。", confirm: "下载微调稿吗？",
    saved: "已请求下载。", failed: "无法启动下载。"
  };

  let t, ui, area = id("manuscript"), buffer = null, decisions = [];
  let source = "original", view, referenceBytes = 0, composing = false;
  let initialWarnings = false;

  // Warn when someone types in the final copy, even after leaving the editor.
  // A download request is the last event available to a local document.
  let watching = false;
  function warnBeforeClose(event) {
    event.preventDefault();
    event.returnValue = true;
  }
  function setCloseWarning(needed) {
    if (needed === watching || (needed && signal.aborted)) return;
    watching = needed;
    if (needed) window.addEventListener("beforeunload", warnBeforeClose);
    else window.removeEventListener("beforeunload", warnBeforeClose);
  }
  signal.addEventListener("abort", () => setCloseWarning(false), { once: true });

  function hasEdit() { return !!buffer && area.value !== buffer.display; }
  function changed() { return api.choices().some((choice, i) => choice !== decisions[i]); }

  // Never call this with the user's changed text without asking first.
  // Replace a discarded control so Undo can't resurrect an earlier draft.
  function start() {
    setCloseWarning(false);
    decisions = api.choices();
    // Later choices can introduce or resolve warnings in a different copy.
    initialWarnings = api.hasWarnings();
    buffer = draftBuffer(api.preview());
    const fresh = area.cloneNode(false);
    fresh.value = buffer.display;
    replaceArea(area, fresh);
    area.setSelectionRange(0, 0);
    composing = false;
  }
  const replaceArea = bindDraftInput(panel, fresh => { area = fresh; }, () => {
    measure();
    setCloseWarning(hasEdit());
  });
  // Keep listening when a reset replaces this textarea.
  for (const type of ["compositionstart", "compositionend"]) {
    panel.addEventListener(type, event => {
      if (event.target !== area) return;
      composing = type === "compositionstart";
      measure();
    }, true);
  }

  function measure() {
    receipt.textContent = "";
    const raw = buffer.text(area.value);
    const invalid = !isDraftWellFormed(raw);
    const n = invalid ? -1 : bytes(raw);
    id("edit-bytes").textContent = invalid ? ui.incomplete : ui.bytes(n);
    id("edit-bytes").parentElement.toggleAttribute("data-error", invalid);
    id("edit-ending").textContent = ui[buffer.notice(area.value)] || "";
    note.textContent = n > limit ? t.size : "";
    note.hidden = !note.textContent;
    area.setAttribute("aria-invalid", String(invalid));
    sizeDraftText(area, area.value, composing);
    save.disabled = invalid || composing;
    reset.disabled = composing || !hasEdit();
  }

  function read(key) {
    source = key;
    const raw = key === "preview" ? api.preview() : api[key];
    for (const button of buttons) button.setAttribute("aria-pressed", button.dataset.source === key);
    referenceBytes = bytes(raw);
    nameReference();
    reference.classList.toggle("lengthy", raw.length >= 2048);
    reference.replaceChildren(api.draftText(raw));
    reference.scrollTop = reference.scrollLeft = 0;
  }

  function nameReference() {
    reference.setAttribute("aria-label", t[source] + " · " + t.readOnly);
    id("ref-bytes").textContent = ui.bytes(referenceBytes);
  }

  function localize(zh) {
    t = zh ? chinese : english;
    ui = copy(zh);
    document.documentElement.lang = zh ? "zh-Hans" : "en";
    document.title = "OneclickAI · " + t.heading;
    language.textContent = zh ? "English" : "中文";
    language.lang = zh ? "en" : "zh-Hans";
    for (const node of panel.querySelectorAll("[data-edit]")) node.textContent = t[node.dataset.edit];
    nameReference();
    const label = area.readOnly ? t.earlier : t.save;
    if (area.readOnly) {
      id("edit-heading").textContent = t.previous;
      save.querySelector(".wide").textContent = label;
      save.setAttribute("aria-describedby", "different");
    } else {
      save.removeAttribute("aria-describedby");
    }
    save.setAttribute("aria-label", label);
    save.title = label + " (⌘S / Ctrl+S)";
    measure();
  }

  function enter() {
    const blocked = hasEdit() && changed();
    resolve.hidden = !blocked;
    area.readOnly = blocked;
    if (blocked) area.setAttribute("aria-describedby", "different edit-bytes edit-ending edit-note");
    else area.setAttribute("aria-describedby", "edit-bytes edit-ending edit-note");
    reset.hidden = blocked;
    const zh = t === chinese;
    app.hidden = true;
    panel.inert = false;
    localize(zh);
    read(blocked ? "preview" : source);
    (blocked ? id("restore-decisions") : area).focus();
  }

  edit.onclick = () => {
    if (!buffer || (!hasEdit() && changed())) {
      start();
      source = view === "revision" ? "revision" : "original";
    }
    enter();
  };
  id("return-review").onclick = () => {
    if (composing) return;
    panel.inert = true;
    api.show(t === chinese);
    edit.focus();
  };
  for (const button of buttons) button.onclick = () => read(button.dataset.source);
  language.onclick = () => localize(t !== chinese);
  id("restore-decisions").onclick = () => {
    api.restore(decisions.slice());
    enter();
  };
  id("discard-edit").onclick = reset.onclick = () => {
    if (composing || !confirm(t.replace)) return;
    start();
    enter();
  };
  save.onclick = () => {
    if (panel.inert || composing) return;
    measure();
    if (save.disabled) return;
    const value = buffer.text(area.value);
    const notes = area.readOnly ? [t.explain] : [];
    if (!value) notes.push(t.empty);
    if (!note.hidden) notes.push(t.size);
    if (initialWarnings) notes.push(t.caution);
    const question = area.readOnly ? t.downloadEarlier : t.confirm;
    if (notes.length && !confirm([...notes, question].join("\n\n"))) {
      receipt.removeAttribute("data-error");
      receipt.textContent = t.cancelled;
      return;
    }
    const ok = api.download(value, "oneclick-edited.txt");
    if (ok) setCloseWarning(false);
    receipt.textContent = ok ? t.saved : t.failed;
    receipt.toggleAttribute("data-error", !ok);
  };
  document.addEventListener("keydown", event => {
    if (panel.inert || event.defaultPrevented || event.altKey || event.shiftKey) return;
    if (event.key.toLowerCase() === "s" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault();
      if (!event.repeat && !event.isComposing && !composing) save.click();
    } else if (event.key === "Escape" && !event.metaKey && !event.ctrlKey &&
               !event.repeat && !event.isComposing && !composing) {
      event.preventDefault();
      id("return-review").click();
    }
  }, { signal });

  function update(zh, active) {
    // Restoring choices redraws the hidden review in its previous language.
    // Its controls refresh when we return to it.
    if (!panel.inert) return;
    t = zh ? chinese : english;
    view = active;
    const edited = hasEdit();
    const action = !edited ? t.edit : changed() ? t.compare : t.resume;
    edit.querySelector(".wide").textContent = action;
    edit.querySelector(".compact").textContent = edited ? action : t.short;
    edit.setAttribute("aria-label", action);
    // Keep the two save destinations distinct, even after restoring choices.
    if (edited) {
      app.querySelector('[data-label="privacy"]').textContent = t.separate;
      const selections = id("save");
      selections.querySelector(".wide").textContent = t.selections;
      selections.setAttribute("aria-label", t.selections);
      selections.title = t.selections + " (⌘S / Ctrl+S)";
    }
  }
  return { hasEdit, update, exclusion: () => t.exclusion };
}
