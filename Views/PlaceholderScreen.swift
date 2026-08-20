import SwiftUI

/// Shared "開發中" scaffold for the not-yet-built feature tabs.
/// Wraps content in NavigationStack + large title + app background (spec §3).
struct PlaceholderScreen: View {
    let title: String
    let systemImage: String
    var subtitle: String = "開發中，敬請期待"

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()
                EmptyStateView(
                    systemImage: systemImage,
                    title: title,
                    message: subtitle
                )
            }
            .navigationTitle(title)
        }
    }
}
