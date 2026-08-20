import SwiftUI

/// 小澪 avatar. Placeholder until a real image asset is supplied:
/// a `cat.fill` SF Symbol on a soft pink→violet gradient circle.
/// Swap the inner symbol for `Image("mio_avatar")` once the art is added.
struct MioAvatar: View {
    var size: CGFloat = 96
    var showGlow: Bool = true

    var body: some View {
        ZStack {
            Circle()
                .fill(Gradients.mio)
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                )

            Image(systemName: "cat.fill")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: showGlow ? Theme.accent2.opacity(0.5) : .clear,
                radius: showGlow ? size * 0.2 : 0)
    }
}

#Preview {
    ZStack {
        Gradients.background.ignoresSafeArea()
        VStack(spacing: Spacing.xl) {
            MioAvatar(size: 120)
            MioAvatar(size: 64, showGlow: false)
        }
    }
}
