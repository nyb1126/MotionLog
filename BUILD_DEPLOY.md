# 09 构建、签名、安装与发布
## 环境和决策
源码可在 Windows Codex 编写；iOS SDK、SwiftUI/SwiftData 完整编译、模拟器、官方签名和安装需要 macOS + Xcode（选择支持实际 iPhone iOS 的版本）。可使用有权限的远程 Mac/macOS CI 构建，但真机安装和验证仍需设备；不承诺免费 CI 可以完成签名。M0 记录 xcodebuild -version、swift --version、xcrun simctl list devices available、目标系统版本。默认产品 MotionLog，临时 Bundle ID com.example.motionlog（签名前换成用户注册的唯一 ID），最低 iOS17，版本 1.0.0/build 1，中文默认。签名团队、UDID、证书、私钥、描述文件均待用户提供或在 Xcode 配置；不上传秘密，不自动购买会员。

本项目已采用 Windows 本地开发 + GitHub Actions macOS 云构建：`.github/workflows/ios-ci.yml` 在每次 push/PR 编译并运行模拟器测试，`.github/workflows/ios-ipa.yml` 手动生成未签名或正式签名 IPA，产物上传到 Actions Artifacts。Secrets、Windows 安装和阶段验收详见 `GITHUB_ACTIONS.md`。未签名 IPA 不可直接安装；正式签名必须由 macOS runner 的 Apple 工具链完成。

## 可复制命令（由 Codex 创建工程后执行）
```bash
xcodebuild -list -project MotionLog.xcodeproj
xcrun simctl list devices available
xcodebuild -project MotionLog.xcodeproj -scheme MotionLog -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
# 将 SIMULATOR_ID 替换为实际可用模拟器 UUID
xcodebuild -project MotionLog.xcodeproj -scheme MotionLog -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -resultBundlePath build/tests.xcresult test
# 配置签名团队与匹配的 Bundle ID 后执行，签名设置由实际账号决定
xcodebuild -project MotionLog.xcodeproj -scheme MotionLog -configuration Release -destination 'generic/platform=iOS' -archivePath build/MotionLog.xcarchive archive
xcodebuild -exportArchive -archivePath build/MotionLog.xcarchive -exportPath build/export -exportOptionsPlist ExportOptions.plist
```
工程应提供 build.sh（检查 macOS/Xcode/参数、构建与 test）、export.sh（检查 archive/实际 ExportOptions、导出 IPA、失败即退出），不自动更改证书或上传产物。ExportOptions.plist 由当前 Xcode 的 Organizer 导出设置生成（不同 Xcode 的 method 取值会变，先用 xcodebuild -help 核实）；不能把通用模板直接当作已签名配置。避免硬编码 teamID；秘密文件、build/、DerivedData、*.p12、*.mobileprovision、签名本地配置加入 .gitignore。

## 安装路径
免费 Personal Team：Mac 登录 Apple Account，连接 iPhone，选团队及唯一 Bundle ID，按设备提示启用开发者模式，Xcode Run；描述文件通常7天有效，用于试用，不保证可长期独立分发 IPA。
付费 Apple Developer Program：用户决定加入（费用与地区政策以实际账号页面为准）；注册目标 UDID、创建匹配 App ID/分发证书与 Ad Hoc profile；Xcode Archive → Distribute App → 对注册设备分发（名称随 Xcode 变化）；导出 IPA，经 Xcode 设备工具或 Apple Configurator 安装，记录签名/描述文件实际有效期。不得绕过系统签名。新设备需要重新注册并导出匹配签名的包。
苹果对部分开发及 Ad Hoc 签名首次启动要求 PPQ 联网验证；官方短期离线描述文件仅7天。故「安装验证后核心业务断网可用」是本项目承诺；「任意设备永久完全断网首次安装」不可承诺。首次联网若不可接受，需重新评估分发目标，不影响源码开发。签名到期前提醒用户外部备份（可在设置说明显示人工输入的到期日，不伪造读取）。

## 更新与迁移
更新前导出外部备份；保持相同 Bundle ID 与签名团队，按实际签名条件覆盖安装，验证数据库迁移；不要先卸载旧版。若签名团队或 Bundle ID 改变、覆盖失败，先确认已备份再卸载/安装新包，导入数据。签名失效导致旧 App 无法启动时，不承诺还能导出沙盒数据；提前备份是必要保障。

## 交付清单
Git 源码、共享 scheme、资源、Package.resolved（若有）、测试和日志、构建/签名脚本、安装指南、实际签名 .ipa 及 SHA-256、archive 或可重建工程。只在真机验证完成后标注发布。证书私钥不随包交付。

## 官方参考（2026-12-02 核验关键签名和框架）
- Codex 项目指令：https://developers.openai.com/cookbook/examples/codex/iterating-development-workflows-with-codex
- SwiftData：https://developer.apple.com/documentation/swiftdata/modelcontainer
- SchemaMigrationPlan：https://developer.apple.com/documentation/swiftdata/schemamigrationplan
- Ad Hoc：https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/
- PPQ：https://developer.apple.com/help/account/provisioning-profiles/provisioning-profile-updates/
- 免费账号：https://developer.apple.com/help/account/basics/about-your-developer-account/
- 注册设备分发：https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices
