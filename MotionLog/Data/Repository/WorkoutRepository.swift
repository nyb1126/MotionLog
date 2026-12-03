import Foundation
import SwiftData

@MainActor
final class WorkoutRepository {
    let container: ModelContainer
    private let context: ModelContext
    private let clock: any Clock

    init(container: ModelContainer, clock: any Clock = SystemClock()) {
        self.container = container
        self.context = ModelContext(container)
        self.context.autosaveEnabled = false
        self.clock = clock
    }

    func prepareStore() throws {
        try ExerciseSeed.apply(to: context, now: clock.now())
    }

    func save(_ input: WorkoutDraft) throws -> WorkoutSummary {
        var draft = input
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.venue = draft.venue.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let issues = WorkoutValidator.validate(draft, clock: clock)
        if !issues.isEmpty { throw AppError.validation(issues) }

        let now = clock.now()
        do {
            let id = draft.id
            let descriptor = FetchDescriptor<WorkoutModel>(predicate: #Predicate { $0.id == id })
            let model: WorkoutModel
            if let existing = try context.fetch(descriptor).first {
                model = existing
                assign(draft, to: model, updatedAt: now)
                try deleteDetails(workoutId: id)
            } else {
                model = WorkoutModel(id: id, type: draft.type.rawValue, status: draft.status.rawValue, startAt: draft.startAt, endAt: draft.endAt, zoneID: draft.zoneID, durationSec: draft.durationSec, movingSec: draft.movingSec, venue: draft.venue.nilIfEmpty, note: draft.note, rpe: draft.rpe, avgHeartRate: draft.avgHeartRate, energyKcal: draft.energyKcal, source: draft.source.rawValue, title: draft.title.nilIfEmpty, createdAt: now, updatedAt: now)
                context.insert(model)
            }
            try insertDetails(for: draft, now: now)
            try context.save()
            return try summary(for: model)
        } catch let error as AppError {
            context.rollback()
            throw error
        } catch {
            context.rollback()
            throw AppError.storage(error.localizedDescription)
        }
    }

    func fetch(filter: SportType? = nil, includeDrafts: Bool = false, search: String = "", limit: Int = 100, offset: Int = 0) throws -> [WorkoutSummary] {
        let descriptor = FetchDescriptor<WorkoutModel>(sortBy: [SortDescriptor(\.startAt, order: .reverse)])
        let matched = try context.fetch(descriptor).filter { workout in
            (includeDrafts || workout.status == WorkoutStatus.completed.rawValue) &&
            (filter == nil || workout.type == filter?.rawValue) &&
            (search.isEmpty || (workout.title ?? "").localizedCaseInsensitiveContains(search) || (workout.venue ?? "").localizedCaseInsensitiveContains(search) || workout.note.localizedCaseInsensitiveContains(search))
        }
        .sorted { lhs, rhs in lhs.startAt == rhs.startAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.startAt > rhs.startAt }
        let models = Array(matched.dropFirst(offset).prefix(limit))
        return try models.map(summary(for:))
    }

    func fetchDraft(id: UUID) throws -> WorkoutDraft? {
        let descriptor = FetchDescriptor<WorkoutModel>(predicate: #Predicate { $0.id == id })
        guard let model = try context.fetch(descriptor).first, let type = SportType(rawValue: model.type), let status = WorkoutStatus(rawValue: model.status), let source = WorkoutSource(rawValue: model.source) else { return nil }
        var draft = WorkoutDraft(id: model.id, type: type, status: status, startAt: model.startAt, endAt: model.endAt, zoneID: model.zoneID, durationSec: model.durationSec, movingSec: model.movingSec, venue: model.venue ?? "", note: model.note, rpe: model.rpe, avgHeartRate: model.avgHeartRate, energyKcal: model.energyKcal, source: source, title: model.title ?? "")
        try populateDetails(&draft)
        return draft
    }

    func delete(id: UUID) throws {
        do {
            let descriptor = FetchDescriptor<WorkoutModel>(predicate: #Predicate { $0.id == id })
            guard let workout = try context.fetch(descriptor).first else { return }
            try deleteDetails(workoutId: id)
            try deleteAll(CourseLessonModel.self, matching: { $0.workoutId == id })
            let occurrences = try context.fetch(FetchDescriptor<PlanOccurrenceModel>()).filter { $0.workoutId == id }
            for occurrence in occurrences { context.delete(occurrence) }
            try deleteAll(ActiveTimerModel.self, matching: { $0.workoutId == id })
            context.delete(workout)
            try context.save()
        } catch {
            context.rollback()
            throw AppError.storage(error.localizedDescription)
        }
    }

    func exercises(includeArchived: Bool = false) throws -> [ExerciseDTO] {
        try context.fetch(FetchDescriptor<ExerciseModel>(sortBy: [SortDescriptor(\.muscle), SortDescriptor(\.name)])).filter { includeArchived || !$0.isArchived }.compactMap { model in
            guard let mode = StrengthMetricMode(rawValue: model.metricMode) else { return nil }
            return ExerciseDTO(id: model.id, name: model.name, muscle: model.muscle, equipment: model.equipment, metricMode: mode, isBuiltin: model.isBuiltin, isArchived: model.isArchived)
        }
    }

    func latestStrengthPerformance(exerciseId: UUID, excluding workoutId: UUID? = nil) throws -> StrengthPerformanceDTO? {
        let workouts = try context.fetch(FetchDescriptor<WorkoutModel>(sortBy: [SortDescriptor(\.startAt, order: .reverse)]))
            .filter { $0.status == WorkoutStatus.completed.rawValue && $0.type == SportType.strength.rawValue && $0.id != workoutId }
        for workout in workouts {
            let id = workout.id
            if let set = try context.fetch(FetchDescriptor<StrengthSetModel>(predicate: #Predicate { $0.workoutId == id }))
                .first(where: { $0.exerciseId == exerciseId && $0.completed && $0.kind != StrengthSetKind.warmup.rawValue }) {
                return StrengthPerformanceDTO(performedAt: workout.startAt, weightKg: set.weightKg, reps: set.reps, durationSec: set.durationSec, distanceM: set.distanceM)
            }
        }
        return nil
    }

    func exportDrafts(completedOnly:Bool=true)throws->[WorkoutDraft]{
        let models=try context.fetch(FetchDescriptor<WorkoutModel>(sortBy:[SortDescriptor(\.startAt)]))
        return try models.filter{!completedOnly || $0.status == WorkoutStatus.completed.rawValue}.compactMap{try fetchDraft(id:$0.id)}
    }

    func startTimer(_ input: WorkoutDraft) throws -> ActiveSessionSnapshot {
        if try activeSession() != nil { throw AppError.validation([.init(field:"activeSession",code:"duplicate",message:"已有一项训练正在进行，请先完成或保留该训练")]) }
        var draft = input
        draft.status = .active
        draft.source = .timer
        draft.durationSec = 0
        draft.endAt = nil
        _ = try save(draft)
        let now=clock.now()
        let timer=ActiveTimerModel(workoutId:draft.id,accumulatedSec:0,runningSince:now,restEndAt:nil,lastSavedAt:now)
        context.insert(timer)
        do { try context.save(); return ActiveSessionSnapshot(id:timer.id,workoutId:draft.id,type:draft.type,status:.active,accumulatedSec:0,runningSince:now,restEndAt:nil) }
        catch { context.rollback(); throw AppError.storage(error.localizedDescription) }
    }

    func activeSession() throws -> ActiveSessionSnapshot? {
        guard let timer=try context.fetch(FetchDescriptor<ActiveTimerModel>()).first else { return nil }
        let workoutID=timer.workoutId
        guard let workout=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == workoutID})).first,
              let type=SportType(rawValue:workout.type), let status=WorkoutStatus(rawValue:workout.status) else { return nil }
        return ActiveSessionSnapshot(id:timer.id,workoutId:workoutID,type:type,status:status,accumulatedSec:timer.accumulatedSec,runningSince:timer.runningSince,restEndAt:timer.restEndAt)
    }

    func pauseTimer() throws -> ActiveSessionSnapshot {
        if let session = try activeSession(), session.hasClockRollback(at: clock.now()) {
            throw AppError.validation([.init(field:"clock",code:"rollback",message:"检测到设备时间早于计时开始时间，请先确认如何继续计时")])
        }
        return try mutateTimer(status:.paused) { timer, now in
            if let since=timer.runningSince { timer.accumulatedSec += max(0, now.timeIntervalSince(since)) }
            timer.runningSince=nil
        }
    }


    func resolveClockRollback(continueRunning: Bool) throws -> ActiveSessionSnapshot {
        guard let session = try activeSession(), session.hasClockRollback(at: clock.now()) else {
            throw AppError.validation([.init(field:"clock",code:"normal",message:"当前未检测到设备时间异常")])
        }
        return try mutateTimer(status: continueRunning ? .active : .paused) { timer, now in
            timer.runningSince = continueRunning ? now : nil
        }
    }

    func resumeTimer() throws -> ActiveSessionSnapshot {
        try mutateTimer(status:.active) { timer, now in timer.runningSince=now }
    }

    func beginRest(seconds:Int) throws -> ActiveSessionSnapshot {
        guard seconds > 0 else { throw AppError.validation([.init(field:"rest",code:"range",message:"休息时间必须大于 0")]) }
        return try mutateTimer(status:nil) { timer, now in timer.restEndAt=now.addingTimeInterval(TimeInterval(seconds)) }
    }


    func endRest() throws -> ActiveSessionSnapshot {
        try mutateTimer(status:nil) { timer, _ in timer.restEndAt=nil }
    }

    func finishTimer() throws -> WorkoutDraft {
        let snapshot=try pauseTimer()
        let workoutID=snapshot.workoutId; let now=clock.now()
        guard let workout=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == workoutID})).first else { throw AppError.storage("活动训练记录不存在") }
        workout.status=WorkoutStatus.review.rawValue; workout.durationSec=max(1,Int(snapshot.accumulatedSec.rounded(.down))); workout.endAt=now; workout.updatedAt=now
        if let timer=try context.fetch(FetchDescriptor<ActiveTimerModel>()).first { timer.runningSince=nil; timer.restEndAt=nil; timer.accumulatedSec=Double(workout.durationSec); timer.lastSavedAt=now }
        do { try context.save(); guard let draft=try fetchDraft(id:workoutID) else { throw AppError.storage("无法读取待确认训练") }; return draft }
        catch let error as AppError { context.rollback(); throw error }
        catch { context.rollback(); throw AppError.storage(error.localizedDescription) }
    }

    func discardActiveSession(keepDraft:Bool) throws {
        guard let snapshot=try activeSession() else { return }
        if keepDraft {
            let id=snapshot.workoutId
            if let workout=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == id})).first { workout.status=WorkoutStatus.draft.rawValue; workout.updatedAt=clock.now() }
            try deleteAll(ActiveTimerModel.self,matching:{$0.workoutId == id}); try context.save()
        } else { try delete(id:snapshot.workoutId) }
    }

    private func mutateTimer(status:WorkoutStatus?, mutation:(ActiveTimerModel,Date)->Void) throws -> ActiveSessionSnapshot {
        guard let timer=try context.fetch(FetchDescriptor<ActiveTimerModel>()).first else { throw AppError.storage("没有正在进行的训练") }
        let now=clock.now(); mutation(timer,now); timer.lastSavedAt=now; let workoutID=timer.workoutId
        guard let workout=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == workoutID})).first else { throw AppError.storage("活动训练记录不存在") }
        if let status { workout.status=status.rawValue }; workout.updatedAt=now
        do { try context.save(); return try activeSession()! } catch { context.rollback(); throw AppError.storage(error.localizedDescription) }
    }

    private func assign(_ draft: WorkoutDraft, to model: WorkoutModel, updatedAt: Date) {
        model.type=draft.type.rawValue; model.status=draft.status.rawValue; model.startAt=draft.startAt; model.endAt=draft.endAt; model.zoneID=draft.zoneID; model.durationSec=draft.durationSec; model.movingSec=draft.movingSec; model.venue=draft.venue.nilIfEmpty; model.note=draft.note; model.rpe=draft.rpe; model.avgHeartRate=draft.avgHeartRate; model.energyKcal=draft.energyKcal; model.source=draft.source.rawValue; model.title=draft.title.nilIfEmpty; model.updatedAt=updatedAt
    }

    private func insertDetails(for draft: WorkoutDraft, now: Date) throws {
        switch draft.type {
        case .swim:
            context.insert(SwimDetailModel(workoutId: draft.id, mode: draft.swimMode.rawValue, waterType: draft.waterType.rawValue, poolLengthM: draft.waterType == .pool ? draft.poolLengthM : nil, stroke: draft.stroke?.rawValue, quickDistanceM: draft.swimMode == .quick ? draft.quickDistanceM : nil, quickLongestM: draft.swimMode == .quick ? draft.quickLongestM : nil, quickEquipment: draft.swimMode == .quick ? draft.quickEquipment?.map(\.rawValue) : nil, coachNote: draft.coachNote.nilIfEmpty, breathingScore: draft.breathingScore, kickScore: draft.kickScore, strokeScore: draft.strokeScore, createdAt: now, updatedAt: now))
            for (position, set) in draft.swimSets.enumerated() where draft.swimMode == .sets {
                context.insert(SwimSetModel(id: set.id, workoutId: draft.id, position: position, stroke: set.stroke.rawValue, drill: set.drill.rawValue, equipment: set.equipment?.map(\.rawValue), plannedRepeats: set.plannedRepeats, completedRepeats: set.completedRepeats, repDistanceM: set.repDistanceM, actualDistanceM: set.actualDistanceM, movingSec: set.movingSec, restSec: set.restSec, longestContinuousM: set.longestContinuousM, note: set.note, createdAt: now, updatedAt: now))
            }
        case .strength:
            for (position, set) in draft.strengthSets.enumerated() {
                context.insert(StrengthSetModel(id: set.id, workoutId: draft.id, exerciseId: set.exerciseId, exerciseNameSnapshot: set.exerciseName, metricModeSnapshot: set.metricMode.rawValue, position: position, kind: set.kind.rawValue, weightKg: set.weightKg, reps: set.reps, durationSec: set.durationSec, distanceM: set.distanceM, completed: set.completed, rpe: set.rpe, restSec: set.restSec, note: set.note, createdAt: now, updatedAt: now))
            }
        case .cardio:
            context.insert(CardioDetailModel(workoutId: draft.id, subtype: draft.cardioSubtype.rawValue, customName: draft.cardioCustomName.nilIfEmpty, locationType: draft.locationType.rawValue, distanceM: draft.cardioDistanceM, count: draft.cardioCount, createdAt: now, updatedAt: now))
        }
    }

    private func populateDetails(_ draft: inout WorkoutDraft) throws {
        let id = draft.id
        switch draft.type {
        case .swim:
            if let detail = try context.fetch(FetchDescriptor<SwimDetailModel>(predicate: #Predicate { $0.workoutId == id })).first {
                draft.swimMode = SwimMode(rawValue: detail.mode) ?? .quick; draft.waterType = WaterType(rawValue: detail.waterType) ?? .pool; draft.poolLengthM = detail.poolLengthM; draft.stroke = detail.stroke.flatMap(SwimStroke.init(rawValue:)); draft.quickDistanceM = detail.quickDistanceM; draft.quickLongestM = detail.quickLongestM; draft.quickEquipment = detail.quickEquipment?.compactMap(SwimEquipment.init(rawValue:)); draft.coachNote = detail.coachNote ?? ""; draft.breathingScore = detail.breathingScore; draft.kickScore = detail.kickScore; draft.strokeScore = detail.strokeScore
            }
            let sets = try context.fetch(FetchDescriptor<SwimSetModel>(predicate: #Predicate { $0.workoutId == id }, sortBy: [SortDescriptor(\.position)]))
            draft.swimSets = sets.compactMap { set in guard let stroke=SwimStroke(rawValue:set.stroke), let drill=SwimDrill(rawValue:set.drill) else { return nil }; return SwimSetDraft(id:set.id, stroke:stroke, drill:drill, equipment:set.equipment?.compactMap(SwimEquipment.init(rawValue:)), plannedRepeats:set.plannedRepeats, completedRepeats:set.completedRepeats, repDistanceM:set.repDistanceM, actualDistanceM:set.actualDistanceM, movingSec:set.movingSec, restSec:set.restSec, longestContinuousM:set.longestContinuousM, note:set.note) }
        case .strength:
            let sets = try context.fetch(FetchDescriptor<StrengthSetModel>(predicate: #Predicate { $0.workoutId == id }, sortBy: [SortDescriptor(\.position)]))
            draft.strengthSets = sets.compactMap { set in guard let mode=StrengthMetricMode(rawValue:set.metricModeSnapshot), let kind=StrengthSetKind(rawValue:set.kind) else { return nil }; return StrengthSetDraft(id:set.id, exerciseId:set.exerciseId, exerciseName:set.exerciseNameSnapshot, metricMode:mode, kind:kind, weightKg:set.weightKg, reps:set.reps, durationSec:set.durationSec, distanceM:set.distanceM, completed:set.completed, rpe:set.rpe, restSec:set.restSec, note:set.note) }
        case .cardio:
            if let detail = try context.fetch(FetchDescriptor<CardioDetailModel>(predicate: #Predicate { $0.workoutId == id })).first { draft.cardioSubtype=CardioSubtype(rawValue:detail.subtype) ?? .other; draft.cardioCustomName=detail.customName ?? ""; draft.locationType=LocationType(rawValue:detail.locationType) ?? .unknown; draft.cardioDistanceM=detail.distanceM; draft.cardioCount=detail.count }
        }
    }

    private func summary(for model: WorkoutModel) throws -> WorkoutSummary {
        let id = model.id; let type = SportType(rawValue: model.type) ?? .cardio
        var distance: Double?; var setCount = 0
        switch type {
        case .swim:
            if let detail = try context.fetch(FetchDescriptor<SwimDetailModel>(predicate: #Predicate { $0.workoutId == id })).first { distance = detail.quickDistanceM }
            let sets = try context.fetch(FetchDescriptor<SwimSetModel>(predicate: #Predicate { $0.workoutId == id })); if !sets.isEmpty { distance = sets.reduce(0) { $0 + ($1.actualDistanceM ?? Double($1.completedRepeats) * $1.repDistanceM) }; setCount = sets.count }
        case .strength:
            setCount = try context.fetch(FetchDescriptor<StrengthSetModel>(predicate: #Predicate { $0.workoutId == id })).count
        case .cardio:
            distance = try context.fetch(FetchDescriptor<CardioDetailModel>(predicate: #Predicate { $0.workoutId == id })).first?.distanceM
        }
        return WorkoutSummary(id:model.id, type:type, status:WorkoutStatus(rawValue:model.status) ?? .draft, startAt:model.startAt, durationSec:model.durationSec, title:model.title ?? type.title, venue:model.venue, note:model.note, distanceM:distance, setCount:setCount)
    }

    private func deleteDetails(workoutId: UUID) throws {
        try deleteAll(SwimDetailModel.self, matching: { $0.workoutId == workoutId }); try deleteAll(SwimSetModel.self, matching: { $0.workoutId == workoutId }); try deleteAll(StrengthSetModel.self, matching: { $0.workoutId == workoutId }); try deleteAll(CardioDetailModel.self, matching: { $0.workoutId == workoutId }); try deleteAll(ActiveTimerModel.self, matching: { $0.workoutId == workoutId })
    }

    private func deleteAll<T: PersistentModel>(_ type: T.Type, matching predicate: (T) -> Bool) throws {
        for model in try context.fetch(FetchDescriptor<T>()).filter(predicate) { context.delete(model) }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

@MainActor
final class SupportingRepository {
    private let context:ModelContext
    private let clock:any Clock
    private let settingsID=UUID(uuidString:"00000000-0000-0000-0000-000000000001")!

    init(container:ModelContainer,clock:any Clock=SystemClock()) { context=ModelContext(container);context.autosaveEnabled=false;self.clock=clock }

    func bodyMetrics(kind:BodyMetricKind?=nil)throws->[BodyMetricDTO] {
        try context.fetch(FetchDescriptor<BodyMetricModel>(sortBy:[SortDescriptor(\.measuredAt,order:.reverse)])).compactMap{model in
            guard let value=BodyMetricKind(rawValue:model.kind), kind == nil || value == kind else{return nil}
            return BodyMetricDTO(id:model.id,measuredAt:model.measuredAt,zoneID:model.zoneID,kind:value,value:model.value,note:model.note)
        }
    }
    func bodyTrend(kind:BodyMetricKind?=nil)throws->[BodyMetricDTO] {
        var latest:[String:BodyMetricDTO]=[:]
        for item in try bodyMetrics(kind:kind) {
            let key="\(item.kind.rawValue)|\(AnalyticsDateRange.dayKey(for:item.measuredAt,zoneID:item.zoneID))"
            if let current=latest[key],current.measuredAt > item.measuredAt || (current.measuredAt == item.measuredAt && current.id.uuidString < item.id.uuidString){continue}
            latest[key]=item
        }
        return latest.values.sorted{$0.measuredAt == $1.measuredAt ? $0.id.uuidString < $1.id.uuidString:$0.measuredAt < $1.measuredAt}
    }
    func saveBodyMetric(id:UUID=UUID(),kind:BodyMetricKind,value:Double,measuredAt:Date,note:String)throws {
        let valid:Bool = switch kind {case .weight:value >= 1 && value <= 500;case .bodyFat:value >= 0 && value <= 100;case .chest,.waist,.hip:value >= 1 && value <= 300}
        guard value.isFinite && valid else{throw AppError.validation([.init(field:"value",code:"range",message:"测量值超出允许范围")])}
        let now=clock.now();let cleanNote=note.trimmingCharacters(in:.whitespacesAndNewlines)
        try commit{
            if let model=try context.fetch(FetchDescriptor<BodyMetricModel>(predicate:#Predicate{$0.id == id})).first {
                model.measuredAt=measuredAt;model.zoneID=TimeZone.current.identifier;model.kind=kind.rawValue;model.value=value;model.note=cleanNote;model.updatedAt=now
            } else {
                context.insert(BodyMetricModel(id:id,measuredAt:measuredAt,zoneID:TimeZone.current.identifier,kind:kind.rawValue,value:value,note:cleanNote,createdAt:now,updatedAt:now))
            }
        }
    }
    func deleteBodyMetric(_ id:UUID)throws{try commit{for item in try context.fetch(FetchDescriptor<BodyMetricModel>(predicate:#Predicate{$0.id == id})){context.delete(item)}}}

    func goals()throws->[GoalDTO]{try context.fetch(FetchDescriptor<GoalModel>(sortBy:[SortDescriptor(\.createdAt,order:.reverse)])).compactMap{m in guard let metric=GoalMetric(rawValue:m.metric),let period=GoalPeriod(rawValue:m.period)else{return nil};return GoalDTO(id:m.id,metric:metric,sportType:m.sportType.flatMap(SportType.init(rawValue:)),period:period,targetValue:m.targetValue,startDay:m.startDay,endDay:m.endDay,enabled:m.enabled,note:m.note)}}
    func saveGoal(metric:GoalMetric,sportType:SportType?,period:GoalPeriod,targetValue:Double,startDay:String,endDay:String?,note:String)throws{
        guard targetValue.isFinite && targetValue > 0 else{throw AppError.validation([.init(field:"targetValue",code:"range",message:"目标值必须大于 0")])}
        let now=clock.now();try commit{context.insert(GoalModel(metric:metric.rawValue,sportType:sportType?.rawValue,period:period.rawValue,targetValue:targetValue,startDay:startDay,endDay:endDay,enabled:true,note:note,createdAt:now,updatedAt:now))}
    }
    func deleteGoal(_ id:UUID)throws{try commit{for item in try context.fetch(FetchDescriptor<GoalModel>(predicate:#Predicate{$0.id == id})){context.delete(item)}}}

    func coursePacks()throws->[CoursePackDTO]{
        let lessons=try context.fetch(FetchDescriptor<CourseLessonModel>());return try context.fetch(FetchDescriptor<CoursePackModel>(sortBy:[SortDescriptor(\.purchasedAt,order:.reverse)])).map{pack in CoursePackDTO(id:pack.id,name:pack.name,purchasedCount:pack.purchasedCount,bonusCount:pack.bonusCount,priorUsed:pack.priorUsed,linkedUsed:lessons.filter{$0.packId == pack.id}.count,purchasedAt:pack.purchasedAt,priceFen:pack.priceFen,archived:pack.archived,note:pack.note)}
    }
    func saveCoursePack(name:String,purchased:Int,bonus:Int,priorUsed:Int,purchasedAt:Date,priceFen:Int?,note:String)throws{
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines);guard !clean.isEmpty && clean.count <= 100 else{throw AppError.validation([.init(field:"name",code:"required",message:"课程包名称不能为空且不超过 100 字符")])};guard purchased >= 0 && bonus >= 0 && priorUsed >= 0 && priorUsed <= purchased+bonus else{throw AppError.validation([.init(field:"counts",code:"range",message:"已用课时不能超过购买与赠送总课时")])};let now=clock.now();try commit{context.insert(CoursePackModel(name:clean,purchasedCount:purchased,bonusCount:bonus,priorUsed:priorUsed,purchasedAt:purchasedAt,lessonDurationSec:nil,priceFen:priceFen,archived:false,note:note,createdAt:now,updatedAt:now))}
    }
    func archiveCoursePack(_ id:UUID)throws{try commit{let items=try context.fetch(FetchDescriptor<CoursePackModel>(predicate:#Predicate{$0.id == id}));items.first?.archived=true;items.first?.updatedAt=clock.now()}}

    func courseLesson(workoutId:UUID)throws->CourseLessonDTO?{try context.fetch(FetchDescriptor<CourseLessonModel>(predicate:#Predicate{$0.workoutId == workoutId})).first.map{CourseLessonDTO(id:$0.id,packId:$0.packId,workoutId:$0.workoutId,lessonNo:$0.lessonNo,note:$0.note)}}
    func linkCourse(packId:UUID,workoutId:UUID,lessonNo:Int?,note:String)throws{
        let workouts=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == workoutId}));guard let workout=workouts.first,workout.type == SportType.swim.rawValue,workout.status == WorkoutStatus.completed.rawValue else{throw AppError.validation([.init(field:"workout",code:"type",message:"课程只能关联已完成的游泳训练")])}
        guard try courseLesson(workoutId:workoutId) == nil else{throw AppError.validation([.init(field:"workout",code:"duplicate",message:"这条训练已经关联课程")])}
        guard let pack=try context.fetch(FetchDescriptor<CoursePackModel>(predicate:#Predicate{$0.id == packId})).first,!pack.archived else{throw AppError.validation([.init(field:"pack",code:"missing",message:"课程包不存在或已归档")])}
        let existing=try context.fetch(FetchDescriptor<CourseLessonModel>()).filter{$0.packId == packId};guard pack.priorUsed+existing.count < pack.purchasedCount+pack.bonusCount else{throw AppError.validation([.init(field:"pack",code:"exhausted",message:"课程包已没有剩余课时")])}
        var used=Set(existing.map(\.lessonNo));if pack.priorUsed > 0{used.formUnion(1...pack.priorUsed)};let selected=lessonNo ?? (1...max(pack.purchasedCount+pack.bonusCount,1)).first{!used.contains($0)} ?? 0
        guard selected > 0,!used.contains(selected) else{throw AppError.validation([.init(field:"lessonNo",code:"duplicate",message:"课号已使用或无效")])}
        let now=clock.now();try commit{context.insert(CourseLessonModel(packId:packId,workoutId:workoutId,lessonNo:selected,note:note,createdAt:now,updatedAt:now))}
    }
    func unlinkCourse(workoutId:UUID)throws{try commit{for lesson in try context.fetch(FetchDescriptor<CourseLessonModel>(predicate:#Predicate{$0.workoutId == workoutId})){context.delete(lesson)}}}

    func plans()throws->[PlanDTO]{try context.fetch(FetchDescriptor<PlanModel>(sortBy:[SortDescriptor(\.startDay)])).compactMap{m in guard let type=SportType(rawValue:m.type)else{return nil};return PlanDTO(id:m.id,title:m.title,type:type,startDay:m.startDay,endDay:m.endDay,zoneID:m.zoneID,localHour:m.localHour,localMinute:m.localMinute,weekdays:m.weekdays,reminderEnabled:m.reminderEnabled,leadMinutes:m.leadMinutes,archived:m.archived,note:m.note)}}
    func savePlan(title:String,type:SportType,startDay:String,endDay:String?,hour:Int,minute:Int,weekdays:[Int],reminderEnabled:Bool,leadMinutes:Int,note:String)throws{
        let clean=title.trimmingCharacters(in:.whitespacesAndNewlines);guard !clean.isEmpty && clean.count <= 100 else{throw AppError.validation([.init(field:"title",code:"required",message:"计划标题不能为空且不超过 100 字符")])};guard (0...23).contains(hour),(0...59).contains(minute),weekdays.allSatisfy({(1...7).contains($0)}) else{throw AppError.validation([.init(field:"schedule",code:"range",message:"计划时间或星期设置无效")])};let now=clock.now();try commit{context.insert(PlanModel(title:clean,type:type.rawValue,templateId:nil,startDay:startDay,endDay:endDay,zoneID:TimeZone.current.identifier,localHour:hour,localMinute:minute,weekdays:Array(Set(weekdays)).sorted(),reminderEnabled:reminderEnabled,leadMinutes:max(0,leadMinutes),archived:false,note:note,createdAt:now,updatedAt:now))}
    }
    func deletePlan(_ id:UUID)throws{try commit{for item in try context.fetch(FetchDescriptor<PlanOccurrenceModel>()).filter({$0.planId == id}){context.delete(item)};for item in try context.fetch(FetchDescriptor<PlanModel>(predicate:#Predicate{$0.id == id})){context.delete(item)}}}
    func pendingPlanOccurrences(from start:Date=Date(),days:Int=30)throws->[PendingPlanOccurrence]{
        let plans=try context.fetch(FetchDescriptor<PlanModel>()).filter{!$0.archived};let existing=try context.fetch(FetchDescriptor<PlanOccurrenceModel>());var result:[PendingPlanOccurrence]=[]
        for plan in plans{guard let type=SportType(rawValue:plan.type),let zone=TimeZone(identifier:plan.zoneID)else{continue};var calendar=Calendar(identifier:.iso8601);calendar.timeZone=zone;guard let planStart=parseDay(plan.startDay,calendar:calendar)else{continue};let lower=max(calendar.startOfDay(for:start),planStart);let upperByWindow=calendar.date(byAdding:.day,value:max(0,days-1),to:lower)!;let upper=plan.endDay.flatMap{parseDay($0,calendar:calendar)}.map{min($0,upperByWindow)} ?? upperByWindow
            var date=lower;while date <= upper{let day=formatDay(date,calendar:calendar);let weekday=calendar.component(.weekday,from:date);let mondayIndex=((weekday+5)%7)+1;let matches=plan.weekdays.isEmpty ? day == plan.startDay : plan.weekdays.contains(mondayIndex);let already=existing.contains{$0.planId == plan.id && $0.localDay == day};if matches && !already{result.append(PendingPlanOccurrence(planId:plan.id,planTitle:plan.title,type:type,localDay:day,localHour:plan.localHour,localMinute:plan.localMinute))};date=calendar.date(byAdding:.day,value:1,to:date)!}
        }
        return result.sorted{$0.localDay == $1.localDay ? $0.localHour < $1.localHour:$0.localDay < $1.localDay}
    }
    func markPlanSkipped(planId:UUID,localDay:String)throws{let now=clock.now();try commit{let duplicate=try context.fetch(FetchDescriptor<PlanOccurrenceModel>()).contains{$0.planId == planId && $0.localDay == localDay};guard !duplicate else{return};context.insert(PlanOccurrenceModel(planId:planId,localDay:localDay,state:"skipped",workoutId:nil,createdAt:now,updatedAt:now))}}
    func completePlan(planId:UUID,localDay:String,workoutId:UUID)throws{
        guard let plan=try context.fetch(FetchDescriptor<PlanModel>(predicate:#Predicate{$0.id == planId})).first,let workout=try context.fetch(FetchDescriptor<WorkoutModel>(predicate:#Predicate{$0.id == workoutId})).first else{throw AppError.validation([.init(field:"association",code:"missing",message:"计划或训练不存在")])};guard workout.status == WorkoutStatus.completed.rawValue,workout.type == plan.type else{throw AppError.validation([.init(field:"workout",code:"type",message:"只能关联同类型的已完成训练")])};guard let zone=TimeZone(identifier:workout.zoneID)else{throw AppError.validation([.init(field:"zoneID",code:"invalid",message:"训练时区无效")])};var calendar=Calendar(identifier:.iso8601);calendar.timeZone=zone;guard formatDay(workout.startAt,calendar:calendar) == localDay else{throw AppError.validation([.init(field:"workout",code:"date",message:"训练归属日必须与计划日期一致")])};let all=try context.fetch(FetchDescriptor<PlanOccurrenceModel>());guard !all.contains(where:{$0.workoutId == workoutId}),!all.contains(where:{$0.planId == planId && $0.localDay == localDay})else{throw AppError.validation([.init(field:"association",code:"duplicate",message:"计划日期或训练已被关联")])};let now=clock.now();try commit{context.insert(PlanOccurrenceModel(planId:planId,localDay:localDay,state:"done",workoutId:workoutId,createdAt:now,updatedAt:now))}
    }
    func eligibleWorkouts(planId:UUID,localDay:String)throws->[PlanWorkoutCandidate]{guard let plan=try context.fetch(FetchDescriptor<PlanModel>(predicate:#Predicate{$0.id == planId})).first else{return[]};let used=Set(try context.fetch(FetchDescriptor<PlanOccurrenceModel>()).compactMap(\.workoutId));return try context.fetch(FetchDescriptor<WorkoutModel>(sortBy:[SortDescriptor(\.startAt,order:.reverse)])).filter{workout in guard workout.status == WorkoutStatus.completed.rawValue,workout.type == plan.type,!used.contains(workout.id),let zone=TimeZone(identifier:workout.zoneID)else{return false};var calendar=Calendar(identifier:.iso8601);calendar.timeZone=zone;return formatDay(workout.startAt,calendar:calendar) == localDay}.map{PlanWorkoutCandidate(id:$0.id,title:$0.title ?? (SportType(rawValue:$0.type)?.title ?? "训练"),startAt:$0.startAt)}}
    private func parseDay(_ value:String,calendar:Calendar)->Date?{let parts=value.split(separator:"-").compactMap{Int($0)};guard parts.count == 3 else{return nil};return calendar.date(from:DateComponents(year:parts[0],month:parts[1],day:parts[2]))}
    private func formatDay(_ date:Date,calendar:Calendar)->String{let c=calendar.dateComponents([.year,.month,.day],from:date);return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)}

    func templates(includeArchived: Bool = false) throws -> [WorkoutTemplateDTO] {
        try context.fetch(FetchDescriptor<TemplateModel>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
            .compactMap { model in
                guard (includeArchived || !model.archived),
                      let type = SportType(rawValue: model.type),
                      (try? JSONDecoder().decode(WorkoutTemplatePayload.self, from: model.payloadJSON))?.version == 1 else {
                    return nil
                }
                return WorkoutTemplateDTO(id: model.id, name: model.name, type: type, archived: model.archived, note: model.note)
            }
    }

    func saveTemplate(name: String, note: String, from draft: WorkoutDraft) throws {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, cleanName.count <= 100 else {
            throw AppError.validation([.init(field: "name", code: "required", message: "模板名称不能为空且不超过 100 字符")])
        }
        let payload = templatePayload(from: draft)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)
        let now = clock.now()
        try commit {
            context.insert(TemplateModel(
                name: cleanName,
                type: draft.type.rawValue,
                payloadJSON: data,
                archived: false,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                createdAt: now,
                updatedAt: now
            ))
        }
    }

    func draftFromTemplate(_ id: UUID) throws -> WorkoutDraft {
        guard let model = try context.fetch(FetchDescriptor<TemplateModel>(predicate: #Predicate { $0.id == id })).first,
              !model.archived,
              let type = SportType(rawValue: model.type) else {
            throw AppError.validation([.init(field: "template", code: "missing", message: "模板不存在或已归档")])
        }
        let payload = try JSONDecoder().decode(WorkoutTemplatePayload.self, from: model.payloadJSON)
        guard payload.version == 1 else { throw AppError.unsupportedVersion }
        var draft = WorkoutDraft(type: type)
        draft.title = model.name
        if let swim = payload.swimDetail {
            draft.swimMode = swim.mode
            draft.waterType = swim.waterType
            draft.poolLengthM = swim.poolLengthM
            draft.stroke = swim.stroke
            draft.quickEquipment = swim.equipment
        }
        draft.swimSets = payload.swimSets.map {
            SwimSetDraft(
                stroke: $0.stroke,
                drill: $0.drill,
                equipment: $0.equipment,
                plannedRepeats: $0.plannedRepeats,
                completedRepeats: 0,
                repDistanceM: $0.repDistanceM,
                restSec: $0.restSec,
                note: $0.note
            )
        }
        draft.strengthSets = payload.strengthSets.map {
            StrengthSetDraft(
                exerciseId: $0.exerciseId,
                exerciseName: $0.exerciseName,
                metricMode: $0.metricMode,
                kind: $0.kind,
                weightKg: $0.weightKg,
                reps: $0.reps,
                durationSec: $0.durationSec,
                distanceM: $0.distanceM,
                completed: false,
                restSec: $0.restSec,
                note: $0.note
            )
        }
        if let cardio = payload.cardioDetail {
            draft.cardioSubtype = cardio.subtype
            draft.cardioCustomName = cardio.customName
            draft.locationType = cardio.locationType
        }
        return draft
    }

    func archiveTemplate(_ id: UUID) throws {
        try commit {
            guard let model = try context.fetch(FetchDescriptor<TemplateModel>(predicate: #Predicate { $0.id == id })).first else { return }
            model.archived = true
            model.updatedAt = clock.now()
        }
    }

    private func templatePayload(from draft: WorkoutDraft) -> WorkoutTemplatePayload {
        let swimDetail = draft.type == .swim ? WorkoutTemplatePayload.SwimDetail(
            mode: draft.swimMode,
            waterType: draft.waterType,
            poolLengthM: draft.poolLengthM,
            stroke: draft.stroke,
            equipment: draft.quickEquipment
        ) : nil
        let swimSets = draft.swimSets.map {
            WorkoutTemplatePayload.SwimSet(
                stroke: $0.stroke,
                drill: $0.drill,
                equipment: $0.equipment,
                plannedRepeats: $0.plannedRepeats,
                repDistanceM: $0.repDistanceM,
                restSec: $0.restSec,
                note: $0.note
            )
        }
        let strengthSets = draft.strengthSets.map {
            WorkoutTemplatePayload.StrengthSet(
                exerciseId: $0.exerciseId,
                exerciseName: $0.exerciseName,
                metricMode: $0.metricMode,
                kind: $0.kind,
                weightKg: $0.weightKg,
                reps: $0.reps,
                durationSec: $0.durationSec,
                distanceM: $0.distanceM,
                restSec: $0.restSec,
                note: $0.note
            )
        }
        let cardioDetail = draft.type == .cardio ? WorkoutTemplatePayload.CardioDetail(
            subtype: draft.cardioSubtype,
            customName: draft.cardioCustomName,
            locationType: draft.locationType
        ) : nil
        return WorkoutTemplatePayload(
            version: 1,
            swimDetail: swimDetail,
            swimSets: swimSets,
            strengthSets: strengthSets,
            cardioDetail: cardioDetail
        )
    }

    func settings()throws->AppSettingsDTO{guard let m=try context.fetch(FetchDescriptor<SettingsModel>(predicate:#Predicate{$0.id == settingsID})).first else{throw AppError.storage("设置记录不存在")};return AppSettingsDTO(appearance:m.appearance,defaultPoolLengthM:m.defaultPoolLengthM,defaultRestSec:m.defaultRestSec,autoRestEnabled:m.autoRestEnabled,backupReminderDays:m.backupReminderDays,lastExportAt:m.lastExportAt)}
    func saveSettings(_ value:AppSettingsDTO)throws{guard ["system","light","dark"].contains(value.appearance),value.defaultPoolLengthM >= 5,value.defaultPoolLengthM <= 200,value.defaultRestSec >= 0,value.defaultRestSec <= 3600,value.backupReminderDays >= 0 else{throw AppError.validation([.init(field:"settings",code:"range",message:"默认设置值无效")])};try commit{guard let m=try context.fetch(FetchDescriptor<SettingsModel>(predicate:#Predicate{$0.id == settingsID})).first else{throw AppError.storage("设置记录不存在")};m.appearance=value.appearance;m.defaultPoolLengthM=value.defaultPoolLengthM;m.defaultRestSec=value.defaultRestSec;m.autoRestEnabled=value.autoRestEnabled;m.backupReminderDays=value.backupReminderDays;m.lastExportAt=value.lastExportAt}}

    func createExercise(name:String,muscle:String,equipment:String,mode:StrengthMetricMode)throws{let clean=name.trimmingCharacters(in:.whitespacesAndNewlines);guard !clean.isEmpty && clean.count <= 100 else{throw AppError.validation([.init(field:"name",code:"required",message:"动作名称不能为空且不超过 100 字符")])};let now=clock.now();try commit{context.insert(ExerciseModel(id:UUID(),name:clean,muscle:muscle,equipment:equipment,metricMode:mode.rawValue,isBuiltin:false,seedKey:nil,createdAt:now,updatedAt:now))}}
    func archiveExercise(_ id:UUID)throws{try commit{guard let item=try context.fetch(FetchDescriptor<ExerciseModel>(predicate:#Predicate{$0.id == id})).first else{return};item.isArchived=true;item.updatedAt=clock.now()}}

    private func commit(_ changes:()throws->Void)throws{do{try changes();try context.save()}catch let error as AppError{context.rollback();throw error}catch{context.rollback();throw AppError.storage(error.localizedDescription)}}
}
