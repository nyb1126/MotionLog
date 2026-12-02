# 03 数据模型与字段合同
## 约定
SwiftData SchemaV1；实体使用 @Model，UUID 主键 @Attribute(.unique)，备份 DTO 使用相同字段名（camelCase）。Date 持久化绝对时间，备份 UTC ISO8601（支持毫秒）；训练日以保存的 zoneID (IANA) 转换开始时间确定，不随设备时区漂移。Int 为 64 位平台整数；Double 必须有限；单位 m/s/kg/cm/%/kcal/bpm；金额 Int 分（CNY）。? 表示 nullable，未标记均必填；数组默认空；每实体含 id:UUID, createdAt:Date, updatedAt:Date，除 singleton 设置外。文中字段与枚举采用字符串原始值；未知枚举拒绝导入，不静默转换。所有关系在持久化层可用 SwiftData relationship，但 DTO 只使用 UUID 外键；唯一/引用/组合约束由 Repository 预检及保存后测试保证，iOS17 不依赖更新版本的复合唯一 API。

## 核心实体（字段、类型、约束）
| 实体 | 额外字段 |
|---|---|
| Workout | type:String(swim/strength/cardio)；status:String(draft/active/paused/review/completed)；startAt:Date；endAt:Date?；zoneID:String；durationSec:Int；movingSec:Int?；venue:String?；note:String；rpe:Int?；avgHeartRate:Int?；energyKcal:Double?；source:String(manual/timer)；title:String? |
| SwimDetail | workoutId:UUID（唯一）；mode:String(quick/sets)；waterType:String(pool/openWater)；poolLengthM:Double?；stroke:String?；quickDistanceM:Double?；quickLongestM:Double?；quickEquipment:[String]?（nil 未知，[] 无）；coachNote:String?；breathingScore:Int?；kickScore:Int?；strokeScore:Int? |
| SwimSet | workoutId:UUID；position:Int；stroke:String(freestyle/breaststroke/backstroke/butterfly/mixed/other)；drill:String(full/kick/singleArm/pull/technique/other)；equipment:[String]?；plannedRepeats:Int；completedRepeats:Int；repDistanceM:Double；actualDistanceM:Double?；movingSec:Int?；restSec:Int?；longestContinuousM:Double?；note:String |
| Exercise | name:String；muscle:String；equipment:String；metricMode:String(weighted/bodyweight/timed/distance)；isBuiltin:Bool；isArchived:Bool；seedKey:String?（内置唯一固定）；note:String |
| StrengthSet | workoutId:UUID；exerciseId:UUID；exerciseNameSnapshot:String；metricModeSnapshot:String；position:Int；kind:String(warmup/work/drop/failure)；weightKg:Double?；reps:Int?；durationSec:Int?；distanceM:Double?；completed:Bool；rpe:Int?；restSec:Int?；note:String |
| CardioDetail | workoutId:UUID（唯一）；subtype:String(run/walk/cycle/rope/yoga/stretch/ball/other)；customName:String?；locationType:String(indoor/outdoor/unknown)；distanceM:Double?；count:Int? |
| BodyMetric | measuredAt:Date；zoneID:String；kind:String(weight/bodyFat/chest/waist/hip)；value:Double；note:String；同日可多条 |
| Goal | metric:String(sessions/duration/swimDistance)；sportType:String?(swim/strength/cardio，nil 全部)；period:String(week/month)；targetValue:Double；startDay:String(yyyy-MM-dd)；endDay:String?；enabled:Bool；note:String |
| CoursePack | name:String；purchasedCount:Int；bonusCount:Int；priorUsed:Int；purchasedAt:Date；lessonDurationSec:Int?；priceFen:Int?；archived:Bool；note:String |
| CourseLesson | packId:UUID；workoutId:UUID（唯一）；lessonNo:Int；note:String；同包 lessonNo 唯一，必须绑定 completed swim |
| Template | name:String；type:String；payloadJSON:Data（版本化结构 DTO，见下）；archived:Bool；note:String |
| Plan | title:String；type:String；templateId:UUID?；startDay:String；endDay:String?；zoneID:String；localHour:Int；localMinute:Int；weekdays:[Int]（1=周一，7=周日；[] 一次性）；reminderEnabled:Bool；leadMinutes:Int；archived:Bool；note:String |
| PlanOccurrence | planId:UUID；localDay:String；state:String(done/skipped)；workoutId:UUID?（done 必须 completed）；(planId,localDay) 唯一 |
| ActiveTimer | workoutId:UUID（唯一，最多一条）；accumulatedSec:Double；runningSince:Date?；restEndAt:Date?；lastSavedAt:Date |
| Settings | 固定 singleton id:UUID（00000000-0000-0000-0000-000000000001）；appearance:String(system/light/dark)；defaultPoolLengthM:Double；defaultRestSec:Int；autoRestEnabled:Bool；backupReminderDays:Int（0 关闭）；lastExportAt:Date?；schemaVersion:Int；不保存通知授权、文件访问 token 或设备标识到备份 |

