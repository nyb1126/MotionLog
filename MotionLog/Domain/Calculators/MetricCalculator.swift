import Foundation

struct SwimMetrics: Equatable, Sendable {
    var distanceM = 0.0
    var pairedDistanceM = 0.0
    var pairedMovingSec = 0
    var longestUnassistedM: Double?
    var paceSecPer100M: Double? { pairedDistanceM > 0 ? 100 * Double(pairedMovingSec) / pairedDistanceM : nil }
}

struct StrengthMetrics: Equatable, Sendable {
    var workVolumeKg = 0.0
    var warmupVolumeKg = 0.0
    var maxWeightKg: Double?
    var completedSetCount = 0
}

struct CardioMetrics: Equatable, Sendable {
    var paceSecPerKm: Double?
    var speedKmPerHour: Double?
    var countPerMinute: Double?
}

enum MetricCalculator {
    static func goalProgress(goal: GoalDTO, drafts: [WorkoutDraft], now: Date = Date(), calendar: Calendar = Calendar(identifier: .iso8601)) -> Double {
        var localCalendar=calendar
        let currentZone=localCalendar.timeZone
        let component:Calendar.Component=goal.period == .week ? .weekOfYear:.month
        guard let interval=localCalendar.dateInterval(of:component,for:now) else{return 0}
        let periodStart=AnalyticsDateRange.dayKey(for:interval.start,zoneID:currentZone.identifier)
        let inclusiveEnd=interval.end.addingTimeInterval(-1)
        let periodEnd=AnalyticsDateRange.dayKey(for:inclusiveEnd,zoneID:currentZone.identifier)
        let startDay=max(periodStart,goal.startDay)
        let endDay=min(periodEnd,goal.endDay ?? periodEnd)
        guard startDay <= endDay else{return 0}
        let matched=drafts.filter{
            guard $0.status == .completed,(goal.sportType == nil || $0.type == goal.sportType) else{return false}
            let day=AnalyticsDateRange.dayKey(for:$0.startAt,zoneID:$0.zoneID)
            return startDay <= day && day <= endDay
        }
        switch goal.metric {
        case .sessions:return Double(matched.count)
        case .duration:return Double(matched.reduce(0){$0+$1.durationSec})
        case .swimDistance:return matched.filter{$0.type == .swim}.reduce(0){$0+swim(draft:$1).distanceM}
        }
    }

    static func swim(draft: WorkoutDraft) -> SwimMetrics {
        guard draft.type == .swim else { return SwimMetrics() }
        if draft.swimMode == .quick {
            let distance = draft.quickDistanceM ?? 0
            let pairedDistance = draft.movingSec == nil ? 0 : distance
            return SwimMetrics(distanceM: distance, pairedDistanceM: pairedDistance, pairedMovingSec: draft.movingSec ?? 0, longestUnassistedM: draft.quickEquipment == [] ? draft.quickLongestM : nil)
        }
        var result = SwimMetrics()
        for set in draft.swimSets {
            let distance = set.effectiveDistanceM
            guard distance > 0 else { continue }
            result.distanceM += distance
            if let moving = set.movingSec, moving > 0 { result.pairedDistanceM += distance; result.pairedMovingSec += moving }
            if set.equipment == [], set.drill == .full, let longest = set.longestContinuousM { result.longestUnassistedM = max(result.longestUnassistedM ?? 0, longest) }
        }
        return result
    }

    static func strength(sets: [StrengthSetDraft]) -> StrengthMetrics {
        var result = StrengthMetrics()
        for set in sets where set.completed {
            result.completedSetCount += 1
            guard set.metricMode == .weighted, let weight = set.weightKg, let reps = set.reps else { continue }
            let volume = weight * Double(reps)
            if set.kind == .warmup { result.warmupVolumeKg += volume } else {
                result.workVolumeKg += volume
                if weight > 0 { result.maxWeightKg = max(result.maxWeightKg ?? 0, weight) }
            }
        }
        return result
    }

