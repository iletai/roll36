import Observation
import UIKit

enum AppLanguage: String, CaseIterable {
    case system, vi, en
}

enum AppTheme: String, CaseIterable {
    case system, light, dark
}

/// Language and light or dark, chosen in Settings. Everything on screen reads from here, so a change shows at once.
@Observable
final class Look {
    static let shared = Look()
    static let languageKey = "look.language", themeKey = "look.theme"

    var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Self.languageKey)
            // iOS's own sheets and permission questions follow on the next launch.
            if language == .system {
                defaults.removeObject(forKey: "AppleLanguages")
            } else {
                defaults.set([language.rawValue], forKey: "AppleLanguages")
            }
        }
    }

    var theme: AppTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: Self.themeKey)
            apply()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = AppLanguage(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system
        theme = AppTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
    }

    /// "vi" or "en".
    var code: String {
        if language != .system { return language.rawValue }
        return Locale.preferredLanguages.first { $0.hasPrefix("vi") || $0.hasPrefix("en") }.map { String($0.prefix(2)) } ?? "en"
    }

    /// The app's words with the phone's own clock.
    var locale: Locale {
        var parts = Locale.Components(identifier: code == "vi" ? "vi_VN" : "en_US")
        parts.hourCycle = Locale.current.hourCycle
        return Locale(components: parts)
    }

    /// On the windows themselves: sheets that are already open change too.
    func apply() {
        let style: UIUserInterfaceStyle = switch theme {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
