import Foundation

public struct Complex: Equatable, Sendable {
    public var re: Double
    public var im: Double

    public init(re: Double = 0, im: Double = 0) {
        self.re = re
        self.im = im
    }

    public var magnitude: Double { sqrt(re * re + im * im) }
    public var magnitudeSquared: Double { re * re + im * im }
}

/// Pure Swift radix-2 Cooley-Tukey FFT. Keeping the implementation independent
/// from Accelerate makes the complete DSP core testable on Linux as well as iOS.
public final class FFT {
    public let size: Int
    private let log2Size: Int
    private let bitReversed: [Int]
    private let cosTable: [Double]
    private let sinTable: [Double]

    public init?(size: Int) {
        guard size >= 2, size & (size - 1) == 0 else { return nil }
        self.size = size
        log2Size = Int(log2(Double(size)).rounded())
        var reversed = [Int](repeating: 0, count: size)
        for i in 0 ..< size {
            var x = i
            var r = 0
            for _ in 0 ..< log2Size {
                r = (r << 1) | (x & 1)
                x >>= 1
            }
            reversed[i] = r
        }
        bitReversed = reversed
        var c = [Double](repeating: 0, count: size / 2)
        var s = [Double](repeating: 0, count: size / 2)
        for k in 0 ..< size / 2 {
            let angle = 2 * Double.pi * Double(k) / Double(size)
            c[k] = cos(angle)
            s[k] = sin(angle)
        }
        cosTable = c
        sinTable = s
    }

    /// In-place forward FFT. Both arrays must have exactly `size` elements.
    public func forward(real: inout [Double], imag: inout [Double]) {
        precondition(real.count == size && imag.count == size)
        for i in 0 ..< size {
            let j = bitReversed[i]
            if j > i {
                real.swapAt(i, j)
                imag.swapAt(i, j)
            }
        }
        var length = 2
        while length <= size {
            let half = length / 2
            let tableStep = size / length
            for start in stride(from: 0, to: size, by: length) {
                var tableIndex = 0
                for j in 0 ..< half {
                    let wr = cosTable[tableIndex]
                    let wi = -sinTable[tableIndex]
                    let even = start + j
                    let odd = even + half
                    let tr = real[odd] * wr - imag[odd] * wi
                    let ti = real[odd] * wi + imag[odd] * wr
                    let ur = real[even]
                    let ui = imag[even]
                    real[even] = ur + tr
                    imag[even] = ui + ti
                    real[odd] = ur - tr
                    imag[odd] = ui - ti
                    tableIndex += tableStep
                }
            }
            length <<= 1
        }
    }
}

public enum FFTUtility {
    public static func hannWindow(count: Int) -> [Double] {
        guard count > 1 else { return [1] }
        return (0 ..< count).map { n in
            0.5 * (1 - cos(2 * Double.pi * Double(n) / Double(count - 1)))
        }
    }

    /// Returns single-sided amplitude magnitudes for `samples` after applying a
    /// Hann window. `magnitudes[0]` is DC, `magnitudes[k]` corresponds to
    /// `k * sampleRate / fftSize`. Amplitudes are calibrated so a full-scale
    /// sine on a bin centre reads approximately 1.0.
    public static func magnitudeSpectrum(
        samples: [Double],
        fftSize: Int,
        windowed: Bool = true
    ) -> [Double] {
        guard let fft = FFT(size: fftSize) else { return [] }
        let window = windowed ? hannWindow(count: fftSize) : Array(repeating: 1.0, count: fftSize)
        let coherentGain = window.reduce(0, +)
        var real = [Double](repeating: 0, count: fftSize)
        var imag = [Double](repeating: 0, count: fftSize)
        let n = min(samples.count, fftSize)
        for i in 0 ..< n {
            let s = samples[i].isFinite ? samples[i] : 0
            real[i] = s * window[i]
        }
        fft.forward(real: &real, imag: &imag)
        let scale = 2.0 / max(coherentGain, 1e-12)
        let bins = fftSize / 2 + 1
        var magnitudes = [Double](repeating: 0, count: bins)
        magnitudes[0] = abs(real[0]) / max(coherentGain, 1e-12)
        for k in 1 ..< bins {
            magnitudes[k] = sqrt(real[k] * real[k] + imag[k] * imag[k]) * scale
        }
        return magnitudes
    }

    /// Power spectrum for averaging across windows. No amplitude calibration is
    /// applied; callers use Parseval-based calibration in `StreamingAnalyzer`.
    public static func powerSpectrum(samples: [Double], fftSize: Int) -> [Double] {
        guard let fft = FFT(size: fftSize) else { return [] }
        let window = hannWindow(count: fftSize)
        var real = [Double](repeating: 0, count: fftSize)
        var imag = [Double](repeating: 0, count: fftSize)
        let n = min(samples.count, fftSize)
        for i in 0 ..< n {
            let s = samples[i].isFinite ? samples[i] : 0
            real[i] = s * window[i]
        }
        fft.forward(real: &real, imag: &imag)
        let bins = fftSize / 2 + 1
        var power = [Double](repeating: 0, count: bins)
        for k in 0 ..< bins {
            let multiplier = (k == 0 || k == fftSize / 2) ? 1.0 : 2.0
            power[k] = real[k] * real[k] + imag[k] * imag[k]
            power[k] *= multiplier
        }
        return power
    }
}