import SwiftUI
import UserNotifications
import UIKit

/// 提醒 tab — full implementation.
/// Shows one-shot reminders and fixed weekly reminders.
/// All data flows through `SyncService` (EnvironmentObject).
struct RemindersView: View {
    @EnvironmentObject private var sync: SyncService

    @State private var showAddSheet = false
    @State private var editingReminder: Reminder? = nil
    @State private var editingFixed: FixedReminder? = nil
    @State private var tapTrigger = 0
    @State private var notificationRequested = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var testNotificationSent = false

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Notification permission banner
                    if notificationStatus == .denied || notificationStatus == .notDetermined {
                        notificationBanner
                    }

                    Group {
                        if !sync.didLoadOnce && sync.status == .loading {
                            LoadingView(message: "載入提醒中…")
                        } else if sync.reminders.isEmpty && sync.fixedReminders.isEmpty {
                            EmptyStateView(
                                systemImage: "bell.slash",
                                title: "還沒有提醒",
                                message: "點右上角 + 新增提醒吧！",
                                actionTitle: "新增提醒"
                            ) {
                                showAddSheet = true
                            }
                        } else {
                            remindersList
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .navigationTitle("提醒")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        tapTrigger += 1
                        NotificationManager.shared.scheduleTestNotification()
                        testNotificationSent = true
                    } label: {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 14, weight: .semibold))
                            Text("測試")
                                .font(Typography.caption())
                        }
                        .foregroundStyle(Theme.violet)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        tapTrigger += 1
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .refreshable {
                await sync.refresh()
            }
            .sheet(isPresented: $showAddSheet) {
                ReminderEditSheet(mode: .add)
                    .environmentObject(sync)
            }
            .sheet(item: $editingReminder) { reminder in
                ReminderEditSheet(mode: .editReminder(reminder))
                    .environmentObject(sync)
            }
            .sheet(item: $editingFixed) { fixed in
                ReminderEditSheet(mode: .editFixed(fixed))
                    .environmentObject(sync)
            }
            .mioTapFeedback(trigger: tapTrigger)
            .task {
                // Check notification status
                notificationStatus = await NotificationManager.shared.authorizationStatus()

                if !notificationRequested {
                    notificationRequested = true
                    let granted = await NotificationManager.shared.requestAuthorization()
                    notificationStatus = granted ? .authorized : .denied
                }
                if !sync.didLoadOnce {
                    await sync.load()
                }
            }
            .alert("測試通知已排程", isPresented: $testNotificationSent) {
                Button("好") { }
            } message: {
                Text("5 秒後會收到一則測試通知\n（請確保 App 在背景或鎖屏）")
            }
        }
    }

    // MARK: - Notification Permission Banner

    private var notificationBanner: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: "bell.slash.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.warning)

            VStack(alignment: .leading, spacing: 2) {
                Text(notificationStatus == .denied ? "通知已關閉" : "通知尚未授權")
                    .font(Typography.subheadline())
                    .foregroundStyle(Theme.textPrimary)
                Text(notificationStatus == .denied ? "請到設定中開啟通知權限" : "點擊開啟以接收提醒")
                    .font(Typography.caption())
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer()

            Button {
                if notificationStatus == .denied {
                    // Open system settings
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } else {
                    Task {
                        let granted = await NotificationManager.shared.requestAuthorization()
                        notificationStatus = granted ? .authorized : .denied
                    }
                }
            } label: {
                Text(notificationStatus == .denied ? "去設定" : "開啟")
                    .font(Typography.caption())
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.sm)
                    .background(Gradients.accent, in: Capsule(style: .continuous))
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(Theme.warning.opacity(0.1))
    }

    // MARK: - List

    private var remindersList: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.lg) {
                // One-shot reminders section
                if !sync.reminders.isEmpty {
                    sectionHeader(title: "一次性提醒", systemImage: "clock")

                    ForEach(sortedReminders) { reminder in
                        oneShotCard(reminder)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.95).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }

                // Fixed reminders section
                if !sync.fixedReminders.isEmpty {
                    sectionHeader(title: "固定提醒", systemImage: "repeat")
                        .padding(.top, sync.reminders.isEmpty ? 0 : Spacing.md)

                    ForEach(sync.fixedReminders) { fixed in
                        fixedCard(fixed)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.95).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: sync.reminders.count)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: sync.fixedReminders.count)
        }
    }

    // MARK: - Sorted Reminders

    /// One-shot reminders sorted by date+time; expired ones go to end.
    private var sortedReminders: [Reminder] {
        sync.reminders.sorted { a, b in
            let aExpired = isExpired(a)
            let bExpired = isExpired(b)
            if aExpired != bExpired { return !aExpired }
            let aKey = "\(a.date) \(a.time)"
            let bKey = "\(b.date) \(b.time)"
            return aKey < bKey
        }
    }

    /// Cached formatter — building a DateFormatter is expensive and this is
    /// called in the sort hot path + once per card on every re-render.
    private static let expiryFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.timeZone = TimeZone(identifier: "Asia/Taipei")
        return f
    }()

    private func isExpired(_ reminder: Reminder) -> Bool {
        guard let target = Self.expiryFormatter.date(from: "\(reminder.date) \(reminder.time)") else { return false }
        return target < Date()
    }

    // MARK: - Section Header

    private func sectionHeader(title: String, systemImage: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent2)
            Text(title)
                .font(Typography.headline())
                .foregroundStyle(Theme.textPrimary)
            Spacer()
        }
        .padding(.horizontal, Spacing.xs)
    }

    // MARK: - One-shot Card

    private func oneShotCard(_ reminder: Reminder) -> some View {
        let expired = isExpired(reminder)
        return GlassCard {
            HStack(spacing: Spacing.md) {
                // Icon circle
                ZStack {
                    Circle()
                        .fill(Gradients.accent.opacity(expired ? 0.3 : 1.0))
                        .frame(width: 40, height: 40)
                    Image(systemName: "bell")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }

                // Content
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(reminder.name)
                        .font(Typography.headline())
                        .foregroundStyle(expired ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: Spacing.sm) {
                        Label(formatDate(reminder.date), systemImage: "calendar")
                        Label(reminder.time, systemImage: "clock")
                    }
                    .font(Typography.caption())
                    .foregroundStyle(expired ? Theme.textTertiary : Theme.textSecondary)
                }

                Spacer()

                if expired {
                    Text("已過期")
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(
                            Capsule().fill(Color.white.opacity(0.06))
                        )
                }
            }
        }
        .opacity(expired ? 0.6 : 1.0)
        .contentShape(Rectangle())
        .onTapGesture {
            tapTrigger += 1
            editingReminder = reminder
        }
        .contextMenu {
            Button(role: .destructive) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    sync.deleteReminder(id: reminder.id)
                }
            } label: {
                Label("刪除", systemImage: "trash")
            }
        }
    }

    // MARK: - Fixed Card

    private func fixedCard(_ fixed: FixedReminder) -> some View {
        GlassCard {
            HStack(spacing: Spacing.md) {
                // Icon circle
                ZStack {
                    Circle()
                        .fill(Gradients.mio.opacity(fixed.on ? 1.0 : 0.3))
                        .frame(width: 40, height: 40)
                    Image(systemName: "repeat")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }

                // Content
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(fixed.name)
                        .font(Typography.headline())
                        .foregroundStyle(fixed.on ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: Spacing.sm) {
                        Label(
                            fixed.day == -1 ? "每天" : "週\(Weekday.label(for: fixed.day))",
                            systemImage: "calendar"
                        )
                        Label(fixed.time, systemImage: "clock")
                    }
                    .font(Typography.caption())
                    .foregroundStyle(fixed.on ? Theme.textSecondary : Theme.textTertiary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { fixed.on },
                    set: { newVal in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            sync.toggleFixedReminder(id: fixed.id, on: newVal)
                        }
                    }
                ))
                .tint(Theme.accent)
                .labelsHidden()
            }
        }
        .opacity(fixed.on ? 1.0 : 0.5)
        .contentShape(Rectangle())
        .onTapGesture {
            tapTrigger += 1
            editingFixed = fixed
        }
        .contextMenu {
            Button(role: .destructive) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    sync.deleteFixedReminder(id: fixed.id)
                }
            } label: {
                Label("刪除", systemImage: "trash")
            }
        }
    }

    // MARK: - Date Formatting

    private func formatDate(_ dateStr: String) -> String {
        // "2025-08-20" → "8/20"
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3,
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return dateStr }
        return "\(month)/\(day)"
    }
}

