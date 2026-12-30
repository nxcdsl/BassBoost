import SwiftUI
import BassBoostCore

struct HomeView: View {
    @EnvironmentObject private var studio: StudioModel

    private let frequencyChips: [Double] = [30, 35, 40, 45, 50, 55, 60, 70]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                brandHeader
                currentFileCard
                spectrumCard
                coreControlCard
                presetCard
                abMonitorCard
                exportEntryCard
                footerNote
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 118)
        }
    }

    // MARK: - Header

    private var brandHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [BBColor.violet, BBColor.violetDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
                    .shadow(color: BBColor.violet.opacity(0.55), radius: 12, y: 4)
                Image(systemName: "waveform.path")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("低音")
                        .font(.bbDisplay(25))
                        .foregroundStyle(BBColor.textPrimary)
                    Text("增强")
                        .font(.bbDisplay(25))
                        .foregroundStyle(Color.accent(named: studio.selectedPreset.accent))
                }
                .tracking(-0.5)
                Text("BASS BOOST · 最大视觉冲程版")
                    .font(.bbCaption(8.5))
                    .tracking(1.9)
                    .foregroundStyle(BBColor.textTertiary)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 5) {
                StatusBadge(text: "45 Hz 聚焦", color: BBColor.orange, icon: "scope")
                Text("v1.2.2 · 简体中文")
                    .font(.bbMono(9, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
            }
        }
    }

    // MARK: - Current file

    private var currentFileCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "当前音频", title: "源文件", trailing: studio.currentTrack?.formatLabel ?? "无")
            if let track = studio.currentTrack {
                loadedFile(track)
            } else {
                EmptyStateView(
                    icon: "doc.badge.plus",
                    title: "载入音频开始使用",
                    message: "M4A · MP3 · WAV · FLAC · AAC · AIFF · OGG\n导入你的音乐，或先用内置的 45 Hz 参考节奏体验。",
                    actionTitle: "导入音频",
                    action: { studio.presentImporter(forBatch: false) }
                )
                Button {
                    studio.loadBundledDemo()
                } label: {
                    Label("载入内置 45 Hz 参考音频", systemImage: "waveform.badge.plus")
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.electric, prominent: false))
            }
        }
        .glassCard(padding: 15)
    }

    private func loadedFile(_ track: AudioTrack) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(BBColor.violet.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "music.note.list")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(BBColor.electric)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.displayTitle)
                        .font(.bbHeading(16))
                        .foregroundStyle(BBColor.textPrimary)
                        .lineLimit(2)
                    Text(track.detailLine)
                        .font(.bbMono(9.5, weight: .medium))
                        .foregroundStyle(BBColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 7) {
                if studio.isAnalyzing {
                    StatusBadge(text: "分析中 \(Int(studio.analysisProgress * 100))%", color: BBColor.orange, icon: "waveform.badge.magnifyingglass")
                } else {
                    StatusBadge(text: "分析完成", color: BBColor.green, icon: "checkmark.circle")
                }
                if studio.isRenderingPreview {
                    StatusBadge(text: "正在渲染预览", color: BBColor.cyan, icon: "arrow.triangle.2.circlepath")
                }
                Spacer(minLength: 0)
                MiniActionButton(title: "替换", icon: "folder", tint: BBColor.electric) {
                    studio.presentImporter(forBatch: false)
                }
            }

            if studio.isAnalyzing {
                ProgressView(value: studio.analysisProgress)
                    .tint(BBColor.orange)
                    .scaleEffect(x: 1, y: 0.8, anchor: .center)
            }
        }
    }

    // MARK: - Spectrum

    private var spectrumCard: some View {
        let snapshot = studio.displaySpectrum
        let isLive = studio.isLiveSpectrum
        return SpectrumPanel(
            bars: snapshot.bars,
            isLive: isLive,
            peakHz: snapshot.peakFrequencyHz,
            rmsDB: snapshot.rmsDBFS,
            accent: studio.selectedPresetAccent
        )
    }

    // MARK: - 45 Hz core control

    private var coreControlCard: some View {
        let accent = studio.selectedPresetAccent
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "核心控制", title: "45 Hz 中心", trailing: studio.isCustomized ? "自定义" : studio.selectedPreset.name)
            HStack(alignment: .top, spacing: 4) {
                KnobView(
                    label: "中心频率",
                    value: Binding(
                        get: { studio.parameters.bellFrequency },
                        set: { studio.setCenterFrequency($0) }
                    ),
                    range: PresetLibrary.centerFrequencyRange,
                    step: 0.5,
                    accent: BBColor.orange,
                    size: 146,
                    valueText: { String(format: "%.1f Hz", $0) },
                    caption: "30–80 Hz · 默认 45"
                )
                KnobView(
                    label: "处理强度",
                    value: Binding(
                        get: { studio.intensity },
                        set: { studio.intensity = $0 }
                    ),
                    range: 0 ... 1,
                    step: 0.01,
                    accent: accent,
                    size: 146,
                    valueText: { String(format: "%.0f%%", $0 * 100) },
                    caption: "0% = 完全旁通"
                )
            }
            .frame(maxWidth: .infinity)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(frequencyChips, id: \.self) { freq in
                        ChipButton(
                            title: String(format: "%.0f Hz", freq),
                            isSelected: abs(studio.parameters.bellFrequency - freq) < 0.26,
                            tint: BBColor.orange
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                studio.setCenterFrequency(freq)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Text("拖动旋钮或点选频率。中心旋钮用于调整主钟形滤波器（Bell）的中心频率；宽频低架滤波器仍会塑造整个 30–80 Hz 频段。45 Hz 是经验听感参考，并非实测硬件谐振点。")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

            if studio.intensity <= 0.001 {
                NoticeBanner(text: "处理强度为 0%：所有 DSP 阶段均已旁通，仅由真峰值限制器守护输出。", icon: "pause.circle", tint: BBColor.amber)
            }
        }
        .glassCard(padding: 15)
    }

    // MARK: - Preset

    private var presetCard: some View {
        let preset = studio.selectedPreset
        let accent = Color.accent(named: preset.accent)
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "当前预设", title: "音色取向", trailing: "预设 \(preset.number)")
            HStack(alignment: .top, spacing: 11) {
                Text(preset.number)
                    .font(.bbMono(21, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 42, height: 42)
                    .background(accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(accent.opacity(0.28), lineWidth: 1))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(preset.name)
                            .font(.bbTitle(20))
                            .foregroundStyle(BBColor.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if studio.isCustomized {
                            StatusBadge(text: "已编辑", color: BBColor.amber)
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PresetLibrary.all) { item in
                        let selected = item.id == preset.id
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                studio.selectPreset(item)
                            }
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
                    }
                }
                .padding(.vertical, 2)
            }

            if studio.isCustomized {
                Button {
                    studio.resetToSelectedPreset()
                } label: {
                    Label("重置为 \(preset.name)", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(PressureButtonStyle(tint: BBColor.amber, prominent: false))
            }

            Button {
                studio.selectedTab = .presets
            } label: {
                HStack {
                    Text("打开预设管理")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: false))
        }
        .glassCard(padding: 15)
    }

    // MARK: - A/B monitor

    private var abMonitorCard: some View {
        let accent = studio.selectedPresetAccent
        let ready = studio.previewPair != nil && studio.player.isReady && !studio.isRenderingPreview
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeader(eyebrow: "A/B 监听", title: "对比原声与处理后", trailing: studio.isRenderingPreview ? "渲染中" : (ready ? "就绪" : "等待中"))
            ABToggle(
                processed: Binding(
                    get: { studio.player.isProcessed },
                    set: { studio.player.setMode(processed: $0) }
                ),
                accent: accent,
                disabled: !ready
            )
            playbackTimeline(accent: accent, ready: ready)
            transportRow(accent: accent, ready: ready)

            if ready, let after = studio.previewProcessedMetrics, studio.metrics.frameCount > 0 {
                deltaStrip(before: studio.metrics, after: after, accent: accent)
            }

            if studio.isRenderingPreview {
                HStack(spacing: 8) {
                    ProgressView().tint(BBColor.cyan).scaleEffect(0.8)
                    Text("正在用完整处理链渲染 24 秒预览…")
                        .font(.bbCaption(11))
                        .foregroundStyle(BBColor.textSecondary)
                }
            } else if let error = studio.previewError {
                NoticeBanner(text: error, icon: "exclamationmark.triangle", tint: BBColor.red)
            } else if let playerError = studio.player.errorMessage {
                NoticeBanner(text: playerError, icon: "exclamationmark.triangle", tint: BBColor.red)
            } else {
                Text("预览取曲目 20% 位置起的至多 24 秒片段，两段音频使用完全相同的 20 ms 淡入淡出。切换 A/B 会保持精确播放位置，让你只听到 DSP 带来的变化。")
                    .font(.bbBody(11.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 15)
    }

    private func playbackTimeline(accent: Color, ready: Bool) -> some View {
        let duration = max(studio.player.duration, 0.01)
        return VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { min(studio.player.currentTime, duration) },
                    set: { studio.player.seek(toFraction: $0 / duration) }
                ),
                in: 0 ... duration
            )
            .tint(accent)
            .disabled(!ready)
            HStack {
                Text(BBFormat.time(studio.player.currentTime))
                Spacer()
                Text((studio.player.isProcessed ? "处理后" : "原声") + " · 24 秒预览")
                    .foregroundStyle(studio.player.isProcessed ? accent : BBColor.textTertiary)
                Spacer()
                Text(BBFormat.time(studio.player.duration))
            }
            .font(.bbMono(9.5, weight: .medium))
            .foregroundStyle(BBColor.textSecondary)
        }
    }

    private func transportRow(accent: Color, ready: Bool) -> some View {
        HStack(spacing: 18) {
            Button {
                studio.player.stop()
            } label: {
                Image(systemName: "stop.fill")
            }
            .buttonStyle(IconButtonStyle())
            .disabled(!ready)
            .opacity(ready ? 1 : 0.4)

            Button {
                let duration = max(studio.player.duration, 1)
                let target = ((studio.player.currentTime - 10) / duration).clamped(to: 0 ... 1)
                studio.player.seek(toFraction: target)
            } label: {
                Image(systemName: "gobackward.10")
            }
            .buttonStyle(IconButtonStyle())
            .disabled(!ready)
            .opacity(ready ? 1 : 0.4)

            Button {
                studio.player.togglePlay()
            } label: {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [accent, accent.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 62, height: 62)
                        .shadow(color: accent.opacity(0.45), radius: 16, y: 6)
                    Image(systemName: studio.player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: studio.player.isPlaying ? 0 : 1.5)
                }
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .opacity(ready ? 1 : 0.45)

            Button {
                let duration = max(studio.player.duration, 1)
                let target = ((studio.player.currentTime + 10) / duration).clamped(to: 0 ... 1)
                studio.player.seek(toFraction: target)
            } label: {
                Image(systemName: "goforward.10")
            }
            .buttonStyle(IconButtonStyle())
            .disabled(!ready)
            .opacity(ready ? 1 : 0.4)

            Button {
                studio.schedulePreviewRender(immediate: true)
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(IconButtonStyle(active: studio.isRenderingPreview))
            .disabled(studio.currentTrack == nil || studio.isRenderingPreview)
            .opacity(studio.currentTrack == nil ? 0.4 : 1)
        }
        .frame(maxWidth: .infinity)
    }

    private func deltaStrip(before: AudioMetrics, after: AudioMetrics, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("数字信号 · 预览片段 · 原声 → 处理后")
                .font(.bbCaption(8.5))
                .tracking(1.1)
                .foregroundStyle(BBColor.textTertiary)
            HStack(spacing: 8) {
                DeltaStat(
                    label: "低频段 RMS",
                    before: BBFormat.dbNumber(before.lowBandEnergyDBFS),
                    after: BBFormat.dbNumber(after.lowBandEnergyDBFS),
                    tint: accent
                )
                DeltaStat(
                    label: "THD 估算",
                    before: BBFormat.percent(before.thdEstimatePercent, digits: 1),
                    after: BBFormat.percent(after.thdEstimatePercent, digits: 1),
                    tint: BBColor.orange
                )
                DeltaStat(
                    label: "真峰值",
                    before: BBFormat.dbNumber(before.truePeakEstimateDBFS),
                    after: BBFormat.dbNumber(after.truePeakEstimateDBFS),
                    tint: BBColor.cyan
                )
            }
        }
    }

    // MARK: - Export entry

    private var exportEntryCard: some View {
        let accent = studio.selectedPresetAccent
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(eyebrow: "输出", title: "导出增强音频", trailing: studio.exportFormat.title)
            HStack(spacing: 8) {
                ForEach(ExportFormat.allCases) { format in
                    FormatOptionCard(
                        format: format,
                        selected: studio.exportFormat == format,
                        accent: accent
                    ) {
                        studio.exportFormat = format
                        studio.clearExportResult()
                    }
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(BBColor.green)
                Text("离线渲染 · 保留原始元数据 · 限制器上限 \(BBFormat.dbNumber(studio.parameters.limiter.ceilingDB)) dBFS")
                    .font(.bbCaption(10.5))
                    .foregroundStyle(BBColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                studio.clearExportResult()
                studio.showExportSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                    Text(studio.currentTrack == nil ? "导入音频后可导出" : "导出 \(studio.exportFormat.title)")
                }
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))
            .disabled(studio.currentTrack == nil)
            .opacity(studio.currentTrack == nil ? 0.45 : 1)
        }
        .glassCard(padding: 15)
    }

    private var footerNote: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "speaker.wave.2")
                Text("初始设备参考：\(PresetLibrary.targetDeviceName)")
            }
            Text("本应用所有仪表与图表测量的都是数字信号。未连接麦克风、激光或振动传感器，因此不声称任何振膜位移。")
                .multilineTextAlignment(.center)
                .lineSpacing(2)
        }
        .font(.bbCaption(10))
        .foregroundStyle(BBColor.textTertiary)
        .padding(.horizontal, 10)
        .padding(.top, 2)
    }
}

