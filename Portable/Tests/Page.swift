// Offscreen WebKit exercise for the verified local reviewer. Only the
// bundled meeting and synthetic test cases are loaded. Never capture the
// desktop or use the browser's regular website data store.
import AppKit
import WebKit

enum PageError: Error {
    case arguments, load, page(String), image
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
func render(_ file: URL, _ language: String, dark: Bool) async throws {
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
    let ready = "document.readyState === 'complete' && !!document.querySelector('#desk')"
    for _ in 0..<200 {
        if !page.isLoading, page.url?.path == file.path,
           (try? await page.evaluateJavaScript(ready)) as? Bool == true { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    guard !page.isLoading, page.url?.path == file.path, !navigation.refused else { throw PageError.load }

    let script = try String(contentsOfFile: "Portable/Tests/page.js", encoding: .utf8)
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
    try files.createDirectory(at: destination, withIntermediateDirectories: true)
    for step in ["portable", "edit", "check", "large"] {
        if step == "large" {
            page.configuration.preferences.minimumFontSize = 32
            window.setContentSize(NSSize(width: 390, height: 844))
        }
        let result = try await page.callAsyncJavaScript(
            check, arguments: ["language": language, "dark": dark, "step": step],
            in: nil, contentWorld: .page
        ) as? String
        guard result == "ok", !window.isVisible, !navigation.refused else {
            throw PageError.page("\(step) \(result ?? "no result")")
        }
        if step == "check" || step == "large" { continue }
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
        guard CommandLine.arguments.count == 2 else { throw PageError.arguments }
        let file = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL.resolvingSymlinksInPath()
        for language in ["en", "zh-Hans"] {
            for dark in [false, true] { try await render(file, language, dark: dark) }
        }
        print("Verified local comparisons, independent copies, recovery, download bytes and large text.")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Offline reviewer check failed (\(error)).\n".utf8))
        exit(1)
    }
}
Task { @MainActor in
    try? await Task.sleep(for: .seconds(90))
    FileHandle.standardError.write(Data("Offline reviewer check timed out.\n".utf8))
    exit(2)
}
app.run()
