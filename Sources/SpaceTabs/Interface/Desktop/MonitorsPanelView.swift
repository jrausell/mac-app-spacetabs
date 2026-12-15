import SpaceTabsCore
import SwiftUI

/// One macOS desktop. Built by the manager and shared with Settings as a value snapshot.
struct DesktopMenuCard: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let number: Int
    let workspace: WorkspaceMenuCard?
    /// True only when SpaceTabs can prove this desktop is the one shown on its monitor.
    let isCurrent: Bool
}

struct MonitorMenuCard: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let name: String
    let frame: CGRect
    let isMain: Bool
    /// Nil when macOS's desktop list could not be read for this monitor.
    let desktops: [DesktopMenuCard]?
    /// An open workspace on this monitor's current desktop whose desktop the user has not named yet.
    let unlinkedHere: WorkspaceSummary?
    var isPortrait: Bool { frame.height > frame.width }
    var current: DesktopMenuCard? { desktops?.first(where: \.isCurrent) }
}

/// Every monitor with its desktops, plus workspaces that lost their desktop and need a new one.
struct DesktopOverview: Codable, Equatable, Sendable {
    var monitors: [MonitorMenuCard] = []
    var unassigned: [WorkspaceSummary] = []
}

struct ProfileChoice: Identifiable {
    let id: UUID
    let name: String
}

struct WorkspaceDraft: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let display: String
    let desktop: String
    let monitorName: String
    let number: Int
    let portrait: Bool

    init?(overview: DesktopOverview, display: String, desktop: String) {
        guard let monitor = overview.monitors.first(where: { $0.id == display }),
            monitor.unlinkedHere == nil,
            let target = monitor.desktops?.first(where: { $0.id == desktop }),
            target.workspace == nil, monitor.current == nil || target.isCurrent
        else { return nil }
        id = UUID()
        self.display = display
        self.desktop = desktop
        monitorName = monitor.name
        number = target.number
        portrait = monitor.isPortrait
    }

    var initialTemplate: LayoutTemplate { portrait ? .twoRows : .twoColumns }

    func record(name: String, template: LayoutTemplate, screenID: String) -> WorkspaceRecord? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= PreferenceLimits.profileNameCharacters else { return nil }
        var record = WorkspaceRecord(
            name: trimmed, displayID: display,
            layout: PersistedLayout(ratio: template.defaultRatio, screenID: screenID, template: template))
        record.desktopID = desktop
        return record
    }
}

enum DesktopAction: Codable, Equatable, Sendable {
    /// Nil uses the Default profile.
    case create(profile: UUID?)
    case configure
    case cancelDraft(UUID)
    case createCustom(UUID, String, LayoutTemplate)
    case link(UUID)
    case show(UUID)
    case restore(UUID)
    case open(UUID)
    case changeProfile(UUID, profile: UUID?)
    case delete(UUID)
}

/// Waits for the user to confirm the desktop they are viewing; macOS does not report it.
private struct PendingAction: Equatable {
    let monitor: String
    let desktop: String
    let action: DesktopAction
}

/// One card per monitor and one row per desktop, used by the menu bar panel and by Settings.
/// Every workspace sits on one desktop and uses one profile; nothing is created elsewhere.
struct MonitorsSection: View {
    private let localization = AppLocalization.shared
    let overview: DesktopOverview
    let profiles: [ProfileChoice]
    /// Two columns of monitor cards in Settings; one column in the menu bar panel.
    var wide = false
    /// The workspace Settings is editing. Rows become selectable when `select` is set.
    var editing: UUID?
    var select: ((UUID) -> Void)?
    let perform: (DesktopAction, _ display: String, _ desktop: String?) -> Void
    @State private var pending: PendingAction?

