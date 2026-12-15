import Foundation
import SpaceTabsCore
import Testing

@testable import SpaceTabs

@MainActor @Test func linkingNeverTakesADesktopFromAnotherWorkspace() throws {
    var first = WorkspaceRecord(name: "Code", displayID: "DELL")
    first.desktopID = "desktop-1"
    let second = WorkspaceRecord(name: "Reference", displayID: "DELL")
    let document = WorkspaceDocument(records: [first, second])

    #expect(WorkspaceCoordinator.linking(document, second.id, desktop: "desktop-1", display: "DELL") == nil)

    let moved = try #require(WorkspaceCoordinator.linking(document, second.id, desktop: "desktop-2", display: "BENQ"))
    #expect(moved.records.map(\.desktopID) == ["desktop-1", "desktop-2"])
    #expect(moved.records[1].displayID == "BENQ")
    try moved.validate()

    // Relinking a workspace to its own desktop is allowed.
    #expect(WorkspaceCoordinator.linking(document, first.id, desktop: "desktop-1", display: "DELL") == document)
}

@MainActor @Test func currentDesktopIsKnownOnlyWhenProvenOrLeftAlone() {
    let desktops = ["one", "two", "three"]
    #expect(MonitorsPanelController.currentDesktop(desktops, linkedHere: "two", away: []) == "two")
    #expect(MonitorsPanelController.currentDesktop(desktops, linkedHere: nil, away: []) == nil)
    #expect(MonitorsPanelController.currentDesktop(desktops, linkedHere: nil, away: ["one"]) == nil)
    #expect(MonitorsPanelController.currentDesktop(desktops, linkedHere: nil, away: ["one", "three"]) == "two")
    #expect(MonitorsPanelController.currentDesktop(["only"], linkedHere: nil, away: []) == "only")
    #expect(MonitorsPanelController.currentDesktop(desktops, linkedHere: "gone", away: ["one", "two"]) == "three")
}

@MainActor @Test func portraitWorkspaceDraftKeepsItsDestinationAcrossSettingsAndRejectsOtherDesktops() throws {
    let monitor = MonitorMenuCard(
        id: "display", name: "BenQ", frame: .init(x: -1080, y: 0, width: 1080, height: 1920),
        isMain: false,
        desktops: [
            DesktopMenuCard(id: "other", number: 1, workspace: nil, isCurrent: false),
            DesktopMenuCard(id: "here", number: 2, workspace: nil, isCurrent: true),
        ], unlinkedHere: nil)
    let overview = DesktopOverview(monitors: [monitor])
    #expect(WorkspaceDraft(overview: overview, display: "display", desktop: "other") == nil)
    #expect(WorkspaceDraft(overview: overview, display: "gone", desktop: "here") == nil)
    let draft = try #require(WorkspaceDraft(overview: overview, display: "display", desktop: "here"))
    let manager = AppModel()
    manager.workspaceDraft = draft
    let snapshot = try JSONDecoder().decode(SettingsState.self, from: JSONEncoder().encode(SettingsState(manager)))
    let received = try #require(snapshot.workspaceDraft)
    #expect(received == draft)
    #expect(received.record(name: "  ", template: .twoRows, screenID: "2") == nil)
    let record = try #require(received.record(name: " Music ", template: received.initialTemplate, screenID: "2"))
    #expect(record.name == "Music" && record.desktopID == "here" && record.displayID == "display")
    #expect(record.layout.template == .twoRows && record.layout.ratio == 0.5)
    #expect(record.layout.tabs.isEmpty && record.layout.applicationAssignments.isEmpty)
    try WorkspaceDocument(records: [record]).validate()
}
