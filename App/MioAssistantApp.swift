import SwiftUI

@main
struct MioAssistantApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var sync = SyncService()

    init() {
        // Wire reminder/course data changes to local notification scheduling.
        // `SyncService` fires `onRemindersChanged` on every load/mutation; we
        // rebuild the full notification set (reminders + fixed + course alerts).
        // Captured weakly-ish via a stored closure set in `.onAppear` to avoid
        // referencing `sync` before it's initialized here.
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if appState.isUnlocked {
                    ContentView()
                } else {
                    LoginView()
                }
            }
            .environmentObject(appState)
            .environmentObject(sync)
            .preferredColorScheme(.dark)
            .tint(Theme.accent)
            .task(id: appState.isUnlocked) {
                // Only start syncing / scheduling once the user is unlocked.
                guard appState.isUnlocked else { return }

                // Rebuild notifications whenever courses/reminders change.
                sync.onRemindersChanged = { reminders, fixedReminders in
                    NotificationManager.shared.syncReminders(
                        reminders: reminders,
                        fixedReminders: fixedReminders,
                        courses: sync.courses
                    )
                }

                // Ask for notification permission, then pull fresh data.
                await NotificationManager.shared.requestAuthorization()
                await sync.load()

                // Ensure a schedule pass after the initial load (covers the
                // case where cached data already satisfied the views).
                NotificationManager.shared.syncReminders(
                    reminders: sync.reminders,
                    fixedReminders: sync.fixedReminders,
                    courses: sync.courses
                )
            }
        }
    }
}
