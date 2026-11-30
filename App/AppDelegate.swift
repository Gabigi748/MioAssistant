import UIKit
import UserNotifications

/// Routes notification taps to the chat tab.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var selectedTab: ContentView.Tab = .chat
    private init() {}
}

/// UIKit delegate: registers the inbox background task and handles
/// notification taps (inbox notifications open the chat tab).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        InboxService.registerBackgroundTask()
        InboxService.scheduleBackgroundRefresh()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let isInbox = response.notification.request.identifier.hasPrefix(InboxService.notificationPrefix)
        if isInbox {
            Task { @MainActor in
                AppRouter.shared.selectedTab = .chat
                completionHandler()
            }
        } else {
            completionHandler()
        }
    }

    /// Keep previous behaviour for reminders (no foreground banner); inbox
    /// messages are inserted into chat directly while in the foreground.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if notification.request.identifier.hasPrefix(InboxService.notificationPrefix) {
            completionHandler([.banner, .sound])
        } else {
            completionHandler([])
        }
    }
}
