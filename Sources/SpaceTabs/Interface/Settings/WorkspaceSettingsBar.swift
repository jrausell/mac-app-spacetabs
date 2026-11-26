import AppKit
import SpaceTabsCore
import SwiftUI

/// Chooses which workspace the other Settings pages edit. Workspaces are created, opened,
/// moved and deleted only per desktop, on the Monitors and Desktops page.
struct WorkspaceSettingsBar: View {
    private let localization = AppLocalization.shared
    @Bindable var model: AppModel
    let manage: () -> Void
    @State private var renameTarget: WorkspaceSummary?
    var body: some View {
        let _ = localization.language
        HStack(spacing: 10) {
            Text(L10n.tr("Editing")).font(.callout).foregroundStyle(.secondary)
            Picker(
                L10n.tr("Workspace"),
                selection: Binding(
                    get: { model.workspaceID },
                    set: { if let id = $0 { _ = model.sendToManager(.selectWorkspace(id)) } }
                )
            ) {
                ForEach(model.workspaceSummaries) { summary in
                    Text(label(summary)).tag(Optional(summary.id))
                }
            }
            .labelsHidden().frame(maxWidth: 420)
            Button {
                renameTarget = model.workspaceSummaries.first { $0.id == model.workspaceID }
            } label: {
                Image(systemName: "pencil")
            }.help(L10n.tr("Rename Workspace")).accessibilityLabel(L10n.tr("Rename Workspace"))
                .disabled(model.workspaceID == nil || model.configurationBlocked || model.terminating)
            Spacer()
            if !model.workspaceDesktopAvailable {
                Label(L10n.tr("Not on this desktop"), systemImage: "moon.zzz")
                    .font(.caption).foregroundStyle(.secondary)
                    .help(L10n.tr("Go to this workspace’s desktop to arrange its windows."))
            }
            Button(L10n.tr("Monitors and Desktops…"), action: manage)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .sheet(item: $renameTarget) { workspace in
            RenameSetupSheet(title: L10n.tr("Rename Workspace"), name: workspace.name) {
                _ = model.sendToManager(.renameWorkspace(workspace.id, $0))
            }
        }
    }

    /// “Name — Monitor · Desktop N”, so the picker says where each workspace lives.
    private func label(_ summary: WorkspaceSummary) -> String {
        for monitor in model.desktopOverview.monitors {
            if let desktop = monitor.desktops?.first(where: { $0.workspace?.id == summary.id }) {
                return "\(summary.name) — \(monitor.name) · " + L10n.tr("Desktop \(desktop.number)")
            }
        }
        return "\(summary.name) — " + L10n.tr("Without a Desktop")
    }
}
