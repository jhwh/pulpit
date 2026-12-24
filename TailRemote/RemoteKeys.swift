import RoyalVNCKit
import UIKit

struct RemoteKeys: Equatable {
    let key: VNCKeyCode
    let modifiers: [VNCKeyCode]

    init(_ key: VNCKeyCode, modifiers: [VNCKeyCode] = []) {
        self.key = key
        self.modifiers = modifiers
    }

    static func command(_ letter: Character) -> Self {
        Self(VNCKeyCode(asciiCharacter: letter.asciiValue!), modifiers: [.command])
    }

    /// RFB uses X11 keysyms. Sending a bare U+0142, for example, is not the keysym for ł.
    static func text(_ input: String) -> [VNCKeyCode] {
        let normalized = input.precomposedStringWithCanonicalMapping.replacingOccurrences(of: "\r\n", with: "\n")
        return normalized.unicodeScalars.compactMap { scalar in
            switch scalar.value {
            case 9: return .tab
            case 10, 13: return .return
            case 0...31, 127...159: return nil
            case 32...255: return VNCKeyCode(scalar.value)
            default: return VNCKeyCode(0x01000000 | scalar.value)
            }
        }
    }

    static func hardware(_ code: UIKeyboardHIDUsage, flags: UIKeyModifierFlags, unmodified: String) -> Self? {
        var modifiers: [VNCKeyCode] = []
        if flags.contains(.control) { modifiers.append(.control) }
        if flags.contains(.alternate) { modifiers.append(.option) }
        if flags.contains(.shift) { modifiers.append(.shift) }
        if flags.contains(.command) { modifiers.append(.command) }
        let key: VNCKeyCode
        switch code {
        case .keyboardReturnOrEnter, .keypadEnter: key = .return
        case .keyboardTab: key = .tab
        case .keyboardEscape: key = .escape
        case .keyboardDeleteOrBackspace: key = .delete
        case .keyboardDeleteForward: key = .forwardDelete
        case .keyboardLeftArrow: key = .leftArrow
        case .keyboardRightArrow: key = .rightArrow
        case .keyboardUpArrow: key = .upArrow
        case .keyboardDownArrow: key = .downArrow
        case .keyboardHome: key = .home
        case .keyboardEnd: key = .end
        case .keyboardPageUp: key = .pageUp
        case .keyboardPageDown: key = .pageDown
        case _ where (UIKeyboardHIDUsage.keyboardF1.rawValue...UIKeyboardHIDUsage.keyboardF12.rawValue).contains(code.rawValue):
            key = VNCKeyCode(VNCKeyCode.f1.rawValue + UInt32(code.rawValue - UIKeyboardHIDUsage.keyboardF1.rawValue))
        default:
            // Let UIKit resolve layouts, dead keys and Polish Option combinations.
            guard !flags.intersection([.command, .control]).isEmpty, unmodified.count == 1,
                  let letter = text(unmodified.lowercased()).first else { return nil }
            key = letter
        }
        return Self(key, modifiers: modifiers)
    }
}

/// UIKit repeats composed text itself. Repeat only keys intercepted before UIKit,
/// sending balanced strokes so that losing focus cannot leave a modifier down.
@MainActor
final class RemoteHardwareKeys: NSObject {
    private let delay: Duration
    private var consumed: Set<UIKeyboardHIDUsage> = []
    private var repeating: UIKeyboardHIDUsage?
    private var timer: Task<Void, Never>?

    init(delay: Duration = .milliseconds(450)) {
        self.delay = delay
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(cancel),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    deinit { timer?.cancel() }

    func begin(_ key: UIKey, includeText: Bool, send: @escaping (RemoteKeys) -> Void) -> Bool {
        let flags = key.modifierFlags
        let code = key.keyCode
        let strokes: [RemoteKeys]
        let allowRepeat: Bool
        if let stroke = RemoteKeys.hardware(code, flags: flags, unmodified: key.charactersIgnoringModifiers) {
            strokes = [stroke]
            switch code {
            case .keyboardDeleteOrBackspace, .keyboardDeleteForward, .keyboardLeftArrow, .keyboardRightArrow,
                 .keyboardUpArrow, .keyboardDownArrow, .keyboardPageUp, .keyboardPageDown:
                allowRepeat = flags.intersection([.command, .control]).isEmpty
            default:
                allowRepeat = false
            }
        } else if includeText, flags.intersection([.command, .control]).isEmpty {
            strokes = RemoteKeys.text(key.characters).map { RemoteKeys($0) }
            allowRepeat = true
        } else {
            return false
        }
        guard !strokes.isEmpty else { return false }
        begin(code, repeatable: allowRepeat) { strokes.forEach(send) }
        return true
    }

    func begin(_ code: UIKeyboardHIDUsage, repeatable: Bool, send: @escaping () -> Void) {
        guard consumed.insert(code).inserted else { return }
        stopRepeating()
        send()
        guard repeatable else { return }
        repeating = code
        timer = Task { [delay] in
            do {
                try await Task.sleep(for: delay)
                while !Task.isCancelled {
                    send()
                    try await Task.sleep(for: .milliseconds(50))
                }
            } catch { return }
        }
    }

    @discardableResult
    func end(_ code: UIKeyboardHIDUsage) -> Bool {
        if repeating == code { stopRepeating() }
        return consumed.remove(code) != nil
    }

    func unhandled(_ presses: Set<UIPress>) -> Set<UIPress> {
        presses.filter { press in
            guard let code = press.key?.keyCode else { return true }
            return !end(code)
        }
    }

    @objc func cancel() {
        stopRepeating()
        consumed.removeAll()
    }

    private func stopRepeating() {
        timer?.cancel()
        timer = nil
        repeating = nil
    }
}