// MARK: - Edit Sheet

/// Sheet for adding or editing a reminder (one-shot or fixed).
struct ReminderEditSheet: View {
    @EnvironmentObject private var sync: SyncService
    @Environment(\.dismiss) private var dismiss

    enum Mode: Identifiable {
        case add
        case editReminder(Reminder)
        case editFixed(FixedReminder)

        var id: String {
            switch self {
            case .add: return "add"
            case .editReminder(let r): return "edit_\(r.id)"
            case .editFixed(let f): return "editf_\(f.id)"
            }
        }
    }

    let mode: Mode

    enum ReminderType: String, CaseIterable {
        case oneShot = "一次性"
        case fixed = "每週固定"
    }

    @State private var reminderType: ReminderType = .oneShot
    @State private var name: String = ""
    @State private var selectedDate: Date = Date()
    @State private var selectedTime: Date = Date()
    @State private var selectedDay: Int = 1 // Monday
    @State private var tapTrigger = 0

    private var isEditing: Bool {
        switch mode {
        case .add: return false
        default: return true
        }
    }

    private var sheetTitle: String {
        isEditing ? "編輯提醒" : "新增提醒"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Spacing.xl) {
                        // Type picker (only for add mode)
                        if !isEditing {
                            Picker("類型", selection: $reminderType) {
                                ForEach(ReminderType.allCases, id: \.self) { type in
                                    Text(type.rawValue).tag(type)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        // Name field
                        GlassCard(padding: Spacing.md) {
                            VStack(alignment: .leading, spacing: Spacing.sm) {
                                Text("名稱")
                                    .font(Typography.caption())
                                    .foregroundStyle(Theme.textSecondary)
                                TextField("提醒名稱", text: $name)
                                    .font(Typography.body())
                                    .foregroundStyle(Theme.textPrimary)
                                    .tint(Theme.accent)
                            }
                        }

                        // Date/Day picker
                        if reminderType == .oneShot {
                            GlassCard(padding: Spacing.md) {
                                VStack(alignment: .leading, spacing: Spacing.sm) {
                                    Text("日期")
                                        .font(Typography.caption())
                                        .foregroundStyle(Theme.textSecondary)
                                    DatePicker(
                                        "日期",
                                        selection: $selectedDate,
                                        displayedComponents: .date
                                    )
                                    .datePickerStyle(.compact)
                                    .labelsHidden()
                                    .tint(Theme.accent)
                                    .colorScheme(.dark)
                                }
                            }
                        } else {
                            GlassCard(padding: Spacing.md) {
                                VStack(alignment: .leading, spacing: Spacing.sm) {
                                    Text("每週幾")
                                        .font(Typography.caption())
                                        .foregroundStyle(Theme.textSecondary)
                                    dayPicker
                                }
                            }
                        }

                        // Time picker
                        GlassCard(padding: Spacing.md) {
                            VStack(alignment: .leading, spacing: Spacing.sm) {
                                Text("時間")
                                    .font(Typography.caption())
                                    .foregroundStyle(Theme.textSecondary)
                                DatePicker(
                                    "時間",
                                    selection: $selectedTime,
                                    displayedComponents: .hourAndMinute
                                )
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .tint(Theme.accent)
                                .colorScheme(.dark)
                            }
                        }

                        // Save button
                        PrimaryButton(
                            title: isEditing ? "儲存修改" : "新增",
                            systemImage: isEditing ? "checkmark" : "plus",
                            isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty
                        ) {
                            tapTrigger += 1
                            saveReminder()
                            dismiss()
                        }
                        .padding(.top, Spacing.md)

                        // Delete button (edit mode only)
                        if isEditing {
                            SecondaryButton(title: "刪除提醒", systemImage: "trash") {
                                deleteReminder()
                                dismiss()
                            }
                        }
                    }
                    .padding(Spacing.lg)
                }
            }
            .navigationTitle(sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .mioTapFeedback(trigger: tapTrigger)
            .onAppear { populateFromMode() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Day Picker

    private var dayPicker: some View {
        HStack(spacing: Spacing.sm) {
            // "每天" option (day = -1)
            let everyDaySelected = selectedDay == -1
            Button {
                selectedDay = -1
            } label: {
                Text("每天")
                    .font(Typography.callout())
                    .foregroundStyle(everyDaySelected ? .white : Theme.textSecondary)
                    .frame(width: 44, height: 36)
                    .background {
                        if everyDaySelected {
                            Capsule().fill(Gradients.accent)
                        }
                    }
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                everyDaySelected ? Color.clear : Theme.cardBorder,
                                lineWidth: 1
                            )
                    )
            }
            .buttonStyle(.plain)

            // Weekday options (0-6)
            ForEach(0..<7, id: \.self) { day in
                let isSelected = selectedDay == day
                Button {
                    selectedDay = day
                } label: {
                    Text(Weekday.label(for: day))
                        .font(Typography.callout())
                        .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background {
                            if isSelected {
                                Circle().fill(Gradients.accent)
                            }
                        }
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : Theme.cardBorder,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Populate

    private func populateFromMode() {
        switch mode {
        case .add:
            break
        case .editReminder(let r):
            reminderType = .oneShot
            name = r.name
            if let date = parseDateString(r.date) {
                selectedDate = date
            }
            if let time = parseTimeString(r.time) {
                selectedTime = time
            }
        case .editFixed(let f):
            reminderType = .fixed
            name = f.name
            selectedDay = f.day
            if let time = parseTimeString(f.time) {
                selectedTime = time
            }
        }
    }

    // MARK: - Save

    private func saveReminder() {
        let calendar = Calendar.current
        let timeComponents = calendar.dateComponents([.hour, .minute], from: selectedTime)
        let timeStr = String(format: "%02d:%02d", timeComponents.hour ?? 0, timeComponents.minute ?? 0)

        switch reminderType {
        case .oneShot:
            let dateComponents = calendar.dateComponents([.year, .month, .day], from: selectedDate)
            let dateStr = String(
                format: "%04d-%02d-%02d",
                dateComponents.year ?? 2025,
                dateComponents.month ?? 1,
                dateComponents.day ?? 1
            )

            let existingId: String? = {
                if case .editReminder(let r) = mode { return r.id }
                return nil
            }()

            let reminder = Reminder(
                id: existingId ?? UUID().uuidString,
                name: name.trimmingCharacters(in: .whitespaces),
                date: dateStr,
                time: timeStr
            )
            sync.upsertReminder(reminder)

        case .fixed:
            let existingId: String? = {
                if case .editFixed(let f) = mode { return f.id }
                return nil
            }()

            let fixed = FixedReminder(
                id: existingId ?? UUID().uuidString,
                name: name.trimmingCharacters(in: .whitespaces),
                day: selectedDay,
                time: timeStr,
                on: true
            )
            sync.upsertFixedReminder(fixed)
        }
    }

    // MARK: - Delete

    private func deleteReminder() {
        switch mode {
        case .editReminder(let r):
            sync.deleteReminder(id: r.id)
        case .editFixed(let f):
            sync.deleteFixedReminder(id: f.id)
        case .add:
            break
        }
    }

    // MARK: - Helpers

    private func parseDateString(_ str: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "Asia/Taipei")
        return formatter.date(from: str)
    }

    private func parseTimeString(_ str: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone(identifier: "Asia/Taipei")
        return formatter.date(from: str)
    }
}

// MARK: - Preview

#Preview {
    RemindersView()
        .environmentObject(SyncService())
        .preferredColorScheme(.dark)
}
