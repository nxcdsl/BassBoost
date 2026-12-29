# 安装说明

> 自 v1.2.0 起应用显示名称为「低音增强」，界面全部为简体中文；安装包仍为未签名 IPA，安装步骤与之前一致。请在本仓库最新 Release（`v1.2.0`）下载资产。若设备上已安装旧英文版，建议先删除旧应用再安装，避免桌面图标与旧版本混淆。

## 交付物

GitHub Release 与 Actions 运行产物中包含：

| 文件 | 说明 |
|---|---|
| `BassBoost-unsigned.ipa` | **未签名 IPA**。当仓库 Secrets 未配置 Apple 证书时生成；不能直接安装到真机，需要先用你自己的 Apple ID / 开发者证书重签。 |
| `BassBoost-signed.ipa` | 仅当仓库 Secrets 配置了 `BUILD_CERTIFICATE_BASE64`、`P12_PASSWORD`、`PROVISIONING_PROFILE_BASE64`、`APPLE_TEAM_ID` 且归档导出成功时生成；是否可直接安装取决于 Profile 是否包含设备 UDID 及导出方式。 |
| `BassBoost-dSYMs.zip` | 崩溃符号化用 dSYM。 |
| `build-status.md` | 本次构建的提交号、Xcode 版本、bundle id、版本号、架构、IPA SHA-256、签名模式与签名状态。 |
| `archive-build.log` / `export-build.log` | Xcode 归档日志；签名导出日志（仅签名构建）。 |
| `BassBoost.xcarchive.zip` | 完整归档（用于检查或自行重签）。 |

**当前仓库未提供 Apple 开发者证书和 Provisioning Profile**，因此自动构建默认产出未签名 IPA；签名状态以 Release 附件中的 `build-status.md` 为准。仓库中的 `iOS-AppGroup-Signer` 只是 IPA 重签名工具，不包含证书。

## 系统要求

- 设备：iPhone 或 iPad，**iOS / iPadOS 16.0 或更高**。
- 安装工具：macOS（Sideloadly、Xcode）、Windows（Sideloadly）、或 iPhone/iPad 上的 AltStore（需配合 AltServer）。
- 自签需要 Apple ID。免费 Apple ID 签名的应用通常 **7 天过期**，需重新签名；付费 Apple Developer 账号证书有效期更长。

## 方法 A：使用 Sideloadly（Windows / macOS，推荐给未签名 IPA）

