import CommonCrypto
import CryptoKit
import Foundation
import Security
import SwiftData
import ZIPFoundation

struct BackupManifest: Codable, Equatable, Sendable {
    let format:String
    let schemaVersion:Int
    let appVersion:String
    let exportedAt:Date
    let payloadSHA256:String
    let counts:[String:Int]
}

struct BackupPayload: Codable, Equatable, Sendable {
    struct Workout:Codable,Equatable,Sendable {let id:UUID;let type:String;let status:String;let startAt:Date;let endAt:Date?;let zoneID:String;let durationSec:Int;let movingSec:Int?;let venue:String?;let note:String;let rpe:Int?;let avgHeartRate:Int?;let energyKcal:Double?;let source:String;let title:String?;let createdAt:Date;let updatedAt:Date}
    struct SwimDetail:Codable,Equatable,Sendable {let id:UUID;let workoutId:UUID;let mode:String;let waterType:String;let poolLengthM:Double?;let stroke:String?;let quickDistanceM:Double?;let quickLongestM:Double?;let quickEquipment:[String]?;let coachNote:String?;let breathingScore:Int?;let kickScore:Int?;let strokeScore:Int?;let createdAt:Date;let updatedAt:Date}
    struct SwimSet:Codable,Equatable,Sendable {let id:UUID;let workoutId:UUID;let position:Int;let stroke:String;let drill:String;let equipment:[String]?;let plannedRepeats:Int;let completedRepeats:Int;let repDistanceM:Double;let actualDistanceM:Double?;let movingSec:Int?;let restSec:Int?;let longestContinuousM:Double?;let note:String;let createdAt:Date;let updatedAt:Date}
    struct Exercise:Codable,Equatable,Sendable {let id:UUID;let name:String;let muscle:String;let equipment:String;let metricMode:String;let isBuiltin:Bool;let isArchived:Bool;let seedKey:String?;let note:String;let createdAt:Date;let updatedAt:Date}
    struct StrengthSet:Codable,Equatable,Sendable {let id:UUID;let workoutId:UUID;let exerciseId:UUID;let exerciseNameSnapshot:String;let metricModeSnapshot:String;let position:Int;let kind:String;let weightKg:Double?;let reps:Int?;let durationSec:Int?;let distanceM:Double?;let completed:Bool;let rpe:Int?;let restSec:Int?;let note:String;let createdAt:Date;let updatedAt:Date}
    struct CardioDetail:Codable,Equatable,Sendable {let id:UUID;let workoutId:UUID;let subtype:String;let customName:String?;let locationType:String;let distanceM:Double?;let count:Int?;let createdAt:Date;let updatedAt:Date}
    struct BodyMetric:Codable,Equatable,Sendable {let id:UUID;let measuredAt:Date;let zoneID:String;let kind:String;let value:Double;let note:String;let createdAt:Date;let updatedAt:Date}
    struct Goal:Codable,Equatable,Sendable {let id:UUID;let metric:String;let sportType:String?;let period:String;let targetValue:Double;let startDay:String;let endDay:String?;let enabled:Bool;let note:String;let createdAt:Date;let updatedAt:Date}
    struct CoursePack:Codable,Equatable,Sendable {let id:UUID;let name:String;let purchasedCount:Int;let bonusCount:Int;let priorUsed:Int;let purchasedAt:Date;let lessonDurationSec:Int?;let priceFen:Int?;let archived:Bool;let note:String;let createdAt:Date;let updatedAt:Date}
    struct CourseLesson:Codable,Equatable,Sendable {let id:UUID;let packId:UUID;let workoutId:UUID;let lessonNo:Int;let note:String;let createdAt:Date;let updatedAt:Date}
    struct Template:Codable,Equatable,Sendable {let id:UUID;let name:String;let type:String;let payload:WorkoutTemplatePayload;let archived:Bool;let note:String;let createdAt:Date;let updatedAt:Date}
    struct Plan:Codable,Equatable,Sendable {let id:UUID;let title:String;let type:String;let templateId:UUID?;let startDay:String;let endDay:String?;let zoneID:String;let localHour:Int;let localMinute:Int;let weekdays:[Int];let reminderEnabled:Bool;let leadMinutes:Int;let archived:Bool;let note:String;let createdAt:Date;let updatedAt:Date}
    struct PlanOccurrence:Codable,Equatable,Sendable {let id:UUID;let planId:UUID;let localDay:String;let state:String;let workoutId:UUID?;let createdAt:Date;let updatedAt:Date}
    struct Settings:Codable,Equatable,Sendable {let id:UUID;let appearance:String;let defaultPoolLengthM:Double;let defaultRestSec:Int;let autoRestEnabled:Bool;let backupReminderDays:Int;let lastExportAt:Date?;let schemaVersion:Int}

