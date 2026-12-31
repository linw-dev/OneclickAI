import SwiftUI

struct CredentialStatus<Item: SecuredConfiguration>: ViewModifier {
    @ObservedObject var store: SecureConfigurations<Item>

    func body(content: Content) -> some View {
        if store.isDamaged {
            SettingsEmptyStateView(
                title: tr("此页已暂停编辑"),
                systemImage: "exclamationmark.triangle",
                message: CredentialError.damagedPreferences.localizedDescription
            )
        } else {
            editor(content)
        }
    }

    private func editor(_ content: Content) -> some View {
        VStack(spacing: 10) {
            if store.isSaving {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(tr("正在更新登录钥匙串…"))
                    Spacer()
                }
            } else if let issue = store.storageIssue ?? store.blockingIssue?.localizedDescription {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(issue + (store.needsMigration ? tr(" 已保留旧配置，迁移成功前暂停使用。") : ""))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if store.needsMigration {
                        Button(tr("重新迁移")) { Task { await store.migrateIfNeeded() } }
                    } else {
                        Button(tr("关闭")) { store.dismissIssue() }
                    }
                }
            }
            content.disabled(!store.canEdit)
        }
    }
}

struct CredentialEditor: View {
    let title: String
    let reference: CredentialReference?
    let endpoint: String
    let isPendingMigration: Bool
    /// Providers collapse saved keys and pause requests while a replacement is unsaved.
    var draftChanged: ((Bool) -> Void)? = nil
    let save: (String?) async throws -> Bool
    @ViewState private var editing = false
    @ViewState private var draft = ""
    @ViewState private var issue: String?
    @ViewState private var confirmDelete = false
    @ViewState private var isSaving = false
    @ViewState private var didSave = false

    var body: some View {
        field.onChange(of: draft.isEmpty) { empty in draftChanged?(!empty) }
    }

    @ViewBuilder private var field: some View {
        if isPendingMigration {
            Label(tr("待迁移至钥匙串"), systemImage: "clock")
        } else if draftChanged != nil, let reference, reference.matches(endpoint), !editing, draft.isEmpty {
            HStack(spacing: 12) {
                Spacer()
                Label(tr("已关联本机钥匙串"), systemImage: "key.fill").foregroundStyle(.secondary)
                Button(tr("更换…")) { editing = true }
            }
        } else {
            editor
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Keep a full-width editor when replacement adds Cancel and Remove.
            let layout = reference == nil
                ? AnyLayout(HStackLayout(spacing: 8))
                : AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            layout {
                SecureField(title, text: $draft,
                            prompt: Text(reference == nil ? tr("未设置") : tr("输入新值")).foregroundColor(.secondary))
                    .textContentType(.password)
                    .settingsInput(invalid: issue != nil || reference?.matches(endpoint) == false)
                    .onChange(of: draft) { value in
                        issue = nil
                        if !value.isEmpty { didSave = false }
                    }
                HStack(spacing: 8) {
                    Button(tr("保存到钥匙串")) { commit(draft.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if editing {
                        Button(tr("取消")) {
                            draft = ""
                            issue = nil
                            editing = false
                        }
                    }
                    if reference != nil {
                        Button(tr("移除"), role: .destructive) { confirmDelete = true }
                            .alert(tr("从钥匙串移除\(title)？"), isPresented: $confirmDelete) {
                                Button(tr("移除"), role: .destructive) { commit(nil) }
                                Button(tr("取消"), role: .cancel) {}
                            } message: { Text(tr("不会撤销供应商端的凭据。")) }
                    }
                }
                .buttonStyle(SettingsActionStyle())
                .fixedSize(horizontal: true, vertical: false)
            }
            .disabled(isSaving)
            if let issue {
                Text(issue).font(.caption).foregroundStyle(.red)
            } else if let reference, !reference.matches(endpoint) {
                Text(CredentialError.changedDestination.localizedDescription).font(.caption).foregroundStyle(.orange)
            } else if !draft.isEmpty {
                Text(tr("尚未保存，离开此配置会丢弃输入。")).font(.caption).foregroundStyle(.orange)
            } else if reference != nil {
                Label(didSave ? tr("保存成功") : tr("已关联本机钥匙串"), systemImage: "key.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func commit(_ value: String?) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                if try await save(value) {
                    draft = ""
                    issue = nil
                    didSave = true
                    editing = false
                }
            } catch { issue = error.localizedDescription }
        }
    }
}

/// Resolve by stable identity for every access. SwiftUI may ask a disappearing
/// field for its value after the list has moved or deleted the original row.
extension Binding {
    @MainActor
    func element<Row: Identifiable & Sendable>(_ original: Row) -> Binding<Row> where Value == [Row] {
        Binding<Row>(
            get: { wrappedValue.first(where: { $0.id == original.id }) ?? original },
            set: { value in
                guard let i = wrappedValue.firstIndex(where: { $0.id == original.id }) else { return }
                wrappedValue[i] = value
            }
        )
    }
}
