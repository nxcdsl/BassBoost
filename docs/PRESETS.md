# 预设参数说明

预设定义位于 `Packages/BassBoostCore/Sources/BassBoostCore/Presets/Presets.swift`。每个预设都是独立的 `DSPParameters` 配置；“处理强度（Intensity）”不会改写预设，而是通过 `DSPParameters.scaled(by:)` 把增益、驱动、混合比、谐波量、瞬态量与压缩量按比例缩放到旁路（0% 时仅保留限制器）。

> 目标设备：**小米音响 Pro / Xiaomi Sound Party（50W 版本）**，同一款设备的两个市场名称。45 Hz 作为默认中心来自开发者主观听感观察（30 Hz 以下基本无明显有效发声、30 Hz 以上开始有明显低频响应、45 Hz 附近振膜运动最明显），**不是实测硬件参数**。

## 参数总览

- **EQ**：双级 24 dB/oct High-Pass、Low Shelf、Primary Bell（默认 45 Hz；界面中心范围 30–80 Hz）、可选 Secondary Bell、LR4 分频（默认 140–150 Hz）。
- **波形处理**：`pure` / `softSaturation` / `waveshaping` / `harmonicExcitation` / `controlledClipping`。
- **谐波激励**：H2（2f）、H3（3f）、Harmonic Mix。
- **动态**：低频频段瞬态处理、低频段压缩器、全频段压缩器、Soft Clipper、4× 真峰值限制器（始终启用）。
- **Limiter ceiling**：所有预设在 −1.0 … −1.3 dBFS 之间，保留安全余量；界面允许 −4 … −0.1 dBFS，不能关闭。

## 七个预设

### 01 · Deep Bass（violet）

自然低频增强，日常听音基线。

| 项目 | 值 |
|---|---|
| Input / Output trim | 0 / 0 dB |
| HPF | 28 Hz，Q 0.707，24 dB/oct |
| Low shelf | 82 Hz，+2.4 dB，slope 0.65 |
| Primary bell | 45 Hz，+2.2 dB，Q 1.0 |
| Secondary bell | Off |
| LR4 crossover | 140 Hz |
| Waveform | Pure（mix 0%） |
| Harmonics | H2 0.06，H3 0.03，mix 35% |
| Transient | 0 |
| Full compressor | Thr −14 dB，1.8:1，A 22 ms / R 190 ms，knee 8 dB，makeup +0.8 dB |
| Multiband | Off |
| Soft clip | Off |
| Limiter | ceiling −1.0 dBFS，release 100 ms |

### 02 · Extreme Bass（orange）

激进低频增强：45 Hz 强力提升 + 软饱和 + 低频频段压缩，增加持续低频能量并叠加谐波/软削波密度。

| 项目 | 值 |
|---|---|
| HPF | 28 Hz，Q 0.707 |
| Low shelf | 86 Hz，+5.0 dB，slope 0.8 |
| Primary bell | 45 Hz，+4.6 dB，Q 1.2 |
| LR4 crossover | 145 Hz |
| Waveform | Soft Saturation，drive 0.38，mix 38% |
| Harmonics | H2 0.24，H3 0.14，mix 55% |
| Transient | +0.12 |
| Full compressor | Thr −18 dB，3.0:1，A 10 ms / R 140 ms，knee 6 dB，makeup +5.5 dB |
| Low-band compressor | Thr −17 dB，3.2:1，A 8 ms / R 130 ms，knee 6 dB，makeup +5.5 dB |
| Soft clip | 2.2 dB，mix 30% |
| Limiter | ceiling −1.0 dBFS，release 85 ms |

### 03 · Maximum Excursion（electric，默认）

项目核心预设，目标是“在目标音箱实际允许的工作范围内尽可能增强可观察的低音振膜运动效果”，而不是最大响度。

| 项目 | 值 |
|---|---|
| HPF | 28 Hz，Q 0.72（避免把功率消耗在 30 Hz 以下） |
| Low shelf | 88 Hz，+4.2 dB，slope 0.78 |
| Primary bell | 45 Hz，+6.2 dB，Q 1.4 |
| Secondary bell | Off |
| LR4 crossover | 150 Hz |
| Waveform | Soft Saturation，drive 0.46，mix 46% |
| Harmonics | H2 0.34，H3 0.20，mix 68% |
| Transient | +0.24 |
| Full compressor | Thr −16 dB，2.8:1，A 16 ms / R 160 ms，knee 8 dB，makeup +7.0 dB |
| Low-band compressor | Thr −18 dB，3.2:1，A 10 ms / R 150 ms，knee 8 dB，makeup +8.5 dB |
| Soft clip | 2.6 dB，mix 34% |
| Limiter | ceiling −1.2 dBFS，release 80 ms |

设计权衡：

- 45 Hz 高 Q 提升集中能量，低架扩展邻域，HPF 抑制无意义的 sub-30 Hz 功率。
- 软饱和 + H2/H3 在基频之外构建 90 / 135 / 180 Hz 谐波结构；波形阶段只处理 LR4 分频后的低频段。
- 低频频段压缩与全频段压缩都配有明确 makeup，使低频 RMS 提升（示例：−12 dBFS 45 Hz 正弦输入下，低频频段能量由约 −13.5 dBFS 提升到约 −4.1 dBFS），同时限制器将输出峰值压在 −1.2 dBFS 附近。
- 未声称任何“真实冲程提升百分比”；以上是数字信号指标，机械响应取决于扬声器、箱体与保护 DSP。

