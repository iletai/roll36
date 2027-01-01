import Foundation
import Observation

/// Frames with a heart. Only their ids, so the rolls of earlier versions need no migration.
@Observable
final class Favourites {
    private static let key = "favourites"
    private(set) var ids: Set<UUID>
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(UUID.init(uuidString:)))
    }

    func toggle(_ id: UUID) {
        ids.formSymmetricDifference([id])
        defaults.set(ids.map(\.uuidString), forKey: Self.key)
    }

    func forgetAll() {
        ids = []
        defaults.removeObject(forKey: Self.key)
    }
}
