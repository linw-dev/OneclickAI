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

        let snapshot = try await page.takeSnapshot(configuration: nil)
        guard let pixels = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let image = NSBitmapImageRep(cgImage: pixels).converting(to: .sRGB, renderingIntent: .default),
              let data = image.representation(using: .png, properties: [:]), data.count > 10_000
        else { throw RenderError.image }
        let output = root.appendingPathComponent(".build/screenshots").appendingPathComponent(language)
        try files.createDirectory(at: output, withIntermediateDirectories: true)
        try data.write(to: output.appendingPathComponent("offline.png"), options: .atomic)
        print("Verified offline review in \(language) at \(pixels.width) × \(pixels.height)")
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
        return document.activeElement === boxes[i] && document.querySelector('li.current input') === boxes[i] &&
          document.querySelector('mark.current') === marks[i];
      }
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
    try "Review copy\nA\(spaces)B\na\u{2060}b\n".write(to: left, atomically: true, encoding: .utf8)
    try "Draw map\nA\(spaces.dropLast())B\nab\nEmpty".write(to: right, atomically: true, encoding: .utf8)
    try await load("labels.html", left.path, right.path)
    let labels = """
    (() => {
      for (const zh of [false, true]) {
        if (document.documentElement.lang.startsWith('zh') !== zh) document.querySelector('#language').click();
        const space = zh ? '空格' : 'Spaces';
        const expected = [['Review copy', 'Draw map'], [space + ' × 60', space + ' × 59'],
                          ['a U+2060 b', 'ab'], [zh ? '空' : 'No text', 'Empty']];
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
      return document.getElementById('paper').textContent.endsWith('Room 5, new box 5, aisle 5.');
    })()
    """
    guard try await page.evaluateJavaScript(numbers) as? Bool == true else { throw RenderError.example }
    print("Verified distinct change numbers across filtering, language changes and undo")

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
