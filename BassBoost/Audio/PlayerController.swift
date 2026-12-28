import Foundation
import AVFoundation
import Combine
import BassBoostCore

@MainActor
final class PlayerController: NSObject, ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var isProcessed = true
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var liveSpectrum: SpectrumSnapshot = .silent
    @Published private(set) var isReady = false
    @Published var errorMessage: String?

    private let engine = AVAudioEngine()
    private let originalPlayer = AVAudioPlayerNode()
    private let processedPlayer = AVAudioPlayerNode()
    private let meterMixer = AVAudioMixerNode()

    private var originalFile: AVAudioFile?
    private var processedFile: AVAudioFile?
    private var activePlayer: AVAudioPlayerNode?
    private var sampleRate: Double = 44100
    private var startFrame: AVAudioFramePosition = 0
    private var timer: Timer?
    private var tapInstalled = false

    override init() {
        super.init()
        engine.attach(originalPlayer)
        engine.attach(processedPlayer)
        engine.attach(meterMixer)
        engine.connect(meterMixer, to: engine.mainMixerNode, format: nil)
    }

    deinit {
        timer?.invalidate()
        if tapInstalled {
            meterMixer.removeTap(onBus: 0)
        }
        engine.stop()
    }

    // MARK: - Loading

    /// Loads two same-format preview clips (original WAV and processed WAV)
    /// and rewires the engine graph for their sample rate.
    func load(originalURL: URL, processedURL: URL) throws {
        stopTimer()
        originalPlayer.stop()
        processedPlayer.stop()
        engine.stop()
        originalFile = try AVAudioFile(forReading: originalURL)
        processedFile = try AVAudioFile(forReading: processedURL)
        guard let originalFile, let processedFile else {
            throw AudioIOError.readerUnavailable("Preview files could not be opened")
        }
        let format = originalFile.processingFormat
        sampleRate = format.sampleRate
        duration = Double(min(originalFile.length, processedFile.length)) / sampleRate
        currentTime = 0
        startFrame = 0
        errorMessage = nil

        engine.disconnectNodeOutput(originalPlayer)
        engine.disconnectNodeOutput(processedPlayer)
        engine.connect(originalPlayer, to: meterMixer, format: format)
        engine.connect(processedPlayer, to: meterMixer, format: format)

        if !tapInstalled {
            // `nil` lets the mixer choose its current output format, so the tap
            // stays valid when a later preview is loaded at a different sample rate.
            meterMixer.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in
                self?.handleTap(buffer: buffer)
            }
            tapInstalled = true
        }

        configureSession()
        engine.prepare()
        do {
            try engine.start()
        } catch {
            throw AudioIOError.readerUnavailable("Audio engine failed to start: \(error.localizedDescription)")
        }
        isReady = true
        activePlayer = nil
        liveSpectrum = .silent
    }

    func unload() {
        stopTimer()
        isPlaying = false
        originalPlayer.stop()
        processedPlayer.stop()
        engine.stop()
        originalFile = nil
        processedFile = nil
        activePlayer = nil
        isReady = false
        duration = 0
        currentTime = 0
        liveSpectrum = .silent
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            errorMessage = "Audio session: \(error.localizedDescription)"
        }
    }

    // MARK: - Transport

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        guard isReady, let file = currentFile else { return }
        if currentTime >= duration - 0.03 {
            currentTime = 0
            startFrame = 0
        }
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                errorMessage = "Playback failed: \(error.localizedDescription)"
                return
            }
        }
        activePlayer?.stop()
        let player = isProcessed ? processedPlayer : originalPlayer
        let frame = AVAudioFramePosition(min(max(currentTime * sampleRate, 0), Double(max(file.length - 1, 0))))
        let remaining = AVAudioFrameCount(max(file.length - frame, 0))
        guard remaining > 0 else { return }
        activePlayer = player
        startFrame = frame
        player.scheduleSegment(file, startingFrame: frame, frameCount: remaining, at: nil)
        player.play()
        isPlaying = true
        startTimer()
    }

    func pause() {
        guard isPlaying else { return }
        currentTime = computedCurrentTime()
        activePlayer?.pause()
        isPlaying = false
        stopTimer()
    }

    func stop() {
        activePlayer?.stop()
        isPlaying = false
        currentTime = 0
        startFrame = 0
        liveSpectrum = .silent
        stopTimer()
    }

    func seek(toFraction fraction: Double) {
        guard isReady, duration > 0 else { return }
        let clamped = fraction.clamped(to: 0 ... 1)
        let targetTime = clamped * duration
        let wasPlaying = isPlaying
        activePlayer?.stop()
        currentTime = targetTime
        startFrame = AVAudioFramePosition(targetTime * sampleRate)
        if wasPlaying {
            isPlaying = false
            play()
        }
    }

    /// Switches between original and processed clips at the exact same frame.
    func setMode(processed: Bool) {
        guard isProcessed != processed else { return }
        let wasPlaying = isPlaying
        let frame = wasPlaying ? AVAudioFramePosition(computedCurrentTime() * sampleRate) : AVAudioFramePosition(currentTime * sampleRate)
        activePlayer?.stop()
        isProcessed = processed
        startFrame = frame
        currentTime = Double(frame) / sampleRate
        if wasPlaying {
            isPlaying = false
            play()
        }
    }

    private var currentFile: AVAudioFile? {
        isProcessed ? processedFile : originalFile
    }

    private func computedCurrentTime() -> Double {
        guard let player = activePlayer, let nodeTime = player.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = player.playerTime(forNodeTime: nodeTime) else {
            return currentTime
        }
        let elapsed = max(0, playerTime.sampleTime)
        return min(duration, Double(startFrame + elapsed) / sampleRate)
    }

    // MARK: - Timer

    private func startTimer() {
        stopTimer()
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard isPlaying else { return }
        let time = computedCurrentTime()
        currentTime = time
        if time >= duration - 0.04 {
            isPlaying = false
            currentTime = duration
            activePlayer?.stop()
            stopTimer()
        }
    }

    // MARK: - Live spectrum tap

    nonisolated private func handleTap(buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }
        // 2048-frame taps arrive roughly every 46 ms at 44.1 kHz, which
        // naturally limits spectrum work to about 20 fps.
        let channels = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        if channels == 1 {
            let c0 = data[0]
            for i in 0 ..< frames { mono[i] = c0[i] }
        } else {
            let c0 = data[0]
            let c1 = data[1]
            for i in 0 ..< frames { mono[i] = 0.5 * (c0[i] + c1[i]) }
        }
        let sr = buffer.format.sampleRate
        let snapshot = LiveSpectrum.snapshot(samples: mono, sampleRate: sr, barCount: 24)
        Task { @MainActor [weak self] in
            self?.liveSpectrum = snapshot
        }
    }
}