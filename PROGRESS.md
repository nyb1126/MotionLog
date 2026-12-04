# 开发进度（由 Codex 更新）
当前状态：M0–M5 已通过 GitHub Actions macOS/Xcode 编译与测试；当前主机为 Windows，进入 M6 云端打包与真机签名验收。真机签名和正式 IPA 仍需实际 Apple 签名环境。

当前待发布版本：Version `1.0.1` / Build `2`；Bundle ID 保持 `com.example.motionlog` 不变。

云端验证策略：已配置 GitHub Actions `macos-15` 日常 CI 和手动 IPA 工作流；需要将仓库推送到 GitHub 后取得首次真实 run。以后每阶段必须用对应 commit 的云端编译、XCTest/XCUITest 结果更新本文件，不能只依赖 Windows 静态检查。
| 阶段 | 状态 | 证据/阻塞 |
|---|---|---|
| M0 | PASS | T001–T003 工程、共享 Scheme、资源、真实空态导航和签名配置已创建；Windows 静态检查 PASS，Xcode 编译/签名 BLOCKED。 |
| M1 | PASS | SchemaV1、DTO、统一校验/计算、Repository、31 个动作 seed、辅助数据 CRUD 已实现；磁盘重开、seed 幂等、同 UUID 更新和级联删除均由云端 XCTest 验证通过。 |
| M2 | PASS | 三类录入及明细、历史查询/日期筛选/详情/编辑/复制/删除、草稿恢复、动作搜索/上次成绩和单活动计时状态机均已实现；CRUD、计时冷启动恢复及 UI 回归已云端 PASS。 |
| M3 | PASS | 完整区间统计、上期比较、个人纪录、身体记录、目标、计划、课程关联、模板及通知对账已实现；fixture、重算、联动、时区与重复计划测试云端通过。 |
| M4 | PASS | 完整 ZIP/hash DTO、PBKDF2 + AES-GCM、预览、幂等合并、覆盖恢复、恢复快照、CSV、系统导出/导入 UI 已实现；往返、错误密码、损坏不改库和新容器恢复云端 PASS。 |
| M5 | PASS | 深色/Dynamic Type、可访问标签审计、1 万会话/10 万明细压力测试、无签名 Release、备份/计时边界回归及隐私安全扫描均由云端 CI 验证通过。 |
| M6 | IN PROGRESS | 未签名 IPA 云端打包待触发；正式签名、安装、升级、续签与第二设备恢复仍需 Apple 证书/profile 和实际 iPhone。 |

每次更新附日期、任务 ID、修改文件、运行命令、实际结果、失败原因、剩余工作。下次从未完成任务继续。

## 2026-12-02 M0 T001 环境检查

- 主机：Windows NT 10.0.19042 x64；PowerShell 7.6.9。
- Git：2.51.0.windows.1；仓库分支 `master`，尚无提交，现有设计资料均为用户未提交文件，开发过程中保留。
- Apple 工具链：`xcodebuild`、`xcrun`、`swift` 均未安装，符合 Windows 环境预期。
- Fixture：`fixtures/backup_v1.motionlog` 可读取，根目录仅含 `manifest.json` 与 `data.json`；`expected.json` 已读取。
- 实际命令：`git status --short`、`git --version`、`swift --version`、`xcodebuild -version`、PowerShell ZIP 条目检查。
- 结果：T001 PASS（环境已识别）；iOS 编译、模拟器、XCTest、签名和 IPA 生成 BLOCKED，待 macOS/Xcode/签名环境。
- 开发存放约束：所有新工具、依赖、缓存与下载内容仅允许位于 `D:\owner\MotionLog` 或其子目录，禁止写入 C 盘。

## 2026-12-02 M0 T002 T003 工程与基础导航

