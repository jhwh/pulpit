import Combine
import Foundation
import LocalAuthentication

@MainActor
final class ConnectionCredentials: ObservableObject {
    @Published var password = ""
    @Published private(set) var hasSavedPassword = false
    @Published private(set) var isUnlocking = false
    @Published private(set) var errorMessage: String?

    private let store: any RemotePasswordStoring
    private let authorize: () async throws -> Bool
    private var selected: RemoteCredentialKey?
    private var requestID = UUID()

    init(
        store: any RemotePasswordStoring = KeychainPasswordStore(),
        authorize: @escaping () async throws -> Bool = {
            let context = LAContext()
            return try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Verify your identity to sign in to your Mac with the saved password."
            )
        }
    ) {
        self.store = store
        self.authorize = authorize
    }

    var isReady: Bool { (!password.isEmpty || hasSavedPassword) && !isUnlocking }

    func select(_ key: RemoteCredentialKey) {
        clearEntry()
        selected = key
        hasSavedPassword = false
        errorMessage = nil
        guard !key.hostname.isEmpty, !key.username.isEmpty else { return }
        do {
            hasSavedPassword = try store.contains(key)
        } catch {
            errorMessage = "Couldn’t read Keychain. Enter your password manually."
        }
    }

    func clearEntry() {
        requestID = UUID()
        isUnlocking = false
        password = ""
    }

    func resolve(for key: RemoteCredentialKey) async -> String? {
        guard key == selected, isReady else { return nil }
        errorMessage = nil
        if !password.isEmpty { return password }
        let currentID = requestID
        isUnlocking = true
        defer { if currentID == requestID { isUnlocking = false } }
        do {
            guard try await authorize(), currentID == requestID, key == selected else { return nil }
            guard let saved = try store.password(for: key), !saved.isEmpty else {
                hasSavedPassword = false
                errorMessage = "No password found in Keychain. Enter it again."
                return nil
            }
            return saved
        } catch {
            guard currentID == requestID else { return nil }
            if let local = error as? LAError, [.userCancel, .systemCancel, .appCancel].contains(local.code) {
                return nil
            }
            errorMessage = "Couldn’t verify your identity. Enter your password manually or set up a device passcode."
            return nil
        }
    }

    @discardableResult
    func forget(for key: RemoteCredentialKey, allAccounts: Bool = false) -> Bool {
        guard selected == key else { return false }
        do {
            if allAccounts {
                try store.removePasswords(hostname: key.hostname, port: key.port)
                password = ""
            } else {
                try store.removePassword(for: key)
            }
            requestID = UUID()
            isUnlocking = false
            hasSavedPassword = false
            errorMessage = nil
            return true
        } catch {
            errorMessage = "Couldn’t remove the password from Keychain."
            return false
        }
    }
}
