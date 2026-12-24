import XCTest
@testable import TailRemote

@MainActor
final class SavedMacsTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "SavedMacsTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func data(_ macs: [SavedMac]) throws -> Data {
        try JSONEncoder().encode(MacImport(version: 1, macs: macs))
    }

    func testAccountsStayWithTheirMacAfterRelaunch() async {
        let store = SavedMacs(defaults: defaults)
        store.remember(hostname: "100.78.1.1", username: "first")
        store.remember(hostname: "100.78.1.2", username: "second")
        store.remember(hostname: "100.78.1.1", username: "updated")
        let reopened = SavedMacs(defaults: defaults)
        XCTAssertEqual(reopened.matching("100.78.1.1")?.username, "updated")
        XCTAssertEqual(reopened.matching("100.78.1.2")?.username, "second")
        XCTAssertEqual(reopened.macs.count, 2)
    }

    func testImportKeepsExistingCredentialKeyAndAccountAcrossAliases() async throws {
        let store = SavedMacs(defaults: defaults)
        store.remember(hostname: "100.64.0.1", username: "saved-user")
        let imported = SavedMac(hostname: "mac.test.invalid", name: "My Mac", username: "import-user", aliases: ["100.64.0.1", "mac"])
        try store.importMacs(data([imported]))
        try store.importMacs(data([imported]))
        XCTAssertEqual(store.macs.count, 1)
        let mac = try XCTUnwrap(store.matching("100.64.0.1"))
        XCTAssertEqual(mac.hostname, "100.64.0.1")
        XCTAssertEqual(mac.username, "saved-user")
        XCTAssertEqual(mac.name, "100.64.0.1", "An import must not disguise an existing endpoint")
        XCTAssertNil(store.matching("mac"))
    }

    func testImportFillsMissingUsernameWithoutInventingPeerAccount() async throws {
        let store = SavedMacs(defaults: defaults)
        store.remember(hostname: "100.78.1.3", username: "")
        try store.importMacs(data([
            SavedMac(hostname: "100.78.1.3", name: "Local Mac", username: "local-user"),
            SavedMac(hostname: "100.78.1.4", name: "Peer Mac", username: "")
        ]))
        XCTAssertEqual(store.matching("100.78.1.3")?.username, "local-user")
        XCTAssertEqual(store.matching("100.78.1.4")?.username, "")
    }

    func testInvalidImportIsAtomicAndCannotAddURLOrUserinfo() async throws {
        let store = SavedMacs(defaults: defaults)
        let valid = SavedMac(hostname: "100.78.1.5", name: "Mac", username: "user")
        let invalid = SavedMac(hostname: "https://user:secret@host/path", name: "Invalid", username: "user")
        XCTAssertThrowsError(try store.importMacs(data([valid, invalid])))
        XCTAssertTrue(store.macs.isEmpty)
        XCTAssertThrowsError(try store.importMacs(Data(repeating: 32, count: 1_048_577)))
    }

    func testPendingFileImportsOnceAndPersistsAcrossRelaunch() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        try data([SavedMac(hostname: "100.78.1.5", name: "Mac", username: "user")]).write(to: file)
        let store = SavedMacs(defaults: defaults)
        try store.importPendingFile(at: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        try store.importPendingFile(at: file)
        XCTAssertEqual(SavedMacs(defaults: defaults).macs, store.macs)
    }
}
