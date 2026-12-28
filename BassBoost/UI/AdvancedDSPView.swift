import SwiftUI
import BassBoostCore

enum AdvancedSection: String, CaseIterable, Identifiable {
    case eq = "EQ"
    case wave = "Wave"
    case dynamics = "Dynamics"
    case analysis = "Analysis"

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
                        Label("Reset all stages to \(studio.selectedPreset.name)", systemImage: "arrow.counterclockwise")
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
            Text("ADVANCED DSP")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("Signal chain")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(
                    text: studio.isCustomized ? "Custom" : studio.selectedPreset.name,
                    color: studio.selectedPresetAccent
                )
            }
            Text("Every stage is live on the offline renderer. Changes re-render the 24 s A/B preview after a short debounce; the limiter at the end can never be bypassed.")
                .font(.bbBody(12.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chainStrip: some View {
        let p = studio.parameters
        let stages: [(String, String)] = [
            ("HPF", p.highPassEnabled ? String(format: "%.0f Hz", p.highPassFrequency) : "off"),
            ("SHELF", p.lowShelfEnabled ? String(format: "%.0f Hz %@", p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB)) : "off"),
            ("BELL", p.bellEnabled ? String(format: "%.0f Hz %@", p.bellFrequency, BBFormat.dbNumber(p.bellGainDB)) : "off"),
            ("LR4", String(format: "%.0f Hz", p.lowCrossoverFrequency)),
            ("WAVE", p.waveformMode.shortTitle),
            ("HARM", String(format: "%.0f%%", max(p.harmonic2Amount, p.harmonic3Amount) * 100)),
            ("COMP", String(format: "%.1f:1", p.compressor.ratio)),
            ("MULTI", p.multibandEnabled ? "on" : "off"),
            ("CLIP", p.softClipEnabled ? BBFormat.dbNumber(p.softClipDriveDB) : "off"),
            ("LIMIT", BBFormat.dbNumber(p.limiter.ceilingDB))
        ]
        return VStack(alignment: .leading, spacing: 8) {
            Text("OFFLINE PROCESSING ORDER")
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
                SectionHeader(eyebrow: "Frequency Separation", title: "Magnitude response", trailing: "20–500 Hz")
                EQCurveView(parameters: p, sampleRate: studio.currentTrack?.sampleRate ?? 44100, accent: accent)
                HStack(spacing: 6) {
                    StatusBadge(text: p.highPassEnabled ? "HPF \(String(format: "%.0f Hz", p.highPassFrequency))" : "HPF OFF", color: BBColor.cyan)
                    StatusBadge(text: "Shelf \(String(format: "%.0f Hz", p.lowShelfFrequency)) \(BBFormat.dbNumber(p.lowShelfGainDB))", color: BBColor.electric)
                    StatusBadge(text: "Bell \(String(format: "%.1f Hz", p.bellFrequency)) \(BBFormat.dbNumber(p.bellGainDB))", color: BBColor.orange)
                }
                NoticeBanner(text: "The orange marker shows the primary bell's centre. 45 Hz is the default centre; narrowing Q focuses that frequency, widening Q shares energy with 30–80 Hz. The curve is computed from the actual biquad coefficients.")
            }

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 1–2", title: "High-pass & low shelf", trailing: "30–80 Hz shaping")
                StageToggle(
                    title: "High-pass filter · 24 dB/oct",
                    subtitle: "Two cascaded RBJ biquads. Clears subsonic power below 30 Hz.",
                    isOn: flag(\.highPassEnabled),
                    accent: accent
                )
                ParamSlider(label: "HPF frequency", value: dbl(\.highPassFrequency), range: 20 ... 80, step: 0.5, accent: BBColor.cyan, valueText: String(format: "%.1f Hz", p.highPassFrequency), icon: "arrow.down.to.line")
                ParamSlider(label: "HPF Q", value: dbl(\.highPassQ), range: 0.4 ... 1.5, step: 0.01, accent: BBColor.cyan, valueText: String(format: "%.2f", p.highPassQ), icon: "scope")
                Divider().background(BBColor.stroke)
                StageToggle(
                    title: "Low shelf",
                    subtitle: "Broad lift under the corner; slope sets how quickly it hands over to the bell.",
                    isOn: flag(\.lowShelfEnabled),
                    accent: accent
                )
                ParamSlider(label: "Shelf frequency", value: dbl(\.lowShelfFrequency), range: 50 ... 140, step: 0.5, accent: BBColor.electric, valueText: String(format: "%.1f Hz", p.lowShelfFrequency), icon: "waveform.path")
                ParamSlider(label: "Shelf gain", value: dbl(\.lowShelfGainDB), range: 0 ... 9, step: 0.1, accent: BBColor.electric, valueText: BBFormat.dbNumber(p.lowShelfGainDB) + " dB", icon: "plus.circle")
                ParamSlider(label: "Shelf slope", value: dbl(\.lowShelfSlope), range: 0.4 ... 1.2, step: 0.01, accent: BBColor.electric, valueText: String(format: "%.2f", p.lowShelfSlope), icon: "triangle")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 3", title: "Primary bell · 45 Hz", trailing: String(format: "BW ≈ %.0f Hz", p.bellFrequency / max(p.bellQ, 0.01)))
                StageToggle(
                    title: "Bell 1",
                    subtitle: "The main frequency-selective drive control. Centre 45 Hz by default.",
                    isOn: flag(\.bellEnabled),
                    accent: accent
                )
                ParamSlider(label: "Centre frequency", value: dbl(\.bellFrequency), range: PresetLibrary.centerFrequencyRange, step: 0.5, accent: BBColor.orange, valueText: String(format: "%.1f Hz", p.bellFrequency), icon: "scope")
                ParamSlider(label: "Gain", value: dbl(\.bellGainDB), range: 0 ... 9, step: 0.1, accent: BBColor.orange, valueText: BBFormat.dbNumber(p.bellGainDB) + " dB", icon: "plus.circle")
                ParamSlider(label: "Q / bandwidth", value: dbl(\.bellQ), range: 0.4 ... 4.0, step: 0.01, accent: BBColor.orange, valueText: String(format: "Q %.2f", p.bellQ), icon: "arrow.left.and.right")
                HStack(spacing: 8) {
                    ChipButton(title: "Back to 45 Hz", isSelected: abs(p.bellFrequency - 45) < 0.26, tint: BBColor.orange) {
                        studio.setCenterFrequency(45)
                    }
                    ChipButton(title: "Narrow · Q 2.4", isSelected: abs(p.bellQ - 2.4) < 0.03, tint: BBColor.electric) {
                        var np = studio.parameters
                        np.bellQ = 2.4
                        studio.parameters = np.sanitized
                    }
                    ChipButton(title: "Wide · Q 0.8", isSelected: abs(p.bellQ - 0.8) < 0.03, tint: BBColor.electric) {
                        var np = studio.parameters
                        np.bellQ = 0.8
                        studio.parameters = np.sanitized
                    }
                }
                Text("Approximate −3 dB bandwidth is f₀ / Q. Lower Q lifts neighbouring bass notes; higher Q targets 45 Hz more exclusively, which often needs more gain for the same audible weight.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 4", title: "Secondary bell & crossover", trailing: "Stereo-linked")
                StageToggle(
                    title: "Bell 2",
                    subtitle: "Optional second band for upper-bass contour or taming a resonance.",
                    isOn: flag(\.bell2Enabled),
                    accent: accent
                )
                ParamSlider(label: "Frequency", value: dbl(\.bell2Frequency), range: 80 ... 420, step: 1, accent: BBColor.cyan, valueText: String(format: "%.0f Hz", p.bell2Frequency))
                ParamSlider(label: "Gain", value: dbl(\.bell2GainDB), range: -8 ... 8, step: 0.1, accent: BBColor.cyan, valueText: BBFormat.dbNumber(p.bell2GainDB) + " dB")
                ParamSlider(label: "Q", value: dbl(\.bell2Q), range: 0.4 ... 4.0, step: 0.01, accent: BBColor.cyan, valueText: String(format: "Q %.2f", p.bell2Q))
                Divider().background(BBColor.stroke)
                ParamSlider(label: "LR4 crossover", value: dbl(\.lowCrossoverFrequency), range: 90 ... 240, step: 1, accent: BBColor.lime, valueText: String(format: "%.0f Hz", p.lowCrossoverFrequency), icon: "arrow.triangle.branch")
                Text("Linkwitz-Riley 4th-order split (two cascaded Butterworth stages per side). Only the low band below \(String(format: "%.0f", p.lowCrossoverFrequency)) Hz goes through waveform shaping, harmonic generation, transient design and the multiband compressor. The high band is recombined phase-coherently.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Gain Staging", title: "Input & output trim", trailing: "dBFS")
                ParamSlider(label: "Input gain", value: dbl(\.inputGainDB), range: -12 ... 12, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.inputGainDB) + " dB", icon: "arrow.down.right")
                ParamSlider(label: "Output gain", value: dbl(\.outputGainDB), range: -12 ... 6, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.outputGainDB) + " dB", icon: "arrow.up.right")
                Text("Useful when a preset's distortion is driven into the limiter too hard. Lower input gain feeds the waveshaper less; the limiter ceiling remains fixed.")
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
                SectionHeader(eyebrow: "Stage 5 · Waveform Processing", title: "Low-band transfer", trailing: p.waveformMode.shortTitle.uppercased())
                Text("All five families run on the separated low band only. Choose a shape, then set drive (how hard the curve is pushed) and mix (dry/wet within the band).")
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
                    NoticeBanner(text: "Harmonic Excitation bypasses the waveshaper and builds 2nd/3rd harmonics directly from the low band. Drive has no effect in this mode; adjust the harmonic amounts below.", icon: "info.circle", tint: BBColor.cyan)
                } else if p.waveformMode == .pure {
                    NoticeBanner(text: "Pure Sine Path keeps the low band linear: drive and mix are ignored.", icon: "info.circle", tint: BBColor.cyan)
                }
                ParamSlider(label: "Drive", value: dbl(\.waveformDrive), range: 0 ... 1, step: 0.01, accent: accent, valueText: String(format: "%.2f", p.waveformDrive), icon: "flame")
                ParamSlider(label: "Dry / wet mix", value: dbl(\.waveformMix), range: 0 ... 1, step: 0.01, accent: accent, valueText: BBFormat.percent(p.waveformMix * 100), icon: "slider.horizontal.2.square")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 6", title: "Harmonic excitation", trailing: "45 → 90 / 135 / 180 Hz")
                ParamSlider(label: "2nd harmonic · 90 Hz at 45 Hz f₀", value: dbl(\.harmonic2Amount), range: 0 ... 1, step: 0.01, accent: BBColor.cyan, valueText: String(format: "%.2f", p.harmonic2Amount), icon: "2.circle")
                ParamSlider(label: "3rd harmonic · 135 Hz at 45 Hz f₀", value: dbl(\.harmonic3Amount), range: 0 ... 1, step: 0.01, accent: BBColor.orange, valueText: String(format: "%.2f", p.harmonic3Amount), icon: "3.circle")
                ParamSlider(label: "Harmonic mix", value: dbl(\.harmonicMix), range: 0 ... 1, step: 0.01, accent: accent, valueText: BBFormat.percent(p.harmonicMix * 100), icon: "wave.3.right")
                Text("H2 is derived from x² with a DC blocker; H3 uses the Chebyshev term 4x³ − 3x with a bounded input; H4 is the 180 Hz component, generated indirectly through the shaper when it is active. The harmonic stage is additive and always DC-free.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(eyebrow: "Waveform Lab · 45 Hz", title: "Shape comparison", trailing: String(format: "Drive %.2f · wet 100%%", max(p.waveformDrive, 0.0001)))
                Text("Each row runs a steady 45 Hz sine (amplitude 0.5, 44.1 kHz) through the selected waveform curve only. Same fundamental, same drive — only the shape changes.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    HStack {
                        Text("SHAPE")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("RMS")
                            .frame(width: 44, alignment: .trailing)
                        Text("CREST")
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
                NoticeBanner(text: "RMS, crest and THD describe this digital waveshaping stage only. They do not establish which shape produces the largest real cone excursion — that depends on the loudspeaker, enclosure and protection DSP, and no mechanical sensor is connected here.", icon: "exclamationmark.triangle", tint: BBColor.amber)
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
                SectionHeader(eyebrow: "Stage 9", title: "Full-band compressor", trailing: String(format: "%.1f:1 · %@", p.compressor.ratio, BBFormat.dbNumber(p.compressor.makeupDB)) + " makeup")
                StageToggle(
                    title: "Compressor",
                    subtitle: "Stereo-linked RMS-style peak detector with soft knee. Tames wide peaks so sustained low end can sit forward.",
                    isOn: flag(\.compressor.enabled),
                    accent: accent
                )
                ParamSlider(label: "Threshold", value: dbl(\.compressor.thresholdDB), range: -36 ... 0, step: 0.5, accent: accent, valueText: BBFormat.dbNumber(p.compressor.thresholdDB) + " dB", icon: "minus.circle")
                ParamSlider(label: "Ratio", value: dbl(\.compressor.ratio), range: 1 ... 8, step: 0.1, accent: accent, valueText: String(format: "%.1f : 1", p.compressor.ratio), icon: "divide.circle")
                ParamSlider(label: "Attack", value: dbl(\.compressor.attackMs), range: 1 ... 60, step: 0.5, accent: BBColor.cyan, valueText: String(format: "%.1f ms", p.compressor.attackMs), icon: "timer")
                ParamSlider(label: "Release", value: dbl(\.compressor.releaseMs), range: 20 ... 400, step: 1, accent: BBColor.cyan, valueText: String(format: "%.0f ms", p.compressor.releaseMs), icon: "timer.circle")
                ParamSlider(label: "Knee", value: dbl(\.compressor.kneeDB), range: 0 ... 18, step: 0.5, accent: accent, valueText: String(format: "%.1f dB", p.compressor.kneeDB), icon: "curve")
                ParamSlider(label: "Makeup gain", value: dbl(\.compressor.makeupDB), range: 0 ... 14, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.compressor.makeupDB) + " dB", icon: "plus.circle")
                NoticeBanner(text: "Auto makeup is deliberately off. Raising makeup or lowering the threshold raises low-band RMS, but it also spends headroom: judge the result by the low-band energy and peak figures in Analysis, not by loudness alone.", icon: "info.circle", tint: BBColor.textSecondary)
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 8", title: "Multiband low compressor", trailing: p.multibandEnabled ? "LOW BAND ONLY" : "BYPASSED")
                StageToggle(
                    title: "Multiband processing",
                    subtitle: "Compresses only the band below the LR4 crossover before recombining with the untouched high band.",
                    isOn: flag(\.multibandEnabled),
                    accent: accent
                )
                StageToggle(
                    title: "Low-band compressor",
                    subtitle: "Fast attack / medium release; keeps the waveform stage's output dense.",
                    isOn: flag(\.lowBandCompressor.enabled),
                    accent: accent
                )
                ParamSlider(label: "Threshold", value: dbl(\.lowBandCompressor.thresholdDB), range: -36 ... 0, step: 0.5, accent: BBColor.cyan, valueText: BBFormat.dbNumber(p.lowBandCompressor.thresholdDB) + " dB")
                ParamSlider(label: "Ratio", value: dbl(\.lowBandCompressor.ratio), range: 1 ... 8, step: 0.1, accent: BBColor.cyan, valueText: String(format: "%.1f : 1", p.lowBandCompressor.ratio))
                ParamSlider(label: "Attack", value: dbl(\.lowBandCompressor.attackMs), range: 0.5 ... 40, step: 0.5, accent: accent, valueText: String(format: "%.1f ms", p.lowBandCompressor.attackMs))
                ParamSlider(label: "Release", value: dbl(\.lowBandCompressor.releaseMs), range: 20 ... 400, step: 1, accent: accent, valueText: String(format: "%.0f ms", p.lowBandCompressor.releaseMs))
                ParamSlider(label: "Knee", value: dbl(\.lowBandCompressor.kneeDB), range: 0 ... 18, step: 0.5, accent: accent, valueText: String(format: "%.1f dB", p.lowBandCompressor.kneeDB))
                ParamSlider(label: "Makeup gain", value: dbl(\.lowBandCompressor.makeupDB), range: 0 ... 14, step: 0.5, accent: BBColor.amber, valueText: BBFormat.dbNumber(p.lowBandCompressor.makeupDB) + " dB")
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stages 7 & 10", title: "Transient & soft clipper", trailing: "Low band / full band")
                ParamSlider(label: "Transient amount", value: dbl(\.transientAmount), range: -1 ... 1, step: 0.01, accent: BBColor.orange, valueText: String(format: "%+.2f", p.transientAmount), icon: "bolt")
                Text("Positive values emphasise the first cycles of each low-band attack for punch; negative values round the attack and lean on sustain. Applied to the low band only.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                Divider().background(BBColor.stroke)
                StageToggle(
                    title: "Soft clipper",
                    subtitle: "Smooth tanh-style ceiling after the full-band compressor. Adds density but also adds harmonics.",
                    isOn: flag(\.softClipEnabled),
                    accent: accent
                )
                ParamSlider(label: "Soft-clip drive", value: dbl(\.softClipDriveDB), range: 0 ... 6, step: 0.1, accent: BBColor.orange, valueText: BBFormat.dbNumber(p.softClipDriveDB) + " dB", icon: "flame")
                ParamSlider(label: "Dry / wet mix", value: dbl(\.softClipMix), range: 0 ... 1, step: 0.01, accent: BBColor.orange, valueText: BBFormat.percent(p.softClipMix * 100))
            }
            .glassCard(padding: 15)

            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(eyebrow: "Stage 11 · Final", title: "True-peak limiter", trailing: "ALWAYS ON")
                NoticeBanner(text: "The limiter cannot be disabled in the editor. It uses 4× cubic interpolation for inter-sample peak detection, instantaneous attack and an exponential release, then clamps the final sample. Its ceiling is capped at −0.1 dBFS.", icon: "lock.shield", tint: BBColor.green)
                ParamSlider(label: "Ceiling", value: dbl(\.limiter.ceilingDB), range: -4 ... -0.1, step: 0.05, accent: BBColor.lime, valueText: BBFormat.dbNumber(p.limiter.ceilingDB, digits: 2) + " dBFS", icon: "arrow.down.to.line")
                ParamSlider(label: "Release", value: dbl(\.limiter.releaseMs), range: 20 ... 300, step: 1, accent: BBColor.lime, valueText: String(format: "%.0f ms", p.limiter.releaseMs), icon: "timer")
                Text("Leave headroom: the Maximum Excursion and Sound Party presets sit around −1.2 to −1.3 dBFS. A lower ceiling costs a little drive level but leaves the target speaker's own protection DSP more room before it intervenes.")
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
                SectionHeader(eyebrow: "Input Analysis", title: "Whole-file digital metrics", trailing: hasData ? "\(Int(m.sampleRate)) Hz" : "NO FILE")
                if studio.isAnalyzing {
                    HStack(spacing: 9) {
                        ProgressView().tint(BBColor.orange)
                        Text("Analysing \(Int(studio.analysisProgress * 100))% · streaming FFT, bounded memory")
                            .font(.bbBody(12))
                            .foregroundStyle(BBColor.textSecondary)
                    }
                    ProgressView(value: studio.analysisProgress).tint(BBColor.orange)
                } else if hasData {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FUNDAMENTAL")
                                .font(.bbCaption(8.5))
                                .tracking(1.1)
                                .foregroundStyle(BBColor.textTertiary)
                            Text(BBFormat.hzDecimal(m.fundamentalHz))
                                .font(.bbMono(26, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LOW-FREQ SHARE")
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
                        MetricTile(label: "Peak", value: BBFormat.dbNumber(m.peakDBFS), unit: "dBFS", accent: BBColor.orange, icon: "arrow.up.to.line")
                        MetricTile(label: "RMS", value: BBFormat.dbNumber(m.rmsDBFS), unit: "dBFS", accent: accent, icon: "waveform")
                        MetricTile(label: "Crest factor", value: BBFormat.dbNumber(m.crestFactorDB), unit: "dB", accent: BBColor.cyan, icon: "arrow.up.and.down")
                        MetricTile(label: "True peak est.", value: BBFormat.dbNumber(m.truePeakEstimateDBFS), unit: "dBFS", accent: BBColor.green, icon: "shield.lefthalf.filled")
                        MetricTile(label: "THD est.", value: BBFormat.percent(m.thdEstimatePercent, digits: 1), accent: BBColor.amber, icon: "wave.3.right")
                        MetricTile(label: "Low-band RMS", value: BBFormat.dbNumber(m.lowBandEnergyDBFS), unit: "dBFS", accent: BBColor.orange, icon: "speaker.wave.1")
                    }
                    Text("Whole file: \(m.frameCount) frames · \(BBFormat.time(m.durationSeconds)) · \(m.channelCount == 1 ? "mono source folded to stereo" : "\(m.channelCount) channels folded to stereo"). Metrics are digital; no acoustic response is measured.")
                        .font(.bbBody(11))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    EmptyStateView(
                        icon: "chart.bar.xaxis",
                        title: "No analysis yet",
                        message: "Import a track on the Studio page. Analysis runs once per file and reports whole-file peak, RMS, crest, THD, harmonic structure and six low-frequency bands."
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
            SectionHeader(eyebrow: "Frequency Energy", title: "20–150 Hz bands", trailing: "dBFS · share")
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
                        Text("45 Hz study band")
                            .font(.bbCaption(8.5))
                            .foregroundStyle(BBColor.orange.opacity(0.85))
                            .padding(.leading, 62)
                    }
                }
                .padding(.vertical, 1)
            }
            NoticeBanner(text: "Bars are scaled from \(String(format: "%.0f", floorRef)) to \(String(format: "%.0f", floorRef + 30)) dBFS for readability. The 40–50 Hz band contains the default 45 Hz centre; share is relative to total 20 Hz–20 kHz power.")
        }
        .glassCard(padding: 15)
    }

    private func harmonicDistributionCard(_ m: AudioMetrics) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "Harmonic Distribution", title: "Fundamental & overtones", trailing: "REL. dB · LEVEL dBFS")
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
            Text("Harmonics are estimated from the average spectrum at integer multiples of the detected fundamental. A 45 Hz fundamental produces partials at 90, 135, 180, 225 and 270 Hz.")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 15)
    }

    private var comparisonCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "Processing Comparison", title: "Original → processed preview", trailing: studio.previewPair == nil ? "NO PREVIEW" : "24 s EXCERPT")
            if let after = studio.previewProcessedMetrics, studio.metrics.frameCount > 0 {
                let before = studio.metrics
                VStack(spacing: 0) {
                    comparisonHeader
                    comparisonRow("Low-band RMS", BBFormat.dbNumber(before.lowBandEnergyDBFS), BBFormat.dbNumber(after.lowBandEnergyDBFS), tint: BBColor.orange)
                    comparisonRow("Full RMS", BBFormat.dbNumber(before.rmsDBFS), BBFormat.dbNumber(after.rmsDBFS), tint: studio.selectedPresetAccent)
                    comparisonRow("Sample peak", BBFormat.dbNumber(before.peakDBFS), BBFormat.dbNumber(after.peakDBFS), tint: BBColor.cyan)
                    comparisonRow("True peak est.", BBFormat.dbNumber(before.truePeakEstimateDBFS), BBFormat.dbNumber(after.truePeakEstimateDBFS), tint: BBColor.green)
                    comparisonRow("Crest factor", BBFormat.dbNumber(before.crestFactorDB), BBFormat.dbNumber(after.crestFactorDB), tint: BBColor.amber)
                    comparisonRow("THD est.", BBFormat.percent(before.thdEstimatePercent, digits: 1), BBFormat.percent(after.thdEstimatePercent, digits: 1), tint: BBColor.pink, last: true)
                }
                NoticeBanner(text: "“Original” is measured over the whole input file; “Processed” is measured on the 24 s preview excerpt through the active chain. They are different excerpts, so use the direction, not decimal precision, for comparison. A finished export re-analyses its own file when imported again.", icon: "info.circle", tint: BBColor.textSecondary)
            } else {
                Text("The comparison appears after a track is loaded and the preview chain has finished rendering.")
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
            Text("METRIC").frame(maxWidth: .infinity, alignment: .leading)
            Text("ORIG").frame(width: 60, alignment: .trailing)
            Text("PROC").frame(width: 60, alignment: .trailing)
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