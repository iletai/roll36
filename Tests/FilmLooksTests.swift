import Foundation
@testable import ROLL36
import Testing

struct FilmLooksTests {
    /// Worked out with the numpy model that drew the sample pictures in the film library: what people see there is what they get.
    private nonisolated static let drawn: [(String, SIMD3<Double>, SIMD3<Double>)] = [
        ("portra400", SIMD3(0.5, 0.5, 0.5), SIMD3(0.53786, 0.51362, 0.47817)),
        ("portra400", SIMD3(0.8, 0.45, 0.2), SIMD3(0.82095, 0.47903, 0.21250)),
        ("portra400", SIMD3(0.15, 0.35, 0.7), SIMD3(0.18863, 0.35608, 0.65968)),
        ("ektar100", SIMD3(0.5, 0.5, 0.5), SIMD3(0.54546, 0.52390, 0.53402)),
        ("ektar100", SIMD3(0.8, 0.45, 0.2), SIMD3(0.95979, 0.44202, 0.10475)),
        ("ektar100", SIMD3(0.15, 0.35, 0.7), SIMD3(0.06550, 0.35451, 0.88280)),
        ("fuji400h", SIMD3(0.5, 0.5, 0.5), SIMD3(0.49098, 0.54657, 0.54045)),
        ("fuji400h", SIMD3(0.8, 0.45, 0.2), SIMD3(0.72038, 0.47608, 0.29567)),
        ("fuji400h", SIMD3(0.15, 0.35, 0.7), SIMD3(0.19362, 0.43128, 0.68212)),
        ("gold200", SIMD3(0.5, 0.5, 0.5), SIMD3(0.57893, 0.52564, 0.36445)),
        ("gold200", SIMD3(0.8, 0.45, 0.2), SIMD3(0.89625, 0.48835, 0.10229)),
        ("gold200", SIMD3(0.15, 0.35, 0.7), SIMD3(0.19400, 0.36117, 0.57335)),
        ("ultramax400", SIMD3(0.5, 0.5, 0.5), SIMD3(0.53508, 0.52135, 0.50170)),
        ("ultramax400", SIMD3(0.8, 0.45, 0.2), SIMD3(0.92379, 0.45597, 0.12982)),
        ("ultramax400", SIMD3(0.15, 0.35, 0.7), SIMD3(0.10612, 0.36225, 0.81666)),
        ("trix400", SIMD3(0.5, 0.5, 0.5), SIMD3(0.57040, 0.57040, 0.57040)),
        ("trix400", SIMD3(0.8, 0.45, 0.2), SIMD3(0.66217, 0.66217, 0.66217)),
        ("trix400", SIMD3(0.15, 0.35, 0.7), SIMD3(0.29599, 0.29599, 0.29599)),
        ("hp5", SIMD3(0.5, 0.5, 0.5), SIMD3(0.52803, 0.52488, 0.51858)),
        ("hp5", SIMD3(0.8, 0.45, 0.2), SIMD3(0.55227, 0.54898, 0.54239)),
        ("hp5", SIMD3(0.15, 0.35, 0.7), SIMD3(0.36495, 0.36277, 0.35842)),
        ("acros100", SIMD3(0.5, 0.5, 0.5), SIMD3(0.50167, 0.51039, 0.51912)),
        ("acros100", SIMD3(0.8, 0.45, 0.2), SIMD3(0.44300, 0.45176, 0.46052)),
        ("acros100", SIMD3(0.15, 0.35, 0.7), SIMD3(0.39484, 0.40341, 0.41197)),
        ("cinestill800t", SIMD3(0.5, 0.5, 0.5), SIMD3(0.43307, 0.51764, 0.66254)),
        ("cinestill800t", SIMD3(0.8, 0.45, 0.2), SIMD3(0.66262, 0.43804, 0.22821)),
        ("cinestill800t", SIMD3(0.15, 0.35, 0.7), SIMD3(0.13930, 0.40186, 0.96765)),
        ("portra800", SIMD3(0.5, 0.5, 0.5), SIMD3(0.60409, 0.50275, 0.49893)),
        ("portra800", SIMD3(0.8, 0.45, 0.2), SIMD3(0.92098, 0.44801, 0.20060)),
        ("portra800", SIMD3(0.15, 0.35, 0.7), SIMD3(0.21095, 0.35248, 0.72934)),
        ("expiredGold", SIMD3(0.5, 0.5, 0.5), SIMD3(0.59708, 0.51333, 0.38167)),
        ("expiredGold", SIMD3(0.8, 0.45, 0.2), SIMD3(0.76756, 0.51255, 0.27251)),
        ("expiredGold", SIMD3(0.15, 0.35, 0.7), SIMD3(0.35650, 0.38142, 0.43576)),
        ("expiredFuji", SIMD3(0.5, 0.5, 0.5), SIMD3(0.49557, 0.57284, 0.49355)),
        ("expiredFuji", SIMD3(0.8, 0.45, 0.2), SIMD3(0.61847, 0.54726, 0.36377)),
        ("expiredFuji", SIMD3(0.15, 0.35, 0.7), SIMD3(0.30709, 0.46708, 0.56898)),
        ("velvia50", SIMD3(0.5, 0.5, 0.5), SIMD3(0.57222, 0.54694, 0.57643)),
        ("velvia50", SIMD3(0.8, 0.45, 0.2), SIMD3(0.98218, 0.44401, 0.05566)),
        ("velvia50", SIMD3(0.15, 0.35, 0.7), SIMD3(0.01282, 0.35401, 0.96958)),
        ("provia100", SIMD3(0.5, 0.5, 0.5), SIMD3(0.50209, 0.51153, 0.54146)),
        ("provia100", SIMD3(0.8, 0.45, 0.2), SIMD3(0.85271, 0.45261, 0.16682)),
        ("provia100", SIMD3(0.15, 0.35, 0.7), SIMD3(0.11035, 0.35060, 0.82023))
    ]

    @Test(arguments: drawn)
    func filmsMatchTheirSamplePictures(id: String, colour: SIMD3<Double>, expected: SIMD3<Double>) throws {
        let out = try ColorCubeBuilder.transform(colour, #require(FilmCatalog.profile(id: id)))
        let miss = out - expected
        #expect(max(abs(miss.x), abs(miss.y), abs(miss.z)) < 0.001, "\(id): \(out)")
    }

    @Test func everyFilmHasANewLookAndKeepsItsFirst() throws {
        #expect(Set(FilmLooks.all.keys) == Set(FilmCatalog.all.map(\.id)))
        for film in FilmCatalog.all {
            let first = try #require(FilmCatalog.firstLook(id: film.id))
            #expect(first.pivot == nil && film.pivot != nil)
            #expect(first.displayName == film.displayName && first.listPrice == film.listPrice)
        }
        #expect(FilmLooks.all.values.allSatisfy { $0.mix.allSatisfy { abs($0.sum() - 1) < 1e-9 } })
    }

    /// A roll loaded before the update stays one roll.
    @Test func rollsLoadedBeforeTheUpdateKeepTheirLook() throws {
        let env = AppEnvironment.preview()
        let roll = try env.repository.startRoll(stockID: "velvia50")
        #expect(env.film(for: roll).pivot != nil)
        roll.createdAt = env.newLooksSince - 60
        #expect(env.film(for: roll).pivot == nil)
    }
}