    var body: some View {
        let _ = localization.language
        VStack(spacing: wide ? 16 : 10) {
            if wide {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 16, alignment: .top)]
                        + (overview.monitors.count > 1 ? [GridItem(.flexible(), alignment: .top)] : []),
                    spacing: 16
                ) {
                    ForEach(overview.monitors) { monitorCard($0) }
                }
            } else {
                ForEach(overview.monitors) { monitorCard($0) }
            }
            if !overview.unassigned.isEmpty { unassignedCard }
        }
    }

    // MARK: Cards

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.07)))
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
    }

    private func cardHeader(symbol: String, tint: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private func monitorCard(_ monitor: MonitorMenuCard) -> some View {
        card {
            cardHeader(
                symbol: monitor.isPortrait ? "rectangle.portrait" : "display", tint: .accentColor,
                title: monitor.name, subtitle: subtitle(monitor))
            if let unlinked = monitor.unlinkedHere { locateBanner(monitor, unlinked) }
            if let desktops = monitor.desktops {
                ForEach(desktops) { desktop in
                    Divider().padding(.leading, 52)
                    desktopRow(monitor, desktop)
                }
            } else {
                Divider().padding(.leading, 52)
                Text(L10n.tr("The list of desktops is unavailable."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
    }

    private func subtitle(_ monitor: MonitorMenuCard) -> String {
        var parts: [String] = []
        if monitor.isMain { parts.append(L10n.tr("Main display")) }
        parts.append(monitor.isPortrait ? L10n.tr("Portrait") : L10n.tr("Landscape"))
        if let count = monitor.desktops?.count {
            parts.append(count == 1 ? L10n.tr("1 desktop") : L10n.tr("\(count) desktops"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Desktop rows

    /// Marking the shown desktop only helps when the monitor has more than one.
    private func showsCurrent(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard) -> Bool {
        desktop.isCurrent && (monitor.desktops?.count ?? 0) > 1
    }

    private func desktopRow(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard) -> some View {
        let current = showsCurrent(monitor, desktop)
        let workspace = desktop.workspace?.summary
        let isEditing = workspace != nil && workspace?.id == editing && select != nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(desktop.number)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(current ? Color.white : .secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(current ? Color.accentColor : Color.primary.opacity(0.07)))
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L10n.tr("Desktop \(desktop.number)")).font(.system(size: 12, weight: .medium))
                        if current { capsule(L10n.tr("On screen"), tint: .accentColor) }
                        if isEditing { capsule(L10n.tr("Editing"), tint: .purple) }
                    }
                    detail(workspace)
                }
                Spacer(minLength: 6)
                trailing(monitor, desktop)
            }
            if let pending, pending.monitor == monitor.id, pending.desktop == desktop.id {
                confirmation(monitor, desktop, pending.action)
            } else if let note = note(monitor, desktop) {
                Text(note).font(.system(size: 10.5)).foregroundStyle(.secondary).padding(.leading, 40)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(isEditing ? Color.accentColor.opacity(0.07) : .clear)
        .contentShape(Rectangle())
        .onTapGesture { if let workspace, let select { select(workspace.id) } }
    }

    private func capsule(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(tint.opacity(0.13), in: Capsule())
    }

    private func profileName(_ id: UUID?) -> String {
        id.flatMap { id in profiles.first { $0.id == id }?.name } ?? L10n.tr("Default")
    }

    @ViewBuilder private func detail(_ summary: WorkspaceSummary?) -> some View {
        if let summary {
            let profile = profileName(summary.profileID)
            HStack(spacing: 5) {
                Circle().fill(summary.isOpen ? Color.green : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                Text(summary.name == profile ? summary.name : "\(summary.name) · \(profile)").lineLimit(1)
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
        } else {
            Text(L10n.tr("No workspace")).font(.system(size: 11)).foregroundStyle(.tertiary)
        }
    }

    /// The desktop the user is on, when SpaceTabs knows it and it is not this one.
    private func elsewhere(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard) -> Bool {
        guard let current = monitor.current else { return false }
        return current.id != desktop.id
    }

    private func note(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard) -> String? {
        guard let summary = desktop.workspace?.summary else {
            if monitor.unlinkedHere != nil { return nil }
            return elsewhere(monitor, desktop) ? L10n.tr("Go to this desktop to create a workspace on it.") : nil
        }
        if summary.isOpen && !summary.isHere { return L10n.tr("Open. Go to this desktop to use it.") }
        if !summary.isOpen && elsewhere(monitor, desktop) { return L10n.tr("Go to this desktop to open it.") }
        return nil
    }

    @ViewBuilder private func trailing(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard) -> some View {
        let away = elsewhere(monitor, desktop)
        if let card = desktop.workspace {
            let summary = card.summary
            HStack(spacing: 6) {
                if summary.isOpen && summary.isHere {
                    Button(L10n.tr("Show")) { perform(.show(summary.id), monitor.id, desktop.id) }
                        .buttonStyle(.bordered).controlSize(.small)
                } else if !summary.isOpen {
                    Button(L10n.tr("Open")) { request(monitor, desktop, .open(summary.id)) }
                        .buttonStyle(.bordered).controlSize(.small).disabled(away || monitor.unlinkedHere != nil)
                }
                Menu {
                    if summary.isOpen && summary.isHere {
                        Button(L10n.tr("Restore Layout")) { perform(.restore(summary.id), monitor.id, desktop.id) }
                            .disabled(!card.canRestore)
                        Menu(L10n.tr("Profile")) {
                            profileItems(current: summary.profileID, owner: summary.id) {
                                perform(.changeProfile(summary.id, profile: $0), monitor.id, desktop.id)
                            }
                        }
                        Divider()
                    }
                    Button(L10n.tr("Delete Workspace"), role: .destructive) {
                        perform(.delete(summary.id), monitor.id, desktop.id)
                    }
                    .disabled(summary.isOpen && !summary.isHere)
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 15))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        } else {
            Menu {
                Button(L10n.tr("New Workspace…")) { request(monitor, desktop, .configure) }
                Divider()
                Section(L10n.tr("Create with Profile")) {
                    profileItems(current: nil, owner: nil) { request(monitor, desktop, .create(profile: $0)) }
                }
            } label: {
                Label(L10n.tr("Create"), systemImage: "plus")
            }
            .menuStyle(.button).buttonStyle(.borderedProminent).controlSize(.small).fixedSize()
            // An open workspace without a desktop must be placed first; it may be on this desktop.
            .disabled(away || monitor.unlinkedHere != nil)
        }
    }

    /// Default first, then saved profiles. A profile used by another workspace cannot be chosen.
    @ViewBuilder private func profileItems(
        current: UUID?, owner: UUID?, choose: @escaping (UUID?) -> Void
    ) -> some View {
        choice(L10n.tr("Default"), checked: owner != nil && current == nil, usedBy: nil) { choose(nil) }
        if !profiles.isEmpty { Divider() }
        ForEach(profiles) { profile in
            let user = workspaces.first { $0.profileID == profile.id && $0.id != owner }
            choice(profile.name, checked: owner != nil && profile.id == current, usedBy: user?.name) {
                choose(profile.id)
            }
        }
    }

    private var workspaces: [WorkspaceSummary] {
        overview.monitors.flatMap { monitor in
            (monitor.desktops ?? []).compactMap { $0.workspace?.summary } + [monitor.unlinkedHere].compactMap { $0 }
        } + overview.unassigned
    }

    private func choice(_ title: String, checked: Bool, usedBy: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if checked {
                Label(title, systemImage: "checkmark")
            } else if let usedBy {
                Text(L10n.tr("\(title) — used by “\(usedBy)”"))
            } else {
                Text(title)
            }
        }
        .disabled(checked || usedBy != nil)
    }

    /// Runs at once when the current desktop is known; otherwise asks the user to confirm it first.
    private func request(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard, _ action: DesktopAction) {
        if monitor.current?.id == desktop.id {
            perform(action, monitor.id, desktop.id)
        } else {
            pending = PendingAction(monitor: monitor.id, desktop: desktop.id, action: action)
        }
    }

    private func confirmation(_ monitor: MonitorMenuCard, _ desktop: DesktopMenuCard, _ action: DesktopAction)
        -> some View
    {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                L10n.tr("Is Desktop \(desktop.number) the one shown on \(monitor.name)?"),
                systemImage: "questionmark.circle.fill"
            )
            .font(.system(size: 11.5, weight: .semibold))
            Text(L10n.tr("SpaceTabs can only use the desktop in front of you, and macOS does not say which one it is."))
                .font(.system(size: 10.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L10n.tr("Cancel")) { pending = nil }.controlSize(.small)
                Button(L10n.tr("Yes, It Is")) {
                    pending = nil
                    perform(action, monitor.id, desktop.id)
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .padding(.leading, 40)
    }

    /// An open workspace whose desktop is unknown: one click on the right desktop places it.
    private func locateBanner(_ monitor: MonitorMenuCard, _ workspace: WorkspaceSummary) -> some View {
        let free = (monitor.desktops ?? []).filter { $0.workspace == nil }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange)
                Text(L10n.tr("“\(workspace.name)” is open on this monitor. Which desktop is it on?"))
                    .font(.system(size: 11, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if free.isEmpty {
                Text(L10n.tr("Every desktop here already has a workspace. Add a desktop in Mission Control."))
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 6) {
                    ForEach(free) { desktop in
                        Button(L10n.tr("Desktop \(desktop.number)")) {
                            perform(.link(workspace.id), monitor.id, desktop.id)
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(.leading, 24)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 12).padding(.bottom, 10)
    }

    // MARK: Workspaces without a desktop

    private var unassignedCard: some View {
        card {
            cardHeader(
                symbol: "tray", tint: .orange, title: L10n.tr("Without a Desktop"),
                subtitle: L10n.tr("Move each one to a desktop, or delete it."))
            ForEach(overview.unassigned) { workspace in
                Divider().padding(.leading, 52)
                unassignedRow(workspace)
            }
        }
    }

    private func unassignedRow(_ workspace: WorkspaceSummary) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.dashed").font(.system(size: 13)).foregroundStyle(.secondary).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(workspace.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(
                    workspace.isOpen
                        ? L10n.tr("Open on another desktop. Go there to place it.")
                        : profileName(workspace.profileID)
                )
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 6)
            if !workspace.isOpen {
                Menu {
                    ForEach(overview.monitors) { monitor in
                        let free = (monitor.desktops ?? []).filter { $0.workspace == nil }
                        if !free.isEmpty {
                            Section(monitor.name) {
                                ForEach(free) { desktop in
                                    Button(L10n.tr("Desktop \(desktop.number)")) {
                                        perform(.link(workspace.id), monitor.id, desktop.id)
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    Text(L10n.tr("Move To"))
                }
                .menuStyle(.button).buttonStyle(.bordered).controlSize(.small).fixedSize()
                Menu {
                    Button(L10n.tr("Delete Workspace"), role: .destructive) { perform(.delete(workspace.id), "", nil) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 15))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }
}
