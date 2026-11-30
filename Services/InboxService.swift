import Foundation
import UIKit
import BackgroundTasks
import UserNotifications

/// One server-pushed message from `/api/app-inbox`.
struct InboxMessage: Codable, Hashable {
    let id: Int
    let ts: String?
    let text: String
}

struct InboxResponse: Codable {
    let ok: Bool?
    let messages: [InboxMessage]?
    let lastId: Int?
    let error: String?
}

/// Receives messages that 小澪 sends proactively from the server.
///
/// The App can't use APNs (free sideload account), so this polls the inbox:
/// - on launch / return to foreground,
/// - every ~45 s while the chat tab is visible (driven by `ChatViewModel`),
/// - opportunistically in the background via `BGAppRefreshTask` (iOS decides when).
///
/// New messages are inserted into the local chat history as assistant messages,
/// so they become context for the next `/api/gateway/chat` request.
/// The last delivered id is persisted in `UserDefaults` to avoid duplicates.
@MainActor
final class InboxService {
    static let shared = InboxService()

    static let refreshTaskID = "com.fish.mioassistant.inbox-refresh"
    static let notificationPrefix = "inbox_"
    static let pollInterval: UInt64 = 45

    /// Live chat view model, if one exists. When nil, messages are appended
    /// straight to the chat history file instead.
    weak var sink: ChatViewModel?

    private let lastIdKey = "mio.inbox.lastId"
    private var isPolling = false

    private init() {}

    var lastId: Int {
        get { UserDefaults.standard.integer(forKey: lastIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastIdKey) }
    }

    // MARK: - Polling

    /// Fetch new inbox messages and deliver them. Returns how many were new.
    /// - Parameter notify: post a local notification for new messages
    ///   (used when the app isn't in the foreground).
    @discardableResult
    func poll(notify: Bool? = nil) async -> Int {
        guard !isPolling else { return 0 }
        isPolling = true
        defer { isPolling = false }

        let fresh: [InboxMessage]
        do {
            fresh = try await APIClient.shared.fetchInbox(since: lastId)
                .filter { $0.id > lastId }
                .sorted { $0.id < $1.id }
        } catch {
            return 0
        }
        guard let maxId = fresh.last?.id else { return 0 }

        let chatMessages = fresh.map { msg in
            ChatMessage(id: "inbox-\(msg.id)",
                        role: .assistant,
                        content: msg.text,
                        date: Self.parseDate(msg.ts) ?? Date())
        }
        if let sink {
            sink.appendInboxMessages(chatMessages)
        } else {
            Self.appendToHistoryFile(chatMessages)
        }
        lastId = maxId

        let shouldNotify = notify ?? (UIApplication.shared.applicationState != .active)
        if shouldNotify {
            postNotification(for: fresh)
        }
        return fresh.count
    }

    private func postNotification(for messages: [InboxMessage]) {
        guard let last = messages.last else { return }
        let content = UNMutableNotificationContent()
        content.title = "小澪"
        content.body = messages.count > 1
            ? "（\(messages.count) 則新訊息）\(last.text)"
            : last.text
        content.sound = .default
        content.userInfo = ["target": "chat"]
        let request = UNNotificationRequest(identifier: "\(Self.notificationPrefix)\(last.id)",
                                            content: content,
                                            trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Background refresh

    /// Must be called before the app finishes launching.
    nonisolated static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshTaskID, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refresh)
        }
    }

    nonisolated static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    nonisolated private static func handle(_ task: BGAppRefreshTask) {
        // Queue the next run first so the chain continues even if this one fails.
        scheduleBackgroundRefresh()
        let work = Task { @MainActor in
            _ = await InboxService.shared.poll(notify: true)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }

    // MARK: - History file fallback

    /// Same file and format as `ChatViewModel` persistence.
    static var historyURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("chat_history.json")
    }

    private static func appendToHistoryFile(_ newMessages: [ChatMessage]) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var existing: [ChatMessage] = []
        if let data = try? Data(contentsOf: historyURL),
           let decoded = try? decoder.decode([ChatMessage].self, from: data) {
            existing = decoded
        }
        let ids = Set(existing.map(\.id))
        existing.append(contentsOf: newMessages.filter { !ids.contains($0.id) })

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(Array(existing.suffix(200))) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    private static func parseDate(_ ts: String?) -> Date? {
        guard let ts else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: ts)
    }
}
