import SwiftUI

/// 新增/編輯課程的表單 Sheet。
/// 由 ScheduleView 呈現，透過 `onSave` closure 回傳結果（呼叫 sync.upsertCourse）。
struct ScheduleEditSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 若有傳入，代表「編輯」；nil 代表「新增」。
    private let existingCourse: Course?
    private let onSave: (Course) -> Void
    private let onDelete: ((String) -> Void)?

    // Form state
    @State private var name: String = ""
    @State private var selectedDay: Int = 1
    @State private var startTime: Date = ScheduleEditSheet.defaultStart()
    @State private var endTime: Date = ScheduleEditSheet.defaultEnd()
    @State private var room: String = ""
    @State private var saveTapCount = 0

    /// 新增模式（帶入預設 day）。
    init(day: Int, onSave: @escaping (Course) -> Void) {
        self.existingCourse = nil
        self.onSave = onSave
        self.onDelete = nil
        _selectedDay = State(initialValue: day)
    }

    /// 編輯模式（預填既有資料）。
    init(course: Course, day: Int, onSave: @escaping (Course) -> Void, onDelete: ((String) -> Void)? = nil) {
        self.existingCourse = course
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: course.name)
        _selectedDay = State(initialValue: course.dayInt)
        _startTime = State(initialValue: ScheduleEditSheet.timeFromHHMM(course.start))
        _endTime = State(initialValue: ScheduleEditSheet.timeFromHHMM(course.end))
        _room = State(initialValue: course.room ?? "")
    }

    private var isEditing: Bool { existingCourse != nil }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Spacing.lg) {
                        // 課名
                        formField(title: "課程名稱") {
                            TextField("例如：微積分", text: $name)
                                .font(Typography.body())
                                .foregroundStyle(Theme.textPrimary)
                                .padding(Spacing.md)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
                                        .strokeBorder(Theme.cardBorder, lineWidth: 1)
                                )
                        }

                        // 週幾
                        formField(title: "星期") {
                            dayPickerRow
                        }

                        // 開始/結束時間
                        HStack(spacing: Spacing.md) {
                            formField(title: "開始") {
                                timePicker(selection: $startTime)
                            }
                            formField(title: "結束") {
                                timePicker(selection: $endTime)
                            }
                        }

                        // 快速節次選取
                        formField(title: "快速選取節次") {
                            periodQuickPicker
                        }

                        // 教室
                        formField(title: "教室（選填）") {
                            TextField("例如：E3-205", text: $room)
                                .font(Typography.body())
                                .foregroundStyle(Theme.textPrimary)
                                .padding(Spacing.md)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
                                        .strokeBorder(Theme.cardBorder, lineWidth: 1)
                                )
                        }

                        // 儲存按鈕
                        PrimaryButton(
                            title: isEditing ? "儲存變更" : "新增課程",
                            systemImage: isEditing ? "checkmark" : "plus",
                            isEnabled: canSave
                        ) {
                            saveTapCount += 1
                            performSave()
                        }
                        .padding(.top, Spacing.md)
                    }
                    .padding(Spacing.lg)
                }
            }
            .navigationTitle(isEditing ? "編輯課程" : "新增課程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                if isEditing, onDelete != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) {
                            if let course = existingCourse {
                                onDelete?(course.id)
                                dismiss()
                            }
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(Theme.danger)
                        }
                    }
                }
            }
            .mioTapFeedback(trigger: saveTapCount)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Day picker (compact row)

    private var dayPickerRow: some View {
        let orderedDays = [1, 2, 3, 4, 5, 6, 0]
        return HStack(spacing: Spacing.xs) {
            ForEach(orderedDays, id: \.self) { day in
                let isSelected = day == selectedDay
                Button {
                    selectedDay = day
                } label: {
                    Text(Weekday.label(for: day))
                        .font(Typography.subheadline())
                        .fontWeight(isSelected ? .bold : .regular)
                        .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.sm)
                        .background(
                            isSelected
                                ? AnyShapeStyle(Gradients.accent)
                                : AnyShapeStyle(Color.clear),
                            in: Capsule(style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Time picker

    private func timePicker(selection: Binding<Date>) -> some View {
        DatePicker("", selection: selection, displayedComponents: .hourAndMinute)
            .datePickerStyle(.compact)
            .labelsHidden()
            .tint(Theme.accent2)
            .environment(\.locale, Locale(identifier: "zh_TW"))
    }

    // MARK: - Period quick picker (horizontal scroll)

    private var periodQuickPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                ForEach(Period.all) { period in
                    Button {
                        startTime = ScheduleEditSheet.timeFromHHMM(period.start)
                        endTime = ScheduleEditSheet.timeFromHHMM(period.end)
                    } label: {
                        Text(period.label)
                            .font(Typography.caption())
                            .foregroundStyle(isPeriodSelected(period) ? .white : Theme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                isPeriodSelected(period)
                                    ? AnyShapeStyle(Gradients.mio)
                                    : AnyShapeStyle(Theme.card),
                                in: Capsule(style: .continuous)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isPeriodSelected(period) ? Color.clear : Theme.cardBorder,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func isPeriodSelected(_ period: Period) -> Bool {
        let startHHMM = ScheduleEditSheet.hhmmFromDate(startTime)
        let endHHMM = ScheduleEditSheet.hhmmFromDate(endTime)
        return period.start == startHHMM && period.end == endHHMM
    }

    // MARK: - Form field helper

    private func formField<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .font(Typography.subheadline())
                .foregroundStyle(Theme.textSecondary)
            content()
        }
    }

    // MARK: - Save

    private func performSave() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }

        let course = Course(
            id: existingCourse?.id ?? Course.newID(),
            name: trimmedName,
            day: "\(selectedDay)",
            start: ScheduleEditSheet.hhmmFromDate(startTime),
            end: ScheduleEditSheet.hhmmFromDate(endTime),
            room: room.isEmpty ? nil : room
        )
        onSave(course)
        dismiss()
    }

    // MARK: - Time utilities

    /// 預設開始時間 08:10
    static func defaultStart() -> Date {
        dateFromComponents(hour: 8, minute: 10)
    }

    /// 預設結束時間 09:00
    static func defaultEnd() -> Date {
        dateFromComponents(hour: 9, minute: 0)
    }

    static func timeFromHHMM(_ hhmm: String) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return defaultStart() }
        return dateFromComponents(hour: parts[0], minute: parts[1])
    }

    static func hhmmFromDate(_ date: Date) -> String {
        let cal = Calendar.current
        let h = cal.component(.hour, from: date)
        let m = cal.component(.minute, from: date)
        return String(format: "%02d:%02d", h, m)
    }

    private static func dateFromComponents(hour: Int, minute: Int) -> Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return Calendar.current.date(from: comps) ?? Date()
    }
}

// MARK: - Preview

#Preview {
    ScheduleEditSheet(day: 1) { _ in }
        .preferredColorScheme(.dark)
}
