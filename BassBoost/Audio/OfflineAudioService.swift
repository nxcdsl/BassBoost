import Foundation
import BassBoostCore

enum AppDirectories {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var imports: URL {
        documents.appendingPathComponent("BassBoost Imports", isDirectory: true)
    }
    static var exports: URL {
        documents.appendingPathComponent("BassBoost Exports", isDirectory: true)
    }
    static var labResults: URL {
        documents.appendingPathComponent("BassBoost Lab", isDirectory: true)
    }
    static var previews: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BassBoostPreviews", isDirectory: true)
    }

    static func ensure(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}

final class CancellationFlag {
    private let lock = NSLock()
    private var value = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func cancel() {
        lock.lock()
        value = true
        lock.unlock()
    }
}

struct ExportResult: Equatable {
    let url: URL
    let format: ExportFormat
    let frames: Int64
    let durationSeconds: Double
    let processingSeconds: Double
    let before: AudioMetrics
    let after: AudioMetrics
    let metadataPreserved: Bool
    let wasCancelled: Bool
}

enum ProcessingStage: String {
    case reading = "Reading audio"
    case processing = "DSP processing"
    case encoding = "Encoding output"
    case finalizing = "Finalizing file"
}

struct PreviewPair: Equatable {
    let originalURL: URL
    let processedURL: URL
    let durationSeconds: Double
    let startSeconds: Double
    let processingTime: Double
    let processedMetrics: AudioMetrics
}

enum OfflineAudioService {
    static let chunkFrames = 4096
    static let previewDurationSeconds = 24.0

    // MARK: - Whole-file analysis