- 新增 `MotionLog.xcodeproj`、共享 `MotionLog` Scheme、App/Unit Test/UI Test 三个 target、iOS 17 配置与 `Info.plist`。
- 新增 `MotionLog/App`、`DesignSystem`、`Domain`、`Data`、`Features`、`Services`、`Resources`、测试 target 和 `scripts` 目录结构。
- 已实现真实 SwiftData 启动：数据库失败显示重试且不清库；Release 首启不注入演示数据；动作库和 singleton 设置幂等 seed。
- 已实现四 Tab 导航、真实空态、三类训练表单入口、历史真实查询/删除和基于已保存记录的统计图，不包含无实现按钮。
- AppIcon 已生成并规范化为 1024×1024；SHA-256 可由 `Get-FileHash` 重验。
- 构建脚本：`scripts/build.sh`、`scripts/export.sh`；本地签名示例：`config/Signing.xcconfig.example`；签名秘密已加入 `.gitignore`。
- 实际检查：`scripts/verify-windows.ps1` PASS；全部 15 个 App Swift 源文件已被工程引用；Info.plist、Scheme、Asset JSON 可解析；AppIcon 尺寸 PASS。
- NOT RUN：`xcodebuild -list`、iOS Simulator build、XCTest、XCUITest、archive、签名与真机安装。原因：Windows 无 Xcode/iOS SDK/Swift。
- GitHub Actions：新增 `.github/workflows/ios-ci.yml`，push/PR 自动解析 SwiftPM、动态选择 iPhone 模拟器、执行 `build-for-testing` 与 `test-without-building`，并上传日志和 `.xcresult`；当前尚未推送运行，状态为 NOT RUN。
- IPA：新增手动 `.github/workflows/ios-ipa.yml`。未签名任务生成不可直接安装的 device IPA；签名任务只从 GitHub Secrets 临时导入 P12/profile，校验 Bundle ID、导出和验证后上传 Artifact，并清理临时钥匙串。当前 Secrets/账号/profile 未提供，SIGNED IPA NOT RUN。
- 本地验证：Python `yaml.safe_load` 对两个 workflow 解析 PASS；Git for Windows Bash 对新增及既有 6 个 shell 脚本执行 `bash -n` PASS；`scripts/verify-windows.ps1` 继续 PASS（20 个 Swift 文件语法树、3 个 Xcode target 工程解析）。仓库当前没有 Git remote，因此尚不能触发真实 GitHub-hosted macOS run。
- M0 结论：按无 Mac 退出条件完成可实施内容；Apple 平台验证继续作为 M6 发布阻塞项保留。

## 2026-12-02 GitHub Actions 首次云端验证