1. 从 Release 下载 `BassBoost-unsigned.ipa`。
2. 安装并打开 [Sideloadly](https://sideloadly.io/)；用数据线连接 iPhone/iPad（或在同一 Wi-Fi 下使用无线安装）。
3. 把 IPA 拖入 Sideloadly；输入你的 Apple ID（仅用于本地签名，不会交给本应用）。
4. 点击 Start，按提示输入 Apple ID 密码/双重认证验证码。
5. 首次安装后，在 iPhone 上进入 **设置 → 通用 → VPN 与设备管理**，信任你的开发者证书。
6. iOS 16 及以上如提示需要“开发者模式”：进入 **设置 → 隐私与安全性 → 开发者模式** 打开并重启设备。
7. 启动 **Bass Boost**。

## 方法 B：AltStore（iPhone / iPad，配合 AltServer）

1. 在电脑上安装 AltServer（macOS / Windows），并安装 AltStore 到设备。
2. 将 `BassBoost-unsigned.ipa` 传到设备或通过 AltServer 的“Install .ipa”选择该文件。
3. AltStore 会使用你的 Apple ID 自动重签并安装；免费账号同样受 7 天限制，需在 AltStore 内刷新。

## 方法 C：使用仓库中的 iOS-AppGroup-Signer 重签

如果你使用 GitHub 账号 `nxcdsl` 下的 `iOS-AppGroup-Signer` 或同类工具：

1. 准备你自己的 Apple 开发者 `.p12` 证书与匹配的 `.mobileprovision`（Bundle ID 需与 `com.bassboost.app` 一致或使用通配符 Profile；若 Bundle ID 不同，可用重签工具修改）。
2. 用工具对 `BassBoost-unsigned.ipa` 重签。
3. 通过 Apple Configurator、Xcode Devices 窗口、Sideloadly 或 AltStore 安装重签后的 IPA。

## 方法 D：从源码在 Xcode 中运行 / 安装

```bash
brew install xcodegen
xcodegen generate
open BassBoost.xcodeproj
```

1. 在 Xcode 的 **Signing & Capabilities** 中选择你的 Team，并将 Bundle Identifier 改为你拥有的唯一 ID（默认 `com.bassboost.app`）。
2. 选择已连接的 iPhone/iPad 或模拟器，⌘R 运行。
3. 真机首次运行仍需信任开发者证书并开启开发者模式。

> 修改 Bundle ID 后，Xcode 自动签名即可；`release.yml` 中的 `provisioningProfiles` 默认写的是 `com.bassboost.app`，如需 Release 自动签名，请让 Profile 与该 Bundle ID 匹配。

## 自动签名构建（GitHub Actions，可选）

在 GitHub 仓库 **Settings → Secrets and variables → Actions** 添加：

- `BUILD_CERTIFICATE_BASE64`：`.p12` 的 Base64（`base64 -i cert.p12`）。
- `P12_PASSWORD`：导出 `.p12` 时设置的密码。
- `PROVISIONING_PROFILE_BASE64`：`.mobileprovision` 的 Base64。
- `APPLE_TEAM_ID`：Apple Developer Team ID。
- `PROVISIONING_PROFILE_SPECIFIER`（可选）：Profile 名称；未填则自动读取 Profile 的 Name。
- `EXPORT_METHOD`（可选）：`development`（默认，设备 UDID 必须在 Profile 中）、`ad-hoc`、`app-store-connect` 等。

然后推送 `v*` 标签或手动运行 **iOS Release** 工作流。若签名归档/导出失败，工作流会回退为未签名打包，并在 `archive-build.log` 中保留失败原因（失败时不会生成可冒称“已签名”的 IPA）。

## 首次使用

1. 打开 App，首页点击 **Import Audio** 选择本地音频（M4A / MP3 / WAV / FLAC / AAC / AIFF / OGG），或点击 **Load bundled 45 Hz reference groove** 加载内置 45 Hz 合成参考音频。
2. 等待分析完成并自动生成 24 秒 A/B 预览（从曲目 20% 处开始）。
3. 用 **Centre** 与 **Intensity** 旋钮、预设卡片调整；按播放键试听，并用 **A · Original / B · Processed** 在相同播放位置切换。
4. 点击 **Export** 选择 M4A / WAV / FLAC 并导出；完成后可分享或保存到“文件”。
5. 输出位置：**文件 App → On My iPhone/iPad → Bass Boost → BassBoost Exports**；导入缓存位于 `BassBoost Imports`，Excursion Lab 报告位于 `BassBoost Lab`。

## 在目标音箱上播放

- 将 iPhone/iPad 连接到 **小米音响 Pro / Xiaomi Sound Party（50W 版本）**（蓝牙或 AirPlay，视你的设备连接方式）。
- 从较低音量开始播放导出的 M4A；逐步提高音量，观察低音单元振膜运动与听感。
- 音箱自身的保护 DSP 可能在高电平/大冲程时主动限制输出；本应用不会绕过该保护。若出现破音、失真或外壳异响，请立即降低音量与处理强度。
- 45 Hz 是调音起点；若你有实测数据，可在 Home 的 Centre 旋钮或 Advanced DSP 中调整中心频率并重新导出。

## 常见安装问题

| 现象 | 处理 |
|---|---|
| “无法安装此应用 / Invalid signature” | 使用的是未签名 IPA。按方法 A/B/C 重签后再安装。 |
| “未受信任的开发者” | 设置 → 通用 → VPN 与设备管理 → 信任对应 Apple ID / 证书。 |
| 应用图标变灰、提示需要验证 | 免费签名 7 天到期或 Apple ID 状态变化；重新签名安装或在 AltStore 刷新。 |
| 无法打开某音频文件 | 确认扩展名属于支持列表；受 DRM 保护的 Apple Music / Audible 等文件无法解码。 |
| 导出 M4A 后标签缺失 | 元数据写入是尽力而为；当源文件含非标准标签或 passthrough remux 失败时会保留音频并放弃标签（详见“已知问题”）。 |
| 导出时间很长 | 导出为单线程离线处理，请保持 App 在前台并连接电源；长音频可改用 Batch 队列并耐心等待进度。 |