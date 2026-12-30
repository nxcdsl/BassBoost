import SwiftUI

struct RootView: View {
    @EnvironmentObject private var studio: StudioModel

    var body: some View {
        ZStack(alignment: .bottom) {
            AuroraBackground()

            Group {
                switch studio.selectedTab {
                case .home:
                    HomeView()
                case .dsp:
                    AdvancedDSPView()
                case .lab:
                    ExcursionLabView()
                case .presets:
                    PresetManagerView()
                case .batch:
                    BatchView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)

            bottomNavigation
        }
        .preferredColorScheme(.dark)
        .tint(studio.selectedPresetAccent)
        .onAppear {
            studio.refreshStoredFiles()
        }
        .sheet(isPresented: $studio.showExportSheet) {
            ExportSheet()
                .environmentObject(studio)
                .preferredColorScheme(.dark)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .alert(
            "低音增强",
            isPresented: Binding(
                get: { studio.alertMessage != nil },
                set: { if !$0 { studio.alertMessage = nil } }
            )
        ) {
            Button("好", role: .cancel) { studio.alertMessage = nil }
        } message: {
            Text(studio.alertMessage ?? "")
        }
    }

    private var bottomNavigation: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                let selected = studio.selectedTab == tab
                Button {
                    guard studio.selectedTab != tab else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        studio.selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if selected {
                                Capsule()
                                    .fill(studio.selectedPresetAccent.opacity(0.20))
                                    .frame(width: 44, height: 26)
                                    .overlay(Capsule().stroke(studio.selectedPresetAccent.opacity(0.35), lineWidth: 0.8))
                            }
                            Image(systemName: tab.icon)
                                .font(.system(size: 16, weight: selected ? .bold : .medium))
                                .foregroundStyle(selected ? Color.white : BBColor.textTertiary)
                        }
                        .frame(height: 28)
                        Text(tab.title)
                            .font(.bbCaption(9.5))
                            .foregroundStyle(selected ? studio.selectedPresetAccent : BBColor.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 5)
        .padding(.bottom, 4)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: 0x0B0E16).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(
                            LinearGradient(colors: [studio.selectedPresetAccent.opacity(0.34), Color.white.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1
                        )
                )
                .shadow(color: .black.opacity(0.6), radius: 22, y: 10)
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
    }
}