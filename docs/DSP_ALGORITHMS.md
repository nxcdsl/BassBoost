# DSP 算法说明

核心实现位于 `Packages/BassBoostCore`，全部为纯 Swift、浮点运算，不依赖 Accelerate / vDSP，因此同一套代码可以在 Linux 上完整运行测试，并在 iOS 应用中直接使用。核心包中不包含任何音频编解码依赖；编解码在应用层通过 AVFoundation / AudioToolbox 与 libvorbis 完成。

## 1. 处理链总览

严格对应 `OfflineRenderEngine` 的逐块处理顺序：

```
Audio Decoder（应用层：AVAudioFile / OGGVorbisReader）
→ Input Gain（前级增益）
→ High-Pass ×2（24 dB/oct 次声保护）
→ Low Shelf
→ Primary Bell（默认 45 Hz）
→ Secondary Bell（可选）
→ Linkwitz-Riley LR4 分频（默认 140–150 Hz）
      ├─ 低频段：
      │    Waveform Shaper（波形处理）
      │    → DC Blocker（12 Hz）
      │    → Harmonic Exciter（H2 / H3）
      │    → Low-Band Transient Processor
      │    → Low-Band Compressor（可选）
      └─ 高频段：直通（与低频段相位一致地重建）
→ 频段求和
→ Full-Band Compressor
→ Soft Clipper（可选）
→ Output Gain（后级增益）
→ True-Peak Limiter（4× 过采样峰值估计、瞬时 attack、指数 release、最终 clamp）
→ Output Encoder
```

- 所有滤波器使用 **double 精度内部状态**（直接 II 型转置 biquad），音频主干与离线引擎接口为 `Float` 立体声样本（`StereoPCM`）。
- 每个阶段的状态（biquad、分频、DC blocker、谐波 DC blocker、压缩包络、瞬态检测、限制器 release、过采样 FIR 状态）在块之间保持连续，**处理结果与块大小 `blockSize` 无关**（核心测试覆盖）。
- 极端参数下会先经过 `DSPParameters.sanitized` 钳制，并在 biquad/波形/限制器等位置对 NaN/Inf 输入做保护（非有限值按 0 处理）。
- 输出帧数始终等于输入帧数。

## 2. 频域分析（FFT）

- 自研 radix-2 复数 FFT（`Analysis/FFT.swift`），带 Hann 窗与相干增益校正。
- `StreamingAnalyzer` 以流式方式累计整首歌：时域 Peak / RMS / Crest；对最多约 240 个均匀分布的时间窗口计算平均功率谱（窗口数上限使长音频的内存占用有界）。
- 由平均功率谱估计：
  - **Fundamental Frequency**：20–400 Hz 范围内幅度最大的频点（抛物线/邻域辅助，按 FFT bin 精度）；
  - **THD Estimate**：单 bin DFT 估计 1f…6f 幅度，`sqrt(sum(h2..h6)^2) / h1`；
  - **Frequency Energy**：六个固定频段 `20–30 / 30–40 / 40–50 / 50–65 / 65–80 / 80–150 Hz`，由 Parseval 标定的频段 RMS（dBFS）与占 20 Hz–20 kHz 总功率的比例；
  - **Peak / RMS / Crest Factor / True Peak Estimate**：True Peak 使用 4× 三次插值估计。
- 实时频谱（播放中 tap 与 Lab 回放）只对实际播放/生成的 2048/4096 样本窗口做 FFT，24 条对数频率柱覆盖 20–180 Hz；没有随机或占位动画。

## 3. 参数均衡与分频

所有 biquad 采用 **RBJ Audio EQ Cookbook** 系数（`DSP/Biquad.swift`）：

| 阶段 | 类型 | 说明 |
|---|---|---|
| High-Pass | RBJ high-pass，两级串联 | 每级 12 dB/oct，两级合计 24 dB/oct。默认 28 Hz（26–30 Hz 区间），用于抑制 30 Hz 以下无效次声功率。 |
| Low Shelf | RBJ low shelf | 默认 82–94 Hz，增益 +2.2…+5.0 dB，slope 0.65–0.8。提供宽频带低频体量并平滑过渡到 bell。 |
| Primary Bell | RBJ peaking | 默认 45 Hz，Q 1.0–1.6，增益 +2.2…+6.2 dB。界面中心可调范围 30–80 Hz。 |
| Secondary Bell | RBJ peaking | 可选；Punchy Bass 在 110 Hz 提升，Sound Party 在 230 Hz 小幅衰减。 |
| Crossover | Linkwitz-Riley 4 阶 | 由两个级联 Butterworth 2 阶低通/高通组成，低通与高通同相求和。分频后仅低频段进入非线性与低频频段动态阶段。 |

界面上的 EQ 曲线由真实 biquad 系数计算复数频响后绘制，不是示意曲线。

## 4. 低频波形处理（Waveform Processing）