### 04 · Harmonic Bass（cyan）

研究谐波激励：旁路波形失真，集中生成 90 Hz（2f）与 135 Hz（3f）谐波层。

| 项目 | 值 |
|---|---|
| HPF | 28 Hz，Q 0.707 |
| Low shelf | 85 Hz，+3.0 dB，slope 0.7 |
| Primary bell | 45 Hz，+3.4 dB，Q 1.15 |
| LR4 crossover | 130 Hz |
| Waveform | Harmonic Excitation（旁路 waveshaper；drive/mix 不参与） |
| Harmonics | H2 0.52，H3 0.34，mix 86% |
| Transient | 0 |
| Full compressor | Thr −16 dB，2.2:1，A 14 ms / R 170 ms，knee 8 dB，makeup +4.0 dB |
| Low-band compressor | Thr −18 dB，2.5:1，A 12 ms / R 150 ms，knee 6 dB，makeup +4.0 dB |
| Soft clip | Off |
| Limiter | ceiling −1.0 dBFS，release 90 ms |

### 05 · Punchy Bass（amber）

强调低频瞬态与冲击感：更高中心（55 Hz）+ 快速压缩 attack + 强瞬态量。

| 项目 | 值 |
|---|---|
| HPF | 30 Hz，Q 0.707 |
| Low shelf | 90 Hz，+3.4 dB，slope 0.72 |
| Primary bell | 55 Hz，+4.2 dB，Q 1.6 |
| Secondary bell | 110 Hz，+1.6 dB，Q 1.2 |
| LR4 crossover | 160 Hz |
| Waveform | Pure（mix 0%） |
| Harmonics | H2 0.08，H3 0.06，mix 35% |
| Transient | +0.66 |
| Full compressor | Thr −17 dB，3.5:1，A 3 ms / R 85 ms，knee 4 dB，makeup +4.5 dB |
| Low-band compressor | Thr −18 dB，3.2:1，A 2 ms / R 70 ms，knee 4 dB，makeup +3.0 dB |
| Soft clip | 1.4 dB，mix 22% |
| Limiter | ceiling −1.0 dBFS，release 60 ms |

### 06 · Distortion Bass（red）

特殊效果：故意使用非对称 waveshaper 与高驱动软削波，获得明显的饱和/失真音色与强 H2/H3 成分。

| 项目 | 值 |
|---|---|
| Input / Output trim | −4 / −1 dB |
| HPF | 30 Hz，Q 0.707 |
| Low shelf | 92 Hz，+4.0 dB，slope 0.75 |
| Primary bell | 50 Hz，+4.8 dB，Q 1.25 |
| LR4 crossover | 155 Hz |
| Waveform | Waveshaping，drive 0.50，mix 65% |
| Harmonics | H2 0.22，H3 0.24，mix 45% |
| Transient | +0.10 |
| Full compressor | Thr −20 dB，3.2:1，A 8 ms / R 130 ms，knee 5 dB，makeup +7.5 dB |
| Low-band compressor | Thr −20 dB，3.5:1，A 6 ms / R 120 ms，knee 5 dB，makeup +7.5 dB |
| Soft clip | 3.0 dB，mix 40% |
| Limiter | ceiling −1.2 dBFS，release 75 ms |

### 07 · Sound Party Optimized（lime）

针对小米音响 Pro / Xiaomi Sound Party 50W 的初始参考调音：以 45 Hz 观察为初始参考，集中 45 Hz、抑制低频以下无效功率、中等饱和与受控动态；未来可通过实测调整。

| 项目 | 值 |
|---|---|
| HPF | 29 Hz，Q 0.74 |
| Low shelf | 94 Hz，+3.6 dB，slope 0.76 |
| Primary bell | 45 Hz，+5.0 dB，Q 1.3 |
| Secondary bell | 230 Hz，−0.8 dB，Q 0.85 |
| LR4 crossover | 148 Hz |
| Waveform | Soft Saturation，drive 0.39，mix 39% |
| Harmonics | H2 0.30，H3 0.22，mix 62% |
| Transient | +0.20 |
| Full compressor | Thr −18 dB，3.0:1，A 18 ms / R 170 ms，knee 8 dB，makeup +5.0 dB |
| Low-band compressor | Thr −18 dB，3.0:1，A 10 ms / R 150 ms，knee 8 dB，makeup +5.5 dB |
| Soft clip | 2.2 dB，mix 30% |
| Limiter | ceiling −1.3 dBFS，release 85 ms |

## 处理强度（Studio Intensity）

- `0%` → `DSPParameters.scaled(by: 0)` 返回旁路（limiter 仍开启并保持预设 ceiling）。
- `> 0%` → 输入/输出增益、EQ 增益、波形 drive/mix、谐波量、瞬态、soft-clip 参数线性缩放；压缩 threshold 向 0 dB 提升最多 30 dB、ratio 向 1 缩放、makeup 按比例缩放；**limiter ceiling 永不随强度改变**。
- 预设的 `recommendedIntensity` 均为 1.0（100%）。

## 使用提示与安全边界

- 在目标设备上请从中等音量开始，逐步提高；音箱自身的保护算法可能在高电平/大冲程时主动压缩或限制输出，应用不会绕过它。
- 不要在已出现失真、破音或外壳共振时继续提高强度；Distortion Bass / Extreme Bass 尤其应降低使用强度。
- 以上数字参数只描述数字信号链，不代表测得声压级、冲程或扬声器硬件极限。