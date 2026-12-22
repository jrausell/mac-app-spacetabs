import AppKit
import SpaceTabsCore

/// Runs one carousel session. Steps only move pictures; the real windows follow
/// once the choice settles, so holding the shortcut never queues window moves.
@MainActor final class WindowCarousel {
    /// The workspace of the display that shows the carousel.
    private weak var model: AppModel?
    private let groups: [CarouselGroup]
    /// The workspace whose window is enlarged. It keeps the frame to return to.
    private var staged: AppModel?
    private let screen: NSScreen
    private var state: CarouselState
    private let images = WindowImages()
    private var pictures: [UUID: CGImage] = [:]
    private let faces: [UUID: CarouselFace]
    private var overlay: CarouselOverlay!
    private var strip: CarouselStrip!
    /// Arranges real windows until they match `state`. There is never more than one.
    private var runner: Task<Void, Never>?
    private var loader: Task<Void, Never>?
    private var ended = false
    private var leaving = false
    private var lastSettled = ContinuousClock.now
    private var generation = 0

    init(model: AppModel, screen: NSScreen, state: CarouselState, groups: [CarouselGroup]) {
        self.model = model
        self.groups = groups
        if model.zoomedWindow != nil { staged = model }
        self.screen = screen
        self.state = state
        faces = Dictionary(
            uniqueKeysWithValues: state.windows.map { id in
                let owner = groups.first { $0.windows.contains(id) }?.model
                return (id, CarouselFace(snapshot: owner?.windows.first { $0.id == id }))
            })
        let visible = model.layoutVisibleFrame(on: screen)
        overlay = CarouselOverlay(
            screen: screen, visibleFrame: visible, state: state, faces: faces,
            clicked: { [weak self] in self?.leave(focusing: true) },
            topHovered: { [weak self] in self?.strip.show() })
        let width = CGFloat(state.windows.count) * 122 + CGFloat(groups.count) * 24 + 48
        strip = CarouselStrip(frame: CarouselGeometry.strip(in: visible, width: max(420, width))) {
            [weak self] id in self?.choose(id)
        }
    }

    private var visibleFrame: CGRect { model?.layoutVisibleFrame(on: screen) ?? screen.visibleFrame }
    private var stage: CGRect { CarouselGeometry.stage(in: visibleFrame, fillsScreen: state.fillsScreen) }
    private var displayID: CGDirectDisplayID {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    }
    private var primaryTop: CGFloat { NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY }
    private func owner(_ id: UUID) -> AppModel? { groups.first { $0.windows.contains(id) }?.model }
    private func snapshot(_ id: UUID) -> WindowSnapshot? { owner(id)?.windows.first { $0.id == id } }
    func isShown(by model: AppModel) -> Bool { self.model === model }
    private func number(_ id: UUID) -> UInt32? { snapshot(id)?.windowNumber }
    private func currentFrame(_ id: UUID) async -> CGRect? {
        guard let frame = try? await model?.windowManager.frame(id) else { return nil }
        return LayoutEngine.appKitFrame(from: frame, primaryDisplayTop: primaryTop)
    }

    // MARK: - Commands

    func start() {
        updateStrip()
        runner = Task { [weak self] in
            guard let self else { return }
            let id = state.current
            await cover(id, at: await currentFrame(id) ?? stage, entering: true)
            guard !ended else { return }
            DiagnosticLog.shared.record(
                "carousel.start",
                details: [
                    "windows": String(state.windows.count), "allowed": String(PermissionService.windowPreviewsAllowed),
                    "picture": String(pictures[id] != nil),
                ])
            overlay.enter()
            strip.show()
            loadPictures()
            await arrange()
        }
        adoptRunner()
    }

    func handle(_ action: ShortcutManager.Action) {
        switch action {
        case .carousel: leave(focusing: true)
        case .previous, .focusLeft: step(-1)
        case .next, .focusRight: step(1)
        case .zoom: toggleFill()
        // Other actions refer to zones, which are out of reach until the carousel ends.
        default: NSSound.beep()
        }
    }

    private func step(_ direction: Int) {
        guard !leaving, !ended, state.step(direction) else { return }
        change()
    }

    private func choose(_ id: UUID) {
        guard !leaving, !ended, state.select(id) else { return }
        change()
    }

    private func toggleFill() {
        guard !leaving, !ended else { return }
        state.fillsScreen.toggle()
        change()
    }

