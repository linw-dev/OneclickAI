// The builders pass a private copy of a demo page or the verified reviewer.
// Exercise fictional samples in offscreen WebKit with a fresh data store.
import AppKit
import WebKit

enum PageError: Error {
    case arguments, load, page(String), image
}

enum Fixture: String {
    case demo, benchmarks, portable

    var script: String {
        switch self {
        case .demo: "Demo/check.js"
        case .benchmarks: "Demo/Benchmarks/check.js"
        case .portable: "Portable/Tests/page.js"
        }
    }
    var steps: [String] {
        self == .portable ? ["portable", "edit", "check", "large"] : [rawValue, "large"]
    }
}

@MainActor
final class LocalNavigation: NSObject, WKNavigationDelegate {
    let file: URL
    var refused = false
    init(_ file: URL) { self.file = file }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let allowed = action.request.url?.isFileURL == true && action.request.url?.path == file.path
        if !allowed { refused = true }
        decisionHandler(allowed ? .allow : .cancel)
    }
}

@MainActor
func render(_ file: URL, _ fixture: Fixture, _ language: String, dark: Bool) async throws {
    let frame = NSRect(x: 0, y: 0, width: 1140, height: 760)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isRestorable = false
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    let page = WKWebView(frame: frame, configuration: configuration)
    let navigation = LocalNavigation(file)
    page.navigationDelegate = navigation
    window.contentView = page
    defer {
        page.stopLoading()
        page.navigationDelegate = nil
        window.contentView = nil
        window.close()
    }
    page.loadFileURL(file, allowingReadAccessTo: file)
    let ready = "document.readyState === 'complete'"
    var loaded = false
    for _ in 0..<200 {
        if !page.isLoading, page.url?.path == file.path,
           (try? await page.evaluateJavaScript(ready)) as? Bool == true {
            loaded = true
            break
        }
        try await Task.sleep(for: .milliseconds(50))
    }
    guard loaded, !navigation.refused else { throw PageError.load }

    let script = try String(contentsOfFile: fixture.script, encoding: .utf8)
    let check = """
    try {
        \(script)
        await checkPage(language, dark, step);
        return "ok";
    } catch (error) {
        return String(error);
    }
    """
    let files = FileManager.default
    let destination = URL(fileURLWithPath: files.currentDirectoryPath, isDirectory: true)
        .appendingPathComponent(".build/screenshots").appendingPathComponent(language)
    for step in fixture.steps {
        if step == "large" {
            page.configuration.preferences.minimumFontSize = 32
            window.setContentSize(NSSize(width: 390, height: 844))
        }
        let result = try await page.callAsyncJavaScript(
            check, arguments: ["language": language, "dark": dark, "step": step],
            in: nil, contentWorld: .page
        ) as? String
        guard result == "ok", !window.isVisible, !navigation.refused else {
            throw PageError.page("\(language) \(dark ? "dark" : "light") \(step) \(result ?? "no result")")
        }
        guard step == "portable" || step == "edit" else { continue }
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        let snapshot = try await page.takeSnapshot(configuration: nil)
        guard let pixels = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let image = NSBitmapImageRep(cgImage: pixels).converting(to: .sRGB, renderingIntent: .default),
              let png = image.representation(using: .png, properties: [:]), png.count > 10_000
        else { throw PageError.image }
        let name = step + (dark ? "-dark" : "") + ".png"
        try png.write(to: destination.appendingPathComponent(name), options: .atomic)
        print("Verified \(language)/\(name) at \(pixels.width) × \(pixels.height)")
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
Task { @MainActor in
    do {
        guard CommandLine.arguments.count == 3,
              let fixture = Fixture(rawValue: CommandLine.arguments[1]) else { throw PageError.arguments }
        let file = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL.resolvingSymlinksInPath()
        for language in ["en", "zh-Hans"] {
            for dark in [false, true] { try await render(file, fixture, language, dark: dark) }
        }
        switch fixture {
        case .demo: print("Verified the Mac action list, keyboard shortcuts, preview and write-back in both languages, all 60 review choices, task warnings and sample edits at two sizes.")
        case .benchmarks: print("Verified both benchmark languages, readings, filters, links and large text.")
        case .portable: print("Verified local comparisons, independent copies, recovery, download bytes and large text.")
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Browser check failed (\(error)).\n".utf8))
        exit(1)
    }
}
Task { @MainActor in
    try? await Task.sleep(for: .seconds(90))
    FileHandle.standardError.write(Data("Browser check timed out.\n".utf8))
    exit(2)
}
app.run()
