import Foundation
import Observation
import SwiftData

enum AppSchema {
    static func container(inMemory: Bool = false) throws -> ModelContainer {
        // A fresh install has no Application Support yet; SwiftData would log CoreData errors before creating it.
        if !inMemory {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        }
        return try ModelContainer(
            for: Roll.self, Shot.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory)
        )
    }
}

@MainActor
@Observable
final class RollRepository {
    enum RollError: Error { case rollFull, notExposed, developingLimitReached }

    static let developDuration: TimeInterval = 3600
    static let importStockID = "import"

    private let context: ModelContext
    private let imageStore: ImageStore
    /// Goes up when rolls were deleted, so screens that hold one let go of it.
    private(set) var wipes = 0

    init(context: ModelContext, imageStore: ImageStore) {
        self.context = context
        self.imageStore = imageStore
    }

    func currentRoll() throws -> Roll? {
        try fetchRolls().first { if case .active = $0.state() { true } else { false } }
    }

    func roll(id: UUID) throws -> Roll? {
        try context.fetch(FetchDescriptor<Roll>(predicate: #Predicate { $0.id == id })).first
    }

    /// `capacity` defaults to the stock's own frame count (24 or 36 exposures).
    func startRoll(stockID: String, capacity: Int? = nil) throws -> Roll {
        let capacity = capacity ?? FilmCatalog.profile(id: stockID)?.frames ?? 36
        let roll = Roll(stockID: stockID, capacity: capacity, developDuration: Self.developDuration)
        context.insert(roll)
        try context.save()
        return roll
    }

    func appendShot(jpeg: Data, to roll: Roll, takenAt: Date = .now) async throws -> Shot {
        guard roll.isAlive, case .active = roll.state() else { throw RollError.rollFull }
        let shot = try await store(jpeg: jpeg, index: roll.nextIndex, isImported: false, stockID: nil, takenAt: takenAt)
        guard roll.isAlive else { // deleted while the file was being written
            context.delete(shot)
            await imageStore.delete([shot.imageFilename, shot.thumbnailFilename])
            throw RollError.rollFull
        }
        shot.roll = roll
        if roll.isFull { roll.finishedAt = .now }
        try await save(removing: shot)
        return shot
    }

    func finishEarly(_ roll: Roll) throws {
        guard case .active = roll.state() else { return }
        roll.finishedAt = .now
        try context.save()
    }

    // No "skip the wait" / fast-develop path on purpose (PLAN 10.4): do not add one.
    func startDeveloping(_ roll: Roll, canDevelopInParallel: Bool, now: Date = .now) throws {
        guard roll.state(now: now) == .exposed else { throw RollError.notExposed }
        if !canDevelopInParallel, try developingCount(now: now) > 0 { throw RollError.developingLimitReached }
        roll.developStartedAt = now
        roll.developDuration = Self.developDuration
        try context.save()
    }

    /// Lazily stamps `developedAt` (PLAN 7.2): there is no background timer.
    func rolls(now: Date = .now) throws -> [Roll] {
        let all = try fetchRolls()
        var changed = false
        for roll in all where roll.developedAt == nil {
            if let ready = roll.readyAt(), now >= ready {
                roll.developedAt = ready
                changed = true
            }
        }
        if changed { try context.save() }
        return all
    }

    func developingCount(now: Date = .now) throws -> Int {
        try fetchRolls().count { if case .developing = $0.state(now: now) { true } else { false } }
    }

    /// Read-only: nil until the first import, so views can poll it without writing.
    func existingImportRoll() throws -> Roll? {
        try context.fetch(FetchDescriptor<Roll>(predicate: #Predicate { $0.isImportRoll })).first
    }

    func importRoll() throws -> Roll {
        if let existing = try existingImportRoll() { return existing }
        let roll = Roll(stockID: Self.importStockID, capacity: 0, isImportRoll: true)
        context.insert(roll)
        try context.save()
        return roll
    }

    func appendImport(jpeg: Data, stockID: String) async throws -> Shot {
        let roll = try importRoll()
        let shot = try await store(jpeg: jpeg, index: roll.nextIndex, isImported: true, stockID: stockID, takenAt: .now)
        shot.roll = roll
        try await save(removing: shot)
        return shot
    }

    func delete(_ roll: Roll) async throws {
        let files = roll.shots.flatMap { [$0.imageFilename, $0.thumbnailFilename] }
        wipes += 1
        // The pictures go last: should saving fail, the roll still has all of them.
        context.delete(roll)
        try context.save()
        await imageStore.delete(files)
    }

    /// Removes every file in the Frames directory that is not referenced by any Shot. Safe to call at launch.
    func cleanupOrphans() async {
        // A failed read must never look like "no picture belongs to anything".
        guard let shots = try? context.fetch(FetchDescriptor<Shot>()) else { return }
        let referenced = Set(shots.flatMap { [$0.imageFilename, $0.thumbnailFilename] })
        await imageStore.cleanupOrphans(referenced: referenced)
    }

    func deleteAll() async throws {
        wipes += 1
        try context.delete(model: Roll.self)
        try context.delete(model: Shot.self)
        try context.save()
        await imageStore.deleteAll()
    }

    // MARK: - Private

    private func fetchRolls() throws -> [Roll] {
        let descriptor = FetchDescriptor<Roll>(
            predicate: #Predicate { !$0.isImportRoll },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }

    /// Writes the files and inserts the shot; the caller links it to a roll and saves.
    private func store(jpeg: Data, index: Int, isImported: Bool, stockID: String?, takenAt: Date) async throws -> Shot {
        let id = UUID()
        let names = try await imageStore.save(jpeg: jpeg, id: id)
        let shot = Shot(
            id: id, index: index, capturedAt: takenAt, imageFilename: names.image, thumbnailFilename: names.thumbnail,
            isImported: isImported, stockID: stockID
        )
        context.insert(shot)
        return shot
    }

    /// Saves; on failure rolls the insert back and removes the just-written files.
    private func save(removing shot: Shot) async throws {
        do {
            try context.save()
        } catch {
            let files = [shot.imageFilename, shot.thumbnailFilename]
            context.delete(shot)
            await imageStore.delete(files)
            throw error
        }
    }
}
