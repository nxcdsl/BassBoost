import Foundation

/// Direct-form-II-transposed biquad. All internal state is double precision so
/// long renders do not accumulate float rounding errors.
public struct Biquad: Sendable {
    public var b0: Double
    public var b1: Double
    public var b2: Double
    public var a1: Double
    public var a2: Double
    public var z1: Double = 0
    public var z2: Double = 0

    public init(b0: Double = 1, b1: Double = 0, b2: Double = 0, a1: Double = 0, a2: Double = 0) {
        self.b0 = b0
        self.b1 = b1
        self.b2 = b2
        self.a1 = a1
        self.a2 = a2
    }

    public static let passthrough = Biquad()

    public mutating func reset() {
        z1 = 0
        z2 = 0
    }

    @inline(__always)
    public mutating func process(_ x: Double) -> Double {
        let input = x.isFinite ? x : 0
        let y = b0 * input + z1
        z1 = b1 * input - a1 * y + z2
        z2 = b2 * input - a2 * y
        return y.isFinite ? y : 0
    }

    public mutating func process(_ samples: [Float]) -> [Float] {
        var out = [Float]()
        out.reserveCapacity(samples.count)
        for s in samples {
            out.append(Float(process(Double(s))))
        }
        return out
    }

    /// Processes a stereo pair in place using a separate state for each channel.
    public static func processStereo(
        left: inout Biquad,
        right: inout Biquad,
        _ l: Float,
        _ r: Float
    ) -> (Float, Float) {
        (Float(left.process(Double(l))), Float(right.process(Double(r))))
    }

    // MARK: - RBJ cookbook coefficients

    public static func lowPass(frequency: Double, sampleRate: Double, q: Double = 0.70710678) -> Biquad {
        let (w0, cosW, sinW) = normalized(frequency: frequency, sampleRate: sampleRate)
        let alpha = sinW / (2 * max(q, 0.01))
        let a0 = 1 + alpha
        return Biquad(
            b0: ((1 - cosW) / 2) / a0,
            b1: (1 - cosW) / a0,
            b2: ((1 - cosW) / 2) / a0,
            a1: (-2 * cosW) / a0,
            a2: (1 - alpha) / a0
        )
    }

    public static func highPass(frequency: Double, sampleRate: Double, q: Double = 0.70710678) -> Biquad {
        let (w0, cosW, sinW) = normalized(frequency: frequency, sampleRate: sampleRate)
        let alpha = sinW / (2 * max(q, 0.01))
        let a0 = 1 + alpha
        return Biquad(
            b0: ((1 + cosW) / 2) / a0,
            b1: (-(1 + cosW)) / a0,
            b2: ((1 + cosW) / 2) / a0,
            a1: (-2 * cosW) / a0,
            a2: (1 - alpha) / a0
        )
    }

    public static func peaking(frequency: Double, sampleRate: Double, gainDB: Double, q: Double) -> Biquad {
        let (w0, cosW, sinW) = normalized(frequency: frequency, sampleRate: sampleRate)
        let a = pow(10, gainDB / 40)
        let alpha = sinW / (2 * max(q, 0.01))
        let a0 = 1 + alpha / a
        return Biquad(
            b0: (1 + alpha * a) / a0,
            b1: (-2 * cosW) / a0,
            b2: (1 - alpha * a) / a0,
            a1: (-2 * cosW) / a0,
            a2: (1 - alpha / a) / a0
        )
    }

