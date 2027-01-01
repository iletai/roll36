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

    fileprivate struct Shape {
        let size: CGFloat, weight: CGFloat, width: CGFloat, relative: Font.TextStyle
    }

    fileprivate var shape: Shape {
        switch self {
        case .huge: Shape(size: 34, weight: 720, width: 88, relative: .largeTitle)
        case .title: Shape(size: 30, weight: 720, width: 88, relative: .title)
        case .heading: Shape(size: 22, weight: 700, width: 90, relative: .title2)
        case .body: Shape(size: 16, weight: 400, width: 100, relative: .body)
        case .strong: Shape(size: 16.5, weight: 650, width: 100, relative: .body)
        case .small: Shape(size: 13.5, weight: 430, width: 100, relative: .footnote)
        case .smallStrong: Shape(size: 14, weight: 620, width: 100, relative: .footnote)
        case .button: Shape(size: 17, weight: 650, width: 100, relative: .headline)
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
