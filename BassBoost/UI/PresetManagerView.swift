import SwiftUI
import BassBoostCore

struct PresetManagerView: View {
    @EnvironmentObject private var studio: StudioModel
    @State private var expandedID: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                contextCard
                ForEach(PresetLibrary.all) { preset in
                    presetCard(preset)
                }
                footnote
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 118)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("预设管理")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("七种独立音色")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "目标设备 · 50 W", color: BBColor.orange, icon: "speaker.wave.2")
            }
            Text("每个预设都是一套完整且独立的 DSP 配置。加载后会替换所有处理阶段；工作台的「处理强度」会在不改写预设保存值的前提下缩放整套参数。")
                .font(.bbBody(12.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var contextCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.3.fill")
                    .foregroundStyle(BBColor.orange)
                Text("参考设备")
                    .font(.bbHeading(14))
                    .foregroundStyle(BBColor.textPrimary)
            }
            Text(PresetLibrary.targetDeviceName)
                .font(.bbMono(12, weight: .semibold))
                .foregroundStyle(BBColor.orange)
            Text("默认中心频率 45 Hz 来自开发者的主观听感观察：30 Hz 以下几乎没有有效输出，30 Hz 以上低频更清晰，45 Hz 附近振膜运动最明显。这些观察只是调音起点，并非实测硬件参数。同一款设备在中国大陆销售名为 小米音响 Pro，海外名为 Xiaomi Sound Party；本项目中的两个名称均指 50 W 版本。")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            NoticeBanner(text: "是否在你的设备上实测过？可在工作台或高级 DSP 中调整主钟形滤波器（Bell）的中心频率。所有预设均不声称经过实测的冲程增益。", icon: "ruler", tint: BBColor.amber)
        }
        .glassCard(padding: 15)
    }

    private func presetCard(_ preset: BassPreset) -> some View {
        let accent = Color.accent(named: preset.accent)
        let active = preset.id == studio.selectedPreset.id
        let p = preset.parameters
        let expanded = expandedID == preset.id
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                Text(preset.number)
                    .font(.bbMono(19, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 42, height: 42)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(accent.opacity(0.3), lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(preset.name)
                            .font(.bbTitle(20))
                            .foregroundStyle(BBColor.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        if active {
                            StatusBadge(text: studio.isCustomized ? "当前 · 已编辑" : "当前使用", color: accent, icon: "checkmark")
                        }
                    }
                    Text(preset.tagline)
                        .font(.bbBody(12))
                        .foregroundStyle(accent)
                    Text(preset.description)
                        .font(.bbBody(12))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 6) {
                StatusBadge(text: String(format: "钟形 %.1f Hz", p.bellFrequency), color: BBColor.orange)
                StatusBadge(text: p.waveformMode.shortTitle, color: BBColor.cyan)
                StatusBadge(text: "上限 \(BBFormat.dbNumber(p.limiter.ceilingDB)) dB", color: BBColor.green)
            }

            ParameterBars(bars: p.summaryBars, accent: accent)

            Text(preset.note)
                .font(.bbBody(11))
                .foregroundStyle(BBColor.textTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if expanded {
                VStack(alignment: .leading, spacing: 7) {
                    InfoRow(label: "输入 / 输出增益", value: "\(BBFormat.dbNumber(p.inputGainDB)) / \(BBFormat.dbNumber(p.outputGainDB)) dB")
                    InfoRow(label: "高通滤波", value: p.highPassEnabled ? String(format: "%.1f Hz · Q %.2f · 24 dB/oct", p.highPassFrequency, p.highPassQ) : "关闭")
                    InfoRow(label: "低架滤波", value: p.lowShelfEnabled ? String(format: "%.1f Hz · %@ dB · 斜率 %.2f", p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB), p.lowShelfSlope) : "关闭")
                    InfoRow(label: "主钟形滤波", value: String(format: "%.1f Hz · %@ dB · Q %.2f", p.bellFrequency, BBFormat.dbNumber(p.bellGainDB), p.bellQ))
                    InfoRow(label: "次钟形滤波", value: p.bell2Enabled ? String(format: "%.0f Hz · %@ dB · Q %.2f", p.bell2Frequency, BBFormat.dbNumber(p.bell2GainDB), p.bell2Q) : "关闭")
                    InfoRow(label: "LR4 分频", value: String(format: "%.0f Hz", p.lowCrossoverFrequency))
                    InfoRow(label: "波形处理", value: "\(p.waveformMode.title) · 驱动 \(String(format: "%.2f", p.waveformDrive)) · 混合 \(BBFormat.percent(p.waveformMix * 100))")
                    InfoRow(label: "谐波", value: String(format: "H2 %.2f · H3 %.2f · 混合 %.0f%%", p.harmonic2Amount, p.harmonic3Amount, p.harmonicMix * 100))
                    InfoRow(label: "瞬态", value: String(format: "%+.2f", p.transientAmount))
                    InfoRow(label: "全频段压缩器", value: compressorLine(p.compressor, enabled: p.compressor.enabled))
                    InfoRow(label: "低频频段压缩器", value: p.multibandEnabled ? compressorLine(p.lowBandCompressor, enabled: p.lowBandCompressor.enabled) : "多段处理已旁通")
                    InfoRow(label: "软削波", value: p.softClipEnabled ? String(format: "驱动 %@ dB · 混合 %.0f%%", BBFormat.dbNumber(p.softClipDriveDB), p.softClipMix * 100) : "关闭")
                    InfoRow(label: "真峰值限制器", value: String(format: "上限 %@ dBFS · 释放 %.0f ms · 始终开启", BBFormat.dbNumber(p.limiter.ceilingDB), p.limiter.releaseMs), valueColor: BBColor.green)
                }
                .padding(11)
                .background(BBColor.background.opacity(0.5), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.8))
            }

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        expandedID = expanded ? nil : preset.id
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        Text(expanded ? "收起参数" : "查看参数")
                    }
                    .font(.bbCaption(11))
                    .foregroundStyle(BBColor.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(BBColor.surfaceHigh, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        studio.selectPreset(preset)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: active && !studio.isCustomized ? "checkmark.circle.fill" : "arrow.down.circle")
                        Text(active && !studio.isCustomized ? "已加载" : "加载预设")
                    }
                    .font(.bbHeading(13))
                    .foregroundStyle(active && !studio.isCustomized ? BBColor.textSecondary : Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        active && !studio.isCustomized
                            ? AnyShapeStyle(BBColor.surfaceHigh)
                            : AnyShapeStyle(LinearGradient(colors: [accent.opacity(0.9), accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(active ? accent.opacity(0.5) : Color.white.opacity(0.15), lineWidth: 0.9))
                }
                .buttonStyle(.plain)
                .disabled(active && !studio.isCustomized)
            }
        }
        .glassCard(padding: 15, strokeColor: active ? accent.opacity(0.45) : BBColor.stroke)
    }

    private func compressorLine(_ c: CompressorParameters, enabled: Bool) -> String {
        guard enabled else { return "关闭" }
        return "阈值 \(BBFormat.dbNumber(c.thresholdDB)) dB · \(String(format: "%.1f", c.ratio)):1 · 启动 \(String(format: "%.1f", c.attackMs)) / 释放 \(String(format: "%.0f", c.releaseMs)) ms · 拐点 \(String(format: "%.1f", c.kneeDB)) dB · 补偿 +\(String(format: "%.1f", c.makeupDB)) dB"
    }

    private var footnote: some View {
        VStack(spacing: 4) {
            Text("预设参数保存在 BassBoostCore/Presets/Presets.swift。")
            Text("仅为数字参数设置 — 不暗示任何位移或声压级提升。")
        }
        .font(.bbCaption(10))
        .foregroundStyle(BBColor.textTertiary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 10)
        .padding(.top, 2)
    }
}

private struct ParameterBars: View {
    let bars: [Double]
    let accent: Color
    private let labels = ["低架", "BELL", "Q", "波形", "压缩", "瞬态"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                let value = index < bars.count ? bars[index] : 0
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(BBColor.surfaceSoft)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(LinearGradient(colors: [accent.opacity(0.55), accent], startPoint: .bottom, endPoint: .top))
                                .frame(height: max(3, geo.size.height * CGFloat(max(0.04, min(value, 1)))))
                        }
                    }
                    .frame(height: 30)
                    Text(label)
                        .font(.bbCaption(6.8))
                        .tracking(0.4)
                        .foregroundStyle(BBColor.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}