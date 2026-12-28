import Foundation

/// The waveshaping family applied to the separated low-frequency band.
public enum WaveformMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case pure
    case softSaturation
    case waveshaping
    case harmonicExcitation
    case controlledClipping

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pure: return "Pure Sine Path"
        case .softSaturation: return "Soft Saturation"
        case .waveshaping: return "Asymmetric Waveshaper"
        case .harmonicExcitation: return "Harmonic Excitation"
        case .controlledClipping: return "Controlled Clipping"
        }
    }

    public var shortTitle: String {
        switch self {
        case .pure: return "Pure"
        case .softSaturation: return "Saturate"
        case .waveshaping: return "Shape"
        case .harmonicExcitation: return "Harmonics"
        case .controlledClipping: return "Clip"
        }
    }

    public var detail: String {
        switch self {
        case .pure:
            return "No nonlinear stage. The low band keeps its original waveform."
        case .softSaturation:
            return "Normalised tanh curve. Rounds peaks and raises low-band RMS while generating odd harmonics."
        case .waveshaping:
            return "Asymmetric tanh + squared-term curve. Adds both even and odd harmonics and a DC blocker removes offset."
        case .harmonicExcitation:
            return "Bypasses waveshaping and synthesises 2nd/3rd harmonics from the low band with DC removal."
        case .controlledClipping:
            return "Bounded hard-clip transfer curve with adjustable drive and dry/wet mix."
        }
    }
}

public struct CompressorParameters: Codable, Equatable, Sendable {
    public var enabled: Bool
    /// dBFS
    public var thresholdDB: Double
    public var ratio: Double
    public var attackMs: Double
    public var releaseMs: Double
    public var kneeDB: Double
    public var makeupDB: Double

    public init(
        enabled: Bool = false,
        thresholdDB: Double = -18,
        ratio: Double = 2,
        attackMs: Double = 15,
        releaseMs: Double = 150,
        kneeDB: Double = 6,
        makeupDB: Double = 0
    ) {
        self.enabled = enabled
        self.thresholdDB = thresholdDB
        self.ratio = ratio
        self.attackMs = attackMs
        self.releaseMs = releaseMs
        self.kneeDB = kneeDB
        self.makeupDB = makeupDB
    }

    public var sanitized: CompressorParameters {
        var c = self
        c.thresholdDB = c.thresholdDB.clamped(to: -48 ... 0)
        c.ratio = c.ratio.clamped(to: 1 ... 20)
        c.attackMs = c.attackMs.clamped(to: 0.1 ... 250)
        c.releaseMs = c.releaseMs.clamped(to: 10 ... 2000)
        c.kneeDB = c.kneeDB.clamped(to: 0 ... 24)
        c.makeupDB = c.makeupDB.clamped(to: -12 ... 18)
        return c
    }
}

public struct LimiterParameters: Codable, Equatable, Sendable {
    public var enabled: Bool
    /// dBFS. Never allowed above -0.1 dBFS by `sanitized`.
    public var ceilingDB: Double
    /// Release time of the gain envelope.
    public var releaseMs: Double

    public init(enabled: Bool = true, ceilingDB: Double = -1.0, releaseMs: Double = 90) {
        self.enabled = enabled
        self.ceilingDB = ceilingDB
        self.releaseMs = releaseMs
    }

    public var sanitized: LimiterParameters {
        var l = self
        l.ceilingDB = l.ceilingDB.clamped(to: -12 ... -0.1)
        l.releaseMs = l.releaseMs.clamped(to: 5 ... 1000)
        return l
    }
}

/// Complete, serialisable description of one offline render configuration.
///
/// Signal flow:
/// input gain -> subsonic HPF -> low shelf -> bell 1 -> bell 2 -> LR4 crossover
/// -> low-band waveform / harmonics / transient / multiband compressor
/// -> recombine -> full-band compressor -> soft clipper -> output gain -> true-peak limiter.
public struct DSPParameters: Codable, Equatable, Sendable {
    public var inputGainDB: Double
    public var outputGainDB: Double

