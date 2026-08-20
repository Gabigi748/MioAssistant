import Foundation

/// Envelope returned by GET `/api/sync-data`:
/// `{ "success": true, "data": { courses, reminders, fixedReminders } }`.
/// `APIClient.fetchSyncData` unwraps this and returns the inner `SyncData`.
struct SyncEnvelope: Codable {
    let success: Bool?
    let data: SyncData?
    let error: String?
}

/// Payload for `/api/sync-data`.
///
/// - GET: appears nested under the envelope's `data` key (see `SyncEnvelope`).
/// - POST: sent FLAT at the top level as `{ userId, courses, reminders, fixedReminders }`.
///
/// Mirrors the PWA sync structure: `{ courses, reminders, fixedReminders, userId }`.
struct SyncData: Codable {
    var courses: [Course]
    var reminders: [Reminder]
    var fixedReminders: [FixedReminder]
    var userId: String?

    init(courses: [Course] = [],
         reminders: [Reminder] = [],
         fixedReminders: [FixedReminder] = [],
         userId: String? = nil) {
        self.courses = courses
        self.reminders = reminders
        self.fixedReminders = fixedReminders
        self.userId = userId
    }

    enum CodingKeys: String, CodingKey {
        case courses, reminders, fixedReminders, userId
    }

    // Decode resiliently: any missing array defaults to empty so a partial
    // server file never fails the whole decode.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        courses = (try? c.decode([Course].self, forKey: .courses)) ?? []
        reminders = (try? c.decode([Reminder].self, forKey: .reminders)) ?? []
        fixedReminders = (try? c.decode([FixedReminder].self, forKey: .fixedReminders)) ?? []
        userId = try? c.decode(String.self, forKey: .userId)
    }

    // Encode only the flat POST fields the server expects.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(courses, forKey: .courses)
        try c.encode(reminders, forKey: .reminders)
        try c.encode(fixedReminders, forKey: .fixedReminders)
        try c.encodeIfPresent(userId, forKey: .userId)
    }
}