- Commit：`2b5baca28363b71ed0907404b40e37d963828e8b`；Workflow：`iOS CI #1`；Run：`https://github.com/nyb1126/MotionLog/actions/runs/46819210296`。
- 环境：GitHub-hosted `macos-15`，Xcode 16.4，iPhone Simulator SDK 18.5。
- 结果：FAIL，`build-for-testing` 退出码 65，单元测试和 UI 测试未启动。
- 根因：`WorkoutRepository.swift:105` 与 `HistoryView.swift:138` 的 `.active/.timer/.draft/.manual` 赋值缺少一致空格，Swift parser 报 4 个错误；`SchemaV1.versionIdentifier` 另有严格并发警告。
- 修复：拆分并规范赋值语句；把 schema 版本改为不可变 `static let`；Debug 显式使用 `-Onone` 和 single-file 编译。待下一 commit 云端复验。
- 第二次验证：commit `73b5b26980355db64393390d1a959dc0efcab5bf`，Run `https://github.com/nyb1126/MotionLog/actions/runs/46819887858`，Xcode 16.4 `build-for-testing` 再次 FAIL（exit 65），测试未启动。前一轮 4 个解析错误已消失；新错误为 App 入口未导入 SwiftData，及 `ModelContainer` 错把 `VersionedSchema.Type` 当作模型类型传入。
- 第二次修复：App 入口导入 SwiftData；通过 `Schema(versionedSchema:)` 创建实际 Schema，并让 App 与测试使用 `ModelContainer(for: Schema, migrationPlan:, configurations:)`；对 SwiftData 的非 Sendable schema 版本值使用协议要求范围内的 `nonisolated(unsafe)`。待下一 commit 云端复验。
- 第三次验证：commit `634c1841b0b00e0dd8a9a81e2fbff2e3f862aa7b`，Run `https://github.com/nyb1126/MotionLog/actions/runs/46820281235`，App 已成功编译到测试 target；随后单元测试 target 请求 x86_64 模块，而 App 因 target Debug xcconfig 只生成 arm64，`build-for-testing` FAIL，测试未启动。完整 Artifact 下载到忽略目录 `build/ci3` 分析。
- 第三次修复：将 `ONLY_ACTIVE_ARCH = YES` 提升到项目 Debug 配置，使 App、Unit Tests 和 UI Tests 使用同一当前模拟器架构；Actions 运行时从已弃用 Node 20 的 `checkout@v4`/`upload-artifact@v4` 更新到 Node 24 的 `checkout@v7`/`upload-artifact@v6`。待下一 commit 云端复验。
- 第四次验证：commit `6b582c835bffe1b22416846001cc2472c6ca2fe3`，Run `https://github.com/nyb1126/MotionLog/actions/runs/46820851231`；架构错误与 Actions 弃用警告均消失，编译推进到业务 View，因 Home/History 中捕获 Repository 异常的 helper 错将闭包声明为非 throwing 而 FAIL，测试未启动。
- 第四次修复：扫描并统一 Home、History、Settings 中全部同模式 helper 为 `() throws -> Void`；Unit/UI Test Debug target 显式设为当前架构和 `-Onone`。待下一 commit 云端复验。
- 第五次验证：commit `6c1006ea02f3c91054b462a3cb9a5636c4f7e9a5`，Run `https://github.com/nyb1126/MotionLog/actions/runs/46821406346`；前一轮 throwing helper 错误已消失，编译推进到可选数值输入控件，因两处 `Double?` 使用 `map(String.init)` 导致重载歧义而 FAIL（exit 65），测试未启动。
- 第五次修复：将 UI 与 CSV 导出中的同类可选数值字符串转换统一改为显式闭包 `map { String($0) }`，消除 Swift 工具链重载推断歧义。待下一 commit 云端复验。
- 第六次验证：commit `b991d041437ce5a5efcfe1779e22ca1250f5832e`，Run `https://github.com/nyb1126/MotionLog/actions/runs/46822081880`；可选数值初始化歧义已消失，App 编译完成后 Unit Test target 因 App 模块未以 testing 模式编译而 FAIL：`module 'MotionLog' was not compiled for testing`，测试未启动。
- 第六次修复：在 App 的 Debug xcconfig 显式启用 `ENABLE_TESTABILITY = YES`，与测试 target 的 `@testable import MotionLog` 保持一致。待下一 commit 云端复验。
- 第七次验证：commit `43a631eed68b86543e37bc842cfcfca52d1a11a2`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47006401172`；Xcode 编译成功，12 个 Unit/Repository XCTest 全部 PASS；唯一 XCUITest 因表单底部按钮尚未进入惰性加载的可访问性树，在第 15 行断言失败。日志同时发现 SwiftData 对数组属性产生 CoreData materialization 警告。
- 第七次修复：为真实保存按钮增加稳定 accessibility identifier，并在 UI 测试中滚动到按钮后断言；将 SwiftData 中器材与星期数组改为标量字符串持久化加类型安全计算属性，消除 CoreData 对 `Array` 变换类型的警告。待下一 commit 云端复验。
- 第八次验证（首次全绿）：commit `0cc140208e3c98cca39250873efd01e54cd941ca`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47007183054`；GitHub-hosted `macos-15` / Xcode 16.4 作业耗时 2 分 58 秒，`build-for-testing`、Unit/Repository XCTest 与 XCUITest 全部 SUCCESS，生成 Artifact `ios-ci-8`。这是项目首次真实云端编译及测试全绿；后续阶段继续按 commit 云端验证。

## 2026-12-03 M1 T101–T104 退出条件补测

