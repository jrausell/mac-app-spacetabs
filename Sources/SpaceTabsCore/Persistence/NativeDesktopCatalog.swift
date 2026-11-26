import Foundation

/// The ordinary macOS desktops of one display, in Mission Control order.
public struct NativeDisplayDesktops: Equatable, Sendable {
    /// A display UUID, or `NativeDesktopCatalog.mainDisplayKey` for the main display.
    public let displayKey: String
    public let desktopIDs: [String]
}

/// Read-only list of macOS desktops from `com.apple.spaces.plist`.
/// The file is undocumented. Only the desktop list is trusted; its current-desktop
/// and per-desktop window fields were observed to be stale and are ignored.
public enum NativeDesktopCatalog {
    public static let mainDisplayKey = "Main"
    static let maximumDesktopsPerDisplay = 64

    public static var standardURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.spaces.plist")
    }

    /// Returns nil when the file is missing, unreadable, or in an unrecognized format.
    public static func load(from url: URL = standardURL) -> [NativeDisplayDesktops]? {
        guard let data = try? LocalConfigurationFile.read(at: url) else { return nil }
        return parse(data)
    }

    public static func parse(_ data: Data) -> [NativeDisplayDesktops]? {
        guard
            let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let configuration = root["SpacesDisplayConfiguration"] as? [String: Any],
            let management = configuration["Management Data"] as? [String: Any],
            let monitors = management["Monitors"] as? [[String: Any]]
        else { return nil }
        var result: [NativeDisplayDesktops] = []
        for monitor in monitors {
            guard let key = monitor["Display Identifier"] as? String, !key.isEmpty, key.count <= 256,
                let spaces = monitor["Spaces"] as? [[String: Any]]
            else { continue }
            // Type 0 is an ordinary desktop; full-screen app spaces are not workspace targets.
            let ids = spaces.compactMap { space -> String? in
                guard (space["type"] as? Int) == 0 else { return nil }
                return desktopID(space)
            }
            guard !ids.isEmpty, ids.count <= maximumDesktopsPerDisplay, Set(ids).count == ids.count else { continue }
            result.append(NativeDisplayDesktops(displayKey: key, desktopIDs: ids))
        }
        return result
    }

    /// The main display's first desktop has an empty UUID; its managed ID identifies it instead.
    static func desktopID(_ space: [String: Any]) -> String? {
        if let uuid = space["uuid"] as? String, !uuid.isEmpty, uuid.count <= 128 { return uuid }
        if let managed = space["ManagedSpaceID"] as? Int { return "managed:\(managed)" }
        return nil
    }

    /// Desktops for a connected display, matching either its UUID or the main-display alias.
    public static func desktops(
        in catalog: [NativeDisplayDesktops], displayID: String, isMain: Bool
    ) -> [String]? {
        if let entry = catalog.first(where: { $0.displayKey == displayID }) { return entry.desktopIDs }
        if isMain { return catalog.first { $0.displayKey == mainDisplayKey }?.desktopIDs }
        return nil
    }
}
