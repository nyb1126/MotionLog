import SwiftUI
import Charts

struct AnalyticsView: View {
    @Bindable var environment: AppEnvironment
    @State private var range: AnalyticsRange = .week
    @State private var filter: SportType?

    private var filtered: [WorkoutSummary] {
        let start = range.startDate
        return environment.completedWorkouts.filter { $0.startAt >= start && (filter == nil || $0.type == filter) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("统计周期", selection: $range) { ForEach(AnalyticsRange.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                Picker("运动类型", selection: $filter) { Text("全部").tag(SportType?.none); ForEach(SportType.allCases) { Text($0.title).tag(Optional($0)) } }.pickerStyle(.segmented)
                HStack(spacing:12) {
                    MetricCard(title:"训练次数") { Text("\(filtered.count)").font(.title.bold()) }
                    MetricCard(title:"总时长") { Text(filtered.reduce(0){$0+$1.durationSec}.durationText).font(.title3.bold()) }
                }
                Text("每日训练时长").font(.title2.bold())
                if filtered.isEmpty {
                    ContentUnavailableView("当前周期没有记录", systemImage:"chart.bar", description:Text("统计仅使用已完成的真实训练。"))
                } else {
                    Chart(filtered) { workout in
                        BarMark(x:.value("日期", workout.startAt, unit:.day), y:.value("分钟", Double(workout.durationSec)/60))
                            .foregroundStyle(by:.value("类型", workout.type.title))
                    }
                    .chartForegroundStyleScale(["游泳":MotionTheme.swim,"力量":MotionTheme.strength,"有氧及其他":MotionTheme.cardio])
                    .frame(height:240)
                    .accessibilityLabel("每日训练时长图表，共 \(filtered.count) 次训练")
                    Text(summaryText).font(.callout).foregroundStyle(.secondary)
                }
            }.padding(16)
        }
        .background(Color(uiColor:.secondarySystemBackground))
        .navigationTitle("统计")
    }

    private var summaryText: String {
        let byType = Dictionary(grouping:filtered, by:\.type).mapValues(\.count)
        return SportType.allCases.map { "\($0.title) \(byType[$0,default:0]) 次" }.joined(separator:"，")
    }
}

private enum AnalyticsRange: String, CaseIterable, Identifiable {
    case week, month, year
    var id:String { rawValue }
    var title:String { switch self { case .week:"周"; case .month:"月"; case .year:"年" } }
    var startDate:Date {
        let calendar=Calendar(identifier:.iso8601); let component:Calendar.Component = self == .week ? .weekOfYear : self == .month ? .month : .year
        return calendar.dateInterval(of:component, for:Date())?.start ?? .distantPast
    }
}
