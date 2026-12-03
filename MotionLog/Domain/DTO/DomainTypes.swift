import Foundation

enum SportType: String, Codable, CaseIterable, Identifiable, Sendable {
    case swim
    case strength
    case cardio

    var id: String { rawValue }
    var title: String {
        switch self {
        case .swim: "游泳"
        case .strength: "力量"
        case .cardio: "有氧及其他"
        }
    }
    var symbol: String {
        switch self {
        case .swim: "figure.pool.swim"
        case .strength: "dumbbell.fill"
        case .cardio: "figure.run"
        }
    }
}

enum WorkoutStatus: String, Codable, CaseIterable, Sendable {
    case draft, active, paused, review, completed
}

enum WorkoutSource: String, Codable, Sendable {
    case manual, timer
}

enum SwimMode: String, Codable, CaseIterable, Sendable { case quick, sets }
enum WaterType: String, Codable, CaseIterable, Sendable { case pool, openWater }
enum SwimStroke: String, Codable, CaseIterable, Sendable { case freestyle, breaststroke, backstroke, butterfly, mixed, other }
enum SwimDrill: String, Codable, CaseIterable, Sendable { case full, kick, singleArm, pull, technique, other }
enum SwimEquipment: String, Codable, CaseIterable, Sendable { case board, backFloat, fins, pullBuoy, snorkel, other }
enum StrengthMetricMode: String, Codable, CaseIterable, Sendable { case weighted, bodyweight, timed, distance }
enum StrengthSetKind: String, Codable, CaseIterable, Sendable { case warmup, work, drop, failure }
enum CardioSubtype: String, Codable, CaseIterable, Sendable { case run, walk, cycle, rope, yoga, stretch, ball, other }
enum LocationType: String, Codable, CaseIterable, Sendable { case indoor, outdoor, unknown }
enum BodyMetricKind: String, Codable, CaseIterable, Sendable { case weight, bodyFat, chest, waist, hip }
enum GoalMetric: String, Codable, CaseIterable, Sendable { case sessions, duration, swimDistance }
enum GoalPeriod: String, Codable, CaseIterable, Sendable { case week, month }

struct SwimSetDraft: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var stroke: SwimStroke = .freestyle
    var drill: SwimDrill = .full
    var equipment: [SwimEquipment]? = nil
    var plannedRepeats = 1
    var completedRepeats = 1
    var repDistanceM = 25.0
    var actualDistanceM: Double?
    var movingSec: Int?
    var restSec: Int?
    var longestContinuousM: Double?
    var note = ""

    var effectiveDistanceM: Double {
        actualDistanceM ?? Double(completedRepeats) * repDistanceM
    }
}

struct StrengthSetDraft: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var exerciseId: UUID
    var exerciseName: String
    var metricMode: StrengthMetricMode
    var kind: StrengthSetKind = .work
    var weightKg: Double?
    var reps: Int?
    var durationSec: Int?
    var distanceM: Double?
    var completed = true
    var rpe: Int?
    var restSec: Int?
    var note = ""
}

struct WorkoutDraft: Identifiable, Codable, Sendable {
    var id = UUID()
    var type: SportType
    var status: WorkoutStatus = .draft
    var startAt = Date()
    var endAt: Date?
    var zoneID = TimeZone.current.identifier
    var durationSec = 0
    var movingSec: Int?
    var venue = ""
    var note = ""
    var rpe: Int?
    var avgHeartRate: Int?
    var energyKcal: Double?
    var source: WorkoutSource = .manual
    var title = ""

    var swimMode: SwimMode = .quick
    var waterType: WaterType = .pool
    var poolLengthM: Double? = 25
    var stroke: SwimStroke?
    var quickDistanceM: Double?
    var quickLongestM: Double?
    var quickEquipment: [SwimEquipment]? = nil
    var coachNote = ""
    var breathingScore: Int?
    var kickScore: Int?
    var strokeScore: Int?
    var swimSets: [SwimSetDraft] = []

    var cardioSubtype: CardioSubtype = .run
    var cardioCustomName = ""
    var locationType: LocationType = .unknown
    var cardioDistanceM: Double?
    var cardioCount: Int?

    var strengthSets: [StrengthSetDraft] = []
}

struct WorkoutSummary: Identifiable, Hashable, Sendable {
    let id: UUID
    let type: SportType
    let status: WorkoutStatus
    let startAt: Date
    let durationSec: Int
    let title: String
    let venue: String?
    let note: String
    let distanceM: Double?
    let setCount: Int
}

struct ActiveSessionSnapshot: Identifiable, Sendable {
    let id: UUID
    let workoutId: UUID
    let type: SportType
    let status: WorkoutStatus
    let accumulatedSec: Double
    let runningSince: Date?
    let restEndAt: Date?

    func elapsed(at date: Date) -> Int {
        let running = runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0
        return max(0, Int((accumulatedSec + running).rounded(.down)))
    }

    func hasClockRollback(at date: Date) -> Bool {
        guard let runningSince else { return false }
        return date < runningSince
    }

    func restRemaining(at date:Date) -> Int {
        guard let restEndAt else{return 0}
        return max(0,Int(restEndAt.timeIntervalSince(date).rounded(.up)))
    }
}

