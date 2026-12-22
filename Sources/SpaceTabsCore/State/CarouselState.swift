import CoreGraphics
import Foundation

/// Window order and position for the carousel. Pure policy: no AX, images or UI.
public struct CarouselState: Equatable, Sendable {
    public private(set) var windows: [UUID]
    /// Place on an endless row where the windows repeat. It never wraps, so no
    /// picture has to jump from one end to the other.
    public private(set) var slot: Int
    public var fillsScreen = false
    public var current: UUID { window(at: slot) }

    public init?(windows: [UUID], current: UUID) {
        guard let index = windows.firstIndex(of: current) else { return nil }
        self.windows = windows
        slot = index
    }

    public func window(at slot: Int) -> UUID {
        windows[(slot % windows.count + windows.count) % windows.count]
    }

    /// Moves by one window. Returns false when there is nowhere to go.
    public mutating func step(_ direction: Int) -> Bool {
        guard windows.count > 1 else { return false }
        slot += direction.signum()
        return true
    }

    /// Goes to a window by the shorter side. Returns false if it is already there.
    public mutating func select(_ id: UUID) -> Bool {
        let distance = offset(of: id)
        slot += distance
        return distance != 0
    }

    /// Drops closed windows. Returns nil when none are left.
    public func removing(_ ids: Set<UUID>) -> CarouselState? {
        let remaining = windows.filter { !ids.contains($0) }
        guard !remaining.isEmpty else { return nil }
        // Keep the current window, or take the next one that is still open.
        let following = (0..<windows.count).lazy.map { window(at: slot + $0) }.first { !ids.contains($0) }
        guard let following, var result = CarouselState(windows: remaining, current: following) else { return nil }
        result.fillsScreen = fillsScreen
        return result
    }

    /// Signed distance from the current window along the ring.
    public func offset(of id: UUID) -> Int {
        guard let position = windows.firstIndex(of: id) else { return 0 }
        let count = windows.count
        let ahead = ((position - slot) % count + count) % count
        return ahead * 2 > count ? ahead - count : ahead
    }
}

/// A critically damped spring with an exact solution, so frame rate does not
/// change the movement. A new target keeps the current speed.
public struct CarouselSpring: Equatable, Sendable {
    public private(set) var value: Double
    public private(set) var velocity = 0.0
    public var target: Double
    private let rate: Double

    public init(_ value: Double, rate: Double) {
        self.value = value
        target = value
        self.rate = rate
    }

    public mutating func advance(by seconds: Double) {
        let distance = value - target
        let push = velocity + rate * distance
        let decay = exp(-rate * seconds)
        value = target + (distance + push * seconds) * decay
        velocity = (velocity - rate * push * seconds) * decay
        if settled(within: 0.0004) { jump(to: target) }
    }

    public mutating func jump(to value: Double) {
        self.value = value
        target = value
        velocity = 0
    }

    /// Renumbers the row without any visible movement.
    public mutating func shift(by amount: Double) {
        value += amount
        target += amount
    }

    public func settled(within tolerance: Double) -> Bool {
        abs(value - target) < tolerance && abs(velocity) < tolerance * rate
    }
}

/// One picture on the row.
public struct CarouselPlacement: Equatable, Sendable {
    public let slot: Int
    public let frame: CGRect
    public let opacity: Double
}

/// Frames in AppKit screen coordinates.
public enum CarouselGeometry {
    public static let stripHeight: CGFloat = 174
    private static let gap: CGFloat = 32
    private static let reach = 4

    /// The enlarged window: 80% of the usable area, lowered when needed so the
    /// thumbnail strip fits above it.
    public static func stage(in visible: CGRect, fillsScreen: Bool) -> CGRect {
        guard !fillsScreen else { return visible }
        let size = CGSize(width: (visible.width * 0.8).rounded(), height: (visible.height * 0.8).rounded())
        let free = visible.height - size.height
        let top = max(free / 2, min(free * 0.85, stripHeight + 8)).rounded()
        return CGRect(
            x: (visible.midX - size.width / 2).rounded(), y: visible.maxY - top - size.height,
            width: size.width, height: size.height)
    }

    public static func strip(in visible: CGRect, width: CGFloat) -> CGRect {
        let width = min(width, visible.width - 32)
        return CGRect(x: visible.midX - width / 2, y: visible.maxY - stripHeight, width: width, height: stripHeight)
    }

    /// Places every picture on one horizontal line. `position` is the slot at the
    /// centre and may be between two. `pullBack` goes from 0, one window on stage,
    /// to 1, a row with several windows in view. `enlarged` is the frame a slot
    /// takes on stage, and `aspect` its width divided by its height.
    public static func row(
        position: Double, pullBack: Double, count: Int, stage: CGRect, enlarged: (Int) -> CGRect,
        aspect: (Int) -> Double
    ) -> [CarouselPlacement] {
        let base = Int(position.rounded(.down))
        let slots = count > 1 ? Array((base - reach)...(base + 1 + reach)) : [base, base + 1]
        // How much of the enlarged frame each slot has taken.
        func share(_ slot: Int) -> CGFloat {
            CGFloat(max(0, 1 - abs(Double(slot) - position)) * (1 - pullBack))
        }
        func size(_ slot: Int) -> CGSize {
            let ratio = CGFloat(max(0.2, aspect(slot)))
            let width = min(stage.height * 0.66 * ratio, stage.width * 0.72)
            let scale = 1 - 0.18 * CGFloat(min(1, abs(Double(slot) - position)))
            let (target, share) = (enlarged(slot).size, share(slot))
            return CGSize(
                width: width * scale + (target.width - width * scale) * share,
                height: width / ratio * scale + (target.height - width / ratio * scale) * share)
        }
        let sizes = slots.map(size)
        var centers: [CGFloat] = [0]
        for index in 1..<slots.count {
            centers.append(centers[index - 1] + (sizes[index - 1].width + sizes[index].width) / 2 + gap)
        }
        // The point of the row at `position` sits on the middle of the stage.
        let index = base - slots[0]
        let origin = centers[index] + (centers[index + 1] - centers[index]) * CGFloat(position - Double(base))
        return slots.indices.map { item in
            let (slot, size, share) = (slots[item], sizes[item], share(slots[item]))
            let distance = abs(Double(slot) - position)
            // Windows fade where the ring closes, so none is seen twice side by side.
            let edge = min(1, max(0, (Double(count) / 2 + 0.5 - distance) * 2))
            let x = stage.midX + centers[item] - origin + (enlarged(slot).midX - stage.midX) * share
            let y = stage.midY + (enlarged(slot).midY - stage.midY) * share
            return CarouselPlacement(
                slot: slot,
                frame: CGRect(x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height),
                opacity: count > 1 ? min(1, pullBack + max(0, 1 - distance)) * edge : distance < 0.5 ? 1 : 0)
        }
    }

    public static func blend(_ first: CGRect, _ second: CGRect, _ amount: Double) -> CGRect {
        let amount = CGFloat(amount)
        return CGRect(
            x: first.minX + (second.minX - first.minX) * amount, y: first.minY + (second.minY - first.minY) * amount,
            width: first.width + (second.width - first.width) * amount,
            height: first.height + (second.height - first.height) * amount)
    }
}
