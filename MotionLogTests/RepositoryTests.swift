import XCTest
import SwiftData
@testable import MotionLog

@MainActor
final class RepositoryTests: XCTestCase {
    func testSeedIsIdempotentAndSettingsSingletonExists() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: MotionLogSchemaV1.self, configurations: configuration)
        let repository = WorkoutRepository(container: container)
        try repository.prepareStore()
        try repository.prepareStore()
        XCTAssertEqual(try repository.exercises().count, 31)
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SettingsModel>()).count, 1)
    }

    func testSavingSameUUIDUpdatesInsteadOfDuplicating() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: MotionLogSchemaV1.self, configurations: configuration)
        let now = Date()
        let repository = WorkoutRepository(container: container, clock: FixedClock(date: now))
        try repository.prepareStore()
        var draft = WorkoutDraft(type: .cardio)
        draft.status = .completed
        draft.startAt = now.addingTimeInterval(-1800)
        draft.endAt = now
        draft.durationSec = 1800
        draft.cardioSubtype = .run
        draft.cardioDistanceM = 5000
        _ = try repository.save(draft)
        draft.title = "晚间跑步"
        _ = try repository.save(draft)
        XCTAssertEqual(try repository.fetch().count, 1)
        XCTAssertEqual(try repository.fetch().first?.title, "晚间跑步")
    }

    func testCourseAssociationConsumesAndReleasesOneLesson() throws {
        let configuration=ModelConfiguration(isStoredInMemoryOnly:true,cloudKitDatabase:.none)
        let container=try ModelContainer(for:MotionLogSchemaV1.self,configurations:configuration)
        let now=Date();let workouts=WorkoutRepository(container:container,clock:FixedClock(date:now));let support=SupportingRepository(container:container,clock:FixedClock(date:now));try workouts.prepareStore()
        try support.saveCoursePack(name:"测试包",purchased:2,bonus:1,priorUsed:1,purchasedAt:now,priceFen:nil,note:"")
        let pack=try XCTUnwrap(support.coursePacks().first)
        var draft=WorkoutDraft(type:.swim);draft.status = .completed;draft.startAt=now.addingTimeInterval(-2400);draft.endAt=now;draft.durationSec=2400;draft.quickDistanceM=250
        _=try workouts.save(draft)
        try support.linkCourse(packId:pack.id,workoutId:draft.id,lessonNo:nil,note:"第 2 节")
        XCTAssertEqual(try support.coursePacks().first?.used,2)
        XCTAssertEqual(try support.courseLesson(workoutId:draft.id)?.lessonNo,2)
        try support.unlinkCourse(workoutId:draft.id)
        XCTAssertEqual(try support.coursePacks().first?.remaining,2)
    }

    func testWeeklyPlanExpandsMondayWednesdayAndSkipIsSingleOccurrence() throws {
        let configuration=ModelConfiguration(isStoredInMemoryOnly:true,cloudKitDatabase:.none)
        let container=try ModelContainer(for:MotionLogSchemaV1.self,configurations:configuration)
        let start=ISO8601DateFormatter().date(from:"2026-11-30T02:00:00Z")!
        let support=SupportingRepository(container:container,clock:FixedClock(date:start));try ExerciseSeed.apply(to:ModelContext(container),now:start)
        try support.savePlan(title:"每周跑步",type:.cardio,startDay:"2026-11-30",endDay:nil,hour:10,minute:0,weekdays:[1,3],reminderEnabled:false,leadMinutes:15,note:"")
        let occurrences=try support.pendingPlanOccurrences(from:start,days:7)
        XCTAssertEqual(occurrences.map(\.localDay),["2026-11-30","2026-12-02"])
        let first=try XCTUnwrap(occurrences.first);try support.markPlanSkipped(planId:first.planId,localDay:first.localDay)
        XCTAssertEqual(try support.pendingPlanOccurrences(from:start,days:7).map(\.localDay),["2026-12-02"])
    }

    func testTemplateCreatesIndependentDraftsAndClearsCompletion() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: MotionLogSchemaV1.self, configurations: configuration)
        let support = SupportingRepository(container: container, clock: FixedClock(date: Date(timeIntervalSince1970: 1_800_000_000)))
        let exerciseID = UUID()
        var source = WorkoutDraft(type: .strength)
        source.strengthSets = [StrengthSetDraft(
            exerciseId: exerciseID,
            exerciseName: "测试动作",
            metricMode: .weighted,
            weightKg: 30,
            reps: 8,
            completed: true
        )]
        try support.saveTemplate(name: "力量 A", note: "计划", from: source)
        let template = try XCTUnwrap(support.templates().first)
        let first = try support.draftFromTemplate(template.id)
        let second = try support.draftFromTemplate(template.id)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertNotEqual(first.strengthSets.first?.id, second.strengthSets.first?.id)
        XCTAssertEqual(first.status, .draft)
        XCTAssertEqual(first.strengthSets.first?.completed, false)
        XCTAssertEqual(first.strengthSets.first?.weightKg, 30)
    }
}
