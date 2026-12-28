import SwiftUI
import BassBoostCore

struct ExportSheet: View {
    @EnvironmentObject private var studio: StudioModel
    @Environment(\.dismiss) private var dismiss

    private var accent: Color { studio.selectedPresetAccent }

    var body: some View {
        ZStack {
            BBColor.background.ignoresSafeArea()
            LinearGradient(
                colors: [accent.opacity(0.16), BBColor.background.opacity(0.0), BBColor.background],
                startPoint: .topLeading,
                endPoint: .center
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    sheetHeader
                    if let result = studio.exportResult {
                        resultCard(result)
                    } else {
                        sourceCard
                        formatCard
                        chainCard
                        if let error = studio.exportError {
                            NoticeBanner(text: error, icon: "exclamationmark.triangle", tint: BBColor.red)
                        }
                        actionArea
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 26)
            }
        }
        .interactiveDismissDisabled(studio.isExporting)
    }

    private var sheetHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("OFFLINE EXPORT")
                    .font(.bbCaption(9))
                    .tracking(1.8)
                    .foregroundStyle(BBColor.textTertiary)
                Text(studio.exportResult == nil ? "Render enhanced audio" : "Export complete")
                    .font(.bbTitle(23))
                    .foregroundStyle(BBColor.textPrimary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(IconButtonStyle())
            .disabled(studio.isExporting)
            .opacity(studio.isExporting ? 0.35 : 1)
        }
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(eyebrow: "Source", title: "Input & voicing", trailing: studio.exportFormat.title)
            if let track = studio.currentTrack {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(accent.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: "music.note")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.displayTitle)
                            .font(.bbHeading(14))
                            .foregroundStyle(BBColor.textPrimary)
                            .lineLimit(2)
                        Text(track.detailLine)
                            .font(.bbMono(9, weight: .medium))
                            .foregroundStyle(BBColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Divider().background(BBColor.stroke)
            InfoRow(label: "Preset", value: studio.selectedPreset.name)
            InfoRow(label: "Intensity", value: "\(Int(studio.intensity * 100))%" + (studio.isCustomized ? " · edited" : ""), valueColor: accent)
            InfoRow(label: "45 Hz centre", value: String(format: "%.1f Hz", studio.parameters.bellFrequency), valueColor: BBColor.orange)
            InfoRow(label: "Limiter ceiling", value: BBFormat.dbNumber(studio.parameters.limiter.ceilingDB) + " dBFS", valueColor: BBColor.green)
            InfoRow(label: "Channel handling", value: "Stereo · source rate \(studio.currentTrack.map { String(format: "%.0f", $0.sampleRate) } ?? "—") Hz")
        }
        .glassCard(padding: 15)
    }

    private var formatCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "Output", title: "Format", trailing: studio.exportFormat.subtitle)
            HStack(spacing: 8) {
                ForEach(ExportFormat.allCases) { format in
                    FormatOptionCard(format: format, selected: studio.exportFormat == format, accent: accent) {
                        studio.exportFormat = format
                        studio.clearExportResult()
                    }
                    .disabled(studio.isExporting)
                    .opacity(studio.isExporting ? 0.5 : 1)
                }
            }
            if studio.exportFormat == .m4a {
                HStack(spacing: 8) {
                    Text("AAC bitrate")
                        .font(.bbBody(12))
                        .foregroundStyle(BBColor.textSecondary)
                    Spacer()
                    ForEach([128, 192, 256, 320], id: \.self) { rate in
                        ChipButton(title: "\(rate)k", isSelected: studio.exportBitrate == rate, tint: accent) {
                            studio.exportBitrate = rate
                        }
                        .disabled(studio.isExporting)
                    }
                }
                Text("M4A (AAC) is the primary compatibility format. After encoding, metadata is written by a lossless passthrough remux.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            } else if studio.exportFormat == .wav {
                Text("24-bit PCM WAV at the source sample rate. Title, artist, album and comment tags are appended as a RIFF LIST/INFO chunk.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("24-bit FLAC at the source sample rate. A VORBIS_COMMENT block carries title, artist, album and comment; embedded artwork is not written to FLAC.")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NoticeBanner(text: "The source file is never modified. Output is written to a temporary partial file and moved into Documents/Exports only after the encoder finishes.", icon: "folder", tint: BBColor.textSecondary)
        }
        .glassCard(padding: 15)
    }

    private var chainCard: some View {
        let p = studio.parameters
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(eyebrow: "Render Chain", title: "What will be applied", trailing: "FLOAT32 DSP")
            InfoRow(label: "EQ", value: String(format: "HPF %.0f · shelf %.0f Hz %@ dB · bell %.1f Hz %@ dB Q %.2f", p.highPassEnabled ? p.highPassFrequency : 0, p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB), p.bellFrequency, BBFormat.dbNumber(p.bellGainDB), p.bellQ))
            InfoRow(label: "Low-band waveform", value: "\(p.waveformMode.title) · drive \(String(format: "%.2f", p.waveformDrive)) · mix \(BBFormat.percent(p.waveformMix * 100))")
            InfoRow(label: "Harmonics", value: String(format: "H2 %.2f · H3 %.2f · mix %.0f%%", p.harmonic2Amount, p.harmonic3Amount, p.harmonicMix * 100))
            InfoRow(label: "Dynamics", value: String(format: "Full %.1f:1 · low-band %@ · transient %+.2f", p.compressor.ratio, p.multibandEnabled ? "on" : "off", p.transientAmount))
            InfoRow(label: "Soft clip", value: p.softClipEnabled ? String(format: "%@ dB · mix %.0f%%", BBFormat.dbNumber(p.softClipDriveDB), p.softClipMix * 100) : "Off")
            InfoRow(label: "Peak protection", value: String(format: "4× true-peak limiter · ceiling %@ dBFS", BBFormat.dbNumber(p.limiter.ceilingDB)), valueColor: BBColor.green)
        }
        .glassCard(padding: 15)
    }

    private var actionArea: some View {
        VStack(spacing: 10) {
            if studio.isExporting {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        HStack(spacing: 7) {
                            ProgressView().tint(accent).scaleEffect(0.85)
                            Text(studio.exportCancelRequested ? "Cancelling…" : studio.exportStage.rawValue)
                                .font(.bbHeading(13))
                                .foregroundStyle(BBColor.textPrimary)
                        }
                        Spacer()
                        Text(BBFormat.percent(studio.exportProgress * 100))
                            .font(.bbMono(13, weight: .bold))
                            .foregroundStyle(accent)
                    }
                    ProgressView(value: studio.exportProgress)
                        .tint(accent)
                    Text("Chunked pipeline: decode → analyse → EQ → waveform → harmonics → dynamics → limiter → encode. The UI stays responsive and the job can be cancelled safely.")
                        .font(.bbBody(11))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .background(BBColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(accent.opacity(0.35), lineWidth: 1))

                Button {
                    studio.cancelExport()
                } label: {
                    Label(studio.exportCancelRequested ? "Cancelling…" : "Cancel export", systemImage: "stop.circle")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.red, prominent: false))
                .disabled(studio.exportCancelRequested)
            } else {
                Button {
                    studio.startExport()
                } label: {
                    Label("Start export · \(studio.exportFormat.title)", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))
                .disabled(studio.currentTrack == nil)
            }
        }
    }

    private func resultCard(_ result: ExportResult) -> some View {
        VStack(spacing: 15) {
            ZStack {
                Circle()
                    .fill(BBColor.green.opacity(0.13))
                    .frame(width: 76, height: 76)
                Circle()
                    .stroke(BBColor.green.opacity(0.4), lineWidth: 1.2)
                    .frame(width: 76, height: 76)
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(BBColor.green)
            }
            .padding(.top, 6)

            VStack(spacing: 4) {
                Text(result.url.lastPathComponent)
                    .font(.bbHeading(16))
                    .foregroundStyle(BBColor.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text("\(result.format.title) · \(BBFormat.bytes(fileSize(result.url))) · \(String(format: "%.1f", result.durationSeconds)) s")
                    .font(.bbMono(10.5, weight: .medium))
                    .foregroundStyle(BBColor.textSecondary)
            }

            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(eyebrow: "Digital Check · Whole File", title: "Input → output", trailing: String(format: "%.1f s render", result.processingSeconds))
                InfoRow(label: "Low-band RMS", value: "\(BBFormat.dbNumber(result.before.lowBandEnergyDBFS)) → \(BBFormat.dbNumber(result.after.lowBandEnergyDBFS)) dBFS", valueColor: accent)
                InfoRow(label: "Full RMS", value: "\(BBFormat.dbNumber(result.before.rmsDBFS)) → \(BBFormat.dbNumber(result.after.rmsDBFS)) dBFS")
                InfoRow(label: "Sample peak", value: "\(BBFormat.dbNumber(result.before.peakDBFS)) → \(BBFormat.dbNumber(result.after.peakDBFS)) dBFS")
                InfoRow(label: "True peak estimate", value: "\(BBFormat.dbNumber(result.before.truePeakEstimateDBFS)) → \(BBFormat.dbNumber(result.after.truePeakEstimateDBFS)) dBFS", valueColor: BBColor.green)
                InfoRow(label: "Crest factor", value: "\(BBFormat.dbNumber(result.before.crestFactorDB)) → \(BBFormat.dbNumber(result.after.crestFactorDB)) dB")
                InfoRow(label: "THD estimate", value: "\(BBFormat.percent(result.before.thdEstimatePercent, digits: 1)) → \(BBFormat.percent(result.after.thdEstimatePercent, digits: 1))")
                InfoRow(label: "Metadata", value: result.metadataPreserved ? "Carried over where present" : "Not embedded for this file", valueColor: result.metadataPreserved ? BBColor.green : BBColor.amber)
            }
            .padding(13)
            .background(BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))

            NoticeBanner(text: "Saved in Documents/Exports (Files app → On My iPhone → Bass Boost). These are digital signal figures only; no real cone displacement was measured.", icon: "folder", tint: BBColor.textSecondary)

            ShareLink(item: result.url) {
                Label("Share or save \(result.format.title)", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))

            HStack(spacing: 9) {
                Button {
                    studio.clearExportResult()
                } label: {
                    Label("Export again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.electric, prominent: false))
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.textSecondary, prominent: false))
            }
        }
        .glassCard(padding: 16, strokeColor: BBColor.green.opacity(0.25))
    }

    private func fileSize(_ url: URL) -> String {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        return BBFormat.bytes(size)
    }
}