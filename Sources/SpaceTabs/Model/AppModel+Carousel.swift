import AppKit
import SpaceTabsCore

/// The carousel enlarges one managed window at a time. It reuses the temporary
/// zoom record, so every other window action already knows how to put it back.
extension AppModel {
    /// Zones from left to right, then top to bottom, with each zone's tabs in order.
    func carouselWindows(on screen: NSScreen) -> [UUID] {
        let geometry = zoneGeometry(on: screen)
        let zones = activeZones.sorted { first, second in
            guard let a = geometry[first]?.content, let b = geometry[second]?.content else { return false }
            return abs(a.minX - b.minX) > 1 ? a.minX < b.minX : a.maxY > b.maxY
        }
        return zones.flatMap { tabs.windows[$0, default: []] }
    }

    func startCarousel() {
        guard !demo, !managementSuspended, !terminating, carousel == nil else { return }
        noteUserInteraction()
        let revision = presentationRevision
        zoomRequestTask?.cancel()
        zoomRequestTask = Task { [weak self] in
            guard let self else { return }
            var target = await FocusedZoomTarget.resolve(from: windowManager, tabs: tabs)?.windowID
            var numbers: [UInt32] = []
            if target == nil { numbers = await WindowServerCatalog().visibleWindows().map(\.number) }
            let groups = carouselGroups()
            if target == nil {
                // SpaceTabs, Finder or a floating app has focus: start from the managed window
                // in front, first on this display and then on the others.
                let here = groups.filter { $0.model === self }
                for group in here + groups where target == nil {
                    target =
                        numbers.lazy.compactMap { number in
                            group.model.windows.first {
                                $0.windowNumber == number && group.windows.contains($0.id)
                            }?.id
                        }.first
                }
            }
            guard canStartCarousel(revision) else { return }
            guard let target, let screen,
                let state = CarouselState(windows: groups.flatMap(\.windows), current: target)
            else {
                NSSound.beep()
                message = L10n.tr("Assign a window to a zone first to use the carousel.")
                return
            }
            await CarouselFace.prepare(
                Set(
                    groups.flatMap { group in
                        group.model.windows.filter { group.windows.contains($0.id) }.map(\.pid)
                    }))
            guard canStartCarousel(revision) else { return }
            let carousel = WindowCarousel(model: self, screen: screen, state: state, groups: groups)
            for group in groups { group.model.carousel = carousel }
            self.carousel = carousel
            layoutChanged()
            carousel.start()
        }
    }

    private func canStartCarousel(_ revision: Int) -> Bool {
        !Task.isCancelled && presentationRevision == revision && !managementSuspended && !terminating
            && carousel == nil
    }

    /// The windows of every display in reach, from the leftmost display to the rightmost.
    private func carouselGroups() -> [CarouselGroup] {
        ([self] + carouselCompanions()).compactMap { model -> (CGRect, CarouselGroup)? in
            guard let screen = model.screen else { return nil }
            let windows = model.carouselWindows(on: screen)
            guard !windows.isEmpty else { return nil }
            return (
                screen.frame,
                CarouselGroup(
                    model: model, name: screen.localizedName, portrait: screen.frame.height > screen.frame.width,
                    windows: windows)
            )
        }.sorted { ($0.0.minX, -$0.0.maxY) < ($1.0.minX, -$1.0.maxY) }.map(\.1)
    }

    /// Returns the previous window to its place, then enlarges and focuses this one.
    /// Placement is never cancelled halfway: `isCurrent` only stops a stale focus.
    func stageCarouselWindow(_ id: UUID, frame: CGRect, isCurrent: @escaping @MainActor () -> Bool) async throws {
        try await runCarouselOperation {
            try await self.returnStagedWindow(unless: id)
            guard isCurrent() else { throw CancellationError() }
            let home =
                if let staged = self.zoomedWindow { staged.frame } else {
                    try await self.windowManager.state(of: id).frame
                }
            do {
                try await self.windowManager.place(id, frame: frame)
            } catch let error as WindowError {
                // Fixed-size and very wide windows keep their own size, centred on the stage.
                guard error.recoveryStates.isEmpty, let size = error.refusal?.window else { throw error }
                try await self.windowManager.place(
                    id,
                    frame: CGRect(
                        x: (frame.midX - size.width / 2).rounded(), y: (frame.midY - size.height / 2).rounded(),
                        width: size.width, height: size.height))
            }
            self.zoomedWindow = ZoomedWindow(id: id, frame: home)
            do {
                try await WindowFocusOperations(backend: self.windowManager).focus(id) { await isCurrent() }
            } catch let error as WindowError {
                // The window is already in place. Bring it forward even if its app did not confirm focus.
                DiagnosticLog.shared.failure(error, operation: "carousel.focus", details: self.diagnosticContext)
                try? await self.windowManager.raise(id, focus: false)
            }
        }
    }

