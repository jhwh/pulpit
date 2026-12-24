import Combine
import Foundation
import Network

/// A one-shot check of the selected Mac. No password, version response or login attempt.
@MainActor
final class ScreenSharingProbe: ObservableObject {
    enum Status: Equatable {
        case idle, checking, available, failed(String)
    }

    @Published private(set) var status = Status.idle
    private var connection: NWConnection?
    private var timeout: Task<Void, Never>?

    func reset() { finish(.idle) }

    func check(_ input: String) {
        reset()
        guard let host = Tailnet.address(input) else { return finish(.failed(Tailnet.addressHint)) }
        guard Tailnet.hasRoute(to: host) else { return finish(.failed(Tailnet.routeHint)) }

        status = .checking
        let socket = NWConnection(host: NWEndpoint.Host(host), port: 5900, using: .tcp)
        connection = socket
        socket.stateUpdateHandler = { [weak self, weak socket] state in
            Task { @MainActor in
                guard let self, let socket, self.connection === socket else { return }
                switch state {
                case .ready:
                    socket.receive(minimumIncompleteLength: 12, maximumLength: 12) { [weak self, weak socket] data, _, _, _ in
                        Task { @MainActor in
                            guard let self, let socket, self.connection === socket else { return }
                            if data?.starts(with: "RFB ".utf8) == true {
                                self.finish(.available)
                            } else {
                                self.finish(.failed("Mac odpowiada, ale usługa nie zgłosiła protokołu udostępniania ekranu."))
                            }
                        }
                    }
                case .failed(.posix(.ECONNREFUSED)):
                    self.finish(.failed("Mac odrzucił połączenie. Włącz Udostępnianie ekranu w ustawieniach macOS."))
                case .failed, .waiting:
                    self.finish(.failed(Tailnet.sharingHint))
                default: break
                }
            }
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            self?.finish(.failed(Tailnet.sharingHint))
        }
        socket.start(queue: .main)
    }

    private func finish(_ newStatus: Status) {
        timeout?.cancel()
        timeout = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        status = newStatus
    }
}
