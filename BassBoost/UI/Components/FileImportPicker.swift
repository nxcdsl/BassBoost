import SwiftUI
import UIKit
import UniformTypeIdentifiers
import os

/// Every audio type the app can decode. Shared by the picker and the UI copy.
enum AudioImportTypes {
    static var supported: [UTType] {
        var types: [UTType] = [.audio, .mpeg4Audio]
        for ext in ["m4a", "aac", "mp3", "wav", "flac", "aif", "aiff", "ogg", "oga"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }
}

/// Presents `UIDocumentPickerViewController` in copy mode directly from UIKit.
///
/// Why not SwiftUI's `.fileImporter`:
/// 1. `.fileImporter` maps to the picker's *open in place* configuration. The URL it
///    hands back is security-scoped and can point at an iCloud / third-party File
///    Provider item that is not downloaded yet, so the copy fails on a real device
///    even though the picker closes normally.
/// 2. Its completion handler lives inside SwiftUI's presentation state machine, which
///    is torn down and rebuilt on every re-render of the view that owns the modifier.
///    `StudioModel` forwards `PlayerController.objectWillChange`, and the player
///    publishes `currentTime` on a 20 Hz timer, so the whole `RootView` re-renders
///    several times per second while audio plays. On device the picker therefore
///    regularly dismissed with its completion dropped: the sheet closed, nothing was
///    imported, no error either.
///
/// Opening the controller ourselves with `asCopy: true` keeps the delegate callback
/// out of SwiftUI entirely, and asks the system to place a plain readable copy inside
/// our own sandbox (`Documents/Inbox`) that needs no sandbox extension at all.
final class FileImportCoordinator: NSObject, UIDocumentPickerDelegate {
    static let shared = FileImportCoordinator()

    private static let log = Logger(subsystem: "com.bassboost.app", category: "import")

    private var onPick: (([URL]) -> Void)?
    private var isPresenting = false

    func present(allowsMultipleSelection: Bool, onPick: @escaping ([URL]) -> Void) {
        guard let presenter = Self.topViewController() else {
            Self.log.error("No foreground window available to present the document picker")
            DispatchQueue.main.async { onPick([]) }
            return
        }
        // A picker already on screen owns the delegate, so ignore a second request. If
        // the previous presentation never called back, clear the stale flag so the next
        // tap still opens a picker.
        if isPresenting {
            if presenter is UIDocumentPickerViewController { return }
            isPresenting = false
        }

        self.onPick = onPick
        isPresenting = true

        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: AudioImportTypes.supported,
            asCopy: true
        )
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = self
        // A picker presented as a popover on iPad requires an anchor; a form sheet
        // avoids that failure and looks identical on iPhone.
        picker.modalPresentationStyle = .formSheet

        presenter.present(picker, animated: true)
        Self.log.info("Presented document picker (multiple: \(allowsMultipleSelection, privacy: .public), asCopy: true)")
    }

    // MARK: - UIDocumentPickerDelegate

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        isPresenting = false
        let handler = onPick
        onPick = nil
        Self.log.info("Picker returned \(urls.count, privacy: .public) URL(s)")
        handler?(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        isPresenting = false
        onPick = nil
        Self.log.info("Picker cancelled by the user")
    }

    // MARK: - Presentation anchor

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = activeScene?.windows.first(where: { $0.isKeyWindow }) ?? activeScene?.windows.first,
              var top = window.rootViewController else {
            return nil
        }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}
