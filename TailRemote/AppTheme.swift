import SwiftUI

extension Color {
    init(rgb value: UInt32) {
        self.init(red: Double(value >> 16 & 255) / 255,
                  green: Double(value >> 8 & 255) / 255,
                  blue: Double(value & 255) / 255)
    }
}

enum AppTheme {
    static let ink = Color(rgb: 0x0C111A)
    static let panel = Color(rgb: 0x161E2A)
    static let panelRaised = Color(rgb: 0x222C3A)
    static let text = Color(rgb: 0xF5F8FF)
    static let muted = Color(rgb: 0xA6B4C7)
    static let accent = Color(rgb: 0x71E5CE)
    static let tailBlue = Color(rgb: 0x7FA8FF)
    static let connected = Color(rgb: 0x56E8A6)
    static let danger = Color(rgb: 0xFF9892)
}

struct PulpitMark: View {
    var body: some View {
        Image(systemName: "rectangle.inset.filled.and.cursorarrow")
            .font(.system(size: 24, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(AppTheme.accent)
            .accessibilityHidden(true)
    }
}

struct PulpitBackground: View {
    var body: some View {
        ZStack {
            AppTheme.ink
            RadialGradient(colors: [Color(rgb: 0x214562).opacity(0.45), .clear],
                           center: UnitPoint(x: 0.21, y: 0.38), startRadius: 0, endRadius: 620)
            RadialGradient(colors: [Color(rgb: 0x17484B).opacity(0.20), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 470)
        }
        .ignoresSafeArea()
    }
}

struct ActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(isEnabled ? Color(rgb: 0x062924) : AppTheme.accent.opacity(0.82))
            .background(isEnabled ? AppTheme.accent : AppTheme.accent.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .opacity(configuration.isPressed ? 0.74 : 1)
    }
}
