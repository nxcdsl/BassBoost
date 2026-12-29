import SwiftUI
import BassBoostCore

enum AdvancedSection: String, CaseIterable, Identifiable {
    case eq = "均衡"
    case wave = "波形"
    case dynamics = "动态"
    case analysis = "分析"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .eq: return "slider.horizontal.3"
        case .wave: return "waveform.path"
        case .dynamics: return "dial.medium"
        case .analysis: return "chart.bar.xaxis"
        }
    }
}

struct AdvancedDSPView: View {
    @EnvironmentObject private var studio: StudioModel
    @State private var section: AdvancedSection = .eq

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                pageHeader
                chainStrip
                sectionTabs
                switch section {
                case .eq:
                    EQAdvancedPanel()
                case .wave:
                    WaveAdvancedPanel()
                case .dynamics:
                    DynamicsAdvancedPanel()
                case .analysis:
                    AnalysisAdvancedPanel()
                }
                if studio.isCustomized {
                    Button {
                        studio.resetToSelectedPreset()
                    } label: {
                        Label("将全部阶段重置为 \(studio.selectedPreset.name)", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(PressureButtonStyle(tint: BBColor.amber, prominent: false))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 118)
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("高级 DSP")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("信号处理链")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(
                    text: studio.isCustomized ? "自定义" : studio.selectedPreset.name,
                    color: studio.selectedPresetAccent
                )
            }
            Text("每个处理阶段都会实时作用于离线渲染器。参数变化会在短暂防抖后重新渲染 24 秒 A/B 预览；末端的限制器永远无法旁通。")
                .font(.bbBody(12.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chainStrip: some View {
        let p = studio.parameters
        let stages: [(String, String)] = [
            ("HPF", p.highPassEnabled ? String(format: "%.0f Hz", p.highPassFrequency) : "关"),
            ("低架", p.lowShelfEnabled ? String(format: "%.0f Hz %@", p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB)) : "关"),
            ("贝尔", p.bellEnabled ? String(format: "%.0f Hz %@", p.bellFrequency, BBFormat.dbNumber(p.bellGainDB)) : "关"),
            ("LR4", String(format: "%.0f Hz", p.lowCrossoverFrequency)),
            ("波形", p.waveformMode.shortTitle),
            ("谐波", String(format: "%.0f%%", max(p.harmonic2Amount, p.harmonic3Amount) * 100)),
            ("压缩", String(format: "%.1f:1", p.compressor.ratio)),
            ("多段", p.multibandEnabled ? "开" : "关"),
            ("削波", p.softClipEnabled ? BBFormat.dbNumber(p.softClipDriveDB) : "关"),
            ("限制", BBFormat.dbNumber(p.limiter.ceilingDB))
        ]
        return VStack(alignment: .leading, spacing: 8) {
            Text("离线处理顺序")
                .font(.bbCaption(8.5))
                .tracking(1.3)
                .foregroundStyle(BBColor.textTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stage.0)
                                    .font(.bbCaption(8))
                                    .tracking(0.9)
                                    .foregroundStyle(BBColor.textTertiary)
                                Text(stage.1)
                                    .font(.bbMono(10, weight: .semibold))
                                    .foregroundStyle(index == 2 ? BBColor.orange : BBColor.textPrimary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(index == 2 ? BBColor.orange.opacity(0.10) : BBColor.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(index == 2 ? BBColor.orange.opacity(0.35) : BBColor.stroke, lineWidth: 0.8))
                            if index < stages.count - 1 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(BBColor.textTertiary)
                            }
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .glassCard(padding: 13)
    }

    private var sectionTabs: some View {
        HStack(spacing: 7) {
            ForEach(AdvancedSection.allCases) { item in
                let selected = section == item
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { section = item }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.icon)
                            .font(.system(size: 10, weight: .semibold))
                        Text(item.rawValue)
                            .font(.bbHeading(12))
                    }
                    .foregroundStyle(selected ? Color.white : BBColor.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selected ? studio.selectedPresetAccent.opacity(0.75) : BBColor.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? studio.selectedPresetAccent : BBColor.stroke, lineWidth: 0.9))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Shared slider helpers

private struct ParamSlider: View {
    let label: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    var step: Double = 0.1
    var accent: Color = BBColor.violet
    var valueText: String? = nil
    var icon: String? = nil

    var body: some View {
        ValueSlider(
            label: label,
            value: value,
            range: range,
            step: step,
            accent: accent,
            valueText: valueText ?? String(format: "%.2f", value.wrappedValue),
            icon: icon,
            compact: true
        )
    }
}

private struct StageToggle: View {
    let title: String
    let subtitle: String
    let isOn: Binding<Bool>
    let accent: Color

    var body: some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.bbHeading(13))
                    .foregroundStyle(BBColor.textPrimary)
                Text(subtitle)
                    .font(.bbCaption(9.5))
                    .foregroundStyle(BBColor.textTertiary)
            }
        }
        .tint(accent)
    }
}

