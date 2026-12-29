import Foundation
import SwiftUI
import Combine
import AVFoundation
import BassBoostCore

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case dsp
    case lab
    case presets
    case batch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "工作台"
        case .dsp: return "高级 DSP"
        case .lab: return "振膜实验室"
        case .presets: return "预设管理"
        case .batch: return "批量处理"
        }
    }

    var icon: String {
        switch self {
        case .home: return "waveform"
        case .dsp: return "slider.horizontal.3"
        case .lab: return "scope"
        case .presets: return "square.stack.3d.up"
        case .batch: return "square.stack.3d.down.right"
        }
    }
}

enum BatchStatus: Equatable {
    case pending
    case running
    case completed
    case failed
    case cancelled
}

struct BatchItem: Identifiable, Equatable {
    let id: UUID
    let track: AudioTrack
    var status: BatchStatus = .pending
    var progress: Double = 0
    var stage: ProcessingStage = .reading
    var result: ExportResult?
    var errorMessage: String?
}

@MainActor
final class StudioModel: ObservableObject {
    // MARK: - Navigation / browser

    @Published var selectedTab: AppTab = .home
    @Published var currentTrack: AudioTrack?
    @Published var showExportSheet = false
    @Published var alertMessage: String?

    // MARK: - Analysis

    @Published private(set) var metrics: AudioMetrics = .empty
    @Published private(set) var averageSpectrum: SpectrumSnapshot = .silent
    @Published private(set) var isAnalyzing = false
    @Published private(set) var analysisProgress: Double = 0

    // MARK: - Preset / parameters

    @Published private(set) var selectedPreset: BassPreset = PresetLibrary.preset(id: PresetLibrary.defaultPresetID)
    @Published var parameters: DSPParameters = PresetLibrary.preset(id: PresetLibrary.defaultPresetID).renderParameters() {
        didSet {
            guard oldValue != parameters else { return }
            if !isApplyingPreset { isCustomized = true }
            schedulePreviewRender()
        }
    }
    @Published var intensity: Double = 1.0 {
        didSet {
            guard oldValue != intensity else { return }
            applyIntensity()
        }
    }
    @Published private(set) var isCustomized = false
    private var isApplyingPreset = false

    // MARK: - Preview / playback

    let player = PlayerController()
    @Published private(set) var previewPair: PreviewPair?
    @Published private(set) var isRenderingPreview = false
    @Published private(set) var previewError: String?

    private var cancellables = Set<AnyCancellable>()
    private var analysisTask: Task<Void, Never>?
    private var analysisFlag: CancellationFlag?
    private var previewTask: Task<Void, Never>?
    private var previewDebounceTask: Task<Void, Never>?
    private var previewFlag: CancellationFlag?
    private var previewGeneration = 0
    private var activePreviewURLs: [URL] = []

    // MARK: - Export

    @Published var exportFormat: ExportFormat = .m4a
    @Published var exportBitrate: Int = 256
    @Published private(set) var isExporting = false
    @Published private(set) var exportProgress: Double = 0
    @Published private(set) var exportStage: ProcessingStage = .reading
    @Published private(set) var exportResult: ExportResult?
    @Published private(set) var exportError: String?
    @Published private(set) var exportCancelRequested = false
    private var exportTask: Task<Void, Never>?
    private var exportFlag: CancellationFlag?
    private var exportGeneration = 0

    // MARK: - Batch

    @Published var batchItems: [BatchItem] = []
    @Published var batchPresetID: String = PresetLibrary.defaultPresetID
    @Published var batchFormat: ExportFormat = .m4a
    @Published var batchBitrate: Int = 256
    @Published private(set) var isBatchRunning = false
    @Published private(set) var batchProgress: Double = 0
    private var batchTask: Task<Void, Never>?
    private var batchFlag: CancellationFlag?
    private var batchGeneration = 0

    // MARK: - Init

