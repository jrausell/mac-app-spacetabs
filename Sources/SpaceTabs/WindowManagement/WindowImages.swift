import AppKit
@preconcurrency import ScreenCaptureKit

/// Window images for the carousel. They stay in memory and are released with it.
/// Every call returns nil without Screen Recording access; callers show an icon instead.
@MainActor final class WindowImages {
    private var content: SCShareableContent?
    private let allowed = PermissionService.windowPreviewsAllowed

    func refresh() async {
        guard allowed else { return }
        content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    func window(_ number: UInt32?, maximumWidth: CGFloat) async -> CGImage? {
        guard let number, let window = content?.windows.first(where: { $0.windowID == number }),
            window.frame.width > 0, window.frame.height > 0
        else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = min(CGFloat(filter.pointPixelScale), maximumWidth / filter.contentRect.width)
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(filter.contentRect.width * scale))
        configuration.height = max(1, Int(filter.contentRect.height * scale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    /// The desktop behind the carousel, without SpaceTabs panels or the given window.
    func desktop(on displayID: CGDirectDisplayID, size: CGSize, excluding number: UInt32?) async -> CGImage? {
        guard let content, let display = content.displays.first(where: { $0.displayID == displayID })
        else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        let hidden = content.windows.filter { $0.windowID == number || $0.owningApplication?.processID == own }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(size.width)
        configuration.height = Int(size.height)
        configuration.showsCursor = false
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(display: display, excludingWindows: hidden), configuration: configuration)
    }
}
