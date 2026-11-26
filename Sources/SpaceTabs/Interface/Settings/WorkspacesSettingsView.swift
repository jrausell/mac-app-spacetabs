import SpaceTabsCore
import SwiftUI

/// The same monitors and desktops as the status panel, with room for every monitor side by side.
struct WorkspacesSettingsView: View {
    private let localization = AppLocalization.shared
    @Bindable var model: AppModel

    var body: some View {
        let _ = localization.language
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hierarchy
                MonitorsSection(
                    overview: model.desktopOverview,
                    profiles: model.preferences.profiles.map { ProfileChoice(id: $0.id, name: $0.name) },
                    wide: true, editing: model.workspaceID,
                    select: { _ = model.sendToManager(.selectWorkspace($0)) }
                ) { action, display, desktop in
                    _ = model.sendToManager(.desktop(action, display, desktop))
                }
                Text(
                    L10n.tr(
                        "Click a workspace to edit its apps, design and profile on the other pages. Add or remove desktops in Mission Control."
                    )
                )
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(24).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .onAppear { _ = model.sendToManager(.refreshDesktops) }
    }

    /// Monitor › Desktop › Workspace › Profile: each level belongs to exactly one of the previous.
    private var hierarchy: some View {
        HStack(spacing: 6) {
            step("display", L10n.tr("Monitor"))
            chevron
            step("square.on.square", L10n.tr("Desktop"))
            chevron
            step("rectangle.split.2x1", L10n.tr("Workspace"))
            chevron
            step("rectangle.stack", L10n.tr("Profile"))
            Spacer(minLength: 0)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
    }

    private func step(_ symbol: String, _ title: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color.primary.opacity(0.05), in: Capsule())
    }
}