- 新增真实磁盘 store 测试：写入完整游泳记录与计划，释放第一个 `ModelContainer` 后用同一 store URL 重开，校验记录、器材数组、星期数组与 31 个 seed 均保持完整。
- 新增级联删除测试：删除已关联课程和计划 occurrence 的详细游泳训练后，校验 workout、swim detail、swim set、course lesson、plan occurrence 全部移除，同时课程包和计划主数据保留。
- 当前 Windows 静态检查待执行；两项新增 XCTest 待 GitHub Actions macOS runner 编译运行，验证通过后将 M1 标记 PASS。
- M1 首轮云端验证：commit `11633e8`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47008227441`；工程编译成功，磁盘 store 重开测试 PASS；14 个 Unit/Repository 测试中仅级联测试因 fixture 把结束时间设在固定时钟未来而被真实业务校验拒绝，UI 测试未影响结论。已修正 fixture 为 `now - 30 分钟` 至 `now`，不放宽业务校验，待复验。
- M1 第二轮云端验证：commit `c396ce5`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47008762592`；编译和 XCUITest PASS，级联测试推进到计划关联校验；因 fixture 固定在 00:00，开始时间减 30 分钟后归属前一天而与计划日期不一致。已把该测试时钟移到当天 01:00，使训练区间与计划归属日一致，待复验。
- M1 最终云端验证：commit `069df88d672c1931f769969104a977e286dcfda4`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47009440881`；GitHub-hosted macOS/Xcode 作业 1 分 59 秒 SUCCESS，14 个 Unit/Repository XCTest 与 1 个 XCUITest 全部 PASS，Artifact `ios-ci-12` 已生成。T101–T104 退出条件中的磁盘重开、seed 幂等、更新去重与删除关联均有真实测试证据，M1 标记 PASS。

## 2026-12-03 M2 T201–T205 闭环补测

- 新增三类型真实 CRUD 测试：游泳快速记录、力量负重组、有氧跑步分别创建，修改各自明细后重读核验，再删除并直接检查各明细表无残留。
- 新增活动计时冷启动恢复测试：启动后重建 `WorkoutRepository`，验证运行时间恢复；暂停后再次重建，验证暂停时长不漂移；完成进入 review 后保留为草稿并清除活动计时器。
- Windows Tree-sitter/PBX 静态检查 PASS；新增 XCTest 待 GitHub Actions macOS/Xcode 云端运行，通过后继续补齐 M2 交互回归并评估阶段退出条件。
- M2 首轮云端验证：commit `e10bdeae5a41caaffa4dfbe979b63fda5969c721`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47010127264`；macOS/Xcode 作业 2 分 15 秒 SUCCESS，三类型 CRUD、计时器冷启动恢复以及既有 UI 回归全部 PASS，Artifact `ios-ci-14` 已生成。需求核验发现首页目标进度、历史月历/日期筛选、备注搜索和草稿分区仍缺失，因此 M2 保持 IN PROGRESS 并继续实现。
- R01/R08 补齐验证：commit `d82dbb6`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47011059255`；首页真实目标进度、历史图形日期筛选、备注搜索及草稿独立分区完成，macOS/Xcode 作业 2 分 18 秒 SUCCESS，Artifact `ios-ci-15` 已生成。继续补齐 R05 动作搜索与上次成绩。
- R05/M2 最终验证：commit `1f06e849a4cd5bbd2b815c61f532c9dd4d300273`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47011745748`；动作库按名称/肌群/器械搜索、最近已完成非热身组“上次成绩”查询与 UI 展示完成，Repository 断言验证结果来自真实记录；macOS/Xcode 作业 2 分 11 秒 SUCCESS，Artifact `ios-ci-16` 已生成。结合 Run #14、#15 的证据，M2 标记 PASS。

## 2026-12-02 M1–M4 首轮实现

- M1：实现 15 个 SwiftData 实体、VersionedSchema/MigrationPlan、Workout/Swim/Strength/Cardio DTO、统一 Validator、统一 MetricCalculator、原子化 WorkoutRepository、级联删除、31 个固定 UUID 动作 seed、设置 singleton；实现身体、目标、课程包、计划、自定义动作和偏好 Repository。
- M2：实现游泳快速/分组、力量组次、有氧表单；真实保存草稿/完成记录；首页最近记录、历史筛选/搜索、详情、编辑、复制、删除；活动训练开始/暂停/恢复/结束/冷启动恢复的持久化锚点。
- M3：实现基于 completed 记录的周/月/年次数和时长图表；身体记录趋势及 CRUD；目标、计划、课程包、动作库和设置 CRUD。仍需补齐完整区间统计、纪录、模板、课程训练关联、计划 occurrence 与通知对账。
- M3/T303：实现课程包余量、自动最小可用课号、手工课号校验、已完成游泳训练关联与取消关联；删除训练继续按 Repository 级联释放课时，并增加关联/释放测试源码。
- M3/T305：按计划时区展开未来 30 天 occurrence；未生成即待完成；支持单次跳过、只关联同类型同归属日已完成训练、同一训练不可重复关联；删除训练删除 done occurrence 并恢复待完成。
- M3/T305：新增训练模板真实闭环。编辑训练时可把结构保存为版本化 JSON 模板；模板列表支持归档和生成独立草稿；生成时使用全新训练/明细 ID，并清空完成次数、完成状态、实测结果与课程关联。新增独立草稿 XCTest 源码。
- M3/T305：新增 `NotificationService`，使用稳定 identifier 对账未来最多 30 条计划提醒和一条备份到期提醒；启动、回前台、计划/设置变更后重建，权限拒绝时安全降级且不阻断记录。通知授权、调度与时区行为需在 iOS 真机/模拟器验证。
- M4：核验并锁定 ZIPFoundation 0.9.21（revision `e7048f0569f0ba37df26f8357f560b9d25e9a284`），已写入工程与 `Package.resolved`。备份/恢复业务仍为未完成，未在 UI 暴露虚假入口。
- M4/T405：实现 workouts、swim_sets、strength_sets、body_metrics 四个 CSV，UTF-8 BOM、CRLF、稳定列名、缺失留空、公式前缀防护；打包为 ZIP 后通过系统 ShareLink 导出。完整备份/恢复入口仍未暴露。
- 新增测试：计算合同、校验、seed 幂等、同 UUID 防重复、UI 首启/打开编辑器；均为 XCTest/XCUITest 源码，当前环境 NOT RUN。
- Windows 验证：Tree-sitter Swift 解析 20 个文件 PASS；工程资源/JSON/XML/源文件引用静态检查 PASS；PBX/OpenStep 解析 PASS（3 targets）；AppIcon 1024×1024 PASS。Tree-sitter 只验证语法结构，不证明 Swift 类型检查或 iOS SDK 编译。
- 仍需：完成 M1 磁盘重开/关联约束测试；完成 M2 剩余交互；完成 M3/M4/M5；在 Mac 执行编译测试并修复所有编译或运行问题。