    private func change() {
        generation += 1
        updateStrip()
        strip.show()
        if overlay.visible {
            overlay.update(to: state)
            return
        }
        // The window on stage is real: replace it with its picture before moving anything.
        guard runner == nil else { return }
        runner = Task { [weak self] in
            guard let self else { return }
            // A window that just closed has no picture to start from.
            let enlarged = staged?.zoomedWindow?.id
            let shown = enlarged.flatMap { state.windows.contains($0) ? $0 : nil } ?? state.current
            await cover(shown, at: await currentFrame(shown) ?? stage, entering: false)
            guard !ended else { return }
            overlay.update(to: state)
            await arrange()
        }
        adoptRunner()
    }

    /// Shutdown waits for the model's current operation, so it includes this one.
    private func adoptRunner() {
        for group in groups where !group.model.busy { group.model.operationTask = runner }
    }

    // MARK: - Pictures

    private func cover(_ id: UUID, at frame: CGRect, entering: Bool) async {
        await images.refresh()
        let (display, size, window) = (displayID, screen.frame.size, number(id))
        async let desktop = images.desktop(on: display, size: size, excluding: window)
        async let image = images.window(window, maximumWidth: 2560)
        let (backdrop, picture) = await (desktop, image)
        guard !ended else { return }
        if let picture { store(picture, for: id) }
        overlay.appear(backdrop: backdrop, showing: id, at: frame, entering: entering)
        // Let the window server show the picture before the window under it moves.
        try? await Task.sleep(for: .milliseconds(backdrop == nil ? 150 : 24))
        overlay.hideShade()
    }

    private func store(_ image: CGImage, for id: UUID) {
        pictures[id] = image
        overlay.setImage(image, for: id)
        updateStrip()
    }

    private func loadPictures() {
        loader = Task { [weak self] in
            // Neighbours first: they are the next ones the user can reach.
            guard
                let ids = self?.state.windows.sorted(by: { first, second in
                    abs(self?.state.offset(of: first) ?? 0) < abs(self?.state.offset(of: second) ?? 0)
                })
            else { return }
            for id in ids {
                guard let self, !ended, !Task.isCancelled else { return }
                guard pictures[id] == nil, let image = await images.window(number(id), maximumWidth: 1600) else {
                    continue
                }
                store(image, for: id)
            }
        }
    }

    private func updateStrip() {
        guard let model else { return }
        strip.model.groups = groups.enumerated().compactMap { index, group in
            let items = group.windows.filter(state.windows.contains).map { id in
                CarouselStripItem(
                    id: id, name: faces[id]?.name ?? "", title: faces[id]?.title ?? "", icon: faces[id]?.icon,
                    image: pictures[id])
            }
            return items.isEmpty
                ? nil : CarouselStripGroup(id: index, name: group.name, portrait: group.portrait, items: items)
        }
        strip.model.current = state.current
        func key(_ action: ShortcutManager.Action) -> String {
            (model.preferences.shortcuts[action.rawValue] ?? action.defaultBinding).display
        }
        strip.model.hint = L10n.tr(
            "\(key(.previous)) \(key(.next)) Change window · \(key(.zoom)) Full screen · \(key(.carousel) + " / ⌃⌥⎋") Exit"
        )
    }

    // MARK: - Real windows