    public static func lowShelf(
        frequency: Double,
        sampleRate: Double,
        gainDB: Double,
        slope: Double
    ) -> Biquad {
        let (_, cosW, sinW) = normalized(frequency: frequency, sampleRate: sampleRate)
        let a = pow(10, gainDB / 40)
        let s = max(slope, 0.01)
        let alpha = sinW / 2 * sqrt((a + 1 / a) * (1 / s - 1) + 2)
        let sqrtA2Alpha = 2 * sqrt(a) * alpha
        let a0 = (a + 1) + (a - 1) * cosW + sqrtA2Alpha
        return Biquad(
            b0: (a * ((a + 1) - (a - 1) * cosW + sqrtA2Alpha)) / a0,
            b1: (2 * a * ((a - 1) - (a + 1) * cosW)) / a0,
            b2: (a * ((a + 1) - (a - 1) * cosW - sqrtA2Alpha)) / a0,
            a1: (-2 * ((a - 1) + (a + 1) * cosW)) / a0,
            a2: ((a + 1) + (a - 1) * cosW - sqrtA2Alpha) / a0
        )
    }

    public static func highShelf(
        frequency: Double,
        sampleRate: Double,
        gainDB: Double,
        slope: Double
    ) -> Biquad {
        let (_, cosW, sinW) = normalized(frequency: frequency, sampleRate: sampleRate)
        let a = pow(10, gainDB / 40)
        let s = max(slope, 0.01)
        let alpha = sinW / 2 * sqrt((a + 1 / a) * (1 / s - 1) + 2)
        let sqrtA2Alpha = 2 * sqrt(a) * alpha
        let a0 = (a + 1) - (a - 1) * cosW + sqrtA2Alpha
        return Biquad(
            b0: (a * ((a + 1) + (a - 1) * cosW + sqrtA2Alpha)) / a0,
            b1: (-2 * a * ((a - 1) + (a + 1) * cosW)) / a0,
            b2: (a * ((a + 1) + (a - 1) * cosW - sqrtA2Alpha)) / a0,
            a1: (2 * ((a - 1) - (a + 1) * cosW)) / a0,
            a2: ((a + 1) - (a - 1) * cosW - sqrtA2Alpha) / a0
        )
    }

    private static func normalized(
        frequency: Double,
        sampleRate: Double
    ) -> (w0: Double, cosW: Double, sinW: Double) {
        let sr = max(sampleRate, 8000)
        let f = frequency.clamped(to: 5 ... (sr * 0.45))
        let w0 = 2 * Double.pi * f / sr
        return (w0, cos(w0), sin(w0))
    }
}

/// First-order DC blocker used by the second-harmonic generator.
public struct DCBlocker: Sendable {
    private var lastInput: Double = 0
    private var lastOutput: Double = 0
    private let r: Double

    public init(sampleRate: Double, cutoff: Double = 10) {
        r = exp(-2 * Double.pi * cutoff / max(sampleRate, 8000))
    }

    public mutating func process(_ x: Double) -> Double {
        let input = x.isFinite ? x : 0
        let y = input - lastInput + r * lastOutput
        lastInput = input
        lastOutput = y.isFinite ? y : 0
        return lastOutput
    }

    public mutating func reset() {
        lastInput = 0
        lastOutput = 0
    }
}

/// Fourth-order Linkwitz-Riley crossover built from two cascaded Butterworth
/// biquads per path. With identical Q and matching paths the low + high sum has
/// unity magnitude response away from the band edges.
public struct LinkwitzRileyCrossover: Sendable {
    public var low1: Biquad
    public var low2: Biquad
    public var high1: Biquad
    public var high2: Biquad

    public init(frequency: Double, sampleRate: Double) {
        let q = 0.7071067811865476
        low1 = Biquad.lowPass(frequency: frequency, sampleRate: sampleRate, q: q)
        low2 = Biquad.lowPass(frequency: frequency, sampleRate: sampleRate, q: q)
        high1 = Biquad.highPass(frequency: frequency, sampleRate: sampleRate, q: q)
        high2 = Biquad.highPass(frequency: frequency, sampleRate: sampleRate, q: q)
    }

    @inline(__always)
    public mutating func process(_ x: Double) -> (low: Double, high: Double) {
        let l = low2.process(low1.process(x))
        let h = high2.process(high1.process(x))
        return (l, h)
    }

    public mutating func reset() {
        low1.reset()
        low2.reset()
        high1.reset()
        high2.reset()
    }
}