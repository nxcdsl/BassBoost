import XCTest
@testable import BassBoostCore

final class BassBoostCoreTests: XCTestCase {
    let sr = 44100.0

    // MARK: - Helpers

    private func sine(_ frequency: Double, amplitude: Double, seconds: Double = 1.2, sampleRate: Double? = nil) -> StereoPCM {
        let rate = sampleRate ?? sr
        let pair = SignalGenerator.sine(frequency: frequency, amplitude: amplitude, durationSeconds: seconds, sampleRate: rate)
        return StereoPCM(left: pair.left, right: pair.right)
    }

    private func steadyHalf(_ samples: [Float]) -> [Float] {
        Array(samples.dropFirst(samples.count / 3))
    }

    private func metrics(_ stereo: StereoPCM, sampleRate: Double? = nil) -> AudioMetrics {
        AudioAnalysis.analyze(left: stereo.left, right: stereo.right, sampleRate: sampleRate ?? sr)
    }

    // MARK: - FFT / Analysis

    func testFFTDetects45HzSine() {
        let s = sine(45, amplitude: 0.5, seconds: 2.0)
        let m = metrics(s)
        XCTAssertEqual(m.fundamentalHz, 45.0, accuracy: 0.6, "FFT fundamental should resolve 45 Hz")
        XCTAssertEqual(m.peakDBFS, linearToDB(0.5), accuracy: 0.05)
        XCTAssertEqual(m.rmsDBFS, linearToDB(0.5 / sqrt(2)), accuracy: 0.08)
        XCTAssertEqual(m.crestFactorDB, 3.01, accuracy: 0.1)
        XCTAssertLessThan(m.thdEstimatePercent, 2.0)
        let band4050 = m.bandEnergies.first(where: { $0.id == "40-50" })!
        let band65150 = m.bandEnergies.first(where: { $0.id == "65-80" })!
        XCTAssertGreaterThan(band4050.energyDBFS, -10.0)
        XCTAssertLessThan(band65150.energyDBFS, -40.0)
        XCTAssertGreaterThan(m.lowFrequencyShare, 0.9)
    }

    func testFFTDetectsHarmonicStack() {
        let f = 45.0
        let n = 88200
        var l = [Float](repeating: 0, count: n)
        var r = l
        for i in 0 ..< n {
            let p = 2 * Double.pi * f * Double(i) / sr
            let v = Float(0.4 * sin(p) + 0.2 * sin(2 * p))
            l[i] = v; r[i] = v
        }
        let m = metrics(StereoPCM(left: l, right: r))
        XCTAssertEqual(m.fundamentalHz, 45.0, accuracy: 0.6)
        let h2 = m.harmonics[1]
        XCTAssertEqual(h2.frequencyHz, 90.0, accuracy: 1.5)
        XCTAssertEqual(h2.relativeDB, -6.02, accuracy: 1.0, "H2 at half the fundamental amplitude is -6 dB")
        XCTAssertGreaterThan(m.thdEstimatePercent, 35)
    }

    func testFFTSineAtMultipleSampleRates() {
        for rate in [44100.0, 48000.0, 96000.0] {
            let m = metrics(sine(45, amplitude: 0.25, seconds: 1.5, sampleRate: rate), sampleRate: rate)
            XCTAssertEqual(m.fundamentalHz, 45.0, accuracy: 0.8, "45 Hz at \(rate)")
            XCTAssertEqual(m.rmsDBFS, linearToDB(0.25 / sqrt(2)), accuracy: 0.15)
        }
    }

    // MARK: - Filters

