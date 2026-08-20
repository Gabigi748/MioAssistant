import SwiftUI

/// Sheet showing OCR recognition results with selectable course list.
/// User can toggle individual courses and confirm import.
struct ScheduleOCRResultSheet: View {
    @ObservedObject var ocrService: ScheduleOCRService
    @Environment(\.dismiss) private var dismiss

    let onImport: ([Course]) -> Void

    @State private var tapTrigger = 0
    /// Seconds elapsed while uploading/recognizing, so the loading state shows
    /// visible movement (a bare spinner can look frozen during a long wait).
    @State private var elapsed = 0
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var selectedCount: Int {
        ocrService.recognizedCourses.filter(\.isSelected).count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                Group {
                    switch ocrService.status {
                    case .idle:
                        EmptyStateView(
                            systemImage: "photo",
                            title: "準備辨識",
                            message: "請選擇課表截圖"
                        )
                    case .uploading:
                        ocrProgressView(
                            title: "上傳圖片中…",
                            hint: "正在把截圖傳給小澪"
                        )
                    case .recognizing:
                        ocrProgressView(
                            title: "小澪正在辨識課表…",
                            hint: "輨識需要一點時間（最多約兩分鐘），請稍等"
                        )
                    case .error(let msg):
                        errorView(msg)
                    case .done:
                        resultsList
                    }
                }
                .onReceive(ticker) { _ in
                    switch ocrService.status {
                    case .uploading, .recognizing: elapsed += 1
                    default: elapsed = 0
                    }
                }
            }
            .navigationTitle("辨識結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                if ocrService.status == .done {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if selectedCount == ocrService.recognizedCourses.count {
                                ocrService.deselectAll()
                            } else {
                                ocrService.selectAll()
                            }
                        } label: {
                            Text(selectedCount == ocrService.recognizedCourses.count ? "取消全選" : "全選")
                                .font(Typography.subheadline())
                                .foregroundStyle(Theme.accent2)
                        }
                    }
                }
            }
            .mioTapFeedback(trigger: tapTrigger)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - OCR Progress View

    /// Loading state with an elapsed-seconds counter + hint so the user sees
    /// the app is actively working during the (possibly long) OCR round-trip.
    private func ocrProgressView(title: String, hint: String) -> some View {
        VStack(spacing: Spacing.lg) {
            Spacer()
            ProgressView()
                .controlSize(.large)
                .tint(Theme.accent2)
            Text(title)
                .font(Typography.headline())
                .foregroundStyle(Theme.textPrimary)
            Text(hint)
                .font(Typography.subheadline())
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xxl)
            Text("已等待 \(elapsed) 秒")
                .font(Typography.caption())
                .foregroundStyle(Theme.textTertiary)
                .monospacedDigit()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Error View

    private func errorView(_ message: String) -> some View {
        VStack(spacing: Spacing.lg) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(Theme.warning)
            Text("辨識失敗")
                .font(Typography.title3())
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(Typography.subheadline())
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xxl)
            SecondaryButton(title: "關閉", systemImage: "xmark") {
                dismiss()
            }
            .padding(.horizontal, Spacing.xxl)
            Spacer()
        }
    }

    // MARK: - Results List

    private var resultsList: some View {
        VStack(spacing: 0) {
            // Summary header
            HStack {
                Text("已辨識到 \(ocrService.recognizedCourses.count) 門課")
                    .font(Typography.headline())
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("已選 \(selectedCount) 門")
                    .font(Typography.caption())
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)

            // Course list
            ScrollView {
                LazyVStack(spacing: Spacing.md) {
                    ForEach(ocrService.recognizedCourses) { item in
                        ocrCourseRow(item)
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.xxl)
            }

            // Import button
            VStack(spacing: Spacing.sm) {
                PrimaryButton(
                    title: "匯入 \(selectedCount) 門課",
                    systemImage: "square.and.arrow.down",
                    isEnabled: selectedCount > 0
                ) {
                    tapTrigger += 1
                    let courses = ocrService.selectedCourses
                    onImport(courses)
                    dismiss()
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .background(.ultraThinMaterial)
        }
    }

    // MARK: - Course Row

    private func ocrCourseRow(_ item: ScheduleOCRService.SelectableOCRCourse) -> some View {
        let course = item.course
        let dayLabel = dayString(course.day)
        let startTime = ScheduleOCRService.periodIDToTime(course.start, edge: .start)
        let endTime = ScheduleOCRService.periodIDToTime(course.end, edge: .end)

        return GlassCard(padding: Spacing.md) {
            HStack(spacing: Spacing.md) {
                // Checkbox
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(item.isSelected ? Theme.accent : Theme.textTertiary)

                // Course info
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(course.name)
                        .font(Typography.headline())
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: Spacing.sm) {
                        Label(dayLabel, systemImage: "calendar")
                        Label("\(startTime) – \(endTime)", systemImage: "clock")
                    }
                    .font(Typography.caption())
                    .foregroundStyle(Theme.textSecondary)

                    if let room = course.room, !room.isEmpty {
                        Label(room, systemImage: "mappin.circle")
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer()
            }
        }
        .opacity(item.isSelected ? 1.0 : 0.5)
        .contentShape(Rectangle())
        .onTapGesture {
            ocrService.toggleSelection(id: item.id)
        }
    }

    // MARK: - Helpers

    private func dayString(_ day: String) -> String {
        guard let d = Int(day), d >= 0, d <= 6 else { return "?" }
        return "週\(Weekday.label(for: d))"
    }
}

// MARK: - Preview

#Preview {
    ScheduleOCRResultSheet(ocrService: ScheduleOCRService()) { _ in }
        .preferredColorScheme(.dark)
}
