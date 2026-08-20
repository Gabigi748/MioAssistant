import SwiftUI

/// Sheet showing OCR recognition results with selectable course list.
/// User can toggle individual courses and confirm import.
struct ScheduleOCRResultSheet: View {
    @ObservedObject var ocrService: ScheduleOCRService
    @Environment(\.dismiss) private var dismiss

    let onImport: ([Course]) -> Void

    @State private var tapTrigger = 0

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
                        LoadingView(message: "上傳圖片中…")
                    case .recognizing:
                        LoadingView(message: "小澪正在辨識課表…")
                    case .error(let msg):
                        errorView(msg)
                    case .done:
                        resultsList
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
