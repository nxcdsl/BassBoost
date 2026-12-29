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
    public static let targetDeviceName = "小米音响 Pro / Xiaomi Sound Party（50 W）"
    public static let defaultCenterFrequency = 45.0
    public static let centerFrequencyRange = 30.0 ... 80.0

    public static let all: [BassPreset] = [
        BassPreset(
            id: "deep-bass",
            number: "01",
            name: "深邃低音",
            tagline: "自然低频量感",
            description: "克制的 45 Hz Bell 与温和低架滤波增加低频厚度，同时尽量不改变原混音的性格。次声防护保持在 28 Hz，动态处理轻度介入。",
            note: "日常聆听的基准预设。谐波含量低，对波峰因数影响小。",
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
            name: "极限低音",
            tagline: "激进的 45 Hz 驱动",
            description: "强力的 45 Hz Bell、软饱和与低频段压缩协同工作，提升持续低频能量。谐波激励与软削波为基频之上增加密度。",
            note: "低频段驱动较强。建议从 70–80% 强度开始，在大音量播放时留意可闻的失真或吃力感。",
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
            name: "最大冲程",
            tagline: "最大视觉冲程",
            description: "核心预设。将驱动集中在 45 Hz，通过软饱和与双级压缩强化低频段 RMS，加入受控的 2 次/3 次谐波，收紧瞬态，并用 −1.2 dBFS 的真峰值限制器保护输出。",
            note: "目标是在音箱自身允许范围内获得明显的振膜运动——而非最大响度。不提升 28 Hz 以下信号；数字指标不等同于振膜位移测量值。",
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
            name: "谐波低音",
            tagline: "2f / 3f 谐波成分",
            description: "绕过饱和处理，专注于合成谐波层。从低频段生成 90 Hz（2f）与 135 Hz（3f），让人耳与音箱在 45 Hz 基频附近获得额外的谐波结构。",
            note: "用于研究谐波分布。即使基频 RMS 不变，较低声压级下也可能获得更强的低频听感。",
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
            name: "冲击低音",
            tagline: "快速起音，受控尾音",
            description: "更快速、中心略高的 55 Hz Bell，配合 3 ms 压缩启动与强瞬态强调，带来短促有力的低频包络，而非持续压迫感。",
            note: "针对底鼓起音与节奏清晰度优化。持续 RMS 按设计低于「最大冲程」预设。",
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
            name: "失真低音",
            tagline: "特效型饱和",
            description: "非对称波形整形器与高驱动软削波器刻意染色低频。请把它当作特效使用：2 次/3 次谐波强烈、波形塑形明显，整体压缩且富有攻击性。",
            note: "这是特殊效果，并非透明的低音增强器。可能偏响且易疲劳，日常聆听建议降低强度。",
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
            name: "Sound Party 优化",
            tagline: "目标：小米音响 Pro / Sound Party 50 W",
            description: "基于开发者听感观察、针对 50 W 小米音响 Pro / Sound Party 的初始参考调校：30 Hz 以上开始有有效响应，45 Hz 附近振膜运动最明显。以 45 Hz Bell 为中心，滤除次声内容，并搭配中等饱和与受控动态。",
            note: "基于主观观察的起点，并非实测音箱数据。45 Hz、30 Hz 及振膜运动观察在作为硬件规格前，必须通过实际测量重新验证。",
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