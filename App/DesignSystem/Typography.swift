import SwiftUI
import UIKit

/// Archivo (SIL Open Font License), one variable file: titles a little narrow and heavy, text at normal width.
enum Letters {
    static func font(size: CGFloat, weight: CGFloat, width: CGFloat) -> UIFont {
        let axes: [Int: CGFloat] = [0x7767_6874: weight, 0x7764_7468: width] // wght, wdth
        let plain = UIFontDescriptor(fontAttributes: [
            .name: "Archivo-SemiBold", UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes
        ])
        return UIFont(descriptor: plain, size: size)
    }
}

enum LetterStyle {
    case huge, title, heading, body, strong, small, smallStrong, button

    fileprivate var shape: (size: CGFloat, weight: CGFloat, width: CGFloat, relative: Font.TextStyle) {
        switch self {
        case .huge: (34, 720, 88, .largeTitle)
        case .title: (30, 720, 88, .title)
        case .heading: (22, 700, 90, .title2)
        case .body: (16, 400, 100, .body)
        case .strong: (16.5, 650, 100, .body)
        case .small: (13.5, 430, 100, .footnote)
        case .smallStrong: (14, 620, 100, .footnote)
        case .button: (17, 650, 100, .headline)
        }
    }
}

private struct LettersModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: CGFloat, width: CGFloat, color: Color

    init(_ style: LetterStyle, size: CGFloat?, color: Color) {
        let shape = style.shape
        (weight, width, self.color) = (shape.weight, shape.width, color)
        _size = ScaledMetric(wrappedValue: size ?? shape.size, relativeTo: shape.relative)
    }

    func body(content: Content) -> some View {
        content.font(Font(Letters.font(size: size, weight: weight, width: width))).foregroundStyle(color)
    }
}

extension View {
    func letters(_ style: LetterStyle, size: CGFloat? = nil, _ color: Color = Theme.ink) -> some View {
        modifier(LettersModifier(style, size: size, color: color))
    }

    /// Numbers printed on film.
    func filmNumber(_ size: CGFloat, _ color: Color) -> some View {
        font(.system(size: size, weight: .semibold, design: .monospaced)).foregroundStyle(color)
    }
}