    /// Repeats until the window on stage is the one the user last chose.
    private func arrange() async {
        while !ended, !leaving, let owner = owner(state.current) {
            let goal = generation
            let id = state.current
            // Wait for a pause in the steps, not for the animation.
            if let staged, let window = staged.zoomedWindow?.id, window != id {
                do {
                    try await staged.returnCarouselWindow()
                    self.staged = nil
                } catch {
                    // Its workspace tries again when the carousel ends.
                    staged.carouselInterrupted = true
                }
                await images.refresh()
                overlay.updateBackdrop(
                    await images.desktop(on: displayID, size: screen.frame.size, excluding: number(id)))
            }
            try? await Task.sleep(for: .milliseconds(120))
            guard goal == generation, !ended, !leaving else { continue }
            staged = owner
            do {
                try await owner.stageCarouselWindow(
                    id, frame: LayoutEngine.accessibilityFrame(from: stage, primaryDisplayTop: primaryTop)
                ) { [weak self] in
                    guard let self else { return false }
                    return goal == generation && !ended && !leaving
                }
            } catch is CancellationError {
                if owner.managementSuspended || owner.terminating { break }
                continue
            } catch {
                DiagnosticLog.shared.failure(error, operation: "carousel.stage", details: owner.diagnosticContext)
                model?.message = error.localizedDescription
                guard goal == generation, !ended, !leaving else { continue }
                skip(id)
                continue
            }
            // Show the window at its new size, then hand over to the real one.
            await images.refresh()
            if let image = await images.window(number(id), maximumWidth: 2560) { store(image, for: id) }
            let frame = await currentFrame(id) ?? stage
            guard goal == generation, !ended, !leaving else { continue }
            overlay.enlarge(id, to: frame)
            await overlay.settle { goal == generation && !ended && !leaving }
            guard goal == generation, !ended, !leaving else { continue }
            // Raising windows can activate another app a moment later.
            await owner.confirmCarouselFocus(id) { goal == self.generation && !self.ended && !self.leaving }
            guard goal == generation, !ended, !leaving else { continue }
            overlay.reveal(windowNumber: number(id))
            lastSettled = .now
            break
        }
        runner = nil
    }

    /// An app that refuses to be enlarged leaves the carousel; the rest stay.
    private func skip(_ id: UUID) {
        guard let next = state.removing([id]) else {
            leaving = true
            finish(at: id, focusing: true)
            return
        }
        state = next
        overlay.replace(next)
        change()
    }

    // MARK: - Ending

    func leave(focusing: Bool) {
        guard !leaving, !ended else { return }
        leaving = true
        let arranging = runner
        runner = Task { [weak self] in
            await arranging?.value
            guard let self, !ended else { return }
            let id = state.current
            let owner = owner(id)
            let home = owner?.zoomedWindow.flatMap { $0.id == id ? $0.frame : nil }
            guard focusing, let home else {
                finish(at: id, focusing: focusing)
                return
            }
            if !overlay.visible {
                await cover(id, at: await currentFrame(id) ?? stage, entering: false)
                guard !ended else { return }
            }
            overlay.leave(to: LayoutEngine.appKitFrame(from: home, primaryDisplayTop: primaryTop))
            // Keep the pictures up while the real window goes back underneath.
            end(at: id, focusing: true)
            await owner?.operationTask?.value
            await overlay.settle { true }
            overlay.close(fading: true)
        }
    }

    private func finish(at id: UUID, focusing: Bool) {
        end(at: id, focusing: focusing)
        overlay.close(fading: true)
    }

    private func end(at id: UUID, focusing: Bool) {
        let owner = owner(id)
        release(to: owner)
        let others = groups.filter { $0.model !== owner }
        owner?.endCarousel(
            at: id, focusing: focusing,
            others: others.flatMap { group in group.model.activeZones.compactMap { group.model.tabs.selected[$0] } })
        for group in others { group.model.layoutChanged() }
    }

    /// Ends the session for every display. `owner` puts its own window back; any
    /// other workspace with an enlarged window is told to do it when it can.
    private func release(to owner: AppModel?) {
        ended = true
        loader?.cancel()
        strip.close()
        pictures.removeAll()
        for group in groups { group.model.carousel = nil }
        model?.carousel = nil
        if let staged, staged !== owner { staged.carouselInterrupted = true }
        staged = nil
    }

    /// Another action is about to move windows, or a desktop is no longer available.
    func dismiss(by caller: AppModel? = nil) {
        guard !ended else { return }
        release(to: caller)
        overlay.close(fading: true)
        for group in groups where group.model !== caller { group.model.layoutChanged() }
    }

    /// The user went to another app, so the carousel ends without taking focus back.
    func applicationActivated(_ pid: Int32) {
        guard !ended, !leaving, runner == nil, lastSettled.duration(to: .now) > .milliseconds(600),
            pid != ProcessInfo.processInfo.processIdentifier, pid != snapshot(state.current)?.pid
        else { return }
        leave(focusing: false)
    }

    func windowsClosed(_ ids: Set<UUID>) {
        guard !ended, !leaving, !ids.isDisjoint(with: state.windows) else { return }
        let current = state.current
        guard let next = state.removing(ids) else {
            leaving = true
            finish(at: current, focusing: false)
            return
        }
        state = next
        overlay.replace(next)
        if next.current == current { updateStrip() } else { change() }
    }
}
