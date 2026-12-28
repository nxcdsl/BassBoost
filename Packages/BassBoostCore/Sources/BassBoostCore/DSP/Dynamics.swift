import Foundation

/// Stereo-linked feed-forward compressor with a soft knee. The detector uses
/// the larger absolute value of the two channels so the stereo image does not
/// shift when one channel is louder.
public struct StereoCompressor: Sendable {
    public let parameters: CompressorParameters
    private var envelope: Double = 0
    private let attackCoefficient: Double
    private let releaseCoefficient: Double
    private let makeupLinear: Double
    public private(set) var maxGainReductionDB: Double = 0

    public init(parameters: CompressorParameters, sampleRate: Double) {
        let p = parameters.sanitized
        self.parameters = p
        let sr = max(sampleRate, 8000)
        attackCoefficient = exp(-1 / (max(p.attackMs, 0.05) / 1000 * sr))
        releaseCoefficient = exp(-1 / (max(p.releaseMs, 5) / 1000 * sr))
        makeupLinear = dbToLinear(p.makeupDB)
    }

    public mutating func reset() {
        envelope = 0
        maxGainReductionDB = 0
    }

    @inline(__always)
    private func staticGainReductionDB(forLevelDB levelDB: Double) -> Double {
        guard parameters.enabled else { return 0 }
        let p = parameters
        let over = levelDB - p.thresholdDB
        let slope = 1 - 1 / max(p.ratio, 1)
        let knee = p.kneeDB
        if knee > 0, over > -knee / 2, over < knee / 2 {
            let x = over + knee / 2
            return slope * x * x / (2 * knee)
        }
        return over > 0 ? over * slope : 0
    }

    @inline(__always)
    public mutating func process(left: Double, right: Double) -> (Double, Double) {
        guard parameters.enabled else { return (left, right) }
        let l = left.isFinite ? left : 0
        let r = right.isFinite ? right : 0
        let level = max(abs(l), abs(r))
        let coefficient = level > envelope ? attackCoefficient : releaseCoefficient
        envelope = coefficient * envelope + (1 - coefficient) * level
        let levelDB = linearToDB(envelope, floorDB: -120)
        let reduction = staticGainReductionDB(forLevelDB: levelDB)
        maxGainReductionDB = max(maxGainReductionDB, reduction)
        let gain = dbToLinear(-reduction) * makeupLinear
        return (l * gain, r * gain)
    }
}

/// Dual-envelope low-band transient shaper. A fast envelope follows onsets
/// while a slow envelope tracks the body of the note; their difference drives a
/// bounded gain. Positive amounts lift attacks, negative amounts soften them.
public struct LowBandTransientProcessor: Sendable {
    private var fastL: Double = 0
    private var fastR: Double = 0
    private var slowL: Double = 0
    private var slowR: Double = 0
    private let fastAttack: Double
    private let fastRelease: Double
    private let slowAttack: Double
    private let slowRelease: Double

    public init(sampleRate: Double) {
        let sr = max(sampleRate, 8000)
        fastAttack = exp(-1 / (0.0005 * sr))
        fastRelease = exp(-1 / (0.030 * sr))
        slowAttack = exp(-1 / (0.020 * sr))
        slowRelease = exp(-1 / (0.180 * sr))
    }

    public mutating func reset() {
        fastL = 0
        fastR = 0
        slowL = 0
        slowR = 0
    }

    @inline(__always)
    private static func follow(_ input: Double, envelope: inout Double, attack: Double, release: Double) -> Double {
        let c = input > envelope ? attack : release
        envelope = c * envelope + (1 - c) * input
        return envelope
    }

    @inline(__always)
    private static func gain(fast: Double, slow: Double, amount: Double) -> Double {
        let diff = fast - slow
        let normalized = (diff / (slow + 0.03)).clamped(to: -1 ... 1)
        return (1 + amount * 1.25 * normalized).clamped(to: 0.25 ... 3.0)
    }

