import AppKit
import SpaceTabsCore

@MainActor protocol WorkspaceDesktopAnchor: AnyObject {
    var isOnActiveSpace: Bool { get }
    func close()
}
extension NSPanel: WorkspaceDesktopAnchor {}

struct WorkspaceSummary: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let name: String
    let displayName: String
    let isOpen: Bool
    let isHere: Bool
    let desktopID: String?
    let profileID: UUID?
}

/// Owns all workspace models; only the discovery owner enumerates external windows.
/// Retained ordinary panels identify native desktop membership for this process lifetime.
@MainActor final class WorkspaceCoordinator {
    @MainActor final class Runtime {
        let model: AppModel
        let panels = PanelController()
        var anchor: (any WorkspaceDesktopAnchor)?
        var reserved = Set<UUID>()
        var restorationTask: Task<Void, Never>?
        init(_ model: AppModel) { self.model = model }
    }
    let discovery: AppModel
    let store: WorkspaceStore
    private(set) var document = WorkspaceDocument()
    private(set) var runtimes: [UUID: Runtime] = [:]
    private(set) var selectedID: UUID?
    private var visibleWindows: [WindowServerWindow] = []
    private var blocked = false
    private var changing = false
    private var transitionTask: Task<Void, Never>?
    private var discoveryRevision = 0
    private var contextRevision = 0
    /// Saved workspaces not opened yet in this run, and the last situation that could not place them.
    private var awaitingLaunch = Set<UUID>()
    private var unresolvedLaunch: LaunchContext?
    private var launchTask: Task<Void, Never>?
    var registryChanged: () -> Void = {}
    var presentationChanged: (AppModel) -> Void = { _ in }
    var selectionChanged: (AppModel) -> Void = { _ in }
    var configureModel: (AppModel) -> Void = { _ in }
    var selected: AppModel { selectedID.flatMap { runtimes[$0]?.model } ?? discovery }
    var models: [AppModel] { runtimes.values.map(\.model) }
    /// Workspace models plus discovery, which Settings shows when no workspace is selected.
    var allModels: [AppModel] { models.contains { $0 === discovery } ? models : models + [discovery] }

    init(discovery: AppModel, store: WorkspaceStore = .standard) {
        self.discovery = discovery
        self.store = store
    }

    func start() {
        do {
            if let saved = try store.load() {
                document = saved
                discovery.workspaceDesktopAvailable = false
                discovery.pendingTabs = []
                discovery.applicationAssignments = []
                discovery.pendingAutomaticProfile = nil
                discovery.saveWorkspaceLayout = { _, _ in }
                for record in saved.records { _ = makeRuntime(record) }
                awaitingLaunch = Set(saved.records.filter { $0.desktopID != nil }.map(\.id))
                if let first = saved.records.first { select(first.id) }
            } else {
                var record = WorkspaceRecord(
                    name: L10n.tr("Main workspace"),
                    displayID: discovery.screen.map(AppModel.stableDisplayID) ?? "",
                    layout: discovery.sessionManifest(tabs: discovery.tabs, originals: discovery.originals),
                    zoneNames: discovery.preferences.zoneNames)
                // With a single desktop on this display there is nothing to guess; otherwise the
                // monitors panel asks which desktop it is on.
                if let desktops = NativeDesktopCatalog.load().flatMap({
                    NativeDesktopCatalog.desktops(
                        in: $0, displayID: record.displayID,
                        isMain: NSScreen.screens.first.map(AppModel.stableDisplayID) == record.displayID)
                }), desktops.count == 1 {
                    record.desktopID = desktops[0]
                }
                try commit(WorkspaceDocument(records: [record]))
                let runtime = makeRuntime(record, using: discovery)
                if let screen = discovery.screen { attach(runtime, to: screen) }
                select(record.id)
            }
        } catch {
            blocked = true
            discovery.configurationBlocked = true
            discovery.workspaceDesktopAvailable = false
            discovery.message = L10n.tr("Could not open workspaces: \(error.localizedDescription)")
        }
        // Desktop actions from Settings must work even when no workspace exists yet.
        if discovery.workspaceCommand == nil { discovery.workspaceCommand = { [weak self] in self?.handle($0) } }
        discovery.discoveryBundles = { [weak self] in
            Set(
                self?.models.flatMap {
                    $0.pendingTabs.map { $0.identity.bundleID } + $0.applicationAssignments.map(\.bundleID)
                } ?? [])
        }
        discovery.discoveryPublished = { [weak self] result, full in
            guard let self else { return }
            publish(result, full: full)
            guard !awaitingLaunch.isEmpty else { return }
            Task { [weak self] in
                await self?.discovery.scanTask?.value
                self?.openWorkspacesAwaitingLaunch()
            }
        }
        discovery.focusPublished = { [weak self] id in
            guard let self else { return }
            for model in models where model !== discovery { model.adoptFocus(id) }
        }
        discovery.catalogPublished = { [weak self] apps in
            guard let self else { return }
            for model in models where model !== discovery { model.installedApplications = apps }
        }
        updateContexts()
    }

