import RoyalVNCKit
import SwiftUI
import UIKit

struct RemoteKeyboardBridge: UIViewRepresentable {
    let session: VNCSession
    @Binding var isActive: Bool

    func makeUIView(context: Context) -> RemoteKeyboardTextField {
        let field = RemoteKeyboardTextField()
        field.onText = session.sendText
        field.onStroke = session.press
        field.onDismiss = { isActive = false }
        return field
    }

    func updateUIView(_ field: RemoteKeyboardTextField, context: Context) {
        field.wantsFocus = isActive
        if isActive, !field.isFirstResponder {
            DispatchQueue.main.async { [weak field] in
                guard let field, field.wantsFocus, field.window != nil else { return }
                field.becomeFirstResponder()
            }
        } else if !isActive, field.isFirstResponder {
            field.resignFirstResponder()
        }
    }

    static func dismantleUIView(_ field: RemoteKeyboardTextField, coordinator: ()) {
        field.onDismiss = nil
        field.wantsFocus = false
        field.resignFirstResponder()
    }
}

@MainActor
final class RemoteKeyboardTextField: UITextField, UITextFieldDelegate {
    var onText: ((String) -> Void)?
    var onStroke: ((RemoteKeys) -> Void)?
    var onDismiss: (() -> Void)?
    var wantsFocus = false
    private let hardware = RemoteHardwareKeys()

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        autocapitalizationType = .none
        autocorrectionType = .no
        spellCheckingType = .no
        smartDashesType = .no
        smartQuotesType = .no
        smartInsertDeleteType = .no
        keyboardAppearance = .dark
        inputAssistantItem.leadingBarButtonGroups = []
        inputAssistantItem.trailingBarButtonGroups = []
        accessibilityLabel = "Klawiatura Maca"
        addTarget(self, action: #selector(flushComposedText), for: .editingChanged)
    }

    required init?(coder: NSCoder) { nil }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var local = Set<UIPress>()
        for press in presses {
            guard markedTextRange == nil, let key = press.key, let onStroke,
                  hardware.begin(key, includeText: false, send: onStroke) else {
                local.insert(press)
                continue
            }
        }
        if !local.isEmpty { super.pressesBegan(local, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let local = hardware.unhandled(presses)
        if !local.isEmpty { super.pressesEnded(local, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let local = hardware.unhandled(presses)
        if !local.isEmpty { super.pressesCancelled(local, with: event) }
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        guard action != #selector(paste(_:)) else { return false }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        // Paste only on the remote Mac. Never ask UIKit for the local pasteboard.
        onStroke?(.command("v"))
    }

    override func insertText(_ text: String) {
        // UITextField may discard a raw newline before the editingChanged event.
        if markedTextRange == nil && (text == "\n" || text == "\r" || text == "\r\n") {
            onStroke?(RemoteKeys(.return))
            return
        }
        super.insertText(text)
    }

    override func deleteBackward() {
        if markedTextRange != nil || hasText {
            super.deleteBackward()
        } else {
            onStroke?(RemoteKeys(.delete))
        }
    }

    @objc private func flushComposedText() {
        guard markedTextRange == nil, let value = text, !value.isEmpty else { return }
        text = ""
        onText?(value)
    }

    override func unmarkText() {
        super.unmarkText()
        flushComposedText()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onStroke?(RemoteKeys(.return))
        return false
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        hardware.cancel()
        if wantsFocus { onDismiss?() }
    }
}