    let workouts:[Workout];let swimDetails:[SwimDetail];let swimSets:[SwimSet];let exercises:[Exercise];let strengthSets:[StrengthSet];let cardioDetails:[CardioDetail];let bodyMetrics:[BodyMetric];let goals:[Goal];let coursePacks:[CoursePack];let courseLessons:[CourseLesson];let templates:[Template];let plans:[Plan];let planOccurrences:[PlanOccurrence];let settings:Settings

    var counts:[String:Int]{["workouts":workouts.count,"swimDetails":swimDetails.count,"swimSets":swimSets.count,"exercises":exercises.count,"strengthSets":strengthSets.count,"cardioDetails":cardioDetails.count,"bodyMetrics":bodyMetrics.count,"goals":goals.count,"coursePacks":coursePacks.count,"courseLessons":courseLessons.count,"templates":templates.count,"plans":plans.count,"planOccurrences":planOccurrences.count]}
}

enum BackupService {
    private static let magic=Data("MLOGENC1".utf8)
    private static let maxArchiveBytes=100*1024*1024
    private static let maxExpandedBytes=200*1024*1024
    private static let settingsID=UUID(uuidString:"00000000-0000-0000-0000-000000000001")!

    @MainActor static func export(container:ModelContainer,password:String?=nil,now:Date=Date())throws->URL {
        if let password, password.count < 8{throw AppError.validation([.init(field:"password",code:"length",message:"备份密码至少 8 个字符")])}
        let payload=try snapshot(container:container)
        let encoder=JSONEncoder();encoder.dateEncodingStrategy = .iso8601;encoder.outputFormatting=[.sortedKeys]
        let payloadData=try encoder.encode(payload)
        let manifest=BackupManifest(format:"motionlog.backup",schemaVersion:1,appVersion:"1.0.0",exportedAt:now,payloadSHA256:sha256(payloadData),counts:payload.counts)
        let manifestData=try encoder.encode(manifest)
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLogBackup-\(UUID().uuidString)",isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        try manifestData.write(to:root.appendingPathComponent("manifest.json"),options:.atomic)
        try payloadData.write(to:root.appendingPathComponent("data.json"),options:.atomic)
        let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyyMMdd-HHmmss"
        let output=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLog-\(formatter.string(from:now)).motionlog")
        if FileManager.default.fileExists(atPath:output.path){try FileManager.default.removeItem(at:output)}
        let zip=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLog-\(UUID().uuidString).zip")
        defer{try? FileManager.default.removeItem(at:zip)}
        try FileManager.default.zipItem(at:root,to:zip,shouldKeepParent:false,compressionMethod:.deflate)
        let plain=try Data(contentsOf:zip,options:.mappedIfSafe)
        let final=try password.map{try encrypt(plain,password:$0)} ?? plain
        try final.write(to:output,options:.atomic)
        return output
    }

