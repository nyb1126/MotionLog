import SwiftUI

enum MotionTheme {
    static let brand = adaptive(light:(0.031,0.498,0.514),dark:(0.235,0.765,0.780))
    static let swim = adaptive(light:(0.141,0.467,0.784),dark:(0.365,0.675,1.000))
    static let strength = adaptive(light:(0.839,0.416,0.129),dark:(1.000,0.635,0.310))
    static let cardio = adaptive(light:(0.145,0.502,0.322),dark:(0.310,0.765,0.490))

    static func color(for type: SportType) -> Color {
        switch type { case .swim: swim; case .strength: strength; case .cardio: cardio }
    }

    private static func adaptive(light:(Double,Double,Double),dark:(Double,Double,Double))->Color {
        Color(uiColor:UIColor{traits in let value=traits.userInterfaceStyle == .dark ? dark:light;return UIColor(red:value.0,green:value.1,blue:value.2,alpha:1)})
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
