import SwiftUI

/// Film tab (PLAN 13.4): every film with its canister and a picture it made.
struct FilmLibraryView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var filter = LibraryFilter.all
    @State private var detail: FilmProfile?
    @State private var showsPaywall = false
    @State private var showsImport = false

    private var model: LibraryModel {
        LibraryModel(
            entitlements: env.entitlements,
            selectedStockID: env.selectedStockID,
            stockPrice: { env.purchases.price(forStock: $0) }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(say("tab.library")).letters(.huge).accessibilityAddTraits(.isHeader)
                    Spacer()
                    RoundButton(icon: "img", label: say("import.title")) { showsImport = true }
                        .accessibilityIdentifier("library.import")
                }
                .padding(.horizontal, Theme.pad)
                Chips(values: LibraryFilter.allCases, selection: $filter) { $0.title }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 12)], spacing: 12) {
                    ForEach(model.profiles(for: filter)) { film in
                        Button { detail = film } label: { FilmCard(film: film, state: model.cardState(for: film)) }
                            .buttonStyle(Press())
                            .accessibilityIdentifier("library.card.\(film.id)")
                    }
                }
                .padding(.horizontal, Theme.pad)
            }
            .padding(.top, 8).padding(.bottom, 16)
        }
        .background(Theme.ground)
        .safeAreaInset(edge: .bottom, spacing: 0) { if model.showsUnlockAll { offer } }
        .task { await env.purchases.loadProducts() }
        .fullScreenCover(item: $detail) { FilmDetailView(film: $0) }
        .fullScreenCover(isPresented: $showsPaywall) { PaywallView() }
        .fullScreenCover(isPresented: $showsImport) { ImportView() }
    }

    private var offer: some View {
        Button { showsPaywall = true } label: {
            HStack(spacing: 12) {
                HStack(spacing: -12) {
                    ForEach(["fuji400h", "ultramax400", "portra800"], id: \.self) { Canister(film: $0, width: 34) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(say("film.buyAll", FilmCatalog.all.count, env.purchases.fullUnlockPrice)).letters(.strong, Color(hex: 0xFFF1E6))
                    Text(say("buy.once")).letters(.small, Color(hex: 0xFFCFBD))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Glyph("go", 20).foregroundStyle(Color(hex: 0xFFF1E6))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color(hex: 0x8F2213), in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        }
        .buttonStyle(Press())
        .padding(.horizontal, 12).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library.unlockAll")
    }
}

private struct FilmCard: View {
    let film: FilmProfile
    let state: FilmCardState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FilmScene(film: film.id).frame(height: 150)
            VStack(alignment: .leading, spacing: 2) {
                Text(film.displayName).letters(.strong).lineLimit(1).minimumScaleFactor(0.8)
                Text(say("film.\(film.id).short")).letters(.small, Theme.soft).lineLimit(2, reservesSpace: false).minimumScaleFactor(0.9)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12).padding(.top, 22).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topLeading) { Canister(film: film.id, width: 54).padding(.leading, 12).padding(.top, 54) }
        .overlay(alignment: .topTrailing) { badge.padding(.trailing, 10).padding(.top, 136) }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var badge: some View {
        switch state {
        case .owned: pill(say("film.owned"), Theme.ink, Theme.card)
        case .loaded: pill(say("film.chosen"), Theme.ink, Theme.card)
        case let .locked(price): pill(price, Theme.onAccent, Theme.accent)
        }
    }

    private func pill(_ text: String, _ ink: Color, _ fill: Color) -> some View {
        Text(text).letters(.smallStrong, size: 13.5, ink).lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line.opacity(ink == Theme.ink ? 1 : 0)))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

#Preview {
    FilmLibraryView().environment(AppEnvironment.preview())
}