// MARK: - EQ panel

private struct EQAdvancedPanel: View {
    @EnvironmentObject private var studio: StudioModel

    private var accent: Color { studio.selectedPresetAccent }

    private func dbl(_ keyPath: WritableKeyPath<DSPParameters, Double>) -> Binding<Double> {
        Binding(
            get: { studio.parameters[keyPath: keyPath] },
            set: { newValue in
                var p = studio.parameters
                p[keyPath: keyPath] = newValue
                studio.parameters = p.sanitized
            }
        )
    }

    private func flag(_ keyPath: WritableKeyPath<DSPParameters, Bool>) -> Binding<Bool> {
        Binding(
            get: { studio.parameters[keyPath: keyPath] },
            set: { newValue in
                var p = studio.parameters
                p[keyPath: keyPath] = newValue
                studio.parameters = p.sanitized
            }
        )
    }

    var body: some View {
        let p = studio.parameters
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "分频", title: "幅频响应", trailing: "20–500 Hz")
                EQCurveView(parameters: p, sampleRate: studio.currentTrack?.sampleRate ?? 44100, accent: accent)
                HStack(spacing: 6) {
                    StatusBadge(text: p.highPassEnabled ? "HPF \(String(format: "%.0f Hz", p.highPassFrequency))" : "HPF 关闭", color: BBColor.cyan)
                    StatusBadge(text: "低架 \(String(format: "%.0f Hz", p.lowShelfFrequency)) \(BBFormat.dbNumber(p.lowShelfGainDB))", color: BBColor.electric)
                    StatusBadge(text: "Bell \(String(format: "%.1f Hz", p.bellFrequency)) \(BBFormat.dbNumber(p.bellGainDB))", color: BBColor.orange)
                }
                NoticeBanner(text: "橙色标记表示主 Bell 的中心频率。默认中心为 45 Hz；收窄 Q 可集中作用于该频率，放宽 Q 则会让能量分布到 30–80 Hz。曲线由实际双二阶滤波器系数计算得出。")
            }

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 1–2", title: "高通与低架滤波", trailing: "30–80 Hz 塑形")
                StageToggle(
                    title: "高通滤波器 · 24 dB/oct",
                    subtitle: "两级级联 RBJ 双二阶滤波器，用于清除 30 Hz 以下的次声能量。",
                    isOn: flag(\.highPassEnabled),
                    accent: accent
                )
                ParamSlider(label: "HPF 截止频率", value: dbl(\.highPassFrequency), range: 20 ... 80, step: 0.5, accent: BBColor.cyan, valueText: String(format: "%.1f Hz", p.highPassFrequency), icon: "arrow.down.to.line")
                ParamSlider(label: "HPF Q 值", value: dbl(\.highPassQ), range: 0.4 ... 1.5, step: 0.01, accent: BBColor.cyan, valueText: String(format: "%.2f", p.highPassQ), icon: "scope")
                Divider().background(BBColor.stroke)
                StageToggle(
                    title: "低架滤波器",
                    subtitle: "在转折频率以下提供宽频提升；斜率决定它向 Bell 滤波器过渡的快慢。",
                    isOn: flag(\.lowShelfEnabled),
                    accent: accent
                )
                ParamSlider(label: "低架频率", value: dbl(\.lowShelfFrequency), range: 50 ... 140, step: 0.5, accent: BBColor.electric, valueText: String(format: "%.1f Hz", p.lowShelfFrequency), icon: "waveform.path")
                ParamSlider(label: "低架增益", value: dbl(\.lowShelfGainDB), range: 0 ... 9, step: 0.1, accent: BBColor.electric, valueText: BBFormat.dbNumber(p.lowShelfGainDB) + " dB", icon: "plus.circle")
                ParamSlider(label: "低架斜率", value: dbl(\.lowShelfSlope), range: 0.4 ... 1.2, step: 0.01, accent: BBColor.electric, valueText: String(format: "%.2f", p.lowShelfSlope), icon: "triangle")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 3", title: "主 Bell · 45 Hz", trailing: String(format: "带宽 ≈ %.0f Hz", p.bellFrequency / max(p.bellQ, 0.01)))
                StageToggle(
                    title: "主 Bell（Bell 1）",
                    subtitle: "主要的频率选择性驱动控制，默认中心频率为 45 Hz。",
                    isOn: flag(\.bellEnabled),
                    accent: accent
                )
                ParamSlider(label: "中心频率", value: dbl(\.bellFrequency), range: PresetLibrary.centerFrequencyRange, step: 0.5, accent: BBColor.orange, valueText: String(format: "%.1f Hz", p.bellFrequency), icon: "scope")
                ParamSlider(label: "增益", value: dbl(\.bellGainDB), range: 0 ... 9, step: 0.1, accent: BBColor.orange, valueText: BBFormat.dbNumber(p.bellGainDB) + " dB", icon: "plus.circle")
                ParamSlider(label: "Q / 带宽", value: dbl(\.bellQ), range: 0.4 ... 4.0, step: 0.01, accent: BBColor.orange, valueText: String(format: "Q %.2f", p.bellQ), icon: "arrow.left.and.right")
                HStack(spacing: 8) {
                    ChipButton(title: "回到 45 Hz", isSelected: abs(p.bellFrequency - 45) < 0.26, tint: BBColor.orange) {
                        studio.setCenterFrequency(45)
                    }
                    ChipButton(title: "窄带 · Q 2.4", isSelected: abs(p.bellQ - 2.4) < 0.03, tint: BBColor.electric) {
                        var np = studio.parameters
                        np.bellQ = 2.4
                        studio.parameters = np.sanitized
                    }
                    ChipButton(title: "宽带 · Q 0.8", isSelected: abs(p.bellQ - 0.8) < 0.03, tint: BBColor.electric) {
                        var np = studio.parameters
                        np.bellQ = 0.8
                        studio.parameters = np.sanitized
                    }
                }
                Text("近似 −3 dB 带宽为 f₀ / Q。较低的 Q 会同时抬升邻近低音；较高的 Q 更集中作用于 45 Hz，通常需要更高增益才能获得相同的听感量感。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 4", title: "次 Bell 与分频", trailing: "立体声联动")
                StageToggle(
                    title: "次 Bell（Bell 2）",
                    subtitle: "可选的第二频段，用于塑造中低频轮廓或抑制谐振。",
                    isOn: flag(\.bell2Enabled),
                    accent: accent
                )
                ParamSlider(label: "频率", value: dbl(\.bell2Frequency), range: 80 ... 420, step: 1, accent: BBColor.cyan, valueText: String(format: "%.0f Hz", p.bell2Frequency))
                ParamSlider(label: "增益", value: dbl(\.bell2GainDB), range: -8 ... 8, step: 0.1, accent: BBColor.cyan, valueText: BBFormat.dbNumber(p.bell2GainDB) + " dB")
                ParamSlider(label: "Q", value: dbl(\.bell2Q), range: 0.4 ... 4.0, step: 0.01, accent: BBColor.cyan, valueText: String(format: "Q %.2f", p.bell2Q))
                Divider().background(BBColor.stroke)
                ParamSlider(label: "LR4 分频点", value: dbl(\.lowCrossoverFrequency), range: 90 ... 240, step: 1, accent: BBColor.lime, valueText: String(format: "%.0f Hz", p.lowCrossoverFrequency), icon: "arrow.triangle.branch")
                Text("Linkwitz-Riley 四阶分频（每侧两级级联 Butterworth 滤波器）。只有 \(String(format: "%.0f", p.lowCrossoverFrequency)) Hz 以下的低频段会经过波形塑形、谐波生成、瞬态设计与多段压缩；高频段随后以相位一致的方式重新合并。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "增益分级", title: "输入与输出增益", trailing: "dBFS")
                ParamSlider(label: "输入增益", value: dbl(\.inputGainDB), range: -12 ... 12, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.inputGainDB) + " dB", icon: "arrow.down.right")
                ParamSlider(label: "输出增益", value: dbl(\.outputGainDB), range: -12 ... 6, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.outputGainDB) + " dB", icon: "arrow.up.right")
                Text("当预设的失真把信号过度驱入限制器时，可用此项调节。降低输入增益会减少送入波形整形器的电平；限制器上限保持不变。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)
        }
    }
}

