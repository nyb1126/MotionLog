# 06 备份恢复与跨设备迁移
## 用户体验与边界
P0 完整备份通过系统 fileExporter / document picker / share sheet，可保存到用户选定的设备外文件位置、U盘、电脑或 iCloud Drive，也可 AirDrop；网络不是核心功能前提。提醒用户不要只留在 App 沙盒内，卸载或签名失效前备份。新设备安装同一 App 后导入；不依赖原设备、账号或同一 Apple ID。自动定期导出不保证系统后台执行；首版提供备份到期提醒、手工导出及最近备份记录（时间、文件名、数量，非永久文件权限）。恢复时暂停正在进行的编辑；若存在 active/paused/review，要求先完成或保存为 draft，再导出/恢复；普通 draft 纳入备份，不携带运行中的计时器。

## 文件合同 v1
扩展名 .motionlog，注册自定义 UTType（conforms to data）；明文文件为 ZIP（标准 deflate），只允许根目录 manifest.json、data.json 两个文件。manifest.json 包含 format:"motionlog.backup"、schemaVersion:1、appVersion、exportedAt、payloadSHA256（对 data.json 原始 UTF-8 字节 SHA-256 小写 hex）、counts（各数组条数）。data.json 为 BackupPayload，包含 workouts、swimDetails、swimSets、exercises、strengthSets、cardioDetails、bodyMetrics、goals、coursePacks、courseLessons、templates、plans、planOccurrences 数组及 settings 对象；字段同 DATABASE.md，ISO8601 UTC，UUID 小写字符串，nil 可缺失或 null。无活动计时、通知授权、缓存、临时文件、签名密钥或真实设备信息。统计派生数据不备份。ZIPFoundation 版本由实现验证锁定；禁止直接复制运行中的 SQLite/WAL 数据作为可移植备份。

## 密码加密格式（P0）
可选密码，默认不加密但明确提示风险；密码至少 8 个字符，确认输入，不保存密码，不可找回。加密文件以 ASCII 魔数 MLOGENC1 (8 bytes) 开头，随后 16-byte 随机 salt、12-byte 随机 nonce、AES-GCM ciphertext、16-byte tag；其余均为加密前的完整 ZIP 字节。通过 CommonCrypto PBKDF2-HMAC-SHA256（600000 次、UTF-8 密码、32-byte key）、CryptoKit AES.GCM；AAD 为 magic+salt+nonce；使用系统安全随机数，禁止自制密码学、硬编码密钥。加密/解密后台执行；认证失败统一提示密码错误或文件损坏，不尝试导入；明文 SHA-256 仅作完整性校验，不证明来源可信。密钥和密码不进入日志、设置或备份。固定测试向量由开发生成并验证跨设备一致。

## 导入流水线
1. 系统选择文件→安全作用域访问→复制到受保护临时区→释放访问；取消无副作用。限制压缩文件≤100MB、解压总量≤200MB、每数组≤100000（会话≤10000 不是硬限制，只是性能基准）；流式检查实际解压量，拒绝未知条目、重复路径、目录穿越、符号链接、额外文件、异常压缩比；先验证魔数/密码，拒绝任意路径写入。
2. 读取 manifest、校验格式/版本/哈希/数量，再 decode；未来版本拒绝并提示升级；旧支持版本走显式逐级迁移。校验 UUID 唯一性、枚举、数值、日期、大小、引用与组合约束。未知关键字段/类型错误不静默丢弃；允许同版本非关键扩展字段。任何错误整包拒绝，不导入一半。
3. 预览：显示各实体/训练数量、新增/相同/冲突、错误、设置是否覆盖。按 workout 聚合（专项+明细+课程/计划关联）为冲突单位，不混拼不同版本的子项；按 UUID 比较标准化 DTO（不以 updatedAt 单独判新旧）。其他实体按 UUID；内置动作按 seedKey 映射且验证固定 ID；同 seedKey 不同 ID 为不兼容数据，拒绝，不造重复。预览在最终事务提交前重验库版本。
4. 默认合并保留本地；相同 ID 同内容跳过；冲突可选择保留本地或使用备份（替换整个聚合，删除旧版子项）。新增关联若违反组合约束，预览列出并拒绝提交直至解决；禁止静默覆盖/重编号。导入设置默认不覆盖，可勾选。覆盖模式替换所有备份范围内实体及设置，内置种子补齐；二次确认。旧备份中缺失记录不会在合并时删除本地；已删记录可能由旧备份恢复，预览明确提示；本版不是双向同步。
5. 提交前为现库创建完整恢复快照到 Application Support/Recovery（用户可另行导出），写入与校验失败则不修改库。使用专用上下文关闭 autosave、一次 save 提交全量变更；异常 rollback，UI 刷新后确认原数据不变。提交阶段禁编辑、禁取消；成功重算统计、重新调度通知、清理临时区，报告数量。保留最近3个恢复快照，成功后才清理旧快照；磁盘不足停止操作。快照仅用于本机恢复，不能替代外部备份。

## CSV（分析用途，不能恢复）
UTF-8 BOM、RFC4180 风格双引号转义、CRLF、稳定列名，日期 ISO8601、数字不带千位分隔；防 Excel 公式注入（用户文本以 =,+,-,@、制表符或回车开头时前置单引号）。分别导出 workouts.csv（id,type,startAt,zoneID,durationSec,movingSec,distanceM,note）、swim_sets.csv（workoutId,stroke,drill,equipment,completedRepeats,distanceM,movingSec,longestContinuousM）、strength_sets.csv（workoutId,exerciseName,kind,weightKg,reps,durationSec,completed）、body_metrics.csv（measuredAt,kind,value,unit,note）；缺失留空，距离/时长按统一单位。用户选择日期范围或全部，已完成会话为默认范围。
