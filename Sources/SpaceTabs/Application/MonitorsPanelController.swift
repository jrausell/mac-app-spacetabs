import AppKit
import SpaceTabsCore

/// Builds the monitors overview shown by the status panel and Settings.
/// Reads only display metadata and macOS's desktop list; it never discovers or moves windows.
@MainActor final class MonitorsPanelController {
    private let workspaces: WorkspaceCoordinator

    init(workspaces: WorkspaceCoordinator) { self.workspaces = workspaces }

    func overview() -> DesktopOverview {
        let catalog = NativeDesktopCatalog.load()
        let mainID = NSScreen.screens.first.map(AppModel.stableDisplayID)
        let screens = NSScreen.screens.map { screen in
            let id = AppModel.stableDisplayID(screen)
            let desktops = catalog.flatMap {
                NativeDesktopCatalog.desktops(in: $0, displayID: id, isMain: id == mainID)
            }
            return (screen: screen, id: id, desktops: desktops)
        }
        var known: [String: Set<String>] = [:]
        for entry in screens { if let desktops = entry.desktops { known[entry.id] = Set(desktops) } }
        workspaces.pruneDesktopLinks(known: known)

        let records = workspaces.document.records
        let summaries = Dictionary(
            uniqueKeysWithValues: workspaces.selected.workspaceSummaries.map { ($0.id, $0) })
        var placed = Set<UUID>()
        let monitors = screens.map { entry -> MonitorMenuCard in
            let here = workspaces.workspaceHere(on: entry.screen).flatMap { id in records.first { $0.id == id } }
            let current = Self.currentDesktop(
                entry.desktops ?? [], linkedHere: here?.desktopID,
                away: Set(records.filter { workspaces.isAway($0.id) }.compactMap(\.desktopID)))
            let desktops = entry.desktops?.enumerated().map { index, desktop in
                let record = records.first { $0.desktopID == desktop }
                if let record { placed.insert(record.id) }
                return DesktopMenuCard(
                    id: desktop, number: index + 1,
                    workspace: record.flatMap { summaries[$0.id] }.flatMap(card),
                    isCurrent: current == desktop)
            }
            let unlinked = here.flatMap { $0.desktopID == nil ? summaries[$0.id] : nil }
            if let unlinked { placed.insert(unlinked.id) }
            return MonitorMenuCard(
                id: entry.id, name: entry.screen.localizedName, frame: entry.screen.frame, isMain: entry.id == mainID,
                desktops: desktops, unlinkedHere: unlinked)
        }
        let unassigned = records.filter { !placed.contains($0.id) }.compactMap { summaries[$0.id] }
        return DesktopOverview(monitors: monitors, unassigned: unassigned)
    }

    /// The desktop shown on `screen`, when it can be proven.
    func currentDesktop(on screen: NSScreen) -> String? {
        let id = AppModel.stableDisplayID(screen)
        return overview().monitors.first { $0.id == id }?.current?.id
    }

    private func card(_ summary: WorkspaceSummary) -> WorkspaceMenuCard? {
        guard let model = workspaces.runtimes[summary.id]?.model else { return nil }
        return WorkspaceMenuCard(
            summary: summary, template: model.layoutTemplate, ratio: model.ratio, rowRatio: model.rowRatio,
            canRestore: summary.isHere && model.trusted && !model.managementSuspended
                && !model.busy && !model.scanning && !model.terminating)
    }

    /// The desktop being viewed, when it can be proven: a linked workspace whose anchor is on the
    /// active desktop, or the only desktop left after excluding those whose open workspace is away.
    static func currentDesktop(_ desktops: [String], linkedHere: String?, away: Set<String>) -> String? {
        if let linkedHere, desktops.contains(linkedHere) { return linkedHere }
        let candidates = desktops.filter { !away.contains($0) }
        return candidates.count == 1 ? candidates[0] : nil
    }
}
