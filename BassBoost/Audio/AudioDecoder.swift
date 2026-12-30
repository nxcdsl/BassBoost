import Foundation
import AVFoundation
import BassBoostCore

enum AudioDecoder {
    static func inspect(url: URL) throws -> AudioTrack {
        let ext = url.pathExtension.lowercased()
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let id = UUID()
        let name = url.lastPathComponent

        if AudioFormatSupport.oggExtensions.contains(ext) {
            let reader = try OGGVorbisReader(url: url)
            defer { reader.close() }
            let frames = reader.totalFrames
            return AudioTrack(
                id: id,
                url: url,
                name: name,
                duration: reader.sampleRate > 0 ? Double(frames) / reader.sampleRate : 0,
                sampleRate: reader.sampleRate,
                channelCount: reader.sourceChannelCount,
                fileSize: size,
                formatLabel: "OGG Vorbis",
                isOGG: true
            )
        }

        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw AudioIOError.readerUnavailable(error.localizedDescription)
        }
        let format = file.processingFormat
        let sr = format.sampleRate
        guard sr > 0 else { throw AudioIOError.readerUnavailable("Invalid sample rate") }
        let frames = file.length
        return AudioTrack(
            id: id,
            url: url,
            name: name,
            duration: Double(frames) / sr,
            sampleRate: sr,
            channelCount: Int(file.fileFormat.channelCount),
            fileSize: size,
            formatLabel: AudioFormatSupport.label(for: url),
            isOGG: false
        )
    }

    static func makeReader(url: URL) throws -> PCMStreamReader {
        let ext = url.pathExtension.lowercased()
        if AudioFormatSupport.oggExtensions.contains(ext) {
            return try OGGVorbisReader(url: url)
        }
        return try AVAudioFileReader(url: url)
    }
}

/// AVFoundation-backed PCM reader for M4A (AAC/ALAC), MP3, WAV, FLAC, AAC,
/// AIFF and other Core Audio formats. It reads in caller-sized chunks,
/// preserving the source sample rate and converting to stereo Float32.
final class AVAudioFileReader: PCMStreamReader {
    let sampleRate: Double
    let sourceChannelCount: Int
    let totalFrames: Int64

    private let file: AVAudioFile
    private let clientFormat: AVAudioFormat
    private let formatChannelCount: Int
    /// Set once the stream is exhausted, and cleared by `seek`.
    private var reachedEnd = false
    /// Frames decoded so far on this position; used to tell a real end-of-stream
    /// from a corrupt file that fails on the very first read.
    private var framesDecoded: Int64 = 0

