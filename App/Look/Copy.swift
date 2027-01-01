import Foundation

/// All words of the app: `copy.json`, key -> Vietnamese and English. One table instead of a string catalog, because the language
/// can be changed inside the app and every screen has to follow at once.
enum Copy {
    static let codes = ["vi", "en"]

    static let table: [String: [String]] = {
        guard let url = Bundle.main.url(forResource: "copy", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [:] }
        return table
    }()
}

/// The words for `key` in the chosen language; `{0}`, `{1}` take the values.
func say(_ key: String, _ values: CustomStringConvertible...) -> String {
    guard let words = Copy.table[key], words.count == Copy.codes.count else {
        assertionFailure("no words for \(key)")
        return key
    }
    var text = Look.shared.code == "vi" ? words[0] : words[1]
    for (index, value) in values.enumerated() { text = text.replacingOccurrences(of: "{\(index)}", with: value.description) }
    return text
}

/// English says "1 frame", Vietnamese has one form: `key` holds the plural, `key.one` the singular.
func count(_ key: String, _ number: Int) -> String {
    say(number == 1 ? "\(key).one" : key, number)
}
