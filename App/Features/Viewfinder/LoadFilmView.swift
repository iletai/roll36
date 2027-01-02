import SwiftUI

/// The film shelf of the camera: swipe through the canisters, see what each does to a picture, load one.
struct LoadFilmView: View {
    let model: ViewfinderViewModel
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var shown: String?
    @State private var flow = PurchaseFlow()

    private var film: FilmProfile { shown.flatMap(FilmCatalog.profile(id:)) ?? env.selectedStock }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(say("load.title")).letters(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(icon: "x", label: say("close")) { dismiss() }
            }
            .padding(.horizontal, Theme.pad).padding(.top, 8)
            Compare(name: film.displayName) { FilmScene(film: film.id, kind: .plain) } after: { FilmScene(film: film.id) }
                .id(film.id)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, Theme.pad).padding(.top, 14)
                .frame(maxHeight: 480)
            shelf.padding(.top, -46)
            VStack(spacing: 8) {
                Text(film.displayName).letters(.heading)
                Text(say("film.\(film.id)")).letters(.body, Theme.soft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                actions
            }
            .padding(.horizontal, Theme.pad).padding(.bottom, 8)
            .frame(height: 278) // the same for free and paid films, so the picture does not jump while swiping
        }
        .background(Theme.ground.ignoresSafeArea())
        .disabled(flow.isBusy)
        .onAppear { shown = env.selectedStockID }
        .task { await env.purchases.loadProducts() }
        .onChange(of: shown) { Haptics.selection() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("load")
    }

    private var shelf: some View {
        GeometryReader { space in
            let item: CGFloat = min(space.size.width * 0.6, 256)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(FilmCatalog.all) { film in
                        Canister(film: film.id, kind: .stand, width: item - 18)
                            .frame(width: item, height: space.size.height)
                            .scrollTransition(.interactive) { view, phase in
                                view.scaleEffect(1 - abs(phase.value) * 0.42).opacity(1 - abs(phase.value) * 0.45)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.snappy) { shown = film.id } }
                            .accessibilityElement()
                            .accessibilityLabel(Text(film.displayName))
                            .accessibilityAddTraits(film.id == shown ? [.isButton, .isSelected] : .isButton)
                            .accessibilityIdentifier("load.\(film.id)")
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, (space.size.width - item) / 2, for: .scrollContent)
            .scrollClipDisabled()
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown, anchor: .center)
        }
        .frame(height: 236)
    }

    @ViewBuilder private var actions: some View {
        if let message = flow.message { Text(message).letters(.small, Theme.soft).multilineTextAlignment(.center) }
        if model.isUnlocked(film) {
            BigButton(title: say("film.load", film.displayName), icon: "roll") {
                if model.load(film) { dismiss() }
            }
            .accessibilityIdentifier("load.go")
        } else {
            BigButton(title: say("film.buy", env.purchases.price(forStock: film.id)), isBusy: flow.isBusy) {
                let id = film.id
                Task { _ = await flow.purchase { try await env.purchases.purchase(stockID: id) } }
            }
            .accessibilityIdentifier("load.buy")
            BigButton(title: say("film.buyAll", FilmCatalog.all.count, env.purchases.fullUnlockPrice), kind: .second) {
                Task { _ = await flow.purchase { try await env.purchases.purchaseFullUnlock() } }
            }
        }
        Text(say(model.isUnlocked(film) ? "load.note" : "buy.once")).letters(.small, Theme.soft)
    }
}