// MARK: - Wave panel

private struct WaveAdvancedPanel: View {
    @EnvironmentObject private var studio: StudioModel

    private var accent: Color { studio.selectedPresetAccent }

    private func dbl(_ keyPath: WritableKeyPath<DSPParameters, Double>) -> Binding<Double> {
        Binding(
            get: { studio.parameters[keyPath: keyPath] },
            set: { newValue in
                var p = studio.parameters
                p[keyPath: keyPath] = newValue
                studio.parameters = p.sanitized
            }
        )
    }

    private struct StudyRow: Identifiable {
        let id: String
        let mode: WaveformMode
        let metrics: WaveformMetrics
    }

    private var studyRows: [StudyRow] {
        let p = studio.parameters
        let drive = p.waveformDrive
        return WaveformMode.allCases.map { mode in
            let metrics = WaveformLab.analyze(
                frequency: 45,
                sampleRate: 44100,
                mode: mode,
                drive: mode == .pure ? 0 : max(drive, 0.0001),
                mix: mode == .pure ? 0 : 1.0,
                amplitude: 0.5
            )
            return StudyRow(id: mode.rawValue, mode: mode, metrics: metrics)
        }
    }

    var body: some View {
        let p = studio.parameters
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 5 · 波形处理", title: "低频段传递曲线", trailing: p.waveformMode.shortTitle)
                Text("五种波形类型都只作用于分离后的低频段。先选择波形，再设置驱动（推入曲线的力度）与混合（频段内的干/湿比例）。")
                    .font(.bbBody(12))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 7) {
                    ForEach(WaveformMode.allCases) { mode in
                        let selected = p.waveformMode == mode
                        Button {
                            var np = studio.parameters
                            np.waveformMode = mode
                            studio.parameters = np.sanitized
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                ZStack {
                                    Circle()
                                        .stroke(selected ? accent : BBColor.strokeStrong, lineWidth: 1.4)
                                        .frame(width: 18, height: 18)
                                    if selected {
                                        Circle().fill(accent).frame(width: 9, height: 9)
                                    }
                                }
                                .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mode.title)
                                        .font(.bbHeading(13))
                                        .foregroundStyle(selected ? BBColor.textPrimary : BBColor.textSecondary)
                                    Text(mode.detail)
                                        .font(.bbCaption(10))
                                        .foregroundStyle(BBColor.textTertiary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(selected ? accent.opacity(0.10) : BBColor.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(selected ? accent.opacity(0.5) : BBColor.stroke, lineWidth: 0.9))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if p.waveformMode == .harmonicExcitation {
                    NoticeBanner(text: "谐波激励会绕过波形整形器，直接从低频段合成 2 次/3 次谐波。此模式下「驱动」无效，请调整下方的谐波量。", icon: "info.circle", tint: BBColor.cyan)
                } else if p.waveformMode == .pure {
                    NoticeBanner(text: "纯正弦通路保持低频段线性：驱动与混合参数会被忽略。", icon: "info.circle", tint: BBColor.cyan)
                }
                ParamSlider(label: "驱动", value: dbl(\.waveformDrive), range: 0 ... 1, step: 0.01, accent: accent, valueText: String(format: "%.2f", p.waveformDrive), icon: "flame")
                ParamSlider(label: "干 / 湿混合", value: dbl(\.waveformMix), range: 0 ... 1, step: 0.01, accent: accent, valueText: BBFormat.percent(p.waveformMix * 100), icon: "slider.horizontal.2.square")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 6", title: "谐波激励", trailing: "45 → 90 / 135 / 180 Hz")
                ParamSlider(label: "2 次谐波 · 基频 45 Hz 时为 90 Hz", value: dbl(\.harmonic2Amount), range: 0 ... 1, step: 0.01, accent: BBColor.cyan, valueText: String(format: "%.2f", p.harmonic2Amount), icon: "2.circle")
                ParamSlider(label: "3 次谐波 · 基频 45 Hz 时为 135 Hz", value: dbl(\.harmonic3Amount), range: 0 ... 1, step: 0.01, accent: BBColor.orange, valueText: String(format: "%.2f", p.harmonic3Amount), icon: "3.circle")
                ParamSlider(label: "谐波混合", value: dbl(\.harmonicMix), range: 0 ... 1, step: 0.01, accent: accent, valueText: BBFormat.percent(p.harmonicMix * 100), icon: "wave.3.right")
                Text("H2 由 x² 结合隔直器生成；H3 使用有界输入下的切比雪夫项 4x³ − 3x；H4 为 180 Hz 分量，在整形器启用时由其间接生成。谐波阶段为叠加式处理，始终去除直流。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(eyebrow: "波形实验室 · 45 Hz", title: "波形对比", trailing: String(format: "驱动 %.2f · 湿声 100%%", max(p.waveformDrive, 0.0001)))
                Text("每一行都只将稳定的 45 Hz 正弦波（幅度 0.5，44.1 kHz）送入对应波形曲线。基频与驱动相同，仅波形形状不同。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    HStack {
                        Text("波形")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("RMS")
                            .frame(width: 44, alignment: .trailing)
                        Text("波峰因数")
                            .frame(width: 42, alignment: .trailing)
                        Text("THD")
                            .frame(width: 44, alignment: .trailing)
                    }
                    .font(.bbCaption(8))
                    .tracking(0.7)
                    .foregroundStyle(BBColor.textTertiary)
                    .padding(.bottom, 6)

                    ForEach(studyRows) { row in
                        let peak = row.metrics.peakLinear
                        let rms = max(row.metrics.rmsLinear, 1e-9)
                        let crest = 20 * log10(max(peak / rms, 1e-9))
                        let h1 = max(row.metrics.harmonicMagnitudes.first ?? 0, 1e-9)
                        let h2 = row.metrics.harmonicMagnitudes.indices.contains(1) ? row.metrics.harmonicMagnitudes[1] : 0
                        let h3 = row.metrics.harmonicMagnitudes.indices.contains(2) ? row.metrics.harmonicMagnitudes[2] : 0
                        VStack(spacing: 6) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.mode.shortTitle)
                                        .font(.bbHeading(12))
                                        .foregroundStyle(row.mode == p.waveformMode ? accent : BBColor.textPrimary)
                                    Text("H2 \(String(format: "%+.1f", linearToDB(h2 / h1))) · H3 \(String(format: "%+.1f", linearToDB(h3 / h1))) dB")
                                        .font(.bbMono(8.5, weight: .medium))
                                        .foregroundStyle(BBColor.textTertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(String(format: "%.1f", linearToDB(rms)))
                                    .frame(width: 44, alignment: .trailing)
                                Text(String(format: "%.1f", crest))
                                    .frame(width: 42, alignment: .trailing)
                                Text(String(format: "%.1f%%", row.metrics.thdPercent))
                                    .frame(width: 44, alignment: .trailing)
                            }
                            .font(.bbMono(10.5, weight: .semibold))
                            .foregroundStyle(BBColor.textPrimary)
                            // RMS + crest micro bars give the table a visual rhythm.
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(BBColor.surfaceSoft)
                                    Capsule()
                                        .fill(LinearGradient(colors: [accent, BBColor.orange], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(4, geo.size.width * CGFloat(min(max((crest - 0) / 6, 0.03), 1))))
                                }
                            }
                            .frame(height: 3)
                        }
                        .padding(.vertical, 9)
                        if row.id != studyRows.last?.id {
                            Divider().background(BBColor.stroke)
                        }
                    }
                }
                NoticeBanner(text: "RMS、波峰因数与 THD 仅描述这一数字波形整形阶段，并不能确定哪种波形会产生最大的真实振膜位移——那取决于扬声器、箱体与保护 DSP，且此处未连接任何机械传感器。", icon: "exclamationmark.triangle", tint: BBColor.amber)
            }
            .glassCard(padding: 15)
        }
    }
}