    static func decode(url:URL,password:String?=nil)throws->(BackupManifest,BackupPayload) {
        let raw=try Data(contentsOf:url,options:.mappedIfSafe)
        guard raw.count <= maxArchiveBytes else{throw AppError.corruptBackup("文件超过 100MB")}
        let zipData:Data
        if raw.starts(with:magic){guard let password else{throw AppError.corruptBackup("需要备份密码")};zipData=try decrypt(raw,password:password)}else{zipData=raw}
        let zip=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLogDecode-\(UUID().uuidString).zip")
        try zipData.write(to:zip,options:.atomic);defer{try? FileManager.default.removeItem(at:zip)}
        let archive:Archive
        do{archive=try Archive(url:zip,accessMode:.read)}catch{throw AppError.corruptBackup("不是有效 ZIP")}
        let entries=Array(archive)
        guard entries.count == 2,Set(entries.map(\.path)) == Set(["manifest.json","data.json"]),entries.allSatisfy({$0.type == .file}),entries.reduce(0,{$0+Int($1.uncompressedSize)}) <= maxExpandedBytes else{throw AppError.corruptBackup("备份条目或解压大小无效")}
        func data(_ name:String)throws->Data{guard let entry=archive[name]else{throw AppError.corruptBackup("缺少 \(name)")};var result=Data();_ = try archive.extract(entry){result.append($0)};return result}
        let manifestData=try data("manifest.json"),payloadData=try data("data.json")
        let decoder=JSONDecoder();decoder.dateDecodingStrategy = .iso8601
        let manifest:BackupManifest,payload:BackupPayload
        do{manifest=try decoder.decode(BackupManifest.self,from:manifestData);payload=try decoder.decode(BackupPayload.self,from:payloadData)}catch{throw AppError.corruptBackup("JSON 无法解析")}
        guard manifest.format == "motionlog.backup",manifest.schemaVersion == 1,manifest.payloadSHA256 == sha256(payloadData),manifest.counts == payload.counts else{throw AppError.corruptBackup("格式、哈希或数量不匹配")}
        try validate(payload)
        return (manifest,payload)
    }

