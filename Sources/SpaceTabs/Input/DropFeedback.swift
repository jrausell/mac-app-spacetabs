import AppKit
import SpaceTabsCore

/// Keep raw AX errors, document names and storage paths in Diagnostics.
enum DropIssue: Equatable {
    case unavailable, paused, permission, busy, outside, capture, stale, ownership, recovery, storage, placement
    case size(FrameRefusal?)
    case fullScreen, dialog, unsupported, otherMonitor

    var message: String {
        switch self {
        case .unavailable: L10n.tr("No active workspace here. Open one on this desktop from the SpaceTabs menu.")
        case .paused: L10n.tr("Window management is paused. Resume it in SpaceTabs and try again.")
        case .permission: L10n.tr("Accessibility access is missing. Allow SpaceTabs in System Settings.")
        case .busy: L10n.tr("SpaceTabs is busy. Wait for the current operation to finish and try again.")
        case .outside: L10n.tr("No zone at this point. Drop inside a highlighted zone.")
        case .otherMonitor:
            L10n.tr("To assign a window on another monitor, hold Control and drag it with the right button.")
        case .capture: L10n.tr("Could not capture this window. Start inside a standard app window.")
        case .stale: L10n.tr("The window is no longer available. Bring it to the front and drag it again.")
        case .ownership: L10n.tr("Could not transfer this window. Check that both workspaces are open and visible.")
        case .size(let refusal?):
            L10n.tr(
                "This window stays at \(Int(refusal.window.width)) × \(Int(refusal.window.height)) pt, but the zone is \(Int(refusal.zone.width)) × \(Int(refusal.zone.height)) pt. Make the window smaller or hide its sidebar, then try again, or enlarge the zone."
            )
        case .size: L10n.tr("The window refused this size or position. Enlarge the zone or try another one.")
        case .fullScreen: L10n.tr("Leave native full screen before assigning this window.")
        case .dialog: L10n.tr("Close this window's dialog before arranging it.")
        case .unsupported: L10n.tr("This window cannot be arranged. Try a resizable app window.")
        case .recovery: L10n.tr("SpaceTabs paused after a failed restore. Use Release to recover the window.")
        case .storage: L10n.tr("Could not save this change. Check Diagnostics before trying again.")
        case .placement: L10n.tr("Could not place this window. Check Diagnostics for details.")
        }
    }

    @MainActor static func missedTarget(_ target: AppModel?, nativeSource: AppModel? = nil) -> DropIssue {
        guard let target else { return .unavailable }
        if let issue = target.dropBlocker { return issue }
        if let nativeSource, nativeSource !== target { return .otherMonitor }
        return .outside
    }

    static func failure(_ error: Error, fallback: DropIssue = .placement) -> DropIssue {
        if error is ConfigurationError { return .storage }
        let operation = error as? WindowOperationError
        if let operation, !operation.recoveryStates.isEmpty { return .recovery }
        switch WindowOperationError.Cause(error) {
        case .access(.permission): return .permission
        case .access(.invalidWindow): return .stale
        case .access(.unsupported): return .unsupported
        case .dialog: return .dialog
        case .fullScreen: return .fullScreen
        case .frameRejected: return .size(operation?.refusal)
        default: return fallback
        }
    }
}

extension AppModel {
    var dropBlocker: DropIssue? {
        if !trusted { return .permission }
        if paused { return .paused }
        if !workspaceDesktopAvailable || displayUnavailable { return .unavailable }
        if managementSuspended || resizingColumns || resizingRows || demo || terminating { return .busy }
        return nil
    }
}

/// A verified placement stays accepted even if the subsequent focus request fails.
@MainActor final class WindowDrop {
    private let measurement: InteractionMeasurement?
    private var onRejection: ((DropIssue) -> Void)?

    init(measurement: InteractionMeasurement? = nil, onRejection: @escaping (DropIssue) -> Void) {
        self.measurement = measurement
        self.onRejection = onRejection
    }

    func accept() { finish(.accepted) }
    func cancel() { finish(.cancelled) }
    func reject(_ reason: DropIssue) { finish(.rejected, reason: reason) }

    private func finish(_ outcome: InteractionOutcome, reason: DropIssue? = nil) {
        guard let report = onRejection else { return }
        onRejection = nil
        measurement?.finish(outcome)
        if let reason { report(reason) }
    }
}

/// Both gestures share one generation. A previous placement may finish after another drag starts.
@MainActor final class DropFeedback {
    typealias Dismiss = @MainActor () -> Void
    private let present: @MainActor (DropIssue, CGPoint) -> Dismiss
    private var generation = 0
    private var displayTask: Task<Void, Never>?

    init(present: @escaping @MainActor (DropIssue, CGPoint) -> Dismiss = DropNotice.present) {
        self.present = present
    }

    func clear() {
        generation += 1
        displayTask?.cancel()
        displayTask = nil
    }

    func request(at point: CGPoint, measurement: InteractionMeasurement? = nil) -> WindowDrop {
        let ticket = generation
        return WindowDrop(measurement: measurement) { [weak self] issue in
            guard let self, ticket == generation else { return }
            displayTask?.cancel()
            // Event callbacks must return before AppKit creates or dismisses a panel.
            displayTask = Task { [present] in
                guard !Task.isCancelled else { return }
                let dismiss = present(issue, point)
                try? await Task.sleep(for: .seconds(4))
                dismiss()
            }
        }
    }
}
