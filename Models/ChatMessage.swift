import Foundation

/// Chat roles compatible with the gateway `messages` array.
enum ChatRole: String, Codable {
    case user
    case assistant
    case system
}

/// A single chat message shown in the UI and stored locally.
struct ChatMessage: Codable, Identifiable, Hashable {
    var id: String
    var role: ChatRole
    var content: String
    var date: Date

    init(id: String = UUID().uuidString,
         role: ChatRole,
         content: String,
         date: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.date = date
    }
}

// MARK: - Gateway wire types (/api/gateway/chat)

/// One message in the gateway request body. `{ role, content }`.
struct ChatWireMessage: Codable {
    let role: String
    let content: String
}

/// Request body for `/api/gateway/chat`.
///
/// `user` maps to the Gateway session key (`openai-user:<user>`), so a distinct
/// value gives the app its OWN conversation session — separate from QQ / webchat
/// (which use `ning-assistant`). This keeps app chat history isolated and lets
/// the assistant know it is NOT talking through the QQ bot (so it won't emit
/// `[sticker:...]` tags the app can't render).
struct ChatRequest: Codable {
    let model: String
    let messages: [ChatWireMessage]
    let user: String

    /// The app's dedicated Gateway session identity.
    static let appUser = "mio-app"

    init(messages: [ChatWireMessage],
         model: String = "openclaw:main",
         user: String = ChatRequest.appUser) {
        self.model = model
        self.messages = messages
        self.user = user
    }
}

/// OpenAI-style chat completion response.
struct ChatResponse: Codable {
    struct Choice: Codable {
        struct Message: Codable {
            let role: String?
            let content: String?
        }
        let message: Message?
    }
    let choices: [Choice]?

    /// Best-effort assistant reply text.
    var replyText: String? { choices?.first?.message?.content }
}

// MARK: - Upload response (/api/chat-upload)

/// Response from `/api/chat-upload`. `{ files: [{ path, saved_as, ... }] }`.
struct ChatUploadResponse: Codable {
    struct UploadedFile: Codable {
        let path: String?
        let savedAs: String?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case path
            case savedAs = "saved_as"
            case name
        }
    }
    let files: [UploadedFile]?
}
