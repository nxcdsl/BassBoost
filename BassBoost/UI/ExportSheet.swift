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
                Text("离线导出")
                    .font(.bbCaption(9))
                    .tracking(1.8)
                    .foregroundStyle(BBColor.textTertiary)
                Text(studio.exportResult == nil ? "渲染增强音频" : "导出完成")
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
            SectionHeader(eyebrow: "源音频", title: "输入与音色", trailing: studio.exportFormat.title)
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
            InfoRow(label: "预设", value: studio.selectedPreset.name)
            InfoRow(label: "处理强度", value: "\(Int(studio.intensity * 100))%" + (studio.isCustomized ? " · 已编辑" : ""), valueColor: accent)
            InfoRow(label: "45 Hz 中心频率", value: String(format: "%.1f Hz", studio.parameters.bellFrequency), valueColor: BBColor.orange)
            InfoRow(label: "限制器上限", value: BBFormat.dbNumber(studio.parameters.limiter.ceilingDB) + " dBFS", valueColor: BBColor.green)
            InfoRow(label: "声道处理", value: "立体声 · 源采样率 \(studio.currentTrack.map { String(format: "%.0f", $0.sampleRate) } ?? "—") Hz")
        }
        .glassCard(padding: 15)
    }

    private var formatCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "输出", title: "格式", trailing: studio.exportFormat.subtitle)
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
                    Text("AAC 码率")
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
                Text("M4A (AAC) 是优先推荐的兼容格式。编码完成后，会通过无损直通重封装写入元数据。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            } else if studio.exportFormat == .wav {
                Text("源采样率的 24-bit PCM WAV。标题、艺术家、专辑和备注标签会写入 RIFF LIST/INFO 块。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("源采样率的 24-bit FLAC。标题、艺术家、专辑和备注写入 VORBIS_COMMENT 块；FLAC 不写入内嵌封面。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NoticeBanner(text: "源文件永远不会被修改。输出先写入临时未完成文件，编码器完成后才会移入 Documents/Exports。", icon: "folder", tint: BBColor.textSecondary)
        }
        .glassCard(padding: 15)
    }

    private var chainCard: some View {
        let p = studio.parameters
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(eyebrow: "渲染链", title: "将应用的处理", trailing: "FLOAT32 DSP")
            InfoRow(label: "EQ", value: String(format: "HPF %.0f · 低架 %.0f Hz %@ dB · Bell %.1f Hz %@ dB Q %.2f", p.highPassEnabled ? p.highPassFrequency : 0, p.lowShelfFrequency, BBFormat.dbNumber(p.lowShelfGainDB), p.bellFrequency, BBFormat.dbNumber(p.bellGainDB), p.bellQ))
            InfoRow(label: "低频段波形", value: "\(p.waveformMode.title) · 驱动 \(String(format: "%.2f", p.waveformDrive)) · 混合 \(BBFormat.percent(p.waveformMix * 100))")
            InfoRow(label: "谐波", value: String(format: "H2 %.2f · H3 %.2f · 混合 %.0f%%", p.harmonic2Amount, p.harmonic3Amount, p.harmonicMix * 100))
            InfoRow(label: "动态处理", value: String(format: "全频段 %.1f:1 · 低频段 %@ · 瞬态 %+.2f", p.compressor.ratio, p.multibandEnabled ? "开" : "关", p.transientAmount))
            InfoRow(label: "软削波", value: p.softClipEnabled ? String(format: "%@ dB · 混合 %.0f%%", BBFormat.dbNumber(p.softClipDriveDB), p.softClipMix * 100) : "关闭")
            InfoRow(label: "峰值保护", value: String(format: "4× 真峰值限制器 · 上限 %@ dBFS", BBFormat.dbNumber(p.limiter.ceilingDB)), valueColor: BBColor.green)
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
                            Text(studio.exportCancelRequested ? "正在取消…" : studio.exportStage.rawValue)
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
                    Text("分块处理链：解码 → 分析 → EQ → 波形 → 谐波 → 动态 → 限制器 → 编码。界面保持响应，任务可安全取消。")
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
                    Label(studio.exportCancelRequested ? "正在取消…" : "取消导出", systemImage: "stop.circle")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.red, prominent: false))
                .disabled(studio.exportCancelRequested)
            } else {
                Button {
                    studio.startExport()
                } label: {
                    Label("开始导出 · \(studio.exportFormat.title)", systemImage: "square.and.arrow.up")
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
                Text("\(result.format.title) · \(fileSize(result.url)) · \(String(format: "%.1f", result.durationSeconds)) 秒")
                    .font(.bbMono(10.5, weight: .medium))
                    .foregroundStyle(BBColor.textSecondary)
            }

            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(eyebrow: "数字检查 · 整文件", title: "输入 → 输出", trailing: String(format: "渲染 %.1f 秒", result.processingSeconds))
                InfoRow(label: "低频段 RMS", value: "\(BBFormat.dbNumber(result.before.lowBandEnergyDBFS)) → \(BBFormat.dbNumber(result.after.lowBandEnergyDBFS)) dBFS", valueColor: accent)
                InfoRow(label: "全频段 RMS", value: "\(BBFormat.dbNumber(result.before.rmsDBFS)) → \(BBFormat.dbNumber(result.after.rmsDBFS)) dBFS")
                InfoRow(label: "采样峰值", value: "\(BBFormat.dbNumber(result.before.peakDBFS)) → \(BBFormat.dbNumber(result.after.peakDBFS)) dBFS")
                InfoRow(label: "真峰值估算", value: "\(BBFormat.dbNumber(result.before.truePeakEstimateDBFS)) → \(BBFormat.dbNumber(result.after.truePeakEstimateDBFS)) dBFS", valueColor: BBColor.green)
                InfoRow(label: "波峰因数", value: "\(BBFormat.dbNumber(result.before.crestFactorDB)) → \(BBFormat.dbNumber(result.after.crestFactorDB)) dB")
                InfoRow(label: "THD 估算", value: "\(BBFormat.percent(result.before.thdEstimatePercent, digits: 1)) → \(BBFormat.percent(result.after.thdEstimatePercent, digits: 1))")
                InfoRow(label: "元数据", value: result.metadataPreserved ? "已有元数据已保留" : "此文件未嵌入元数据", valueColor: result.metadataPreserved ? BBColor.green : BBColor.amber)
            }
            .padding(13)
            .background(BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))

            NoticeBanner(text: "保存在 Documents/Exports（文件 App → 我的 iPhone → Bass Boost）。这些只是数字信号指标，未测量真实振膜位移。", icon: "folder", tint: BBColor.textSecondary)

            ShareLink(item: result.url) {
                Label("分享或保存 \(result.format.title)", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))

            HStack(spacing: 9) {
                Button {
                    studio.clearExportResult()
                } label: {
                    Label("再次导出", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.electric, prominent: false))
                Button {
                    dismiss()
                } label: {
                    Text("完成")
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