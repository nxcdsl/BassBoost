# Bass Boost — Test Report

**Edition:** Maximum Visual Excursion Edition · v1.2.0（简体中文界面，应用显示名称「低音增强」）  
**Target device reference:** 小米音响 Pro / Xiaomi Sound Party（50 W）, 45 Hz study centre.  
**Scope:** Offline floating-point DSP verification, audio I/O round trips, long-audio and cancellation behaviour, and numerical stability. All figures below are **digital signal measurements** unless explicitly labelled otherwise.

> **v1.2.0 变更范围：** 在 v1.1.0 中文化基础上，将应用桌面显示名称改为「低音增强」（`CFBundleDisplayName`）、主页品牌标题改为「低音增强 / BASS BOOST · 最大视觉冲程版」、版本标识改为「v1.2 · 简体中文」，并补齐剩余 Bell/品牌等可见英文文案；版本号 1.2.0 / build 3。DSP 数值算法、参数值、预设 ID、音频 I/O 逻辑与测试断言所依赖的 `formatLabel` / M4A 元数据 comment 未改变；核心测试重新运行结果见下方。

> **What these tests do not measure.** No microphone, laser, accelerometer or vibration sensor is part of the automated suite. Therefore this report makes **no claim** about real cone displacement, mechanical stroke, SPL, or how any specific loudspeaker behaves. The 30 Hz / 45 Hz observations that motivated the project are treated as subjective user observations, not measured hardware parameters. `Measured Excursion` stays `Not measured` unless a calibrated external measurement source is supplied.

---

## 1. Environments and commands

| Layer | Environment | Command | Result |
|---|---|---|---|
| Platform-independent DSP (`BassBoostCore`) | Ubuntu 22.04 + Swift 6.0 (`swift:6.0-jammy` container on GitHub Actions; also Swift 6.0.3 locally on Linux) | `swift test --package-path Packages/BassBoostCore --enable-code-coverage` | **23 / 23 tests passed** |
| iOS Simulator app build + XCTest (`BassBoostTests`) | GitHub Actions `macos-15-intel`, Xcode 16.4, iPhone Simulator runtime 18.5 | `xcodebuild test -project BassBoost.xcodeproj -scheme BassBoost -destination "platform=iOS Simulator,id=<selected UDID>" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO` | App and test targets **compile with zero errors**; see section 4 for the latest recorded test-execution status |
| Device Release archive / IPA | GitHub Actions `macos-15-intel`, Xcode 16.4, `generic/platform=iOS` | `.github/workflows/release.yml` (`xcodebuild archive`) | See `release/build-status.md` in the GitHub Release / workflow artifact for the exact archive result, signature state and SHA-256 |

CI runs the DSP suite on every push to `main` and uploads `core-tests.log`; the macOS job uploads `ios-test.log` and `TestResults.xcresult` as artifacts on success or failure (`if: always()`).

---

## 2. Platform-independent DSP tests (`BassBoostCore`)

The 23 tests in `Packages/BassBoostCore/Tests/BassBoostCoreTests/` cover the ten required verification axes as follows.

