import SwiftUI
import PhotosUI

// MARK: - ScheduleView

/// 課表主頁（Tab 1）。
/// 頂部 weekday selector → 當日課程列表 → 新增/編輯/刪除。
struct ScheduleView: View {
    @EnvironmentObject private var sync: SyncService
    @StateObject private var ocrService = ScheduleOCRService()

    /// 目前選中的星期（0=日…6=六），預設為「今天」。
    @State private var selectedDay: Int = ScheduleView.todayWeekday()
    @State private var editingCourse: Course? = nil
    @State private var showAddSheet = false
    @State private var dayTapCount = 0
    @State private var showOCRResults = false
    @State private var ocrPhotoItem: PhotosPickerItem? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    daySelectorBar
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.sm)
                        .padding(.bottom, Spacing.md)

                    contentArea
                }
            }
            .navigationTitle("課表")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PhotosPicker(
                        selection: $ocrPhotoItem,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "camera")
                                .font(.system(size: 14, weight: .semibold))
                            Text("圖片辨識")
                                .font(Typography.caption())
                        }
                        .foregroundStyle(Theme.violet)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.accent2)
                    }
                }
            }
            .onChange(of: ocrPhotoItem) { newItem in
                guard let newItem else { return }
                // Present the sheet FIRST so the upload/recognizing progress is
                // visible immediately, then run recognition. Otherwise the
                // picker just closes and the screen looks frozen for the whole
                // (potentially minute-long) OCR round-trip.
                ocrService.reset()
                showOCRResults = true
                Task {
                    guard let data = try? await newItem.loadTransferable(type: Data.self) else {
                        ocrService.failWith("無法讀取所選圖片")
                        ocrPhotoItem = nil
                        return
                    }
                    await ocrService.recognize(imageData: data)
                    ocrPhotoItem = nil
                }
            }
            .sheet(isPresented: $showOCRResults) {
                ScheduleOCRResultSheet(ocrService: ocrService) { courses in
                    importCourses(courses)
                }
            }
            .refreshable {
                await sync.refresh()
            }
            .sheet(isPresented: $showAddSheet) {
                ScheduleEditSheet(day: selectedDay) { course in
                    sync.upsertCourse(course)
                }
            }
            .sheet(item: $editingCourse) { course in
                ScheduleEditSheet(course: course, day: selectedDay) { updated in
                    sync.upsertCourse(updated)
                } onDelete: { id in
                    sync.deleteCourse(id: id)
                }
            }
            .task {
                if !sync.didLoadOnce {
                    await sync.load()
                }
            }
        }
        .mioSelectionFeedback(trigger: dayTapCount)
    }

    // MARK: - Day Selector

    /// 一排 weekday 按鈕（週一–週日）。
    private var daySelectorBar: some View {
        // 顯示順序：一二三四五六日
        let orderedDays = [1, 2, 3, 4, 5, 6, 0]
        return HStack(spacing: Spacing.sm) {
            ForEach(orderedDays, id: \.self) { day in
                dayButton(for: day)
            }
        }
    }

    private func dayButton(for day: Int) -> some View {
        let isSelected = day == selectedDay
        let isToday = day == ScheduleView.todayWeekday()

        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                selectedDay = day
            }
            dayTapCount += 1
        } label: {
            VStack(spacing: Spacing.xs) {
                Text(Weekday.label(for: day))
                    .font(Typography.subheadline())
                    .fontWeight(isSelected ? .bold : .regular)
                    .foregroundStyle(isSelected ? .white : Theme.textSecondary)

                if isToday {
                    Circle()
                        .fill(isSelected ? .white : Theme.accent2)
                        .frame(width: 5, height: 5)
                } else {
                    Circle()
                        .fill(Color.clear)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.sm)
            .background(
                Group {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.accent, Theme.violet],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Content Area (loading / error / empty / list)

    @ViewBuilder
    private var contentArea: some View {
        switch sync.status {
        case .loading where !sync.didLoadOnce:
            Spacer()
            LoadingView(message: "載入課表中…")
            Spacer()
        case .error(let msg) where !sync.didLoadOnce:
            Spacer()
            ErrorStateView(message: msg) {
                Task { await sync.refresh() }
            }
            Spacer()
        default:
            let filtered = coursesForSelectedDay
            if filtered.isEmpty {
                Spacer()
                EmptyStateView(
                    systemImage: "moon.zzz",
                    title: "今天沒有課",
                    message: "點右上角 + 新增課程",
                    actionTitle: "新增課程"
                ) {
                    showAddSheet = true
                }
                Spacer()
            } else {
                courseList(filtered)
            }
        }
    }

    // MARK: - Course List

    private func courseList(_ courses: [Course]) -> some View {
        ScrollView {
            LazyVStack(spacing: Spacing.md) {
                ForEach(courses) { course in
                    CourseCardView(course: course, isActive: isCourseActive(course))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingCourse = course
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                                    sync.deleteCourse(id: course.id)
                                }
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                            Button {
                                editingCourse = course
                            } label: {
                                Label("編輯", systemImage: "pencil")
                            }
                        }
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.95).combined(with: .opacity),
                            removal: .scale(scale: 0.9).combined(with: .opacity)
                        ))
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.xxl)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: courses)
        }
    }

    // MARK: - Import

    /// Import recognized courses, deduplicating by name+day+start.
    private func importCourses(_ courses: [Course]) {
        let existingKeys = Set(sync.courses.map { "\($0.name)|\($0.day)|\($0.start)" })
        for course in courses {
            let key = "\(course.name)|\(course.day)|\(course.start)"
            if !existingKeys.contains(key) {
                sync.upsertCourse(course)
            }
        }
    }

    // MARK: - Helpers

    private var coursesForSelectedDay: [Course] {
        sync.courses
            .filter { $0.dayInt == selectedDay }
            .sorted { $0.start < $1.start }
    }

    /// 判斷課程是否正在上（當天 + 當前時間在 start ≤ now < end，台北 UTC+8）
    private func isCourseActive(_ course: Course) -> Bool {
        guard course.dayInt == ScheduleView.todayWeekday() else { return false }
        let now = ScheduleView.nowInTaipei()
        return course.start <= now && now < course.end
    }

    /// 取得台北時區的「今天星期幾」（0=日）
    static func todayWeekday() -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        let weekday = cal.component(.weekday, from: Date()) // 1=Sun...7=Sat
        return weekday - 1 // 0=Sun...6=Sat
    }

    /// 台北時區的 HH:MM 字串（用來跟 Course.start/end 比較）
    static func nowInTaipei() -> String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date())
    }
}

