import Foundation

public struct StereoPCM: Equatable, Sendable {
    public var left: [Float]
    public var right: [Float]

    public init(left: [Float], right: [Float]) {
        self.left = left
        self.right = right
    }

    public var frameCount: Int { min(left.count, right.count) }
    public var isEmpty: Bool { frameCount == 0 }
}

/// Stateful, block-oriented implementation of the complete Bass Boost chain.
/// One instance must be reused for every block of a file so filter, envelope,
/// harmonic DC-blocker and limiter state stay continuous across block edges.
public final class OfflineRenderEngine {
    public let sampleRate: Double
    public let parameters: DSPParameters
    public let blockSize: Int

    private let preGain: Double
    private let postGain: Double
    private let softClipper: SoftClipper

    private var hpLeft: Biquad
    private var hpRight: Biquad
    private var hp2Left: Biquad
    private var hp2Right: Biquad
    private var shelfLeft: Biquad
    private var shelfRight: Biquad
    private var bellLeft: Biquad
    private var bellRight: Biquad
    private var bell2Left: Biquad
    private var bell2Right: Biquad

    private var crossoverLeft: LinkwitzRileyCrossover
    private var crossoverRight: LinkwitzRileyCrossover

    private var waveformDCLeft: DCBlocker
    private var waveformDCRight: DCBlocker
    private var harmonicExciter: HarmonicExciter
    private var lowBandCompressor: StereoCompressor
    private var transientProcessor: LowBandTransientProcessor
    private var fullBandCompressor: StereoCompressor
    private var limiter: TruePeakLimiter

    public init(sampleRate: Double, parameters: DSPParameters, blockSize: Int = 4096) {
        let p = parameters.sanitized
        let sr = max(sampleRate, 8000)
        self.sampleRate = sr
        self.parameters = p
        self.blockSize = max(blockSize, 64)

        preGain = dbToLinear(p.inputGainDB)
        postGain = dbToLinear(p.outputGainDB)
        softClipper = SoftClipper(parameters: p)

        hpLeft = p.highPassEnabled ? Biquad.highPass(frequency: p.highPassFrequency, sampleRate: sr, q: p.highPassQ) : .passthrough
        hpRight = hpLeft
        // Second HPF stage gives a 24 dB/oct subsonic guard (LR4-style) so
        // content below the cutoff is not driven into the woofer.
        hp2Left = hpLeft
        hp2Right = hpLeft
        shelfLeft = p.lowShelfEnabled ? Biquad.lowShelf(frequency: p.lowShelfFrequency, sampleRate: sr, gainDB: p.lowShelfGainDB, slope: p.lowShelfSlope) : .passthrough
        shelfRight = shelfLeft
        bellLeft = p.bellEnabled ? Biquad.peaking(frequency: p.bellFrequency, sampleRate: sr, gainDB: p.bellGainDB, q: p.bellQ) : .passthrough
        bellRight = bellLeft
        bell2Left = p.bell2Enabled ? Biquad.peaking(frequency: p.bell2Frequency, sampleRate: sr, gainDB: p.bell2GainDB, q: p.bell2Q) : .passthrough
        bell2Right = bell2Left

        crossoverLeft = LinkwitzRileyCrossover(frequency: p.lowCrossoverFrequency, sampleRate: sr)
        crossoverRight = LinkwitzRileyCrossover(frequency: p.lowCrossoverFrequency, sampleRate: sr)

        waveformDCLeft = DCBlocker(sampleRate: sr, cutoff: 12)
        waveformDCRight = DCBlocker(sampleRate: sr, cutoff: 12)
        harmonicExciter = HarmonicExciter(sampleRate: sr)
        lowBandCompressor = StereoCompressor(parameters: p.lowBandCompressor, sampleRate: sr)
        transientProcessor = LowBandTransientProcessor(sampleRate: sr)
        fullBandCompressor = StereoCompressor(parameters: p.compressor, sampleRate: sr)
        limiter = TruePeakLimiter(parameters: p.limiter, sampleRate: sr)
    }

    public func reset() {
        hpLeft.reset(); hpRight.reset()
        hp2Left.reset(); hp2Right.reset()
        shelfLeft.reset(); shelfRight.reset()
        bellLeft.reset(); bellRight.reset()
        bell2Left.reset(); bell2Right.reset()
        crossoverLeft.reset(); crossoverRight.reset()
        waveformDCLeft.reset(); waveformDCRight.reset()
        harmonicExciter.reset()
        lowBandCompressor.reset()
        transientProcessor.reset()
        fullBandCompressor.reset()
        limiter.reset()
    }

    public var maxCompressorGainReductionDB: Double {
        max(fullBandCompressor.maxGainReductionDB, lowBandCompressor.maxGainReductionDB)
    }

    public var maxLimiterGainReductionDB: Double {
        limiter.maxGainReductionDB
    }