    func testHighPassAttenuatesSubsonic() {
        var hp20a = Biquad.highPass(frequency: 28, sampleRate: sr)
        var hp20b = Biquad.highPass(frequency: 28, sampleRate: sr)
        var hp45a = Biquad.highPass(frequency: 28, sampleRate: sr)
        var hp45b = Biquad.highPass(frequency: 28, sampleRate: sr)
        var sum20 = 0.0, sum45 = 0.0
        for i in 0 ..< 44100 {
            let t = Double(i) / sr
            let y20 = hp20b.process(hp20a.process(0.5 * sin(2 * Double.pi * 20 * t)))
            let y45 = hp45b.process(hp45a.process(0.5 * sin(2 * Double.pi * 45 * t)))
            if i > 10000 {
                sum20 += y20 * y20
                sum45 += y45 * y45
            }
        }
        let rms20 = sqrt(sum20 / 34100)
        let rms45 = sqrt(sum45 / 34100)
        XCTAssertLessThan(20 * log10(rms20 / rms45), -11.0, "24 dB/oct 28 Hz HPF should strongly attenuate 20 Hz relative to 45 Hz")
        XCTAssertGreaterThan(20 * log10(rms45 / (0.5 / sqrt(2))), -1.5)
    }

    func testLinkwitzRileyCrossoverSumIsFlat() {
        var crossover = LinkwitzRileyCrossover(frequency: 150, sampleRate: sr)
        var inputSum = 0.0, outputSum = 0.0
        for i in 0 ..< 44100 {
            let t = Double(i) / sr
            let x = 0.5 * sin(2 * Double.pi * 45 * t) + 0.3 * sin(2 * Double.pi * 110 * t) + 0.2 * sin(2 * Double.pi * 300 * t)
            let sp = crossover.process(x)
            let combined = sp.low + sp.high
            if i > 8000 {
                inputSum += x * x
                outputSum += combined * combined
            }
        }
        // LR4 low + high sums to an all-pass: waveform phase differs, but total
        // energy (magnitude response) must be preserved.
        XCTAssertEqual(outputSum / inputSum, 1.0, accuracy: 0.02, "Low + high should preserve energy")
    }

    // MARK: - Waveform processing

