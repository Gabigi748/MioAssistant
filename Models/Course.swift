import Foundation

/// A single course in the weekly schedule.
///
/// Mirrors the PWA `ning_courses` structure:
/// `{ id, name, day, start, end, room }`
/// - `day`: "0"–"6" (0 = Sunday … 6 = Saturday), stored as String in the PWA.
/// - `start`/`end`: `HH:MM` times (normalized from period ids by the backend/PWA).
struct Course: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    /// Weekday as string "0"…"6" to match sync_data.
    var day: String
    /// `HH:MM`
    var start: String
    /// `HH:MM`
    var end: String
    var room: String?

    init(id: String = Course.newID(),
         name: String,
         day: String,
         start: String,
         end: String,
         room: String? = nil) {
        self.id = id
        self.name = name
        self.day = day
        self.start = start
        self.end = end
        self.room = room
    }

    /// Weekday as Int (0 = Sunday). Falls back to 0 on bad data.
    var dayInt: Int { Int(day) ?? 0 }

    static func newID() -> String {
        "c\(Int(Date().timeIntervalSince1970 * 1000))\(Int.random(in: 1000...9999))"
    }
}

/// Fixed periods (節次) used to map period ids ↔ times.
/// Source of truth mirrors the PWA `PERIODS` table (spec §2).
struct Period: Identifiable, Hashable {
    let id: String      // "1"–"9", "F", "A"–"D"
    let label: String   // display, e.g. "第1節"
    let start: String   // HH:MM
    let end: String     // HH:MM

    static let all: [Period] = [
        Period(id: "1", label: "第1節", start: "08:10", end: "09:00"),
        Period(id: "2", label: "第2節", start: "09:10", end: "10:00"),
        Period(id: "3", label: "第3節", start: "10:10", end: "11:00"),
        Period(id: "4", label: "第4節", start: "11:10", end: "12:00"),
        Period(id: "F", label: "午休", start: "12:10", end: "13:00"),
        Period(id: "5", label: "第5節", start: "13:20", end: "14:10"),
        Period(id: "6", label: "第6節", start: "14:20", end: "15:10"),
        Period(id: "7", label: "第7節", start: "15:20", end: "16:10"),
        Period(id: "8", label: "第8節", start: "16:20", end: "17:10"),
        Period(id: "9", label: "第9節", start: "17:20", end: "18:10"),
        Period(id: "A", label: "第A節", start: "18:30", end: "19:15"),
        Period(id: "B", label: "第B節", start: "19:20", end: "20:05"),
        Period(id: "C", label: "第C節", start: "20:10", end: "20:55"),
        Period(id: "D", label: "第D節", start: "21:00", end: "21:45"),
    ]
}

/// Weekday display labels (index 0 = Sunday), matching PWA `DAYS`.
enum Weekday {
    static let labels = ["日", "一", "二", "三", "四", "五", "六"]

    static func label(for day: Int) -> String {
        guard day >= 0 && day < labels.count else { return "?" }
        return labels[day]
    }
}
