import Foundation
import SwiftUI

/// Single source of truth for courses + reminders, shared by ScheduleView and
/// RemindersView via `@EnvironmentObject`.
///
/// Why this exists: both features write to `/api/sync-data`, and the POST body
/// always carries all three arrays (courses / reminders / fixedReminders).
/// If each screen pushed independently it could clobber the others' data.
/// So every mutation goes through here and `save()` always round-trips the
/// FULL current state. A local JSON cache (Documents) gives instant launch and
/// offline resilience; the server is the sync peer.
@MainActor
final class SyncService: ObservableObject {

    // MARK: Published state
    @Published private(set) var courses: [Course] = []
    @Published private(set) var reminders: [Reminder] = []
    @Published private(set) var fixedReminders: [FixedReminder] = []

    /// Networking / load status for UI (idle / loading / error).
    enum Status: Equatable {
        case idle
        case loading
        case saving
        case error(String)
    }
    @Published private(set) var status: Status = .idle

    /// Set after the first successful load so views can distinguish
    /// "empty because loading" from "empty because there's nothing".
    @Published private(set) var didLoadOnce = false

    private let api: APIClient
    private let userId: String

    /// Hook so `NotificationManager` (Reminders batch) can re-sync scheduled
    /// local notifications whenever reminder or course data changes. Set from the app.
    var onRemindersChanged: (([Reminder], [FixedReminder]) -> Void)?

    init(api: APIClient = .shared, userId: String = APIClient.defaultSyncUser) {
        self.api = api
        self.userId = userId
        loadCache()
    }

    // MARK: - Load

    /// Load from server; falls back to the local cache on failure.
    func load() async {
        status = .loading
        do {
            let data = try await api.fetchSyncData(userId: userId)
            apply(data)
            saveCache()
            didLoadOnce = true
            status = .idle
        } catch {
            // Keep whatever the cache gave us; surface the error non-fatally.
            didLoadOnce = true
            status = .error((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// Pull-to-refresh entry point.
    func refresh() async { await load() }

    // MARK: - Mutations (each persists the full state)

    func upsertCourse(_ course: Course) {
        if let i = courses.firstIndex(where: { $0.id == course.id }) {
            courses[i] = course
        } else {
            courses.append(course)
        }
        remindersDidChange()
        Task { await save() }
    }

    func deleteCourses(at offsets: IndexSet, in filtered: [Course]) {
        let ids = offsets.map { filtered[$0].id }
        courses.removeAll { ids.contains($0.id) }
        remindersDidChange()
        Task { await save() }
    }

    func deleteCourse(id: String) {
        courses.removeAll { $0.id == id }
        remindersDidChange()
        Task { await save() }
    }

    func upsertReminder(_ reminder: Reminder) {
        if let i = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[i] = reminder
        } else {
            reminders.append(reminder)
        }
        remindersDidChange()
        Task { await save() }
    }

    func deleteReminder(id: String) {
        reminders.removeAll { $0.id == id }
        remindersDidChange()
        Task { await save() }
    }

    func upsertFixedReminder(_ fixed: FixedReminder) {
        if let i = fixedReminders.firstIndex(where: { $0.id == fixed.id }) {
            fixedReminders[i] = fixed
        } else {
            fixedReminders.append(fixed)
        }
        remindersDidChange()
        Task { await save() }
    }

    func toggleFixedReminder(id: String, on: Bool) {
        guard let i = fixedReminders.firstIndex(where: { $0.id == id }) else { return }
        fixedReminders[i].on = on
        remindersDidChange()
        Task { await save() }
    }

    func deleteFixedReminder(id: String) {
        fixedReminders.removeAll { $0.id == id }
        remindersDidChange()
        Task { await save() }
    }

    // MARK: - Save (always pushes the FULL state)

    func save() async {
        saveCache()
        status = .saving
        let payload = SyncData(courses: courses,
                               reminders: reminders,
                               fixedReminders: fixedReminders,
                               userId: userId)
        do {
            try await api.pushSyncData(payload, userId: userId)
            status = .idle
        } catch {
            status = .error((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func apply(_ data: SyncData) {
        courses = data.courses
        reminders = data.reminders
        fixedReminders = data.fixedReminders
        remindersDidChange()
    }

    private func remindersDidChange() {
        onRemindersChanged?(reminders, fixedReminders)
    }

    // MARK: - Local cache (Documents/sync_cache.json)

    private var cacheURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("sync_cache.json")
    }

    private func loadCache() {
        guard let raw = try? Data(contentsOf: cacheURL),
              let data = try? JSONDecoder().decode(SyncData.self, from: raw) else { return }
        courses = data.courses
        reminders = data.reminders
        fixedReminders = data.fixedReminders
    }

    private func saveCache() {
        let payload = SyncData(courses: courses,
                               reminders: reminders,
                               fixedReminders: fixedReminders,
                               userId: userId)
        if let raw = try? JSONEncoder().encode(payload) {
            try? raw.write(to: cacheURL, options: .atomic)
        }
    }
}
