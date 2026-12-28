import Foundation
import SwiftUI
import BassBoostCore

@MainActor
final class StudioModel: ObservableObject {
    @Published var statusMessage = "Engine ready"
}

struct RootView: View {
    @EnvironmentObject private var studio: StudioModel

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(BBColor.violet)
                Text("BASS BOOST")
                    .font(.bbDisplay(30))
                    .foregroundStyle(BBColor.textPrimary)
                Text(studio.statusMessage)
                    .font(.bbBody(14))
                    .foregroundStyle(BBColor.textSecondary)
            }
        }
    }
}