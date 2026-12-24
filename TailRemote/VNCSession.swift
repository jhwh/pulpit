import Combine
import CoreGraphics
import Foundation
import OSLog
import QuartzCore
import RoyalVNCKit

enum RemoteConnectionState: Equatable {
    case idle
    case connecting
    case authenticating
    case loadingDesktop
    case connected
    case disconnecting
    case disconnected

    var statusText: String {
        switch self {
        case .idle: return "Gotowe"
        case .connecting: return "Łączenie z Makiem"
        case .authenticating: return "Logowanie na Macu"
        case .loadingDesktop: return "Wczytywanie pulpitu"
        case .connected: return "Połączono"
        case .disconnecting: return "Rozłączanie"
        case .disconnected: return "Rozłączono"
        }
    }
}

@MainActor
final class VNCSession: NSObject, ObservableObject, VNCConnectionDelegate, RemoteCanvasInput {
    @Published private(set) var state: RemoteConnectionState = .idle
    @Published private(set) var framebufferImage: CGImage?
    @Published private(set) var framebufferSize: CGSize = .zero
    @Published private(set) var cursorPoint: CGPoint = .zero
    @Published private(set) var lastError: String?
    @Published private(set) var credentialStorageError: String?
    let clickFeedback = PassthroughSubject<RemoteClickFeedback, Never>()

    private var connection: VNCConnection?
    private var sentAppleCredentials = false
    private var timeout: Task<Void, Never>?
    private let desktopTimeout: Duration
    private var pressedButtons: Set<VNCMouseButton> = []
    private let routeIsAvailable: (String) -> Bool
    private(set) var computerName = ""
    private static let authenticationHint = "Mac nie zaoferował logowania kontem macOS. Włącz Udostępnianie ekranu i zezwól na dostęp swojemu użytkownikowi."

    private var framebuffer: VNCFramebuffer?
    private var username = ""
    private var password = ""
    private let passwordStore: any RemotePasswordStoring
    private var passwordKeyToSave: RemoteCredentialKey?
    private var cursorIsInitialized = false
    private var hasPendingFrame = false
    private var displayLink: CADisplayLink?
    private let startConnection: (VNCConnection) -> Void
    private var connectionStartedAt: CFTimeInterval?
    private let connectionLogger = Logger(subsystem: "TailRemote", category: "Connection")

    init(
        passwordStore: any RemotePasswordStoring = KeychainPasswordStore(),
        routeIsAvailable: @escaping (String) -> Bool = Tailnet.hasRoute(to:),
        desktopTimeout: Duration = .seconds(45),
        startConnection: @escaping (VNCConnection) -> Void = { $0.connect() }
    ) {
        self.passwordStore = passwordStore
        self.routeIsAvailable = routeIsAvailable
        self.desktopTimeout = desktopTimeout
        self.startConnection = startConnection
        super.init()
    }

    var showsRemoteScreen: Bool {
        switch state {
        case .connecting, .authenticating, .loadingDesktop, .connected, .disconnecting:
            return true
        case .idle, .disconnected:
            return false
        }
    }

    func clearError() { lastError = nil }

    func connect(hostname: String, port: UInt16, username: String, password: String,
                 rememberPassword: Bool = false, name: String? = nil) {
        disconnect()
        credentialStorageError = nil
        lastError = nil
        guard routeIsAvailable(hostname) else { lastError = Tailnet.routeHint; return }
        guard !username.isEmpty, !password.isEmpty, username.utf8.count <= 63, password.utf8.count <= 63,
              !username.utf8.contains(0), !password.utf8.contains(0) else {
            lastError = "Wpisz login i hasło Maca. Każde może mieć maksymalnie 63 bajty w UTF-8."
            return
        }
        connectionStartedAt = CACurrentMediaTime()
        computerName = name ?? hostname
        self.username = username
        self.password = password
        passwordKeyToSave = rememberPassword
            ? RemoteCredentialKey(hostname: hostname, port: port, username: username)
            : nil
        let settings = VNCConnection.Settings(
            isDebugLoggingEnabled: false,
            hostname: hostname,
            port: port,
            isShared: true,
            isScalingEnabled: false,
            useDisplayLink: false,
            inputMode: .forwardKeyboardShortcutsIfNotInUseLocally,
            isClipboardRedirectionEnabled: false,
            colorDepth: .depth24Bit,
            frameEncodings: [.zrle, .tight, .zlib, .hextile]
        )

        let connection = VNCConnection(settings: settings)
        connection.delegate = self
        self.connection = connection
        updateState(.connecting)
        armTimeout(.seconds(20))
        startConnection(connection)
    }

