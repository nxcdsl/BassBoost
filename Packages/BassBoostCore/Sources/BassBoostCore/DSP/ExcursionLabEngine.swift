import Foundation

public struct LabSignalRequest: Codable, Equatable, Sendable {
    public var frequencyHz: Double
    public var waveform: TestWaveform
    public var amplitudeDBFS: Double
    public var durationSeconds: Double
    public var sampleRate: Double

    public init(
        frequencyHz: Double = 45,
        waveform: TestWaveform = .sine,
        amplitudeDBFS: Double = SignalGenerator.defaultAmplitudeDBFS,
        durationSeconds: Double = 3.0,
        sampleRate: Double = 44100
    ) {
        self.frequencyHz = frequencyHz
        self.waveform = waveform
        self.amplitudeDBFS = amplitudeDBFS
        self.durationSeconds = durationSeconds
        self.sampleRate = sampleRate
    }

    public var sanitized: LabSignalRequest {
        var r = self
        r.frequencyHz = r.frequencyHz.finiteOr(45).clamped(to: SignalGenerator.frequencyRange)
        r.amplitudeDBFS = r.amplitudeDBFS.finiteOr(-12).clamped(to: -36 ... SignalGenerator.maximumAmplitudeDBFS)
        r.durationSeconds = r.durationSeconds.finiteOr(3).clamped(to: 0.25 ... SignalGenerator.maximumDurationSeconds)
        r.sampleRate = r.sampleRate.finiteOr(44100).clamped(to: 8000 ... 192000)
        return r
    }
}

public struct LabSchemeMetrics: Codable, Equatable, Sendable {
    public let rmsDBFS: Double
    public let peakDBFS: Double
    public let truePeakEstimateDBFS: Double
    public let crestFactorDB: Double
    public let thdEstimatePercent: Double
    public let fundamentalHz: Double
    public let relativeDrivePercent: Double
    public let estimatedLowFrequencyEnergyDBFS: Double
    public let harmonics: [HarmonicComponent]
    public let bands: [BandEnergy]
    public let spectrumBars: [Float]

    public init(metrics: AudioMetrics, relativeDrivePercent: Double, estimatedLowFrequencyEnergyDBFS: Double) {
        rmsDBFS = metrics.rmsDBFS
        peakDBFS = metrics.peakDBFS
        truePeakEstimateDBFS = metrics.truePeakEstimateDBFS
        crestFactorDB = metrics.crestFactorDB
        thdEstimatePercent = metrics.thdEstimatePercent
        fundamentalHz = metrics.fundamentalHz
        self.relativeDrivePercent = relativeDrivePercent
        self.estimatedLowFrequencyEnergyDBFS = estimatedLowFrequencyEnergyDBFS
        harmonics = metrics.harmonics
        bands = metrics.bandEnergies
        spectrumBars = LiveSpectrum.averageSnapshot(metrics: metrics).bars
    }
}

public struct LabSchemeResult: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let metrics: LabSchemeMetrics
    public let audioLeft: [Float]
    public let audioRight: [Float]
    public let sampleRate: Double

    public init(id: String, name: String, detail: String, metrics: LabSchemeMetrics, audio: StereoPCM, sampleRate: Double) {
        self.id = id
        self.name = name
        self.detail = detail
        self.metrics = metrics
        self.audioLeft = audio.left
        self.audioRight = audio.right
        self.sampleRate = sampleRate
    }
}

/// Complete, serialisable record of one Excursion Lab run. Digital metrics and
/// mechanical displacement are deliberately kept separate: `measuredExcursionMM`
/// stays nil unless real external measurement data is supplied.
public struct LabComparisonResult: Codable, Equatable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let presetID: String
    public let presetName: String
    public let request: LabSignalRequest
    public let schemes: [LabSchemeResult]
    public let measuredExcursionMM: Double?
    public let measurementSource: String
    public let safetyNote: String
    public let metricNote: String

    public static let noMeasurementNote = "Measured Excursion: not available. No microphone, laser or vibration sensor data was supplied; all values describe the digital signal only."
}

public enum ExcursionLabEngine {
    public static let maxComparisonSignalSeconds = 6.0

