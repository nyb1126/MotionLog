import XCTest
@testable import MotionLog

final class MotionLogTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-02T12:00:00Z")!

    func testWorkoutDurationIsCalculatedFromStartAndEndTimes() {
        let start=Date(timeIntervalSince1970:1_800_000_000)
        XCTAssertEqual(WorkoutValidator.durationSeconds(from:start,to:start.addingTimeInterval(3_600)),3_600)
        XCTAssertEqual(WorkoutValidator.durationSeconds(from:start,to:start.addingTimeInterval(3_630.9)),3_630)
        XCTAssertEqual(WorkoutValidator.durationSeconds(from:start,to:start.addingTimeInterval(-60)),0)
    }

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

    func testSwimPartialLengthAndZeroCompletedSetUseOnlyActualDistance() {
        var draft=WorkoutDraft(type:.swim);draft.swimMode = .sets
        draft.swimSets=[
            SwimSetDraft(plannedRepeats:1,completedRepeats:0,repDistanceM:50),
            SwimSetDraft(plannedRepeats:1,completedRepeats:0,repDistanceM:50,actualDistanceM:25,movingSec:60)
        ]
        let metrics=MetricCalculator.swim(draft:draft)
        XCTAssertEqual(metrics.distanceM,25)
        XCTAssertEqual(metrics.pairedDistanceM,25)
        XCTAssertEqual(metrics.paceSecPer100M,240)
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

    func testFixtureAnalyticsMatchesExpectedContractAndRecomputesAfterDeletion() throws {
        let drafts = fixtureDrafts()
        let all = MetricCalculator.analytics(
            drafts: drafts,
            range: AnalyticsDateRange(startDay: "2026-11-23", endDay: "2026-11-30")
        )
        XCTAssertEqual(all.sessions, 3)
        XCTAssertEqual(all.totalDurationSec, 7_800)
        XCTAssertEqual(all.swimDistanceM, 250)
        XCTAssertEqual(all.swimMovingSec, 1_200)
        XCTAssertEqual(all.swimPaceSecPer100M, 480)
        XCTAssertEqual(all.longestUnassistedM, 25)
        XCTAssertEqual(all.strengthVolumeKg, 1_500)
        XCTAssertEqual(all.strengthRecords.first?.maxWeightKg, 50)
        XCTAssertEqual(all.cardioDistanceBySubtype[.run], 5_000)
        XCTAssertEqual(all.runWalkPaceSecPerKm, 360)

        let firstWeek = MetricCalculator.analytics(drafts: drafts, range: AnalyticsDateRange(startDay: "2026-11-23", endDay: "2026-11-29"))
        let secondWeek = MetricCalculator.analytics(drafts: drafts, range: AnalyticsDateRange(startDay: "2026-11-30", endDay: "2026-12-06"))
        XCTAssertEqual(firstWeek.sessions, 2)
        XCTAssertEqual(secondWeek.sessions, 1)

        let afterDeletingSwim = MetricCalculator.analytics(drafts: Array(drafts.dropFirst()), range: AnalyticsDateRange(startDay: "2026-11-23", endDay: "2026-11-30"))
        XCTAssertEqual(afterDeletingSwim.sessions, 2)
        XCTAssertEqual(afterDeletingSwim.swimDistanceM, 0)
        XCTAssertNil(afterDeletingSwim.swimPaceSecPer100M)
        XCTAssertNil(afterDeletingSwim.longestUnassistedM)
    }

    func testAnalyticsUsesSavedTimeZoneAndPreviousZeroHasNoComparison() throws {
        var draft = WorkoutDraft(type: .cardio)
        draft.status = .completed
        draft.startAt = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-29T16:30:00Z"))
        draft.endAt = draft.startAt.addingTimeInterval(600)
        draft.zoneID = "Asia/Shanghai"
        draft.durationSec = 600
        let report = MetricCalculator.analytics(
            drafts: [draft],
            range: AnalyticsDateRange(startDay: "2026-11-30", endDay: "2026-11-30"),
            previousRange: AnalyticsDateRange(startDay: "2026-11-29", endDay: "2026-11-29")
        )
        XCTAssertEqual(report.sessions, 1)
        XCTAssertEqual(report.daily.map(\.day), ["2026-11-30"])
        XCTAssertNil(report.sessionChangePercent)
        XCTAssertNil(report.durationChangePercent)
    }

    func testGoalProgressUsesCycleEffectiveDatesSportAndSavedZone() {
        var calendar=Calendar(identifier:.iso8601)
        calendar.timeZone=TimeZone(identifier:"Asia/Shanghai")!
        let now=ISO8601DateFormatter().date(from:"2026-12-03T04:00:00Z")!
        let goal=GoalDTO(id:UUID(),metric:.sessions,sportType:.swim,period:.week,targetValue:1,startDay:"2026-12-02",endDay:"2026-12-03",enabled:true,note:"")
        func completed(_ type:SportType,_ instant:String)->WorkoutDraft {
            var draft=WorkoutDraft(type:type);draft.status = .completed;draft.startAt=ISO8601DateFormatter().date(from:instant)!;draft.zoneID="Asia/Shanghai";draft.durationSec=1800
            if type == .swim{draft.swimMode = .quick;draft.quickDistanceM=100}
            return draft
        }
        let drafts=[
            completed(.swim,"2026-12-01T08:00:00Z"),
            completed(.swim,"2026-12-01T16:30:00Z"),
            completed(.swim,"2026-12-02T08:00:00Z"),
            completed(.strength,"2026-12-02T09:00:00Z")
        ]
        XCTAssertEqual(MetricCalculator.goalProgress(goal:goal,drafts:drafts,now:now,calendar:calendar),2)
    }

    func testTenThousandSessionsAndHundredThousandDetailsPerformance() {
        let exerciseID=UUID();let start=ISO8601DateFormatter().date(from:"2026-01-01T08:00:00Z")!
        let set=StrengthSetDraft(exerciseId:exerciseID,exerciseName:"压力测试动作",metricMode:.weighted,kind:.work,weightKg:20,reps:10,completed:true)
        let drafts=(0..<10_000).map{index->WorkoutDraft in var draft=WorkoutDraft(type:.strength);draft.status = .completed;draft.startAt=start.addingTimeInterval(Double(index%30)*86400);draft.endAt=draft.startAt.addingTimeInterval(1800);draft.zoneID="UTC";draft.durationSec=1800;draft.strengthSets=Array(repeating:set,count:10).enumerated().map{position,value in var copy=value;copy.id=UUID();copy.note="组 \(position)";return copy};return draft}
        let before=CFAbsoluteTimeGetCurrent()
        let report=MetricCalculator.analytics(drafts:drafts,range:AnalyticsDateRange(startDay:"2026-01-01",endDay:"2026-01-30"))
        let elapsed=CFAbsoluteTimeGetCurrent()-before
        print(String(format:"PERF analytics 10000 sessions / 100000 details: %.4f seconds",elapsed))
        XCTAssertEqual(report.sessions,10_000)
        XCTAssertEqual(report.strengthRecords.first?.totalVolumeKg,20_000_000)
        XCTAssertLessThan(elapsed,1.0,"云端模拟器纯计算超过 1 秒；真机仍需另行记录")
    }

    private func fixtureDrafts() -> [WorkoutDraft] {
        let formatter = ISO8601DateFormatter()
        var swim = WorkoutDraft(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, type: .swim)
        swim.status = .completed; swim.startAt = formatter.date(from: "2026-11-29T02:00:00Z")!; swim.endAt = formatter.date(from: "2026-11-29T02:40:00Z")!; swim.zoneID = "Asia/Shanghai"; swim.durationSec = 2_400; swim.swimMode = .sets
        swim.swimSets = [
            SwimSetDraft(stroke: .freestyle, drill: .kick, equipment: [.board], plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25, movingSec: 480),
            SwimSetDraft(stroke: .freestyle, drill: .singleArm, equipment: [.board, .backFloat], plannedRepeats: 4, completedRepeats: 4, repDistanceM: 25, movingSec: 600),
            SwimSetDraft(stroke: .freestyle, drill: .full, equipment: [], plannedRepeats: 2, completedRepeats: 2, repDistanceM: 25, movingSec: 120, longestContinuousM: 25)
        ]

        let exerciseID = UUID(uuidString: "00000000-0000-0000-0000-000000000014")!
        var strength = WorkoutDraft(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, type: .strength)
        strength.status = .completed; strength.startAt = formatter.date(from: "2026-11-29T04:00:00Z")!; strength.endAt = formatter.date(from: "2026-11-29T05:00:00Z")!; strength.zoneID = "Asia/Shanghai"; strength.durationSec = 3_600
        strength.strengthSets = (0..<3).map { _ in StrengthSetDraft(exerciseId: exerciseID, exerciseName: "测试卧推", metricMode: .weighted, weightKg: 50, reps: 10) }

        var cardio = WorkoutDraft(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, type: .cardio)
        cardio.status = .completed; cardio.startAt = formatter.date(from: "2026-11-30T02:00:00Z")!; cardio.endAt = formatter.date(from: "2026-11-30T02:30:00Z")!; cardio.zoneID = "Asia/Shanghai"; cardio.durationSec = 1_800; cardio.movingSec = 1_800; cardio.cardioSubtype = .run; cardio.cardioDistanceM = 5_000
        return [swim, strength, cardio]
    }
}
