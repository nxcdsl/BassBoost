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
            Text("振膜实验室")
                .font(.bbCaption(9.5))
                .tracking(2.0)
                .foregroundStyle(BBColor.textTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text("45 Hz 测试台")
                    .font(.bbTitle(27))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "仅数字域", color: BBColor.amber, icon: "waveform")
            }
            Text("研究五种处理方案如何改变一段短时、限幅的低频信号。下方所有内容均由生成或处理后的真实波形计算得出——没有虚假动画，也不声称任何振膜位移。")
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
            SectionHeader(eyebrow: "测试信号", title: "短时、受限激励", trailing: "默认 45 Hz")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(format: "%.1f", lab.frequency))
                    .font(.bbMono(34, weight: .bold))
                    .foregroundStyle(BBColor.orange)
                Text("Hz")
                    .font(.bbHeading(15))
                    .foregroundStyle(BBColor.orange.opacity(0.8))
                Spacer()
                StatusBadge(text: "\(String(format: "%.1f", lab.durationSeconds)) 秒", color: BBColor.cyan, icon: "timer")
                StatusBadge(text: "\(String(format: "%.1f", lab.amplitudeDBFS)) dBFS", color: BBColor.green, icon: "speaker.wave.1")
            }
            ValueSlider(
                label: "测试频率",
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

            Text("波形")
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
                label: "信号电平（硬性上限 −6 dBFS）",
                value: $lab.amplitudeDBFS,
                range: -24 ... SignalGenerator.maximumAmplitudeDBFS,
                step: 0.5,
                accent: BBColor.green,
                valueText: String(format: "%.1f dBFS", lab.amplitudeDBFS),
                icon: "speaker.wave.1"
            )
            ValueSlider(
                label: "测试时长（硬性上限 8 秒；对比模式上限 6 秒）",
                value: $lab.durationSeconds,
                range: 0.5 ... SignalGenerator.maximumDurationSeconds,
                step: 0.25,
                accent: BBColor.cyan,
                valueText: String(format: "%.2f 秒", lab.durationSeconds),
                icon: "timer"
            )

            HStack(spacing: 7) {
                StatusBadge(text: "≤ 8 秒", color: BBColor.green, icon: "checkmark.shield")
                StatusBadge(text: "≤ −6 dBFS", color: BBColor.green, icon: "checkmark.shield")
                StatusBadge(text: "30 ms 淡入淡出", color: BBColor.cyan, icon: "waveform.path")
            }

            Divider().background(BBColor.stroke)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前处理链")
                        .font(.bbCaption(8.5))
                        .tracking(1.1)
                        .foregroundStyle(BBColor.textTertiary)
                    Text("\(studio.selectedPreset.name) · 强度 \(Int(studio.intensity * 100))%")
                        .font(.bbHeading(13))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                MiniActionButton(title: "在工作台编辑", icon: "slider.horizontal.3", tint: accent) {
                    studio.selectedTab = .home
                }
            }

            if studio.intensity <= 0.001 {
                NoticeBanner(text: "工作台处理强度为 0%。由于 EQ、波形与动态阶段均已旁通，各处理方案会与干声一致。", icon: "pause.circle", tint: BBColor.amber)
            }

            if lab.isStale {
                NoticeBanner(text: "上次运行后信号设置已改变。请重新运行对比，刷新所有数值与频谱。", icon: "arrow.clockwise", tint: BBColor.amber)
            }

            Button {
                lab.generate(preset: studio.selectedPreset, intensity: studio.intensity)
            } label: {
                HStack(spacing: 8) {
                    if lab.isGenerating {
                        ProgressView().tint(.white).scaleEffect(0.85)
                        Text("正在运行 5 种方案…")
                    } else {
                        Image(systemName: "play.circle.fill")
                        Text(lab.comparison == nil ? "运行 \(String(format: "%.0f", lab.frequency)) Hz 对比" : "重新运行对比")
                    }
                }
            }
            .buttonStyle(PressureButtonStyle(tint: accent, prominent: true))
            .disabled(lab.isGenerating)

            if lab.isGenerating {
                Text("先合成测试信号，再离线渲染干声、EQ 聚焦、谐波聚焦、动态聚焦与完整处理链。2.5 秒测试信号通常几秒内即可完成。")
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
                Text("实测振膜位移")
                    .font(.bbHeading(14))
                    .foregroundStyle(BBColor.textPrimary)
                Spacer()
                StatusBadge(text: "未测量", color: BBColor.amber)
            }
            Text("当前未连接麦克风、激光或振动传感器，因此本版本仅报告「相对驱动电平」与「估计低频能量」。真实位移读数需要经过校准的外部硬件及测量源标识；数据模型已预留 `measuredExcursionMM` 与 `measurementSource` 字段，供未来扩展使用。")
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
                    Text(playing ? "实时 · 生成信号播放中" : "频谱 · \(selected?.name ?? "—")")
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
                Label("峰值 \(BBFormat.hz(peak))", systemImage: "waveform.path.ecg")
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
                eyebrow: "方案对比",
                title: "干声与四条处理路径对比",
                trailing: String(format: "%.1f Hz · %@", comparison.request.frequencyHz, comparison.request.waveform.title)
            )
            Text("相对驱动电平 = 100 × 方案低频段 RMS ÷ 干声测试信号低频段 RMS。估计低频能量是指该方案 20–150 Hz 的 RMS。两者都是针对生成/处理后波形的数字域指标。")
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
                            StatusBadge(text: "播放中", color: BBColor.green, icon: "speaker.wave.2.fill")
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
                .accessibilityLabel(playingThis ? "暂停 \(scheme.name)" : "播放 \(scheme.name)")
            }

            HStack(spacing: 8) {
                labStatTile(label: "相对驱动", value: String(format: "%.1f%%", m.relativeDrivePercent), tint: accent)
                labStatTile(label: "低频能量", value: BBFormat.dbNumber(m.estimatedLowFrequencyEnergyDBFS) + " dBFS", tint: BBColor.orange)
                labStatTile(label: "THD 估算", value: BBFormat.percent(m.thdEstimatePercent, digits: 1), tint: BBColor.amber)
            }
            HStack(spacing: 8) {
                labStatTile(label: "RMS", value: BBFormat.dbNumber(m.rmsDBFS) + " dBFS", tint: BBColor.textPrimary)
                labStatTile(label: "峰值", value: BBFormat.dbNumber(m.peakDBFS) + " dBFS", tint: BBColor.cyan)
                labStatTile(label: "波峰因数", value: BBFormat.dbNumber(m.crestFactorDB) + " dB", tint: BBColor.textPrimary)
            }
            HStack(spacing: 8) {
                Text("f₀ \(BBFormat.hzDecimal(m.fundamentalHz))")
                Text("H2 \(harmonicText(m, index: 1))")
                Text("H3 \(harmonicText(m, index: 2))")
                Spacer(minLength: 0)
                Text("真峰值 \(BBFormat.dbNumber(m.truePeakEstimateDBFS))")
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
            SectionHeader(eyebrow: "谐波结构", title: selected?.name ?? "请选择方案", trailing: "相对 f₀")
            if let selected {
                HarmonicBarsView(harmonics: selected.metrics.harmonics, accent: studio.selectedPresetAccent)
                Text("在 45 Hz 测试信号下，跟踪的六个分音位于 45、90、135、180、225 和 270 Hz。点选上方的方案卡片即可查看其谐波平衡；柱状图与方案对比中使用的是同一组单频点估算值。")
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
                title: "尚无对比结果",
                message: "运行上方测试，生成一段受限测试信号，并对比干声、EQ 聚焦、谐波聚焦、动态聚焦与完整处理链。",
                actionTitle: "运行对比",
                action: { lab.generate(preset: studio.selectedPreset, intensity: studio.intensity) }
            )
        }
        .glassCard(padding: 15)
    }

    // MARK: - Save

    private var saveCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(eyebrow: "研究记录", title: "保存实验结果", trailing: lab.comparison == nil ? "暂无结果" : "JSON + CSV")
            Text("将测试设置、处理链名称、各方案数字指标、谐波以及「未测量」声明保存到 Documents/Lab Results。报告不内嵌原始 PCM，以保持文件小巧。")
                .font(.bbBody(11.5))
                .foregroundStyle(BBColor.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                lab.saveReport()
            } label: {
                Label("保存结果（JSON + CSV）", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(PressureButtonStyle(tint: studio.selectedPresetAccent, prominent: false))
            .disabled(lab.comparison == nil)

            if let json = lab.savedReportURL, let csv = lab.savedCSVURL {
                NoticeBanner(text: "已保存到 Documents/Lab Results：", icon: "checkmark.circle", tint: BBColor.green)
                HStack(spacing: 8) {
                    ShareLink(item: json) {
                        Label("分享 JSON", systemImage: "square.and.arrow.up")
                            .font(.bbCaption(11))
                            .foregroundStyle(BBColor.electric)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(BBColor.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.9))
                    }
                    ShareLink(item: csv) {
                        Label("分享 CSV", systemImage: "square.and.arrow.up")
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
            Label("安全与测量边界", systemImage: "exclamationmark.shield")
                .font(.bbCaption(11))
                .foregroundStyle(BBColor.amber)
            Text("测试信号均为短时片段，峰值硬性限制在 −6 dBFS，并带 30 ms 淡入淡出。在 \(PresetLibrary.targetDeviceName) 上请从中等音量开始；音箱自身的保护机制可能会在高电平下降低或限制输出——本应用绝不会绕过它。数字波形幅度并不等同于机械位移测量值。")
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