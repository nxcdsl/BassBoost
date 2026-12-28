import Foundation

public struct SpectrumSnapshot: Equatable, Sendable {
    public var bars: [Float]
    public var peakFrequencyHz: Double
    public var rmsDBFS: Double
    public var isLive: Bool

    public init(bars: [Float], peakFrequencyHz: Double, rmsDBFS: Double, isLive: Bool) {
        self.bars = bars
        self.peakFrequencyHz = peakFrequencyHz
        self.rmsDBFS = rmsDBFS
        self.isLive = isLive
    }

    public static let silent = SpectrumSnapshot(bars: [], peakFrequencyHz: 0, rmsDBFS: -120, isLive: false)
}

/// Short-window spectrum used by the live meter and Excursion Lab. It only
/// transforms samples that were actually played or generated — never random or
/// synthetic animation values.
public enum LiveSpectrum {
    public static let defaultBarCount = 24
    public static let minFrequency = 20.0
    public static let maxFrequency = 180.0

    public static func snapshot(
        samples: [Float],
        sampleRate: Double,
        barCount: Int = defaultBarCount,
        floorDB: Double = -64
    ) -> SpectrumSnapshot {
        guard !samples.isEmpty, sampleRate >= 8000, barCount > 0 else { return .silent }
        let fftSize = 4096
        let window = FFTUtility.hannWindow(count: fftSize)
        let coherentGain = window.reduce(0, +)
        var padded = [Double](repeating: 0, count: fftSize)
        let start = max(0, samples.count - fftSize)
        let count = samples.count - start
        var rmsSum = 0.0
        for i in 0 ..< count {
            let v = samples[start + i].isFinite ? Double(samples[start + i]) : 0
            rmsSum += Double(samples[start + i]) * Double(samples[start + i])
            padded[i] = v * window[i]
        }
        let rms = sqrt(rmsSum / Double(max(samples.count, 1)))
        guard let fft = FFT(size: fftSize) else { return .silent }
        var real = padded
        var imag = [Double](repeating: 0, count: fftSize)
        fft.forward(real: &real, imag: &imag)
        let bins = fftSize / 2 + 1
        var amplitudes = [Double](repeating: 0, count: bins)
        for k in 1 ..< bins {
            amplitudes[k] = 2 * sqrt(real[k] * real[k] + imag[k] * imag[k]) / coherentGain
        }

        let logMin = log(minFrequency)
        let logMax = log(maxFrequency)
        var bars = [Float](repeating: 0, count: barCount)
        for i in 0 ..< barCount {
            let u = Double(i) / Double(max(barCount - 1, 1))
            let f = exp(logMin + u * (logMax - logMin))
            let centerBin = f * Double(fftSize) / sampleRate
            let bin = Int(centerBin.rounded()).clamped(to: 1 ... (bins - 1))
            // Smooth adjacent bins to avoid single-bin flicker.
            let lower = max(1, bin - 1)
            let upper = min(bins - 1, bin + 1)
            let amp = (amplitudes[lower] + amplitudes[bin] * 1.5 + amplitudes[upper]) / 3.5
            let db = linearToDB(amp, floorDB: floorDB)
            bars[i] = Float(((db - floorDB) / -floorDB).clamped(to: 0 ... 1))
        }

        let lowMinBin = max(1, Int(minFrequency * Double(fftSize) / sampleRate))
        let lowMaxBin = min(bins - 1, Int(200 * Double(fftSize) / sampleRate))
        var peakBin = lowMinBin
        var peakAmp = 0.0
        if lowMaxBin >= lowMinBin {
            for k in lowMinBin ... lowMaxBin where amplitudes[k] > peakAmp {
                peakAmp = amplitudes[k]
                peakBin = k
            }
        }
        let peakHz = Double(peakBin) * sampleRate / Double(fftSize)
        return SpectrumSnapshot(bars: bars, peakFrequencyHz: peakHz, rmsDBFS: linearToDB(rms), isLive: true)
    }

    /// Converts an analysed average power spectrum into the same bar layout.
    /// Used on the home screen before playback starts so the visual always
    /// reflects the loaded audio file.
    public static func averageSnapshot(
        metrics: AudioMetrics,
        barCount: Int = defaultBarCount,
        floorDB: Double = -64
    ) -> SpectrumSnapshot {
        let spectrum = metrics.averagePowerSpectrum
        guard spectrum.count > 4, metrics.spectrumSampleRate > 0 else { return .silent }
        let fftSize = (spectrum.count - 1) * 2
        let logMin = log(minFrequency)
        let logMax = log(maxFrequency)
        var bars = [Float](repeating: 0, count: barCount)
        for i in 0 ..< barCount {
            let u = Double(i) / Double(max(barCount - 1, 1))
            let f = exp(logMin + u * (logMax - logMin))
            let bin = (f * Double(fftSize) / metrics.spectrumSampleRate).rounded()
            let idx = Int(bin).clamped(to: 1 ... (spectrum.count - 1))
            let lo = max(1, idx - 1)
            let hi = min(spectrum.count - 1, idx + 1)
            let normalized = spectrum[lo ... hi].map { Double($0) }.max() ?? 0
            // Stored spectrum is peak-normalized linear magnitude sqrt(power).
            let db = linearToDB(normalized * 0.35, floorDB: floorDB)
            bars[i] = Float(((db - floorDB) / -floorDB).clamped(to: 0 ... 1))
        }
        return SpectrumSnapshot(
            bars: bars,
            peakFrequencyHz: metrics.fundamentalHz,
            rmsDBFS: metrics.rmsDBFS,
            isLive: false
        )
    }
}