struct ExerciseDTO: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let muscle: String
    let equipment: String
    let metricMode: StrengthMetricMode
    let isBuiltin: Bool
    let isArchived: Bool
}

struct StrengthPerformanceDTO: Hashable, Sendable {
    let performedAt: Date
    let weightKg: Double?
    let reps: Int?
    let durationSec: Int?
    let distanceM: Double?
}

struct BodyMetricDTO: Identifiable, Hashable, Sendable {
    let id:UUID; let measuredAt:Date; let zoneID:String; let kind:BodyMetricKind; let value:Double; let note:String
}

struct GoalDTO:Identifiable,Hashable,Sendable {
    let id:UUID; let metric:GoalMetric; let sportType:SportType?; let period:GoalPeriod; let targetValue:Double; let startDay:String; let endDay:String?; let enabled:Bool; let note:String
}

struct CoursePackDTO:Identifiable,Hashable,Sendable {
    let id:UUID; let name:String; let purchasedCount:Int; let bonusCount:Int; let priorUsed:Int; let linkedUsed:Int; let purchasedAt:Date; let priceFen:Int?; let archived:Bool; let note:String
    var total:Int { purchasedCount + bonusCount }
    var used:Int { priorUsed + linkedUsed }
    var remaining:Int { total - used }
}

struct CourseLessonDTO:Identifiable,Hashable,Sendable { let id:UUID;let packId:UUID;let workoutId:UUID;let lessonNo:Int;let note:String }

struct PlanDTO:Identifiable,Hashable,Sendable {
    let id:UUID; let title:String; let type:SportType; let startDay:String; let endDay:String?; let zoneID:String; let localHour:Int; let localMinute:Int; let weekdays:[Int]; let reminderEnabled:Bool; let leadMinutes:Int; let archived:Bool; let note:String
}
struct PlanOccurrenceDTO:Identifiable,Hashable,Sendable {let id:UUID;let planId:UUID;let localDay:String;let state:String;let workoutId:UUID?}
struct PendingPlanOccurrence:Identifiable,Hashable,Sendable {var id:String{"\(planId.uuidString)-\(localDay)"};let planId:UUID;let planTitle:String;let type:SportType;let localDay:String;let localHour:Int;let localMinute:Int}
struct PlanWorkoutCandidate:Identifiable,Hashable,Sendable {let id:UUID;let title:String;let startAt:Date}

struct WorkoutTemplateDTO: Identifiable, Sendable {
    let id: UUID
    let name: String
    let type: SportType
    let archived: Bool
    let note: String
}

struct WorkoutTemplatePayload: Codable, Equatable, Sendable {
    struct SwimDetail: Codable, Equatable, Sendable {
        let mode: SwimMode
        let waterType: WaterType
        let poolLengthM: Double?
        let stroke: SwimStroke?
        let equipment: [SwimEquipment]?
    }

    struct SwimSet: Codable, Equatable, Sendable {
        let stroke: SwimStroke
        let drill: SwimDrill
        let equipment: [SwimEquipment]?
        let plannedRepeats: Int
        let repDistanceM: Double
        let restSec: Int?
        let note: String
    }

    struct StrengthSet: Codable, Equatable, Sendable {
        let exerciseId: UUID
        let exerciseName: String
        let metricMode: StrengthMetricMode
        let kind: StrengthSetKind
        let weightKg: Double?
        let reps: Int?
        let durationSec: Int?
        let distanceM: Double?
        let restSec: Int?
        let note: String
    }

    struct CardioDetail: Codable, Equatable, Sendable {
        let subtype: CardioSubtype
        let customName: String
        let locationType: LocationType
    }

    let version: Int
    let swimDetail: SwimDetail?
    let swimSets: [SwimSet]
    let strengthSets: [StrengthSet]
    let cardioDetail: CardioDetail?
}

struct AppSettingsDTO:Equatable,Sendable {
    var appearance:String; var defaultPoolLengthM:Double; var defaultRestSec:Int; var autoRestEnabled:Bool; var backupReminderDays:Int; var lastExportAt:Date?
}

struct ValidationIssue: Identifiable, Equatable, Sendable {
    let id = UUID()
    let field: String
    let code: String
    let message: String
}

enum AppError: LocalizedError, Equatable {
    case validation([ValidationIssue])
    case duplicate
    case storage(String)
    case unsupportedVersion
    case corruptBackup(String)
    case passwordRequired
    case wrongPassword
    case cancelled
    case permission

    var errorDescription: String? {
        switch self {
        case .validation(let issues): issues.first?.message ?? "输入内容不符合要求"
        case .duplicate: "记录已经保存，请勿重复提交"
        case .storage: "数据保存失败，请保留当前输入后重试"
        case .unsupportedVersion: "备份版本过新，请升级 MotionLog 后重试"
        case .corruptBackup: "备份文件损坏或格式不正确"
        case .passwordRequired: "此备份需要密码"
        case .wrongPassword: "密码错误或文件已损坏"
        case .cancelled: "操作已取消"
        case .permission: "没有所需权限"
        }
    }
}

protocol Clock: Sendable { func now() -> Date }
struct SystemClock: Clock { func now() -> Date { Date() } }
struct FixedClock: Clock {
    let date: Date
    func now() -> Date { date }
}
