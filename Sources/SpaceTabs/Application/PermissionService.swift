import AppKit
import ApplicationServices

@MainActor
enum PermissionService {
    static var trusted: Bool { AXIsProcessTrusted() }

    // One user action opens one settings pane. Do not also issue the AX prompt:
    // it remains open until the user clicks its own Open Settings button.
    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }

    /// Screen Recording access. Only the carousel uses it, for in-memory window images.
    static var windowPreviewsAllowed: Bool { CGPreflightScreenCaptureAccess() }
    /// The user has answered the explanation shown at launch.
    static var previewsOffered: Bool {
        get { UserDefaults.standard.bool(forKey: "carousel.previewsOffered") }
        set { UserDefaults.standard.set(newValue, forKey: "carousel.previewsOffered") }
    }
    private static var previewsRequested = false

    static func requestWindowPreviews() {
        previewsOffered = true
        // The first request shows the macOS prompt and lists the app in System Settings.
        CGRequestScreenCaptureAccess()
        guard previewsRequested else {
            previewsRequested = true
            return
        }
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        else { return }
        NSWorkspace.shared.open(url)
    }

    static func revealCurrentApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}
