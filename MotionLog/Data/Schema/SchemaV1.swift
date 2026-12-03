import Foundation
import SwiftData

@Model final class WorkoutModel {
    @Attribute(.unique) var id: UUID
    var type: String
    var status: String
    var startAt: Date
    var endAt: Date?
    var zoneID: String
    var durationSec: Int
    var movingSec: Int?
    var venue: String?
    var note: String
    var rpe: Int?
    var avgHeartRate: Int?
    var energyKcal: Double?
    var source: String
    var title: String?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID, type: String, status: String, startAt: Date, endAt: Date?, zoneID: String, durationSec: Int, movingSec: Int?, venue: String?, note: String, rpe: Int?, avgHeartRate: Int?, energyKcal: Double?, source: String, title: String?, createdAt: Date, updatedAt: Date) {
        self.id = id; self.type = type; self.status = status; self.startAt = startAt; self.endAt = endAt
        self.zoneID = zoneID; self.durationSec = durationSec; self.movingSec = movingSec; self.venue = venue
        self.note = note; self.rpe = rpe; self.avgHeartRate = avgHeartRate; self.energyKcal = energyKcal
        self.source = source; self.title = title; self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

@Model final class SwimDetailModel {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var workoutId: UUID
    var mode: String; var waterType: String; var poolLengthM: Double?; var stroke: String?
    var quickDistanceM: Double?; var quickLongestM: Double?; var quickEquipmentRaw: String?
    var quickEquipment: [String]? {
        get { quickEquipmentRaw.map { $0.isEmpty ? [] : $0.split(separator: "|").map(String.init) } }
        set { quickEquipmentRaw = newValue.map { $0.joined(separator: "|") } }
    }
    var coachNote: String?; var breathingScore: Int?; var kickScore: Int?; var strokeScore: Int?
    var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), workoutId: UUID, mode: String, waterType: String, poolLengthM: Double?, stroke: String?, quickDistanceM: Double?, quickLongestM: Double?, quickEquipment: [String]?, coachNote: String?, breathingScore: Int?, kickScore: Int?, strokeScore: Int?, createdAt: Date, updatedAt: Date) {
        self.id=id; self.workoutId=workoutId; self.mode=mode; self.waterType=waterType; self.poolLengthM=poolLengthM; self.stroke=stroke; self.quickDistanceM=quickDistanceM; self.quickLongestM=quickLongestM; self.quickEquipmentRaw=quickEquipment.map { $0.joined(separator: "|") }; self.coachNote=coachNote; self.breathingScore=breathingScore; self.kickScore=kickScore; self.strokeScore=strokeScore; self.createdAt=createdAt; self.updatedAt=updatedAt
    }
}

@Model final class SwimSetModel {
    @Attribute(.unique) var id: UUID; var workoutId: UUID; var position: Int; var stroke: String; var drill: String
    var equipmentRaw: String?; var equipment: [String]? {
        get { equipmentRaw.map { $0.isEmpty ? [] : $0.split(separator: "|").map(String.init) } }
        set { equipmentRaw = newValue.map { $0.joined(separator: "|") } }
    }; var plannedRepeats: Int; var completedRepeats: Int; var repDistanceM: Double
    var actualDistanceM: Double?; var movingSec: Int?; var restSec: Int?; var longestContinuousM: Double?; var note: String
    var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), workoutId: UUID, position: Int, stroke: String, drill: String, equipment: [String]?, plannedRepeats: Int, completedRepeats: Int, repDistanceM: Double, actualDistanceM: Double?, movingSec: Int?, restSec: Int?, longestContinuousM: Double?, note: String, createdAt: Date, updatedAt: Date) {
        self.id=id; self.workoutId=workoutId; self.position=position; self.stroke=stroke; self.drill=drill; self.equipmentRaw=equipment.map { $0.joined(separator: "|") }; self.plannedRepeats=plannedRepeats; self.completedRepeats=completedRepeats; self.repDistanceM=repDistanceM; self.actualDistanceM=actualDistanceM; self.movingSec=movingSec; self.restSec=restSec; self.longestContinuousM=longestContinuousM; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt
    }
}

