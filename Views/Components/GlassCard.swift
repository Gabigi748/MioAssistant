import SwiftUI

/// A frosted-glass container card.
/// Uses `.ultraThinMaterial` + subtle border + soft shadow (spec §3).
struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = Radius.card
    var padding: CGFloat = Spacing.lg
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: cornerRadius, padding: padding)
    }
}

#Preview {
    ZStack {
        Gradients.background.ignoresSafeArea()
        GlassCard {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("玻璃卡片")
                    .font(Typography.title3())
                    .foregroundStyle(Theme.textPrimary)
                Text("使用 .ultraThinMaterial 的柔和玻璃質感")
                    .font(Typography.subheadline())
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding()
    }
}