    public var highPassEnabled: Bool
    public var highPassFrequency: Double
    public var highPassQ: Double

    public var lowShelfEnabled: Bool
    public var lowShelfFrequency: Double
    public var lowShelfGainDB: Double
    public var lowShelfSlope: Double

    public var bellEnabled: Bool
    public var bellFrequency: Double
    public var bellGainDB: Double
    public var bellQ: Double

    public var bell2Enabled: Bool
    public var bell2Frequency: Double
    public var bell2GainDB: Double
    public var bell2Q: Double

    /// LR4 crossover that separates the low band from the rest of the spectrum.
    public var lowCrossoverFrequency: Double

    public var waveformMode: WaveformMode
    /// 0...1 nonlinear drive.
    public var waveformDrive: Double
    /// Dry/wet mix of the waveshaper only.
    public var waveformMix: Double

    /// 0...1 amount of synthesised second harmonic (2f).
    public var harmonic2Amount: Double
    /// 0...1 amount of synthesised third harmonic (3f).
    public var harmonic3Amount: Double
    /// 0...1 dry/wet mix of the harmonic exciter.
    public var harmonicMix: Double

    public var compressor: CompressorParameters
    public var multibandEnabled: Bool
    public var lowBandCompressor: CompressorParameters
    /// -1...1. Positive values emphasise low-band onsets, negative values soften them.
    public var transientAmount: Double

    public var softClipEnabled: Bool
    public var softClipDriveDB: Double
    public var softClipMix: Double

    public var limiter: LimiterParameters

    public init(
        inputGainDB: Double = 0,
        outputGainDB: Double = 0,
        highPassEnabled: Bool = true,
        highPassFrequency: Double = 28,
        highPassQ: Double = 0.707,
        lowShelfEnabled: Bool = true,
        lowShelfFrequency: Double = 85,
        lowShelfGainDB: Double = 0,
        lowShelfSlope: Double = 0.7,
        bellEnabled: Bool = true,
        bellFrequency: Double = 45,
        bellGainDB: Double = 0,
        bellQ: Double = 1.1,
        bell2Enabled: Bool = false,
        bell2Frequency: Double = 220,
        bell2GainDB: Double = 0,
        bell2Q: Double = 0.9,
        lowCrossoverFrequency: Double = 140,
        waveformMode: WaveformMode = .pure,
        waveformDrive: Double = 0.3,
        waveformMix: Double = 0.3,
        harmonic2Amount: Double = 0,
        harmonic3Amount: Double = 0,
        harmonicMix: Double = 0.6,
        compressor: CompressorParameters = CompressorParameters(),
        multibandEnabled: Bool = false,
        lowBandCompressor: CompressorParameters = CompressorParameters(
            enabled: false, thresholdDB: -24, ratio: 3, attackMs: 10, releaseMs: 140, kneeDB: 6, makeupDB: 0
        ),
        transientAmount: Double = 0,
        softClipEnabled: Bool = false,
        softClipDriveDB: Double = 2,
        softClipMix: Double = 0.3,
        limiter: LimiterParameters = LimiterParameters()
    ) {
        self.inputGainDB = inputGainDB
        self.outputGainDB = outputGainDB
        self.highPassEnabled = highPassEnabled
        self.highPassFrequency = highPassFrequency
        self.highPassQ = highPassQ
        self.lowShelfEnabled = lowShelfEnabled
        self.lowShelfFrequency = lowShelfFrequency
        self.lowShelfGainDB = lowShelfGainDB
        self.lowShelfSlope = lowShelfSlope
        self.bellEnabled = bellEnabled
        self.bellFrequency = bellFrequency
        self.bellGainDB = bellGainDB
        self.bellQ = bellQ
        self.bell2Enabled = bell2Enabled
        self.bell2Frequency = bell2Frequency
        self.bell2GainDB = bell2GainDB
        self.bell2Q = bell2Q
        self.lowCrossoverFrequency = lowCrossoverFrequency
        self.waveformMode = waveformMode
        self.waveformDrive = waveformDrive
        self.waveformMix = waveformMix
        self.harmonic2Amount = harmonic2Amount
        self.harmonic3Amount = harmonic3Amount
        self.harmonicMix = harmonicMix
        self.compressor = compressor
        self.multibandEnabled = multibandEnabled
        self.lowBandCompressor = lowBandCompressor
        self.transientAmount = transientAmount
        self.softClipEnabled = softClipEnabled
        self.softClipDriveDB = softClipDriveDB
        self.softClipMix = softClipMix
        self.limiter = limiter
    }

