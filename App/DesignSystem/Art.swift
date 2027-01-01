import SwiftUI
import UIKit

/// Pictures that ship with the app: film canisters and one scene per film, before and after.
enum Art {
    enum Kind: String {
        case stand, front, film, plain
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func picture(_ kind: Kind, _ film: String) -> UIImage? {
        let name = "\(kind.rawValue)-\(film)" as NSString
        if let known = cache.object(forKey: name) { return known }
        guard let path = Bundle.main.path(forResource: name as String, ofType: "webp"), let image = UIImage(contentsOfFile: path) else { return nil }
        let ready = image.preparingForDisplay() ?? image
        cache.setObject(ready, forKey: name)
        return ready
    }
}

/// A film canister; `.stand` has its film pulled out.
struct Canister: View {
    let film: String
    var kind = Art.Kind.front
    var width: CGFloat

    var body: some View {
        if let picture = Art.picture(kind, film) {
            Image(uiImage: picture).resizable().scaledToFit().frame(width: width)
                .shadow(color: .black.opacity(0.28), radius: width * 0.05, y: width * 0.05)
                .accessibilityHidden(true)
        }
    }
}

/// The film's own scene.
struct FilmScene: View {
    let film: String
    var kind = Art.Kind.film

    var body: some View {
        Color.clear.overlay {
            if let picture = Art.picture(kind, film) { Image(uiImage: picture).resizable().scaledToFill() }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Drawn for this app (`Assets/Icons`), one line weight.
struct Glyph: View {
    let name: String
    var size: CGFloat = 24

    init(_ name: String, _ size: CGFloat = 24) {
        (self.name, self.size) = (name, size)
    }

    var body: some View {
        Image(name).resizable().renderingMode(.template).frame(width: size, height: size).accessibilityHidden(true)
    }
}
