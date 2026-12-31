import KeyboardShortcuts
import SwiftUI

struct ActionPaletteShortcutRow: View {
    @ObservedObject private var manager = HotkeyManager.shared
    @ViewState private var recordingError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(tr("打开动作面板"))
                    .lineLimit(1)
                Spacer(minLength: 4)
                KeyboardShortcuts.Recorder(for: .oneclickAIActionPalette) { shortcut in
                    recordingError = manager.updatePaletteShortcut(shortcut)
                }
                .accessibilityLabel(tr("打开动作面板"))
                Button {
                    recordingError = manager.updatePaletteShortcut(ActionPaletteShortcutBinding.suggested)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help(tr("恢复默认快捷键"))
                .accessibilityLabel(tr("恢复默认快捷键"))
            }
            if let message = recordingError ?? manager.paletteBinding.conflict?.message {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
