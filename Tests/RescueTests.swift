import CoreImage
import Foundation
import ImageIO
@testable import ROLL36
import SwiftData
import Testing

@MainActor
struct RescueTests {
    private let env = AppEnvironment.preview()

    private func raw() async throws -> Data {
        let camera = MockCameraService()
        try await camera.start()
        return try await camera.capture()
    }

    /// iOS closed the app while two frames waited for developing: they are there on the next launch, in order, with their own time.
    @Test func framesLeftBehindAreDevelopedOnTheNextLaunch() async throws {
        let roll = try env.repository.startRoll(stockID: FilmCatalog.free.id)
        let first = Date(timeIntervalSince1970: 1_795_000_000), second = first + 5
        let picture = try await raw()
        _ = await env.journal.keep(picture, rollID: roll.id, takenAt: second)
        _ = await env.journal.keep(picture, rollID: roll.id, takenAt: first)

        #expect(await env.rescueFrames() == 2)
        #expect(roll.shots.sorted { $0.index < $1.index }.map { Int($0.capturedAt.timeIntervalSince1970) } == [1_795_000_000, 1_795_000_005])
        #expect(await env.journal.leftovers().isEmpty)
        #expect(await env.rescueFrames() == 0)
    }

    @Test func aFrameWithoutItsRollIsLetGo() async throws {
        _ = await env.journal.keep(Data([1]), rollID: UUID(), takenAt: .now)
        #expect(await env.rescueFrames() == 0)
        #expect(await env.journal.leftovers().isEmpty)
    }

    @Test func aSavedFrameLeavesNothingBehind() async throws {
        let model = ViewfinderViewModel(env: env, authorize: { .authorized })
        _ = await model.start()
        model.loadSelectedStock()
        await model.shutter()
        #expect(await env.journal.leftovers().count == 1)
        await model.awaitPending()
        #expect(await env.journal.leftovers().isEmpty)
    }

    @Test func deletingEverythingWhileAFrameDevelopsIsSafe() async throws {
        let model = ViewfinderViewModel(env: env, authorize: { .authorized })
        _ = await model.start()
        model.loadSelectedStock()
        await model.shutter()
        try await env.deleteEverything()
        await model.awaitPending()
        model.dismissError()
        #expect(model.taken == 0)
        #expect(model.state == .noActiveRoll)
        #expect(try env.repository.rolls().isEmpty)
    }

    @Test func framesAreCutToTheChosenShapeEitherWayUp() {
        let upright = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 3000, height: 4000))
        let sideways = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 4000, height: 3000))
        #expect(FilmEngine.cut(upright, to: .ratio3_2).extent.size == CGSize(width: 2666, height: 4000))
        #expect(FilmEngine.cut(sideways, to: .ratio3_2).extent.size == CGSize(width: 4000, height: 2666))
        #expect(FilmEngine.cut(upright, to: .ratio1_1).extent.size == CGSize(width: 3000, height: 3000))
        #expect(FilmEngine.cut(upright, to: .ratio4_3).extent.size == upright.extent.size)
        #expect(FilmEngine.cut(sideways, to: nil).extent.size == sideways.extent.size)
    }

    @Test func settingsKeepWhatOneDotZeroReallyDid() {
        #expect(CameraFrameAspect.chosen == .ratio4_3)
    }
}
