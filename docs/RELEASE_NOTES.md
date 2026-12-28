# Bass Boost v1.0.0 — Maximum Visual Excursion Edition

首个完整交付版本：一个可导入 M4A（及 MP3 / WAV / FLAC / AAC / AIFF / OGG）、使用离线浮点 DSP 进行以 45 Hz 为中心的低频增强、并导出 M4A / 24-bit WAV / 24-bit FLAC 的 iOS 应用。

## 亮点

- **45 Hz 核心控制**：Home 页双旋钮（中心频率 30–80 Hz，默认 45 Hz；处理强度 0–100%），快速频率按钮，当前预设与 7 个预设的独立 DSP 配置。
- **完整离线处理链**：输入增益 → 24 dB/oct HPF → Low Shelf → Primary Bell（45 Hz）→ 可选 Secondary Bell → LR4 分频 → 低频波形处理 → 谐波激励（H2/H3）→ 瞬态 → 低频段压缩 → 全频段压缩 → Soft Clipper → 输出增益 → 4× 真峰值限制器。
- **Waveform Processing**：Pure、Soft Saturation、Asymmetric Waveshaping、Harmonic Excitation、Controlled Clipping 五种模式；Advanced DSP → Wave 提供基于真实数字信号的 45 Hz 波形对照表（RMS / Crest / THD / H2 / H3）。
- **Excursion Lab**：短时、限幅探针（默认 45 Hz，≤ 8 s 上限、≤ −6 dBFS、30 ms 淡入淡出），对比 Dry / EQ Focus / Harmonic Focus / Dynamics Focus / Full Chain；显示实时频谱、RMS、Peak、Crest、THD、谐波结构与相对驱动量；保存 JSON + CSV 报告。**不把数字振幅称为真实振膜位移**。
- **A/B 监听**：从 20% 处截取的 24 秒同起点预览，Original / Processed 原地切换，并使用真实音频的实时频谱。
- **导出**：M4A AAC（128/192/256/320 kbps）、24-bit WAV、24-bit FLAC；进度、取消、元数据保留、分块处理。
- **批量处理**：多文件队列、统一预设与格式、逐文件进度/取消/结果分享。
- **专业工作站风格 UI**：深色主题、电光紫/橙色强调、玻璃卡片、参数旋钮、真实 biquad 响应曲线、基于真实数据的 Canvas 频谱。
- **内置 45 Hz 参考音频**：`Reference45.wav`（合成的 45 Hz 低音律动，便于首次启动立即体验）。

## 安全与测量声明

- 45 Hz 是来自开发者实际听感观察的初始参考（30 Hz 以下基本无明显有效发声，30 Hz 以上开始有较明显响应，45 Hz 附近振膜运动最明显），**不是测得的小米音响 Pro / Xiaomi Sound Party 50W 硬件参数**。
- 未连接麦克风、激光或振动传感器时，不显示也不声称真实振膜位移/机械冲程提升比例；Measured Excursion 明确显示 *Not measured*。
- 限制器始终启用，ceiling 在 −12…−0.1 dBFS 钳制，预设保留 −1.0…−1.3 dBFS 安全余量；不绕过扬声器保护。

## 签名状态

本仓库不包含 Apple 签名证书。默认交付的 `BassBoost-unsigned.ipa` 为**未签名**包，需先使用 Sideloadly / AltStore / 自有证书重签后再安装到真机；具体签名模式、可选 Secrets 配置与安装步骤见 `docs/INSTALL.md`。每次构建的签名状态与 IPA SHA-256 记录在 `build-status.md`。

## 已知问题

见 `docs/KNOWN_ISSUES.md`。重点包括：未签名 IPA 需自签；无条件自动签名的真实凭据路径未验证；A/B 仅 24 秒片段；长导出/批处理应保持前台；真实硬件测量与真机 UI 人工验收尚未进行；无自定义预设保存。

## 文档

- `README.md` — 项目概览与构建
- `docs/DSP_ALGORITHMS.md` — DSP 算法说明
- `docs/PRESETS.md` — 7 个预设的完整参数
- `docs/TEST_REPORT.md` — 自动化测试结果（Linux 核心 + iOS 模拟器）
- `docs/KNOWN_ISSUES.md` — 已知问题
- `docs/INSTALL.md` — 安装与签名说明