`WaveformShaper.process(x, mode, drive, mix)` 仅作用于分频后的低频段。设 `d = clamp(drive, 0, 1)`，`m = clamp(mix, 0, 1)`，输出为干湿混合 `y = x·(1−m) + wet·m`：

| 模式 | 公式 | 特征 |
|---|---|---|
| Pure Sine Path | `wet = x`（直接返回 `x`） | 线性，无新增谐波；drive/mix 不参与。 |
| Soft Saturation | `g = 1 + 9d`；`wet = tanh(g·x) / tanh(g)` | 归一化 tanh，产生奇次谐波为主，压缩峰值、提高 RMS/Peak 比。 |
| Asymmetric Waveshaper | `g = 1 + 4d`；`t = tanh(g·x)`；`wet = t + 0.45·t²` | 非对称曲线，产生偶次+奇次谐波；随后经 12 Hz DC blocker 去除直流偏移。 |
| Harmonic Excitation | 旁路波形 shaper（返回 `x`） | 失真阶段不工作，只叠加下面的谐波激励层。 |
| Controlled Clipping | `g = 1 + 3d`；`thr = max(0.25, 0.90 − 0.45d)`；`wet = clamp(g·x, −thr, thr) / thr` | 有界硬削波，提升密度但带来强奇次谐波；仍需经过末端限制器。 |

### 谐波激励

`HarmonicExciter` 从分频后的低频段生成：

- **2 次谐波（45 Hz → 90 Hz）**：`x²` 经 10 Hz 一阶 DC blocker 后 ×2，使单位正弦产生单位幅度的二次谐波分量；
- **3 次谐波（45 Hz → 135 Hz）**：Chebyshev 多项式 `4c³ − 3c`，其中 `c = clamp(x, −1, 1)`。对单位正弦，它产生纯三次谐波而不含基频项；
- 混合：`out = low + mix · 0.5 · (a2 · H2 + a3 · H3)`，其中 `mix`、`a2`、`a3` 均在 0…1 钳制；输出再经非有限值保护。

### Waveform Lab（界面比较）

`WaveformLab.analyze(frequency, sampleRate, mode, drive, mix, amplitude, cycles)` 将稳定正弦送入“仅波形阶段”，在预热后测量：

- RMS、Peak、Crest Factor；
- 1f…6f 的最小二乘单 bin DFT 幅度；
- THD = `sqrt(Σ_{h≥2} A_h²) / A_1`。

Advanced DSP → Wave 页面用 45 Hz、44.1 kHz、幅度 0.5、当前 drive、100% wet 实时计算 5 种模式的对照表（RMS、Crest、THD、H2/H3 相对电平）。

**重要区分**：以上是数字波形指标，描述数字信号的 RMS、Peak、Crest 与谐波结构；它们**不能直接推断**扬声器振膜的机械位移或哪种波形一定产生最大冲程。真实冲程取决于扬声器单元、箱体声学、分频/保护 DSP 与功放行为，本项目在缺少外部测量数据时不作此类声明。

## 5. 动态处理

### 瞬态处理（低频频段）

`LowBandTransientProcessor` 根据低频包络的短时/长时变化对低频段的首周期做增减（`transientAmount` ∈ [−1, 1]）：正值增强 attack（Punchy Bass +0.66），负值柔化 attack、偏向 sustain。只作用于低频段，因此高频细节不会被瞬态整形染色。

### 压缩器（全频段 / 低频段）

`StereoCompressor` 为立体声联动峰值/RMS 风格检测器，带 soft knee、可调 attack/release、阈值、比率与手动 makeup（不做自动补偿增益）：

- 包络：输入电平经 dB 转换、阈值与 knee 计算目标增益衰减，attack/release 一阶平滑；左右声道共享检测，保持立体声像稳定。
- 增益平滑：线性域平滑（或 dB 域等效实现，见 `Dynamics.swift`），并对每块输出逐样本应用。
- 低频频段压缩器在 LR4 分频后的低频段上运行，再与未处理的高频段相加，避免全频段压缩造成高频抽吸（pumping）。
- 核心测试验证了压缩器降低动态范围、makeup 增益行为、极端参数稳定性与块大小无关性。

### Soft Clipper

`SoftClipper` 位于全频段压缩之后、输出增益之前，采用 `tanh` 软拐点；`softClipDriveDB` 为 0–6 dB 推动量，`softClipMix` 为干湿混合。它用于增加密度并略微削平峰值，但会引入谐波，因此并非每个预设都开启。

### True-Peak Limiter

`TruePeakLimiter`（`DSP/Dynamics.swift`）：

