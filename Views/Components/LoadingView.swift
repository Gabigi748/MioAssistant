import SwiftUI

/// Reusable loading placeholder (spec §6: 載入三態之一).
struct LoadingView: View {
    var message: String = "載入中…"

    var body: some View {
        VStack(spacing: Spacing.md) {
            ProgressView()
                .controlSize(.large)
                .tint(Theme.accent2)
            Text(message)
                .font(Typography.subheadline())
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.xl)
    }
}

/// Inline error state with retry (spec §6: 錯誤三態之一).
struct ErrorStateView: View {
    let message: String
    var retryTitle: String = "重試"
    var onRetry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.warning)
            Text("出了點問題")
                .font(Typography.title3())
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(Typography.footnote())
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if let onRetry {
                SecondaryButton(title: retryTitle, systemImage: "arrow.clockwise", action: onRetry)
                    .frame(maxWidth: 200)
                    .padding(.top, Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.xl)
    }
}

#Preview {
    ZStack {
        Gradients.background.ignoresSafeArea()
        VStack(spacing: 40) {
            LoadingView()
            ErrorStateView(message: "連線失敗，請檢查網路") {}
        }
    }
}
