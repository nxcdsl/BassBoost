# Bass Boost — Maximum Visual Excursion Edition

> **v1.2.0 简体中文版**：应用主界面标题改为「低音增强」，桌面显示名称改为「低音增强」，界面/预设/错误提示/导出与批量流程全部为简体中文（`CFBundleDevelopmentRegion=zh-Hans`），主页显示「v1.2 · 简体中文」；DSP 参数、预设内部 ID 与音频行为保持不变。

一款面向 iOS 的离线音频 DSP 工具：以 **45 Hz** 为默认研究中心，通过可调参数均衡、低频波形处理、谐波激励与分级动态处理，在目标音箱允许的工作范围内增强可观察的低音振膜运动效果。

> 目标设备参考：**小米音响 Pro / Xiaomi Sound Party（50W 版本）**。二者在本项目中指同一款设备。45 Hz 来自开发者的主观听感观察，不是实测硬件参数。本项目不是“最大响度”工具，也不会绕过扬声器保护 DSP。

## 状态一览

| 项目 | 状态 |
|---|---|
| iOS 工程（SwiftUI，iOS 16+） | 见仓库 `BassBoost.xcodeproj` 生成配置 `project.yml` |
| 核心 DSP（纯 Swift 浮点、自研 FFT） | `Packages/BassBoostCore`，可在 Linux / macOS 独立测试 |
| 音频导入 | M4A（AAC/ALAC）、MP3、WAV、FLAC、AAC、AIFF、OGG |
| 音频导出 | M4A（AAC，默认 256 kbps）、24-bit WAV、24-bit FLAC |
| 预设 | 7 个独立 DSP 参数预设，45 Hz 为中心 |
| Excursion Lab | 短时、限幅测试信号 + 5 种处理方案对比 + 保存 JSON/CSV |
| 批处理 | 批量导入、顺序处理、逐文件进度、取消、结果分享 |
| 界面语言 | 简体中文（v1.2.0 起，应用显示名称「低音增强」）；保留 DSP、EQ、RMS、THD、dBFS 等专业术语缩写 |
| 版本 | App 1.2.0（build 3） |
| 签名 | 仓库不含 Apple 签名证书；默认产出**未签名 IPA**，配置 Secrets 后自动签名（见下） |

## 核心功能

- **工作台（首页）**：当前文件、真实平均/实时频谱、45 Hz 中心旋钮、处理强度旋钮、当前预设、A/B 原声/处理后切换、导出入口。
- **高级 DSP**：EQ（HPF / Low Shelf / Primary Bell / Secondary Bell / LR4 分频）、5 种低频波形处理、谐波激励、全频段与低频频段压缩、瞬态处理、Soft Clipper、不可关闭的 4× 过采样真峰值限制器，以及输入分析与前后对比。
- **振膜实验室**：生成 25–120 Hz、≤ 8 s、≤ −6 dBFS、带 30 ms 淡入淡出的测试信号；对比 Dry / EQ Focus / Harmonic Focus / Dynamics Focus / Full Chain；显示真实数据的频谱、RMS、Peak、Crest、THD、谐波分布与相对驱动量；保存 JSON + CSV 报告。
- **预设管理**：7 个预设的完整参数展开与加载。
- **批量处理**：多文件队列、统一预设/格式、顺序离线渲染、进度/取消/结果分享。

所有可视化均来自真实音频处理结果，不使用随机频谱动画。

## 安全与测量边界

- 没有麦克风、激光或振动传感器数据时，应用**不会**把数字振幅显示为“真实振膜位移”。
- Excursion Lab 只显示 **Relative Drive Level**（相对干声低频 RMS 的百分比）与 **Estimated Low Frequency Energy**（20–150 Hz 数字 RMS）；**Measured Excursion / 实测振膜位移** 固定显示 *未测量*，数据模型中为未来外部测量设备预留了 `measuredExcursionMM` / `measurementSource` 字段。
- 测试信号被硬限制为 **≤ 8 s**、**≤ −6 dBFS**，并带 30 ms 淡入淡出；对比模式最长 6 s。
- True Peak Limiter 永远启用，ceiling 被限制在 −12…−0.1 dBFS；默认预设 ceiling 约 −1.0…−1.3 dBFS，保留硬件安全余量。
- 数字波形指标（RMS / Peak / Crest / THD）不等同于扬声器机械响应或真实冲程。

## 目录结构

```
BassBoost/                     iOS 应用源码
  App/                         入口
  Audio/                       解码、OGG、编码导出、离线服务、播放器、Lab 模型
  UI/                          Home / Advanced DSP / Excursion Lab / Presets / Batch / Export Sheet
  UI/Components/               主题组件与 Canvas 可视化
  Resources/                   AppIcon、AccentColor、LaunchBackground、Reference45.wav
Packages/BassBoostCore/        纯 Swift DSP / 分析 / 预设 / Lab 引擎（可在 Linux 测试）
BassBoostTests/                iOS XCTest（M4A/OGG/WAV/FLAC、预览、长音频、取消、Lab 报告）
.github/workflows/ci.yml       Linux 核心测试 + macOS 模拟器构建与测试
.github/workflows/release.yml  macOS 真机归档 → 打包 IPA → GitHub Release
docs/                          DSP 算法、预设、测试报告、已知问题、安装说明、发布说明
project.yml                    XcodeGen 工程描述
```

## 本地构建

要求：macOS + Xcode 16、XcodeGen、XcodeGen 解析 Swift Package 的网络访问。

```bash
brew install xcodegen
xcodegen generate
open BassBoost.xcodeproj
```

命令行构建模拟器：

```bash
xcodebuild test -project BassBoost.xcodeproj -scheme BassBoost \
  -destination "platform=iOS Simulator,name=iPhone 16" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

Linux 上测试核心 DSP（Swift 6 工具链）：

```bash
swift test --package-path Packages/BassBoostCore
```

## GitHub Actions

- **CI**（`.github/workflows/ci.yml`）：`core-dsp` 在 Linux 容器运行全部核心测试；`ios-test` 在 `macos-15` 上用 Xcode 生成工程、选择模拟器并运行 XCTest，上传日志和 `.xcresult`。
- **Release**（`.github/workflows/release.yml`）：推送 `v*` 标签或手动触发；在 `macos-15` 上归档真机 Release 版本并打包 IPA，上传 IPA、dSYM、归档、构建日志与签名状态，并在标签构建时创建 GitHub Release。

### 签名配置（可选）

默认构建是**未签名 IPA**，需要自行用 Apple ID 或开发者证书重签后才能安装到真机。若在仓库 Secrets 中配置以下变量，Release 工作流会自动尝试证书签名与导出：

| Secret | 说明 |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | `.p12` 证书的 Base64 |
| `P12_PASSWORD` | `.p12` 密码 |
| `PROVISIONING_PROFILE_BASE64` | `.mobileprovision` 的 Base64 |
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `PROVISIONING_PROFILE_SPECIFIER` | 可选；Provisioning Profile 名称，未填则读取 profile 内的 Name |
| `EXPORT_METHOD` | 可选；`development`（默认）、`ad-hoc`、`app-store-connect` 等 |

凭据只通过环境变量注入，不写入源码或构建产物；构建日志不打印密钥内容。

## 文档

- [DSP 算法说明](docs/DSP_ALGORITHMS.md)
- [预设参数说明](docs/PRESETS.md)
- [测试报告](docs/TEST_REPORT.md)
- [已知问题清单](docs/KNOWN_ISSUES.md)
- [安装说明](docs/INSTALL.md)
- [发布说明](docs/RELEASE_NOTES.md)