    /// Processes one stereo block. Both channels must contain the same number
    /// of frames. Output frame count always equals the input frame count.
    public func process(left: [Float], right: [Float]) -> StereoPCM {
        let count = min(left.count, right.count)
        guard count > 0 else { return StereoPCM(left: [], right: []) }
        var outL = [Float](repeating: 0, count: count)
        var outR = [Float](repeating: 0, count: count)
        let p = parameters
        let waveformActive = p.waveformMode != .pure && p.waveformMode != .harmonicExcitation && p.waveformMix > 0
        let harmonicsActive = p.harmonicMix > 0 && (p.harmonic2Amount > 0 || p.harmonic3Amount > 0)
        let lowCompActive = p.multibandEnabled && p.lowBandCompressor.enabled
        let transientActive = abs(p.transientAmount) > 0.0001

        for i in 0 ..< count {
            let rawL = Double(left[i])
            let rawR = Double(right[i])
            var l = (rawL.isFinite ? rawL : 0) * preGain
            var r = (rawR.isFinite ? rawR : 0) * preGain
            l = l.clamped(to: -16 ... 16)
            r = r.clamped(to: -16 ... 16)

            // Pre-crossover EQ.
            if p.highPassEnabled {
                l = hp2Left.process(hpLeft.process(l))
                r = hp2Right.process(hpRight.process(r))
            }
            if p.lowShelfEnabled {
                l = shelfLeft.process(l)
                r = shelfRight.process(r)
            }
            if p.bellEnabled {
                l = bellLeft.process(l)
                r = bellRight.process(r)
            }
            if p.bell2Enabled {
                l = bell2Left.process(l)
                r = bell2Right.process(r)
            }

            // Frequency separation.
            let splitL = crossoverLeft.process(l)
            let splitR = crossoverRight.process(r)
            var lowL = splitL.low
            var lowR = splitR.low

            // Low-band waveform processing.
            if waveformActive {
                lowL = WaveformShaper.process(lowL, mode: p.waveformMode, drive: p.waveformDrive, mix: p.waveformMix)
                lowR = WaveformShaper.process(lowR, mode: p.waveformMode, drive: p.waveformDrive, mix: p.waveformMix)
                if p.waveformMode == .waveshaping {
                    lowL = waveformDCLeft.process(lowL)
                    lowR = waveformDCRight.process(lowR)
                }
            }

            // Harmonic synthesis from the (possibly shaped) low band.
            if harmonicsActive {
                let withHarmonics = harmonicExciter.process(lowLeft: lowL, lowRight: lowR, parameters: p)
                lowL = withHarmonics.0
                lowR = withHarmonics.1
            }

            // Low-band transient shaping.
            if transientActive {
                let shaped = transientProcessor.process(left: lowL, right: lowR, amount: p.transientAmount)
                lowL = shaped.0
                lowR = shaped.1
            }

            // Low-band compressor.
            if lowCompActive {
                let compressed = lowBandCompressor.process(left: lowL, right: lowR)
                lowL = compressed.0
                lowR = compressed.1
            }

            // Recombine the low and high bands.
            l = splitL.high + lowL
            r = splitR.high + lowR

            // Full-band dynamics.
            if p.compressor.enabled {
                let compressed = fullBandCompressor.process(left: l, right: r)
                l = compressed.0
                r = compressed.1
            }

            // Soft clipper.
            if p.softClipEnabled {
                l = softClipper.process(l, enabled: true)
                r = softClipper.process(r, enabled: true)
            }

            // Output gain and true-peak limiter.
            l = (l * postGain).clamped(to: -8 ... 8)
            r = (r * postGain).clamped(to: -8 ... 8)
            let limited = limiter.process(left: l, right: r, enabled: p.limiter.enabled)
            l = limited.0
            r = limited.1

            outL[i] = Float(l.isFinite ? l : 0)
            outR[i] = Float(r.isFinite ? r : 0)
        }
        return StereoPCM(left: outL, right: outR)
    }

    /// Convenience helper for whole-signal rendering in tests and short
    /// Excursion Lab signals. It still uses the same block-streaming engine.
    public static func render(
        left: [Float],
        right: [Float],
        sampleRate: Double,
        parameters: DSPParameters,
        blockSize: Int = 4096
    ) -> StereoPCM {
        let engine = OfflineRenderEngine(sampleRate: sampleRate, parameters: parameters, blockSize: blockSize)
        let count = min(left.count, right.count)
        var outL: [Float] = []
        var outR: [Float] = []
        outL.reserveCapacity(count)
        outR.reserveCapacity(count)
        var offset = 0
        while offset < count {
            let end = min(offset + blockSize, count)
            let block = engine.process(left: Array(left[offset ..< end]), right: Array(right[offset ..< end]))
            outL.append(contentsOf: block.left)
            outR.append(contentsOf: block.right)
            offset = end
        }
        return StereoPCM(left: outL, right: outR)
    }
}