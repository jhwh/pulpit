import RoyalVNCKit
import SwiftUI

struct ShortcutPalette: View {
    let press: (RemoteKeys) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Skróty Maca").font(.headline)
                LazyVGrid(columns: [.init(.flexible()), .init(.flexible())], spacing: 8) {
                    shortcut("Spotlight", "⌘ ␣", .init(.space, modifiers: [.command]))
                    shortcut("Aplikacje", "⌘ ⇥", .init(.tab, modifiers: [.command]))
                    shortcut("Okna", "⌃ ↑", .init(.upArrow, modifiers: [.control]))
                    shortcut("Przerwij", "⌃ C", .init(VNCKeyCode(99), modifiers: [.control]))
                    shortcut("Kopiuj", "⌘ C", .command("c"))
                    shortcut("Wklej z Maca", "⌘ V", .command("v"))
                    shortcut("Zaznacz wszystko", "⌘ A", .command("a"))
                    shortcut("Cofnij", "⌘ Z", .command("z"))
                    shortcut("Znajdź", "⌘ F", .command("f"))
                    shortcut("Zapisz", "⌘ S", .command("s"))
                    shortcut("Nowa karta", "⌘ T", .command("t"))
                    shortcut("Adres", "⌘ L", .command("l"))
                }
                HStack(spacing: 5) {
                    key("Esc", .escape)
                    key("Tab", .tab)
                    key("←", .leftArrow)
                    key("↑", .upArrow)
                    key("↓", .downArrow)
                    key("→", .rightArrow)
                    key("↵", .return)
                }
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 434)
        .buttonStyle(.plain)
        .preferredColorScheme(.dark)
    }

    private func shortcut(_ label: String, _ symbol: String, _ stroke: RemoteKeys) -> some View {
        Button { press(stroke) } label: {
            HStack(spacing: 6) {
                Text(label).font(.subheadline)
                Spacer(minLength: 0)
                Text(symbol).font(.subheadline.weight(.medium)).fixedSize().foregroundStyle(AppTheme.accent)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
        }
        .accessibilityLabel(label)
    }

    private func key(_ label: String, _ key: VNCKeyCode) -> some View {
        Button { press(RemoteKeys(key)) } label: {
            Text(label)
                .font(.system(.body, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
        }
    }
}