@Model final class ExerciseModel {
    @Attribute(.unique) var id: UUID; var name: String; var muscle: String; var equipment: String; var metricMode: String
    var isBuiltin: Bool; var isArchived: Bool; @Attribute(.unique) var seedKey: String?; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID, name: String, muscle: String, equipment: String, metricMode: String, isBuiltin: Bool, isArchived: Bool = false, seedKey: String?, note: String = "", createdAt: Date, updatedAt: Date) {
        self.id=id; self.name=name; self.muscle=muscle; self.equipment=equipment; self.metricMode=metricMode; self.isBuiltin=isBuiltin; self.isArchived=isArchived; self.seedKey=seedKey; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt
    }
}

@Model final class StrengthSetModel {
    @Attribute(.unique) var id: UUID; var workoutId: UUID; var exerciseId: UUID; var exerciseNameSnapshot: String; var metricModeSnapshot: String
    var position: Int; var kind: String; var weightKg: Double?; var reps: Int?; var durationSec: Int?; var distanceM: Double?
    var completed: Bool; var rpe: Int?; var restSec: Int?; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), workoutId: UUID, exerciseId: UUID, exerciseNameSnapshot: String, metricModeSnapshot: String, position: Int, kind: String, weightKg: Double?, reps: Int?, durationSec: Int?, distanceM: Double?, completed: Bool, rpe: Int?, restSec: Int?, note: String, createdAt: Date, updatedAt: Date) {
        self.id=id; self.workoutId=workoutId; self.exerciseId=exerciseId; self.exerciseNameSnapshot=exerciseNameSnapshot; self.metricModeSnapshot=metricModeSnapshot; self.position=position; self.kind=kind; self.weightKg=weightKg; self.reps=reps; self.durationSec=durationSec; self.distanceM=distanceM; self.completed=completed; self.rpe=rpe; self.restSec=restSec; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt
    }
}