    init() {
        player.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Computed display values

    var displaySpectrum: SpectrumSnapshot {
        if player.isPlaying, !player.liveSpectrum.bars.isEmpty {
            return player.liveSpectrum
        }
        return averageSpectrum
    }

    var isLiveSpectrum: Bool {
        player.isPlaying && !player.liveSpectrum.bars.isEmpty
    }

    var previewProcessedMetrics: AudioMetrics? {
        previewPair?.processedMetrics
    }

    var hasTrack: Bool { currentTrack != nil }

    var playbackFraction: Double {
        player.duration > 0 ? (player.currentTime / player.duration).clamped(to: 0 ... 1) : 0
    }

    var selectedPresetAccent: Color {
        Color.accent(named: selectedPreset.accent)
    }

    // MARK: - Preset / parameter methods

    func selectPreset(_ preset: BassPreset) {
        isApplyingPreset = true
        selectedPreset = preset
        let newParams = preset.renderParameters(intensity: intensity)
        parameters = newParams
        isCustomized = false
        isApplyingPreset = false
        schedulePreviewRender()
    }

    func selectPreset(id: String) {
        selectPreset(PresetLibrary.preset(id: id))
    }

    private func applyIntensity() {
        isApplyingPreset = true
        parameters = selectedPreset.renderParameters(intensity: intensity)
        isCustomized = false
        isApplyingPreset = false
        schedulePreviewRender()
    }

    func resetToSelectedPreset() {
        isApplyingPreset = true
        parameters = selectedPreset.renderParameters(intensity: intensity)
        isCustomized = false
        isApplyingPreset = false
        schedulePreviewRender()
    }

    func setCenterFrequency(_ frequency: Double) {
        var p = parameters
        p.bellFrequency = frequency.clamped(to: PresetLibrary.centerFrequencyRange)
        p.bellEnabled = true
        parameters = p.sanitized
    }

    func adjustCenterFrequency(by delta: Double) {
        setCenterFrequency(parameters.bellFrequency + delta)
    }

    // MARK: - Importing

    /// Files handed to us by another app — "共享 → 低音增强" in Files, or the document
    /// types declared in Info.plist. Without this the app launches and silently ignores
    /// the file, which looks exactly like a failed import.
    func handleOpenURLFromAnotherApp(_ url: URL) {
        guard url.isFileURL else { return }
        Task { @MainActor in
            do {
                let track = try await Self.stageImportedFileInBackground(url)
                selectedTab = .home
                openTrack(track)
            } catch {
                alertMessage = "无法打开该文件：\(error.localizedDescription)"
            }
        }
    }

    /// Opens the system document picker. `forBatch == false` loads the first picked
    /// file as the working track (and queues the rest); `true` appends everything to
    /// the batch queue.
    func presentImporter(forBatch: Bool) {
        FileImportCoordinator.shared.present(allowsMultipleSelection: true) { [weak self] urls in
            guard let self else { return }
            Task { @MainActor in
                if forBatch {
                    self.handleBatchURLs(urls)
                } else {
                    self.handleImportedURLs(urls)
                }
            }
        }
    }

    func handleImportedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else {
            alertMessage = "没有拿到任何音频文件。请再选一次；如果依然没有反应，先把文件拷贝到「我的 iPhone → 低音增强」再导入。"
            return
        }
        Task { @MainActor in
            var imported: [AudioTrack] = []
            var failures: [String] = []
            for url in urls {
                do {
                    imported.append(try await Self.stageImportedFileInBackground(url))
                } catch {
                    failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                }
            }
            if let first = imported.first {
                addToBatchIfNeeded(imported.dropFirst())
                openTrack(first)
            }
            if !failures.isEmpty {
                let header = failures.count == urls.count ? "导入失败" : "有文件未能导入"
                alertMessage = "\(header)：\n" + failures.joined(separator: "\n")
            }
        }
    }

    func loadBundledDemo() {
        guard let url = Bundle.main.url(forResource: "Reference45", withExtension: "wav") else {
            alertMessage = "内置的 45 Hz 参考音频缺失。"
            return
        }
        Task { @MainActor in
            do {
                let track = try await Task.detached(priority: .userInitiated) {
                    try StudioModel.stageImportedFile(
                        at: url,
                        preferredName: "Bass Boost — 45 Hz 参考音频.wav",
                        coordinated: false
                    )
                }.value
                openTrack(track)
            } catch {
                alertMessage = "无法加载参考音频：\(error.localizedDescription)"
            }
        }
    }

