# MotionLog 运动日志 · V2.0
2026-12-03 | Codex 实施基线 | 状态：M0–M5 云端验证通过，M6 打包与真机签名验收中

## 启动方式
项目根目录为 `D:\owner\MotionLog`。在 macOS 上使用支持 iOS 17 的 Xcode 打开 `MotionLog.xcodeproj`，或执行 `./scripts/build.sh`；执行测试使用 `./scripts/build.sh test`。签名前复制 `config/Signing.xcconfig.example` 为本地 `config/Signing.xcconfig`，填写实际 Bundle ID 与团队，禁止提交签名凭证。Windows 负责源码与静态检查，GitHub Actions 的 macOS runner 已持续执行真实 Xcode Debug/Release 编译、XCTest 与 iOS 模拟器 UI 测试；正式签名和目标 iPhone 安装仍需有效 Apple 证书、描述文件和设备。

SwiftPM 依赖仅包含 ZIPFoundation 0.9.21，并已精确锁定在 `Package.resolved`。构建脚本把 DerivedData 放在项目 D 盘目录下；开发过程不得把工具、依赖或下载内容写入 C 盘。

云端编译采用 GitHub Actions macOS runner：每次 push/PR 自动执行隐私扫描、Swift 编译、无签名 Release 构建、单元测试和 iOS 模拟器 UI 测试；手动工作流可生成未签名 IPA，或使用 GitHub Secrets 注入证书生成正式签名 IPA。配置、Artifacts 下载、Windows 安装与更新步骤见 `GITHUB_ACTIONS.md`；每次真实结果见 `PROGRESS.md`。未签名 IPA 不能直接安装，且模拟器通过不能替代真机签名验收。

当前已生成的未签名设备包、SHA-256 与构建日志位于项目内 `artifacts/`（该目录不会提交 Git）。必须按 `GITHUB_ACTIONS.md` 配置真实签名后才能安装到 iPhone。

## 产品目标
个人多运动日志，覆盖手工记录、实时训练、游泳学习、身体管理、训练计划、统计和换机迁移。不需要 Apple Watch 或网络。参考 Apple Fitness 的摘要与趋势、Hevy 的组次、MySwimPro 的游泳分段、Strava 的历史日志；只借鉴交互思路，不复制品牌素材。

## 文档索引
- AGENTS.md / START_PROMPT.md：开发规范和启动指令。
- REQUIREMENTS.md / UI_DESIGN.md：功能、页面、交互。
- DATABASE.md / RULES.md：逻辑模型、字段、校验、统计。
- ARCHITECTURE.md / BACKUP_RESTORE.md：工程、计时、备份、安全和迁移。
- TASKS.md / TEST_CASES.md：执行计划、用例与验收。
- BUILD_DEPLOY.md：Mac 构建、签名、安装、更新。
- GITHUB_ACTIONS.md：Windows + GitHub Actions 云端编译、IPA、Secrets 和安装更新。
- fixtures/backup_v1.motionlog：虚构完整备份样例；fixtures/expected.json：预期统计；PROGRESS.md / DECISIONS.md：进度与决策记录。

## 版本范围
P0 = 本次首版正式交付；P1 = 独立后续扩展。所有 P0 都完成并真机验证后才称为正式可安装版本。产品名、临时 Bundle ID、配色、默认提醒和备份限制是设计默认值，可由用户调整。
