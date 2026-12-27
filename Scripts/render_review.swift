// Documentation only. Render the bundled examples with the staged CLI and a
// nonpersistent, offscreen WebKit view. No capture of the Mac desktop.
import AppKit
import WebKit

enum RenderError: Error {
    case export, load, example, image
}

@MainActor
func renderOfflineExample() async throws {
    let files = FileManager.default
    let root = URL(fileURLWithPath: files.currentDirectoryPath, isDirectory: true)
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? files.removeItem(at: folder) }
    let frame = NSRect(x: 0, y: 0, width: 1140, height: 760)
    let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    window.appearance = NSAppearance(named: .aqua)
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    let page = WKWebView(frame: frame, configuration: configuration)
    window.contentView = page
    defer {
        page.stopLoading()
        window.contentView = nil
        window.close()
    }
    func load(_ name: String, _ original: String, _ revision: String) async throws {
        let sample = folder.appendingPathComponent(name)
        let cli = Process()
        cli.executableURL = root.appendingPathComponent("Build/bin/oneclick")
        cli.arguments = ["review", "--html", sample.path, "--files", original, revision]
        cli.standardInput = FileHandle.nullDevice
        try cli.run()
        cli.waitUntilExit()
        guard cli.terminationStatus == 0 else { throw RenderError.export }

        page.loadFileURL(sample, allowingReadAccessTo: sample)
        let ready = "!!document.querySelector('#app:not([hidden])')"
        for _ in 0..<200 {
            if !page.isLoading, page.url?.lastPathComponent == name,
               (try? await page.evaluateJavaScript(ready)) as? Bool == true { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw RenderError.load
    }
    try await load("review.html", "Demo/original.txt", "Demo/revision.txt")

    // Follow the instructions in docs/CLI.md and verify the sample decisions.
    for language in ["en", "zh-Hans"] {
        let check = """
        if (document.documentElement.lang !== language) document.querySelector('#language').click();
        document.querySelector('#keep').click();
        const boxes = Array.from(document.querySelectorAll('li input'), b => Number(b.checked));
        const paper = document.querySelector('#paper');
        if (boxes.join('') !== '100010' || document.documentElement.lang !== language) return false;
        if (document.querySelector('#list').hasAttribute('aria-describedby')) return false;
        if (['#list', '#paper'].some(s => {
            const el = document.querySelector(s);
            return el.scrollHeight > el.clientHeight || el.scrollWidth > el.clientWidth;
        })) return false;
        return paper.textContent;
        """
        let text = try await page.callAsyncJavaScript(check, arguments: ["language": language], in: nil, contentWorld: .page)
        let expected = """
        Please share the setup guide before the 15:00 meeting.
        Set the gallery temperature to 20°C.

        请在 15:00 开会前将布展指南分享给团队。
        展厅温度设为 20°C。

        """
        guard !window.isVisible, text as? String == expected else { throw RenderError.example }

        let output = root.appendingPathComponent(".build/screenshots").appendingPathComponent(language)
        try files.createDirectory(at: output, withIntermediateDirectories: true)
        for dark in [false, true] {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let themed = """
            for (let i = 0; i < 100; i++) {
                if (matchMedia("(prefers-color-scheme: dark)").matches === dark) {
                    return document.querySelector("#paper").textContent;
                }
                await new Promise(resolve => setTimeout(resolve, 20));
            }
            """
            let current = try await page.callAsyncJavaScript(
                themed, arguments: ["dark": dark], in: nil, contentWorld: .page
            )
            guard current as? String == expected else { throw RenderError.example }
            let snapshot = try await page.takeSnapshot(configuration: nil)
            guard let pixels = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let image = NSBitmapImageRep(cgImage: pixels).converting(to: .sRGB, renderingIntent: .default),
                  let data = image.representation(using: .png, properties: [:]), data.count > 10_000
            else { throw RenderError.image }
            let name = dark ? "offline-dark.png" : "offline.png"
            try data.write(to: output.appendingPathComponent(name), options: .atomic)
            print("Verified \(language)/\(name) at \(pixels.width) × \(pixels.height)")
        }
        window.appearance = NSAppearance(named: .aqua)
    }

    // After navigating away, Undo and Redo should return to the edit that
    // changed. Verify focus as well as highlighting before the next keystroke.
    let navigation = """
    (() => {
      const boxes = document.querySelectorAll('li input');
      const marks = document.querySelectorAll('#paper mark');
      function press(key, options = {}) {
        document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, ...options }));
      }
      function onRow(i) {
        // Keep each indicator box in place so arrows needn't reflow long drafts.
        const indicators = Array.from(boxes).every((box, index) => {
          const style = getComputedStyle(box.closest('li'), '::before');
          return !['none', 'normal'].includes(style.content) && style.display !== 'none' &&
            style.visibility === (index === i ? 'visible' : 'hidden');
        });
        return document.activeElement === boxes[i] && document.querySelector('li.current input') === boxes[i] &&
          document.querySelector('mark.current') === marks[i] && indicators;
      }
      // Locate the later of two identical times from the preview. A drag
      // selection still belongs to the reader and never changes a decision.
      const paper = document.querySelector('#paper');
      const selection = getSelection();
      selection.selectAllChildren(marks[3]);
      marks[3].click();
      if (!marks[1].classList.contains('current') || selection.toString() !== '15:00') return false;
      selection.removeAllRanges();
      marks[3].click();
      paper.focus();
      press('Enter');
      press('Enter', { repeat: true });
      if (!onRow(3) || boxes[3].checked) return false;
      marks[5].click();
      document.querySelector('#go-choice').click();
      if (!onRow(5) || boxes[5].checked) return false;
      boxes[4].focus();
      boxes[4].click();
      press('Home');
      if (!onRow(0) || boxes[4].checked) return false;
      press('z', { metaKey: true });
      if (!onRow(4) || !boxes[4].checked) return false;
      press('ArrowUp');
      if (!onRow(3)) return false;
      press('z', { ctrlKey: true, shiftKey: true });
      if (!onRow(4) || boxes[4].checked) return false;
      const undo = document.querySelector('#undo');
      undo.focus();
      undo.click();
      return document.activeElement === undo && boxes[4].checked;
    })()
    """
    guard try await page.evaluateJavaScript(navigation) as? Bool == true else { throw RenderError.example }

    // Exercise both the visible excerpts and the two accessible names. The
    // literal word Empty must stay distinct from the insertion point beside it.
    let left = folder.appendingPathComponent("before.txt")
    let right = folder.appendingPathComponent("after.txt")
    let spaces = String(repeating: " ", count: 60)
    let field = "CustomerFeedbackExportForQuarterlyReviewSummary"
    let revisedField = "CustomerFeedbackExportForQuarterly\u{200D}ReviewSummary"
    try "\(field)\nReview copy\nA\(spaces)B\na\u{2060}b\n".write(to: left, atomically: true, encoding: .utf8)
    try "\(revisedField)\nDraw map\nA\(spaces.dropLast())B\nab\nEmpty".write(to: right, atomically: true, encoding: .utf8)
    try await load("labels.html", left.path, right.path)
    let labels = """
    (() => {
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.querySelector('#language').click();
        const space = zh ? '空格' : 'Spaces';
        const expected = [
          ['…QuarterlyReviewSum…', '…Quarterly\u{200D}ReviewSum… · U+200D'],
          ['Review copy', 'Draw map'], [space + ' × 60', space + ' × 59'],
          ['a U+2060 b', 'ab'], [zh ? '空' : 'No text', 'Empty']
        ];
        const rows = document.querySelectorAll('#list li');
        if (rows.length !== expected.length) return false;
        for (const [i, row] of rows.entries()) {
          const before = row.querySelector('.from').textContent, after = row.querySelector('.to').textContent;
          if (before !== expected[i][0] || after !== expected[i][1]) return false;
          const phrase = before + ', ' + after;
          if (!row.querySelector('.sr').textContent.includes(phrase) ||
              !row.querySelector('.locate').getAttribute('aria-label').includes(phrase)) return false;
        }
      }
      return true;
    })()
    """
    guard try await page.evaluateJavaScript(labels) as? Bool == true else { throw RenderError.example }
    print("Verified bilingual labels and accessible names for spaces, invisible text and empty edits")

    // The comparison counts eight line endings. Browsers disagree on
    // which of these break a line, even with pre-wrap and the same font.
    let prefix = "A\nB\r\nC\rD\u{b}E\u{c}F\u{85}G\u{2028}H\u{2029}"
    try (prefix + "I").write(to: left, atomically: true, encoding: .utf8)
    try (prefix + "K").write(to: right, atomically: true, encoding: .utf8)
    try await load("breaks.html", left.path, right.path)
    let endings = """
    const paper = document.getElementById('paper');
    const line = document.querySelector('#list .line').textContent;
    if (!['Line 9', '第 9 行'].includes(line)) return false;
    function check(last) {
      const source = prefix + last;
      const range = document.createRange();
      range.selectNodeContents(paper);
      if (paper.textContent !== source || range.toString() !== source) return false;
      const walk = document.createTreeWalker(paper, NodeFilter.SHOW_TEXT);
      const rows = [];
      while (walk.nextNode()) {
        const node = walk.currentNode;
        for (const match of node.data.matchAll(/[A-Z]/g)) {
          range.setStart(node, match.index);
          range.setEnd(node, match.index + 1);
          rows.push(range.getBoundingClientRect().top);
        }
      }
      const height = parseFloat(getComputedStyle(paper).lineHeight);
      return rows.length === 9 && rows.every((y, i) => Math.round((y - rows[0]) / height) === i);
    }
    if (!check('K')) return false;
    document.querySelector('#list input').click();
    if (!check('I')) return false;
    document.getElementById('undo').click();
    return check('K');
    """
    let lines = try await page.callAsyncJavaScript(endings, arguments: ["prefix": prefix], in: nil, contentWorld: .page)
    guard lines as? Bool == true else { throw RenderError.example }
    print("Verified eight styles of line break, raw text, positions and undo")

    // Each conflict belongs to a task in a particular row. Describe it only
    // while it is visible. Undo from Next must leave focus on a visible edit.
    try "１）三脚架\n２）灯光".write(to: left, atomically: true, encoding: .utf8)
    try "１）灯光\n２）三脚架".write(to: right, atomically: true, encoding: .utf8)
    try await load("tasks.html", left.path, right.path)
    let tasks = """
    (() => {
      const boxes = [...document.querySelectorAll('#list input')];
      const next = document.getElementById('next');
      const warning = document.getElementById('warning');
      const clear = () => warning.hidden && boxes.every(b => !b.hasAttribute('aria-describedby'));
      if (boxes.length !== 2 || !clear()) return 'initial';
      boxes[0].click();
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        const expected = zh ? ['任务重复 → 第 2 行', '任务缺失 → 第 1 行']
                            : ['Task repeated → Line 2', 'Task missing → Line 1'];
        for (const [i, box] of boxes.entries()) {
          const link = document.getElementById(box.getAttribute('aria-describedby'));
          if (!link || link.hidden || !box.closest('li').contains(link) || link.textContent !== expected[i]) {
            return 'task description';
          }
        }
      }
      next.focus();
      if (document.activeElement !== next) return 'next';
      const undo = () => next.dispatchEvent(new KeyboardEvent('keydown', { key: 'z', metaKey: true, bubbles: true }));
      undo();
      if (!clear() || !boxes.every(b => b.checked)) return 'stale hint';
      if (document.activeElement !== boxes[0]) return 'lost focus';
      document.getElementById('redo').click();
      if (warning.hidden || boxes[0].checked || !boxes[1].checked) return 'redo';
      next.focus();
      next.click();
      return document.activeElement === boxes[1] && boxes[1].hasAttribute('aria-describedby') ? 'ok' : 'jump';
    })()
    """
    let state = try await page.evaluateJavaScript(tasks) as? String
    print("Offline task warnings and keyboard focus: \(state ?? "unknown")")
    guard state == "ok" else { throw RenderError.example }

    // Three identical number edits share one line. Identify them in the
    // full draft, even when filtering hides the intervening wording change.
    try "Today\nRoom 4, red box 4, aisle 4.".write(to: left, atomically: true, encoding: .utf8)
    try "Tomorrow\nRoom 5, new box 5, aisle 5.".write(to: right, atomically: true, encoding: .utf8)
    try await load("numbers.html", left.path, right.path)
    let numbers = """
    (() => {
      const rows = [...document.querySelectorAll('#list li')];
      if (rows.length !== 5) return false;
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        for (const filter of ['all', 'flagged']) {
          document.getElementById(filter).click();
          for (const [i, row] of rows.entries()) {
            const title = i === 0 ? (zh ? '第 1 行' : 'Line 1')
              : (zh ? '第 2 行 · 改动 ' : 'Line 2 · Change ') + (i + 1);
            if (row.hidden !== (filter === 'flagged' && (i === 0 || i === 2)) ||
                row.querySelector('.line').textContent !== title ||
                !row.querySelector('.sr').textContent.includes(title + ', ') ||
                !row.querySelector('.locate').getAttribute('aria-label').includes(title + ', ')) return false;
          }
          rows[3].querySelector('input').click();
          if (!document.getElementById('paper').textContent.endsWith('Room 5, new box 4, aisle 5.')) return false;
          document.getElementById('undo').click();
        }
      }
      const id = name => document.getElementById(name);
      const matches = bits => rows.map(r => Number(r.querySelector('input').checked)).join('') === bits;
      if (!id('paper').textContent.endsWith('Room 5, new box 5, aisle 5.')) return false;
      id('all').click();
      id('reject').click();
      if (!matches('00000') || !id('paper').textContent.endsWith('Room 4, red box 4, aisle 4.')) return false;
      id('flagged').click();
      for (const label of ['Accept flagged', '提醒处采用修订']) {
        id('language').click();
        if (!id('reject').hidden || id('accept').textContent !== label) return false;
        id('accept').click();
        if (!matches('01011') || !id('paper').textContent.endsWith('Room 5, red box 5, aisle 5.')) return false;
        id('keep').click();
        if (!matches('00000')) return false;
        id('undo').click();
        if (!matches('01011')) return false;
        id('undo').click();
      }
      id('all').click();
      id('undo').click();
      return matches('11111') && !id('reject').hidden;
    })()
    """
    guard try await page.evaluateJavaScript(numbers) as? Bool == true else { throw RenderError.example }
    print("Verified change numbers, filtered decisions and undo in both languages")

    // Keep long, heavily fragmented marks inline. Per-line decoration cloning
    // can stall the browser even when the content is a single decision.
    let long = String(repeating: "x\n", count: 2048)
    let short = String(repeating: "b\n", count: 2047) + "a"
    try long.write(to: left, atomically: true, encoding: .utf8)
    try short.write(to: right, atomically: true, encoding: .utf8)
    try await load("long.html", left.path, right.path)
    let decoration = """
    const paper = document.querySelector('#paper');
    const mark = paper.querySelector('mark');
    function matches(text, mode) {
      const style = getComputedStyle(mark);
      return style.display === 'inline' && (style.boxDecorationBreak || style.webkitBoxDecorationBreak) === mode &&
        paper.textContent === text && mark.textContent === text;
    }
    if (!matches(after, 'clone')) return false;
    document.querySelector('#list input').click();
    if (!matches(before, 'slice')) return false;
    document.querySelector('#undo').click();
    return matches(after, 'clone');
    """
    let inline = try await page.callAsyncJavaScript(
        decoration, arguments: ["before": long, "after": short], in: nil, contentWorld: .page
    )
    guard inline as? Bool == true else { throw RenderError.example }
    print("Verified inline highlights across the long text boundary and undo")

    // Check the decision at the original pointer location after the task
    // warnings appear and disappear. A repeated click must not edit its neighbor.
    window.setContentSize(NSSize(width: 390, height: 844))
    page.configuration.preferences.minimumFontSize = 24
    try "09:00 Lights\n10:00 Sound\n11:00 Seating".write(to: left, atomically: true, encoding: .utf8)
    try "09:00 Seating\n10:00 Lights\n11:00 Sound".write(to: right, atomically: true, encoding: .utf8)
    try await load("schedule.html", left.path, right.path)
    let repeatDecision = """
    (() => {
      const boxes = [...document.querySelectorAll('#list input')];
      if (boxes.length !== 3) return false;
      const box = boxes[1], row = box.closest('li');
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        boxes[0].focus();
        for (const key of ['Home', 'ArrowDown']) {
          document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true }));
        }
        const b = box.getBoundingClientRect(), x = b.left + b.width / 2, y = b.top + b.height / 2;
        for (let i = 0; i < 4; i++) {
          const hit = document.elementFromPoint(x, y);
          if (document.activeElement !== box || (hit !== box && hit?.closest('label')?.control !== box)) return false;
          box.click();
          if (box.checked !== Boolean(i % 2) || !boxes[0].checked || !boxes[2].checked) return false;
          const paired = row.querySelector('.related');
          if (!paired || paired.hidden === box.checked || row.querySelector('.conflict').hidden !== box.checked ||
              paired.textContent !== (zh ? '关联第 3 行' : 'Paired with Line 3')) return false;
        }
      }
      return true;
    })()
    """
    guard try await page.evaluateJavaScript(repeatDecision) as? Bool == true else { throw RenderError.example }
    print("Verified repeated decisions and related lines as task warnings appear and clear")

    // With the list scrolled, a second click can fall below the last checkbox.
    // Keep the neighboring text and the space above the next row out of the label.
    page.configuration.preferences.minimumFontSize = 0
    try await load("targets.html", left.path, right.path)
    let target = """
    (() => {
      const rows = [...document.querySelectorAll('#list li')];
      const boxes = rows.map(row => row.querySelector('input'));
      const at = (i, dy) => {
        const rect = boxes[i].getBoundingClientRect();
        return document.elementFromPoint(rect.left + rect.width / 2, dy);
      };
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        const note = rows[1].querySelector('.related');
        note.scrollIntoView({ block: 'center' });
        const divider = at(1, note.getBoundingClientRect().bottom - 8);
        if (!rows[1].contains(divider) || divider.closest('label, button')) return 'divider';
        for (const name of ['.related', '.conflict']) {
          const line = rows[2].querySelector(name);
          line.scrollIntoView({ block: 'center' });
          const rect = line.getBoundingClientRect(), y = rect.top + rect.height / 2;
          if (!line.contains(document.elementFromPoint(rect.left + rect.width / 2, y))) return 'text';
          const label = at(2, y)?.closest('label');
          if (label?.control !== boxes[2]) return 'repeat';
          label.click();
          if (!boxes[0].checked || !boxes[1].checked || boxes[2].checked !== (name === '.conflict')) return 'choice';
        }
      }
      return 'ok';
    })()
    """
    let ownership = try await page.evaluateJavaScript(target) as? String
    print("Paired task click targets: \(ownership ?? "unknown")")
    guard ownership == "ok" else { throw RenderError.example }

    // Text zoom reduces the checkbox column without changing the media query.
    // The extended tap target must never intercept a click on the first letter.
    let zoomTargets = """
    (() => {
      const rows = [...document.querySelectorAll('#list li')];
      const box = rows[1].querySelector('input');
      for (const scale of ['200%', '300%']) {
        document.documentElement.style.fontSize = scale;
        for (const paired of [true, false]) {
          const line = paired ? '.related' : '.conflict';
          for (const selector of ['.line', '.from', '.to', line]) {
            const part = rows[1].querySelector(selector);
            part.scrollIntoView({ block: 'center' });
            const rect = part.getBoundingClientRect();
            const hit = document.elementFromPoint(rect.left + 4, rect.top + rect.height / 2);
            const target = part.closest('button') || part;
            if (!target.contains(hit)) return scale + ' ' + selector;
          }
          box.click();
          if (box.checked === paired) return 'choice';
        }
      }
      document.documentElement.style.removeProperty('font-size');
      return 'ok';
    })()
    """
    let zoomOwnership = try await page.evaluateJavaScript(zoomTargets) as? String
    print("Enlarged task click targets: \(zoomOwnership ?? "unknown")")
    guard zoomOwnership == "ok" else { throw RenderError.example }

    // A long grouped review must leave room for both scroll regions when
    // enlarged controls wrap. Use the browser's font preference, not page zoom.
    window.setContentSize(NSSize(width: 320, height: 568))
    page.configuration.preferences.minimumFontSize = 20
    try String(repeating: "20°C\n", count: 257).write(to: left, atomically: true, encoding: .utf8)
    try String(repeating: "68°F\n", count: 257).write(to: right, atomically: true, encoding: .utf8)
    try await load("groups.html", left.path, right.path)
    let compact = """
    (() => {
      const list = document.getElementById('list');
      const paper = document.getElementById('paper');
      const boxes = list.querySelectorAll('input');
      if (innerWidth !== 320 || innerHeight !== 568 || parseFloat(getComputedStyle(list).fontSize) < 20)
        return 'viewport or font';
      if (document.getElementById('grouped').hidden || boxes.length < 2) return 'grouping';
      if (list.getAttribute('aria-describedby') !== 'grouped') return 'missing grouping description';
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        if (document.documentElement.scrollWidth > innerWidth || paper.clientHeight < 40 ||
            list.clientHeight < 60 || list.scrollHeight <= list.clientHeight) return 'scroll regions';
        boxes[0].focus();
        for (const [key, index] of [['End', boxes.length - 1], ['Home', 0]]) {
          document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true }));
          const box = boxes[index], rect = box.getBoundingClientRect();
          const hit = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
          if (document.activeElement !== box || hit !== box) return key;
        }
      }
      return 'ok';
    })()
    """
    let layout = try await page.evaluateJavaScript(compact) as? String
    print("Compact bilingual review with enlarged text: \(layout ?? "unknown")")
    guard layout == "ok" else { throw RenderError.example }

    // Text zoom leaves media queries unchanged. Check the left edge as
    // well as scrollWidth, since a control can disappear off the left.
    page.configuration.preferences.minimumFontSize = 0
    for width in [290, 320, 390] {
        window.setContentSize(NSSize(width: CGFloat(width), height: 844))
        try await load("zoom-\(width).html", "Demo/original.txt", "Demo/revision.txt")
        let zoom = """
        (() => {
          const root = document.documentElement, id = key => document.getElementById(key);
          if (innerWidth !== \(width)) return 'viewport';
          for (const size of ['200%', '300%']) {
            root.style.fontSize = size;
            for (const zh of [false, true]) {
              if (root.lang.startsWith('zh') !== zh) id('language').click();
              if (root.scrollWidth > innerWidth + 1) return 'page';
              for (const key of ['undo', 'redo', 'flagged', 'save', 'list']) {
                const node = id(key), rect = node.getBoundingClientRect();
                if (!rect.width || rect.left < -1 || rect.right > innerWidth + 1 ||
                    node.scrollWidth > node.clientWidth + 1) return key;
              }
              const flags = document.querySelectorAll('#list .flag:not([hidden])');
              if (flags.length !== 4) return 'flags';
              for (const flag of flags) {
                const icon = flag.getBoundingClientRect();
                for (const cell of flag.closest('li').querySelectorAll('.from, .to')) {
                  const text = document.createRange();
                  text.selectNodeContents(cell);
                  const box = text.getBoundingClientRect();
                  if (!cell.clientWidth || (box.top < icon.bottom - 1 && box.bottom > icon.top + 1 &&
                      box.left < icon.right - 1 && box.right > icon.left + 1)) return 'text';
                }
              }
            }
          }
          return 'ok';
        })()
        """
        let result = try await page.evaluateJavaScript(zoom) as? String
        print("Bilingual review at \(width) px with 200% and 300% text: \(result ?? "unknown")")
        guard result == "ok" else { throw RenderError.example }
    }

    // A wide window can still have too little room for two columns.
    window.setContentSize(NSSize(width: 881, height: 620))
    try await load("wide-zoom.html", "Demo/original.txt", "Demo/revision.txt")
    let wide = """
    (() => {
      const root = document.documentElement;
      root.style.fontSize = '200%';
      for (const zh of [false, true]) {
        if (root.lang.startsWith('zh') !== zh) document.getElementById('language').click();
        const save = document.getElementById('save').getBoundingClientRect();
        const paper = document.getElementById('paper').getBoundingClientRect();
        const list = document.getElementById('list').getBoundingClientRect();
        if (root.scrollWidth > root.clientWidth + 1 || save.right > innerWidth ||
            paper.width < 400 || Math.min(paper.height, list.height) < 240) return false;
      }
      return innerWidth === 881;
    })()
    """
    guard try await page.evaluateJavaScript(wide) as? Bool == true else { throw RenderError.example }
    print("Verified the Save button and preview width at 200% text size")
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
Task { @MainActor in
    do { try await renderOfflineExample(); exit(0) }
    catch {
        FileHandle.standardError.write(Data("Cannot render the offline example (\(error)).\n".utf8))
        exit(1)
    }
}
Task { @MainActor in
    try? await Task.sleep(for: .seconds(45))
    FileHandle.standardError.write(Data("Offline example timed out.\n".utf8))
    exit(2)
}
app.run()
