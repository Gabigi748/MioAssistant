import Foundation

/// Response for `/api/system-stats` (spec §2, VPS monitoring).
/// Shape mirrors the PWA:
/// `{ cpu:{percent,count}, memory:{percent,used_gb,total_gb},
///    disk:{percent,used_gb,total_gb}, network:{mb_sent,mb_recv} }`.
/// May return `{ error }` when stats are unavailable.
struct SystemStats: Codable {
    struct CPU: Codable {
        let percent: Double
        let count: Int?
    }
    struct Memory: Codable {
        let percent: Double
        let usedGB: Double?
        let totalGB: Double?

        enum CodingKeys: String, CodingKey {
            case percent
            case usedGB = "used_gb"
            case totalGB = "total_gb"
        }
    }
    struct Disk: Codable {
        let percent: Double
        let usedGB: Double?
        let totalGB: Double?

        enum CodingKeys: String, CodingKey {
            case percent
            case usedGB = "used_gb"
            case totalGB = "total_gb"
        }
    }
    struct Network: Codable {
        let mbSent: Double
        let mbRecv: Double

        enum CodingKeys: String, CodingKey {
            case mbSent = "mb_sent"
            case mbRecv = "mb_recv"
        }
    }

    let cpu: CPU?
    let memory: Memory?
    let disk: Disk?
    let network: Network?
    let error: String?
}
