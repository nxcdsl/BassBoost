# Bass Boost v1.1.0 — Maximum Visual Excursion Edition（简体中文版）

本版本将应用界面与全部用户可见文案改为**简体中文**，并重新构建、导出 iOS IPA，同步更新 GitHub Release。DSP 参数、预设内部 ID、音频处理算法与数值行为保持不变。

## 本次更新（v1.1.0）

- **完整中文界面**：工作台、高级 DSP、振膜实验室、预设管理、批量处理、离线导出面板，以及空状态、提示条、告警、辅助功能标签与默认错误提示均改为简体中文。
- **中文预设与说明**：7 个预设名称、简介、详细说明与备注中文化（内部 ID 保持 `deep-bass`、`extreme-bass`、`maximum-excursion`、`harmonic-bass`、`punchy-bass`、`distortion-bass`、`sound-party-optimized` 不变）。
- **中文波形/实验室命名**：纯正弦通路、软饱和、非对称波形整形、谐波激励、受控削波；振膜实验室方案名称为干声 / EQ 聚焦 / 谐波聚焦 / 动态聚焦 / 完整处理链；数字指标与安全边界声明全部中文化。
- **中文导出/批量/错误文案**：M4A / WAV / FLAC 格式说明、处理阶段、批处理队列状态、分辨率清晰的错误信息与实验室报告标题。
- **本地化配置**：`project.yml` 设置 `DEVELOPMENT_LANGUAGE` / `CFBundleDevelopmentRegion` 为 `zh-Hans`，`MARKETING_VERSION` 升至 `1.1.0`、`CURRENT_PROJECT_VERSION` 升至 `2`；品牌名 Bass Boost 与 M4A/WAV/FLAC、DSP/EQ/RMS/THD 等术语缩写保留。
- **测试兼容性**：`Track.formatLabel`（M4A / OGG Vorbis / FLAC）、预设 ID、M4A 元数据 comment 与 DSP 数值逻辑均未改变；核心 DSP 测试重新运行验证。

## 核心功能（沿用 v1.0.0）

- **45 Hz 核心控制**：工作台双旋钮（中心频率 30–80 Hz，默认 45 Hz；处理强度 0–100%），快速频率按钮，当前预设与 7 个预设的独立 DSP 配置。
- **完整离线处理链**：输入增益 → 24 dB/oct HPF → Low Shelf → Primary Bell（45 Hz）→ 可选 Secondary Bell → LR4 分频 → 低频波形处理 → 谐波激励（H2/H3）→ 瞬态 → 低频段压缩 → 全频段压缩 → Soft Clipper → 输出增益 → 4× 真峰值限制器。
- **波形处理**：纯正弦、软饱和、非对称波形整形、谐波激励、受控削波；高级 DSP → 波形 提供基于真实数字信号的 45 Hz 波形对照表（RMS / 波峰因数 / THD / H2 / H3）。
- **振膜实验室**：短时、限幅探针（默认 45 Hz，≤ 8 秒、≤ −6 dBFS、30 ms 淡入淡出），对比干声 / EQ 聚焦 / 谐波聚焦 / 动态聚焦 / 完整处理链；显示实时频谱、RMS、峰值、波峰因数、THD、谐波结构与相对驱动量；保存 JSON + CSV 报告。**不把数字振幅称为真实振膜位移**。
- **A/B 监听**：从 20% 处截取的 24 秒同起点预览，原声 / 处理后 原地切换，并使用真实音频的实时频谱。
- **导出**：M4A AAC（128/192/256/320 kbps）、24-bit WAV、24-bit FLAC；进度、取消、元数据保留、分块处理。
- **批量处理**：多文件队列、统一预设与格式、逐文件进度/取消/结果分享。
- **专业工作站风格 UI**：深色主题、电光紫/橙色强调、参数旋钮、真实 biquad 响应曲线与基于真实数据的 Canvas 频谱。

## 安全与测量声明

- 45 Hz 是来自开发者实际听感观察的初始参考（30 Hz 以下基本无明显有效发声，30 Hz 以上开始有较明显响应，45 Hz 附近振膜运动最明显），**不是测得的小米音响 Pro / Xiaomi Sound Party 50W 硬件参数**。
- 未连接麦克风、激光或振动传感器时，不显示也不声称真实振膜位移/机械冲程提升比例；「实测振膜位移」明确显示 *未测量*。
- 限制器始终启用，上限在 −12…−0.1 dBFS 钳制，预设保留 −1.0…−1.3 dBFS 安全余量；不绕过扬声器保护。

## 签名状态与安装

本仓库不包含 Apple 签名证书与 Provisioning Profile。默认交付的 `BassBoost-unsigned.ipa` 为**未签名**包，需先使用 Sideloadly / AltStore / 自有证书重签后再安装到真机；具体步骤见 `docs/INSTALL.md`。每次构建的提交号、Xcode 版本、IPA 大小与 SHA-256、签名状态记录在 `build-status.md`。

## 已知问题

见 `docs/KNOWN_ISSUES.md`。重点包括：未签名 IPA 需自签；A/B 仅 24 秒片段；长导出/批处理应保持前台；真实硬件测量与真机 UI 人工验收尚未进行；无自定义预设保存；模拟器完整 XCTest 执行状态以 `docs/TEST_REPORT.md` 为准。

## 文档

- `README.md` — 项目概览与构建
- `docs/DSP_ALGORITHMS.md` — DSP 算法说明
- `docs/PRESETS.md` — 7 个预设的完整参数
- `docs/TEST_REPORT.md` — 自动化测试结果（Linux 核心 + iOS 模拟器）
- `docs/KNOWN_ISSUES.md` — 已知问题
- `docs/INSTALL.md` — 安装与签名说明
