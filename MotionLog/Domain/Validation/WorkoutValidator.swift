import Foundation

enum WorkoutValidator {
    static func durationSeconds(from startAt:Date,to endAt:Date)->Int {
        max(0,Int(endAt.timeIntervalSince(startAt).rounded(.down)))
    }

    static func validate(_ draft: WorkoutDraft, clock: any Clock = SystemClock()) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let now = clock.now().addingTimeInterval(60)

        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).count > 100 { issues.append(.init(field: "title", code: "tooLong", message: "标题不能超过 100 个字符")) }
        if draft.venue.trimmingCharacters(in: .whitespacesAndNewlines).count > 200 { issues.append(.init(field: "venue", code: "tooLong", message: "场馆不能超过 200 个字符")) }
        if draft.note.count > 4000 { issues.append(.init(field: "note", code: "tooLong", message: "备注不能超过 4000 个字符")) }
        if let rpe = draft.rpe, !(1...10).contains(rpe) { issues.append(.init(field: "rpe", code: "range", message: "RPE 必须在 1 到 10 之间")) }
        if let heartRate = draft.avgHeartRate, !(1...300).contains(heartRate) { issues.append(.init(field: "avgHeartRate", code: "range", message: "平均心率必须在 1 到 300 bpm 之间")) }
        if let energy = draft.energyKcal, (!energy.isFinite || energy < 0 || energy > 20_000) { issues.append(.init(field: "energyKcal", code: "range", message: "能量必须在 0 到 20000 kcal 之间")) }

        if draft.status == .completed {
            if !(1...86_400).contains(draft.durationSec) { issues.append(.init(field: "durationSec", code: "range", message: "完成训练的总时长必须在 1 秒到 24 小时之间")) }
            if draft.startAt > now { issues.append(.init(field: "startAt", code: "future", message: "训练开始时间不能晚于当前时间")) }
            guard let endAt = draft.endAt else {
                issues.append(.init(field: "endAt", code: "required", message: "完成训练必须填写结束时间"))
                return issues + validateSport(draft)
            }
            if endAt < draft.startAt || endAt > now { issues.append(.init(field: "endAt", code: "range", message: "结束时间必须晚于开始时间且不能在未来")) }
            if let moving = draft.movingSec, moving < 1 || moving > draft.durationSec { issues.append(.init(field: "movingSec", code: "range", message: "运动时长必须大于 0 且不超过总时长")) }
        }
        issues.append(contentsOf: validateSport(draft))
        return issues
    }

    private static func validateSport(_ draft: WorkoutDraft) -> [ValidationIssue] {
        switch draft.type {
        case .swim: validateSwim(draft)
        case .strength: validateStrength(draft)
        case .cardio: validateCardio(draft)
        }
    }

    private static func validateSwim(_ draft: WorkoutDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if draft.waterType == .pool, let length = draft.poolLengthM, (!length.isFinite || length < 5 || length > 200) { issues.append(.init(field: "poolLengthM", code: "range", message: "泳池长度必须在 5 到 200 米之间")) }
        if draft.swimMode == .quick {
            if draft.status == .completed, !(draft.quickDistanceM.map { $0.isFinite && $0 > 0 && $0 <= 1_000_000 } ?? false) { issues.append(.init(field: "quickDistanceM", code: "required", message: "快速记录必须填写有效游泳距离")) }
            if let longest = draft.quickLongestM {
                if draft.quickEquipment != [] { issues.append(.init(field: "quickLongestM", code: "equipment", message: "只有明确无辅助器材时才能记录无辅助连续距离")) }
                if longest <= 0 || longest > (draft.quickDistanceM ?? 0) { issues.append(.init(field: "quickLongestM", code: "range", message: "连续距离必须大于 0 且不超过总距离")) }
            }
        } else {
            if draft.status == .completed, !draft.swimSets.contains(where: { $0.effectiveDistanceM > 0 }) { issues.append(.init(field: "swimSets", code: "required", message: "分组模式至少需要一组实际完成距离")) }
            var coveredSeconds = 0
            for (index, set) in draft.swimSets.enumerated() {
                if !(1...1000).contains(set.plannedRepeats) { issues.append(.init(field: "swimSets.\(index).plannedRepeats", code: "range", message: "计划次数必须在 1 到 1000 之间")) }
                if set.completedRepeats < 0 || set.completedRepeats > set.plannedRepeats { issues.append(.init(field: "swimSets.\(index).completedRepeats", code: "range", message: "完成次数不能超过计划次数")) }
                if !set.repDistanceM.isFinite || set.repDistanceM <= 0 { issues.append(.init(field: "swimSets.\(index).repDistanceM", code: "range", message: "单次距离必须大于 0")) }
                if let actual = set.actualDistanceM, actual < 0 || actual > Double(set.plannedRepeats) * set.repDistanceM { issues.append(.init(field: "swimSets.\(index).actualDistanceM", code: "range", message: "实际距离不能超过计划总距离")) }
                if let longest = set.longestContinuousM {
                    if set.equipment != [] || set.drill != .full { issues.append(.init(field: "swimSets.\(index).longestContinuousM", code: "equipment", message: "仅完整泳姿且明确无辅助器材时可记录连续距离")) }
                    if longest <= 0 || longest > set.effectiveDistanceM { issues.append(.init(field: "swimSets.\(index).longestContinuousM", code: "range", message: "连续距离不能超过该组实际距离")) }
                }
                coveredSeconds += set.movingSec ?? 0
                coveredSeconds += set.restSec ?? 0
            }
            if draft.durationSec > 0, coveredSeconds > draft.durationSec { issues.append(.init(field: "swimSets", code: "duration", message: "分组游进和休息时间不能超过训练总时长")) }
        }
        for (field, score) in [("breathingScore", draft.breathingScore), ("kickScore", draft.kickScore), ("strokeScore", draft.strokeScore)] where score != nil && !(1...5).contains(score!) { issues.append(.init(field: field, code: "range", message: "学习评分必须在 1 到 5 之间")) }
        return issues
    }

    private static func validateStrength(_ draft: WorkoutDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if draft.status == .completed, !draft.strengthSets.contains(where: \.completed) { issues.append(.init(field: "strengthSets", code: "required", message: "完成的力量训练至少需要一组已完成组")) }
        for (index, set) in draft.strengthSets.enumerated() where set.completed {
            switch set.metricMode {
            case .weighted:
                if !(set.weightKg.map { $0.isFinite && $0 >= 0 && $0 <= 1000 } ?? false) || !(set.reps.map { (1...100_000).contains($0) } ?? false) { issues.append(.init(field: "strengthSets.\(index)", code: "required", message: "负重组需要有效重量和次数")) }
            case .bodyweight:
                if !(set.reps.map { (1...100_000).contains($0) } ?? false) { issues.append(.init(field: "strengthSets.\(index).reps", code: "required", message: "自重组需要有效次数")) }
            case .timed:
                if !(set.durationSec.map { $0 > 0 && $0 <= max(draft.durationSec, 86_400) } ?? false) { issues.append(.init(field: "strengthSets.\(index).durationSec", code: "required", message: "计时组需要有效时长")) }
            case .distance:
                if !(set.distanceM.map { $0.isFinite && $0 > 0 && $0 <= 1_000_000 } ?? false) { issues.append(.init(field: "strengthSets.\(index).distanceM", code: "required", message: "距离组需要有效距离")) }
            }
            if let rpe = set.rpe, !(1...10).contains(rpe) { issues.append(.init(field: "strengthSets.\(index).rpe", code: "range", message: "组 RPE 必须在 1 到 10 之间")) }
        }
        return issues
    }

    private static func validateCardio(_ draft: WorkoutDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if let distance = draft.cardioDistanceM, (!distance.isFinite || distance <= 0 || distance > 1_000_000) { issues.append(.init(field: "cardioDistanceM", code: "range", message: "距离必须大于 0 且不超过 1000 公里")) }
        if let count = draft.cardioCount, !(1...100_000).contains(count) { issues.append(.init(field: "cardioCount", code: "range", message: "次数必须在 1 到 100000 之间")) }
        if draft.status == .completed, draft.cardioSubtype == .other, draft.cardioCustomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append(.init(field: "cardioCustomName", code: "required", message: "其他运动必须填写名称")) }
        return issues
    }
}
