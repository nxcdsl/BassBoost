# 已知问题清单

本清单按“已确认的限制 / 尚未验证的风险 / 设计上的边界”分类。没有真实测量数据时，本项目不会、也不能声称任何具体振膜位移或机械冲程提升比例。

## 1. 分发与签名

| 状态 | 问题 | 影响 / 处理 |
|---|---|---|
| 已确认 | 仓库不包含 Apple 开发者证书与 Provisioning Profile。 | 默认产出 **未签名 IPA**，不能直接安装到真机；需用 Sideloadly / AltStore / 自有证书重签（见 INSTALL.md）。`build-status.md` 会记录每次构建的签名模式。 |
| 已确认 | 免费 Apple ID 签名通常 7 天过期。 | 到期后应用无法启动，需在 AltStore 刷新或重新签名。 |
| 待验证 | Release 工作流中的“有条件自动签名”路径（Secrets 齐全时导入 p12、安装 profile、`-exportArchive`）在本仓库从未用真实 Apple 凭据运行过。 | 首次配置 Secrets 后需检查 `archive-build.log` / `export-build.log`；若失败工作流会回退到未签名打包并上传日志。`EXPORT_METHOD=development/ad-hoc` 时 Profile 必须包含目标设备 UDID。 |
| 已确认 | 未配置 App Store Connect 元数据、隐私清单（PrivacyInfo.xcprivacy）与正式上架流程。 | 当前定位是本地安装 / 自签名分发，不是 App Store 提交包。应用不收集用户数据。 |

## 2. 测量与声学边界（设计约束，不是缺陷）

- **没有真实位移测量**：应用未接入麦克风、激光测振仪或外部振动传感器。Excursion Lab 的 `Measured Excursion` 始终显示 Not measured；`measuredExcursionMM == nil`、`measurementSource = "none"`。Relative Drive Level 与 Estimated Low Frequency Energy 都是数字域指标。
- **45 Hz 与 30 Hz 的观察来自开发者主观听感**，不是测得的频响/冲程曲线；Sound Party Optimized 只是初始参考调音，需要实测后才能当作硬件参数。
- **数字指标 ≠ 机械冲程**：45 Hz 下某个波形/压缩组合的数字 RMS 或低频能量更高，并不保证实际振膜位移更大。扬声器的保护 DSP、功放限幅、单元非线性与箱体负载都会改变结果。
- **保护策略**：应用不绕过扬声器保护，不追求持续满幅低频或严重削波；未提供关闭 True Peak Limiter 的开关。若目标音箱在高电平下主动衰减低频，本应用无法强制其继续运动。

## 3. 音频 I/O

- **版本依赖**：M4A（AAC/ALAC）、MP3、WAV、FLAC、AAC、AIFF 通过 AVFoundation 解码；OGG Vorbis 通过第三方 `de4me/vorbis-package` 1.3.7（`vorbis.xcframework`，BSD 许可）和自写 `OGGVorbisReader` 解码。DRM 保护文件、非 Vorbis 的 OGG（如 Ogg Opus/FLAC）不在支持范围内，会被解码器拒绝或报错。
- **OGG 内存占用**：OGG 解析使用内存映射 `Data`（`mappedIfSafe`），压缩数据不会整体复制，但需要文件可映射；超大 OGG 在存储压力下可能读取变慢。
- **FLAC 编码路径**：使用 AudioToolbox `ExtAudioFile`（`kAudioFileFLACType`）。iOS 模拟器自动化覆盖 48 kHz 24-bit FLAC 导出与再解码；不同 iOS 版本的 FLAC 编码器实现差异仍可能在极端采样率/长文件上暴露问题（当前测试覆盖到 96 kHz WAV，不含 96 kHz FLAC）。
- **FLAC 元数据**：手写插入 `VORBIS_COMMENT` 块只保留 TITLE/ARTIST/ALBUM/COMMENT，不写入封面图片；若源标签含 `=` 等特殊字符，未做转义（Vorbis comment 规范本身允许 `=` 作为值的一部分，但极少数读取器兼容性未知）。
- **WAV 元数据**：RIFF `LIST/INFO` 只追加文本字段；`RIFF` 超过 4 GB 时无法回写长度，长于该体积的 WAV 导出不保证元数据（音频主体仍可写出）。
- **M4A 元数据**：先编码 AAC 再用 `AVAssetExportSession` passthrough remux 写入标签；若 remux 失败会回退为无标签 M4A，导出结果 `metadataPreserved` 仅表示“源是否含元数据”，没有逐项核验重封装后的标签完整性。iTunes 专属字段（如 gapless / BPM）不保留。
- **AAC 编码器峰值**：limiter 在数字域保证处理后的浮点输出峰值；AAC 有损编码在解码端可能产生少量过冲，播放器/音箱端回放峰值可能略高于导出分析值（`after.truePeakEstimateDBFS` 是编码前浮点分析）。这是有损编码的固有现象，预设已额外保留约 1 dB 以上余量。
- **导出码率单位**：界面按 kbps 选择（128/192/256/320），服务层转换为 bps 传给 `AudioConverterSetProperty(kAudioConverterEncodeBitRate)`；AAC 在部分低采样率源上可能自动降低实际码率，以编码器决定为准。