    @MainActor private static func snapshot(container:ModelContainer)throws->BackupPayload {
        let c=ModelContext(container)
        let templates=try c.fetch(FetchDescriptor<TemplateModel>()).map{model->BackupPayload.Template in
            guard let payload=try? JSONDecoder().decode(WorkoutTemplatePayload.self,from:model.payloadJSON)else{throw AppError.corruptBackup("模板无法编码")}
            return .init(id:model.id,name:model.name,type:model.type,payload:payload,archived:model.archived,note:model.note,createdAt:model.createdAt,updatedAt:model.updatedAt)
        }
        let settings=try c.fetch(FetchDescriptor<SettingsModel>()).first ?? SettingsModel(id:settingsID)
        return BackupPayload(
            workouts:try c.fetch(FetchDescriptor<WorkoutModel>()).map{.init(id:$0.id,type:$0.type,status:$0.status,startAt:$0.startAt,endAt:$0.endAt,zoneID:$0.zoneID,durationSec:$0.durationSec,movingSec:$0.movingSec,venue:$0.venue,note:$0.note,rpe:$0.rpe,avgHeartRate:$0.avgHeartRate,energyKcal:$0.energyKcal,source:$0.source,title:$0.title,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            swimDetails:try c.fetch(FetchDescriptor<SwimDetailModel>()).map{.init(id:$0.id,workoutId:$0.workoutId,mode:$0.mode,waterType:$0.waterType,poolLengthM:$0.poolLengthM,stroke:$0.stroke,quickDistanceM:$0.quickDistanceM,quickLongestM:$0.quickLongestM,quickEquipment:$0.quickEquipment,coachNote:$0.coachNote,breathingScore:$0.breathingScore,kickScore:$0.kickScore,strokeScore:$0.strokeScore,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            swimSets:try c.fetch(FetchDescriptor<SwimSetModel>()).map{.init(id:$0.id,workoutId:$0.workoutId,position:$0.position,stroke:$0.stroke,drill:$0.drill,equipment:$0.equipment,plannedRepeats:$0.plannedRepeats,completedRepeats:$0.completedRepeats,repDistanceM:$0.repDistanceM,actualDistanceM:$0.actualDistanceM,movingSec:$0.movingSec,restSec:$0.restSec,longestContinuousM:$0.longestContinuousM,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            exercises:try c.fetch(FetchDescriptor<ExerciseModel>()).map{.init(id:$0.id,name:$0.name,muscle:$0.muscle,equipment:$0.equipment,metricMode:$0.metricMode,isBuiltin:$0.isBuiltin,isArchived:$0.isArchived,seedKey:$0.seedKey,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            strengthSets:try c.fetch(FetchDescriptor<StrengthSetModel>()).map{.init(id:$0.id,workoutId:$0.workoutId,exerciseId:$0.exerciseId,exerciseNameSnapshot:$0.exerciseNameSnapshot,metricModeSnapshot:$0.metricModeSnapshot,position:$0.position,kind:$0.kind,weightKg:$0.weightKg,reps:$0.reps,durationSec:$0.durationSec,distanceM:$0.distanceM,completed:$0.completed,rpe:$0.rpe,restSec:$0.restSec,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            cardioDetails:try c.fetch(FetchDescriptor<CardioDetailModel>()).map{.init(id:$0.id,workoutId:$0.workoutId,subtype:$0.subtype,customName:$0.customName,locationType:$0.locationType,distanceM:$0.distanceM,count:$0.count,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            bodyMetrics:try c.fetch(FetchDescriptor<BodyMetricModel>()).map{.init(id:$0.id,measuredAt:$0.measuredAt,zoneID:$0.zoneID,kind:$0.kind,value:$0.value,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            goals:try c.fetch(FetchDescriptor<GoalModel>()).map{.init(id:$0.id,metric:$0.metric,sportType:$0.sportType,period:$0.period,targetValue:$0.targetValue,startDay:$0.startDay,endDay:$0.endDay,enabled:$0.enabled,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            coursePacks:try c.fetch(FetchDescriptor<CoursePackModel>()).map{.init(id:$0.id,name:$0.name,purchasedCount:$0.purchasedCount,bonusCount:$0.bonusCount,priorUsed:$0.priorUsed,purchasedAt:$0.purchasedAt,lessonDurationSec:$0.lessonDurationSec,priceFen:$0.priceFen,archived:$0.archived,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            courseLessons:try c.fetch(FetchDescriptor<CourseLessonModel>()).map{.init(id:$0.id,packId:$0.packId,workoutId:$0.workoutId,lessonNo:$0.lessonNo,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},templates:templates,
            plans:try c.fetch(FetchDescriptor<PlanModel>()).map{.init(id:$0.id,title:$0.title,type:$0.type,templateId:$0.templateId,startDay:$0.startDay,endDay:$0.endDay,zoneID:$0.zoneID,localHour:$0.localHour,localMinute:$0.localMinute,weekdays:$0.weekdays,reminderEnabled:$0.reminderEnabled,leadMinutes:$0.leadMinutes,archived:$0.archived,note:$0.note,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            planOccurrences:try c.fetch(FetchDescriptor<PlanOccurrenceModel>()).map{.init(id:$0.id,planId:$0.planId,localDay:$0.localDay,state:$0.state,workoutId:$0.workoutId,createdAt:$0.createdAt,updatedAt:$0.updatedAt)},
            settings:.init(id:settings.id,appearance:settings.appearance,defaultPoolLengthM:settings.defaultPoolLengthM,defaultRestSec:settings.defaultRestSec,autoRestEnabled:settings.autoRestEnabled,backupReminderDays:settings.backupReminderDays,lastExportAt:settings.lastExportAt,schemaVersion:settings.schemaVersion))
    }

    private static func validate(_ p:BackupPayload)throws {
        func unique<T>(_ values:[T],_ id:(T)->UUID)throws{if Set(values.map(id)).count != values.count{throw AppError.corruptBackup("存在重复 UUID")}}
        try unique(p.workouts,\.id);try unique(p.swimDetails,\.id);try unique(p.swimSets,\.id);try unique(p.exercises,\.id);try unique(p.strengthSets,\.id);try unique(p.cardioDetails,\.id);try unique(p.bodyMetrics,\.id);try unique(p.goals,\.id);try unique(p.coursePacks,\.id);try unique(p.courseLessons,\.id);try unique(p.templates,\.id);try unique(p.plans,\.id);try unique(p.planOccurrences,\.id)
        guard p.counts.values.allSatisfy({$0 <= 100_000}),p.workouts.count <= 10_000 else{throw AppError.corruptBackup("记录数量超过限制")}
        let workouts=Set(p.workouts.map(\.id)),exercises=Set(p.exercises.map(\.id)),packs=Set(p.coursePacks.map(\.id)),plans=Set(p.plans.map(\.id))
        guard p.swimDetails.allSatisfy({workouts.contains($0.workoutId)}),p.swimSets.allSatisfy({workouts.contains($0.workoutId)}),p.strengthSets.allSatisfy({workouts.contains($0.workoutId)&&exercises.contains($0.exerciseId)}),p.cardioDetails.allSatisfy({workouts.contains($0.workoutId)}),p.courseLessons.allSatisfy({packs.contains($0.packId)&&workouts.contains($0.workoutId)}),p.planOccurrences.allSatisfy({plans.contains($0.planId)&&($0.workoutId == nil || workouts.contains($0.workoutId!))}) else{throw AppError.corruptBackup("存在无效引用")}
    }

    private static func sha256(_ data:Data)->String{SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()}
    private static func encrypt(_ plain:Data,password:String)throws->Data {
        let salt=try random(16),nonceData=try random(12),key=try deriveKey(password:password,salt:salt)
        let nonce=try AES.GCM.Nonce(data:nonceData),aad=magic+salt+nonceData,sealed=try AES.GCM.seal(plain,using:key,nonce:nonce,authenticating:aad)
        return magic+salt+nonceData+sealed.ciphertext+sealed.tag
    }
    private static func decrypt(_ raw:Data,password:String)throws->Data {
        guard raw.count >= 52 else{throw AppError.corruptBackup("加密文件过短")}
        let salt=raw.subdata(in:8..<24),nonceData=raw.subdata(in:24..<36),tag=raw.suffix(16),ciphertext=raw.subdata(in:36..<(raw.count-16))
        do{let key=try deriveKey(password:password,salt:salt);let box=try AES.GCM.SealedBox(nonce:AES.GCM.Nonce(data:nonceData),ciphertext:ciphertext,tag:tag);return try AES.GCM.open(box,using:key,authenticating:magic+salt+nonceData)}catch{throw AppError.corruptBackup("密码错误或文件损坏")}
    }
    private static func deriveKey(password:String,salt:Data)throws->SymmetricKey {
        var key=Data(count:32);let passwordBytes=Array(password.utf8)
        let status=key.withUnsafeMutableBytes{keyPtr in salt.withUnsafeBytes{saltPtr in passwordBytes.withUnsafeBytes{passwordPtr in CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),passwordPtr.bindMemory(to:Int8.self).baseAddress,passwordBytes.count,saltPtr.bindMemory(to:UInt8.self).baseAddress,salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600_000,keyPtr.bindMemory(to:UInt8.self).baseAddress,32)}}}
        guard status == kCCSuccess else{throw AppError.corruptBackup("无法派生加密密钥")};return SymmetricKey(data:key)
    }
    private static func random(_ count:Int)throws->Data{var data=Data(count:count);let status=data.withUnsafeMutableBytes{SecRandomCopyBytes(kSecRandomDefault,count,$0.baseAddress!)};guard status == errSecSuccess else{throw AppError.corruptBackup("无法生成安全随机数")};return data}
}