// MARK: - Dynamics panel

private struct DynamicsAdvancedPanel: View {
    @EnvironmentObject private var studio: StudioModel

    private var accent: Color { studio.selectedPresetAccent }

    private func dbl(_ keyPath: WritableKeyPath<DSPParameters, Double>) -> Binding<Double> {
        Binding(
            get: { studio.parameters[keyPath: keyPath] },
            set: { newValue in
                var p = studio.parameters
                p[keyPath: keyPath] = newValue
                studio.parameters = p.sanitized
            }
        )
    }

    private func flag(_ keyPath: WritableKeyPath<DSPParameters, Bool>) -> Binding<Bool> {
        Binding(
            get: { studio.parameters[keyPath: keyPath] },
            set: { newValue in
                var p = studio.parameters
                p[keyPath: keyPath] = newValue
                studio.parameters = p.sanitized
            }
        )
    }

    var body: some View {
        let p = studio.parameters
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 9", title: "全频段压缩器", trailing: String(format: "%.1f:1 · %@", p.compressor.ratio, BBFormat.dbNumber(p.compressor.makeupDB)) + " 补偿")
                StageToggle(
                    title: "压缩器",
                    subtitle: "立体声联动的 RMS 风格峰值检测器，带软拐点。可收敛过宽的峰值，让持续低频更靠前。",
                    isOn: flag(\.compressor.enabled),
                    accent: accent
                )
                ParamSlider(label: "阈值", value: dbl(\.compressor.thresholdDB), range: -36 ... 0, step: 0.5, accent: accent, valueText: BBFormat.dbNumber(p.compressor.thresholdDB) + " dB", icon: "minus.circle")
                ParamSlider(label: "压缩比", value: dbl(\.compressor.ratio), range: 1 ... 8, step: 0.1, accent: accent, valueText: String(format: "%.1f : 1", p.compressor.ratio), icon: "divide.circle")
                ParamSlider(label: "启动时间", value: dbl(\.compressor.attackMs), range: 1 ... 60, step: 0.5, accent: BBColor.cyan, valueText: String(format: "%.1f ms", p.compressor.attackMs), icon: "timer")
                ParamSlider(label: "释放时间", value: dbl(\.compressor.releaseMs), range: 20 ... 400, step: 1, accent: BBColor.cyan, valueText: String(format: "%.0f ms", p.compressor.releaseMs), icon: "timer.circle")
                ParamSlider(label: "拐点", value: dbl(\.compressor.kneeDB), range: 0 ... 18, step: 0.5, accent: accent, valueText: String(format: "%.1f dB", p.compressor.kneeDB), icon: "curve")
                ParamSlider(label: "补偿增益", value: dbl(\.compressor.makeupDB), range: 0 ... 14, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.compressor.makeupDB) + " dB", icon: "plus.circle")
                NoticeBanner(text: "自动补偿已被刻意关闭。提高补偿或降低阈值虽然会提升低频段 RMS，但也会消耗动态余量：请依据「分析」中的低频能量与峰值数据判断结果，而不要只看响度。", icon: "info.circle", tint: BBColor.textSecondary)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 8", title: "多段低频压缩器", trailing: p.multibandEnabled ? "仅低频段" : "已旁通")
                StageToggle(
                    title: "多段处理",
                    subtitle: "仅压缩 LR4 分频点以下的频段，再与未处理的高频段合并。",
                    isOn: flag(\.multibandEnabled),
                    accent: accent
                )
                StageToggle(
                    title: "低频段压缩器",
                    subtitle: "快速启动 / 中等释放，使波形处理级的输出更紧实。",
                    isOn: flag(\.lowBandCompressor.enabled),
                    accent: accent
                )
                ParamSlider(label: "阈值", value: dbl(\.lowBandCompressor.thresholdDB), range: -36 ... 0, step: 0.5, accent: BBColor.cyan, valueText: BBFormat.dbNumber(p.lowBandCompressor.thresholdDB) + " dB")
                ParamSlider(label: "压缩比", value: dbl(\.lowBandCompressor.ratio), range: 1 ... 8, step: 0.1, accent: BBColor.cyan, valueText: String(format: "%.1f : 1", p.lowBandCompressor.ratio))
                ParamSlider(label: "启动时间", value: dbl(\.lowBandCompressor.attackMs), range: 0.5 ... 40, step: 0.5, accent: accent, valueText: String(format: "%.1f ms", p.lowBandCompressor.attackMs))
                ParamSlider(label: "释放时间", value: dbl(\.lowBandCompressor.releaseMs), range: 20 ... 400, step: 1, accent: accent, valueText: String(format: "%.0f ms", p.lowBandCompressor.releaseMs))
                ParamSlider(label: "拐点", value: dbl(\.lowBandCompressor.kneeDB), range: 0 ... 18, step: 0.5, accent: accent, valueText: String(format: "%.1f dB", p.lowBandCompressor.kneeDB))
                ParamSlider(label: "补偿增益", value: dbl(\.lowBandCompressor.makeupDB), range: 0 ... 14, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.lowBandCompressor.makeupDB) + " dB")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 7 与 10", title: "瞬态与软削波", trailing: "低频段 / 全频段")
                ParamSlider(label: "瞬态量", value: dbl(\.transientAmount), range: -1 ... 1, step: 0.01, accent: BBColor.orange, valueText: String(format: "%+.2f", p.transientAmount), icon: "bolt")
                Text("正值会强化每次低频起音的起始周期以增加冲击感；负值会圆滑起音并偏向持续段。仅作用于低频段。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                Divider().background(BBColor.stroke)
                StageToggle(
                    title: "软削波器",
                    subtitle: "全频段压缩器之后的平滑 tanh 式上限整形，可增加密度，但也会增加谐波。",
                    isOn: flag(\.softClipEnabled),
                    accent: accent
                )
                ParamSlider(label: "软削波驱动", value: dbl(\.softClipDriveDB), range: 0 ... 6, step: 0.1, accent: BBColor.orange, valueText: BBFormat.dbNumber(p.softClipDriveDB) + " dB", icon: "flame")
                ParamSlider(label: "干 / 湿混合", value: dbl(\.softClipMix), range: 0 ... 1, step: 0.01, accent: BBColor.orange, valueText: BBFormat.percent(p.softClipMix * 100))
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "阶段 11 · 最终", title: "真峰值限制器", trailing: "始终开启")
                NoticeBanner(text: "限制器在此编辑器中无法关闭。它使用 4× 三次插值检测采样间峰值，采用瞬时启动与指数释放，最后对输出采样进行钳位。上限最高为 −0.1 dBFS。", icon: "lock.shield", tint: BBColor.green)
                ParamSlider(label: "上限", value: dbl(\.limiter.ceilingDB), range: -4 ... -0.1, step: 0.05, accent: BBColor.lime, valueText: BBFormat.dbNumber(p.limiter.ceilingDB, digits: 2) + " dBFS", icon: "arrow.down.to.line")
                ParamSlider(label: "释放时间", value: dbl(\.limiter.releaseMs), range: 20 ... 300, step: 1, accent: BBColor.lime, valueText: String(format: "%.0f ms", p.limiter.releaseMs), icon: "timer")
                Text("保留余量：「最大冲程」与「Sound Party 优化」预设的上限设在约 −1.2 至 −1.3 dBFS。降低上限会牺牲少量驱动电平，但能给目标音箱自身的保护 DSP 留出更大空间，减少其提前介入。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)
        }
    }
}

