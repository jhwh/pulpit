import Combine
import Foundation

struct SavedMac: Codable, Identifiable, Equatable {
    var hostname: String
    var name: String
    var username: String
    var aliases: [String] = []

    var id: String { Self.normalize(hostname) }
    var addresses: Set<String> { Set(([hostname] + aliases).map(Self.normalize)) }

    static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

struct MacImport: Codable {
    let version: Int
    let macs: [SavedMac]
}

@MainActor
final class SavedMacs: ObservableObject {
    @Published private(set) var macs: [SavedMac]
    private let defaults: UserDefaults
    private static let storageKey = "savedMacs.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        macs = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([SavedMac].self, from: $0) } ?? []
    }

    func matching(_ hostname: String) -> SavedMac? {
        // Credential identities are always literal addresses, never names from an import.
        let address = SavedMac.normalize(hostname)
        return macs.first { $0.id == address }
    }

    func remember(hostname: String, username: String, name: String? = nil) {
        guard let host = Tailnet.address(hostname) else { return }
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = macs.firstIndex(where: { $0.id == host }) {
            macs[index].username = user
            if let label, !label.isEmpty { macs[index].name = label }
        } else {
            macs.append(SavedMac(hostname: host, name: label.flatMap { $0.isEmpty ? nil : $0 } ?? host, username: user))
        }
        persist()
    }

    func remove(_ mac: SavedMac) {
        macs.removeAll { $0.id == mac.id }
        persist()
    }

    func seedIfNeeded(_ local: SavedMac?) {
        guard let local, !defaults.bool(forKey: "localMacSeeded") else { return }
        if matching(local.hostname) == nil {
            remember(hostname: local.hostname, username: local.username, name: local.name)
        }
        defaults.set(true, forKey: "localMacSeeded")
    }

    // Only use unambiguous IPv4 entries. Imports may add Macs but may never
    // relabel an existing destination or change the account tied to it.
    func importMacs(_ data: Data) throws {
        guard data.count <= 1_048_576 else { throw ImportError.invalidFile }
        let imported = try JSONDecoder().decode(MacImport.self, from: data)
        guard imported.version == 1, !imported.macs.isEmpty, imported.macs.count <= 256 else {
            throw ImportError.invalidFile
        }
        let records = try imported.macs.map { mac -> SavedMac in
            let addresses = Set(mac.addresses.compactMap(Tailnet.address))
            guard Self.isValid(mac), addresses.count == 1, let ip = addresses.first else {
                throw ImportError.invalidFile
            }
            return SavedMac(hostname: ip, name: mac.name.trimmingCharacters(in: .whitespacesAndNewlines),
                            username: mac.username.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        for mac in records {
            if let index = macs.firstIndex(where: { $0.id == mac.id }) {
                if macs[index].username.isEmpty { macs[index].username = mac.username }
            } else {
                macs.append(mac)
            }
        }
        persist()
    }

    func importPendingFile(at url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        // Bound the read as well as the decoder to avoid loading an arbitrary file.
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try importMacs(handle.read(upToCount: 1_048_577) ?? Data())
        try FileManager.default.removeItem(at: url)
    }

    static func isValid(_ mac: SavedMac) -> Bool {
        func validAddress(_ value: String) -> Bool {
            let address = SavedMac.normalize(value)
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-:")
            return !address.isEmpty && address.count <= 253
                && address.unicodeScalars.allSatisfy { allowed.contains($0) }
        }
        return validAddress(mac.hostname) && mac.aliases.count <= 32
            && mac.aliases.allSatisfy(validAddress)
            && !mac.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && mac.name.count <= 128 && mac.username.count <= 128
            && !mac.name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
            && !mac.username.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(macs) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    enum ImportError: Error { case invalidFile }
}