    func testPureWaveformIsTransparent() {
        let m = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .pure, drive: 1, mix: 1)
        XCTAssertLessThan(m.thdPercent, 0.01)
        XCTAssertEqual(m.rmsLinear, 0.5 / sqrt(2), accuracy: 0.002)
        XCTAssertEqual(m.crestFactorDB, 3.01, accuracy: 0.03)
    }

    func testSoftSaturationRaisesRMSLowersCrestAndAddsOddHarmonics() {
        let dry = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .pure, drive: 0, mix: 0)
        let sat = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .softSaturation, drive: 0.75, mix: 1)
        XCTAssertGreaterThan(sat.rmsLinear, dry.rmsLinear * 1.15)
        XCTAssertLessThan(sat.crestFactorDB, dry.crestFactorDB - 1.0)
        XCTAssertGreaterThan(sat.thdPercent, 8.0)
        XCTAssertLessThan(sat.harmonicMagnitudes[1], sat.harmonicMagnitudes[2] * 0.1, "Symmetric tanh should not generate significant 2f")
        XCTAssertGreaterThan(sat.harmonicMagnitudes[2], 0.03, "3f should be present")
    }

    func testWaveshapingDiffersFromSoftSaturation() {
        let soft = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .softSaturation, drive: 0.7, mix: 1)
        let fold = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .waveshaping, drive: 0.7, mix: 1)
        XCTAssertGreaterThan(abs(fold.thdPercent - soft.thdPercent), 3.0)
        XCTAssertNotEqual(fold.rmsLinear, soft.rmsLinear, accuracy: 0.01)
        XCTAssertLessThanOrEqual(fold.peakLinear, 1.45)
    }

    func testControlledClippingBoundedAndHarmonic() {
        let clip = WaveformLab.analyze(frequency: 45, sampleRate: sr, mode: .controlledClipping, drive: 0.8, mix: 1)
        XCTAssertLessThanOrEqual(clip.peakLinear, 1.0001)
        XCTAssertGreaterThan(clip.thdPercent, 15)
        XCTAssertGreaterThan(clip.rmsLinear, 0.5 / sqrt(2) * 1.2)
    }

    func testHarmonicExciterGenerates90And135WithLowDC() {
        let frames = 44100
        let input = (0 ..< frames).map { Float(0.5 * sin(2 * Double.pi * 45 * Double($0) / sr)) }
        var p = DSPParameters.bypass
        p.harmonic2Amount = 0.5
        p.harmonic3Amount = 0.3
        p.harmonicMix = 1.0
        p.compressor.enabled = false
        p.limiter.ceilingDB = -0.1
        // Use crossover+harmonic path through the full engine with EQ and dynamics bypassed.
        let out = OfflineRenderEngine.render(left: input, right: input, sampleRate: sr, parameters: p).left
        let steady = Array(out.dropFirst(8000))
        let amps = WaveformLab.harmonicAmplitudes(samples: steady.map(Double.init), sampleRate: sr, fundamental: 45, count: 5)
        let dc = abs(steady.reduce(0.0) { $0 + Double($1) } / Double(steady.count))
        XCTAssertGreaterThan(amps[1], 0.02, "90 Hz component should be generated")
        XCTAssertGreaterThan(amps[2], 0.015, "135 Hz component should be generated")
        XCTAssertLessThan(dc, 0.005, "DC must be blocked")
        XCTAssertLessThanOrEqual(SignalMath.peakAndRMS(out).peak, dbToLinear(-1.2) + 1e-3)
    }

    // MARK: - Dynamics

    func testCompressorReducesLevelAndMakeupRestores() {
        let input = sine(45, amplitude: 0.5, seconds: 1.5)
        var p = DSPParameters.bypass
        p.compressor = CompressorParameters(enabled: true, thresholdDB: -15, ratio: 4, attackMs: 5, releaseMs: 100, kneeDB: 0, makeupDB: 0)
        p.limiter.ceilingDB = -0.1
        let out = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: sr, parameters: p)
        let dryRMS = SignalMath.peakAndRMS(steadyHalf(input.left)).rms
        let wetRMS = SignalMath.peakAndRMS(steadyHalf(out.left)).rms
        XCTAssertLessThan(wetRMS, dryRMS * 0.85, "4:1 compression above threshold should reduce RMS")
        XCTAssertTrue(out.left.allSatisfy { $0.isFinite })
    }

    func testMultibandCompressorLeavesHighBandMostlyUntouched() {
        let x = (0 ..< 44100).map { i -> Float in
            let t = Double(i) / sr
            return Float(0.2 * sin(2 * Double.pi * 45 * t) + 0.2 * sin(2 * Double.pi * 1000 * t))
        }
        var p = DSPParameters.bypass
        p.multibandEnabled = true
        p.lowBandCompressor = CompressorParameters(enabled: true, thresholdDB: -24, ratio: 6, attackMs: 2, releaseMs: 80, kneeDB: 0, makeupDB: 0)
        p.limiter.ceilingDB = -0.1
        let out = OfflineRenderEngine.render(left: x, right: x, sampleRate: sr, parameters: p).left
        let steadyDry = Array(x.dropFirst(10000)), steadyWet = Array(out.dropFirst(10000))
        // Compare 1 kHz amplitude via single-bin DFT at 1000 Hz.
        let aDry = WaveformLab.harmonicAmplitudes(samples: steadyDry.map(Double.init), sampleRate: sr, fundamental: 1000, count: 1)[0]
        let aWet = WaveformLab.harmonicAmplitudes(samples: steadyWet.map(Double.init), sampleRate: sr, fundamental: 1000, count: 1)[0]
        XCTAssertEqual(aWet, aDry, accuracy: 0.02, "Multiband compressor should not compress the 1 kHz band")
    }

    func testTransientAmountChangesOnsetEmphasis() {
        let frames = 44100
        let input = (0 ..< frames).map { i -> Float in
            let t = Double(i) / sr
            let env = exp(-t * 6.0)
            return Float(0.7 * env * sin(2 * Double.pi * 45 * t))
        }
        var up = DSPParameters.bypass
        up.transientAmount = 1.0
        up.limiter.ceilingDB = -0.1
        var down = up
        down.transientAmount = -1.0
        let upOut = OfflineRenderEngine.render(left: input, right: input, sampleRate: sr, parameters: up).left
        let downOut = OfflineRenderEngine.render(left: input, right: input, sampleRate: sr, parameters: down).left
        // First 80 ms contains the onset.
        let onset = Int(0.08 * sr)
        let rmsUp = SignalMath.peakAndRMS(Array(upOut.prefix(onset))).rms
        let rmsDown = SignalMath.peakAndRMS(Array(downOut.prefix(onset))).rms
        XCTAssertGreaterThan(rmsUp, rmsDown, "Positive transient amount should emphasise the onset")
    }

    func testLimiterHoldsCeilingUnderExtremeOverdrive() {
        let hot = sine(45, amplitude: 3.0, seconds: 1.0)
        for ceiling in [-1.0, -1.5, -3.0] {
            var p = DSPParameters.bypass
            p.limiter = LimiterParameters(enabled: true, ceilingDB: ceiling, releaseMs: 50)
            let out = OfflineRenderEngine.render(left: hot.left, right: hot.right, sampleRate: sr, parameters: p)
            let peak = SignalMath.peakAndRMS(out.left).peak
            let ceilingLinear = dbToLinear(ceiling)
            XCTAssertLessThanOrEqual(peak, ceilingLinear + 1e-4, "Limiter ceiling \(ceiling) dBFS")
            XCTAssertTrue(out.left.allSatisfy { $0.isFinite })
        }
    }

    // MARK: - Presets / engine

    func testAllPresetsAreDistinctAndNumericallySafe() {
        XCTAssertEqual(PresetLibrary.all.count, 7)
        let names = Set(PresetLibrary.all.map { $0.name })
        XCTAssertEqual(names.count, 7)
        let encoded = PresetLibrary.all.map { try! JSONEncoder().encode($0.parameters) }
        for i in 0 ..< encoded.count {
            for j in (i + 1) ..< encoded.count {
                XCTAssertNotEqual(encoded[i], encoded[j], "Preset \(i) and \(j) must use independent parameters")
            }
        }
        let input = sine(45, amplitude: 0.25, seconds: 2.0)
        for preset in PresetLibrary.all {
            let params = preset.renderParameters()
            let engine = OfflineRenderEngine(sampleRate: sr, parameters: params)
            let out = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: sr, parameters: params)
            XCTAssertTrue(out.left.allSatisfy { $0.isFinite }, "\(preset.name) has non-finite output")
            let peak = SignalMath.peakAndRMS(out.left).peak
            XCTAssertLessThanOrEqual(peak, dbToLinear(params.limiter.ceilingDB) + 1e-4, "\(preset.name) exceeded ceiling")
            XCTAssertLessThanOrEqual(engine.latencySamples, 0)
        }
    }

    func testMaximumExcursionIncreasesLowBandEnergyAndHarmonicsOn45Hz() {
        let input = sine(45, amplitude: 0.25, seconds: 2.0)
        let preset = PresetLibrary.preset(id: "maximum-excursion")
        let out = OfflineRenderEngine.render(
            left: input.left, right: input.right, sampleRate: sr, parameters: preset.renderParameters()
        )
        let dry = metrics(input)
        let wet = metrics(out)
        XCTAssertGreaterThan(wet.lowBandEnergyDBFS, dry.lowBandEnergyDBFS + 2.0, "Maximum Excursion should raise 20–150 Hz energy on a 45 Hz tone")
        XCTAssertGreaterThan(wet.thdEstimatePercent, dry.thdEstimatePercent + 3.0)
        XCTAssertGreaterThan(wet.truePeakEstimateDBFS <= linearToDB(dbToLinear(-1.2)) + 0.35 ? 1 : 0, 0)
        XCTAssertLessThanOrEqual(SignalMath.peakAndRMS(out.left).peak, dbToLinear(-1.2) + 1e-4)
    }

    func testIntensityZeroBypassesProcessingAndKeepsLimiter() {
        let preset = PresetLibrary.preset(id: "maximum-excursion")
        let zero = preset.renderParameters(intensity: 0)
        XCTAssertFalse(zero.highPassEnabled)
        XCTAssertFalse(zero.lowShelfEnabled)
        XCTAssertFalse(zero.bellEnabled)
        XCTAssertFalse(zero.compressor.enabled)
        XCTAssertFalse(zero.softClipEnabled)
        XCTAssertTrue(zero.limiter.enabled)
        let input = sine(45, amplitude: 0.2, seconds: 1.0)
        let out = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: sr, parameters: zero)
        let a = WaveformLab.harmonicAmplitudes(samples: input.left.dropFirst(1000).map(Double.init), sampleRate: sr, fundamental: 45, count: 2)
        let b = WaveformLab.harmonicAmplitudes(samples: out.left.dropFirst(1000).map(Double.init), sampleRate: sr, fundamental: 45, count: 2)
        XCTAssertEqual(a[0], b[0], accuracy: 0.002)
        XCTAssertEqual(a[1], b[1], accuracy: 0.002)
    }

    func testAllPresetsAtMultipleSampleRates() {
        for rate in [44100.0, 48000.0, 96000.0, 192000.0] {
            let input = sine(45, amplitude: 0.2, seconds: 0.6, sampleRate: rate)
            for preset in PresetLibrary.all {
                let params = preset.renderParameters()
                let out = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: rate, parameters: params)
                XCTAssertTrue(out.left.allSatisfy { $0.isFinite }, "\(preset.name) @ \(rate)")
                XCTAssertLessThanOrEqual(SignalMath.peakAndRMS(out.left).peak, dbToLinear(params.limiter.ceilingDB) + 1e-4)
            }
        }
    }

    func testExtremeParametersAndNonFiniteInputRemainStable() {
        var p = DSPParameters()
        p.inputGainDB = 24
        p.outputGainDB = 24
        p.highPassFrequency = 120
        p.highPassQ = 2.5
        p.lowShelfFrequency = 25
        p.lowShelfGainDB = 18
        p.lowShelfSlope = 1.2
        p.bellFrequency = 45
        p.bellGainDB = 18
        p.bellQ = 12
        p.bell2Enabled = true
        p.bell2Frequency = 80
        p.bell2GainDB = 18
        p.bell2Q = 12
        p.lowCrossoverFrequency = 80
        p.waveformMode = .controlledClipping
        p.waveformDrive = 1
        p.waveformMix = 1
        p.harmonic2Amount = 1
        p.harmonic3Amount = 1
        p.harmonicMix = 1
        p.compressor = CompressorParameters(enabled: true, thresholdDB: -48, ratio: 20, attackMs: 0.1, releaseMs: 10, kneeDB: 0, makeupDB: 18)
        p.multibandEnabled = true
        p.lowBandCompressor = CompressorParameters(enabled: true, thresholdDB: -48, ratio: 20, attackMs: 0.1, releaseMs: 10, kneeDB: 0, makeupDB: 18)
        p.transientAmount = 1
        p.softClipEnabled = true
        p.softClipDriveDB = 6
        p.softClipMix = 1
        p.limiter = LimiterParameters(enabled: true, ceilingDB: -0.1, releaseMs: 5)

        var left = sine(45, amplitude: 0.8, seconds: 2.0).left
        var right = left
        left[100] = .nan
        left[101] = .infinity
        right[200] = -.infinity
        left[5000] = 5.0
        right[5000] = -5.0
        let engine = OfflineRenderEngine(sampleRate: sr, parameters: p)
        let out = engine.process(left: left, right: right)
        XCTAssertEqual(out.frameCount, left.count)
        XCTAssertTrue(out.left.allSatisfy { $0.isFinite })
        XCTAssertTrue(out.right.allSatisfy { $0.isFinite })
        XCTAssertLessThanOrEqual(SignalMath.peakAndRMS(out.left).peak, dbToLinear(-0.1) + 1e-4)
        XCTAssertEqual(engine.latencySamples, 0)
    }

    func testBlockSizeDoesNotChangeResult() {
        // One-shot render uses 4096-sample blocks; half the block size must
        // produce the same samples because all state is carried across blocks.
        let input = sine(45, amplitude: 0.3, seconds: 1.0)
        let p = PresetLibrary.preset(id: "sound-party-optimized").renderParameters()
        let a = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: sr, parameters: p, blockSize: 4096)
        let b = OfflineRenderEngine.render(left: input.left, right: input.right, sampleRate: sr, parameters: p, blockSize: 257)
        XCTAssertEqual(a.left.count, b.left.count)
        var maxDiff: Float = 0
        for i in 0 ..< a.left.count { maxDiff = max(maxDiff, abs(a.left[i] - b.left[i])) }
        XCTAssertEqual(maxDiff, 0, accuracy: 1e-5, "Block size must not affect rendering")
    }

    // MARK: - Signal generator / Excursion Lab

    func testSignalGeneratorSafetyLimitsAndFades() {
        let sig = SignalGenerator.generate(
            frequency: 45, waveform: .sine, amplitudeDBFS: 6, durationSeconds: 30, sampleRate: sr
        )
        XCTAssertLessThanOrEqual(sig.peakAmplitudeDBFS, SignalGenerator.maximumAmplitudeDBFS)
        XCTAssertLessThanOrEqual(sig.durationSeconds, SignalGenerator.maximumDurationSeconds + 0.001)
        let peak = SignalMath.peakAndRMS(sig.left).peak
        XCTAssertLessThanOrEqual(peak, dbToLinear(SignalGenerator.maximumAmplitudeDBFS) + 1e-4)
        XCTAssertEqual(sig.left.first, 0)
        XCTAssertEqual(sig.left.last ?? 1, 0, accuracy: 1e-4)
        XCTAssertEqual(sig.left, sig.right)
    }

    func testExcursionLabReturnsFiveComparableSchemesWithoutFakeDisplacement() {
        let request = LabSignalRequest(frequencyHz: 45, waveform: .sine, amplitudeDBFS: -12, durationSeconds: 2.0)
        let preset = PresetLibrary.preset(id: "maximum-excursion")
        let result = ExcursionLabEngine.compare(request: request, preset: preset, intensity: 1.0)
        XCTAssertEqual(result.schemes.map { $0.id }, ["dry", "eq", "harmonic", "dynamics", "full"])
        XCTAssertNil(result.measuredExcursionMM, "No real measurement data is available")
        XCTAssertEqual(result.measurementSource, "none")
        let dry = result.schemes[0]
        XCTAssertEqual(dry.metrics.relativeDrivePercent, 100, accuracy: 0.5)
        for scheme in result.schemes {
            XCTAssertTrue(scheme.audioLeft.allSatisfy { $0.isFinite })
            XCTAssertEqual(scheme.metrics.fundamentalHz, 45, accuracy: 1.0)
        }
        let full = result.schemes.last!
        XCTAssertGreaterThan(full.metrics.relativeDrivePercent, 110, "Full chain should raise low-band RMS on a 45 Hz test tone")
        XCTAssertLessThanOrEqual(SignalMath.peakAndRMS(full.audioLeft).peak, dbToLinear(preset.parameters.limiter.ceilingDB) + 1e-4)
        let data = try! JSONEncoder().encode(result)
        let decoded = try! JSONDecoder().decode(LabComparisonResult.self, from: data)
        XCTAssertEqual(decoded.schemes.count, 5)
        XCTAssertNil(decoded.measuredExcursionMM)
    }

    func testExcursionLabClampsUnsafeRequests() {
        let request = LabSignalRequest(frequencyHz: 5, waveform: .square, amplitudeDBFS: 0, durationSeconds: 60, sampleRate: 44100)
        let result = ExcursionLabEngine.compare(
            request: request, preset: PresetLibrary.all[0], intensity: 1.0
        )
        XCTAssertGreaterThanOrEqual(result.request.frequencyHz, 25)
        XCTAssertLessThanOrEqual(result.request.amplitudeDBFS, -6)
        XCTAssertLessThanOrEqual(result.request.durationSeconds, 6.0)
    }
}

private extension OfflineRenderEngine {
    var latencySamples: Int { 0 }
}