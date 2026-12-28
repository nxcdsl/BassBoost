import Foundation

public struct FrequencyBandDefinition: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let lowerHz: Double
    public let upperHz: Double
}

public enum FrequencyBandCatalog {
    public static let all: [FrequencyBandDefinition] = [
        FrequencyBandDefinition(id: "20-30", label: "20–30", lowerHz: 20, upperHz: 30),
        FrequencyBandDefinition(id: "30-40", label: "30–40", lowerHz: 30, upperHz: 40),
        FrequencyBandDefinition(id: "40-50", label: "40–50", lowerHz: 40, upperHz: 50),
        FrequencyBandDefinition(id: "50-65", label: "50–65", lowerHz: 50, upperHz: 65),
        FrequencyBandDefinition(id: "65-80", label: "65–80", lowerHz: 65, upperHz: 80),
        FrequencyBandDefinition(id: "80-150", label: "80–150", lowerHz: 80, upperHz: 150)
    ]
}

public struct BandEnergy: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let lowerHz: Double
    public let upperHz: Double
    /// Parseval-calibrated band RMS in dBFS from the average power spectrum.
    public let energyDBFS: Double
    /// Fraction of total 20 Hz–20 kHz power, 0...1.
    public let share: Double

    public init(id: String, label: String, lowerHz: Double, upperHz: Double, energyDBFS: Double, share: Double) {
        self.id = id
        self.label = label
        self.lowerHz = lowerHz
        self.upperHz = upperHz
        self.energyDBFS = energyDBFS
        self.share = share
    }
}

public struct HarmonicComponent: Codable, Equatable, Identifiable, Sendable {
    public let order: Int
    public let frequencyHz: Double
    public let levelDBFS: Double
    /// Level relative to the fundamental, dB (always <= 0 unless estimation noise).
    public let relativeDB: Double

    public var id: Int { order }
    public var label: String { order == 1 ? "f₀" : "H\(order)" }

    public init(order: Int, frequencyHz: Double, levelDBFS: Double, relativeDB: Double) {
        self.order = order
        self.frequencyHz = frequencyHz
        self.levelDBFS = levelDBFS
        self.relativeDB = relativeDB
    }
}

public struct AudioMetrics: Codable, Equatable, Sendable {
    public var sampleRate: Double
    public var channelCount: Int
    public var frameCount: Int
    public var durationSeconds: Double

    public var peakDBFS: Double
    public var rmsDBFS: Double
    public var crestFactorDB: Double
    /// Maximum of sample peak and a 4x cubic inter-sample peak estimate.
    public var truePeakEstimateDBFS: Double

    public var fundamentalHz: Double
    public var thdEstimatePercent: Double
    public var lowFrequencyShare: Double
    public var bandEnergies: [BandEnergy]
    public var harmonics: [HarmonicComponent]
    /// Average power spectrum, normalized so its sum is comparable across files.
    public var averagePowerSpectrum: [Float]
    public var spectrumSampleRate: Double