    /// A true bypass configuration. The limiter stays in the chain only as a
    /// safety ceiling; with a -1 dBFS ceiling a full-scale input is not altered.
    public static let bypass = DSPParameters(
        inputGainDB: 0,
        outputGainDB: 0,
        highPassEnabled: false,
        highPassFrequency: 28,
        highPassQ: 0.707,
        lowShelfEnabled: false,
        lowShelfFrequency: 85,
        lowShelfGainDB: 0,
        lowShelfSlope: 0.7,
        bellEnabled: false,
        bellFrequency: 45,
        bellGainDB: 0,
        bellQ: 1.1,
        bell2Enabled: false,
        bell2Frequency: 220,
        bell2GainDB: 0,
        bell2Q: 0.9,
        lowCrossoverFrequency: 140,
        waveformMode: .pure,
        waveformDrive: 0,
        waveformMix: 0,
        harmonic2Amount: 0,
        harmonic3Amount: 0,
        harmonicMix: 0,
        compressor: CompressorParameters(enabled: false),
        multibandEnabled: false,
        lowBandCompressor: CompressorParameters(enabled: false),
        transientAmount: 0,
        softClipEnabled: false,
        softClipDriveDB: 0,
        softClipMix: 0,
        limiter: LimiterParameters(enabled: true, ceilingDB: -1.0, releaseMs: 90)
    )

    /// Clamps every parameter into a numerically safe range. Unknown or
    /// non-finite values are replaced with safe defaults.
    public var sanitized: DSPParameters {
        var p = self
        p.inputGainDB = p.inputGainDB.finiteOr(0).clamped(to: -24 ... 24)
        p.outputGainDB = p.outputGainDB.finiteOr(0).clamped(to: -24 ... 24)
        p.highPassFrequency = p.highPassFrequency.finiteOr(28).clamped(to: 16 ... 120)
        p.highPassQ = p.highPassQ.finiteOr(0.707).clamped(to: 0.3 ... 2.5)
        p.lowShelfFrequency = p.lowShelfFrequency.finiteOr(85).clamped(to: 25 ... 300)
        p.lowShelfGainDB = p.lowShelfGainDB.finiteOr(0).clamped(to: -18 ... 18)
        p.lowShelfSlope = p.lowShelfSlope.finiteOr(0.7).clamped(to: 0.3 ... 1.2)
        p.bellFrequency = p.bellFrequency.finiteOr(45).clamped(to: 25 ... 180)
        p.bellGainDB = p.bellGainDB.finiteOr(0).clamped(to: -18 ... 18)
        p.bellQ = p.bellQ.finiteOr(1.1).clamped(to: 0.3 ... 12)
        p.bell2Frequency = p.bell2Frequency.finiteOr(220).clamped(to: 80 ... 2000)
        p.bell2GainDB = p.bell2GainDB.finiteOr(0).clamped(to: -18 ... 18)
        p.bell2Q = p.bell2Q.finiteOr(0.9).clamped(to: 0.3 ... 12)
        p.lowCrossoverFrequency = p.lowCrossoverFrequency.finiteOr(140).clamped(to: 80 ... 300)
        p.waveformDrive = p.waveformDrive.finiteOr(0).clamped(to: 0 ... 1)
        p.waveformMix = p.waveformMix.finiteOr(0).clamped(to: 0 ... 1)
        p.harmonic2Amount = p.harmonic2Amount.finiteOr(0).clamped(to: 0 ... 1)
        p.harmonic3Amount = p.harmonic3Amount.finiteOr(0).clamped(to: 0 ... 1)
        p.harmonicMix = p.harmonicMix.finiteOr(0).clamped(to: 0 ... 1)
        p.compressor = p.compressor.sanitized
        p.lowBandCompressor = p.lowBandCompressor.sanitized
        p.transientAmount = p.transientAmount.finiteOr(0).clamped(to: -1 ... 1)
        p.softClipDriveDB = p.softClipDriveDB.finiteOr(0).clamped(to: 0 ... 6)
        p.softClipMix = p.softClipMix.finiteOr(0).clamped(to: 0 ... 1)
        p.limiter = p.limiter.sanitized
        return p
    }

