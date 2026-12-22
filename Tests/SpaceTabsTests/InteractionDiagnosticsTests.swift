import Foundation
import SpaceTabsCore
import Testing

@testable import SpaceTabs

@MainActor @Test func clickLatencyIncludesQueueingButFocusWaitStartsAtTheAppRequest() {
    let recorder = InteractionDiagnostics()
    let click = InteractionMeasurement(.click, recorder: recorder)
    click.click(releasedAt: 10, highlightDelay: 0.008)
    click.requestingFocus(at: 10.25)
    click.finish(.accepted, at: 10.375)
    click.finish(.cancelled, at: 11)

    let rejected = InteractionMeasurement(.click, recorder: recorder)
    rejected.click(releasedAt: 12, highlightDelay: 0.005)
    rejected.requestingFocus(at: 13)
    rejected.finish(.rejected, at: 15)

    let samples = recorder.samples
    #expect(samples.clicks.total == 2)
    #expect(samples.clicks.accepted == 1 && samples.clicks.rejected == 1)
    #expect(samples.clicks.cancelled == 0)
    #expect(samples.highlight.milliseconds == [8, 5])
    #expect(samples.focusWait.milliseconds == [125])
    #expect(samples.verifiedFocus.milliseconds == [375])
}

@MainActor @Test func supersededAndCancelledTabClicksCountEvenBeforeTheirWorkStarts() async {
    let model = AppModel()
    model.configurationBlocked = true
    let first = UUID()
    let second = UUID()
    let click = TabClickTiming(releasedAt: 1, highlightDelay: 0.001)
    model.tabs.assign(first, to: .b)
    model.tabs.assign(second, to: .b, selecting: false)
    model.select(second, zone: .b, clickTiming: click)
    model.select(first, zone: .b, clickTiming: click)
    model.tabSelectionRunner.cancel()
    await model.tabSelectionRunner.wait()
    model.paused = true
    model.select(second, zone: .b, clickTiming: click)
    model.select(first, zone: .b)
    model.select(first, zone: .b, fillZone: true, clickTiming: click)

    let samples = model.interactionDiagnostics.samples
    #expect(samples.clicks.superseded == 1)
    #expect(samples.clicks.cancelled == 1)
    #expect(samples.clicks.rejected == 1)
    #expect(samples.clicks.accepted == 0 && samples.verifiedFocus.count == 0)
    #expect(model.tabs.selected[.b] == first)
}

@MainActor @Test func dropMeasurementsExcludeFailedAndCancelledPlacementsAndKeepOnlyTheFirstOutline() {
    let model = AppModel()
    let recorder = model.interactionDiagnostics
    let completed = InteractionMeasurement(.rightDrag, recorder: recorder)
    completed.beganDragging(at: 1)
    completed.requestedOutline(at: 1.125)
    completed.requestedOutline(at: 1.25)
    completed.dropped(at: 2)
    completed.finish(.accepted, at: 2.5)
    // A later focus error cannot turn a verified placement into a second result.
    completed.finish(.rejected, at: 3)

    let cancelled = InteractionMeasurement(.rightDrag, recorder: recorder)
    cancelled.finish(.cancelled)
    let refused = InteractionMeasurement(.rightDrag, recorder: recorder)
    refused.dropped(at: 4)
    model.paused = true
    model.trusted = true
    let drop = WindowDrop(measurement: refused) { issue in #expect(issue == .paused) }
    model.perform(drop: drop) { Issue.record("A paused workspace must reject placement") }
    let samples = recorder.samples
    #expect(samples.drags.accepted == 1 && samples.drags.rejected == 1 && samples.drags.cancelled == 1)
    #expect(samples.preview.milliseconds == [125])
    #expect(samples.verifiedFrame.milliseconds == [500])
    #expect(model.operationTask == nil)
}

@MainActor @Test func measurementResetAcrossWorkspacesIgnoresStaleSettingsAndEarlierCompletions() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Measurements-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = WorkspaceStore(url: folder.appendingPathComponent("workspaces.json"))
    let left = WorkspaceRecord(name: "Left", displayID: "one")
    let right = WorkspaceRecord(name: "Right", displayID: "two")
    try store.save(WorkspaceDocument(records: [left, right]))
    let coordinator = WorkspaceCoordinator(discovery: AppModel(), store: store)
    coordinator.start()
    defer { coordinator.stop() }
    let source = try #require(coordinator.runtimes[left.id]?.model)
    let target = try #require(coordinator.runtimes[right.id]?.model)
    let pending = InteractionMeasurement(.rightDrag, recorder: source.interactionDiagnostics)
    pending.dropped(at: 1)
    InteractionMeasurement(.click, recorder: target.interactionDiagnostics).finish(.rejected)
    let host = SettingsHost(model: source)
    let helper = AppModel()
    func reset(_ id: UUID) throws {
        let packet = SettingsCommandEnvelope(workspaceID: id, command: .resetInteractionMeasurements)
        host.receive(try JSONEncoder().encode(packet))
    }
    try reset(right.id)
    let packet = try JSONEncoder().encode(SettingsState(source))
    try JSONDecoder().decode(SettingsState.self, from: packet).apply(to: helper)
    #expect(helper.interactionDiagnostics.samples.clicks.rejected == 1)
    let revision = source.presentationRevision
    try reset(left.id)
    pending.finish(.accepted, at: 2)
    #expect(source.presentationRevision == revision)
    #expect(source.interactionDiagnostics.samples == InteractionSamples())
    #expect(target.interactionDiagnostics.samples == InteractionSamples())
    SettingsState(source).apply(to: helper)
    #expect(helper.interactionDiagnostics.samples == InteractionSamples())
}

@MainActor @Test func interactionTimingsAreBoundedAndIgnoreInvalidTimestamps() throws {
    let recorder = InteractionDiagnostics()
    for _ in 0..<150 {
        let drop = InteractionMeasurement(.rightDrag, recorder: recorder)
        drop.dropped(at: 4)
        drop.finish(.accepted, at: 4.125)
    }
    var samples = recorder.samples
    samples.verifiedFrame.record(milliseconds: .nan)
    samples.verifiedFrame.record(milliseconds: .infinity)
    samples.verifiedFrame.record(milliseconds: -1)
    #expect(samples.drags.accepted == 150)
    #expect(samples.verifiedFrame.count == 150)
    #expect(samples.verifiedFrame.milliseconds.count == 128)
    #expect(samples.verifiedFrame.recentSummary.contains("128 samples"))
    #expect(try JSONDecoder().decode(InteractionSamples.self, from: JSONEncoder().encode(samples)) == samples)
}
