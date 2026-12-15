import AppKit
import SpaceTabsCore

extension AppModel {
    func perform(
        allowPaused: Bool = false, duringDiscovery: Bool = false, allowUnavailableDisplay: Bool = false,
        drop: InteractionMeasurement? = nil, file: String = #fileID, function: String = #function, line: Int = #line,
        _ work: @escaping @MainActor () async throws -> Void
    ) {
        guard
            canPerform(
                allowPaused: allowPaused, duringDiscovery: duringDiscovery,
                allowUnavailableDisplay: allowUnavailableDisplay)
        else {
            drop?.finish(.rejected)
            return
        }
        busy = true
        operationTask = Task {
            let trace = DiagnosticOperation(
                function, details: diagnosticContext, file: file, function: function, line: line)
            defer { trace.finish() }
            do {
                try await restoreZoom()
                try await work()
            } catch is CancellationError {
                drop?.finish(.cancelled)
                DiagnosticLog.shared.record("operation.cancelled", details: ["operation": function])
            } catch {
                drop?.finish(.rejected)
                DiagnosticLog.shared.failure(
                    error, operation: function, details: diagnosticContext, file: file, function: function, line: line)
                if let failure = error as? WindowError, !failure.recoveryStates.isEmpty { paused = true }
                message = error.localizedDescription
            }
            busy = false
            saveLayout()
            if !terminating {
                layoutChanged()
                scheduleRefresh()
                restoreSavedSession(automatically: true)
                applyApplicationAssignments()
            }
        }
    }

    private func canPerform(allowPaused: Bool, duringDiscovery: Bool, allowUnavailableDisplay: Bool) -> Bool {
        guard !terminating else { return false }
        guard workspaceDesktopAvailable else {
            message = L10n.tr("Switch to this workspace’s desktop before arranging its windows.")
            return false
        }
        guard !busy, !scanning || duringDiscovery else {
            message = L10n.tr("Wait for the current operation to finish.")
            return false
        }
        guard !spaceTransitioning else {
            message = L10n.tr("Wait for the desktop transition to finish.")
            return false
        }
        guard !displayUnavailable || allowPaused || allowUnavailableDisplay else {
            message = L10n.tr(
                "The selected display is unavailable. Waiting for it to reconnect, or choose another display.")
            return false
        }
        guard allowPaused || !paused else {
            message = L10n.tr("Resume SpaceTabs to arrange windows.")
            return false
        }
        trusted = PermissionService.trusted
        guard trusted else {
            message = L10n.tr("Grant Accessibility access to continue.")
            return false
        }
        return true
    }
}
