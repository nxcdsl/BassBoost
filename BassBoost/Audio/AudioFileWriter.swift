import Foundation
import AVFoundation
import AudioToolbox
import BassBoostCore

protocol PCMStreamWriter: AnyObject {
    func write(_ pcm: StereoPCM) throws
    func finish() async throws -> URL
    func cancel()
}

/// Streaming encoder for M4A (AAC), 24-bit WAV and 24-bit FLAC. PCM is handed
/// to ExtAudioFile in float32 stereo blocks and encoded incrementally, so even
/// very long files use a bounded amount of memory.
final class AudioFileWriter: PCMStreamWriter {
    let format: ExportFormat
    let finalURL: URL
    let sampleRate: Double
    let bitrate: Int
    let metadata: TrackMetadata?
    let metadataSourceURL: URL?

    private let temporaryURL: URL
    private var extFile: ExtAudioFileRef?
    private var clientFormat: AudioStreamBinaryDescription?
    private var finished = false

    private typealias AudioStreamBinaryDescription = AudioStreamBasicDescription

    init(
        finalURL: URL,
        format: ExportFormat,
        sampleRate: Double,
        bitrate: Int = 256000,
        metadata: TrackMetadata? = nil,
        metadataSourceURL: URL? = nil
    ) throws {
        self.finalURL = finalURL
        self.format = format
        self.sampleRate = max(sampleRate, 8000)
        self.bitrate = bitrate
        self.metadata = metadata
        self.metadataSourceURL = metadataSourceURL
        temporaryURL = finalURL
            .deletingLastPathComponent()
            .appendingPathComponent(".bb-\(UUID().uuidString).\(format.fileExtension)")

        try FileManager.default.createDirectory(at: finalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: temporaryURL)
        try? FileManager.default.removeItem(at: finalURL)

        var client = AudioStreamBasicDescription(
            mSampleRate: self.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        let fileDescription: AudioStreamBasicDescription
        let fileType: AudioFileTypeID

        switch format {
        case .m4a:
            fileDescription = AudioStreamBasicDescription(
                mSampleRate: self.sampleRate,
                mFormatID: kAudioFormatMPEG4AAC,
                mFormatFlags: 0,
                mBytesPerPacket: 0,
                mFramesPerPacket: 1024,
                mBytesPerFrame: 0,
                mChannelsPerFrame: 2,
                mBitsPerChannel: 0,
                mReserved: 0
            )
            fileType = kAudioFileM4AType
        case .wav:
            fileDescription = AudioStreamBasicDescription(
                mSampleRate: self.sampleRate,
                mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 6,
                mFramesPerPacket: 1,
                mBytesPerFrame: 6,
                mChannelsPerFrame: 2,
                mBitsPerChannel: 24,
                mReserved: 0
            )
            fileType = kAudioFileWAVEType
        case .flac:
            fileDescription = AudioStreamBasicDescription(
                mSampleRate: self.sampleRate,
                mFormatID: kAudioFormatFLAC,
                mFormatFlags: 0,
                mBytesPerPacket: 0,
                mFramesPerPacket: 0,
                mBytesPerFrame: 0,
                mChannelsPerFrame: 2,
                mBitsPerChannel: 24,
                mReserved: 0
            )
            fileType = kAudioFileFLACType
        }

        var description = fileDescription
        var ext: ExtAudioFileRef?
        let createStatus = ExtAudioFileCreateWithURL(
            temporaryURL as CFURL,
            fileType,
            &description,
            nil,
            kAudioFileFlags_EraseFile,
            &ext
        )
        guard createStatus == noErr, let created = ext else {
            throw AudioIOError.osStatus("Create \(format.title) encoder", createStatus)
        }
        extFile = created

        let clientStatus = ExtAudioFileSetProperty(
            created,
            kExtAudioFileProperty_ClientDataFormat,
            UInt32(MemoryLayout<AudioStreamBasicDescription>.size),
            &client
        )
        guard clientStatus == noErr else {
            ExtAudioFileDispose(created)
            extFile = nil
            try? FileManager.default.removeItem(at: temporaryURL)
            throw AudioIOError.osStatus("Set client format for \(format.title)", clientStatus)
        }
        clientFormat = client

        if format == .m4a {
            // Bitrate is a property of the encoder's internal AudioConverter.
            var converter: AudioConverterRef?
            var converterSize = UInt32(MemoryLayout<AudioConverterRef?>.size)
            let getStatus = ExtAudioFileGetProperty(
                created,
                kExtAudioFileProperty_AudioConverter,
                &converterSize,
                &converter
            )
            if getStatus == noErr, let converter {
                var rate = UInt32(self.bitrate)
                _ = AudioConverterSetProperty(
                    converter,
                    kAudioConverterEncodeBitRate,
                    UInt32(MemoryLayout<UInt32>.size),
                    &rate
                )
            }
        }
    }

    deinit {
        if let extFile {
            ExtAudioFileDispose(extFile)
        }
        try? FileManager.default.removeItem(at: temporaryURL)
    }

    func write(_ pcm: StereoPCM) throws {
        guard !finished, let extFile else { return }
        let count = pcm.frameCount
        guard count > 0 else { return }
        var left = Array(pcm.left.prefix(count))
        var right = Array(pcm.right.prefix(count))

        var writeError: OSStatus = noErr
        left.withUnsafeMutableBytes { leftRaw in
            right.withUnsafeMutableBytes { rightRaw in
                let bufferList = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(bufferList.unsafeMutablePointer) }
                bufferList.unsafeMutablePointer.pointee.mNumberBuffers = 2
                bufferList[0] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(count * MemoryLayout<Float>.size),
                    mData: leftRaw.baseAddress
                )
                bufferList[1] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(count * MemoryLayout<Float>.size),
                    mData: rightRaw.baseAddress
                )
                writeError = ExtAudioFileWrite(extFile, UInt32(count), bufferList.unsafeMutablePointer)
            }
        }
        if writeError != noErr {
            throw AudioIOError.osStatus("Encode \(format.title)", writeError)
        }
    }

    private func closeEncoder() throws {
        guard let extFile else { return }
        self.extFile = nil
        let status = ExtAudioFileDispose(extFile)
        if status != noErr {
            throw AudioIOError.osStatus("Finalize \(format.title)", status)
        }
    }

    func finish() async throws -> URL {
        guard !finished else { return finalURL }
        finished = true
        try closeEncoder()

        switch format {
        case .m4a:
            if let metadata, !metadata.isEmpty {
                do {
                    try await remuxM4AWithMetadata(metadata)
                    try? FileManager.default.removeItem(at: temporaryURL)
                    return finalURL
                } catch {
                    // Metadata is best-effort; never lose the encoded audio.
                    try? FileManager.default.removeItem(at: finalURL)
                    try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
                    return finalURL
                }
            }
            try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            return finalURL
        case .wav:
            if let metadata { try? WAVMetadata.append(metadata, to: temporaryURL) }
            try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            return finalURL
        case .flac:
            if let metadata { try? FLACMetadata.insert(metadata, into: temporaryURL) }
            try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            return finalURL
        }
    }

    func cancel() {
        guard !finished else { return }
        finished = true
        if let extFile {
            ExtAudioFileDispose(extFile)
            self.extFile = nil
        }
        try? FileManager.default.removeItem(at: temporaryURL)
        try? FileManager.default.removeItem(at: finalURL)
    }

    private func remuxM4AWithMetadata(_ metadata: TrackMetadata) async throws {
        let asset = AVURLAsset(url: temporaryURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw AudioIOError.exportFailed("Passthrough exporter unavailable")
        }
        var items: [AVMetadataItem] = []
        if let title = metadata.title, !title.isEmpty { items.append(Self.textItem(.commonIdentifierTitle, title)) }
        if let artist = metadata.artist, !artist.isEmpty { items.append(Self.textItem(.commonIdentifierArtist, artist)) }
        if let album = metadata.album, !album.isEmpty { items.append(Self.textItem(.commonIdentifierAlbumName, album)) }
        if let artwork = metadata.artworkData, !artwork.isEmpty { items.append(Self.dataItem(.commonIdentifierArtwork, artwork)) }
        items.append(Self.textItem(.commonIdentifierComment, "Processed with Bass Boost · Maximum Visual Excursion Edition"))

        try? FileManager.default.removeItem(at: finalURL)
        session.outputURL = finalURL
        session.outputFileType = .m4a
        session.metadata = items
        session.shouldOptimizeForNetworkUse = false

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                switch session.status {
                case .completed:
                    continuation.resume()
                case .cancelled:
                    continuation.resume(throwing: CancellationError())
                default:
                    continuation.resume(throwing: AudioIOError.exportFailed(session.error?.localizedDescription ?? "Unknown export error"))
                }
            }
        }
    }

    private static func textItem(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value as NSString
        item.extendedLanguageTag = "und"
        return item
    }

    private static func dataItem(_ identifier: AVMetadataIdentifier, _ value: Data) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value as NSData
        item.extendedLanguageTag = "und"
        return item
    }
}