## 2026-12-03 M3 T301–T302 统计与个人纪录

- 新增统一 `MetricCalculator.analytics`：只接受 completed 训练，按训练保存的 `zoneID` 计算归属日，支持周/月/年/自定义含首尾区间、运动类型筛选及上一同长度周期。
- 报告包含次数、总时长、分运动/有氧子类型距离、游泳有效配对配速与最长无辅助距离、跑走加权配速、骑行加权速度、力量工作量、按动作 ID 聚合的最大重量/次数/时长/距离纪录及每日趋势。
- 统计页改为消费统一报告，增加自定义日期、上期比较（上期为 0 显示无可比基准）、距离与效率文本摘要、个人纪录和可访问性图表摘要；缺失样本显示 `—`。
- 新增 fixture 合同测试，使用 `backup_v1.motionlog` 的三条虚构训练复现 `expected.json`：3 次、7800 秒、游泳 250m/1200 秒/8:00、最长 25m、力量 1500kg/最大 50kg、跑步 5000m/6:00；同时验证周一边界、保存时区归属、上期 0 和删除后重算。
- commit `1edf3bbe258671b0cce0d08c3d37e480cf522c18`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47045468031`：GitHub-hosted macOS/Xcode 作业 SUCCESS，统计与个人纪录源码编译、Unit/Repository XCTest、iOS 模拟器 XCUITest 全部通过。

## 2026-12-03 M3 T303–T305 边界闭环

- 身体记录增加真实修改闭环；同 UUID 更新不重复新增，趋势按记录保存时区的本地日聚合，同日只取最后测量时间且历史保留全部条目，删除后从历史重算。
- 首页目标改用纯函数从完整训练草稿重算，严格取当前周/月与目标有效起止日的交集，按训练保存 `zoneID` 归属日并执行运动类型筛选；进度数值允许超过 100%。
- 新增课程重复课号、自动最小可用课号及容量耗尽测试；新增计划结束日包含、类型/日期不匹配和重复关联拒绝测试；新增身体修改/同日趋势/删除重算及目标有效期/时区测试。
- 修复 Windows PowerShell 5 对无 BOM UTF-8 验证脚本的解析问题，脚本文案及正则改为 ASCII/Unicode 转义；Tree-sitter Swift 解析、PBX 工程解析和 `git diff --check` PASS。以上新增源码待下一次 GitHub Actions macOS/Xcode 验证。
- commit `3f8cbe809048e00bcd017a913de06801a2199ee1`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47046636452`：macOS/Xcode 作业 1 分 58 秒 SUCCESS；新增目标有效期/保存时区、身体同日趋势与修改、课程容量/课号、计划结束日/关联约束测试及既有 XCTest/XCUITest 全部 PASS。M3 的 fixture 统计、删除重算、课时联动、跨日/时区/重复计划退出条件已有云端证据，M3 标记 PASS。

## 2026-12-03 M4 T401–T402 备份文件与加密

