import SwiftUI
import UIKit
import BassBoostCore

// MARK: - Background

struct AuroraBackground: View {
    var body: some View {
        ZStack {
            BBColor.background
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [BBColor.violet.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.55))
                        .frame(width: geo.size.width * 1.1, height: geo.size.width * 1.1)
                        .offset(x: -geo.size.width * 0.35, y: -geo.size.height * 0.32)
                        .blur(radius: 30)
                    Circle()
                        .fill(RadialGradient(colors: [BBColor.orange.opacity(0.12), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.42))
                        .frame(width: geo.size.width * 0.9, height: geo.size.width * 0.9)
                        .offset(x: geo.size.width * 0.5, y: geo.size.height * 0.18)
                        .blur(radius: 24)
                    Canvas { context, size in
                        var path = Path()
                        let step: CGFloat = 28
                        var x: CGFloat = 0
                        while x <= size.width {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: size.height))
                            x += step
                        }
                        var y: CGFloat = 0
                        while y <= size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                            y += step
                        }
                        context.stroke(path, with: .color(.white.opacity(0.022)), lineWidth: 0.5)
                    }
                }
            }
            LinearGradient(
                colors: [BBColor.background.opacity(0.15), .clear, BBColor.background.opacity(0.92)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Cards & headers

struct GlassCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 22
    var strokeColor: Color = BBColor.stroke

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(LinearGradient.bbCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Color.white.opacity(0.13), strokeColor.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 10)
    }
}

extension View {
    func glassCard(padding: CGFloat = 16, cornerRadius: CGFloat = 22, strokeColor: Color = BBColor.stroke) -> some View {
        modifier(GlassCardModifier(padding: padding, cornerRadius: cornerRadius, strokeColor: strokeColor))
    }
}

struct SectionHeader: View {
    let eyebrow: String
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(eyebrow.uppercased())
                    .font(.bbCaption(10))
                    .tracking(1.8)
                    .foregroundStyle(BBColor.textTertiary)
                Text(title)
                    .font(.bbHeading(19))
                    .foregroundStyle(BBColor.textPrimary)
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.bbMono(11, weight: .medium))
                    .foregroundStyle(BBColor.textSecondary)
            }
        }
    }
}

struct StatusBadge: View {
    let text: String
    var color: Color = BBColor.violet
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
            }
            Text(text.uppercased())
                .font(.bbCaption(9))
                .tracking(1.1)
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.13), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.3), lineWidth: 0.8))
    }
}

struct MetricTile: View {
    let label: String
    let value: String
    var unit: String? = nil
    var accent: Color = BBColor.textPrimary
    var icon: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(accent.opacity(0.9))
                }
                Text(label.uppercased())
                    .font(.bbCaption(9))
                    .tracking(1.0)
                    .foregroundStyle(BBColor.textTertiary)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.bbMono(19))
                    .foregroundStyle(accent)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                if let unit {
                    Text(unit)
                        .font(.bbCaption(10))
                        .foregroundStyle(BBColor.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(BBColor.stroke, lineWidth: 1))
    }
}

// MARK: - Sliders and knobs

