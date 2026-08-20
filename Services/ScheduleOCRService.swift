import Foundation

/// Recognized course from OCR — intermediate model before conversion to `Course`.
struct OCRCourse: Codable {
    let name: String
    let day: String      // "0"-"6" (0=Sunday)
    let start: String    // Period ID: "1"-"9", "F", "A"-"D"
    let end: String      // Period ID
    let room: String?
}

/// Service that uses the chat API to recognize courses from a schedule screenshot.
///
/// Flow: upload image → build prompt → send to chat → parse SCHEDULE_IMPORT tag → return courses.
/// This does NOT write into chat history (uses APIClient directly).
@MainActor
final class ScheduleOCRService: ObservableObject {

    enum OCRStatus: Equatable {
        case idle
        case uploading
        case recognizing
        case done
        case error(String)
    }

    @Published private(set) var status: OCRStatus = .idle
    @Published private(set) var recognizedCourses: [SelectableOCRCourse] = []

    /// A recognized course with a selection toggle for the confirmation UI.
    struct SelectableOCRCourse: Identifiable {
        let id = UUID().uuidString
        let course: OCRCourse
        var isSelected: Bool = true

        /// Converted to a `Course` model using Period lookup.
        var toCourse: Course {
            let startTime = ScheduleOCRService.periodIDToTime(course.start, edge: .start)
            let endTime = ScheduleOCRService.periodIDToTime(course.end, edge: .end)
            return Course(
                name: course.name,
                day: course.day,
                start: startTime,
                end: endTime,
                room: course.room
            )
        }
    }

    // MARK: - Public API

    /// Start the recognition flow with the given image data.
    func recognize(imageData: Data) async {
        status = .uploading
        recognizedCourses = []

        // Step 1: Upload image
        let uploadedPath: String
        do {
            let response = try await APIClient.shared.uploadFiles([
                (field: "file", filename: "schedule.jpg", mime: "image/jpeg", data: imageData)
            ])
            guard let path = response.files?.first?.path ?? response.files?.first?.savedAs else {
                status = .error("圖片上傳成功但未取得路徑")
                return
            }
            uploadedPath = path
        } catch {
            status = .error("圖片上傳失敗：\(error.localizedDescription)")
            return
        }

        // Step 2: Send recognition prompt via chat API (use dedicated user to avoid polluting chat history)
        status = .recognizing
        let prompt = Self.buildPrompt(imagePath: uploadedPath)
        let wireMessages = [ChatWireMessage(role: "user", content: prompt)]

        let reply: String
        do {
            reply = try await APIClient.shared.sendChat(messages: wireMessages, user: "mio-ocr")
        } catch {
            status = .error("辨識失敗：\(error.localizedDescription)")
            return
        }

        // Step 3: Parse SCHEDULE_IMPORT tag from reply
        guard let courses = Self.parseScheduleImport(from: reply) else {
            status = .error("無法從回覆中解析課表資料")
            return
        }

        if courses.isEmpty {
            status = .error("未辨識到任何課程")
            return
        }

        recognizedCourses = courses.map { SelectableOCRCourse(course: $0) }
        status = .done
    }

    /// Reset to idle state.
    func reset() {
        status = .idle
        recognizedCourses = []
    }

    /// Put the service into an error state (used by callers, e.g. when the
    /// picked image can't be read before recognition even starts).
    func failWith(_ message: String) {
        status = .error(message)
        recognizedCourses = []
    }

    /// Toggle selection for a specific course.
    func toggleSelection(id: String) {
        guard let index = recognizedCourses.firstIndex(where: { $0.id == id }) else { return }
        recognizedCourses[index].isSelected.toggle()
    }

    /// Select all courses.
    func selectAll() {
        for i in recognizedCourses.indices {
            recognizedCourses[i].isSelected = true
        }
    }

    /// Deselect all courses.
    func deselectAll() {
        for i in recognizedCourses.indices {
            recognizedCourses[i].isSelected = false
        }
    }

    /// Get the selected courses converted to `Course` models.
    var selectedCourses: [Course] {
        recognizedCourses
            .filter(\.isSelected)
            .map(\.toCourse)
    }

    // MARK: - Prompt

    private static func buildPrompt(imagePath: String) -> String {
        """
        辨識這張課表圖片中的所有課程。回覆格式要求：先用一句話簡短確認（例如「已辨識到N門課」），然後務必在回覆最末輸出 SCHEDULE_IMPORT:[...] 標籤，其中是JSON陣列，每個元素格式為 {"name":"課程名","day":"星期數字(1=週一,2=週二...6=週六,0=週日)","start":"起始節次ID","end":"結束節次ID","room":"教室"}。節次ID對照：第1節="1",第2節="2",第3節="3",第4節="4",午休="F",第5節="5",第6節="6",第7節="7",第8節="8",第9節="9",第A節="A",第B節="B",第C節="C",第D節="D"。只輸出確認句和SCHEDULE_IMPORT標籤，不要其他內容。
        圖片路徑：\(imagePath)
        """
    }

    // MARK: - Parsing

    /// Extract JSON array from `SCHEDULE_IMPORT:[...]` in the reply text.
    static func parseScheduleImport(from text: String) -> [OCRCourse]? {
        // Use regex to find SCHEDULE_IMPORT:[...] pattern
        let pattern = "SCHEDULE_IMPORT:(\\[[\\s\\S]*?\\])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: text, options: [],
                                           range: NSRange(text.startIndex..., in: text)),
              let jsonRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        let jsonString = String(text[jsonRange])
        guard let data = jsonString.data(using: .utf8) else { return nil }

        do {
            let courses = try JSONDecoder().decode([OCRCourse].self, from: data)
            return courses
        } catch {
            return nil
        }
    }

    // MARK: - Period → Time Conversion

    enum TimeEdge { case start, end }

    /// Convert a period ID to HH:MM time string using Period.all lookup.
    /// Falls back to the raw ID if not found (shouldn't happen with valid data).
    /// `nonisolated` because it's a pure lookup over the static `Period.all`
    /// table — no actor state — so the nonisolated `SelectableOCRCourse.toCourse`
    /// can call it under Swift strict concurrency.
    nonisolated static func periodIDToTime(_ periodID: String, edge: TimeEdge) -> String {
        guard let period = Period.all.first(where: { $0.id == periodID }) else {
            // Fallback: return as-is if it already looks like HH:MM
            return periodID
        }
        switch edge {
        case .start: return period.start
        case .end: return period.end
        }
    }
}
