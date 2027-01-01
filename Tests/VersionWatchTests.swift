import Foundation
@testable import ROLL36
import Testing

@MainActor
struct VersionWatchTests {
    private let defaults = UserDefaults(suiteName: "VersionWatchTests-\(UUID().uuidString)") ?? .standard

    private func watch(_ body: String?, current: String = "1.1.0") -> VersionWatch {
        VersionWatch(current: current, defaults: defaults) {
            guard let body else { throw URLError(.notConnectedToInternet) }
            return Data(body.utf8)
        }
    }

    private func news(latest: String, minimum: String) -> String {
        #"{"id":"app-update","latest_version":"\#(latest)","minimum_version":"\#(minimum)","release_notes_vi":"Một\n\nHai","release_notes_en":"One\nTwo"}"#
    }

    @Test func versionsCompareAsNumbers() {
        #expect(Version("1.10")! > Version("1.9.3")!) // swiftlint:disable:this force_unwrapping
        #expect(Version("1.1") == Version("1.1.0"))
        #expect(Version("1.1-beta") == nil)
        #expect(Version("") == nil)
    }

    @Test func olderThanTheMinimumIsStopped() async {
        let watch = watch(news(latest: "1.3", minimum: "1.2"))
        await watch.check()
        guard case .required("1.3", _) = watch.notice else { Issue.record("not stopped: \(String(describing: watch.notice))"); return }
        watch.later()
        #expect(watch.notice != nil) // cannot be put off
    }

    @Test func aNewerVersionIsOfferedAndCanWaitThreeDays() async {
        let first = watch(news(latest: "1.2", minimum: "1.0"))
        await first.check()
        guard case .offered("1.2", let notes) = first.notice else { Issue.record("not offered"); return }
        #expect(notes.count == 2)
        first.later()
        #expect(first.notice == nil)

        let sameDay = watch(news(latest: "1.2", minimum: "1.0"))
        await sameDay.check()
        #expect(sameDay.notice == nil)
        let fourthDay = watch(news(latest: "1.2", minimum: "1.0"))
        await fourthDay.check(now: .now + 4 * 86400)
        #expect(fourthDay.notice != nil)
        let newerStill = watch(news(latest: "1.3", minimum: "1.0"))
        await newerStill.check()
        #expect(newerStill.notice != nil)
    }

    @Test(arguments: [nil, "", "{}", "[]", "<html>", #"{"latest_version":"","minimum_version":""}"#, #"{"latest_version":"soon","minimum_version":"9"}"#])
    func silenceOrNonsenseChangesNothing(_ body: String?) async {
        let watch = watch(body)
        await watch.check()
        #expect(watch.notice == nil)
    }

    /// A minimum above the newest version on sale would lock everybody out with nothing to update to.
    @Test func aMinimumAboveTheLatestIsASlip() async {
        let watch = watch(news(latest: "1.1.0", minimum: "2.0"))
        await watch.check()
        #expect(watch.notice == nil)
    }

    @Test func theCurrentOneIsLeftAlone() async {
        let watch = watch(news(latest: "1.1", minimum: "1.1.0"))
        await watch.check()
        #expect(watch.notice == nil)
    }

    /// The app's real project, when this build carries a key.
    @Test(.enabled(if: (Bundle.main.object(forInfoDictionaryKey: "MICROCMS_API_KEY") as? String ?? "").isEmpty == false))
    func theRealProjectAnswers() async {
        let old = VersionWatch(current: "0.0.1", defaults: defaults)
        await old.check()
        #expect(old.notice != nil)
    }
}