struct ValueSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.1
    var accent: Color = BBColor.violet
    var valueText: String? = nil
    var icon: String? = nil
    var compact: Bool = false

    private func snapped(_ raw: Double) -> Double {
        let clamped = raw.clamped(to: range)
        if step <= 0 { return clamped }
        let steps = ((clamped - range.lowerBound) / step).rounded()
        return (range.lowerBound + steps * step).clamped(to: range)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 14)
                }
                Text(label)
                    .font(.bbBody(compact ? 12 : 13))
                    .foregroundStyle(BBColor.textSecondary)
                Spacer()
                Text(valueText ?? String(format: "%.2f", value))
                    .font(.bbMono(compact ? 11 : 12))
                    .foregroundStyle(BBColor.textPrimary)
            }
            GeometryReader { geo in
                let span = max(range.upperBound - range.lowerBound, 0.0001)
                let fraction = CGFloat(((value - range.lowerBound) / span).clamped(to: 0 ... 1))
                let knobSize: CGFloat = compact ? 14 : 18
                let trackHeight: CGFloat = compact ? 4 : 6
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(BBColor.surfaceSoft)
                        .frame(height: trackHeight)
                    Capsule()
                        .fill(LinearGradient(colors: [accent.opacity(0.6), accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(knobSize, fraction * geo.size.width), height: trackHeight)
                        .shadow(color: accent.opacity(0.45), radius: 7)
                    Circle()
                        .fill(Color.white)
                        .frame(width: knobSize, height: knobSize)
                        .overlay(Circle().stroke(accent.opacity(0.9), lineWidth: 2))
                        .shadow(color: accent.opacity(0.65), radius: 8)
                        .offset(x: fraction * (geo.size.width - knobSize))
                }
                .frame(height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let x = drag.location.x.clamped(to: 0 ... geo.size.width)
                            let next = range.lowerBound + Double(x / geo.size.width) * span
                            value = snapped(next)
                        }
                )
            }
            .frame(height: compact ? 22 : 28)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(valueText ?? String(format: "%.2f", value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = snapped(value + step)
            case .decrement: value = snapped(value - step)
            @unknown default: break
            }
        }
    }
}

struct KnobView: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.1
    var accent: Color = BBColor.violet
    var size: CGFloat = 168
    var valueText: (Double) -> String
    var caption: String? = nil
    @State private var dragStartValue: Double?

    private var fraction: Double {
        ((value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001)).clamped(to: 0 ... 1)
    }

    private func snapped(_ raw: Double) -> Double {
        let c = raw.clamped(to: range)
        if step <= 0 { return c }
        return (range.lowerBound + ((c - range.lowerBound) / step).rounded() * step).clamped(to: range)
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Canvas { context, canvasSize in
                    let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                    let radius = min(canvasSize.width, canvasSize.height) / 2 - 19
                    let start = Angle.degrees(135.0)
                    let end = Angle.degrees(405.0)
                    let activeEnd = Angle.degrees(135.0 + 270.0 * fraction)
                    let tickCount = 20
                    let activeTickIndex = Int((fraction * Double(tickCount)).rounded())

                    // Tick marks
                    for i in 0 ... tickCount {
                        let angle: Double = (135.0 + 270.0 * Double(i) / Double(tickCount)) * Double.pi / 180.0
                        let major: Bool = (i % 5 == 0)
                        let inner: CGFloat = radius + 8.0
                        let outer: CGFloat = radius + (major ? 16.0 : 12.0)
                        let cosValue: CGFloat = CGFloat(cos(angle))
                        let sinValue: CGFloat = CGFloat(sin(angle))
                        var tick = Path()
                        tick.move(to: CGPoint(x: center.x + cosValue * inner, y: center.y + sinValue * inner))
                        tick.addLine(to: CGPoint(x: center.x + cosValue * outer, y: center.y + sinValue * outer))
                        let tickColor: Color
                        if i <= activeTickIndex {
                            tickColor = accent.opacity(major ? 0.9 : 0.55)
                        } else {
                            tickColor = Color.white.opacity(major ? 0.20 : 0.10)
                        }
                        let tickWidth: CGFloat = major ? 1.8 : 1.0
                        context.stroke(
                            tick,
                            with: .color(tickColor),
                            style: StrokeStyle(lineWidth: tickWidth, lineCap: .round)
                        )
                    }

                    var track = Path()
                    track.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
                    context.stroke(track, with: .color(Color.white.opacity(0.08)), style: StrokeStyle(lineWidth: 7, lineCap: .round))

                    if fraction > 0.002 {
                        var active = Path()
                        active.addArc(center: center, radius: radius, startAngle: start, endAngle: activeEnd, clockwise: false)
                        context.stroke(active, with: .color(accent), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        context.stroke(active, with: .color(accent.opacity(0.28)), style: StrokeStyle(lineWidth: 15, lineCap: .round))
                    }
                }
                .frame(width: size, height: size)

                Circle()
                    .fill(LinearGradient.bbKnob)
                    .frame(width: size * 0.62, height: size * 0.62)
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .overlay(Circle().stroke(accent.opacity(0.25), lineWidth: 1).padding(7))
                    .shadow(color: .black.opacity(0.7), radius: 14, x: 0, y: 8)
                    .overlay(
                        Capsule()
                            .fill(accent)
                            .frame(width: 3, height: size * 0.16)
                            .offset(y: -size * 0.16)
                            .shadow(color: accent, radius: 5)
                            .rotationEffect(.degrees(-135 + 270 * fraction))
                    )

                VStack(spacing: 2) {
                    Text(label.uppercased())
                        .font(.bbCaption(8))
                        .tracking(1.4)
                        .foregroundStyle(BBColor.textTertiary)
                    Text(valueText(value))
                        .font(.bbMono(size > 150 ? 24 : 19, weight: .bold))
                        .foregroundStyle(BBColor.textPrimary)
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    if let caption {
                        Text(caption)
                            .font(.bbCaption(9))
                            .foregroundStyle(BBColor.textSecondary)
                    }
                }
                .frame(width: size * 0.55)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if dragStartValue == nil { dragStartValue = value }
                        let startValue = dragStartValue ?? value
                        let span = range.upperBound - range.lowerBound
                        let delta = Double(-drag.translation.height + drag.translation.width * 0.35) / 180 * span
                        value = snapped(startValue + delta)
                    }
                    .onEnded { _ in dragStartValue = nil }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(valueText(value))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = snapped(value + step)
                case .decrement: value = snapped(value - step)
                @unknown default: break
                }
            }
        }
    }
}