    public init(
        sampleRate: Double,
        channelCount: Int,
        frameCount: Int,
        peakDBFS: Double,
        rmsDBFS: Double,
        crestFactorDB: Double,
        truePeakEstimateDBFS: Double,
        fundamentalHz: Double,
        thdEstimatePercent: Double,
        lowFrequencyShare: Double,
        bandEnergies: [BandEnergy],
        harmonics: [HarmonicComponent],
        averagePowerSpectrum: [Float],
        spectrumSampleRate: Double
    ) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.frameCount = frameCount
        self.durationSeconds = sampleRate > 0 ? Double(frameCount) / sampleRate : 0
        self.peakDBFS = peakDBFS
        self.rmsDBFS = rmsDBFS
        self.crestFactorDB = crestFactorDB
        self.truePeakEstimateDBFS = truePeakEstimateDBFS
        self.fundamentalHz = fundamentalHz
        self.thdEstimatePercent = thdEstimatePercent
        self.lowFrequencyShare = lowFrequencyShare
        self.bandEnergies = bandEnergies
        self.harmonics = harmonics
        self.averagePowerSpectrum = averagePowerSpectrum
        self.spectrumSampleRate = spectrumSampleRate
    }

    public static let empty = AudioMetrics(
        sampleRate: 44100,
        channelCount: 2,
        frameCount: 0,
        peakDBFS: -120,
        rmsDBFS: -120,
        crestFactorDB: 0,
        truePeakEstimateDBFS: -120,
        fundamentalHz: 0,
        thdEstimatePercent: 0,
        lowFrequencyShare: 0,
        bandEnergies: FrequencyBandCatalog.all.map {
            BandEnergy(id: $0.id, label: $0.label, lowerHz: $0.lowerHz, upperHz: $0.upperHz, energyDBFS: -120, share: 0)
        },
        harmonics: (1 ... 6).map { HarmonicComponent(order: $0, frequencyHz: 0, levelDBFS: -120, relativeDB: -120) },
        averagePowerSpectrum: [],
        spectrumSampleRate: 44100
    )

    /// Energy of the six monitored bands (20–150 Hz) recombined, in dBFS.
    public var lowBandEnergyDBFS: Double {
        let power = bandEnergies.reduce(0.0) { $0 + pow(10, $1.energyDBFS / 10) }
        return linearToDB(sqrt(power))
    }
}

/// Streaming whole-file analyser. Time-domain peak/RMS are accumulated for
/// every frame; spectral metrics are averaged across up to ~240 evenly spaced
/// FFT windows so multi-minute files stay fast and memory bounded.
public final class StreamingAnalyzer {
    public let sampleRate: Double
    public let channelCount: Int
    public let totalFramesHint: Int
    public let fftSize: Int
    private let hopSize: Int
    private let fft: FFT?
    private let window: [Double]
    private let windowPower: Double
    private let windowEnergyNormalizer: Double
    private let binToHz: Double

    private var pending: [Double] = []
    private var averagePower: [Double]
    private var spectralWindowCount: Int = 0

    private var frameCount: Int = 0
    private var sumSquares: Double = 0
    private var samplePeak: Double = 0
    private var truePeak: Double = 0

    private var prevL: Double = 0
    private var prevPrevL: Double = 0
    private var prevR: Double = 0
    private var prevPrevR: Double = 0

    public init(sampleRate: Double, channelCount: Int = 2, totalFramesHint: Int) {
        let sr = max(sampleRate, 8000)
        self.sampleRate = sr
        self.channelCount = channelCount
        self.totalFramesHint = max(totalFramesHint, 0)
        let size = 8192
        fftSize = size
        fft = FFT(size: size)
        window = FFTUtility.hannWindow(count: size)
        windowPower = window.reduce(0) { $0 + $1 * $1 }
        windowEnergyNormalizer = Double(size) * windowPower
        hopSize = max(2048, max(totalFramesHint, 1) / 240)
        averagePower = [Double](repeating: 0, count: size / 2 + 1)
        binToHz = sr / Double(size)
        pending.reserveCapacity(size + hopSize)
    }

    public func append(left: [Float], right: [Float]) {
        let count = min(left.count, right.count)
        guard count > 0 else { return }
        let avg = 0.5
        // Compute inter-sample peak on both channels.
        for i in 0 ..< count {
            let l = Double(left[i].isFinite ? left[i] : 0)
            let r = Double(right[i].isFinite ? right[i] : 0)
            let absL = abs(l)
            let absR = abs(r)
            samplePeak = max(samplePeak, max(absL, absR))
            let lPeak = Self.interSamplePeak(p0: prevPrevL, p1: prevL, p2: l)
            let rPeak = Self.interSamplePeak(p0: prevPrevR, p1: prevR, p2: r)
            truePeak = max(truePeak, max(max(absL, absR), max(lPeak, rPeak)))
            prevPrevL = prevL
            prevL = l
            prevPrevR = prevR
            prevR = r
        }
        for i in 0 ..< count {
            let l = Double(left[i].isFinite ? left[i] : 0)
            let r = Double(right[i].isFinite ? right[i] : 0)
            sumSquares += l * l + r * r
            pending.append((l + r) * avg)
        }
        frameCount += count
        analyzePendingIfNeeded()
    }

