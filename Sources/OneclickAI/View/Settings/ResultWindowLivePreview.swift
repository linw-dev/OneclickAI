import SwiftUI

/// Simulates the global defaults. Neither the active app nor any configured
/// agent, service, hotkey or clipboard handler is part of this view.
struct ResultWindowLivePreview: View {
    enum Scene { case short, long, services }

    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var layout = ResultWindowActionLayout.followMouse.rawValue
    @AppStorage(PreferenceKeys.resultWindowPositionMode) private var position = ResultWindowPositionMode.mouseRight.rawValue
    @AppStorage(PreferenceKeys.resultWindowMaxHeightPercentage) private var height = ResultWindowMaxHeightOption.percent60.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var expanded = true
    @AppStorage(PreferenceKeys.pinResultWindowWhenDisplayed) private var pin = false
    @AppStorage(PreferenceKeys.resultKeyboardFirst) private var keyboardFirst = false
    @AppStorage(PreferenceKeys.resultFloatingDisplayDuration) private var duration = 6.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var scene: Scene
    @ViewState private var rehearsal = ApplicationRehearsal()
    @ViewState private var pointer: CGPoint?
    @ViewState private var lastCenter: CGPoint?
    @ViewState private var localPin: Bool?
    @ViewState private var groupExpanded: Bool?
    @ViewState private var secondSelected = false
    @ViewState private var replay = 0

    init(initialScene: Scene = .short) {
        _scene = ViewState(initialValue: initialScene)
    }

    private let sample = SettingsPreviewExample(agentID: AIAgent.translateID, mode: .showFloatingPanel)
    private var pinned: Bool { localPin ?? pin }
    private var showing: Bool { rehearsal.edit == nil && rehearsal.pane == .result }
    private var output: String {
        switch scene {
        case .short: return sample.output
        case .services: return secondSelected ? tr("设计评审安排在本周五。") : sample.output
        case .long:
            return [
                sample.output,
                tr("请在会前把更新后的方案发给我，我会核对预算。"),
                tr("会上我们会对照两个版本，看看第一次使用时，大家能否找到常用操作。"),
                tr("请准备一段简短的示例文字，并记录使用键盘和鼠标时遇到的问题。"),
                tr("评审结束后，我们会把建议整理到同一份文档里，并标出下周需要优先处理的事项。"),
            ].joined(separator: "\n\n")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            LivePreviewTabs(selection: $scene, items: [
                (.short, tr("短文")), (.long, tr("长文")), (.services, tr("多服务")),
            ])
            GeometryReader { proxy in
                if proxy.size.width > 50, proxy.size.height > 50 { desktop(size: proxy.size) }
            }
        }
        .onChange(of: scene) { _ in reset() }
        .onChange(of: layout) { _ in reset() }
        .onChange(of: position) { _ in reset() }
        .onChange(of: pin) { _ in reset() }
        .onChange(of: height) { _ in
            if scene == .short { scene = .long }
            reset()
        }
        .onChange(of: expanded) { _ in
            scene = .services
            reset()
        }
        .onChange(of: duration) { _ in runTimedSample() }
        .task(id: rehearsal.copied) {
            guard rehearsal.copied else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { rehearsal.finishCopyFeedback() }
        }
        // The sample stays visible on entry. Only replaying it or changing the
        // duration demonstrates auto-close, so idle settings never go blank.
        .task(id: replay) {
            guard replay > 0, duration > 0, !pinned else { return }
            try? await Task.sleep(for: .seconds(min(duration, 30)))
            if !Task.isCancelled, showing, !pinned { rehearsal.select(.source) }
        }
    }

    private func reset() {
        replay = 0
        localPin = nil
        groupExpanded = nil
        secondSelected = false
        rehearsal.run()
    }

    private func runTimedSample() {
        rehearsal.run()
        localPin = nil
        replay += 1
    }

    private func desktop(size: CGSize) -> some View {
        let preview = ResultPreviewLayout(
            size: size, pointerAt: pointer, lastCenter: lastCenter,
            position: ResultWindowPositionMode(rawValue: position) ?? .mouseRight,
            layout: ResultWindowActionLayout(rawValue: layout) ?? .followMouse,
            height: ResultWindowMaxHeightOption(rawValue: height) ?? .percent60, extended: scene != .short
        )
        let paper = preview.document
        let panel = preview.panel
        return ZStack {
            document(compact: paper.height < 198)
                .frame(width: paper.width, height: paper.height)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
                .position(x: paper.midX, y: paper.midY)
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    pointer = CGPoint(x: point.x / size.width, y: point.y / size.height)
                    runTimedSample()
                }
                .help(tr("点按例文左侧或右侧，试用智能停靠"))
            if showing {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.black)
                    .shadow(color: .white, radius: 1)
                    .position(x: preview.pointer.x + 5, y: preview.pointer.y + 7)
                    .allowsHitTesting(false).accessibilityHidden(true)
                result(edge: preview.edge, compact: panel.height < 140)
                    .frame(width: panel.width, height: panel.height)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .background(Color.settingsSurface.opacity(0.88), in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(keyboardFirst ? Color.settingsAccent : .white.opacity(0.45),
                                      lineWidth: keyboardFirst ? 1.5 : 1).allowsHitTesting(false))
                    .shadow(color: .black.opacity(0.21), radius: 14, y: 6)
                    .position(x: panel.midX, y: panel.midY)
            } else {
                Button {
                    if rehearsal.edit != nil { reset() } else { runTimedSample() }
                } label: {
                    Label(rehearsal.edit != nil ? tr("撤销") : tr("试运行"),
                          systemImage: rehearsal.edit != nil ? "arrow.uturn.backward" : "play.fill")
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .position(x: size.width / 2, y: paper.maxY + 32)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: panel)
        .onAppear { remember(panel, in: size) }
        .onChange(of: panel) { remember($0, in: size) }
    }

