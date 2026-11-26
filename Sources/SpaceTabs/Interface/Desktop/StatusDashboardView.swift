import SpaceTabsCore
import SwiftUI

/// A read-only presentation snapshot; menu rendering never discovers or moves windows.
struct WorkspaceMenuCard: Identifiable, Codable, Equatable, Sendable {
    let summary: WorkspaceSummary
    let template: LayoutTemplate
    let ratio: Double
    let rowRatio: Double
    let canRestore: Bool
    var id: UUID { summary.id }
}

/// Actions and state for the panel footer's More menu.
struct StatusPanelMoreActions {
    let paused: Bool
    let canTogglePause: Bool
    let canRelease: Bool
    let togglePause: () -> Void
    let reapply: () -> Void
    let release: () -> Void
    let desktopMenu: () -> Void
    let quit: () -> Void
}

/// The status item panel: header, Show Tabs, one card per monitor, and a footer.
struct StatusDashboardView: View {
    private let localization = AppLocalization.shared
    let monitors: MonitorsSection
    let shortcut: String
    let settings: () -> Void
    let howTo: () -> Void
    let showTabs: () -> Void
    let more: StatusPanelMoreActions

    var body: some View {
        let _ = localization.language
        VStack(alignment: .leading, spacing: 12) {
            header
            showTabsCard
            Text(L10n.tr("Monitors and Desktops"))
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.leading, 4).padding(.top, 2)
            monitors
            footer
        }
        .padding(12)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.split.2x1.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.85), Color.accentColor], startPoint: .top,
                        endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text("SpaceTabs").font(.system(size: 14, weight: .semibold))
                Text(more.paused ? L10n.tr("Paused") : L10n.tr("Your workspaces at a glance"))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            iconButton("questionmark.circle", L10n.tr("How To"), howTo)
            iconButton("gearshape", L10n.tr("Windows and Settings…"), settings)
        }
        .padding(.horizontal, 4).padding(.top, 2)
    }

    private func iconButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.borderless).foregroundStyle(.secondary).help(label).accessibilityLabel(label)
    }

    private var showTabsCard: some View {
        Button(action: showTabs) {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.on.rectangle").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.accentColor).frame(width: 30)
                Text(L10n.tr("Show Tabs")).font(.system(size: 13, weight: .medium))
                Spacer()
                Text(shortcut)
                    .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.07)))
        .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
    }

    private var footer: some View {
        HStack {
            Menu {
                Button(
                    more.paused ? L10n.tr("Resume on This Desktop") : L10n.tr("Pause and Restore Windows"),
                    action: more.togglePause
                ).disabled(!more.canTogglePause)
                Button(L10n.tr("Reapply Layout"), action: more.reapply)
                Button(L10n.tr("Release All Windows"), action: more.release).disabled(!more.canRelease)
                Divider()
                Button(L10n.tr("Manage Desktop Menu…"), action: more.desktopMenu)
            } label: {
                Text(L10n.tr("More Actions"))
            }
            .menuStyle(.borderlessButton).fixedSize()
            Spacer()
            Button(L10n.tr("Quit SpaceTabs"), action: more.quit).buttonStyle(.borderless)
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6).padding(.top, 2)
    }
}