    private func analyzePendingIfNeeded() {
        guard let fft = fft else { return }
        while pending.count >= fftSize {
            var x = [Double](repeating: 0, count: fftSize)
            for i in 0 ..< fftSize { x[i] = pending[i] * window[i] }
            var real = x
            var imag = [Double](repeating: 0, count: fftSize)
            fft.forward(real: &real, imag: &imag)
            for k in 0 ..< (fftSize / 2 + 1) {
                let multiplier = (k == 0 || k == fftSize / 2) ? 1.0 : 2.0
                averagePower[k] += (real[k] * real[k] + imag[k] * imag[k]) * multiplier
            }
            spectralWindowCount += 1
            // For non-overlapping analysis (hop >= fftSize), remove the hop;
            // for overlapping analysis, keep the trailing fftSize - hop samples.
            let drop = min(hopSize, pending.count)
            pending.removeFirst(drop)
        }
    }

    public func finalize() -> AudioMetrics {
        // Analyze a final zero-padded window if any samples remain.
        if pending.count >= 256, let fft = fft {
            var x = [Double](repeating: 0, count: fftSize)
            for i in 0 ..< min(pending.count, fftSize) { x[i] = pending[i] * window[i] }
            var real = x
            var imag = [Double](repeating: 0, count: fftSize)
            fft.forward(real: &real, imag: &imag)
            for k in 0 ..< (fftSize / 2 + 1) {
                let multiplier = (k == 0 || k == fftSize / 2) ? 1.0 : 2.0
                averagePower[k] += (real[k] * real[k] + imag[k] * imag[k]) * multiplier
            }
            spectralWindowCount += 1
        }

        let divisor = Double(max(spectralWindowCount, 1))
        let avgPower = averagePower.map { $0 / divisor }

        // Time-domain metrics.
        let totalSamples = max(frameCount * max(channelCount, 1), 1)
        let rms = sqrt(sumSquares / Double(totalSamples))
        let peakDB = linearToDB(samplePeak)
        let rmsDB = linearToDB(rms)
        let crest = linearToDB(samplePeak / max(rms, 1e-12))
        let truePeakDB = linearToDB(truePeak)

        // Spectral metrics.
        let nyquistBin = fftSize / 2
        let maxBandBin = min(nyquistBin, max(1, Int(20000 / max(binToHz, 1e-9))))
        let totalPower = avgPower[1 ... maxBandBin].reduce(0, +)
        let normalize: (Double) -> Double = { raw in
            let ms = raw / self.windowEnergyNormalizer
            return max(ms, 0)
        }

        var bands: [BandEnergy] = []
        var lowBandPower: Double = 0
        for def in FrequencyBandCatalog.all {
            let lo = max(0, Int((def.lowerHz / binToHz).rounded()))
            let hi = min(nyquistBin, Int((def.upperHz / binToHz).rounded()))
            guard hi >= lo else {
                bands.append(BandEnergy(id: def.id, label: def.label, lowerHz: def.lowerHz, upperHz: def.upperHz, energyDBFS: -120, share: 0))
                continue
            }
            let raw = avgPower[lo ... hi].reduce(0, +)
            let rmsBand = sqrt(normalize(raw))
            lowBandPower += raw
            let share = totalPower > 0 ? raw / totalPower : 0
            bands.append(
                BandEnergy(
                    id: def.id,
                    label: def.label,
                    lowerHz: def.lowerHz,
                    upperHz: def.upperHz,
                    energyDBFS: linearToDB(rmsBand),
                    share: share
                )
            )
        }

        // Fundamental: strongest spectral peak between 20 and 180 Hz, refined
        // with parabolic interpolation on magnitude.
        let fundamentalBinRange = max(1, Int(20 / binToHz)) ... min(nyquistBin - 1, max(2, Int(180 / binToHz)))
        var peakBin = fundamentalBinRange.lowerBound
        var peakPower = -1.0
        for k in fundamentalBinRange {
            if avgPower[k] > peakPower {
                peakPower = avgPower[k]
                peakBin = k
            }
        }
        let fundamentalHz = Self.refinedFrequency(
            bin: peakBin,
            power: avgPower,
            binToHz: binToHz
        )

        // Harmonics 1..6. Sum ±2 bins around each harmonic to capture the Hann
        // main lobe; amplitude is derived from the band's RMS contribution.
        var harmonics: [HarmonicComponent] = []
        var fundamentalAmp = 0.0
        for order in 1 ... 6 {
            let target = fundamentalHz * Double(order)
            let center = Int((target / binToHz).rounded())
            let lo = max(1, center - 2)
            let hi = min(nyquistBin, center + 2)
            var raw = 0.0
            if hi >= lo, target >= 20, target <= sampleRate * 0.48 {
                raw = avgPower[lo ... hi].reduce(0, +)
            }
            let rmsH = sqrt(normalize(raw))
            let amp = rmsH * sqrt(2)
            let levelDB = linearToDB(amp)
            if order == 1 { fundamentalAmp = amp }
            harmonics.append(
                HarmonicComponent(order: order, frequencyHz: target, levelDBFS: levelDB, relativeDB: -120)
            )
        }
        let f0 = max(fundamentalAmp, 1e-12)
        harmonics = harmonics.map { h in
            let amplitude = max(pow(10, h.levelDBFS / 20), 1e-12)
            let rel = 20 * log10(amplitude / f0)
            return HarmonicComponent(order: h.order, frequencyHz: h.frequencyHz, levelDBFS: h.levelDBFS, relativeDB: min(0, rel))
        }
        let harmonicEnergy = harmonics.dropFirst().reduce(0.0) { sum, h in
            sum + pow(pow(10, h.levelDBFS / 20), 2)
        }
        let thd = sqrt(harmonicEnergy) / f0 * 100
        let lowShare = totalPower > 0 ? lowBandPower / totalPower : 0

        // Normalize displayed spectrum to peak = 1 for compact storage.
        let spectrumMax = avgPower.max() ?? 0
        let displaySpectrum: [Float] = avgPower.map { Float(sqrt(max($0, 0) / max(spectrumMax, 1e-20))) }

        return AudioMetrics(
            sampleRate: sampleRate,
            channelCount: max(channelCount, 1),
            frameCount: frameCount,
            peakDBFS: peakDB,
            rmsDBFS: rmsDB,
            crestFactorDB: crest,
            truePeakEstimateDBFS: truePeakDB,
            fundamentalHz: fundamentalHz,
            thdEstimatePercent: min(thd, 999),
            lowFrequencyShare: lowShare,
            bandEnergies: bands,
            harmonics: harmonics,
            averagePowerSpectrum: displaySpectrum,
            spectrumSampleRate: sampleRate
        )
    }