| # | Requirement | Test(s) | What is checked |
|---|---|---|---|
| 1 | 45 Hz pure sine | `testFFTDetects45HzSine`, `testPureWaveformIsTransparent`, `testMaximumExcursionIncreasesLowBandEnergyAndHarmonicsOn45Hz` | FFT peak lands on 45 Hz; Pure mode is sample-transparent; Maximum Excursion raises 20–150 Hz band RMS and harmonic content relative to the dry 45 Hz tone |
| 2 | 45 Hz + 90 Hz harmonic combination | `testFFTDetectsHarmonicStack`, `testHarmonicExciterGenerates90And135WithLowDC` | 45 / 90 / 135 Hz partials are resolved; the harmonic exciter synthesises 90 Hz (2f) and 135 Hz (3f) from the low band with DC suppressed |
| 3 | Different saturation curves | `testSoftSaturationRaisesRMSLowersCrestAndAddsOddHarmonics`, `testWaveshapingDiffersFromSoftSaturation`, `testControlledClippingBoundedAndHarmonic` | Each Waveform Processing mode produces its own RMS / crest / THD / harmonic signature; controlled clipping output stays bounded by the threshold |
| 4 | Different compression parameters | `testCompressorReducesLevelAndMakeupRestores`, `testMultibandCompressorLeavesHighBandMostlyUntouched`, `testTransientAmountChangesOnOnsetEmphasis` | Gain reduction follows threshold/ratio, makeup restores level, low-band compression leaves the high band largely intact, transient shaping changes onset-to-sustain ratio |
| 5 | Different RMS / Peak combinations | `testLimiterHoldsCeilingUnderExtremeOverdrive`, `testSoftSaturationRaisesRMSLowersCrestAndAddsOddHarmonics`, `testControlledClippingBoundedAndHarmonic` | 4× true-peak limiter holds the requested ceiling under extreme overdrive; crest factor drops under saturation/clipping while peak stays controlled |
| 6 | Original vs enhanced music | `testAllPresetsAreDistinctAndNumericallySafe`, `testMaximumExcursionIncreasesLowBandEnergyAndHarmonicsOn45Hz`, `testIntensityZeroBypassesProcessingAndKeepsLimiter` | All seven presets are numerically distinct and finite; intensity 0 returns the bypass chain with the limiter still active; Maximum Excursion increases low-band energy on the 45 Hz test material |
| 7 | Different sample rates | `testFFTSineAtMultipleSampleRates`, `testAllPresetsAtMultipleSampleRates` | 44.1 / 48 / 96 kHz paths are finite and analysable; every preset renders without NaN/Inf at each rate |
| 8 | M4A encode/decode | iOS test `testM4ASourceWithMetadataExportsThroughDSPAndKeepsTags` (XCTest, section 4) | AAC-in-M4A source → DSP → M4A export at 128 kbps, re-decoded through `AudioDecoder`; metadata title/artist/album/comment checked |
| 9 | Long audio processing | `testBlockSizeDoesNotChangeResult`; iOS `testLongAudioChunkedExportKeepsFrameCountAndBoundProgress` and cancellation test (section 4) | Output is block-size invariant; a 20 s file is streamed in bounded chunks and cancels cleanly leaving no partial file |
| 10 | Extremely extreme parameter stability | `testExtremeParametersAndNonFiniteInputRemainStable`, `testAllPresetsAreDistinctAndNumericallySafe`, `testLimiterHoldsCeilingUnderExtremeOverdrive`; iOS `testM4AExportSanitizesExtremeParameters` | NaN / Inf inputs are rejected or replaced, all parameters are clamped by `sanitized`, output stays finite and within the limiter safety range |

Additional DSP checks: `testHighPassAttenuatesSubsonic` (sub-30 Hz attenuation), `testLinkwitzRileyCrossoverSumIsFlat` (flat LR4 split), `testSignalGeneratorSafetyLimitsAndFades` (probe hard caps: ≤ 8 s, ≤ −6 dBFS, 30 ms fades, 25–120 Hz range), `testExcursionLabReturnsFiveComparableSchemesWithoutFakeDisplacement` (five schemes, `measuredExcursionMM == nil`, `measurementSource == "none"`), `testExcursionLabClampsUnsafeRequests` (probe request clamped to safe bounds).

### 2.1 Representative digital measurements

Measured during Linux core verification on a 44.1 kHz, −12 dBFS, 45 Hz sine probe (2 s) using the stock `maximum-excursion` preset at intensity 100 %:

