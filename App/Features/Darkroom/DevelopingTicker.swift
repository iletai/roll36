import Foundation

/// Pure logic behind the Darkroom screen, kept free of SwiftUI so it can be unit tested.
/// There is deliberately no way to skip or speed up developing: it is a product decision (PLAN §10.4).
enum DevelopingTicker {
    enum DevelopAction: Equatable {
        case develop
        /// Free user with another roll in the tank: the button opens the paywall.
        case waitForPrevious
    }

    /// Developer, stop bath, fixer, drying.
    static let stageCount = 4

    /// `mm:ss`, or `h:mm:ss` from one hour up. Rounds up so a running countdown never shows 00:00 early.
    static func remainingText(until readyAt: Date, now: Date) -> String {
        let total = max(0, Int(readyAt.timeIntervalSince(now).rounded(.up)))
        let (hours, minutes, seconds) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }

    /// Stage 1...4 derived from progress; no real chemistry is involved (DECISIONS D7).
    static func stage(progress: Double) -> Int {
        min(stageCount, Int(min(max(progress, 0), 1) * Double(stageCount)) + 1)
    }

    static func developAction(otherRollDeveloping: Bool, canDevelopInParallel: Bool) -> DevelopAction {
        otherRollDeveloping && !canDevelopInParallel ? .waitForPrevious : .develop
    }

    /// The first frames of a roll for its strip; nothing at all before it is developed (PLAN §18.5).
    static func strip(of roll: Roll, now: Date, limit: Int = 8) -> [Shot] {
        guard roll.state(now: now) == .developed else { return [] }
        return Array(roll.shots.sorted { $0.index < $1.index }.prefix(limit))
    }
}
