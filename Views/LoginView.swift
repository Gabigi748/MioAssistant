import SwiftUI

/// Password login screen with 小澪 avatar, pink→violet gradient background,
/// a glass input field, and optional Face ID quick unlock (spec §2/§3).
struct LoginView: View {
    @EnvironmentObject private var appState: AppState

    @State private var password = ""
    @State private var showError = false
    @State private var isAuthenticating = false
    @FocusState private var fieldFocused: Bool

    private var biometricKind: BiometricAuth.Kind { BiometricAuth.shared.availableKind() }
    private var canUseBiometrics: Bool {
        appState.hasStoredLogin && biometricKind != .none
    }

    var body: some View {
        ZStack {
            Gradients.background.ignoresSafeArea()

            // Soft accent glow behind the avatar.
            Circle()
                .fill(Gradients.mio)
                .frame(width: 320, height: 320)
                .blur(radius: 120)
                .opacity(0.4)
                .offset(y: -220)

            VStack(spacing: Spacing.xl) {
                Spacer()

                VStack(spacing: Spacing.md) {
                    MioAvatar(size: 120)
                    Text("小澪")
                        .font(Typography.largeTitle())
                        .foregroundStyle(Theme.textPrimary)
                    Text("輸入密碼解鎖")
                        .font(Typography.subheadline())
                        .foregroundStyle(Theme.textSecondary)
                }

                VStack(spacing: Spacing.md) {
                    glassField
                    if showError {
                        Text("密碼不正確，再試一次")
                            .font(Typography.footnote())
                            .foregroundStyle(Theme.danger)
                            .transition(.opacity)
                    }
                    PrimaryButton(title: "解鎖",
                                  systemImage: "lock.open.fill",
                                  isEnabled: !password.isBlank) {
                        attemptPasswordLogin()
                    }

                    if canUseBiometrics {
                        SecondaryButton(
                            title: biometricKind == .faceID ? "使用 Face ID" : "使用 Touch ID",
                            systemImage: biometricKind == .faceID ? "faceid" : "touchid"
                        ) {
                            Task { await attemptBiometricLogin() }
                        }
                    }
                }
                .padding(Spacing.lg)
                .glassCard(cornerRadius: Radius.container)
                .padding(.horizontal, Spacing.xl)

                Spacer()
                Spacer()
            }
        }
        .task {
            // Offer Face ID immediately if available on a returning device.
            if canUseBiometrics {
                await attemptBiometricLogin()
            }
        }
    }

    private var glassField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "key.fill")
                .foregroundStyle(Theme.textSecondary)
            SecureField("", text: $password, prompt: Text("密碼").foregroundColor(Theme.textTertiary))
                .textContentType(.password)
                .keyboardType(.numberPad)
                .focused($fieldFocused)
                .foregroundStyle(Theme.textPrimary)
                .font(Typography.body())
                .submitLabel(.go)
                .onSubmit(attemptPasswordLogin)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
                .strokeBorder(showError ? Theme.danger : Theme.cardBorder, lineWidth: 1)
        )
    }

    private func attemptPasswordLogin() {
        let ok = appState.login(password: password)
        if !ok {
            withAnimation(.spring) { showError = true }
            password = ""
        }
    }

    private func attemptBiometricLogin() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        _ = await appState.unlockWithBiometrics()
    }
}

#Preview {
    LoginView()
        .environmentObject(AppState())
        .preferredColorScheme(.dark)
}