    private func commit(_ next: WorkspaceDocument) throws {
        guard !blocked else { throw ConfigurationError(L10n.tr("Workspace storage is unavailable.")) }
        guard next != document else { return }
        try store.save(next)
        document = next
    }

    private func makeRuntime(_ record: WorkspaceRecord, using existing: AppModel? = nil) -> Runtime {
        let model =
            existing
            ?? AppModel(
                preferencesStore: discovery.preferencesStore,
                persistence: PersistenceStore(url: store.url), windowManager: discovery.windowManager,
                applicationCatalog: discovery.applicationCatalog)
        let runtime = Runtime(model)
        model.interactionDiagnostics = discovery.interactionDiagnostics
        runtimes[record.id] = runtime
        model.workspaceID = record.id
        model.workspaceName = record.name
        model.desktopMenuCloudManaged = discovery.desktopMenuCloudManaged
        model.workspaceDesktopAvailable = false
        model.preferencesBlocked = discovery.preferencesBlocked
        model.loginEnabled = discovery.loginEnabled
        model.loginNeedsApproval = discovery.loginNeedsApproval
        model.preferences = discovery.preferences
        model.preferences.zoneNames = record.zoneNames
        model.loadWorkspaceLayout = { [weak self] in self?.document.records.first { $0.id == record.id }?.layout }
        model.saveWorkspaceLayout = { [weak self, weak runtime, weak model] layout, live in
            guard let self, let runtime, let model,
                let index = document.records.firstIndex(where: { $0.id == record.id })
            else {
                throw ConfigurationError(L10n.tr("Workspace is no longer available."))
            }
            for id in live {
                if let window = model.windows.first(where: { $0.id == id }), !ownershipAllows(window, for: record.id) {
                    throw ConfigurationError(L10n.tr("This window already belongs to another workspace."))
                }
            }
            var next = document
            next.records[index].layout = layout
            next.records[index].zoneNames = model.preferences.zoneNames
            try commit(next)
            runtime.reserved = live
        }
        model.preferencesCommitted = { [weak self, weak model] value in
            guard let self, let model else { return }
            for other in models where other !== model {
                let names = other.preferences.zoneNames
                other.preferences = value
                other.preferences.zoneNames = names
            }
            if discovery !== model, !models.contains(where: { $0 === discovery }) { discovery.preferences = value }
            model.saveLayout()
        }
        // A profile is used inside a workspace: choosing one changes this workspace's profile.
        model.profileOpening = { [weak self] id in self?.changeProfile(record.id, to: id) }
        model.profileSaved = { [weak self] id in self?.bindSavedProfile(id, workspace: record.id) }
        model.workspaceCommand = { [weak self] command in self?.handle(command) }
        model.transferDraggedWindow = { [weak self] window, zone, drop in
            self?.beginTransfer(window, to: record.id, zone: zone, drop: drop) ?? false
        }
        model.carouselCompanions = { [weak self, weak model] in
            self?.models.filter {
                $0 !== model && !$0.managementSuspended && !$0.terminating && !$0.demo && $0.carousel == nil
            } ?? []
        }
        model.windowIsEligible = { [weak self] window in self?.eligible(window, for: record.id) ?? false }
        if model !== discovery {
            model.discoveryOwner = discovery
            model.windows = discovery.windows
            model.installedApplications = discovery.installedApplications
            model.hasCompletedDiscovery = discovery.hasCompletedDiscovery
            model.hasCompletedFullDiscovery = discovery.hasCompletedFullDiscovery
        }
        model.loadConfiguration()
        model.pendingAutomaticProfile = nil
        model.tabDragVisibility = { [weak runtime] in runtime?.panels.setTabDragging($0) }
        model.showTabBars = { [weak runtime] in
            guard let runtime, runtime.model.workspaceDesktopAvailable else { return }
            runtime.panels.reveal()
        }
        model.layoutChanged = { [weak self, weak runtime] in
            guard let self, let runtime else { return }
            render(runtime)
        }
        configureModel(model)
        return runtime
    }

    private func bindSavedProfile(_ id: UUID, workspace: UUID) {
        guard let index = document.records.firstIndex(where: { $0.id == workspace }),
            let profile = selected.preferences.profiles.first(where: { $0.id == id })
        else { return }
        do {
            var next = document
            // Saving a copy does not steal a profile's already-open instance.
            if next.records.contains(where: { $0.profileID == id && $0.id != workspace }) { return }
            next.records[index].profileID = id
            next.records[index].name = profile.name
            try commit(next)
            runtimes[workspace]?.model.workspaceName = profile.name
            updateSummaries()
        } catch { selected.message = error.localizedDescription }
    }

