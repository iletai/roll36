import Foundation
import Observation
import os
import SwiftData
import UserNotifications

/// DI container: one instance per launch, injected with `.environment(env)`; read with `@Environment(AppEnvironment.self)`.
@Observable
final class AppEnvironment {
    let modelContainer: ModelContainer
    let imageStore: ImageStore
    let repository: RollRepository
    let filmEngine: FilmEngine
    let entitlements: EntitlementStore
    let purchases: PurchaseService
    let camera: any CameraService
    let importQuota: ImportQuota
    let journal: CaptureJournal
    let reminder: DevelopReminder
    let versions: VersionWatch
    let favourites: Favourites
    /// The rolls on disk could not be opened: nothing may be shot, or it would be lost on the next launch.
    let storageFailed: Bool
    @ObservationIgnored private var taps: ReminderTaps?
    /// PLAN §9.3: real-time LUT preview, off until it is measured at >= 24 FPS on device.
    let liveLUTPreview = false

    /// Stock loaded into the next roll; changing it never touches a roll that is already shooting.
    /// Lets deep flows (e.g. loading a new roll from a contact sheet) jump to the camera.
    var selectedTab = AppTab.camera
    /// A question over the whole screen, asked from one of the tabs.
    var ask: Ask?
    /// First launch of 1.1: rolls that were loaded earlier keep the colours they were started with.
    let newLooksSince: Date

    var selectedStockID: String {
        didSet { defaults.set(selectedStockID, forKey: Self.selectedStockKey) }
    }

    private let defaults: UserDefaults
    private static let selectedStockKey = "selectedStockID"
    private static let newLooksKey = "looks.second.since"

    init(
        modelContainer: ModelContainer,
        imageStore: ImageStore,
        entitlements: EntitlementStore,
        camera: any CameraService,
        defaults: UserDefaults = .standard,
        journal: CaptureJournal? = nil,
        notifications: UNUserNotificationCenter? = nil,
        storageFailed: Bool = false
    ) {
        self.modelContainer = modelContainer
        self.imageStore = imageStore
        self.repository = RollRepository(context: modelContainer.mainContext, imageStore: imageStore)
        self.filmEngine = FilmEngine()
        self.entitlements = entitlements
        self.purchases = PurchaseService(entitlements: entitlements)
        self.camera = camera
        self.importQuota = ImportQuota(defaults: defaults)
        self.journal = journal ?? CaptureJournal(directory: imageStore.directory.appending(path: "Undeveloped", directoryHint: .isDirectory))
        self.reminder = DevelopReminder(center: notifications)
        self.versions = VersionWatch(defaults: defaults)
        self.favourites = Favourites(defaults: defaults)
        self.storageFailed = storageFailed
        self.defaults = defaults
        let since = defaults.object(forKey: Self.newLooksKey) as? Date ?? .now
        defaults.set(since, forKey: Self.newLooksKey)
        #if DEBUG
            newLooksSince = DemoSeed.isEnabled ? .distantPast : since
        #else
            newLooksSince = since
        #endif
        let saved = defaults.string(forKey: Self.selectedStockKey)
        self.selectedStockID = saved.flatMap(FilmCatalog.profile(id:))?.id ?? FilmCatalog.free.id
    }

    /// The film a roll is developed with.
    func film(for roll: Roll) -> FilmProfile {
        let known = roll.createdAt < newLooksSince ? FilmCatalog.firstLook(id: roll.stockID) : FilmCatalog.profile(id: roll.stockID)
        return known ?? FilmCatalog.free
    }

    var selectedStock: FilmProfile {
        FilmCatalog.profile(id: selectedStockID) ?? FilmCatalog.free
    }

    /// Production wiring. Falls back to an in-memory store if the on-disk one cannot be opened, so the app still launches.
    static func live() -> AppEnvironment {
        let container: ModelContainer
        var storageFailed = false
        do {
            container = try AppSchema.container()
        } catch {
            Log.app.error("SwiftData store failed to open, using in-memory: \(error)")
            container = (try? AppSchema.container(inMemory: true)) ?? { preconditionFailure("SwiftData unavailable") }()
            storageFailed = true
        }
        let center = UNUserNotificationCenter.current()
        let env = AppEnvironment(
            modelContainer: container,
            imageStore: ImageStore(),
            entitlements: EntitlementStore(),
            camera: CameraServiceFactory.makeService(),
            journal: CaptureJournal(),
            notifications: center,
            storageFailed: storageFailed
        )
        env.entitlements.startListening()
        let taps = ReminderTaps { [weak env] in Task { @MainActor in env?.selectedTab = .darkroom } }
        env.taps = taps
        center.delegate = taps
        return env
    }

    /// The one way a roll goes into the tank, so the reminder is never forgotten.
    func startDeveloping(_ roll: Roll, now: Date = .now) throws {
        try repository.startDeveloping(roll, canDevelopInParallel: entitlements.canDevelopInParallel, now: now)
        if let ready = roll.readyAt() {
            reminder.schedule(rollID: roll.id, film: FilmCatalog.profile(id: roll.stockID)?.displayName ?? "ROLL 36", readyAt: ready, now: now)
        }
    }

    /// A frame ready to leave the app.
    func exportable(_ shot: Shot) -> ExportableFrame {
        ExportableFrame(
            filename: shot.imageFilename, takenAt: shot.capturedAt, imageStore: imageStore, filmEngine: filmEngine,
            watermark: !entitlements.removesWatermark
        )
    }

    func delete(_ roll: Roll) async throws {
        reminder.cancel(rollID: roll.id)
        try await repository.delete(roll)
    }

    func deleteEverything() async throws {
        reminder.cancelAll()
        favourites.forgetAll()
        await journal.clear()
        try await repository.deleteAll()
    }

    /// Develops what an earlier run left behind when iOS closed the app too soon. Gives the number of frames saved.
    @discardableResult
    func rescueFrames() async -> Int {
        guard !storageFailed else { return 0 }
        var saved = 0
        for ticket in await journal.leftovers() {
            // A roll only closes once every frame is on it, so a waiting frame whose roll is not open belongs to nothing any more.
            guard let roll = try? repository.roll(id: ticket.rollID), case .active = roll.state(), let raw = await journal.raw(ticket) else {
                await journal.forget(ticket)
                continue
            }
            do {
                let jpeg = try await filmEngine.process(
                    raw, profile: film(for: roll), aspect: .chosen
                )
                _ = try await repository.appendShot(jpeg: jpeg, to: roll, takenAt: ticket.takenAt)
                await journal.forget(ticket)
                saved += 1
            } catch {
                Log.app.error("rescuing a frame failed: \(error)")
            }
        }
        return saved
    }

    /// In-memory wiring with the mock camera and an isolated image directory, for previews and tests.
    static func preview() -> AppEnvironment {
        let suite = "preview-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        let directory = FileManager.default.temporaryDirectory.appending(path: "roll36-preview-\(UUID().uuidString)")
        return AppEnvironment(
            modelContainer: (try? AppSchema.container(inMemory: true)) ?? { preconditionFailure("SwiftData unavailable") }(),
            imageStore: ImageStore(directory: directory),
            entitlements: EntitlementStore(defaults: defaults),
            camera: MockCameraService(),
            defaults: defaults
        )
    }
}
