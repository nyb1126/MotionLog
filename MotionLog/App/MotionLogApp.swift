import SwiftUI
import SwiftData

@main
struct MotionLogApp: App {
    @State private var bootstrap = AppBootstrap()

    var body: some Scene {
        WindowGroup {
            Group {
                if let environment = bootstrap.environment {
                    AppRootView(environment: environment)
                        .modelContainer(environment.container)
                } else {
                    DatabaseFailureView(bootstrap: bootstrap)
                }
            }
            .tint(MotionTheme.brand)
        }
    }
}

private struct DatabaseFailureView: View {
    let bootstrap: AppBootstrap

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("无法打开数据库", systemImage: "externaldrive.badge.exclamationmark")
            } description: {
                Text(bootstrap.errorMessage ?? "本地数据库暂时不可用")
            } actions: {
                Button("重试") { bootstrap.load() }
                    .buttonStyle(.borderedProminent)
                    .disabled(bootstrap.isLoading)
            }
            .navigationTitle("MotionLog")
        }
    }
}
