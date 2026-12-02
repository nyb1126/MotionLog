# 05 技术架构与工程约定
## 工程结构
MotionLog.xcodeproj（共享 scheme MotionLog）、MotionLog/App、Features/{Home,History,Workout,Swim,Strength,Cardio,Analytics,Plan,Course,Body,Settings,Backup}、DesignSystem、Domain/{DTO,Validation,Calculators}、Data/{Schema,Repository,Migration,Seed}、Services/{Timer,Backup,Notifications}、Resources、MotionLogTests、MotionLogUITests、scripts。Xcode 工程文件必须提交；可选 XcodeGen 仅在有必要时采用，生成后的工程同样提交。使用 Swift Package Manager 锁定依赖版本并提交 Package.resolved；除 ZIP 库外优先原生框架。

## 分层与接口
View 使用 @State/@Observable ViewModel 管理草稿、加载、错误、路由；ViewModel 不持有跨线程 Model 对象。Domain 纯 Swift DTO、枚举、校验器、统计函数，可用固定时钟测试。Repository 使用专用写入上下文串行化写入，返回 DTO，避免 ModelContext 跨 actor；主线程只更新 UI，长时间解析/计算在后台执行。查询使用 FetchDescriptor、范围及 limit/offset（稳定按 startAt、id 排序）；复杂关系批量查询，避免 N+1；性能不达标再测量优化。统一 AppError（validation/duplicate/storage/unsupportedVersion/corruptBackup/passwordRequired/wrongPassword/cancelled/permission），面向用户中文说明、开发日志不含用户数据。
| 接口 | 行为 |
|---|---|
| WorkoutRepository.save(draft) / fetch(filter,page) / delete(id) | 保存全聚合、分页查询、级联删除；所有写入串行，返回错误不清空草稿 |
| CatalogRepository / PlanRepository / CourseRepository / BodyRepository | CRUD、归档、关联约束、幂等 seed；关联修改与训练同事务 |
| Validator.validate(snapshot, clock) | 返回字段路径和错误码；保存/导入共用校验规则 |
| MetricCalculator.compute(snapshot, range, filter) | 纯函数；只接受 completed；返回数值+覆盖样本数+未知标记 |
| SessionTimer.start/pause/resume/finish/recover | 时钟注入；持久化 active snapshot；最多一个 active/paused/review |
| BackupService.export / preview / commit | 版本转换、校验、冲突预览、事务、恢复前快照 |
| NotificationService.reconcile | 重新生成计划、休息、备份提醒；不重复调度；无授权安全降级 |

## 会话状态机与后台恢复
补录 draft→completed；实时 draft→active↔paused→review→completed；review 可回到 paused 或取消；取消需确认并删除草稿或保留 draft。状态和 ActiveTimer 同事务保存；从 active 离开需累加运行秒数。前台显示以时钟锚点计算，运行中使用单调时钟，恢复进程以持久化墙钟锚点计算，休息期间仍计总时长；主动暂停冻结总时长。开始、暂停、恢复、结束、组完成、进入后台均保存；前台计时每秒刷新但不逐秒写库。系统时间倒退或异常跳跃导致负数或超过24h 时提示用户确认实际时长，不默默覆盖。冷启动恢复唯一 active/paused/review；不支持两个同时运行的会话。休息倒计时用绝对截止时间，超过即归零并清理提醒；主动暂停不暂停休息计时。通知只用于提醒，不作为计时事实源。

## 通知与隐私
首次开启提醒时按需请求 UNUserNotificationCenter；计划按本地日期展开，最多调度未来 30 条计划通知，加休息/备份通知，保留系统容量余量；每次启动、回前台、编辑计划或时区变更重新对账，使用稳定 identifier，取消过期通知。一次性备份提醒在 lastExportAt+N 天调度；不保证后台自动运行。系统沙盒与数据保护，敏感文件不写共享目录，临时备份完成后清理；Release 不申请健康、定位、相机或通讯录；禁用网络遥测与 CloudKit。禁止用异步任务模拟 OS 持续后台权限。
