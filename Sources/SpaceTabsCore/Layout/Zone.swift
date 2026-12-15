import Foundation

public enum Zone: String, Codable, CaseIterable, Sendable, Identifiable {
    case a, b, c
    public var id: String { rawValue }
    public var title: String { rawValue.uppercased() }
}

public enum LayoutTemplate: String, Codable, CaseIterable, Sendable, Identifiable {
    case twoColumns, splitLeft, splitRight, twoRows, threeRows
    public var id: String { rawValue }
    public var isStacked: Bool { self == .twoRows || self == .threeRows }
    public var zones: [Zone] {
        switch self {
        case .twoColumns, .twoRows: [.a, .b]
        case .threeRows: [.a, .b, .c]
        case .splitLeft, .splitRight: [.a, .c, .b]
        }
    }
    public var title: String {
        switch self {
        case .twoRows: L10n.tr("Two Rows")
        case .threeRows: L10n.tr("Three Rows")
        case .twoColumns: L10n.tr("Two Columns")
        case .splitLeft: L10n.tr("A/C on the Left")
        case .splitRight: L10n.tr("A/C on the Right")
        }
    }
    public var defaultRatio: Double {
        switch self {
        case .twoRows: 0.5
        case .threeRows: 1.0 / 3
        case .splitRight: 0.75
        default: 0.25
        }
    }
}
