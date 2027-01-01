import Observation
import os
import SwiftUI
import UIKit

/// Logic of the camera screen (PLAN §9.4, §13.1). The repository is the source of truth for the roll;
/// every mutation is followed by `refresh()`.
@MainActor
@Observable
final class ViewfinderViewModel {
    enum State: Equatable {
        case loading, noPermission, noActiveRoll, ready, saving, rollFull, captureError
    }

    enum Lens: CaseIterable {
        case mm28, mm35, mm50

        var zoom: Double {
            switch self {
            case .mm28: 1.0
            case .mm35: 1.25
            case .mm50: 1.8
            }
        }

        /// The lens chosen in Settings.
        static var preferred: Lens {
            switch CameraDefaultZoom(rawValue: UserDefaults.standard.string(forKey: CameraDefaultZoom.key) ?? "") {
            case .mm28: .mm28
            case .mm50: .mm50
            default: .mm35
            }
        }

        var title: String {
            switch self {
            case .mm28: "28"
            case .mm35: "35"
            case .mm50: "50"
            }
        }
    }

    private struct QueuedFrame {
        let raw: Data
        let roll: Roll
        let profile: FilmProfile
        let takenAt: Date
        /// Copy of `raw` on disk until the developed frame is saved.
        let ticket: CaptureJournal.Ticket?
    }

    struct PaywallRequest: Identifiable {
        let id = UUID()
        var stockID: String?
    }

    private(set) var state = State.loading
    /// The active roll, or the newest exposed one while it waits to be developed. Views read the copies below, never
    /// the model itself: after "Delete all data" a deleted model must not be touched by a screen that is still drawn.
    private(set) var roll: Roll?
    private(set) var taken = 0
    private(set) var capacity = 36
    private var rollStockID: String?
    /// When the roll in the tank is ready.
    private var tankBusyUntil: Date?
    private(set) var exposure: ExposureReadout?
    private(set) var flashMode = FlashMode.auto
    private(set) var lens = Lens.preferred
    /// Exposure correction in EV. Lives here and not in the focus overlay, which is rebuilt after every shot while
    /// the camera keeps its correction.
    private(set) var exposureBias = 0.0
    /// Bumped after every capture; the view turns it into the black shutter flash.
    private(set) var flashCount = 0
    private(set) var errorMessage = ""
    var notice: String?
    var paywall: PaywallRequest?
    var showStockPicker = false

    private let env: AppEnvironment
    private let authorize: () async -> CameraAuthorizationStatus
    private var cameraReady = false
    /// Counts visits to the camera screen: a visit that has ended may only switch off its own camera.
    private var visit = 0
    /// Frames captured but not yet written to the roll (queued + the one being developed).
    private(set) var pending = 0
    private var queue: [QueuedFrame] = []
    private var drainTask: Task<Void, Never>?
    private var isCapturing = false
    /// Raw JPEGs held in RAM while waiting for the develop queue; beyond this the shutter waits.
    private static let maxPending = 3

    init(env: AppEnvironment, authorize: (() async -> CameraAuthorizationStatus)? = nil) {
        self.env = env
        self.authorize = authorize ?? { [camera = env.camera] in
            // No sensor (simulator mock): there is nothing to ask permission for.
            guard camera.isAvailable else { return .authorized }
            let status = CameraAuthorization.current()
            guard status == .notDetermined else { return status }
            return await CameraAuthorization.request() ? .authorized : .denied
        }
    }

    // MARK: - Derived values

    /// Frames shot so far, saved or still developing; drives the frame counter (a number, never an image).
    var exposedCount: Int { taken + pending }
    var canShoot: Bool { state == .ready && pending < Self.maxPending && exposedCount < capacity }
    var hasActiveRoll: Bool { state == .ready || state == .saving }
    /// The stock can only be swapped while no roll is in the camera.
    var canChangeStock: Bool { !hasActiveRoll && state != .loading && state != .noPermission }
    /// Waits for the queue: closing the roll while a frame is still being written would lose it.
    /// A closed roll waits in the Darkroom, so the next one can be loaded right away instead of blocking the camera.
    var canLoadWhileClosed: Bool { state == .rollFull }
    var canFinishEarly: Bool { state == .ready && pending == 0 && taken > 0 }

