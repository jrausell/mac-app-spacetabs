import AppKit
import SpaceTabsCore
import SwiftUI

/// Explains why SpaceTabs would like Screen Recording access before macOS asks.
/// It never takes focus, and any answer is final: Settings offers it later.
@MainActor final class PreviewsPermissionPanel {
    private var panel: NSPanel?

    func showIfNeeded() {
        guard panel == nil, !PermissionService.previewsOffered, !PermissionService.windowPreviewsAllowed else { return }
        let content = NSHostingView(
            rootView: PreviewsPermissionView { [weak self] accepted in
                PermissionService.previewsOffered = true
                self?.panel?.close()
                self?.panel = nil
                if accepted { PermissionService.requestWindowPreviews() }
            })
        // The empty title bar must not push the content down.
        content.safeAreaRegions = []
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: content.fittingSize),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace]
        panel.contentView = content
        panel.center()
        panel.orderFrontRegardless()
        self.panel = panel
    }
}

struct PreviewsPermissionView: View {
    private let localization = AppLocalization.shared
    let answer: (Bool) -> Void

    var body: some View {
        let _ = localization.language
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text(L10n.tr("See your real windows in the carousel")).font(.title2.weight(.semibold))
            Text(
                L10n.tr(
                    "The carousel slides your open windows past, one by one. To show what is in them while they move, SpaceTabs needs a picture of each window, and macOS calls that Screen Recording."
                )
            )
            .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 9) {
                Label(L10n.tr("Pictures are only taken while the carousel is open."), systemImage: "camera.viewfinder")
                Label(L10n.tr("They stay in memory and are never saved or sent."), systemImage: "lock.shield")
                Label(
                    L10n.tr("It is optional. Without it, you see an outline of each app with its icon and name."),
                    systemImage: "macwindow")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(
                L10n.tr(
                    "macOS will ask you next, and may ask you to reopen SpaceTabs. You can change this in Settings.")
            )
            .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(L10n.tr("Not Now")) { answer(false) }
                Spacer()
                // The panel never becomes key, which would leave a prominent button grey.
                Button {
                    answer(true)
                } label: {
                    Text(L10n.tr("Continue")).fontWeight(.medium).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 7)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .controlSize(.large)
            .padding(.top, 2)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 30, leading: 28, bottom: 22, trailing: 28))
        .frame(width: 460)
    }
}