// MARK: - WAV LIST/INFO metadata

enum WAVMetadata {
    static func append(_ metadata: TrackMetadata, to url: URL) throws {
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: 0)
        guard let header = try handle.read(upToCount: 12), header.count == 12 else { return }
        guard header.prefix(4) == Data("RIFF".utf8) else { return }

        var fields: [(String, String)] = []
        if let title = metadata.title, !title.isEmpty { fields.append(("INAM", title)) }
        if let artist = metadata.artist, !artist.isEmpty { fields.append(("IART", artist)) }
        if let album = metadata.album, !album.isEmpty { fields.append(("IPRD", album)) }
        fields.append(("ISFT", "Bass Boost 1.0"))
        fields.append(("ICMT", "Processed with Bass Boost · Maximum Visual Excursion Edition"))

        var body = Data()
        body.append(Data("INFO".utf8))
        for (key, value) in fields {
            var data = value.data(using: .utf8) ?? Data()
            // INFO strings are null-terminated; pad to even length.
            data.append(0)
            if data.count % 2 == 1 { data.append(0) }
            body.append(Data(key.utf8))
            body.append(littleEndian(UInt32(data.count)))
            body.append(data)
        }

        let chunk = Data("LIST".utf8) + littleEndian(UInt32(body.count)) + body
        try handle.seekToEnd()
        let startOffset = try handle.offset()
        try handle.write(contentsOf: chunk)

