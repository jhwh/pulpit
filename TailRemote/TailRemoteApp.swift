import SwiftUI

@main
struct TailRemoteApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

private struct RootView: View {
    @StateObject private var session = VNCSession()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--test-remote-gestures") {
                RemoteGestureTestView()
            } else if ProcessInfo.processInfo.arguments.contains("--test-credentials") {
                CredentialTestView()
            } else {
                connectionView
            }
            #else
            connectionView
            #endif
        }
        .environmentObject(session)
        .overlay {
            if phase != .active {
                ZStack { AppTheme.ink.ignoresSafeArea(); PulpitMark() }
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: phase) { _, next in
            if next != .active { session.releaseButtons() }
            if next == .background && session.showsRemoteScreen { session.disconnect() }
        }
        .onDisappear { session.disconnect() }
    }

    @ViewBuilder private var connectionView: some View {
        if session.showsRemoteScreen {
            RemoteDesktopView()
        } else {
            ConnectView()
        }
    }
}
