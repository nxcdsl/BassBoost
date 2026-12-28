import SwiftUI

struct MiniActionButton: View {
    let title: String
    var icon: String? = nil
    var tint: Color = BBColor.electric
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 10, weight: .bold))
                }
                Text(title).font(.bbCaption(11)).lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(tint.opacity(0.13), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.32), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct ChipButton: View {
    let title: String
    var isSelected: Bool = false
    var tint: Color = BBColor.orange
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bbMono(11, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : BBColor.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(isSelected ? tint.opacity(0.85) : BBColor.surfaceHigh, in: Capsule())
                .overlay(Capsule().stroke(isSelected ? tint : BBColor.stroke, lineWidth: 0.9))
        }
        .buttonStyle(.plain)
    }
}

struct NoticeBanner: View {
    let text: String
    var icon: String = "info.circle"
    var tint: Color = BBColor.textSecondary

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.bbBody(11.5))
                .foregroundStyle(tint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.16), lineWidth: 0.8))
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var valueColor: Color = BBColor.textPrimary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.bbBody(12))
                .foregroundStyle(BBColor.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.bbMono(11, weight: .medium))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
    }
}

struct DeltaStat: View {
    let label: String
    let before: String
    let after: String
    var tint: Color = BBColor.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.bbCaption(8))
                .tracking(0.8)
                .foregroundStyle(BBColor.textTertiary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(before)
                    .font(.bbMono(10, weight: .medium))
                    .foregroundStyle(BBColor.textTertiary)
                Image(systemName: "arrow.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(BBColor.textTertiary)
                Text(after)
                    .font(.bbMono(12, weight: .bold))
                    .foregroundStyle(tint)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(BBColor.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BBColor.stroke, lineWidth: 0.8))
    }
}

struct SectionSpacer: View {
    var body: some View {
        Color.clear.frame(height: 2)
    }
}