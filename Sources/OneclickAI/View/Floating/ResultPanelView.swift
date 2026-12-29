import AppKit
import SwiftUI

struct ResultPanelView: View {
    @ObservedObject var model: ResultPanelState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var resultWindowActionLayout = ResultWindowActionLayout.followMouse.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var resultWindowExpandGroupsByDefault = true
    private var isInlinePromptFocused: Bool { model.keyboard.editing && model.keyboard.focused }
    @ViewState private var hoveredHeaderAgentID: UUID?
    @Namespace private var adoptedBadgeNamespace
    @Namespace private var headerAgentSelectionNamespace

    private var outerPanelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.outerPanelCornerRadius, style: .continuous)
    }

    private var topAccessoryShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.topAccessoryCornerRadius, style: .continuous)
    }

    var body: some View {
        mainView
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(panelBackground)
            .overlay(alignment: .top, content: topHighlight)
            .overlay(content: panelBorder)
            .clipShape(outerPanelShape)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.88), value: model.serviceGroups.map(\.id))
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.9), value: model.isLoadingExpanded)
            .onAppear(perform: handleAppear)
            .onHover { FloatingPanel.shared.setResultHovering($0) }
            .onChange(of: model.previewField) { _ in
                FloatingPanel.shared.refreshResultLayout(animated: !reduceMotion)
            }
            .onChange(of: isInlinePromptFocused) { FloatingPanel.shared.setPromptFocused($0) }
            .onChange(of: resultWindowActionLayout, perform: handleActionLayoutChange)
            .onChange(of: resultWindowExpandGroupsByDefault, perform: handleExpandGroupsChange)
    }

    private func handleAppear() {
        if model.phase == .completed {
            model.applyCompletedGroupExpansionPreference()
        }
    }

    private func handleActionLayoutChange(_: String) {
        FloatingPanel.shared.applyResultActionLayoutPreference(animated: true)
    }

    private func handleExpandGroupsChange(_: Bool) {
        guard model.phase == .completed else { return }
        model.applyCompletedGroupExpansionPreference()
        FloatingPanel.shared.refreshResultLayout(animated: true)
    }

    private var panelBackground: some View {
        outerPanelShape.fill(.regularMaterial)
    }

    private func topHighlight() -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.03))
            .frame(height: 1)
            .clipShape(RoundedRectangle(cornerRadius: ResultPanelState.outerPanelCornerRadius, style: .continuous))
    }

    private func panelBorder() -> some View {
        outerPanelShape.strokeBorder(
            model.keyboard.focused ? Color.accentColor.opacity(0.62) : Color.primary.opacity(0.14),
            lineWidth: model.keyboard.focused ? 1.5 : 0.8
        ).allowsHitTesting(false)
    }

    @ViewBuilder
    private var mainView: some View {
        if usesSideActionColumn {
            HStack(spacing: 0) {
                if usesLeadingActionColumn {
                    actionSidebar
                    thinVerticalDivider
                }

                mainContentColumn

                if usesTrailingActionColumn {
                    thinVerticalDivider
                    actionSidebar
                }
            }
        } else {
            mainContentColumn
        }
    }

    private var showsExpandedChrome: Bool {
        model.phase == .completed || model.isLoadingExpanded
    }

    private var showsExpandedBody: Bool {
        model.phase == .completed || model.isLoadingExpanded
    }

    private var showsBottomFooter: Bool {
        false
    }

    private var usesSideActionColumn: Bool {
        showsExpandedBody && model.usesSideRailLayout
    }

    private var usesLeadingActionColumn: Bool {
        usesSideActionColumn && model.actionRailEdge == .leading
    }

    private var usesTrailingActionColumn: Bool {
        usesSideActionColumn && model.actionRailEdge == .trailing
    }

    private var usesTopActionBar: Bool {
        showsExpandedBody && model.usesTopActionBarLayout
    }

    private var usesBottomActionBar: Bool {
        showsExpandedBody && model.usesBottomActionBarLayout
    }

    private func actionChromeTransition(for edge: ResultPanelActionRailEdge) -> AnyTransition {
        switch edge {
        case .leading:
            return .move(edge: .leading).combined(with: .opacity)
        case .trailing:
            return .move(edge: .trailing).combined(with: .opacity)
        case .top:
            return .move(edge: .top).combined(with: .opacity)
        case .bottom:
            return .move(edge: .bottom).combined(with: .opacity)
        }
    }

    private func horizontalActionBarAlignment(for edge: ResultPanelActionRailEdge) -> Alignment {
        switch edge {
        case .top:
            return .topLeading
        case .bottom:
            return .bottomLeading
        case .leading, .trailing:
            return .center
        }
    }

    private var mainContentColumn: some View {
        VStack(spacing: 0) {
            if usesTopActionBar {
                horizontalActionBarContainer(edge: .top)
            }

            if showsExpandedChrome {
                header
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            mainContentSection

            if usesBottomActionBar {
                horizontalActionBarContainer(edge: .bottom)
            }
        }
    }

    private var contentVerticalInset: CGFloat {
        model.usesCompletedChromeMetrics ? ResultPanelState.completedVerticalEdgeInset : ResultPanelState.unifiedVerticalEdgeInset
    }

    private var badgeText: String {
        switch model.previewField {
        case .display: tr("替换与增添使用写回内容")
        case .writeBack: tr("写回字段")
        case nil: model.statusText
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 6) {
            if model.phase == .loading {
                ProgressView()
                    .controlSize(.small)
                    .tint(.accentColor)
            } else if model.previewField == .display {
                Image(systemName: "arrow.right.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: model.statusSymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text(badgeText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(model.previewField == .display ? Color.primary : Color.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: ResultPanelState.topAccessoryRowHeight, alignment: .center)
        .background(
            topAccessoryShape
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            topAccessoryShape
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 0.6)
        )
    }

    private var promptButton: some View {
        Button { model.beginPrompt() } label: {
            HStack(spacing: 7) {
                Image(systemName: "square.and.pencil")
                Text(model.inlinePromptText.isEmpty ? (model.inlinePromptPlaceholder ?? "") : model.inlinePromptText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if model.keyboard.focused {
                    Text("/").font(.caption.monospaced())
                } else {
                    ResultFocusKeyHint()
                }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: ResultPanelState.topAccessoryRowHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .background(Color.primary.opacity(0.045), in: topAccessoryShape)
        .disabled(model.pendingWrite != nil)
        .resultFocus(model.keyboard.target == .submit)
        .help(tr("聚焦浮窗后按 / 追问，按 Esc 收起并保留草稿。"))
    }

    private var inlinePromptEditor: some View {
        let send = model.command(.submit)
        let submit = {
            guard !model.inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            send()
            model.keyboard.editing = false
        }
        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isInlinePromptFocused ? Color.accentColor.opacity(0.88) : Color.secondary)

                ResultPromptField(text: $model.inlinePromptText, placeholder: model.inlinePromptPlaceholder, submit: submit)
                    .frame(maxWidth: .infinity, minHeight: 20)

                Button(action: submit) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(
                            model.inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.secondary.opacity(0.9)
                                : Color.accentColor
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(tr("根据你的补充说明重新生成结果"))
                .help(tr("根据你的补充说明重新生成结果"))
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .center)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(isInlinePromptFocused ? 0.14 : 0.10))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isInlinePromptFocused
                            ? Color.accentColor.opacity(0.42)
                            : Color.white.opacity(0.08),
                        lineWidth: isInlinePromptFocused ? 0.95 : 0.7
                    )
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(Color.black.opacity(isInlinePromptFocused ? 0.10 : 0.06), lineWidth: 1.1)
                    .blur(radius: 1.1)
                    .offset(y: 0.6)
                    .mask(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .black.opacity(0.95)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            }
            .overlay {
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(isInlinePromptFocused ? 0.11 : 0.07), lineWidth: 0.9)
                    .blur(radius: 0.8)
                    .offset(y: -0.5)
                    .mask(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.95), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: ResultPanelState.topAccessoryRowHeight, alignment: .center)
        .background(
            topAccessoryShape
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            topAccessoryShape
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
        )
    }

    private var thinHorizontalDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.045))
            .frame(height: 0.5)
    }

    private var thinVerticalDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.045))
            .frame(width: 0.5)
    }

    @ViewBuilder
    private var contentArea: some View {
        contentView
    }

    @ViewBuilder
    private var contentView: some View {
        if let field = model.previewField {
            NativeTextPane(text: model.activeResultText, monospaced: false,
                           label: field == .writeBack ? tr("写回字段") : tr("显示字段"),
                           pointSize: 13, inset: NSSize(width: 5, height: 10))
                .id(field)
                .background(
                    RoundedRectangle(cornerRadius: ResultPanelState.contentContainerCornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        } else if model.serviceGroups.isEmpty {
            textBlock(model.text, emptyFallback: model.phase == .loading ? tr("正在等待首个服务响应…") : tr("暂无结果"))
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    groupedServiceContent
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(ResultPanelState.groupedContentContainerInset)
                .background(
                    RoundedRectangle(cornerRadius: ResultPanelState.contentContainerCornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.10))
                )
                .onAppear {
                    scrollToRequestedGroupIfNeeded(using: proxy, animated: false)
                }
                .onChange(of: model.scrollTargetGroupID) { _ in
                    scrollToRequestedGroupIfNeeded(using: proxy, animated: true)
                }
            }
        }
    }

    private func scrollToRequestedGroupIfNeeded(
        using proxy: ScrollViewProxy,
        animated: Bool
    ) {
        guard let targetID = model.scrollTargetGroupID else { return }

        DispatchQueue.main.async {
            let performScroll = {
                proxy.scrollTo(targetID, anchor: .top)
            }
            if animated, !reduceMotion {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    performScroll()
                }
            } else {
                performScroll()
            }
            model.consumeScrollTargetGroup(id: targetID)
        }
    }

    private var groupedServiceContent: some View {
        LazyVStack(alignment: .leading, spacing: 6) {
            ForEach(model.serviceGroups) { group in
                serviceGroupSection(group)
                    .resultFocus(model.keyboard.target == .adopt(group.id), inset: 1)
                    .id(group.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func textBlock(_ text: String, emptyFallback: String) -> some View {
        Group {
            if text.utf8.count > NativeTextPane.largeResultThreshold {
                NativeTextPane(text: text, monospaced: false, pointSize: 13, inset: NSSize(width: 5, height: 10))
            } else {
                ScrollView {
                    Text(text.isEmpty ? emptyFallback : text)
                        .font(.system(size: 13))
                        .foregroundStyle(text.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: ResultPanelState.contentContainerCornerRadius, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private func serviceGroupSection(
        _ group: ResultPanelServiceGroup,
        fillsAvailableHeight: Bool = false
    ) -> some View {
        let isExpanded = model.expandedServiceGroupIDs.contains(group.id)
        let canAdopt = model.phase == .completed && model.pendingWrite == nil && group.hasOutput
        let isFreshlyAdopted = model.recentlyAdoptedGroupID == group.id

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Button {
                    model.toggleServiceGroupExpansion(id: group.id)
                    FloatingPanel.shared.refreshResultLayout(animated: true)
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? tr("收起 \(group.serviceName) 的结果") : tr("展开 \(group.serviceName) 的结果"))

                adoptionBadge(for: group, canAdopt: canAdopt, isFreshlyAdopted: isFreshlyAdopted)

                Button {
                    model.toggleServiceGroupExpansion(id: group.id)
                    FloatingPanel.shared.refreshResultLayout(animated: true)
                } label: {
                    HStack(spacing: 6) {
                        Text(group.serviceName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if let providerName = group.providerName,
                           !providerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            resultBadge(providerName, tint: .secondary)
                        }

                        if group.isStreaming && !group.isQueued {
                            streamingBadge(active: model.activeServiceGroup?.id == group.id)
                        } else if group.keptPartial {
                            resultBadge(tr("未完成"), tint: .orange)
                                .help(tr("复制、替换或增添时，只会使用已收到的文字。"))
                        }

                        if group.isError {
                            resultBadge(tr("失败"), tint: .orange)
                        }

                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if isExpanded {
                Group {
                    if group.contentText.utf8.count > NativeTextPane.largeResultThreshold {
                        NativeTextPane(text: group.contentText, monospaced: false, label: group.serviceName,
                                       pointSize: 13, inset: NSSize(width: 3, height: 8))
                            .frame(height: model.largeGroupHeight)
                    } else {
                        Text(group.displayText)
                            .font(.system(size: 13))
                            .foregroundStyle(group.isError ? Color.secondary : Color.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(8)
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: ResultPanelState.groupContentCornerRadius, style: .continuous)
                        .fill(Color.white.opacity(group.isError ? 0.05 : 0.07))
                )
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: fillsAvailableHeight ? .infinity : nil,
            alignment: .topLeading
        )
        .padding(.horizontal, ResultPanelState.groupCardHorizontalInset)
        .padding(.vertical, ResultPanelState.groupCardVerticalInset)
        .background(
            RoundedRectangle(cornerRadius: ResultPanelState.groupCardCornerRadius, style: .continuous)
                .fill(
                    group.isPrimary
                        ? Color.accentColor.opacity(isFreshlyAdopted ? 0.14 : 0.08)
                        : Color.white.opacity(0.04)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: ResultPanelState.groupCardCornerRadius, style: .continuous)
                .strokeBorder(
                    group.isPrimary
                        ? Color.accentColor.opacity(isFreshlyAdopted ? 0.42 : 0.18)
                        : Color.white.opacity(0.06),
                    lineWidth: group.isPrimary ? 0.95 : 0.8
                )
        )
        .shadow(
            color: group.isPrimary
                ? Color.accentColor.opacity(isFreshlyAdopted ? 0.16 : 0.08)
                : .clear,
            radius: isFreshlyAdopted ? 12 : 6,
            y: 0
        )
        .scaleEffect(isFreshlyAdopted && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: group.isPrimary)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: isFreshlyAdopted)
    }

    @ViewBuilder
    private func adoptionBadge(
        for group: ResultPanelServiceGroup,
        canAdopt: Bool,
        isFreshlyAdopted: Bool
    ) -> some View {
        if group.isPrimary {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(tr("已采用"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.primary)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(tr("已采用 \(group.serviceName) 的结果"))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                Capsule(style: .continuous)
                    .fill(Color.accentColor.opacity(isFreshlyAdopted ? 0.20 : 0.14))
                    .matchedGeometryEffect(id: "activeServiceGroupBadgeBackground", in: adoptedBadgeNamespace)
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(isFreshlyAdopted ? 0.42 : 0.26), lineWidth: 0.85)
            }
            .shadow(color: Color.accentColor.opacity(isFreshlyAdopted ? 0.22 : 0.10), radius: isFreshlyAdopted ? 10 : 5, y: 0)
            .scaleEffect(isFreshlyAdopted && !reduceMotion ? 1.05 : 1)
        } else if canAdopt {
            Button(action: model.command(.adopt(group.id))) {
                Text(model.keyboard.target == .adopt(group.id) ? tr("按空格采用") : tr("采用此结果"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("采用 \(group.serviceName) 的结果"))
        }
    }

    @ViewBuilder
    private var primaryAction: some View {
        if let title = model.primaryButtonTitle {
            ResultActionButton(title: title, prominent: model.isProminent(.primary), inColumn: usesSideActionColumn,
                               enabled: model.canUseActionButtons, action: model.command(.primary))
                .resultFocus(model.keyboard.target == .primary)
                .accessibilityHint(model.previewField == .display ? tr("替换与增添使用写回内容") : "")
        }
    }

    @ViewBuilder
    private var secondaryAction: some View {
        if let title = model.secondaryButtonTitle {
            ResultActionButton(title: title, prominent: model.isProminent(.secondary), inColumn: usesSideActionColumn,
                               enabled: model.canUseActionButtons, action: model.command(.secondary))
                .resultFocus(model.keyboard.target == .secondary)
                .accessibilityHint(model.previewField == .display ? tr("替换与增添使用写回内容") : "")
        }
    }

    private var copyAction: some View {
        ResultActionButton(title: model.visibleCopyTitle, prominent: model.isProminent(.copy), inColumn: usesSideActionColumn,
                           horizontalWidth: ResultPanelState.horizontalCopyButtonWidth,
                           enabled: model.canCopy, action: model.command(.copy))
            .resultFocus(model.keyboard.target == .copy)
    }

    private var actionRail: some View {
        VStack(spacing: ResultPanelState.actionRailButtonSpacing) {
            copyAction
            secondaryAction
            primaryAction
        }
    }

    private var actionSidebar: some View {
        GeometryReader { proxy in
            let topOffset = model.preferredActionRailTopOffset(for: proxy.size.height)

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: topOffset)

                actionRail

                Spacer(minLength: ResultPanelState.actionRailBottomInset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 0.5)
        .frame(width: model.actionRailSidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(0.03), Color.white.opacity(0.008)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .transition(actionChromeTransition(for: model.actionRailEdge))
    }

    private func writeBackStatus(_ outcome: WriteBackOutcome) -> some View {
        let symbol = switch outcome {
        case .confirmed: "checkmark.circle.fill"
        case .notSent: "info.circle"
        case .unconfirmed: "exclamationmark.triangle.fill"
        }
        return Label {
            Text(outcome.message).foregroundStyle(.primary)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(outcome == .unconfirmed ? Color.orange : Color.secondary)
        }
        .font(.system(size: 11.5, weight: .medium))
        .help(outcome.message)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: ResultPanelState.writeBackRowHeight, alignment: .leading)
    }

    private var mainContentSection: some View {
        VStack(alignment: .leading, spacing: model.usesCompletedChromeMetrics ? 6 : (showsExpandedBody ? 4 : 0)) {
            if model.extraWriteBackHeight > 0, let outcome = model.writeBackOutcome {
                writeBackStatus(outcome)
            }
            Group {
                if model.keyboard.showsHints && !model.keyboard.editing && model.displayedActionEdge != nil
                    && model.previewField == nil && model.writeBackOutcome != .unconfirmed {
                    shortcutHints
                        .frame(maxWidth: .infinity, minHeight: ResultPanelState.topAccessoryRowHeight)
                } else if model.showsInlinePromptEditor {
                    if model.keyboard.editing { inlinePromptEditor } else { promptButton }
                } else if model.previewField != nil {
                    HStack(spacing: 6) {
                        statusBadge.help(badgeText)
                        Spacer(minLength: 0)
                        Picker(tr("预览字段"), selection: Binding(
                            get: { model.previewField ?? .display },
                            set: { model.preview($0) }
                        )) {
                            Text(tr("展示内容")).tag(ResultPanelState.OutputField.display)
                            Text(tr("写回内容")).tag(ResultPanelState.OutputField.writeBack)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .resultFocus(model.keyboard.target == .toggleField)
                        .controlSize(.small)
                        .fixedSize()
                        .help(tr("复制当前显示的字段。替换和增添始终使用写回字段。"))
                        .accessibilityHint(tr("复制当前显示的字段。替换和增添始终使用写回字段。"))
                    }
                } else if let outcome = model.writeBackOutcome {
                    writeBackStatus(outcome)
                        .frame(minHeight: ResultPanelState.topAccessoryRowHeight)
                } else {
                    statusBadge
                }
            }
            .frame(maxWidth: .infinity, alignment: showsExpandedBody ? .leading : .center)

            if showsExpandedBody {
                contentArea
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, model.mainContentTopInset)
        .padding(.bottom, usesBottomActionBar ? 0 : contentVerticalInset)
        .padding(.trailing, usesTrailingActionColumn ? ResultPanelState.leadingRailContentLeadingInset : ResultPanelState.unifiedHorizontalEdgeInset)
        .padding(.leading, usesLeadingActionColumn ? ResultPanelState.leadingRailContentLeadingInset : ResultPanelState.unifiedHorizontalEdgeInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var shortcutHints: some View {
        HStack(spacing: 12) {
            ForEach([ResultPanelState.Command.copy, .secondary, .primary].compactMap(model.keyBinding), id: \.self) { binding in
                if !HotkeyManager.shared.conflictsWithGlobalShortcut(binding.shortcut)
                    && (binding == .copy || model.canUseActionButtons) {
                    HStack(spacing: 4) {
                        Text(binding == .copy ? tr("复制") : binding == .replace ? tr("回填替换") : tr("增添"))
                        Text(binding.shortcut.description)
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .lineLimit(1)
        .font(.system(size: 11))
        .minimumScaleFactor(0.85)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 24)
        .background(Color.accentColor.opacity(0.09), in: topAccessoryShape)
        .allowsHitTesting(false)
    }

    private var horizontalActionButtons: some View {
        HStack(spacing: ResultPanelState.horizontalActionBarSpacing) {
            copyAction
            secondaryAction
            primaryAction
        }
        .frame(height: ResultPanelState.horizontalActionButtonHeight)
    }

    private func horizontalActionBar(edge: ResultPanelActionRailEdge) -> some View {
        GeometryReader { proxy in
            let contentWidth = min(
                model.horizontalActionBarContentWidth,
                max(proxy.size.width - ResultPanelState.unifiedHorizontalEdgeInset * 2, 0)
            )
            let leadingOffset = model.preferredHorizontalActionBarLeadingOffset(
                for: proxy.size.width,
                contentWidth: contentWidth
            )

            ZStack(alignment: horizontalActionBarAlignment(for: edge)) {
                horizontalActionButtons
                    .padding(.horizontal, ResultPanelState.horizontalActionBarHorizontalPadding)
                    .frame(width: contentWidth, alignment: .leading)
                    .padding(.vertical, ResultPanelState.horizontalActionBarVerticalInset)
                    .offset(x: leadingOffset)
                    .transition(actionChromeTransition(for: edge))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: horizontalActionBarAlignment(for: edge))
        }
        .frame(height: ResultPanelState.horizontalActionBarHeight)
    }

    private func horizontalActionBarContainer(edge: ResultPanelActionRailEdge) -> some View {
        VStack(spacing: 0) {
            if edge == .top {
                horizontalActionBar(edge: edge)
                    .padding(.vertical, ResultPanelState.horizontalActionBarEdgeInset)

                thinHorizontalDivider
                    .transition(.opacity)
            } else {
                horizontalActionBar(edge: edge)
                    .padding(.vertical, ResultPanelState.horizontalActionBarEdgeInset)
            }
        }
        .transition(actionChromeTransition(for: edge))
    }

    private func streamingBadge(active: Bool) -> some View {
        HStack(spacing: 4) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.8)
            Text(active ? tr("当前预览") : tr("响应中"))
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(active ? Color.accentColor : Color.secondary)
        .help(active ? tr("生成中只能复制已收到的文字。停止生成后可写回。") : tr("响应中"))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
    }

    private func resultBadge(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.12))
            )
    }

    private var closeTitle: String {
        if model.isPinned { return tr("关闭") }
        return model.phase == .loading ? tr("取消并关闭 (Esc)") : tr("关闭 (Esc)")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Group {
                if model.keyboard.showsHints && !model.keyboard.editing
                    && (model.previewField != nil || model.writeBackOutcome == .unconfirmed) {
                    shortcutHints.frame(height: 24)
                } else {
                    headerAgentSwitcher
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if model.phase == .loading, model.actionsEnabled {
                Button(action: model.command(.stop)) {
                    Label(tr("停止"), systemImage: "stop.fill").font(.caption)
                }
                .resultFocus(model.keyboard.target == .stop)
                .help(tr("停止生成，保留当前结果"))
            }

            Button(action: model.command(.pin)) {
                Image(systemName: model.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.isPinned ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .resultFocus(model.keyboard.target == .pin)
            .accessibilityLabel(model.isPinned ? tr("取消置顶") : tr("置顶窗口"))
            .help(model.isPinned ? tr("取消置顶") : tr("置顶窗口"))

            Button(action: model.onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .resultFocus(model.keyboard.target == .close)
            .accessibilityLabel(closeTitle)
            .help(closeTitle)
        }
        .padding(.horizontal, 8)
        .padding(.top, model.headerTopInset)
        .padding(.bottom, model.headerBottomInset)
    }

    @ViewBuilder
    private var headerAgentSwitcher: some View {
        if model.phase == .completed,
           model.agentOptions.count > 1,
           let selectedAgentID = model.selectedAgentID,
           model.onAgentSelected != nil {
            let menuID = model.snapshotID
            let hint = tr("用原选区发起新请求，并将此 Agent 设为该应用的首选。")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    ForEach(model.agentOptions) { option in
                        if option.id == selectedAgentID {
                            headerAgentChip(title: option.name, isSelected: true, isHovered: false, isInteractive: false)
                                .accessibilityAddTraits(.isSelected)
                        } else {
                            Button {
                                model.runAgent(option.id, from: menuID)
                            } label: {
                                headerAgentChip(title: option.name, isSelected: false,
                                                isHovered: hoveredHeaderAgentID == option.id, isInteractive: true)
                            }
                            .buttonStyle(.plain)
                            .help(hint)
                            .accessibilityHint(hint)
                            .onHover { hovered in
                                if hovered || hoveredHeaderAgentID == option.id {
                                    hoveredHeaderAgentID = hovered ? option.id : nil
                                }
                            }
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)

                HStack(spacing: 8) {
                    Text(headerAgentDisplayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .help(headerAgentDisplayName)
                        .accessibilityAddTraits(.isSelected)
                    Menu(tr("换个 Agent 运行")) {
                        ForEach(model.agentOptions) { option in
                            if option.id != selectedAgentID {
                                Button(option.name) { model.runAgent(option.id, from: menuID) }
                                    .accessibilityHint(hint)
                            }
                        }
                    }
                    .controlSize(.small)
                    .fixedSize()
                    .help(hint)
                    .accessibilityLabel(tr("换个 Agent 运行"))
                    .accessibilityHint(hint)
                }
                .padding(.leading, 6)
            }
        } else {
            headerAgentChip(
                title: headerAgentDisplayName,
                isSelected: false,
                isHovered: false,
                isInteractive: false
            )
        }
    }

    private var headerAgentDisplayName: String {
        if let selectedAgentID = model.selectedAgentID,
           let option = model.agentOptions.first(where: { $0.id == selectedAgentID }) {
            return option.name
        }
        return model.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("结果") : model.title
    }

    private func headerAgentChip(
        title: String,
        isSelected: Bool,
        isHovered: Bool,
        isInteractive: Bool
    ) -> some View {
        Text(title)
            .font(.system(size: 12.5, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(backgroundFillColor(isSelected: isSelected, isHovered: isHovered, isInteractive: isInteractive))
                    .overlay {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                                .matchedGeometryEffect(
                                    id: "headerAgentSelectionBackground",
                                    in: headerAgentSelectionNamespace,
                                    properties: .frame,
                                    anchor: .center,
                                    isSource: true
                                )
                        }
                    }
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        borderColor(isSelected: isSelected, isHovered: isHovered, isInteractive: isInteractive),
                        lineWidth: isSelected ? 0.85 : 0.7
                    )
            )
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84), value: isSelected)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isHovered)
    }

    private func backgroundFillColor(isSelected: Bool, isHovered: Bool, isInteractive: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isInteractive && isHovered {
            return Color.accentColor.opacity(0.08)
        }
        return Color.white.opacity(isInteractive ? 0.048 : 0.055)
    }

    private func borderColor(isSelected: Bool, isHovered: Bool, isInteractive: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.28)
        }
        if isInteractive && isHovered {
            return Color.accentColor.opacity(0.18)
        }
        return Color.white.opacity(0.06)
    }
}

private struct ResultFocusKeyHint: View {
    @ObservedObject private var manager = HotkeyManager.shared

    var body: some View {
        if let key = manager.resultFocusShortcutDescription {
            Text(tr("聚焦")).font(.caption)
            Text(key).font(.caption.monospaced()).fixedSize()
        }
    }
}

private extension View {
    func resultFocus(_ active: Bool, inset: CGFloat = -2) -> some View {
        overlay {
            if active {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .inset(by: inset)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1)
                    )
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
