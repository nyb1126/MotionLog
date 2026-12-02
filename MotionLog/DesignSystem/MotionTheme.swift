import SwiftUI

enum MotionTheme {
    static let brand = Color(red: 0.031, green: 0.498, blue: 0.514)
    static let swim = Color(red: 0.141, green: 0.467, blue: 0.784)
    static let strength = Color(red: 0.839, green: 0.416, blue: 0.129)
    static let cardio = Color(red: 0.145, green: 0.502, blue: 0.322)

    static func color(for type: SportType) -> Color {
        switch type { case .swim: swim; case .strength: strength; case .cardio: cardio }
    }
}

struct MetricCard<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

extension Int {
    var durationText: String {
        let hours = self / 3600
        let minutes = (self % 3600) / 60
        if hours > 0 { return "\(hours) 小时 \(minutes) 分钟" }
        return "\(minutes) 分钟"
    }
}

extension Double {
    var distanceText: String {
        self >= 1000 ? String(format: "%.2f 公里", self / 1000) : String(format: "%.0f 米", self)
    }
}