// MARK: - Spectrum & audio visuals

struct SpectrumCanvas: View {
    let bars: [Float]
    var accent: Color = BBColor.violet
    var secondary: Color = BBColor.orange
    var height: CGFloat = 132
    var showFloor: Bool = true

    private let displayCount = 24

    var body: some View {
        Canvas { context, size in
            let count = displayCount
            let side: CGFloat = 2
            let gap: CGFloat = max(2, (size.width - side * 2) / CGFloat(count) * 0.34)
            let barWidth = (size.width - side * 2 - gap * CGFloat(count - 1)) / CGFloat(count)
            let baseY = size.height - 4
            let usableHeight = size.height - 22

            if showFloor {
                for line in 1 ... 3 {
                    let y = 8 + usableHeight * CGFloat(line) / 4
                    var path = Path()
                    path.move(to: CGPoint(x: side, y: y))
                    path.addLine(to: CGPoint(x: size.width - side, y: y))
                    context.stroke(path, with: .color(.white.opacity(0.045)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
                }
            }

            let values: [Float]
            if bars.isEmpty {
                values = Array(repeating: 0, count: count)
            } else if bars.count == count {
                values = bars
            } else {
                values = (0 ..< count).map { i in
                    let p = Double(i) / Double(max(count - 1, 1)) * Double(bars.count - 1)
                    let lo = Int(p)
                    let hi = min(bars.count - 1, lo + 1)
                    let t = Float(p - Double(lo))
                    return bars[lo] * (1 - t) + bars[hi] * t
                }
            }

            for i in 0 ..< count {
                let x = side + CGFloat(i) * (barWidth + gap)
                let raw = CGFloat(max(0, min(1, values[i])))
                let h = max(3, usableHeight * (0.04 + 0.96 * raw))
                let rect = CGRect(x: x, y: baseY - h, width: barWidth, height: h)
                let path = Path(roundedRect: rect, cornerRadius: min(barWidth / 2, 3.5))
                let isFocus = i >= 7 && i <= 10
                let topColor = (isFocus ? secondary.opacity(0.95) : accent).opacity(0.35 + 0.65 * Double(raw))
                let bottomColor = (isFocus ? secondary : accent).opacity(0.85)
                context.fill(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [bottomColor, topColor]),
                        startPoint: CGPoint(x: rect.midX, y: baseY),
                        endPoint: CGPoint(x: rect.midX, y: baseY - h)
                    )
                )
                // Peak cap
                let cap = CGRect(x: x, y: baseY - h - 4, width: barWidth, height: 2)
                context.fill(Path(roundedRect: cap, cornerRadius: 1), with: .color(topColor.opacity(raw > 0.03 ? 1 : 0.25)))
            }

            // Baseline
            var baseline = Path()
            baseline.move(to: CGPoint(x: side, y: baseY + 1))
            baseline.addLine(to: CGPoint(x: size.width - side, y: baseY + 1))
            context.stroke(baseline, with: .color(.white.opacity(0.10)), lineWidth: 1)
        }
        .frame(height: height)
        .drawingGroup()
        .accessibilityHidden(true)
    }
}

