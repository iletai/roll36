import Foundation
import Testing
@testable import ROLL36

@MainActor
struct DarkroomTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func remainingTextUsesMinutesAndSecondsBelowAnHour() {
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(252), now: now) == "04:12")
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(3599), now: now) == "59:59")
    }

    @Test func remainingTextUsesHoursFromOneHour() {
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(3600), now: now) == "1:00:00")
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(3725), now: now) == "1:02:05")
    }

    @Test func remainingTextRoundsUpAndNeverGoesNegative() {
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(0.2), now: now) == "00:01")
        #expect(DevelopingTicker.remainingText(until: now.addingTimeInterval(-30), now: now) == "00:00")
    }

    @Test func stageFollowsProgress() {
        #expect(DevelopingTicker.stage(progress: 0) == 1)
        #expect(DevelopingTicker.stage(progress: 0.24) == 1)
        #expect(DevelopingTicker.stage(progress: 0.26) == 2)
        #expect(DevelopingTicker.stage(progress: 0.5) == 3)
        #expect(DevelopingTicker.stage(progress: 0.76) == 4)
        #expect(DevelopingTicker.stage(progress: 1) == 4)
        #expect(DevelopingTicker.stage(progress: 5) == 4)
        #expect(DevelopingTicker.stage(progress: -1) == 1)
    }

    @Test func freeUserWaitsOnlyWhileAnotherRollDevelops() {
        #expect(DevelopingTicker.developAction(otherRollDeveloping: false, canDevelopInParallel: false) == .develop)
        #expect(DevelopingTicker.developAction(otherRollDeveloping: true, canDevelopInParallel: false) == .waitForPrevious)
        #expect(DevelopingTicker.developAction(otherRollDeveloping: true, canDevelopInParallel: true) == .develop)
    }

    @Test func developingRollBecomesDevelopedAfterTheDuration() throws {
        let env = AppEnvironment.preview()
        let roll = try env.repository.startRoll(stockID: "portra400")
        try env.repository.finishEarly(roll)
        let start = now.addingTimeInterval(-7200)
        try env.repository.startDeveloping(roll, canDevelopInParallel: false, now: start)

        let halfway = start.addingTimeInterval(RollRepository.developDuration / 2)
        #expect(roll.state(now: halfway) == .developing(progress: 0.5, readyAt: start.addingTimeInterval(RollRepository.developDuration)))
        #expect(try env.repository.developingCount(now: halfway) == 1)

        // Ticker pass after the duration: the repository stamps developedAt lazily.
        let rolls = try env.repository.rolls(now: now)
        #expect(rolls.first?.state(now: now) == .developed)
        #expect(roll.developedAt != nil)
        #expect(try env.repository.developingCount(now: now) == 0)
    }

    /// The heart of the app: nothing of a roll is shown before it is developed.
    @Test func aStripStaysEmptyUntilTheRollIsDeveloped() throws {
        let env = AppEnvironment.preview()
        let roll = try env.repository.startRoll(stockID: "portra400")
        for index in [2, 0, 1] { roll.shots.append(Shot(index: index, imageFilename: "\(index).jpg", thumbnailFilename: "\(index)_t.jpg")) }
        #expect(DevelopingTicker.strip(of: roll, now: now).isEmpty)
        try env.repository.finishEarly(roll)
        #expect(DevelopingTicker.strip(of: roll, now: now).isEmpty)
        try env.repository.startDeveloping(roll, canDevelopInParallel: false, now: now)
        #expect(DevelopingTicker.strip(of: roll, now: now + 3599).isEmpty)
        #expect(DevelopingTicker.strip(of: roll, now: now + 3600).map(\.index) == [0, 1, 2])
        #expect(DevelopingTicker.strip(of: roll, now: now + 3600, limit: 2).count == 2)
    }
}