    /// Linearly scales the processing amount toward bypass. Used by the
    /// single "Processing Intensity" control without mutating the preset.
    public func scaled(by factor: Double) -> DSPParameters {
        let f = factor.finiteOr(0).clamped(to: 0 ... 1)
        if f <= 0.0001 {
            var p = DSPParameters.bypass
            p.limiter = limiter.sanitized
            return p
        }
        var p = sanitized
        p.inputGainDB *= f
        p.outputGainDB *= f
        p.highPassEnabled = highPassEnabled && f > 0.001
        p.highPassFrequency = 20 + (p.highPassFrequency - 20) * f
        p.lowShelfEnabled = lowShelfEnabled && abs(p.lowShelfGainDB) > 0.01
        p.lowShelfGainDB *= f
        p.bellEnabled = bellEnabled && abs(p.bellGainDB) > 0.01
        p.bellGainDB *= f
        p.bell2Enabled = bell2Enabled && abs(p.bell2GainDB) > 0.01
        p.bell2GainDB *= f

        p.waveformDrive *= f
        p.waveformMix *= f
        p.harmonic2Amount *= f
        p.harmonic3Amount *= f
        p.harmonicMix *= f

        p.compressor.enabled = compressor.enabled
        p.compressor.thresholdDB = min(0, p.compressor.thresholdDB + (1 - f) * 30)
        p.compressor.ratio = 1 + (p.compressor.ratio - 1) * f
        p.compressor.makeupDB *= f
        p.multibandEnabled = multibandEnabled
        p.lowBandCompressor.enabled = lowBandCompressor.enabled
        p.lowBandCompressor.thresholdDB = min(0, p.lowBandCompressor.thresholdDB + (1 - f) * 30)
        p.lowBandCompressor.ratio = 1 + (p.lowBandCompressor.ratio - 1) * f
        p.lowBandCompressor.makeupDB *= f
        p.transientAmount *= f

        p.softClipEnabled = softClipEnabled && f > 0.001
        p.softClipDriveDB *= f
        p.softClipMix *= f

        // The limiter remains active at the preset's ceiling regardless of
        // intensity: lowering intensity must never remove peak protection.
        p.limiter = limiter.sanitized
        return p.sanitized
    }

    /// Compact values used by the preset manager's parameter bars.
    public var summaryBars: [Double] {
        [
            (lowShelfGainDB / 9).clamped(to: 0 ... 1),
            (bellGainDB / 9).clamped(to: 0 ... 1),
            (bellQ / 4).clamped(to: 0 ... 1),
            max(waveformMix, harmonicMix),
            ((compressor.ratio - 1) / 7).clamped(to: 0 ... 1),
            ((transientAmount + 1) / 2).clamped(to: 0 ... 1)
        ]
    }
}

public extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

public extension BinaryFloatingPoint {
    func finiteOr(_ fallback: Self) -> Self {
        isFinite ? self : fallback
    }
}

public func dbToLinear(_ db: Double) -> Double {
    pow(10.0, db / 20.0)
}

public func linearToDB(_ value: Double, floorDB: Double = -120) -> Double {
    guard value > 0, value.isFinite else { return floorDB }
    return max(floorDB, 20.0 * log10(value))
}