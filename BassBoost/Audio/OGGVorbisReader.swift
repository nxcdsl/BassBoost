import Foundation
import BassBoostCore
import vorbis

private final class OGGDataSource {
    let data: Data
    var offset: Int = 0

    init(data: Data) {
        self.data = data
    }
}

private let oggReadCallback: @convention(c) (
    UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int, Int, UnsafeMutableRawPointer?
) -> Int = { _, buffer, size, nmemb, source in
    guard let buffer, let source, size > 0, nmemb > 0 else { return 0 }
    let ds = Unmanaged<OGGDataSource>.fromOpaque(source).takeUnretainedValue()
    let requested = size * nmemb
    let remaining = ds.data.count - ds.offset
    let count = min(requested, remaining)
    guard count > 0 else { return 0 }
    ds.data.copyBytes(
        to: buffer.assumingMemoryBound(to: UInt8.self),
        from: ds.offset ..< (ds.offset + count)
    )
    ds.offset += count
    return count / size
}

private let oggSeekCallback: @convention(c) (
    UnsafeMutableRawPointer?, Int64, Int32
) -> Int32 = { source, offset, whence in
    guard let source else { return -1 }
    let ds = Unmanaged<OGGDataSource>.fromOpaque(source).takeUnretainedValue()
    var target: Int64
    switch whence {
    case 0: target = offset
    case 1: target = Int64(ds.offset) + offset
    case 2: target = Int64(ds.data.count) + offset
    default: return -1
    }
    guard target >= 0, target <= Int64(ds.data.count) else { return -1 }
    ds.offset = Int(target)
    return 0
}

private let oggTellCallback: @convention(c) (UnsafeMutableRawPointer?) -> Int = { source in
    guard let source else { return -1 }
    let ds = Unmanaged<OGGDataSource>.fromOpaque(source).takeUnretainedValue()
    return ds.offset
}

/// OGG Vorbis reader backed by libvorbis (via the `vorbis` binary package) and
/// a seekable in-memory datasource. Compressed data is memory-mapped; decoded
/// PCM is produced on demand in bounded chunks, so it is never accumulated.
final class OGGVorbisReader: PCMStreamReader {
    let sampleRate: Double
    let sourceChannelCount: Int
    let totalFrames: Int64

    private let dataSource: OGGDataSource
    private let vorbisFile: UnsafeMutablePointer<OggVorbis_File>
    private var closed = false

    init(url: URL) throws {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw AudioIOError.readerUnavailable(error.localizedDescription)
        }
        guard !data.isEmpty else { throw AudioIOError.emptyFile }
        dataSource = OGGDataSource(data: data)
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: MemoryLayout<OggVorbis_File>.size,
            alignment: MemoryLayout<OggVorbis_File>.alignment
        )
        vorbisFile = raw.bindMemory(to: OggVorbis_File.self, capacity: 1)
        let callbacks = ov_callbacks(
            read_func: oggReadCallback,
            seek_func: oggSeekCallback,
            close_func: nil,
            tell_func: oggTellCallback
        )
        let status = ov_open_callbacks(
            Unmanaged.passUnretained(dataSource).toOpaque(),
            vorbisFile,
            nil,
            0,
            callbacks
        )
        guard status == 0 else {
            raw.deallocate()
            throw AudioIOError.oggOpenFailed(status)
        }
        guard let info = ov_info(vorbisFile, -1) else {
            _ = ov_clear(vorbisFile)
            raw.deallocate()
            throw AudioIOError.oggOpenFailed(-1)
        }
        let channels = Int(info.pointee.channels)
        let rate = Double(info.pointee.rate)
        guard channels > 0, rate >= 8000 else {
            _ = ov_clear(vorbisFile)
            raw.deallocate()
            throw AudioIOError.oggOpenFailed(-2)
        }
        sourceChannelCount = channels
        sampleRate = rate
        totalFrames = max(0, ov_pcm_total(vorbisFile, -1))
    }

    deinit {
        close()
    }

    func seek(toFrame frame: Int64) throws {
        guard !closed else { throw AudioIOError.readerUnavailable("OGG reader is closed") }
        let target = max(0, min(frame, max(totalFrames, 0)))
        let status = ov_pcm_seek(vorbisFile, target)
        if status != 0 {
            throw AudioIOError.oggDecodeFailed(status)
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        _ = ov_clear(vorbisFile)
        vorbisFile.deallocate()
    }

    func read(frames: Int) throws -> StereoPCM {
        guard !closed, frames > 0 else { return StereoPCM(left: [], right: []) }
        let channels = sourceChannelCount
        let wanted = min(frames, 8192)
        let bytesPerFrame = channels * 4
        var raw = [UInt8](repeating: 0, count: wanted * bytesPerFrame)
        var producedFrames = 0
        var eof = false

        while producedFrames < wanted, !eof {
            var bitstream: Int32 = 0
            let remainingFrames = wanted - producedFrames
            let gotBytes: Int = raw.withUnsafeMutableBytes { rawBuffer in
                guard let base = rawBuffer.bindMemory(to: CChar.self).baseAddress else { return 0 }
                let target = base.advanced(by: producedFrames * bytesPerFrame)
                let result = ov_read(
                    vorbisFile,
                    target,
                    Int32(remainingFrames * bytesPerFrame),
                    0,   // little-endian
                    4,   // 32-bit words carrying sign-extended 24-bit samples
                    1,   // signed
                    &bitstream
                )
                return Int(result)
            }
            if gotBytes == 0 {
                eof = true
            } else if gotBytes < 0 {
                throw AudioIOError.oggDecodeFailed(Int32(gotBytes))
            } else {
                producedFrames += gotBytes / bytesPerFrame
            }
        }

        guard producedFrames > 0 else { return StereoPCM(left: [], right: []) }
        var left = [Float](repeating: 0, count: producedFrames)
        var right = [Float](repeating: 0, count: producedFrames)
        let scale = 1.0 / 2147483648.0

        for frame in 0 ..< producedFrames {
            var extra: Float = 0
            for channel in 0 ..< channels {
                let offset = (frame * channels + channel) * 4
                let bits = UInt32(raw[offset])
                    | (UInt32(raw[offset + 1]) << 8)
                    | (UInt32(raw[offset + 2]) << 16)
                    | (UInt32(raw[offset + 3]) << 24)
                let value = Float(Double(Int32(bitPattern: bits)) * scale)
                if channel == 0 {
                    left[frame] = value
                } else if channel == 1 {
                    right[frame] = value
                } else {
                    extra += value
                }
            }
            if channels == 1 {
                right[frame] = left[frame]
            } else if channels > 2 {
                // Surround downmix: keep L/R and blend the remaining channels
                // at a conservative -9 dB so the stereo image is preserved.
                let add = extra / Float(channels - 2) * 0.35
                left[frame] += add
                right[frame] += add
            }
        }
        return StereoPCM(left: left, right: right)
    }
}