    func disconnect() {
        // Detach synchronously. Late callbacks must never affect a replacement session.
        timeout?.cancel()
        timeout = nil
        releaseButtons()
        let previous = connection
        previous?.delegate = nil
        connection = nil
        previous?.disconnect()
        stopDisplayLink()
        framebuffer = nil
        framebufferImage = nil
        framebufferSize = .zero
        cursorPoint = .zero
        cursorIsInitialized = false
        hasPendingFrame = false
        sentAppleCredentials = false
        password = ""
        username = ""
        passwordKeyToSave = nil
        updateState(.disconnected)
        connectionStartedAt = nil
    }

    private func armTimeout(_ duration: Duration) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            guard let self, self.showsRemoteScreen, self.state != .connected else { return }
            self.lastError = self.state == .loadingDesktop
                ? "Mac nie przesłał obrazu. Spróbuj ponownie lub zmniejsz rozdzielczość na Macu."
                : Tailnet.sharingHint
            self.disconnect()
        }
    }

    func movePointer(to point: CGPoint) {
        guard state == .connected, point.x.isFinite, point.y.isFinite else { return }
        cursorPoint = RemoteGeometry.clamp(point, to: framebufferSize)
        cursorIsInitialized = true
        connection?.mouseMove(x: UInt16(cursorPoint.x), y: UInt16(cursorPoint.y))
    }

    func movePointer(viewDelta: CGPoint, viewSize: CGSize, zoomScale: CGFloat = RemoteGeometry.minimumZoomScale) {
        guard state == .connected else { return }
        initializeCursorIfNeeded()
        let framebufferDelta = RemoteGeometry.framebufferDelta(
            fromViewDelta: viewDelta,
            framebufferSize: framebufferSize,
            viewSize: viewSize,
            zoomScale: zoomScale
        )
        movePointer(to: CGPoint(x: cursorPoint.x + framebufferDelta.x, y: cursorPoint.y + framebufferDelta.y))
    }

    func mouseDown(_ button: VNCMouseButton) {
        guard state == .connected, let connection, pressedButtons.insert(button).inserted else { return }
        initializeCursorIfNeeded()
        connection.mouseButtonDown(button, x: UInt16(cursorPoint.x), y: UInt16(cursorPoint.y))
    }

    func mouseUp(_ button: VNCMouseButton) {
        // The canvas can disappear mid-drag while a new frame is loading.
        guard pressedButtons.remove(button) != nil else { return }
        connection?.mouseButtonUp(button, x: UInt16(cursorPoint.x), y: UInt16(cursorPoint.y))
    }

    func releaseButtons() {
        for button in pressedButtons { mouseUp(button) }
    }

    func click(_ button: VNCMouseButton, count: Int = 1) {
        guard !pressedButtons.contains(button) else { return }
        for _ in 0..<max(count, 1) {
            mouseDown(button)
            mouseUp(button)
        }
        if state == .connected, connection != nil {
            clickFeedback.send(RemoteClickFeedback(point: cursorPoint, button: button, count: count))
        }
    }

    func scroll(_ wheel: VNCMouseWheel, steps: UInt32) {
        guard state == .connected else { return }
        initializeCursorIfNeeded()
        connection?.mouseWheel(
            wheel,
            x: UInt16(cursorPoint.x),
            y: UInt16(cursorPoint.y),
            steps: max(steps, 1)
        )
    }

    func sendText(_ text: String) {
        for key in RemoteKeys.text(text) { pressKey(key) }
    }

    func pressKey(_ key: VNCKeyCode) {
        press(RemoteKeys(key))
    }

    func press(_ stroke: RemoteKeys) {
        guard state == .connected, let connection else { return }
        stroke.modifiers.forEach(connection.keyDown)
        connection.keyDown(stroke.key)
        connection.keyUp(stroke.key)
        stroke.modifiers.reversed().forEach(connection.keyUp)
    }

    private func initializeCursorIfNeeded() {
        guard !cursorIsInitialized, framebufferSize.width > 0, framebufferSize.height > 0 else { return }
        cursorPoint = CGPoint(x: framebufferSize.width / 2, y: framebufferSize.height / 2)
        cursorIsInitialized = true
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(displayLinkFired))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 60, preferred: 30)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func displayLinkFired() {
        guard hasPendingFrame, let framebuffer, let image = framebuffer.cgImage else { return }
        hasPendingFrame = false
        framebufferImage = image
        timeout?.cancel()
        timeout = nil
        updateState(.connected)
    }

    private func updateState(_ newState: RemoteConnectionState) {
        guard state != newState else { return }
        state = newState
        if let connectionStartedAt {
            let elapsed = CACurrentMediaTime() - connectionStartedAt
            // Only fixed stage names and elapsed time, never hosts or credentials.
            connectionLogger.info("\(newState.statusText, privacy: .public) after \(elapsed, privacy: .public) seconds")
        }
    }

    private func acceptsCallbacks(from connection: VNCConnection) -> Bool {
        self.connection === connection && state != .disconnecting && state != .disconnected
    }

    private func saveAuthenticatedPassword() {
        defer { password = "" }
        guard let key = passwordKeyToSave, sentAppleCredentials else { return }
        passwordKeyToSave = nil
        do {
            try passwordStore.save(password, for: key)
        } catch {
            credentialStorageError = "Połączono, ale nie udało się zapisać hasła na tym urządzeniu."
        }
    }

    private func adoptFramebuffer(_ framebuffer: VNCFramebuffer) {
        guard self.framebuffer !== framebuffer else { return }
        self.framebuffer = framebuffer
        framebufferSize = framebuffer.cgSize
        framebufferImage = nil
        hasPendingFrame = false
        if cursorIsInitialized {
            cursorPoint = RemoteGeometry.clamp(cursorPoint, to: framebufferSize)
        } else {
            initializeCursorIfNeeded()
        }
        releaseButtons()
        if state == .connected { armTimeout(desktopTimeout) }
        updateState(.loadingDesktop)
    }

    nonisolated func connection(
        _ connection: VNCConnection,
        stateDidChange connectionState: VNCConnection.ConnectionState
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.connection === connection else { return }
            switch connectionState.status {
            case .connecting:
                break
            case .connected:
                guard self.acceptsCallbacks(from: connection) else { return }
                guard self.sentAppleCredentials else {
                    self.lastError = Self.authenticationHint
                    self.disconnect()
                    return
                }
                self.saveAuthenticatedPassword()
                if self.framebufferImage == nil { self.armTimeout(self.desktopTimeout) }
                self.updateState(self.framebufferImage == nil ? .loadingDesktop : .connected)
            case .disconnecting:
                self.updateState(.disconnecting)
                self.stopDisplayLink()
                self.hasPendingFrame = false
            case .disconnected:
                if self.lastError == nil {
                    if let error = connectionState.error as? VNCError, error.isAuthenticationError {
                        self.lastError = self.sentAppleCredentials
                            ? "Logowanie nie powiodło się. Sprawdź konto, hasło Maca i listę użytkowników z dostępem."
                            : Self.authenticationHint
                    } else {
                        self.lastError = self.framebufferImage == nil ? Tailnet.sharingHint : "Połączenie zostało przerwane. Możesz połączyć się ponownie."
                    }
                }
                self.disconnect()
            }
        }
    }

    nonisolated func connection(
        _ connection: VNCConnection,
        credentialFor authenticationType: VNCAuthenticationType,
        completion: @escaping (VNCCredential?) -> Void
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.acceptsCallbacks(from: connection) else {
                completion(nil)
                return
            }

            guard authenticationType == .appleRemoteDesktop, !self.sentAppleCredentials,
                  !self.username.isEmpty, !self.password.isEmpty else {
                self.lastError = Self.authenticationHint
                completion(nil)
                return
            }
            guard self.routeIsAvailable(connection.settings.hostname) else {
                self.lastError = Tailnet.routeHint
                completion(nil)
                return
            }
            self.updateState(.authenticating)
            self.sentAppleCredentials = true
            completion(VNCUsernamePasswordCredential(username: self.username, password: self.password))

        }
    }

    nonisolated func connection(
        _ connection: VNCConnection,
        didCreateFramebuffer framebuffer: VNCFramebuffer
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.acceptsCallbacks(from: connection), self.sentAppleCredentials,
                  connection.framebuffer === framebuffer else { return }
            self.adoptFramebuffer(framebuffer)
        }
    }

    nonisolated func connection(
        _ connection: VNCConnection,
        didResizeFramebuffer framebuffer: VNCFramebuffer
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.acceptsCallbacks(from: connection), self.sentAppleCredentials,
                  connection.framebuffer === framebuffer else { return }
            self.adoptFramebuffer(framebuffer)
        }
    }

    nonisolated func connection(
        _ connection: VNCConnection,
        didUpdateFramebuffer framebuffer: VNCFramebuffer,
        x: UInt16,
        y: UInt16,
        width: UInt16,
        height: UInt16
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.acceptsCallbacks(from: connection), self.sentAppleCredentials,
                  connection.framebuffer === framebuffer else { return }
            self.adoptFramebuffer(framebuffer)
            self.hasPendingFrame = true
            if self.framebufferImage == nil {
                // Present the first available image immediately. Later updates
                // stay coalesced to the display cadence.
                self.displayLinkFired()
                self.startDisplayLink()
            }
        }
    }

    nonisolated func connection(_ connection: VNCConnection, didUpdateCursor cursor: VNCCursor) {
        // macOS Screen Sharing generally expects the client to draw its own pointer.
    }
}
