import Foundation
import SpaceTabsCore
import Testing

@testable import SpaceTabs

@Test func dropAdviceUsesTheFailureTypeWithoutCopyingPrivateDetails() {
    let details = "/private/untitled-document"
    let stale = WindowAccessError(.invalidWindow, attribute: "AXPosition", detail: details)
    #expect(DropIssue.failure(stale) == .stale)
    #expect(DropIssue.failure(WindowError(message: details, cause: .access(.permission))) == .permission)
    #expect(DropIssue.failure(WindowError(message: details, cause: .frameRejected)) == .size(nil))
    let refusal = FrameRefusal(window: CGSize(width: 701, height: 720), zone: CGSize(width: 640, height: 720))
    let refused = DropIssue.failure(WindowError(message: details, cause: .frameRejected, refusal: refusal))
    #expect(refused == .size(refusal))
    #expect(refused.message.contains("701 × 720") && refused.message.contains("640 × 720"))
    #expect(DropIssue.failure(WindowError(message: details, cause: .access(.unsupported))) == .unsupported)
    #expect(DropIssue.failure(WindowError(message: details, cause: .dialog)) == .dialog)
    #expect(DropIssue.failure(WindowError(message: details, cause: .fullScreen)) == .fullScreen)
    #expect(DropIssue.failure(ConfigurationError(details)) == .storage)
    let recovery = WindowError(
        message: details, recoveryStates: [UUID(): OriginalWindowState(frame: .zero, minimized: false)],
        cause: .frameRejected)
    #expect(DropIssue.failure(recovery) == .recovery)
    #expect(!DropIssue.failure(recovery).message.contains(details))
}

@MainActor @Test func nativeTransferAdviceOnlyAppliesToAnotherAvailableWorkspace() {
    let source = AppModel()
    let other = AppModel()
    source.trusted = true
    other.trusted = true
    #expect(DropIssue.missedTarget(nil, nativeSource: source) == .unavailable)
    #expect(DropIssue.missedTarget(source, nativeSource: source) == .outside)
    #expect(DropIssue.missedTarget(other, nativeSource: source) == .otherMonitor)
    #expect(DropIssue.missedTarget(other) == .outside)
    other.paused = true
    #expect(DropIssue.missedTarget(other, nativeSource: source) == .paused)
    #expect(DropIssue.missedTarget(other) == .paused)
}

@MainActor @Test func rejectedDropsStayOnTheirOwnWorkspaceAndKeepTheExistingTabs() {
    let model = AppModel()
    model.trusted = true
    let selected = UUID()
    model.tabs.assign(selected, to: .b)
    let window = WindowSnapshot(
        id: UUID(), pid: 123, appName: "Browser", identity: WindowIdentity(bundleID: "test.browser", title: "Work"),
        state: OriginalWindowState(frame: CGRect(x: 0, y: 0, width: 800, height: 600), minimized: false))
    var failures: [DropIssue] = []
    func attempt() {
        let request = WindowDrop { failures.append($0) }
        model.assignDraggedWindow(window, to: .b, drop: request)
    }
    model.workspaceDesktopAvailable = false
    attempt()
    model.workspaceDesktopAvailable = true
    model.paused = true
    attempt()
    model.paused = false
    model.windowIsEligible = { _ in false }
    attempt()
    model.transferDraggedWindow = { _, _, drop in
        drop.reject(.paused)
        return false
    }
    attempt()
    #expect(failures == [.unavailable, .paused, .ownership, .paused])
    #expect(model.tabs.selected[.b] == selected)
    #expect(model.tabs.zone(of: window.id) == nil)
    #expect(model.windows.isEmpty && model.originals.isEmpty && model.operationTask == nil)
}

@MainActor @Test func onlyTheFirstOutcomeCanReportARejectedDrop() {
    var notices: [DropIssue] = []
    let recorder = InteractionDiagnostics()
    let placed = WindowDrop(measurement: InteractionMeasurement(.rightDrag, recorder: recorder)) { notices.append($0) }
    placed.accept()
    placed.reject(.placement)
    let cancelled = WindowDrop { notices.append($0) }
    cancelled.cancel()
    cancelled.reject(.stale)
    let late = WindowDrop(measurement: InteractionMeasurement(.rightDrag, recorder: recorder)) { notices.append($0) }
    recorder.reset()
    late.reject(.size(nil))
    late.reject(.ownership)
    #expect(notices == [.size(nil)])
    #expect(recorder.samples.drags.total == 0)
}

@MainActor @Test func newInputDismissesVisibleAdviceAndDiscardsDelayedFailures() async throws {
    var shown: [DropIssue] = []
    var dismissed = 0
    let point = CGPoint(x: -520, y: 810)
    let feedback = DropFeedback { issue, location in
        #expect(location == point)
        shown.append(issue)
        return { dismissed += 1 }
    }
    let old = feedback.request(at: .zero)
    let queued = feedback.request(at: .zero)
    queued.reject(.busy)
    #expect(shown.isEmpty)
    feedback.clear()
    old.reject(.ownership)
    feedback.request(at: point).reject(.paused)
    for _ in 0..<50 where shown.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
    #expect(shown == [.paused])
    feedback.clear()
    for _ in 0..<50 where dismissed == 0 { try await Task.sleep(for: .milliseconds(5)) }
    #expect(dismissed == 1 && shown == [.paused])
}

@MainActor @Test func dropAdviceFitsAtTheEdgesOfAnOffsetPortraitDisplay() {
    let visible = CGRect(x: -1072, y: -832, width: 1064, height: 1880)
    for x in [visible.minX, visible.midX, visible.maxX] {
        for y in [visible.minY, visible.midY, visible.maxY] {
            let point = CGPoint(x: x, y: y)
            let frame = DropNotice.frame(near: point, size: CGSize(width: 320, height: 96), visible: visible)
            #expect(visible.contains(frame))
            #expect(!frame.contains(point))
        }
    }
}