## 关系、删除和快照
Workout→专项 1:1；swim 仅 SwimDetail+0..N SwimSet，strength 仅 0..N StrengthSet，cardio 仅 CardioDetail。completed strength 至少一组 completed；sets 模式至少一组实际完成；草稿可不完整。明细 position 从 0 连续排序。删除 Workout 级联明细及 ActiveTimer、CourseLesson；关联计划 occurrence 删除（恢复待完成），不得删模板、课程包或动作库。CoursePack 有关联时只能归档；删除无关联包允许。Exercise 有引用时只能归档，历史保留快照；内置名称可本地化但固定 seedKey/UUID，不能删除或因升级重复。Template 被引用时归档；已创建训练为快照，不受模板变更影响。Plan 删除系列前确认，删除 occurrences，不删除已完成训练；修改系列保留旧的 done/skipped 历史，不能静默改日期。所有关联写入需同事务。

## 默认值与种子
新记录 UUID、当前时间/时区；note 空；durationSec=0（草稿）；source=manual；泳池默认 25m；休息默认 90s、自动休息开启；备份提醒 7 天；appearance=system。动作种子至少包含：杠铃卧推、哑铃卧推、上斜卧推、俯卧撑、夹胸、杠铃深蹲、腿举、弓步蹲、腿屈伸、腿弯举、提踵、硬拉、罗马尼亚硬拉、臀桥、臀推、引体向上、高位下拉、坐姿划船、杠铃划船、单臂哑铃划船、肩推、侧平举、面拉、反向飞鸟、弯举、锤式弯举、三头下压、臂屈伸、卷腹、平板支撑、农夫行走；明确计量模式，平板 timed、农夫行走 distance（附加负重可选但不算普通训练量）。使用固定 UUID 映射表随工程提交，幂等 seed。

## 模板 DTO
payloadJSON 解码为 {version:1, swimDetail?, swimSets:[], strengthSets:[], cardioDetail?}；采用专项 DTO 的计划字段子集，不带 id/workoutId、实际完成次数、实际距离、已完成标志、实测时间/心率/课程；引用动作 UUID；生成训练时使用新 ID，完成字段清空。备份中 Template.payloadJSON 为 JSON 对象而非 Base64 字符串，由映射器转换。

## 持久化与升级
本地 ModelContainer 显式关闭 CloudKit，数据位于 Application Support；启动迁移失败显示恢复/重试/导出诊断路径（不自动删除库），备份兼容版本独立于 DB 版本。用 VersionedSchema / SchemaMigrationPlan；新增版本先写转换及 V1 fixture 测试。每次保存使用独立写事务、显式 save 和 rollback，提交后通知查询刷新。初次创建与数据库打开错误必须区分；不能把失败当空库。