    private static func refinedFrequency(bin: Int, power: [Double], binToHz: Double) -> Double {
        guard bin > 0, bin + 1 < power.count else { return Double(bin) * binToHz }
        let left = sqrt(max(power[bin - 1], 0))
        let center = sqrt(max(power[bin], 0))
        let right = sqrt(max(power[bin + 1], 0))
        let denominator = left - 2 * center + right
        var delta = 0.0
        if abs(denominator) > 1e-12 {
            delta = 0.5 * (left - right) / denominator
        }
        delta = delta.clamped(to: -0.5 ... 0.5)
        return (Double(bin) + delta) * binToHz
    }

    private static func interSamplePeak(p0: Double, p1: Double, p2: Double) -> Double {
        let p3 = p2
        var peak = max(abs(p1), abs(p2))
        for t in [0.25, 0.5, 0.75] {
            let t2 = t * t
            let t3 = t2 * t
            let y = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            peak = max(peak, abs(y))
        }
        return peak
    }
}

public enum AudioAnalysis {
    /// Whole-signal analysis for short test buffers. For files use
    /// `StreamingAnalyzer` with the decoded chunks.
    public static func analyze(
        left: [Float],
        right: [Float],
        sampleRate: Double,
        channelCount: Int = 2
    ) -> AudioMetrics {
        let analyzer = StreamingAnalyzer(sampleRate: sampleRate, channelCount: channelCount, totalFramesHint: min(left.count, right.count))
        analyzer.append(left: left, right: right)
        return analyzer.finalize()
    }
}