## 4. 播放与预览

- **A/B 只比较 24 秒片段**：从曲目 20% 处截取最多 24 秒，不是整首歌曲的 Before/After。Advanced DSP → Analysis 的“Original → Processed”对比中 Original 是整文件指标而 Processed 是这 24 秒片段指标，不能逐小数比较，只能看变化方向；完整导出会在结束前对导出文件本身做前后统计（`ExportResult.before/after` 均为整文件）。
- **参数改动会重新生成预览**：每次拖动旋钮/滑块后约 380 ms 防抖缓存，再做离线渲染；预览生成期间播放会重置到相同相对位置（若之前在播放则继续播放）。极长/高采样率曲目预览需要数秒。
- **AVAudioEngine 交互失败**：播放器使用 AVAudioSession `.playback`，蓝牙 A2DP/AirPlay 可用；来电、其他 App 抢占音频、蓝牙断开时系统可能中断音频会话，本应用不自动恢复播放。
- **后台导出不保证继续**：Info.plist 仅声明 `audio` 后台模式用于播放；长导出或批处理运行时若切到后台，iOS 可能在数秒后挂起应用导致导出暂停/失败。请保持 App 在前台并连接电源；当前没有本地通知提醒完成。
- **A/B 节点切换微小间隙**：`setMode` 通过停止当前节点、从同一帧启动另一节点实现；理论上存在极短的调度间隙，但时间戳与帧位置保持一致，不改变片段起点。未在真机扬声器上客观测量切换瞬间的声学连续性。

## 5. 性能与功能范围

- **单线程顺序处理**：DSP 为纯 Swift 逐样本/逐块处理，没有 vDSP 加速或多核并行；导出速度通常明显快于实时（具体取决于设备与时长），但长音频（小时级）与高采样率会较慢。Batch 为顺序处理，不是并行队列。
- **批处理状态不持久化**：队列保存在内存中，应用被系统回收后队列会清空；中间文件仍留在 `BassBoost Imports` / `Exports` 中，可手动在 Files 清理。目前没有“历史导出列表”或“清理缓存”按钮。
- **删除导入文件**：当前没有队列外的导入历史管理界面；多次导入会在 `Documents/BassBoost Imports` 中累计文件（每个文件带唯一短后缀）。可在 Files App 中手动清理。
- **预设自定义保存**：7 个工厂预设不可覆盖，Advanced DSP 的手动修改不会保存为新的具名预设；切换预设或点击 Reset 会丢弃手动修改。
- **预设中心**：Primary Bell 的界面中心范围为 30–80 Hz；虽然 `DSPParameters.sanitized` 允许 25–180 Hz，Home 中心旋钮与 `setCenterFrequency` 会钳制在 30–80 Hz 研究范围。
- **Waveform Lab 为“仅波形阶段”**：Advanced DSP → Wave 的对照表不包含 EQ、谐波激励、压缩与限制器；它与整链听感不是同一个实验。表中 drive 为当前值、wet 固定 100%，不随 mix 变化。
- **Lab 对比耗时**：Excursion Lab 每次运行 5 个方案（含完整整链、分析、THD 谐波估计），2.5 秒 44.1 kHz 探针通常需数秒，期间界面显示进度指示但不能单独中断；再次点击会等当前完成后开始。
- **Lab 报告不嵌入 PCM**：为控制体积，保存的 JSON/CSV 只含参数与数字指标，不能回放原始探针音频；需要听感对比请在应用内回放，或用 Advanced DSP 导出测试素材。
- **UI 依赖**：主要在 iPhone 竖屏布局上设计；iPad 使用同一布局（会拉伸），未针对 iPad 横屏做专门多栏适配；最低 iOS 16。
- **中文界面**：自 v1.2.0 起应用显示名称为「低音增强」，主页标题为「低音增强 / BASS BOOST · 最大视觉冲程版」，UI、预设名称/说明、错误与状态文案、实验室与导出/批量流程均为简体中文（`CFBundleDevelopmentRegion=zh-Hans`）。DSP、EQ、RMS、THD、dBFS、A/B 等专业缩写按音频行业惯例保留；预设内部 ID（如 `maximum-excursion`）仍为英文以保证参数与测试兼容。

## 6. 尚未完成的验证

- 未在真实 **小米音响 Pro / Xiaomi Sound Party 50W** 硬件上进行声压、频响或振膜位移测量；所有关于目标音箱的听感与 45 Hz 观察均来自开发者主观描述。
- 未在真机 iPhone 上人工完整跑过 UI 流程（CI 仅能在 iOS 模拟器上编译并运行自动化测试）；SwiftUI 布局在真机刘海/灵动岛安全区、动态字体与深色模式下的实际显示效果需安装后确认。
- 未用真实 Apple 签名凭据测试 Release 自动签名/导出；当前交付的 IPA 签名状态以 Release 附件 `build-status.md` 为准。
- 未测试 M4A (ALAC) 输入文件；理论上由 AVFoundation 解码，但当前自动化只覆盖 AAC 编码的 M4A。MP3/AAC/AIFF 输入未加入自动化夹具测试，仅与 M4A/WAV/FLAC/OGG 共用同一 `AVAudioFileReader` 路径。