struct SpectrumPanel: View {
    let bars: [Float]
    let isLive: Bool
    let peakHz: Double
    let rmsDB: Double
    var accent: Color = BBColor.violet

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(isLive ? BBColor.green : BBColor.textTertiary)
                        .frame(width: 6, height: 6)
                        .shadow(color: isLive ? BBColor.green : .clear, radius: 4)
                    Text(isLive ? "LIVE SPECTRUM · PLAYBACK" : "AVERAGE SPECTRUM · LOADED FILE")
                        .font(.bbCaption(9))
                        .tracking(1.3)
                        .foregroundStyle(BBColor.textSecondary)
                }
                Spacer()
                Text("20–180 Hz")
                    .font(.bbMono(10, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
            }

            SpectrumCanvas(bars: bars, accent: accent, secondary: BBColor.orange, height: 138)

            HStack {
                Text("20")
                Spacer()
                Text("30")
                Spacer()
                Text("45")
                    .foregroundStyle(BBColor.orange)
                Spacer()
                Text("80")
                Spacer()
                Text("120")
                Spacer()
                Text("180 Hz")
            }
            .font(.bbMono(9, weight: .medium))
            .foregroundStyle(BBColor.textTertiary)

            HStack(spacing: 14) {
                Label(isLive ? "Peak \(BBFormat.hz(peakHz))" : "Fundamental \(BBFormat.hzDecimal(peakHz))", systemImage: "waveform.path.ecg")
                Spacer()
                Text("RMS \(BBFormat.dbNumber(rmsDB)) dBFS")
            }
            .font(.bbMono(10, weight: .medium))
            .foregroundStyle(BBColor.textSecondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x121522), Color(hex: 0x090B11)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(LinearGradient(colors: [accent.opacity(0.32), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.10), radius: 24, y: 10)
    }
}

struct HarmonicBarsView: View {
    let harmonics: [HarmonicComponent]
    var accent: Color = BBColor.violet

    var body: some View {
        VStack(spacing: 8) {
            ForEach(harmonics.prefix(6)) { harmonic in
                HStack(spacing: 9) {
                    Text(harmonic.label)
                        .font(.bbMono(10))
                        .foregroundStyle(harmonic.order == 1 ? BBColor.textPrimary : BBColor.textSecondary)
                        .frame(width: 24, alignment: .leading)
                    Text(BBFormat.hz(harmonic.frequencyHz))
                        .font(.bbMono(9, weight: .medium))
                        .foregroundStyle(BBColor.textTertiary)
                        .frame(width: 54, alignment: .leading)
                    GeometryReader { geo in
                        let level = ((harmonic.relativeDB + 60) / 60).clamped(to: 0 ... 1)
                        ZStack(alignment: .leading) {
                            Capsule().fill(BBColor.surfaceSoft)
                            Capsule()
                                .fill(harmonic.order == 1 ? accent : (harmonic.order <= 3 ? BBColor.orange : BBColor.cyan.opacity(0.8)))
                                .frame(width: max(3, geo.size.width * CGFloat(level)))
                                .shadow(color: (harmonic.order == 1 ? accent : BBColor.orange).opacity(0.35), radius: 4)
                        }
                    }
                    .frame(height: 6)
                    Text(harmonic.order == 1 ? "0.0" : String(format: "%.1f", harmonic.relativeDB))
                        .font(.bbMono(9, weight: .medium))
                        .foregroundStyle(BBColor.textSecondary)
                        .frame(width: 34, alignment: .trailing)
                }
                .frame(height: 18)
            }
        }
    }
}

struct WaveformCanvas: View {
    let samples: [Float]
    var accent: Color = BBColor.orange
    var lineWidth: CGFloat = 1.6
    var showCenterLine: Bool = true

