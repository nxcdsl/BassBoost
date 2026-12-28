import Foundation
import SwiftUI
import AVFoundation
import BassBoostCore

/// Compact, shareable record of a Lab run. Raw PCM is deliberately excluded:
/// the report contains parameters and digital metrics only, and explicitly
/// records that no mechanical displacement was measured.
struct LabReportRecord: Codable {
    struct Scheme: Codable {
        let id: String
        let name: String
        let detail: String
        let metrics: LabSchemeMetrics
    }

    let reportVersion: Int = 1
    let appVersion: String = "1.0.0"
    let id: UUID
    let createdAt: Date
    let presetID: String
    let presetName: String
    let request: LabSignalRequest
    let schemes: [Scheme]
    let measuredExcursionMM: Double?
    let measurementSource: String
    let metricNote: String
    let safetyNote: String
    let disclaimer: String

    init(comparison: LabComparisonResult) {
        id = comparison.id
        createdAt = comparison.createdAt
        presetID = comparison.presetID
        presetName = comparison.presetName
        request = comparison.request
        schemes = comparison.schemes.map { Scheme(id: $0.id, name: $0.name, detail: $0.detail, metrics: $0.metrics) }
        measuredExcursionMM = comparison.measuredExcursionMM
        measurementSource = comparison.measurementSource
        metricNote = comparison.metricNote
        safetyNote = comparison.safetyNote
        disclaimer = LabComparisonResult.noMeasurementNote
    }

    var csv: String {
        var rows: [String] = []
        rows.append("Bass Boost Excursion Lab Report")
        rows.append("created_at,\(ISO8601DateFormatter().string(from: createdAt))")
        rows.append("preset,\(presetName)")
        rows.append("requested_frequency_hz,\(String(format: "%.2f", request.frequencyHz))")
        rows.append("waveform,\(request.waveform.rawValue)")
        rows.append("amplitude_dbfs,\(String(format: "%.2f", request.amplitudeDBFS))")
        rows.append("duration_s,\(String(format: "%.2f", request.durationSeconds))")
        rows.append("sample_rate_hz,\(String(format: "%.0f", request.sampleRate))")
        rows.append("measured_excursion_mm,not_measured")
        rows.append("")
        rows.append("scheme,rms_dbfs,peak_dbfs,true_peak_estimate_dbfs,crest_db,thd_estimate_pct,fundamental_hz,relative_drive_pct,estimated_low_frequency_energy_dbfs,h2_rel_db,h3_rel_db,h4_rel_db")
        for scheme in schemes {
            let m = scheme.metrics
            let h2 = m.harmonics.indices.contains(1) ? String(format: "%.2f", m.harmonics[1].relativeDB) : ""
            let h3 = m.harmonics.indices.contains(2) ? String(format: "%.2f", m.harmonics[2].relativeDB) : ""
            let h4 = m.harmonics.indices.contains(3) ? String(format: "%.2f", m.harmonics[3].relativeDB) : ""
            rows.append([
                scheme.name,
                String(format: "%.2f", m.rmsDBFS),
                String(format: "%.2f", m.peakDBFS),
                String(format: "%.2f", m.truePeakEstimateDBFS),
                String(format: "%.2f", m.crestFactorDB),
                String(format: "%.2f", m.thdEstimatePercent),
                String(format: "%.2f", m.fundamentalHz),
                String(format: "%.1f", m.relativeDrivePercent),
                String(format: "%.2f", m.estimatedLowFrequencyEnergyDBFS),
                h2, h3, h4
            ].map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ","))
        }
        rows.append("")
        rows.append("\"\(LabComparisonResult.noMeasurementNote)\"")
        return rows.joined(separator: "\n")
    }
}

@MainActor
final class ExcursionLabModel: ObservableObject {
    @Published var frequency: Double = SignalGenerator.defaultFrequencyHz
    @Published var waveform: TestWaveform = .sine
    @Published var amplitudeDBFS: Double = SignalGenerator.defaultAmplitudeDBFS
    @Published var durationSeconds: Double = 2.5

    @Published private(set) var comparison: LabComparisonResult?
    @Published private(set) var isGenerating = false
    @Published var errorMessage: String?
    @Published private(set) var selectedSchemeID: String?
    @Published private(set) var playingSchemeID: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var playbackTime: Double = 0
    @Published private(set) var playbackDuration: Double = 0
    @Published private(set) var liveSpectrum: SpectrumSnapshot = .silent
    @Published private(set) var savedReportURL: URL?
    @Published private(set) var savedCSVURL: URL?

    private var audioPlayer: AVAudioPlayer?
    private var timer: Timer?
    private var cache: [String: URL] = [:]
    private var playbackSamples: StereoPCM?
    private var playbackSampleRate: Double = 44100
    private var generation = UUID()
    private var generateTask: Task<Void, Never>?

    deinit {
        timer?.invalidate()
        for (_, url) in cache {
            try? FileManager.default.removeItem(at: url)
        }
    }

    var canGenerate: Bool { !isGenerating }

    var isStale: Bool {
        guard let comparison else { return false }
        let current = LabSignalRequest(
            frequencyHz: frequency,
            waveform: waveform,
            amplitudeDBFS: amplitudeDBFS,
            durationSeconds: durationSeconds,
            sampleRate: 44100
        ).sanitized
        return comparison.request != current
    }

    var amplitudePercent: Double {
        // -24 dBFS ... -6 dBFS mapped to 0 ... 1 for display convenience.
        ((amplitudeDBFS + 24) / 18).clamped(to: 0 ... 1)
    }

