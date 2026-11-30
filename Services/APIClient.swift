import Foundation

/// Errors surfaced by the networking layer.
enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case http(status: Int, body: String?)
    case decoding(Error)
    case transport(Error)
    /// Recommendation endpoints returning `{ error }` for "no data today".
    case noData(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "無效的網址"
        case .invalidResponse: return "伺服器回應格式錯誤"
        case .http(let status, let body):
            return "伺服器錯誤 (\(status))" + (body.map { "：\($0)" } ?? "")
        case .decoding(let e): return "資料解析失敗：\(e.localizedDescription)"
        case .transport(let e): return "連線失敗：\(e.localizedDescription)"
        case .noData(let msg): return msg
        }
    }
}

/// Central async/await network client. All networking goes through here (spec §6).
///
/// - Base: `https://anzufish.org`
/// - Every request carries `Authorization: Bearer 060125` (Nginx gate, spec §2).
final class APIClient: @unchecked Sendable {
    static let shared = APIClient()

    /// Base URL for the backend.
    let baseURL: URL
    /// Nginx auth token (not the login password).
    private let bearerToken = "060125"
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(baseURL: URL = URL(string: "https://anzufish.org")!,
         session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    // MARK: - Request building

    private enum Method: String { case get = "GET", post = "POST" }

    private func makeRequest(path: String,
                             method: Method,
                             query: [URLQueryItem] = [],
                             body: Data? = nil,
                             contentType: String? = "application/json",
                             timeout: TimeInterval? = nil) -> URLRequest? {
        guard var comps = URLComponents(url: baseURL.appendingPathComponent(path),
                                        resolvingAgainstBaseURL: false) else {
            return nil
        }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = method.rawValue
        req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        // Default URLSession request timeout is 60s, which is too short for the
        // OCR chat round-trip (upload → gateway → model can take minutes; the
        // backend itself waits up to 600s). Callers pass a longer timeout for
        // those slow endpoints so the App doesn't give up while the server works.
        if let timeout { req.timeoutInterval = timeout }
        req.httpBody = body
        return req
    }

    /// Perform a request and return raw data, validating the HTTP status.
    private func perform(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8)
            throw APIError.http(status: http.statusCode, body: body)
        }
        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }

    private func getJSON<T: Decodable>(_ type: T.Type,
                                       path: String,
                                       query: [URLQueryItem] = []) async throws -> T {
        guard let req = makeRequest(path: path, method: .get, query: query) else {
            throw APIError.invalidURL
        }
        let data = try await perform(req)
        return try decode(T.self, from: data)
    }

    // MARK: - Sync (/api/sync-data)

    /// Default sync user scope. The backend maps `dad` → `sync_data.json`,
    /// the same file the PWA and QQ bot share (server handle_sync_data).
    static let defaultSyncUser = "dad"

    /// Fetch courses + reminders from the server.
    ///
    /// The GET response wraps the payload in an envelope:
    /// `{ "success": true, "data": { courses, reminders, fixedReminders } }`.
    /// We decode the envelope and return the inner `data`.
    /// - Parameter userId: user scope (defaults to `dad`, the shared file).
    func fetchSyncData(userId: String = defaultSyncUser) async throws -> SyncData {
        let query = [URLQueryItem(name: "userId", value: userId)]
        let envelope = try await getJSON(SyncEnvelope.self, path: "/api/sync-data", query: query)
        guard let data = envelope.data else {
            // success:false or missing data → treat as empty, not a crash.
            if let err = envelope.error { throw APIError.noData(err) }
            return SyncData()
        }
        return data
    }

    /// Push courses + reminders to the server.
    ///
    /// POST body is FLAT (not enveloped): `{ userId, courses, reminders, fixedReminders }`.
    /// The server merges only those three arrays into the user's file.
    /// - Parameter userId: user scope (defaults to `dad`, the shared file).
    @discardableResult
    func pushSyncData(_ payload: SyncData, userId: String = defaultSyncUser) async throws -> Data {
        var body = payload
        body.userId = userId
        let data = try encoder.encode(body)
        guard let req = makeRequest(path: "/api/sync-data", method: .post, body: data) else {
            throw APIError.invalidURL
        }
        return try await perform(req)
    }

    // MARK: - Chat (/api/gateway/chat)

    /// Send the conversation and return the assistant's reply text.
    /// Streaming can be layered on later; this returns the full completion.
    /// - Parameter user: Gateway session identity. Defaults to `ChatRequest.appUser` ("mio-app").
    func sendChat(messages: [ChatWireMessage], user: String = ChatRequest.appUser) async throws -> String {
        let payload = ChatRequest(messages: messages, user: user)
        let body = try encoder.encode(payload)
        // 3-minute timeout: OCR/chat completions can be slow (model latency).
        guard let req = makeRequest(path: "/api/gateway/chat", method: .post, body: body, timeout: 180) else {
            throw APIError.invalidURL
        }
        let data = try await perform(req)
        let response = try decode(ChatResponse.self, from: data)
        guard let reply = response.replyText else {
            throw APIError.invalidResponse
        }
        return reply
    }

    // MARK: - Chat upload (/api/chat-upload, multipart)

    /// Upload one or more files via multipart/form-data.
    /// - Parameter files: tuples of (fieldName, fileName, mimeType, data).
    func uploadFiles(_ files: [(field: String, filename: String, mime: String, data: Data)])
        async throws -> ChatUploadResponse {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        let lineBreak = "\r\n"

        for file in files {
            body.append("--\(boundary)\(lineBreak)")
            body.append("Content-Disposition: form-data; name=\"\(file.field)\"; filename=\"\(file.filename)\"\(lineBreak)")
            body.append("Content-Type: \(file.mime)\(lineBreak)\(lineBreak)")
            body.append(file.data)
            body.append(lineBreak)
        }
        body.append("--\(boundary)--\(lineBreak)")

        guard let req = makeRequest(path: "/api/chat-upload",
                                    method: .post,
                                    body: body,
                                    contentType: "multipart/form-data; boundary=\(boundary)",
                                    timeout: 120) else {
            throw APIError.invalidURL
        }
        let data = try await perform(req)
        return try decode(ChatUploadResponse.self, from: data)
    }

    // MARK: - App inbox (/api/app-inbox)

    /// Messages 小澪 pushed from the server with id > `since`.
    func fetchInbox(since: Int) async throws -> [InboxMessage] {
        guard let req = makeRequest(path: "/api/app-inbox",
                                    method: .get,
                                    query: [URLQueryItem(name: "since", value: String(since))],
                                    contentType: nil,
                                    timeout: 20) else {
            throw APIError.invalidURL
        }
        let data = try await perform(req)
        let response = try decode(InboxResponse.self, from: data)
        if let error = response.error { throw APIError.noData(error) }
        return response.messages ?? []
    }

    // MARK: - System stats (/api/system-stats)

    func fetchSystemStats() async throws -> SystemStats {
        let stats = try await getJSON(SystemStats.self, path: "/api/system-stats")
        if let error = stats.error { throw APIError.noData(error) }
        return stats
    }

    // MARK: - Recommendations (4 categories × recommendations/history)

    /// Today's recommendations for a category. Throws `.noData` when the
    /// server returns `{ error }` so the UI can show an empty state.
    func fetchRecommendations(_ category: RecommendationCategory) async throws -> RecommendationDay {
        let day = try await getJSON(RecommendationDay.self,
                                    path: "/api/\(category.slug)-recommendations")
        if let error = day.error { throw APIError.noData(error) }
        return day
    }

    /// History for a category.
    func fetchHistory(_ category: RecommendationCategory) async throws -> [RecommendationDay] {
        let result = try await getJSON(RecommendationHistory.self,
                                       path: "/api/\(category.slug)-history")
        return result.history ?? []
    }
}

// MARK: - Data helpers

private extension Data {
    mutating func append(_ string: String) {
        if let d = string.data(using: .utf8) { append(d) }
    }
}
