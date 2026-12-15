import Foundation
import Observation
import SpaceTabsCore

enum InteractionOutcome {
    case accepted, rejected, cancelled, superseded
}

struct InteractionCounts: Codable, Equatable, Sendable {
    private(set) var accepted = 0
    private(set) var rejected = 0
    private(set) var cancelled = 0
    private(set) var superseded = 0
    var total: Int { accepted + rejected + cancelled + superseded }

    mutating func record(_ outcome: InteractionOutcome) {
        switch outcome {
        case .accepted: accepted += 1
        case .rejected: rejected += 1
        case .cancelled: cancelled += 1
        case .superseded: superseded += 1
        }
    }

    var summary: String {
        L10n.tr(
            "\(accepted) of \(total) accepted · \(rejected) rejected · \(cancelled) cancelled · \(superseded) superseded"
        )
    }
}

/// Only bounded numeric data crosses the Settings connection.
struct InteractionSamples: Codable, Equatable, Sendable {
    var clicks = InteractionCounts()
    var drags = InteractionCounts()
    var highlight = TimingStatistics()
    var focusWait = TimingStatistics()
    var verifiedFocus = TimingStatistics()
    var preview = TimingStatistics()
    var verifiedFrame = TimingStatistics()

    var summary: String {
        [
            L10n.tr("Single tab clicks · \(clicks.summary)"),
            L10n.tr("Press to highlight request · \(highlight.recentSummary)"),
            L10n.tr("Focus request to confirmation · \(focusWait.recentSummary)"),
            L10n.tr("Release to confirmed focus · \(verifiedFocus.recentSummary)"),
            L10n.tr("Control + right-drag · \(drags.summary)"),
            L10n.tr("Drag threshold to outline request · \(preview.recentSummary)"),
            L10n.tr("Drop to verified placement · \(verifiedFrame.recentSummary)"),
        ].joined(separator: "\n")
    }
}

/// All workspaces contribute to one run. A reset also excludes late completions.
@MainActor @Observable final class InteractionDiagnostics {
    var samples = InteractionSamples()
    @ObservationIgnored private(set) var generation = 0

    func reset() {
        generation += 1
        samples = InteractionSamples()
    }
}

/// AppKit and Quartz event timestamps use seconds and nanoseconds since boot.
/// Keep a single clock domain through queueing, AX and the final main-actor reply.
@MainActor final class InteractionMeasurement {
    enum Kind { case click, rightDrag }

    private let recorder: InteractionDiagnostics
    private let generation: Int
    private let kind: Kind
    private var releasedAt: TimeInterval?
    private var focusRequestedAt: TimeInterval?
    private var motionAt: TimeInterval?
    private var feedback: TimeInterval?
    private var finished = false

    init(_ kind: Kind, recorder: InteractionDiagnostics) {
        self.recorder = recorder
        generation = recorder.generation
        self.kind = kind
    }

    func click(releasedAt: TimeInterval, highlightDelay: TimeInterval) {
        self.releasedAt = releasedAt
        feedback = highlightDelay
    }

    func requestingFocus(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        focusRequestedAt = time
    }

    func beganDragging(at time: TimeInterval) { motionAt = time }

    func requestedOutline(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if let motionAt, feedback == nil { feedback = time - motionAt }
    }

    func dropped(at time: TimeInterval) { releasedAt = time }

    func finish(_ outcome: InteractionOutcome, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard !finished, generation == recorder.generation else { return }
        finished = true
        switch kind {
        case .click:
            recorder.samples.clicks.record(outcome)
            if let feedback { recorder.samples.highlight.record(milliseconds: feedback * 1000) }
            guard outcome == .accepted, let releasedAt, let focusRequestedAt else { return }
            recorder.samples.focusWait.record(milliseconds: (time - focusRequestedAt) * 1000)
            recorder.samples.verifiedFocus.record(milliseconds: (time - releasedAt) * 1000)
        case .rightDrag:
            recorder.samples.drags.record(outcome)
            if let feedback { recorder.samples.preview.record(milliseconds: feedback * 1000) }
            guard outcome == .accepted, let releasedAt else { return }
            recorder.samples.verifiedFrame.record(milliseconds: (time - releasedAt) * 1000)
        }
    }
}