// MARK: - Small home widgets

struct ABToggle: View {
    @Binding var processed: Bool
    let accent: Color
    var disabled: Bool

    var body: some View {
        HStack(spacing: 4) {
            segment(title: "A · 原声", selected: !processed) { processed = false }
            segment(title: "B · 处理后", selected: processed) { processed = true }
        }
        .padding(4)
        .background(BBColor.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(BBColor.stroke, lineWidth: 1))
        .opacity(disabled ? 0.55 : 1)
        .disabled(disabled)
    }

    private func segment(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.bbHeading(13))
                .foregroundStyle(selected ? Color.white : BBColor.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [accent.opacity(0.85), accent.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: accent.opacity(0.3), radius: 8, y: 3)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

struct FormatOptionCard: View {
    let format: ExportFormat
    let selected: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: format.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? accent : BBColor.textSecondary)
                    Text(format.title)
                        .font(.bbMono(13, weight: .bold))
                        .foregroundStyle(selected ? BBColor.textPrimary : BBColor.textSecondary)
                    Spacer(minLength: 0)
                }
                Text(format.subtitle)
                    .font(.bbCaption(8.5))
                    .foregroundStyle(BBColor.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? accent.opacity(0.12) : BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(selected ? accent.opacity(0.68) : BBColor.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}