    /// Analyses a complete file in streaming chunks. Synchronous: call from a
    /// background task/queue, never from the main actor.
    static func analyze(
        url: URL,
        cancellation: CancellationFlag? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws -> AudioMetrics {
        let reader = try AudioDecoder.makeReader(url: url)
        defer { reader.close() }
        let total = max(reader.totalFrames, 0)
        let analyzer = StreamingAnalyzer(
            sampleRate: reader.sampleRate,
            channelCount: 2,
            totalFramesHint: Int(min(total, Int64(Int.max)))
        )
        var processed: Int64 = 0
        var lastReported = -1
        while true {
            if cancellation?.isCancelled == true { throw AudioIOError.cancelled }
            let chunk = try reader.read(frames: chunkFrames * 2)
            if chunk.isEmpty { break }
            analyzer.append(left: chunk.left, right: chunk.right)
            processed += Int64(chunk.frameCount)
            if total > 0 {
                let percent = Int(Double(processed) / Double(total) * 100)
                if percent != lastReported, percent % 2 == 0 {
                    lastReported = percent
                    progress?(min(1, Double(processed) / Double(total)))
                }
            }
        }
        return analyzer.finalize()
    }

    // MARK: - Whole-file export

    static func processFile(
        inputURL: URL,
        outputURL: URL,
        format: ExportFormat,
        parameters: DSPParameters,
        bitrateKbps: Int = 256,
        cancellation: CancellationFlag? = nil,
        progress: ((Double, ProcessingStage) -> Void)? = nil
    ) async throws -> ExportResult {
        let started = Date()
        let reader = try AudioDecoder.makeReader(url: inputURL)
        defer { reader.close() }
        let metadata = AudioMetadataService.extract(from: inputURL)
        let writer = try AudioFileWriter(
            finalURL: outputURL,
            format: format,
            sampleRate: reader.sampleRate,
            bitrate: max(bitrateKbps, 32) * 1000,
            metadata: metadata,
            metadataSourceURL: inputURL
        )
        let engine = OfflineRenderEngine(sampleRate: reader.sampleRate, parameters: parameters, blockSize: chunkFrames)
        let total = max(reader.totalFrames, 0)
        let beforeAnalyzer = StreamingAnalyzer(
            sampleRate: reader.sampleRate,
            channelCount: 2,
            totalFramesHint: Int(min(total, Int64(Int.max)))
        )
        let afterAnalyzer = StreamingAnalyzer(
            sampleRate: reader.sampleRate,
            channelCount: 2,
            totalFramesHint: Int(min(total, Int64(Int.max)))
        )
        var processed: Int64 = 0
        var lastUIUpdate = Date.distantPast

        do {
            while true {
                if cancellation?.isCancelled == true {
                    writer.cancel()
                    throw AudioIOError.cancelled
                }
                let chunk = try reader.read(frames: chunkFrames)
                if chunk.isEmpty { break }
                let output = engine.process(left: chunk.left, right: chunk.right)
                if cancellation?.isCancelled == true {
                    writer.cancel()
                    throw AudioIOError.cancelled
                }
                try writer.write(output)
                beforeAnalyzer.append(left: chunk.left, right: chunk.right)
                afterAnalyzer.append(left: output.left, right: output.right)
                processed += Int64(output.frameCount)
                let now = Date()
                if now.timeIntervalSince(lastUIUpdate) > 0.05 {
                    lastUIUpdate = now
                    let fraction = total > 0 ? min(1, Double(processed) / Double(total)) : 0
                    progress?(fraction * 0.92, fraction < 0.04 ? .reading : .processing)
                }
            }
            progress?(0.95, .finalizing)
            let finalURL = try await writer.finish()
            let before = beforeAnalyzer.finalize()
            let after = afterAnalyzer.finalize()
            progress?(1.0, .finalizing)
            return ExportResult(
                url: finalURL,
                format: format,
                frames: processed,
                durationSeconds: reader.sampleRate > 0 ? Double(processed) / reader.sampleRate : 0,
                processingSeconds: Date().timeIntervalSince(started),
                before: before,
                after: after,
                metadataPreserved: !metadata.isEmpty,
                wasCancelled: false
            )
        } catch {
            if cancellation?.isCancelled == true {
                writer.cancel()
            }
            throw error
        }
    }

    // MARK: - Preview / A-B clip

    /// Renders two identical short clips (original and processed) for A/B
    /// monitoring. Both are 24-bit WAV at the source sample rate and share the
    /// same start point, duration and edge fades so switching is seamless.
    static func renderPreviewPair(
        inputURL: URL,
        parameters: DSPParameters,
        durationSeconds: Double = previewDurationSeconds,
        cancellation: CancellationFlag? = nil
    ) throws -> PreviewPair {
        let started = Date()
        let reader = try AudioDecoder.makeReader(url: inputURL)
        defer { reader.close() }
        let sr = reader.sampleRate
        let total = max(reader.totalFrames, 1)
        let wantedFrames = min(Int64(durationSeconds * sr), total)
        let maxStart = max(0, total - wantedFrames)
        let startFrame = min(maxStart, Int64(Double(total) * 0.2))
        try reader.seek(toFrame: startFrame)

        AppDirectories.ensure(AppDirectories.previews)
        let tag = UUID().uuidString.prefix(8)
        let originalURL = AppDirectories.previews.appendingPathComponent("original-\(tag).wav")
        let processedURL = AppDirectories.previews.appendingPathComponent("processed-\(tag).wav")

        let originalWriter = try AudioFileWriter(finalURL: originalURL, format: .wav, sampleRate: sr)
        let processedWriter = try AudioFileWriter(finalURL: processedURL, format: .wav, sampleRate: sr)
        let engine = OfflineRenderEngine(sampleRate: sr, parameters: parameters, blockSize: chunkFrames)
        let analyzer = StreamingAnalyzer(
            sampleRate: sr, channelCount: 2, totalFramesHint: Int(min(wantedFrames, Int64(Int.max)))
        )
        let fadeFrames = max(1, min(Int(0.02 * sr), Int(wantedFrames) / 4))
        var rendered = 0
        var pendingOriginal = StereoPCM(left: [], right: [])
        var pendingProcessed = StereoPCM(left: [], right: [])

        do {
            while Int64(rendered) < wantedFrames {
                if cancellation?.isCancelled == true { throw AudioIOError.cancelled }
                let remaining = Int(wantedFrames) - rendered
                var chunk = try reader.read(frames: min(chunkFrames, remaining))
                if chunk.isEmpty { break }
                var processed = engine.process(left: chunk.left, right: chunk.right)
                if rendered == 0 {
                    Self.applyFadeIn(&chunk.left, fadeFrames: fadeFrames)
                    Self.applyFadeIn(&chunk.right, fadeFrames: fadeFrames)
                    Self.applyFadeIn(&processed.left, fadeFrames: fadeFrames)
                    Self.applyFadeIn(&processed.right, fadeFrames: fadeFrames)
                }
                analyzer.append(left: processed.left, right: processed.right)
                pendingOriginal.left.append(contentsOf: chunk.left)
                pendingOriginal.right.append(contentsOf: chunk.right)
                pendingProcessed.left.append(contentsOf: processed.left)
                pendingProcessed.right.append(contentsOf: processed.right)
                rendered += chunk.frameCount

                // Keep a small look-back window so the final fade-out can be
                // applied across block boundaries without buffering the clip.
                if Int64(rendered) < wantedFrames, pendingOriginal.left.count >= chunkFrames * 2 {
                    let flushCount = pendingOriginal.left.count - chunkFrames
                    let toWrite = StereoPCM(
                        left: Array(pendingOriginal.left.prefix(flushCount)),
                        right: Array(pendingOriginal.right.prefix(flushCount))
                    )
                    let processedToWrite = StereoPCM(
                        left: Array(pendingProcessed.left.prefix(flushCount)),
                        right: Array(pendingProcessed.right.prefix(flushCount))
                    )
                    pendingOriginal.left.removeFirst(flushCount)
                    pendingOriginal.right.removeFirst(flushCount)
                    pendingProcessed.left.removeFirst(flushCount)
                    pendingProcessed.right.removeFirst(flushCount)
                    try originalWriter.write(toWrite)
                    try processedWriter.write(processedToWrite)
                }
            }
            guard rendered > 0 else { throw AudioIOError.emptyFile }

            // Flush the tail with an identical fade-out on both clips.
            var original = pendingOriginal
            var processed = pendingProcessed
            Self.applyFadeOut(&original.left, fadeFrames: fadeFrames)
            Self.applyFadeOut(&original.right, fadeFrames: fadeFrames)
            Self.applyFadeOut(&processed.left, fadeFrames: fadeFrames)
            Self.applyFadeOut(&processed.right, fadeFrames: fadeFrames)
            try originalWriter.write(original)
            try processedWriter.write(processed)
            _ = try waitForFinish(originalWriter)
            _ = try waitForFinish(processedWriter)
            let metrics = analyzer.finalize()
            return PreviewPair(
                originalURL: originalURL,
                processedURL: processedURL,
                durationSeconds: Double(rendered) / sr,
                startSeconds: Double(startFrame) / sr,
                processingTime: Date().timeIntervalSince(started),
                processedMetrics: metrics
            )
        } catch {
            originalWriter.cancel()
            processedWriter.cancel()
            throw error
        }
    }

    /// Renders one short processed clip (used by tests and quick exports).
    static func renderPreviewClip(
        inputURL: URL,
        outputURL: URL,
        parameters: DSPParameters,
        startSeconds: Double = 0,
        durationSeconds: Double = 12
    ) async throws -> URL {
        let reader = try AudioDecoder.makeReader(url: inputURL)
        defer { reader.close() }
        let sr = reader.sampleRate
        let start = max(0, min(Int64(startSeconds * sr), reader.totalFrames))
        try reader.seek(toFrame: start)
        let wanted = min(Int64(durationSeconds * sr), reader.totalFrames - start)
        let writer = try AudioFileWriter(finalURL: outputURL, format: .wav, sampleRate: sr)
        let engine = OfflineRenderEngine(sampleRate: sr, parameters: parameters, blockSize: chunkFrames)
        var rendered: Int64 = 0
        while rendered < wanted {
            let chunk = try reader.read(frames: min(chunkFrames, Int(wanted - rendered)))
            if chunk.isEmpty { break }
            try writer.write(engine.process(left: chunk.left, right: chunk.right))
            rendered += Int64(chunk.frameCount)
        }
        return try await writer.finish()
    }

    static func waitForFinish(_ writer: AudioFileWriter) throws -> URL {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<URL, Error> = .failure(AudioIOError.exportFailed("Preview finalization did not run"))
        Task.detached {
            do {
                let url = try await writer.finish()
                result = .success(url)
            } catch {
                result = .failure(error)
            }
            semaphore.signal()
        }
        semaphore.wait()
        return try result.get()
    }

    private static func applyFadeIn(_ samples: inout [Float], fadeFrames: Int) {
        let fade = min(fadeFrames, samples.count)
        guard fade > 0 else { return }
        for i in 0 ..< fade {
            samples[i] *= Float(0.5 * (1 - cos(Double.pi * Double(i) / Double(fade))))
        }
    }

    private static func applyFadeOut(_ samples: inout [Float], fadeFrames: Int) {
        let fade = min(fadeFrames, samples.count)
        guard fade > 0 else { return }
        let count = samples.count
        for k in 0 ..< fade {
            samples[count - 1 - k] *= Float(0.5 * (1 - cos(Double.pi * Double(k) / Double(fade))))
        }
    }

    static func outputFileName(for input: AudioTrack, preset: BassPreset, format: ExportFormat) -> String {
        let base = sanitizedFileStem(input.displayTitle)
        let suffix = preset.id.replacingOccurrences(of: "-", with: "_")
        return "\(base)_bassboost_\(suffix).\(format.fileExtension)"
    }

    static func sanitizedFileStem(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-"))
        let cleaned = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? "audio" : String(result.prefix(70))
    }
}