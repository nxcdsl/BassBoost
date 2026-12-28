import Foundation

/// Memoryless low-band waveshaping curves. Kept separate from dynamics so each
/// curve can be studied at the same input level in tests and in Excursion Lab.
public enum WaveformShaper {
    @inline(__always)
    public static func process(_ x: Double, mode: WaveformMode, drive: Double, mix: Double) -> Double {
        let input = x.isFinite ? x : 0
        let d = drive.clamped(to: 0 ... 1)
        let wet: Double
        switch mode {
        case .pure, .harmonicExcitation:
            return input
        case .softSaturation:
            let gain = 1 + 9 * d
            wet = tanh(gain * input) / tanh(gain)
        case .waveshaping:
            let gain = 1 + 4 * d
            let t = tanh(gain * input)
            wet = t + 0.45 * t * t
        case .controlledClipping:
            let gain = 1 + 3 * d
            let threshold = max(0.25, 0.90 - 0.45 * d)
            wet = (gain * input).clamped(to: -threshold ... threshold) / threshold
        }
        let m = mix.clamped(to: 0 ... 1)
        let y = input * (1 - m) + wet * m
        return y.isFinite ? y : 0
    }
}

/// Synthesises second and third harmonics from the already separated low band.
///
/// * 2f: `x^2`, followed by a DC blocker, doubled so a unit sine yields a unit
///   second-harmonic component before the amount control.
/// * 3f: Chebyshev polynomial `4x^3 - 3x` on a clamped copy of x. For a unit
///   sine this produces a pure third harmonic without a fundamental term.
public struct HarmonicExciter: Sendable {
    private var leftDC: DCBlocker
    private var rightDC: DCBlocker

    public init(sampleRate: Double) {
        leftDC = DCBlocker(sampleRate: sampleRate, cutoff: 10)
        rightDC = DCBlocker(sampleRate: sampleRate, cutoff: 10)
    }

    public mutating func reset() {
        leftDC.reset()
        rightDC.reset()
    }

    @inline(__always)
    private static func thirdHarmonic(_ x: Double) -> Double {
        let c = x.clamped(to: -1 ... 1)
        return 4 * c * c * c - 3 * c
    }

    public mutating func process(
        lowLeft: Double,
        lowRight: Double,
        parameters: DSPParameters
    ) -> (Double, Double) {
        let mix = parameters.harmonicMix.clamped(to: 0 ... 1)
        let a2 = parameters.harmonic2Amount.clamped(to: 0 ... 1)
        let a3 = parameters.harmonic3Amount.clamped(to: 0 ... 1)
        guard mix > 0, (a2 > 0 || a3 > 0) else { return (lowLeft, lowRight) }

        let l2 = leftDC.process(lowLeft.clamped(to: -2 ... 2) * lowLeft.clamped(to: -2 ... 2)) * 2
        let r2 = rightDC.process(lowRight.clamped(to: -2 ... 2) * lowRight.clamped(to: -2 ... 2)) * 2
        let l3 = Self.thirdHarmonic(lowLeft)
        let r3 = Self.thirdHarmonic(lowRight)

        let l = lowLeft + mix * 0.5 * (a2 * l2 + a3 * l3)
        let r = lowRight + mix * 0.5 * (a2 * r2 + a3 * r3)
        return (l.isFinite ? l : lowLeft, r.isFinite ? r : lowRight)
    }
}

public struct WaveformMetrics: Codable, Equatable, Sendable {
    public let rmsLinear: Double
    public let peakLinear: Double
    public let rmsDBFS: Double
    public let peakDBFS: Double
    public let crestFactorDB: Double
    public let thdPercent: Double
    public let harmonicMagnitudes: [Double]

    public init(rmsLinear: Double, peakLinear: Double, thdPercent: Double, harmonicMagnitudes: [Double]) {
        self.rmsLinear = rmsLinear
        self.peakLinear = peakLinear
        self.rmsDBFS = linearToDB(rmsLinear)
        self.peakDBFS = linearToDB(peakLinear)
        self.crestFactorDB = linearToDB(peakLinear / max(rmsLinear, 1e-12))
        self.thdPercent = thdPercent
        self.harmonicMagnitudes = harmonicMagnitudes
    }
}

public enum WaveformLab {
    /// Runs a steady-state sine through the waveform stage only (no filters,
    /// harmonics, dynamics or limiter) and measures the result over its second
    /// half, after the waveshaper has reached steady state.
    public static func analyze(
        frequency: Double,
        sampleRate: Double,
        mode: WaveformMode,
        drive: Double,
        mix: Double,
        amplitude: Double = 0.5,
        cycles: Int = 12
    ) -> WaveformMetrics {
        let total = max(Int(sampleRate / frequency * Double(cycles + 2)), 256)
        let warmup = max(Int(sampleRate / frequency * 2.0), 64)
        var samples = [Double](repeating: 0, count: total)
        for n in 0 ..< total {
            let x = amplitude * sin(2 * Double.pi * frequency * Double(n) / sampleRate)
            samples[n] = WaveformShaper.process(x, mode: mode, drive: drive, mix: mix)
        }
        let steady = Array(samples[warmup...])
        let (peak, rms) = SignalMath.peakAndRMS(steady)
        let harmonics = harmonicAmplitudes(
            samples: steady,
            sampleRate: sampleRate,
            fundamental: frequency,
            count: 6
        )
        let fundamental = max(harmonics.first ?? 0, 1e-12)
        let thd = sqrt(harmonics.dropFirst().reduce(0) { $0 + $1 * $1 }) / fundamental
        return WaveformMetrics(
            rmsLinear: rms,
            peakLinear: peak,
            thdPercent: thd * 100,
            harmonicMagnitudes: harmonics
        )
    }

    /// Least-squares single-bin DFT amplitude estimates at 1f...nf.
    public static func harmonicAmplitudes(
        samples: [Double],
        sampleRate: Double,
        fundamental: Double,
        count: Int
    ) -> [Double] {
        guard !samples.isEmpty else { return Array(repeating: 0, count: count) }
        var result: [Double] = []
        result.reserveCapacity(count)
        let n = Double(samples.count)
        for h in 1 ... count {
            let freq = fundamental * Double(h)
            var re = 0.0
            var im = 0.0
            for (index, value) in samples.enumerated() {
                let phase = 2 * Double.pi * freq * Double(index) / sampleRate
                re += value * cos(phase)
                im -= value * sin(phase)
            }
            let amplitude = 2 * sqrt(re * re + im * im) / n
            result.append(amplitude)
        }
        return result
    }
}

public enum SignalMath {
    public static func peakAndRMS(_ samples: [Double]) -> (peak: Double, rms: Double) {
        guard !samples.isEmpty else { return (0, 0) }
        var peak = 0.0
        var sum = 0.0
        for s in samples where s.isFinite {
            peak = max(peak, abs(s))
            sum += s * s
        }
        return (peak, sqrt(sum / Double(samples.count)))
    }

    public static func peakAndRMS(_ samples: [Float]) -> (peak: Double, rms: Double) {
        guard !samples.isEmpty else { return (0, 0) }
        var peak: Float = 0
        var sum: Double = 0
        for s in samples where s.isFinite {
            peak = max(peak, abs(s))
            sum += Double(s) * Double(s)
        }
        return (Double(peak), sqrt(sum / Double(samples.count)))
    }

    public static func rmsDBFS(_ samples: [Float]) -> Double {
        linearToDB(peakAndRMS(samples).rms)
    }

    public static func peakDBFS(_ samples: [Float]) -> Double {
        linearToDB(peakAndRMS(samples).peak)
    }
}