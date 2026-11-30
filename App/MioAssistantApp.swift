import SwiftUI

@main
struct MioAssistantApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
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
            .onChange(of: scenePhase) { phase in
                switch phase {
                case .active:
                    // Catch up on anything 小澪 sent while we were away.
                    Task { await InboxService.shared.poll() }
                case .background:
                    InboxService.scheduleBackgroundRefresh()
                default:
                    break
                }
            }
            .task(id: appState.isUnlocked) {
                // Only start syncing / scheduling once the user is unlocked.
                guard appState.isUnlocked else { return }

                // Rebuild notifications whenever courses/reminders change.
                let syncService = sync
                syncService.onRemindersChanged = { reminders, fixedReminders in
                    NotificationManager.shared.syncReminders(
                        reminders: reminders,
                        fixedReminders: fixedReminders,
                        courses: syncService.courses
                    )
                }

                // Ask for notification permission, then pull fresh data.
                let granted = await NotificationManager.shared.requestAuthorization()
                await sync.load()

                // Ensure a schedule pass after the initial load (only if permission granted).
                if granted {
                    NotificationManager.shared.syncReminders(
                        reminders: sync.reminders,
                        fixedReminders: sync.fixedReminders,
                        courses: sync.courses
                    )
                }
            }
        }
    }
}
