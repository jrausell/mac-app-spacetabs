import AppKit
import SpaceTabsCore
import SwiftUI

struct DropNotice: View {
    private let localization = AppLocalization.shared
    let issue: DropIssue
    let width: CGFloat

    var body: some View {
        let _ = localization.language
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            Text(issue.message).font(.callout.weight(.medium))
                .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: width, alignment: .leading)
        .background(.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Keep the pointer clear and stay inside the destination display, even at a shared edge.
    static func frame(near point: CGPoint, size: CGSize, visible: CGRect) -> CGRect {
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let x = point.x + 16 + width <= visible.maxX ? point.x + 16 : point.x - 16 - width
        let y = point.y - 16 - height >= visible.minY ? point.y - 16 - height : point.y + 16
        return CGRect(
            x: min(max(x, visible.minX), visible.maxX - width),
            y: min(max(y, visible.minY), visible.maxY - height), width: width, height: height)
    }

    @MainActor static func present(_ issue: DropIssue, at point: CGPoint) -> DropFeedback.Dismiss {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return {} }
        let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let view = NSHostingView(rootView: DropNotice(issue: issue, width: min(320, visible.width)))
        let panel = NSPanel(
            contentRect: frame(near: point, size: view.fittingSize, visible: visible),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = view
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.setAccessibilityElement(false)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.managed, .fullScreenNone]
        panel.orderFrontRegardless()
        return { panel.orderOut(nil) }
    }
}
