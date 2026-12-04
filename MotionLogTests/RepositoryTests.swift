import XCTest
import SwiftData
@testable import MotionLog

@MainActor
final class RepositoryTests: XCTestCase {
    func testSeedIsIdempotentAndSettingsSingletonExists() throws {
        let container = try makeContainer()
        let repository = WorkoutRepository(container: container)
        try repository.prepareStore()
        try repository.prepareStore()
        XCTAssertEqual(try repository.exercises().count, 31)
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SettingsModel>()).count, 1)
    }

    func testSavingSameUUIDUpdatesInsteadOfDuplicating() throws {
        let container = try makeContainer()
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
        let container = try makeContainer()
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

    func testCourseRejectsDuplicateLessonAndExhaustedPack() throws {
        let container=try makeContainer();let now=Date(timeIntervalSince1970:1_796_299_200)
        let workouts=WorkoutRepository(container:container,clock:FixedClock(date:now));let support=SupportingRepository(container:container,clock:FixedClock(date:now));try workouts.prepareStore()
        try support.saveCoursePack(name:"单节包",purchased:1,bonus:1,priorUsed:0,purchasedAt:now,priceFen:nil,note:"")
        let pack=try XCTUnwrap(support.coursePacks().first)
        var first=completedDraft(type:.swim,now:now);first.swimMode = .quick;first.quickDistanceM=100
        var second=completedDraft(type:.swim,now:now);second.swimMode = .quick;second.quickDistanceM=100
        var third=completedDraft(type:.swim,now:now);third.swimMode = .quick;third.quickDistanceM=100
        for draft in [first,second,third]{_=try workouts.save(draft)}
        try support.linkCourse(packId:pack.id,workoutId:first.id,lessonNo:1,note:"")
        XCTAssertThrowsError(try support.linkCourse(packId:pack.id,workoutId:second.id,lessonNo:1,note:""))
        try support.linkCourse(packId:pack.id,workoutId:second.id,lessonNo:nil,note:"")
        XCTAssertEqual(try support.courseLesson(workoutId:second.id)?.lessonNo,2)
        XCTAssertThrowsError(try support.linkCourse(packId:pack.id,workoutId:third.id,lessonNo:nil,note:""))
    }

    func testWeeklyPlanExpandsMondayWednesdayAndSkipIsSingleOccurrence() throws {
        let container = try makeContainer()
        let start=ISO8601DateFormatter().date(from:"2026-11-30T02:00:00Z")!
        let support=SupportingRepository(container:container,clock:FixedClock(date:start));try ExerciseSeed.apply(to:ModelContext(container),now:start)
        try support.savePlan(title:"每周跑步",type:.cardio,startDay:"2026-11-30",endDay:nil,hour:10,minute:0,weekdays:[1,3],reminderEnabled:false,leadMinutes:15,note:"")
        let occurrences=try support.pendingPlanOccurrences(from:start,days:7)
        XCTAssertEqual(occurrences.map(\.localDay),["2026-11-30","2026-12-02"])
        let first=try XCTUnwrap(occurrences.first);try support.markPlanSkipped(planId:first.planId,localDay:first.localDay)
        XCTAssertEqual(try support.pendingPlanOccurrences(from:start,days:7).map(\.localDay),["2026-12-02"])
    }

    func testPlanEndDayIsInclusiveAndCompletionRejectsMismatchesAndDuplicates() throws {
        let container=try makeContainer();let now=ISO8601DateFormatter().date(from:"2026-12-02T02:00:00Z")!
        let workouts=WorkoutRepository(container:container,clock:FixedClock(date:now));let support=SupportingRepository(container:container,clock:FixedClock(date:now));try workouts.prepareStore()
        try support.savePlan(title:"限期计划",type:.cardio,startDay:"2026-11-30",endDay:"2026-12-02",hour:10,minute:0,weekdays:[1,3,5],reminderEnabled:false,leadMinutes:0,note:"")
        let plan=try XCTUnwrap(support.plans().first)
        XCTAssertEqual(try support.pendingPlanOccurrences(from:ISO8601DateFormatter().date(from:"2026-11-30T02:00:00Z")!,days:7).map(\.localDay),["2026-11-30","2026-12-02"])
        var valid=completedDraft(type:.cardio,now:now);valid.zoneID="UTC";valid.cardioSubtype = .run;valid.cardioDistanceM=5000
        var wrongType=completedDraft(type:.swim,now:now);wrongType.zoneID="UTC";wrongType.swimMode = .quick;wrongType.quickDistanceM=100
        _=try workouts.save(valid);_=try workouts.save(wrongType)
        XCTAssertThrowsError(try support.completePlan(planId:plan.id,localDay:"2026-12-02",workoutId:wrongType.id))
        XCTAssertThrowsError(try support.completePlan(planId:plan.id,localDay:"2026-12-01",workoutId:valid.id))
        try support.completePlan(planId:plan.id,localDay:"2026-12-02",workoutId:valid.id)
        XCTAssertThrowsError(try support.completePlan(planId:plan.id,localDay:"2026-12-02",workoutId:valid.id))
    }

    func testBodyMetricUpdateKeepsHistoryAndTrendUsesLatestSameDay() throws {
        let container=try makeContainer();let now=Date(timeIntervalSince1970:1_796_299_200);let support=SupportingRepository(container:container,clock:FixedClock(date:now))
        let firstID=UUID();let morning=ISO8601DateFormatter().date(from:"2026-12-03T10:00:00Z")!;let evening=ISO8601DateFormatter().date(from:"2026-12-03T13:00:00Z")!
        try support.saveBodyMetric(id:firstID,kind:.weight,value:70,measuredAt:morning,note:"晨起")
        try support.saveBodyMetric(kind:.weight,value:69.5,measuredAt:evening,note:"晚间")
        try support.saveBodyMetric(id:firstID,kind:.weight,value:70.2,measuredAt:morning,note:"修正")
        let history=try support.bodyMetrics(kind:.weight)
        XCTAssertEqual(history.count,2)
        XCTAssertEqual(history.first{$0.id == firstID}?.value,70.2)
        let trend=try support.bodyTrend(kind:.weight)
        XCTAssertEqual(trend.count,1)
        XCTAssertEqual(trend.first?.value,69.5)
        try support.deleteBodyMetric(history.first{$0.id != firstID}!.id)
        XCTAssertEqual(try support.bodyTrend(kind:.weight).first?.value,70.2)
    }

    func testPlainAndEncryptedBackupDecodeAndRejectDamage() throws {
        let container=try makeContainer();let now=Date(timeIntervalSince1970:1_796_299_200);let repository=WorkoutRepository(container:container,clock:FixedClock(date:now));try repository.prepareStore()
        var draft=completedDraft(type:.cardio,now:now);draft.zoneID="UTC";draft.cardioSubtype = .run;draft.cardioDistanceM=5000
        _=try repository.save(draft)
        let plain=try BackupService.export(container:container,now:now)
        let encrypted=try BackupService.export(container:container,password:"correct-horse",now:now)
        defer{try? FileManager.default.removeItem(at:plain);try? FileManager.default.removeItem(at:encrypted)}
        let plainDecoded=try BackupService.decode(url:plain)
        XCTAssertEqual(plainDecoded.0.format,"motionlog.backup")
        XCTAssertEqual(plainDecoded.0.payloadSHA256.count,64)
        XCTAssertEqual(plainDecoded.1.workouts.count,1)
        XCTAssertEqual(plainDecoded.1.cardioDetails.first?.distanceM,5000)
        XCTAssertEqual(try BackupService.decode(url:encrypted,password:"correct-horse").1.workouts.first?.id,draft.id)
        XCTAssertThrowsError(try BackupService.decode(url:encrypted,password:"wrong-password"))

        var truncatedEncrypted=try Data(contentsOf:encrypted);truncatedEncrypted.removeLast()
        let truncatedURL=FileManager.default.temporaryDirectory.appendingPathComponent("truncated-\(UUID().uuidString).motionlog")
        try truncatedEncrypted.write(to:truncatedURL,options:.atomic);defer{try? FileManager.default.removeItem(at:truncatedURL)}
        XCTAssertThrowsError(try BackupService.decode(url:truncatedURL,password:"correct-horse"))
        var tamperedEncrypted=try Data(contentsOf:encrypted);tamperedEncrypted[tamperedEncrypted.count-1] ^= 0x01
        let tamperedURL=FileManager.default.temporaryDirectory.appendingPathComponent("tampered-\(UUID().uuidString).motionlog")
        try tamperedEncrypted.write(to:tamperedURL,options:.atomic);defer{try? FileManager.default.removeItem(at:tamperedURL)}
        XCTAssertThrowsError(try BackupService.decode(url:tamperedURL,password:"correct-horse"))

        let restoredContainer=try makeContainer();let decoded=try BackupService.decode(url:plain)
        let initialPreview=try BackupService.preview(container:restoredContainer,payload:decoded.1)
        XCTAssertEqual(initialPreview.incomingWorkouts,1)
        XCTAssertGreaterThan(initialPreview.newRecords,0)
        try BackupService.restore(container:restoredContainer,payload:decoded.1)
        XCTAssertEqual(try WorkoutRepository(container:restoredContainer).fetchDraft(id:draft.id)?.cardioDistanceM,5000)
        let repeatedPreview=try BackupService.preview(container:restoredContainer,payload:decoded.1)
        XCTAssertEqual(repeatedPreview.newRecords,0)
        XCTAssertEqual(repeatedPreview.conflictingRecords,0)
        try BackupService.restore(container:restoredContainer,payload:decoded.1)
        XCTAssertEqual(try WorkoutRepository(container:restoredContainer).fetch().count,1)

        var damaged=try Data(contentsOf:plain);damaged[damaged.count/2] ^= 0x01
        let damagedURL=FileManager.default.temporaryDirectory.appendingPathComponent("damaged-\(UUID().uuidString).motionlog")
        try damaged.write(to:damagedURL,options:.atomic);defer{try? FileManager.default.removeItem(at:damagedURL)}
        XCTAssertThrowsError(try BackupService.decode(url:damagedURL))
        XCTAssertEqual(try WorkoutRepository(container:restoredContainer).fetch().count,1)
    }

    func testBackupConflictKeepLocalReplaceAllAndRejectOrphanWithoutMutation() throws {
        let now=Date(timeIntervalSince1970:1_796_299_200)
        let sharedID=UUID()
        let sourceContainer=try makeContainer();let source=WorkoutRepository(container:sourceContainer,clock:FixedClock(date:now));try source.prepareStore()
        var sourceDraft=completedDraft(type:.cardio,now:now);sourceDraft.id=sharedID;sourceDraft.title="来源记录";sourceDraft.cardioSubtype = .run;sourceDraft.cardioDistanceM=5000
        _=try source.save(sourceDraft)
        let payload=try BackupService.capture(container:sourceContainer)

        let targetContainer=try makeContainer();let target=WorkoutRepository(container:targetContainer,clock:FixedClock(date:now));try target.prepareStore()
        var localDraft=sourceDraft;localDraft.title="本地记录";localDraft.cardioDistanceM=3000
        var extraDraft=completedDraft(type:.swim,now:now);extraDraft.swimMode = .quick;extraDraft.quickDistanceM=250
        _=try target.save(localDraft);_=try target.save(extraDraft)
        let preview=try BackupService.preview(container:targetContainer,payload:payload)
        XCTAssertGreaterThan(preview.conflictingRecords,0)

        try BackupService.restore(container:targetContainer,payload:payload,mode:.mergeKeepLocal)
        XCTAssertEqual(try target.fetchDraft(id:sharedID)?.title,"本地记录")
        XCTAssertEqual(try target.fetch().count,2)

        let orphanLesson=BackupPayload.CourseLesson(id:UUID(),packId:UUID(),workoutId:sharedID,lessonNo:1,note:"孤儿引用",createdAt:now,updatedAt:now)
        let orphanPayload=BackupPayload(workouts:payload.workouts,swimDetails:payload.swimDetails,swimSets:payload.swimSets,exercises:payload.exercises,strengthSets:payload.strengthSets,cardioDetails:payload.cardioDetails,bodyMetrics:payload.bodyMetrics,goals:payload.goals,coursePacks:payload.coursePacks,courseLessons:payload.courseLessons+[orphanLesson],templates:payload.templates,plans:payload.plans,planOccurrences:payload.planOccurrences,settings:payload.settings)
        XCTAssertThrowsError(try BackupService.restore(container:targetContainer,payload:orphanPayload,mode:.replaceAll))
        XCTAssertEqual(try target.fetchDraft(id:sharedID)?.title,"本地记录")
        XCTAssertEqual(try target.fetch().count,2)

        try BackupService.restore(container:targetContainer,payload:payload,mode:.replaceAll,importSettings:true)
        XCTAssertEqual(try target.fetch().count,1)
        XCTAssertEqual(try target.fetchDraft(id:sharedID)?.title,"来源记录")
        XCTAssertEqual(try target.fetchDraft(id:sharedID)?.cardioDistanceM,5000)
        XCTAssertNil(try target.fetchDraft(id:extraDraft.id))
    }

    func testRestoreIsBlockedWhileTimerIsActiveAndKeepsCurrentData() throws {
        let now=Date(timeIntervalSince1970:1_796_299_200)
        let sourceContainer=try makeContainer();let source=WorkoutRepository(container:sourceContainer,clock:FixedClock(date:now));try source.prepareStore()
        var imported=completedDraft(type:.swim,now:now);imported.swimMode = .quick;imported.quickDistanceM=400;_=try source.save(imported)
        let payload=try BackupService.capture(container:sourceContainer)

        let targetContainer=try makeContainer();let target=WorkoutRepository(container:targetContainer,clock:FixedClock(date:now));try target.prepareStore()
        var active=WorkoutDraft(type:.cardio);active.cardioSubtype = .run;_=try target.startTimer(active)
        XCTAssertThrowsError(try BackupService.restore(container:targetContainer,payload:payload,mode:.replaceAll))
        XCTAssertEqual(try target.activeSession()?.workoutId,active.id)
        XCTAssertNotNil(try target.fetchDraft(id:active.id))
        XCTAssertNil(try target.fetchDraft(id:imported.id))
    }

    func testTemplateCreatesIndependentDraftsAndClearsCompletion() throws {
        let container = try makeContainer()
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

    func testVersionUpdateReopensDiskStorePreservingWorkoutPlanCourseAndSettings() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MotionLogRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("MotionLog.store")
        let now = Date(timeIntervalSince1970: 1_796_256_000)
        let workoutID = UUID()

        do {
            let container = try makeContainer(storeURL: storeURL)
            let repository = WorkoutRepository(container: container, clock: FixedClock(date: now))
            let support = SupportingRepository(container: container, clock: FixedClock(date: now))
            try repository.prepareStore()
            var draft = WorkoutDraft(id: workoutID, type: .swim)
            draft.status = .completed
            draft.startAt = now.addingTimeInterval(-1800)
            draft.endAt = now
            draft.durationSec = 1800
            draft.swimMode = .quick
            draft.stroke = .freestyle
            draft.quickDistanceM = 800
            draft.quickEquipment = [.board, .fins]
            _ = try repository.save(draft)
            try support.savePlan(title: "重开测试", type: .swim, startDay: "2026-12-03", endDay: nil, hour: 8, minute: 30, weekdays: [1, 3, 5], reminderEnabled: false, leadMinutes: 10, note: "")
            try support.saveCoursePack(name:"升级保留课程",purchased:20,bonus:2,priorUsed:3,purchasedAt:now,priceFen:2_000_00,note:"升级前数据")
            try support.saveSettings(AppSettingsDTO(appearance:"dark",defaultPoolLengthM:50,defaultRestSec:120,autoRestEnabled:false,backupReminderDays:14,lastExportAt:now))
        }

        do {
            let container = try makeContainer(storeURL: storeURL)
            let repository = WorkoutRepository(container: container, clock: FixedClock(date: now))
            let support = SupportingRepository(container: container, clock: FixedClock(date: now))
            let restored = try XCTUnwrap(repository.fetchDraft(id: workoutID))
            XCTAssertEqual(restored.quickDistanceM, 800)
            XCTAssertEqual(restored.quickEquipment, [.board, .fins])
            XCTAssertEqual(try support.plans().first?.weekdays, [1, 3, 5])
            XCTAssertEqual(try support.coursePacks().first?.name,"升级保留课程")
            XCTAssertEqual(try support.coursePacks().first?.remaining,19)
            XCTAssertEqual(try support.settings().appearance,"dark")
            XCTAssertEqual(try support.settings().defaultPoolLengthM,50)
            let report=MetricCalculator.analytics(drafts:try repository.exportDrafts(),range:AnalyticsDateRange(startDay:"2026-12-03",endDay:"2026-12-03"))
            XCTAssertEqual(report.sessions,1)
            XCTAssertEqual(report.swimDistanceM,800)
            XCTAssertEqual(try repository.exercises().count, 31)
        }
    }

    func testDeletingWorkoutCascadesDetailsCourseAndPlanOccurrence() throws {
        let container = try makeContainer()
        let now = Date(timeIntervalSince1970: 1_796_259_600)
        let repository = WorkoutRepository(container: container, clock: FixedClock(date: now))
        let support = SupportingRepository(container: container, clock: FixedClock(date: now))
        try repository.prepareStore()
        try support.saveCoursePack(name: "级联测试课程", purchased: 3, bonus: 0, priorUsed: 0, purchasedAt: now, priceFen: nil, note: "")
        try support.savePlan(title: "级联测试计划", type: .swim, startDay: "2026-12-03", endDay: nil, hour: 8, minute: 0, weekdays: [], reminderEnabled: false, leadMinutes: 0, note: "")

        var draft = WorkoutDraft(type: .swim)
        draft.status = .completed
        draft.startAt = now.addingTimeInterval(-1800)
        draft.endAt = now
        draft.durationSec = 1800
        draft.swimMode = .sets
        draft.swimSets = [SwimSetDraft(stroke: .freestyle, drill: .full, equipment: [], plannedRepeats: 4, completedRepeats: 4, repDistanceM: 50)]
        _ = try repository.save(draft)
        let pack = try XCTUnwrap(support.coursePacks().first)
        let plan = try XCTUnwrap(support.plans().first)
        try support.linkCourse(packId: pack.id, workoutId: draft.id, lessonNo: nil, note: "")
        try support.completePlan(planId: plan.id, localDay: "2026-12-03", workoutId: draft.id)

        try repository.delete(id: draft.id)

        let context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutModel>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SwimDetailModel>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SwimSetModel>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CourseLessonModel>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PlanOccurrenceModel>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CoursePackModel>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PlanModel>()).count, 1)
    }

    func testAllSportTypesCreateUpdateAndDeleteWithTheirDetails() throws {
        let container = try makeContainer()
        let now = Date(timeIntervalSince1970: 1_796_299_200)
        let repository = WorkoutRepository(container: container, clock: FixedClock(date: now))
        try repository.prepareStore()
        let exercise = try XCTUnwrap(repository.exercises().first { $0.metricMode == .weighted })

        var swim = completedDraft(type: .swim, now: now)
        swim.swimMode = .quick
        swim.stroke = .freestyle
        swim.quickDistanceM = 600
        swim.quickEquipment = []

        var strength = completedDraft(type: .strength, now: now)
        strength.strengthSets = [StrengthSetDraft(exerciseId: exercise.id, exerciseName: exercise.name, metricMode: .weighted, weightKg: 40, reps: 8)]

        var cardio = completedDraft(type: .cardio, now: now)
        cardio.cardioSubtype = .run
        cardio.locationType = .outdoor
        cardio.cardioDistanceM = 5_000

        for draft in [swim, strength, cardio] { _ = try repository.save(draft) }
        XCTAssertEqual(try repository.fetch().count, 3)

        swim.quickDistanceM = 800
        strength.strengthSets[0].weightKg = 45
        cardio.cardioDistanceM = 6_000
        for draft in [swim, strength, cardio] { _ = try repository.save(draft) }

        XCTAssertEqual(try repository.fetchDraft(id: swim.id)?.quickDistanceM, 800)
        XCTAssertEqual(try repository.fetchDraft(id: strength.id)?.strengthSets.first?.weightKg, 45)
        let previous = try XCTUnwrap(repository.latestStrengthPerformance(exerciseId: exercise.id))
        XCTAssertEqual(previous.weightKg, 45)
        XCTAssertEqual(previous.reps, 8)
        XCTAssertEqual(try repository.fetchDraft(id: cardio.id)?.cardioDistanceM, 6_000)
        XCTAssertEqual(try repository.fetch().count, 3)

        for id in [swim.id, strength.id, cardio.id] { try repository.delete(id: id) }
        XCTAssertTrue(try repository.fetch().isEmpty)
        let context = ModelContext(container)
        XCTAssertTrue(try context.fetch(FetchDescriptor<SwimDetailModel>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<StrengthSetModel>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<CardioDetailModel>()).isEmpty)
    }

    func testActiveTimerRecoversAcrossRepositoryRecreation() throws {
        let container = try makeContainer()
        let start = Date(timeIntervalSince1970: 1_796_299_200)
        let workoutID = UUID()
        let firstRepository = WorkoutRepository(container: container, clock: FixedClock(date: start))
        try firstRepository.prepareStore()
        var draft = WorkoutDraft(id: workoutID, type: .cardio)
        draft.cardioSubtype = .run
        _ = try firstRepository.startTimer(draft)

        let afterTwoMinutes = start.addingTimeInterval(120)
        let restoredRepository = WorkoutRepository(container: container, clock: FixedClock(date: afterTwoMinutes))
        let restored = try XCTUnwrap(restoredRepository.activeSession())
        XCTAssertEqual(restored.workoutId, workoutID)
        XCTAssertEqual(restored.status, .active)
        XCTAssertEqual(restored.elapsed(at: afterTwoMinutes), 120)

        let paused = try restoredRepository.pauseTimer()
        XCTAssertEqual(paused.status, .paused)
        XCTAssertEqual(paused.elapsed(at: afterTwoMinutes), 120)

        let coldRepository = WorkoutRepository(container: container, clock: FixedClock(date: afterTwoMinutes.addingTimeInterval(300)))
        XCTAssertEqual(try coldRepository.activeSession()?.elapsed(at: afterTwoMinutes.addingTimeInterval(300)), 120)
        let review = try coldRepository.finishTimer()
        XCTAssertEqual(review.status, .review)
        XCTAssertEqual(review.durationSec, 120)
        try coldRepository.discardActiveSession(keepDraft: true)
        XCTAssertNil(try coldRepository.activeSession())
        XCTAssertEqual(try coldRepository.fetchDraft(id: workoutID)?.status, .draft)
    }

    func testClockRollbackRequiresExplicitResolutionWithoutChangingAccumulatedTime() throws {
        let container = try makeContainer()
        let start = Date(timeIntervalSince1970: 1_796_299_200)
        let firstRepository = WorkoutRepository(container: container, clock: FixedClock(date: start))
        try firstRepository.prepareStore()
        var draft = WorkoutDraft(type: .cardio)
        draft.cardioSubtype = .run
        _ = try firstRepository.startTimer(draft)

        let rolledBack = start.addingTimeInterval(-300)
        let affectedRepository = WorkoutRepository(container: container, clock: FixedClock(date: rolledBack))
        let affected = try XCTUnwrap(affectedRepository.activeSession())
        XCTAssertTrue(affected.hasClockRollback(at: rolledBack))
        XCTAssertEqual(affected.elapsed(at: rolledBack), 0)
        XCTAssertThrowsError(try affectedRepository.pauseTimer())

        let paused = try affectedRepository.resolveClockRollback(continueRunning: false)
        XCTAssertEqual(paused.status, .paused)
        XCTAssertNil(paused.runningSince)
        XCTAssertEqual(paused.accumulatedSec, 0)

        let normalRepository = WorkoutRepository(container: container, clock: FixedClock(date: rolledBack.addingTimeInterval(60)))
        XCTAssertThrowsError(try normalRepository.resolveClockRollback(continueRunning: true))
        XCTAssertEqual(try normalRepository.activeSession()?.elapsed(at: rolledBack.addingTimeInterval(60)), 0)
    }

    func testRestCountdownPersistsExpiresAtZeroAndCanBeCleared() throws {
        let container=try makeContainer();let start=Date(timeIntervalSince1970:1_796_299_200)
        let repository=WorkoutRepository(container:container,clock:FixedClock(date:start));try repository.prepareStore()
        var draft=WorkoutDraft(type:.strength);_=try repository.startTimer(draft)
        let resting=try repository.beginRest(seconds:90)
        XCTAssertEqual(resting.restRemaining(at:start),90)

        let later=start.addingTimeInterval(120)
        let restored=WorkoutRepository(container:container,clock:FixedClock(date:later))
        XCTAssertEqual(try restored.activeSession()?.restRemaining(at:later),0)
        XCTAssertNotNil(try restored.activeSession()?.restEndAt)
        XCTAssertNil(try restored.endRest().restEndAt)
    }

    private func completedDraft(type: SportType, now: Date) -> WorkoutDraft {
        var draft = WorkoutDraft(type: type)
        draft.status = .completed
        draft.startAt = now.addingTimeInterval(-1800)
        draft.endAt = now
        draft.durationSec = 1800
        draft.movingSec = 1500
        return draft
    }

    private func makeContainer(storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: MotionLogSchemaV1.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration("MotionLogTests", schema: schema, url: storeURL, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: MotionLogMigrationPlan.self,
            configurations: [configuration]
        )
    }
}
