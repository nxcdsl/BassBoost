import XCTest
import AVFoundation
@testable import BassBoost
import BassBoostCore

final class BassBoostAppTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        for url in temporaryDirectories {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryDirectories.removeAll()
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeTemporaryDirectory(_ name: String = "BassBoostTests") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        temporaryDirectories.append(url)
        return url
    }

    private func makeTestSignal(
        seconds: Double,
        sampleRate: Double = 44100,
        amplitude: Double = 0.30,
        lowFrequency: Double = 45
    ) -> StereoPCM {
        let frames = Int(seconds * sampleRate)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for n in 0 ..< frames {
            let t = Double(n) / sampleRate
            // Two-second repeating envelope keeps the test signal musical rather
            // than a constant tone while remaining fully deterministic.
            let pulse = 0.55 + 0.45 * pow(max(0, sin(2 * Double.pi * 0.5 * t)), 2)
            let fundamental = sin(2 * Double.pi * lowFrequency * t)
            let second = 0.34 * sin(2 * Double.pi * lowFrequency * 2 * t + 0.4)
            let third = 0.16 * sin(2 * Double.pi * lowFrequency * 3 * t + 0.9)
            let mid = 0.20 * sin(2 * Double.pi * 620 * t) * (0.5 + 0.5 * sin(2 * Double.pi * 0.7 * t))
            let high = 0.10 * sin(2 * Double.pi * 2350 * t + 0.2) * (0.5 + 0.5 * sin(2 * Double.pi * 1.1 * t))
            let l = amplitude * pulse * (0.72 * fundamental + second + third + mid + high)
            let r = amplitude * pulse * (0.72 * fundamental + second + third + 0.85 * mid + 0.8 * high)
            left[n] = Float(l)
            right[n] = Float(r)
        }
        return StereoPCM(left: left, right: right)
    }

    @discardableResult
    private func writeWAV(
        _ pcm: StereoPCM,
        sampleRate: Double,
        to url: URL,
        metadata: TrackMetadata? = nil,
        chunkFrames: Int = 8192
    ) async throws -> URL {
        let writer = try AudioFileWriter(
            finalURL: url,
            format: .wav,
            sampleRate: sampleRate,
            metadata: metadata
        )
        var offset = 0
        while offset < pcm.frameCount {
            let end = min(offset + chunkFrames, pcm.frameCount)
            let chunk = StereoPCM(
                left: Array(pcm.left[offset ..< end]),
                right: Array(pcm.right[offset ..< end])
            )
            try writer.write(chunk)
            offset = end
        }
        return try await writer.finish()
    }

    @discardableResult
    private func writeEncoded(
        _ pcm: StereoPCM,
        format: ExportFormat,
        sampleRate: Double,
        bitrate: Int = 128000,
        to url: URL,
        metadata: TrackMetadata? = nil,
        chunkFrames: Int = 8192
    ) async throws -> URL {
        let writer = try AudioFileWriter(
            finalURL: url,
            format: format,
            sampleRate: sampleRate,
            bitrate: bitrate,
            metadata: metadata
        )
        var offset = 0
        while offset < pcm.frameCount {
            let end = min(offset + chunkFrames, pcm.frameCount)
            try writer.write(StereoPCM(
                left: Array(pcm.left[offset ..< end]),
                right: Array(pcm.right[offset ..< end])
            ))
            offset = end
        }
        return try await writer.finish()
    }

    private func fixtureURL(name: String, ext: String) -> URL? {
        let bundle = Bundle(for: BassBoostAppTests.self)
        if let url = bundle.url(forResource: name, withExtension: ext) {
            return url
        }
        return bundle.url(forResource: name, withExtension: ext, subdirectory: "Fixtures")
    }

    // MARK: - Presets

    func testPresetLibraryIsBundled() {
        XCTAssertEqual(PresetLibrary.all.count, 7)
        XCTAssertEqual(PresetLibrary.defaultPresetID, "maximum-excursion")
        let ids = Set(PresetLibrary.all.map { $0.id })
        XCTAssertEqual(ids.count, 7)
        for preset in PresetLibrary.all {
            XCTAssertTrue(PresetLibrary.centerFrequencyRange.contains(preset.parameters.bellFrequency), "\(preset.id) primary bell must stay inside the 30–80 Hz study range")
            XCTAssertTrue(preset.parameters.limiter.enabled)
            XCTAssertLessThanOrEqual(preset.parameters.limiter.ceilingDB, -0.8)
        }
        XCTAssertEqual(PresetLibrary.preset(id: "maximum-excursion").parameters.bellFrequency, 45, accuracy: 0.01)
        XCTAssertEqual(PresetLibrary.preset(id: "sound-party-optimized").parameters.bellFrequency, 45, accuracy: 0.01)
        let signatures = Set(PresetLibrary.all.map { "\($0.parameters)" })
        XCTAssertEqual(signatures.count, 7, "Each preset must use an independent DSP configuration")
    }

    // MARK: - OGG

    func testOGGDecoderReadsFixture() throws {
        guard let url = fixtureURL(name: "tone45", ext: "ogg") else {
            XCTFail("Missing tone45.ogg fixture in test bundle")
            return
        }
        let track = try AudioDecoder.inspect(url: url)
        XCTAssertEqual(track.formatLabel, "OGG Vorbis")
        XCTAssertTrue(track.isOGG)
        XCTAssertEqual(track.sampleRate, 44100, accuracy: 1)
        XCTAssertEqual(track.channelCount, 2)
        XCTAssertEqual(track.duration, 1.5, accuracy: 0.12)

        let reader = try AudioDecoder.makeReader(url: url)
        defer { reader.close() }
        var total = 0
        var peak: Float = 0
        while true {
            let chunk = try reader.read(frames: 4096)
            if chunk.isEmpty { break }
            total += chunk.frameCount
            for v in chunk.left where v.isFinite { peak = max(peak, abs(v)) }
            for v in chunk.right where v.isFinite { peak = max(peak, abs(v)) }
        }
        XCTAssertGreaterThan(total, 60000)
        XCTAssertLessThan(total, 72000)
        XCTAssertGreaterThan(peak, 0.15)
        XCTAssertLessThan(peak, 1.0)

        try reader.seek(toFrame: 22050)
        let secondHalf = try reader.read(frames: 4096)
        XCTAssertEqual(secondHalf.frameCount, 4096)
        let rms = sqrt(secondHalf.left.reduce(0) { $0 + Double($1 * $1) } / Double(max(secondHalf.frameCount, 1)))
        XCTAssertGreaterThan(rms, 0.03, "Seeking in the OGG stream should land on real signal")
    }

    // MARK: - M4A (primary format)

    func testM4ASourceWithMetadataExportsThroughDSPAndKeepsTags() async throws {
        let dir = try makeTemporaryDirectory("m4a")
        let sampleRate = 44100.0
        let pcm = makeTestSignal(seconds: 2.4, sampleRate: sampleRate)
        let metadata = TrackMetadata(
            title: "Bass Boost QA Tonal",
            artist: "Bass Boost Test Bench",
            album: "Unit Test Sessions",
            artworkData: nil,
            comment: "Synthetic 45 Hz test material"
        )
        let sourceURL = dir.appendingPathComponent("source.m4a")
        try await writeEncoded(pcm, format: .m4a, sampleRate: sampleRate, bitrate: 128000, to: sourceURL, metadata: metadata)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
        let sourceTrack = try AudioDecoder.inspect(url: sourceURL)
        XCTAssertEqual(sourceTrack.formatLabel, "M4A")
        XCTAssertEqual(sourceTrack.sampleRate, sampleRate, accuracy: 1)
        XCTAssertEqual(sourceTrack.duration, 2.4, accuracy: 0.20)
        let sourceMeta = await AudioMetadataService.extract(from: sourceURL)
        XCTAssertEqual(sourceMeta.title, "Bass Boost QA Tonal")
        XCTAssertEqual(sourceMeta.artist, "Bass Boost Test Bench")
        XCTAssertEqual(sourceMeta.album, "Unit Test Sessions")

        let preset = PresetLibrary.preset(id: "maximum-excursion")
        let outputURL = dir.appendingPathComponent("enhanced.m4a")
        var lastFraction = 0.0
        var sawStages = Set<ProcessingStage>()
        let result = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: outputURL,
            format: .m4a,
            parameters: preset.renderParameters(intensity: 1.0),
            bitrateKbps: 128,
            progress: { fraction, stage in
                XCTAssertGreaterThanOrEqual(fraction, lastFraction - 0.0001)
                lastFraction = max(lastFraction, fraction)
                sawStages.insert(stage)
            }
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        XCTAssertFalse(result.wasCancelled)
        XCTAssertEqual(result.format, .m4a)
        XCTAssertLessThanOrEqual(abs(result.frames - Int64(pcm.frameCount)), 1024)
        XCTAssertEqual(result.durationSeconds, 2.4, accuracy: 0.06)
        XCTAssertTrue(result.metadataPreserved)
        XCTAssertGreaterThanOrEqual(lastFraction, 0.999)
        XCTAssertFalse(sawStages.isEmpty)
        XCTAssertGreaterThan(result.after.lowBandEnergyDBFS, result.before.lowBandEnergyDBFS + 1.0, "Maximum Excursion should raise low-band RMS on the 45 Hz-rich test signal")
        XCTAssertLessThanOrEqual(result.after.truePeakEstimateDBFS, -1.2 + 0.45, "True-peak limiter must hold the preset ceiling")
        XCTAssertTrue(result.after.rmsDBFS.isFinite)
        XCTAssertTrue(result.after.thdEstimatePercent.isFinite)

        let exportedMeta = await AudioMetadataService.extract(from: outputURL)
        XCTAssertEqual(exportedMeta.title, metadata.title)
        XCTAssertEqual(exportedMeta.artist, metadata.artist)
        XCTAssertEqual(exportedMeta.album, metadata.album)
        XCTAssertEqual(exportedMeta.comment, "Processed with Bass Boost · Maximum Visual Excursion Edition")

        // The exported M4A must decode back through the same reader stack.
        let exportedTrack = try AudioDecoder.inspect(url: outputURL)
        XCTAssertEqual(exportedTrack.formatLabel, "M4A")
        XCTAssertEqual(exportedTrack.sampleRate, sampleRate, accuracy: 1)
        XCTAssertEqual(exportedTrack.duration, 2.4, accuracy: 0.20)
        let reader = try AudioDecoder.makeReader(url: outputURL)
        defer { reader.close() }
        var total = 0
        while true {
            let chunk = try reader.read(frames: 4096)
            if chunk.isEmpty { break }
            total += chunk.frameCount
            XCTAssertTrue(chunk.left.allSatisfy { $0.isFinite })
            XCTAssertTrue(chunk.right.allSatisfy { $0.isFinite })
        }
        XCTAssertEqual(Double(total), 2.4 * sampleRate, accuracy: 0.2 * sampleRate)

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        XCTAssertGreaterThan(fileSize, 20_000)
    }

    func testM4AExportSanitizesExtremeParameters() async throws {
        let dir = try makeTemporaryDirectory("extreme")
        let sourceURL = dir.appendingPathComponent("source.wav")
        let pcm = makeTestSignal(seconds: 1.0, amplitude: 0.5)
        try await writeWAV(pcm, sampleRate: 44100, to: sourceURL)

        var params = PresetLibrary.preset(id: "distortion-bass").parameters
        params.inputGainDB = 24
        params.outputGainDB = 24
        params.bellGainDB = 18
        params.waveformDrive = 1.0
        params.waveformMix = 1.0
        params.harmonic2Amount = 1.0
        params.harmonic3Amount = 1.0
        params.harmonicMix = 1.0
        params.compressor.makeupDB = 18
        params.lowBandCompressor.makeupDB = 18
        params.softClipDriveDB = 6
        params.softClipMix = 1.0
        params.transientAmount = 1.0
        params.limiter.ceilingDB = 0.7 // must be clamped to <= -0.1
        let outputURL = dir.appendingPathComponent("extreme.m4a")
        let result = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: outputURL,
            format: .m4a,
            parameters: params,
            bitrateKbps: 128
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        XCTAssertTrue(result.after.peakDBFS.isFinite)
        XCTAssertLessThanOrEqual(result.after.peakDBFS, -0.1 + 1.2, "Safety clamp should keep the limiter ceiling near −0.1 dBFS even with extreme requested values")
        // Decoding the AAC output verifies no NaN/Inf reached the encoder and the file is intact.
        let reader = try AudioDecoder.makeReader(url: outputURL)
        defer { reader.close() }
        var readFrames = 0
        while true {
            let chunk = try reader.read(frames: 4096)
            if chunk.isEmpty { break }
            readFrames += chunk.frameCount
            XCTAssertTrue(chunk.left.allSatisfy { $0.isFinite })
            XCTAssertTrue(chunk.right.allSatisfy { $0.isFinite })
        }
        XCTAssertGreaterThan(readFrames, 40000)
    }

    // MARK: - WAV & FLAC

    func testWAVAndFLACExportAt48kPreserveMetadataAndSignal() async throws {
        let dir = try makeTemporaryDirectory("lossless")
        let sampleRate = 48000.0
        let pcm = makeTestSignal(seconds: 1.3, sampleRate: sampleRate)
        let metadata = TrackMetadata(
            title: "Lossless Probe",
            artist: "Bass Boost Test Bench",
            album: "Formats",
            artworkData: nil,
            comment: "lossless"
        )
        // Use an M4A container with embedded tags as the metadata source: it is the
        // primary input format and AVFoundation reliably exposes its commonMetadata.
        let sourceURL = dir.appendingPathComponent("source48.m4a")
        try await writeEncoded(pcm, format: .m4a, sampleRate: sampleRate, bitrate: 128000, to: sourceURL, metadata: metadata)
        let sourceMeta = await AudioMetadataService.extract(from: sourceURL)
        XCTAssertEqual(sourceMeta.title, "Lossless Probe", "M4A source title should be extracted before WAV/FLAC export")

        let preset = PresetLibrary.preset(id: "sound-party-optimized")
        let parameters = preset.renderParameters(intensity: 0.9)

        // WAV
        let wavURL = dir.appendingPathComponent("out.wav")
        let wavResult = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: wavURL,
            format: .wav,
            parameters: parameters
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: wavURL.path))
        XCTAssertEqual(wavResult.format, .wav)
        XCTAssertTrue(wavResult.metadataPreserved)
        let wavTrack = try AudioDecoder.inspect(url: wavURL)
        XCTAssertEqual(wavTrack.sampleRate, sampleRate, accuracy: 1)
        XCTAssertEqual(wavTrack.duration, 1.3, accuracy: 0.03)
        XCTAssertGreaterThan(wavTrack.fileSize, 300_000)
        let wavData = try Data(contentsOf: wavURL)
        XCTAssertEqual(String(data: wavData.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertNotNil(wavData.range(of: Data("LIST".utf8)))
        XCTAssertNotNil(wavData.range(of: Data("INAM".utf8)))
        XCTAssertNotNil(wavData.range(of: Data("Lossless Probe".utf8)), "WAV INFO INAM value should be present")
        XCTAssertNotNil(wavData.range(of: Data("Bass Boost Test Bench".utf8)), "WAV INFO IART value should be present")

        // FLAC
        let flacURL = dir.appendingPathComponent("out.flac")
        let flacResult = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: flacURL,
            format: .flac,
            parameters: parameters
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: flacURL.path))
        XCTAssertEqual(flacResult.format, .flac)
        XCTAssertTrue(flacResult.metadataPreserved)
        let flacData = try Data(contentsOf: flacURL)
        XCTAssertEqual(String(data: flacData.prefix(4), encoding: .ascii), "fLaC", "FLAC output must start with the fLaC marker")
        XCTAssertNotNil(flacData.range(of: Data("TITLE=Lossless Probe".utf8)), "VORBIS_COMMENT should carry the title")
        let flacTrack = try AudioDecoder.inspect(url: flacURL)
        XCTAssertEqual(flacTrack.formatLabel, "FLAC")
        XCTAssertEqual(flacTrack.sampleRate, sampleRate, accuracy: 1)
        XCTAssertEqual(flacTrack.duration, 1.3, accuracy: 0.05)
        let flacReader = try AudioDecoder.makeReader(url: flacURL)
        defer { flacReader.close() }
        var flacFrames = 0
        var flacPeak: Float = 0
        while true {
            let chunk = try flacReader.read(frames: 4096)
            if chunk.isEmpty { break }
            flacFrames += chunk.frameCount
            for v in chunk.left { peakLoop(&flacPeak, v) }
            XCTAssertTrue(chunk.left.allSatisfy { $0.isFinite })
        }
        XCTAssertGreaterThan(flacFrames, Int(1.2 * sampleRate))
        XCTAssertLessThan(flacFrames, Int(1.4 * sampleRate))
        XCTAssertGreaterThan(flacPeak, 0.05, "Decoded FLAC should contain the processed low-frequency signal")
        XCTAssertLessThanOrEqual(flacResult.after.truePeakEstimateDBFS, -1.3 + 0.45)
    }

    private func peakLoop(_ peak: inout Float, _ value: Float) {
        if value.isFinite { peak = max(peak, abs(value)) }
    }

    func testHighSampleRateWAVRoundTrip() async throws {
        let dir = try makeTemporaryDirectory("96k")
        let sampleRate = 96000.0
        let pcm = makeTestSignal(seconds: 0.7, sampleRate: sampleRate)
        let sourceURL = dir.appendingPathComponent("source96.wav")
        try await writeWAV(pcm, sampleRate: sampleRate, to: sourceURL)
        let outputURL = dir.appendingPathComponent("out96.wav")
        let result = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: outputURL,
            format: .wav,
            parameters: PresetLibrary.preset(id: "deep-bass").renderParameters(intensity: 0.8)
        )
        let track = try AudioDecoder.inspect(url: outputURL)
        XCTAssertEqual(track.sampleRate, sampleRate, accuracy: 1)
        XCTAssertEqual(track.duration, 0.7, accuracy: 0.02)
        XCTAssertLessThanOrEqual(abs(result.frames - Int64(pcm.frameCount)), 16)
        XCTAssertLessThanOrEqual(result.after.truePeakEstimateDBFS, -1.0 + 0.45)
    }

    // MARK: - Preview / A-B

    func testPreviewPairIsFrameAlignedAndShowsLowBandGain() async throws {
        let dir = try makeTemporaryDirectory("preview")
        let sampleRate = 44100.0
        let pcm = makeTestSignal(seconds: 8.0, sampleRate: sampleRate)
        let sourceURL = dir.appendingPathComponent("source.wav")
        try await writeWAV(pcm, sampleRate: sampleRate, to: sourceURL)

        let pair = try OfflineAudioService.renderPreviewPair(
            inputURL: sourceURL,
            parameters: PresetLibrary.preset(id: "maximum-excursion").renderParameters(intensity: 1.0),
            durationSeconds: 4.0
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: pair.originalURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: pair.processedURL.path))
        XCTAssertEqual(pair.durationSeconds, 4.0, accuracy: 0.03)
        XCTAssertEqual(pair.startSeconds, 1.6, accuracy: 0.03, "Preview should begin 20% into a 8 s track")
        let originalFile = try AVAudioFile(forReading: pair.originalURL)
        let processedFile = try AVAudioFile(forReading: pair.processedURL)
        XCTAssertEqual(originalFile.length, processedFile.length)
        XCTAssertLessThanOrEqual(abs(originalFile.length - Int64(4.0 * sampleRate)), 1024)
        XCTAssertEqual(pair.processedMetrics.sampleRate, sampleRate, accuracy: 1)

        let originalMetrics = try OfflineAudioService.analyze(url: pair.originalURL)
        // The source excerpt is faded at both ends; compare against its own analysis
        // so the fade is not mistaken for processing gain.
        XCTAssertGreaterThan(pair.processedMetrics.lowBandEnergyDBFS, originalMetrics.lowBandEnergyDBFS + 1.0)
        XCTAssertLessThanOrEqual(pair.processedMetrics.truePeakEstimateDBFS, -1.2 + 0.5)

        try? FileManager.default.removeItem(at: pair.originalURL)
        try? FileManager.default.removeItem(at: pair.processedURL)
    }

    // MARK: - Long audio & cancellation

    func testLongAudioChunkedExportKeepsFrameCountAndBoundedProgress() async throws {
        let dir = try makeTemporaryDirectory("long")
        let sampleRate = 44100.0
        let seconds = 20.0
        let pcm = makeTestSignal(seconds: seconds, sampleRate: sampleRate, amplitude: 0.25)
        let sourceURL = dir.appendingPathComponent("long.wav")
        try await writeWAV(pcm, sampleRate: sampleRate, to: sourceURL)
        let outputURL = dir.appendingPathComponent("long_processed.wav")
        var updates = 0
        let result = try await OfflineAudioService.processFile(
            inputURL: sourceURL,
            outputURL: outputURL,
            format: .wav,
            parameters: PresetLibrary.preset(id: "extreme-bass").renderParameters(intensity: 1.0),
            progress: { _, _ in updates += 1 }
        )
        XCTAssertLessThanOrEqual(abs(result.frames - Int64(pcm.frameCount)), 8)
        XCTAssertEqual(result.durationSeconds, seconds, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(updates, 2, "Long renders should report progress updates")
        let track = try AudioDecoder.inspect(url: outputURL)
        XCTAssertEqual(track.duration, seconds, accuracy: 0.01)
        XCTAssertLessThanOrEqual(result.after.truePeakEstimateDBFS, -1.0 + 0.5)
        XCTAssertTrue(result.after.rmsDBFS.isFinite)
        XCTAssertGreaterThan(result.after.lowBandEnergyDBFS, result.before.lowBandEnergyDBFS + 0.8)
    }

    func testCancellationRemovesPartialFile() async throws {
        let dir = try makeTemporaryDirectory("cancel")
        let sampleRate = 44100.0
        let pcm = makeTestSignal(seconds: 30.0, sampleRate: sampleRate, amplitude: 0.25)
        let sourceURL = dir.appendingPathComponent("long.wav")
        try await writeWAV(pcm, sampleRate: sampleRate, to: sourceURL)
        let outputURL = dir.appendingPathComponent("cancelled.m4a")
        let flag = CancellationFlag()

        let task = Task.detached {
            try await OfflineAudioService.processFile(
                inputURL: sourceURL,
                outputURL: outputURL,
                format: .m4a,
                parameters: PresetLibrary.preset(id: "maximum-excursion").renderParameters(intensity: 1.0),
                bitrateKbps: 128,
                cancellation: flag
            )
        }
        try await Task.sleep(nanoseconds: 8_000_000)
        flag.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelled export should throw")
        } catch let error as AudioIOError {
            XCTAssertEqual(error, .cancelled)
        } catch is CancellationError {
            // Acceptable equivalent.
        } catch {
            XCTFail("Unexpected cancellation error: \(error)")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.path), "No final file should remain after cancellation")
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertFalse(leftovers.contains { $0.hasPrefix(".bb-") }, "Temporary encoder file should be removed")
    }

    // MARK: - Model level

    @MainActor
    func testStudioModelParameterScalingAndPresetSwitching() {
        let model = StudioModel()
        XCTAssertEqual(model.selectedPreset.id, "maximum-excursion")
        XCTAssertEqual(model.parameters.bellFrequency, 45, accuracy: 0.001)
        let maxBell = model.parameters.bellGainDB
        XCTAssertGreaterThan(maxBell, 4)

        model.intensity = 0.5
        XCTAssertEqual(model.parameters.bellGainDB, model.selectedPreset.parameters.bellGainDB * 0.5, accuracy: 0.35)
        XCTAssertFalse(model.isCustomized)

        model.intensity = 0
        XCTAssertEqual(model.parameters, model.selectedPreset.parameters.scaled(by: 0))
        XCTAssertTrue(model.parameters.limiter.enabled)

        model.intensity = 1
        model.selectPreset(id: "harmonic-bass")
        XCTAssertEqual(model.selectedPreset.id, "harmonic-bass")
        XCTAssertEqual(model.parameters.waveformMode, .harmonicExcitation)
        XCTAssertFalse(model.isCustomized)

        model.setCenterFrequency(52)
        XCTAssertEqual(model.parameters.bellFrequency, 52, accuracy: 0.001)
        XCTAssertTrue(model.isCustomized)
        model.resetToSelectedPreset()
        XCTAssertFalse(model.isCustomized)
        XCTAssertEqual(model.parameters.bellFrequency, 45, accuracy: 0.001)

        model.setCenterFrequency(120) // clamped to the 30–80 Hz study range
        XCTAssertEqual(model.parameters.bellFrequency, 80, accuracy: 0.001)
    }

    #if targetEnvironment(simulator)
    @MainActor
    func testLabReportEncodingExcludesAudioAndMeasurement() {
        let request = LabSignalRequest(frequencyHz: 45, waveform: .sine, amplitudeDBFS: -12, durationSeconds: 1.0, sampleRate: 44100)
        let comparison = ExcursionLabEngine.compare(
            request: request,
            preset: PresetLibrary.preset(id: "maximum-excursion"),
            intensity: 1.0
        )
        XCTAssertEqual(comparison.schemes.count, 5)
        XCTAssertNil(comparison.measuredExcursionMM)
        XCTAssertEqual(comparison.measurementSource, "none")
        XCTAssertEqual(comparison.schemes.first?.metrics.relativeDrivePercent ?? 0, 100, accuracy: 0.01)
        let full = comparison.schemes.last
        XCTAssertGreaterThan(full?.metrics.relativeDrivePercent ?? 0, 150)

        let record = LabReportRecord(comparison: comparison)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try? encoder.encode(record)
        XCTAssertNotNil(data)
        XCTAssertLessThan(data?.count ?? .max, 60_000, "Saved report should be compact and exclude raw PCM")
        let json = String(data: data ?? Data(), encoding: .utf8) ?? ""
        XCTAssertTrue(json.contains("measuredExcursionMM"))
        XCTAssertTrue(json.contains("request"))
        XCTAssertFalse(json.contains("audioLeft"))
        XCTAssertTrue(record.csv.contains("not_measured"))
    }
    #endif
}