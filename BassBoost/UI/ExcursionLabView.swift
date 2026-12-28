import SwiftUI
import BassBoostCore

struct ExcursionLabView: View {
    @EnvironmentObject private var studio: StudioModel
    @StateObject private var lab = ExcursionLabModel()

    private let frequencyChips: [Double] = [30, 35, 40, 45, 50, 60, 80]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                signalCard
                measurementNote
                if let comparison = lab.comparison {
                    liveMonitorCard(comparison)
                    resultsCard(comparison)
                    harmonicsCard(comparison)
                } else if !lab.isGenerating {
                    comparisonEmpty
                }
                saveCard
                disclaimerCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 118)
        }
        .onAppear {
            if lab.comparison == nil && !lab.isGenerating {
                lab.generate(preset: studio.selectedPreset, intensity: studio.intensity)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("EXCURSION LAB")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("45 Hz probe bench")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "Digital Only", color: BBColor.amber, icon: "waveform")
            }
            Text("Study how five processing schemes change a short, level-limited low-frequency signal. Everything below is computed from the generated waveform itself — there is no synthetic animation and no claimed cone displacement.")
                .font(.bbBody(12.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Signal controls

    private var signalCard: some View {
        let accent = studio.selectedPresetAccent
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "Test Signal", title: "Short, bounded excitation", trailing: "45 Hz DEFAULT")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(format: "%.1f", lab.frequency))
                    .font(.bbMono(34, weight: .bold))
                    .foregroundStyle(BBColor.orange)
                Text("Hz")
                    .font(.bbHeading(15))
                    .foregroundStyle(BBColor.orange.opacity(0.8))
                Spacer()
                StatusBadge(text: "\(String(format: "%.1f", lab.durationSeconds)) s", color: BBColor.cyan, icon: "timer")
                StatusBadge(text: "\(String(format: "%.1f", lab.amplitudeDBFS)) dBFS", color: BBColor.green, icon: "speaker.wave.1")
            }
            ValueSlider(
                label: "Probe frequency",
                value: $lab.frequency,
                range: SignalGenerator.frequencyRange,
                step: 1,
                accent: BBColor.orange,
                valueText: String(format: "%.0f Hz", lab.frequency),
                icon: "scope"
            )
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(frequencyChips, id: \.self) { freq in
                        ChipButton(
                            title: String(format: "%.0f", freq),
                            isSelected: abs(lab.frequency - freq) < 0.51,
                            tint: BBColor.orange
                        ) {
                            lab.frequency = freq
                        }
                    }
                }
                .padding(.vertical, 1)
            }

            Divider().background(BBColor.stroke)

            Text("WAVEFORM")
                .font(.bbCaption(9))
                .tracking(1.2)
                .foregroundStyle(BBColor.textTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TestWaveform.allCases) { wave in
                        ChipButton(title: wave.title, isSelected: lab.waveform == wave, tint: BBColor.electric) {
                            lab.waveform = wave
                        }
                    }
                }
                .padding(.vertical, 1)
            }
            Text(lab.waveform.detail)
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ValueSlider(
                label: "Signal level (hard-capped at −6 dBFS)",
                value: $lab.amplitudeDBFS,
                range: -24 ... SignalGenerator.maximumAmplitudeDBFS,
                step: 0.5,
                accent: BBColor.green,
                valueText: String(format: "%.1f dBFS", lab.amplitudeDBFS),
                icon: "speaker.wave.1"
            )
            ValueSlider(
                label: "Probe duration (hard-capped at 8 s; comparison caps at 6 s)",
                value: $lab.durationSeconds,
                range: 0.5 ... SignalGenerator.maximumDurationSeconds,
                step: 0.25,
                accent: BBColor.cyan,
                valueText: String(format: "%.2f s", lab.durationSeconds),
                icon: "timer"
            )

            HStack(spacing: 7) {
                StatusBadge(text: "≤ 8 s", color: BBColor.green, icon: "checkmark.shield")
                StatusBadge(text: "≤ −6 dBFS", color: BBColor.green, icon: "checkmark.shield")
                StatusBadge(text: "30 ms fades", color: BBColor.cyan, icon: "waveform.path")
            }

            Divider().background(BBColor.stroke)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ACTIVE CHAIN")
                        .font(.bbCaption(8.5))
                        .tracking(1.1)
                        .foregroundStyle(BBColor.textTertiary)
                    Text("\(studio.selectedPreset.name) · \(Int(studio.intensity * 100))% intensity")
                        .font(.bbHeading(13))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                MiniActionButton(title: "Edit in Studio", icon: "slider.horizontal.3", tint: accent) {
                    studio.selectedTab = .home
                }
            }

            if studio.intensity <= 0.001 {
                NoticeBanner(text: "Studio intensity is 0%. The processed schemes will match the dry signal because the EQ, shaping and dynamics stages are bypassed.", icon: "pause.circle", tint: BBColor.amber)
            }

            if lab.isStale {
                NoticeBanner(text: "Signal settings changed after the last run. Run the comparison again to refresh every number and spectrum.", icon: "arrow.clockwise", tint: BBColor.amber)
            }

            Button {
                lab.generate(preset: studio.selectedPreset, intensity: studio.intensity)
            } label: {
                HStack(spacing: 8) {
                    if lab.isGenerating {
                        ProgressView().tint(.white).scaleEffect(0.85)
                        Text("Running 5 schemes…")
                    } else {
                        Image(systemName: "play.circle.fill")
                        Text(lab.comparison == nil ? "Run \(String(format: "%.0f", lab.frequency)) Hz comparison" : "Re-run comparison")
                    }
                }
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))
            .disabled(lab.isGenerating)

            if lab.isGenerating {
                Text("Generating the probe, then rendering Dry, EQ Focus, Harmonic Focus, Dynamics Focus and Full Chain offline. A 2.5 s probe usually finishes in a few seconds.")
                    .font(.bbBody(11))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = lab.errorMessage {
                NoticeBanner(text: error, icon: "exclamationmark.triangle", tint: BBColor.red)
            }
        }
        .glassCard(padding: 15)
    }

    private var measurementNote: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "sensor.tag.radiowaves.forward.slash")
                    .foregroundStyle(BBColor.amber)
                Text("Measured Excursion")
                    .font(.bbHeading(14))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "Not measured", color: BBColor.amber)
            }
            Text("No microphone, laser or vibration sensor is connected. This build therefore reports Relative Drive Level and Estimated Low Frequency Energy only. A real displacement reading would require calibrated external hardware and a measurement source ID; the data model already carries `measuredExcursionMM` and `measurementSource` for that future extension.")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 14, strokeColor: BBColor.amber.opacity(0.28))
    }

    // MARK: - Live monitor

    private func liveMonitorCard(_ comparison: LabComparisonResult) -> some View {
        let selected = lab.scheme(id: lab.selectedSchemeID) ?? comparison.schemes.last
        let playing = lab.isPlaying && lab.playingSchemeID == selected?.id
        let bars = playing ? lab.liveSpectrum.bars : (selected?.metrics.spectrumBars ?? [])
        let peak = playing ? lab.liveSpectrum.peakFrequencyHz : (selected?.metrics.fundamentalHz ?? 0)
        let rms = playing ? lab.liveSpectrum.rmsDBFS : (selected?.metrics.rmsDBFS ?? -120)
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                HStack(spacing: 7) {
                    Circle()
                        .fill(playing ? BBColor.green : BBColor.textTertiary)
                        .frame(width: 6, height: 6)
                        .shadow(color: playing ? BBColor.green : .clear, radius: 4)
                    Text(playing ? "LIVE · GENERATED SIGNAL PLAYBACK" : "SPECTRUM · \(selected?.name.uppercased() ?? "—")")
                        .font(.bbCaption(9))
                        .tracking(1.2)
                        .foregroundStyle(BBColor.textSecondary)
                }
                Spacer()
                Text("20–180 Hz")
                    .font(.bbMono(9.5, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
            }
            SpectrumCanvas(bars: bars, accent: studio.selectedPresetAccent, secondary: BBColor.orange, height: 122)
            HStack(spacing: 12) {
                Label("Peak \(BBFormat.hz(peak))", systemImage: "waveform.path.ecg")
                Spacer()
                Text("RMS \(BBFormat.dbNumber(rms)) dBFS")
                if let playingScheme = comparison.schemes.first(where: { $0.id == lab.playingSchemeID }) {
                    Text(playingScheme.name)
                        .foregroundStyle(studio.selectedPresetAccent)
                }
            }
            .font(.bbMono(10, weight: .medium))
            .foregroundStyle(BBColor.textSecondary)

            if lab.isPlaying {
                VStack(spacing: 4) {
                    ProgressView(value: lab.playbackDuration > 0 ? min(lab.playbackTime / lab.playbackDuration, 1) : 0)
                        .tint(studio.selectedPresetAccent)
                    HStack {
                        Text(BBFormat.time(lab.playbackTime))
                        Spacer()
                        Text(BBFormat.time(lab.playbackDuration))
                    }
                    .font(.bbMono(9.5, weight: .medium))
                    .foregroundStyle(BBColor.textSecondary)
                }
            }
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x121522), Color(hex: 0x090B11)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(LinearGradient(colors: [studio.selectedPresetAccent.opacity(0.32), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
        .shadow(color: studio.selectedPresetAccent.opacity(0.10), radius: 24, y: 10)
    }

    // MARK: - Results

    private func resultsCard(_ comparison: LabComparisonResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                eyebrow: "Scheme Comparison",
                title: "Dry vs four processing paths",
                trailing: String(format: "%.1f Hz · %@", comparison.request.frequencyHz, comparison.request.waveform.title)
            )
            Text("Relative Drive Level = 100 × low-band RMS of the scheme ÷ low-band RMS of the dry generated signal. Estimated Low Frequency Energy is the scheme's 20–150 Hz RMS. Both are digital measures of the generated/processed waveform.")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(comparison.schemes) { scheme in
                schemeCard(scheme)
            }
            Text(comparison.metricNote)
                .font(.bbBody(11))
                .foregroundStyle(BBColor.textTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 15)
    }

    private func schemeCard(_ scheme: LabSchemeResult) -> some View {
        let accent = studio.selectedPresetAccent
        let selected = lab.selectedSchemeID == scheme.id
        let playingThis = lab.playingSchemeID == scheme.id && lab.isPlaying
        let m = scheme.metrics
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(scheme.name)
                            .font(.bbHeading(16))
                            .foregroundStyle(selected ? accent : BBColor.textPrimary)
                        if playingThis {
                            StatusBadge(text: "Playing", color: BBColor.green, icon: "speaker.wave.2.fill")
                        }
                    }
                    Text(scheme.detail)
                        .font(.bbBody(11))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button {
                    lab.togglePlayback(scheme)
                } label: {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(playingThis ? 0.95 : 0.16))
                            .frame(width: 42, height: 42)
                            .overlay(Circle().stroke(accent.opacity(0.6), lineWidth: 1))
                        Image(systemName: playingThis ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(playingThis ? Color.white : accent)
                            .offset(x: playingThis ? 0 : 1.5)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playingThis ? "Pause \(scheme.name)" : "Play \(scheme.name)")
            }

            HStack(spacing: 8) {
                labStatTile(label: "Relative drive", value: String(format: "%.1f%%", m.relativeDrivePercent), tint: accent)
                labStatTile(label: "LF energy", value: BBFormat.dbNumber(m.estimatedLowFrequencyEnergyDBFS) + " dBFS", tint: BBColor.orange)
                labStatTile(label: "THD est.", value: BBFormat.percent(m.thdEstimatePercent, digits: 1), tint: BBColor.amber)
            }
            HStack(spacing: 8) {
                labStatTile(label: "RMS", value: BBFormat.dbNumber(m.rmsDBFS) + " dBFS", tint: BBColor.textPrimary)
                labStatTile(label: "Peak", value: BBFormat.dbNumber(m.peakDBFS) + " dBFS", tint: BBColor.cyan)
                labStatTile(label: "Crest", value: BBFormat.dbNumber(m.crestFactorDB) + " dB", tint: BBColor.textPrimary)
            }
            HStack(spacing: 8) {
                Text("f₀ \(BBFormat.hzDecimal(m.fundamentalHz))")
                Text("H2 \(harmonicText(m, index: 1))")
                Text("H3 \(harmonicText(m, index: 2))")
                Spacer(minLength: 0)
                Text("TP \(BBFormat.dbNumber(m.truePeakEstimateDBFS))")
            }
            .font(.bbMono(9.5, weight: .medium))
            .foregroundStyle(BBColor.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            SpectrumCanvas(bars: m.spectrumBars, accent: accent, secondary: BBColor.orange, height: 54, showFloor: false)
        }
        .padding(12)
        .background(selected ? accent.opacity(0.08) : BBColor.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? accent.opacity(0.5) : BBColor.stroke, lineWidth: 0.9))
        .contentShape(Rectangle())
        .onTapGesture {
            lab.selectedSchemeID = scheme.id
        }
    }

    private func labStatTile(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.bbCaption(8))
                .tracking(0.7)
                .foregroundStyle(BBColor.textTertiary)
                .lineLimit(1)
            Text(value)
                .font(.bbMono(11.5, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(BBColor.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.7))
    }

    private func harmonicText(_ metrics: LabSchemeMetrics, index: Int) -> String {
        guard metrics.harmonics.indices.contains(index) else { return "—" }
        return String(format: "%+.1f dB", metrics.harmonics[index].relativeDB)
    }

    private func harmonicsCard(_ comparison: LabComparisonResult) -> some View {
        let selected = lab.scheme(id: lab.selectedSchemeID) ?? comparison.schemes.last
        return VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "Harmonic Structure", title: selected?.name ?? "Select a scheme", trailing: "REL. TO f₀")
            if let selected {
                HarmonicBarsView(harmonics: selected.metrics.harmonics, accent: studio.selectedPresetAccent)
                Text("At a 45 Hz probe the six tracked partials sit at 45, 90, 135, 180, 225 and 270 Hz. Choose a scheme card above to inspect its harmonic balance; the bars are the same single-bin estimates used in the comparison.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 15)
    }

    private var comparisonEmpty: some View {
        VStack {
            EmptyStateView(
                icon: "scope",
                title: "No comparison yet",
                message: "Run the probe above to generate a bounded test signal and compare Dry, EQ Focus, Harmonic Focus, Dynamics Focus and Full Chain.",
                actionTitle: "Run comparison",
                action: { lab.generate(preset: studio.selectedPreset, intensity: studio.intensity) }
            )
        }
        .glassCard(padding: 15)
    }

    // MARK: - Save

    private var saveCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "Research Log", title: "Save lab result", trailing: lab.comparison == nil ? "NO RESULT" : "JSON + CSV")
            Text("Saves the probe settings, chain name, per-scheme digital metrics, harmonics and the “not measured” disclosure to Documents/Lab Results. Raw PCM is not embedded, keeping the report small.")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                lab.saveReport()
            } label: {
                Label("Save result (JSON + CSV)", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(PressureButtonStyle(tint: studio.selectedPresetAccent, prominent: false))
            .disabled(lab.comparison == nil)

            if let json = lab.savedReportURL, let csv = lab.savedCSVURL {
                NoticeBanner(text: "Saved to Documents/Lab Results:", icon: "checkmark.circle", tint: BBColor.green)
                HStack(spacing: 8) {
                    ShareLink(item: json) {
                        Label("Share JSON", systemImage: "square.and.arrow.up")
                            .font(.bbCaption(11))
                            .foregroundStyle(BBColor.electric)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(BBColor.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))
                    }
                    ShareLink(item: csv) {
                        Label("Share CSV", systemImage: "square.and.arrow.up")
                            .font(.bbCaption(11))
                            .foregroundStyle(BBColor.electric)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(BBColor.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))
                    }
                }
                Text(json.lastPathComponent)
                    .font(.bbMono(9, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .glassCard(padding: 15)
    }

    private var disclaimerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Safety & measurement boundary", systemImage: "exclamationmark.shield")
                .font(.bbCaption(11))
                .foregroundStyle(BBColor.amber)
            Text("Probe signals are short and capped at −6 dBFS with 30 ms fades. Start at a moderate volume on \(PresetLibrary.targetDeviceName); the speaker's own protection may reduce or limit output at high levels — this app never bypasses it. Digital waveform amplitude is not a measurement of mechanical displacement.")
                .font(.bbBody(11))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(BBColor.amber.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(BBColor.amber.opacity(0.18), lineWidth: 0.8))
    }
}