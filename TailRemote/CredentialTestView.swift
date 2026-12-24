#if DEBUG && targetEnvironment(simulator)
@testable import RoyalVNCKit
import SwiftUI

// A separate defaults suite and Keychain service let UI tests exercise the real
// form and persistence across launches without accessing any user's credentials.
struct CredentialTestView: View {
    private static let defaults = UserDefaults(suiteName: "TailRemote.CredentialUITests")!
    private static let store = KeychainPasswordStore(service: "TailRemote.credential-ui-tests")
    private static let key = RemoteCredentialKey(hostname: "100.77.0.5", port: 5900, username: "test-user")
    @Environment(\.scenePhase) private var phase
    @StateObject private var session = makeSession()

    var body: some View {
        Group {
            if session.showsRemoteScreen {
                RemoteDesktopView()
            } else {
                // Don't let the system offer to save or autofill synthetic logins.
                ConnectView(defaults: Self.defaults, localMac: nil,
                            credentials: ConnectionCredentials(store: Self.store, authorize: { true }),
                            passwordContentType: .oneTimeCode)
            }
        }
        .environmentObject(session)
        .defaultAppStorage(Self.defaults)
        .onChange(of: phase) { _, value in
            if value == .background { session.disconnect() }
        }
    }

    private static func makeSession() -> VNCSession {
        if ProcessInfo.processInfo.arguments.contains("--reset-credential-test") {
            defaults.removePersistentDomain(forName: "TailRemote.CredentialUITests")
            try? store.removePassword(for: key)
            if !ProcessInfo.processInfo.arguments.contains("--empty-macs") {
                defaults.set(key.hostname, forKey: "remoteHost")
                defaults.set(key.username, forKey: "remoteUsername")
                let macs = SavedMacs(defaults: defaults)
                macs.remember(hostname: key.hostname, username: key.username, name: "MacBook Pro")
                macs.remember(hostname: "100.77.0.6", username: "other-user", name: "Other Mac")
            }
        }
        return VNCSession(passwordStore: store, routeIsAvailable: { _ in true }) { connection in
            // Simulate successful authentication; never open a network socket.
            connection.delegate?.connection(connection, credentialFor: .appleRemoteDesktop) { credential in
                guard credential != nil else { return }
                connection.delegate?.connection(connection, stateDidChange: .connected)
                Task { @MainActor in
                    guard let frame = try? VNCFramebuffer(
                        logger: connection.logger, size: VNCSize(width: 1280, height: 800),
                        screens: [], pixelFormat: VNCProtocol.PixelFormat(depth: 24),
                        allocator: VNCFramebufferMallocAllocator()) else { return }
                    // A synthetic desktop for UI tests. No recording or network access.
                    let wallpaper = Canvas { context, _ in
                        context.scaleBy(x: 1280 / 390, y: 800 / 241)
                        MacIllustration.wallpaper(&context)
                    }
                    .frame(width: 1280, height: 800)
                    .overlay(alignment: .top) {
                        Text("Pulpit testowy").font(.body.bold()).padding(12)
                            .frame(maxWidth: .infinity).foregroundStyle(.white).background(.black.opacity(0.35))
                    }
                    let renderer = ImageRenderer(content: wallpaper)
                    guard let image = renderer.cgImage else { return }
                    var bytes = Data(count: 1280 * 800 * 4)
                    bytes.withUnsafeMutableBytes { pixels in
                        let context = CGContext(data: pixels.baseAddress, width: 1280, height: 800,
                            bitsPerComponent: 8, bytesPerRow: 1280 * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
                        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1280, height: 800))
                    }
                    frame.update(region: frame.fullRegion, data: &bytes)
                    connection.framebuffer = frame
                    connection.delegate?.connection(connection, didUpdateFramebuffer: frame,
                                                      x: 0, y: 0, width: 1280, height: 800)
                }
            }
        }
    }
}
#endif
