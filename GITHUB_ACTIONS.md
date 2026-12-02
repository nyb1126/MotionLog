# GitHub Actions 云端构建与 IPA 操作

## 自动化工作流

`.github/workflows/ios-ci.yml` 在每次 push、Pull Request 和手动触发时运行：使用 GitHub 托管 `macos-15` runner，解析锁定的 Swift Package，动态选择可用 iPhone 模拟器，执行 `build-for-testing` 和 `test-without-building`，运行 `MotionLogTests` 与 `MotionLogUITests`。日志和 `.xcresult` 无论成功失败均上传到 Actions Artifacts，保留 14 天。

`.github/workflows/ios-ipa.yml` 仅允许在 Actions 页面手动触发：

- `unsigned`：编译 iphoneos Release `.app` 并包装为 `MotionLog-unsigned.ipa`。它没有 Apple 签名，不能直接安装，只能用于设备构建检查或后续签名。
- `signed`：从 GitHub Secrets 临时导入证书和描述文件，执行 Archive、Export 和签名验证，再上传 IPA。
- `both`：同时运行上述任务。

签名 job 使用 GitHub Environment `ios-signing`。建议给该 Environment 配置审批人，限制生产证书的使用。

## GitHub Secrets

在仓库 **Settings → Secrets and variables → Actions** 创建：

| Secret | 内容 |
|---|---|
| `IOS_DISTRIBUTION_P12_BASE64` | 包含私钥的 P12 文件 Base64 单行文本 |
| `IOS_DISTRIBUTION_P12_PASSWORD` | P12 密码 |
| `IOS_PROVISIONING_PROFILE_BASE64` | 与 Bundle ID、证书和设备匹配的 profile Base64 |
| `IOS_CI_KEYCHAIN_PASSWORD` | CI 临时钥匙串随机强密码 |
| `IOS_DEVELOPMENT_TEAM` | Apple Developer Team ID |
| `IOS_BUNDLE_ID` | 已注册 App ID，例如 `com.company.motionlog` |

证书、profile、私钥和密码不得写进 YAML、`.xcconfig`、提交记录或日志。证书和 profile 需要先在 Mac/Apple Developer 账号环境创建；Windows 没有苹果官方证书及 `codesign` 工具。

在 Windows PowerShell 转换 Base64 时，临时文件必须位于项目 D 盘：

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('D:\owner\MotionLog\.signing\distribution.p12')) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes('D:\owner\MotionLog\.signing\MotionLog.mobileprovision')) | Set-Clipboard
```

录入 Secrets 后删除临时副本。`.signing/`、P12、profile、密钥和本地环境文件均已被 `.gitignore` 排除。

## 签名类型

- `release-testing`：已登记设备的发布测试/Ad Hoc；profile 必须包含目标 iPhone UDID。
- `debugging`：开发证书和开发 profile。
- `app-store-connect`：App Store 分发证书/profile；用于上传 App Store Connect，不是普通 Ad Hoc 安装包。

工作流会读取 profile 的 App ID 并与 `IOS_BUNDLE_ID` 比较，不一致立即失败。

## 下载和校验 Artifacts

在仓库 **Actions** 打开运行记录，从 **Artifacts** 下载 `ios-ci-*`、`MotionLog-unsigned-*` 或 `MotionLog-signed-*`。Windows 校验：

```powershell
Get-FileHash .\MotionLog-signed.ipa -Algorithm SHA256
Get-Content .\MotionLog-signed.ipa.sha256
```

## Windows 签名、安装与更新

### 签名

推荐方式是在 Windows 浏览器重新手动触发 `Build IPA → signed`，由 GitHub macOS runner 使用官方签名工具完成。Windows 端不保存 P12 私钥，也不尝试绕过 Apple 签名。第三方 Apple ID 侧载工具不作为正式发布链路。

### 安装已签名 IPA

最可靠的官方方式仍是 Mac 上的 Xcode Device Hub 或 Apple Configurator。只有 Windows 时，可以安装 Apple Devices 获取驱动和设备配对支持，再使用维护中的第三方开源 `ideviceinstaller`。工具及下载必须存放在 `D:\owner\MotionLog\.tools`，不得放入 C 盘：

```powershell
D:\owner\MotionLog\.tools\libimobiledevice\idevice_id.exe -l
D:\owner\MotionLog\.tools\libimobiledevice\ideviceinstaller.exe install D:\owner\MotionLog\artifacts\MotionLog-signed.ipa
```

`ideviceinstaller` 不是 Apple 官方安装器，可能随 iOS 版本出现兼容问题。安装前必须确保 UDID 已包含在 profile、设备信任电脑、按系统提示启用开发者模式且签名未过期。失败时改用 Mac/Xcode 官方安装路径，不修改或绕过安全校验。

### 覆盖更新

保持相同 Bundle ID 和签名团队，提高 `CURRENT_PROJECT_VERSION`，先在 App 内导出外部备份，然后执行：

```powershell
D:\owner\MotionLog\.tools\libimobiledevice\ideviceinstaller.exe upgrade D:\owner\MotionLog\artifacts\MotionLog-signed.ipa
```

若工具版本不支持 `upgrade`，使用 `install` 尝试系统覆盖安装。不要先卸载旧 App，否则 SwiftData 沙盒数据会被删除。签名团队或 Bundle ID 改变时通常无法覆盖，必须先备份再迁移。

## 每阶段验收

每个 M0–M6 阶段都必须推送对应 commit 并等待 `iOS CI`：编译、单元测试、UI 模拟器测试全部成功后，才把 run URL、commit SHA、Xcode 版本和结果写入 `PROGRESS.md`。首次实际运行之前，只能记录“工作流已配置、尚未云端验证”，不能记为云端 PASS。
