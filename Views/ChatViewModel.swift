import SwiftUI
import PhotosUI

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

    // MARK: - Persistence

    private let storageFileName = "chat_history.json"
    private let maxMessagesStored = 200

    // MARK: - Init

    init() {
        loadMessages()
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

        do {
            let reply = try await APIClient.shared.sendChat(messages: wireMessages)
            // Typewriter animation: append empty assistant message, then animate fill
            let assistantMessage = ChatMessage(role: .assistant, content: reply)
            messages.append(assistantMessage)
            saveMessages()
            isSending = false
            // Start typewriter effect
            await animateTypewriter(text: reply)
        } catch {
            isSending = false
            errorMessage = "傳送失敗：\(error.localizedDescription)"
            // Remove user message on failure so user can retry
            if let lastIndex = messages.lastIndex(where: { $0.id == userMessage.id }) {
                messages.remove(at: lastIndex)
                saveMessages()
            }
        }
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