// MARK: - Analysis panel

private struct AnalysisAdvancedPanel: View {
    @EnvironmentObject private var studio: StudioModel

    private var accent: Color { studio.selectedPresetAccent }

    var body: some View {
        let m = studio.metrics
        let hasData = m.frameCount > 0
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "输入分析", title: "整文件数字指标", trailing: hasData ? "\(Int(m.sampleRate)) Hz" : "无文件")
                if studio.isAnalyzing {
                    HStack(spacing: 9) {
                        ProgressView().tint(BBColor.orange)
                        Text("分析中 \(Int(studio.analysisProgress * 100))% · 流式 FFT，内存受限")
                            .font(.bbBody(12))
                            .foregroundStyle(BBColor.textSecondary)
                    }
                    ProgressView(value: studio.analysisProgress).tint(BBColor.orange)
                } else if hasData {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("基频")
                                .font(.bbCaption(8.5))
                                .tracking(1.1)
                                .foregroundStyle(BBColor.textTertiary)
                            Text(BBFormat.hzDecimal(m.fundamentalHz))
                                .font(.bbMono(26, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("低频占比")
                                .font(.bbCaption(8.5))
                                .tracking(1.1)
                                .foregroundStyle(BBColor.textTertiary)
                            Text(BBFormat.percent(m.lowFrequencyShare * 100, digits: 1))
                                .font(.bbMono(26, weight: .bold))
                                .foregroundStyle(BBColor.orange)
                        }
                        Spacer(minLength: 0)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        MetricTile(label: "峰值", value: BBFormat.dbNumber(m.peakDBFS), unit: "dBFS", accent: BBColor.orange, icon: "arrow.up.to.line")
                        MetricTile(label: "RMS", value: BBFormat.dbNumber(m.rmsDBFS), unit: "dBFS", accent: accent, icon: "waveform")
                        MetricTile(label: "波峰因数", value: BBFormat.dbNumber(m.crestFactorDB), unit: "dB", accent: BBColor.cyan, icon: "arrow.up.and.down")
                        MetricTile(label: "真峰值估算", value: BBFormat.dbNumber(m.truePeakEstimateDBFS), unit: "dBFS", accent: BBColor.green, icon: "shield.lefthalf.filled")
                        MetricTile(label: "THD 估算", value: BBFormat.percent(m.thdEstimatePercent, digits: 1), accent: BBColor.amber, icon: "wave.3.right")
                        MetricTile(label: "低频段 RMS", value: BBFormat.dbNumber(m.lowBandEnergyDBFS), unit: "dBFS", accent: BBColor.orange, icon: "speaker.wave.1")
                    }
                    Text("整文件：\(m.frameCount) 帧 · \(BBFormat.time(m.durationSeconds)) · \(m.channelCount == 1 ? "单声道源混合为立体声" : "\(m.channelCount) 声道混合为立体声")。所有指标均为数字域计算，未测量声学响应。")
                        .font(.bbBody(11))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    EmptyStateView(
                        icon: "chart.bar.xaxis",
                        title: "尚未分析",
                        message: "请在工作台导入一首音频。每个文件会分析一次，报告整文件的峰值、RMS、波峰因数、THD、谐波结构及六个低频频段。"
                    )
                }
            }
            .glassCard(padding: 15)

            if hasData {
                bandEnergyCard(m)
                harmonicDistributionCard(m)
            }
            comparisonCard
        }
    }

    private func bandEnergyCard(_ m: AudioMetrics) -> some View {
        let maxEnergy = m.bandEnergies.map { $0.energyDBFS }.max() ?? -60
        let floorRef = min(-60, maxEnergy - 30)
        return VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "频率能量", title: "20–150 Hz 分频段", trailing: "dBFS · 占比")
            ForEach(m.bandEnergies) { band in
                let isFocus = band.id == "40-50"
                let level = ((band.energyDBFS - floorRef) / 30).clamped(to: 0 ... 1)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(band.label)
                            .font(.bbMono(11, weight: .semibold))
                            .foregroundStyle(isFocus ? BBColor.orange : BBColor.textPrimary)
                            .frame(width: 54, alignment: .leading)
                        Text("Hz")
                            .font(.bbCaption(8.5))
                            .foregroundStyle(BBColor.textTertiary)
                            .frame(width: 18, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(BBColor.surfaceSoft)
                                Capsule()
                                    .fill(isFocus ? BBColor.orange : studio.selectedPresetAccent.opacity(0.85))
                                    .frame(width: max(4, geo.size.width * CGFloat(level)))
                                    .shadow(color: (isFocus ? BBColor.orange : studio.selectedPresetAccent).opacity(0.35), radius: 4)
                            }
                        }
                        .frame(height: 7)
                        Text(BBFormat.dbNumber(band.energyDBFS)
                            .replacingOccurrences(of: "−", with: "−"))
                            .font(.bbMono(10.5, weight: .semibold))
                            .foregroundStyle(isFocus ? BBColor.orange : BBColor.textPrimary)
                            .frame(width: 46, alignment: .trailing)
                        Text(BBFormat.percent(band.share * 100, digits: 1))
                            .font(.bbMono(9.5, weight: .medium))
                            .foregroundStyle(BBColor.textTertiary)
                            .frame(width: 46, alignment: .trailing)
                    }
                    if isFocus {
                        Text("45 Hz 研究频段")
                            .font(.bbCaption(8.5))
                            .foregroundStyle(BBColor.orange.opacity(0.85))
                            .padding(.leading, 62)
                    }
                }
                .padding(.vertical, 1)
            }
            NoticeBanner(text: "为便于阅读，条形图刻度范围为 \(String(format: "%.0f", floorRef)) 至 \(String(format: "%.0f", floorRef + 30)) dBFS。40–50 Hz 频段包含默认的 45 Hz 中心频率；占比相对于 20 Hz–20 kHz 总功率计算。")
        }
        .glassCard(padding: 15)
    }

    private func harmonicDistributionCard(_ m: AudioMetrics) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "谐波分布", title: "基频与泛音", trailing: "相对 dB · 电平 dBFS")
            HarmonicBarsView(harmonics: m.harmonics, accent: studio.selectedPresetAccent)
            HStack(spacing: 7) {
                ForEach(m.harmonics.prefix(4)) { h in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(h.label)
                            .font(.bbCaption(8.5))
                            .foregroundStyle(BBColor.textTertiary)
                        Text(BBFormat.hz(h.frequencyHz))
                            .font(.bbMono(10, weight: .semibold))
                            .foregroundStyle(BBColor.textPrimary)
                        Text(BBFormat.dbNumber(h.levelDBFS) + " dBFS")
                            .font(.bbMono(8, weight: .medium))
                            .foregroundStyle(BBColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.8))
                }
            }
            Text("谐波由平均频谱在检测到的基频整数倍处估算。45 Hz 基频对应的分音位于 90、135、180、225 和 270 Hz。")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 15)
    }

    private var comparisonCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "处理对比", title: "原声 → 处理后预览", trailing: studio.previewPair == nil ? "无预览" : "24 秒片段")
            if let after = studio.previewProcessedMetrics, studio.metrics.frameCount > 0 {
                let before = studio.metrics
                VStack(spacing: 0) {
                    comparisonHeader
                    comparisonRow("低频段 RMS", BBFormat.dbNumber(before.lowBandEnergyDBFS), BBFormat.dbNumber(after.lowBandEnergyDBFS), tint: BBColor.orange)
                    comparisonRow("全频段 RMS", BBFormat.dbNumber(before.rmsDBFS), BBFormat.dbNumber(after.rmsDBFS), tint: studio.selectedPresetAccent)
                    comparisonRow("采样峰值", BBFormat.dbNumber(before.peakDBFS), BBFormat.dbNumber(after.peakDBFS), tint: BBColor.cyan)
                    comparisonRow("真峰值估算", BBFormat.dbNumber(before.truePeakEstimateDBFS), BBFormat.dbNumber(after.truePeakEstimateDBFS), tint: BBColor.green)
                    comparisonRow("波峰因数", BBFormat.dbNumber(before.crestFactorDB), BBFormat.dbNumber(after.crestFactorDB), tint: BBColor.amber)
                    comparisonRow("THD 估算", BBFormat.percent(before.thdEstimatePercent, digits: 1), BBFormat.percent(after.thdEstimatePercent, digits: 1), tint: BBColor.pink, last: true)
                }
                NoticeBanner(text: "“原声”按整个输入文件测量；“处理后”按当前处理链渲染的 24 秒预览片段测量。两者片段不同，因此对比时请关注变化方向，而非小数精度。导出完成后的文件再次导入时，会重新分析其自身数据。", icon: "info.circle", tint: BBColor.textSecondary)
            } else {
                Text("载入音频并完成预览链渲染后，这里会显示对比结果。")
                    .font(.bbBody(12))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 15)
    }

    private var comparisonHeader: some View {
        HStack {
            Text("指标").frame(maxWidth: .infinity, alignment: .leading)
            Text("原声").frame(width: 60, alignment: .trailing)
            Text("处理后").frame(width: 60, alignment: .trailing)
        }
        .font(.bbCaption(8.5))
        .tracking(1.0)
        .foregroundStyle(BBColor.textTertiary)
        .padding(.bottom, 7)
    }

    private func comparisonRow(_ label: String, _ before: String, _ after: String, tint: Color, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(.bbBody(12))
                    .foregroundStyle(BBColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(before)
                    .font(.bbMono(10.5, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
                    .frame(width: 60, alignment: .trailing)
                Text(after)
                    .font(.bbMono(11, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 60, alignment: .trailing)
            }
            .padding(.vertical, 8)
            if !last {
                Divider().background(BBColor.stroke)
            }
        }
    }
}