import Foundation
import Testing

@testable import SpaceTabsCore

private func plist(_ monitors: [[String: Any]]) throws -> Data {
    let root: [String: Any] = [
        "SpacesDisplayConfiguration": [
            "Management Data": ["Monitors": monitors],
            // Stale fields observed in the real file; the catalog must ignore them.
            "Space Properties": [["name": "", "windows": [1, 2]]],
        ]
    ]
    return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
}

@Test func nativeDesktopCatalogListsOrdinaryDesktopsPerDisplayInOrder() throws {
    let data = try plist([
        [
            "Display Identifier": "Main",
            "Current Space": ["ManagedSpaceID": 2039, "uuid": "B"],
            "Spaces": [
                ["ManagedSpaceID": 1, "type": 0, "uuid": ""],
                ["ManagedSpaceID": 2039, "type": 0, "uuid": "B"],
                ["ManagedSpaceID": 3000, "type": 4, "uuid": "FULLSCREEN"],
            ],
        ],
        ["Display Identifier": "PORTRAIT-UUID", "Spaces": [["ManagedSpaceID": 2026, "type": 0, "uuid": "C"]]],
        // A disconnected monitor keeps an entry without desktops.
        ["Display Identifier": "OLD-UUID"],
    ])
    let catalog = try #require(NativeDesktopCatalog.parse(data))
    #expect(
        catalog == [
            NativeDisplayDesktops(displayKey: "Main", desktopIDs: ["managed:1", "B"]),
            NativeDisplayDesktops(displayKey: "PORTRAIT-UUID", desktopIDs: ["C"]),
        ])
    #expect(NativeDesktopCatalog.desktops(in: catalog, displayID: "DELL-UUID", isMain: true) == ["managed:1", "B"])
    #expect(NativeDesktopCatalog.desktops(in: catalog, displayID: "PORTRAIT-UUID", isMain: false) == ["C"])
    #expect(NativeDesktopCatalog.desktops(in: catalog, displayID: "UNKNOWN", isMain: false) == nil)
}

@Test func nativeDesktopCatalogRejectsUnrecognizedFilesAndDuplicateDesktops() throws {
    #expect(NativeDesktopCatalog.parse(Data("not a plist".utf8)) == nil)
    let wrongShape = try PropertyListSerialization.data(
        fromPropertyList: ["SpacesDisplayConfiguration": ["Other": 1]], format: .binary, options: 0)
    #expect(NativeDesktopCatalog.parse(wrongShape) == nil)
    let duplicate = try plist([
        [
            "Display Identifier": "X",
            "Spaces": [["ManagedSpaceID": 5, "type": 0, "uuid": "A"], ["ManagedSpaceID": 6, "type": 0, "uuid": "A"]],
        ]
    ])
    #expect(NativeDesktopCatalog.parse(duplicate) == [])
}

@Test func workspaceDesktopLinksAreOptionalUniqueAndBounded() throws {
    // Records saved before desktop links existed have no desktopID key.
    let legacy = try JSONEncoder().encode(WorkspaceDocument(records: [WorkspaceRecord(name: "Main", displayID: "D")]))
    #expect(!String(decoding: legacy, as: UTF8.self).contains("desktopID"))
    #expect(try JSONDecoder().decode(WorkspaceDocument.self, from: legacy).records.first?.desktopID == nil)
    var first = WorkspaceRecord(name: "One", displayID: "D")
    first.desktopID = "A"
    var second = WorkspaceRecord(name: "Two", displayID: "D")
    second.desktopID = "A"
    #expect(throws: (any Error).self) { try WorkspaceDocument(records: [first, second]).validate() }
    second.desktopID = "B"
    try WorkspaceDocument(records: [first, second]).validate()
    second.desktopID = String(repeating: "x", count: 257)
    #expect(throws: (any Error).self) { try WorkspaceDocument(records: [first, second]).validate() }
}