    /// Stock of the roll in the camera, else the one that will be loaded next.
    var stock: FilmProfile {
        if hasActiveRoll, let rollStockID, let profile = FilmCatalog.profile(id: rollStockID) { return profile }
        return env.selectedStock
    }

    /// The film of the closed roll that waits to be developed.
    var closedFilm: FilmProfile { rollStockID.flatMap(FilmCatalog.profile(id:)) ?? env.selectedStock }

    /// Non-nil only while a roll in the tank blocks developing the closed one (free tier). A purchase ends it at once.
    var waitingUntil: Date? { env.entitlements.canDevelopInParallel ? nil : tankBusyUntil }

    func isUnlocked(_ profile: FilmProfile) -> Bool { env.entitlements.isUnlocked(stockID: profile.id) }

    // MARK: - Lifecycle

    /// Returns true once the camera is running; otherwise `state` explains why.
    func start() async -> Bool {
        guard await authorize() == .authorized else {
            state = .noPermission
            return false
        }
        do {
            try await env.camera.start()
        } catch {
            fail(say("camera.broken"))
            return false
        }
        await env.camera.setZoom(lens.zoom)
        await env.camera.setFlashMode(flashMode)
        await env.camera.setExposureBias(exposureBias)
        cameraReady = true
        refresh()
        return true
    }

    /// Frames that are still developing go on without the camera; only a shutter that is open is waited for.
    private func stop(_ ended: Int) async {
        while isCapturing { try? await Task.sleep(for: .milliseconds(20)) }
        // Another visit has started meanwhile (a second on another tab): the camera is its own now.
        guard ended == visit else { return }
        cameraReady = false
        await env.camera.stop()
    }

    /// Runs while the screen is visible: starts the camera, polls the readout ~1/s, stops on cancellation.
    func run() async {
        visit += 1
        let current = visit
        guard await start() else { return }
        while !Task.isCancelled {
            exposure = await env.camera.exposureReadout()
            try? await Task.sleep(for: .seconds(1))
        }
        await stop(current)
    }

