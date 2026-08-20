import SwiftUI

/// Reusable empty-state placeholder (spec §6: 空狀態三態之一).
struct EmptyStateView: View {
    var systemImage: String = "sparkles"
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Theme.accent2)
                .padding(.bottom, Spacing.xs)

            Text(title)
                .font(Typography.title3())
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)

            if let message {
                Text(message)
                    .font(Typography.subheadline())
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if let actionTitle, let action {
                SecondaryButton(title: actionTitle, action: action)
                    .frame(maxWidth: 220)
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
        EmptyStateView(
            systemImage: "tray",
            title: "今天還沒有推薦",
            message: "每天早上 10:00 更新，晚點再來看看吧",
            actionTitle: "重新整理"
        ) {}
    }
}
