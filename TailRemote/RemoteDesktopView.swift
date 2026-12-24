import RoyalVNCKit
import SwiftUI

struct RemoteDesktopView: View {
    @EnvironmentObject private var session: VNCSession
    @Environment(\.scenePhase) private var phase
    @AppStorage("directTouch") private var directTouch = UIDevice.current.userInterfaceIdiom == .pad
    @State private var keyboardIsVisible = false
    @State private var toolbarIsVisible = true
    @State private var showsGestures = false
    private enum Panel { case shortcuts, options }
    @State private var visiblePanel: Panel?
    @State private var fitID = 0
    @State private var zoomID = 0
    @AppStorage("showPortraitTrackpad") private var showPad = true

    var body: some View {
        Group {
            if session.framebufferImage != nil {
                desktop
            } else {
                VStack(spacing: 22) {
                    ProgressView().tint(AppTheme.accent).controlSize(.large)
                    Text(session.computerName).font(.title2.bold())
                    Text(session.state.statusText).foregroundStyle(AppTheme.muted)
                    Button("Anuluj", action: session.disconnect)
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("disconnect")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PulpitBackground())
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(AppTheme.text)
        .tint(AppTheme.accent)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showsGestures) {
            NavigationStack {
                List { GestureHelp() }.navigationTitle("Sterowanie")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Gotowe") { showsGestures = false }
                        }
                    }
            }
        }
    }

    private var desktop: some View {
        GeometryReader { geo in
            let padHeight = RemoteGeometry.trackpadHeight(view: geo.size, framebuffer: session.framebufferSize)
            VStack(spacing: 0) {
                if let error = session.credentialStorageError {
                    Text(error).font(.footnote).foregroundStyle(AppTheme.danger).padding(6)
                }
                RemoteCanvasView(session: session, directTouch: directTouch, fitID: fitID,
                                 zoomID: zoomID, typing: keyboardIsVisible,
                                 hardwareEnabled: phase == .active && !showsGestures && visiblePanel == nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("remote-desktop")
                    .accessibilityLabel("Pulpit Maca")
                if toolbarIsVisible {
                    toolbar(width: geo.size.width).padding(.bottom, 6)
                    if showPad && !keyboardIsVisible && padHeight > 0 {
                        PortraitTrackpad(session: session).frame(height: padHeight)
                    }
                }
            }
            .accessibilityHidden(visiblePanel != nil)
            .overlayPreferenceValue(PanelAnchor.self) { target in
                if let target, let panel = visiblePanel {
                    GeometryReader { proxy in
                        panelOverlay(panel, anchor: proxy[target], width: proxy.size.width)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !toolbarIsVisible {
                    Button { toolbarIsVisible = true } label: {
                        Image(systemName: "ellipsis").font(.headline)
                            .frame(width: 46, height: 46).background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Pokaż pasek narzędzi")
                    .accessibilityIdentifier("show-tools")
                    .padding(8)
                }
            }
            .background {
                RemoteKeyboardBridge(session: session, isActive: $keyboardIsVisible)
                    .frame(width: 1, height: 1).opacity(0.01)
            }
        }
    }

    private func toolbar(width: CGFloat) -> some View {
        HStack(spacing: width > 630 ? 7 : 0) {
            if width > 855 {
                HStack(spacing: 9) {
                    Circle().fill(AppTheme.connected).frame(width: 7, height: 7)
                    Text(session.computerName).font(.subheadline.weight(.medium)).lineLimit(1)
                        .frame(maxWidth: 158)
                }.padding(.horizontal, 10)
                separator
            }
            tool("Klawiatura", "keyboard", "remote-keyboard", active: keyboardIsVisible) {
                keyboardIsVisible.toggle()
            }
            tool(directTouch ? "Dotyk" : "Gładzik", directTouch ? "hand.tap" : "rectangle.and.hand.point.up.left",
                 "touch-mode", active: !directTouch) {
                directTouch.toggle()
            }
            .accessibilityHint("Przełącza tryb między dotykiem i gładzikiem")
            if width > 460 {
                tool("Prawy przycisk", "cursorarrow.click.2", "secondary-click") { session.click(.right) }
                tool("Powiększ przy kursorze", "plus.magnifyingglass", "zoom") { zoomID += 1 }
                tool("Dopasuj pulpit", "arrow.down.right.and.arrow.up.left", "fit") { fitID += 1 }
            }
            if width > 590 {
                separator
                keyButton("esc", .escape)
                keyButton("tab", .tab)
            }
            tool("Skróty Maca", "command", "shortcuts", active: visiblePanel == .shortcuts) {
                visiblePanel = .shortcuts
            }
            .anchorPreference(key: PanelAnchor.self, value: .bounds) { visiblePanel == .shortcuts ? $0 : nil }
            tool("Opcje pulpitu", "ellipsis.circle", "tools", active: visiblePanel == .options) {
                visiblePanel = .options
            }
            .anchorPreference(key: PanelAnchor.self, value: .bounds) { visiblePanel == .options ? $0 : nil }
            if width > 460 { separator }
            Button(role: .destructive) {
                keyboardIsVisible = false
                session.disconnect()
            } label: {
                glyph("power").foregroundStyle(AppTheme.danger)
            }
            .accessibilityLabel("Rozłącz")
            .accessibilityIdentifier("disconnect")
        }
        .buttonStyle(.plain)
        .font(.system(size: 19, weight: .medium))
        .padding(5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay { Capsule().stroke(.white.opacity(0.12)) }
        .frame(maxWidth: .infinity)
    }

    // Keep the controls in the same coordinate space as their buttons. On iPad
    // the keyboard, orientation and window size can all change during a session.
    private func panelOverlay(_ panel: Panel, anchor: CGRect, width: CGFloat) -> some View {
        let panelWidth = max(1, min(panel == .options ? 292 : 458, width - 24))
        let x = max(12, min(width - panelWidth - 12, anchor.midX - panelWidth / 2))
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.13)
                .contentShape(Rectangle())
                .onTapGesture { visiblePanel = nil }
                .accessibilityLabel("Zamknij panel")
                .accessibilityAddTraits(.isButton)
            Group {
                if panel == .shortcuts {
                    ShortcutPalette { stroke in
                        session.press(stroke)
                        visiblePanel = nil
                    }
                } else {
                    ViewThatFits(in: .vertical) {
                        options(width: width).fixedSize(horizontal: false, vertical: true)
                        ScrollView { options(width: width) }
                    }
                }
            }
            .frame(width: panelWidth)
            .background(AppTheme.panel)
            .clipShape(shape)
            .overlay { shape.stroke(.white.opacity(0.14)).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.32), radius: 16, y: 6)
            .frame(height: max(1, anchor.minY - 18), alignment: .bottom)
            .offset(x: x, y: 8)
            .accessibilityAction(.escape) { visiblePanel = nil }
        }
    }

    private func options(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if width <= 460 {
                option("Powiększ przy kursorze", "plus.magnifyingglass") { zoomID += 1 }
                option("Dopasuj pulpit", "arrow.down.right.and.arrow.up.left") { fitID += 1 }
                option("Prawy przycisk", "cursorarrow.click.2") { session.click(.right) }
                Divider()
            }
            Toggle("Gładzik w pionie", isOn: $showPad).frame(minHeight: 44)
            Divider()
            option("Jak sterować", "questionmark.circle") {
                keyboardIsVisible = false
                showsGestures = true
            }
            option("Ukryj pasek", "rectangle.compress.vertical") { toolbarIsVisible = false }
        }
        .font(.body)
        .padding(18)
    }

    private func option(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button {
            visiblePanel = nil
            action()
        } label: {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var separator: some View { Capsule().fill(.white.opacity(0.18)).frame(width: 1, height: 22) }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol).frame(width: 46, height: 44).contentShape(Rectangle())
    }

    private func keyButton(_ label: String, _ key: VNCKeyCode) -> some View {
        Button { session.pressKey(key) } label: {
            Text(label).font(.system(.body, design: .monospaced)).frame(width: 46, height: 44)
                .contentShape(Rectangle())
        }
    }

    private func tool(_ label: String, _ icon: String, _ id: String, active: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            glyph(icon)
                .foregroundStyle(active ? AppTheme.accent : AppTheme.text)
                .background(active ? AppTheme.accent.opacity(0.14) : Color.clear, in: Circle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

private struct PanelAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}