    /// Focuses the window once more if another app took over after it was placed.
    func confirmCarouselFocus(_ id: UUID, isCurrent: @escaping @MainActor () -> Bool) async {
        guard isCurrent(), await !windowManager.windowIsFocused(id) else { return }
        DiagnosticLog.shared.record("carousel.refocus", details: diagnosticContext)
        try? await WindowFocusOperations(backend: windowManager).focus(id) { await isCurrent() }
    }

    func returnCarouselWindow() async throws {
        try await runCarouselOperation { try await self.returnStagedWindow(unless: nil) }
    }

    private func returnStagedWindow(unless id: UUID?) async throws {
        guard let staged = zoomedWindow, staged.id != id else { return }
        guard originals[staged.id] != nil else {
            zoomedWindow = nil
            return
        }
        try await windowManager.place(staged.id, frame: staged.frame)
        zoomedWindow = nil
        // A visited tab must not stay in front of the one selected in its zone.
        if let zone = tabs.zone(of: staged.id), let selected = tabs.selected[zone], selected != staged.id {
            try await windowManager.raise(selected, focus: false)
        }
    }

    private func runCarouselOperation(_ work: @MainActor () async throws -> Void) async throws {
        while busy { try await Task.sleep(for: .milliseconds(10)) }
        guard !managementSuspended, !terminating else { throw CancellationError() }
        busy = true
        switchingTabs = true
        defer {
            switchingTabs = false
            busy = false
            scheduleRefresh()
            // The carousel ended while this window was moving.
            if carousel == nil, carouselInterrupted { layoutChanged() }
        }
        do { try await work() } catch {
            if let failure = error as? WindowError, !failure.recoveryStates.isEmpty { paused = true }
            throw error
        }
    }

    /// Leaves the carousel with its last window selected in its own zone. `others`
    /// are the selected windows of the other displays.
    func endCarousel(at id: UUID, focusing: Bool, others: [UUID]) {
        noteUserInteraction()
        guard !busy else {
            carouselInterrupted = true
            return
        }
        let revision = presentationRevision
        guard let zone = tabs.zone(of: id) else {
            finishCarouselReturn()
            return
        }
        perform(duringDiscovery: true) {
            // perform() has already returned the enlarged window to its frame.
            if focusing {
                self.tabs.select(id, in: zone)
                self.activeZone = zone
                // Activating an app can bring its unmanaged windows over the other zones.
                try await self.raiseSelections(
                    self.activeZones.filter { $0 != zone }.compactMap { self.tabs.selected[$0] } + others,
                    revision: revision)
                try await self.focus(id, revision: revision)
                // Raising the other zones can activate one of their apps a moment later.
                try await Task.sleep(for: .milliseconds(150))
                await self.confirmCarouselFocus(id) { self.presentationRevision == revision }
            } else if let selected = self.tabs.selected[zone], selected != id {
                try await self.windowManager.raise(selected, focus: false)
            }
        }
        // A rejected action (for example during a desktop change) retries when the desktop is back.
        if !busy { carouselInterrupted = true }
    }

    /// Puts back a window left enlarged when the desktop changed or SpaceTabs was paused.
    func finishInterruptedCarousel() {
        guard carouselInterrupted, !busy else { return }
        carouselInterrupted = false
        finishCarouselReturn()
    }

    private func finishCarouselReturn() {
        guard zoomedWindow != nil else {
            layoutChanged()
            return
        }
        perform(duringDiscovery: true) {}
        if !busy { carouselInterrupted = true }
    }
}

/// The windows one display brings to the carousel.
@MainActor struct CarouselGroup {
    let model: AppModel
    let name: String
    let portrait: Bool
    let windows: [UUID]
}
