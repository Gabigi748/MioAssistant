import SwiftUI
import PhotosUI
import UIKit

/// ViewModel managing chat state: messages, sending, persistence, and image uploads.
/// Uses ObservableObject for iOS 16.1+ compatibility.
@MainActor
final class ChatViewModel: ObservableObject {
    // MARK: - Published state

    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isSending: Bool = false
    @Published var errorMessage: String? = nil
    @Published var selectedPhotoItem: PhotosPickerItem? = nil
    @Published var pendingImageData: Data? = nil
    @Published var pendingImageThumbnail: UIImage? = nil
    @Published var isUploadingImage: Bool = false
    @Published private(set) var typingText: String = ""
    @Published private(set) var isTypingAnimating: Bool = false

    /// Counter that increments on each send for haptic feedback trigger.
    @Published var sendTapCount: Int = 0

    /// Whether there’s a pending message that was interrupted by backgrounding.
    @Published var hasPendingRetry: Bool = false

    // MARK: - Background task tracking

    /// The ID of the message currently being sent (for retry detection).
    private var pendingMessageID: String? = nil
    /// The wire messages used for the pending request (for retry).
    private var pendingWireMessages: [ChatWireMessage]? = nil
    /// Background task identifier for keeping the request alive.
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    // MARK: - Persistence

    private let storageFileName = "chat_history.json"
    private let maxMessagesStored = 200

    // MARK: - Init

    init() {
        loadMessages()
        InboxService.shared.sink = self
    }

    // MARK: - Server inbox (小澪 proactive messages)

    private var inboxPollTask: Task<Void, Never>? = nil

    /// Insert server-pushed messages as assistant messages (deduped by id).
    func appendInboxMessages(_ newMessages: [ChatMessage]) {
        let existing = Set(messages.map(\.id))
        let toAdd = newMessages.filter { !existing.contains($0.id) }
        guard !toAdd.isEmpty else { return }
        messages.append(contentsOf: toAdd)
        saveMessages()
    }

    /// Poll the inbox now and then every ~45 s while the chat tab is visible.
    func startInboxPolling() {
        InboxService.shared.sink = self
        guard inboxPollTask == nil else { return }
        inboxPollTask = Task { [weak self] in
            while !Task.isCancelled {
                if self == nil { return }
                await InboxService.shared.poll()
                try? await Task.sleep(nanoseconds: InboxService.pollInterval * 1_000_000_000)
            }
        }
    }

    func stopInboxPolling() {
        inboxPollTask?.cancel()
        inboxPollTask = nil
    }

    // MARK: - Computed

    var canSend: Bool {
        !isSending && (!inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pendingImageData != nil)
    }

    // MARK: - Send message

    @MainActor
    func send() async {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || pendingImageData != nil else { return }

        errorMessage = nil
        isSending = true
        sendTapCount += 1

        // Handle image upload first if present
        var finalContent = text
        if let imageData = pendingImageData {
            isUploadingImage = true
            do {
                let response = try await APIClient.shared.uploadFiles([
                    (field: "file", filename: "image.jpg", mime: "image/jpeg", data: imageData)
                ])
                if let uploadedPath = response.files?.first?.path ?? response.files?.first?.savedAs {
                    if finalContent.isEmpty {
                        finalContent = "[圖片] \(uploadedPath)"
                    } else {
                        finalContent = "[圖片] \(uploadedPath)\n\(finalContent)"
                    }
                }
            } catch {
                isUploadingImage = false
                isSending = false
                errorMessage = "圖片上傳失敗：\(error.localizedDescription)"
                return
            }
            isUploadingImage = false
            pendingImageData = nil
            pendingImageThumbnail = nil
            selectedPhotoItem = nil
        }

        guard !finalContent.isEmpty else {
            isSending = false
            return
        }

        // Add user message
        let userMessage = ChatMessage(role: .user, content: finalContent)
        messages.append(userMessage)
        inputText = ""
        saveMessages()

        // Build wire messages from history (keep recent context)
        let wireMessages = buildWireMessages()

        // Send with background protection
        await sendChatRequest(wireMessages: wireMessages, userMessageID: userMessage.id)
    }

