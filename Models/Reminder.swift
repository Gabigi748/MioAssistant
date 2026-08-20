import Foundation

/// A custom, date-specific reminder.
/// Mirrors PWA `ning_reminders`: `{ name, date:'YYYY-MM-DD', time:'HH:MM' }`.
struct Reminder: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    /// `YYYY-MM-DD`
    var date: String
    /// `HH:MM`
    var time: String

    init(id: String = UUID().uuidString,
         name: String,
         date: String,
         time: String) {
        self.id = id
        self.name = name
        self.date = date
        self.time = time
    }

    // The PWA payload has no id field; keep decoding resilient.
    enum CodingKeys: String, CodingKey { case id, name, date, time }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        date = try c.decode(String.self, forKey: .date)
        time = try c.decode(String.self, forKey: .time)
    }
}

/// A weekly repeating reminder with an on/off toggle.
/// Mirrors PWA `ning_fixed`: `{ name, day, time, on }`.
struct FixedReminder: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    /// Weekday Int 0–6 (0 = Sunday).
    var day: Int
    /// `HH:MM`
    var time: String
    var on: Bool

    init(id: String = UUID().uuidString,
         name: String,
         day: Int,
         time: String,
         on: Bool = true) {
        self.id = id
        self.name = name
        self.day = day
        self.time = time
        self.on = on
    }

    enum CodingKeys: String, CodingKey { case id, name, day, time, on }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        // day can arrive as Int or String depending on source.
        if let d = try? c.decode(Int.self, forKey: .day) {
            day = d
        } else if let s = try? c.decode(String.self, forKey: .day), let d = Int(s) {
            day = d
        } else {
            day = 0
        }
        time = try c.decode(String.self, forKey: .time)
        on = (try? c.decode(Bool.self, forKey: .on)) ?? true
    }
}