    public static func compare(
        request rawRequest: LabSignalRequest,
        preset: BassPreset,
        intensity: Double,
        useRecommendedIntensity: Bool = true
    ) -> LabComparisonResult {
        var request = rawRequest.sanitized
        request.durationSeconds = min(request.durationSeconds, maxComparisonSignalSeconds)
        let signal = SignalGenerator.generate(
            frequency: request.frequencyHz,
            waveform: request.waveform,
            amplitudeDBFS: request.amplitudeDBFS,
            durationSeconds: request.durationSeconds,
            sampleRate: request.sampleRate
        )
        let full = useRecommendedIntensity
            ? preset.renderParameters(intensity: intensity)
            : preset.parameters.scaled(by: intensity)

        // Dry reference low-band energy.
        let dryLow = lowBandRMS(left: signal.left, right: signal.right, sampleRate: signal.sampleRate)

        var schemes: [LabSchemeResult] = []

        // 1. Dry.
        let dryAudio = StereoPCM(left: signal.left, right: signal.right)
        schemes.append(
            result(
                id: "dry",
                name: "Dry",
                detail: "Unprocessed generator output",
                audio: dryAudio,
                sampleRate: signal.sampleRate,
                dryLowRMS: dryLow
            )
        )

        // 2. EQ focus only.
        var eqParams = full
        eqParams.waveformMode = .pure
        eqParams.waveformMix = 0
        eqParams.harmonic2Amount = 0
        eqParams.harmonic3Amount = 0
        eqParams.harmonicMix = 0
        eqParams.compressor.enabled = false
        eqParams.multibandEnabled = false
        eqParams.lowBandCompressor.enabled = false
        eqParams.transientAmount = 0
        eqParams.softClipEnabled = false
        eqParams.softClipMix = 0
        eqParams.inputGainDB = 0
        eqParams.outputGainDB = 0
        let eqAudio = OfflineRenderEngine.render(
            left: signal.left, right: signal.right, sampleRate: signal.sampleRate, parameters: eqParams.scaledForFocus()
        )
        schemes.append(
            result(
                id: "eq",
                name: "EQ Focus",
                detail: "HPF + shelf + bell, no nonlinear or dynamic stages",
                audio: eqAudio,
                sampleRate: signal.sampleRate,
                dryLowRMS: dryLow
            )
        )

        // 3. Harmonic focus only.
        var harmonicParams = DSPParameters.bypass
        harmonicParams.limiter = full.limiter
        harmonicParams.lowCrossoverFrequency = full.lowCrossoverFrequency
        harmonicParams.highPassEnabled = true
        harmonicParams.highPassFrequency = full.highPassFrequency
        harmonicParams.highPassQ = full.highPassQ
        harmonicParams.waveformMode = .harmonicExcitation
        harmonicParams.harmonic2Amount = full.harmonic2Amount
        harmonicParams.harmonic3Amount = full.harmonic3Amount
        harmonicParams.harmonicMix = full.harmonicMix
        let harmonicAudio = OfflineRenderEngine.render(
            left: signal.left, right: signal.right, sampleRate: signal.sampleRate, parameters: harmonicParams
        )
        schemes.append(
            result(
                id: "harmonic",
                name: "Harmonic Focus",
                detail: "2f / 3f synthesis only, with subsonic guard",
                audio: harmonicAudio,
                sampleRate: signal.sampleRate,
                dryLowRMS: dryLow
            )
        )

        // 4. Dynamics focus only.
        var dynamicsParams = DSPParameters.bypass
        dynamicsParams.limiter = full.limiter
        dynamicsParams.lowCrossoverFrequency = full.lowCrossoverFrequency
        dynamicsParams.compressor = full.compressor
        dynamicsParams.multibandEnabled = full.multibandEnabled
        dynamicsParams.lowBandCompressor = full.lowBandCompressor
        dynamicsParams.transientAmount = full.transientAmount
        dynamicsParams.softClipEnabled = full.softClipEnabled
        dynamicsParams.softClipDriveDB = full.softClipDriveDB
        dynamicsParams.softClipMix = full.softClipMix
        let dynamicsAudio = OfflineRenderEngine.render(
            left: signal.left, right: signal.right, sampleRate: signal.sampleRate, parameters: dynamicsParams
        )
        schemes.append(
            result(
                id: "dynamics",
                name: "Dynamics Focus",
                detail: "Compressors, transient stage, soft clipper and limiter",
                audio: dynamicsAudio,
                sampleRate: signal.sampleRate,
                dryLowRMS: dryLow
            )
        )

        // 5. Full preset chain.
        let fullAudio = OfflineRenderEngine.render(
            left: signal.left, right: signal.right, sampleRate: signal.sampleRate, parameters: full
        )
        schemes.append(
            result(
                id: "full",
                name: "Full Chain",
                detail: "\(preset.name) at \(Int((intensity * 100).rounded()))% intensity",
                audio: fullAudio,
                sampleRate: signal.sampleRate,
                dryLowRMS: dryLow
            )
        )

        return LabComparisonResult(
            id: UUID(),
            createdAt: Date(),
            presetID: preset.id,
            presetName: preset.name,
            request: request,
            schemes: schemes,
            measuredExcursionMM: nil,
            measurementSource: "none",
            safetyNote: "Short, faded test signal limited to \(String(format: "%.0f", SignalGenerator.maximumAmplitudeDBFS)) dBFS peak and \(String(format: "%.0f", SignalGenerator.maximumDurationSeconds)) seconds. Digital drive is not cone displacement.",
            metricNote: "Relative Drive Level = processed 20–150 Hz RMS divided by the dry signal's low-band RMS. THD and harmonics are spectral estimates at the detected fundamental."
        )
    }

