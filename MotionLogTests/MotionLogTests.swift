import XCTest
@testable import MotionLog

final class MotionLogTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-02T12:00:00Z")!

    func testSwimSetMetricsUseOnlyPairedDistance() {
        var draft = WorkoutDraft(type: .swim)
        draft.swimMode = .sets
        draft.swimSets = [
            SwimSetDraft(plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25, movingSec: 480),
            SwimSetDraft(plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25, movingSec: 600),
            SwimSetDraft(equipment: [], plannedRepeats: 2, completedRepeats: 2, repDistanceM: 25, movingSec: 120, longestContinuousM: 25)
        ]
        let metrics = MetricCalculator.swim(draft: draft)
        XCTAssertEqual(metrics.distanceM, 250)
        XCTAssertEqual(metrics.pairedMovingSec, 1200)
        XCTAssertEqual(metrics.paceSecPer100M, 480)
        XCTAssertEqual(metrics.longestUnassistedM, 25)
    }

    func testSwimPaceDoesNotUseUnknownMovingTime() {
        var draft = WorkoutDraft(type: .swim)
        draft.swimMode = .sets
        draft.swimSets = [
            SwimSetDraft(plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25),
            SwimSetDraft(plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25),
            SwimSetDraft(plannedRepeats: 2, completedRepeats: 2, repDistanceM: 25, movingSec: 120)
        ]
        let metrics = MetricCalculator.swim(draft: draft)
        XCTAssertEqual(metrics.distanceM, 250)
        XCTAssertEqual(metrics.pairedDistanceM, 50)
        XCTAssertEqual(metrics.paceSecPer100M, 240)
    }

    func testStrengthMetricsExcludeWarmupAndBodyweight() {
        let exerciseID = UUID()
        let sets = [
            StrengthSetDraft(exerciseId: exerciseID, exerciseName: "卧推", metricMode: .weighted, weightKg: 50, reps: 10),
            StrengthSetDraft(exerciseId: exerciseID, exerciseName: "卧推", metricMode: .weighted, weightKg: 50, reps: 10),
            StrengthSetDraft(exerciseId: exerciseID, exerciseName: "卧推", metricMode: .weighted, weightKg: 50, reps: 10),
            StrengthSetDraft(exerciseId: exerciseID, exerciseName: "卧推", metricMode: .weighted, kind: .warmup, weightKg: 20, reps: 10),
            StrengthSetDraft(exerciseId: UUID(), exerciseName: "俯卧撑", metricMode: .bodyweight, reps: 10)
        ]
        let metrics = MetricCalculator.strength(sets: sets)
        XCTAssertEqual(metrics.workVolumeKg, 1500)
        XCTAssertEqual(metrics.warmupVolumeKg, 200)
        XCTAssertEqual(metrics.maxWeightKg, 50)
    }

    func testCardioDerivedMetrics() {
        XCTAssertEqual(MetricCalculator.cardio(subtype: .run, distanceM: 5000, count: nil, movingSec: 1800).paceSecPerKm, 360)
        XCTAssertEqual(MetricCalculator.cardio(subtype: .cycle, distanceM: 10000, count: nil, movingSec: 1800).speedKmPerHour, 20)
        XCTAssertEqual(MetricCalculator.cardio(subtype: .rope, distanceM: nil, count: 600, movingSec: 300).countPerMinute, 120)
    }

    func testCompletedWorkoutValidationPreservesPreciseFieldErrors() {
        var draft = WorkoutDraft(type: .cardio)
        draft.status = .completed
        draft.startAt = now.addingTimeInterval(-3600)
        draft.endAt = now
        draft.durationSec = 0
        let issues = WorkoutValidator.validate(draft, clock: FixedClock(date: now))
        XCTAssertTrue(issues.contains { $0.field == "durationSec" })
    }

    func testContinuousSwimRequiresExplicitNoEquipment() {
        var draft = WorkoutDraft(type: .swim)
        draft.status = .completed
        draft.startAt = now.addingTimeInterval(-2400)
        draft.endAt = now
        draft.durationSec = 2400
        draft.quickDistanceM = 250
        draft.quickLongestM = 25
        draft.quickEquipment = nil
        let issues = WorkoutValidator.validate(draft, clock: FixedClock(date: now))
        XCTAssertTrue(issues.contains { $0.field == "quickLongestM" && $0.code == "equipment" })
    }

    func testCSVEscapesQuotesNewlinesAndFormulaPrefixes() {
        XCTAssertEqual(CSVExporter.escapedField("中文,\n\"备注\""), "\"中文,\n\"\"备注\"\"\"")
        XCTAssertEqual(CSVExporter.escapedField("=SUM(1,2)"), "\"'=SUM(1,2)\"")
        XCTAssertEqual(CSVExporter.escapedField("@cmd"), "\"'@cmd\"")
    }
}
