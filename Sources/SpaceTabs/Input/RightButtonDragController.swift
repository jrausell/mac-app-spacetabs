import AppKit
import SpaceTabsCore
import SwiftUI

/// Filter only the chord. AX, UI rendering and placement happen outside the
/// callback. Event coordinates come directly from Quartz, never NSEvent cache.
@MainActor final class RightButtonDragController {
    private let feedback: DropFeedback
    // Keep unavailable starts passive so a normal right-click still belongs to the app.
    private var passiveDrag = RightDragState()
    private var passiveRequest: (issue: DropIssue, measurement: InteractionMeasurement?)?
    private var captureIssue: DropIssue?
    private weak var model: AppModel?
    private weak var diagnostics: InteractionDiagnostics?
    var modelAtPoint: ((CGPoint) -> AppModel?)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var motionTap: CFMachPort?
    private var motionSource: CFRunLoopSource?
    private var motionEnabled = false
    private var state = RightDragState()
    private var lease = RightDragCaptureLease()
    private var measurement: InteractionMeasurement?
    private var token: UUID?
    private var capture: Task<Void, Never>?
    private var drop: Task<Void, Never>?
    private var panels: [Zone: NSPanel] = [:]
    private var ghost: NSPanel?
    private var sourceFrame: CGRect?
    private var sourceTitle = L10n.tr("Window")
    private weak var previewModel: AppModel?
    private var hover: Zone?
    private var previewVisible = false
    private var attempted = false
    private var drawScheduled = false
    private var revision = 0
    private var interaction = 0
    private var rawDownCount = 0
    private var lastFlags: UInt64 = 0
    private var downCount = 0
    private var motionCount = 0
    private var dragMotionCount = 0
    private var plainMotionCount = 0
    private var captureCount = 0
    private var dropCount = 0
    private var motionReported = false
    private var journal: [String] = []
    init(feedback: DropFeedback) { self.feedback = feedback }

