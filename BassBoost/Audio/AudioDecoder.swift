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
    }

    func read(frames: Int) throws -> StereoPCM {
        guard frames > 0 else { return StereoPCM(left: [], right: []) }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: clientFormat, frameCapacity: AVAudioFrameCount(frames)) else {
            throw AudioIOError.readerUnavailable("Could not allocate PCM buffer")
        }
        do {
            try file.read(into: buffer, frameCount: AVAudioFrameCount(frames))
        } catch {
            throw AudioIOError.readerUnavailable(error.localizedDescription)
        }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return StereoPCM(left: [], right: []) }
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
}

enum AudioMetadataService {
    /// Reads common container metadata. Artwork is preserved for M4A remuxing.
    static func extract(from url: URL) -> TrackMetadata {
        let asset = AVURLAsset(url: url)
        var metadata = TrackMetadata()
        let common = asset.commonMetadata
        for item in common {
            guard let identifier = item.identifier else { continue }
            switch identifier {
            case .commonIdentifierTitle:
                metadata.title = stringValue(item)
            case .commonIdentifierArtist:
                metadata.artist = stringValue(item)
            case .commonIdentifierAlbumName:
                metadata.album = stringValue(item)
            case .commonIdentifierArtwork:
                metadata.artworkData = item.dataValue
            case .commonIdentifierDescription:
                if metadata.comment == nil { metadata.comment = stringValue(item) }
            default:
                break
            }
        }
        // User comments live in the iTunes metadata namespace (`©com`), which
        // AVFoundation does not surface through `commonMetadata`.
        for item in asset.metadata {
            guard let identifier = item.identifier else { continue }
            if identifier == .iTunesMetadataUserComment {
                metadata.comment = stringValue(item)
            }
        }
        return metadata
    }

    private static func stringValue(_ item: AVMetadataItem) -> String? {
        if let s = item.stringValue { return s }
        if let s = item.value as? String { return s }
        return nil
    }
}