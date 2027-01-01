import Foundation
import Observation
import os

/// Three numbers and compared as numbers: 1.10.0 is newer than 1.9.
nonisolated struct Version: Comparable, Sendable {
    let parts: [Int]

    /// nil for anything that is not digits and dots, so a typing slip in the CMS changes nothing.
    init?(_ text: String) {
        let pieces = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false)
        let numbers = pieces.compactMap { Int($0) }
        guard !pieces.isEmpty, pieces.count <= 4, numbers.count == pieces.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
        parts = numbers + Array(repeating: 0, count: 4 - numbers.count)
    }

    static func < (left: Version, right: Version) -> Bool { left.parts.lexicographicallyPrecedes(right.parts) }
}

/// The one file in microCMS (API `app-update`) that says which version is current.
nonisolated struct VersionNews: Decodable, Sendable, Equatable {
    var latestVersion: String
    var minimumVersion: String
    var notesVi: String?
    var notesEn: String?

    enum CodingKeys: String, CodingKey {
        case latestVersion = "latest_version", minimumVersion = "minimum_version", notesVi = "release_notes_vi", notesEn = "release_notes_en"
    }
}

nonisolated enum UpdateNotice: Equatable, Sendable {
    /// Can be put off.
    case offered(version: String, notes: [String])
    /// This version may not be used any more.
    case required(version: String, notes: [String])
}

/// Asks microCMS which version is current. No key, no net, an odd answer: the app opens as if nothing had been asked.
/// Only works from the first version that contains it; 1.0.1 never asks.
@Observable
final class VersionWatch {
    private(set) var notice: UpdateNotice?

    static let snoozeDays = 3.0
    private static let snoozedVersionKey = "update.snoozed.version", snoozedAtKey = "update.snoozed.at"
    private static let pause: TimeInterval = 6 * 3600

    private let current: String
    private let defaults: UserDefaults
    private let fetch: () async throws -> Data
    @ObservationIgnored private var askedAt = Date.distantPast

    init(
        current: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
        defaults: UserDefaults = .standard,
        fetch: @escaping () async throws -> Data = VersionWatch.askMicroCMS
    ) {
        (self.current, self.defaults, self.fetch) = (current, defaults, fetch)
    }

    /// At launch and on every return, at most four times a day; a failed try may be repeated on the next return.
    func check(now: Date = .now) async {
        guard now.timeIntervalSince(askedAt) > Self.pause else { return }
        do {
            let news = try JSONDecoder().decode(VersionNews.self, from: try await fetch())
            askedAt = now
            notice = Self.notice(for: news, current: current, language: Locale.preferredLanguages.first ?? "en")
                .flatMap { isSnoozed($0, now: now) ? nil : $0 }
        } catch {
            Log.network.info("no version news: \(error.localizedDescription, privacy: .public)")
        }
    }

    func later(now: Date = .now) {
        guard case let .offered(version, _) = notice else { return }
        defaults.set(version, forKey: Self.snoozedVersionKey)
        defaults.set(now.timeIntervalSince1970, forKey: Self.snoozedAtKey)
        notice = nil
    }

    /// Never locks anybody out by mistake: a minimum above the newest version on sale is a slip, not an order.
    nonisolated static func notice(for news: VersionNews, current: String, language: String) -> UpdateNotice? {
        guard let mine = Version(current), let latest = Version(news.latestVersion), let minimum = Version(news.minimumVersion),
              minimum <= latest else { return nil }
        let text = (language.hasPrefix("vi") ? news.notesVi : news.notesEn) ?? ""
        let notes = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if mine < minimum { return .required(version: news.latestVersion, notes: Array(notes.prefix(4))) }
        return mine < latest ? .offered(version: news.latestVersion, notes: Array(notes.prefix(4))) : nil
    }

    private func isSnoozed(_ notice: UpdateNotice, now: Date) -> Bool {
        guard case let .offered(version, _) = notice, defaults.string(forKey: Self.snoozedVersionKey) == version else { return false }
        return now.timeIntervalSince1970 - defaults.double(forKey: Self.snoozedAtKey) < Self.snoozeDays * 86400
    }

    private static func askMicroCMS() async throws -> Data {
        guard let service = AppConfiguration.string("MICROCMS_SERVICE"), let key = AppConfiguration.string("MICROCMS_API_KEY"),
              let url = URL(string: "https://\(service).microcms.io/api/v1/app-update") else { throw URLError(.userAuthenticationRequired) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue(key, forHTTPHeaderField: "X-MICROCMS-API-KEY")
        let (data, answer) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
