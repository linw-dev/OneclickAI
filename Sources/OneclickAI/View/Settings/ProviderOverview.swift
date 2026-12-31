import SwiftUI

struct ProviderOverview: View {
    @EnvironmentObject private var registry: AIServiceRegistry
    let list: ProviderSettingsList
    let outcomes: [UUID: ProviderConnectionOutcome]
    let highlight: UUID?
    @ViewState private var groupWidth: CGFloat = 0
    let open: (UUID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if !list.enabled.isEmpty || !list.isFiltering {
                        group(list.enabled, enabled: true)
                    }
                    if !list.disabled.isEmpty {
                        group(list.disabled, enabled: false)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 22)
                .id("provider-list-top")
            }
            .onAppear { if let highlight { proxy.scrollTo(highlight) } }
            .onChange(of: highlight) { id in
                if let id { proxy.scrollTo(id) }
                else { proxy.scrollTo("provider-list-top", anchor: .top) }
            }
        }
    }

    private func group(_ rows: [AIServiceConfig], enabled: Bool) -> some View {
        let movable = enabled && !list.isFiltering && rows.count > 1
        let order = movable ? rows.map(\.id) : []
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text((enabled ? tr("已启用") : tr("未启用")) + "  \(rows.count)")
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if movable || (enabled && list.isFiltering && registry.enabledServices.count > 1) {
                    Text(movable ? tr("拖动调整优先级") : tr("清空搜索后可调整优先级。"))
                        .font(.system(size: 13)).foregroundStyle(Color.settingsMuted)
                }
            }
            if rows.isEmpty {
                Text(tr("选择一个供应商，配置并测试后再启用。"))
                    .font(.system(size: 13)).foregroundStyle(Color.settingsMuted)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { service in
                        ProviderOverviewRow(
                            service: service, outcome: outcomes[service.id],
                            highlighted: highlight == service.id,
                            order: order, width: groupWidth, open: { open(service.id) }
                        )
                        .id(service.id)
                        if service.id != rows.last?.id {
                            Color.settingsLine.frame(height: 1).padding(.horizontal, 16)
                        }
                    }
                }
                .coordinateSpace(name: "provider-rows")
                .background(GeometryReader { geometry in
                    Color.clear.onAppear { groupWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { groupWidth = $0 }
                })
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .settingsSurface()
            }
        }
    }
}

/// Row coordinates belong to the enabled group, including the one-point
/// separator. A cancelled drag or a drop outside the group never edits storage.
struct ProviderReorder {
    static let stride: CGFloat = 60
    let order: [UUID]

    func destination(at point: CGPoint, width: CGFloat, dragging id: UUID) -> Int? {
        guard point.x >= 0, point.x <= width, point.y >= 0,
              point.y < CGFloat(order.count) * Self.stride, let source = order.firstIndex(of: id) else { return nil }
        let target = Int(point.y / Self.stride)
        guard source != target else { return nil }
        return target > source ? target + 1 : target
    }
}

private struct ProviderOverviewRow: View {
    @EnvironmentObject private var registry: AIServiceRegistry
    let service: AIServiceConfig
    let outcome: ProviderConnectionOutcome?
    let highlighted: Bool
    let order: [UUID]
    let width: CGFloat
    let open: () -> Void
    @ViewState private var hovered = false
    @GestureState private var destination: Int?
    private var movable: Bool { !order.isEmpty }
    private var height: CGFloat { ProviderReorder.stride - 1 }

    private var name: String { ProviderSettingsList.name(of: service) }

    @ViewBuilder var body: some View {
        if movable {
            row
                .overlay(alignment: .top) {
                    if let destination, let source = order.firstIndex(of: service.id) {
                        Color.settingsAccent.frame(height: 2)
                            .offset(y: CGFloat(destination - source) * ProviderReorder.stride -
                                        (destination == order.count ? 3 : 0))
                            .allowsHitTesting(false)
                    }
                }
                .zIndex(destination == nil ? 0 : 1)
                .contextMenu {
                    Button(tr("提高优先级")) { shift(-1) }
                        .disabled(registry.enabledServices.first?.id == service.id)
                    Button(tr("降低优先级")) { shift(1) }
                        .disabled(registry.enabledServices.last?.id == service.id)
                }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 0) {
            if movable {
                Image(systemName: "square.grid.3x2.fill")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 11)).foregroundStyle(Color.settingsMuted.opacity(0.80))
                    .frame(width: 30, height: height).contentShape(Rectangle())
                    .gesture(reorderGesture)
                    .help(tr("拖动调整优先级"))
                    .accessibilityHidden(true)
            }
            Button(action: open) {
                HStack(spacing: 12) {
                    identity
                    Spacer(minLength: 8)
                    if service.isEnabled || outcome != nil { status }
                }
                .padding(.leading, movable ? 9 : 39)
                .padding(.trailing, 16)
                .frame(height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityActions {
                if movable {
                    Button(tr("提高优先级")) { shift(-1) }
                    Button(tr("降低优先级")) { shift(1) }
                }
            }
            Toggle(isOn: Binding(
                get: { service.isEnabled },
                set: { registry.setEnabled($0, for: service.id) }
            )) { Text(name) }
            .labelsHidden().toggleStyle(.switch).tint(Color.settingsAccent)
            .accessibilityLabel(name + " · " + service.model)
            Button(action: open) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(hovered ? Color.settingsAccent : Color.settingsMuted)
                    .frame(width: 38, height: height).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .padding(.leading, 12).padding(.trailing, 5)
        .background(highlighted || destination != nil ? Color.settingsSelection : Color.primary.opacity(hovered ? 0.045 : 0))
        .onHover { hovered = $0 }
    }

    private var identity: some View {
        HStack(spacing: 17) {
            ProviderIcon(kind: service.providerKind, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 16, weight: .bold))
                Text(service.model.isEmpty ? tr("未填写模型") : service.model)
                    .font(.system(size: 13)).foregroundStyle(Color.settingsMuted)
                    .truncationMode(.middle)
            }
            .lineLimit(1)
        }
        .help(name + "\n" + service.model)
    }

    private var status: some View {
        let invalid = service.setupIssue != nil
        let title = invalid ? tr("检查配置") : outcome?.label ?? tr("尚未测试")
        return Text(title)
            .font(.system(size: 13).monospacedDigit())
            .foregroundStyle(invalid || outcome == .failed ? Color.orange : Color.settingsMuted)
            .fixedSize()
    }

    private var reorderGesture: some Gesture {
        let plan = ProviderReorder(order: order)
        return DragGesture(minimumDistance: 4, coordinateSpace: .named("provider-rows"))
            .updating($destination) { value, slot, _ in
                slot = plan.destination(at: value.location, width: width, dragging: service.id)
            }
            .onEnded { value in
                if let slot = plan.destination(at: value.location, width: width, dragging: service.id) {
                    move(to: slot)
                }
            }
    }

    private func shift(_ offset: Int) {
        guard let source = order.firstIndex(of: service.id),
              order.indices.contains(source + offset) else { return }
        move(to: offset > 0 ? source + 2 : source - 1)
    }

    private func move(to slot: Int) {
        guard order == registry.enabledServices.map(\.id),
              let source = order.firstIndex(of: service.id) else { return }
        registry.moveEnabled(fromOffsets: IndexSet(integer: source), toOffset: slot)
    }
}
