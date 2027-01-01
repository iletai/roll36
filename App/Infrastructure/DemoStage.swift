#if DEBUG
    import SwiftUI

    /// Opens one screen directly, for captures: `-screen paywall`. Compiled out of Release builds.
    struct DemoStage<Content: View>: View {
        @ViewBuilder let content: () -> Content
        @Environment(AppEnvironment.self) private var env

        private var screen: String { UserDefaults.standard.string(forKey: "screen") ?? "" }

        var body: some View {
            switch screen {
            case "": content()
            case "sheet", "frame": rollScreen
            case "update": UpdateView(notice: .required(version: "1.2", notes: [])) {}
            case "offer": UpdateView(notice: .offered(version: "1.2", notes: ["Lưu cả cuộn nhanh hơn"])) {}
            case "darkroom", "library": content().onAppear { env.selectedTab = screen == "library" ? .library : .darkroom }
            default: shopScreen
            }
        }

        @ViewBuilder private var shopScreen: some View {
            switch screen {
            case "load": LoadFilmView(model: ViewfinderViewModel(env: env))
            case "detail": FilmDetailView(film: FilmCatalog.all[8])
            case "paywall": PaywallView(highlightStockID: "velvia50")
            case "paywall-all": PaywallView()
            case "import", "import-empty": ImportView(film: FilmCatalog.all[3])
            case "settings": SettingsView()
            case "guide": GuideView()
            default: StorageFailedView()
            }
        }

        @ViewBuilder private var rollScreen: some View {
            if let roll = try? env.repository.rolls().first(where: { $0.stockID == "gold200" && $0.state() == .developed }) {
                if screen == "sheet" {
                    ContactSheetView(roll: roll)
                } else {
                    ShotDetailView(shots: roll.shots.sorted { $0.index < $1.index }, startIndex: 10)
                }
            }
        }
    }
#endif
