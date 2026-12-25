import RoyalVNCKit
import SwiftUI

struct ShortcutPalette: View {
    let press: (RemoteKeys) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Mac Shortcuts").font(.headline)
                LazyVGrid(columns: [.init(.flexible()), .init(.flexible())], spacing: 8) {
                    shortcut("Spotlight", "⌘ ␣", .init(.space, modifiers: [.command]))
                    shortcut("Switch Apps", "⌘ ⇥", .init(.tab, modifiers: [.command]))
                    shortcut("Mission Control", "⌃ ↑", .init(.upArrow, modifiers: [.control]))
                    shortcut("Interrupt", "⌃ C", .init(VNCKeyCode(99), modifiers: [.control]))
                    shortcut("Copy", "⌘ C", .command("c"))
                    shortcut("Paste on Mac", "⌘ V", .command("v"))
                    shortcut("Select All", "⌘ A", .command("a"))
                    shortcut("Undo", "⌘ Z", .command("z"))
                    shortcut("Find", "⌘ F", .command("f"))
                    shortcut("Save", "⌘ S", .command("s"))
                    shortcut("New Tab", "⌘ T", .command("t"))
                    shortcut("Address Bar", "⌘ L", .command("l"))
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