        let newSize = startOffset + UInt64(chunk.count) - 8
        guard newSize <= UInt64(UInt32.max) else { return }
        try handle.seek(toOffset: 4)
        try handle.write(contentsOf: littleEndian(UInt32(newSize)))
    }

    private static func littleEndian(_ value: UInt32) -> Data {
        var v = value.littleEndian
        return Data(bytes: &v, count: MemoryLayout<UInt32>.size)
    }
}

// MARK: - FLAC VORBIS_COMMENT metadata

enum FLACMetadata {
    static func insert(_ metadata: TrackMetadata, into url: URL) throws {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        guard let magic = try input.read(upToCount: 4), magic == Data("fLaC".utf8) else { return }
        guard let firstHeader = try readExactly(input, 4) else { return }
        guard (firstHeader[0] & 0x7F) == 0 else { return } // STREAMINFO must be first
        let length = (Int(firstHeader[1]) << 16) | (Int(firstHeader[2]) << 8) | Int(firstHeader[3])
        guard let streamInfo = try readExactly(input, length) else { return }

        var comments: [String] = []
        if let title = metadata.title, !title.isEmpty { comments.append("TITLE=\(title)") }
        if let artist = metadata.artist, !artist.isEmpty { comments.append("ARTIST=\(artist)") }
        if let album = metadata.album, !album.isEmpty { comments.append("ALBUM=\(album)") }
        comments.append("COMMENT=Processed with Bass Boost · Maximum Visual Excursion Edition")
        let vendor = "Bass Boost 1.0.0"

        var commentData = Data()
        let vendorBytes = Data(vendor.utf8)
        commentData.append(littleEndian(UInt32(vendorBytes.count)))
        commentData.append(vendorBytes)
        commentData.append(littleEndian(UInt32(comments.count)))
        for comment in comments {
            let bytes = Data(comment.utf8)
            commentData.append(littleEndian(UInt32(bytes.count)))
            commentData.append(bytes)
        }

        let streamInfoWasLast = (firstHeader[0] & 0x80) != 0
        var newFirstHeader = firstHeader
        if streamInfoWasLast { newFirstHeader[0] &= 0x7F }
        var blockHeader = Data([0x04 | (streamInfoWasLast ? 0x80 : 0x00)])
        let n = commentData.count
        blockHeader.append(UInt8((n >> 16) & 0xFF))
        blockHeader.append(UInt8((n >> 8) & 0xFF))
        blockHeader.append(UInt8(n & 0xFF))

        let tempURL = url.deletingLastPathComponent().appendingPathComponent(".bb-flac-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: tempURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: tempURL)
        do {
            try output.write(contentsOf: Data("fLaC".utf8))
            try output.write(contentsOf: newFirstHeader)
            try output.write(contentsOf: streamInfo)
            try output.write(contentsOf: blockHeader)
            try output.write(contentsOf: commentData)
            while autoreleasepool(invoking: {
                guard let chunk = try? input.read(upToCount: 1_048_576), let chunk, !chunk.isEmpty else { return false }
                try? output.write(contentsOf: chunk)
                return true
            }) {}
            try output.close()
            try input.close()
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tempURL)
        } catch {
            try? output.close()
            try? FileManager.default.removeItem(at: tempURL)
            throw error
        }
    }

    private static func readExactly(_ handle: FileHandle, _ count: Int) throws -> Data? {
        var result = Data()
        while result.count < count {
            guard let chunk = try handle.read(upToCount: count - result.count), !chunk.isEmpty else { return nil }
            result.append(chunk)
        }
        return result
    }

    private static func littleEndian(_ value: UInt32) -> Data {
        var v = value.littleEndian
        return Data(bytes: &v, count: MemoryLayout<UInt32>.size)
    }
}