| Metric | Input (dry) | Output (Maximum Excursion) |
|---|---|---|
| Low-band (20–150 Hz) energy | ≈ −13.46 dBFS | ≈ −4.12 dBFS |
| THD estimate | ~0 % | ~16 % |
| Output true-peak estimate | — | ≈ −1.20 dBFS (ceiling −1.2 dBFS) |

Excursion Lab comparison for the same probe (`ExcursionLabEngine.compare`, five schemes):

| Scheme | Relative Drive Level | Estimated LF Energy (20–150 Hz) | Measured Excursion |
|---|---|---|---|
| Dry probe | 100.0 % | reference | `nil` (`not measured`) |
| EQ Focus | ≈ 278.8 % | higher than Dry | `nil` |
| Harmonic Focus | ≈ 72.1 % | below Dry in low-band RMS (energy moved to harmonics) | `nil` |
| Dynamics Focus | ≈ 248.1 % | higher than Dry | `nil` |
| Full Chain | ≈ 291.8 % | highest of the five | `nil` |

`Relative Drive Level` is defined as `100 × low-band RMS(scheme) / low-band RMS(dry)` and `Estimated Low Frequency Energy` is the 20–150 Hz RMS of the generated/processed waveform. **Neither is a displacement measurement.** A ~2.9× low-band RMS increase is a *digital drive* figure; it must not be reported as a 2.9× cone stroke increase.

For the `distortion-bass` preset at −12 dBFS / 45 Hz, the Linux suite recorded RMS ≈ −10.79 dBFS, low-band energy ≈ −9.39 dBFS and THD ≈ 16.8 % — i.e. deliberate saturation and harmonic colour, not a loudness or excursion claim.

---

## 3. Safety boundaries verified in code and tests

- **No sub-30 Hz boost by design.** Default high-pass is a 4th-order (two cascaded 2nd-order) filter at 28–30 Hz to stop wasting amplifier power below the usable band; the default primary bell sits at 45 Hz inside the 30–80 Hz study range.
- **Output protection always on.** The 4× oversampled true-peak limiter is forced enabled and its ceiling is clamped to ≤ −0.1 dBFS; every shipped preset sits between −1.0 and −1.3 dBFS, leaving ≈ 0.8–1.1 dB of inter-sample headroom. Intensity 0 keeps the limiter active.
- **Bounded Excursion Lab probes.** `SignalGenerator` hard-caps test tone length at 8 s and amplitude at −6 dBFS, clamps frequency to 25–120 Hz, and applies 30 ms fades to avoid clicks. The comparison renders at most 6 s per scheme.
- **No fake displacement.** `ExcursionLabEngine` always returns `measuredExcursionMM = nil` and `measurementSource = "none"` without external hardware. Reports (JSON/CSV) carry that note and exclude raw PCM.
- **No bypass of speaker protection.** The app never disables system audio protection and outputs a compliant linear PCM signal through standard iOS audio APIs.

---

## 4. iOS Xcode build and XCTest (`BassBoostTests`)

Target: iOS 16.0+, Xcode 16.4, iPhone Simulator 18.5. The `BassBoost` app target and `BassBoostTests` unit-test target compile with zero errors after the fixes recorded in `docs/KNOWN_ISSUES.md` / git history (vorbis C bridging, AudioToolbox flags, M4A metadata identifiers, test helper async finalisation).

The XCTest suite covers:

| Test | Purpose |
|---|---|
| `testPresetLibraryIsBundled` | Seven distinct presets, 45 Hz default centre, limiter enabled and ceilings safely below 0 dBFS |
| `testOGGDecoderReadsFixture` | Decodes the bundled 44.1 kHz stereo 45+90 Hz Ogg Vorbis fixture through libvorbis, checks duration/frame count/peak and `ov_pcm_seek` |
| `testM4ASourceWithMetadataExportsThroughDSPAndKeepsTags` | Primary M4A path: writes a metadata-tagged AAC/M4A source, runs `OfflineAudioService.processFile` (Maximum Excursion, 128 kbps), checks frames within 1024, low-band gain > 1 dB, true-peak ≤ −1.2 + 0.45 dB tolerance, monotonic progress, metadata preservation (title/artist/album/comment), and that the exported M4A decodes back with finite samples |
| `testM4AExportSanitizesExtremeParameters` | Extreme gains/drive/mix/limiter ceiling 0.7 dBFS → sanitised, finite decoded output, limiter safety clamp honoured |
| `testWAVAndFLACExportAt48kPreserveMetadataAndSignal` | 48 kHz M4A metadata source → WAV (RIFF/LIST/INFO incl. INAM/IART) and FLAC (fLaC + VORBIS_COMMENT TITLE) exports; both re-inspected and decoded |
| `testHighSampleRateWAVRoundTrip` | 96 kHz WAV round trip, frame-count and peak-ceiling checks |
| `testPreviewPairIsFrameAlignedAndShowsLowBandGain` | 24 s-preview A/B pair: same start point, frame-aligned files, identical duration, low-band gain > 1 dB, peak within ceiling tolerance |
| `testLongAudioChunkedExportKeepsFrameCountAndBoundedProgress` | 20 s WAV → Extreme Bass export in bounded chunks; frame count within 8, progress updates, duration, peak and low-band gain |
| `testCancellationRemovesPartialFile` | Cancels a 30 s M4A export after 8 ms; expects `AudioIOError.cancelled`, no final file and no `.bb-` temp leftovers |
| `testStudioModelParameterScalingAndPresetSwitching` | Main-actor model: intensity 0 / 0.5 / 1 scaling, preset switching to Harmonic Bass, 30–80 Hz clamp on centre frequency, reset behaviour |
| `testLabReportEncodingExcludesAudioAndMeasurement` (simulator) | Excursion Lab: 5 schemes, measured excursion nil, relative drive 100 % for Dry and > 150 % for Full Chain; saved JSON contains no raw PCM (`audioLeft`) and is < 60 KB; CSV contains `not_measured` |

**Recorded simulator test-execution status at packaging.** The `BassBoost` app target and `BassBoostTests` unit-test target **compile and link with zero errors** on Xcode 16.4 (macOS 15 Intel, iPhone Simulator 18.5), and the device Release archive (`xcodebuild archive`, arm64) succeeds — see `release/build-status.md` and `archive-build.log`. The full simulator XCTest execution could not be observed to completion in the GitHub Actions window available for this release (the simulator test session exceeded the job window; no passing simulator-test result is claimed here). The 23-test platform-independent DSP suite is fully green and is the authoritative automated pass list for this edition. The XCTest cases remain in `BassBoostTests/BassBoostAppTests.swift` and run with the `xcodebuild test` command in section 6 for anyone verifying on a Mac with a local simulator.

---

## 5. What is deliberately NOT claimed

| Domain | Status | Reason |
|---|---|---|
| Subjective listening impression | **Not measured** | No calibrated listening panel or blind A/B listening test was run in CI. The presets were designed and verified by digital metrics only. |
| Actual speaker response (Xiaomi Sound Pro / Sound Party 50 W) | **Not measured** | No instrumentation of the target speaker's amplifier, DSP limiter, port tuning or excursion limiter was available. The 45 Hz centre is a user observation used as a design starting point, not a measured hardware curve. |
| Real cone / diaphragm displacement | **Not measured** | Requires a laser vibrometer, calibrated microphone array or accelerometer. The app exposes `measuredExcursionMM` / `measurementSource` fields for a future external measurement extension and otherwise reports `Not measured`. |
| Claimed stroke increase ratio | **Not claimed** | Digital drive or low-band RMS gain (e.g. ≈ 2.9× in Excursion Lab Full Chain) is not equivalent to mechanical stroke and is never presented as such in the UI or reports. |
| Real device installation of a signed IPA | **Not verified** | No Apple Developer signing certificate or provisioning profile was available to this build. See `docs/INSTALL.md` and `release/build-status.md` for the actual signature status. |

