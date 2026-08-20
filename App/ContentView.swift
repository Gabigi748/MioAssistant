import SwiftUI

/// Root tab bar (spec §3: native `TabView`, 5 tabs, system handles safe area).
struct ContentView: View {
    @State private var selection: Tab = .chat

    enum Tab: Hashable {
        case schedule, reminders, chat, recommend, system
    }

    var body: some View {
        TabView(selection: $selection) {
            ScheduleView()
                .tabItem { Label("課表", systemImage: "calendar") }
                .tag(Tab.schedule)

            RemindersView()
                .tabItem { Label("提醒", systemImage: "bell.fill") }
                .tag(Tab.reminders)

            ChatView()
                .tabItem {
                    Label("聊天", systemImage: "bubble.left.and.bubble.right.fill")
                }
                .tag(Tab.chat)

            RecommendView()
                .tabItem { Label("推薦", systemImage: "sparkles") }
                .tag(Tab.recommend)

            SystemView()
                .tabItem { Label("系統", systemImage: "chart.bar.fill") }
                .tag(Tab.system)
        }
        .tint(Theme.accent)
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
        .preferredColorScheme(.dark)
}