    func rename(_ id: UUID, name: String) {
        guard !blocked, let index = document.records.firstIndex(where: { $0.id == id }),
            let model = runtimes[id]?.model, !model.terminating
        else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= PreferenceLimits.profileNameCharacters else {
            selected.message = L10n.tr("Use a name between 1 and \(PreferenceLimits.profileNameCharacters) characters.")
            return
        }
        do {
            var next = document
            next.records[index].name = name
            // Publish the name only after its durable metadata write succeeds.
            try commit(next)
            model.workspaceName = name
            updateSummaries()
        } catch {
            DiagnosticLog.shared.failure(error, operation: #function)
            selected.message = L10n.tr("Could not rename workspace: \(error.localizedDescription)")
        }
    }

    func select(_ id: UUID) {
        guard let runtime = runtimes[id] else { return }
        if selectedID == id {
            updateSummaries()
            return
        }
        if selectedID != nil {
            selected.cancelWorkspacePresentation()
            selected.noteUserInteraction()
        }
        selected.workspaceDraft = nil
        selectedID = id
        selectionChanged(runtime.model)
        updateSummaries()
    }

    /// Every workspace is created on an empty desktop with a profile; nil is the Default profile.
    func newWorkspace(on screen: NSScreen, desktop: String) {
        guard !blocked, !changing, desktopIsFree(desktop) else { return }
        do {
            let name = L10n.tr("Workspace \(document.records.count + 1)")
            let record = WorkspaceRecord(name: name, displayID: AppModel.stableDisplayID(screen))
            var next = document
            next.records.append(record)
            try commit(next)
            _ = makeRuntime(record)
            open(record.id, on: screen, desktop: desktop)
        } catch { selected.message = error.localizedDescription }
    }

    func openProfile(_ id: UUID, screen: NSScreen, desktop: String) {
        guard let profile = selected.preferences.profiles.first(where: { $0.id == id }), !blocked, !changing,
            desktopIsFree(desktop)
        else { return }
        if let record = document.records.first(where: { $0.profileID == id }) {
            selected.message = L10n.tr("“\(profile.name)” is already used by “\(record.name)”.")
            return
        }
        do {
            var layout = profile.layout
            // Profile slots are intentions, never a claim on another instance's runtime UUIDs.
            layout.tabs = SavedTabManifest.profileTabs(layout.tabs)
            let record = WorkspaceRecord(
                name: profile.name, profileID: id,
                displayID: AppModel.stableDisplayID(screen), layout: layout, zoneNames: profile.zoneNames)
            var next = document
            next.records.append(record)
            try commit(next)
            _ = makeRuntime(record)
            open(record.id, on: screen, desktop: desktop)
        } catch { selected.message = error.localizedDescription }
    }

    /// Opens a workspace on the desktop being viewed, which the caller has confirmed is `desktop`.
    /// The link and the new display are recorded in the same durable write.
    func open(_ id: UUID, on screen: NSScreen, desktop: String) {
        guard !changing, !blocked, let runtime = runtimes[id] else { return }
        if runtime.anchor != nil {
            select(id)
            if runtime.model.workspaceDesktopAvailable {
                runtime.panels.reveal()
            } else {
                runtime.model.message = L10n.tr(
                    "This workspace is open on another desktop. Switch to that desktop to use it.")
            }
            return
        }
        changing = true
        Task { [weak self] in
            guard let self else { return }
            defer { changing = false }
            if await attachSaved(id, runtime, on: screen, desktop: desktop) { restore(id) }
        }
    }

    /// Opens a saved workspace without its final restore. False when it could not be opened or the
    /// desktop changed meanwhile.
    private func attachSaved(_ id: UUID, _ runtime: Runtime, on screen: NSScreen, desktop: String) async -> Bool {
        let context = contextRevision
        if let occupied = occupant(on: screen), occupied != id {
            guard await closeRuntime(occupied) else { return false }
        }
        guard !runtime.model.spaceTransitioning, contextRevision == context else { return false }
        do {
            var next = document
            guard let index = next.records.firstIndex(where: { $0.id == id }) else { return false }
            next.records[index].displayID = AppModel.stableDisplayID(screen)
            next.records[index].layout.screenID = AppModel.screenID(screen)
            guard let linked = Self.linking(next, id, desktop: desktop, display: AppModel.stableDisplayID(screen))
            else {
                selected.message = L10n.tr("This desktop already has a workspace.")
                return false
            }
            next = linked
            try commit(next)
            awaitingLaunch.remove(id)
            runtime.model.loadConfiguration()
            attach(runtime, to: screen)
            select(id)
            render(runtime)
            runtime.panels.reveal()
            visibleWindows = await WindowServerCatalog().visibleWindows()
            runtime.model.restoreSavedSession(automatically: true)
            runtime.model.applyApplicationAssignments()
            if let profileID = next.records[index].profileID,
                let profile = runtime.model.preferences.profiles.first(where: { $0.id == profileID })
            {
                runtime.model.openAssignedApps(for: profile)
            }
            await runtime.model.operationTask?.value
            return contextRevision == context
        } catch {
            selected.message = error.localizedDescription
            return false
        }
    }

    private struct LaunchContext: Equatable {
        let displays: Set<String>
        let revision: Int
        let open: Set<UUID>
    }

    /// Saved workspaces whose linked desktop is proven to be the one shown on its display.
    static func launchTargets(_ awaiting: Set<UUID>, overview: DesktopOverview) -> [(
        id: UUID, display: String, desktop: String
    )] {
        overview.monitors.compactMap { monitor in
            guard let current = monitor.current, let workspace = current.workspace?.summary,
                !workspace.isOpen, awaiting.contains(workspace.id)
            else { return nil }
            return (workspace.id, monitor.id, current.id)
        }
    }

    /// Opens saved workspaces after startup, once windows are known and their desktop is proven.
    /// Others wait for a desktop or display change; an unchanged situation is not checked again.
    private func openWorkspacesAwaitingLaunch() {
        guard !awaitingLaunch.isEmpty, discovery.preferences.openWorkspacesAtLaunch, !blocked, !changing,
            launchTask == nil, discovery.trusted, discovery.hasCompletedDiscovery, !discovery.scanning,
            !models.contains(where: { $0.spaceTransitioning || $0.displayProfileTask != nil || $0.terminating })
        else { return }
        let context = LaunchContext(
            displays: Set(NSScreen.screens.map(AppModel.stableDisplayID)), revision: contextRevision,
            open: Set(runtimes.filter { $0.value.anchor != nil }.keys))
        guard context != unresolvedLaunch else { return }
        let targets = Self.launchTargets(
            awaitingLaunch, overview: MonitorsPanelController(workspaces: self).overview())
        unresolvedLaunch = context
        guard !targets.isEmpty else { return }
        changing = true
        launchTask = Task { [weak self] in
            guard let self else { return }
            defer { launchTask = nil }
            var opened: [UUID] = []
            for target in targets {
                guard let runtime = runtimes[target.id], runtime.anchor == nil,
                    let screen = NSScreen.screens.first(where: { AppModel.stableDisplayID($0) == target.display })
                else { continue }
                // The first scan may have found no saved app to publish to this workspace.
                runtime.model.windows = discovery.windows
                runtime.model.hasCompletedDiscovery = discovery.hasCompletedDiscovery
                if await attachSaved(target.id, runtime, on: screen, desktop: target.desktop) {
                    opened.append(target.id)
                }
            }
            changing = false
            DiagnosticLog.shared.record(
                "workspace.launch", details: ["opened": "\(opened.count)", "waiting": "\(awaitingLaunch.count)"])
            // Show every workspace first; waiting for a slow app must not hold back the others.
            // The main display is first in the list and finishes last, so it keeps the focus.
            for id in opened.reversed() {
                await runtimes[id]?.model.operationTask?.value
                guard !Task.isCancelled else { return }
                restore(id)
                await runtimes[id]?.restorationTask?.value
            }
        }
    }

    private func attach(_ runtime: Runtime, to screen: NSScreen) {
        runtime.reserved = []
        runtime.panels.start()
        let anchor = NSPanel(
            contentRect: NSRect(
                x: screen.visibleFrame.minX + 4,
                y: screen.visibleFrame.minY + 4, width: 2, height: 2),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        anchor.collectionBehavior = [.managed, .fullScreenNone]
        anchor.hidesOnDeactivate = false
        anchor.isReleasedWhenClosed = false
        anchor.ignoresMouseEvents = true
        anchor.level = .floating
        anchor.isMovable = false
        anchor.isOpaque = true
        anchor.backgroundColor = .gray
        anchor.animationBehavior = .none
        anchor.orderFrontRegardless()
        anchor.orderOut(nil)
        runtime.anchor = anchor
        runtime.model.selectedScreenID = AppModel.screenID(screen)
        runtime.model.appliedScreenID = AppModel.screenID(screen)
        runtime.model.displaySelection = DisplaySelectionTracker()
        runtime.model.updateDisplayAvailability()
        runtime.model.workspaceDesktopAvailable = true
    }

    private func occupant(on screen: NSScreen) -> UUID? {
        let display = AppModel.stableDisplayID(screen)
        return document.records.first { record in
            record.displayID == display && runtimes[record.id]?.anchor?.isOnActiveSpace == true
        }?.id
    }

    func close(_ id: UUID) {
        guard !changing else { return }
        changing = true
        Task { [weak self] in
            guard let self else { return }
            defer { changing = false }
            _ = await closeRuntime(id)
        }
    }

    private func closeRuntime(_ id: UUID) async -> Bool {
        guard let runtime = runtimes[id], runtime.anchor != nil else { return true }
        let model = runtime.model
        guard model.workspaceDesktopAvailable else {
            selected.message = L10n.tr("Switch to this workspace’s desktop before arranging its windows.")
            return false
        }
        guard !model.busy, !model.scanning else {
            selected.message = L10n.tr("Wait for the current operation to finish.")
            return false
        }
        runtime.restorationTask?.cancel()
        runtime.restorationTask = nil
        let errors = await model.prepareForTermination()
        model.terminating = false
        if model === discovery { model.scheduleRefresh() }
        guard errors.isEmpty else {
            model.paused = true
            model.message = errors.joined(separator: "\n")
            return false
        }
        runtime.panels.stop()
        runtime.anchor?.close()
        runtime.anchor = nil
        runtime.reserved = []
        model.tabs = TabManager()
        model.originals = [:]
        model.workspaceDesktopAvailable = false
        model.loadConfiguration()
        if model === discovery { model.scheduleRefresh() }
        updateSummaries()
        return true
    }

    /// A desktop has at most one workspace. Linking never takes a desktop from another workspace,
    /// so no workspace is left without one; nil means the desktop is taken.
    static func linking(_ document: WorkspaceDocument, _ id: UUID, desktop: String, display: String)
        -> WorkspaceDocument?
    {
        guard !document.records.contains(where: { $0.desktopID == desktop && $0.id != id }),
            let index = document.records.firstIndex(where: { $0.id == id })
        else { return nil }
        var next = document
        next.records[index].desktopID = desktop
        next.records[index].displayID = display
        return next
    }

    private func desktopIsFree(_ desktop: String) -> Bool {
        guard document.records.contains(where: { $0.desktopID == desktop }) else { return true }
        selected.message = L10n.tr("This desktop already has a workspace.")
        return false
    }

    /// Records which desktop a workspace is on: an open one the user located, or a closed one being moved.
    func link(_ id: UUID, display: String, desktop: String) {
        guard !blocked else { return }
        guard let next = Self.linking(document, id, desktop: desktop, display: display) else {
            selected.message = L10n.tr("This desktop already has a workspace.")
            return
        }
        do {
            try commit(next)
            updateSummaries()
        } catch { selected.message = error.localizedDescription }
    }

    /// Closes the workspace if needed, then deletes it. Its profile stays available.
    func delete(_ id: UUID) {
        guard !changing, !blocked else { return }
        changing = true
        Task { [weak self] in
            guard let self else { return }
            defer { changing = false }
            guard await closeRuntime(id) else { return }
            var next = document
            next.records.removeAll { $0.id == id }
            do { try commit(next) } catch {
                selected.message = error.localizedDescription
                return
            }
            if let runtime = runtimes.removeValue(forKey: id) {
                runtime.panels.stop()
                if runtime.model === discovery {
                    // Discovery keeps running for the other workspaces but no longer saves this one.
                    discovery.workspaceID = nil
                    discovery.workspaceName = ""
                    discovery.saveWorkspaceLayout = { _, _ in }
                    discovery.profileOpening = nil
                    discovery.profileSaved = nil
                    discovery.workspaceCommand = { [weak self] in self?.handle($0) }
                }
            }
            if selectedID == id {
                selectedID = nil
                if let first = document.records.first {
                    select(first.id)
                } else {
                    selectionChanged(discovery)
                }
            }
            updateSummaries()
        }
    }

    /// Uses another profile in an open workspace on the current desktop. Nil returns it to Default.
    func changeProfile(_ id: UUID, to profileID: UUID?) {
        guard !blocked, let index = document.records.firstIndex(where: { $0.id == id }),
            let model = runtimes[id]?.model
        else { return }
        guard model.workspaceDesktopAvailable else {
            selected.message = L10n.tr("Switch to this workspace’s desktop before arranging its windows.")
            return
        }
        let profile = profileID.flatMap { id in model.preferences.profiles.first { $0.id == id } }
        if let profile {
            if let other = document.records.first(where: { $0.profileID == profile.id && $0.id != id }) {
                model.message = L10n.tr("“\(profile.name)” is already used by “\(other.name)”.")
                return
            }
            guard model.canApplyProfile else {
                model.message = L10n.tr("Wait for the current operation to finish.")
                return
            }
        }
        do {
            var next = document
            next.records[index].profileID = profile?.id
            if let profile { next.records[index].name = profile.name }
            try commit(next)
            model.workspaceName = next.records[index].name
            updateSummaries()
            if let profile { model.applyProfile(profile.id, inPlace: true) }
        } catch { selected.message = error.localizedDescription }
    }

    /// Runs a monitors panel action for a desktop on a connected display.
    func perform(_ action: DesktopAction, display: String, desktop: String?) {
        if case .cancelDraft(let id) = action {
            if selected.workspaceDraft?.id == id { selected.workspaceDraft = nil }
            return
        }
        if case .delete(let id) = action {
            delete(id)
            return
        }
        guard let screen = NSScreen.screens.first(where: { AppModel.stableDisplayID($0) == display }) else {
            if case .createCustom(let id, _, _) = action, selected.workspaceDraft?.id == id {
                selected.workspaceDraft = nil
                selected.message = L10n.tr("The desktop changed. Choose an empty desktop again.")
            }
            return
        }
        switch action {
        case .cancelDraft: break
        case .configure:
            guard let desktop else { return }
            selected.workspacesRequest += 1
            selected.workspaceDraft = WorkspaceDraft(
                overview: MonitorsPanelController(workspaces: self).overview(),
                display: display, desktop: desktop)
        case .createCustom(let id, let name, let template):
            guard let draft = selected.workspaceDraft, draft.id == id, draft.display == display,
                draft.desktop == desktop, !changing, !blocked, !selected.spaceTransitioning,
                !selected.terminating
            else { return }
            guard occupant(on: screen) == nil, desktopIsFree(draft.desktop),
                let current = WorkspaceDraft(
                    overview: MonitorsPanelController(workspaces: self).overview(),
                    display: display, desktop: draft.desktop), current.number == draft.number
            else {
                selected.workspaceDraft = nil
                selected.message = L10n.tr("The desktop changed. Choose an empty desktop again.")
                return
            }
            guard let record = draft.record(name: name, template: template, screenID: AppModel.screenID(screen)) else {
                return
            }
            do {
                var next = document
                next.records.append(record)
                try commit(next)
                let runtime = makeRuntime(record)
                attach(runtime, to: screen)
                select(record.id)
                render(runtime)
                runtime.panels.reveal()
            } catch { selected.message = error.localizedDescription }
        case .create(let profile):
            guard let desktop else { return }
            if let profile {
                openProfile(profile, screen: screen, desktop: desktop)
            } else {
                newWorkspace(on: screen, desktop: desktop)
            }
        case .link(let id): if let desktop { link(id, display: display, desktop: desktop) }
        case .open(let id): if let desktop { open(id, on: screen, desktop: desktop) }
        case .show(let id): handle(.showWorkspace(id))
        case .restore(let id): restore(id)
        case .changeProfile(let id, let profile): changeProfile(id, to: profile)
        case .delete: break
        }
    }

    /// Drops links to desktops that no longer exist on a display the catalog describes.
    func pruneDesktopLinks(known: [String: Set<String>]) {
        var next = document
        for index in next.records.indices {
            guard let desktop = next.records[index].desktopID,
                let valid = known[next.records[index].displayID], !valid.contains(desktop)
            else { continue }
            next.records[index].desktopID = nil
        }
        guard next != document else { return }
        do { try commit(next) } catch { DiagnosticLog.shared.failure(error, operation: #function) }
    }

    func desktopChanged() {
        selected.workspaceDraft = nil
        contextRevision += 1
        transitionTask?.cancel()
        visibleWindows = []
        for model in models {
            model.workspaceDesktopAvailable = false
            model.activeSpaceChanged()
        }
        transitionTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            guard let self else { return }
            visibleWindows = await WindowServerCatalog().visibleWindows()
            updateContexts(selectVisible: true)
            // A desktop event discovers only processes with actual on-screen
            // windows. This is one bounded event-driven batch, never an idle scan.
            for pid in Set(visibleWindows.map(\.pid)).sorted().prefix(64) {
                discovery.refreshRequests.requestDiscovery(pid: pid)
            }
            discovery.scheduleRefresh()
        }
    }

    func updateContexts(connectedDisplays supplied: Set<String>? = nil, selectVisible: Bool = false) {
        let connectedDisplays = supplied ?? Set(NSScreen.screens.map(AppModel.stableDisplayID))
        for (id, runtime) in runtimes {
            let connected =
                document.records.first { $0.id == id }.map { record in
                    connectedDisplays.contains(record.displayID)
                } ?? false
            let available = connected && runtime.anchor?.isOnActiveSpace == true
            if runtime.model.workspaceDesktopAvailable != available {
                runtime.model.workspaceDesktopAvailable = available
                render(runtime)
            }
        }
        if selectVisible, !selected.workspaceDesktopAvailable,
            let id = runtimes.first(where: { $0.value.model.workspaceDesktopAvailable })?.key
        {
            select(id)
        }
        updateSummaries()
        openWorkspacesAwaitingLaunch()
    }

    private func render(_ runtime: Runtime) {
        let model = runtime.model
        defer { presentationChanged(model) }
        guard !model.managementSuspended, !model.terminating, let screen = model.screen else {
            runtime.panels.hide()
            model.carousel?.dismiss()
            return
        }
        // Only the display that shows the carousel loses its tab bars.
        if let carousel = model.carousel, carousel.isShown(by: model) {
            runtime.panels.hide()
            return
        }
        runtime.panels.update(model: model, screen: screen)
        if model.carousel == nil { model.finishInterruptedCarousel() }
    }

    private func updateSummaries() {
        let summaries = document.records.map { record in
            WorkspaceSummary(
                id: record.id, name: record.name,
                displayName: NSScreen.screens.first { AppModel.stableDisplayID($0) == record.displayID }?.localizedName
                    ?? L10n.tr("Disconnected"),
                isOpen: runtimes[record.id]?.anchor != nil,
                isHere: runtimes[record.id]?.model.workspaceDesktopAvailable == true,
                desktopID: record.desktopID, profileID: record.profileID)
        }
        var changed = false
        for model in allModels where model.workspaceSummaries != summaries {
            model.workspaceSummaries = summaries
            changed = true
        }
        if changed { registryChanged() }
    }

    /// Only a completed user drag may move a live claim between visible workspaces.
    private func beginTransfer(
        _ window: WindowSnapshot, to id: UUID, zone: Zone, drop: WindowDrop
    ) -> Bool {
        guard let target = runtimes[id], let number = window.windowNumber,
            let source = runtimes.values.first(where: { $0 !== target && $0.model.originals[window.id] != nil }),
            source.model.windows.contains(where: {
                $0.id == window.id && $0.pid == window.pid && $0.windowNumber == number
            })
        else { return false }
        guard canTransfer(source, target, window.id, zone), !target.model.busy else {
            drop.reject(source.model.dropBlocker ?? target.model.dropBlocker ?? .busy)
            return false
        }
        let model = target.model
        let revision = model.userChoseWindow(in: zone)
        let context = contextRevision
        model.perform(duringDiscovery: true, drop: drop) {
            guard self.contextRevision == context, model.presentationRevision == revision,
                self.canTransfer(source, target, window.id, zone)
            else { throw CancellationError() }
            let frame = try model.targetFrame(zone)
            let manager = model.windowManager
            try await self.transfer(
                window, from: source, to: target, zone: zone, drop: drop,
                place: {
                    let visible = await WindowServerCatalog().visibleWindows()
                    guard self.contextRevision == context, model.presentationRevision == revision,
                        !source.model.managementSuspended, !model.managementSuspended,
                        !model.terminating, !source.model.terminating, try model.targetFrame(zone) == frame
                    else { throw CancellationError() }
                    guard visible.contains(where: { $0.pid == window.pid && $0.number == number }) else {
                        drop.reject(.stale)
                        throw CancellationError()
                    }
                    try await manager.place(window.id, frame: frame)
                },
                undo: {
                    try await manager.restore(window.id, state: window.state)
                })
            model.showTabBarsAfterInteraction()
            if self.contextRevision == context { try await model.focus(window.id, revision: revision) }
        }
        return true
    }

    private func canTransfer(_ source: Runtime, _ target: Runtime, _ id: UUID, _ zone: Zone) -> Bool {
        !changing && !blocked && source !== target && !source.model.busy
            && source.model.tabs.zone(of: id) != nil && source.model.originals[id] != nil
            && target.model.activeZones.contains(zone) && target.model.tabs.zone(of: id) == nil
            && !target.reserved.contains(id)
            && [source, target].allSatisfy {
                $0.anchor?.isOnActiveSpace == true && !$0.model.managementSuspended && !$0.model.terminating
                    && !$0.model.configurationBlocked && !$0.model.demo && !$0.model.resizingColumns
            }
    }

    /// Keep the original owner through placement. Publish both manifests in one
    /// atomic write, restoring the pre-drop frame if the registry rejects it.
    func transfer(
        _ window: WindowSnapshot, from source: Runtime, to target: Runtime, zone: Zone, drop: WindowDrop,
        place: () async throws -> Void, undo: () async throws -> Void
    ) async throws {
        let old = source.model
        let new = target.model
        let id = window.id
        guard canTransfer(source, target, id, zone), let original = old.originals[id],
            let sourceID = old.workspaceID, let targetID = new.workspaceID
        else { throw CancellationError() }
        old.noteUserInteraction()
        old.carousel?.dismiss()
        old.busy = true
        old.operationTask = new.operationTask
        defer {
            old.busy = false
            old.operationTask = nil
            old.layoutChanged()
            old.scheduleRefresh()
        }
        do { try await place() } catch {
            if let failure = error as? WindowError, !failure.recoveryStates.isEmpty { old.paused = true }
            throw error
        }
        do {
            var next = document
            guard let from = next.records.firstIndex(where: { $0.id == sourceID }),
                let to = next.records.firstIndex(where: { $0.id == targetID }),
                !old.managementSuspended, !new.managementSuspended, !old.terminating, !new.terminating,
                old.originals[id] != nil, old.tabs.zone(of: id) != nil, new.activeZones.contains(zone)
            else { throw CancellationError() }
            if let index = new.windows.firstIndex(where: { $0.id == id }) {
                new.windows[index] = window
            } else {
                new.windows.append(window)
            }
            var outgoing = old.tabs
            outgoing.remove(id)
            var incoming = new.tabs
            incoming.assign(id, to: zone)
            var originals = new.originals
            originals[id] = original
            let matches = WindowReconciler.matches(
                saved: new.pendingTabs, windows: new.windows,
                launchDates: new.runningLaunchDates)
            let replaced = Set(matches.filter { $0.value == id }.keys).union([id])
            next.records[from].layout = old.sessionManifest(
                tabs: outgoing, originals: old.originals, excludingPending: [id])
            next.records[to].layout = new.sessionManifest(
                tabs: incoming, originals: originals, excludingPending: replaced)
            try commit(next)
            old.suppressAutomaticAssignment(for: id)
            old.tabs = outgoing
            old.originals[id] = nil
            old.pendingTabs.removeAll { $0.id == id }
            if old.zoomedWindow?.id == id { old.zoomedWindow = nil }
            source.reserved.remove(id)
            old.savedTabOrder = next.records[from].layout.tabs.map(\.id)
            new.suppressAutomaticAssignment(for: id)
            new.titles[id] = window.label
            new.tabs = incoming
            new.originals = originals
            new.pendingTabs.removeAll { replaced.contains($0.id) }
            new.savedTabOrder = next.records[to].layout.tabs.map(\.id)
            target.reserved.insert(id)
            new.activeZone = zone
            drop.accept()
        } catch {
            do { try await undo() } catch {
                old.paused = true
                old.message = error.localizedDescription
                // A failed restore needs recovery even if the app only reported a size refusal.
                drop.reject(.recovery)
                throw error
            }
            if !(error is CancellationError) { drop.reject(.storage) }
            throw error
        }
    }

    private func ownershipAllows(_ window: WindowSnapshot, for id: UUID) -> Bool {
        !runtimes.contains { otherID, runtime in
            guard otherID != id, runtime.anchor != nil else { return false }
            let claimed = Set(runtime.model.originals.keys).union(runtime.reserved)
            return claimed.contains(window.id)
                || runtime.model.windows.contains {
                    claimed.contains($0.id) && $0.pid == window.pid && $0.windowNumber != nil
                        && $0.windowNumber == window.windowNumber
                }
        }
    }

    private func eligible(_ window: WindowSnapshot, for id: UUID) -> Bool {
        guard let runtime = runtimes[id], runtime.model.workspaceDesktopAvailable,
            ownershipAllows(window, for: id)
        else { return false }
        if runtime.model.tabs.zone(of: window.id) != nil { return true }
        guard let number = window.windowNumber else { return false }
        return visibleWindows.contains { $0.pid == window.pid && $0.number == number }
    }

    private func publish(_ result: ScanResult, full: Bool) {
        visibleWindows = result.visibleWindows
        discoveryRevision += 1
        let revision = discoveryRevision
        for model in models where model !== discovery {
            Task { [weak self, weak model] in
                guard let self, let model else { return }
                while model.busy && !model.terminating {
                    do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
                }
                guard revision == discoveryRevision, !model.terminating else { return }
                model.applyDiscovery(result)
                if full { model.hasCompletedFullDiscovery = model.trusted }
                model.restoreSavedSession(automatically: true)
                model.applyApplicationAssignments()
            }
        }
    }

    func restore(_ id: UUID) {
        guard let model = runtimes[id]?.model, model.workspaceDesktopAvailable,
            !model.busy, !model.terminating
        else { return }
        select(id)
        let runtime = runtimes[id]
        runtime?.restorationTask?.cancel()
        let desktop = model.desktopRevision
        let input = PlacementInputSnapshot.capture()
        runtime?.restorationTask = Task { [weak model, weak self] in
            guard let model else { return }
            model.reapplyLayout()
            await model.operationTask?.value
            guard !Task.isCancelled, !model.managementSuspended, model.desktopRevision == desktop else { return }
            model.restoreSavedSession()
            await model.operationTask?.value
            var bundles = Set<String>()
            for saved in model.pendingTabs where bundles.insert(saved.identity.bundleID).inserted {
                guard !Task.isCancelled, !model.managementSuspended, !model.terminating,
                    model.desktopRevision == desktop
                else { return }
                model.reopenPendingTab(saved.id)
                await model.pendingReopenTasks[saved.id]?.value
                await model.operationTask?.value
            }
            if !Task.isCancelled, model.desktopRevision == desktop, self?.selectedID == id,
                PlacementInputSnapshot.capture() == input
            {
                model.presentSelectedWindows(source: L10n.tr("Restore"))
            }
        }
    }

    func revealVisibleTabs() {
        for runtime in runtimes.values where runtime.model.workspaceDesktopAvailable { runtime.panels.reveal() }
    }

    func workspaceHere(on screen: NSScreen) -> UUID? { occupant(on: screen) }

    /// True when the workspace is open and its desktop anchor proves that desktop is not shown.
    func isAway(_ id: UUID) -> Bool { runtimes[id]?.anchor.map { !$0.isOnActiveSpace } ?? false }

    func modelAtPointer() -> AppModel? {
        let point = NSEvent.mouseLocation
        return models.first { $0.workspaceDesktopAvailable && $0.screen?.frame.contains(point) == true }
    }

    func handle(_ command: SettingsCommand) {
        switch command {
        case .selectWorkspace(let id): select(id)
        case .renameWorkspace(let id, let name): rename(id, name: name)
        case .desktop(let action, let display, let desktop): perform(action, display: display, desktop: desktop)
        case .refreshDesktops: registryChanged()
        case .closeWorkspace(let id): close(id)
        case .restoreWorkspace(let id): restore(id)
        case .showWorkspace(let id):
            select(id)
            if selected.workspaceDesktopAvailable {
                selected.showTabBars()
                selected.presentSelectedWindows(source: L10n.tr("Workspace menu"))
            }
        default: break
        }
    }

    func stop() {
        transitionTask?.cancel()
        launchTask?.cancel()
        for runtime in runtimes.values {
            runtime.restorationTask?.cancel()
            runtime.panels.stop()
            runtime.anchor?.close()
        }
    }
}
