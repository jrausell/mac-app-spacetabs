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
