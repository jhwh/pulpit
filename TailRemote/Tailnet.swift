import Darwin
import Foundation

/// Only connect to literal addresses. A DNS change must not redirect a saved Mac login.
enum Tailnet {
    // IPv4 host order for 100.64.0.0/10.
    private static let tunnelAddresses: ClosedRange<UInt32> = 0x6440_0000...0x647F_FFFF

    static func address(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "100", let second = UInt8(parts[1]),
              (64...127).contains(second), value != "100.100.100.100",
              parts.allSatisfy({ part in UInt8(part).map { String($0) == part } == true }) else {
            return nil
        }
        return value
    }

    /// 100.64/10 is also used by carriers. Check the system's chosen local source
    /// and tunnel immediately before connecting and before giving out credentials.
    /// UDP connect selects a route without sending any datagrams.
    static func hasRoute(to host: String) -> Bool {
        guard address(host) == host else { return false }
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var target = sockaddr_in()
        target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = UInt16(5900).bigEndian
        guard inet_pton(AF_INET, host, &target.sin_addr) == 1 else { return false }
        let result = withUnsafePointer(to: &target) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else { return false }

        var source = sockaddr_in()
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let resolved = withUnsafeMutablePointer(to: &source) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &size)
            }
        }
        guard resolved == 0, source.sin_family == AF_INET,
              tunnelAddresses.contains(UInt32(bigEndian: source.sin_addr.s_addr)),
              source.sin_addr.s_addr != target.sin_addr.s_addr else { return false }

        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return false }
        defer { freeifaddrs(first) }
        var current = interfaces
        while let item = current?.pointee {
            defer { current = item.ifa_next }
            guard let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  item.ifa_flags & UInt32(IFF_UP) != 0,
                  String(cString: item.ifa_name).hasPrefix("utun") else { continue }
            let local = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                $0.pointee.sin_addr.s_addr
            }
            if local == source.sin_addr.s_addr { return true }
        }
        return false
    }

    static let routeHint = "Włącz Tailscale na iPadzie. Sprawdź, czy oba urządzenia są w tej samej sieci Tailscale."
    static let addressHint = "Skopiuj adres IPv4 Maca z Tailscale (100.64.x.x – 100.127.x.x)."
    static let sharingHint = "Sprawdź, czy Mac jest wybudzony i ma włączone Udostępnianie ekranu. Tailscale musi zezwalać na połączenie z portem 5900."

    static func localMac(in info: [String: Any]? = Bundle.main.infoDictionary) -> SavedMac? {
        guard let host = info?["PulpitHost"] as? String, let ip = address(host),
              let user = info?["PulpitUser"] as? String, !user.isEmpty else { return nil }
        return SavedMac(hostname: ip, name: (info?["PulpitName"] as? String).flatMap {
            $0.isEmpty ? nil : $0
        } ?? "MacBook", username: user)
    }
}
