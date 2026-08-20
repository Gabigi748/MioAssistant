import Foundation
import SwiftUI

/// ViewModel for the System monitoring page.
/// Manages fetch state, auto-polling, and data formatting.
@MainActor
final class SystemViewModel: ObservableObject {
    enum ViewState: Equatable {
        case loading
        case loaded
        case empty
        case error(String)
    }

    @Published var state: ViewState = .loading
    @Published var stats: SystemStats?

    /// Tracks poll task so we can cancel on disappear.
    private var pollTask: Task<Void, Never>?

    // MARK: - Lifecycle

    /// Start auto-polling (every 5 seconds).
    func startPolling() {
        stopPolling()
        pollTask = Task { [weak self] in
            guard let self else { return }
            // Initial fetch
            await self.fetch()
            // Repeat every 5s
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                await self.fetch()
            }
        }
    }

    /// Stop auto-polling.
    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Manual refresh (called by pull-to-refresh).
    @MainActor
    func refresh() async {
        await fetch()
    }

    // MARK: - Fetch

    @MainActor
    private func fetch() async {
        // Only show full loading spinner on first load
        if stats == nil {
            state = .loading
        }
        do {
            let result = try await APIClient.shared.fetchSystemStats()
            stats = result
            // If all sub-objects are nil, treat as empty
            if result.cpu == nil && result.memory == nil && result.disk == nil && result.network == nil {
                state = .empty
            } else {
                state = .loaded
            }
        } catch let error as APIError {
            if stats == nil {
                // First load failure → show error state
                state = .error(error.localizedDescription)
            }
            // If we already have data, keep showing it (silent refresh fail)
        } catch {
            if stats == nil {
                state = .error(error.localizedDescription)
            }
        }
    }

    // MARK: - Formatting Helpers

    /// Format MB value: if >= 1024, show as GB with 2 decimals; else show MB with 1 decimal.
    static func formatDataSize(_ mb: Double) -> String {
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024.0)
        } else {
            return String(format: "%.1f MB", mb)
        }
    }

    /// Color for a usage percentage (green < 60, yellow < 85, red >= 85).
    static func usageColor(for percent: Double) -> Color {
        if percent < 60 { return Theme.success }
        if percent < 85 { return Theme.warning }
        return Theme.danger
    }
}
