import Foundation
import AudioToolbox
import BassBoostCore

struct AudioTrack: Identifiable, Equatable, Sendable {
    let id: UUID
    var url: URL
    var name: String
    var duration: Double
    var sampleRate: Double
    var channelCount: Int
    var fileSize: Int64
    var formatLabel: String
    var isOGG: Bool

    var displayTitle: String {
        (name as NSString).deletingPathExtension
    }

    var detailLine: String {
        "\(formatLabel) · \(BBFormat.time(duration)) · \(Int(sampleRate)) Hz · \(channelCount == 1 ? "单声道" : "\(channelCount) 声道") · \(BBFormat.bytes(fileSize))"
    }
}

enum ExportFormat: String, CaseIterable, Identifiable, Codable {
    case m4a
    case wav
    case flac

    var id: String { rawValue }
    var title: String {
        switch self {
        case .m4a: return "M4A"
        case .wav: return "WAV"
        case .flac: return "FLAC"
        }
    }
    var subtitle: String {
        switch self {
        case .m4a: return "AAC · 兼容性最佳"
        case .wav: return "24-bit PCM · 无损"
        case .flac: return "24-bit · 无损压缩"
        }
    }
    var fileExtension: String { rawValue }
    var icon: String {
        switch self {
        case .m4a: return "music.note"
        case .wav: return "waveform"
        case .flac: return "opticaldisc"
        }
    }
}

enum AudioIOError: LocalizedError, Equatable, Sendable {
    case unsupportedFormat(String)
    case readerUnavailable(String)
    case emptyFile
    case osStatus(String, OSStatus)
    case oggOpenFailed(Int32)
    case oggDecodeFailed(Int32)
    case cancelled
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            return "不支持的音频格式：.\(ext)"
        case .readerUnavailable(let message):
            return "无法读取音频：\(message)"
        case .emptyFile:
            return "该音频文件不包含任何音频帧。"
        case .osStatus(let stage, let status):
            return "\(stage) 失败（OSStatus \(status)）。"
        case .oggOpenFailed(let code):
            return "无法打开 OGG Vorbis 音频流（代码 \(code)）。"
        case .oggDecodeFailed(let code):
            return "OGG Vorbis 解码错误（代码 \(code)）。"
        case .cancelled:
            return "处理已取消。"
        case .exportFailed(let message):
            return "导出失败：\(message)"
        }
    }
}

/// Sequential reader that always yields stereo Float32 PCM at the source
/// sample rate. Chunk size is controlled by the caller so memory stays bounded.
protocol PCMStreamReader: AnyObject {
    var sampleRate: Double { get }
    var sourceChannelCount: Int { get }
    var totalFrames: Int64 { get }
    func read(frames: Int) throws -> StereoPCM
    func seek(toFrame frame: Int64) throws
    func close()
}

struct TrackMetadata: Equatable {
    var title: String?
    var artist: String?
    var album: String?
    var artworkData: Data?
    var comment: String?

    var isEmpty: Bool {
        title == nil && artist == nil && album == nil && artworkData == nil
    }
}

enum AudioFormatSupport {
    static let nativeExtensions: Set<String> = [
        "m4a", "mp4", "aac", "mp3", "wav", "wave", "flac", "aif", "aiff", "aifc", "caf", "m4b"
    ]
    static let oggExtensions: Set<String> = ["ogg", "oga"]
    static let importExtensions: Set<String> = nativeExtensions.union(oggExtensions)

    static func label(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "m4a", "m4b": return "M4A"
        case "mp4": return "MP4 音频"
        case "aac": return "AAC"
        case "mp3": return "MP3"
        case "wav", "wave": return "WAV"
        case "flac": return "FLAC"
        case "aif", "aiff", "aifc": return "AIFF"
        case "caf": return "CAF"
        case "ogg", "oga": return "OGG Vorbis"
        default: return ext.uppercased()
        }
    }
}