    private var available: Bool {
        guard let model else { return false }
        return model.preferences.controlRightDrag && model.dropBlocker == nil
    }
    private func workspace(at point: CGPoint) -> AppModel? {
        if let modelAtPoint { return modelAtPoint(point) }
        return model
    }
    private func destinationModel(at point: CGPoint) -> AppModel? {
        guard let target = workspace(at: point), target.dropBlocker == nil else { return nil }
        return target
    }
    private func frames(for model: AppModel) -> [Zone: CGRect] {
        guard let screen = model.screen else { return [:] }
        return model.zoneGeometry(on: screen).mapValues { $0.content.union($0.bar) }
    }
    func start(model: AppModel) {
        self.model = model
        diagnostics = model.interactionDiagnostics
        update()
    }
    func update() {
        guard let model else { return }
        if !available {
            cancel(reason: L10n.tr("Gesture cancelled. Window management is paused, unavailable, or disabled."))
        }
        if !model.preferences.controlRightDrag || !model.trusted || model.terminating {
            if !state.tracking { removeTap() }
            return
        }
        guard tap == nil, !attempted else { return }
        attempted = true
        guard let created = makeTap(RightDragState.buttonEventTypes),
            let runSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0),
            let motion = makeTap(RightDragState.motionEventTypes),
            let runMotion = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, motion, 0)
        else {
            record(
                L10n.tr(
                    "Control + right-drag is unavailable. Check Accessibility access or turn the gesture off and on to retry."
                )
            )
            return
        }
        tap = created
        source = runSource
        motionTap = motion
        motionSource = runMotion
        motionEnabled = false
        CGEvent.tapEnable(tap: motion, enable: false)
        CFRunLoopAddSource(CFRunLoopGetMain(), runSource, .commonModes)
        CFRunLoopAddSource(CFRunLoopGetMain(), runMotion, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        record(
            CGEvent.tapIsEnabled(tap: created)
                ? L10n.tr("Control + right-drag is ready.") : L10n.tr("macOS has not enabled the mouse filter."))
    }
    private func makeTap(_ types: [CGEventType]) -> CFMachPort? {
        CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) },
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let controller = Unmanaged<RightButtonDragController>.fromOpaque(context).takeUnretainedValue()
                let consumed = MainActor.assumeIsolated {
                    let consumed = controller.filter(type, event: event)
                    controller.updateMotionTap()
                    return consumed
                }
                return consumed ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    }
    /// Pointer moves and modifier changes only pass through SpaceTabs while a gesture is held.
    private func updateMotionTap() {
        let needed = state.tracking || passiveDrag.tracking
        guard let motionTap, motionEnabled != needed else { return }
        motionEnabled = needed
        CGEvent.tapEnable(tap: motionTap, enable: needed)
    }
    private func control(_ event: CGEvent) -> Bool {
        event.flags.intersection([.maskControl, .maskShift, .maskAlternate, .maskCommand]) == .maskControl
    }
    private func endPassiveDrag(_ outcome: InteractionOutcome) {
        passiveRequest?.measurement?.finish(outcome)
        passiveRequest = nil
        passiveDrag.reset()
    }
    private func filter(_ type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Switching the motion filter off also reports it as disabled. Only
            // a filter that should be running counts as an interruption.
            let buttonsStopped = tap.map { !CGEvent.tapIsEnabled(tap: $0) } ?? false
            let motionStopped = motionEnabled && motionTap.map { !CGEvent.tapIsEnabled(tap: $0) } ?? false
            guard buttonsStopped || motionStopped else { return false }
            if let motionTap { CGEvent.tapEnable(tap: motionTap, enable: false) }
            motionEnabled = false
            endPassiveDrag(.cancelled)
            cancel(reason: L10n.tr("macOS interrupted the gesture. The window has not moved."))
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            record(
                tap.map { CGEvent.tapIsEnabled(tap: $0) } == true
                    ? L10n.tr("The filter is active again. The previous gesture was cancelled.")
                    : L10n.tr("macOS disabled the gesture filter."))
            return false
        }
        if passiveDrag.tracking && type != .rightMouseDown {
            passiveDrag.update(at: event.unflippedLocation, controlHeld: control(event))
            if type == .rightMouseUp {
                if passiveDrag.isVisible, let passiveRequest {
                    feedback.request(at: passiveDrag.pointer).reject(passiveRequest.issue)
                    endPassiveDrag(.rejected)
                } else {
                    endPassiveDrag(.cancelled)
                }
            }
            return false
        }
        switch type {
        case .rightMouseDown:
            feedback.clear()
            endPassiveDrag(.superseded)
            if state.tracking || lease.pendingDrop {
                state.reset()
                clearCapture(outcome: .superseded)
            }
            if let modelAtPoint { model = modelAtPoint(event.unflippedLocation) }
            rawDownCount += 1
            lastFlags = event.flags.rawValue
            guard control(event) else {
                publishDiagnostics()
                return false
            }
            downCount += 1
            let request = diagnostics.map { InteractionMeasurement(.rightDrag, recorder: $0) }
            let leftDown = CGEventSource.buttonState(.combinedSessionState, button: .left)
            guard available, !leftDown else {
                if !leftDown, model?.preferences.controlRightDrag != false {
                    passiveRequest = (model?.dropBlocker ?? .unavailable, request)
                    passiveDrag.begin(at: event.unflippedLocation)
                } else {
                    request?.finish(.rejected)
                }
                record(
                    L10n.tr(
                        "Control + right-click received, but window management is unavailable or the left button is held."
                    ))
                return false
            }
            clearCapture()
            measurement = request
            let ticket = lease.begin()
            state.begin(at: event.unflippedLocation)
            motionReported = false
            revision = model?.desktopRevision ?? 0
            model?.noteUserInteraction()
            interaction = model?.presentationRevision ?? 0
            record(L10n.tr("Gesture received. Finding the window under the pointer…"))
            let point = event.location
            guard let model else { return true }
            let manager = model.windowManager
            capture = Task { [weak self] in
                do {
                    let result = try await manager.captureRightDrag(at: point)
                    guard let self, lease.accepts(ticket), !Task.isCancelled else {
                        await manager.discardDragCandidate(result.token)
                        return
                    }
                    token = result.token
                    captureCount += 1
                    ghost?.orderOut(nil)
                    ghost?.contentView = nil
                    ghost = nil
                    sourceTitle = result.title.isEmpty ? L10n.tr("Window") : result.title
                    sourceFrame = LayoutEngine.appKitFrame(
                        from: result.initialFrame, primaryDisplayTop: NSScreen.screens.first?.frame.maxY ?? 0)
                    record(
                        lease.pendingDrop
                            ? L10n.tr("Window found. Completing the assignment…")
                            : L10n.tr("Window found. Drag to a zone and release the right button."))
                    scheduleDraw()
                } catch {
                    guard let self, lease.accepts(ticket), !Task.isCancelled else { return }
                    // Report only after a real drop. Releasing Control or clicking without
                    // dragging must stay quiet, even if capture failed immediately.
                    captureIssue = .failure(error, fallback: .capture)
                    record(L10n.tr("Could not capture the window: \(error.localizedDescription)"))
                    scheduleDraw()
                }
            }
            return true
        case .rightMouseDragged, .mouseMoved:
            if state.tracking && !control(event) {
                cancel(reason: L10n.tr("Assignment cancelled when Control was released."))
            }
            guard state.receiveMotion(type, pointer: event.unflippedLocation, controlHeld: control(event)) else {
                return false
            }
            motionCount += 1
            if type == .mouseMoved { plainMotionCount += 1 } else { dragMotionCount += 1 }
            if !available || model?.desktopRevision != revision {
                cancel(reason: L10n.tr("Gesture cancelled because the desktop or manager state changed."))
            }
            if state.dragged && !state.cancelled && !motionReported {
                motionReported = true
                measurement?.beganDragging(at: Double(event.timestamp) / 1e9)
                record(
                    L10n.tr(
                        "Pointer movement received from Quartz\(token == nil ? L10n.tr("; waiting for the window capture") : "")."
                    ))
            }
            scheduleDraw()
            return type == .rightMouseDragged
        case .flagsChanged:
            if state.tracking && !control(event) {
                cancel(reason: L10n.tr("Assignment cancelled when Control was released."))
            }
            return false
        case .rightMouseUp:
            guard state.tracking else { return false }
            defer { Task { [weak self] in self?.update() } }
            state.update(at: event.unflippedLocation, controlHeld: control(event))
            let wasDragged = state.dragged
            let wasCancelled = state.cancelled
            let point = event.unflippedLocation
            let proposed = workspace(at: point)
            let receiver = proposed?.dropBlocker == nil ? proposed : nil
            let frames = receiver.map { self.frames(for: $0) } ?? [:]
            let destination =
                available && model?.desktopRevision == revision
                ? state.end(controlHeld: control(event), zones: frames) : nil
            state.reset()
            scheduleDraw()
            guard let destination, let model, let receiver else {
                clearCapture(outcome: wasCancelled || !wasDragged ? .cancelled : .rejected)
                if wasDragged && !wasCancelled {
                    let issue = DropIssue.missedTarget(proposed)
                    record(issue.message)
                    feedback.request(at: point).reject(issue)
                } else if !wasCancelled {
                    record(L10n.tr("Click without dragging. The window has not moved."))
                }
                return true
            }
            lease.dropped()
            measurement?.dropped(at: Double(event.timestamp) / 1e9)
            let request = feedback.request(at: point, measurement: measurement)
            let ticket = lease.generation
            let desktop = revision
            let userRevision = interaction
            let target = frames[destination]
            let receiverDesktop = receiver.desktopRevision
            let receiverInteraction = receiver.presentationRevision
            let pendingCapture = capture
            record(
                token == nil
                    ? L10n.tr("Dropped in \(destination.title); waiting for the window capture…")
                    : L10n.tr("Dropped in \(destination.title); preparing the assignment…"))
            drop = Task { [weak self, weak model] in
                await pendingCapture?.value
                guard let self, let model, lease.accepts(ticket), !Task.isCancelled else { return }
                let manager = model.windowManager
                guard let candidate = token else {
                    request.reject(captureIssue ?? .capture)
                    measurement = nil
                    record(L10n.tr("No valid window was found."))
                    lease.invalidate()
                    return
                }
                token = nil
                do {
                    for _ in 0..<50 where model.busy || receiver.busy { try await Task.sleep(for: .milliseconds(20)) }
                    guard !Task.isCancelled, lease.accepts(ticket), available, model.desktopRevision == desktop,
                        model.presentationRevision == userRevision, destinationModel(at: point) === receiver,
                        receiver.desktopRevision == receiverDesktop,
                        receiver.presentationRevision == receiverInteraction,
                        self.frames(for: receiver)[destination] == target
                    else {
                        await manager.discardDragCandidate(candidate)
                        finishSupersededDrop(ticket)
                        return
                    }
                    let window = try await manager.finishDragCandidate(candidate)
                    guard !Task.isCancelled, lease.accepts(ticket), available, model.desktopRevision == desktop,
                        model.presentationRevision == userRevision, destinationModel(at: point) === receiver,
                        receiver.desktopRevision == receiverDesktop,
                        receiver.presentationRevision == receiverInteraction,
                        self.frames(for: receiver)[destination] == target
                    else {
                        finishSupersededDrop(ticket)
                        return
                    }
                    lease.invalidate()
                    dropCount += 1
                    measurement = nil
                    receiver.assignDraggedWindow(window, to: destination, drop: request)
                    record(L10n.tr("Assignment requested for zone \(destination.title)."))
                } catch {
                    await manager.discardDragCandidate(candidate)
                    guard lease.invalidate(ifCurrent: ticket) else { return }
                    measurement = nil
                    if Task.isCancelled {
                        request.cancel()
                    } else {
                        request.reject(.failure(error, fallback: .stale))
                        record(L10n.tr("Could not assign the window: \(error.localizedDescription)"))
                        model.message = error.localizedDescription
                    }
                }
            }
            return true
        default: return false
        }
    }
    private func finishSupersededDrop(_ ticket: UUID) {
        guard lease.invalidate(ifCurrent: ticket) else { return }
        measurement?.finish(.superseded)
        measurement = nil
        record(L10n.tr("Assignment cancelled by a newer action or layout change."))
    }
    private func record(_ stage: String) {
        journal.append("\(Date.now.formatted(date: .omitted, time: .standard)) · \(stage)")
        if journal.count > 12 { journal.removeFirst(journal.count - 12) }
        model?.rightDragStatus = stage
        publishDiagnostics()
    }
    private func publishDiagnostics() {
        let enabled = tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false
        model?.rightDragDetails =
            L10n.tr(
                "Filter active: \(enabled)\nRight-button presses received: \(rawDownCount)\nLast Quartz modifiers: 0x\(String(lastFlags, radix: 16))\nControl + right-clicks received: \(downCount)\nPointer movements: \(motionCount) (drag: \(dragMotionCount), mouseMoved: \(plainMotionCount))\nWindows captured: \(captureCount)\nAssignments requested: \(dropCount)\n"
            )
            + journal.joined(separator: "\n")
    }
    private func scheduleDraw() {
        guard !drawScheduled else { return }
        drawScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in
            guard let self else { return }
            self.drawScheduled = false
            self.draw()
        }
    }
    private func draw() {
        // Do not cover the hit-test point with our own AX windows while the
        // asynchronous capture is still resolving the original application.
        guard state.isVisible, token != nil, let origin = state.origin, let sourceFrame, let model else {
            hide()
            return
        }
        let previewFrame = sourceFrame.offsetBy(dx: state.pointer.x - origin.x, dy: state.pointer.y - origin.y)
        if ghost == nil {
            let panel = makePanel()
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
            panel.contentView = NSHostingView(
                rootView: RightDragGhost(title: sourceTitle, color: model.tabAppearance.dragBorderColor))
            ghost = panel
        }
        if let ghost {
            if ghost.frame != previewFrame { ghost.setFrame(previewFrame, display: true) }
            if !ghost.isVisible {
                ghost.orderFrontRegardless()
                measurement?.requestedOutline()
            }
        }
        let receiver = destinationModel(at: state.pointer)
        if previewModel !== receiver {
            for panel in panels.values { panel.orderOut(nil) }
            previewVisible = false
            previewModel = receiver
        }
        guard let receiver else { return }
        let frames = frames(for: receiver)
        let hovered = Zone.allCases.first { frames[$0]?.contains(state.pointer) == true }
        if previewVisible && hover == hovered { return }
        hover = hovered
        previewVisible = true
        for zone in receiver.activeZones {
            guard let frame = frames[zone] else { continue }
            let panel = panels[zone] ?? makePanel()
            panels[zone] = panel
            ZoneDropOverlay(zone: zone, highlighted: zone == hovered, destination: receiver).show(in: panel)
            panel.setFrame(frame, display: true)
            panel.orderFrontRegardless()
        }
    }
    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        panel.setAccessibilityElement(false)
        return panel
    }
    private func hide() {
        for panel in panels.values where panel.isVisible { panel.orderOut(nil) }
        if ghost?.isVisible == true { ghost?.orderOut(nil) }
        hover = nil
        previewVisible = false
    }
    private func clearCapture(outcome: InteractionOutcome = .cancelled) {
        captureIssue = nil
        measurement?.finish(outcome)
        measurement = nil
        lease.invalidate()
        capture?.cancel()
        capture = nil
        drop?.cancel()
        drop = nil
        if let token, let model { Task { await model.windowManager.discardDragCandidate(token) } }
        token = nil
        sourceFrame = nil
        scheduleDraw()
    }
    private func cancel(reason: String) {
        let live = (state.tracking && !state.cancelled) || lease.pendingDrop
        state.cancel()
        clearCapture()
        if live { record(reason) }
    }
    private func removeTap() {
        endPassiveDrag(.cancelled)
        guard tap != nil || attempted else { return }
        for source in [source, motionSource].compactMap({ $0 }) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        for tap in [tap, motionTap].compactMap({ $0 }) {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
        motionTap = nil
        motionSource = nil
        motionEnabled = false
        attempted = false
        record(L10n.tr("Control + right-drag is disabled."))
    }
    func stop() {
        feedback.clear()
        cancel(reason: L10n.tr("Gesture stopped."))
        state.reset()
        hide()
        removeTap()
    }
}

private struct RightDragGhost: View {
    private let localization = AppLocalization.shared
    let title: String
    let color: TabColor
    var body: some View {
        let _ = localization.language
        RoundedRectangle(cornerRadius: 12)
            .fill(Color(tabColor: color).opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 12).strokeBorder(
                    Color(tabColor: color).opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [8, 4]))
            )
            .overlay(alignment: .top) {
                Text(title).font(.callout.bold()).lineLimit(1)
                    .foregroundStyle(color.usesLightText ? Color.white : Color.black)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color(tabColor: color), in: Capsule()).padding(12)
            }
            .padding(3)
            .accessibilityHidden(true)
    }
}
