import SwiftUI

// MARK: - Color Tokens
//
// All app colors are defined here as a single source of truth.
// Views MUST use these tokens — never hard-code hex values inline.
// Spec §3: 溫柔粉紫 + 深色玻璃質感.

extension Color {
    /// Build a Color from a 24-bit RGB hex integer (e.g. 0xE94560).
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// Namespaced design tokens. Access via `Theme.accent`, `Theme.bg1`, etc.
enum Theme {
    // Brand / accent
    static let accent = Color(hex: 0xE94560)   // 主色（粉紅玫瑰）
    static let accent2 = Color(hex: 0xFF6B9D)  // 次要粉
    static let violet = Color(hex: 0x9D6BFF)   // 紫點綴

    // Background stops (deep → deeper)
    static let bg1 = Color(hex: 0x1A1A2E)
    static let bg2 = Color(hex: 0x16213E)
    static let bg3 = Color(hex: 0x0F3460)

    // Surfaces
    static let card = Color.white.opacity(0.06)
    static let cardBorder = Color.white.opacity(0.12)
    /// Opaque approximation of the frosted-glass panel over the dark gradient.
    /// Used instead of `.ultraThinMaterial` on cards so scrolling lists don't
    /// pay a per-frame real-time blur cost (the main source of scroll jank).
    static let cardSolid = Color(hex: 0x262A44)

    // Text
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)
    static let textTertiary = Color.white.opacity(0.35)

    // Semantic
    static let success = Color(hex: 0x4ADE80)
    static let warning = Color(hex: 0xFBBF24)
    static let danger = Color(hex: 0xF87171)
}

// MARK: - Gradients

enum Gradients {
    /// Full-screen diagonal background: bg1 → bg2 → bg3 (topLeading → bottomTrailing).
    static let background = LinearGradient(
        colors: [Theme.bg1, Theme.bg2, Theme.bg3],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Primary accent gradient for buttons / highlights.
    static let accent = LinearGradient(
        colors: [Theme.accent, Theme.accent2],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Soft pink→violet gradient used on avatar / login flourishes.
    static let mio = LinearGradient(
        colors: [Theme.accent2, Theme.violet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Layout Constants

enum Radius {
    static let button: CGFloat = 12
    static let card: CGFloat = 16
    static let container: CGFloat = 20
    static let pill: CGFloat = 999
}

enum Spacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

// MARK: - Typography
//
// SF Rounded across the app. Titles are semibold.

enum Typography {
    static func largeTitle() -> Font { .system(.largeTitle, design: .rounded).weight(.bold) }
    static func title() -> Font { .system(.title, design: .rounded).weight(.semibold) }
    static func title2() -> Font { .system(.title2, design: .rounded).weight(.semibold) }
    static func title3() -> Font { .system(.title3, design: .rounded).weight(.semibold) }
    static func headline() -> Font { .system(.headline, design: .rounded).weight(.semibold) }
    static func body() -> Font { .system(.body, design: .rounded) }
    static func callout() -> Font { .system(.callout, design: .rounded) }
    static func subheadline() -> Font { .system(.subheadline, design: .rounded) }
    static func footnote() -> Font { .system(.footnote, design: .rounded) }
    static func caption() -> Font { .system(.caption, design: .rounded) }
}

extension Font {
    /// Convenience: rounded system font at an explicit point size + weight.
    static func rounded(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - View Modifiers

/// Applies the app's diagonal background gradient behind content, ignoring safe area.
struct BackgroundGradientModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Gradients.background.ignoresSafeArea())
    }
}

extension View {
    /// Fill the screen with the standard app background gradient.
    func mioBackground() -> some View {
        modifier(BackgroundGradientModifier())
    }

    /// Wrap a view in the standard glass card treatment.
    ///
    /// NOTE: This deliberately uses an *opaque* fill (`Theme.cardSolid`) rather
    /// than `.ultraThinMaterial`. Real-time material blur is recomputed every
    /// frame against the background gradient, which caused heavy scroll jank in
    /// lists with many cards (e.g. the reminders tab). The opaque colour looks
    /// nearly identical over the dark gradient but costs nothing to scroll.
    func glassCard(cornerRadius: CGFloat = Radius.card, padding: CGFloat = Spacing.lg) -> some View {
        self
            .padding(padding)
            .background(Theme.cardSolid, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.cardBorder, lineWidth: 1)
            )
    }

    /// Light haptic tap on `trigger` change. `.sensoryFeedback` is iOS 17+,
    /// so this is a no-op on iOS 16.x (deployment target is 16.1).
    @ViewBuilder
    func mioTapFeedback(trigger: some Equatable) -> some View {
        if #available(iOS 17.0, *) {
            self.sensoryFeedback(.impact(flexibility: .soft), trigger: trigger)
        } else {
            self
        }
    }

    /// Selection haptic on `trigger` change (iOS 17+, no-op below).
    @ViewBuilder
    func mioSelectionFeedback(trigger: some Equatable) -> some View {
        if #available(iOS 17.0, *) {
            self.sensoryFeedback(.selection, trigger: trigger)
        } else {
            self
        }
    }
}