- 新增完整 `BackupPayload`，覆盖 DATABASE.md 规定的 workouts、专项明细、动作、身体、目标、课程、模板、计划、occurrence 与 settings；不包含活动计时器、通知授权或派生统计。
- 新增 `.motionlog` 明文 ZIP 导出和严格读取：根目录只允许 `manifest.json`、`data.json`，校验格式版本、数组数量、SHA-256、UUID 唯一性、引用关系、100MB 文件/200MB 解压/实体数量上限。
- 新增可选密码封装：`MLOGENC1` 魔数、16-byte 随机 salt、12-byte nonce、PBKDF2-HMAC-SHA256 600000 次、AES-GCM 和 AAD；密码不持久化，错误密码与损坏统一拒绝。
- 新增明文/加密解码、错误密码、损坏文件无效化 XCTest；Windows Tree-sitter/PBX/差异检查 PASS，待 GitHub Actions macOS/Xcode 验证后继续 T403–T404 导入预览与事务恢复。
- 首轮云端验证：commit `776c186c8b65040fc74a9744e409d058c1e84fe3`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47047703493` 在 Swift 编译阶段失败；完整日志定位为导出入口缺少 MainActor 隔离，以及 CommonCrypto 的 Swift 类型名应为 `CCPBKDFAlgorithm`。已按平台 API 修正，未削减加密参数或测试覆盖，待复验。
- 第二轮云端验证：commit `6f37d37f31172fdfe06d39a739f373e07d57a609`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47048064467` 已编译成功；23 个 Unit/Repository XCTest 中 22 个 PASS，XCUITest PASS。唯一失败暴露同一秒连续导出明文与加密备份会产生同名路径并互相覆盖，现改为时间戳加随机唯一后缀，待复验。
- 第三轮云端验证：commit `b276683`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47048614929` SUCCESS；明文与加密备份并行生成不再冲突，23 个 Unit/Repository XCTest 与 1 个 XCUITest 全部 PASS。
- T403–T404 开始实现：新增导入预览（新增/相同/冲突/设置差异）、默认保留本地的幂等合并、覆盖恢复、活动计时阻断、内置动作 seedKey/UUID 防冲突、一次 SwiftData 提交与失败 rollback；提交前在 Application Support/Recovery 生成完整恢复快照并仅保留最近 3 个。
- 新增“新容器恢复后专项数据一致、重复导入无增量、损坏文件不修改已恢复数据”测试；Windows 静态检查 PASS，待下一次云端验证。
- T403–T404 首轮云端验证：commit `7eedc16`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47049427559` 在 Swift 模块解析阶段失败；日志定位为 Swift 6 对默认参数 `=` 两侧空白的一致性要求，已修正函数签名格式，业务逻辑未变，待复验。
- T403–T404 复验：commit `92bf9c6`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47049733820` SUCCESS；24 个 Unit/Repository XCTest（含新容器恢复、幂等重复导入、损坏文件不改库）与 1 个 XCUITest 全部 PASS。
- 数据管理页接入真实完整备份与恢复：可选密码并二次确认、生成后系统分享、记录最近成功备份时间、系统文件选择器读取 `.motionlog`、展示新增/相同/冲突预览、默认保留本地合并及二次确认覆盖恢复；完成后刷新数据并重建通知。待下一次云端编译与 UI 回归验证。
- 完整备份 UI 验证：commit `ad97061`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47050379272` SUCCESS；24 个 Unit/Repository XCTest 与 1 个 XCUITest 全部 PASS。
- 将 ZIP/JSON/PBKDF2/AES-GCM 生成和备份解码移入 `Task.detached`，主线程只执行 SwiftData 快照、预览和提交；避免大文件与 600000 次密钥派生冻结界面。待下一次云端并发检查与回归验证后评估 M4 退出条件。
- M4 最终验证：commit `737a0c9`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47051090199` SUCCESS；后台加密/解密通过严格并发编译，24 个 Unit/Repository XCTest 与 1 个 XCUITest 全部 PASS。结合 Run #22、#24、#25，T401–T405 退出条件全部具备真实云端证据，M4 标记 PASS。

## 2026-12-03 M5 T501–T504 质量与安全回归

- 设计色改为随浅色/深色界面动态切换的高对比语义色；活动计时大数字使用 `@ScaledMetric`、单行缩放下限，避免辅助功能字号下裁切。
- 新增 XCUITest：首启关键操作可访问标签审计，以及最大辅助功能字号 + 深色模式下四个主导航可达性回归。
- 新增纯计算压力测试：构造 10000 个 completed 会话和 100000 个力量明细，验证统计结果并记录云端模拟器耗时，1 秒阈值仅作为云端回归线，不能代替目标 iPhone 实测。
- 新增 Windows/macOS 双端隐私安全扫描：拒绝运行时网络、WebView、CloudKit、HealthKit、定位、相机和通讯录 API，拒绝无关权限声明及被 Git 跟踪的证书、描述文件、私钥或令牌；GitHub Actions 增加无签名 Release 构建并上传日志。
- Windows Tree-sitter/PBX、差异检查和双端隐私扫描 PASS；新增 XCTest/XCUITest、Release 构建待 GitHub Actions 验证。
- M5 首轮云端验证：本地 commit `6a07493` 对应远端同 tree commit `6a5afd5`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47063605193`；隐私/密钥扫描 PASS、Debug 与无签名 Release 编译 PASS，25 个 Unit/Repository XCTest 全部 PASS，10000 会话/100000 明细纯统计耗时 `0.1557s`。3 个 XCUITest 中 2 个 PASS；标签审计测试误写“新增有氧记录”，产品真实标签为“新增有氧及其他记录”而失败，已修正测试字符串待复验。
- M5 第二轮云端验证：远端 commit `829c832`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47064652039` SUCCESS；隐私/密钥扫描、Debug 编译、无签名 Release 构建、25 个 Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS，最大辅助功能字号/深色模式导航及可访问标签审计通过。
- A13 审计发现时钟回拨原实现仅静默截断负时间，未满足“提示确认”；已改为阻止暂停/结束并要求用户选择按当前时间重建基准或安全暂停，两种选择均保留已累计时长，新增 Repository 回归测试待云端验证。
- A13 首轮修复验证：远端 commit `4d8dd57`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47065904917` 在编译阶段失败；原因是 `pauseTimer()` 增加前置校验后缺少显式 `return`，已修复并待复验。隐私/密钥扫描仍为 PASS，Release 与测试因编译失败未运行。
- A13 修复复验：远端 commit `dbb70b7`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47066307904` SUCCESS；隐私/密钥扫描、Debug 编译、无签名 Release 构建、25 个 Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS，压力统计 `0.1478s`。
- 继续补强 A20–A23：新增同 UUID 冲突默认保留本地、覆盖恢复删除本地额外聚合、孤儿课程引用恢复前拒绝且原库不变、活动计时阻断恢复，以及加密备份截断/认证 tag 篡改拒绝测试，待云端验证。
- A20–A23 补强验证：远端 commit `cd0312c`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47067231155` SUCCESS；隐私/密钥扫描、Debug/无签名 Release 构建、扩展后的 Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS。
- A06 交互审计发现游泳快速总量与分组模式可直接切换，缺少规范要求的替换确认/撤销；已增加有数据时的确认、切换时清理另一模式数据、保存前一键撤销，并补充半趟实际距离与 0 完成组统计回归，待云端验证。
- A05 审计发现新建快速记录和分组把器材默认成空数组，会把“未知”误当“明确无辅助”；默认值已改为 `nil`，仅在用户主动开启“明确无辅助器材”后写入空数组。
- A05/A06 修复验证：远端 commit `bbee2cc`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47068148765` SUCCESS；隐私/密钥扫描、Debug/无签名 Release 构建、半趟/0 完成组新增测试和全量 Unit/Repository/UI 测试均 PASS。
- T205/A12 审计发现休息截止时间虽已持久化但界面无入口；新增按默认秒数开始休息、每秒倒计时、手动结束、到期归零自动清理，以及稳定 identifier 的本地休息结束通知（拒绝权限不影响训练），并补充冷恢复/到期测试，待云端验证。
- T205/A12 修复验证：远端 commit `6952b9b`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47069278158` SUCCESS；隐私/密钥扫描、Debug 编译、无签名 Release 构建、全量 Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS。
- M5 退出结论：T501–T504 在 GitHub macOS/iOS 模拟器范围内 PASS；源代码无运行时网络 API、无无关敏感权限、无被跟踪签名秘密。A29–A31 的签名安装、覆盖升级和第二台真机恢复属于 M6，仍为 NOT RUN，不把模拟器结果冒充真机结果。

