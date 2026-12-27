// Embedded in the standalone executable. Scripts/check_cli.py verifies the CSP hash.
extension ReviewPage {
    static let controller = #"""
        function mountReview(data, options) {
          "use strict";
          const byId = id => document.getElementById(id);
          const app = byId("app");
          const { signal, back } = options;
          const paper = byId("paper");
          const list = byId("list");
          const english = {
            title: "Draft review", privacy: "This file contains both drafts. Keep it private.",
            save: "Save final text", shortSave: "Save", undo: "Undo", redo: "Redo",
            changes: "Changes", filter: "Show changes", all: "All", flagged: "Flagged",
            accept: "Accept all", reject: "Reject all", acceptFlagged: "Accept flagged",
            keep: "Keep flagged originals", show: "Select a draft",
            final: "Final text", original: "Original", revision: "Revision", reader: "Draft preview",
            applied: (used, total) => used + " of " + total + " applied",
            line: n => "Line " + n, change: n => "Change " + n,
            empty: "Empty", blank: "No text in this draft.",
            spaces: "Spaces", tabs: "Tabs", nbsp: "Nonbreaking spaces", absent: "No text",
            points: n => n + " code points",
            proposal: "From revision", kept: "Kept original", use: "Use revision",
            number: "Number", link: "Link", locate: "Locate in preview",
            find: "Show in list", focus: "Press Enter to focus the current change.",
            same: "The two drafts are identical.",
            split: "Over 128 KiB. Save the full text, then split it before comparing again.",
            grouped: "Some changes are grouped. Check the full text before saving.",
            clear: "No task warnings", related: n => "Paired with Line " + n,
            duplicate: "Task repeated", missing: "Task missing", next: "Next task",
            conflicts: n => n === 1 ? "Check 1 moved task" : "Check " + n + " moved tasks",
            caution: "Some tasks appear twice or are missing. Check the final text.",
            reference: "You are viewing a reference draft.",
            confirm: "Download the final text with your current choices?",
            saved: "Requested download of the final text.", failed: "Could not start the download."
          };
          const chinese = {
            title: "草稿审阅", privacy: "文件含两份完整草稿，请妥善保管。",
            save: "保存定稿", shortSave: "保存", undo: "撤销", redo: "重做",
            changes: "改动", filter: "筛选改动", all: "全部", flagged: "提醒",
            accept: "采用全部", reject: "保留全部原文", acceptFlagged: "提醒处采用修订",
            keep: "提醒处保留原文", show: "选择预览稿件",
            final: "定稿", original: "原文", revision: "修订稿", reader: "草稿预览",
            applied: (used, total) => "已采用 " + used + " / " + total + " 处",
            line: n => "第 " + n + " 行", change: n => "改动 " + n,
            empty: "空", blank: "此稿件内容为空。",
            spaces: "空格", tabs: "制表符", nbsp: "不换行空格", absent: "无内容",
            points: n => n + " 个码位",
            proposal: "采用修订", kept: "保留原文", use: "采用修订",
            number: "数字", link: "链接", locate: "在预览中定位",
            find: "定位改动", focus: "按回车键聚焦当前改动。",
            same: "两份草稿完全相同。", grouped: "部分改动已合并，保存前请核对全文。",
            split: "超过 128 KiB。可完整保存，再次对比时请分段。",
            clear: "暂无调序提醒", related: n => "关联第 " + n + " 行",
            duplicate: "任务重复", missing: "任务缺失", next: "下一项",
            conflicts: n => "请核对 " + n + " 项调序任务",
            caution: "有任务重复或缺失，请核对定稿。", reference: "当前显示的是参考稿。",
            confirm: "仍要按当前勾选下载定稿吗？",
            saved: "已请求下载定稿。", failed: "无法启动下载。"
          };
          let t = (options.chinese ?? /^zh\b/i.test(navigator.language)) ? chinese : english;

          // Swift NSRange and JavaScript strings both index UTF-16 code units.
          // Check the unchanged gaps as well as the lengths before enabling Save.
          function readReview() {
            const { original, revision, report, moves } = data;
            const { edits, grouped, flagged, unit } = report;
            function require(ok) { if (!ok) throw new Error("Invalid review"); }
            require(typeof original === "string" && typeof revision === "string" && unit === "utf16");
            require(Array.isArray(edits) && edits.length <= 256 && typeof grouped === "boolean");
            function valid(text, n) {
              return Number.isSafeInteger(n) && n >= 0 && n <= text.length &&
                !(text.charCodeAt(n) >= 0xdc00 && text.charCodeAt(n) <= 0xdfff) &&
                !(text.charCodeAt(n) === 10 && text.charCodeAt(n - 1) === 13);
            }
            function end(text, span) {
              require(valid(text, span.offset) && Number.isSafeInteger(span.length) && span.length >= 0);
              const next = span.offset + span.length;
              require(valid(text, next));
              return next;
            }
            let x = 0, y = 0;
            const changes = edits.map((edit, id) => {
              const { original: a, revision: b, line, flags } = edit;
              const first = end(original, a), second = end(revision, b);
              require(x <= a.offset && y <= b.offset && Number.isSafeInteger(line) && line > 0);
              require((a.length || b.length) && Array.isArray(flags) && flags.length <= 2);
              require(flags.every(f => f === "number" || f === "link") && new Set(flags).size === flags.length);
              const gap = original.slice(x, a.offset);
              require(gap === revision.slice(y, b.offset));
              x = first;
              y = second;
              return { id, gap, line, flags, from: original.slice(a.offset, x), to: revision.slice(b.offset, y) };
            });
            require(original.slice(x) === revision.slice(y));
            require(changes.filter(change => change.flags.length).length === flagged);
            require(Array.isArray(moves) && moves.length <= edits.length);
            // A verified move forms a complete cycle of ordinary tasks or
            // of tasks sharing a number flag. No link can belong to one.
            const destinations = new Set();
            for (const pair of moves) {
              require(Array.isArray(pair) && pair.length === 2 && !grouped);
              const [a, b] = pair;
              require(Number.isInteger(a) && Number.isInteger(b) && a !== b && changes[a] && changes[b]);
              require(changes[a].destination === undefined && !destinations.has(b));
              require(!changes[a].flags.includes("link") && changes[a].flags[0] === changes[b].flags[0]);
              changes[a].destination = b;
              destinations.add(b);
            }
            for (const [a] of moves) require(destinations.has(a));
            return { changes, tail: original.slice(x), grouped, flagged, moves };
          }

          // pre-wrap handles CRLF and LF, but engines differ on other Swift
          // line breaks. Probe just the fixed control characters when needed.
          const unusual = /\r(?!\n)|[\v\f\u0085\u2028\u2029]/;
          function textRuns() {
            const words = /[^ \t\r\n\v\f\u0085\u2028\u2029]+/g;
            if (!unusual.test(data.original) && !unusual.test(data.revision)) return words;
            const controls = [..."\r\v\f\u0085\u2028\u2029"];
            const probe = document.createElement("span");
            probe.className = "line-probe";
            probe.setAttribute("aria-hidden", "true");
            probe.textContent = "M" + controls.join("M") + "M";
            document.body.append(probe);
            const range = document.createRange();
            const top = offset => {
              range.setStart(probe.firstChild, offset);
              range.setEnd(probe.firstChild, offset + 1);
              return range.getBoundingClientRect().top;
            };
            const missing = controls.filter((_, i) => top(2 * i) === top(2 * i + 2));
            probe.remove();
            if (!missing.length) return words;
            const pattern = missing.map(c => c === "\r" ? "\r(?!\n)" : c).join("|");
            return new RegExp("((?:" + pattern + ")+)|" + words.source, "g");
          }
          const review = readReview();
          const tokens = textRuns();

          // WebKit can mismeasure a very long unbroken word. Add only optional break
          // opportunities at grapheme boundaries. Neither textContent nor the file changes.
          const segmenter = typeof Intl.Segmenter === "function" ? new Intl.Segmenter() : null;
          function draftText(value) {
            const width = 1024;
            // Keep every character and generate just the visual line breaks.
            if ((!segmenter || value.length <= width) && !unusual.test(value)) {
              return document.createTextNode(value);
            }
            const fragment = document.createDocumentFragment();
            let start = 0;
            for (const match of value.matchAll(tokens)) {
              const run = match[0];
              if (match[1]) {
                const node = document.createElement("span");
                node.textContent = run;
                node.dataset.lines = "\n".repeat(run.length);
                if (start < match.index) fragment.append(value.slice(start, match.index));
                fragment.append(node);
                start = match.index + run.length;
                continue;
              }
              if (!segmenter || run.length <= width) continue;
              const pieces = segmenter.segment(run);
              let next = width - 1;
              while (next < run.length) {
                const cluster = pieces.containing(next);
                const end = cluster.index + cluster.segment.length;
                if (end === run.length) break;
                const cut = match.index + end;
                fragment.append(value.slice(start, cut), document.createElement("wbr"));
                start = cut;
                next = end + width - 1;
              }
            }
            if (start < value.length) fragment.append(value.slice(start));
            return fragment;
          }

          // Label invisible characters in the list only. Keep the text and download verbatim.
          function excerpts(from, to) {
            const a = Array.from(from), b = Array.from(to);
            let first = 0;
            while (first < a.length && a[first] === b[first]) first++;
            const code = ch => "U+" + ch.codePointAt(0).toString(16).toUpperCase().padStart(4, "0");
            const token = ch => " " + code(ch) + " ";
            const width = 36, context = 9;
            function excerpt(chars, size = width) {
              // Describe a whole run before truncation. Two different counts would
              // otherwise both show 36 identical dots or line-break marks.
              const [head] = chars;
              if (chars.length > 3 && /^[\s\p{Cc}\p{Default_Ignorable_Code_Point}]$/u.test(head) &&
                  chars.every(ch => ch === head)) {
                const name = { " ": t.spaces, "\t": t.tabs, "\u00a0": t.nbsp, "\n": "LF", "\r": "CR" }[head];
                return (name || code(head)) + " × " + chars.length;
              }
              if (chars.length >= 8 && chars.length % 2 === 0 &&
                  chars.every((ch, i) => ch === (i % 2 ? "\n" : "\r"))) return "CRLF × " + chars.length / 2;
              const start = Math.max(0, Math.min(first - context, chars.length - size));
              const end = start + size;
              const raw = chars.slice(start, end).join("");
              // Keep word boundaries for wrapping. Mark edge and repeated spaces.
              const text = raw.replace(/ {2,}|^ | $/g, run => "·".repeat(run.length))
                .replace(/\r/g, "␍").replace(/\n/g, "↵").replace(/\t/g, "⇥")
                .replace(/[\u0000-\u001f\u007f-\u009f\u00ad\u034f\u061c\u180e\u200b\u200e\u200f\u2028-\u202e\u2060-\u206f\ufeff]|\s/g,
                  ch => ch === " " ? ch : token(ch));
              return (start ? "…" : "") + text + (end < chars.length ? "…" : "");
            }
            // Preserve joiners in emoji and scripts unless the joiners themselves
            // are the only visible distinction or a label would be blank.
            const hidden = /\p{Default_Ignorable_Code_Point}/gu;
            const pair = [excerpt(a), excerpt(b)];
            const compact = label => label.trim().replace(/ +/g, " ");
            const plain = pair.map(label => compact(label.replace(hidden, "")).normalize());
            for (let i = 0; i < 2; i++) {
              if (!plain[i] || plain[0] === plain[1]) pair[i] = pair[i].replace(hidden, token);
              pair[i] = compact(pair[i]);
            }
            // An invisible insertion can push an unrelated letter past the cut.
            // Align the surrounding text and name the added scalars separately
            // to preserve shaping. A subdivision flag uses six tag characters.
            const extra = Math.abs(a.length - b.length);
            if (extra && extra <= 6 && Math.max(a.length, b.length) > width && plain[0] !== plain[1]) {
              const side = a.length > b.length ? 0 : 1;
              const longer = side ? b : a, shorter = side ? a : b;
              const added = longer.slice(first, first + extra);
              if (pair[side].includes(added[0]) &&
                  added.every(ch => /[\p{Join_Control}\p{Variation_Selector}\u{E0020}-\u{E007F}]/u.test(ch)) &&
                  shorter.every((ch, j) => j < first || ch === longer[j + extra])) {
                // Leave room for the code without giving each side a different cut.
                const sample = compact(excerpt(shorter, context * 2));
                if (sample.replace(hidden, "").replace(/[… ]/g, "")) {
                  pair[1 - side] = sample;
                  pair[side] = compact(excerpt(longer, context * 2 + extra)) + " · " + added.map(code).join(" ");
                }
              }
            }
            // A literal "Empty" or "空" can be the new text in a previously empty draft.
            if (!from || !to) {
              const i = from ? 0 : 1;
              pair[1 - i] = plain[i] === t.empty ? t.absent : t.empty;
            } else if (from !== to && pair[0].normalize() === pair[1].normalize()) {
              if (first === a.length || first === b.length) return [t.points(a.length), t.points(b.length)];
              // For canonically equivalent spellings or a literal whitespace symbol,
              // show the first differing scalar instead of two identical-looking labels.
              return [code(a[first]), code(b[first])];
            }
            return pair;
          }

          function run({ changes, tail, grouped, flagged, moves }) {
            const total = changes.length;
            paper.classList.toggle("lengthy", Math.max(data.original.length, data.revision.length) >= 8192);
            const past = [], future = [];
            const go = byId("go-choice");
            const flaggedChanges = changes.filter(change => change.flags.length);
            let accepted = changes.map(() => true);
            let view = "final", current = 0, filtered = false, conflicts = [];

            // A mix can exceed both inputs. Count each edited slice once
            // without rebuilding the final text on every checkbox change.
            const limit = 128 * 1024;
            const encoder = new TextEncoder();
            const bytes = text => encoder.encode(text).length;
            const base = bytes(data.original);
            const deltas = changes.map(({ from, to }) => bytes(to) - bytes(from));
            for (const change of changes) {
              const { id, from, to } = change;
              const row = byId("item").content.firstElementChild.cloneNode(true);
              const checkbox = row.querySelector("input");
              const locate = row.querySelector(".locate");
              const conflict = row.querySelector(".conflict");
              const mark = document.createElement("mark");
              Object.assign(change, { row, checkbox, locate, conflict, mark });
              indicate(change, id === current);
              row.querySelector(".flag").toggleAttribute("hidden", !change.flags.length);
              row.querySelector(".from").classList.toggle("empty", !from);
              row.querySelector(".to").classList.toggle("empty", !to);
              checkbox.addEventListener("change", () => {
                const next = accepted.slice();
                next[id] = checkbox.checked;
                choose(next);
              });
              locate.addEventListener("click", () => {
                reveal(id);
                mark.scrollIntoView({ block: "nearest" });
              });
              conflict.addEventListener("click", () => jump(change.destination));
              list.append(row);
              paper.append(draftText(change.gap), mark);
            }
            paper.append(draftText(tail));
            byId("total").textContent = total;
            byId("same").hidden = !!total;
            byId("grouped").hidden = !grouped;
            if (grouped) list.setAttribute("aria-describedby", "grouped");
            byId("tools").hidden = list.hidden = !total;
            byId("flagged").disabled = byId("keep").disabled = !flagged;
            app.querySelector(".key").hidden = !total;

            // Keep the first decision in place when the warning row appears.
            if (moves.length) {
              const note = document.createElement("p");
              note.id = "moveNote";
              note.dataset.label = "clear";
              note.setAttribute("aria-hidden", "true");
              byId("warning").before(note);
              // Show the other position even while both edits agree. Sharing
              // a row with the warning reduces movement during repeat clicks.
              for (const [a] of moves) {
                const related = document.createElement("span");
                related.className = "related";
                changes[a].related = related;
                changes[a].conflict.before(related);
              }
            }

            // The portable edition can revisit the two inputs in the same tab.
            // A CLI file is already the review of one fixed pair of drafts.
            if (back) {
              const button = document.createElement("button");
              button.id = "back";
              button.onclick = () => back(t === chinese);
              app.querySelector(".privacy").prepend(button);
              english.privacy = "This comparison stays on your device.";
              chinese.privacy = "本次对比在本机完成。";
            }

            // A fixed CLI report has no editor. The local comparison page
            // edits a copy and can restore the choices it came from in one step.
            const editor = options.makeEditor?.({
              app, signal, original: data.original, revision: data.revision, draftText,
              choices: () => accepted.slice(), preview: finalText, restore: choose, show,
              hasWarnings: () => conflicts.length > 0, download, bytes, limit
            });

            function localize() {
              const zh = t === chinese;
              document.documentElement.lang = zh ? "zh-Hans" : "en";
              document.title = "OneclickAI · " + t.title;
              if (back) byId("back").textContent = zh ? "← 返回草稿" : "← Back to drafts";
              byId("language").textContent = zh ? "English" : "中文";
              byId("language").lang = zh ? "en" : "zh-Hans";
              for (const node of app.querySelectorAll("[data-label]")) node.textContent = t[node.dataset.label];
              for (const node of app.querySelectorAll("[data-name]")) {
                node.setAttribute("aria-label", t[node.dataset.name]);
                if (node.tagName === "BUTTON") node.title = t[node.dataset.name];
              }
              byId("save").title = t.save + " (⌘S / Ctrl+S)";
              byId("all").textContent = t.all + " " + total;
              byId("flagged").querySelector("span").textContent = t.flagged + " " + flagged;
              paper.dataset.empty = t.blank;
              if (total) {
                paper.setAttribute("aria-keyshortcuts", "Enter");
                paper.setAttribute("aria-description", t.focus);
              }
              // Two edits on one line can have identical excerpts. Number that
              // line's edits in draft order so filters never renumber a choice.
              const seen = new Set(), numbered = new Set();
              const labels = changes.map(({ from, to, line }) => {
                const pair = excerpts(from, to);
                const key = [line, ...pair].join(", ").replace(/\p{Default_Ignorable_Code_Point}/gu, "").normalize();
                if (seen.has(key)) numbered.add(line);
                seen.add(key);
                return pair;
              });
              for (const { id, line, row, locate, flags, mark } of changes) {
                const [oldText, newText] = labels[id];
                const title = t.line(line) + (numbered.has(line) ? " · " + t.change(id + 1) : "");
                mark.title = t.find + " · " + title;
                row.querySelector(".line").textContent = title;
                row.querySelector(".from").textContent = oldText;
                row.querySelector(".to").textContent = newText;
                const words = [title, oldText, newText, ...flags.map(key => t[key])];
                locate.setAttribute("aria-label", [t.locate, ...words].join(", "));
                locate.title = [t.locate, ...flags.map(key => t[key])].join(" · ");
                row.querySelector(".sr").textContent = [t.use, ...words].join(", ");
              }
              if (total) go.title = changes[current].mark.title;
              for (const [a, b] of moves) {
                changes[a].related.textContent = t.related(changes[b].line);
              }
              draw();
            }

            function indicate({ row, locate, mark }, active) {
              locate.setAttribute("aria-current", active);
              row.classList.toggle("current", active);
              mark.classList.toggle("current", active);
            }
            // A filtered list offers decisions for the visible flags only.
            // Keep focus on a bulk control after its action becomes a no-op.
            function updateBulk() {
              const accept = byId("accept"), reject = byId("reject");
              const label = filtered ? t.acceptFlagged : t.accept;
              if (accept.textContent !== label) accept.textContent = label;
              const selected = change => accepted[change.id];
              accept.setAttribute("aria-disabled", (filtered ? flaggedChanges : changes).every(selected));
              reject.hidden = filtered;
              reject.setAttribute("aria-disabled", !accepted.some(Boolean));
              byId("keep").setAttribute("aria-disabled", !flaggedChanges.some(selected));
            }
            function filter(onlyFlagged) {
              filtered = onlyFlagged;
              updateBulk();
              byId("all").setAttribute("aria-pressed", !filtered);
              byId("flagged").setAttribute("aria-pressed", filtered);
              for (const { row, flags } of changes) {
                if (!flags.length) row.hidden = filtered;
              }
            }
            function draw() {
              updateBulk();
              byId("receipt").textContent = "";
              byId("undo").setAttribute("aria-disabled", !past.length);
              byId("redo").setAttribute("aria-disabled", !future.length);
              for (const button of app.querySelectorAll("[data-view]")) {
                button.setAttribute("aria-pressed", button.dataset.view === view);
              }
              paper.setAttribute("aria-label", t[view]);
              const split = view === "final" &&
                deltas.reduce((n, delta, i) => accepted[i] ? n + delta : n, base) > limit;
              byId("reopen").hidden = !split;
              if (split) paper.setAttribute("aria-describedby", "reopen");
              else paper.removeAttribute("aria-describedby");
              const count = t.applied(accepted.filter(Boolean).length, total);
              for (const node of app.querySelectorAll(".applied")) node.textContent = count;
              // A CR at the end of a selection or gap can meet an LF in the
              // next nonempty slice. Count that pair once, even after undo.
              let nextLF = tail.startsWith("\n");
              function align(value, mark, inside) {
                if (!value) return;
                if (value.endsWith("\r")) {
                  const node = inside ? mark.lastChild : mark.previousSibling;
                  if (node.dataset?.lines !== undefined) {
                    const count = node.textContent.length - Number(nextLF);
                    if (node.dataset.lines.length !== count) node.dataset.lines = "\n".repeat(count);
                  }
                }
                nextLF = value.startsWith("\n");
              }
              for (let i = changes.length - 1; i >= 0; i--) {
                const change = changes[i];
                const { id, row, checkbox, mark, from, to } = change;
                row.classList.toggle("accepted", accepted[id]);
                if (checkbox.checked !== accepted[id]) checkbox.checked = accepted[id];
                const proposal = view === "final" ? accepted[id] : view === "revision";
                const selected = proposal ? to : from;
                if (change.proposal !== proposal) {
                  change.proposal = proposal;
                  mark.replaceChildren(draftText(selected));
                  // Cloning the decoration on thousands of lines can make a single edit stall.
                  mark.classList.toggle("long", selected.length >= 4096);
                  mark.classList.toggle("boundary", !selected ||
                    /^[\p{Default_Ignorable_Code_Point}\r\n\v\f\u0085\u2028\u2029]+$/u.test(selected));
                  mark.classList.toggle("proposal", proposal);
                  mark.classList.toggle("kept", !proposal);
                }
                align(selected, mark, true);
                align(change.gap, mark, false);
              }
              // The two IDs belong to one task. A mixed decision can omit it or include it twice.
              conflicts = [];
              for (const move of moves) {
                const [a, b] = move;
                const { checkbox, conflict: link } = changes[a];
                const resolved = accepted[a] === accepted[b];
                if (link.hidden !== resolved) {
                  // Next task and arrow keys focus the checkbox. A directly
                  // referenced warning can still be read after it is hidden.
                  link.hidden = resolved;
                  changes[a].related.hidden = !resolved;
                  if (resolved) checkbox.removeAttribute("aria-describedby");
                  else {
                    link.id = "task-conflict-" + a;
                    checkbox.setAttribute("aria-describedby", link.id);
                  }
                }
                if (resolved) continue;
                conflicts.push(move);
                const message = (accepted[a] ? t.missing : t.duplicate) + " → " + t.line(changes[b].line);
                if (link.textContent !== message) link.textContent = message;
              }
              byId("warning").hidden = conflicts.length === 0;
              if (moves.length) byId("moveNote").hidden = conflicts.length > 0;
              byId("count").textContent = t.conflicts(conflicts.length);
              byId("status").textContent = [t[view], count, conflicts.length ? t.conflicts(conflicts.length) : "", split ? t.split : ""]
                .filter(Boolean).join(" · ");
              editor?.update(t === chinese, view);
              app.querySelector(".key .proposal").hidden = view === "original";
              app.querySelector(".key .kept").hidden = view === "revision";
              app.querySelector(".key .kept").textContent = view === "original" ? t.original : t.kept;
            }

            // Scroll within the two panels. On short displays moving the page to the
            // preview after a checkbox click would take the next decision off screen.
            function showItem(item, panel) {
              const area = panel.getBoundingClientRect();
              const rect = item.getBoundingClientRect();
              if (rect.top < area.top || rect.height > area.height) panel.scrollTop += rect.top - area.top;
              else if (rect.bottom > area.bottom) panel.scrollTop += rect.bottom - area.bottom;
            }
            // Moving between edits changes only two rows. Keep the preview and its
            // live status intact so arrow keys never re-announce every decision.
            function locateRow(id) {
              if (filtered && !changes[id].flags.length) filter(false);
              if (id !== current) {
                indicate(changes[current], false);
                current = id;
                indicate(changes[current], true);
                go.title = changes[current].mark.title;
              }
              showItem(changes[id].row, list);
            }
            function reveal(id, focus = false, before = null) {
              locateRow(id);
              const { row, mark, checkbox } = changes[id];
              showItem(mark, paper);
              if (focus) checkbox.focus();
              // A new warning can move the decision off screen. Some browsers
              // update the focused element without moving the outer viewport.
              if (checkbox === document.activeElement) {
                let box = checkbox.getBoundingClientRect();
                // Keep a repeated click on the same decision as a warning appears or disappears.
                if (before && before.top >= 0 && before.bottom <= innerHeight) {
                  const top = Math.max(6, Math.min(before.top, innerHeight - box.height - 6));
                  const delta = Math.round(box.top) - Math.round(top);
                  if (delta && moves.length && list.scrollHeight > list.clientHeight) {
                    // Use available room inside the list without hiding any part of this row.
                    const start = list.getBoundingClientRect().top + list.clientTop;
                    const bounds = row.getBoundingClientRect();
                    const up = Math.max(0, Math.floor(bounds.top - start));
                    const down = Math.max(0, Math.floor(start + list.clientHeight - bounds.bottom));
                    list.scrollTop += Math.max(-down, Math.min(up, delta));
                    box = checkbox.getBoundingClientRect();
                  }
                  window.scrollBy(0, Math.round(box.top) - Math.round(top));
                } else if (box.top < 0 || box.bottom > innerHeight) {
                  window.scrollBy(0, box.top < 0 ? box.top - 6 : box.bottom - innerHeight + 6);
                }
              }
            }
            function jump(id) {
              reveal(id, true);
            }
            function apply(next, id, focus = false) {
              const nextHadFocus = document.activeElement === byId("next");
              const checkbox = changes[id].checkbox;
              const before = checkbox === document.activeElement ? checkbox.getBoundingClientRect() : null;
              accepted = next;
              view = "final";
              draw();
              // Undo or Redo can remove the focused Next task button.
              reveal(id, focus || (nextHadFocus && !conflicts.length), before);
            }
            function choose(next) {
              const changed = ({ id }) => next[id] !== accepted[id];
              const edit = (filtered && flaggedChanges.find(changed)) || changes.find(changed);
              if (!edit) return;
              const target = edit.id;
              if (past.length === 256) past.shift();
              past.push({ accepted, target });
              future.length = 0;
              apply(next, target);
            }
            function historyStep(source, destination) {
              if (!source.length) return;
              // Restore the edit that actually changed, even after intervening navigation.
              // Keep toolbar focus in place for consecutive Undo or Redo commands.
              const inList = list.contains(document.activeElement);
              const previous = source.pop();
              destination.push({ accepted, target: previous.target });
              apply(previous.accepted, previous.target, inList);
            }

            // Keep literal CRLF, NUL, initial BOM and the terminal newline.
            // Never serialize a preview or use a reference as the final text.
            function finalText() {
              const parts = changes.map(({ gap, from, to, id }) => gap + (accepted[id] ? to : from));
              parts.push(tail);
              return parts.join("");
            }
            function download(text, name) {
              try {
                const file = new Blob([encoder.encode(text)], { type: "text/plain;charset=utf-8" });
                const link = document.createElement("a");
                link.download = name;
                link.href = URL.createObjectURL(file);
                // Give the browser time to start the download. Keep just the
                // URL until then, not a closure over this review and its drafts.
                setTimeout(URL.revokeObjectURL.bind(URL, link.href), 30000);
                link.click();
                return true;
              } catch {
                return false;
              }
            }
            function save() {
              const notes = [];
              if (view !== "final") notes.push(t.reference);
              if (conflicts.length) notes.push(t.caution);
              if (editor?.hasEdit()) notes.push(editor.exclusion());
              if (notes.length && !confirm([...notes, t.confirm].join("\n\n"))) return;
              const ok = download(finalText(), "oneclick-final.txt");
              byId("receipt").textContent = ok ? t.saved : t.failed;
              byId("receipt").toggleAttribute("data-error", !ok);
            }
            byId("language").onclick = () => {
              t = t === chinese ? english : chinese;
              localize();
            };
            byId("save").onclick = save;
            if (total) go.onclick = () => jump(current);
            byId("undo").onclick = () => historyStep(past, future);
            byId("redo").onclick = () => historyStep(future, past);
            byId("all").onclick = () => { filter(false); reveal(current); };
            byId("flagged").onclick = () => {
              filter(true);
              reveal(changes[current].flags.length ? current : flaggedChanges[0].id);
            };
            byId("accept").onclick = () => choose(changes.map(({ flags, id }) =>
              !filtered || flags.length > 0 || accepted[id]));
            byId("reject").onclick = () => { if (!filtered) choose(changes.map(() => false)); };
            byId("keep").onclick = () => choose(changes.map(({ flags, id }) => !flags.length && accepted[id]));
            byId("next").onclick = () => jump((conflicts.find(([a]) => a > current) || conflicts[0])[0]);
            for (const button of app.querySelectorAll("[data-view]")) {
              button.onclick = () => {
                view = button.dataset.view;
                draw();
                if (total) showItem(changes[current].mark, paper);
              };
            }
            // A wheel or pointer gesture can leave the checkbox focused while reading elsewhere.
            // Resume following the keyboard on the next key press.
            let followKeyboard = false;
            const pauseFollowing = () => { followKeyboard = false; };
            document.addEventListener("wheel", pauseFollowing, { passive: true, signal });
            document.addEventListener("pointerdown", pauseFollowing, { passive: true, signal });
            // Leave room for the 3px outline and its 2px offset.
            window.addEventListener("resize", () => {
              const box = document.activeElement;
              if (app.hidden || !followKeyboard || !list.contains(box) || !box.matches("input:focus-visible")) return;
              const rect = box.getBoundingClientRect(), area = list.getBoundingClientRect();
              const top = area.top + list.clientTop;
              if (rect.top < Math.max(top, 0) + 5 || rect.bottom > Math.min(top + list.clientHeight, innerHeight) - 5) {
                box.scrollIntoView({ block: "center", inline: "nearest" });
              }
            }, { signal });
            // A reader can point to either occurrence of the same words.
            // Keep the preview still for double-clicks and text selection.
            paper.addEventListener("click", event => {
              if (event.button || event.detail > 1 || event.altKey || event.ctrlKey || event.metaKey ||
                  event.shiftKey || !getSelection()?.isCollapsed) return;
              const mark = event.target.closest("mark");
              if (!mark) return;
              const change = changes.find(item => item.mark === mark);
              if (change) locateRow(change.id);
            });
            paper.addEventListener("keydown", event => {
              if (!total || event.key !== "Enter" || event.repeat || event.isComposing || event.altKey ||
                  event.ctrlKey || event.metaKey || event.shiftKey) return;
              event.preventDefault();
              jump(current);
            });
            list.addEventListener("keydown", event => {
              if (event.altKey || event.shiftKey || event.ctrlKey || event.metaKey || event.isComposing) return;
              const row = event.target.closest("li");
              if (!row) return;
              if (event.key === "Enter" && event.target.matches("input")) {
                // Holding Enter while jumping here from the preview must
                // not toggle the newly focused checkbox.
                event.preventDefault();
                if (!event.repeat) event.target.click();
                return;
              }
              const visible = filtered ? flaggedChanges : changes;
              const index = visible.findIndex(change => change.row === row);
              const target = { ArrowUp: index - 1, ArrowDown: index + 1, Home: 0, End: visible.length - 1 }[event.key];
              if (Number.isInteger(target)) {
                event.preventDefault();
                if (visible[target]) jump(visible[target].id);
              }
            });
            document.addEventListener("keydown", event => {
              if (app.hidden) return;
              followKeyboard = true;
              if (!(event.metaKey || event.ctrlKey) || event.altKey || event.isComposing) return;
              const key = event.key.toLowerCase();
              if (key === "s" && !event.shiftKey) {
                event.preventDefault();
                if (!event.repeat) save();
                return;
              }
              if (key !== "z" && key !== "y") return;
              event.preventDefault();
              byId(key === "y" || event.shiftKey ? "redo" : "undo").click();
            }, { signal });

            function show(zh) {
              t = zh ? chinese : english;
              localize();
              byId("start").hidden = true;
              app.hidden = false;
            }
            filter(false);
            show(t === chinese);
            return { show, hasChoices: () => past.length !== 0 || future.length !== 0 || !!editor?.hasEdit() };
          }
          return run(review);
        }
        """#

    static let script = controller + "\n" + #"""
        (() => {
          "use strict";
          const byId = id => document.getElementById(id);
          try {
            const bytes = Uint8Array.from(atob(byId("drafts").content.textContent), ch => ch.charCodeAt(0));
            mountReview(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)), {});
          } catch {
            byId("start").textContent = "Cannot read this file. Generate a new private review. 文件无法读取，请重新生成本地审阅页。";
          }
        })();
        """#
}