    init(url: URL) throws {
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw AudioIOError.readerUnavailable(error.localizedDescription)
        }
        let format = file.processingFormat
        guard format.sampleRate > 0, format.channelCount > 0, let floatFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: format.sampleRate,
            channels: format.channelCount,
            interleaved: false
        ) else {
            throw AudioIOError.readerUnavailable("Unsupported PCM layout")
        }
        sampleRate = format.sampleRate
        sourceChannelCount = Int(file.fileFormat.channelCount)
        totalFrames = file.length
        clientFormat = floatFormat
        formatChannelCount = Int(format.channelCount)
    }

    func close() {
        // AVAudioFile has no explicit close; releasing the reader closes it.
    }

    func seek(toFrame frame: Int64) throws {
        file.framePosition = max(0, min(frame, totalFrames))
        reachedEnd = false
        framesDecoded = 0
    }

    func read(frames: Int) throws -> StereoPCM {
        guard frames > 0, !reachedEnd else { return StereoPCM(left: [], right: []) }

        // AVAudioFile.read throws `Foundation._GenericObjCError` (code 0) when it is
        // asked to read at EOF on iOS 18 / iOS 26 instead of returning zero frames.
        // That broke every whole-file loop (analysis, export, preview) at the very
        // last chunk, so never request past the end of the stream.
        let position = file.framePosition
        var requested = frames
        if totalFrames > 0 {
            let remaining = totalFrames - position
            if remaining <= 0 {
                reachedEnd = true
                return StereoPCM(left: [], right: [])
            }
            if Int64(requested) > remaining { requested = Int(remaining) }
        }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: clientFormat, frameCapacity: AVAudioFrameCount(requested)) else {
            throw AudioIOError.readerUnavailable("Could not allocate PCM buffer")
        }
        do {
            try file.read(into: buffer, frameCount: AVAudioFrameCount(requested))
        } catch {
            // Compressed containers may report an estimated length, so the real end
            // can arrive before framePosition == length. Treat that as EOF only when
            // at least one chunk has already decoded successfully.
            if framesDecoded > 0, Self.isEndOfStreamError(error) {
                reachedEnd = true
                return StereoPCM(left: [], right: [])
            }
            throw AudioIOError.readerUnavailable(error.localizedDescription)
        }
        let count = Int(buffer.frameLength)
        guard count > 0 else {
            reachedEnd = true
            return StereoPCM(left: [], right: [])
        }
        framesDecoded += Int64(count)
        guard let channelData = buffer.floatChannelData else {
            throw AudioIOError.readerUnavailable("Missing float channel data")
        }

        var left = [Float](repeating: 0, count: count)
        var right = [Float](repeating: 0, count: count)

        if formatChannelCount == 1 {
            let mono = channelData[0]
            for i in 0 ..< count {
                let v = mono[i].isFinite ? mono[i] : 0
                left[i] = v
                right[i] = v
            }
        } else if formatChannelCount == 2 {
            let l = channelData[0]
            let r = channelData[1]
            for i in 0 ..< count {
                left[i] = l[i].isFinite ? l[i] : 0
                right[i] = r[i].isFinite ? r[i] : 0
            }
        } else {
            // Conservative surround fold-down: L/R plus -9 dB of the averaged
            // remaining channels (centre, LFE, surrounds).
            let extraCount = Float(formatChannelCount - 2)
            for i in 0 ..< count {
                var extra: Float = 0
                for ch in 2 ..< formatChannelCount {
                    let v = channelData[ch][i]
                    extra += v.isFinite ? v : 0
                }
                let add = extra / extraCount * 0.35
                let l = channelData[0][i]
                let r = channelData[1][i]
                left[i] = (l.isFinite ? l : 0) + add
                right[i] = (r.isFinite ? r : 0) + add
            }
        }
        return StereoPCM(left: left, right: right)
    }

    /// `Foundation._GenericObjCError` / `NSCocoaErrorDomain` code 0 is what
    /// AVAudioFile raises when the decoder runs out of packets.
    private static func isEndOfStreamError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == "Foundation._GenericObjCError" { return true }
        if ns.domain == NSCocoaErrorDomain, ns.code == 0 { return true }
        return false
    }
}

enum AudioMetadataService {
    /// Reads common container metadata. Artwork is preserved for M4A remuxing.
    ///
    /// The synchronous `AVURLAsset.commonMetadata` / `.metadata` accessors are
    /// deprecated since iOS 16 and return nothing on current systems, which is why
    /// exported files used to lose their tags, so this loads asynchronously.
    static func extract(from url: URL) async -> TrackMetadata {
        let asset = AVURLAsset(url: url)
        var metadata = TrackMetadata()
        let common = (try? await asset.load(.commonMetadata)) ?? []
        for item in common {
            guard let identifier = item.identifier else { continue }
            switch identifier {
            case .commonIdentifierTitle:
                metadata.title = await stringValue(of: item)
            case .commonIdentifierArtist:
                metadata.artist = await stringValue(of: item)
            case .commonIdentifierAlbumName:
                metadata.album = await stringValue(of: item)
            case .commonIdentifierArtwork:
                metadata.artworkData = try? await item.load(.dataValue)
            case .commonIdentifierDescription:
                if metadata.comment == nil { metadata.comment = await stringValue(of: item) }
            default:
                break
            }
        }
        // User comments live in the iTunes metadata namespace (`©com`), which
        // AVFoundation does not surface through `commonMetadata`.
        let allItems = (try? await asset.load(.metadata)) ?? []
        for item in allItems where item.identifier == .iTunesMetadataUserComment {
            if let comment = await stringValue(of: item) {
                metadata.comment = comment
            }
        }
        return metadata
    }

    private static func stringValue(of item: AVMetadataItem) async -> String? {
        if let s = try? await item.load(.stringValue) { return s }
        if let value = try? await item.load(.value), let s = value as? String { return s }
        return nil
    }
}