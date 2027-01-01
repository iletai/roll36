import Foundation
import ImageIO
@testable import ROLL36
import Testing

/// Faults found in 1.0.1, each written as a test before it was repaired.
@MainActor
struct ReportedFaultsTests {
    private let env = AppEnvironment.preview()

    /// Another tab for a second and back: the first visit's late stop() must not switch off the camera of the second.
    @Test(.timeLimit(.minutes(2)))
    func comingBackWhileAFrameIsStillSavingKeepsTheCameraOn() async throws {
        let model = ViewfinderViewModel(env: env, authorize: { .authorized })
        let first = Task { await model.run() }
        while model.state == .loading { try await Task.sleep(for: .milliseconds(5)) }
        model.loadSelectedStock()
        await model.shutter()
        #expect(model.pending == 1)
        first.cancel()
        let second = Task { await model.run() }
        await first.value
        try await Task.sleep(for: .milliseconds(100))
        await model.awaitPending()

        await model.shutter()
        await model.awaitPending()
        #expect(model.state != .captureError)
        #expect(model.taken == 2)
        second.cancel()
    }

    /// Someone who just paid must not keep looking at "waiting for the previous roll".
    @Test func buyingWhileARollWaitsFreesTheTankAtOnce() async throws {
        let source = PaidSource()
        let catalog = ProductCatalog()
        let paying = AppEnvironment(
            modelContainer: try AppSchema.container(inMemory: true),
            imageStore: ImageStore(directory: FileManager.default.temporaryDirectory.appending(path: "roll36-\(UUID().uuidString)")),
            entitlements: EntitlementStore(source: source, defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)") ?? .standard),
            camera: MockCameraService()
        )
        let earlier = try paying.repository.startRoll(stockID: FilmCatalog.free.id)
        try paying.repository.finishEarly(earlier)
        try paying.repository.startDeveloping(earlier, canDevelopInParallel: false)
        let waiting = try paying.repository.startRoll(stockID: FilmCatalog.free.id)
        try paying.repository.finishEarly(waiting)

        let model = ViewfinderViewModel(env: paying, authorize: { .authorized })
        _ = await model.start()
        #expect(model.waitingUntil != nil)

        source.owned = [catalog.fullUnlockID]
        await paying.entitlements.refresh()
        #expect(model.waitingUntil == nil)
    }

    /// The day a picture was taken has to survive developing, or Photos files it under today.
    @Test func developedFrameKeepsItsDate() async throws {
        let stamp = "2026:11:20 08:30:00"
        let camera = MockCameraService()
        try await camera.start()
        let raw = try #require(Self.stamped(try await camera.capture(), stamp))
        let out = try await env.filmEngine.process(raw, profile: FilmCatalog.free, quality: .preview)
        #expect(Self.date(of: out) == stamp)
    }

    private static func stamped(_ jpeg: Data, _ date: String) -> Data? {
        let out = NSMutableData()
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let destination = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
        let exif: [CFString: Any] = [kCGImagePropertyExifDateTimeOriginal: date]
        CGImageDestinationAddImageFromSource(destination, source, 0, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }

    private static func date(of jpeg: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return nil }
        return exif[kCGImagePropertyExifDateTimeOriginal] as? String
    }
}

private final class PaidSource: EntitlementSource {
    var owned: Set<String> = []
    var updates: AsyncStream<Set<String>> { AsyncStream { $0.finish() } }
    func currentProductIDs() async -> Set<String> { owned }
}
