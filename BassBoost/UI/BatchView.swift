import SwiftUI
import BassBoostCore

struct BatchView: View {
    @EnvironmentObject private var studio: StudioModel

    private var preset: BassPreset { PresetLibrary.preset(id: studio.batchPresetID) }
    private var accent: Color { Color.accent(named: preset.accent) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                settingsCard
                if studio.isBatchRunning || studio.batchProgress > 0 {
                    progressCard
                }
                queueSection
                footnote
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 118)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("批量处理")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("队列与渲染")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "队列中 \(studio.batchItems.count) 首", color: accent, icon: "square.stack.3d.down.right")
            }
            Text("一次导入多首音频，套用同一套完整预设并逐首离线导出。文件会按顺序分块处理、限制内存占用，长音频无需一次性装入内存。")
                .font(.bbBody(12.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "批量设置", title: "预设与格式", trailing: preset.name.uppercased())

            Text("预设 · 以 100% 强度应用")
                .font(.bbCaption(8.5))
                .tracking(1.1)
                .foregroundStyle(BBColor.textTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PresetLibrary.all) { item in
                        let selected = item.id == studio.batchPresetID
                        Button {
                            studio.batchPresetID = item.id
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.accent(named: item.accent))
                                    .frame(width: 6, height: 6)
                                Text(item.name)
                                    .font(.bbCaption(11))
                                    .foregroundStyle(selected ? Color.white : BBColor.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(selected ? Color.accent(named: item.accent).opacity(0.22) : BBColor.surfaceHigh, in: Capsule())
                            .overlay(Capsule().stroke(selected ? Color.accent(named: item.accent).opacity(0.65) : BBColor.stroke, lineWidth: 0.9))
                        }
                        .buttonStyle(.plain)
                        .disabled(studio.isBatchRunning)
                    }
                }
                .padding(.vertical, 2)
            }
            Text(preset.tagline + " — " + preset.description)
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

            Text("输出格式")
                .font(.bbCaption(8.5))
                .tracking(1.1)
                .foregroundStyle(BBColor.textTertiary)
            HStack(spacing: 8) {
                ForEach(ExportFormat.allCases) { format in
                    FormatOptionCard(format: format, selected: studio.batchFormat == format, accent: accent) {
                        studio.batchFormat = format
                    }
                    .disabled(studio.isBatchRunning)
                    .opacity(studio.isBatchRunning ? 0.55 : 1)
                }
            }

            if studio.batchFormat == .m4a {
                HStack(spacing: 8) {
                    Text("AAC 码率")
                        .font(.bbBody(12))
                        .foregroundStyle(BBColor.textSecondary)
                    Spacer()
                    ForEach([128, 192, 256, 320], id: \.self) { rate in
                        ChipButton(title: "\(rate)k", isSelected: studio.batchBitrate == rate, tint: accent) {
                            studio.batchBitrate = rate
                        }
                        .disabled(studio.isBatchRunning)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    studio.presentImporter(forBatch: true)
                } label: {
                    Label("添加音频", systemImage: "plus")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.electric, prominent: false))
                .disabled(studio.isBatchRunning)
                .opacity(studio.isBatchRunning ? 0.5 : 1)

                if studio.isBatchRunning {
                    Button {
                        studio.cancelBatch()
                    } label: {
                        Label("取消", systemImage: "stop.circle")
                    }
                    .buttonStyle(PressureButtonStyle(tint: BBColor.red, prominent: true))
                } else {
                    Button {
                        studio.startBatch()
                    } label: {
                        Label("开始批量处理", systemImage: "play.fill")
                    }
                    .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))
                    .disabled(!hasRunnableItems)
                    .opacity(hasRunnableItems ? 1 : 0.45)
                }
            }

            if let reason = blockingReason {
                NoticeBanner(text: reason, icon: "info.circle", tint: BBColor.amber)
            }
        }
        .glassCard(padding: 15)
    }

    private var hasRunnableItems: Bool {
        studio.batchItems.contains { $0.status == .pending || $0.status == .failed || $0.status == .cancelled }
    }

    private var blockingReason: String? {
        guard !studio.isBatchRunning, !hasRunnableItems else { return nil }
        if let failed = studio.batchItems.first(where: { $0.status == .failed }) {
            return "没有可处理的文件。\(failed.track.name) 处理失败：\(failed.errorMessage ?? "未知错误")。请将其移除或添加其他文件。"
        }
        return nil
    }

    private var progressCard: some View {
        let completed = studio.batchItems.filter { $0.status == .completed }.count
        let failed = studio.batchItems.filter { $0.status == .failed }.count
        let running = studio.batchItems.first(where: { $0.status == .running })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(eyebrow: "批量进度", title: studio.isBatchRunning ? "正在渲染" : "已停止", trailing: "\(Int(studio.batchProgress * 100))%")
                if studio.isBatchRunning {
                    Button {
                        studio.cancelBatch()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(IconButtonStyle())
                    .padding(.leading, 6)
                }
            }
            ProgressView(value: studio.batchProgress)
                .tint(accent)
            HStack(spacing: 12) {
                Label("完成 \(completed) 首", systemImage: "checkmark.circle")
                    .foregroundStyle(BBColor.green)
                if failed > 0 {
                    Label("失败 \(failed) 首", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(BBColor.red)
                }
                Spacer()
                if let running {
                    Text("\(running.stage.rawValue) · \(running.track.displayTitle)")
                        .foregroundStyle(BBColor.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .font(.bbCaption(10.5))
        }
        .glassCard(padding: 14, strokeColor: accent.opacity(0.3))
    }

    private var queueSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(eyebrow: "渲染队列", title: "文件", trailing: "顺序处理")
                if !studio.batchItems.isEmpty {
                    Button("清除已完成") {
                        studio.clearFinishedBatchItems()
                    }
                    .font(.bbCaption(11))
                    .foregroundStyle(BBColor.electric)
                    .disabled(studio.isBatchRunning)
                    .padding(.leading, 6)
                }
            }

            if studio.batchItems.isEmpty {
                EmptyStateView(
                    icon: "square.stack.3d.down.right",
                    title: "队列为空",
                    message: "添加 M4A、MP3、WAV、FLAC、AAC、AIFF 或 OGG 文件。文件会复制到应用的 Imports 文件夹，并保留至你从队列中移除为止。",
                    actionTitle: "添加音频文件",
                    action: { studio.presentImporter(forBatch: true) }
                )
            } else {
                ForEach(Array(studio.batchItems.enumerated()), id: \.element.id) { index, item in
                    batchRow(item, index: index)
                }
            }
        }
        .glassCard(padding: 15)
    }

    private func batchRow(_ item: BatchItem, index: Int) -> some View {
        let statusColor = color(for: item.status)
        let active = studio.batchItems.first(where: { $0.id == item.id }) ?? item
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                Text(String(format: "%02d", index + 1))
                    .font(.bbMono(11, weight: .bold))
                    .foregroundStyle(statusColor)
                    .frame(width: 30, height: 30)
                    .background(statusColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(statusColor.opacity(0.28), lineWidth: 0.8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.track.displayTitle)
                        .font(.bbHeading(14))
                        .foregroundStyle(BBColor.textPrimary)
                        .lineLimit(2)
                    Text(item.track.detailLine)
                        .font(.bbMono(9, weight: .medium))
                        .foregroundStyle(BBColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                StatusBadge(text: statusLabel(active), color: statusColor, icon: statusIcon(active.status))
            }

            if active.status == .running {
                VStack(spacing: 4) {
                    ProgressView(value: active.progress)
                        .tint(accent)
                    HStack {
                        Text(active.stage.rawValue)
                        Spacer()
                        Text(BBFormat.percent(active.progress * 100))
                    }
                    .font(.bbMono(9, weight: .medium))
                    .foregroundStyle(BBColor.textSecondary)
                }
            }

            if active.status == .completed, let result = active.result {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(BBColor.green)
                        Text(result.url.lastPathComponent)
                            .font(.bbMono(10, weight: .semibold))
                            .foregroundStyle(BBColor.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        ShareLink(item: result.url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .font(.bbCaption(10))
                                .foregroundStyle(BBColor.electric)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(BBColor.electric.opacity(0.12), in: Capsule())
                                .overlay(Capsule().stroke(BBColor.electric.opacity(0.3), lineWidth: 0.8))
                        }
                    }
                    Text("低频段 \(BBFormat.dbNumber(result.before.lowBandEnergyDBFS)) → \(BBFormat.dbNumber(result.after.lowBandEnergyDBFS)) dBFS · 峰值 \(BBFormat.dbNumber(result.after.truePeakEstimateDBFS)) dBFS · 渲染 \(String(format: "%.1f", result.processingSeconds)) 秒 · \(result.metadataPreserved ? "元数据已保留" : "标签未保留")")
                        .font(.bbMono(9, weight: .medium))
                        .foregroundStyle(BBColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(9)
                .background(BBColor.green.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(BBColor.green.opacity(0.18), lineWidth: 0.8))
            }

            if active.status == .failed || active.status == .cancelled {
                Text(active.errorMessage ?? "处理失败")
                    .font(.bbBody(11))
                    .foregroundStyle(active.status == .failed ? BBColor.red : BBColor.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if active.status == .completed, let result = active.result {
                    Text("\(result.format.title) · \(fileSize(result.url))")
                        .font(.bbMono(9, weight: .medium))
                        .foregroundStyle(BBColor.textTertiary)
                }
                Spacer()
                if !studio.isBatchRunning && active.status != .running {
                    Button {
                        studio.removeBatchItem(active.id)
                    } label: {
                        Label(active.status == .completed ? "从队列移除" : "移除", systemImage: "trash")
                            .font(.bbCaption(10))
                            .foregroundStyle(BBColor.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(BBColor.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(active.status == .running ? accent.opacity(0.5) : BBColor.stroke, lineWidth: 0.9))
    }

    private func statusLabel(_ item: BatchItem) -> String {
        switch item.status {
        case .pending: return "排队中"
        case .running: return "\(Int(item.progress * 100))%"
        case .completed: return "完成"
        case .failed: return "失败"
        case .cancelled: return "已取消"
        }
    }

    private func statusIcon(_ status: BatchStatus) -> String? {
        switch status {
        case .pending: return "clock"
        case .running: return "waveform"
        case .completed: return "checkmark"
        case .failed: return "exclamationmark.triangle"
        case .cancelled: return "stop"
        }
    }

    private func color(for status: BatchStatus) -> Color {
        switch status {
        case .pending: return BBColor.textSecondary
        case .running: return accent
        case .completed: return BBColor.green
        case .failed: return BBColor.red
        case .cancelled: return BBColor.amber
        }
    }

    private func fileSize(_ url: URL) -> String {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        return BBFormat.bytes(size)
    }

    private var footnote: some View {
        VStack(spacing: 4) {
            Text("输出文件保存在 Documents/Exports，可在文件 App 中查看。所有处理均在本机完成，不会上传。")
            Text("批量处理会以 100% 强度使用所选预设；每个文件都会启用真峰值限制器。")
        }
        .font(.bbCaption(10))
        .foregroundStyle(BBColor.textTertiary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 10)
        .padding(.top, 2)
    }
}