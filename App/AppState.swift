import SwiftUI

/// Global authentication / session state.
/// Login password is validated locally (spec §2: `260214`) then persisted to Keychain.
@MainActor
final class AppState: ObservableObject {
    /// Whether the user has unlocked the app this session.
    @Published var isUnlocked = false

    /// The correct login password (local check only).
    private let loginPassword = "260214"

    private let keychain = KeychainStore.shared

    /// True if the user has ever logged in successfully (enables FaceID quick unlock).
    var hasStoredLogin: Bool { keychain.isLoggedIn }

    /// Validate a password entry. On success, persist login and unlock.
    func login(password: String) -> Bool {
        guard password == loginPassword else { return false }
        keychain.persistLogin(password: password)
        isUnlocked = true
        return true
    }

    /// Unlock via biometrics against a previously stored login.
    func unlockWithBiometrics() async -> Bool {
        guard hasStoredLogin else { return false }
        do {
            let ok = try await BiometricAuth.shared.authenticate()
            if ok { isUnlocked = true }
            return ok
        } catch {
            return false
        }
    }

    func logout() {
        keychain.clearLogin()
        isUnlocked = false
    }
}