1. 用 **4× 三次插值（oversampled peak estimate）** 估计采样点间峰值；
2. 瞬时 attack：一旦估计峰值超过 ceiling，立即把增益需求压到 ceiling/peak；
3. 指数 release：按 `releaseMs` 平滑恢复；
4. 最终对输出样本做 `clamp(±ceiling)` 兜底；
5. ceiling 经 `sanitized` 限制在 **−12 … −0.1 dBFS**；在 `scaled(by:)`（Intensity 0% 旁路）中限制器仍保持启用并保留预设 ceiling。

Limiter 在所有预设、预览、导出与批处理中始终启用，界面不提供关闭开关。

## 6. Excursion Lab 引擎

`ExcursionLabEngine.compare(request, preset, intensity)`：

1. 用 `SignalGenerator` 生成短时测试信号：频率 25–120 Hz（默认 45 Hz），波形支持 Sine / Triangle / Saw / Square / Soft Sat / 45+90+135 谐波堆栈；时长上限 8 s（对比时上限 6 s），峰值硬上限 −6 dBFS（默认 −12 dBFS），首尾 30 ms 余弦淡入淡出。
2. 用当前预设 × Intensity 生成 5 种方案并离线渲染：
   - **Dry**：未处理干声；
   - **EQ Focus**：仅启用均衡与分频（旁路波形/谐波/低频频段动态、全频段压缩、软削波；限制器仍保留）；
   - **Harmonic Focus**：均衡 + 谐波激励（禁用波形 shaper、瞬态与压缩）；
   - **Dynamics Focus**：均衡 + 低频频段压缩/瞬态（禁用波形 shaper 与谐波）；
   - **Full Chain**：完整当前预设链。
3. 每种方案用 `AudioAnalysis.analyze` 计算 RMS、Peak、True Peak、Crest、THD、基础频率、谐波结构（1f…6f）、频段能量与频谱柱。
4. 派生指标：
   - `relativeDrivePercent = 100 × lowBandRMS(scheme) / lowBandRMS(dry)`；
   - `estimatedLowFrequencyEnergyDBFS = lowBandRMS(scheme)`（20–150 Hz 数字 RMS）。
5. 结果附带 `measuredExcursionMM = nil`、`measurementSource = "none"` 与固定说明：没有麦克风、激光或振动传感器数据时，Measured Excursion 不可用。

`LabModel.saveReport()` 只保存参数与数字指标（JSON + CSV），不嵌入原始 PCM；`LabReportRecord` 明确记录 `measuredExcursionMM` 缺失与测量边界说明。

## 7. 离线处理、分块与内存

- 解码：`AVAudioFileReader` 每次读取 ≤ 4096 帧（Float32 立体声，源采样率）；单声道复制为双声道；多声道做保守下混（L/R + 其余声道均值 × 0.35）；OGG 用 `ov_read` 按需解码 24-bit-in-32 小端样本。
- DSP：`OfflineRenderEngine` 对每块 4096 帧原地流式处理，跨块状态连续。
- 编码：`ExtAudioFileWrite` 逐块写入编码器；M4A AAC 使用内部 `AudioConverter` 设置目标码率（默认 256 kbps，界面可选 128/192/256/320 kbps）；WAV / FLAC 为 24-bit。
- 整首歌从不整体载入内存；前后分析器（`StreamingAnalyzer`）也只保留固定数量的频谱窗口累计量。测试中 20 s 与 30 s 文件、4096 帧块长均按此路径处理。
- 取消：`CancellationFlag` 在每个读块与写块之间检查；取消时关闭编码器、删除 `.bb-*` 临时文件，不留下最终文件。导出结束后才把临时文件移动为最终输出。
- 预览对：`renderPreviewPair` 从曲目 20% 处截取最多 24 s，使用相同起始帧、长度与 20 ms 淡入淡出，分别写出 original / processed 24-bit WAV；A/B 切换在播放器内按相同帧位置切换节点，保证听感比较公平。
- 元数据：M4A 通过 `AVAssetExportSession` passthrough 重封装写入 title/artist/album/artwork/comment；WAV 追加 RIFF `LIST/INFO`（`INAM/IART/IPRD/ISFT/ICMT`）；FLAC 在 STREAMINFO 后插入 `VORBIS_COMMENT`（TITLE/ARTIST/ALBUM/COMMENT）。失败时优先保留音频文件，不因元数据丢失导出结果。

## 8. 数值稳定性与边界

- `DSPParameters.sanitized` 对每个参数做有限值与范围钳制；输入非有限值在 biquad、shaper 与引擎入口被替换为 0。
- 24 dB/oct HPF 与 LR4 分频由级联 biquad 构成，滤波器系数按实际采样率（44.1 / 48 / 96 / 192 kHz 等）计算。
- 核心测试覆盖极端参数（最大增益、最大驱动、最大 makeup、Limiter ceiling 越界请求）、NaN/Inf 输入、不同 `blockSize` 一致性、采样率 44.1/48/96/192 kHz，以及 `ExcursionLabEngine` 的 `measuredExcursionMM == nil` 约束。