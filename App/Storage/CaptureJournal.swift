import Foundation
import os

/// Keeps the raw picture of every shutter press on disk until its developed frame is saved. Developing takes seconds and
/// the next pictures wait in line; iOS may end the app meanwhile, and a picture nobody has seen yet cannot be taken again.
actor CaptureJournal {
    struct Ticket: Sendable, Equatable {
        let id: UUID
        let rollID: UUID
        let takenAt: Date
    }

    private let directory: URL

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "Undeveloped", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    /// nil when the disk refuses: the frame is then developed from memory alone, as before.
    func keep(_ raw: Data, rollID: UUID, takenAt: Date) -> Ticket? {
        let ticket = Ticket(id: UUID(), rollID: rollID, takenAt: takenAt)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try raw.write(to: url(ticket), options: .atomic)
            return ticket
        } catch {
            Log.storage.error("could not keep a raw frame: \(error)")
            return nil
        }
    }

    func forget(_ ticket: Ticket) {
        try? FileManager.default.removeItem(at: url(ticket))
    }

    /// Pictures of an earlier run that were never developed, oldest first.
    func leftovers() -> [Ticket] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.compactMap(Self.ticket(named:)).sorted { $0.takenAt < $1.takenAt }
    }

    func raw(_ ticket: Ticket) -> Data? {
        try? Data(contentsOf: url(ticket))
    }

    func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    // The name says everything: <roll>_<milliseconds>_<id>.jpg
    private func url(_ ticket: Ticket) -> URL {
        let time = Int((ticket.takenAt.timeIntervalSince1970 * 1000).rounded())
        return directory.appending(path: "\(ticket.rollID.uuidString)_\(time)_\(ticket.id.uuidString).jpg")
    }

    private static func ticket(named name: String) -> Ticket? {
        let parts = name.replacingOccurrences(of: ".jpg", with: "").split(separator: "_").map(String.init)
        guard parts.count == 3, let roll = UUID(uuidString: parts[0]), let time = Double(parts[1]), let id = UUID(uuidString: parts[2]) else { return nil }
        return Ticket(id: id, rollID: roll, takenAt: Date(timeIntervalSince1970: time / 1000))
    }
}