    static func cardio(subtype: CardioSubtype, distanceM: Double?, count: Int?, movingSec: Int?) -> CardioMetrics {
        guard let movingSec, movingSec > 0 else { return CardioMetrics() }
        switch subtype {
        case .run, .walk:
            guard let distanceM, distanceM > 0 else { return CardioMetrics() }
            return CardioMetrics(paceSecPerKm: 1000 * Double(movingSec) / distanceM)
        case .cycle:
            guard let distanceM, distanceM > 0 else { return CardioMetrics() }
            return CardioMetrics(speedKmPerHour: 3.6 * distanceM / Double(movingSec))
        case .rope:
            guard let count, count > 0 else { return CardioMetrics() }
            return CardioMetrics(countPerMinute: 60 * Double(count) / Double(movingSec))
        default:
            return CardioMetrics()
        }
    }

    static func analytics(
        drafts: [WorkoutDraft],
        range: AnalyticsDateRange,
        previousRange: AnalyticsDateRange? = nil,
        filter: SportType? = nil
    ) -> AnalyticsReport {
        let current = matching(drafts, range: range, filter: filter)
        let previous = previousRange.map { matching(drafts, range: $0, filter: filter) } ?? []
        var report = aggregate(current)
        report.previousSessions = previous.count
        report.previousDurationSec = previous.reduce(0) { $0 + $1.durationSec }
        return report
    }

    private static func matching(_ drafts: [WorkoutDraft], range: AnalyticsDateRange, filter: SportType?) -> [WorkoutDraft] {
        drafts.filter {
            $0.status == .completed && (filter == nil || $0.type == filter) && range.contains(startAt: $0.startAt, zoneID: $0.zoneID)
        }
    }

    private static func aggregate(_ drafts: [WorkoutDraft]) -> AnalyticsReport {
        var result = AnalyticsReport()
        result.sessions = drafts.count
        result.totalDurationSec = drafts.reduce(0) { $0 + $1.durationSec }
        var daily: [String: AnalyticsDayPoint] = [:]
        var records: [UUID: StrengthRecord] = [:]

        for draft in drafts {
            let day = AnalyticsDateRange.dayKey(for: draft.startAt, zoneID: draft.zoneID)
            var point = daily[day] ?? AnalyticsDayPoint(day: day, sessions: 0, durationSec: 0)
            point.sessions += 1; point.durationSec += draft.durationSec; daily[day] = point

            switch draft.type {
            case .swim:
                let metrics = swim(draft: draft)
                result.distanceBySport[.swim, default: 0] += metrics.distanceM
                result.swimDistanceM += metrics.distanceM
                result.swimPairedDistanceM += metrics.pairedDistanceM
                result.swimMovingSec += metrics.pairedMovingSec
                if let longest = metrics.longestUnassistedM {
                    result.longestUnassistedM = max(result.longestUnassistedM ?? 0, longest)
                }
            case .strength:
                let metrics = strength(sets: draft.strengthSets)
                result.strengthVolumeKg += metrics.workVolumeKg
                result.strengthWarmupVolumeKg += metrics.warmupVolumeKg
                for set in draft.strengthSets where set.completed && set.kind != .warmup {
                    var record = records[set.exerciseId] ?? StrengthRecord(exerciseId: set.exerciseId, exerciseName: set.exerciseName, metricMode: set.metricMode)
                    if set.metricMode == .weighted, let weight = set.weightKg, weight > 0 { record.maxWeightKg = max(record.maxWeightKg ?? 0, weight) }
                    if let reps = set.reps { record.maxReps = max(record.maxReps ?? 0, reps) }
                    if let seconds = set.durationSec { record.maxDurationSec = max(record.maxDurationSec ?? 0, seconds) }
                    if let distance = set.distanceM { record.maxDistanceM = max(record.maxDistanceM ?? 0, distance); result.distanceBySport[.strength, default: 0] += distance }
                    if set.metricMode == .weighted, let weight = set.weightKg, let reps = set.reps { record.totalVolumeKg += weight * Double(reps) }
                    records[set.exerciseId] = record
                }
            case .cardio:
                if let distance = draft.cardioDistanceM {
                    result.distanceBySport[.cardio, default: 0] += distance
                    result.cardioDistanceBySubtype[draft.cardioSubtype, default: 0] += distance
                }
                if let moving = draft.movingSec, moving > 0, let distance = draft.cardioDistanceM, distance > 0 {
                    switch draft.cardioSubtype {
                    case .run, .walk:
                        result.cardioPaceDistanceM += distance; result.cardioPaceMovingSec += moving
                    case .cycle:
                        result.cyclingDistanceM += distance; result.cyclingMovingSec += moving
                    default: break
                    }
                }
            }
        }
        result.daily = daily.values.sorted { $0.day < $1.day }
        result.strengthRecords = records.values.sorted { $0.exerciseName.localizedStandardCompare($1.exerciseName) == .orderedAscending }
        return result
    }
}

