import SwiftUI

@main
struct BassBoostApp: App {
    @StateObject private var studio = StudioModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(studio)
                .preferredColorScheme(.dark)
                .tint(BBColor.violet)
                .onOpenURL { url in
                    studio.handleOpenURLFromAnotherApp(url)
                }
        }
    }
}