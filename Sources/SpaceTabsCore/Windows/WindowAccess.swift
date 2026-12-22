import CoreGraphics
import Foundation

public struct WindowAccessError: LocalizedError, Sendable {
    public enum Kind: Sendable { case transient, noValue, invalidWindow, permission, unsupported, invalidValue, other }
    public let kind: Kind
    public let attribute: String
    public let code: Int32?
    public let detail: String
    public var retryable: Bool { kind == .transient || kind == .noValue }
    public var errorDescription: String? {
        "\(attribute): \(detail)\(code.map { L10n.tr(" (AX \($0))") } ?? "")"
    }
    public init(_ kind: Kind, attribute: String, code: Int32? = nil, detail: String) {
        self.kind = kind
        self.attribute = attribute
        self.code = code
        self.detail = detail
    }
}

/// The size a window kept after refusing a zone, for advice shown to the user.
public struct FrameRefusal: Equatable, Sendable {
    public let window: CGSize
    public let zone: CGSize
    public init(window: CGSize, zone: CGSize) {
        self.window = window
        self.zone = zone
    }
}

public struct WindowOperationError: LocalizedError, Sendable {
    public enum Cause: Equatable, Sendable {
        case frameRejected
        case fullScreen, dialog
        case access(WindowAccessError.Kind)
        case other

        public init(_ error: Error) {
            if let operation = error as? WindowOperationError {
                self = operation.cause
            } else if let access = error as? WindowAccessError {
                self = .access(access.kind)
            } else {
                self = .other
            }
        }
    }

    public let cause: Cause
    public let message: String
    public var recoveryStates: [UUID: OriginalWindowState]
    public let windowID: UUID?
    public let refusal: FrameRefusal?
    public var errorDescription: String? { message }
    public init(
        message: String, recoveryStates: [UUID: OriginalWindowState] = [:], windowID: UUID? = nil,
        cause: Cause = .other, refusal: FrameRefusal? = nil
    ) {
        self.cause = cause
        self.refusal = refusal
        self.message = message
        self.recoveryStates = recoveryStates
        self.windowID = windowID
    }
}

/// A public-API backend supplies live reads and a last *confirmed* frame.
/// Cached geometry is only used to snapshot a minimized window, never to claim
/// that a move succeeded or to skip a requested move on a visible window.
public protocol WindowAccess: Sendable {
    func frame(_ id: UUID) async throws -> CGRect
    func minimized(_ id: UUID) async throws -> Bool
    func cachedFrame(_ id: UUID) async -> CGRect?
    func validatePlacement(_ id: UUID) async throws
    func writeFrame(_ id: UUID, frame: CGRect) async throws
    func writeMinimized(_ id: UUID, minimized: Bool) async throws
    /// Folds a leading sidebar so a window can narrow further. Returns
    /// whether anything changed.
    func collapseSidebar(_ id: UUID) async -> Bool
}

extension WindowAccess {
    public func collapseSidebar(_ id: UUID) async -> Bool { false }
}

public enum WindowCommand: Sendable {
    case place(UUID, CGRect)
    case minimize(UUID, Bool)
    case restore(UUID, OriginalWindowState)
    var id: UUID {
        switch self {
        case .place(let id, _), .minimize(let id, _), .restore(let id, _): id
        }
    }
}
