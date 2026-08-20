import Foundation

/// The four recommendation categories (spec §2).
enum RecommendationCategory: String, CaseIterable, Identifiable {
    case bilibili   // B站知識
    case endfield   // 終末地
    case art        // 繪畫
    case arknights  // 明日方舟

    var id: String { rawValue }

    /// API slug used to build endpoint paths, e.g. `bilibili-recommendations`.
    var slug: String { rawValue }

    var title: String {
        switch self {
        case .bilibili: return "B站知識"
        case .endfield: return "終末地"
        case .art: return "繪畫"
        case .arknights: return "明日方舟"
        }
    }

    var systemImage: String {
        switch self {
        case .bilibili: return "play.rectangle.fill"
        case .endfield: return "shield.lefthalf.filled"
        case .art: return "paintpalette.fill"
        case .arknights: return "hare.fill"
        }
    }
}

/// A single recommended video/item. `{ title, desc, url, up, tag }`.
struct RecommendationVideo: Codable, Identifiable, Hashable {
    var id: String { url }
    let title: String
    let desc: String?
    let url: String
    let up: String?
    let tag: String?

    enum CodingKeys: String, CodingKey {
        case title, desc, url, up, tag
    }
}

/// A day's set of recommendations. `{ date, videos: [...] }`.
/// Recommendation APIs may instead return `{ error }` when there's no data
/// for the day — decode `error` and surface an empty state (spec §2, never crash).
struct RecommendationDay: Codable {
    let date: String?
    let videos: [RecommendationVideo]?
    let error: String?

    var isEmpty: Bool { error != nil || (videos?.isEmpty ?? true) }
}

/// History response: `{ history: [ { date, videos } ] }`.
struct RecommendationHistory: Codable {
    let history: [RecommendationDay]?
}
