import SwiftUI

/// A SwiftUI TextField in the conditionally inserted prompt may appear
/// before its window can accept focus. Request the field editor only once
/// the control is attached, and only while this result is still key.
struct ResultPromptField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String?
    var submit: () -> Void

    final class Field: NSTextField, NSTextFieldDelegate {
        var onChange: ((String) -> Void)?
        var onSubmit: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window, window.isKeyWindow,
                      !self.isHiddenOrHasHiddenAncestor, self.currentEditor() == nil,
                      window.makeFirstResponder(self) else { return }
                self.currentEditor()?.selectedRange = NSRange(location: self.stringValue.utf16.count, length: 0)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard (currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
            onChange?(stringValue)
        }

        @objc func sendPrompt() {
            guard (currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
            onChange?(stringValue)
            onSubmit?()
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5)
        field.usesSingleLineMode = true
        field.cell?.sendsActionOnEndEditing = false
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel(tr("修改或更正生成结果"))
        field.delegate = field
        field.target = field
        field.action = #selector(Field.sendPrompt)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.placeholderString = placeholder
        field.onChange = { value in
            if !TextSnapshot.equal(text, value) { text = value }
        }
        field.onSubmit = submit
        if field.currentEditor() == nil && !TextSnapshot.equal(field.stringValue, text) {
            field.stringValue = text
        }
    }
}
