import SwiftUI
import Charts

struct AnalyticsView: View {
    @Bindable var environment: AppEnvironment
    @State private var period: AnalyticsPeriod = .week
    @State private var filter: SportType?
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var drafts: [WorkoutDraft] = []
    @State private var errorMessage: String?

    private var report: AnalyticsReport {
        let ranges = selectedRanges
        return MetricCalculator.analytics(drafts: drafts, range: ranges.current, previousRange: ranges.previous, filter: filter)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("统计周期", selection: $period) { ForEach(AnalyticsPeriod.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                if period == .custom {
                    DatePicker("开始日期", selection: $customStart, displayedComponents: .date)
                    DatePicker("结束日期", selection: $customEnd, displayedComponents: .date)
                }
                Picker("运动类型", selection: $filter) { Text("全部").tag(SportType?.none); ForEach(SportType.allCases) { Text($0.title).tag(Optional($0)) } }.pickerStyle(.segmented)
                HStack(spacing: 12) {
                    MetricCard(title: "训练次数") { Text("\(report.sessions)").font(.title.bold()) }
                    MetricCard(title: "总时长") { Text(report.totalDurationSec.durationText).font(.title3.bold()) }
                }
                comparisonSection
                distanceSection
                trendSection
                recordsSection
            }.padding(16)
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .navigationTitle("统计")
        .task { load() }
        .refreshable { load() }
        .alert("无法读取统计", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) { Button("好", role: .cancel) {} } message: { Text(errorMessage ?? "未知错误") }
    }

    private var comparisonSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("上期比较").font(.title2.bold())
            HStack {
                comparisonCard("次数", previous: "\(report.previousSessions)", percent: report.sessionChangePercent)
                comparisonCard("时长", previous: report.previousDurationSec.durationText, percent: report.durationChangePercent)
            }
        }
    }

    private func comparisonCard(_ title: String, previous: String, percent: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(percent.map { "\($0 >= 0 ? "+" : "")\($0.formatted(.number.precision(.fractionLength(1))))%" } ?? "无可比基准")
            Text("上期 \(previous)").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(.background, in: RoundedRectangle(cornerRadius: 14))
    }

    private var distanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("分运动距离与效率").font(.title2.bold())
            ForEach(SportType.allCases) { type in
                if filter == nil || filter == type { LabeledContent(type.title, value: distanceText(report.distanceBySport[type])) }
            }
            LabeledContent("游泳配速", value: paceText(report.swimPaceSecPer100M, unit: "/100m"))
            LabeledContent("跑步/步行配速", value: paceText(report.runWalkPaceSecPerKm, unit: "/km"))
            LabeledContent("骑行速度", value: report.cyclingSpeedKmPerHour.map { "\($0.formatted(.number.precision(.fractionLength(1)))) km/h" } ?? "—")
        }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var trendSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("每日训练时长").font(.title2.bold())
            if report.daily.isEmpty {
                ContentUnavailableView("当前周期没有记录", systemImage: "chart.bar", description: Text("统计仅使用已完成的真实训练。"))
            } else {
                Chart(report.daily) { point in BarMark(x: .value("日期", point.day), y: .value("分钟", Double(point.durationSec) / 60)).foregroundStyle(MotionTheme.brand) }
                    .frame(height: 240)
                    .accessibilityLabel("每日训练时长图表，共 \(report.sessions) 次训练，总计 \(report.totalDurationSec.durationText)")
                Text(report.daily.map { "\($0.day)：\($0.sessions) 次，\($0.durationSec.durationText)" }.joined(separator: "；"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("个人纪录").font(.title2.bold())
            LabeledContent("游泳最长无辅助距离", value: report.longestUnassistedM.map { "\($0.formatted()) 米" } ?? "—")
            LabeledContent("力量工作组训练量", value: "\(report.strengthVolumeKg.formatted()) kg")
            if report.strengthRecords.isEmpty { Text("当前周期没有力量动作纪录").foregroundStyle(.secondary) }
            ForEach(report.strengthRecords) { record in
                VStack(alignment: .leading) { Text(record.exerciseName).font(.headline); Text(strengthRecordText(record)).font(.callout).foregroundStyle(.secondary) }
            }
        }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 14))
    }

    private var selectedRanges: (current: AnalyticsDateRange, previous: AnalyticsDateRange) {
        var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
        let currentStart: Date; let currentEnd: Date
        if period == .custom { currentStart = min(customStart, customEnd); currentEnd = max(customStart, customEnd) }
        else {
            let component: Calendar.Component = period == .week ? .weekOfYear : period == .month ? .month : .year
            let interval = calendar.dateInterval(of: component, for: Date())!
            currentStart = interval.start; currentEnd = calendar.date(byAdding: .day, value: -1, to: interval.end)!
        }
        let start = calendar.startOfDay(for: currentStart); let end = calendar.startOfDay(for: currentEnd)
        let count = calendar.dateComponents([.day], from: start, to: end).day! + 1
        let previousEnd = calendar.date(byAdding: .day, value: -1, to: start)!
        let previousStart = calendar.date(byAdding: .day, value: -(count - 1), to: previousEnd)!
        return (AnalyticsDateRange(startDay: dayString(start), endDay: dayString(end)), AnalyticsDateRange(startDay: dayString(previousStart), endDay: dayString(previousEnd)))
    }

    private func load() { do { drafts = try environment.repository.exportDrafts() } catch { errorMessage = error.localizedDescription } }
    private func dayString(_ date: Date) -> String { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current; let p = calendar.dateComponents([.year, .month, .day], from: date); return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0) }
    private func distanceText(_ value: Double?) -> String { value.map { "\($0.formatted()) 米" } ?? "—" }
    private func paceText(_ seconds: Double?, unit: String) -> String { guard let seconds else { return "—" }; let value = Int(seconds.rounded()); return String(format: "%d:%02d%@", value / 60, value % 60, unit) }
    private func strengthRecordText(_ record: StrengthRecord) -> String { var values: [String] = []; if let v = record.maxWeightKg { values.append("最大重量 \(v.formatted()) kg") }; if let v = record.maxReps { values.append("最多 \(v) 次") }; if let v = record.maxDurationSec { values.append("最长 \(v) 秒") }; if let v = record.maxDistanceM { values.append("最远 \(v.formatted()) 米") }; values.append("总量 \(record.totalVolumeKg.formatted()) kg"); return values.joined(separator: " · ") }
}

private enum AnalyticsPeriod: String, CaseIterable, Identifiable {
    case week, month, year, custom
    var id: String { rawValue }
    var title: String { switch self { case .week: "周"; case .month: "月"; case .year: "年"; case .custom: "自定" } }
}
