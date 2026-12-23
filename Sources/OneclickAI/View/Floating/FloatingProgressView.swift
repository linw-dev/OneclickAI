import AppKit
import SwiftUI

@MainActor
final class FloatingProgressModel: ObservableObject {
    @Published var title = String(localized: "progress.processing", bundle: .oneclick)
    @Published var text = ""
    @Published var symbolName = "sparkles"
    @Published var showsSpinner = true

    var preferredSize: CGSize {
        let message = displayText
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let measuredWidth = (message as NSString).size(withAttributes: [.font: font]).width
        let width = min(max(measuredWidth + 44, 150), 320)
        return CGSize(width: ceil(width), height: 34)
    }

    var displayText: String {
        if text.isEmpty {
            return title
        }
        return text
    }

    func showProgress(text: String) {
        title = String(localized: "progress.processing", bundle: .oneclick)
        self.text = text
        symbolName = "sparkles"
        showsSpinner = true
    }

    func showHint(text: String) {
        title = String(localized: "progress.hint", bundle: .oneclick)
        self.text = text
        symbolName = "info.circle"
        showsSpinner = false
    }
}

struct FloatingProgressView: View {
    @ObservedObject var model: FloatingProgressModel

    var body: some View {
        HStack(spacing: 7) {
            if model.showsSpinner {
                ProgressView()
                    .controlSize(.small)
                    .tint(.accentColor)
            } else {
                Image(systemName: model.symbolName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text(model.displayText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: model.preferredSize.width, height: model.preferredSize.height)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}
