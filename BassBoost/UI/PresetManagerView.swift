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
            Text("PRESET MANAGER")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("Seven voicings")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "Target · 50 W", color: BBColor.orange, icon: "speaker.wave.2")
            }
            Text("Each preset is a complete, independent DSP configuration. Loading one replaces every stage; Studio Intensity then scales the preset without overwriting its saved values.")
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
                Text("Device reference")
                    .font(.bbHeading(14))
                    .foregroundStyle(BBColor.textPrimary)
            }
            Text(PresetLibrary.targetDeviceName)
                .font(.bbMono(12, weight: .semibold))
                .foregroundStyle(BBColor.orange)
            Text("The default centre of 45 Hz comes from the developer's informal listening observations: little useful output below 30 Hz, clearer bass above 30 Hz, and the most obvious cone motion around 45 Hz. Those observations are a tuning starting point, not measured hardware specifications. The same device is sold as 小米音响 Pro in mainland China and Xiaomi Sound Party overseas; both names refer to the 50 W model here.")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            NoticeBanner(text: "Measured on this device? Adjust the primary bell centre on the Studio page or in Advanced DSP. Nothing in the presets claims a measured excursion gain.", icon: "ruler", tint: BBColor.amber)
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
                            StatusBadge(text: studio.isCustomized ? "Active · edited" : "Active", color: accent, icon: "checkmark")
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
                StatusBadge(text: String(format: "Bell %.1f Hz", p.bellFrequency), color: BBColor.orange)
                StatusBadge(text: p.waveformMode.shortTitle, color: BBColor.cyan)
                StatusBadge(text: "Ceiling \(BBFormat.dbNumber(p.limiter.ceilingDB)) dB", color: BBColor.green)
            }

            ParameterBars(bars: p.summaryBars, accent: accent)

            Text(preset.note)
                .font(.bbBody(11))
                .foregroundStyle(BBColor.textTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if expanded {
                VStack(alignment: .leading, spacing: 7) {
                    InfoRow(label: "Input / output trim", value: "\(BBFormat.dbNumber(p.inputGainDB)) / \(BBFormat.dbNumber(p.outputGainDB)) dB")
                    InfoRow(label: "High-pass", value: p.highPassEnabled ? String(format: "%.1f Hz · Q %.2f · 24 dB/oct", p.highPassFrequency, p.highPassQ) : "Off")
                    InfoRow(label: "Low shelf", value: p.lowShelfEnabled ? String(format: "%.1f Hz · %@ dB · slope %.2f", p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB), p.lowShelfSlope) : "Off")
                    InfoRow(label: "Primary bell", value: String(format: "%.1f Hz · %@ dB · Q %.2f", p.bellFrequency, BBFormat.dbNumber(p.bellGainDB), p.bellQ))
                    InfoRow(label: "Secondary bell", value: p.bell2Enabled ? String(format: "%.0f Hz · %@ dB · Q %.2f", p.bell2Frequency, BBFormat.dbNumber(p.bell2GainDB), p.bell2Q) : "Off")
                    InfoRow(label: "LR4 crossover", value: String(format: "%.0f Hz", p.lowCrossoverFrequency))
                    InfoRow(label: "Waveform stage", value: "\(p.waveformMode.title) · drive \(String(format: "%.2f", p.waveformDrive)) · mix \(BBFormat.percent(p.waveformMix * 100))")
                    InfoRow(label: "Harmonics", value: String(format: "H2 %.2f · H3 %.2f · mix %.0f%%", p.harmonic2Amount, p.harmonic3Amount, p.harmonicMix * 100))
                    InfoRow(label: "Transient", value: String(format: "%+.2f", p.transientAmount))
                    InfoRow(label: "Full compressor", value: compressorLine(p.compressor, enabled: p.compressor.enabled))
                    InfoRow(label: "Low-band compressor", value: p.multibandEnabled ? compressorLine(p.lowBandCompressor, enabled: p.lowBandCompressor.enabled) : "Multiband bypassed")
                    InfoRow(label: "Soft clipper", value: p.softClipEnabled ? String(format: "Drive %@ dB · mix %.0f%%", BBFormat.dbNumber(p.softClipDriveDB), p.softClipMix * 100) : "Off")
                    InfoRow(label: "True-peak limiter", value: String(format: "Ceiling %@ dBFS · release %.0f ms · always on", BBFormat.dbNumber(p.limiter.ceilingDB), p.limiter.releaseMs), valueColor: BBColor.green)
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
                        Text(expanded ? "Hide parameters" : "Parameters")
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
                        Text(active && !studio.isCustomized ? "Loaded" : "Load preset")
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
        guard enabled else { return "Off" }
        return "Thr \(BBFormat.dbNumber(c.thresholdDB)) dB · \(String(format: "%.1f", c.ratio)):1 · A \(String(format: "%.1f", c.attackMs)) / R \(String(format: "%.0f", c.releaseMs)) ms · knee \(String(format: "%.1f", c.kneeDB)) dB · makeup +\(String(format: "%.1f", c.makeupDB)) dB"
    }

    private var footnote: some View {
        VStack(spacing: 4) {
            Text("Preset parameters are stored in BassBoostCore/Presets/Presets.swift.")
            Text("Digital settings only — no displacement or SPL improvement is implied.")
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
    private let labels = ["SHELF", "BELL", "Q", "WAVE", "COMP", "TRANSIENT"]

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