    func refresh() {
        do {
            let rolls = try env.repository.rolls()
            roll = try env.repository.currentRoll() ?? rolls.first { $0.state() == .exposed }
            // A free user can only develop one roll at a time: remember when the tank frees up.
            tankBusyUntil = rolls.compactMap {
                if case let .developing(_, readyAt) = $0.state() { readyAt } else { nil }
            }.min()
            taken = roll?.shots.count ?? 0
            capacity = roll?.capacity ?? 36
            rollStockID = roll?.stockID
        } catch {
            fail(say("roll.unreadable"))
            return
        }
        guard cameraReady, state != .captureError else { return }
        switch roll?.state() {
        case .active: state = .ready
        case .exposed: state = .rollFull
        default: state = .noActiveRoll
        }
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Camera controls

    func cycleFlash() async {
        flashMode = switch flashMode {
        case .auto: .on
        case .on: .off
        case .off: .auto
        }
        await env.camera.setFlashMode(flashMode)
    }

    func select(_ newLens: Lens) async {
        lens = newLens
        await env.camera.setZoom(newLens.zoom)
    }

    func setExposureBias(_ ev: Double) async {
        exposureBias = ExposureBias.snapped(ev)
        await env.camera.setExposureBias(exposureBias)
    }

    // MARK: - Shutter flow (PLAN §9.4)

    /// Releases the shutter as soon as the sensor returns the raw frame; developing and saving run on a
    /// serial queue (order and `index = shots.count` stay correct). The roll capacity counts pending frames.
    func shutter() async {
        guard state == .ready, !isCapturing, pending < Self.maxPending, let roll,
              case let .active(remaining) = roll.state(), remaining > pending else { return }
        isCapturing = true
        state = .saving
        Haptics.shutter()
        let raw: Data
        do {
            raw = try await env.camera.capture()
        } catch {
            isCapturing = false
            fail(say("frame.notSaved"))
            return
        }
        let takenAt = Date.now
        flashCount += 1
        pending += 1
        // On disk first: the app may be closed while the frame waits for its turn.
        let ticket = await env.journal.keep(raw, rollID: roll.id, takenAt: takenAt)
        queue.append(QueuedFrame(
            raw: raw, roll: roll, profile: env.film(for: roll), takenAt: takenAt, ticket: ticket
        ))
        isCapturing = false
        if state == .saving, pending < Self.maxPending { state = .ready }
        startDrain()
    }

    /// Suspends until every captured frame is saved (or has failed).
    func awaitPending() async {
        await drainTask?.value
    }

    private func startDrain() {
        guard drainTask == nil else { return }
        // Keeps running if the screen goes away, and asks iOS for time if the app backgrounds meanwhile.
        let app = UIApplication.shared
        let background = app.beginBackgroundTask(withName: "develop-queue", expirationHandler: nil)
        drainTask = Task {
            while !queue.isEmpty {
                let job = queue.removeFirst()
                do {
                    let out = try await env.filmEngine.process(job.raw, profile: job.profile, aspect: .chosen)
                    _ = try await env.repository.appendShot(jpeg: out, to: job.roll, takenAt: job.takenAt)
                    if let ticket = job.ticket { await env.journal.forget(ticket) }
                } catch {
                    Log.camera.error("Queued frame failed: \(error)")
                    fail(say("frame.notSaved"))
                }
                pending -= 1
                if state == .saving { state = .ready }
                refresh()
            }
            drainTask = nil
            app.endBackgroundTask(background)
        }
    }

    func finishEarly() {
        guard canFinishEarly, let roll else { return }
        mutate { try env.repository.finishEarly(roll) }
    }

    func developNow() {
        guard let roll else { return }
        do {
            try env.startDeveloping(roll)
            refresh()
            notice = say("camera.sent")
        } catch RollRepository.RollError.developingLimitReached {
            paywall = PaywallRequest()
        } catch {
            fail(say("roll.noDevelop"))
        }
    }

    /// The stock is baked in when a frame is shot, so it stays fixed until the roll ends.
    func explainLockedStock() {
        notice = say("camera.filmLocked")
    }

    /// Loads the selected stock into a new roll; a locked stock opens the paywall instead.
    func loadSelectedStock() {
        let profile = env.selectedStock
        guard isUnlocked(profile) else {
            paywall = PaywallRequest(stockID: profile.id)
            return
        }
        mutate { _ = try env.repository.startRoll(stockID: profile.id) }
    }

    /// The film shelf: puts this film into the camera, or asks to buy it first. True when it was loaded.
    @discardableResult
    func load(_ profile: FilmProfile) -> Bool {
        guard canChangeStock, isUnlocked(profile) else { return false }
        env.selectedStockID = profile.id
        loadSelectedStock()
        return true
    }

    /// Stock picker: unlocked stocks become the next roll's stock, locked ones open the paywall.
    func choose(_ profile: FilmProfile) {
        guard canChangeStock else { return }
        showStockPicker = false
        if isUnlocked(profile) {
            env.selectedStockID = profile.id
        } else {
            paywall = PaywallRequest(stockID: profile.id)
        }
    }

    /// The paywall closed: the film someone just paid for is the one they want in the camera.
    func paywallClosed(stockID: String?) {
        if let stockID, env.entitlements.isUnlocked(stockID: stockID) { env.selectedStockID = stockID }
        refresh()
    }

    func dismissError() {
        state = cameraReady ? .ready : .loading
        refresh()
    }

    // MARK: - Private

    private func mutate(_ change: () throws -> Void) {
        do {
            try change()
            refresh()
        } catch {
            fail(say("roll.notChanged"))
        }
    }

    private func fail(_ message: String) {
        errorMessage = message
        state = .captureError
    }
}

extension ExposureReadout {
    /// `1/500s · f/2.8 · ISO 400`
    var displayText: String {
        let shutter = shutterSeconds < 1 ? "1/\(Int((1 / shutterSeconds).rounded()))s" : "\(Int(shutterSeconds.rounded()))s"
        return "\(shutter) · f/\(String(format: "%.1f", aperture)) · ISO \(Int(iso.rounded()))"
    }
}