    private nonisolated static func stageImportedFileInBackground(_ url: URL) async throws -> AudioTrack {
        try await Task.detached(priority: .userInitiated) {
            try StudioModel.stageImportedFile(at: url)
        }.value
    }

    /// Copies one picked file into `Documents/BassBoost Imports` and returns its track.
    /// `nonisolated` so it can run off the main thread: a 100 MB FLAC copied on the main
    /// actor freezes the UI for the whole transfer.
    nonisolated static func stageImportedFile(
        at source: URL,
        preferredName: String? = nil,
        coordinated: Bool = true
    ) throws -> AudioTrack {
        AppDirectories.ensure(AppDirectories.imports)
        let originalName = preferredName ?? source.lastPathComponent
        let safeStem = OfflineAudioService.sanitizedFileStem((originalName as NSString).deletingPathExtension)
        let ext = source.pathExtension.isEmpty ? "audio" : source.pathExtension.lowercased()
        let destinationName = "\(safeStem)_\(UUID().uuidString.prefix(6)).\(ext)"
        let destination = AppDirectories.imports.appendingPathComponent(destinationName)
        try? FileManager.default.removeItem(at: destination)

        // A picker copy inside our own Documents/Inbox needs no permission, but an
        // open-in-place URL does — and the scope has to stay held on the copying thread
        // for the whole transfer, which is why this work happens synchronously here.
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        defer { discardPickerCopy(at: source) }

        do {
            if coordinated {
                try copyCoordinated(from: source, to: destination)
            } else {
                try FileManager.default.copyItem(at: source, to: destination)
            }
        } catch let copyFailure {
            // Some File Providers refuse `copyItem` even inside a coordination block;
            // reading the bytes ourselves is the last resort.
            do {
                let data = try Data(contentsOf: source, options: .mappedIfSafe)
                guard !data.isEmpty else { throw AudioIOError.emptyFile }
                try data.write(to: destination, options: .atomic)
            } catch let readFailure {
                throw AudioIOError.readerUnavailable(
                    "无法把文件复制进应用（\(copyFailure.localizedDescription)）；直接读取也失败（\(readFailure.localizedDescription)）"
                )
            }
        }

        do {
            var track = try AudioDecoder.inspect(url: destination)
            // Keep a human-friendly display name, independent of the unique suffix.
            track.name = originalName
            return track
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// `copy(reading:)` makes the system wait for an iCloud / File Provider item to be
    /// downloaded before handing us the bytes.
    private nonisolated static func copyCoordinated(from source: URL, to destination: URL) throws {
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var copyError: Error?
        coordinator.coordinate(readingItemAt: source, options: [], error: &coordinationError) { readableURL in
            do {
                try FileManager.default.copyItem(at: readableURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let copyError { throw copyError }
        guard FileManager.default.fileExists(atPath: destination.path) else {
            throw AudioIOError.readerUnavailable("文件没有写入应用目录。")
        }
    }

    /// Removes the temporary copy `asCopy: true` leaves in our Inbox (or tmp) so repeated
    /// imports do not silently double disk usage. Never touches a user document.
    private nonisolated static func discardPickerCopy(at url: URL) {
        let path = url.standardizedFileURL.path
        let inbox = AppDirectories.documents
            .appendingPathComponent("Inbox", isDirectory: true)
            .standardizedFileURL.path
        let temporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).standardizedFileURL.path
        guard path.hasPrefix(inbox + "/") || path.hasPrefix(temporary) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    func openTrack(_ track: AudioTrack) {
        analysisTask?.cancel()
        analysisFlag?.cancel()
        previewDebounceTask?.cancel()
        previewTask?.cancel()
        previewFlag?.cancel()
        previewGeneration += 1
        player.unload()

        currentTrack = track
        metrics = .empty
        averageSpectrum = .silent
        previewPair = nil
        previewError = nil
        isCustomized = false
        isApplyingPreset = true
        parameters = selectedPreset.renderParameters(intensity: intensity)
        isApplyingPreset = false
        analysisProgress = 0
        isAnalyzing = true

        let flag = CancellationFlag()
        analysisFlag = flag
        let trackID = track.id
        let url = track.url
        analysisTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let result = try OfflineAudioService.analyze(url: url, cancellation: flag) { progress in
                    DispatchQueue.main.async {
                        guard let self, self.currentTrack?.id == trackID else { return }
                        self.analysisProgress = progress
                    }
                }
                await MainActor.run { [weak self] in
                    guard let self, self.currentTrack?.id == trackID, !flag.isCancelled else { return }
                    self.metrics = result
                    self.averageSpectrum = LiveSpectrum.averageSnapshot(metrics: result)
                    self.isAnalyzing = false
                    self.analysisProgress = 1
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, self.currentTrack?.id == trackID else { return }
                    self.isAnalyzing = false
                    if !(error is CancellationError), (error as? AudioIOError) != .cancelled {
                        self.previewError = "分析失败：\(error.localizedDescription)"
                    }
                }
            }
        }
        schedulePreviewRender(immediate: true)
    }

    // MARK: - Preview rendering

    func schedulePreviewRender(immediate: Bool = false) {
        previewDebounceTask?.cancel()
        guard let track = currentTrack else { return }
        if immediate {
            startPreviewRender(for: track)
            return
        }
        previewDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, let track = self.currentTrack else { return }
                self.startPreviewRender(for: track)
            }
        }
    }

    private func startPreviewRender(for track: AudioTrack) {
        previewFlag?.cancel()
        previewTask?.cancel()
        previewGeneration += 1
        let generation = previewGeneration
        let flag = CancellationFlag()
        previewFlag = flag
        let params = parameters
        let url = track.url
        let trackID = track.id
        // Capture old URLs: they must stay alive until the player has switched
        // to the new pair, then they are removed.
        let oldURLs = activePreviewURLs
        let wasPlaying = player.isPlaying
        let wasProcessed = player.isProcessed
        let previousFraction = playbackFraction
        isRenderingPreview = true
        previewError = nil

        previewTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let pair = try OfflineAudioService.renderPreviewPair(
                    inputURL: url,
                    parameters: params,
                    cancellation: flag
                )
                await MainActor.run { [weak self] in
                    guard let self, self.currentTrack?.id == trackID, generation == self.previewGeneration, !flag.isCancelled else {
                        self?.removePreviewFiles([pair.originalURL, pair.processedURL])
                        return
                    }
                    do {
                        try self.player.load(originalURL: pair.originalURL, processedURL: pair.processedURL)
                        if self.player.isProcessed != wasProcessed {
                            self.player.setMode(processed: wasProcessed)
                        }
                        if previousFraction > 0.005 {
                            self.player.seek(toFraction: previousFraction)
                        }
                        if wasPlaying {
                            self.player.play()
                        }
                        self.previewPair = pair
                        self.activePreviewURLs = [pair.originalURL, pair.processedURL]
                        self.isRenderingPreview = false
                        self.removePreviewFiles(oldURLs)
                    } catch {
                        self.player.unload()
                        self.previewError = "预览播放不可用：\(error.localizedDescription)"
                        self.isRenderingPreview = false
                        self.removePreviewFiles([pair.originalURL, pair.processedURL])
                        self.removePreviewFiles(oldURLs)
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, generation == self.previewGeneration else { return }
                    self.isRenderingPreview = false
                    if !(error is CancellationError), (error as? AudioIOError) != .cancelled {
                        self.previewError = "预览渲染失败：\(error.localizedDescription)"
                    }
                }
            }
        }
    }

