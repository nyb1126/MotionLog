import Foundation
import SwiftData

struct ExerciseSeedItem: Sendable {
    let id: UUID; let key: String; let name: String; let muscle: String; let equipment: String; let mode: StrengthMetricMode
}

enum ExerciseSeed {
    static let items: [ExerciseSeedItem] = [
        item(1,"barbell_bench","杠铃卧推","胸部","杠铃",.weighted), item(2,"dumbbell_bench","哑铃卧推","胸部","哑铃",.weighted), item(3,"incline_bench","上斜卧推","胸部","杠铃",.weighted), item(4,"pushup","俯卧撑","胸部","自重",.bodyweight), item(5,"chest_fly","夹胸","胸部","器械",.weighted),
        item(6,"barbell_squat","杠铃深蹲","腿部","杠铃",.weighted), item(7,"leg_press","腿举","腿部","器械",.weighted), item(8,"lunge","弓步蹲","腿部","哑铃",.weighted), item(9,"leg_extension","腿屈伸","腿部","器械",.weighted), item(10,"leg_curl","腿弯举","腿部","器械",.weighted), item(11,"calf_raise","提踵","腿部","器械",.weighted),
        item(12,"deadlift","硬拉","后链","杠铃",.weighted), item(13,"romanian_deadlift","罗马尼亚硬拉","后链","杠铃",.weighted), item(14,"glute_bridge","臀桥","臀部","自重",.bodyweight), item(15,"hip_thrust","臀推","臀部","杠铃",.weighted), item(16,"pullup","引体向上","背部","自重",.bodyweight), item(17,"lat_pulldown","高位下拉","背部","器械",.weighted), item(18,"seated_row","坐姿划船","背部","器械",.weighted), item(19,"barbell_row","杠铃划船","背部","杠铃",.weighted), item(20,"one_arm_row","单臂哑铃划船","背部","哑铃",.weighted),
        item(21,"shoulder_press","肩推","肩部","哑铃",.weighted), item(22,"lateral_raise","侧平举","肩部","哑铃",.weighted), item(23,"face_pull","面拉","肩部","绳索",.weighted), item(24,"reverse_fly","反向飞鸟","肩部","哑铃",.weighted), item(25,"curl","弯举","肱二头肌","杠铃",.weighted), item(26,"hammer_curl","锤式弯举","肱二头肌","哑铃",.weighted), item(27,"triceps_pushdown","三头下压","肱三头肌","绳索",.weighted), item(28,"dip","臂屈伸","肱三头肌","自重",.bodyweight), item(29,"crunch","卷腹","核心","自重",.bodyweight), item(30,"plank","平板支撑","核心","自重",.timed), item(31,"farmers_walk","农夫行走","全身","哑铃",.distance)
    ]

    private static func item(_ number: Int, _ key: String, _ name: String, _ muscle: String, _ equipment: String, _ mode: StrengthMetricMode) -> ExerciseSeedItem {
        let suffix = String(format: "%012d", number)
        return ExerciseSeedItem(id: UUID(uuidString: "10000000-0000-0000-0000-\(suffix)")!, key: key, name: name, muscle: muscle, equipment: equipment, mode: mode)
    }

    @MainActor static func apply(to context: ModelContext, now: Date = Date()) throws {
        let existing = try context.fetch(FetchDescriptor<ExerciseModel>())
        let keys = Set(existing.compactMap(\.seedKey))
        for seed in items where !keys.contains(seed.key) {
            context.insert(ExerciseModel(id: seed.id, name: seed.name, muscle: seed.muscle, equipment: seed.equipment, metricMode: seed.mode.rawValue, isBuiltin: true, seedKey: seed.key, createdAt: now, updatedAt: now))
        }
        let settingsID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let settings = try context.fetch(FetchDescriptor<SettingsModel>())
        if !settings.contains(where: { $0.id == settingsID }) { context.insert(SettingsModel(id: settingsID)) }
        try context.save()
    }
}
