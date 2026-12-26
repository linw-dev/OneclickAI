// Embedded in the standalone executable. Scripts/check_cli.py verifies the CSP hash.
extension ReviewPage {
    static let script = #"""
        (() => {
          "use strict";
          const byId = id => document.getElementById(id);
          const paper = byId("paper");
          const list = byId("list");
          const english = {
            title: "Draft review", privacy: "This file contains both drafts. Keep it private.",
            save: "Save final text", shortSave: "Save", undo: "Undo", redo: "Redo",
            changes: "Changes", filter: "Show changes", all: "All", flagged: "Flagged",
            accept: "Use all", keep: "Keep flagged originals", show: "Select a draft",
            final: "Final text", original: "Original", revision: "Revision", reader: "Draft preview",
            applied: (used, total) => used + " of " + total + " applied",
            line: n => "Line " + n, empty: "Empty", blank: "No text in this draft.",
            proposal: "From revision", kept: "Kept original", use: "Use revision",
            number: "Number", link: "Link", locate: "Locate in preview",
            same: "The two drafts are identical.",
            grouped: "Some changes are grouped. Check the full text before saving.",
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
            accept: "全部采用", keep: "提醒处保留原文", show: "选择预览稿件",
            final: "定稿", original: "原文", revision: "修订稿", reader: "草稿预览",
            applied: (used, total) => "已采用 " + used + " / " + total + " 处",
            line: n => "第 " + n + " 行", empty: "空", blank: "此稿件内容为空。",
            proposal: "采用修订", kept: "保留原文", use: "采用修订",
            number: "数字", link: "链接", locate: "在预览中定位",
            same: "两份草稿完全相同。", grouped: "部分改动已合并，保存前请核对全文。",
            duplicate: "任务重复", missing: "任务缺失", next: "下一项",
            conflicts: n => "请核对 " + n + " 项调序任务",
            caution: "有任务重复或缺失，请核对定稿。", reference: "当前显示的是参考稿。",
            confirm: "仍要按当前勾选下载定稿吗？",
            saved: "已请求下载定稿。", failed: "无法启动下载。"
          };
          let t = /^zh\b/i.test(navigator.language) ? chinese : english;

          // Swift NSRange and JavaScript strings both index UTF-16 code units.
          // Check the unchanged gaps as well as the lengths before enabling Save.
          function readReview() {
            const bytes = Uint8Array.from(atob(byId("drafts").content.textContent), ch => ch.charCodeAt(0));
            const data = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
            const { original, revision, report, moves } = data;
            const { edits, grouped, flagged, unit } = report;
            function require(ok) { if (!ok) throw new Error("Invalid review"); }
            require(typeof original === "string" && typeof revision === "string" && unit === "utf16");
            require(Array.isArray(edits) && edits.length <= 256 && typeof grouped === "boolean");
            function valid(text, n) {
              return Number.isSafeInteger(n) && n >= 0 && n <= text.length &&
                !(text.charCodeAt(n) >= 0xdc00 && text.charCodeAt(n) <= 0xdfff);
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
              require(Array.isArray(flags) && flags.every(f => f === "number" || f === "link"));
              const gap = original.slice(x, a.offset);
              require(gap === revision.slice(y, b.offset));
              x = first;
              y = second;
              return { id, gap, line, flags, from: original.slice(a.offset, x), to: revision.slice(b.offset, y) };
            });
            require(original.slice(x) === revision.slice(y));
            require(changes.filter(change => change.flags.length).length === flagged);
            require(Array.isArray(moves) && moves.length <= edits.length);
            for (const [a, b] of moves) {
              require(Number.isInteger(a) && Number.isInteger(b) && a !== b && changes[a] && changes[b]);
              require(changes[a].destination === undefined);
              changes[a].destination = b;
            }
            return { changes, tail: original.slice(x), grouped, flagged, moves };
          }

          // WebKit can mismeasure a very long unbroken word. Add only optional break
          // opportunities at grapheme boundaries. Neither textContent nor the file changes.
          const segmenter = typeof Intl.Segmenter === "function" ? new Intl.Segmenter() : null;
          function draftText(value) {
            const width = 1024;
            if (!segmenter || value.length <= width) return document.createTextNode(value);
            const fragment = document.createDocumentFragment();
            let start = 0;
            for (const match of value.matchAll(/[^ \t\r\n]+/g)) {
              const run = match[0];
              if (run.length <= width) continue;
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
            fragment.append(value.slice(start));
            return fragment;
          }

          // Label invisible characters in the list only. Keep the text and download verbatim.
          function excerpts(from, to) {
            const a = Array.from(from), b = Array.from(to);
            let first = 0;
            while (first < a.length && a[first] === b[first]) first++;
            function excerpt(chars) {
              const start = Math.max(0, Math.min(first - 9, chars.length - 36));
              const end = start + 36;
              const raw = chars.slice(start, end).join("");
              const text = raw.replace(/\r/g, "␍").replace(/\n/g, "↵").replace(/\t/g, "⇥")
                .replace(/[\u0000-\u001f\u007f-\u009f\u00ad\u200b\u200e\u200f\u2028-\u202e\u2066-\u2069\ufeff]|\s/g,
                  ch => ch === " " ? "·" : "U+" + ch.charCodeAt(0).toString(16).toUpperCase().padStart(4, "0"));
              return (start ? "…" : "") + text + (end < chars.length ? "…" : "");
            }
            const pair = [excerpt(a), excerpt(b)];
            if (from !== to && pair[0].normalize() === pair[1].normalize()) {
              // For canonically equivalent spellings or a literal whitespace symbol,
              // show the first differing scalar instead of two identical-looking labels.
              return [a, b].map(chars => first < chars.length ?
                "U+" + chars[first].codePointAt(0).toString(16).toUpperCase().padStart(4, "0") : "");
            }
            return pair;
          }

          function run({ changes, tail, grouped, flagged, moves }) {
            const total = changes.length;
            const past = [], future = [];
            let accepted = changes.map(() => true);
            let view = "final", current = 0, filtered = false, conflicts = [];
            for (const change of changes) {
              const { id, from, to } = change;
              const row = byId("item").content.firstElementChild.cloneNode(true);
              const checkbox = row.querySelector("input");
              const locate = row.querySelector(".locate");
              const conflict = row.querySelector(".conflict");
              const mark = document.createElement("mark");
              const [oldText, newText] = excerpts(from, to);
              Object.assign(change, { row, checkbox, locate, conflict, mark, oldText, newText });
              row.querySelector(".flag").toggleAttribute("hidden", !change.flags.length);
              row.querySelector(".from").classList.toggle("empty", !oldText);
              row.querySelector(".to").classList.toggle("empty", !newText);
              checkbox.addEventListener("change", () => {
                const next = accepted.slice();
                next[id] = checkbox.checked;
                choose(next, id);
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
            byId("tools").hidden = list.hidden = !total;
            byId("flagged").disabled = byId("keep").disabled = !flagged;
            document.querySelector(".key").hidden = !total;

            function localize() {
              const zh = t === chinese;
              document.documentElement.lang = zh ? "zh-Hans" : "en";
              document.title = "OneclickAI · " + t.title;
              byId("language").textContent = zh ? "English" : "中文";
              byId("language").lang = zh ? "en" : "zh-Hans";
              for (const node of document.querySelectorAll("[data-label]")) node.textContent = t[node.dataset.label];
              for (const node of document.querySelectorAll("[data-name]")) {
                node.setAttribute("aria-label", t[node.dataset.name]);
                if (node.tagName === "BUTTON") node.title = t[node.dataset.name];
              }
              byId("all").textContent = t.all + " " + total;
              byId("flagged").querySelector("span").textContent = t.flagged + " " + flagged;
              paper.dataset.empty = t.blank;
              for (const { line, row, locate, oldText, newText, flags } of changes) {
                row.querySelector(".line").textContent = t.line(line);
                row.querySelector(".from").textContent = oldText || t.empty;
                row.querySelector(".to").textContent = newText || t.empty;
                const words = [t.line(line), oldText || t.empty, newText || t.empty, ...flags.map(key => t[key])];
                locate.setAttribute("aria-label", [t.locate, ...words].join(", "));
                locate.title = [t.locate, ...flags.map(key => t[key])].join(" · ");
                row.querySelector(".sr").textContent = [t.use, ...words].join(", ");
              }
              draw();
            }

            function draw() {
              byId("receipt").textContent = "";
              byId("undo").setAttribute("aria-disabled", !past.length);
              byId("redo").setAttribute("aria-disabled", !future.length);
              byId("all").setAttribute("aria-pressed", !filtered);
              byId("flagged").setAttribute("aria-pressed", filtered);
              for (const button of document.querySelectorAll("[data-view]")) {
                button.setAttribute("aria-pressed", button.dataset.view === view);
              }
              paper.setAttribute("aria-label", t[view]);
              const count = t.applied(accepted.filter(Boolean).length, total);
              for (const node of document.querySelectorAll(".applied")) node.textContent = count;
              for (const { id, row, flags, checkbox, locate, mark, from, to, conflict } of changes) {
                row.hidden = filtered && !flags.length;
                row.classList.toggle("accepted", accepted[id]);
                checkbox.checked = accepted[id];
                locate.setAttribute("aria-current", id === current);
                row.classList.toggle("current", id === current);
                const proposal = view === "final" ? accepted[id] : view === "revision";
                if (proposal !== mark.classList.contains("proposal") || !mark.className) {
                  mark.replaceChildren(draftText(proposal ? to : from));
                  mark.className = proposal ? "proposal" : "kept";
                }
                mark.classList.toggle("current", id === current);
                conflict.hidden = true;
              }
              // The two IDs belong to one task. A mixed decision can omit it or include it twice.
              conflicts = moves.filter(([a, b]) => accepted[a] !== accepted[b]);
              for (const [a, b] of conflicts) {
                const link = changes[a].conflict;
                link.hidden = false;
                link.textContent = (accepted[a] ? t.missing : t.duplicate) + " → " + t.line(changes[b].line);
              }
              byId("warning").hidden = conflicts.length === 0;
              byId("count").textContent = t.conflicts(conflicts.length);
              byId("status").textContent = [t[view], count, conflicts.length ? t.conflicts(conflicts.length) : ""]
                .filter(Boolean).join(" · ");
              document.querySelector(".key .proposal").hidden = view === "original";
              document.querySelector(".key .kept").hidden = view === "revision";
              document.querySelector(".key .kept").textContent = view === "original" ? t.original : t.kept;
            }

            // Scroll within the two panels. On short displays moving the page to the
            // preview after a checkbox click would take the next decision off screen.
            function showItem(item, panel) {
              const area = panel.getBoundingClientRect();
              const rect = item.getBoundingClientRect();
              if (rect.top < area.top || rect.height > area.height) panel.scrollTop += rect.top - area.top;
              else if (rect.bottom > area.bottom) panel.scrollTop += rect.bottom - area.bottom;
            }
            function reveal(id) {
              current = id;
              if (filtered && !changes[id].flags.length) filtered = false;
              draw();
              const { row, mark } = changes[id];
              showItem(row, list);
              showItem(mark, paper);
            }
            function jump(id) {
              reveal(id);
              changes[id].checkbox.focus();
            }
            function choose(next, id) {
              const first = next.findIndex((item, index) => item !== accepted[index]);
              if (first < 0) return;
              if (past.length === 256) past.shift();
              past.push({ accepted, current });
              future.length = 0;
              accepted = next;
              view = "final";
              reveal(id ?? (filtered ? current : first));
            }
            function historyStep(source, destination) {
              if (!source.length) return;
              destination.push({ accepted, current });
              const previous = source.pop();
              accepted = previous.accepted;
              view = "final";
              reveal(previous.current);
            }

            function save() {
              const notes = [];
              if (view !== "final") notes.push(t.reference);
              if (conflicts.length) notes.push(t.caution);
              if (notes.length && !confirm([...notes, t.confirm].join("\n\n"))) return;
              // Never serialize the DOM. Download UTF-8 bytes including any initial BOM,
              // literal CRLF, NUL, or terminal newline from the selected slices.
              const parts = changes.map(({ gap, from, to, id }) => gap + (accepted[id] ? to : from));
              parts.push(tail);
              try {
                const file = new Blob([new TextEncoder().encode(parts.join(""))], { type: "text/plain;charset=utf-8" });
                const link = document.createElement("a");
                link.download = "oneclick-final.txt";
                link.href = URL.createObjectURL(file);
                setTimeout(() => URL.revokeObjectURL(link.href), 30000);
                link.click();
                byId("receipt").textContent = t.saved;
              } catch {
                byId("receipt").textContent = t.failed;
              }
            }
            byId("language").onclick = () => {
              t = t === chinese ? english : chinese;
              localize();
            };
            byId("save").onclick = save;
            byId("undo").onclick = () => historyStep(past, future);
            byId("redo").onclick = () => historyStep(future, past);
            byId("all").onclick = () => { filtered = false; reveal(current); };
            byId("flagged").onclick = () => {
              filtered = true;
              reveal(changes[current].flags.length ? current : changes.find(change => change.flags.length).id);
            };
            byId("accept").onclick = () => choose(changes.map(() => true));
            byId("keep").onclick = () => choose(changes.map(({ flags, id }) => !flags.length && accepted[id]));
            byId("next").onclick = () => jump((conflicts.find(([a]) => a > current) || conflicts[0])[0]);
            for (const button of document.querySelectorAll("[data-view]")) {
              button.onclick = () => {
                view = button.dataset.view;
                draw();
                if (total) showItem(changes[current].mark, paper);
              };
            }
            list.addEventListener("keydown", event => {
              if (event.altKey || event.shiftKey || event.ctrlKey || event.metaKey || event.isComposing) return;
              const row = event.target.closest("li");
              if (!row) return;
              if (event.key === "Enter" && event.target.matches("input")) {
                event.preventDefault();
                event.target.click();
                return;
              }
              const visible = changes.filter(change => !change.row.hidden);
              const index = visible.findIndex(change => change.row === row);
              const target = { ArrowUp: index - 1, ArrowDown: index + 1, Home: 0, End: visible.length - 1 }[event.key];
              if (Number.isInteger(target)) {
                event.preventDefault();
                if (visible[target]) jump(visible[target].id);
              }
            });
            document.addEventListener("keydown", event => {
              if (!(event.metaKey || event.ctrlKey) || event.altKey || event.isComposing) return;
              const key = event.key.toLowerCase();
              if (key !== "z" && key !== "y") return;
              event.preventDefault();
              byId(key === "y" || event.shiftKey ? "redo" : "undo").click();
            });

            localize();
            byId("start").hidden = true;
            byId("app").hidden = false;
          }

          try {
            run(readReview());
          } catch {
            byId("start").textContent = "Cannot read this file. Generate a new private review. 文件无法读取，请重新生成本地审阅页。";
          }
        })();
        """#
}