    private func removePreviewFiles(_ urls: [URL]) {
        for url in urls {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Export

    func startExport() {
        guard let track = currentTrack, !isExporting else { return }
        exportFlag?.cancel()
        exportTask?.cancel()
        exportGeneration += 1
        let generation = exportGeneration
        let flag = CancellationFlag()
        exportFlag = flag
        let params = parameters
        let format = exportFormat
        let bitrate = exportBitrate
        let outputURL = uniqueExportURL(for: track, format: format)
        isExporting = true
        exportProgress = 0
        exportStage = .reading
        exportResult = nil
        exportError = nil
        exportCancelRequested = false

        exportTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let result = try await OfflineAudioService.processFile(
                    inputURL: track.url,
                    outputURL: outputURL,
                    format: format,
                    parameters: params,
                    bitrateKbps: bitrate,
                    cancellation: flag
                ) { progress, stage in
                    DispatchQueue.main.async {
                        guard let self, generation == self.exportGeneration else { return }
                        self.exportProgress = progress
                        self.exportStage = stage
                    }
                }
                await MainActor.run { [weak self] in
                    guard let self, generation == self.exportGeneration else { return }
                    self.exportResult = result
                    self.isExporting = false
                    self.exportCancelRequested = false
                    self.exportProgress = 1
                    self.exportStage = .finalizing
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, generation == self.exportGeneration else { return }
                    self.isExporting = false
                    self.exportCancelRequested = false
                    if let io = error as? AudioIOError, io == .cancelled {
                        self.exportError = "导出已取消，未保留任何未完成文件。"
                    } else if error is CancellationError {
                        self.exportError = "导出已取消，未保留任何未完成文件。"
                    } else {
                        self.exportError = error.localizedDescription
                    }
                }
            }
        }
    }

