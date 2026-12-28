import Foundation

public enum TestWaveform: String, Codable, CaseIterable, Identifiable, Sendable {
    case sine
    case triangle
    case sawtooth
    case square
    case softSaturation
    case harmonicStack

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sine: return "Sine"
        case .triangle: return "Triangle"
        case .sawtooth: return "Saw"
        case .square: return "Square"
        case .softSaturation: return "Soft Sat"
        case .harmonicStack: return "45 + 90 + 135"
        }
    }

    public var detail: String {
        switch self {
        case .sine: return "Single fundamental, lowest harmonic content."
        case .triangle: return "Odd harmonics falling at 1/n²."
        case .sawtooth: return "All harmonics falling at 1/n."
        case .square: return "Odd harmonics falling at 1/n."
        case .softSaturation: return "tanh-shaped sine, peak-normalised."
        case .harmonicStack: return "0.68·f + 0.22·2f + 0.10·3f, peak-normalised."
        }
    }
}

public struct GeneratedSignal: Equatable, Sendable {
    public let left: [Float]
    public let right: [Float]
    public let sampleRate: Double
    public let frequencyHz: Double
    public let waveform: TestWaveform
    public let durationSeconds: Double
    public let peakAmplitudeDBFS: Double

    public var frameCount: Int { left.count }
}

public enum SignalGenerator {
    /// Hard safety limits for the built-in test generator. The generator is
    /// intentionally short and never produces a full-scale sustained low tone.
    public static let maximumDurationSeconds = 8.0
    public static let maximumAmplitudeDBFS = -6.0
    public static let defaultAmplitudeDBFS = -12.0
    public static let defaultFrequencyHz = 45.0
    public static let frequencyRange = 25.0 ... 120.0
    public static let fadeSeconds = 0.03

    public static func generate(
        frequency: Double,
        waveform: TestWaveform,
        amplitudeDBFS: Double,
        durationSeconds: Double,
        sampleRate: Double,
        channels: Int = 2
    ) -> GeneratedSignal {
        let sr = max(sampleRate, 8000)
        let f = frequency.finiteOr(defaultFrequencyHz).clamped(to: frequencyRange)
        let ampDB = amplitudeDBFS.finiteOr(defaultAmplitudeDBFS).clamped(to: -36 ... maximumAmplitudeDBFS)
        let dur = durationSeconds.finiteOr(2).clamped(to: 0.1 ... maximumDurationSeconds)
        let frames = max(1, Int((dur * sr).rounded()))
        let amplitude = dbToLinear(ampDB)
        let fadeFrames = min(Int(fadeSeconds * sr), frames / 4)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        let twoPi = 2 * Double.pi
        for n in 0 ..< frames {
            let phase = twoPi * f * Double(n) / sr
            let cycle = phase.truncatingRemainder(dividingBy: twoPi)
            let raw: Double
            switch waveform {
            case .sine:
                raw = sin(phase)
            case .triangle:
                raw = 2 / Double.pi * asin(sin(phase))
            case .sawtooth:
                raw = 2 * (phase / twoPi).truncatingRemainder(dividingBy: 1) - 1
            case .square:
                raw = cycle < Double.pi ? 0.9 : -0.9
            case .softSaturation:
                let g = 2.2
                raw = tanh(g * sin(phase)) / tanh(g)
            case .harmonicStack:
                raw = 0.68 * sin(phase) + 0.22 * sin(2 * phase) + 0.10 * sin(3 * phase)
            }
            var envelope = 1.0
            if fadeFrames > 0 {
                if n < fadeFrames {
                    envelope = 0.5 * (1 - cos(Double.pi * Double(n) / Double(fadeFrames)))
                } else if n >= frames - fadeFrames {
                    let k = frames - 1 - n
                    envelope = 0.5 * (1 - cos(Double.pi * Double(k) / Double(fadeFrames)))
                }
            }
            let value = Float(raw * amplitude * envelope)
            left[n] = value
            right[n] = value
        }
        return GeneratedSignal(
            left: left,
            right: right,
            sampleRate: sr,
            frequencyHz: f,
            waveform: waveform,
            durationSeconds: Double(frames) / sr,
            peakAmplitudeDBFS: ampDB
        )
    }

    /// Convenience pure sine at a chosen linear amplitude, used in DSP tests.
    public static func sine(
        frequency: Double,
        amplitude: Double,
        durationSeconds: Double,
        sampleRate: Double,
        channels: Int = 2
    ) -> (left: [Float], right: [Float]) {
        let frames = max(1, Int(durationSeconds * sampleRate))
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for n in 0 ..< frames {
            let v = Float(amplitude * sin(2 * Double.pi * frequency * Double(n) / sampleRate))
            left[n] = v
            right[n] = v
        }
        return (left, right)
    }
}