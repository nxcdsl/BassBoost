import Foundation

public struct BassPreset: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let number: String
    public let name: String
    public let tagline: String
    public let description: String
    /// Short safety / listening note shown in the preset manager.
    public let note: String
    public let accent: String
    public let recommendedIntensity: Double
    public let parameters: DSPParameters

    public init(
        id: String,
        number: String,
        name: String,
        tagline: String,
        description: String,
        note: String,
        accent: String,
        recommendedIntensity: Double = 1.0,
        parameters: DSPParameters
    ) {
        self.id = id
        self.number = number
        self.name = name
        self.tagline = tagline
        self.description = description
        self.note = note
        self.accent = accent
        self.recommendedIntensity = recommendedIntensity
        self.parameters = parameters
    }

    public func renderParameters(intensity: Double = 1.0) -> DSPParameters {
        parameters.scaled(by: recommendedIntensity * intensity.clamped(to: 0 ... 1))
    }
}

public enum PresetLibrary {
    public static let targetDeviceName = "Xiaomi Sound Pro / Xiaomi Sound Party (50 W)"
    public static let defaultCenterFrequency = 45.0
    public static let centerFrequencyRange = 30.0 ... 80.0

    public static let all: [BassPreset] = [
        BassPreset(
            id: "deep-bass",
            number: "01",
            name: "Deep Bass",
            tagline: "Natural low-end weight",
            description: "A restrained 45 Hz bell and gentle low shelf add body without changing the character of the original mix. The subsonic guard stays at 28 Hz and dynamics are lightly active.",
            note: "Everyday listening baseline. Low harmonic content, low crest-factor impact.",
            accent: "violet",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 28,
                highPassQ: 0.707,
                lowShelfEnabled: true,
                lowShelfFrequency: 82,
                lowShelfGainDB: 2.4,
                lowShelfSlope: 0.65,
                bellEnabled: true,
                bellFrequency: 45,
                bellGainDB: 2.2,
                bellQ: 1.0,
                bell2Enabled: false,
                bell2Frequency: 220,
                bell2GainDB: 0,
                bell2Q: 0.9,
                lowCrossoverFrequency: 140,
                waveformMode: .pure,
                waveformDrive: 0.15,
                waveformMix: 0.0,
                harmonic2Amount: 0.06,
                harmonic3Amount: 0.03,
                harmonicMix: 0.35,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -14, ratio: 1.8, attackMs: 22, releaseMs: 190, kneeDB: 8, makeupDB: 0.8
                ),
                multibandEnabled: false,
                lowBandCompressor: CompressorParameters(
                    enabled: false, thresholdDB: -20, ratio: 2, attackMs: 15, releaseMs: 150, kneeDB: 6, makeupDB: 0
                ),
                transientAmount: 0.0,
                softClipEnabled: false,
                softClipDriveDB: 0.8,
                softClipMix: 0.0,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.0, releaseMs: 100)
            )
        ),
        BassPreset(
            id: "extreme-bass",
            number: "02",
            name: "Extreme Bass",
            tagline: "Aggressive 45 Hz drive",
            description: "A strong 45 Hz bell, soft saturation and low-band compression work together to increase sustained low-frequency energy. Harmonic excitation and a soft clipper add density above the fundamental.",
            note: "High low-band drive. Start at 70–80% intensity and watch for audible strain at loud playback levels.",
            accent: "orange",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 28,
                highPassQ: 0.707,
                lowShelfEnabled: true,
                lowShelfFrequency: 86,
                lowShelfGainDB: 5.0,
                lowShelfSlope: 0.8,
                bellEnabled: true,
                bellFrequency: 45,
                bellGainDB: 4.6,
                bellQ: 1.2,
                bell2Enabled: false,
                bell2Frequency: 220,
                bell2GainDB: 0,
                bell2Q: 0.9,
                lowCrossoverFrequency: 145,
                waveformMode: .softSaturation,
                waveformDrive: 0.38,
                waveformMix: 0.38,
                harmonic2Amount: 0.24,
                harmonic3Amount: 0.14,
                harmonicMix: 0.55,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 3.0, attackMs: 10, releaseMs: 140, kneeDB: 6, makeupDB: 5.5
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -17, ratio: 3.2, attackMs: 8, releaseMs: 130, kneeDB: 6, makeupDB: 5.5
                ),
                transientAmount: 0.12,
                softClipEnabled: true,
                softClipDriveDB: 2.2,
                softClipMix: 0.30,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.0, releaseMs: 85)
            )
        ),
        BassPreset(
            id: "maximum-excursion",
            number: "03",
            name: "Maximum Excursion",
            tagline: "Maximum Visual Excursion",
            description: "The core preset. Focuses drive at 45 Hz, reinforces low-band RMS with soft saturation and dual-stage compression, adds controlled 2nd/3rd harmonics, tightens transients and protects the output with a true-peak limiter at -1.2 dBFS.",
            note: "Objective: visible cone motion within the speaker's own limits — not maximum loudness. No boost below 28 Hz; digital metrics are not a measurement of cone displacement.",
            accent: "electric",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 28,
                highPassQ: 0.72,
                lowShelfEnabled: true,
                lowShelfFrequency: 88,
                lowShelfGainDB: 4.2,
                lowShelfSlope: 0.78,
                bellEnabled: true,
                bellFrequency: 45,
                bellGainDB: 6.2,
                bellQ: 1.4,
                bell2Enabled: false,
                bell2Frequency: 220,
                bell2GainDB: 0,
                bell2Q: 0.9,
                lowCrossoverFrequency: 150,
                waveformMode: .softSaturation,
                waveformDrive: 0.46,
                waveformMix: 0.46,
                harmonic2Amount: 0.34,
                harmonic3Amount: 0.20,
                harmonicMix: 0.68,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -16, ratio: 2.8, attackMs: 16, releaseMs: 160, kneeDB: 8, makeupDB: 7.0
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 3.2, attackMs: 10, releaseMs: 150, kneeDB: 8, makeupDB: 8.5
                ),
                transientAmount: 0.24,
                softClipEnabled: true,
                softClipDriveDB: 2.6,
                softClipMix: 0.34,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.2, releaseMs: 80)
            )
        ),
        BassPreset(
            id: "harmonic-bass",
            number: "04",
            name: "Harmonic Bass",
            tagline: "2f / 3f harmonic content",
            description: "Bypasses saturation and concentrates on a synthesised harmonic layer. 90 Hz (2f) and 135 Hz (3f) are generated from the low band so the ear and speaker receive added harmonic structure around the 45 Hz fundamental.",
            note: "For studying harmonic distribution. Perceived bass may be stronger at lower SPL even when the fundamental RMS is unchanged.",
            accent: "cyan",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 28,
                highPassQ: 0.707,
                lowShelfEnabled: true,
                lowShelfFrequency: 85,
                lowShelfGainDB: 3.0,
                lowShelfSlope: 0.7,
                bellEnabled: true,
                bellFrequency: 45,
                bellGainDB: 3.4,
                bellQ: 1.15,
                bell2Enabled: false,
                bell2Frequency: 220,
                bell2GainDB: 0,
                bell2Q: 0.9,
                lowCrossoverFrequency: 130,
                waveformMode: .harmonicExcitation,
                waveformDrive: 0.15,
                waveformMix: 0.0,
                harmonic2Amount: 0.52,
                harmonic3Amount: 0.34,
                harmonicMix: 0.86,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -16, ratio: 2.2, attackMs: 14, releaseMs: 170, kneeDB: 8, makeupDB: 4.0
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 2.5, attackMs: 12, releaseMs: 150, kneeDB: 6, makeupDB: 4.0
                ),
                transientAmount: 0.0,
                softClipEnabled: false,
                softClipDriveDB: 1.0,
                softClipMix: 0.0,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.0, releaseMs: 90)
            )
        ),
        BassPreset(
            id: "punchy-bass",
            number: "05",
            name: "Punchy Bass",
            tagline: "Fast attack, controlled tail",
            description: "A faster, slightly higher bell at 55 Hz plus a 3 ms compressor attack and strong transient emphasis deliver a short, forceful low-end envelope rather than sustained pressure.",
            note: "Optimised for kick attack and rhythmic definition. Lower sustained RMS than Maximum Excursion by design.",
            accent: "amber",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 30,
                highPassQ: 0.707,
                lowShelfEnabled: true,
                lowShelfFrequency: 90,
                lowShelfGainDB: 3.4,
                lowShelfSlope: 0.72,
                bellEnabled: true,
                bellFrequency: 55,
                bellGainDB: 4.2,
                bellQ: 1.6,
                bell2Enabled: true,
                bell2Frequency: 110,
                bell2GainDB: 1.6,
                bell2Q: 1.2,
                lowCrossoverFrequency: 160,
                waveformMode: .pure,
                waveformDrive: 0.1,
                waveformMix: 0.0,
                harmonic2Amount: 0.08,
                harmonic3Amount: 0.06,
                harmonicMix: 0.35,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -17, ratio: 3.5, attackMs: 3, releaseMs: 85, kneeDB: 4, makeupDB: 4.5
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 3.2, attackMs: 2, releaseMs: 70, kneeDB: 4, makeupDB: 3.0
                ),
                transientAmount: 0.66,
                softClipEnabled: true,
                softClipDriveDB: 1.4,
                softClipMix: 0.22,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.0, releaseMs: 60)
            )
        ),
        BassPreset(
            id: "distortion-bass",
            number: "06",
            name: "Distortion Bass",
            tagline: "Special-effect saturation",
            description: "An asymmetric waveshaper and high-drive soft clipper intentionally colour the low end. Use it as an effect: strong 2nd/3rd harmonic content, obvious wave shaping and a compressed, aggressive character.",
            note: "Special effect, not a transparent bass enhancer. Can be loud and fatiguing; use lower intensity for casual listening.",
            accent: "red",
            parameters: DSPParameters(
                inputGainDB: -4,
                outputGainDB: -1,
                highPassEnabled: true,
                highPassFrequency: 30,
                highPassQ: 0.707,
                lowShelfEnabled: true,
                lowShelfFrequency: 92,
                lowShelfGainDB: 4.0,
                lowShelfSlope: 0.75,
                bellEnabled: true,
                bellFrequency: 50,
                bellGainDB: 4.8,
                bellQ: 1.25,
                bell2Enabled: false,
                bell2Frequency: 220,
                bell2GainDB: 0,
                bell2Q: 0.9,
                lowCrossoverFrequency: 155,
                waveformMode: .waveshaping,
                waveformDrive: 0.50,
                waveformMix: 0.65,
                harmonic2Amount: 0.22,
                harmonic3Amount: 0.24,
                harmonicMix: 0.45,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -20, ratio: 3.2, attackMs: 8, releaseMs: 130, kneeDB: 5, makeupDB: 7.5
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -20, ratio: 3.5, attackMs: 6, releaseMs: 120, kneeDB: 5, makeupDB: 7.5
                ),
                transientAmount: 0.10,
                softClipEnabled: true,
                softClipDriveDB: 3.0,
                softClipMix: 0.40,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.2, releaseMs: 75)
            )
        ),
        BassPreset(
            id: "sound-party-optimized",
            number: "07",
            name: "Sound Party Optimized",
            tagline: "Target: Sound Pro / Sound Party 50 W",
            description: "Initial reference tuning for the 50 W Sound Pro / Sound Party using the developer's listening observation: useful response above 30 Hz and the strongest visible cone motion around 45 Hz. Centers a 45 Hz bell, keeps subsonic content out, and pairs moderate saturation with controlled dynamics.",
            note: "Observation-based starting point, not measured loudspeaker data. The 45 Hz, 30 Hz and motion observations must be re-validated by measurement before being treated as hardware specifications.",
            accent: "lime",
            parameters: DSPParameters(
                inputGainDB: 0,
                outputGainDB: 0,
                highPassEnabled: true,
                highPassFrequency: 29,
                highPassQ: 0.74,
                lowShelfEnabled: true,
                lowShelfFrequency: 94,
                lowShelfGainDB: 3.6,
                lowShelfSlope: 0.76,
                bellEnabled: true,
                bellFrequency: 45,
                bellGainDB: 5.0,
                bellQ: 1.3,
                bell2Enabled: true,
                bell2Frequency: 230,
                bell2GainDB: -0.8,
                bell2Q: 0.85,
                lowCrossoverFrequency: 148,
                waveformMode: .softSaturation,
                waveformDrive: 0.39,
                waveformMix: 0.39,
                harmonic2Amount: 0.30,
                harmonic3Amount: 0.22,
                harmonicMix: 0.62,
                compressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 3.0, attackMs: 18, releaseMs: 170, kneeDB: 8, makeupDB: 5.0
                ),
                multibandEnabled: true,
                lowBandCompressor: CompressorParameters(
                    enabled: true, thresholdDB: -18, ratio: 3.0, attackMs: 10, releaseMs: 150, kneeDB: 8, makeupDB: 5.5
                ),
                transientAmount: 0.2,
                softClipEnabled: true,
                softClipDriveDB: 2.2,
                softClipMix: 0.30,
                limiter: LimiterParameters(enabled: true, ceilingDB: -1.3, releaseMs: 85)
            )
        )
    ]

    public static let defaultPresetID = "maximum-excursion"

    public static func preset(id: String?) -> BassPreset {
        all.first(where: { $0.id == id }) ?? all[2]
    }
}