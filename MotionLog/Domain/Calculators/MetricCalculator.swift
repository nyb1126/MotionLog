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
}
