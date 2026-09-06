import Foundation

/// The four recommendation categories (spec §2).
///
/// NOTE: `rawValue`/`slug` are kept as the ORIGINAL backend identifiers
/// (bilibili/endfield/art/arknights) so the API endpoints and data files
/// don't have to change. Only the user-facing `title`/`systemImage` were
/// re-themed (2026-08-20): bilibili顯示為CS, endfield→數碼, arknights→抽象搞笑, art→動物.
enum RecommendationCategory: String, CaseIterable, Identifiable {
    case bilibili   // CS（資工/程式/刷題）
    case endfield   // 數碼（3C 開箱）
    case art        // 動物（萌寵）
    case arknights  // 抽象搞笑（鬼畜整活）
    case painting   // 繪畫過程（作畫直播/縮時）

    var id: String { rawValue }

    /// API slug used to build endpoint paths, e.g. `bilibili-recommendations`.
    var slug: String { rawValue }

    var title: String {
        switch self {
        case .bilibili: return "CS"
        case .endfield: return "數碼"
        case .art: return "動物"
        case .arknights: return "抽象搞笑"
        case .painting: return "繪畫過程"
        }
    }

    var systemImage: String {
        switch self {
        case .bilibili: return "play.rectangle.fill"
        case .endfield: return "iphone"
        case .art: return "pawprint.fill"
        case .arknights: return "face.smiling.fill"
        case .painting: return "paintbrush.fill"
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
    /// B站封面圖網址（完整 https）。可能缺省 → UI fall back 到漸層佔位圖。
    let pic: String?

    enum CodingKeys: String, CodingKey {
        case title, desc, url, up, tag, pic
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
