import SwiftUI

/// Primary call-to-action button: accent gradient fill, rounded, with haptic feedback on tap.
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            HStack(spacing: Spacing.sm) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .font(Typography.headline())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(Gradients.accent, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .shadow(color: Theme.accent.opacity(0.35), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .opacity(isEnabled && !isLoading ? 1 : 0.5)
        .mioTapFeedback(trigger: tapCount)
    }
}

/// Secondary / outline variant using glass surface.
struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            HStack(spacing: Spacing.sm) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).font(Typography.headline())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(Theme.textPrimary)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
                    .strokeBorder(Theme.cardBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .mioSelectionFeedback(trigger: tapCount)
    }
}

#Preview {
    ZStack {
        Gradients.background.ignoresSafeArea()
        VStack(spacing: Spacing.lg) {
            PrimaryButton(title: "登入", systemImage: "arrow.right") {}
            PrimaryButton(title: "載入中", isLoading: true) {}
            SecondaryButton(title: "取消", systemImage: "xmark") {}
        }
        .padding()
    }
}