@Model final class CardioDetailModel {
    @Attribute(.unique) var id: UUID; @Attribute(.unique) var workoutId: UUID; var subtype: String; var customName: String?; var locationType: String; var distanceM: Double?; var count: Int?; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), workoutId: UUID, subtype: String, customName: String?, locationType: String, distanceM: Double?, count: Int?, createdAt: Date, updatedAt: Date) { self.id=id; self.workoutId=workoutId; self.subtype=subtype; self.customName=customName; self.locationType=locationType; self.distanceM=distanceM; self.count=count; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class BodyMetricModel {
    @Attribute(.unique) var id: UUID; var measuredAt: Date; var zoneID: String; var kind: String; var value: Double; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), measuredAt: Date, zoneID: String, kind: String, value: Double, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.measuredAt=measuredAt; self.zoneID=zoneID; self.kind=kind; self.value=value; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class GoalModel {
    @Attribute(.unique) var id: UUID; var metric: String; var sportType: String?; var period: String; var targetValue: Double; var startDay: String; var endDay: String?; var enabled: Bool; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), metric: String, sportType: String?, period: String, targetValue: Double, startDay: String, endDay: String?, enabled: Bool, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.metric=metric; self.sportType=sportType; self.period=period; self.targetValue=targetValue; self.startDay=startDay; self.endDay=endDay; self.enabled=enabled; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class CoursePackModel {
    @Attribute(.unique) var id: UUID; var name: String; var purchasedCount: Int; var bonusCount: Int; var priorUsed: Int; var purchasedAt: Date; var lessonDurationSec: Int?; var priceFen: Int?; var archived: Bool; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), name: String, purchasedCount: Int, bonusCount: Int, priorUsed: Int, purchasedAt: Date, lessonDurationSec: Int?, priceFen: Int?, archived: Bool, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.name=name; self.purchasedCount=purchasedCount; self.bonusCount=bonusCount; self.priorUsed=priorUsed; self.purchasedAt=purchasedAt; self.lessonDurationSec=lessonDurationSec; self.priceFen=priceFen; self.archived=archived; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class CourseLessonModel {
    @Attribute(.unique) var id: UUID; var packId: UUID; @Attribute(.unique) var workoutId: UUID; var lessonNo: Int; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), packId: UUID, workoutId: UUID, lessonNo: Int, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.packId=packId; self.workoutId=workoutId; self.lessonNo=lessonNo; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class TemplateModel {
    @Attribute(.unique) var id: UUID; var name: String; var type: String; var payloadJSON: Data; var archived: Bool; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), name: String, type: String, payloadJSON: Data, archived: Bool, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.name=name; self.type=type; self.payloadJSON=payloadJSON; self.archived=archived; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class PlanModel {
    @Attribute(.unique) var id: UUID; var title: String; var type: String; var templateId: UUID?; var startDay: String; var endDay: String?; var zoneID: String; var localHour: Int; var localMinute: Int; var weekdaysRaw: String
    var weekdays: [Int] { weekdaysRaw.split(separator: ",").compactMap { Int($0) } }
    var reminderEnabled: Bool; var leadMinutes: Int; var archived: Bool; var note: String; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), title: String, type: String, templateId: UUID?, startDay: String, endDay: String?, zoneID: String, localHour: Int, localMinute: Int, weekdays: [Int], reminderEnabled: Bool, leadMinutes: Int, archived: Bool, note: String, createdAt: Date, updatedAt: Date) { self.id=id; self.title=title; self.type=type; self.templateId=templateId; self.startDay=startDay; self.endDay=endDay; self.zoneID=zoneID; self.localHour=localHour; self.localMinute=localMinute; self.weekdaysRaw=weekdays.map(String.init).joined(separator: ","); self.reminderEnabled=reminderEnabled; self.leadMinutes=leadMinutes; self.archived=archived; self.note=note; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class PlanOccurrenceModel {
    @Attribute(.unique) var id: UUID; var planId: UUID; var localDay: String; var state: String; var workoutId: UUID?; var createdAt: Date; var updatedAt: Date
    init(id: UUID = UUID(), planId: UUID, localDay: String, state: String, workoutId: UUID?, createdAt: Date, updatedAt: Date) { self.id=id; self.planId=planId; self.localDay=localDay; self.state=state; self.workoutId=workoutId; self.createdAt=createdAt; self.updatedAt=updatedAt }
}

@Model final class ActiveTimerModel {
    @Attribute(.unique) var id: UUID; @Attribute(.unique) var workoutId: UUID; var accumulatedSec: Double; var runningSince: Date?; var restEndAt: Date?; var lastSavedAt: Date
    init(id: UUID = UUID(), workoutId: UUID, accumulatedSec: Double, runningSince: Date?, restEndAt: Date?, lastSavedAt: Date) { self.id=id; self.workoutId=workoutId; self.accumulatedSec=accumulatedSec; self.runningSince=runningSince; self.restEndAt=restEndAt; self.lastSavedAt=lastSavedAt }
}

@Model final class SettingsModel {
    @Attribute(.unique) var id: UUID; var appearance: String; var defaultPoolLengthM: Double; var defaultRestSec: Int; var autoRestEnabled: Bool; var backupReminderDays: Int; var lastExportAt: Date?; var schemaVersion: Int
    init(id: UUID, appearance: String = "system", defaultPoolLengthM: Double = 25, defaultRestSec: Int = 90, autoRestEnabled: Bool = true, backupReminderDays: Int = 7, lastExportAt: Date? = nil, schemaVersion: Int = 1) { self.id=id; self.appearance=appearance; self.defaultPoolLengthM=defaultPoolLengthM; self.defaultRestSec=defaultRestSec; self.autoRestEnabled=autoRestEnabled; self.backupReminderDays=backupReminderDays; self.lastExportAt=lastExportAt; self.schemaVersion=schemaVersion }
}

enum MotionLogSchemaV1: VersionedSchema {
    nonisolated(unsafe) static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [WorkoutModel.self, SwimDetailModel.self, SwimSetModel.self, ExerciseModel.self, StrengthSetModel.self, CardioDetailModel.self, BodyMetricModel.self, GoalModel.self, CoursePackModel.self, CourseLessonModel.self, TemplateModel.self, PlanModel.self, PlanOccurrenceModel.self, ActiveTimerModel.self, SettingsModel.self] }
}

enum MotionLogMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [MotionLogSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