    /// Core chat request with background task assertion for protection against app suspension.
    @MainActor
    private func sendChatRequest(wireMessages: [ChatWireMessage], userMessageID: String) async {
        // Begin background task to keep the request alive when app enters background
        let bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "MioChatRequest") { [weak self] in
            // Expiration handler: mark as pending retry
            Task { @MainActor in
                self?.handleBackgroundExpiration()
            }
        }
        self.backgroundTaskID = bgTaskID
        self.pendingMessageID = userMessageID
        self.pendingWireMessages = wireMessages
        self.hasPendingRetry = false

        do {
            let reply = try await APIClient.shared.sendChat(messages: wireMessages)
            // Success: append assistant message
            let assistantMessage = ChatMessage(role: .assistant, content: reply)
            messages.append(assistantMessage)
            saveMessages()
            isSending = false
            pendingMessageID = nil
            pendingWireMessages = nil
            hasPendingRetry = false
            // End background task
            endBackgroundTask()
            // Start typewriter effect
            await animateTypewriter(text: reply)
        } catch {
            isSending = false
            pendingMessageID = nil
            pendingWireMessages = nil
            hasPendingRetry = false
            errorMessage = "傳送失敗：\(error.localizedDescription)"
            // Keep user message visible for retry (don't remove it)
            endBackgroundTask()
        }
    }

    /// Called when background task expires before completion.
    @MainActor
    private func handleBackgroundExpiration() {
        endBackgroundTask()
        if isSending {
            // Mark as needing retry when app returns to foreground
            isSending = false
            hasPendingRetry = true
            errorMessage = "請求被中斷，回到前景後會自動重試"
        }
    }

    /// End the background task safely.
    @MainActor
    private func endBackgroundTask() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }

    /// Retry the last interrupted request when app returns to foreground.
    @MainActor
    func retryPendingIfNeeded() async {
        guard hasPendingRetry,
              let wireMessages = pendingWireMessages,
              let messageID = pendingMessageID else {
            return
        }

        hasPendingRetry = false
        errorMessage = nil
        isSending = true

        await sendChatRequest(wireMessages: wireMessages, userMessageID: messageID)
    }

    /// Retry sending after an error — re-sends the last failed input.
    @MainActor
    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Photo selection handling

    @MainActor
    func handlePhotoSelection(_ item: PhotosPickerItem?) async {
        guard let item else {
            pendingImageData = nil
            pendingImageThumbnail = nil
            return
        }
        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                pendingImageData = data
                pendingImageThumbnail = UIImage(data: data)
            }
        } catch {
            pendingImageData = nil
            pendingImageThumbnail = nil
        }
    }

    func removePendingImage() {
        pendingImageData = nil
        pendingImageThumbnail = nil
        selectedPhotoItem = nil
    }

    // MARK: - Typewriter animation

    @MainActor
    private func animateTypewriter(text: String) async {
        isTypingAnimating = true
        typingText = ""
        let characters = Array(text)
        let chunkSize = max(1, characters.count / 60) // Finish in ~60 steps for speed

        var index = 0
        while index < characters.count {
            let end = min(index + chunkSize, characters.count)
            typingText = String(characters[0..<end])
            index = end
            try? await Task.sleep(nanoseconds: 20_000_000) // 20ms per chunk
        }
        typingText = ""
        isTypingAnimating = false
    }

    /// The display content for the last assistant message — shows typing progress
    /// when animating, otherwise returns the stored message content.
    func displayContent(for message: ChatMessage) -> String {
        if isTypingAnimating,
           message.id == messages.last?.id,
           message.role == .assistant,
           !typingText.isEmpty {
            return typingText
        }
        return message.content
    }

    // MARK: - Wire message building

    /// Builds the conversation history for the API call.
    /// Keeps the most recent messages to stay within token limits.
    private func buildWireMessages() -> [ChatWireMessage] {
        let maxHistory = 30 // Keep last 30 messages for context
        let recentMessages = messages.suffix(maxHistory)
        return recentMessages.map { msg in
            ChatWireMessage(role: msg.role.rawValue, content: msg.content)
        }
    }

    // MARK: - Persistence (Codable + FileManager)

    private var storageURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(storageFileName)
    }

    private func loadMessages() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            messages = try decoder.decode([ChatMessage].self, from: data)
        } catch {
            // If file is corrupted, start fresh
            messages = []
        }
    }

    private func saveMessages() {
        // Keep only recent messages to avoid storage bloat
        let toSave = Array(messages.suffix(maxMessagesStored))
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(toSave)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Silently fail — non-critical
        }
    }

    /// Clear all chat history.
    @MainActor
    func clearHistory() {
        messages = []
        saveMessages()
    }
}