---

## 6. How to reproduce

```bash
# Platform-independent DSP suite (Linux/macOS with Swift 5.9+)
cd Packages/BassBoostCore && swift test

# iOS simulator build + tests (requires macOS + Xcode 16.x + XcodeGen)
xcodegen generate
xcodebuild test -project BassBoost.xcodeproj -scheme BassBoost \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

CI executes the same commands on every push to `main` (`.github/workflows/ci.yml`). For an archive/IPA, push a `v*` tag or run `.github/workflows/release.yml` manually.
---

## 7. v1.1.0 中文化构建记录

| 项目 | 结果 |
|---|---|
| 变更范围 | UI 文案、预设显示名/说明、实验室与波形标签、音频层错误信息中文化；`project.yml` 设置 `zh-Hans`、版本 `1.1.0 (2)` |
| Swift 语法检查 | `BassBoost`、`BassBoostTests`、`BassBoostCore` 全部 Swift 源文件通过 `swiftc -frontend -parse` |
| 核心 DSP 测试（Swift 6.0.3, Linux） | **23 / 23 通过**（DSP 数值算法与参数值未变） |
| GitHub Actions `iOS Release`（run 52449337165） | **成功**：Xcode 16.4，arm64，`BassBoost-unsigned.ipa` 7,865,442 字节，SHA-256 `9a42cf3600067c75d6bd759d449fb36670aa527a0248a7545b03a88cd901a882` |
| IPA 本地化核验 | `Info.plist`: `CFBundleDevelopmentRegion=zh-Hans`、`CFBundleShortVersionString=1.1.0`、`CFBundleVersion=2`；二进制内包含「最大冲程」「振膜实验室」「预设管理」「高级 DSP」「最大视觉冲程版」「小米音响 Pro」等中文字符串 |
| 签名状态 | unsigned（仓库未配置 Apple 签名证书）；安装前需自签 |
| iOS 模拟器 XCTest | 构建与测试任务在 CI 中继续独立执行；签名/归档成功不代表模拟器 XCTest 已全部通过，仍不声称其通过 |

对应 Release: https://github.com/nxcdsl/BassBoost/releases/tag/v1.1.0

---

## 8. v1.2.0 中文界面核验记录

| 项目 | 结果 |
|---|---|
| 变更 | 桌面显示名称改为「低音增强」；主页标题「低音增强 / BASS BOOST · 最大视觉冲程版」；版本标识「v1.2 · 简体中文」；补齐 Bell → 钟形滤波等剩余英文 |
| 版本 | `1.2.0 (3)`，`CFBundleDevelopmentRegion=zh-Hans` |
| Swift 语法检查 | 全部 Swift 源文件通过 `swiftc -frontend -parse` |
| GitHub Actions `iOS Release`（run 52453654847） | **成功**：Xcode 16.4，arm64，`BassBoost-unsigned.ipa` 7,864,884 字节，SHA-256 `7ec7e0a42a11abd11d4da27ffbeea5013d8fc70a32acbafb6123c8e74213d3ce` |
| IPA 核验 | `Info.plist`: `CFBundleDisplayName=低音增强`、`CFBundleDevelopmentRegion=zh-Hans`、`CFBundleShortVersionString=1.2.0`、`CFBundleVersion=3`；二进制包含「低音」「增强」「BASS BOOST · 最大视觉冲程版」「v1.2 · 简体中文」「钟形滤波」「振膜实验室」「预设管理」「工作台」，且不再包含 `Load a track to begin` / `PRESET MANAGER` / `EXCURSION LAB` 等旧英文界面字符串 |
| 签名状态 | unsigned；安装前需自签，若已安装旧英文版建议先卸载再安装 |

对应 Release: https://github.com/nxcdsl/BassBoost/releases/tag/v1.2.0