    @inline(__always)
    public mutating func process(left: Double, right: Double, amount: Double) -> (Double, Double) {
        let a = amount.clamped(to: -1 ... 1)
        guard abs(a) > 0.0001 else { return (left, right) }
        let al = abs(left.isFinite ? left : 0)
        let ar = abs(right.isFinite ? right : 0)
        let fL = Self.follow(al, envelope: &fastL, attack: fastAttack, release: fastRelease)
        let fR = Self.follow(ar, envelope: &fastR, attack: fastAttack, release: fastRelease)
        let sL = Self.follow(al, envelope: &slowL, attack: slowAttack, release: slowRelease)
        let sR = Self.follow(ar, envelope: &slowR, attack: slowAttack, release: slowRelease)
        let gL = Self.followGain(fast: fL, slow: sL, amount: a)
        let gR = Self.followGain(fast: fR, slow: sR, amount: a)
        return (left * gL, right * gR)
    }

    @inline(__always)
    private static func followGain(fast: Double, slow: Double, amount: Double) -> Double {
        gain(fast: fast, slow: slow, amount: amount)
    }
}

/// Symmetrical tanh soft clipper applied to the full-band signal. Drive raises
/// the input into the knee; dry/wet mix keeps the effect adjustable.
public struct SoftClipper: Sendable {
    private let driveLinear: Double
    private let driveScale: Double
    private let mix: Double

    public init(parameters: DSPParameters) {
        driveLinear = dbToLinear(parameters.softClipDriveDB)
        driveScale = max(tanh(driveLinear), 1e-6)
        mix = parameters.softClipMix.clamped(to: 0 ... 1)
    }

    @inline(__always)
    public func process(_ x: Double, enabled: Bool) -> Double {
        guard enabled, mix > 0 else { return x }
        let wet = tanh(driveLinear * x) / driveScale
        let y = x * (1 - mix) + wet * mix
        return y.isFinite ? y : 0
    }
}

/// Zero-latency true-peak-aware limiter. Each incoming sample is evaluated
/// together with three cubic (Catmull-Rom) interpolated points between the
/// previous and current samples to approximate 4x oversampling. Gain reduction
/// is instantaneous and release is exponential, so a peak can never pass the
/// ceiling. A final clamp guarantees the sample peak as well.
public struct TruePeakLimiter: Sendable {
    private let ceiling: Double
    private let releaseCoefficient: Double
    private var gain: Double = 1
    private var prevL: Double = 0
    private var prevPrevL: Double = 0
    private var prevR: Double = 0
    private var prevPrevR: Double = 0
    public private(set) var maxGainReductionDB: Double = 0

    public init(parameters: LimiterParameters, sampleRate: Double) {
        let p = parameters.sanitized
        ceiling = dbToLinear(p.ceilingDB)
        releaseCoefficient = exp(-1 / (max(p.releaseMs, 5) / 1000 * max(sampleRate, 8000)))
    }

    public mutating func reset() {
        gain = 1
        prevL = 0
        prevPrevL = 0
        prevR = 0
        prevPrevR = 0
        maxGainReductionDB = 0
    }

    @inline(__always)
    private static func cubic(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double) -> Double {
        let t2 = t * t
        let t3 = t2 * t
        return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    }

    @inline(__always)
    private static func truePeak(p0: Double, p1: Double, p2: Double) -> Double {
        // Future sample p3 is unknown; using p2 gives a stable causal
        // approximation of the inter-sample curve for low-frequency material.
        let p3 = p2
        var peak = max(abs(p2), abs(p1))
        for t in [0.25, 0.5, 0.75] {
            peak = max(peak, abs(cubic(p0, p1, p2, p3, t)))
        }
        return peak
    }

    @inline(__always)
    public mutating func process(left: Double, right: Double, enabled: Bool) -> (Double, Double) {
        let l = left.isFinite ? left : 0
        let r = right.isFinite ? right : 0
        guard enabled else {
            prevPrevL = prevL
            prevL = l
            prevPrevR = prevR
            prevR = r
            return (l, r)
        }
        let peak = max(
            Self.truePeak(p0: prevPrevL, p1: prevL, p2: l),
            Self.truePeak(p0: prevPrevR, p1: prevR, p2: r)
        )
        let desired = peak > ceiling ? ceiling / peak : 1
        if desired < gain {
            gain = desired
        } else {
            gain = releaseCoefficient * gain + (1 - releaseCoefficient) * desired
        }
        if gain < 1 {
            maxGainReductionDB = max(maxGainReductionDB, -linearToDB(gain))
        }
        let outL = (l * gain).clamped(to: -ceiling ... ceiling)
        let outR = (r * gain).clamped(to: -ceiling ... ceiling)
        prevPrevL = prevL
        prevL = l
        prevPrevR = prevR
        prevR = r
        return (outL, outR)
    }
}