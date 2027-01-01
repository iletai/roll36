import Foundation
@testable import ROLL36
import Testing
import UIKit

@Suite(.serialized)
struct CopyTests {
    private func places(_ text: String) -> Set<String> {
        Set(text.matches(of: /\{\d\}/).map { String($0.output) })
    }

    @Test func everyLineHasBothLanguagesWithTheSamePlaces() {
        #expect(Copy.table.count > 150)
        for (key, words) in Copy.table {
            #expect(words.count == 2 && words.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(key)")
            if words.count == 2 { #expect(places(words[0]) == places(words[1]), "\(key)") }
        }
    }

    @Test func oneAndManyComeInPairs() {
        for key in Copy.table.keys where key.hasSuffix(".one") && key != "pay.one" { #expect(Copy.table[String(key.dropLast(4))] != nil, "\(key)") }
    }

    /// "Settings half in Vietnamese, half in English" must not come back.
    @Test func wordsFollowTheChosenLanguageAtOnce() {
        let before = Look.shared.language
        defer { Look.shared.language = before }
        Look.shared.language = .vi
        #expect(say("tab.darkroom") == "Buồng tối")
        #expect(say("frame.of", 3, 36) == "Tấm 3 trên 36")
        Look.shared.language = .en
        #expect(say("tab.darkroom") == "Darkroom")
        #expect(count("frames", 1) == "1 frame")
        #expect(count("frames", 2) == "2 frames")
    }

    @Test func everyFilmHasItsPicturesAndWords() {
        for film in FilmCatalog.all {
            for kind in [Art.Kind.stand, .front, .film, .plain] { #expect(Art.picture(kind, film.id) != nil, "\(film.id) \(kind)") }
            #expect(Copy.table["film.\(film.id)"] != nil && Copy.table["film.\(film.id).short"] != nil, "\(film.id)")
        }
    }

    @Test func lettersAreArchivoInEveryWeight() {
        let heavy = Letters.font(size: 30, weight: 720, width: 88), plain = Letters.font(size: 30, weight: 400, width: 100)
        #expect(heavy.familyName.contains("Archivo"))
        let text = "Cả 14 loại phim" as NSString
        #expect(text.size(withAttributes: [.font: heavy]).width != text.size(withAttributes: [.font: plain]).width)
    }
}

struct ContactPrintTests {
    @Test func allThirtySixFramesAreOnThePaper() async throws {
        let camera = MockCameraService()
        try await camera.start()
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        try await camera.capture().write(to: url)
        let full = ContactPrint(title: "Gold 200", day: "1/1", thumbnails: Array(repeating: url, count: 36), mark: "ROLL 36")
        let short = ContactPrint(title: "Gold 200", day: "1/1", thumbnails: [url], mark: nil)
        let tall = try #require(full.render(width: 900).flatMap(UIImage.init(data:))), low = try #require(short.render(width: 900).flatMap(UIImage.init(data:)))
        #expect(tall.size.width == 900 && tall.size.height > low.size.height * 3)
    }

    @Test func heartsAreKept() throws {
        let defaults = try #require(UserDefaults(suiteName: "Favourites-\(UUID().uuidString)")), id = UUID()
        Favourites(defaults: defaults).toggle(id)
        #expect(Favourites(defaults: defaults).ids == [id])
        Favourites(defaults: defaults).toggle(id)
        #expect(Favourites(defaults: defaults).ids.isEmpty)
    }
}
