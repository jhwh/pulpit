import XCTest
@testable import TailRemote

@MainActor
final class ConnectionCredentialsTests: XCTestCase {
    private let key = RemoteCredentialKey(hostname: "100.72.0.1", port: 5900, username: "test-user")

    func testReopeningChecksMetadataAndUnlocksOnlyOnRequest() async {
        let store = TestPasswordStore()
        store.passwords[key] = "synthetic-password"
        var attempts = 0
        let form = ConnectionCredentials(store: store) { attempts += 1; return true }
        form.select(key)
        XCTAssertTrue(form.hasSavedPassword)
        XCTAssertTrue(form.password.isEmpty)
        XCTAssertEqual(attempts, 0)
        let result = await form.resolve(for: key)
        XCTAssertEqual(result, "synthetic-password")
        XCTAssertTrue(form.password.isEmpty)
        XCTAssertEqual(attempts, 1)
    }

    func testChangingMacWhileAuthorizingCannotUsePreviousSecret() async {
        let store = TestPasswordStore()
        store.passwords[key] = "synthetic-password"
        let other = RemoteCredentialKey(hostname: "100.88.0.1", port: 5900, username: key.username)
        var pending: CheckedContinuation<Bool, Never>?
        let form = ConnectionCredentials(store: store) { await withCheckedContinuation { pending = $0 } }
        form.select(key)
        let task = Task { await form.resolve(for: self.key) }
        while pending == nil { await Task.yield() }
        form.select(other)
        pending?.resume(returning: true)
        let value = await task.value
        XCTAssertNil(value)
        XCTAssertFalse(form.isUnlocking)
        XCTAssertFalse(form.isReady)
    }

    func testRefusedAuthorizationDoesNotFillPassword() async {
        let store = TestPasswordStore()
        store.passwords[key] = "synthetic-password"
        let form = ConnectionCredentials(store: store) { false }
        form.select(key)
        let rejected = await form.resolve(for: key)
        XCTAssertNil(rejected)
        XCTAssertTrue(form.password.isEmpty)
        form.password = "typed-once"
        let typed = await form.resolve(for: key)
        XCTAssertEqual(typed, "typed-once")
        form.clearEntry()
        XCTAssertTrue(form.password.isEmpty)
    }

    func testReadFailureClearsPreviousPasswordAndExplainsError() async {
        let store = TestPasswordStore()
        let form = ConnectionCredentials(store: store)
        form.password = "synthetic-password"
        store.shouldFail = true
        form.select(key)
        XCTAssertTrue(form.password.isEmpty)
        XCTAssertNotNil(form.errorMessage)
    }

    func testForgettingRemovesSavedCopyButKeepsTypedEntryUsable() async {
        let store = TestPasswordStore()
        store.passwords[key] = "synthetic-password"
        let form = ConnectionCredentials(store: store)
        form.select(key)
        form.password = "manual"
        XCTAssertTrue(form.forget(for: key))
        XCTAssertNil(store.passwords[key])
        XCTAssertEqual(form.password, "manual")
        XCTAssertFalse(form.hasSavedPassword)
        form.select(key)
        XCTAssertTrue(form.password.isEmpty)
    }

    func testFailedRemovalDoesNotClaimPasswordWasForgotten() async {
        let store = TestPasswordStore()
        store.passwords[key] = "synthetic-password"
        let form = ConnectionCredentials(store: store)
        form.select(key)
        store.shouldFail = true
        XCTAssertFalse(form.forget(for: key))
        XCTAssertNotNil(store.passwords[key])
        XCTAssertTrue(form.hasSavedPassword)
        XCTAssertNotNil(form.errorMessage)
    }
}
