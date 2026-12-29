import KeyboardShortcuts
import SwiftUI

struct ResultFocusShortcutRow: View {
    @ObservedObject private var manager = HotkeyManager.shared
    @ViewState private var recordingError: String?

    var body: some View {
        LabeledContent(tr("聚焦当前结果")) {
            HStack(spacing: 8) {
                KeyboardShortcuts.Recorder(for: .oneclickAIFocusResult) { shortcut in
                    recordingError = manager.updateResultFocusShortcut(shortcut)
                }
                .accessibilityLabel(tr("聚焦当前结果"))
                Button {
                    recordingError = manager.updateResultFocusShortcut(KeyboardShortcuts.Name.oneclickAIFocusResult.defaultShortcut)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help(tr("恢复默认快捷键"))
                .accessibilityLabel(tr("恢复默认快捷键"))
            }
        }
        if let message = recordingError ?? manager.resultFocusBinding.conflict?.message {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(tr("仅在结果窗口显示时生效。清除组合键可停用。"))
                .font(.system(size: 12))
                .foregroundStyle(Color.settingsMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
