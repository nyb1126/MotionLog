import Foundation
import ZIPFoundation

enum CSVExporter {
    static func export(workouts:[WorkoutDraft],bodyMetrics:[BodyMetricDTO],range:ClosedRange<Date>?=nil)throws->URL {
        let selected=workouts.filter{workout in guard let range else{return workout.status == .completed};return workout.status == .completed && range.contains(workout.startAt)}
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLogCSV-\(UUID().uuidString)",isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}

        try write(rows:workoutRows(selected),header:["id","type","startAt","zoneID","durationSec","movingSec","distanceM","note"],to:root.appendingPathComponent("workouts.csv"))
        try write(rows:swimRows(selected),header:["workoutId","stroke","drill","equipment","completedRepeats","distanceM","movingSec","longestContinuousM"],to:root.appendingPathComponent("swim_sets.csv"))
        try write(rows:strengthRows(selected),header:["workoutId","exerciseName","kind","weightKg","reps","durationSec","completed"],to:root.appendingPathComponent("strength_sets.csv"))
        try write(rows:bodyRows(bodyMetrics),header:["measuredAt","kind","value","unit","note"],to:root.appendingPathComponent("body_metrics.csv"))

        let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyyMMdd-HHmmss"
        let output=FileManager.default.temporaryDirectory.appendingPathComponent("MotionLog-CSV-\(formatter.string(from:Date())).zip")
        if FileManager.default.fileExists(atPath:output.path){try FileManager.default.removeItem(at:output)}
        try FileManager.default.zipItem(at:root,to:output,shouldKeepParent:false,compressionMethod:.deflate)
        return output
    }

    private static func workoutRows(_ workouts:[WorkoutDraft])->[[String]]{workouts.map{workout in
        let distance:Double? = switch workout.type {case .swim:MetricCalculator.swim(draft:workout).distanceM;case .cardio:workout.cardioDistanceM;case .strength:nil}
        return [workout.id.uuidString.lowercased(),workout.type.rawValue,iso(workout.startAt),workout.zoneID,"\(workout.durationSec)",workout.movingSec.map { String($0) } ?? "",distance.map(number) ?? "",workout.note]
    }}
    private static func swimRows(_ workouts:[WorkoutDraft])->[[String]]{workouts.filter{$0.type == .swim}.flatMap{workout in
        if workout.swimMode == .quick{return [[workout.id.uuidString.lowercased(),workout.stroke?.rawValue ?? "","quick",workout.quickEquipment?.map(\.rawValue).joined(separator:"|") ?? "", "1",workout.quickDistanceM.map(number) ?? "",workout.movingSec.map { String($0) } ?? "",workout.quickLongestM.map(number) ?? ""]]}
        return workout.swimSets.map{set in[workout.id.uuidString.lowercased(),set.stroke.rawValue,set.drill.rawValue,set.equipment?.map(\.rawValue).joined(separator:"|") ?? "","\(set.completedRepeats)",number(set.effectiveDistanceM),set.movingSec.map { String($0) } ?? "",set.longestContinuousM.map(number) ?? ""]}
    }}
    private static func strengthRows(_ workouts:[WorkoutDraft])->[[String]]{workouts.filter{$0.type == .strength}.flatMap{workout in workout.strengthSets.map{set in[workout.id.uuidString.lowercased(),set.exerciseName,set.kind.rawValue,set.weightKg.map(number) ?? "",set.reps.map { String($0) } ?? "",set.durationSec.map { String($0) } ?? "",set.completed ? "true":"false"]}}}
    private static func bodyRows(_ items:[BodyMetricDTO])->[[String]]{items.map{item in[iso(item.measuredAt),item.kind.rawValue,number(item.value),bodyUnit(item.kind),item.note]}}

    private static func write(rows:[[String]],header:[String],to url:URL)throws{
        let lines=([header]+rows).map{$0.map(escapedField).joined(separator:",")}.joined(separator:"\r\n")+"\r\n"
        var data=Data([0xEF,0xBB,0xBF]);data.append(lines.data(using:.utf8)!);try data.write(to:url,options:.atomic)
    }
    static func escapedField(_ raw:String)->String{
        let protected:String
        if let first=raw.first,["=","+","-","@","\t","\r"].contains(String(first)){protected="'"+raw}else{protected=raw}
        return "\""+protected.replacingOccurrences(of:"\"",with:"\"\"")+"\""
    }
    private static func iso(_ date:Date)->String{ISO8601DateFormatter().string(from:date)}
    private static func number(_ value:Double)->String{String(format:"%.12g",value)}
    private static func bodyUnit(_ kind:BodyMetricKind)->String{switch kind{case .weight:"kg";case .bodyFat:"%";case .chest,.waist,.hip:"cm"}}
}
