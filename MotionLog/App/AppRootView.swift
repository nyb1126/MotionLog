import SwiftUI

struct AppRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var environment: AppEnvironment

    var body: some View {
        TabView {
            NavigationStack { HomeView(environment: environment) }
                .tabItem { Label("今日", systemImage: "house.fill") }
            NavigationStack { HistoryView(environment: environment) }
                .tabItem { Label("记录", systemImage: "calendar") }
            NavigationStack { AnalyticsView(environment: environment) }
                .tabItem { Label("统计", systemImage: "chart.bar.xaxis") }
            NavigationStack { SettingsView(environment: environment) }
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .preferredColorScheme(colorScheme)
        .task {
            await environment.reconcileNotifications()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await environment.reconcileNotifications() }
        }
    }

    private var colorScheme:ColorScheme? { switch environment.settings.appearance {case "light":.light;case "dark":.dark;default:nil} }
}
