import AppKit
import SwiftUI

private final class StatusPanelWindow: NSPanel {
    var dismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismiss?() }
}

/// A non-activating panel under the status item, like the panels of other menu bar apps.
/// It never activates SpaceTabs, so opening it cannot trigger workspace presentation.
@MainActor final class StatusPanelController {
    private var panel: StatusPanelWindow?
    private var monitor: Any?
    private var anchor = CGPoint.zero
    private var screenFrame = CGRect.zero

    var isVisible: Bool { panel?.isVisible == true }

    func show(_ content: some View, below button: NSStatusBarButton) {
        close()
        guard let buttonWindow = button.window else { return }
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        screenFrame = screen?.visibleFrame ?? .zero
        anchor = CGPoint(x: buttonFrame.midX, y: buttonFrame.minY - 6)

        let panel = StatusPanelWindow(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.dismiss = { [weak self] in self?.close() }
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        let host = NSHostingView(
            rootView: content.onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
                self?.resize(to: size)
            })
        host.translatesAutoresizingMaskIntoConstraints = true
        host.autoresizingMask = [.width, .height]
        effect.addSubview(host)
        panel.contentView = effect
        self.panel = panel
        resize(to: host.fittingSize)
        host.frame = effect.bounds
        panel.makeKeyAndOrderFront(nil)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// Keeps the panel's top edge under the status item while the content grows or shrinks.
    private func resize(to size: CGSize) {
        guard let panel, size.width > 0, size.height > 0 else { return }
        let height = min(size.height, screenFrame.height - 12)
        var x = anchor.x - size.width / 2
        x = max(screenFrame.minX + 6, min(x, screenFrame.maxX - size.width - 6))
        panel.setFrame(CGRect(x: x, y: anchor.y - height, width: size.width, height: height), display: true)
    }

    func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
