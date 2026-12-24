import XCTest
@testable import TailRemote

final class TailnetTests: XCTestCase {
    func testCanonicalTailscaleIPv4Only() {
        for valid in ["100.64.0.1", "100.127.255.255", "100.94.18.39"] {
            XCTAssertEqual(Tailnet.address(valid), valid)
        }
        for invalid in ["", "100.63.255.255", "100.128.0.1", "100.100.100.100",
                        "127.0.0.1", "192.168.1.1", "fd00::1", "localhost", "mac.lan",
                        "100.84.0.1:5900", "100.77.0.1.", "100.67.256.1", "100.67.0.+1",
                        "100.077.0.1", "100.68..1", "100.78.0.0\0.example", "100.80.1.2/24"] {
            XCTAssertNil(Tailnet.address(invalid), invalid)
        }
        XCTAssertEqual(Tailnet.address(" 100.71.2.3\n"), "100.71.2.3")
        XCTAssertFalse(Tailnet.hasRoute(to: "127.0.0.1"))
    }

    @MainActor
    func testSeedUsesNoPasswordAndDoesNotReturnAfterDeletion() async throws {
        let suite = "PulpitSeed.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let profile = try XCTUnwrap(Tailnet.localMac(in: [
            "PulpitHost": "100.78.6.1", "PulpitName": "Test Mac", "PulpitUser": "tester"
        ]))
        XCTAssertNil(Tailnet.localMac(in: ["PulpitHost":"mac.invalid", "PulpitUser":"user"]))
        let store = SavedMacs(defaults: defaults)
        store.seedIfNeeded(profile)
        XCTAssertEqual(store.macs, [profile])
        store.remove(profile)
        let reopened = SavedMacs(defaults: defaults)
        reopened.seedIfNeeded(profile)
        XCTAssertTrue(reopened.macs.isEmpty)
    }

    @MainActor
    func testRejectsAmbiguousAndUnroutableImport() async throws {
        let suite = "PulpitImport.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SavedMacs(defaults: defaults)
        let local = SavedMac(hostname: "100.79.1.2", name: "Local", username: "test")
        for host in ["100.78.0.2", "mac.lan"] {
            let bad = SavedMac(hostname: host, name: "Other", username: "test", aliases:
                                host == "mac.lan" ? [] : ["100.78.0.3"])
            let data = try JSONEncoder().encode(MacImport(version: 1, macs: [local, bad]))
            XCTAssertThrowsError(try store.importMacs(data))
            XCTAssertTrue(store.macs.isEmpty)
        }
    }
}
