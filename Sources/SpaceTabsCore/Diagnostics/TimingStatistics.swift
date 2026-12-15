import Foundation

public struct TimingStatistics: Codable, Equatable, Sendable {
    public private(set) var count = 0
    public private(set) var milliseconds: [Double] = []
    public init() {}
    public mutating func record(_ duration: Duration) {
        let value = Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
        record(milliseconds: value)
    }
    public mutating func record(milliseconds value: Double) {
        guard value.isFinite, value >= 0, value < Double(Int.max) else { return }
        count += 1
        milliseconds.append(value)
        if milliseconds.count > 128 { milliseconds.removeFirst(milliseconds.count - 128) }
    }
    public var summary: String {
        summary(sampleCount: count)
    }
    public var recentSummary: String {
        summary(sampleCount: milliseconds.count)
    }
    private func summary(sampleCount: Int) -> String {
        guard !milliseconds.isEmpty else { return L10n.tr("No samples") }
        let sorted = milliseconds.sorted()
        return
            L10n.tr(
                "\(sampleCount) samples · median \(Int(sorted[(sorted.count - 1) / 2])) ms · p95 \(Int(sorted[min(sorted.count - 1, Int(ceil(Double(sorted.count) * 0.95)) - 1)])) ms"
            )
    }
}