    func cancelExport() {
        guard isExporting else { return }
        exportCancelRequested = true
        exportFlag?.cancel()
    }

    private func uniqueExportURL(for track: AudioTrack, format: ExportFormat) -> URL {
        AppDirectories.ensure(AppDirectories.exports)
        let desired = OfflineAudioService.outputFileName(for: track, preset: selectedPreset, format: format)
        var candidate = AppDirectories.exports.appendingPathComponent(desired)
        var index = 2
        let stem = (desired as NSString).deletingPathExtension
        let ext = (desired as NSString).pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = AppDirectories.exports.appendingPathComponent("\(stem)_\(index).\(ext)")
            index += 1
        }
        return candidate
    }

    func clearExportResult() {
        exportResult = nil
        exportError = nil
        exportProgress = 0
    }

    // MARK: - Batch processing

    func handleBatchURLs(_ urls: [URL]) {
        guard !urls.isEmpty else {
            alertMessage = "没有拿到任何音频文件。请再选一次；如果依然没有反应，先把文件拷贝到「我的 iPhone → 低音增强」再导入。"
            return
        }
        Task { @MainActor in
            var failures: [String] = []
            for url in urls {
                do {
                    let track = try await Self.stageImportedFileInBackground(url)
                    if !batchItems.contains(where: { $0.track.id == track.id }) {
                        batchItems.append(BatchItem(id: UUID(), track: track))
                    }
                } catch {
                    failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                }
            }
            if !failures.isEmpty {
                alertMessage = "批量导入未全部完成：\n" + failures.joined(separator: "\n")
            }
        }
    }

    private func addToBatchIfNeeded(_ tracks: ArraySlice<AudioTrack>) {
        for track in tracks where !batchItems.contains(where: { $0.track.id == track.id }) {
            batchItems.append(BatchItem(id: UUID(), track: track))
        }
    }

    func removeBatchItem(_ id: UUID) {
        guard !isBatchRunning else { return }
        batchItems.removeAll { $0.id == id }
    }

    func clearFinishedBatchItems() {
        guard !isBatchRunning else { return }
        batchItems.removeAll { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }
    }

    func startBatch() {
        guard !isBatchRunning else { return }
        let pendingIDs = batchItems.filter { $0.status == .pending || $0.status == .failed || $0.status == .cancelled }.map { $0.id }
        guard !pendingIDs.isEmpty else { return }
        let preset = PresetLibrary.preset(id: batchPresetID)
        let params = preset.renderParameters(intensity: 1.0)
        let format = batchFormat
        let bitrate = batchBitrate
        let flag = CancellationFlag()
        batchFlag = flag
        batchGeneration += 1
        let generation = batchGeneration
        isBatchRunning = true
        batchProgress = 0
        for id in pendingIDs {
            if let index = batchItems.firstIndex(where: { $0.id == id }) {
                batchItems[index].status = .pending
                batchItems[index].progress = 0
                batchItems[index].errorMessage = nil
                batchItems[index].result = nil
            }
        }
        let workItems: [(id: UUID, track: AudioTrack)] = pendingIDs.compactMap { id in
            guard let item = batchItems.first(where: { $0.id == id }) else { return nil }
            return (id, item.track)
        }

        batchTask = Task.detached(priority: .userInitiated) { [weak self] in
            for (indexInRun, work) in workItems.enumerated() {
                if flag.isCancelled { break }
                await MainActor.run { [weak self] in
                    guard let self, generation == self.batchGeneration else { return }
                    if let i = self.batchItems.firstIndex(where: { $0.id == work.id }) {
                        self.batchItems[i].status = .running
                        self.batchItems[i].stage = .reading
                        self.batchItems[i].progress = 0
                    }
                }
                let outputURL = await MainActor.run { [weak self] in
                    self?.batchOutputURL(for: work.track, preset: preset, format: format)
                        ?? AppDirectories.exports.appendingPathComponent("BassBoost_\(indexInRun).\(format.fileExtension)")
                }
                do {
                    let result = try await OfflineAudioService.processFile(
                        inputURL: work.track.url,
                        outputURL: outputURL,
                        format: format,
                        parameters: params,
                        bitrateKbps: bitrate,
                        cancellation: flag
                    ) { progress, stage in
                        DispatchQueue.main.async {
                            guard let self, generation == self.batchGeneration else { return }
                            if let i = self.batchItems.firstIndex(where: { $0.id == work.id }) {
                                self.batchItems[i].progress = progress
                                self.batchItems[i].stage = stage
                            }
                            let total = Double(max(workItems.count, 1))
                            self.batchProgress = (Double(indexInRun) + progress) / total
                        }
                    }
                    await MainActor.run { [weak self] in
                        guard let self, generation == self.batchGeneration else { return }
                        if let i = self.batchItems.firstIndex(where: { $0.id == work.id }) {
                            self.batchItems[i].status = .completed
                            self.batchItems[i].progress = 1
                            self.batchItems[i].result = result
                        }
                    }
                } catch {
                    let cancelled = flag.isCancelled || error is CancellationError || (error as? AudioIOError) == .cancelled
                    await MainActor.run { [weak self] in
                        guard let self, generation == self.batchGeneration else { return }
                        if let i = self.batchItems.firstIndex(where: { $0.id == work.id }) {
                            self.batchItems[i].status = cancelled ? .cancelled : .failed
                            self.batchItems[i].errorMessage = cancelled ? "已取消" : error.localizedDescription
                        }
                    }
                    if cancelled { break }
                }
                await MainActor.run { [weak self] in
                    guard let self, generation == self.batchGeneration else { return }
                    self.batchProgress = Double(indexInRun + 1) / Double(max(workItems.count, 1))
                }
            }
            await MainActor.run { [weak self] in
                guard let self, generation == self.batchGeneration else { return }
                self.isBatchRunning = false
                if flag.isCancelled { self.batchProgress = 0 }
            }
        }
    }

    func cancelBatch() {
        batchFlag?.cancel()
    }

    private func batchOutputURL(for track: AudioTrack, preset: BassPreset, format: ExportFormat) -> URL {
        AppDirectories.ensure(AppDirectories.exports)
        let desired = OfflineAudioService.outputFileName(for: track, preset: preset, format: format)
        var candidate = AppDirectories.exports.appendingPathComponent(desired)
        var index = 2
        let stem = (desired as NSString).deletingPathExtension
        let ext = (desired as NSString).pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) || batchReservedPaths.contains(candidate.path) {
            candidate = AppDirectories.exports.appendingPathComponent("\(stem)_\(index).\(ext)")
            index += 1
        }
        batchReservedPaths.insert(candidate.path)
        return candidate
    }

    private var batchReservedPaths = Set<String>()

    // MARK: - App lifecycle helpers

    func refreshStoredFiles() {
        // Outputs persist in Documents and are visible through Files app.
        AppDirectories.ensure(AppDirectories.imports)
        AppDirectories.ensure(AppDirectories.exports)
        AppDirectories.ensure(AppDirectories.labResults)
    }

    func dismissAlert() {
        alertMessage = nil
    }
}