struct AnalyticsDateRange: Equatable, Sendable {
    let startDay: String
    let endDay: String

    init(startDay: String, endDay: String) {
        self.startDay = min(startDay, endDay); self.endDay = max(startDay, endDay)
    }

    func contains(startAt: Date, zoneID: String) -> Bool {
        let day = Self.dayKey(for: startAt, zoneID: zoneID)
        return startDay <= day && day <= endDay
    }

    static func dayKey(for date: Date, zoneID: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zoneID) ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

struct AnalyticsDayPoint: Identifiable, Equatable, Sendable {
    var id: String { day }
    let day: String
    var sessions: Int
    var durationSec: Int
}

struct StrengthRecord: Identifiable, Equatable, Sendable {
    var id: UUID { exerciseId }
    let exerciseId: UUID
    let exerciseName: String
    let metricMode: StrengthMetricMode
    var maxWeightKg: Double?
    var maxReps: Int?
    var maxDurationSec: Int?
    var maxDistanceM: Double?
    var totalVolumeKg = 0.0
}

struct AnalyticsReport: Equatable, Sendable {
    var sessions = 0
    var totalDurationSec = 0
    var previousSessions = 0
    var previousDurationSec = 0
    var distanceBySport: [SportType: Double] = [:]
    var cardioDistanceBySubtype: [CardioSubtype: Double] = [:]
    var swimDistanceM = 0.0
    var swimPairedDistanceM = 0.0
    var swimMovingSec = 0
    var longestUnassistedM: Double?
    var strengthVolumeKg = 0.0
    var strengthWarmupVolumeKg = 0.0
    var cardioPaceDistanceM = 0.0
    var cardioPaceMovingSec = 0
    var cyclingDistanceM = 0.0
    var cyclingMovingSec = 0
    var daily: [AnalyticsDayPoint] = []
    var strengthRecords: [StrengthRecord] = []

    var swimPaceSecPer100M: Double? { swimPairedDistanceM > 0 ? 100 * Double(swimMovingSec) / swimPairedDistanceM : nil }
    var runWalkPaceSecPerKm: Double? { cardioPaceDistanceM > 0 ? 1000 * Double(cardioPaceMovingSec) / cardioPaceDistanceM : nil }
    var cyclingSpeedKmPerHour: Double? { cyclingMovingSec > 0 ? 3.6 * cyclingDistanceM / Double(cyclingMovingSec) : nil }
    var sessionChangePercent: Double? { previousSessions > 0 ? 100 * Double(sessions - previousSessions) / Double(previousSessions) : nil }
    var durationChangePercent: Double? { previousDurationSec > 0 ? 100 * Double(totalDurationSec - previousDurationSec) / Double(previousDurationSec) : nil }
}