    var body: some View {
        Canvas { context, size in
            if showCenterLine {
                var mid = Path()
                mid.move(to: CGPoint(x: 0, y: size.height / 2))
                mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(mid, with: .color(.white.opacity(0.08)), lineWidth: 0.7)
            }
            guard !samples.isEmpty else { return }
            let points = min(Int(size.width * 1.5), 420)
            var peak: Float = 0.001
            for s in samples where s.isFinite { peak = max(peak, abs(s)) }
            var path = Path()
            for i in 0 ..< points {
                let start = Int(Double(i) / Double(points) * Double(samples.count))
                let end = max(start + 1, Int(Double(i + 1) / Double(points) * Double(samples.count)))
                var localPeak: Float = 0
                for j in start ..< min(end, samples.count) {
                    if samples[j].isFinite { localPeak = max(localPeak, abs(samples[j])) }
                }
                let normalized = CGFloat(localPeak / peak)
                let half = size.height * 0.42 * normalized
                let x = CGFloat(i) / CGFloat(max(points - 1, 1)) * size.width
                path.move(to: CGPoint(x: x, y: size.height / 2 - half))
                path.addLine(to: CGPoint(x: x, y: size.height / 2 + half))
            }
            context.stroke(path, with: .color(accent.opacity(0.9)), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Real magnitude response of the active HPF, low shelf, bell and bell-2
/// filters computed from their biquad coefficients. Displayed 20–500 Hz.
struct EQCurveView: View {
    let parameters: DSPParameters
    var sampleRate: Double = 44100
    var accent: Color = BBColor.violet

    private func magnitudeDB(at frequency: Double) -> Double {
        let p = parameters
        var filters: [Biquad] = []
        if p.highPassEnabled {
            filters.append(Biquad.highPass(frequency: p.highPassFrequency, sampleRate: sampleRate, q: p.highPassQ))
            filters.append(Biquad.highPass(frequency: p.highPassFrequency, sampleRate: sampleRate, q: p.highPassQ))
        }
        if p.lowShelfEnabled, abs(p.lowShelfGainDB) > 0.001 {
            filters.append(Biquad.lowShelf(frequency: p.lowShelfFrequency, sampleRate: sampleRate, gainDB: p.lowShelfGainDB, slope: p.lowShelfSlope))
        }
        if p.bellEnabled, abs(p.bellGainDB) > 0.001 {
            filters.append(Biquad.peaking(frequency: p.bellFrequency, sampleRate: sampleRate, gainDB: p.bellGainDB, q: p.bellQ))
        }
        if p.bell2Enabled, abs(p.bell2GainDB) > 0.001 {
            filters.append(Biquad.peaking(frequency: p.bell2Frequency, sampleRate: sampleRate, gainDB: p.bell2GainDB, q: p.bell2Q))
        }
        guard !filters.isEmpty else { return 0 }
        let w = 2 * Double.pi * frequency / max(sampleRate, 8000)
        let cosW = cos(w), cos2W = cos(2 * w)
        let sinW = sin(w), sin2W = sin(2 * w)
        var total = 1.0
        for f in filters {
            let nr = f.b0 + f.b1 * cosW + f.b2 * cos2W
            let ni = -(f.b1 * sinW + f.b2 * sin2W)
            let dr = 1 + f.a1 * cosW + f.a2 * cos2W
            let di = -(f.a1 * sinW + f.a2 * sin2W)
            let num = sqrt(nr * nr + ni * ni)
            let den = sqrt(dr * dr + di * di)
            total *= num / max(den, 1e-12)
        }
        return 20 * log10(max(total, 1e-9))
    }

    var body: some View {
        Canvas { context, size in
            let left: CGFloat = 28
            let right: CGFloat = 8
            let top: CGFloat = 10
            let bottom: CGFloat = 18
            let plotW = size.width - left - right
            let plotH = size.height - top - bottom
            let minF = log(20.0), maxF = log(500.0)
            let dbRange = 15.0

            func y(forDB db: Double) -> CGFloat {
                top + plotH * CGFloat((0.5 - db / (2 * dbRange)).clamped(to: 0 ... 1))
            }
            func x(forFreq f: Double) -> CGFloat {
                left + plotW * CGFloat((log(f) - minF) / (maxF - minF))
            }

            // dB grid
            for db in [-12.0, -6.0, 0.0, 6.0, 12.0] {
                let yy = y(forDB: db)
                var line = Path()
                line.move(to: CGPoint(x: left, y: yy))
                line.addLine(to: CGPoint(x: size.width - right, y: yy))
                context.stroke(line, with: .color(.white.opacity(db == 0 ? 0.16 : 0.06)), style: StrokeStyle(lineWidth: db == 0 ? 1 : 0.6, dash: db == 0 ? [] : [2, 4]))
                let label = Text(db == 0 ? "0" : String(format: "%+.0f", db))
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(BBColor.textTertiary)
                context.draw(label, at: CGPoint(x: 12, y: yy), anchor: .center)
            }

            // Frequency ticks
            for f in [20.0, 30.0, 45.0, 65.0, 100.0, 200.0, 500.0] {
                let xx = x(forFreq: f)
                var line = Path()
                line.move(to: CGPoint(x: xx, y: top))
                line.addLine(to: CGPoint(x: xx, y: top + plotH))
                context.stroke(line, with: .color(f == 45 ? BBColor.orange.opacity(0.22) : .white.opacity(0.04)), lineWidth: 0.7)
                let label = Text(f >= 100 ? String(format: "%.0f", f) : String(format: "%.0f", f))
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(f == 45 ? BBColor.orange.opacity(0.9) : BBColor.textTertiary)
                context.draw(label, at: CGPoint(x: xx, y: size.height - 7), anchor: .center)
            }

            // Response curve
            var curve = Path()
            var fill = Path()
            let steps = 180
            for i in 0 ... steps {
                let u = Double(i) / Double(steps)
                let freq = exp(minF + u * (maxF - minF))
                let db = magnitudeDB(at: freq)
                let p = CGPoint(x: x(forFreq: freq), y: y(forDB: db))
                if i == 0 {
                    curve.move(to: p)
                    fill.move(to: CGPoint(x: p.x, y: y(forDB: 0)))
                    fill.addLine(to: p)
                } else {
                    curve.addLine(to: p)
                    fill.addLine(to: p)
                }
            }
            fill.addLine(to: CGPoint(x: size.width - right, y: y(forDB: 0)))
            fill.closeSubpath()
            context.fill(fill, with: .linearGradient(Gradient(colors: [accent.opacity(0.28), accent.opacity(0.02)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + plotH)))
            context.stroke(curve, with: .color(accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            context.stroke(curve, with: .color(accent.opacity(0.25)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))

            // 45 Hz focus marker on the curve
            let markerFreq = parameters.bellEnabled ? parameters.bellFrequency : 45
            let markerDB = magnitudeDB(at: markerFreq)
            let marker = CGPoint(x: x(forFreq: markerFreq), y: y(forDB: markerDB))
            context.fill(Path(ellipseIn: CGRect(x: marker.x - 4, y: marker.y - 4, width: 8, height: 8)), with: .color(BBColor.orange))
            context.stroke(Path(ellipseIn: CGRect(x: marker.x - 7, y: marker.y - 7, width: 14, height: 14)), with: .color(BBColor.orange.opacity(0.35)), lineWidth: 2)
        }
        .frame(height: 150)
        .accessibilityLabel("EQ magnitude response")
    }
}

// MARK: - Share sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Empty state

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(BBColor.violet)
                .frame(width: 62, height: 62)
                .background(BBColor.violet.opacity(0.12), in: Circle())
                .overlay(Circle().stroke(BBColor.violet.opacity(0.25), lineWidth: 1))
            Text(title)
                .font(.bbHeading(17))
                .foregroundStyle(BBColor.textPrimary)
            Text(message)
                .font(.bbBody(13))
                .foregroundStyle(BBColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PressureButtonStyle(tint: BBColor.violet, prominent: true))
                    .frame(maxWidth: 220)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 14)
    }
}