## 2026-12-03 M6 T601–T604 打包与交付

- 准备触发 `.github/workflows/ios-ipa.yml` 的 `unsigned` 任务，生成不可直接安装但可供 Windows 后续侧载签名的 Release iphoneos IPA、SHA-256 与构建日志；产物下载到项目内 `artifacts/`，不写入 C 盘。
- 正式签名 job 已配置 GitHub Secrets/Environment 注入及临时钥匙串清理；当前未提供有效证书、P12 密码、provisioning profile、Team ID、正式 Bundle ID 和目标设备 UDID，因此正式签名 IPA、A29–A31 真机安装/升级/换机验收继续标记 NOT RUN。
- M5 收尾仓库验证：远端 commit `0faf298`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47070147402` SUCCESS；最终仓库 tree 的隐私扫描、Debug/无签名 Release 构建、Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS。
- T601 未签名设备包：手动工作流 Run `https://github.com/nyb1126/MotionLog/actions/runs/47070698103` SUCCESS；`Build unsigned IPA` 的 Release iphoneos 编译、封装和 Artifact 上传均 PASS，签名 job 按输入跳过。产物已下载至 `D:\owner\MotionLog\artifacts\MotionLog-unsigned.ipa`（2,160,504 bytes），SHA-256 `059aa355f237adb6e44739b6e4bed44562ff51c77370454c150dee461f12cc43` 与工作流生成值一致；ZIP 结构包含 `Payload/MotionLog.app/MotionLog`。该包未签名，不能直接安装。

