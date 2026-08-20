import SwiftUI

// MARK: - RecommendViewModel

/// ViewModel managing recommendation state for all categories.
/// Uses `APIClient.shared` — no direct URLSession or SyncService.
@MainActor
final class RecommendViewModel: ObservableObject {

    // MARK: - Per-category state

    enum LoadState {
        case idle
        case loading
        case empty
        case loaded(RecommendationDay)
        case error(String)
    }

    @Published var selectedCategory: RecommendationCategory = .bilibili
    @Published private(set) var categoryStates: [RecommendationCategory: LoadState] = [:]

    // History
    @Published private(set) var historyDays: [RecommendationDay] = []
    @Published private(set) var isLoadingHistory = false
    @Published var showHistory = false

    // MARK: - Computed

    var currentState: LoadState {
        categoryStates[selectedCategory] ?? .idle
    }

    var currentVideos: [RecommendationVideo] {
        if case .loaded(let day) = currentState {
            return day.videos ?? []
        }
        return []
    }

    var currentDate: String? {
        if case .loaded(let day) = currentState {
            return day.date
        }
        return nil
    }

    // MARK: - Load today's recommendations

    func loadRecommendations(for category: RecommendationCategory? = nil) async {
        let cat = category ?? selectedCategory
        categoryStates[cat] = .loading

        do {
            let day = try await APIClient.shared.fetchRecommendations(cat)
            if day.isEmpty {
                categoryStates[cat] = .empty
            } else {
                categoryStates[cat] = .loaded(day)
            }
        } catch let error as APIError {
            switch error {
            case .noData:
                // Backend says no data today → empty state, not error
                categoryStates[cat] = .empty
            default:
                categoryStates[cat] = .error(error.localizedDescription)
            }
        } catch {
            categoryStates[cat] = .error(error.localizedDescription)
        }
    }

    /// Load current category if idle or for refresh.
    func loadIfNeeded() async {
        let state = categoryStates[selectedCategory] ?? .idle
        if case .idle = state {
            await loadRecommendations()
        }
    }

    /// Force refresh current category.
    func refresh() async {
        await loadRecommendations()
    }

    // MARK: - History

    func loadHistory() async {
        isLoadingHistory = true
        defer { isLoadingHistory = false }

        do {
            historyDays = try await APIClient.shared.fetchHistory(selectedCategory)
        } catch {
            historyDays = []
        }
    }
}
