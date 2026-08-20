import Foundation
import LocalAuthentication

/// FaceID / TouchID unlock wrapper around `LocalAuthentication`.
struct BiometricAuth {
    static let shared = BiometricAuth()

    enum BiometricError: LocalizedError {
        case unavailable(String)
        case failed(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .unavailable(let m): return m
            case .failed(let m): return m
            case .cancelled: return "已取消驗證"
            }
        }
    }

    /// The kind of biometry available on this device.
    enum Kind { case faceID, touchID, none }

    /// Inspect what biometric hardware is available.
    func availableKind() -> Kind {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .none
        }
    }

    var isAvailable: Bool { availableKind() != .none }

    /// Prompt the user for biometric authentication.
    /// - Returns: `true` on success; throws `BiometricError` otherwise.
    @discardableResult
    func authenticate(reason: String = "使用 Face ID 快速解鎖小澪") async throws -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "改用密碼"

        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            let message = error?.localizedDescription ?? "此裝置不支援生物辨識"
            throw BiometricError.unavailable(message)
        }

        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )
            return ok
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .systemCancel, .appCancel:
                throw BiometricError.cancelled
            default:
                throw BiometricError.failed(laError.localizedDescription)
            }
        } catch {
            throw BiometricError.failed(error.localizedDescription)
        }
    }
}