    func generate(preset: BassPreset, intensity: Double) {
        stopPlayback()
        generateTask?.cancel()
        let newGeneration = UUID()
        generation = newGeneration
        isGenerating = true
        errorMessage = nil
        savedReportURL = nil
        savedCSVURL = nil
        let oldCache = cache
        cache = [:]
        for (_, url) in oldCache { try? FileManager.default.removeItem(at: url) }

        let request = LabSignalRequest(
            frequencyHz: frequency,
            waveform: waveform,
            amplitudeDBFS: amplitudeDBFS,
            durationSeconds: durationSeconds,
            sampleRate: 44100
        )
        generateTask = Task.detached(priority: .userInitiated) { [weak self] in
            let result = ExcursionLabEngine.compare(request: request, preset: preset, intensity: intensity)
            await MainActor.run { [weak self] in
                guard let self, self.generation == newGeneration, !Task.isCancelled else { return }
                self.comparison = result
                self.selectedSchemeID = result.schemes.last?.id
                self.isGenerating = false
                if let full = result.schemes.last {
                    let mono = Self.monoMix(left: full.audioLeft, right: full.audioRight)
                    self.liveSpectrum = LiveSpectrum.snapshot(samples: mono, sampleRate: full.sampleRate)
                }
            }
        }
    }

    func scheme(id: String?) -> LabSchemeResult? {
        guard let id else { return nil }
        return comparison?.schemes.first(where: { $0.id == id })
    }

    func togglePlayback(_ scheme: LabSchemeResult) {
        if playingSchemeID == scheme.id, let player = audioPlayer {
            if isPlaying {
                player.pause()
                isPlaying = false
                stopTimer()
            } else {
                configureSession()
                player.play()
                isPlaying = true
                startTimer()
            }
            return
        }
        stopPlayback()
        do {
            let url = try audioURL(for: scheme)
            configureSession()
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            player.play()
            audioPlayer = player
            playbackSamples = StereoPCM(left: scheme.audioLeft, right: scheme.audioRight)
            playbackSampleRate = scheme.sampleRate
            playbackDuration = Double(scheme.audioLeft.count) / scheme.sampleRate
            playbackTime = 0
            playingSchemeID = scheme.id
            selectedSchemeID = scheme.id
            isPlaying = true
            liveSpectrum = LiveSpectrum.snapshot(
                samples: Self.monoMix(left: scheme.audioLeft, right: scheme.audioRight),
                sampleRate: scheme.sampleRate
            )
            startTimer()
        } catch {
            errorMessage = "Test-signal playback failed: \(error.localizedDescription)"
        }
    }

    func stopPlayback() {
        stopTimer()
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
        playingSchemeID = nil
        playbackTime = 0
        playbackDuration = 0
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
        try? session.setActive(true)
    }

    private func audioURL(for scheme: LabSchemeResult) throws -> URL {
        if let cached = cache[scheme.id], FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        AppDirectories.ensure(AppDirectories.previews)
        let url = AppDirectories.previews.appendingPathComponent("lab-\(scheme.id)-\(UUID().uuidString.prefix(6)).wav")
        let writer = try AudioFileWriter(finalURL: url, format: .wav, sampleRate: scheme.sampleRate)
        try writer.write(StereoPCM(left: scheme.audioLeft, right: scheme.audioRight))
        _ = try OfflineAudioService.waitForFinish(writer)
        cache[scheme.id] = url
        return url
    }

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 0.045, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let player = audioPlayer, isPlaying else { return }
        playbackTime = player.currentTime
        if let samples = playbackSamples, !samples.isEmpty {
            let sr = playbackSampleRate
            let center = Int(player.currentTime * sr)
            let windowSize = min(4096, samples.frameCount)
            let start = (center - windowSize / 2).clamped(to: 0 ... max(samples.frameCount - windowSize, 0))
            let mono = Self.monoMix(
                left: Array(samples.left[start ..< min(start + windowSize, samples.left.count)]),
                right: Array(samples.right[start ..< min(start + windowSize, samples.right.count)])
            )
            liveSpectrum = LiveSpectrum.snapshot(samples: mono, sampleRate: sr)
        }
        if !player.isPlaying {
            isPlaying = false
            playingSchemeID = nil
            playbackTime = playbackDuration
            stopTimer()
        }
    }

    func saveReport() {
        guard let comparison else { return }
        do {
            AppDirectories.ensure(AppDirectories.labResults)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let stamp = formatter.string(from: comparison.createdAt)
            let base = "ExcursionLab_\(comparison.presetID)_\(stamp)"
            let record = LabReportRecord(comparison: comparison)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let jsonURL = AppDirectories.labResults.appendingPathComponent("\(base).json")
            try encoder.encode(record).write(to: jsonURL, options: .atomic)
            let csvURL = AppDirectories.labResults.appendingPathComponent("\(base).csv")
            try record.csv.write(to: csvURL, atomically: true, encoding: .utf8)
            savedReportURL = jsonURL
            savedCSVURL = csvURL
        } catch {
            errorMessage = "Could not save lab result: \(error.localizedDescription)"
        }
    }

    static func monoMix(left: [Float], right: [Float]) -> [Float] {
        let count = min(left.count, right.count)
        var result = [Float](repeating: 0, count: count)
        for i in 0 ..< count {
            result[i] = 0.5 * (left[i] + right[i])
        }
        return result
    }
}