    private func remember(_ panel: CGRect, in size: CGSize) {
        guard size.width > 0, size.height > 0, position != ResultWindowPositionMode.rememberLast.rawValue else { return }
        lastCenter = CGPoint(x: panel.midX / size.width, y: panel.midY / size.height)
    }

    private static let textIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/TextEdit.app")

    private func document(compact: Bool) -> some View {
        let english = InterfaceLanguage.current == .english
        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(nsImage: Self.textIcon).resizable().frame(width: 19, height: 19)
                Text(verbatim: "TextEdit").font(.system(size: 13, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 30 : 38)
            .overlay(alignment: .leading) {
                HStack(spacing: 6) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 10, height: 10)
                    }
                }
                .padding(.leading, 14).accessibilityHidden(true)
            }
            .background(Color.settingsCanvas)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 9 : 15) {
                    Text(verbatim: english ? "大家好，" : "Hi team,")
                    if rehearsal.edit != .replace {
                        Text(verbatim: sample.input)
                            .padding(.horizontal, 2).padding(.vertical, 1)
                            .background(Color.blue.opacity(rehearsal.edit == nil ? 0.28 : 0))
                    }
                    if rehearsal.edit != nil {
                        Text(verbatim: output).background(Color.green.opacity(0.25))
                    }
                    if !compact || rehearsal.edit != nil {
                        Text(verbatim: english ? "周五见，\nLin" : "See you there,\nLin")
                            .padding(.top, compact ? 0 : 8)
                    }
                }
                .font(.system(size: compact ? 14 : 16))
                .padding(.horizontal, 17).padding(.vertical, compact ? 10 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(rehearsal.edit)
        }
    }

    private func result(edge: ResultPanelActionRailEdge, compact: Bool) -> some View {
        let side = edge == .leading || edge == .trailing
        let stack = side ? AnyLayout(HStackLayout(spacing: 11)) : AnyLayout(VStackLayout(spacing: 7))
        return stack {
            if edge == .leading || edge == .top {
                actions(side: side, compact: compact)
                if side { Divider() }
            }
            VStack(alignment: .leading, spacing: compact ? 8 : 13) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 23, height: 23)
                    Text(tr("翻译")).font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Button {
                        localPin = !pinned
                        replay = 0
                    } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin")
                            .foregroundStyle(pinned ? Color.settingsAccent : .secondary)
                            .frame(width: 23, height: 23)
                    }
                    .accessibilityLabel(pinned ? tr("取消置顶") : tr("置顶窗口"))
                    Button { rehearsal.select(.source) } label: {
                        Image(systemName: "xmark").foregroundStyle(.secondary).frame(width: 23, height: 23)
                    }
                    .accessibilityLabel(tr("关闭"))
                }
                .buttonStyle(.plain)
                ScrollView {
                    VStack(alignment: .leading, spacing: 9) {
                        if scene == .services { serviceRows }
                        else { Text(verbatim: output) }
                    }
                    .font(.system(size: compact ? 14 : 18))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(scene)
            }
            .padding(.horizontal, 2).padding(.top, side && !compact ? 6 : 0)
            if edge == .trailing || edge == .bottom {
                if side { Divider() }
                actions(side: side, compact: compact)
            }
        }
        .padding(compact ? 9 : 12)
    }

    @ViewBuilder private var serviceRows: some View {
        HStack {
            Label(tr("已采用"), systemImage: "checkmark.circle").foregroundStyle(Color.settingsAccent)
            Text(secondSelected ? tr("示例 B") : tr("示例 A"))
        }
        .font(.callout)
        Text(verbatim: output)
        Divider()
        HStack {
            Button {
                groupExpanded = !(groupExpanded ?? expanded)
            } label: {
                Label(secondSelected ? tr("示例 A") : tr("示例 B"),
                      systemImage: (groupExpanded ?? expanded) ? "chevron.down" : "chevron.right")
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Button(tr("采用此结果")) { secondSelected.toggle() }.buttonStyle(.link)
        }
        .font(.callout)
        if groupExpanded ?? expanded {
            Text(verbatim: secondSelected ? sample.output : tr("设计评审安排在本周五。"))
        }
    }

    private func actions(side: Bool, compact: Bool) -> some View {
        let stack = side ? AnyLayout(VStackLayout(spacing: 5)) : AnyLayout(HStackLayout(spacing: 5))
        return stack {
            ForEach(sample.actions, id: \.self) { action in
                let copied = action == .copy && rehearsal.copied
                let title = action == .copy ? tr("复制") : action == .append ? tr("增添") : tr("替换")
                let symbol = action == .copy ? "doc.on.doc" : action == .append ? "text.append" : "arrow.triangle.2.circlepath"
                Button { rehearsal.perform(action) } label: {
                    HStack(spacing: 4) {
                        if !copied { Image(systemName: symbol) }
                        Text(copied ? tr("已模拟") : title).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: compact ? 29 : 34)
                    .foregroundStyle(action == .copy ? .white : Color.primary)
                    .background(action == .copy ? Color.blue : .primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(action == .copy ? tr("仅模拟复制，剪贴板未变") : action.title)
            }
        }
        .frame(width: side ? 86 : nil)
        .layoutPriority(1)
    }
}