// MARK: - CourseCardView

/// 單堂課程卡片（玻璃質感）。
private struct CourseCardView: View {
    let course: Course
    let isActive: Bool

    var body: some View {
        GlassCard(padding: Spacing.md) {
            HStack(spacing: Spacing.md) {
                // 左側時間色條
                timeBar

                // 右側內容
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(course.name)
                        .font(Typography.headline())
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: Spacing.sm) {
                        Label(timeRangeText, systemImage: "clock")
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textSecondary)

                        if let periodLabel = matchingPeriodLabel {
                            Text(periodLabel)
                                .font(Typography.caption())
                                .foregroundStyle(Theme.violet)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Theme.violet.opacity(0.15),
                                    in: Capsule(style: .continuous)
                                )
                        }
                    }

                    if let room = course.room, !room.isEmpty {
                        Label(room, systemImage: "mappin.circle")
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer(minLength: 0)

                if isActive {
                    activeBadge
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(
                    isActive
                        ? LinearGradient(colors: [Theme.accent, Theme.violet], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color.clear], startPoint: .top, endPoint: .bottom),
                    lineWidth: isActive ? 1.5 : 0
                )
        )
    }

    private var timeBar: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(
                isActive
                    ? LinearGradient(colors: [Theme.accent, Theme.violet], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [Theme.violet.opacity(0.5), Theme.accent2.opacity(0.3)], startPoint: .top, endPoint: .bottom)
            )
            .frame(width: 4, height: 44)
    }

    private var activeBadge: some View {
        Text("上課中")
            .font(Typography.caption())
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Gradients.accent)
            )
    }

    private var timeRangeText: String {
        "\(course.start) – \(course.end)"
    }

    /// 嘗試找出對應的「節次」label。
    private var matchingPeriodLabel: String? {
        Period.all.first(where: { $0.start == course.start && $0.end == course.end })?.label
    }
}

// MARK: - Preview

#Preview {
    ScheduleView()
        .environmentObject(SyncService())
        .preferredColorScheme(.dark)
}
