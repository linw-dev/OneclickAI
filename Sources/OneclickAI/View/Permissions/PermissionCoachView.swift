import AppKit
import SwiftUI

enum PermissionCoachKind: Equatable, Sendable {
    case accessibility(modern: Bool)
    case inputMonitoring

    var dragLabel: String {
        switch self {
        case .accessibility(modern: true): tr("拖入文件选择器")
        case .accessibility(modern: false): tr("拖入「辅助功能」列表")
        case .inputMonitoring: tr("拖入「输入监控」列表")
        }
    }
}

/// This is OneclickAI's own panel. Only macOS can confirm that access changed.
struct PermissionCoachView: View {
    let kind: PermissionCoachKind
    let granted: Bool
    let applicationURL: URL?
    let pasteboard: PasteboardManager
    let dismiss: () -> Void

    @ViewState private var copySucceeded: Bool?

    init(kind: PermissionCoachKind, granted: Bool, applicationURL: URL? = PermissionCoachView.installedURL,
         pasteboard: PasteboardManager = .shared, dismiss: @escaping () -> Void) {
        self.kind = kind
        self.granted = granted
        self.applicationURL = applicationURL
        self.pasteboard = pasteboard
        self.dismiss = dismiss
    }

    // A mounted installer or a temporary App Translocation path would point
    // Settings at a different copy from the one the user eventually launches.
    static var installedURL: URL? {
        let bundle = Bundle.main
        let url = bundle.bundleURL.resolvingSymlinksInPath()
        guard bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL",
              let info = try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey, .isDirectoryKey]),
              info.isDirectory == true, info.volumeIsReadOnly == false, canOffer(url) else { return nil }
        return url
    }

    static func canOffer(_ url: URL) -> Bool {
        let components = url.standardizedFileURL.pathComponents
        return url.isFileURL && url.pathExtension.lowercased() == "app"
            && !components.starts(with: ["/", "Volumes"]) && !components.contains("AppTranslocation")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(tr("OneclickAI 权限引导"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("关闭"))
                .help(tr("关闭"))
            }

            if granted {
                Label(tr("已授权"), systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
            } else if let applicationURL {
                switch kind {
                case .accessibility(modern: true):
                    step(1, tr("在「系统与App保护覆盖」中点「＋」，从「最近请求」选 OneclickAI。已添加则直接点开。"))
                    step(2, tr("点「选取App」，只添加要处理文字的应用。"))
                    Divider()
                    Text(tr("找不到 OneclickAI？点「选取App…」打开文件选择器。"))
                case .accessibility(modern: false):
                    Text(tr("在「辅助功能」中打开 OneclickAI 旁的开关。列表中没有它？拖入下方图标再开启。"))
                case .inputMonitoring:
                    Text(tr("在「输入监控」或「监控键盘输入」中打开 OneclickAI 旁的开关。列表中没有它？拖入下方图标再开启。"))
                }
                dragTile(applicationURL)
                if kind != .accessibility(modern: true) {
                    Text(tr("如果列表不接受拖放，点「＋」打开文件选择器。"))
                }
                pathActions(applicationURL)
                if kind == .inputMonitoring {
                    Text(tr("若系统提示，请退出并重新打开 OneclickAI。"))
                }
            } else {
                Text(tr("请先退出 OneclickAI，将它复制到「应用程序」文件夹，再从那里打开并授权。"))
            }
        }
        .font(.callout)
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.quaternary))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(verbatim: String(number))
                .font(.caption.weight(.bold))
                .foregroundStyle(.tint)
                .frame(width: 18, height: 18)
                .background(Color.accentColor.opacity(0.13), in: Circle())
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }

    private func dragTile(_ url: URL) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                Text(kind.dragLabel)
                    .foregroundStyle(.tint)
            }
            Spacer(minLength: 0)
            Image(systemName: "hand.draw").font(.title2).foregroundStyle(.tint)
                .accessibilityHidden(true)
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08), in: shape)
        .overlay(shape.strokeBorder(Color.accentColor.opacity(0.55), style: StrokeStyle(dash: [4, 3])))
        .overlay(ApplicationDragArea(url: url))
        .accessibilityElement(children: .combine)
    }

    private func pathActions(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    copySucceeded = pasteboard.copy(url.path)
                } label: {
                    Text(copySucceeded.map { $0 ? tr("已复制") : tr("复制失败") } ?? tr("复制应用路径"))
                        .frame(maxWidth: .infinity)
                }
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Text(tr("在访达中显示")).frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .task(id: copySucceeded) {
                guard copySucceeded != nil else { return }
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { copySucceeded = nil }
            }
            Text(tr("也可复制路径，在文件选择器中按 ⇧⌘G 后粘贴。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct ApplicationDragArea: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> ApplicationDragSource {
        ApplicationDragSource()
    }

    func updateNSView(_ view: ApplicationDragSource, context: Context) {
        view.url = url
    }
}

/// Drag the actual .app file URL, never a promise, image, or text path.
/// Consuming the first click lets Settings keep keyboard focus.
final class ApplicationDragSource: NSView, NSDraggingSource {
    var url: URL?
    private var start: NSPoint?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { start = nil }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        guard let start, hypot(point.x - start.x, point.y - start.y) >= 3,
              let item = draggingItem(at: convert(point, from: nil)) else { return }
        self.start = nil
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingItem(at center: NSPoint) -> NSDraggingItem? {
        guard let url else { return nil }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(NSRect(x: center.x - 24, y: center.y - 24, width: 48, height: 48),
                              contents: NSApplication.shared.applicationIconImage)
        return item
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