    private static func result(
        id: String,
        name: String,
        detail: String,
        audio: StereoPCM,
        sampleRate: Double,
        dryLowRMS: Double
    ) -> LabSchemeResult {
        let lowRMS = lowBandRMS(left: audio.left, right: audio.right, sampleRate: sampleRate)
        let metrics = AudioAnalysis.analyze(left: audio.left, right: audio.right, sampleRate: sampleRate)
        let relative = dryLowRMS > 1e-9 ? lowRMS / dryLowRMS * 100 : 0
        return LabSchemeResult(
            id: id,
            name: name,
            detail: detail,
            metrics: LabSchemeMetrics(
                metrics: metrics,
                relativeDrivePercent: relative,
                estimatedLowFrequencyEnergyDBFS: linearToDB(lowRMS)
            ),
            audio: audio,
            sampleRate: sampleRate
        )
    }

    /// Linkwitz-Riley 4th-order low-pass at 125 Hz, used only to compute the
    /// low-band RMS proxy shown as "Relative Drive Level".
    public static func lowBandRMS(left: [Float], right: [Float], sampleRate: Double) -> Double {
        let freq = 125.0
        let q = 0.7071067811865476
        var ll1 = Biquad.lowPass(frequency: freq, sampleRate: sampleRate, q: q)
        var ll2 = Biquad.lowPass(frequency: freq, sampleRate: sampleRate, q: q)
        var rr1 = Biquad.lowPass(frequency: freq, sampleRate: sampleRate, q: q)
        var rr2 = Biquad.lowPass(frequency: freq, sampleRate: sampleRate, q: q)
        let count = min(left.count, right.count)
        guard count > 0 else { return 0 }
        var sum = 0.0
        // Skip the first 50 ms while filters settle.
        let skip = min(Int(0.05 * sampleRate), count / 4)
        var used = 0
        for i in 0 ..< count {
            let l = ll2.process(ll1.process(Double(left[i])))
            let r = rr2.process(rr1.process(Double(right[i])))
            if i >= skip {
                sum += l * l + r * r
                used += 2
            }
        }
        return sqrt(sum / Double(max(used, 1)))
    }
}

private extension DSPParameters {
    /// Keeps EQ/drive settings while ensuring focus-only tests do not inherit
    /// zeroed intensity scaling from the surrounding preset.
    func scaledForFocus() -> DSPParameters {
        var p = self
        p.limiter.enabled = true
        return p.sanitized
    }
}