## 2026-12-04 Version 1.0.1 / Build 2 表单体验更新

- 保持 Bundle ID `com.example.motionlog` 不变；Version 从 `1.0.0` 更新为 `1.0.1`，Build Number 从 `1` 递增为 `2`。
- 通用训练表单新增结束时间，用开始/结束时间自动计算并只读显示运动时长；移除总时长和运动时长逐分钟 Stepper。保存完成记录时 `durationSec`、`movingSec` 使用计算结果，`endAt` 使用用户选择值。
- RPE 名称改为“主观强度（RPE）”，增加 1＝非常轻松、10＝达到极限的说明；游泳学习记录增加 1～5 分含义和“不是次数”的提示。
- 本次不修改 SwiftData Schema。扩展磁盘数据库重开测试，验证旧库中的训练 UUID/距离与统计、计划星期、课程余量、个人设置和 seed 在版本升级后完整保留。源码变更、云端 CI 与新版 IPA 待验证，未验证前不替换现有交付包。
- 1.0.1 首轮云端验证：commit `b8d6dfb`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47248503944`；隐私扫描、Debug 编译和无签名 Release 构建 PASS，30 个 Unit/Repository 测试中 28 个 PASS。升级测试的记录已成功重开，但固定样本从 12 月 3 日 00:00 向前 30 分钟实际归属 12 月 2 日，原断言只统计 12 月 3 日而失败；已修正统计范围。3 个 XCUITest 中 2 个 PASS，新增结束时间控件在 SwiftUI 中未暴露为 `datePickers` 类型；改为验证真实可见标签，待复验。
- 1.0.1 最终云端验证：commit `7f70869d0466dac30773e4cc5e4be7c904202a6a`，Run `https://github.com/nyb1126/MotionLog/actions/runs/47249174119` SUCCESS；隐私与密钥扫描、Debug 编译、无签名 Release 构建、完整 Unit/Repository XCTest 与 3 个 XCUITest 全部 PASS。升级数据完整性测试确认训练记录、计划、课程余量、个人设置、统计结果及 seed 在磁盘数据库重开后保持完整。
- 1.0.1 Build 2 未签名设备包：手动工作流 Run `https://github.com/nyb1126/MotionLog/actions/runs/47249598881` SUCCESS；签名 job 因未提供 Apple 签名材料按预期跳过。Artifact `MotionLog-unsigned-2` 已下载至 `D:\owner\MotionLog\artifacts\v1.0.1-build2\MotionLog-unsigned.ipa`（2,162,094 bytes），SHA-256 `2e23e06e88a057e2c4e58d2301f8d81f38c0dc2d92d0d882554241f791b03fb4` 与云端声明一致；包内再次核验 Bundle ID `com.example.motionlog`、Version `1.0.1`、Build `2`。该包未签名，不能直接安装到 iPhone，需使用有效 Apple 证书和包含目标设备的描述文件签名后安装。
